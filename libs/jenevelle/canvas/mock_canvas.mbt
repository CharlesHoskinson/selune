///|
/// Deterministic fault-injectable mock implementation of `CanvasPort` (`SWB3-001`, `SWB3-007`..`010`).

///|
pub struct MockCanvasPort {
  priv mut live : Bool
  priv mut disposed : Bool
  priv mut next_raf_id : Int
  priv raf_cbs : Map[Int, (Double) -> Unit]
  priv mut lock_should_fail : Bool
  priv mut resize_should_fail : Bool
  priv mut last_backing_w : Int
  priv mut last_backing_h : Int
  priv mut lock_requests : Int
  priv mut lock_exits : Int
  priv mut raf_cancels : Int
}

///|
pub fn MockCanvasPort::new() -> MockCanvasPort {
  {
    live: true,
    disposed: false,
    next_raf_id: 1,
    raf_cbs: Map([]),
    lock_should_fail: false,
    resize_should_fail: false,
    last_backing_w: 1280,
    last_backing_h: 720,
    lock_requests: 0,
    lock_exits: 0,
    raf_cancels: 0,
  }
}

///|
pub fn MockCanvasPort::set_lock_fault(
  self : MockCanvasPort,
  fail : Bool,
) -> Unit {
  self.lock_should_fail = fail
}

///|
pub fn MockCanvasPort::set_resize_fault(
  self : MockCanvasPort,
  fail : Bool,
) -> Unit {
  self.resize_should_fail = fail
}

///|
pub fn MockCanvasPort::backing_size(self : MockCanvasPort) -> (Int, Int) {
  (self.last_backing_w, self.last_backing_h)
}

///|
pub fn MockCanvasPort::lock_request_count(self : MockCanvasPort) -> Int {
  self.lock_requests
}

///|
pub fn MockCanvasPort::lock_exit_count(self : MockCanvasPort) -> Int {
  self.lock_exits
}

///|
pub fn MockCanvasPort::raf_cancel_count(self : MockCanvasPort) -> Int {
  self.raf_cancels
}

///|
pub fn MockCanvasPort::pending_raf_count(self : MockCanvasPort) -> Int {
  self.raf_cbs.length()
}

///|
/// Fires a previously registered rAF callback with `timestamp_ms`.
/// Returns `true` if a pending callback existed and was invoked.
pub fn MockCanvasPort::fire_raf(
  self : MockCanvasPort,
  raf_id : Int,
  timestamp_ms : Double,
) -> Bool {
  match self.raf_cbs.get(raf_id) {
    None => false
    Some(cb) => {
      self.raf_cbs.remove(raf_id)
      cb(timestamp_ms)
      true
    }
  }
}

///|
pub impl CanvasPort for MockCanvasPort with is_live(self) {
  self.live && !self.disposed
}

///|
pub impl CanvasPort for MockCanvasPort with apply_backing_size(self, w, h) {
  if self.disposed {
    return Err(Disposed)
  }
  if self.resize_should_fail {
    return Err(HostUnavailable("injected resize fault"))
  }
  self.last_backing_w = w
  self.last_backing_h = h
  Ok(())
}

///|
pub impl CanvasPort for MockCanvasPort with request_raf(self, cb) {
  if self.disposed {
    return Err(Disposed)
  }
  let id = self.next_raf_id
  self.next_raf_id = self.next_raf_id + 1
  self.raf_cbs[id] = cb
  Ok(id)
}

///|
pub impl CanvasPort for MockCanvasPort with cancel_raf(self, id) {
  if self.raf_cbs.contains(id) {
    self.raf_cbs.remove(id)
    self.raf_cancels = self.raf_cancels + 1
  }
}

///|
pub impl CanvasPort for MockCanvasPort with request_pointer_lock(self) {
  if self.disposed {
    return Err(Disposed)
  }
  self.lock_requests = self.lock_requests + 1
  if self.lock_should_fail {
    return Err(HostUnavailable("pointer lock denied"))
  }
  Ok(())
}

///|
pub impl CanvasPort for MockCanvasPort with exit_pointer_lock(self) {
  self.lock_exits = self.lock_exits + 1
}

///|
pub impl CanvasPort for MockCanvasPort with dispose_port(self) {
  self.disposed = true
  self.live = false
  self.raf_cbs.clear()
}
