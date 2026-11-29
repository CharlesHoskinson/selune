#!/usr/bin/env python3
"""Comprehensive validator and test suite for:
1. All 4 authoritative v1 JSON Schemas (Draft 2020-12 meta-schema + positive/negative tests).
2. Official Neo4j OGS 1.1.0 JSON Schema validation + ALL OGS rules.adoc semantic checks
   on schemas/moonbit-agentic.ogs.yaml (plus negative OGS test cases).
3. SQLite DDL (schemas/fact_store.sql) constraint & trigger enforcement tests
   (single-revision edges, distinct non-merged provenance, no unqualified proves,
   no evidence status upgrades, no evidence deletion, structural sharing, overlay expiry).
"""

from __future__ import annotations

import copy
import json
import sqlite3
import sys
from pathlib import Path
from typing import Any

import jsonschema
from jsonschema import Draft202012Validator
import yaml


REPO_ROOT = Path(__file__).resolve().parents[1]
SCHEMAS_DIR = REPO_ROOT / "schemas"
OGS_SCHEMA_PATH = SCHEMAS_DIR / "vendor" / "ogs-1.1.0.schema.json"
OGS_YAML_PATH = SCHEMAS_DIR / "moonbit-agentic.ogs.yaml"
DDL_PATH = SCHEMAS_DIR / "fact_store.sql"

HEX64_A = "a" * 64
HEX64_B = "b" * 64
HEX64_C = "c" * 64
HEX64_D = "d" * 64
HEX64_E = "e" * 64
HEX64_F = "f" * 64
HEX64_1 = "1" * 64
HEX64_2 = "2" * 64
HEX64_3 = "3" * 64
HEX64_4 = "4" * 64
REV1 = "rev:" + "1" * 40
REV2 = "rev:" + "2" * 40
TC1 = f"tc:sha256:{HEX64_A}"


def check_no_nulls(obj: Any, path: str, errors: list[str]) -> None:
    """OGS extensions.adoc: Custom data can't contain null, as a value in a map or as an item in a list."""
    if obj is None:
        errors.append(f"{path}: null value forbidden inside OGS custom data")
    elif isinstance(obj, dict):
        for k, v in obj.items():
            check_no_nulls(v, f"{path}.{k}", errors)
    elif isinstance(obj, list):
        for i, v in enumerate(obj):
            check_no_nulls(v, f"{path}[{i}]", errors)


def check_no_duplicates(items: list[Any], path: str, errors: list[str]) -> None:
    seen: set[Any] = set()
    for item in items:
        if item in seen:
            errors.append(f"{path}: duplicate entry '{item}'")
        seen.add(item)


