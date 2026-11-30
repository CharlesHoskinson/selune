///|
/// Native SQLite3 WAL + `PRAGMA synchronous = FULL` durable state-store adapter
/// implementing `SCR-018` and `SCR-032` with atomic transactions, `SQLITE_BUSY`
/// distinction, concurrent WAL snapshot readers, and root verification on open.

///|
#borrow(path_buf)
extern "c" fn ffi_cstore_mkdir_p(path_buf : Bytes, path_len : Int) -> Int = "cstore_sql_mkdir_p"

///|
#borrow(path_buf)
extern "c" fn ffi_cstore_unlink(path_buf : Bytes, path_len : Int) -> Int = "cstore_sql_unlink"

///|
#borrow(path_buf)
extern "c" fn ffi_cstore_sql_open(path_buf : Bytes, path_len : Int) -> Int = "cstore_sql_open"

///|
extern "c" fn ffi_cstore_sql_close(db_id : Int) -> Int = "cstore_sql_close"

///|
#borrow(sql_buf)
extern "c" fn ffi_cstore_sql_exec(
  db_id : Int,
  sql_buf : Bytes,
  sql_len : Int,
) -> Int = "cstore_sql_exec"

///|
#borrow(sql_buf)
extern "c" fn ffi_cstore_sql_prepare(
  db_id : Int,
  sql_buf : Bytes,
  sql_len : Int,
) -> Int = "cstore_sql_prepare"

///|
#borrow(val_buf)
extern "c" fn ffi_cstore_sql_bind_text(
  stmt_id : Int,
  idx : Int,
  val_buf : Bytes,
  val_len : Int,
) -> Int = "cstore_sql_bind_text"

///|
extern "c" fn ffi_cstore_sql_bind_int64(
  stmt_id : Int,
  idx : Int,
  val : Int64,
) -> Int = "cstore_sql_bind_int64"

///|
extern "c" fn ffi_cstore_sql_step(stmt_id : Int) -> Int = "cstore_sql_step"

///|
extern "c" fn ffi_cstore_sql_col_bytes(stmt_id : Int, col : Int) -> Int = "cstore_sql_col_bytes"

