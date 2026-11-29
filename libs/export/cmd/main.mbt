///|
/// Pure MoonBit 1.0 RC1 Native CLI for `hoskinson/agentic_export`.
/// Replaces `libs/export/tools/exporters.py` and `libs/export/tools/test_exporters.py`
/// by calling `libs/export/{ogs,scip,cypher}.mbt` directly.

///|
suberror ExportCliError {
  CliError(String)
}

///|
impl Show for ExportCliError with output(self, logger) {
  match self {
    CliError(m) => logger.write_string(m)
  }
}

///|
fn print_usage() -> Unit {
  println("Usage: export-cli <command> [options]")
  println("Commands:")
  println("  export-ogs [--output <path>] [--format yaml|json] [--store <dir> --revision <rev> --toolchain <tc> --manifest-digest <dig>]")
  println("  export-cypher|neo4j-cypher (--store <dir> --revision <rev> | --snapshot <file>) [--output <path>]")
  println("  export-scip|scip (--store <dir> --revision <rev> | --snapshot <file>) --output-json <path> [--output-pb <path>] [--project-root <uri>] [--module <name>] [--version <ver>]")
  println("  validate-ogs --input <json_file>")
  println("  self-test")
}

///|
fn load_snapshot_from_sqlite(
  store_dir : String,
  revision : String,
) -> Json raise ExportCliError {
  let db_path = store_dir + "/index.sqlite"
  let db = sql_open(db_path)
  if db < 0 {
    raise CliError("Failed to open SQLite store at \{db_path}")
  }
  defer sql_close(db)

  let ents : Array[Json] = []
  let st_e = sql_prepare(
    db,
    "SELECT entity_id, entity_type, revision, provenance, provenance_meta_json, properties_json FROM entities WHERE revision = ? ORDER BY entity_id, provenance",
  )
  if st_e < 0 {
    raise CliError("Failed preparing entities query on \{db_path}")
  }
  ignore(sql_bind_text(st_e, 1, revision))
  while sql_step(st_e) == 100 {
    let em : Map[String, Json] = Map([])
    em.set("entity_id", Json::string(sql_col_text(st_e, 0)))
    em.set("entity_type", Json::string(sql_col_text(st_e, 1)))
    em.set("revision", Json::string(sql_col_text(st_e, 2)))
    em.set("provenance", Json::string(sql_col_text(st_e, 3)))
    match sql_col_text_opt(st_e, 4) {
      Some(pm_raw) =>
        if pm_raw.length() > 0 {
          let pm = @json.parse(pm_raw) catch { _ => Json::null() }
          if pm != Json::null() {
            em.set("provenance_meta", pm)
          }
        }
      None => ()
    }
    let props = @json.parse(sql_col_text(st_e, 5)) catch { _ => Json::object(Map([])) }
    em.set("properties", props)
    ents.push(Json::object(em))
  }
  sql_finalize(st_e)

  let edges : Array[Json] = []
  let st_ed = sql_prepare(
    db,
    "SELECT edge_id, rel_type, revision, from_revision, from_id, to_revision, to_id, provenance, provenance_meta_json, properties_json FROM edges WHERE revision = ? ORDER BY edge_id, rel_type, provenance",
  )
  if st_ed < 0 {
    raise CliError("Failed preparing edges query on \{db_path}")
  }
  ignore(sql_bind_text(st_ed, 1, revision))
  while sql_step(st_ed) == 100 {
    let edm : Map[String, Json] = Map([])
    edm.set("edge_id", Json::string(sql_col_text(st_ed, 0)))
    edm.set("rel_type", Json::string(sql_col_text(st_ed, 1)))
    edm.set("revision", Json::string(sql_col_text(st_ed, 2)))
    edm.set("from_revision", Json::string(sql_col_text(st_ed, 3)))
    edm.set("from_id", Json::string(sql_col_text(st_ed, 4)))
    edm.set("to_revision", Json::string(sql_col_text(st_ed, 5)))
    edm.set("to_id", Json::string(sql_col_text(st_ed, 6)))
    edm.set("provenance", Json::string(sql_col_text(st_ed, 7)))
    match sql_col_text_opt(st_ed, 8) {
      Some(pm_raw) =>
        if pm_raw.length() > 0 {
          let pm = @json.parse(pm_raw) catch { _ => Json::null() }
          if pm != Json::null() {
            edm.set("provenance_meta", pm)
          }
        }
      None => ()
    }
    let props = @json.parse(sql_col_text(st_ed, 9)) catch { _ => Json::object(Map([])) }
    edm.set("properties", props)
    edges.push(Json::object(edm))
  }
  sql_finalize(st_ed)

  let snap : Map[String, Json] = Map([])
  snap.set("revision", Json::string(revision))
  snap.set("entities", Json::array(ents))
  snap.set("edges", Json::array(edges))
  Json::object(snap)
}

