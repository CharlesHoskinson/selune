///|
/// Leaf-Bound Freshness Lease Broker (`DMT-016`, `DMT-017`, `DMT-018`, `RB-06`,
/// `Note 10`).
///
/// Stores opaque server-side lease IDs and authoritative lease records in a
/// tenant-scoped SQLite WAL (`synchronous=FULL`) database under
/// `<state_dir>/tenants/<tenant>/lease_broker.sqlite`.

///|
#derive(Eq, Debug)
pub(all) struct LeafLeasePolicy {
  policy_version : String
  max_ttl_ms : Int64
  max_turns : Int
  max_tokens : Int64
}

///|
pub fn LeafLeasePolicy::default() -> LeafLeasePolicy {
  {
    policy_version: "dreamscape-v030-leaf-lease-v1",
    max_ttl_ms: 1_800_000L, // 30 minutes
    max_turns: 30,
    max_tokens: 64_000L,
  }
}

///|
#derive(Eq, Debug)
pub(all) struct RecallDeliveryRecord {
  delivery_id : String
  tenant_id : String
  workspace_id : String
  launch_id : String
  session_id : String
  leaf_cert_sha256 : String
  leaf_spki_sha256 : String
  packet_digest_hex : String
  authority_revision : Int64
  lifecycle_epoch : Int64
  status : String // "pending" | "completed" | "cancelled"
}

