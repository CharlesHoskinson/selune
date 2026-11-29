///| Pure MoonBit Neo4j Ontology Graph Specification (OGS 1.1.0) generator.
/// Derives all 13 entities, 14 relationship bindings covering all 12 relationship
/// types, 8 non-merged provenance classes, aliases, range indexes, constraints,
/// and custom extensions directly from `moonbit-source-facts.v1.schema.json`.
/// Explicitly forbids any unqualified PROVES / proves relationship.

///|
fn entity_keys(entity_name : String) -> Array[String]? {
  match entity_name {
    "Repository" => Some(["repository_id"])
    "Snapshot" => Some(["revision"])
    "LogicalDefinition" => Some(["logical_id"])
    "DefinitionVersion" => Some(["interface_digest", "body_digest"])
    "Service" => Some(["service_id"])
    "Specification" => Some(["specification_digest"])
    "ProofObligation" => Some(["obligation_id"])
    "Evidence" => Some(["evidence_id"])
    "EditCandidate" => Some(["candidate_id"])
    "ContextPack" => Some(["pack_id"])
    "ForeignSymbol" => Some(["foreign_symbol_id"])
    "BuildArtifact" => Some(["artifact_digest"])
    "Document" => Some(["content_hash"])
    _ => None
  }
}

///|
fn entity_description(entity_name : String) -> String? {
  match entity_name {
    "Repository" =>
      Some("A Git repository containing authoritative MoonBit source code and toolchain locks.")
    "Snapshot" =>
      Some("An immutable revision state of a repository built under a specific toolchain digest.")
    "LogicalDefinition" =>
      Some("Stable cross-revision identity of a MoonBit definition carried across recorded renames.")
    "DefinitionVersion" =>
      Some("Concrete revision-scoped version of a definition keyed by interface and body digests.")
    "Service" =>
      Some("An operational dependency or capability such as a deterministic clock or process runner.")
    "Specification" =>
      Some("A governing contract, predicate file (.mbtp), test suite, or Quint specification.")
    "ProofObligation" =>
      Some("A specific verifiable check (compile, test, proof, invariant, or gate) created by a specification.")
    "Evidence" =>
      Some("An immutable, scoped verification verdict bound to candidate, closure, specification, and toolchain.")
    "EditCandidate" =>
      Some("A proposed structured edit plan evaluated against a base revision and read set.")
    "ContextPack" =>
      Some("An immutable, content-addressed, cache-aware context bundle with honest truncation records.")
    "ForeignSymbol" =>
      Some("A C, Wasm, JS, or WIT foreign interface symbol bound by a MoonBit definition.")
    "BuildArtifact" =>
      Some("A content-addressed derived build output (.mbti, .core, wasm, native binary, SCIP, SARIF).")
    "Document" =>
      Some("A non-code source artifact such as an architecture doc or design note (always untrusted data).")
    _ => None
  }
}

///|
fn entity_aliases(entity_name : String) -> Array[String]? {
  match entity_name {
    "Repository" => Some(["Repo", "Codebase"])
    "Snapshot" => Some(["Revision", "CommitState"])
    "LogicalDefinition" => Some(["LogicalSymbol", "DefIdentity"])
    "DefinitionVersion" => Some(["DefVersion", "SymbolVersion"])
    "Service" => Some(["Capability", "RuntimeService"])
    "Specification" => Some(["Contract", "Spec"])
    "ProofObligation" => Some(["Obligation", "VerificationGoal"])
    "Evidence" => Some(["Verdict", "EvidenceRecord"])
    "EditCandidate" => Some(["Candidate", "ChangeProposal"])
    "ContextPack" => Some(["ContextBundle"])
    "ForeignSymbol" => Some(["FFISymbol", "ExternSymbol"])
    "BuildArtifact" => Some(["Artifact", "CompiledOutput"])
    "Document" => Some(["Doc", "NonCodeSource"])
    _ => None
  }
}

