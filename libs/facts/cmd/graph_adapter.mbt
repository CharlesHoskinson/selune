///|
/// Pure-MoonBit SQLite Graph Adapter for Neo4j OGS 1.1.0 ontology storage,
/// revision-scoped OGS graph projection/traversal/pattern-matching, and
/// Graphify knowledge graph storage/querying — zero external Neo4j server.

///|
struct GraphTraverseHit {
  entity_id : String
  label : String
  hop : Int
  via_rel : String
  provenance : String
  props_json : String
  path : String
}

///|
struct GraphPatternMatch {
  src_id : String
  src_label : String
  src_provenance : String
  rel_type : String
  edge_provenance : String
  dst_id : String
  dst_label : String
  dst_provenance : String
  edge_props_json : String
}

///|
struct KgNodeInput {
  node_id : String
  kind : String
  title : String
  provenance : String
  body_json : String
}

///|
struct KgEdgeInput {
  src_id : String
  rel : String
  dst_id : String
  provenance : String
  props_json : String
}

///|
struct KgQueryResult {
  snapshot_id : String
  revision : String
  manifest_digest : String
  knowledge_digest : String
  target_entity_id : String
  nodes : Array[KgNodeInput]
  edges : Array[KgEdgeInput]
  describes_links : Array[KgEdgeInput]
  hops_by_node : Map[String, Int]
}

///|
fn is_forbidden_proves_rel(rel : String) -> Bool {
  let low = rel.trim().to_owned().to_lower()
  low == "proves" || low == "verifies"
}

///|
fn check_no_merged_provenance(provenance : String, props_json : String) -> Unit raise StoreError {
  let prov = provenance.trim().to_owned()
  if prov.is_empty() || prov.contains("+") || prov.contains(",") || prov.to_lower().contains("merged") {
    raise Fact("Invalid or merged provenance rejected: '\{provenance}'")
  }
  if props_json.contains("\"merged_confidence\"") ||
    props_json.contains("\"combined_score\"") ||
    props_json.contains("\"merged_provenance\"") {
    raise Fact("Merged provenance confidence score property is forbidden")
  }
}

///|
fn validate_ogs_ontology_json(ogs_json : String) -> (String, String, String) raise StoreError {
  let doc = @json.parse(ogs_json) catch { err => raise Fact("Invalid OGS JSON: \{err}") }
  let obj = match doc {
    Object(m) => m
    _ => raise Fact("OGS ontology document must be a JSON object")
  }
  let oid = json_get_str(obj, "id")
  let version = json_get_str(obj, "version")
  let schema_uri = match obj.get("schema") {
    Some(String(s)) => s
    _ => json_get_str(obj, "$schema")
  }
  if oid.is_empty() || version.is_empty() || schema_uri.is_empty() {
    raise Fact("OGS ontology JSON requires non-empty id, version, and schema/$schema")
  }
  // Validate relationships block (OGS 1.1.0 object map or list): strictly reject unqualified PROVES/VERIFIES
  match obj.get("relationships") {
    Some(Object(rm)) =>
      for _, rv in rm {
        match rv {
          Object(rel_obj) => {
            let rt = match rel_obj.get("type") {
              Some(String(s)) => s
              _ => json_get_str(rel_obj, "rel_type")
            }
            if is_forbidden_proves_rel(rt) {
              raise Fact("INVARIANT VIOLATION: OGS ontology contains forbidden unqualified relationship '\{rt}'")
            }
          }
          _ => ()
        }
      }
    Some(Array(arr)) =>
      for item in arr {
        match item {
          Object(rel_obj) => {
            let rt = match rel_obj.get("type") {
              Some(String(s)) => s
              _ => json_get_str(rel_obj, "rel_type")
            }
            if is_forbidden_proves_rel(rt) {
              raise Fact("INVARIANT VIOLATION: OGS ontology contains forbidden unqualified relationship '\{rt}'")
            }
          }
          _ => ()
        }
      }
    _ => ()
  }
  (oid, schema_uri, version)
}

///|
fn adapter_prepare(db : Int, sql : String) -> Int raise StoreError {
  let st = sql_prepare(db, sql)
  if st < 0 {
    raise DbError("SQLite prepare failed: " + sql_errmsg(db))
  }
  st
}

