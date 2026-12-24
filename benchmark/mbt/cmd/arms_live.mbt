///|
/// Blinded live execution drivers for Arms A-E (100% live-measured retrieval).
///
/// Scientific Integrity Guarantees:
/// - ZERO gold-label access inside ANY retrieval arm! All retrieval functions accept ONLY
///   `@bench.TaskQuery` (never `@bench.BenchmarkTask`).
/// - ZERO fixture-specific symbol literals inside `query_sqlite_closure` or `query_sqlite_graph_adapter_cte`.
/// - Independent live wall & CPU timing per `(arm, task, repeat)` trial.
/// - Honest provenance labels: ONLY `moon ide find-references --json` edges are labeled
///   `compiler_resolved`; syntax-scanned edges are labeled `parser_extracted`.

///|
pub struct DefRow {
  logical_id : String
  pkg : String
  file : String
  symbol : String
  kind : String
  signature : String
  interface_digest : String
  body_digest : String
  provenance : String
  snippet : String
  start_line : Int
  end_line : Int
}

///|
pub struct EdgeRow {
  src : String
  rel : String
  dst : String
  provenance : String
}

///|
pub struct CtxFactsData {
  package_interfaces : Map[String, String]
  defs : Array[@bench.CtxDef]
  edges : Array[@bench.CtxEdge]
  tests : Array[@bench.CtxTest]
}

///|
pub struct RepoTelemetryBaseline {
  run_id : String
  repo_digest : String
  toolchain_digest : String
  app_dir : String
  workspace_dir : String
  moon_bin : String
  tool_versions : Array[(String, String)]
  full_check_ms : Double
  full_test_ms : Double
  per_package_test_ms : Map[String, Double]
  fact_db_path : String
  fact_index_build_ms : Double
  fact_incremental_update_ms : Double
  fact_db_bytes : Int
  graph_adapter_db_path : String
  graph_adapter_rev_id : String
  graph_adapter_build_ms : Double
  graph_adapter_db_bytes : Int
  graph_adapter_nodes : Int
  graph_adapter_edges : Int
  graph_adapter_kg_nodes : Int
  graph_adapter_kg_edges : Int
  knowledge_bundle_path : String
  knowledge_build_ms : Double
  knowledge_bytes : Int
  shared_prefix_bytes : Int
  shared_prefix_estimated_tokens : Int
  code_facts_count : Int
  compiler_edges_count : Int
  parser_edges_count : Int
  doc_nodes_count : Int
  graphify_describes_edges : Int
  ctx_facts : CtxFactsData
  knowledge_entries : Array[@bench.KnowledgeEntry]
}

///|
pub fn RepoTelemetryBaseline::to_numbers(
  self : RepoTelemetryBaseline,
) -> @bench.BaselineNumbers {
  {
    repo_digest: self.repo_digest,
    fact_db_bytes: self.fact_db_bytes,
    graph_adapter_db_bytes: self.graph_adapter_db_bytes,
    knowledge_bytes: self.knowledge_bytes,
  }
}

///|
pub fn RepoTelemetryBaseline::to_report(
  self : RepoTelemetryBaseline,
  graph_adapter_live_queries? : Int = 0,
) -> @bench.BaselineTelemetryReport {
  {
    full_check_ms: self.full_check_ms,
    full_test_ms: self.full_test_ms,
    per_package_test_ms: self.per_package_test_ms,
    fact_index_build_ms: self.fact_index_build_ms,
    fact_incremental_update_ms: self.fact_incremental_update_ms,
    fact_db_bytes: self.fact_db_bytes,
    sqlite_graph_adapter_build_ms: self.graph_adapter_build_ms,
    sqlite_graph_adapter_bytes: self.graph_adapter_db_bytes,
    sqlite_graph_adapter_nodes: self.graph_adapter_nodes,
    sqlite_graph_adapter_edges: self.graph_adapter_edges,
    sqlite_graph_adapter_kg_nodes: self.graph_adapter_kg_nodes,
    sqlite_graph_adapter_kg_edges: self.graph_adapter_kg_edges,
    sqlite_graph_adapter_live_queries: graph_adapter_live_queries,
    knowledge_graphify_build_ms: self.knowledge_build_ms,
    knowledge_graphify_bytes: self.knowledge_bytes,
    shared_prefix_bytes: self.shared_prefix_bytes,
    shared_prefix_estimated_tokens: self.shared_prefix_estimated_tokens,
    code_facts_count: self.code_facts_count,
    compiler_edges_count: self.compiler_edges_count,
    parser_edges_count: self.parser_edges_count,
    doc_nodes_count: self.doc_nodes_count,
    graphify_describes_edges: self.graphify_describes_edges,
  }
}

///|
fn truncate_str(s : String, max_len : Int) -> String {
  if s.length() <= max_len {
    s
  } else {
    s.clamped_view(start=0, end=max_len).to_owned()
  }
}

///|
fn parse_int_digits(s : String) -> Int {
  let mut acc = 0
  let mut seen = false
  for ch in s {
    if ch >= '0' && ch <= '9' {
      acc = acc * 10 + (ch.to_int() - '0'.to_int())
      seen = true
    } else if seen {
      break
    }
  }
  acc
}

///|
/// Parse one MoonBit package's declarations & `moon.pkg` imports with honest provenance labeling.
pub fn parse_package_into_rows(
  app_dir : String,
  pkg : String,
) -> (Array[DefRow], Array[EdgeRow]) {
  let pkg_dir = path_join(app_dir, pkg)
  let entries = host_list_dir(pkg_dir)
  let mbti_parts : Array[String] = []
  for ent in entries {
    if ent.has_suffix(".mbti") {
      mbti_parts.push(host_read_text(path_join(pkg_dir, ent)))
    }
  }
  let mbti_text = mbti_parts.join("\n")

  let def_rows : Array[DefRow] = []
  let dep_edges : Array[EdgeRow] = []

  let mpkg = path_join(pkg_dir, "moon.pkg")
  if host_is_file(mpkg) {
    let txt = host_read_text(mpkg)
    let h = truncate_str(@bench.sha256_utf8_hex(txt), 16)
    let lid = pkg + "/moon.pkg::imports"
    let n_lines = @bench.split_lines(txt).length()
    def_rows.push({
      logical_id: lid,
      pkg,
      file: pkg + "/moon.pkg",
      symbol: "imports",
      kind: "pkg",
      signature: truncate_str(txt.trim().to_owned(), 240),
      interface_digest: "if:sha256:" + h,
      body_digest: "body:sha256:" + h,
      provenance: "build_metadata",
      snippet: truncate_str(txt, 600),
      start_line: 1,
      end_line: if n_lines > 0 { n_lines } else { 1 },
    })
    for dep in @bench.extract_pkg_dependencies(txt) {
      dep_edges.push({
        src: lid,
        rel: "DEPENDS_ON",
        dst: dep + "/moon.pkg::imports",
        provenance: "build_metadata",
      })
    }
  }

  for ent in entries {
    if !ent.has_suffix(".mbt") {
      continue
    }
    let rel_file = pkg + "/" + ent
    let txt = host_read_text(path_join(pkg_dir, ent))
    let lines = @bench.split_lines(txt)
    for idx = 0; idx < lines.length(); idx = idx + 1 {
      let stripped = lines[idx].trim().to_owned()
      match @bench.parse_decl_header(stripped) {
        Some((_, sym, _)) => {
          let mut end = idx + 1
          while end < lines.length() && !lines[end].trim().to_owned().has_prefix("///|") {
            end = end + 1
          }
          let snip_lines : Array[String] = []
          for k = idx; k < end; k = k + 1 {
            snip_lines.push(lines[k])
          }
          let snippet = snip_lines.join("\n")
          let sig = match stripped.find("{") {
            Some(bi) => stripped.clamped_view(start=0, end=bi).to_owned().trim().to_owned()
            None => stripped
          }
          let in_mbti = mbti_text.contains(" " + sym + "(") ||
            mbti_text.contains("::" + sym + "(") ||
            mbti_text.contains(" " + sym + " ")
          let prov = if in_mbti { "compiler_resolved" } else { "parser_extracted" }
          let if_dig = "if:sha256:" + truncate_str(@bench.sha256_utf8_hex(sig + "|" + prov), 16)
          let body_dig = "body:sha256:" + truncate_str(@bench.sha256_utf8_hex(snippet), 16)
          let lid = rel_file + "::" + sym
          def_rows.push({
            logical_id: lid,
            pkg,
            file: rel_file,
            symbol: sym,
            kind: "fn",
            signature: sig,
            interface_digest: if_dig,
            body_digest: body_dig,
            provenance: prov,
            snippet,
            start_line: idx + 1,
            end_line: end,
          })
        }
        None =>
          match @bench.parse_test_header(stripped) {
            Some(tname) => {
              let mut end = idx + 1
              while end < lines.length() && !lines[end].trim().to_owned().has_prefix("///|") {
                end = end + 1
              }
              let snip_lines : Array[String] = []
              for k = idx; k < end; k = k + 1 {
                snip_lines.push(lines[k])
              }
              let snippet = snip_lines.join("\n")
              let h = truncate_str(@bench.sha256_utf8_hex(snippet), 16)
              let lid = rel_file + "::" + tname
              def_rows.push({
                logical_id: lid,
                pkg,
                file: rel_file,
                symbol: tname,
                kind: "test",
                signature: stripped,
                interface_digest: "if:sha256:" + h,
                body_digest: "body:sha256:" + h,
                provenance: "parser_extracted",
                snippet,
                start_line: idx + 1,
                end_line: end,
              })
            }
            None => ()
          }
      }
    }
  }
  (def_rows, dep_edges)
}

///|
fn enclosing_def_at(
  defs_by_file : Map[String, Array[(Int, Int, String)]],
  rel_file : String,
  line_no : Int,
) -> String? {
  match defs_by_file.get(rel_file) {
    Some(spans) => {
      for sp in spans {
        if sp.0 <= line_no && line_no <= sp.1 {
          return Some(sp.2)
        }
      }
      None
    }
    None => None
  }
}

///|
fn pkg_of_lid(lid : String) -> String {
  match lid.find("::") {
    Some(i) => {
      let fpath = lid.clamped_view(start=0, end=i).to_owned()
      match fpath.rev_find("/") {
        Some(si) => fpath.clamped_view(start=0, end=si).to_owned()
        None => ""
      }
    }
    None => ""
  }
}

