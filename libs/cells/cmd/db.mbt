///|
/// SQLite WAL-mode CAS Registry directly wired into `@cells` & `@proofs`.
/// Implements P0-09, P0-10, P0-12, P1-02, Opus 01b W7.3/W5.2, W9.6, W9.4, W7.2, W9.2,
/// and Dogfood #170 actual GC duration tracking.

///|
pub struct DbCellRow {
  cell : String
  task : String
  host : String
  path : String
  cgroup : String
  base : String
  state : String
  candidate : String?
  candidate_ref : String?
  salvage_ref : String?
  salvage_expires_ms : Int64?
  hold_expires_ms : Int64?
  lease_expires_ms : Int64
  created_ms : Int64
  updated_ms : Int64
  started_ms : Int64?
  cgroup_observed : Bool
  reclaim_started_ms : Int64?
  sealed_ms : Int64?
  reclaimed_ms : Int64?
  disk_bytes : Int64
  collector_owner : String?
  collector_fence : Int64
  collector_lease_expires_ms : Int64
  version : Int64
}

///|
fn DbCellRow::to_cell_record(self : DbCellRow) -> @cells.CellRecord {
  let st = match @cells.CellState::from_wire_string(self.state) {
    Some(s) => s
    None => @cells.Abandoned
  }
  {
    cell: self.cell,
    task: self.task,
    host: self.host,
    path: self.path,
    cgroup: self.cgroup,
    base: self.base,
    state: st,
    candidate: self.candidate,
    candidate_ref: self.candidate_ref,
    salvage_ref: self.salvage_ref,
    salvage_expires_ms: self.salvage_expires_ms,
    hold_expires_ms: self.hold_expires_ms,
    lease_expires_ms: self.lease_expires_ms,
    created_ms: self.created_ms,
    updated_ms: self.updated_ms,
    started_ms: self.started_ms,
    cgroup_observed: self.cgroup_observed,
    reclaim_started_ms: self.reclaim_started_ms,
    sealed_ms: self.sealed_ms,
    reclaimed_ms: self.reclaimed_ms,
    disk_bytes: self.disk_bytes,
    scratch_accounting: None,
    collector_owner: self.collector_owner,
    collector_fence: self.collector_fence,
    collector_lease_expires_ms: self.collector_lease_expires_ms,
    version: self.version,
  }
}

///|
fn DbCellRow::to_json(self : DbCellRow) -> String {
  json_obj([
    ("base", @cells.json_str(self.base)),
    ("candidate", @cells.json_opt_str(self.candidate)),
    ("candidate_ref", @cells.json_opt_str(self.candidate_ref)),
    ("cell", @cells.json_str(self.cell)),
    ("cgroup", @cells.json_str(self.cgroup)),
    ("cgroup_observed", json_bool(self.cgroup_observed)),
    ("collector_fence", self.collector_fence.to_string()),
    ("collector_lease_expires_ms", self.collector_lease_expires_ms.to_string()),
    ("collector_owner", @cells.json_opt_str(self.collector_owner)),
    ("created_ms", self.created_ms.to_string()),
    ("disk_bytes", self.disk_bytes.to_string()),
    ("hold_expires_ms", @cells.json_opt_i64(self.hold_expires_ms)),
    ("host", @cells.json_str(self.host)),
    ("lease_expires_ms", self.lease_expires_ms.to_string()),
    ("path", @cells.json_str(self.path)),
    ("reclaim_started_ms", @cells.json_opt_i64(self.reclaim_started_ms)),
    ("reclaimed_ms", @cells.json_opt_i64(self.reclaimed_ms)),
    ("salvage_expires_ms", @cells.json_opt_i64(self.salvage_expires_ms)),
    ("salvage_ref", @cells.json_opt_str(self.salvage_ref)),
    ("sealed_ms", @cells.json_opt_i64(self.sealed_ms)),
    ("started_ms", @cells.json_opt_i64(self.started_ms)),
    ("state", @cells.json_str(self.state)),
    ("task", @cells.json_str(self.task)),
    ("updated_ms", self.updated_ms.to_string()),
    ("version", self.version.to_string()),
  ])
}

///|
pub struct QueueEntryRow {
  cell : String
  candidate_ref : String
  commit_oid : String
  base_oid : String
  status : String
  enqueued_ms : Int64
  updated_ms : Int64
}

///|
pub struct ValidationSlotRow {
  slot_id : String
  path : String
  holder : String?
  lease_token : String?
  lease_expires_ms : Int64
  checked_out_commit : String?
  checked_out_tree : String?
  generation : Int64
}

///|
pub struct JournalOpRow {
  op_id : String
  op_type : String
  cell : String
  phase : String
  expected_head : String?
  target_commit : String?
  validated_tree : String?
  members_json : String?
  receipt_json : String?
  updated_ms : Int64
}

///|
pub struct AuditRow {
  id : Int64
  ts_ms : Int64
  cell : String
  role : String
  action : String
  reason : String
  dry_run : Int64
}

///|
pub struct DbSnapshot {
  meta : Map[String, String]
  cells : Map[String, DbCellRow]
  queue : Map[String, QueueEntryRow]
  slots : Array[ValidationSlotRow]
  journals : Array[JournalOpRow]
  audits : Array[AuditRow]
  counters : Map[String, Int64]
}

///|
const CELL_SELECT_COLS : String =
  "cell, task, host, path, cgroup, base, state, candidate, candidate_ref, " +
  "salvage_ref, salvage_expires_ms, hold_expires_ms, lease_expires_ms, " +
  "created_ms, updated_ms, sealed_ms, reclaimed_ms, disk_bytes, " +
  "collector_owner, collector_fence, collector_lease_expires_ms, version, " +
  "started_ms, cgroup_observed, reclaim_started_ms"

///|
fn read_cell_row(stmt : SqlStmt) -> DbCellRow {
  {
    cell: stmt.col_text(0),
    task: stmt.col_text(1),
    host: stmt.col_text(2),
    path: stmt.col_text(3),
    cgroup: stmt.col_text(4),
    base: stmt.col_text(5),
    state: stmt.col_text(6),
    candidate: stmt.col_opt_text(7),
    candidate_ref: stmt.col_opt_text(8),
    salvage_ref: stmt.col_opt_text(9),
    salvage_expires_ms: stmt.col_opt_i64(10),
    hold_expires_ms: stmt.col_opt_i64(11),
    lease_expires_ms: stmt.col_i64(12),
    created_ms: stmt.col_i64(13),
    updated_ms: stmt.col_i64(14),
    sealed_ms: stmt.col_opt_i64(15),
    reclaimed_ms: stmt.col_opt_i64(16),
    disk_bytes: stmt.col_i64(17),
    collector_owner: stmt.col_opt_text(18),
    collector_fence: stmt.col_i64(19),
    collector_lease_expires_ms: stmt.col_i64(20),
    version: stmt.col_i64(21),
    started_ms: stmt.col_opt_i64(22),
    cgroup_observed: stmt.col_i64(23) != 0L,
    reclaim_started_ms: stmt.col_opt_i64(24),
  }
}

///|
pub struct CellRegistryDB {
  db_path : String
}

///|
fn CellRegistryDB::new(db_path : String) -> CellRegistryDB {
  { db_path: path_abs(db_path) }
}

///|
fn CellRegistryDB::connect(self : CellRegistryDB) -> Result[SqlConn, HostError] {
  if !path_exists(self.db_path) {
    return Err(RegistryUnreachable("registry db missing: " + self.db_path))
  }
  let conn = match SqlConn::open(self.db_path, read_only=false) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  match ensure_cell_columns(conn) {
    Ok(_) => Ok(conn)
    Err(e) => {
      conn.close()
      Err(e)
    }
  }
}

///|
fn meta_get(meta : Map[String, String], key : String, default_val : String) -> String {
  match meta.get(key) {
    Some(v) => v
    None => default_val
  }
}

///|
fn meta_get_i64(meta : Map[String, String], key : String, default_val : Int64) -> Int64 {
  match meta.get(key) {
    Some(v) =>
      match parse_i64_strict(v) {
        Some(n) => n
        None => default_val
      }
    None => default_val
  }
}

///|
fn get_meta_in_conn(conn : SqlConn) -> Result[Map[String, String], HostError] {
  let stmt = match conn.prepare("SELECT key, value FROM meta") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let m : Map[String, String] = Map([])
  while true {
    let rc = stmt.step()
    if rc == SQLITE_ROW {
      m.set(stmt.col_text(0), stmt.col_text(1))
    } else if rc == SQLITE_DONE {
      break
    } else {
      stmt.finalize()
      return Err(RegistryUnreachable("failed reading meta: " + conn.errmsg()))
    }
  }
  stmt.finalize()
  Ok(m)
}

///|
fn ensure_healthy(meta : Map[String, String]) -> Result[Unit, HostError] {
  if meta_get(meta, "healthy", "0") != "1" {
    Err(RegistryUnreachable("registry marked unhealthy (fail-closed)"))
  } else {
    Ok(())
  }
}

///|
fn now_ms_from_meta(meta : Map[String, String]) -> Int64 {
  let off = meta_get_i64(meta, "clock_offset_ms", 0L)
  ffi_time_now_ms() + off
}

///|
fn insert_audit_in_conn(
  conn : SqlConn,
  ts_ms : Int64,
  cell : String,
  role : String,
  action : String,
  reason : String,
  dry_run? : Bool = false,
) -> Result[Unit, HostError] {
  let stmt = match conn.prepare(
    "INSERT INTO audit_log (ts_ms, cell, role, action, reason, dry_run) VALUES (?, ?, ?, ?, ?, ?)"
  ) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  stmt.bind_i64(1, ts_ms)
  stmt.bind_text(2, cell)
  stmt.bind_text(3, role)
  stmt.bind_text(4, action)
  stmt.bind_text(5, reason)
  stmt.bind_i64(6, if dry_run { 1L } else { 0L })
  stmt.exec_done()
}

