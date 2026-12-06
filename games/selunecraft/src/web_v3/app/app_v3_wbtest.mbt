///|
test "SWB3-065/070: AppV3Core integrates all 8 web_v3 subsystems with 0 frame allocs across 3 targets" {
  let app = match AppV3Core::new_mock(world_id="sc3-app-test") {
    Ok(a) => a
    Err(e) => abort("AppV3Core::new_mock failed: " + e)
  }
  assert_eq(app.shell.is_bootstrapped(), true)
  assert_eq(app.renderer.program_count(), 13)
  assert_eq(app.renderer.atlas_uploaded(), true)
  assert_eq(app.audio.is_manifest_valid(), true)
  assert_eq(app.worker_client.pool().is_available(), true)
  assert_eq(selune_abi_version(), 3)
  assert_eq(selune_abi_digest_word(0), 0x53f9f56eU)
  assert_eq(selune_abi_digest_word(7), 0x87f28846U)
  assert_eq(selune_app_wasm_gc_boot(1, 1), 1)
  assert_eq(selune_app_wasm_gc_boot(0, 1), 0)

  // Open storage authority on MockOpfsPort
  let mut opened = false
  let _ = app.storage_session.open_active_world(1000L, create_new=true, fn(res) {
    opened = res is Ok(_)
  })
  assert_eq(opened, true)
  let sample_hud = "{\"x\":1.0,\"tod\":0.752,\"flying\":true,\"health\":14,\"hunger\":9,\"dead\":false}"
  assert_eq(json_scan_int_after(sample_hud, "\"health\":", 20), 14)
  assert_eq(json_scan_int_after(sample_hud, "\"hunger\":", 20), 9)
  assert_eq(json_scan_bool_after(sample_hud, "\"dead\":", true), false)
  assert_eq(json_scan_bool_after(sample_hud, "\"flying\":", false), true)
  let scanned_tod = json_scan_double_after(sample_hud, "\"tod\":", 0.25)
  assert_true((scanned_tod - 0.752).abs() < 0.001)
  // Grass (blockId=1, slot=0) maps to 3 distinct faces (top=0, side=1, bottom=2); Stone (3, 1) differs
  assert_eq(held_tiles_for_block_or_slot(1, 0), (0, 1, 2))
  assert_true(held_tiles_for_block_or_slot(3, 1) != (0, 1, 2))

  // Upload a packed v3 subchunk and run 60 warmed frames verifying 0 arena & port allocs
  app.renderer.set_use_packed_vertices(true)
  let dummy_vtx = FixedArray::make(24 * 8, b'\x00')
  assert_true(
    app.renderer.upload_v3_subchunk(app.mock_gl, 0, 1, 0, dummy_vtx, 24 * 8) is Ok(_),
  )
  for f = 0; f < 60; f = f + 1 {
    let st = match
      app.renderer.render_frame(app.mock_gl, {
        tod: 0.25,
        lunar_phase: 0,
        daylight: 1.0,
        cam_x: 8.0,
        cam_y: 26.0,
        cam_z: 8.0,
        in_water: false,
        width: 1280,
        height: 720,
        v3_mode: true,
        moonglow_t_s: f.to_double() * 0.016,
        moonglow_cx: 8.0,
        moonglow_cy: 26.0,
        moonglow_cz: 8.0,
        active_entities: 8,
        active_particles: 12,
        active_point_lights: 2,
      }) {
      Ok(r) => r
      Err(_) => abort("render_frame failed")
    }
    assert_eq(st.arena_frame_allocs, 0)
    assert_eq(st.port_frame_allocs, 0)
    assert_eq(st.packed_subchunk_draws, 1)
  }
  assert_eq(app.renderer.max_frame_allocs(), 0)
}

///|
test "SWB3-042: mc_v3_replace_chunk_canonical restores disk bytes and clears edit overlay" {
  let _ = @scweb.mc_new_world(0, 42, 1, 1)
  let _ = @scweb.mc_v3_enable_mode(true)
  let disk_bytes = @scweb.mc_v3_chunk_canonical_bytes(3, 3)
  assert_eq(disk_bytes.length(), 24588)
  // Mutate a block in chunk (3,3) via mc_break / mc_place or direct step
  let _ = @scweb.mc_step(0.0, 0.0, 0.0, 0.0, 0.0, -0.5, false, false, 0.0, 0)
  let _ = @scweb.mc_break()
  let after_edit = @scweb.mc_v3_chunk_canonical_bytes(3, 3)
  assert_eq(after_edit.length(), 24588)
  // Malformed bytes must fail closed without corrupting live chunk
  assert_eq(@scweb.mc_v3_replace_chunk_canonical(3, 3, Bytes::make(16, b'\x00')), false)
  // Keep Disk restores exact canonical bytes and clears dirty entry for (3,3)
  let gen_before = @scweb.mc_voxel_dirty_gen()
  assert_eq(@scweb.mc_v3_replace_chunk_canonical(3, 3, disk_bytes), true)
  assert_true(@scweb.mc_voxel_dirty_gen() > gen_before)
  let restored = @scweb.mc_v3_chunk_canonical_bytes(3, 3)
  assert_eq(restored, disk_bytes)
  let dirty = @scweb.mc_v3_drain_dirty_coords()
  assert_true(!dirty.contains("[3,3]"))
}

