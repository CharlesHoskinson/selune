///|
/// Camera constants mirrored verbatim from `games/selunecraft/web/main.js` and `webgl.js`.
pub const MAX_PITCH : Double = 1.54

///|
pub const DEFAULT_YAW : Double = 0.0

///|
pub const DEFAULT_PITCH : Double = -0.15

///|
pub const BASE_LOOK_SENSITIVITY : Double = 0.0020

///|
pub const BASE_DRAG_SENSITIVITY : Double = 0.0032

///|
/// Exponential smoothing rate in Hz (`~20 ms` settling, kills mouse polling micro-stutter).
pub const LOOK_SMOOTH_RATE : Double = 48.0

///|
/// Snap threshold in radians (`0.01 mrad`) once smoothed camera converges to target.
pub const LOOK_SNAP_EPS : Double = 1.0e-5

///|
/// Per-event pixel clamp for extreme hardware glitches without dropping fast flick turns.
pub const MAX_LOCKED_DELTA_PX : Double = 450.0

///|
/// Grace window in milliseconds after pointer lock acquisition to drop first nonzero sample
/// and cap eligible motion (`SC2-NAV-012`).
pub const POINTER_LOCK_GRACE_MS : Double = 180.0

///|
/// Per-axis pixel cap during the 180 ms pointer-lock grace window.
pub const POINTER_LOCK_GRACE_CAP_PX : Double = 120.0

///|
/// Per-axis extreme OS warp rejection threshold in pixels (applies during and after grace).
pub const POINTER_LOCK_WARP_REJECT_PX : Double = 600.0

///|
/// Grace-window spike cap alias preserved for backwards compatibility.
pub const POINTER_LOCK_SPIKE_PX : Double = 120.0

///|
pub const DEFAULT_FOV_DEG : Double = 72.0

///|
pub const MIN_FOV_DEG : Double = 60.0

///|
pub const MAX_FOV_DEG : Double = 100.0

///|
pub const SPRINT_FOV_BOOST : Double = 5.0

///|
pub const SPRINT_FOV_SPEED_THRESHOLD : Double = 1.0

///|
pub const FOV_BLEND_RATE : Double = 10.0

///|
pub const BOB_SPEED_THRESHOLD : Double = 0.4

///|
pub const BOB_BLEND_RATE : Double = 10.0

///|
pub const BOB_MAX_HSPEED : Double = 9.5

///|
pub const BOB_PHASE_SCALE : Double = 1.95

///|
pub const BOB_AMP_X : Double = 0.022

///|
pub const BOB_AMP_Y : Double = 0.042

///|
pub const LANDING_TRIGGER_VY : Double = -2.2

///|
pub const LANDING_DIP_MAX : Double = -0.16

///|
pub const LANDING_DIP_SCALE : Double = -0.025

///|
pub const LANDING_DIP_MAX_SPEED : Double = 8.0

///|
pub const LANDING_DIP_DECAY_RATE : Double = 14.0

///|
pub const LANDING_DIP_EPS : Double = 0.0005

///|
pub const DEFAULT_NEAR : Double = 0.08

///|
pub const DEFAULT_FAR : Double = 220.0

///|
const MRAD_SCALE : Double = 1000.0

///|
fn is_finite(v : Double) -> Bool {
  !v.is_nan() && !v.is_inf()
}

