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
  assert_eq(renderer.push_live_textured_extra(EXTRA_KIND_HELD_ITEM, 1, 0.4, -0.3, -0.6, 0.16, 1.0, 1.0, 1.0, 1.0), true)
  assert_eq(renderer.push_live_block_extra(EXTRA_KIND_HELD_ITEM, 0, 1, 2, 0.4, -0.3, -0.6, 0.16, 1.0, 1.0, 1.0, 1.0), true)
  arena.dispose()
}

///|
test "SWB3-062 pixel-art ChunkPackedV3 u_atlas sampling, per-face held-block tiles, and 3D GLB shading" {
  let catalog = render_program_catalog()
  let mut packed_has_atlas = false
  let mut packed_has_sun = false
  let mut packed_has_time = false
  let mut extra_has_top = false
  let mut extra_has_bot = false
  let mut glb_has_sun = false
  for def in catalog {
    if def.id == RenderProgramId::ChunkPackedV3 {
      assert_true(def.vertex_source.contains("blockToAtlasTile"))
      assert_true(def.fragment_source.contains("sampleAtlasTile"))
      assert_true(def.fragment_source.contains("1.0 - fract(v_worldPos.y)"))
      for u in def.uniforms {
        if u == "u_atlas" {
          packed_has_atlas = true
        } else if u == "u_sunDir" {
          packed_has_sun = true
        } else if u == "u_timeSec" {
          packed_has_time = true
        }
      }
    } else if def.id == RenderProgramId::AtlasExtra {
      for u in def.uniforms {
        if u == "u_topTileRect" {
          extra_has_top = true
        } else if u == "u_bottomTileRect" {
          extra_has_bot = true
        }
      }
    } else if def.id == RenderProgramId::GlbInstanced {
      assert_true(def.fragment_source.contains("rim"))
      for u in def.uniforms {
        if u == "u_sunDir" {
          glb_has_sun = true
        }
      }
    }
  }
  assert_eq(packed_has_atlas, true)
  assert_eq(packed_has_sun, true)
  assert_eq(packed_has_time, true)
  assert_eq(extra_has_top, true)
  assert_eq(extra_has_bot, true)
  assert_eq(glb_has_sun, true)
  // Verify canonical multi-face tile resolution for held/dropped blocks
  assert_eq(resolve_block_face_tiles(1), (0, 1, 2))
  assert_eq(resolve_block_face_tiles(6), (7, 6, 7))
  assert_eq(resolve_block_face_tiles(9), (9, 14, 9))
  assert_eq(resolve_block_face_tiles(3), (3, 3, 3))
}

