///|
fn cam_approx(a : Double, b : Double, eps : Double) -> Bool {
  (a - b).abs() <= eps
}

///|
test "SC2-NAV-012: 16 zero packets and non-finite packets do NOT spend drop_next_locked_move; first finite nonzero in 180ms grace IS dropped" {
  let cam = CameraController::new(yaw=0.0, pitch=0.0)
  cam.on_pointer_lock_acquired(1000.0)
  assert_true(cam.drop_next_locked_move)
  assert_eq(cam.pointer_lock_grace_until_ms, 1180.0)

  // 16 zero packets during grace MUST NOT spend drop_next_locked_move
  for i in 0..<16 {
    let t = 1000.0 + i.to_double() * 5.0
    assert_false(cam.apply_locked_mouse_delta(0.0, 0.0, t, 1.0, false))
    assert_true(cam.drop_next_locked_move)
    assert_eq(cam.yaw, 0.0)
    assert_eq(cam.pitch, 0.0)
  }

  // Non-finite samples (NaN / Inf) MUST NOT spend drop_next_locked_move or corrupt angles
  let nan = 0.0 / 0.0
  let inf = 1.0 / 0.0
  assert_false(cam.apply_locked_mouse_delta(nan, 5.0, 1090.0, 1.0, false))
  assert_false(cam.apply_locked_mouse_delta(5.0, inf, 1095.0, 1.0, false))
  assert_false(cam.apply_locked_mouse_delta(-inf, 0.0, 1100.0, 1.0, false))
  assert_true(cam.drop_next_locked_move)
  assert_eq(cam.yaw, 0.0)
  assert_eq(cam.pitch, 0.0)

  // Extreme warp > 600px during grace is rejected without spending first-nonzero guard
  assert_false(cam.apply_locked_mouse_delta(650.0, 0.0, 1105.0, 1.0, false))
  assert_false(cam.apply_locked_mouse_delta(0.0, -601.0, 1110.0, 1.0, false))
  assert_true(cam.drop_next_locked_move)
  assert_eq(cam.yaw, 0.0)
  assert_eq(cam.pitch, 0.0)

  // First finite nonzero eligible packet during grace IS dropped and spends guard
  assert_false(cam.apply_locked_mouse_delta(45.0, -30.0, 1120.0, 1.0, false))
  assert_false(cam.drop_next_locked_move)
  assert_eq(cam.yaw, 0.0)
  assert_eq(cam.pitch, 0.0)

  // Second nonzero packet inside grace IS accepted and clamped to ±120 px
  assert_true(cam.apply_locked_mouse_delta(250.0, -200.0, 1150.0, 1.0, false))
  assert_true(
    cam_approx(cam.yaw, -120.0 * BASE_LOOK_SENSITIVITY, 1.0e-12),
  )
  assert_true(
    cam_approx(cam.pitch, 120.0 * BASE_LOOK_SENSITIVITY, 1.0e-12),
  )
  assert_eq(cam.yaw, cam.target_yaw)
  assert_eq(cam.pitch, cam.target_pitch)
}

///|
test "SC2-NAV-012: post-grace warp >600 rejected, guard expires with no motion, and <=600 clamps to ±450px" {
  let cam = CameraController::new(yaw=0.0, pitch=0.0)
  cam.on_pointer_lock_acquired(2000.0)

  // No motion during the entire 180 ms grace; at t = 2180.0 grace has expired
  // Extreme warp > 600px is rejected even after grace
  assert_false(cam.apply_locked_mouse_delta(600.1, 0.0, 2180.0, 1.0, false))
  assert_false(cam.apply_locked_mouse_delta(0.0, -900.0, 2181.0, 1.0, false))
  assert_false(cam.drop_next_locked_move)
  assert_eq(cam.yaw, 0.0)
  assert_eq(cam.pitch, 0.0)

  // First nonzero motion after grace is NOT dropped (guard expired cleanly) and clamps to ±450px
  assert_true(cam.apply_locked_mouse_delta(600.0, 0.0, 2185.0, 1.0, false))
  assert_true(
    cam_approx(cam.yaw, -MAX_LOCKED_DELTA_PX * BASE_LOOK_SENSITIVITY, 1.0e-12),
  )
  assert_eq(cam.yaw, cam.target_yaw)

  let yaw_after_pos = cam.yaw
  assert_true(cam.apply_locked_mouse_delta(-500.0, 0.0, 2190.0, 1.0, false))
  assert_true(
    cam_approx(
      cam.yaw,
      yaw_after_pos + MAX_LOCKED_DELTA_PX * BASE_LOOK_SENSITIVITY,
      1.0e-12,
    ),
  )
}

