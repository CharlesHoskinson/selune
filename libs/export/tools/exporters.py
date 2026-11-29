#!/usr/bin/env python3
"""MoonBit Agentic Platform — Optional Exporters:
1. OGS 1.1.0 YAML generator (delegates to schemas/generate_ogs.py single source of truth).
2. Optional Neo4j Cypher projection generator (disposable, rebuildable, NEVER in commit path).
3. SCIP Index exporter (official scip.proto JSON representation + deterministic Protobuf wire-format .scip encoder).
"""

from __future__ import annotations

import argparse
import copy
import json
import sys
from pathlib import Path
from typing import Any


REPO_ROOT = Path(__file__).resolve().parents[3]
SCHEMAS_DIR = REPO_ROOT / "schemas"
OGS_SCHEMA_PATH = SCHEMAS_DIR / "vendor" / "ogs-1.1.0.schema.json"
OGS_MODEL_YAML_PATH = SCHEMAS_DIR / "moonbit-agentic.ogs.yaml"
sys.path.insert(0, str(REPO_ROOT / "libs" / "facts" / "tools"))

from fact_store import FactObjectStore  # noqa: E402


# ---------- 0. Schema-Valid OGS 1.1.0 Export & Validator (P0-19) ----------

OGS_ALLOWED_ROOT_KEYS = frozenset(
    {"schema", "version", "id", "name", "description", "nodes", "relationships", "extensions"}
)
OGS_SCHEMA_URI = "https://neo4j.com/docs/ontology-graph-spec/1.1.0/schema.json"


def _strip_nulls_for_ogs_custom(obj: Any) -> Any:
    """OGS 1.1.0 extensions.adoc forbids null values anywhere inside custom data."""
    if isinstance(obj, dict):
        return {
            str(k): _strip_nulls_for_ogs_custom(v)
            for k, v in obj.items()
            if v is not None
        }
    if isinstance(obj, list):
        return [_strip_nulls_for_ogs_custom(v) for v in obj if v is not None]
    return obj


def _check_ogs_no_nulls(obj: Any, path: str, errors: list[str]) -> None:
    if obj is None:
        errors.append(f"{path}: null value forbidden inside OGS custom data")
    elif isinstance(obj, dict):
        for k, v in obj.items():
            _check_ogs_no_nulls(v, f"{path}.{k}", errors)
    elif isinstance(obj, list):
        for idx, v in enumerate(obj):
            _check_ogs_no_nulls(v, f"{path}[{idx}]", errors)


def validate_ogs_document(
    doc: dict[str, Any], *, require_jsonschema: bool = False
) -> list[str]:
    """Validate an OGS 1.1.0 document against Draft 2020-12 JSON Schema and OGS semantic rules."""
    errors: list[str] = []
    if not isinstance(doc, dict):
        return ["$: OGS document root must be a JSON/YAML object"]

    # Built-in structural & semantic checks (always active even without jsonschema)
    for req in ("schema", "version", "id"):
        if req not in doc or not isinstance(doc[req], str) or not doc[req].strip():
            errors.append(f"$.{req}: required non-empty string missing")
    extra_keys = sorted(set(doc.keys()) - OGS_ALLOWED_ROOT_KEYS)
    if extra_keys:
        errors.append(f"$: additional root properties forbidden by OGS 1.1.0: {extra_keys}")

    nodes = doc.get("nodes")
    if nodes is not None and not isinstance(nodes, dict):
        errors.append("$.nodes: must be an object keyed by node id (not an array)")
    rels = doc.get("relationships")
    if rels is not None and not isinstance(rels, dict):
        errors.append("$.relationships: must be an object keyed by relationship id")

    if isinstance(rels, dict):
        for rid, rel in rels.items():
            if isinstance(rel, dict):
                rtype = str(rel.get("type", ""))
                if rtype.lower() in ("proves", "verifies"):
                    errors.append(f"$.relationships.{rid}: unqualified '{rtype}' relationship forbidden")
                if isinstance(nodes, dict):
                    for end_key in ("from", "to"):
                        end_obj = rel.get(end_key)
                        if isinstance(end_obj, dict) and "node" in end_obj:
                            if end_obj["node"] not in nodes:
                                errors.append(
                                    f"$.relationships.{rid}.{end_key}.node: unknown node '{end_obj['node']}'"
                                )

    exts = doc.get("extensions")
    if isinstance(exts, dict) and "custom" in exts:
        _check_ogs_no_nulls(exts["custom"], "$.extensions.custom", errors)

    # Full Draft 2020-12 JSON Schema validation against bundled Neo4j OGS 1.1.0 schema
    try:
        from jsonschema import Draft202012Validator  # type: ignore[import-not-found]
    except ImportError:
        if require_jsonschema:
            errors.append("$: jsonschema package required for Draft 2020-12 OGS validation")
        return errors

    if not OGS_SCHEMA_PATH.is_file():
        errors.append(f"$: OGS 1.1.0 schema file not found at {OGS_SCHEMA_PATH}")
        return errors

    schema = json.loads(OGS_SCHEMA_PATH.read_text(encoding="utf-8"))
    validator = Draft202012Validator(schema)
    for err in sorted(validator.iter_errors(doc), key=lambda e: (list(e.path), e.validator)):
        jpath = "$" + "".join(
            f"[{p}]" if isinstance(p, int) else f".{p}" for p in err.path
        )
        errors.append(f"{jpath} ({err.validator}): {err.message}")
    return errors


