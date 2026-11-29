#!/usr/bin/env python3
"""End-to-end tests for libs/facts/tools/fact_store.py & schema_codecs.py:
- Content-addressed object store layout (shards/<sha256>.json, manifests/<sha256>.json, index.sqlite)
- Structural sharing (editing 1 of 3 packages writes 1 new shard + 1 new manifest, reuses untouched shards)
- Candidate overlays (base manifest + local override, active resolution, clean TTL expiry & orphan GC)
- Strict ingestion checks (cross-revision edges, merged provenance, unqualified proves, digest/HMAC verification)
- Schema versioning & forward-compat rejection (v1 valid, v2 rejected)
- P1-04 / C11: Multi-process concurrent writer stress test + crash-between-file-and-DB recovery test
- P0-07 / C08: Reusable Draft 2020-12 serializer/validator helpers across all 4 v1 contracts
"""

from __future__ import annotations

import copy
import json
import multiprocessing
import sqlite3
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import fact_store as fs  # noqa: E402


REV1 = "rev:" + "1" * 40
REV2 = "rev:" + "2" * 40
TC1 = "tc:sha256:" + "a" * 64
HMAC_KEY = b"test-publish-pipeline-key-32bytes!"


def make_pkg_shard(revision: str, pkg: str, body_hex_char: str, extra_edge_to: str | None = None) -> dict:
    if_dig = f"if:sha256:{body_hex_char * 64}"
    body_dig = f"body:sha256:{body_hex_char * 64}"
    cl_dig = f"cl:sha256:{body_hex_char * 64}"
    lid = f"def:{pkg}/fn/run"
    vid = f"ver:{pkg}:run:{body_hex_char * 8}"
    ents = [
        fs.build_entity_record(
            entity_id=lid,
            entity_type="LogicalDefinition",
            revision=revision,
            provenance="compiler_resolved",
            properties={
                "logical_id": lid,
                "package": pkg,
                "kind": "fn",
                "name": "run",
                "visibility": "pub",
                "span": {"file_path": f"packages/{pkg}/lib.mbt", "start_line": 1, "start_col": 0, "end_line": 1, "end_col": 3},
            },
        ),
        fs.build_entity_record(
            entity_id=vid,
            entity_type="DefinitionVersion",
            revision=revision,
            provenance="compiler_resolved",
            properties={
                "logical_id": lid,
                "interface_digest": if_dig,
                "body_digest": body_dig,
                "closure_digest": cl_dig,
                "package": pkg,
                "signature": f"pub fn {pkg}_run() -> Unit",
                "doc_comment": f"Run handler for {pkg}.",
                "span": {"file_path": f"packages/{pkg}/lib.mbt", "start_line": 1, "start_col": 0, "end_line": 5, "end_col": 1},
            },
        ),
    ]
    edges = [
        fs.build_edge_record(
            edge_id=f"edge:{pkg}:ver",
            rel_type="VERSION_OF",
            revision=revision,
            from_id=vid,
            to_id=lid,
            provenance="compiler_resolved",
        )
    ]
    if extra_edge_to:
        edges.append(
            fs.build_edge_record(
                edge_id=f"edge:{pkg}:calls:compiler",
                rel_type="CALLS",
                revision=revision,
                from_id=vid,
                to_id=extra_edge_to,
                provenance="compiler_resolved",
                properties={"call_site_file": f"packages/{pkg}/lib.mbt", "call_site_line": 3, "call_site_col": 4},
            )
        )
        # Same endpoints with a SECOND provenance class: MUST remain distinct, NEVER merged!
        edges.append(
            fs.build_edge_record(
                edge_id=f"edge:{pkg}:calls:llm",
                rel_type="CALLS",
                revision=revision,
                from_id=vid,
                to_id=extra_edge_to,
                provenance="llm_inferred",
                provenance_meta={"model_id": "graphify-v1", "prompt_version": "p1"},
            )
        )
    return fs.build_fact_shard(
        revision=revision,
        toolchain_digest=TC1,
        package=pkg,
        entities=ents,
        edges=edges,
        shard_key={
            "package_source_digest": f"sha256:{body_hex_char * 64}",
            "dependency_interface_digests": {},
            "toolchain_digest": TC1,
            "schema_version": fs.SUPPORTED_FACT_SCHEMA,
        },
    )