///|
#derive(Eq, Debug)
pub(all) struct TenantFreshnessLeaseRecord {
  lease_id : String
  instance_id_hex : String
  tenant_id : String
  workspace_id : String
  launch_id : String
  session_id : String
  leaf_cert_sha256 : String
  leaf_spki_sha256 : String
  boot_id : String
  policy_version : String
  authority_revision : Int64
  recall_delivery_id : String
  packet_digest_hex : String
  lifecycle_epoch : Int64
  revocation_epoch : Int64
  issued_ms : Int64
  effective_ttl_ms : Int64
  cert_not_after_ms : Int64
  issued_turns : Int64
  max_turns : Int64
  issued_tokens : Int64
  max_tokens : Int64
  high_water_time_ms : Int64
  high_water_turns : Int64
  high_water_tokens : Int64
  revoked : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct LeaseVerificationOk {
  lease_id : String
  tenant_id : String
  workspace_id : String
  session_id : String
  leaf_cert_sha256 : String
  lifecycle_epoch : Int64
  authority_revision : Int64
  remaining_ms : Int64
  remaining_turns : Int64
  remaining_tokens : Int64
}

///|
#derive(Eq, Debug)
pub(all) struct SessionFenceState {
  session_id : String
  tenant_id : String
  workspace_id : String
  lifecycle_epoch : Int64
  pending_compaction : Bool
  closed : Bool
  last_checkpoint_digest : String
}

///|
/// Mandatory write-side freshness lease and holder-epoch context passed to
/// publishing writes (`kg_ingest_hydrate`, `checkpoint_workspace`) so no writer
/// can publish without being the live active workspace holder AND holding a
/// fresh, unfenced, unrevoked leaf lease verified inside the publishing
/// transaction (`RB-06`, `DMT-016`, `DMT-017`, `DMT-024`).
pub(all) struct WriteLeaseContext {
  broker : TenantLeaseBroker
  lease_id : String
  expected_holder_epoch : Int64
  observed_turns : Int64
  observed_tokens : Int64
}

///|
/// Native lock-free, symlink-refusing `(st_dev, st_ino)` file identity probes
/// (`tenant_store_stub.c`) used to bind `TenantLeaseBroker` to its exact opened
/// SQLite inode (`N-1`).
#borrow(path_buf, out2)
extern "c" fn ffi_ts_stat_regular_nofollow(
  path_buf : Bytes,
  path_len : Int,
  out2 : FixedArray[Int64],
) -> Int = "ds_ts_stat_regular_nofollow"

///|
#borrow(base_buf, rel_buf, out3)
extern "c" fn ffi_ts_stat_confined_reg_dev_ino(
  base_buf : Bytes,
  base_len : Int,
  rel_buf : Bytes,
  rel_len : Int,
  out3 : FixedArray[Int64],
) -> Int = "ds_ts_stat_confined_reg_dev_ino"

///|
fn stat_regular_dev_ino_nofollow(
  path : String,
) -> Result[(Int64, Int64), TenantStoreError] {
  if path.length() == 0 {
    return Err(
      ts_err(
        @contracts.InvalidInput,
        "INVALID_BROKER_PATH",
        "path must not be empty",
      ),
    )
  }
  let pb = @ramdisk.str_to_utf8(path)
  let out : FixedArray[Int64] = FixedArray::make(2, 0L)
  match ffi_ts_stat_regular_nofollow(pb, pb.length(), out) {
    0 => Ok((out[0], out[1]))
    -3 =>
      Err(
        ts_err(
          @contracts.AuthorizationDenied,
          "SYMLINK_ESCAPE_DENIED",
          "lease broker path is a symlink or non-regular file: " + path,
        ),
      )
    -2 =>
      Err(
        ts_err(
          @contracts.LeaseFreshnessDenied,
          "LEASE_BROKER_PATH_MISMATCH",
          "lease broker DB file does not exist: " + path,
        ),
      )
    _ =>
      Err(
        ts_err(
          @contracts.RuntimeUnavailable,
          "STORAGE_ERROR",
          "failed to stat lease broker DB file: " + path,
        ),
      )
  }
}

///|
fn stat_confined_reg_dev_ino(
  base_dir : String,
  rel_path : String,
) -> Result[(Int64, Int64, Int64), TenantStoreError] {
  if base_dir.length() == 0 || rel_path.length() == 0 {
    return Err(
      ts_err(
        @contracts.LeaseFreshnessDenied,
        "LEASE_BROKER_PATH_MISMATCH",
        "empty canonical broker confinement path",
      ),
    )
  }
  let bb = @ramdisk.str_to_utf8(base_dir)
  let rb = @ramdisk.str_to_utf8(rel_path)
  let out : FixedArray[Int64] = FixedArray::make(3, 0L)
  match
    ffi_ts_stat_confined_reg_dev_ino(
      bb,
      bb.length(),
      rb,
      rb.length(),
      out,
    ) {
    0 => Ok((out[0], out[1], out[2]))
    -3 =>
      Err(
        ts_err(
          @contracts.LeaseFreshnessDenied,
          "LEASE_BROKER_PATH_MISMATCH",
          "canonical lease broker confinement check failed (symlink, traversal, or non-regular file): " +
          rel_path,
        ),
      )
    -2 =>
      Err(
        ts_err(
          @contracts.LeaseFreshnessDenied,
          "LEASE_BROKER_PATH_MISMATCH",
          "canonical tenant lease broker DB does not exist at " + rel_path,
        ),
      )
    _ =>
      Err(
        ts_err(
          @contracts.LeaseFreshnessDenied,
          "LEASE_BROKER_PATH_MISMATCH",
          "failed to stat canonical tenant lease broker DB: " + rel_path,
        ),
      )
  }
}

///|
/// Durable tenant-scoped leaf freshness lease broker backed by SQLite WAL.
pub struct TenantLeaseBroker {
  db : @ramdisk.SqlDb
  db_path : String
  opened_dev_id : Int64
  opened_ino : Int64
  instance_id_hex : String
  tenant_id : String
  boot_id : String
  policy : LeafLeasePolicy
  mut revocation_epoch : Int64
  revoked_certs : Map[String, Bool]
  revoked_sessions : Map[String, Bool]
}

///|
pub fn TenantLeaseBroker::open(
  db_path : String,
  instance_id_hex : String,
  tenant_id : String,
  boot_id : String,
  policy? : LeafLeasePolicy = LeafLeasePolicy::default(),
) -> Result[TenantLeaseBroker, TenantStoreError] {
  match validate_instance_id_hex("instance_id_hex", instance_id_hex) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match validate_scoped_id("tenant_id", tenant_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if policy.max_ttl_ms <= 0L || policy.max_turns <= 0 || policy.max_tokens <= 0L {
    return Err(
      ts_err(
        @contracts.InvalidInput,
        "INVALID_LEASE_POLICY",
        "lease policy ceilings must be strictly positive",
      ),
    )
  }
  if db_path.length() == 0 {
    return Err(
      ts_err(
        @contracts.InvalidInput,
        "INVALID_BROKER_PATH",
        "lease broker db_path must not be empty",
      ),
    )
  }
  if @ramdisk.is_symlink(db_path) {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "SYMLINK_ESCAPE_DENIED",
        "lease broker db_path must not be a symlink: " + db_path,
      ),
    )
  }
  let parent = @ramdisk.parent_dir(db_path)
  if parent.length() > 0 && parent != "." {
    if @ramdisk.is_symlink(parent) {
      return Err(
        ts_err(
          @contracts.AuthorizationDenied,
          "SYMLINK_ESCAPE_DENIED",
          "lease broker parent directory must not be a symlink: " + parent,
        ),
      )
    }
    match @ramdisk.mkdir_p(parent, mode=0o700) {
      Err(e) => return Err(ts_from_ramdisk_err(e))
      Ok(_) => ()
    }
    if @ramdisk.is_symlink(parent) {
      return Err(
        ts_err(
          @contracts.AuthorizationDenied,
          "SYMLINK_ESCAPE_DENIED",
          "lease broker parent directory must not be a symlink: " + parent,
        ),
      )
    }
  }
  let db = match @ramdisk.sql_open_nofollow_bound(db_path) {
    Err(e) =>
      return Err(
        ts_err(
          @contracts.AuthorizationDenied,
          "SYMLINK_ESCAPE_DENIED",
          "confined symlink-refusing broker open failed: " +
          ts_from_ramdisk_err(e).message,
        ),
      )
    Ok(d) => d
  }
  let (opened_dev_id, opened_ino) = match db.bound_file_dev_ino() {
    Err(e) => {
      db.close()
      return Err(ts_from_ramdisk_err(e))
    }
    Ok(pair) => pair
  }
  match configure_durable_wal_db(db) {
    Err(e) => {
      db.close()
      return Err(e)
    }
    Ok(_) => ()
  }
  let schema_sql =
    #|CREATE TABLE IF NOT EXISTS broker_meta (
    #|  key TEXT PRIMARY KEY,
    #|  val TEXT NOT NULL
    #|);
    #|CREATE TABLE IF NOT EXISTS session_fences (
    #|  session_id TEXT PRIMARY KEY,
    #|  tenant_id TEXT NOT NULL,
    #|  workspace_id TEXT NOT NULL,
    #|  lifecycle_epoch INTEGER NOT NULL,
    #|  pending_compaction INTEGER NOT NULL,
    #|  closed INTEGER NOT NULL,
    #|  last_checkpoint_digest TEXT NOT NULL
    #|);
    #|CREATE TABLE IF NOT EXISTS recall_deliveries (
    #|  delivery_id TEXT PRIMARY KEY,
    #|  tenant_id TEXT NOT NULL,
    #|  workspace_id TEXT NOT NULL,
    #|  launch_id TEXT NOT NULL,
    #|  session_id TEXT NOT NULL,
    #|  leaf_cert_sha256 TEXT NOT NULL,
    #|  leaf_spki_sha256 TEXT NOT NULL,
    #|  packet_digest_hex TEXT NOT NULL,
    #|  authority_revision INTEGER NOT NULL,
    #|  lifecycle_epoch INTEGER NOT NULL,
    #|  status TEXT NOT NULL
    #|);
    #|CREATE TABLE IF NOT EXISTS leaf_leases (
    #|  lease_id TEXT PRIMARY KEY,
    #|  instance_id_hex TEXT NOT NULL,
    #|  tenant_id TEXT NOT NULL,
    #|  workspace_id TEXT NOT NULL,
    #|  launch_id TEXT NOT NULL,
    #|  session_id TEXT NOT NULL,
    #|  leaf_cert_sha256 TEXT NOT NULL,
    #|  leaf_spki_sha256 TEXT NOT NULL,
    #|  boot_id TEXT NOT NULL,
    #|  policy_version TEXT NOT NULL,
    #|  authority_revision INTEGER NOT NULL,
    #|  recall_delivery_id TEXT NOT NULL,
    #|  packet_digest_hex TEXT NOT NULL,
    #|  lifecycle_epoch INTEGER NOT NULL,
    #|  revocation_epoch INTEGER NOT NULL,
    #|  issued_ms INTEGER NOT NULL,
    #|  effective_ttl_ms INTEGER NOT NULL,
    #|  cert_not_after_ms INTEGER NOT NULL,
    #|  issued_turns INTEGER NOT NULL,
    #|  max_turns INTEGER NOT NULL,
    #|  issued_tokens INTEGER NOT NULL,
    #|  max_tokens INTEGER NOT NULL,
    #|  high_water_time_ms INTEGER NOT NULL,
    #|  high_water_turns INTEGER NOT NULL,
    #|  high_water_tokens INTEGER NOT NULL,
    #|  revoked INTEGER NOT NULL
    #|);
    #|CREATE TABLE IF NOT EXISTS revoked_entities (
    #|  kind TEXT NOT NULL,
    #|  id TEXT NOT NULL,
    #|  PRIMARY KEY (kind, id)
    #|);
  match db.exec(schema_sql) {
    Err(e) => {
      db.close()
      return Err(ts_from_ramdisk_err(e))
    }
    Ok(_) => ()
  }
  let canon_db_path = match @ramdisk.canonicalize_path(db_path) {
    Err(e) => {
      db.close()
      return Err(ts_from_ramdisk_err(e))
    }
    Ok(p) => p
  }
  // Bind to SQLite's actual main DB filename and exact regular-file `(dev_id, ino)`
  // at open time (`N-1` symlink-retarget defense).
  let sqlite_fname = db.db_filename()
  if sqlite_fname.length() == 0 {
    db.close()
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "INVALID_BROKER_PATH",
        "lease broker must be backed by a real on-disk SQLite file",
      ),
    )
  }
  let sqlite_canon = match @ramdisk.canonicalize_path(sqlite_fname) {
    Err(e) => {
      db.close()
      return Err(ts_from_ramdisk_err(e))
    }
    Ok(p) => p
  }
  if !@ramdisk.constant_time_eq_str(sqlite_canon, canon_db_path) {
    db.close()
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "SYMLINK_ESCAPE_DENIED",
        "SQLite opened path '" +
        sqlite_canon +
        "' differs from canonical broker path '" +
        canon_db_path +
        "'",
      ),
    )
  }
  // `(opened_dev_id, opened_ino)` was already bound directly to SQLite's live
  // OS file descriptor during `sql_open_nofollow_bound` (`N-1`), so no second
  // pathname probe is trusted as the handle's open-time identity.
  if opened_dev_id <= 0L || opened_ino <= 0L {
    db.close()
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "SYMLINK_ESCAPE_DENIED",
        "lease broker handle lacks a bound file identity",
      ),
    )
  }
  let broker : TenantLeaseBroker = {
    db,
    db_path: canon_db_path,
    opened_dev_id,
    opened_ino,
    instance_id_hex,
    tenant_id,
    boot_id,
    policy,
    revocation_epoch: 0L,
    revoked_certs: Map([]),
    revoked_sessions: Map([]),
  }
  match broker.refresh_revocation_state() {
    Err(e) => {
      db.close()
      return Err(e)
    }
    Ok(_) => Ok(broker)
  }
}

