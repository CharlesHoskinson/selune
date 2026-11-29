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

///|
/// Strip null values recursively so OGS 1.1.0 `extensions.custom` strictly satisfies extensions.adoc.
pub fn strip_nulls_for_ogs_custom(v : Json) -> Json {
  match v {
    Object(m) => {
      let out : Map[String, Json] = Map([])
      for k, val in m {
        if val != Json::null() {
          out.set(k, strip_nulls_for_ogs_custom(val))
        }
      }
      Json::object(out)
    }
    Array(items) => {
      let out : Array[Json] = []
      for item in items {
        if item != Json::null() {
          out.push(strip_nulls_for_ogs_custom(item))
        }
      }
      Json::array(out)
    }
    _ => v
  }
}

///|
fn check_ogs_no_nulls(v : Json, path : String, errors : Array[String]) -> Unit {
  match v {
    Null => errors.push("\{path}: null value forbidden inside OGS custom data")
    Object(m) =>
      for k, val in m {
        check_ogs_no_nulls(val, "\{path}.\{k}", errors)
      }
    Array(items) =>
      for i = 0; i < items.length(); i = i + 1 {
        check_ogs_no_nulls(items[i], "\{path}[\{i}]", errors)
      }
    _ => ()
  }
}

///|
fn str_in_arr(needle : String, arr : Array[String]) -> Bool {
  for x in arr {
    if x == needle {
      return true
    }
  }
  false
}

///|
fn ogs_char_count(s : String) -> Int {
  let mut n = 0
  for _ch in s {
    n = n + 1
  }
  n
}

///|
fn is_valid_ogs_property_type(t : String) -> Bool {
  let valid_types = [
    "ANY", "LIST<ANY>", "BOOLEAN", "LIST<BOOLEAN>", "DATE", "LIST<DATE>",
    "DURATION", "LIST<DURATION>", "FLOAT32", "LIST<FLOAT32>", "FLOAT",
    "LIST<FLOAT>", "INTEGER8", "LIST<INTEGER8>", "INTEGER16",
    "LIST<INTEGER16>", "INTEGER32", "LIST<INTEGER32>", "INTEGER",
    "LIST<INTEGER>", "LOCAL DATETIME", "LIST<LOCAL DATETIME>", "LOCAL TIME",
    "LIST<LOCAL TIME>", "POINT", "LIST<POINT>", "STRING", "LIST<STRING>",
    "VECTOR<FLOAT>", "VECTOR<FLOAT32>", "VECTOR<INTEGER>", "VECTOR<INTEGER32>",
    "VECTOR<INTEGER16>", "VECTOR<INTEGER8>", "ZONED DATETIME",
    "LIST<ZONED DATETIME>", "ZONED TIME", "LIST<ZONED TIME>", "UUID",
  ]
  str_in_arr(t, valid_types)
}

///|
fn is_valid_ogs_constraint_type(t : String) -> Bool {
  t == "EXISTS" || t == "KEY" || t == "PROPERTY_TYPE" || t == "UNIQUE"
}

///|
fn is_valid_ogs_index_type(t : String) -> Bool {
  t == "FULLTEXT" ||
  t == "POINT" ||
  t == "RANGE" ||
  t == "TEXT" ||
  t == "VECTOR" ||
  t == "LOOKUP"
}

///|
fn check_ogs_no_dup_strings(
  arr : Array[Json],
  path : String,
  errors : Array[String],
) -> Unit {
  let seen : Map[String, Bool] = Map([])
  for item in arr {
    match item {
      String(s) => {
        if seen.contains(s) {
          errors.push("\{path}: duplicate entry '\{s}'")
        }
        seen.set(s, true)
      }
      _ => errors.push("\{path}: expected string element")
    }
  }
}

///|
fn check_ogs_property(
  prop_map : Map[String, Json],
  base_path : String,
  errors : Array[String],
) -> Unit {
  match prop_map.get("type") {
    Some(String(pt)) =>
      if !is_valid_ogs_property_type(pt) {
        errors.push("\{base_path}.type: invalid OGS 1.1.0 Neo4jType '\{pt}'")
      }
    _ => errors.push("\{base_path}.type: required Neo4jType string missing")
  }
  match prop_map.get("description") {
    Some(String(d)) =>
      if ogs_char_count(d) > 1024 {
        errors.push("\{base_path}.description exceeds 1024 chars")
      }
    Some(_) => errors.push("\{base_path}.description: must be a string")
    None => ()
  }
  match prop_map.get("name") {
    Some(String(n)) =>
      if ogs_char_count(n) > 256 {
        errors.push("\{base_path}.name exceeds 256 chars")
      }
    Some(_) => errors.push("\{base_path}.name: must be a string")
    None => ()
  }
  match prop_map.get("must_exist") {
    Some(True) | Some(False) | None => ()
    Some(_) => errors.push("\{base_path}.must_exist: must be a boolean")
  }
  match prop_map.get("aliases") {
    Some(Array(al)) => check_ogs_no_dup_strings(al, "\{base_path}.aliases", errors)
    Some(_) => errors.push("\{base_path}.aliases: must be an array of strings")
    None => ()
  }
  if prop_map.contains("pattern") && prop_map.contains("one_of") {
    errors.push("\{base_path}: cannot set both pattern and one_of")
  }
  match prop_map.get("one_of") {
    Some(Array(items)) => {
      if items.length() == 0 {
        errors.push("\{base_path}.one_of: must not be empty")
      }
      let seen : Map[String, Bool] = Map([])
      for item in items {
        let key = @facts.canonical_json_string(item)
        if seen.contains(key) {
          errors.push("\{base_path}.one_of: duplicate value \{key}")
        }
        seen.set(key, true)
      }
    }
    Some(_) => errors.push("\{base_path}.one_of: must be an array")
    None => ()
  }
  match prop_map.get("extensions") {
    Some(Object(ext)) =>
      match ext.get("custom") {
        Some(c) => check_ogs_no_nulls(c, "\{base_path}.extensions.custom", errors)
        None => ()
      }
    Some(_) => errors.push("\{base_path}.extensions: must be an object")
    None => ()
  }
}

