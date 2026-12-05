///|
/// 3-target (`native`/`js`/`wasm-gc`) whitebox verification tests for `games/selunecraft/src/web_v3/render/`
/// (`SWB3-062`, `SWB3-076`, `SWB3-077`, `SC3-B-006/008/009/012`, `SC3-D-005`).

///|
fn write_u32_le_test(dst : FixedArray[Byte], off : Int, v : UInt) -> Unit {
  dst[off] = (v & 0xFFU).to_byte()
  dst[off + 1] = ((v >> 8) & 0xFFU).to_byte()
  dst[off + 2] = ((v >> 16) & 0xFFU).to_byte()
  dst[off + 3] = ((v >> 24) & 0xFFU).to_byte()
}

///|
fn write_u16_le_test(dst : FixedArray[Byte], off : Int, v : Int) -> Unit {
  dst[off] = (v & 0xFF).to_byte()
  dst[off + 1] = ((v >> 8) & 0xFF).to_byte()
}

///|
/// Builds a valid 6-part rigid-rig GLB matching `@entities.glow_sheep_manifest()` (`body`, `head`, `leg_fl`, `leg_fr`, `leg_bl`, `leg_br`).
fn make_glow_sheep_test_glb() -> Bytes {
  let manifest = @entities.glow_sheep_manifest()
  let bin = FixedArray::make(116, b'\x00')
  let f0 = (0.0 : Float).reinterpret_as_uint()
  let f1 = (1.0 : Float).reinterpret_as_uint()
  let fh = (0.6 : Float).reinterpret_as_uint()
  write_u32_le_test(bin, 0, f0)
  write_u32_le_test(bin, 4, f0)
  write_u32_le_test(bin, 8, f0)
  write_u32_le_test(bin, 12, f1)
  write_u32_le_test(bin, 16, f0)
  write_u32_le_test(bin, 20, f0)
  write_u32_le_test(bin, 24, f0)
  write_u32_le_test(bin, 28, f1)
  write_u32_le_test(bin, 32, f0)
  for v = 0; v < 3; v = v + 1 {
    write_u32_le_test(bin, 36 + v * 12, f0)
    write_u32_le_test(bin, 36 + v * 12 + 4, f0)
    write_u32_le_test(bin, 36 + v * 12 + 8, f1)
    write_u32_le_test(bin, 72 + v * 12, fh)
    write_u32_le_test(bin, 72 + v * 12 + 4, fh)
    write_u32_le_test(bin, 72 + v * 12 + 8, fh)
  }
  write_u16_le_test(bin, 108, 0)
  write_u16_le_test(bin, 110, 1)
  write_u16_le_test(bin, 112, 2)

  // Build JSON with 6 meshes + 6 nodes matching manifest rest offsets & parent hierarchy
  let sb = StringBuilder()
  sb.write_string("{\"asset\":{\"version\":\"2.0\"},\"buffers\":[{\"byteLength\":114}],\"bufferViews\":[{\"buffer\":0,\"byteOffset\":0,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":36,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":72,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":108,\"byteLength\":6}],\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":1,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":2,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":3,\"componentType\":5123,\"count\":3,\"type\":\"SCALAR\"}],\"meshes\":[")
  let n = manifest.parts.length()
  for i = 0; i < n; i = i + 1 {
    if i > 0 {
      sb.write_string(",")
    }
    let name = manifest.parts[i].name
    sb.write_string("{\"name\":\"GlowSheep_\{name}\",\"primitives\":[{\"attributes\":{\"POSITION\":0,\"NORMAL\":1,\"COLOR_0\":2},\"indices\":3}]}")
  }
  sb.write_string("],\"nodes\":[")
  for i = 0; i < n; i = i + 1 {
    if i > 0 {
      sb.write_string(",")
    }
    let p = manifest.parts[i]
    // Collect children of node i
    let children : Array[Int] = []
    for j = 0; j < n; j = j + 1 {
      if manifest.parts[j].parent == i {
        children.push(j)
      }
    }
    sb.write_string("{\"name\":\"GlowSheep_\{p.name}\",\"mesh\":\{i},\"translation\":[\{p.rest_x},\{p.rest_y},\{p.rest_z}]")
    if !children.is_empty() {
      sb.write_string(",\"children\":[")
      for ci = 0; ci < children.length(); ci = ci + 1 {
        if ci > 0 {
          sb.write_string(",")
        }
        sb.write_string("\{children[ci]}")
      }
      sb.write_string("]")
    }
    sb.write_string("}")
  }
  sb.write_string("]}")
  let raw_str = sb.to_string()
  let raw_len = raw_str.length()
  let pad = (4 - raw_len % 4) % 4
  let json_len = raw_len + pad
  let total_len = 12 + 8 + json_len + 8 + bin.length()
  let out = FixedArray::make(total_len, b'\x00')
  write_u32_le_test(out, 0, @webgl2.GLB_MAGIC)
  write_u32_le_test(out, 4, 2U)
  write_u32_le_test(out, 8, total_len.reinterpret_as_uint())
  write_u32_le_test(out, 12, json_len.reinterpret_as_uint())
  write_u32_le_test(out, 16, @webgl2.GLB_CHUNK_JSON)
  for i = 0; i < raw_len; i = i + 1 {
    out[20 + i] = raw_str.code_unit_at(i).to_byte()
  }
  for i = 0; i < pad; i = i + 1 {
    out[20 + raw_len + i] = b' '
  }
  let bh = 20 + json_len
  write_u32_le_test(out, bh, bin.length().reinterpret_as_uint())
  write_u32_le_test(out, bh + 4, @webgl2.GLB_CHUNK_BIN)
  for i = 0; i < bin.length(); i = i + 1 {
    out[bh + 8 + i] = bin[i]
  }
  Bytes::from_array(out)
}

