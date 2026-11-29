#!/usr/bin/env python3
"""MoonBit Agentic Platform — Sharded Content-Addressed Object Store & SQLite Fact Store.

Implements Architecture Secs 10, 11, and 18 (and Audit Round 1 fixes P1-04 & P0-07):
- Content-addressed storage with atomic private-tempfile installation (`fsync` + `os.replace`):
    <store>/shards/<sha256>.json
    <store>/manifests/<sha256>.json
    <store>/overlays/<candidate_id>/<pkg>.json
    <store>/index.sqlite  (maps (revision, toolchain_digest) -> manifest_digest)
- Concurrency-safe SQLite transactions (`BEGIN IMMEDIATE` + idempotent `ON CONFLICT DO NOTHING`
  / `INSERT OR IGNORE` + busy-retry) supporting concurrent writers and crash recovery between
  file installation and database commit.
- Structural sharing: editing 1 package writes 1 new shard + 1 new manifest and
  reuses every untouched package shard by digest.
- Candidate overlays: base manifest + local package shard overrides with clean TTL expiry & GC.
- Strict ingestion checks & reusable Draft 2020-12 serializers/validators re-exported from
  `schema_codecs.py` for CLI and MCP consumers.
"""

from __future__ import annotations

import argparse
from contextlib import contextmanager
import json
import os
import random
import shutil
import sqlite3
import sys
import tempfile
import time
from pathlib import Path
from typing import Any, Iterator

sys.path.insert(0, str(Path(__file__).resolve().parent))

from schema_codecs import (  # noqa: E402
    ENTITY_TYPES,
    EVIDENCE_METHODS,
    EVIDENCE_STATUSES,
    FORBIDDEN_MERGED_KEYS,
    PROVENANCE_CLASSES,
    RELATIONSHIP_TYPES,
    REPO_ROOT,
    SCHEMA_FILES,
    SCHEMAS_DIR,
    SUPPORTED_CONTEXT_PACK_SCHEMA,
    SUPPORTED_EVIDENCE_SCHEMA,
    SUPPORTED_FACT_SCHEMA,
    SUPPORTED_MANIFEST_SCHEMA,
    FactStoreError,
    InvariantViolationError,
    SchemaValidationError,
    SchemaVersionError,
    build_context_pack,
    build_edge_record,
    build_entity_record,
    build_evidence_record,
    build_fact_shard,
    build_graph_manifest,
    canonical_json_bytes,
    compute_manifest_digest,
    compute_shard_digest,
    compute_shard_key_digest,
    serialize_context_pack,
    serialize_evidence_record,
    serialize_fact_shard,
    serialize_graph_manifest,
    sha256_hex,
    sign_manifest_hmac,
    validate_context_pack_schema,
    validate_evidence_schema,
    validate_fact_shard_schema,
    validate_graph_manifest_schema,
    validate_schema,
    verify_manifest_integrity,
)

DDL_PATH = SCHEMAS_DIR / "fact_store.sql"

__all__ = [
    "DDL_PATH",
    "ENTITY_TYPES",
    "EVIDENCE_METHODS",
    "EVIDENCE_STATUSES",
    "FORBIDDEN_MERGED_KEYS",
    "PROVENANCE_CLASSES",
    "RELATIONSHIP_TYPES",
    "REPO_ROOT",
    "SCHEMA_FILES",
    "SCHEMAS_DIR",
    "SUPPORTED_CONTEXT_PACK_SCHEMA",
    "SUPPORTED_EVIDENCE_SCHEMA",
    "SUPPORTED_FACT_SCHEMA",
    "SUPPORTED_MANIFEST_SCHEMA",
    "FactObjectStore",
    "FactStoreError",
    "InvariantViolationError",
    "SchemaValidationError",
    "SchemaVersionError",
    "atomic_write_bytes",
    "build_context_pack",
    "build_edge_record",
    "build_entity_record",
    "build_evidence_record",
    "build_fact_shard",
    "build_graph_manifest",
    "canonical_json_bytes",
    "compute_manifest_digest",
    "compute_shard_digest",
    "compute_shard_key_digest",
    "serialize_context_pack",
    "serialize_evidence_record",
    "serialize_fact_shard",
    "serialize_graph_manifest",
    "sha256_hex",
    "sign_manifest_hmac",
    "validate_context_pack_schema",
    "validate_evidence_schema",
    "validate_fact_shard_schema",
    "validate_graph_manifest_schema",
    "validate_schema",
    "validate_shard_invariants",
    "verify_manifest_integrity",
]


def _fsync_dir(dir_path: Path) -> None:
    try:
        dir_fd = os.open(str(dir_path), os.O_RDONLY)
        try:
            os.fsync(dir_fd)
        finally:
            os.close(dir_fd)
    except OSError:
        pass