///|
test "SWB3-075: compute_frame_pacing computes avg, 1% low, p95, p99 without allocation" {
  let samples = FixedArray::make(100, 16.0)
  // Inject 1 slow spike (50 ms) and 4 medium frames (25 ms)
  samples[0] = 50.0
  samples[1] = 25.0
  samples[2] = 25.0
  samples[3] = 25.0
  samples[4] = 25.0
  let (avg_ms, p50_ms, p95_ms, p99_ms, avg_fps, low_1pct_fps) = compute_frame_pacing(
    samples,
    100,
  )
  // Average = (95*16 + 4*25 + 50) / 100 = 1670 / 100 = 16.7 ms
  assert_true((avg_ms - 16.7).abs() < 0.01)
  assert_true((avg_fps - 1000.0 / 16.7).abs() < 0.1)
  assert_true((p50_ms - 16.0).abs() < 0.01)
  assert_true((p95_ms - 25.0).abs() < 0.01)
  assert_true((p99_ms - 50.0).abs() < 0.01)
  assert_true((low_1pct_fps - 20.0).abs() < 0.1)

  // Empty buffer returns zeroes safely
  let (e_avg, _, _, _, e_fps, _) = compute_frame_pacing(samples, 0)
  assert_eq(e_avg, 0.0)
  assert_eq(e_fps, 0.0)
}

///|
test "SC2-NAV-010/011: pointer-lock zombie guard, raw-error retry, and focusout preservation (#541)" {
  // Never demote during 180 ms lock-entry grace snap even on large client jump
  assert_eq(should_demote_zombie_lock(true, 0.0, 0.0, 20.0, 20.0), false)
  // Never demote on active non-zero relative look movement
  assert_eq(should_demote_zombie_lock(false, 3.0, -1.0, 14.0, 0.0), false)
  // Static mouse (0,0) and sub-8px OS jitter never kick the player out of lock
  assert_eq(should_demote_zombie_lock(false, 0.0, 0.0, 0.0, 0.0), false)
  assert_eq(should_demote_zombie_lock(false, 0.0, 0.0, 4.0, 3.0), false)
  // Real post-grace cursor escape (F7e +14px jump) IS caught
  assert_eq(should_demote_zombie_lock(false, 0.0, 0.0, 14.0, 0.0), true)

  // Raw movement errors (NotSupportedError / TypeError / SecurityError) retry std lock when activation is live and no Escape cooldown
  assert_eq(
    should_retry_std_lock_after_raw_error(true, "NotSupportedError", 0, true, true, false),
    true,
  )
  assert_eq(
    should_retry_std_lock_after_raw_error(true, "SecurityError", 0, true, true, false),
    true,
  )
  // Escape cooldown blocks retry cleanly
  assert_eq(
    should_retry_std_lock_after_raw_error(true, "SecurityError", 400, true, true, false),
    false,
  )
  // Already-standard lock or missing activation does not loop
  assert_eq(
    should_retry_std_lock_after_raw_error(false, "TypeError", 0, true, true, false),
    false,
  )
  assert_eq(
    should_retry_std_lock_after_raw_error(true, "NotSupportedError", 0, false, true, false),
    false,
  )

  // focusout microtask preserves active/pending pointer lock when document still has focus and active element is non-editable
  assert_eq(should_reset_on_focusout(true, false, true, false, true), false)
  // Real focus loss or focusing an editable input STILL resets ownership
  assert_eq(should_reset_on_focusout(true, false, false, false, true), true)
  assert_eq(should_reset_on_focusout(true, false, true, true, true), true)
}

