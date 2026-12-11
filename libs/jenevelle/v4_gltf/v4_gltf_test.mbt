///|
/// Comprehensive blackbox acceptance & negative-control/mutant test suite for
/// Jenevelle v4 runtime GLB 2.0 admission (`SWB4-041`..`SWB4-048`).
/// Runs identically on `js`, `native`, and `wasm-gc` targets.

///|
fn t_write_u16_le(dst : FixedArray[Byte], off : Int, v : Int) -> Unit {
  dst[off] = (v & 0xFF).to_byte()
  dst[off + 1] = ((v >> 8) & 0xFF).to_byte()
}

///|
fn t_write_u32_le(dst : FixedArray[Byte], off : Int, v : UInt) -> Unit {
  dst[off] = (v & 0xFFU).to_byte()
  dst[off + 1] = ((v >> 8) & 0xFFU).to_byte()
  dst[off + 2] = ((v >> 16) & 0xFFU).to_byte()
  dst[off + 3] = ((v >> 24) & 0xFFU).to_byte()
}

///|
fn t_write_f32_le(dst : FixedArray[Byte], off : Int, f : Float) -> Unit {
  t_write_u32_le(dst, off, f.reinterpret_as_uint())
}

///|
fn t_approx(a : Float, b : Float, eps? : Double = 0.001) -> Bool {
  let d = a.to_double() - b.to_double()
  let ad = if d < 0.0 { -d } else { d }
  ad <= eps
}

///|
fn t_pack_glb(
  json_raw : String,
  bin_raw : Bytes?,
  json_pad_byte? : Byte = b' ',
  bin_pad_byte? : Byte = b'\x00',
  magic? : UInt = @v4_gltf.V4_GLB_MAGIC,
  version? : UInt = @v4_gltf.V4_GLB_VERSION,
  override_declared_len? : UInt? = None,
) -> Bytes {
  let json_bytes = @utf8.encode(json_raw)
  let jpad = (4 - json_bytes.length() % 4) % 4
  let json_chunk_len = json_bytes.length() + jpad
  let (has_bin, bin_bytes, bpad, bin_chunk_len) = match bin_raw {
    Some(b) => {
      let bp = (4 - b.length() % 4) % 4
      (true, b, bp, b.length() + bp)
    }
    None => (false, Bytes::from_array([]), 0, 0)
  }
  let total_len = 12 +
    8 +
    json_chunk_len +
    (if has_bin { 8 + bin_chunk_len } else { 0 })
  let out = FixedArray::make(total_len, b'\x00')
  t_write_u32_le(out, 0, magic)
  t_write_u32_le(out, 4, version)
  let decl_u = match override_declared_len {
    Some(u) => u
    None => total_len.reinterpret_as_uint()
  }
  t_write_u32_le(out, 8, decl_u)
  t_write_u32_le(out, 12, json_chunk_len.reinterpret_as_uint())
  t_write_u32_le(out, 16, @v4_gltf.V4_GLB_CHUNK_JSON)
  for i = 0; i < json_bytes.length(); i = i + 1 {
    out[20 + i] = json_bytes[i]
  }
  for i = 0; i < jpad; i = i + 1 {
    out[20 + json_bytes.length() + i] = json_pad_byte
  }
  if has_bin {
    let boff = 20 + json_chunk_len
    t_write_u32_le(out, boff, bin_chunk_len.reinterpret_as_uint())
    t_write_u32_le(out, boff + 4, @v4_gltf.V4_GLB_CHUNK_BIN)
    for i = 0; i < bin_bytes.length(); i = i + 1 {
      out[boff + 8 + i] = bin_bytes[i]
    }
    for i = 0; i < bpad; i = i + 1 {
      out[boff + 8 + bin_bytes.length() + i] = bin_pad_byte
    }
  }
  Bytes::from_array(out)
}

///|
/// Builds a minimal valid indexed core GLB 2.0 triangle fixture with optional
/// required extensions or mutations.
fn t_make_simple_triangle_glb(
  extensions_req_json? : String = "",
  bin_pad_byte? : Byte = b'\x00',
  json_pad_byte? : Byte = b' ',
  pos0_x? : Float = 0.0,
) -> Bytes {
  // 3 vertices: POS (36B) + NORM (36B) + INDICES u16 (6B) = 78B (2 bytes BIN padding!)
  let bin = FixedArray::make(78, b'\x00')
  // Positions
  t_write_f32_le(bin, 0, pos0_x)
  t_write_f32_le(bin, 4, 0.0)
  t_write_f32_le(bin, 8, 0.0)
  t_write_f32_le(bin, 12, 1.0)
  t_write_f32_le(bin, 16, 0.0)
  t_write_f32_le(bin, 20, 0.0)
  t_write_f32_le(bin, 24, 0.0)
  t_write_f32_le(bin, 28, 1.0)
  t_write_f32_le(bin, 32, 0.0)
  // Normals (0, 0, 1)
  for v = 0; v < 3; v = v + 1 {
    t_write_f32_le(bin, 36 + v * 12, 0.0)
    t_write_f32_le(bin, 36 + v * 12 + 4, 0.0)
    t_write_f32_le(bin, 36 + v * 12 + 8, 1.0)
  }
  // Indices (0, 1, 2)
  t_write_u16_le(bin, 72, 0)
  t_write_u16_le(bin, 74, 1)
  t_write_u16_le(bin, 76, 2)

  let ext_field = if extensions_req_json.is_empty() {
    ""
  } else {
    "\"extensionsRequired\":\{extensions_req_json},\"extensionsUsed\":\{extensions_req_json},"
  }
  let json_raw = "{\"asset\":{\"version\":\"2.0\"},\{ext_field}\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"name\":\"tri_node\",\"mesh\":0,\"translation\":[0,0,0]}],\"meshes\":[{\"name\":\"tri_mesh\",\"primitives\":[{\"attributes\":{\"POSITION\":0,\"NORMAL\":1},\"indices\":2}]}],\"buffers\":[{\"byteLength\":78}],\"bufferViews\":[{\"buffer\":0,\"byteOffset\":0,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":36,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":72,\"byteLength\":6}],\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":1,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":2,\"componentType\":5123,\"count\":3,\"type\":\"SCALAR\"}]}"
  t_pack_glb(
    json_raw,
    Some(Bytes::from_array(bin)),
    json_pad_byte~,
    bin_pad_byte~,
  )
}