///|
pub fn TenantLeaseBroker::close(self : TenantLeaseBroker) -> Unit {
  self.db.close()
}

///|
/// Read-only canonical filesystem path of this tenant lease broker's SQLite DB (`N-1`).
pub fn TenantLeaseBroker::db_path(self : TenantLeaseBroker) -> String {
  self.db_path
}

///|
/// Read-only POSIX `st_dev` recorded for the SQLite DB file opened by this broker (`N-1`).
pub fn TenantLeaseBroker::opened_dev_id(self : TenantLeaseBroker) -> Int64 {
  self.opened_dev_id
}

///|
/// Read-only POSIX `st_ino` recorded for the SQLite DB file opened by this broker (`N-1`).
pub fn TenantLeaseBroker::opened_ino(self : TenantLeaseBroker) -> Int64 {
  self.opened_ino
}

///|
pub fn TenantLeaseBroker::current_revocation_epoch(
  self : TenantLeaseBroker,
) -> Int64 {
  self.revocation_epoch
}

///|
/// Reloads authoritative `revocation_epoch` and `revoked_entities` directly
/// from SQLite so concurrent/restarted revocations are always visible.
/// Fails closed with `STORAGE_ERROR` on any unexpected SQLite `step()` code (`Note 10`).
fn TenantLeaseBroker::refresh_revocation_state(
  self : TenantLeaseBroker,
) -> Result[Unit, TenantStoreError] {
  match
    self.db.prepare("SELECT val FROM broker_meta WHERE key = 'revocation_epoch';") {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(st) => {
      let row_res = step_row_or_done(
        self.db,
        st,
        "refresh_revocation_epoch",
      )
      match row_res {
        Err(e) => {
          st.finalize()
          return Err(e)
        }
        Ok(true) => self.revocation_epoch = parse_i64_or_zero(st.col_text(0))
        Ok(false) => ()
      }
      st.finalize()
    }
  }
  match self.db.prepare("SELECT kind, id FROM revoked_entities;") {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(st) => {
      while true {
        let rc = st.step()
        if rc == @ramdisk.SQLITE_ROW {
          let kind = st.col_text(0)
          let id = st.col_text(1)
          if kind == "cert" {
            self.revoked_certs.set(id, true)
          } else if kind == "session" {
            self.revoked_sessions.set(id, true)
          }
        } else if rc == @ramdisk.SQLITE_DONE {
          break
        } else {
          st.finalize()
          return Err(
            ts_err(
              @contracts.RuntimeUnavailable,
              "STORAGE_ERROR",
              "refresh_revoked_entities step failed (\{rc}): " +
              self.db.errmsg(),
            ),
          )
        }
      }
      st.finalize()
    }
  }
  Ok(())
}

///|
fn parse_i64_or_zero(s : String) -> Int64 {
  let mut acc = 0L
  let mut neg = false
  let chars = s.to_array()
  for i = 0; i < chars.length(); i = i + 1 {
    let c = chars[i]
    if i == 0 && c == '-' {
      neg = true
    } else {
      let d = c.to_int() - 48
      if d >= 0 && d <= 9 {
        acc = acc * 10L + d.to_int64()
      } else {
        return 0L
      }
    }
  }
  if neg { -acc } else { acc }
}

///|
pub fn TenantLeaseBroker::get_session_fence(
  self : TenantLeaseBroker,
  session_id : String,
) -> Result[SessionFenceState?, TenantStoreError] {
  let st = match
    self.db.prepare(
      "SELECT session_id, tenant_id, workspace_id, lifecycle_epoch, pending_compaction, closed, last_checkpoint_digest FROM session_fences WHERE session_id = ?1;",
    ) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(s) => s
  }
  defer st.finalize()
  match bind_text_checked(st, 1, session_id, "get_session_fence") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match step_row_or_done(self.db, st, "get_session_fence") {
    Err(e) => Err(e)
    Ok(true) =>
      Ok(
        Some({
          session_id: st.col_text(0),
          tenant_id: st.col_text(1),
          workspace_id: st.col_text(2),
          lifecycle_epoch: st.col_int64(3),
          pending_compaction: st.col_int64(4) != 0L,
          closed: st.col_int64(5) != 0L,
          last_checkpoint_digest: st.col_text(6),
        }),
      )
    Ok(false) => Ok(None)
  }
}