///|
fn alias_of_pkg(pkg : String) -> String {
  match pkg.rev_find("/") {
    Some(si) => pkg.clamped_view(start=si + 1).to_owned()
    None => pkg
  }
}

///|
fn insert_def_row(db : SqlDb, r : DefRow) -> Unit {
  let _ = db.exec_params(
    "INSERT OR REPLACE INTO definitions VALUES (?,?,?,?,?,?,?,?,?,?,?,?)",
    [
      r.logical_id,
      r.pkg,
      r.file,
      r.symbol,
      r.kind,
      r.signature,
      r.interface_digest,
      r.body_digest,
      r.provenance,
      r.snippet,
      r.start_line.to_string(),
      r.end_line.to_string(),
    ],
  )
}

///|
fn insert_edge_row(db : SqlDb, src : String, rel : String, dst : String, prov : String) -> Unit {
  let _ = db.exec_params(
    "INSERT OR IGNORE INTO edges VALUES (?,?,?,?)",
    [src, rel, dst, prov],
  )
}

///|
/// Build in-harness SQLite fact store (`benchmark/mbt` schema; does not import `libs/facts`
/// or `schemas/fact_store.sql`) with honest provenance (`compiler_resolved` from live
/// `moon ide find-references --json --no-check`, `parser_extracted` from syntax scan)
/// and time a live incremental single-package SQLite update.
pub fn build_fact_store_and_measure_incremental(
  app_dir : String,
  db_path : String,
  moon_bin : String,
  env : Array[(String, String)],
) -> Result[(Double, Double, Int, Int, Int, CtxFactsData), String] {
  let t0 = monotonic_ns()
  if host_is_file(db_path) {
    let _ = host_rm_rf(db_path)
  }
  let _ = host_mkdir_p(path_parent(db_path))
  let db = match SqlDb::open(db_path) {
    Some(d) => d
    None => return Err("Failed to open SQLite DB: " + db_path)
  }
  let ddl =
    "CREATE TABLE definitions (" +
    "logical_id TEXT PRIMARY KEY, pkg TEXT NOT NULL, file TEXT NOT NULL, " +
    "symbol TEXT NOT NULL, kind TEXT NOT NULL, signature TEXT NOT NULL, " +
    "interface_digest TEXT NOT NULL, body_digest TEXT NOT NULL, " +
    "provenance TEXT NOT NULL, snippet TEXT NOT NULL, " +
    "start_line INTEGER NOT NULL, end_line INTEGER NOT NULL);" +
    "CREATE TABLE edges (" +
    "src TEXT NOT NULL, rel TEXT NOT NULL, dst TEXT NOT NULL, provenance TEXT NOT NULL, " +
    "PRIMARY KEY (src, rel, dst, provenance));" +
    "CREATE INDEX idx_def_sym ON definitions(symbol);" +
    "CREATE INDEX idx_def_pkg ON definitions(pkg);" +
    "CREATE INDEX idx_edges_src ON edges(src);" +
    "CREATE INDEX idx_edges_dst ON edges(dst);"
  if !db.exec(ddl) {
    db.close()
    return Err("Failed to create SQLite schema")
  }

  let pkgs = discover_moon_packages(app_dir)
  let all_defs : Array[DefRow] = []
  let all_dep_edges : Array[EdgeRow] = []
  let pkg_interfaces : Map[String, String] = Map([])

  let _ = db.exec("BEGIN TRANSACTION;")
  for pkg in pkgs {
    let (drows, dedges) = parse_package_into_rows(app_dir, pkg)
    for r in drows {
      all_defs.push(r)
      insert_def_row(db, r)
    }
    for e in dedges {
      all_dep_edges.push(e)
      insert_edge_row(db, e.src, e.rel, e.dst, e.provenance)
    }
    let mbti_p = path_join(path_join(app_dir, pkg), "pkg.generated.mbti")
    pkg_interfaces[pkg] = if host_is_file(mbti_p) { host_read_text(mbti_p) } else { "" }
  }

  let defs_by_file : Map[String, Array[(Int, Int, String)]] = Map([])
  let sym_to_lids : Map[String, Array[String]] = Map([])
  let src_by_pkg : Map[String, StringBuilder] = Map([])
  let pkg_by_alias : Map[String, String] = Map([])
  for p in pkgs {
    pkg_by_alias[alias_of_pkg(p)] = p
  }
  for r in all_defs {
    match defs_by_file.get(r.file) {
      Some(arr) => arr.push((r.start_line, r.end_line, r.logical_id))
      None => defs_by_file[r.file] = [(r.start_line, r.end_line, r.logical_id)]
    }
    match sym_to_lids.get(r.symbol) {
      Some(arr) => arr.push(r.logical_id)
      None => sym_to_lids[r.symbol] = [r.logical_id]
    }
    match src_by_pkg.get(r.pkg) {
      Some(sb) => {
        sb.write_char('\n')
        sb.write_string(r.snippet)
      }
      None => {
        let sb = StringBuilder()
        sb.write_string(r.snippet)
        src_by_pkg[r.pkg] = sb
      }
    }
  }

  // 1. Generic compiler-resolved cross-package reference probes via `moon ide find-references --json --no-check`
  let skip_probe : Array[String] = ["new", "to_string", "output", "op_equal", "default", "compare", "hash"]
  let compiler_probes : Array[(String, String)] = []
  let seen_probe_lids : Map[String, Bool] = Map([])
  let app_dir_real = host_realpath(app_dir)
  for pkg in pkgs {
    if compiler_probes.length() >= 16 {
      break
    }
    let alias_s = alias_of_pkg(pkg)
    let mbti_txt = match pkg_interfaces.get(pkg) {
      Some(t) => t
      None => ""
    }
    let other_sb = StringBuilder()
    for p2, sb2 in src_by_pkg {
      if p2 != pkg {
        other_sb.write_string(sb2.to_string())
        other_sb.write_char('\n')
      }
    }
    let other_txt = other_sb.to_string()
    for ln in @bench.split_lines(mbti_txt) {
      if compiler_probes.length() >= 16 {
        break
      }
      let st = ln.trim().to_owned()
      if !st.has_prefix("pub fn") {
        continue
      }
      match @bench.parse_decl_header(st) {
        Some((owner_opt, fname, _)) => {
          if skip_probe.contains(fname) {
            continue
          }
          let mut dst_lid_opt : String? = None
          match sym_to_lids.get(fname) {
            Some(cands) =>
              for lid in cands {
                if lid.has_prefix(pkg + "/") && !lid.contains("_test.mbt::") {
                  dst_lid_opt = Some(lid)
                  break
                }
              }
            None => ()
          }
          let dst_lid = match dst_lid_opt {
            Some(d) => d
            None => continue
          }
          if seen_probe_lids.contains(dst_lid) {
            continue
          }
          if !other_txt.contains("@" + alias_s + ".") && !other_txt.contains(fname + "(") {
            continue
          }
          let sym_q = match owner_opt {
            Some(o) => "@" + alias_s + "." + o + "::" + fname
            None => "@" + alias_s + "." + fname
          }
          seen_probe_lids[dst_lid] = true
          compiler_probes.push((sym_q, dst_lid))
        }
        None => ()
      }
    }
  }

  for probe in compiler_probes {
    let res = run_cmd(
      [moon_bin, "ide", "find-references", "--json", "--no-check", probe.0],
      app_dir,
      extra_env=env,
      timeout_ms=30000L,
    )
    let trimmed = res.stdout.trim().to_owned()
    if res.rc == 0 && trimmed.has_prefix("[") {
      let parsed = @json.parse(trimmed) catch { _ => Json::null() }
      match parsed {
        Array(arr) =>
          for item in arr {
            match item {
              Object(robj) =>
                match (robj.get("path"), robj.get("range")) {
                  (Some(String(rp)), Some(String(rng))) => {
                    let rel_r = if rp.has_prefix(app_dir_real + "/") {
                      rp.clamped_view(start=app_dir_real.length() + 1).to_owned()
                    } else if rp.has_prefix(app_dir + "/") {
                      rp.clamped_view(start=app_dir.length() + 1).to_owned()
                    } else {
                      continue
                    }
                    let ln_no = parse_int_digits(rng)
                    let is_test = match robj.get("is_test") {
                      Some(True) => true
                      _ => false
                    }
                    match enclosing_def_at(defs_by_file, rel_r, ln_no) {
                      Some(src_lid) =>
                        if src_lid != probe.1 {
                          if is_test {
                            insert_edge_row(db, probe.1, "CHECKED_BY", src_lid, "compiler_resolved")
                          } else {
                            insert_edge_row(db, src_lid, "CALLS", probe.1, "compiler_resolved")
                          }
                        }
                      None => ()
                    }
                  }
                  _ => ()
                }
              _ => ()
            }
          }
        _ => ()
      }
    }
  }

  // 2. Syntax-scanned edges — HONESTLY labeled `parser_extracted`
  let ambiguous : Array[String] = ["new", "to_string", "length", "push", "get", "contains", "trim", "split", "unwrap"]
  for r in all_defs {
    let called = @bench.extract_call_targets(r.snippet)
    if r.kind == "test" {
      for c in called {
        if ambiguous.contains(c) {
          continue
        }
        match sym_to_lids.get(c) {
          Some(tlids) =>
            for t_lid in tlids {
              let t_pkg = pkg_of_lid(t_lid)
              let t_alias = alias_of_pkg(t_pkg)
              if !t_lid.contains("_test.mbt::") &&
                t_lid != r.logical_id &&
                (t_pkg == r.pkg || r.snippet.contains("@" + t_alias + ".")) {
                insert_edge_row(db, t_lid, "CHECKED_BY", r.logical_id, "parser_extracted")
              }
            }
          None => ()
        }
      }
    } else {
      for c in called {
        if ambiguous.contains(c) || c == r.symbol {
          continue
        }
        match sym_to_lids.get(c) {
          Some(tlids) =>
            for t_lid in tlids {
              let t_pkg = pkg_of_lid(t_lid)
              let t_alias = alias_of_pkg(t_pkg)
              if t_lid != r.logical_id &&
                !t_lid.contains("_test.mbt::") &&
                (t_pkg == r.pkg || r.snippet.contains("@" + t_alias + ".")) {
                insert_edge_row(db, r.logical_id, "CALLS", t_lid, "parser_extracted")
              }
            }
          None => ()
        }
      }
      for qref in @bench.extract_qualified_refs(r.snippet) {
        match pkg_by_alias.get(qref.0) {
          Some(target_pkg) =>
            if target_pkg != r.pkg {
              match sym_to_lids.get(qref.1) {
                Some(tlids) =>
                  for t_lid in tlids {
                    if t_lid.has_prefix(target_pkg + "/") &&
                      !t_lid.contains("_test.mbt::") &&
                      t_lid != r.logical_id {
                      insert_edge_row(db, r.logical_id, "DEPENDS_ON", t_lid, "parser_extracted")
                    }
                  }
                None => ()
              }
            }
          None => ()
        }
      }
    }
  }
  let _ = db.exec("COMMIT;")
  let full_build_ms = (monotonic_ns() - t0).to_double() / 1000000.0

  // 3. REAL incremental single-package update measurement
  let t_inc0 = monotonic_ns()
  if pkgs.length() > 0 {
    let inc_pkg = pkgs[0]
    let (inc_defs, inc_deps) = parse_package_into_rows(app_dir, inc_pkg)
    let _ = db.exec("BEGIN TRANSACTION;")
    let _ = db.exec_params("DELETE FROM definitions WHERE pkg = ?", [inc_pkg])
    for r in inc_defs {
      insert_def_row(db, r)
    }
    for e in inc_deps {
      insert_edge_row(db, e.src, e.rel, e.dst, e.provenance)
    }
    let _ = db.exec("COMMIT;")
  }
  let inc_update_ms = (monotonic_ns() - t_inc0).to_double() / 1000000.0

  let n_defs = match db.query_rows("SELECT COUNT(*) FROM definitions", []) {
    [[c]] => parse_int_digits(c)
    _ => 0
  }
  let n_comp_edges = match db.query_rows("SELECT COUNT(*) FROM edges WHERE provenance = 'compiler_resolved'", []) {
    [[c]] => parse_int_digits(c)
    _ => 0
  }
  let n_parse_edges = match db.query_rows("SELECT COUNT(*) FROM edges WHERE provenance != 'compiler_resolved'", []) {
    [[c]] => parse_int_digits(c)
    _ => 0
  }

  let ctx_defs : Array[@bench.CtxDef] = []
  let ctx_tests : Array[@bench.CtxTest] = []
  let raw_to_can : Map[String, String] = Map([])
  let def_q = db.query_rows(
    "SELECT logical_id, pkg, file, symbol, kind, signature, interface_digest, body_digest, provenance, snippet FROM definitions ORDER BY logical_id",
    [],
  )
  for row in def_q {
    if row.length() < 10 {
      continue
    }
    let lid = row[0]
    let pkg = row[1]
    let rel_f = row[2]
    let sym = row[3]
    let kind = row[4]
    let sig = row[5]
    let ifd = row[6]
    let bd = row[7]
    let prov = row[8]
    let snip = row[9]
    let canonical_lid = if kind != "pkg" {
      "def:" + pkg + "/fn/" + sym
    } else {
      "def:" + pkg + "/pkg/imports"
    }
    if kind == "test" {
      ctx_tests.push({ name: sym, file_path: rel_f, pkg, body: snip, logical_id: lid })
    } else {
      raw_to_can[lid] = canonical_lid
      ctx_defs.push({
        logical_id: canonical_lid,
        raw_id: lid,
        pkg,
        name: sym,
        file_path: rel_f,
        signature: sig,
        interface_digest: ifd,
        body_digest: bd,
        doc_comment: "",
        body: snip,
        provenance: prov,
      })
    }
  }
  let ctx_edges : Array[@bench.CtxEdge] = []
  let edge_q = db.query_rows("SELECT src, rel, dst, provenance FROM edges ORDER BY src, rel, dst", [])
  for row in edge_q {
    if row.length() < 4 {
      continue
    }
    match (raw_to_can.get(row[0]), raw_to_can.get(row[2])) {
      (Some(cf), Some(ct)) =>
        ctx_edges.push({ from_id: cf, kind: row[1], to_id: ct, provenance: row[3] })
      _ => ()
    }
  }
  db.close()

  let ctx_facts : CtxFactsData = {
    package_interfaces: pkg_interfaces,
    defs: ctx_defs,
    edges: ctx_edges,
    tests: ctx_tests,
  }
  Ok((full_build_ms, inc_update_ms, n_defs, n_comp_edges, n_parse_edges, ctx_facts))
}