def _concurrent_writer_worker(args: tuple[str, int, int]) -> tuple[int, list[str], str]:
    """Subprocess worker for P1-04 / C11 concurrent write & publish race stress test."""
    store_dir_str, worker_idx, rounds = args
    store_dir = Path(store_dir_str)
    s_clock = make_pkg_shard(REV1, "clock", "a")
    s_auth = make_pkg_shard(REV1, "auth", "b", extra_edge_to="ver:clock:run:aaaaaaaa")
    s_api = make_pkg_shard(REV1, "api", "c", extra_edge_to="ver:auth:run:bbbbbbbb")

    digests: list[str] = []
    last_man_digest = ""
    for r in range(rounds):
        with fs.FactObjectStore(store_dir) as store:
            d_clock, _ = store.write_shard(s_clock, now_unix_s=3000 + r)
            d_auth, _ = store.write_shard(s_auth, now_unix_s=3000 + r)
            d_api, _ = store.write_shard(s_api, now_unix_s=3000 + r)
            man = store.publish_manifest(
                REV1,
                TC1,
                {"clock": d_clock, "auth": d_auth, "api": d_api},
                secret_key=HMAC_KEY,
                key_id="concurrent-pub",
                now_unix_s=3000 + r,
            )
            digests = [d_clock, d_auth, d_api]
            last_man_digest = man["manifest_digest"]
    return worker_idx, digests, last_man_digest


