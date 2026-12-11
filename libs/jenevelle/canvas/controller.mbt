///|
/// Pure-MoonBit Canvas/Input/rAF state machine (`SWB3-007`..`SWB3-010`).
/// Enforces:
///   - Single pending rAF subscription + monotonic clamped timestamps (`SWB3-008`)
///   - Single input ownership epoch across Canvas / UnlockedDrag / Menu (`SWB3-009`)
///   - Bounded canonical viewport snapshot & synchronized hit projection (`SWB3-010`)
///   - Deterministic disposal cancelling rAF & rejecting all late events (`SWB3-007`).

///|
pub struct CanvasController {
  priv mut owner : InputOwner
  priv mut epoch : Int
  priv mut lock_state : PointerLockState
  priv mut viewport : ViewportSnapshot
  priv mut pending_raf : Int?
  priv mut last_frame_ms : Double?
  priv mut frame_seq : Int
  priv max_dt_ms : Double
  priv held_keys : Array[String]
  priv mut held_buttons : Int
  priv mut accum_look_dx : Double
  priv mut accum_look_dy : Double
  priv mut last_hit : BackingPoint
  priv mut disposed : Bool
}

///|
pub fn CanvasController::new(
  css_width? : Int = 1280,
  css_height? : Int = 720,
  dpr? : Double = 1.0,
  max_dt_ms? : Double = CANVAS_DEFAULT_MAX_DT_MS,
) -> Result[CanvasController, CanvasError] {
  let snap = match compute_viewport_snapshot(css_width, css_height, dpr, 1) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let clamp_dt = if max_dt_ms.is_nan() || max_dt_ms.is_inf() || max_dt_ms <= 0.0 {
    CANVAS_DEFAULT_MAX_DT_MS
  } else {
    max_dt_ms
  }
  Ok({
    owner: Canvas,
    epoch: 1,
    lock_state: Unlocked,
    viewport: snap,
    pending_raf: None,
    last_frame_ms: None,
    frame_seq: 0,
    max_dt_ms: clamp_dt,
    held_keys: [],
    held_buttons: 0,
    accum_look_dx: 0.0,
    accum_look_dy: 0.0,
    last_hit: { x: 0.0, y: 0.0, snapshot_id: 1 },
    disposed: false,
  })
}

///|
pub fn CanvasController::owner(self : CanvasController) -> InputOwner {
  self.owner
}

///|
pub fn CanvasController::epoch(self : CanvasController) -> Int {
  self.epoch
}

///|
pub fn CanvasController::lock_state(self : CanvasController) -> PointerLockState {
  self.lock_state
}

///|
pub fn CanvasController::viewport(self : CanvasController) -> ViewportSnapshot {
  self.viewport
}

///|
pub fn CanvasController::is_disposed(self : CanvasController) -> Bool {
  self.disposed
}

///|
pub fn CanvasController::has_pending_frame(self : CanvasController) -> Bool {
  self.pending_raf is Some(_)
}

///|
pub fn CanvasController::held_key_count(self : CanvasController) -> Int {
  self.held_keys.length()
}

///|
pub fn CanvasController::is_key_held(
  self : CanvasController,
  code : String,
) -> Bool {
  for k in self.held_keys {
    if k == code {
      return true
    }
  }
  false
}

///|
pub fn CanvasController::held_buttons(self : CanvasController) -> Int {
  self.held_buttons
}

///|
pub fn CanvasController::last_hit(self : CanvasController) -> BackingPoint {
  self.last_hit
}

///|
pub fn CanvasController::take_look_deltas(
  self : CanvasController,
) -> (Double, Double) {
  let out = (self.accum_look_dx, self.accum_look_dy)
  self.accum_look_dx = 0.0
  self.accum_look_dy = 0.0
  out
}

///|
fn CanvasController::clear_held_inputs(self : CanvasController) -> Unit {
  self.held_keys.clear()
  self.held_buttons = 0
}

///|
fn CanvasController::add_key(self : CanvasController, code : String) -> Unit {
  if !self.is_key_held(code) {
    self.held_keys.push(code)
  }
}