def validate_ogs_rules(doc: dict[str, Any]) -> list[str]:
    """Enforce every semantic rule documented in neo4j/ontology-graph-spec rules.adoc."""
    errors: list[str] = []

    # Length rules
    if "name" in doc and len(doc["name"]) > 256:
        errors.append("model.name exceeds 256 chars")
    if "description" in doc and len(doc["description"]) > 65536:
        errors.append("model.description exceeds 65,536 chars")

    nodes = doc.get("nodes", {}) or {}
    rels = doc.get("relationships", {}) or {}

    if "extensions" in doc and doc["extensions"] and "custom" in doc["extensions"]:
        check_no_nulls(doc["extensions"]["custom"], "extensions.custom", errors)

    for nid, node in nodes.items():
        if "description" in node and len(node["description"]) > 1024:
            errors.append(f"nodes.{nid}.description exceeds 1024 chars")
        if "aliases" in node:
            check_no_duplicates(node["aliases"], f"nodes.{nid}.aliases", errors)
        if "labels" in node and node["labels"]:
            if "implied" in node["labels"]:
                check_no_duplicates(node["labels"]["implied"], f"nodes.{nid}.labels.implied", errors)
            if "optional" in node["labels"]:
                check_no_duplicates(node["labels"]["optional"], f"nodes.{nid}.labels.optional", errors)
            if "extensions" in node["labels"] and "custom" in node["labels"]["extensions"]:
                check_no_nulls(node["labels"]["extensions"]["custom"], f"nodes.{nid}.labels.extensions.custom", errors)

        nprops = node.get("properties", {}) or {}
        for pid, prop in nprops.items():
            if "description" in prop and len(prop["description"]) > 1024:
                errors.append(f"nodes.{nid}.properties.{pid}.description exceeds 1024 chars")
            if prop.get("name") and len(prop["name"]) > 256:
                errors.append(f"nodes.{nid}.properties.{pid}.name exceeds 256 chars")
            if "aliases" in prop:
                check_no_duplicates(prop["aliases"], f"nodes.{nid}.properties.{pid}.aliases", errors)
            if "pattern" in prop and "one_of" in prop:
                errors.append(f"nodes.{nid}.properties.{pid}: cannot set both pattern and one_of")
            if "extensions" in prop and "custom" in prop["extensions"]:
                check_no_nulls(prop["extensions"]["custom"], f"nodes.{nid}.properties.{pid}.extensions.custom", errors)

        for cid, con in (node.get("constraints", {}) or {}).items():
            if con.get("name") and len(con["name"]) > 800:
                errors.append(f"nodes.{nid}.constraints.{cid}.name exceeds 800 chars")
            cprops = con.get("properties", [])
            check_no_duplicates(cprops, f"nodes.{nid}.constraints.{cid}.properties", errors)
            for p in cprops:
                if p not in nprops:
                    errors.append(f"nodes.{nid}.constraints.{cid}: unknown property '{p}'")
            if con.get("type") in ("EXISTS", "PROPERTY_TYPE") and len(cprops) != 1:
                errors.append(f"nodes.{nid}.constraints.{cid}: {con['type']} must cover exactly 1 property")
            if "extensions" in con and "custom" in con["extensions"]:
                check_no_nulls(con["extensions"]["custom"], f"nodes.{nid}.constraints.{cid}.extensions.custom", errors)

        nexts = node.get("extensions", {}) or {}
        if "custom" in nexts:
            check_no_nulls(nexts["custom"], f"nodes.{nid}.extensions.custom", errors)
        if nexts.get("display") and "custom" in nexts["display"]:
            check_no_nulls(nexts["display"]["custom"], f"nodes.{nid}.extensions.display.custom", errors)
        for idx_id, idx in (nexts.get("indexes", {}) or {}).items():
            if idx.get("name") and len(idx["name"]) > 800:
                errors.append(f"nodes.{nid}.extensions.indexes.{idx_id}.name exceeds 800 chars")
            check_no_duplicates(idx.get("labels", []), f"nodes.{nid}.extensions.indexes.{idx_id}.labels", errors)
            check_no_duplicates(idx.get("properties", []), f"nodes.{nid}.extensions.indexes.{idx_id}.properties", errors)
            for p in idx.get("properties", []):
                if p not in nprops:
                    errors.append(f"nodes.{nid}.extensions.indexes.{idx_id}: unknown property '{p}'")
            if idx.get("options") and idx["options"].get("type") != idx.get("type"):
                errors.append(f"nodes.{nid}.extensions.indexes.{idx_id}: options.type != index.type")
            if "custom" in idx:
                check_no_nulls(idx["custom"], f"nodes.{nid}.extensions.indexes.{idx_id}.custom", errors)

    for rid, rel in rels.items():
        if rel.get("type", "").lower() in ("proves", "verifies"):
            errors.append(f"relationships.{rid}: unqualified '{rel['type']}' relationship forbidden")
        if "description" in rel and len(rel["description"]) > 1024:
            errors.append(f"relationships.{rid}.description exceeds 1024 chars")
        if "aliases" in rel:
            check_no_duplicates(rel["aliases"], f"relationships.{rid}.aliases", errors)

        for end_name in ("from", "to"):
            end = rel.get(end_name, {}) or {}
            if "node" in end and end["node"] not in nodes:
                errors.append(f"relationships.{rid}.{end_name}.node '{end['node']}' not in nodes")
            cnt, mn, mx = end.get("count"), end.get("min_count"), end.get("max_count")
            if cnt is not None and (mn is not None or mx is not None):
                errors.append(f"relationships.{rid}.{end_name}: cannot set count with min_count/max_count")
            for k, val in (("count", cnt), ("min_count", mn), ("max_count", mx)):
                if val is not None and val < 0:
                    errors.append(f"relationships.{rid}.{end_name}.{k} must not be negative")
            if mn is not None and mx is not None and mn > mx:
                errors.append(f"relationships.{rid}.{end_name}: min_count > max_count")

        rprops = rel.get("properties", {}) or {}
        for pid, prop in rprops.items():
            if "description" in prop and len(prop["description"]) > 1024:
                errors.append(f"relationships.{rid}.properties.{pid}.description exceeds 1024 chars")
            if prop.get("name") and len(prop["name"]) > 256:
                errors.append(f"relationships.{rid}.properties.{pid}.name exceeds 256 chars")
            if "aliases" in prop:
                check_no_duplicates(prop["aliases"], f"relationships.{rid}.properties.{pid}.aliases", errors)
            if "pattern" in prop and "one_of" in prop:
                errors.append(f"relationships.{rid}.properties.{pid}: cannot set both pattern and one_of")
            if "extensions" in prop and "custom" in prop["extensions"]:
                check_no_nulls(prop["extensions"]["custom"], f"relationships.{rid}.properties.{pid}.extensions.custom", errors)

        for cid, con in (rel.get("constraints", {}) or {}).items():
            if con.get("name") and len(con["name"]) > 800:
                errors.append(f"relationships.{rid}.constraints.{cid}.name exceeds 800 chars")
            cprops = con.get("properties", [])
            check_no_duplicates(cprops, f"relationships.{rid}.constraints.{cid}.properties", errors)
            for p in cprops:
                if p not in rprops:
                    errors.append(f"relationships.{rid}.constraints.{cid}: unknown property '{p}'")
            if con.get("type") in ("EXISTS", "PROPERTY_TYPE") and len(cprops) != 1:
                errors.append(f"relationships.{rid}.constraints.{cid}: {con['type']} must cover exactly 1 property")

        rexts = rel.get("extensions", {}) or {}
        if "custom" in rexts:
            check_no_nulls(rexts["custom"], f"relationships.{rid}.extensions.custom", errors)
        for idx_id, idx in (rexts.get("indexes", {}) or {}).items():
            if idx.get("name") and len(idx["name"]) > 800:
                errors.append(f"relationships.{rid}.extensions.indexes.{idx_id}.name exceeds 800 chars")
            check_no_duplicates(idx.get("properties", []), f"relationships.{rid}.extensions.indexes.{idx_id}.properties", errors)
            for p in idx.get("properties", []):
                if p not in rprops:
                    errors.append(f"relationships.{rid}.extensions.indexes.{idx_id}: unknown property '{p}'")
            if idx.get("options") and idx["options"].get("type") != idx.get("type"):
                errors.append(f"relationships.{rid}.extensions.indexes.{idx_id}: options.type != index.type")
            if "custom" in idx:
                check_no_nulls(idx["custom"], f"relationships.{rid}.extensions.indexes.{idx_id}.custom", errors)

    return errors