///|
fn TenantLeaseBroker::upsert_session_fence(
  self : TenantLeaseBroker,
  st_rec : SessionFenceState,
) -> Result[Unit, TenantStoreError] {
  let st = match
    self.db.prepare(
      "INSERT OR REPLACE INTO session_fences(session_id, tenant_id, workspace_id, lifecycle_epoch, pending_compaction, closed, last_checkpoint_digest) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7);",
    ) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(s) => s
  }
  defer st.finalize()
  match bind_text_checked(st, 1, st_rec.session_id, "upsert_session_fence") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match bind_text_checked(st, 2, st_rec.tenant_id, "upsert_session_fence") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match bind_text_checked(st, 3, st_rec.workspace_id, "upsert_session_fence") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match
    bind_int64_checked(st, 4, st_rec.lifecycle_epoch, "upsert_session_fence") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match
    bind_int64_checked(
      st,
      5,
      if st_rec.pending_compaction { 1L } else { 0L },
      "upsert_session_fence",
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match
    bind_int64_checked(
      st,
      6,
      if st_rec.closed { 1L } else { 0L },
      "upsert_session_fence",
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match
    bind_text_checked(
      st,
      7,
      st_rec.last_checkpoint_digest,
      "upsert_session_fence",
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  exec_stmt_done(self.db, st, "upsert_session_fence")
}

///|
/// Begins an authorized recall delivery bound to the active session leaf
/// certificate (`DMT-016`). Pending deliveries are cancelled on lifecycle fence.
pub fn TenantLeaseBroker::begin_recall_delivery(
  self : TenantLeaseBroker,
  caller : CallerIdentity,
  workspace_id : String,
  registered_uid : Int?,
  packet_digest_hex : String,
  authority_revision : Int64,
  now_ms : Int64,
) -> Result[RecallDeliveryRecord, TenantStoreError] {
  match self.refresh_revocation_state() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match
    authorize_tenant_caller(
      caller,
      self.instance_id_hex,
      self.tenant_id,
      Some(workspace_id),
      registered_uid,
      @contracts.CAP_CONTEXT_RECALL,
      now_ms,
      self.revoked_certs,
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match validate_hex64("packet_digest_hex", packet_digest_hex) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if self.revoked_sessions.get(caller.session_id) == Some(true) {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "SESSION_REVOKED",
        "session has been revoked",
      ),
    )
  }
  let fence = match self.get_session_fence(caller.session_id) {
    Err(e) => return Err(e)
    Ok(Some(f)) => {
      if f.closed {
        return Err(
          ts_err(
            @contracts.LeaseFreshnessDenied,
            "SESSION_CLOSED",
            "closed session cannot open new recall deliveries",
          ),
        )
      }
      if f.pending_compaction {
        return Err(
          ts_err(
            @contracts.LeaseFreshnessDenied,
            "SESSION_PRE_COMPACT_FENCED",
            "session is awaiting post_compact before issuing a new recall",
          ),
        )
      }
      f
    }
    Ok(None) => {
      let fresh : SessionFenceState = {
        session_id: caller.session_id,
        tenant_id: self.tenant_id,
        workspace_id,
        lifecycle_epoch: 0L,
        pending_compaction: false,
        closed: false,
        last_checkpoint_digest: "",
      }
      match self.upsert_session_fence(fresh) {
        Err(e) => return Err(e)
        Ok(_) => fresh
      }
    }
  }
  let rand_hex = match @ramdisk.os_random_hex(16) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(h) => h
  }
  let delivery_id = "dlv_" + rand_hex
  let st = match
    self.db.prepare(
      "INSERT INTO recall_deliveries(delivery_id, tenant_id, workspace_id, launch_id, session_id, leaf_cert_sha256, leaf_spki_sha256, packet_digest_hex, authority_revision, lifecycle_epoch, status) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, 'pending');",
    ) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(s) => s
  }
  defer st.finalize()
  match bind_text_checked(st, 1, delivery_id, "begin_recall_delivery") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match bind_text_checked(st, 2, self.tenant_id, "begin_recall_delivery") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match bind_text_checked(st, 3, workspace_id, "begin_recall_delivery") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match bind_text_checked(st, 4, caller.launch_id, "begin_recall_delivery") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match bind_text_checked(st, 5, caller.session_id, "begin_recall_delivery") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match
    bind_text_checked(st, 6, caller.cert_der_sha256, "begin_recall_delivery") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match bind_text_checked(st, 7, caller.spki_sha256, "begin_recall_delivery") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match bind_text_checked(st, 8, packet_digest_hex, "begin_recall_delivery") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match bind_int64_checked(st, 9, authority_revision, "begin_recall_delivery") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match
    bind_int64_checked(st, 10, fence.lifecycle_epoch, "begin_recall_delivery") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match exec_stmt_done(self.db, st, "begin_recall_delivery") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  Ok({
    delivery_id,
    tenant_id: self.tenant_id,
    workspace_id,
    launch_id: caller.launch_id,
    session_id: caller.session_id,
    leaf_cert_sha256: caller.cert_der_sha256,
    leaf_spki_sha256: caller.spki_sha256,
    packet_digest_hex,
    authority_revision,
    lifecycle_epoch: fence.lifecycle_epoch,
    status: "pending",
  })
}

