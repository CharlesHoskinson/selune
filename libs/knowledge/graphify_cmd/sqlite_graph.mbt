///|
/// SQLite Graph Adapter storage & `WITH RECURSIVE` query layer for Graphify
/// non-code knowledge graphs (`knowledge_graph_snapshots`, `knowledge_graph_nodes`,
/// `knowledge_graph_edges`) — zero external Neo4j server dependency.

///|
let default_kg_sqlite_path : String = ".agentic/knowledge_graph.sqlite"

///|
fn kg_sqlite_ddl() -> String {
  "PRAGMA foreign_keys = ON;\n" +
  "PRAGMA journal_mode = WAL;\n" +
  "PRAGMA synchronous = NORMAL;\n" +
  "CREATE TABLE IF NOT EXISTS knowledge_graph_snapshots (\n" +
  "    snapshot_id TEXT PRIMARY KEY,\n" +
  "    revision TEXT NOT NULL,\n" +
  "    manifest_digest TEXT NOT NULL,\n" +
  "    knowledge_digest TEXT NOT NULL,\n" +
  "    created_at_unix_s INTEGER NOT NULL\n" +
  ");\n" +
  "CREATE TABLE IF NOT EXISTS knowledge_graph_nodes (\n" +
  "    snapshot_id TEXT NOT NULL REFERENCES knowledge_graph_snapshots(snapshot_id) ON DELETE CASCADE,\n" +
  "    node_id TEXT NOT NULL,\n" +
  "    kind TEXT NOT NULL,\n" +
  "    title TEXT NOT NULL,\n" +
  "    provenance TEXT NOT NULL,\n" +
  "    body_json TEXT NOT NULL,\n" +
  "    PRIMARY KEY (snapshot_id, node_id)\n" +
  ");\n" +
  "CREATE TABLE IF NOT EXISTS knowledge_graph_edges (\n" +
  "    snapshot_id TEXT NOT NULL REFERENCES knowledge_graph_snapshots(snapshot_id) ON DELETE CASCADE,\n" +
  "    src_id TEXT NOT NULL,\n" +
  "    rel TEXT NOT NULL CHECK (rel != 'PROVES' AND rel != 'proves' AND lower(rel) != 'proves'),\n" +
  "    dst_id TEXT NOT NULL,\n" +
  "    provenance TEXT NOT NULL,\n" +
  "    props_json TEXT NOT NULL,\n" +
  "    PRIMARY KEY (snapshot_id, src_id, rel, dst_id, provenance)\n" +
  ");\n" +
  "CREATE INDEX IF NOT EXISTS idx_knowledge_graph_edges_src ON knowledge_graph_edges(snapshot_id, src_id, rel);\n" +
  "CREATE INDEX IF NOT EXISTS idx_knowledge_graph_edges_dst ON knowledge_graph_edges(snapshot_id, dst_id, rel);\n"
}

///|
fn is_valid_kg_sqlite_provenance(p : String) -> Bool {
  p == @know.knowledge_provenance ||
  p == @know.llm_knowledge_provenance ||
  p == "doc_extracted" ||
  p == "human_asserted"
}

///|
fn kg_step_done(db : Int, stmt : Int) -> Result[Unit, String] {
  let rc = kg_sql_step(stmt)
  if rc == 101 || rc == 0 {
    Ok(())
  } else {
    Err("SQLite step error (\{rc}): " + kg_sql_errmsg(db))
  }
}

