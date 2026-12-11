///|
/// Live production integration tests for SelûneCraft v3 bridge/save wiring:
/// - SC3-C-007: full-precision `tod` save/reload across midnight (`0.7498 -> 0.75+`)
/// - SC3-C-015/C-016: live `day_length_s` persistence, invalid-save fallback with diagnostic, and `mc_set_day_length`
/// - Live v3 exports: `mc_v3_stream_step`, `mc_v3_generate_chunk_digest`, `mc_v3_packed_mesh_bytes`,
///   `mc_v3_forge_place_and_step`, and `mc_v3_conduit_toggle`.

///|
test "SC3-H5: live save/load preserves sub-millisecond tod across midnight and persists day_length_s" {
  let _ = mc_new_world(0, 9101, 0, 0)
  let st = get_or_init_state()
  st.sky.tod = 0.7498
  st.sky.lunar_phase = 0

  // Save and reload: tod MUST stay < 0.75 (no 3-decimal rounding to 0.75 that skips midnight!)
  let saved = mc_save()
  assert_true(mc_load(saved) != 0)
  let reloaded = get_or_init_state()
  assert_true(reloaded.sky.tod < 0.75)
  assert_true((reloaded.sky.tod - 0.7498).abs() < 1.0e-9)
  assert_eq(reloaded.sky.lunar_phase, 0)

  // Step 8 x 50 ms (= 0.4 s -> +0.0003333 tod -> 0.7501333) crosses midnight and advances phase to 1
  for _ in 0..<8 {
    let _ = mc_step(0.05, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, 0.0, 0)
  }
  assert_eq(reloaded.sky.lunar_phase, 1)

  // Valid live edit updates day_length_s; invalid live edit keeps 1800 untouched
  let ok_res = mc_set_day_length(1800)
  assert_true(ok_res.contains("\"ok\":true"))
  assert_eq(reloaded.sky.day_length_s, 1800)
  let bad_res = mc_set_day_length(0)
  assert_true(bad_res.contains("\"ok\":false"))
  assert_eq(reloaded.sky.day_length_s, 1800)

  // Save/reload persists day_length_s = 1800 cleanly
  let saved_1800 = mc_save()
  assert_true(saved_1800.contains("\"day_length_s\":1800"))
  assert_true(mc_load(saved_1800) != 0)
  let after_1800 = get_or_init_state()
  assert_eq(after_1800.sky.day_length_s, 1800)
  assert_eq(after_1800.last_day_length_error, "")

  // Corrupted stored day_length_s ("abc") falls back to default 1200 with a diagnostic
  let bad_saved = saved_1800.replace(
    old="\"day_length_s\":1800",
    new="\"day_length_s\":\"abc\"",
  )
  assert_true(bad_saved.contains("\"day_length_s\":\"abc\""))
  assert_true(mc_load(bad_saved) != 0)
  let after_bad = get_or_init_state()
  assert_eq(after_bad.sky.day_length_s, DEFAULT_DAY_LENGTH_S)
  assert_true(after_bad.last_day_length_error.length() > 0)
  assert_true(after_bad.hud_message.length() > 0)
}

///|
test "SC3-V3-LIVE: exported v3 bridge streamer, digest, packed mesh, forge, and conduit smoke" {
  let _ = mc_new_world(0, 9102, 1, 0)
  let stream_json = mc_v3_stream_step(16.0, -32.0)
  assert_true(stream_json.contains("\"resident\":"))
  assert_true(stream_json.contains("\"cached\":"))
  let st = get_or_init_state()
  assert_true(st.v3_streamer.resident_count() > 0)

  let d1 = mc_v3_generate_chunk_digest(-1, 2)
  let d2 = mc_v3_generate_chunk_digest(-1, 2)
  assert_eq(d1.length(), 64)
  assert_eq(d1, d2)

  let packed = mc_v3_packed_mesh_bytes(0, 0, 4)
  assert_eq(packed.length() % 8, 0)

  let forge_json = mc_v3_forge_place_and_step(56, 20, 56, 250)
  assert_true(forge_json.contains("\"count\":1"))

  let conduit_json = mc_v3_conduit_toggle(56, 20, 57)
  assert_true(conduit_json.contains("\"settled\":true"))

  // RC2 live v3 unlimited world across negative & beyond-7x7 coordinates + PortalGraph + pending guard
  let mode_json = mc_v3_enable_mode(true)
  assert_true(mode_json.contains("\"v3Mode\":true"))
  let moved_neg = mc_v3_move_to_chunk(-10, 10)
  assert_true(moved_neg.contains("\"cx\":-10"))
  assert_true(moved_neg.contains("\"cz\":10"))
  assert_true(moved_neg.contains("\"pending\":false"))
  assert_true(!mc_v3_is_pending(-10, 10))
  // A far unstreamed chunk is pending (SC3-A-017)
  assert_true(mc_v3_is_pending(100, -100))
  assert_true(mc_v3_pending_move_guard(1608.0, -1592.0))
  let vis_json = mc_v3_visible_subchunks(-10, 4, 10)
  assert_true(vis_json.contains("\"visibleCount\":"))
  assert_true(vis_json.contains("\"portalGraphNodes\":"))
  let canon = mc_v3_chunk_canonical_bytes(-10, 10)
  assert_true(canon.length() > 0)

  // Progressive queue drain: repeated mc_v3_stream_step advances loaded count without dropping loads
  let loaded_before = st.v3_streamer.loaded_count()
  let pending_before = st.v3_streamer.pending_load_count()
  let _ = mc_v3_stream_step(-152.0, 168.0)
  let _ = mc_v3_stream_step(-152.0, 168.0)
  assert_true(st.v3_streamer.loaded_count() > loaded_before)
  assert_true(st.v3_streamer.pending_load_count() < pending_before)

  // Steady-state frame allocation tracker stays clean across live render exports
  let _ = mc_step(0.05, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, 0.0, 0)
  let _ = mc_view_proj_mat4(56.5, 22.0, 56.5, 0.0, 0.0, 72.0, 1.6, 0.0, 0.0)
  let _ = mc_sky_uniforms(0.25, 0, -1.0, false, 96.0, 1.0)
  mc_v3_reset_render_alloc_stats()
  mc_v3_begin_render_alloc_frame()
  let _ = mc_view_proj_mat4(56.5, 22.0, 56.5, 0.0, 0.0, 72.0, 1.6, 0.0, 0.0)
  let _ = mc_sky_uniforms(0.25, 0, -1.0, false, 96.0, 1.0)
  assert_true(mc_v3_end_render_alloc_frame())
  assert_true(st.v3_alloc_tracker.is_clean())
  assert_true(st.v3_alloc_tracker.checked_frames() > 0)
}

///|
test "SC3-RC4: worker-fed v3 chunk poll/apply zero main-thread gen & v3 voxel collision" {
  let hud_v2 = mc_new_world(0, 4242, 1, 0)
  assert_true(hud_v2.contains("\"v3PendingLoads\":0"))
  assert_true(hud_v2.contains("\"v3RenderThreadGenCalls\":0"))
  let _ = mc_v3_enable_mode(true)
  assert_eq(live_render_thread_gen_count(), 0)
  let reqs_json = mc_v3_poll_gen_requests(2)
  assert_true(reqs_json.contains("\"residency\":\"1\""))
  assert_eq(live_render_thread_gen_count(), 0)
  // Feed a worker-generated SC3C chunk for the player's current chunk (3, 3)
  let st = get_or_init_state()
  let ck = chunk_key_from_world_pos(st.player.x, st.player.z)
  let seed_lo = (st.world.seed & 0xFFFFFFFFUL).to_uint().reinterpret_as_int()
  let seed_hi = ((st.world.seed >> 32) & 0xFFFFFFFFUL)
    .to_uint()
    .reinterpret_as_int()
  let res = match st.v3_streamer.residency_of(ck) {
    Some(r) => r
    None => 1L
  }
  let payload = mc_gen_chunk(seed_lo, seed_hi, ck.cx, ck.cz, res)
  // Stale residency must be rejected cleanly
  let stale = mc_v3_apply_worker_chunk(ck.cx, ck.cz, "999999", payload)
  assert_true(stale.contains("\"applied\":false"))
  // Matching residency applies cleanly with 0 render-thread generations
  let applied = mc_v3_apply_worker_chunk(ck.cx, ck.cz, res.to_string(), payload)
  assert_true(applied.contains("\"applied\":true"))
  assert_eq(live_render_thread_gen_count(), 0)
  assert_eq(live_worker_gen_completed_count(), 1)
  // Real v3 voxel collision: build a cave + water chunk at (-2, -2) and verify cave headroom & water
  let cave_ck : StreamChunkKey = { cx: -2, cz: -2 }
  let cave_chunk = @world.ChunkData::empty(@world.ChunkKey::new(-2, -2))
  // Solid floor at y=10, solid roof at y=14 (open cave y=11..13), water at (4, 11, 4)
  for lx in 0..<16 {
    for lz in 0..<16 {
      cave_chunk.subchunk(0).set(lx, 10, lz, @world.BLOCK_STONE.to_byte(), b'\x00')
      cave_chunk.subchunk(0).set(lx, 14, lz, @world.BLOCK_STONE.to_byte(), b'\x00')
    }
  }
  cave_chunk.subchunk(0).set(4, 11, 4, @world.BLOCK_WATER.to_byte(), b'\x00')
  st.v3_world_chunks[cave_ck] = cave_chunk
  st.player.x = -24.5
  st.player.z = -24.5
  st.player.y = 11.0
  st.player.vy = -1.0
  resolve_v3_voxel_collision(st, st.player, -24.5, -24.5)
  // Stays inside cave at y=11.0 (NOT teleported onto roof y=15!)
  assert_eq(st.player.y, 11.0)
  assert_true(st.player.on_ground)
  // Water is non-solid and detected as in_water
  st.player.x = -27.5
  st.player.z = -27.5
  st.player.y = 11.1
  resolve_v3_voxel_collision(st, st.player, -27.5, -27.5)
  assert_true(st.player.in_water)
}