///|
fn fetch_cell_in_conn(conn : SqlConn, cell_id : String) -> Result[DbCellRow?, HostError] {
  let stmt = match conn.prepare("SELECT " + CELL_SELECT_COLS + " FROM cells WHERE cell = ?") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  stmt.bind_text(1, cell_id)
  let rc = stmt.step()
  if rc == SQLITE_ROW {
    let r = read_cell_row(stmt)
    stmt.finalize()
    Ok(Some(r))
  } else if rc == SQLITE_DONE {
    stmt.finalize()
    Ok(None)
  } else {
    stmt.finalize()
    Err(RegistryUnreachable("select cell failed: " + conn.errmsg()))
  }
}

///|
fn ensure_cell_columns(conn : SqlConn) -> Result[Unit, HostError] {
  let stmt = match conn.prepare("PRAGMA table_info(cells)") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let cols : Map[String, Bool] = Map([])
  while true {
    let rc = stmt.step()
    if rc == SQLITE_ROW {
      cols.set(stmt.col_text(1), true)
    } else {
      break
    }
  }
  stmt.finalize()
  if cols.is_empty() {
    return Ok(())
  }
  if !(cols.get("collector_lease_expires_ms") is Some(true)) {
    match conn.exec("ALTER TABLE cells ADD COLUMN collector_lease_expires_ms INTEGER NOT NULL DEFAULT 0") {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
  }
  if !(cols.get("started_ms") is Some(true)) {
    match conn.exec("ALTER TABLE cells ADD COLUMN started_ms INTEGER") {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
  }
  if !(cols.get("cgroup_observed") is Some(true)) {
    match conn.exec("ALTER TABLE cells ADD COLUMN cgroup_observed INTEGER NOT NULL DEFAULT 0") {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
  }
  if !(cols.get("reclaim_started_ms") is Some(true)) {
    match conn.exec("ALTER TABLE cells ADD COLUMN reclaim_started_ms INTEGER") {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
  }
  Ok(())
}

///|
fn CellRegistryDB::init_db(
  self : CellRegistryDB,
  hub_path~ : String,
  cells_root~ : String,
  trash_root~ : String,
  validation_root~ : String,
  default_lease_ms? : Int64 = 600_000L,
  renew_interval_ms? : Int64 = 60_000L,
  startup_grace_ms? : Int64 = 3_000L,
  salvage_ttl_ms? : Int64 = 259_200_000L,
  candidate_orphan_grace_ms? : Int64 = 300_000L,
  high_water_bytes? : Int64 = 10_737_418_240L,
  max_cells? : Int = 2000,
  per_cell_max_bytes? : Int64 = 2_147_483_648L,
  max_salvage_bytes? : Int64 = 52_428_800L,
  validation_pool_size? : Int = 2,
  unit_namespace? : String = "",
  collector_lease_ms? : Int64 = 60_000L,
  supervisor_uid? : Int = -1,
  supervisor_gid? : Int = -1,
  worker_uid? : Int = -1,
  worker_gid? : Int = -1,
  boundary_mode? : String = "userns_and_ro_bind",
) -> Result[Unit, HostError] {
  ignore(host_mkdir_p(path_dirname(self.db_path)))
  let conn = match SqlConn::open(self.db_path, read_only=false) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let schema_sql =
    #|CREATE TABLE IF NOT EXISTS meta (
    #|  key TEXT PRIMARY KEY,
    #|  value TEXT NOT NULL
    #|);
    #|CREATE TABLE IF NOT EXISTS cells (
    #|  cell TEXT PRIMARY KEY,
    #|  task TEXT NOT NULL,
    #|  host TEXT NOT NULL,
    #|  path TEXT NOT NULL,
    #|  cgroup TEXT NOT NULL,
    #|  base TEXT NOT NULL,
    #|  state TEXT NOT NULL,
    #|  candidate TEXT,
    #|  candidate_ref TEXT,
    #|  salvage_ref TEXT,
    #|  salvage_expires_ms INTEGER,
    #|  hold_expires_ms INTEGER,
    #|  lease_expires_ms INTEGER NOT NULL,
    #|  created_ms INTEGER NOT NULL,
    #|  updated_ms INTEGER NOT NULL,
    #|  started_ms INTEGER,
    #|  cgroup_observed INTEGER NOT NULL DEFAULT 0,
    #|  reclaim_started_ms INTEGER,
    #|  sealed_ms INTEGER,
    #|  reclaimed_ms INTEGER,
    #|  disk_bytes INTEGER NOT NULL DEFAULT 0,
    #|  collector_owner TEXT,
    #|  collector_fence INTEGER NOT NULL DEFAULT 0,
    #|  collector_lease_expires_ms INTEGER NOT NULL DEFAULT 0,
    #|  version INTEGER NOT NULL DEFAULT 1
    #|);
    #|CREATE TABLE IF NOT EXISTS queue_entries (
    #|  cell TEXT PRIMARY KEY,
    #|  candidate_ref TEXT NOT NULL,
    #|  commit_oid TEXT NOT NULL,
    #|  base_oid TEXT NOT NULL,
    #|  status TEXT NOT NULL,
    #|  enqueued_ms INTEGER NOT NULL,
    #|  updated_ms INTEGER NOT NULL
    #|);
    #|CREATE TABLE IF NOT EXISTS validation_slots (
    #|  slot_id TEXT PRIMARY KEY,
    #|  path TEXT NOT NULL,
    #|  holder TEXT,
    #|  lease_token TEXT,
    #|  lease_expires_ms INTEGER NOT NULL DEFAULT 0,
    #|  checked_out_commit TEXT,
    #|  checked_out_tree TEXT,
    #|  generation INTEGER NOT NULL DEFAULT 1
    #|);
    #|CREATE TABLE IF NOT EXISTS journal_ops (
    #|  op_id TEXT PRIMARY KEY,
    #|  op_type TEXT NOT NULL,
    #|  cell TEXT NOT NULL,
    #|  phase TEXT NOT NULL,
    #|  expected_head TEXT,
    #|  target_commit TEXT,
    #|  validated_tree TEXT,
    #|  members_json TEXT,
    #|  receipt_json TEXT,
    #|  updated_ms INTEGER NOT NULL
    #|);
    #|CREATE TABLE IF NOT EXISTS audit_log (
    #|  id INTEGER PRIMARY KEY AUTOINCREMENT,
    #|  ts_ms INTEGER NOT NULL,
    #|  cell TEXT NOT NULL,
    #|  role TEXT NOT NULL,
    #|  action TEXT NOT NULL,
    #|  reason TEXT NOT NULL,
    #|  dry_run INTEGER NOT NULL DEFAULT 0
    #|);
    #|CREATE TABLE IF NOT EXISTS metrics_counters (
    #|  key TEXT PRIMARY KEY,
    #|  value INTEGER NOT NULL DEFAULT 0
    #|);
  match conn.exec(schema_sql) {
    Err(e) => { conn.close(); return Err(e) }
    Ok(_) => ()
  }
  match ensure_cell_columns(conn) {
    Err(e) => { conn.close(); return Err(e) }
    Ok(_) => ()
  }
  let sup_u = if supervisor_uid < 0 { ffi_geteuid() } else { supervisor_uid }
  let sup_g = if supervisor_gid < 0 { ffi_getegid() } else { supervisor_gid }
  let wrk_u = if worker_uid < 0 {
    if sup_u != 65534 { 65534 } else { 65533 }
  } else {
    worker_uid
  }
  let wrk_g = if worker_gid < 0 {
    if sup_g != 65534 { 65534 } else { 65533 }
  } else {
    worker_gid
  }
  let abs_hub = path_abs(hub_path)
  let abs_cells = path_abs(cells_root)
  let abs_trash = path_abs(trash_root)
  let abs_val = path_abs(validation_root)
  let ns = if unit_namespace.length() > 0 {
    unit_namespace
  } else {
    str_prefix(sha256_hex(abs_hub), 10)
  }
  let defaults : Array[(String, String)] = [
    ("hub_path", abs_hub),
    ("cells_root", abs_cells),
    ("trash_root", abs_trash),
    ("validation_root", abs_val),
    ("unit_namespace", ns),
    ("supervisor_uid", sup_u.to_string()),
    ("supervisor_gid", sup_g.to_string()),
    ("worker_uid", wrk_u.to_string()),
    ("worker_gid", wrk_g.to_string()),
    ("boundary_mode", boundary_mode),
    ("collector_lease_ms", collector_lease_ms.to_string()),
    ("healthy", "1"),
    ("clock_offset_ms", "0"),
    ("next_seq", "1"),
    ("entropy_seed", host_random_hex(16)),
    ("default_lease_ms", default_lease_ms.to_string()),
    ("renew_interval_ms", renew_interval_ms.to_string()),
    ("startup_grace_ms", startup_grace_ms.to_string()),
    ("salvage_ttl_ms", salvage_ttl_ms.to_string()),
    ("candidate_orphan_grace_ms", candidate_orphan_grace_ms.to_string()),
    ("high_water_bytes", high_water_bytes.to_string()),
    ("max_cells", max_cells.to_string()),
    ("per_cell_max_bytes", per_cell_max_bytes.to_string()),
    ("max_salvage_bytes", max_salvage_bytes.to_string()),
    ("validation_pool_size", validation_pool_size.to_string()),
  ]
  for kv in defaults {
    let st = match conn.prepare("INSERT OR IGNORE INTO meta (key, value) VALUES (?, ?)") {
      Ok(s) => s
      Err(e) => { conn.close(); return Err(e) }
    }
    st.bind_text(1, kv.0)
    st.bind_text(2, kv.1)
    match st.exec_done() {
      Err(e) => { conn.close(); return Err(e) }
      Ok(_) => ()
    }
  }
  let pool_n = if validation_pool_size > 1 { validation_pool_size } else { 1 }
  let mut i = 0
  while i < pool_n {
    let sid = "val-slot-" + i.to_string()
    let spath = path_join(abs_val, sid)
    let st = match conn.prepare(
      "INSERT OR IGNORE INTO validation_slots (slot_id, path, lease_expires_ms, generation) VALUES (?, ?, 0, 1)"
    ) {
      Ok(s) => s
      Err(e) => { conn.close(); return Err(e) }
    }
    st.bind_text(1, sid)
    st.bind_text(2, spath)
    match st.exec_done() {
      Err(e) => { conn.close(); return Err(e) }
      Ok(_) => ()
    }
    i = i + 1
  }
  let counter_keys = [
    "clean_merges", "textual_conflicts", "validation_failures",
    "reclaim_count", "reclaim_latency_sum_ms", "reclaim_latency_max_ms",
    "salvage_count", "salvage_bytes", "last_maint_ms",
  ]
  for ck in counter_keys {
    let st = match conn.prepare("INSERT OR IGNORE INTO metrics_counters (key, value) VALUES (?, 0)") {
      Ok(s) => s
      Err(e) => { conn.close(); return Err(e) }
    }
    st.bind_text(1, ck)
    match st.exec_done() {
      Err(e) => { conn.close(); return Err(e) }
      Ok(_) => ()
    }
  }
  conn.close()
  ignore(host_chmod(self.db_path, 0o600))
  Ok(())
}

///|
fn CellRegistryDB::get_config(self : CellRegistryDB) -> Result[Map[String, String], HostError] {
  let conn = match self.connect() {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let res = get_meta_in_conn(conn)
  conn.close()
  res
}

///|
fn CellRegistryDB::set_meta(self : CellRegistryDB, key : String, value : String) -> Result[Unit, HostError] {
  let conn = match self.connect() {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  match conn.exec("BEGIN IMMEDIATE") {
    Err(e) => { conn.close(); return Err(e) }
    Ok(_) => ()
  }
  let st = match conn.prepare(
    "INSERT INTO meta (key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value"
  ) {
    Ok(s) => s
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
  }
  st.bind_text(1, key)
  st.bind_text(2, value)
  match st.exec_done() {
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    Ok(_) => ()
  }
  match conn.exec("COMMIT") {
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    Ok(_) => { conn.close(); Ok(()) }
  }
}

///|
fn CellRegistryDB::now_ms(self : CellRegistryDB) -> Result[Int64, HostError] {
  let meta = match self.get_config() {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  match ensure_healthy(meta) {
    Err(e) => return Err(e)
    Ok(_) => Ok(now_ms_from_meta(meta))
  }
}

///|
fn CellRegistryDB::advance_clock_ms(self : CellRegistryDB, delta_ms : Int64) -> Result[Int64, HostError] {
  let conn = match self.connect() {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  match conn.exec("BEGIN IMMEDIATE") {
    Err(e) => { conn.close(); return Err(e) }
    Ok(_) => ()
  }
  let meta = match get_meta_in_conn(conn) {
    Ok(m) => m
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
  }
  let new_off = meta_get_i64(meta, "clock_offset_ms", 0L) + delta_ms
  let st = match conn.prepare("UPDATE meta SET value = ? WHERE key = 'clock_offset_ms'") {
    Ok(s) => s
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
  }
  st.bind_text(1, new_off.to_string())
  match st.exec_done() {
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    Ok(_) => ()
  }
  match conn.exec("COMMIT") {
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    Ok(_) => { conn.close(); Ok(ffi_time_now_ms() + new_off) }
  }
}

///|
fn CellRegistryDB::record_journal(
  self : CellRegistryDB,
  op_id~ : String,
  op_type~ : String,
  cell~ : String,
  phase~ : String,
  expected_head? : String? = None,
  target_commit? : String? = None,
  validated_tree? : String? = None,
  members_json? : String? = None,
  receipt_json? : String? = None,
) -> Result[Unit, HostError] {
  let conn = match self.connect() {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  match conn.exec("BEGIN IMMEDIATE") {
    Err(e) => { conn.close(); return Err(e) }
    Ok(_) => ()
  }
  let meta = match get_meta_in_conn(conn) {
    Ok(m) => m
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
  }
  let now = now_ms_from_meta(meta)
  let sql =
    "INSERT INTO journal_ops (op_id, op_type, cell, phase, expected_head, target_commit, validated_tree, members_json, receipt_json, updated_ms) " +
    "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?) " +
    "ON CONFLICT(op_id) DO UPDATE SET " +
    "phase = excluded.phase, " +
    "expected_head = COALESCE(excluded.expected_head, journal_ops.expected_head), " +
    "target_commit = COALESCE(excluded.target_commit, journal_ops.target_commit), " +
    "validated_tree = COALESCE(excluded.validated_tree, journal_ops.validated_tree), " +
    "members_json = COALESCE(excluded.members_json, journal_ops.members_json), " +
    "receipt_json = COALESCE(excluded.receipt_json, journal_ops.receipt_json), " +
    "updated_ms = excluded.updated_ms"
  let st = match conn.prepare(sql) {
    Ok(s) => s
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
  }
  st.bind_text(1, op_id)
  st.bind_text(2, op_type)
  st.bind_text(3, cell)
  st.bind_text(4, phase)
  st.bind_opt_text(5, expected_head)
  st.bind_opt_text(6, target_commit)
  st.bind_opt_text(7, validated_tree)
  st.bind_opt_text(8, members_json)
  st.bind_opt_text(9, receipt_json)
  st.bind_i64(10, now)
  match st.exec_done() {
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    Ok(_) => ()
  }
  match conn.exec("COMMIT") {
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    Ok(_) => { conn.close(); Ok(()) }
  }
}

///|
fn CellRegistryDB::list_journal_ops(
  self : CellRegistryDB,
  incomplete_only? : Bool = false,
) -> Result[Array[JournalOpRow], HostError] {
  let conn = match self.connect() {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let sql = if incomplete_only {
    "SELECT op_id, op_type, cell, phase, expected_head, target_commit, validated_tree, members_json, receipt_json, updated_ms FROM journal_ops WHERE phase != 'completed' ORDER BY updated_ms ASC"
  } else {
    "SELECT op_id, op_type, cell, phase, expected_head, target_commit, validated_tree, members_json, receipt_json, updated_ms FROM journal_ops ORDER BY updated_ms ASC"
  }
  let st = match conn.prepare(sql) {
    Ok(s) => s
    Err(e) => { conn.close(); return Err(e) }
  }
  let out : Array[JournalOpRow] = []
  while true {
    let rc = st.step()
    if rc == SQLITE_ROW {
      out.push({
        op_id: st.col_text(0),
        op_type: st.col_text(1),
        cell: st.col_text(2),
        phase: st.col_text(3),
        expected_head: st.col_opt_text(4),
        target_commit: st.col_opt_text(5),
        validated_tree: st.col_opt_text(6),
        members_json: st.col_opt_text(7),
        receipt_json: st.col_opt_text(8),
        updated_ms: st.col_i64(9),
      })
    } else {
      break
    }
  }
  st.finalize()
  conn.close()
  Ok(out)
}

///|
fn CellRegistryDB::inc_counter(self : CellRegistryDB, key : String, delta? : Int64 = 1L) -> Result[Unit, HostError] {
  let conn = match self.connect() {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  match conn.exec("BEGIN IMMEDIATE") {
    Err(e) => { conn.close(); return Err(e) }
    Ok(_) => ()
  }
  let st = match conn.prepare(
    "INSERT INTO metrics_counters (key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = value + excluded.value"
  ) {
    Ok(s) => s
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
  }
  st.bind_text(1, key)
  st.bind_i64(2, delta)
  match st.exec_done() {
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    Ok(_) => ()
  }
  match conn.exec("COMMIT") {
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    Ok(_) => { conn.close(); Ok(()) }
  }
}

///|
fn CellRegistryDB::set_counter_max(self : CellRegistryDB, key : String, value : Int64) -> Result[Unit, HostError] {
  let conn = match self.connect() {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  match conn.exec("BEGIN IMMEDIATE") {
    Err(e) => { conn.close(); return Err(e) }
    Ok(_) => ()
  }
  let st = match conn.prepare(
    "INSERT INTO metrics_counters (key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = MAX(value, excluded.value)"
  ) {
    Ok(s) => s
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
  }
  st.bind_text(1, key)
  st.bind_i64(2, value)
  match st.exec_done() {
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    Ok(_) => ()
  }
  match conn.exec("COMMIT") {
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    Ok(_) => { conn.close(); Ok(()) }
  }
}

///|
fn CellRegistryDB::get_counters(self : CellRegistryDB) -> Result[Map[String, Int64], HostError] {
  let conn = match self.connect() {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let st = match conn.prepare("SELECT key, value FROM metrics_counters") {
    Ok(s) => s
    Err(e) => { conn.close(); return Err(e) }
  }
  let m : Map[String, Int64] = Map([])
  while true {
    let rc = st.step()
    if rc == SQLITE_ROW {
      m.set(st.col_text(0), st.col_i64(1))
    } else {
      break
    }
  }
  st.finalize()
  conn.close()
  Ok(m)
}

///|
fn CellRegistryDB::get_cell(self : CellRegistryDB, cell_id : String) -> Result[DbCellRow?, HostError] {
  let conn = match self.connect() {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let res = fetch_cell_in_conn(conn, cell_id)
  conn.close()
  res
}

///|
fn CellRegistryDB::list_cells(self : CellRegistryDB, state? : String? = None) -> Result[Array[DbCellRow], HostError] {
  let conn = match self.connect() {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let st = match state {
    Some(s) => {
      let q = match conn.prepare(
        "SELECT " + CELL_SELECT_COLS + " FROM cells WHERE state = ? ORDER BY created_ms ASC, cell ASC"
      ) {
        Ok(x) => x
        Err(e) => { conn.close(); return Err(e) }
      }
      q.bind_text(1, s)
      q
    }
    None =>
      match conn.prepare("SELECT " + CELL_SELECT_COLS + " FROM cells ORDER BY created_ms ASC, cell ASC") {
        Ok(x) => x
        Err(e) => { conn.close(); return Err(e) }
      }
  }
  let out : Array[DbCellRow] = []
  while true {
    let rc = st.step()
    if rc == SQLITE_ROW {
      out.push(read_cell_row(st))
    } else {
      break
    }
  }
  st.finalize()
  conn.close()
  Ok(out)
}

///|
/// W9.6: Transactional re-check inside SQLite before Row-3 quarantines a cell directory!
/// Returns true iff ANY non-reclaimed cell in SQLite owns `dir_path` or has `cell = dir_name`.
fn CellRegistryDB::is_dir_registered_non_reclaimed_tx(
  self : CellRegistryDB,
  dir_path : String,
  dir_name : String,
) -> Result[Bool, HostError] {
  let conn = match self.connect() {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  match conn.exec("BEGIN IMMEDIATE") {
    Err(e) => { conn.close(); return Err(e) }
    Ok(_) => ()
  }
  let st = match conn.prepare(
    "SELECT 1 FROM cells WHERE state != 'reclaimed' AND (path = ? OR cell = ?) LIMIT 1"
  ) {
    Ok(s) => s
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
  }
  st.bind_text(1, path_norm(dir_path))
  st.bind_text(2, dir_name)
  let found = st.step() == SQLITE_ROW
  st.finalize()
  ignore(conn.exec("COMMIT"))
  conn.close()
  Ok(found)
}

///|
/// W9.2: Check live-cell prune_now guard atomically using verified `@proofs.can_run_prune_now`!
fn CellRegistryDB::check_prune_now_guard(self : CellRegistryDB) -> Result[Unit, HostError] {
  let conn = match self.connect() {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let meta = match get_meta_in_conn(conn) {
    Ok(m) => m
    Err(e) => { conn.close(); return Err(e) }
  }
  match ensure_healthy(meta) {
    Err(e) => { conn.close(); return Err(e) }
    Ok(_) => ()
  }
  let st = match conn.prepare(
    "SELECT SUM(CASE WHEN state='created' THEN 1 ELSE 0 END), SUM(CASE WHEN state='running' THEN 1 ELSE 0 END) FROM cells"
  ) {
    Ok(s) => s
    Err(e) => { conn.close(); return Err(e) }
  }
  let mut created_n = 0
  let mut running_n = 0
  if st.step() == SQLITE_ROW {
    created_n = st.col_i64(0).to_int()
    running_n = st.col_i64(1).to_int()
  }
  st.finalize()
  conn.close()
  if !@proofs.can_run_prune_now(created_n, running_n, true) {
    return Err(
      LiveCellsActive(
        "refusing prune_now while live cells exist (created=" +
        created_n.to_string() + ", running=" + running_n.to_string() + ")"
      )
    )
  }
  Ok(())
}

///|
fn CellRegistryDB::acquire_validation_slot(
  self : CellRegistryDB,
  holder~ : String,
  commit_oid~ : String,
  tree_oid~ : String,
  lease_ms? : Int64 = 120_000L,
) -> Result[ValidationSlotRow, HostError] {
  let conn = match self.connect() {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  match conn.exec("BEGIN IMMEDIATE") {
    Err(e) => { conn.close(); return Err(e) }
    Ok(_) => ()
  }
  let meta = match get_meta_in_conn(conn) {
    Ok(m) => m
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
  }
  match ensure_healthy(meta) {
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    Ok(_) => ()
  }
  let now = now_ms_from_meta(meta)
  let q = match conn.prepare(
    "SELECT slot_id, path FROM validation_slots WHERE holder IS NULL OR lease_expires_ms <= ? ORDER BY slot_id ASC LIMIT 1"
  ) {
    Ok(s) => s
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
  }
  q.bind_i64(1, now)
  if q.step() != SQLITE_ROW {
    q.finalize()
    ignore(conn.exec("ROLLBACK"))
    conn.close()
    return Err(ValidationSlotBusy("all validation slots are exclusively leased"))
  }
  let sid = q.col_text(0)
  q.finalize()

  let token = "vlease-" + host_random_hex(8)
  let u = match conn.prepare(
    "UPDATE validation_slots SET holder=?, lease_token=?, lease_expires_ms=?, checked_out_commit=?, checked_out_tree=? " +
    "WHERE slot_id=? AND (holder IS NULL OR lease_expires_ms <= ?)"
  ) {
    Ok(s) => s
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
  }
  u.bind_text(1, holder)
  u.bind_text(2, token)
  u.bind_i64(3, now + lease_ms)
  u.bind_text(4, commit_oid)
  u.bind_text(5, tree_oid)
  u.bind_text(6, sid)
  u.bind_i64(7, now)
  match u.exec_done() {
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    Ok(_) => ()
  }
  if conn.changes() != 1 {
    ignore(conn.exec("ROLLBACK"))
    conn.close()
    return Err(ValidationSlotBusy("race acquiring validation slot " + sid))
  }
  let sel = match conn.prepare(
    "SELECT slot_id, path, holder, lease_token, lease_expires_ms, checked_out_commit, checked_out_tree, generation FROM validation_slots WHERE slot_id = ?"
  ) {
    Ok(s) => s
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
  }
  sel.bind_text(1, sid)
  let slot : ValidationSlotRow = if sel.step() == SQLITE_ROW {
    {
      slot_id: sel.col_text(0),
      path: sel.col_text(1),
      holder: sel.col_opt_text(2),
      lease_token: sel.col_opt_text(3),
      lease_expires_ms: sel.col_i64(4),
      checked_out_commit: sel.col_opt_text(5),
      checked_out_tree: sel.col_opt_text(6),
      generation: sel.col_i64(7),
    }
  } else {
    sel.finalize()
    ignore(conn.exec("ROLLBACK"))
    conn.close()
    return Err(ValidationSlotBusy("missing validation slot " + sid))
  }
  sel.finalize()
  match conn.exec("COMMIT") {
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    Ok(_) => { conn.close(); Ok(slot) }
  }
}

///|
fn CellRegistryDB::release_validation_slot(
  self : CellRegistryDB,
  slot_id~ : String,
  lease_token~ : String,
) -> Result[Bool, HostError] {
  let conn = match self.connect() {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  match conn.exec("BEGIN IMMEDIATE") {
    Err(e) => { conn.close(); return Err(e) }
    Ok(_) => ()
  }
  let u = match conn.prepare(
    "UPDATE validation_slots SET holder=NULL, lease_token=NULL, lease_expires_ms=0 WHERE slot_id=? AND lease_token=?"
  ) {
    Ok(s) => s
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
  }
  u.bind_text(1, slot_id)
  u.bind_text(2, lease_token)
  match u.exec_done() {
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    Ok(_) => ()
  }
  let released = conn.changes() == 1
  match conn.exec("COMMIT") {
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    Ok(_) => { conn.close(); Ok(released) }
  }
}

///|
fn CellRegistryDB::allocate_cell_record(
  self : CellRegistryDB,
  role~ : String,
  task~ : String,
  host~ : String,
  base~ : String,
  estimated_disk_bytes? : Int64 = 0L,
  lease_ms? : Int64? = None,
) -> Result[DbCellRow, HostError] {
  if role != "supervisor" {
    return Err(UnauthorizedRole("role=" + role + " cannot allocate cell"))
  }
  let conn = match self.connect() {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  match conn.exec("BEGIN IMMEDIATE") {
    Err(e) => { conn.close(); return Err(e) }
    Ok(_) => ()
  }
  let meta = match get_meta_in_conn(conn) {
    Ok(m) => m
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
  }
  match ensure_healthy(meta) {
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    Ok(_) => ()
  }
  let now = now_ms_from_meta(meta)
  let max_cells = meta_get_i64(meta, "max_cells", 2000L)
  let high_water = meta_get_i64(meta, "high_water_bytes", 10_737_418_240L)

  let q = match conn.prepare("SELECT COUNT(*), COALESCE(SUM(disk_bytes), 0) FROM cells WHERE state != 'reclaimed'") {
    Ok(s) => s
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
  }
  let mut active_cnt = 0L
  let mut used_bytes = 0L
  if q.step() == SQLITE_ROW {
    active_cnt = q.col_i64(0)
    used_bytes = q.col_i64(1)
  }
  q.finalize()
  let trash_bytes = host_dir_size(meta_get(meta, "trash_root", ""))
  let total_disk = used_bytes + trash_bytes
  if active_cnt >= max_cells {
    ignore(conn.exec("ROLLBACK"))
    conn.close()
    return Err(AdmissionRejected("active_cells=" + active_cnt.to_string() + " >= max_cells=" + max_cells.to_string()))
  }
  if total_disk + estimated_disk_bytes >= high_water {
    ignore(conn.exec("ROLLBACK"))
    conn.close()
    return Err(
      AdmissionRejected(
        "projected_disk=" + (total_disk + estimated_disk_bytes).to_string() + " >= high_water=" + high_water.to_string()
      )
    )
  }

  let mut seq = meta_get_i64(meta, "next_seq", 1L)
  let seed = meta_get(meta, "entropy_seed", "seed")
  let mut cell_id = ""
  while true {
    // Wired directly to verified `@cells.generate_cell_id`!
    cell_id = @cells.generate_cell_id(seed, seq)
    seq = seq + 1L
    let chk = match conn.prepare("SELECT 1 FROM cells WHERE cell = ?") {
      Ok(s) => s
      Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    }
    chk.bind_text(1, cell_id)
    let exists = chk.step() == SQLITE_ROW
    chk.finalize()
    if !exists {
      break
    }
  }
  let useq = match conn.prepare("UPDATE meta SET value = ? WHERE key = 'next_seq'") {
    Ok(s) => s
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
  }
  useq.bind_text(1, seq.to_string())
  match useq.exec_done() {
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    Ok(_) => ()
  }

  let cells_root = meta_get(meta, "cells_root", "")
  let hub_path = meta_get(meta, "hub_path", "")
  let cell_path = path_join(cells_root, cell_id)
  match validate_host_cell_path(cell_path, cells_root, hub_path) {
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    Ok(_) => ()
  }
  let ttl = match lease_ms {
    Some(t) => t
    None => meta_get_i64(meta, "default_lease_ms", 600_000L)
  }
  let cgroup = @cells.cell_cgroup_unit(cell_id, unit_namespace=meta_get(meta, "unit_namespace", ""))
  let ins = match conn.prepare(
    "INSERT INTO cells (cell, task, host, path, cgroup, base, state, lease_expires_ms, created_ms, updated_ms, disk_bytes, collector_owner, collector_fence, collector_lease_expires_ms, version, started_ms, cgroup_observed, reclaim_started_ms) " +
    "VALUES (?, ?, ?, ?, ?, ?, 'created', ?, ?, ?, ?, NULL, 0, 0, 1, NULL, 0, NULL)"
  ) {
    Ok(s) => s
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
  }
  ins.bind_text(1, cell_id)
  ins.bind_text(2, task)
  ins.bind_text(3, host)
  ins.bind_text(4, cell_path)
  ins.bind_text(5, cgroup)
  ins.bind_text(6, base)
  ins.bind_i64(7, now + ttl)
  ins.bind_i64(8, now)
  ins.bind_i64(9, now)
  ins.bind_i64(10, estimated_disk_bytes)
  match ins.exec_done() {
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    Ok(_) => ()
  }
  match insert_audit_in_conn(conn, now, cell_id, role, "create_cell", "task=" + task + " base=" + base) {
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    Ok(_) => ()
  }
  let rec = match fetch_cell_in_conn(conn, cell_id) {
    Ok(Some(r)) => r
    Ok(None) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(CellErr("cell vanished after insert")) }
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
  }
  match conn.exec("COMMIT") {
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    Ok(_) => { conn.close(); Ok(rec) }
  }
}

///|
/// P1-02 & W9.4: Atomically claim exclusive monotonic collector ownership BEFORE external host ops.
/// Wired directly into `@proofs.can_reclaim_cell` and `@proofs.next_collector_fence`.
fn CellRegistryDB::claim_for_reclaim(
  self : CellRegistryDB,
  role~ : String,
  cell_id~ : String,
  expected_version~ : Int64,
  collector_id~ : String,
  reason? : String = "",
  collector_lease_ms? : Int64? = None,
  takeover? : Bool = false,
) -> Result[DbCellRow, HostError] {
  if role != "collector" {
    return Err(UnauthorizedRole("role=" + role + " cannot claim_for_reclaim"))
  }
  let conn = match self.connect() {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  match conn.exec("BEGIN IMMEDIATE") {
    Err(e) => { conn.close(); return Err(e) }
    Ok(_) => ()
  }
  let meta = match get_meta_in_conn(conn) {
    Ok(m) => m
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
  }
  match ensure_healthy(meta) {
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    Ok(_) => ()
  }
  let now = now_ms_from_meta(meta)
  let rec = match fetch_cell_in_conn(conn, cell_id) {
    Ok(Some(r)) => r
    Ok(None) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(CellErr("cell not found: " + cell_id)) }
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
  }
  if rec.version != expected_version {
    ignore(conn.exec("ROLLBACK"))
    conn.close()
    return Err(
      CasVersionMismatch(
        "claim_for_reclaim CAS mismatch on " + cell_id + ": expected=" +
        expected_version.to_string() + " actual=" + rec.version.to_string()
      )
    )
  }
  if rec.state == "reclaimed" {
    ignore(conn.exec("COMMIT"))
    conn.close()
    return Ok(rec)
  }
  let is_live_state = rec.state == "created" || rec.state == "running"
  let next_state = if is_live_state {
    if now < rec.lease_expires_ms {
      ignore(conn.exec("ROLLBACK"))
      conn.close()
      return Err(
        InvalidTransition(
          "refusing to claim live leased cell " + cell_id +
          " (expires=" + rec.lease_expires_ms.to_string() + " > " + now.to_string() + ")"
        )
      )
    }
    "abandoned"
  } else if rec.state == "submitted" || rec.state == "abandoned" || rec.state == "sealed" {
    rec.state
  } else {
    ignore(conn.exec("ROLLBACK"))
    conn.close()
    return Err(InvalidTransition("cannot claim cell in state " + rec.state))
  }
  let has_other_owner = match rec.collector_owner {
    Some(o) => o != collector_id
    None => false
  }
  if !@proofs.can_reclaim_cell(
      is_live_state,
      rec.lease_expires_ms,
      now,
      has_other_owner,
      rec.collector_lease_expires_ms,
      takeover,
    ) {
    ignore(conn.exec("ROLLBACK"))
    conn.close()
    return Err(
      CollectorFenceMismatch(
        "cell " + cell_id + " collector fence/lease conflict for " + collector_id +
        " (owner=" + rec.collector_owner.unwrap_or("none") + ", fence=" + rec.collector_fence.to_string() + ")"
      )
    )
  }
  let col_ttl = match collector_lease_ms {
    Some(t) => if t > 0L { t } else { 1L }
    None => {
      let d = meta_get_i64(meta, "collector_lease_ms", 60_000L)
      if d > 0L { d } else { 1L }
    }
  }
  let new_col_exp = now + col_ttl
  let new_fence = @proofs.next_collector_fence(rec.collector_fence)
  let reclaim_start = match rec.reclaim_started_ms {
    Some(t) => t
    None => now
  }
  let u = match conn.prepare(
    "UPDATE cells SET state=?, collector_owner=?, collector_fence=?, collector_lease_expires_ms=?, " +
    "reclaim_started_ms=?, updated_ms=?, version=version+1 " +
    "WHERE cell=? AND version=? AND collector_fence=?"
  ) {
    Ok(s) => s
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
  }
  u.bind_text(1, next_state)
  u.bind_text(2, collector_id)
  u.bind_i64(3, new_fence)
  u.bind_i64(4, new_col_exp)
  u.bind_i64(5, reclaim_start)
  u.bind_i64(6, now)
  u.bind_text(7, cell_id)
  u.bind_i64(8, expected_version)
  u.bind_i64(9, rec.collector_fence)
  match u.exec_done() {
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    Ok(_) => ()
  }
  if conn.changes() != 1 {
    ignore(conn.exec("ROLLBACK"))
    conn.close()
    return Err(CasVersionMismatch("CAS race claiming " + cell_id))
  }
  let action_tag = if has_other_owner { "claim_takeover" } else { "claim_for_reclaim" }
  match insert_audit_in_conn(
    conn, now, cell_id, role, action_tag,
    "collector=" + collector_id + " prev_owner=" + rec.collector_owner.unwrap_or("none") +
    " fence=" + new_fence.to_string() + " exp=" + new_col_exp.to_string() + " " + reason,
  ) {
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    Ok(_) => ()
  }
  let updated = match fetch_cell_in_conn(conn, cell_id) {
    Ok(Some(r)) => r
    Ok(None) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(CellErr("cell vanished")) }
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
  }
  match conn.exec("COMMIT") {
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    Ok(_) => { conn.close(); Ok(updated) }
  }
}

///|
fn CellRegistryDB::verify_collector_ownership(
  self : CellRegistryDB,
  cell_id~ : String,
  collector_id~ : String,
  expected_fence~ : Int64,
) -> Result[DbCellRow, HostError] {
  let conn = match self.connect() {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let meta = match get_meta_in_conn(conn) {
    Ok(m) => m
    Err(e) => { conn.close(); return Err(e) }
  }
  match ensure_healthy(meta) {
    Err(e) => { conn.close(); return Err(e) }
    Ok(_) => ()
  }
  let now = now_ms_from_meta(meta)
  let rec = match fetch_cell_in_conn(conn, cell_id) {
    Ok(Some(r)) => r
    Ok(None) => { conn.close(); return Err(CellErr("cell not found: " + cell_id)) }
    Err(e) => { conn.close(); return Err(e) }
  }
  conn.close()
  if rec.collector_owner != Some(collector_id) || rec.collector_fence != expected_fence {
    return Err(
      CollectorFenceMismatch(
        "lost collector ownership on " + cell_id + ": expected=(" + collector_id +
        ", fence=" + expected_fence.to_string() + ") actual=(" +
        rec.collector_owner.unwrap_or("none") + ", fence=" + rec.collector_fence.to_string() + ")"
      )
    )
  }
  if rec.collector_lease_expires_ms > 0L && now >= rec.collector_lease_expires_ms {
    return Err(
      CollectorFenceMismatch(
        "collector lease expired on " + cell_id + " for " + collector_id +
        " (fence=" + expected_fence.to_string() + ")"
      )
    )
  }
  Ok(rec)
}

///|
fn CellRegistryDB::transition(
  self : CellRegistryDB,
  role~ : String,
  cell_id~ : String,
  expected_version~ : Int64,
  target_state~ : String,
  reason? : String = "",
  candidate? : String? = None,
  candidate_ref? : String? = None,
  salvage_ref? : String? = None,
  cgroup_observation? : @cells.CgroupObservation? = None,
  expected_fence? : Int64? = None,
  collector_id? : String? = None,
  disk_bytes? : Int64? = None,
  lease_ms? : Int64? = None,
  cgroup_observed? : Bool = false,
) -> Result[DbCellRow, HostError] {
  let conn = match self.connect() {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  match conn.exec("BEGIN IMMEDIATE") {
    Err(e) => { conn.close(); return Err(e) }
    Ok(_) => ()
  }
  let meta = match get_meta_in_conn(conn) {
    Ok(m) => m
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
  }
  match ensure_healthy(meta) {
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    Ok(_) => ()
  }
  let now = now_ms_from_meta(meta)
  let rec = match fetch_cell_in_conn(conn, cell_id) {
    Ok(Some(r)) => r
    Ok(None) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(CellErr("cell not found: " + cell_id)) }
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
  }
  if rec.version != expected_version {
    ignore(conn.exec("ROLLBACK"))
    conn.close()
    return Err(
      CasVersionMismatch(
        "cell=" + cell_id + " expected_version=" + expected_version.to_string() +
        " actual=" + rec.version.to_string()
      )
    )
  }
  let cur_state = rec.state
  if target_state == "running" {
    if role != "supervisor" {
      ignore(conn.exec("ROLLBACK")); conn.close()
      return Err(UnauthorizedRole("role=" + role + " cannot move to running"))
    }
    if rec.collector_owner is Some(o) {
      ignore(conn.exec("ROLLBACK")); conn.close()
      return Err(CollectorFenceMismatch("cell=" + cell_id + " already fenced by collector=" + o))
    }
    if cur_state == "running" {
      ignore(conn.exec("COMMIT")); conn.close()
      return Ok(rec)
    }
    if cur_state != "created" {
      ignore(conn.exec("ROLLBACK")); conn.close()
      return Err(InvalidTransition(cur_state + " -> running"))
    }
    if now >= rec.lease_expires_ms {
      ignore(conn.exec("ROLLBACK")); conn.close()
      return Err(LeaseExpired("cell=" + cell_id + " lease expired at " + rec.lease_expires_ms.to_string()))
    }
    let ttl = match lease_ms {
      Some(t) => t
      None => meta_get_i64(meta, "default_lease_ms", 600_000L)
    }
    let new_exp = if now + ttl > rec.lease_expires_ms { now + ttl } else { rec.lease_expires_ms }
    let u = match conn.prepare(
      "UPDATE cells SET state='running', lease_expires_ms=?, started_ms=?, cgroup_observed=?, updated_ms=?, version=version+1 WHERE cell=? AND version=?"
    ) {
      Ok(s) => s
      Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    }
    u.bind_i64(1, new_exp)
    u.bind_i64(2, now)
    u.bind_i64(3, if cgroup_observed { 1L } else { 0L })
    u.bind_i64(4, now)
    u.bind_text(5, cell_id)
    u.bind_i64(6, expected_version)
    match u.exec_done() {
      Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
      Ok(_) => ()
    }
  } else if target_state == "submitted" {
    if role != "supervisor" {
      ignore(conn.exec("ROLLBACK")); conn.close()
      return Err(UnauthorizedRole("role=" + role + " cannot move to submitted"))
    }
    if cur_state != "running" && cur_state != "submitted" {
      ignore(conn.exec("ROLLBACK")); conn.close()
      return Err(InvalidTransition(cur_state + " -> submitted"))
    }
    let q_st = match conn.prepare("SELECT status FROM queue_entries WHERE cell = ?") {
      Ok(s) => s
      Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    }
    q_st.bind_text(1, cell_id)
    let q_status : String? = if q_st.step() == SQLITE_ROW {
      Some(q_st.col_text(0))
    } else {
      None
    }
    q_st.finalize()
    if q_status == Some("landed") {
      ignore(conn.exec("ROLLBACK")); conn.close()
      return Err(InvalidTransition("landed -> submitted"))
    }
    if rec.collector_owner is Some(o) {
      ignore(conn.exec("ROLLBACK")); conn.close()
      return Err(CollectorFenceMismatch("cell=" + cell_id + " already fenced by collector=" + o))
    }
    if now >= rec.lease_expires_ms {
      ignore(conn.exec("ROLLBACK")); conn.close()
      return Err(LeaseExpired("cell=" + cell_id + " lease expired before submit"))
    }
    if cur_state == "submitted" && rec.candidate == candidate {
      ignore(conn.exec("COMMIT")); conn.close()
      return Ok(rec)
    }
    let cref = match candidate_ref {
      Some(r) => r
      None => "refs/candidates/" + cell_id
    }
    let u = match conn.prepare(
      "UPDATE cells SET state='submitted', candidate=?, candidate_ref=?, updated_ms=?, version=version+1 WHERE cell=? AND version=?"
    ) {
      Ok(s) => s
      Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    }
    u.bind_opt_text(1, candidate)
    u.bind_text(2, cref)
    u.bind_i64(3, now)
    u.bind_text(4, cell_id)
    u.bind_i64(5, expected_version)
    match u.exec_done() {
      Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
      Ok(_) => ()
    }
    if conn.changes() != 1 {
      ignore(conn.exec("ROLLBACK")); conn.close()
      return Err(CasVersionMismatch("CAS race on cell=" + cell_id))
    }
    let iq = match conn.prepare(
      "INSERT OR REPLACE INTO queue_entries (cell, candidate_ref, commit_oid, base_oid, status, enqueued_ms, updated_ms) VALUES (?, ?, ?, ?, 'pending', ?, ?)"
    ) {
      Ok(s) => s
      Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    }
    iq.bind_text(1, cell_id)
    iq.bind_text(2, cref)
    iq.bind_text(3, candidate.unwrap_or(""))
    iq.bind_text(4, rec.base)
    iq.bind_i64(5, now)
    iq.bind_i64(6, now)
    match iq.exec_done() {
      Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
      Ok(_) => ()
    }
  } else if target_state == "abandoned" {
    if role != "supervisor" && role != "collector" {
      ignore(conn.exec("ROLLBACK")); conn.close()
      return Err(UnauthorizedRole("role=" + role + " cannot move to abandoned"))
    }
    if cur_state == "abandoned" {
      ignore(conn.exec("COMMIT")); conn.close()
      return Ok(rec)
    }
    if cur_state != "created" && cur_state != "running" {
      ignore(conn.exec("ROLLBACK")); conn.close()
      return Err(InvalidTransition(cur_state + " -> abandoned"))
    }
    let u = match conn.prepare(
      "UPDATE cells SET state='abandoned', updated_ms=?, version=version+1 WHERE cell=? AND version=?"
    ) {
      Ok(s) => s
      Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    }
    u.bind_i64(1, now)
    u.bind_text(2, cell_id)
    u.bind_i64(3, expected_version)
    match u.exec_done() {
      Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
      Ok(_) => ()
    }
  } else if target_state == "sealed" {
    if role != "collector" {
      ignore(conn.exec("ROLLBACK")); conn.close()
      return Err(UnauthorizedRole("role=" + role + " cannot seal"))
    }
    if cur_state == "sealed" {
      ignore(conn.exec("COMMIT")); conn.close()
      return Ok(rec)
    }
    let ef = match expected_fence {
      Some(f) => f
      None => 0L
    }
    if ef <= 0L || rec.collector_fence != ef || rec.collector_owner is None {
      ignore(conn.exec("ROLLBACK")); conn.close()
      return Err(
        CollectorFenceMismatch(
          "seal requires matching collector_fence (expected=" + ef.to_string() +
          ", actual=" + rec.collector_fence.to_string() + ")"
        )
      )
    }
    match collector_id {
      Some(cid_want) =>
        if rec.collector_owner != Some(cid_want) {
          ignore(conn.exec("ROLLBACK")); conn.close()
          return Err(CollectorFenceMismatch("seal collector mismatch: expected=" + cid_want))
        }
      None => ()
    }
    match cgroup_observation {
      None => {
        ignore(conn.exec("ROLLBACK")); conn.close()
        return Err(ProcessObservationError("cell=" + cell_id + " missing positive cgroup observation"))
      }
      Some(@cells.ObservationError(detail)) => {
        ignore(conn.exec("ROLLBACK")); conn.close()
        return Err(ProcessObservationError("cell=" + cell_id + " cgroup observation failed: " + detail))
      }
      Some(@cells.Populated(cnt)) => {
        ignore(conn.exec("ROLLBACK")); conn.close()
        return Err(ProcessesStillAlive("cell=" + cell_id + " still has processes: " + cnt.to_string()))
      }
      Some(@cells.ConfirmedAbsent) | Some(@cells.ConfirmedEmpty) => ()
    }
    if (cur_state == "created" || cur_state == "running") && now < rec.lease_expires_ms {
      ignore(conn.exec("ROLLBACK")); conn.close()
      return Err(InvalidTransition("cannot seal live leased cell in " + cur_state))
    }
    if cur_state == "reclaimed" {
      ignore(conn.exec("ROLLBACK")); conn.close()
      return Err(InvalidTransition("reclaimed -> sealed"))
    }
    // W7.2: Preserve salvage_ref AND ensure salvage_expires_ms is set whenever salvage_ref is present!
    let sref : String? = match salvage_ref {
      Some(r) => Some(r)
      None => rec.salvage_ref
    }
    let sexp : Int64? = match sref {
      Some(_) =>
        match rec.salvage_expires_ms {
          Some(e) => Some(e)
          None => Some(now + meta_get_i64(meta, "salvage_ttl_ms", 259_200_000L))
        }
      None => rec.salvage_expires_ms
    }
    let u = match conn.prepare(
      "UPDATE cells SET state='sealed', salvage_ref=?, salvage_expires_ms=?, sealed_ms=?, updated_ms=?, version=version+1 " +
      "WHERE cell=? AND version=? AND collector_fence=?"
    ) {
      Ok(s) => s
      Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    }
    u.bind_opt_text(1, sref)
    u.bind_opt_i64(2, sexp)
    u.bind_i64(3, now)
    u.bind_i64(4, now)
    u.bind_text(5, cell_id)
    u.bind_i64(6, expected_version)
    u.bind_i64(7, ef)
    match u.exec_done() {
      Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
      Ok(_) => ()
    }
  } else if target_state == "reclaimed" {
    if role != "collector" {
      ignore(conn.exec("ROLLBACK")); conn.close()
      return Err(UnauthorizedRole("role=" + role + " cannot reclaim"))
    }
    if cur_state == "reclaimed" {
      ignore(conn.exec("COMMIT")); conn.close()
      return Ok(rec)
    }
    let ef = match expected_fence {
      Some(f) => f
      None => 0L
    }
    if ef <= 0L || rec.collector_fence != ef || rec.collector_owner is None {
      ignore(conn.exec("ROLLBACK")); conn.close()
      return Err(CollectorFenceMismatch("reclaim requires matching collector_fence"))
    }
    match collector_id {
      Some(cid_want) =>
        if rec.collector_owner != Some(cid_want) {
          ignore(conn.exec("ROLLBACK")); conn.close()
          return Err(CollectorFenceMismatch("reclaim collector mismatch"))
        }
      None => ()
    }
    if cur_state != "sealed" {
      ignore(conn.exec("ROLLBACK")); conn.close()
      return Err(InvalidTransition(cur_state + " -> reclaimed (must seal first)"))
    }
    // Dogfood #170: Compute actual GC duration via verified `@proofs.reclaim_duration_ms`!
    let latency = @proofs.reclaim_duration_ms(
      now,
      rec.reclaim_started_ms.unwrap_or(0L),
      rec.sealed_ms.unwrap_or(0L),
    )
    let u = match conn.prepare(
      "UPDATE cells SET state='reclaimed', disk_bytes=0, reclaimed_ms=?, updated_ms=?, version=version+1 " +
      "WHERE cell=? AND version=? AND collector_fence=?"
    ) {
      Ok(s) => s
      Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    }
    u.bind_i64(1, now)
    u.bind_i64(2, now)
    u.bind_text(3, cell_id)
    u.bind_i64(4, expected_version)
    u.bind_i64(5, ef)
    match u.exec_done() {
      Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
      Ok(_) => ()
    }
    if conn.changes() != 1 {
      ignore(conn.exec("ROLLBACK")); conn.close()
      return Err(CasVersionMismatch("CAS race on cell=" + cell_id))
    }
    ignore(conn.exec("UPDATE metrics_counters SET value = value + 1 WHERE key = 'reclaim_count'"))
    let usum = conn.prepare("UPDATE metrics_counters SET value = value + ? WHERE key = 'reclaim_latency_sum_ms'")
    match usum {
      Ok(s) => { s.bind_i64(1, latency); ignore(s.exec_done()) }
      Err(_) => ()
    }
    let umax = conn.prepare("UPDATE metrics_counters SET value = MAX(value, ?) WHERE key = 'reclaim_latency_max_ms'")
    match umax {
      Ok(s) => { s.bind_i64(1, latency); ignore(s.exec_done()) }
      Err(_) => ()
    }
  } else {
    ignore(conn.exec("ROLLBACK")); conn.close()
    return Err(InvalidTransition("unknown target state: " + target_state))
  }

  if target_state != "submitted" && target_state != "reclaimed" && conn.changes() != 1 {
    ignore(conn.exec("ROLLBACK")); conn.close()
    return Err(CasVersionMismatch("CAS race on cell=" + cell_id))
  }
  match disk_bytes {
    Some(db) if target_state != "reclaimed" => {
      let ud = conn.prepare("UPDATE cells SET disk_bytes = ? WHERE cell = ?")
      match ud {
        Ok(s) => { s.bind_i64(1, db); s.bind_text(2, cell_id); ignore(s.exec_done()) }
        Err(_) => ()
      }
    }
    _ => ()
  }
  match insert_audit_in_conn(conn, now, cell_id, role, "transition:" + target_state, reason) {
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    Ok(_) => ()
  }
  let updated = match fetch_cell_in_conn(conn, cell_id) {
    Ok(Some(r)) => r
    Ok(None) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(CellErr("cell vanished")) }
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
  }
  match conn.exec("COMMIT") {
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    Ok(_) => { conn.close(); Ok(updated) }
  }
}

///|
fn CellRegistryDB::renew_lease(
  self : CellRegistryDB,
  role~ : String,
  cell_id~ : String,
  expected_version~ : Int64,
  disk_bytes? : Int64? = None,
  lease_ms? : Int64? = None,
  caller_uid? : Int? = None,
) -> Result[DbCellRow, HostError] {
  if role != "supervisor" {
    return Err(UnauthorizedRole("role=" + role + " cannot renew lease"))
  }
  match host_getenv("CELL_ROLE") {
    Some("agent") =>
      return Err(SupervisorBoundaryError("refusing lease renewal from CELL_ROLE=agent context"))
    _ => ()
  }
  let conn = match self.connect() {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  match conn.exec("BEGIN IMMEDIATE") {
    Err(e) => { conn.close(); return Err(e) }
    Ok(_) => ()
  }
  let meta = match get_meta_in_conn(conn) {
    Ok(m) => m
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
  }
  match ensure_healthy(meta) {
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    Ok(_) => ()
  }
  let eff_uid = caller_uid.unwrap_or(ffi_getuid())
  let eff_euid = caller_uid.unwrap_or(ffi_geteuid())
  match meta.get("supervisor_uid") {
    Some(sup_s) =>
      match parse_int_strict(sup_s) {
        Some(sup_u) if eff_uid != sup_u || eff_euid != sup_u => {
          ignore(conn.exec("ROLLBACK")); conn.close()
          return Err(
            SupervisorBoundaryError(
              "lease renewal requires supervisor_uid=" + sup_u.to_string() +
              " (caller uid=" + eff_uid.to_string() + ", euid=" + eff_euid.to_string() + ")"
            )
          )
        }
        _ => ()
      }
    None => ()
  }
  let now = now_ms_from_meta(meta)
  let rec = match fetch_cell_in_conn(conn, cell_id) {
    Ok(Some(r)) => r
    Ok(None) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(CellErr("cell not found: " + cell_id)) }
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
  }
  if rec.version != expected_version {
    ignore(conn.exec("ROLLBACK")); conn.close()
    return Err(CasVersionMismatch("cell=" + cell_id + " version mismatch"))
  }
  if rec.collector_owner is Some(o) {
    ignore(conn.exec("ROLLBACK")); conn.close()
    return Err(CollectorFenceMismatch("cell=" + cell_id + " already fenced by collector=" + o))
  }
  if rec.state != "created" && rec.state != "running" {
    ignore(conn.exec("ROLLBACK")); conn.close()
    return Err(InvalidTransition("cannot renew lease in state=" + rec.state))
  }
  if now >= rec.lease_expires_ms {
    ignore(conn.exec("ROLLBACK")); conn.close()
    return Err(LeaseExpired("cell=" + cell_id + " already expired"))
  }
  let ttl = match lease_ms {
    Some(t) => t
    None => meta_get_i64(meta, "default_lease_ms", 600_000L)
  }
  let dbytes = match disk_bytes {
    Some(d) => d
    None => rec.disk_bytes
  }
  let u = match conn.prepare(
    "UPDATE cells SET lease_expires_ms=?, disk_bytes=?, updated_ms=?, version=version+1 " +
    "WHERE cell=? AND version=? AND collector_owner IS NULL"
  ) {
    Ok(s) => s
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
  }
  u.bind_i64(1, now + ttl)
  u.bind_i64(2, dbytes)
  u.bind_i64(3, now)
  u.bind_text(4, cell_id)
  u.bind_i64(5, expected_version)
  match u.exec_done() {
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    Ok(_) => ()
  }
  if conn.changes() != 1 {
    ignore(conn.exec("ROLLBACK")); conn.close()
    return Err(CasVersionMismatch("CAS race renewing " + cell_id))
  }
  let updated = match fetch_cell_in_conn(conn, cell_id) {
    Ok(Some(r)) => r
    Ok(None) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(CellErr("cell vanished")) }
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
  }
  match conn.exec("COMMIT") {
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    Ok(_) => { conn.close(); Ok(updated) }
  }
}

///|
fn CellRegistryDB::set_debug_hold(
  self : CellRegistryDB,
  role~ : String,
  cell_id~ : String,
  expected_version~ : Int64,
  hold_ms~ : Int64,
) -> Result[DbCellRow, HostError] {
  if role != "supervisor" && role != "collector" {
    return Err(UnauthorizedRole("role=" + role + " cannot set hold"))
  }
  let conn = match self.connect() {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  match conn.exec("BEGIN IMMEDIATE") {
    Err(e) => { conn.close(); return Err(e) }
    Ok(_) => ()
  }
  let meta = match get_meta_in_conn(conn) {
    Ok(m) => m
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
  }
  match ensure_healthy(meta) {
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    Ok(_) => ()
  }
  let now = now_ms_from_meta(meta)
  let u = match conn.prepare(
    "UPDATE cells SET hold_expires_ms=?, updated_ms=?, version=version+1 WHERE cell=? AND version=? AND state != 'reclaimed'"
  ) {
    Ok(s) => s
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
  }
  u.bind_i64(1, now + hold_ms)
  u.bind_i64(2, now)
  u.bind_text(3, cell_id)
  u.bind_i64(4, expected_version)
  match u.exec_done() {
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    Ok(_) => ()
  }
  if conn.changes() != 1 {
    ignore(conn.exec("ROLLBACK")); conn.close()
    return Err(CasVersionMismatch("cannot set hold on " + cell_id))
  }
  let updated = match fetch_cell_in_conn(conn, cell_id) {
    Ok(Some(r)) => r
    Ok(None) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(CellErr("cell vanished")) }
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
  }
  match conn.exec("COMMIT") {
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    Ok(_) => { conn.close(); Ok(updated) }
  }
}

///|
fn CellRegistryDB::update_disk_bytes(self : CellRegistryDB, cell_id : String, disk_bytes : Int64) -> Result[Unit, HostError] {
  let conn = match self.connect() {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  match conn.exec("BEGIN IMMEDIATE") {
    Err(e) => { conn.close(); return Err(e) }
    Ok(_) => ()
  }
  let u = match conn.prepare("UPDATE cells SET disk_bytes = ? WHERE cell = ? AND state != 'reclaimed'") {
    Ok(s) => s
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
  }
  u.bind_i64(1, disk_bytes)
  u.bind_text(2, cell_id)
  match u.exec_done() {
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    Ok(_) => ()
  }
  match conn.exec("COMMIT") {
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    Ok(_) => { conn.close(); Ok(()) }
  }
}

///|
fn CellRegistryDB::expire_leases(self : CellRegistryDB, role? : String = "collector") -> Result[Array[String], HostError] {
  if role != "collector" {
    return Err(UnauthorizedRole("role=" + role + " cannot expire leases"))
  }
  let conn = match self.connect() {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  match conn.exec("BEGIN IMMEDIATE") {
    Err(e) => { conn.close(); return Err(e) }
    Ok(_) => ()
  }
  let meta = match get_meta_in_conn(conn) {
    Ok(m) => m
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
  }
  match ensure_healthy(meta) {
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    Ok(_) => ()
  }
  let now = now_ms_from_meta(meta)
  let sel = match conn.prepare(
    "SELECT cell, version FROM cells WHERE state IN ('created', 'running') AND lease_expires_ms <= ?"
  ) {
    Ok(s) => s
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
  }
  sel.bind_i64(1, now)
  let cands : Array[(String, Int64)] = []
  while sel.step() == SQLITE_ROW {
    cands.push((sel.col_text(0), sel.col_i64(1)))
  }
  sel.finalize()

  let expired : Array[String] = []
  for pair in cands {
    let u = match conn.prepare(
      "UPDATE cells SET state='abandoned', updated_ms=?, version=version+1 WHERE cell=? AND version=?"
    ) {
      Ok(s) => s
      Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    }
    u.bind_i64(1, now)
    u.bind_text(2, pair.0)
    u.bind_i64(3, pair.1)
    match u.exec_done() {
      Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
      Ok(_) => ()
    }
    if conn.changes() == 1 {
      expired.push(pair.0)
      ignore(insert_audit_in_conn(conn, now, pair.0, role, "expire_lease", "lease_expired_on_registry_clock"))
    }
  }
  match conn.exec("COMMIT") {
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    Ok(_) => { conn.close(); Ok(expired) }
  }
}

///|
fn CellRegistryDB::get_queue_entry(self : CellRegistryDB, cell_id : String) -> Result[QueueEntryRow?, HostError] {
  let conn = match self.connect() {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let st = match conn.prepare(
    "SELECT cell, candidate_ref, commit_oid, base_oid, status, enqueued_ms, updated_ms FROM queue_entries WHERE cell = ?"
  ) {
    Ok(s) => s
    Err(e) => { conn.close(); return Err(e) }
  }
  st.bind_text(1, cell_id)
  let out : QueueEntryRow? = if st.step() == SQLITE_ROW {
    Some({
      cell: st.col_text(0),
      candidate_ref: st.col_text(1),
      commit_oid: st.col_text(2),
      base_oid: st.col_text(3),
      status: st.col_text(4),
      enqueued_ms: st.col_i64(5),
      updated_ms: st.col_i64(6),
    })
  } else {
    None
  }
  st.finalize()
  conn.close()
  Ok(out)
}

///|
fn CellRegistryDB::list_queue_entries(self : CellRegistryDB, status? : String? = Some("pending")) -> Result[Array[QueueEntryRow], HostError] {
  let conn = match self.connect() {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let st = match status {
    Some(sv) => {
      let s = match conn.prepare(
        "SELECT cell, candidate_ref, commit_oid, base_oid, status, enqueued_ms, updated_ms FROM queue_entries WHERE status = ? ORDER BY enqueued_ms ASC, cell ASC"
      ) {
        Ok(x) => x
        Err(e) => { conn.close(); return Err(e) }
      }
      s.bind_text(1, sv)
      s
    }
    None =>
      match conn.prepare(
        "SELECT cell, candidate_ref, commit_oid, base_oid, status, enqueued_ms, updated_ms FROM queue_entries ORDER BY enqueued_ms ASC, cell ASC"
      ) {
        Ok(x) => x
        Err(e) => { conn.close(); return Err(e) }
      }
  }
  let out : Array[QueueEntryRow] = []
  while st.step() == SQLITE_ROW {
    out.push({
      cell: st.col_text(0),
      candidate_ref: st.col_text(1),
      commit_oid: st.col_text(2),
      base_oid: st.col_text(3),
      status: st.col_text(4),
      enqueued_ms: st.col_i64(5),
      updated_ms: st.col_i64(6),
    })
  }
  st.finalize()
  conn.close()
  Ok(out)
}

///|
fn CellRegistryDB::set_queue_status(self : CellRegistryDB, cell_id : String, status : String, expected_oid : String) -> Result[Unit, HostError] {
  let conn = match self.connect() {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  match conn.exec("BEGIN IMMEDIATE") {
    Err(e) => { conn.close(); return Err(e) }
    Ok(_) => ()
  }
  let meta = match get_meta_in_conn(conn) {
    Ok(m) => m
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
  }
  let now = now_ms_from_meta(meta)
  let u = match conn.prepare("UPDATE queue_entries SET status = ?1, updated_ms = ?2 WHERE cell = ?3 AND commit_oid = ?4 AND (status != 'landed' OR ?1 = 'landed')") {
    Ok(s) => s
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
  }
  u.bind_text(1, status)
  u.bind_i64(2, now)
  u.bind_text(3, cell_id)
  u.bind_text(4, expected_oid)
  match u.exec_done() {
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    Ok(_) => ()
  }
  if conn.changes() != 1 {
    ignore(conn.exec("ROLLBACK"))
    conn.close()
    return Err(MemberCommitMismatch("queue entry no longer matches " + cell_id + " at " + expected_oid))
  }
  // Dogfood #7 (#190): After landing, ensure cell is immediately eligible for reclaim even if still created/running!
  if status == "landed" {
    let u2 = conn.prepare(
      "UPDATE cells SET state='submitted', lease_expires_ms=0, updated_ms=? WHERE cell=? AND state IN ('created', 'running')"
    )
    match u2 {
      Ok(s) => { s.bind_i64(1, now); s.bind_text(2, cell_id); ignore(s.exec_done()) }
      Err(_) => ()
    }
  }
  match conn.exec("COMMIT") {
    Err(e) => { ignore(conn.exec("ROLLBACK")); conn.close(); return Err(e) }
    Ok(_) => { conn.close(); Ok(()) }
  }
}

///|
/// Raw SQLite helper for test-only negative-control mutations (Gate 11 & Conformance Part C).
fn CellRegistryDB::exec_raw_param_text2(self : CellRegistryDB, sql : String, a : String, b : String) -> Result[Unit, HostError] {
  let conn = match self.connect() {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let st = match conn.prepare(sql) {
    Ok(s) => s
    Err(e) => { conn.close(); return Err(e) }
  }
  st.bind_text(1, a)
  st.bind_text(2, b)
  let res = st.exec_done()
  conn.close()
  res
}

///|
/// Raw SQLite helper for single text parameter (Conformance Part C negative control).
fn CellRegistryDB::exec_raw_param_text1(self : CellRegistryDB, sql : String, a : String) -> Result[Unit, HostError] {
  let conn = match self.connect() {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let st = match conn.prepare(sql) {
    Ok(s) => s
    Err(e) => { conn.close(); return Err(e) }
  }
  st.bind_text(1, a)
  let res = st.exec_done()
  conn.close()
  res
}

///|
/// Read-only snapshot of ALL tables for `HostStateProjector` (works even when `healthy == "0"`).
fn CellRegistryDB::read_ro_snapshot(self : CellRegistryDB) -> Result[DbSnapshot, HostError] {
  let conn = match SqlConn::open(self.db_path, read_only=true) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let meta = match get_meta_in_conn(conn) {
    Ok(m) => m
    Err(e) => { conn.close(); return Err(e) }
  }
  let cells : Map[String, DbCellRow] = Map([])
  match conn.prepare("SELECT " + CELL_SELECT_COLS + " FROM cells") {
    Ok(st) => {
      while st.step() == SQLITE_ROW {
        let r = read_cell_row(st)
        cells.set(r.cell, r)
      }
      st.finalize()
    }
    Err(e) => { conn.close(); return Err(e) }
  }
  let queue : Map[String, QueueEntryRow] = Map([])
  match conn.prepare("SELECT cell, candidate_ref, commit_oid, base_oid, status, enqueued_ms, updated_ms FROM queue_entries") {
    Ok(st) => {
      while st.step() == SQLITE_ROW {
        let r : QueueEntryRow = {
          cell: st.col_text(0),
          candidate_ref: st.col_text(1),
          commit_oid: st.col_text(2),
          base_oid: st.col_text(3),
          status: st.col_text(4),
          enqueued_ms: st.col_i64(5),
          updated_ms: st.col_i64(6),
        }
        queue.set(r.cell, r)
      }
      st.finalize()
    }
    Err(e) => { conn.close(); return Err(e) }
  }
  let slots : Array[ValidationSlotRow] = []
  match conn.prepare("SELECT slot_id, path, holder, lease_token, lease_expires_ms, checked_out_commit, checked_out_tree, generation FROM validation_slots ORDER BY slot_id ASC") {
    Ok(st) => {
      while st.step() == SQLITE_ROW {
        slots.push({
          slot_id: st.col_text(0),
          path: st.col_text(1),
          holder: st.col_opt_text(2),
          lease_token: st.col_opt_text(3),
          lease_expires_ms: st.col_i64(4),
          checked_out_commit: st.col_opt_text(5),
          checked_out_tree: st.col_opt_text(6),
          generation: st.col_i64(7),
        })
      }
      st.finalize()
    }
    Err(e) => { conn.close(); return Err(e) }
  }
  let journals : Array[JournalOpRow] = []
  match conn.prepare("SELECT op_id, op_type, cell, phase, expected_head, target_commit, validated_tree, members_json, receipt_json, updated_ms FROM journal_ops ORDER BY updated_ms ASC") {
    Ok(st) => {
      while st.step() == SQLITE_ROW {
        journals.push({
          op_id: st.col_text(0),
          op_type: st.col_text(1),
          cell: st.col_text(2),
          phase: st.col_text(3),
          expected_head: st.col_opt_text(4),
          target_commit: st.col_opt_text(5),
          validated_tree: st.col_opt_text(6),
          members_json: st.col_opt_text(7),
          receipt_json: st.col_opt_text(8),
          updated_ms: st.col_i64(9),
        })
      }
      st.finalize()
    }
    Err(e) => { conn.close(); return Err(e) }
  }
  let audits : Array[AuditRow] = []
  match conn.prepare("SELECT id, ts_ms, cell, role, action, reason, dry_run FROM audit_log ORDER BY id ASC") {
    Ok(st) => {
      while st.step() == SQLITE_ROW {
        audits.push({
          id: st.col_i64(0),
          ts_ms: st.col_i64(1),
          cell: st.col_text(2),
          role: st.col_text(3),
          action: st.col_text(4),
          reason: st.col_text(5),
          dry_run: st.col_i64(6),
        })
      }
      st.finalize()
    }
    Err(e) => { conn.close(); return Err(e) }
  }
  let counters : Map[String, Int64] = Map([])
  match conn.prepare("SELECT key, value FROM metrics_counters") {
    Ok(st) => {
      while st.step() == SQLITE_ROW {
        counters.set(st.col_text(0), st.col_i64(1))
      }
      st.finalize()
    }
    Err(e) => { conn.close(); return Err(e) }
  }
  conn.close()
  Ok({ meta, cells, queue, slots, journals, audits, counters })
}
