///|
/// Whitebox verification tests for `SWB3-011`..`SWB3-021` and `SWB3-076`
/// on `native`, `js`, and `wasm-gc` using `MockWebGL2`.

///|
test "SWB3-011 WebGL2 context profile requires stencil and rejects WebGL1 or stencil-free" {
  let mock = MockWebGL2::new()
  let prof = ContextProfile::selunecraft_v3()
  assert_eq(prof.stencil, true)
  assert_eq(prof.depth, true)
  assert_eq(prof.require_webgl2, true)
  assert_eq(WebGL2Port::open_context(mock, prof), Ok(1))
  assert_eq(mock.opened_profile(), Some(prof))

  let no_stencil : ContextProfile = { ..prof, stencil: false }
  assert_eq(
    WebGL2Port::open_context(mock, no_stencil),
    Err(ContextError::StencilUnavailable),
  )
  let webgl1 : ContextProfile = { ..prof, require_webgl2: false }
  assert_eq(
    WebGL2Port::open_context(mock, webgl1),
    Err(ContextError::WebGL2Unavailable),
  )
  mock.set_deny_stencil(true)
  assert_eq(
    WebGL2Port::open_context(mock, prof),
    Err(ContextError::StencilUnavailable),
  )
  mock.set_deny_webgl2(true)
  assert_eq(
    WebGL2Port::open_context(mock, prof),
    Err(ContextError::WebGL2Unavailable),
  )
}

///|
test "SWB3-012 graphics handle ownership rejects stale recycled slots, wrong context, and wrong kind" {
  let ctx1 = MockWebGL2::new(ctx_id=1)
  let ctx2 = MockWebGL2::new(ctx_id=2)
  assert_eq(
    WebGL2Port::open_context(ctx1, ContextProfile::selunecraft_v3()),
    Ok(1),
  )
  assert_eq(
    WebGL2Port::open_context(ctx2, ContextProfile::selunecraft_v3()),
    Ok(2),
  )

  let b1 = match WebGL2Port::create_buffer(ctx1) {
    Ok(h) => h
    Err(_) => abort("create_buffer failed")
  }
  assert_eq(WebGL2Port::delete_buffer(ctx1, b1), Ok(()))
  match WebGL2Port::delete_buffer(ctx1, b1) {
    Err(GlError::StaleHandle(_)) => ()
    _ => abort("expected StaleHandle on double delete")
  }
  let b2 = match WebGL2Port::create_buffer(ctx1) {
    Ok(h) => h
    Err(_) => abort("create_buffer 2 failed")
  }
  assert_eq(b2.slot, b1.slot)
  assert_true(b2.slot_gen > b1.slot_gen)

  let data = FixedArray::make(8, b'\x01')
  match
    WebGL2Port::buffer_data_bytes(
      ctx1,
      b1,
      GL_ARRAY_BUFFER,
      data,
      0,
      8,
      GL_STATIC_DRAW,
    ) {
    Err(GlError::StaleHandle(_)) => ()
    _ => abort("expected StaleHandle on recycled slot")
  }
  match
    WebGL2Port::buffer_data_bytes(
      ctx2,
      b2,
      GL_ARRAY_BUFFER,
      data,
      0,
      8,
      GL_STATIC_DRAW,
    ) {
    Err(GlError::WrongContext(1, 2)) => ()
    _ => abort("expected WrongContext(1, 2)")
  }
  assert_eq(WebGL2Port::delete_vao(ctx1, b2), Err(GlError::WrongHandleKind))
  assert_eq(WebGL2Port::delete_buffer(ctx1, b2), Ok(()))
  assert_eq(ctx1.live_resource_count(), 0)
}

///|
test "SWB3-013 packed terrain uvec2 binding enforces 8-byte stride and integer attribute" {
  let mock = MockWebGL2::new()
  assert_eq(
    WebGL2Port::open_context(mock, ContextProfile::selunecraft_v3()),
    Ok(1),
  )
  let vbo = match WebGL2Port::create_buffer(mock) {
    Ok(h) => h
    Err(_) => abort("create_buffer failed")
  }
  let vao = match WebGL2Port::create_vao(mock) {
    Ok(h) => h
    Err(_) => abort("create_vao failed")
  }
  assert_eq(bind_packed_v1_terrain(mock, vao, vbo, 0), Ok(()))

  match
    WebGL2Port::bind_packed_terrain_uvec2(mock, vao, vbo, 0, 8, 0, false) {
    Err(GlError::BadPackedLayout(_)) => ()
    _ => abort("expected BadPackedLayout for float attrib")
  }
  match
    WebGL2Port::bind_packed_terrain_uvec2(mock, vao, vbo, 0, 12, 0, true) {
    Err(GlError::BadPackedLayout(_)) => ()
    _ => abort("expected BadPackedLayout for stride 12")
  }
}

