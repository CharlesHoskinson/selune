///|
/// Whitebox end-to-end tests for Selûne export producers and live CLI consumers:
/// 1. `build_scip_index` definition + authoritative reference occurrences (accurate identifier-length spans)
/// 2. `agentic scip-query` consumer on both `.scip.json` and binary Proto3 `.scip` indexes
/// 3. `agentic ogs-check` consumer validating `schemas/moonbit-agentic.ogs.yaml`, OGS JSON, and rejecting rule violations
/// 4. `agentic cypher-query` offline Cypher MERGE projection consumer (`--stats` and `--node`)

///|
fn make_scip_test_snapshot() -> Json {
  let rev1 = "rev:1111111111111111111111111111111111111111"
  let hex_a = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  let hex_b = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
  jobj([
    ("revision", jstr(rev1)),
    (
      "entities",
      jarr([
        jobj([
          ("entity_id", jstr("def:clock/fn/now_ms")),
          ("entity_type", jstr("LogicalDefinition")),
          ("revision", jstr(rev1)),
          ("provenance", jstr("compiler_resolved")),
          (
            "properties",
            jobj([
              ("logical_id", jstr("def:clock/fn/now_ms")),
              ("package", jstr("clock")),
              ("kind", jstr("fn")),
              ("name", jstr("now_ms")),
              ("visibility", jstr("pub")),
              (
                "span",
                jobj([
                  ("file_path", jstr("packages/clock/clock.mbt")),
                  ("start_line", jint(2)),
                  ("start_col", jint(7)),
                  ("end_line", jint(2)),
                  ("end_col", jint(13)),
                ]),
              ),
            ]),
          ),
        ]),
        jobj([
          ("entity_id", jstr("ver:clock:now_ms")),
          ("entity_type", jstr("DefinitionVersion")),
          ("revision", jstr(rev1)),
          ("provenance", jstr("compiler_resolved")),
          (
            "properties",
            jobj([
              ("logical_id", jstr("def:clock/fn/now_ms")),
              ("package", jstr("clock")),
              ("interface_digest", jstr("if:sha256:" + hex_a)),
              ("body_digest", jstr("body:sha256:" + hex_a)),
              ("closure_digest", jstr("cl:sha256:" + hex_a)),
              ("signature", jstr("pub fn now_ms() -> Int64")),
              ("doc_comment", jstr("Returns logical clock milliseconds.")),
              (
                "span",
                jobj([
                  ("file_path", jstr("packages/clock/clock.mbt")),
                  ("start_line", jint(2)),
                  ("start_col", jint(7)),
                  ("end_line", jint(2)),
                  ("end_col", jint(13)),
                ]),
              ),
            ]),
          ),
        ]),
        jobj([
          ("entity_id", jstr("def:auth/fn/verify")),
          ("entity_type", jstr("LogicalDefinition")),
          ("revision", jstr(rev1)),
          ("provenance", jstr("compiler_resolved")),
          (
            "properties",
            jobj([
              ("logical_id", jstr("def:auth/fn/verify")),
              ("package", jstr("auth")),
              ("kind", jstr("fn")),
              ("name", jstr("verify")),
              ("visibility", jstr("pub")),
              (
                "span",
                jobj([
                  ("file_path", jstr("packages/auth/auth.mbt")),
                  ("start_line", jint(10)),
                  ("start_col", jint(0)),
                  ("end_line", jint(15)),
                  ("end_col", jint(1)),
                ]),
              ),
            ]),
          ),
        ]),
        jobj([
          ("entity_id", jstr("ver:auth:verify")),
          ("entity_type", jstr("DefinitionVersion")),
          ("revision", jstr(rev1)),
          ("provenance", jstr("compiler_resolved")),
          (
            "properties",
            jobj([
              ("logical_id", jstr("def:auth/fn/verify")),
              ("package", jstr("auth")),
              ("interface_digest", jstr("if:sha256:" + hex_b)),
              ("body_digest", jstr("body:sha256:" + hex_b)),
              ("closure_digest", jstr("cl:sha256:" + hex_b)),
              ("signature", jstr("pub fn verify(Token) -> Result[Claims, AuthError]")),
              ("doc_comment", jstr("Verifies a signed token.")),
              (
                "span",
                jobj([
                  ("file_path", jstr("packages/auth/auth.mbt")),
                  ("start_line", jint(10)),
                  ("start_col", jint(0)),
                  ("end_line", jint(15)),
                  ("end_col", jint(1)),
                ]),
              ),
            ]),
          ),
        ]),
      ]),
    ),
    (
      "edges",
      jarr([
        // Authoritative compiler_resolved CALLS edge with explicit call site
        jobj([
          ("edge_id", jstr("edge:auth:calls:compiler")),
          ("rel_type", jstr("CALLS")),
          ("revision", jstr(rev1)),
          ("from_revision", jstr(rev1)),
          ("from_id", jstr("ver:auth:verify")),
          ("to_revision", jstr(rev1)),
          ("to_id", jstr("ver:clock:now_ms")),
          ("provenance", jstr("compiler_resolved")),
          (
            "properties",
            jobj([
              ("call_site_file", jstr("packages/auth/auth.mbt")),
              ("call_site_line", jint(12)),
              ("call_site_col", jint(8)),
            ]),
          ),
        ]),
        // Authoritative parser_extracted DEPENDS_ON using LogicalDefinition IDs without call_site_line/col
        jobj([
          ("edge_id", jstr("edge:auth:deps:logical")),
          ("rel_type", jstr("DEPENDS_ON")),
          ("revision", jstr(rev1)),
          ("from_revision", jstr(rev1)),
          ("from_id", jstr("def:auth/fn/verify")),
          ("to_revision", jstr(rev1)),
          ("to_id", jstr("def:clock/fn/now_ms")),
          ("provenance", jstr("parser_extracted")),
          ("properties", jobj([("is_direct", jbool(true))])),
        ]),
        // Non-authoritative llm_inferred guess must NEVER enter SCIP code references
        jobj([
          ("edge_id", jstr("edge:auth:calls:llm")),
          ("rel_type", jstr("CALLS")),
          ("revision", jstr(rev1)),
          ("from_revision", jstr(rev1)),
          ("from_id", jstr("ver:auth:verify")),
          ("to_revision", jstr(rev1)),
          ("to_id", jstr("ver:clock:now_ms")),
          ("provenance", jstr("llm_inferred")),
          (
            "properties",
            jobj([
              ("call_site_file", jstr("packages/auth/auth.mbt")),
              ("call_site_line", jint(14)),
              ("call_site_col", jint(2)),
            ]),
          ),
        ]),
      ]),
    ),
  ])
}