def test_multiprocess_concurrency_and_crash_recovery() -> int:
    """Verify P1-04 / C11:
    1. 8 independent processes concurrently writing the exact same shard digests & manifest
       across 5 rounds produce zero FileNotFoundError/IntegrityError/OperationalError and zero
       leftover .tmp files.
    2. Crash-between-file-and-DB recovery: shard & manifest blobs pre-installed on disk with
       no SQLite rows are recovered cleanly and idempotently on the next write/publish.
    """
    checks = 0
    # 1. Multi-process concurrent race test
    with tempfile.TemporaryDirectory(prefix="mbt-facts-mp-") as td:
        store_dir = Path(td) / "objstore"
        ctx = multiprocessing.get_context("spawn")
        num_workers = 8
        rounds = 5
        with ctx.Pool(processes=num_workers) as pool:
            results = pool.map(
                _concurrent_writer_worker,
                [(str(store_dir), i, rounds) for i in range(num_workers)],
            )

        assert len(results) == num_workers
        all_digests = {tuple(r[1]) for r in results}
        all_mans = {r[2] for r in results}
        assert len(all_digests) == 1, f"Divergent shard digests under concurrency: {all_digests}"
        assert len(all_mans) == 1, f"Divergent manifest digests under concurrency: {all_mans}"

        # Zero leftover temp files anywhere in the object store
        leftover_tmps = list(store_dir.rglob("*.tmp"))
        assert not leftover_tmps, f"Leftover temp files after concurrent writes: {leftover_tmps}"

        # Exact expected counts and integrity verification
        assert len(list((store_dir / "shards").glob("*.json"))) == 3
        assert len(list((store_dir / "manifests").glob("*.json"))) == 1
        with fs.FactObjectStore(store_dir) as store:
            man = store.lookup_manifest(REV1, TC1, secret_key=HMAC_KEY)
            assert man is not None and man["manifest_digest"] == next(iter(all_mans))
            for sd in next(iter(all_digests)):
                # Verifies SHA-256 of every blob on disk matches its digest
                _ = store.read_shard(sd)
            snap = store.export_revision_snapshot(REV1)
            assert len(snap["entities"]) == 6
            assert len(snap["edges"]) == 7  # 3 VERSION_OF + 2 CALLS(auth->clock) + 2 CALLS(api->auth)
        checks += 1

    # 2. Crash-between-file-and-DB recovery test
    with tempfile.TemporaryDirectory(prefix="mbt-facts-crash-") as td:
        store_dir = Path(td) / "objstore"
        with fs.FactObjectStore(store_dir) as store:
            s_clock = make_pkg_shard(REV1, "clock", "a")
            raw_shard = fs.serialize_fact_shard(s_clock)
            shard_hex = fs.sha256_hex(raw_shard)
            shard_digest = f"sha256:{shard_hex}"
            # Simulate crash AFTER atomic blob install but BEFORE SQLite insert!
            fs.atomic_write_bytes(store_dir / "shards" / f"{shard_hex}.json", raw_shard)

            # Confirm DB does NOT have the shard yet
            row_before = store.conn.execute(
                "SELECT shard_digest FROM shards WHERE shard_digest = ?", (shard_digest,)
            ).fetchone()
            assert row_before is None

            # Next writer heals DB idempotently without error!
            recovered_digest, wrote_new = store.write_shard(s_clock, now_unix_s=4000)
            assert recovered_digest == shard_digest
            assert wrote_new is True  # DB row was newly inserted to heal the crash

            # Subsequent write sees BOTH blob and DB row -> wrote_new is False
            again_digest, wrote_again = store.write_shard(s_clock, now_unix_s=4001)
            assert again_digest == shard_digest and wrote_again is False

            # Simulate crash AFTER manifest blob install but BEFORE SQLite manifest commit!
            pre_man = fs.build_graph_manifest(REV1, TC1, {"clock": shard_digest}, secret_key=HMAC_KEY, key_id="crash-k")
            man_hex = pre_man["manifest_digest"].split(":")[-1]
            fs.atomic_write_bytes(store_dir / "manifests" / f"{man_hex}.json", fs.serialize_graph_manifest(pre_man))
            assert store.lookup_manifest(REV1, TC1, secret_key=HMAC_KEY) is None

            # Next publish_manifest heals SQLite manifest + revision_index + query tables cleanly!
            healed = store.publish_manifest(REV1, TC1, {"clock": shard_digest}, secret_key=HMAC_KEY, key_id="crash-k")
            assert healed["manifest_digest"] == pre_man["manifest_digest"]
            looked = store.lookup_manifest(REV1, TC1, secret_key=HMAC_KEY)
            assert looked is not None and looked["manifest_digest"] == pre_man["manifest_digest"]
            defs = store.find_definitions(REV1, package="clock")
            assert len(defs) == 2
        checks += 1

    return checks


