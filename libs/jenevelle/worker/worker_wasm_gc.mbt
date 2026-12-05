///|
/// Wasm-GC target `BrowserWorkerPort` and `DedicatedWorkerGlobalScope` adapters
/// (`SWB3-048`..`SWB3-057`, wired to ABI v3 `selune_wasm_gc_bridge_v3.mjs` ops
/// via `StagingArena` with byte-identical `.mbti` across all 3 targets).

///|
pub(all) struct WorkerBridgeV3Ops {
  spawn_arena : (Int, Int, Int) -> Int
  post_arena : (Int, Int, Int, Int) -> Int
  terminate_handle : (Int, Int) -> Unit
  now_ms : (Int) -> Double
}

///|
pub struct BrowserWorkerPort {
  priv arena : @arena.StagingArena
  priv mut inst_id : Int
  priv mut bootstrapped : Bool
  priv mut disposed : Bool
  priv mut ops : WorkerBridgeV3Ops?
  priv mut next_gen : UInt
  priv handles : Map[UInt, Int]
  priv inbox : Array[(UInt, WorkerReplyMsg)]
}

///|
pub fn BrowserWorkerPort::new_headless(
  arena : @arena.StagingArena,
) -> BrowserWorkerPort {
  {
    arena,
    inst_id: 0,
    bootstrapped: false,
    disposed: false,
    ops: None,
    next_gen: 1U,
    handles: {},
    inbox: [],
  }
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
pub fn BrowserWorkerPort::attach_bridge_ops(
  self : BrowserWorkerPort,
  ops : WorkerBridgeV3Ops,
) -> Unit {
  if !self.disposed {
    self.ops = Some(ops)
  }
}

///|
pub fn BrowserWorkerPort::push_inbound_wire_bytes(
  self : BrowserWorkerPort,
  worker_gen : UInt,
  raw : Bytes,
) -> Unit {
  if self.disposed {
    return
  }
  match decode_wire_reply(raw) {
    Ok(msg) => self.inbox.push((worker_gen, msg))
    Err(_) =>
      self.inbox.push((worker_gen, RuntimeCrash("malformed worker wire frame")))
  }
}

///|
pub fn BrowserWorkerPort::push_runtime_error(
  self : BrowserWorkerPort,
  worker_gen : UInt,
  reason : String,
) -> Unit {
  if !self.disposed {
    self.inbox.push((worker_gen, RuntimeCrash(reason)))
  }
}

///|
pub fn BrowserWorkerPort::is_live(self : BrowserWorkerPort) -> Bool {
  self.bootstrapped &&
  self.inst_id > 0 &&
  !self.disposed &&
  !self.arena.is_disposed()
}

///|
pub fn BrowserWorkerPort::dispose_port(self : BrowserWorkerPort) -> Unit {
  match self.ops {
    Some(o) =>
      for _, h in self.handles {
        (o.terminate_handle)(self.inst_id, h)
      }
    None => ()
  }
  self.handles.clear()
  self.inbox.clear()
  self.ops = None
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
  let abs_off = self.arena.base_offset() + @arena.ARENA_BULK_OFFSET
  match self.ops {
    None => Err(WorkerUnavailable("wasm-gc ABI v3 worker bridge not attached"))
    Some(o) => {
      let h = (o.spawn_arena)(self.inst_id, abs_off, url_bytes.length())
      if h <= 0 {
        return Err(WorkerUnavailable("worker_spawn_arena returned 0"))
      }
      let gen_id = self.next_gen
      self.next_gen = self.next_gen + 1U
      self.handles[gen_id] = h
      Ok(gen_id)
    }
  }
}

///|
pub impl WorkerPort for BrowserWorkerPort with post_request(
  self,
  worker_gen,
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
  let abs_off = self.arena.base_offset() + @arena.ARENA_BULK_OFFSET
  match (self.ops, self.handles.get(worker_gen)) {
    (Some(o), Some(h)) =>
      if (o.post_arena)(self.inst_id, h, abs_off, frame.length()) == 0 {
        Ok(())
      } else {
        Err(WorkerUnavailable("worker_post_arena failed"))
      }
    (None, _) =>
      Err(WorkerUnavailable("wasm-gc ABI v3 worker bridge not attached"))
    (_, None) => Err(WorkerUnavailable("unknown worker generation"))
  }
}

///|
pub impl WorkerPort for BrowserWorkerPort with drain_messages(self) {
  let out : Array[(UInt, WorkerReplyMsg)] = []
  for item in self.inbox {
    out.push(item)
  }
  self.inbox.clear()
  out
}

///|
pub impl WorkerPort for BrowserWorkerPort with terminate(self, worker_gen) {
  match (self.ops, self.handles.get(worker_gen)) {
    (Some(o), Some(h)) => {
      (o.terminate_handle)(self.inst_id, h)
      self.handles.remove(worker_gen)
    }
    _ => ()
  }
}

///|
pub impl WorkerPort for BrowserWorkerPort with now_ms(self) {
  match self.ops {
    Some(o) => (o.now_ms)(self.inst_id).to_int64()
    None => 0L
  }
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
pub fn worker_self_post_crash(
  inst_id : Int,
  _reason : String,
) -> Result[Unit, WorkerError] {
  if inst_id <= 0 {
    return Err(WorkerUnavailable("NotBootstrapped"))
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