///|
test "CLI build_scip_index emits definition + authoritative reference occurrences and scip-query consumes JSON and binary .scip" {
  let snap = make_scip_test_snapshot()
  let scip_idx = build_scip_index(snap, "file:///repo/ledgerflow", "ledgerflow", "0.1.0")
  let (def_cnt, ref_cnt) = count_scip_occ_roles(scip_idx)
  assert_eq(def_cnt, 2)
  // Gap M3: Only the anchored CALLS edge (with call_site_line + call_site_col) emits a SCIP
  // reference; unanchored DEPENDS_ON (missing call_site_col) and llm_inferred are both skipped!
  assert_eq(ref_cnt, 1)

  let td = match mkdtemp(scratch_tmp_root(), "mbt-scip-query-") {
    Ok(d) => d
    Err(e) => abort("mkdtemp failed: \{e}")
  }
  defer ignore(rmtree(td))

  let json_path = path_join(td, "index.scip.json")
  let pb_path = path_join(td, "index.scip")
  assert_true(write_file_str_atomic(json_path, pretty_json(scip_idx)) is Ok(_))
  let pb_bytes = encode_scip_protobuf(scip_idx)
  assert_true(write_file_bytes_atomic(pb_path, pb_bytes) is Ok(_))

  let now_sym = "moonbit moon ledgerflow 0.1.0 clock/now_ms()."

  // Exercise scip-query on BOTH `.scip.json` and binary `.scip` via dispatch_cli!
  for idx_file in [json_path, pb_path] {
    let expected_fmt = if idx_file.has_suffix(".json") {
      "scip-json"
    } else {
      "scip-protobuf"
    }

    // 1. Summary mode
    let (c_sum, out_sum) = dispatch_cli(["--repo", td, "scip-query", "--index", idx_file])
    assert_eq(c_sum, 0)
    let j_sum = match parse_json_str(out_sum) {
      Ok(j) => j
      Err(e) => abort("invalid JSON: \{e}")
    }
    assert_eq(jget_str(j_sum, "format"), Some(expected_fmt))
    assert_eq(jget_int(j_sum, "document_count"), Some(2))
    assert_eq(jget_int(j_sum, "definition_count"), Some(2))
    assert_eq(jget_int(j_sum, "reference_count"), Some(1))

    // 2. Symbol mode (`--symbol`)
    let (c_sym, out_sym) = dispatch_cli([
      "--repo", td, "scip-query", "--index", idx_file, "--symbol", now_sym,
    ])
    assert_eq(c_sym, 0)
    let j_sym = match parse_json_str(out_sym) {
      Ok(j) => j
      Err(e) => abort("invalid JSON: \{e}")
    }
    assert_eq(jget_int(j_sym, "definition_count"), Some(1))
    assert_eq(jget_int(j_sym, "reference_count"), Some(1))
    let defs = jget_arr(j_sym, "definitions")
    assert_eq(jget_str(defs[0], "relative_path"), Some("packages/clock/clock.mbt"))

    // 3. Position go-to-definition (`--file --line --col`) inside multi-line `verify` body
    let (c_pos, out_pos) = dispatch_cli([
      "--repo", td, "scip-query", "--index", idx_file, "--file", "packages/auth/auth.mbt",
      "--line", "12", "--col", "10",
    ])
    assert_eq(c_pos, 0)
    let j_pos = match parse_json_str(out_pos) {
      Ok(j) => j
      Err(e) => abort("invalid JSON: \{e}")
    }
    let primary = jget(j_pos, "primary").unwrap_or(jnull())
    assert_eq(jget_str(primary, "symbol"), Some(now_sym))
    let p_defs = jget_arr(primary, "definitions")
    assert_eq(p_defs.length(), 1)
    assert_eq(jget_str(p_defs[0], "relative_path"), Some("packages/clock/clock.mbt"))
    // Verify identifier-length span [12, 8, 14] (len("now_ms") == 6), not 1-col or [0,0,0]!
    let occ_rng = jget_arr(primary, "occurrence_range")
    assert_eq(occ_rng.length(), 3)
    assert_eq(occ_rng[0], jint(12))
    assert_eq(occ_rng[1], jint(8))
    assert_eq(occ_rng[2], jint(14))

    // 4. Workspace symbol search (`--query`)
    let (c_q, out_q) = dispatch_cli([
      "--repo", td, "scip-query", "--index", idx_file, "--query", "verif",
    ])
    assert_eq(c_q, 0)
    let j_q = match parse_json_str(out_q) {
      Ok(j) => j
      Err(e) => abort("invalid JSON: \{e}")
    }
    assert_eq(jget_int(j_q, "count"), Some(1))
    let hits = jget_arr(j_q, "matches")
    assert_eq(jget_str(hits[0], "display_name"), Some("verify"))
  }
}