///|
test "SC3-VIS-010 multi-pass cutout/translucent stores, zero grass-cap hack, and geometric Moonglow screen projection" {
  // Verify cursed grass-cap hack is completely gone and u_passMode + ChunkCutout flora shader are active
  let packed_fs = packed_terrain_v3_fs()
  assert_true(!packed_fs.contains("sampleAtlasTile(0u"))
  assert_true(packed_fs.contains("u_passMode"))
  let flora_fs = chunk_cutout_flora_v3_fs()
  assert_true(flora_fs.contains("if (tex.a < 0.45) discard;"))

  let arena = match @arena.StagingArena::init(capacity_bytes=1048576) {
    Ok(a) => a
    Err(_) => abort("arena init failed")
  }
  let mock = @webgl2.MockWebGL2::new()
  let renderer = match RendererV3::init(mock, arena, 1280, 720) {
    Ok(r) => r
    Err(_) => abort("RendererV3::init failed")
  }
  let packed_sample = Bytes::make(48, b'\x22')
  assert_eq(renderer.upload_v3_subchunk_bytes(mock, 3, 1, 3, packed_sample), Ok(()))
  assert_eq(renderer.upload_v3_cutout_packed_bytes(mock, 3, 1, 3, packed_sample), Ok(()))
  assert_eq(renderer.upload_v3_translucent_bytes(mock, 3, 1, 3, packed_sample), Ok(()))
  assert_eq(renderer.subchunk_count(), 1)
  assert_eq(renderer.cutout_subchunk_count(), 1)
  assert_eq(renderer.translucent_subchunk_count(), 1)

  // Context loss + restore rebuilds all 3 packed stores (opaque + cutout + translucent)
  mock.simulate_context_loss()
  let _ = mock.simulate_context_restore()
  assert_eq(renderer.on_context_restored(mock), Ok(3))
  assert_eq(renderer.evict_v3_chunk(mock, 3, 3), 3)
  assert_eq(renderer.subchunk_count(), 0)
  assert_eq(renderer.cutout_subchunk_count(), 0)
  assert_eq(renderer.translucent_subchunk_count(), 0)

  // Verify geometric Moonglow screen-space projection using column-major VP in arena
  // Simple orthographic-like VP mapping world (x, y, z) -> clip (x*0.1, y*0.1, 0.0, 1.0)
  let vp_off = 256
  for i = 0; i < 16; i = i + 1 {
    let _ = arena.write_f32(vp_off + i * 4, (0.0 : Float))
  }
  let _ = arena.write_f32(vp_off + 0 * 4, (0.1 : Float))
  let _ = arena.write_f32(vp_off + 5 * 4, (0.1 : Float))
  let _ = arena.write_f32(vp_off + 15 * 4, (1.0 : Float))
  let (solar_b, lunar_b) = renderer.project_moonglow_screen_bounds(
    vp_off, 0.0, 0.0, 0.0, 0.0, 1280, 720,
  )
  assert_eq(solar_b.visible, true)
  assert_eq(lunar_b.visible, true)
  assert_true(solar_b.radius_px > 1.0 && solar_b.radius_px < 80.0)
  assert_true(lunar_b.radius_px > 1.0 && lunar_b.radius_px < 80.0)
  assert_true(solar_b.min_x < solar_b.max_x)
  assert_true(solar_b.min_y < solar_b.max_y)
  arena.dispose()
}