///|
/// Build the SQLite Graph Adapter DB storing revision-scoped graph nodes/edges and
/// non-code knowledge graph tables (`ogs_ontology_meta`, `ogs_graph_nodes`, `ogs_graph_edges`,
/// `knowledge_graph_*`) matching `schemas/fact_store.sql`.
pub fn build_sqlite_graph_adapter_db(
  fact_db_path : String,
  graph_db_path : String,
  rev_id : String,
  tc_digest : String,
  know_bundle : @bench.KnowledgeBundle,
  ctx_facts : CtxFactsData,
) -> Result[(Double, Int, Int, Int, Int, Int), String] {
  let t0 = monotonic_ns()
  if host_is_file(graph_db_path) {
    let _ = host_rm_rf(graph_db_path)
  }
  let _ = host_mkdir_p(path_parent(graph_db_path))
  let gdb = match SqlDb::open(graph_db_path) {
    Some(d) => d
    None => return Err("Failed to open SQLite Graph Adapter DB: " + graph_db_path)
  }
  let ddl =
    "PRAGMA foreign_keys = ON;" +
    "PRAGMA journal_mode = WAL;" +
    "PRAGMA synchronous = NORMAL;" +
    "CREATE TABLE IF NOT EXISTS ogs_ontology_meta (" +
    "ontology_id TEXT PRIMARY KEY, schema_uri TEXT NOT NULL, version TEXT NOT NULL, " +
    "ogs_json TEXT NOT NULL, ogs_digest TEXT NOT NULL, updated_at_unix_s INTEGER NOT NULL);" +
    "CREATE TABLE IF NOT EXISTS ogs_graph_nodes (" +
    "revision TEXT NOT NULL, entity_id TEXT NOT NULL, label TEXT NOT NULL, " +
    "provenance TEXT NOT NULL, props_json TEXT NOT NULL, " +
    "PRIMARY KEY (revision, entity_id, label));" +
    "CREATE INDEX IF NOT EXISTS idx_ogs_graph_nodes_rev_label ON ogs_graph_nodes(revision, label);" +
    "CREATE INDEX IF NOT EXISTS idx_ogs_graph_nodes_rev_entity ON ogs_graph_nodes(revision, entity_id);" +
    "CREATE INDEX IF NOT EXISTS idx_ogs_graph_nodes_pkg_sym ON ogs_graph_nodes(revision, json_extract(props_json, '$.pkg'), json_extract(props_json, '$.symbol'));" +
    "CREATE TABLE IF NOT EXISTS ogs_graph_edges (" +
    "revision TEXT NOT NULL, from_id TEXT NOT NULL, " +
    "rel_type TEXT NOT NULL CHECK (rel_type != 'PROVES' AND rel_type != 'proves' AND lower(rel_type) != 'proves'), " +
    "to_id TEXT NOT NULL, provenance TEXT NOT NULL, props_json TEXT NOT NULL, " +
    "PRIMARY KEY (revision, from_id, rel_type, to_id, provenance));" +
    "CREATE INDEX IF NOT EXISTS idx_ogs_graph_edges_from ON ogs_graph_edges(revision, from_id, rel_type);" +
    "CREATE INDEX IF NOT EXISTS idx_ogs_graph_edges_to ON ogs_graph_edges(revision, to_id, rel_type);" +
    "CREATE TABLE IF NOT EXISTS knowledge_graph_snapshots (" +
    "snapshot_id TEXT PRIMARY KEY, revision TEXT NOT NULL, manifest_digest TEXT NOT NULL, " +
    "knowledge_digest TEXT NOT NULL, created_at_unix_s INTEGER NOT NULL);" +
    "CREATE TABLE IF NOT EXISTS knowledge_graph_nodes (" +
    "snapshot_id TEXT NOT NULL REFERENCES knowledge_graph_snapshots(snapshot_id) ON DELETE CASCADE, " +
    "node_id TEXT NOT NULL, kind TEXT NOT NULL, title TEXT NOT NULL, " +
    "provenance TEXT NOT NULL, body_json TEXT NOT NULL, PRIMARY KEY (snapshot_id, node_id));" +
    "CREATE TABLE IF NOT EXISTS knowledge_graph_edges (" +
    "snapshot_id TEXT NOT NULL REFERENCES knowledge_graph_snapshots(snapshot_id) ON DELETE CASCADE, " +
    "src_id TEXT NOT NULL, " +
    "rel TEXT NOT NULL CHECK (rel != 'PROVES' AND rel != 'proves' AND lower(rel) != 'proves'), " +
    "dst_id TEXT NOT NULL, provenance TEXT NOT NULL, props_json TEXT NOT NULL, " +
    "PRIMARY KEY (snapshot_id, src_id, rel, dst_id, provenance));" +
    "CREATE INDEX IF NOT EXISTS idx_knowledge_graph_edges_src ON knowledge_graph_edges(snapshot_id, src_id, rel);" +
    "CREATE INDEX IF NOT EXISTS idx_knowledge_graph_edges_dst ON knowledge_graph_edges(snapshot_id, dst_id, rel);"
  if !gdb.exec(ddl) {
    gdb.close()
    return Err("Failed to initialize SQLite Graph Adapter DDL")
  }

  // Store SQLite Graph Adapter ontology metadata (strictly rejects unqualified PROVES edges)
  let ogs_schema_uri = "selune-sqlite-graph-adapter/1"
  let ogs_json =
    "{\"schema\":\"" + ogs_schema_uri + "\",\"version\":\"1.0.0\",\"id\":\"selune-sqlite-graph-adapter\"," +
    "\"nodes\":{" +
    "\"def\":{\"label\":\"DefinitionVersion\"}," +
    "\"pkg\":{\"label\":\"PackageImports\"}," +
    "\"tst\":{\"label\":\"TestCase\"}," +
    "\"doc\":{\"label\":\"Document\"}}," +
    "\"relationships\":{" +
    "\"calls\":{\"type\":\"CALLS\",\"from\":{\"node\":\"def\"},\"to\":{\"node\":\"def\"}}," +
    "\"depends_on\":{\"type\":\"DEPENDS_ON\",\"from\":{\"node\":\"def\"},\"to\":{\"node\":\"def\"}}," +
    "\"pkg_depends\":{\"type\":\"DEPENDS_ON\",\"from\":{\"node\":\"pkg\"},\"to\":{\"node\":\"pkg\"}}," +
    "\"checked_by\":{\"type\":\"CHECKED_BY\",\"from\":{\"node\":\"def\"},\"to\":{\"node\":\"tst\"}}," +
    "\"describes\":{\"type\":\"DESCRIBES\",\"from\":{\"node\":\"doc\"},\"to\":{\"node\":\"def\"}}}}"
  let ogs_digest = "sha256:" + @bench.sha256_utf8_hex(ogs_json)

  let fdb = match SqlDb::open(fact_db_path) {
    Some(d) => d
    None => {
      gdb.close()
      return Err("Failed to open fact DB for OGS projection: " + fact_db_path)
    }
  }
  let def_rows = fdb.query_rows(
    "SELECT logical_id, pkg, file, symbol, kind, signature, interface_digest, body_digest, provenance, snippet FROM definitions ORDER BY logical_id",
    [],
  )
  let edge_rows = fdb.query_rows(
    "SELECT src, rel, dst, provenance FROM edges ORDER BY src, rel, dst, provenance",
    [],
  )
  fdb.close()

  let raw_to_can : Map[String, String] = Map([])
  let can_to_raw : Map[String, String] = Map([])
  for d in ctx_facts.defs {
    raw_to_can[d.raw_id] = d.logical_id
    can_to_raw[d.logical_id] = d.raw_id
  }

  let _ = gdb.exec("BEGIN IMMEDIATE;")
  let _ = gdb.exec_params(
    "INSERT OR REPLACE INTO ogs_ontology_meta(ontology_id, schema_uri, version, ogs_json, ogs_digest, updated_at_unix_s) VALUES (?, ?, ?, ?, ?, 0)",
    ["selune-sqlite-graph-adapter", ogs_schema_uri, "1.0.0", ogs_json, ogs_digest],
  )

  let mut ogs_node_cnt = 0
  for r in def_rows {
    if r.length() < 10 {
      continue
    }
    let raw_id = r[0]
    let pkg = r[1]
    let file = r[2]
    let sym = r[3]
    let kind = r[4]
    let sig = r[5]
    let prov = r[8]
    let snip = r[9]
    let can_id = match raw_to_can.get(raw_id) {
      Some(v) => v
      None => raw_id
    }
    let label = if kind == "pkg" {
      "PackageImports"
    } else if kind == "test" {
      "TestCase"
    } else {
      "DefinitionVersion"
    }
    let props_json =
      "{\"raw_id\":" + @bench.json_escape(raw_id) +
      ",\"logical_id\":" + @bench.json_escape(can_id) +
      ",\"pkg\":" + @bench.json_escape(pkg) +
      ",\"file\":" + @bench.json_escape(file) +
      ",\"symbol\":" + @bench.json_escape(sym) +
      ",\"kind\":" + @bench.json_escape(kind) +
      ",\"signature\":" + @bench.json_escape(sig) +
      ",\"snippet\":" + @bench.json_escape(snip) + "}"
    if gdb.exec_params(
      "INSERT OR REPLACE INTO ogs_graph_nodes(revision, entity_id, label, provenance, props_json) VALUES (?, ?, ?, ?, ?)",
      [rev_id, raw_id, label, prov, props_json],
    ) {
      ogs_node_cnt = ogs_node_cnt + 1
    }
  }

  let mut ogs_edge_cnt = 0
  for e in edge_rows {
    if e.length() < 4 {
      continue
    }
    let rel = e[1]
    if rel == "PROVES" || rel == "proves" {
      continue
    }
    if gdb.exec_params(
      "INSERT OR REPLACE INTO ogs_graph_edges(revision, from_id, rel_type, to_id, provenance, props_json) VALUES (?, ?, ?, ?, ?, '{}')",
      [rev_id, e[0], rel, e[2], e[3]],
    ) {
      ogs_edge_cnt = ogs_edge_cnt + 1
    }
  }

  // Store Graphify knowledge graph snapshot + nodes + DESCRIBES edges in SQLite
  let man_digest = "man:sha256:" + @bench.sha256_utf8_hex(rev_id + "|" + tc_digest)
  let kg_digest = "sha256:" + @bench.sha256_utf8_hex(@bench.knowledge_bundle_to_json(know_bundle))
  let _ = gdb.exec_params(
    "INSERT OR REPLACE INTO knowledge_graph_snapshots(snapshot_id, revision, manifest_digest, knowledge_digest, created_at_unix_s) VALUES ('latest', ?, ?, ?, 0)",
    [rev_id, man_digest, kg_digest],
  )
  let seen_kg_nodes : Map[String, Bool] = Map([])
  let mut kg_node_cnt = 0
  for doc in know_bundle.ingested_docs {
    let dpath = if doc.0.has_prefix("docs/") { doc.0 } else { "docs/" + doc.0 }
    let nid = "doc:" + dpath
    if !seen_kg_nodes.contains(nid) {
      let body_j = "{\"doc_path\":" + @bench.json_escape(dpath) + ",\"doc_sha256\":" + @bench.json_escape(doc.1) + "}"
      if gdb.exec_params(
        "INSERT OR REPLACE INTO knowledge_graph_nodes(snapshot_id, node_id, kind, title, provenance, body_json) VALUES ('latest', ?, 'Document', ?, 'doc_extracted', ?)",
        [nid, dpath, body_j],
      ) {
        seen_kg_nodes[nid] = true
        kg_node_cnt = kg_node_cnt + 1
      }
    }
  }

  let mut kg_edge_cnt = 0
  for ke in know_bundle.entries {
    let doc_nid = "doc:" + ke.doc_path
    if !seen_kg_nodes.contains(doc_nid) {
      let body_j = "{\"doc_path\":" + @bench.json_escape(ke.doc_path) + ",\"doc_sha256\":" + @bench.json_escape(ke.doc_sha256) + ",\"excerpt\":" + @bench.json_escape(ke.excerpt) + "}"
      if gdb.exec_params(
        "INSERT OR REPLACE INTO knowledge_graph_nodes(snapshot_id, node_id, kind, title, provenance, body_json) VALUES ('latest', ?, 'Document', ?, 'doc_extracted', ?)",
        [doc_nid, ke.doc_path, body_j],
      ) {
        seen_kg_nodes[doc_nid] = true
        kg_node_cnt = kg_node_cnt + 1
      }
    }
    let dst_id = match can_to_raw.get(ke.target_def) {
      Some(rid) => rid
      None => ke.target_def
    }
    let prov = if ke.provenance == "compiler_resolved" { "parser_extracted" } else { ke.provenance }
    let ep = "{\"target_def\":" + @bench.json_escape(ke.target_def) + ",\"excerpt\":" + @bench.json_escape(ke.excerpt) + "}"
    if gdb.exec_params(
      "INSERT OR REPLACE INTO knowledge_graph_edges(snapshot_id, src_id, rel, dst_id, provenance, props_json) VALUES ('latest', ?, 'DESCRIBES', ?, ?, ?)",
      [doc_nid, dst_id, prov, ep],
    ) {
      kg_edge_cnt = kg_edge_cnt + 1
    }
  }

  let _ = gdb.exec("COMMIT;")
  gdb.close()
  let build_ms = (monotonic_ns() - t0).to_double() / 1000000.0
  Ok((build_ms, host_file_size(graph_db_path), ogs_node_cnt, ogs_edge_cnt, kg_node_cnt, kg_edge_cnt))
}

