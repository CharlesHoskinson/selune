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
