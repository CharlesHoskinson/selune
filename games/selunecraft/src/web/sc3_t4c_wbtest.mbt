///|
/// Whitebox tests for Track T4C (`SC3-B-006`, `SC3-B-008`, `SC3-B-009`, `SC3-B-012`).

///|
test "SC3-B-006 instanced entity batching groups sheep particles and shard mesh with exact ids" {
  let batcher = InstanceBatcher::new()
  assert_eq(batcher.mob_capacity(), 256)
  assert_eq(batcher.item_capacity(), 384)
  assert_eq(batcher.gear_capacity(), 256)
  assert_eq(batcher.particle_capacity(), 2048)

  // Verify batch_key bijectivity across mesh, material, and pass dimensions.
  let sheep_mesh : Int32 = 101
  let sheep_mat : Int32 = 12
  let particle_mesh : Int32 = 202
  let particle_mat : Int32 = 34
  let shard_mesh : Int32 = 303
  let shard_mat : Int32 = 56
  let k_sheep = batch_key(sheep_mesh, sheep_mat, INST_PASS_OPAQUE)
  let k_particle = batch_key(particle_mesh, particle_mat, INST_PASS_ADDITIVE)
  let k_shard = batch_key(shard_mesh, shard_mat, INST_PASS_CUTOUT)
  assert_true(k_sheep != k_particle)
  assert_true(k_sheep != k_shard)
  assert_true(k_particle != k_shard)
  assert_eq(batch_key_mesh(k_sheep), sheep_mesh)
  assert_eq(batch_key_material(k_sheep), sheep_mat)
  assert_eq(batch_key_pass(k_sheep), INST_PASS_OPAQUE)
  assert_eq(batch_key_pass(k_particle), INST_PASS_ADDITIVE)
  assert_eq(batch_key_pass(k_shard), INST_PASS_CUTOUT)

  // Acceptance fixture: 200 synthetic sheep (plus 12 culled sheep),
  // 2,000 particle instances (plus 25 culled), and 1 shard mesh.
  batcher.begin_frame()
  let expected_sheep : Array[Int32] = []
  let expected_particles : Array[Int32] = []
  let expected_shards : Array[Int32] = []

  // Interleave submissions across batches to ensure grouping is order-independent.
  for i in 0..<200 {
    let id : Int32 = 1000 + i
    let x = Float::from_double(i.to_double() * 0.5)
    assert_true(
      batcher.submit_mob(
        id,
        sheep_mesh,
        sheep_mat,
        INST_PASS_OPAQUE,
        true,
        x,
        64.0F,
        0.0F,
        1.0F,
        1.0F,
        1.0F,
        0.25F,
        0.10F,
        -0.05F,
        1.0F,
        1.0F,
      ),
    )
    expected_sheep.push(id)
    for j in 0..<10 {
      let pid : Int32 = 10000 + i * 10 + j
      assert_true(
        batcher.submit_particle(
          pid,
          particle_mesh,
          particle_mat,
          INST_PASS_ADDITIVE,
          true,
          x,
          65.0F,
          0.0F,
          0.2F,
          0.9F,
          0.85F,
          0.4F,
          0.8F,
        ),
      )
      expected_particles.push(pid)
    }
  }
  // Culled instances must never enter any batch.
  for c in 0..<12 {
    assert_false(
      batcher.submit_mob(
        5000 + c,
        sheep_mesh,
        sheep_mat,
        INST_PASS_OPAQUE,
        false,
        0.0F,
        0.0F,
        0.0F,
        1.0F,
        1.0F,
        1.0F,
        0.0F,
        0.0F,
        0.0F,
        1.0F,
        1.0F,
      ),
    )
  }
  for c in 0..<25 {
    assert_false(
      batcher.submit_particle(
        90000 + c,
        particle_mesh,
        particle_mat,
        INST_PASS_ADDITIVE,
        false,
        0.0F,
        0.0F,
        0.0F,
        0.1F,
        1.0F,
        1.0F,
        1.0F,
        1.0F,
      ),
    )
  }
  // Single shard mesh instance.
  let shard_id : Int32 = 777
  assert_true(
    batcher.submit_gear(
      shard_id,
      shard_mesh,
      shard_mat,
      INST_PASS_CUTOUT,
      true,
      12.0F,
      66.0F,
      -4.0F,
      1.0F,
      0.5F,
    ),
  )
  expected_shards.push(shard_id)

  let draws = batcher.finalize_batches()
  // Exactly 3 populated keys -> 3 instanced draws (1 sheep, 1 particles, 1 shard).
  assert_eq(draws, 3)
  assert_eq(batcher.draw_call_count(), 3)
  assert_eq(batcher.mob_count(), 200)
  assert_eq(batcher.particle_count(), 2000)
  assert_eq(batcher.gear_count(), 1)
  assert_eq(batcher.submitted_total(), 2201)

  // Verify exact instance IDs per batch: zero loss, zero duplicate.
  assert_true(verify_batch_instance_ids(batcher, k_sheep, expected_sheep))
  assert_true(verify_batch_instance_ids(batcher, k_particle, expected_particles))
  assert_true(verify_batch_instance_ids(batcher, k_shard, expected_shards))

  // Real behavioral negative control: fragmenting each sheep into its own batch key
  // (unbatched per-entity state) emits 100 draw calls instead of 1 and overflows
  // INST_MAX_BATCHES (128) before reaching 200 sheep.
  let unbatched = InstanceBatcher::new()
  unbatched.begin_frame()
  let mut accepted_unbatched = 0
  for i in 0..<200 {
    if unbatched.submit_mob(
      1000 + i,
      sheep_mesh + i,
      sheep_mat,
      INST_PASS_OPAQUE,
      true,
      Float::from_double(i.to_double() * 0.5),
      64.0F,
      0.0F,
      1.0F,
      1.0F,
      1.0F,
      0.0F,
      0.0F,
      0.0F,
      1.0F,
      1.0F,
    ) {
      accepted_unbatched += 1
    }
  }
  let unbatched_draws = unbatched.finalize_batches()
  assert_eq(accepted_unbatched, INST_MAX_BATCHES)
  assert_eq(unbatched_draws, INST_MAX_BATCHES)
  assert_true(unbatched_draws > 1)
  assert_true(accepted_unbatched < 200)
}