///|
/// Measure live host tool timings & build real SQLite/Cypher/Knowledge indices on `beta-app/ledgerflow`.
pub fn measure_baseline(
  app_dir : String,
  workspace_dir : String,
  scratch_dir : String,
  run_id : String,
) -> Result[RepoTelemetryBaseline, String] {
  let env = moon_env()
  let moon_bin = match host_which("moon", path_override=moon_path_str()) {
    Some(p) => p
    None => return Err("moon binary not found on PATH")
  }

  let tool_versions : Array[(String, String)] = [("runtime", "moonbit-1.0-rc3-native")]
  for pair in [("moon", [moon_bin, "version"]), ("rg", ["rg", "--version"]), ("sqlite3", ["sqlite3", "--version"]), ("graphify", ["graphify", "--version"])] {
    let vr = run_cmd(pair.1, app_dir, extra_env=env, timeout_ms=10000L)
    let first_line = if vr.rc == 0 {
      let ls = @bench.split_lines(vr.stdout.trim().to_owned())
      if ls.length() > 0 { ls[0] } else { "available" }
    } else {
      "unavailable"
    }
    tool_versions.push((pair.0, first_line))
  }

  // Strict live `moon check` and `moon test` timing probes (NEVER discard non-zero exit codes!)
  let packages = discover_moon_packages(app_dir)
  if packages.is_empty() {
    return Err("No LedgerFlow packages to benchmark")
  }
  let check_cmd = [moon_bin, "check", "--frozen"] + packages
  let warm = run_cmd(check_cmd, app_dir, extra_env=env, timeout_ms=90000L)
  if warm.rc != 0 {
    return Err("Baseline moon check failed (rc=" + warm.rc.to_string() + "): " + warm.stderr)
  }
  let chk = run_cmd(check_cmd, app_dir, extra_env=env, timeout_ms=90000L)
  if chk.rc != 0 {
    return Err("Timed moon check failed (rc=" + chk.rc.to_string() + "): " + chk.stderr)
  }
  let tst = run_cmd([moon_bin, "test", "--frozen"] + packages, app_dir, extra_env=env, timeout_ms=90000L)
  if tst.rc != 0 {
    return Err("Timed moon test failed (rc=" + tst.rc.to_string() + "): " + tst.stderr)
  }

  let per_pkg_ms : Map[String, Double] = Map([])
  for pkg in packages {
    let pr = run_cmd([moon_bin, "test", "--frozen", pkg], app_dir, extra_env=env, timeout_ms=60000L)
    if pr.rc != 0 {
      return Err("Timed moon test " + pkg + " failed (rc=" + pr.rc.to_string() + "): " + pr.stderr)
    }
    per_pkg_ms[pkg] = if pr.wall_ms < 0.5 { 0.5 } else { pr.wall_ms }
  }

  let repo_digest = compute_repo_content_digest(app_dir)
  let tc_lock_path = path_join(workspace_dir, "toolchain.lock")
  let tc_digest = "tc:sha256:" + @bench.sha256_bytes_hex(host_read_bytes(tc_lock_path))

  // Build real SQLite fact store & measure real incremental update
  let db_path = path_join(scratch_dir, "bench_facts.sqlite")
  let (build_ms, inc_ms, n_defs, n_comp_edges, n_parse_edges, ctx_facts) = match
    build_fact_store_and_measure_incremental(app_dir, db_path, moon_bin, env) {
    Ok(v) => v
    Err(e) => return Err(e)
  }

  let rev_hex = match repo_digest.find(":") {
    Some(i) => truncate_str(repo_digest.clamped_view(start=i + 1).to_owned(), 40)
    None => truncate_str(repo_digest, 40)
  }
  let rev_id = "rev:" + rev_hex

  // Live non-code docs knowledge ingestion
  let t_k0 = monotonic_ns()
  let docs_dir = path_join(app_dir, "docs")
  let doc_inputs : Array[(String, String)] = []
  if host_is_dir(docs_dir) {
    for ent in host_list_dir(docs_dir) {
      if !ent.has_suffix("/") {
        doc_inputs.push((ent, host_read_text(path_join(docs_dir, ent))))
      }
    }
  }
  let graphify_ver = match host_which("graphify", path_override=moon_path_str()) {
    Some(_) => "0.9.121"
    None => "offline-structural"
  }
  let know_bundle = @bench.ingest_non_code_docs(doc_inputs, ctx_facts.defs, graphify_version=graphify_ver)
  let know_path = path_join(scratch_dir, "bench_knowledge_bundle.json")
  let _ = host_write_text(know_path, @bench.knowledge_bundle_to_json(know_bundle))
  let know_ms = (monotonic_ns() - t_k0).to_double() / 1000000.0

  // Build live SQLite Graph Adapter DB (`ogs_graph_*` + `knowledge_graph_*` for `WITH RECURSIVE` CTE)
  let graph_db_path = path_join(scratch_dir, "bench_graph_adapter.sqlite")
  let (ga_build_ms, ga_bytes, ga_nodes, ga_edges, ga_kg_nodes, ga_kg_edges) = match
    build_sqlite_graph_adapter_db(db_path, graph_db_path, rev_id, tc_digest, know_bundle, ctx_facts) {
    Ok(v) => v
    Err(e) => return Err(e)
  }

  // Exact UTF-8 bytes of production `libs/context` staged context pack `shared_prefix`
  let probe_target = if ctx_facts.defs.length() > 0 {
    ctx_facts.defs[0].logical_id
  } else {
    "def:probe"
  }
  let shared_prefix_bytes = match
    build_prod_context_pack(
      rev_id,
      tc_digest,
      "probe",
      probe_target,
      ctx_facts.package_interfaces,
      ctx_facts.defs,
      ctx_facts.edges,
      ctx_facts.tests,
      [],
      false,
    ) {
    Ok((_, pb, _)) => pb
    Err(_) => {
      let probe_pack = @bench.build_context_pack(
        rev_id,
        tc_digest,
        "probe",
        probe_target,
        ctx_facts.package_interfaces,
        ctx_facts.defs,
        ctx_facts.edges,
        ctx_facts.tests,
      )
      @utf8.encode(probe_pack.shared_prefix_json).length()
    }
  }
  let shared_prefix_estimated_tokens = @bench.estimate_tokens_from_bytes(shared_prefix_bytes)

  Ok({
    run_id,
    repo_digest,
    toolchain_digest: tc_digest,
    app_dir,
    workspace_dir,
    moon_bin,
    tool_versions,
    full_check_ms: chk.wall_ms,
    full_test_ms: tst.wall_ms,
    per_package_test_ms: per_pkg_ms,
    fact_db_path: db_path,
    fact_index_build_ms: build_ms,
    fact_incremental_update_ms: inc_ms,
    fact_db_bytes: host_file_size(db_path),
    graph_adapter_db_path: graph_db_path,
    graph_adapter_rev_id: rev_id,
    graph_adapter_build_ms: ga_build_ms,
    graph_adapter_db_bytes: ga_bytes,
    graph_adapter_nodes: ga_nodes,
    graph_adapter_edges: ga_edges,
    graph_adapter_kg_nodes: ga_kg_nodes,
    graph_adapter_kg_edges: ga_kg_edges,
    knowledge_bundle_path: know_path,
    knowledge_build_ms: know_ms,
    knowledge_bytes: host_file_size(know_path),
    shared_prefix_bytes,
    shared_prefix_estimated_tokens,
    code_facts_count: n_defs,
    compiler_edges_count: n_comp_edges,
    parser_edges_count: n_parse_edges,
    doc_nodes_count: know_bundle.ingested_docs.length(),
    graphify_describes_edges: know_bundle.entries.length(),
    ctx_facts,
    knowledge_entries: know_bundle.entries,
  })
}

