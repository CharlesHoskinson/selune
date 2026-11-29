#!/usr/bin/env python3
"""Canonical Draft 2020-12 serializers & validators for the 4 v1 platform contracts:
- moonbit-source-facts/1  (schemas/moonbit-source-facts.v1.schema.json)
- moonbit-graph-manifest/1 (schemas/moonbit-graph-manifest.v1.schema.json)
- moonbit-evidence/1      (schemas/moonbit-evidence.v1.schema.json)
- moonbit-context-pack/1  (schemas/moonbit-context-pack.v1.schema.json)

Shared by `fact_store.py`, `index_workspace.py`, CLI, and MCP so emitted artifacts
never drift from the authoritative JSON Schemas. Works with pure Python stdlib
(built-in strict mirror checks) AND automatically runs `jsonschema.Draft202012Validator`
when `jsonschema` is available in the environment.
"""

from __future__ import annotations

import hashlib
import hmac
import json
import re
from pathlib import Path
from typing import Any


REPO_ROOT = Path(__file__).resolve().parents[3]
SCHEMAS_DIR = REPO_ROOT / "schemas"

SUPPORTED_FACT_SCHEMA = "moonbit-source-facts/1"
SUPPORTED_MANIFEST_SCHEMA = "moonbit-graph-manifest/1"
SUPPORTED_EVIDENCE_SCHEMA = "moonbit-evidence/1"
SUPPORTED_CONTEXT_PACK_SCHEMA = "moonbit-context-pack/1"

SCHEMA_FILES: dict[str, Path] = {
    SUPPORTED_FACT_SCHEMA: SCHEMAS_DIR / "moonbit-source-facts.v1.schema.json",
    SUPPORTED_MANIFEST_SCHEMA: SCHEMAS_DIR / "moonbit-graph-manifest.v1.schema.json",
    SUPPORTED_EVIDENCE_SCHEMA: SCHEMAS_DIR / "moonbit-evidence.v1.schema.json",
    SUPPORTED_CONTEXT_PACK_SCHEMA: SCHEMAS_DIR / "moonbit-context-pack.v1.schema.json",
}

ENTITY_TYPES = frozenset({
    "Repository",
    "Snapshot",
    "LogicalDefinition",
    "DefinitionVersion",
    "Service",
    "Specification",
    "ProofObligation",
    "Evidence",
    "EditCandidate",
    "ContextPack",
    "ForeignSymbol",
    "BuildArtifact",
    "Document",
})

RELATIONSHIP_TYPES = frozenset({
    "CONTAINS",
    "VERSION_OF",
    "DEPENDS_ON",
    "CALLS",
    "REQUIRES_SERVICE",
    "SPECIFIED_BY",
    "CREATES_OBLIGATION",
    "CHECKED_BY",
    "DERIVED_FROM",
    "CONTEXT_FOR",
    "BINDS_FOREIGN_SYMBOL",
    "DESCRIBES",
})

PROVENANCE_CLASSES = frozenset({
    "compiler_resolved",
    "parser_extracted",
    "build_metadata",
    "ffi_manifest",
    "runtime_observed",
    "formal_evidence",
    "human_asserted",
    "llm_inferred",
})

EVIDENCE_STATUSES = frozenset({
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
})

EVIDENCE_METHODS = frozenset({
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
})

FORBIDDEN_MERGED_KEYS = frozenset({
    "confidence",
    "merged_confidence",
    "combined_score",
    "merged_provenance",
    "provenance_classes",
})

RE_SHA256 = re.compile(r"^sha256:[0-9a-f]{64}$")
RE_REV = re.compile(r"^rev:[0-9a-f]{7,64}$")
RE_TC = re.compile(r"^tc:sha256:[0-9a-f]{64}$")
RE_DEF = re.compile(r"^def:[A-Za-z0-9_.-]+(/[A-Za-z0-9_.-]+)+/[A-Za-z0-9_.:@$-]+$")
RE_IF = re.compile(r"^if:sha256:[0-9a-f]{64}$")
RE_BODY = re.compile(r"^body:sha256:[0-9a-f]{64}$")
RE_CL = re.compile(r"^cl:sha256:[0-9a-f]{64}$")
RE_EV = re.compile(r"^ev:sha256:[0-9a-f]{64}$")
RE_CTX = re.compile(r"^ctx:sha256:[0-9a-f]{64}$")
RE_MAN = re.compile(r"^man:sha256:[0-9a-f]{64}$")
RE_CAND = re.compile(r"^cand:[A-Za-z0-9_.:-]+$")
RE_REPO = re.compile(r"^repo:[A-Za-z0-9_.:/-]+$")
RE_SVC = re.compile(r"^svc:[A-Za-z0-9_.:/-]+$")
RE_SPEC = re.compile(r"^(spec:)?sha256:[0-9a-f]{64}$")
RE_OBL = re.compile(r"^[A-Za-z0-9_.:/@-]+$")
RE_FFI = re.compile(r"^ffi:[A-Za-z0-9_.:/@-]+$")
RE_ART = re.compile(r"^(art:)?sha256:[0-9a-f]{64}$")
RE_DOC = re.compile(r"^(doc:)?sha256:[0-9a-f]{64}$")
RE_SIG_HEX = re.compile(r"^[0-9a-f]{64,128}$")
RE_EXP_HANDLE = re.compile(r"^exp:[A-Za-z0-9_.:-]+$")

_VALIDATOR_CACHE: dict[str, Any] = {}


class FactStoreError(Exception):
    """Base error for fact store invariant violations."""


class SchemaVersionError(FactStoreError):
    """Raised on unsupported or forward-incompatible schema versions."""


class InvariantViolationError(FactStoreError):
    """Raised on cross-revision edges, merged provenance, unqualified proves, or digest mismatch."""


class SchemaValidationError(FactStoreError):
    """Raised when a document violates its authoritative Draft 2020-12 JSON Schema."""

    def __init__(self, message: str, errors: list[str] | None = None) -> None:
        super().__init__(message)
        self.errors: list[str] = list(errors or [message])


def canonical_json_bytes(obj: Any) -> bytes:
    """Deterministic UTF-8 canonical JSON bytes (sorted keys, compact separators, no NaN)."""
    return json.dumps(obj, sort_keys=True, separators=(",", ":"), ensure_ascii=True, allow_nan=False).encode("utf-8")


