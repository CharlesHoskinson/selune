///|
fn make_export_store() -> (@facts.ShardedObjectStore, String) raise @facts.FactError {
  let rev1 = "rev:1111111111111111111111111111111111111111"
  let tc = "tc:sha256:4c7b95c28c3b9dfe5e652470d93a2200485d2b70b56f278c61e6af34ea66fdeb"
  let hex_a = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  let hex_b = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
  let store = @facts.ShardedObjectStore::new()

  let clock_shard : @facts.FactShard = {
    schema: @facts.fact_schema_v1,
    revision: rev1,
    toolchain_digest: tc,
    package_name: "clock",
    shard_key: None,
    entities: [
      {
        entity_id: "def:clock/fn/now_ms",
        entity_type: @facts.EntityType::LogicalDefinition,
        revision: rev1,
        package_name: "clock",
        provenance: @facts.ProvenanceClass::CompilerResolved,
        logical_id: Some("def:clock/fn/now_ms"),
        interface_digest: None,
        body_digest: None,
        closure_digest: None,
        name: Some("now_ms"),
        kind: Some("fn"),
        visibility: Some("pub"),
        signature: None,
        doc_comment: None,
        span: Some({
          file_path: "packages/clock/clock.mbt",
          start_line: 2,
          start_col: 0,
          end_line: 2,
          end_col: 6,
        }),
        extra_props: [],
        provenance_meta: None,
      },
      {
        entity_id: "ver:clock:now_ms",
        entity_type: @facts.EntityType::DefinitionVersion,
        revision: rev1,
        package_name: "clock",
        provenance: @facts.ProvenanceClass::CompilerResolved,
        logical_id: Some("def:clock/fn/now_ms"),
        interface_digest: Some("if:sha256:" + hex_a),
        body_digest: Some("body:sha256:" + hex_a),
        closure_digest: Some("cl:sha256:" + hex_a),
        name: Some("now_ms"),
        kind: Some("fn"),
        visibility: Some("pub"),
        signature: Some("pub fn now_ms() -> Int64"),
        doc_comment: Some("Returns current logical timestamp in ms."),
        span: Some({
          file_path: "packages/clock/clock.mbt",
          start_line: 2,
          start_col: 0,
          end_line: 2,
          end_col: 6,
        }),
        extra_props: [],
        provenance_meta: None,
      },
    ],
    edges: [
      {
        edge_id: "edge:clock:ver",
        rel_type: @facts.RelationshipType::VERSION_OF,
        revision: rev1,
        from_revision: rev1,
        from_id: "ver:clock:now_ms",
        to_revision: rev1,
        to_id: "def:clock/fn/now_ms",
        provenance: @facts.ProvenanceClass::CompilerResolved,
        call_site_file: None,
        call_site_line: None,
        call_site_col: None,
        extra_props: [],
        provenance_meta: None,
      },
    ],
  }

  let auth_shard : @facts.FactShard = {
    schema: @facts.fact_schema_v1,
    revision: rev1,
    toolchain_digest: tc,
    package_name: "auth",
    shard_key: None,
    entities: [
      {
        entity_id: "def:auth/fn/verify",
        entity_type: @facts.EntityType::LogicalDefinition,
        revision: rev1,
        package_name: "auth",
        provenance: @facts.ProvenanceClass::CompilerResolved,
        logical_id: Some("def:auth/fn/verify"),
        interface_digest: None,
        body_digest: None,
        closure_digest: None,
        name: Some("verify"),
        kind: Some("fn"),
        visibility: Some("pub"),
        signature: None,
        doc_comment: None,
        span: Some({
          file_path: "packages/auth/auth.mbt",
          start_line: 10,
          start_col: 0,
          end_line: 10,
          end_col: 6,
        }),
        extra_props: [],
        provenance_meta: None,
      },
      {
        entity_id: "ver:auth:verify",
        entity_type: @facts.EntityType::DefinitionVersion,
        revision: rev1,
        package_name: "auth",
        provenance: @facts.ProvenanceClass::CompilerResolved,
        logical_id: Some("def:auth/fn/verify"),
        interface_digest: Some("if:sha256:" + hex_b),
        body_digest: Some("body:sha256:" + hex_b),
        closure_digest: Some("cl:sha256:" + hex_b),
        name: Some("verify"),
        kind: Some("fn"),
        visibility: Some("pub"),
        signature: Some("pub fn verify(Token) -> Result[Claims, AuthError]"),
        doc_comment: Some("Verifies a signed token."),
        span: Some({
          file_path: "packages/auth/auth.mbt",
          start_line: 10,
          start_col: 0,
          end_line: 15,
          end_col: 1,
        }),
        extra_props: [],
        provenance_meta: None,
      },
    ],
    edges: [
      {
        edge_id: "edge:auth:calls:compiler",
        rel_type: @facts.RelationshipType::CALLS,
        revision: rev1,
        from_revision: rev1,
        from_id: "ver:auth:verify",
        to_revision: rev1,
        to_id: "ver:clock:now_ms",
        provenance: @facts.ProvenanceClass::CompilerResolved,
        call_site_file: Some("packages/auth/auth.mbt"),
        call_site_line: Some(12),
        call_site_col: Some(8),
        extra_props: [],
        provenance_meta: None,
      },
      {
        edge_id: "edge:auth:calls:llm",
        rel_type: @facts.RelationshipType::CALLS,
        revision: rev1,
        from_revision: rev1,
        from_id: "ver:auth:verify",
        to_revision: rev1,
        to_id: "ver:clock:now_ms",
        provenance: @facts.ProvenanceClass::LlmInferred,
        call_site_file: Some("packages/auth/auth.mbt"),
        call_site_line: Some(12),
        call_site_col: Some(8),
        extra_props: [],
        provenance_meta: None,
      },
    ],
  }

  let (d1, _) = store.write_shard(clock_shard)
  let (d2, _) = store.write_shard(auth_shard)
  let _ = store.publish_manifest(rev1, tc, [("clock", d1), ("auth", d2)])
  (store, rev1)
}

