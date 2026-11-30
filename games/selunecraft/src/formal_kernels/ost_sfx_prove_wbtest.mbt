///|
/// Comprehensive unit tests for all 14 Z3-proved Audio, OST Director & SFX
/// kernels in `ost_sfx_prove.mbt` (`CELL15-SHARED-CONTRACTS.md`, Section 1).

///|
test "audio_reduce_event stale isolation and independent flags" {
  // Stale attempt never mutates context or deck flags for any event kind
  for kind in 0..<=5 {
    assert_eq(audio_reduce_event(2, 1, false, false, kind), (false, false, false))
    assert_eq(audio_reduce_event(2, 1, true, false, kind), (true, false, false))
    assert_eq(audio_reduce_event(2, 1, false, true, kind), (false, true, false))
    assert_eq(audio_reduce_event(2, 1, true, true, kind), (true, true, false))
  }

  // Current attempt updates ctx (1/2) independently of deck
  assert_eq(audio_reduce_event(3, 3, false, false, 1), (true, false, true))
  assert_eq(audio_reduce_event(3, 3, false, true, 1), (true, true, true))
  assert_eq(audio_reduce_event(3, 3, true, false, 2), (false, false, true))
  assert_eq(audio_reduce_event(3, 3, true, true, 2), (false, true, true))

  // Current attempt updates deck (3/4) independently of ctx
  assert_eq(audio_reduce_event(3, 3, false, false, 3), (false, true, true))
  assert_eq(audio_reduce_event(3, 3, true, false, 3), (true, true, true))
  assert_eq(audio_reduce_event(3, 3, false, true, 4), (false, false, true))
  assert_eq(audio_reduce_event(3, 3, true, true, 4), (true, false, true))

  // Unknown event kinds reject without mutating state
  assert_eq(audio_reduce_event(3, 3, true, false, 0), (true, false, false))
  assert_eq(audio_reduce_event(3, 3, false, true, -1), (false, true, false))
  assert_eq(audio_reduce_event(3, 3, true, true, 5), (true, true, false))
}

///|
test "audio_probe_step grace, stale route, and bounded single recovery" {
  // Stale route or pre-grace ticks preserve zero_windows even if ost_rms_positive
  assert_eq(audio_probe_step(2, false, true, false, false), (2, false))
  assert_eq(audio_probe_step(2, false, true, true, false), (2, false))
  assert_eq(audio_probe_step(2, true, false, false, false), (2, false))
  assert_eq(audio_probe_step(2, true, false, true, false), (2, false))
  assert_eq(audio_probe_step(2, false, false, false, false), (2, false))

  // Three consecutive eligible zero windows arm recovery exactly on the 3rd
  let (z1, t1) = audio_probe_step(0, true, true, false, false)
  assert_eq((z1, t1), (1, false))
  let (z2, t2) = audio_probe_step(z1, true, true, false, false)
  assert_eq((z2, t2), (2, false))
  let (z3, t3) = audio_probe_step(z2, true, true, false, false)
  assert_eq((z3, t3), (3, true))

  // Once recovery_tried is true, additional zero windows saturate without re-triggering
  assert_eq(audio_probe_step(z3, true, true, false, true), (3, false))
  assert_eq(audio_probe_step(2, true, true, false, true), (3, false))

  // Eligible positive OST RMS clears zero streak
  assert_eq(audio_probe_step(1, true, true, true, false), (0, false))
  assert_eq(audio_probe_step(3, true, true, true, true), (0, false))
}

///|
test "audio_next_action explicit mute, deadlines, and bounded retries" {
  // Explicit mute always forces phase 0
  for phase in 0..<=6 {
    assert_eq(audio_next_action(phase, 0, 5000, true, 0, 2), 0)
    assert_eq(audio_next_action(phase, 5000, 5000, true, 0, 2), 0)
    assert_eq(audio_next_action(phase, 9000, 5000, true, 2, 2), 0)
  }

  // Before deadline holds current phase
  for phase in 0..<=6 {
    assert_eq(audio_next_action(phase, 0, 5000, false, 0, 2), phase)
    assert_eq(audio_next_action(phase, 4999, 5000, false, 0, 2), phase)
  }

  // At or past deadline with retry budget offers Retry (6)
  assert_eq(audio_next_action(2, 5000, 5000, false, 0, 2), 6)
  assert_eq(audio_next_action(3, 5001, 5000, false, 1, 2), 6)

  // Exhausted retry budget drops to NeedsGesture (1)
  assert_eq(audio_next_action(3, 5000, 5000, false, 2, 2), 1)
  assert_eq(audio_next_action(6, 8000, 5000, false, 3, 2), 1)
  assert_eq(audio_next_action(2, 0, 0, false, 0, 0), 1)
}

