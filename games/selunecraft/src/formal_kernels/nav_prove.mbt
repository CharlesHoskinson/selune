///|
/// SelûneCraft Formal Z3-Proved Navigation, Input, Physics & Frame-Budget Kernel.
/// Pure integer/boolean arithmetic (zero imports) matching `CELL15-SHARED-CONTRACTS.md`.
/// Cell 01 replaces these compilable stubs with full `where { proof_require/proof_ensure }`
/// Z3-discharged contracts verified under both default and machine-int preludes.

///|
pub fn nav_lock_policy(
  has_activation : Bool,
  want_raw : Bool,
  raw_unsupported : Bool,
  pending : Bool,
  calls_in_2s : Int,
  escape_cooldown_remaining_ms : Int,
) -> Int {
  if !has_activation || pending || calls_in_2s >= 9 || escape_cooldown_remaining_ms > 0 {
    0
  } else if want_raw && !raw_unsupported {
    2
  } else {
    1
  }
}

///|
pub fn nav_zero_sample_step(
  raw_dx : Int,
  raw_dy : Int,
  is_finite : Bool,
  in_grace : Bool,
  drop_first_nonzero : Bool,
) -> (Int, Int, Bool, Bool) {
  if !is_finite || (raw_dx == 0 && raw_dy == 0) {
    (0, 0, drop_first_nonzero, false)
  } else if raw_dx < -600 || raw_dx > 600 || raw_dy < -600 || raw_dy > 600 {
    (0, 0, drop_first_nonzero, false)
  } else if in_grace && drop_first_nonzero {
    (0, 0, false, false)
  } else if in_grace {
    let cx = if raw_dx < -120 { -120 } else if raw_dx > 120 { 120 } else { raw_dx }
    let cy = if raw_dy < -120 { -120 } else if raw_dy > 120 { 120 } else { raw_dy }
    (cx, cy, false, true)
  } else {
    (clamp_delta(raw_dx), clamp_delta(raw_dy), false, true)
  }
}

///|
pub fn nav_frame_heading(
  yaw_mrad : Int,
  pitch_mrad : Int,
  dx : Int,
  dy : Int,
  sens_mrad_per_px : Int,
  invert_y : Bool,
  sample_epoch : Int,
  current_epoch : Int,
) -> (Int, Int, Bool) {
  if sample_epoch != current_epoch {
    (yaw_mrad, clamp_pitch_mrad(pitch_mrad), false)
  } else {
    let cdx = clamp_delta(dx)
    let raw_yaw = yaw_mrad - cdx * sens_mrad_per_px
    let rem = raw_yaw % 6283
    let wrapped = if rem > 3141 {
      rem - 6283
    } else if rem < -3141 {
      rem + 6283
    } else {
      rem
    }
    let next_pitch = apply_pitch_step_mrad(
      clamp_pitch_mrad(pitch_mrad),
      dy,
      if sens_mrad_per_px < 0 { 0 } else if sens_mrad_per_px > 10 { 10 } else { sens_mrad_per_px },
      invert_y,
    )
    (wrapped, next_pitch, true)
  }
}

///|
pub fn nav_reset_epoch(
  current_epoch : Int,
  yaw_mrad : Int,
  pitch_mrad : Int,
) -> (Int, Int, Int, Bool, Bool) {
  let next_epoch = if current_epoch < 0 { 1 } else { current_epoch + 1 }
  (next_epoch, yaw_mrad, clamp_pitch_mrad(pitch_mrad), true, true)
}

///|
pub fn budgeted_slice_admit(
  used_us : Int,
  cost_us : Int,
  budget_us : Int,
) -> (Int, Bool) {
  if used_us < 0 || cost_us < 0 || budget_us < 0 {
    (used_us, false)
  } else if used_us + cost_us <= budget_us {
    (used_us + cost_us, true)
  } else {
    (used_us, false)
  }
}

///|
pub fn water_exit_clearance(
  in_water : Bool,
  jump_held : Bool,
  player_y_mm : Int,
  bank_top_mm : Int,
  headroom_clear : Bool,
  wall_blocked : Bool,
) -> (Int, Bool) {
  let diff = bank_top_mm - player_y_mm
  if in_water && jump_held && headroom_clear && !wall_blocked && diff >= 0 && diff <= 1600 {
    (5200, true)
  } else {
    (0, false)
  }
}