///|
test "SC3-VIS-005 and SC3-VIS-007 visible mid-field Twin Moonglows and articulated creature limb animations" {
  // 1. Verify Twin Moonglows project visibly in [14, 80] px radius under a real 70deg perspective VP at 1280x720
  let arena = match @arena.StagingArena::init(capacity_bytes=1048576) {
    Ok(a) => a
    Err(_) => abort("arena init failed")
  }
  let mock = @webgl2.MockWebGL2::new()
  let renderer = match RendererV3::init(mock, arena, 1280, 720) {
    Ok(r) => r
    Err(_) => abort("RendererV3::init failed")
  }
  // Build standard perspective VP looking along +X (yaw = +pi/2, pitch = 0) at camera (0, 0, 0)
  // Camera basis: right=(0,0,1), up=(0,1,0), forward=(1,0,0) -> view_x=z, view_y=y, view_z=-x
  // f = 1/tan(35 deg) ~= 1.4281, aspect = 1280/720 = 1.7778, near=0.1, far=200
  let vp_off = 256
  for i = 0; i < 16; i = i + 1 {
    let _ = arena.write_f32(vp_off + i * 4, (0.0 : Float))
  }
  // col0 (x): clip_z = -x * (f+n)/(f-n) -> ~1.001*x, clip_w = x
  let _ = arena.write_f32(vp_off + 2 * 4, (1.001 : Float))
  let _ = arena.write_f32(vp_off + 3 * 4, (1.0 : Float))
  // col1 (y): clip_y = f * y
  let _ = arena.write_f32(vp_off + 5 * 4, (1.4281 : Float))
  // col2 (z): clip_x = (f / aspect) * z
  let _ = arena.write_f32(vp_off + 8 * 4, (0.8033 : Float))
  // col3 (1): clip_z = -2*f*n/(f-n) ~= -0.2001
  let _ = arena.write_f32(vp_off + 14 * 4, (-0.2001 : Float))

  // At t=0, solar orb sits directly in front at (+1.908, -0.10, 0.0)
  let (solar_b, lunar_b) = renderer.project_moonglow_screen_bounds(
    vp_off, 0.0, 0.0, 0.0, 0.0, 1280, 720,
  )
  assert_eq(solar_b.visible, true)
  assert_eq(lunar_b.visible, false)
  assert_true(solar_b.radius_px >= 14.0 && solar_b.radius_px <= 80.0)
  // Eye-level y framing: vertically centered near 360px (well clear of top HUD and bottom hotbar)
  let mid_y = 0.5 * (solar_b.min_y + solar_b.max_y)
  assert_true(mid_y > 220.0 && mid_y < 520.0)

  // 2. Verify articulated creature joint poses genuinely animate across phases for all 4 species
  // MoonSheep (kind=1): diagonal legs swing opposite & body bobs
  let (_, _, _, fl_a, _, _, _, _, _) = compute_creature_node_pose(1, "MoonSheep_leg_fl", 4, 0.0, 1.0)
  let (_, _, _, fl_b, _, _, _, _, _) = compute_creature_node_pose(1, "MoonSheep_leg_fl", 4, 1.57, 1.0)
  let (_, _, _, fr_b, _, _, _, _, _) = compute_creature_node_pose(1, "MoonSheep_leg_fr", 5, 1.57, 1.0)
  let (_, body_y_b, _, _, _, _, _, _, _) = compute_creature_node_pose(1, "MoonSheep_body", 1, 1.57, 1.0)
  assert_true((fl_b - fl_a).abs() > 0.5)
  assert_true((fl_b + fr_b).abs() < 1.0e-6)
  assert_true(body_y_b > 0.03)

  // StarStalker (kind=3): bipedal legs & counter-swinging arms
  let (_, _, _, sl_leg, _, _, _, _, _) = compute_creature_node_pose(3, "StarStalker_leg_l", 0, 1.57, 1.0)
  let (_, _, _, sl_arm, _, _, _, _, _) = compute_creature_node_pose(3, "StarStalker_arm_l", 2, 1.57, 1.0)
  assert_true(sl_leg > 0.6 && sl_arm < -0.5)

  // moonwisp (kind=0): helical hover + spinning/tilting ring
  let (_, wh_0, _, _, _, _, _, _, _) = compute_creature_node_pose(0, "moonwisp_core", 0, 0.0, 0.5)
  let (_, wh_1, _, wrx_1, wry_1, _, _, _, _) = compute_creature_node_pose(0, "moonwisp_ring", 1, 1.57, 0.5)
  assert_true((wh_1 - wh_0).abs() > 0.15)
  assert_true(wrx_1 > 0.5 && wry_1 > 2.0)

  // UmbraSlime (kind=2): hop arc + volume-preserving squash-and-stretch (sxz^2 * sy == 1)
  let (_, slime_hop, _, _, _, _, sxz, sy, _) = compute_creature_node_pose(2, "UmbraSlime", 0, 1.57, 1.0)
  assert_true(slime_hop > 0.3)
  assert_true((sy - 1.0).abs() > 0.15)
  assert_true((sxz * sxz * sy - 1.0).abs() < 1.0e-6)

  // 3. Verify zero-alloc live mob pool submission & capacity cap
  renderer.begin_live_mobs()
  assert_eq(renderer.push_live_mob(1, 56.0, 20.0, 60.0, 0.5, 1.2, 0.0, 1.5), true)
  assert_eq(renderer.push_live_mob(3, 52.0, 20.0, 62.0, 1.1, 0.8, 0.3, 2.4), true)
  assert_eq(renderer.live_mob_count(), 2)
  arena.dispose()
}

