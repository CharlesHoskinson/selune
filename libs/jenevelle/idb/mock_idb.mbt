///|
/// Deterministic multi-client `MockIndexedDbPort` with fault injection,
/// staged transaction isolation, blocked/cancelled upgrade simulation,
/// W3C secondary-index cursor ordering, Web Locks contention, BroadcastChannel
/// delivery faults, and canonical cross-target transcripts (`SWB2-024`–`SWB2-030`).

///|
/// Deterministic fault script events injectable into `MockIndexedDbPort` (`SWB2-030`).
#derive(Eq, Debug)
pub(all) enum MockIdbFault {
  BlockedOpen
  CancelWhileBlocked
  LateOpenAfterCancel
  MigrationFault(String)
  CommitAbortAfterWrite(String)
  QuotaExceeded(String)
  QuotaExceededAtCommit(String)
  PersistenceDenied
  PersistenceUnavailable(String)
  EstimateUnavailable(String)
  LockUnavailable(String)
  DropBroadcastNotice
  DuplicateBroadcastNotice
  MalformedBroadcastNotice
  UnexpectedClose(String)
  BlobReadbackFailed(String)
}

///|
priv struct MockRecord {
  key : IdbKey
  value : IdbValue
}

///|
priv struct MockStore {
  spec : StoreSpec
  records : Array[MockRecord]
}

///|
fn MockStore::clone(self : MockStore) -> MockStore {
  let recs : Array[MockRecord] = []
  for r in self.records {
    recs.push({ key: r.key, value: r.value })
  }
  { spec: self.spec, records: recs }
}

///|
fn MockStore::find_idx(self : MockStore, key : IdbKey) -> Int? {
  for i = 0; i < self.records.length(); i = i + 1 {
    if idb_key_compare(self.records[i].key, key) == 0 {
      return Some(i)
    }
  }
  None
}

///|
fn MockStore::get(self : MockStore, key : IdbKey) -> IdbValue? {
  match self.find_idx(key) {
    Some(i) => Some(self.records[i].value)
    None => None
  }
}

///|
fn MockStore::check_unique_indexes(
  self : MockStore,
  key : IdbKey,
  val : IdbValue,
) -> Result[Unit, IdbError] {
  for idx in self.spec.indexes {
    if !idx.unique {
      continue
    }
    let new_keys = extract_index_keys(val, idx.key_path, idx.multi_entry)
    for nk in new_keys {
      for rec in self.records {
        if idb_key_compare(rec.key, key) == 0 {
          continue
        }
        let existing_keys = extract_index_keys(
          rec.value,
          idx.key_path,
          idx.multi_entry,
        )
        for ek in existing_keys {
          if idb_key_compare(nk, ek) == 0 {
            return Err(
              TxAborted(
                "ConstraintError: unique index " +
                idx.name +
                " violation on store " +
                self.spec.name,
              ),
            )
          }
        }
      }
    }
  }
  Ok(())
}

///|
fn MockStore::put(
  self : MockStore,
  key : IdbKey,
  val : IdbValue,
) -> Result[Unit, IdbError] {
  match val {
    PendingBlobRef(..) =>
      return Err(TxAborted("cannot persist unmaterialized PendingBlobRef"))
    _ => ()
  }
  match validate_inline_key(self.spec, key, val) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match self.check_unique_indexes(key, val) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match self.find_idx(key) {
    Some(i) => self.records[i] = { key, value: val }
    None => self.records.push({ key, value: val })
  }
  Ok(())
}

///|
fn MockStore::add(
  self : MockStore,
  key : IdbKey,
  val : IdbValue,
) -> Result[Unit, IdbError] {
  match self.find_idx(key) {
    Some(_) =>
      return Err(
        TxAborted(
          "ConstraintError: key already exists in store " + self.spec.name,
        ),
      )
    None => ()
  }
  self.put(key, val)
}

///|
fn MockStore::delete(self : MockStore, key : IdbKey) -> Unit {
  match self.find_idx(key) {
    Some(i) => {
      let _ = self.records.remove(i)
    }
    None => ()
  }
}

///|
fn MockStore::clear(self : MockStore) -> Unit {
  self.records.clear()
}

///|
fn MockStore::byte_usage(self : MockStore) -> Int64 {
  let mut total : Int64 = 0L
  for r in self.records {
    total = total + idb_value_byte_len(r.value).to_int64() + 16L
  }
  total
}

///|
priv struct MockOpenConn {
  conn_id : Int
  client_id : String
  mut hold_on_versionchange : Bool
  mut closed : Bool
  on_state : (OpenState) -> Unit
  on_force_close : () -> Unit
}

///|
priv struct MockPendingOpen {
  client_id : String
  schema : IdbSchema
  on_state : (OpenState) -> Unit
  on_done : (Result[OpenOutcome, IdbError]) -> Unit
  on_attach : (Int, IdbSchema, RevisionToken) -> Unit
  mut cancelled : Bool
  mut settled : Bool
}

///|
priv struct MockRevisionSub {
  client_id : String
  mut active : Bool
  on_notice : (RevisionNotice) -> Unit
}

///|
priv struct MockLockWaiter {
  client_id : String
  work : (() -> Unit) -> Unit
  on_done : (Result[Unit, IdbError]) -> Unit
  mut cancelled : Bool
}

///|
priv struct MockLockState {
  mut held : Bool
  waiters : Array[MockLockWaiter]
}

///|
priv struct MockStagedTx {
  adapter_id : Int64
  client_id : String
  tx_token : Int
  plan : TxPlan
  staged_stores : Map[String, MockStore]
  results : Array[TxStepResult]
  pending_blobs : Array[(Int64, Int, Int, String, Bytes)]
  on_done : (Result[TxOutcome, IdbError]) -> Unit
  on_commit_update : (RevisionToken) -> Unit
  mut cancelled : Bool
  mut settled : Bool
}

///|
priv struct MockDatabase {
  name : String
  mut version : Int
  mut stores : Map[String, MockStore]
  mut revision : RevisionToken
  open_conns : Array[MockOpenConn]
  pending_opens : Array[MockPendingOpen]
  subscribers : Array[MockRevisionSub]
  staged_txs : Array[MockStagedTx]
  mut storage_lost : Bool
}

///|
fn MockDatabase::new(name : String) -> MockDatabase {
  {
    name,
    version: 0,
    stores: Map([]),
    revision: RevisionToken::initial(),
    open_conns: [],
    pending_opens: [],
    subscribers: [],
    staged_txs: [],
    storage_lost: false,
  }
}

///|
fn clone_store_map(src : Map[String, MockStore]) -> Map[String, MockStore] {
  let out : Map[String, MockStore] = Map([])
  for k, v in src {
    out.set(k, v.clone())
  }
  out
}

///|
priv struct MockIdbCluster {
  databases : Map[String, MockDatabase]
  mut next_conn_id : Int
  mut next_tx_id : Int
  mut next_seq : Int
  mut revision_limit : Int
  mut quota_limit_bytes : Int64
  mut persistence_outcome : PersistenceOutcome
  mut estimate_override : StorageEstimateOutcome?
  mut locks_available : Bool
  locks : Map[String, MockLockState]
  fault_queue : Array[MockIdbFault]
  transcript : Array[TranscriptEvent]
}

///|
fn MockIdbCluster::new(revision_limit : Int) -> MockIdbCluster {
  {
    databases: Map([]),
    next_conn_id: 1,
    next_tx_id: 1,
    next_seq: 1,
    revision_limit,
    quota_limit_bytes: 1073741824L,
    persistence_outcome: PersistenceGranted,
    estimate_override: None,
    locks_available: true,
    locks: Map([]),
    fault_queue: [],
    transcript: [],
  }
}

///|
fn MockIdbCluster::record_event(
  self : MockIdbCluster,
  client_id : String,
  kind : String,
  detail : String,
) -> Unit {
  let seq = self.next_seq
  self.next_seq += 1
  self.transcript.push({ seq, client_id, kind, detail })
}

///|
fn MockIdbCluster::get_or_create_db(
  self : MockIdbCluster,
  name : String,
) -> MockDatabase {
  match self.databases.get(name) {
    Some(db) => db
    None => {
      let db = MockDatabase::new(name)
      self.databases.set(name, db)
      db
    }
  }
}

///|
fn MockIdbCluster::total_usage_bytes(self : MockIdbCluster) -> Int64 {
  let mut total : Int64 = 0L
  for _, db in self.databases {
    if !db.storage_lost {
      for _, st in db.stores {
        total = total + st.byte_usage()
      }
    }
  }
  total
}

///|
fn MockIdbCluster::take_fault(
  self : MockIdbCluster,
  pred : (MockIdbFault) -> Bool,
) -> MockIdbFault? {
  for i = 0; i < self.fault_queue.length(); i = i + 1 {
    if pred(self.fault_queue[i]) {
      return Some(self.fault_queue.remove(i))
    }
  }
  None
}