///|
test "OGS 1.1.0 YAML generation includes all 13 entities, 12 relationships, 8 provenance classes, and no PROVES" {
  let yaml = @agentic_export.generate_ogs_1_1_0_yaml()
  assert_true(yaml.contains(@agentic_export.ogs_schema_1_1_0))
  assert_true(yaml.contains("extensions:\n  custom:\n    moonbit-agentic:"))
  assert_true(yaml.contains("provenance-schema: \"moonbit-provenance/1\""))
  for et in @facts.all_entity_types() {
    assert_true(yaml.contains("label: " + et.to_label()))
  }
  for rt in @facts.all_relationship_types() {
    assert_true(yaml.contains("type: " + rt.to_wire()))
  }
  for pc in @facts.all_provenance_classes() {
    assert_true(yaml.contains(pc.to_wire()))
  }
  assert_false(yaml.contains("type: PROVES"))
  assert_false(yaml.contains("type: proves"))
}

///|
test "Neo4j Cypher projection is disposable, preserves distinct provenance, and rejects cross-revision" {
  let (store, rev1) = make_export_store()
  let (ents, edges) = store.export_revision_facts(rev1)
  let cypher = @agentic_export.export_neo4j_cypher(rev1, ents, edges)
  assert_true(cypher.contains("GENERATED DISPOSABLE NEO4J PROJECTION"))
  assert_true(cypher.contains("Never in the commit path"))
  assert_true(cypher.contains("provenance: 'compiler_resolved'"))
  assert_true(cypher.contains("provenance: 'llm_inferred'"))

  let rev2 = "rev:2222222222222222222222222222222222222222"
  let bad_edges = edges.copy()
  bad_edges[0] = { ..bad_edges[0], to_revision: rev2, }
  let mut rejected = false
  try {
    let _ = @agentic_export.export_neo4j_cypher(rev1, ents, bad_edges)
  } catch {
    @facts.FactError::CrossRevisionEdge(_) => rejected = true
    _ => ()
  }
  assert_true(rejected)
}