///|
fn adapter_step_done(db : Int, stmt : Int) -> Unit raise StoreError {
  for attempt = 0; attempt < 60; attempt = attempt + 1 {
    let rc = sql_step(stmt)
    if rc == 101 || rc == 0 {
      return
    }
    if is_sqlite_busy_rc(rc) {
      host_sleep_ms(if attempt < 15 { (attempt + 1) * 4 } else { 40 })
      continue
    }
    raise DbError("SQLite step error (\{rc}): " + sql_errmsg(db))
  }
  raise DbError("SQLite step timed out under busy contention")
}

///|
fn adapter_exec(db : Int, sql : String) -> Unit raise StoreError {
  for attempt = 0; attempt < 60; attempt = attempt + 1 {
    let rc = sql_exec(db, sql)
    if rc == 0 {
      return
    }
    if is_sqlite_busy_rc(rc) {
      host_sleep_ms(if attempt < 15 { (attempt + 1) * 4 } else { 40 })
      continue
    }
    raise DbError("SQLite exec error (\{rc}): " + sql_errmsg(db))
  }
  raise DbError("SQLite exec timed out under busy contention")
}

///|
/// Store and validate a Neo4j OGS 1.1.0 ontology definition inside SQLite (`ogs_ontology_meta`).
/// Rejects any ontology declaring unqualified `PROVES` or `VERIFIES` relationships.
fn store_ogs_ontology(
  db : Int,
  ontology_id : String,
  schema_uri : String,
  version : String,
  ogs_json : String,
  ogs_digest : String,
  updated_at_unix_s? : Int64,
) -> String raise StoreError {
  let (parsed_id, parsed_schema, parsed_ver) = validate_ogs_ontology_json(ogs_json)
  let eff_id = if ontology_id.is_empty() { parsed_id } else { ontology_id }
  let eff_schema = if schema_uri.is_empty() { parsed_schema } else { schema_uri }
  let eff_ver = if version.is_empty() { parsed_ver } else { version }
  if eff_id.is_empty() || eff_schema.is_empty() || eff_ver.is_empty() {
    raise Fact("store_ogs_ontology requires non-empty ontology_id, schema_uri, and version")
  }
  let eff_digest = if ogs_digest.is_empty() {
    "sha256:" + @facts.sha256_utf8_hex(ogs_json)
  } else {
    ogs_digest
  }
  let now_s = match updated_at_unix_s {
    Some(v) => v
    None => host_time_unix_s()
  }
  let st = adapter_prepare(
    db,
    "INSERT INTO ogs_ontology_meta(ontology_id, schema_uri, version, ogs_json, ogs_digest, updated_at_unix_s) VALUES (?, ?, ?, ?, ?, ?) ON CONFLICT(ontology_id) DO UPDATE SET schema_uri=excluded.schema_uri, version=excluded.version, ogs_json=excluded.ogs_json, ogs_digest=excluded.ogs_digest, updated_at_unix_s=excluded.updated_at_unix_s",
  )
  defer sql_finalize(st)
  ignore(sql_bind_text(st, 1, eff_id))
  ignore(sql_bind_text(st, 2, eff_schema))
  ignore(sql_bind_text(st, 3, eff_ver))
  ignore(sql_bind_text(st, 4, ogs_json))
  ignore(sql_bind_text(st, 5, eff_digest))
  ignore(sql_bind_int64(st, 6, now_s))
  adapter_step_done(db, st)
  eff_digest
}

///|
/// Upsert a single node in the SQLite OGS graph adapter table (`ogs_graph_nodes`).
fn upsert_ogs_node(
  db : Int,
  revision : String,
  entity_id : String,
  label : String,
  provenance : String,
  props_json : String,
) -> Unit raise StoreError {
  if revision.is_empty() || entity_id.is_empty() || label.is_empty() {
    raise Fact("upsert_ogs_node requires non-empty revision, entity_id, and label")
  }
  check_no_merged_provenance(provenance, props_json)
  let st = adapter_prepare(
    db,
    "INSERT OR REPLACE INTO ogs_graph_nodes(revision, entity_id, label, provenance, props_json) VALUES (?, ?, ?, ?, ?)",
  )
  defer sql_finalize(st)
  ignore(sql_bind_text(st, 1, revision))
  ignore(sql_bind_text(st, 2, entity_id))
  ignore(sql_bind_text(st, 3, label))
  ignore(sql_bind_text(st, 4, provenance))
  ignore(sql_bind_text(st, 5, props_json))
  adapter_step_done(db, st)
}