///|
test "SC3-B-008 bloom fallback draws night scene without float RT and keeps Moonglows brightest" {
  // Capability probe matches hardware float-RT flag.
  assert_false(bloom_supported(false))
  assert_true(bloom_supported(true))

  // Acceptance: device without float render targets.
  let state = BloomState::new(false)
  assert_false(state.float_rt_supported())
  assert_eq(state.alloc_status(), SkippedUnsupported)
  let fbo_allocated = state.init_framebuffer(true)
  assert_false(fbo_allocated)
  assert_eq(state.alloc_status(), SkippedUnsupported)
  assert_eq(state.mode(), NoBloomFallback)
  assert_false(state.is_bloom_pass_active())
  assert_true(state.is_additive_glow_active())
  assert_true(state.is_companion_orb_glow_active())
  assert_true(state.is_shrine_emissive_glow_active())
  assert_true(state.is_running())

  // Render a night scene with dark terrain and twin Moonglows (Citrine Solar
  // Orb + Bluish-White Lunar Orb) plus shrine emissive.
  let drew_solar = state.draw_frame(0.08, 0.09, 0.14, 1.0, 0.85, 0.25, 0.35)
  assert_true(drew_solar)
  assert_true(state.emissives_brightest())
  let drew_lunar = state.draw_frame(0.08, 0.09, 0.14, 0.75, 0.90, 1.0, 0.35)
  assert_true(drew_lunar)
  assert_true(state.emissives_brightest())
  assert_eq(state.frames_drawn(), 2)
  assert_true(state.last_emissive_luma() > state.last_terrain_luma())

  // Real behavioral negative control: disabling additive glow quads in NoBloomFallback
  // causes dim shrine emissives (0.06, 0.08, 0.10) to fall below dark terrain luminance,
  // whereas compliant NoBloomFallback keeps emissives brightest via additive glow quads.
  let no_glow = BloomState::new(false)
  let _ = no_glow.init_framebuffer(true)
  no_glow.additive_glow_quads_active = false
  assert_true(no_glow.draw_frame(0.10, 0.11, 0.15, 0.06, 0.08, 0.10, 0.35))
  assert_false(no_glow.emissives_brightest())
  assert_true(state.draw_frame(0.10, 0.11, 0.15, 0.06, 0.08, 0.10, 0.35))
  assert_true(state.emissives_brightest())
}