///|
fn load_snapshot_from_flags(flags : Map[String, String]) -> Json raise ExportCliError {
  match flags.get("--snapshot") {
    Some(sp) => {
      let raw = match host_read_file_string(sp) {
        Some(s) => s
        None => raise CliError("Cannot read snapshot file: \{sp}")
      }
      @json.parse(raw) catch { err => raise CliError("Invalid snapshot JSON: \{err}") }
    }
    None => {
      let store_dir = match flags.get("--store") {
        Some(s) => s
        None => raise CliError("Requires --store <dir> --revision <rev> or --snapshot <file>")
      }
      let rev = match flags.get("--revision") {
        Some(r) => r
        None => raise CliError("Requires --revision <rev>")
      }
      load_snapshot_from_sqlite(store_dir, rev)
    }
  }
}

///|
fn parse_args(args : Array[String]) -> (String, Map[String, String]) {
  let flags : Map[String, String] = Map([])
  let mut cmd = ""
  let mut i = 1
  while i < args.length() {
    let a = args[i]
    if a == "--help" || a == "-h" || a == "--require-jsonschema" {
      flags.set(a, "true")
      i = i + 1
    } else if a.has_prefix("--") && i + 1 < args.length() {
      flags.set(a, args[i + 1])
      i = i + 2
    } else if cmd.length() == 0 {
      cmd = a
      i = i + 1
    } else {
      i = i + 1
    }
  }
  (cmd, flags)
}