///|
/// Upsert a single directed edge in the SQLite OGS graph adapter table (`ogs_graph_edges`).
/// Rejects unqualified `PROVES` / `proves` edges and merged provenance scores.
fn upsert_ogs_edge(
  db : Int,
  revision : String,
  from_id : String,
  rel_type : String,
  to_id : String,
  provenance : String,
  props_json : String,
) -> Unit raise StoreError {
  if revision.is_empty() || from_id.is_empty() || rel_type.is_empty() || to_id.is_empty() {
    raise Fact("upsert_ogs_edge requires non-empty revision, from_id, rel_type, and to_id")
  }
  if is_forbidden_proves_rel(rel_type) {
    raise Fact("INVARIANT VIOLATION: unqualified '\{rel_type}' edge forbidden in SQLite OGS graph adapter")
  }
  check_no_merged_provenance(provenance, props_json)
  let st = adapter_prepare(
    db,
    "INSERT OR REPLACE INTO ogs_graph_edges(revision, from_id, rel_type, to_id, provenance, props_json) VALUES (?, ?, ?, ?, ?, ?)",
  )
  defer sql_finalize(st)
  ignore(sql_bind_text(st, 1, revision))
  ignore(sql_bind_text(st, 2, from_id))
  ignore(sql_bind_text(st, 3, rel_type))
  ignore(sql_bind_text(st, 4, to_id))
  ignore(sql_bind_text(st, 5, provenance))
  ignore(sql_bind_text(st, 6, props_json))
  adapter_step_done(db, st)
}

///|
/// Project all revision-scoped entities and edges from the fact store (`entities`/`edges`)
/// into the SQLite OGS graph adapter tables (`ogs_graph_nodes` / `ogs_graph_edges`).
fn project_ogs_graph(db : Int, revision : String) -> (Int, Int) raise StoreError {
  if revision.is_empty() {
    raise Fact("project_ogs_graph requires non-empty revision")
  }
  adapter_exec(db, "SAVEPOINT sp_project_ogs_graph;")
  errdefer ignore(sql_exec(db, "ROLLBACK TO SAVEPOINT sp_project_ogs_graph; RELEASE SAVEPOINT sp_project_ogs_graph;"))
  let del_e = adapter_prepare(db, "DELETE FROM ogs_graph_edges WHERE revision = ?")
  defer sql_finalize(del_e)
  ignore(sql_bind_text(del_e, 1, revision))
  adapter_step_done(db, del_e)

  let del_n = adapter_prepare(db, "DELETE FROM ogs_graph_nodes WHERE revision = ?")
  defer sql_finalize(del_n)
  ignore(sql_bind_text(del_n, 1, revision))
  adapter_step_done(db, del_n)

  let ins_n = adapter_prepare(
    db,
    "INSERT OR REPLACE INTO ogs_graph_nodes(revision, entity_id, label, provenance, props_json) SELECT revision, entity_id, entity_type, provenance, properties_json FROM entities WHERE revision = ?",
  )
  defer sql_finalize(ins_n)
  ignore(sql_bind_text(ins_n, 1, revision))
  adapter_step_done(db, ins_n)
  let node_count = sql_changes(db)

  let ins_e = adapter_prepare(
    db,
    "INSERT OR REPLACE INTO ogs_graph_edges(revision, from_id, rel_type, to_id, provenance, props_json) SELECT revision, from_id, rel_type, to_id, provenance, properties_json FROM edges WHERE revision = ?",
  )
  defer sql_finalize(ins_e)
  ignore(sql_bind_text(ins_e, 1, revision))
  adapter_step_done(db, ins_e)
  let edge_count = sql_changes(db)

  adapter_exec(db, "RELEASE SAVEPOINT sp_project_ogs_graph;")
  (node_count, edge_count)
}

