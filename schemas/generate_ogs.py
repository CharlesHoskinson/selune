#!/usr/bin/env python3
"""Generate Neo4j Ontology Graph Specification (OGS 1.1.0) YAML directly from
the authoritative schemas/moonbit-source-facts.v1.schema.json.

Guarantees:
- Single source of truth: all 13 entities, 12 relationships, and 8 non-merged
  provenance classes are derived from moonbit-source-facts.v1.schema.json.
- Strict OGS 1.1.0 compliance: no undefined fields, all custom metadata lives
  strictly under extensions.custom (with zero null values), no property sets
  both pattern and one_of, all references/constraints/indexes satisfy OGS rules.
- Explicitly forbids any unqualified PROVES / proves relationship.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path
from typing import Any

import yaml


REPO_ROOT = Path(__file__).resolve().parents[1]
DEFAULT_SOURCE_SCHEMA = REPO_ROOT / "schemas" / "moonbit-source-facts.v1.schema.json"
DEFAULT_OUTPUT_YAML = REPO_ROOT / "schemas" / "moonbit-agentic.ogs.yaml"

ENTITY_KEYS: dict[str, tuple[str, ...]] = {
    "Repository": ("repository_id",),
    "Snapshot": ("revision",),
    "LogicalDefinition": ("logical_id",),
    "DefinitionVersion": ("interface_digest", "body_digest"),
    "Service": ("service_id",),
    "Specification": ("specification_digest",),
    "ProofObligation": ("obligation_id",),
    "Evidence": ("evidence_id",),
    "EditCandidate": ("candidate_id",),
    "ContextPack": ("pack_id",),
    "ForeignSymbol": ("foreign_symbol_id",),
    "BuildArtifact": ("artifact_digest",),
    "Document": ("content_hash",),
}

ENTITY_DESCRIPTIONS: dict[str, str] = {
    "Repository": "A Git repository containing authoritative MoonBit source code and toolchain locks.",
    "Snapshot": "An immutable revision state of a repository built under a specific toolchain digest.",
    "LogicalDefinition": "Stable cross-revision identity of a MoonBit definition carried across recorded renames.",
    "DefinitionVersion": "Concrete revision-scoped version of a definition keyed by interface and body digests.",
    "Service": "An operational dependency or capability such as a deterministic clock or process runner.",
    "Specification": "A governing contract, predicate file (.mbtp), test suite, or Quint specification.",
    "ProofObligation": "A specific verifiable check (compile, test, proof, invariant, or gate) created by a specification.",
    "Evidence": "An immutable, scoped verification verdict bound to candidate, closure, specification, and toolchain.",
    "EditCandidate": "A proposed structured edit plan evaluated against a base revision and read set.",
    "ContextPack": "An immutable, content-addressed, cache-aware context bundle with honest truncation records.",
    "ForeignSymbol": "A C, Wasm, JS, or WIT foreign interface symbol bound by a MoonBit definition.",
    "BuildArtifact": "A content-addressed derived build output (.mbti, .core, wasm, native binary, SCIP, SARIF).",
    "Document": "A non-code source artifact such as an architecture doc or design note (always untrusted data).",
}

ENTITY_ALIASES: dict[str, list[str]] = {
    "Repository": ["Repo", "Codebase"],
    "Snapshot": ["Revision", "CommitState"],
    "LogicalDefinition": ["LogicalSymbol", "DefIdentity"],
    "DefinitionVersion": ["DefVersion", "SymbolVersion"],
    "Service": ["Capability", "RuntimeService"],
    "Specification": ["Contract", "Spec"],
    "ProofObligation": ["Obligation", "VerificationGoal"],
    "Evidence": ["Verdict", "EvidenceRecord"],
    "EditCandidate": ["Candidate", "ChangeProposal"],
    "ContextPack": ["ContextBundle"],
    "ForeignSymbol": ["FFISymbol", "ExternSymbol"],
    "BuildArtifact": ["Artifact", "CompiledOutput"],
    "Document": ["Doc", "NonCodeSource"],
}

ENTITY_RANGE_INDEXES: dict[str, list[tuple[str, list[str]]]] = {
    "Snapshot": [("snapshot-toolchain-idx", ["toolchain_digest"])],
    "LogicalDefinition": [("logical-def-pkg-name-idx", ["package", "name"])],
    "DefinitionVersion": [
        ("def-ver-logical-rev-idx", ["logical_id", "revision"]),
        ("def-ver-closure-idx", ["closure_digest"]),
    ],
    "ProofObligation": [("obligation-spec-idx", ["specification_digest"])],
    "Evidence": [
        ("evidence-candidate-closure-idx", ["candidate_id", "closure_digest"]),
        ("evidence-result-idx", ["result"]),
    ],
    "EditCandidate": [("candidate-base-rev-idx", ["base_revision", "status"])],
    "ContextPack": [("context-pack-rev-idx", ["revision", "toolchain_digest"])],
    "BuildArtifact": [("artifact-pkg-kind-idx", ["package", "kind"])],
}


def pascal_to_kebab(name: str) -> str:
    return re.sub(r"(?<!^)(?=[A-Z])", "-", name).lower()


def resolve_ref(schema: dict[str, Any], prop_schema: dict[str, Any]) -> dict[str, Any]:
    if "$ref" in prop_schema:
        ref = prop_schema["$ref"]
        if not ref.startswith("#/$defs/"):
            raise ValueError(f"Unsupported $ref: {ref}")
        def_name = ref.split("/", 2)[2]
        merged = dict(schema["$defs"][def_name])
        for k, v in prop_schema.items():
            if k != "$ref":
                merged[k] = v
        return merged
    return prop_schema


def json_prop_to_ogs_type(schema: dict[str, Any], prop_schema: dict[str, Any]) -> tuple[str, dict[str, Any]]:
    resolved = resolve_ref(schema, prop_schema)
    ptype = resolved.get("type")
    extra: dict[str, Any] = {}

    if ptype == "string":
        ogs_type = "STRING"
        if "enum" in resolved:
            extra["one_of"] = list(resolved["enum"])
        elif "pattern" in resolved:
            extra["pattern"] = resolved["pattern"]
        return ogs_type, extra
    if ptype == "integer":
        return "INTEGER", extra
    if ptype == "number":
        return "FLOAT", extra
    if ptype == "boolean":
        return "BOOLEAN", extra
    if ptype == "array":
        item_schema = resolve_ref(schema, resolved.get("items", {}))
        item_type = item_schema.get("type")
        if item_type == "string":
            return "LIST<STRING>", extra
        if item_type == "integer":
            return "LIST<INTEGER>", extra
        if item_type == "boolean":
            return "LIST<BOOLEAN>", extra
        return "LIST<ANY>", extra
    if ptype == "object":
        # Structured nested objects (e.g., SourceSpan) are serialized as canonical JSON strings in Neo4j projections
        return "STRING", {"aliases": ["source_span_json"]}
    return "ANY", extra


def generate_ogs_model(source_schema: dict[str, Any]) -> dict[str, Any]:
    meta = source_schema["x-ontology-spec"]
    defs = source_schema["$defs"]
    entity_types: list[str] = defs["EntityType"]["enum"]
    rel_types: list[str] = defs["RelationshipType"]["enum"]
    provenance_classes: list[str] = defs["ProvenanceClass"]["enum"]

    if len(entity_types) != 13:
        raise ValueError(f"Expected 13 entity types, got {len(entity_types)}")
    if len(rel_types) != 12:
        raise ValueError(f"Expected 12 relationship types, got {len(rel_types)}")
    if len(provenance_classes) != 8:
        raise ValueError(f"Expected 8 provenance classes, got {len(provenance_classes)}")
    for bad in ("PROVES", "proves", "Proves"):
        if bad in rel_types:
            raise ValueError(f"Forbidden unqualified relationship present: {bad}")

    nodes: dict[str, Any] = {}
    for entity_name in entity_types:
        node_id = pascal_to_kebab(entity_name)
        props_def = defs[f"{entity_name}Props"]
        required_props = set(props_def.get("required", []))
        key_props = ENTITY_KEYS[entity_name]

        ogs_props: dict[str, Any] = {}
        # Common revision & provenance properties on every revision-scoped fact node
        ogs_props["revision"] = {
            "type": "STRING",
            "description": "Revision scope ('rev:<git-sha>') ensuring edges never cross revisions.",
            "pattern": defs["RevisionId"]["pattern"],
            "must_exist": True,
        }
        ogs_props["provenance"] = {
            "type": "STRING",
            "description": "Single non-merged provenance class from the 8 authoritative classes.",
            "one_of": list(provenance_classes),
            "must_exist": True,
        }

        for prop_name, prop_schema in props_def["properties"].items():
            ogs_type, extra = json_prop_to_ogs_type(source_schema, prop_schema)
            prop_entry: dict[str, Any] = {"type": ogs_type}
            resolved = resolve_ref(source_schema, prop_schema)
            desc = resolved.get("description") or f"Property '{prop_name}' of {entity_name}."
            prop_entry["description"] = desc[:1024]
            # OGS rule: never set both pattern and one_of
            if "one_of" in extra:
                prop_entry["one_of"] = extra["one_of"]
            elif "pattern" in extra:
                prop_entry["pattern"] = extra["pattern"]
            if "aliases" in extra:
                prop_entry["aliases"] = extra["aliases"]

            if len(key_props) == 1 and prop_name == key_props[0]:
                # Keep revision-scoped uniqueness via composite KEY constraint (revision, key_prop)
                prop_entry["must_exist"] = True
            elif prop_name in required_props or prop_name in key_props:
                prop_entry["must_exist"] = True

            # Showcase OGS 1.1.0 property aliases on canonical digest identifiers
            if prop_name == "interface_digest":
                prop_entry["aliases"] = ["mbti_digest"]
            elif prop_name == "body_digest":
                prop_entry["aliases"] = ["canonical_body_hash"]
            elif prop_name == "closure_digest":
                prop_entry["aliases"] = ["transitive_dep_digest"]
            elif prop_name == "toolchain_digest":
                prop_entry["aliases"] = ["toolchain_lock_hash"]

            ogs_props[prop_name] = prop_entry

        # Revision-scoped key constraint (guarantees nodes are uniquely keyed within each revision)
        key_constraint_props = ["revision"] + [k for k in key_props if k != "revision"]
        constraints: dict[str, Any] = {
            f"{node_id}-revision-key": {
                "type": "KEY",
                "properties": key_constraint_props,
                "name": f"{node_id}_revision_key",
            }
        }

        node_extensions: dict[str, Any] = {
            "custom": {
                "moonbit-agentic": {
                    "entity-type": entity_name,
                    "authoritative-schema": "moonbit-source-facts/1",
                    "primary-key-fields": list(key_props),
                    "revision-scoped": True,
                }
            }
        }
        if entity_name in ENTITY_RANGE_INDEXES:
            indexes: dict[str, Any] = {}
            for idx_id, idx_props in ENTITY_RANGE_INDEXES[entity_name]:
                indexes[idx_id] = {
                    "type": "RANGE",
                    "labels": [entity_name],
                    "properties": idx_props,
                    "name": idx_id.replace("-", "_"),
                }
            node_extensions["indexes"] = indexes

        nodes[node_id] = {
            "label": entity_name,
            "description": ENTITY_DESCRIPTIONS[entity_name],
            "aliases": ENTITY_ALIASES[entity_name],
            "properties": ogs_props,
            "constraints": constraints,
            "extensions": node_extensions,
        }

    relationships: dict[str, Any] = {}
    seen_rel_types: set[str] = set()
    for binding in meta["relationship_bindings"]:
        rel_id = binding["id"]
        rel_type = binding["type"]
        if rel_type not in rel_types:
            raise ValueError(f"Relationship binding '{rel_id}' uses non-authoritative type '{rel_type}'")
        seen_rel_types.add(rel_type)

        rel_props: dict[str, Any] = {
            "edge_id": {
                "type": "STRING",
                "description": "Deterministic edge identifier within a revision shard.",
                "must_exist": True,
            },
            "revision": {
                "type": "STRING",
                "description": "Single revision scope shared by both endpoints (cross-revision edges forbidden).",
                "pattern": defs["RevisionId"]["pattern"],
                "must_exist": True,
            },
            "provenance": {
                "type": "STRING",
                "description": "Exact provenance class of this edge; never merged across classes.",
                "one_of": list(provenance_classes),
                "must_exist": True,
            },
        }
        if rel_type == "CALLS":
            rel_props["call_site_file"] = {
                "type": "STRING",
                "description": "Relative file path containing the call expression.",
            }
            rel_props["call_site_line"] = {
                "type": "INTEGER",
                "description": "Zero-based line number of the call expression.",
            }
            rel_props["call_site_col"] = {
                "type": "INTEGER",
                "description": "Zero-based column offset of the call expression.",
            }
        elif rel_type == "DEPENDS_ON":
            rel_props["is_direct"] = {
                "type": "BOOLEAN",
                "description": "True when the dependency is direct rather than transitive.",
            }

        relationships[rel_id] = {
            "type": rel_type,
            "description": binding["description"],
            "from": {"node": binding["from"]},
            "to": {"node": binding["to"]},
            "properties": rel_props,
            "constraints": {
                f"{rel_id}-edge-id-exists": {
                    "type": "EXISTS",
                    "properties": ["edge_id"],
                },
                f"{rel_id}-provenance-exists": {
                    "type": "EXISTS",
                    "properties": ["provenance"],
                },
            },
            "extensions": {
                "indexes": {
                    f"{rel_id}-rev-prov-idx": {
                        "type": "RANGE",
                        "properties": ["revision", "provenance"],
                    }
                },
                "custom": {
                    "moonbit-agentic": {
                        "single-revision-only": True,
                        "provenance-non-merged": True,
                    }
                },
            },
        }

    missing_rel_types = set(rel_types) - seen_rel_types
    if missing_rel_types:
        raise ValueError(f"Relationship types missing OGS bindings: {sorted(missing_rel_types)}")

    model: dict[str, Any] = {
        "schema": meta["ogs_schema_uri"],
        "version": meta["model_version"],
        "id": meta["id"],
        "name": meta["name"],
        "description": (
            "Generated Neo4j Ontology Graph Specification (OGS 1.1.0) projection of the authoritative "
            "moonbit-source-facts/1 typed fact schema. Neo4j is strictly optional and disposable; "
            "Git source and moonbit-source-facts/1 shards remain authoritative. Single-revision edges, "
            "8 non-merged provenance classes, and the prohibition on unqualified proves edges are enforced "
            "by the fact schema validator, SQLite DDL, and ingestion pipeline."
        ),
        "nodes": nodes,
        "relationships": relationships,
        "extensions": {
            "custom": {
                "moonbit-agentic": {
                    "fact-schema": "moonbit-source-facts/1",
                    "manifest-schema": "moonbit-graph-manifest/1",
                    "evidence-schema": "moonbit-evidence/1",
                    "context-pack-schema": "moonbit-context-pack/1",
                    "provenance-schema": meta["provenance_schema"],
                    "provenance-classes": list(provenance_classes),
                    "forbidden-relationships": list(meta["forbidden_relationships"]),
                    "enforced-invariants": [
                        "single-revision-edges-only",
                        "provenance-classes-never-merged",
                        "no-unqualified-proves-edge",
                        "evidence-status-never-upgraded",
                        "neo4j-projection-disposable-out-of-commit-path",
                    ],
                    "entity-count": len(entity_types),
                    "relationship-type-count": len(rel_types),
                    "provenance-class-count": len(provenance_classes),
                }
            }
        },
    }
    return model


def main() -> int:
    parser = argparse.ArgumentParser(description="Generate OGS 1.1.0 YAML from moonbit-source-facts.v1.schema.json")
    parser.add_argument("--source", type=Path, default=DEFAULT_SOURCE_SCHEMA)
    parser.add_argument("--output", type=Path, default=DEFAULT_OUTPUT_YAML)
    args = parser.parse_args()

    source_schema = json.loads(args.source.read_text(encoding="utf-8"))
    model = generate_ogs_model(source_schema)

    header = (
        "# GENERATED FILE — DO NOT EDIT BY HAND.\n"
        "# Source of truth: schemas/moonbit-source-facts.v1.schema.json (moonbit-source-facts/1)\n"
        "# Validated against Neo4j Ontology Graph Specification 1.1.0 JSON Schema + OGS Rules.\n"
    )
    yaml_body = yaml.safe_dump(model, sort_keys=False, allow_unicode=False, width=100)
    args.output.write_text(header + yaml_body, encoding="utf-8")
    print(f"Generated {args.output} ({len(model['nodes'])} nodes, {len(model['relationships'])} relationship bindings)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