///|
#borrow(out_buf)
extern "c" fn ffi_cstore_sql_col_text(
  stmt_id : Int,
  col : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "cstore_sql_col_text"

///|
extern "c" fn ffi_cstore_sql_col_int64(stmt_id : Int, col : Int) -> Int64 = "cstore_sql_col_int64"

///|
extern "c" fn ffi_cstore_sql_finalize(stmt_id : Int) -> Int = "cstore_sql_finalize"

///|
#borrow(out_buf)
extern "c" fn ffi_cstore_sql_errmsg(
  db_id : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "cstore_sql_errmsg"

///|
#borrow(path_buf, sql_buf)
extern "c" fn ffi_cstore_sql_fork_crash(
  path_buf : Bytes,
  path_len : Int,
  sql_buf : Bytes,
  sql_len : Int,
  commit_before_crash : Int,
) -> Int = "cstore_sql_fork_crash"

///|
/// Inject real OS child process loss (`fork()` + `_exit(99)`) against a closed SQLite DB path
/// either before `COMMIT` (`commit_before_crash = false`) or immediately after `COMMIT`
/// (`commit_before_crash = true`) to test real process-crash recovery (`SCR-032`).
pub fn sqlite_inject_process_loss(
  db_path : String,
  tx_sql : String,
  commit_before_crash : Bool,
) -> Int {
  let pbs = utf8_encode(db_path)
  let sbs = utf8_encode(tx_sql)
  let flag = if commit_before_crash { 1 } else { 0 }
  ffi_cstore_sql_fork_crash(pbs, pbs.length(), sbs, sbs.length(), flag)
}

///|
/// Report whether the real native SQLite WAL + FULL adapter is compiled in this target.
pub fn native_sqlite_wal_available() -> Bool {
  true
}

///|
fn is_sqlite_busy_code(rc : Int) -> Bool {
  let primary = rc & 0xFF
  primary == 5 || primary == 6
}

///|
fn ascii_bytes_to_string(buf : FixedArray[Byte], n : Int) -> String {
  let sb = StringBuilder(capacity=n)
  for i = 0; i < n; i = i + 1 {
    sb.write_char(buf[i].to_int().unsafe_to_char())
  }
  sb.to_string()
}

///|
fn sql_errmsg(db_id : Int) -> String {
  let buf = FixedArray::make(1024, b'\x00')
  let n = ffi_cstore_sql_errmsg(db_id, buf, 1024)
  ascii_bytes_to_string(buf, n)
}

///|
fn sql_col_string(stmt_id : Int, col : Int) -> String {
  let n = ffi_cstore_sql_col_bytes(stmt_id, col)
  if n <= 0 {
    return ""
  }
  let buf = FixedArray::make(n, b'\x00')
  let got = ffi_cstore_sql_col_text(stmt_id, col, buf, n)
  ascii_bytes_to_string(buf, got)
}

///|
fn sql_exec_str(db_id : Int, sql : String) -> Int {
  let bs = utf8_encode(sql)
  ffi_cstore_sql_exec(db_id, bs, bs.length())
}

///|
fn sql_prepare_str(db_id : Int, sql : String) -> Int {
  let bs = utf8_encode(sql)
  ffi_cstore_sql_prepare(db_id, bs, bs.length())
}

///|
fn sql_bind_str(stmt_id : Int, idx : Int, s : String) -> Int {
  let bs = utf8_encode(s)
  ffi_cstore_sql_bind_text(stmt_id, idx, bs, bs.length())
}

///|
fn query_single_text(db_id : Int, sql : String) -> String? {
  let stmt = sql_prepare_str(db_id, sql)
  if stmt < 0 {
    return None
  }
  let rc = ffi_cstore_sql_step(stmt)
  let res = if rc == 100 { Some(sql_col_string(stmt, 0)) } else { None }
  let _ = ffi_cstore_sql_finalize(stmt)
  res
}

///|
fn query_single_int64(db_id : Int, sql : String) -> Int64? {
  let stmt = sql_prepare_str(db_id, sql)
  if stmt < 0 {
    return None
  }
  let rc = ffi_cstore_sql_step(stmt)
  let res = if rc == 100 { Some(ffi_cstore_sql_col_int64(stmt, 0)) } else { None }
  let _ = ffi_cstore_sql_finalize(stmt)
  res
}

///|
/// Measured SQLite durability pragmas verified directly from the live connection.
#derive(Eq, Debug)
pub(all) struct SqliteDurabilityContract {
  journal_mode : String
  synchronous_level : Int64
  foreign_keys : Int64
}

///|
/// Native SQLite3 WAL + `PRAGMA synchronous = FULL` authenticated state store (`SCR-018`, `SCR-032`).
pub struct SqliteWalStore {
  db_path : String
  priv mut db_id : Int
  priv mut closed : Bool
  durability : SqliteDurabilityContract
}

///|
/// Ensure parent directory exists for a test/production database path.
pub fn sqlite_ensure_dir(dir_path : String) -> Bool {
  let bs = utf8_encode(dir_path)
  ffi_cstore_mkdir_p(bs, bs.length()) == 0
}

///|
/// Remove a SQLite database file along with its `-wal` and `-shm` sidecar files.
pub fn sqlite_remove_db_files(db_path : String) -> Unit {
  let paths = [db_path, db_path + "-wal", db_path + "-shm"]
  for p in paths {
    let bs = utf8_encode(p)
    let _ = ffi_cstore_unlink(bs, bs.length())
  }
}

///|
/// Open or initialize a native SQLite WAL + FULL authenticated state store and
/// verify that the committed head SMT matches its declared `state_root` (`SCR-018`).
pub fn SqliteWalStore::open_verified(
  db_path : String,
  busy_timeout_ms? : Int = 0,
) -> Result[SqliteWalStore, PublishFailure] {
  let pbs = utf8_encode(db_path)
  let db_id = ffi_cstore_sql_open(pbs, pbs.length())
  if db_id < 0 {
    return Err(
      SyncFailed("failed to open sqlite3 database at " + db_path),
    )
  }
  let pragma_sql =
    "PRAGMA journal_mode = WAL;" +
    "PRAGMA synchronous = FULL;" +
    "PRAGMA foreign_keys = ON;" +
    "PRAGMA busy_timeout = " +
    busy_timeout_ms.to_string() +
    ";"
  let prc = sql_exec_str(db_id, pragma_sql)
  if prc != 0 {
    let msg = sql_errmsg(db_id)
    let _ = ffi_cstore_sql_close(db_id)
    if is_sqlite_busy_code(prc) {
      return Err(BusyActiveTransaction("SQLITE_BUSY setting PRAGMAs: " + msg))
    }
    return Err(SyncFailed("failed setting WAL/FULL pragmas: " + msg))
  }
  let journal_mode = match query_single_text(db_id, "PRAGMA journal_mode;") {
    Some(m) => m
    None => {
      let _ = ffi_cstore_sql_close(db_id)
      return Err(SyncFailed("could not read PRAGMA journal_mode"))
    }
  }
  let synchronous_level = match
    query_single_int64(db_id, "PRAGMA synchronous;") {
    Some(s) => s
    None => {
      let _ = ffi_cstore_sql_close(db_id)
      return Err(SyncFailed("could not read PRAGMA synchronous"))
    }
  }
  let foreign_keys = match query_single_int64(db_id, "PRAGMA foreign_keys;") {
    Some(f) => f
    None => 0L
  }
  if journal_mode != "wal" || synchronous_level < 2L {
    let _ = ffi_cstore_sql_close(db_id)
    return Err(
      SyncFailed(
        "durability contract violated: expected WAL + FULL(2), got " +
        journal_mode +
        " / " +
        synchronous_level.to_string(),
      ),
    )
  }
  let ddl =
    "CREATE TABLE IF NOT EXISTS blocks (" +
    "  height INTEGER PRIMARY KEY," +
    "  block_id TEXT UNIQUE NOT NULL," +
    "  parent_root TEXT NOT NULL," +
    "  state_root TEXT NOT NULL," +
    "  receipt_commitment TEXT NOT NULL," +
    "  cursor INTEGER NOT NULL," +
    "  mutations_digest TEXT NOT NULL," +
    "  tx_seq INTEGER NOT NULL" +
    ");" +
    "CREATE TABLE IF NOT EXISTS kv_state (" +
    "  key_hex TEXT PRIMARY KEY," +
    "  val_hex TEXT NOT NULL" +
    ");" +
    "CREATE TABLE IF NOT EXISTS kv_versions (" +
    "  height INTEGER NOT NULL," +
    "  key_hex TEXT NOT NULL," +
    "  val_hex TEXT NOT NULL," +
    "  PRIMARY KEY (height, key_hex)" +
    ");"
  let drc = sql_exec_str(db_id, ddl)
  if drc != 0 {
    let msg = sql_errmsg(db_id)
    let _ = ffi_cstore_sql_close(db_id)
    if is_sqlite_busy_code(drc) {
      return Err(BusyActiveTransaction("SQLITE_BUSY creating schema: " + msg))
    }
    return Err(SyncFailed("failed creating schema: " + msg))
  }
  // Ensure genesis height 0 exists inside an atomic transaction
  let count_opt = query_single_int64(db_id, "SELECT COUNT(*) FROM blocks;")
  let count = match count_opt {
    Some(c) => c
    None => 0L
  }
  if count == 0L {
    let brc = sql_exec_str(db_id, "BEGIN IMMEDIATE;")
    if brc != 0 {
      let msg = sql_errmsg(db_id)
      let _ = ffi_cstore_sql_close(db_id)
      if is_sqlite_busy_code(brc) {
        return Err(BusyActiveTransaction("SQLITE_BUSY on genesis: " + msg))
      }
      return Err(SyncFailed("failed starting genesis tx: " + msg))
    }
    let genesis_id = sha256_utf8("selune.v030.genesis").to_hex()
    let empty_root = smt_empty_root().to_hex()
    let zero_hex = @ct.Digest32::zero().to_hex()
    let empty_muts = mutations_commitment([]).to_hex()
    let ins = sql_prepare_str(
      db_id,
      "INSERT OR IGNORE INTO blocks(height, block_id, parent_root, state_root, receipt_commitment, cursor, mutations_digest, tx_seq) VALUES(0, ?, ?, ?, ?, 0, ?, 0);",
    )
    if ins < 0 {
      let _ = sql_exec_str(db_id, "ROLLBACK;")
      let _ = ffi_cstore_sql_close(db_id)
      return Err(SyncFailed("failed preparing genesis insert"))
    }
    let _ = sql_bind_str(ins, 1, genesis_id)
    let _ = sql_bind_str(ins, 2, zero_hex)
    let _ = sql_bind_str(ins, 3, empty_root)
    let _ = sql_bind_str(ins, 4, zero_hex)
    let _ = sql_bind_str(ins, 5, empty_muts)
    let src = ffi_cstore_sql_step(ins)
    let _ = ffi_cstore_sql_finalize(ins)
    if src != 101 {
      let _ = sql_exec_str(db_id, "ROLLBACK;")
      let _ = ffi_cstore_sql_close(db_id)
      return Err(SyncFailed("failed inserting genesis block"))
    }
    let crc = sql_exec_str(db_id, "COMMIT;")
    if crc != 0 {
      let _ = sql_exec_str(db_id, "ROLLBACK;")
      let _ = ffi_cstore_sql_close(db_id)
      return Err(SyncFailed("failed committing genesis block"))
    }
  }
  let store : SqliteWalStore = {
    db_path,
    db_id,
    closed: false,
    durability: { journal_mode, synchronous_level, foreign_keys },
  }
  // SCR-018: Verify committed state matches declared root immediately on open!
  match store.verify_head_state() {
    Ok(_) => Ok(store)
    Err(e) => {
      store.close()
      Err(Rejected(e, "committed SQLite state does not match declared SMT root"))
    }
  }
}

///|
/// Close the underlying SQLite connection cleanly.
pub fn SqliteWalStore::close(self : SqliteWalStore) -> Unit {
  if !self.closed && self.db_id >= 0 {
    let _ = ffi_cstore_sql_close(self.db_id)
    self.db_id = -1
    self.closed = true
  }
}

///|
fn parse_block_row(stmt : Int) -> PublishedBlockRecord? {
  let height = ffi_cstore_sql_col_int64(stmt, 0)
  let block_id = match hex_to_digest32(sql_col_string(stmt, 1)) {
    Some(d) => d
    None => return None
  }
  let parent_root = match hex_to_digest32(sql_col_string(stmt, 2)) {
    Some(d) => d
    None => return None
  }
  let state_root = match hex_to_digest32(sql_col_string(stmt, 3)) {
    Some(d) => d
    None => return None
  }
  let receipt_commitment = match hex_to_digest32(sql_col_string(stmt, 4)) {
    Some(d) => d
    None => return None
  }
  let cursor = ffi_cstore_sql_col_int64(stmt, 5)
  let mutations_digest = match hex_to_digest32(sql_col_string(stmt, 6)) {
    Some(d) => d
    None => return None
  }
  let tx_sequence = ffi_cstore_sql_col_int64(stmt, 7)
  Some({
    height,
    block_id,
    parent_root,
    state_root,
    receipt_commitment,
    cursor,
    mutations_digest,
    tx_sequence,
  })
}

///|
/// Load the latest committed block record from SQLite.
pub fn SqliteWalStore::load_head(
  self : SqliteWalStore,
) -> Result[PublishedBlockRecord, @ct.ProtocolErrorCode] {
  if self.closed {
    return Err(InvalidProof)
  }
  let stmt = sql_prepare_str(
    self.db_id,
    "SELECT height, block_id, parent_root, state_root, receipt_commitment, cursor, mutations_digest, tx_seq FROM blocks ORDER BY height DESC LIMIT 1;",
  )
  if stmt < 0 {
    return Err(InvalidProof)
  }
  let rc = ffi_cstore_sql_step(stmt)
  let res = if rc == 100 {
    match parse_block_row(stmt) {
      Some(r) => Ok(r)
      None => Err(@ct.ProtocolErrorCode::InvalidEncoding)
    }
  } else {
    Err(@ct.ProtocolErrorCode::InvalidProof)
  }
  let _ = ffi_cstore_sql_finalize(stmt)
  res
}

///|
fn SqliteWalStore::load_block_by_id(
  self : SqliteWalStore,
  block_id : @ct.Digest32,
) -> PublishedBlockRecord? {
  let stmt = sql_prepare_str(
    self.db_id,
    "SELECT height, block_id, parent_root, state_root, receipt_commitment, cursor, mutations_digest, tx_seq FROM blocks WHERE block_id = ?;",
  )
  if stmt < 0 {
    return None
  }
  let _ = sql_bind_str(stmt, 1, block_id.to_hex())
  let rc = ffi_cstore_sql_step(stmt)
  let res = if rc == 100 { parse_block_row(stmt) } else { None }
  let _ = ffi_cstore_sql_finalize(stmt)
  res
}

///|
fn SqliteWalStore::load_current_smt(
  self : SqliteWalStore,
) -> Result[SparseMerkleTree, @ct.ProtocolErrorCode] {
  let stmt = sql_prepare_str(
    self.db_id,
    "SELECT key_hex, val_hex FROM kv_state ORDER BY key_hex ASC;",
  )
  if stmt < 0 {
    return Err(InvalidProof)
  }
  let tree = SparseMerkleTree::empty()
  for ;; {
    let rc = ffi_cstore_sql_step(stmt)
    if rc == 100 {
      let kh = sql_col_string(stmt, 0)
      let vh = sql_col_string(stmt, 1)
      let k = match hex_to_bytes(kh) {
        Some(b) => b
        None => {
          let _ = ffi_cstore_sql_finalize(stmt)
          return Err(InvalidEncoding)
        }
      }
      let v = match hex_to_bytes(vh) {
        Some(b) => b
        None => {
          let _ = ffi_cstore_sql_finalize(stmt)
          return Err(InvalidEncoding)
        }
      }
      let _ = tree.put(k, v)
    } else if rc == 101 {
      break
    } else {
      let _ = ffi_cstore_sql_finalize(stmt)
      return Err(InvalidProof)
    }
  }
  let _ = ffi_cstore_sql_finalize(stmt)
  Ok(tree)
}

///|
/// Rebuild the SMT from durable `kv_state` and verify it matches the declared head `state_root` (`SCR-018`).
pub fn SqliteWalStore::verify_head_state(
  self : SqliteWalStore,
) -> Result[(PublishedBlockRecord, SparseMerkleTree), @ct.ProtocolErrorCode] {
  let head = match self.load_head() {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  let tree = match self.load_current_smt() {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  match tree.verify_integrity(head.state_root) {
    Ok(_) => Ok((head, tree))
    Err(e) => Err(e)
  }
}

///|
/// Open any committed historical version `height` from durable SQLite tables,
/// reconstruct its SMT, and verify it strictly against that version's declared `state_root` (`SCR-018`).
pub fn SqliteWalStore::load_version_verified(
  self : SqliteWalStore,
  height : Int64,
) -> Result[(PublishedBlockRecord, SparseMerkleTree), @ct.ProtocolErrorCode] {
  if self.closed {
    return Err(InvalidProof)
  }
  let bstmt = sql_prepare_str(
    self.db_id,
    "SELECT height, block_id, parent_root, state_root, receipt_commitment, cursor, mutations_digest, tx_seq FROM blocks WHERE height = ?;",
  )
  if bstmt < 0 {
    return Err(InvalidProof)
  }
  let _ = ffi_cstore_sql_bind_int64(bstmt, 1, height)
  let brc = ffi_cstore_sql_step(bstmt)
  let rec = if brc == 100 {
    match parse_block_row(bstmt) {
      Some(r) => r
      None => {
        let _ = ffi_cstore_sql_finalize(bstmt)
        return Err(InvalidEncoding)
      }
    }
  } else {
    let _ = ffi_cstore_sql_finalize(bstmt)
    return Err(InvalidProof)
  }
  let _ = ffi_cstore_sql_finalize(bstmt)

  let stmt = sql_prepare_str(
    self.db_id,
    "SELECT key_hex, val_hex FROM kv_versions WHERE height = ? ORDER BY key_hex ASC;",
  )
  if stmt < 0 {
    return Err(InvalidProof)
  }
  let _ = ffi_cstore_sql_bind_int64(stmt, 1, height)
  let tree = SparseMerkleTree::empty()
  for ;; {
    let rc = ffi_cstore_sql_step(stmt)
    if rc == 100 {
      let kh = sql_col_string(stmt, 0)
      let vh = sql_col_string(stmt, 1)
      let k = match hex_to_bytes(kh) {
        Some(b) => b
        None => {
          let _ = ffi_cstore_sql_finalize(stmt)
          return Err(InvalidEncoding)
        }
      }
      let v = match hex_to_bytes(vh) {
        Some(b) => b
        None => {
          let _ = ffi_cstore_sql_finalize(stmt)
          return Err(InvalidEncoding)
        }
      }
      let _ = tree.put(k, v)
    } else if rc == 101 {
      break
    } else {
      let _ = ffi_cstore_sql_finalize(stmt)
      return Err(InvalidProof)
    }
  }
  let _ = ffi_cstore_sql_finalize(stmt)
  match tree.verify_integrity(rec.state_root) {
    Ok(_) => Ok((rec, tree))
    Err(e) => Err(e)
  }
}

///|
/// Verified read from durable SQLite state checking the generated SMT proof against
/// the declared head root (`SCR-018`).
pub fn SqliteWalStore::read_verified(
  self : SqliteWalStore,
  key : Bytes,
) -> Result[(Bytes?, SmtProof), @ct.ProtocolErrorCode] {
  match self.verify_head_state() {
    Ok((head, tree)) => tree.get_verified(key, head.state_root)
    Err(e) => Err(e)
  }
}

///|
/// Execute one atomic, idempotent `BEGIN IMMEDIATE ... COMMIT` SQLite WAL + FULL transaction
/// binding state, SMT root, receipt commitment, block_id, and cursor (`SCR-032`).
///
/// Optional `crash_point` exercises real SQLite rollback before commit (`AfterJournalWriteBeforeSync`,
/// `AfterSyncBeforePublish`, `SyncError`) or lost acknowledgment right after SQLite `COMMIT`
/// (`AfterPublishBeforeAck`).
pub fn SqliteWalStore::publish_block(
  self : SqliteWalStore,
  req : BlockPublicationRequest,
  crash_point? : CrashPoint = None,
) -> Result[PublishOutcome, PublishFailure] {
  if self.closed {
    return Err(SyncFailed("sqlite store is closed"))
  }
  if crash_point == BeforeJournalWrite {
    return Err(
      CrashedBeforePublish(
        BeforeJournalWrite,
        "process crash before SQLite BEGIN IMMEDIATE",
      ),
    )
  }
  let brc = sql_exec_str(self.db_id, "BEGIN IMMEDIATE;")
  if brc != 0 {
    let msg = sql_errmsg(self.db_id)
    if is_sqlite_busy_code(brc) {
      return Err(
        BusyActiveTransaction(
          "SQLITE_BUSY acquiring BEGIN IMMEDIATE lock: " + msg,
        ),
      )
    }
    return Err(SyncFailed("BEGIN IMMEDIATE failed: " + msg))
  }
  let muts_digest = mutations_commitment(req.mutations)
  // Step 1: Idempotent resolution by durable block_id inside the transaction!
  match self.load_block_by_id(req.block_id) {
    Some(existing) => {
      let _ = sql_exec_str(self.db_id, "ROLLBACK;")
      return check_idempotent_match(existing, req, muts_digest)
    }
    None => ()
  }
  // Step 2: Load & verify current committed head + SMT
  let (head, cur_tree) = match self.verify_head_state() {
    Ok(pair) => pair
    Err(e) => {
      let _ = sql_exec_str(self.db_id, "ROLLBACK;")
      return Err(
        Rejected(e, "corrupted durable state detected before publish"),
      )
    }
  }
  if req.parent_root != head.state_root || req.parent_height != head.height {
    let _ = sql_exec_str(self.db_id, "ROLLBACK;")
    return Err(
      Rejected(
        StaleParent,
        "stale parent_root or parent_height against SQLite WAL head",
      ),
    )
  }
  if req.cursor <= head.cursor {
    let _ = sql_exec_str(self.db_id, "ROLLBACK;")
    return Err(
      Rejected(
        BoundaryMismatch,
        "block cursor must strictly advance beyond current durable cursor",
      ),
    )
  }
  let post_tree = apply_mutations_to_tree(cur_tree, req.mutations)
  let new_root = post_tree.root()
  match req.expected_state_root {
    Some(exp) =>
      if exp != new_root {
        let _ = sql_exec_str(self.db_id, "ROLLBACK;")
        return Err(
          Rejected(
            InvalidProof,
            "computed SMT root disagrees with expected_state_root",
          ),
        )
      }
    None => ()
  }
  // Apply state mutations inside the same SQLite transaction
  for m in req.mutations {
    match m {
      Put(k, v) => {
        let stmt = sql_prepare_str(
          self.db_id,
          "INSERT OR REPLACE INTO kv_state(key_hex, val_hex) VALUES(?, ?);",
        )
        if stmt < 0 {
          let _ = sql_exec_str(self.db_id, "ROLLBACK;")
          return Err(SyncFailed("failed preparing kv_state upsert"))
        }
        let _ = sql_bind_str(stmt, 1, bytes_to_hex(k))
        let _ = sql_bind_str(stmt, 2, bytes_to_hex(v))
        let rc = ffi_cstore_sql_step(stmt)
        let _ = ffi_cstore_sql_finalize(stmt)
        if rc != 101 {
          let _ = sql_exec_str(self.db_id, "ROLLBACK;")
          return Err(SyncFailed("failed executing kv_state upsert"))
        }
      }
      Delete(k) => {
        let stmt = sql_prepare_str(
          self.db_id,
          "DELETE FROM kv_state WHERE key_hex = ?;",
        )
        if stmt < 0 {
          let _ = sql_exec_str(self.db_id, "ROLLBACK;")
          return Err(SyncFailed("failed preparing kv_state delete"))
        }
        let _ = sql_bind_str(stmt, 1, bytes_to_hex(k))
        let rc = ffi_cstore_sql_step(stmt)
        let _ = ffi_cstore_sql_finalize(stmt)
        if rc != 101 {
          let _ = sql_exec_str(self.db_id, "ROLLBACK;")
          return Err(SyncFailed("failed executing kv_state delete"))
        }
      }
    }
  }
  let new_height = head.height + 1L
  let new_tx_seq = head.tx_sequence + 1L
  // Persist versioned snapshot entries in same transaction for historical verification
  for entry in post_tree.entries_sorted() {
    let stmt = sql_prepare_str(
      self.db_id,
      "INSERT INTO kv_versions(height, key_hex, val_hex) VALUES(?, ?, ?);",
    )
    if stmt < 0 {
      let _ = sql_exec_str(self.db_id, "ROLLBACK;")
      return Err(SyncFailed("failed preparing kv_versions insert"))
    }
    let _ = ffi_cstore_sql_bind_int64(stmt, 1, new_height)
    let _ = sql_bind_str(stmt, 2, bytes_to_hex(entry.0))
    let _ = sql_bind_str(stmt, 3, bytes_to_hex(entry.1))
    let rc = ffi_cstore_sql_step(stmt)
    let _ = ffi_cstore_sql_finalize(stmt)
    if rc != 101 {
      let _ = sql_exec_str(self.db_id, "ROLLBACK;")
      return Err(SyncFailed("failed inserting kv_versions snapshot"))
    }
  }
  let ins_blk = sql_prepare_str(
    self.db_id,
    "INSERT INTO blocks(height, block_id, parent_root, state_root, receipt_commitment, cursor, mutations_digest, tx_seq) VALUES(?, ?, ?, ?, ?, ?, ?, ?);",
  )
  if ins_blk < 0 {
    let _ = sql_exec_str(self.db_id, "ROLLBACK;")
    return Err(SyncFailed("failed preparing blocks insert"))
  }
  let _ = ffi_cstore_sql_bind_int64(ins_blk, 1, new_height)
  let _ = sql_bind_str(ins_blk, 2, req.block_id.to_hex())
  let _ = sql_bind_str(ins_blk, 3, req.parent_root.to_hex())
  let _ = sql_bind_str(ins_blk, 4, new_root.to_hex())
  let _ = sql_bind_str(ins_blk, 5, req.receipt_commitment.to_hex())
  let _ = ffi_cstore_sql_bind_int64(ins_blk, 6, req.cursor)
  let _ = sql_bind_str(ins_blk, 7, muts_digest.to_hex())
  let _ = ffi_cstore_sql_bind_int64(ins_blk, 8, new_tx_seq)
  let b_step = ffi_cstore_sql_step(ins_blk)
  let _ = ffi_cstore_sql_finalize(ins_blk)
  if b_step != 101 {
    let _ = sql_exec_str(self.db_id, "ROLLBACK;")
    return Err(SyncFailed("failed inserting blocks metadata"))
  }
  let rec : PublishedBlockRecord = {
    height: new_height,
    block_id: req.block_id,
    parent_root: req.parent_root,
    state_root: new_root,
    receipt_commitment: req.receipt_commitment,
    cursor: req.cursor,
    mutations_digest: muts_digest,
    tx_sequence: new_tx_seq,
  }
  // Fault injection at SQLite commit boundary
  match crash_point {
    AfterJournalWriteBeforeSync | TornJournalWrite | AfterSyncBeforePublish => {
      let _ = sql_exec_str(self.db_id, "ROLLBACK;")
      return Err(
        CrashedBeforePublish(
          crash_point,
          "SQLite WAL transaction rolled back before COMMIT",
        ),
      )
    }
    SyncError => {
      let _ = sql_exec_str(self.db_id, "ROLLBACK;")
      return Err(
        SyncFailed("injected fsync error before SQLite WAL FULL commit"),
      )
    }
    _ => ()
  }
  let crc = sql_exec_str(self.db_id, "COMMIT;")
  if crc != 0 {
    let msg = sql_errmsg(self.db_id)
    let _ = sql_exec_str(self.db_id, "ROLLBACK;")
    if is_sqlite_busy_code(crc) {
      return Err(BusyActiveTransaction("SQLITE_BUSY on COMMIT: " + msg))
    }
    return Err(SyncFailed("SQLite COMMIT failed: " + msg))
  }
  if crash_point == AfterPublishBeforeAck {
    return Err(
      LostSuccessAck(
        rec,
        "SQLite WAL FULL COMMIT succeeded durably before ack was lost",
      ),
    )
  }
  Ok(Committed(rec))
}