///|
test "SC2-NAV-001/009: wrapped yaw in [-pi, pi], continuous unwrapped_yaw, fractional sensitivity, and epoch reset" {
  let cam = CameraController::new(yaw=0.0, pitch=0.0)

  // Fractional sub-pixel delta and fractional sensitivity preserve exact motion (no zero collapse)
  assert_true(cam.apply_locked_mouse_delta(0.25, -0.5, 500.0, 0.35, false))
  assert_true(
    cam_approx(cam.yaw, -0.25 * BASE_LOOK_SENSITIVITY * 0.35, 1.0e-15),
  )
  assert_true(
    cam_approx(cam.pitch, 0.5 * BASE_LOOK_SENSITIVITY * 0.35, 1.0e-15),
  )
  assert_eq(cam.yaw, cam.target_yaw)
  assert_eq(cam.pitch, cam.target_pitch)

  // Full 720+ deg rotation wraps yaw inside [-pi, pi] while unwrapped_yaw accumulates continuously
  cam.set_angles(0.0, 0.0)
  for i in 0..<20 {
    assert_true(
      cam.apply_locked_mouse_delta(-400.0, 0.0, 600.0 + i.to_double(), 1.0, false),
    )
    assert_true(cam.yaw >= -@math.PI && cam.yaw <= @math.PI)
    assert_eq(cam.yaw, cam.target_yaw)
  }
  // 20 * 400 * 0.0020 = +16.0 rad (> 2 full turns)
  assert_true(cam_approx(cam.unwrapped_yaw, 16.0, 1.0e-11))
  assert_true(cam_approx(cam.yaw, wrap_yaw(16.0), 1.0e-11))

  // Rotate back in the negative direction across -pi
  for i in 0..<40 {
    assert_true(
      cam.apply_locked_mouse_delta(400.0, 0.0, 700.0 + i.to_double(), 1.0, false),
    )
    assert_true(cam.yaw >= -@math.PI && cam.yaw <= @math.PI)
    assert_eq(cam.yaw, cam.target_yaw)
  }
  assert_true(cam_approx(cam.unwrapped_yaw, -16.0, 1.0e-10))
  assert_true(cam_approx(cam.yaw, wrap_yaw(-16.0), 1.0e-10))

  // Epoch reset via nav_reset_epoch advances input_epoch and preserves published angles
  let prev_epoch = cam.input_epoch
  let saved_yaw = cam.yaw
  let saved_unwrapped = cam.unwrapped_yaw
  let saved_pitch = cam.pitch
  let (next_epoch, held_cleared, press_cleared) = cam.reset_input_epoch()
  assert_eq(next_epoch, prev_epoch + 1)
  assert_eq(cam.input_epoch, next_epoch)
  assert_true(held_cleared)
  assert_true(press_cleared)
  assert_true(cam_approx(cam.yaw, saved_yaw, 1.0e-12))
  assert_true(cam_approx(cam.unwrapped_yaw, saved_unwrapped, 1.0e-12))
  assert_true(cam_approx(cam.pitch, saved_pitch, 1.0e-12))

  // Stale epoch sample is rejected by nav_frame_heading without mutating camera state
  assert_false(
    cam.apply_locked_mouse_delta_in_epoch(
      50.0,
      20.0,
      900.0,
      1.0,
      false,
      prev_epoch,
    ),
  )
  assert_false(
    cam.apply_drag_delta_in_epoch(50.0, 20.0, 1.0, false, prev_epoch),
  )
  assert_true(cam_approx(cam.yaw, saved_yaw, 1.0e-12))
  assert_true(cam_approx(cam.pitch, saved_pitch, 1.0e-12))

  // Current epoch sample succeeds immediately
  assert_true(
    cam.apply_locked_mouse_delta_in_epoch(
      50.0,
      -25.0,
      905.0,
      1.0,
      false,
      next_epoch,
    ),
  )
  assert_true(cam_approx(cam.pitch, saved_pitch + 0.05, 1.0e-12))
}

///|
test "Proved FOV kernels clamp base FOV and sprint boost for integer and fractional settings" {
  // Base FOV clamping via proved clamp_fov_deg
  let cam = CameraController::new(base_fov_deg=45.0)
  assert_eq(cam.base_fov_deg, 60.0)
  assert_eq(cam.current_fov_deg, 60.0)

  cam.set_base_fov(72.5)
  assert_true(cam_approx(cam.base_fov_deg, 72.5, 1.0e-12))
  for _ in 0..<120 {
    cam.step(1.0 / 60.0, true, true, false, false, true, 7.0, 0.0)
    assert_true(cam.current_fov_deg >= 60.0 && cam.current_fov_deg <= 100.0)
  }
  assert_true(cam_approx(cam.current_fov_deg, 77.5, 0.02))

  // Fractional base FOV near upper bound caps strictly at proved 100.0 deg under sprint
  cam.set_base_fov(96.5)
  for _ in 0..<120 {
    cam.step(1.0 / 60.0, true, true, false, false, true, 7.0, 0.0)
    assert_true(cam.current_fov_deg <= 100.0)
  }
  assert_true(cam_approx(cam.current_fov_deg, 100.0, 0.02))

  // Non-finite pitch & yaw bounds remain finite
  let nan = 0.0 / 0.0
  let inf = 1.0 / 0.0
  assert_eq(clamp_pitch(nan), DEFAULT_PITCH)
  assert_eq(clamp_pitch(inf), DEFAULT_PITCH)
  assert_eq(clamp_pitch(1.5401), MAX_PITCH)
  assert_eq(clamp_pitch(-1.5401), -MAX_PITCH)
  assert_eq(wrap_yaw(nan), DEFAULT_YAW)
  assert_eq(wrap_yaw(inf), DEFAULT_YAW)
}
