///|
/// Comprehensive white-box unit tests for SelûneCraft's 6 Z3-proved
/// navigation, input, physics, and frame-budget kernels in `nav_prove.mbt`.

///|
test "nav_lock_policy normal, boundary, and denial gates" {
  // Normal grants: standard, raw, and raw-unsupported fallback to standard
  assert_eq(nav_lock_policy(true, false, false, false, 0, 0), 1)
  assert_eq(nav_lock_policy(true, true, false, false, 0, 0), 2)
  assert_eq(nav_lock_policy(true, true, true, false, 0, 0), 1)
  assert_eq(nav_lock_policy(true, false, true, false, 0, 0), 1)

  // Rolling 2s call-cap boundary (max 9 calls: 0..8 allowed, >=9 denied)
  assert_eq(nav_lock_policy(true, true, false, false, 8, 0), 2)
  assert_eq(nav_lock_policy(true, false, false, false, 8, 0), 1)
  assert_eq(nav_lock_policy(true, true, false, false, 9, 0), 0)
  assert_eq(nav_lock_policy(true, false, false, false, 9, 0), 0)
  assert_eq(nav_lock_policy(true, true, false, false, 20, 0), 0)

  // Escape cooldown boundary (>0 denied, <=0 allowed)
  assert_eq(nav_lock_policy(true, true, false, false, 0, 1250), 0)
  assert_eq(nav_lock_policy(true, true, false, false, 0, 1), 0)
  assert_eq(nav_lock_policy(true, true, false, false, 0, 0), 2)
  assert_eq(nav_lock_policy(true, true, false, false, 0, -50), 2)
  assert_eq(nav_lock_policy(true, false, false, false, 0, -1), 1)

  // Spent activation, pending single-flight, and invalid negative call count
  assert_eq(nav_lock_policy(false, true, false, false, 0, 0), 0)
  assert_eq(nav_lock_policy(false, false, false, false, 0, 0), 0)
  assert_eq(nav_lock_policy(true, true, false, true, 0, 0), 0)
  assert_eq(nav_lock_policy(true, false, false, true, 0, 0), 0)
  assert_eq(nav_lock_policy(true, true, false, false, -1, 0), 0)
  assert_eq(nav_lock_policy(false, true, true, true, 12, 500), 0)
}

///|
test "nav_zero_sample_step invalid, zero, warp, grace, and steady clamping" {
  // Invalid (non-finite) samples never spend the first-nonzero guard
  assert_eq(nav_zero_sample_step(40, -25, false, true, true), (0, 0, true, false))
  assert_eq(nav_zero_sample_step(0, 0, false, true, true), (0, 0, true, false))
  assert_eq(nav_zero_sample_step(40, -25, false, false, false), (0, 0, false, false))

  // SC2-NAV-012: 16 consecutive zero packets during grace preserve the guard
  let mut drop_guard = true
  for _i in 0..<16 {
    let (cx, cy, next_drop, accepted) = nav_zero_sample_step(
      0,
      0,
      true,
      true,
      drop_guard,
    )
    assert_eq((cx, cy, next_drop, accepted), (0, 0, true, false))
    drop_guard = next_drop
  }
  assert_true(drop_guard)
  assert_eq(nav_zero_sample_step(0, 0, true, false, true), (0, 0, true, false))
  assert_eq(nav_zero_sample_step(0, 0, true, false, false), (0, 0, false, false))

  // Extreme warps (|raw_dx| > 600 || |raw_dy| > 600) are rejected and retain guard
  assert_eq(nav_zero_sample_step(601, 0, true, true, true), (0, 0, true, false))
  assert_eq(nav_zero_sample_step(-601, 5, true, true, true), (0, 0, true, false))
  assert_eq(nav_zero_sample_step(0, 601, true, true, true), (0, 0, true, false))
  assert_eq(nav_zero_sample_step(10, -601, true, true, true), (0, 0, true, false))
  assert_eq(nav_zero_sample_step(50000, -50000, true, false, false), (0, 0, false, false))

  // First finite non-warp nonzero sample in grace spends the guard and is dropped
  assert_eq(nav_zero_sample_step(25, -10, true, true, true), (0, 0, false, false))
  assert_eq(nav_zero_sample_step(600, -600, true, true, true), (0, 0, false, false))

  // Subsequent grace samples are accepted and clamped to [-120, 120]
  assert_eq(nav_zero_sample_step(25, -10, true, true, false), (25, -10, false, true))
  assert_eq(nav_zero_sample_step(120, -120, true, true, false), (120, -120, false, true))
  assert_eq(nav_zero_sample_step(121, -121, true, true, false), (120, -120, false, true))
  assert_eq(nav_zero_sample_step(600, -600, true, true, false), (120, -120, false, true))
  assert_eq(nav_zero_sample_step(0, 5, true, true, false), (0, 5, false, true))
  assert_eq(nav_zero_sample_step(-5, 0, true, true, false), (-5, 0, false, true))

  // Outside grace: valid finite non-warp samples clamp to [-450, 450] and clear guard
  assert_eq(nav_zero_sample_step(30, -15, true, false, true), (30, -15, false, true))
  assert_eq(nav_zero_sample_step(450, -450, true, false, false), (450, -450, false, true))
  assert_eq(nav_zero_sample_step(451, -451, true, false, false), (450, -450, false, true))
  assert_eq(nav_zero_sample_step(600, -600, true, false, false), (450, -450, false, true))
}