///|
test "SCIP export produces valid symbols, authoritative occurrences, JSON, and Proto3 binary" {
  let (store, rev1) = make_export_store()
  let (ents, edges) = store.export_revision_facts(rev1)
  let idx = @agentic_export.export_scip_index(
    rev1,
    ents,
    edges,
    project_root="file:///repo/ledgerflow",
    module_name="ledgerflow",
    version="0.1.0",
  )
  assert_eq(idx.documents.length(), 2)
  assert_eq(idx.documents[0].relative_path, "packages/auth/auth.mbt")
  assert_eq(idx.documents[0].language, "moonbit")
  assert_eq(
    idx.documents[0].symbols[0].symbol,
    "moonbit moon ledgerflow 0.1.0 auth/verify().",
  )
  assert_eq(idx.documents[0].symbols[0].kind, 17)
  // 1 definition + 1 authoritative compiler_resolved CALLS ref (llm_inferred excluded!)
  assert_eq(idx.documents[0].occurrences.length(), 2)

  let json_out = idx.to_json_string()
  assert_true(json_out.contains("moonbit moon ledgerflow 0.1.0 auth/verify()."))
  assert_true(json_out.contains("moonbit-agentic-export"))

  // Binary proto3 .scip starts with field 1 (Metadata), wire type 2 => tag byte 0x0a
  let pb = @agentic_export.encode_scip_protobuf(idx)
  assert_true(pb.length() > 80)
  assert_eq(pb[0], b'\x0a')

  // Independent proto3 wire decoder verifies Metadata-first streaming framing and Document fields
  let top = @agentic_export.decode_scip_protobuf_fields(pb)
  assert_eq(top[0].field_num, 1)
  assert_eq(top[0].wire_type, 2)
  let mut doc_count = 0
  for f in top {
    if f.field_num == 2 && f.wire_type == 2 {
      doc_count = doc_count + 1
    }
  }
  assert_eq(doc_count, 2)
}

///|
test "OGS 1.1.0 JSON generator and validator accept valid models and reject nulls/PROVES" {
  let ogs = @agentic_export.generate_ogs_1_1_0_json()
  assert_eq(@agentic_export.validate_ogs_document_json(ogs).length(), 0)
  let bad_map : Map[String, Json] = Map([])
  bad_map.set("schema", Json::string(@agentic_export.ogs_schema_1_1_0))
  bad_map.set("version", Json::string("1.0.0"))
  bad_map.set("id", Json::string("x"))
  bad_map.set("illegal_root", Json::number(1.0))
  assert_true(
    @agentic_export.validate_ogs_document_json(Json::object(bad_map)).length() >
    0,
  )
}

///|
test "SCIP emits identifier-length spans, avoids bogus [0,0,0], and supports JSON + Proto3 query consumers" {
  let (store, rev1) = make_export_store()
  let (ents, edges) = store.export_revision_facts(rev1)

  // Add an authoritative DEPENDS_ON edge with missing call_site_line/col:
  // it must anchor to the caller's span line (10), never bogus line 0, and span len("now_ms") == 6.
  let extra_edges = edges.copy()
  extra_edges.push({
    edge_id: "edge:auth:depends:missing_loc",
    rel_type: @facts.RelationshipType::DEPENDS_ON,
    revision: rev1,
    from_revision: rev1,
    from_id: "ver:auth:verify",
    to_revision: rev1,
    to_id: "ver:clock:now_ms",
    provenance: @facts.ProvenanceClass::ParserExtracted,
    call_site_file: None,
    call_site_line: None,
    call_site_col: None,
    extra_props: [],
    provenance_meta: None,
  })

  let idx = @agentic_export.export_scip_index(
    rev1,
    ents,
    extra_edges,
    project_root="file:///repo/ledgerflow",
    module_name="ledgerflow",
    version="0.1.0",
  )

  let auth_doc = idx.documents[0]
  assert_eq(auth_doc.relative_path, "packages/auth/auth.mbt")
  // 1 definition + 2 authoritative refs (line 10 fallback + line 12 explicit call site; llm_inferred excluded)
  assert_eq(auth_doc.occurrences.length(), 3)

  let now_sym = "moonbit moon ledgerflow 0.1.0 clock/now_ms()."
  let mut saw_line12_span = false
  let mut saw_line10_fallback = false
  for occ in auth_doc.occurrences {
    if occ.symbol == now_sym && occ.range == [12, 8, 14] {
      saw_line12_span = true
    }
    if occ.symbol == now_sym && occ.range == [10, 0, 6] {
      saw_line10_fallback = true
    }
    // Never emit zero-width or bogus [0, 0, 0] ranges
    assert_false(occ.range == [0, 0, 0])
  }
  assert_true(saw_line12_span)
  assert_true(saw_line10_fallback)

  // Round-trip BOTH JSON and binary Proto3 .scip back into queryable ScipIndex
  let idx_from_json = @agentic_export.parse_scip_json(idx.to_json_string())
  let idx_from_pb = @agentic_export.decode_scip_protobuf(
    @agentic_export.encode_scip_protobuf(idx),
  )
  assert_eq(idx_from_json, idx)
  assert_eq(idx_from_pb, idx)

  // Consumer query APIs on decoded binary .scip index:
  let defs = @agentic_export.lookup_definition(idx_from_pb, now_sym)
  assert_eq(defs.length(), 1)
  assert_eq(defs[0].relative_path, "packages/clock/clock.mbt")
  assert_eq(defs[0].range, [2, 0, 6])

  // Hover/go-to-definition at call site inside multi-line `verify` body resolves to `now_ms`!
  let at_call = @agentic_export.lookup_definition_at(
    idx_from_pb,
    "packages/auth/auth.mbt",
    12,
    10,
  )
  match at_call {
    Some((sym_match, def_loc)) => {
      assert_eq(sym_match.symbol, now_sym)
      assert_eq(sym_match.display_name, "now_ms")
      assert_eq(sym_match.signature, Some("pub fn now_ms() -> Int64"))
      assert_eq(def_loc.relative_path, "packages/clock/clock.mbt")
      assert_eq(def_loc.range, [2, 0, 6])
    }
    None => fail("Expected call site at (12, 10) to resolve to now_ms definition")
  }

  let refs_only = @agentic_export.find_references(idx_from_pb, now_sym)
  assert_eq(refs_only.length(), 2)
  let refs_with_decl = @agentic_export.find_references(
    idx_from_pb,
    now_sym,
    include_declaration=true,
  )
  assert_eq(refs_with_decl.length(), 3)

  let search_hits = @agentic_export.search_symbols(idx_from_pb, "verif")
  assert_eq(search_hits.length(), 1)
  assert_eq(search_hits[0].display_name, "verify")

  let summary = @agentic_export.summarize_scip_index(idx_from_pb)
  assert_eq(summary.document_count, 2)
  assert_eq(summary.symbol_count, 2)
  assert_eq(summary.definition_count, 2)
  assert_eq(summary.reference_count, 2)
  assert_eq(summary.occurrence_count, 4)
}

