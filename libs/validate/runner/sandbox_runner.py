#!/usr/bin/env python3
"""Hermetic Bubblewrap (bwrap) sandbox runner, evidence builder, DSSE/SLSA signer,
SARIF v2.1.0 exporter, and content-addressed evidence cache bridge for Selune / MoonBit Agentic Platform.

Zero third-party dependencies (Python 3 stdlib only).
Aligned 100% with:
- schemas/moonbit-evidence.v1.schema.json (Draft 2020-12)
- docs/TOOLCHAIN-FACTS.md (MoonBit 1.0 RC1)
- Astra Audit Round 1 Iteration 2 fixes: P0-03 (run_sandboxed_job), P0-04 (full cache keys &
  cache provenance), P0-08 (supervisor-provisioned trusted issuers), P1-08 (named prover goals).
- Pure MoonBit libraries: hoskinson/agentic_evidence, hoskinson/agentic_cache, hoskinson/agentic_validate
"""

from __future__ import annotations

import argparse
import base64
import hashlib
import hmac
import json
import os
import re
import resource
import shutil
import signal
import sqlite3
import subprocess
import sys
import tempfile
import threading
import time
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, Callable

SCHEMA_EVIDENCE = "moonbit-evidence/1"
SCHEMA_CACHE_KEY = "moonbit-cache-key/2"
SCHEMA_SUPERSESSION = "moonbit-evidence-supersession/1"
IN_TOTO_STATEMENT_TYPE = "https://in-toto.io/Statement/v1"
SLSA_PROVENANCE_PREDICATE = "https://slsa.dev/provenance/v1"
DSSE_PAYLOAD_TYPE = "application/vnd.in-toto+json"
SARIF_SCHEMA = "https://json.schemastore.org/sarif-2.1.0.json"
SARIF_VERSION = "2.1.0"

MIN_KEY_BYTES = 32
DEFAULT_EXECUTION_POLICY = "bwrap-unshare-net:ro-src:solvers=none:C:UTC"

VALID_STATUSES = (
    "proved",
    "passed",
    "failed",
    "disproved",
    "counterexample",
    "timeout",
    "unknown",
    "unsupported",
    "cancelled",
    "tool-error",
)

VALID_METHODS = frozenset(
    {
        "moon-check",
        "moon-test",
        "moon-prove",
        "moon-info",
        "quickcheck",
        "quint-verify",
        "policy-gate",
        "mutation-test",
        "held-out-test",
        "replay-check",
    }
)

SERVABLE_STATUSES = frozenset({"proved", "passed", "failed", "disproved", "counterexample"})
NON_SERVABLE_STATUSES = frozenset({"timeout", "tool-error", "cancelled", "unknown", "unsupported"})

_STATUS_STRENGTH = {
    "proved": 100,
    "passed": 80,
    "unknown": 40,
    "unsupported": 40,
    "timeout": 40,
    "cancelled": 40,
    "tool-error": 40,
    "failed": 20,
    "counterexample": 10,
    "disproved": 10,
}

_FORBIDDEN_CREDENTIAL_PATH_PARTS = (
    "/.ssh",
    "/.aws",
    "/.config",
    "/.claude.json",
    "/.codex",
    "/.gnupg",
    "/.netrc",
    "/.kube",
    "/etc/shadow",
    "/run/user/",
)

_FORBIDDEN_ENV_TOKENS = (
    "SECRET",
    "TOKEN",
    "PASSWORD",
    "PASSWD",
    "CREDENTIAL",
    "API_KEY",
    "AWS_",
    "SSH_",
    "ANTHROPIC_",
    "OPENAI_",
    "GH_",
    "GITHUB_",
    "GOOGLE_",
    "SELUNE_ATTESTATION_KEY",
    "SELUNE_TRUSTED_WRITERS",
    "SELUNE_TRUST_CONFIG",
)

_RE_EVIDENCE_ID = re.compile(r"^ev:sha256:[0-9a-f]{64}$")
_RE_CANDIDATE = re.compile(r"^cand:[A-Za-z0-9_.:-]+$")
_RE_CLOSURE = re.compile(r"^cl:sha256:[0-9a-f]{64}$")
_RE_DEF_ID = re.compile(r"^def:[A-Za-z0-9_.-]+(/[A-Za-z0-9_.-]+)+/[A-Za-z0-9_.:@$-]+$")
_RE_SPEC_DIGEST = re.compile(r"^(spec:)?sha256:[0-9a-f]{64}$")
_RE_TOOLCHAIN_DIGEST = re.compile(r"^tc:sha256:[0-9a-f]{64}$")
_RE_SHA256_DIGEST = re.compile(r"^sha256:[0-9a-f]{64}$")


class EvidencePolicyError(ValueError):
    """Raised when an evidence invariant (no-upgrade, subject binding, schema) is violated."""


class TrustConfigurationError(EvidencePolicyError):
    """Raised (fail-closed) when supervisor-provisioned issuer/writer trust config is missing or invalid (P0-08)."""


class SandboxPolicyError(ValueError):
    """Raised (fail-closed) when a sandbox mount, env var, timeout, or memory limit violates isolation policy (P0-03)."""


class CacheError(RuntimeError):
    """Base error for content-addressed evidence cache violations."""


class UntrustedWriterError(CacheError):
    """Raised when an untrusted writer or invalid MAC attempts to insert into the evidence cache."""


class CacheIntegrityError(CacheError):
    """Raised when a stored cache entry fails integrity, metadata, or signature verification on read."""


class CacheDriftError(CacheError):
    """Raised (fail-closed) when a sampled rerun produces a different verdict than the cached entry."""

    def __init__(self, cache_key: str, obligation: str, cached_status: str, fresh_status: str) -> None:
        self.cache_key = cache_key
        self.obligation = obligation
        self.cached_status = cached_status
        self.fresh_status = fresh_status
        super().__init__(
            f"CacheDriftError: key={cache_key} obligation={obligation} "
            f"cached={cached_status} fresh={fresh_status}"
        )


def canonical_json(obj: Any) -> str:
    """Deterministic compact JSON with lexicographically sorted object keys."""
    return json.dumps(obj, sort_keys=True, separators=(",", ":"), ensure_ascii=True)


def sha256_hex(data: bytes | str) -> str:
    if isinstance(data, str):
        data = data.encode("utf-8")
    return hashlib.sha256(data).hexdigest()


def verify_status(status: str) -> str:
    if status not in VALID_STATUSES:
        raise EvidencePolicyError(f"Invalid evidence status: {status!r}")
    return status


def verify_no_upgrade(from_status: str, to_status: str) -> None:
    """Enforce the Sec 8 no-upgrade invariant: no status may ever be turned into a stronger one."""
    verify_status(from_status)
    verify_status(to_status)
    if from_status == to_status:
        return
    if _STATUS_STRENGTH[to_status] > _STATUS_STRENGTH[from_status]:
        raise EvidencePolicyError(
            f"Status upgrade forbidden: cannot turn {from_status!r} into stronger {to_status!r}"
        )
    if to_status in ("passed", "proved"):
        raise EvidencePolicyError(
            f"Status upgrade forbidden: cannot promote {from_status!r} to {to_status!r}"
        )


def verify_subject_binding(record: dict[str, Any], candidate: str, closure_digest: str) -> None:
    """Enforce Sec 8 / Sec 15 Inv 3 / Sec 22: evidence must match exact candidate & closure."""
    subj = record.get("subject", {})
    if subj.get("candidate") != candidate:
        raise EvidencePolicyError(
            f"Candidate mismatch: evidence is for {subj.get('candidate')!r}, expected {candidate!r}"
        )
    if subj.get("closure_digest") != closure_digest:
        raise EvidencePolicyError(
            f"Closure digest mismatch: evidence is for {subj.get('closure_digest')!r}, expected {closure_digest!r}"
        )


def compute_evidence_id(record_body: dict[str, Any]) -> str:
    body = {k: v for k, v in record_body.items() if k != "evidence_id"}
    return "ev:sha256:" + sha256_hex(canonical_json(body))


def validate_evidence_schema_v1(record: dict[str, Any]) -> None:
    """Strict Draft 2020-12 structural validator matching schemas/moonbit-evidence.v1.schema.json (P0-04 / P0-07)."""
    if not isinstance(record, dict):
        raise EvidencePolicyError("Evidence record must be a JSON object")
    required = {
        "schema",
        "evidence_id",
        "subject",
        "claim",
        "method",
        "toolchain_digest",
        "limits",
        "assumptions",
        "result",
        "receipt_digest",
    }
    optional = {"cache_key", "cacheable", "superseded", "superseded_by", "sarif_digest", "attestation"}
    missing = required - set(record.keys())
    if missing:
        raise EvidencePolicyError(f"Missing required evidence fields: {sorted(missing)}")
    extra = set(record.keys()) - (required | optional)
    if extra:
        raise EvidencePolicyError(f"Unexpected additional evidence fields: {sorted(extra)}")

    if record["schema"] != SCHEMA_EVIDENCE:
        raise EvidencePolicyError(f"Invalid schema: {record['schema']!r}")
    if not isinstance(record["evidence_id"], str) or not _RE_EVIDENCE_ID.match(record["evidence_id"]):
        raise EvidencePolicyError(f"Invalid evidence_id: {record['evidence_id']!r}")
    expected_id = compute_evidence_id(record)
    if record["evidence_id"] != expected_id:
        raise EvidencePolicyError(
            f"Evidence ID digest mismatch: expected {expected_id}, got {record['evidence_id']}"
        )

    subj = record["subject"]
    if not isinstance(subj, dict) or set(subj.keys()) != {"candidate", "closure_digest", "definitions"}:
        raise EvidencePolicyError("Invalid subject object structure")
    if not isinstance(subj["candidate"], str) or not _RE_CANDIDATE.match(subj["candidate"]):
        raise EvidencePolicyError(f"Invalid subject.candidate: {subj['candidate']!r}")
    if not isinstance(subj["closure_digest"], str) or not _RE_CLOSURE.match(subj["closure_digest"]):
        raise EvidencePolicyError(f"Invalid subject.closure_digest: {subj['closure_digest']!r}")
    defs = subj["definitions"]
    if not isinstance(defs, list) or len(defs) < 1:
        raise EvidencePolicyError("subject.definitions must be a non-empty array (minItems: 1)")
    if len(defs) != len(set(defs)):
        raise EvidencePolicyError("subject.definitions must contain unique items")
    for d in defs:
        if not isinstance(d, str) or not _RE_DEF_ID.match(d):
            raise EvidencePolicyError(f"Invalid LogicalDefId in subject.definitions: {d!r}")

    claim = record["claim"]
    if not isinstance(claim, dict) or set(claim.keys()) != {"obligation", "specification_digest"}:
        raise EvidencePolicyError("Invalid claim object structure")
    ob = claim["obligation"]
    if not isinstance(ob, str) or not (1 <= len(ob) <= 256):
        raise EvidencePolicyError(f"Invalid claim.obligation: {ob!r}")
    sd = claim["specification_digest"]
    if not isinstance(sd, str) or not _RE_SPEC_DIGEST.match(sd):
        raise EvidencePolicyError(f"Invalid claim.specification_digest: {sd!r}")

    if record["method"] not in VALID_METHODS:
        raise EvidencePolicyError(f"Invalid method: {record['method']!r}")
    if not isinstance(record["toolchain_digest"], str) or not _RE_TOOLCHAIN_DIGEST.match(record["toolchain_digest"]):
        raise EvidencePolicyError(f"Invalid toolchain_digest: {record['toolchain_digest']!r}")

    limits = record["limits"]
    allowed_limits = {"timeout_s", "memory_mb", "max_steps", "seed"}
    if not isinstance(limits, dict) or "timeout_s" not in limits or not set(limits.keys()).issubset(allowed_limits):
        raise EvidencePolicyError(f"Invalid limits object: {limits!r}")
    if isinstance(limits["timeout_s"], bool) or not isinstance(limits["timeout_s"], int) or limits["timeout_s"] < 1:
        raise EvidencePolicyError(f"Invalid limits.timeout_s: {limits['timeout_s']!r}")
    if "memory_mb" in limits:
        mm = limits["memory_mb"]
        if isinstance(mm, bool) or not isinstance(mm, int) or mm < 1:
            raise EvidencePolicyError(f"Invalid limits.memory_mb: {mm!r}")

    assumptions = record["assumptions"]
    if not isinstance(assumptions, list):
        raise EvidencePolicyError("assumptions must be an array")
    for a in assumptions:
        if not isinstance(a, str) or not (1 <= len(a) <= 512):
            raise EvidencePolicyError(f"Invalid assumption item: {a!r}")

    verify_status(record["result"])
    if not isinstance(record["receipt_digest"], str) or not _RE_SHA256_DIGEST.match(record["receipt_digest"]):
        raise EvidencePolicyError(f"Invalid receipt_digest: {record['receipt_digest']!r}")

    if record["result"] in ("timeout", "tool-error", "cancelled") and record.get("cacheable") is True:
        raise EvidencePolicyError(f"Status {record['result']!r} cannot have cacheable=true")