///|
test "nav_frame_heading stale epochs, yaw wrap boundaries, pitch clamp, and sensitivity" {
  // Stale epoch rejection preserves bounded angles without applying deltas
  assert_eq(nav_frame_heading(500, -300, 100, 80, 2, false, 1, 2), (500, -300, false))
  assert_eq(nav_frame_heading(-3141, 1540, -50, -50, 3, true, 5, 4), (-3141, 1540, false))
  // Stale epoch still bounds out-of-range inputs
  assert_eq(nav_frame_heading(6283, 2500, 100, 100, 2, false, 1, 2), (0, 1540, false))
  assert_eq(nav_frame_heading(-6283, -2500, 100, 100, 2, false, 1, 2), (0, -1540, false))

  // Normal current-epoch application (standard and inverted Y)
  assert_eq(nav_frame_heading(0, 0, 50, 20, 2, false, 3, 3), (-100, -40, true))
  assert_eq(nav_frame_heading(0, 0, 50, 20, 2, true, 3, 3), (-100, 40, true))

  // Zero-delta and zero/negative sensitivity identity
  assert_eq(nav_frame_heading(777, -222, 0, 0, 4, false, 3, 3), (777, -222, true))
  assert_eq(nav_frame_heading(777, -222, 120, -80, 0, false, 3, 3), (777, -222, true))
  assert_eq(nav_frame_heading(777, -222, 120, -80, -4, false, 3, 3), (777, -222, true))

  // Sensitivity upper clamp (clamped to 10 mrad/px)
  assert_eq(nav_frame_heading(0, 0, 10, 5, 25, false, 3, 3), (-100, -50, true))

  // Exact 6283-mrad yaw wrapping boundaries: [-3141, 3141]
  assert_eq(nav_frame_heading(3141, 0, -1, 0, 1, false, 1, 1), (-3141, 0, true))
  assert_eq(nav_frame_heading(-3141, 0, 1, 0, 1, false, 1, 1), (3141, 0, true))
  assert_eq(nav_frame_heading(3141, 0, 0, 0, 1, false, 1, 1), (3141, 0, true))
  assert_eq(nav_frame_heading(-3141, 0, 0, 0, 1, false, 1, 1), (-3141, 0, true))

  // Full 360-degree turn (6283 mrad) returns to starting yaw
  let mut yaw = 0
  let (y1, _, a1) = nav_frame_heading(yaw, 0, 400, 0, 10, false, 7, 7) // -4000 -> +2283
  assert_true(a1)
  assert_eq(y1, 2283)
  yaw = y1
  let (y2, _, a2) = nav_frame_heading(yaw, 0, 228, 0, 10, false, 7, 7) // 2283 - 2280 = 3
  assert_true(a2)
  assert_eq(y2, 3)
  yaw = y2
  let (y3, _, a3) = nav_frame_heading(yaw, 0, 3, 0, 1, false, 7, 7) // 3 - 3 = 0
  assert_true(a3)
  assert_eq(y3, 0)

  // Spike delta clamping (>450 and <-450) and pitch saturation (+/-1540)
  assert_eq(nav_frame_heading(0, 1500, 1000, -100, 2, false, 2, 2), (-900, 1540, true))
  assert_eq(nav_frame_heading(0, -1500, -1000, 100, 2, false, 2, 2), (900, -1540, true))
}

