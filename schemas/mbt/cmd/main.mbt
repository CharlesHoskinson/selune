///| Native MoonBit 1.0 RC1 CLI (`hoskinson/agentic_schemas/cmd`) replacing
/// `schemas/generate_ogs.py` and `schemas/validate_all.py`.
///
/// Subcommands:
///   generate-ogs [--source <path>] [--output <path>] [--format yaml|json]
///   validate-all [--schemas-dir <path>]
///   validate-json <file> --schema <schema-file>
///   validate-ogs <file> [--ogs-schema <path>]

///|
fn repeat_char(ch : Char, n : Int) -> String {
  let buf = StringBuilder()
  for _i = 0; _i < n; _i = _i + 1 {
    buf.write_char(ch)
  }
  buf.to_string()
}

///|
fn join_path(dir : String, name : String) -> String {
  if dir == "." || dir.length() == 0 {
    name
  } else if dir.has_suffix("/") {
    dir + name
  } else {
    dir + "/" + name
  }
}

///|
fn file_exists(path : String) -> Bool {
  @fs.path_exists(path)
}

///| Auto-detect `schemas/` directory from common working directories without hardcoded absolute paths.
fn find_default_schemas_dir() -> String {
  let candidates = ["schemas", ".", "..", "../.."]
  for c in candidates {
    if file_exists(join_path(c, "moonbit-source-facts.v1.schema.json")) {
      return c
    }
  }
  "schemas"
}

///|
fn read_text_or_die(path : String) -> String {
  @fs.read_file_to_string(path) catch {
    _ => {
      println("error: cannot read file '" + path + "'")
      @env.exit(2)
      ""
    }
  }
}

///|
fn parse_json_file_or_die(path : String) -> Json {
  let raw = read_text_or_die(path)
  @json.parse(raw, preserve_number_repr=true) catch {
    err => {
      println("error: invalid JSON in '" + path + "': " + err.to_string())
      @env.exit(2)
      Json::null()
    }
  }
}

///|
fn j_obj(entries : Array[(String, Json)]) -> Json {
  let m : Map[String, Json] = Map([])
  for entry in entries {
    m[entry.0] = entry.1
  }
  Json::object(m)
}

///|
fn j_str(s : String) -> Json {
  Json::string(s)
}

///|
fn j_bool(b : Bool) -> Json {
  Json::boolean(b)
}

///|
fn j_int(n : Int) -> Json {
  Json::number(n.to_double(), repr=n.to_string())
}

///|
fn j_arr(items : Array[Json]) -> Json {
  Json::array(items)
}

///|
fn j_str_arr(items : Array[String]) -> Json {
  let out : Array[Json] = []
  for s in items {
    out.push(Json::string(s))
  }
  Json::array(out)
}

///|
fn set_obj_field(obj : Json, key : String, val : Json) -> Unit {
  match obj {
    Object(m) => m[key] = val
    _ => ()
  }
}

///|
fn get_arr_elem(obj : Json, key : String, idx : Int) -> Json {
  match obj {
    Object(m) =>
      match m.get(key) {
        Some(Array(arr)) if idx >= 0 && idx < arr.length() => arr[idx]
        _ => Json::null()
      }
    _ => Json::null()
  }
}