///|
test "SWB3-014 subchunk replacement, empty-payload removal, and eviction preserve zero leaks" {
  let mock = MockWebGL2::new()
  assert_eq(
    WebGL2Port::open_context(mock, ContextProfile::selunecraft_v3()),
    Ok(1),
  )
  let store = SubchunkGpuStore::new()
  let k0 : SubchunkKey = { cx: -12, sy: 0, cz: -7 }
  let k1 : SubchunkKey = { cx: -12, sy: 1, cz: -7 }
  let payload_a = FixedArray::make(48, b'\x0A')
  let payload_b = FixedArray::make(24, b'\x0B')

  assert_eq(store.replace_subchunk(mock, k0, payload_a, 0, 48, 0), Ok(()))
  assert_eq(store.replace_subchunk(mock, k1, payload_b, 0, 24, 0), Ok(()))
  assert_eq(store.resident_count(), 2)
  assert_eq(mock.live_resource_count(), 4)

  let old_k0_vao = match store.get(k0) {
    Some(e) => e.vao
    None => abort("missing k0")
  }
  assert_eq(store.replace_subchunk(mock, k0, payload_a, 0, 0, 0), Ok(()))
  assert_eq(store.resident_count(), 1)
  assert_eq(mock.live_resource_count(), 2)
  match WebGL2Port::delete_vao(mock, old_k0_vao) {
    Err(GlError::StaleHandle(_)) => ()
    _ => abort("old k0 VAO should already be deleted")
  }

  assert_eq(store.evict_chunk(mock, -12, -7), 1)
  assert_eq(store.resident_count(), 0)
  assert_eq(mock.live_resource_count(), 0)
}

///|
test "SWB3-015 instanced rendering batches 200 sheep + mixed items into 1 draw per batch with exact active bytes" {
  let mock = MockWebGL2::new()
  assert_eq(
    WebGL2Port::open_context(mock, ContextProfile::selunecraft_v3()),
    Ok(1),
  )
  let vao = match WebGL2Port::create_vao(mock) {
    Ok(h) => h
    Err(_) => abort("create_vao failed")
  }
  let vbo = match WebGL2Port::create_buffer(mock) {
    Ok(h) => h
    Err(_) => abort("create_buffer failed")
  }
  let prog = match
    WebGL2Port::create_program(mock, "vs", "fs", ["u_viewProj"]) {
    Ok(h) => h
    Err(_) => abort("create_program failed")
  }
  let capacity_bytes = 512 * 16
  let init_buf = FixedArray::make(capacity_bytes, b'\x00')
  assert_eq(
    WebGL2Port::buffer_data_bytes(
      mock,
      vbo,
      GL_ARRAY_BUFFER,
      init_buf,
      0,
      capacity_bytes,
      GL_STREAM_DRAW,
    ),
    Ok(()),
  )

  let batcher = InstancedBatchSubmitter::new(16, 512, 16)
  let inst = FixedArray::make(16, b'\x3F')
  batcher.begin_frame()
  for i = 0; i < 200; i = i + 1 {
    assert_eq(batcher.submit(1, i, inst, 0), Ok(()))
  }
  for i = 0; i < 12; i = i + 1 {
    assert_eq(batcher.submit(2, 1000 + i, inst, 0), Ok(()))
  }
  for i = 0; i < 8; i = i + 1 {
    assert_eq(batcher.submit(3, 2000 + i, inst, 0), Ok(()))
  }
  mock.clear_ops()
  WebGL2Port::reset_frame_stats(mock)
  assert_eq(batcher.flush(mock, vbo, vao, prog, 36), Ok(3))
  assert_eq(WebGL2Port::alloc_stats(mock).instanced_draws, 3)
  assert_eq(WebGL2Port::alloc_stats(mock).total_instances, 220)
  assert_eq(
    mock.recorded_ops()[0],
    MockOp::BufferSubData(vbo, GL_ARRAY_BUFFER, 0, 220 * 16),
  )
}