///|
/// Completes an authorized recall delivery and issues a server-side opaque
/// freshness lease bound strictly to the delivery, active leaf cert/SPKI,
/// tenant, workspace, and lesser of certificate, quota, and policy ceilings (`DMT-016`).
pub fn TenantLeaseBroker::complete_recall_and_issue_lease(
  self : TenantLeaseBroker,
  caller : CallerIdentity,
  delivery_id : String,
  tenant_limits : @contracts.TenantLimits,
  registered_uid : Int?,
  now_ms : Int64,
  observed_turns : Int64,
  observed_tokens : Int64,
) -> Result[TenantFreshnessLeaseRecord, TenantStoreError] {
  if observed_turns < 0L || observed_tokens < 0L || now_ms < 0L {
    return Err(
      ts_err(
        @contracts.InvalidInput,
        "INVALID_OBSERVED_COUNTERS",
        "now_ms, observed_turns, and observed_tokens must be non-negative",
      ),
    )
  }
  match self.refresh_revocation_state() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let dlv = match
    self.db.prepare(
      "SELECT delivery_id, tenant_id, workspace_id, launch_id, session_id, leaf_cert_sha256, leaf_spki_sha256, packet_digest_hex, authority_revision, lifecycle_epoch, status FROM recall_deliveries WHERE delivery_id = ?1;",
    ) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(st) => {
      match bind_text_checked(st, 1, delivery_id, "load_delivery") {
        Err(e) => {
          st.finalize()
          return Err(e)
        }
        Ok(_) => ()
      }
      let res : Result[RecallDeliveryRecord?, TenantStoreError] = match
        step_row_or_done(self.db, st, "load_delivery") {
        Err(e) => Err(e)
        Ok(true) =>
          Ok(
            Some({
              delivery_id: st.col_text(0),
              tenant_id: st.col_text(1),
              workspace_id: st.col_text(2),
              launch_id: st.col_text(3),
              session_id: st.col_text(4),
              leaf_cert_sha256: st.col_text(5),
              leaf_spki_sha256: st.col_text(6),
              packet_digest_hex: st.col_text(7),
              authority_revision: st.col_int64(8),
              lifecycle_epoch: st.col_int64(9),
              status: st.col_text(10),
            }),
          )
        Ok(false) => Ok(None)
      }
      st.finalize()
      match res {
        Err(e) => return Err(e)
        Ok(None) =>
          return Err(
            ts_err(
              @contracts.LeaseFreshnessDenied,
              "RECALL_DELIVERY_NOT_FOUND",
              "recall delivery not found",
            ),
          )
        Ok(Some(r)) => r
      }
    }
  }
  match
    authorize_tenant_caller(
      caller,
      self.instance_id_hex,
      self.tenant_id,
      Some(dlv.workspace_id),
      registered_uid,
      @contracts.CAP_CONTEXT_RECALL,
      now_ms,
      self.revoked_certs,
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if self.revoked_sessions.get(caller.session_id) == Some(true) {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "SESSION_REVOKED",
        "session is revoked",
      ),
    )
  }
  if dlv.status != "pending" {
    return Err(
      ts_err(
        @contracts.LeaseFreshnessDenied,
        "RECALL_DELIVERY_FENCED_OR_USED",
        "recall delivery is no longer pending (status=" + dlv.status + ")",
      ),
    )
  }
  if dlv.session_id != caller.session_id ||
    !@ramdisk.constant_time_eq_str(dlv.leaf_cert_sha256, caller.cert_der_sha256) ||
    !@ramdisk.constant_time_eq_str(dlv.leaf_spki_sha256, caller.spki_sha256) {
    return Err(
      ts_err(
        @contracts.LeaseFreshnessDenied,
        "LEASE_LEAF_MISMATCH",
        "recall delivery is bound to a different session or leaf certificate",
      ),
    )
  }
  let fence = match self.get_session_fence(caller.session_id) {
    Err(e) => return Err(e)
    Ok(Some(f)) => f
    Ok(None) =>
      return Err(
        ts_err(
          @contracts.LeaseFreshnessDenied,
          "SESSION_NOT_REGISTERED",
          "session fence state missing",
        ),
      )
  }
  if fence.closed || fence.pending_compaction || fence.lifecycle_epoch != dlv.lifecycle_epoch {
    return Err(
      ts_err(
        @contracts.LeaseFreshnessDenied,
        "LEASE_FENCED",
        "session lifecycle epoch advanced before recall completion",
      ),
    )
  }
  let rem_cert_ms = caller.scope.not_after_ms - now_ms
  if rem_cert_ms <= 0L {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "CERT_EXPIRED_OR_NOT_YET_VALID",
        "session certificate expired",
      ),
    )
  }
  let eff_ttl = min_i64(
    min_i64(self.policy.max_ttl_ms, tenant_limits.max_lease_ttl_ms),
    min_i64(caller.scope.limits.max_lease_ttl_ms, rem_cert_ms),
  )
  let eff_turns = min_int(
    min_int(self.policy.max_turns, tenant_limits.max_lease_turns),
    caller.scope.limits.max_lease_turns,
  ).to_int64()
  let eff_tokens = min_i64(
    min_i64(self.policy.max_tokens, tenant_limits.max_lease_tokens),
    caller.scope.limits.max_lease_tokens,
  )
  if eff_ttl <= 0L || eff_turns <= 0L || eff_tokens <= 0L {
    return Err(
      ts_err(
        @contracts.QuotaExceeded,
        "ZERO_LEASE_BUDGET",
        "effective lease time, turn, or token ceiling is zero",
      ),
    )
  }
  let lease_id = match @ramdisk.os_random_hex(32) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(h) => h
  }
  match self.db.exec("BEGIN IMMEDIATE;") {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(_) => ()
  }
  let rb_err = fn(
    e : TenantStoreError,
  ) -> Result[TenantFreshnessLeaseRecord, TenantStoreError] {
    ignore(self.db.exec("ROLLBACK;"))
    Err(e)
  }
  match
    self.db.prepare(
      "UPDATE recall_deliveries SET status = 'completed' WHERE delivery_id = ?1 AND status = 'pending';",
    ) {
    Err(e) => return rb_err(ts_from_ramdisk_err(e))
    Ok(st) => {
      let res = match bind_text_checked(st, 1, delivery_id, "complete_dlv") {
        Err(e) => Err(e)
        Ok(_) => exec_stmt_done(self.db, st, "complete recall delivery")
      }
      st.finalize()
      match res {
        Err(e) => return rb_err(e)
        Ok(_) =>
          if self.db.changes() != 1 {
            return rb_err(
              ts_err(
                @contracts.LeaseFreshnessDenied,
                "RECALL_DELIVERY_FENCED_OR_USED",
                "recall delivery already consumed or cancelled",
              ),
            )
          }
      }
    }
  }
  match
    self.db.prepare(
      "INSERT INTO leaf_leases(lease_id, instance_id_hex, tenant_id, workspace_id, launch_id, session_id, leaf_cert_sha256, leaf_spki_sha256, boot_id, policy_version, authority_revision, recall_delivery_id, packet_digest_hex, lifecycle_epoch, revocation_epoch, issued_ms, effective_ttl_ms, cert_not_after_ms, issued_turns, max_turns, issued_tokens, max_tokens, high_water_time_ms, high_water_turns, high_water_tokens, revoked) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11, ?12, ?13, ?14, ?15, ?16, ?17, ?18, ?19, ?20, ?21, ?22, ?23, ?24, ?25, 0);",
    ) {
    Err(e) => return rb_err(ts_from_ramdisk_err(e))
    Ok(st) => {
      let mut bind_err : TenantStoreError? = None
      let bt = fn(idx : Int, v : String) {
        if bind_err is None {
          match bind_text_checked(st, idx, v, "insert_leaf_lease") {
            Err(e) => bind_err = Some(e)
            Ok(_) => ()
          }
        }
      }
      let bi = fn(idx : Int, v : Int64) {
        if bind_err is None {
          match bind_int64_checked(st, idx, v, "insert_leaf_lease") {
            Err(e) => bind_err = Some(e)
            Ok(_) => ()
          }
        }
      }
      bt(1, lease_id)
      bt(2, self.instance_id_hex)
      bt(3, self.tenant_id)
      bt(4, dlv.workspace_id)
      bt(5, dlv.launch_id)
      bt(6, dlv.session_id)
      bt(7, dlv.leaf_cert_sha256)
      bt(8, dlv.leaf_spki_sha256)
      bt(9, self.boot_id)
      bt(10, self.policy.policy_version)
      bi(11, dlv.authority_revision)
      bt(12, delivery_id)
      bt(13, dlv.packet_digest_hex)
      bi(14, dlv.lifecycle_epoch)
      bi(15, self.revocation_epoch)
      bi(16, now_ms)
      bi(17, eff_ttl)
      bi(18, caller.scope.not_after_ms)
      bi(19, observed_turns)
      bi(20, eff_turns)
      bi(21, observed_tokens)
      bi(22, eff_tokens)
      bi(23, now_ms)
      bi(24, observed_turns)
      bi(25, observed_tokens)
      let res = match bind_err {
        Some(e) => Err(e)
        None => exec_stmt_done(self.db, st, "insert leaf_leases")
      }
      st.finalize()
      match res {
        Err(e) => return rb_err(e)
        Ok(_) => ()
      }
    }
  }
  match self.db.exec("COMMIT;") {
    Err(e) => return rb_err(ts_from_ramdisk_err(e))
    Ok(_) => ()
  }
  Ok({
    lease_id,
    instance_id_hex: self.instance_id_hex,
    tenant_id: self.tenant_id,
    workspace_id: dlv.workspace_id,
    launch_id: dlv.launch_id,
    session_id: dlv.session_id,
    leaf_cert_sha256: dlv.leaf_cert_sha256,
    leaf_spki_sha256: dlv.leaf_spki_sha256,
    boot_id: self.boot_id,
    policy_version: self.policy.policy_version,
    authority_revision: dlv.authority_revision,
    recall_delivery_id: delivery_id,
    packet_digest_hex: dlv.packet_digest_hex,
    lifecycle_epoch: dlv.lifecycle_epoch,
    revocation_epoch: self.revocation_epoch,
    issued_ms: now_ms,
    effective_ttl_ms: eff_ttl,
    cert_not_after_ms: caller.scope.not_after_ms,
    issued_turns: observed_turns,
    max_turns: eff_turns,
    issued_tokens: observed_tokens,
    max_tokens: eff_tokens,
    high_water_time_ms: now_ms,
    high_water_turns: observed_turns,
    high_water_tokens: observed_tokens,
    revoked: false,
  })
}