///|
fn build_sample_facts_doc() -> Json {
  let hex_a = repeat_char('a', 64)
  let hex_b = repeat_char('b', 64)
  let hex_c = repeat_char('c', 64)
  let hex_d = repeat_char('d', 64)
  let hex_e = repeat_char('e', 64)
  let hex_f = repeat_char('f', 64)
  let hex_1 = repeat_char('1', 64)
  let hex_2 = repeat_char('2', 64)
  let hex_3 = repeat_char('3', 64)
  let hex_4 = repeat_char('4', 64)
  let rev1 = "rev:" + repeat_char('1', 40)
  let tc1 = "tc:sha256:" + hex_a
  let ver_id = "ver:if:" + repeat_char('b', 12) + ":body:" + repeat_char('c', 12)

  j_obj([
    ("schema", j_str("moonbit-source-facts/1")),
    ("revision", j_str(rev1)),
    ("toolchain_digest", j_str(tc1)),
    ("package", j_str("ledgerflow/auth")),
    (
      "shard_key",
      j_obj([
        ("package_source_digest", j_str("sha256:" + hex_1)),
        (
          "dependency_interface_digests",
          j_obj([("ledgerflow/clock", j_str("if:sha256:" + hex_2))]),
        ),
        ("toolchain_digest", j_str(tc1)),
        ("schema_version", j_str("moonbit-source-facts/1")),
      ]),
    ),
    (
      "entities",
      j_arr([
        j_obj([
          ("entity_id", j_str("repo:ledgerflow")),
          ("entity_type", j_str("Repository")),
          ("revision", j_str(rev1)),
          ("provenance", j_str("build_metadata")),
          (
            "properties",
            j_obj([
              ("repository_id", j_str("repo:ledgerflow")),
              ("name", j_str("ledgerflow")),
              ("default_branch", j_str("master")),
            ]),
          ),
        ]),
        j_obj([
          ("entity_id", j_str(rev1)),
          ("entity_type", j_str("Snapshot")),
          ("revision", j_str(rev1)),
          ("provenance", j_str("build_metadata")),
          (
            "properties",
            j_obj([
              ("revision", j_str(rev1)),
              ("repository_id", j_str("repo:ledgerflow")),
              ("toolchain_digest", j_str(tc1)),
            ]),
          ),
        ]),
        j_obj([
          ("entity_id", j_str("def:ledgerflow/auth/fn/verify")),
          ("entity_type", j_str("LogicalDefinition")),
          ("revision", j_str(rev1)),
          ("provenance", j_str("compiler_resolved")),
          (
            "properties",
            j_obj([
              ("logical_id", j_str("def:ledgerflow/auth/fn/verify")),
              ("package", j_str("ledgerflow/auth")),
              ("kind", j_str("fn")),
              ("name", j_str("verify")),
              ("visibility", j_str("pub")),
            ]),
          ),
        ]),
        j_obj([
          ("entity_id", j_str(ver_id)),
          ("entity_type", j_str("DefinitionVersion")),
          ("revision", j_str(rev1)),
          ("provenance", j_str("compiler_resolved")),
          (
            "properties",
            j_obj([
              ("logical_id", j_str("def:ledgerflow/auth/fn/verify")),
              ("interface_digest", j_str("if:sha256:" + hex_b)),
              ("body_digest", j_str("body:sha256:" + hex_c)),
              ("closure_digest", j_str("cl:sha256:" + hex_d)),
              ("package", j_str("ledgerflow/auth")),
              (
                "signature",
                j_str("pub fn verify(Token) -> Result[Claims, AuthError]"),
              ),
            ]),
          ),
        ]),
        j_obj([
          ("entity_id", j_str("svc:clock")),
          ("entity_type", j_str("Service")),
          ("revision", j_str(rev1)),
          ("provenance", j_str("compiler_resolved")),
          (
            "properties",
            j_obj([
              ("service_id", j_str("svc:clock")),
              ("name", j_str("Clock")),
              ("deterministic", j_bool(true)),
            ]),
          ),
        ]),
        j_obj([
          ("entity_id", j_str("spec:sha256:" + hex_e)),
          ("entity_type", j_str("Specification")),
          ("revision", j_str(rev1)),
          ("provenance", j_str("parser_extracted")),
          (
            "properties",
            j_obj([
              ("specification_digest", j_str("spec:sha256:" + hex_e)),
              ("kind", j_str("test_suite")),
              ("protected", j_bool(true)),
            ]),
          ),
        ]),
        j_obj([
          ("entity_id", j_str("tests:auth")),
          ("entity_type", j_str("ProofObligation")),
          ("revision", j_str(rev1)),
          ("provenance", j_str("build_metadata")),
          (
            "properties",
            j_obj([
              ("obligation_id", j_str("tests:auth")),
              ("kind", j_str("test")),
              ("specification_digest", j_str("spec:sha256:" + hex_e)),
              ("target_logical_id", j_str("def:ledgerflow/auth/fn/verify")),
              ("required_statuses", j_str_arr(["passed"])),
              ("protected", j_bool(true)),
            ]),
          ),
        ]),
        j_obj([
          ("entity_id", j_str("ev:sha256:" + hex_f)),
          ("entity_type", j_str("Evidence")),
          ("revision", j_str(rev1)),
          ("provenance", j_str("formal_evidence")),
          (
            "properties",
            j_obj([
              ("evidence_id", j_str("ev:sha256:" + hex_f)),
              ("candidate_id", j_str("cand:0001")),
              ("closure_digest", j_str("cl:sha256:" + hex_d)),
              ("obligation_id", j_str("tests:auth")),
              ("specification_digest", j_str("spec:sha256:" + hex_e)),
              ("method", j_str("moon-test")),
              ("toolchain_digest", j_str(tc1)),
              ("result", j_str("passed")),
              ("receipt_digest", j_str("sha256:" + hex_3)),
            ]),
          ),
        ]),
        j_obj([
          ("entity_id", j_str("cand:0001")),
          ("entity_type", j_str("EditCandidate")),
          ("revision", j_str(rev1)),
          ("provenance", j_str("runtime_observed")),
          (
            "properties",
            j_obj([
              ("candidate_id", j_str("cand:0001")),
              ("base_revision", j_str(rev1)),
              ("toolchain_digest", j_str(tc1)),
              ("status", j_str("admitted")),
            ]),
          ),
        ]),
        j_obj([
          ("entity_id", j_str("ctx:sha256:" + hex_4)),
          ("entity_type", j_str("ContextPack")),
          ("revision", j_str(rev1)),
          ("provenance", j_str("runtime_observed")),
          (
            "properties",
            j_obj([
              ("pack_id", j_str("ctx:sha256:" + hex_4)),
              ("revision", j_str(rev1)),
              ("toolchain_digest", j_str(tc1)),
              ("task_kind", j_str("signature-change")),
            ]),
          ),
        ]),
        j_obj([
          ("entity_id", j_str("ffi:mbcrypto_hmac_sha256")),
          ("entity_type", j_str("ForeignSymbol")),
          ("revision", j_str(rev1)),
          ("provenance", j_str("ffi_manifest")),
          (
            "properties",
            j_obj([
              ("foreign_symbol_id", j_str("ffi:mbcrypto_hmac_sha256")),
              ("abi", j_str("c")),
              ("extern_name", j_str("mbcrypto_hmac_sha256")),
              ("library", j_str("libmbcrypto.a")),
            ]),
          ),
        ]),
        j_obj([
          ("entity_id", j_str("art:sha256:" + hex_1)),
          ("entity_type", j_str("BuildArtifact")),
          ("revision", j_str(rev1)),
          ("provenance", j_str("build_metadata")),
          (
            "properties",
            j_obj([
              ("artifact_digest", j_str("art:sha256:" + hex_1)),
              ("kind", j_str("mbti")),
              ("package", j_str("ledgerflow/auth")),
              ("target", j_str("native")),
              ("toolchain_digest", j_str(tc1)),
            ]),
          ),
        ]),
        j_obj([
          ("entity_id", j_str("doc:sha256:" + hex_2)),
          ("entity_type", j_str("Document")),
          ("revision", j_str(rev1)),
          ("provenance", j_str("human_asserted")),
          (
            "properties",
            j_obj([
              ("content_hash", j_str("doc:sha256:" + hex_2)),
              ("path", j_str("docs/auth-design.md")),
              ("media_type", j_str("text/markdown")),
              ("untrusted", j_bool(true)),
            ]),
          ),
        ]),
      ]),
    ),
    (
      "edges",
      j_arr([
        j_obj([
          ("edge_id", j_str("edge:01")),
          ("rel_type", j_str("CONTAINS")),
          ("revision", j_str(rev1)),
          ("from_revision", j_str(rev1)),
          ("from_id", j_str("repo:ledgerflow")),
          ("to_revision", j_str(rev1)),
          ("to_id", j_str(rev1)),
          ("provenance", j_str("build_metadata")),
        ]),
        j_obj([
          ("edge_id", j_str("edge:02")),
          ("rel_type", j_str("VERSION_OF")),
          ("revision", j_str(rev1)),
          ("from_revision", j_str(rev1)),
          ("from_id", j_str(ver_id)),
          ("to_revision", j_str(rev1)),
          ("to_id", j_str("def:ledgerflow/auth/fn/verify")),
          ("provenance", j_str("compiler_resolved")),
        ]),
        j_obj([
          ("edge_id", j_str("edge:03")),
          ("rel_type", j_str("CHECKED_BY")),
          ("revision", j_str(rev1)),
          ("from_revision", j_str(rev1)),
          ("from_id", j_str("tests:auth")),
          ("to_revision", j_str(rev1)),
          ("to_id", j_str("ev:sha256:" + hex_f)),
          ("provenance", j_str("formal_evidence")),
        ]),
        j_obj([
          ("edge_id", j_str("edge:04")),
          ("rel_type", j_str("DESCRIBES")),
          ("revision", j_str(rev1)),
          ("from_revision", j_str(rev1)),
          ("from_id", j_str("doc:sha256:" + hex_2)),
          ("to_revision", j_str(rev1)),
          ("to_id", j_str("def:ledgerflow/auth/fn/verify")),
          ("provenance", j_str("llm_inferred")),
          (
            "provenance_meta",
            j_obj([
              ("model_id", j_str("graphify-v1")),
              ("prompt_version", j_str("p1")),
            ]),
          ),
        ]),
      ]),
    ),
  ])
}

///|
fn assert_valid(schema : Json, doc : Json, label : String) -> Result[Unit, String] {
  let errs = @agentic_schemas.validate_schema(schema, doc)
  if errs.length() > 0 {
    let buf = StringBuilder()
    buf.write_string("Expected valid " + label + ", got " + errs.length().to_string() + " error(s):")
    let lim = if errs.length() < 10 { errs.length() } else { 10 }
    for i = 0; i < lim; i = i + 1 {
      buf.write_string("\n  - " + errs[i].format())
    }
    Err(buf.to_string())
  } else {
    Ok(())
  }
}

///|
fn assert_invalid(schema : Json, doc : Json, label : String) -> Result[Unit, String] {
  let errs = @agentic_schemas.validate_schema(schema, doc)
  if errs.length() == 0 {
    Err("Expected validation failure for " + label + ", but instance passed!")
  } else {
    Ok(())
  }
}

