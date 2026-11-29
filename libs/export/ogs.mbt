///|
/// Official Neo4j Ontology Graph Specification 1.1.0 JSON Schema URI.
pub let ogs_schema_1_1_0 : String = "https://neo4j.com/docs/ontology-graph-spec/1.1.0/schema.json"

///|
fn yaml_quote(s : String) -> String {
  let sb = StringBuilder()
  sb.write_char('"')
  for ch in s {
    match ch {
      '"' => sb.write_string("\\\"")
      '\\' => sb.write_string("\\\\")
      '\n' => sb.write_string("\\n")
      _ => sb.write_char(ch)
    }
  }
  sb.write_char('"')
  sb.to_string()
}

///|
fn yaml_inline_list(items : Array[String]) -> String {
  let sb = StringBuilder()
  sb.write_char('[')
  for i = 0; i < items.length(); i = i + 1 {
    if i > 0 {
      sb.write_string(", ")
    }
    sb.write_string(yaml_quote(items[i]))
  }
  sb.write_char(']')
  sb.to_string()
}

///|
fn entity_description(et : @facts.EntityType) -> String {
  match et {
    Repository =>
      "A Git repository containing authoritative MoonBit source code and toolchain locks."
    Snapshot =>
      "An immutable revision state of a repository built under a specific toolchain digest."
    LogicalDefinition =>
      "Stable cross-revision identity of a MoonBit definition carried across recorded renames."
    DefinitionVersion =>
      "Concrete revision-scoped version of a definition keyed by interface and body digests."
    Service =>
      "An operational dependency or capability such as a deterministic clock or process runner."
    Specification =>
      "A governing contract, predicate file (.mbtp), test suite, or Quint specification."
    ProofObligation =>
      "A specific verifiable check (compile, test, proof, invariant, or gate) created by a specification."
    Evidence =>
      "An immutable, scoped verification verdict bound to candidate, closure, specification, and toolchain."
    EditCandidate =>
      "A proposed structured edit plan evaluated against a base revision and read set."
    ContextPack =>
      "An immutable, content-addressed, cache-aware context bundle with honest truncation records."
    ForeignSymbol =>
      "A C, Wasm, JS, or WIT foreign interface symbol bound by a MoonBit definition."
    BuildArtifact =>
      "A content-addressed derived build output (.mbti, .core, wasm, native binary, SCIP, SARIF)."
    Document =>
      "A non-code source artifact such as an architecture doc or design note (always untrusted data)."
  }
}

///|
fn entity_key_prop(et : @facts.EntityType) -> Array[String] {
  match et {
    Repository => ["repository_id"]
    Snapshot => ["revision"]
    LogicalDefinition => ["logical_id"]
    DefinitionVersion => ["interface_digest", "body_digest"]
    Service => ["service_id"]
    Specification => ["specification_digest"]
    ProofObligation => ["obligation_id"]
    Evidence => ["evidence_id"]
    EditCandidate => ["candidate_id"]
    ContextPack => ["pack_id"]
    ForeignSymbol => ["foreign_symbol_id"]
    BuildArtifact => ["artifact_digest"]
    Document => ["content_hash"]
  }
}