///|
/// Builds a rich self-contained skinned GLB 2.0 fixture exercising:
/// - Indexed triangle mesh (3 verts) with POSITION, NORMAL, TEXCOORD_0, COLOR_0
/// - Core 4-influence JOINTS_0 (u16) + WEIGHTS_0 (f32, slightly off 1.0 within tolerance)
/// - 2 Morph targets (POSITION + NORMAL deltas) + default weights
/// - 4-node hierarchy: root_rig(0) -> joint_hip(1) -> joint_spine(2), plus skinned_mesh(3)
/// - 1 Skin with 2 joints and 2 MAT4 inverseBindMatrices
/// - 2 Named animation clips ("walk_cycle" with LINEAR translation, STEP scale,
///   LINEAR rotation, CUBICSPLINE morph weights; and "idle_breath")
fn t_make_skinned_morph_anim_glb(
  joint_override_v0? : Int = 0,
  weight_sum_scale? : Float = 1.002,
  extra_joints1_attr? : Bool = false,
  ibm_count_override? : Int = 2,
  inject_cycle? : Bool = false,
  inject_node_matrix? : Bool = false,
  inject_nan_pos? : Bool = false,
) -> Bytes {
  // Binary layout:
  //   0..36:    POSITION (3 * VEC3 f32 = 36B)
  //  36..72:    NORMAL (3 * VEC3 f32 = 36B)
  //  72..96:    TEXCOORD_0 (3 * VEC2 f32 = 24B)
  //  96..144:   COLOR_0 (3 * VEC4 f32 = 48B)
  // 144..168:   JOINTS_0 (3 * VEC4 u16 = 24B)
  // 168..216:   WEIGHTS_0 (3 * VEC4 f32 = 48B)
  // 216..224:   INDICES (3 * SCALAR u16 = 6B, padded to 224)
  // 224..260:   MORPH0 POSITION (36B)
  // 260..296:   MORPH0 NORMAL (36B)
  // 296..332:   MORPH1 POSITION (36B)
  // 332..460:   IBM (2 * MAT4 f32 = 128B)
  // 460..468:   ANIM TIME (2 * SCALAR f32 = 8B: [0.0, 1.0])
  // 468..492:   ANIM TRANS LINEAR (2 * VEC3 f32 = 24B: (0,0,0) -> (2,4,6))
  // 492..516:   ANIM SCALE STEP (2 * VEC3 f32 = 24B: (1,1,1) -> (2,2,2))
  // 516..548:   ANIM ROT LINEAR (2 * VEC4 f32 = 32B: (0,0,0,1) -> (0,0.70710678,0,0.70710678))
  // 548..596:   ANIM WEIGHTS CUBICSPLINE (2 keys * 3 * 2 morphs = 12 SCALAR f32 = 48B)
  let bin = FixedArray::make(596, b'\x00')
  // Positions
  if inject_nan_pos {
    t_write_u32_le(bin, 0, 0x7FC00000U) // quiet NaN
  } else {
    t_write_f32_le(bin, 0, 0.0)
  }
  t_write_f32_le(bin, 4, 0.0)
  t_write_f32_le(bin, 8, 0.0)
  t_write_f32_le(bin, 12, 1.0)
  t_write_f32_le(bin, 16, 0.0)
  t_write_f32_le(bin, 20, 0.0)
  t_write_f32_le(bin, 24, 0.5)
  t_write_f32_le(bin, 28, 1.0)
  t_write_f32_le(bin, 32, 0.0)
  // Normals
  for v = 0; v < 3; v = v + 1 {
    t_write_f32_le(bin, 36 + v * 12, 0.0)
    t_write_f32_le(bin, 36 + v * 12 + 4, 0.0)
    t_write_f32_le(bin, 36 + v * 12 + 8, 1.0)
  }
  // Texcoords
  t_write_f32_le(bin, 72, 0.0)
  t_write_f32_le(bin, 76, 0.0)
  t_write_f32_le(bin, 80, 1.0)
  t_write_f32_le(bin, 84, 0.0)
  t_write_f32_le(bin, 88, 0.5)
  t_write_f32_le(bin, 92, 1.0)
  // Colors
  for v = 0; v < 3; v = v + 1 {
    t_write_f32_le(bin, 96 + v * 16, 0.25)
    t_write_f32_le(bin, 96 + v * 16 + 4, 0.5)
    t_write_f32_le(bin, 96 + v * 16 + 8, 0.75)
    t_write_f32_le(bin, 96 + v * 16 + 12, 1.0)
  }
  // JOINTS_0 (3 verts * 4 u16)
  // v0: [joint_override_v0, 1, 0, 0], v1: [0, 1, 0, 0], v2: [1, 0, 0, 0]
  t_write_u16_le(bin, 144, joint_override_v0)
  t_write_u16_le(bin, 146, 1)
  t_write_u16_le(bin, 148, 0)
  t_write_u16_le(bin, 150, 0)
  t_write_u16_le(bin, 152, 0)
  t_write_u16_le(bin, 154, 1)
  t_write_u16_le(bin, 156, 0)
  t_write_u16_le(bin, 158, 0)
  t_write_u16_le(bin, 160, 1)
  t_write_u16_le(bin, 162, 0)
  t_write_u16_le(bin, 164, 0)
  t_write_u16_le(bin, 166, 0)
  // WEIGHTS_0
  let w75 = Float::from_double(0.75 * weight_sum_scale.to_double())
  let w25 = Float::from_double(0.25 * weight_sum_scale.to_double())
  let w50 = Float::from_double(0.5 * weight_sum_scale.to_double())
  t_write_f32_le(bin, 168, w75)
  t_write_f32_le(bin, 172, w25)
  t_write_f32_le(bin, 176, 0.0)
  t_write_f32_le(bin, 180, 0.0)
  t_write_f32_le(bin, 184, w50)
  t_write_f32_le(bin, 188, w50)
  t_write_f32_le(bin, 192, 0.0)
  t_write_f32_le(bin, 196, 0.0)
  t_write_f32_le(bin, 200, w25)
  t_write_f32_le(bin, 204, w75)
  t_write_f32_le(bin, 208, 0.0)
  t_write_f32_le(bin, 212, 0.0)
  // Indices
  t_write_u16_le(bin, 216, 0)
  t_write_u16_le(bin, 218, 1)
  t_write_u16_le(bin, 220, 2)
  // Morph 0 position deltas (+0.1 y on all verts)
  for v = 0; v < 3; v = v + 1 {
    t_write_f32_le(bin, 224 + v * 12, 0.0)
    t_write_f32_le(bin, 224 + v * 12 + 4, 0.1)
    t_write_f32_le(bin, 224 + v * 12 + 8, 0.0)
  }
  // Morph 0 normal deltas (0)
  // Morph 1 position deltas (+0.2 z on all verts)
  for v = 0; v < 3; v = v + 1 {
    t_write_f32_le(bin, 296 + v * 12, 0.0)
    t_write_f32_le(bin, 296 + v * 12 + 4, 0.0)
    t_write_f32_le(bin, 296 + v * 12 + 8, 0.2)
  }
  // InverseBindMatrices (2 identity matrices, joint 1 has -1.0 y translation)
  for j = 0; j < 2; j = j + 1 {
    let base = 332 + j * 64
    t_write_f32_le(bin, base + 0, 1.0)
    t_write_f32_le(bin, base + 20, 1.0)
    t_write_f32_le(bin, base + 40, 1.0)
    t_write_f32_le(bin, base + 60, 1.0)
    if j == 1 {
      t_write_f32_le(bin, base + 52, -1.0)
    }
  }
  // Anim time: [0.0, 1.0]
  t_write_f32_le(bin, 460, 0.0)
  t_write_f32_le(bin, 464, 1.0)
  // Anim translation LINEAR: (0,0,0) -> (2,4,6)
  t_write_f32_le(bin, 468, 0.0)
  t_write_f32_le(bin, 472, 0.0)
  t_write_f32_le(bin, 476, 0.0)
  t_write_f32_le(bin, 480, 2.0)
  t_write_f32_le(bin, 484, 4.0)
  t_write_f32_le(bin, 488, 6.0)
  // Anim scale STEP: (1,1,1) -> (2,2,2)
  t_write_f32_le(bin, 492, 1.0)
  t_write_f32_le(bin, 496, 1.0)
  t_write_f32_le(bin, 500, 1.0)
  t_write_f32_le(bin, 504, 2.0)
  t_write_f32_le(bin, 508, 2.0)
  t_write_f32_le(bin, 512, 2.0)
  // Anim rotation LINEAR: identity -> 90 deg Y
  let s45 = Float::from_double(0.7071067811865476)
  t_write_f32_le(bin, 516, 0.0)
  t_write_f32_le(bin, 520, 0.0)
  t_write_f32_le(bin, 524, 0.0)
  t_write_f32_le(bin, 528, 1.0)
  t_write_f32_le(bin, 532, 0.0)
  t_write_f32_le(bin, 536, s45)
  t_write_f32_le(bin, 540, 0.0)
  t_write_f32_le(bin, 544, s45)
  // Anim weights CUBICSPLINE: key0 in=[0,0], val=[0,1], out=[0,0]; key1 in=[0,0], val=[1,0], out=[0,0]
  t_write_f32_le(bin, 548 + 2 * 4, 0.0) // key0 val[0]
  t_write_f32_le(bin, 548 + 3 * 4, 1.0) // key0 val[1]
  t_write_f32_le(bin, 548 + 8 * 4, 1.0) // key1 val[0]
  t_write_f32_le(bin, 548 + 9 * 4, 0.0) // key1 val[1]

  let extra_attr = if extra_joints1_attr {
    ",\"JOINTS_1\":4,\"WEIGHTS_1\":5"
  } else {
    ""
  }
  let node2_children = if inject_cycle { ",\"children\":[1]" } else { "" }
  let node0_trs = if inject_node_matrix {
    "\"matrix\":[1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,1]"
  } else {
    "\"translation\":[0,0,0],\"rotation\":[0,0,0,1],\"scale\":[1,1,1]"
  }

  let json_raw = "{\"asset\":{\"version\":\"2.0\"}," +
    "\"scenes\":[{\"nodes\":[0,3]}]," +
    "\"nodes\":[" +
    "{\"name\":\"root_rig\",\"children\":[1],\{node0_trs}}," +
    "{\"name\":\"joint_hip\",\"children\":[2],\"translation\":[0,0,0]}," +
    "{\"name\":\"joint_spine\",\"translation\":[0,1,0]\{node2_children}}," +
    "{\"name\":\"skinned_mesh\",\"mesh\":0,\"skin\":0,\"weights\":[0.25,0.5]}" +
    "]," +
    "\"skins\":[{\"name\":\"hero_skin\",\"skeleton\":1,\"joints\":[1,2],\"inverseBindMatrices\":10}]," +
    "\"meshes\":[{\"name\":\"hero_mesh\",\"weights\":[0.25,0.5],\"primitives\":[{" +
    "\"attributes\":{\"POSITION\":0,\"NORMAL\":1,\"TEXCOORD_0\":2,\"COLOR_0\":3,\"JOINTS_0\":4,\"WEIGHTS_0\":5\{extra_attr}}," +
    "\"indices\":6," +
    "\"targets\":[{\"POSITION\":7,\"NORMAL\":8},{\"POSITION\":9}]" +
    "}]}]," +
    "\"animations\":[" +
    "{\"name\":\"walk_cycle\",\"samplers\":[" +
    "{\"input\":11,\"output\":12,\"interpolation\":\"LINEAR\"}," +
    "{\"input\":11,\"output\":13,\"interpolation\":\"STEP\"}," +
    "{\"input\":11,\"output\":14,\"interpolation\":\"LINEAR\"}," +
    "{\"input\":11,\"output\":15,\"interpolation\":\"CUBICSPLINE\"}" +
    "],\"channels\":[" +
    "{\"sampler\":0,\"target\":{\"node\":1,\"path\":\"translation\"}}," +
    "{\"sampler\":1,\"target\":{\"node\":2,\"path\":\"scale\"}}," +
    "{\"sampler\":2,\"target\":{\"node\":2,\"path\":\"rotation\"}}," +
    "{\"sampler\":3,\"target\":{\"node\":3,\"path\":\"weights\"}}" +
    "]}," +
    "{\"name\":\"idle_breath\",\"samplers\":[{\"input\":11,\"output\":12,\"interpolation\":\"LINEAR\"}],\"channels\":[{\"sampler\":0,\"target\":{\"node\":1,\"path\":\"translation\"}}]}" +
    "]," +
    "\"buffers\":[{\"byteLength\":596}]," +
    "\"bufferViews\":[" +
    "{\"buffer\":0,\"byteOffset\":0,\"byteLength\":36}," +
    "{\"buffer\":0,\"byteOffset\":36,\"byteLength\":36}," +
    "{\"buffer\":0,\"byteOffset\":72,\"byteLength\":24}," +
    "{\"buffer\":0,\"byteOffset\":96,\"byteLength\":48}," +
    "{\"buffer\":0,\"byteOffset\":144,\"byteLength\":24}," +
    "{\"buffer\":0,\"byteOffset\":168,\"byteLength\":48}," +
    "{\"buffer\":0,\"byteOffset\":216,\"byteLength\":6}," +
    "{\"buffer\":0,\"byteOffset\":224,\"byteLength\":36}," +
    "{\"buffer\":0,\"byteOffset\":260,\"byteLength\":36}," +
    "{\"buffer\":0,\"byteOffset\":296,\"byteLength\":36}," +
    "{\"buffer\":0,\"byteOffset\":332,\"byteLength\":128}," +
    "{\"buffer\":0,\"byteOffset\":460,\"byteLength\":8}," +
    "{\"buffer\":0,\"byteOffset\":468,\"byteLength\":24}," +
    "{\"buffer\":0,\"byteOffset\":492,\"byteLength\":24}," +
    "{\"buffer\":0,\"byteOffset\":516,\"byteLength\":32}," +
    "{\"buffer\":0,\"byteOffset\":548,\"byteLength\":48}" +
    "]," +
    "\"accessors\":[" +
    "{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"}," +
    "{\"bufferView\":1,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"}," +
    "{\"bufferView\":2,\"componentType\":5126,\"count\":3,\"type\":\"VEC2\"}," +
    "{\"bufferView\":3,\"componentType\":5126,\"count\":3,\"type\":\"VEC4\"}," +
    "{\"bufferView\":4,\"componentType\":5123,\"count\":3,\"type\":\"VEC4\"}," +
    "{\"bufferView\":5,\"componentType\":5126,\"count\":3,\"type\":\"VEC4\"}," +
    "{\"bufferView\":6,\"componentType\":5123,\"count\":3,\"type\":\"SCALAR\"}," +
    "{\"bufferView\":7,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"}," +
    "{\"bufferView\":8,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"}," +
    "{\"bufferView\":9,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"}," +
    "{\"bufferView\":10,\"componentType\":5126,\"count\":\{ibm_count_override},\"type\":\"MAT4\"}," +
    "{\"bufferView\":11,\"componentType\":5126,\"count\":2,\"type\":\"SCALAR\"}," +
    "{\"bufferView\":12,\"componentType\":5126,\"count\":2,\"type\":\"VEC3\"}," +
    "{\"bufferView\":13,\"componentType\":5126,\"count\":2,\"type\":\"VEC3\"}," +
    "{\"bufferView\":14,\"componentType\":5126,\"count\":2,\"type\":\"VEC4\"}," +
    "{\"bufferView\":15,\"componentType\":5126,\"count\":12,\"type\":\"SCALAR\"}" +
    "]}"
  t_pack_glb(json_raw, Some(Bytes::from_array(bin)))
}