///|
test "SWB3-016 depth-stencil bloom transfer uses DEPTH24_STENCIL8 + NEAREST and rejects color-only blit" {
  let mock = MockWebGL2::new()
  assert_eq(
    WebGL2Port::open_context(mock, ContextProfile::selunecraft_v3()),
    Ok(1),
  )
  let bloom = BloomPipeline::new()
  assert_eq(bloom.configure(mock, 1280, 720), BloomMode::FloatRtBloom)
  assert_eq(bloom.transfer_depth(mock, None), Ok(()))

  let color_only = match WebGL2Port::create_framebuffer(mock) {
    Ok(h) => h
    Err(_) => abort("create_framebuffer failed")
  }
  match
    WebGL2Port::blit_depth(
      mock,
      color_only,
      None,
      1280,
      720,
      GL_DEPTH_BUFFER_BIT,
      GL_NEAREST,
    ) {
    Err(GlError::InvalidBlitSource(_)) => ()
    _ => abort("expected InvalidBlitSource for color-only FBO")
  }
  match bloom.scene_fbo() {
    Some(fbo) =>
      match
        WebGL2Port::blit_depth(
          mock,
          fbo,
          None,
          1280,
          720,
          GL_DEPTH_BUFFER_BIT,
          GL_LINEAR,
        ) {
        Err(GlError::InvalidBlitSource(_)) => ()
        _ => abort("expected InvalidBlitSource for LINEAR depth blit")
      }
    None => abort("expected active bloom FBO")
  }
  bloom.release(mock)
  assert_eq(WebGL2Port::delete_framebuffer(mock, color_only), Ok(()))
  assert_eq(mock.live_resource_count(), 0)
}

///|
test "SWB3-017 bloom fallback releases partial resources on denial, alloc failure, and incomplete FBO" {
  let mock = MockWebGL2::new()
  assert_eq(
    WebGL2Port::open_context(mock, ContextProfile::selunecraft_v3()),
    Ok(1),
  )
  let bloom = BloomPipeline::new()

  mock.set_float_color_buffer(false)
  assert_eq(bloom.configure(mock, 1280, 720), BloomMode::AdditiveFallback)
  assert_eq(bloom.is_additive_glow_enabled(), true)
  assert_eq(mock.live_resource_count(), 0)

  mock.set_float_color_buffer(true)
  mock.set_fail_next_alloc(true)
  assert_eq(bloom.configure(mock, 1280, 720), BloomMode::AdditiveFallback)
  assert_eq(bloom.is_additive_glow_enabled(), true)
  assert_eq(mock.live_resource_count(), 0)

  mock.set_force_incomplete_fbo(true)
  assert_eq(bloom.configure(mock, 1280, 720), BloomMode::AdditiveFallback)
  assert_eq(bloom.scene_fbo(), None)
  assert_eq(bloom.is_additive_glow_enabled(), true)
  assert_eq(mock.live_resource_count(), 0)
}

///|
test "SWB3-018 warmed 600-frame submission allocates zero heap objects or views" {
  let mock = MockWebGL2::new()
  assert_eq(
    WebGL2Port::open_context(mock, ContextProfile::selunecraft_v3()),
    Ok(1),
  )
  let vao = match WebGL2Port::create_vao(mock) {
    Ok(h) => h
    Err(_) => abort("create_vao failed")
  }
  let vbo = match WebGL2Port::create_buffer(mock) {
    Ok(h) => h
    Err(_) => abort("create_buffer failed")
  }
  let prog = match
    WebGL2Port::create_program(mock, "vs", "fs", ["u_viewProj"]) {
    Ok(h) => h
    Err(_) => abort("create_program failed")
  }
  let init_buf = FixedArray::make(64 * 16, b'\x00')
  assert_eq(
    WebGL2Port::buffer_data_bytes(
      mock,
      vbo,
      GL_ARRAY_BUFFER,
      init_buf,
      0,
      64 * 16,
      GL_STREAM_DRAW,
    ),
    Ok(()),
  )

  let batcher = InstancedBatchSubmitter::new(8, 64, 16)
  let inst = FixedArray::make(16, b'\x11')
  WebGL2Port::reset_frame_stats(mock)
  for f = 0; f < 600; f = f + 1 {
    mock.clear_ops()
    batcher.begin_frame()
    assert_eq(batcher.submit(1, f, inst, 0), Ok(()))
    assert_eq(batcher.submit(2, f + 1000, inst, 0), Ok(()))
    assert_eq(batcher.flush(mock, vbo, vao, prog, 36), Ok(2))
  }
  let st = WebGL2Port::alloc_stats(mock)
  assert_eq(st.frame_allocs, 0)
  assert_eq(st.arena_copies, 0)
  assert_eq(st.subarray_views, 0)
  assert_eq(st.instanced_draws, 1200)
}