def compute_cache_key(
    obligation: str,
    closure_digest: str,
    toolchain_digest: str,
    flags: list[str],
    *,
    method: str,
    specification_digest: str,
    execution_policy: str = DEFAULT_EXECUTION_POLICY,
) -> str:
    """Compute content-addressed cache key binding ALL semantic inputs (P0-04 / C03).
    Byte-for-byte identical to MoonBit hoskinson/agentic_cache::compute_cache_key.
    """
    if method not in VALID_METHODS:
        raise EvidencePolicyError(f"Invalid method for cache key: {method!r}")
    if not specification_digest or not _RE_SPEC_DIGEST.match(specification_digest):
        raise EvidencePolicyError(f"Invalid specification_digest for cache key: {specification_digest!r}")
    payload = {
        "schema": SCHEMA_CACHE_KEY,
        "obligation": obligation,
        "method": method,
        "specification_digest": specification_digest,
        "closure_digest": closure_digest,
        "toolchain_digest": toolchain_digest,
        "flags": list(flags),
        "execution_policy": execution_policy,
    }
    return "sha256:" + sha256_hex(canonical_json(payload))


def build_evidence_record(
    *,
    candidate: str,
    closure_digest: str,
    definitions: list[str],
    obligation: str,
    specification_digest: str,
    method: str,
    toolchain_digest: str,
    timeout_s: int,
    assumptions: list[str],
    result: str,
    receipt_digest: str,
    memory_mb: int | None = None,
) -> dict[str, Any]:
    verify_status(result)
    limits: dict[str, Any] = {"timeout_s": int(timeout_s)}
    if memory_mb is not None:
        limits["memory_mb"] = int(memory_mb)
    body = {
        "schema": SCHEMA_EVIDENCE,
        "subject": {
            "candidate": candidate,
            "closure_digest": closure_digest,
            "definitions": sorted(set(definitions)),
        },
        "claim": {
            "obligation": obligation,
            "specification_digest": specification_digest,
        },
        "method": method,
        "toolchain_digest": toolchain_digest,
        "limits": limits,
        "assumptions": list(assumptions),
        "result": result,
        "receipt_digest": receipt_digest,
    }
    evidence_id = compute_evidence_id(body)
    record = dict(body)
    record["evidence_id"] = evidence_id
    validate_evidence_schema_v1(record)
    return record


def is_cache_derived_record(record: dict[str, Any]) -> bool:
    """True iff this record was derived from a cache hit rather than executed fresh."""
    for a in record.get("assumptions", []):
        if a == "cache_hit:true" or str(a).startswith("cache_origin_evidence:"):
            return True
    return False


def verify_whole_program_fresh_execution(record: dict[str, Any]) -> None:
    """Enforce P0-04: whole-program acceptance gates may NEVER accept a cache-skipped record."""
    validate_evidence_schema_v1(record)
    if is_cache_derived_record(record):
        raise EvidencePolicyError(
            f"Whole-program check cannot accept cache-derived evidence {record['evidence_id']}"
        )


def build_cache_provenance_record(
    cached_record: dict[str, Any],
    *,
    new_candidate: str,
    new_definitions: list[str],
    cache_key: str,
    expected_method: str,
    expected_obligation: str,
    expected_spec_digest: str,
    expected_closure_digest: str,
    expected_toolchain_digest: str,
    sampled_verified: bool = False,
) -> dict[str, Any]:
    """Emit an exact cache-provenance evidence record bound to the original verified command,
    tree/closure, toolchain, spec, and method (P0-04 / C03). Never mints a fake fresh
    whole-program execution receipt for a skipped command.
    Byte-for-byte identical to MoonBit EvidenceRecord::scope_for_cache_reuse.
    """
    validate_evidence_schema_v1(cached_record)
    if cached_record["method"] != expected_method:
        raise EvidencePolicyError(
            f"Cache reuse method mismatch: cached={cached_record['method']!r}, expected={expected_method!r}"
        )
    if cached_record["claim"]["obligation"] != expected_obligation:
        raise EvidencePolicyError(
            f"Cache reuse obligation mismatch: cached={cached_record['claim']['obligation']!r}, expected={expected_obligation!r}"
        )
    if cached_record["claim"]["specification_digest"] != expected_spec_digest:
        raise EvidencePolicyError(
            f"Cache reuse spec mismatch: cached={cached_record['claim']['specification_digest']!r}, expected={expected_spec_digest!r}"
        )
    if cached_record["subject"]["closure_digest"] != expected_closure_digest:
        raise EvidencePolicyError(
            f"Cache reuse closure mismatch: cached={cached_record['subject']['closure_digest']!r}, expected={expected_closure_digest!r}"
        )
    if cached_record["toolchain_digest"] != expected_toolchain_digest:
        raise EvidencePolicyError(
            f"Cache reuse toolchain mismatch: cached={cached_record['toolchain_digest']!r}, expected={expected_toolchain_digest!r}"
        )

    derivation_payload = {
        "cache_key": cache_key,
        "candidate": new_candidate,
        "closure_digest": cached_record["subject"]["closure_digest"],
        "kind": "cache_derivation",
        "origin_evidence_id": cached_record["evidence_id"],
        "origin_method": cached_record["method"],
        "origin_receipt_digest": cached_record["receipt_digest"],
    }
    chained_receipt = "sha256:" + sha256_hex(canonical_json(derivation_payload))
    next_assumptions = list(cached_record["assumptions"]) + [
        "cache_hit:true",
        f"cache_origin_evidence:{cached_record['evidence_id']}",
        f"cache_origin_receipt:{cached_record['receipt_digest']}",
        f"cache_origin_candidate:{cached_record['subject']['candidate']}",
        f"cache_origin_method:{cached_record['method']}",
        f"cache_key:{cache_key}",
        f"cache_sampled_verified:{'true' if sampled_verified else 'false'}",
    ]
    return build_evidence_record(
        candidate=new_candidate,
        closure_digest=cached_record["subject"]["closure_digest"],
        definitions=new_definitions,
        obligation=cached_record["claim"]["obligation"],
        specification_digest=cached_record["claim"]["specification_digest"],
        method=cached_record["method"],
        toolchain_digest=cached_record["toolchain_digest"],
        timeout_s=cached_record["limits"]["timeout_s"],
        memory_mb=cached_record["limits"].get("memory_mb"),
        assumptions=next_assumptions,
        result=cached_record["result"],
        receipt_digest=chained_receipt,
    )


def dsse_pae(payload_type: str, payload_bytes: bytes) -> bytes:
    pt = payload_type.encode("utf-8")
    return (
        b"DSSEv1 "
        + str(len(pt)).encode("ascii")
        + b" "
        + pt
        + b" "
        + str(len(payload_bytes)).encode("ascii")
        + b" "
        + payload_bytes
    )


def derive_local_signing_key(seed: str) -> tuple[str, bytes]:
    """TEST-ONLY helper for deterministic unit tests; NEVER used by production CLI or defaults (P0-08)."""
    key_bytes = hashlib.sha256(("moonbit-agentic-local-key/1:" + seed).encode("utf-8")).digest()
    fingerprint = hashlib.sha256(key_bytes).hexdigest()[:16]
    return f"hmac-sha256:local:{fingerprint}", key_bytes


def sign_cache_write(writer_id: str, secret_key: bytes, cache_key: str, evidence_id: str) -> str:
    """Authenticate a cache write with HMAC-SHA256 binding (writer_id, cache_key, evidence_id).
    Byte-for-byte identical to MoonBit hoskinson/agentic_cache::sign_cache_write.
    """
    msg = f"moonbit-cache-write/1|{writer_id}|{cache_key}|{evidence_id}".encode("utf-8")
    return hmac.new(secret_key, msg, hashlib.sha256).hexdigest()


def _parse_secret_bytes(raw: str, label: str) -> bytes:
    text = raw.strip()
    if not text:
        raise TrustConfigurationError(f"Empty secret material for {label}")
    if text.startswith("hex:"):
        text = text[4:]
    try:
        key_bytes = bytes.fromhex(text)
    except ValueError as exc:
        raise TrustConfigurationError(f"Secret for {label} must be hex-encoded (>= {MIN_KEY_BYTES} bytes)") from exc
    if len(key_bytes) < MIN_KEY_BYTES:
        raise TrustConfigurationError(
            f"Secret for {label} too short ({len(key_bytes)} bytes < minimum {MIN_KEY_BYTES} bytes)"
        )
    return key_bytes


@dataclass(frozen=True)
class TrustConfig:
    """Supervisor-provisioned trust identities & keys (P0-08 / C02).
    Never populated from source-visible defaults or caller-supplied writer IDs.
    """

    builder_id: str
    attestation_keyid: str
    attestation_key: bytes
    trusted_writers: dict[str, bytes]

    def writer_secret_for(self, writer_id: str) -> bytes:
        if writer_id not in self.trusted_writers:
            raise UntrustedWriterError(
                f"Writer {writer_id!r} is not provisioned in supervisor trusted_writers registry"
            )
        return self.trusted_writers[writer_id]