///|
test "nav_reset_epoch monotonic advance and bounded angle preservation" {
  // Normal reset advances epoch and clears held/press state while preserving angles
  assert_eq(nav_reset_epoch(0, 1234, -500), (1, 1234, -500, true, true))
  assert_eq(nav_reset_epoch(41, -3141, -1540), (42, -3141, -1540, true, true))
  assert_eq(nav_reset_epoch(42, 3141, 1540), (43, 3141, 1540, true, true))

  // Invalid negative epochs recover cleanly to 1
  assert_eq(nav_reset_epoch(-1, 200, 100), (1, 200, 100, true, true))
  assert_eq(nav_reset_epoch(-999, -200, -100), (1, -200, -100, true, true))

  // Out-of-bounds angles are normalized/clamped into valid published domain
  assert_eq(nav_reset_epoch(5, 6283, 3000), (6, 0, 1540, true, true))
  assert_eq(nav_reset_epoch(5, -3142, -3000), (6, 3141, -1540, true, true))

  // Repeated resets are strictly monotonic and invalidate prior-epoch samples
  let mut epoch = 0
  for _i in 0..<10 {
    let (next_ep, ky, kp, held_clr, press_clr) = nav_reset_epoch(epoch, 420, -180)
    assert_true(next_ep > epoch)
    assert_eq((ky, kp, held_clr, press_clr), (420, -180, true, true))
    let (ry, rp, applied) = nav_frame_heading(ky, kp, 50, 20, 2, false, epoch, next_ep)
    assert_eq((ry, rp, applied), (420, -180, false))
    epoch = next_ep
  }
  assert_eq(epoch, 10)
}

///|
test "budgeted_slice_admit normal, boundary, refusal, invalid, and near-INT_MAX cases" {
  // Normal 8000 us foreground frame budget sequence
  assert_eq(budgeted_slice_admit(0, 2500, 8000), (2500, true))
  assert_eq(budgeted_slice_admit(2500, 3500, 8000), (6000, true))
  assert_eq(budgeted_slice_admit(6000, 2000, 8000), (8000, true)) // exact boundary fill

  // Budget refusal preserves used_us exactly
  assert_eq(budgeted_slice_admit(8000, 1, 8000), (8000, false))
  assert_eq(budgeted_slice_admit(5000, 3001, 8000), (5000, false))
  assert_eq(budgeted_slice_admit(5000, 3000, 8000), (8000, true))

  // Zero-cost and zero-budget boundary cases
  assert_eq(budgeted_slice_admit(8000, 0, 8000), (8000, true))
  assert_eq(budgeted_slice_admit(0, 0, 0), (0, true))
  assert_eq(budgeted_slice_admit(0, 1, 0), (0, false))

  // Invalid negative parameters and already-over-budget state
  assert_eq(budgeted_slice_admit(-1, 100, 8000), (-1, false))
  assert_eq(budgeted_slice_admit(100, -1, 8000), (100, false))
  assert_eq(budgeted_slice_admit(0, 0, -1), (0, false))
  assert_eq(budgeted_slice_admit(9000, 0, 8000), (9000, false))
  assert_eq(budgeted_slice_admit(9000, 500, 8000), (9000, false))

  // Overflow-safe admission near 32-bit signed Int maximum (2_147_483_647)
  assert_eq(
    budgeted_slice_admit(2000000000, 2000000000, 2147483647),
    (2000000000, false),
  )
  assert_eq(
    budgeted_slice_admit(2000000000, 147483647, 2147483647),
    (2147483647, true),
  )
  assert_eq(
    budgeted_slice_admit(2000000000, 147483648, 2147483647),
    (2000000000, false),
  )
}