///|
fn check_ogs_constraint(
  con_map : Map[String, Json],
  owner_props : Map[String, Json],
  seen_constraint_names : Map[String, Bool],
  base_path : String,
  errors : Array[String],
) -> Unit {
  match con_map.get("name") {
    Some(String(n)) => {
      if ogs_char_count(n) > 800 {
        errors.push("\{base_path}.name exceeds 800 chars")
      }
      if seen_constraint_names.contains(n) {
        errors.push("\{base_path}.name: duplicate constraint name '\{n}'")
      }
      seen_constraint_names.set(n, true)
    }
    Some(_) => errors.push("\{base_path}.name: must be a string")
    None => ()
  }
  let ctype = match con_map.get("type") {
    Some(String(t)) => {
      if !is_valid_ogs_constraint_type(t) {
        errors.push("\{base_path}.type: invalid constraint type '\{t}'")
      }
      t
    }
    _ => {
      errors.push("\{base_path}.type: required constraint type missing")
      ""
    }
  }
  let cprops = match con_map.get("properties") {
    Some(Array(arr)) => arr
    _ => {
      errors.push("\{base_path}.properties: required array of property names missing")
      []
    }
  }
  if cprops.length() == 0 {
    errors.push("\{base_path}.properties: must cover at least 1 property")
  }
  check_ogs_no_dup_strings(cprops, "\{base_path}.properties", errors)
  for p in cprops {
    match p {
      String(ps) =>
        if !owner_props.contains(ps) {
          errors.push("\{base_path}: unknown property '\{ps}'")
        }
      _ => ()
    }
  }
  if (ctype == "EXISTS" || ctype == "PROPERTY_TYPE") && cprops.length() != 1 {
    errors.push("\{base_path}: \{ctype} must cover exactly 1 property")
  }
  match con_map.get("extensions") {
    Some(Object(ext)) =>
      match ext.get("custom") {
        Some(c) => check_ogs_no_nulls(c, "\{base_path}.extensions.custom", errors)
        None => ()
      }
    Some(_) => errors.push("\{base_path}.extensions: must be an object")
    None => ()
  }
}

///|
fn check_ogs_indexes(
  imap : Map[String, Json],
  owner_props : Map[String, Json],
  seen_index_names : Map[String, Bool],
  prefix : String,
  allow_labels : Bool,
  errors : Array[String],
) -> Unit {
  for idx_id, idx_json in imap {
    let ipath = "\{prefix}.extensions.indexes.\{idx_id}"
    match idx_json {
      Object(idx) => {
        let itype = match idx.get("type") {
          Some(String(t)) => {
            if !is_valid_ogs_index_type(t) {
              errors.push("\{ipath}.type: invalid index type '\{t}'")
            }
            Some(t)
          }
          _ => {
            errors.push("\{ipath}.type: required index type missing")
            None
          }
        }
        match idx.get("name") {
          Some(String(n)) => {
            if ogs_char_count(n) > 800 {
              errors.push("\{ipath}.name exceeds 800 chars")
            }
            if seen_index_names.contains(n) {
              errors.push("\{ipath}.name: duplicate index name '\{n}'")
            }
            seen_index_names.set(n, true)
          }
          Some(_) => errors.push("\{ipath}.name: must be a string")
          None => ()
        }
        if allow_labels {
          match idx.get("labels") {
            Some(Array(lbls)) => check_ogs_no_dup_strings(lbls, "\{ipath}.labels", errors)
            Some(_) => errors.push("\{ipath}.labels: must be an array")
            None => ()
          }
        }
        match idx.get("properties") {
          Some(Array(iprops)) => {
            check_ogs_no_dup_strings(iprops, "\{ipath}.properties", errors)
            for p in iprops {
              match p {
                String(ps) =>
                  if !owner_props.contains(ps) {
                    errors.push("\{ipath}: unknown property '\{ps}'")
                  }
                _ => ()
              }
            }
          }
          Some(_) => errors.push("\{ipath}.properties: must be an array")
          None => ()
        }
        match idx.get("options") {
          Some(Object(opts)) =>
            match (opts.get("type"), itype) {
              (Some(String(ot)), Some(it)) =>
                if ot != it {
                  errors.push("\{ipath}: options.type != index.type")
                }
              _ => errors.push("\{ipath}: options.type != index.type")
            }
          Some(_) => errors.push("\{ipath}.options: must be an object")
          None => ()
        }
        match idx.get("custom") {
          Some(c) => check_ogs_no_nulls(c, "\{ipath}.custom", errors)
          None => ()
        }
      }
      _ => errors.push("\{ipath}: index entry must be an object")
    }
  }
}