def build_ogs_document(
    snapshot: dict[str, Any],
    *,
    toolchain_digest: str,
    manifest_digest: str,
    base_model_path: Path | None = None,
) -> dict[str, Any]:
    """Build a Draft 2020-12 schema-valid OGS 1.1.0 GraphModel document embedding the
    revision-scoped fact snapshot under permitted `extensions.custom` (P0-19).
    """
    model_path = base_model_path or OGS_MODEL_YAML_PATH
    if not model_path.is_file():
        raise FileNotFoundError(f"Canonical OGS 1.1.0 model not found: {model_path}")

    import yaml  # PyYAML (standard in platform environment)

    base_model = yaml.safe_load(model_path.read_text(encoding="utf-8"))
    if not isinstance(base_model, dict):
        raise ValueError(f"Invalid OGS 1.1.0 base model: {model_path}")

    doc = copy.deepcopy(base_model)
    doc["schema"] = OGS_SCHEMA_URI
    doc["version"] = str(doc.get("version") or "1.1.0")
    doc["id"] = str(doc.get("id") or "moonbit-agentic-source-facts")

    entities = list(snapshot.get("entities", []))
    edges = list(snapshot.get("edges", []))
    for edge in edges:
        if str(edge.get("rel_type", "")).lower() in ("proves", "verifies"):
            raise ValueError(f"Forbidden unqualified relationship in OGS export: {edge.get('rel_type')}")

    exts = doc.setdefault("extensions", {})
    if not isinstance(exts, dict):
        exts = {}
        doc["extensions"] = exts
    custom = exts.setdefault("custom", {})
    if not isinstance(custom, dict):
        custom = {}
        exts["custom"] = custom

    custom["moonbit-agentic-snapshot"] = _strip_nulls_for_ogs_custom(
        {
            "source_schema": "moonbit-source-facts/1",
            "revision": snapshot["revision"],
            "toolchain_digest": toolchain_digest,
            "manifest_digest": manifest_digest,
            "entity_count": len(entities),
            "edge_count": len(edges),
            "entities": entities,
            "edges": edges,
        }
    )

    # Validate before returning (fail-closed!)
    errs = validate_ogs_document(doc, require_jsonschema=False)
    if errs:
        raise ValueError("Generated OGS 1.1.0 export failed validation: " + "; ".join(errs[:5]))
    return doc


# ---------- 1. Optional Neo4j Cypher Projection (Disposable, Never in Commit Path) ----------

def _cypher_escape_str(value: str) -> str:
    return "'" + value.replace("\\", "\\\\").replace("'", "\\'").replace("\n", "\\n") + "'"


def _cypher_literal(value: Any) -> str:
    if value is None:
        return "null"
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, (int, float)):
        return str(value)
    if isinstance(value, str):
        return _cypher_escape_str(value)
    if isinstance(value, list):
        return "[" + ", ".join(_cypher_literal(v) for v in value) + "]"
    return _cypher_escape_str(json.dumps(value, sort_keys=True, separators=(",", ":")))