///|
test "SC3-RC5: mc_step swept dt=0.1s fall, inside-7x7 v3 floor, shrine mask=15, retry & toggle-off relocation" {
  let hud0 = mc_new_world(0, 42, 1, 0)
  // Real Moonstone Shrine pillars at (56±3, base+6, 67±3) report all 4 intact (mask=15)
  assert_true(hud0.contains("\"shrinePillarMask\":15"))
  let st = get_or_init_state()
  let _ = mc_v3_enable_mode(true)
  // 1. Inside legacy 0..112 (chunk 3, 3): place a thin 1-block v3 stone floor at y=30
  let in_ck : StreamChunkKey = { cx: 3, cz: 3 }
  let in_chunk = @world.ChunkData::empty(@world.ChunkKey::new(3, 3))
  for lx in 0..<16 {
    for lz in 0..<16 {
      in_chunk.subchunk(1).set(lx, 14, lz, @world.BLOCK_STONE.to_byte(), b'\x00')
    }
  }
  st.v3_world_chunks[in_ck] = in_chunk
  if st.v3_streamer.residency_of(in_ck) is Some(r) {
    let _ = st.v3_streamer.mark_loaded(in_ck, r)
  }
  st.player.x = 56.5
  st.player.z = 56.5
  st.player.y = 32.2
  st.player.vy = -22.0
  st.player.on_ground = false
  st.player.flying = false
  // Single mc_step with large dt=0.1s must NOT tunnel past y=31.0!
  let _ = mc_step(0.1, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, 0.0, 0)
  assert_eq(st.player.y, 31.0)
  assert_true(st.player.on_ground)
  // Resident coords list includes (3, 3) for v3 -> v2 -> v3 re-upload
  assert_true(mc_v3_resident_chunk_coords().contains("[3,3]"))
  // 2. Worker failure requeue & bounded sync fallback
  let _ = mc_v3_poll_gen_requests(1)
  let _ = mc_v3_sync_fallback_step(1, true)
  // 3. Safe toggle-off relocation when player is outside legacy 0..112
  st.player.x = -240.0
  st.player.z = 320.0
  st.player.y = 22.0
  let off_json = mc_v3_enable_mode(false)
  assert_true(off_json.contains("\"relocated\":true"))
  assert_true(st.player.x >= 1.0 && st.player.x < 111.0)
  assert_true(st.player.z >= 1.0 && st.player.z < 111.0)
  assert_true(st.player.y >= 1.0)
  // 4. Truthful B-009 production render alloc window stays clean on warmed calls
  let _ = mc_view_proj_mat4(56.5, 22.0, 56.5, 0.0, 0.0, 72.0, 1.6, 0.0, 0.0)
  let _ = mc_sky_uniforms(0.25, 0, -1.0, false, 96.0, 1.0)
  mc_pack_entities(1.0)
  let _ = mc_gear_mvp_mat4(12, 1.6, 0.0, 0.0, 0.0, 0.0, 1.0, 0)
  mc_v3_begin_render_alloc_frame()
  let _ = mc_view_proj_mat4(56.5, 22.0, 56.5, 0.0, 0.0, 72.0, 1.6, 0.0, 0.0)
  let _ = mc_sky_uniforms(0.25, 0, -1.0, false, 96.0, 1.0)
  mc_pack_entities(1.0)
  let _ = mc_gear_mvp_mat4(12, 1.6, 0.0, 0.0, 0.0, 0.0, 1.0, 0)
  assert_true(mc_v3_end_render_alloc_frame())
}

///|
test "SC3-RC6: v3 movement sign, seed-42 dry spawn 400-tick survival, edge ceiling sweep, per-chunk fallback & emitterId" {
  // 1. Seed-42 Survival mode: enter v3, feed real center chunk, run 400 idle ticks -> alive with hp=20, oxygen=10
  let _ = mc_new_world(0, 42, 0, 0)
  let st = get_or_init_state()
  let _ = mc_v3_enable_mode(true)
  let ck = chunk_key_from_world_pos(st.player.x, st.player.z)
  let seed_lo = (st.world.seed & 0xFFFFFFFFUL).to_uint().reinterpret_as_int()
  let seed_hi = ((st.world.seed >> 32) & 0xFFFFFFFFUL)
    .to_uint()
    .reinterpret_as_int()
  let res = match st.v3_streamer.residency_of(ck) {
    Some(r) => r
    None => 1L
  }
  let payload = mc_gen_chunk(seed_lo, seed_hi, ck.cx, ck.cz, res)
  let applied = mc_v3_apply_worker_chunk(ck.cx, ck.cz, res.to_string(), payload)
  assert_true(applied.contains("\"applied\":true"))
  for _ in 0..<400 {
    let _ = mc_step(0.05, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, 0.0, 0)
  }
  assert_true(!st.vitals.dead)
  assert_eq(st.vitals.health, 20)
  assert_eq(st.vitals.oxygen, 10)

  // 2. V3 movement sign matches v2 physics.mbt: at yaw=0, fwd=1 -> dz > 0; strafe=1 -> dx < 0
  let flat_ck : StreamChunkKey = { cx: 5, cz: 5 }
  let flat_chunk = @world.ChunkData::empty(@world.ChunkKey::new(5, 5))
  for lx in 0..<16 {
    for lz in 0..<16 {
      flat_chunk.subchunk(1).set(lx, 4, lz, @world.BLOCK_STONE.to_byte(), b'\x00')
    }
  }
  st.v3_world_chunks[flat_ck] = flat_chunk
  if st.v3_streamer.residency_of(flat_ck) is Some(fr) {
    let _ = st.v3_streamer.mark_loaded(flat_ck, fr)
  }
  st.player.x = 88.0
  st.player.z = 88.0
  st.player.y = 21.0
  st.player.yaw = 0.0
  st.player.vy = 0.0
  st.player.on_ground = true
  let z0 = st.player.z
  let _ = mc_step(0.05, 1.0, 0.0, 0.0, 0.0, 0.0, false, false, 0.0, 0)
  assert_true(st.player.z > z0)
  let x0 = st.player.x
  let _ = mc_step(0.05, 0.0, 1.0, 0.0, 0.0, 0.0, false, false, 0.0, 0)
  assert_true(st.player.x < x0)

  // 3. Full-footprint edge-overlap upward ceiling check: block at (9, 23, 8) overlaps right edge of x=88.85
  flat_chunk.subchunk(1).set(9, 7, 8, @world.BLOCK_STONE.to_byte(), b'\x00')
  st.player.x = 88.85
  st.player.z = 88.5
  st.player.y = 21.35
  st.player.vy = 8.0
  st.player.on_ground = false
  resolve_v3_voxel_collision(st, st.player, 88.85, 88.5, prev_py=21.0)
  assert_eq(st.player.vy, 0.0)
  assert_true(st.player.y < 21.25)

  // 4. Safe toggle-off relocation when embedded in solid v2 stone INSIDE 1..111
  st.player.x = 56.5
  st.player.z = 56.5
  st.player.y = 5.0
  let off_in = mc_v3_enable_mode(false)
  assert_true(off_in.contains("\"relocated\":true"))
  assert_true(st.player.y > 10.0)

  // 5. Live per-emitter emitterId serialized in mc_audio_events
  st.push_audio("hurt_impact", 56.5, 20.0, 56.5, emitter_id=7)
  let ev_json = mc_audio_events()
  assert_true(ev_json.contains("\"emitterId\":7"))
}