///|
/// Validate an OGS 1.1.0 JSON document against full upstream OGS 1.1.0 structural
/// and semantic rules (node kind declarations, relationship endpoints & cardinality,
/// Neo4j property types, key/exists/unique constraints, indexes, duplicate detection,
/// length limits, null-free custom extensions, and prohibition on unqualified PROVES).
pub fn validate_ogs_document_json(doc : Json) -> Array[String] {
  let errors : Array[String] = []
  let allowed_roots = [
    "schema", "version", "id", "name", "description", "nodes", "relationships", "extensions",
  ]
  let allowed_node_keys = [
    "label", "labels", "properties", "constraints", "extensions", "description",
    "aliases", "reference",
  ]
  let allowed_rel_keys = [
    "type", "from", "to", "properties", "constraints", "extensions",
    "description", "aliases", "reference",
  ]
  let seen_constraint_names : Map[String, Bool] = Map([])
  let seen_index_names : Map[String, Bool] = Map([])
  let seen_node_labels : Map[String, String] = Map([])

  match doc {
    Object(m) => {
      for req in ["schema", "version", "id"] {
        match m.get(req) {
          Some(String(s)) =>
            if s.length() == 0 {
              errors.push("$.\{req}: required non-empty string missing")
            }
          _ => errors.push("$.\{req}: required non-empty string missing")
        }
      }
      match m.get("name") {
        Some(String(n)) =>
          if ogs_char_count(n) > 256 {
            errors.push("$.name: exceeds 256 chars")
          }
        Some(_) => errors.push("$.name: must be a string")
        None => ()
      }
      match m.get("description") {
        Some(String(d)) =>
          if ogs_char_count(d) > 65536 {
            errors.push("$.description: exceeds 65,536 chars")
          }
        Some(_) => errors.push("$.description: must be a string")
        None => ()
      }
      for k, _ in m {
        if !str_in_arr(k, allowed_roots) {
          errors.push("$: additional root property forbidden by OGS 1.1.0: '\{k}'")
        }
      }
      let nodes_map : Map[String, Json]? = match m.get("nodes") {
        None => None
        Some(Object(nm)) => Some(nm)
        Some(_) => {
          errors.push("$.nodes: must be an object keyed by node id")
          None
        }
      }
      match nodes_map {
        Some(nm) =>
          for nid, nval in nm {
            let nprefix = "$.nodes.\{nid}"
            match nval {
              Object(node) => {
                for nk, _ in node {
                  if !str_in_arr(nk, allowed_node_keys) {
                    errors.push("\{nprefix}: additional node property forbidden: '\{nk}'")
                  }
                }
                let mut primary_label : String? = None
                match node.get("label") {
                  Some(String(l)) =>
                    if l.length() == 0 {
                      errors.push("\{nprefix}.label: must be non-empty")
                    } else {
                      primary_label = Some(l)
                    }
                  Some(_) => errors.push("\{nprefix}.label: must be a string")
                  None => ()
                }
                match node.get("labels") {
                  Some(Object(lmap)) => {
                    match lmap.get("identifier") {
                      Some(String(id_l)) =>
                        if id_l.length() == 0 {
                          errors.push("\{nprefix}.labels.identifier: must be non-empty")
                        } else if primary_label is None {
                          primary_label = Some(id_l)
                        }
                      Some(_) => errors.push("\{nprefix}.labels.identifier: must be a string")
                      None => ()
                    }
                    match lmap.get("implied") {
                      Some(Array(imp)) =>
                        check_ogs_no_dup_strings(imp, "\{nprefix}.labels.implied", errors)
                      Some(_) => errors.push("\{nprefix}.labels.implied: must be an array")
                      None => ()
                    }
                    match lmap.get("optional") {
                      Some(Array(opt)) =>
                        check_ogs_no_dup_strings(opt, "\{nprefix}.labels.optional", errors)
                      Some(_) => errors.push("\{nprefix}.labels.optional: must be an array")
                      None => ()
                    }
                    match lmap.get("extensions") {
                      Some(Object(lext)) =>
                        match lext.get("custom") {
                          Some(c) =>
                            check_ogs_no_nulls(c, "\{nprefix}.labels.extensions.custom", errors)
                          None => ()
                        }
                      Some(_) => errors.push("\{nprefix}.labels.extensions: must be an object")
                      None => ()
                    }
                  }
                  Some(_) => errors.push("\{nprefix}.labels: must be an object")
                  None => ()
                }
                match primary_label {
                  None =>
                    if !node.contains("labels") {
                      errors.push("\{nprefix}: node kind must declare 'label' or 'labels'")
                    }
                  Some(lbl) =>
                    match seen_node_labels.get(lbl) {
                      Some(other_id) =>
                        errors.push(
                          "\{nprefix}: duplicate node label '\{lbl}' (already declared by '\{other_id}')",
                        )
                      None => seen_node_labels.set(lbl, nid)
                    }
                }
                match node.get("description") {
                  Some(String(d)) =>
                    if ogs_char_count(d) > 1024 {
                      errors.push("\{nprefix}.description exceeds 1024 chars")
                    }
                  Some(_) => errors.push("\{nprefix}.description: must be a string")
                  None => ()
                }
                match node.get("aliases") {
                  Some(Array(al)) => check_ogs_no_dup_strings(al, "\{nprefix}.aliases", errors)
                  Some(_) => errors.push("\{nprefix}.aliases: must be an array")
                  None => ()
                }
                let nprops : Map[String, Json] = match node.get("properties") {
                  Some(Object(pm)) => {
                    for pid, pval in pm {
                      match pval {
                        Object(prop) =>
                          check_ogs_property(prop, "\{nprefix}.properties.\{pid}", errors)
                        _ => errors.push("\{nprefix}.properties.\{pid}: must be an object")
                      }
                    }
                    pm
                  }
                  Some(_) => {
                    errors.push("\{nprefix}.properties: must be an object")
                    Map([])
                  }
                  None => Map([])
                }
                match node.get("constraints") {
                  Some(Object(cmap)) =>
                    for cid, cval in cmap {
                      match cval {
                        Object(con_map) =>
                          check_ogs_constraint(
                            con_map,
                            nprops,
                            seen_constraint_names,
                            "\{nprefix}.constraints.\{cid}",
                            errors,
                          )
                        _ => errors.push("\{nprefix}.constraints.\{cid}: must be an object")
                      }
                    }
                  Some(_) => errors.push("\{nprefix}.constraints: must be an object")
                  None => ()
                }
                match node.get("extensions") {
                  Some(Object(nex)) => {
                    match nex.get("custom") {
                      Some(c) => check_ogs_no_nulls(c, "\{nprefix}.extensions.custom", errors)
                      None => ()
                    }
                    match nex.get("display") {
                      Some(Object(dmap)) =>
                        match dmap.get("custom") {
                          Some(c) =>
                            check_ogs_no_nulls(c, "\{nprefix}.extensions.display.custom", errors)
                          None => ()
                        }
                      Some(_) => errors.push("\{nprefix}.extensions.display: must be an object")
                      None => ()
                    }
                    match nex.get("indexes") {
                      Some(Object(imap)) =>
                        check_ogs_indexes(
                          imap,
                          nprops,
                          seen_index_names,
                          nprefix,
                          true,
                          errors,
                        )
                      Some(_) => errors.push("\{nprefix}.extensions.indexes: must be an object")
                      None => ()
                    }
                  }
                  Some(_) => errors.push("\{nprefix}.extensions: must be an object")
                  None => ()
                }
              }
              _ => errors.push("\{nprefix}: node entry must be an object")
            }
          }
        None => ()
      }

      match m.get("relationships") {
        None => ()
        Some(Object(rm)) =>
          for rid, rval in rm {
            let rprefix = "$.relationships.\{rid}"
            match rval {
              Object(rel) => {
                for rk, _ in rel {
                  if !str_in_arr(rk, allowed_rel_keys) {
                    errors.push(
                      "\{rprefix}: additional relationship property forbidden: '\{rk}'",
                    )
                  }
                }
                let rtype = match rel.get("type") {
                  Some(String(s)) => {
                    if s.length() == 0 {
                      errors.push("\{rprefix}.type: required non-empty string missing")
                    }
                    s
                  }
                  _ => {
                    errors.push("\{rprefix}.type: required non-empty string missing")
                    ""
                  }
                }
                let lower = rtype.to_lower()
                if lower == "proves" || lower == "verifies" {
                  errors.push(
                    "\{rprefix}: unqualified '\{rtype}' relationship forbidden",
                  )
                }
                match rel.get("description") {
                  Some(String(d)) =>
                    if ogs_char_count(d) > 1024 {
                      errors.push("\{rprefix}.description exceeds 1024 chars")
                    }
                  Some(_) => errors.push("\{rprefix}.description: must be a string")
                  None => ()
                }
                match rel.get("aliases") {
                  Some(Array(al)) => check_ogs_no_dup_strings(al, "\{rprefix}.aliases", errors)
                  Some(_) => errors.push("\{rprefix}.aliases: must be an array")
                  None => ()
                }
                for end_key in ["from", "to"] {
                  let epath = "\{rprefix}.\{end_key}"
                  match rel.get(end_key) {
                    Some(Object(em)) => {
                      match em.get("node") {
                        Some(String(target_node)) =>
                          if target_node.length() == 0 {
                            errors.push("\{epath}.node: must be non-empty")
                          } else {
                            match nodes_map {
                              Some(nm) =>
                                if !nm.contains(target_node) {
                                  errors.push(
                                    "\{epath}.node: unknown node '\{target_node}'",
                                  )
                                }
                              None =>
                                errors.push(
                                  "\{epath}.node: unknown node '\{target_node}' (no nodes declared)",
                                )
                            }
                          }
                        _ => errors.push("\{epath}.node: required node reference missing")
                      }
                      let cnt : Double? = match em.get("count") {
                        Some(Number(v, ..)) => Some(v)
                        _ => None
                      }
                      let mn : Double? = match em.get("min_count") {
                        Some(Number(v, ..)) => Some(v)
                        _ => None
                      }
                      let mx : Double? = match em.get("max_count") {
                        Some(Number(v, ..)) => Some(v)
                        _ => None
                      }
                      match cnt {
                        Some(c) => {
                          if mn is Some(_) || mx is Some(_) {
                            errors.push(
                              "\{epath}: cannot set count with min_count/max_count",
                            )
                          }
                          if c < 0.0 {
                            errors.push("\{epath}.count must not be negative")
                          }
                        }
                        None => ()
                      }
                      match mn {
                        Some(v) if v < 0.0 =>
                          errors.push("\{epath}.min_count must not be negative")
                        _ => ()
                      }
                      match mx {
                        Some(v) if v < 0.0 =>
                          errors.push("\{epath}.max_count must not be negative")
                        _ => ()
                      }
                      match (mn, mx) {
                        (Some(lo), Some(hi)) if lo > hi =>
                          errors.push("\{epath}: min_count > max_count")
                        _ => ()
                      }
                    }
                    _ => errors.push("\{epath}: required endpoint object missing")
                  }
                }
                let rprops : Map[String, Json] = match rel.get("properties") {
                  Some(Object(pm)) => {
                    for pid, pval in pm {
                      match pval {
                        Object(prop) =>
                          check_ogs_property(prop, "\{rprefix}.properties.\{pid}", errors)
                        _ => errors.push("\{rprefix}.properties.\{pid}: must be an object")
                      }
                    }
                    pm
                  }
                  Some(_) => {
                    errors.push("\{rprefix}.properties: must be an object")
                    Map([])
                  }
                  None => Map([])
                }
                match rel.get("constraints") {
                  Some(Object(cmap)) =>
                    for cid, cval in cmap {
                      match cval {
                        Object(con_map) =>
                          check_ogs_constraint(
                            con_map,
                            rprops,
                            seen_constraint_names,
                            "\{rprefix}.constraints.\{cid}",
                            errors,
                          )
                        _ => errors.push("\{rprefix}.constraints.\{cid}: must be an object")
                      }
                    }
                  Some(_) => errors.push("\{rprefix}.constraints: must be an object")
                  None => ()
                }
                match rel.get("extensions") {
                  Some(Object(rex)) => {
                    match rex.get("custom") {
                      Some(c) =>
                        check_ogs_no_nulls(c, "\{rprefix}.extensions.custom", errors)
                      None => ()
                    }
                    match rex.get("indexes") {
                      Some(Object(imap)) =>
                        check_ogs_indexes(
                          imap,
                          rprops,
                          seen_index_names,
                          rprefix,
                          false,
                          errors,
                        )
                      Some(_) => errors.push("\{rprefix}.extensions.indexes: must be an object")
                      None => ()
                    }
                  }
                  Some(_) => errors.push("\{rprefix}.extensions: must be an object")
                  None => ()
                }
              }
              _ => errors.push("\{rprefix}: relationship entry must be an object")
            }
          }
        Some(_) => errors.push("$.relationships: must be an object keyed by relationship id")
      }
      match m.get("extensions") {
        Some(Object(ex)) =>
          match ex.get("custom") {
            Some(c) => check_ogs_no_nulls(c, "$.extensions.custom", errors)
            None => ()
          }
        Some(_) => errors.push("$.extensions: must be an object")
        None => ()
      }
    }
    _ => errors.push("$: OGS document root must be a JSON object")
  }
  errors
}