///|
/// Deterministic multi-client mock implementing `IndexedDbPort` identically
/// across `native`, `js`, and `wasm-gc` (`SWB2-030`).
pub struct MockIndexedDbPort {
  priv adapter_id : Int64
  priv cluster : MockIdbCluster
  priv client_id : String
  priv mut conn_id : Int
  priv mut schema : IdbSchema?
  priv mut current_rev : RevisionToken
  priv mut last_notice_rev : RevisionToken
  priv mut closing : Bool
  priv mut hold_on_versionchange : Bool
  priv mut defer_commits : Bool
}

///|
/// Creates a new deterministic `MockIndexedDbPort` cluster and initial client.
pub fn MockIndexedDbPort::new(
  client_id? : String = "tab-1",
  revision_limit? : Int = default_revision_limit,
) -> MockIndexedDbPort {
  let init_rev = RevisionToken::initial()
  {
    adapter_id: next_idb_adapter_id(),
    cluster: MockIdbCluster::new(revision_limit),
    client_id,
    conn_id: 0,
    schema: None,
    current_rev: init_rev,
    last_notice_rev: init_rev,
    closing: false,
    hold_on_versionchange: false,
    defer_commits: false,
  }
}

///|
/// Forks an independent client handle (simulating another browser tab) sharing
/// the same durable IndexedDB cluster, lock table, and broadcast bus (`SWB2-028`, `SWB2-030`).
pub fn MockIndexedDbPort::fork_client(
  self : MockIndexedDbPort,
  client_id : String,
) -> MockIndexedDbPort {
  let init_rev = RevisionToken::initial()
  {
    adapter_id: next_idb_adapter_id(),
    cluster: self.cluster,
    client_id,
    conn_id: 0,
    schema: None,
    current_rev: init_rev,
    last_notice_rev: init_rev,
    closing: false,
    hold_on_versionchange: false,
    defer_commits: false,
  }
}

///|
/// Simulates an offline browser reload by closing this client and returning a
/// fresh handle against the same durable persisted database bytes (`SWB2-027`).
pub fn MockIndexedDbPort::simulate_reload(
  self : MockIndexedDbPort,
  client_id? : String = "",
) -> MockIndexedDbPort {
  IndexedDbPort::close(self)
  let next_cid = if client_id.length() > 0 {
    client_id
  } else {
    self.client_id + "-reload"
  }
  self.cluster.record_event(self.client_id, "offline_reload", next_cid)
  self.fork_client(next_cid)
}

///|
pub fn MockIndexedDbPort::client_id(self : MockIndexedDbPort) -> String {
  self.client_id
}

///|
pub fn MockIndexedDbPort::current_revision(
  self : MockIndexedDbPort,
) -> RevisionToken {
  self.current_rev
}

///|
pub fn MockIndexedDbPort::is_open(self : MockIndexedDbPort) -> Bool {
  self.conn_id > 0 && !self.closing
}

///|
/// Configures whether this client holds its connection open on `versionchange`
/// (triggering `OpenBlocked` in an upgrading tab) instead of closing automatically.
pub fn MockIndexedDbPort::set_hold_on_versionchange(
  self : MockIndexedDbPort,
  hold : Bool,
) -> Unit {
  self.hold_on_versionchange = hold
  match self.schema {
    Some(s) =>
      match self.cluster.databases.get(s.db_name) {
        Some(db) =>
          for c in db.open_conns {
            if c.conn_id == self.conn_id {
              c.hold_on_versionchange = hold
            }
          }
        None => ()
      }
    None => ()
  }
}

///|
/// Enables or disables staged commit deferral on this client for testing
/// concurrent reader isolation before commit (`SWB2-030`).
pub fn MockIndexedDbPort::set_defer_commits(
  self : MockIndexedDbPort,
  defer_flag : Bool,
) -> Unit {
  self.defer_commits = defer_flag
}

///|
/// Queues a deterministic one-shot fault into the shared cluster (`SWB2-030`).
pub fn MockIndexedDbPort::inject_fault(
  self : MockIndexedDbPort,
  fault : MockIdbFault,
) -> Unit {
  self.cluster.fault_queue.push(fault)
}

///|
/// Configures the durable cluster revision limit for testing `RevisionExhausted`
/// and authorized epoch rollover without billions of writes (`SWB2-028`).
pub fn MockIndexedDbPort::set_revision_limit(
  self : MockIndexedDbPort,
  limit : Int,
) -> Unit {
  self.cluster.revision_limit = limit
}

///|
/// Sets the durable database revision directly for deterministic edge-case tests (`SWB2-028`).
pub fn MockIndexedDbPort::set_durable_revision_for_test(
  self : MockIndexedDbPort,
  db_name : String,
  rev : RevisionToken,
) -> Unit {
  let db = self.cluster.get_or_create_db(db_name)
  db.revision = rev
  self.current_rev = rev
  self.last_notice_rev = rev
}

///|
/// Configures the simulated quota ceiling in bytes (`SWB2-027`).
pub fn MockIndexedDbPort::set_quota_limit_bytes(
  self : MockIndexedDbPort,
  limit : Int64,
) -> Unit {
  self.cluster.quota_limit_bytes = limit
}

///|
/// Configures the persistence outcome returned by `request_persistence` (`SWB2-027`).
pub fn MockIndexedDbPort::set_persistence_outcome(
  self : MockIndexedDbPort,
  outcome : PersistenceOutcome,
) -> Unit {
  self.cluster.persistence_outcome = outcome
}

///|
/// Configures an explicit override for `storage_estimate` (e.g. `EstimateUnavailable`).
pub fn MockIndexedDbPort::set_estimate_override(
  self : MockIndexedDbPort,
  outcome : StorageEstimateOutcome?,
) -> Unit {
  self.cluster.estimate_override = outcome
}

///|
/// Configures whether Web Locks are available in this simulated host (`SWB2-028`).
pub fn MockIndexedDbPort::set_locks_available(
  self : MockIndexedDbPort,
  available : Bool,
) -> Unit {
  self.cluster.locks_available = available
}

///|
/// Simulates browser origin eviction / unexpected storage loss (`SWB2-027`).
pub fn MockIndexedDbPort::simulate_storage_loss(
  self : MockIndexedDbPort,
  db_name : String,
) -> Unit {
  let db = self.cluster.get_or_create_db(db_name)
  db.storage_lost = true
  db.stores = Map([])
  db.version = 0
  db.revision = RevisionToken::initial()
  for c in db.open_conns {
    if !c.closed {
      c.closed = true
      (c.on_force_close)()
    }
  }
  self.cluster.record_event(self.client_id, "storage_lost", db_name)
}

///|
/// Returns the ordered deterministic event transcript recorded on the shared cluster.
pub fn MockIndexedDbPort::transcript(
  self : MockIndexedDbPort,
) -> Array[TranscriptEvent] {
  let out : Array[TranscriptEvent] = []
  for ev in self.cluster.transcript {
    out.push(ev)
  }
  out
}

///|
/// Formats the cluster transcript as a canonical newline-delimited string
/// guaranteed byte-identical across `native`, `js`, and `wasm-gc` (`SWB2-030`).
pub fn MockIndexedDbPort::canonical_transcript(
  self : MockIndexedDbPort,
) -> String {
  let sb = StringBuilder()
  for i = 0; i < self.cluster.transcript.length(); i = i + 1 {
    if i > 0 {
      sb.write_char('\n')
    }
    let ev = self.cluster.transcript[i]
    sb.write_string(ev.seq.to_string())
    sb.write_char('|')
    sb.write_string(ev.client_id)
    sb.write_char('|')
    sb.write_string(ev.kind)
    sb.write_char('|')
    sb.write_string(ev.detail)
  }
  sb.to_string()
}

///|
/// Returns the number of pending uncommitted staged transactions on `db_name`.
pub fn MockIndexedDbPort::pending_commit_count(
  self : MockIndexedDbPort,
  db_name : String,
) -> Int {
  match self.cluster.databases.get(db_name) {
    None => 0
    Some(db) => {
      let mut n = 0
      for stx in db.staged_txs {
        if !stx.settled && !stx.cancelled {
          n += 1
        }
      }
      n
    }
  }
}

///|
/// Flushes all pending deferred commits on `db_name` in FIFO order (`SWB2-030`).
pub fn MockIndexedDbPort::flush_pending_commits(
  self : MockIndexedDbPort,
  db_name : String,
) -> Int {
  let db = match self.cluster.databases.get(db_name) {
    None => return 0
    Some(d) => d
  }
  let mut flushed = 0
  let queue : Array[MockStagedTx] = []
  for item in db.staged_txs {
    queue.push(item)
  }
  db.staged_txs.clear()
  for stx in queue {
    if stx.settled || stx.cancelled {
      continue
    }
    commit_mock_staged_tx(self.cluster, db, stx)
    flushed += 1
  }
  flushed
}