///|
test "CLI ogs-check validates committed schemas/moonbit-agentic.ogs.yaml and rejects invalid OGS 1.1.0 files" {
  let td = match mkdtemp(scratch_tmp_root(), "mbt-ogs-check-") {
    Ok(d) => d
    Err(e) => abort("mkdtemp failed: \{e}")
  }
  defer ignore(rmtree(td))

  // 1. Validate the committed canonical OGS 1.1.0 YAML directly via dispatch_cli
  let ogs_path = path_join(discover_platform_root(), "schemas/moonbit-agentic.ogs.yaml")
  let (code_ok, out_ok) = dispatch_cli(["--repo", td, "ogs-check", "--file", ogs_path])
  assert_eq(code_ok, 0)
  let j_ok = match parse_json_str(out_ok) {
    Ok(j) => j
    Err(e) => abort("invalid JSON: \{e}")
  }
  assert_eq(jget_bool(j_ok, "valid"), Some(true))
  assert_eq(jget_str(j_ok, "format"), Some("ogs-yaml"))
  assert_eq(jget_int(j_ok, "node_count"), Some(13))
  assert_true(jget_int(j_ok, "relationship_count").unwrap_or(0) >= 12)
  assert_eq(jget_int(j_ok, "error_count"), Some(0))

  // 2. Reject invalid OGS YAML (bad property type, EXISTS with 2 props, duplicate label, PROVES, unknown endpoint)
  let bad_path = path_join(td, "invalid.ogs.yaml")
  let bad_yaml =
    #|schema: "https://neo4j.com/docs/ontology-graph-spec/1.1.0/schema.json"
    #|version: "1.1.0"
    #|id: invalid-test
    #|nodes:
    #|  a:
    #|    label: SameLabel
    #|    properties:
    #|      p1:
    #|        type: FAKE_TYPE
    #|    constraints:
    #|      c1:
    #|        type: EXISTS
    #|        properties: ["p1", "p2"]
    #|  b:
    #|    label: SameLabel
    #|relationships:
    #|  r1:
    #|    type: PROVES
    #|    from:
    #|      node: a
    #|    to:
    #|      node: missing_node
  assert_true(write_file_str_atomic(bad_path, bad_yaml) is Ok(_))
  let (code_bad, out_bad) = dispatch_cli(["--repo", td, "ogs-check", "--file", bad_path])
  assert_eq(code_bad, 1)
  assert_true(out_bad.contains("FAKE_TYPE"))
  assert_true(out_bad.contains("PROVES"))
  assert_true(out_bad.contains("missing_node"))
}