///|
/// Real SQLite `WITH RECURSIVE` graph traversal with cycle prevention (`instr(path, ...)=0`)
/// returning reachable nodes, hop distance, edge type, and strictly non-merged provenance.
fn graph_traverse_cte(
  db : Int,
  revision : String,
  start_id : String,
  max_hops : Int,
  rel_filter : String?,
) -> Array[GraphTraverseHit] raise StoreError {
  if revision.is_empty() || start_id.is_empty() {
    raise Fact("graph_traverse_cte requires non-empty revision and start_id")
  }
  let capped_hops = if max_hops < 0 { 0 } else if max_hops > 32 { 32 } else { max_hops }
  let norm_rel : String? = match rel_filter {
    Some(r) => if r.trim().is_empty() || r == "*" { None } else { Some(r.trim().to_owned()) }
    None => None
  }
  let sql =
    "WITH RECURSIVE walk(entity_id, hop, via_rel, provenance, path) AS (" +
    " SELECT ?2, 0, 'ROOT', COALESCE((SELECT provenance FROM ogs_graph_nodes WHERE revision = ?1 AND entity_id = ?2 LIMIT 1), 'compiler_resolved'), '|' || ?2 || '|'" +
    " UNION ALL" +
    " SELECT e.to_id, w.hop + 1, e.rel_type, e.provenance, w.path || e.to_id || '|'" +
    " FROM walk w" +
    " JOIN ogs_graph_edges e ON e.revision = ?1 AND e.from_id = w.entity_id AND (?4 IS NULL OR e.rel_type = ?4)" +
    " WHERE w.hop < ?3 AND instr(w.path, '|' || e.to_id || '|') = 0" +
    ")" +
    " SELECT DISTINCT w.entity_id, COALESCE(n.label, ''), w.hop, w.via_rel, w.provenance, COALESCE(n.props_json, '{}'), w.path" +
    " FROM walk w" +
    " LEFT JOIN ogs_graph_nodes n ON n.revision = ?1 AND n.entity_id = w.entity_id" +
    " WHERE w.hop > 0" +
    " ORDER BY w.hop ASC, w.entity_id ASC, w.via_rel ASC, w.provenance ASC"
  let st = adapter_prepare(db, sql)
  defer sql_finalize(st)
  ignore(sql_bind_text(st, 1, revision))
  ignore(sql_bind_text(st, 2, start_id))
  ignore(sql_bind_int64(st, 3, capped_hops.to_int64()))
  ignore(sql_bind_opt_text(st, 4, norm_rel))
  let out : Array[GraphTraverseHit] = []
  for ;; {
    let rc = sql_step(st)
    if rc == 100 {
      out.push({
        entity_id: sql_col_text(st, 0),
        label: sql_col_text(st, 1),
        hop: sql_col_int64(st, 2).to_int(),
        via_rel: sql_col_text(st, 3),
        provenance: sql_col_text(st, 4),
        props_json: sql_col_text(st, 5),
        path: sql_col_text(st, 6),
      })
    } else if rc == 101 {
      break
    } else {
      raise DbError("graph_traverse_cte step error (\{rc}): " + sql_errmsg(db))
    }
  }
  out
}