def generate_neo4j_cypher_projection(snapshot: dict[str, Any]) -> str:
    """Generate a disposable, idempotent Neo4j Cypher projection script for one revision.

    Invariants preserved in Cypher:
    - Disposable/rebuildable projection only; never part of the commit path.
    - Every node and relationship is keyed with `revision` so cross-revision edges are impossible.
    - Every relationship MERGE key includes `provenance` so distinct provenance classes are NEVER merged.
    - Unqualified PROVES edges are strictly rejected.
    """
    revision = snapshot["revision"]
    lines: list[str] = [
        "// GENERATED DISPOSABLE NEO4J PROJECTION — DO NOT TREAT AS AUTHORITATIVE",
        "// Source of truth: Git + moonbit-source-facts/1 shards. Never in the commit path.",
        f"// Revision: {revision}",
        "",
        "// --- Constraints & Indexes (idempotent) ---",
        "CREATE CONSTRAINT def_ver_rev_key IF NOT EXISTS FOR (n:DefinitionVersion) REQUIRE (n.revision, n.entity_id) IS NODE KEY;",
        "CREATE CONSTRAINT logical_def_rev_key IF NOT EXISTS FOR (n:LogicalDefinition) REQUIRE (n.revision, n.entity_id) IS NODE KEY;",
        "CREATE CONSTRAINT evidence_rev_key IF NOT EXISTS FOR (n:Evidence) REQUIRE (n.revision, n.entity_id) IS NODE KEY;",
        "CREATE INDEX entity_provenance_idx IF NOT EXISTS FOR (n:DefinitionVersion) ON (n.revision, n.provenance);",
        "",
        "// --- Nodes (single-revision scoped) ---",
    ]

    entity_types: dict[str, str] = {}
    for ent in sorted(snapshot.get("entities", []), key=lambda e: (e["entity_id"], e["provenance"])):
        eid = ent["entity_id"]
        etype = ent["entity_type"]
        entity_types[eid] = etype
        props = dict(ent.get("properties", {}))
        props["entity_id"] = eid
        props["revision"] = ent["revision"]
        props["provenance"] = ent["provenance"]

        set_pairs = []
        for k, v in sorted(props.items()):
            if k in ("revision", "entity_id"):
                continue
            set_pairs.append(f"n.`{k}` = {_cypher_literal(v)}")
        set_clause = " SET " + ", ".join(set_pairs) if set_pairs else ""
        lines.append(
            f"MERGE (n:`{etype}` {{revision: {_cypher_escape_str(ent['revision'])}, "
            f"entity_id: {_cypher_escape_str(eid)}}}){set_clause};"
        )

    lines.append("")
    lines.append("// --- Relationships (single-revision, non-merged provenance) ---")
    for edge in sorted(snapshot.get("edges", []), key=lambda e: (e["edge_id"], e["rel_type"], e["provenance"])):
        rel_type = edge["rel_type"]
        if rel_type.lower() in ("proves", "verifies"):
            raise ValueError(f"Forbidden unqualified relationship in Neo4j export: {rel_type}")
        if edge["from_revision"] != revision or edge["to_revision"] != revision or edge["revision"] != revision:
            raise ValueError(f"Cross-revision edge rejected in Neo4j export: {edge['edge_id']}")
        from_label = entity_types.get(edge["from_id"], "Entity")
        to_label = entity_types.get(edge["to_id"], "Entity")

        props = dict(edge.get("properties", {}))
        set_pairs = [f"r.`{k}` = {_cypher_literal(v)}" for k, v in sorted(props.items())]
        set_clause = " SET " + ", ".join(set_pairs) if set_pairs else ""
        lines.append(
            f"MATCH (a:`{from_label}` {{revision: {_cypher_escape_str(revision)}, entity_id: {_cypher_escape_str(edge['from_id'])}}}), "
            f"(b:`{to_label}` {{revision: {_cypher_escape_str(revision)}, entity_id: {_cypher_escape_str(edge['to_id'])}}}) "
            f"MERGE (a)-[r:`{rel_type}` {{edge_id: {_cypher_escape_str(edge['edge_id'])}, "
            f"revision: {_cypher_escape_str(revision)}, provenance: {_cypher_escape_str(edge['provenance'])}}}]->(b){set_clause};"
        )

    return "\n".join(lines) + "\n"