///|
test "SC3-VIS-001/002/007/010 live atlas reflection and QA-only mutant fault bitmask" {
  let arena = match @arena.StagingArena::init(capacity_bytes=1048576) {
    Ok(a) => a
    Err(_) => abort("arena init failed")
  }
  let mock = @webgl2.MockWebGL2::new()
  let renderer = match RendererV3::init(mock, arena, 1280, 720) {
    Ok(r) => r
    Err(_) => abort("RendererV3::init failed")
  }
  // Headless port has no active browser GL context -> live reflection returns false (never hardcoded true!)
  let headless = @webgl2.BrowserWebGL2Port::new_headless(arena)
  assert_eq(renderer.packed_shader_uses_atlas(headless), false)
  assert_eq(renderer.packed_shader_atlas_bound(), false)
  assert_eq(renderer.shrine_beacon_enabled(), true)
  assert_eq(renderer.qa_fault_mask(), 0)

  // Verify named and bitmask QA fault toggling & reset
  assert_eq(
    renderer.set_qa_fault("unbind_packed_atlas", true),
    QA_FAULT_UNBIND_PACKED_ATLAS,
  )
  assert_eq(renderer.packed_shader_atlas_bound(), false)
  assert_eq(
    renderer.set_qa_fault("disable_shrine_beacon", true),
    QA_FAULT_UNBIND_PACKED_ATLAS | QA_FAULT_DISABLE_SHRINE_BEACON,
  )
  assert_eq(renderer.shrine_beacon_enabled(), false)
  assert_eq(
    renderer.set_qa_fault("clamp_horizon_void", true),
    QA_FAULT_UNBIND_PACKED_ATLAS |
    QA_FAULT_DISABLE_SHRINE_BEACON |
    QA_FAULT_CLAMP_HORIZON_VOID,
  )
  assert_eq(
    renderer.set_qa_fault("solid_cube_flora", true),
    QA_FAULT_UNBIND_PACKED_ATLAS |
    QA_FAULT_DISABLE_SHRINE_BEACON |
    QA_FAULT_CLAMP_HORIZON_VOID |
    QA_FAULT_SOLID_CUBE_FLORA,
  )
  assert_eq(renderer.set_qa_fault("reset", true), 0)
  assert_eq(renderer.shrine_beacon_enabled(), true)
  assert_eq(renderer.set_qa_fault_mask(0xFF), 15)
  assert_eq(renderer.set_qa_fault_mask(0), 0)

  // Verify shaders expose QA mutant branches & soft lighting clamp without disturbing normal paths
  assert_true(packed_terrain_v3_fs().contains("qaNoBeacon"))
  assert_true(packed_terrain_v3_fs().contains("vec3(1.0)"))
  assert_true(chunk_cutout_flora_v3_fs().contains("qaSolidFlora"))

  // Verify smooth slow Moonglow follow glide (first-frame snap, <= 1.35*dt glide, >16m teleport snap)
  let (f0x, f0y, f0z) = renderer.step_moonglow_follow(1.0, 56.0, 24.0, 56.0)
  assert_eq(f0x, 56.0)
  assert_eq(f0y, 24.0)
  assert_eq(f0z, 56.0)
  let (f1x, _, _) = renderer.step_moonglow_follow(1.2, 66.0, 24.0, 56.0)
  let moved = f1x - 56.0
  assert_true(moved > 0.05 && moved <= 1.35 * 0.2 + 1.0e-6)
  // Teleport (>16m) snaps cleanly to new camera position
  let (f2x, f2y, f2z) = renderer.step_moonglow_follow(1.3, 120.0, 30.0, 120.0)
  assert_eq(f2x, 120.0)
  assert_eq(f2y, 30.0)
  assert_eq(f2z, 120.0)
  arena.dispose()
}