def test_reusable_schema_serializers_and_c08_regressions() -> int:
    """Verify P0-07 / C08: reusable builders & validators pass Draft 2020-12 and reject every C08 defect."""
    checks = 0
    try:
        import jsonschema  # noqa: F401
        has_js = True
    except ImportError:
        has_js = False

    # 1. Valid Fact Shard via reusable serializer + C08 extra-field rejections
    shard = make_pkg_shard(REV1, "auth", "a")
    raw_shard = fs.serialize_fact_shard(shard, validate=True, require_jsonschema=has_js)
    fs.validate_fact_shard_schema(json.loads(raw_shard), require_jsonschema=has_js)
    checks += 1

    # C08 regression: stray 'body' field inside DefinitionVersion.properties MUST be rejected
    bad_dv = copy.deepcopy(shard)
    bad_dv["entities"][1]["properties"]["body"] = "pub fn run() {}"
    try:
        fs.validate_fact_shard_schema(bad_dv, require_jsonschema=has_js)
        raise AssertionError("Stray 'body' in DefinitionVersion.properties must fail schema validation")
    except fs.SchemaValidationError:
        checks += 1

    # C08 regression: ad-hoc ProofObligation fields ('file', 'line', 'body') MUST be rejected
    bad_ob = copy.deepcopy(shard)
    bad_ob["entities"].append({
        "entity_id": "ob:auth:test:0",
        "entity_type": "ProofObligation",
        "revision": REV1,
        "provenance": "parser_extracted",
        "properties": {"package": "auth", "name": "t", "kind": "test", "file": "a.mbt", "line": 1, "body": "..."},
    })
    try:
        fs.validate_fact_shard_schema(bad_ob, require_jsonschema=has_js)
        raise AssertionError("Ad-hoc ProofObligation properties must fail schema validation")
    except fs.SchemaValidationError:
        checks += 1

    # 2. Valid Graph Manifest via reusable serializer
    man = fs.build_graph_manifest(
        REV1, TC1, {"auth": fs.compute_shard_digest(shard)},
        secret_key=HMAC_KEY, key_id="k1", require_jsonschema=has_js,
    )
    raw_man = fs.serialize_graph_manifest(man, validate=True, require_jsonschema=has_js)
    fs.validate_graph_manifest_schema(json.loads(raw_man), require_jsonschema=has_js)
    checks += 1

    # 3. Valid Evidence via reusable serializer + C08 regressions (file path definition, invalid method)
    ev = fs.build_evidence_record(
        candidate="cand:0001",
        closure_digest="cl:sha256:" + "d" * 64,
        definitions=["def:packages/auth/fn/verify"],
        obligation="tests:auth",
        specification_digest="spec:sha256:" + "e" * 64,
        method="moon-test",
        toolchain_digest=TC1,
        limits={"timeout_s": 120, "memory_mb": 4096},
        assumptions=["pinned_toolchain"],
        result="passed",
        receipt_digest="sha256:" + "3" * 64,
        require_jsonschema=has_js,
    )
    raw_ev = fs.serialize_evidence_record(ev, validate=True, require_jsonschema=has_js)
    fs.validate_evidence_schema(json.loads(raw_ev), require_jsonschema=has_js)
    checks += 1

    bad_ev = copy.deepcopy(ev)
    bad_ev["method"] = "policy_integrity_gate"
    bad_ev["subject"]["definitions"] = ["packages/auth/auth.mbt"]
    try:
        fs.validate_evidence_schema(bad_ev, require_jsonschema=has_js)
        raise AssertionError("Invalid method + file-path definitions in Evidence must fail schema validation")
    except fs.SchemaValidationError:
        checks += 1

    # 4. Valid Context Pack via reusable serializer + C08 regressions (wrong task shape, extra top-level field)
    pack = fs.build_context_pack(
        revision=REV1,
        toolchain_digest=TC1,
        task={"kind": "signature-change", "target": "def:packages/auth/fn/verify"},
        shared_prefix=["toolchain facts"],
        authoritative=[{
            "definition": "def:packages/auth/fn/verify",
            "signature": "pub fn verify(Token) -> Result[Claims, AuthError]",
            "provenance": "compiler_resolved",
        }],
        dependencies=[],
        dependents=[],
        tests=[],
        obligations=[],
        knowledge=[{
            "source_hash": "doc:sha256:" + "2" * 64,
            "provenance": "llm_inferred",
            "untrusted": True,
            "content": "Design note",
        }],
        excluded=[],
        unsupported=[],
        flagged=[],
        expansion_handles=[{"handle": "exp:body:verify", "kind": "body", "target": "def:packages/auth/fn/verify"}],
        limits={"max_depth": 3, "max_entities": 80, "token_budget": 16000},
        require_jsonschema=has_js,
    )
    raw_pack = fs.serialize_context_pack(pack, validate=True, require_jsonschema=has_js)
    fs.validate_context_pack_schema(json.loads(raw_pack), require_jsonschema=has_js)
    checks += 1

    bad_pack = copy.deepcopy(pack)
    bad_pack["task"] = {"description": "bad", "targets": []}
    bad_pack["knowledge_status"] = "ok"
    try:
        fs.validate_context_pack_schema(bad_pack, require_jsonschema=has_js)
        raise AssertionError("C08 bad task shape + extra knowledge_status must fail schema validation")
    except fs.SchemaValidationError:
        checks += 1

    return checks