///|
fn run_export_cli(args : Array[String]) -> Int {
  if !host_is_native() {
    println("ERROR: export-cli requires the native target")
    return 1
  }
  let (cmd, flags) = parse_args(args)
  if cmd.length() == 0 || flags.contains("--help") || flags.contains("-h") {
    print_usage()
    return if cmd.length() == 0 { 1 } else { 0 }
  }

  try {
    match cmd {
      "self-test" => {
        run_export_self_test()
        0
      }
      "export-ogs" => {
        let fmt = flags.get("--format").unwrap_or("yaml")
        let content = if flags.contains("--store") || flags.contains("--snapshot") {
          let snap = load_snapshot_from_flags(flags)
          let tc = flags
            .get("--toolchain")
            .unwrap_or("tc:sha256:4c7b95c28c3b9dfe5e652470d93a2200485d2b70b56f278c61e6af34ea66fdeb")
          let md = flags
            .get("--manifest-digest")
            .unwrap_or("man:sha256:0000000000000000000000000000000000000000000000000000000000000000")
          let doc = @exp.build_ogs_document_with_snapshot(snap, tc, md) catch {
            err => raise CliError("\{err}")
          }
          @facts.canonical_json_string(doc) + "\n"
        } else if fmt == "json" {
          @facts.canonical_json_string(@exp.generate_ogs_1_1_0_json()) + "\n"
        } else {
          @exp.generate_ogs_1_1_0_yaml()
        }
        match flags.get("--output") {
          Some(out_p) => {
            if !host_write_string(out_p, content) {
              raise CliError("Failed writing OGS output to \{out_p}")
            }
            println("Wrote OGS 1.1.0 output to \{out_p} (\{content.length()} bytes)")
          }
          None => println(content)
        }
        0
      }
      "export-cypher" | "neo4j-cypher" => {
        let snap = load_snapshot_from_flags(flags)
        let cypher = @exp.export_neo4j_cypher_from_snapshot(snap) catch {
          err => raise CliError("\{err}")
        }
        match flags.get("--output") {
          Some(out_p) => {
            if !host_write_string(out_p, cypher) {
              raise CliError("Failed writing Cypher to \{out_p}")
            }
            println("Wrote disposable Neo4j Cypher projection to \{out_p} (\{cypher.length()} bytes)")
          }
          None => println(cypher)
        }
        0
      }
      "export-scip" | "scip" => {
        let snap = load_snapshot_from_flags(flags)
        let root_uri = flags.get("--project-root").unwrap_or("file:///workspace")
        let mod_name = flags.get("--module").unwrap_or("ledgerflow")
        let ver = flags.get("--version").unwrap_or("0.1.0")
        let idx = @exp.export_scip_index_from_snapshot(
          snap,
          project_root=root_uri,
          module_name=mod_name,
          version=ver,
        ) catch { err => raise CliError("\{err}") }
        let json_str = idx.to_json_string() + "\n"
        let msg = StringBuilder()
        match flags.get("--output-json") {
          Some(jp) => {
            if !host_write_string(jp, json_str) {
              raise CliError("Failed writing SCIP JSON to \{jp}")
            }
            msg.write_string("Wrote SCIP JSON to \{jp} (\{idx.documents.length()} docs)")
          }
          None => println(json_str)
        }
        match flags.get("--output-pb") {
          Some(pbp) => {
            let pb = @exp.encode_scip_protobuf(idx)
            if !host_write_bytes(pbp, pb) {
              raise CliError("Failed writing SCIP protobuf to \{pbp}")
            }
            if msg.to_string().length() > 0 {
              msg.write_string(" and ")
            }
            msg.write_string("SCIP protobuf to \{pbp} (\{pb.length()} bytes)")
          }
          None => ()
        }
        let m = msg.to_string()
        if m.length() > 0 {
          println(m)
        }
        0
      }
      "validate-ogs" => {
        let inp = match flags.get("--input") {
          Some(p) => p
          None => raise CliError("validate-ogs requires --input <file>")
        }
        let raw = match host_read_file_string(inp) {
          Some(s) => s
          None => raise CliError("Cannot read file: \{inp}")
        }
        let trimmed = raw.trim().to_owned()
        let doc = if inp.has_suffix(".json") || trimmed.has_prefix("{") {
          @json.parse(raw) catch { err => raise CliError("Invalid OGS JSON: \{err}") }
        } else {
          @exp.parse_ogs_yaml(raw) catch { err => raise CliError("Invalid OGS YAML: \{err}") }
        }
        let errs = @exp.validate_ogs_document_json(doc)
        let err_json : Array[Json] = []
        for e in errs {
          err_json.push(Json::string(e))
        }
        let (ncnt, rcnt) = match doc {
          Object(m) => {
            let n = match m.get("nodes") { Some(Object(nm)) => nm.length(); _ => 0 }
            let r = match m.get("relationships") { Some(Object(rm)) => rm.length(); _ => 0 }
            (n, r)
          }
          _ => (0, 0)
        }
        let out : Map[String, Json] = Map([])
        out.set("ok", Json::boolean(errs.length() == 0))
        out.set("input", Json::string(inp))
        out.set("error_count", Json::number(errs.length().to_double()))
        out.set("errors", Json::array(err_json))
        out.set("model_node_types", Json::number(ncnt.to_double()))
        out.set("model_relationship_types", Json::number(rcnt.to_double()))
        println(@facts.canonical_json_string(Json::object(out)))
        if errs.length() == 0 { 0 } else { 1 }
      }
      _ => raise CliError("Unknown command: '\{cmd}'")
    }
  } catch {
    err => {
      println("ERROR: \{err}")
      1
    }
  }
}

///|
fn main {
  let code = run_export_cli(@env.args())
  if code != 0 {
    host_exit(code)
  }
}