// =============================================================================
// SWB4-041: GLB envelope admission (Acceptance + Negative Controls)
// =============================================================================

///|
test "SWB4-041: acceptance bounded GLB 2.0 envelope admission" {
  let glb = t_make_simple_triangle_glb()
  let env = match @v4_gltf.parse_glb_envelope(glb) {
    Ok(e) => e
    Err(err) => fail("expected valid GLB envelope, got \{@v4_gltf.classify_refusal(err).reason}")
  }
  assert_eq(env.header.magic, @v4_gltf.V4_GLB_MAGIC)
  assert_eq(env.header.version, 2U)
  assert_eq(env.header.total_length, glb.length())
  assert_eq(env.json_offset, 20)
  assert_eq(env.has_bin, true)
  assert_eq(env.bin_length, 80) // 78 bytes + 2 bytes 0x00 pad
  assert_eq(env.chunk_count, 2)
  assert_true(@v4_gltf.validate_bin_chunk_padding(glb, env, 78) is Ok(_))

  // JSON-only valid GLB envelope (optional BIN omitted)
  let json_only = t_pack_glb("{\"asset\":{\"version\":\"2.0\"}}", None)
  let env2 = match @v4_gltf.parse_glb_envelope(json_only) {
    Ok(e) => e
    Err(err) => fail("expected valid JSON-only GLB envelope, got \{@v4_gltf.classify_refusal(err).reason}")
  }
  assert_eq(env2.has_bin, false)
  assert_eq(env2.chunk_count, 1)

  // Normalized manifest agrees with fixture
  let asset = match @v4_gltf.decode_glb_asset(glb) {
    Ok(a) => a
    Err(err) => fail("expected decode success, got \{@v4_gltf.classify_refusal(err).reason}")
  }
  assert_eq(asset.nodes.length(), 1)
  assert_eq(asset.nodes[0].name, "tri_node")
  assert_eq(asset.total_vertices, 3)
  assert_eq(asset.total_triangles, 1)
}

///|
test "SWB4-041: negative control truncated, bad magic, wrong version, duplicate JSON, bad chunk order, invalid padding" {
  // 1. Truncated header
  let short_hdr = Bytes::from_array([b'g', b'l', b'T', b'F', b'\x02', b'\x00'])
  assert_true(
    @v4_gltf.parse_glb_envelope(short_hdr) is Err(@v4_gltf.TruncatedHeader(6)),
  )

  // 2. Bad magic
  let bad_magic = t_pack_glb("{\"asset\":{\"version\":\"2.0\"}}", None, magic=0xDEADBEEFU)
  assert_true(
    @v4_gltf.parse_glb_envelope(bad_magic) is Err(@v4_gltf.BadMagic(0xDEADBEEFU)),
  )

  // 3. Unsupported version (v1 and v3)
  let v1_glb = t_pack_glb("{\"asset\":{\"version\":\"2.0\"}}", None, version=1U)
  assert_true(
    @v4_gltf.parse_glb_envelope(v1_glb) is Err(@v4_gltf.UnsupportedVersion(1U)),
  )
  let v3_glb = t_pack_glb("{\"asset\":{\"version\":\"2.0\"}}", None, version=3U)
  assert_true(
    @v4_gltf.parse_glb_envelope(v3_glb) is Err(@v4_gltf.UnsupportedVersion(3U)),
  )

  // 4. Declared length mismatch (1 GiB lie refused BEFORE allocation)
  let lie_len = t_pack_glb(
    "{\"asset\":{\"version\":\"2.0\"}}",
    None,
    override_declared_len=Some(0x40000000U),
  )
  assert_true(
    @v4_gltf.parse_glb_envelope(lie_len) is Err(@v4_gltf.LengthMismatch(..)),
  )

  // 5. Truncated payload (declared matches? no, chunk length exceeds actual buffer)
  let valid = t_make_simple_triangle_glb()
  let trunc = valid[0:valid.length() - 8].to_owned()
  assert_true(
    @v4_gltf.parse_glb_envelope(trunc) is Err(@v4_gltf.LengthMismatch(..)),
  )

  // 6. Duplicate JSON chunk (exact 2 chunks both JSON)
  let jtxt = @utf8.encode("{\"asset\":{\"version\":\"2.0\"}}") // 27B -> pad 1 -> 28B
  let dup_total = 12 + (8 + 28) * 2
  let dup_arr = FixedArray::make(dup_total, b' ')
  t_write_u32_le(dup_arr, 0, @v4_gltf.V4_GLB_MAGIC)
  t_write_u32_le(dup_arr, 4, 2U)
  t_write_u32_le(dup_arr, 8, dup_total.reinterpret_as_uint())
  for c = 0; c < 2; c = c + 1 {
    let base = 12 + c * 36
    t_write_u32_le(dup_arr, base, 28U)
    t_write_u32_le(dup_arr, base + 4, @v4_gltf.V4_GLB_CHUNK_JSON)
    for i = 0; i < jtxt.length(); i = i + 1 {
      dup_arr[base + 8 + i] = jtxt[i]
    }
  }
  assert_true(
    @v4_gltf.parse_glb_envelope(Bytes::from_array(dup_arr))
    is Err(@v4_gltf.DuplicateChunk("JSON")),
  )

  // 7. Bad chunk order (BIN chunk at index 0)
  let bad_ord = FixedArray::make(24, b'\x00')
  t_write_u32_le(bad_ord, 0, @v4_gltf.V4_GLB_MAGIC)
  t_write_u32_le(bad_ord, 4, 2U)
  t_write_u32_le(bad_ord, 8, 24U)
  t_write_u32_le(bad_ord, 12, 4U)
  t_write_u32_le(bad_ord, 16, @v4_gltf.V4_GLB_CHUNK_BIN)
  assert_true(
    @v4_gltf.parse_glb_envelope(Bytes::from_array(bad_ord))
    is Err(@v4_gltf.BadChunkOrder(_)),
  )

  // 8. Unaligned chunk length (chunk_len = 27)
  let unaligned = FixedArray::make(48, b' ')
  t_write_u32_le(unaligned, 0, @v4_gltf.V4_GLB_MAGIC)
  t_write_u32_le(unaligned, 4, 2U)
  t_write_u32_le(unaligned, 8, 48U)
  t_write_u32_le(unaligned, 12, 27U)
  t_write_u32_le(unaligned, 16, @v4_gltf.V4_GLB_CHUNK_JSON)
  assert_true(
    @v4_gltf.parse_glb_envelope(Bytes::from_array(unaligned))
    is Err(@v4_gltf.BadAlignment(27)),
  )

  // 9. Invalid JSON padding (0x00 instead of 0x20)
  let bad_json_pad = t_pack_glb(
    "{\"asset\":{\"version\":\"2.0\"}}", // 27B -> 1 pad byte
    None,
    json_pad_byte=b'\x00',
  )
  assert_true(
    @v4_gltf.parse_glb_envelope(bad_json_pad) is Err(@v4_gltf.InvalidPadding(_)),
  )

  // 10. Invalid BIN padding (0xFF instead of 0x00)
  let bad_bin_pad = t_make_simple_triangle_glb(bin_pad_byte=b'\xFF')
  assert_true(
    @v4_gltf.decode_glb_asset(bad_bin_pad) is Err(@v4_gltf.InvalidPadding(_)),
  )
}

