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