///|
test "CLI cypher-query loads exported Cypher MERGE projection, answers --stats and --node, and rejects PROVES" {
  let td = match mkdtemp(scratch_tmp_root(), "mbt-cypher-query-") {
    Ok(d) => d
    Err(e) => abort("mkdtemp failed: \{e}")
  }
  defer ignore(rmtree(td))

  let rev1 = "rev:1111111111111111111111111111111111111111"
  let cypher_script =
    #|// GENERATED DISPOSABLE NEO4J PROJECTION — DO NOT TREAT AS AUTHORITATIVE
    #|// Revision: rev:1111111111111111111111111111111111111111
    #|
    #|CREATE CONSTRAINT def_ver_rev_key IF NOT EXISTS FOR (n:DefinitionVersion) REQUIRE (n.revision, n.entity_id) IS NODE KEY;
    #|CREATE INDEX entity_provenance_idx IF NOT EXISTS FOR (n:DefinitionVersion) ON (n.revision, n.provenance);
    #|
    #|MERGE (n:`DefinitionVersion` {revision: 'rev:1111111111111111111111111111111111111111', entity_id: 'ver:clock:now_ms'}) SET n.provenance = 'compiler_resolved', n.package = 'clock', n.signature = 'pub fn now_ms() -> Int64';
    #|MERGE (n:`DefinitionVersion` {revision: 'rev:1111111111111111111111111111111111111111', entity_id: 'ver:auth:verify'}) SET n.provenance = 'compiler_resolved', n.package = 'auth', n.signature = 'pub fn verify(Token) -> Result[Claims, AuthError]';
    #|
    #|MATCH (a:`DefinitionVersion` {revision: 'rev:1111111111111111111111111111111111111111', entity_id: 'ver:auth:verify'}), (b:`DefinitionVersion` {revision: 'rev:1111111111111111111111111111111111111111', entity_id: 'ver:clock:now_ms'}) MERGE (a)-[r:`CALLS` {edge_id: 'edge:1', revision: 'rev:1111111111111111111111111111111111111111', provenance: 'compiler_resolved'}]->(b) SET r.`call_site_file` = 'packages/auth/auth.mbt', r.`call_site_line` = 12, r.`call_site_col` = 8;
    #|MATCH (a:`DefinitionVersion` {revision: 'rev:1111111111111111111111111111111111111111', entity_id: 'ver:auth:verify'}), (b:`DefinitionVersion` {revision: 'rev:1111111111111111111111111111111111111111', entity_id: 'ver:clock:now_ms'}) MERGE (a)-[r:`CALLS` {edge_id: 'edge:2', revision: 'rev:1111111111111111111111111111111111111111', provenance: 'llm_inferred'}]->(b);
  let cypher_path = path_join(td, "projection.cypher")
  assert_true(write_file_str_atomic(cypher_path, cypher_script) is Ok(_))

  // 1. `--stats`
  let (c_st, out_st) = dispatch_cli([
    "--repo", td, "cypher-query", "--file", cypher_path, "--stats",
  ])
  assert_eq(c_st, 0)
  let j_st = match parse_json_str(out_st) {
    Ok(j) => j
    Err(e) => abort("invalid JSON: \{e}")
  }
  assert_eq(jget_str(j_st, "revision"), Some(rev1))
  assert_eq(jget_int(j_st, "node_count"), Some(2))
  assert_eq(jget_int(j_st, "edge_count"), Some(2))
  assert_eq(jget_int(j_st, "constraint_count"), Some(1))
  assert_eq(jget_int(j_st, "index_count"), Some(1))
  assert_eq(jget_arr(j_st, "consistency_errors").length(), 0)
  let provs = jget(j_st, "provenance_counts").unwrap_or(jobj([]))
  assert_eq(jget_int(provs, "compiler_resolved"), Some(1))
  assert_eq(jget_int(provs, "llm_inferred"), Some(1))

  // 2. `--node <id>`
  let (c_nd, out_nd) = dispatch_cli([
    "--repo", td, "cypher-query", "--file", cypher_path, "--node", "ver:auth:verify",
  ])
  assert_eq(c_nd, 0)
  let j_nd = match parse_json_str(out_nd) {
    Ok(j) => j
    Err(e) => abort("invalid JSON: \{e}")
  }
  assert_eq(jget_arr(j_nd, "outgoing_edges").length(), 2)
  assert_eq(jget_arr(j_nd, "incoming_edges").length(), 0)
  let nbs = jget_arr(j_nd, "neighbors")
  assert_eq(nbs.length(), 1)
  assert_eq(jget_str(nbs[0], "entity_id"), Some("ver:clock:now_ms"))

  // 3. Reject unqualified PROVES in Cypher projection
  let bad_cypher_path = path_join(td, "bad_proves.cypher")
  let bad_cypher = str_replace_all(cypher_script, ":`CALLS`", ":`PROVES`")
  assert_true(write_file_str_atomic(bad_cypher_path, bad_cypher) is Ok(_))
  let (c_bad, out_bad) = dispatch_cli([
    "--repo", td, "cypher-query", "--file", bad_cypher_path, "--stats",
  ])
  assert_eq(c_bad, 1)
  assert_true(out_bad.contains("PROVES"))
}