///|
test "SWB3-076 shader catalog has zero u_u_ doubled prefixes, links all 13 programs, uploads AtlasV3, and defers bloom lazily" {
  let catalog = render_program_catalog()
  assert_eq(catalog.length(), 13)
  let mut has_glb_u_model = false
  let mut has_atlas_extra_u_atlas = false
  for def in catalog {
    assert_true(!def.vertex_source.is_empty())
    assert_true(!def.fragment_source.is_empty())
    for u in def.uniforms {
      assert_true(u.has_prefix("u_"))
      assert_true(!u.has_prefix("u_u_"))
      if def.id == RenderProgramId::GlbInstanced && u == "u_model" {
        has_glb_u_model = true
      }
      if def.id == RenderProgramId::AtlasExtra && u == "u_atlas" {
        has_atlas_extra_u_atlas = true
      }
    }
  }
  assert_eq(has_glb_u_model, true)
  assert_eq(has_atlas_extra_u_atlas, true)
  let arena = match @arena.StagingArena::init(capacity_bytes=1048576) {
    Ok(a) => a
    Err(_) => abort("arena init failed")
  }
  let mock = @webgl2.MockWebGL2::new()
  let renderer = match RendererV3::init(mock, arena, 1280, 720) {
    Ok(r) => r
    Err(_) => abort("RendererV3::init failed")
  }
  assert_eq(renderer.program_count(), 13)
  assert_eq(renderer.atlas_uploaded(), true)
  // Lazy bloom: zero FBOs allocated at init until bloom pass runs (SWB3-017)
  assert_eq(renderer.bloom_is_allocated(), false)
  // Verify exact 256x256 RGBA8 (262,144 B) AtlasV3 upload op occurred once at boot
  let mut atlas_uploads = 0
  for op in mock.recorded_ops() {
    match op {
      @webgl2.MockOp::UploadRgba8Texture(_, w, h, blen) => {
        assert_eq(w, 256)
        assert_eq(h, 256)
        assert_eq(blen, 262144)
        atlas_uploads = atlas_uploads + 1
      }
      _ => ()
    }
  }
  assert_eq(atlas_uploads, 1)
  arena.dispose()
}