// =============================================================================
// SWB4-042: Overflow-safe accessor & bufferView bounds (+1 overflow mutant)
// =============================================================================

///|
test "SWB4-042: acceptance interleaved aligned exact-fit accessor bounds and N04 pure arithmetic kernels" {
  // Exact-fit interleaved bufferView:
  // view_len = 64, acc_offset = 4, count = 3, VEC3:f32 (elem_size = 12), byte_stride = 24.
  // Final element occupies [4 + 2*24, 4 + 2*24 + 12) = [52, 64) == view_len!
  assert_true(@v4_gltf.v4_accessor_span_fits(64, 4, 3, 4, 3, 24))
  assert_true(@v4_gltf.v4_glb_header_valid(@v4_gltf.V4_GLB_MAGIC, 2U, 64, 64))
  assert_true(@v4_gltf.v4_glb_chunk_fits(64, 12, 44))
  assert_true(@v4_gltf.v4_bin_padding_valid(78, 80))
  assert_true(@v4_gltf.v4_buffer_view_fits(80, 16, 64))
  assert_eq(@v4_gltf.v4_accessor_elem_size(4, 3), 12)
  assert_eq(@v4_gltf.v4_accessor_elem_size(4, 16), 64)
  assert_eq(@v4_gltf.v4_accessor_element_offset(0, 4, 2, 24, 64, 12), 52)
  assert_true(@v4_gltf.v4_meshopt_decompressed_len_valid(3, 12, 36, 1024))
  assert_true(@v4_gltf.v4_staging_slice_fits(4096, 256, 512, 4))
  assert_true(@v4_gltf.v4_worker_ticket_matches(1, 2, 1, 2))
  assert_eq(@v4_gltf.v4_worker_slot_admit(0), (true, 1))

  // Decode actual interleaved exact-fit bufferView samples
  let raw = FixedArray::make(64, b'\x00')
  // elem 0 at offset 4: (1.0, 2.0, 3.0)
  t_write_f32_le(raw, 4, 1.0)
  t_write_f32_le(raw, 8, 2.0)
  t_write_f32_le(raw, 12, 3.0)
  // elem 1 at offset 28: (4.0, 5.0, 6.0)
  t_write_f32_le(raw, 28, 4.0)
  t_write_f32_le(raw, 32, 5.0)
  t_write_f32_le(raw, 36, 6.0)
  // elem 2 at offset 52..64 (exact end): (7.0, 8.0, 9.0)
  t_write_f32_le(raw, 52, 7.0)
  t_write_f32_le(raw, 56, 8.0)
  t_write_f32_le(raw, 60, 9.0)

  let bvs : Array[@v4_gltf.V4BufferView] = [
    {
      buffer_index: 0,
      byte_offset: 0,
      byte_length: 64,
      byte_stride: 24,
      decoded_bytes: None,
    },
  ]
  let acc : @v4_gltf.V4Accessor = {
    buffer_view: 0,
    byte_offset: 4,
    component_type: 5126,
    component_size: 4,
    component_count: 3,
    count: 3,
    normalized: false,
    ty: "VEC3",
  }
  let samples = match
    @v4_gltf.decode_f32_accessor_samples(
      Bytes::from_array(raw),
      0,
      64,
      bvs,
      acc,
      "VEC3",
      "interleaved_pos",
    ) {
    Ok(s) => s
    Err(e) => fail("expected exact-fit interleaved decode, got \{@v4_gltf.classify_refusal(e).reason}")
  }
  assert_eq(samples.length(), 9)
  assert_true(t_approx(samples[0], 1.0))
  assert_true(t_approx(samples[4], 5.0))
  assert_true(t_approx(samples[8], 9.0))
}

///|
test "SWB4-042: negative control +1 element overflow mutant, stride overrun, and Int32 multiplication/addition overflow" {
  // 1. +1 element overflow mutant on exact-fit fixture (count 3 -> 4!)
  assert_false(@v4_gltf.v4_accessor_span_fits(64, 4, 4, 4, 3, 24))
  // -1 byte bufferView mutant (64 -> 63)
  assert_false(@v4_gltf.v4_accessor_span_fits(63, 4, 3, 4, 3, 24))
  // Out-of-bounds element offset returns -1
  assert_eq(@v4_gltf.v4_accessor_element_offset(0, 4, 3, 24, 64, 12), -1)

  let raw = Bytes::from_array(FixedArray::make(64, b'\x00'))
  let bvs : Array[@v4_gltf.V4BufferView] = [
    {
      buffer_index: 0,
      byte_offset: 0,
      byte_length: 64,
      byte_stride: 24,
      decoded_bytes: None,
    },
  ]
  let mutant_plus_one : @v4_gltf.V4Accessor = {
    buffer_view: 0,
    byte_offset: 4,
    component_type: 5126,
    component_size: 4,
    component_count: 3,
    count: 4, // +1 element exceeds 64B view!
    normalized: false,
    ty: "VEC3",
  }
  assert_true(
    @v4_gltf.decode_f32_accessor_samples(
      raw, 0, 64, bvs, mutant_plus_one, "VEC3", "plus1_mutant",
    )
    is Err(@v4_gltf.ArithmeticOverflow(_)),
  )

  // 2. Extreme Int32 multiplication overflow mutant (count = 2147483647, stride = 24)
  assert_false(@v4_gltf.v4_accessor_span_fits(64, 0, 2147483647, 4, 3, 24))
  let mul_overflow_acc : @v4_gltf.V4Accessor = {
    buffer_view: 0,
    byte_offset: 0,
    component_type: 5126,
    component_size: 4,
    component_count: 3,
    count: 2147483647,
    normalized: false,
    ty: "VEC3",
  }
  assert_true(
    @v4_gltf.validate_accessor(mul_overflow_acc, bvs)
    is Err(@v4_gltf.ArithmeticOverflow(_)),
  )

  // 3. Extreme Int32 addition overflow mutant on bufferView and accessor offset
  assert_false(@v4_gltf.v4_buffer_view_fits(100, 2147483640, 16))
  assert_false(@v4_gltf.v4_accessor_span_fits(2147483647, 2147483644, 1, 4, 3, 0))
  assert_false(@v4_gltf.v4_glb_chunk_fits(100, 20, 2147483640))
  assert_false(@v4_gltf.v4_staging_slice_fits(1024, 2147483644, 16, 4))

  // 4. Misaligned accessor offset (byte_offset = 2 for f32)
  let misaligned_acc : @v4_gltf.V4Accessor = {
    buffer_view: 0,
    byte_offset: 2,
    component_type: 5126,
    component_size: 4,
    component_count: 3,
    count: 1,
    normalized: false,
    ty: "VEC3",
  }
  assert_true(
    @v4_gltf.validate_accessor(misaligned_acc, bvs)
    is Err(@v4_gltf.BadAccessorAlignment(_)),
  )

  // 5. Invalid byteStride (< elem_size)
  let bad_stride_bvs : Array[@v4_gltf.V4BufferView] = [
    {
      buffer_index: 0,
      byte_offset: 0,
      byte_length: 64,
      byte_stride: 8,
      decoded_bytes: None,
    },
  ]
  let small_stride_acc : @v4_gltf.V4Accessor = {
    buffer_view: 0,
    byte_offset: 0,
    component_type: 5126,
    component_size: 4,
    component_count: 3,
    count: 2,
    normalized: false,
    ty: "VEC3",
  }
  assert_true(
    @v4_gltf.validate_accessor(small_stride_acc, bad_stride_bvs)
    is Err(@v4_gltf.BadAccessorAlignment(_)),
  )
}

// =============================================================================
// SWB4-043: Core skinned asset profile (Acceptance + Negative Controls)
// =============================================================================

