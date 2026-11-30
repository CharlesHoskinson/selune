///|
/// Live browser `IndexedDbPort` adapter (`SWB2-024`–`SWB2-029`).
/// Delegates host effects to target-private hooks (`idb_js.mbt` on `js`;
/// typed `UnsupportedTarget` stubs in `idb_other.mbt` on `native`/`wasm`/`wasm-gc`)
/// while preserving byte-identical `.mbti` across all targets.

///|
let browser_idb_seq : Ref[Int] = { val: 0 }

///|
/// Generates a per-realm random default browser client ID (`SWB2-028`) so two
/// tabs never collide on `"idb-tab-1"` and suppress each other's broadcasts.
fn next_browser_client_id(prefix : String) -> String {
  browser_idb_seq.val = browser_idb_seq.val + 1
  prefix + idb_host_random_realm_id() + "-" + browser_idb_seq.val.to_string()
}

///|
/// Live browser IndexedDB port (`SWB2-024`–`SWB2-029`).
/// Preserves v1 `BrowserStorage` untouched; additive asynchronous port.
pub struct BrowserIndexedDb {
  priv adapter_id : Int64
  priv client_id : String
  priv revision_limit : Int
  priv mut conn_id : Int
  priv mut schema : IdbSchema?
  priv mut current_rev : RevisionToken
  priv mut last_notice_rev : RevisionToken
  priv mut closing : Bool
}

///|
/// Constructs a new `BrowserIndexedDb` handle (unopened until `open` succeeds).
pub fn BrowserIndexedDb::new(
  client_id? : String = "",
  revision_limit? : Int = default_revision_limit,
) -> BrowserIndexedDb {
  let cid = if client_id.length() > 0 {
    client_id
  } else {
    next_browser_client_id("idb-tab-")
  }
  let init_rev = RevisionToken::initial()
  {
    adapter_id: next_idb_adapter_id(),
    client_id: cid,
    revision_limit,
    conn_id: 0,
    schema: None,
    current_rev: init_rev,
    last_notice_rev: init_rev,
    closing: false,
  }
}

///|
/// Returns whether the live browser IndexedDB backend is available on this target.
pub fn BrowserIndexedDb::is_supported() -> Bool {
  idb_host_is_supported()
}

///|
/// Returns the stable client/tab sender identity used in advisory revision notices.
pub fn BrowserIndexedDb::client_id(self : BrowserIndexedDb) -> String {
  self.client_id
}

///|
/// Returns the last committed or reconciled `RevisionToken` observed by this handle.
pub fn BrowserIndexedDb::current_revision(
  self : BrowserIndexedDb,
) -> RevisionToken {
  self.current_rev
}

///|
/// Returns whether this handle currently holds an active open connection.
pub fn BrowserIndexedDb::is_open(self : BrowserIndexedDb) -> Bool {
  self.conn_id > 0 && !self.closing && !idb_host_is_closed(self.conn_id)
}

///|
pub impl IndexedDbPort for BrowserIndexedDb with open(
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
    idb_host_close(self.conn_id)
    self.conn_id = 0
  }
  self.closing = false
  let wrapped_state = fn(st : OpenState) {
    match st {
      OpenVersionChange(..) => {
        self.closing = true
        self.conn_id = 0
      }
      OpenBlocked(..) => ()
    }
    on_state(st)
  }
  let on_ok = fn(
    cid : Int,
    version : Int,
    rev : RevisionToken,
    upgraded_from : Int?,
  ) {
    self.conn_id = cid
    self.schema = Some(schema)
    self.current_rev = rev
    self.last_notice_rev = rev
    self.closing = false
    on_done(
      Ok({ db_name: schema.db_name, version, revision: rev, upgraded_from }),
    )
  }
  let on_err = fn(err : IdbError) { on_done(Err(err)) }
  idb_host_open(schema, self.revision_limit, wrapped_state, on_ok, on_err)
}

///|
pub impl IndexedDbPort for BrowserIndexedDb with close(self) {
  self.closing = true
  if self.conn_id > 0 {
    idb_host_close(self.conn_id)
    self.conn_id = 0
  }
}

///|
pub impl IndexedDbPort for BrowserIndexedDb with run_tx(self, plan, on_done) {
  if !idb_host_is_supported() {
    on_done(Err(UnsupportedTarget("BrowserIndexedDb requires js target")))
    return @web.AbortHandle::noop()
  }
  let schema = match self.schema {
    None => {
      on_done(Err(StorageLost("database is not open")))
      return @web.AbortHandle::noop()
    }
    Some(s) => s
  }
  if self.closing || self.conn_id <= 0 || idb_host_is_closed(self.conn_id) {
    self.conn_id = 0
    on_done(Err(StorageLost("database connection closed")))
    return @web.AbortHandle::noop()
  }
  match validate_tx_plan(schema, plan) {
    Err(e) => {
      on_done(Err(e))
      return @web.AbortHandle::noop()
    }
    Ok(_) => ()
  }
  let on_committed = fn(committed_rev : RevisionToken) {
    if revision_compare(committed_rev, self.current_rev) > 0 {
      self.current_rev = committed_rev
    }
    if revision_compare(committed_rev, self.last_notice_rev) > 0 {
      self.last_notice_rev = committed_rev
    }
  }
  let wrapped_done = fn(res : Result[TxOutcome, IdbError]) {
    match res {
      Ok(outcome) => {
        on_committed(outcome.revision)
        on_done(Ok(outcome))
      }
      Err(e) => {
        match e {
          CommitReadbackFailed(committed_revision~, ..) =>
            on_committed(committed_revision)
          _ => ()
        }
        on_done(Err(e))
      }
    }
  }
  idb_host_run_tx(
    self.conn_id,
    self.adapter_id,
    schema,
    self.client_id,
    self.revision_limit,
    plan,
    on_committed,
    wrapped_done,
  )
}