def load_supervisor_trust_config(
    *,
    trust_config_path: str | None = None,
    attestation_key_file: str | None = None,
    trusted_writers_file: str | None = None,
    builder_id: str | None = None,
    env: dict[str, str] | None = None,
) -> TrustConfig:
    """Load independently provisioned supervisor trust configuration (P0-08).
    Fail-closed: raises TrustConfigurationError if any required trust material is missing or invalid.

    Supported supervisor injection mechanisms:
    1. Unified JSON file (`trust_config_path` or `SELUNE_TRUST_CONFIG`):
       {
         "builder_id": "https://selune.internal/builders/bwrap-1",
         "attestation_keyid": "hmac-sha256:supervisor:...",
         "attestation_key_hex": "<64+ hex chars>",
         "trusted_writers": { "<writer_id>": "<64+ hex chars>", ... }
       }
    2. Separate supervisor keyfiles/env:
       - `attestation_key_file` / `SELUNE_ATTESTATION_KEY_FILE` (or `SELUNE_ATTESTATION_KEY_HEX`)
       - `trusted_writers_file` / `SELUNE_TRUSTED_WRITERS_FILE` (or `SELUNE_TRUSTED_WRITERS_JSON`)
       - `builder_id` / `SELUNE_BUILDER_ID`
    """
    env_map = os.environ if env is None else env
    cfg_path = trust_config_path or env_map.get("SELUNE_TRUST_CONFIG")

    raw_att_key: bytes | None = None
    att_keyid: str | None = None
    eff_builder_id: str | None = builder_id or env_map.get("SELUNE_BUILDER_ID")
    raw_writers: dict[str, str] | None = None

    if cfg_path:
        p = Path(cfg_path)
        if not p.is_file():
            raise TrustConfigurationError(f"Supervisor trust config file not found: {cfg_path}")
        try:
            doc = json.loads(p.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError) as exc:
            raise TrustConfigurationError(f"Failed to parse trust config {cfg_path}: {exc}") from exc
        if not isinstance(doc, dict):
            raise TrustConfigurationError("Supervisor trust config must be a JSON object")
        eff_builder_id = eff_builder_id or doc.get("builder_id")
        att_keyid = doc.get("attestation_keyid")
        if "attestation_key_hex" in doc:
            raw_att_key = _parse_secret_bytes(str(doc["attestation_key_hex"]), "attestation_key_hex")
        if "trusted_writers" in doc:
            if not isinstance(doc["trusted_writers"], dict):
                raise TrustConfigurationError("trusted_writers in trust config must be an object")
            raw_writers = {str(k): str(v) for k, v in doc["trusted_writers"].items()}

    if raw_att_key is None:
        ak_file = attestation_key_file or env_map.get("SELUNE_ATTESTATION_KEY_FILE")
        if ak_file:
            p = Path(ak_file)
            if not p.is_file():
                raise TrustConfigurationError(f"Attestation key file not found: {ak_file}")
            raw_att_key = _parse_secret_bytes(p.read_text(encoding="utf-8"), f"file:{ak_file}")
        elif env_map.get("SELUNE_ATTESTATION_KEY_HEX"):
            raw_att_key = _parse_secret_bytes(env_map["SELUNE_ATTESTATION_KEY_HEX"], "SELUNE_ATTESTATION_KEY_HEX")

    if raw_writers is None:
        tw_file = trusted_writers_file or env_map.get("SELUNE_TRUSTED_WRITERS_FILE")
        if tw_file:
            p = Path(tw_file)
            if not p.is_file():
                raise TrustConfigurationError(f"Trusted writers file not found: {tw_file}")
            try:
                tw_doc = json.loads(p.read_text(encoding="utf-8"))
            except (OSError, json.JSONDecodeError) as exc:
                raise TrustConfigurationError(f"Failed to parse trusted writers file: {exc}") from exc
            if isinstance(tw_doc, dict) and "writers" in tw_doc and isinstance(tw_doc["writers"], dict):
                tw_doc = tw_doc["writers"]
            if not isinstance(tw_doc, dict):
                raise TrustConfigurationError("Trusted writers file must map writer_id -> hex key")
            raw_writers = {str(k): str(v) for k, v in tw_doc.items()}
        elif env_map.get("SELUNE_TRUSTED_WRITERS_JSON"):
            try:
                tw_doc = json.loads(env_map["SELUNE_TRUSTED_WRITERS_JSON"])
            except json.JSONDecodeError as exc:
                raise TrustConfigurationError(f"Invalid SELUNE_TRUSTED_WRITERS_JSON: {exc}") from exc
            if not isinstance(tw_doc, dict):
                raise TrustConfigurationError("SELUNE_TRUSTED_WRITERS_JSON must be an object")
            raw_writers = {str(k): str(v) for k, v in tw_doc.items()}

    if raw_att_key is None:
        raise TrustConfigurationError(
            "Missing supervisor-provisioned attestation key (set --trust-config / SELUNE_TRUST_CONFIG or SELUNE_ATTESTATION_KEY_FILE)"
        )
    if not raw_writers:
        raise TrustConfigurationError(
            "Missing supervisor-provisioned trusted_writers registry (fail-closed: never derived from caller writer_id)"
        )
    if not eff_builder_id or not isinstance(eff_builder_id, str) or not eff_builder_id.strip():
        raise TrustConfigurationError("Missing supervisor-provisioned builder_id (set builder_id or SELUNE_BUILDER_ID)")

    writers_bytes: dict[str, bytes] = {}
    for wid, hex_key in raw_writers.items():
        if not wid.strip():
            raise TrustConfigurationError("Empty writer_id in trusted_writers")
        writers_bytes[wid] = _parse_secret_bytes(hex_key, f"writer:{wid}")

    if not att_keyid:
        att_keyid = f"hmac-sha256:supervisor:{hashlib.sha256(raw_att_key).hexdigest()[:16]}"

    return TrustConfig(
        builder_id=eff_builder_id.strip(),
        attestation_keyid=att_keyid,
        attestation_key=raw_att_key,
        trusted_writers=writers_bytes,
    )


def sign_intoto_slsa_envelope(
    record: dict[str, Any],
    signing_key: bytes,
    keyid: str | None = None,
    flags: list[str] | None = None,
    builder_id: str = "https://moonbit.agentic/bwrap-sandbox/v1",
) -> dict[str, Any]:
    """Wrap a moonbit-evidence/1 record in a DSSE-signed in-toto Statement v1 / SLSA Provenance v1."""
    if not isinstance(signing_key, (bytes, bytearray)) or len(signing_key) < MIN_KEY_BYTES:
        raise TrustConfigurationError(f"Attestation signing_key must be >= {MIN_KEY_BYTES} bytes")
    validate_evidence_schema_v1(record)
    if keyid is None:
        keyid = f"hmac-sha256:supervisor:{hashlib.sha256(signing_key).hexdigest()[:16]}"
    ev_id = record["evidence_id"]
    ev_hex = ev_id.split("sha256:", 1)[-1]
    statement = {
        "_type": IN_TOTO_STATEMENT_TYPE,
        "subject": [
            {
                "name": record["subject"]["candidate"],
                "digest": {"sha256": ev_hex},
            }
        ],
        "predicateType": SLSA_PROVENANCE_PREDICATE,
        "predicate": {
            "buildDefinition": {
                "buildType": "https://moonbit.agentic/validate/v1",
                "externalParameters": {
                    "candidate": record["subject"]["candidate"],
                    "definitions": record["subject"]["definitions"],
                    "limits": record["limits"],
                    "method": record["method"],
                    "obligation": record["claim"]["obligation"],
                    "specification_digest": record["claim"]["specification_digest"],
                },
                "internalParameters": {
                    "closure_digest": record["subject"]["closure_digest"],
                    "flags": list(flags or []),
                    "toolchain_digest": record["toolchain_digest"],
                },
                "resolvedDependencies": [
                    {
                        "uri": "moonbit:toolchain",
                        "digest": {"sha256": record["toolchain_digest"].split("sha256:", 1)[-1]},
                    },
                    {
                        "uri": "moonbit:closure",
                        "digest": {"sha256": record["subject"]["closure_digest"].split("sha256:", 1)[-1]},
                    },
                ],
            },
            "runDetails": {
                "builder": {"id": builder_id},
                "metadata": {
                    "invocationId": ev_id,
                    "receiptDigest": record["receipt_digest"],
                },
            },
            "evidence": record,
        },
    }
    payload_bytes = canonical_json(statement).encode("utf-8")
    pae = dsse_pae(DSSE_PAYLOAD_TYPE, payload_bytes)
    sig = hmac.new(signing_key, pae, hashlib.sha256).digest()
    return {
        "payloadType": DSSE_PAYLOAD_TYPE,
        "payload": base64.b64encode(payload_bytes).decode("ascii"),
        "signatures": [
            {
                "keyid": keyid,
                "sig": base64.b64encode(sig).decode("ascii"),
            }
        ],
    }


def verify_intoto_slsa_envelope(envelope: dict[str, Any], signing_key: bytes) -> dict[str, Any]:
    """Verify DSSE PAE HMAC-SHA256 signature and return the embedded moonbit-evidence/1 record."""
    if not isinstance(signing_key, (bytes, bytearray)) or len(signing_key) < MIN_KEY_BYTES:
        raise TrustConfigurationError(f"Verification signing_key must be >= {MIN_KEY_BYTES} bytes")
    payload_type = envelope.get("payloadType")
    if payload_type != DSSE_PAYLOAD_TYPE:
        raise EvidencePolicyError(f"Unexpected DSSE payloadType: {payload_type!r}")
    payload_bytes = base64.b64decode(envelope["payload"])
    pae = dsse_pae(payload_type, payload_bytes)
    expected_sig = hmac.new(signing_key, pae, hashlib.sha256).digest()
    sigs = envelope.get("signatures", [])
    if not sigs:
        raise EvidencePolicyError("DSSE envelope has no signatures")
    matched = False
    for s in sigs:
        raw_sig = base64.b64decode(s["sig"])
        if hmac.compare_digest(raw_sig, expected_sig):
            matched = True
            break
    if not matched:
        raise EvidencePolicyError("DSSE signature verification failed")
    statement = json.loads(payload_bytes.decode("utf-8"))
    if statement.get("_type") != IN_TOTO_STATEMENT_TYPE:
        raise EvidencePolicyError(f"Unexpected statement _type: {statement.get('_type')!r}")
    record = statement["predicate"]["evidence"]
    validate_evidence_schema_v1(record)
    return record


@dataclass
class Diagnostic:
    rule_id: str
    level: str  # "error" | "warning" | "note"
    message: str
    file_uri: str = ""
    start_line: int = 1
    start_column: int = 1
    end_line: int | None = None
    end_column: int | None = None


