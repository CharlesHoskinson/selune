///|
/// Wasm-GC target `BrowserWorkerPort` and `DedicatedWorkerGlobalScope` adapters
/// (`SWB3-048`..`SWB3-057`, staged via `StagingArena` with byte-identical `.mbti`).

///|
pub struct BrowserWorkerPort {
  priv arena : @arena.StagingArena
  priv mut inst_id : Int
  priv mut bootstrapped : Bool
  priv mut disposed : Bool
  priv clock_ms : Int64
}

///|
pub fn BrowserWorkerPort::new_headless(
  arena : @arena.StagingArena,
) -> BrowserWorkerPort {
  { arena, inst_id: 0, bootstrapped: false, disposed: false, clock_ms: 0L }
}

///|
pub fn BrowserWorkerPort::bootstrap(
  self : BrowserWorkerPort,
  inst_id : Int,
) -> Unit {
  if !self.disposed && inst_id > 0 {
    self.inst_id = inst_id
    self.bootstrapped = true
  }
}

///|
pub fn BrowserWorkerPort::is_live(self : BrowserWorkerPort) -> Bool {
  self.bootstrapped && self.inst_id > 0 && !self.disposed && !self.arena.is_disposed()
}

///|
pub fn BrowserWorkerPort::dispose_port(self : BrowserWorkerPort) -> Unit {
  self.disposed = true
  self.bootstrapped = false
}

///|
pub impl WorkerPort for BrowserWorkerPort with spawn(self, cfg) {
  if self.disposed || self.arena.is_disposed() {
    return Err(WorkerUnavailable("worker port disposed"))
  }
  if !self.bootstrapped {
    return Err(WorkerUnavailable("NotBootstrapped"))
  }
  match validate_module_config(cfg) {
    Err(err) => return Err(err)
    Ok(_) => ()
  }
  let url_bytes = ascii_bytes_of_string(cfg.pinned_url)
  match self.arena.write_bytes(@arena.ARENA_BULK_OFFSET, url_bytes) {
    Err(_) => return Err(WorkerUnavailable("arena write failed"))
    Ok(_) => ()
  }
  Err(WorkerUnavailable("wasm-gc ABI v3 worker bridge not attached"))
}

///|
pub impl WorkerPort for BrowserWorkerPort with post_request(
  self,
  _worker_gen,
  tag,
  transfer,
) {
  let _ = match transfer {
    Some(tb) =>
      match tb.take_transfer() {
        Ok(b) => Some(b)
        Err(err) => return Err(err)
      }
    None => None
  }
  if self.disposed || self.arena.is_disposed() {
    return Err(WorkerUnavailable("worker port disposed"))
  }
  if !self.bootstrapped {
    return Err(WorkerUnavailable("NotBootstrapped"))
  }
  let frame = encode_wire_request(tag)
  match self.arena.write_bytes(@arena.ARENA_BULK_OFFSET, frame) {
    Err(_) => return Err(WorkerUnavailable("arena write failed"))
    Ok(_) => ()
  }
  Err(WorkerUnavailable("wasm-gc ABI v3 worker bridge not attached"))
}

///|
pub impl WorkerPort for BrowserWorkerPort with drain_messages(_self) {
  []
}

///|
pub impl WorkerPort for BrowserWorkerPort with terminate(_self, _worker_gen) {
  ()
}

///|
pub impl WorkerPort for BrowserWorkerPort with now_ms(self) {
  self.clock_ms
}

///|
pub fn worker_self_is_host_available() -> Bool {
  false
}

///|
pub fn worker_self_post_bytes(
  arena : @arena.StagingArena,
  inst_id : Int,
  bytes : Bytes,
) -> Result[Unit, WorkerError] {
  if arena.is_disposed() || inst_id <= 0 {
    return Err(WorkerUnavailable("NotBootstrapped"))
  }
  match arena.write_bytes(@arena.ARENA_BULK_OFFSET, bytes) {
    Err(_) => return Err(WorkerUnavailable("arena write failed"))
    Ok(_) => ()
  }
  Err(WorkerUnavailable("wasm-gc ABI v3 worker self bridge not attached"))
}

///|
pub fn worker_self_install_handler(
  inst_id : Int,
  _handler : (Bytes) -> Bytes?,
) -> Result[Unit, WorkerError] {
  if inst_id <= 0 {
    return Err(WorkerUnavailable("NotBootstrapped"))
  }
  Err(WorkerUnavailable("wasm-gc ABI v3 worker self bridge not attached"))
}