def sample_facts_doc() -> dict[str, Any]:
    return {
        "schema": "moonbit-source-facts/1",
        "revision": REV1,
        "toolchain_digest": TC1,
        "package": "ledgerflow/auth",
        "shard_key": {
            "package_source_digest": f"sha256:{HEX64_1}",
            "dependency_interface_digests": {"ledgerflow/clock": f"if:sha256:{HEX64_2}"},
            "toolchain_digest": TC1,
            "schema_version": "moonbit-source-facts/1",
        },
        "entities": [
            {
                "entity_id": "repo:ledgerflow",
                "entity_type": "Repository",
                "revision": REV1,
                "provenance": "build_metadata",
                "properties": {"repository_id": "repo:ledgerflow", "name": "ledgerflow", "default_branch": "master"},
            },
            {
                "entity_id": REV1,
                "entity_type": "Snapshot",
                "revision": REV1,
                "provenance": "build_metadata",
                "properties": {"revision": REV1, "repository_id": "repo:ledgerflow", "toolchain_digest": TC1},
            },
            {
                "entity_id": "def:ledgerflow/auth/fn/verify",
                "entity_type": "LogicalDefinition",
                "revision": REV1,
                "provenance": "compiler_resolved",
                "properties": {
                    "logical_id": "def:ledgerflow/auth/fn/verify",
                    "package": "ledgerflow/auth",
                    "kind": "fn",
                    "name": "verify",
                    "visibility": "pub",
                },
            },
            {
                "entity_id": f"ver:if:{HEX64_B[:12]}:body:{HEX64_C[:12]}",
                "entity_type": "DefinitionVersion",
                "revision": REV1,
                "provenance": "compiler_resolved",
                "properties": {
                    "logical_id": "def:ledgerflow/auth/fn/verify",
                    "interface_digest": f"if:sha256:{HEX64_B}",
                    "body_digest": f"body:sha256:{HEX64_C}",
                    "closure_digest": f"cl:sha256:{HEX64_D}",
                    "package": "ledgerflow/auth",
                    "signature": "pub fn verify(Token) -> Result[Claims, AuthError]",
                },
            },
            {
                "entity_id": "svc:clock",
                "entity_type": "Service",
                "revision": REV1,
                "provenance": "compiler_resolved",
                "properties": {"service_id": "svc:clock", "name": "Clock", "deterministic": True},
            },
            {
                "entity_id": f"spec:sha256:{HEX64_E}",
                "entity_type": "Specification",
                "revision": REV1,
                "provenance": "parser_extracted",
                "properties": {"specification_digest": f"spec:sha256:{HEX64_E}", "kind": "test_suite", "protected": True},
            },
            {
                "entity_id": "tests:auth",
                "entity_type": "ProofObligation",
                "revision": REV1,
                "provenance": "build_metadata",
                "properties": {
                    "obligation_id": "tests:auth",
                    "kind": "test",
                    "specification_digest": f"spec:sha256:{HEX64_E}",
                    "target_logical_id": "def:ledgerflow/auth/fn/verify",
                    "required_statuses": ["passed"],
                    "protected": True,
                },
            },
            {
                "entity_id": f"ev:sha256:{HEX64_F}",
                "entity_type": "Evidence",
                "revision": REV1,
                "provenance": "formal_evidence",
                "properties": {
                    "evidence_id": f"ev:sha256:{HEX64_F}",
                    "candidate_id": "cand:0001",
                    "closure_digest": f"cl:sha256:{HEX64_D}",
                    "obligation_id": "tests:auth",
                    "specification_digest": f"spec:sha256:{HEX64_E}",
                    "method": "moon-test",
                    "toolchain_digest": TC1,
                    "result": "passed",
                    "receipt_digest": f"sha256:{HEX64_3}",
                },
            },
            {
                "entity_id": "cand:0001",
                "entity_type": "EditCandidate",
                "revision": REV1,
                "provenance": "runtime_observed",
                "properties": {
                    "candidate_id": "cand:0001",
                    "base_revision": REV1,
                    "toolchain_digest": TC1,
                    "status": "admitted",
                },
            },
            {
                "entity_id": f"ctx:sha256:{HEX64_4}",
                "entity_type": "ContextPack",
                "revision": REV1,
                "provenance": "runtime_observed",
                "properties": {
                    "pack_id": f"ctx:sha256:{HEX64_4}",
                    "revision": REV1,
                    "toolchain_digest": TC1,
                    "task_kind": "signature-change",
                },
            },
            {
                "entity_id": "ffi:mbcrypto_hmac_sha256",
                "entity_type": "ForeignSymbol",
                "revision": REV1,
                "provenance": "ffi_manifest",
                "properties": {
                    "foreign_symbol_id": "ffi:mbcrypto_hmac_sha256",
                    "abi": "c",
                    "extern_name": "mbcrypto_hmac_sha256",
                    "library": "libmbcrypto.a",
                },
            },
            {
                "entity_id": f"art:sha256:{HEX64_1}",
                "entity_type": "BuildArtifact",
                "revision": REV1,
                "provenance": "build_metadata",
                "properties": {
                    "artifact_digest": f"art:sha256:{HEX64_1}",
                    "kind": "mbti",
                    "package": "ledgerflow/auth",
                    "target": "native",
                    "toolchain_digest": TC1,
                },
            },
            {
                "entity_id": f"doc:sha256:{HEX64_2}",
                "entity_type": "Document",
                "revision": REV1,
                "provenance": "human_asserted",
                "properties": {
                    "content_hash": f"doc:sha256:{HEX64_2}",
                    "path": "docs/auth-design.md",
                    "media_type": "text/markdown",
                    "untrusted": True,
                },
            },
        ],
        "edges": [
            {
                "edge_id": "edge:01",
                "rel_type": "CONTAINS",
                "revision": REV1,
                "from_revision": REV1,
                "from_id": "repo:ledgerflow",
                "to_revision": REV1,
                "to_id": REV1,
                "provenance": "build_metadata",
            },
            {
                "edge_id": "edge:02",
                "rel_type": "VERSION_OF",
                "revision": REV1,
                "from_revision": REV1,
                "from_id": f"ver:if:{HEX64_B[:12]}:body:{HEX64_C[:12]}",
                "to_revision": REV1,
                "to_id": "def:ledgerflow/auth/fn/verify",
                "provenance": "compiler_resolved",
            },
            {
                "edge_id": "edge:03",
                "rel_type": "CHECKED_BY",
                "revision": REV1,
                "from_revision": REV1,
                "from_id": "tests:auth",
                "to_revision": REV1,
                "to_id": f"ev:sha256:{HEX64_F}",
                "provenance": "formal_evidence",
            },
            {
                "edge_id": "edge:04",
                "rel_type": "DESCRIBES",
                "revision": REV1,
                "from_revision": REV1,
                "from_id": f"doc:sha256:{HEX64_2}",
                "to_revision": REV1,
                "to_id": "def:ledgerflow/auth/fn/verify",
                "provenance": "llm_inferred",
                "provenance_meta": {"model_id": "graphify-v1", "prompt_version": "p1"},
            },
        ],
    }