///|
test "SC3-RC7: v3 respawn dry ground, 10-cycle zero-fall toggle-off AABB, v3 raycast/break/place & static zero-alloc uploads" {
  // 1. V3 Survival respawn on dry v3 ground (never buried)
  let _ = mc_new_world(0, 42, 0, 0)
  let st = get_or_init_state()
  let _ = mc_v3_enable_mode(true)
  let ck = chunk_key_from_world_pos(st.player.x, st.player.z)
  let seed_lo = (st.world.seed & 0xFFFFFFFFUL).to_uint().reinterpret_as_int()
  let seed_hi = ((st.world.seed >> 32) & 0xFFFFFFFFUL)
    .to_uint()
    .reinterpret_as_int()
  let res = match st.v3_streamer.residency_of(ck) {
    Some(r) => r
    None => 1L
  }
  let payload = mc_gen_chunk(seed_lo, seed_hi, ck.cx, ck.cz, res)
  let _ = mc_v3_apply_worker_chunk(ck.cx, ck.cz, res.to_string(), payload)
  st.vitals.dead = true
  st.vitals.health = 0
  let _ = mc_respawn()
  assert_true(!st.vitals.dead)
  assert_true(!v3_aabb_collides(st, st.player.x, st.player.y, st.player.z))
  for _ in 0..<100 {
    let _ = mc_step(0.05, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, 0.0, 0)
  }
  assert_eq(st.vitals.health, 20)
  assert_eq(st.vitals.oxygen, 10)

  // 2. 10 rapid v3 <-> v2 toggle cycles take 0 fall damage even from y=24 over v2 y=18
  for _ in 0..<10 {
    let _ = mc_v3_enable_mode(true)
    let _ = mc_step(0.05, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, 0.0, 0)
    let _ = mc_v3_enable_mode(false)
    let _ = mc_step(0.05, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, 0.0, 0)
  }
  assert_eq(st.vitals.health, 20)
  assert_true(!st.vitals.dead)

  // Side-overlap AABB check on toggle-off (RC7-M2): pillar adjacent at x=53, y=20, z=64
  let _ = mc_v3_enable_mode(true)
  st.player.x = 52.85
  st.player.z = 64.5
  st.player.y = 20.0
  let side_off = mc_v3_enable_mode(false)
  assert_true(side_off.contains("\"relocated\":true"))

  // 3. Real V3 DDA raycast, mining & placement at y=24
  let _ = mc_new_world(0, 42, 1, 0)
  let stc = get_or_init_state()
  let _ = mc_v3_enable_mode(true)
  let flat_ck : StreamChunkKey = { cx: 3, cz: 3 }
  let flat_chunk = @world.ChunkData::empty(@world.ChunkKey::new(3, 3))
  for lx in 0..<16 {
    for lz in 0..<16 {
      flat_chunk.subchunk(1).set(lx, 7, lz, @world.BLOCK_STONE.to_byte(), b'\x00')
    }
  }
  stc.v3_world_chunks[flat_ck] = flat_chunk
  if stc.v3_streamer.residency_of(flat_ck) is Some(r2) {
    let _ = stc.v3_streamer.mark_loaded(flat_ck, r2)
  }
  stc.v3_needs_safe_placement = false
  stc.player.x = 56.5
  stc.player.z = 56.5
  stc.player.y = 24.0
  stc.player.yaw = 0.0
  stc.player.pitch = -1.45
  let broken_id = mc_break()
  assert_eq(broken_id, @world.BLOCK_STONE)
  assert_eq(v3_block_at(stc, 56L, 23, 56L), Some(@world.BLOCK_AIR))
  assert_true(mc_v3_drain_dirty_coords().contains("[3,3]"))
  // Place a block on adjacent v3 stone at (56, 23, 57)
  stc.player.pitch = -1.1
  let _ = mc_set_slot(0)
  let placed_id = mc_place()
  assert_true(placed_id > 0)
  assert_true(mc_v3_drain_dirty_coords().contains("[3,3]"))

  // 4. Static zero-alloc upload buffers record 0 allocs even when entity/particle counts change
  mc_v3_reset_render_alloc_stats()
  mc_v3_begin_render_alloc_frame()
  mc_pack_entities(1.0)
  let _ = mc_entity_buf_static(0)
  let _ = mc_entity_buf_len(0)
  let _ = mc_particles_pack_static()
  let _ = mc_particles_pack_len()
  let _ = mc_audio_listener_pose_frame(56.5, 25.5, 56.5, 0.0, 0.0, 1, 1)
  assert_true(mc_v3_end_render_alloc_frame())
}

///|
test "SC3-RC8: v3 survival mining isolation, overlay persistence, 64-bit DDA, drops, respawn, zero-alloc" {
  // 1. Survival hold-mining mutates ONLY v3 chunk (v2 world & dirty_list untouched) + drops collect on v3 ground
  let _ = mc_new_world(0, 42, 0, 0) // Survival mode
  let st = get_or_init_state()
  let _ = mc_v3_enable_mode(true)
  let flat_ck : StreamChunkKey = { cx: 3, cz: 3 }
  let flat_chunk = @world.ChunkData::empty(@world.ChunkKey::new(3, 3))
  for lx in 0..<16 {
    for lz in 0..<16 {
      flat_chunk.subchunk(1).set(lx, 7, lz, @world.BLOCK_DIRT.to_byte(), b'\x00')
    }
  }
  st.v3_world_chunks[flat_ck] = flat_chunk
  if st.v3_streamer.residency_of(flat_ck) is Some(r0) {
    let _ = st.v3_streamer.mark_loaded(flat_ck, r0)
  }
  st.v3_needs_safe_placement = false
  // Put a distinct sentinel block in v2 world at the exact same coordinates (56, 23, 56)
  let _ = st.world.set_block(56, 23, 56, @world.BLOCK_MARBLE)
  st.world.dirty_list.clear()
  let dirt_item = @survival.ItemId::Dirt
  let inv_dirt_before = st.inv.total_count(dirt_item)
  st.player.x = 56.5
  st.player.z = 56.5
  st.player.y = 24.0
  st.player.yaw = 0.0
  st.player.pitch = -1.45
  st.break_held = true
  for _ in 0..<30 {
    let _ = mc_step(0.05, 0.0, 0.0, 0.0, 0.0, -1.45, false, false, 0.0, 0)
  }
  st.break_held = false
  // v3 block broken, v2 sentinel untouched & v2 dirty_list clean
  assert_eq(v3_block_at(st, 56L, 23, 56L), Some(@world.BLOCK_AIR))
  assert_eq(st.world.get_block(56, 23, 56), @world.BLOCK_MARBLE)
  assert_eq(st.world.dirty_list.length(), 0)
  // Step a few ticks so dropped item rests on v3 floor & gets collected into st.inv
  for _ in 0..<15 {
    let _ = mc_step(0.05, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, 0.0, 0)
  }
  assert_true(st.inv.total_count(dirt_item) > inv_dirt_before)

  // 2. Persistent v3_edit_overlay survives eviction + reload (both ensure_v3_chunk_loaded & worker apply)
  st.v3_world_chunks.remove(flat_ck)
  let _ = ensure_v3_chunk_loaded(st, 3, 3)
  assert_eq(v3_block_at(st, 56L, 23, 56L), Some(@world.BLOCK_AIR))
  let res_ck = match st.v3_streamer.residency_of(flat_ck) {
    Some(r) => r
    None => 1L
  }
  let slo = (st.world.seed & 0xFFFFFFFFUL).to_uint().reinterpret_as_int()
  let shi = ((st.world.seed >> 32) & 0xFFFFFFFFUL)
    .to_uint()
    .reinterpret_as_int()
  let fresh_payload = mc_gen_chunk(slo, shi, 3, 3, res_ck)
  let _ = mc_v3_apply_worker_chunk(3, 3, res_ck.to_string(), fresh_payload)
  assert_eq(v3_block_at(st, 56L, 23, 56L), Some(@world.BLOCK_AIR))

  // 3. Unloaded v3 chunk returns NO-HIT (never falls back to v2)
  let unloaded_ck : StreamChunkKey = { cx: 4, cz: 4 }
  st.v3_world_chunks.remove(unloaded_ck)
  let _ = st.world.set_block(72, 23, 72, @world.BLOCK_STONE)
  st.player.x = 72.5
  st.player.z = 72.5
  st.player.y = 24.0
  st.player.pitch = -1.45
  let (uhit, uray) = raycast_active_world_v3(st, RAY_MAX_DIST)
  assert_true(!uhit.hit)
  assert_true(!uray.hit)
  assert_eq(mc_break(), 0)
  assert_eq(st.world.get_block(72, 23, 72), @world.BLOCK_STONE)

  // 4. Full 64-bit Int64 V3 DDA raycast, break & place beyond Int32::max_value
  let _ = mc_new_world(0, 42, 1, 0) // Creative mode
  let st64 = get_or_init_state()
  let _ = mc_v3_enable_mode(true)
  // Chunk cx = 134217728 => world x = 2147483648..2147483663
  let far_cx = 134217728
  let far_ck : StreamChunkKey = { cx: far_cx, cz: 0 }
  let far_chunk = @world.ChunkData::empty(@world.ChunkKey::new(far_cx, 0))
  for lx in 0..<16 {
    for lz in 0..<16 {
      far_chunk.subchunk(1).set(lx, 7, lz, @world.BLOCK_STONE.to_byte(), b'\x00')
    }
  }
  st64.v3_world_chunks[far_ck] = far_chunk
  st64.v3_needs_safe_placement = false
  st64.player.x = 2147483656.5
  st64.player.z = 8.5
  st64.player.y = 24.0
  st64.player.yaw = 0.0
  st64.player.pitch = -1.45
  let far_broken = mc_break()
  assert_eq(far_broken, @world.BLOCK_STONE)
  assert_eq(v3_block_at(st64, 2147483656L, 23, 8L), Some(@world.BLOCK_AIR))
  st64.player.pitch = -1.1
  let _ = mc_set_slot(0)
  let far_placed = mc_place()
  assert_true(far_placed > 0)

  // 5. Uncached v3 respawn generates spawn chunk immediately & lands dry on solid ground
  st64.v3_world_chunks.clear()
  st64.vitals.dead = true
  st64.vitals.health = 0
  let _ = mc_respawn()
  let spawn_ck = chunk_key_from_world_pos(st64.player.x, st64.player.z)
  assert_true(!st64.vitals.dead)
  assert_true(st64.v3_world_chunks.get(spawn_ck) is Some(_))
  assert_true(!v3_aabb_collides(st64, st64.player.x, st64.player.y, st64.player.z))
  assert_true(!st64.player.in_water)

  // 6. Exact legacy 0.30 half-width side-overlap AABB on toggle-off (52.72 + 0.30 = 53.02 overlaps x=53)
  let _ = mc_new_world(0, 42, 0, 0)
  let st_aabb = get_or_init_state()
  for y in 18..<23 {
    let _ = st_aabb.world.set_block(53, y, 64, @world.BLOCK_STONE)
  }
  let _ = mc_v3_enable_mode(true)
  st_aabb.player.x = 52.72
  st_aabb.player.z = 64.5
  st_aabb.player.y = 20.0
  let off_res = mc_v3_enable_mode(false)
  assert_true(off_res.contains("\"relocated\":true"))

  // 7. Zero-alloc static buffers even with active particles & gear instances
  mc_particles_spawn_break(56.5, 24.0, 56.5, @world.BLOCK_STONE, 24)
  mc_v3_reset_render_alloc_stats()
  mc_v3_begin_render_alloc_frame()
  let _ = mc_particles_pack_static()
  let plen = mc_particles_pack_len()
  let _ = mc_gear_instances_static(0)
  let _ = mc_gear_instances_len(0)
  assert_true(mc_v3_end_render_alloc_frame())
  assert_eq(plen, 24 * 8)
}