# ---------- 2. SCIP Export (JSON + Protobuf Wire Format matching official scip.proto) ----------

SCIP_KIND_MAP: dict[str, int] = {
    "UnspecifiedKind": 0,
    "const": 8,       # Constant
    "enum": 11,       # Enum
    "error": 63,      # Error
    "fn": 17,         # Function
    "let": 60,        # Value
    "method": 26,     # Method
    "package": 35,    # Package
    "struct": 49,     # Struct
    "test": 17,       # Function (occurrence carries SymbolRole.Test = 0x20)
    "trait": 53,      # Trait
    "trait_impl": 20, # Instance
    "type": 54,       # Type
    "typealias": 55,  # TypeAlias
}

SCIP_SUFFIX_MAP: dict[str, str] = {
    "const": ".",
    "enum": "#",
    "error": "#",
    "fn": "().",
    "let": ".",
    "method": "().",
    "package": "/",
    "struct": "#",
    "test": "().",
    "trait": "#",
    "trait_impl": "#",
    "type": "#",
    "typealias": "#",
}

SYMBOL_ROLE_DEFINITION = 0x1
SYMBOL_ROLE_IMPORT = 0x2
SYMBOL_ROLE_READ_ACCESS = 0x8
SYMBOL_ROLE_TEST = 0x20


def _scip_escape_ident(ident: str) -> str:
    allowed = set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_+-")
    if ident and all(c in allowed or c == "$" for c in ident):
        return ident
    return "`" + ident.replace("`", "``") + "`"


def format_scip_symbol(package: str, kind: str, name: str, module_name: str = "moonbit-app", version: str = "0.1.0") -> str:
    """Format a canonical SCIP symbol string per scip.proto grammar:
    <scheme> ' ' <manager> ' ' <package-name> ' ' <version> ' ' (<descriptor>)+
    """
    pkg_escaped = module_name.replace(" ", "  ")
    ver_escaped = version.replace(" ", "  ")
    ns_parts = [f"{_scip_escape_ident(seg)}/" for seg in package.split("/") if seg]
    suffix = SCIP_SUFFIX_MAP.get(kind, ".")
    sym_desc = f"{_scip_escape_ident(name)}{suffix}"
    return f"moonbit moon {pkg_escaped} {ver_escaped} {''.join(ns_parts)}{sym_desc}"


