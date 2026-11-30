///|
/// SelûneCraft Formal Z3-Proved Audio, OST Director & SFX Kernel.
/// Pure integer/boolean arithmetic (zero imports) matching `CELL15-SHARED-CONTRACTS.md`.
/// Cell 02 replaces these compilable stubs with full `where { proof_require/proof_ensure }`
/// Z3-discharged contracts verified under both default and machine-int preludes.

///|
pub fn audio_reduce_event(
  current_attempt : Int,
  event_attempt : Int,
  ctx_running : Bool,
  deck_playing : Bool,
  event_kind : Int,
) -> (Bool, Bool, Bool) {
  if event_attempt != current_attempt {
    (ctx_running, deck_playing, false)
  } else if event_kind == 1 {
    (true, deck_playing, true)
  } else if event_kind == 2 {
    (false, deck_playing, true)
  } else if event_kind == 3 {
    (ctx_running, true, true)
  } else if event_kind == 4 {
    (ctx_running, false, true)
  } else {
    (ctx_running, deck_playing, false)
  }
}

///|
pub fn audio_probe_step(
  zero_windows : Int,
  current_route_match : Bool,
  elapsed_after_grace : Bool,
  ost_rms_positive : Bool,
  recovery_tried : Bool,
) -> (Int, Bool) {
  if !current_route_match || !elapsed_after_grace {
    (zero_windows, false)
  } else if ost_rms_positive {
    (0, false)
  } else {
    let next = if zero_windows < 0 { 1 } else if zero_windows < 3 { zero_windows + 1 } else { 3 }
    (next, next >= 3 && !recovery_tried)
  }
}

///|
pub fn audio_next_action(
  phase : Int,
  elapsed_ms : Int,
  deadline_ms : Int,
  muted : Bool,
  retries_used : Int,
  max_retries : Int,
) -> Int {
  if muted {
    0
  } else if elapsed_ms < deadline_ms {
    phase
  } else if retries_used < max_retries {
    6
  } else {
    1
  }
}

///|
pub fn audio_prompt_visible(
  wants_music : Bool,
  muted : Bool,
  status : Int,
  has_qualified_signal : Bool,
) -> Bool {
  if !wants_music || muted {
    false
  } else if status == 5 && has_qualified_signal {
    false
  } else {
    true
  }
}

///|
pub fn ost_switch_allowed(
  elapsed_since_commit_ms : Int,
  confirm_ms : Int,
  urgent : Bool,
  fade_active : Bool,
  adaptive_in_60s : Int,
  biome_in_60s : Int,
  is_biome_switch : Bool,
) -> Bool {
  let min_dwell = if urgent { 8000 } else { 20000 }
  !fade_active &&
  confirm_ms >= 6000 &&
  elapsed_since_commit_ms >= min_dwell &&
  adaptive_in_60s < 3 &&
  (!is_biome_switch || urgent || biome_in_60s < 2)
}

///|
pub fn biome_hysteresis_step(
  temp_milli : Int,
  moist_milli : Int,
  prev_biome : Int,
) -> Int {
  if prev_biome == 1 {
    if temp_milli <= 405 {
      1
    } else if temp_milli > 685 && moist_milli < 495 {
      2
    } else {
      0
    }
  } else if prev_biome == 2 {
    if temp_milli >= 595 && moist_milli <= 585 {
      2
    } else if temp_milli < 315 {
      1
    } else {
      0
    }
  } else if temp_milli < 315 {
    1
  } else if temp_milli > 685 && moist_milli < 495 {
    2
  } else {
    0
  }
}

///|
pub fn ost_single_flight(
  current_attempt : Int,
  pending_attempt : Int,
  event_attempt : Int,
  old_deck_active : Bool,
  event_kind : Int,
) -> (Int, Bool, Bool) {
  if event_kind == 0 {
    if pending_attempt == current_attempt && current_attempt > 0 {
      (pending_attempt, old_deck_active, false)
    } else {
      (current_attempt, old_deck_active, true)
    }
  } else if event_attempt != pending_attempt {
    (pending_attempt, old_deck_active, false)
  } else if event_kind == 1 {
    (0, false, false)
  } else {
    (0, old_deck_active, false)
  }
}