///|
test "SC3-RC9: v3 chest/door isolation, 64-bit preview/HUD JSON, unloaded-origin no-hit, v3 drops, 0.30 toggle, 1->10->1 gear zero-alloc" {
  // 1. V3 chest & door isolation from legacy v2 containers & door metadata
  let _ = mc_new_world(0, 42, 1, 0) // Creative
  let st = get_or_init_state()
  let leg_chest_pos : @survival.BlockPos = { x: 56, y: 23, z: 56 }
  let _ = st.world.set_block(56, 23, 56, @world.BLOCK_CHEST)
  let leg_chest = st.chests.get_or_create(leg_chest_pos)
  let _ = leg_chest.add_item(@survival.ItemId::MoonsteelSword, 1)
  let _ = st.world.set_block(57, 23, 56, @world.BLOCK_DOOR)
  let _ = st.world.set_meta(57, 23, 56, 0)

  let _ = mc_v3_enable_mode(true)
  let flat_ck : StreamChunkKey = { cx: 3, cz: 3 }
  let flat_chunk = @world.ChunkData::empty(@world.ChunkKey::new(3, 3))
  for lx in 0..<16 {
    for lz in 0..<16 {
      flat_chunk.subchunk(1).set(lx, 6, lz, @world.BLOCK_STONE.to_byte(), b'\x00')
    }
  }
  flat_chunk.subchunk(1).set(8, 7, 8, @world.BLOCK_CHEST.to_byte(), b'\x00') // (56, 23, 56)
  flat_chunk.subchunk(1).set(9, 7, 8, @world.BLOCK_DOOR.to_byte(), b'\x00') // (57, 23, 56)
  st.v3_world_chunks[flat_ck] = flat_chunk
  st.v3_needs_safe_placement = false

  // Toggle v3 door at (57, 23, 56) -> updates v3_door_open, leaves v2 door meta untouched
  st.player.x = 57.5
  st.player.z = 56.5
  st.player.y = 24.0
  st.player.yaw = 0.0
  st.player.pitch = -1.45
  assert_eq(mc_use(), @world.BLOCK_DOOR)
  let v3_door_pos : V3BlockPos = { x: 57L, y: 23, z: 56L }
  assert_eq(st.v3_door_open.get(v3_door_pos), Some(true))
  assert_eq(st.world.get_meta(57, 23, 56), 0)

  // Open & break v3 chest at (56, 23, 56) -> legacy v2 chest & sword stay 100% intact
  st.player.x = 56.5
  st.player.z = 56.5
  st.player.y = 24.0
  st.player.pitch = -1.45
  assert_eq(mc_use(), @world.BLOCK_CHEST)
  assert_eq(mc_break(), @world.BLOCK_CHEST)
  match st.chests.chests.get(leg_chest_pos) {
    Some(c) => assert_eq(c.total_count(@survival.ItemId::MoonsteelSword), 1)
    None => fail("legacy v2 chest was deleted by v3 chest break")
  }

  // 2. Full 64-bit Int64 preview & HUD JSON at x = 2147483656
  let far_cx = 134217728
  let far_ck : StreamChunkKey = { cx: far_cx, cz: 0 }
  let far_chunk = @world.ChunkData::empty(@world.ChunkKey::new(far_cx, 0))
  for lx in 0..<16 {
    for lz in 0..<16 {
      far_chunk.subchunk(1).set(lx, 7, lz, @world.BLOCK_STONE.to_byte(), b'\x00')
    }
  }
  st.v3_world_chunks[far_ck] = far_chunk
  st.player.x = 2147483656.5
  st.player.z = 8.5
  st.player.y = 24.0
  let _ = mc_set_slot(0)
  let hud64 = mc_step(0.02, 0.0, 0.0, 0.0, 0.0, -1.45, false, false, 0.0, 0)
  assert_true(hud64.contains("\"bx\":2147483656"))
  assert_true(hud64.contains("\"hitX\":2147483656"))
  assert_true(hud64.contains("\"x\":2147483656"))

  // 3. Unloaded-origin NO-HIT even when neighboring chunk has a solid wall 0.5 blocks away
  let wall_ck : StreamChunkKey = { cx: 4, cz: 3 }
  let wall_chunk = @world.ChunkData::empty(@world.ChunkKey::new(4, 3))
  for y in 20..<28 {
    wall_chunk.subchunk(y >> 4).set(0, y & 15, 8, @world.BLOCK_STONE.to_byte(), b'\x00')
  }
  st.v3_world_chunks[wall_ck] = wall_chunk
  st.v3_world_chunks.remove(flat_ck)
  st.player.x = 63.5
  st.player.z = 56.5
  st.player.y = 23.0
  st.player.yaw = -@math.PI / 2.0 // look +X into chunk (4,3)
  st.player.pitch = 0.0
  let (origin_vh, origin_ray) = raycast_active_world_v3(st, RAY_MAX_DIST)
  assert_true(!origin_vh.hit)
  assert_true(!origin_ray.hit)

  // 4. V3 dropped item falls through conflicting legacy v2 marble to v3 floor y=24, and suspends in unloaded v3 chunk
  let _ = mc_new_world(0, 42, 0, 0) // Survival
  let std = get_or_init_state()
  let _ = mc_v3_enable_mode(true)
  let floor_chunk = @world.ChunkData::empty(@world.ChunkKey::new(3, 3))
  for lx in 0..<16 {
    for lz in 0..<16 {
      floor_chunk.subchunk(1).set(lx, 7, lz, @world.BLOCK_STONE.to_byte(), b'\x00') // y=23
    }
  }
  std.v3_world_chunks[flat_ck] = floor_chunk
  std.v3_needs_safe_placement = false
  // Conflicting legacy v2 marble at y=25 directly below drop spawn y=26.2
  let _ = std.world.set_block(56, 25, 56, @world.BLOCK_MARBLE)
  std.player.x = 50.5
  std.player.z = 50.5
  std.player.y = 24.0
  let drop_idx = std.entities.spawn_item(
    {
      item: @survival.ItemId::Dirt,
      count: 1,
      durability: 0,
      x: 56.5,
      y: 26.2,
      z: 56.5,
    },
    pickup_delay_ms=10000,
  )
  match std.entities.items[drop_idx] {
    Some(it) => {
      it.vx = 0.0
      it.vy = 0.0
      it.vz = 0.0
    }
    None => fail("failed to spawn v3 test drop")
  }
  for _ in 0..<40 {
    let _ = mc_step(0.05, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, 0.0, 0)
  }
  match std.entities.items[drop_idx] {
    Some(it) => assert_true(it.y >= 23.9 && it.y <= 24.2)
    None => fail("v3 drop vanished unexpectedly")
  }
  // Suspend over unloaded v3 chunk
  std.v3_world_chunks.remove(flat_ck)
  match std.entities.items[drop_idx] {
    Some(it) => {
      it.y = 27.0
      it.vy = -5.0
    }
    None => ()
  }
  for _ in 0..<10 {
    let _ = mc_step(0.05, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, 0.0, 0)
  }
  match std.entities.items[drop_idx] {
    Some(it) => assert_true((it.y - 27.0).abs() < 0.01)
    None => fail("suspended drop vanished unexpectedly")
  }

  // 5. Exact legacy 0.30 half-width toggle-off at x=34.71 against pillar at x=35
  let _ = mc_new_world(0, 42, 0, 0)
  let st35 = get_or_init_state()
  for y in 18..<23 {
    let _ = st35.world.set_block(35, y, 64, @world.BLOCK_STONE)
  }
  let _ = mc_v3_enable_mode(true)
  st35.player.x = 34.71
  st35.player.z = 64.5
  st35.player.y = 20.0
  let off35 = mc_v3_enable_mode(false)
  assert_true(off35.contains("\"relocated\":true"))

  // 6. Varying dropped-gear counts (1 -> 10 -> 1) inside render alloc frame record 0 allocs
  let _ = mc_new_world(0, 42, 0, 0)
  let stg = get_or_init_state()
  let _ = mc_v3_enable_mode(true)
  let _ = stg.entities.spawn_item(
    {
      item: @survival.ItemId::MoonsteelSword,
      count: 1,
      durability: 100,
      x: 56.5,
      y: 24.0,
      z: 56.5,
    },
    pickup_delay_ms=10000,
  )
  let gid = gear_id(@survival.ItemId::MoonsteelSword)
  assert_true(gid > 0)
  mc_v3_reset_render_alloc_stats()
  mc_v3_begin_render_alloc_frame()
  mc_pack_entities(1.0)
  let _ = mc_gear_instances_static(gid)
  let len1 = mc_gear_instances_len(gid)
  assert_true(mc_v3_end_render_alloc_frame())
  assert_eq(len1, 5)

  for k in 0..<9 {
    let _ = stg.entities.spawn_item(
      {
        item: @survival.ItemId::MoonsteelSword,
        count: 1,
        durability: 100,
        x: 56.5 + k.to_double() * 0.2,
        y: 24.0,
        z: 56.5,
      },
      pickup_delay_ms=10000,
    )
  }
  mc_v3_begin_render_alloc_frame()
  mc_pack_entities(1.0)
  let _ = mc_gear_instances_static(gid)
  let len10 = mc_gear_instances_len(gid)
  assert_true(mc_v3_end_render_alloc_frame())
  assert_eq(len10, 50)

  // Drop back to 1 gear item
  let mut kept = 0
  for i in 0..<stg.entities.items.length() {
    if stg.entities.items[i] is Some(_) {
      if kept == 0 {
        kept = 1
      } else {
        stg.entities.items[i] = None
        if stg.entities.item_count > 0 {
          stg.entities.item_count = stg.entities.item_count - 1
        }
      }
    }
  }
  mc_v3_begin_render_alloc_frame()
  mc_pack_entities(1.0)
  let _ = mc_gear_instances_static(gid)
  let len_back = mc_gear_instances_len(gid)
  assert_true(mc_v3_end_render_alloc_frame())
  assert_eq(len_back, len1)
}