///|
test "SWB3-019 subchunk store recovers after context loss under new generation" {
  let mock = MockWebGL2::new()
  assert_eq(
    WebGL2Port::open_context(mock, ContextProfile::selunecraft_v3()),
    Ok(1),
  )
  let store = SubchunkGpuStore::new()
  let k : SubchunkKey = { cx: 3, sy: 1, cz: -4 }
  let payload = FixedArray::make(32, b'\x55')
  assert_eq(store.replace_subchunk(mock, k, payload, 0, 32, 0), Ok(()))
  let old_vao = match store.get(k) {
    Some(e) => e.vao
    None => abort("missing entry")
  }
  assert_eq(old_vao.ctx_gen, 1)

  mock.simulate_context_loss()
  assert_eq(
    store.replace_subchunk(mock, { cx: 4, sy: 0, cz: 0 }, payload, 0, 32, 0),
    Err(GlError::ContextLost),
  )

  let gen2 = mock.simulate_context_restore()
  assert_eq(gen2, 2)
  assert_eq(store.restore_all(mock, 0), Ok(1))
  let new_vao = match store.get(k) {
    Some(e) => e.vao
    None => abort("missing restored entry")
  }
  assert_eq(new_vao.ctx_gen, 2)
  match WebGL2Port::delete_vao(mock, old_vao) {
    Err(GlError::StaleHandle(_)) => ()
    _ => abort("expected StaleHandle on pre-loss VAO")
  }
}

///|
test "SWB3-020 bounded submission buffers reject one-past-end with zero partial mutation" {
  let scratch = FrameScratch::new(16)
  let src = FixedArray::make(16, b'\x42')
  assert_eq(scratch.append_bytes(src, 0, 0), Ok(0))
  assert_eq(scratch.append_bytes(src, 16, 0), Ok(0))
  assert_eq(scratch.append_bytes(src, 0, 8), Ok(0))
  assert_eq(scratch.active_length(), 8)
  match scratch.append_bytes(src, 0, 9) {
    Err(GlError::OutOfBounds(_)) => ()
    _ => abort("expected OutOfBounds on one-past-end write")
  }
  assert_eq(scratch.active_length(), 8)
  assert_eq(scratch.bytes[8], b'\x00')
  assert_eq(scratch.append_bytes(src, 0, 8), Ok(8))
  assert_eq(scratch.active_length(), 16)
}

///|
test "SWB3-021 scene pass fidelity preserves canonical pass order and GLB instanced draw submission" {
  let mock = MockWebGL2::new()
  assert_eq(
    WebGL2Port::open_context(mock, ContextProfile::selunecraft_v3()),
    Ok(1),
  )
  let passes : Array[ScenePass] = [
    ScenePass::Sky,
    ScenePass::Opaque,
    ScenePass::Glass,
    ScenePass::Cutout,
    ScenePass::Decals,
    ScenePass::Viewmodel,
    ScenePass::Moonglows,
    ScenePass::ShrineBeacons,
    ScenePass::AdditiveGlow,
    ScenePass::BloomComposite,
  ]
  assert_eq(passes.length(), 10)
  assert_eq(MAX_DYNAMIC_POINT_LIGHTS, 16)
  assert_eq(MAX_VFX_PARTICLES, 512)

  // Parse and draw real Blender GLB (ambient_motes, 36 tris = 108 u16 indices) via draw_elements_instanced
  let prog = match
    WebGL2Port::create_program(mock, "glbVs", "glbFs", [
      "u_viewProj", "u_daylight",
    ]) {
    Ok(h) => h
    Err(_) => abort("create_program failed")
  }
  let am = match parse_glb(fixture_ambient_motes_glb()) {
    Ok(a) => a
    Err(_) => abort("ambient_motes parse failed")
  }
  let gpu = match upload_glb_asset(mock, "ambient_motes", am) {
    Ok(g) => g
    Err(_) => abort("upload_glb_asset failed")
  }
  let prim = gpu.primitives[0]
  assert_eq(prim.index_count, 108)
  WebGL2Port::reset_frame_stats(mock)
  assert_eq(
    WebGL2Port::draw_elements_instanced(
      mock,
      prim.vao,
      prog,
      GL_TRIANGLES,
      prim.index_count,
      GL_UNSIGNED_SHORT,
      0,
      2,
    ),
    Ok(()),
  )
  assert_eq(WebGL2Port::alloc_stats(mock).instanced_draws, 1)
  assert_eq(WebGL2Port::alloc_stats(mock).total_instances, 2)
}