///|
/// Cypher-subset pattern matching `MATCH (a:SrcLabel)-[r:RelType]->(b:DstLabel)`
/// compiled directly to indexed SQLite joins on `ogs_graph_nodes` and `ogs_graph_edges`.
fn graph_match_pattern(
  db : Int,
  revision : String,
  src_label : String?,
  rel_type : String?,
  dst_label : String?,
) -> Array[GraphPatternMatch] raise StoreError {
  if revision.is_empty() {
    raise Fact("graph_match_pattern requires non-empty revision")
  }
  let norm_opt = fn(v : String?) -> String? {
    match v {
      Some(s) => {
        let t = s.trim().to_owned()
        if t.is_empty() || t == "*" { None } else { Some(t) }
      }
      None => None
    }
  }
  let sql =
    "SELECT a.entity_id, a.label, a.provenance, e.rel_type, e.provenance, b.entity_id, b.label, b.provenance, e.props_json" +
    " FROM ogs_graph_nodes a" +
    " JOIN ogs_graph_edges e ON e.revision = a.revision AND e.from_id = a.entity_id" +
    " JOIN ogs_graph_nodes b ON b.revision = a.revision AND b.entity_id = e.to_id" +
    " WHERE a.revision = ?1" +
    " AND (?2 IS NULL OR a.label = ?2)" +
    " AND (?3 IS NULL OR e.rel_type = ?3)" +
    " AND (?4 IS NULL OR b.label = ?4)" +
    " ORDER BY a.entity_id ASC, e.rel_type ASC, b.entity_id ASC, e.provenance ASC"
  let st = adapter_prepare(db, sql)
  defer sql_finalize(st)
  ignore(sql_bind_text(st, 1, revision))
  ignore(sql_bind_opt_text(st, 2, norm_opt(src_label)))
  ignore(sql_bind_opt_text(st, 3, norm_opt(rel_type)))
  ignore(sql_bind_opt_text(st, 4, norm_opt(dst_label)))
  let out : Array[GraphPatternMatch] = []
  for ;; {
    let rc = sql_step(st)
    if rc == 100 {
      out.push({
        src_id: sql_col_text(st, 0),
        src_label: sql_col_text(st, 1),
        src_provenance: sql_col_text(st, 2),
        rel_type: sql_col_text(st, 3),
        edge_provenance: sql_col_text(st, 4),
        dst_id: sql_col_text(st, 5),
        dst_label: sql_col_text(st, 6),
        dst_provenance: sql_col_text(st, 7),
        edge_props_json: sql_col_text(st, 8),
      })
    } else if rc == 101 {
      break
    } else {
      raise DbError("graph_match_pattern step error (\{rc}): " + sql_errmsg(db))
    }
  }
  out
}

///|
/// Store a snapshot-scoped Graphify knowledge graph in SQLite (`knowledge_graph_snapshots`,
/// `knowledge_graph_nodes`, `knowledge_graph_edges`) with strict provenance separation.
fn store_knowledge_graph(
  db : Int,
  snapshot_id : String,
  revision : String,
  manifest_digest : String,
  knowledge_digest : String,
  nodes : Array[KgNodeInput],
  edges : Array[KgEdgeInput],
  created_at_unix_s? : Int64,
) -> (Int, Int) raise StoreError {
  if snapshot_id.is_empty() || revision.is_empty() || manifest_digest.is_empty() {
    raise Fact("store_knowledge_graph requires non-empty snapshot_id, revision, and manifest_digest")
  }
  for n in nodes {
    if n.node_id.is_empty() || n.kind.is_empty() {
      raise Fact("Knowledge graph node requires non-empty node_id and kind")
    }
    check_no_merged_provenance(n.provenance, n.body_json)
  }
  for e in edges {
    if e.src_id.is_empty() || e.rel.is_empty() || e.dst_id.is_empty() {
      raise Fact("Knowledge graph edge requires non-empty src_id, rel, and dst_id")
    }
    if is_forbidden_proves_rel(e.rel) {
      raise Fact("INVARIANT VIOLATION: unqualified '\{e.rel}' edge forbidden in knowledge graph")
    }
    if e.rel == "DESCRIBES" && e.provenance == "compiler_resolved" {
      raise Fact("INVARIANT VIOLATION: DESCRIBES knowledge edge cannot claim compiler_resolved provenance")
    }
    check_no_merged_provenance(e.provenance, e.props_json)
  }
  let eff_kdig = if knowledge_digest.is_empty() {
    let sb = StringBuilder()
    sb.write_string(snapshot_id)
    sb.write_string("|")
    sb.write_string(revision)
    sb.write_string("|")
    sb.write_string(manifest_digest)
    for n in nodes {
      sb.write_string("|N:")
      sb.write_string(n.node_id)
      sb.write_string(":")
      sb.write_string(n.provenance)
    }
    for e in edges {
      sb.write_string("|E:")
      sb.write_string(e.src_id)
      sb.write_string("->")
      sb.write_string(e.rel)
      sb.write_string("->")
      sb.write_string(e.dst_id)
      sb.write_string(":")
      sb.write_string(e.provenance)
    }
    "sha256:" + @facts.sha256_utf8_hex(sb.to_string())
  } else {
    knowledge_digest
  }
  let now_s = match created_at_unix_s {
    Some(v) => v
    None => host_time_unix_s()
  }
  adapter_exec(db, "SAVEPOINT sp_store_kg;")
  errdefer ignore(sql_exec(db, "ROLLBACK TO SAVEPOINT sp_store_kg; RELEASE SAVEPOINT sp_store_kg;"))
  let del_snap = adapter_prepare(db, "DELETE FROM knowledge_graph_snapshots WHERE snapshot_id = ?")
  defer sql_finalize(del_snap)
  ignore(sql_bind_text(del_snap, 1, snapshot_id))
  adapter_step_done(db, del_snap)

  let ins_snap = adapter_prepare(
    db,
    "INSERT INTO knowledge_graph_snapshots(snapshot_id, revision, manifest_digest, knowledge_digest, created_at_unix_s) VALUES (?, ?, ?, ?, ?)",
  )
  defer sql_finalize(ins_snap)
  ignore(sql_bind_text(ins_snap, 1, snapshot_id))
  ignore(sql_bind_text(ins_snap, 2, revision))
  ignore(sql_bind_text(ins_snap, 3, manifest_digest))
  ignore(sql_bind_text(ins_snap, 4, eff_kdig))
  ignore(sql_bind_int64(ins_snap, 5, now_s))
  adapter_step_done(db, ins_snap)

  for n in nodes {
    let st_n = adapter_prepare(
      db,
      "INSERT OR REPLACE INTO knowledge_graph_nodes(snapshot_id, node_id, kind, title, provenance, body_json) VALUES (?, ?, ?, ?, ?, ?)",
    )
    defer sql_finalize(st_n)
    ignore(sql_bind_text(st_n, 1, snapshot_id))
    ignore(sql_bind_text(st_n, 2, n.node_id))
    ignore(sql_bind_text(st_n, 3, n.kind))
    ignore(sql_bind_text(st_n, 4, n.title))
    ignore(sql_bind_text(st_n, 5, n.provenance))
    ignore(sql_bind_text(st_n, 6, n.body_json))
    adapter_step_done(db, st_n)
  }

  for e in edges {
    let st_e = adapter_prepare(
      db,
      "INSERT OR REPLACE INTO knowledge_graph_edges(snapshot_id, src_id, rel, dst_id, provenance, props_json) VALUES (?, ?, ?, ?, ?, ?)",
    )
    defer sql_finalize(st_e)
    ignore(sql_bind_text(st_e, 1, snapshot_id))
    ignore(sql_bind_text(st_e, 2, e.src_id))
    ignore(sql_bind_text(st_e, 3, e.rel))
    ignore(sql_bind_text(st_e, 4, e.dst_id))
    ignore(sql_bind_text(st_e, 5, e.provenance))
    ignore(sql_bind_text(st_e, 6, e.props_json))
    adapter_step_done(db, st_e)
  }

  adapter_exec(db, "RELEASE SAVEPOINT sp_store_kg;")
  (nodes.length(), edges.length())
}