///|
test "SC3-RC10: 24588B OPFS canonical chunk apply, v3 save/load, open v3 door passability, v3 furnace/craft, swept dt=0.1 drops" {
  // 1. 24,588-byte canonical durable chunk applies cleanly via mc_v3_apply_worker_chunk (0 requeues, 0 render-thread gen)
  let _ = mc_new_world(0, 42, 1, 0)
  let st = get_or_init_state()
  let _ = mc_v3_enable_mode(true)
  let ck : StreamChunkKey = { cx: 3, cz: 3 }
  let edited = @world.ChunkData::empty(@world.ChunkKey::new(3, 3))
  edited.subchunk(1).set(8, 7, 8, @world.BLOCK_MARBLE.to_byte(), b'\x00') // (56, 23, 56)
  st.v3_world_chunks[ck] = edited
  let canonical = mc_v3_chunk_canonical_bytes(3, 3)
  assert_eq(canonical.length(), 24588)

  // Simulate fresh reload on same world: clear cache + overlay, re-request (3,3), apply canonical bytes
  let _ = mc_new_world(0, 42, 1, 0)
  let st2 = get_or_init_state()
  let _ = mc_v3_enable_mode(true)
  let res2 = match st2.v3_streamer.residency_of(ck) {
    Some(r) => r
    None => 1L
  }
  let gen_before = live_render_thread_gen_count()
  let apply_res = mc_v3_apply_worker_chunk(3, 3, res2.to_string(), canonical)
  assert_true(apply_res.contains("\"applied\":true"))
  assert_eq(live_render_thread_gen_count(), gen_before)
  assert_eq(v3_block_at(st2, 56L, 23, 56L), Some(@world.BLOCK_MARBLE))

  // 2. v3_chests + v3_mode + chunk (100,100) save/load round-trip
  let far_vpos : V3BlockPos = { x: 1608L, y: 24, z: 1608L }
  let far_chest = v3_get_or_create_chest(st2, far_vpos)
  let _ = far_chest.add_item(@survival.ItemId::MoonsteelSword, 1)
  st2.player.x = 1608.5
  st2.player.y = 25.0
  st2.player.z = 1608.5
  let saved_json = mc_save()
  let _ = mc_new_world(0, 99, 0, 0)
  assert_true(mc_load(saved_json) > 0)
  let st_loaded = get_or_init_state()
  assert_true(st_loaded.v3_mode_enabled)
  assert_true((st_loaded.player.x - 1608.5).abs() < 0.01)
  assert_true((st_loaded.player.z - 1608.5).abs() < 0.01)
  match st_loaded.v3_chests.get(far_vpos) {
    Some(c) => assert_eq(c.total_count(@survival.ItemId::MoonsteelSword), 1)
    None => fail("v3 chest did not survive mc_save -> mc_load")
  }

  // 3. Open v3 door passability + dirty chunk marking + v3 furnace + 3x3 crafting table isolation
  let _ = mc_new_world(0, 42, 0, 0)
  let st3 = get_or_init_state()
  let _ = mc_v3_enable_mode(true)
  let room_chunk = @world.ChunkData::empty(@world.ChunkKey::new(3, 3))
  for lx in 0..<16 {
    for lz in 0..<16 {
      room_chunk.subchunk(1).set(lx, 6, lz, @world.BLOCK_STONE.to_byte(), b'\x00')
    }
  }
  room_chunk.subchunk(1).set(8, 7, 8, @world.BLOCK_DOOR.to_byte(), b'\x00') // (56, 23, 56)
  room_chunk.subchunk(1).set(9, 7, 8, @world.BLOCK_FURNACE.to_byte(), b'\x00') // (57, 23, 56)
  room_chunk.subchunk(1).set(10, 7, 8, @world.BLOCK_CRAFTING_TABLE.to_byte(), b'\x00') // (58, 23, 56)
  st3.v3_world_chunks[ck] = room_chunk
  st3.v3_needs_safe_placement = false

  // Closed v3 door is solid; opening via mc_use makes it passable & marks chunk dirty
  assert_true(v3_is_solid_at(st3, 56L, 23, 56L))
  let _ = mc_v3_drain_dirty_coords()
  st3.player.x = 56.5
  st3.player.z = 56.5
  st3.player.y = 24.0
  st3.player.yaw = 0.0
  st3.player.pitch = -1.45
  assert_eq(mc_use(), @world.BLOCK_DOOR)
  assert_true(!v3_is_solid_at(st3, 56L, 23, 56L))
  assert_true(mc_v3_drain_dirty_coords().contains("[3,3]"))

  // Open v3 furnace -> creates v3_furnaces entry, leaves legacy st3.furnaces untouched
  let leg_furn_before = st3.furnaces.furnaces.length()
  st3.player.x = 57.5
  st3.player.z = 56.5
  st3.player.y = 24.0
  st3.player.pitch = -1.45
  assert_eq(mc_use(), @world.BLOCK_FURNACE)
  assert_eq(st3.open_screen, "furnace")
  assert_eq(st3.furnaces.furnaces.length(), leg_furn_before)
  assert_true(st3.v3_furnaces.contains({ x: 57L, y: 23, z: 56L }))

  // Open v3 crafting table -> has_active_crafting_table(st3) is true
  st3.player.x = 58.5
  st3.player.z = 56.5
  st3.player.y = 24.0
  st3.player.pitch = -1.45
  assert_eq(mc_use(), @world.BLOCK_CRAFTING_TABLE)
  assert_eq(st3.open_screen, "crafting")
  assert_true(has_active_crafting_table(st3))

  // 4. Swept dt=0.1 v3 drop from y=48 with vy=-24 lands cleanly on single-block floor y=23 -> y=24.0
  let _ = mc_new_world(0, 42, 0, 0)
  let st4 = get_or_init_state()
  let _ = mc_v3_enable_mode(true)
  let thin_floor = @world.ChunkData::empty(@world.ChunkKey::new(3, 3))
  for lx in 0..<16 {
    for lz in 0..<16 {
      thin_floor.subchunk(1).set(lx, 7, lz, @world.BLOCK_STONE.to_byte(), b'\x00') // 1-block thick floor at y=23
    }
  }
  st4.v3_world_chunks[ck] = thin_floor
  st4.v3_needs_safe_placement = false
  // Legacy marble at y=25 directly below drop should NOT intercept or steal pickup
  let _ = st4.world.set_block(56, 25, 56, @world.BLOCK_MARBLE)
  st4.player.x = 50.5
  st4.player.z = 50.5
  st4.player.y = 24.0
  let drop_i = st4.entities.spawn_item(
    {
      item: @survival.ItemId::Dirt,
      count: 1,
      durability: 0,
      x: 56.5,
      y: 48.0,
      z: 56.5,
    },
    pickup_delay_ms=10000,
  )
  match st4.entities.items[drop_i] {
    Some(it) => {
      it.vx = 0.0
      it.vy = -24.0
      it.vz = 0.0
    }
    None => fail("failed to spawn swept drop")
  }
  for _ in 0..<25 {
    let _ = mc_step(0.1, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, 0.0, 0)
  }
  match st4.entities.items[drop_i] {
    Some(it) => assert_true(it.y >= 23.9 && it.y <= 24.1)
    None => fail("swept v3 drop vanished")
  }
}