///|
test "Gap M3: CLI SCIP exporter requires call_site_line + call_site_col, skips unanchored edges, and facts records exact call columns" {
  let rev1 = "rev:2222222222222222222222222222222222222222"
  let snap = jobj([
    ("revision", jstr(rev1)),
    (
      "entities",
      jarr([
        jobj([
          ("entity_id", jstr("ver:pkg:target_fn")),
          ("entity_type", jstr("DefinitionVersion")),
          ("revision", jstr(rev1)),
          ("provenance", jstr("compiler_resolved")),
          (
            "properties",
            jobj([
              ("logical_id", jstr("def:pkg/fn/target_fn")),
              ("name", jstr("target_fn")),
              ("package", jstr("pkg")),
              ("kind", jstr("fn")),
              ("signature", jstr("pub fn target_fn() -> Int")),
              (
                "span",
                jobj([
                  ("file_path", jstr("pkg/target.mbt")),
                  ("start_line", jint(1)),
                  ("start_col", jint(0)),
                  ("end_line", jint(3)),
                  ("end_col", jint(1)),
                ]),
              ),
            ]),
          ),
        ]),
        jobj([
          ("entity_id", jstr("ver:pkg:caller_fn")),
          ("entity_type", jstr("DefinitionVersion")),
          ("revision", jstr(rev1)),
          ("provenance", jstr("compiler_resolved")),
          (
            "properties",
            jobj([
              ("logical_id", jstr("def:pkg/fn/caller_fn")),
              ("name", jstr("caller_fn")),
              ("package", jstr("pkg")),
              ("kind", jstr("fn")),
              ("signature", jstr("pub fn caller_fn() -> Int")),
              (
                "span",
                jobj([
                  ("file_path", jstr("pkg/caller.mbt")),
                  ("start_line", jint(10)),
                  ("start_col", jint(0)),
                  ("end_line", jint(15)),
                  ("end_col", jint(1)),
                ]),
              ),
            ]),
          ),
        ]),
      ]),
    ),
    (
      "edges",
      jarr([
        // (a) Anchored CALLS edge with call_site_line=12, call_site_col=14 -> must emit [12, 14, 23]
        jobj([
          ("edge_id", jstr("edge:anchored")),
          ("rel_type", jstr("CALLS")),
          ("revision", jstr(rev1)),
          ("from_revision", jstr(rev1)),
          ("from_id", jstr("ver:pkg:caller_fn")),
          ("to_revision", jstr(rev1)),
          ("to_id", jstr("ver:pkg:target_fn")),
          ("provenance", jstr("parser_extracted")),
          (
            "properties",
            jobj([
              ("call_site_file", jstr("pkg/caller.mbt")),
              ("call_site_line", jint(12)),
              ("call_site_col", jint(14)),
            ]),
          ),
        ]),
        // (b1) Unanchored edge with call_site_line ONLY (missing call_site_col) -> MUST be skipped!
        jobj([
          ("edge_id", jstr("edge:missing_col")),
          ("rel_type", jstr("CALLS")),
          ("revision", jstr(rev1)),
          ("from_revision", jstr(rev1)),
          ("from_id", jstr("ver:pkg:caller_fn")),
          ("to_revision", jstr(rev1)),
          ("to_id", jstr("ver:pkg:target_fn")),
          ("provenance", jstr("parser_extracted")),
          (
            "properties",
            jobj([
              ("call_site_file", jstr("pkg/caller.mbt")),
              ("call_site_line", jint(13)),
            ]),
          ),
        ]),
        // (b2) Unanchored edge missing BOTH line and col -> MUST be skipped!
        jobj([
          ("edge_id", jstr("edge:missing_both")),
          ("rel_type", jstr("DEPENDS_ON")),
          ("revision", jstr(rev1)),
          ("from_revision", jstr(rev1)),
          ("from_id", jstr("ver:pkg:caller_fn")),
          ("to_revision", jstr(rev1)),
          ("to_id", jstr("ver:pkg:target_fn")),
          ("provenance", jstr("compiler_resolved")),
          ("properties", jobj([("is_direct", jbool(true))])),
        ]),
      ]),
    ),
  ])

  let scip_idx = build_scip_index(snap, "file:///repo/m3", "m3", "0.1.0")
  let (def_cnt, ref_cnt) = count_scip_occ_roles(scip_idx)
  assert_eq(def_cnt, 2)
  assert_eq(ref_cnt, 1)

  // Verify the single emitted reference occurrence has EXACT range [12, 14, 23] (len("target_fn") == 9)
  // and ZERO col-0 fallback ranges!
  let mut found_ref = false
  for doc in jget_arr(scip_idx, "documents") {
    if jget_str(doc, "relative_path") == Some("pkg/caller.mbt") {
      for occ in jget_arr(doc, "occurrences") {
        let roles = jget_int(occ, "symbol_roles").unwrap_or(0)
        if (roles & 8) != 0 {
          found_ref = true
          let rng = jget_arr(occ, "range")
          assert_eq(rng, [jint(12), jint(14), jint(23)])
        }
      }
    }
  }
  assert_true(found_ref)

  // Also verify `find_call_site_in_body` computes exact target-name columns for qualified & local calls
  // while ignoring comments and strings!
  let sample_body =
    #|{
    #|  // ignore @clock.now_ms() and helper(1) in comment
    #|  let s = "ignore @clock.now_ms() and helper(2) in string"
    #|  let a = @clock.now_ms()
    #|  let b = helper(a)
    #|}
  // Line 10 is `{`, line 13 is `  let a = @clock.now_ms()` -> `now_ms` starts at col 17!
  assert_eq(
    find_call_site_in_body(sample_body, 10, 20, Some("clock"), "now_ms"),
    Some((13, 17)),
  )
  // Line 14 is `  let b = helper(a)` -> `helper` starts at col 10!
  assert_eq(
    find_call_site_in_body(sample_body, 10, 20, None, "helper"),
    Some((14, 10)),
  )
}