///| (a) Run all 4 v1 JSON Schema meta-schema checks + 14 positive/negative fixture checks = 18 checks.
fn test_json_schemas(schemas_dir : String) -> Result[Int, String] {
  let mut passed = 0
  let schema_files = [
    "moonbit-source-facts.v1.schema.json",
    "moonbit-graph-manifest.v1.schema.json",
    "moonbit-evidence.v1.schema.json",
    "moonbit-context-pack.v1.schema.json",
  ]
  let schemas : Map[String, Json] = Map([])
  for fname in schema_files {
    let path = join_path(schemas_dir, fname)
    let s = parse_json_file_or_die(path)
    let meta_errs = @agentic_schemas.check_schema(s)
    if meta_errs.length() > 0 {
      return Err(fname + " failed check_schema: " + meta_errs[0])
    }
    schemas[fname] = s
    passed = passed + 1
  }

  let hex_a = repeat_char('a', 64)
  let hex_b = repeat_char('b', 64)
  let hex_c = repeat_char('c', 64)
  let hex_d = repeat_char('d', 64)
  let hex_e = repeat_char('e', 64)
  let hex_f = repeat_char('f', 64)
  let hex_1 = repeat_char('1', 64)
  let hex_2 = repeat_char('2', 64)
  let hex_3 = repeat_char('3', 64)
  let hex_4 = repeat_char('4', 64)
  let rev1 = "rev:" + repeat_char('1', 40)
  let tc1 = "tc:sha256:" + hex_a

  // 1. Source Facts v1 (1 positive + 5 negative = 6)
  let fs_schema = schemas.get("moonbit-source-facts.v1.schema.json").unwrap()
  let doc = build_sample_facts_doc()
  match assert_valid(fs_schema, doc, "sample moonbit-source-facts/1") {
    Ok(_) => passed = passed + 1
    Err(e) => return Err(e)
  }

  let bad_proves = @agentic_schemas.json_deep_clone(doc)
  set_obj_field(get_arr_elem(bad_proves, "edges", 0), "rel_type", j_str("PROVES"))
  match assert_invalid(fs_schema, bad_proves, "unqualified PROVES edge") {
    Ok(_) => passed = passed + 1
    Err(e) => return Err(e)
  }
  set_obj_field(get_arr_elem(bad_proves, "edges", 0), "rel_type", j_str("proves"))
  match assert_invalid(fs_schema, bad_proves, "unqualified proves edge") {
    Ok(_) => passed = passed + 1
    Err(e) => return Err(e)
  }

  let bad_conf = @agentic_schemas.json_deep_clone(doc)
  set_obj_field(
    get_arr_elem(bad_conf, "edges", 0),
    "confidence",
    Json::number(0.95, repr="0.95"),
  )
  match assert_invalid(fs_schema, bad_conf, "edge confidence score") {
    Ok(_) => passed = passed + 1
    Err(e) => return Err(e)
  }

  let bad_prov_list = @agentic_schemas.json_deep_clone(doc)
  set_obj_field(
    get_arr_elem(bad_prov_list, "edges", 0),
    "provenance",
    j_str_arr(["compiler_resolved", "llm_inferred"]),
  )
  match assert_invalid(fs_schema, bad_prov_list, "merged provenance array") {
    Ok(_) => passed = passed + 1
    Err(e) => return Err(e)
  }

  let bad_ver = @agentic_schemas.json_deep_clone(doc)
  set_obj_field(bad_ver, "schema", j_str("moonbit-source-facts/2"))
  match assert_invalid(fs_schema, bad_ver, "unknown source-facts v2") {
    Ok(_) => passed = passed + 1
    Err(e) => return Err(e)
  }

  // 2. Graph Manifest v1 (1 positive + 1 negative = 2)
  let man_schema = schemas.get("moonbit-graph-manifest.v1.schema.json").unwrap()
  let manifest = j_obj([
    ("schema", j_str("moonbit-graph-manifest/1")),
    ("revision", j_str(rev1)),
    ("toolchain_digest", j_str(tc1)),
    ("fact_schema", j_str("moonbit-source-facts/1")),
    (
      "shards",
      j_obj([
        ("ledgerflow/auth", j_str("sha256:" + hex_1)),
        ("ledgerflow/clock", j_str("sha256:" + hex_2)),
      ]),
    ),
    ("knowledge_layer", Json::null()),
    ("manifest_digest", j_str("man:sha256:" + hex_3)),
  ])
  match assert_valid(man_schema, manifest, "sample moonbit-graph-manifest/1") {
    Ok(_) => passed = passed + 1
    Err(e) => return Err(e)
  }
  let bad_man = @agentic_schemas.json_deep_clone(manifest)
  set_obj_field(bad_man, "schema", j_str("moonbit-graph-manifest/2"))
  match assert_invalid(man_schema, bad_man, "unknown graph-manifest v2") {
    Ok(_) => passed = passed + 1
    Err(e) => return Err(e)
  }

  // 3. Evidence v1 (1 positive + 2 negative = 3)
  let ev_schema = schemas.get("moonbit-evidence.v1.schema.json").unwrap()
  let evidence = j_obj([
    ("schema", j_str("moonbit-evidence/1")),
    ("evidence_id", j_str("ev:sha256:" + hex_f)),
    (
      "subject",
      j_obj([
        ("candidate", j_str("cand:0001")),
        ("closure_digest", j_str("cl:sha256:" + hex_d)),
        ("definitions", j_str_arr(["def:ledgerflow/auth/fn/verify"])),
      ]),
    ),
    (
      "claim",
      j_obj([
        ("obligation", j_str("tests:auth")),
        ("specification_digest", j_str("spec:sha256:" + hex_e)),
      ]),
    ),
    ("method", j_str("moon-test")),
    ("toolchain_digest", j_str(tc1)),
    ("limits", j_obj([("timeout_s", j_int(120))])),
    ("assumptions", j_arr([])),
    ("result", j_str("passed")),
    ("receipt_digest", j_str("sha256:" + hex_3)),
    ("cacheable", j_bool(true)),
  ])
  match assert_valid(ev_schema, evidence, "sample moonbit-evidence/1") {
    Ok(_) => passed = passed + 1
    Err(e) => return Err(e)
  }
  let bad_timeout_cache = @agentic_schemas.json_deep_clone(evidence)
  set_obj_field(bad_timeout_cache, "result", j_str("timeout"))
  set_obj_field(bad_timeout_cache, "cacheable", j_bool(true))
  match assert_invalid(ev_schema, bad_timeout_cache, "cacheable timeout evidence") {
    Ok(_) => passed = passed + 1
    Err(e) => return Err(e)
  }
  let bad_status = @agentic_schemas.json_deep_clone(evidence)
  set_obj_field(bad_status, "result", j_str("mostly-passed"))
  match assert_invalid(ev_schema, bad_status, "invalid evidence status") {
    Ok(_) => passed = passed + 1
    Err(e) => return Err(e)
  }

  // 4. Context Pack v1 (1 positive + 2 negative = 3)
  let cp_schema = schemas.get("moonbit-context-pack.v1.schema.json").unwrap()
  let pack = j_obj([
    ("schema", j_str("moonbit-context-pack/1")),
    ("pack_id", j_str("ctx:sha256:" + hex_4)),
    ("revision", j_str(rev1)),
    ("toolchain_digest", j_str(tc1)),
    (
      "task",
      j_obj([
        ("kind", j_str("signature-change")),
        ("target", j_str("def:ledgerflow/auth/fn/verify")),
      ]),
    ),
    ("shared_prefix", j_str_arr(["toolchain facts", "package interfaces"])),
    (
      "authoritative",
      j_arr([
        j_obj([
          ("definition", j_str("def:ledgerflow/auth/fn/verify")),
          (
            "signature",
            j_str("pub fn verify(Token) -> Result[Claims, AuthError]"),
          ),
          ("interface_digest", j_str("if:sha256:" + hex_b)),
          ("body_digest", j_str("body:sha256:" + hex_c)),
          ("provenance", j_str("compiler_resolved")),
        ]),
      ]),
    ),
    ("dependencies", j_arr([])),
    ("dependents", j_arr([])),
    ("tests", j_arr([])),
    ("obligations", j_arr([])),
    (
      "knowledge",
      j_arr([
        j_obj([
          ("source_hash", j_str("doc:sha256:" + hex_2)),
          ("provenance", j_str("llm_inferred")),
          ("untrusted", j_bool(true)),
          ("content", j_str("Design rationale for auth verification.")),
        ]),
      ]),
    ),
    (
      "excluded",
      j_arr([
        j_obj([
          ("target", j_str("held_out_tests/auth_test.mbt")),
          ("reason", j_str("held-out acceptance suite")),
        ]),
      ]),
    ),
    ("unsupported", j_arr([])),
    (
      "flagged",
      j_arr([
        j_obj([
          ("source", j_str("docs/untrusted.md")),
          ("category", j_str("prompt_injection")),
          ("action_taken", j_str("quarantined_data_only")),
          ("grants_permissions", j_bool(false)),
          ("snippet_digest", j_str("sha256:" + hex_1)),
        ]),
      ]),
    ),
    (
      "expansion_handles",
      j_arr([
        j_obj([
          ("handle", j_str("exp:body:verify")),
          ("kind", j_str("body")),
          ("target", j_str("def:ledgerflow/auth/fn/verify")),
          ("estimated_tokens", j_int(120)),
        ]),
      ]),
    ),
    (
      "limits",
      j_obj([
        ("max_depth", j_int(3)),
        ("max_entities", j_int(80)),
        ("token_budget", j_int(16000)),
      ]),
    ),
  ])
  match assert_valid(cp_schema, pack, "sample moonbit-context-pack/1") {
    Ok(_) => passed = passed + 1
    Err(e) => return Err(e)
  }
  let bad_flag = @agentic_schemas.json_deep_clone(pack)
  set_obj_field(
    get_arr_elem(bad_flag, "flagged", 0),
    "grants_permissions",
    j_bool(true),
  )
  match assert_invalid(cp_schema, bad_flag, "flagged item granting permissions") {
    Ok(_) => passed = passed + 1
    Err(e) => return Err(e)
  }
  let bad_know = @agentic_schemas.json_deep_clone(pack)
  set_obj_field(
    get_arr_elem(bad_know, "knowledge", 0),
    "untrusted",
    j_bool(false),
  )
  match assert_invalid(cp_schema, bad_know, "trusted knowledge item") {
    Ok(_) => passed = passed + 1
    Err(e) => return Err(e)
  }

  Ok(passed)
}