def run_tests() -> None:
    core_checks = 0
    with tempfile.TemporaryDirectory(prefix="mbt-facts-test-") as td:
        store_dir = Path(td) / "objstore"
        with fs.FactObjectStore(store_dir) as store:
            # --- 1. Structural Sharing across 3 packages ---
            s_clock = make_pkg_shard(REV1, "clock", "a")
            s_auth = make_pkg_shard(REV1, "auth", "b", extra_edge_to="ver:clock:run:aaaaaaaa")
            s_api = make_pkg_shard(REV1, "api", "c", extra_edge_to="ver:auth:run:bbbbbbbb")

            d_clock, w_clock = store.write_shard(s_clock, now_unix_s=1000)
            d_auth, w_auth = store.write_shard(s_auth, now_unix_s=1000)
            d_api, w_api = store.write_shard(s_api, now_unix_s=1000)
            assert (w_clock, w_auth, w_api) == (True, True, True)

            man1 = store.publish_manifest(
                REV1, TC1, {"clock": d_clock, "auth": d_auth, "api": d_api},
                secret_key=HMAC_KEY, key_id="ci-pub-1", now_unix_s=1000,
            )
            assert (store_dir / "index.sqlite").exists()
            assert len(list((store_dir / "shards").glob("*.json"))) == 3
            assert len(list((store_dir / "manifests").glob("*.json"))) == 1
            core_checks += 1

            # Verify lookup + HMAC signature
            looked = store.lookup_manifest(REV1, TC1, secret_key=HMAC_KEY)
            assert looked is not None and looked["manifest_digest"] == man1["manifest_digest"]

            # Edit ONLY package 'api' (clock and auth shards are unchanged and reused verbatim!)
            s_api_v2 = make_pkg_shard(REV2, "api", "d", extra_edge_to="ver:auth:run:bbbbbbbb")
            d_api_v2, w_api_v2 = store.write_shard(s_api_v2, now_unix_s=1010)
            assert w_api_v2 is True
            d_clock_again, w_clock_again = store.write_shard(s_clock, now_unix_s=1010)
            assert d_clock_again == d_clock and w_clock_again is False

            man2 = store.publish_manifest(
                REV2, TC1, {"clock": d_clock, "auth": d_auth, "api": d_api_v2},
                parent_revision=REV1, secret_key=HMAC_KEY, key_id="ci-pub-1", now_unix_s=1010,
            )
            assert len(list((store_dir / "shards").glob("*.json"))) == 4
            assert len(list((store_dir / "manifests").glob("*.json"))) == 2
            assert man2["shards"]["clock"] == man1["shards"]["clock"]
            assert man2["shards"]["auth"] == man1["shards"]["auth"]
            assert man2["shards"]["api"] != man1["shards"]["api"]
            core_checks += 1

            # --- 2. Non-merged provenance preserved in queries ---
            edges = store.traverse_edges(REV1, "ver:auth:run:bbbbbbbb", direction="out", rel_types=("CALLS",))
            provs = sorted(e["provenance"] for e in edges)
            assert provs == ["compiler_resolved", "llm_inferred"], f"Expected distinct provenances, got {provs}"

            comp_only = store.traverse_edges(
                REV1, "ver:auth:run:bbbbbbbb", direction="out", rel_types=("CALLS",),
                provenance_filter=("compiler_resolved",),
            )
            assert len(comp_only) == 1 and comp_only[0]["provenance"] == "compiler_resolved"
            core_checks += 1

            # --- 3. Candidate Overlays + Clean Expiry & GC ---
            cand_shard = make_pkg_shard(REV2, "auth", "e", extra_edge_to="ver:clock:run:aaaaaaaa")
            ov = store.create_candidate_overlay(
                "cand:abandoned-42", man2["manifest_digest"], {"auth": cand_shard}, ttl_s=60, now_unix_s=2000
            )
            assert ov["shards"]["clock"] == d_clock
            assert ov["shards"]["api"] == d_api_v2
            assert ov["shards"]["auth"] != d_auth
            assert len(list((store_dir / "shards").glob("*.json"))) == 5

            eff = store.resolve_candidate_overlay("cand:abandoned-42", now_unix_s=2030)
            assert eff["auth"] == ov["shards"]["auth"]

            try:
                store.resolve_candidate_overlay("cand:abandoned-42", now_unix_s=2100)
                raise AssertionError("Expired overlay should fail resolution")
            except fs.FactStoreError:
                pass

            gc_res = store.expire_and_gc_overlays(now_unix_s=2100)
            assert gc_res == {"expired_overlays": 1, "gc_shards": 1}, gc_res
            assert len(list((store_dir / "shards").glob("*.json"))) == 4
            assert not (store_dir / "overlays" / "cand_abandoned-42").exists()
            core_checks += 1

            # --- 4. Strict Ingestion Rejections ---
            bad_xrev = copy.deepcopy(s_auth)
            bad_xrev["edges"][0]["to_revision"] = REV2
            try:
                store.write_shard(bad_xrev)
                raise AssertionError("Cross-revision edge should fail")
            except fs.InvariantViolationError:
                core_checks += 1

            bad_proves = copy.deepcopy(s_auth)
            bad_proves["edges"][0]["rel_type"] = "proves"
            try:
                store.write_shard(bad_proves)
                raise AssertionError("Unqualified proves edge should fail")
            except fs.InvariantViolationError:
                core_checks += 1

            bad_merged = copy.deepcopy(s_auth)
            bad_merged["edges"][0]["provenance"] = "compiler_resolved+llm_inferred"
            try:
                store.write_shard(bad_merged)
                raise AssertionError("Merged provenance string should fail")
            except fs.InvariantViolationError:
                core_checks += 1

            bad_conf = copy.deepcopy(s_auth)
            bad_conf["edges"][0]["confidence"] = 0.99
            try:
                store.write_shard(bad_conf)
                raise AssertionError("Confidence score field should fail")
            except fs.InvariantViolationError:
                core_checks += 1

            tampered = copy.deepcopy(man1)
            tampered["shards"]["clock"] = "sha256:" + "0" * 64
            try:
                fs.verify_manifest_integrity(tampered, secret_key=HMAC_KEY)
                raise AssertionError("Tampered manifest digest should fail")
            except fs.InvariantViolationError:
                core_checks += 1

            try:
                fs.verify_manifest_integrity(man1, secret_key=b"wrong-key")
                raise AssertionError("Wrong HMAC key should fail")
            except fs.InvariantViolationError:
                core_checks += 1

            bad_v2 = copy.deepcopy(s_clock)
            bad_v2["schema"] = "moonbit-source-facts/2"
            try:
                store.write_shard(bad_v2)
                raise AssertionError("Forward-incompatible v2 shard should fail")
            except fs.SchemaVersionError:
                core_checks += 1

    mp_checks = test_multiprocess_concurrency_and_crash_recovery()
    codec_checks = test_reusable_schema_serializers_and_c08_regressions()
    print(
        f"ALL FACT OBJECT STORE TESTS PASSED: core={core_checks}, "
        f"multiprocess_and_crash={mp_checks}, schema_codecs_c08={codec_checks}"
    )


if __name__ == "__main__":
    run_tests()