///|
test "audio_prompt_visible direct unverified and verified gating" {
  // Disabled music or mute always hides prompt
  for status in 0..<=6 {
    assert_false(audio_prompt_visible(false, false, status, false))
    assert_false(audio_prompt_visible(false, false, status, true))
    assert_false(audio_prompt_visible(true, true, status, false))
    assert_false(audio_prompt_visible(true, true, status, true))
  }

  // DirectUnverified (4) keeps prompt reachable even if signal flag were true
  assert_true(audio_prompt_visible(true, false, 4, false))
  assert_true(audio_prompt_visible(true, false, 4, true))

  // Verified (5) requires qualified signal to hide prompt
  assert_true(audio_prompt_visible(true, false, 5, false))
  assert_false(audio_prompt_visible(true, false, 5, true))

  // Other non-verified statuses keep prompt visible when unmuted
  assert_true(audio_prompt_visible(true, false, 0, true))
  assert_true(audio_prompt_visible(true, false, 1, true))
  assert_true(audio_prompt_visible(true, false, 2, true))
  assert_true(audio_prompt_visible(true, false, 3, true))
  assert_true(audio_prompt_visible(true, false, 6, true))
}

///|
test "ost_switch_allowed dwell, crossfade margin, confirmation, and caps" {
  // Standard dwell >= 20000 > 4000, confirm >= 6000, !fade_active, caps
  assert_true(ost_switch_allowed(20000, 6000, false, false, 2, 1, true))
  assert_false(ost_switch_allowed(19999, 6000, false, false, 2, 1, true))
  assert_false(ost_switch_allowed(4000, 6000, false, false, 0, 0, false))
  assert_false(ost_switch_allowed(25000, 5999, false, false, 0, 0, false))
  assert_false(ost_switch_allowed(25000, 6000, false, true, 0, 0, false))
  assert_false(ost_switch_allowed(25000, 6000, false, false, 3, 0, false))
  assert_false(ost_switch_allowed(25000, 6000, false, false, 2, 2, true))
  // Non-biome switch ignores biome_in_60s cap
  assert_true(ost_switch_allowed(20000, 6000, false, false, 2, 2, false))

  // Urgent dwell >= 8000 > 4000; urgent biome switch ignores biome cap
  assert_true(ost_switch_allowed(8000, 6000, true, false, 2, 2, true))
  assert_false(ost_switch_allowed(7999, 6000, true, false, 0, 0, false))
  assert_false(ost_switch_allowed(4000, 6000, true, false, 0, 0, false))
  assert_false(ost_switch_allowed(8000, 5999, true, false, 0, 0, false))
  assert_false(ost_switch_allowed(8000, 6000, true, true, 0, 0, false))
  assert_false(ost_switch_allowed(8000, 6000, true, false, 3, 0, true))
}