///|
fn CanvasController::remove_key(self : CanvasController, code : String) -> Unit {
  let kept : Array[String] = []
  for k in self.held_keys {
    if k != code {
      kept.push(k)
    }
  }
  self.held_keys.clear()
  for k in kept {
    self.held_keys.push(k)
  }
}

///|
/// Updates viewport on resize; invalid inputs leave the last valid snapshot intact (`SWB3-010`).
pub fn CanvasController::resize(
  self : CanvasController,
  port : &CanvasPort,
  css_width : Int,
  css_height : Int,
  dpr : Double,
) -> Result[ViewportSnapshot, CanvasError] {
  if self.disposed {
    return Err(Disposed)
  }
  let next_id = self.viewport.snapshot_id + 1
  let next_snap = match
    compute_viewport_snapshot(css_width, css_height, dpr, next_id) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  match port.apply_backing_size(next_snap.backing_width, next_snap.backing_height) {
    Err(e) => Err(e)
    Ok(_) => {
      self.viewport = next_snap
      Ok(next_snap)
    }
  }
}

///|
/// Schedules at most one pending animation frame callback (`SWB3-008`).
pub fn CanvasController::schedule_frame(
  self : CanvasController,
  port : &CanvasPort,
  on_tick : (FrameTick) -> Unit,
) -> Result[Int, CanvasError] {
  if self.disposed {
    return Err(Disposed)
  }
  if self.pending_raf is Some(_) {
    return Err(FrameAlreadyPending)
  }
  let captured_epoch = self.epoch
  let raf_res = port.request_raf(fn(raw_ts) {
    if self.disposed {
      return
    }
    match self.pending_raf {
      None => return
      Some(_) => self.pending_raf = None
    }
    let _ = captured_epoch
    let tick = self.advance_monotonic_clock(raw_ts)
    on_tick(tick)
  })
  match raf_res {
    Err(e) => Err(e)
    Ok(id) => {
      self.pending_raf = Some(id)
      Ok(id)
    }
  }
}

///|
/// Advances the monotonic frame clock: never steps backward, clamps `dt_ms` (`SWB3-008`).
pub fn CanvasController::advance_monotonic_clock(
  self : CanvasController,
  raw_ms : Double,
) -> FrameTick {
  let clean_raw = if raw_ms.is_nan() || raw_ms.is_inf() || raw_ms < 0.0 {
    match self.last_frame_ms {
      Some(prev) => prev
      None => 0.0
    }
  } else {
    raw_ms
  }
  let (now_ms, dt_ms) = match self.last_frame_ms {
    None => (clean_raw, 0.0)
    Some(prev) => {
      let mono = if clean_raw < prev { prev } else { clean_raw }
      let raw_dt = mono - prev
      let clamped = if raw_dt > self.max_dt_ms {
        self.max_dt_ms
      } else {
        raw_dt
      }
      (mono, clamped)
    }
  }
  self.last_frame_ms = Some(now_ms)
  self.frame_seq = self.frame_seq + 1
  { now_ms, dt_ms, seq: self.frame_seq }
}

