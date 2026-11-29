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
/// Validate an OGS 1.1.0 JSON document against structural and semantic OGS 1.1.0 rules.
pub fn validate_ogs_document_json(doc : Json) -> Array[String] {
  let errors : Array[String] = []
  let allowed_roots = [
    "schema", "version", "id", "name", "description", "nodes", "relationships", "extensions",
  ]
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
      match m.get("relationships") {
        None => ()
        Some(Object(rm)) =>
          for rid, rval in rm {
            match rval {
              Object(rel) => {
                let rtype = match rel.get("type") {
                  Some(String(s)) => s
                  _ => ""
                }
                let lower = rtype.to_lower()
                if lower == "proves" || lower == "verifies" {
                  errors.push(
                    "$.relationships.\{rid}: unqualified '\{rtype}' relationship forbidden",
                  )
                }
                match nodes_map {
                  Some(nm) =>
                    for end_key in ["from", "to"] {
                      match rel.get(end_key) {
                        Some(Object(em)) =>
                          match em.get("node") {
                            Some(String(target_node)) =>
                              if !nm.contains(target_node) {
                                errors.push(
                                  "$.relationships.\{rid}.\{end_key}.node: unknown node '\{target_node}'",
                                )
                              }
                            _ => ()
                          }
                        _ => ()
                      }
                    }
                  None => ()
                }
                match rel.get("extensions") {
                  Some(Object(rex)) =>
                    match rex.get("custom") {
                      Some(c) =>
                        check_ogs_no_nulls(c, "$.relationships.\{rid}.extensions.custom", errors)
                      None => ()
                    }
                  _ => ()
                }
              }
              _ => ()
            }
          }
        Some(_) => errors.push("$.relationships: must be an object keyed by relationship id")
      }
      match nodes_map {
        Some(nm) =>
          for nid, nval in nm {
            match nval {
              Object(node) => {
                match node.get("properties") {
                  Some(Object(pm)) =>
                    for pid, pval in pm {
                      match pval {
                        Object(prop) =>
                          if prop.contains("pattern") && prop.contains("one_of") {
                            errors.push(
                              "$.nodes.\{nid}.properties.\{pid}: cannot set both pattern and one_of",
                            )
                          }
                        _ => ()
                      }
                    }
                  _ => ()
                }
                match node.get("extensions") {
                  Some(Object(nex)) =>
                    match nex.get("custom") {
                      Some(c) => check_ogs_no_nulls(c, "$.nodes.\{nid}.extensions.custom", errors)
                      None => ()
                    }
                  _ => ()
                }
              }
              _ => ()
            }
          }
        None => ()
      }
      match m.get("extensions") {
        Some(Object(ex)) =>
          match ex.get("custom") {
            Some(c) => check_ogs_no_nulls(c, "$.extensions.custom", errors)
            None => ()
          }
        _ => ()
      }
    }
    _ => errors.push("$: OGS document root must be a JSON object")
  }
  errors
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