///|
test "SWB4-043: acceptance core skinned GLB with TRS, 4 influences, morph targets, and STEP/LINEAR/CUBICSPLINE sampling oracle" {
  let glb = t_make_skinned_morph_anim_glb()
  let asset = match @v4_gltf.decode_glb_asset(glb) {
    Ok(a) => a
    Err(e) => fail("expected core skinned GLB admission, got \{@v4_gltf.classify_refusal(e).reason}")
  }
  assert_eq(asset.nodes.length(), 4)
  assert_eq(asset.topological_order, [0, 3, 1, 2])
  assert_eq(asset.nodes[1].parent, 0)
  assert_eq(asset.nodes[2].parent, 1)
  assert_eq(asset.skins.length(), 1)
  assert_eq(asset.skins[0].joints, [1, 2])
  assert_eq(asset.skins[0].inverse_bind_matrices.length(), 32)
  assert_eq(asset.meshes.length(), 1)
  let prim = asset.meshes[0].primitives[0]
  assert_eq(prim.is_skinned, true)
  assert_eq(prim.indices, [0, 1, 2])
  assert_eq(prim.morph_targets.length(), 2)
  // Verify skin weights were normalized to sum == 1.0
  let wsum0 = prim.weights[0].to_double() +
    prim.weights[1].to_double() +
    prim.weights[2].to_double() +
    prim.weights[3].to_double()
  assert_true(t_approx(Float::from_double(wsum0), 1.0, eps=0.0001))
  assert_true(t_approx(prim.weights[0], 0.75, eps=0.0005))
  assert_true(t_approx(prim.weights[1], 0.25, eps=0.0005))

  // Clip identities match oracle
  assert_eq(asset.clips.length(), 2)
  assert_eq(asset.clips[0].clip_id, "walk_cycle")
  assert_eq(asset.clips[1].clip_id, "idle_breath")

  // Sample walk_cycle at t = 0.5 against exact analytical oracle
  let poses = match @v4_gltf.sample_normalized_clip(asset, "walk_cycle", 0.5) {
    Ok(p) => p
    Err(e) => fail("expected clip sampling success, got \{@v4_gltf.classify_refusal(e).reason}")
  }
  // LINEAR translation on joint_hip (node 1): midpoint of (0,0,0) and (2,4,6) == (1,2,3)
  assert_true(t_approx(poses[1].trs.translation.x, 1.0))
  assert_true(t_approx(poses[1].trs.translation.y, 2.0))
  assert_true(t_approx(poses[1].trs.translation.z, 3.0))
  // STEP scale on joint_spine (node 2): holds (1,1,1) at t = 0.5
  assert_true(t_approx(poses[2].trs.scale.x, 1.0))
  assert_true(t_approx(poses[2].trs.scale.y, 1.0))
  // LINEAR rotation on joint_spine (node 2): unit quaternion halfway to 90 deg Y (45 deg Y => sin(22.5°)=0.38268, cos(22.5°)=0.92388)
  let q = poses[2].trs.rotation
  let qlen = (q.x.to_double() * q.x.to_double() +
    q.y.to_double() * q.y.to_double() +
    q.z.to_double() * q.z.to_double() +
    q.w.to_double() * q.w.to_double()).sqrt()
  assert_true(t_approx(Float::from_double(qlen), 1.0, eps=0.0005))
  assert_true(t_approx(q.y, 0.38268, eps=0.005))
  assert_true(t_approx(q.w, 0.92388, eps=0.005))
  // CUBICSPLINE morph weights on skinned_mesh (node 3): Hermite midpoint with zero tangents == [0.5, 0.5]
  assert_eq(poses[3].morph_weights.length(), 2)
  assert_true(t_approx(poses[3].morph_weights[0], 0.5))
  assert_true(t_approx(poses[3].morph_weights[1], 0.5))
}

///|
test "SWB4-043: negative control out-of-range joint, >4 influences, inverseBindMatrices mismatch, unnormalized weights, cycle, preserving active scene" {
  // First activate a valid scene inside V4AssetLoaderSession
  let arena = match @arena.StagingArena::init() {
    Ok(a) => a
    Err(_) => fail("arena init failed")
  }
  let valid_glb = t_make_skinned_morph_anim_glb()
  let valid_sha = @v4_gltf.compute_glb_sha256(valid_glb)
  let valid_manifest : @v4_gltf.V4PublicationManifest = {
    scene_revision: 1,
    asset_filename: "hero.glb",
    payload_sha256: valid_sha,
    validation_digest: valid_sha,
    extension_profile: @v4_gltf.V4ExtensionProfile::core(),
    clip_map: [("walk_cycle", 0), ("idle_breath", 1)],
    expected_byte_length: valid_glb.length(),
  }
  let session = @v4_gltf.V4AssetLoaderSession::new()
  let t1 = match session.submit_ticket(1, "walk_cycle", valid_sha) {
    Ok(t) => t
    Err(e) => fail("submit_ticket failed: \{@v4_gltf.classify_refusal(e).reason}")
  }
  let p1 = match
    @v4_gltf.prepare_asset_in_worker(t1, valid_manifest, valid_glb, arena) {
    Ok(p) => p
    Err(d) => fail("prepare_asset_in_worker failed: \{d.reason}")
  }
  assert_true(
    session.settle_prepared_reply(p1, arena)
    is @v4_gltf.StagedPendingActivation(_),
  )
  assert_true(
    session.advance_frame_boundary() is @v4_gltf.ActivatedAtFrameBoundary(..),
  )

  // Now attempt admission of an out-of-range joint GLB (joint index 2 >= 2 joints)
  let bad_joint_glb = t_make_skinned_morph_anim_glb(joint_override_v0=2)
  assert_true(
    @v4_gltf.decode_glb_asset(bad_joint_glb)
    is Err(@v4_gltf.JointIndexOutOfRange(joint_slot=2, joint_count=2)),
  )
  let bad_sha = @v4_gltf.compute_glb_sha256(bad_joint_glb)
  let bad_manifest : @v4_gltf.V4PublicationManifest = {
    scene_revision: 2,
    asset_filename: "hero_bad_joint.glb",
    payload_sha256: bad_sha,
    validation_digest: bad_sha,
    extension_profile: @v4_gltf.V4ExtensionProfile::core(),
    clip_map: [("walk_cycle", 0), ("idle_breath", 1)],
    expected_byte_length: bad_joint_glb.length(),
  }
  let t2 = match session.submit_ticket(2, "walk_cycle", bad_sha) {
    Ok(t) => t
    Err(e) => fail("submit t2 failed: \{@v4_gltf.classify_refusal(e).reason}")
  }
  let ref_diag = match
    @v4_gltf.prepare_asset_in_worker(t2, bad_manifest, bad_joint_glb, arena) {
    Err(d) => d
    Ok(_) => fail("expected out-of-range joint refusal")
  }
  assert_eq(ref_diag.requirement_id, "SWB4-043")
  assert_true(
    session.settle_worker_refusal(t2, ref_diag)
    is @v4_gltf.RefusedPreservingActive(_),
  )
  // Current scene MUST remain active (rev 1, valid_sha)!
  assert_eq(session.live_ticket(), Some(t1))
  match session.active_asset() {
    Some(a) => assert_eq(a.artifact_digest, valid_sha)
    None => fail("active scene was cleared on refusal")
  }

  // Unsupported skin layout (>4 influences: JOINTS_1 / WEIGHTS_1)
  let too_many_inf = t_make_skinned_morph_anim_glb(extra_joints1_attr=true)
  assert_true(
    @v4_gltf.decode_glb_asset(too_many_inf)
    is Err(@v4_gltf.UnsupportedSkinLayout(_)),
  )

  // inverseBindMatrices count mismatch (1 vs 2 joints)
  let bad_ibm = t_make_skinned_morph_anim_glb(ibm_count_override=1)
  assert_true(
    @v4_gltf.decode_glb_asset(bad_ibm)
    is Err(@v4_gltf.InverseBindCountMismatch(expected=2, actual=1)),
  )

  // Unnormalized skin weights (sum = 0.5 outside tolerance 0.01)
  let bad_weights = t_make_skinned_morph_anim_glb(weight_sum_scale=0.5)
  assert_true(
    @v4_gltf.decode_glb_asset(bad_weights)
    is Err(@v4_gltf.InvalidSkinWeights(_)),
  )

  // Node cycle
  let cycle_glb = t_make_skinned_morph_anim_glb(inject_cycle=true)
  assert_true(
    @v4_gltf.decode_glb_asset(cycle_glb)
    is Err(@v4_gltf.InvalidNodeHierarchy(_)),
  )

  // Node raw matrix outside core TRS profile
  let mat_glb = t_make_skinned_morph_anim_glb(inject_node_matrix=true)
  assert_true(
    @v4_gltf.decode_glb_asset(mat_glb)
    is Err(@v4_gltf.UnsupportedProfileFeature(_)),
  )

  // NaN float in POSITION
  let nan_glb = t_make_skinned_morph_anim_glb(inject_nan_pos=true)
  assert_true(
    @v4_gltf.decode_glb_asset(nan_glb) is Err(@v4_gltf.NonFiniteFloat(_)),
  )
  arena.dispose()
}

// =============================================================================
// SWB4-044: Required extension support matrix (Acceptance + Negative Controls)
// =============================================================================