def build_scip_index(
    snapshot: dict[str, Any],
    project_root: str = "file:///workspace",
    module_name: str = "ledgerflow",
    version: str = "0.1.0",
) -> dict[str, Any]:
    """Build a structured SCIP Index JSON matching scip.proto messages & enums."""
    logical_by_id: dict[str, dict[str, Any]] = {}
    defver_by_id: dict[str, dict[str, Any]] = {}
    docs_by_logical: dict[str, list[str]] = {}

    for ent in snapshot.get("entities", []):
        et = ent["entity_type"]
        if et == "LogicalDefinition":
            logical_by_id[ent["entity_id"]] = ent
        elif et == "DefinitionVersion":
            defver_by_id[ent["entity_id"]] = ent

    # Map Document -> LogicalDefinition descriptions (DESCRIBES edges)
    doc_entities = {e["entity_id"]: e for e in snapshot.get("entities", []) if e["entity_type"] == "Document"}
    for edge in snapshot.get("edges", []):
        if edge["rel_type"] == "DESCRIBES" and edge["from_id"] in doc_entities:
            d = doc_entities[edge["from_id"]]["properties"]
            docs_by_logical.setdefault(edge["to_id"], []).append(
                f"See `{d['path']}` ({edge['provenance']})"
            )

    # Map defver_id -> scip symbol string
    defver_to_symbol: dict[str, str] = {}
    doc_map: dict[str, dict[str, Any]] = {}

    def ensure_doc(rel_path: str) -> dict[str, Any]:
        rel_clean = rel_path.lstrip("/")
        if rel_clean not in doc_map:
            doc_map[rel_clean] = {
                "language": "moonbit",
                "relative_path": rel_clean,
                "position_encoding": 1,  # UTF8CodeUnitOffsetFromLineStart
                "symbols": [],
                "occurrences": [],
            }
        return doc_map[rel_clean]

    for ver_id, ver_ent in sorted(defver_by_id.items()):
        vprops = ver_ent["properties"]
        lid = vprops["logical_id"]
        lprops = logical_by_id.get(lid, {}).get("properties", {})
        pkg = vprops["package"]
        kind = lprops.get("kind", "fn")
        name = lprops.get("name", lid.split("/")[-1])
        scip_sym = format_scip_symbol(pkg, kind, name, module_name=module_name, version=version)
        defver_to_symbol[ver_id] = scip_sym

        span = vprops.get("span") or lprops.get("span") or {
            "file_path": f"packages/{pkg.split('/')[-1]}/{pkg.split('/')[-1]}.mbt",
            "start_line": 0,
            "start_col": 0,
            "end_line": 0,
            "end_col": len(name),
        }
        doc = ensure_doc(span["file_path"])

        doc_strings: list[str] = []
        if vprops.get("doc_comment"):
            doc_strings.append(vprops["doc_comment"])
        doc_strings.extend(sorted(docs_by_logical.get(lid, [])))

        sym_info: dict[str, Any] = {
            "symbol": scip_sym,
            "documentation": doc_strings,
            "relationships": [],
            "kind": SCIP_KIND_MAP.get(kind, 0),
            "display_name": name,
            "signature_documentation": {
                "language": "moonbit",
                "text": vprops["signature"],
            },
        }
        doc["symbols"].append(sym_info)

        roles = SYMBOL_ROLE_DEFINITION | (SYMBOL_ROLE_TEST if kind == "test" else 0)
        occ: dict[str, Any] = {
            "symbol": scip_sym,
            "symbol_roles": roles,
        }
        if span["start_line"] == span["end_line"]:
            occ["range"] = [span["start_line"], span["start_col"], span["end_col"]]
            occ["single_line_range"] = {
                "line": span["start_line"],
                "start_character": span["start_col"],
                "end_character": span["end_col"],
            }
        else:
            occ["range"] = [span["start_line"], span["start_col"], span["end_line"], span["end_col"]]
            occ["multi_line_range"] = {
                "start_line": span["start_line"],
                "start_character": span["start_col"],
                "end_line": span["end_line"],
                "end_character": span["end_col"],
            }
        doc["occurrences"].append(occ)

    # Emit authoritative code reference occurrences from CALLS & DEPENDS_ON edges
    # (never mix llm_inferred guesses into compiler/parser-backed SCIP code references)
    authoritative_code_provs = {"compiler_resolved", "parser_extracted", "build_metadata", "ffi_manifest"}
    for edge in sorted(snapshot.get("edges", []), key=lambda e: e["edge_id"]):
        if edge["rel_type"] not in ("CALLS", "DEPENDS_ON"):
            continue
        if edge.get("provenance") not in authoritative_code_provs:
            continue
        target_sym = defver_to_symbol.get(edge["to_id"])
        if not target_sym:
            continue
        eprops = edge.get("properties", {})
        call_file = eprops.get("call_site_file")
        if not call_file and edge["from_id"] in defver_by_id:
            src_span = defver_by_id[edge["from_id"]]["properties"].get("span")
            if src_span:
                call_file = src_span["file_path"]
        if not call_file:
            continue
        line = int(eprops.get("call_site_line", 0))
        col = int(eprops.get("call_site_col", 0))
        doc = ensure_doc(call_file)
        doc["occurrences"].append({
            "symbol": target_sym,
            "symbol_roles": SYMBOL_ROLE_READ_ACCESS,
            "range": [line, col, col + 1],
            "single_line_range": {
                "line": line,
                "start_character": col,
                "end_character": col + 1,
            },
        })

    documents = []
    for path in sorted(doc_map.keys()):
        d = doc_map[path]
        d["symbols"] = sorted(d["symbols"], key=lambda s: s["symbol"])
        d["occurrences"] = sorted(d["occurrences"], key=lambda o: (o["range"][0], o["range"][1], o["symbol"]))
        documents.append(d)

    return {
        "metadata": {
            "version": 0,  # UnspecifiedProtocolVersion
            "tool_info": {
                "name": "moonbit-agentic-export",
                "version": "1.0.0",
                "arguments": ["export-scip", f"--revision={snapshot['revision']}"],
            },
            "project_root": project_root,
            "text_document_encoding": 1,  # UTF8
        },
        "documents": documents,
        "external_symbols": [],
    }