///|
pub fn equal_power_mix_envelope(progress_milli : Int) -> (Int, Int) {
  let t = if progress_milli < 0 { 0 } else if progress_milli > 1000 { 1000 } else { progress_milli }
  // 8-segment piecewise-linear approximation of cos(t*pi/2), sin(t*pi/2) within 1% power
  if t <= 125 {
    (1000 - t * 2 / 10, t * 156 / 100)
  } else if t <= 250 {
    let u = t - 125
    (981 - u * 46 / 100, 195 + u * 150 / 100)
  } else if t <= 375 {
    let u = t - 250
    (924 - u * 74 / 100, 383 + u * 138 / 100)
  } else if t <= 500 {
    let u = t - 375
    (831 - u * 99 / 100, 556 + u * 121 / 100)
  } else if t <= 625 {
    let u = t - 500
    (707 - u * 121 / 100, 707 + u * 99 / 100)
  } else if t <= 750 {
    let u = t - 625
    (556 - u * 138 / 100, 831 + u * 74 / 100)
  } else if t <= 875 {
    let u = t - 750
    (383 - u * 150 / 100, 924 + u * 46 / 100)
  } else {
    let u = t - 875
    (195 - u * 156 / 100, 981 + u * 15 / 100)
  }
}

///|
pub fn lufs_trim_delta(ref_lufs_milli : Int, measured_lufs_milli : Int) -> Int {
  let d = ref_lufs_milli - measured_lufs_milli
  if d < -15000 {
    -15000
  } else if d > 6000 {
    6000
  } else {
    d
  }
}

///|
pub fn headroom_plan(
  master_milli : Int,
  downstream_boost_milli : Int,
  limiter_thresh_milli_db : Int,
  limiter_ratio : Int,
) -> (Int, Int, Bool) {
  let m = if master_milli < 0 { 0 } else if master_milli > 1000 { 1000 } else { master_milli }
  let ok = downstream_boost_milli <= 1000 &&
    limiter_thresh_milli_db <= -1500 &&
    limiter_ratio >= 12
  (m, 1000, ok)
}

///|
pub fn step_footstep_with_grace(
  walk_accum_mm : Int,
  horiz_dist_mm : Int,
  air_frames : Int,
  active : Bool,
  on_ground : Bool,
  in_water : Bool,
  flying : Bool,
) -> (Int, Int, Bool) {
  if !active || flying {
    (0, 0, false)
  } else if on_ground || in_water {
    let (na, fired) = step_footstep_stride(
      walk_accum_mm,
      horiz_dist_mm,
      true,
      on_ground,
      in_water,
      false,
    )
    (na, 0, fired)
  } else if air_frames < 4 {
    (walk_accum_mm, air_frames + 1, false)
  } else {
    (0, 4, false)
  }
}

///|
pub fn validate_panner_coords_mm(
  x_mm : Int,
  y_mm : Int,
  z_mm : Int,
  ref_dist_mm : Int,
  max_dist_mm : Int,
  rolloff_milli : Int,
) -> Bool {
  -1000000 <= x_mm &&
  x_mm <= 1000000 &&
  -1000000 <= y_mm &&
  y_mm <= 1000000 &&
  -1000000 <= z_mm &&
  z_mm <= 1000000 &&
  ref_dist_mm > 0 &&
  ref_dist_mm < max_dist_mm &&
  rolloff_milli >= 0
}

///|
pub fn listener_sync_valid(
  listener_frame : Int,
  current_frame : Int,
  listener_epoch : Int,
  current_epoch : Int,
  listener_finite : Bool,
  source_finite : Bool,
  player_origin : Bool,
) -> (Bool, Bool) {
  if player_origin {
    (false, true)
  } else if listener_frame == current_frame &&
    listener_epoch == current_epoch &&
    listener_finite &&
    source_finite {
    (true, true)
  } else {
    (false, false)
  }
}

///|
pub fn sfx_queue_step(
  queue_len : Int,
  queue_cap : Int,
  ctx_running : Bool,
  event_expired : Bool,
  already_terminal : Bool,
) -> (Int, Int) {
  if already_terminal {
    (queue_len, 0)
  } else if event_expired {
    (queue_len, 3)
  } else if ctx_running {
    (queue_len, 1)
  } else if queue_len < queue_cap {
    (queue_len + 1, 2)
  } else {
    (queue_len, 4)
  }
}