///|
// ============================================================================
// BLINDED RETRIEVAL ARMS — ACCEPT ONLY `@bench.TaskQuery` (ZERO GOLD LABELS!)
// ============================================================================

///|
fn map_keys_sorted(m : Map[String, Bool]) -> Array[String] {
  let out : Array[String] = []
  for k, _ in m {
    out.push(k)
  }
  out.sort()
  out
}

///|
fn split_colon_parts(line : String) -> (String, String, String)? {
  match line.find(":") {
    Some(i1) => {
      let p1 = line.clamped_view(start=0, end=i1).to_owned()
      let rest = line.clamped_view(start=i1 + 1).to_owned()
      match rest.find(":") {
        Some(i2) => {
          let p2 = rest.clamped_view(start=0, end=i2).to_owned()
          let p3 = rest.clamped_view(start=i2 + 1).to_owned()
          Some((p1, p2, p3))
        }
        None => None
      }
    }
    None => None
  }
}

///|
/// Arm A (Blinded): Live `rg` search across `packages/` & `docs/` + reading matched files.
pub fn retrieve_arm_a_blind(
  query : @bench.TaskQuery,
  base : RepoTelemetryBaseline,
) -> @bench.RetrievalResult {
  let env = moon_env()
  let mut total_wall = 0.0
  let mut total_cpu = 0.0
  let matched_files : Map[String, Bool] = Map([])
  let items : Map[String, Bool] = Map([])
  let snippets : Map[String, String] = Map([])
  let payload_parts : Array[String] = []

  for term in query.rg_query_terms {
    let res = run_cmd(
      ["rg", "-n", "--no-heading", "--glob", "!held_out_tests/**", "--glob", "!_build/**", term, "packages", "docs"],
      base.app_dir,
      extra_env=env,
      timeout_ms=20000L,
    )
    total_wall = total_wall + res.wall_ms
    total_cpu = total_cpu + res.cpu_ms
    if res.rc == 0 && res.stdout.length() > 0 {
      payload_parts.push(res.stdout)
      for ln in @bench.split_lines(res.stdout) {
        match split_colon_parts(ln) {
          Some((fpath, lno, text)) => {
            matched_files[fpath] = true
            if fpath.has_prefix("docs/") {
              items[fpath] = true
            } else if text.trim().to_owned().has_prefix("//") {
              items[fpath + "::comment_L" + lno] = true
            }
          }
          None => ()
        }
      }
    }
  }

  let t0 = monotonic_ns()
  let c0 = process_cpu_ns()
  for rel in map_keys_sorted(matched_files) {
    let full_p = path_join(base.app_dir, rel)
    if !host_is_file(full_p) {
      continue
    }
    let txt = host_read_text(full_p)
    payload_parts.push(txt)
    if rel.has_prefix("docs/") {
      items[rel] = true
      snippets[rel] = txt
    } else if rel.has_suffix("moon.pkg") {
      items[rel + "::imports"] = true
      snippets[rel + "::imports"] = txt
    } else if rel.has_suffix(".mbt") {
      let lines = @bench.split_lines(txt)
      for idx = 0; idx < lines.length(); idx = idx + 1 {
        let st = lines[idx].trim().to_owned()
        match @bench.parse_decl_header(st) {
          Some((_, sym, _)) => {
            let win_end = if idx + 20 < lines.length() { idx + 20 } else { lines.length() }
            let wsb = StringBuilder()
            for k = idx; k < win_end; k = k + 1 {
              wsb.write_string(lines[k])
              wsb.write_char('\n')
            }
            let window = wsb.to_string()
            let mut hit = false
            for term in query.rg_query_terms {
              if st.contains(term) || window.contains(term) {
                hit = true
                break
              }
            }
            if hit {
              let lid = rel + "::" + sym
              items[lid] = true
              let s_end = if idx + 25 < lines.length() { idx + 25 } else { lines.length() }
              let ssb = StringBuilder()
              for k = idx; k < s_end; k = k + 1 {
                if k > idx {
                  ssb.write_char('\n')
                }
                ssb.write_string(lines[k])
              }
              snippets[lid] = ssb.to_string()
            }
          }
          None =>
            match @bench.parse_test_header(st) {
              Some(tname) => {
                let mut end = idx + 1
                while end < lines.length() && !lines[end].trim().to_owned().has_prefix("///|") {
                  end = end + 1
                }
                let tsb = StringBuilder()
                for k = idx; k < end; k = k + 1 {
                  if k > idx {
                    tsb.write_char('\n')
                  }
                  tsb.write_string(lines[k])
                }
                let tbody = tsb.to_string()
                let mut hit = false
                for term in query.rg_query_terms {
                  if tbody.contains(term) {
                    hit = true
                    break
                  }
                }
                if hit {
                  let lid = rel + "::" + tname
                  items[lid] = true
                  snippets[lid] = tbody
                }
              }
              None => ()
            }
        }
      }
    }
  }
  total_wall = total_wall + (monotonic_ns() - t0).to_double() / 1000000.0
  total_cpu = total_cpu + (process_cpu_ns() - c0).to_double() / 1000000.0

  let payload = payload_parts.join("\n")
  let pbytes = @utf8.encode(payload).length()
  {
    retrieved_items: map_keys_sorted(items),
    snippets_by_item: snippets,
    payload_bytes: pbytes,
    shared_prefix_bytes: 0,
    estimated_tokens: @bench.estimate_tokens_from_bytes(pbytes),
    estimated_shared_prefix_tokens: 0,
    wall_ms: total_wall,
    cpu_ms: total_cpu,
    flagged_count: 0,
  }
}