def atomic_write_bytes(
    dest: Path,
    data: bytes,
    *,
    skip_if_exists: bool = False,
    expected_sha256_hex: str | None = None,
) -> bool:
    """Atomically install `data` at `dest` via a unique private temporary file in `dest.parent`,
    flushed + `os.fsync`'d before `os.replace` + parent-directory `fsync`.

    Safe under concurrent writers of the exact same digest: each writer uses its own private
    staging inode (`NamedTemporaryFile(dir=..., delete=False)`) so writers never collide.
    """
    dest.parent.mkdir(parents=True, exist_ok=True)
    if skip_if_exists and dest.exists():
        if expected_sha256_hex is not None:
            existing = dest.read_bytes()
            actual = sha256_hex(existing)
            if actual != expected_sha256_hex:
                raise InvariantViolationError(
                    f"Corrupt existing blob {dest}: expected sha256:{expected_sha256_hex}, got sha256:{actual}"
                )
        return False

    tmp_name: str | None = None
    try:
        with tempfile.NamedTemporaryFile(
            mode="wb",
            dir=str(dest.parent),
            prefix=f".{dest.name}.",
            suffix=".tmp",
            delete=False,
        ) as tf:
            tmp_name = tf.name
            tf.write(data)
            tf.flush()
            os.fsync(tf.fileno())
        os.replace(tmp_name, dest)
        tmp_name = None
        _fsync_dir(dest.parent)
        return True
    finally:
        if tmp_name is not None:
            try:
                os.unlink(tmp_name)
            except OSError:
                pass


def _check_no_forbidden_merged_fields(obj: Any, context: str) -> None:
    if isinstance(obj, dict):
        for k, v in obj.items():
            if k in FORBIDDEN_MERGED_KEYS:
                raise InvariantViolationError(f"{context}: forbidden merged provenance/confidence key '{k}'")
            _check_no_forbidden_merged_fields(v, f"{context}.{k}")
    elif isinstance(obj, list):
        for i, v in enumerate(obj):
            _check_no_forbidden_merged_fields(v, f"{context}[{i}]")


def validate_shard_invariants(shard: dict[str, Any], *, strict_schema: bool = True) -> None:
    """Enforce schema version, single-revision edges, non-merged provenance, no unqualified proves,
    and Draft 2020-12 structural compliance.
    """
    if not isinstance(shard, dict):
        raise InvariantViolationError("Shard must be a JSON object")
    schema_ver = shard.get("schema")
    if schema_ver != SUPPORTED_FACT_SCHEMA:
        raise SchemaVersionError(
            f"Unsupported fact schema version {schema_ver!r}; only {SUPPORTED_FACT_SCHEMA!r} is supported"
        )
    revision = shard.get("revision", "")
    if not isinstance(revision, str) or not revision.startswith("rev:"):
        raise InvariantViolationError(f"Invalid shard revision: {revision!r}")
    tc = shard.get("toolchain_digest", "")
    if not isinstance(tc, str) or not tc.startswith("tc:sha256:") or len(tc) != 74:
        raise InvariantViolationError(f"Invalid toolchain_digest: {tc!r}")

    _check_no_forbidden_merged_fields(shard, "shard")

    for ent in shard.get("entities", []):
        eid = ent.get("entity_id", "")
        etype = ent.get("entity_type", "")
        erev = ent.get("revision", "")
        eprov = ent.get("provenance")
        if etype not in ENTITY_TYPES:
            raise InvariantViolationError(f"Unknown entity_type {etype!r} on entity {eid!r}")
        if erev != revision:
            raise InvariantViolationError(
                f"Entity {eid!r} revision {erev!r} does not match shard revision {revision!r}"
            )
        if not isinstance(eprov, str) or eprov not in PROVENANCE_CLASSES:
            raise InvariantViolationError(
                f"Invalid or merged provenance {eprov!r} on entity {eid!r}; must be one of 8 distinct classes"
            )

    for edge in shard.get("edges", []):
        edge_id = edge.get("edge_id", "")
        rel_type = edge.get("rel_type", "")
        if isinstance(rel_type, str) and rel_type.lower() in ("proves", "verifies"):
            raise InvariantViolationError(f"Edge {edge_id!r}: unqualified '{rel_type}' relationship is forbidden")
        if rel_type not in RELATIONSHIP_TYPES:
            raise InvariantViolationError(f"Edge {edge_id!r}: unknown relationship type {rel_type!r}")

        e_rev = edge.get("revision")
        f_rev = edge.get("from_revision")
        t_rev = edge.get("to_revision")
        if not (e_rev == revision and f_rev == revision and t_rev == revision):
            raise InvariantViolationError(
                f"Edge {edge_id!r}: cross-revision edge rejected "
                f"(shard={revision}, edge={e_rev}, from={f_rev}, to={t_rev})"
            )

        prov = edge.get("provenance")
        if not isinstance(prov, str) or prov not in PROVENANCE_CLASSES:
            raise InvariantViolationError(
                f"Edge {edge_id!r}: invalid or merged provenance {prov!r}; must be one of 8 distinct classes"
            )

    if strict_schema:
        validate_fact_shard_schema(shard)


def _is_sqlite_busy(exc: sqlite3.OperationalError) -> bool:
    msg = str(exc).lower()
    return "locked" in msg or "busy" in msg