///|
test "SC3-R3-F8: Creative non-block item (Stick) never renders a fake Grass cube viewmodel" {
  // Creative slot 0 holding a non-block Stick (blockId=0, selectedItem="stick", selectedCount=4) -> 0 (hand, NOT Grass!)
  assert_eq(resolve_effective_held_block_id(0, 0, "stick", 4, true, 0), 0)
  // Survival slot 0 holding Stick -> 0
  assert_eq(resolve_effective_held_block_id(0, 0, "stick", 4, false, 0), 0)
  // Truly empty Creative slot 0 falls back to hotbar block Grass (1)
  assert_eq(resolve_effective_held_block_id(0, 0, "", 0, true, 0), 1)
  // Placeable block (Torch=21) renders its true block ID
  assert_eq(resolve_effective_held_block_id(0, 21, "torch", 8, true, 0), 21)
  // Held 3D gear (MoonsteelSword) yields 0 so GLB gear viewmodel renders instead of a cube
  assert_eq(
    resolve_effective_held_block_id(1, 0, "moonsteel_sword", 1, true, 0),
    0,
  )
}

///|
test "SC2-NAV-001/007: camera kernel mouse sign convention, epoch fencing, and lock policy" {
  let _ = @scweb.mc_new_world(0, 42, 0, 0)
  @scweb.mc_cam_set_angles(0.0, 0.0)
  let ep = @scweb.mc_nav_epoch()
  // Mouse right (dx > 0) turns RIGHT (yaw decreases in right-handed +Z forward frame)
  assert_eq(
    @scweb.mc_cam_mouse_delta_epoch(80.0, 0.0, false, 1000.0, 1.0, false, ep),
    true,
  )
  let _ = @scweb.mc_cam_step(0.016, true, true, false, false, false, 0.0, 0.0, 72.0)
  assert_true(@scweb.mc_cam_yaw() < -0.05)

  // Mouse up (dy < 0) with invert_y=false looks UP (pitch increases)
  @scweb.mc_cam_set_angles(0.0, 0.0)
  assert_eq(
    @scweb.mc_cam_mouse_delta_epoch(0.0, -80.0, false, 1020.0, 1.0, false, ep),
    true,
  )
  let _ = @scweb.mc_cam_step(0.016, true, true, false, false, false, 0.0, 0.0, 72.0)
  assert_true(@scweb.mc_cam_pitch() > 0.05)

  // Mouse up (dy < 0) with invert_y=true looks DOWN (pitch decreases)
  @scweb.mc_cam_set_angles(0.0, 0.0)
  assert_eq(
    @scweb.mc_cam_mouse_delta_epoch(0.0, -80.0, false, 1040.0, 1.0, true, ep),
    true,
  )
  let _ = @scweb.mc_cam_step(0.016, true, true, false, false, false, 0.0, 0.0, 72.0)
  assert_true(@scweb.mc_cam_pitch() < -0.05)

  // Stale epoch delta MUST be rejected after mc_cancel_held_input bumps epoch
  @scweb.mc_cancel_held_input()
  let ep2 = @scweb.mc_nav_epoch()
  assert_true(ep2 > ep)
  assert_eq(
    @scweb.mc_cam_mouse_delta_epoch(80.0, 0.0, false, 1060.0, 1.0, false, ep),
    false,
  )

  // Pointer-lock admission kernel enforces activation, cooldown, pending, and rate cap (<10/2s)
  assert_eq(@scweb.mc_nav_lock_policy(false, false, true, false, 0, 0), 0)
  assert_eq(@scweb.mc_nav_lock_policy(true, false, true, false, 0, 500), 0)
  assert_eq(@scweb.mc_nav_lock_policy(true, false, true, false, 9, 0), 0)
  assert_eq(@scweb.mc_nav_lock_policy(true, false, true, true, 0, 0), 0)
  assert_eq(@scweb.mc_nav_lock_policy(true, false, true, false, 0, 0), 1)
  assert_eq(@scweb.mc_nav_lock_policy(true, true, false, false, 0, 0), 2)
}

///|
test "debug snap UTC stamp: known dates, leap day, and bad input" {
  assert_eq(debug_snap_utc_stamp(0.0), "19700101T000000Z")
  assert_eq(debug_snap_utc_stamp(1700000000000.0), "20231114T221320Z")
  assert_eq(debug_snap_utc_stamp(1709251199000.0), "20240229T235959Z")
  assert_eq(debug_snap_utc_stamp(1796515200000.0), "20261206T000000Z")
  assert_eq(debug_snap_utc_stamp(0.0 / 0.0), "19700101T000000Z")
  assert_eq(debug_snap_utc_stamp(-5.0), "19700101T000000Z")
}