///|
test "biome_hysteresis_step inclusive +-45 deadbands and seam stability" {
  // Silverpine seam: 360 +/- 45 => [315, 405]
  assert_eq(biome_hysteresis_step(314, 500, 0), 1)
  assert_eq(biome_hysteresis_step(315, 500, 0), 0) // inclusive edge holds 0
  assert_eq(biome_hysteresis_step(360, 500, 0), 0)
  assert_eq(biome_hysteresis_step(405, 500, 0), 0)
  assert_eq(biome_hysteresis_step(315, 500, 1), 1)
  assert_eq(biome_hysteresis_step(360, 500, 1), 1)
  assert_eq(biome_hysteresis_step(405, 500, 1), 1) // inclusive edge holds 1
  assert_eq(biome_hysteresis_step(406, 500, 1), 0) // exits Silverpine
  assert_eq(biome_hysteresis_step(686, 494, 1), 2) // direct jump 1 -> 2

  // Starlight temp/moist seam: temp 640 +/- 45 => [595, 685], moist 540 +/- 45 => [495, 585]
  assert_eq(biome_hysteresis_step(686, 494, 0), 2)
  assert_eq(biome_hysteresis_step(685, 494, 0), 0) // inclusive temp edge holds 0
  assert_eq(biome_hysteresis_step(686, 495, 0), 0) // inclusive moist edge holds 0
  assert_eq(biome_hysteresis_step(595, 585, 2), 2) // both inclusive exit edges hold 2
  assert_eq(biome_hysteresis_step(594, 494, 2), 0) // temp below 595 exits 2
  assert_eq(biome_hysteresis_step(686, 586, 2), 0) // moist above 585 exits 2
  assert_eq(biome_hysteresis_step(314, 500, 2), 1) // direct jump 2 -> 1

  // Seam oscillation across [315, 405] never flips 0 or 1
  let mut b_meadow = 0
  let mut b_pine = 1
  for t in 315..<=405 {
    b_meadow = biome_hysteresis_step(t, 500, b_meadow)
    b_pine = biome_hysteresis_step(t, 500, b_pine)
    assert_eq(b_meadow, 0)
    assert_eq(b_pine, 1)
  }

  // Seam oscillation across [595, 685] x [495, 585] never flips 0 or 2
  let mut b_m2 = 0
  let mut b_canyon = 2
  for step in 0..<=90 {
    let t = 595 + step
    let m = 495 + step
    b_m2 = biome_hysteresis_step(t, m, b_m2)
    b_canyon = biome_hysteresis_step(t, m, b_canyon)
    assert_eq(b_m2, 0)
    assert_eq(b_canyon, 2)
  }

  // Out-of-domain prev_biome still normalizes into {0, 1, 2} and is idempotent
  let samples = [200, 315, 360, 405, 500, 595, 640, 685, 800]
  for t in samples {
    for m in [300, 495, 540, 585, 700] {
      for prev in [-1, 0, 1, 2, 99] {
        let b1 = biome_hysteresis_step(t, m, prev)
        assert_true(0 <= b1 && b1 <= 2)
        assert_eq(biome_hysteresis_step(t, m, b1), b1)
      }
    }
  }
}

///|
test "ost_single_flight one start per attempt and stale isolation" {
  // First tick for positive attempt issues exactly one start and keeps old deck
  let (p1, keep1, issue1) = ost_single_flight(1, 0, 0, true, 0)
  assert_eq((p1, keep1, issue1), (1, true, true))

  // Subsequent ticks for the same attempt never re-issue start
  let (p2, keep2, issue2) = ost_single_flight(1, p1, 0, true, 0)
  assert_eq((p2, keep2, issue2), (1, true, false))

  // Non-positive current attempt never issues start
  assert_eq(ost_single_flight(0, 0, 0, true, 0), (0, true, false))
  assert_eq(ost_single_flight(-1, 0, 0, true, 0), (0, true, false))

  // Stale commit or cancel cannot clear pending or discard active old deck
  assert_eq(ost_single_flight(2, 2, 1, true, 1), (2, true, false))
  assert_eq(ost_single_flight(2, 2, 1, true, 2), (2, true, false))
  assert_eq(ost_single_flight(0, 0, 0, true, 1), (0, true, false))
  assert_eq(ost_single_flight(0, 0, 0, true, 2), (0, true, false))

  // Matching cancel clears pending while preserving active old deck
  assert_eq(ost_single_flight(2, 2, 2, true, 2), (0, true, false))
  assert_eq(ost_single_flight(2, 2, 2, false, 2), (0, false, false))

  // Matching commit clears pending and retires old deck
  assert_eq(ost_single_flight(2, 2, 2, true, 1), (0, false, false))

  // Unknown event kind is a safe no-op
  assert_eq(ost_single_flight(2, 2, 2, true, 9), (2, true, false))
}

///|
test "equal_power_mix_envelope bounds, power envelope, peak, and monotonicity" {
  // Clamped out-of-range inputs and exact knots
  assert_eq(equal_power_mix_envelope(-500), (1000, 0))
  assert_eq(equal_power_mix_envelope(-1), (1000, 0))
  assert_eq(equal_power_mix_envelope(0), (1000, 0))
  assert_eq(equal_power_mix_envelope(125), (981, 195))
  assert_eq(equal_power_mix_envelope(250), (924, 383))
  assert_eq(equal_power_mix_envelope(375), (831, 556))
  assert_eq(equal_power_mix_envelope(500), (707, 707))
  assert_eq(equal_power_mix_envelope(625), (556, 831))
  assert_eq(equal_power_mix_envelope(750), (383, 924))
  assert_eq(equal_power_mix_envelope(875), (195, 981))
  assert_eq(equal_power_mix_envelope(1000), (0, 1000))
  assert_eq(equal_power_mix_envelope(1001), (0, 1000))
  assert_eq(equal_power_mix_envelope(5000), (0, 1000))

  // Exhaustive check across all 1001 milli-progress points
  let mut prev_out = 1000
  let mut prev_in = 0
  for t in 0..<=1000 {
    let (out_g, in_g) = equal_power_mix_envelope(t)
    assert_true(0 <= out_g && out_g <= 1000)
    assert_true(0 <= in_g && in_g <= 1000)
    let power = out_g * out_g + in_g * in_g
    assert_true(950000 <= power && power <= 1050000)
    assert_true(out_g + in_g <= 1414)
    assert_true(out_g <= prev_out)
    assert_true(in_g >= prev_in)
    prev_out = out_g
    prev_in = in_g
  }
}