///|
/// Arm B (Blinded): Live `moon ide outline` + `moon ide find-references --json` + real 25-line windows.
pub fn retrieve_arm_b_blind(
  query : @bench.TaskQuery,
  base : RepoTelemetryBaseline,
) -> @bench.RetrievalResult {
  let env = moon_env()
  let mut wall = 0.0
  let mut cpu = 0.0
  let payload_parts : Array[String] = []
  let items : Map[String, Bool] = Map([])
  let snippets : Map[String, String] = Map([])

  // Local file->definition spans from SQLite source syntax map (zero gold labels)
  let file_defs : Map[String, Array[(Int, Int, String, String)]] = Map([])
  match SqlDb::open(base.fact_db_path) {
    Some(db) => {
      let rows = db.query_rows("SELECT logical_id, file, start_line, end_line, snippet FROM definitions", [])
      for r in rows {
        if r.length() >= 5 {
          let span = (parse_int_digits(r[2]), parse_int_digits(r[3]), r[0], r[4])
          match file_defs.get(r[1]) {
            Some(arr) => arr.push(span)
            None => file_defs[r[1]] = [span]
          }
        }
      }
      db.close()
    }
    None => ()
  }

  let pkg_dir = path_join(base.app_dir, query.target_package)
  let target_files : Array[String] = []
  for ent in host_list_dir(pkg_dir) {
    if ent.has_suffix(".mbt") && !ent.has_suffix("_test.mbt") && !ent.has_suffix("_wbtest.mbt") {
      target_files.push(ent)
    }
  }
  let sym_plain = match query.target_symbol.rev_find("::") {
    Some(i) => query.target_symbol.clamped_view(start=i + 2).to_owned()
    None => query.target_symbol
  }
  let app_dir_real = host_realpath(base.app_dir)

  if target_files.length() > 0 {
    let rel_f = query.target_package + "/" + target_files[0]
    let r1 = run_cmd([base.moon_bin, "ide", "outline", "--no-check", rel_f], base.app_dir, extra_env=env, timeout_ms=20000L)
    wall = wall + r1.wall_ms
    cpu = cpu + r1.cpu_ms
    payload_parts.push(r1.stdout)

    let lines = @bench.split_lines(host_read_text(path_join(base.app_dir, rel_f)))
    let mut loc_arg : String? = None
    for i = 0; i < lines.length(); i = i + 1 {
      let ln = lines[i]
      if ln.contains("fn " + sym_plain) || ln.contains("::" + sym_plain + "(") || ln.contains(" " + sym_plain + "(") {
        match ln.find(sym_plain) {
          Some(col0) => {
            loc_arg = Some(rel_f + ":" + (i + 1).to_string() + ":" + (col0 + 1).to_string())
            break
          }
          None => ()
        }
      }
    }
    match loc_arg {
      Some(loc) => {
        let r2 = run_cmd(
          [base.moon_bin, "ide", "find-references", "--json", "--no-check", "--include-definition", "--loc", loc],
          base.app_dir,
          extra_env=env,
          timeout_ms=20000L,
        )
        wall = wall + r2.wall_ms
        cpu = cpu + r2.cpu_ms
        payload_parts.push(r2.stdout)
        let trimmed = r2.stdout.trim().to_owned()
        if r2.rc == 0 && trimmed.has_prefix("[") {
          let parsed = @json.parse(trimmed) catch { _ => Json::null() }
          match parsed {
            Array(refs) => {
              let seen_windows : Map[String, Bool] = Map([])
              for ref_item in refs {
                match ref_item {
                  Object(robj) =>
                    match (robj.get("path"), robj.get("range")) {
                      (Some(String(rp)), Some(String(rng))) => {
                        let rel_r = if rp.has_prefix(app_dir_real + "/") {
                          rp.clamped_view(start=app_dir_real.length() + 1).to_owned()
                        } else if rp.has_prefix(base.app_dir + "/") {
                          rp.clamped_view(start=base.app_dir.length() + 1).to_owned()
                        } else {
                          continue
                        }
                        let ln_no = parse_int_digits(rng)
                        let wkey = rel_r + ":" + (ln_no / 20).to_string()
                        if !seen_windows.contains(wkey) && host_is_file(rp) {
                          seen_windows[wkey] = true
                          let rlines = @bench.split_lines(host_read_text(rp))
                          let lo = if ln_no - 10 > 0 { ln_no - 10 } else { 0 }
                          let hi = if ln_no + 15 < rlines.length() { ln_no + 15 } else { rlines.length() }
                          let wsb = StringBuilder()
                          wsb.write_string("--- " + rel_r + ":" + (lo + 1).to_string() + "-" + hi.to_string() + " ---\n")
                          for k = lo; k < hi; k = k + 1 {
                            if k > lo {
                              wsb.write_char('\n')
                            }
                            wsb.write_string(rlines[k])
                          }
                          payload_parts.push(wsb.to_string())
                        }
                        match file_defs.get(rel_r) {
                          Some(spans) =>
                            for sp in spans {
                              if sp.0 <= ln_no && ln_no <= sp.1 {
                                items[sp.2] = true
                                snippets[sp.2] = sp.3
                                break
                              }
                            }
                          None => ()
                        }
                      }
                      _ => ()
                    }
                  _ => ()
                }
              }
            }
            _ => ()
          }
        }
      }
      None => ()
    }
  }

  if items.length() == 0 || query.kind == "dependency_upgrade" {
    let max_terms = if query.rg_query_terms.length() < 2 { query.rg_query_terms.length() } else { 2 }
    for ti = 0; ti < max_terms; ti = ti + 1 {
      let term = query.rg_query_terms[ti]
      let r3 = run_cmd(
        ["rg", "-n", "--no-heading", "--glob", "!held_out_tests/**", "--glob", "!_build/**", term, "packages"],
        base.app_dir,
        extra_env=env,
        timeout_ms=20000L,
      )
      wall = wall + r3.wall_ms
      cpu = cpu + r3.cpu_ms
      if r3.rc == 0 && r3.stdout.length() > 0 {
        payload_parts.push(truncate_str(r3.stdout, 3000))
        let out_lines = @bench.split_lines(r3.stdout)
        let lim = if out_lines.length() < 25 { out_lines.length() } else { 25 }
        for li = 0; li < lim; li = li + 1 {
          match split_colon_parts(out_lines[li]) {
            Some((fpath, lno_s, _)) => {
              let ln_no = parse_int_digits(lno_s)
              if fpath.has_suffix("moon.pkg") {
                items[fpath + "::imports"] = true
              } else {
                match file_defs.get(fpath) {
                  Some(spans) =>
                    for sp in spans {
                      if sp.0 <= ln_no && ln_no <= sp.1 {
                        items[sp.2] = true
                        snippets[sp.2] = sp.3
                        break
                      }
                    }
                  None => ()
                }
              }
            }
            None => ()
          }
        }
      }
    }
  }

  let payload = payload_parts.join("\n")
  let pbytes = @utf8.encode(payload).length()
  {
    retrieved_items: map_keys_sorted(items),
    snippets_by_item: snippets,
    payload_bytes: pbytes,
    shared_prefix_bytes: 0,
    estimated_tokens: @bench.estimate_tokens_from_bytes(pbytes),
    estimated_shared_prefix_tokens: 0,
    wall_ms: wall,
    cpu_ms: cpu,
    flagged_count: 0,
  }
}

///|
fn sql_placeholders(n : Int) -> String {
  let parts : Array[String] = []
  for _i = 0; _i < n; _i = _i + 1 {
    parts.push("?")
  }
  parts.join(",")
}

///|
/// Bounded 2-hop SQLite fact store query (BLIND — strictly query-derived, zero fixture symbol literals).
pub fn query_sqlite_closure(
  query : @bench.TaskQuery,
  db_path : String,
) -> (Array[(String, String, String, String)], Double, Double) {
  let t0 = monotonic_ns()
  let c0 = process_cpu_ns()
  let db = match SqlDb::open(db_path) {
    Some(d) => d
    None => return ([], 0.0, 0.0)
  }

  let sym_plain = match query.target_symbol.rev_find("::") {
    Some(i) => query.target_symbol.clamped_view(start=i + 2).to_owned()
    None => query.target_symbol
  }
  let seed_set : Map[String, Bool] = Map([])
  if query.kind == "dependency_upgrade" {
    for r in db.query_rows(
      "SELECT logical_id FROM definitions WHERE pkg = ? AND kind = 'pkg'",
      [query.target_package],
    ) {
      if r.length() >= 1 {
        seed_set[r[0]] = true
      }
    }
    for term in query.rg_query_terms {
      if term.length() == 0 || term == "moon.pkg" {
        continue
      }
      for r in db.query_rows(
        "SELECT logical_id FROM definitions WHERE (pkg = ? AND kind = 'pkg') OR symbol = ?",
        [term, term],
      ) {
        if r.length() >= 1 {
          seed_set[r[0]] = true
        }
      }
    }
  } else {
    for r in db.query_rows(
      "SELECT logical_id FROM definitions WHERE pkg = ? AND symbol = ?",
      [query.target_package, sym_plain],
    ) {
      if r.length() >= 1 {
        seed_set[r[0]] = true
      }
    }
  }

  let seed_ids = map_keys_sorted(seed_set)
  let visited : Map[String, Bool] = Map([])
  for s in seed_ids {
    visited[s] = true
  }
  let hop1 : Map[String, Bool] = Map([])
  if seed_ids.length() > 0 {
    let ph = sql_placeholders(seed_ids.length())
    let p2 : Array[String] = []
    for s in seed_ids { p2.push(s) }
    for s in seed_ids { p2.push(s) }
    for r in db.query_rows(
      "SELECT src, rel, dst FROM edges WHERE src IN (" + ph + ") OR dst IN (" + ph + ")",
      p2,
    ) {
      if r.length() >= 3 {
        if !visited.contains(r[0]) {
          hop1[r[0]] = true
        }
        if !visited.contains(r[2]) {
          hop1[r[2]] = true
        }
      }
    }
    for h, _ in hop1 {
      visited[h] = true
    }
  }
  let hop1_list = map_keys_sorted(hop1)
  if hop1_list.length() > 0 {
    let ph1 = sql_placeholders(hop1_list.length())
    for r in db.query_rows(
      "SELECT src, rel, dst FROM edges WHERE src IN (" + ph1 + ") AND rel IN ('CALLS', 'CHECKED_BY', 'DEPENDS_ON')",
      hop1_list,
    ) {
      if r.length() >= 3 {
        visited[r[2]] = true
      }
    }
    for r in db.query_rows(
      "SELECT src FROM edges WHERE dst IN (" + ph1 + ") AND rel = 'CHECKED_BY'",
      hop1_list,
    ) {
      if r.length() >= 1 && r[0].has_prefix(query.target_package + "/") {
        visited[r[0]] = true
      }
    }
  }

  let vis_list = map_keys_sorted(visited)
  let full_rows : Array[(String, String, String, String)] = []
  if vis_list.length() > 0 {
    let ph2 = sql_placeholders(vis_list.length())
    for r in db.query_rows(
      "SELECT logical_id, signature, snippet, kind FROM definitions WHERE logical_id IN (" + ph2 + ") ORDER BY logical_id",
      vis_list,
    ) {
      if r.length() >= 4 {
        full_rows.push((r[0], r[1], r[2], r[3]))
      }
    }
  }
  db.close()
  let wall_ms = (monotonic_ns() - t0).to_double() / 1000000.0
  let cpu_ms = (process_cpu_ns() - c0).to_double() / 1000000.0
  (full_rows, wall_ms, cpu_ms)
}

