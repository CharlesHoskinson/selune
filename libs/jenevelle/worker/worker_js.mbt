///|
/// JS browser target `BrowserWorkerPort` and `DedicatedWorkerGlobalScope`
/// thin WebIDL host adapters (`SWB3-048`..`SWB3-057`, byte-identical `.mbti`).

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
pub fn BrowserWorkerPort::is_live(self : BrowserWorkerPort) -> Bool {
  self.bootstrapped && self.inst_id > 0 && !self.disposed && !self.arena.is_disposed()
}

///|
pub fn BrowserWorkerPort::dispose_port(self : BrowserWorkerPort) -> Unit {
  for _, h in self.handles {
    js_worker_terminate(h)
  }
  self.handles.clear()
  self.inbox.clear()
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
  let gen_id = self.next_gen
  let inbox = self.inbox
  let handle = js_worker_spawn(
    cfg.pinned_url,
    fn(raw : Bytes) {
      match decode_wire_reply(raw) {
        Ok(msg) => inbox.push((gen_id, msg))
        Err(_) => inbox.push((gen_id, RuntimeCrash("malformed worker wire frame")))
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
  match self.handles.get(worker_gen) {
    Some(h) => {
      let frame = encode_wire_request(tag)
      if js_worker_post_bytes(h, frame) {
        Ok(())
      } else {
        Err(WorkerUnavailable("worker postMessage failed"))
      }
    }
    None => Err(WorkerUnavailable("unknown worker generation"))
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
  match self.handles.get(worker_gen) {
    Some(h) => {
      js_worker_terminate(h)
      self.handles.remove(worker_gen)
    }
    None => ()
  }
}

///|
pub impl WorkerPort for BrowserWorkerPort with now_ms(_self) {
  js_worker_now_ms().to_int64()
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