///|
fn clamp_double(v : Double, lo : Double, hi : Double) -> Double {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
fn trunc_double(v : Double) -> Double {
  if v >= 0.0 {
    @math.floor(v)
  } else {
    @math.ceil(v)
  }
}

///|
/// Away-from-zero integer quantization for pixel deltas routed into Int formal kernels:
/// preserves exact zero (`0.0 -> 0`), keeps sub-pixel nonzero motion nonzero (`0.25 -> 1`),
/// and preserves exact threshold boundaries (`120.0 -> 120`, `450.0 -> 450`, `600.0 -> 600`,
/// `600.01 -> 601`).
fn px_to_kernel_int(v : Double) -> Int {
  if !is_finite(v) || v == 0.0 {
    0
  } else if v > 1000000.0 {
    1000000
  } else if v < -1000000.0 {
    -1000000
  } else if v > 0.0 {
    @math.ceil(v).to_int()
  } else {
    @math.floor(v).to_int()
  }
}

///|
/// Wrap yaw angle into `[-pi, +pi]` while preserving exact value inside `(-pi, pi)`.
pub fn wrap_yaw(yaw : Double) -> Double {
  if !is_finite(yaw) {
    return DEFAULT_YAW
  }
  let two_pi = 2.0 * @math.PI
  let mut w = yaw - @math.floor((yaw + @math.PI) / two_pi) * two_pi
  if w > @math.PI {
    w = w - two_pi
  } else if w < -@math.PI {
    w = w + two_pi
  }
  if is_finite(w) {
    w
  } else {
    DEFAULT_YAW
  }
}

///|
/// Clamp a pitch angle to proved `[-1.54, +1.54]` rad via `@formal_kernels.clamp_pitch_mrad`,
/// preserving sub-milliradian IEEE-754 precision strictly inside the proved bounds.
pub fn clamp_pitch(pitch : Double) -> Double {
  if !is_finite(pitch) {
    return DEFAULT_PITCH
  }
  let scaled = if pitch > 10000.0 {
    10000000.0
  } else if pitch < -10000.0 {
    -10000000.0
  } else {
    pitch * MRAD_SCALE
  }
  let base_mrad = trunc_double(scaled).to_int()
  let frac_mrad = scaled - base_mrad.to_double()
  let clamped_base = @formal_kernels.clamp_pitch_mrad(base_mrad)
  if clamped_base != base_mrad {
    clamped_base.to_double() / MRAD_SCALE
  } else if frac_mrad > 0.0 &&
    @formal_kernels.clamp_pitch_mrad(base_mrad + 1) == clamped_base {
    clamped_base.to_double() / MRAD_SCALE
  } else if frac_mrad < 0.0 &&
    @formal_kernels.clamp_pitch_mrad(base_mrad - 1) == clamped_base {
    clamped_base.to_double() / MRAD_SCALE
  } else {
    (clamped_base.to_double() + frac_mrad) / MRAD_SCALE
  }
}

///|
/// Clamp a pixel delta to proved `[-450, +450]` px via `@formal_kernels.clamp_delta`,
/// preserving fractional sub-pixel sensitivity strictly inside the proved bounds.
fn clamp_pixel_delta(raw : Double) -> Double {
  if !is_finite(raw) {
    return 0.0
  }
  let bounded = if raw > 1000000.0 {
    1000000.0
  } else if raw < -1000000.0 {
    -1000000.0
  } else {
    raw
  }
  let base_px = trunc_double(bounded).to_int()
  let frac_px = bounded - base_px.to_double()
  let clamped_base = @formal_kernels.clamp_delta(base_px)
  if clamped_base != base_px {
    clamped_base.to_double()
  } else if frac_px > 0.0 &&
    @formal_kernels.clamp_delta(base_px + 1) == clamped_base {
    clamped_base.to_double()
  } else if frac_px < 0.0 &&
    @formal_kernels.clamp_delta(base_px - 1) == clamped_base {
    clamped_base.to_double()
  } else {
    clamped_base.to_double() + frac_px
  }
}

///|
/// Clamp vertical FOV in degrees to proved `[60, 100]` via `@formal_kernels.clamp_fov_deg`,
/// preserving fractional degree settings inside the proved range.
fn clamp_fov_double(fov_deg : Double) -> Double {
  if !is_finite(fov_deg) {
    return DEFAULT_FOV_DEG
  }
  let bounded = if fov_deg > 10000.0 {
    10000.0
  } else if fov_deg < -10000.0 {
    -10000.0
  } else {
    fov_deg
  }
  let base_deg = trunc_double(bounded).to_int()
  let frac_deg = bounded - base_deg.to_double()
  let clamped_base = @formal_kernels.clamp_fov_deg(base_deg)
  if clamped_base != base_deg {
    clamped_base.to_double()
  } else if frac_deg > 0.0 &&
    @formal_kernels.clamp_fov_deg(base_deg + 1) == clamped_base {
    clamped_base.to_double()
  } else if frac_deg < 0.0 &&
    @formal_kernels.clamp_fov_deg(base_deg - 1) == clamped_base {
    clamped_base.to_double()
  } else {
    clamped_base.to_double() + frac_deg
  }
}

///|
/// Compute effective FOV (base + optional `+5` deg sprint boost) strictly through
/// proved `@formal_kernels.clamp_fov_deg` and `@formal_kernels.effective_fov_deg`.
fn effective_fov_double(base_fov : Double, sprinting : Bool) -> Double {
  let clamped_base = clamp_fov_double(base_fov)
  let base_int = @formal_kernels.clamp_fov_deg(@math.floor(clamped_base).to_int())
  let frac = clamped_base - base_int.to_double()
  let eff_int = @formal_kernels.effective_fov_deg(base_int, sprinting)
  if frac > 0.0 {
    let next_base = @formal_kernels.clamp_fov_deg(base_int + 1)
    let next_eff = @formal_kernels.effective_fov_deg(next_base, sprinting)
    if next_eff == eff_int {
      eff_int.to_double()
    } else {
      eff_int.to_double() + frac
    }
  } else {
    eff_int.to_double()
  }
}

///|
/// 64-bit IEEE FPS camera controller owning immediate same-frame heading publication,
/// pointer-lock grace & warp protection, proved delta/pitch/FOV clamping, epoch resets,
/// sprint FOV blending, walk view-bobbing, and landing impact dip.
pub(all) struct CameraController {
  mut yaw : Double
  mut unwrapped_yaw : Double
  mut pitch : Double
  mut target_yaw : Double
  mut target_pitch : Double
  mut base_fov_deg : Double
  mut current_fov_deg : Double
  mut bob_phase : Double
  mut bob_blend : Double
  mut bob_x : Double
  mut bob_y : Double
  mut landing_dip : Double
  mut prev_on_ground : Bool
  mut drop_next_locked_move : Bool
  mut pointer_lock_grace_until_ms : Double
  mut input_epoch : Int
}

///|
/// Complete camera matrices and frustum computed for a single frame.
pub(all) struct CameraMatrices {
  eye_x : Double
  eye_y : Double
  eye_z : Double
  proj : Mat4
  view : Mat4
  view_proj : Mat4
  inv_view_proj : Mat4
  frustum : Frustum
}

///|
/// Create a new `CameraController` at SelûneCraft defaults (`yaw = 0.0`,
/// `pitch = -0.15`, `fov = 72.0 deg`).
pub fn CameraController::new(
  yaw~ : Double = DEFAULT_YAW,
  pitch~ : Double = DEFAULT_PITCH,
  base_fov_deg~ : Double = DEFAULT_FOV_DEG,
) -> CameraController {
  let unwrapped = if is_finite(yaw) { yaw } else { DEFAULT_YAW }
  let wrapped = wrap_yaw(unwrapped)
  let np = clamp_pitch(pitch)
  let fov = if is_finite(base_fov_deg) {
    clamp_fov_double(base_fov_deg)
  } else {
    DEFAULT_FOV_DEG
  }
  {
    yaw: wrapped,
    unwrapped_yaw: unwrapped,
    pitch: np,
    target_yaw: wrapped,
    target_pitch: np,
    base_fov_deg: fov,
    current_fov_deg: fov,
    bob_phase: 0.0,
    bob_blend: 0.0,
    bob_x: 0.0,
    bob_y: 0.0,
    landing_dip: 0.0,
    prev_on_ground: true,
    drop_next_locked_move: false,
    pointer_lock_grace_until_ms: 0.0,
    input_epoch: 0,
  }
}

///|
/// Snap both current and target angles cleanly (used on world load, teleport, respawn).
/// Preserves `unwrapped_yaw` on no-op sync calls (`set_angles(target_yaw, target_pitch)`).
pub fn CameraController::set_angles(
  self : CameraController,
  next_yaw : Double,
  next_pitch : Double,
) -> Unit {
  let ny = if is_finite(next_yaw) { next_yaw } else { DEFAULT_YAW }
  let wrapped = wrap_yaw(ny)
  let np = clamp_pitch(next_pitch)
  if ny != self.target_yaw ||
    np != self.target_pitch ||
    wrapped != self.yaw ||
    np != self.pitch {
    self.unwrapped_yaw = ny
  }
  self.yaw = wrapped
  self.pitch = np
  self.target_yaw = wrapped
  self.target_pitch = np
}

///|
/// Update base FOV setting in degrees (`[60, 100]` via `@formal_kernels.clamp_fov_deg`).
pub fn CameraController::set_base_fov(
  self : CameraController,
  fov_deg : Double,
) -> Unit {
  if !is_finite(fov_deg) {
    return
  }
  self.base_fov_deg = clamp_fov_double(fov_deg)
}

///|
/// Arm the 180 ms pointer-lock grace window and first-nonzero move guard (`SC2-NAV-012`).
pub fn CameraController::on_pointer_lock_acquired(
  self : CameraController,
  now_ms : Double,
) -> Unit {
  self.drop_next_locked_move = true
  self.pointer_lock_grace_until_ms = if is_finite(now_ms) {
    now_ms + POINTER_LOCK_GRACE_MS
  } else {
    POINTER_LOCK_GRACE_MS
  }
}

///|
/// Advance input ownership epoch via `@formal_kernels.nav_reset_epoch`, clearing
/// pending lock-guard state while preserving bounded published camera angles (`SC2-NAV-007`).
pub fn CameraController::reset_input_epoch(
  self : CameraController,
) -> (Int, Bool, Bool) {
  let yaw_mrad = trunc_double(self.yaw * MRAD_SCALE).to_int()
  let yaw_frac = self.yaw - yaw_mrad.to_double() / MRAD_SCALE
  let pitch_mrad = @formal_kernels.clamp_pitch_mrad(
    trunc_double(self.pitch * MRAD_SCALE).to_int(),
  )
  let pitch_frac = self.pitch - pitch_mrad.to_double() / MRAD_SCALE
  let (next_epoch, kept_yaw_mrad, kept_pitch_mrad, held_cleared, press_cleared) = @formal_kernels.nav_reset_epoch(
    self.input_epoch,
    yaw_mrad,
    pitch_mrad,
  )
  self.input_epoch = next_epoch
  self.drop_next_locked_move = false
  self.pointer_lock_grace_until_ms = 0.0
  let kept_yaw = wrap_yaw(kept_yaw_mrad.to_double() / MRAD_SCALE + yaw_frac)
  let kept_pitch = clamp_pitch(
    kept_pitch_mrad.to_double() / MRAD_SCALE + pitch_frac,
  )
  self.yaw = kept_yaw
  self.target_yaw = kept_yaw
  self.pitch = kept_pitch
  self.target_pitch = kept_pitch
  (next_epoch, held_cleared, press_cleared)
}

///|
/// Clear pointer-lock guard state and advance input epoch when pointer lock is released.
pub fn CameraController::on_pointer_lock_released(
  self : CameraController,
) -> Unit {
  let _ = self.reset_input_epoch()
}

///|
/// Apply bounded pixel deltas `(mx, my)` directly through `@formal_kernels.nav_frame_heading`,
/// `@formal_kernels.apply_pitch_step_mrad`, `@formal_kernels.clamp_delta`, and
/// `@formal_kernels.clamp_pitch_mrad`, publishing same-frame wrapped `yaw`, continuous
/// `unwrapped_yaw`, and clamped `pitch` with zero smoothing lag (`SC2-NAV-001/009`).
fn CameraController::apply_heading_step(
  self : CameraController,
  mx : Double,
  my : Double,
  sens_rad_per_px : Double,
  invert_y : Bool,
  sample_epoch : Int,
) -> Bool {
  let safe_sens_rad = if is_finite(sens_rad_per_px) && sens_rad_per_px > 0.0 {
    sens_rad_per_px
  } else {
    0.0
  }
  let cur_yaw_mrad = trunc_double(self.yaw * MRAD_SCALE).to_int()
  let cur_yaw_frac = self.yaw - cur_yaw_mrad.to_double() / MRAD_SCALE
  let cur_pitch_mrad = @formal_kernels.clamp_pitch_mrad(
    trunc_double(self.pitch * MRAD_SCALE).to_int(),
  )
  let cur_pitch_frac = self.pitch - cur_pitch_mrad.to_double() / MRAD_SCALE

  let ix = trunc_double(mx).to_int()
  let iy = trunc_double(my).to_int()
  let sens_mrad_f = safe_sens_rad * MRAD_SCALE
  let sens_int = if sens_mrad_f <= 0.0 {
    0
  } else if sens_mrad_f >= 10.0 {
    10
  } else {
    @math.floor(sens_mrad_f).to_int()
  }

  let (k_yaw_mrad, k_pitch_mrad, applied) = @formal_kernels.nav_frame_heading(
    cur_yaw_mrad,
    cur_pitch_mrad,
    ix,
    iy,
    sens_int,
    invert_y,
    sample_epoch,
    self.input_epoch,
  )
  if !applied {
    return false
  }

  // Exact yaw update rooted in nav_frame_heading's wrapped milliradians plus fractional residual.
  let k_cdx = @formal_kernels.clamp_delta(ix)
  let raw_k_yaw = cur_yaw_mrad - k_cdx * sens_int
  let wrap_turns = (raw_k_yaw - k_yaw_mrad) / 6283
  let exact_yaw_delta = -mx * safe_sens_rad
  let kernel_yaw_delta = -(k_cdx * sens_int).to_double() / MRAD_SCALE
  let rem_yaw_rad = exact_yaw_delta - kernel_yaw_delta
  let wrap_corr = wrap_turns.to_double() * (2.0 * @math.PI - 6.283)
  let next_yaw = wrap_yaw(
    k_yaw_mrad.to_double() / MRAD_SCALE - wrap_corr + cur_yaw_frac + rem_yaw_rad,
  )
  let applied_yaw_delta = (k_yaw_mrad - cur_yaw_mrad + wrap_turns * 6283).to_double() /
    MRAD_SCALE +
    rem_yaw_rad
  let next_unwrapped = self.unwrapped_yaw + applied_yaw_delta
  self.unwrapped_yaw = if is_finite(next_unwrapped) {
    next_unwrapped
  } else {
    next_yaw
  }

  // Exact pitch update rooted in nav_frame_heading + apply_pitch_step_mrad + clamp_pitch_mrad.
  let k_cdy = @formal_kernels.clamp_delta(iy)
  let y_sign = if invert_y { 1.0 } else { -1.0 }
  let raw_k_pitch = if invert_y {
    cur_pitch_mrad + k_cdy * sens_int
  } else {
    cur_pitch_mrad - k_cdy * sens_int
  }
  let exact_pitch_delta = y_sign * (my * safe_sens_rad)
  let kernel_pitch_delta = y_sign * (k_cdy * sens_int).to_double() / MRAD_SCALE
  let raw_rem_pitch = exact_pitch_delta - kernel_pitch_delta
  let bounded_rem_pitch = clamp_double(raw_rem_pitch, -10.0, 10.0)
  let rem_whole_mrad = trunc_double(bounded_rem_pitch * MRAD_SCALE).to_int()
  let rem_pitch_sub = bounded_rem_pitch - rem_whole_mrad.to_double() / MRAD_SCALE

  let mut pitch_mrad_acc = k_pitch_mrad
  let mut pitch_saturated = k_pitch_mrad != raw_k_pitch
  let mut rem_mrad_left = if rem_whole_mrad > 3200 {
    3200
  } else if rem_whole_mrad < -3200 {
    -3200
  } else {
    rem_whole_mrad
  }
  // Always invoke proved apply_pitch_step_mrad on the runtime hot path.
  let step0 = if rem_mrad_left > 450 {
    450
  } else if rem_mrad_left < -450 {
    -450
  } else {
    rem_mrad_left
  }
  let next0 = @formal_kernels.apply_pitch_step_mrad(
    pitch_mrad_acc,
    step0,
    1,
    true,
  )
  if next0 != pitch_mrad_acc + step0 {
    pitch_saturated = true
  }
  pitch_mrad_acc = next0
  rem_mrad_left = rem_mrad_left - step0
  while rem_mrad_left != 0 && !pitch_saturated {
    let chunk = if rem_mrad_left > 450 {
      450
    } else if rem_mrad_left < -450 {
      -450
    } else {
      rem_mrad_left
    }
    let next_p = @formal_kernels.apply_pitch_step_mrad(
      pitch_mrad_acc,
      chunk,
      1,
      true,
    )
    if next_p != pitch_mrad_acc + chunk {
      pitch_saturated = true
    }
    pitch_mrad_acc = next_p
    rem_mrad_left = rem_mrad_left - chunk
  }
  let next_pitch = if pitch_saturated {
    @formal_kernels.clamp_pitch_mrad(pitch_mrad_acc).to_double() / MRAD_SCALE
  } else {
    clamp_pitch(
      pitch_mrad_acc.to_double() / MRAD_SCALE + cur_pitch_frac + rem_pitch_sub,
    )
  }

  self.yaw = next_yaw
  self.target_yaw = next_yaw
  self.pitch = next_pitch
  self.target_pitch = next_pitch
  true
}

///|
/// Epoch-gated pointer-locked `mousemove` delta apply routed through
/// `@formal_kernels.nav_zero_sample_step`, `@formal_kernels.nav_frame_heading`,
/// `@formal_kernels.apply_pitch_step_mrad`, `@formal_kernels.clamp_delta`, and
/// `@formal_kernels.clamp_pitch_mrad`.
/// Enforces (`SC2-NAV-001/009/012`):
/// 1. Stale epoch samples are rejected without spending `drop_next_locked_move`,
/// 2. Non-finite and `(0.0, 0.0)` samples are ignored BEFORE spending `drop_next_locked_move`,
/// 3. Extreme warps `|raw| > 600 px` are rejected both during and after grace,
/// 4. During the 180 ms grace window, first finite nonzero sample is dropped; subsequent
///    eligible motion is capped to `±120 px`,
/// 5. After grace, the first-sample guard expires and eligible motion clamps to `±450 px`,
/// 6. Same-frame wrapped `yaw` (`[-pi, pi]`), continuous `unwrapped_yaw`, and clamped `pitch`
///    (`[-1.54, 1.54]`) are published immediately without smoothing lag.
pub fn CameraController::apply_locked_mouse_delta_in_epoch(
  self : CameraController,
  raw_x : Double,
  raw_y : Double,
  now_ms : Double,
  sensitivity : Double,
  invert_y : Bool,
  sample_epoch : Int,
) -> Bool {
  if sample_epoch != self.input_epoch {
    let (_, _, applied) = @formal_kernels.nav_frame_heading(
      0,
      0,
      0,
      0,
      0,
      invert_y,
      sample_epoch,
      self.input_epoch,
    )
    return applied
  }
  let finite = is_finite(raw_x) &&
    is_finite(raw_y) &&
    is_finite(now_ms) &&
    is_finite(sensitivity)
  let in_grace = is_finite(now_ms) && now_ms < self.pointer_lock_grace_until_ms
  let q_dx = px_to_kernel_int(raw_x)
  let q_dy = px_to_kernel_int(raw_y)
  let (k_cx, k_cy, next_drop, accepted) = @formal_kernels.nav_zero_sample_step(
    q_dx,
    q_dy,
    finite,
    in_grace,
    self.drop_next_locked_move,
  )
  self.drop_next_locked_move = if in_grace { next_drop } else { false }
  if !accepted {
    return false
  }
  let mx = if q_dx == k_cx { raw_x } else { k_cx.to_double() }
  let my = if q_dy == k_cy { raw_y } else { k_cy.to_double() }
  self.apply_heading_step(
    mx,
    my,
    BASE_LOOK_SENSITIVITY * sensitivity,
    invert_y,
    sample_epoch,
  )
}

///|
/// Apply a raw pointer-locked `mousemove` delta `(raw_x, raw_y)` at timestamp `now_ms`
/// in the controller's current `input_epoch`.
pub fn CameraController::apply_locked_mouse_delta(
  self : CameraController,
  raw_x : Double,
  raw_y : Double,
  now_ms : Double,
  sensitivity : Double,
  invert_y : Bool,
) -> Bool {
  self.apply_locked_mouse_delta_in_epoch(
    raw_x,
    raw_y,
    now_ms,
    sensitivity,
    invert_y,
    self.input_epoch,
  )
}

///|
/// Epoch-gated unlocked drag-look delta `(dx, dy)` using `BASE_DRAG_SENSITIVITY` and
/// proved `±450 px` clamp via `@formal_kernels.clamp_delta` and `nav_frame_heading`.
pub fn CameraController::apply_drag_delta_in_epoch(
  self : CameraController,
  dx : Double,
  dy : Double,
  sensitivity : Double,
  invert_y : Bool,
  sample_epoch : Int,
) -> Bool {
  if sample_epoch != self.input_epoch {
    let (_, _, applied) = @formal_kernels.nav_frame_heading(
      0,
      0,
      0,
      0,
      0,
      invert_y,
      sample_epoch,
      self.input_epoch,
    )
    return applied
  }
  if !is_finite(dx) || !is_finite(dy) || !is_finite(sensitivity) {
    return false
  }
  if dx == 0.0 && dy == 0.0 {
    return false
  }
  let cx = clamp_pixel_delta(dx)
  let cy = clamp_pixel_delta(dy)
  self.apply_heading_step(
    cx,
    cy,
    BASE_DRAG_SENSITIVITY * sensitivity,
    invert_y,
    sample_epoch,
  )
}

///|
/// Apply unlocked drag-look delta `(dx, dy)` using `BASE_DRAG_SENSITIVITY` and `±450px` clamp.
pub fn CameraController::apply_drag_delta(
  self : CameraController,
  dx : Double,
  dy : Double,
  sensitivity : Double,
  invert_y : Bool,
) -> Bool {
  self.apply_drag_delta_in_epoch(
    dx,
    dy,
    sensitivity,
    invert_y,
    self.input_epoch,
  )
}

///|
/// Add direct radian deltas immediately to yaw (`wrapped` + `unwrapped_yaw`) and clamped `pitch`.
pub fn CameraController::add_look_radians(
  self : CameraController,
  dyaw : Double,
  dpitch : Double,
) -> Unit {
  if is_finite(dyaw) {
    let next_unwrapped = self.unwrapped_yaw + dyaw
    let next_yaw = wrap_yaw(self.target_yaw + dyaw)
    self.unwrapped_yaw = if is_finite(next_unwrapped) {
      next_unwrapped
    } else {
      next_yaw
    }
    self.target_yaw = next_yaw
    self.yaw = next_yaw
  }
  if is_finite(dpitch) {
    let next_pitch = clamp_pitch(self.target_pitch + dpitch)
    self.target_pitch = next_pitch
    self.pitch = next_pitch
  }
}

///|
/// Immediately publish same-frame target heading without smoothing lag (`SC2-NAV-001/009`).
pub fn CameraController::step_look(
  self : CameraController,
  dt_sec : Double,
) -> Unit {
  if !is_finite(dt_sec) || dt_sec < 0.0 {
    return
  }
  let ny = wrap_yaw(self.target_yaw)
  let np = clamp_pitch(self.target_pitch)
  self.target_yaw = ny
  self.yaw = ny
  self.target_pitch = np
  self.pitch = np
}

///|
/// Trigger a landing camera dip directly from vertical impact velocity `est_vy` (`< -2.2`).
pub fn CameraController::trigger_landing_dip(
  self : CameraController,
  est_vy : Double,
) -> Unit {
  if !is_finite(est_vy) || est_vy >= LANDING_TRIGGER_VY {
    return
  }
  let speed = est_vy.abs()
  let clamped_speed = if speed < LANDING_DIP_MAX_SPEED {
    speed
  } else {
    LANDING_DIP_MAX_SPEED
  }
  let dip = LANDING_DIP_SCALE * clamped_speed
  self.landing_dip = if dip > LANDING_DIP_MAX { dip } else { LANDING_DIP_MAX }
}

///|
/// Advance landing dip, view bobbing (`bob_x`, `bob_y`), and sprint FOV blend (`+5 deg`).
/// Mirrors `web/main.js` lines 1714–1734 and 1770–1771.
pub fn CameraController::step_motion(
  self : CameraController,
  dt_sec : Double,
  can_move : Bool,
  on_ground : Bool,
  flying : Bool,
  in_water : Bool,
  sprinting : Bool,
  h_speed : Double,
  est_vy : Double,
) -> Unit {
  if !is_finite(dt_sec) || dt_sec <= 0.0 {
    return
  }
  let safe_h_speed = if is_finite(h_speed) && h_speed > 0.0 {
    h_speed
  } else {
    0.0
  }
  let safe_vy = if is_finite(est_vy) { est_vy } else { 0.0 }

  if !self.prev_on_ground &&
    on_ground &&
    !flying &&
    !in_water &&
    safe_vy < LANDING_TRIGGER_VY {
    self.trigger_landing_dip(safe_vy)
  }
  self.landing_dip = self.landing_dip *
    @math.exp(-LANDING_DIP_DECAY_RATE * dt_sec)
  if self.landing_dip.abs() < LANDING_DIP_EPS {
    self.landing_dip = 0.0
  }

  let moving_on_ground = can_move &&
    on_ground &&
    !flying &&
    safe_h_speed > BOB_SPEED_THRESHOLD
  let bob_target = if moving_on_ground { 1.0 } else { 0.0 }
  let bob_alpha = clamp_double(dt_sec * BOB_BLEND_RATE, 0.0, 1.0)
  self.bob_blend = self.bob_blend + (bob_target - self.bob_blend) * bob_alpha
  if moving_on_ground {
    let capped_speed = if safe_h_speed < BOB_MAX_HSPEED {
      safe_h_speed
    } else {
      BOB_MAX_HSPEED
    }
    self.bob_phase = self.bob_phase + dt_sec * capped_speed * BOB_PHASE_SCALE
  }
  self.bob_x = @math.cos(self.bob_phase) * BOB_AMP_X * self.bob_blend
  self.bob_y = @math.sin(self.bob_phase * 2.0) * BOB_AMP_Y * self.bob_blend

  let sprinting_now = can_move &&
    !flying &&
    sprinting &&
    safe_h_speed > SPRINT_FOV_SPEED_THRESHOLD
  let target_fov = effective_fov_double(self.base_fov_deg, sprinting_now)
  let fov_alpha = clamp_double(dt_sec * FOV_BLEND_RATE, 0.0, 1.0)
  self.current_fov_deg = clamp_fov_double(
    self.current_fov_deg + (target_fov - self.current_fov_deg) * fov_alpha,
  )

  self.prev_on_ground = on_ground
}

///|
/// Convenience single-frame update: look smoothing followed by motion juice.
pub fn CameraController::step(
  self : CameraController,
  dt_sec : Double,
  can_move : Bool,
  on_ground : Bool,
  flying : Bool,
  in_water : Bool,
  sprinting : Bool,
  h_speed : Double,
  est_vy : Double,
) -> Unit {
  self.step_look(dt_sec)
  self.step_motion(
    dt_sec, can_move, on_ground, flying, in_water, sprinting, h_speed, est_vy,
  )
}

///|
/// Unit forward vector of the smoothed camera.
pub fn CameraController::forward(
  self : CameraController,
) -> (Double, Double, Double) {
  look_forward(self.yaw, self.pitch)
}

///|
/// Horizontal camera right vector of the smoothed camera.
pub fn CameraController::right(
  self : CameraController,
) -> (Double, Double, Double) {
  look_right(self.yaw)
}

///|
/// Compute world-space camera eye position including lateral bob, vertical bob, and landing dip.
/// Mirrors `web/webgl.js` lines 1420–1426.
pub fn CameraController::eye_position(
  self : CameraController,
  player_x : Double,
  player_eye_y : Double,
  player_z : Double,
) -> (Double, Double, Double) {
  let (rx, _ry, rz) = look_right(self.yaw)
  (
    player_x + rx * self.bob_x,
    player_eye_y + self.bob_y + self.landing_dip,
    player_z + rz * self.bob_x,
  )
}

///|
/// Build `proj`, `view`, `view_proj`, `inv_view_proj`, and Gribb–Hartmann `frustum`
/// from the smoothed camera state and player position.
pub fn CameraController::build_matrices(
  self : CameraController,
  player_x : Double,
  player_eye_y : Double,
  player_z : Double,
  aspect : Double,
  near~ : Double = DEFAULT_NEAR,
  far~ : Double = DEFAULT_FAR,
) -> CameraMatrices {
  let (eye_x, eye_y, eye_z) = self.eye_position(
    player_x, player_eye_y, player_z,
  )
  let proj = Mat4::perspective(
    deg_to_rad(self.current_fov_deg),
    aspect,
    near,
    far,
  )
  let view = Mat4::look_at_fps(eye_x, eye_y, eye_z, self.yaw, self.pitch)
  let view_proj = proj.mul(view)
  let inv_view_proj = view_proj.invert()
  let frustum = Frustum::from_view_proj(view_proj)
  { eye_x, eye_y, eye_z, proj, view, view_proj, inv_view_proj, frustum, }
}