///|
/// Verifies a leaf-bound freshness lease (`DMT-016`, `DMT-018`).
///
/// Order of checks (`DMT-018` precedence):
///   1. Admission check on caller certificate, OS principal UID, target tenant,
///      target workspace, required capability, and durable revocation -> exit 3 (`AuthorizationDenied`).
///   2. Server-side opaque lease lookup & binding to tenant, workspace, active
///      leaf cert/SPKI, boot ID, authority revision, lifecycle epoch, and
///      revocation epoch -> exit 5 (`LeaseFreshnessDenied`).
///   3. Kernel-verified `@proofs.freshness_window` checks on time, turns, and
///      tokens + monotonic high-water verification -> exit 5 (`LeaseFreshnessDenied`).
pub fn TenantLeaseBroker::verify_lease(
  self : TenantLeaseBroker,
  caller : CallerIdentity,
  lease_id : String,
  target_tenant : String,
  target_workspace : String,
  registered_uid : Int?,
  required_cap : UInt64,
  now_ms : Int64,
  observed_turns : Int64,
  observed_tokens : Int64,
  current_authority_revision : Int64,
) -> Result[LeaseVerificationOk, TenantStoreError] {
  match self.refresh_revocation_state() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  // 1. Admission check FIRST (exit 3 wins when both admission and freshness fail).
  match
    authorize_tenant_caller(
      caller,
      self.instance_id_hex,
      target_tenant,
      Some(target_workspace),
      registered_uid,
      required_cap,
      now_ms,
      self.revoked_certs,
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if self.revoked_sessions.get(caller.session_id) == Some(true) {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "SESSION_REVOKED",
        "session has been revoked",
      ),
    )
  }
  // 2. Server-side authoritative lease lookup.
  let rec = match
    self.db.prepare(
      "SELECT lease_id, instance_id_hex, tenant_id, workspace_id, launch_id, session_id, leaf_cert_sha256, leaf_spki_sha256, boot_id, policy_version, authority_revision, recall_delivery_id, packet_digest_hex, lifecycle_epoch, revocation_epoch, issued_ms, effective_ttl_ms, cert_not_after_ms, issued_turns, max_turns, issued_tokens, max_tokens, high_water_time_ms, high_water_turns, high_water_tokens, revoked FROM leaf_leases WHERE lease_id = ?1;",
    ) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(st) => {
      match bind_text_checked(st, 1, lease_id, "verify_lease_lookup") {
        Err(e) => {
          st.finalize()
          return Err(e)
        }
        Ok(_) => ()
      }
      let loaded : Result[TenantFreshnessLeaseRecord?, TenantStoreError] = match
        step_row_or_done(self.db, st, "verify_lease_lookup") {
        Err(e) => Err(e)
        Ok(true) =>
          Ok(
            Some({
              lease_id: st.col_text(0),
              instance_id_hex: st.col_text(1),
              tenant_id: st.col_text(2),
              workspace_id: st.col_text(3),
              launch_id: st.col_text(4),
              session_id: st.col_text(5),
              leaf_cert_sha256: st.col_text(6),
              leaf_spki_sha256: st.col_text(7),
              boot_id: st.col_text(8),
              policy_version: st.col_text(9),
              authority_revision: st.col_int64(10),
              recall_delivery_id: st.col_text(11),
              packet_digest_hex: st.col_text(12),
              lifecycle_epoch: st.col_int64(13),
              revocation_epoch: st.col_int64(14),
              issued_ms: st.col_int64(15),
              effective_ttl_ms: st.col_int64(16),
              cert_not_after_ms: st.col_int64(17),
              issued_turns: st.col_int64(18),
              max_turns: st.col_int64(19),
              issued_tokens: st.col_int64(20),
              max_tokens: st.col_int64(21),
              high_water_time_ms: st.col_int64(22),
              high_water_turns: st.col_int64(23),
              high_water_tokens: st.col_int64(24),
              revoked: st.col_int64(25) != 0L,
            }),
          )
        Ok(false) => Ok(None)
      }
      st.finalize()
      match loaded {
        Err(e) => return Err(e)
        Ok(None) =>
          return Err(
            ts_err(
              @contracts.LeaseFreshnessDenied,
              "LEASE_NOT_FOUND",
              "freshness lease not found in tenant broker",
            ),
          )
        Ok(Some(r)) => r
      }
    }
  }
  if rec.revoked {
    return Err(
      ts_err(
        @contracts.LeaseFreshnessDenied,
        "LEASE_REVOKED",
        "freshness lease has been revoked",
      ),
    )
  }
  if rec.tenant_id != target_tenant {
    return Err(
      ts_err(
        @contracts.LeaseFreshnessDenied,
        "LEASE_TENANT_MISMATCH",
        "freshness lease is bound to a different tenant",
      ),
    )
  }
  if rec.workspace_id != target_workspace {
    return Err(
      ts_err(
        @contracts.LeaseFreshnessDenied,
        "LEASE_WORKSPACE_MISMATCH",
        "freshness lease is bound to a different workspace",
      ),
    )
  }
  if rec.session_id != caller.session_id ||
    rec.launch_id != caller.launch_id ||
    !@ramdisk.constant_time_eq_str(rec.leaf_cert_sha256, caller.cert_der_sha256) ||
    !@ramdisk.constant_time_eq_str(rec.leaf_spki_sha256, caller.spki_sha256) {
    return Err(
      ts_err(
        @contracts.LeaseFreshnessDenied,
        "LEASE_LEAF_MISMATCH",
        "freshness lease is bound to a different session leaf certificate",
      ),
    )
  }
  if rec.boot_id != self.boot_id {
    return Err(
      ts_err(
        @contracts.LeaseFreshnessDenied,
        "LEASE_BOOT_MISMATCH",
        "freshness lease belongs to a prior boot epoch",
      ),
    )
  }
  if rec.authority_revision != current_authority_revision {
    return Err(
      ts_err(
        @contracts.LeaseFreshnessDenied,
        "LEASE_STALE_AUTHORITY",
        "workspace authority revision advanced since recall delivery",
      ),
    )
  }
  if rec.revocation_epoch < self.revocation_epoch {
    return Err(
      ts_err(
        @contracts.LeaseFreshnessDenied,
        "LEASE_REVOKED_EPOCH",
        "revocation epoch invalidated prior lease",
      ),
    )
  }
  let fence = match self.get_session_fence(rec.session_id) {
    Err(e) => return Err(e)
    Ok(Some(f)) => f
    Ok(None) =>
      return Err(
        ts_err(
          @contracts.LeaseFreshnessDenied,
          "LEASE_FENCED",
          "session fence state missing",
        ),
      )
  }
  if fence.closed || fence.pending_compaction || fence.lifecycle_epoch != rec.lifecycle_epoch {
    return Err(
      ts_err(
        @contracts.LeaseFreshnessDenied,
        "LEASE_FENCED",
        "session lifecycle fence invalidated lease",
      ),
    )
  }
  // 3. Monotonic high-water anti-rewind checks.
  if now_ms < rec.high_water_time_ms ||
    observed_turns < rec.high_water_turns ||
    observed_tokens < rec.high_water_tokens {
    return Err(
      ts_err(
        @contracts.LeaseFreshnessDenied,
        "LEASE_HIGH_WATER_REGRESSION",
        "observed clock, turn, or token counter regressed below high-water mark",
      ),
    )
  }
  // 4. Kernel-verified strict boundary checks (`@proofs.freshness_window`).
  if now_ms >= rec.cert_not_after_ms ||
    !@proofs.freshness_window(rec.issued_ms, now_ms, rec.effective_ttl_ms) {
    return Err(
      ts_err(
        @contracts.LeaseFreshnessDenied,
        "LEASE_EXPIRED",
        "freshness lease time limit reached or exceeded",
      ),
    )
  }
  if !@proofs.freshness_window(rec.issued_turns, observed_turns, rec.max_turns) {
    return Err(
      ts_err(
        @contracts.LeaseFreshnessDenied,
        "LEASE_TURN_LIMIT_EXCEEDED",
        "freshness lease turn ceiling reached or exceeded",
      ),
    )
  }
  if !@proofs.freshness_window(
      rec.issued_tokens,
      observed_tokens,
      rec.max_tokens,
    ) {
    return Err(
      ts_err(
        @contracts.LeaseFreshnessDenied,
        "LEASE_TOKEN_LIMIT_EXCEEDED",
        "freshness lease token ceiling reached or exceeded",
      ),
    )
  }
  match
    self.db.prepare(
      "UPDATE leaf_leases SET high_water_time_ms = ?1, high_water_turns = ?2, high_water_tokens = ?3 WHERE lease_id = ?4;",
    ) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(st) => {
      let res = match bind_int64_checked(st, 1, now_ms, "advance_hw") {
        Err(e) => Err(e)
        Ok(_) =>
          match bind_int64_checked(st, 2, observed_turns, "advance_hw") {
            Err(e) => Err(e)
            Ok(_) =>
              match bind_int64_checked(st, 3, observed_tokens, "advance_hw") {
                Err(e) => Err(e)
                Ok(_) =>
                  match bind_text_checked(st, 4, lease_id, "advance_hw") {
                    Err(e) => Err(e)
                    Ok(_) => exec_stmt_done(self.db, st, "advance high_water")
                  }
              }
          }
      }
      st.finalize()
      match res {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
    }
  }
  Ok({
    lease_id,
    tenant_id: rec.tenant_id,
    workspace_id: rec.workspace_id,
    session_id: rec.session_id,
    leaf_cert_sha256: rec.leaf_cert_sha256,
    lifecycle_epoch: rec.lifecycle_epoch,
    authority_revision: rec.authority_revision,
    remaining_ms: rec.effective_ttl_ms - (now_ms - rec.issued_ms),
    remaining_turns: rec.max_turns - (observed_turns - rec.issued_turns),
    remaining_tokens: rec.max_tokens - (observed_tokens - rec.issued_tokens),
  })
}