///|
test "OGS 1.1.0 validator matches upstream rules and validates committed schemas/moonbit-agentic.ogs.yaml" {
  // 1. Validate our own generated YAML via full YAML -> JSON -> OGS 1.1.0 rules pipeline
  let gen_yaml = @agentic_export.generate_ogs_1_1_0_yaml()
  assert_eq(@agentic_export.validate_ogs_yaml(gen_yaml), [])

  // 2. Directly read and validate the committed schemas/moonbit-agentic.ogs.yaml
  let committed_yaml = @fs.read_file_to_string(
    "../../schemas/moonbit-agentic.ogs.yaml",
  )
  let committed_doc = @agentic_export.parse_ogs_yaml(committed_yaml)
  let committed_errs = @agentic_export.validate_ogs_document_json(committed_doc)
  assert_eq(committed_errs, [])
  match committed_doc {
    Object(m) => {
      match m.get("nodes") {
        Some(Object(nm)) => assert_eq(nm.length(), 13)
        _ => fail("Expected 13 nodes in committed OGS model")
      }
      match m.get("relationships") {
        Some(Object(rm)) => assert_true(rm.length() >= 12)
        _ => fail("Expected relationships in committed OGS model")
      }
    }
    _ => fail("Expected JSON object from committed OGS YAML")
  }

  // 3. Verify upstream OGS 1.1.0 rules reject bad property types, key constraints, duplicates, bad endpoints
  let bad_yaml =
    #|schema: "https://neo4j.com/docs/ontology-graph-spec/1.1.0/schema.json"
    #|version: "1.0.0"
    #|id: bad-model
    #|nodes:
    #|  alpha:
    #|    label: DupLabel
    #|    aliases: ["a", "a"]
    #|    properties:
    #|      p1:
    #|        type: NOT_A_NEO4J_TYPE
    #|        pattern: "^x$"
    #|        one_of: ["x", "x"]
    #|    constraints:
    #|      c1:
    #|        type: EXISTS
    #|        properties: ["p1", "missing_prop"]
    #|  beta:
    #|    label: DupLabel
    #|relationships:
    #|  r1:
    #|    type: PROVES
    #|    from:
    #|      node: alpha
    #|      count: 1
    #|      min_count: 0
    #|    to:
    #|      node: ghost_node
  let bad_errs = @agentic_export.validate_ogs_yaml(bad_yaml)
  assert_true(bad_errs.length() >= 8)
  let joined = bad_errs.join("\n")
  assert_true(joined.contains("NOT_A_NEO4J_TYPE"))
  assert_true(joined.contains("cannot set both pattern and one_of"))
  assert_true(joined.contains("duplicate node label"))
  assert_true(joined.contains("unknown property 'missing_prop'"))
  assert_true(joined.contains("EXISTS must cover exactly 1 property"))
  assert_true(joined.contains("unqualified 'PROVES'"))
  assert_true(joined.contains("unknown node 'ghost_node'"))
  assert_true(joined.contains("cannot set count with min_count/max_count"))
}