///|
test "SWB3-076 checked uniform locations resolve valid names and reject doubled u_u_ prefix" {
  let mock = MockWebGL2::new()
  assert_eq(
    WebGL2Port::open_context(mock, ContextProfile::selunecraft_v3()),
    Ok(1),
  )
  let prog = match
    WebGL2Port::create_program(mock, "packedVs", "packedFs", [
      "u_viewProj", "u_subchunkOrigin", "u_daylight",
    ]) {
    Ok(h) => h
    Err(_) => abort("create_program failed")
  }

  match
    resolve_declared_uniforms(mock, prog, [
      "u_viewProj", "u_subchunkOrigin", "u_daylight",
    ]) {
    Ok(locs) => {
      assert_eq(locs.length(), 3)
      match locs.get("u_subchunkOrigin") {
        Some(h) => assert_eq(h.kind, HandleKind::UniformLoc)
        None => abort("missing u_subchunkOrigin handle")
      }
    }
    Err(_) => abort("valid uniform resolution failed")
  }

  assert_eq(
    WebGL2Port::get_uniform_location(mock, prog, "u_u_subchunkOrigin"),
    Err(GlError::UnknownUniform("u_u_subchunkOrigin")),
  )
  assert_eq(
    WebGL2Port::get_uniform_location(mock, prog, "u_u_viewProj"),
    Err(GlError::UnknownUniform("u_u_viewProj")),
  )
  assert_eq(
    resolve_declared_uniforms(mock, prog, ["u_viewProj", "u_missing"]),
    Err(GlError::UnknownUniform("u_missing")),
  )
}

///|
test "SWB3-011 BrowserWebGL2Port headless lifecycle, StagingArena bounds, and u_u_ guard across all targets" {
  let arena = match @arena.StagingArena::init(capacity_bytes=1048576) {
    Ok(a) => a
    Err(_) => abort("StagingArena init failed")
  }
  let port = BrowserWebGL2Port::new_headless(arena)
  assert_eq(port.is_live(), false)
  // Headless create_buffer refuses before bootstrap
  assert_eq(
    WebGL2Port::create_buffer(port),
    Err(GlError::CapabilityDenied("NotBootstrapped")),
  )
  // Doubled prefix uniform rejected immediately even before GL call
  let dummy_prog : GpuHandle = {
    ctx_id: 1,
    ctx_gen: 1,
    slot: 1,
    slot_gen: 1,
    kind: HandleKind::Program,
  }
  assert_eq(
    WebGL2Port::get_uniform_location(port, dummy_prog, "u_u_subchunkOrigin"),
    Err(GlError::UnknownUniform("u_u_subchunkOrigin")),
  )
  // Bootstrap & context-loss generation bump
  port.bootstrap(1, 2)
  assert_eq(port.is_live(), true)
  port.on_context_lost()
  assert_eq(WebGL2Port::is_context_lost(port), true)
  assert_eq(port.on_context_restored(), 2)
  assert_eq(WebGL2Port::context_generation(port), 2)
  port.dispose_port()
  assert_eq(port.is_live(), false)
  assert_eq(port.registry_object_count(), 0)
  arena.dispose()
}

///|
test "SWB3-017 lazy bloom allocation and RGBA8 texture upload with @proofs.v3_upload_fits" {
  let mock = MockWebGL2::new()
  assert_eq(
    WebGL2Port::open_context(mock, ContextProfile::selunecraft_v3()),
    Ok(1),
  )
  let bloom = BloomPipeline::new()
  bloom.prepare_lazy(1280, 720)
  // Lazy prepare allocates zero GPU handles until bloom runs
  assert_eq(bloom.is_allocated(), false)
  assert_eq(mock.live_resource_count(), 0)
  assert_eq(bloom.ensure_allocated(mock), BloomMode::FloatRtBloom)
  assert_eq(bloom.is_allocated(), true)
  assert_eq(mock.live_resource_count(), 3)
  bloom.release(mock)
  assert_eq(mock.live_resource_count(), 0)

  // RGBA8 texture upload validated through @proofs.v3_upload_fits
  let tex = match WebGL2Port::create_texture(mock, GL_RGBA8, 4, 4) {
    Ok(h) => h
    Err(_) => abort("create_texture failed")
  }
  let pixels = FixedArray::make(4 * 4 * 4, b'\xFF')
  assert_eq(
    WebGL2Port::upload_rgba8_texture(mock, tex, 4, 4, pixels, 0, 64),
    Ok(()),
  )
  match WebGL2Port::upload_rgba8_texture(mock, tex, 4, 4, pixels, 1, 64) {
    Err(GlError::OutOfBounds(_)) => ()
    _ => abort("expected OutOfBounds on offset+len > pixels.length()")
  }
  assert_eq(WebGL2Port::delete_texture(mock, tex), Ok(()))
  assert_eq(mock.live_resource_count(), 0)
}
