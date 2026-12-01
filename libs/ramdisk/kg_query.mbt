///|
/// Bounded Knowledge Graph Traversal, Ontology Recall, Snapshot-Coherent Branch
/// Routing, Tier 3 Recall Slice Assembly, and Hot <1 ms Benchmark
/// (`SRC-040`, `SRC-041`, `SRC-042`, `SRC-043`).

///|
#derive(Eq, Debug)
pub(all) enum KgTraversalDirection {
  Outgoing
  Incoming
  Both
}

///|
#derive(Eq, Debug)
pub(all) enum KgQueryOutcome {
  Completed
  CompletedNotFound
  LimitHopsReached
  LimitVisitedReached
  LimitEdgesReached
  LimitResultsReached
  LimitTimeBudget
  DegradedLagging(String)
}

///|
pub fn KgQueryOutcome::is_limit(self : KgQueryOutcome) -> Bool {
  match self {
    LimitHopsReached
    | LimitVisitedReached
    | LimitEdgesReached
    | LimitResultsReached
    | LimitTimeBudget => true
    Completed | CompletedNotFound | DegradedLagging(_) => false
  }
}

///|
#derive(Eq, Debug)
pub(all) struct KgCitedNode {
  node_id : String
  kind : String
  label : String
  hop : Int64
  community_id : String?
  god_rank : Double?
  source_id : String
  source_rev : String
  trust_class : TrustClass
  classes : Array[String]
}

///|
#derive(Eq, Debug)
pub(all) struct KgCitedEdge {
  src_id : String
  rel : String
  dst_id : String
  source_id : String
  source_rev : String
  trust_class : TrustClass
}

///|
#derive(Eq, Debug)
pub(all) struct KgNeighborhoodResult {
  workspace_id : String
  generation : Int64
  storage_origin : StorageOrigin
  outcome : KgQueryOutcome
  nodes : Array[KgCitedNode]
  edges : Array[KgCitedEdge]
  visited_count : Int64
  examined_edges : Int64
  max_hop_reached : Int64
}

///|
#derive(Eq, Debug)
pub(all) struct KgShortestPathResult {
  workspace_id : String
  generation : Int64
  storage_origin : StorageOrigin
  outcome : KgQueryOutcome
  found : Bool
  search_complete_within_hops : Bool
  hops : Int64
  nodes : Array[KgCitedNode]
  edges : Array[KgCitedEdge]
  visited_count : Int64
  examined_edges : Int64
}

///|
#derive(Eq, Debug)
pub(all) struct KgClassExpansionResult {
  workspace_id : String
  generation : Int64
  storage_origin : StorageOrigin
  outcome : KgQueryOutcome
  root_class_id : String
  subclasses : Array[String]
  entities : Array[KgCitedNode]
}

///|
#derive(Eq, Debug)
pub(all) struct KgTypedEntitiesResult {
  workspace_id : String
  generation : Int64
  storage_origin : StorageOrigin
  outcome : KgQueryOutcome
  class_id : String
  community_id : String?
  min_god_rank : Double?
  entities : Array[KgCitedNode]
}