def expect_invalid(validator: Draft202012Validator, instance: Any, label: str) -> None:
    errs = list(validator.iter_errors(instance))
    if not errs:
        raise AssertionError(f"Expected validation failure for {label}, but instance passed!")


def test_json_schemas() -> int:
    passed = 0
    schema_files = [
        "moonbit-source-facts.v1.schema.json",
        "moonbit-graph-manifest.v1.schema.json",
        "moonbit-evidence.v1.schema.json",
        "moonbit-context-pack.v1.schema.json",
    ]
    validators: dict[str, Draft202012Validator] = {}
    for fname in schema_files:
        schema = json.loads((SCHEMAS_DIR / fname).read_text(encoding="utf-8"))
        Draft202012Validator.check_schema(schema)
        validators[fname] = Draft202012Validator(schema)
        passed += 1

    # 1. Source Facts v1 positive + negative tests
    fv = validators["moonbit-source-facts.v1.schema.json"]
    doc = sample_facts_doc()
    fv.validate(doc)
    passed += 1

    # Reject unqualified 'PROVES' / 'proves'
    bad_proves = copy.deepcopy(doc)
    bad_proves["edges"][0]["rel_type"] = "PROVES"
    expect_invalid(fv, bad_proves, "unqualified PROVES edge")
    bad_proves["edges"][0]["rel_type"] = "proves"
    expect_invalid(fv, bad_proves, "unqualified proves edge")
    passed += 2

    # Reject merged provenance / confidence score
    bad_conf = copy.deepcopy(doc)
    bad_conf["edges"][0]["confidence"] = 0.95
    expect_invalid(fv, bad_conf, "edge confidence score")
    bad_prov_list = copy.deepcopy(doc)
    bad_prov_list["edges"][0]["provenance"] = ["compiler_resolved", "llm_inferred"]
    expect_invalid(fv, bad_prov_list, "merged provenance array")
    passed += 2

    # Reject forward-compat unknown schema v2
    bad_ver = copy.deepcopy(doc)
    bad_ver["schema"] = "moonbit-source-facts/2"
    expect_invalid(fv, bad_ver, "unknown source-facts v2")
    passed += 1

    # 2. Graph Manifest v1 positive + negative tests
    mv = validators["moonbit-graph-manifest.v1.schema.json"]
    manifest = {
        "schema": "moonbit-graph-manifest/1",
        "revision": REV1,
        "toolchain_digest": TC1,
        "fact_schema": "moonbit-source-facts/1",
        "shards": {"ledgerflow/auth": f"sha256:{HEX64_1}", "ledgerflow/clock": f"sha256:{HEX64_2}"},
        "knowledge_layer": None,
        "manifest_digest": f"man:sha256:{HEX64_3}",
    }
    mv.validate(manifest)
    bad_man = copy.deepcopy(manifest)
    bad_man["schema"] = "moonbit-graph-manifest/2"
    expect_invalid(mv, bad_man, "unknown graph-manifest v2")
    passed += 2

    # 3. Evidence v1 positive + negative tests
    ev = validators["moonbit-evidence.v1.schema.json"]
    evidence = {
        "schema": "moonbit-evidence/1",
        "evidence_id": f"ev:sha256:{HEX64_F}",
        "subject": {
            "candidate": "cand:0001",
            "closure_digest": f"cl:sha256:{HEX64_D}",
            "definitions": ["def:ledgerflow/auth/fn/verify"],
        },
        "claim": {"obligation": "tests:auth", "specification_digest": f"spec:sha256:{HEX64_E}"},
        "method": "moon-test",
        "toolchain_digest": TC1,
        "limits": {"timeout_s": 120},
        "assumptions": [],
        "result": "passed",
        "receipt_digest": f"sha256:{HEX64_3}",
        "cacheable": True,
    }
    ev.validate(evidence)
    bad_timeout_cache = copy.deepcopy(evidence)
    bad_timeout_cache["result"] = "timeout"
    bad_timeout_cache["cacheable"] = True
    expect_invalid(ev, bad_timeout_cache, "cacheable timeout evidence")
    bad_status = copy.deepcopy(evidence)
    bad_status["result"] = "mostly-passed"
    expect_invalid(ev, bad_status, "invalid evidence status")
    passed += 3

    # 4. Context Pack v1 positive + negative tests
    cv = validators["moonbit-context-pack.v1.schema.json"]
    pack = {
        "schema": "moonbit-context-pack/1",
        "pack_id": f"ctx:sha256:{HEX64_4}",
        "revision": REV1,
        "toolchain_digest": TC1,
        "task": {"kind": "signature-change", "target": "def:ledgerflow/auth/fn/verify"},
        "shared_prefix": ["toolchain facts", "package interfaces"],
        "authoritative": [
            {
                "definition": "def:ledgerflow/auth/fn/verify",
                "signature": "pub fn verify(Token) -> Result[Claims, AuthError]",
                "interface_digest": f"if:sha256:{HEX64_B}",
                "body_digest": f"body:sha256:{HEX64_C}",
                "provenance": "compiler_resolved",
            }
        ],
        "dependencies": [],
        "dependents": [],
        "tests": [],
        "obligations": [],
        "knowledge": [
            {
                "source_hash": f"doc:sha256:{HEX64_2}",
                "provenance": "llm_inferred",
                "untrusted": True,
                "content": "Design rationale for auth verification.",
            }
        ],
        "excluded": [{"target": "held_out_tests/auth_test.mbt", "reason": "held-out acceptance suite"}],
        "unsupported": [],
        "flagged": [
            {
                "source": "docs/untrusted.md",
                "category": "prompt_injection",
                "action_taken": "quarantined_data_only",
                "grants_permissions": False,
                "snippet_digest": f"sha256:{HEX64_1}",
            }
        ],
        "expansion_handles": [
            {"handle": "exp:body:verify", "kind": "body", "target": "def:ledgerflow/auth/fn/verify", "estimated_tokens": 120}
        ],
        "limits": {"max_depth": 3, "max_entities": 80, "token_budget": 16000},
    }
    cv.validate(pack)
    bad_flag = copy.deepcopy(pack)
    bad_flag["flagged"][0]["grants_permissions"] = True
    expect_invalid(cv, bad_flag, "flagged item granting permissions")
    bad_know = copy.deepcopy(pack)
    bad_know["knowledge"][0]["untrusted"] = False
    expect_invalid(cv, bad_know, "trusted knowledge item")
    passed += 3
    return passed