///|
fn ogs_yaml_leading_spaces(s : String) -> Int {
  let mut i = 0
  while i < s.length() && s[i] == ' ' {
    i = i + 1
  }
  i
}

///|
fn ogs_yaml_find_colon(trimmed : String) -> Int {
  let mut in_sq = false
  let mut in_dq = false
  let n = trimmed.length()
  let mut i = 0
  while i < n {
    let ch = trimmed[i]
    if in_sq {
      if ch == '\'' {
        in_sq = false
      }
    } else if in_dq {
      if ch == '\\' && i + 1 < n {
        i = i + 2
        continue
      }
      if ch == '"' {
        in_dq = false
      }
    } else if ch == '\'' {
      in_sq = true
    } else if ch == '"' {
      in_dq = true
    } else if ch == ':' && (i + 1 == n || trimmed[i + 1] == ' ') {
      return i
    }
    i = i + 1
  }
  -1
}

///|
fn ogs_yaml_parse_int(s : String) -> Int? {
  if s.length() == 0 {
    return None
  }
  let mut i = 0
  let mut neg = false
  if s[0] == '-' {
    neg = true
    i = 1
  }
  if i >= s.length() {
    return None
  }
  let mut acc = 0
  while i < s.length() {
    let c = s[i].to_int()
    if c < 48 || c > 57 {
      return None
    }
    acc = acc * 10 + (c - 48)
    i = i + 1
  }
  Some(if neg { -acc } else { acc })
}

