///|
/// Native / Wasm headless `BrowserOpfsPort` stub preserving byte-identical
/// 3-target `.mbti` (`SWB3-033`..`SWB3-045`).

///|
pub struct BrowserOpfsPort {
  priv arena : @arena.StagingArena
  priv app_namespace : String
  priv waiter_deadline_ms : Int64
  priv pre_commit_deadline_ms : Int64
  priv mut inst_id : Int
  priv mut bootstrapped : Bool
  priv mut disposed : Bool
}

///|
pub fn BrowserOpfsPort::new_headless(
  arena : @arena.StagingArena,
  app_namespace? : String = DEFAULT_APP_NAMESPACE,
  waiter_deadline_ms? : Int64 = DEFAULT_WAITER_DEADLINE_MS,
  pre_commit_deadline_ms? : Int64 = DEFAULT_PRE_COMMIT_DEADLINE_MS,
) -> BrowserOpfsPort {
  {
    arena,
    app_namespace,
    waiter_deadline_ms,
    pre_commit_deadline_ms,
    inst_id: 0,
    bootstrapped: false,
    disposed: false,
  }
}

///|
pub fn BrowserOpfsPort::bootstrap(self : BrowserOpfsPort, inst_id : Int) -> Unit {
  if !self.disposed && inst_id > 0 {
    self.inst_id = inst_id
    self.bootstrapped = true
  }
}

///|
pub fn BrowserOpfsPort::attach_v3_bridge(
  self : BrowserOpfsPort,
  inst_id : Int,
) -> Unit {
  self.bootstrap(inst_id)
}

///|
pub fn BrowserOpfsPort::is_live(self : BrowserOpfsPort) -> Bool {
  self.bootstrapped &&
  self.inst_id > 0 &&
  !self.disposed &&
  !self.arena.is_disposed()
}

///|
pub fn BrowserOpfsPort::dispose_port(self : BrowserOpfsPort) -> Unit {
  self.disposed = true
  self.bootstrapped = false
}

///|
pub fn BrowserOpfsPort::app_namespace(self : BrowserOpfsPort) -> String {
  self.app_namespace
}

///|
pub fn BrowserOpfsPort::waiter_deadline_ms(self : BrowserOpfsPort) -> Int64 {
  self.waiter_deadline_ms
}

///|
pub fn BrowserOpfsPort::pre_commit_deadline_ms(
  self : BrowserOpfsPort,
) -> Int64 {
  self.pre_commit_deadline_ms
}

///|
pub fn BrowserOpfsPort::whole_region_quarantined(
  _self : BrowserOpfsPort,
  _world_id : String,
) -> Array[WholeRegionQuarantine] {
  []
}

///|
fn BrowserOpfsPort::unavailable_err(self : BrowserOpfsPort) -> OpfsError {
  if self.disposed || self.arena.is_disposed() {
    IoFailure("opfs port disposed")
  } else if !self.bootstrapped {
    UnsupportedTarget("NotBootstrapped")
  } else {
    UnsupportedTarget("OPFS host bindings unavailable on non-browser target")
  }
}

///|
pub impl OpfsPort for BrowserOpfsPort with open_world(self, _world_id, on_done) {
  on_done(Err(self.unavailable_err()))
  @web.AbortHandle::noop()
}

///|
pub impl OpfsPort for BrowserOpfsPort with read_chunk(
  self,
  _world_id,
  _cx,
  _cz,
  on_done,
) {
  on_done(Err(self.unavailable_err()))
  @web.AbortHandle::noop()
}

///|
pub impl OpfsPort for BrowserOpfsPort with write_chunk(
  self,
  _world_id,
  _cx,
  _cz,
  _revision,
  _payload,
  on_done,
) {
  on_done(Failed(self.unavailable_err()))
  @web.AbortHandle::noop()
}

///|
pub impl OpfsPort for BrowserOpfsPort with load_region(
  self,
  _world_id,
  _rx,
  _rz,
  on_done,
) {
  on_done(Err(self.unavailable_err()))
  @web.AbortHandle::noop()
}

///|
pub impl OpfsPort for BrowserOpfsPort with quarantined(_self, _world_id) {
  []
}

///|
pub impl OpfsPort for BrowserOpfsPort with close(self) {
  self.dispose_port()
}

///|
pub fn BrowserOpfsPort::open_world(
  self : BrowserOpfsPort,
  world_id : String,
  on_done : (Result[StorageAuthority, OpfsError]) -> Unit,
) -> @web.AbortHandle {
  OpfsPort::open_world(self, world_id, on_done)
}

///|
pub fn BrowserOpfsPort::read_chunk(
  self : BrowserOpfsPort,
  world_id : String,
  cx : Int,
  cz : Int,
  on_done : (Result[ChunkReadOutcome, OpfsError]) -> Unit,
) -> @web.AbortHandle {
  OpfsPort::read_chunk(self, world_id, cx, cz, on_done)
}

///|
pub fn BrowserOpfsPort::write_chunk(
  self : BrowserOpfsPort,
  world_id : String,
  cx : Int,
  cz : Int,
  revision : UInt64,
  payload : Bytes,
  on_done : (ChunkWriteOutcome) -> Unit,
) -> @web.AbortHandle {
  OpfsPort::write_chunk(self, world_id, cx, cz, revision, payload, on_done)
}

///|
pub fn BrowserOpfsPort::load_region(
  self : BrowserOpfsPort,
  world_id : String,
  rx : Int,
  rz : Int,
  on_done : (Result[DecodedRegion, OpfsError]) -> Unit,
) -> @web.AbortHandle {
  OpfsPort::load_region(self, world_id, rx, rz, on_done)
}

///|
pub fn BrowserOpfsPort::quarantined(
  self : BrowserOpfsPort,
  world_id : String,
) -> Array[QuarantinedSlot] {
  OpfsPort::quarantined(self, world_id)
}

///|
pub fn BrowserOpfsPort::close(self : BrowserOpfsPort) -> Unit {
  OpfsPort::close(self)
}