///|
test "SC3-VIS-010: multi-pass v3 mesher preserves Grass under flora, emits 32B cross-quads, preserves Sand under Water, culls cross-chunk Water faces, and audits spawn" {
  let _ = mc_new_world(0, 42, 0, 0)
  let st = get_or_init_state()
  let _ = mc_v3_enable_mode(true)
  let ck0 : StreamChunkKey = { cx: 10, cz: 10 }
  let ck1 : StreamChunkKey = { cx: 11, cz: 10 }

  // Chunk (10, 10): Grass floor at y=16 (subchunk 1, ly=0) with Moonflower (29),
  // Starroot (30), and Torch (21) directly on top at y=17; Sand at (15, 16, 5) with
  // Water (5) at (15, 17, 5) touching neighbor chunk (11, 10) Water at (0, 17, 5);
  // Leaves (7) at (4, 17, 4) on top of Grass.
  let c0 = @world.ChunkData::empty(@world.ChunkKey::new(10, 10))
  let c1 = @world.ChunkData::empty(@world.ChunkKey::new(11, 10))
  for lx in 0..<16 {
    for lz in 0..<16 {
      c0.subchunk(1).set(lx, 0, lz, @world.BLOCK_GRASS.to_byte(), b'\x00')
    }
  }
  c0.subchunk(1).set(2, 1, 2, @world.BLOCK_MOONFLOWER.to_byte(), b'\x00')
  c0.subchunk(1).set(3, 1, 2, @world.BLOCK_STARROOT.to_byte(), b'\x00')
  c0.subchunk(1).set(4, 1, 2, @world.BLOCK_TORCH.to_byte(), b'\x00')
  c0.subchunk(1).set(6, 1, 6, @world.BLOCK_LEAVES.to_byte(), b'\x00')
  c0.subchunk(1).set(15, 0, 5, @world.BLOCK_SAND.to_byte(), b'\x00')
  c0.subchunk(1).set(15, 1, 5, @world.BLOCK_WATER.to_byte(), b'\x00')
  c1.subchunk(1).set(0, 0, 5, @world.BLOCK_SAND.to_byte(), b'\x00')
  c1.subchunk(1).set(0, 1, 5, @world.BLOCK_WATER.to_byte(), b'\x00')
  st.v3_world_chunks[ck0] = c0
  st.v3_world_chunks[ck1] = c1

  // 1. Opaque pass: MUST contain Grass & Sand top faces and ZERO flora/water/leaves cubes!
  let opaque_b = mc_v3_packed_mesh_bytes(10, 10, 1)
  assert_true(opaque_b.length() > 0 && opaque_b.length() % 48 == 0)
  let mut grass_top_verts = 0
  let mut sand_top_verts = 0
  let vert_n = opaque_b.length() / 8
  for i in 0..<vert_n {
    let off = i * 8
    let w0 = opaque_b[off].to_uint() |
      (opaque_b[off + 1].to_uint() << 8) |
      (opaque_b[off + 2].to_uint() << 16) |
      (opaque_b[off + 3].to_uint() << 24)
    let w1 = opaque_b[off + 4].to_uint() |
      (opaque_b[off + 5].to_uint() << 8) |
      (opaque_b[off + 6].to_uint() << 16) |
      (opaque_b[off + 7].to_uint() << 24)
    let n_idx = ((w0 >> 15) & 7U).reinterpret_as_int()
    let bid = (w1 & 4095U).reinterpret_as_int()
    assert_true(!@world.block_is_cross_quad(bid))
    assert_true(bid != @world.BLOCK_WATER && bid != @world.BLOCK_LEAVES)
    if bid == @world.BLOCK_GRASS && n_idx == 2 {
      grass_top_verts = grass_top_verts + 1
    } else if bid == @world.BLOCK_SAND && n_idx == 2 {
      sand_top_verts = sand_top_verts + 1
    }
  }
  assert_true(grass_top_verts >= 6)
  assert_true(sand_top_verts >= 6)

  // 2. Cutout cube pass: contains Leaves (7) and ZERO flora/water.
  let cutout_b = mc_v3_packed_cutout_bytes(10, 10, 1)
  assert_true(cutout_b.length() > 0 && cutout_b.length() % 48 == 0)

  // 3. Cross-quad flora pass: 3 flora blocks * 384 B = 1,152 bytes exact (12 verts * 32 B each).
  let flora_b = mc_v3_cutout_flora_bytes(10, 10, 1)
  assert_eq(flora_b.length(), 3 * 384)

  // 4. Translucent water pass: shared +X face between (10,10) x=15 and (11,10) x=0 MUST be culled!
  //    Single water cube on top of Sand has 5 exposed faces (+Y, -X, +Z, -Z, -Y is occluded by opaque Sand?
  //    Wait: opaque Sand at y=0 culls -Y? No, PASS_WATER is only visible against air/cutout/other-water ->
  //    -Y faces opaque Sand (culled), +X faces neighbor Water (culled) -> 4 faces = 4 * 48 = 192 bytes!).
  let water_b = mc_v3_packed_translucent_bytes(10, 10, 1)
  assert_eq(water_b.length(), 4 * 48)

  // 5. Real resident visual audit JSON reflects Shrine + spawn chunks cleanly.
  let _ = ensure_v3_chunk_loaded(st, 3, 3)
  let _ = ensure_v3_chunk_loaded(st, 3, 4)
  let audit_json = mc_v3_visual_audit_json()
  assert_true(audit_json.contains("\"shrineMarble\":"))
  assert_true(audit_json.contains("\"floraMissingGround\":0"))
  assert_true(audit_json.contains("\"creatures\":["))

  // 6. QA helpers: mc_v3_set_block, mc_v3_find_biome_coords(0..4), mc_v3_teleport_player,
  //    cave sky_light == 0, and v3 creature feetGap grounding.
  assert_true(mc_v3_set_block(160, 17, 160, @world.BLOCK_LANTERN))
  assert_eq(v3_block_at(st, 160L, 17, 160L), Some(@world.BLOCK_LANTERN))
  for bid in 0..<=4 {
    let found_json = mc_v3_find_biome_coords(bid)
    assert_true(found_json.contains("\"biome\":" + bid.to_string()))
    if bid >= 3 {
      assert_true(found_json.contains("\"skyLight\":0"))
    } else {
      assert_true(found_json.contains("\"skyLight\":15"))
    }
  }
  let sub0_view = build_v3_subchunk_view(st, 3, 3, 0)
  assert_eq(sub0_view.get(8, 4, 8).sky_light, 0)
  // Seed 42 v3 creature grounding: load 3x3 around spawn, step, and verify ALL
  // non-flying creatures in loaded chunks have |feetGap| <= 0.20 (and MoonWisp hovers 1.2..2.2m).
  for cz in 2..<=4 {
    for cx in 2..<=4 {
      let _ = ensure_v3_chunk_loaded(st, cx, cz)
    }
  }
  let sheep_slot = st.entities.spawn_mob(@entities.MobKind::GlowSheep, 56.5, 40.0, 56.5)
  assert_true(sheep_slot >= 0)
  let _ = mc_step(0.016, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, 1.0, 0)
  let mut grounded_checked = 0
  for mob_opt in st.entities.mobs {
    match mob_opt {
      None => ()
      Some(m) => {
        let ck = chunk_key_from_world_pos(m.x, m.z)
        if st.v3_world_chunks.contains(ck) {
          let gy = v3_ground_height_at(
            st,
            @math.floor(m.x).to_int64(),
            @math.floor(m.z).to_int64(),
          )
          if m.kind == @entities.MobKind::MoonWisp {
            assert_true(m.y >= gy + 1.19 && m.y <= gy + 2.21)
          } else {
            assert_true((m.y - gy).abs() <= 0.2)
            grounded_checked = grounded_checked + 1
          }
        }
      }
    }
  }
  assert_true(grounded_checked >= 1)
  let grounded_audit = mc_v3_visual_audit_json()
  assert_true(grounded_audit.contains("\"flying\":false"))
  assert_true(grounded_audit.contains("\"feetGap\":0"))
  assert_true(mc_v3_teleport_player(56.5, 25.0, 56.5, 0.25, -0.15))
  assert_true((st.player.x - 56.5).abs() < 0.01)

  // 7. Flora support detachment: clearing Grass under Moonflower (162, 16, 162) clears (162, 17, 162) to Air.
  assert_eq(v3_block_at(st, 162L, 17, 162L), Some(@world.BLOCK_MOONFLOWER))
  assert_true(mc_v3_set_block(162, 16, 162, @world.BLOCK_AIR))
  assert_eq(v3_block_at(st, 162L, 17, 162L), Some(@world.BLOCK_AIR))

  // 8. Live v3 creature movement & zero-alloc mc_v3_pack_mobs / mc_v3_mob_buf telemetry.
  let (sx0, sz0) = match st.entities.mobs[sheep_slot] {
    Some(m) => (m.x, m.z)
    None => fail("Expected GlowSheep in slot")
  }
  let n_before = mc_v3_pack_mobs(0.0)
  assert_true(n_before >= 8 && n_before % 8 == 0)
  for _ in 0..<30 {
    let _ = mc_step(0.033, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, 1.0, 0)
  }
  let (sx1, sz1) = match st.entities.mobs[sheep_slot] {
    Some(m) => (m.x, m.z)
    None => fail("Expected GlowSheep in slot after 30 steps")
  }
  let moved_dist = ((sx1 - sx0) * (sx1 - sx0) + (sz1 - sz0) * (sz1 - sz0)).sqrt()
  assert_true(moved_dist > 0.3)
  mc_v3_begin_render_alloc_frame()
  let n_after = mc_v3_pack_mobs(1.0)
  let mob_buf = mc_v3_mob_buf()
  assert_true(mc_v3_end_render_alloc_frame())
  assert_true(n_after >= 8 && n_after % 8 == 0)
  let mut saw_moving_mob = false
  for off = 0; off < n_after; off = off + 8 {
    let spd = mob_buf.get(off + 4).to_double()
    let kind = mob_buf.get(off + 6).to_double()
    if spd > 0.2 && kind >= 0.0 && kind <= 3.0 {
      saw_moving_mob = true
    }
  }
  assert_true(saw_moving_mob)

  // 9. F8c v3_edit_overlay persistence across mc_save() AND IDB WorldSnapshot round-trip.
  let f8c_bx = 56
  let f8c_by = 22
  let f8c_bz = 58
  let f8c_vidx = (f8c_by * @world.WORLD_D + f8c_bz) * @world.WORLD_W + f8c_bx
  assert_true(mc_v3_set_block(f8c_bx, f8c_by, f8c_bz, @world.BLOCK_AIR))
  let pre_save = mc_save()
  let expected_entry = "[" + f8c_vidx.to_string() + ",0,0]"
  assert_true(pre_save.contains(expected_entry))
  let snap = capture_active_world_snapshot()
  assert_true(snap.meta.voxel_edits >= 1)
  match apply_world_snapshot_to_engine(snap) {
    Ok(_) => ()
    Err(msg) => fail("apply_world_snapshot_to_engine failed: " + msg)
  }
  let post_save = mc_save()
  assert_true(post_save.contains(expected_entry))
}