///|
fn ogs_yaml_split_flow_items(inner : String) -> Array[String] {
  let items : Array[String] = []
  let mut sb = StringBuilder()
  let mut in_sq = false
  let mut in_dq = false
  let mut depth = 0
  let n = inner.length()
  let mut i = 0
  while i < n {
    let ch = inner[i]
    if in_sq {
      sb.write_char(ch.to_int().unsafe_to_char())
      if ch == '\'' {
        in_sq = false
      }
    } else if in_dq {
      sb.write_char(ch.to_int().unsafe_to_char())
      if ch == '\\' && i + 1 < n {
        i = i + 1
        sb.write_char(inner[i].to_int().unsafe_to_char())
      } else if ch == '"' {
        in_dq = false
      }
    } else if ch == '\'' {
      in_sq = true
      sb.write_char('\'')
    } else if ch == '"' {
      in_dq = true
      sb.write_char('"')
    } else if ch == '[' || ch == '{' {
      depth = depth + 1
      sb.write_char(ch.to_int().unsafe_to_char())
    } else if ch == ']' || ch == '}' {
      if depth > 0 {
        depth = depth - 1
      }
      sb.write_char(ch.to_int().unsafe_to_char())
    } else if ch == ',' && depth == 0 {
      let part = sb.to_string().trim().to_owned()
      if part.length() > 0 {
        items.push(part)
      }
      sb = StringBuilder()
    } else {
      sb.write_char(ch.to_int().unsafe_to_char())
    }
    i = i + 1
  }
  let tail = sb.to_string().trim().to_owned()
  if tail.length() > 0 {
    items.push(tail)
  }
  items
}

///|
fn ogs_yaml_parse_scalar(raw : String) -> Json {
  let s = raw.trim().to_owned()
  if s.length() == 0 || s == "null" || s == "~" {
    return Json::null()
  }
  if s == "true" {
    return Json::boolean(true)
  }
  if s == "false" {
    return Json::boolean(false)
  }
  if s == "[]" {
    return Json::array([])
  }
  if s == "{}" {
    return Json::object(Map([]))
  }
  if s.length() >= 2 && s.has_prefix("[") && s.has_suffix("]") {
    let inner = s[1:s.length() - 1].to_owned()
    let arr : Array[Json] = []
    for part in ogs_yaml_split_flow_items(inner) {
      arr.push(ogs_yaml_parse_scalar(part))
    }
    return Json::array(arr)
  }
  if s.length() >= 2 && s.has_prefix("'") && s.has_suffix("'") {
    return Json::string(s[1:s.length() - 1].to_owned().replace(old="''", new="'"))
  }
  if s.length() >= 2 && s.has_prefix("\"") && s.has_suffix("\"") {
    let parsed : Json? = Some(@json.parse(s)) catch { _ => None }
    match parsed {
      Some(j) => return j
      None => return Json::string(s[1:s.length() - 1].to_owned())
    }
  }
  match ogs_yaml_parse_int(s) {
    Some(n) => return Json::number(n.to_double())
    None => ()
  }
  Json::string(s)
}

///|
fn ogs_yaml_join(parts : Array[String], sep : String) -> String {
  let sb = StringBuilder()
  for i = 0; i < parts.length(); i = i + 1 {
    if i > 0 {
      sb.write_string(sep)
    }
    sb.write_string(parts[i])
  }
  sb.to_string()
}