///|
test "SC3-B-012 bloom allocation failure switches cleanly to no-bloom mode keeping emissives bright" {
  // Device advertises float RT support, but FBO allocation is forced to fail.
  let state = BloomState::new(true)
  assert_true(state.float_rt_supported())
  assert_eq(state.alloc_status(), NotAttempted)

  let ok = state.init_framebuffer(false)
  assert_false(ok)
  assert_eq(state.alloc_status(), Failed)
  assert_eq(state.mode(), NoBloomFallback)
  assert_false(state.is_bloom_pass_active())
  assert_true(state.is_additive_glow_active())
  assert_true(state.is_companion_orb_glow_active())
  assert_true(state.is_shrine_emissive_glow_active())
  assert_true(state.is_running())

  // Direct on_alloc_failure transition from an active bloom state must also
  // degrade cleanly without halting rendering.
  let live = BloomState::new(true)
  assert_true(live.init_framebuffer(true))
  assert_eq(live.mode(), FullFloatBloom)
  assert_true(live.is_bloom_pass_active())
  live.on_alloc_failure()
  assert_eq(live.alloc_status(), Failed)
  assert_eq(live.mode(), NoBloomFallback)
  assert_false(live.is_bloom_pass_active())
  assert_true(live.is_additive_glow_active())
  assert_true(live.is_companion_orb_glow_active())
  assert_true(live.is_shrine_emissive_glow_active())
  assert_true(live.is_running())

  // Frames continue drawing in no-bloom mode with companion orbs and shrine
  // emissives brighter than terrain.
  for _ in 0..<10 {
    assert_true(state.draw_frame(0.10, 0.11, 0.15, 0.95, 0.80, 0.30, 0.40))
    assert_true(state.emissives_brightest())
  }
  assert_eq(state.frames_drawn(), 10)
  let (er, eg, eb) = state.resolve_emissive_rgb(0.75, 0.90, 1.0, 0.30)
  assert_true(
    emissive_luminance(er, eg, eb) > emissive_luminance(0.10, 0.11, 0.15),
  )

  // Real behavioral negative control: a renderer that halts (`renderer_running = false`)
  // upon failed bloom allocation refuses every subsequent draw_frame and draws 0 frames,
  // unlike compliant `on_alloc_failure()` which keeps rendering in NoBloomFallback.
  let halted = BloomState::new(true)
  assert_false(halted.init_framebuffer(false))
  halted.renderer_running = false
  for _ in 0..<10 {
    assert_false(halted.draw_frame(0.10, 0.11, 0.15, 0.95, 0.80, 0.30, 0.40))
  }
  assert_eq(halted.frames_drawn(), 0)
  assert_false(halted.emissives_brightest())
}