///|
test "lufs_trim_delta bounds, sign-correctness, and monotonicity" {
  // Exact sign and clamp boundaries around ref = -18000 (-18.0 LUFS)
  assert_eq(lufs_trim_delta(-18000, -18000), 0)
  assert_eq(lufs_trim_delta(-18000, -18001), 1)
  assert_eq(lufs_trim_delta(-18000, -17999), -1)
  assert_eq(lufs_trim_delta(-18000, -24000), 6000)
  assert_eq(lufs_trim_delta(-18000, -30000), 6000) // upper clamp
  assert_eq(lufs_trim_delta(-18000, -3000), -15000)
  assert_eq(lufs_trim_delta(-18000, 0), -15000) // lower clamp

  // Exhaustive monotonicity sweep: quieter measured => >= trim (strict inside band)
  let ref_lufs = -18000
  let mut prev_trim = lufs_trim_delta(ref_lufs, -40000)
  for step in 1..<=80 {
    let measured = -40000 + step * 500
    let trim = lufs_trim_delta(ref_lufs, measured)
    assert_true(-15000 <= trim && trim <= 6000)
    assert_true(trim <= prev_trim)
    if measured > -24000 && measured <= -3000 {
      assert_true(trim < prev_trim)
    }
    if measured < ref_lufs {
      assert_true(trim > 0)
    } else if measured == ref_lufs {
      assert_eq(trim, 0)
    } else {
      assert_true(trim < 0)
    }
    prev_trim = trim
  }
}

///|
test "headroom_plan pre-limiter cap, no downstream boost, and limiter bounds" {
  // Valid boundary and interior configs
  assert_eq(headroom_plan(1000, 1000, -1500, 12), (1000, 1000, true))
  assert_eq(headroom_plan(850, 900, -2000, 20), (850, 1000, true))
  assert_eq(headroom_plan(0, 1000, -1500, 12), (0, 1000, true))

  // Clamping master_milli into [0, 1000] while forcing downstream == 1000
  assert_eq(headroom_plan(-100, 1000, -1500, 12), (0, 1000, true))
  assert_eq(headroom_plan(1500, 1000, -1500, 12), (1000, 1000, true))

  // Each individual limiter/downstream violation sets valid == false
  assert_eq(headroom_plan(1000, 1001, -1500, 12), (1000, 1000, false))
  assert_eq(headroom_plan(1000, 1000, -1499, 12), (1000, 1000, false))
  assert_eq(headroom_plan(1000, 1000, -1500, 11), (1000, 1000, false))
}

///|
test "step_footstep_with_grace 4-frame air grace, landing emit, and resets" {
  // Ground accumulation
  let (a0, air0, f0) = step_footstep_with_grace(0, 1200, 0, true, true, false, false)
  assert_eq((a0, air0, f0), (1200, 0, false))

  // Retain accumulator across 4 short airborne frames
  let (a1, air1, f1) = step_footstep_with_grace(a0, 400, air0, true, false, false, false)
  assert_eq((a1, air1, f1), (1200, 1, false))
  let (a2, air2, f2) = step_footstep_with_grace(a1, 400, air1, true, false, false, false)
  assert_eq((a2, air2, f2), (1200, 2, false))
  let (a3, air3, f3) = step_footstep_with_grace(a2, 400, air2, true, false, false, false)
  assert_eq((a3, air3, f3), (1200, 3, false))
  let (a4, air4, f4) = step_footstep_with_grace(a3, 400, air3, true, false, false, false)
  assert_eq((a4, air4, f4), (1200, 4, false))

  // Landing on the next frame (after 4 grace frames) still emits using retained stride
  let (al, airl, fl) = step_footstep_with_grace(a4, 500, air4, true, true, false, false)
  assert_eq((al, airl, fl), (50, 0, true))

  // Staying airborne a 5th frame resets accumulator to 0 at cap 4
  let (a5, air5, f5) = step_footstep_with_grace(a4, 400, air4, true, false, false, false)
  assert_eq((a5, air5, f5), (0, 4, false))

  // Swimming clears air_frames and caps carry at 825
  assert_eq(step_footstep_with_grace(1000, 3000, 3, true, false, true, false), (825, 0, true))

  // Non-positive ground distance preserves accum and resets air_frames
  assert_eq(step_footstep_with_grace(900, -50, 2, true, true, false, false), (900, 0, false))

  // Inactive or flying resets both accum and air_frames
  assert_eq(step_footstep_with_grace(1200, 1000, 2, false, true, false, false), (0, 0, false))
  assert_eq(step_footstep_with_grace(1200, 1000, 2, true, true, false, true), (0, 0, false))
}