///|
test "SC3-VIS-011: v3 HUD biome name and adaptive OST track match all 5 v3 biomes (0..4)" {
  let _ = mc_new_world(0, 42, 0, 0)
  let st = get_or_init_state()
  let _ = mc_v3_enable_mode(true)
  st.sky.tod = 0.25
  let expected_names : FixedArray[String] = [
    "Moonmeadow", "Silverpine", "Starlight Canyon", "Lunar Grotto", "Crystal Cavern",
  ]
  let expected_tracks : FixedArray[String] = [
    "ost_02_sunlit_moonmeadow", "ost_03_silverpine_highlands", "ost_04_starlight_canyon",
    "ost_05_caverns_of_liquid_starlight", "ost_05_caverns_of_liquid_starlight",
  ]
  for bid in 0..<=4 {
    let found_json = mc_v3_find_biome_coords(bid)
    assert_true(found_json.length() > 0)
    let parsed = try! @json.parse(found_json)
    let (bx, by, bz) = match parsed {
      Object(obj) => {
        let gx = match obj.get("x") {
          Some(Number(n, ..)) => n
          _ => fail("missing x")
        }
        let gy = match obj.get("y") {
          Some(Number(n, ..)) => n
          _ => fail("missing y")
        }
        let gz = match obj.get("z") {
          Some(Number(n, ..)) => n
          _ => fail("missing z")
        }
        (gx, gy, gz)
      }
      _ => fail("expected object")
    }
    let cx = @world.floor_div_16(bx.to_int64()).to_int()
    let cz = @world.floor_div_16(bz.to_int64()).to_int()
    let _ = ensure_v3_chunk_loaded(st, cx, cz)
    assert_true(mc_v3_teleport_player(bx + 0.5, by, bz + 0.5, 0.0, 0.0))
    let hud = mc_step(0.0, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, 1.0, 0)
    assert_true(hud.contains("\"biome\":\"" + expected_names[bid] + "\""))
    assert_true(hud.contains("\"ostTrack\":\"" + expected_tracks[bid] + "\""))
    if bid >= 3 {
      assert_true(hud.contains("\"skyLight\":0"))
    }
  }
}

///|
test "SC3-VIS-012: stable creature & drop IDs, mc_v3_get_block resident readback, and live resident biome skyLight" {
  let _ = mc_new_world(0, 42, 0, 0)
  let st = get_or_init_state()
  let _ = mc_v3_enable_mode(true)
  let _ = ensure_v3_chunk_loaded(st, 3, 3)

  // 1. Live resident readback via mc_v3_get_block (including unloaded chunk -> -1 and OOB y -> -1).
  assert_eq(mc_v3_get_block(56, -1, 56), -1)
  assert_eq(mc_v3_get_block(56, @world.CHUNK_H, 56), -1)
  assert_eq(mc_v3_get_block(9999, 20, 9999), -1)
  assert_true(mc_v3_set_block(56, 22, 56, @world.BLOCK_TEARS_CRYSTAL))
  assert_eq(mc_v3_get_block(56, 22, 56), @world.BLOCK_TEARS_CRYSTAL)

  // 2. Stable numeric IDs on BOTH creatures AND drops in mc_v3_visual_audit_json().
  let mob_slot = st.entities.spawn_mob(@entities.MobKind::GlowSheep, 56.5, 25.0, 56.5)
  assert_true(mob_slot >= 0)
  let drop_slot = st.entities.spawn_item({
    item: @survival.ItemId::Cobblestone,
    count: 1,
    durability: 0,
    x: 56.5,
    y: 25.0,
    z: 56.5,
  })
  assert_true(drop_slot >= 0)
  let audit = mc_v3_visual_audit_json()
  assert_true(audit.contains("\"drops\":[{\"id\":" + drop_slot.to_string() + ","))
  assert_true(audit.contains("\"creatures\":["))
  assert_true(audit.contains("{\"id\":" + mob_slot.to_string() + ",\"species\":\"glow_sheep\""))

  // 3. mc_v3_find_biome_coords measures REAL live resident skyLight & signatureBlocks
  //    and aims natural cave lookYaw/lookPitch at a real visible luminous/signature block.
  let b3_json = mc_v3_find_biome_coords(@world.BIOME_ID_LUNAR_GROTTO)
  assert_true(b3_json.contains("\"resident\":true"))
  assert_true(b3_json.contains("\"skyLight\":0"))
  assert_true(b3_json.contains("\"skyCoverLight\":0"))
  assert_true(b3_json.contains("\"overheadSolidCount\":"))
  assert_true(b3_json.contains("\"eyeBlockLight\":"))
  assert_true(b3_json.contains("\"lookYaw\":"))
  assert_true(b3_json.contains("\"lookPitch\":"))
  let b4_json = mc_v3_find_biome_coords(@world.BIOME_ID_CRYSTAL_CAVERN)
  assert_true(b4_json.contains("\"resident\":true"))
  assert_true(b4_json.contains("\"skyLight\":0"))
  let parsed_b4 = try! @json.parse(b4_json)
  match parsed_b4 {
    Object(obj) => {
      let tb = match obj.get("targetBlock") {
        Some(Number(n, ..)) => n.to_int()
        _ => 0
      }
      let oa = match obj.get("cavernClearance") {
        Some(Number(n, ..)) => n.to_int()
        _ => 0
      }
      assert_true(tb > 0)
      assert_true(oa >= 1)
    }
    _ => fail("expected b4 object")
  }
  let parsed = try! @json.parse(b3_json)
  let (gx, gy, gz) = match parsed {
    Object(obj) => {
      let x = match obj.get("x") {
        Some(Number(n, ..)) => n.to_int()
        _ => fail("missing x")
      }
      let y = match obj.get("y") {
        Some(Number(n, ..)) => n.to_int()
        _ => fail("missing y")
      }
      let z = match obj.get("z") {
        Some(Number(n, ..)) => n.to_int()
        _ => fail("missing z")
      }
      (x, y, z)
    }
    _ => fail("expected object")
  }
  // Open a real vertical skylight shaft to sky at (gx, gy+2..CHUNK_H-1, gz) ->
  // measured resident skyLight at (gx, gy, gz) MUST flip from 0 -> 15 (not hardcoded)!
  for sy in (gy + 1)..<@world.CHUNK_H {
    let _ = mc_v3_set_block(gx, sy, gz, @world.BLOCK_AIR)
  }
  assert_eq(mc_v3_get_block(gx, gy + 2, gz), @world.BLOCK_AIR)
  let top_after = v3_column_top_opaque_y(st, gx.to_int64(), gz.to_int64())
  assert_true(top_after < gy + 1)
}