///|
/// Parse an OGS 1.1.0 YAML document (including block/inline sequences, folded scalars,
/// and quoted strings) into `Json`, rejecting duplicate sibling mapping keys.
pub fn parse_ogs_yaml(text : String) -> Json raise @facts.FactError {
  let lines : Array[(Int, String)] = []
  for raw_line in text.split("\n") {
    let line_str = raw_line.to_owned().trim_end().to_owned()
    let ind = ogs_yaml_leading_spaces(line_str)
    let trimmed = line_str[ind:].to_owned()
    if trimmed.length() == 0 || trimmed.has_prefix("#") {
      continue
    }
    lines.push((ind, trimmed))
  }
  let pos : Ref[Int] = { val: 0 }

  fn parse_node(min_indent : Int) -> Json raise @facts.FactError {
    if pos.val >= lines.length() {
      return Json::null()
    }
    let (ind, content) = lines[pos.val]
    if ind < min_indent {
      return Json::null()
    }
    if content.has_prefix("- ") || content == "-" {
      let arr : Array[Json] = []
      while pos.val < lines.length() {
        let (li, lc) = lines[pos.val]
        if li != ind || !(lc.has_prefix("- ") || lc == "-") {
          break
        }
        let rest = if lc.length() > 2 {
          lc[2:].to_owned().trim().to_owned()
        } else {
          ""
        }
        pos.val = pos.val + 1
        if rest.length() == 0 {
          arr.push(parse_node(ind + 1))
        } else {
          let cidx = ogs_yaml_find_colon(rest)
          if cidx > 0 {
            let item_m : Map[String, Json] = Map([])
            let k0 = rest[:cidx].to_owned().trim().to_owned()
            let v0 = rest[cidx + 1:].to_owned().trim().to_owned()
            if v0.length() == 0 {
              item_m.set(k0, parse_node(ind + 2))
            } else {
              item_m.set(k0, ogs_yaml_parse_scalar(v0))
            }
            while pos.val < lines.length() && lines[pos.val].0 >= ind + 2 {
              let (si, sc) = lines[pos.val]
              let sc_c = ogs_yaml_find_colon(sc)
              if sc_c <= 0 {
                break
              }
              let sk = sc[:sc_c].to_owned().trim().to_owned()
              let sv = sc[sc_c + 1:].to_owned().trim().to_owned()
              pos.val = pos.val + 1
              if item_m.contains(sk) {
                raise @facts.FactError::ParseError(
                  "Duplicate YAML mapping key '\{sk}'",
                )
              }
              if sv.length() == 0 {
                item_m.set(sk, parse_node(si + 1))
              } else {
                item_m.set(sk, ogs_yaml_parse_scalar(sv))
              }
            }
            arr.push(Json::object(item_m))
          } else {
            let parts : Array[String] = [rest]
            while pos.val < lines.length() &&
              lines[pos.val].0 > ind &&
              !lines[pos.val].1.has_prefix("- ") &&
              ogs_yaml_find_colon(lines[pos.val].1) < 0 {
              parts.push(lines[pos.val].1)
              pos.val = pos.val + 1
            }
            arr.push(ogs_yaml_parse_scalar(ogs_yaml_join(parts, " ")))
          }
        }
      }
      return Json::array(arr)
    }

    let m : Map[String, Json] = Map([])
    while pos.val < lines.length() {
      let (li, lc) = lines[pos.val]
      if li != ind || lc.has_prefix("- ") || lc == "-" {
        break
      }
      let cidx = ogs_yaml_find_colon(lc)
      if cidx <= 0 {
        pos.val = pos.val + 1
        continue
      }
      let mut key = lc[:cidx].to_owned().trim().to_owned()
      if key.length() >= 2 &&
        ((key.has_prefix("\"") && key.has_suffix("\"")) ||
        (key.has_prefix("'") && key.has_suffix("'"))) {
        key = key[1:key.length() - 1].to_owned()
      }
      if m.contains(key) {
        raise @facts.FactError::ParseError("Duplicate YAML mapping key '\{key}'")
      }
      let val_raw = lc[cidx + 1:].to_owned().trim().to_owned()
      pos.val = pos.val + 1
      if val_raw.length() == 0 {
        if pos.val < lines.length() && lines[pos.val].0 > ind {
          m.set(key, parse_node(lines[pos.val].0))
        } else if pos.val < lines.length() &&
          lines[pos.val].0 == ind &&
          (lines[pos.val].1.has_prefix("- ") || lines[pos.val].1 == "-") {
          m.set(key, parse_node(ind))
        } else {
          m.set(key, Json::null())
        }
      } else if val_raw == ">" ||
        val_raw == "|" ||
        val_raw == ">-" ||
        val_raw == "|-" {
        let block_parts : Array[String] = []
        while pos.val < lines.length() && lines[pos.val].0 > ind {
          block_parts.push(lines[pos.val].1)
          pos.val = pos.val + 1
        }
        let sep = if val_raw.has_prefix("|") { "\n" } else { " " }
        m.set(key, Json::string(ogs_yaml_join(block_parts, sep)))
      } else {
        let parts : Array[String] = [val_raw]
        while pos.val < lines.length() &&
          lines[pos.val].0 > ind &&
          !lines[pos.val].1.has_prefix("- ") &&
          ogs_yaml_find_colon(lines[pos.val].1) < 0 {
          parts.push(lines[pos.val].1)
          pos.val = pos.val + 1
        }
        if parts.length() == 1 {
          m.set(key, ogs_yaml_parse_scalar(val_raw))
        } else {
          m.set(key, ogs_yaml_parse_scalar(ogs_yaml_join(parts, " ")))
        }
      }
    }
    Json::object(m)
  }

  parse_node(0)
}

///|
/// Parse and validate an OGS 1.1.0 YAML document against all structural and semantic rules.
pub fn validate_ogs_yaml(yaml_text : String) -> Array[String] {
  let doc = parse_ogs_yaml(yaml_text) catch {
    err => return ["YAML parse error: \{err}"]
  }
  validate_ogs_document_json(doc)
}