///|
test "SWB4-044: acceptance pinned extension support matrix and audited EXT_meshopt_compression reference geometry parity" {
  // Verify pinned optional extension matrix covers all 4 required optional capabilities
  let matrix = @v4_gltf.v4_extension_support_matrix()
  assert_eq(matrix.length(), 4)
  assert_eq(matrix[0].name, "EXT_meshopt_compression")
  assert_eq(matrix[0].status, @v4_gltf.AuditedDecoderAvailable)
  assert_eq(matrix[1].name, "KHR_draco_mesh_compression")
  assert_eq(matrix[2].name, "KHR_texture_basisu")
  assert_eq(matrix[3].name, "KHR_animation_pointer")

  // Reference uncompressed GLB
  let ref_glb = t_make_simple_triangle_glb()
  let ref_asset = match @v4_gltf.decode_glb_asset(ref_glb) {
    Ok(a) => a
    Err(e) => fail("reference decode failed: \{@v4_gltf.classify_refusal(e).reason}")
  }

  // Build identical geometry compressed with EXT_meshopt_compression
  let pos_raw = FixedArray::make(36, b'\x00')
  t_write_f32_le(pos_raw, 12, 1.0)
  t_write_f32_le(pos_raw, 28, 1.0)
  let norm_raw = FixedArray::make(36, b'\x00')
  for v = 0; v < 3; v = v + 1 {
    t_write_f32_le(norm_raw, v * 12 + 8, 1.0)
  }
  let idx_raw = FixedArray::make(6, b'\x00')
  t_write_u16_le(idx_raw, 0, 0)
  t_write_u16_le(idx_raw, 2, 1)
  t_write_u16_le(idx_raw, 4, 2)

  let pos_enc = match
    @v4_gltf.encode_meshopt_vertex_buffer(Bytes::from_array(pos_raw), 3, 12) {
    Ok(b) => b
    Err(e) => fail("meshopt pos encode failed: \{@v4_gltf.classify_refusal(e).reason}")
  }
  let norm_enc = match
    @v4_gltf.encode_meshopt_vertex_buffer(Bytes::from_array(norm_raw), 3, 12) {
    Ok(b) => b
    Err(e) => fail("meshopt norm encode failed: \{@v4_gltf.classify_refusal(e).reason}")
  }
  let idx_enc = match
    @v4_gltf.encode_meshopt_index_buffer(
      Bytes::from_array(idx_raw),
      3,
      2,
      @v4_gltf.Triangles,
    ) {
    Ok(b) => b
    Err(e) => fail("meshopt idx encode failed: \{@v4_gltf.classify_refusal(e).reason}")
  }

  let off0 = 0
  let len0 = pos_enc.length()
  let off1 = (len0 + 3) & -4
  let len1 = norm_enc.length()
  let off2 = (off1 + len1 + 3) & -4
  let len2 = idx_enc.length()
  let bin_len = off2 + len2
  let comp_bin = FixedArray::make(bin_len, b'\x00')
  for i = 0; i < len0; i = i + 1 {
    comp_bin[off0 + i] = pos_enc[i]
  }
  for i = 0; i < len1; i = i + 1 {
    comp_bin[off1 + i] = norm_enc[i]
  }
  for i = 0; i < len2; i = i + 1 {
    comp_bin[off2 + i] = idx_enc[i]
  }

  let meshopt_json = "{\"asset\":{\"version\":\"2.0\"}," +
    "\"extensionsUsed\":[\"EXT_meshopt_compression\"]," +
    "\"extensionsRequired\":[\"EXT_meshopt_compression\"]," +
    "\"scenes\":[{\"nodes\":[0]}]," +
    "\"nodes\":[{\"name\":\"tri_node\",\"mesh\":0,\"translation\":[0,0,0]}]," +
    "\"meshes\":[{\"name\":\"tri_mesh\",\"primitives\":[{\"attributes\":{\"POSITION\":0,\"NORMAL\":1},\"indices\":2}]}]," +
    "\"buffers\":[{\"byteLength\":\{bin_len}},{\"byteLength\":78,\"extensions\":{\"EXT_meshopt_compression\":{\"fallback\":true}}}]," +
    "\"bufferViews\":[" +
    "{\"buffer\":1,\"byteOffset\":0,\"byteLength\":36,\"byteStride\":12,\"extensions\":{\"EXT_meshopt_compression\":{\"buffer\":0,\"byteOffset\":\{off0},\"byteLength\":\{len0},\"byteStride\":12,\"count\":3,\"mode\":\"ATTRIBUTES\",\"filter\":\"NONE\"}}}," +
    "{\"buffer\":1,\"byteOffset\":36,\"byteLength\":36,\"byteStride\":12,\"extensions\":{\"EXT_meshopt_compression\":{\"buffer\":0,\"byteOffset\":\{off1},\"byteLength\":\{len1},\"byteStride\":12,\"count\":3,\"mode\":\"ATTRIBUTES\",\"filter\":\"NONE\"}}}," +
    "{\"buffer\":1,\"byteOffset\":72,\"byteLength\":6,\"extensions\":{\"EXT_meshopt_compression\":{\"buffer\":0,\"byteOffset\":\{off2},\"byteLength\":\{len2},\"byteStride\":2,\"count\":3,\"mode\":\"TRIANGLES\",\"filter\":\"NONE\"}}}" +
    "]," +
    "\"accessors\":[" +
    "{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"}," +
    "{\"bufferView\":1,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"}," +
    "{\"bufferView\":2,\"componentType\":5123,\"count\":3,\"type\":\"SCALAR\"}" +
    "]}"
  let meshopt_glb = t_pack_glb(meshopt_json, Some(Bytes::from_array(comp_bin)))

  // Core profile MUST refuse EXT_meshopt_compression BEFORE decoding
  assert_true(
    @v4_gltf.decode_glb_asset(meshopt_glb, profile=@v4_gltf.V4ExtensionProfile::core())
    is Err(@v4_gltf.UnsupportedRequiredExtension("EXT_meshopt_compression")),
  )

  // Audited meshopt profile MUST decode to bit-for-bit identical reference geometry
  let mo_asset = match
    @v4_gltf.decode_glb_asset(
      meshopt_glb,
      profile=@v4_gltf.V4ExtensionProfile::with_meshopt(),
    ) {
    Ok(a) => a
    Err(e) => fail("meshopt profile decode failed: \{@v4_gltf.classify_refusal(e).reason}")
  }
  let p_ref = ref_asset.meshes[0].primitives[0]
  let p_mo = mo_asset.meshes[0].primitives[0]
  assert_eq(p_mo.positions, p_ref.positions)
  assert_eq(p_mo.normals, p_ref.normals)
  assert_eq(p_mo.indices, p_ref.indices)
  assert_eq(p_mo.bounds_min, p_ref.bounds_min)
  assert_eq(p_mo.bounds_max, p_ref.bounds_max)
}

///|
test "SWB4-044: negative control required Draco, KTX2/Basis, KHR_animation_pointer, and disabled meshopt name exact extension" {
  let draco_glb = t_make_simple_triangle_glb(
    extensions_req_json="[\"KHR_draco_mesh_compression\"]",
  )
  assert_true(
    @v4_gltf.decode_glb_asset(draco_glb)
    is Err(@v4_gltf.UnsupportedRequiredExtension("KHR_draco_mesh_compression")),
  )

  let ktx2_glb = t_make_simple_triangle_glb(
    extensions_req_json="[\"KHR_texture_basisu\"]",
  )
  assert_true(
    @v4_gltf.decode_glb_asset(ktx2_glb)
    is Err(@v4_gltf.UnsupportedRequiredExtension("KHR_texture_basisu")),
  )

  let anim_ptr_glb = t_make_simple_triangle_glb(
    extensions_req_json="[\"KHR_animation_pointer\"]",
  )
  assert_true(
    @v4_gltf.decode_glb_asset(anim_ptr_glb)
    is Err(@v4_gltf.UnsupportedRequiredExtension("KHR_animation_pointer")),
  )

  // Even with meshopt enabled, Draco/KTX2/pointer stay refused naming exact extension
  assert_true(
    @v4_gltf.decode_glb_asset(
      draco_glb,
      profile=@v4_gltf.V4ExtensionProfile::with_meshopt(),
    )
    is Err(@v4_gltf.UnsupportedRequiredExtension("KHR_draco_mesh_compression")),
  )

  // Corrupted meshopt stream is cleanly refused
  let corrupt_stream = Bytes::from_array([b'\xA0', b'\xFF', b'\x00'])
  assert_true(
    @v4_gltf.decode_meshopt_vertex_buffer(corrupt_stream, 3, 12)
    is Err(@v4_gltf.MeshoptDecodeFailed(_)),
  )
}

// =============================================================================
// SWB4-045: Active asset demand (Acceptance + Eager-Load Mutant Negative Control)
// =============================================================================