// ============================================================================
// Internal Migration, Range Query, Transaction & Broadcast Engine
// ============================================================================

///|
fn apply_migration_op(
  stores : Map[String, MockStore],
  op : MigrationOp,
) -> Result[Unit, IdbError] {
  match op {
    CreateStore(spec) => {
      if !stores.contains(spec.name) {
        stores.set(spec.name, { spec, records: [] })
      }
      Ok(())
    }
    DeleteStore(name) => {
      stores.remove(name)
      Ok(())
    }
    CreateIndex(store~, index~) =>
      match stores.get(store) {
        None => Err(MigrationFailed("CreateIndex on missing store: " + store))
        Some(st) => {
          let new_idxs : Array[IndexSpec] = []
          for existing in st.spec.indexes {
            if existing.name == index.name {
              return Ok(())
            }
            new_idxs.push(existing)
          }
          new_idxs.push(index)
          let new_spec : StoreSpec = {
            name: st.spec.name,
            key_path: st.spec.key_path,
            indexes: new_idxs,
          }
          let next_st : MockStore = { spec: new_spec, records: st.records }
          // Verify unique constraint across existing records
          if index.unique {
            let seen : Array[IdbKey] = []
            for rec in next_st.records {
              let ks = extract_index_keys(
                rec.value,
                index.key_path,
                index.multi_entry,
              )
              for k in ks {
                for s in seen {
                  if idb_key_compare(s, k) == 0 {
                    return Err(
                      MigrationFailed(
                        "unique index " + index.name + " constraint violation",
                      ),
                    )
                  }
                }
                seen.push(k)
              }
            }
          }
          stores.set(store, next_st)
          Ok(())
        }
      }
    DeleteIndex(store~, index_name~) =>
      match stores.get(store) {
        None => Err(MigrationFailed("DeleteIndex on missing store: " + store))
        Some(st) => {
          let new_idxs : Array[IndexSpec] = []
          for existing in st.spec.indexes {
            if existing.name != index_name {
              new_idxs.push(existing)
            }
          }
          stores.set(store, {
            spec: {
              name: st.spec.name,
              key_path: st.spec.key_path,
              indexes: new_idxs,
            },
            records: st.records,
          })
          Ok(())
        }
      }
    PutRecord(store~, key~, value~) =>
      match stores.get(store) {
        None => Err(MigrationFailed("PutRecord on missing store: " + store))
        Some(st) =>
          match st.put(key, value) {
            Ok(_) => Ok(())
            Err(TxAborted(msg)) => Err(MigrationFailed(msg))
            Err(e) => Err(e)
          }
      }
    DeleteRecord(store~, key~) =>
      match stores.get(store) {
        None => Err(MigrationFailed("DeleteRecord on missing store: " + store))
        Some(st) => {
          st.delete(key)
          Ok(())
        }
      }
    CopyStore(from_store~, to_store~) =>
      match (stores.get(from_store), stores.get(to_store)) {
        (Some(src), Some(dst)) => {
          for rec in src.records {
            match dst.put(rec.key, rec.value) {
              Err(TxAborted(msg)) => return Err(MigrationFailed(msg))
              Err(e) => return Err(e)
              Ok(_) => ()
            }
          }
          Ok(())
        }
        _ =>
          Err(
            MigrationFailed(
              "CopyStore missing store: " + from_store + " -> " + to_store,
            ),
          )
      }
    SetJsonField(store~, field~, value~) =>
      match stores.get(store) {
        None => Err(MigrationFailed("SetJsonField on missing store: " + store))
        Some(st) => {
          for i = 0; i < st.records.length(); i = i + 1 {
            let rec = st.records[i]
            match rec.value {
              JsonVal(Object(map)) => {
                let next_map : Map[String, Json] = Map([])
                for k, v in map {
                  next_map.set(k, v)
                }
                next_map.set(field, value)
                let updated_val = JsonVal(Json::object(next_map))
                match validate_inline_key(st.spec, rec.key, updated_val) {
                  Err(TxAborted(msg)) => return Err(MigrationFailed(msg))
                  Err(e) => return Err(e)
                  Ok(_) => ()
                }
                st.records[i] = { key: rec.key, value: updated_val }
              }
              _ => ()
            }
          }
          Ok(())
        }
      }
    FailMigration(reason) => Err(MigrationFailed(reason))
  }
}

///|
fn execute_mock_open_now(
  cluster : MockIdbCluster,
  db : MockDatabase,
  client_id : String,
  schema : IdbSchema,
  on_state : (OpenState) -> Unit,
  on_attach : (Int, IdbSchema, RevisionToken) -> Unit,
  on_done : (Result[OpenOutcome, IdbError]) -> Unit,
) -> Unit {
  if db.storage_lost {
    db.storage_lost = false
  }
  if schema.version < db.version {
    cluster.record_event(
      client_id,
      "open_version_downgrade",
      schema.db_name +
      ":req=" +
      schema.version.to_string() +
      "<cur=" +
      db.version.to_string(),
    )
    on_done(Err(VersionDowngrade))
    return
  }
  let mut upgraded_from : Int? = None
  if schema.version > db.version {
    let old_version = db.version
    upgraded_from = Some(old_version)
    let staged_stores = clone_store_map(db.stores)
    // Check injected MigrationFault
    match
      cluster.take_fault(fn(f) {
        match f {
          MigrationFault(_) => true
          _ => false
        }
      }) {
      Some(MigrationFault(reason)) => {
        cluster.record_event(
          client_id,
          "migration_abort",
          schema.db_name + ":" + reason,
        )
        on_done(Err(MigrationFailed(reason)))
        return
      }
      _ => ()
    }
    // Fresh install (`old_version == 0`) creates the declared target stores directly
    // and runs only explicit `from_version == 0` seed steps; upgrades (`old_version > 0`)
    // run ordered migration steps from `old_version` up to `schema.version`.
    if old_version == 0 {
      for st_spec in schema.stores {
        if !staged_stores.contains(st_spec.name) {
          staged_stores.set(st_spec.name, { spec: st_spec, records: [] })
        }
      }
    }
    let mut ran_mig_ops = false
    for step in schema.migrations {
      let should_run = if old_version == 0 {
        step.from_version == 0 && step.to_version <= schema.version
      } else {
        step.from_version >= old_version && step.to_version <= schema.version
      }
      if should_run {
        if step.ops.length() > 0 {
          ran_mig_ops = true
        }
        cluster.record_event(
          client_id,
          "migration_step",
          schema.db_name +
          ":" +
          step.from_version.to_string() +
          "->" +
          step.to_version.to_string(),
        )
        for op in step.ops {
          match apply_migration_op(staged_stores, op) {
            Err(e) => {
              let msg = match e {
                MigrationFailed(m) => m
                _ => "migration_failed"
              }
              cluster.record_event(
                client_id,
                "migration_abort",
                schema.db_name + ":" + msg,
              )
              on_done(Err(e))
              return
            }
            Ok(_) => ()
          }
        }
      }
    }
    // Advance durable revision whenever an upgrade migration runs (`SWB2-028`)
    let next_rev = if old_version > 0 || ran_mig_ops {
      match compute_next_revision(db.revision, cluster.revision_limit, true) {
        Ok(nr) => nr
        Err(_) => {
          cluster.record_event(
            client_id,
            "migration_abort",
            schema.db_name + ":revision_exhausted",
          )
          on_done(Err(MigrationFailed("revision exhausted during upgrade")))
          return
        }
      }
    } else {
      db.revision
    }
    // Commit atomic versionchange upgrade
    db.stores = staged_stores
    db.version = schema.version
    db.revision = next_rev
    cluster.record_event(
      client_id,
      "upgrade_commit",
      schema.db_name +
      ":" +
      old_version.to_string() +
      "->" +
      schema.version.to_string(),
    )
  }
  let cid = cluster.next_conn_id
  cluster.next_conn_id += 1
  let conn : MockOpenConn = {
    conn_id: cid,
    client_id,
    hold_on_versionchange: false,
    closed: false,
    on_state,
    on_force_close: fn() { () },
  }
  db.open_conns.push(conn)
  on_attach(cid, schema, db.revision)
  cluster.record_event(
    client_id,
    "open_ok",
    schema.db_name + ":v" + db.version.to_string(),
  )
  on_done(
    Ok({
      db_name: schema.db_name,
      version: db.version,
      revision: db.revision,
      upgraded_from,
    }),
  )
}

///|
fn count_active_conns(db : MockDatabase) -> Int {
  let mut n = 0
  for c in db.open_conns {
    if !c.closed {
      n += 1
    }
  }
  n
}