///|
fn entity_range_indexes(entity_name : String) -> Array[(String, Array[String])] {
  match entity_name {
    "Snapshot" => [("snapshot-toolchain-idx", ["toolchain_digest"])]
    "LogicalDefinition" => [("logical-def-pkg-name-idx", ["package", "name"])]
    "DefinitionVersion" =>
      [
        ("def-ver-logical-rev-idx", ["logical_id", "revision"]),
        ("def-ver-closure-idx", ["closure_digest"]),
      ]
    "ProofObligation" => [("obligation-spec-idx", ["specification_digest"])]
    "Evidence" =>
      [
        ("evidence-candidate-closure-idx", ["candidate_id", "closure_digest"]),
        ("evidence-result-idx", ["result"]),
      ]
    "EditCandidate" => [("candidate-base-rev-idx", ["base_revision", "status"])]
    "ContextPack" => [("context-pack-rev-idx", ["revision", "toolchain_digest"])]
    "BuildArtifact" => [("artifact-pkg-kind-idx", ["package", "kind"])]
    _ => []
  }
}

///| Convert PascalCase entity identifier to kebab-case node id.
pub fn pascal_to_kebab(name : String) -> String {
  let buf = StringBuilder()
  let mut idx = 0
  for ch in name {
    let cp = ch.to_int()
    if cp >= 65 && cp <= 90 {
      if idx > 0 {
        buf.write_char('-')
      }
      buf.write_char((cp + 32).unsafe_to_char())
    } else {
      buf.write_char(ch)
    }
    idx = idx + 1
  }
  buf.to_string()
}

///|
fn truncate_chars(s : String, max_len : Int) -> String {
  let buf = StringBuilder()
  let mut n = 0
  for ch in s {
    if n >= max_len {
      break
    }
    buf.write_char(ch)
    n = n + 1
  }
  buf.to_string()
}

///|
fn replace_hyphens_with_underscores(s : String) -> String {
  let buf = StringBuilder()
  for ch in s {
    if ch == '-' {
      buf.write_char('_')
    } else {
      buf.write_char(ch)
    }
  }
  buf.to_string()
}

///|
fn json_string_array(arr : Array[String]) -> Json {
  let out : Array[Json] = []
  for s in arr {
    out.push(Json::string(s))
  }
  Json::array(out)
}

///|
fn json_int(n : Int) -> Json {
  Json::number(n.to_double(), repr=n.to_string())
}

///|
fn extract_string_array(v : Json, label : String) -> Result[Array[String], String] {
  match v {
    Array(arr) => {
      let out : Array[String] = []
      for item in arr {
        match item {
          String(s) => out.push(s)
          _ => return Err(label + ": expected string array item")
        }
      }
      Ok(out)
    }
    _ => Err(label + ": expected JSON array")
  }
}

///|
fn resolve_schema_prop_ref(
  defs : Map[String, Json],
  prop_schema : Map[String, Json],
) -> Result[Map[String, Json], String] {
  match prop_schema.get("$ref") {
    Some(String(ref_str)) => {
      if !ref_str.has_prefix("#/$defs/") {
        return Err("Unsupported $ref: " + ref_str)
      }
      let chars = str_to_chars(ref_str)
      let def_name = chars_slice_to_string(chars, 8, chars.length())
      match defs.get(def_name) {
        Some(Object(target)) => {
          let merged : Map[String, Json] = Map([])
          for k, v in target {
            merged[k] = v
          }
          for k, v in prop_schema {
            if k != "$ref" {
              merged[k] = v
            }
          }
          Ok(merged)
        }
        _ => Err("Unknown $defs entry: " + def_name)
      }
    }
    _ => Ok(prop_schema)
  }
}

