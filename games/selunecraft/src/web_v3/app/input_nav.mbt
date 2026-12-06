///|
/// Pure-MoonBit Navigation, Camera & Pointer-Lock State Machine (`SC2-NAV-001`..`013`).
/// Routes EVERY locked mouse delta, unlocked drag delta, and keyboard look (`I/J/K/L`)
/// through the formally proved MoonBit camera & pointer-lock kernels (`@scweb.mc_cam_*`,
/// `@scweb.mc_nav_lock_policy`, `@scweb.mc_nav_epoch`, `@scweb.mc_arm_escape_guard`,
/// `@scweb.mc_cancel_held_input`).
/// Zero `extern "js"`, zero steady-state idle heap allocations.

///|
const LOCK_RATE_WINDOW_MS : Double = 2000.0

///|
const MAX_LOCK_CALLS_2S : Int = 9

///|
const LOCK_TIMEOUT_MS : Int = 1000

///|
const ESCAPE_REACQUIRE_COOLDOWN_MS : Double = 1250.0

///|
const ESCAPE_PAUSE_GUARD_MS : Double = 220.0

///|
const LOCK_GRACE_MS : Double = 180.0

///|
const LOCK_GRACE_CAP_PX : Double = 120.0

///|
const LOCK_WARP_REJECT_PX : Double = 600.0

///|
const LOCK_NORMAL_CLAMP_PX : Double = 450.0

///|
const DRAG_THRESHOLD_PX : Double = 6.0

///|
const UNLOCKED_HOLD_MINE_MS : Int = 120

///|
const STALL_HINT_MS : Double = 1500.0

///|
const DOUBLE_TAP_SPRINT_MS : Double = 300.0

///|
const SYNTHETIC_MOUSE_POINTER_ID : Int = -9001

///|
const NAV_INPUT_SPRINT : Int = 64

///|
const NAV_INPUT_SNEAK : Int = 128

///|
const PI_D : Double = 3.141592653589793

///|
const TWO_PI_D : Double = 6.283185307179586

///|
/// Pre-allocated ring buffer for 2-second pointer-lock call timestamps (0 allocs).
let nav_lock_call_ts : FixedArray[Double] = FixedArray::make(32, 0.0)

///|
fn nav_safe_finite(v : Double, fallback : Double) -> Double {
  if v.is_nan() || v.is_inf() {
    fallback
  } else {
    v
  }
}

