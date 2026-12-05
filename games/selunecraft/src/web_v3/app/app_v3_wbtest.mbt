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
  // Stone (blockId=3, slot=1) maps to real stone tile, distinct from Grass (blockId=1, slot=0)
  assert_true(held_tile_for_block_or_slot(3, 1) != held_tile_for_block_or_slot(1, 0))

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