///|
fn json_prop_to_ogs_type(
  defs : Map[String, Json],
  resolved : Map[String, Json],
) -> Result[(String, Map[String, Json]), String] {
  let extra : Map[String, Json] = Map([])
  match resolved.get("type") {
    Some(String("string")) => {
      match resolved.get("enum") {
        Some(Array(en)) => extra["one_of"] = Json::array(en)
        _ =>
          match resolved.get("pattern") {
            Some(String(pat)) => extra["pattern"] = Json::string(pat)
            _ => ()
          }
      }
      Ok(("STRING", extra))
    }
    Some(String("integer")) => Ok(("INTEGER", extra))
    Some(String("number")) => Ok(("FLOAT", extra))
    Some(String("boolean")) => Ok(("BOOLEAN", extra))
    Some(String("array")) => {
      let items_map : Map[String, Json] = match resolved.get("items") {
        Some(Object(m)) =>
          match resolve_schema_prop_ref(defs, m) {
            Ok(rm) => rm
            Err(e) => return Err(e)
          }
        _ => Map([])
      }
      let list_type = match items_map.get("type") {
        Some(String("string")) => "LIST<STRING>"
        Some(String("integer")) => "LIST<INTEGER>"
        Some(String("boolean")) => "LIST<BOOLEAN>"
        _ => "LIST<ANY>"
      }
      Ok((list_type, extra))
    }
    Some(String("object")) => {
      // Structured nested objects (e.g., SourceSpan) are serialized as canonical JSON strings in Neo4j projections
      extra["aliases"] = json_string_array(["source_span_json"])
      Ok(("STRING", extra))
    }
    _ => Ok(("ANY", extra))
  }
}

