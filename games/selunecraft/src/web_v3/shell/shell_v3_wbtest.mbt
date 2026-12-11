///|
test "SWB3-065/002/008/009/018: ShellV3 headless boot, 600-frame zero-alloc rAF loop, input arbitration, and disposal" {
  let shell = match ShellV3::new_headless(css_width=1280, css_height=720, dpr=1.0, arena_bytes=1048576) {
    Ok(s) => s
    Err(e) => abort("shell init failed: " + e)
  }
  let port = @canvas.MockCanvasPort::new()
  // Before bootstrap, scheduling frames or dispatching input is refused (`SWB3-002`)
  assert_eq(shell.is_bootstrapped(), false)
  assert_eq(shell.schedule_next_frame(port, fn(_, _, _) { () }), Err(NotBootstrapped))
  assert_eq(shell.dispatch_input(port, KeyDown("KeyW")), false)

  // Explicit bootstrap stages 262,144-byte voxel atlas into StagingArena
  assert_eq(shell.bootstrap(port), Ok(262144))
  assert_eq(shell.is_bootstrapped(), true)
  assert_eq(port.backing_size(), (1280, 720))

  // DPR resize updates backing dimensions cleanly
  assert_true(shell.resize(port, 1280, 720, 1.5) is Ok(_))
  assert_eq(port.backing_size(), (1920, 1080))

  // Pointer lock & look delta routing
  assert_eq(
    shell.dispatch_input(
      port,
      PointerDown(button=0, css_x=640.0, css_y=360.0, trusted=true),
    ),
    true,
  )
  let ep = shell.controller().epoch()
  assert_eq(shell.dispatch_input(port, PointerLockGranted(epoch=ep)), true)

  // 600-frame zero-alloc rAF loop writing matrices into StagingArena
  let mut total_dx = 0.0
  for f = 0; f < 600; f = f + 1 {
    if f % 10 == 0 {
      let _ = shell.dispatch_input(
        port,
        PointerMove(css_x=640.0, css_y=360.0, dx=2.0, dy=-1.0, locked=true),
      )
    }
    let rid = match
      shell.schedule_next_frame(port, fn(tick, dx, _dy) {
        total_dx = total_dx + dx
        let _ = shell
          .arena()
          .write_f32(@arena.ARENA_UNIFORM_OFFSET, Float::from_double(tick.now_ms))
      }) {
      Ok(id) => id
      Err(_) => abort("schedule failed")
    }
    assert_eq(port.fire_raf(rid, (f * 16).to_double()), true)
  }
  assert_eq(shell.frame_count(), 600)
  assert_eq(shell.max_frame_allocs(), 0)
  assert_eq(total_dx, 120.0)

  // Clean disposal invalidates arena & rejects late frames/inputs (`SWB3-007`)
  shell.dispose(port)
  assert_eq(shell.is_bootstrapped(), false)
  assert_eq(shell.arena().is_disposed(), true)
  assert_eq(shell.dispatch_input(port, KeyDown("KeyW")), false)
}