///|
fn write_entity_specific_props(
  sb : StringBuilder,
  et : @facts.EntityType,
) -> Unit {
  match et {
    Repository => {
      sb.write_string(
        "      repository_id:\n        type: STRING\n        must_exist: true\n",
      )
      sb.write_string(
        "      name:\n        type: STRING\n        must_exist: true\n",
      )
      sb.write_string("      default_branch:\n        type: STRING\n")
    }
    Snapshot => {
      sb.write_string(
        "      repository_id:\n        type: STRING\n        must_exist: true\n",
      )
      sb.write_string(
        "      toolchain_digest:\n        type: STRING\n        aliases: [\"toolchain_lock_hash\"]\n        must_exist: true\n",
      )
      sb.write_string("      manifest_digest:\n        type: STRING\n")
      sb.write_string("      parent_revision:\n        type: STRING\n")
    }
    LogicalDefinition => {
      sb.write_string(
        "      logical_id:\n        type: STRING\n        must_exist: true\n",
      )
      sb.write_string(
        "      package:\n        type: STRING\n        must_exist: true\n",
      )
      sb.write_string(
        "      kind:\n        type: STRING\n        must_exist: true\n",
      )
      sb.write_string(
        "      name:\n        type: STRING\n        must_exist: true\n",
      )
      sb.write_string(
        "      visibility:\n        type: STRING\n        one_of: [\"pub\", \"pub_readonly\", \"pub_all\", \"pub_open\", \"priv\"]\n        must_exist: true\n",
      )
    }
    DefinitionVersion => {
      sb.write_string(
        "      logical_id:\n        type: STRING\n        must_exist: true\n",
      )
      sb.write_string(
        "      interface_digest:\n        type: STRING\n        aliases: [\"mbti_digest\"]\n        must_exist: true\n",
      )
      sb.write_string(
        "      body_digest:\n        type: STRING\n        aliases: [\"canonical_body_hash\"]\n        must_exist: true\n",
      )
      sb.write_string(
        "      closure_digest:\n        type: STRING\n        aliases: [\"transitive_dep_digest\"]\n        must_exist: true\n",
      )
      sb.write_string(
        "      package:\n        type: STRING\n        must_exist: true\n",
      )
      sb.write_string(
        "      signature:\n        type: STRING\n        must_exist: true\n",
      )
    }
    Service => {
      sb.write_string(
        "      service_id:\n        type: STRING\n        must_exist: true\n",
      )
      sb.write_string(
        "      name:\n        type: STRING\n        must_exist: true\n",
      )
      sb.write_string(
        "      deterministic:\n        type: BOOLEAN\n        must_exist: true\n",
      )
    }
    Specification => {
      sb.write_string(
        "      specification_digest:\n        type: STRING\n        must_exist: true\n",
      )
      sb.write_string(
        "      kind:\n        type: STRING\n        must_exist: true\n",
      )
      sb.write_string(
        "      protected:\n        type: BOOLEAN\n        must_exist: true\n",
      )
    }
    ProofObligation => {
      sb.write_string(
        "      obligation_id:\n        type: STRING\n        must_exist: true\n",
      )
      sb.write_string(
        "      kind:\n        type: STRING\n        must_exist: true\n",
      )
      sb.write_string(
        "      specification_digest:\n        type: STRING\n        must_exist: true\n",
      )
      sb.write_string(
        "      protected:\n        type: BOOLEAN\n        must_exist: true\n",
      )
    }
    Evidence => {
      sb.write_string(
        "      evidence_id:\n        type: STRING\n        must_exist: true\n",
      )
      sb.write_string(
        "      candidate_id:\n        type: STRING\n        must_exist: true\n",
      )
      sb.write_string(
        "      closure_digest:\n        type: STRING\n        must_exist: true\n",
      )
      sb.write_string(
        "      obligation_id:\n        type: STRING\n        must_exist: true\n",
      )
      sb.write_string(
        "      specification_digest:\n        type: STRING\n        must_exist: true\n",
      )
      sb.write_string(
        "      method:\n        type: STRING\n        must_exist: true\n",
      )
      sb.write_string(
        "      toolchain_digest:\n        type: STRING\n        must_exist: true\n",
      )
      let statuses : Array[String] = []
      for st in @facts.all_evidence_statuses() {
        statuses.push(st.to_wire())
      }
      sb.write_string("      result:\n        type: STRING\n        one_of: ")
      sb.write_string(yaml_inline_list(statuses))
      sb.write_string("\n        must_exist: true\n")
      sb.write_string(
        "      receipt_digest:\n        type: STRING\n        must_exist: true\n",
      )
    }
    EditCandidate => {
      sb.write_string(
        "      candidate_id:\n        type: STRING\n        must_exist: true\n",
      )
      sb.write_string(
        "      base_revision:\n        type: STRING\n        must_exist: true\n",
      )
      sb.write_string(
        "      toolchain_digest:\n        type: STRING\n        must_exist: true\n",
      )
      sb.write_string(
        "      status:\n        type: STRING\n        must_exist: true\n",
      )
    }
    ContextPack => {
      sb.write_string(
        "      pack_id:\n        type: STRING\n        must_exist: true\n",
      )
      sb.write_string(
        "      toolchain_digest:\n        type: STRING\n        must_exist: true\n",
      )
      sb.write_string(
        "      task_kind:\n        type: STRING\n        must_exist: true\n",
      )
    }
    ForeignSymbol => {
      sb.write_string(
        "      foreign_symbol_id:\n        type: STRING\n        must_exist: true\n",
      )
      sb.write_string(
        "      abi:\n        type: STRING\n        one_of: [\"c\", \"wasm\", \"js\", \"wit\"]\n        must_exist: true\n",
      )
      sb.write_string(
        "      extern_name:\n        type: STRING\n        must_exist: true\n",
      )
    }
    BuildArtifact => {
      sb.write_string(
        "      artifact_digest:\n        type: STRING\n        must_exist: true\n",
      )
      sb.write_string(
        "      kind:\n        type: STRING\n        must_exist: true\n",
      )
      sb.write_string(
        "      package:\n        type: STRING\n        must_exist: true\n",
      )
      sb.write_string(
        "      target:\n        type: STRING\n        must_exist: true\n",
      )
      sb.write_string(
        "      toolchain_digest:\n        type: STRING\n        must_exist: true\n",
      )
    }
    Document => {
      sb.write_string(
        "      content_hash:\n        type: STRING\n        must_exist: true\n",
      )
      sb.write_string(
        "      path:\n        type: STRING\n        must_exist: true\n",
      )
      sb.write_string(
        "      media_type:\n        type: STRING\n        must_exist: true\n",
      )
      sb.write_string(
        "      untrusted:\n        type: BOOLEAN\n        must_exist: true\n",
      )
    }
  }
}

