///|
/// Native end-to-end exporter self-test suite covering 100% of `libs/export/tools/test_exporters.py`:
/// 1. SQLite-backed revision snapshot read + Disposable Neo4j Cypher projection
///    (constraints, single-revision nodes, non-merged provenance edges, rejects PROVES).
/// 2. SCIP Index JSON + binary Protobuf (.scip) encoding verified via independent wire-format decoder.
/// 3. OGS 1.1.0 YAML + snapshot-embedded OGS 1.1.0 JSON export & fail-closed validation.

///|
fn assert_ok(cond : Bool, msg : String) -> Unit raise ExportCliError {
  if !cond {
    raise CliError("ASSERTION FAILED: " + msg)
  }
}

///|
fn bytes_to_str(b : Bytes) -> String {
  @utf8.decode_lossy(b)
}

///|
fn run_export_self_test() -> Unit raise ExportCliError {
  let rev1 = "rev:1111111111111111111111111111111111111111"
  let tc1 = "tc:sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  let hex_a = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  let hex_b = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
  let man_dig = "man:sha256:cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc"

  let td = match host_mkdtemp("mbt-export-test-") {
    Some(d) => d
    None => raise CliError("mkdtemp failed")
  }
  defer host_rm_rf(td)

  // Seed a real SQLite index.sqlite with clock + auth entities and dual-provenance edges
  let db_path = td + "/index.sqlite"
  let db = sql_open(db_path)
  assert_ok(db >= 0, "Failed to open SQLite test DB")
  defer sql_close(db)

  let ddl = "CREATE TABLE entities(revision TEXT, entity_id TEXT, entity_type TEXT, package TEXT, provenance TEXT, provenance_meta_json TEXT, properties_json TEXT); CREATE TABLE edges(revision TEXT, edge_id TEXT, rel_type TEXT, from_revision TEXT, from_id TEXT, to_revision TEXT, to_id TEXT, provenance TEXT, provenance_meta_json TEXT, properties_json TEXT);"
  assert_ok(sql_exec(db, ddl) == 0, "Failed to create test tables")

  let inserts = [
    "INSERT INTO entities VALUES ('\{rev1}','def:clock/fn/run','LogicalDefinition','clock','compiler_resolved',NULL,'{\"kind\":\"fn\",\"logical_id\":\"def:clock/fn/run\",\"name\":\"run\",\"package\":\"clock\",\"span\":{\"end_col\":3,\"end_line\":1,\"file_path\":\"packages/clock/lib.mbt\",\"start_col\":0,\"start_line\":1},\"visibility\":\"pub\"}')",
    "INSERT INTO entities VALUES ('\{rev1}','ver:clock:run:aaaaaaaa','DefinitionVersion','clock','compiler_resolved',NULL,'{\"body_digest\":\"body:sha256:\{hex_a}\",\"closure_digest\":\"cl:sha256:\{hex_a}\",\"doc_comment\":\"Run handler for clock.\",\"interface_digest\":\"if:sha256:\{hex_a}\",\"logical_id\":\"def:clock/fn/run\",\"package\":\"clock\",\"signature\":\"pub fn clock_run() -> Unit\",\"span\":{\"end_col\":1,\"end_line\":5,\"file_path\":\"packages/clock/lib.mbt\",\"start_col\":0,\"start_line\":1}}')",
    "INSERT INTO entities VALUES ('\{rev1}','def:auth/fn/run','LogicalDefinition','auth','compiler_resolved',NULL,'{\"kind\":\"fn\",\"logical_id\":\"def:auth/fn/run\",\"name\":\"run\",\"package\":\"auth\",\"span\":{\"end_col\":3,\"end_line\":1,\"file_path\":\"packages/auth/lib.mbt\",\"start_col\":0,\"start_line\":1},\"visibility\":\"pub\"}')",
    "INSERT INTO entities VALUES ('\{rev1}','ver:auth:run:bbbbbbbb','DefinitionVersion','auth','compiler_resolved',NULL,'{\"body_digest\":\"body:sha256:\{hex_b}\",\"closure_digest\":\"cl:sha256:\{hex_b}\",\"doc_comment\":\"Run handler for auth.\",\"interface_digest\":\"if:sha256:\{hex_b}\",\"logical_id\":\"def:auth/fn/run\",\"package\":\"auth\",\"signature\":\"pub fn auth_run() -> Unit\",\"span\":{\"end_col\":1,\"end_line\":5,\"file_path\":\"packages/auth/lib.mbt\",\"start_col\":0,\"start_line\":1}}')",
    "INSERT INTO edges VALUES ('\{rev1}','edge:clock:ver','VERSION_OF','\{rev1}','ver:clock:run:aaaaaaaa','\{rev1}','def:clock/fn/run','compiler_resolved',NULL,'{}')",
    "INSERT INTO edges VALUES ('\{rev1}','edge:auth:ver','VERSION_OF','\{rev1}','ver:auth:run:bbbbbbbb','\{rev1}','def:auth/fn/run','compiler_resolved',NULL,'{}')",
    "INSERT INTO edges VALUES ('\{rev1}','edge:auth:calls:compiler','CALLS','\{rev1}','ver:auth:run:bbbbbbbb','\{rev1}','ver:clock:run:aaaaaaaa','compiler_resolved',NULL,'{\"call_site_col\":4,\"call_site_file\":\"packages/auth/lib.mbt\",\"call_site_line\":3}')",
    "INSERT INTO edges VALUES ('\{rev1}','edge:auth:calls:llm','CALLS','\{rev1}','ver:auth:run:bbbbbbbb','\{rev1}','ver:clock:run:aaaaaaaa','llm_inferred','{\"model_id\":\"graphify-v1\",\"prompt_version\":\"p1\"}','{}')",
  ]
  for q in inserts {
    assert_ok(sql_exec(db, q) == 0, "Failed seed insert")
  }

  let snap = load_snapshot_from_sqlite(td, rev1)

  // 1. Neo4j Cypher projection (directly calling libs/export/cypher.mbt)
  let cypher = @exp.export_neo4j_cypher_from_snapshot(snap) catch {
    err => raise CliError("\{err}")
  }
  assert_ok(cypher.contains("GENERATED DISPOSABLE NEO4J PROJECTION"), "Missing disposable header")
  assert_ok(cypher.contains("Never in the commit path"), "Missing commit-path disclaimer")
  assert_ok(cypher.contains("CREATE CONSTRAINT"), "Missing CREATE CONSTRAINT")
  assert_ok(cypher.contains("CREATE INDEX entity_provenance_idx"), "Missing provenance index")
  assert_ok(cypher.contains("MERGE (n:`DefinitionVersion`"), "Missing DefinitionVersion MERGE")
  assert_ok(cypher.contains("provenance: 'compiler_resolved'"), "Missing compiler_resolved edge")
  assert_ok(cypher.contains("provenance: 'llm_inferred'"), "Missing llm_inferred edge")
  assert_ok(!cypher.contains("PROVES"), "PROVES must not appear in Cypher")

  let cypher_out = td + "/out.cypher"
  assert_ok(host_write_string(cypher_out, cypher), "Failed writing out.cypher")
  assert_ok(host_read_file_string(cypher_out) == Some(cypher), "Cypher roundtrip mismatch")

  // Reject unqualified PROVES in Neo4j exporter
  let bad_snap = @json.parse(
    @facts.canonical_json_string(snap).replace(old="\"rel_type\":\"CALLS\"", new="\"rel_type\":\"PROVES\""),
  ) catch { err => raise CliError("\{err}") }
  let mut proves_rejected = false
  try {
    let _ = @exp.export_neo4j_cypher_from_snapshot(bad_snap)
  } catch {
    _ => proves_rejected = true
  }
  assert_ok(proves_rejected, "Neo4j exporter should reject PROVES edge")

  // 2. SCIP JSON + Protobuf wire-format export (directly calling libs/export/scip.mbt)
  let idx = @exp.export_scip_index_from_snapshot(
    snap,
    project_root="file:///repo/ledgerflow",
    module_name="ledgerflow",
    version="0.1.0",
  ) catch { err => raise CliError("\{err}") }
  assert_ok(idx.metadata.tool_info.name == "moonbit-agentic-export", "SCIP tool_info.name mismatch")
  assert_ok(idx.metadata.text_document_encoding == 1, "SCIP encoding must be UTF8 (1)")
  assert_ok(idx.documents.length() == 2, "Expected 2 SCIP documents")
  assert_ok(idx.documents[0].relative_path == "packages/auth/lib.mbt", "doc[0] path mismatch")
  assert_ok(idx.documents[1].relative_path == "packages/clock/lib.mbt", "doc[1] path mismatch")

  let auth_doc = idx.documents[0]
  assert_ok(auth_doc.language == "moonbit", "SCIP language mismatch")
  assert_ok(
    auth_doc.symbols[0].symbol == "moonbit moon ledgerflow 0.1.0 auth/run().",
    "SCIP symbol string mismatch: " + auth_doc.symbols[0].symbol,
  )
  assert_ok(auth_doc.symbols[0].kind == 17, "Expected Function kind 17")
  assert_ok(auth_doc.occurrences.length() == 2, "Expected 1 def + 1 ref occurrence (llm_inferred excluded)")
  let r0 = auth_doc.occurrences[0].symbol_roles
  let r1 = auth_doc.occurrences[1].symbol_roles
  assert_ok(
    (r0 == @exp.scip_role_definition && r1 == @exp.scip_role_read_access) ||
    (r1 == @exp.scip_role_definition && r0 == @exp.scip_role_read_access),
    "Expected Definition + ReadAccess occurrence roles",
  )

  let scip_json_path = td + "/index.scip.json"
  let scip_pb_path = td + "/index.scip"
  assert_ok(host_write_string(scip_json_path, idx.to_json_string() + "\n"), "Write SCIP JSON failed")
  let pb_bytes = @exp.encode_scip_protobuf(idx)
  assert_ok(pb_bytes.length() > 100, "Encoded .scip protobuf unexpectedly short")
  assert_ok(host_write_bytes(scip_pb_path, pb_bytes), "Write SCIP .scip failed")
  let pb_read = match host_read_file_bytes(scip_pb_path) {
    Some(b) => b
    None => raise CliError("Failed reading back index.scip")
  }
  assert_ok(pb_read == pb_bytes, "Binary .scip roundtrip mismatch")

  // Independent proto3 wire decoder checks (matching test_exporters.py!)
  let top_fields = @exp.decode_scip_protobuf_fields(pb_read) catch { err => raise CliError("\{err}") }
  assert_ok(
    top_fields.length() == 3 && top_fields[0].field_num == 1 && top_fields[0].wire_type == 2,
    "Metadata must be field 1 (streaming requirement in scip.proto)",
  )
  match top_fields[0].value {
    LengthDelimited(meta_payload) => {
      let mf = @exp.decode_scip_protobuf_fields(meta_payload) catch { err => raise CliError("\{err}") }
      let mut found_root = false
      let mut found_utf8 = false
      for f in mf {
        if f.field_num == 3 {
          match f.value {
            LengthDelimited(b) => if bytes_to_str(b) == "file:///repo/ledgerflow" { found_root = true }
            _ => ()
          }
        } else if f.field_num == 4 {
          match f.value {
            Varint(v) => if v == 1L { found_utf8 = true }
            _ => ()
          }
        }
      }
      assert_ok(found_root, "Metadata field 3 project_root mismatch")
      assert_ok(found_utf8, "Metadata field 4 text_document_encoding != 1")
    }
    _ => raise CliError("Expected length-delimited Metadata")
  }
  match top_fields[1].value {
    LengthDelimited(doc0_payload) => {
      let df = @exp.decode_scip_protobuf_fields(doc0_payload) catch { err => raise CliError("\{err}") }
      let mut found_path = false
      let mut found_lang = false
      for f in df {
        if f.field_num == 1 {
          match f.value {
            LengthDelimited(b) => if bytes_to_str(b) == "packages/auth/lib.mbt" { found_path = true }
            _ => ()
          }
        } else if f.field_num == 4 {
          match f.value {
            LengthDelimited(b) => if bytes_to_str(b) == "moonbit" { found_lang = true }
            _ => ()
          }
        }
      }
      assert_ok(found_path, "Document[0] relative_path mismatch")
      assert_ok(found_lang, "Document[0] language mismatch")
    }
    _ => raise CliError("Expected length-delimited Document[0]")
  }

  // 3. OGS 1.1.0 YAML + snapshot-embedded JSON export & validation
  let ogs_yaml = @exp.generate_ogs_1_1_0_yaml()
  assert_ok(ogs_yaml.contains(@exp.ogs_schema_1_1_0), "OGS YAML missing schema URI")
  assert_ok(!ogs_yaml.contains("type: PROVES"), "OGS YAML must not contain PROVES")
  assert_ok(@exp.validate_ogs_yaml(ogs_yaml).length() == 0, "OGS generated YAML failed validation")
  let ogs_doc = @exp.build_ogs_document_with_snapshot(snap, tc1, man_dig) catch {
    err => raise CliError("\{err}")
  }
  assert_ok(@exp.validate_ogs_document_json(ogs_doc).length() == 0, "OGS snapshot doc failed validation")

  // 4. End-to-end consumer roundtrips: SCIP Proto3 decode + query, Cypher offline projection
  let decoded_scip = @exp.decode_scip_protobuf(pb_read) catch {
    err => raise CliError("\{err}")
  }
  let scip_summary = @exp.summarize_scip_index(decoded_scip)
  assert_ok(scip_summary.document_count == 2 && scip_summary.reference_count == 1, "Decoded SCIP summary mismatch")
  let call_def = @exp.lookup_definition_at(decoded_scip, "packages/auth/lib.mbt", 3, 5)
  assert_ok(call_def is Some(_), "Expected SCIP lookup_definition_at to resolve call site")
  let projected = @exp.parse_and_project_cypher(cypher) catch {
    err => raise CliError("\{err}")
  }
  assert_ok(projected.nodes.length() == 4 && projected.edges.length() == 4, "Cypher projection counts mismatch")
  assert_ok(projected.check_consistency().length() == 0, "Cypher projection consistency errors")

  println(
    "ALL EXPORTER TESTS PASSED (Neo4j Cypher projection + SCIP JSON & Proto3 wire-format binary + OGS 1.1.0 + Offline Consumers)",
  )
}