///|
test "validate_panner_coords_mm bounds and attenuation constraints" {
  // Valid boundary and interior values
  assert_true(validate_panner_coords_mm(0, 0, 0, 1, 2, 0))
  assert_true(validate_panner_coords_mm(-1000000, 1000000, -1000000, 1000, 24000, 1000))
  assert_true(validate_panner_coords_mm(1000000, -1000000, 1000000, 500, 501, 0))

  // Coordinate out-of-bounds rejections
  assert_false(validate_panner_coords_mm(-1000001, 0, 0, 1000, 24000, 1000))
  assert_false(validate_panner_coords_mm(1000001, 0, 0, 1000, 24000, 1000))
  assert_false(validate_panner_coords_mm(0, -1000001, 0, 1000, 24000, 1000))
  assert_false(validate_panner_coords_mm(0, 1000001, 0, 1000, 24000, 1000))
  assert_false(validate_panner_coords_mm(0, 0, -1000001, 1000, 24000, 1000))
  assert_false(validate_panner_coords_mm(0, 0, 1000001, 1000, 24000, 1000))

  // Distance and rolloff rejections
  assert_false(validate_panner_coords_mm(0, 0, 0, 0, 24000, 1000))
  assert_false(validate_panner_coords_mm(0, 0, 0, -10, 24000, 1000))
  assert_false(validate_panner_coords_mm(0, 0, 0, 1000, 1000, 1000))
  assert_false(validate_panner_coords_mm(0, 0, 0, 1000, 999, 1000))
  assert_false(validate_panner_coords_mm(0, 0, 0, 1000, 24000, -1))
}

///|
test "listener_sync_valid player-origin non-spatial and remote pose checks" {
  // Player-origin cues always route non-spatially with valid_order == true
  assert_eq(listener_sync_valid(10, 10, 1, 1, true, true, true), (false, true))
  assert_eq(listener_sync_valid(9, 10, 0, 1, false, false, true), (false, true))

  // Remote cue requires frame & epoch match plus finite listener & source
  assert_eq(listener_sync_valid(10, 10, 3, 3, true, true, false), (true, true))
  assert_eq(listener_sync_valid(9, 10, 3, 3, true, true, false), (false, false))
  assert_eq(listener_sync_valid(10, 10, 2, 3, true, true, false), (false, false))
  assert_eq(listener_sync_valid(10, 10, 3, 3, false, true, false), (false, false))
  assert_eq(listener_sync_valid(10, 10, 3, 3, true, false, false), (false, false))
}

///|
test "sfx_queue_step bounded queue and single terminal disposition" {
  // Already terminal ID is always rejected with 0 without mutating queue_len
  assert_eq(sfx_queue_step(0, 4, true, false, true), (0, 0))
  assert_eq(sfx_queue_step(2, 4, false, false, true), (2, 0))
  assert_eq(sfx_queue_step(4, 4, false, true, true), (4, 0))
  assert_eq(sfx_queue_step(2, 4, true, true, true), (2, 0))

  // Expired event never executes even when ctx_running is true
  assert_eq(sfx_queue_step(1, 4, true, true, false), (1, 3))
  assert_eq(sfx_queue_step(1, 4, false, true, false), (1, 3))
  assert_eq(sfx_queue_step(4, 4, false, true, false), (4, 3))

  // Fresh event plays immediately when context is running
  assert_eq(sfx_queue_step(0, 4, true, false, false), (0, 1))
  assert_eq(sfx_queue_step(4, 4, true, false, false), (4, 1))

  // Fresh event queues while suspended up to queue_cap, then overflows cleanly
  let mut q = 0
  for i in 0..<4 {
    let (nq, disp) = sfx_queue_step(q, 4, false, false, false)
    assert_eq(disp, 2)
    assert_eq(nq, i + 1)
    q = nq
  }
  assert_eq(sfx_queue_step(q, 4, false, false, false), (4, 4))

  // Zero-capacity queue always overflows when suspended
  assert_eq(sfx_queue_step(0, 0, false, false, false), (0, 4))
}