///|
test "SWB3-062 subchunk sy<3 enforcement, empty removal, and bloom fallback keep zero leaks" {
  let arena = match @arena.StagingArena::init(capacity_bytes=1048576) {
    Ok(a) => a
    Err(_) => abort("arena init failed")
  }
  let mock = @webgl2.MockWebGL2::new()
  mock.set_float_color_buffer(false) // force AdditiveFallback
  let renderer = match RendererV3::init(mock, arena, 1280, 720) {
    Ok(r) => r
    Err(_) => abort("RendererV3::init failed")
  }
  assert_eq(renderer.bloom_mode(), @webgl2.BloomMode::AdditiveFallback)

  let verts = FixedArray::make(48, b'\x11') // 6 packed vertices
  assert_eq(renderer.upload_v3_subchunk(mock, -2, 0, 3, verts, 48), Ok(()))
  assert_eq(renderer.upload_v3_subchunk(mock, -2, 2, 3, verts, 48), Ok(()))
  assert_eq(renderer.subchunk_count(), 2)
  // sy >= 3 rejected (closing RC10 P2-1 duplicate sky subchunk bug!)
  match renderer.upload_v3_subchunk(mock, -2, 3, 3, verts, 48) {
    Err(@webgl2.GlError::OutOfBounds(_)) => ()
    _ => abort("expected OutOfBounds for sy=3")
  }
  // Empty payload removes subchunk cleanly
  assert_eq(renderer.upload_v3_subchunk(mock, -2, 0, 3, verts, 0), Ok(()))
  assert_eq(renderer.subchunk_count(), 1)
  assert_eq(renderer.evict_v3_chunk(mock, -2, 3), 1)
  assert_eq(renderer.subchunk_count(), 0)
  arena.dispose()
}

///|
test "SWB3-018 and SWB3-062 warmed 600-frame render_frame loop allocates zero heap objects and blits bloom depth" {
  let arena = match @arena.StagingArena::init(capacity_bytes=1048576) {
    Ok(a) => a
    Err(_) => abort("arena init failed")
  }
  let mock = @webgl2.MockWebGL2::new()
  let renderer = match RendererV3::init(mock, arena, 1280, 720) {
    Ok(r) => r
    Err(_) => abort("RendererV3::init failed")
  }
  renderer.set_use_packed_vertices(true)
  let verts = FixedArray::make(48, b'\x22')
  assert_eq(renderer.upload_v3_subchunk(mock, 0, 0, 0, verts, 48), Ok(()))
  assert_eq(renderer.upload_v3_subchunk(mock, 0, 1, 0, verts, 48), Ok(()))

  for f = 0; f < 600; f = f + 1 {
    mock.clear_ops()
    let input : RenderFrameInput = {
      tod: 0.25,
      lunar_phase: 4,
      daylight: 0.85,
      cam_x: 56.5,
      cam_y: 24.0,
      cam_z: 56.5,
      in_water: false,
      width: 1280,
      height: 720,
      v3_mode: true,
      moonglow_t_s: f.to_double() * 0.016,
      moonglow_cx: 56.5,
      moonglow_cy: 25.0,
      moonglow_cz: 56.5,
      active_entities: 16,
      active_particles: 32,
      active_point_lights: 4,
    }
    let st = match renderer.render_frame(mock, input) {
      Ok(s) => s
      Err(_) => abort("render_frame failed")
    }
    assert_eq(st.passes_executed, 10)
    assert_eq(st.packed_subchunk_draws, 2)
    assert_eq(st.instanced_draws, 3)
    assert_eq(st.bloom_depth_blitted, true)
    assert_eq(st.additive_glow_drawn, true)
    assert_eq(st.arena_frame_allocs, 0)
    assert_eq(st.port_frame_allocs, 0)
  }
  assert_eq(renderer.frames_rendered(), 600)
  assert_eq(renderer.max_frame_allocs(), 0)
  arena.dispose()
}