///|
/// Applies one of the four lifecycle fencing events (`PreCompact`, `PostCompact`,
/// `Disconnect`, `Close`) durably in the tenant lease broker SQLite WAL (`DMT-017`).
pub fn TenantLeaseBroker::apply_lifecycle_event(
  self : TenantLeaseBroker,
  session_id : String,
  event : @contracts.LifecycleEvent,
  checkpoint_digest_hex? : String = "",
) -> Result[SessionFenceState, TenantStoreError] {
  let cur = match self.get_session_fence(session_id) {
    Err(e) => return Err(e)
    Ok(Some(f)) => f
    Ok(None) =>
      return Err(
        ts_err(
          @contracts.InvalidInput,
          "SESSION_NOT_REGISTERED",
          "cannot fence unknown session: " + session_id,
        ),
      )
  }
  if cur.closed {
    return Err(
      ts_err(
        @contracts.LeaseFreshnessDenied,
        "SESSION_CLOSED",
        "closed session cannot transition lifecycle state",
      ),
    )
  }
  let (next_epoch, saturated) = @proofs.advance_compaction_epoch(
    cur.lifecycle_epoch,
    1_000_000_000L,
  )
  if saturated {
    return Err(
      ts_err(
        @contracts.RuntimeUnavailable,
        "LIFECYCLE_EPOCH_SATURATED",
        "session lifecycle epoch saturated",
      ),
    )
  }
  let next_state : SessionFenceState = match event {
    @contracts.PreCompact =>
      {
        ..cur,
        lifecycle_epoch: next_epoch,
        pending_compaction: true,
      }
    @contracts.PostCompact => {
      if !cur.pending_compaction {
        return Err(
          ts_err(
            @contracts.InvalidInput,
            "NO_OUTSTANDING_COMPACTION",
            "post_compact requires an outstanding pre_compact event",
          ),
        )
      }
      {
        ..cur,
        lifecycle_epoch: next_epoch,
        pending_compaction: false,
        last_checkpoint_digest: checkpoint_digest_hex,
      }
    }
    @contracts.Disconnect =>
      {
        ..cur,
        lifecycle_epoch: next_epoch,
        pending_compaction: false,
      }
    @contracts.Close =>
      {
        ..cur,
        lifecycle_epoch: next_epoch,
        pending_compaction: false,
        closed: true,
      }
  }
  match self.db.exec("BEGIN IMMEDIATE;") {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(_) => ()
  }
  match self.upsert_session_fence(next_state) {
    Err(e) => {
      ignore(self.db.exec("ROLLBACK;"))
      return Err(e)
    }
    Ok(_) => ()
  }
  match
    self.db.prepare(
      "UPDATE recall_deliveries SET status = 'cancelled' WHERE session_id = ?1 AND status = 'pending';",
    ) {
    Err(e) => {
      ignore(self.db.exec("ROLLBACK;"))
      return Err(ts_from_ramdisk_err(e))
    }
    Ok(st) => {
      let res = match bind_text_checked(st, 1, session_id, "cancel_dlv") {
        Err(e) => Err(e)
        Ok(_) => exec_stmt_done(self.db, st, "cancel pending deliveries")
      }
      st.finalize()
      match res {
        Err(e) => {
          ignore(self.db.exec("ROLLBACK;"))
          return Err(e)
        }
        Ok(_) => ()
      }
    }
  }
  match
    self.db.prepare("UPDATE leaf_leases SET revoked = 1 WHERE session_id = ?1;") {
    Err(e) => {
      ignore(self.db.exec("ROLLBACK;"))
      return Err(ts_from_ramdisk_err(e))
    }
    Ok(st) => {
      let res = match bind_text_checked(st, 1, session_id, "revoke_fenced") {
        Err(e) => Err(e)
        Ok(_) => exec_stmt_done(self.db, st, "revoke fenced leases")
      }
      st.finalize()
      match res {
        Err(e) => {
          ignore(self.db.exec("ROLLBACK;"))
          return Err(e)
        }
        Ok(_) => ()
      }
    }
  }
  match self.db.exec("COMMIT;") {
    Err(e) => {
      ignore(self.db.exec("ROLLBACK;"))
      return Err(ts_from_ramdisk_err(e))
    }
    Ok(_) => Ok(next_state)
  }
}