class FactObjectStore:
    """Concurrency-safe content-addressed shard/manifest object store + SQLite index & query store."""

    def __init__(self, root: Path, ddl_path: Path = DDL_PATH) -> None:
        self.root = Path(root)
        self.shards_dir = self.root / "shards"
        self.manifests_dir = self.root / "manifests"
        self.overlays_dir = self.root / "overlays"
        self.db_path = self.root / "index.sqlite"

        self.shards_dir.mkdir(parents=True, exist_ok=True)
        self.manifests_dir.mkdir(parents=True, exist_ok=True)
        self.overlays_dir.mkdir(parents=True, exist_ok=True)

        # Explicit transaction management (`isolation_level=None`) so every write uses `BEGIN IMMEDIATE`.
        self.conn = sqlite3.connect(str(self.db_path), timeout=30.0, isolation_level=None)
        self.conn.row_factory = sqlite3.Row
        self._init_db(ddl_path)

    def _init_db(self, ddl_path: Path) -> None:
        ddl_text = ddl_path.read_text(encoding="utf-8")
        last_err: Exception | None = None
        for attempt in range(60):
            try:
                self.conn.execute("PRAGMA busy_timeout = 30000;")
                self.conn.execute("PRAGMA foreign_keys = ON;")
                self.conn.execute("PRAGMA journal_mode = WAL;")
                self.conn.execute("PRAGMA synchronous = NORMAL;")
                try:
                    row = self.conn.execute(
                        "SELECT value FROM schema_meta WHERE key = 'ddl_version'"
                    ).fetchone()
                    if row is not None and row["value"] == "1":
                        return
                except sqlite3.OperationalError as exc:
                    if "no such table" not in str(exc).lower():
                        raise
                # Apply DDL (safe & idempotent across concurrent initializers via IF NOT EXISTS + retry)
                self.conn.executescript(ddl_text)
                self.conn.execute("PRAGMA foreign_keys = ON;")
                return
            except sqlite3.OperationalError as exc:
                if _is_sqlite_busy(exc):
                    last_err = exc
                    time.sleep(min(0.005 * (attempt + 1), 0.1) + random.uniform(0.0, 0.005))
                    continue
                raise
        raise FactStoreError(f"Timed out initializing SQLite fact store at {self.db_path}: {last_err}")

    @contextmanager
    def _tx_immediate(self) -> Iterator[sqlite3.Connection]:
        """Acquire a `BEGIN IMMEDIATE` write transaction with bounded busy-retry and clean rollback."""
        last_err: Exception | None = None
        acquired = False
        for attempt in range(60):
            try:
                self.conn.execute("BEGIN IMMEDIATE")
                acquired = True
                break
            except sqlite3.OperationalError as exc:
                if _is_sqlite_busy(exc):
                    last_err = exc
                    time.sleep(min(0.004 * (attempt + 1), 0.08) + random.uniform(0.0, 0.004))
                    continue
                raise
        if not acquired:
            raise FactStoreError(f"Timed out acquiring SQLite BEGIN IMMEDIATE transaction: {last_err}")
        try:
            yield self.conn
            self.conn.execute("COMMIT")
        except BaseException:
            try:
                if self.conn.in_transaction:
                    self.conn.execute("ROLLBACK")
            except sqlite3.Error:
                pass
            raise

    def close(self) -> None:
        self.conn.close()

    def __enter__(self) -> "FactObjectStore":
        return self

    def __exit__(self, *exc: Any) -> None:
        self.close()

    def canonicalize_shard(self, shard: dict[str, Any]) -> dict[str, Any]:
        """Sort entities and edges deterministically for byte-identical shard digests."""
        out = dict(shard)
        out["entities"] = sorted(shard.get("entities", []), key=lambda e: (e["entity_id"], e["provenance"]))
        out["edges"] = sorted(shard.get("edges", []), key=lambda e: (e["edge_id"], e["rel_type"], e["provenance"]))
        return out

    def write_shard(
        self,
        shard: dict[str, Any],
        now_unix_s: int | None = None,
        *,
        strict_schema: bool = True,
    ) -> tuple[str, bool]:
        """Validate, canonicalize, and atomically write a shard blob with structural sharing.

        Safe under concurrent writers of the exact same digest and crash-recoverable between
        blob file installation and SQLite metadata commit.

        Returns `(shard_digest, wrote_new)` where `wrote_new` is True if either the blob file
        or its SQLite metadata row was newly installed.
        """
        validate_shard_invariants(shard, strict_schema=strict_schema)
        canon = self.canonicalize_shard(shard)
        raw = canonical_json_bytes(canon)
        hex_digest = sha256_hex(raw)
        shard_digest = f"sha256:{hex_digest}"
        blob_rel = f"shards/{hex_digest}.json"
        blob_path = self.root / blob_rel

        sk = canon.get("shard_key")
        if sk:
            shard_key_digest = compute_shard_key_digest(
                sk["package_source_digest"],
                sk.get("dependency_interface_digests", {}),
                sk["toolchain_digest"],
                sk["schema_version"],
            )
        else:
            shard_key_digest = shard_digest

        wrote_blob = atomic_write_bytes(
            blob_path,
            raw,
            skip_if_exists=True,
            expected_sha256_hex=hex_digest,
        )

        ts = int(time.time()) if now_unix_s is None else now_unix_s
        with self._tx_immediate() as conn:
            cur = conn.execute(
                """INSERT INTO shards(
                    shard_digest, package, revision, toolchain_digest, fact_schema,
                    shard_key_digest, blob_path, byte_size, entity_count, edge_count, created_at_unix_s
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(shard_digest) DO NOTHING""",
                (
                    shard_digest,
                    canon["package"],
                    canon["revision"],
                    canon["toolchain_digest"],
                    canon["schema"],
                    shard_key_digest,
                    blob_rel,
                    len(raw),
                    len(canon["entities"]),
                    len(canon["edges"]),
                    ts,
                ),
            )
            inserted_row = cur.rowcount == 1
        return shard_digest, (wrote_blob or inserted_row)

    def read_shard(self, shard_digest: str) -> dict[str, Any]:
        if not shard_digest.startswith("sha256:") or len(shard_digest) != 71:
            raise InvariantViolationError(f"Invalid shard digest: {shard_digest!r}")
        hex_part = shard_digest.split(":", 1)[1]
        blob_path = self.shards_dir / f"{hex_part}.json"
        raw = blob_path.read_bytes()
        actual = f"sha256:{sha256_hex(raw)}"
        if actual != shard_digest:
            raise InvariantViolationError(f"Corrupt shard blob {blob_path}: expected {shard_digest}, got {actual}")
        return json.loads(raw.decode("utf-8"))

    def ingest_shard_into_query_store(
        self,
        shard_digest: str,
        target_revision: str | None = None,
    ) -> tuple[int, int]:
        """Load a validated shard into the SQLite query tables (entities + edges) atomically."""
        shard = self.read_shard(shard_digest)
        validate_shard_invariants(shard)
        rev = target_revision or shard["revision"]
        pkg = shard["package"]

        ent_count = 0
        edge_count = 0
        with self._tx_immediate() as conn:
            for ent in shard["entities"]:
                props = ent["properties"]
                conn.execute(
                    """INSERT OR IGNORE INTO entities(
                        revision, entity_id, entity_type, package, provenance,
                        logical_id, interface_digest, body_digest, closure_digest,
                        provenance_meta_json, properties_json, shard_digest
                    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)""",
                    (
                        rev,
                        ent["entity_id"],
                        ent["entity_type"],
                        props.get("package", pkg),
                        ent["provenance"],
                        props.get("logical_id"),
                        props.get("interface_digest"),
                        props.get("body_digest"),
                        props.get("closure_digest"),
                        json.dumps(ent["provenance_meta"], sort_keys=True) if "provenance_meta" in ent else None,
                        json.dumps(props, sort_keys=True),
                        shard_digest,
                    ),
                )
                ent_count += 1

            for edge in shard["edges"]:
                edge_rev = rev if target_revision is not None else edge["revision"]
                from_rev = rev if target_revision is not None else edge["from_revision"]
                to_rev = rev if target_revision is not None else edge["to_revision"]
                if not (edge_rev == from_rev == to_rev):
                    raise InvariantViolationError(f"Cross-revision edge rejected during ingestion: {edge['edge_id']}")
                conn.execute(
                    """INSERT OR IGNORE INTO edges(
                        revision, edge_id, rel_type, from_revision, from_id, to_revision, to_id,
                        provenance, provenance_meta_json, properties_json, shard_digest
                    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)""",
                    (
                        edge_rev,
                        edge["edge_id"],
                        edge["rel_type"],
                        from_rev,
                        edge["from_id"],
                        to_rev,
                        edge["to_id"],
                        edge["provenance"],
                        json.dumps(edge["provenance_meta"], sort_keys=True) if "provenance_meta" in edge else None,
                        json.dumps(edge.get("properties", {}), sort_keys=True),
                        shard_digest,
                    ),
                )
                edge_count += 1

        return ent_count, edge_count

    def publish_manifest(
        self,
        revision: str,
        toolchain_digest: str,
        package_shards: dict[str, str],
        knowledge_layer: str | None = None,
        parent_revision: str | None = None,
        secret_key: bytes | None = None,
        key_id: str = "publish-pipeline-v1",
        ingest_query_store: bool = True,
        now_unix_s: int | None = None,
    ) -> dict[str, Any]:
        """Publish an immutable accepted manifest atomically and idempotently."""
        manifest = build_graph_manifest(
            revision=revision,
            toolchain_digest=toolchain_digest,
            shards=package_shards,
            knowledge_layer=knowledge_layer,
            parent_revision=parent_revision,
            secret_key=secret_key,
            key_id=key_id,
            validate=True,
        )
        manifest_digest = verify_manifest_integrity(manifest, secret_key=secret_key)
        hex_part = manifest_digest.split(":")[-1]
        blob_rel = f"manifests/{hex_part}.json"
        blob_path = self.root / blob_rel
        raw = serialize_graph_manifest(manifest, validate=False)

        loaded_shards: list[tuple[str, str, dict[str, Any]]] = []
        if ingest_query_store:
            for pkg, sd in sorted(package_shards.items()):
                loaded_shards.append((pkg, sd, self.read_shard(sd)))

        # Install manifest blob via private tempfile + fsync + os.replace BEFORE DB commit
        atomic_write_bytes(blob_path, raw, skip_if_exists=True)

        ts = int(time.time()) if now_unix_s is None else now_unix_s
        sig = manifest.get("signature") or {}
        with self._tx_immediate() as conn:
            for pkg, sd in sorted(package_shards.items()):
                row = conn.execute("SELECT shard_digest FROM shards WHERE shard_digest = ?", (sd,)).fetchone()
                if row is None:
                    raise InvariantViolationError(f"Cannot publish manifest: missing shard {sd} for package {pkg}")

            conn.execute(
                """INSERT INTO manifests(
                    manifest_digest, revision, toolchain_digest, fact_schema,
                    knowledge_layer_digest, parent_revision, signature_alg,
                    signature_key_id, signature_hex, blob_path, created_at_unix_s
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(manifest_digest) DO NOTHING""",
                (
                    manifest_digest,
                    revision,
                    toolchain_digest,
                    SUPPORTED_FACT_SCHEMA,
                    knowledge_layer,
                    parent_revision,
                    sig.get("algorithm"),
                    sig.get("key_id"),
                    sig.get("signature_hex"),
                    blob_rel,
                    ts,
                ),
            )
            conn.execute(
                """INSERT INTO revision_index(revision, toolchain_digest, manifest_digest, accepted)
                VALUES (?, ?, ?, 1)
                ON CONFLICT(revision, toolchain_digest) DO UPDATE SET
                    manifest_digest = excluded.manifest_digest,
                    accepted = excluded.accepted""",
                (revision, toolchain_digest, manifest_digest),
            )
            for pkg, sd in sorted(package_shards.items()):
                conn.execute(
                    """INSERT INTO manifest_shards(manifest_digest, package, shard_digest)
                    VALUES (?, ?, ?)
                    ON CONFLICT(manifest_digest, package) DO NOTHING""",
                    (manifest_digest, pkg, sd),
                )

            if ingest_query_store:
                for pkg, sd, shard in loaded_shards:
                    for ent in shard["entities"]:
                        props = ent["properties"]
                        conn.execute(
                            """INSERT OR IGNORE INTO entities(
                                revision, entity_id, entity_type, package, provenance,
                                logical_id, interface_digest, body_digest, closure_digest,
                                provenance_meta_json, properties_json, shard_digest
                            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)""",
                            (
                                revision,
                                ent["entity_id"],
                                ent["entity_type"],
                                props.get("package", pkg),
                                ent["provenance"],
                                props.get("logical_id"),
                                props.get("interface_digest"),
                                props.get("body_digest"),
                                props.get("closure_digest"),
                                json.dumps(ent["provenance_meta"], sort_keys=True) if "provenance_meta" in ent else None,
                                json.dumps(props, sort_keys=True),
                                sd,
                            ),
                        )
                for pkg, sd, shard in loaded_shards:
                    for edge in shard["edges"]:
                        conn.execute(
                            """INSERT OR IGNORE INTO edges(
                                revision, edge_id, rel_type, from_revision, from_id, to_revision, to_id,
                                provenance, provenance_meta_json, properties_json, shard_digest
                            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)""",
                            (
                                revision,
                                edge["edge_id"],
                                edge["rel_type"],
                                revision,
                                edge["from_id"],
                                revision,
                                edge["to_id"],
                                edge["provenance"],
                                json.dumps(edge["provenance_meta"], sort_keys=True) if "provenance_meta" in edge else None,
                                json.dumps(edge.get("properties", {}), sort_keys=True),
                                sd,
                            ),
                        )

        return manifest

    def lookup_manifest(
        self, revision: str, toolchain_digest: str, secret_key: bytes | None = None
    ) -> dict[str, Any] | None:
        row = self.conn.execute(
            "SELECT manifest_digest FROM revision_index WHERE revision = ? AND toolchain_digest = ?",
            (revision, toolchain_digest),
        ).fetchone()
        if row is None:
            return None
        return self.read_manifest(row["manifest_digest"], secret_key=secret_key)

    def read_manifest(self, manifest_digest: str, secret_key: bytes | None = None) -> dict[str, Any]:
        hex_part = manifest_digest.split(":")[-1]
        blob_path = self.manifests_dir / f"{hex_part}.json"
        manifest = json.loads(blob_path.read_text(encoding="utf-8"))
        verified = verify_manifest_integrity(manifest, secret_key=secret_key)
        if verified != manifest_digest:
            raise InvariantViolationError(f"Manifest path/digest mismatch: {manifest_digest} != {verified}")
        return manifest

    def create_candidate_overlay(
        self,
        candidate_id: str,
        base_manifest_digest: str,
        overlay_shards: dict[str, dict[str, Any]],
        ttl_s: int = 3600,
        now_unix_s: int | None = None,
    ) -> dict[str, Any]:
        """Create an ephemeral candidate overlay over an accepted base manifest."""
        base_manifest = self.read_manifest(base_manifest_digest)
        ts = int(time.time()) if now_unix_s is None else now_unix_s
        expires_at = ts + ttl_s

        cand_dir = self.overlays_dir / candidate_id.replace(":", "_")
        cand_dir.mkdir(parents=True, exist_ok=True)

        overlay_digests: dict[str, str] = {}
        for pkg, shard_doc in sorted(overlay_shards.items()):
            sd, _ = self.write_shard(shard_doc, now_unix_s=ts)
            overlay_digests[pkg] = sd
            atomic_write_bytes(cand_dir / f"{pkg.replace('/', '__')}.digest", (sd + "\n").encode("utf-8"))

        with self._tx_immediate() as conn:
            conn.execute(
                """INSERT INTO candidate_overlays(
                    candidate_id, base_manifest_digest, base_revision, toolchain_digest,
                    status, created_at_unix_s, expires_at_unix_s
                ) VALUES (?, ?, ?, ?, 'active', ?, ?)
                ON CONFLICT(candidate_id) DO UPDATE SET
                    base_manifest_digest = excluded.base_manifest_digest,
                    base_revision = excluded.base_revision,
                    toolchain_digest = excluded.toolchain_digest,
                    status = 'active',
                    created_at_unix_s = excluded.created_at_unix_s,
                    expires_at_unix_s = excluded.expires_at_unix_s""",
                (
                    candidate_id,
                    base_manifest_digest,
                    base_manifest["revision"],
                    base_manifest["toolchain_digest"],
                    ts,
                    expires_at,
                ),
            )
            for pkg, sd in overlay_digests.items():
                conn.execute(
                    """INSERT INTO candidate_overlay_shards(candidate_id, package, shard_digest)
                    VALUES (?, ?, ?)
                    ON CONFLICT(candidate_id, package) DO UPDATE SET shard_digest = excluded.shard_digest""",
                    (candidate_id, pkg, sd),
                )

        merged_shards = dict(base_manifest["shards"])
        merged_shards.update(overlay_digests)
        overlay_manifest = build_graph_manifest(
            revision=base_manifest["revision"],
            toolchain_digest=base_manifest["toolchain_digest"],
            shards=merged_shards,
            knowledge_layer=base_manifest.get("knowledge_layer"),
            overlay={
                "candidate_id": candidate_id,
                "base_manifest_digest": base_manifest_digest,
                "expires_at_unix_s": expires_at,
            },
            validate=True,
        )
        atomic_write_bytes(cand_dir / "overlay-manifest.json", serialize_graph_manifest(overlay_manifest, validate=False))
        return overlay_manifest

    def resolve_candidate_overlay(self, candidate_id: str, now_unix_s: int | None = None) -> dict[str, str]:
        """Return effective package->shard_digest map for an active non-expired candidate overlay."""
        ts = int(time.time()) if now_unix_s is None else now_unix_s
        row = self.conn.execute(
            "SELECT * FROM candidate_overlays WHERE candidate_id = ?", (candidate_id,)
        ).fetchone()
        if row is None:
            raise FactStoreError(f"Unknown candidate overlay: {candidate_id}")
        if row["status"] != "active" or ts > row["expires_at_unix_s"]:
            raise FactStoreError(f"Candidate overlay {candidate_id} is expired or inactive (status={row['status']})")
        base_manifest = self.read_manifest(row["base_manifest_digest"])
        effective = dict(base_manifest["shards"])
        for ov in self.conn.execute(
            "SELECT package, shard_digest FROM candidate_overlay_shards WHERE candidate_id = ?",
            (candidate_id,),
        ):
            effective[ov["package"]] = ov["shard_digest"]
        return dict(sorted(effective.items()))

    def expire_and_gc_overlays(self, now_unix_s: int | None = None) -> dict[str, int]:
        """Expire abandoned/TTL-exceeded candidate overlays and GC unreferenced shards.

        Shards referenced by ANY accepted manifest are NEVER collected.
        """
        ts = int(time.time()) if now_unix_s is None else now_unix_s
        expired_ids: list[str] = []
        orphan_paths: list[Path] = []
        with self._tx_immediate() as conn:
            expired_rows = conn.execute(
                "SELECT candidate_id FROM candidate_overlays WHERE status = 'active' AND expires_at_unix_s < ?",
                (ts,),
            ).fetchall()
            expired_ids = [r["candidate_id"] for r in expired_rows]

            for cid in expired_ids:
                conn.execute("UPDATE candidate_overlays SET status = 'expired' WHERE candidate_id = ?", (cid,))
                conn.execute("DELETE FROM candidate_overlay_shards WHERE candidate_id = ?", (cid,))

            orphans = conn.execute(
                """SELECT shard_digest, blob_path FROM shards
                   WHERE shard_digest NOT IN (SELECT shard_digest FROM manifest_shards)
                     AND shard_digest NOT IN (SELECT shard_digest FROM candidate_overlay_shards)"""
            ).fetchall()
            for row in orphans:
                conn.execute("DELETE FROM shards WHERE shard_digest = ?", (row["shard_digest"],))
                orphan_paths.append(self.root / row["blob_path"])

        for cid in expired_ids:
            cand_dir = self.overlays_dir / cid.replace(":", "_")
            if cand_dir.exists():
                shutil.rmtree(cand_dir)
        for blob_path in orphan_paths:
            if blob_path.exists():
                try:
                    blob_path.unlink()
                except FileNotFoundError:
                    pass

        return {"expired_overlays": len(expired_ids), "gc_shards": len(orphan_paths)}

    def record_evidence(self, record: dict[str, Any]) -> str:
        validate_evidence_schema(record)
        res = record["result"]
        cacheable = record.get("cacheable", res not in ("timeout", "tool-error", "cancelled"))
        if res in ("timeout", "tool-error", "cancelled") and cacheable:
            raise InvariantViolationError(f"Result {res!r} can never be cacheable")
        with self._tx_immediate() as conn:
            conn.execute(
                """INSERT INTO evidence_records(
                    evidence_id, candidate_id, closure_digest, obligation, specification_digest,
                    method, toolchain_digest, result, receipt_digest, cache_key, cacheable,
                    superseded, superseded_by, record_json
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(evidence_id) DO NOTHING""",
                (
                    record["evidence_id"],
                    record["subject"]["candidate"],
                    record["subject"]["closure_digest"],
                    record["claim"]["obligation"],
                    record["claim"]["specification_digest"],
                    record["method"],
                    record["toolchain_digest"],
                    res,
                    record["receipt_digest"],
                    record.get("cache_key"),
                    1 if cacheable else 0,
                    1 if record.get("superseded", False) else 0,
                    record.get("superseded_by"),
                    canonical_json_bytes(record).decode("utf-8"),
                ),
            )
        return record["evidence_id"]

    def find_definitions(
        self,
        revision: str,
        name: str | None = None,
        package: str | None = None,
        kind: str | None = None,
    ) -> list[dict[str, Any]]:
        rows = self.conn.execute(
            """SELECT entity_id, entity_type, package, provenance, logical_id,
                      interface_digest, body_digest, closure_digest, properties_json
               FROM entities
               WHERE revision = ? AND entity_type IN ('LogicalDefinition', 'DefinitionVersion')
               ORDER BY entity_id""",
            (revision,),
        ).fetchall()
        results: list[dict[str, Any]] = []
        for r in rows:
            props = json.loads(r["properties_json"])
            if name and name not in props.get("name", "") and name not in (r["logical_id"] or ""):
                continue
            if package and r["package"] != package:
                continue
            if kind and props.get("kind") != kind:
                continue
            results.append({
                "entity_id": r["entity_id"],
                "entity_type": r["entity_type"],
                "package": r["package"],
                "provenance": r["provenance"],
                "logical_id": r["logical_id"],
                "interface_digest": r["interface_digest"],
                "body_digest": r["body_digest"],
                "closure_digest": r["closure_digest"],
                "properties": props,
            })
        return results

    def traverse_edges(
        self,
        revision: str,
        start_id: str,
        direction: str,
        rel_types: tuple[str, ...] = ("DEPENDS_ON", "CALLS"),
        max_depth: int = 3,
        provenance_filter: tuple[str, ...] | None = None,
    ) -> list[dict[str, Any]]:
        """Bounded BFS traversal over single-revision edges, preserving distinct provenance classes."""
        visited: set[str] = {start_id}
        frontier: list[tuple[str, int]] = [(start_id, 0)]
        hits: list[dict[str, Any]] = []

        placeholders = ",".join("?" for _ in rel_types)
        while frontier:
            cur_id, depth = frontier.pop(0)
            if depth >= max_depth:
                continue
            if direction == "out":
                sql = f"SELECT * FROM edges WHERE revision = ? AND from_id = ? AND rel_type IN ({placeholders}) ORDER BY edge_id"
            else:
                sql = f"SELECT * FROM edges WHERE revision = ? AND to_id = ? AND rel_type IN ({placeholders}) ORDER BY edge_id"
            rows = self.conn.execute(sql, (revision, cur_id, *rel_types)).fetchall()
            for r in rows:
                if provenance_filter and r["provenance"] not in provenance_filter:
                    continue
                nxt = r["to_id"] if direction == "out" else r["from_id"]
                hits.append({
                    "depth": depth + 1,
                    "edge_id": r["edge_id"],
                    "rel_type": r["rel_type"],
                    "from_id": r["from_id"],
                    "to_id": r["to_id"],
                    "provenance": r["provenance"],
                    "properties": json.loads(r["properties_json"]),
                })
                if nxt not in visited:
                    visited.add(nxt)
                    frontier.append((nxt, depth + 1))
        return hits

    def export_revision_snapshot(self, revision: str) -> dict[str, Any]:
        """Export all entities and edges of a single revision in canonical order (for Neo4j/SCIP exporters)."""
        ents = []
        for r in self.conn.execute(
            "SELECT * FROM entities WHERE revision = ? ORDER BY entity_id, provenance", (revision,)
        ):
            ent: dict[str, Any] = {
                "entity_id": r["entity_id"],
                "entity_type": r["entity_type"],
                "revision": r["revision"],
                "provenance": r["provenance"],
                "properties": json.loads(r["properties_json"]),
            }
            if r["provenance_meta_json"]:
                ent["provenance_meta"] = json.loads(r["provenance_meta_json"])
            ents.append(ent)

        edges = []
        for r in self.conn.execute(
            "SELECT * FROM edges WHERE revision = ? ORDER BY edge_id, rel_type, provenance", (revision,)
        ):
            edge: dict[str, Any] = {
                "edge_id": r["edge_id"],
                "rel_type": r["rel_type"],
                "revision": r["revision"],
                "from_revision": r["from_revision"],
                "from_id": r["from_id"],
                "to_revision": r["to_revision"],
                "to_id": r["to_id"],
                "provenance": r["provenance"],
                "properties": json.loads(r["properties_json"]),
            }
            if r["provenance_meta_json"]:
                edge["provenance_meta"] = json.loads(r["provenance_meta_json"])
            edges.append(edge)

        return {"revision": revision, "entities": ents, "edges": edges}


