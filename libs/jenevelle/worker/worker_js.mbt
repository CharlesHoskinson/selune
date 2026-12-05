///|
/// JS browser target `BrowserWorkerPort` and `DedicatedWorkerGlobalScope`
/// thin WebIDL host adapters (`SWB3-048`..`SWB3-057`, byte-identical `.mbti`).

///|
pub(all) struct WorkerBridgeV3Ops {
  spawn_arena : (Int, Int, Int) -> Int
  post_arena : (Int, Int, Int, Int) -> Int
  terminate_handle : (Int, Int) -> Unit
  now_ms : (Int) -> Double
}

///|
extern "js" fn js_worker_now_ms() -> Double =
  #| () => (typeof performance !== "undefined" && typeof performance.now === "function") ? performance.now() : 0

///|
extern "js" fn js_worker_spawn(
  url : String,
  on_msg : (Bytes) -> Unit,
  on_err : () -> Unit,
) -> Int =
  #| (url, on_msg, on_err) => {
  #|   if (typeof Worker !== "function") return 0;
  #|   const reg = (globalThis.__jv3_workers = globalThis.__jv3_workers || { next: 1, map: new Map() });
  #|   try {
  #|     const w = new Worker(url, { type: "module" });
  #|     const id = reg.next++;
  #|     w.onmessage = (e) => {
  #|       if (e.data instanceof ArrayBuffer) on_msg(new Uint8Array(e.data));
  #|       else if (ArrayBuffer.isView(e.data)) on_msg(new Uint8Array(e.data.buffer, e.data.byteOffset, e.data.byteLength));
  #|     };
  #|     w.onerror = () => { on_err(); };
  #|     reg.map.set(id, w);
  #|     return id;
  #|   } catch (_) {
  #|     return 0;
  #|   }
  #| }

///|
extern "js" fn js_worker_post_bytes(handle : Int, data : Bytes) -> Bool =
  #| (handle, data) => {
  #|   const reg = globalThis.__jv3_workers;
  #|   const w = reg ? reg.map.get(handle) : null;
  #|   if (!w) return false;
  #|   const copy = new Uint8Array(data.length);
  #|   copy.set(data);
  #|   const buf = copy.buffer;
  #|   w.postMessage(buf, [buf]);
  #|   return true;
  #| }

///|
extern "js" fn js_worker_terminate(handle : Int) -> Unit =
  #| (handle) => {
  #|   const reg = globalThis.__jv3_workers;
  #|   const w = reg ? reg.map.get(handle) : null;
  #|   if (w) { try { w.terminate(); } catch (_) {} reg.map.delete(handle); }
  #| }

///|
extern "js" fn js_worker_self_available() -> Bool =
  #| () => (typeof self !== "undefined" && typeof self.postMessage === "function" && typeof document === "undefined")

///|
extern "js" fn js_worker_self_post(data : Bytes) -> Bool =
  #| (data) => {
  #|   if (typeof self === "undefined" || typeof self.postMessage !== "function") return false;
  #|   const copy = new Uint8Array(data.length);
  #|   copy.set(data);
  #|   const buf = copy.buffer;
  #|   self.postMessage(buf, [buf]);
  #|   return true;
  #| }

///|
extern "js" fn js_worker_self_on_msg(cb : (Bytes) -> Unit) -> Bool =
  #| (cb) => {
  #|   if (typeof self === "undefined") return false;
  #|   self.onmessage = (e) => {
  #|     if (e.data instanceof ArrayBuffer) cb(new Uint8Array(e.data));
  #|     else if (ArrayBuffer.isView(e.data)) cb(new Uint8Array(e.data.buffer, e.data.byteOffset, e.data.byteLength));
  #|   };
  #|   return true;
  #| }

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
    None =>
      for _, h in self.handles {
        js_worker_terminate(h)
      }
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
  match self.ops {
    Some(o) => {
      let url_bytes = ascii_bytes_of_string(cfg.pinned_url)
      match self.arena.write_bytes(@arena.ARENA_BULK_OFFSET, url_bytes) {
        Err(_) => return Err(WorkerUnavailable("arena write failed"))
        Ok(_) => ()
      }
      let abs_off = self.arena.base_offset() + @arena.ARENA_BULK_OFFSET
      let h = (o.spawn_arena)(self.inst_id, abs_off, url_bytes.length())
      if h <= 0 {
        return Err(WorkerUnavailable("worker_spawn_arena returned 0"))
      }
      let gen_id = self.next_gen
      self.next_gen = self.next_gen + 1U
      self.handles[gen_id] = h
      return Ok(gen_id)
    }
    None => ()
  }
  let gen_id = self.next_gen
  let inbox = self.inbox
  let handle = js_worker_spawn(
    cfg.pinned_url,
    fn(raw : Bytes) {
      match decode_wire_reply(raw) {
        Ok(msg) => inbox.push((gen_id, msg))
        Err(_) =>
          inbox.push((gen_id, RuntimeCrash("malformed worker wire frame")))
      }
    },
    fn() { inbox.push((gen_id, RuntimeCrash("worker onerror"))) },
  )
  if handle <= 0 {
    return Err(WorkerUnavailable("Worker host unavailable"))
  }
  self.next_gen = self.next_gen + 1U
  self.handles[gen_id] = handle
  Ok(gen_id)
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
  match (self.ops, self.handles.get(worker_gen)) {
    (Some(o), Some(h)) => {
      let frame = encode_wire_request(tag)
      match self.arena.write_bytes(@arena.ARENA_BULK_OFFSET, frame) {
        Err(_) => return Err(WorkerUnavailable("arena write failed"))
        Ok(_) => ()
      }
      let abs_off = self.arena.base_offset() + @arena.ARENA_BULK_OFFSET
      if (o.post_arena)(self.inst_id, h, abs_off, frame.length()) == 0 {
        Ok(())
      } else {
        Err(WorkerUnavailable("worker_post_arena failed"))
      }
    }
    (None, Some(h)) => {
      let frame = encode_wire_request(tag)
      if js_worker_post_bytes(h, frame) {
        Ok(())
      } else {
        Err(WorkerUnavailable("worker postMessage failed"))
      }
    }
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
    (None, Some(h)) => {
      js_worker_terminate(h)
      self.handles.remove(worker_gen)
    }
    _ => ()
  }
}

///|
pub impl WorkerPort for BrowserWorkerPort with now_ms(self) {
  match self.ops {
    Some(o) => (o.now_ms)(self.inst_id).to_int64()
    None => js_worker_now_ms().to_int64()
  }
}

///|
pub fn worker_self_is_host_available() -> Bool {
  js_worker_self_available()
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
  if js_worker_self_post(bytes) {
    Ok(())
  } else {
    Err(WorkerUnavailable("worker self.postMessage unavailable"))
  }
}

///|
pub fn worker_self_post_crash(
  _inst_id : Int,
  reason : String,
) -> Result[Unit, WorkerError] {
  if js_worker_self_post(encode_wire_crash(reason)) {
    Ok(())
  } else {
    Err(WorkerUnavailable("worker self.postMessage unavailable"))
  }
}

///|
pub fn worker_self_install_handler(
  _inst_id : Int,
  handler : (Bytes) -> Bytes?,
) -> Result[Unit, WorkerError] {
  let installed = js_worker_self_on_msg(fn(raw : Bytes) {
    match handler(raw) {
      Some(reply) => {
        let _ = js_worker_self_post(reply)
      }
      None => ()
    }
  })
  if installed {
    Ok(())
  } else {
    Err(WorkerUnavailable("worker self.onmessage unavailable"))
  }
}