///|
fn try_resume_pending_opens(
  cluster : MockIdbCluster,
  db : MockDatabase,
) -> Unit {
  if count_active_conns(db) > 0 {
    return
  }
  let remaining : Array[MockPendingOpen] = []
  let mut resumed_one = false
  for p in db.pending_opens {
    if p.cancelled {
      // Late open after caller already cancelled -> close immediately, NEVER deliver!
      if !p.settled {
        p.settled = true
      }
      cluster.record_event(
        p.client_id,
        "late_open_closed_after_cancel",
        p.schema.db_name + ":v" + p.schema.version.to_string(),
      )
      continue
    }
    if !resumed_one && !p.settled {
      resumed_one = true
      p.settled = true
      execute_mock_open_now(
        cluster,
        db,
        p.client_id,
        p.schema,
        p.on_state,
        p.on_attach,
        p.on_done,
      )
    } else {
      remaining.push(p)
    }
  }
  db.pending_opens.clear()
  for r in remaining {
    db.pending_opens.push(r)
  }
}

///|
fn index_entry_pair_cmp(
  ik_a : IdbKey,
  pk_a : IdbKey,
  ik_b : IdbKey,
  pk_b : IdbKey,
) -> Int {
  let ci = idb_key_compare(ik_a, ik_b)
  if ci != 0 {
    ci
  } else {
    idb_key_compare(pk_a, pk_b)
  }
}

///|
fn execute_mock_range_query(
  db_name : String,
  store : MockStore,
  query : RangeQuery,
  current_rev : RevisionToken,
) -> Result[RangePage, IdbError] {
  match query.continuation {
    Some(cont) =>
      match validate_continuation(db_name, query, current_rev, cont) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
    None => ()
  }
  let entries : Array[(IdbKey, IdbKey, IdbValue)] = []
  match query.index {
    None =>
      for rec in store.records {
        if key_in_range(rec.key, query.range) {
          entries.push((rec.key, rec.key, rec.value))
        }
      }
    Some(ix_name) => {
      let ix_spec = match store.spec.find_index(ix_name) {
        Some(s) => s
        None =>
          return Err(
            TxAborted("unknown index " + ix_name + " on store " + query.store),
          )
      }
      for rec in store.records {
        let iks = extract_index_keys(
          rec.value,
          ix_spec.key_path,
          ix_spec.multi_entry,
        )
        for ik in iks {
          if key_in_range(ik, query.range) {
            entries.push((ik, rec.key, rec.value))
          }
        }
      }
    }
  }
  // Sort ascending by (index_key, primary_key)
  entries.sort_by(fn(a, b) { index_entry_pair_cmp(a.0, a.1, b.0, b.1) })

  // Apply cursor direction and uniqueness per W3C IndexedDB
  let ordered : Array[(IdbKey, IdbKey, IdbValue)] = []
  match query.direction {
    Next =>
      for e in entries {
        ordered.push(e)
      }
    NextUnique => {
      let mut last_ik : IdbKey? = None
      for e in entries {
        let keep = match last_ik {
          None => true
          Some(prev) => idb_key_compare(prev, e.0) != 0
        }
        if keep {
          ordered.push(e)
          last_ik = Some(e.0)
        }
      }
    }
    Prev => {
      let mut i = entries.length() - 1
      while i >= 0 {
        ordered.push(entries[i])
        i -= 1
      }
    }
    PrevUnique => {
      // Group by distinct index_key, pick lowest primary_key per group, iterate descending by index_key
      let unique_asc : Array[(IdbKey, IdbKey, IdbValue)] = []
      let mut last_ik : IdbKey? = None
      for e in entries {
        let keep = match last_ik {
          None => true
          Some(prev) => idb_key_compare(prev, e.0) != 0
        }
        if keep {
          unique_asc.push(e)
          last_ik = Some(e.0)
        }
      }
      let mut i = unique_asc.length() - 1
      while i >= 0 {
        ordered.push(unique_asc[i])
        i -= 1
      }
    }
  }

  // Filter strictly past continuation position if provided
  let is_prev = query.direction == Prev || query.direction == PrevUnique
  let after_cont : Array[(IdbKey, IdbKey, IdbValue)] = []
  match query.continuation {
    None =>
      for e in ordered {
        after_cont.push(e)
      }
    Some(cont) =>
      for e in ordered {
        let cmp = index_entry_pair_cmp(
          e.0,
          e.1,
          cont.last_index_key,
          cont.last_primary_key,
        )
        let keep = if is_prev { cmp < 0 } else { cmp > 0 }
        if keep {
          after_cont.push(e)
        }
      }
  }

  // Take up to query.limit and build continuation iff more remain
  let recs : Array[IndexedRecord] = []
  let take_n = if after_cont.length() < query.limit {
    after_cont.length()
  } else {
    query.limit
  }
  for i = 0; i < take_n; i = i + 1 {
    let e = after_cont[i]
    let ik_opt : IdbKey? = match query.index {
      Some(_) => Some(e.0)
      None => None
    }
    recs.push({ primary_key: e.1, index_key: ik_opt, value: e.2 })
  }
  let has_more = after_cont.length() > take_n
  let next_cont : CursorContinuation? = if has_more && recs.length() > 0 {
    let last = after_cont[take_n - 1]
    let digest = range_query_digest(
      db_name,
      query.store,
      query.index,
      query.range,
      query.direction,
    )
    Some({
      db_name,
      store_name: query.store,
      index_name: query.index,
      range_digest: digest,
      direction: query.direction,
      revision: current_rev,
      last_index_key: last.0,
      last_primary_key: last.1,
    })
  } else {
    None
  }
  Ok({ records: recs, next_continuation: next_cont, revision: current_rev })
}

///|
let mock_next_tx_token : Ref[Int] = Ref(1)

///|
let mock_next_blob_id : Ref[Int] = Ref(1)

///|
fn alloc_mock_tx_token() -> Int {
  let tok = mock_next_tx_token.val
  mock_next_tx_token.val += 1
  tok
}

///|
fn mock_register_blob_for_tx(
  adapter_id : Int64,
  tx_token : Int,
  val : IdbValue,
  pending_blobs : Array[(Int64, Int, Int, String, Bytes)],
) -> IdbValue {
  match val {
    BlobVal(mime~, data~) => {
      let pid = mock_next_blob_id.val
      mock_next_blob_id.val += 1
      pending_blobs.push((adapter_id, tx_token, pid, mime, data))
      PendingBlobRef(
        handle=PendingBlobHandle::new(adapter_id, tx_token, pid),
        mime~,
        size=data.length(),
      )
    }
    other => other
  }
}

///|
fn mock_resolve_pending_blob_for_write(
  adapter_id : Int64,
  tx_token : Int,
  val : IdbValue,
  pending_blobs : Array[(Int64, Int, Int, String, Bytes)],
) -> Result[IdbValue, IdbError] {
  match val {
    PendingBlobRef(handle~, ..) => {
      if handle.adapter_id() != adapter_id || handle.tx_token() != tx_token {
        return Err(
          TxAborted(
            "cross-adapter or cross-transaction PendingBlobRef rejected: ref (" +
            handle.adapter_id().to_string() +
            ":" +
            handle.tx_token().to_string() +
            "), active (" +
            adapter_id.to_string() +
            ":" +
            tx_token.to_string() +
            ")",
          ),
        )
      }
      for entry in pending_blobs {
        if entry.0 == adapter_id &&
          entry.1 == tx_token &&
          entry.2 == handle.id() {
          return Ok(BlobVal(mime=entry.3, data=entry.4))
        }
      }
      Err(
        TxAborted(
          "invalid pending blob ref: (" +
          handle.adapter_id().to_string() +
          ":" +
          handle.tx_token().to_string() +
          ":" +
          handle.id().to_string() +
          ")",
        ),
      )
    }
    other => Ok(other)
  }
}

///|
fn mock_materialize_value(
  adapter_id : Int64,
  tx_token : Int,
  val : IdbValue,
  pending_blobs : Array[(Int64, Int, Int, String, Bytes)],
) -> IdbValue {
  match val {
    PendingBlobRef(handle~, ..) => {
      if handle.adapter_id() != adapter_id || handle.tx_token() != tx_token {
        return val
      }
      for entry in pending_blobs {
        if entry.0 == adapter_id &&
          entry.1 == tx_token &&
          entry.2 == handle.id() {
          return BlobVal(mime=entry.3, data=entry.4)
        }
      }
      val
    }
    other => other
  }
}

///|
fn mock_materialize_step_result(
  adapter_id : Int64,
  tx_token : Int,
  res : TxStepResult,
  pending_blobs : Array[(Int64, Int, Int, String, Bytes)],
) -> TxStepResult {
  match res {
    ValueResult(Some(v)) =>
      ValueResult(Some(mock_materialize_value(adapter_id, tx_token, v, pending_blobs)))
    RangeResult(page) => {
      let recs : Array[IndexedRecord] = []
      for r in page.records {
        recs.push({
          primary_key: r.primary_key,
          index_key: r.index_key,
          value: mock_materialize_value(adapter_id, tx_token, r.value, pending_blobs),
        })
      }
      RangeResult({
        records: recs,
        next_continuation: page.next_continuation,
        revision: page.revision,
      })
    }
    SeqResult(xs) => {
      let out : Array[TxStepResult] = []
      for x in xs {
        out.push(mock_materialize_step_result(adapter_id, tx_token, x, pending_blobs))
      }
      SeqResult(out)
    }
    other => other
  }
}