///|
/// Generate canonical OGS 1.1.0 GraphModel JSON directly from `@facts` ontology types.
pub fn generate_ogs_1_1_0_json() -> Json {
  let prov_json : Array[Json] = []
  for p in @facts.all_provenance_classes() {
    prov_json.push(Json::string(p.to_wire()))
  }

  let nodes_map : Map[String, Json] = Map([])
  for et in @facts.all_entity_types() {
    let nid = et.to_ogs_id()
    let label = et.to_label()
    let props : Map[String, Json] = Map([])
    let rev_p : Map[String, Json] = Map([])
    rev_p.set("type", Json::string("STRING"))
    rev_p.set("pattern", Json::string("^rev:[0-9a-f]{7,64}$"))
    rev_p.set("must_exist", Json::boolean(true))
    props.set("revision", Json::object(rev_p))

    let prov_p : Map[String, Json] = Map([])
    prov_p.set("type", Json::string("STRING"))
    prov_p.set("one_of", Json::array(prov_json))
    prov_p.set("must_exist", Json::boolean(true))
    props.set("provenance", Json::object(prov_p))

    let kprops : Array[Json] = [Json::string("revision")]
    for k in entity_key_prop(et) {
      if k != "revision" {
        kprops.push(Json::string(k))
        let kp : Map[String, Json] = Map([])
        kp.set("type", Json::string("STRING"))
        kp.set("must_exist", Json::boolean(true))
        props.set(k, Json::object(kp))
      }
    }

    let key_con : Map[String, Json] = Map([])
    key_con.set("type", Json::string("KEY"))
    key_con.set("properties", Json::array(kprops))
    let cons : Map[String, Json] = Map([])
    cons.set("\{nid}-revision-key", Json::object(key_con))

    let custom_ma : Map[String, Json] = Map([])
    custom_ma.set("entity-type", Json::string(label))
    custom_ma.set("authoritative-schema", Json::string(@facts.fact_schema_v1))
    custom_ma.set("revision-scoped", Json::boolean(true))
    let custom : Map[String, Json] = Map([])
    custom.set("moonbit-agentic", Json::object(custom_ma))
    let exts : Map[String, Json] = Map([])
    exts.set("custom", Json::object(custom))

    let node : Map[String, Json] = Map([])
    node.set("label", Json::string(label))
    node.set("description", Json::string(entity_description(et)))
    node.set("properties", Json::object(props))
    node.set("constraints", Json::object(cons))
    node.set("extensions", Json::object(exts))
    nodes_map.set(nid, Json::object(node))
  }

  let bindings : Array[(String, @facts.RelationshipType, String, String, String)] = [
    ("repo-contains-snapshot", @facts.RelationshipType::CONTAINS, "repository", "snapshot", "Repository contains a revision snapshot."),
    ("snapshot-contains-def-version", @facts.RelationshipType::CONTAINS, "snapshot", "definition-version", "Snapshot contains a concrete definition version."),
    ("version-of", @facts.RelationshipType::VERSION_OF, "definition-version", "logical-definition", "Links a definition version to its cross-revision logical identity."),
    ("depends-on", @facts.RelationshipType::DEPENDS_ON, "definition-version", "definition-version", "Semantic dependency edge within a single revision."),
    ("calls", @facts.RelationshipType::CALLS, "definition-version", "definition-version", "Call graph edge within a single revision."),
    ("requires-service", @facts.RelationshipType::REQUIRES_SERVICE, "definition-version", "service", "Operational capability required by a definition version."),
    ("specified-by", @facts.RelationshipType::SPECIFIED_BY, "definition-version", "specification", "Links a definition version to its governing specification."),
    ("creates-obligation", @facts.RelationshipType::CREATES_OBLIGATION, "specification", "proof-obligation", "Specification creates a verifiable check or proof obligation."),
    ("checked-by", @facts.RelationshipType::CHECKED_BY, "proof-obligation", "evidence", "Links an obligation to a scoped immutable evidence record (never an unqualified proves edge)."),
    ("derived-from", @facts.RelationshipType::DERIVED_FROM, "build-artifact", "definition-version", "Build artifact derived from a definition version."),
    ("candidate-derived-from-snapshot", @facts.RelationshipType::DERIVED_FROM, "edit-candidate", "snapshot", "Edit candidate derived from its base snapshot."),
    ("context-for", @facts.RelationshipType::CONTEXT_FOR, "context-pack", "edit-candidate", "Immutable context pack assembled for an edit candidate."),
    ("binds-foreign-symbol", @facts.RelationshipType::BINDS_FOREIGN_SYMBOL, "definition-version", "foreign-symbol", "Foreign ABI symbol bound by a definition version."),
    ("describes", @facts.RelationshipType::DESCRIBES, "document", "logical-definition", "Non-code document describing a logical definition (non-authoritative)."),
  ]

  let rels_map : Map[String, Json] = Map([])
  for b in bindings {
    let (rid, rtype, from_n, to_n, desc) = b
    let fobj : Map[String, Json] = Map([])
    fobj.set("node", Json::string(from_n))
    let tobj : Map[String, Json] = Map([])
    tobj.set("node", Json::string(to_n))

    let rprops : Map[String, Json] = Map([])
    let ep : Map[String, Json] = Map([])
    ep.set("type", Json::string("STRING"))
    ep.set("must_exist", Json::boolean(true))
    rprops.set("edge_id", Json::object(ep))
    let rp : Map[String, Json] = Map([])
    rp.set("type", Json::string("STRING"))
    rp.set("pattern", Json::string("^rev:[0-9a-f]{7,64}$"))
    rp.set("must_exist", Json::boolean(true))
    rprops.set("revision", Json::object(rp))
    let pp : Map[String, Json] = Map([])
    pp.set("type", Json::string("STRING"))
    pp.set("one_of", Json::array(prov_json))
    pp.set("must_exist", Json::boolean(true))
    rprops.set("provenance", Json::object(pp))

    let c1 : Map[String, Json] = Map([])
    c1.set("type", Json::string("EXISTS"))
    c1.set("properties", Json::array([Json::string("edge_id")]))
    let c2 : Map[String, Json] = Map([])
    c2.set("type", Json::string("EXISTS"))
    c2.set("properties", Json::array([Json::string("provenance")]))
    let rcons : Map[String, Json] = Map([])
    rcons.set("\{rid}-edge-id-exists", Json::object(c1))
    rcons.set("\{rid}-provenance-exists", Json::object(c2))

    let rcustom_ma : Map[String, Json] = Map([])
    rcustom_ma.set("single-revision-only", Json::boolean(true))
    rcustom_ma.set("provenance-non-merged", Json::boolean(true))
    let rcustom : Map[String, Json] = Map([])
    rcustom.set("moonbit-agentic", Json::object(rcustom_ma))
    let rexts : Map[String, Json] = Map([])
    rexts.set("custom", Json::object(rcustom))

    let rel : Map[String, Json] = Map([])
    rel.set("type", Json::string(rtype.to_wire()))
    rel.set("description", Json::string(desc))
    rel.set("from", Json::object(fobj))
    rel.set("to", Json::object(tobj))
    rel.set("properties", Json::object(rprops))
    rel.set("constraints", Json::object(rcons))
    rel.set("extensions", Json::object(rexts))
    rels_map.set(rid, Json::object(rel))
  }

  let root_ma : Map[String, Json] = Map([])
  root_ma.set("fact-schema", Json::string(@facts.fact_schema_v1))
  root_ma.set("manifest-schema", Json::string(@facts.manifest_schema_v1))
  root_ma.set("evidence-schema", Json::string(@facts.evidence_schema_v1))
  root_ma.set("context-pack-schema", Json::string(@facts.context_pack_schema_v1))
  root_ma.set("provenance-schema", Json::string(@facts.provenance_schema_v1))
  root_ma.set("provenance-classes", Json::array(prov_json))
  root_ma.set("forbidden-relationships", Json::array([Json::string("PROVES"), Json::string("proves")]))
  root_ma.set("entity-count", Json::number(13.0))
  root_ma.set("relationship-type-count", Json::number(12.0))
  root_ma.set("provenance-class-count", Json::number(8.0))
  let root_custom : Map[String, Json] = Map([])
  root_custom.set("moonbit-agentic", Json::object(root_ma))
  let root_exts : Map[String, Json] = Map([])
  root_exts.set("custom", Json::object(root_custom))

  let root : Map[String, Json] = Map([])
  root.set("schema", Json::string(ogs_schema_1_1_0))
  root.set("version", Json::string("1.0.0"))
  root.set("id", Json::string("moonbit-agentic-source-facts"))
  root.set("name", Json::string("MoonBit Agentic Source Facts Ontology"))
  root.set(
    "description",
    Json::string(
      "Generated Neo4j OGS 1.1.0 projection of moonbit-source-facts/1. Optional and disposable; Git and fact shards remain authoritative.",
    ),
  )
  root.set("nodes", Json::object(nodes_map))
  root.set("relationships", Json::object(rels_map))
  root.set("extensions", Json::object(root_exts))
  Json::object(root)
}

