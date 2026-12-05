///|
/// Wasm-GC target `BrowserOpfsPort` staged through `StagingArena` (`SWB3-033`..`SWB3-045`).
/// Preserves byte-identical 3-target `.mbti` and safe headless `NotBootstrapped` default.

///|
pub struct BrowserOpfsPort {
  priv arena : @arena.StagingArena
  priv waiter_deadline_ms : Int64
  priv pre_commit_deadline_ms : Int64
  priv mut inst_id : Int
  priv mut bootstrapped : Bool
  priv mut disposed : Bool
}

///|
pub fn BrowserOpfsPort::new_headless(
  arena : @arena.StagingArena,
  waiter_deadline_ms? : Int64 = DEFAULT_WAITER_DEADLINE_MS,
  pre_commit_deadline_ms? : Int64 = DEFAULT_PRE_COMMIT_DEADLINE_MS,
) -> BrowserOpfsPort {
  {
    arena,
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
fn ascii_bytes_of_string(s : String) -> Bytes {
  let len = s.length()
  let arr : FixedArray[Byte] = FixedArray::make(len, b'\x00')
  for i = 0; i < len; i = i + 1 {
    arr[i] = (s.code_unit_at(i).to_int() & 0xFF).to_byte()
  }
  Bytes::from_array(arr)
}

///|
fn BrowserOpfsPort::stage_key(
  self : BrowserOpfsPort,
  key : String,
) -> Result[Int, OpfsError] {
  if self.disposed || self.arena.is_disposed() {
    return Err(IoFailure("opfs port disposed"))
  }
  if !self.bootstrapped {
    return Err(UnsupportedTarget("NotBootstrapped"))
  }
  let bytes = ascii_bytes_of_string(key)
  match self.arena.write_bytes(@arena.ARENA_BULK_OFFSET, bytes) {
    Err(_) => Err(IoFailure("staging arena write failed"))
    Ok(n) => Ok(n)
  }
}

///|
pub impl OpfsPort for BrowserOpfsPort with open_world(self, world_id, on_done) {
  match self.stage_key("opfs:" + world_id) {
    Err(e) => on_done(Err(e))
    Ok(_) =>
      on_done(Err(UnsupportedTarget("wasm-gc ABI v3 OPFS bridge not attached")))
  }
  @web.AbortHandle::noop()
}

///|
pub impl OpfsPort for BrowserOpfsPort with read_chunk(
  self,
  world_id,
  cx,
  cz,
  on_done,
) {
  let rc = region_of(cx, cz)
  match self.stage_key(canonical_lock_key(world_id, rc.rx, rc.rz)) {
    Err(e) => on_done(Err(e))
    Ok(_) =>
      on_done(Err(UnsupportedTarget("wasm-gc ABI v3 OPFS bridge not attached")))
  }
  @web.AbortHandle::noop()
}

///|
pub impl OpfsPort for BrowserOpfsPort with write_chunk(
  self,
  world_id,
  cx,
  cz,
  _revision,
  payload,
  on_done,
) {
  let rc = region_of(cx, cz)
  match self.stage_key(canonical_lock_key(world_id, rc.rx, rc.rz)) {
    Err(e) => on_done(Failed(e))
    Ok(_) =>
      match self.arena.write_bytes(@arena.ARENA_BULK_OFFSET, payload) {
        Err(_) => on_done(Failed(IoFailure("staging arena payload overflow")))
        Ok(_) =>
          on_done(
            Failed(
              UnsupportedTarget("wasm-gc ABI v3 OPFS bridge not attached"),
            ),
          )
      }
  }
  @web.AbortHandle::noop()
}

///|
pub impl OpfsPort for BrowserOpfsPort with load_region(
  self,
  world_id,
  rx,
  rz,
  on_done,
) {
  match self.stage_key(canonical_lock_key(world_id, rx, rz)) {
    Err(e) => on_done(Err(e))
    Ok(_) =>
      on_done(Err(UnsupportedTarget("wasm-gc ABI v3 OPFS bridge not attached")))
  }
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