///|
/// Persist a Graphify `IngestReport` directly into SQLite graph adapter tables
/// (`knowledge_graph_snapshots`, `knowledge_graph_nodes`, `knowledge_graph_edges`),
/// keeping non-merged provenance (`doc_extracted` / `parser_extracted` / `llm_inferred`).
fn persist_ingest_report_to_sqlite(
  db_path : String,
  snapshot_id : String,
  revision : String,
  manifest_digest : String,
  rep : IngestReport,
) -> Result[(Int, Int), String] {
  let parent = dirname_posix(db_path)
  if parent != "." && parent.length() > 0 {
    ignore(host_mkdir_p(parent))
  }
  let db = kg_sql_open(db_path)
  if db < 0 {
    return Err("Failed to open SQLite knowledge graph DB at " + db_path)
  }
  defer kg_sql_close(db)
  if kg_sql_exec(db, kg_sqlite_ddl()) != 0 {
    return Err("Failed to initialize knowledge graph DDL: " + kg_sql_errmsg(db))
  }
  if kg_sql_exec(db, "BEGIN IMMEDIATE;") != 0 {
    return Err("Failed to begin SQLite tx: " + kg_sql_errmsg(db))
  }
  let rollback_err = fn(msg : String) -> Result[(Int, Int), String] {
    ignore(kg_sql_exec(db, "ROLLBACK;"))
    Err(msg)
  }

  let eff_snap = if snapshot_id.is_empty() { "latest" } else { snapshot_id }
  let eff_rev = if revision.is_empty() { "rev:workspace" } else { revision }
  let eff_man = if manifest_digest.is_empty() { rep.layer_digest } else { manifest_digest }

  // Replace existing snapshot cleanly (ON DELETE CASCADE removes old nodes/edges)
  let st_del = kg_sql_prepare(db, "DELETE FROM knowledge_graph_snapshots WHERE snapshot_id = ?")
  if st_del < 0 {
    return rollback_err("Prepare delete snapshot failed: " + kg_sql_errmsg(db))
  }
  ignore(kg_sql_bind_text(st_del, 1, eff_snap))
  let del_res = kg_step_done(db, st_del)
  kg_sql_finalize(st_del)
  match del_res {
    Err(e) => return rollback_err(e)
    Ok(_) => ()
  }

  let st_snap = kg_sql_prepare(
    db,
    "INSERT INTO knowledge_graph_snapshots(snapshot_id, revision, manifest_digest, knowledge_digest, created_at_unix_s) VALUES (?, ?, ?, ?, ?)",
  )
  if st_snap < 0 {
    return rollback_err("Prepare insert snapshot failed: " + kg_sql_errmsg(db))
  }
  ignore(kg_sql_bind_text(st_snap, 1, eff_snap))
  ignore(kg_sql_bind_text(st_snap, 2, eff_rev))
  ignore(kg_sql_bind_text(st_snap, 3, eff_man))
  ignore(kg_sql_bind_text(st_snap, 4, rep.layer_digest))
  ignore(kg_sql_bind_int64(st_snap, 5, kg_time_unix_s()))
  let snap_res = kg_step_done(db, st_snap)
  kg_sql_finalize(st_snap)
  match snap_res {
    Err(e) => return rollback_err(e)
    Ok(_) => ()
  }

  let seen_nodes : Map[String, Bool] = Map([])
  let mut node_count = 0
  let mut edge_count = 0

  let insert_node = fn(
    nid : String,
    kind : String,
    title : String,
    prov : String,
    body_json : String,
  ) -> Result[Unit, String] {
    if !is_valid_kg_sqlite_provenance(prov) {
      return Err("Rejected non-knowledge provenance on node: " + prov)
    }
    if seen_nodes.contains(nid) {
      return Ok(())
    }
    let st = kg_sql_prepare(
      db,
      "INSERT OR REPLACE INTO knowledge_graph_nodes(snapshot_id, node_id, kind, title, provenance, body_json) VALUES (?, ?, ?, ?, ?, ?)",
    )
    if st < 0 {
      return Err("Prepare node failed: " + kg_sql_errmsg(db))
    }
    ignore(kg_sql_bind_text(st, 1, eff_snap))
    ignore(kg_sql_bind_text(st, 2, nid))
    ignore(kg_sql_bind_text(st, 3, kind))
    ignore(kg_sql_bind_text(st, 4, title))
    ignore(kg_sql_bind_text(st, 5, prov))
    ignore(kg_sql_bind_text(st, 6, body_json))
    let r = kg_step_done(db, st)
    kg_sql_finalize(st)
    match r {
      Ok(_) => {
        seen_nodes[nid] = true
        node_count = node_count + 1
        Ok(())
      }
      Err(e) => Err(e)
    }
  }

  let insert_edge = fn(
    src_id : String,
    rel : String,
    dst_id : String,
    prov : String,
    props_json : String,
  ) -> Result[Unit, String] {
    if rel.to_lower() == "proves" {
      return Err("INVARIANT VIOLATION: unqualified PROVES edge forbidden in knowledge graph")
    }
    if !is_valid_kg_sqlite_provenance(prov) {
      return Err("Rejected non-knowledge provenance on edge: " + prov)
    }
    let st = kg_sql_prepare(
      db,
      "INSERT OR REPLACE INTO knowledge_graph_edges(snapshot_id, src_id, rel, dst_id, provenance, props_json) VALUES (?, ?, ?, ?, ?, ?)",
    )
    if st < 0 {
      return Err("Prepare edge failed: " + kg_sql_errmsg(db))
    }
    ignore(kg_sql_bind_text(st, 1, eff_snap))
    ignore(kg_sql_bind_text(st, 2, src_id))
    ignore(kg_sql_bind_text(st, 3, rel))
    ignore(kg_sql_bind_text(st, 4, dst_id))
    ignore(kg_sql_bind_text(st, 5, prov))
    ignore(kg_sql_bind_text(st, 6, props_json))
    let r = kg_step_done(db, st)
    kg_sql_finalize(st)
    match r {
      Ok(_) => {
        edge_count = edge_count + 1
        Ok(())
      }
      Err(e) => Err(e)
    }
  }

  // Insert Document nodes from ingested_docs
  match rep.bundle_json {
    Object(bm) =>
      match bm.get("ingested_docs") {
        Some(Array(docs)) =>
          for d in docs {
            match d {
              Object(dm) => {
                let dp = jstr_field(dm, "doc_path")
                if !dp.is_empty() {
                  let doc_nid = "doc:" + dp
                  match insert_node(doc_nid, "Document", dp, "doc_extracted", d.stringify()) {
                    Ok(_) => ()
                    Err(e) => return rollback_err(e)
                  }
                }
              }
              _ => ()
            }
          }
        _ => ()
      }
    _ => ()
  }

  // Insert Concept nodes and CONTAINS_CONCEPT + DESCRIBES edges preserving non-merged provenance
  for e in rep.describes_edges {
    let doc_nid = "doc:" + e.doc_path
    if !e.doc_path.is_empty() && !seen_nodes.contains(doc_nid) {
      let dm : Map[String, Json] = Map([])
      dm["doc_path"] = Json::string(e.doc_path)
      match insert_node(doc_nid, "Document", e.doc_path, "doc_extracted", Json::object(dm).stringify()) {
        Ok(_) => ()
        Err(err) => return rollback_err(err)
      }
    }
    let cm : Map[String, Json] = Map([])
    cm["concept_label"] = Json::string(e.concept_label)
    cm["doc_path"] = Json::string(e.doc_path)
    cm["mention"] = Json::string(e.mention)
    match insert_node(e.concept_id, "Concept", e.concept_label, e.provenance, Json::object(cm).stringify()) {
      Ok(_) => ()
      Err(err) => return rollback_err(err)
    }
    if !e.doc_path.is_empty() {
      let cp : Map[String, Json] = Map([])
      cp["doc_path"] = Json::string(e.doc_path)
      match insert_edge(doc_nid, "CONTAINS_CONCEPT", e.concept_id, "doc_extracted", Json::object(cp).stringify()) {
        Ok(_) => ()
        Err(err) => return rollback_err(err)
      }
    }
    let ep : Map[String, Json] = Map([])
    ep["concept_label"] = Json::string(e.concept_label)
    ep["doc_path"] = Json::string(e.doc_path)
    ep["mention"] = Json::string(e.mention)
    match insert_edge(e.concept_id, e.relation, e.target_def, e.provenance, Json::object(ep).stringify()) {
      Ok(_) => ()
      Err(err) => return rollback_err(err)
    }
  }

  if kg_sql_exec(db, "COMMIT;") != 0 {
    return rollback_err("Failed to commit SQLite tx: " + kg_sql_errmsg(db))
  }
  Ok((node_count, edge_count))
}