///|
test "SWB4-045: acceptance active asset demand loads core clip first and secondary resources only on explicit request" {
  let route : @v4_gltf.V4RouteManifest = {
    scene_revision: 1,
    core_clip_id: "walk_cycle",
    secondary_clip_ids: ["run_cycle", "jump_clip"],
    contact_sheet_ids: ["shot_01_contact"],
    optional_decoders: [@v4_gltf.ExtMeshoptCompression],
  }
  let ctrl = @v4_gltf.V4AssetDemandController::open_route(route)
  // Step 1: initial open schedules ONLY the core active clip
  let expected_step1 : Array[@v4_gltf.V4ResourceKind] = [
    @v4_gltf.CoreClipAsset(revision=1, clip_id="walk_cycle"),
  ]
  assert_true(
    @v4_gltf.audit_demand_network_log(
      ctrl.recorded_network_log(),
      expected_step1,
    )
    is Ok(_),
  )
  assert_eq(ctrl.deferred().length(), 4)

  // Step 2: explicitly request second clip -> loads ONLY that secondary clip
  assert_true(ctrl.request_secondary_clip("run_cycle") is Ok(_))
  let expected_step2 : Array[@v4_gltf.V4ResourceKind] = [
    @v4_gltf.CoreClipAsset(revision=1, clip_id="walk_cycle"),
    @v4_gltf.SecondaryClipAsset(revision=1, clip_id="run_cycle"),
  ]
  assert_true(
    @v4_gltf.audit_demand_network_log(
      ctrl.recorded_network_log(),
      expected_step2,
    )
    is Ok(_),
  )
  assert_eq(ctrl.deferred().length(), 3)

  // Step 3: switch scene revision -> schedules ONLY new core clip
  let route2 : @v4_gltf.V4RouteManifest = {
    scene_revision: 2,
    core_clip_id: "idle_breath",
    secondary_clip_ids: ["emote_wave"],
    contact_sheet_ids: ["shot_02_contact"],
    optional_decoders: [@v4_gltf.ExtMeshoptCompression],
  }
  let _ = ctrl.select_scene(route2)
  let expected_step3 : Array[@v4_gltf.V4ResourceKind] = [
    @v4_gltf.CoreClipAsset(revision=1, clip_id="walk_cycle"),
    @v4_gltf.SecondaryClipAsset(revision=1, clip_id="run_cycle"),
    @v4_gltf.CoreClipAsset(revision=2, clip_id="idle_breath"),
  ]
  assert_true(
    @v4_gltf.audit_demand_network_log(
      ctrl.recorded_network_log(),
      expected_step3,
    )
    is Ok(_),
  )
  assert_eq(ctrl.deferred().length(), 3)
}

///|
test "SWB4-045: negative control eager-load mutant detected in network log" {
  let route : @v4_gltf.V4RouteManifest = {
    scene_revision: 1,
    core_clip_id: "walk_cycle",
    secondary_clip_ids: ["run_cycle"],
    contact_sheet_ids: ["shot_01_contact"],
    optional_decoders: [@v4_gltf.ExtMeshoptCompression],
  }
  let mutant_ctrl = @v4_gltf.open_route_eager_mutant(route)
  let expected_initial : Array[@v4_gltf.V4ResourceKind] = [
    @v4_gltf.CoreClipAsset(revision=1, clip_id="walk_cycle"),
  ]
  assert_true(
    @v4_gltf.audit_demand_network_log(
      mutant_ctrl.recorded_network_log(),
      expected_initial,
    )
    is Err(@v4_gltf.UnexpectedEagerLoad(_)),
  )
}

// =============================================================================
// SWB4-046: Worker asset preparation & atomic frame-boundary activation
// =============================================================================

///|
test "SWB4-046: acceptance worker preparation through StagingArena checked slices and atomic frame-boundary activation" {
  let arena = match @arena.StagingArena::init() {
    Ok(a) => a
    Err(_) => fail("arena init failed")
  }
  let glb = t_make_skinned_morph_anim_glb()
  let digest = @v4_gltf.compute_glb_sha256(glb)
  let manifest : @v4_gltf.V4PublicationManifest = {
    scene_revision: 1,
    asset_filename: "hero_skinned.glb",
    payload_sha256: digest,
    validation_digest: digest,
    extension_profile: @v4_gltf.V4ExtensionProfile::core(),
    clip_map: [("walk_cycle", 0), ("idle_breath", 1)],
    expected_byte_length: glb.length(),
  }
  let session = @v4_gltf.V4AssetLoaderSession::new()
  let ticket = match session.submit_ticket(1, "walk_cycle", digest) {
    Ok(t) => t
    Err(e) => fail("submit_ticket failed: \{@v4_gltf.classify_refusal(e).reason}")
  }
  let packet = match
    @v4_gltf.prepare_asset_in_worker(ticket, manifest, glb, arena) {
    Ok(p) => p
    Err(d) => fail("worker preparation failed: \{d.reason}")
  }
  assert_true(packet.layout.total_bytes > 0)
  assert_eq(packet.layout.packed_sha256.length(), 64)
  assert_eq(packet.arena_generation, arena.generation())

  // Settle reply: staged pending activation, NOT yet active before frame boundary!
  assert_eq(
    session.settle_prepared_reply(packet, arena),
    @v4_gltf.StagedPendingActivation(ticket),
  )
  assert_true(session.active_asset() is None)

  // Activate atomically at next frame boundary
  assert_eq(
    session.advance_frame_boundary(),
    @v4_gltf.ActivatedAtFrameBoundary(ticket~, frame_index=1),
  )
  assert_eq(session.live_ticket(), Some(ticket))
  match session.active_checkpoint() {
    Some(cp) => {
      assert_eq(cp.scene_revision, 1)
      assert_eq(cp.clip_id, "walk_cycle")
      assert_eq(cp.artifact_digest, digest)
      assert_eq(cp.frame_index, 1)
    }
    None => fail("expected active checkpoint after frame boundary activation")
  }
  arena.dispose()
}

///|
test "SWB4-046: negative control stale/late/cancelled decode reply after clip replacement and stale-overwrite mutant detection" {
  let arena = match @arena.StagingArena::init() {
    Ok(a) => a
    Err(_) => fail("arena init failed")
  }
  let glb1 = t_make_skinned_morph_anim_glb()
  let sha1 = @v4_gltf.compute_glb_sha256(glb1)
  let man1 : @v4_gltf.V4PublicationManifest = {
    scene_revision: 1,
    asset_filename: "hero_v1.glb",
    payload_sha256: sha1,
    validation_digest: sha1,
    extension_profile: @v4_gltf.V4ExtensionProfile::core(),
    clip_map: [("walk_cycle", 0), ("idle_breath", 1)],
    expected_byte_length: glb1.length(),
  }
  let glb2 = t_make_simple_triangle_glb(pos0_x=2.0)
  let sha2 = @v4_gltf.compute_glb_sha256(glb2)
  let man2 : @v4_gltf.V4PublicationManifest = {
    scene_revision: 2,
    asset_filename: "hero_v2.glb",
    payload_sha256: sha2,
    validation_digest: sha2,
    extension_profile: @v4_gltf.V4ExtensionProfile::core(),
    clip_map: [],
    expected_byte_length: glb2.length(),
  }

  let session = @v4_gltf.V4AssetLoaderSession::new()
  // Activate v1 live
  let t1 = match session.submit_ticket(1, "walk_cycle", sha1) {
    Ok(t) => t
    Err(e) => fail("t1 failed: \{@v4_gltf.classify_refusal(e).reason}")
  }
  let p1 = match @v4_gltf.prepare_asset_in_worker(t1, man1, glb1, arena) {
    Ok(p) => p
    Err(d) => fail("p1 failed: \{d.reason}")
  }
  assert_true(
    session.settle_prepared_reply(p1, arena)
    is @v4_gltf.StagedPendingActivation(_),
  )
  assert_true(
    session.advance_frame_boundary() is @v4_gltf.ActivatedAtFrameBoundary(..),
  )

  // Dispatch v2 ticket, prepare it in worker, then supersede with clip replacement t3 BEFORE v2 arrives!
  let t2 = match session.submit_ticket(2, "run_cycle", sha2) {
    Ok(t) => t
    Err(e) => fail("t2 failed: \{@v4_gltf.classify_refusal(e).reason}")
  }
  let stale_p2 = match @v4_gltf.prepare_asset_in_worker(t2, man2, glb2, arena) {
    Ok(p) => p
    Err(d) => fail("p2 failed: \{d.reason}")
  }
  let _t3 = match session.submit_ticket(3, "idle_breath", sha1) {
    Ok(t) => t
    Err(e) => fail("t3 failed: \{@v4_gltf.classify_refusal(e).reason}")
  }

  // Late reply for t2 MUST be discarded without mutating active asset v1
  assert_true(
    session.settle_prepared_reply(stale_p2, arena)
    is @v4_gltf.DiscardedStaleReply(..),
  )
  assert_eq(session.stale_discarded_count(), 1)
  assert_true(
    @v4_gltf.audit_no_stale_active_mutation(Some(t1), Some(sha1), session)
    is Ok(_),
  )

  // Cancellation also preserves live asset v1
  session.cancel_active_ticket()
  assert_true(
    @v4_gltf.audit_no_stale_active_mutation(Some(t1), Some(sha1), session)
    is Ok(_),
  )

  // Negative-control mutant: stale overwrite mutates active asset -> audit MUST catch it!
  session.settle_reply_stale_overwrite_mutant(stale_p2)
  assert_true(
    @v4_gltf.audit_no_stale_active_mutation(Some(t1), Some(sha1), session)
    is Err(@v4_gltf.StaleTicket(_)),
  )

  // Oversized staging slice beyond arena capacity refused cleanly
  let tiny_arena = match @arena.StagingArena::init(capacity_bytes=4096) {
    Ok(a) => a
    Err(_) => fail("tiny arena init failed")
  }
  let oob_res = @v4_gltf.prepare_asset_in_worker(
    t1,
    man1,
    glb1,
    tiny_arena,
    arena_offset=4092,
  )
  assert_true(oob_res is Err(_))
  tiny_arena.dispose()
  arena.dispose()
}

// =============================================================================
// SWB4-047: Asset identity admission (Acceptance + Substituted Payload Negative Control)
// =============================================================================