def sha256_hex(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def compute_shard_digest(shard_doc: dict[str, Any]) -> str:
    return f"sha256:{sha256_hex(canonical_json_bytes(shard_doc))}"


def compute_shard_key_digest(
    package_source_digest: str,
    dependency_interface_digests: dict[str, str],
    toolchain_digest: str,
    schema_version: str = SUPPORTED_FACT_SCHEMA,
) -> str:
    key_obj = {
        "package_source_digest": package_source_digest,
        "dependency_interface_digests": dict(sorted(dependency_interface_digests.items())),
        "toolchain_digest": toolchain_digest,
        "schema_version": schema_version,
    }
    return f"sha256:{sha256_hex(canonical_json_bytes(key_obj))}"


def compute_manifest_digest(manifest: dict[str, Any]) -> str:
    """Compute canonical manifest digest over core content fields (excluding manifest_digest & signature)."""
    core: dict[str, Any] = {
        "schema": manifest["schema"],
        "revision": manifest["revision"],
        "toolchain_digest": manifest["toolchain_digest"],
        "fact_schema": manifest["fact_schema"],
        "shards": dict(sorted(manifest["shards"].items())),
        "knowledge_layer": manifest.get("knowledge_layer"),
    }
    if manifest.get("parent_revision") is not None:
        core["parent_revision"] = manifest["parent_revision"]
    if manifest.get("overlay") is not None:
        core["overlay"] = manifest["overlay"]
    return f"man:sha256:{sha256_hex(canonical_json_bytes(core))}"


def sign_manifest_hmac(manifest: dict[str, Any], secret_key: bytes, key_id: str) -> dict[str, Any]:
    digest = compute_manifest_digest(manifest)
    sig_hex = hmac.new(secret_key, digest.encode("utf-8"), hashlib.sha256).hexdigest()
    signed = dict(manifest)
    signed["manifest_digest"] = digest
    signed["signature"] = {
        "algorithm": "hmac-sha256",
        "key_id": key_id,
        "signature_hex": sig_hex,
    }
    return signed


def verify_manifest_integrity(manifest: dict[str, Any], secret_key: bytes | None = None) -> str:
    if manifest.get("schema") != SUPPORTED_MANIFEST_SCHEMA:
        raise SchemaVersionError(f"Unsupported manifest schema: {manifest.get('schema')!r}")
    if manifest.get("fact_schema") != SUPPORTED_FACT_SCHEMA:
        raise SchemaVersionError(f"Unsupported fact schema in manifest: {manifest.get('fact_schema')!r}")

    expected_digest = compute_manifest_digest(manifest)
    declared = manifest.get("manifest_digest")
    if declared is not None and declared != expected_digest:
        raise InvariantViolationError(
            f"Manifest digest mismatch: declared={declared}, computed={expected_digest}"
        )

    sig = manifest.get("signature")
    if secret_key is not None:
        if not sig:
            raise InvariantViolationError("Manifest signature required but missing")
        if sig.get("algorithm") != "hmac-sha256":
            raise InvariantViolationError(f"Unsupported manifest signature algorithm: {sig.get('algorithm')!r}")
        expected_sig = hmac.new(secret_key, expected_digest.encode("utf-8"), hashlib.sha256).hexdigest()
        if not hmac.compare_digest(expected_sig, str(sig.get("signature_hex", ""))):
            raise InvariantViolationError("Manifest HMAC-SHA256 signature verification failed")
    return expected_digest


def _is_int(v: Any) -> bool:
    return isinstance(v, int) and not isinstance(v, bool)


def _check_keys(
    obj: Any,
    required: set[str],
    allowed: set[str],
    path: str,
    errors: list[str],
) -> bool:
    if not isinstance(obj, dict):
        errors.append(f"{path}: expected object, got {type(obj).__name__}")
        return False
    missing = sorted(required - set(obj.keys()))
    if missing:
        errors.append(f"{path}: missing required field(s): {missing}")
    extra = sorted(set(obj.keys()) - allowed)
    if extra:
        errors.append(f"{path}: unexpected additional field(s): {extra}")
    return not missing and not extra


def _check_regex(val: Any, pattern: re.Pattern[str], path: str, errors: list[str]) -> None:
    if not isinstance(val, str) or not pattern.match(val):
        errors.append(f"{path}: value {val!r} does not match {pattern.pattern}")


def _check_span(span: Any, path: str, errors: list[str]) -> None:
    req = {"file_path", "start_line", "start_col", "end_line", "end_col"}
    if not _check_keys(span, req, req, path, errors):
        return
    if not isinstance(span["file_path"], str) or not (1 <= len(span["file_path"]) <= 1024):
        errors.append(f"{path}.file_path: expected non-empty string")
    for k in ("start_line", "start_col", "end_line", "end_col"):
        if not _is_int(span[k]) or span[k] < 0:
            errors.append(f"{path}.{k}: expected non-negative integer")


def _check_prov_meta(meta: Any, path: str, errors: list[str]) -> None:
    allowed = {"extractor", "source_document_hash", "model_id", "prompt_version", "recorded_by"}
    _check_keys(meta, set(), allowed, path, errors)
    if isinstance(meta, dict):
        if "source_document_hash" in meta:
            _check_regex(meta["source_document_hash"], RE_DOC, f"{path}.source_document_hash", errors)
        for k in ("extractor", "model_id", "prompt_version", "recorded_by"):
            if k in meta and (not isinstance(meta[k], str) or not meta[k]):
                errors.append(f"{path}.{k}: expected non-empty string")


ENTITY_PROP_SPEC: dict[str, tuple[set[str], set[str]]] = {
    "Repository": (
        {"repository_id", "name"},
        {"repository_id", "name", "default_branch", "root_uri"},
    ),
    "Snapshot": (
        {"revision", "repository_id", "toolchain_digest"},
        {"revision", "repository_id", "toolchain_digest", "parent_revision", "manifest_digest", "is_candidate"},
    ),
    "LogicalDefinition": (
        {"logical_id", "package", "kind", "name", "visibility"},
        {"logical_id", "package", "kind", "name", "visibility", "span"},
    ),
    "DefinitionVersion": (
        {"logical_id", "interface_digest", "body_digest", "closure_digest", "package", "signature"},
        {
            "logical_id",
            "interface_digest",
            "body_digest",
            "closure_digest",
            "package",
            "signature",
            "doc_comment",
            "span",
            "target",
            "feature_flags",
        },
    ),
    "Service": (
        {"service_id", "name", "deterministic"},
        {"service_id", "name", "trait_logical_id", "description", "deterministic"},
    ),
    "Specification": (
        {"specification_digest", "kind", "protected"},
        {"specification_digest", "spec_id", "kind", "file_path", "protected"},
    ),
    "ProofObligation": (
        {"obligation_id", "kind", "specification_digest", "protected"},
        {"obligation_id", "kind", "specification_digest", "target_logical_id", "required_statuses", "protected"},
    ),
    "Evidence": (
        {
            "evidence_id",
            "candidate_id",
            "closure_digest",
            "obligation_id",
            "specification_digest",
            "method",
            "toolchain_digest",
            "result",
            "receipt_digest",
        },
        {
            "evidence_id",
            "candidate_id",
            "closure_digest",
            "obligation_id",
            "specification_digest",
            "method",
            "toolchain_digest",
            "result",
            "receipt_digest",
            "superseded",
        },
    ),
    "EditCandidate": (
        {"candidate_id", "base_revision", "toolchain_digest", "status"},
        {"candidate_id", "base_revision", "toolchain_digest", "status", "read_set_digest", "overlay_manifest_digest"},
    ),
    "ContextPack": (
        {"pack_id", "revision", "toolchain_digest", "task_kind"},
        {"pack_id", "revision", "toolchain_digest", "task_kind", "task_target", "token_budget", "max_depth", "max_entities"},
    ),
    "ForeignSymbol": (
        {"foreign_symbol_id", "abi", "extern_name"},
        {"foreign_symbol_id", "abi", "extern_name", "library", "safety_contract_digest"},
    ),
    "BuildArtifact": (
        {"artifact_digest", "kind", "package", "target", "toolchain_digest"},
        {"artifact_digest", "kind", "package", "target", "toolchain_digest", "relative_path"},
    ),
    "Document": (
        {"content_hash", "path", "media_type", "untrusted"},
        {"content_hash", "path", "media_type", "title", "untrusted", "prompt_injection_flagged"},
    ),
}

LOGICAL_DEF_KINDS = frozenset({
    "fn", "method", "struct", "enum", "type", "trait", "trait_impl",
    "const", "let", "error", "typealias", "test", "package",
})
VISIBILITY_ENUM = frozenset({"pub", "pub_readonly", "pub_all", "pub_open", "priv"})
SPEC_KINDS = frozenset({"mbtp_predicate", "proof_contract", "quint_spec", "test_suite", "held_out_test", "policy_rule"})
OBLIGATION_KINDS = frozenset({"compile", "test", "property_test", "proof", "quint_invariant", "policy_gate", "mutation_gate"})
CANDIDATE_STATUSES = frozenset({"pending", "validating", "admitted", "committed", "rejected", "cancelled", "expired"})
FFI_ABIS = frozenset({"c", "wasm", "js", "wit"})
ARTIFACT_KINDS = frozenset({"mbti", "core", "wasm", "native_bin", "js", "scip", "ogs", "sarif", "attestation"})
EDGE_PROP_KEYS = frozenset({"role", "call_site_file", "call_site_line", "call_site_col", "is_direct", "section"})


def _validate_entity_props_builtin(etype: str, props: Any, path: str, errors: list[str]) -> None:
    req, allowed = ENTITY_PROP_SPEC[etype]
    if not _check_keys(props, req, allowed, path, errors):
        return
    if "span" in props:
        _check_span(props["span"], f"{path}.span", errors)
    if etype == "Repository":
        _check_regex(props["repository_id"], RE_REPO, f"{path}.repository_id", errors)
    elif etype == "Snapshot":
        _check_regex(props["revision"], RE_REV, f"{path}.revision", errors)
        _check_regex(props["repository_id"], RE_REPO, f"{path}.repository_id", errors)
        _check_regex(props["toolchain_digest"], RE_TC, f"{path}.toolchain_digest", errors)
        if "parent_revision" in props:
            _check_regex(props["parent_revision"], RE_REV, f"{path}.parent_revision", errors)
        if "manifest_digest" in props:
            _check_regex(props["manifest_digest"], RE_MAN, f"{path}.manifest_digest", errors)
    elif etype == "LogicalDefinition":
        _check_regex(props["logical_id"], RE_DEF, f"{path}.logical_id", errors)
        if props["kind"] not in LOGICAL_DEF_KINDS:
            errors.append(f"{path}.kind: invalid kind {props['kind']!r}")
        if props["visibility"] not in VISIBILITY_ENUM:
            errors.append(f"{path}.visibility: invalid visibility {props['visibility']!r}")
    elif etype == "DefinitionVersion":
        _check_regex(props["logical_id"], RE_DEF, f"{path}.logical_id", errors)
        _check_regex(props["interface_digest"], RE_IF, f"{path}.interface_digest", errors)
        _check_regex(props["body_digest"], RE_BODY, f"{path}.body_digest", errors)
        _check_regex(props["closure_digest"], RE_CL, f"{path}.closure_digest", errors)
        if not isinstance(props["signature"], str) or not props["signature"]:
            errors.append(f"{path}.signature: expected non-empty string")
        if "feature_flags" in props and (
            not isinstance(props["feature_flags"], list)
            or not all(isinstance(x, str) and x for x in props["feature_flags"])
        ):
            errors.append(f"{path}.feature_flags: expected list of non-empty strings")
    elif etype == "Service":
        _check_regex(props["service_id"], RE_SVC, f"{path}.service_id", errors)
        if not isinstance(props["deterministic"], bool):
            errors.append(f"{path}.deterministic: expected boolean")
        if "trait_logical_id" in props:
            _check_regex(props["trait_logical_id"], RE_DEF, f"{path}.trait_logical_id", errors)
    elif etype == "Specification":
        _check_regex(props["specification_digest"], RE_SPEC, f"{path}.specification_digest", errors)
        if props["kind"] not in SPEC_KINDS:
            errors.append(f"{path}.kind: invalid spec kind {props['kind']!r}")
        if not isinstance(props["protected"], bool):
            errors.append(f"{path}.protected: expected boolean")
    elif etype == "ProofObligation":
        _check_regex(props["obligation_id"], RE_OBL, f"{path}.obligation_id", errors)
        if props["kind"] not in OBLIGATION_KINDS:
            errors.append(f"{path}.kind: invalid obligation kind {props['kind']!r}")
        _check_regex(props["specification_digest"], RE_SPEC, f"{path}.specification_digest", errors)
        if not isinstance(props["protected"], bool):
            errors.append(f"{path}.protected: expected boolean")
        if "target_logical_id" in props:
            _check_regex(props["target_logical_id"], RE_DEF, f"{path}.target_logical_id", errors)
        if "required_statuses" in props:
            if not isinstance(props["required_statuses"], list) or any(
                s not in EVIDENCE_STATUSES for s in props["required_statuses"]
            ):
                errors.append(f"{path}.required_statuses: invalid status entry")
    elif etype == "Evidence":
        _check_regex(props["evidence_id"], RE_EV, f"{path}.evidence_id", errors)
        _check_regex(props["candidate_id"], RE_CAND, f"{path}.candidate_id", errors)
        _check_regex(props["closure_digest"], RE_CL, f"{path}.closure_digest", errors)
        _check_regex(props["obligation_id"], RE_OBL, f"{path}.obligation_id", errors)
        _check_regex(props["specification_digest"], RE_SPEC, f"{path}.specification_digest", errors)
        _check_regex(props["toolchain_digest"], RE_TC, f"{path}.toolchain_digest", errors)
        _check_regex(props["receipt_digest"], RE_SHA256, f"{path}.receipt_digest", errors)
        if props["result"] not in EVIDENCE_STATUSES:
            errors.append(f"{path}.result: invalid evidence status {props['result']!r}")
    elif etype == "EditCandidate":
        _check_regex(props["candidate_id"], RE_CAND, f"{path}.candidate_id", errors)
        _check_regex(props["base_revision"], RE_REV, f"{path}.base_revision", errors)
        _check_regex(props["toolchain_digest"], RE_TC, f"{path}.toolchain_digest", errors)
        if props["status"] not in CANDIDATE_STATUSES:
            errors.append(f"{path}.status: invalid candidate status {props['status']!r}")
        if "read_set_digest" in props:
            _check_regex(props["read_set_digest"], RE_SHA256, f"{path}.read_set_digest", errors)
        if "overlay_manifest_digest" in props:
            _check_regex(props["overlay_manifest_digest"], RE_MAN, f"{path}.overlay_manifest_digest", errors)
    elif etype == "ContextPack":
        _check_regex(props["pack_id"], RE_CTX, f"{path}.pack_id", errors)
        _check_regex(props["revision"], RE_REV, f"{path}.revision", errors)
        _check_regex(props["toolchain_digest"], RE_TC, f"{path}.toolchain_digest", errors)
    elif etype == "ForeignSymbol":
        _check_regex(props["foreign_symbol_id"], RE_FFI, f"{path}.foreign_symbol_id", errors)
        if props["abi"] not in FFI_ABIS:
            errors.append(f"{path}.abi: invalid ABI {props['abi']!r}")
        if "safety_contract_digest" in props:
            _check_regex(props["safety_contract_digest"], RE_SHA256, f"{path}.safety_contract_digest", errors)
    elif etype == "BuildArtifact":
        _check_regex(props["artifact_digest"], RE_ART, f"{path}.artifact_digest", errors)
        if props["kind"] not in ARTIFACT_KINDS:
            errors.append(f"{path}.kind: invalid artifact kind {props['kind']!r}")
        _check_regex(props["toolchain_digest"], RE_TC, f"{path}.toolchain_digest", errors)
    elif etype == "Document":
        _check_regex(props["content_hash"], RE_DOC, f"{path}.content_hash", errors)
        if not isinstance(props["untrusted"], bool):
            errors.append(f"{path}.untrusted: expected boolean")


def _validate_shard_builtin(doc: Any) -> list[str]:
    errors: list[str] = []
    req = {"schema", "revision", "toolchain_digest", "package", "entities", "edges"}
    allowed = req | {"shard_key"}
    if not _check_keys(doc, req, allowed, "shard", errors):
        return errors
    if doc["schema"] != SUPPORTED_FACT_SCHEMA:
        errors.append(f"shard.schema: expected {SUPPORTED_FACT_SCHEMA!r}, got {doc['schema']!r}")
    _check_regex(doc["revision"], RE_REV, "shard.revision", errors)
    _check_regex(doc["toolchain_digest"], RE_TC, "shard.toolchain_digest", errors)
    if not isinstance(doc["package"], str) or not (1 <= len(doc["package"]) <= 256):
        errors.append("shard.package: expected non-empty string <= 256 chars")
    if "shard_key" in doc:
        sk = doc["shard_key"]
        sk_req = {"package_source_digest", "dependency_interface_digests", "toolchain_digest", "schema_version"}
        if _check_keys(sk, sk_req, sk_req, "shard.shard_key", errors):
            _check_regex(sk["package_source_digest"], RE_SHA256, "shard.shard_key.package_source_digest", errors)
            _check_regex(sk["toolchain_digest"], RE_TC, "shard.shard_key.toolchain_digest", errors)
            if sk["schema_version"] != SUPPORTED_FACT_SCHEMA:
                errors.append("shard.shard_key.schema_version: must equal 'moonbit-source-facts/1'")
            deps = sk["dependency_interface_digests"]
            if not isinstance(deps, dict):
                errors.append("shard.shard_key.dependency_interface_digests: expected object")
            else:
                for dp, dif in deps.items():
                    _check_regex(dif, RE_IF, f"shard.shard_key.dependency_interface_digests[{dp!r}]", errors)
    if not isinstance(doc["entities"], list):
        errors.append("shard.entities: expected array")
    else:
        for i, ent in enumerate(doc["entities"]):
            ep = f"shard.entities[{i}]"
            er = {"entity_id", "entity_type", "revision", "provenance", "properties"}
            ea = er | {"provenance_meta"}
            if not _check_keys(ent, er, ea, ep, errors):
                continue
            if not isinstance(ent["entity_id"], str) or not ent["entity_id"]:
                errors.append(f"{ep}.entity_id: expected non-empty string")
            etype = ent["entity_type"]
            if etype not in ENTITY_TYPES:
                errors.append(f"{ep}.entity_type: invalid entity type {etype!r}")
            else:
                _validate_entity_props_builtin(etype, ent["properties"], f"{ep}.properties", errors)
            _check_regex(ent["revision"], RE_REV, f"{ep}.revision", errors)
            if ent["provenance"] not in PROVENANCE_CLASSES:
                errors.append(f"{ep}.provenance: invalid provenance {ent['provenance']!r}")
            if "provenance_meta" in ent:
                _check_prov_meta(ent["provenance_meta"], f"{ep}.provenance_meta", errors)
    if not isinstance(doc["edges"], list):
        errors.append("shard.edges: expected array")
    else:
        for i, edge in enumerate(doc["edges"]):
            ep = f"shard.edges[{i}]"
            er = {"edge_id", "rel_type", "revision", "from_revision", "from_id", "to_revision", "to_id", "provenance"}
            ea = er | {"provenance_meta", "properties"}
            if not _check_keys(edge, er, ea, ep, errors):
                continue
            if not isinstance(edge["edge_id"], str) or not edge["edge_id"]:
                errors.append(f"{ep}.edge_id: expected non-empty string")
            if edge["rel_type"] not in RELATIONSHIP_TYPES:
                errors.append(f"{ep}.rel_type: invalid relationship type {edge['rel_type']!r}")
            _check_regex(edge["revision"], RE_REV, f"{ep}.revision", errors)
            _check_regex(edge["from_revision"], RE_REV, f"{ep}.from_revision", errors)
            _check_regex(edge["to_revision"], RE_REV, f"{ep}.to_revision", errors)
            if edge["provenance"] not in PROVENANCE_CLASSES:
                errors.append(f"{ep}.provenance: invalid provenance {edge['provenance']!r}")
            if "provenance_meta" in edge:
                _check_prov_meta(edge["provenance_meta"], f"{ep}.provenance_meta", errors)
            if "properties" in edge:
                eprops = edge["properties"]
                if _check_keys(eprops, set(), set(EDGE_PROP_KEYS), f"{ep}.properties", errors):
                    for int_k in ("call_site_line", "call_site_col"):
                        if int_k in eprops and (not _is_int(eprops[int_k]) or eprops[int_k] < 0):
                            errors.append(f"{ep}.properties.{int_k}: expected non-negative int")
                    if "is_direct" in eprops and not isinstance(eprops["is_direct"], bool):
                        errors.append(f"{ep}.properties.is_direct: expected bool")
    return errors


def _validate_manifest_builtin(doc: Any) -> list[str]:
    errors: list[str] = []
    req = {"schema", "revision", "toolchain_digest", "fact_schema", "shards", "knowledge_layer"}
    allowed = req | {"manifest_digest", "parent_revision", "signature", "overlay"}
    if not _check_keys(doc, req, allowed, "manifest", errors):
        return errors
    if doc["schema"] != SUPPORTED_MANIFEST_SCHEMA:
        errors.append(f"manifest.schema: expected {SUPPORTED_MANIFEST_SCHEMA!r}")
    if doc["fact_schema"] != SUPPORTED_FACT_SCHEMA:
        errors.append(f"manifest.fact_schema: expected {SUPPORTED_FACT_SCHEMA!r}")
    _check_regex(doc["revision"], RE_REV, "manifest.revision", errors)
    _check_regex(doc["toolchain_digest"], RE_TC, "manifest.toolchain_digest", errors)
    if not isinstance(doc["shards"], dict):
        errors.append("manifest.shards: expected object")
    else:
        for pkg, dig in doc["shards"].items():
            if not isinstance(pkg, str) or not (1 <= len(pkg) <= 256):
                errors.append(f"manifest.shards: invalid package name {pkg!r}")
            _check_regex(dig, RE_SHA256, f"manifest.shards[{pkg!r}]", errors)
    kl = doc["knowledge_layer"]
    if kl is not None:
        _check_regex(kl, RE_SHA256, "manifest.knowledge_layer", errors)
    if "manifest_digest" in doc:
        _check_regex(doc["manifest_digest"], RE_MAN, "manifest.manifest_digest", errors)
    if "parent_revision" in doc and doc["parent_revision"] is not None:
        _check_regex(doc["parent_revision"], RE_REV, "manifest.parent_revision", errors)
    if "signature" in doc:
        sig = doc["signature"]
        sreq = {"algorithm", "key_id", "signature_hex"}
        if _check_keys(sig, sreq, sreq, "manifest.signature", errors):
            if sig["algorithm"] not in ("hmac-sha256", "ed25519"):
                errors.append(f"manifest.signature.algorithm: invalid {sig['algorithm']!r}")
            _check_regex(sig["signature_hex"], RE_SIG_HEX, "manifest.signature.signature_hex", errors)
    if "overlay" in doc:
        ov = doc["overlay"]
        oreq = {"candidate_id", "base_manifest_digest", "expires_at_unix_s"}
        if _check_keys(ov, oreq, oreq, "manifest.overlay", errors):
            _check_regex(ov["candidate_id"], RE_CAND, "manifest.overlay.candidate_id", errors)
            _check_regex(ov["base_manifest_digest"], RE_MAN, "manifest.overlay.base_manifest_digest", errors)
            if not _is_int(ov["expires_at_unix_s"]) or ov["expires_at_unix_s"] < 0:
                errors.append("manifest.overlay.expires_at_unix_s: expected non-negative int")
    return errors


def _validate_evidence_builtin(doc: Any) -> list[str]:
    errors: list[str] = []
    req = {
        "schema", "evidence_id", "subject", "claim", "method",
        "toolchain_digest", "limits", "assumptions", "result", "receipt_digest",
    }
    allowed = req | {"cache_key", "cacheable", "superseded", "superseded_by", "sarif_digest", "attestation"}
    if not _check_keys(doc, req, allowed, "evidence", errors):
        return errors
    if doc["schema"] != SUPPORTED_EVIDENCE_SCHEMA:
        errors.append(f"evidence.schema: expected {SUPPORTED_EVIDENCE_SCHEMA!r}")
    _check_regex(doc["evidence_id"], RE_EV, "evidence.evidence_id", errors)
    _check_regex(doc["toolchain_digest"], RE_TC, "evidence.toolchain_digest", errors)
    _check_regex(doc["receipt_digest"], RE_SHA256, "evidence.receipt_digest", errors)
    if doc["method"] not in EVIDENCE_METHODS:
        errors.append(f"evidence.method: invalid method {doc['method']!r}; allowed: {sorted(EVIDENCE_METHODS)}")
    if doc["result"] not in EVIDENCE_STATUSES:
        errors.append(f"evidence.result: invalid status {doc['result']!r}")
    if doc["result"] in ("timeout", "tool-error", "cancelled") and doc.get("cacheable") is True:
        errors.append(f"evidence.cacheable: result {doc['result']!r} cannot be cacheable")
    subj = doc["subject"]
    sreq = {"candidate", "closure_digest", "definitions"}
    if _check_keys(subj, sreq, sreq, "evidence.subject", errors):
        _check_regex(subj["candidate"], RE_CAND, "evidence.subject.candidate", errors)
        _check_regex(subj["closure_digest"], RE_CL, "evidence.subject.closure_digest", errors)
        defs = subj["definitions"]
        if not isinstance(defs, list) or len(defs) < 1:
            errors.append("evidence.subject.definitions: expected non-empty array of LogicalDefId")
        else:
            if len(set(defs)) != len(defs):
                errors.append("evidence.subject.definitions: duplicate definition entries")
            for idx, d in enumerate(defs):
                _check_regex(d, RE_DEF, f"evidence.subject.definitions[{idx}]", errors)
    claim = doc["claim"]
    creq = {"obligation", "specification_digest"}
    if _check_keys(claim, creq, creq, "evidence.claim", errors):
        if not isinstance(claim["obligation"], str) or not claim["obligation"]:
            errors.append("evidence.claim.obligation: expected non-empty string")
        _check_regex(claim["specification_digest"], RE_SPEC, "evidence.claim.specification_digest", errors)
    lim = doc["limits"]
    if _check_keys(lim, {"timeout_s"}, {"timeout_s", "memory_mb", "max_steps", "seed"}, "evidence.limits", errors):
        if not _is_int(lim["timeout_s"]) or lim["timeout_s"] < 1:
            errors.append("evidence.limits.timeout_s: expected positive int")
    if not isinstance(doc["assumptions"], list) or not all(isinstance(a, str) and a for a in doc["assumptions"]):
        errors.append("evidence.assumptions: expected list of non-empty strings")
    return errors


def _validate_context_pack_builtin(doc: Any) -> list[str]:
    errors: list[str] = []
    req = {
        "schema", "pack_id", "revision", "toolchain_digest", "task",
        "shared_prefix", "authoritative", "dependencies", "dependents",
        "tests", "obligations", "knowledge", "excluded", "unsupported",
        "flagged", "expansion_handles", "limits",
    }
    if not _check_keys(doc, req, req, "context_pack", errors):
        return errors
    if doc["schema"] != SUPPORTED_CONTEXT_PACK_SCHEMA:
        errors.append(f"context_pack.schema: expected {SUPPORTED_CONTEXT_PACK_SCHEMA!r}")
    _check_regex(doc["pack_id"], RE_CTX, "context_pack.pack_id", errors)
    _check_regex(doc["revision"], RE_REV, "context_pack.revision", errors)
    _check_regex(doc["toolchain_digest"], RE_TC, "context_pack.toolchain_digest", errors)
    _check_keys(doc["task"], {"kind", "target"}, {"kind", "target", "summary"}, "context_pack.task", errors)
    if not isinstance(doc["shared_prefix"], list):
        errors.append("context_pack.shared_prefix: expected array")
    for k in ("authoritative", "dependencies", "dependents"):
        if not isinstance(doc[k], list):
            errors.append(f"context_pack.{k}: expected array")
        else:
            for idx, item in enumerate(doc[k]):
                _check_keys(
                    item,
                    {"definition", "signature"},
                    {"definition", "signature", "interface_digest", "body_digest", "body", "file_path", "provenance", "depth"},
                    f"context_pack.{k}[{idx}]",
                    errors,
                )
                if isinstance(item, dict) and "definition" in item:
                    _check_regex(item["definition"], RE_DEF, f"context_pack.{k}[{idx}].definition", errors)
    if not isinstance(doc["knowledge"], list):
        errors.append("context_pack.knowledge: expected array")
    else:
        for idx, item in enumerate(doc["knowledge"]):
            if _check_keys(
                item,
                {"source_hash", "provenance", "untrusted", "content"},
                {"source_hash", "path", "linked_definition", "provenance", "untrusted", "content"},
                f"context_pack.knowledge[{idx}]",
                errors,
            ):
                if item["untrusted"] is not True:
                    errors.append(f"context_pack.knowledge[{idx}].untrusted: must be true")
                if item["provenance"] not in ("human_asserted", "llm_inferred"):
                    errors.append(f"context_pack.knowledge[{idx}].provenance: invalid {item['provenance']!r}")
    if not isinstance(doc["flagged"], list):
        errors.append("context_pack.flagged: expected array")
    else:
        for idx, item in enumerate(doc["flagged"]):
            if _check_keys(
                item,
                {"source", "category", "action_taken", "grants_permissions"},
                {"source", "category", "action_taken", "grants_permissions", "snippet_digest"},
                f"context_pack.flagged[{idx}]",
                errors,
            ):
                if item["grants_permissions"] is not False:
                    errors.append(f"context_pack.flagged[{idx}].grants_permissions: must be false")
    if not isinstance(doc["expansion_handles"], list):
        errors.append("context_pack.expansion_handles: expected array")
    else:
        for idx, item in enumerate(doc["expansion_handles"]):
            if _check_keys(
                item,
                {"handle", "kind", "target"},
                {"handle", "kind", "target", "estimated_tokens"},
                f"context_pack.expansion_handles[{idx}]",
                errors,
            ):
                _check_regex(item["handle"], RE_EXP_HANDLE, f"context_pack.expansion_handles[{idx}].handle", errors)
    _check_keys(
        doc["limits"],
        {"max_depth", "max_entities", "token_budget"},
        {"max_depth", "max_entities", "token_budget", "estimated_tokens"},
        "context_pack.limits",
        errors,
    )
    return errors


def _get_jsonschema_validator(schema_id: str) -> Any | None:
    if schema_id in _VALIDATOR_CACHE:
        return _VALIDATOR_CACHE[schema_id]
    try:
        from jsonschema import Draft202012Validator  # type: ignore[import-not-found]
    except ImportError:
        return None
    schema_path = SCHEMA_FILES[schema_id]
    schema_obj = json.loads(schema_path.read_text(encoding="utf-8"))
    validator = Draft202012Validator(schema_obj)
    _VALIDATOR_CACHE[schema_id] = validator
    return validator


def validate_schema(
    doc: dict[str, Any],
    expected_schema: str | None = None,
    *,
    require_jsonschema: bool = False,
) -> None:
    """Validate `doc` against its authoritative Draft 2020-12 v1 schema.

    Runs strict pure-stdlib validation unconditionally, plus full `jsonschema`
    Draft202012Validator checks whenever `jsonschema` is importable (or fails closed
    when `require_jsonschema=True` and `jsonschema` is absent).
    """
    if not isinstance(doc, dict):
        raise SchemaValidationError("Document must be a JSON object")
    schema_id = expected_schema or doc.get("schema")
    if schema_id not in SCHEMA_FILES:
        raise SchemaVersionError(f"Unsupported schema version: {schema_id!r}")
    if doc.get("schema") != schema_id:
        raise SchemaVersionError(
            f"Unsupported schema version {doc.get('schema')!r}; expected {schema_id!r}"
        )

    if schema_id == SUPPORTED_FACT_SCHEMA:
        errs = _validate_shard_builtin(doc)
    elif schema_id == SUPPORTED_MANIFEST_SCHEMA:
        errs = _validate_manifest_builtin(doc)
    elif schema_id == SUPPORTED_EVIDENCE_SCHEMA:
        errs = _validate_evidence_builtin(doc)
    else:
        errs = _validate_context_pack_builtin(doc)

    if errs:
        raise SchemaValidationError(
            f"{schema_id} schema validation failed ({len(errs)} error(s)): {errs[0]}",
            errors=errs,
        )

    validator = _get_jsonschema_validator(schema_id)
    if validator is None:
        if require_jsonschema:
            raise RuntimeError("jsonschema package is required for Draft 2020-12 validation but is not installed")
        return

    js_errs = [
        f"{'.'.join(str(p) for p in e.path) or '<root>'}: {e.message}"
        for e in sorted(validator.iter_errors(doc), key=lambda e: list(e.path))
    ]
    if js_errs:
        raise SchemaValidationError(
            f"{schema_id} Draft 2020-12 validation failed ({len(js_errs)} error(s)): {js_errs[0]}",
            errors=js_errs,
        )


def validate_fact_shard_schema(shard: dict[str, Any], *, require_jsonschema: bool = False) -> None:
    validate_schema(shard, SUPPORTED_FACT_SCHEMA, require_jsonschema=require_jsonschema)


def validate_graph_manifest_schema(manifest: dict[str, Any], *, require_jsonschema: bool = False) -> None:
    validate_schema(manifest, SUPPORTED_MANIFEST_SCHEMA, require_jsonschema=require_jsonschema)


def validate_evidence_schema(record: dict[str, Any], *, require_jsonschema: bool = False) -> None:
    validate_schema(record, SUPPORTED_EVIDENCE_SCHEMA, require_jsonschema=require_jsonschema)


def validate_context_pack_schema(pack: dict[str, Any], *, require_jsonschema: bool = False) -> None:
    validate_schema(pack, SUPPORTED_CONTEXT_PACK_SCHEMA, require_jsonschema=require_jsonschema)


# ---------- Reusable Canonical Builders & Serializers (P0-07 / C08) ----------

def build_entity_record(
    entity_id: str,
    entity_type: str,
    revision: str,
    provenance: str,
    properties: dict[str, Any],
    provenance_meta: dict[str, Any] | None = None,
) -> dict[str, Any]:
    """Construct and validate a canonical `moonbit-source-facts/1` entity record."""
    if entity_type not in ENTITY_TYPES:
        raise InvariantViolationError(f"Unknown entity_type {entity_type!r}")
    if provenance not in PROVENANCE_CLASSES:
        raise InvariantViolationError(f"Invalid or merged provenance {provenance!r}")
    rec: dict[str, Any] = {
        "entity_id": entity_id,
        "entity_type": entity_type,
        "revision": revision,
        "provenance": provenance,
        "properties": dict(properties),
    }
    if provenance_meta is not None:
        rec["provenance_meta"] = dict(provenance_meta)
    errs: list[str] = []
    _validate_entity_props_builtin(entity_type, rec["properties"], f"entity({entity_id}).properties", errs)
    if errs:
        raise SchemaValidationError(errs[0], errors=errs)
    return rec


def build_edge_record(
    edge_id: str,
    rel_type: str,
    revision: str,
    from_id: str,
    to_id: str,
    provenance: str,
    *,
    from_revision: str | None = None,
    to_revision: str | None = None,
    properties: dict[str, Any] | None = None,
    provenance_meta: dict[str, Any] | None = None,
) -> dict[str, Any]:
    """Construct and validate a canonical single-revision `moonbit-source-facts/1` edge record."""
    if isinstance(rel_type, str) and rel_type.lower() in ("proves", "verifies"):
        raise InvariantViolationError(f"Unqualified relationship {rel_type!r} is forbidden")
    if rel_type not in RELATIONSHIP_TYPES:
        raise InvariantViolationError(f"Unknown relationship type {rel_type!r}")
    if provenance not in PROVENANCE_CLASSES:
        raise InvariantViolationError(f"Invalid or merged provenance {provenance!r}")
    f_rev = revision if from_revision is None else from_revision
    t_rev = revision if to_revision is None else to_revision
    if not (f_rev == revision and t_rev == revision):
        raise InvariantViolationError(
            f"Edge {edge_id!r}: cross-revision edge rejected (rev={revision}, from={f_rev}, to={t_rev})"
        )
    rec: dict[str, Any] = {
        "edge_id": edge_id,
        "rel_type": rel_type,
        "revision": revision,
        "from_revision": f_rev,
        "from_id": from_id,
        "to_revision": t_rev,
        "to_id": to_id,
        "provenance": provenance,
    }
    if provenance_meta is not None:
        rec["provenance_meta"] = dict(provenance_meta)
    if properties is not None:
        rec["properties"] = dict(properties)
    return rec


def build_fact_shard(
    revision: str,
    toolchain_digest: str,
    package: str,
    entities: list[dict[str, Any]],
    edges: list[dict[str, Any]],
    *,
    shard_key: dict[str, Any] | None = None,
    validate: bool = True,
    require_jsonschema: bool = False,
) -> dict[str, Any]:
    """Build a deterministically sorted, Draft 2020-12 compliant `moonbit-source-facts/1` shard."""
    shard: dict[str, Any] = {
        "schema": SUPPORTED_FACT_SCHEMA,
        "revision": revision,
        "toolchain_digest": toolchain_digest,
        "package": package,
        "entities": sorted(entities, key=lambda e: (e["entity_id"], e["provenance"])),
        "edges": sorted(edges, key=lambda e: (e["edge_id"], e["rel_type"], e["provenance"])),
    }
    if shard_key is not None:
        shard["shard_key"] = {
            "package_source_digest": shard_key["package_source_digest"],
            "dependency_interface_digests": dict(sorted(shard_key.get("dependency_interface_digests", {}).items())),
            "toolchain_digest": shard_key["toolchain_digest"],
            "schema_version": shard_key.get("schema_version", SUPPORTED_FACT_SCHEMA),
        }
    if validate:
        validate_fact_shard_schema(shard, require_jsonschema=require_jsonschema)
    return shard


def serialize_fact_shard(
    shard: dict[str, Any],
    *,
    validate: bool = True,
    require_jsonschema: bool = False,
) -> bytes:
    """Validate and serialize a `moonbit-source-facts/1` shard to canonical UTF-8 JSON bytes."""
    canon = dict(shard)
    canon["entities"] = sorted(shard.get("entities", []), key=lambda e: (e["entity_id"], e["provenance"]))
    canon["edges"] = sorted(shard.get("edges", []), key=lambda e: (e["edge_id"], e["rel_type"], e["provenance"]))
    if validate:
        validate_fact_shard_schema(canon, require_jsonschema=require_jsonschema)
    return canonical_json_bytes(canon)


def build_graph_manifest(
    revision: str,
    toolchain_digest: str,
    shards: dict[str, str],
    *,
    knowledge_layer: str | None = None,
    parent_revision: str | None = None,
    secret_key: bytes | None = None,
    key_id: str = "publish-pipeline-v1",
    overlay: dict[str, Any] | None = None,
    validate: bool = True,
    require_jsonschema: bool = False,
) -> dict[str, Any]:
    """Build a Draft 2020-12 compliant `moonbit-graph-manifest/1` manifest with digest & optional HMAC."""
    manifest: dict[str, Any] = {
        "schema": SUPPORTED_MANIFEST_SCHEMA,
        "revision": revision,
        "toolchain_digest": toolchain_digest,
        "fact_schema": SUPPORTED_FACT_SCHEMA,
        "shards": dict(sorted(shards.items())),
        "knowledge_layer": knowledge_layer,
    }
    if parent_revision is not None:
        manifest["parent_revision"] = parent_revision
    if overlay is not None:
        manifest["overlay"] = dict(overlay)
    if secret_key is not None:
        manifest = sign_manifest_hmac(manifest, secret_key, key_id)
    else:
        manifest["manifest_digest"] = compute_manifest_digest(manifest)
    if validate:
        validate_graph_manifest_schema(manifest, require_jsonschema=require_jsonschema)
    return manifest


def serialize_graph_manifest(
    manifest: dict[str, Any],
    *,
    validate: bool = True,
    require_jsonschema: bool = False,
) -> bytes:
    """Validate and serialize a `moonbit-graph-manifest/1` manifest to canonical UTF-8 JSON bytes."""
    if validate:
        validate_graph_manifest_schema(manifest, require_jsonschema=require_jsonschema)
    return canonical_json_bytes(manifest)


def build_evidence_record(
    candidate: str,
    closure_digest: str,
    definitions: list[str],
    obligation: str,
    specification_digest: str,
    method: str,
    toolchain_digest: str,
    limits: dict[str, Any],
    assumptions: list[str],
    result: str,
    receipt_digest: str,
    *,
    cache_key: str | None = None,
    cacheable: bool | None = None,
    superseded: bool | None = None,
    superseded_by: str | None = None,
    sarif_digest: str | None = None,
    attestation: dict[str, Any] | None = None,
    validate: bool = True,
    require_jsonschema: bool = False,
) -> dict[str, Any]:
    """Build an immutable, content-addressed, Draft 2020-12 compliant `moonbit-evidence/1` record."""
    eff_cacheable = (result not in ("timeout", "tool-error", "cancelled")) if cacheable is None else cacheable
    core: dict[str, Any] = {
        "schema": SUPPORTED_EVIDENCE_SCHEMA,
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
        "limits": dict(limits),
        "assumptions": list(assumptions),
        "result": result,
        "receipt_digest": receipt_digest,
        "cacheable": eff_cacheable,
    }
    if cache_key is not None:
        core["cache_key"] = cache_key
    if superseded is not None:
        core["superseded"] = superseded
    if superseded_by is not None:
        core["superseded_by"] = superseded_by
    if sarif_digest is not None:
        core["sarif_digest"] = sarif_digest
    if attestation is not None:
        core["attestation"] = dict(attestation)
    ev_id = f"ev:sha256:{sha256_hex(canonical_json_bytes(core))}"
    record = {"evidence_id": ev_id, **core}
    if validate:
        validate_evidence_schema(record, require_jsonschema=require_jsonschema)
    return record


def serialize_evidence_record(
    record: dict[str, Any],
    *,
    validate: bool = True,
    require_jsonschema: bool = False,
) -> bytes:
    if validate:
        validate_evidence_schema(record, require_jsonschema=require_jsonschema)
    return canonical_json_bytes(record)


def build_context_pack(
    revision: str,
    toolchain_digest: str,
    task: dict[str, Any],
    shared_prefix: list[Any],
    authoritative: list[dict[str, Any]],
    dependencies: list[dict[str, Any]],
    dependents: list[dict[str, Any]],
    tests: list[dict[str, Any]],
    obligations: list[dict[str, Any]],
    knowledge: list[dict[str, Any]],
    excluded: list[dict[str, Any]],
    unsupported: list[dict[str, Any]],
    flagged: list[dict[str, Any]],
    expansion_handles: list[dict[str, Any]],
    limits: dict[str, Any],
    *,
    validate: bool = True,
    require_jsonschema: bool = False,
) -> dict[str, Any]:
    """Build an immutable, content-addressed, Draft 2020-12 compliant `moonbit-context-pack/1` pack."""
    core: dict[str, Any] = {
        "schema": SUPPORTED_CONTEXT_PACK_SCHEMA,
        "revision": revision,
        "toolchain_digest": toolchain_digest,
        "task": dict(task),
        "shared_prefix": list(shared_prefix),
        "authoritative": list(authoritative),
        "dependencies": list(dependencies),
        "dependents": list(dependents),
        "tests": list(tests),
        "obligations": list(obligations),
        "knowledge": list(knowledge),
        "excluded": list(excluded),
        "unsupported": list(unsupported),
        "flagged": list(flagged),
        "expansion_handles": list(expansion_handles),
        "limits": dict(limits),
    }
    pack_id = f"ctx:sha256:{sha256_hex(canonical_json_bytes(core))}"
    pack = {"pack_id": pack_id, **core}
    if validate:
        validate_context_pack_schema(pack, require_jsonschema=require_jsonschema)
    return pack


def serialize_context_pack(
    pack: dict[str, Any],
    *,
    validate: bool = True,
    require_jsonschema: bool = False,
) -> bytes:
    if validate:
        validate_context_pack_schema(pack, require_jsonschema=require_jsonschema)
    return canonical_json_bytes(pack)