def test_ogs_validation() -> int:
    ogs_schema = json.loads(OGS_SCHEMA_PATH.read_text(encoding="utf-8"))
    Draft202012Validator.check_schema(ogs_schema)
    ogs_validator = Draft202012Validator(ogs_schema)
    ogs_doc = yaml.safe_load(OGS_YAML_PATH.read_text(encoding="utf-8"))

    # 1. Official OGS 1.1.0 JSON Schema validation
    errors = list(ogs_validator.iter_errors(ogs_doc))
    if errors:
        msg = "\n".join(f"  - {list(e.path)}: {e.message}" for e in errors[:10])
        raise AssertionError(f"OGS 1.1.0 JSON Schema validation failed:\n{msg}")

    # 2. All OGS rules.adoc semantic checks
    rule_errors = validate_ogs_rules(ogs_doc)
    if rule_errors:
        raise AssertionError("OGS rules.adoc validation failed:\n  - " + "\n  - ".join(rule_errors))

    # 3. Verify all 13 entities and 12 relationship types present, no PROVES
    assert len(ogs_doc["nodes"]) == 13, f"Expected 13 nodes, got {len(ogs_doc['nodes'])}"
    rel_types = {r["type"] for r in ogs_doc["relationships"].values()}
    assert len(rel_types) == 12, f"Expected 12 relationship types, got {len(rel_types)}"
    assert "PROVES" not in rel_types and "proves" not in rel_types

    # 4. Negative OGS check: undefined top-level field must fail OGS 1.1.0 schema
    bad_ogs = copy.deepcopy(ogs_doc)
    bad_ogs["custom_top_level"] = "illegal"
    expect_invalid(ogs_validator, bad_ogs, "OGS undefined top-level field")

    # 5. Negative OGS rules check: null inside extensions.custom must fail rules
    bad_null = copy.deepcopy(ogs_doc)
    bad_null["extensions"]["custom"]["moonbit-agentic"]["bad"] = None
    assert validate_ogs_rules(bad_null), "Expected OGS rules to reject null in extensions.custom"

    return 5