///|
test "SWB3-077 and SWB3-019 rig_loader matches @entities.compose_pose and survives context loss" {
  let manifest = @entities.glow_sheep_manifest()
  let sheep_glb_bytes = make_glow_sheep_test_glb()
  let parsed = match @webgl2.parse_glb(sheep_glb_bytes) {
    Ok(a) => a
    Err(_) => abort("sheep GLB parse failed")
  }
  let bound = match bind_rig_manifest(parsed, manifest) {
    Ok(b) => b
    Err(_) => abort("bind_rig_manifest failed")
  }
  assert_eq(bound.part_count, manifest.parts.length())

  // Compare zero-alloc compose_pose_into vs @entities.compose_pose on walk clip frame 5
  let scratch = RigPoseScratch::new()
  let mut walk_idx = -1
  for i = 0; i < manifest.clips.length(); i = i + 1 {
    if manifest.clips[i].name == "walk" {
      walk_idx = i
      break
    }
  }
  assert_true(walk_idx >= 0)
  let count = match compose_pose_into(manifest, walk_idx, 5, scratch) {
    Ok(n) => n
    Err(_) => abort("compose_pose_into failed")
  }
  assert_eq(count, manifest.parts.length())
  let expected = match @entities.compose_pose(manifest, "walk", 5) {
    Ok(mats) => mats
    Err(_) => abort("entities.compose_pose failed")
  }
  for i = 0; i < count; i = i + 1 {
    let (ax, ay, az) = scratch.part_translation(i)
    let (ex, ey, ez) = expected[i].translation()
    assert_true((ax - ex).abs() < 0.000001)
    assert_true((ay - ey).abs() < 0.000001)
    assert_true((az - ez).abs() < 0.000001)
  }

  // Register GLB + subchunk in RendererV3, lose & restore context under generation 2
  let arena = match @arena.StagingArena::init(capacity_bytes=1048576) {
    Ok(a) => a
    Err(_) => abort("arena init failed")
  }
  let mock = @webgl2.MockWebGL2::new()
  let renderer = match RendererV3::init(mock, arena, 1280, 720) {
    Ok(r) => r
    Err(_) => abort("RendererV3::init failed")
  }
  let _ = match renderer.register_glb_bytes(mock, "GlowSheep", sheep_glb_bytes) {
    Ok(g) => g
    Err(_) => abort("register_glb_bytes failed")
  }
  let verts = FixedArray::make(32, b'\x44')
  assert_eq(renderer.upload_v3_subchunk(mock, 1, 0, -1, verts, 32), Ok(()))
  assert_eq(renderer.glb_asset_count(), 1)
  assert_eq(renderer.subchunk_count(), 1)

  mock.simulate_context_loss()
  let gen2 = mock.simulate_context_restore()
  assert_eq(gen2, 2)
  assert_eq(renderer.on_context_restored(mock), Ok(2)) // 1 subchunk + 1 GLB restored
  // Verify AtlasV3 texture was re-uploaded under context generation 2 (SWB3-019)
  match renderer.atlas_texture() {
    Some(atex) => assert_eq(atex.ctx_gen, 2)
    None => abort("atlas texture not rebuilt after context restore")
  }
  // Verify write_model_mat4_to_arena writes a valid non-degenerate TRS matrix (zero alloc)
  write_model_mat4_to_arena(arena, MODEL_MAT4_ARENA_OFF, 10.0, 20.0, 30.0, 0.0, 0.0, 2.0)
  assert_eq(arena.read_f32(MODEL_MAT4_ARENA_OFF + 0), Ok((2.0 : Float)))
  assert_eq(arena.read_f32(MODEL_MAT4_ARENA_OFF + 20), Ok((2.0 : Float)))
  assert_eq(arena.read_f32(MODEL_MAT4_ARENA_OFF + 40), Ok((2.0 : Float)))
  assert_eq(arena.read_f32(MODEL_MAT4_ARENA_OFF + 48), Ok((10.0 : Float)))
  assert_eq(arena.read_f32(MODEL_MAT4_ARENA_OFF + 52), Ok((20.0 : Float)))
  assert_eq(arena.read_f32(MODEL_MAT4_ARENA_OFF + 56), Ok((30.0 : Float)))
  assert_eq(arena.read_f32(MODEL_MAT4_ARENA_OFF + 60), Ok((1.0 : Float)))
  // Verify extra live passes (including textured AtlasExtra tiles) enqueue cleanly
  renderer.begin_live_extras()
  assert_eq(renderer.push_live_extra(EXTRA_KIND_ENTITY, 1.0, 2.0, 3.0, 1.0, 0.9, 0.9, 1.0, 1.0), true)
  assert_eq(renderer.push_live_textured_extra(EXTRA_KIND_WATER, 5, 4.0, 12.0, 5.0, 1.0, 0.2, 0.5, 0.8, 0.7), true)
  assert_eq(renderer.push_live_textured_extra(EXTRA_KIND_CRACK_DECAL, 62, 5.0, 12.0, 5.0, 1.01, 1.0, 1.0, 1.0, 0.8), true)
  assert_eq(renderer.push_live_textured_extra(EXTRA_KIND_HELD_ITEM, 3, 0.4, -0.3, -0.6, 0.3, 1.0, 1.0, 1.0, 1.0), true)
  arena.dispose()
}