///|
struct SqliteKgQueryOut {
  fail_open : @know.FailOpenQueryResult
  snapshot_id : String
  manifest_digest : String
  knowledge_digest : String
  reachable_nodes : Array[Json]
  traversed_edges : Int
}

///|
/// Fail-open query against the SQLite Graph Adapter knowledge graph using
/// `WITH RECURSIVE` traversal with cycle prevention and manifest digest staleness detection.
fn query_sqlite_knowledge_graph(
  db_path : String,
  snapshot_id : String,
  target_def : String,
  compiler_sig : String,
  max_hops? : Int = 2,
  expected_manifest_digest? : String,
) -> SqliteKgQueryOut {
  let empty_out = fn(state : @know.KnowledgeState, snap : String, man : String, kn : String) -> SqliteKgQueryOut {
    {
      fail_open: @know.query_fail_open(target_def, compiler_sig, state),
      snapshot_id: snap,
      manifest_digest: man,
      knowledge_digest: kn,
      reachable_nodes: [],
      traversed_edges: 0,
    }
  }
  if !host_is_file(db_path) {
    return empty_out(Unavailable("knowledge_sqlite_unavailable"), snapshot_id, "", "")
  }
  let db = kg_sql_open(db_path)
  if db < 0 {
    return empty_out(Corrupt("knowledge_sqlite_open_failed"), snapshot_id, "", "")
  }
  defer kg_sql_close(db)

  let eff_snap = if snapshot_id.is_empty() { "latest" } else { snapshot_id }
  let st_meta = kg_sql_prepare(
    db,
    "SELECT snapshot_id, manifest_digest, knowledge_digest FROM knowledge_graph_snapshots WHERE snapshot_id = ? LIMIT 1",
  )
  if st_meta < 0 {
    return empty_out(Corrupt("knowledge_sqlite_schema_corrupt"), eff_snap, "", "")
  }
  ignore(kg_sql_bind_text(st_meta, 1, eff_snap))
  let meta_rc = kg_sql_step(st_meta)
  if meta_rc != 100 {
    kg_sql_finalize(st_meta)
    return empty_out(Unavailable("knowledge_snapshot_not_found"), eff_snap, "", "")
  }
  let found_snap = kg_sql_col_text(st_meta, 0)
  let stored_man = kg_sql_col_text(st_meta, 1)
  let stored_kn = kg_sql_col_text(st_meta, 2)
  kg_sql_finalize(st_meta)

  // Manifest digest staleness check (preserves fail-open degradation!)
  match expected_manifest_digest {
    Some(exp_dig) => {
      let compare_against = if exp_dig.has_prefix("man:") { stored_man } else { stored_kn }
      let (is_stale, reason) = @know.check_manifest_knowledge_staleness(
        Some(exp_dig),
        if compare_against.is_empty() { None } else { Some(compare_against) },
      )
      if is_stale {
        return empty_out(Stale(reason), found_snap, stored_man, stored_kn)
      }
    }
    None => ()
  }

  let capped_hops = if max_hops < 1 { 1 } else if max_hops > 12 { 12 } else { max_hops }
  let walk_sql =
    "WITH RECURSIVE kg_walk(node_id, hop, path) AS (" +
    " SELECT ?2, 0, '|' || ?2 || '|'" +
    " UNION ALL" +
    " SELECT CASE WHEN e.src_id = w.node_id THEN e.dst_id ELSE e.src_id END," +
    "        w.hop + 1," +
    "        w.path || (CASE WHEN e.src_id = w.node_id THEN e.dst_id ELSE e.src_id END) || '|'" +
    " FROM kg_walk w" +
    " JOIN knowledge_graph_edges e" +
    "   ON e.snapshot_id = ?1 AND (e.src_id = w.node_id OR e.dst_id = w.node_id)" +
    " WHERE w.hop < ?3" +
    "   AND instr(w.path, '|' || (CASE WHEN e.src_id = w.node_id THEN e.dst_id ELSE e.src_id END) || '|') = 0" +
    ")" +
    " SELECT node_id, MIN(hop) FROM kg_walk GROUP BY node_id ORDER BY MIN(hop) ASC, node_id ASC"
  let st_walk = kg_sql_prepare(db, walk_sql)
  if st_walk < 0 {
    return empty_out(Corrupt("knowledge_sqlite_cte_failed"), found_snap, stored_man, stored_kn)
  }
  ignore(kg_sql_bind_text(st_walk, 1, found_snap))
  ignore(kg_sql_bind_text(st_walk, 2, target_def))
  ignore(kg_sql_bind_int64(st_walk, 3, capped_hops.to_int64()))
  let hops : Map[String, Int] = Map([])
  for ;; {
    let rc = kg_sql_step(st_walk)
    if rc == 100 {
      hops[kg_sql_col_text(st_walk, 0)] = kg_sql_col_int64(st_walk, 1).to_int()
    } else {
      break
    }
  }
  kg_sql_finalize(st_walk)

  // Fetch reachable knowledge nodes
  let reachable_nodes : Array[Json] = []
  let st_n = kg_sql_prepare(
    db,
    "SELECT node_id, kind, title, provenance, body_json FROM knowledge_graph_nodes WHERE snapshot_id = ? ORDER BY node_id ASC",
  )
  if st_n >= 0 {
    ignore(kg_sql_bind_text(st_n, 1, found_snap))
    for ;; {
      let rc = kg_sql_step(st_n)
      if rc == 100 {
        let nid = kg_sql_col_text(st_n, 0)
        match hops.get(nid) {
          Some(h) => {
            let nm : Map[String, Json] = Map([])
            nm["node_id"] = Json::string(nid)
            nm["kind"] = Json::string(kg_sql_col_text(st_n, 1))
            nm["title"] = Json::string(kg_sql_col_text(st_n, 2))
            nm["provenance"] = Json::string(kg_sql_col_text(st_n, 3))
            nm["hop"] = Json::number(h.to_double())
            reachable_nodes.push(Json::object(nm))
          }
          None => ()
        }
      } else {
        break
      }
    }
    kg_sql_finalize(st_n)
  }

  // Fetch edges in reachable subgraph and collect DESCRIBES links for target_def
  let describes_edges : Array[@know.DescribesEdge] = []
  let mut traversed_edges = 0
  let st_e = kg_sql_prepare(
    db,
    "SELECT src_id, rel, dst_id, provenance, props_json FROM knowledge_graph_edges WHERE snapshot_id = ? ORDER BY src_id ASC, rel ASC, dst_id ASC",
  )
  if st_e >= 0 {
    ignore(kg_sql_bind_text(st_e, 1, found_snap))
    for ;; {
      let rc = kg_sql_step(st_e)
      if rc == 100 {
        let src_id = kg_sql_col_text(st_e, 0)
        let rel = kg_sql_col_text(st_e, 1)
        let dst_id = kg_sql_col_text(st_e, 2)
        let prov = kg_sql_col_text(st_e, 3)
        let props_str = kg_sql_col_text(st_e, 4)
        if hops.contains(src_id) && hops.contains(dst_id) {
          traversed_edges = traversed_edges + 1
          if rel == @know.describes_relation && dst_id == target_def {
            let (lbl, dp, ment) = match (try Some(@json.parse(props_str)) catch { _ => None }) {
              Some(Object(pm)) =>
                (
                  jstr_field(pm, "concept_label", fallback=src_id),
                  jstr_field(pm, "doc_path"),
                  jstr_field(pm, "mention"),
                )
              _ => (src_id, "", "")
            }
            describes_edges.push({
              concept_id: src_id,
              concept_label: lbl,
              relation: rel,
              target_def: dst_id,
              provenance: prov,
              doc_path: dp,
              mention: ment,
            })
          }
        }
      } else {
        break
      }
    }
    kg_sql_finalize(st_e)
  }

  {
    fail_open: @know.query_fail_open(target_def, compiler_sig, Available(describes_edges)),
    snapshot_id: found_snap,
    manifest_digest: stored_man,
    knowledge_digest: stored_kn,
    reachable_nodes,
    traversed_edges,
  }
}

///|
fn parse_int_flag(s : String, fallback : Int) -> Int {
  if s.is_empty() {
    return fallback
  }
  let mut acc = 0
  for c in s.to_array() {
    if c < '0' || c > '9' {
      return fallback
    }
    acc = acc * 10 + (c.to_int() - '0'.to_int())
  }
  acc
}