///|
test "water_exit_clearance normal, bank height boundaries, and blocked-bank preservation" {
  // Permitted exits over both spec bank heights (h=14 and h=15)
  assert_eq(water_exit_clearance(true, true, 13400, 14000, true, false), (5200, true))
  assert_eq(water_exit_clearance(true, true, 13500, 15000, true, false), (5200, true))

  // Exact height-difference boundaries [0, 1600] mm
  assert_eq(water_exit_clearance(true, true, 14000, 14000, true, false), (5200, true))
  assert_eq(water_exit_clearance(true, true, 13400, 15000, true, false), (5200, true))
  assert_eq(water_exit_clearance(true, true, 14001, 14000, true, false), (0, false))
  assert_eq(water_exit_clearance(true, true, 13399, 15000, true, false), (0, false))

  // Blocked-bank collision preservation (no headroom or solid wall)
  assert_eq(water_exit_clearance(true, true, 13400, 14000, false, false), (0, false))
  assert_eq(water_exit_clearance(true, true, 13400, 14000, true, true), (0, false))
  assert_eq(water_exit_clearance(true, true, 13400, 14000, false, true), (0, false))

  // Missing water or jump intent
  assert_eq(water_exit_clearance(false, true, 13400, 14000, true, false), (0, false))
  assert_eq(water_exit_clearance(true, false, 13400, 14000, true, false), (0, false))
  assert_eq(water_exit_clearance(false, false, 13400, 14000, true, false), (0, false))

  // Negative elevation (underground water cavern)
  assert_eq(water_exit_clearance(true, true, -5000, -4000, true, false), (5200, true))
  assert_eq(water_exit_clearance(true, true, -5000, -5001, true, false), (0, false))
  assert_eq(water_exit_clearance(true, true, -5000, -3399, true, false), (0, false))
}

///|
test "composed navigation pipeline lock -> sample -> heading -> epoch reset" {
  // 1. Lock granted in standard mode when raw is unsupported
  assert_eq(nav_lock_policy(true, true, true, false, 2, 0), 1)

  // 2. Grace period: zero + warp + first nonzero dropped, second nonzero clamped
  let (_, _, drop1, acc1) = nav_zero_sample_step(0, 0, true, true, true)
  assert_eq((drop1, acc1), (true, false))
  let (_, _, drop2, acc2) = nav_zero_sample_step(900, 0, true, true, drop1)
  assert_eq((drop2, acc2), (true, false))
  let (_, _, drop3, acc3) = nav_zero_sample_step(15, 5, true, true, drop2)
  assert_eq((drop3, acc3), (false, false))
  let (dx, dy, drop4, acc4) = nav_zero_sample_step(200, -30, true, true, drop3)
  assert_eq((dx, dy, drop4, acc4), (120, -30, false, true))

  // 3. Apply accepted sample to current epoch heading
  let epoch = 4
  let (yaw1, pitch1, applied1) = nav_frame_heading(0, 0, dx, dy, 2, false, epoch, epoch)
  assert_eq((yaw1, pitch1, applied1), (-240, 60, true))

  // 4. Ownership loss resets epoch while keeping published angles
  let (epoch2, kept_yaw, kept_pitch, held_clr, press_clr) = nav_reset_epoch(
    epoch,
    yaw1,
    pitch1,
  )
  assert_eq((epoch2, kept_yaw, kept_pitch, held_clr, press_clr), (5, -240, 60, true, true))

  // 5. Late callback from old epoch is rejected; new epoch sample applies
  assert_eq(
    nav_frame_heading(kept_yaw, kept_pitch, 50, 10, 2, false, epoch, epoch2),
    (-240, 60, false),
  )
  assert_eq(
    nav_frame_heading(kept_yaw, kept_pitch, 50, 10, 2, false, epoch2, epoch2),
    (-340, 40, true),
  )
}