///|
test "Twin Moonglow particle tails: renderer-owned pool follows the orbs, stays finite, and clears on teleport" {
  let arena = match @arena.StagingArena::init(capacity_bytes=1048576) {
    Ok(a) => a
    Err(_) => abort("arena init failed")
  }
  let mock = @webgl2.MockWebGL2::new()
  let renderer = match RendererV3::init(mock, arena, 1280, 720) {
    Ok(r) => r
    Err(_) => abort("RendererV3::init failed")
  }
  let tail = renderer.moonglow_tail
  assert_eq(tail.count(), @render_particles.MOONGLOW_TAIL_TOTAL)
  assert_eq(tail.active_count(), 0)
  // Same sequence as render_live_v3_scene: follow anchor, orbit offsets, tail step.
  let mut t = 0.0
  let mut solar_x = 0.0
  let mut solar_y = 0.0
  let mut solar_z = 0.0
  for frame = 0; frame < 600; frame = frame + 1 {
    t = t + 1.0 / 60.0
    let cam_x = 56.0 + t * 2.0
    let (fx, fy, fz) = renderer.step_moonglow_follow(t, cam_x, 24.0, 56.0)
    let ((sx, sy, sz), (lx, ly, lz)) = @render_particles.moonglow_orbit(t)
    solar_x = fx + sx * MOONGLOW_SCENIC_ORBIT_SCALE
    solar_y = fy + MOONGLOW_SCENIC_Y_OFFSET + sy * MOONGLOW_SCENIC_Y_BOB_SCALE
    solar_z = fz + sz * MOONGLOW_SCENIC_ORBIT_SCALE
    tail.step(
      t,
      solar_x,
      solar_y,
      solar_z,
      fx + lx * MOONGLOW_SCENIC_ORBIT_SCALE,
      fy + MOONGLOW_SCENIC_Y_OFFSET + ly * MOONGLOW_SCENIC_Y_BOB_SCALE,
      fz + lz * MOONGLOW_SCENIC_ORBIT_SCALE,
    )
  }
  assert_true(tail.active_count() > 36)
  assert_true(tail.wake_length(0) > 0.5 && tail.wake_length(1) > 0.5)
  // Every live particle stays within 6 m of its orb: no streak across the world.
  for i = 0; i < @render_particles.MOONGLOW_TAIL_PER_ORB; i = i + 1 {
    if tail.a(i) > 0.0 {
      let dx = tail.x(i) - solar_x
      let dy = tail.y(i) - solar_y
      let dz = tail.z(i) - solar_z
      let d2 = dx * dx + dy * dy + dz * dz
      assert_true(d2 == d2 && d2 < 36.0)
      assert_true(tail.a(i) <= 1.0 && tail.scale(i) <= 0.36 + 1.0e-9)
    }
  }
  // All 9 Solar plume segments are out, and the first one starts next to the orb.
  for j = 0; j < @render_particles.MOONGLOW_TAIL_PLUMES; j = j + 1 {
    assert_true(tail.a(j) > 0.0)
  }
  let hx = tail.x(0) - solar_x
  let hy = tail.y(0) - solar_y
  let hz = tail.z(0) - solar_z
  let hd = (hx * hx + hy * hy + hz * hz).sqrt()
  assert_true(hd > 0.15 && hd < 0.40)
  // The model matrix the renderer builds from the pool's pitch/yaw/roll turns the plume's
  // local +Z (its head) toward the orb, whatever the roll is.
  write_trs_yxz_mat4_to_arena(
    arena,
    MODEL_MAT4_ARENA_OFF,
    tail.x(0),
    tail.y(0),
    tail.z(0),
    tail.pitch(0),
    tail.yaw(0),
    tail.roll(0),
    1.0,
  )
  let zx = arena.read_f32(MODEL_MAT4_ARENA_OFF + 32).unwrap().to_double()
  let zy = arena.read_f32(MODEL_MAT4_ARENA_OFF + 36).unwrap().to_double()
  let zz = arena.read_f32(MODEL_MAT4_ARENA_OFF + 40).unwrap().to_double()
  assert_true((zx * -hx + zy * -hy + zz * -hz) / hd > 0.9)
  // Positive control: a 300 m teleport of the camera snaps the follow anchor and clears both tails.
  t = t + 1.0 / 60.0
  let (fx, fy, fz) = renderer.step_moonglow_follow(t, 400.0, 24.0, 400.0)
  let ((sx, sy, sz), (lx, ly, lz)) = @render_particles.moonglow_orbit(t)
  tail.step(
    t,
    fx + sx * MOONGLOW_SCENIC_ORBIT_SCALE,
    fy + MOONGLOW_SCENIC_Y_OFFSET + sy * MOONGLOW_SCENIC_Y_BOB_SCALE,
    fz + sz * MOONGLOW_SCENIC_ORBIT_SCALE,
    fx + lx * MOONGLOW_SCENIC_ORBIT_SCALE,
    fy + MOONGLOW_SCENIC_Y_OFFSET + ly * MOONGLOW_SCENIC_Y_BOB_SCALE,
    fz + lz * MOONGLOW_SCENIC_ORBIT_SCALE,
  )
  assert_eq(tail.reset_count(), 2)
  assert_eq(tail.active_count(), 0)
  // The orb screen-bounds projection is independent of the tail.
  let vp_off = 256
  for i = 0; i < 16; i = i + 1 {
    let _ = arena.write_f32(vp_off + i * 4, (0.0 : Float))
  }
  let (sb, _) = renderer.project_moonglow_screen_bounds(
    vp_off, 0.0, 400.0, 24.0, 400.0, 1280, 720,
  )
  assert_true(sb.radius_px == sb.radius_px)
  arena.dispose()
}