///|
fn mock_materialize_results(
  adapter_id : Int64,
  tx_token : Int,
  results : Array[TxStepResult],
  pending_blobs : Array[(Int64, Int, Int, String, Bytes)],
) -> Array[TxStepResult] {
  if pending_blobs.length() == 0 {
    return results
  }
  let out : Array[TxStepResult] = []
  for r in results {
    out.push(mock_materialize_step_result(adapter_id, tx_token, r, pending_blobs))
  }
  out
}

///|
fn execute_mock_step(
  cluster : MockIdbCluster,
  schema : IdbSchema,
  plan : TxPlan,
  staged : Map[String, MockStore],
  current_rev : RevisionToken,
  adapter_id : Int64,
  tx_token : Int,
  pending_blobs : Array[(Int64, Int, Int, String, Bytes)],
  step : TxStep,
) -> Result[TxStepResult, IdbError] {
  match step {
    Get(store~, key~) =>
      match staged.get(store) {
        None => Err(TxAborted("missing store in tx: " + store))
        Some(st) =>
          match st.get(key) {
            None => Ok(ValueResult(None))
            Some(v) =>
              Ok(
                ValueResult(
                  Some(
                    mock_register_blob_for_tx(
                      adapter_id,
                      tx_token,
                      v,
                      pending_blobs,
                    ),
                  ),
                ),
              )
          }
      }
    Put(store~, key~, value~) => {
      // Check write-phase quota fault
      match
        cluster.take_fault(fn(f) {
          match f {
            QuotaExceeded(_) => true
            _ => false
          }
        }) {
        Some(QuotaExceeded(msg)) => return Err(QuotaExceeded(msg))
        _ => ()
      }
      let resolved_val = match
        mock_resolve_pending_blob_for_write(
          adapter_id,
          tx_token,
          value,
          pending_blobs,
        ) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      match staged.get(store) {
        None => Err(TxAborted("missing store in tx: " + store))
        Some(st) =>
          match st.put(key, resolved_val) {
            Ok(_) => Ok(UnitResult)
            Err(e) => Err(e)
          }
      }
    }
    Add(store~, key~, value~) => {
      match
        cluster.take_fault(fn(f) {
          match f {
            QuotaExceeded(_) => true
            _ => false
          }
        }) {
        Some(QuotaExceeded(msg)) => return Err(QuotaExceeded(msg))
        _ => ()
      }
      let resolved_val = match
        mock_resolve_pending_blob_for_write(
          adapter_id,
          tx_token,
          value,
          pending_blobs,
        ) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      match staged.get(store) {
        None => Err(TxAborted("missing store in tx: " + store))
        Some(st) =>
          match st.add(key, resolved_val) {
            Ok(_) => Ok(UnitResult)
            Err(e) => Err(e)
          }
      }
    }
    Delete(store~, key~) =>
      match staged.get(store) {
        None => Err(TxAborted("missing store in tx: " + store))
        Some(st) => {
          st.delete(key)
          Ok(UnitResult)
        }
      }
    Clear(store~) =>
      match staged.get(store) {
        None => Err(TxAborted("missing store in tx: " + store))
        Some(st) => {
          st.clear()
          Ok(UnitResult)
        }
      }
    Count(store~, index~, range~) =>
      match staged.get(store) {
        None => Err(TxAborted("missing store in tx: " + store))
        Some(st) => {
          let mut total = 0
          match index {
            None =>
              for rec in st.records {
                if key_in_range(rec.key, range) {
                  total += 1
                }
              }
            Some(ix_name) =>
              match st.spec.find_index(ix_name) {
                None =>
                  return Err(
                    TxAborted("unknown index " + ix_name + " on store " + store),
                  )
                Some(ix_spec) =>
                  for rec in st.records {
                    let ks = extract_index_keys(
                      rec.value,
                      ix_spec.key_path,
                      ix_spec.multi_entry,
                    )
                    for k in ks {
                      if key_in_range(k, range) {
                        total += 1
                      }
                    }
                  }
              }
          }
          Ok(CountResult(total))
        }
      }
    ReadRange(query) =>
      match staged.get(query.store) {
        None => Err(TxAborted("missing store in tx: " + query.store))
        Some(st) =>
          match execute_mock_range_query(schema.db_name, st, query, current_rev) {
            Ok(page) => {
              let recs : Array[IndexedRecord] = []
              for r in page.records {
                recs.push({
                  primary_key: r.primary_key,
                  index_key: r.index_key,
                  value: mock_register_blob_for_tx(
                    adapter_id,
                    tx_token,
                    r.value,
                    pending_blobs,
                  ),
                })
              }
              Ok(
                RangeResult({
                  records: recs,
                  next_continuation: page.next_continuation,
                  revision: page.revision,
                }),
              )
            }
            Err(e) => Err(e)
          }
      }
    Sequence(steps) => {
      let acc : Array[TxStepResult] = []
      for s in steps {
        match
          execute_mock_step(
            cluster,
            schema,
            plan,
            staged,
            current_rev,
            adapter_id,
            tx_token,
            pending_blobs,
            s,
          ) {
          Ok(r) => acc.push(r)
          Err(e) => return Err(e)
        }
      }
      Ok(SeqResult(acc))
    }
    ThenStep(first~, next~) =>
      match
        execute_mock_step(
          cluster,
          schema,
          plan,
          staged,
          current_rev,
          adapter_id,
          tx_token,
          pending_blobs,
          first,
        ) {
        Err(e) => Err(e)
        Ok(first_res) =>
          match next(first_res) {
            Err(e) => Err(e)
            Ok(follow_steps) => {
              for fs in follow_steps {
                match validate_tx_step(schema, plan.stores, plan.mode, fs) {
                  Err(ve) => return Err(ve)
                  Ok(_) => ()
                }
              }
              let combined : Array[TxStepResult] = [first_res]
              for fs in follow_steps {
                match
                  execute_mock_step(
                    cluster,
                    schema,
                    plan,
                    staged,
                    current_rev,
                    adapter_id,
                    tx_token,
                    pending_blobs,
                    fs,
                  ) {
                  Err(e) => return Err(e)
                  Ok(r) => combined.push(r)
                }
              }
              Ok(SeqResult(combined))
            }
          }
      }
  }
}

///|
fn publish_mock_broadcast(
  cluster : MockIdbCluster,
  db : MockDatabase,
  sender_id : String,
  rev : RevisionToken,
  stores : Array[String],
) -> Unit {
  let rev_str = rev.epoch.to_string() + ":" + rev.revision.to_string()
  // Check broadcast fault scripts
  match
    cluster.take_fault(fn(f) {
      match f {
        DropBroadcastNotice | DuplicateBroadcastNotice | MalformedBroadcastNotice =>
          true
        _ => false
      }
    }) {
    Some(DropBroadcastNotice) => {
      cluster.record_event(sender_id, "broadcast_dropped", db.name + "@" + rev_str)
      return
    }
    Some(MalformedBroadcastNotice) => {
      cluster.record_event(
        sender_id,
        "broadcast_malformed_ignored",
        db.name + "@" + rev_str,
      )
      return
    }
    Some(DuplicateBroadcastNotice) => {
      cluster.record_event(
        sender_id,
        "broadcast_duplicated",
        db.name + "@" + rev_str,
      )
      let notice : RevisionNotice = {
        db_name: db.name,
        sender_id,
        revision: rev,
        affected_stores: stores,
      }
      for sub in db.subscribers {
        if sub.active && sub.client_id != sender_id {
          (sub.on_notice)(notice)
          (sub.on_notice)(notice)
        }
      }
      return
    }
    _ => ()
  }
  cluster.record_event(sender_id, "broadcast_sent", db.name + "@" + rev_str)
  let notice : RevisionNotice = {
    db_name: db.name,
    sender_id,
    revision: rev,
    affected_stores: stores,
  }
  for sub in db.subscribers {
    if sub.active && sub.client_id != sender_id {
      (sub.on_notice)(notice)
    }
  }
}

