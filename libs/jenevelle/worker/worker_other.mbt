///|
/// Native/wasm headless `BrowserWorkerPort` and `DedicatedWorkerGlobalScope`
/// adapters (`SWB3-048`..`SWB3-057`, byte-identical `.mbti` across targets).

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
    Err(err) => Err(err)
    Ok(_) => Err(WorkerUnavailable("headless native target"))
  }
}

///|
pub impl WorkerPort for BrowserWorkerPort with post_request(
  self,
  _worker_gen,
  _tag,
  transfer,
) {
  match transfer {
    Some(tb) => tb.release()
    None => ()
  }
  if self.disposed {
    return Err(WorkerUnavailable("worker port disposed"))
  }
  if !self.bootstrapped {
    return Err(WorkerUnavailable("NotBootstrapped"))
  }
  Err(WorkerUnavailable("headless native target"))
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
  _inst_id : Int,
  bytes : Bytes,
) -> Result[Unit, WorkerError] {
  if arena.is_disposed() {
    return Err(WorkerUnavailable("arena disposed"))
  }
  let _ = bytes
  Err(WorkerUnavailable("headless native target"))
}

///|
pub fn worker_self_install_handler(
  _inst_id : Int,
  _handler : (Bytes) -> Bytes?,
) -> Result[Unit, WorkerError] {
  Err(WorkerUnavailable("headless native target"))
}