///|
fn nav_clamp_d(v : Double, lo : Double, hi : Double) -> Double {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
fn LiveBrowserApp::is_any_modal_open(self : LiveBrowserApp) -> Bool {
  !self.playing || self.active_screen.length() > 0 || self.cur_dead
}

///|
fn LiveBrowserApp::is_dom_pointer_locked(_self : LiveBrowserApp) -> Bool {
  @canvas.host_is_pointer_locked("gl-canvas")
}

///|
fn LiveBrowserApp::is_effective_pointer_locked(self : LiveBrowserApp) -> Bool {
  self.lock_state == "Confirmed" &&
  self.is_dom_pointer_locked() &&
  !self.zombie_suspected
}

///|
fn LiveBrowserApp::is_lock_pending(self : LiveBrowserApp) -> Bool {
  self.lock_state == "RawPending" || self.lock_state == "StdPending"
}

///|
fn LiveBrowserApp::prune_lock_calls(self : LiveBrowserApp, now : Double) -> Int {
  let mut w = 0
  for i = 0; i < self.lock_call_count; i = i + 1 {
    if now - nav_lock_call_ts[i] < LOCK_RATE_WINDOW_MS {
      nav_lock_call_ts[w] = nav_lock_call_ts[i]
      w = w + 1
    }
  }
  self.lock_call_count = w
  w
}

///|
fn LiveBrowserApp::push_lock_call_ts(self : LiveBrowserApp, now : Double) -> Unit {
  let _ = self.prune_lock_calls(now)
  if self.lock_call_count < nav_lock_call_ts.length() {
    nav_lock_call_ts[self.lock_call_count] = now
    self.lock_call_count = self.lock_call_count + 1
  }
}

///|
fn LiveBrowserApp::escape_cooldown_remaining_ms(
  self : LiveBrowserApp,
  now : Double,
) -> Int {
  let rem = self.escape_cooldown_until_ms - now
  if rem <= 0.0 {
    0
  } else {
    @math.ceil(rem).to_int()
  }
}

///|
fn LiveBrowserApp::has_current_user_activation(
  self : LiveBrowserApp,
  explicit_opt : Bool?,
) -> Bool {
  match explicit_opt {
    Some(v) => v
    None => self.in_sync_user_gesture || @canvas.host_user_activation_active()
  }
}

///|
fn LiveBrowserApp::run_in_user_gesture(
  self : LiveBrowserApp,
  f : () -> Unit,
) -> Unit {
  let prev = self.in_sync_user_gesture
  self.in_sync_user_gesture = true
  f()
  self.in_sync_user_gesture = prev
}

///|
fn LiveBrowserApp::update_unwrapped_yaw(
  self : LiveBrowserApp,
  cur_yaw : Double,
) -> Unit {
  if cur_yaw.is_nan() || cur_yaw.is_inf() {
    return
  }
  if !self.has_last_wrapped_yaw {
    self.last_wrapped_yaw = cur_yaw
    self.unwrapped_yaw = cur_yaw
    self.has_last_wrapped_yaw = true
    return
  }
  let mut d = cur_yaw - self.last_wrapped_yaw
  while d > PI_D {
    d = d - TWO_PI_D
  }
  while d < -PI_D {
    d = d + TWO_PI_D
  }
  self.unwrapped_yaw = self.unwrapped_yaw + d
  self.last_wrapped_yaw = cur_yaw
}

///|
fn LiveBrowserApp::reset_unwrapped_yaw(
  self : LiveBrowserApp,
  yaw : Double,
) -> Unit {
  let f = nav_safe_finite(yaw, 0.0)
  self.last_wrapped_yaw = f
  self.unwrapped_yaw = f
  self.has_last_wrapped_yaw = true
}

///|
fn LiveBrowserApp::compute_input_owner(self : LiveBrowserApp) -> String {
  if !self.playing || self.active_screen.length() > 0 || self.cur_dead {
    return "Modal"
  }
  if @canvas.host_active_element_is_editable() ||
    self.focused_settings_input.length() > 0 {
    return "Editable"
  }
  if @canvas.host_is_doc_hidden() || !@canvas.host_has_focus() {
    return "None"
  }
  if @canvas.host_active_element_in_hud("gl-canvas") {
    return "Hud"
  }
  "Canvas"
}

///|
fn LiveBrowserApp::reconcile_active_focus(self : LiveBrowserApp) -> Unit {
  if @canvas.host_active_element_is_editable() {
    let next_id = @canvas.host_active_element_id()
    let norm = if next_id.length() > 0 { next_id } else { "input" }
    if self.focused_settings_input != norm {
      self.focused_settings_input = norm
      self.reset_input_ownership(clear_zombie=false, exit_lock=false)
    }
    return
  }
  if self.focused_settings_input.length() > 0 {
    self.focused_settings_input = ""
  }
}

///|
fn LiveBrowserApp::clear_lock_timer(self : LiveBrowserApp) -> Unit {
  if self.lock_timeout_id > 0 {
    @canvas.host_clear_timeout(self.lock_timeout_id)
    self.lock_timeout_id = 0
  }
}

///|
fn LiveBrowserApp::cancel_unlocked_mine_timer(self : LiveBrowserApp) -> Unit {
  if self.unlocked_mine_timer_id > 0 {
    @canvas.host_clear_timeout(self.unlocked_mine_timer_id)
    self.unlocked_mine_timer_id = 0
  }
}

///|
fn LiveBrowserApp::set_break_held_clean(
  self : LiveBrowserApp,
  held : Bool,
  flush_dirty : Bool,
) -> Unit {
  let prev = self.break_held
  self.break_held = held
  let _ = @scweb.mc_set_break_held(held)
  if !held && prev && flush_dirty {
    self.drain_dirty_and_evicted(true)
    self.sync_state_from_json(
      @scweb.mc_step(
        0.0, 0.0, 0.0, 0.0, self.cam_yaw, self.cam_pitch, false, false, 0.0, 0,
      ),
    )
  }
}

///|
fn LiveBrowserApp::release_unlocked_pointer(
  self : LiveBrowserApp,
  clear_combat : Bool,
) -> Unit {
  self.cancel_unlocked_mine_timer()
  if self.pointer_captured &&
    self.has_active_pointer &&
    self.active_pointer_id != SYNTHETIC_MOUSE_POINTER_ID {
    @canvas.host_release_pointer_capture("gl-canvas", self.active_pointer_id)
  }
  self.has_active_pointer = false
  self.active_pointer_id = -1
  self.active_pointer_button = -1
  self.active_pointer_epoch = -1
  self.active_pointer_had_buttons = false
  self.pointer_captured = false
  self.drag_engaged = false
  self.unlocked_mine_started = false
  self.drag_total_dist = 0.0
  self.active_press_kind = "None"
  if clear_combat {
    self.set_break_held_clean(false, false)
  }
}

///|
fn LiveBrowserApp::sync_look_hint(self : LiveBrowserApp) -> Unit {
  let show = self.playing &&
    !self.is_effective_pointer_locked() &&
    !self.is_any_modal_open() &&
    !self.zombie_suspected
  @canvas.host_el_set_hidden("look-hint", !show)
}

///|
fn LiveBrowserApp::sync_input_recovery_hint(self : LiveBrowserApp) -> Unit {
  let in_play = self.playing && !self.is_any_modal_open()
  let show_zombie = in_play &&
    (self.lock_state == "Suspect" || self.needs_recovery_gesture)
  let show_stall = in_play && !show_zombie && self.stall_hint_visible
  @canvas.host_el_set_hidden(
    "input-recovery-hint",
    !show_zombie && !show_stall,
  )
  @canvas.host_el_set_class("input-recovery-hint", "is-zombie", show_zombie)
  let next_text = if show_zombie {
    "Pointer lock lost sync. Click viewport, press `, or use drag / I J K L to restore look."
  } else if show_stall {
    "Pointer stalled? Use I/J/K/L to look (touchpad disable-while-typing may block motion while moving)."
  } else {
    ""
  }
  @canvas.host_el_set_text("input-recovery-text", next_text)
  let btn_text = if show_zombie { "Recover (`)" } else { "Use I/J/K/L" }
  @canvas.host_el_set_text("btn-recover-input", btn_text)
}

///|
fn LiveBrowserApp::clear_held_keys_nav(self : LiveBrowserApp) -> Unit {
  self.clear_keys()
  self.double_tap_sprint_active = false
  self.key_ctrl = false
  self.key_c = false
  self.key_i = false
  self.key_j = false
  self.key_k = false
  self.key_l = false
  self.release_unlocked_pointer(true)
  @scweb.mc_cancel_held_input()
  let kernel_ep = @scweb.mc_nav_epoch()
  self.input_epoch = if kernel_ep > self.input_epoch {
    kernel_ep
  } else {
    self.input_epoch + 1
  }
  self.stall_timer_start_ms = 0.0
  self.zero_rel_stream_start_ms = 0.0
  if self.stall_hint_visible {
    self.stall_hint_visible = false
    self.sync_input_recovery_hint()
  }
}

///|
fn LiveBrowserApp::reset_input_ownership(
  self : LiveBrowserApp,
  clear_zombie? : Bool = false,
  exit_lock? : Bool = false,
) -> Unit {
  self.clear_held_keys_nav()
  if self.pending_void_lock && self.is_lock_pending() {
    self.void_lock_abandoned_until_settled = true
  }
  self.active_lock_request_id = 0
  if clear_zombie {
    self.zombie_suspected = false
    self.needs_recovery_gesture = false
    if self.lock_state == "Suspect" {
      self.lock_state = "None"
    }
  }
  if exit_lock && self.is_dom_pointer_locked() {
    self.exit_canvas_pointer_lock("Programmatic")
  }
  self.sync_look_hint()
  self.sync_input_recovery_hint()
}

///|
fn LiveBrowserApp::exit_canvas_pointer_lock(
  self : LiveBrowserApp,
  reason : String,
) -> Unit {
  self.clear_lock_timer()
  self.lock_attempt_id = self.lock_attempt_id + 1
  self.active_lock_request_id = 0
  self.last_release_reason = reason
  self.first_nonzero_guard_pending = false
  self.lock_grace_until_ms = 0.0
  self.has_last_locked_client = false
  self.zero_rel_stream_start_ms = 0.0
  @scweb.mc_cam_pointer_lock(false, @canvas.host_perf_now_ms())
  if self.is_dom_pointer_locked() {
    self.programmatic_exit_in_flight = true
    if !self.zombie_suspected {
      self.lock_state = "Releasing"
    }
    if !@canvas.host_exit_pointer_lock() {
      self.programmatic_exit_in_flight = false
    }
  } else if !self.zombie_suspected {
    self.lock_state = "None"
  }
  self.sync_look_hint()
  self.sync_input_recovery_hint()
}

///|
fn LiveBrowserApp::demote_lock_to_suspect(self : LiveBrowserApp) -> Unit {
  let now = @canvas.host_perf_now_ms()
  let already_suspect = self.lock_state == "Suspect" && self.zombie_suspected
  self.clear_lock_timer()
  self.lock_attempt_id = self.lock_attempt_id + 1
  self.active_lock_request_id = 0
  self.lock_state = "Suspect"
  self.zombie_suspected = true
  self.needs_recovery_gesture = true
  self.first_nonzero_guard_pending = false
  self.lock_grace_until_ms = 0.0
  self.has_last_locked_client = false
  self.zero_rel_stream_start_ms = 0.0
  if !already_suspect {
    self.zombie_detections = self.zombie_detections + 1
  }
  @scweb.mc_cam_pointer_lock(false, now)
  self.clear_held_keys_nav()
  if self.is_dom_pointer_locked() {
    self.programmatic_exit_in_flight = true
    if !@canvas.host_exit_pointer_lock() {
      self.programmatic_exit_in_flight = false
    }
  }
  self.sync_look_hint()
  self.sync_input_recovery_hint()
}

///|
fn LiveBrowserApp::perform_zombie_recovery(
  self : LiveBrowserApp,
  from_canvas_pointerdown : Bool,
  has_activation : Bool,
) -> Bool {
  let now = @canvas.host_perf_now_ms()
  self.zombie_suspected = false
  self.needs_recovery_gesture = false
  self.stall_hint_visible = false
  self.stall_timer_start_ms = 0.0
  self.zero_rel_stream_start_ms = 0.0
  self.recovery_count = self.recovery_count + 1
  self.suppress_pointer_up_action = from_canvas_pointerdown
  self.clear_held_keys_nav()
  if self.is_dom_pointer_locked() {
    self.exit_canvas_pointer_lock("Programmatic")
    self.lock_state = "None"
    self.sync_look_hint()
    self.sync_input_recovery_hint()
    return true
  }
  self.lock_state = "None"
  let can_reacquire = has_activation &&
    self.playing &&
    !self.is_any_modal_open() &&
    self.escape_cooldown_remaining_ms(now) <= 0 &&
    self.prune_lock_calls(now) < MAX_LOCK_CALLS_2S
  if can_reacquire {
    @canvas.host_el_focus("gl-canvas")
    let _ = self.request_canvas_pointer_lock(
      allow_while_entering=false,
      has_activation=Some(true),
      want_raw=false,
    )
  }
  self.sync_look_hint()
  self.sync_input_recovery_hint()
  true
}

///|
fn LiveBrowserApp::arm_lock_timeout(
  self : LiveBrowserApp,
  attempt_id : Int,
) -> Unit {
  self.clear_lock_timer()
  self.lock_timeout_id = @canvas.host_set_timeout(LOCK_TIMEOUT_MS, fn() {
    self.lock_timeout_id = 0
    if attempt_id != self.lock_attempt_id || !self.is_lock_pending() {
      return
    }
    self.lock_attempt_id = self.lock_attempt_id + 1
    self.active_lock_request_id = 0
    self.lock_state = "None"
    self.timed_out_lock_exit_pending = true
    if self.pending_void_lock {
      self.void_lock_abandoned_until_settled = true
    }
    @scweb.mc_cam_pointer_lock(false, @canvas.host_perf_now_ms())
    self.sync_look_hint()
    self.sync_input_recovery_hint()
  })
}

///|
/// Pure decision helper (`SC2-NAV-010`): only demote a locked pointer to zombie
/// suspect outside the 180 ms entry grace window when relative movement is zero
/// AND the cursor client position visibly escaped (`>= 8.0 px`).
fn should_demote_zombie_lock(
  in_grace : Bool,
  raw_dx : Double,
  raw_dy : Double,
  dcx : Double,
  dcy : Double,
) -> Bool {
  if in_grace {
    return false
  }
  let is_zero_rel = (raw_dx.is_nan() || raw_dx == 0.0) &&
    (raw_dy.is_nan() || raw_dy == 0.0)
  if !is_zero_rel {
    return false
  }
  (dcx * dcx + dcy * dcy).sqrt() >= 8.0
}

///|
/// Pure decision helper (`SC2-NAV-011`): retry standard `requestPointerLock()`
/// when `unadjustedMovement: true` rejects with NotSupportedError / TypeError /
/// SecurityError (outside Escape cooldown) and user activation is live.
fn should_retry_std_lock_after_raw_error(
  use_raw : Bool,
  err_name : String,
  esc_cd_ms : Int,
  has_act : Bool,
  playing : Bool,
  modal_open : Bool,
) -> Bool {
  if !use_raw || esc_cd_ms > 0 || !has_act || !playing || modal_open {
    return false
  }
  err_name == "NotSupportedError" ||
  err_name == "TypeError" ||
  err_name == "SecurityError"
}

///|
/// Pure decision helper (`SC2-NAV-007`): preserve an active or pending pointer
/// lock during benign `focusout` microtasks while the document still holds focus
/// and focus did not move into an editable input.
fn should_reset_on_focusout(
  playing : Bool,
  modal_open : Bool,
  has_focus : Bool,
  editable_active : Bool,
  lock_active_or_pending : Bool,
) -> Bool {
  if !playing || modal_open {
    return false
  }
  if lock_active_or_pending && has_focus && !editable_active {
    return false
  }
  !has_focus || editable_active
}

///|
/// Routes pointer-lock admission strictly through the proved `@scweb.mc_nav_lock_policy` kernel.
fn LiveBrowserApp::request_canvas_pointer_lock(
  self : LiveBrowserApp,
  allow_while_entering? : Bool = false,
  has_activation? : Bool? = None,
  want_raw? : Bool = true,
) -> Bool {
  let now = @canvas.host_perf_now_ms()
  if !allow_while_entering && (!self.playing || self.is_any_modal_open()) {
    return false
  }
  let has_act = self.has_current_user_activation(has_activation)
  let calls_in_2s = self.prune_lock_calls(now)
  let esc_cd = self.escape_cooldown_remaining_ms(now)
  let pending_now = self.is_lock_pending() ||
    self.pending_promise_token != 0 ||
    self.void_lock_abandoned_until_settled
  let want_raw_req = !@canvas.host_is_linux_platform() && want_raw
  let policy = @scweb.mc_nav_lock_policy(
    has_act,
    want_raw_req,
    self.raw_unsupported_latched,
    pending_now,
    calls_in_2s,
    esc_cd,
  )
  if policy == 0 {
    return false
  }
  let use_raw = policy == 2
  self.lock_attempt_id = self.lock_attempt_id + 1
  let attempt_id = self.lock_attempt_id
  let req_epoch = self.input_epoch
  self.active_lock_request_id = attempt_id
  self.active_lock_epoch = req_epoch
  self.timed_out_lock_exit_pending = false
  self.push_lock_call_ts(now)
  self.lock_state = if use_raw { "RawPending" } else { "StdPending" }
  self.arm_lock_timeout(attempt_id)

  let my_token = attempt_id
  let status = @canvas.host_request_pointer_lock_opts(
    "gl-canvas",
    use_raw,
    fn() {
      if self.pending_promise_token == my_token {
        self.pending_promise_token = 0
      }
      if attempt_id != self.active_lock_request_id ||
        req_epoch != self.input_epoch ||
        self.lock_state == "Releasing" ||
        !@canvas.host_has_focus() {
        let owned_by_newer = self.active_lock_request_id > attempt_id &&
          self.active_lock_epoch == self.input_epoch &&
          @canvas.host_has_focus()
        if !owned_by_newer && self.is_dom_pointer_locked() {
          self.exit_canvas_pointer_lock("Programmatic")
        }
        return
      }
      self.clear_lock_timer()
      if self.is_dom_pointer_locked() && !self.zombie_suspected {
        self.lock_state = "Confirmed"
      }
      self.sync_look_hint()
      self.sync_input_recovery_hint()
    },
    fn(err_name) {
      if self.pending_promise_token == my_token {
        self.pending_promise_token = 0
      }
      if attempt_id != self.active_lock_request_id ||
        req_epoch != self.input_epoch {
        return
      }
      self.clear_lock_timer()
      let esc_cd_now = self.escape_cooldown_remaining_ms(
        @canvas.host_perf_now_ms(),
      )
      let is_raw_err = err_name == "NotSupportedError" ||
        err_name == "TypeError" ||
        (use_raw && err_name == "SecurityError" && esc_cd_now <= 0)
      if is_raw_err {
        self.raw_unsupported_latched = true
      }
      self.active_lock_request_id = 0
      self.lock_state = "None"
      let has_act_now = @canvas.host_user_activation_active() ||
        self.in_sync_user_gesture
      // SC2-NAV-011: only retry std lock if user activation is still active and no Escape cooldown
      if should_retry_std_lock_after_raw_error(
          use_raw,
          err_name,
          esc_cd_now,
          has_act_now,
          self.playing,
          self.is_any_modal_open(),
        ) {
        let _ = self.request_canvas_pointer_lock(
          allow_while_entering=false,
          has_activation=Some(true),
          want_raw=false,
        )
        return
      }
      self.sync_look_hint()
      self.sync_input_recovery_hint()
    },
  )
  if status == 1 {
    self.pending_void_lock = false
    self.pending_promise_token = my_token
    true
  } else if status == 2 {
    self.pending_void_lock = true
    true
  } else {
    self.pending_promise_token = 0
    self.pending_void_lock = false
    self.clear_lock_timer()
    self.active_lock_request_id = 0
    self.lock_state = "None"
    self.sync_look_hint()
    self.sync_input_recovery_hint()
    false
  }
}

///|
fn LiveBrowserApp::on_accepted_pointer_look(
  self : LiveBrowserApp,
  now : Double,
) -> Unit {
  self.last_sample_ms = now
  self.last_eligible_look_ms = now
  self.last_pointer_look_ms = now
  self.zero_rel_stream_start_ms = 0.0
  self.stall_timer_start_ms = 0.0
  if self.stall_hint_visible {
    self.stall_hint_visible = false
    self.sync_input_recovery_hint()
  }
  self.update_unwrapped_yaw(@scweb.mc_cam_target_yaw())
}

///|
fn LiveBrowserApp::apply_locked_look_delta(
  self : LiveBrowserApp,
  raw_dx : Double,
  raw_dy : Double,
  now : Double,
) -> Bool {
  if raw_dx.is_nan() ||
    raw_dx.is_inf() ||
    raw_dy.is_nan() ||
    raw_dy.is_inf() {
    return false
  }
  if raw_dx == 0.0 && raw_dy == 0.0 {
    return false
  }
  if raw_dx.abs() > LOCK_WARP_REJECT_PX || raw_dy.abs() > LOCK_WARP_REJECT_PX {
    return false
  }
  let ep = @scweb.mc_nav_epoch()
  if now < self.lock_grace_until_ms {
    let dx = nav_clamp_d(raw_dx, -LOCK_GRACE_CAP_PX, LOCK_GRACE_CAP_PX)
    let dy = nav_clamp_d(raw_dy, -LOCK_GRACE_CAP_PX, LOCK_GRACE_CAP_PX)
    if self.first_nonzero_guard_pending {
      self.first_nonzero_guard_pending = false
      self.zero_rel_stream_start_ms = 0.0
      let _ = @scweb.mc_cam_mouse_delta_epoch(
        dx,
        dy,
        true,
        now,
        self.mouse_sensitivity,
        self.invert_y,
        ep,
      )
      return false
    }
    let ok = @scweb.mc_cam_mouse_delta_epoch(
      dx,
      dy,
      true,
      now,
      self.mouse_sensitivity,
      self.invert_y,
      ep,
    )
    if ok {
      self.on_accepted_pointer_look(now)
    }
    return ok
  }
  let dx = nav_clamp_d(raw_dx, -LOCK_NORMAL_CLAMP_PX, LOCK_NORMAL_CLAMP_PX)
  let dy = nav_clamp_d(raw_dy, -LOCK_NORMAL_CLAMP_PX, LOCK_NORMAL_CLAMP_PX)
  let was_guard = self.first_nonzero_guard_pending
  self.first_nonzero_guard_pending = false
  let mut ok = @scweb.mc_cam_mouse_delta_epoch(
    dx,
    dy,
    true,
    now,
    self.mouse_sensitivity,
    self.invert_y,
    ep,
  )
  if !ok && was_guard {
    ok = @scweb.mc_cam_mouse_delta_epoch(
      dx,
      dy,
      true,
      now,
      self.mouse_sensitivity,
      self.invert_y,
      ep,
    )
  }
  if ok {
    self.on_accepted_pointer_look(now)
  }
  ok
}

///|
fn LiveBrowserApp::apply_unlocked_drag_delta(
  self : LiveBrowserApp,
  dx : Double,
  dy : Double,
  now : Double,
) -> Bool {
  if dx.is_nan() || dx.is_inf() || dy.is_nan() || dy.is_inf() {
    return false
  }
  if dx == 0.0 && dy == 0.0 {
    return false
  }
  if dx.abs() > LOCK_WARP_REJECT_PX || dy.abs() > LOCK_WARP_REJECT_PX {
    return false
  }
  let cdx = nav_clamp_d(dx, -LOCK_NORMAL_CLAMP_PX, LOCK_NORMAL_CLAMP_PX)
  let cdy = nav_clamp_d(dy, -LOCK_NORMAL_CLAMP_PX, LOCK_NORMAL_CLAMP_PX)
  let ep = @scweb.mc_nav_epoch()
  let ok = @scweb.mc_cam_mouse_delta_epoch(
    cdx,
    cdy,
    false,
    now,
    self.mouse_sensitivity,
    self.invert_y,
    ep,
  )
  if ok {
    self.on_accepted_pointer_look(now)
  }
  ok
}

///|
fn LiveBrowserApp::do_left_click_down(
  self : LiveBrowserApp,
  hold_mine : Bool,
) -> Unit {
  let dealt = @scweb.mc_attack()
  let outcome = @scweb.mc_last_attack_outcome()
  let killed = @scweb.mc_last_attack_killed()
  self.swing_progress = 0.01
  if self.audio_unlocked {
    let now_ms = @canvas.host_now_ms()
    if dealt > 0 {
      if killed {
        let _ = self.audio.play_combat_kill(now_ms)
      } else {
        let _ = self.audio.play_combat_hit(now_ms)
      }
    } else if outcome == "glance" {
      let _ = self.audio.play_combat_glance(now_ms)
    } else {
      let _ = self.audio.play_weapon_swing(now_ms)
    }
  }
  // Combat-over-mining priority (`SC2-NAV`): landing a melee hit or glancing off an
  // invulnerable mob in arc must not simultaneously mine the block behind it.
  if dealt > 0 || outcome == "glance" {
    self.sync_state_from_json(
      @scweb.mc_step(
        0.0, 0.0, 0.0, 0.0, self.cam_yaw, self.cam_pitch, false, false, 0.0, 0,
      ),
    )
    return
  }
  if hold_mine {
    self.break_held = true
    let _ = @scweb.mc_set_break_held(true)
  }
  if self.cur_creative {
    let _ = @scweb.mc_break()
    self.drain_dirty_and_evicted(true)
    self.sync_state_from_json(
      @scweb.mc_step(
        0.0, 0.0, 0.0, 0.0, self.cam_yaw, self.cam_pitch, false, false, 0.0, 0,
      ),
    )
  }
}

///|
fn LiveBrowserApp::handle_canvas_pointer_down(
  self : LiveBrowserApp,
  pid : Int,
  btn : Int,
  buttons : Int,
  client_x : Double,
  client_y : Double,
  shift_key : Bool,
  _is_trusted : Bool,
) -> Unit {
  if !self.playing || self.is_any_modal_open() {
    return
  }
  if btn != 0 && btn != 2 {
    return
  }
  if self.has_active_pointer && self.active_pointer_id != pid {
    return
  }
  self.run_in_user_gesture(fn() {
    self.world_entered_or_loaded = true
    self.focused_settings_input = ""
    if !self.audio_unlocked || self.audio.needs_gesture_retry() {
      self.unlock_audio_from_gesture()
    }
    @canvas.host_el_focus("gl-canvas")

    // SC2-NAV-010: Recovery click restores control WITHOUT triggering mining or attack.
    if self.lock_state == "Suspect" || self.needs_recovery_gesture {
      let _ = self.perform_zombie_recovery(true, true)
      return
    }

    if self.is_effective_pointer_locked() {
      self.release_unlocked_pointer(false)
      if btn == 0 {
        self.active_press_kind = "Mine"
        self.do_left_click_down(true)
      } else if btn == 2 && !shift_key {
        let _ = self.interact_use_or_place()
      }
      return
    }

    // Unlocked drag / tap / hold with pointer capture (SC2-NAV-004, SC2-NAV-013)
    self.has_active_pointer = true
    self.active_pointer_id = pid
    self.active_pointer_button = btn
    self.active_pointer_epoch = self.input_epoch
    let expected_mask = if btn == 0 { 1 } else { 2 }
    self.active_pointer_had_buttons = buttons >= 0 && (buttons & expected_mask) != 0
    self.last_drag_x = client_x
    self.last_drag_y = client_y
    self.drag_total_dist = 0.0
    self.drag_engaged = false
    self.unlocked_mine_started = false
    self.active_press_kind = "None"
    if pid != SYNTHETIC_MOUSE_POINTER_ID {
      self.pointer_captured = @canvas.host_set_pointer_capture("gl-canvas", pid)
    } else {
      self.pointer_captured = false
    }

    if btn == 0 {
      let start_epoch = self.input_epoch
      self.cancel_unlocked_mine_timer()
      self.unlocked_mine_timer_id = @canvas.host_set_timeout(
        UNLOCKED_HOLD_MINE_MS,
        fn() {
          self.unlocked_mine_timer_id = 0
          if !self.playing || self.is_any_modal_open() {
            return
          }
          if !self.has_active_pointer ||
            self.active_pointer_id != pid ||
            self.active_pointer_epoch != start_epoch ||
            self.drag_engaged ||
            self.drag_total_dist >= DRAG_THRESHOLD_PX {
            return
          }
          self.unlocked_mine_started = true
          self.active_press_kind = "Mine"
          self.do_left_click_down(true)
        },
      )
    }
  })
}

///|
fn LiveBrowserApp::handle_pointer_move(
  self : LiveBrowserApp,
  pid : Int,
  buttons : Int,
  client_x : Double,
  client_y : Double,
  raw_dx : Double,
  raw_dy : Double,
  dom_locked : Bool,
  is_trusted : Bool,
) -> Unit {
  if self.active_screen.length() > 0 {
    self.update_cursor_stack_coords(client_x, client_y)
    return
  }
  if !self.playing || self.is_any_modal_open() {
    return
  }
  let now = @canvas.host_perf_now_ms()
  if dom_locked {
    if !self.is_effective_pointer_locked() {
      return
    }
    let in_grace = self.lock_grace_until_ms > 0.0 &&
      now < self.lock_grace_until_ms
    let is_zero_rel = (raw_dx.is_nan() || raw_dx == 0.0) &&
      (raw_dy.is_nan() || raw_dy == 0.0)
    if !client_x.is_nan() && !client_y.is_nan() {
      if !self.has_last_locked_client || in_grace || !is_zero_rel {
        self.last_locked_client_x = client_x
        self.last_locked_client_y = client_y
        self.has_last_locked_client = true
      } else {
        let dcx = client_x - self.last_locked_client_x
        let dcy = client_y - self.last_locked_client_y
        if should_demote_zombie_lock(in_grace, raw_dx, raw_dy, dcx, dcy) {
          self.demote_lock_to_suspect()
          return
        }
      }
    }
    if is_zero_rel {
      return
    }
    self.zero_rel_stream_start_ms = 0.0
    let _ = self.apply_locked_look_delta(raw_dx, raw_dy, now)
    return
  }

  // Unlocked path: idle hover strictly yields 0 yaw/pitch change (SC2-NAV-004).
  if !self.has_active_pointer || self.active_pointer_epoch != self.input_epoch {
    return
  }
  if pid != self.active_pointer_id {
    return
  }
  let expected_mask = if self.active_pointer_button == 0 {
    1
  } else if self.active_pointer_button == 2 {
    2
  } else {
    0
  }
  if expected_mask != 0 &&
    (self.active_pointer_had_buttons || is_trusted) &&
    buttons >= 0 &&
    (buttons & expected_mask) == 0 {
    self.release_unlocked_pointer(true)
    return
  }
  if client_x.is_nan() || client_y.is_nan() {
    return
  }
  let dx = client_x - self.last_drag_x
  let dy = client_y - self.last_drag_y
  self.last_drag_x = client_x
  self.last_drag_y = client_y
  if dx == 0.0 && dy == 0.0 {
    return
  }
  self.drag_total_dist = self.drag_total_dist + (dx * dx + dy * dy).sqrt()
  if self.unlocked_mine_started {
    if self.drag_total_dist >= DRAG_THRESHOLD_PX {
      self.unlocked_mine_started = false
      self.drag_engaged = true
      self.active_press_kind = "Drag"
      self.cancel_unlocked_mine_timer()
      self.set_break_held_clean(false, false)
      let _ = self.apply_unlocked_drag_delta(dx, dy, now)
    }
    return
  }
  if !self.drag_engaged && self.drag_total_dist >= DRAG_THRESHOLD_PX {
    self.drag_engaged = true
    self.active_press_kind = "Drag"
    self.cancel_unlocked_mine_timer()
  }
  if self.drag_engaged {
    let _ = self.apply_unlocked_drag_delta(dx, dy, now)
  }
}

///|
fn LiveBrowserApp::handle_pointer_up(
  self : LiveBrowserApp,
  pid : Int,
  btn : Int,
  shift_key : Bool,
) -> Unit {
  if self.suppress_pointer_up_action {
    self.suppress_pointer_up_action = false
    self.release_unlocked_pointer(true)
    return
  }
  if self.is_effective_pointer_locked() {
    if btn == 0 {
      self.set_break_held_clean(false, true)
      self.active_press_kind = "None"
    }
    return
  }
  if !self.has_active_pointer || pid != self.active_pointer_id {
    if btn == 0 {
      self.set_break_held_clean(false, true)
    }
    return
  }
  let same_epoch = self.active_pointer_epoch == self.input_epoch
  let was_drag = self.drag_engaged
  let was_hold_mine = self.unlocked_mine_started
  let active_btn = self.active_pointer_button
  let dist = self.drag_total_dist
  self.release_unlocked_pointer(true)
  if !same_epoch ||
    !self.playing ||
    self.is_any_modal_open() ||
    was_drag ||
    dist >= DRAG_THRESHOLD_PX {
    return
  }
  if active_btn == 0 && !was_hold_mine {
    self.run_in_user_gesture(fn() {
      self.do_left_click_down(false)
      if !self.is_dom_pointer_locked() &&
        !self.is_lock_pending() &&
        self.escape_cooldown_remaining_ms(@canvas.host_perf_now_ms()) <= 0 {
        let _ = self.request_canvas_pointer_lock(has_activation=Some(true))
      }
    })
  } else if active_btn == 2 && !shift_key {
    self.run_in_user_gesture(fn() { let _ = self.interact_use_or_place() })
  }
}

///|
fn LiveBrowserApp::handle_pointer_lock_change(
  self : LiveBrowserApp,
  real_dom_locked : Bool,
) -> Unit {
  let now = @canvas.host_perf_now_ms()
  if real_dom_locked {
    let has_auth_req = (
        self.is_lock_pending() || self.lock_state == "Confirmed"
      ) &&
      self.active_lock_request_id > 0 &&
      self.active_lock_request_id == self.lock_attempt_id &&
      self.active_lock_epoch == self.input_epoch &&
      !self.timed_out_lock_exit_pending &&
      !self.void_lock_abandoned_until_settled &&
      @canvas.host_has_focus() &&
      !self.is_any_modal_open() &&
      !self.zombie_suspected
    if self.lock_state == "Releasing" ||
      self.timed_out_lock_exit_pending ||
      self.void_lock_abandoned_until_settled ||
      !has_auth_req {
      self.timed_out_lock_exit_pending = false
      self.pending_void_lock = false
      self.void_lock_abandoned_until_settled = false
      if self.lock_state != "Suspect" {
        self.exit_canvas_pointer_lock("Programmatic")
      }
      return
    }
    self.pending_void_lock = false
    self.clear_lock_timer()
    self.lock_state = "Confirmed"
    self.zombie_suspected = false
    self.needs_recovery_gesture = false
    self.lock_confirmed_at_ms = now
    self.lock_grace_until_ms = now + LOCK_GRACE_MS
    self.first_nonzero_guard_pending = true
    self.has_last_locked_client = false
    self.zero_rel_stream_start_ms = 0.0
    self.last_eligible_look_ms = now
    self.was_dom_locked = true
    self.release_unlocked_pointer(false)
    @scweb.mc_cam_pointer_lock(true, now)
  } else {
    self.pending_void_lock = false
    self.void_lock_abandoned_until_settled = false
    self.clear_lock_timer()
    let had_lock = self.was_dom_locked ||
      self.lock_state == "Confirmed" ||
      self.lock_state == "Suspect" ||
      self.lock_state == "Releasing"
    self.was_dom_locked = false
    self.lock_attempt_id = self.lock_attempt_id + 1
    self.active_lock_request_id = 0
    self.first_nonzero_guard_pending = false
    self.lock_grace_until_ms = 0.0
    self.has_last_locked_client = false
    self.zero_rel_stream_start_ms = 0.0
    @scweb.mc_cam_pointer_lock(false, now)
    if self.programmatic_exit_in_flight ||
      self.is_any_modal_open() ||
      !self.playing {
      self.programmatic_exit_in_flight = false
      self.last_release_reason = "Programmatic"
      if !self.zombie_suspected {
        self.lock_state = "None"
      }
    } else if had_lock {
      self.reset_input_ownership(clear_zombie=false, exit_lock=false)
      if !@canvas.host_has_focus() || @canvas.host_is_doc_hidden() {
        self.last_release_reason = "Unexpected"
        if !self.zombie_suspected {
          self.lock_state = "None"
        }
      } else {
        self.last_release_reason = "Escape"
        let cd_until = now + ESCAPE_REACQUIRE_COOLDOWN_MS
        if cd_until > self.escape_cooldown_until_ms {
          self.escape_cooldown_until_ms = cd_until
        }
        let guard_until = @scweb.mc_arm_escape_guard(now)
        let min_guard = now + ESCAPE_PAUSE_GUARD_MS
        let eff_guard = if guard_until > min_guard {
          guard_until
        } else {
          min_guard
        }
        if eff_guard > self.escape_pause_guard_until_ms {
          self.escape_pause_guard_until_ms = eff_guard
        }
        self.lock_state = "None"
      }
    } else if !self.zombie_suspected {
      self.lock_state = "None"
    }
  }
  self.sync_look_hint()
  self.sync_input_recovery_hint()
}

///|
fn LiveBrowserApp::handle_pointer_lock_error(self : LiveBrowserApp) -> Unit {
  self.pending_void_lock = false
  self.void_lock_abandoned_until_settled = false
  self.clear_lock_timer()
  if !self.zombie_suspected {
    self.lock_state = "None"
  }
  self.sync_look_hint()
  self.sync_input_recovery_hint()
}

///|
fn LiveBrowserApp::update_stall_monitor(
  self : LiveBrowserApp,
  now_ms : Double,
  moving_horiz : Bool,
) -> Unit {
  let recent_look = self.last_pointer_look_ms > 0.0 &&
    now_ms - self.last_pointer_look_ms <= 6000.0
  if moving_horiz && (recent_look || self.stall_timer_start_ms > 0.0) {
    if self.stall_timer_start_ms <= 0.0 {
      self.stall_timer_start_ms = now_ms
    }
    if now_ms - self.stall_timer_start_ms >= STALL_HINT_MS &&
      now_ms - self.last_pointer_look_ms >= STALL_HINT_MS {
      if !self.stall_hint_visible {
        self.stall_hint_visible = true
        self.sync_input_recovery_hint()
      }
    }
  } else if !moving_horiz {
    self.stall_timer_start_ms = 0.0
  }
}

///|
/// Steps camera via `@scweb.mc_cam_step` and publishes bounded yaw/pitch every frame (0 allocs).
fn LiveBrowserApp::step_camera_nav(
  self : LiveBrowserApp,
  dt : Double,
  now_ms : Double,
  moving_horiz : Bool,
  extra_flags : Int,
) -> Double {
  let modal_open = self.is_any_modal_open()
  if modal_open && !self.prev_modal_open {
    self.reset_input_ownership(clear_zombie=false, exit_lock=false)
  }
  self.prev_modal_open = modal_open

  if self.playing &&
    !modal_open &&
    self.is_dom_pointer_locked() &&
    (!@canvas.host_has_focus() || @canvas.host_is_doc_hidden()) {
    if self.lock_state != "Suspect" {
      self.demote_lock_to_suspect()
    }
  }

  let can_move = self.playing && !modal_open
  if can_move {
    // Held keyboard-look fallback (I/J/K/L) routed through proved MoonBit camera kernel (`SC2-NAV-005`).
    // KeyL = +1 (turn right -> yaw decreases in kernel), KeyJ = -1 (turn left -> yaw increases)
    // KeyK = +1 (look down -> pitch decreases), KeyI = -1 (look up -> pitch increases)
    let key_yaw = (if self.key_l { 1.0 } else { 0.0 }) -
      (if self.key_j { 1.0 } else { 0.0 })
    let key_pitch = (if self.key_k { 1.0 } else { 0.0 }) -
      (if self.key_i { 1.0 } else { 0.0 })
    if key_yaw != 0.0 || key_pitch != 0.0 {
      let accepted = @scweb.mc_cam_mouse_delta_epoch(
        key_yaw * dt * 1560.0,
        key_pitch * dt * 960.0,
        false,
        now_ms,
        self.mouse_sensitivity,
        self.invert_y,
        @scweb.mc_nav_epoch(),
      )
      if accepted {
        self.last_sample_ms = now_ms
        self.last_eligible_look_ms = now_ms
      }
    }
    self.update_stall_monitor(now_ms, moving_horiz)
  } else {
    self.stall_timer_start_ms = 0.0
  }

  let prev_horiz_speed = if self.last_step_dt_sec > 0.0001 {
    self.last_horiz_step / self.last_step_dt_sec
  } else {
    0.0
  }
  let sprinting_now = can_move &&
    !self.fly_enabled &&
    (extra_flags & NAV_INPUT_SPRINT) != 0 &&
    prev_horiz_speed > 1.0
  let cam_buf = @scweb.mc_cam_step(
    dt,
    can_move,
    self.cur_on_ground,
    self.fly_enabled,
    self.cur_in_water,
    sprinting_now,
    prev_horiz_speed,
    self.last_est_vy,
    self.fov_deg,
  )
  let eff_fov = if cam_buf.length() > 0 {
    nav_safe_finite(cam_buf.get(0).to_double(), self.fov_deg)
  } else {
    self.fov_deg
  }
  self.cam_yaw = nav_safe_finite(@scweb.mc_cam_yaw(), self.cam_yaw)
  self.cam_pitch = nav_safe_finite(@scweb.mc_cam_pitch(), self.cam_pitch)
  self.update_unwrapped_yaw(self.cam_yaw)
  eff_fov
}

///|
/// Wires all capture-phase, key, pointer, focus, and pointer-lock listeners in pure MoonBit.
fn LiveBrowserApp::wire_input_nav_listeners(self : LiveBrowserApp) -> Unit {
  // Capture-phase Escape 220 ms pause-routing guard & Backquote recovery (`SC2-NAV-010`, `SC2-NAV-011`)
  @canvas.host_on_key_down_capture(fn(code, repeat, ctrl, meta, alt) {
    let now = @canvas.host_perf_now_ms()
    if code == "Escape" && self.playing && !self.is_any_modal_open() {
      if self.is_dom_pointer_locked() || self.is_effective_pointer_locked() {
        let guard_until = @scweb.mc_arm_escape_guard(now)
        let min_guard = now + ESCAPE_PAUSE_GUARD_MS
        let eff_guard = if guard_until > min_guard {
          guard_until
        } else {
          min_guard
        }
        if eff_guard > self.escape_pause_guard_until_ms {
          self.escape_pause_guard_until_ms = eff_guard
        }
        let cd_until = now + ESCAPE_REACQUIRE_COOLDOWN_MS
        if cd_until > self.escape_cooldown_until_ms {
          self.escape_cooldown_until_ms = cd_until
        }
        return true
      }
      if now < self.escape_pause_guard_until_ms {
        return true
      }
      // Pause directly in capture phase so legacy browser_host doesn't open a duplicate pause modal on top
      self.playing = false
      self.reset_input_ownership(clear_zombie=true, exit_lock=true)
      @canvas.host_el_set_hidden("world-create-panel", true)
      @canvas.host_el_set_hidden("pause-actions", !self.has_entered_once)
      @canvas.host_el_set_hidden("btn-quit-title", false)
      @canvas.host_el_set_hidden("title-overlay", false)
      @canvas.host_el_set_text("overlay-heading", "PAUSED")
      @canvas.host_el_set_text("btn-play", "Resume World")
      self.sync_crosshair_visibility()
      return true
    }
    if code == "Escape" && self.active_screen.length() > 0 {
      self.run_in_user_gesture(fn() { self.close_active_screen() })
      return true
    }
    if code == "KeyE" &&
      !repeat &&
      !meta &&
      !alt &&
      self.active_screen.length() > 0 &&
      !@canvas.host_active_element_is_editable() {
      self.run_in_user_gesture(fn() { self.close_active_screen() })
      return true
    }
    if code == "Backquote" &&
      !repeat &&
      !ctrl &&
      !meta &&
      !alt &&
      self.playing &&
      !self.is_any_modal_open() &&
      !@canvas.host_active_element_is_editable() {
      self.run_in_user_gesture(fn() {
        if self.lock_state == "Suspect" || self.needs_recovery_gesture {
          let _ = self.perform_zombie_recovery(false, true)
        } else if !self.is_dom_pointer_locked() {
          @canvas.host_el_focus("gl-canvas")
          let _ = self.request_canvas_pointer_lock()
        }
      })
      return true
    }
    false
  })

  // Bubble-phase keydown handler
  @canvas.host_on_key_down_ex(fn(code, repeat, ctrl, meta, alt) {
    if @canvas.host_active_element_is_editable() {
      if code == "Enter" && @canvas.host_active_element_id() == "seed-input" {
        self.run_in_user_gesture(fn() {
          self.unlock_audio_from_gesture()
          let seed = parse_int_or(@canvas.host_el_get_value("seed-input"), 42)
          self.start_new_world(seed, self.selected_mode_creative)
        })
      }
      return false
    }
    if code == "KeyB" && self.active_screen.length() == 0 && self.playing {
      if !repeat {
        self.toggle_bench_drawer()
      }
      return true
    }
    if code == "F3" {
      if !repeat {
        let _ = self.toggle_perf_menu()
      }
      return true
    }
    if code == "F9" {
      if !repeat {
        self.request_debug_snap()
      }
      return true
    }
    if code == "Escape" {
      if repeat {
        return false
      }
      if @canvas.host_perf_now_ms() < self.escape_pause_guard_until_ms &&
        self.active_screen.length() == 0 {
        return false
      }
      if self.active_screen.length() > 0 {
        self.run_in_user_gesture(fn() { self.close_active_screen() })
      } else if self.playing {
        self.playing = false
        self.reset_input_ownership(clear_zombie=true, exit_lock=true)
        @canvas.host_el_set_hidden("title-overlay", false)
        @canvas.host_el_set_text("overlay-heading", "PAUSED")
        @canvas.host_el_set_text("btn-play", "Resume World")
      } else if self.has_entered_once {
        self.run_in_user_gesture(fn() {
          self.playing = true
          @canvas.host_el_set_hidden("title-overlay", true)
          @canvas.host_el_focus("gl-canvas")
          if !self.is_dom_pointer_locked() {
            let _ = self.request_canvas_pointer_lock()
          }
        })
      }
      return false
    }
    if code == "KeyE" && !meta && !alt && (self.playing || self.active_screen.length() > 0) {
      if !repeat {
        if self.active_screen.length() > 0 {
          self.run_in_user_gesture(fn() { self.close_active_screen() })
        } else if !self.cur_dead {
          self.reset_input_ownership(clear_zombie=false, exit_lock=true)
          self.open_screen("inventory")
        }
      }
      return true
    }
    if !self.playing || self.is_any_modal_open() {
      return false
    }
    if meta || alt {
      return false
    }
    let has_browser_mod = ctrl || meta || alt
    if ctrl &&
      (
        code == "KeyR" ||
        code == "KeyT" ||
        code == "KeyF" ||
        code == "KeyM" ||
        code.has_prefix("Digit")
      ) {
      return false
    }
    if !has_browser_mod {
      self.world_entered_or_loaded = true
      @canvas.host_blur_active_button("gl-canvas")
    }
    if code == "KeyW" && !repeat && !has_browser_mod {
      let now = @canvas.host_perf_now_ms()
      if now - self.last_w_press_ms <= DOUBLE_TAP_SPRINT_MS {
        self.double_tap_sprint_active = true
      }
      self.last_w_press_ms = now
    }
    self.set_key_state(code, true)
    match code {
      "ControlLeft" | "ControlRight" => self.key_ctrl = true
      "KeyC" => self.key_c = true
      "KeyI" => self.key_i = true
      "KeyJ" => self.key_j = true
      "KeyK" => self.key_k = true
      "KeyL" => self.key_l = true
      _ => ()
    }
    if code == "Space" && !has_browser_mod {
      return true
    }
    if repeat {
      return false
    }
    match code {
      "KeyP" =>
        if !has_browser_mod {
          self.run_in_user_gesture(fn() { let _ = self.interact_use_or_place() })
          return true
        }
      "KeyQ" => {
        let _ = @scweb.mc_drop_selected(ctrl)
        return true
      }
      "KeyF" => {
        let _ = self.toggle_fly_mode()
      }
      "KeyR" => self.handle_reseed_request()
      "KeyM" => {
        let _ = self.toggle_audio_mute()
        return true
      }
      "KeyU" =>
        if !has_browser_mod {
          self.unlock_audio_from_gesture()
          return true
        }
      "KeyT" => {
        self.toggle_day_night()
        return true
      }
      "Digit1" => { let _ = self.select_slot(0) }
      "Digit2" => { let _ = self.select_slot(1) }
      "Digit3" => { let _ = self.select_slot(2) }
      "Digit4" => { let _ = self.select_slot(3) }
      "Digit5" => { let _ = self.select_slot(4) }
      "Digit6" => { let _ = self.select_slot(5) }
      "Digit7" => { let _ = self.select_slot(6) }
      "Digit8" => { let _ = self.select_slot(7) }
      "Digit9" => { let _ = self.select_slot(8) }
      _ => ()
    }
    false
  })

  @canvas.host_on_key_up(fn(code) {
    self.set_key_state(code, false)
    match code {
      "KeyW" => self.double_tap_sprint_active = false
      "ControlLeft" | "ControlRight" => self.key_ctrl = false
      "KeyC" => self.key_c = false
      "KeyI" => self.key_i = false
      "KeyJ" => self.key_j = false
      "KeyK" => self.key_k = false
      "KeyL" => self.key_l = false
      _ => ()
    }
  })

  // Focus, visibility, blur, and pagehide ownership-loss handlers (`SC2-NAV-007`, `F8`)
  @canvas.host_on_focusin(fn() { self.reconcile_active_focus() })
  @canvas.host_on_focusout(fn(related_is_editable) {
    if !related_is_editable {
      self.focused_settings_input = ""
    }
    @canvas.host_queue_microtask(fn() {
      self.reconcile_active_focus()
      let lock_active_or_pending = self.is_lock_pending() ||
        self.is_dom_pointer_locked()
      if should_reset_on_focusout(
          self.playing,
          self.is_any_modal_open(),
          @canvas.host_has_focus(),
          @canvas.host_active_element_is_editable(),
          lock_active_or_pending,
        ) {
        self.reset_input_ownership(clear_zombie=false, exit_lock=false)
      }
    })
  })
  @canvas.host_on_visibility_change(fn(hidden) {
    if hidden {
      if self.is_dom_pointer_locked() {
        self.demote_lock_to_suspect()
      } else {
        self.reset_input_ownership(clear_zombie=false, exit_lock=false)
      }
    } else if self.is_dom_pointer_locked() && self.zombie_suspected {
      self.sync_input_recovery_hint()
    }
  })
  @canvas.host_on_pagehide(fn() {
    self.reset_input_ownership(clear_zombie=false, exit_lock=false)
  })
  @canvas.host_on_blur(fn() {
    if self.is_dom_pointer_locked() {
      self.demote_lock_to_suspect()
    } else {
      self.reset_input_ownership(clear_zombie=false, exit_lock=false)
    }
  })

  // Pointer-lock lifecycle listeners
  @canvas.host_on_pointer_lock_change("gl-canvas", fn(locked) {
    self.handle_pointer_lock_change(locked)
  })
  @canvas.host_on_pointer_lock_error(fn() { self.handle_pointer_lock_error() })

  // Full PointerEvent input pipeline (pointerdown + contextmenu suppress / pointermove + coalesced / pointerup / cancel / lostcapture)
  @canvas.host_on_pointer_down_full(
    "gl-canvas",
    fn(pid, btn, btns, cx, cy, shift, trusted) {
      self.handle_canvas_pointer_down(pid, btn, btns, cx, cy, shift, trusted)
    },
  )
  @canvas.host_on_pointer_move_full(
    "gl-canvas",
    fn(pid, btns, cx, cy, dx, dy, locked, trusted) {
      self.handle_pointer_move(pid, btns, cx, cy, dx, dy, locked, trusted)
    },
  )
  @canvas.host_on_pointer_up_full(fn(pid, btn, shift) {
    self.handle_pointer_up(pid, btn, shift)
  })
  @canvas.host_on_pointer_cancel(fn(pid) {
    if self.has_active_pointer && (pid < 0 || pid == self.active_pointer_id) {
      self.release_unlocked_pointer(true)
    } else {
      self.set_break_held_clean(false, false)
    }
  })
  @canvas.host_on_lost_pointer_capture("gl-canvas", fn(pid) {
    if self.has_active_pointer && (pid < 0 || pid == self.active_pointer_id) {
      self.release_unlocked_pointer(true)
    }
  })
}

///|
/// Read-only input debug telemetry snapshot matching `fault_suite.mjs` (`F7`, `F8`, `F9`) & `playtest_bot.mjs`.
fn LiveBrowserApp::input_debug_json(self : LiveBrowserApp) -> String {
  let now = @canvas.host_perf_now_ms()
  let calls_2s = self.prune_lock_calls(now)
  let esc_cd = self.escape_cooldown_remaining_ms(now)
  let dom_locked = self.is_dom_pointer_locked()
  let eff_locked = self.is_effective_pointer_locked()
  let owner = self.compute_input_owner()
  let yaw = nav_safe_finite(@scweb.mc_cam_yaw(), self.cam_yaw)
  let pitch = nav_safe_finite(@scweb.mc_cam_pitch(), self.cam_pitch)
  let tyaw = nav_safe_finite(@scweb.mc_cam_target_yaw(), yaw)
  let tpitch = nav_safe_finite(@scweb.mc_cam_target_pitch(), pitch)
  let combat_locked = self.break_held ||
    json_scan_bool_after(self.last_raw_state, "\"combatPressLocked\":", false)
  let (_, _, p95_ms, _, _, _) = compute_frame_pacing(
    perf_ring_ft,
    self.perf_ring_count,
  )
  "{\"playing\":\{self.playing},\"activeScreen\":\"\{self.active_screen}\",\"flying\":\{self.fly_enabled},\"lockState\":\"\{self.lock_state}\",\"domLocked\":\{dom_locked},\"effectiveLocked\":\{eff_locked},\"rawUnsupportedLatched\":\{self.raw_unsupported_latched},\"voidLockAbandonedUntilSettled\":\{self.void_lock_abandoned_until_settled},\"callsIn2s\":\{calls_2s},\"escapeCooldownMs\":\{esc_cd},\"inputEpoch\":\{self.input_epoch},\"frameSeq\":\{self.frame_seq},\"activeLockRequestId\":\{self.active_lock_request_id},\"inputOwner\":\"\{owner}\",\"focusedSettingsInput\":\"\{self.focused_settings_input}\",\"zombieDetections\":\{self.zombie_detections},\"recoveryCount\":\{self.recovery_count},\"stallHintVisible\":\{self.stall_hint_visible},\"syntheticDomFallbackUsed\":false,\"harnessMode\":false,\"yaw\":\{yaw},\"unwrappedYaw\":\{self.unwrapped_yaw},\"pitch\":\{pitch},\"targetYaw\":\{tyaw},\"targetPitch\":\{tpitch},\"lastSampleMs\":\{self.last_sample_ms},\"frameP95Ms\":\{p95_ms},\"combatPressLocked\":\{combat_locked},\"dragging\":\{self.drag_engaged},\"breakHeld\":\{self.break_held},\"sensitivity\":\{self.mouse_sensitivity},\"invertY\":\{self.invert_y},\"x\":\{self.cam_x},\"y\":\{self.cam_eye_y},\"z\":\{self.cam_z}}"
}