///|
fn commit_mock_staged_tx(
  cluster : MockIdbCluster,
  db : MockDatabase,
  stx : MockStagedTx,
) -> Unit {
  if stx.settled || stx.cancelled {
    return
  }
  stx.settled = true
  // Re-verify expected_revision at commit boundary
  match stx.plan.expected_revision {
    Some(exp) =>
      if exp != db.revision {
        cluster.record_event(
          stx.client_id,
          "tx_abort",
          "revision_conflict:" +
          exp.epoch.to_string() +
          ":" +
          exp.revision.to_string() +
          "!=" +
          db.revision.epoch.to_string() +
          ":" +
          db.revision.revision.to_string(),
        )
        (stx.on_done)(Err(RevisionConflict(expected=exp, actual=db.revision)))
        return
      }
    None => ()
  }
  // Check commit-time faults (e.g., abort or quota exceeded AFTER writes succeeded)
  match
    cluster.take_fault(fn(f) {
      match f {
        CommitAbortAfterWrite(_) | QuotaExceededAtCommit(_) => true
        _ => false
      }
    }) {
    Some(CommitAbortAfterWrite(msg)) => {
      cluster.record_event(stx.client_id, "tx_abort", "commit_abort:" + msg)
      (stx.on_done)(Err(TxAborted(msg)))
      return
    }
    Some(QuotaExceededAtCommit(msg)) => {
      cluster.record_event(stx.client_id, "quota_error", "commit_quota:" + msg)
      (stx.on_done)(Err(QuotaExceeded(msg)))
      return
    }
    _ => ()
  }
  // Compute next durable revision inside the transaction (never wraps!)
  let next_rev = match
    compute_next_revision(
      db.revision,
      cluster.revision_limit,
      stx.plan.allow_epoch_rollover,
    ) {
    Err(e) => {
      cluster.record_event(stx.client_id, "tx_abort", "revision_exhausted")
      (stx.on_done)(Err(e))
      return
    }
    Ok(nr) => nr
  }
  // Check total byte quota ceiling before committing
  let mut projected_usage : Int64 = 0L
  for dname, other_db in cluster.databases {
    if dname == db.name {
      for sname, existing_st in db.stores {
        match stx.staged_stores.get(sname) {
          Some(new_st) => projected_usage = projected_usage + new_st.byte_usage()
          None => projected_usage = projected_usage + existing_st.byte_usage()
        }
      }
    } else if !other_db.storage_lost {
      for _, ost in other_db.stores {
        projected_usage = projected_usage + ost.byte_usage()
      }
    }
  }
  if projected_usage > cluster.quota_limit_bytes {
    cluster.record_event(
      stx.client_id,
      "quota_error",
      "projected=" +
      projected_usage.to_string() +
      ">limit=" +
      cluster.quota_limit_bytes.to_string(),
    )
    (stx.on_done)(Err(QuotaExceeded("projected storage usage exceeds quota")))
    return
  }
  // Atomic commit of all touched stores + durable revision
  for sname, new_st in stx.staged_stores {
    db.stores.set(sname, new_st)
  }
  db.revision = next_rev
  (stx.on_commit_update)(next_rev)
  cluster.record_event(
    stx.client_id,
    "tx_commit",
    db.name +
    "@" +
    next_rev.epoch.to_string() +
    ":" +
    next_rev.revision.to_string(),
  )
  // Publish advisory BroadcastChannel notice immediately at commit (BEFORE post-commit Blob readback!)
  publish_mock_broadcast(
    cluster,
    db,
    stx.client_id,
    next_rev,
    stx.plan.stores,
  )
  // Post-commit Blob materialization strictly AFTER commit & revision publication
  if stx.pending_blobs.length() > 0 {
    match
      cluster.take_fault(fn(f) {
        match f {
          BlobReadbackFailed(_) => true
          _ => false
        }
      }) {
      Some(BlobReadbackFailed(reason)) => {
        cluster.record_event(
          stx.client_id,
          "blob_readback_failed",
          db.name + "@" + next_rev.epoch.to_string() + ":" + next_rev.revision.to_string(),
        )
        (stx.on_done)(
          Err(CommitReadbackFailed(committed_revision=next_rev, reason~)),
        )
        return
      }
      _ => ()
    }
  }
  let materialized = mock_materialize_results(
    stx.adapter_id,
    stx.tx_token,
    stx.results,
    stx.pending_blobs,
  )
  (stx.on_done)(Ok({ results: materialized, revision: next_rev, committed: true }))
}

// ============================================================================
// `IndexedDbPort` Trait Implementation for `MockIndexedDbPort`
// ============================================================================

///|
pub impl IndexedDbPort for MockIndexedDbPort with open(
  self,
  schema,
  on_state,
  on_done,
) {
  match validate_schema(schema) {
    Err(e) => {
      on_done(Err(e))
      return @web.AbortHandle::noop()
    }
    Ok(_) => ()
  }
  if self.conn_id > 0 {
    IndexedDbPort::close(self)
  }
  self.closing = false
  let db = self.cluster.get_or_create_db(schema.db_name)
  self.cluster.record_event(
    self.client_id,
    "open_start",
    schema.db_name + ":v" + schema.version.to_string(),
  )
  let on_attach = fn(cid : Int, s : IdbSchema, rev : RevisionToken) {
    self.conn_id = cid
    self.schema = Some(s)
    self.current_rev = rev
    self.last_notice_rev = rev
    self.closing = false
    for c in db.open_conns {
      if c.conn_id == cid {
        c.hold_on_versionchange = self.hold_on_versionchange
      }
    }
  }

  // Handle version upgrade against active connections (`SWB2-024`)
  let forced_blocked = match
    self.cluster.take_fault(fn(f) {
      match f {
        BlockedOpen => true
        _ => false
      }
    }) {
    Some(_) => true
    None => false
  }
  let auto_cancel_blocked = match
    self.cluster.take_fault(fn(f) {
      match f {
        CancelWhileBlocked => true
        _ => false
      }
    }) {
    Some(_) => true
    None => false
  }
  let late_after_cancel = match
    self.cluster.take_fault(fn(f) {
      match f {
        LateOpenAfterCancel => true
        _ => false
      }
    }) {
    Some(_) => true
    None => false
  }

  if schema.version > db.version && (count_active_conns(db) > 0 || forced_blocked) {
    let mut still_holding = forced_blocked
    for c in db.open_conns {
      if !c.closed {
        self.cluster.record_event(
          c.client_id,
          "versionchange",
          schema.db_name +
          ":" +
          db.version.to_string() +
          "->" +
          schema.version.to_string(),
        )
        (c.on_state)(
          OpenVersionChange(
            old_version=db.version,
            new_version=Some(schema.version),
          ),
        )
        if c.hold_on_versionchange {
          still_holding = true
        } else {
          c.closed = true
          (c.on_force_close)()
        }
      }
    }
    if still_holding {
      let pending : MockPendingOpen = {
        client_id: self.client_id,
        schema,
        on_state,
        on_done,
        on_attach,
        cancelled: false,
        settled: false,
      }
      db.pending_opens.push(pending)
      self.cluster.record_event(
        self.client_id,
        "open_blocked",
        schema.db_name +
        ":cur=" +
        db.version.to_string() +
        ",req=" +
        schema.version.to_string(),
      )
      on_state(
        OpenBlocked(
          current_version=db.version,
          requested_version=schema.version,
        ),
      )
      let cancel_handle = @web.AbortHandle::new(fn() {
        if !pending.cancelled {
          pending.cancelled = true
          if !pending.settled {
            pending.settled = true
            self.cluster.record_event(
              self.client_id,
              "open_cancelled",
              schema.db_name + ":v" + schema.version.to_string(),
            )
            on_done(Err(Cancelled))
          }
          if late_after_cancel {
            self.cluster.record_event(
              self.client_id,
              "late_open_closed_after_cancel",
              schema.db_name + ":v" + schema.version.to_string(),
            )
          }
        }
      })
      if auto_cancel_blocked {
        cancel_handle.abort()
      }
      return cancel_handle
    }
  }

  // Upgrade or normal open executes immediately
  execute_mock_open_now(
    self.cluster,
    db,
    self.client_id,
    schema,
    on_state,
    on_attach,
    on_done,
  )
  // Bind force_close callback on the newly opened connection
  for c in db.open_conns {
    if c.conn_id == self.conn_id {
      let updated_conn : MockOpenConn = {
        conn_id: c.conn_id,
        client_id: c.client_id,
        hold_on_versionchange: self.hold_on_versionchange,
        closed: c.closed,
        on_state: c.on_state,
        on_force_close: fn() {
          self.closing = true
          self.conn_id = 0
        },
      }
      for i = 0; i < db.open_conns.length(); i = i + 1 {
        if db.open_conns[i].conn_id == self.conn_id {
          db.open_conns[i] = updated_conn
        }
      }
      break
    }
  }
  @web.AbortHandle::noop()
}

///|
pub impl IndexedDbPort for MockIndexedDbPort with close(self) {
  let cid = self.conn_id
  self.closing = true
  self.conn_id = 0
  match self.schema {
    Some(s) =>
      match self.cluster.databases.get(s.db_name) {
        Some(db) => {
          for c in db.open_conns {
            if c.conn_id == cid {
              c.closed = true
            }
          }
          self.cluster.record_event(self.client_id, "close", s.db_name)
          try_resume_pending_opens(self.cluster, db)
        }
        None => ()
      }
    None => ()
  }
}