///|
/// Query a Graphify knowledge graph snapshot via SQLite `WITH RECURSIVE` traversal
/// around `target_entity_id` up to `max_hops`, returning nodes, edges, and `DESCRIBES`
/// links strictly separated by provenance from compiler facts.
fn query_knowledge_graph(
  db : Int,
  snapshot_id : String,
  target_entity_id : String,
  max_hops : Int,
) -> KgQueryResult raise StoreError {
  if snapshot_id.is_empty() || target_entity_id.is_empty() {
    raise Fact("query_knowledge_graph requires non-empty snapshot_id and target_entity_id")
  }
  let capped_hops = if max_hops < 0 { 0 } else if max_hops > 16 { 16 } else { max_hops }

  // 1. Load snapshot metadata
  let mut rev = ""
  let mut man_dig = ""
  let mut kn_dig = ""
  {
    let st_meta = adapter_prepare(
      db,
      "SELECT revision, manifest_digest, knowledge_digest FROM knowledge_graph_snapshots WHERE snapshot_id = ?",
    )
    defer sql_finalize(st_meta)
    ignore(sql_bind_text(st_meta, 1, snapshot_id))
    let rc = sql_step(st_meta)
    if rc != 100 {
      raise Fact("Knowledge graph snapshot not found: '\{snapshot_id}'")
    }
    rev = sql_col_text(st_meta, 0)
    man_dig = sql_col_text(st_meta, 1)
    kn_dig = sql_col_text(st_meta, 2)
  }

  // 2. WITH RECURSIVE neighborhood walk (cycle-safe via instr(path, ...)=0)
  let hops_by_node : Map[String, Int] = Map([])
  {
    let sql_walk =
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
    let st_w = adapter_prepare(db, sql_walk)
    defer sql_finalize(st_w)
    ignore(sql_bind_text(st_w, 1, snapshot_id))
    ignore(sql_bind_text(st_w, 2, target_entity_id))
    ignore(sql_bind_int64(st_w, 3, capped_hops.to_int64()))
    for ;; {
      let rc = sql_step(st_w)
      if rc == 100 {
        hops_by_node.set(sql_col_text(st_w, 0), sql_col_int64(st_w, 1).to_int())
      } else if rc == 101 {
        break
      } else {
        raise DbError("query_knowledge_graph walk error (\{rc}): " + sql_errmsg(db))
      }
    }
  }

  // 3. Load reachable nodes from knowledge_graph_nodes
  let nodes : Array[KgNodeInput] = []
  {
    let st_n = adapter_prepare(
      db,
      "SELECT node_id, kind, title, provenance, body_json FROM knowledge_graph_nodes WHERE snapshot_id = ? ORDER BY node_id ASC",
    )
    defer sql_finalize(st_n)
    ignore(sql_bind_text(st_n, 1, snapshot_id))
    for ;; {
      let rc = sql_step(st_n)
      if rc == 100 {
        let nid = sql_col_text(st_n, 0)
        if hops_by_node.contains(nid) {
          nodes.push({
            node_id: nid,
            kind: sql_col_text(st_n, 1),
            title: sql_col_text(st_n, 2),
            provenance: sql_col_text(st_n, 3),
            body_json: sql_col_text(st_n, 4),
          })
        }
      } else if rc == 101 {
        break
      } else {
        raise DbError("query_knowledge_graph nodes error (\{rc}): " + sql_errmsg(db))
      }
    }
  }

  // 4. Load edges within reachable neighborhood and separate DESCRIBES links
  let edges : Array[KgEdgeInput] = []
  let describes_links : Array[KgEdgeInput] = []
  {
    let st_e = adapter_prepare(
      db,
      "SELECT src_id, rel, dst_id, provenance, props_json FROM knowledge_graph_edges WHERE snapshot_id = ? ORDER BY src_id ASC, rel ASC, dst_id ASC, provenance ASC",
    )
    defer sql_finalize(st_e)
    ignore(sql_bind_text(st_e, 1, snapshot_id))
    for ;; {
      let rc = sql_step(st_e)
      if rc == 100 {
        let src_id = sql_col_text(st_e, 0)
        let rel = sql_col_text(st_e, 1)
        let dst_id = sql_col_text(st_e, 2)
        if hops_by_node.contains(src_id) && hops_by_node.contains(dst_id) {
          let edge : KgEdgeInput = {
            src_id,
            rel,
            dst_id,
            provenance: sql_col_text(st_e, 3),
            props_json: sql_col_text(st_e, 4),
          }
          edges.push(edge)
          if rel == "DESCRIBES" {
            describes_links.push(edge)
          }
        }
      } else if rc == 101 {
        break
      } else {
        raise DbError("query_knowledge_graph edges error (\{rc}): " + sql_errmsg(db))
      }
    }
  }

  {
    snapshot_id,
    revision: rev,
    manifest_digest: man_dig,
    knowledge_digest: kn_dig,
    target_entity_id,
    nodes,
    edges,
    describes_links,
    hops_by_node,
  }
}