///| (b) Validate official OGS 1.1.0 schema, `moonbit-agentic.ogs.yaml`, OGS rules,
/// negative OGS checks, and regenerated OGS YAML equivalence & validity (6 checks).
fn test_ogs_validation(schemas_dir : String) -> Result[Int, String] {
  let ogs_schema_path = join_path(schemas_dir, "vendor/ogs-1.1.0.schema.json")
  let ogs_yaml_path = join_path(schemas_dir, "moonbit-agentic.ogs.yaml")
  let source_schema_path = join_path(
    schemas_dir,
    "moonbit-source-facts.v1.schema.json",
  )

  let ogs_schema = parse_json_file_or_die(ogs_schema_path)
  let meta_errs = @agentic_schemas.check_schema(ogs_schema)
  if meta_errs.length() > 0 {
    return Err("vendor/ogs-1.1.0.schema.json failed check_schema: " + meta_errs[0])
  }

  let yaml_text = read_text_or_die(ogs_yaml_path)
  let ogs_doc = match @agentic_schemas.parse_yaml(yaml_text) {
    Ok(d) => d
    Err(e) => return Err("Failed to parse moonbit-agentic.ogs.yaml: " + e)
  }

  // 1. Official OGS 1.1.0 JSON Schema validation
  match assert_valid(ogs_schema, ogs_doc, "moonbit-agentic.ogs.yaml (OGS 1.1.0)") {
    Ok(_) => ()
    Err(e) => return Err(e)
  }

  // 2. All OGS rules.adoc semantic checks
  let rule_errs = @agentic_schemas.validate_ogs_rules(ogs_doc)
  if rule_errs.length() > 0 {
    return Err("OGS rules.adoc validation failed: " + rule_errs[0])
  }

  // 3. Verify all 13 entities and 12 distinct relationship types present, no PROVES/proves
  match ogs_doc {
    Object(root_map) => {
      let node_count = match root_map.get("nodes") {
        Some(Object(nm)) => nm.length()
        _ => 0
      }
      if node_count != 13 {
        return Err("Expected 13 OGS nodes, got " + node_count.to_string())
      }
      let rel_types : Map[String, Bool] = Map([])
      match root_map.get("relationships") {
        Some(Object(rm)) =>
          for _rid, rval in rm {
            match rval {
              Object(r) =>
                match r.get("type") {
                  Some(String(rt)) => rel_types[rt] = true
                  _ => ()
                }
              _ => ()
            }
          }
        _ => ()
      }
      if rel_types.length() != 12 {
        return Err(
          "Expected 12 distinct OGS relationship types, got " +
          rel_types.length().to_string(),
        )
      }
      if rel_types.contains("PROVES") || rel_types.contains("proves") {
        return Err("Forbidden unqualified PROVES/proves relationship present in OGS")
      }
    }
    _ => return Err("OGS YAML did not parse to a mapping object")
  }

  // 4. Negative OGS check: undefined top-level field must fail OGS 1.1.0 schema
  let bad_ogs = @agentic_schemas.json_deep_clone(ogs_doc)
  set_obj_field(bad_ogs, "custom_top_level", j_str("illegal"))
  match assert_invalid(ogs_schema, bad_ogs, "OGS undefined top-level field") {
    Ok(_) => ()
    Err(e) => return Err(e)
  }

  // 5. Negative OGS rules check: null inside extensions.custom must fail rules
  let bad_null = @agentic_schemas.json_deep_clone(ogs_doc)
  match bad_null {
    Object(rm) =>
      match rm.get("extensions") {
        Some(Object(em)) =>
          match em.get("custom") {
            Some(Object(cm)) =>
              match cm.get("moonbit-agentic") {
                Some(Object(mm)) => mm["bad"] = Json::null()
                _ => ()
              }
            _ => ()
          }
        _ => ()
      }
    _ => ()
  }
  if @agentic_schemas.validate_ogs_rules(bad_null).length() == 0 {
    return Err("Expected OGS rules to reject null in extensions.custom")
  }

  // 6. Regenerate OGS from moonbit-source-facts.v1.schema.json, serialize YAML,
  //    re-parse, validate against OGS 1.1.0 schema + rules, and confirm parity
  let source_schema = parse_json_file_or_die(source_schema_path)
  let regen_yaml = match @agentic_schemas.generate_ogs_yaml(source_schema) {
    Ok(y) => y
    Err(e) => return Err("Regenerate OGS YAML failed: " + e)
  }
  let regen_doc = match @agentic_schemas.parse_yaml(regen_yaml) {
    Ok(d) => d
    Err(e) => return Err("Re-parsing regenerated OGS YAML failed: " + e)
  }
  match assert_valid(ogs_schema, regen_doc, "regenerated OGS 1.1.0 YAML") {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let regen_rule_errs = @agentic_schemas.validate_ogs_rules(regen_doc)
  if regen_rule_errs.length() > 0 {
    return Err("Regenerated OGS failed rules: " + regen_rule_errs[0])
  }
  if !@agentic_schemas.json_equal(regen_doc, ogs_doc) {
    return Err(
      "Regenerated OGS model differs structurally from schemas/moonbit-agentic.ogs.yaml",
    )
  }

  Ok(6)
}

///|
fn expect_sqlite_ok(handle : Int, sql : String, label : String) -> Result[Unit, String] {
  let (rc, errmsg) = host_sqlite_exec(handle, sql)
  if rc != 0 {
    Err("SQLite expected OK for " + label + ", got rc=" + rc.to_string() + ": " + errmsg)
  } else {
    Ok(())
  }
}

///|
fn expect_sqlite_constraint(
  handle : Int,
  sql : String,
  label : String,
) -> Result[Unit, String] {
  let (rc, errmsg) = host_sqlite_exec(handle, sql)
  // SQLITE_CONSTRAINT == 19
  if rc != 19 {
    Err(
      "SQLite expected CONSTRAINT (19) for " +
      label +
      ", got rc=" +
      rc.to_string() +
      " (" +
      errmsg +
      ")",
    )
  } else {
    Ok(())
  }
}

///| (c) Execute `fact_store.sql` in live `:memory:` SQLite via `-lsqlite3` C FFI
/// and run all 9 constraint & trigger enforcement tests from `validate_all.py`.
fn test_sqlite_ddl(schemas_dir : String) -> Result[Int, String] {
  if !host_is_native() {
    return Err("SQLite DDL test requires native target binary")
  }
  let ddl_path = join_path(schemas_dir, "fact_store.sql")
  let ddl = read_text_or_die(ddl_path)

  let db = host_sqlite_open_memory()
  if db < 0 {
    return Err("Failed to open in-memory SQLite database")
  }
  let fail = fn(msg : String) -> Result[Int, String] {
    host_sqlite_close(db)
    Err(msg)
  }

  match expect_sqlite_ok(db, "PRAGMA foreign_keys = ON;", "PRAGMA foreign_keys") {
    Ok(_) => ()
    Err(e) => return fail(e)
  }
  match expect_sqlite_ok(db, ddl, "fact_store.sql DDL") {
    Ok(_) => ()
    Err(e) => return fail(e)
  }

  let hex_a = repeat_char('a', 64)
  let hex_d = repeat_char('d', 64)
  let hex_e = repeat_char('e', 64)
  let hex_f = repeat_char('f', 64)
  let hex_3 = repeat_char('3', 64)
  let rev1 = "rev:" + repeat_char('1', 40)
  let rev2 = "rev:" + repeat_char('2', 40)
  let tc1 = "tc:sha256:" + hex_a
  let ev_id = "ev:sha256:" + hex_f
  let cl_id = "cl:sha256:" + hex_d
  let spec_id = "spec:sha256:" + hex_e
  let rcpt_id = "sha256:" + hex_3

  let mut passed = 0

  // 1. Insert 2 entities in REV1 and 1 entity in REV2
  let ins_entities =
    "INSERT INTO entities(revision, entity_id, entity_type, package, provenance, properties_json) VALUES " +
    "('" + rev1 + "', 'ver:a', 'DefinitionVersion', 'auth', 'compiler_resolved', '{}')," +
    "('" + rev1 + "', 'ver:b', 'DefinitionVersion', 'auth', 'compiler_resolved', '{}')," +
    "('" + rev2 + "', 'ver:c', 'DefinitionVersion', 'auth', 'compiler_resolved', '{}');"
  match expect_sqlite_ok(db, ins_entities, "insert 3 entities") {
    Ok(_) => passed = passed + 1
    Err(e) => return fail(e)
  }

  // 2. Valid single-revision edge + same endpoints with DIFFERENT provenance class (never merged!)
  let ins_e1 =
    "INSERT INTO edges(revision, edge_id, rel_type, from_revision, from_id, to_revision, to_id, provenance) VALUES (" +
    "'" + rev1 + "', 'e1', 'CALLS', '" + rev1 + "', 'ver:a', '" + rev1 + "', 'ver:b', 'compiler_resolved');"
  let ins_e2 =
    "INSERT INTO edges(revision, edge_id, rel_type, from_revision, from_id, to_revision, to_id, provenance) VALUES (" +
    "'" + rev1 + "', 'e2', 'CALLS', '" + rev1 + "', 'ver:a', '" + rev1 + "', 'ver:b', 'llm_inferred');"
  match expect_sqlite_ok(db, ins_e1, "insert compiler_resolved edge") {
    Ok(_) => ()
    Err(e) => return fail(e)
  }
  match expect_sqlite_ok(db, ins_e2, "insert llm_inferred edge") {
    Ok(_) => ()
    Err(e) => return fail(e)
  }
  let (qrc, cnt) = host_sqlite_query_int(
    db,
    "SELECT COUNT(*) FROM edges WHERE from_id='ver:a' AND to_id='ver:b';",
  )
  if qrc != 0 || cnt != 2 {
    return fail(
      "Expected 2 distinct provenance rows, got rc=" +
      qrc.to_string() +
      " count=" +
      cnt.to_string(),
    )
  }
  passed = passed + 1

  // 3. Cross-revision edge MUST fail
  let sql_xrev =
    "INSERT INTO edges(revision, edge_id, rel_type, from_revision, from_id, to_revision, to_id, provenance) VALUES (" +
    "'" + rev1 + "', 'e_xrev', 'CALLS', '" + rev1 + "', 'ver:a', '" + rev2 + "', 'ver:c', 'compiler_resolved');"
  match expect_sqlite_constraint(db, sql_xrev, "cross-revision edge reject") {
    Ok(_) => passed = passed + 1
    Err(e) => return fail(e)
  }

  // 4. Unqualified PROVES edge MUST fail
  let sql_proves =
    "INSERT INTO edges(revision, edge_id, rel_type, from_revision, from_id, to_revision, to_id, provenance) VALUES (" +
    "'" + rev1 + "', 'e_proves', 'PROVES', '" + rev1 + "', 'ver:a', '" + rev1 + "', 'ver:b', 'formal_evidence');"
  match expect_sqlite_constraint(db, sql_proves, "PROVES edge reject") {
    Ok(_) => passed = passed + 1
    Err(e) => return fail(e)
  }

  // 5. Merged confidence in edge properties MUST fail
  let sql_conf =
    "INSERT INTO edges(revision, edge_id, rel_type, from_revision, from_id, to_revision, to_id, provenance, properties_json) VALUES (" +
    "'" + rev1 + "', 'e_conf', 'DEPENDS_ON', '" + rev1 + "', 'ver:a', '" + rev1 + "', 'ver:b', 'llm_inferred', '{\"merged_confidence\": 0.9}');"
  match expect_sqlite_constraint(db, sql_conf, "merged_confidence reject") {
    Ok(_) => passed = passed + 1
    Err(e) => return fail(e)
  }

  // 6. Mutating provenance class on UPDATE MUST fail
  match expect_sqlite_constraint(
    db,
    "UPDATE edges SET provenance='compiler_resolved' WHERE edge_id='e2';",
    "provenance mutation reject",
  ) {
    Ok(_) => passed = passed + 1
    Err(e) => return fail(e)
  }

  // 7. Evidence immutability: no status upgrade (timeout -> passed)
  let ins_ev =
    "INSERT INTO evidence_records(evidence_id, candidate_id, closure_digest, obligation, specification_digest, method, toolchain_digest, result, receipt_digest, cacheable, record_json) VALUES (" +
    "'" + ev_id + "', 'cand:1', '" + cl_id + "', 'tests:auth', '" + spec_id + "', 'moon-test', '" + tc1 + "', 'timeout', '" + rcpt_id + "', 0, '{}');"
  match expect_sqlite_ok(db, ins_ev, "insert timeout evidence") {
    Ok(_) => ()
    Err(e) => return fail(e)
  }
  match expect_sqlite_constraint(
    db,
    "UPDATE evidence_records SET result='passed' WHERE evidence_id='" + ev_id + "';",
    "evidence status upgrade reject",
  ) {
    Ok(_) => passed = passed + 1
    Err(e) => return fail(e)
  }

  // 8. Evidence deletion MUST fail
  match expect_sqlite_constraint(
    db,
    "DELETE FROM evidence_records WHERE evidence_id='" + ev_id + "';",
    "evidence delete reject",
  ) {
    Ok(_) => passed = passed + 1
    Err(e) => return fail(e)
  }

  // 9. Superseding is allowed, un-superseding MUST fail
  match expect_sqlite_ok(
    db,
    "UPDATE evidence_records SET superseded=1, superseded_by='" + rev2 + "' WHERE evidence_id='" + ev_id + "';",
    "mark evidence superseded",
  ) {
    Ok(_) => ()
    Err(e) => return fail(e)
  }
  match expect_sqlite_constraint(
    db,
    "UPDATE evidence_records SET superseded=0 WHERE evidence_id='" + ev_id + "';",
    "un-supersede evidence reject",
  ) {
    Ok(_) => passed = passed + 1
    Err(e) => return fail(e)
  }

  // 10. D1: op_log append-only insert + UPDATE/DELETE rejection
  match expect_sqlite_ok(
    db,
    "INSERT INTO op_log(commit_rev, candidate_id, op_index, op_kind, op_json, created_at_unix_s) VALUES ('" +
    rev1 + "', 'cand:1', 0, 'Rename', '{\"old\":\"foo\",\"new\":\"bar\"}', 1000);",
    "insert op_log row",
  ) {
    Ok(_) => ()
    Err(e) => return fail(e)
  }
  match expect_sqlite_constraint(
    db,
    "UPDATE op_log SET op_kind='Tampered' WHERE seq=1;",
    "op_log UPDATE reject",
  ) {
    Ok(_) => ()
    Err(e) => return fail(e)
  }
  match expect_sqlite_constraint(
    db,
    "DELETE FROM op_log WHERE seq=1;",
    "op_log DELETE reject",
  ) {
    Ok(_) => passed = passed + 1
    Err(e) => return fail(e)
  }

  // 11. D2: logical_id_counters / logical_id_entries / logical_id_renames
  match expect_sqlite_ok(
    db,
    "INSERT INTO logical_id_counters(scope_key, next_seq) VALUES ('global', 1);",
    "insert logical_id_counters",
  ) {
    Ok(_) => ()
    Err(e) => return fail(e)
  }
  match expect_sqlite_constraint(
    db,
    "INSERT INTO logical_id_counters(scope_key, next_seq) VALUES ('bad', 0);",
    "logical_id_counters next_seq >= 1 check",
  ) {
    Ok(_) => ()
    Err(e) => return fail(e)
  }
  match expect_sqlite_ok(
    db,
    "INSERT INTO logical_id_entries(logical_id, package, kind, current_name, symbol_key, body_digest, interface_digest, updated_rev) VALUES ('def:auth/fn/bar#1', 'auth', 'fn', 'bar', 'fn:bar', 'body:sha256:" +
    hex_a + "', 'if:sha256:" + hex_d + "', '" + rev1 + "');",
    "insert logical_id_entries",
  ) {
    Ok(_) => ()
    Err(e) => return fail(e)
  }
  match expect_sqlite_ok(
    db,
    "INSERT INTO logical_id_renames(commit_rev, op_index, logical_id, package, old_name, new_name, created_at_unix_s) VALUES ('" +
    rev1 + "', 0, 'def:auth/fn/bar#1', 'auth', 'foo', 'bar', 1000);",
    "insert logical_id_renames",
  ) {
    Ok(_) => passed = passed + 1
    Err(e) => return fail(e)
  }

  // 12. D3: candidate_overlays nullable base_manifest_digest + plan/read_set + cancelled state + FK check
  match expect_sqlite_ok(
    db,
    "INSERT INTO candidate_overlays(candidate_id, base_manifest_digest, base_revision, toolchain_digest, status, created_at_unix_s, expires_at_unix_s, plan_json, ops_json, read_set_json, candidate_json) VALUES ('cand:d3-1', NULL, '" +
    rev1 + "', '" + tc1 + "', 'active', 1000, 2000, '{\"ops\":[]}', '[]', '[]', '{\"status\":\"proposed\"}');",
    "insert candidate_overlays with NULL base_manifest_digest",
  ) {
    Ok(_) => ()
    Err(e) => return fail(e)
  }
  match expect_sqlite_ok(
    db,
    "UPDATE candidate_overlays SET status='cancelled', cancelled_at_unix_s=1500, cancel_reason='user_abort' WHERE candidate_id='cand:d3-1';",
    "cancel candidate_overlays row",
  ) {
    Ok(_) => ()
    Err(e) => return fail(e)
  }
  match expect_sqlite_constraint(
    db,
    "INSERT INTO candidate_overlays(candidate_id, base_manifest_digest, base_revision, toolchain_digest, status, created_at_unix_s, expires_at_unix_s) VALUES ('cand:d3-bad-fk', 'man:sha256:" +
    hex_a + "', '" + rev1 + "', '" + tc1 + "', 'active', 1000, 2000);",
    "candidate_overlays non-null FK reject",
  ) {
    Ok(_) => passed = passed + 1
    Err(e) => return fail(e)
  }

  // 13. D3: evidence_cache table + CHECK constraint
  match expect_sqlite_ok(
    db,
    "INSERT INTO evidence_cache(cache_key, closure_digest, verdict, payload_json, updated_at_unix_s) VALUES ('sha256:" +
    hex_3 + "', '" + cl_id + "', 'passed', '{\"ok\":true}', 1000);",
    "insert evidence_cache row",
  ) {
    Ok(_) => ()
    Err(e) => return fail(e)
  }
  match expect_sqlite_constraint(
    db,
    "INSERT INTO evidence_cache(cache_key, closure_digest, verdict, payload_json, updated_at_unix_s) VALUES ('sha256:" +
    hex_a + "', '" + cl_id + "', 'passed', '{}', -1);",
    "evidence_cache negative timestamp reject",
  ) {
    Ok(_) => passed = passed + 1
    Err(e) => return fail(e)
  }

  // 14. D4: evidence_records HMAC columns + immutability preserved
  let ev_id2 = "ev:sha256:" + hex_a
  match expect_sqlite_ok(
    db,
    "INSERT INTO evidence_records(evidence_id, candidate_id, closure_digest, obligation, specification_digest, method, toolchain_digest, result, receipt_digest, cacheable, record_json, hmac_key_id, hmac_sha256_hex) VALUES ('" +
    ev_id2 + "', 'cand:1', '" + cl_id + "', 'tests:hmac', '" + spec_id + "', 'moon-test', '" + tc1 + "', 'passed', '" + rcpt_id + "', 1, '{}', 'key-v1', '" + hex_e + "');",
    "insert evidence_records with HMAC columns",
  ) {
    Ok(_) => passed = passed + 1
    Err(e) => return fail(e)
  }

  // 15. D4: evidence_events append-only insert + UPDATE/DELETE rejection
  match expect_sqlite_ok(
    db,
    "INSERT INTO evidence_events(candidate_id, revision, evidence_id, event_kind, payload_json, created_at_unix_s) VALUES ('cand:1', '" +
    rev1 + "', '" + ev_id2 + "', 'landed', '{\"ok\":true}', 1000);",
    "insert evidence_events row",
  ) {
    Ok(_) => ()
    Err(e) => return fail(e)
  }
  match expect_sqlite_constraint(
    db,
    "UPDATE evidence_events SET event_kind='tampered' WHERE event_id=1;",
    "evidence_events UPDATE reject",
  ) {
    Ok(_) => ()
    Err(e) => return fail(e)
  }
  match expect_sqlite_constraint(
    db,
    "DELETE FROM evidence_events WHERE event_id=1;",
    "evidence_events DELETE reject",
  ) {
    Ok(_) => passed = passed + 1
    Err(e) => return fail(e)
  }

  host_sqlite_close(db)
  Ok(passed)
}

///|
fn cmd_generate_ogs(args : Array[String]) -> Unit {
  let default_dir = find_default_schemas_dir()
  let mut source_path = join_path(
    default_dir,
    "moonbit-source-facts.v1.schema.json",
  )
  let mut output_path = ""
  let mut format = "yaml"

  let mut i = 2
  while i < args.length() {
    match args[i] {
      "--source" =>
        if i + 1 < args.length() {
          source_path = args[i + 1]
          i = i + 2
        } else {
          println("error: --source requires a path")
          @env.exit(2)
        }
      "--output" | "-o" =>
        if i + 1 < args.length() {
          output_path = args[i + 1]
          i = i + 2
        } else {
          println("error: --output requires a path")
          @env.exit(2)
        }
      "--format" =>
        if i + 1 < args.length() {
          format = args[i + 1]
          i = i + 2
        } else {
          println("error: --format requires 'yaml' or 'json'")
          @env.exit(2)
        }
      other => {
        println("error: unknown argument '" + other + "' for generate-ogs")
        @env.exit(2)
      }
    }
  }

  if format != "yaml" && format != "json" {
    println("error: unsupported --format '" + format + "' (expected 'yaml' or 'json')")
    @env.exit(2)
  }

  let source_schema = parse_json_file_or_die(source_path)
  let model = match @agentic_schemas.generate_ogs_model(source_schema) {
    Ok(m) => m
    Err(e) => {
      println("error: failed to generate OGS model: " + e)
      @env.exit(1)
      Json::null()
    }
  }

  let rendered = if format == "json" {
    model.stringify(indent=2) + "\n"
  } else {
    @agentic_schemas.ogs_yaml_header + @agentic_schemas.json_to_yaml(model)
  }

  let node_count = match model {
    Object(m) =>
      match m.get("nodes") {
        Some(Object(nm)) => nm.length()
        _ => 0
      }
    _ => 0
  }
  let rel_count = match model {
    Object(m) =>
      match m.get("relationships") {
        Some(Object(rm)) => rm.length()
        _ => 0
      }
    _ => 0
  }

  if output_path == "-" {
    println(rendered)
  } else {
    let target = if output_path.length() > 0 {
      output_path
    } else if format == "json" {
      join_path(default_dir, "moonbit-agentic.ogs.json")
    } else {
      join_path(default_dir, "moonbit-agentic.ogs.yaml")
    }
    @fs.write_string_to_file(target, rendered) catch {
      _ => {
        println("error: cannot write '" + target + "'")
        @env.exit(1)
      }
    }
    println(
      "Generated " +
      target +
      " (" +
      node_count.to_string() +
      " nodes, " +
      rel_count.to_string() +
      " relationship bindings)",
    )
  }
}

///|
///|
fn test_scip_proto3_lint() -> Result[(Int, String), String] {
  let mut passed = 0
  let valid_pb = @agentic_schemas.build_sample_scip_protobuf()
  match @agentic_schemas.lint_scip_protobuf(valid_pb) {
    Ok(summary) => {
      if summary.documents != 1 ||
        summary.occurrences != 2 ||
        summary.symbols != 1 ||
        summary.definitions != 1 {
        return Err("SCIP round-trip summary counts mismatch")
      }
      passed = passed + 1
    }
    Err(errs) => return Err("valid SCIP protobuf failed lint: " + errs.join("; "))
  }

  // Negative controls: malformed SCIP protobuf payloads must be rejected
  // 1. Empty payload
  match @agentic_schemas.lint_scip_protobuf(Bytes::from_array([])) {
    Err(_) => passed = passed + 1
    Ok(_) => return Err("empty SCIP protobuf should fail lint")
  }
  // 2. Truncated length-delimited frame
  match @agentic_schemas.lint_scip_protobuf(Bytes::from_array([b'\x0a', b'\x20', b'\x01'])) {
    Err(_) => passed = passed + 1
    Ok(_) => return Err("truncated SCIP protobuf should fail lint")
  }
  // 3. Invalid wire type (wire_type = 6)
  match @agentic_schemas.lint_scip_protobuf(Bytes::from_array([b'\x0e', b'\x00'])) {
    Err(_) => passed = passed + 1
    Ok(_) => return Err("invalid proto3 wire type should fail lint")
  }
  // 4. Document without Metadata
  match @agentic_schemas.lint_scip_protobuf(Bytes::from_array([b'\x12', b'\x02', b'\x0a', b'\x00'])) {
    Err(_) => passed = passed + 1
    Ok(_) => return Err("SCIP payload without Metadata should fail lint")
  }
  // 5. Symbol grammar negative control
  if !@agentic_schemas.is_valid_scip_symbol("bad-symbol") {
    passed = passed + 1
  } else {
    return Err("invalid SCIP symbol grammar should be rejected")
  }

  // Optional official `scip lint` CLI hook when installed on PATH
  let scip_cli_status = if host_is_native() {
    let tmp_path = "/tmp/selune-validate-all-scip.scip"
    let write_ok = try {
      @fs.write_bytes_to_file(tmp_path, valid_pb)
      true
    } catch {
      _ => false
    }
    if !write_ok {
      return Err("failed to write temporary SCIP protobuf file for scip lint check")
    }
    let (rc, out) = host_run_scip_lint(tmp_path)
    (@fs.remove_file(tmp_path) catch { _ => () })
    if rc == 0 {
      passed = passed + 1
      "passed"
    } else if rc == -2 {
      "absent"
    } else {
      return Err("official `scip lint` failed (exit " + rc.to_string() + "): " + out)
    }
  } else {
    "non-native"
  }
  Ok((passed, scip_cli_status))
}

///|
fn cmd_validate_scip(args : Array[String]) -> Unit {
  if args.length() < 3 {
    println("usage: validate-scip <file.scip>")
    @env.exit(2)
  }
  let file_path = args[2]
  let raw = @fs.read_file_to_bytes(file_path) catch {
    _ => {
      println("error: cannot read SCIP binary '" + file_path + "'")
      @env.exit(2)
      Bytes::from_array([])
    }
  }
  let summary = match @agentic_schemas.lint_scip_protobuf(raw) {
    Ok(s) => s
    Err(errs) => {
      println(
        "INVALID SCIP: '" +
        file_path +
        "' (" +
        errs.length().to_string() +
        " error(s)):",
      )
      for e in errs {
        println("  - " + e)
      }
      @env.exit(1)
      return
    }
  }
  let cli_note = if host_is_native() {
    let (rc, out) = host_run_scip_lint(file_path)
    if rc == 0 {
      "scip_cli=passed"
    } else if rc == -2 {
      "scip_cli=absent"
    } else {
      println("INVALID SCIP (official `scip lint` exit " + rc.to_string() + "): " + out)
      @env.exit(1)
      "scip_cli=failed"
    }
  } else {
    "scip_cli=non-native"
  }
  println(
    "OK: " +
    file_path +
    " valid Proto3 SCIP (tool=" +
    summary.tool_name +
    ", docs=" +
    summary.documents.to_string() +
    ", occs=" +
    summary.occurrences.to_string() +
    ", symbols=" +
    summary.symbols.to_string() +
    ", " +
    cli_note +
    ")",
  )
}

///|
fn cmd_validate_all(args : Array[String]) -> Unit {
  let mut schemas_dir = find_default_schemas_dir()
  let mut i = 2
  while i < args.length() {
    match args[i] {
      "--schemas-dir" =>
        if i + 1 < args.length() {
          schemas_dir = args[i + 1]
          i = i + 2
        } else {
          println("error: --schemas-dir requires a path")
          @env.exit(2)
        }
      other => {
        println("error: unknown argument '" + other + "' for validate-all")
        @env.exit(2)
      }
    }
  }

  let s_pass = match test_json_schemas(schemas_dir) {
    Ok(n) => n
    Err(e) => {
      println("FAIL [json_schemas]: " + e)
      @env.exit(1)
      0
    }
  }
  let o_pass = match test_ogs_validation(schemas_dir) {
    Ok(n) => n
    Err(e) => {
      println("FAIL [ogs_1_1_0]: " + e)
      @env.exit(1)
      0
    }
  }
  let d_pass = match test_sqlite_ddl(schemas_dir) {
    Ok(n) => n
    Err(e) => {
      println("FAIL [sqlite_ddl]: " + e)
      @env.exit(1)
      0
    }
  }
  let (scip_pass, scip_cli_status) = match test_scip_proto3_lint() {
    Ok(res) => res
    Err(e) => {
      println("FAIL [scip_proto3]: " + e)
      @env.exit(1)
      (0, "failed")
    }
  }

  println(
    "ALL SCHEMA & DDL CHECKS PASSED: json_schemas=" +
    s_pass.to_string() +
    ", ogs_1_1_0=" +
    o_pass.to_string() +
    ", sqlite_ddl=" +
    d_pass.to_string() +
    ", scip_proto3=" +
    scip_pass.to_string() +
    ", scip_cli=" +
    scip_cli_status,
  )
}

///|
fn cmd_validate_json(args : Array[String]) -> Unit {
  let mut file_path = ""
  let mut schema_path = ""
  let mut i = 2
  while i < args.length() {
    match args[i] {
      "--schema" =>
        if i + 1 < args.length() {
          schema_path = args[i + 1]
          i = i + 2
        } else {
          println("error: --schema requires a path")
          @env.exit(2)
        }
      other =>
        if file_path.length() == 0 && !other.has_prefix("-") {
          file_path = other
          i = i + 1
        } else {
          println("error: unexpected argument '" + other + "' for validate-json")
          @env.exit(2)
        }
    }
  }
  if file_path.length() == 0 || schema_path.length() == 0 {
    println("usage: validate-json <file> --schema <schema-file>")
    @env.exit(2)
  }
  let schema = parse_json_file_or_die(schema_path)
  let meta_errs = @agentic_schemas.check_schema(schema)
  if meta_errs.length() > 0 {
    println("Schema meta-validation failed for '" + schema_path + "':")
    for e in meta_errs {
      println("  - " + e)
    }
    @env.exit(1)
  }
  let doc = parse_json_file_or_die(file_path)
  let errs = @agentic_schemas.validate_schema(schema, doc)
  if errs.length() > 0 {
    println(
      "INVALID: '" +
      file_path +
      "' has " +
      errs.length().to_string() +
      " error(s) against '" +
      schema_path +
      "':",
    )
    for e in errs {
      println("  - " + e.format())
    }
    @env.exit(1)
  }
  println("OK: " + file_path + " valid against " + schema_path + " (0 errors)")
}

///|
fn cmd_validate_ogs(args : Array[String]) -> Unit {
  let default_dir = find_default_schemas_dir()
  let mut file_path = ""
  let mut ogs_schema_path = join_path(
    default_dir,
    "vendor/ogs-1.1.0.schema.json",
  )
  let mut i = 2
  while i < args.length() {
    match args[i] {
      "--ogs-schema" =>
        if i + 1 < args.length() {
          ogs_schema_path = args[i + 1]
          i = i + 2
        } else {
          println("error: --ogs-schema requires a path")
          @env.exit(2)
        }
      other =>
        if file_path.length() == 0 && !other.has_prefix("-") {
          file_path = other
          i = i + 1
        } else {
          println("error: unexpected argument '" + other + "' for validate-ogs")
          @env.exit(2)
        }
    }
  }
  if file_path.length() == 0 {
    println("usage: validate-ogs <file> [--ogs-schema <path>]")
    @env.exit(2)
  }
  let ogs_schema = parse_json_file_or_die(ogs_schema_path)
  let meta_errs = @agentic_schemas.check_schema(ogs_schema)
  if meta_errs.length() > 0 {
    println("OGS schema meta-validation failed:")
    for e in meta_errs {
      println("  - " + e)
    }
    @env.exit(1)
  }

  let raw = read_text_or_die(file_path)
  let doc = if file_path.has_suffix(".json") {
    @json.parse(raw, preserve_number_repr=true) catch {
      err => {
        println("error: invalid JSON in '" + file_path + "': " + err.to_string())
        @env.exit(1)
        Json::null()
      }
    }
  } else {
    match @agentic_schemas.parse_yaml(raw) {
      Ok(d) => d
      Err(e) => {
        println("error: invalid YAML in '" + file_path + "': " + e)
        @env.exit(1)
        Json::null()
      }
    }
  }

  let schema_errs = @agentic_schemas.validate_schema(ogs_schema, doc)
  let rule_errs = @agentic_schemas.validate_ogs_rules(doc)
  if schema_errs.length() > 0 || rule_errs.length() > 0 {
    println(
      "INVALID OGS: '" +
      file_path +
      "' (" +
      schema_errs.length().to_string() +
      " schema error(s), " +
      rule_errs.length().to_string() +
      " rule error(s)):",
    )
    for e in schema_errs {
      println("  [schema] " + e.format())
    }
    for e in rule_errs {
      println("  [rule] " + e)
    }
    @env.exit(1)
  }

  let node_count = match doc {
    Object(m) =>
      match m.get("nodes") {
        Some(Object(nm)) => nm.length()
        _ => 0
      }
    _ => 0
  }
  let rel_count = match doc {
    Object(m) =>
      match m.get("relationships") {
        Some(Object(rm)) => rm.length()
        _ => 0
      }
    _ => 0
  }
  println(
    "OK: " +
    file_path +
    " valid OGS 1.1.0 (" +
    node_count.to_string() +
    " nodes, " +
    rel_count.to_string() +
    " relationship bindings, 0 schema errors, 0 rule errors)",
  )
}

///|
fn print_usage() -> Unit {
  println("agentic-schemas — Pure MoonBit 1.0 RC1 Schema, OGS 1.1.0, SQLite DDL & SCIP CLI")
  println("Usage:")
  println("  generate-ogs [--source <path>] [--output <path>] [--format yaml|json]")
  println("  validate-all [--schemas-dir <path>]")
  println("  validate-json <file> --schema <schema-file>")
  println("  validate-ogs <file> [--ogs-schema <path>]")
  println("  validate-scip <file.scip>")
}

///|
fn main {
  let args = @env.args()
  if args.length() < 2 {
    print_usage()
    @env.exit(2)
  }
  match args[1] {
    "generate-ogs" => cmd_generate_ogs(args)
    "validate-all" => cmd_validate_all(args)
    "validate-json" => cmd_validate_json(args)
    "validate-ogs" => cmd_validate_ogs(args)
    "validate-scip" => cmd_validate_scip(args)
    "--help" | "-h" | "help" => print_usage()
    other => {
      println("error: unknown subcommand '" + other + "'")
      print_usage()
      @env.exit(2)
    }
  }
}