///|
pub impl IndexedDbPort for MockIndexedDbPort with run_tx(self, plan, on_done) {
  let schema = match self.schema {
    None => {
      on_done(Err(StorageLost("database is not open")))
      return @web.AbortHandle::noop()
    }
    Some(s) => s
  }
  let db = match self.cluster.databases.get(schema.db_name) {
    None => {
      on_done(Err(StorageLost("database not found")))
      return @web.AbortHandle::noop()
    }
    Some(d) => d
  }
  // Check UnexpectedClose fault
  match
    self.cluster.take_fault(fn(f) {
      match f {
        UnexpectedClose(_) => true
        _ => false
      }
    }) {
    Some(UnexpectedClose(reason)) => {
      self.closing = true
      self.conn_id = 0
      self.cluster.record_event(self.client_id, "unexpected_close", reason)
      on_done(Err(StorageLost(reason)))
      return @web.AbortHandle::noop()
    }
    _ => ()
  }
  if self.closing || self.conn_id <= 0 || db.storage_lost {
    on_done(Err(StorageLost("database connection closed or evicted")))
    return @web.AbortHandle::noop()
  }
  // Validate connection not closed via versionchange
  let mut active_conn = false
  for c in db.open_conns {
    if c.conn_id == self.conn_id && !c.closed {
      active_conn = true
      break
    }
  }
  if !active_conn {
    self.conn_id = 0
    on_done(Err(StorageLost("connection superseded by versionchange")))
    return @web.AbortHandle::noop()
  }
  // Static plan validation strictly before opening transaction
  match validate_tx_plan(schema, plan) {
    Err(e) => {
      on_done(Err(e))
      return @web.AbortHandle::noop()
    }
    Ok(_) => ()
  }
  self.cluster.record_event(
    self.client_id,
    "tx_begin",
    schema.db_name + ":" + (if plan.mode == ReadWrite { "rw" } else { "ro" }),
  )
  // Check expected_revision upfront (also re-checked at commit if deferred)
  match plan.expected_revision {
    Some(exp) =>
      if exp != db.revision {
        self.cluster.record_event(
          self.client_id,
          "tx_abort",
          "revision_conflict",
        )
        on_done(Err(RevisionConflict(expected=exp, actual=db.revision)))
        return @web.AbortHandle::noop()
      }
    None => ()
  }

  // Clone ONLY the declared scope stores into transaction-local snapshot
  let staged : Map[String, MockStore] = Map([])
  for sname in plan.stores {
    match db.stores.get(sname) {
      Some(st) => staged.set(sname, st.clone())
      None => {
        on_done(Err(TxAborted("missing declared store: " + sname)))
        return @web.AbortHandle::noop()
      }
    }
  }
  let cur_rev = db.revision
  let tx_token = alloc_mock_tx_token()
  let results : Array[TxStepResult] = []
  let pending_blobs : Array[(Int64, Int, Int, String, Bytes)] = []
  for step in plan.steps {
    match
      execute_mock_step(
        self.cluster,
        schema,
        plan,
        staged,
        cur_rev,
        self.adapter_id,
        tx_token,
        pending_blobs,
        step,
      ) {
      Ok(r) => results.push(r)
      Err(e) => {
        let kind = match e {
          QuotaExceeded(_) => "quota_error"
          _ => "tx_abort"
        }
        self.cluster.record_event(self.client_id, kind, schema.db_name)
        on_done(Err(e))
        return @web.AbortHandle::noop()
      }
    }
  }

  // ReadOnly transactions complete immediately with committed snapshot data
  if plan.mode == ReadOnly {
    if revision_compare(cur_rev, self.current_rev) > 0 {
      self.current_rev = cur_rev
    }
    self.cluster.record_event(
      self.client_id,
      "tx_commit",
      schema.db_name +
      ":ro@" +
      cur_rev.epoch.to_string() +
      ":" +
      cur_rev.revision.to_string(),
    )
    if pending_blobs.length() > 0 {
      match
        self.cluster.take_fault(fn(f) {
          match f {
            BlobReadbackFailed(_) => true
            _ => false
          }
        }) {
        Some(BlobReadbackFailed(reason)) => {
          self.cluster.record_event(
            self.client_id,
            "blob_readback_failed",
            schema.db_name + ":ro",
          )
          on_done(
            Err(CommitReadbackFailed(committed_revision=cur_rev, reason~)),
          )
          return @web.AbortHandle::noop()
        }
        _ => ()
      }
    }
    let materialized = mock_materialize_results(
      self.adapter_id,
      tx_token,
      results,
      pending_blobs,
    )
    on_done(Ok({ results: materialized, revision: cur_rev, committed: true }))
    return @web.AbortHandle::noop()
  }

  // ReadWrite transaction: either stage for deferred commit or commit immediately
  let tid = self.cluster.next_tx_id
  self.cluster.next_tx_id += 1
  let stx : MockStagedTx = {
    adapter_id: self.adapter_id,
    client_id: self.client_id,
    tx_token,
    plan,
    staged_stores: staged,
    results,
    pending_blobs,
    on_done,
    on_commit_update: fn(new_rev) {
      self.current_rev = new_rev
      if revision_compare(new_rev, self.last_notice_rev) > 0 {
        self.last_notice_rev = new_rev
      }
    },
    cancelled: false,
    settled: false,
  }
  if self.defer_commits {
    db.staged_txs.push(stx)
    self.cluster.record_event(
      self.client_id,
      "tx_staged",
      schema.db_name + "#" + tid.to_string(),
    )
    return @web.AbortHandle::new(fn() {
      if !stx.settled && !stx.cancelled {
        stx.cancelled = true
        stx.settled = true
        self.cluster.record_event(
          self.client_id,
          "tx_abort",
          "cancelled#" + tid.to_string(),
        )
        on_done(Err(Cancelled))
      }
    })
  }
  commit_mock_staged_tx(self.cluster, db, stx)
  @web.AbortHandle::noop()
}

///|
pub impl IndexedDbPort for MockIndexedDbPort with read_range(
  self,
  query,
  on_done,
) {
  let plan = TxPlan::new([query.store], ReadOnly, [ReadRange(query)])
  IndexedDbPort::run_tx(self, plan, fn(res) {
    match res {
      Err(e) => on_done(Err(e))
      Ok(outcome) =>
        if outcome.results.length() > 0 {
          match outcome.results[0] {
            RangeResult(page) => {
              self.cluster.record_event(
                self.client_id,
                "range_read",
                query.store + ":count=" + page.records.length().to_string(),
              )
              on_done(Ok(page))
            }
            _ => on_done(Err(TxAborted("unexpected range result")))
          }
        } else {
          on_done(Err(TxAborted("missing range result")))
        }
    }
  })
}

///|
pub impl IndexedDbPort for MockIndexedDbPort with storage_estimate(
  self,
  on_done,
) {
  match
    self.cluster.take_fault(fn(f) {
      match f {
        EstimateUnavailable(_) => true
        _ => false
      }
    }) {
    Some(EstimateUnavailable(msg)) => {
      self.cluster.record_event(self.client_id, "estimate_unavailable", msg)
      on_done(EstimateUnavailable(msg))
      return @web.AbortHandle::noop()
    }
    _ => ()
  }
  match self.cluster.estimate_override {
    Some(ov) => on_done(ov)
    None => {
      let usage = self.cluster.total_usage_bytes()
      let quota = self.cluster.quota_limit_bytes
      on_done(EstimateAvailable(usage_bytes=usage, quota_bytes=quota))
    }
  }
  @web.AbortHandle::noop()
}

///|
pub impl IndexedDbPort for MockIndexedDbPort with request_persistence(
  self,
  on_done,
) {
  match
    self.cluster.take_fault(fn(f) {
      match f {
        PersistenceDenied | PersistenceUnavailable(_) => true
        _ => false
      }
    }) {
    Some(PersistenceDenied) => {
      self.cluster.record_event(self.client_id, "persistence_denied", "injected")
      on_done(PersistenceDenied)
      return @web.AbortHandle::noop()
    }
    Some(PersistenceUnavailable(msg)) => {
      self.cluster.record_event(self.client_id, "persistence_unavailable", msg)
      on_done(PersistenceUnavailable(msg))
      return @web.AbortHandle::noop()
    }
    _ => ()
  }
  on_done(self.cluster.persistence_outcome)
  @web.AbortHandle::noop()
}

///|
fn grant_next_lock_waiter(
  cluster : MockIdbCluster,
  name : String,
  state : MockLockState,
) -> Unit {
  while state.waiters.length() > 0 {
    let waiter = state.waiters.remove(0)
    if waiter.cancelled {
      continue
    }
    state.held = true
    cluster.record_event(waiter.client_id, "lock_acquired", name)
    let released : Ref[Bool] = { val: false }
    let release = fn() {
      if released.val {
        return
      }
      released.val = true
      state.held = false
      cluster.record_event(waiter.client_id, "lock_released", name)
      (waiter.on_done)(Ok(()))
      grant_next_lock_waiter(cluster, name, state)
    }
    (waiter.work)(release)
    return
  }
}