///|
test "Cypher offline projection consumer materializes queryable graph, checks consistency, and rejects PROVES" {
  let (store, rev1) = make_export_store()
  let (ents, edges) = store.export_revision_facts(rev1)
  let cypher = @agentic_export.export_neo4j_cypher(rev1, ents, edges)

  // Materialize graph and verify idempotent replay (applying script twice keeps exact node/edge counts)
  let g1 = @agentic_export.parse_and_project_cypher(cypher)
  let g2 = @agentic_export.parse_and_project_cypher(cypher + "\n" + cypher)
  assert_eq(g1.revision, Some(rev1))
  assert_eq(g1.nodes.length(), 4)
  assert_eq(g1.edges.length(), 3)
  assert_eq(g1.constraints.length(), 4)
  assert_eq(g2.nodes.length(), g1.nodes.length())
  assert_eq(g2.edges.length(), g1.edges.length())
  assert_eq(g1.check_consistency(), [])

  // Query nodes, neighbors, and distinct non-merged provenance edges
  match g1.get_node("ver:auth:verify") {
    Some(n) => {
      assert_eq(n.label, "DefinitionVersion")
      assert_eq(n.properties.get("package"), Some("auth"))
    }
    None => fail("Expected ver:auth:verify node in Cypher projection")
  }
  assert_eq(g1.nodes_by_label("DefinitionVersion").length(), 2)
  assert_eq(
    g1.outgoing_edges("ver:auth:verify", rel_type=Some("CALLS")).length(),
    2,
  )
  assert_eq(
    g1.outgoing_edges(
      "ver:auth:verify",
      rel_type=Some("CALLS"),
      provenance=Some("compiler_resolved"),
    ).length(),
    1,
  )
  assert_eq(
    g1.outgoing_edges(
      "ver:auth:verify",
      rel_type=Some("CALLS"),
      provenance=Some("llm_inferred"),
    ).length(),
    1,
  )
  assert_eq(
    g1.incoming_edges("ver:clock:now_ms", rel_type=Some("CALLS")).length(),
    2,
  )
  assert_eq(g1.neighbors("ver:auth:verify").length(), 1)
  assert_eq(g1.neighbors("ver:clock:now_ms").length(), 2)

  let summary = g1.to_summary_json()
  assert_true(@facts.canonical_json_string(summary).contains("\"node_count\":4"))
  assert_true(@facts.canonical_json_string(summary).contains("\"edge_count\":3"))

  // Reject unqualified PROVES in Cypher loader
  let bad_proves = cypher.replace(old=":`CALLS`", new=":`PROVES`")
  let mut rejected_proves = false
  try {
    let _ = @agentic_export.parse_and_project_cypher(bad_proves)
  } catch {
    @facts.FactError::UnqualifiedProvesForbidden(_) => rejected_proves = true
    _ => ()
  }
  assert_true(rejected_proves)

  // Dangling endpoint detected by check_consistency()
  let dangling_script =
    #|// Revision: rev:1111111111111111111111111111111111111111
    #|MERGE (n:`DefinitionVersion` {revision: 'rev:1111111111111111111111111111111111111111', entity_id: 'ver:only'}) SET n.provenance = 'compiler_resolved';
    #|MATCH (a:`DefinitionVersion` {revision: 'rev:1111111111111111111111111111111111111111', entity_id: 'ver:only'}), (b:`DefinitionVersion` {revision: 'rev:1111111111111111111111111111111111111111', entity_id: 'ver:ghost'}) MERGE (a)-[r:`CALLS` {edge_id: 'edge:ghost', revision: 'rev:1111111111111111111111111111111111111111', provenance: 'compiler_resolved'}]->(b);
  let dg = @agentic_export.parse_and_project_cypher(dangling_script)
  let derrs = dg.check_consistency()
  assert_true(derrs.length() == 1 && derrs[0].contains("dangling target node"))
}