def export_sarif_2_1_0(
    record: dict[str, Any],
    diagnostics: list[Diagnostic],
    tool_version: str = "1.0.0",
) -> dict[str, Any]:
    """Emit OASIS SARIF v2.1.0 JSON for an evidence record and its diagnostics."""
    status = record["result"]
    execution_successful = status in ("proved", "passed")
    rules_by_id: dict[str, dict[str, Any]] = {}
    results: list[dict[str, Any]] = []

    effective_diags = list(diagnostics)
    if not effective_diags and not execution_successful:
        level = "error" if status in ("failed", "disproved", "counterexample", "timeout", "tool-error") else "warning"
        effective_diags.append(
            Diagnostic(
                rule_id=f"moonbit.evidence.{status}",
                level=level,
                message=f"Obligation {record['claim']['obligation']} ended with status {status}",
            )
        )

    for d in effective_diags:
        if d.rule_id not in rules_by_id:
            rules_by_id[d.rule_id] = {
                "id": d.rule_id,
                "shortDescription": {"text": f"MoonBit validation rule {d.rule_id}"},
            }
        res_obj: dict[str, Any] = {
            "ruleId": d.rule_id,
            "level": d.level,
            "message": {"text": d.message},
            "properties": {
                "evidence_id": record["evidence_id"],
                "obligation": record["claim"]["obligation"],
                "status": status,
            },
        }
        if d.file_uri:
            region: dict[str, Any] = {
                "startLine": max(1, int(d.start_line)),
                "startColumn": max(1, int(d.start_column)),
            }
            if d.end_line is not None:
                region["endLine"] = max(region["startLine"], int(d.end_line))
            if d.end_column is not None:
                region["endColumn"] = max(1, int(d.end_column))
            res_obj["locations"] = [
                {
                    "physicalLocation": {
                        "artifactLocation": {"uri": d.file_uri},
                        "region": region,
                    }
                }
            ]
        results.append(res_obj)

    return {
        "$schema": SARIF_SCHEMA,
        "version": SARIF_VERSION,
        "runs": [
            {
                "tool": {
                    "driver": {
                        "name": "moonbit-agentic-validator",
                        "version": tool_version,
                        "informationUri": "https://moonbitlang.com",
                        "rules": [rules_by_id[k] for k in sorted(rules_by_id)],
                    }
                },
                "invocations": [
                    {
                        "executionSuccessful": execution_successful,
                        "properties": {
                            "candidate": record["subject"]["candidate"],
                            "closure_digest": record["subject"]["closure_digest"],
                            "evidence_id": record["evidence_id"],
                            "method": record["method"],
                            "obligation": record["claim"]["obligation"],
                            "receipt_digest": record["receipt_digest"],
                            "status": status,
                            "toolchain_digest": record["toolchain_digest"],
                        },
                    }
                ],
                "results": results,
            }
        ],
    }


def _is_forbidden_credential_path(path: str) -> bool:
    norm = os.path.abspath(path) if path else ""
    for candidate in (path, norm):
        for pat in _FORBIDDEN_CREDENTIAL_PATH_PARTS:
            if pat in candidate:
                return True
    return False


def _is_forbidden_env_key(key: str) -> bool:
    upper = key.upper()
    return any(tok in upper for tok in _FORBIDDEN_ENV_TOKENS)


@dataclass
class SandboxConfig:
    candidate_dir: str
    moon_home: str = field(default_factory=lambda: os.path.expanduser("~/.moon"))
    scratch_dir: str | None = None
    timeout_s: int = 60
    memory_mb: int = 2048
    max_output_bytes: int = 4 * 1024 * 1024
    tmp_size_bytes: int = 128 * 1024 * 1024
    build_size_bytes: int = 512 * 1024 * 1024
    overlay_candidate: bool = False  # False => strict --ro-bind of candidate_dir
    solver_bins: list[str] = field(default_factory=list)
    extra_ro_binds: list[tuple[str, str]] = field(default_factory=list)
    extra_env: dict[str, str] = field(default_factory=dict)
    hostname: str = "moonbit-sandbox"
    use_systemd_memory_cap: bool = True

    def execution_policy(self) -> str:
        mode = "overlay-src" if self.overlay_candidate else "ro-src"
        solvers_tag = f"solvers={len(self.solver_bins)}" if self.solver_bins else "solvers=none"
        return f"bwrap-unshare-net:{mode}:{solvers_tag}:C:UTC"


@dataclass
class SandboxResult:
    exit_code: int | None
    stdout: str
    stderr: str
    timed_out: bool
    cancelled: bool
    duration_ms: int
    bwrap_argv: list[str]
    receipt_digest: str
    oom_killed: bool = False
    output_truncated: bool = False
    memory_mb: int = 2048
    timeout_s: int = 60
    execution_policy: str = DEFAULT_EXECUTION_POLICY
    isolation_verified: bool = True
    limit_mechanism: str = "systemd-cgroup-v2"
    enforced_tasks_max: int = 512
    limit_enforcement_verified: bool = True


def validate_sandbox_config(cfg: SandboxConfig) -> None:
    """Enforce identical mount/env/resource security policy to MoonBit libs/validate/sandbox.mbt (P0-03)."""
    if cfg.timeout_s < 1:
        raise SandboxPolicyError(f"timeout_s must be >= 1, got {cfg.timeout_s}")
    if cfg.memory_mb < 64:
        raise SandboxPolicyError(f"memory_mb must be >= 64, got {cfg.memory_mb}")
    if cfg.max_output_bytes < 1024:
        raise SandboxPolicyError(f"max_output_bytes must be >= 1024, got {cfg.max_output_bytes}")
    if not cfg.candidate_dir or not os.path.isdir(cfg.candidate_dir):
        raise SandboxPolicyError(f"candidate_dir does not exist: {cfg.candidate_dir!r}")
    if _is_forbidden_credential_path(cfg.candidate_dir):
        raise SandboxPolicyError(f"Forbidden credential path as candidate_dir: {cfg.candidate_dir!r}")
    if cfg.scratch_dir and _is_forbidden_credential_path(cfg.scratch_dir):
        raise SandboxPolicyError(f"Forbidden credential path as scratch_dir: {cfg.scratch_dir!r}")
    for sb in cfg.solver_bins:
        if _is_forbidden_credential_path(sb):
            raise SandboxPolicyError(f"Forbidden credential path as solver binary: {sb!r}")
        if not os.path.isfile(sb):
            raise SandboxPolicyError(f"Configured solver binary does not exist: {sb!r}")
    for src, dst in cfg.extra_ro_binds:
        if _is_forbidden_credential_path(src) or _is_forbidden_credential_path(dst):
            raise SandboxPolicyError(f"Forbidden credential path in extra_ro_binds: {src!r} -> {dst!r}")
    for k in cfg.extra_env:
        if _is_forbidden_env_key(k):
            raise SandboxPolicyError(f"Forbidden secret environment variable in extra_env: {k!r}")


def verify_bwrap_argv_hermetic(argv: list[str]) -> None:
    """Audit constructed bwrap argv before execution (P0-03)."""
    if not argv or argv[0] != "bwrap":
        raise SandboxPolicyError("Missing bwrap executable")
    if "--unshare-net" not in argv or "--share-net" in argv:
        raise SandboxPolicyError("Network isolation (--unshare-net) is mandatory")
    if "--clearenv" not in argv:
        raise SandboxPolicyError("Environment clearing (--clearenv) is mandatory")
    pairs = list(zip(argv, argv[1:]))
    if ("--remount-ro", "/") not in pairs:
        raise SandboxPolicyError("Read-only root (--remount-ro /) is mandatory")
    if ("--tmpfs", "/home") not in pairs:
        raise SandboxPolicyError("Hidden home (--tmpfs /home) is mandatory")
    triples = list(zip(argv, argv[1:], argv[2:]))
    if ("--setenv", "LC_ALL", "C") not in triples or ("--setenv", "TZ", "UTC") not in triples:
        raise SandboxPolicyError("Fixed LC_ALL=C and TZ=UTC are mandatory")
    for idx, tok in enumerate(argv):
        if tok == "--":
            break
        if tok in ("--bind", "--ro-bind") and idx + 1 < len(argv):
            if _is_forbidden_credential_path(argv[idx + 1]):
                raise SandboxPolicyError(f"Forbidden credential bind in argv: {argv[idx + 1]!r}")
        if tok == "--setenv" and idx + 1 < len(argv):
            if _is_forbidden_env_key(argv[idx + 1]):
                raise SandboxPolicyError(f"Forbidden env var in argv: {argv[idx + 1]!r}")


def build_bwrap_argv(
    cfg: SandboxConfig,
    inner_cmd: list[str],
    etc_dir: str,
    cwd: str = "/work/src",
) -> list[str]:
    """Construct strict hermetic Bubblewrap command line with zero network and zero credentials."""
    validate_sandbox_config(cfg)
    argv: list[str] = [
        "bwrap",
        "--unshare-all",
        "--unshare-net",
        "--die-with-parent",
        "--new-session",
        "--hostname",
        cfg.hostname,
        "--ro-bind",
        "/usr",
        "/usr",
        "--symlink",
        "usr/bin",
        "/bin",
        "--symlink",
        "usr/bin",
        "/sbin",
        "--symlink",
        "usr/lib",
        "/lib",
        "--dir",
        "/etc",
        "--ro-bind",
        "/etc/ld.so.cache",
        "/etc/ld.so.cache",
        "--ro-bind",
        os.path.join(etc_dir, "passwd"),
        "/etc/passwd",
        "--ro-bind",
        os.path.join(etc_dir, "group"),
        "/etc/group",
        "--proc",
        "/proc",
        "--dev",
        "/dev",
        "--size",
        str(cfg.tmp_size_bytes),
        "--tmpfs",
        "/tmp",
        "--perms",
        "0555",
        "--tmpfs",
        "/home",
        "--perms",
        "0555",
        "--tmpfs",
        "/var",
        "--perms",
        "0555",
        "--tmpfs",
        "/run",
        "--dir",
        "/opt",
        "--dir",
        "/work",
    ]

    if cfg.moon_home and os.path.isdir(cfg.moon_home):
        argv.extend(["--ro-bind", os.path.abspath(cfg.moon_home), "/opt/moon"])

    if cfg.solver_bins:
        argv.extend(["--dir", "/opt/solvers"])
        for sb in cfg.solver_bins:
            abs_sb = os.path.abspath(sb)
            base = os.path.basename(abs_sb)
            argv.extend(["--ro-bind", abs_sb, f"/opt/solvers/{base}"])

    cand_abs = os.path.abspath(cfg.candidate_dir)
    if cfg.overlay_candidate:
        argv.extend(["--overlay-src", cand_abs, "--tmp-overlay", "/work/src"])
    else:
        argv.extend(["--ro-bind", cand_abs, "/work/src"])
        # MoonBit 1.0 RC1 takes an advisory lock on `.mooncakes/.moon-lock` even under `--frozen`.
        # Mounting an ephemeral tmp-overlay ONLY on `.mooncakes` keeps all candidate source files
        # strictly EROFS inside `/work/src` while never writing to the host candidate worktree.
        mooncakes_dir = os.path.join(cand_abs, ".mooncakes")
        if os.path.isdir(mooncakes_dir):
            argv.extend(["--overlay-src", mooncakes_dir, "--tmp-overlay", "/work/src/.mooncakes"])

    argv.extend(["--size", str(cfg.build_size_bytes), "--tmpfs", "/work/build"])

    if cfg.scratch_dir:
        argv.extend(["--bind", os.path.abspath(cfg.scratch_dir), "/work/scratch"])

    for src, dst in cfg.extra_ro_binds:
        argv.extend(["--ro-bind", os.path.abspath(src), dst])

    argv.extend(["--remount-ro", "/"])
    argv.extend(["--chdir", cwd])

    path_val = "/opt/moon/bin:/opt/solvers:/usr/bin:/bin" if cfg.solver_bins else "/opt/moon/bin:/usr/bin:/bin"
    env_map = {
        "PATH": path_val,
        "MOON_HOME": "/opt/moon",
        "HOME": "/tmp",
        "TMPDIR": "/tmp",
        "LC_ALL": "C",
        "TZ": "UTC",
    }
    for k, v in sorted(cfg.extra_env.items()):
        env_map[k] = v

    argv.append("--clearenv")
    for k in sorted(env_map):
        argv.extend(["--setenv", k, env_map[k]])

    argv.append("--")
    argv.extend(inner_cmd)
    verify_bwrap_argv_hermetic(argv)
    return argv