///|
pub impl IndexedDbPort for MockIndexedDbPort with with_exclusive_lock(
  self,
  name,
  work,
  on_done,
) {
  match
    self.cluster.take_fault(fn(f) {
      match f {
        LockUnavailable(_) => true
        _ => false
      }
    }) {
    Some(LockUnavailable(msg)) => {
      self.cluster.record_event(self.client_id, "lock_unavailable", name)
      on_done(Err(LockUnavailable(msg)))
      return @web.AbortHandle::noop()
    }
    _ => ()
  }
  if !self.cluster.locks_available {
    self.cluster.record_event(self.client_id, "lock_unavailable", name)
    on_done(Err(LockUnavailable("Web Locks unavailable in mock host")))
    return @web.AbortHandle::noop()
  }
  let state = match self.cluster.locks.get(name) {
    Some(s) => s
    None => {
      let s : MockLockState = { held: false, waiters: [] }
      self.cluster.locks.set(name, s)
      s
    }
  }
  if !state.held {
    state.held = true
    self.cluster.record_event(self.client_id, "lock_acquired", name)
    let released : Ref[Bool] = { val: false }
    let release = fn() {
      if released.val {
        return
      }
      released.val = true
      state.held = false
      self.cluster.record_event(self.client_id, "lock_released", name)
      on_done(Ok(()))
      grant_next_lock_waiter(self.cluster, name, state)
    }
    work(release)
    return @web.AbortHandle::noop()
  }
  // Contended lock -> queue waiter until current holder releases
  let waiter : MockLockWaiter = {
    client_id: self.client_id,
    work,
    on_done,
    cancelled: false,
  }
  state.waiters.push(waiter)
  self.cluster.record_event(self.client_id, "lock_queued", name)
  @web.AbortHandle::new(fn() {
    if !waiter.cancelled {
      waiter.cancelled = true
      self.cluster.record_event(self.client_id, "lock_cancelled", name)
      on_done(Err(Cancelled))
    }
  })
}

///|
pub impl IndexedDbPort for MockIndexedDbPort with subscribe_revisions(
  self,
  on_notice,
) {
  let schema = match self.schema {
    None => return @web.AbortHandle::noop()
    Some(s) => s
  }
  let db = self.cluster.get_or_create_db(schema.db_name)
  let sub : MockRevisionSub = {
    client_id: self.client_id,
    active: true,
    on_notice: fn(notice) {
      if notice.db_name != schema.db_name || notice.sender_id == self.client_id {
        return
      }
      // Deduplicate duplicate or older notices monotonically (`SWB2-028`)
      if revision_compare(notice.revision, self.last_notice_rev) <= 0 {
        self.cluster.record_event(
          self.client_id,
          "notice_ignored_stale",
          notice.revision.epoch.to_string() +
          ":" +
          notice.revision.revision.to_string(),
        )
        return
      }
      self.last_notice_rev = notice.revision
      on_notice(notice)
    },
  }
  db.subscribers.push(sub)
  @web.AbortHandle::new(fn() { sub.active = false })
}

///|
pub impl IndexedDbPort for MockIndexedDbPort with reconcile_revision(
  self,
  on_done,
) {
  let schema = match self.schema {
    None => {
      on_done(Err(StorageLost("database is not open")))
      return @web.AbortHandle::noop()
    }
    Some(s) => s
  }
  let db = match self.cluster.databases.get(schema.db_name) {
    None => {
      on_done(Err(StorageLost("database missing")))
      return @web.AbortHandle::noop()
    }
    Some(d) => d
  }
  if db.storage_lost {
    on_done(Err(StorageLost("origin storage was evicted")))
    return @web.AbortHandle::noop()
  }
  let prev = self.current_rev
  let cur = db.revision
  let changed = cur != prev
  self.current_rev = cur
  if revision_compare(cur, self.last_notice_rev) > 0 {
    self.last_notice_rev = cur
  }
  self.cluster.record_event(
    self.client_id,
    "reconcile",
    prev.epoch.to_string() +
    ":" +
    prev.revision.to_string() +
    "->" +
    cur.epoch.to_string() +
    ":" +
    cur.revision.to_string(),
  )
  on_done(Ok({ previous: prev, current: cur, changed, lost_storage: false }))
  @web.AbortHandle::noop()
}

///|
pub impl IndexedDbPort for MockIndexedDbPort with export_backup(self, on_done) {
  let schema = match self.schema {
    None => {
      on_done(Err(StorageLost("database is not open")))
      return @web.AbortHandle::noop()
    }
    Some(s) => s
  }
  let store_names : Array[String] = []
  for st in schema.stores {
    store_names.push(st.name)
  }
  let sorted_names = sort_strings_lexical(store_names)
  let steps : Array[TxStep] = []
  for name in sorted_names {
    steps.push(
      ReadRange({
        store: name,
        index: None,
        range: Unbounded,
        direction: Next,
        limit: default_max_backup_records + 1,
        continuation: None,
      }),
    )
  }
  let plan = TxPlan::new(sorted_names, ReadOnly, steps)
  IndexedDbPort::run_tx(self, plan, fn(res) {
    match res {
      Err(e) => on_done(Err(e))
      Ok(outcome) => {
        let snapshots : Array[BackupStoreSnapshot] = []
        let mut total_recs = 0
        for i = 0; i < sorted_names.length(); i = i + 1 {
          let sname = sorted_names[i]
          let recs : Array[BackupRecord] = []
          if i < outcome.results.length() {
            match outcome.results[i] {
              RangeResult(page) =>
                for row in page.records {
                  total_recs += 1
                  if total_recs > default_max_backup_records {
                    on_done(
                      Err(
                        QuotaExceeded(
                          "backup export exceeds maximum record count",
                        ),
                      ),
                    )
                    return
                  }
                  recs.push({ key: row.primary_key, value: row.value })
                }
              _ => ()
            }
          }
          snapshots.push({ name: sname, records: recs })
        }
        match
          encode_backup_envelope_bounded(
            schema.db_name,
            schema.version,
            outcome.revision,
            snapshots,
          ) {
          Err(e) => on_done(Err(e))
          Ok(exported) => {
            self.cluster.record_event(
              self.client_id,
              "backup_export",
              schema.db_name + ":" + total_recs.to_string(),
            )
            on_done(Ok(exported))
          }
        }
      }
    }
  })
}

///|
pub impl IndexedDbPort for MockIndexedDbPort with import_backup(
  self,
  raw_backup,
  expected_rev,
  on_done,
) {
  let schema = match self.schema {
    None => {
      on_done(Err(StorageLost("database is not open")))
      return @web.AbortHandle::noop()
    }
    Some(s) => s
  }
  // Strictly BEFORE opening any restore transaction: decode, verify SHA-256, and check schema!
  let envelope = match decode_and_verify_backup(raw_backup) {
    Err(e) => {
      self.cluster.record_event(self.client_id, "backup_rejected", "decode")
      on_done(Err(e))
      return @web.AbortHandle::noop()
    }
    Ok(env) => env
  }
  match validate_backup_for_schema(schema, envelope) {
    Err(e) => {
      self.cluster.record_event(self.client_id, "backup_rejected", "schema")
      on_done(Err(e))
      return @web.AbortHandle::noop()
    }
    Ok(_) => ()
  }
  let store_names : Array[String] = []
  for st in schema.stores {
    store_names.push(st.name)
  }
  let sorted_names = sort_strings_lexical(store_names)
  let steps : Array[TxStep] = []
  for name in sorted_names {
    steps.push(Clear(store=name))
  }
  let mut restored_records = 0
  for snap in envelope.stores {
    for rec in snap.records {
      steps.push(Put(store=snap.name, key=rec.key, value=rec.value))
      restored_records += 1
    }
  }
  let plan = TxPlan::new(
    sorted_names,
    ReadWrite,
    steps,
    expected_revision=Some(expected_rev),
  )
  IndexedDbPort::run_tx(self, plan, fn(res) {
    match res {
      Err(e) => {
        self.cluster.record_event(self.client_id, "backup_restore_failed", schema.db_name)
        on_done(Err(e))
      }
      Ok(outcome) => {
        self.cluster.record_event(
          self.client_id,
          "backup_restore",
          schema.db_name + ":" + restored_records.to_string(),
        )
        on_done(
          Ok({
            restored_stores: envelope.stores.length(),
            restored_records,
            previous_revision: expected_rev,
            new_revision: outcome.revision,
            backup_sha256: envelope.payload_sha256,
          }),
        )
      }
    }
  })
}
