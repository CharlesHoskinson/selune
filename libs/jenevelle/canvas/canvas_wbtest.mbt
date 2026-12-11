///|
/// Whitebox tests for `libs/jenevelle/canvas` (`SWB3-002`, `SWB3-007`..`SWB3-010`).

///|
test "SWB3-002: BrowserCanvasPort defaults strictly to headless NotBootstrapped" {
  let bp = BrowserCanvasPort::new_headless("game-canvas")
  assert_eq(CanvasPort::is_live(bp), false)
  let ctrl = match CanvasController::new() {
    Ok(c) => c
    Err(_) => abort("init failed")
  }
  assert_eq(ctrl.resize(bp, 800, 600, 1.0), Err(NotBootstrapped))
  assert_eq(ctrl.schedule_frame(bp, fn(_) { () }), Err(NotBootstrapped))
}

///|
test "SWB3-008: single pending rAF, monotonic clamped frame clock, and disposal cutoff" {
  let port = MockCanvasPort::new()
  let ctrl = match CanvasController::new(max_dt_ms=50.0) {
    Ok(c) => c
    Err(_) => abort("init failed")
  }
  let ticks : Array[FrameTick] = []
  let r1 = match ctrl.schedule_frame(port, fn(t) { ticks.push(t) }) {
    Ok(id) => id
    Err(_) => abort("schedule 1 failed")
  }
  assert_eq(ctrl.has_pending_frame(), true)
  // Second concurrent request MUST be rejected while one is pending
  assert_eq(
    ctrl.schedule_frame(port, fn(t) { ticks.push(t) }),
    Err(FrameAlreadyPending),
  )

  // Normal frame at 100ms
  assert_eq(port.fire_raf(r1, 100.0), true)
  assert_eq(ticks.length(), 1)
  assert_eq(ticks[0].now_ms, 100.0)
  assert_eq(ticks[0].dt_ms, 0.0)

  // Backward timestamp (80ms < 100ms) MUST never step backward
  let r2 = match ctrl.schedule_frame(port, fn(t) { ticks.push(t) }) {
    Ok(id) => id
    Err(_) => abort("schedule 2 failed")
  }
  assert_eq(port.fire_raf(r2, 80.0), true)
  assert_eq(ticks[1].now_ms, 100.0)
  assert_eq(ticks[1].dt_ms, 0.0)

  // Tab suspension jump (5000ms) MUST clamp dt_ms to max_dt_ms (50ms)
  let r3 = match ctrl.schedule_frame(port, fn(t) { ticks.push(t) }) {
    Ok(id) => id
    Err(_) => abort("schedule 3 failed")
  }
  assert_eq(port.fire_raf(r3, 5000.0), true)
  assert_eq(ticks[2].now_ms, 5000.0)
  assert_eq(ticks[2].dt_ms, 50.0)

  // SWB3-007: disposal cancels pending rAF and rejects subsequent schedules
  let r4 = match ctrl.schedule_frame(port, fn(t) { ticks.push(t) }) {
    Ok(id) => id
    Err(_) => abort("schedule 4 failed")
  }
  ctrl.dispose(port)
  assert_eq(port.raf_cancel_count(), 1)
  assert_eq(port.fire_raf(r4, 5016.0), false)
  assert_eq(ticks.length(), 3)
  assert_eq(ctrl.schedule_frame(port, fn(_) { () }), Err(Disposed))
}