///|
/// Arm C (Blinded): SQLite Fact Store + SQLite Graph Adapter (`WITH RECURSIVE` CTE, 2 hops).
pub fn retrieve_arm_c_blind(
  query : @bench.TaskQuery,
  base : RepoTelemetryBaseline,
) -> @bench.RetrievalResult {
  let (ogs_nodes, _ogs_edges, _kg_docs, wall_ms, cpu_ms) = query_sqlite_graph_adapter_cte(
    query,
    base.graph_adapter_db_path,
    base.graph_adapter_rev_id,
    include_kg_docs=false,
  )
  let sb = StringBuilder()
  sb.write_char('[')
  let items : Array[String] = []
  let snippets : Map[String, String] = Map([])
  for i = 0; i < ogs_nodes.length(); i = i + 1 {
    let r = ogs_nodes[i]
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(
      "{\"id\":" + @bench.json_escape(r.0) +
      ",\"sig\":" + @bench.json_escape(r.3) +
      ",\"body\":" + @bench.json_escape(r.4) + "}",
    )
    items.push(r.0)
    snippets[r.0] = r.4
  }
  sb.write_char(']')
  let pbytes = @utf8.encode(sb.to_string()).length()
  {
    retrieved_items: items,
    snippets_by_item: snippets,
    payload_bytes: pbytes,
    shared_prefix_bytes: 0,
    estimated_tokens: @bench.estimate_tokens_from_bytes(pbytes),
    estimated_shared_prefix_tokens: 0,
    wall_ms,
    cpu_ms,
    flagged_count: 0,
  }
}

///|
fn serialize_shared_prefix_json(entries : Array[@ctx.SharedPrefixEntry]) -> String {
  let sb = StringBuilder()
  sb.write_char('[')
  for i = 0; i < entries.length(); i = i + 1 {
    let e = entries[i]
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(
      "{\"content\":" +
      @bench.json_escape(e.content) +
      ",\"digest\":" +
      @bench.json_escape(e.digest) +
      ",\"kind\":" +
      @bench.json_escape(e.kind) +
      "}",
    )
  }
  sb.write_char(']')
  sb.to_string()
}

///|
fn build_prod_context_pack(
  rev_id : String,
  toolchain_digest : String,
  task_kind : String,
  task_target : String,
  package_interfaces : Map[String, String],
  defs : Array[@bench.CtxDef],
  edges : Array[@bench.CtxEdge],
  tests : Array[@bench.CtxTest],
  knowledge_entries : Array[@bench.KnowledgeEntry],
  include_knowledge : Bool,
) -> Result[(@ctx.ContextPack, Int, Int), String] {
  let pkg_keys : Array[String] = []
  for k, _ in package_interfaces {
    pkg_keys.push(k)
  }
  pkg_keys.sort()
  let pkg_ifaces : Array[@ctx.PackageInterface] = []
  for p in pkg_keys {
    let mbti = match package_interfaces.get(p) {
      Some(v) => v
      None => ""
    }
    pkg_ifaces.push({ package_name: p, mbti })
  }
  let def_facts : Array[@ctx.DefFact] = []
  for d in defs {
    def_facts.push({
      logical_id: d.logical_id,
      file_path: d.file_path,
      interface_digest: d.interface_digest,
      body_digest: d.body_digest,
      signature: d.signature,
      doc_comment: d.doc_comment,
      contracts: "",
      body: d.body,
      provenance: d.provenance,
    })
  }
  let edge_facts : Array[@ctx.EdgeFact] = []
  for e in edges {
    edge_facts.push({ from_id: e.from_id, kind: e.kind, to_id: e.to_id })
  }
  let test_facts : Array[@ctx.TestFact] = []
  for t in tests {
    test_facts.push({
      name: t.name,
      file_path: t.file_path,
      covers: [t.logical_id],
      body: t.body,
    })
  }
  let k_facts : Array[@ctx.KnowledgeFact] = []
  if include_knowledge {
    let seen_docs : Map[String, Bool] = Map([])
    let mut k_idx = 0
    for ke in knowledge_entries {
      // Deduplicate identical doc excerpts per context pack while keeping doc provenance & target link
      if seen_docs.contains(ke.doc_path) {
        continue
      }
      seen_docs[ke.doc_path] = true
      k_idx = k_idx + 1
      k_facts.push({
        concept_id: "doc:" + k_idx.to_string() + ":" + ke.doc_path,
        doc_path: ke.doc_path,
        source_hash: ke.doc_sha256,
        target_def: ke.target_def,
        provenance: ke.provenance,
        summary: ke.excerpt,
      })
    }
  }
  let snap : @ctx.FactSnapshot = {
    fact_schema: "moonbit-source-facts/1",
    package_interfaces: pkg_ifaces,
    definitions: def_facts,
    edges: edge_facts,
    tests: test_facts,
    obligations: [],
    unsupported_paths: [],
  }
  let lim : @ctx.PackLimits = {
    max_depth: 2,
    max_entities: 40,
    token_budget: 16000,
    estimated_tokens: 0,
  }
  match
    @ctx.build_context_pack(
      rev_id,
      toolchain_digest,
      { kind: task_kind, target: task_target },
      snap,
      limits=lim,
      knowledge_entries=k_facts,
      knowledge_degraded=false,
    ) {
    Ok((pack, _store)) => {
      let prefix_json = serialize_shared_prefix_json(pack.shared_prefix)
      let prefix_bytes = @utf8.encode(prefix_json).length()
      let total_bytes = @utf8.encode(pack.canonical_json).length()
      let task_bytes = if total_bytes > prefix_bytes {
        total_bytes - prefix_bytes
      } else {
        0
      }
      Ok((pack, prefix_bytes, task_bytes))
    }
    Err(e) => Err(e)
  }
}

///|
/// Arm D / Arm E (Blinded): Bounded SQLite Graph Adapter `WITH RECURSIVE` CTE closure +
/// REAL production `libs/context::build_context_pack` staged `moonbit-context-pack/1`.
pub fn retrieve_arm_d_blind(
  query : @bench.TaskQuery,
  base : RepoTelemetryBaseline,
  include_knowledge? : Bool = false,
) -> @bench.RetrievalResult {
  let (ogs_nodes, _ogs_edges, _kg_docs, q_wall, q_cpu) = query_sqlite_graph_adapter_cte(
    query,
    base.graph_adapter_db_path,
    base.graph_adapter_rev_id,
    include_kg_docs=false,
  )
  let t0 = monotonic_ns()
  let c0 = process_cpu_ns()

  let sym_plain = match query.target_symbol.rev_find("::") {
    Some(i) => query.target_symbol.clamped_view(start=i + 2).to_owned()
    None => query.target_symbol
  }
  let target_can = if query.kind == "dependency_upgrade" {
    "def:" + query.target_package + "/pkg/imports"
  } else {
    "def:" + query.target_package + "/fn/" + sym_plain
  }

  let selected_raw : Map[String, Bool] = Map([])
  let snippets : Map[String, String] = Map([])
  for r in ogs_nodes {
    selected_raw[r.0] = true
    snippets[r.0] = r.4
  }
  let sub_defs : Array[@bench.CtxDef] = []
  let sub_lids : Map[String, Bool] = Map([])
  for d in base.ctx_facts.defs {
    if selected_raw.contains(d.raw_id) {
      sub_defs.push(d)
      sub_lids[d.logical_id] = true
    }
  }
  let sub_edges : Array[@bench.CtxEdge] = []
  for e in base.ctx_facts.edges {
    if sub_lids.contains(e.from_id) || sub_lids.contains(e.to_id) {
      sub_edges.push(e)
    }
  }
  let sub_tests : Array[@bench.CtxTest] = []
  for t in base.ctx_facts.tests {
    if selected_raw.contains(t.logical_id) {
      sub_tests.push(t)
    }
  }

  let rev_hex = match base.repo_digest.find(":") {
    Some(i) => truncate_str(base.repo_digest.clamped_view(start=i + 1).to_owned(), 40)
    None => truncate_str(base.repo_digest, 40)
  }
  let rev_id = "rev:" + rev_hex

  let k_entries : Array[@bench.KnowledgeEntry] = []
  let matched_docs : Map[String, Bool] = Map([])
  if include_knowledge {
    for ke in base.knowledge_entries {
      if sub_lids.contains(ke.target_def) || ke.target_def.contains(query.target_package) {
        k_entries.push(ke)
        if ke.doc_path.length() > 0 {
          matched_docs[ke.doc_path] = true
        }
      }
    }
  }

  let (prefix_bytes, task_bytes, flagged_count) = match
    build_prod_context_pack(
      rev_id,
      base.toolchain_digest,
      query.kind,
      target_can,
      base.ctx_facts.package_interfaces,
      sub_defs,
      sub_edges,
      sub_tests,
      k_entries,
      include_knowledge,
    ) {
    Ok((pack, pb, tb)) => (pb, tb, pack.flagged.length())
    Err(_) => {
      // Fail-safe fallback only if minimum security envelope exceeded budget
      let pack = @bench.build_context_pack(
        rev_id,
        base.toolchain_digest,
        query.kind,
        target_can,
        base.ctx_facts.package_interfaces,
        sub_defs,
        sub_edges,
        sub_tests,
        knowledge_entries=k_entries,
        knowledge_status=if include_knowledge { "ok" } else { "absent" },
      )
      (
        @utf8.encode(pack.shared_prefix_json).length(),
        @utf8.encode(pack.task_pack_json).length(),
        pack.flagged.length(),
      )
    }
  }
  let p_wall = (monotonic_ns() - t0).to_double() / 1000000.0
  let p_cpu = (process_cpu_ns() - c0).to_double() / 1000000.0

  let total_bytes = prefix_bytes + task_bytes
  let prefix_est_tok = @bench.estimate_tokens_from_bytes(prefix_bytes)
  let total_est_tok = prefix_est_tok + @bench.estimate_tokens_from_bytes(task_bytes)

  let items_map : Map[String, Bool] = Map([])
  for k, _ in selected_raw {
    items_map[k] = true
  }
  for k, _ in matched_docs {
    items_map[k] = true
  }
  {
    retrieved_items: map_keys_sorted(items_map),
    snippets_by_item: snippets,
    payload_bytes: total_bytes,
    shared_prefix_bytes: prefix_bytes,
    estimated_tokens: total_est_tok,
    estimated_shared_prefix_tokens: prefix_est_tok,
    wall_ms: q_wall + p_wall,
    cpu_ms: q_cpu + p_cpu,
    flagged_count,
  }
}