///|
/// Durably revokes a leaf certificate and invalidates all its leases immediately.
pub fn TenantLeaseBroker::revoke_leaf_cert(
  self : TenantLeaseBroker,
  cert_der_sha256 : String,
) -> Result[Unit, TenantStoreError] {
  self.revoked_certs.set(cert_der_sha256, true)
  match self.db.exec("BEGIN IMMEDIATE;") {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(_) => ()
  }
  match
    self.db.prepare(
      "INSERT OR REPLACE INTO revoked_entities(kind, id) VALUES ('cert', ?1);",
    ) {
    Err(e) => {
      ignore(self.db.exec("ROLLBACK;"))
      return Err(ts_from_ramdisk_err(e))
    }
    Ok(st) => {
      let res = match bind_text_checked(st, 1, cert_der_sha256, "revoke_cert") {
        Err(e) => Err(e)
        Ok(_) => exec_stmt_done(self.db, st, "revoke cert")
      }
      st.finalize()
      match res {
        Err(e) => {
          ignore(self.db.exec("ROLLBACK;"))
          return Err(e)
        }
        Ok(_) => ()
      }
    }
  }
  match
    self.db.prepare(
      "UPDATE leaf_leases SET revoked = 1 WHERE leaf_cert_sha256 = ?1;",
    ) {
    Err(e) => {
      ignore(self.db.exec("ROLLBACK;"))
      return Err(ts_from_ramdisk_err(e))
    }
    Ok(st) => {
      let res = match
        bind_text_checked(st, 1, cert_der_sha256, "revoke_cert_leases") {
        Err(e) => Err(e)
        Ok(_) => exec_stmt_done(self.db, st, "revoke cert leases")
      }
      st.finalize()
      match res {
        Err(e) => {
          ignore(self.db.exec("ROLLBACK;"))
          return Err(e)
        }
        Ok(_) => ()
      }
    }
  }
  match self.db.exec("COMMIT;") {
    Err(e) => {
      ignore(self.db.exec("ROLLBACK;"))
      Err(ts_from_ramdisk_err(e))
    }
    Ok(_) => Ok(())
  }
}

///|
/// Durably fences and revokes all leases and pending recall deliveries bound to
/// an outgoing workspace holder key during holder transfer (`DMT-024`, `RB-06`).
pub fn TenantLeaseBroker::revoke_holder_leases(
  self : TenantLeaseBroker,
  workspace_id : String,
  outgoing_spki_sha256 : String,
) -> Result[Unit, TenantStoreError] {
  match self.db.exec("BEGIN IMMEDIATE;") {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(_) => ()
  }
  match
    self.db.prepare(
      "UPDATE leaf_leases SET revoked = 1 WHERE workspace_id = ?1 AND leaf_spki_sha256 = ?2;",
    ) {
    Err(e) => {
      ignore(self.db.exec("ROLLBACK;"))
      return Err(ts_from_ramdisk_err(e))
    }
    Ok(st) => {
      let res = match
        bind_text_checked(st, 1, workspace_id, "revoke_holder_leases") {
        Err(e) => Err(e)
        Ok(_) =>
          match
            bind_text_checked(
              st,
              2,
              outgoing_spki_sha256,
              "revoke_holder_leases",
            ) {
            Err(e) => Err(e)
            Ok(_) => exec_stmt_done(self.db, st, "revoke outgoing holder leases")
          }
      }
      st.finalize()
      match res {
        Err(e) => {
          ignore(self.db.exec("ROLLBACK;"))
          return Err(e)
        }
        Ok(_) => ()
      }
    }
  }
  match
    self.db.prepare(
      "UPDATE recall_deliveries SET status = 'cancelled' WHERE workspace_id = ?1 AND leaf_spki_sha256 = ?2 AND status = 'pending';",
    ) {
    Err(e) => {
      ignore(self.db.exec("ROLLBACK;"))
      return Err(ts_from_ramdisk_err(e))
    }
    Ok(st) => {
      let res = match
        bind_text_checked(st, 1, workspace_id, "cancel_holder_dlv") {
        Err(e) => Err(e)
        Ok(_) =>
          match
            bind_text_checked(st, 2, outgoing_spki_sha256, "cancel_holder_dlv") {
            Err(e) => Err(e)
            Ok(_) =>
              exec_stmt_done(self.db, st, "cancel outgoing holder deliveries")
          }
      }
      st.finalize()
      match res {
        Err(e) => {
          ignore(self.db.exec("ROLLBACK;"))
          return Err(e)
        }
        Ok(_) => ()
      }
    }
  }
  match self.db.exec("COMMIT;") {
    Err(e) => {
      ignore(self.db.exec("ROLLBACK;"))
      Err(ts_from_ramdisk_err(e))
    }
    Ok(_) => Ok(())
  }
}

///|
/// Durably advances the broker's revocation epoch, invalidating prior leases.
pub fn TenantLeaseBroker::advance_revocation_epoch(
  self : TenantLeaseBroker,
) -> Result[Int64, TenantStoreError] {
  let next = self.revocation_epoch + 1L
  match
    self.db.prepare(
      "INSERT OR REPLACE INTO broker_meta(key, val) VALUES ('revocation_epoch', ?1);",
    ) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(st) => {
      let res = match
        bind_text_checked(st, 1, next.to_string(), "advance_rev_epoch") {
        Err(e) => Err(e)
        Ok(_) => exec_stmt_done(self.db, st, "advance_revocation_epoch")
      }
      st.finalize()
      match res {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
    }
  }
  self.revocation_epoch = next
  Ok(next)
}