///|
fn traverse_hit_to_json(h : GraphTraverseHit) -> Json {
  let m : Map[String, Json] = Map([])
  m.set("entity_id", Json::string(h.entity_id))
  m.set("label", Json::string(h.label))
  m.set("hop", Json::number(h.hop.to_double()))
  m.set("via_rel", Json::string(h.via_rel))
  m.set("provenance", Json::string(h.provenance))
  m.set("props_json", Json::string(h.props_json))
  m.set("path", Json::string(h.path))
  Json::object(m)
}

///|
fn pattern_match_to_json(p : GraphPatternMatch) -> Json {
  let m : Map[String, Json] = Map([])
  m.set("src_id", Json::string(p.src_id))
  m.set("src_label", Json::string(p.src_label))
  m.set("src_provenance", Json::string(p.src_provenance))
  m.set("rel_type", Json::string(p.rel_type))
  m.set("edge_provenance", Json::string(p.edge_provenance))
  m.set("dst_id", Json::string(p.dst_id))
  m.set("dst_label", Json::string(p.dst_label))
  m.set("dst_provenance", Json::string(p.dst_provenance))
  m.set("edge_props_json", Json::string(p.edge_props_json))
  Json::object(m)
}

///|
fn kg_node_to_json(n : KgNodeInput) -> Json {
  let m : Map[String, Json] = Map([])
  m.set("node_id", Json::string(n.node_id))
  m.set("kind", Json::string(n.kind))
  m.set("title", Json::string(n.title))
  m.set("provenance", Json::string(n.provenance))
  m.set("body_json", Json::string(n.body_json))
  Json::object(m)
}