///|
test "SWB4-047: acceptance publication manifest and SHA-256 identity admission keeps digest and clip_map bound" {
  let glb = t_make_skinned_morph_anim_glb()
  let sha = @v4_gltf.compute_glb_sha256(glb)
  assert_eq(sha.length(), 64)
  let manifest : @v4_gltf.V4PublicationManifest = {
    scene_revision: 7,
    asset_filename: "character_rig.glb",
    payload_sha256: sha,
    validation_digest: sha,
    extension_profile: @v4_gltf.V4ExtensionProfile::core(),
    clip_map: [("canonical_walk", 0), ("canonical_idle", 1)],
    expected_byte_length: glb.length(),
  }
  let admitted = match @v4_gltf.admit_published_glb(manifest, glb) {
    Ok(a) => a
    Err(e) => fail("expected verified publication admission, got \{@v4_gltf.classify_refusal(e).reason}")
  }
  assert_eq(admitted.artifact_digest, sha)
  assert_eq(admitted.scene_revision, 7)
  assert_eq(admitted.clips[0].clip_id, "canonical_walk")
  assert_eq(admitted.clips[1].clip_id, "canonical_idle")
}

///|
test "SWB4-047: negative control substituted payload same filename digest mismatch rejected before decode preserving active asset" {
  let arena = match @arena.StagingArena::init() {
    Ok(a) => a
    Err(_) => fail("arena init failed")
  }
  let good_glb = t_make_simple_triangle_glb(pos0_x=0.0)
  let good_sha = @v4_gltf.compute_glb_sha256(good_glb)
  let pinned_manifest : @v4_gltf.V4PublicationManifest = {
    scene_revision: 1,
    asset_filename: "hero.glb",
    payload_sha256: good_sha,
    validation_digest: good_sha,
    extension_profile: @v4_gltf.V4ExtensionProfile::core(),
    clip_map: [],
    expected_byte_length: good_glb.length(),
  }
  // Activate good asset first
  let session = @v4_gltf.V4AssetLoaderSession::new()
  let t1 = match session.submit_ticket(1, "base_pose", good_sha) {
    Ok(t) => t
    Err(e) => fail("submit t1 failed: \{@v4_gltf.classify_refusal(e).reason}")
  }
  let p1 = match
    @v4_gltf.prepare_asset_in_worker(t1, pinned_manifest, good_glb, arena) {
    Ok(p) => p
    Err(d) => fail("p1 failed: \{d.reason}")
  }
  let _ = session.settle_prepared_reply(p1, arena)
  let _ = session.advance_frame_boundary()

  // Substituted valid GLB delivered under the exact same filename ("hero.glb") and pinned manifest!
  let substituted_glb = t_make_simple_triangle_glb(pos0_x=9.5)
  let sub_sha = @v4_gltf.compute_glb_sha256(substituted_glb)
  assert_true(sub_sha != good_sha)
  assert_true(
    @v4_gltf.admit_published_glb(pinned_manifest, substituted_glb)
    is Err(@v4_gltf.DigestMismatch(expected=_, actual=_)),
  )

  // Also test corrupted non-GLB bytes: digest mismatch MUST fire BEFORE GLB magic check!
  let garbage = Bytes::from_array([b'B', b'A', b'D', b'!'])
  assert_true(
    @v4_gltf.admit_published_glb(pinned_manifest, garbage)
    is Err(@v4_gltf.DigestMismatch(..)),
  )

  // Attempt replacement via worker session -> refused AND old asset remains active!
  let t2 = match session.submit_ticket(1, "base_pose", good_sha) {
    Ok(t) => t
    Err(e) => fail("submit t2 failed: \{@v4_gltf.classify_refusal(e).reason}")
  }
  let diag = match
    @v4_gltf.prepare_asset_in_worker(
      t2, pinned_manifest, substituted_glb, arena,
    ) {
    Err(d) => d
    Ok(_) => fail("expected DigestMismatch refusal for substituted payload")
  }
  assert_eq(diag.requirement_id, "SWB4-047")
  assert_true(diag.error is @v4_gltf.DigestMismatch(..))
  let _ = session.settle_worker_refusal(t2, diag)
  assert_eq(session.live_ticket(), Some(t1))
  match session.active_asset() {
    Some(a) => assert_eq(a.artifact_digest, good_sha)
    None => fail("old active asset was lost on digest mismatch")
  }
  arena.dispose()
}

// =============================================================================
// SWB4-048: Static refusal presentation (Acceptance + Clear/Generic Mutant)
// =============================================================================

///|
test "SWB4-048: acceptance static refusal presentation preserves checkpoint and exposes typed reason in HTML, viewport, and workbench" {
  let arena = match @arena.StagingArena::init() {
    Ok(a) => a
    Err(_) => fail("arena init failed")
  }
  let valid_glb = t_make_skinned_morph_anim_glb()
  let valid_sha = @v4_gltf.compute_glb_sha256(valid_glb)
  let valid_manifest : @v4_gltf.V4PublicationManifest = {
    scene_revision: 3,
    asset_filename: "hero_rev3.glb",
    payload_sha256: valid_sha,
    validation_digest: valid_sha,
    extension_profile: @v4_gltf.V4ExtensionProfile::core(),
    clip_map: [("walk_cycle", 0), ("idle_breath", 1)],
    expected_byte_length: valid_glb.length(),
  }
  let session = @v4_gltf.V4AssetLoaderSession::new()
  let t1 = match session.submit_ticket(3, "walk_cycle", valid_sha) {
    Ok(t) => t
    Err(e) => fail("submit t1 failed: \{@v4_gltf.classify_refusal(e).reason}")
  }
  let p1 = match
    @v4_gltf.prepare_asset_in_worker(t1, valid_manifest, valid_glb, arena) {
    Ok(p) => p
    Err(d) => fail("p1 failed: \{d.reason}")
  }
  let _ = session.settle_prepared_reply(p1, arena)
  let _ = session.advance_frame_boundary()
  let prior_cp = match session.active_checkpoint() {
    Some(cp) => cp
    None => fail("expected active checkpoint")
  }

  // Attempt replacement with unsupported Draco GLB
  let draco_glb = t_make_simple_triangle_glb(
    extensions_req_json="[\"KHR_draco_mesh_compression\"]",
  )
  let draco_sha = @v4_gltf.compute_glb_sha256(draco_glb)
  let draco_manifest : @v4_gltf.V4PublicationManifest = {
    scene_revision: 4,
    asset_filename: "hero_draco.glb",
    payload_sha256: draco_sha,
    validation_digest: draco_sha,
    extension_profile: @v4_gltf.V4ExtensionProfile::core(),
    clip_map: [],
    expected_byte_length: draco_glb.length(),
  }
  let t2 = match session.submit_ticket(4, "walk_cycle", draco_sha) {
    Ok(t) => t
    Err(e) => fail("submit t2 failed: \{@v4_gltf.classify_refusal(e).reason}")
  }
  let refusal = match
    @v4_gltf.prepare_asset_in_worker(t2, draco_manifest, draco_glb, arena) {
    Err(d) => d
    Ok(_) => fail("expected Draco refusal")
  }
  assert_eq(refusal.verdict, @v4_gltf.Failed)
  assert_eq(refusal.verdict.as_str(), "failed")
  assert_eq(refusal.requirement_id, "SWB4-044")
  let _ = session.settle_worker_refusal(t2, refusal)

  // Build refusal presentation without clearing prior checkpoint
  let presentation = @v4_gltf.build_refusal_presentation(
    session.active_checkpoint(),
    refusal,
  )
  assert_eq(presentation.scene_cleared, false)
  assert_eq(presentation.checkpoint, Some(prior_cp))
  let defects = @v4_gltf.audit_refusal_presentation(
    prior_cp,
    presentation,
    "SWB4-044",
    "KHR_draco_mesh_compression",
  )
  assert_eq(defects, [])

  // Mutant-probe verdict uses exact 10-value vocabulary "counterexample"
  let ce_diag = @v4_gltf.classify_refusal(
    @v4_gltf.UnsupportedRequiredExtension("KHR_draco_mesh_compression"),
    is_mutant_probe=true,
  )
  assert_eq(ce_diag.verdict, @v4_gltf.Counterexample)
  assert_eq(ce_diag.verdict.as_str(), "counterexample")
  arena.dispose()
}

///|
test "SWB4-048: negative control scene-clearing generic-error mutant detects both loss of checkpoint and loss of diagnostic" {
  let prior_cp : @v4_gltf.V4StaticCheckpoint = {
    scene_revision: 3,
    clip_id: "walk_cycle",
    artifact_digest: "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
    node_count: 4,
    triangle_count: 1,
    frame_index: 1,
    static_preview_label: "rev-3 / walk_cycle (frame 1)",
  }
  let mutant = @v4_gltf.build_refusal_clear_and_generic_mutant()
  let defects = @v4_gltf.audit_refusal_presentation(
    prior_cp,
    mutant,
    "SWB4-044",
    "KHR_draco_mesh_compression",
  )
  let mut caught_checkpoint_loss = false
  let mut caught_diagnostic_loss = false
  for i = 0; i < defects.length(); i = i + 1 {
    let d = defects[i]
    if d.has_prefix("checkpoint_lost") {
      caught_checkpoint_loss = true
    }
    if d.has_prefix("diagnostic_lost") {
      caught_diagnostic_loss = true
    }
  }
  assert_true(caught_checkpoint_loss)
  assert_true(caught_diagnostic_loss)
  assert_true(defects.length() >= 4)
}