///|
/// Generate an OGS 1.1.0 YAML document directly from the authoritative MoonBit ontology types.
/// All custom metadata is placed strictly under `extensions.custom` with zero null values.
pub fn generate_ogs_1_1_0_yaml() -> String {
  let provs : Array[String] = []
  for p in @facts.all_provenance_classes() {
    provs.push(p.to_wire())
  }
  let prov_list = yaml_inline_list(provs)

  let sb = StringBuilder()
  sb.write_string(
    "# GENERATED BY hoskinson/agentic_export — DO NOT EDIT BY HAND.\n",
  )
  sb.write_string("schema: ")
  sb.write_string(yaml_quote(ogs_schema_1_1_0))
  sb.write_string("\nversion: \"1.0.0\"\n")
  sb.write_string("id: moonbit-agentic-source-facts\n")
  sb.write_string("name: MoonBit Agentic Source Facts Ontology\n")
  sb.write_string("description: ")
  sb.write_string(
    yaml_quote(
      "Generated Neo4j OGS 1.1.0 projection of moonbit-source-facts/1. Optional and disposable; Git and fact shards remain authoritative.",
    ),
  )
  sb.write_string("\nnodes:\n")

  for et in @facts.all_entity_types() {
    let nid = et.to_ogs_id()
    let label = et.to_label()
    sb.write_string("  ")
    sb.write_string(nid)
    sb.write_string(":\n    label: ")
    sb.write_string(label)
    sb.write_string("\n    description: ")
    sb.write_string(yaml_quote(entity_description(et)))
    sb.write_string("\n    properties:\n")
    sb.write_string(
      "      revision:\n        type: STRING\n        pattern: \"^rev:[0-9a-f]{7,64}$\"\n        must_exist: true\n",
    )
    sb.write_string("      provenance:\n        type: STRING\n        one_of: ")
    sb.write_string(prov_list)
    sb.write_string("\n        must_exist: true\n")
    write_entity_specific_props(sb, et)

    let kprops : Array[String] = ["revision"]
    for k in entity_key_prop(et) {
      if k != "revision" {
        kprops.push(k)
      }
    }
    sb.write_string("    constraints:\n      ")
    sb.write_string(nid)
    sb.write_string("-revision-key:\n        type: KEY\n        properties: ")
    sb.write_string(yaml_inline_list(kprops))
    sb.write_string(
      "\n    extensions:\n      custom:\n        moonbit-agentic:\n          entity-type: ",
    )
    sb.write_string(yaml_quote(label))
    sb.write_string("\n          authoritative-schema: ")
    sb.write_string(yaml_quote(@facts.fact_schema_v1))
    sb.write_string("\n          revision-scoped: true\n")
  }

  let bindings : Array[
    (String, @facts.RelationshipType, String, String, String),
  ] = [
    (
      "repo-contains-snapshot",
      @facts.RelationshipType::CONTAINS,
      "repository",
      "snapshot",
      "Repository contains a revision snapshot.",
    ),
    (
      "snapshot-contains-def-version",
      @facts.RelationshipType::CONTAINS,
      "snapshot",
      "definition-version",
      "Snapshot contains a concrete definition version.",
    ),
    (
      "version-of",
      @facts.RelationshipType::VERSION_OF,
      "definition-version",
      "logical-definition",
      "Links a definition version to its cross-revision logical identity.",
    ),
    (
      "depends-on",
      @facts.RelationshipType::DEPENDS_ON,
      "definition-version",
      "definition-version",
      "Semantic dependency edge within a single revision.",
    ),
    (
      "calls",
      @facts.RelationshipType::CALLS,
      "definition-version",
      "definition-version",
      "Call graph edge within a single revision.",
    ),
    (
      "requires-service",
      @facts.RelationshipType::REQUIRES_SERVICE,
      "definition-version",
      "service",
      "Operational capability required by a definition version.",
    ),
    (
      "specified-by",
      @facts.RelationshipType::SPECIFIED_BY,
      "definition-version",
      "specification",
      "Links a definition version to its governing specification.",
    ),
    (
      "creates-obligation",
      @facts.RelationshipType::CREATES_OBLIGATION,
      "specification",
      "proof-obligation",
      "Specification creates a verifiable check or proof obligation.",
    ),
    (
      "checked-by",
      @facts.RelationshipType::CHECKED_BY,
      "proof-obligation",
      "evidence",
      "Links an obligation to a scoped immutable evidence record (never an unqualified proves edge).",
    ),
    (
      "derived-from",
      @facts.RelationshipType::DERIVED_FROM,
      "build-artifact",
      "definition-version",
      "Build artifact derived from a definition version.",
    ),
    (
      "candidate-derived-from-snapshot",
      @facts.RelationshipType::DERIVED_FROM,
      "edit-candidate",
      "snapshot",
      "Edit candidate derived from its base snapshot.",
    ),
    (
      "context-for",
      @facts.RelationshipType::CONTEXT_FOR,
      "context-pack",
      "edit-candidate",
      "Immutable context pack assembled for an edit candidate.",
    ),
    (
      "binds-foreign-symbol",
      @facts.RelationshipType::BINDS_FOREIGN_SYMBOL,
      "definition-version",
      "foreign-symbol",
      "Foreign ABI symbol bound by a definition version.",
    ),
    (
      "describes",
      @facts.RelationshipType::DESCRIBES,
      "document",
      "logical-definition",
      "Non-code document describing a logical definition (non-authoritative).",
    ),
  ]

  sb.write_string("relationships:\n")
  for b in bindings {
    let (rid, rtype, from_node, to_node, desc) = b
    sb.write_string("  ")
    sb.write_string(rid)
    sb.write_string(":\n    type: ")
    sb.write_string(rtype.to_wire())
    sb.write_string("\n    description: ")
    sb.write_string(yaml_quote(desc))
    sb.write_string("\n    from:\n      node: ")
    sb.write_string(from_node)
    sb.write_string("\n    to:\n      node: ")
    sb.write_string(to_node)
    sb.write_string("\n    properties:\n")
    sb.write_string(
      "      edge_id:\n        type: STRING\n        must_exist: true\n",
    )
    sb.write_string(
      "      revision:\n        type: STRING\n        pattern: \"^rev:[0-9a-f]{7,64}$\"\n        must_exist: true\n",
    )
    sb.write_string("      provenance:\n        type: STRING\n        one_of: ")
    sb.write_string(prov_list)
    sb.write_string("\n        must_exist: true\n")
    sb.write_string("    constraints:\n      ")
    sb.write_string(rid)
    sb.write_string(
      "-edge-id-exists:\n        type: EXISTS\n        properties: [\"edge_id\"]\n      ",
    )
    sb.write_string(rid)
    sb.write_string(
      "-provenance-exists:\n        type: EXISTS\n        properties: [\"provenance\"]\n",
    )
    sb.write_string("    extensions:\n      indexes:\n        ")
    sb.write_string(rid)
    sb.write_string(
      "-rev-prov-idx:\n          type: RANGE\n          properties: [\"revision\", \"provenance\"]\n",
    )
    sb.write_string(
      "      custom:\n        moonbit-agentic:\n          single-revision-only: true\n          provenance-non-merged: true\n",
    )
  }

  sb.write_string("extensions:\n  custom:\n    moonbit-agentic:\n")
  sb.write_string("      fact-schema: ")
  sb.write_string(yaml_quote(@facts.fact_schema_v1))
  sb.write_string("\n      manifest-schema: ")
  sb.write_string(yaml_quote(@facts.manifest_schema_v1))
  sb.write_string("\n      evidence-schema: ")
  sb.write_string(yaml_quote(@facts.evidence_schema_v1))
  sb.write_string("\n      context-pack-schema: ")
  sb.write_string(yaml_quote(@facts.context_pack_schema_v1))
  sb.write_string("\n      provenance-schema: ")
  sb.write_string(yaml_quote(@facts.provenance_schema_v1))
  sb.write_string("\n      provenance-classes: ")
  sb.write_string(prov_list)
  sb.write_string("\n      forbidden-relationships: [\"PROVES\", \"proves\"]\n")
  sb.write_string("      entity-count: 13\n")
  sb.write_string("      relationship-type-count: 12\n")
  sb.write_string("      provenance-class-count: 8\n")
  sb.to_string()
}