///|
#derive(Eq, Debug)
pub(all) struct KgTier3RecallSlice {
  tier : ContextTier
  workspace_generation : Int64
  content : String
  admitted_count : Int
  omitted_count : Int
  quarantined_count : Int
  used_tokens : Int
  token_budget : Int
  truncated : Bool
  tier0_intact : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct KgQueryKindStats {
  kind : String
  count : Int
  p50_us : Int64
  p95_us : Int64
  p99_us : Int64
  max_us : Int64
  limit_hits : Int
  errors : Int
}

///|
#derive(Eq, Debug)
pub(all) struct KgBenchmarkReport {
  node_count : Int
  edge_count : Int
  total_queries : Int
  p50_us : Int64
  p95_us : Int64
  p99_us : Int64
  max_us : Int64
  total_limit_hits : Int
  total_errors : Int
  storage_origin : StorageOrigin
  per_kind : Array[KgQueryKindStats]
}

// ============================================================================
// Packed Row Decoding Helpers (`kg_` prefix)
// ============================================================================

///|
let kg_packed_node_cols : String = "n.god_rank, CASE WHEN n.community_id IS NULL THEN 1 ELSE 0 END, " +
  "n.node_id || char(31) || n.kind || char(31) || n.label || char(31) || " +
  "COALESCE(n.community_id, '') || char(31) || n.source_id || char(31) || " +
  "n.source_rev || char(31) || n.trust_class || char(31) || " +
  "COALESCE((SELECT GROUP_CONCAT(class_id, char(30)) FROM (SELECT et2.class_id FROM ont_entity_types et2 WHERE et2.workspace_id = n.workspace_id AND et2.entity_id = n.node_id ORDER BY et2.class_id ASC LIMIT 128)), '')"

///|
fn kg_split_sep(s : String, sep : String) -> Array[String] {
  let out : Array[String] = []
  for part in s.split(sep) {
    out.push(part.to_owned())
  }
  out
}

///|
fn kg_decode_packed_node(st : SqlStmt, hop : Int64) -> KgCitedNode {
  let rank : Double? = if st.col_is_null(0) {
    None
  } else {
    Some(st.col_double(0))
  }
  let comm_is_null = st.col_int64(1) != 0L
  let packed = st.col_text(2)
  let parts = kg_split_sep(packed, "\u001f")
  let nid = if parts.length() > 0 { parts[0] } else { "" }
  let kind = if parts.length() > 1 { parts[1] } else { "" }
  let label = if parts.length() > 2 { parts[2] } else { "" }
  let comm : String? = if comm_is_null {
    None
  } else if parts.length() > 3 {
    Some(parts[3])
  } else {
    Some("")
  }
  let src_id = if parts.length() > 4 { parts[4] } else { "" }
  let src_rev = if parts.length() > 5 { parts[5] } else { "" }
  let trust = if parts.length() > 6 {
    kg_trust_from_label(parts[6])
  } else {
    UntrustedEvidence
  }
  let classes : Array[String] = []
  if parts.length() > 7 && parts[7].length() > 0 {
    for c in parts[7].split("\u001e") {
      let cs = c.to_owned()
      if cs.length() > 0 {
        classes.push(cs)
      }
    }
    if classes.length() > 1 {
      classes.sort_by(kg_lex_cmp)
    }
  }
  {
    node_id: nid,
    kind,
    label,
    hop,
    community_id: comm,
    god_rank: rank,
    source_id: src_id,
    source_rev: src_rev,
    trust_class: trust,
    classes,
  }
}

///|
fn kg_decode_adj_row(packed : String) -> (String, String)? {
  let kv = kg_split_sep(packed, "\u001f")
  if kv.length() >= 2 {
    Some((kv[0], kv[1]))
  } else {
    None
  }
}

///|
fn kg_decode_packed_edge(
  src_id : String,
  rel : String,
  dst_id : String,
  packed : String,
) -> KgCitedEdge {
  let parts = kg_split_sep(packed, "\u001f")
  let sid = if parts.length() > 0 { parts[0] } else { "" }
  let srev = if parts.length() > 1 { parts[1] } else { "" }
  let trust = if parts.length() > 2 {
    kg_trust_from_label(parts[2])
  } else {
    UntrustedEvidence
  }
  { src_id, rel, dst_id, source_id: sid, source_rev: srev, trust_class: trust }
}

///|
fn kg_decode_batch_edge_row(packed : String) -> KgCitedEdge? {
  let parts = kg_split_sep(packed, "\u001f")
  if parts.length() < 6 {
    return None
  }
  Some({
    src_id: parts[0],
    rel: parts[1],
    dst_id: parts[2],
    source_id: parts[3],
    source_rev: parts[4],
    trust_class: kg_trust_from_label(parts[5]),
  })
}

// ============================================================================
// Prepared Query Session & Snapshot-Coherent Read Handle (`SRC-040`, `SRC-041`)
// ============================================================================

///|
/// Default maximum number of ranked `kg_nodes` index rows scanned during a
/// selective typed-entity lookup before returning `LimitVisitedReached` (`Sol M7`).
pub const DEFAULT_HOT_GRAPH_MAX_SCAN_ROWS : Int64 = 2048L

///|
/// Hard per-SQLite-step inner `LIMIT` on ranked entity index windows so no
/// single `sqlite3_step()` can scan unbounded rows before returning to the
/// outer deadline and scan-budget checks (`Sol M7`).
const KG_RANKED_SQL_CHUNK_LIMIT : Int64 = 256L

///|
pub struct KgQuerySession {
  db : SqlDb
  workspace_id : String
  storage_origin : StorageOrigin
  mut pinned_read_tx : Bool
  external_read_tx : Bool
  mut sql_interrupted : Bool
  st_begin : SqlStmt
  st_commit : SqlStmt
  st_rollback : SqlStmt
  st_meta_gen : SqlStmt
  st_meta_full : SqlStmt
  st_node : SqlStmt
  st_node_batch16 : SqlStmt
  st_out_adj_stream : SqlStmt
  st_out_adj_rel : SqlStmt
  st_out_edges_batch8 : SqlStmt
  st_out_edges_batch8_rel : SqlStmt
  st_in_edges_batch8 : SqlStmt
  st_in_edges_batch8_rel : SqlStmt
  st_out_edges_one : SqlStmt
  st_out_edges_one_rel : SqlStmt
  st_in_edges_one : SqlStmt
  st_in_edges_one_rel : SqlStmt
  st_edge_packed : SqlStmt
  st_class_exists : SqlStmt
  st_subclasses : SqlStmt
  st_subclasses_count : SqlStmt
  st_class_has_many : SqlStmt
  st_typed_small : SqlStmt
  st_typed_by_rank_first : SqlStmt
  st_typed_by_rank_next : SqlStmt
  st_typed_by_rank_null : SqlStmt
  st_typed_by_comm_rank_first : SqlStmt
  st_typed_by_comm_rank_next : SqlStmt
  st_typed_by_comm_rank_null : SqlStmt
  st_typed_exact_has_many : SqlStmt
  st_typed_exact_small : SqlStmt
  st_typed_exact_by_rank_first : SqlStmt
  st_typed_exact_by_rank_next : SqlStmt
  st_typed_exact_by_rank_null : SqlStmt
  st_typed_exact_by_comm_rank_first : SqlStmt
  st_typed_exact_by_comm_rank_next : SqlStmt
  st_typed_exact_by_comm_rank_null : SqlStmt
}

///|
fn kg_db_has_index(db : SqlDb, idx_name : String) -> Bool {
  match
    db.prepare(
      "SELECT 1 FROM sqlite_master WHERE type='index' AND name=?1;",
    ) {
    Err(_) => false
    Ok(st) => {
      defer st.finalize()
      let _ = st.bind_text(1, idx_name)
      st.step() == SQLITE_ROW
    }
  }
}

///|
fn kg_finalize_stmts(stmts : Array[SqlStmt]) -> Unit {
  for s in stmts {
    s.finalize()
  }
}

///|
/// Opens a prepared statement session for hot bounded graph & ontology queries.
/// Caller MUST invoke `session.close()` (e.g. via `defer session.close()`).
pub fn KgQuerySession::open(
  db : SqlDb,
  workspace_id : String,
  storage_origin? : StorageOrigin = RamTmpfsProjection,
  reuse_active_tx? : Bool = false,
) -> Result[KgQuerySession, DreamscapeError] {
  if reuse_active_tx && !db.in_transaction() {
    return Err(
      InvalidInput(
        "reuse_active_tx=true requires an active verified read transaction",
      ),
    )
  }
  // Prevent SQLite from rebuilding automatic temporary indexes on hot reads,
  // checking the PRAGMA return status instead of ignoring failures (`Fable #24`).
  match db.exec("PRAGMA automatic_index=OFF;") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let opened : Array[SqlStmt] = []
  let prep = fn(sql : String) -> Result[SqlStmt, DreamscapeError] {
    match db.prepare(sql) {
      Err(e) => {
        kg_finalize_stmts(opened)
        Err(e)
      }
      Ok(s) => {
        opened.push(s)
        Ok(s)
      }
    }
  }

  let st_begin = match prep("BEGIN DEFERRED;") {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  let st_commit = match prep("COMMIT;") {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  let st_rollback = match prep("ROLLBACK;") {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  let st_meta_gen = match
    prep("SELECT generation FROM kg_meta WHERE workspace_id = ?1;") {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  let st_meta_full = match
    prep(
      "SELECT generation, graph_digest, ontology_version, ranking_profile FROM kg_meta WHERE workspace_id = ?1;",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  let st_node = match
    prep(
      "SELECT " +
      kg_packed_node_cols +
      " FROM kg_nodes n WHERE n.workspace_id = ?1 AND n.node_id = ?2;",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  let st_node_batch16 = match
    prep(
      "SELECT " +
      kg_packed_node_cols +
      " FROM kg_nodes n WHERE n.workspace_id = ?1 AND n.node_id IN (?2,?3,?4,?5,?6,?7,?8,?9,?10,?11,?12,?13,?14,?15,?16,?17);",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  // Bounded streaming adjacency & edge queries enforcing SQLite LIMIT BEFORE
  // materializing high-degree hubs (`Sol Med #7`).
  let st_out_adj_stream = match
    prep(
      "SELECT rel || char(31) || dst_id" +
      " FROM kg_edges INDEXED BY idx_kg_edges_out" +
      " WHERE workspace_id = ?1 AND src_id = ?2" +
      " ORDER BY rel ASC, dst_id ASC LIMIT ?3;",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  let st_out_adj_rel = match
    prep(
      "SELECT rel || char(31) || dst_id" +
      " FROM kg_edges INDEXED BY idx_kg_edges_out" +
      " WHERE workspace_id = ?1 AND src_id = ?2 AND rel = ?3" +
      " ORDER BY dst_id ASC LIMIT ?4;",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  let st_out_edges_batch8 = match
    prep(
      "SELECT src_id || char(31) || rel || char(31) || dst_id || char(31) || source_id || char(31) || source_rev || char(31) || trust_class" +
      " FROM kg_edges INDEXED BY idx_kg_edges_out" +
      " WHERE workspace_id = ?1 AND src_id IN (?2,?3,?4,?5,?6,?7,?8,?9)" +
      " ORDER BY src_id ASC, rel ASC, dst_id ASC LIMIT ?10;",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  let st_out_edges_batch8_rel = match
    prep(
      "SELECT src_id || char(31) || rel || char(31) || dst_id || char(31) || source_id || char(31) || source_rev || char(31) || trust_class" +
      " FROM kg_edges INDEXED BY idx_kg_edges_out" +
      " WHERE workspace_id = ?1 AND src_id IN (?2,?3,?4,?5,?6,?7,?8,?9) AND rel = ?10" +
      " ORDER BY src_id ASC, dst_id ASC LIMIT ?11;",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  let st_in_edges_batch8 = match
    prep(
      "SELECT src_id || char(31) || rel || char(31) || dst_id || char(31) || source_id || char(31) || source_rev || char(31) || trust_class" +
      " FROM kg_edges INDEXED BY idx_kg_edges_in" +
      " WHERE workspace_id = ?1 AND dst_id IN (?2,?3,?4,?5,?6,?7,?8,?9)" +
      " ORDER BY dst_id ASC, rel ASC, src_id ASC LIMIT ?10;",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  let st_in_edges_batch8_rel = match
    prep(
      "SELECT src_id || char(31) || rel || char(31) || dst_id || char(31) || source_id || char(31) || source_rev || char(31) || trust_class" +
      " FROM kg_edges INDEXED BY idx_kg_edges_in" +
      " WHERE workspace_id = ?1 AND dst_id IN (?2,?3,?4,?5,?6,?7,?8,?9) AND rel = ?10" +
      " ORDER BY dst_id ASC, src_id ASC LIMIT ?11;",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  let st_out_edges_one = match
    prep(
      "SELECT src_id || char(31) || rel || char(31) || dst_id || char(31) || source_id || char(31) || source_rev || char(31) || trust_class" +
      " FROM kg_edges INDEXED BY idx_kg_edges_out" +
      " WHERE workspace_id = ?1 AND src_id = ?2" +
      " ORDER BY rel ASC, dst_id ASC LIMIT ?3;",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  let st_out_edges_one_rel = match
    prep(
      "SELECT src_id || char(31) || rel || char(31) || dst_id || char(31) || source_id || char(31) || source_rev || char(31) || trust_class" +
      " FROM kg_edges INDEXED BY idx_kg_edges_out" +
      " WHERE workspace_id = ?1 AND src_id = ?2 AND rel = ?3" +
      " ORDER BY dst_id ASC LIMIT ?4;",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  let st_in_edges_one = match
    prep(
      "SELECT src_id || char(31) || rel || char(31) || dst_id || char(31) || source_id || char(31) || source_rev || char(31) || trust_class" +
      " FROM kg_edges INDEXED BY idx_kg_edges_in" +
      " WHERE workspace_id = ?1 AND dst_id = ?2" +
      " ORDER BY rel ASC, src_id ASC LIMIT ?3;",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  let st_in_edges_one_rel = match
    prep(
      "SELECT src_id || char(31) || rel || char(31) || dst_id || char(31) || source_id || char(31) || source_rev || char(31) || trust_class" +
      " FROM kg_edges INDEXED BY idx_kg_edges_in" +
      " WHERE workspace_id = ?1 AND dst_id = ?2 AND rel = ?3" +
      " ORDER BY src_id ASC LIMIT ?4;",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  let st_edge_packed = match
    prep(
      "SELECT source_id || char(31) || source_rev || char(31) || trust_class FROM kg_edges WHERE workspace_id = ?1 AND src_id = ?2 AND rel = ?3 AND dst_id = ?4;",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  let st_class_exists = match
    prep("SELECT 1 FROM ont_classes WHERE workspace_id = ?1 AND class_id = ?2;") {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  // Enforce LIMIT INSIDE the recursive CTE so SQLite halts closure expansion
  // BEFORE sorting or joining large class hierarchies (`Sol Med #7`).
  let sub_cte_p3 = "WITH RECURSIVE sub(cid) AS (" +
    " SELECT ?2" +
    " UNION" +
    " SELECT e.child_class_id FROM ont_subclass_edges e JOIN sub s ON e.parent_class_id = s.cid WHERE e.workspace_id = ?1" +
    " LIMIT ?3" +
    ") "
  let sub_cte_p5 = "WITH RECURSIVE sub(cid) AS (" +
    " SELECT ?2" +
    " UNION" +
    " SELECT e.child_class_id FROM ont_subclass_edges e JOIN sub s ON e.parent_class_id = s.cid WHERE e.workspace_id = ?1" +
    " LIMIT ?5" +
    ") "
  let st_subclasses = match
    prep(sub_cte_p3 + "SELECT cid FROM sub ORDER BY cid ASC;") {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  let st_subclasses_count = match
    prep(sub_cte_p3 + "SELECT COUNT(*) FROM sub;") {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  let st_class_has_many = match
    prep(
      sub_cte_p3 +
      "SELECT EXISTS (SELECT 1 FROM sub s JOIN ont_entity_types et INDEXED BY idx_ont_entity_types_class ON et.workspace_id = ?1 AND et.class_id = s.cid LIMIT 1 OFFSET 256);",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  let st_typed_small = match
    prep(
      sub_cte_p5 +
      "SELECT " +
      kg_packed_node_cols +
      " FROM kg_nodes n" +
      " WHERE n.workspace_id = ?1" +
      "   AND n.node_id IN (SELECT DISTINCT et.entity_id FROM sub s JOIN ont_entity_types et INDEXED BY idx_ont_entity_types_class ON et.workspace_id = ?1 AND et.class_id = s.cid LIMIT 512)" +
      "   AND (?3 IS NULL OR n.god_rank >= ?3)" +
      " ORDER BY n.god_rank DESC, n.node_id ASC LIMIT ?4;",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  // Prefer the covering ranked indexes when present (`Sol M7`) so inner bounded
  // windows never touch the main `kg_nodes` B-tree table while scanning, while
  // still opening pre-existing read-only DBs cleanly via the base rank indexes.
  let rank_idx = if kg_db_has_index(db, "idx_kg_nodes_rank_cover") {
    "idx_kg_nodes_rank_cover"
  } else {
    "idx_kg_nodes_rank"
  }
  let comm_rank_idx = if kg_db_has_index(db, "idx_kg_nodes_comm_rank_cover") {
    "idx_kg_nodes_comm_rank_cover"
  } else {
    "idx_kg_nodes_comm_rank"
  }
  // Bounded covering-index window builder (`Sol M7`):
  // Parameter slots:
  //   ?1 = workspace_id, ?2 = class_id, ?3 = min_god_rank, ?4 = chunk_limit,
  //   ?5 = sub_cap (when with_sub), ?6 = community_id (when with_comm),
  //   ?7 = cursor_rank (mode=1), ?8 = cursor_id (mode=1,2).
  let build_ranked_window_sql = fn(
    with_sub : Bool,
    with_comm : Bool,
    mode : Int,
  ) -> String {
    let idx = if with_comm { comm_rank_idx } else { rank_idx }
    let prefix = if with_sub {
      "WITH RECURSIVE sub(cid) AS (" +
      " SELECT ?2" +
      " UNION" +
      " SELECT e.child_class_id FROM ont_subclass_edges e JOIN sub s ON e.parent_class_id = s.cid WHERE e.workspace_id = ?1" +
      " LIMIT ?5" +
      "), cand AS MATERIALIZED ("
    } else {
      "WITH cand AS MATERIALIZED ("
    }
    let comm_clause = if with_comm { " AND n.community_id = ?6" } else { "" }
    let mode_clause = if mode == 0 {
      " AND (?3 IS NULL OR n.god_rank >= ?3)" +
      " ORDER BY n.god_rank DESC, n.node_id ASC LIMIT ?4"
    } else if mode == 1 {
      " AND n.god_rank <= ?7" +
      " AND (?3 IS NULL OR n.god_rank >= ?3)" +
      " AND (n.god_rank < ?7 OR n.node_id > ?8)" +
      " ORDER BY n.god_rank DESC, n.node_id ASC LIMIT ?4"
    } else {
      " AND n.god_rank IS NULL" +
      " AND (?8 = '' OR n.node_id > ?8)" +
      " ORDER BY n.node_id ASC LIMIT ?4"
    }
    let exists_pred = if with_sub {
      "EXISTS (SELECT 1 FROM ont_entity_types et INDEXED BY idx_ont_entity_types_ent WHERE et.workspace_id = n.workspace_id AND et.entity_id = n.node_id AND et.class_id IN (SELECT cid FROM sub))"
    } else {
      "EXISTS (SELECT 1 FROM ont_entity_types et INDEXED BY idx_ont_entity_types_ent WHERE et.workspace_id = n.workspace_id AND et.entity_id = n.node_id AND et.class_id = ?2)"
    }
    prefix +
    " SELECT n.workspace_id, n.node_id, n.kind, n.label, n.community_id, n.god_rank, n.source_id, n.source_rev, n.trust_class" +
    " FROM kg_nodes n INDEXED BY " +
    idx +
    " WHERE n.workspace_id = ?1" +
    comm_clause +
    mode_clause +
    ") " +
    "SELECT " +
    kg_packed_node_cols +
    ", 1, '', 0 FROM cand n WHERE " +
    exists_pred +
    " UNION ALL " +
    "SELECT (SELECT c2.god_rank FROM cand c2 ORDER BY c2.god_rank ASC, c2.node_id DESC LIMIT 1)," +
    " 0, '', 0," +
    " IFNULL((SELECT c2.node_id FROM cand c2 ORDER BY c2.god_rank ASC, c2.node_id DESC LIMIT 1), '')," +
    " (SELECT COUNT(*) FROM cand);"
  }
  let st_typed_by_rank_first = match
    prep(build_ranked_window_sql(true, false, 0)) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  let st_typed_by_rank_next = match
    prep(build_ranked_window_sql(true, false, 1)) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  let st_typed_by_rank_null = match
    prep(build_ranked_window_sql(true, false, 2)) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  let st_typed_by_comm_rank_first = match
    prep(build_ranked_window_sql(true, true, 0)) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  let st_typed_by_comm_rank_next = match
    prep(build_ranked_window_sql(true, true, 1)) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  let st_typed_by_comm_rank_null = match
    prep(build_ranked_window_sql(true, true, 2)) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  let st_typed_exact_has_many = match
    prep(
      "SELECT EXISTS (SELECT 1 FROM ont_entity_types et INDEXED BY idx_ont_entity_types_class WHERE et.workspace_id = ?1 AND et.class_id = ?2 LIMIT 1 OFFSET 256);",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  let st_typed_exact_small = match
    prep(
      "SELECT " +
      kg_packed_node_cols +
      " FROM kg_nodes n" +
      " WHERE n.workspace_id = ?1" +
      "   AND n.node_id IN (SELECT et.entity_id FROM ont_entity_types et INDEXED BY idx_ont_entity_types_class WHERE et.workspace_id = ?1 AND et.class_id = ?2 LIMIT 512)" +
      "   AND (?3 IS NULL OR n.god_rank >= ?3)" +
      " ORDER BY n.god_rank DESC, n.node_id ASC LIMIT ?4;",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  let st_typed_exact_by_rank_first = match
    prep(build_ranked_window_sql(false, false, 0)) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  let st_typed_exact_by_rank_next = match
    prep(build_ranked_window_sql(false, false, 1)) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  let st_typed_exact_by_rank_null = match
    prep(build_ranked_window_sql(false, false, 2)) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  let st_typed_exact_by_comm_rank_first = match
    prep(build_ranked_window_sql(false, true, 0)) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  let st_typed_exact_by_comm_rank_next = match
    prep(build_ranked_window_sql(false, true, 1)) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  let st_typed_exact_by_comm_rank_null = match
    prep(build_ranked_window_sql(false, true, 2)) {
    Err(e) => return Err(e)
    Ok(s) => s
  }

  Ok({
    db,
    workspace_id,
    storage_origin,
    pinned_read_tx: false,
    external_read_tx: reuse_active_tx,
    sql_interrupted: false,
    st_begin,
    st_commit,
    st_rollback,
    st_meta_gen,
    st_meta_full,
    st_node,
    st_node_batch16,
    st_out_adj_stream,
    st_out_adj_rel,
    st_out_edges_batch8,
    st_out_edges_batch8_rel,
    st_in_edges_batch8,
    st_in_edges_batch8_rel,
    st_out_edges_one,
    st_out_edges_one_rel,
    st_in_edges_one,
    st_in_edges_one_rel,
    st_edge_packed,
    st_class_exists,
    st_subclasses,
    st_subclasses_count,
    st_class_has_many,
    st_typed_small,
    st_typed_by_rank_first,
    st_typed_by_rank_next,
    st_typed_by_rank_null,
    st_typed_by_comm_rank_first,
    st_typed_by_comm_rank_next,
    st_typed_by_comm_rank_null,
    st_typed_exact_has_many,
    st_typed_exact_small,
    st_typed_exact_by_rank_first,
    st_typed_exact_by_rank_next,
    st_typed_exact_by_rank_null,
    st_typed_exact_by_comm_rank_first,
    st_typed_exact_by_comm_rank_next,
    st_typed_exact_by_comm_rank_null,
  })
}

///|
pub fn KgQuerySession::close(self : KgQuerySession) -> Unit {
  if self.pinned_read_tx {
    self.st_commit.reset()
    ignore(self.st_commit.step())
    self.st_commit.reset()
    self.pinned_read_tx = false
  }
  self.st_begin.finalize()
  self.st_commit.finalize()
  self.st_rollback.finalize()
  self.st_meta_gen.finalize()
  self.st_meta_full.finalize()
  self.st_node.finalize()
  self.st_node_batch16.finalize()
  self.st_out_adj_stream.finalize()
  self.st_out_adj_rel.finalize()
  self.st_out_edges_batch8.finalize()
  self.st_out_edges_batch8_rel.finalize()
  self.st_in_edges_batch8.finalize()
  self.st_in_edges_batch8_rel.finalize()
  self.st_out_edges_one.finalize()
  self.st_out_edges_one_rel.finalize()
  self.st_in_edges_one.finalize()
  self.st_in_edges_one_rel.finalize()
  self.st_edge_packed.finalize()
  self.st_class_exists.finalize()
  self.st_subclasses.finalize()
  self.st_subclasses_count.finalize()
  self.st_class_has_many.finalize()
  self.st_typed_small.finalize()
  self.st_typed_by_rank_first.finalize()
  self.st_typed_by_rank_next.finalize()
  self.st_typed_by_rank_null.finalize()
  self.st_typed_by_comm_rank_first.finalize()
  self.st_typed_by_comm_rank_next.finalize()
  self.st_typed_by_comm_rank_null.finalize()
  self.st_typed_exact_has_many.finalize()
  self.st_typed_exact_small.finalize()
  self.st_typed_exact_by_rank_first.finalize()
  self.st_typed_exact_by_rank_next.finalize()
  self.st_typed_exact_by_rank_null.finalize()
  self.st_typed_exact_by_comm_rank_first.finalize()
  self.st_typed_exact_by_comm_rank_next.finalize()
  self.st_typed_exact_by_comm_rank_null.finalize()
}

///|
fn kg_session_exec_stmt(st : SqlStmt, label : String) -> Result[Unit, DreamscapeError] {
  st.reset()
  let rc = st.step()
  st.reset()
  if rc == SQLITE_DONE || rc == SQLITE_OK {
    Ok(())
  } else {
    Err(StorageError("sqlite " + label + " failed (\{rc})"))
  }
}

///|
/// Pins this query session to a single SQLite WAL read snapshot at `expected_generation`
/// (`SRC-041` Scenario: Concurrent generation change). Concurrent writers advancing to
/// newer generations will NOT be visible until `unpin_read_view()` is called.
pub fn KgQuerySession::pin_read_view(
  self : KgQuerySession,
  expected_generation : Int64,
) -> Result[KgMeta, DreamscapeError] {
  if self.pinned_read_tx || self.external_read_tx {
    return Err(InvalidInput("query session already has a pinned read view"))
  }
  match kg_session_exec_stmt(self.st_begin, "begin") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  self.st_meta_full.reset()
  let _ = self.st_meta_full.bind_text(1, self.workspace_id)
  let rc = self.st_meta_full.step()
  if rc != SQLITE_ROW {
    self.st_meta_full.reset()
    ignore(kg_session_exec_stmt(self.st_rollback, "rollback"))
    return Err(
      StaleGeneration(
        "workspace '" + self.workspace_id + "' has no committed generation",
      ),
    )
  }
  let actual_gen = self.st_meta_full.col_int64(0)
  let digest = self.st_meta_full.col_text(1)
  let ont_ver = self.st_meta_full.col_int64(2)
  let profile = self.st_meta_full.col_text(3)
  self.st_meta_full.reset()
  if actual_gen != expected_generation {
    ignore(kg_session_exec_stmt(self.st_rollback, "rollback"))
    return Err(
      StaleGeneration(
        "generation mismatch for '" +
        self.workspace_id +
        "': expected " +
        expected_generation.to_string() +
        ", observed " +
        actual_gen.to_string(),
      ),
    )
  }
  self.pinned_read_tx = true
  Ok({
    workspace_id: self.workspace_id,
    generation: actual_gen,
    graph_digest: digest,
    ontology_version: ont_ver,
    ranking_profile: profile,
  })
}

///|
pub fn KgQuerySession::unpin_read_view(self : KgQuerySession) -> Unit {
  if self.pinned_read_tx {
    ignore(kg_session_exec_stmt(self.st_commit, "commit"))
    self.pinned_read_tx = false
  }
}

///|
fn kg_session_check_generation(
  sess : KgQuerySession,
  expected_generation : Int64,
) -> Result[Unit, DreamscapeError] {
  sess.st_meta_gen.reset()
  match sess.st_meta_gen.bind_text(1, sess.workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let rc = sess.st_meta_gen.step()
  if rc != SQLITE_ROW {
    let errmsg = sess.db.errmsg()
    sess.st_meta_gen.reset()
    if rc != SQLITE_DONE {
      return Err(
        StorageError("kg_meta generation check failed (\{rc}): " + errmsg),
      )
    }
    return Err(
      StaleGeneration(
        "workspace '" +
        sess.workspace_id +
        "' has no committed generation (expected " +
        expected_generation.to_string() +
        ")",
      ),
    )
  }
  let actual_gen = sess.st_meta_gen.col_int64(0)
  sess.st_meta_gen.reset()
  if actual_gen != expected_generation {
    return Err(
      StaleGeneration(
        "generation mismatch for '" +
        sess.workspace_id +
        "': expected " +
        expected_generation.to_string() +
        ", observed " +
        actual_gen.to_string(),
      ),
    )
  }
  Ok(())
}

///|
fn kg_session_begin_snapshot(
  sess : KgQuerySession,
  expected_generation : Int64,
) -> Result[Bool, DreamscapeError] {
  if sess.pinned_read_tx || sess.external_read_tx {
    if sess.external_read_tx && !sess.db.in_transaction() {
      return Err(
        InvalidInput(
          "external verified read transaction is no longer active",
        ),
      )
    }
    match kg_session_check_generation(sess, expected_generation) {
      Err(e) => Err(e)
      Ok(_) => Ok(false)
    }
  } else {
    match kg_session_exec_stmt(sess.st_begin, "begin") {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    match kg_session_check_generation(sess, expected_generation) {
      Err(e) => {
        ignore(kg_session_exec_stmt(sess.st_rollback, "rollback"))
        Err(e)
      }
      Ok(_) => Ok(true)
    }
  }
}

///|
fn kg_session_end_snapshot(sess : KgQuerySession, started_tx : Bool) -> Unit {
  if started_tx {
    ignore(kg_session_exec_stmt(sess.st_commit, "commit"))
  }
}

///|
fn kg_step(sess : KgQuerySession, st : SqlStmt) -> Int {
  let rc = st.step()
  if rc == SQLITE_INTERRUPT {
    sess.sql_interrupted = true
  }
  rc
}

///|
/// Arms SQLite's native `sqlite3_progress_handler` monotonic deadline when
/// `max_time_us > 0`, returning `true` iff a deadline was installed and must be
/// cleared via `defer db.clear_deadline()`. Leaves `max_time_us <= 0` untouched
/// so the default <1 ms hot path pays zero FFI overhead and explicit pre-armed
/// deadlines in tests remain observable.
fn kg_arm_sql_deadline(db : SqlDb, max_time_us : Int64) -> Bool {
  if max_time_us <= 0L {
    return false
  }
  let now_ms = clock_monotonic_ms()
  if now_ms < 0L {
    return false
  }
  let budget_ms = if max_time_us > 9223372036854774808L {
    9223372036854775L
  } else {
    (max_time_us + 999L) / 1000L
  }
  let deadline_ms = if now_ms > 9223372036854775807L - budget_ms - 1L {
    9223372036854775807L
  } else {
    now_ms + budget_ms + 1L
  }
  db.set_deadline_ms(deadline_ms)
  true
}

///|
fn kg_disarm_sql_deadline(db : SqlDb, armed : Bool) -> Unit {
  if armed {
    db.clear_deadline()
  }
}

///|
fn kg_session_fetch_node(
  sess : KgQuerySession,
  node_id : String,
  hop : Int64,
) -> KgCitedNode? {
  sess.st_node.reset()
  let _ = sess.st_node.bind_text(1, sess.workspace_id)
  let _ = sess.st_node.bind_text(2, node_id)
  if kg_step(sess, sess.st_node) != SQLITE_ROW {
    sess.st_node.reset()
    return None
  }
  let node = kg_decode_packed_node(sess.st_node, hop)
  sess.st_node.reset()
  Some(node)
}

///|
fn kg_session_fetch_nodes_batched(
  sess : KgQuerySession,
  ids_with_hop : Array[(Int64, String)],
) -> Map[String, KgCitedNode] {
  let out : Map[String, KgCitedNode] = Map([])
  let hop_map : Map[String, Int64] = Map([])
  for item in ids_with_hop {
    hop_map.set(item.1, item.0)
  }
  let n = ids_with_hop.length()
  let mut idx = 0
  while idx < n && !sess.sql_interrupted {
    sess.st_node_batch16.reset()
    let _ = sess.st_node_batch16.bind_text(1, sess.workspace_id)
    for k = 0; k < 16; k = k + 1 {
      if idx + k < n {
        let _ = sess.st_node_batch16.bind_text(2 + k, ids_with_hop[idx + k].1)
      } else {
        let _ = sess.st_node_batch16.bind_null(2 + k)
      }
    }
    while kg_step(sess, sess.st_node_batch16) == SQLITE_ROW {
      let raw_node = kg_decode_packed_node(sess.st_node_batch16, 0L)
      let h = match hop_map.get(raw_node.node_id) {
        Some(v) => v
        None => 0L
      }
      out.set(raw_node.node_id, { ..raw_node, hop: h })
    }
    sess.st_node_batch16.reset()
    idx = idx + 16
  }
  out
}

///|
fn kg_sorted_unique_rels(rel_filter : Array[String]) -> Array[String] {
  if rel_filter.length() == 0 {
    return []
  }
  let cp = rel_filter.copy()
  if cp.length() > 1 {
    cp.sort_by(kg_lex_cmp)
  }
  let out : Array[String] = []
  for r in cp {
    if out.length() == 0 || out[out.length() - 1] != r {
      out.push(r)
    }
  }
  out
}

///|
/// Streams up to `row_limit` outgoing `(rel, dst_id)` pairs using SQLite `LIMIT`
/// BEFORE materialization, applying `rel_filter` at the covering index layer.
fn kg_session_fetch_out_adj_bounded(
  sess : KgQuerySession,
  src_id : String,
  sorted_rels : Array[String],
  row_limit : Int64,
  start_ns : Int64,
  max_time_us : Int64,
) -> (Array[(String, String)], Bool) {
  let out : Array[(String, String)] = []
  if row_limit <= 0L {
    return (out, false)
  }
  if sorted_rels.length() == 0 {
    sess.st_out_adj_stream.reset()
    let _ = sess.st_out_adj_stream.bind_text(1, sess.workspace_id)
    let _ = sess.st_out_adj_stream.bind_text(2, src_id)
    let _ = sess.st_out_adj_stream.bind_int64(3, row_limit)
    let mut timed_out = false
    while true {
      let rc = kg_step(sess, sess.st_out_adj_stream)
      if rc == SQLITE_INTERRUPT {
        timed_out = true
        break
      }
      if rc != SQLITE_ROW {
        break
      }
      if kg_time_exceeded(start_ns, max_time_us) {
        timed_out = true
        break
      }
      match kg_decode_adj_row(sess.st_out_adj_stream.col_text(0)) {
        Some(pair) => out.push(pair)
        None => ()
      }
      if out.length().to_int64() >= row_limit {
        break
      }
    }
    sess.st_out_adj_stream.reset()
    return (out, timed_out)
  }
  let mut remaining = row_limit
  for rel in sorted_rels {
    if remaining <= 0L {
      break
    }
    if kg_time_exceeded(start_ns, max_time_us) || sess.sql_interrupted {
      return (out, true)
    }
    sess.st_out_adj_rel.reset()
    let _ = sess.st_out_adj_rel.bind_text(1, sess.workspace_id)
    let _ = sess.st_out_adj_rel.bind_text(2, src_id)
    let _ = sess.st_out_adj_rel.bind_text(3, rel)
    let _ = sess.st_out_adj_rel.bind_int64(4, remaining)
    let mut timed_out = false
    while true {
      let rc = kg_step(sess, sess.st_out_adj_rel)
      if rc == SQLITE_INTERRUPT {
        timed_out = true
        break
      }
      if rc != SQLITE_ROW {
        break
      }
      if kg_time_exceeded(start_ns, max_time_us) {
        timed_out = true
        break
      }
      match kg_decode_adj_row(sess.st_out_adj_rel.col_text(0)) {
        Some(pair) => {
          out.push(pair)
          remaining = remaining - 1L
        }
        None => ()
      }
      if remaining <= 0L {
        break
      }
    }
    sess.st_out_adj_rel.reset()
    if timed_out {
      return (out, true)
    }
  }
  (out, false)
}

///|
/// Streams up to `row_limit` edges across up to 8 sorted frontier endpoints in
/// ONE index-covered SQLite query (`LIMIT ?10` / `?11` enforced BEFORE
/// materialization, preserving exact `(endpoint ASC, rel ASC, neighbor ASC)` order).
fn kg_session_fetch_edges_batch8_bounded(
  sess : KgQuerySession,
  stmt_all : SqlStmt,
  stmt_rel : SqlStmt,
  keys : Array[String],
  start_idx : Int,
  count : Int,
  rel_opt : String?,
  row_limit : Int64,
  start_ns : Int64,
  max_time_us : Int64,
) -> (Array[KgCitedEdge], Bool) {
  let out : Array[KgCitedEdge] = []
  if row_limit <= 0L || count <= 0 {
    return (out, false)
  }
  let stmt = match rel_opt {
    Some(_) => stmt_rel
    None => stmt_all
  }
  stmt.reset()
  let _ = stmt.bind_text(1, sess.workspace_id)
  for k = 0; k < 8; k = k + 1 {
    if k < count {
      let _ = stmt.bind_text(2 + k, keys[start_idx + k])
    } else {
      let _ = stmt.bind_null(2 + k)
    }
  }
  match rel_opt {
    Some(r) => {
      let _ = stmt.bind_text(10, r)
      let _ = stmt.bind_int64(11, row_limit)
    }
    None => {
      let _ = stmt.bind_int64(10, row_limit)
    }
  }
  let mut timed_out = false
  while true {
    let rc = kg_step(sess, stmt)
    if rc == SQLITE_INTERRUPT {
      timed_out = true
      break
    }
    if rc != SQLITE_ROW {
      break
    }
    if kg_time_exceeded(start_ns, max_time_us) {
      timed_out = true
      break
    }
    match kg_decode_batch_edge_row(stmt.col_text(0)) {
      Some(edge) => out.push(edge)
      None => ()
    }
    if out.length().to_int64() >= row_limit {
      break
    }
  }
  stmt.reset()
  (out, timed_out)
}

///|
fn kg_session_has_unvisited_batch8_bounded(
  sess : KgQuerySession,
  stmt_all : SqlStmt,
  stmt_rel : SqlStmt,
  keys : Array[String],
  start_idx : Int,
  count : Int,
  rel_opt : String?,
  check_dst : Bool,
  visited : Map[String, Int64],
  row_limit : Int64,
  start_ns : Int64,
  max_time_us : Int64,
) -> (Bool, Bool) {
  if row_limit <= 0L || count <= 0 {
    return (false, false)
  }
  let stmt = match rel_opt {
    Some(_) => stmt_rel
    None => stmt_all
  }
  stmt.reset()
  let _ = stmt.bind_text(1, sess.workspace_id)
  for k = 0; k < 8; k = k + 1 {
    if k < count {
      let _ = stmt.bind_text(2 + k, keys[start_idx + k])
    } else {
      let _ = stmt.bind_null(2 + k)
    }
  }
  match rel_opt {
    Some(r) => {
      let _ = stmt.bind_text(10, r)
      let _ = stmt.bind_int64(11, row_limit)
    }
    None => {
      let _ = stmt.bind_int64(10, row_limit)
    }
  }
  let mut found = false
  let mut timed_out = false
  while true {
    let rc = kg_step(sess, stmt)
    if rc == SQLITE_INTERRUPT {
      timed_out = true
      break
    }
    if rc != SQLITE_ROW {
      break
    }
    if kg_time_exceeded(start_ns, max_time_us) {
      timed_out = true
      break
    }
    match kg_decode_batch_edge_row(stmt.col_text(0)) {
      Some(e) => {
        let nbr = if check_dst { e.dst_id } else { e.src_id }
        if !visited.contains(nbr) {
          found = true
          break
        }
      }
      None => ()
    }
  }
  stmt.reset()
  (found, timed_out)
}

///|
/// Streams up to `row_limit` edges for one endpoint using SQLite `LIMIT` and
/// covering index relation filter BEFORE materialization (`Sol Med #7`).
fn kg_session_fetch_edges_one_bounded(
  sess : KgQuerySession,
  stmt_all : SqlStmt,
  stmt_rel : SqlStmt,
  node_id : String,
  sorted_rels : Array[String],
  row_limit : Int64,
  start_ns : Int64,
  max_time_us : Int64,
) -> (Array[KgCitedEdge], Bool) {
  let out : Array[KgCitedEdge] = []
  if row_limit <= 0L {
    return (out, false)
  }
  if sorted_rels.length() == 0 {
    stmt_all.reset()
    let _ = stmt_all.bind_text(1, sess.workspace_id)
    let _ = stmt_all.bind_text(2, node_id)
    let _ = stmt_all.bind_int64(3, row_limit)
    let mut timed_out = false
    while true {
      let rc = kg_step(sess, stmt_all)
      if rc == SQLITE_INTERRUPT {
        timed_out = true
        break
      }
      if rc != SQLITE_ROW {
        break
      }
      if kg_time_exceeded(start_ns, max_time_us) {
        timed_out = true
        break
      }
      match kg_decode_batch_edge_row(stmt_all.col_text(0)) {
        Some(edge) => out.push(edge)
        None => ()
      }
      if out.length().to_int64() >= row_limit {
        break
      }
    }
    stmt_all.reset()
    return (out, timed_out)
  }
  let mut remaining = row_limit
  for rel in sorted_rels {
    if remaining <= 0L {
      break
    }
    if kg_time_exceeded(start_ns, max_time_us) || sess.sql_interrupted {
      return (out, true)
    }
    stmt_rel.reset()
    let _ = stmt_rel.bind_text(1, sess.workspace_id)
    let _ = stmt_rel.bind_text(2, node_id)
    let _ = stmt_rel.bind_text(3, rel)
    let _ = stmt_rel.bind_int64(4, remaining)
    let mut timed_out = false
    while true {
      let rc = kg_step(sess, stmt_rel)
      if rc == SQLITE_INTERRUPT {
        timed_out = true
        break
      }
      if rc != SQLITE_ROW {
        break
      }
      if kg_time_exceeded(start_ns, max_time_us) {
        timed_out = true
        break
      }
      match kg_decode_batch_edge_row(stmt_rel.col_text(0)) {
        Some(edge) => {
          out.push(edge)
          remaining = remaining - 1L
        }
        None => ()
      }
      if remaining <= 0L {
        break
      }
    }
    stmt_rel.reset()
    if timed_out {
      return (out, true)
    }
  }
  (out, false)
}

///|
fn kg_session_has_unvisited_neighbor_bounded(
  sess : KgQuerySession,
  stmt_all : SqlStmt,
  stmt_rel : SqlStmt,
  node_id : String,
  sorted_rels : Array[String],
  check_dst : Bool,
  visited : Map[String, Int64],
  row_limit : Int64,
  start_ns : Int64,
  max_time_us : Int64,
) -> (Bool, Bool) {
  if row_limit <= 0L {
    return (false, false)
  }
  if sorted_rels.length() == 0 {
    stmt_all.reset()
    let _ = stmt_all.bind_text(1, sess.workspace_id)
    let _ = stmt_all.bind_text(2, node_id)
    let _ = stmt_all.bind_int64(3, row_limit)
    let mut found = false
    let mut timed_out = false
    while true {
      let rc = kg_step(sess, stmt_all)
      if rc == SQLITE_INTERRUPT {
        timed_out = true
        break
      }
      if rc != SQLITE_ROW {
        break
      }
      if kg_time_exceeded(start_ns, max_time_us) {
        timed_out = true
        break
      }
      match kg_decode_batch_edge_row(stmt_all.col_text(0)) {
        Some(e) => {
          let nbr = if check_dst { e.dst_id } else { e.src_id }
          if !visited.contains(nbr) {
            found = true
            break
          }
        }
        None => ()
      }
    }
    stmt_all.reset()
    return (found, timed_out)
  }
  let mut remaining = row_limit
  for rel in sorted_rels {
    if remaining <= 0L {
      break
    }
    if kg_time_exceeded(start_ns, max_time_us) || sess.sql_interrupted {
      return (false, true)
    }
    stmt_rel.reset()
    let _ = stmt_rel.bind_text(1, sess.workspace_id)
    let _ = stmt_rel.bind_text(2, node_id)
    let _ = stmt_rel.bind_text(3, rel)
    let _ = stmt_rel.bind_int64(4, remaining)
    let mut found = false
    let mut timed_out = false
    while true {
      let rc = kg_step(sess, stmt_rel)
      if rc == SQLITE_INTERRUPT {
        timed_out = true
        break
      }
      if rc != SQLITE_ROW {
        break
      }
      if kg_time_exceeded(start_ns, max_time_us) {
        timed_out = true
        break
      }
      remaining = remaining - 1L
      match kg_decode_batch_edge_row(stmt_rel.col_text(0)) {
        Some(e) => {
          let nbr = if check_dst { e.dst_id } else { e.src_id }
          if !visited.contains(nbr) {
            found = true
            break
          }
        }
        None => ()
      }
      if remaining <= 0L {
        break
      }
    }
    stmt_rel.reset()
    if timed_out {
      return (false, true)
    }
    if found {
      return (true, false)
    }
  }
  (false, false)
}

///|
fn kg_session_fetch_edge(
  sess : KgQuerySession,
  src_id : String,
  rel : String,
  dst_id : String,
) -> KgCitedEdge? {
  sess.st_edge_packed.reset()
  let _ = sess.st_edge_packed.bind_text(1, sess.workspace_id)
  let _ = sess.st_edge_packed.bind_text(2, src_id)
  let _ = sess.st_edge_packed.bind_text(3, rel)
  let _ = sess.st_edge_packed.bind_text(4, dst_id)
  if kg_step(sess, sess.st_edge_packed) != SQLITE_ROW {
    sess.st_edge_packed.reset()
    return None
  }
  let edge = kg_decode_packed_edge(
    src_id,
    rel,
    dst_id,
    sess.st_edge_packed.col_text(0),
  )
  sess.st_edge_packed.reset()
  Some(edge)
}

///|
fn kg_session_expand_subclasses(
  sess : KgQuerySession,
  root_class_id : String,
  max_visited : Int64,
) -> Result[(Bool, Array[String], Bool), DreamscapeError] {
  sess.st_class_exists.reset()
  match sess.st_class_exists.bind_text(1, sess.workspace_id) {
    Err(e) => {
      sess.st_class_exists.reset()
      return Err(e)
    }
    Ok(_) => ()
  }
  match sess.st_class_exists.bind_text(2, root_class_id) {
    Err(e) => {
      sess.st_class_exists.reset()
      return Err(e)
    }
    Ok(_) => ()
  }
  let ex_rc = kg_step(sess, sess.st_class_exists)
  if ex_rc != SQLITE_ROW && ex_rc != SQLITE_DONE && ex_rc != SQLITE_INTERRUPT {
    let errmsg = sess.db.errmsg()
    sess.st_class_exists.reset()
    return Err(
      StorageError("class existence probe failed (\{ex_rc}): " + errmsg),
    )
  }
  let exists = ex_rc == SQLITE_ROW
  sess.st_class_exists.reset()
  if !exists {
    return Ok((false, [], false))
  }

  let cap = if max_visited < 1L { 1L } else { max_visited }
  sess.st_subclasses.reset()
  match sess.st_subclasses.bind_text(1, sess.workspace_id) {
    Err(e) => {
      sess.st_subclasses.reset()
      return Err(e)
    }
    Ok(_) => ()
  }
  match sess.st_subclasses.bind_text(2, root_class_id) {
    Err(e) => {
      sess.st_subclasses.reset()
      return Err(e)
    }
    Ok(_) => ()
  }
  match sess.st_subclasses.bind_int64(3, cap + 1L) {
    Err(e) => {
      sess.st_subclasses.reset()
      return Err(e)
    }
    Ok(_) => ()
  }

  let out : Array[String] = []
  let mut used = 0L
  let mut hit_limit = false
  while true {
    let rc = kg_step(sess, sess.st_subclasses)
    if rc == SQLITE_ROW {
      let cid = sess.st_subclasses.col_text(0)
      let (ok, _nh, next_used) = @proofs.admit_graph_expansion(
        0L,
        1L,
        used,
        cap,
        1L,
      )
      if !ok {
        hit_limit = true
        break
      }
      used = next_used
      out.push(cid)
    } else if rc == SQLITE_DONE || rc == SQLITE_INTERRUPT {
      break
    } else {
      let errmsg = sess.db.errmsg()
      sess.st_subclasses.reset()
      return Err(
        StorageError("subclass expansion query failed (\{rc}): " + errmsg),
      )
    }
  }
  sess.st_subclasses.reset()
  Ok((true, out, hit_limit))
}

///|
fn kg_compare_edge_seq(
  a : Array[(String, String)],
  b : Array[(String, String)],
) -> Int {
  let len = if a.length() < b.length() { a.length() } else { b.length() }
  for i = 0; i < len; i = i + 1 {
    let rc = kg_lex_cmp(a[i].0, b[i].0)
    if rc != 0 {
      return rc
    }
    let nc = kg_lex_cmp(a[i].1, b[i].1)
    if nc != 0 {
      return nc
    }
  }
  a.length().compare(b.length())
}

///|
fn kg_node_matches_class_set(
  classes : Array[String],
  allowed : Map[String, Bool],
) -> Bool {
  for c in classes {
    if allowed.contains(c) {
      return true
    }
  }
  false
}

///|
fn kg_time_exceeded(start_ns : Int64, max_time_us : Int64) -> Bool {
  if max_time_us <= 0L {
    return false
  }
  let elapsed_ns = clock_monotonic_ns() - start_ns
  elapsed_ns >= max_time_us * 1000L
}

// ============================================================================
// Query 1: Bounded Directed BFS Neighborhood (`SRC-040`)
// ============================================================================

///|
/// Directed BFS neighborhood bound to one verified `workspace_generation`.
/// Enforces `@proofs.admit_graph_expansion` independently for visited nodes AND
/// examined edges, handles general adjacency cycles safely, and resolves ties
/// deterministically by canonical IDs (`SRC-040`, `SRC-041`).
pub fn KgQuerySession::query_neighborhood(
  self : KgQuerySession,
  start_id : String,
  expected_generation : Int64,
  direction? : KgTraversalDirection = Outgoing,
  rel_filter? : Array[String] = [],
  class_filter? : String? = None,
  max_hops? : Int64 = DEFAULT_HOT_GRAPH_MAX_HOPS,
  max_visited? : Int64 = DEFAULT_HOT_GRAPH_MAX_VISITED,
  max_edges? : Int64 = DEFAULT_HOT_GRAPH_MAX_EDGES,
  max_results? : Int = DEFAULT_HOT_GRAPH_MAX_RESULTS,
  max_time_us? : Int64 = 0L,
) -> Result[KgNeighborhoodResult, DreamscapeError] {
  self.sql_interrupted = false
  let start_ns = if max_time_us > 0L { clock_monotonic_ns() } else { 0L }
  let deadline_armed = kg_arm_sql_deadline(self.db, max_time_us)
  defer kg_disarm_sql_deadline(self.db, deadline_armed)
  let started_tx = match kg_session_begin_snapshot(self, expected_generation) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  defer kg_session_end_snapshot(self, started_tx)

  let start_node = match kg_session_fetch_node(self, start_id, 0L) {
    None =>
      return Ok({
        workspace_id: self.workspace_id,
        generation: expected_generation,
        storage_origin: self.storage_origin,
        outcome: if self.sql_interrupted {
          LimitTimeBudget
        } else {
          CompletedNotFound
        },
        nodes: [],
        edges: [],
        visited_count: 0L,
        examined_edges: 0L,
        max_hop_reached: 0L,
      })
    Some(n) => n
  }

  let mut class_filter_truncated = false
  let allowed_classes : Map[String, Bool]? = match class_filter {
    None => None
    Some(cf) => {
      let (exists, subs, hit_sub) = match
        kg_session_expand_subclasses(self, cf, DEFAULT_HOT_GRAPH_MAX_VISITED) {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      if self.sql_interrupted {
        return Ok({
          workspace_id: self.workspace_id,
          generation: expected_generation,
          storage_origin: self.storage_origin,
          outcome: LimitTimeBudget,
          nodes: [],
          edges: [],
          visited_count: 1L,
          examined_edges: 0L,
          max_hop_reached: 0L,
        })
      }
      if !exists {
        return Ok({
          workspace_id: self.workspace_id,
          generation: expected_generation,
          storage_origin: self.storage_origin,
          outcome: CompletedNotFound,
          nodes: [],
          edges: [],
          visited_count: 1L,
          examined_edges: 0L,
          max_hop_reached: 0L,
        })
      }
      class_filter_truncated = hit_sub
      let m : Map[String, Bool] = Map([])
      for s in subs {
        m.set(s, true)
      }
      Some(m)
    }
  }

  let eff_max_hops = if max_hops < 0L { 0L } else { max_hops }
  let eff_max_visited = if max_visited < 1L { 1L } else { max_visited }
  let eff_max_edges = if max_edges < 0L { 0L } else { max_edges }
  let eff_max_results = if max_results < 0 { 0 } else { max_results }

  let visited : Map[String, Int64] = Map([])
  visited.set(start_id, 0L)
  let mut visited_count = 1L
  let mut examined_edges = 0L
  let mut max_hop_reached = 0L
  let mut outcome : KgQueryOutcome = Completed

  let traversed_edges : Array[KgCitedEdge] = []
  let seen_edges : Map[String, Bool] = Map([])

  let sorted_rels = kg_sorted_unique_rels(rel_filter)
  let use_batch8_fast = direction != Both && sorted_rels.length() <= 1
  let single_rel_opt : String? = if sorted_rels.length() == 1 {
    Some(sorted_rels[0])
  } else {
    None
  }

  let mut frontier : Array[String] = [start_id]
  let mut current_hop = 0L
  let mut stopped = false

  while frontier.length() > 0 && current_hop < eff_max_hops && !stopped {
    if frontier.length() > 1 {
      frontier.sort_by(kg_lex_cmp)
    }
    let next_frontier : Array[String] = []

    if use_batch8_fast {
      let flen = frontier.length()
      let mut b_idx = 0
      let is_out = direction == Outgoing
      let stmt_all = if is_out {
        self.st_out_edges_batch8
      } else {
        self.st_in_edges_batch8
      }
      let stmt_rel = if is_out {
        self.st_out_edges_batch8_rel
      } else {
        self.st_in_edges_batch8_rel
      }
      while b_idx < flen && !stopped {
        if kg_time_exceeded(start_ns, max_time_us) {
          outcome = LimitTimeBudget
          stopped = true
          break
        }
        let b_cnt = if flen - b_idx > 8 { 8 } else { flen - b_idx }
        let rem_edges = if eff_max_edges > examined_edges {
          eff_max_edges - examined_edges
        } else {
          0L
        }
        let (batch_edges, timed_out) = kg_session_fetch_edges_batch8_bounded(
          self,
          stmt_all,
          stmt_rel,
          frontier,
          b_idx,
          b_cnt,
          single_rel_opt,
          rem_edges + 1L,
          start_ns,
          max_time_us,
        )
        if timed_out {
          outcome = LimitTimeBudget
          stopped = true
          break
        }
        for edge_obj in batch_edges {
          if kg_time_exceeded(start_ns, max_time_us) {
            outcome = LimitTimeBudget
            stopped = true
            break
          }
          let (edge_ok, _nh_e, next_edges) = @proofs.admit_graph_expansion(
            current_hop, eff_max_hops, examined_edges, eff_max_edges, 1L,
          )
          if !edge_ok {
            outcome = LimitEdgesReached
            stopped = true
            break
          }
          examined_edges = next_edges

          let ekey = edge_obj.src_id + "\u0000" + edge_obj.rel + "\u0000" + edge_obj.dst_id
          if !seen_edges.contains(ekey) && traversed_edges.length() < eff_max_results + 1 {
            seen_edges.set(ekey, true)
            traversed_edges.push(edge_obj)
          }

          let nbr = if is_out { edge_obj.dst_id } else { edge_obj.src_id }
          if !visited.contains(nbr) {
            let (node_ok, next_hop, next_visited) = @proofs.admit_graph_expansion(
              current_hop, eff_max_hops, visited_count, eff_max_visited, 1L,
            )
            if !node_ok {
              outcome = LimitVisitedReached
              stopped = true
              break
            }
            visited_count = next_visited
            visited.set(nbr, next_hop)
            if next_hop > max_hop_reached {
              max_hop_reached = next_hop
            }
            next_frontier.push(nbr)
          }
        }
        b_idx = b_idx + 8
      }
    } else {
      for u in frontier {
        if kg_time_exceeded(start_ns, max_time_us) {
          outcome = LimitTimeBudget
          stopped = true
          break
        }
        let rem_edges = if eff_max_edges > examined_edges {
          eff_max_edges - examined_edges
        } else {
          0L
        }
        let sql_limit = rem_edges + 1L

        let cand_edges : Array[(String, String, KgCitedEdge)] = []
        match direction {
          Outgoing | Both => {
            let (out_edges, timed_out) = kg_session_fetch_edges_one_bounded(
              self,
              self.st_out_edges_one,
              self.st_out_edges_one_rel,
              u,
              sorted_rels,
              sql_limit,
              start_ns,
              max_time_us,
            )
            if timed_out {
              outcome = LimitTimeBudget
              stopped = true
              break
            }
            for e in out_edges {
              cand_edges.push((e.rel, e.dst_id, e))
            }
          }
          Incoming => ()
        }
        match direction {
          Incoming | Both => {
            let (in_edges, timed_out) = kg_session_fetch_edges_one_bounded(
              self,
              self.st_in_edges_one,
              self.st_in_edges_one_rel,
              u,
              sorted_rels,
              sql_limit,
              start_ns,
              max_time_us,
            )
            if timed_out {
              outcome = LimitTimeBudget
              stopped = true
              break
            }
            for e in in_edges {
              cand_edges.push((e.rel, e.src_id, e))
            }
          }
          Outgoing => ()
        }
        if direction == Both && cand_edges.length() > 1 {
          cand_edges.sort_by(fn(a, b) {
            let c0 = kg_lex_cmp(a.0, b.0)
            if c0 != 0 {
              return c0
            }
            let c1 = kg_lex_cmp(a.1, b.1)
            if c1 != 0 {
              return c1
            }
            let c2 = kg_lex_cmp(a.2.src_id, b.2.src_id)
            if c2 != 0 {
              return c2
            }
            kg_lex_cmp(a.2.dst_id, b.2.dst_id)
          })
        }

        for ce in cand_edges {
          if kg_time_exceeded(start_ns, max_time_us) {
            outcome = LimitTimeBudget
            stopped = true
            break
          }
          let (_rel, nbr, edge_obj) = ce
          let (edge_ok, _nh_e, next_edges) = @proofs.admit_graph_expansion(
            current_hop, eff_max_hops, examined_edges, eff_max_edges, 1L,
          )
          if !edge_ok {
            outcome = LimitEdgesReached
            stopped = true
            break
          }
          examined_edges = next_edges

          let ekey = edge_obj.src_id + "\u0000" + edge_obj.rel + "\u0000" + edge_obj.dst_id
          if !seen_edges.contains(ekey) && traversed_edges.length() < eff_max_results + 1 {
            seen_edges.set(ekey, true)
            traversed_edges.push(edge_obj)
          }

          if !visited.contains(nbr) {
            let (node_ok, next_hop, next_visited) = @proofs.admit_graph_expansion(
              current_hop, eff_max_hops, visited_count, eff_max_visited, 1L,
            )
            if !node_ok {
              outcome = LimitVisitedReached
              stopped = true
              break
            }
            visited_count = next_visited
            visited.set(nbr, next_hop)
            if next_hop > max_hop_reached {
              max_hop_reached = next_hop
            }
            next_frontier.push(nbr)
          }
        }
        if stopped {
          break
        }
      }
    }

    frontier = next_frontier
    current_hop = current_hop + 1L
  }

  if !stopped && frontier.length() > 0 && current_hop == eff_max_hops && eff_max_hops > 0L {
    let mut has_more = false
    if use_batch8_fast {
      let flen = frontier.length()
      let mut b_idx = 0
      let is_out = direction == Outgoing
      let stmt_all = if is_out {
        self.st_out_edges_batch8
      } else {
        self.st_in_edges_batch8
      }
      let stmt_rel = if is_out {
        self.st_out_edges_batch8_rel
      } else {
        self.st_in_edges_batch8_rel
      }
      while b_idx < flen && !has_more && !stopped {
        if kg_time_exceeded(start_ns, max_time_us) {
          outcome = LimitTimeBudget
          stopped = true
          break
        }
        let b_cnt = if flen - b_idx > 8 { 8 } else { flen - b_idx }
        let probe_cap = (visited_count + 1L) * b_cnt.to_int64()
        let (found, timed_out) = kg_session_has_unvisited_batch8_bounded(
          self,
          stmt_all,
          stmt_rel,
          frontier,
          b_idx,
          b_cnt,
          single_rel_opt,
          is_out,
          visited,
          probe_cap,
          start_ns,
          max_time_us,
        )
        if timed_out {
          outcome = LimitTimeBudget
          stopped = true
          break
        }
        if found {
          has_more = true
        }
        b_idx = b_idx + 8
      }
    } else {
      let probe_cap = visited_count + 1L
      for u in frontier {
        if has_more {
          break
        }
        if kg_time_exceeded(start_ns, max_time_us) {
          outcome = LimitTimeBudget
          stopped = true
          break
        }
        match direction {
          Outgoing | Both => {
            let (found, timed_out) = kg_session_has_unvisited_neighbor_bounded(
              self,
              self.st_out_edges_one,
              self.st_out_edges_one_rel,
              u,
              sorted_rels,
              true,
              visited,
              probe_cap,
              start_ns,
              max_time_us,
            )
            if timed_out {
              outcome = LimitTimeBudget
              stopped = true
              break
            }
            if found {
              has_more = true
            }
          }
          Incoming => ()
        }
        if !has_more && !stopped {
          match direction {
            Incoming | Both => {
              let (found, timed_out) = kg_session_has_unvisited_neighbor_bounded(
                self,
                self.st_in_edges_one,
                self.st_in_edges_one_rel,
                u,
                sorted_rels,
                false,
                visited,
                probe_cap,
                start_ns,
                max_time_us,
              )
              if timed_out {
                outcome = LimitTimeBudget
                stopped = true
                break
              }
              if found {
                has_more = true
              }
            }
            Outgoing => ()
          }
        }
      }
    }
    if has_more && !stopped {
      outcome = LimitHopsReached
    }
  }

  let discovered : Array[(Int64, String)] = []
  visited.each(fn(nid, h) { discovered.push((h, nid)) })
  discovered.sort_by(fn(a, b) {
    if a.0 < b.0 {
      -1
    } else if a.0 > b.0 {
      1
    } else {
      kg_lex_cmp(a.1, b.1)
    }
  })

  // Materialize only the bounded subset needed (batched 16-at-a-time!)
  let to_fetch : Array[(Int64, String)] = []
  let need_all = allowed_classes is Some(_)
  for item in discovered {
    if item.1 != start_id {
      if !need_all && to_fetch.length() >= eff_max_results {
        break
      }
      to_fetch.push(item)
    }
  }
  let fetched_map = kg_session_fetch_nodes_batched(self, to_fetch)

  let result_nodes : Array[KgCitedNode] = []
  for item in discovered {
    let (_h, nid) = item
    let node_opt = if nid == start_id {
      Some(start_node)
    } else {
      fetched_map.get(nid)
    }
    match node_opt {
      None => ()
      Some(n) => {
        let passes = match allowed_classes {
          None => true
          Some(amap) => kg_node_matches_class_set(n.classes, amap)
        }
        if passes {
          if result_nodes.length() >= eff_max_results {
            if outcome == Completed {
              outcome = LimitResultsReached
            }
            break
          }
          result_nodes.push(n)
        }
      }
    }
  }

  traversed_edges.sort_by(fn(a, b) {
    let c0 = kg_lex_cmp(a.src_id, b.src_id)
    if c0 != 0 {
      return c0
    }
    let c1 = kg_lex_cmp(a.rel, b.rel)
    if c1 != 0 {
      return c1
    }
    kg_lex_cmp(a.dst_id, b.dst_id)
  })
  let result_edges : Array[KgCitedEdge] = []
  for ce in traversed_edges {
    if result_edges.length() >= eff_max_results {
      if outcome == Completed {
        outcome = LimitResultsReached
      }
      break
    }
    result_edges.push(ce)
  }

  if self.sql_interrupted {
    outcome = LimitTimeBudget
  } else if class_filter_truncated && outcome == Completed {
    outcome = LimitVisitedReached
  }

  Ok({
    workspace_id: self.workspace_id,
    generation: expected_generation,
    storage_origin: self.storage_origin,
    outcome,
    nodes: result_nodes,
    edges: result_edges,
    visited_count,
    examined_edges,
    max_hop_reached,
  })
}

// ============================================================================
// Query 2: Unweighted Shortest Path with Canonical Edge-Sequence Tie-Breaking
// ============================================================================

///|
/// Unweighted directed BFS shortest path bound to `expected_generation`.
/// Breaks equal-length ties deterministically by lexicographically smallest
/// canonical edge sequence `[(rel, dst_id), ...]`, and distinguishes an
/// incomplete search (limit reached) from a completed search with no path
/// within `max_hops` (`SRC-040`).
pub fn KgQuerySession::query_shortest_path(
  self : KgQuerySession,
  src_id : String,
  dst_id : String,
  expected_generation : Int64,
  rel_filter? : Array[String] = [],
  max_hops? : Int64 = DEFAULT_HOT_GRAPH_MAX_HOPS,
  max_visited? : Int64 = DEFAULT_HOT_GRAPH_MAX_VISITED,
  max_edges? : Int64 = DEFAULT_HOT_GRAPH_MAX_EDGES,
  max_time_us? : Int64 = 0L,
) -> Result[KgShortestPathResult, DreamscapeError] {
  self.sql_interrupted = false
  let start_ns = if max_time_us > 0L { clock_monotonic_ns() } else { 0L }
  let deadline_armed = kg_arm_sql_deadline(self.db, max_time_us)
  defer kg_disarm_sql_deadline(self.db, deadline_armed)
  let started_tx = match kg_session_begin_snapshot(self, expected_generation) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  defer kg_session_end_snapshot(self, started_tx)

  let src_node = match kg_session_fetch_node(self, src_id, 0L) {
    None =>
      return Ok({
        workspace_id: self.workspace_id,
        generation: expected_generation,
        storage_origin: self.storage_origin,
        outcome: if self.sql_interrupted {
          LimitTimeBudget
        } else {
          CompletedNotFound
        },
        found: false,
        search_complete_within_hops: !self.sql_interrupted,
        hops: 0L,
        nodes: [],
        edges: [],
        visited_count: 0L,
        examined_edges: 0L,
      })
    Some(n) => n
  }
  if src_id == dst_id {
    return Ok({
      workspace_id: self.workspace_id,
      generation: expected_generation,
      storage_origin: self.storage_origin,
      outcome: Completed,
      found: true,
      search_complete_within_hops: true,
      hops: 0L,
      nodes: [src_node],
      edges: [],
      visited_count: 1L,
      examined_edges: 0L,
    })
  }

  let eff_max_hops = if max_hops < 0L { 0L } else { max_hops }
  let eff_max_visited = if max_visited < 1L { 1L } else { max_visited }
  let eff_max_edges = if max_edges < 0L { 0L } else { max_edges }

  let visited : Map[String, Bool] = Map([])
  visited.set(src_id, true)
  let mut visited_count = 1L
  let mut examined_edges = 0L

  let sorted_rels = kg_sorted_unique_rels(rel_filter)
  let mut frontier : Array[(String, Array[(String, String)])] = [(src_id, [])]
  let mut current_hop = 0L

  while frontier.length() > 0 && current_hop < eff_max_hops {
    if frontier.length() > 1 {
      frontier.sort_by(fn(a, b) { kg_compare_edge_seq(a.1, b.1) })
    }
    let next_frontier : Array[(String, Array[(String, String)])] = []

    for entry in frontier {
      if kg_time_exceeded(start_ns, max_time_us) {
        return Ok({
          workspace_id: self.workspace_id,
          generation: expected_generation,
          storage_origin: self.storage_origin,
          outcome: LimitTimeBudget,
          found: false,
          search_complete_within_hops: false,
          hops: 0L,
          nodes: [],
          edges: [],
          visited_count,
          examined_edges,
        })
      }
      let (u, u_path) = entry
      // Enforce shared edge work allowance via SQLite LIMIT BEFORE materializing
      // adjacency (eliminates unbounded GROUP_CONCAT on high-degree hubs).
      let rem_edges = if eff_max_edges > examined_edges {
        eff_max_edges - examined_edges
      } else {
        0L
      }
      let (out_edges, timed_out) = kg_session_fetch_out_adj_bounded(
        self,
        u,
        sorted_rels,
        rem_edges + 1L,
        start_ns,
        max_time_us,
      )
      if timed_out {
        return Ok({
          workspace_id: self.workspace_id,
          generation: expected_generation,
          storage_origin: self.storage_origin,
          outcome: LimitTimeBudget,
          found: false,
          search_complete_within_hops: false,
          hops: 0L,
          nodes: [],
          edges: [],
          visited_count,
          examined_edges,
        })
      }

      for oe in out_edges {
        if kg_time_exceeded(start_ns, max_time_us) {
          return Ok({
            workspace_id: self.workspace_id,
            generation: expected_generation,
            storage_origin: self.storage_origin,
            outcome: LimitTimeBudget,
            found: false,
            search_complete_within_hops: false,
            hops: 0L,
            nodes: [],
            edges: [],
            visited_count,
            examined_edges,
          })
        }
        let (rel, v) = oe
        let (edge_ok, _nh_e, next_edges) = @proofs.admit_graph_expansion(
          current_hop, eff_max_hops, examined_edges, eff_max_edges, 1L,
        )
        if !edge_ok {
          return Ok({
            workspace_id: self.workspace_id,
            generation: expected_generation,
            storage_origin: self.storage_origin,
            outcome: LimitEdgesReached,
            found: false,
            search_complete_within_hops: false,
            hops: 0L,
            nodes: [],
            edges: [],
            visited_count,
            examined_edges,
          })
        }
        examined_edges = next_edges

        if !visited.contains(v) {
          let (node_ok, next_hop, next_visited) = @proofs.admit_graph_expansion(
            current_hop, eff_max_hops, visited_count, eff_max_visited, 1L,
          )
          if !node_ok {
            return Ok({
              workspace_id: self.workspace_id,
              generation: expected_generation,
              storage_origin: self.storage_origin,
              outcome: LimitVisitedReached,
              found: false,
              search_complete_within_hops: false,
              hops: 0L,
              nodes: [],
              edges: [],
              visited_count,
              examined_edges,
            })
          }
          visited_count = next_visited
          visited.set(v, true)

          let v_path = u_path.copy()
          v_path.push((rel, v))

          if v == dst_id {
            let path_nodes : Array[KgCitedNode] = [src_node]
            let path_edges : Array[KgCitedEdge] = []
            let mut prev = src_id
            let mut h = 1L
            for step in v_path {
              let (s_rel, s_dst) = step
              match kg_session_fetch_edge(self, prev, s_rel, s_dst) {
                Some(ce) => path_edges.push(ce)
                None => ()
              }
              match kg_session_fetch_node(self, s_dst, h) {
                Some(cn) => path_nodes.push(cn)
                None => ()
              }
              prev = s_dst
              h = h + 1L
            }
            if self.sql_interrupted {
              return Ok({
                workspace_id: self.workspace_id,
                generation: expected_generation,
                storage_origin: self.storage_origin,
                outcome: LimitTimeBudget,
                found: false,
                search_complete_within_hops: false,
                hops: 0L,
                nodes: [],
                edges: [],
                visited_count,
                examined_edges,
              })
            }
            return Ok({
              workspace_id: self.workspace_id,
              generation: expected_generation,
              storage_origin: self.storage_origin,
              outcome: Completed,
              found: true,
              search_complete_within_hops: true,
              hops: next_hop,
              nodes: path_nodes,
              edges: path_edges,
              visited_count,
              examined_edges,
            })
          }

          next_frontier.push((v, v_path))
        }
      }
    }

    frontier = next_frontier
    current_hop = current_hop + 1L
  }

  Ok({
    workspace_id: self.workspace_id,
    generation: expected_generation,
    storage_origin: self.storage_origin,
    outcome: CompletedNotFound,
    found: false,
    search_complete_within_hops: true,
    hops: 0L,
    nodes: [],
    edges: [],
    visited_count,
    examined_edges,
  })
}

// ============================================================================
// Single-Query C-Evaluated Typed Entity Retrieval Helper
// ============================================================================

///|
/// Probes the recursive subclass CTE with `LIMIT (sub_cap + 1)` so callers
/// strictly distinguish a complete subclass closure from a truncated one
/// (`Sol Confirm1 Med 4`: truncated subclass CTE MUST NEVER report
/// `CompletedNotFound`, and non-interrupt SQLite probe errors MUST propagate
/// as `Err(...)` instead of being treated as 0 rows).
/// Returns `Ok((is_truncated, interrupted))` or `Err(StorageError(...))`.
fn kg_session_is_subclass_truncated(
  sess : KgQuerySession,
  class_id : String,
  sub_cap : Int64,
) -> Result[(Bool, Bool), DreamscapeError] {
  sess.st_subclasses_count.reset()
  match sess.st_subclasses_count.bind_text(1, sess.workspace_id) {
    Err(e) => {
      sess.st_subclasses_count.reset()
      return Err(e)
    }
    Ok(_) => ()
  }
  match sess.st_subclasses_count.bind_text(2, class_id) {
    Err(e) => {
      sess.st_subclasses_count.reset()
      return Err(e)
    }
    Ok(_) => ()
  }
  match sess.st_subclasses_count.bind_int64(3, sub_cap + 1L) {
    Err(e) => {
      sess.st_subclasses_count.reset()
      return Err(e)
    }
    Ok(_) => ()
  }
  let rc = kg_step(sess, sess.st_subclasses_count)
  if rc == SQLITE_ROW {
    let cnt = sess.st_subclasses_count.col_int64(0)
    sess.st_subclasses_count.reset()
    Ok((cnt > sub_cap, false))
  } else if rc == SQLITE_INTERRUPT {
    sess.st_subclasses_count.reset()
    Ok((false, true))
  } else {
    let errmsg = sess.db.errmsg()
    sess.st_subclasses_count.reset()
    Err(
      StorageError("subclass truncation probe failed (\{rc}): " + errmsg),
    )
  }
}

///|
/// Runs one bounded covering-index chunk of a ranked typed-entity lookup and
/// returns `Ok((results_truncated, timed_out, cand_count, last_rank_opt, last_node_id))`
/// or `Err(...)` on non-interrupt SQLite errors.
fn kg_session_run_ranked_chunk(
  sess : KgQuerySession,
  stmt : SqlStmt,
  workspace_id : String,
  class_id : String,
  include_subclasses : Bool,
  community_id : String?,
  min_god_rank : Double?,
  sub_cap : Int64,
  chunk_limit : Int64,
  mode : Int,
  cursor_rank : Double,
  cursor_id : String,
  eff_cap : Int,
  start_ns : Int64,
  max_time_us : Int64,
  out : Array[KgCitedNode],
) -> Result[(Bool, Bool, Int64, Double?, String), DreamscapeError] {
  stmt.reset()
  match stmt.bind_text(1, workspace_id) {
    Err(e) => {
      stmt.reset()
      return Err(e)
    }
    Ok(_) => ()
  }
  match stmt.bind_text(2, class_id) {
    Err(e) => {
      stmt.reset()
      return Err(e)
    }
    Ok(_) => ()
  }
  match min_god_rank {
    Some(r) =>
      match stmt.bind_double(3, r) {
        Err(e) => {
          stmt.reset()
          return Err(e)
        }
        Ok(_) => ()
      }
    None =>
      match stmt.bind_null(3) {
        Err(e) => {
          stmt.reset()
          return Err(e)
        }
        Ok(_) => ()
      }
  }
  match stmt.bind_int64(4, chunk_limit) {
    Err(e) => {
      stmt.reset()
      return Err(e)
    }
    Ok(_) => ()
  }
  if include_subclasses {
    match stmt.bind_int64(5, sub_cap) {
      Err(e) => {
        stmt.reset()
        return Err(e)
      }
      Ok(_) => ()
    }
  }
  match community_id {
    Some(c) =>
      match stmt.bind_text(6, c) {
        Err(e) => {
          stmt.reset()
          return Err(e)
        }
        Ok(_) => ()
      }
    None => ()
  }
  if mode == 1 {
    match stmt.bind_double(7, cursor_rank) {
      Err(e) => {
        stmt.reset()
        return Err(e)
      }
      Ok(_) => ()
    }
    match stmt.bind_text(8, cursor_id) {
      Err(e) => {
        stmt.reset()
        return Err(e)
      }
      Ok(_) => ()
    }
  } else if mode == 2 {
    match stmt.bind_text(8, cursor_id) {
      Err(e) => {
        stmt.reset()
        return Err(e)
      }
      Ok(_) => ()
    }
  }

  let mut results_truncated = false
  let mut timed_out = false
  let mut cand_count = 0L
  let mut last_rank : Double? = None
  let mut last_id = ""
  while true {
    let rc = kg_step(sess, stmt)
    if rc == SQLITE_INTERRUPT {
      timed_out = true
      break
    }
    if rc == SQLITE_DONE {
      break
    }
    if rc != SQLITE_ROW {
      let errmsg = sess.db.errmsg()
      stmt.reset()
      return Err(
        StorageError("ranked typed entity scan failed (\{rc}): " + errmsg),
      )
    }
    if kg_time_exceeded(start_ns, max_time_us) {
      timed_out = true
      break
    }
    let row_kind = stmt.col_int64(3)
    if row_kind == 1L {
      if out.length() >= eff_cap {
        results_truncated = true
        break
      }
      out.push(kg_decode_packed_node(stmt, 0L))
    } else {
      last_rank = if stmt.col_is_null(0) {
        None
      } else {
        Some(stmt.col_double(0))
      }
      last_id = stmt.col_text(4)
      cand_count = stmt.col_int64(5)
    }
  }
  stmt.reset()
  Ok((results_truncated, timed_out, cand_count, last_rank, last_id))
}

///|
/// Bounded typed-entity SQL retrieval returning:
/// `Ok((entities, results_truncated, subclass_truncated, scan_truncated, timed_out))`
/// or `Err(...)` on non-interrupt SQLite probe/scan errors.
/// Always runs the `sub_cap + 1` subclass truncation probe even when
/// `max_results <= 0` (`Sol Confirm1 Med 4`).
fn kg_session_query_typed_sql(
  sess : KgQuerySession,
  class_id : String,
  include_subclasses : Bool,
  community_id : String?,
  min_god_rank : Double?,
  max_results : Int,
  max_subclass_visited? : Int64 = DEFAULT_HOT_GRAPH_MAX_VISITED,
  max_scan_rows? : Int64 = DEFAULT_HOT_GRAPH_MAX_SCAN_ROWS,
  max_time_us? : Int64 = 0L,
  known_subclass_truncated? : Bool? = None,
) -> Result[(Array[KgCitedNode], Bool, Bool, Bool, Bool), DreamscapeError] {
  let eff_cap = if max_results < 0 { 0 } else { max_results }
  let sub_cap = if max_subclass_visited < 1L { 1L } else { max_subclass_visited }
  let scan_budget = if max_scan_rows < 1L { 1L } else { max_scan_rows }
  let start_ns = if max_time_us > 0L { clock_monotonic_ns() } else { 0L }

  let (subclass_truncated, probe_interrupted) = if include_subclasses {
    match known_subclass_truncated {
      Some(b) => (b, false)
      None =>
        match kg_session_is_subclass_truncated(sess, class_id, sub_cap) {
          Err(e) => return Err(e)
          Ok(pair) => pair
        }
    }
  } else {
    (false, false)
  }

  if probe_interrupted || kg_time_exceeded(start_ns, max_time_us) ||
    sess.sql_interrupted {
    return Ok(([], false, subclass_truncated, false, true))
  }

  // Decide between small-class set lookup (<= 256 members, bounded by LIMIT 512)
  // and covering-index chunked ranked scan (bounded per SQLite step by <= 256 rows).
  let mut use_small = false
  match community_id {
    Some(_) => ()
    None => {
      let check_st = if include_subclasses {
        sess.st_class_has_many
      } else {
        sess.st_typed_exact_has_many
      }
      check_st.reset()
      match check_st.bind_text(1, sess.workspace_id) {
        Err(e) => {
          check_st.reset()
          return Err(e)
        }
        Ok(_) => ()
      }
      match check_st.bind_text(2, class_id) {
        Err(e) => {
          check_st.reset()
          return Err(e)
        }
        Ok(_) => ()
      }
      if include_subclasses {
        match check_st.bind_int64(3, sub_cap) {
          Err(e) => {
            check_st.reset()
            return Err(e)
          }
          Ok(_) => ()
        }
      }
      let check_rc = kg_step(sess, check_st)
      if check_rc != SQLITE_ROW &&
        check_rc != SQLITE_DONE &&
        check_rc != SQLITE_INTERRUPT {
        let errmsg = sess.db.errmsg()
        check_st.reset()
        return Err(
          StorageError("class cardinality probe failed (\{check_rc}): " + errmsg),
        )
      }
      let has_many = if check_rc == SQLITE_ROW {
        check_st.col_int64(0) != 0L
      } else {
        false
      }
      check_st.reset()
      if check_rc == SQLITE_INTERRUPT || sess.sql_interrupted {
        return Ok(([], false, subclass_truncated, false, true))
      }
      use_small = !has_many
    }
  }

  if use_small {
    let stmt = if include_subclasses {
      sess.st_typed_small
    } else {
      sess.st_typed_exact_small
    }
    stmt.reset()
    match stmt.bind_text(1, sess.workspace_id) {
      Err(e) => {
        stmt.reset()
        return Err(e)
      }
      Ok(_) => ()
    }
    match stmt.bind_text(2, class_id) {
      Err(e) => {
        stmt.reset()
        return Err(e)
      }
      Ok(_) => ()
    }
    match min_god_rank {
      Some(r) =>
        match stmt.bind_double(3, r) {
          Err(e) => {
            stmt.reset()
            return Err(e)
          }
          Ok(_) => ()
        }
      None =>
        match stmt.bind_null(3) {
          Err(e) => {
            stmt.reset()
            return Err(e)
          }
          Ok(_) => ()
        }
    }
    match stmt.bind_int64(4, (eff_cap + 1).to_int64()) {
      Err(e) => {
        stmt.reset()
        return Err(e)
      }
      Ok(_) => ()
    }
    if include_subclasses {
      match stmt.bind_int64(5, sub_cap) {
        Err(e) => {
          stmt.reset()
          return Err(e)
        }
        Ok(_) => ()
      }
    }
    let out : Array[KgCitedNode] = []
    let mut results_truncated = false
    let mut timed_out = false
    while true {
      let rc = kg_step(sess, stmt)
      if rc == SQLITE_INTERRUPT {
        timed_out = true
        break
      }
      if rc == SQLITE_DONE {
        break
      }
      if rc != SQLITE_ROW {
        let errmsg = sess.db.errmsg()
        stmt.reset()
        return Err(
          StorageError("typed entity lookup failed (\{rc}): " + errmsg),
        )
      }
      if kg_time_exceeded(start_ns, max_time_us) {
        timed_out = true
        break
      }
      if out.length() >= eff_cap {
        results_truncated = true
        break
      }
      out.push(kg_decode_packed_node(stmt, 0L))
    }
    stmt.reset()
    return Ok((out, results_truncated, subclass_truncated, false, timed_out))
  }

  // Chunked covering-index ranked scan (`Sol M7`): each SQLite step scans at
  // most `KG_RANKED_SQL_CHUNK_LIMIT` (256) rows before returning to deadline
  // and scan-budget checks!
  let (st_first, st_next, st_null) = match (community_id, include_subclasses) {
    (Some(_), true) =>
      (
        sess.st_typed_by_comm_rank_first,
        sess.st_typed_by_comm_rank_next,
        sess.st_typed_by_comm_rank_null,
      )
    (Some(_), false) =>
      (
        sess.st_typed_exact_by_comm_rank_first,
        sess.st_typed_exact_by_comm_rank_next,
        sess.st_typed_exact_by_comm_rank_null,
      )
    (None, true) =>
      (
        sess.st_typed_by_rank_first,
        sess.st_typed_by_rank_next,
        sess.st_typed_by_rank_null,
      )
    (None, false) =>
      (
        sess.st_typed_exact_by_rank_first,
        sess.st_typed_exact_by_rank_next,
        sess.st_typed_exact_by_rank_null,
      )
  }

  let out : Array[KgCitedNode] = []
  let mut scanned_rows = 0L
  let mut mode = 0 // 0 = first window, 1 = non-null cursor, 2 = null-rank tail
  let mut cur_rank = 0.0
  let mut cur_id = ""
  let mut results_truncated = false
  let mut scan_truncated = false
  let mut timed_out = false

  while true {
    if kg_time_exceeded(start_ns, max_time_us) {
      timed_out = true
      break
    }
    let rem_scan = scan_budget - scanned_rows
    if rem_scan <= 0L {
      scan_truncated = true
      break
    }
    let chunk_limit = if rem_scan < KG_RANKED_SQL_CHUNK_LIMIT {
      rem_scan
    } else {
      KG_RANKED_SQL_CHUNK_LIMIT
    }
    let stmt = if mode == 0 {
      st_first
    } else if mode == 1 {
      st_next
    } else {
      st_null
    }
    let (res_trunc, t_out, cand_count, last_rank_opt, last_id) = match
      kg_session_run_ranked_chunk(
        sess,
        stmt,
        sess.workspace_id,
        class_id,
        include_subclasses,
        community_id,
        min_god_rank,
        sub_cap,
        chunk_limit,
        mode,
        cur_rank,
        cur_id,
        eff_cap,
        start_ns,
        max_time_us,
        out,
      ) {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    if t_out {
      timed_out = true
      break
    }
    if res_trunc {
      results_truncated = true
      break
    }
    scanned_rows = scanned_rows + cand_count
    if cand_count < chunk_limit {
      // Exhausted current index phase.
      if mode == 1 && min_god_rank is None {
        // Non-null tail exhausted; check NULL god_rank tail if scan budget remains.
        mode = 2
        cur_id = ""
        continue
      }
      break
    }
    // Filled the full chunk window; check if we hit the scan budget before advancing.
    if scanned_rows >= scan_budget {
      scan_truncated = true
      break
    }
    match last_rank_opt {
      Some(r) => {
        mode = 1
        cur_rank = r
        cur_id = last_id
      }
      None => {
        mode = 2
        cur_id = last_id
      }
    }
  }

  Ok((out, results_truncated, subclass_truncated, scan_truncated, timed_out))
}

// ============================================================================
// Query 3: Class Expansion (Subclasses + Typed Entities, Diamond-Safe)
// ============================================================================

///|
pub fn KgQuerySession::query_class_expansion(
  self : KgQuerySession,
  class_id : String,
  expected_generation : Int64,
  include_entities? : Bool = true,
  max_results? : Int = DEFAULT_HOT_GRAPH_MAX_RESULTS,
  max_visited? : Int64 = DEFAULT_HOT_GRAPH_MAX_VISITED,
  max_scan_rows? : Int64 = DEFAULT_HOT_GRAPH_MAX_SCAN_ROWS,
  max_time_us? : Int64 = 0L,
) -> Result[KgClassExpansionResult, DreamscapeError] {
  self.sql_interrupted = false
  let deadline_armed = kg_arm_sql_deadline(self.db, max_time_us)
  defer kg_disarm_sql_deadline(self.db, deadline_armed)
  let started_tx = match kg_session_begin_snapshot(self, expected_generation) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  defer kg_session_end_snapshot(self, started_tx)

  let (exists, subclasses, hit_sub_limit) = match
    kg_session_expand_subclasses(self, class_id, max_visited) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  if self.sql_interrupted {
    return Ok({
      workspace_id: self.workspace_id,
      generation: expected_generation,
      storage_origin: self.storage_origin,
      outcome: LimitTimeBudget,
      root_class_id: class_id,
      subclasses,
      entities: [],
    })
  }
  if !exists {
    return Ok({
      workspace_id: self.workspace_id,
      generation: expected_generation,
      storage_origin: self.storage_origin,
      outcome: CompletedNotFound,
      root_class_id: class_id,
      subclasses: [],
      entities: [],
    })
  }

  let mut outcome : KgQueryOutcome = if hit_sub_limit {
    LimitVisitedReached
  } else {
    Completed
  }

  let entities = if include_entities {
    let (ents, results_truncated, sub_trunc, scan_truncated, timed_out) = match
      kg_session_query_typed_sql(
        self,
        class_id,
        true,
        None,
        None,
        max_results,
        max_subclass_visited=max_visited,
        max_scan_rows~,
        max_time_us~,
        known_subclass_truncated=Some(hit_sub_limit),
      ) {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    if timed_out || self.sql_interrupted {
      outcome = LimitTimeBudget
    } else if results_truncated && outcome == Completed {
      outcome = LimitResultsReached
    } else if (sub_trunc || scan_truncated) && outcome == Completed {
      outcome = LimitVisitedReached
    }
    ents
  } else {
    []
  }

  Ok({
    workspace_id: self.workspace_id,
    generation: expected_generation,
    storage_origin: self.storage_origin,
    outcome,
    root_class_id: class_id,
    subclasses,
    entities,
  })
}

// ============================================================================
// Query 4: Typed Entity Lookup with Community & God-Node Rank Filters
// ============================================================================

///|
pub fn KgQuerySession::query_typed_entities(
  self : KgQuerySession,
  class_id : String,
  expected_generation : Int64,
  community_id? : String? = None,
  min_god_rank? : Double? = None,
  include_subclasses? : Bool = true,
  max_results? : Int = DEFAULT_HOT_GRAPH_MAX_RESULTS,
  max_visited? : Int64 = DEFAULT_HOT_GRAPH_MAX_VISITED,
  max_scan_rows? : Int64 = DEFAULT_HOT_GRAPH_MAX_SCAN_ROWS,
  max_time_us? : Int64 = 0L,
) -> Result[KgTypedEntitiesResult, DreamscapeError] {
  self.sql_interrupted = false
  let deadline_armed = kg_arm_sql_deadline(self.db, max_time_us)
  defer kg_disarm_sql_deadline(self.db, deadline_armed)
  let started_tx = match kg_session_begin_snapshot(self, expected_generation) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  defer kg_session_end_snapshot(self, started_tx)

  self.st_class_exists.reset()
  match self.st_class_exists.bind_text(1, self.workspace_id) {
    Err(e) => {
      self.st_class_exists.reset()
      return Err(e)
    }
    Ok(_) => ()
  }
  match self.st_class_exists.bind_text(2, class_id) {
    Err(e) => {
      self.st_class_exists.reset()
      return Err(e)
    }
    Ok(_) => ()
  }
  let ex_rc = kg_step(self, self.st_class_exists)
  if ex_rc != SQLITE_ROW && ex_rc != SQLITE_DONE && ex_rc != SQLITE_INTERRUPT {
    let errmsg = self.db.errmsg()
    self.st_class_exists.reset()
    return Err(
      StorageError("class existence probe failed (\{ex_rc}): " + errmsg),
    )
  }
  let exists = ex_rc == SQLITE_ROW
  self.st_class_exists.reset()

  if self.sql_interrupted {
    return Ok({
      workspace_id: self.workspace_id,
      generation: expected_generation,
      storage_origin: self.storage_origin,
      outcome: LimitTimeBudget,
      class_id,
      community_id,
      min_god_rank,
      entities: [],
    })
  }
  if !exists {
    return Ok({
      workspace_id: self.workspace_id,
      generation: expected_generation,
      storage_origin: self.storage_origin,
      outcome: CompletedNotFound,
      class_id,
      community_id,
      min_god_rank,
      entities: [],
    })
  }

  let (
    entities,
    results_truncated,
    subclass_truncated,
    scan_truncated,
    timed_out,
  ) = match
    kg_session_query_typed_sql(
      self,
      class_id,
      include_subclasses,
      community_id,
      min_god_rank,
      max_results,
      max_subclass_visited=max_visited,
      max_scan_rows~,
      max_time_us~,
    ) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let outcome : KgQueryOutcome = if timed_out || self.sql_interrupted {
    LimitTimeBudget
  } else if results_truncated {
    LimitResultsReached
  } else if subclass_truncated || scan_truncated {
    LimitVisitedReached
  } else if entities.length() == 0 {
    CompletedNotFound
  } else {
    Completed
  }

  Ok({
    workspace_id: self.workspace_id,
    generation: expected_generation,
    storage_origin: self.storage_origin,
    outcome,
    class_id,
    community_id,
    min_god_rank,
    entities,
  })
}

// ============================================================================
// Direct Convenience Wrappers on `SqlDb`
// ============================================================================

///|
pub fn query_neighborhood(
  db : SqlDb,
  workspace_id : String,
  expected_generation : Int64,
  start_id : String,
  direction? : KgTraversalDirection = Outgoing,
  rel_filter? : Array[String] = [],
  class_filter? : String? = None,
  max_hops? : Int64 = DEFAULT_HOT_GRAPH_MAX_HOPS,
  max_visited? : Int64 = DEFAULT_HOT_GRAPH_MAX_VISITED,
  max_edges? : Int64 = DEFAULT_HOT_GRAPH_MAX_EDGES,
  max_results? : Int = DEFAULT_HOT_GRAPH_MAX_RESULTS,
  max_time_us? : Int64 = 0L,
  storage_origin? : StorageOrigin = RamTmpfsProjection,
  reuse_active_tx? : Bool = false,
) -> Result[KgNeighborhoodResult, DreamscapeError] {
  let sess = match
    KgQuerySession::open(db, workspace_id, storage_origin~, reuse_active_tx~) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  defer sess.close()
  sess.query_neighborhood(
    start_id,
    expected_generation,
    direction~,
    rel_filter~,
    class_filter~,
    max_hops~,
    max_visited~,
    max_edges~,
    max_results~,
    max_time_us~,
  )
}

///|
pub fn query_shortest_path(
  db : SqlDb,
  workspace_id : String,
  expected_generation : Int64,
  src_id : String,
  dst_id : String,
  rel_filter? : Array[String] = [],
  max_hops? : Int64 = DEFAULT_HOT_GRAPH_MAX_HOPS,
  max_visited? : Int64 = DEFAULT_HOT_GRAPH_MAX_VISITED,
  max_edges? : Int64 = DEFAULT_HOT_GRAPH_MAX_EDGES,
  max_time_us? : Int64 = 0L,
  storage_origin? : StorageOrigin = RamTmpfsProjection,
  reuse_active_tx? : Bool = false,
) -> Result[KgShortestPathResult, DreamscapeError] {
  let sess = match
    KgQuerySession::open(db, workspace_id, storage_origin~, reuse_active_tx~) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  defer sess.close()
  sess.query_shortest_path(
    src_id,
    dst_id,
    expected_generation,
    rel_filter~,
    max_hops~,
    max_visited~,
    max_edges~,
    max_time_us~,
  )
}

///|
pub fn query_class_expansion(
  db : SqlDb,
  workspace_id : String,
  expected_generation : Int64,
  class_id : String,
  include_entities? : Bool = true,
  max_results? : Int = DEFAULT_HOT_GRAPH_MAX_RESULTS,
  max_visited? : Int64 = DEFAULT_HOT_GRAPH_MAX_VISITED,
  max_scan_rows? : Int64 = DEFAULT_HOT_GRAPH_MAX_SCAN_ROWS,
  max_time_us? : Int64 = 0L,
  storage_origin? : StorageOrigin = RamTmpfsProjection,
  reuse_active_tx? : Bool = false,
) -> Result[KgClassExpansionResult, DreamscapeError] {
  let sess = match
    KgQuerySession::open(db, workspace_id, storage_origin~, reuse_active_tx~) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  defer sess.close()
  sess.query_class_expansion(
    class_id,
    expected_generation,
    include_entities~,
    max_results~,
    max_visited~,
    max_scan_rows~,
    max_time_us~,
  )
}

///|
pub fn query_typed_entities(
  db : SqlDb,
  workspace_id : String,
  expected_generation : Int64,
  class_id : String,
  community_id? : String? = None,
  min_god_rank? : Double? = None,
  include_subclasses? : Bool = true,
  max_results? : Int = DEFAULT_HOT_GRAPH_MAX_RESULTS,
  max_visited? : Int64 = DEFAULT_HOT_GRAPH_MAX_VISITED,
  max_scan_rows? : Int64 = DEFAULT_HOT_GRAPH_MAX_SCAN_ROWS,
  max_time_us? : Int64 = 0L,
  storage_origin? : StorageOrigin = RamTmpfsProjection,
  reuse_active_tx? : Bool = false,
) -> Result[KgTypedEntitiesResult, DreamscapeError] {
  let sess = match
    KgQuerySession::open(db, workspace_id, storage_origin~, reuse_active_tx~) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  defer sess.close()
  sess.query_typed_entities(
    class_id,
    expected_generation,
    community_id~,
    min_god_rank~,
    include_subclasses~,
    max_results~,
    max_visited~,
    max_scan_rows~,
    max_time_us~,
  )
}

// ============================================================================
// Snapshot-Coherent Dual-Branch Router (RAM Projection -> Exact-Gen SSD Fallback)
// (`SRC-041`)
// ============================================================================

///|
pub struct KgCoherentBranchRouter {
  workspace_id : String
  ram_session : KgQuerySession?
  ssd_session : KgQuerySession?
  required : Bool
}

///|
pub fn KgCoherentBranchRouter::new(
  workspace_id : String,
  ram_session : KgQuerySession?,
  ssd_session : KgQuerySession?,
  required? : Bool = true,
) -> KgCoherentBranchRouter {
  { workspace_id, ram_session, ssd_session, required }
}

///|
fn kg_router_select(
  router : KgCoherentBranchRouter,
  expected_generation : Int64,
) -> Result[KgQuerySession?, DreamscapeError] {
  match router.ram_session {
    Some(rs) =>
      match kg_session_check_generation(rs, expected_generation) {
        Ok(_) => return Ok(Some(rs))
        Err(_) => ()
      }
    None => ()
  }
  match router.ssd_session {
    Some(ss) =>
      match kg_session_check_generation(ss, expected_generation) {
        Ok(_) => return Ok(Some(ss))
        Err(_) => ()
      }
    None => ()
  }
  if router.required {
    Err(
      StaleGeneration(
        "no KG branch available at verified generation " +
        expected_generation.to_string() +
        " for workspace '" +
        router.workspace_id +
        "'",
      ),
    )
  } else {
    Ok(None)
  }
}

///|
pub fn KgCoherentBranchRouter::query_neighborhood(
  self : KgCoherentBranchRouter,
  start_id : String,
  expected_generation : Int64,
  direction? : KgTraversalDirection = Outgoing,
  rel_filter? : Array[String] = [],
  class_filter? : String? = None,
  max_hops? : Int64 = DEFAULT_HOT_GRAPH_MAX_HOPS,
  max_visited? : Int64 = DEFAULT_HOT_GRAPH_MAX_VISITED,
  max_edges? : Int64 = DEFAULT_HOT_GRAPH_MAX_EDGES,
  max_results? : Int = DEFAULT_HOT_GRAPH_MAX_RESULTS,
  max_time_us? : Int64 = 0L,
) -> Result[KgNeighborhoodResult, DreamscapeError] {
  match kg_router_select(self, expected_generation) {
    Err(e) => Err(e)
    Ok(Some(sess)) =>
      sess.query_neighborhood(
        start_id,
        expected_generation,
        direction~,
        rel_filter~,
        class_filter~,
        max_hops~,
        max_visited~,
        max_edges~,
        max_results~,
        max_time_us~,
      )
    Ok(None) =>
      Ok({
        workspace_id: self.workspace_id,
        generation: expected_generation,
        storage_origin: SsdAuthoritativeFallback,
        outcome: DegradedLagging(
          "optional_kg_branch_lagging_at_generation_" +
          expected_generation.to_string(),
        ),
        nodes: [],
        edges: [],
        visited_count: 0L,
        examined_edges: 0L,
        max_hop_reached: 0L,
      })
  }
}

///|
pub fn KgCoherentBranchRouter::query_shortest_path(
  self : KgCoherentBranchRouter,
  src_id : String,
  dst_id : String,
  expected_generation : Int64,
  rel_filter? : Array[String] = [],
  max_hops? : Int64 = DEFAULT_HOT_GRAPH_MAX_HOPS,
  max_visited? : Int64 = DEFAULT_HOT_GRAPH_MAX_VISITED,
  max_edges? : Int64 = DEFAULT_HOT_GRAPH_MAX_EDGES,
  max_time_us? : Int64 = 0L,
) -> Result[KgShortestPathResult, DreamscapeError] {
  match kg_router_select(self, expected_generation) {
    Err(e) => Err(e)
    Ok(Some(sess)) =>
      sess.query_shortest_path(
        src_id,
        dst_id,
        expected_generation,
        rel_filter~,
        max_hops~,
        max_visited~,
        max_edges~,
        max_time_us~,
      )
    Ok(None) =>
      Ok({
        workspace_id: self.workspace_id,
        generation: expected_generation,
        storage_origin: SsdAuthoritativeFallback,
        outcome: DegradedLagging(
          "optional_kg_branch_lagging_at_generation_" +
          expected_generation.to_string(),
        ),
        found: false,
        search_complete_within_hops: false,
        hops: 0L,
        nodes: [],
        edges: [],
        visited_count: 0L,
        examined_edges: 0L,
      })
  }
}

///|
pub fn KgCoherentBranchRouter::query_class_expansion(
  self : KgCoherentBranchRouter,
  class_id : String,
  expected_generation : Int64,
  include_entities? : Bool = true,
  max_results? : Int = DEFAULT_HOT_GRAPH_MAX_RESULTS,
  max_visited? : Int64 = DEFAULT_HOT_GRAPH_MAX_VISITED,
  max_scan_rows? : Int64 = DEFAULT_HOT_GRAPH_MAX_SCAN_ROWS,
  max_time_us? : Int64 = 0L,
) -> Result[KgClassExpansionResult, DreamscapeError] {
  match kg_router_select(self, expected_generation) {
    Err(e) => Err(e)
    Ok(Some(sess)) =>
      sess.query_class_expansion(
        class_id,
        expected_generation,
        include_entities~,
        max_results~,
        max_visited~,
        max_scan_rows~,
        max_time_us~,
      )
    Ok(None) =>
      Ok({
        workspace_id: self.workspace_id,
        generation: expected_generation,
        storage_origin: SsdAuthoritativeFallback,
        outcome: DegradedLagging(
          "optional_ontology_branch_lagging_at_generation_" +
          expected_generation.to_string(),
        ),
        root_class_id: class_id,
        subclasses: [],
        entities: [],
      })
  }
}

///|
pub fn KgCoherentBranchRouter::query_typed_entities(
  self : KgCoherentBranchRouter,
  class_id : String,
  expected_generation : Int64,
  community_id? : String? = None,
  min_god_rank? : Double? = None,
  include_subclasses? : Bool = true,
  max_results? : Int = DEFAULT_HOT_GRAPH_MAX_RESULTS,
  max_visited? : Int64 = DEFAULT_HOT_GRAPH_MAX_VISITED,
  max_scan_rows? : Int64 = DEFAULT_HOT_GRAPH_MAX_SCAN_ROWS,
  max_time_us? : Int64 = 0L,
) -> Result[KgTypedEntitiesResult, DreamscapeError] {
  match kg_router_select(self, expected_generation) {
    Err(e) => Err(e)
    Ok(Some(sess)) =>
      sess.query_typed_entities(
        class_id,
        expected_generation,
        community_id~,
        min_god_rank~,
        include_subclasses~,
        max_results~,
        max_visited~,
        max_scan_rows~,
        max_time_us~,
      )
    Ok(None) =>
      Ok({
        workspace_id: self.workspace_id,
        generation: expected_generation,
        storage_origin: SsdAuthoritativeFallback,
        outcome: DegradedLagging(
          "optional_ontology_branch_lagging_at_generation_" +
          expected_generation.to_string(),
        ),
        class_id,
        community_id,
        min_god_rank,
        entities: [],
      })
  }
}

// ============================================================================
// Tier 3 Bounded Recall Slice Builder (`SRC-042`, `SRC-043`)
// ============================================================================

///|
fn kg_estimate_tokens(text : String) -> Int {
  let bytes = str_to_utf8(text).length()
  let est = (bytes + 3) / 4
  if est < 1 {
    1
  } else {
    est
  }
}

///|
fn kg_escape_evidence_field(s : String) -> String {
  let sb = StringBuilder()
  for c in s.to_array() {
    let code = c.to_int()
    if code < 0x20 || code == 0x7F || (code >= 0x80 && code <= 0x9F) {
      sb.write_char(' ')
    } else if c == '|' || c == '[' || c == ']' || c == '<' || c == '>' {
      sb.write_char('_')
    } else {
      sb.write_char(c)
    }
  }
  sb.to_string()
}

///|
/// Formats a bounded Tier 3 graph/ontology recall slice respecting both `token_budget`
/// and the remaining packet budget (`packet_cap - tier0_used_tokens`) without ever
/// modifying or encroaching upon Tier 0 pins (`SRC-042`, `SRC-043`).
pub fn build_tier3_graph_slice(
  results : Array[KgCitedNode],
  token_budget : Int,
  workspace_generation? : Int64 = 0L,
  tier0_used_tokens? : Int = 0,
  packet_cap? : Int = DEFAULT_PACKET_TOKEN_LIMIT,
) -> KgTier3RecallSlice {
  let rem_packet = if packet_cap > tier0_used_tokens {
    packet_cap - tier0_used_tokens
  } else {
    0
  }
  let raw_budget = if token_budget < 0 { 0 } else { token_budget }
  let tier3_cap = if raw_budget < DEFAULT_TIER3_TOKEN_LIMIT {
    raw_budget
  } else {
    DEFAULT_TIER3_TOKEN_LIMIT
  }
  let eff_budget = if tier3_cap < rem_packet { tier3_cap } else { rem_packet }

  let header = "[TIER3_UNTRUSTED_GRAPH_EVIDENCE gen=" +
    workspace_generation.to_string() +
    " authority=none]\n"
  let header_cost = kg_estimate_tokens(header)
  let (hdr_ok, init_used) = @proofs.admit_packet_item(0, eff_budget, header_cost)
  if !hdr_ok {
    return {
      tier: Tier3Evidence,
      workspace_generation,
      content: "",
      admitted_count: 0,
      omitted_count: results.length(),
      quarantined_count: 0,
      used_tokens: 0,
      token_budget: eff_budget,
      truncated: results.length() > 0,
      tier0_intact: true,
    }
  }

  let sb = StringBuilder()
  sb.write_string(header)
  let mut used = init_used
  let mut admitted = 0
  let mut omitted = 0
  let mut quarantined = 0
  let mut truncated = false

  for n in results {
    let san = sanitize_kg_label(n.label)
    let is_q = n.trust_class == Quarantined || san.quarantined
    let safe_label = if is_q {
      quarantined = quarantined + 1
      "[QUARANTINED]"
    } else {
      kg_escape_evidence_field(san.label)
    }
    let comm_str = match n.community_id {
      Some(c) => kg_escape_evidence_field(c)
      None => "unavailable"
    }
    let rank_str = match n.god_rank {
      Some(r) => {
        let scaled = (r * 100.0).to_int()
        let whole = scaled / 100
        let frac = if scaled < 0 { -(scaled % 100) } else { scaled % 100 }
        whole.to_string() + "." + (if frac < 10 { "0" } else { "" }) + frac.to_string()
      }
      None => "unavailable"
    }
    let line = "- id=" +
      kg_escape_evidence_field(n.node_id) +
      " kind=" +
      kg_escape_evidence_field(n.kind) +
      " label=" +
      safe_label +
      " comm=" +
      comm_str +
      " rank=" +
      rank_str +
      " cite=" +
      kg_escape_evidence_field(n.source_id) +
      "@" +
      kg_escape_evidence_field(n.source_rev) +
      " trust=" +
      (if is_q { "quarantined" } else { "untrusted_evidence" }) +
      "\n"
    let cost = kg_estimate_tokens(line)
    let (ok, next_used) = @proofs.admit_packet_item(used, eff_budget, cost)
    if ok {
      sb.write_string(line)
      used = next_used
      admitted = admitted + 1
    } else {
      omitted = omitted + 1
      truncated = true
    }
  }

  {
    tier: Tier3Evidence,
    workspace_generation,
    content: sb.to_string(),
    admitted_count: admitted,
    omitted_count: omitted,
    quarantined_count: quarantined,
    used_tokens: used,
    token_budget: eff_budget,
    truncated,
    tier0_intact: true,
  }
}

// ============================================================================
// Seeded Hot Graph Fixture & Live <1 ms p95 Benchmark (`SRC-040`)
// ============================================================================

///|
fn kg_lcg_next(state : Ref[Int64]) -> Int64 {
  state.val = (state.val * 6364136223846793005L + 1442695040888963407L) &
    0x7FFF_FFFF_FFFF_FFFFL
  state.val
}

///|
fn kg_pad5(n : Int) -> String {
  let s = n.to_string()
  let len = s.length()
  if len >= 5 {
    s
  } else {
    let sb = StringBuilder()
    for _i = len; _i < 5; _i = _i + 1 {
      sb.write_char('0')
    }
    sb.write_string(s)
    sb.to_string()
  }
}

///|
fn kg_pad2(n : Int) -> String {
  if n < 10 {
    "0" + n.to_string()
  } else {
    n.to_string()
  }
}

///|
fn kg_percentile_us(sorted_ns : Array[Int64], pct_num : Int, pct_den : Int) -> Int64 {
  let n = sorted_ns.length()
  if n == 0 {
    return 0L
  }
  let mut idx = (n * pct_num) / pct_den
  if idx >= n {
    idx = n - 1
  }
  if idx < 0 {
    idx = 0
  }
  sorted_ns[idx] / 1000L
}

///|
/// Seeds a realistic multi-community knowledge graph and typed ontology fixture
/// (default 10,000 nodes, 40,000 typed edges, 50 communities, subclass diamond,
/// disjoint classes, acyclic `partOf`, and god-node ranks) for `SRC-040` benchmarking.
pub fn seed_hot_kg_fixture(
  db : SqlDb,
  workspace_id? : String = "bench_ws",
  node_count? : Int = 10000,
  edge_count? : Int = 40000,
) -> Result[KgMeta, DreamscapeError] {
  match kg_init_schema(db, mode=RamTmpfs) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match db.exec("BEGIN IMMEDIATE;") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let fail = fn(e : DreamscapeError) -> Result[KgMeta, DreamscapeError] {
    ignore(db.exec("ROLLBACK;"))
    Err(e)
  }

  let class_defs : Array[(String, String?, Int64)] = [
    ("Entity", None, 3L),
    ("CodeSymbol", Some("Entity"), 2L),
    ("Artifact", Some("Entity"), 2L),
    ("Function", Some("CodeSymbol"), 1L),
    ("TypeDef", Some("CodeSymbol"), 1L),
    ("Module", Some("CodeSymbol"), 1L),
    ("SpecDoc", Some("Artifact"), 1L),
    ("TestCase", Some("Artifact"), 1L),
    ("VerifiedFunction", Some("Function"), 0L),
  ]
  let st_cls = match
    db.prepare(
      "INSERT OR REPLACE INTO ont_classes(workspace_id, class_id, parent_class_id, version, rank_cert) VALUES (?1, ?2, ?3, 1, ?4);",
    ) {
    Err(e) => return fail(e)
    Ok(s) => s
  }
  let st_sc = match
    db.prepare(
      "INSERT OR IGNORE INTO ont_subclass_edges(workspace_id, child_class_id, parent_class_id) VALUES (?1, ?2, ?3);",
    ) {
    Err(e) => {
      st_cls.finalize()
      return fail(e)
    }
    Ok(s) => s
  }
  for cd in class_defs {
    st_cls.reset()
    let _ = st_cls.bind_text(1, workspace_id)
    let _ = st_cls.bind_text(2, cd.0)
    match cd.1 {
      Some(p) => {
        let _ = st_cls.bind_text(3, p)
      }
      None => {
        let _ = st_cls.bind_null(3)
      }
    }
    let _ = st_cls.bind_int64(4, cd.2)
    if st_cls.step() != SQLITE_DONE {
      st_cls.finalize()
      st_sc.finalize()
      return fail(StorageError("seed ont_classes failed"))
    }
    match cd.1 {
      Some(p) => {
        st_sc.reset()
        let _ = st_sc.bind_text(1, workspace_id)
        let _ = st_sc.bind_text(2, cd.0)
        let _ = st_sc.bind_text(3, p)
        ignore(st_sc.step())
      }
      None => ()
    }
  }
  st_sc.reset()
  let _ = st_sc.bind_text(1, workspace_id)
  let _ = st_sc.bind_text(2, "VerifiedFunction")
  let _ = st_sc.bind_text(3, "Artifact")
  ignore(st_sc.step())
  st_cls.finalize()
  st_sc.finalize()

  let st_disj = match
    db.prepare(
      "INSERT OR IGNORE INTO ont_disjoint(workspace_id, class_a, class_b) VALUES (?1, 'SpecDoc', 'TypeDef');",
    ) {
    Err(e) => return fail(e)
    Ok(s) => s
  }
  let _ = st_disj.bind_text(1, workspace_id)
  ignore(st_disj.step())
  st_disj.finalize()

  let st_rel = match
    db.prepare(
      "INSERT OR REPLACE INTO ont_relations(workspace_id, rel_name, domain_class, range_class, min_card, max_card) VALUES (?1, 'calls', 'Entity', 'Entity', 0, -1);",
    ) {
    Err(e) => return fail(e)
    Ok(s) => s
  }
  let _ = st_rel.bind_text(1, workspace_id)
  ignore(st_rel.step())
  st_rel.finalize()

  let leaf_classes = [
    "Function", "TypeDef", "Module", "SpecDoc", "TestCase", "VerifiedFunction",
  ]
  let st_node = match
    db.prepare(
      "INSERT OR REPLACE INTO kg_nodes(workspace_id, node_id, kind, label, community_id, god_rank, source_id, source_rev, trust_class) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, 'untrusted_evidence');",
    ) {
    Err(e) => return fail(e)
    Ok(s) => s
  }
  let st_et = match
    db.prepare(
      "INSERT OR IGNORE INTO ont_entity_types(workspace_id, entity_id, class_id) VALUES (?1, ?2, ?3);",
    ) {
    Err(e) => {
      st_node.finalize()
      return fail(e)
    }
    Ok(s) => s
  }
  let num_comms = 50
  for i = 0; i < node_count; i = i + 1 {
    let nid = "n_" + kg_pad5(i)
    let comm_idx = i % num_comms
    let comm_id = "comm_" + kg_pad2(comm_idx)
    let cls_id = leaf_classes[i % leaf_classes.length()]
    let local_idx = i / num_comms
    let rank = if local_idx < 4 {
      80.0 + (4 - local_idx).to_double() * 5.0 - (comm_idx.to_double() * 0.01)
    } else {
      let bucket = (i * 17 + 13) % 1000
      bucket.to_double() * 0.05
    }
    let src_file = "src/mod_" +
      kg_pad2(comm_idx) +
      "/sym_" +
      kg_pad2(local_idx % 20) +
      ".mbt:" +
      ((local_idx % 500) + 1).to_string()
    st_node.reset()
    let _ = st_node.bind_text(1, workspace_id)
    let _ = st_node.bind_text(2, nid)
    let _ = st_node.bind_text(3, cls_id)
    let _ = st_node.bind_text(4, cls_id + " " + nid)
    let _ = st_node.bind_text(5, comm_id)
    let _ = st_node.bind_double(6, rank)
    let _ = st_node.bind_text(7, src_file)
    let _ = st_node.bind_text(8, "rev_bench_001")
    if st_node.step() != SQLITE_DONE {
      st_node.finalize()
      st_et.finalize()
      return fail(StorageError("seed kg_nodes failed"))
    }
    st_et.reset()
    let _ = st_et.bind_text(1, workspace_id)
    let _ = st_et.bind_text(2, nid)
    let _ = st_et.bind_text(3, cls_id)
    if st_et.step() != SQLITE_DONE {
      st_node.finalize()
      st_et.finalize()
      return fail(StorageError("seed ont_entity_types failed"))
    }
  }
  st_node.finalize()
  st_et.finalize()

  let st_edge = match
    db.prepare(
      "INSERT OR IGNORE INTO kg_edges(workspace_id, src_id, rel, dst_id, source_id, source_rev, trust_class) VALUES (?1, ?2, ?3, ?4, ?5, 'rev_bench_001', 'untrusted_evidence');",
    ) {
    Err(e) => return fail(e)
    Ok(s) => s
  }
  let rng : Ref[Int64] = { val: 0x5E10_BEEFL }
  let rels = ["calls", "imports", "uses", "references"]
  let mut inserted = 0
  let mut attempts = 0
  let max_attempts = edge_count * 3
  while inserted < edge_count && attempts < max_attempts {
    let src_idx = if attempts < edge_count {
      attempts % node_count
    } else {
      (kg_lcg_next(rng) % node_count.to_int64()).to_int()
    }
    let comm_idx = src_idx % num_comms
    let step_kind = attempts % 4
    let comm_sz = if node_count / num_comms > 0 {
      node_count / num_comms
    } else {
      1
    }
    let (rel, dst_idx) = if step_kind == 0 {
      let next_local = ((src_idx / num_comms) + 1) % comm_sz
      ("calls", (next_local * num_comms + comm_idx) % node_count)
    } else if step_kind == 1 {
      let local_i = src_idx / num_comms
      if local_i + 1 < comm_sz {
        ("partOf", ((local_i + 1) * num_comms + comm_idx) % node_count)
      } else {
        let r = (kg_lcg_next(rng) % node_count.to_int64()).to_int()
        ("uses", if r == src_idx { (r + 1) % node_count } else { r })
      }
    } else if step_kind == 2 {
      let offset = 2 + (kg_lcg_next(rng) % 7L).to_int()
      let next_local = ((src_idx / num_comms) + offset) % comm_sz
      let rname = rels[(kg_lcg_next(rng) % rels.length().to_int64()).to_int()]
      (rname, (next_local * num_comms + comm_idx) % node_count)
    } else {
      let r = (kg_lcg_next(rng) % node_count.to_int64()).to_int()
      let target = if r == src_idx { (r + 1) % node_count } else { r }
      let rname = rels[(kg_lcg_next(rng) % rels.length().to_int64()).to_int()]
      (rname, target)
    }
    attempts = attempts + 1
    if src_idx == dst_idx {
      continue
    }
    st_edge.reset()
    let _ = st_edge.bind_text(1, workspace_id)
    let _ = st_edge.bind_text(2, "n_" + kg_pad5(src_idx))
    let _ = st_edge.bind_text(3, rel)
    let _ = st_edge.bind_text(4, "n_" + kg_pad5(dst_idx))
    let _ = st_edge.bind_text(
      5,
      "src/mod_" + kg_pad2(comm_idx) + "/edges.mbt:" + ((src_idx % 900) + 1).to_string(),
    )
    if st_edge.step() == SQLITE_DONE {
      if db.changes() > 0 {
        inserted = inserted + 1
      }
    }
  }
  st_edge.finalize()

  let real_digest = match compute_graph_digest(db, workspace_id) {
    Err(e) => return fail(e)
    Ok(d) => d
  }
  let meta : KgMeta = {
    workspace_id,
    generation: 1L,
    graph_digest: real_digest,
    ontology_version: 1L,
    ranking_profile: "spark_hot_v1",
  }
  match kg_write_meta_tx(db, meta) {
    Err(e) => return fail(e)
    Ok(_) => ()
  }
  match db.exec("COMMIT;") {
    Err(e) => return fail(e)
    Ok(_) => ()
  }
  ignore(db.exec("ANALYZE;"))
  Ok(meta)
}

///|
/// Runs the live hot graph & ontology benchmark (`SRC-040`):
/// seeds (if needed) a multi-community graph, warms up the prepared query handle,
/// executes `query_count` seeded local queries across all 4 query kinds, and
/// reports overall + per-kind p50/p95/p99/max latency in microseconds along with
/// limit-hit and error counts.
pub fn run_hot_kg_benchmark(
  db : SqlDb,
  workspace_id? : String = "bench_ws",
  node_count? : Int = 10000,
  edge_count? : Int = 40000,
  query_count? : Int = 10000,
  warmup_count? : Int = 200,
  storage_origin? : StorageOrigin = RamTmpfsProjection,
) -> Result[KgBenchmarkReport, DreamscapeError] {
  match kg_init_schema(db, mode=RamTmpfs) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let meta = match kg_read_meta(db, workspace_id) {
    Err(e) => return Err(e)
    Ok(Some(m)) => m
    Ok(None) =>
      match seed_hot_kg_fixture(db, workspace_id~, node_count~, edge_count~) {
        Err(e) => return Err(e)
        Ok(m) => m
      }
  }

  let sess = match KgQuerySession::open(db, workspace_id, storage_origin~) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  defer sess.close()

  let classes = [
    "Entity", "CodeSymbol", "Artifact", "Function", "TypeDef", "Module",
    "SpecDoc", "TestCase", "VerifiedFunction",
  ]
  let rng : Ref[Int64] = { val: 0x1337_CAFE_0040L }
  let num_comms = 50
  let eff_nodes = if node_count > 0 { node_count } else { 1 }

  // Warmup phase (unmeasured)
  for i = 0; i < warmup_count; i = i + 1 {
    let qkind = i % 4
    let r1 = (kg_lcg_next(rng) % eff_nodes.to_int64()).to_int()
    if qkind == 0 {
      ignore(sess.query_neighborhood("n_" + kg_pad5(r1), meta.generation))
    } else if qkind == 1 {
      let comm = r1 % num_comms
      let local_next = ((r1 / num_comms) + 3) % (if eff_nodes / num_comms > 0 { eff_nodes / num_comms } else { 1 })
      let dst = (local_next * num_comms + comm) % eff_nodes
      ignore(
        sess.query_shortest_path(
          "n_" + kg_pad5(r1),
          "n_" + kg_pad5(dst),
          meta.generation,
        ),
      )
    } else if qkind == 2 {
      let cid = classes[i % classes.length()]
      ignore(sess.query_class_expansion(cid, meta.generation))
    } else {
      let cid = classes[i % classes.length()]
      let comm_id = "comm_" + kg_pad2(r1 % num_comms)
      ignore(
        sess.query_typed_entities(
          cid,
          meta.generation,
          community_id=Some(comm_id),
          min_god_rank=Some(10.0),
        ),
      )
    }
  }

  // Measured phase across all 4 query kinds
  let all_ns : Array[Int64] = []
  let kind_ns : Array[Array[Int64]] = [[], [], [], []]
  let kind_limits : FixedArray[Int] = FixedArray::make(4, 0)
  let kind_errors : FixedArray[Int] = FixedArray::make(4, 0)

  for i = 0; i < query_count; i = i + 1 {
    let qkind = i % 4
    let r1 = (kg_lcg_next(rng) % eff_nodes.to_int64()).to_int()
    let t0 = clock_monotonic_ns()
    if qkind == 0 {
      match sess.query_neighborhood("n_" + kg_pad5(r1), meta.generation) {
        Err(_) => kind_errors[0] = kind_errors[0] + 1
        Ok(res) =>
          if res.outcome.is_limit() {
            kind_limits[0] = kind_limits[0] + 1
          }
      }
    } else if qkind == 1 {
      let comm = r1 % num_comms
      let comm_sz = if eff_nodes / num_comms > 0 {
        eff_nodes / num_comms
      } else {
        1
      }
      let local_next = ((r1 / num_comms) + 2 + (i % 3)) % comm_sz
      let dst = (local_next * num_comms + comm) % eff_nodes
      match
        sess.query_shortest_path(
          "n_" + kg_pad5(r1),
          "n_" + kg_pad5(dst),
          meta.generation,
        ) {
        Err(_) => kind_errors[1] = kind_errors[1] + 1
        Ok(res) =>
          if res.outcome.is_limit() {
            kind_limits[1] = kind_limits[1] + 1
          }
      }
    } else if qkind == 2 {
      let cid = classes[i % classes.length()]
      match sess.query_class_expansion(cid, meta.generation) {
        Err(_) => kind_errors[2] = kind_errors[2] + 1
        Ok(res) =>
          if res.outcome.is_limit() {
            kind_limits[2] = kind_limits[2] + 1
          }
      }
    } else {
      let cid = classes[i % classes.length()]
      let comm_id = "comm_" + kg_pad2(r1 % num_comms)
      match
        sess.query_typed_entities(
          cid,
          meta.generation,
          community_id=Some(comm_id),
          min_god_rank=Some(5.0),
        ) {
        Err(_) => kind_errors[3] = kind_errors[3] + 1
        Ok(res) =>
          if res.outcome.is_limit() {
            kind_limits[3] = kind_limits[3] + 1
          }
      }
    }
    let dt = clock_monotonic_ns() - t0
    all_ns.push(dt)
    kind_ns[qkind].push(dt)
  }

  all_ns.sort()
  let kind_names = [
    "neighborhood", "shortest_path", "class_expansion", "typed_entities",
  ]
  let per_kind : Array[KgQueryKindStats] = []
  let mut total_limits = 0
  let mut total_errors = 0
  for k = 0; k < 4; k = k + 1 {
    kind_ns[k].sort()
    let kmax = if kind_ns[k].length() > 0 {
      kind_ns[k][kind_ns[k].length() - 1] / 1000L
    } else {
      0L
    }
    total_limits = total_limits + kind_limits[k]
    total_errors = total_errors + kind_errors[k]
    per_kind.push({
      kind: kind_names[k],
      count: kind_ns[k].length(),
      p50_us: kg_percentile_us(kind_ns[k], 50, 100),
      p95_us: kg_percentile_us(kind_ns[k], 95, 100),
      p99_us: kg_percentile_us(kind_ns[k], 99, 100),
      max_us: kmax,
      limit_hits: kind_limits[k],
      errors: kind_errors[k],
    })
  }
  let overall_max = if all_ns.length() > 0 {
    all_ns[all_ns.length() - 1] / 1000L
  } else {
    0L
  }
  let actual_nodes = match kg_count_rows(db, "kg_nodes", workspace_id) {
    Ok(c) => c.to_int()
    Err(_) => node_count
  }
  let actual_edges = match kg_count_rows(db, "kg_edges", workspace_id) {
    Ok(c) => c.to_int()
    Err(_) => edge_count
  }

  Ok({
    node_count: actual_nodes,
    edge_count: actual_edges,
    total_queries: all_ns.length(),
    p50_us: kg_percentile_us(all_ns, 50, 100),
    p95_us: kg_percentile_us(all_ns, 95, 100),
    p99_us: kg_percentile_us(all_ns, 99, 100),
    max_us: overall_max,
    total_limit_hits: total_limits,
    total_errors,
    storage_origin,
    per_kind,
  })
}