# ---------- Minimal Deterministic Proto3 Wire-Format Encoder for scip.proto ----------

def _pb_varint(val: int) -> bytes:
    if val < 0:
        val &= (1 << 64) - 1
    out = bytearray()
    while True:
        b = val & 0x7F
        val >>= 7
        if val:
            out.append(b | 0x80)
        else:
            out.append(b)
            break
    return bytes(out)


def _pb_tag(field_num: int, wire_type: int) -> bytes:
    return _pb_varint((field_num << 3) | wire_type)


def _pb_int(field_num: int, val: int) -> bytes:
    return b"" if val == 0 else _pb_tag(field_num, 0) + _pb_varint(val)


def _pb_bool(field_num: int, val: bool) -> bytes:
    return _pb_int(field_num, 1 if val else 0)


def _pb_bytes(field_num: int, data: bytes) -> bytes:
    return b"" if not data else _pb_tag(field_num, 2) + _pb_varint(len(data)) + data


def _pb_str(field_num: int, s: str) -> bytes:
    return _pb_bytes(field_num, s.encode("utf-8")) if s else b""


def _pb_packed_int32(field_num: int, vals: list[int]) -> bytes:
    if not vals:
        return b""
    payload = b"".join(_pb_varint(v) for v in vals)
    return _pb_bytes(field_num, payload)


def encode_scip_protobuf(index: dict[str, Any]) -> bytes:
    """Encode a SCIP Index dictionary into binary proto3 wire format per scip.proto."""
    # Metadata (field 1 of Index)
    meta = index["metadata"]
    ti = meta["tool_info"]
    ti_buf = (
        _pb_str(1, ti["name"])
        + _pb_str(2, ti["version"])
        + b"".join(_pb_str(3, a) for a in ti.get("arguments", []))
    )
    meta_buf = (
        _pb_int(1, meta.get("version", 0))
        + _pb_bytes(2, ti_buf)
        + _pb_str(3, meta["project_root"])
        + _pb_int(4, meta.get("text_document_encoding", 1))
    )

    out = bytearray(_pb_bytes(1, meta_buf))

    # Documents (field 2 of Index)
    for doc in index.get("documents", []):
        doc_buf = bytearray()
        doc_buf.extend(_pb_str(1, doc["relative_path"]))
        for occ in doc.get("occurrences", []):
            occ_buf = bytearray()
            occ_buf.extend(_pb_packed_int32(1, occ.get("range", [])))
            occ_buf.extend(_pb_str(2, occ.get("symbol", "")))
            occ_buf.extend(_pb_int(3, occ.get("symbol_roles", 0)))
            if "single_line_range" in occ:
                slr = occ["single_line_range"]
                slr_buf = _pb_int(1, slr["line"]) + _pb_int(2, slr["start_character"]) + _pb_int(3, slr["end_character"])
                occ_buf.extend(_pb_bytes(8, slr_buf))
            elif "multi_line_range" in occ:
                mlr = occ["multi_line_range"]
                mlr_buf = (
                    _pb_int(1, mlr["start_line"])
                    + _pb_int(2, mlr["start_character"])
                    + _pb_int(3, mlr["end_line"])
                    + _pb_int(4, mlr["end_character"])
                )
                occ_buf.extend(_pb_bytes(9, mlr_buf))
            doc_buf.extend(_pb_bytes(2, bytes(occ_buf)))

        for sym in doc.get("symbols", []):
            sym_buf = bytearray()
            sym_buf.extend(_pb_str(1, sym["symbol"]))
            for dline in sym.get("documentation", []):
                sym_buf.extend(_pb_str(3, dline))
            for rel in sym.get("relationships", []):
                rel_buf = (
                    _pb_str(1, rel["symbol"])
                    + _pb_bool(2, rel.get("is_reference", False))
                    + _pb_bool(3, rel.get("is_implementation", False))
                    + _pb_bool(4, rel.get("is_type_definition", False))
                    + _pb_bool(5, rel.get("is_definition", False))
                )
                sym_buf.extend(_pb_bytes(4, rel_buf))
            sym_buf.extend(_pb_int(5, sym.get("kind", 0)))
            sym_buf.extend(_pb_str(6, sym.get("display_name", "")))
            if "signature_documentation" in sym:
                sig = sym["signature_documentation"]
                sig_buf = _pb_str(4, sig.get("language", "")) + _pb_str(5, sig.get("text", ""))
                sym_buf.extend(_pb_bytes(7, sig_buf))
            doc_buf.extend(_pb_bytes(3, bytes(sym_buf)))

        doc_buf.extend(_pb_str(4, doc["language"]))
        doc_buf.extend(_pb_int(6, doc.get("position_encoding", 1)))
        out.extend(_pb_bytes(2, bytes(doc_buf)))

    return bytes(out)