def _can_use_systemd_user_scope() -> bool:
    if shutil.which("systemd-run") is None:
        return False
    return bool(os.environ.get("XDG_RUNTIME_DIR") or os.environ.get("DBUS_SESSION_BUS_ADDRESS"))


def _read_stream_bounded(stream: Any, limit_bytes: int, out_buf: list[bytes], trunc_flag: list[bool]) -> None:
    total = 0
    try:
        while True:
            chunk = stream.read(8192)
            if not chunk:
                break
            if total < limit_bytes:
                keep = chunk[: limit_bytes - total]
                out_buf.append(keep)
                total += len(keep)
                if len(keep) < len(chunk):
                    trunc_flag[0] = True
            else:
                trunc_flag[0] = True
    finally:
        try:
            stream.close()
        except OSError:
            pass


def run_in_sandbox(
    cfg: SandboxConfig,
    inner_cmd: list[str],
    *,
    cwd: str = "/work/src",
    cancel_event: threading.Event | None = None,
) -> SandboxResult:
    """Execute inner_cmd inside a hermetic Bubblewrap sandbox with enforced cgroup memory cap,
    bounded output, and strict process-group timeout reaping.
    """
    if shutil.which("bwrap") is None:
        raise RuntimeError("bwrap binary not found on PATH")

    uid = os.getuid()
    gid = os.getgid()
    start = time.monotonic()

    with tempfile.TemporaryDirectory(prefix="mbt-bwrap-etc-") as etc_dir:
        with open(os.path.join(etc_dir, "passwd"), "w", encoding="utf-8") as f:
            f.write(f"sandbox:x:{uid}:{gid}:sandbox:/tmp:/bin/sh\n")
        with open(os.path.join(etc_dir, "group"), "w", encoding="utf-8") as f:
            f.write(f"sandbox:x:{gid}:\n")

        bwrap_argv = build_bwrap_argv(cfg, inner_cmd, etc_dir, cwd=cwd)
        if os.environ.get("SELUNE_SIMULATE_NO_LIMITS") == "1":
            raise SandboxPolicyError("Mandatory process/memory limit enforcement unavailable (fail-closed per P0-03)")

        tasks_max = 512
        use_scope = cfg.use_systemd_memory_cap and _can_use_systemd_user_scope()
        enforced_memory_mb = cfg.memory_mb
        enforced_tasks_max = tasks_max
        limit_mechanism = "systemd-cgroup-v2"

        if use_scope:
            swap_mb = min(256, max(32, cfg.memory_mb // 4))
            spawn_argv = [
                "systemd-run",
                "--user",
                "--scope",
                "--quiet",
                "-p",
                f"MemoryMax={cfg.memory_mb}M",
                "-p",
                f"MemorySwapMax={swap_mb}M",
                "-p",
                f"TasksMax={tasks_max}",
                "--",
                *bwrap_argv,
            ]
            preexec = None
        else:
            spawn_argv = bwrap_argv
            limit_mechanism = "rlimit-as-nproc"
            mem_bytes = cfg.memory_mb * 1024 * 1024
            try:
                _soft_as, hard_as = resource.getrlimit(resource.RLIMIT_AS)
                _soft_np, hard_np = resource.getrlimit(resource.RLIMIT_NPROC)
            except (ValueError, OSError) as exc:
                raise SandboxPolicyError(f"Cannot query kernel rlimits before validation: {exc}") from exc

            eff_as = mem_bytes if hard_as == resource.RLIM_INFINITY else min(mem_bytes, hard_as)
            eff_np = tasks_max if hard_np == resource.RLIM_INFINITY else min(tasks_max, hard_np)
            if eff_as < 64 * 1024 * 1024 or eff_np < 1:
                raise SandboxPolicyError(
                    f"Kernel hard rlimits too restrictive to enforce declared limits (as={eff_as}, nproc={eff_np})"
                )
            enforced_memory_mb = max(1, eff_as // (1024 * 1024))
            enforced_tasks_max = int(eff_np)

            def _apply_rlimit() -> None:
                # Fail closed: never swallow rlimit setup errors!
                resource.setrlimit(resource.RLIMIT_AS, (eff_as, eff_as))
                resource.setrlimit(resource.RLIMIT_NPROC, (eff_np, eff_np))

            preexec = _apply_rlimit

        proc = subprocess.Popen(
            spawn_argv,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            stdin=subprocess.DEVNULL,
            start_new_session=True,
            preexec_fn=preexec,
        )

        stdout_chunks: list[bytes] = []
        stderr_chunks: list[bytes] = []
        stdout_trunc = [False]
        stderr_trunc = [False]
        t_out = threading.Thread(
            target=_read_stream_bounded,
            args=(proc.stdout, cfg.max_output_bytes, stdout_chunks, stdout_trunc),
            daemon=True,
        )
        t_err = threading.Thread(
            target=_read_stream_bounded,
            args=(proc.stderr, cfg.max_output_bytes, stderr_chunks, stderr_trunc),
            daemon=True,
        )
        t_out.start()
        t_err.start()

        timed_out = False
        cancelled = False
        deadline = start + max(0.05, float(cfg.timeout_s))
        try:
            while True:
                if cancel_event is not None and cancel_event.is_set():
                    cancelled = True
                    try:
                        os.killpg(proc.pid, signal.SIGKILL)
                    except ProcessLookupError:
                        pass
                    break
                remaining = deadline - time.monotonic()
                if remaining <= 0:
                    timed_out = True
                    try:
                        os.killpg(proc.pid, signal.SIGKILL)
                    except ProcessLookupError:
                        pass
                    break
                try:
                    proc.wait(timeout=min(0.05, remaining))
                    break
                except subprocess.TimeoutExpired:
                    continue
        finally:
            if proc.poll() is None:
                try:
                    os.killpg(proc.pid, signal.SIGKILL)
                except ProcessLookupError:
                    pass
                try:
                    proc.wait(timeout=2)
                except subprocess.TimeoutExpired:
                    pass
            t_out.join(timeout=2)
            t_err.join(timeout=2)

        stdout = b"".join(stdout_chunks).decode("utf-8", errors="replace")
        stderr = b"".join(stderr_chunks).decode("utf-8", errors="replace")
        duration_ms = int((time.monotonic() - start) * 1000)
        exit_code = None if (timed_out or cancelled) else proc.returncode
        oom_killed = (not timed_out and not cancelled) and (
            exit_code in (137, 143, -signal.SIGKILL, -signal.SIGTERM)
            or (exit_code not in (0, None) and "oom" in stderr.lower())
        )
        exec_policy = cfg.execution_policy()
        receipt_payload = {
            "cancelled": cancelled,
            "enforced_tasks_max": enforced_tasks_max,
            "execution_policy": exec_policy,
            "exit_code": exit_code,
            "inner_cmd": inner_cmd,
            "limit_enforcement_verified": True,
            "limit_mechanism": limit_mechanism,
            "memory_mb": enforced_memory_mb,
            "oom_killed": oom_killed,
            "output_truncated": stdout_trunc[0] or stderr_trunc[0],
            "overlay_candidate": cfg.overlay_candidate,
            "stderr_sha256": sha256_hex(stderr),
            "stdout_sha256": sha256_hex(stdout),
            "timed_out": timed_out,
            "timeout_s": cfg.timeout_s,
        }
        receipt_digest = "sha256:" + sha256_hex(canonical_json(receipt_payload))
        return SandboxResult(
            exit_code=exit_code,
            stdout=stdout,
            stderr=stderr,
            timed_out=timed_out,
            cancelled=cancelled,
            duration_ms=duration_ms,
            bwrap_argv=bwrap_argv,
            receipt_digest=receipt_digest,
            oom_killed=oom_killed,
            output_truncated=stdout_trunc[0] or stderr_trunc[0],
            memory_mb=enforced_memory_mb,
            timeout_s=cfg.timeout_s,
            execution_policy=exec_policy,
            isolation_verified=True,
            limit_mechanism=limit_mechanism,
            enforced_tasks_max=enforced_tasks_max,
            limit_enforcement_verified=True,
        )


def run_sandboxed_job(
    *,
    candidate_dir: str,
    inner_cmd: list[str],
    timeout_s: int = 60,
    memory_mb: int = 2048,
    max_output_bytes: int = 4 * 1024 * 1024,
    moon_home: str | None = None,
    solver_bins: list[str] | None = None,
    scratch_dir: str | None = None,
    overlay_candidate: bool = False,
    extra_ro_binds: list[tuple[str, str]] | None = None,
    extra_env: dict[str, str] | None = None,
    cwd: str = "/work/src",
    use_systemd_memory_cap: bool = True,
    cancel_event: threading.Event | None = None,
) -> SandboxResult:
    """Reusable hermetic sandbox execution entry point for CLI, cells, and policy engine (P0-03 / C01).
    Unconditionally enforces:
    - `bwrap --unshare-all --unshare-net --die-with-parent --new-session --remount-ro / --clearenv`
    - Fixed `LC_ALL=C` and `TZ=UTC`, hidden `/home`, `/var`, `/run`
    - Forbidden credential mount and secret env-var rejection
    - Cgroup v2 memory cap (`systemd-run --user --scope -p MemoryMax=...`) with RLIMIT fallback
    - Bounded output capture and hard process-group timeout
    """
    cfg = SandboxConfig(
        candidate_dir=candidate_dir,
        moon_home=moon_home or os.path.expanduser("~/.moon"),
        scratch_dir=scratch_dir,
        timeout_s=int(timeout_s),
        memory_mb=int(memory_mb),
        max_output_bytes=int(max_output_bytes),
        overlay_candidate=overlay_candidate,
        solver_bins=list(solver_bins or []),
        extra_ro_binds=list(extra_ro_binds or []),
        extra_env=dict(extra_env or {}),
        use_systemd_memory_cap=use_systemd_memory_cap,
    )
    return run_in_sandbox(cfg, inner_cmd, cwd=cwd, cancel_event=cancel_event)


@dataclass
class ProveSummary:
    packages_proved: int
    packages_total: int
    total_goals_proved: int
    failed_goals: int
    timeout_goals: int
    proved_obligations: list[tuple[str, int]]
    parsed_summary: bool


_RE_SUCCEEDED_GOALS = re.compile(r"^\s*Succeeded:\s*(\d+)\s+goals?\s+proved", re.IGNORECASE)
_RE_FAILED_GOALS_LINE = re.compile(r"^\s*Failed\s+goals:\s*(\d+)", re.IGNORECASE)
_RE_SUMMARY_PKGS = re.compile(r"^\s*(\d+)\s+of\s+(\d+)\s+packages?\s+proved", re.IGNORECASE)
_RE_SUMMARY_GOALS = re.compile(r"(\d+)\s+goals?\s+proved", re.IGNORECASE)
_RE_SUMMARY_TIMEOUT = re.compile(r"(\d+)\s+timeout", re.IGNORECASE)


def parse_moon_prove_summary(output: str) -> ProveSummary:
    """Parse real `moon prove --frozen` output into named proved obligations and counts (P1-08 / C15)."""
    obligations: list[tuple[str, int]] = []
    current_pkg = ""
    in_summary = False
    packages_proved = 0
    packages_total = 0
    total_goals_proved = 0
    failed_goals = 0
    timeout_goals = 0
    parsed_summary = False

    for raw_line in output.splitlines():
        trimmed = raw_line.strip()
        if not trimmed:
            continue
        if trimmed == "Summary:":
            in_summary = True
            current_pkg = ""
            continue
        is_indented = raw_line.startswith((" ", "\t"))
        if not in_summary:
            if not is_indented and ":" not in trimmed and " " not in trimmed:
                current_pkg = trimmed
                continue
            m_ok = _RE_SUCCEEDED_GOALS.match(raw_line)
            if m_ok:
                cnt = int(m_ok.group(1))
                if current_pkg and cnt > 0:
                    obligations.append((current_pkg, cnt))
                continue
            m_fg = _RE_FAILED_GOALS_LINE.match(raw_line)
            if m_fg:
                failed_goals += int(m_fg.group(1))
                continue
        else:
            m_pk = _RE_SUMMARY_PKGS.match(raw_line)
            if m_pk:
                packages_proved = int(m_pk.group(1))
                packages_total = int(m_pk.group(2))
                parsed_summary = True
            m_gl = _RE_SUMMARY_GOALS.search(raw_line)
            if m_gl:
                total_goals_proved = int(m_gl.group(1))
                parsed_summary = True
            m_to = _RE_SUMMARY_TIMEOUT.search(raw_line)
            if m_to:
                timeout_goals += int(m_to.group(1))

    if not parsed_summary and obligations:
        total_goals_proved = sum(n for _, n in obligations)
        packages_proved = len(obligations)
        packages_total = len(obligations)
        parsed_summary = True

    return ProveSummary(
        packages_proved=packages_proved,
        packages_total=packages_total,
        total_goals_proved=total_goals_proved,
        failed_goals=failed_goals,
        timeout_goals=timeout_goals,
        proved_obligations=obligations,
        parsed_summary=parsed_summary,
    )


_DIAG_RE = re.compile(
    r"(?P<level>error|warning)(?:\[(?P<code>[A-Za-z0-9_]+)\])?:\s*(?P<file>[^\s:]+):(?P<line>\d+):(?P<col>\d+)(?:-(?P<end_line>\d+):(?P<end_col>\d+))?\s*(?P<msg>.*)",
    re.IGNORECASE,
)


def parse_moon_diagnostics(output: str, default_rule: str) -> list[Diagnostic]:
    """Parse MoonBit 1.0 RC1 NDJSON diagnostics (`--output-json` / `--test-failure-json`) + text fallback."""
    diags: list[Diagnostic] = []
    for raw_line in output.splitlines():
        line = raw_line.strip()
        if not line:
            continue
        if line.startswith("{"):
            try:
                obj = json.loads(line)
            except json.JSONDecodeError:
                obj = None
            if isinstance(obj, dict):
                if obj.get("$message_type") == "diagnostic":
                    lvl = str(obj.get("level", "error")).lower()
                    code = f"E{obj['error_code']}" if "error_code" in obj else default_rule
                    loc = str(obj.get("loc", "1:1"))
                    nums = [int(x) for x in re.findall(r"\d+", loc)]
                    sl = nums[0] if len(nums) >= 1 else 1
                    sc = nums[1] if len(nums) >= 2 else 1
                    el = nums[2] if len(nums) >= 3 else None
                    ec = nums[3] if len(nums) >= 4 else None
                    diags.append(
                        Diagnostic(
                            rule_id=code,
                            level="warning" if lvl == "warning" else ("note" if lvl == "note" else "error"),
                            message=str(obj.get("message", line)),
                            file_uri=str(obj.get("path", "")),
                            start_line=sl,
                            start_column=sc,
                            end_line=el,
                            end_column=ec,
                        )
                    )
                    continue
                if "test_name" in obj:
                    pkg = str(obj.get("package", ""))
                    fname = str(obj.get("filename", ""))
                    uri = f"{pkg}/{fname}" if pkg and fname else fname
                    diags.append(
                        Diagnostic(
                            rule_id="moon-test.failure",
                            level="error",
                            message=f"[{obj['test_name']}] {obj.get('message', 'test failed')}",
                            file_uri=uri,
                            start_line=1,
                            start_column=1,
                        )
                    )
                    continue
        m = _DIAG_RE.search(line)
        if m:
            lvl = m.group("level").lower()
            code = m.group("code") or default_rule
            diags.append(
                Diagnostic(
                    rule_id=code,
                    level="error" if lvl == "error" else "warning",
                    message=m.group("msg").strip() or line,
                    file_uri=m.group("file"),
                    start_line=int(m.group("line")),
                    start_column=int(m.group("col")),
                    end_line=int(m.group("end_line")) if m.group("end_line") else None,
                    end_column=int(m.group("end_col")) if m.group("end_col") else None,
                )
            )
    return diags


def validate_obligation(
    *,
    method: str,  # "moon-check" | "moon-test" | "moon-prove"
    candidate: str,
    candidate_dir: str,
    closure_digest: str,
    definitions: list[str],
    obligation: str,
    specification_digest: str,
    toolchain_digest: str,
    flags: list[str] | None = None,
    timeout_s: int = 60,
    memory_mb: int = 2048,
    moon_home: str | None = None,
    solver_bins: list[str] | None = None,
    required_proved_packages: list[str] | None = None,
    overlay_candidate: bool = False,
    signing_key: bytes | None = None,
    keyid: str | None = None,
    builder_id: str = "https://moonbit.agentic/bwrap-sandbox/v1",
    cancel_event: threading.Event | None = None,
) -> tuple[dict[str, Any], dict[str, Any] | None, dict[str, Any], SandboxResult]:
    """Run moon check / moon test / moon prove hermetically via run_sandboxed_job and emit
    schema-valid moonbit-evidence/1, DSSE envelope (if signing_key provided), and SARIF 2.1.0.
    """
    flags_list = list(flags or [])
    mh = moon_home or os.path.expanduser("~/.moon")
    sb_list = list(solver_bins or [])
    extra_target = [] if overlay_candidate else ["--target-dir", "/work/build"]

    if method == "moon-check":
        cmd = ["/opt/moon/bin/moon", "check", "--frozen", "--output-json", *extra_target, *flags_list]
    elif method == "moon-test":
        cmd = ["/opt/moon/bin/moon", "test", "--frozen", "--test-failure-json", *extra_target, *flags_list]
    elif method == "moon-prove":
        # P1-08: omit --output-json so stdout emits package names & `N goals proved`.
        cmd = ["/opt/moon/bin/moon", "prove", "--frozen", *extra_target, *flags_list]
    else:
        raise ValueError(f"Unsupported validation method: {method!r}")

    assumptions: list[str] = ["sandbox:bwrap-unshare-net", "locale:C", "tz:UTC"]
    if not os.path.isfile(os.path.join(mh, "bin", "moon")):
        receipt = "sha256:" + sha256_hex(canonical_json({"error": "moon_missing", "method": method}))
        sb_res = SandboxResult(None, "", "moon binary not found", False, False, 0, [], receipt)
        status = "unsupported" if method == "moon-prove" else "tool-error"
        assumptions.append("moon_binary_missing")
        rec = build_evidence_record(
            candidate=candidate,
            closure_digest=closure_digest,
            definitions=definitions,
            obligation=obligation,
            specification_digest=specification_digest,
            method=method,
            toolchain_digest=toolchain_digest,
            timeout_s=timeout_s,
            memory_mb=memory_mb,
            assumptions=assumptions,
            result=status,
            receipt_digest=receipt,
        )
        env = (
            sign_intoto_slsa_envelope(rec, signing_key, keyid=keyid, flags=flags_list, builder_id=builder_id)
            if signing_key
            else None
        )
        sarif = export_sarif_2_1_0(rec, [])
        return rec, env, sarif, sb_res

    sb_res = run_sandboxed_job(
        candidate_dir=candidate_dir,
        inner_cmd=cmd,
        timeout_s=timeout_s,
        memory_mb=memory_mb,
        moon_home=mh,
        solver_bins=sb_list,
        overlay_candidate=overlay_candidate,
        cancel_event=cancel_event,
    )
    combined = sb_res.stdout + "\n" + sb_res.stderr
    diags = parse_moon_diagnostics(combined, default_rule=method)

    if sb_res.cancelled:
        status = "cancelled"
    elif sb_res.timed_out:
        status = "timeout"
    elif sb_res.oom_killed:
        status = "tool-error"
        assumptions.append("sandbox_oom_killed")
    elif method == "moon-prove":
        low = combined.lower()
        summary = parse_moon_prove_summary(combined)
        if sb_res.exit_code == 0:
            # P1-08 / C15: NEVER equate exit 0 alone with a valid proof!
            # Require nonempty parsed named proved obligations (`N goals proved` with N > 0).
            if not summary.parsed_summary:
                status = "unknown"
                assumptions.append("prover_unparseable_goal_summary")
            elif summary.total_goals_proved <= 0 or not summary.proved_obligations:
                status = "unsupported"
                assumptions.append("prover_zero_goals_proved")
            elif summary.packages_total <= 0 or summary.packages_proved < summary.packages_total or summary.failed_goals > 0:
                status = "failed"
                assumptions.append("prover_incomplete_packages")
            elif summary.timeout_goals > 0:
                status = "timeout"
                assumptions.append("prover_goal_timeout")
            else:
                proved_names = {pkg for pkg, cnt in summary.proved_obligations if cnt > 0}
                missing_req = [p for p in (required_proved_packages or []) if p not in proved_names]
                if missing_req:
                    status = "failed"
                    assumptions.append("prover_missing_required_packages:" + ",".join(sorted(missing_req)))
                else:
                    status = "proved"
                    assumptions.append(f"proved_goals_total:{summary.total_goals_proved}")
                    for pkg_name, cnt in summary.proved_obligations:
                        assumptions.append(f"proved_obligation:{pkg_name}:{cnt}")
        elif any(
            tok in low
            for tok in (
                "failed to locate any smt solver",
                "unrecognized subcommand",
                "unknown subcommand",
                "why3",
                "not found",
                "not installed",
                "unsupported",
                "no such command",
            )
        ):
            status = "unsupported"
            assumptions.append("prover_or_why3_unavailable")
        elif "counterexample" in low:
            status = "counterexample"
        elif "disproved" in low or "refuted" in low or "falsified" in low:
            status = "disproved"
        elif summary.timeout_goals > 0 or "timeout" in low or "timed out" in low:
            status = "timeout"
            assumptions.append("prover_timeout")
        elif "unknown" in low:
            status = "unknown"
        elif summary.failed_goals > 0:
            status = "failed"
            assumptions.append(f"prover_failed_goals:{summary.failed_goals}")
        else:
            status = "tool-error"
    else:
        if sb_res.exit_code == 0:
            status = "passed"
        elif sb_res.exit_code in (126, 127) or "bwrap:" in sb_res.stderr:
            status = "tool-error"
        else:
            status = "failed"

    rec = build_evidence_record(
        candidate=candidate,
        closure_digest=closure_digest,
        definitions=definitions,
        obligation=obligation,
        specification_digest=specification_digest,
        method=method,
        toolchain_digest=toolchain_digest,
        timeout_s=timeout_s,
        memory_mb=memory_mb,
        assumptions=assumptions,
        result=status,
        receipt_digest=sb_res.receipt_digest,
    )
    env = (
        sign_intoto_slsa_envelope(rec, signing_key, keyid=keyid, flags=flags_list, builder_id=builder_id)
        if signing_key
        else None
    )
    sarif = export_sarif_2_1_0(rec, diags)
    return rec, env, sarif, sb_res


class PersistentEvidenceCache:
    """SQLite-backed content-addressed evidence cache with:
    - Mandatory supervisor-provisioned trusted_writers (dict[str, bytes], >=32B secrets; NO defaults!) (P0-08)
    - HMAC-SHA256 writer authentication on write AND re-verification on read (P0-08)
    - Optional DSSE original attestation verification on reuse (P0-04)
    - Full metadata verification (method, specification_digest, obligation, closure, toolchain) on read (P0-04)
    - Audit-only exclusion for timeout, tool-error, cancelled, unknown, unsupported
    - Flaky obligation quarantine list
    - Mandatory >=1% deterministic seeded sampled rerun verification (fail-closed CacheDriftError)
    """

    def __init__(
        self,
        db_path: str,
        *,
        trusted_writers: dict[str, bytes],
        sample_rate_bps: int = 100,
        seed: int = 0x5EED_CAFE,
        attestation_verify_key: bytes | None = None,
    ) -> None:
        if not isinstance(trusted_writers, dict) or not trusted_writers:
            raise TrustConfigurationError(
                "PersistentEvidenceCache requires non-empty supervisor-provisioned trusted_writers: dict[str, bytes]"
            )
        validated_writers: dict[str, bytes] = {}
        for wid, secret in trusted_writers.items():
            if not isinstance(wid, str) or not wid.strip():
                raise TrustConfigurationError("Empty writer_id in trusted_writers")
            if not isinstance(secret, (bytes, bytearray)) or len(secret) < MIN_KEY_BYTES:
                raise TrustConfigurationError(
                    f"Writer {wid!r} secret must be bytes with length >= {MIN_KEY_BYTES}"
                )
            validated_writers[wid] = bytes(secret)

        if sample_rate_bps < 100 or sample_rate_bps > 10000:
            raise ValueError(
                f"sample_rate_bps must be in [100, 10000] (>=1% mandatory), got {sample_rate_bps}"
            )
        if attestation_verify_key is not None and len(attestation_verify_key) < MIN_KEY_BYTES:
            raise TrustConfigurationError(f"attestation_verify_key must be >= {MIN_KEY_BYTES} bytes")

        self.db_path = db_path
        self.sample_rate_bps = sample_rate_bps
        self.seed = seed
        self.trusted_writers: dict[str, bytes] = validated_writers
        self.attestation_verify_key = attestation_verify_key
        self.hit_counter = 0
        self.sampled_reruns = 0
        self.drift_events = 0
        self._conn = sqlite3.connect(db_path)
        self._init_schema()

    def _init_schema(self) -> None:
        cur = self._conn.cursor()
        cur.executescript(
            """
            CREATE TABLE IF NOT EXISTS cache_entries (
                cache_key TEXT PRIMARY KEY,
                obligation TEXT NOT NULL,
                method TEXT NOT NULL,
                specification_digest TEXT NOT NULL,
                status TEXT NOT NULL,
                writer_id TEXT NOT NULL,
                writer_sig TEXT NOT NULL,
                record_json TEXT NOT NULL,
                attestation_json TEXT,
                created_at REAL NOT NULL
            );
            CREATE TABLE IF NOT EXISTS audit_log (
                seq INTEGER PRIMARY KEY AUTOINCREMENT,
                event_type TEXT NOT NULL,
                cache_key TEXT,
                obligation TEXT,
                status TEXT,
                writer_id TEXT,
                detail TEXT,
                created_at REAL NOT NULL
            );
            CREATE TABLE IF NOT EXISTS quarantine (
                obligation TEXT PRIMARY KEY,
                reason TEXT NOT NULL,
                created_at REAL NOT NULL
            );
            CREATE TABLE IF NOT EXISTS supersessions (
                seq INTEGER PRIMARY KEY AUTOINCREMENT,
                target_evidence_id TEXT NOT NULL,
                superseded_by TEXT NOT NULL,
                reason TEXT NOT NULL,
                created_at REAL NOT NULL
            );
            """
        )
        self._conn.commit()

    def close(self) -> None:
        self._conn.close()

    def _audit(
        self,
        event_type: str,
        cache_key: str | None = None,
        obligation: str | None = None,
        status: str | None = None,
        writer_id: str | None = None,
        detail: str = "",
    ) -> None:
        self._conn.execute(
            "INSERT INTO audit_log(event_type, cache_key, obligation, status, writer_id, detail, created_at) "
            "VALUES (?, ?, ?, ?, ?, ?, ?)",
            (event_type, cache_key, obligation, status, writer_id, detail, time.time()),
        )
        self._conn.commit()

    def quarantine_obligation(self, obligation: str, reason: str) -> None:
        self._conn.execute(
            "INSERT OR REPLACE INTO quarantine(obligation, reason, created_at) VALUES (?, ?, ?)",
            (obligation, reason, time.time()),
        )
        self._conn.execute("DELETE FROM cache_entries WHERE obligation = ?", (obligation,))
        self._audit("quarantine", obligation=obligation, detail=reason)

    def is_quarantined(self, obligation: str) -> bool:
        row = self._conn.execute(
            "SELECT 1 FROM quarantine WHERE obligation = ?", (obligation,)
        ).fetchone()
        return row is not None

    def supersede(self, target_evidence_id: str, superseded_by: str, reason: str) -> None:
        """Mark an evidence record superseded for rollback (never deletes original records)."""
        self._conn.execute(
            "INSERT INTO supersessions(target_evidence_id, superseded_by, reason, created_at) VALUES (?, ?, ?, ?)",
            (target_evidence_id, superseded_by, reason, time.time()),
        )
        self._audit("supersede", detail=f"{target_evidence_id}->{superseded_by}:{reason}")

    def _verify_writer_sig(self, writer_id: str, cache_key: str, evidence_id: str, writer_sig: str) -> bool:
        secret = self.trusted_writers.get(writer_id)
        if secret is None:
            return False
        expected = sign_cache_write(writer_id, secret, cache_key, evidence_id)
        return hmac.compare_digest(expected.encode("ascii"), str(writer_sig).encode("ascii"))

    def store(
        self,
        writer_id: str,
        writer_sig: str,
        cache_key: str,
        record: dict[str, Any],
        *,
        attestation: dict[str, Any] | None = None,
    ) -> str:
        """Store an evidence record. Enforces supervisor-provisioned writer MAC, schema validity,
        quarantine, and audit-only exclusions.
        """
        validate_evidence_schema_v1(record)
        obligation = record["claim"]["obligation"]
        method = record["method"]
        spec_digest = record["claim"]["specification_digest"]
        status = verify_status(record["result"])

        if writer_id not in self.trusted_writers:
            self._audit("reject_untrusted_writer", cache_key, obligation, status, writer_id, "not in trusted registry")
            raise UntrustedWriterError(f"Untrusted cache writer rejected: {writer_id!r}")
        if not self._verify_writer_sig(writer_id, cache_key, record["evidence_id"], writer_sig):
            self._audit("reject_invalid_writer_sig", cache_key, obligation, status, writer_id, "HMAC verification failed")
            raise UntrustedWriterError(f"Invalid writer HMAC signature for {writer_id!r}")

        if attestation is not None and self.attestation_verify_key is not None:
            att_rec = verify_intoto_slsa_envelope(attestation, self.attestation_verify_key)
            if att_rec["evidence_id"] != record["evidence_id"]:
                raise CacheIntegrityError("Attestation evidence_id does not match record being stored")

        if self.is_quarantined(obligation):
            self._audit("audit_only_quarantined", cache_key, obligation, status, writer_id, "flaky quarantined")
            return "audit_only_quarantined"

        if status not in SERVABLE_STATUSES:
            self._audit("audit_only_non_servable", cache_key, obligation, status, writer_id, f"status={status}")
            return "audit_only_non_servable"

        att_json = canonical_json(attestation) if attestation is not None else None
        self._conn.execute(
            "INSERT OR REPLACE INTO cache_entries("
            "cache_key, obligation, method, specification_digest, status, writer_id, writer_sig, record_json, attestation_json, created_at"
            ") VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
            (
                cache_key,
                obligation,
                method,
                spec_digest,
                status,
                writer_id,
                writer_sig,
                canonical_json(record),
                att_json,
                time.time(),
            ),
        )
        self._audit("store", cache_key, obligation, status, writer_id, record["evidence_id"])
        return "cached"

    def _should_sample(self, hit_index: int, cache_key: str) -> bool:
        if self.sample_rate_bps >= 10000:
            return True
        digest = hashlib.sha256(f"{self.seed}:{hit_index}:{cache_key}".encode("utf-8")).digest()
        bucket = int.from_bytes(digest[:8], "big") % 10000
        return bucket < self.sample_rate_bps

    def lookup(
        self,
        cache_key: str,
        obligation: str,
        rerun_fn: Callable[[], dict[str, Any]],
        *,
        expected_method: str,
        expected_spec_digest: str,
        expected_closure_digest: str,
        expected_toolchain_digest: str,
    ) -> tuple[str, dict[str, Any] | None]:
        """Lookup cache_key with strict read-time verification of:
        - trusted writer & HMAC signature
        - record schema & evidence_id integrity
        - original DSSE attestation (when attestation_verify_key is configured)
        - exact match of (method, specification_digest, obligation, closure_digest, toolchain_digest)
        - mandatory >=1% sampled rerun verification (raises CacheDriftError and evicts on drift!)
        """
        if self.is_quarantined(obligation):
            self._audit("lookup_bypass_quarantined", cache_key, obligation)
            return "bypassed_quarantined", None

        row = self._conn.execute(
            "SELECT status, writer_id, writer_sig, record_json, attestation_json FROM cache_entries WHERE cache_key = ?",
            (cache_key,),
        ).fetchone()
        if row is None:
            return "miss", None

        status, writer_id, writer_sig, record_json, attestation_json = row
        try:
            cached_record = json.loads(record_json)
            validate_evidence_schema_v1(cached_record)
        except Exception as exc:
            self._conn.execute("DELETE FROM cache_entries WHERE cache_key = ?", (cache_key,))
            self._audit("evict_corrupt_record", cache_key, obligation, status, writer_id, str(exc))
            return "miss", None

        if not self._verify_writer_sig(writer_id, cache_key, cached_record["evidence_id"], writer_sig):
            self._conn.execute("DELETE FROM cache_entries WHERE cache_key = ?", (cache_key,))
            self._audit("evict_untrusted_on_read", cache_key, obligation, status, writer_id)
            return "miss", None

        if self.attestation_verify_key is not None:
            if not attestation_json:
                self._conn.execute("DELETE FROM cache_entries WHERE cache_key = ?", (cache_key,))
                self._audit("evict_missing_attestation", cache_key, obligation, status, writer_id)
                return "miss", None
            try:
                att_rec = verify_intoto_slsa_envelope(json.loads(attestation_json), self.attestation_verify_key)
                if att_rec["evidence_id"] != cached_record["evidence_id"]:
                    raise CacheIntegrityError("attestation evidence_id mismatch")
            except Exception as exc:
                self._conn.execute("DELETE FROM cache_entries WHERE cache_key = ?", (cache_key,))
                self._audit("evict_invalid_attestation", cache_key, obligation, status, writer_id, str(exc))
                return "miss", None

        # Strict defense-in-depth metadata agreement check (P0-04 / C03)
        if (
            cached_record["method"] != expected_method
            or cached_record["claim"]["obligation"] != obligation
            or cached_record["claim"]["specification_digest"] != expected_spec_digest
            or cached_record["subject"]["closure_digest"] != expected_closure_digest
            or cached_record["toolchain_digest"] != expected_toolchain_digest
        ):
            self._conn.execute("DELETE FROM cache_entries WHERE cache_key = ?", (cache_key,))
            self._audit("evict_metadata_mismatch", cache_key, obligation, status, writer_id)
            return "miss", None

        if status not in SERVABLE_STATUSES or cached_record["result"] not in SERVABLE_STATUSES:
            self._conn.execute("DELETE FROM cache_entries WHERE cache_key = ?", (cache_key,))
            self._audit("lookup_refuse_non_servable", cache_key, obligation, status, writer_id)
            return "bypassed_non_servable", None

        self.hit_counter += 1
        if self._should_sample(self.hit_counter, cache_key):
            self.sampled_reruns += 1
            fresh_record = rerun_fn()
            fresh_status = verify_status(fresh_record["result"])
            if fresh_status != cached_record["result"]:
                self.drift_events += 1
                self._conn.execute("DELETE FROM cache_entries WHERE cache_key = ?", (cache_key,))
                self._audit(
                    "cache_drift_detected",
                    cache_key,
                    obligation,
                    fresh_status,
                    writer_id,
                    f"cached={cached_record['result']} fresh={fresh_status}",
                )
                raise CacheDriftError(cache_key, obligation, cached_record["result"], fresh_status)
            self._audit("sampled_hit_verified", cache_key, obligation, status, writer_id)
            return "sampled_hit_verified", cached_record

        return "hit", cached_record


def _cli() -> int:
    parser = argparse.ArgumentParser(description="Selune / MoonBit Agentic Platform Hermetic Sandbox Runner")
    sub = parser.add_subparsers(dest="cmd", required=True)

    p_val = sub.add_parser("validate", help="Run moon check/test/prove inside bwrap sandbox with supervisor trust")
    p_val.add_argument("--method", choices=["moon-check", "moon-test", "moon-prove"], required=True)
    p_val.add_argument("--candidate", required=True)
    p_val.add_argument("--candidate-dir", required=True)
    p_val.add_argument("--closure-digest", required=True)
    p_val.add_argument("--obligation", required=True)
    p_val.add_argument("--spec-digest", required=True)
    p_val.add_argument("--toolchain-digest", required=True)
    p_val.add_argument("--definitions", nargs="+", required=True)
    p_val.add_argument("--flags", nargs="*", default=[])
    p_val.add_argument("--timeout-s", type=int, default=60)
    p_val.add_argument("--memory-mb", type=int, default=2048)
    p_val.add_argument("--moon-home", default=os.path.expanduser("~/.moon"))
    p_val.add_argument("--solver-bins", nargs="*", default=[], help="Explicit RO solver binaries (e.g. z3, cvc5)")
    p_val.add_argument("--required-proved-packages", nargs="*", default=[])
    p_val.add_argument("--overlay-candidate", action="store_true", help="Use tmp-overlay instead of strict RO candidate bind")
    p_val.add_argument("--cache-db", help="Optional SQLite evidence cache DB path")
    p_val.add_argument("--sample-rate-bps", type=int, default=100)
    p_val.add_argument("--writer-id", required=True, help="Writer ID authenticated against supervisor trusted_writers")
    p_val.add_argument("--trust-config", help="Supervisor-provisioned trust JSON (or env SELUNE_TRUST_CONFIG)")
    p_val.add_argument("--attestation-key-file", help="Supervisor-provisioned attestation keyfile")
    p_val.add_argument("--trusted-writers-file", help="Supervisor-provisioned trusted writers JSON file")
    p_val.add_argument("--builder-id", help="Supervisor-provisioned builder ID")
    p_val.add_argument("--out-evidence", help="Write moonbit-evidence/1 JSON")
    p_val.add_argument("--out-attestation", help="Write DSSE in-toto/SLSA envelope JSON")
    p_val.add_argument("--out-sarif", help="Write SARIF 2.1.0 JSON")

    p_job = sub.add_parser("job", help="Run an arbitrary command inside enforced hermetic bwrap sandbox (P0-03)")
    p_job.add_argument("--candidate-dir", required=True)
    p_job.add_argument("--timeout-s", type=int, default=60)
    p_job.add_argument("--memory-mb", type=int, default=2048)
    p_job.add_argument("--moon-home", default=os.path.expanduser("~/.moon"))
    p_job.add_argument("--solver-bins", nargs="*", default=[])
    p_job.add_argument("--scratch-dir")
    p_job.add_argument("--overlay-candidate", action="store_true")
    p_job.add_argument("--cwd", default="/work/src")
    p_job.add_argument("inner_cmd", nargs=argparse.REMAINDER)

    args = parser.parse_args()

    if args.cmd == "job":
        inner = list(args.inner_cmd)
        if inner and inner[0] == "--":
            inner = inner[1:]
        if not inner:
            print(canonical_json({"error": "missing inner_cmd after --"}), file=sys.stderr)
            return 2
        res = run_sandboxed_job(
            candidate_dir=args.candidate_dir,
            inner_cmd=inner,
            timeout_s=args.timeout_s,
            memory_mb=args.memory_mb,
            moon_home=args.moon_home,
            solver_bins=args.solver_bins,
            scratch_dir=args.scratch_dir,
            overlay_candidate=args.overlay_candidate,
            cwd=args.cwd,
        )
        print(
            canonical_json(
                {
                    "cancelled": res.cancelled,
                    "duration_ms": res.duration_ms,
                    "execution_policy": res.execution_policy,
                    "exit_code": res.exit_code,
                    "isolation_verified": res.isolation_verified,
                    "memory_mb": res.memory_mb,
                    "oom_killed": res.oom_killed,
                    "output_truncated": res.output_truncated,
                    "receipt_digest": res.receipt_digest,
                    "stderr": res.stderr,
                    "stdout": res.stdout,
                    "timed_out": res.timed_out,
                    "timeout_s": res.timeout_s,
                }
            )
        )
        return 0 if (not res.timed_out and not res.cancelled and res.exit_code == 0) else 1

    if args.cmd == "validate":
        # P0-08: Fail closed if supervisor trust configuration is missing or caller writer_id is untrusted!
        try:
            trust = load_supervisor_trust_config(
                trust_config_path=args.trust_config,
                attestation_key_file=args.attestation_key_file,
                trusted_writers_file=args.trusted_writers_file,
                builder_id=args.builder_id,
            )
            writer_secret = trust.writer_secret_for(args.writer_id)
        except (TrustConfigurationError, UntrustedWriterError) as exc:
            print(canonical_json({"error": str(exc), "status": "untrusted"}), file=sys.stderr)
            return 2

        cfg_policy = SandboxConfig(
            candidate_dir=args.candidate_dir,
            moon_home=args.moon_home,
            timeout_s=args.timeout_s,
            memory_mb=args.memory_mb,
            overlay_candidate=args.overlay_candidate,
            solver_bins=args.solver_bins,
        ).execution_policy()

        def _run_fresh() -> tuple[dict[str, Any], dict[str, Any] | None, dict[str, Any]]:
            rec, env, sarif, _ = validate_obligation(
                method=args.method,
                candidate=args.candidate,
                candidate_dir=args.candidate_dir,
                closure_digest=args.closure_digest,
                definitions=args.definitions,
                obligation=args.obligation,
                specification_digest=args.spec_digest,
                toolchain_digest=args.toolchain_digest,
                flags=args.flags,
                timeout_s=args.timeout_s,
                memory_mb=args.memory_mb,
                moon_home=args.moon_home,
                solver_bins=args.solver_bins,
                required_proved_packages=args.required_proved_packages,
                overlay_candidate=args.overlay_candidate,
                signing_key=trust.attestation_key,
                keyid=trust.attestation_keyid,
                builder_id=trust.builder_id,
            )
            return rec, env, sarif

        if args.cache_db:
            cache = PersistentEvidenceCache(
                args.cache_db,
                trusted_writers=trust.trusted_writers,
                sample_rate_bps=args.sample_rate_bps,
                attestation_verify_key=trust.attestation_key,
            )
            try:
                ck = compute_cache_key(
                    args.obligation,
                    args.closure_digest,
                    args.toolchain_digest,
                    args.flags,
                    method=args.method,
                    specification_digest=args.spec_digest,
                    execution_policy=cfg_policy,
                )
                outcome, cached_rec = cache.lookup(
                    ck,
                    args.obligation,
                    lambda: _run_fresh()[0],
                    expected_method=args.method,
                    expected_spec_digest=args.spec_digest,
                    expected_closure_digest=args.closure_digest,
                    expected_toolchain_digest=args.toolchain_digest,
                )
                if cached_rec is not None:
                    # P0-04: Emit exact cache-provenance record bound to the original verified command/receipt.
                    rec = build_cache_provenance_record(
                        cached_rec,
                        new_candidate=args.candidate,
                        new_definitions=args.definitions,
                        cache_key=ck,
                        expected_method=args.method,
                        expected_obligation=args.obligation,
                        expected_spec_digest=args.spec_digest,
                        expected_closure_digest=args.closure_digest,
                        expected_toolchain_digest=args.toolchain_digest,
                        sampled_verified=(outcome == "sampled_hit_verified"),
                    )
                    env = sign_intoto_slsa_envelope(
                        rec,
                        trust.attestation_key,
                        keyid=trust.attestation_keyid,
                        flags=args.flags,
                        builder_id=trust.builder_id,
                    )
                    sarif = export_sarif_2_1_0(rec, [])
                else:
                    rec, env, sarif = _run_fresh()
                    wsig = sign_cache_write(args.writer_id, writer_secret, ck, rec["evidence_id"])
                    cache.store(args.writer_id, wsig, ck, rec, attestation=env)
            finally:
                cache.close()
        else:
            rec, env, sarif = _run_fresh()

        if args.out_evidence:
            Path(args.out_evidence).write_text(canonical_json(rec) + "\n", encoding="utf-8")
        if args.out_attestation and env is not None:
            Path(args.out_attestation).write_text(canonical_json(env) + "\n", encoding="utf-8")
        if args.out_sarif:
            Path(args.out_sarif).write_text(json.dumps(sarif, indent=2) + "\n", encoding="utf-8")
        print(canonical_json(rec))
        return 0 if rec["result"] in ("passed", "proved") else 1
    return 2


if __name__ == "__main__":
    raise SystemExit(_cli())
