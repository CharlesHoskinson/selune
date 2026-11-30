///|
/// Target-private IndexedDB host stubs for `native`, `wasm`, and `wasm-gc`.
/// All declarations are package-private so `pkg.generated.mbti` remains
/// byte-for-byte identical across `native`, `js`, and `wasm-gc`.

///|
fn idb_host_is_supported() -> Bool {
  false
}

///|
fn idb_host_random_realm_id() -> String {
  "nonjs"
}

///|
fn idb_host_open(
  _schema : IdbSchema,
  _revision_limit : Int,
  _on_state : (OpenState) -> Unit,
  _on_ok : (Int, Int, RevisionToken, Int?) -> Unit,
  on_err : (IdbError) -> Unit,
) -> @web.AbortHandle {
  on_err(UnsupportedTarget("BrowserIndexedDb requires js target"))
  @web.AbortHandle::noop()
}

///|
fn idb_host_close(_conn_id : Int) -> Unit {
  ()
}

///|
fn idb_host_is_closed(_conn_id : Int) -> Bool {
  true
}

///|
fn idb_host_run_tx(
  _conn_id : Int,
  _adapter_id : Int64,
  _schema : IdbSchema,
  _sender_id : String,
  _revision_limit : Int,
  _plan : TxPlan,
  _on_committed : (RevisionToken) -> Unit,
  on_done : (Result[TxOutcome, IdbError]) -> Unit,
) -> @web.AbortHandle {
  on_done(Err(UnsupportedTarget("BrowserIndexedDb requires js target")))
  @web.AbortHandle::noop()
}

///|
fn idb_host_reconcile_revision(
  _conn_id : Int,
  on_done : (Result[RevisionToken, IdbError]) -> Unit,
) -> @web.AbortHandle {
  on_done(Err(UnsupportedTarget("BrowserIndexedDb requires js target")))
  @web.AbortHandle::noop()
}

///|
fn idb_host_storage_estimate(
  on_done : (StorageEstimateOutcome) -> Unit,
) -> @web.AbortHandle {
  on_done(EstimateUnavailable("StorageManager requires browser js target"))
  @web.AbortHandle::noop()
}

///|
fn idb_host_request_persistence(
  on_done : (PersistenceOutcome) -> Unit,
) -> @web.AbortHandle {
  on_done(PersistenceUnavailable("StorageManager requires browser js target"))
  @web.AbortHandle::noop()
}

///|
fn idb_host_with_exclusive_lock(
  _name : String,
  _work : (() -> Unit) -> Unit,
  on_done : (Result[Unit, IdbError]) -> Unit,
) -> @web.AbortHandle {
  on_done(Err(LockUnavailable("Web Locks require browser js target")))
  @web.AbortHandle::noop()
}

///|
fn idb_host_subscribe_revisions(
  _db_name : String,
  _sender_id : String,
  _on_notice : (RevisionNotice) -> Unit,
) -> @web.AbortHandle {
  @web.AbortHandle::noop()
}