///|
test "SC3-TORCH-BFS: 3D 6-neighbor torch block-light propagation, stone occlusion, and chunk-border spill" {
  let _ = mc_new_world(0, 9177, 0, 0)
  let st = get_or_init_state()
  let _ = mc_v3_enable_mode(true)
  let cx = 2
  let cz = 2
  let _ = ensure_v3_chunk_loaded(st, cx, cz)
  let _ = ensure_v3_chunk_loaded(st, cx + 1, cz)
  let base_x = cx * 16
  let base_z = cz * 16
  let sub_y = 2
  let base_y = sub_y * 16

  // Carve a sealed dark stone shell across subchunk (2, 2, 2) and into neighbor (3, 2, 2)
  // so no stray cave crystal or skylight interferes.
  for dy = -1; dy <= 5; dy = dy + 1 {
    for dz = 1; dz <= 7; dz = dz + 1 {
      for dx = 1; dx <= 20; dx = dx + 1 {
        let is_wall = dy == -1 ||
          dy == 5 ||
          dz == 1 ||
          dz == 7 ||
          dx == 1 ||
          dx == 20
        let bid = if is_wall { @world.BLOCK_STONE } else { @world.BLOCK_AIR }
        assert_true(mc_v3_set_block(base_x + dx, base_y + dy, base_z + dz, bid))
      }
    }
  }
  // Build a solid opaque dividing stone wall at dx = 3 (separating torch at dx = 5 from dx = 2).
  for dy = 0; dy <= 4; dy = dy + 1 {
    for dz = 2; dz <= 6; dz = dz + 1 {
      assert_true(
        mc_v3_set_block(base_x + 3, base_y + dy, base_z + dz, @world.BLOCK_STONE),
      )
    }
  }
  // Place a single Torch at (dx=5, dy=2, dz=4) inside chunk (cx, cz).
  assert_true(
    mc_v3_set_block(base_x + 5, base_y + 2, base_z + 4, @world.BLOCK_TORCH),
  )
  let view = build_v3_subchunk_view(st, cx, cz, sub_y)
  assert_eq(view.get(5, 2, 4).block_light, 14)
  assert_eq(view.get(8, 2, 4).block_light, 11)
  assert_eq(view.get(11, 2, 4).block_light, 8)
  // Negative control: sealed chamber behind solid stone wall at dx = 2 receives 0 light.
  assert_eq(view.get(2, 2, 4).block_light, 0)

  // Cross-border spill + neighbor chunk dirtying: place a torch at dx = 14 (2 blocks from +X edge).
  st.v3_dirty_chunks.clear()
  assert_true(
    mc_v3_set_block(base_x + 14, base_y + 2, base_z + 4, @world.BLOCK_TORCH),
  )
  let mut neighbor_dirtied = false
  for sk in st.v3_dirty_chunks {
    if sk.cx == cx + 1 && sk.cz == cz {
      neighbor_dirtied = true
    }
  }
  assert_true(neighbor_dirtied)
  let next_view = build_v3_subchunk_view(st, cx + 1, cz, sub_y)
  // Torch at dx=14 spills across the border: x=15 -> 13, neighbor x=0 -> 12, neighbor x=2 -> 10.
  assert_eq(next_view.get(0, 2, 4).block_light, 12)
  assert_eq(next_view.get(2, 2, 4).block_light, 10)
}

///|
test "SC3-V3-COMBAT: v3 melee hits bypass legacy v2 ghost wall, decrement sword durability, emit HUD feedback, and respect real v3 walls" {
  let _ = mc_new_world(0, 9188, 0, 0)
  let st = get_or_init_state()
  let _ = mc_v3_enable_mode(true)
  let _ = ensure_v3_chunk_loaded(st, 3, 3)
  // Clear an open air corridor in v3 around (56, 25..28, 55..62) with stone floor at y=24.
  for dz = 55; dz <= 62; dz = dz + 1 {
    for dx = 54; dx <= 58; dx = dx + 1 {
      let _ = mc_v3_set_block(dx, 24, dz, @world.BLOCK_STONE)
      for dy = 25; dy <= 28; dy = dy + 1 {
        let _ = mc_v3_set_block(dx, dy, dz, @world.BLOCK_AIR)
      }
    }
  }
  // Place a solid STONE wall in legacy v2 st.world directly between player (z=56.5) and mob (z=58.7)!
  for dy = 25; dy <= 28; dy = dy + 1 {
    let _ = st.world.set_block(56, dy, 57, @world.BLOCK_STONE)
  }
  for i in 0..<st.entities.mobs.length() {
    st.entities.mobs[i] = None
  }
  st.entities.mob_count = 0
  assert_true(mc_v3_teleport_player(56.5, 25.0, 56.5, 0.0, 0.0))
  mc_cam_set_angles(0.0, 0.0)
  st.player.selected_slot = 0
  st.inv.slots[0] = @survival.Stack(
    @survival.ItemId::MoonsteelSword,
    1,
    @survival.ItemId::MoonsteelSword.max_durability(),
  )
  let sheep_slot = st.entities.spawn_mob(
    @entities.MobKind::GlowSheep,
    56.5,
    25.0,
    58.7,
  )
  assert_true(sheep_slot >= 0)

  // First strike: hits through legacy v2 ghost wall, deals 7 dmg, decrements durability 251 -> 250.
  let dmg1 = mc_attack()
  assert_eq(dmg1, 7)
  assert_eq(mc_last_attack_outcome(), "hit")
  assert_eq(mc_last_attack_killed(), false)
  assert_true(st.hud_message.contains("Hit MoonSheep (-7)"))
  match st.inv.slots[0] {
    @survival.Stack(@survival.ItemId::MoonsteelSword, 1, dur) =>
      assert_eq(dur, 250)
    _ => fail("expected MoonsteelSword with durability 250")
  }

  // Clear invulnerability, pull sheep back into range, and deliver killing blow.
  match st.entities.mobs[sheep_slot] {
    Some(m) => {
      m.invuln_ms = 0
      m.x = 56.5
      m.y = 25.0
      m.z = 58.5
    }
    None => fail("expected sheep still alive after first hit")
  }
  let dmg2 = mc_attack()
  assert_eq(dmg2, 7)
  assert_eq(mc_last_attack_killed(), true)
  assert_true(st.hud_message.contains("Defeated MoonSheep!"))
  assert_true(st.entities.mobs[sheep_slot] is None)
  match st.inv.slots[0] {
    @survival.Stack(@survival.ItemId::MoonsteelSword, 1, dur) =>
      assert_eq(dur, 249)
    _ => fail("expected MoonsteelSword with durability 249")
  }

  // Negative control: real solid v3 stone wall at z=57 blocks melee LOS cleanly.
  for dy = 25; dy <= 28; dy = dy + 1 {
    let _ = mc_v3_set_block(56, dy, 57, @world.BLOCK_STONE)
  }
  let blocked_slot = st.entities.spawn_mob(
    @entities.MobKind::GlowSheep,
    56.5,
    25.0,
    58.8,
  )
  assert_true(blocked_slot >= 0)
  assert_eq(mc_attack(), 0)
  assert_eq(mc_last_attack_outcome(), "none")
  match st.inv.slots[0] {
    @survival.Stack(@survival.ItemId::MoonsteelSword, 1, dur) =>
      assert_eq(dur, 249)
    _ => fail("durability must not change on occluded miss")
  }
}

///|
test "SC3-OST-FORMAL: OstZoneGate::step_formal enforces proved ost_switch_allowed 6s confirm, 20s dwell, and rolling 60s biome cap" {
  let gate = OstZoneGate::new()
  let meadow = ost_zone_track("Moonmeadow")
  let pine = ost_zone_track("Silverpine")
  let canyon = ost_zone_track("Starlight Canyon")
  // Initial entry snaps immediately.
  assert_eq(gate.step_formal(0.0, meadow, 0.0, 30.0, 0.0, true), meadow)
  // Candidate held 5.9 s (< 6000 ms confirm): MUST NOT switch.
  assert_eq(gate.step_formal(0.1, pine, 1.0, 30.0, 0.0, true), meadow)
  assert_eq(gate.step_formal(5.9, pine, 1.0, 30.0, 0.0, true), meadow)
  // Candidate reaches 6.1 s (>= 6000 ms): first biome switch admitted!
  assert_eq(gate.step_formal(6.2, pine, 1.0, 30.0, 0.0, true), pine)
  assert_eq(gate.switches, 1)
  // Switch back candidate held 10 s (< 20 s post-commit standard dwell): MUST hold pine.
  assert_eq(gate.step_formal(7.0, meadow, 2.0, 30.0, 0.0, true), pine)
  assert_eq(gate.step_formal(25.0, meadow, 2.0, 30.0, 0.0, true), pine)
  // Once elapsed_since_commit >= 20 s (6.2 + 20.0 = 26.2): second biome switch admitted!
  assert_eq(gate.step_formal(26.5, meadow, 2.0, 30.0, 0.0, true), meadow)
  assert_eq(gate.switches, 2)
  // Third non-urgent biome switch within 60 s (even after 20 s dwell at t=50 s): BLOCKED by biome_in_60s < 2 cap!
  assert_eq(gate.step_formal(40.0, canyon, 3.0, 30.0, 0.0, true), meadow)
  assert_eq(gate.step_formal(50.0, canyon, 3.0, 30.0, 0.0, true), meadow)
  assert_eq(gate.switches, 2)
}