///|
fn kg_edge_to_json(e : KgEdgeInput) -> Json {
  let m : Map[String, Json] = Map([])
  m.set("src_id", Json::string(e.src_id))
  m.set("rel", Json::string(e.rel))
  m.set("dst_id", Json::string(e.dst_id))
  m.set("provenance", Json::string(e.provenance))
  m.set("props_json", Json::string(e.props_json))
  Json::object(m)
}

///|
fn kg_query_result_to_json(r : KgQueryResult) -> Json {
  let m : Map[String, Json] = Map([])
  m.set("snapshot_id", Json::string(r.snapshot_id))
  m.set("revision", Json::string(r.revision))
  m.set("manifest_digest", Json::string(r.manifest_digest))
  m.set("knowledge_digest", Json::string(r.knowledge_digest))
  m.set("target_entity_id", Json::string(r.target_entity_id))
  m.set("provenance_separation", Json::string("strict_non_merged"))
  m.set("compiler_facts_merged", Json::boolean(false))
  let ns : Array[Json] = []
  for n in r.nodes {
    ns.push(kg_node_to_json(n))
  }
  let es : Array[Json] = []
  for e in r.edges {
    es.push(kg_edge_to_json(e))
  }
  let ds : Array[Json] = []
  for d in r.describes_links {
    ds.push(kg_edge_to_json(d))
  }
  let hops_map : Map[String, Json] = Map([])
  for k, v in r.hops_by_node {
    hops_map.set(k, Json::number(v.to_double()))
  }
  m.set("nodes", Json::array(ns))
  m.set("edges", Json::array(es))
  m.set("describes_links", Json::array(ds))
  m.set("hops_by_node", Json::object(hops_map))
  Json::object(m)
}

///|
fn parse_kg_nodes_json(doc : Map[String, Json]) -> Array[KgNodeInput] {
  let out : Array[KgNodeInput] = []
  match doc.get("nodes") {
    Some(Array(arr)) =>
      for item in arr {
        match item {
          Object(nm) => {
            let body_json = match nm.get("body_json") {
              Some(String(s)) => s
              Some(j) => @facts.canonical_json_string(j)
              None =>
                match nm.get("body") {
                  Some(j) => @facts.canonical_json_string(j)
                  None => "{}"
                }
            }
            out.push({
              node_id: json_get_str(nm, "node_id"),
              kind: json_get_str(nm, "kind"),
              title: json_get_str(nm, "title"),
              provenance: json_get_str(nm, "provenance"),
              body_json,
            })
          }
          _ => ()
        }
      }
    _ => ()
  }
  out
}

///|
fn parse_kg_edges_json(doc : Map[String, Json]) -> Array[KgEdgeInput] {
  let out : Array[KgEdgeInput] = []
  match doc.get("edges") {
    Some(Array(arr)) =>
      for item in arr {
        match item {
          Object(em) => {
            let props_json = match em.get("props_json") {
              Some(String(s)) => s
              Some(j) => @facts.canonical_json_string(j)
              None =>
                match em.get("props") {
                  Some(j) => @facts.canonical_json_string(j)
                  None => "{}"
                }
            }
            out.push({
              src_id: json_get_str(em, "src_id"),
              rel: json_get_str(em, "rel"),
              dst_id: json_get_str(em, "dst_id"),
              provenance: json_get_str(em, "provenance"),
              props_json,
            })
          }
          _ => ()
        }
      }
    _ => ()
  }
  out
}