///|
test "SWB3-009: pointer lock epoch arbitration, stale grant rejection, unlocked drag, and menu takeover" {
  let port = MockCanvasPort::new()
  let ctrl = match CanvasController::new() {
    Ok(c) => c
    Err(_) => abort("init failed")
  }
  // 1. Trusted click requests pointer lock under bumped epoch
  assert_eq(
    ctrl.handle_input(
      port,
      PointerDown(button=0, css_x=640.0, css_y=360.0, trusted=true),
    ),
    true,
  )
  let ep1 = ctrl.epoch()
  assert_eq(ctrl.lock_state(), Pending(ep1))

  // 2. Menu opens BEFORE lock grant arrives -> cancels pending lock & clears held inputs
  assert_eq(ctrl.handle_input(port, KeyDown("KeyW")), true)
  assert_eq(ctrl.held_key_count(), 1)
  assert_eq(ctrl.handle_input(port, MenuOpened), true)
  assert_eq(ctrl.owner(), Menu)
  assert_eq(ctrl.held_key_count(), 0)
  assert_eq(ctrl.held_buttons(), 0)
  assert_eq(ctrl.lock_state(), Unlocked)

  // 3. Stale grant from ep1 MUST be ignored (and exit_pointer_lock called)
  let exits_before = port.lock_exit_count()
  assert_eq(ctrl.handle_input(port, PointerLockGranted(epoch=ep1)), false)
  assert_eq(ctrl.lock_state(), Unlocked)
  assert_eq(port.lock_exit_count(), exits_before + 1)

  // 4. Close menu, re-request lock, grant matching epoch -> locked deltas accepted, unlocked ignored
  assert_eq(ctrl.handle_input(port, MenuClosed), true)
  assert_eq(
    ctrl.handle_input(
      port,
      PointerDown(button=0, css_x=100.0, css_y=100.0, trusted=true),
    ),
    true,
  )
  let ep2 = ctrl.epoch()
  assert_eq(ctrl.handle_input(port, PointerLockGranted(epoch=ep2)), true)
  assert_eq(ctrl.lock_state(), Locked)
  assert_eq(
    ctrl.handle_input(
      port,
      PointerMove(css_x=100.0, css_y=100.0, dx=12.0, dy=-4.0, locked=true),
    ),
    true,
  )
  // Unlocked move while Locked MUST NOT double-emit deltas
  assert_eq(
    ctrl.handle_input(
      port,
      PointerMove(css_x=110.0, css_y=100.0, dx=10.0, dy=0.0, locked=false),
    ),
    false,
  )
  assert_eq(ctrl.take_look_deltas(), (12.0, -4.0))

  // 5. Escape releases lock and clears held keys
  assert_eq(ctrl.handle_input(port, KeyDown("KeyA")), true)
  assert_eq(ctrl.handle_input(port, EscapePressed), true)
  assert_eq(ctrl.lock_state(), Unlocked)
  assert_eq(ctrl.held_key_count(), 0)

  // 6. Pointer lock fault falls back cleanly to UnlockedDrag
  port.set_lock_fault(true)
  assert_eq(
    ctrl.handle_input(
      port,
      PointerDown(button=0, css_x=200.0, css_y=200.0, trusted=true),
    ),
    true,
  )
  assert_eq(ctrl.owner(), UnlockedDrag)
  assert_eq(
    ctrl.handle_input(
      port,
      PointerMove(css_x=215.0, css_y=205.0, dx=15.0, dy=5.0, locked=false),
    ),
    true,
  )
  assert_eq(ctrl.take_look_deltas(), (15.0, 5.0))
  assert_eq(ctrl.handle_input(port, PointerUp(button=0)), true)
  assert_eq(ctrl.owner(), Canvas)
}

///|
test "SWB3-010: bounded DPR resize, invalid size rejection, synchronized hit coords, and 64-bit coords" {
  let port = MockCanvasPort::new()
  let ctrl = match CanvasController::new(css_width=800, css_height=600, dpr=1.0) {
    Ok(c) => c
    Err(_) => abort("init failed")
  }
  // Fractional DPR 1.5 -> 1200x900
  let s2 = match ctrl.resize(port, 800, 600, 1.5) {
    Ok(s) => s
    Err(_) => abort("resize 1.5 failed")
  }
  assert_eq(s2.backing_width, 1200)
  assert_eq(s2.backing_height, 900)
  assert_eq(port.backing_size(), (1200, 900))

  // Invalid zero or oversized viewport leaves last valid snapshot intact
  assert_true(ctrl.resize(port, 0, 600, 1.5) is Err(InvalidViewport(_)))
  assert_true(ctrl.resize(port, 3000, 3000, 2.0) is Err(InvalidViewport(_)))
  assert_eq(ctrl.viewport().snapshot_id, s2.snapshot_id)
  assert_eq(ctrl.viewport().backing_width, 1200)

  // Hit coordinates project through the active snapshot
  assert_eq(
    ctrl.handle_input(
      port,
      PointerDown(button=0, css_x=400.0, css_y=300.0, trusted=false),
    ),
    true,
  )
  assert_eq(ctrl.last_hit(), { x: 600.0, y: 450.0, snapshot_id: s2.snapshot_id })

  // 64-bit negative floor-div & chunk/region mapping
  assert_eq(world_to_chunk_i64(2147483656L, -1L), (134217728L, -1L))
  assert_eq(chunk_local_i64(2147483656L, -1L), (8, 15))
  assert_eq(chunk_to_region_i64(-1L, -33L), (-1L, -2L))
}