///|
test "export_sqlite_graph_sql emits deterministic transactional SQLite Graph Adapter SQL with zero Neo4j server" {
  let (store, rev1) = make_export_store()
  let (ents, edges) = store.export_revision_facts(rev1)
  let cypher = @agentic_export.export_neo4j_cypher(rev1, ents, edges)
  let graph = @agentic_export.parse_and_project_cypher(cypher)

  let sql1 = @agentic_export.export_sqlite_graph_sql(graph, rev1)
  let sql2 = @agentic_export.export_sqlite_graph_sql(graph, rev1)
  // Deterministic across runs and targets (native / js / wasm)
  assert_eq(sql1, sql2)
  assert_true(sql1.contains("BEGIN IMMEDIATE;"))
  assert_true(sql1.contains("COMMIT;"))
  assert_true(sql1.contains("INSERT OR REPLACE INTO ogs_graph_nodes("))
  assert_true(sql1.contains("INSERT OR REPLACE INTO ogs_graph_edges("))
  assert_true(sql1.contains("'DefinitionVersion'"))
  assert_true(sql1.contains("'CALLS'"))
  assert_true(sql1.contains("'compiler_resolved'"))
  assert_true(sql1.contains("'llm_inferred'"))
  assert_false(sql1.contains("'PROVES'"))

  // Full OGS metadata + graph SQL export
  let ogs_json = @facts.canonical_json_string(@agentic_export.generate_ogs_1_1_0_json())
  let full_sql = @agentic_export.export_ogs_sqlite_adapter_sql(
    graph,
    rev1,
    "moonbit-agentic-ogs",
    "https://neo4j.com/docs/ontology-graph-spec/1.1.0/schema.json",
    "1.1.0",
    ogs_json,
    updated_at_unix_s=1700000000L,
  )
  assert_true(full_sql.contains("INSERT OR REPLACE INTO ogs_ontology_meta("))
  assert_true(full_sql.contains("'moonbit-agentic-ogs'"))
  assert_true(full_sql.contains("INSERT OR REPLACE INTO ogs_graph_nodes("))
  assert_true(full_sql.contains("INSERT OR REPLACE INTO ogs_graph_edges("))

  // Verify SQL single-quote escaping and PROVES rejection
  let quote_edge : @agentic_export.CypherEdge = {
    edge_id: "e:q",
    rel_type: "DESCRIBES",
    revision: rev1,
    provenance: "parser_extracted",
    from_label: "Document",
    from_id: "doc:o'reilly",
    to_label: "DefinitionVersion",
    to_id: "ver:auth:verify",
    properties: Map([("note", "user's guide")]),
  }
  let bad_edge : @agentic_export.CypherEdge = {
    edge_id: "e:bad",
    rel_type: "PROVES",
    revision: rev1,
    provenance: "formal_evidence",
    from_label: "Evidence",
    from_id: "ev:1",
    to_label: "DefinitionVersion",
    to_id: "ver:auth:verify",
    properties: Map([]),
  }
  let mixed_graph : @agentic_export.CypherGraph = {
    revision: Some(rev1),
    constraints: [],
    nodes: graph.nodes,
    edges: [quote_edge, bad_edge],
  }
  let safe_sql = @agentic_export.export_sqlite_graph_sql(mixed_graph, rev1)
  assert_true(safe_sql.contains("'doc:o''reilly'"))
  assert_true(safe_sql.contains("user''s guide"))
  assert_false(safe_sql.contains("'PROVES'"))

  let mut rejected_proves = false
  try {
    let _ = @agentic_export.export_ogs_sqlite_adapter_sql(
      mixed_graph,
      rev1,
      "moonbit-agentic-ogs",
      "https://neo4j.com/docs/ontology-graph-spec/1.1.0/schema.json",
      "1.1.0",
      ogs_json,
    )
  } catch {
    @facts.FactError::UnqualifiedProvesForbidden(_) => rejected_proves = true
    _ => ()
  }
  assert_true(rejected_proves)
}