///|
/// Build a schema-valid OGS 1.1.0 JSON document embedding a revision-scoped fact snapshot
/// strictly under permitted `extensions.custom` (zero nulls, rejects `PROVES`/`verifies`).
pub fn build_ogs_document_with_snapshot(
  snapshot : Json,
  toolchain_digest : String,
  manifest_digest : String,
) -> Json raise @facts.FactError {
  match snapshot {
    Object(sm) => {
      let rev = match sm.get("revision") {
        Some(String(r)) => r
        _ => raise @facts.FactError::ParseError("Snapshot missing string 'revision'")
      }
      let entities = match sm.get("entities") {
        Some(Array(a)) => a
        _ => []
      }
      let edges = match sm.get("edges") {
        Some(Array(a)) => a
        _ => []
      }
      for edge in edges {
        match edge {
          Object(em) =>
            match em.get("rel_type") {
              Some(String(rt)) => {
                let low = rt.to_lower()
                if low == "proves" || low == "verifies" {
                  raise @facts.FactError::UnqualifiedProvesForbidden(
                    "Forbidden unqualified relationship in OGS export: \{rt}",
                  )
                }
              }
              _ => ()
            }
          _ => ()
        }
      }
      let base = generate_ogs_1_1_0_json()
      match base {
        Object(bm) => {
          let exts = match bm.get("extensions") {
            Some(Object(e)) => e
            _ => Map([])
          }
          let custom = match exts.get("custom") {
            Some(Object(c)) => c
            _ => Map([])
          }
          let snap_obj : Map[String, Json] = Map([])
          snap_obj.set("source_schema", Json::string(@facts.fact_schema_v1))
          snap_obj.set("revision", Json::string(rev))
          snap_obj.set("toolchain_digest", Json::string(toolchain_digest))
          snap_obj.set("manifest_digest", Json::string(manifest_digest))
          snap_obj.set("entity_count", Json::number(entities.length().to_double()))
          snap_obj.set("edge_count", Json::number(edges.length().to_double()))
          snap_obj.set("entities", Json::array(entities))
          snap_obj.set("edges", Json::array(edges))
          custom.set(
            "moonbit-agentic-snapshot",
            strip_nulls_for_ogs_custom(Json::object(snap_obj)),
          )
          exts.set("custom", Json::object(custom))
          bm.set("extensions", Json::object(exts))
          let doc = Json::object(bm)
          let errs = validate_ogs_document_json(doc)
          if errs.length() > 0 {
            raise @facts.FactError::SchemaValidationFailed(
              "Generated OGS 1.1.0 export failed validation: " + errs[0],
            )
          }
          doc
        }
        _ => raise @facts.FactError::ParseError("Invalid OGS base model")
      }
    }
    _ => raise @facts.FactError::ParseError("Snapshot must be a JSON object")
  }
}