///|
test "SC3-B-009 warmed 600-frame render submission allocates zero objects" {
  // Warmup phase (outside measured render submission scope).
  let buf = FrameSubmissionBuffer::new()
  let batcher = InstanceBatcher::new()
  let bloom = BloomState::new(false)
  let _ = bloom.init_framebuffer(false)
  mc_render_alloc_reset()
  assert_eq(mc_render_alloc_count(), 0)

  // Acceptance: 600 consecutive warmed frames with terrain draws, mobs, items,
  // gear, twin Moonglow orbs, additive glow quads, and instanced batching.
  for frame in 0..<600 {
    let t = Float::from_double(frame.to_double() * 0.016)
    buf.begin_frame()
    buf.write_frame_uniforms(16.0F, 72.0F, 16.0F, t, 0.0F, t, 0.0F)
    for c in 0..<16 {
      let cf = Float::from_double(c.to_double())
      assert_true(
        buf.push_terrain_draw(cf, 4.0F, 0.0F, 0.0F, 0.0F, 512.0F, 0.0F, 0.0F),
      )
    }
    for m in 0..<8 {
      let mf = Float::from_double(m.to_double())
      assert_true(
        buf.push_mob_instance(
          mf, 64.0F, mf, 1.0F, 1.0F, 1.0F, t, 0.0F, 0.0F, 1.0F, 1.0F,
        ),
      )
    }
    assert_true(buf.push_item_instance(2.0F, 65.0F, 3.0F, 0.5F, t, 1.0F))
    assert_true(buf.push_gear_instance(4.0F, 65.0F, 5.0F, 1.0F, t))
    assert_true(buf.push_moonglow_orb(15.0F, 73.0F, 15.0F, 0.25F, t))
    assert_true(buf.push_moonglow_orb(17.0F, 73.0F, 17.0F, 0.25F, -t))
    assert_true(
      buf.push_glow_quad(15.0F, 73.0F, 15.0F, 1.2F, 1.0F, 0.85F, 0.25F, 0.9F),
    )

    // Exercise instanced batcher inside the warmed frame scope too.
    batcher.begin_frame()
    assert_true(
      batcher.submit_mob(
        1, 10, 1, INST_PASS_OPAQUE, true, 1.0F, 64.0F, 1.0F, 1.0F, 1.0F, 1.0F,
        t, 0.0F, 0.0F, 1.0F, 1.0F,
      ),
    )
    assert_true(
      batcher.submit_gear(
        2, 20, 2, INST_PASS_ADDITIVE, true, 15.0F, 73.0F, 15.0F, 0.25F, t,
      ),
    )
    assert_eq(batcher.finalize_batches(), 2)
    assert_true(bloom.draw_frame(0.08, 0.09, 0.14, 1.0, 0.85, 0.25, 0.35))

    let total_submitted = buf.end_frame()
    assert_eq(total_submitted, 29)
  }

  assert_eq(buf.submitted_frames(), 600)
  assert_eq(buf.terrain_draw_count(), 16)
  assert_eq(buf.mob_count(), 8)
  assert_eq(buf.item_count(), 1)
  assert_eq(buf.gear_count(), 1)
  assert_eq(buf.moonglow_count(), 2)
  assert_eq(buf.glow_quad_count(), 1)
  assert_eq(mc_render_alloc_count(), 0)

  // Negative control: allocating a new array per frame over 600 frames raises
  // the render allocation counter to 600.
  mc_render_alloc_reset()
  for _ in 0..<600 {
    buf.begin_frame()
    let scratch = render_alloc_fixed_floats(16, 0.0F)
    assert_eq(scratch.length(), 16)
    let _ = buf.end_frame()
  }
  assert_eq(mc_render_alloc_count(), 600)

  // SteadyStateAllocTracker (EngineState / mc_step steady-state path):
  // 600 consecutive checked frames reusing preallocated scratch pass with 0 allocs.
  mc_render_alloc_reset()
  let tracker = SteadyStateAllocTracker::new()
  for frame in 0..<600 {
    let t = Float::from_double(frame.to_double() * 0.016)
    begin_frame_alloc_check(tracker)
    tracker.submission.write_frame_uniforms(16.0F, 72.0F, 16.0F, t, 0.0F, t, 1.0F)
    assert_true(
      tracker.submission.push_moonglow_orb(15.0F, 73.0F, 15.0F, 0.25F, t),
    )
    assert_true(
      tracker.submission.push_moonglow_orb(17.0F, 73.0F, 17.0F, 0.25F, -t),
    )
    assert_true(end_frame_alloc_check(tracker))
  }
  assert_true(tracker.is_clean())
  assert_eq(tracker.checked_frames(), 600)
  assert_eq(tracker.failed_frames(), 0)
  assert_eq(tracker.max_frame_allocs(), 0)

  // Negative control: an allocation inside a steady-state checked step causes
  // end_frame_alloc_check() to return false and marks the tracker dirty.
  begin_frame_alloc_check(tracker)
  let leaked_bytes = render_alloc_bytes(64)
  assert_eq(leaked_bytes.length(), 64)
  assert_false(end_frame_alloc_check(tracker))
  assert_false(tracker.is_clean())
  assert_eq(tracker.failed_frames(), 1)
  assert_eq(tracker.last_frame_allocs(), 1)

  // Real production Float32Buf pool allocation instrumentation (RC5 HIGH-4) +
  // keyed gear pool non-aliasing check (RC5 MEDIUM-4):
  // 1. Two distinct gear IDs with equal instance counts (5 floats each) MUST get
  //    distinct Float32Buf instances carrying their own transforms.
  let test_pool : Map[(Int, Int), Float32Buf] = Map([])
  let gear_a_data : Array[Float] = [1.0F, 2.0F, 3.0F, 0.5F, 0.25F]
  let gear_b_data : Array[Float] = [9.0F, 8.0F, 7.0F, 0.5F, 1.75F]
  let buf_a = float32_buf_copy_floats_keyed_pool(test_pool, 1, gear_a_data)
  let buf_b = float32_buf_copy_floats_keyed_pool(test_pool, 2, gear_b_data)
  assert_eq(buf_a.get(0), 1.0F)
  assert_eq(buf_a.get(2), 3.0F)
  assert_eq(buf_b.get(0), 9.0F)
  assert_eq(buf_b.get(2), 7.0F)

  // 2. Warmed steady-state reuse of keyed pool & mc_gear_mvp_mat4 records ZERO
  //    allocations, while a cache-miss allocation inside begin_frame_alloc_check
  //    genuinely fails end_frame_alloc_check()!
  tracker.reset_stats()
  mc_render_alloc_reset()
  for _ in 0..<60 {
    begin_frame_alloc_check(tracker)
    let _ = float32_buf_copy_floats_keyed_pool(test_pool, 1, gear_a_data)
    let _ = float32_buf_copy_floats_keyed_pool(test_pool, 2, gear_b_data)
    let mvp = mc_gear_mvp_mat4(1, 1.77, 0.0, 0.0, 0.0, 0.0, 0.0, 0)
    assert_eq(mvp.length(), 16)
    assert_true(end_frame_alloc_check(tracker))
  }
  assert_true(tracker.is_clean())
  assert_eq(mc_render_alloc_count(), 0)

  // Cache miss inside steady-state check MUST fail end_frame_alloc_check()
  begin_frame_alloc_check(tracker)
  let _ = float32_buf_copy_floats_keyed_pool(test_pool, 3, gear_a_data)
  assert_false(end_frame_alloc_check(tracker))
  assert_true(mc_render_alloc_count() > 0)
  mc_render_alloc_reset()
}