def main() -> int:
    parser = argparse.ArgumentParser(description="MoonBit Agentic Platform Fact & Object Store CLI")
    parser.add_argument("--store", type=Path, required=False, help="Path to object store directory")
    sub = parser.add_subparsers(dest="cmd", required=True)

    sub.add_parser("init", help="Initialize SQLite fact store and object store layout")
    p_ingest = sub.add_parser("write-shard", help="Validate and write a fact shard JSON file")
    p_ingest.add_argument("shard_file", type=Path)

    p_pub = sub.add_parser("publish", help="Publish a manifest from package=shard_digest pairs")
    p_pub.add_argument("--revision", required=True)
    p_pub.add_argument("--toolchain", required=True)
    p_pub.add_argument("--shard", action="append", default=[], help="pkg=sha256:...")

    p_find = sub.add_parser("find", help="Find definitions in a revision")
    p_find.add_argument("--revision", required=True)
    p_find.add_argument("--name")
    p_find.add_argument("--package")
    p_find.add_argument("--kind")

    p_deps = sub.add_parser("deps", help="Traverse dependencies or dependents")
    p_deps.add_argument("--revision", required=True)
    p_deps.add_argument("--def-id", required=True)
    p_deps.add_argument("--direction", choices=("out", "in"), default="out")
    p_deps.add_argument("--depth", type=int, default=3)

    p_gc = sub.add_parser("gc-overlays", help="Expire overlays and GC unreferenced shards")
    p_gc.add_argument("--now", type=int, default=None)

    p_val = sub.add_parser("validate-json", help="Validate a JSON artifact against its v1 Draft 2020-12 schema")
    p_val.add_argument("json_file", type=Path)
    p_val.add_argument("--schema", default=None, help="Expected schema id (auto-detected if omitted)")
    p_val.add_argument("--require-jsonschema", action="store_true")

    args = parser.parse_args()
    if args.cmd == "validate-json":
        doc = json.loads(args.json_file.read_text(encoding="utf-8"))
        validate_schema(doc, expected_schema=args.schema, require_jsonschema=args.require_jsonschema)
        print(json.dumps({"status": "valid", "schema": doc.get("schema"), "file": str(args.json_file)}))
        return 0

    if args.store is None:
        parser.error("--store is required for object store commands")

    with FactObjectStore(args.store) as store:
        if args.cmd == "init":
            print(json.dumps({"status": "ok", "store": str(args.store)}))
        elif args.cmd == "write-shard":
            doc = json.loads(args.shard_file.read_text(encoding="utf-8"))
            digest, wrote = store.write_shard(doc)
            print(json.dumps({"shard_digest": digest, "wrote_new": wrote}))
        elif args.cmd == "publish":
            pkg_shards = {}
            for item in args.shard:
                pkg, dig = item.split("=", 1)
                pkg_shards[pkg] = dig
            man = store.publish_manifest(args.revision, args.toolchain, pkg_shards)
            print(json.dumps(man, sort_keys=True))
        elif args.cmd == "find":
            res = store.find_definitions(args.revision, name=args.name, package=args.package, kind=args.kind)
            print(json.dumps(res, sort_keys=True))
        elif args.cmd == "deps":
            res = store.traverse_edges(args.revision, args.def_id, args.direction, max_depth=args.depth)
            print(json.dumps(res, sort_keys=True))
        elif args.cmd == "gc-overlays":
            res = store.expire_and_gc_overlays(now_unix_s=args.now)
            print(json.dumps(res, sort_keys=True))
    return 0


if __name__ == "__main__":
    sys.exit(main())