///| Generate the OGS 1.1.0 model JSON object directly from `moonbit-source-facts.v1.schema.json`.
pub fn generate_ogs_model(source_schema : Json) -> Result[Json, String] {
  let root = match source_schema {
    Object(m) => m
    _ => return Err("source schema must be a JSON object")
  }
  let meta = match root.get("x-ontology-spec") {
    Some(Object(m)) => m
    _ => return Err("source schema missing 'x-ontology-spec' object")
  }
  let defs = match root.get("$defs") {
    Some(Object(m)) => m
    _ => return Err("source schema missing '$defs' object")
  }

  let entity_types = match defs.get("EntityType") {
    Some(Object(et_def)) =>
      match et_def.get("enum") {
        Some(v) =>
          match extract_string_array(v, "EntityType.enum") {
            Ok(arr) => arr
            Err(e) => return Err(e)
          }
        None => return Err("EntityType missing enum")
      }
    _ => return Err("missing $defs.EntityType")
  }
  let rel_types = match defs.get("RelationshipType") {
    Some(Object(rt_def)) =>
      match rt_def.get("enum") {
        Some(v) =>
          match extract_string_array(v, "RelationshipType.enum") {
            Ok(arr) => arr
            Err(e) => return Err(e)
          }
        None => return Err("RelationshipType missing enum")
      }
    _ => return Err("missing $defs.RelationshipType")
  }
  let provenance_classes = match defs.get("ProvenanceClass") {
    Some(Object(pc_def)) =>
      match pc_def.get("enum") {
        Some(v) =>
          match extract_string_array(v, "ProvenanceClass.enum") {
            Ok(arr) => arr
            Err(e) => return Err(e)
          }
        None => return Err("ProvenanceClass missing enum")
      }
    _ => return Err("missing $defs.ProvenanceClass")
  }

  if entity_types.length() != 13 {
    return Err(
      "Expected 13 entity types, got " + entity_types.length().to_string(),
    )
  }
  if rel_types.length() != 12 {
    return Err(
      "Expected 12 relationship types, got " + rel_types.length().to_string(),
    )
  }
  if provenance_classes.length() != 8 {
    return Err(
      "Expected 8 provenance classes, got " +
      provenance_classes.length().to_string(),
    )
  }
  for rt in rel_types {
    if rt == "PROVES" || rt == "proves" || rt == "Proves" {
      return Err("Forbidden unqualified relationship present: " + rt)
    }
  }

  let rev_pattern = match defs.get("RevisionId") {
    Some(Object(rm)) =>
      match rm.get("pattern") {
        Some(String(p)) => p
        _ => return Err("$defs.RevisionId missing pattern")
      }
    _ => return Err("missing $defs.RevisionId")
  }

  let rel_type_set : Map[String, Bool] = Map([])
  for rt in rel_types {
    rel_type_set[rt] = true
  }

  // Build nodes
  let nodes : Map[String, Json] = Map([])
  for entity_name in entity_types {
    let node_id = pascal_to_kebab(entity_name)
    let props_def = match defs.get(entity_name + "Props") {
      Some(Object(m)) => m
      _ => return Err("missing $defs." + entity_name + "Props")
    }
    let key_props = match entity_keys(entity_name) {
      Some(kp) => kp
      None => return Err("unknown entity keys for " + entity_name)
    }
    let desc_str = match entity_description(entity_name) {
      Some(d) => d
      None => return Err("unknown entity description for " + entity_name)
    }
    let alias_list = match entity_aliases(entity_name) {
      Some(al) => al
      None => return Err("unknown entity aliases for " + entity_name)
    }

    let required_set : Map[String, Bool] = Map([])
    match props_def.get("required") {
      Some(Array(req_arr)) =>
        for r in req_arr {
          match r {
            String(s) => required_set[s] = true
            _ => ()
          }
        }
      _ => ()
    }
    let key_set : Map[String, Bool] = Map([])
    for k in key_props {
      key_set[k] = true
    }

    let ogs_props : Map[String, Json] = Map([])
    let rev_prop : Map[String, Json] = Map([])
    rev_prop["type"] = Json::string("STRING")
    rev_prop["description"] = Json::string(
      "Revision scope ('rev:<git-sha>') ensuring edges never cross revisions.",
    )
    rev_prop["pattern"] = Json::string(rev_pattern)
    rev_prop["must_exist"] = Json::boolean(true)
    ogs_props["revision"] = Json::object(rev_prop)

    let prov_prop : Map[String, Json] = Map([])
    prov_prop["type"] = Json::string("STRING")
    prov_prop["description"] = Json::string(
      "Single non-merged provenance class from the 8 authoritative classes.",
    )
    prov_prop["one_of"] = json_string_array(provenance_classes)
    prov_prop["must_exist"] = Json::boolean(true)
    ogs_props["provenance"] = Json::object(prov_prop)

    let raw_props = match props_def.get("properties") {
      Some(Object(m)) => m
      _ => return Err(entity_name + "Props missing properties object")
    }
    for prop_name, prop_schema_json in raw_props {
      let prop_schema = match prop_schema_json {
        Object(m) => m
        _ => return Err(entity_name + "Props." + prop_name + " must be object")
      }
      let resolved = match resolve_schema_prop_ref(defs, prop_schema) {
        Ok(r) => r
        Err(e) => return Err(e)
      }
      let (ogs_type, extra) = match json_prop_to_ogs_type(defs, resolved) {
        Ok(res) => res
        Err(e) => return Err(e)
      }
      let prop_entry : Map[String, Json] = Map([])
      prop_entry["type"] = Json::string(ogs_type)
      let pdesc = match resolved.get("description") {
        Some(String(d)) if d.length() > 0 => d
        _ => "Property '" + prop_name + "' of " + entity_name + "."
      }
      prop_entry["description"] = Json::string(truncate_chars(pdesc, 1024))

      // OGS rule: never set both pattern and one_of
      match extra.get("one_of") {
        Some(v) => prop_entry["one_of"] = v
        None =>
          match extra.get("pattern") {
            Some(v) => prop_entry["pattern"] = v
            None => ()
          }
      }
      match extra.get("aliases") {
        Some(v) => prop_entry["aliases"] = v
        None => ()
      }

      if (key_props.length() == 1 && prop_name == key_props[0]) ||
         required_set.contains(prop_name) ||
         key_set.contains(prop_name) {
        prop_entry["must_exist"] = Json::boolean(true)
      }

      if prop_name == "interface_digest" {
        prop_entry["aliases"] = json_string_array(["mbti_digest"])
      } else if prop_name == "body_digest" {
        prop_entry["aliases"] = json_string_array(["canonical_body_hash"])
      } else if prop_name == "closure_digest" {
        prop_entry["aliases"] = json_string_array(["transitive_dep_digest"])
      } else if prop_name == "toolchain_digest" {
        prop_entry["aliases"] = json_string_array(["toolchain_lock_hash"])
      }

      ogs_props[prop_name] = Json::object(prop_entry)
    }

    let key_constraint_props : Array[String] = ["revision"]
    for k in key_props {
      if k != "revision" {
        key_constraint_props.push(k)
      }
    }
    let key_con : Map[String, Json] = Map([])
    key_con["type"] = Json::string("KEY")
    key_con["properties"] = json_string_array(key_constraint_props)
    key_con["name"] = Json::string(node_id + "_revision_key")
    let constraints : Map[String, Json] = Map([])
    constraints[node_id + "-revision-key"] = Json::object(key_con)

    let ma_custom : Map[String, Json] = Map([])
    ma_custom["entity-type"] = Json::string(entity_name)
    ma_custom["authoritative-schema"] = Json::string("moonbit-source-facts/1")
    ma_custom["primary-key-fields"] = json_string_array(key_props)
    ma_custom["revision-scoped"] = Json::boolean(true)
    let custom_wrap : Map[String, Json] = Map([])
    custom_wrap["moonbit-agentic"] = Json::object(ma_custom)
    let node_extensions : Map[String, Json] = Map([])
    node_extensions["custom"] = Json::object(custom_wrap)

    let range_idxs = entity_range_indexes(entity_name)
    if range_idxs.length() > 0 {
      let indexes : Map[String, Json] = Map([])
      for entry in range_idxs {
        let (idx_id, idx_props) = entry
        let idx_obj : Map[String, Json] = Map([])
        idx_obj["type"] = Json::string("RANGE")
        idx_obj["labels"] = json_string_array([entity_name])
        idx_obj["properties"] = json_string_array(idx_props)
        idx_obj["name"] = Json::string(replace_hyphens_with_underscores(idx_id))
        indexes[idx_id] = Json::object(idx_obj)
      }
      node_extensions["indexes"] = Json::object(indexes)
    }

    let node_obj : Map[String, Json] = Map([])
    node_obj["label"] = Json::string(entity_name)
    node_obj["description"] = Json::string(desc_str)
    node_obj["aliases"] = json_string_array(alias_list)
    node_obj["properties"] = Json::object(ogs_props)
    node_obj["constraints"] = Json::object(constraints)
    node_obj["extensions"] = Json::object(node_extensions)
    nodes[node_id] = Json::object(node_obj)
  }

  // Build relationships
  let relationships : Map[String, Json] = Map([])
  let seen_rel_types : Map[String, Bool] = Map([])
  let bindings = match meta.get("relationship_bindings") {
    Some(Array(arr)) => arr
    _ => return Err("x-ontology-spec missing relationship_bindings array")
  }
  for b_json in bindings {
    let b = match b_json {
      Object(m) => m
      _ => return Err("relationship binding must be an object")
    }
    let rel_id = match b.get("id") {
      Some(String(s)) => s
      _ => return Err("relationship binding missing id")
    }
    let rel_type = match b.get("type") {
      Some(String(s)) => s
      _ => return Err("relationship binding '" + rel_id + "' missing type")
    }
    let rel_desc = match b.get("description") {
      Some(String(s)) => s
      _ => return Err("relationship binding '" + rel_id + "' missing description")
    }
    let rel_from = match b.get("from") {
      Some(String(s)) => s
      _ => return Err("relationship binding '" + rel_id + "' missing from")
    }
    let rel_to = match b.get("to") {
      Some(String(s)) => s
      _ => return Err("relationship binding '" + rel_id + "' missing to")
    }
    if !rel_type_set.contains(rel_type) {
      return Err(
        "Relationship binding '" +
        rel_id +
        "' uses non-authoritative type '" +
        rel_type +
        "'",
      )
    }
    seen_rel_types[rel_type] = true

    let rel_props : Map[String, Json] = Map([])
    let eid_prop : Map[String, Json] = Map([])
    eid_prop["type"] = Json::string("STRING")
    eid_prop["description"] = Json::string(
      "Deterministic edge identifier within a revision shard.",
    )
    eid_prop["must_exist"] = Json::boolean(true)
    rel_props["edge_id"] = Json::object(eid_prop)

    let rrev_prop : Map[String, Json] = Map([])
    rrev_prop["type"] = Json::string("STRING")
    rrev_prop["description"] = Json::string(
      "Single revision scope shared by both endpoints (cross-revision edges forbidden).",
    )
    rrev_prop["pattern"] = Json::string(rev_pattern)
    rrev_prop["must_exist"] = Json::boolean(true)
    rel_props["revision"] = Json::object(rrev_prop)

    let rprov_prop : Map[String, Json] = Map([])
    rprov_prop["type"] = Json::string("STRING")
    rprov_prop["description"] = Json::string(
      "Exact provenance class of this edge; never merged across classes.",
    )
    rprov_prop["one_of"] = json_string_array(provenance_classes)
    rprov_prop["must_exist"] = Json::boolean(true)
    rel_props["provenance"] = Json::object(rprov_prop)

    if rel_type == "CALLS" {
      let csf : Map[String, Json] = Map([])
      csf["type"] = Json::string("STRING")
      csf["description"] = Json::string(
        "Relative file path containing the call expression.",
      )
      rel_props["call_site_file"] = Json::object(csf)

      let csl : Map[String, Json] = Map([])
      csl["type"] = Json::string("INTEGER")
      csl["description"] = Json::string(
        "Zero-based line number of the call expression.",
      )
      rel_props["call_site_line"] = Json::object(csl)

      let csc : Map[String, Json] = Map([])
      csc["type"] = Json::string("INTEGER")
      csc["description"] = Json::string(
        "Zero-based column offset of the call expression.",
      )
      rel_props["call_site_col"] = Json::object(csc)
    } else if rel_type == "DEPENDS_ON" {
      let idir : Map[String, Json] = Map([])
      idir["type"] = Json::string("BOOLEAN")
      idir["description"] = Json::string(
        "True when the dependency is direct rather than transitive.",
      )
      rel_props["is_direct"] = Json::object(idir)
    }

    let from_obj : Map[String, Json] = Map([])
    from_obj["node"] = Json::string(rel_from)
    let to_obj : Map[String, Json] = Map([])
    to_obj["node"] = Json::string(rel_to)

    let rcons : Map[String, Json] = Map([])
    let c1 : Map[String, Json] = Map([])
    c1["type"] = Json::string("EXISTS")
    c1["properties"] = json_string_array(["edge_id"])
    rcons[rel_id + "-edge-id-exists"] = Json::object(c1)
    let c2 : Map[String, Json] = Map([])
    c2["type"] = Json::string("EXISTS")
    c2["properties"] = json_string_array(["provenance"])
    rcons[rel_id + "-provenance-exists"] = Json::object(c2)

    let ridx_entry : Map[String, Json] = Map([])
    ridx_entry["type"] = Json::string("RANGE")
    ridx_entry["properties"] = json_string_array(["revision", "provenance"])
    let ridxs : Map[String, Json] = Map([])
    ridxs[rel_id + "-rev-prov-idx"] = Json::object(ridx_entry)

    let rma : Map[String, Json] = Map([])
    rma["single-revision-only"] = Json::boolean(true)
    rma["provenance-non-merged"] = Json::boolean(true)
    let rcustom : Map[String, Json] = Map([])
    rcustom["moonbit-agentic"] = Json::object(rma)

    let rexts : Map[String, Json] = Map([])
    rexts["indexes"] = Json::object(ridxs)
    rexts["custom"] = Json::object(rcustom)

    let rel_obj : Map[String, Json] = Map([])
    rel_obj["type"] = Json::string(rel_type)
    rel_obj["description"] = Json::string(rel_desc)
    rel_obj["from"] = Json::object(from_obj)
    rel_obj["to"] = Json::object(to_obj)
    rel_obj["properties"] = Json::object(rel_props)
    rel_obj["constraints"] = Json::object(rcons)
    rel_obj["extensions"] = Json::object(rexts)
    relationships[rel_id] = Json::object(rel_obj)
  }

  for rt in rel_types {
    if !seen_rel_types.contains(rt) {
      return Err("Relationship type missing OGS binding: " + rt)
    }
  }

  let ogs_schema_uri = match meta.get("ogs_schema_uri") {
    Some(String(s)) => s
    _ => return Err("x-ontology-spec missing ogs_schema_uri")
  }
  let model_version = match meta.get("model_version") {
    Some(String(s)) => s
    _ => return Err("x-ontology-spec missing model_version")
  }
  let model_id = match meta.get("id") {
    Some(String(s)) => s
    _ => return Err("x-ontology-spec missing id")
  }
  let model_name = match meta.get("name") {
    Some(String(s)) => s
    _ => return Err("x-ontology-spec missing name")
  }
  let prov_schema = match meta.get("provenance_schema") {
    Some(String(s)) => s
    _ => return Err("x-ontology-spec missing provenance_schema")
  }
  let forbidden_rels = match meta.get("forbidden_relationships") {
    Some(v) =>
      match extract_string_array(v, "forbidden_relationships") {
        Ok(arr) => arr
        Err(e) => return Err(e)
      }
    None => return Err("x-ontology-spec missing forbidden_relationships")
  }

  let top_ma : Map[String, Json] = Map([])
  top_ma["fact-schema"] = Json::string("moonbit-source-facts/1")
  top_ma["manifest-schema"] = Json::string("moonbit-graph-manifest/1")
  top_ma["evidence-schema"] = Json::string("moonbit-evidence/1")
  top_ma["context-pack-schema"] = Json::string("moonbit-context-pack/1")
  top_ma["provenance-schema"] = Json::string(prov_schema)
  top_ma["provenance-classes"] = json_string_array(provenance_classes)
  top_ma["forbidden-relationships"] = json_string_array(forbidden_rels)
  top_ma["enforced-invariants"] = json_string_array([
    "single-revision-edges-only",
    "provenance-classes-never-merged",
    "no-unqualified-proves-edge",
    "evidence-status-never-upgraded",
    "neo4j-projection-disposable-out-of-commit-path",
  ])
  top_ma["entity-count"] = json_int(entity_types.length())
  top_ma["relationship-type-count"] = json_int(rel_types.length())
  top_ma["provenance-class-count"] = json_int(provenance_classes.length())

  let top_custom : Map[String, Json] = Map([])
  top_custom["moonbit-agentic"] = Json::object(top_ma)
  let top_exts : Map[String, Json] = Map([])
  top_exts["custom"] = Json::object(top_custom)

  let model : Map[String, Json] = Map([])
  model["schema"] = Json::string(ogs_schema_uri)
  model["version"] = Json::string(model_version)
  model["id"] = Json::string(model_id)
  model["name"] = Json::string(model_name)
  model["description"] = Json::string(
    "Generated Neo4j Ontology Graph Specification (OGS 1.1.0) projection of the authoritative " +
    "moonbit-source-facts/1 typed fact schema. Neo4j is strictly optional and disposable; " +
    "Git source and moonbit-source-facts/1 shards remain authoritative. Single-revision edges, " +
    "8 non-merged provenance classes, and the prohibition on unqualified proves edges are enforced " +
    "by the fact schema validator, SQLite DDL, and ingestion pipeline.",
  )
  model["nodes"] = Json::object(nodes)
  model["relationships"] = Json::object(relationships)
  model["extensions"] = Json::object(top_exts)
  Ok(Json::object(model))
}

///|
pub let ogs_yaml_header : String =
  "# GENERATED FILE — DO NOT EDIT BY HAND.\n" +
  "# Source of truth: schemas/moonbit-source-facts.v1.schema.json (moonbit-source-facts/1)\n" +
  "# Validated against Neo4j Ontology Graph Specification 1.1.0 JSON Schema + OGS Rules.\n"

///| Generate OGS 1.1.0 YAML directly from `moonbit-source-facts.v1.schema.json`.
pub fn generate_ogs_yaml(source_schema : Json) -> Result[String, String] {
  match generate_ogs_model(source_schema) {
    Ok(model) => Ok(ogs_yaml_header + json_to_yaml(model))
    Err(e) => Err(e)
  }
}

///| Generate OGS 1.1.0 JSON directly from `moonbit-source-facts.v1.schema.json`.
pub fn generate_ogs_json(source_schema : Json) -> Result[String, String] {
  match generate_ogs_model(source_schema) {
    Ok(model) => Ok(model.stringify(indent=2) + "\n")
    Err(e) => Err(e)
  }
}