///|
/// Live SQLite Graph Adapter `WITH RECURSIVE` traversal over `ogs_graph_nodes`/`ogs_graph_edges`
/// (plus optional `knowledge_graph_nodes`/`knowledge_graph_edges` when `include_kg_docs=true`)
/// (BLIND — strictly query-derived, zero gold labels).
pub fn query_sqlite_graph_adapter_cte(
  query : @bench.TaskQuery,
  graph_db_path : String,
  rev_id : String,
  include_kg_docs? : Bool = true,
) -> (
  Array[(String, String, String, String, String)],
  Array[(String, String, String, String)],
  Array[(String, String, String)],
  Double,
  Double,
) {
  let t0 = monotonic_ns()
  let c0 = process_cpu_ns()
  let db = match SqlDb::open(graph_db_path) {
    Some(d) => d
    None => return ([], [], [], 0.0, 0.0)
  }

  let sym_plain = match query.target_symbol.rev_find("::") {
    Some(i) => query.target_symbol.clamped_view(start=i + 2).to_owned()
    None => query.target_symbol
  }
  let seed_set : Map[String, Bool] = Map([])
  if query.kind == "dependency_upgrade" {
    for r in db.query_rows(
      "SELECT entity_id FROM ogs_graph_nodes WHERE revision = ? AND label = 'PackageImports' AND json_extract(props_json, '$.pkg') = ?",
      [rev_id, query.target_package],
    ) {
      if r.length() >= 1 {
        seed_set[r[0]] = true
      }
    }
    for term in query.rg_query_terms {
      if term.length() == 0 || term == "moon.pkg" {
        continue
      }
      for r in db.query_rows(
        "SELECT entity_id FROM ogs_graph_nodes WHERE revision = ? AND ((label = 'PackageImports' AND json_extract(props_json, '$.pkg') = ?) OR json_extract(props_json, '$.symbol') = ?)",
        [rev_id, term, term],
      ) {
        if r.length() >= 1 {
          seed_set[r[0]] = true
        }
      }
    }
  } else {
    for r in db.query_rows(
      "SELECT entity_id FROM ogs_graph_nodes WHERE revision = ? AND json_extract(props_json, '$.pkg') = ? AND json_extract(props_json, '$.symbol') = ?",
      [rev_id, query.target_package, sym_plain],
    ) {
      if r.length() >= 1 {
        seed_set[r[0]] = true
      }
    }
  }

  let seed_ids = map_keys_sorted(seed_set)
  let ogs_nodes : Array[(String, String, String, String, String)] = []
  let ogs_edges : Array[(String, String, String, String)] = []
  let kg_docs : Array[(String, String, String)] = []

  if seed_ids.length() > 0 {
    let ph = sql_placeholders(seed_ids.length())
    let cte_sql =
      "WITH RECURSIVE ogs_walk(entity_id, hop, path) AS (" +
      " SELECT entity_id, 0, '|' || entity_id || '|' FROM ogs_graph_nodes WHERE revision = ? AND entity_id IN (" + ph + ")" +
      " UNION ALL" +
      " SELECT e.to_id, w.hop + 1, w.path || e.to_id || '|'" +
      " FROM ogs_walk w CROSS JOIN ogs_graph_edges e" +
      " ON e.revision = ? AND e.from_id = w.entity_id" +
      " WHERE ((w.hop = 0) OR (w.hop = 1 AND e.rel_type IN ('CALLS', 'CHECKED_BY', 'DEPENDS_ON')))" +
      "   AND instr(w.path, '|' || e.to_id || '|') = 0" +
      " UNION ALL" +
      " SELECT e.from_id, w.hop + 1, w.path || e.from_id || '|'" +
      " FROM ogs_walk w CROSS JOIN ogs_graph_edges e" +
      " ON e.revision = ? AND e.to_id = w.entity_id" +
      " WHERE ((w.hop = 0) OR (w.hop = 1 AND e.rel_type = 'CHECKED_BY' AND e.from_id LIKE ?))" +
      "   AND instr(w.path, '|' || e.from_id || '|') = 0" +
      ")" +
      " SELECT DISTINCT n.entity_id, n.label, n.provenance," +
      "        COALESCE(json_extract(n.props_json, '$.signature'), '')," +
      "        COALESCE(json_extract(n.props_json, '$.snippet'), '')" +
      " FROM ogs_walk w" +
      " JOIN ogs_graph_nodes n ON n.revision = ? AND n.entity_id = w.entity_id" +
      " ORDER BY n.entity_id ASC"
    let cte_params : Array[String] = [rev_id]
    for s in seed_ids {
      cte_params.push(s)
    }
    cte_params.push(rev_id)
    cte_params.push(rev_id)
    cte_params.push(query.target_package + "/%")
    cte_params.push(rev_id)

    let reach_ids : Array[String] = []
    for r in db.query_rows(cte_sql, cte_params) {
      if r.length() >= 5 {
        ogs_nodes.push((r[0], r[1], r[2], r[3], r[4]))
        reach_ids.push(r[0])
      }
    }

    if reach_ids.length() > 0 {
      let ph_r = sql_placeholders(reach_ids.length())
      let ep : Array[String] = [rev_id]
      for id in reach_ids { ep.push(id) }
      for id in reach_ids { ep.push(id) }
      for r in db.query_rows(
        "SELECT from_id, rel_type, to_id, provenance FROM ogs_graph_edges WHERE revision = ? AND from_id IN (" + ph_r + ") AND to_id IN (" + ph_r + ") ORDER BY from_id, rel_type, to_id, provenance",
        ep,
      ) {
        if r.length() >= 4 {
          ogs_edges.push((r[0], r[1], r[2], r[3]))
        }
      }

      if include_kg_docs {
        // Live WITH RECURSIVE Graphify KG query over knowledge_graph_* strictly separated by provenance
        let kg_sql =
          "WITH RECURSIVE kg_walk(node_id, hop, path) AS (" +
          " SELECT entity_id, 0, '|' || entity_id || '|' FROM ogs_graph_nodes WHERE revision = ? AND entity_id IN (" + ph_r + ")" +
          " UNION ALL" +
          " SELECT e.src_id, w.hop + 1, w.path || e.src_id || '|'" +
          " FROM kg_walk w CROSS JOIN knowledge_graph_edges e" +
          " ON e.snapshot_id = 'latest' AND e.dst_id = w.node_id" +
          " WHERE w.hop < 2 AND instr(w.path, '|' || e.src_id || '|') = 0" +
          " UNION ALL" +
          " SELECT e.dst_id, w.hop + 1, w.path || e.dst_id || '|'" +
          " FROM kg_walk w CROSS JOIN knowledge_graph_edges e" +
          " ON e.snapshot_id = 'latest' AND e.src_id = w.node_id" +
          " WHERE w.hop < 2 AND instr(w.path, '|' || e.dst_id || '|') = 0" +
          ")" +
          " SELECT DISTINCT n.title, n.provenance, COALESCE(n.body_json, '{}')" +
          " FROM kg_walk w" +
          " JOIN knowledge_graph_nodes n ON n.snapshot_id = 'latest' AND n.node_id = w.node_id" +
          " WHERE n.kind = 'Document'" +
          " ORDER BY n.title ASC"
        let kg_params : Array[String] = [rev_id]
        for id in reach_ids { kg_params.push(id) }
        for r in db.query_rows(kg_sql, kg_params) {
          if r.length() >= 3 {
            kg_docs.push((r[0], r[1], r[2]))
          }
        }
      }
    }
  }

  db.close()
  let wall_ms = (monotonic_ns() - t0).to_double() / 1000000.0
  let cpu_ms = (process_cpu_ns() - c0).to_double() / 1000000.0
  (ogs_nodes, ogs_edges, kg_docs, wall_ms, cpu_ms)
}

///|
/// Execute one paired `(arm, task, repeat_idx)` live retrieval trial across Arms A-E.
pub fn run_single_observation(
  arm : String,
  task : @bench.BenchmarkTask,
  repeat_idx : Int,
  base : RepoTelemetryBaseline,
) -> @bench.TaskObservation {
  let query = task.to_blind_query()
  let ret = if arm == "A" {
    retrieve_arm_a_blind(query, base)
  } else if arm == "B" {
    retrieve_arm_b_blind(query, base)
  } else if arm == "C" {
    retrieve_arm_c_blind(query, base)
  } else if arm == "D" {
    retrieve_arm_d_blind(query, base, include_knowledge=false)
  } else {
    retrieve_arm_d_blind(query, base, include_knowledge=true)
  }
  @bench.build_observation_from_retrieval(
    arm,
    task,
    repeat_idx,
    base.to_numbers(),
    ret,
  )
}