///|
/// Unified input ownership & pointer-lock epoch reducer (`SWB3-009`).
/// Returns `true` if the event caused a state transition, `false` if ignored (stale/disposed).
pub fn CanvasController::handle_input(
  self : CanvasController,
  port : &CanvasPort,
  ev : InputEvent,
) -> Bool {
  if self.disposed {
    return false
  }
  match ev {
    KeyDown(code) => {
      if self.owner == Menu {
        return false
      }
      self.add_key(code)
      true
    }
    KeyUp(code) => {
      self.remove_key(code)
      true
    }
    PointerDown(button~, css_x~, css_y~, trusted~) => {
      self.last_hit = self.viewport.css_to_backing(css_x, css_y)
      if self.owner == Menu {
        return false
      }
      let mask = 1 << (button & 7)
      self.held_buttons = self.held_buttons | mask
      if trusted && button == 0 && self.lock_state == Unlocked {
        self.epoch = self.epoch + 1
        let req_epoch = self.epoch
        match port.request_pointer_lock() {
          Ok(_) => self.lock_state = Pending(req_epoch)
          Err(_) => {
            self.lock_state = Unlocked
            self.owner = UnlockedDrag
          }
        }
      } else if button == 0 && self.lock_state == Unlocked {
        self.owner = UnlockedDrag
      }
      true
    }
    PointerUp(button~) => {
      let mask = 1 << (button & 7)
      self.held_buttons = self.held_buttons & mask.lnot()
      if self.owner == UnlockedDrag && (self.held_buttons & 1) == 0 {
        self.owner = Canvas
      }
      true
    }
    PointerMove(css_x~, css_y~, dx~, dy~, locked~) => {
      self.last_hit = self.viewport.css_to_backing(css_x, css_y)
      if self.owner == Menu {
        return false
      }
      let clean_dx = if dx.is_nan() || dx.is_inf() { 0.0 } else { dx }
      let clean_dy = if dy.is_nan() || dy.is_inf() { 0.0 } else { dy }
      // Never emit both locked and unlocked deltas from a single gesture (`SWB3-009`)
      if self.lock_state == Locked && locked {
        self.accum_look_dx = self.accum_look_dx + clean_dx
        self.accum_look_dy = self.accum_look_dy + clean_dy
        true
      } else if self.lock_state != Locked && !locked && self.owner == UnlockedDrag {
        self.accum_look_dx = self.accum_look_dx + clean_dx
        self.accum_look_dy = self.accum_look_dy + clean_dy
        true
      } else {
        false
      }
    }
    PointerLockGranted(epoch~) =>
      if self.owner == Menu {
        // Competing menu took focus: reject stale grant and ensure browser lock exited
        port.exit_pointer_lock()
        false
      } else {
        match self.lock_state {
          Pending(req_ep) if req_ep == epoch && epoch == self.epoch => {
            self.lock_state = Locked
            self.owner = Canvas
            true
          }
          _ => {
            port.exit_pointer_lock()
            false
          }
        }
      }
    PointerLockDenied(epoch~) =>
      match self.lock_state {
        Pending(req_ep) if req_ep == epoch && epoch == self.epoch => {
          self.lock_state = Unlocked
          if (self.held_buttons & 1) != 0 {
            self.owner = UnlockedDrag
          }
          true
        }
        _ => false
      }
    PointerLockLost => {
      self.epoch = self.epoch + 1
      self.lock_state = Unlocked
      self.clear_held_inputs()
      if self.owner == UnlockedDrag {
        self.owner = Canvas
      }
      true
    }
    MenuOpened => {
      self.epoch = self.epoch + 1
      self.clear_held_inputs()
      if self.lock_state != Unlocked {
        port.exit_pointer_lock()
      }
      self.lock_state = Unlocked
      self.owner = Menu
      true
    }
    MenuClosed => {
      if self.owner != Menu {
        return false
      }
      self.epoch = self.epoch + 1
      self.owner = Canvas
      true
    }
    FocusLost | EscapePressed => {
      self.epoch = self.epoch + 1
      self.clear_held_inputs()
      if self.lock_state != Unlocked {
        port.exit_pointer_lock()
      }
      self.lock_state = Unlocked
      if self.owner != Menu {
        self.owner = Canvas
      }
      true
    }
  }
}

///|
/// Disposes controller & port, cancelling pending rAF, clearing inputs, and ignoring late callbacks (`SWB3-007`).
pub fn CanvasController::dispose(
  self : CanvasController,
  port : &CanvasPort,
) -> Unit {
  if self.disposed {
    return
  }
  self.disposed = true
  self.epoch = self.epoch + 1
  match self.pending_raf {
    Some(id) => {
      self.pending_raf = None
      port.cancel_raf(id)
    }
    None => ()
  }
  if self.lock_state != Unlocked {
    port.exit_pointer_lock()
    self.lock_state = Unlocked
  }
  self.clear_held_inputs()
  port.dispose_port()
}