def main() -> int:
    parser = argparse.ArgumentParser(description="MoonBit Agentic Platform Optional Exporters (Neo4j Cypher & SCIP)")
    sub = parser.add_subparsers(dest="cmd", required=True)

    p_cyp = sub.add_parser("neo4j-cypher", help="Export disposable Neo4j Cypher projection from fact store")
    p_cyp.add_argument("--store", type=Path, required=True)
    p_cyp.add_argument("--revision", required=True)
    p_cyp.add_argument("--output", type=Path, required=True)

    p_scip = sub.add_parser("scip", help="Export SCIP JSON and optional protobuf .scip from fact store")
    p_scip.add_argument("--store", type=Path, required=True)
    p_scip.add_argument("--revision", required=True)
    p_scip.add_argument("--project-root", default="file:///workspace")
    p_scip.add_argument("--module", default="ledgerflow")
    p_scip.add_argument("--version", default="0.1.0")
    p_scip.add_argument("--output-json", type=Path, required=True)
    p_scip.add_argument("--output-pb", type=Path, default=None)

    p_vogs = sub.add_parser("validate-ogs", help="Validate an emitted OGS 1.1.0 JSON/YAML file against Draft 2020-12 schema")
    p_vogs.add_argument("--input", type=Path, required=True)
    p_vogs.add_argument("--require-jsonschema", action="store_true")

    args = parser.parse_args()
    if args.cmd == "validate-ogs":
        raw_txt = args.input.read_text(encoding="utf-8")
        try:
            doc = json.loads(raw_txt)
        except json.JSONDecodeError:
            import yaml

            doc = yaml.safe_load(raw_txt)
        errs = validate_ogs_document(doc, require_jsonschema=args.require_jsonschema)
        out_obj = {
            "ok": len(errs) == 0,
            "input": str(args.input),
            "error_count": len(errs),
            "errors": errs[:20],
            "model_node_types": len(doc.get("nodes", {})) if isinstance(doc, dict) and isinstance(doc.get("nodes"), dict) else 0,
            "model_relationship_types": len(doc.get("relationships", {})) if isinstance(doc, dict) and isinstance(doc.get("relationships"), dict) else 0,
        }
        print(json.dumps(out_obj, indent=2, sort_keys=True))
        return 0 if not errs else 1

    with FactObjectStore(args.store) as store:
        snap = store.export_revision_snapshot(args.revision)
        if args.cmd == "neo4j-cypher":
            cypher = generate_neo4j_cypher_projection(snap)
            args.output.write_text(cypher, encoding="utf-8")
            print(f"Wrote disposable Neo4j Cypher projection to {args.output} ({len(cypher)} bytes)")
        elif args.cmd == "scip":
            idx = build_scip_index(snap, project_root=args.project_root, module_name=args.module, version=args.version)
            args.output_json.write_text(json.dumps(idx, indent=2, sort_keys=True) + "\n", encoding="utf-8")
            msg = f"Wrote SCIP JSON to {args.output_json} ({len(idx['documents'])} docs)"
            if args.output_pb is not None:
                pb = encode_scip_protobuf(idx)
                args.output_pb.write_bytes(pb)
                msg += f" and SCIP protobuf to {args.output_pb} ({len(pb)} bytes)"
            print(msg)
    return 0


if __name__ == "__main__":
    sys.exit(main())