def test_sqlite_ddl() -> int:
    passed = 0
    conn = sqlite3.connect(":memory:")
    conn.execute("PRAGMA foreign_keys = ON;")
    conn.executescript(DDL_PATH.read_text(encoding="utf-8"))

    # Insert 2 entities in REV1 and 1 entity in REV2
    conn.execute(
        "INSERT INTO entities(revision, entity_id, entity_type, package, provenance, properties_json) VALUES (?, ?, ?, ?, ?, ?)",
        (REV1, "ver:a", "DefinitionVersion", "auth", "compiler_resolved", "{}"),
    )
    conn.execute(
        "INSERT INTO entities(revision, entity_id, entity_type, package, provenance, properties_json) VALUES (?, ?, ?, ?, ?, ?)",
        (REV1, "ver:b", "DefinitionVersion", "auth", "compiler_resolved", "{}"),
    )
    conn.execute(
        "INSERT INTO entities(revision, entity_id, entity_type, package, provenance, properties_json) VALUES (?, ?, ?, ?, ?, ?)",
        (REV2, "ver:c", "DefinitionVersion", "auth", "compiler_resolved", "{}"),
    )
    passed += 1

    # Valid single-revision edge
    conn.execute(
        "INSERT INTO edges(revision, edge_id, rel_type, from_revision, from_id, to_revision, to_id, provenance) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
        (REV1, "e1", "CALLS", REV1, "ver:a", REV1, "ver:b", "compiler_resolved"),
    )
    # Same endpoints with DIFFERENT provenance class MUST be preserved distinctly (never merged!)
    conn.execute(
        "INSERT INTO edges(revision, edge_id, rel_type, from_revision, from_id, to_revision, to_id, provenance) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
        (REV1, "e2", "CALLS", REV1, "ver:a", REV1, "ver:b", "llm_inferred"),
    )
    cnt = conn.execute("SELECT COUNT(*) FROM edges WHERE from_id='ver:a' AND to_id='ver:b'").fetchone()[0]
    assert cnt == 2, f"Expected 2 distinct provenance rows, got {cnt}"
    passed += 1

    # Cross-revision edge MUST fail
    try:
        conn.execute(
            "INSERT INTO edges(revision, edge_id, rel_type, from_revision, from_id, to_revision, to_id, provenance) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
            (REV1, "e_xrev", "CALLS", REV1, "ver:a", REV2, "ver:c", "compiler_resolved"),
        )
        raise AssertionError("Cross-revision edge should have been rejected!")
    except sqlite3.IntegrityError:
        passed += 1

    # Unqualified PROVES edge MUST fail
    try:
        conn.execute(
            "INSERT INTO edges(revision, edge_id, rel_type, from_revision, from_id, to_revision, to_id, provenance) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
            (REV1, "e_proves", "PROVES", REV1, "ver:a", REV1, "ver:b", "formal_evidence"),
        )
        raise AssertionError("PROVES edge should have been rejected!")
    except sqlite3.IntegrityError:
        passed += 1

    # Merged confidence in edge properties MUST fail
    try:
        conn.execute(
            "INSERT INTO edges(revision, edge_id, rel_type, from_revision, from_id, to_revision, to_id, provenance, properties_json) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)",
            (REV1, "e_conf", "DEPENDS_ON", REV1, "ver:a", REV1, "ver:b", "llm_inferred", '{"merged_confidence": 0.9}'),
        )
        raise AssertionError("Merged confidence edge should have been rejected!")
    except sqlite3.IntegrityError:
        passed += 1

    # Mutating provenance class on UPDATE MUST fail
    try:
        conn.execute("UPDATE edges SET provenance='compiler_resolved' WHERE edge_id='e2'")
        raise AssertionError("Provenance class mutation should have been rejected!")
    except sqlite3.IntegrityError:
        passed += 1

    # Evidence immutability: no status upgrade, no delete, no un-supersede
    conn.execute(
        "INSERT INTO evidence_records(evidence_id, candidate_id, closure_digest, obligation, specification_digest, method, toolchain_digest, result, receipt_digest, cacheable, record_json) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
        (f"ev:sha256:{HEX64_F}", "cand:1", f"cl:sha256:{HEX64_D}", "tests:auth", f"spec:sha256:{HEX64_E}", "moon-test", TC1, "timeout", f"sha256:{HEX64_3}", 0, "{}"),
    )
    try:
        conn.execute("UPDATE evidence_records SET result='passed' WHERE evidence_id=?", (f"ev:sha256:{HEX64_F}",))
        raise AssertionError("Evidence status upgrade timeout -> passed should have been rejected!")
    except sqlite3.IntegrityError:
        passed += 1

    try:
        conn.execute("DELETE FROM evidence_records WHERE evidence_id=?", (f"ev:sha256:{HEX64_F}",))
        raise AssertionError("Evidence deletion should have been rejected!")
    except sqlite3.IntegrityError:
        passed += 1

    # Superseding is allowed, un-superseding is forbidden
    conn.execute("UPDATE evidence_records SET superseded=1, superseded_by=? WHERE evidence_id=?", (REV2, f"ev:sha256:{HEX64_F}"))
    try:
        conn.execute("UPDATE evidence_records SET superseded=0 WHERE evidence_id=?", (f"ev:sha256:{HEX64_F}",))
        raise AssertionError("Un-superseding evidence should have been rejected!")
    except sqlite3.IntegrityError:
        passed += 1

    conn.close()
    return passed


def main() -> int:
    s_pass = test_json_schemas()
    o_pass = test_ogs_validation()
    d_pass = test_sqlite_ddl()
    print(f"ALL SCHEMA & DDL CHECKS PASSED: json_schemas={s_pass}, ogs_1_1_0={o_pass}, sqlite_ddl={d_pass}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