///|
pub impl IndexedDbPort for BrowserIndexedDb with read_range(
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
            RangeResult(page) => on_done(Ok(page))
            _ => on_done(Err(TxAborted("unexpected range query step result")))
          }
        } else {
          on_done(Err(TxAborted("missing range query result")))
        }
    }
  })
}

///|
pub impl IndexedDbPort for BrowserIndexedDb with storage_estimate(
  self,
  on_done,
) {
  ignore(self)
  idb_host_storage_estimate(on_done)
}

///|
pub impl IndexedDbPort for BrowserIndexedDb with request_persistence(
  self,
  on_done,
) {
  ignore(self)
  idb_host_request_persistence(on_done)
}

///|
pub impl IndexedDbPort for BrowserIndexedDb with with_exclusive_lock(
  self,
  name,
  work,
  on_done,
) {
  ignore(self)
  idb_host_with_exclusive_lock(name, work, on_done)
}

///|
pub impl IndexedDbPort for BrowserIndexedDb with subscribe_revisions(
  self,
  on_notice,
) {
  let db_name = match self.schema {
    Some(s) => s.db_name
    None => ""
  }
  if db_name.length() == 0 {
    return @web.AbortHandle::noop()
  }
  let filtered = fn(notice : RevisionNotice) {
    if notice.db_name != db_name || notice.sender_id == self.client_id {
      return
    }
    if revision_compare(notice.revision, self.last_notice_rev) <= 0 {
      return
    }
    self.last_notice_rev = notice.revision
    on_notice(notice)
  }
  idb_host_subscribe_revisions(db_name, self.client_id, filtered)
}

///|
pub impl IndexedDbPort for BrowserIndexedDb with reconcile_revision(
  self,
  on_done,
) {
  if !idb_host_is_supported() {
    on_done(Err(UnsupportedTarget("BrowserIndexedDb requires js target")))
    return @web.AbortHandle::noop()
  }
  if self.closing || self.conn_id <= 0 || idb_host_is_closed(self.conn_id) {
    self.conn_id = 0
    on_done(Err(StorageLost("database connection closed")))
    return @web.AbortHandle::noop()
  }
  let prev = self.current_rev
  idb_host_reconcile_revision(self.conn_id, fn(res) {
    match res {
      Err(e) => on_done(Err(e))
      Ok(cur) => {
        let changed = cur != prev
        self.current_rev = cur
        if revision_compare(cur, self.last_notice_rev) > 0 {
          self.last_notice_rev = cur
        }
        on_done(
          Ok({ previous: prev, current: cur, changed, lost_storage: false }),
        )
      }
    }
  })
}

///|
pub impl IndexedDbPort for BrowserIndexedDb with export_backup(self, on_done) {
  if !idb_host_is_supported() {
    on_done(Err(UnsupportedTarget("BrowserIndexedDb requires js target")))
    return @web.AbortHandle::noop()
  }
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
        // Serialization and SHA-256 run strictly OUTSIDE the completed ReadOnly transaction!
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
          Ok(exported) => on_done(Ok(exported))
          Err(e) => on_done(Err(e))
        }
      }
    }
  })
}

///|
pub impl IndexedDbPort for BrowserIndexedDb with import_backup(
  self,
  raw_backup,
  expected_rev,
  on_done,
) {
  if !idb_host_is_supported() {
    on_done(Err(UnsupportedTarget("BrowserIndexedDb requires js target")))
    return @web.AbortHandle::noop()
  }
  let schema = match self.schema {
    None => {
      on_done(Err(StorageLost("database is not open")))
      return @web.AbortHandle::noop()
    }
    Some(s) => s
  }
  // Validate format version, bounds, canonical ordering, SHA-256, and schema compatibility
  // STRICTLY BEFORE opening any IndexedDB transaction!
  let envelope = match decode_and_verify_backup(raw_backup) {
    Err(e) => {
      on_done(Err(e))
      return @web.AbortHandle::noop()
    }
    Ok(env) => env
  }
  match validate_backup_for_schema(schema, envelope) {
    Err(e) => {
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
      Err(e) => on_done(Err(e))
      Ok(outcome) =>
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
  })
}
