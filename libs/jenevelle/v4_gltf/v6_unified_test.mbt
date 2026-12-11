///|
/// Unified v6 canonical glTF/GLB admission & extension tests
/// (`SWB6-073`, `SWB6-074`, `SWB6-079`).

///|
fn v6t_write_u32_le(dst : FixedArray[Byte], off : Int, v : UInt) -> Unit {
  dst[off] = (v & 0xFFU).to_byte()
  dst[off + 1] = ((v >> 8) & 0xFFU).to_byte()
  dst[off + 2] = ((v >> 16) & 0xFFU).to_byte()
  dst[off + 3] = ((v >> 24) & 0xFFU).to_byte()
}

///|
fn v6t_write_u16_le(dst : FixedArray[Byte], off : Int, v : Int) -> Unit {
  dst[off] = (v & 0xFF).to_byte()
  dst[off + 1] = ((v >> 8) & 0xFF).to_byte()
}

///|
fn v6t_write_i16_le(dst : FixedArray[Byte], off : Int, v : Int) -> Unit {
  let u = if v < 0 { v + 65536 } else { v }
  v6t_write_u16_le(dst, off, u)
}

///|
fn v6t_write_f32_le(dst : FixedArray[Byte], off : Int, v : Float) -> Unit {
  v6t_write_u32_le(dst, off, v.reinterpret_as_uint())
}

///|
fn v6t_approx(a : Float, b : Float, tol? : Double = 0.0002) -> Bool {
  let d = a.to_double() - b.to_double()
  let ad = if d < 0.0 { -d } else { d }
  ad <= tol
}

///|
fn v6t_pack_glb(json_str : String, bin_raw : Bytes) -> Bytes {
  let jb = @utf8.encode(json_str)
  let j_pad = (4 - jb.length() % 4) % 4
  let j_len = jb.length() + j_pad
  let b_pad = (4 - bin_raw.length() % 4) % 4
  let b_len = bin_raw.length() + b_pad
  let has_bin = bin_raw.length() > 0
  let total = 12 + 8 + j_len + (if has_bin { 8 + b_len } else { 0 })
  let out = FixedArray::make(total, b'\x00')
  v6t_write_u32_le(out, 0, @v4_gltf.V4_GLB_MAGIC)
  v6t_write_u32_le(out, 4, @v4_gltf.V4_GLB_VERSION)
  v6t_write_u32_le(out, 8, total.reinterpret_as_uint())
  v6t_write_u32_le(out, 12, j_len.reinterpret_as_uint())
  v6t_write_u32_le(out, 16, @v4_gltf.V4_GLB_CHUNK_JSON)
  for i = 0; i < jb.length(); i = i + 1 {
    out[20 + i] = jb[i]
  }
  for i = 0; i < j_pad; i = i + 1 {
    out[20 + jb.length() + i] = b' '
  }
  if has_bin {
    let b_hdr = 20 + j_len
    v6t_write_u32_le(out, b_hdr, b_len.reinterpret_as_uint())
    v6t_write_u32_le(out, b_hdr + 4, @v4_gltf.V4_GLB_CHUNK_BIN)
    for i = 0; i < bin_raw.length(); i = i + 1 {
      out[b_hdr + 8 + i] = bin_raw[i]
    }
  }
  Bytes::from_array(out)
}

///|
fn v6t_base64_encode(raw : Bytes) -> String {
  let alpha = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
  let sb = StringBuilder()
  let n = raw.length()
  let mut i = 0
  while i < n {
    let b0 = raw[i].to_int() & 0xFF
    let has1 = i + 1 < n
    let has2 = i + 2 < n
    let b1 = if has1 { raw[i + 1].to_int() & 0xFF } else { 0 }
    let b2 = if has2 { raw[i + 2].to_int() & 0xFF } else { 0 }
    let triple = (b0 << 16) | (b1 << 8) | b2
    sb.write_char(Int::unsafe_to_char(alpha[(triple >> 18) & 63].to_int()))
    sb.write_char(Int::unsafe_to_char(alpha[(triple >> 12) & 63].to_int()))
    if has1 {
      sb.write_char(Int::unsafe_to_char(alpha[(triple >> 6) & 63].to_int()))
    } else {
      sb.write_char('=')
    }
    if has2 {
      sb.write_char(Int::unsafe_to_char(alpha[triple & 63].to_int()))
    } else {
      sb.write_char('=')
    }
    i = i + 3
  }
  sb.to_string()
}

///|
fn v6t_make_triangle_bin() -> Bytes {
  // 3 positions (36B) + 3 normals (36B) + 3 u16 indices (6B) = 78B
  let bin = FixedArray::make(78, b'\x00')
  v6t_write_f32_le(bin, 0, 0.0)
  v6t_write_f32_le(bin, 4, 0.0)
  v6t_write_f32_le(bin, 8, 0.0)
  v6t_write_f32_le(bin, 12, 1.0)
  v6t_write_f32_le(bin, 16, 0.0)
  v6t_write_f32_le(bin, 20, 0.0)
  v6t_write_f32_le(bin, 24, 0.0)
  v6t_write_f32_le(bin, 28, 1.0)
  v6t_write_f32_le(bin, 32, 0.0)
  for v = 0; v < 3; v = v + 1 {
    v6t_write_f32_le(bin, 36 + v * 12, 0.0)
    v6t_write_f32_le(bin, 40 + v * 12, 0.0)
    v6t_write_f32_le(bin, 44 + v * 12, 1.0)
  }
  v6t_write_u16_le(bin, 72, 0)
  v6t_write_u16_le(bin, 74, 1)
  v6t_write_u16_le(bin, 76, 2)
  Bytes::from_array(bin)
}

///|
fn v6t_mat4_json(m : Array[Float]) -> String {
  let sb = StringBuilder()
  sb.write_char('[')
  for i = 0; i < m.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string("\{m[i].to_double()}")
  }
  sb.write_char(']')
  sb.to_string()
}

// =============================================================================
// SWB6-073: GLB vs External glTF Canonical Equivalence
// =============================================================================

///|
test "SWB6-073: GLB, external glTF, and data-URI glTF produce identical canonical asset digest" {
  let bin = v6t_make_triangle_bin()
  let glb_json = "{\"asset\":{\"version\":\"2.0\"},\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"name\":\"tri\",\"mesh\":0,\"translation\":[1,2,3]}],\"meshes\":[{\"name\":\"m0\",\"primitives\":[{\"attributes\":{\"POSITION\":0,\"NORMAL\":1},\"indices\":2}]}],\"buffers\":[{\"byteLength\":78}],\"bufferViews\":[{\"buffer\":0,\"byteOffset\":0,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":36,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":72,\"byteLength\":6}],\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":1,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":2,\"componentType\":5123,\"count\":3,\"type\":\"SCALAR\"}]}"
  let ext_json = "{\"asset\":{\"version\":\"2.0\"},\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"name\":\"tri\",\"mesh\":0,\"translation\":[1,2,3]}],\"meshes\":[{\"name\":\"m0\",\"primitives\":[{\"attributes\":{\"POSITION\":0,\"NORMAL\":1},\"indices\":2}]}],\"buffers\":[{\"uri\":\"tri.bin\",\"byteLength\":78}],\"bufferViews\":[{\"buffer\":0,\"byteOffset\":0,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":36,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":72,\"byteLength\":6}],\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":1,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":2,\"componentType\":5123,\"count\":3,\"type\":\"SCALAR\"}]}"
  let b64 = v6t_base64_encode(bin)
  let data_uri_json = "{\"asset\":{\"version\":\"2.0\"},\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"name\":\"tri\",\"mesh\":0,\"translation\":[1,2,3]}],\"meshes\":[{\"name\":\"m0\",\"primitives\":[{\"attributes\":{\"POSITION\":0,\"NORMAL\":1},\"indices\":2}]}],\"buffers\":[{\"uri\":\"data:application/octet-stream;base64,\{b64}\",\"byteLength\":78}],\"bufferViews\":[{\"buffer\":0,\"byteOffset\":0,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":36,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":72,\"byteLength\":6}],\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":1,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":2,\"componentType\":5123,\"count\":3,\"type\":\"SCALAR\"}]}"

  let glb = v6t_pack_glb(glb_json, bin)
  let a_glb = match @v4_gltf.decode_glb_v6(glb) {
    Ok(a) => a
    Err(e) => fail("GLB decode failed: \{@v4_gltf.classify_refusal(e).reason}")
  }
  let a_ext = match @v4_gltf.decode_gltf_v6(ext_json, [bin]) {
    Ok(a) => a
    Err(e) =>
      fail("external glTF decode failed: \{@v4_gltf.classify_refusal(e).reason}")
  }
  let a_uri = match @v4_gltf.decode_gltf_v6(data_uri_json, []) {
    Ok(a) => a
    Err(e) =>
      fail("data-URI glTF decode failed: \{@v4_gltf.classify_refusal(e).reason}")
  }

  assert_eq(a_glb.canonical_digest.length(), 64)
  assert_eq(a_glb.canonical_digest, a_ext.canonical_digest)
  assert_eq(a_glb.canonical_digest, a_uri.canonical_digest)
  assert_eq(
    a_glb.canonical_digest,
    @v4_gltf.compute_canonical_asset_digest(a_glb),
  )
  assert_eq(
    a_glb.meshes[0].primitives[0].positions,
    a_ext.meshes[0].primitives[0].positions,
  )
  assert_eq(
    a_glb.meshes[0].primitives[0].indices,
    a_uri.meshes[0].primitives[0].indices,
  )
}

// =============================================================================
// SWB6-073: Matrix-vs-TRS Equivalence & Malformed Matrix Refusal
// =============================================================================

///|
test "SWB6-073: matrix-vs-TRS equivalence (rotation, non-uniform scale, reflection) and invalid matrix refusal" {
  let bin = v6t_make_triangle_bin()
  let q_len = (0.2 * 0.2 + 0.5 * 0.5 + 0.3 * 0.3 + 0.8 * 0.8).sqrt()
  let trs_cases : Array[@v4_gltf.V4NodeTrs] = [
    // General rotation + non-uniform scale + translation
    {
      translation: { x: 1.5, y: -2.25, z: 3.75 },
      rotation: {
        x: Float::from_double(0.2 / q_len),
        y: Float::from_double(0.5 / q_len),
        z: Float::from_double(-0.3 / q_len),
        w: Float::from_double(0.8 / q_len),
      },
      scale: { x: 2.0, y: 0.5, z: 3.0 },
    },
    // 180-degree rotation around X (exercises non-trace Shepperd branch)
    {
      translation: { x: -4.0, y: 0.5, z: 2.0 },
      rotation: { x: 1.0, y: 0.0, z: 0.0, w: 0.0 },
      scale: { x: 1.5, y: 2.5, z: 0.75 },
    },
    // Reflection (negative determinant)
    {
      translation: { x: 0.0, y: 1.0, z: -1.0 },
      rotation: { x: 0.0, y: 0.70710677, z: 0.0, w: 0.70710677 },
      scale: { x: -2.0, y: 1.0, z: 3.0 },
    },
  ]

  for ci = 0; ci < trs_cases.length(); ci = ci + 1 {
    let t = trs_cases[ci]
    let m = @v4_gltf.v6_trs_to_mat4(t)
    let m_json = v6t_mat4_json(m)
    let trs_json = "{\"asset\":{\"version\":\"2.0\"},\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"name\":\"n0\",\"mesh\":0,\"translation\":[\{t.translation.x.to_double()},\{t.translation.y.to_double()},\{t.translation.z.to_double()}],\"rotation\":[\{t.rotation.x.to_double()},\{t.rotation.y.to_double()},\{t.rotation.z.to_double()},\{t.rotation.w.to_double()}],\"scale\":[\{t.scale.x.to_double()},\{t.scale.y.to_double()},\{t.scale.z.to_double()}]}],\"meshes\":[{\"name\":\"m0\",\"primitives\":[{\"attributes\":{\"POSITION\":0,\"NORMAL\":1},\"indices\":2}]}],\"buffers\":[{\"byteLength\":78}],\"bufferViews\":[{\"buffer\":0,\"byteOffset\":0,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":36,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":72,\"byteLength\":6}],\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":1,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":2,\"componentType\":5123,\"count\":3,\"type\":\"SCALAR\"}]}"
    let mat_json = "{\"asset\":{\"version\":\"2.0\"},\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"name\":\"n0\",\"mesh\":0,\"matrix\":\{m_json}}],\"meshes\":[{\"name\":\"m0\",\"primitives\":[{\"attributes\":{\"POSITION\":0,\"NORMAL\":1},\"indices\":2}]}],\"buffers\":[{\"byteLength\":78}],\"bufferViews\":[{\"buffer\":0,\"byteOffset\":0,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":36,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":72,\"byteLength\":6}],\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":1,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":2,\"componentType\":5123,\"count\":3,\"type\":\"SCALAR\"}]}"

    let a_trs = match @v4_gltf.decode_glb_v6(v6t_pack_glb(trs_json, bin)) {
      Ok(a) => a
      Err(e) => fail("TRS case \{ci} failed: \{@v4_gltf.classify_refusal(e).reason}")
    }
    let a_mat = match @v4_gltf.decode_glb_v6(v6t_pack_glb(mat_json, bin)) {
      Ok(a) => a
      Err(e) => fail("Matrix case \{ci} failed: \{@v4_gltf.classify_refusal(e).reason}")
    }

    assert_eq(a_trs.nodes[0].has_explicit_matrix, false)
    assert_eq(a_mat.nodes[0].has_explicit_matrix, true)
    // Exact local matrix retained & recomposed TRS matches original matrix
    let recomposed = @v4_gltf.v6_trs_to_mat4(a_mat.nodes[0].trs)
    for k = 0; k < 16; k = k + 1 {
      assert_true(v6t_approx(a_mat.nodes[0].local_matrix[k], m[k]))
      assert_true(v6t_approx(recomposed[k], m[k]))
    }
    // Decomposed TRS matches original TRS
    let dt = a_mat.nodes[0].trs
    assert_true(v6t_approx(dt.translation.x, t.translation.x))
    assert_true(v6t_approx(dt.translation.y, t.translation.y))
    assert_true(v6t_approx(dt.translation.z, t.translation.z))
    assert_true(v6t_approx(dt.scale.x, t.scale.x))
    assert_true(v6t_approx(dt.scale.y, t.scale.y))
    assert_true(v6t_approx(dt.scale.z, t.scale.z))
    assert_true(v6t_approx(dt.rotation.x, t.rotation.x))
    assert_true(v6t_approx(dt.rotation.y, t.rotation.y))
    assert_true(v6t_approx(dt.rotation.z, t.rotation.z))
    assert_true(v6t_approx(dt.rotation.w, t.rotation.w))
    // Canonical semantic digests match identically
    assert_eq(a_trs.canonical_digest, a_mat.canonical_digest)
  }

  // Negative controls:
  // 1. Strict V4Core still rejects node.matrix
  let id_mat_json = "{\"asset\":{\"version\":\"2.0\"},\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"name\":\"n0\",\"mesh\":0,\"matrix\":[1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,1]}],\"meshes\":[{\"name\":\"m0\",\"primitives\":[{\"attributes\":{\"POSITION\":0,\"NORMAL\":1},\"indices\":2}]}],\"buffers\":[{\"byteLength\":78}],\"bufferViews\":[{\"buffer\":0,\"byteOffset\":0,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":36,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":72,\"byteLength\":6}],\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":1,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":2,\"componentType\":5123,\"count\":3,\"type\":\"SCALAR\"}]}"
  assert_true(
    @v4_gltf.decode_glb_v6(
      v6t_pack_glb(id_mat_json, bin),
      profile=@v4_gltf.Profile::V4Core,
    )
    is Err(@v4_gltf.UnsupportedProfileFeature(_)),
  )
  // 2. Non-affine bottom row [0,0,0,2] rejected
  let bad_row_json = "{\"asset\":{\"version\":\"2.0\"},\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"name\":\"n0\",\"mesh\":0,\"matrix\":[1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,2]}],\"meshes\":[{\"name\":\"m0\",\"primitives\":[{\"attributes\":{\"POSITION\":0,\"NORMAL\":1},\"indices\":2}]}],\"buffers\":[{\"byteLength\":78}],\"bufferViews\":[{\"buffer\":0,\"byteOffset\":0,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":36,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":72,\"byteLength\":6}],\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":1,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":2,\"componentType\":5123,\"count\":3,\"type\":\"SCALAR\"}]}"
  assert_true(
    @v4_gltf.decode_gltf_v6(bad_row_json, [bin])
    is Err(@v4_gltf.InvalidTransform(_)),
  )
  // 3. Mixing matrix and translation rejected
  let mixed_json = "{\"asset\":{\"version\":\"2.0\"},\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"name\":\"n0\",\"mesh\":0,\"matrix\":[1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,1],\"translation\":[1,0,0]}],\"meshes\":[{\"name\":\"m0\",\"primitives\":[{\"attributes\":{\"POSITION\":0,\"NORMAL\":1},\"indices\":2}]}],\"buffers\":[{\"byteLength\":78}],\"bufferViews\":[{\"buffer\":0,\"byteOffset\":0,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":36,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":72,\"byteLength\":6}],\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":1,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":2,\"componentType\":5123,\"count\":3,\"type\":\"SCALAR\"}]}"
  assert_true(
    @v4_gltf.decode_gltf_v6(mixed_json, [bin])
    is Err(@v4_gltf.InvalidTransform(_)),
  )
}

// =============================================================================
// SWB6-073: Sparse-vs-Dense Equivalence (Dense Base + Omitted Zero Base) & Bounds
// =============================================================================

///|
test "SWB6-073: sparse-vs-dense equivalence (dense base and zero-base morph) plus sparse bounds refusal" {
  // Dense reference:
  // pos: (0,0,0), (2.5,-1.0,0.5), (0,1,0)  [36B @ 0]
  // morph delta: (0,0,0), (0,0,0), (0,0.25,0.75) [36B @ 36]
  // indices: [0,1,2] [6B @ 72]
  let dense_bin = FixedArray::make(78, b'\x00')
  v6t_write_f32_le(dense_bin, 12, 2.5)
  v6t_write_f32_le(dense_bin, 16, -1.0)
  v6t_write_f32_le(dense_bin, 20, 0.5)
  v6t_write_f32_le(dense_bin, 28, 1.0)
  v6t_write_f32_le(dense_bin, 64, 0.25)
  v6t_write_f32_le(dense_bin, 68, 0.75)
  v6t_write_u16_le(dense_bin, 72, 0)
  v6t_write_u16_le(dense_bin, 74, 1)
  v6t_write_u16_le(dense_bin, 76, 2)
  let dense_json = "{\"asset\":{\"version\":\"2.0\"},\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"name\":\"sp\",\"mesh\":0}],\"meshes\":[{\"name\":\"m0\",\"weights\":[0.5],\"primitives\":[{\"attributes\":{\"POSITION\":0},\"indices\":1,\"targets\":[{\"POSITION\":2}]}]}],\"buffers\":[{\"byteLength\":78}],\"bufferViews\":[{\"buffer\":0,\"byteOffset\":0,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":72,\"byteLength\":6},{\"buffer\":0,\"byteOffset\":36,\"byteLength\":36}],\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":1,\"componentType\":5123,\"count\":3,\"type\":\"SCALAR\"},{\"bufferView\":2,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"}]}"

  // Sparse twin:
  // bv0 [0..36): base positions with wrong vertex 1 = (99,99,99), overridden by sparse idx [1] -> (2.5,-1,0.5)
  // bv1 [36..42): indices [0,1,2]
  // bv2 [44..46): sparse pos index u16 [1]
  // bv3 [48..60): sparse pos value f32 (2.5,-1.0,0.5)
  // bv4 [60..61): sparse morph index u8 [2]
  // bv5 [64..76): sparse morph value f32 (0.0,0.25,0.75)  (morph accessor OMITS bufferView -> zero base!)
  let sp_bin = FixedArray::make(76, b'\x00')
  v6t_write_f32_le(sp_bin, 12, 99.0)
  v6t_write_f32_le(sp_bin, 16, 99.0)
  v6t_write_f32_le(sp_bin, 20, 99.0)
  v6t_write_f32_le(sp_bin, 28, 1.0)
  v6t_write_u16_le(sp_bin, 36, 0)
  v6t_write_u16_le(sp_bin, 38, 1)
  v6t_write_u16_le(sp_bin, 40, 2)
  v6t_write_u16_le(sp_bin, 44, 1)
  v6t_write_f32_le(sp_bin, 48, 2.5)
  v6t_write_f32_le(sp_bin, 52, -1.0)
  v6t_write_f32_le(sp_bin, 56, 0.5)
  sp_bin[60] = b'\x02'
  v6t_write_f32_le(sp_bin, 64, 0.0)
  v6t_write_f32_le(sp_bin, 68, 0.25)
  v6t_write_f32_le(sp_bin, 72, 0.75)

  let sparse_json = "{\"asset\":{\"version\":\"2.0\"},\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"name\":\"sp\",\"mesh\":0}],\"meshes\":[{\"name\":\"m0\",\"weights\":[0.5],\"primitives\":[{\"attributes\":{\"POSITION\":0},\"indices\":1,\"targets\":[{\"POSITION\":2}]}]}],\"buffers\":[{\"byteLength\":76}],\"bufferViews\":[{\"buffer\":0,\"byteOffset\":0,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":36,\"byteLength\":6},{\"buffer\":0,\"byteOffset\":44,\"byteLength\":2},{\"buffer\":0,\"byteOffset\":48,\"byteLength\":12},{\"buffer\":0,\"byteOffset\":60,\"byteLength\":1},{\"buffer\":0,\"byteOffset\":64,\"byteLength\":12}],\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\",\"sparse\":{\"count\":1,\"indices\":{\"bufferView\":2,\"byteOffset\":0,\"componentType\":5123},\"values\":{\"bufferView\":3,\"byteOffset\":0}}},{\"bufferView\":1,\"componentType\":5123,\"count\":3,\"type\":\"SCALAR\"},{\"componentType\":5126,\"count\":3,\"type\":\"VEC3\",\"sparse\":{\"count\":1,\"indices\":{\"bufferView\":4,\"byteOffset\":0,\"componentType\":5121},\"values\":{\"bufferView\":5,\"byteOffset\":0}}}]}"

  let a_dense = match
    @v4_gltf.decode_glb_v6(v6t_pack_glb(dense_json, Bytes::from_array(dense_bin))) {
    Ok(a) => a
    Err(e) => fail("dense failed: \{@v4_gltf.classify_refusal(e).reason}")
  }
  let a_sparse = match
    @v4_gltf.decode_glb_v6(v6t_pack_glb(sparse_json, Bytes::from_array(sp_bin))) {
    Ok(a) => a
    Err(e) => fail("sparse failed: \{@v4_gltf.classify_refusal(e).reason}")
  }

  assert_eq(
    a_sparse.meshes[0].primitives[0].positions,
    a_dense.meshes[0].primitives[0].positions,
  )
  assert_eq(
    a_sparse.meshes[0].primitives[0].morph_targets[0].position_deltas,
    a_dense.meshes[0].primitives[0].morph_targets[0].position_deltas,
  )
  assert_eq(a_sparse.canonical_digest, a_dense.canonical_digest)

  // Negative controls:
  // 1. V4Core rejects sparse accessors
  assert_true(
    @v4_gltf.decode_glb_v6(
      v6t_pack_glb(sparse_json, Bytes::from_array(sp_bin)),
      profile=@v4_gltf.Profile::V4Core,
    )
    is Err(@v4_gltf.UnsupportedProfileFeature(_)),
  )
  // 2. Sparse index out of range (idx = 3 for count = 3)
  let bad_idx_bin = FixedArray::make(76, b'\x00')
  for i = 0; i < 76; i = i + 1 {
    bad_idx_bin[i] = sp_bin[i]
  }
  v6t_write_u16_le(bad_idx_bin, 44, 3)
  assert_true(
    @v4_gltf.decode_gltf_v6(sparse_json, [Bytes::from_array(bad_idx_bin)])
    is Err(@v4_gltf.OutOfBounds(_)),
  )
  // 3. Sparse count > accessor.count (count=4 > 3)
  let bad_cnt_json = "{\"asset\":{\"version\":\"2.0\"},\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"name\":\"sp\",\"mesh\":0}],\"meshes\":[{\"name\":\"m0\",\"primitives\":[{\"attributes\":{\"POSITION\":0},\"indices\":1}]}],\"buffers\":[{\"byteLength\":76}],\"bufferViews\":[{\"buffer\":0,\"byteOffset\":0,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":36,\"byteLength\":6},{\"buffer\":0,\"byteOffset\":44,\"byteLength\":8},{\"buffer\":0,\"byteOffset\":48,\"byteLength\":24}],\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\",\"sparse\":{\"count\":4,\"indices\":{\"bufferView\":2,\"componentType\":5123},\"values\":{\"bufferView\":3}}},{\"bufferView\":1,\"componentType\":5123,\"count\":3,\"type\":\"SCALAR\"}]}"
  assert_true(
    @v4_gltf.decode_gltf_v6(bad_cnt_json, [Bytes::from_array(sp_bin)])
    is Err(@v4_gltf.OutOfBounds(_)),
  )
  // 4. Non-increasing sparse indices ([1, 1])
  let dup_idx_bin = FixedArray::make(84, b'\x00')
  v6t_write_u16_le(dup_idx_bin, 36, 0)
  v6t_write_u16_le(dup_idx_bin, 38, 1)
  v6t_write_u16_le(dup_idx_bin, 40, 2)
  v6t_write_u16_le(dup_idx_bin, 44, 1)
  v6t_write_u16_le(dup_idx_bin, 46, 1)
  let dup_idx_json = "{\"asset\":{\"version\":\"2.0\"},\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"name\":\"sp\",\"mesh\":0}],\"meshes\":[{\"name\":\"m0\",\"primitives\":[{\"attributes\":{\"POSITION\":0},\"indices\":1}]}],\"buffers\":[{\"byteLength\":84}],\"bufferViews\":[{\"buffer\":0,\"byteOffset\":0,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":36,\"byteLength\":6},{\"buffer\":0,\"byteOffset\":44,\"byteLength\":4},{\"buffer\":0,\"byteOffset\":48,\"byteLength\":24}],\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\",\"sparse\":{\"count\":2,\"indices\":{\"bufferView\":2,\"componentType\":5123},\"values\":{\"bufferView\":3}}},{\"bufferView\":1,\"componentType\":5123,\"count\":3,\"type\":\"SCALAR\"}]}"
  assert_true(
    @v4_gltf.decode_gltf_v6(dup_idx_json, [Bytes::from_array(dup_idx_bin)])
    is Err(@v4_gltf.OutOfBounds(_)),
  )
}

// =============================================================================
// SWB6-073: Non-Indexed Triangles vs Indexed Twins (Shared-Vertex Quad Parity)
// =============================================================================

///|
test "SWB6-073: non-indexed triangles synthesize sequential indices and match indexed quad twin digest" {
  // Indexed quad: 4 vertices + 6 indices [0,1,2, 0,2,3] = 48 + 12 = 60B
  let idx_bin = FixedArray::make(60, b'\x00')
  // v0=(0,0,0), v1=(1,0,0), v2=(1,1,0), v3=(0,1,0)
  v6t_write_f32_le(idx_bin, 12, 1.0)
  v6t_write_f32_le(idx_bin, 24, 1.0)
  v6t_write_f32_le(idx_bin, 28, 1.0)
  v6t_write_f32_le(idx_bin, 40, 1.0)
  v6t_write_u16_le(idx_bin, 48, 0)
  v6t_write_u16_le(idx_bin, 50, 1)
  v6t_write_u16_le(idx_bin, 52, 2)
  v6t_write_u16_le(idx_bin, 54, 0)
  v6t_write_u16_le(idx_bin, 56, 2)
  v6t_write_u16_le(idx_bin, 58, 3)

  // Non-indexed quad: 6 vertices [v0,v1,v2, v0,v2,v3] = 72B, NO indices field
  let nonidx_bin = FixedArray::make(72, b'\x00')
  v6t_write_f32_le(nonidx_bin, 12, 1.0) // v1
  v6t_write_f32_le(nonidx_bin, 24, 1.0) // v2
  v6t_write_f32_le(nonidx_bin, 28, 1.0)
  // v0 at 36..48 is (0,0,0)
  v6t_write_f32_le(nonidx_bin, 48, 1.0) // v2
  v6t_write_f32_le(nonidx_bin, 52, 1.0)
  v6t_write_f32_le(nonidx_bin, 64, 1.0) // v3

  let idx_json = "{\"asset\":{\"version\":\"2.0\"},\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"name\":\"quad\",\"mesh\":0}],\"meshes\":[{\"name\":\"q\",\"primitives\":[{\"attributes\":{\"POSITION\":0},\"indices\":1}]}],\"buffers\":[{\"byteLength\":60}],\"bufferViews\":[{\"buffer\":0,\"byteOffset\":0,\"byteLength\":48},{\"buffer\":0,\"byteOffset\":48,\"byteLength\":12}],\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":4,\"type\":\"VEC3\"},{\"bufferView\":1,\"componentType\":5123,\"count\":6,\"type\":\"SCALAR\"}]}"
  let nonidx_json = "{\"asset\":{\"version\":\"2.0\"},\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"name\":\"quad\",\"mesh\":0}],\"meshes\":[{\"name\":\"q\",\"primitives\":[{\"attributes\":{\"POSITION\":0}}]}],\"buffers\":[{\"byteLength\":72}],\"bufferViews\":[{\"buffer\":0,\"byteOffset\":0,\"byteLength\":72}],\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":6,\"type\":\"VEC3\"}]}"

  let a_idx = match
    @v4_gltf.decode_glb_v6(v6t_pack_glb(idx_json, Bytes::from_array(idx_bin))) {
    Ok(a) => a
    Err(e) => fail("indexed quad failed: \{@v4_gltf.classify_refusal(e).reason}")
  }
  let a_non = match
    @v4_gltf.decode_glb_v6(
      v6t_pack_glb(nonidx_json, Bytes::from_array(nonidx_bin)),
    ) {
    Ok(a) => a
    Err(e) =>
      fail("non-indexed quad failed: \{@v4_gltf.classify_refusal(e).reason}")
  }

  let p_non = a_non.meshes[0].primitives[0]
  assert_eq(a_idx.meshes[0].primitives[0].is_indexed, true)
  assert_eq(p_non.is_indexed, false)
  assert_eq(p_non.indices, [0, 1, 2, 3, 4, 5])
  assert_eq(p_non.triangle_count, 2)
  assert_eq(a_idx.canonical_digest, a_non.canonical_digest)

  // Negative controls:
  // 1. V4Core still rejects non-indexed primitives
  assert_true(
    @v4_gltf.decode_glb_v6(
      v6t_pack_glb(nonidx_json, Bytes::from_array(nonidx_bin)),
      profile=@v4_gltf.Profile::V4Core,
    )
    is Err(@v4_gltf.UnsupportedProfileFeature(_)),
  )
  // 2. Non-indexed primitive with 4 vertices (not multiple of 3) refused
  let bad_nonidx_json = "{\"asset\":{\"version\":\"2.0\"},\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"name\":\"bad\",\"mesh\":0}],\"meshes\":[{\"name\":\"q\",\"primitives\":[{\"attributes\":{\"POSITION\":0}}]}],\"buffers\":[{\"byteLength\":48}],\"bufferViews\":[{\"buffer\":0,\"byteOffset\":0,\"byteLength\":48}],\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":4,\"type\":\"VEC3\"}]}"
  assert_true(
    @v4_gltf.decode_gltf_v6(bad_nonidx_json, [Bytes::from_array(idx_bin)])
    is Err(@v4_gltf.BadAttributeFormat(_)),
  )
}

// =============================================================================
// SWB6-073: Unnamed Animation Clips Synthetic Naming
// =============================================================================

///|
test "SWB6-073: unnamed and empty-name animation clips assign clip_<index> in V6Unified and refuse in V4Core" {
  // pos 36B @0, indices 6B @36, anim times [0,1] 8B @44, trans [(0,0,0),(2,4,6)] 24B @52 -> total 76B
  let bin = FixedArray::make(76, b'\x00')
  v6t_write_f32_le(bin, 12, 1.0)
  v6t_write_f32_le(bin, 28, 1.0)
  v6t_write_u16_le(bin, 36, 0)
  v6t_write_u16_le(bin, 38, 1)
  v6t_write_u16_le(bin, 40, 2)
  v6t_write_f32_le(bin, 44, 0.0)
  v6t_write_f32_le(bin, 48, 1.0)
  v6t_write_f32_le(bin, 64, 2.0)
  v6t_write_f32_le(bin, 68, 4.0)
  v6t_write_f32_le(bin, 72, 6.0)

  let json = "{\"asset\":{\"version\":\"2.0\"},\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"name\":\"mover\",\"mesh\":0}],\"meshes\":[{\"name\":\"m0\",\"primitives\":[{\"attributes\":{\"POSITION\":0},\"indices\":1}]}],\"animations\":[{\"samplers\":[{\"input\":2,\"output\":3,\"interpolation\":\"LINEAR\"}],\"channels\":[{\"sampler\":0,\"target\":{\"node\":0,\"path\":\"translation\"}}]},{\"name\":\"\",\"samplers\":[{\"input\":2,\"output\":3,\"interpolation\":\"STEP\"}],\"channels\":[{\"sampler\":0,\"target\":{\"node\":0,\"path\":\"translation\"}}]}],\"buffers\":[{\"byteLength\":76}],\"bufferViews\":[{\"buffer\":0,\"byteOffset\":0,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":36,\"byteLength\":6},{\"buffer\":0,\"byteOffset\":44,\"byteLength\":8},{\"buffer\":0,\"byteOffset\":52,\"byteLength\":24}],\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":1,\"componentType\":5123,\"count\":3,\"type\":\"SCALAR\"},{\"bufferView\":2,\"componentType\":5126,\"count\":2,\"type\":\"SCALAR\"},{\"bufferView\":3,\"componentType\":5126,\"count\":2,\"type\":\"VEC3\"}]}"
  let glb = v6t_pack_glb(json, Bytes::from_array(bin))

  let asset = match @v4_gltf.decode_glb_v6(glb) {
    Ok(a) => a
    Err(e) =>
      fail("unnamed clips failed in V6Unified: \{@v4_gltf.classify_refusal(e).reason}")
  }
  assert_eq(asset.clips.length(), 2)
  assert_eq(asset.clips[0].clip_id, "clip_0")
  assert_eq(asset.clips[1].clip_id, "clip_1")

  let poses = match @v4_gltf.sample_normalized_clip_v6(asset, "clip_0", 0.5) {
    Ok(ps) => ps
    Err(e) => fail("clip_0 sample failed: \{@v4_gltf.classify_refusal(e).reason}")
  }
  assert_true(v6t_approx(poses[0].trs.translation.x, 1.0))
  assert_true(v6t_approx(poses[0].trs.translation.y, 2.0))
  assert_true(v6t_approx(poses[0].trs.translation.z, 3.0))

  // Strict V4Core still rejects unnamed clips
  assert_true(
    @v4_gltf.decode_glb_asset(glb) is Err(@v4_gltf.InvalidClipIdentity(_)),
  )
}

// =============================================================================
// SWB6-074: Meshopt Decompression Parity + Corrupted/Filter/Oversized Refusals
// =============================================================================

///|
test "SWB6-074: Meshopt vertex/index decompression parity in GLB and external glTF plus corrupted-byte, altered-filter, and cap refusals" {
  let raw_bin = v6t_make_triangle_bin()
  let pos_raw = raw_bin[0:36].to_owned()
  let norm_raw = raw_bin[36:72].to_owned()
  let idx_raw = raw_bin[72:78].to_owned()

  let enc_pos = match @v4_gltf.encode_meshopt_vertex_buffer(pos_raw, 3, 12) {
    Ok(b) => b
    Err(e) => fail("encode pos failed: \{@v4_gltf.classify_refusal(e).reason}")
  }
  let enc_norm = match @v4_gltf.encode_meshopt_vertex_buffer(norm_raw, 3, 12) {
    Ok(b) => b
    Err(e) => fail("encode norm failed: \{@v4_gltf.classify_refusal(e).reason}")
  }
  let enc_idx = match
    @v4_gltf.encode_meshopt_index_buffer(
      idx_raw,
      3,
      2,
      @v4_gltf.V4MeshoptMode::Triangles,
    ) {
    Ok(b) => b
    Err(e) => fail("encode idx failed: \{@v4_gltf.classify_refusal(e).reason}")
  }

  let off0 = 0
  let off1 = enc_pos.length()
  let off2 = off1 + enc_norm.length()
  let mo_total = off2 + enc_idx.length()
  let mo_buf = FixedArray::make(mo_total, b'\x00')
  for i = 0; i < enc_pos.length(); i = i + 1 {
    mo_buf[off0 + i] = enc_pos[i]
  }
  for i = 0; i < enc_norm.length(); i = i + 1 {
    mo_buf[off1 + i] = enc_norm[i]
  }
  for i = 0; i < enc_idx.length(); i = i + 1 {
    mo_buf[off2 + i] = enc_idx[i]
  }
  let mo_bytes = Bytes::from_array(mo_buf)

  let ref_json = "{\"asset\":{\"version\":\"2.0\"},\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"name\":\"m\",\"mesh\":0}],\"meshes\":[{\"name\":\"mesh0\",\"primitives\":[{\"attributes\":{\"POSITION\":0,\"NORMAL\":1},\"indices\":2}]}],\"buffers\":[{\"byteLength\":78}],\"bufferViews\":[{\"buffer\":0,\"byteOffset\":0,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":36,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":72,\"byteLength\":6}],\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":1,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":2,\"componentType\":5123,\"count\":3,\"type\":\"SCALAR\"}]}"
  let mo_json = "{\"asset\":{\"version\":\"2.0\"},\"extensionsUsed\":[\"EXT_meshopt_compression\"],\"extensionsRequired\":[\"EXT_meshopt_compression\"],\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"name\":\"m\",\"mesh\":0}],\"meshes\":[{\"name\":\"mesh0\",\"primitives\":[{\"attributes\":{\"POSITION\":0,\"NORMAL\":1},\"indices\":2}]}],\"buffers\":[{\"byteLength\":\{mo_total}},{\"byteLength\":78,\"extensions\":{\"EXT_meshopt_compression\":{\"fallback\":true}}}],\"bufferViews\":[{\"buffer\":1,\"byteOffset\":0,\"byteLength\":36,\"extensions\":{\"EXT_meshopt_compression\":{\"buffer\":0,\"byteOffset\":\{off0},\"byteLength\":\{enc_pos.length()},\"byteStride\":12,\"count\":3,\"mode\":\"ATTRIBUTES\",\"filter\":\"NONE\"}}},{\"buffer\":1,\"byteOffset\":36,\"byteLength\":36,\"extensions\":{\"EXT_meshopt_compression\":{\"buffer\":0,\"byteOffset\":\{off1},\"byteLength\":\{enc_norm.length()},\"byteStride\":12,\"count\":3,\"mode\":\"ATTRIBUTES\",\"filter\":\"NONE\"}}},{\"buffer\":1,\"byteOffset\":72,\"byteLength\":6,\"extensions\":{\"EXT_meshopt_compression\":{\"buffer\":0,\"byteOffset\":\{off2},\"byteLength\":\{enc_idx.length()},\"byteStride\":2,\"count\":3,\"mode\":\"TRIANGLES\"}}}],\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":1,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":2,\"componentType\":5123,\"count\":3,\"type\":\"SCALAR\"}]}"

  let a_ref = match @v4_gltf.decode_glb_v6(v6t_pack_glb(ref_json, raw_bin)) {
    Ok(a) => a
    Err(e) => fail("ref failed: \{@v4_gltf.classify_refusal(e).reason}")
  }
  let a_mo_glb = match @v4_gltf.decode_glb_v6(v6t_pack_glb(mo_json, mo_bytes)) {
    Ok(a) => a
    Err(e) => fail("meshopt GLB failed: \{@v4_gltf.classify_refusal(e).reason}")
  }
  let a_mo_gltf = match @v4_gltf.decode_gltf_v6(mo_json, [mo_bytes]) {
    Ok(a) => a
    Err(e) =>
      fail("meshopt external glTF failed: \{@v4_gltf.classify_refusal(e).reason}")
  }

  assert_eq(a_mo_glb.canonical_digest, a_ref.canonical_digest)
  assert_eq(a_mo_gltf.canonical_digest, a_ref.canonical_digest)
  assert_eq(
    a_mo_glb.meshes[0].primitives[0].positions,
    a_ref.meshes[0].primitives[0].positions,
  )
  assert_eq(
    a_mo_glb.meshes[0].primitives[0].indices,
    a_ref.meshes[0].primitives[0].indices,
  )

  // Negative controls (SWB6-074):
  // 1. Altered filter tag (OCTAHEDRAL invalid on stride 12)
  let bad_filter_json = "{\"asset\":{\"version\":\"2.0\"},\"extensionsUsed\":[\"EXT_meshopt_compression\"],\"extensionsRequired\":[\"EXT_meshopt_compression\"],\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"name\":\"m\",\"mesh\":0}],\"meshes\":[{\"name\":\"mesh0\",\"primitives\":[{\"attributes\":{\"POSITION\":0,\"NORMAL\":1},\"indices\":2}]}],\"buffers\":[{\"byteLength\":\{mo_total}},{\"byteLength\":78,\"extensions\":{\"EXT_meshopt_compression\":{\"fallback\":true}}}],\"bufferViews\":[{\"buffer\":1,\"byteOffset\":0,\"byteLength\":36,\"extensions\":{\"EXT_meshopt_compression\":{\"buffer\":0,\"byteOffset\":\{off0},\"byteLength\":\{enc_pos.length()},\"byteStride\":12,\"count\":3,\"mode\":\"ATTRIBUTES\",\"filter\":\"OCTAHEDRAL\"}}},{\"buffer\":1,\"byteOffset\":36,\"byteLength\":36,\"extensions\":{\"EXT_meshopt_compression\":{\"buffer\":0,\"byteOffset\":\{off1},\"byteLength\":\{enc_norm.length()},\"byteStride\":12,\"count\":3,\"mode\":\"ATTRIBUTES\",\"filter\":\"NONE\"}}},{\"buffer\":1,\"byteOffset\":72,\"byteLength\":6,\"extensions\":{\"EXT_meshopt_compression\":{\"buffer\":0,\"byteOffset\":\{off2},\"byteLength\":\{enc_idx.length()},\"byteStride\":2,\"count\":3,\"mode\":\"TRIANGLES\"}}}],\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":1,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":2,\"componentType\":5123,\"count\":3,\"type\":\"SCALAR\"}]}"
  assert_true(
    @v4_gltf.decode_gltf_v6(bad_filter_json, [mo_bytes])
    is Err(@v4_gltf.MeshoptDecodeFailed(_)),
  )

  // 2. Corrupted single encoded header/payload byte
  let corrupt_buf = FixedArray::make(mo_total, b'\x00')
  for i = 0; i < mo_total; i = i + 1 {
    corrupt_buf[i] = mo_bytes[i]
  }
  corrupt_buf[0] = (corrupt_buf[0].to_int() ^ 0x55).to_byte()
  assert_true(
    @v4_gltf.decode_gltf_v6(mo_json, [Bytes::from_array(corrupt_buf)])
    is Err(@v4_gltf.MeshoptDecodeFailed(_)),
  )

  // 3. Oversized decompressed byte cap (count * byteStride > declared bufferView byteLength)
  let cap_json = "{\"asset\":{\"version\":\"2.0\"},\"extensionsUsed\":[\"EXT_meshopt_compression\"],\"extensionsRequired\":[\"EXT_meshopt_compression\"],\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"name\":\"m\",\"mesh\":0}],\"meshes\":[{\"name\":\"mesh0\",\"primitives\":[{\"attributes\":{\"POSITION\":0,\"NORMAL\":1},\"indices\":2}]}],\"buffers\":[{\"byteLength\":\{mo_total}},{\"byteLength\":78,\"extensions\":{\"EXT_meshopt_compression\":{\"fallback\":true}}}],\"bufferViews\":[{\"buffer\":1,\"byteOffset\":0,\"byteLength\":24,\"extensions\":{\"EXT_meshopt_compression\":{\"buffer\":0,\"byteOffset\":\{off0},\"byteLength\":\{enc_pos.length()},\"byteStride\":12,\"count\":3,\"mode\":\"ATTRIBUTES\",\"filter\":\"NONE\"}}},{\"buffer\":1,\"byteOffset\":36,\"byteLength\":36,\"extensions\":{\"EXT_meshopt_compression\":{\"buffer\":0,\"byteOffset\":\{off1},\"byteLength\":\{enc_norm.length()},\"byteStride\":12,\"count\":3,\"mode\":\"ATTRIBUTES\",\"filter\":\"NONE\"}}},{\"buffer\":1,\"byteOffset\":72,\"byteLength\":6,\"extensions\":{\"EXT_meshopt_compression\":{\"buffer\":0,\"byteOffset\":\{off2},\"byteLength\":\{enc_idx.length()},\"byteStride\":2,\"count\":3,\"mode\":\"TRIANGLES\"}}}],\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":1,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":2,\"componentType\":5123,\"count\":3,\"type\":\"SCALAR\"}]}"
  assert_true(
    @v4_gltf.decode_gltf_v6(cap_json, [mo_bytes])
    is Err(@v4_gltf.ArithmeticOverflow(_)),
  )
}

// =============================================================================
// SWB6-079: KHR_mesh_quantization Normalization Flag Preservation & Negative Control
// =============================================================================

///|
test "SWB6-079: KHR_mesh_quantization preserves componentType and normalized flag and detects dropped normalization" {
  // Float reference twin: pos=[(0,0,0),(1,0,0),(0,1,0)], norm=[(0,0,1)x3], uv=[(0,0),(1,0),(0,1)], idx=[0,1,2]
  let ref_bin = FixedArray::make(102, b'\x00')
  v6t_write_f32_le(ref_bin, 12, 1.0)
  v6t_write_f32_le(ref_bin, 28, 1.0)
  for v = 0; v < 3; v = v + 1 {
    v6t_write_f32_le(ref_bin, 44 + v * 12, 1.0)
  }
  v6t_write_f32_le(ref_bin, 80, 1.0)
  v6t_write_f32_le(ref_bin, 92, 1.0)
  v6t_write_u16_le(ref_bin, 96, 0)
  v6t_write_u16_le(ref_bin, 98, 1)
  v6t_write_u16_le(ref_bin, 100, 2)

  let ref_json = "{\"asset\":{\"version\":\"2.0\"},\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"name\":\"q\",\"mesh\":0}],\"meshes\":[{\"name\":\"m0\",\"primitives\":[{\"attributes\":{\"POSITION\":0,\"NORMAL\":1,\"TEXCOORD_0\":2},\"indices\":3}]}],\"buffers\":[{\"byteLength\":102}],\"bufferViews\":[{\"buffer\":0,\"byteOffset\":0,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":36,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":72,\"byteLength\":24},{\"buffer\":0,\"byteOffset\":96,\"byteLength\":6}],\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":1,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":2,\"componentType\":5126,\"count\":3,\"type\":\"VEC2\"},{\"bufferView\":3,\"componentType\":5123,\"count\":3,\"type\":\"SCALAR\"}]}"

  // Quantized twin:
  // bv0 [0..24) stride=8: POSITION VEC3 SHORT (5122) normalized -> (0,0,0), (32767,0,0), (0,32767,0)
  // bv1 [24..36) stride=4: NORMAL VEC3 BYTE (5120) normalized -> (0,0,127) x 3
  // bv2 [36..48): TEXCOORD_0 VEC2 UNSIGNED_SHORT (5123) normalized -> (0,0), (65535,0), (0,65535)
  // bv3 [48..54): indices u16 [0,1,2]
  let q_bin = FixedArray::make(54, b'\x00')
  v6t_write_i16_le(q_bin, 8, 32767)
  v6t_write_i16_le(q_bin, 18, 32767)
  q_bin[26] = b'\x7F'
  q_bin[30] = b'\x7F'
  q_bin[34] = b'\x7F'
  v6t_write_u16_le(q_bin, 40, 65535)
  v6t_write_u16_le(q_bin, 46, 65535)
  v6t_write_u16_le(q_bin, 48, 0)
  v6t_write_u16_le(q_bin, 50, 1)
  v6t_write_u16_le(q_bin, 52, 2)

  let q_norm_json = "{\"asset\":{\"version\":\"2.0\"},\"extensionsUsed\":[\"KHR_mesh_quantization\"],\"extensionsRequired\":[\"KHR_mesh_quantization\"],\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"name\":\"q\",\"mesh\":0}],\"meshes\":[{\"name\":\"m0\",\"primitives\":[{\"attributes\":{\"POSITION\":0,\"NORMAL\":1,\"TEXCOORD_0\":2},\"indices\":3}]}],\"buffers\":[{\"byteLength\":54}],\"bufferViews\":[{\"buffer\":0,\"byteOffset\":0,\"byteLength\":24,\"byteStride\":8},{\"buffer\":0,\"byteOffset\":24,\"byteLength\":12,\"byteStride\":4},{\"buffer\":0,\"byteOffset\":36,\"byteLength\":12},{\"buffer\":0,\"byteOffset\":48,\"byteLength\":6}],\"accessors\":[{\"bufferView\":0,\"componentType\":5122,\"normalized\":true,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":1,\"componentType\":5120,\"normalized\":true,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":2,\"componentType\":5123,\"normalized\":true,\"count\":3,\"type\":\"VEC2\"},{\"bufferView\":3,\"componentType\":5123,\"count\":3,\"type\":\"SCALAR\"}]}"

  // Negative control: normalized flag dropped on POSITION
  let q_unnorm_json = "{\"asset\":{\"version\":\"2.0\"},\"extensionsUsed\":[\"KHR_mesh_quantization\"],\"extensionsRequired\":[\"KHR_mesh_quantization\"],\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"name\":\"q\",\"mesh\":0}],\"meshes\":[{\"name\":\"m0\",\"primitives\":[{\"attributes\":{\"POSITION\":0,\"NORMAL\":1,\"TEXCOORD_0\":2},\"indices\":3}]}],\"buffers\":[{\"byteLength\":54}],\"bufferViews\":[{\"buffer\":0,\"byteOffset\":0,\"byteLength\":24,\"byteStride\":8},{\"buffer\":0,\"byteOffset\":24,\"byteLength\":12,\"byteStride\":4},{\"buffer\":0,\"byteOffset\":36,\"byteLength\":12},{\"buffer\":0,\"byteOffset\":48,\"byteLength\":6}],\"accessors\":[{\"bufferView\":0,\"componentType\":5122,\"normalized\":false,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":1,\"componentType\":5120,\"normalized\":true,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":2,\"componentType\":5123,\"normalized\":true,\"count\":3,\"type\":\"VEC2\"},{\"bufferView\":3,\"componentType\":5123,\"count\":3,\"type\":\"SCALAR\"}]}"

  let a_ref = match
    @v4_gltf.decode_gltf_v6(ref_json, [Bytes::from_array(ref_bin)]) {
    Ok(a) => a
    Err(e) => fail("float twin failed: \{@v4_gltf.classify_refusal(e).reason}")
  }
  let a_q = match
    @v4_gltf.decode_gltf_v6(q_norm_json, [Bytes::from_array(q_bin)]) {
    Ok(a) => a
    Err(e) =>
      fail("quantized normalized failed: \{@v4_gltf.classify_refusal(e).reason}")
  }
  let a_dropped = match
    @v4_gltf.decode_gltf_v6(q_unnorm_json, [Bytes::from_array(q_bin)]) {
    Ok(a) => a
    Err(e) =>
      fail("quantized unnormalized failed: \{@v4_gltf.classify_refusal(e).reason}")
  }

  let pq = a_q.meshes[0].primitives[0]
  assert_eq(pq.position_format.component_type, 5122)
  assert_eq(pq.position_format.normalized, true)
  match pq.normal_format {
    Some(nf) => {
      assert_eq(nf.component_type, 5120)
      assert_eq(nf.normalized, true)
    }
    None => fail("missing normal_format")
  }
  match pq.texcoord0_format {
    Some(tf) => {
      assert_eq(tf.component_type, 5123)
      assert_eq(tf.normalized, true)
    }
    None => fail("missing texcoord0_format")
  }
  // Decoded quantized attributes match float twin within tolerance and produce identical digest
  let pr = a_ref.meshes[0].primitives[0]
  for i = 0; i < pr.positions.length(); i = i + 1 {
    assert_true(v6t_approx(pq.positions[i], pr.positions[i]))
  }
  assert_eq(a_q.canonical_digest, a_ref.canonical_digest)

  // Dropped normalization flag is preserved as false and fails position/digest verification!
  let pd = a_dropped.meshes[0].primitives[0]
  assert_eq(pd.position_format.component_type, 5122)
  assert_eq(pd.position_format.normalized, false)
  assert_true(v6t_approx(pd.positions[3], 32767.0))
  assert_true(a_dropped.canonical_digest != a_ref.canonical_digest)
}

// =============================================================================
// SWB6-079: Full PBR Materials & All KHR Material Extensions + UV0/UV1 Transform
// =============================================================================

///|
test "SWB6-079: extracts full PBR materials, UV0/UV1, KHR_texture_transform, and all KHR_materials_* extensions" {
  // pos 36B @0, uv0 24B @36, uv1 24B @60, tangent 48B @84, color0 u8x4 12B @132, idx 6B @144 -> 150B
  let bin = FixedArray::make(150, b'\x00')
  v6t_write_f32_le(bin, 12, 1.0)
  v6t_write_f32_le(bin, 28, 1.0)
  v6t_write_f32_le(bin, 44, 1.0)
  v6t_write_f32_le(bin, 56, 1.0)
  v6t_write_f32_le(bin, 68, 0.5)
  v6t_write_f32_le(bin, 80, 0.5)
  for v = 0; v < 3; v = v + 1 {
    v6t_write_f32_le(bin, 84 + v * 16, 1.0)
    v6t_write_f32_le(bin, 96 + v * 16, 1.0)
    bin[132 + v * 4] = b'\xFF'
    bin[132 + v * 4 + 1] = b'\x80'
    bin[132 + v * 4 + 2] = b'\x00'
    bin[132 + v * 4 + 3] = b'\xFF'
  }
  v6t_write_u16_le(bin, 144, 0)
  v6t_write_u16_le(bin, 146, 1)
  v6t_write_u16_le(bin, 148, 2)

  let json = "{\"asset\":{\"version\":\"2.0\"},\"extensionsUsed\":[\"KHR_texture_transform\",\"KHR_materials_unlit\",\"KHR_materials_sheen\",\"KHR_materials_specular\",\"KHR_materials_clearcoat\",\"KHR_materials_transmission\",\"KHR_materials_volume\",\"KHR_materials_ior\",\"KHR_materials_emissive_strength\"],\"extensionsRequired\":[\"KHR_texture_transform\",\"KHR_materials_clearcoat\",\"KHR_materials_sheen\",\"KHR_materials_specular\",\"KHR_materials_transmission\",\"KHR_materials_volume\",\"KHR_materials_ior\",\"KHR_materials_emissive_strength\",\"KHR_materials_unlit\"],\"samplers\":[{\"magFilter\":9729,\"minFilter\":9987,\"wrapS\":33071,\"wrapT\":10497}],\"images\":[{\"name\":\"albedo_img\",\"mimeType\":\"image/png\",\"uri\":\"albedo.png\"},{\"name\":\"aux_img\",\"mimeType\":\"image/png\",\"uri\":\"aux.png\"}],\"textures\":[{\"name\":\"t0\",\"sampler\":0,\"source\":0},{\"name\":\"t1\",\"sampler\":0,\"source\":1}],\"materials\":[{\"name\":\"coat_glass\",\"pbrMetallicRoughness\":{\"baseColorFactor\":[0.8,0.6,0.4,0.9],\"metallicFactor\":0.25,\"roughnessFactor\":0.35,\"baseColorTexture\":{\"index\":0,\"texCoord\":0,\"extensions\":{\"KHR_texture_transform\":{\"offset\":[0.1,0.2],\"rotation\":0.5,\"scale\":[2.0,3.0],\"texCoord\":1}}},\"metallicRoughnessTexture\":{\"index\":1,\"texCoord\":1}},\"normalTexture\":{\"index\":1,\"texCoord\":0,\"scale\":0.75},\"occlusionTexture\":{\"index\":1,\"texCoord\":1,\"strength\":0.8},\"emissiveFactor\":[0.2,0.4,0.6],\"emissiveTexture\":{\"index\":0,\"texCoord\":0},\"alphaMode\":\"MASK\",\"alphaCutoff\":0.35,\"doubleSided\":true,\"extensions\":{\"KHR_materials_emissive_strength\":{\"emissiveStrength\":4.5},\"KHR_materials_ior\":{\"ior\":1.45},\"KHR_materials_clearcoat\":{\"clearcoatFactor\":0.9,\"clearcoatTexture\":{\"index\":1,\"texCoord\":0},\"clearcoatRoughnessFactor\":0.15,\"clearcoatRoughnessTexture\":{\"index\":1,\"texCoord\":1},\"clearcoatNormalTexture\":{\"index\":1,\"texCoord\":0,\"scale\":0.6}},\"KHR_materials_sheen\":{\"sheenColorFactor\":[0.9,0.5,0.2],\"sheenColorTexture\":{\"index\":0,\"texCoord\":0},\"sheenRoughnessFactor\":0.4,\"sheenRoughnessTexture\":{\"index\":1,\"texCoord\":1}},\"KHR_materials_specular\":{\"specularFactor\":0.85,\"specularTexture\":{\"index\":1,\"texCoord\":0},\"specularColorFactor\":[1.0,0.95,0.9],\"specularColorTexture\":{\"index\":0,\"texCoord\":1}},\"KHR_materials_transmission\":{\"transmissionFactor\":0.65,\"transmissionTexture\":{\"index\":1,\"texCoord\":0}},\"KHR_materials_volume\":{\"thicknessFactor\":1.2,\"thicknessTexture\":{\"index\":1,\"texCoord\":1},\"attenuationDistance\":4.0,\"attenuationColor\":[0.7,0.85,0.95]}}},{\"name\":\"unlit_ui\",\"alphaMode\":\"BLEND\",\"extensions\":{\"KHR_materials_unlit\":{}}}],\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"name\":\"pbr_node\",\"mesh\":0}],\"meshes\":[{\"name\":\"pbr_mesh\",\"primitives\":[{\"attributes\":{\"POSITION\":0,\"TEXCOORD_0\":1,\"TEXCOORD_1\":2,\"TANGENT\":3,\"COLOR_0\":4},\"indices\":5,\"material\":0}]}],\"buffers\":[{\"byteLength\":150}],\"bufferViews\":[{\"buffer\":0,\"byteOffset\":0,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":36,\"byteLength\":24},{\"buffer\":0,\"byteOffset\":60,\"byteLength\":24},{\"buffer\":0,\"byteOffset\":84,\"byteLength\":48},{\"buffer\":0,\"byteOffset\":132,\"byteLength\":12},{\"buffer\":0,\"byteOffset\":144,\"byteLength\":6}],\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":1,\"componentType\":5126,\"count\":3,\"type\":\"VEC2\"},{\"bufferView\":2,\"componentType\":5126,\"count\":3,\"type\":\"VEC2\"},{\"bufferView\":3,\"componentType\":5126,\"count\":3,\"type\":\"VEC4\"},{\"bufferView\":4,\"componentType\":5121,\"normalized\":true,\"count\":3,\"type\":\"VEC4\"},{\"bufferView\":5,\"componentType\":5123,\"count\":3,\"type\":\"SCALAR\"}]}"

  let asset = match @v4_gltf.decode_gltf_v6(json, [Bytes::from_array(bin)]) {
    Ok(a) => a
    Err(e) => fail("PBR decode failed: \{@v4_gltf.classify_refusal(e).reason}")
  }

  let prim = asset.meshes[0].primitives[0]
  assert_eq(prim.material_index, 0)
  assert_eq(prim.texcoords.length(), 6)
  assert_eq(prim.texcoords_1.length(), 6)
  assert_eq(prim.tangents.length(), 12)
  assert_eq(prim.colors.length(), 12)
  assert_true(v6t_approx(prim.colors[0], 1.0))

  assert_eq(asset.materials.length(), 2)
  let m0 = asset.materials[0]
  assert_eq(m0.name, "coat_glass")
  assert_true(v6t_approx(m0.base_color_r, 0.8))
  assert_true(v6t_approx(m0.base_color_a, 0.9))
  assert_true(v6t_approx(m0.metallic_factor, 0.25))
  assert_true(v6t_approx(m0.roughness_factor, 0.35))
  assert_true(v6t_approx(m0.normal_scale, 0.75))
  assert_true(v6t_approx(m0.occlusion_strength, 0.8))
  assert_true(v6t_approx(m0.emissive_factor.z, 0.6))
  assert_true(v6t_approx(m0.emissive_strength, 4.5))
  assert_true(v6t_approx(m0.ior, 1.45))
  assert_eq(m0.alpha_mode, @v4_gltf.V6AlphaMode::Mask)
  assert_true(v6t_approx(m0.alpha_cutoff, 0.35))
  assert_eq(m0.double_sided, true)
  assert_eq(m0.unlit, false)

  match m0.base_color_texture {
    Some(bct) => {
      assert_eq(bct.texture_index, 0)
      assert_eq(bct.base_tex_coord, 0)
      // KHR_texture_transform overrides texCoord to 1!
      assert_eq(bct.tex_coord, 1)
      match bct.transform {
        Some(tt) => {
          assert_true(v6t_approx(tt.offset_u, 0.1))
          assert_true(v6t_approx(tt.offset_v, 0.2))
          assert_true(v6t_approx(tt.rotation, 0.5))
          assert_true(v6t_approx(tt.scale_u, 2.0))
          assert_true(v6t_approx(tt.scale_v, 3.0))
          assert_eq(tt.tex_coord_override, Some(1))
        }
        None => fail("missing KHR_texture_transform")
      }
    }
    None => fail("missing base_color_texture")
  }

  match m0.clearcoat {
    Some(cc) => {
      assert_true(v6t_approx(cc.factor, 0.9))
      assert_true(v6t_approx(cc.roughness_factor, 0.15))
      assert_true(v6t_approx(cc.normal_scale, 0.6))
      assert_true(cc.texture is Some(_))
      assert_true(cc.roughness_texture is Some(_))
      assert_true(cc.normal_texture is Some(_))
    }
    None => fail("missing clearcoat")
  }
  match m0.sheen {
    Some(sh) => {
      assert_true(v6t_approx(sh.color_factor.x, 0.9))
      assert_true(v6t_approx(sh.roughness_factor, 0.4))
      assert_true(sh.color_texture is Some(_))
      assert_true(sh.roughness_texture is Some(_))
    }
    None => fail("missing sheen")
  }
  match m0.specular {
    Some(sp) => {
      assert_true(v6t_approx(sp.factor, 0.85))
      assert_true(v6t_approx(sp.color_factor.z, 0.9))
      assert_true(sp.texture is Some(_))
      assert_true(sp.color_texture is Some(_))
    }
    None => fail("missing specular")
  }
  match m0.transmission {
    Some(tr) => {
      assert_true(v6t_approx(tr.factor, 0.65))
      assert_true(tr.texture is Some(_))
    }
    None => fail("missing transmission")
  }
  match m0.volume {
    Some(vol) => {
      assert_true(v6t_approx(vol.thickness_factor, 1.2))
      assert_true(v6t_approx(vol.attenuation_distance, 4.0))
      assert_true(v6t_approx(vol.attenuation_color.z, 0.95))
      assert_true(vol.thickness_texture is Some(_))
    }
    None => fail("missing volume")
  }

  let m1 = asset.materials[1]
  assert_eq(m1.unlit, true)
  assert_eq(m1.alpha_mode, @v4_gltf.V6AlphaMode::Blend)
}

// =============================================================================
// SWB6-079: KHR_lights_punctual, EXT_mesh_gpu_instancing, WebP/AVIF/BasisU
// =============================================================================

///|
test "SWB6-079: KHR_lights_punctual, EXT_mesh_gpu_instancing, and WebP/AVIF/BasisU extension-only texture resolution" {
  // pos 36B @0, idx 6B @36, inst T (2xVEC3 f32 = 24B @44), inst R (2xVEC4 SHORT norm = 16B @68), inst S (2xVEC3 f32 = 24B @84) -> 108B
  let bin = FixedArray::make(108, b'\x00')
  v6t_write_f32_le(bin, 12, 1.0)
  v6t_write_f32_le(bin, 28, 1.0)
  v6t_write_u16_le(bin, 36, 0)
  v6t_write_u16_le(bin, 38, 1)
  v6t_write_u16_le(bin, 40, 2)
  // Instance 0: T=(1,2,3), R=(0,0,0,1), S=(1,1,1)
  v6t_write_f32_le(bin, 44, 1.0)
  v6t_write_f32_le(bin, 48, 2.0)
  v6t_write_f32_le(bin, 52, 3.0)
  // Instance 1: T=(-4,5,6), R=(0,0.7071,0,0.7071), S=(2,3,4)
  v6t_write_f32_le(bin, 56, -4.0)
  v6t_write_f32_le(bin, 60, 5.0)
  v6t_write_f32_le(bin, 64, 6.0)
  // R0 normalized SHORT (0,0,0,32767)
  v6t_write_i16_le(bin, 74, 32767)
  // R1 normalized SHORT (0,23170,0,23170)
  v6t_write_i16_le(bin, 78, 23170)
  v6t_write_i16_le(bin, 82, 23170)
  // S0=(1,1,1), S1=(2,3,4)
  v6t_write_f32_le(bin, 84, 1.0)
  v6t_write_f32_le(bin, 88, 1.0)
  v6t_write_f32_le(bin, 92, 1.0)
  v6t_write_f32_le(bin, 96, 2.0)
  v6t_write_f32_le(bin, 100, 3.0)
  v6t_write_f32_le(bin, 104, 4.0)

  let json = "{\"asset\":{\"version\":\"2.0\"},\"extensionsUsed\":[\"KHR_lights_punctual\",\"EXT_mesh_gpu_instancing\",\"EXT_texture_webp\",\"EXT_texture_avif\",\"KHR_texture_basisu\"],\"extensionsRequired\":[\"KHR_lights_punctual\",\"EXT_mesh_gpu_instancing\",\"EXT_texture_webp\",\"EXT_texture_avif\",\"KHR_texture_basisu\"],\"extensions\":{\"KHR_lights_punctual\":{\"lights\":[{\"name\":\"sun\",\"type\":\"directional\",\"color\":[1.0,0.95,0.9],\"intensity\":3.5},{\"name\":\"lamp\",\"type\":\"point\",\"color\":[1.0,0.8,0.5],\"intensity\":12.0,\"range\":15.0},{\"name\":\"spot0\",\"type\":\"spot\",\"color\":[0.5,0.8,1.0],\"intensity\":20.0,\"range\":25.0,\"spot\":{\"innerConeAngle\":0.2,\"outerConeAngle\":0.6}}]}},\"images\":[{\"name\":\"png_fallback\",\"mimeType\":\"image/png\",\"uri\":\"base.png\"},{\"name\":\"img_webp\",\"mimeType\":\"image/webp\",\"uri\":\"tex.webp\"},{\"name\":\"img_avif\",\"mimeType\":\"image/avif\",\"uri\":\"tex.avif\"},{\"name\":\"img_ktx2\",\"mimeType\":\"image/ktx2\",\"uri\":\"tex.ktx2\"}],\"textures\":[{\"name\":\"webp_with_fallback\",\"source\":0,\"extensions\":{\"EXT_texture_webp\":{\"source\":1}}},{\"name\":\"webp_only\",\"extensions\":{\"EXT_texture_webp\":{\"source\":1}}},{\"name\":\"avif_only\",\"extensions\":{\"EXT_texture_avif\":{\"source\":2}}},{\"name\":\"basisu_only\",\"extensions\":{\"KHR_texture_basisu\":{\"source\":3}}}],\"scenes\":[{\"nodes\":[0,1,2,3]}],\"nodes\":[{\"name\":\"inst_mesh\",\"mesh\":0,\"extensions\":{\"EXT_mesh_gpu_instancing\":{\"attributes\":{\"TRANSLATION\":2,\"ROTATION\":3,\"SCALE\":4}}}},{\"name\":\"sun_node\",\"extensions\":{\"KHR_lights_punctual\":{\"light\":0}}},{\"name\":\"lamp_node\",\"extensions\":{\"KHR_lights_punctual\":{\"light\":1}}},{\"name\":\"spot_node\",\"extensions\":{\"KHR_lights_punctual\":{\"light\":2}}}],\"meshes\":[{\"name\":\"m0\",\"primitives\":[{\"attributes\":{\"POSITION\":0},\"indices\":1}]}],\"buffers\":[{\"byteLength\":108}],\"bufferViews\":[{\"buffer\":0,\"byteOffset\":0,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":36,\"byteLength\":6},{\"buffer\":0,\"byteOffset\":44,\"byteLength\":24},{\"buffer\":0,\"byteOffset\":68,\"byteLength\":16},{\"buffer\":0,\"byteOffset\":84,\"byteLength\":24}],\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":1,\"componentType\":5123,\"count\":3,\"type\":\"SCALAR\"},{\"bufferView\":2,\"componentType\":5126,\"count\":2,\"type\":\"VEC3\"},{\"bufferView\":3,\"componentType\":5122,\"normalized\":true,\"count\":2,\"type\":\"VEC4\"},{\"bufferView\":4,\"componentType\":5126,\"count\":2,\"type\":\"VEC3\"}]}"

  let asset = match @v4_gltf.decode_gltf_v6(json, [Bytes::from_array(bin)]) {
    Ok(a) => a
    Err(e) =>
      fail("SWB6-079 extensions decode failed: \{@v4_gltf.classify_refusal(e).reason}")
  }

  // Punctual lights
  assert_eq(asset.lights.length(), 3)
  assert_eq(asset.lights[0].light_type, @v4_gltf.V6PunctualLightType::Directional)
  assert_true(v6t_approx(asset.lights[0].intensity, 3.5))
  assert_eq(asset.lights[1].light_type, @v4_gltf.V6PunctualLightType::Point)
  assert_eq(asset.lights[1].range, Some(15.0))
  assert_eq(asset.lights[2].light_type, @v4_gltf.V6PunctualLightType::Spot)
  assert_true(v6t_approx(asset.lights[2].spot_inner_cone_angle, 0.2))
  assert_true(v6t_approx(asset.lights[2].spot_outer_cone_angle, 0.6))
  assert_eq(asset.nodes[1].light, 0)
  assert_eq(asset.nodes[2].light, 1)
  assert_eq(asset.nodes[3].light, 2)

  // EXT_mesh_gpu_instancing
  match asset.nodes[0].gpu_instancing {
    Some(gi) => {
      assert_eq(gi.instance_count, 2)
      assert_eq(gi.has_translation, true)
      assert_eq(gi.has_rotation, true)
      assert_eq(gi.has_scale, true)
      assert_true(v6t_approx(gi.transforms[0].translation.x, 1.0))
      assert_true(v6t_approx(gi.transforms[1].translation.x, -4.0))
      assert_true(v6t_approx(gi.transforms[1].rotation.y, 0.70710677))
      assert_true(v6t_approx(gi.transforms[1].rotation.w, 0.70710677))
      assert_true(v6t_approx(gi.transforms[1].scale.z, 4.0))
    }
    None => fail("missing gpu_instancing")
  }

  // Textures: fallback AND extension-only without base source!
  assert_eq(asset.textures.length(), 4)
  assert_eq(asset.textures[0].base_source, 0)
  assert_eq(asset.textures[0].webp_source, 1)
  assert_eq(asset.textures[0].resolved_source, 1)
  assert_eq(asset.textures[0].resolved_source_kind, @v4_gltf.V6TextureSourceKind::Webp)

  assert_eq(asset.textures[1].base_source, -1)
  assert_eq(asset.textures[1].resolved_source, 1)
  assert_eq(asset.textures[1].resolved_source_kind, @v4_gltf.V6TextureSourceKind::Webp)

  assert_eq(asset.textures[2].base_source, -1)
  assert_eq(asset.textures[2].resolved_source, 2)
  assert_eq(asset.textures[2].resolved_source_kind, @v4_gltf.V6TextureSourceKind::Avif)

  assert_eq(asset.textures[3].base_source, -1)
  assert_eq(asset.textures[3].resolved_source, 3)
  assert_eq(asset.textures[3].resolved_source_kind, @v4_gltf.V6TextureSourceKind::Basisu)

  // Negative control: texture with neither base source nor extension source refused
  let empty_tex_json = "{\"asset\":{\"version\":\"2.0\"},\"images\":[{\"uri\":\"a.png\"}],\"textures\":[{\"name\":\"empty_tex\"}],\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"name\":\"n0\",\"mesh\":0}],\"meshes\":[{\"name\":\"m0\",\"primitives\":[{\"attributes\":{\"POSITION\":0},\"indices\":1}]}],\"buffers\":[{\"byteLength\":108}],\"bufferViews\":[{\"buffer\":0,\"byteOffset\":0,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":36,\"byteLength\":6}],\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":1,\"componentType\":5123,\"count\":3,\"type\":\"SCALAR\"}]}"
  assert_true(
    @v4_gltf.decode_gltf_v6(empty_tex_json, [Bytes::from_array(bin)])
    is Err(@v4_gltf.OutOfBounds(_)),
  )
}

// =============================================================================
// SWB6-073 / SWB6-079: Fail-Closed Refusals (Unknown Ext, Truncated Buffer, OOB)
// =============================================================================

///|
test "SWB6-073/079: fail-closed refusals for unknown required extension vs optional twin, corrupted buffer length, OOB accessor, and NaN" {
  let bin = v6t_make_triangle_bin()

  // 1. Unknown required extension -> typed refusal naming exact extension
  let req_unknown_json = "{\"asset\":{\"version\":\"2.0\"},\"extensionsUsed\":[\"VENDOR_unadmitted_ext\"],\"extensionsRequired\":[\"VENDOR_unadmitted_ext\"],\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"name\":\"n0\",\"mesh\":0}],\"meshes\":[{\"name\":\"m0\",\"primitives\":[{\"attributes\":{\"POSITION\":0,\"NORMAL\":1},\"indices\":2}]}],\"buffers\":[{\"byteLength\":78}],\"bufferViews\":[{\"buffer\":0,\"byteOffset\":0,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":36,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":72,\"byteLength\":6}],\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":1,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":2,\"componentType\":5123,\"count\":3,\"type\":\"SCALAR\"}]}"
  match @v4_gltf.decode_glb_v6(v6t_pack_glb(req_unknown_json, bin)) {
    Err(@v4_gltf.UnsupportedRequiredExtension("VENDOR_unadmitted_ext") as err) => {
      let diag = @v4_gltf.classify_refusal(err)
      assert_eq(diag.verdict, @v4_gltf.V4EvidenceVerdict::Failed)
      assert_eq(diag.offending_subject, "VENDOR_unadmitted_ext")
    }
    _ => fail("expected UnsupportedRequiredExtension for VENDOR_unadmitted_ext")
  }

  // 2. Optional-extension twin (listed only in extensionsUsed, NOT extensionsRequired) loads cleanly
  let opt_unknown_json = "{\"asset\":{\"version\":\"2.0\"},\"extensionsUsed\":[\"VENDOR_unadmitted_ext\"],\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"name\":\"n0\",\"mesh\":0}],\"meshes\":[{\"name\":\"m0\",\"primitives\":[{\"attributes\":{\"POSITION\":0,\"NORMAL\":1},\"indices\":2}]}],\"buffers\":[{\"byteLength\":78}],\"bufferViews\":[{\"buffer\":0,\"byteOffset\":0,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":36,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":72,\"byteLength\":6}],\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":1,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":2,\"componentType\":5123,\"count\":3,\"type\":\"SCALAR\"}]}"
  assert_true(
    @v4_gltf.decode_glb_v6(v6t_pack_glb(opt_unknown_json, bin)) is Ok(_),
  )

  // 3. Corrupted declared buffer length exceeding actual external buffer bytes
  let trunc_bin = bin[0:40].to_owned()
  assert_true(
    @v4_gltf.decode_gltf_v6(opt_unknown_json, [trunc_bin])
    is Err(@v4_gltf.OutOfBounds(_)),
  )

  // 4. Corrupted declared buffer length in GLB exceeding BIN chunk
  let bloated_buf_json = "{\"asset\":{\"version\":\"2.0\"},\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"name\":\"n0\",\"mesh\":0}],\"meshes\":[{\"name\":\"m0\",\"primitives\":[{\"attributes\":{\"POSITION\":0,\"NORMAL\":1},\"indices\":2}]}],\"buffers\":[{\"byteLength\":4096}],\"bufferViews\":[{\"buffer\":0,\"byteOffset\":0,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":36,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":72,\"byteLength\":6}],\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":1,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":2,\"componentType\":5123,\"count\":3,\"type\":\"SCALAR\"}]}"
  assert_true(
    @v4_gltf.decode_glb_v6(v6t_pack_glb(bloated_buf_json, bin))
    is Err(@v4_gltf.OutOfBounds(_)),
  )

  // 5. Out-of-range accessor byteOffset
  let oob_acc_json = "{\"asset\":{\"version\":\"2.0\"},\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"name\":\"n0\",\"mesh\":0}],\"meshes\":[{\"name\":\"m0\",\"primitives\":[{\"attributes\":{\"POSITION\":0,\"NORMAL\":1},\"indices\":2}]}],\"buffers\":[{\"byteLength\":78}],\"bufferViews\":[{\"buffer\":0,\"byteOffset\":0,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":36,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":72,\"byteLength\":6}],\"accessors\":[{\"bufferView\":0,\"byteOffset\":12,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":1,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":2,\"componentType\":5123,\"count\":3,\"type\":\"SCALAR\"}]}"
  assert_true(
    @v4_gltf.decode_gltf_v6(oob_acc_json, [bin])
    is Err(@v4_gltf.ArithmeticOverflow(_)),
  )

  // 6. Out-of-range vertex index (index 9 >= vertex_count 3)
  let bad_idx = FixedArray::make(78, b'\x00')
  for i = 0; i < 78; i = i + 1 {
    bad_idx[i] = bin[i]
  }
  v6t_write_u16_le(bad_idx, 76, 9)
  assert_true(
    @v4_gltf.decode_gltf_v6(opt_unknown_json, [Bytes::from_array(bad_idx)])
    is Err(@v4_gltf.IndexOutOfRange(index=9, vertex_count=3)),
  )

  // 7. Non-finite IEEE-754 float (NaN) in POSITION
  let nan_bin = FixedArray::make(78, b'\x00')
  for i = 0; i < 78; i = i + 1 {
    nan_bin[i] = bin[i]
  }
  v6t_write_u32_le(nan_bin, 0, 0x7FC00000U)
  assert_true(
    @v4_gltf.decode_gltf_v6(opt_unknown_json, [Bytes::from_array(nan_bin)])
    is Err(@v4_gltf.NonFiniteFloat(_)),
  )
}

///|
test "S-11 / SWB6-074: compressed-only Meshopt GLB exports byte-identical decoded payload buffers vs uncompressed twin" {
  // 4-vertex quad with positions (48B), normals (48B), uv0 (32B), indices u16 (12B),
  // joints0 u8 VEC4 (16B), weights0 f32 VEC4 (64B), morph delta VEC3 (48B),
  // skin IBM 2xMAT4 (128B), anim input 2xSCALAR (8B), anim output 2xVEC3 (24B),
  // and bufferView-backed PNG image (16B) -> total raw = 444B.
  let pos_arr = FixedArray::make(48, b'\x00')
  // v0=(-1,-1,0), v1=(1,-1,0), v2=(1,1,0.5), v3=(-1,1,-0.25)
  v6t_write_f32_le(pos_arr, 0, -1.0)
  v6t_write_f32_le(pos_arr, 4, -1.0)
  v6t_write_f32_le(pos_arr, 8, 0.0)
  v6t_write_f32_le(pos_arr, 12, 1.0)
  v6t_write_f32_le(pos_arr, 16, -1.0)
  v6t_write_f32_le(pos_arr, 20, 0.0)
  v6t_write_f32_le(pos_arr, 24, 1.0)
  v6t_write_f32_le(pos_arr, 28, 1.0)
  v6t_write_f32_le(pos_arr, 32, 0.5)
  v6t_write_f32_le(pos_arr, 36, -1.0)
  v6t_write_f32_le(pos_arr, 40, 1.0)
  v6t_write_f32_le(pos_arr, 44, -0.25)
  let pos_raw = Bytes::from_array(pos_arr)

  let norm_arr = FixedArray::make(48, b'\x00')
  for v = 0; v < 4; v = v + 1 {
    v6t_write_f32_le(norm_arr, v * 12 + 8, 1.0)
  }
  let norm_raw = Bytes::from_array(norm_arr)

  let uv_arr = FixedArray::make(32, b'\x00')
  v6t_write_f32_le(uv_arr, 0, 0.0)
  v6t_write_f32_le(uv_arr, 4, 0.0)
  v6t_write_f32_le(uv_arr, 8, 1.0)
  v6t_write_f32_le(uv_arr, 12, 0.0)
  v6t_write_f32_le(uv_arr, 16, 1.0)
  v6t_write_f32_le(uv_arr, 20, 1.0)
  v6t_write_f32_le(uv_arr, 24, 0.0)
  v6t_write_f32_le(uv_arr, 28, 1.0)
  let uv_raw = Bytes::from_array(uv_arr)

  let idx_arr = FixedArray::make(12, b'\x00')
  v6t_write_u16_le(idx_arr, 0, 0)
  v6t_write_u16_le(idx_arr, 2, 1)
  v6t_write_u16_le(idx_arr, 4, 2)
  v6t_write_u16_le(idx_arr, 6, 0)
  v6t_write_u16_le(idx_arr, 8, 2)
  v6t_write_u16_le(idx_arr, 10, 3)
  let idx_raw = Bytes::from_array(idx_arr)

  // Shared uncompressed tail: joints0(16) + weights0(64) + morph(48) + ibm(128) + anim_t(8) + anim_v(24) + img0(16) = 304B
  let tail_arr = FixedArray::make(304, b'\x00')
  // joints0 @0..16: v0=(0,0,0,0), v1=(1,0,0,0), v2=(0,1,0,0), v3=(1,0,0,0)
  tail_arr[4] = b'\x01'
  tail_arr[9] = b'\x01'
  tail_arr[12] = b'\x01'
  // weights0 @16..80
  v6t_write_f32_le(tail_arr, 16, 1.0)
  v6t_write_f32_le(tail_arr, 32, 1.0)
  v6t_write_f32_le(tail_arr, 48, 0.5)
  v6t_write_f32_le(tail_arr, 52, 0.5)
  v6t_write_f32_le(tail_arr, 64, 1.0)
  // morph POSITION deltas @80..128 (v2 += (0, 0.25, 0.5))
  v6t_write_f32_le(tail_arr, 80 + 24 + 4, 0.25)
  v6t_write_f32_le(tail_arr, 80 + 24 + 8, 0.5)
  // skin IBM 2x identity MAT4 @128..256 (joint 1 shifted by tx=-2.0)
  for j = 0; j < 2; j = j + 1 {
    let base = 128 + j * 64
    v6t_write_f32_le(tail_arr, base + 0, 1.0)
    v6t_write_f32_le(tail_arr, base + 20, 1.0)
    v6t_write_f32_le(tail_arr, base + 40, 1.0)
    v6t_write_f32_le(tail_arr, base + 60, 1.0)
  }
  v6t_write_f32_le(tail_arr, 128 + 64 + 48, -2.0)
  // anim input times @256..264: [0.0, 1.5]
  v6t_write_f32_le(tail_arr, 256, 0.0)
  v6t_write_f32_le(tail_arr, 260, 1.5)
  // anim output translations @264..288: [(0,0,0), (3,4,5)]
  v6t_write_f32_le(tail_arr, 276, 3.0)
  v6t_write_f32_le(tail_arr, 280, 4.0)
  v6t_write_f32_le(tail_arr, 284, 5.0)
  // bufferView image bytes @288..304 (PNG signature + minimal payload)
  let img0_arr : FixedArray[Byte] = [
    b'\x89', b'\x50', b'\x4E', b'\x47', b'\x0D', b'\x0A', b'\x1A', b'\x0A',
    b'\x00', b'\x00', b'\x00', b'\x0D', b'\x49', b'\x48', b'\x44', b'\x52',
  ]
  for k = 0; k < 16; k = k + 1 {
    tail_arr[288 + k] = img0_arr[k]
  }
  let img0_bytes = Bytes::from_array(img0_arr)
  let img1_bytes = Bytes::from_array([
    b'\x52', b'\x49', b'\x46', b'\x46', b'\x10', b'\x00', b'\x00', b'\x00',
    b'\x57', b'\x45', b'\x42', b'\x50',
  ])
  let img1_uri = "data:image/webp;base64," + v6t_base64_encode(img1_bytes)
  let tail_raw = Bytes::from_array(tail_arr)

  // Pack uncompressed twin BIN (444B)
  let raw_all = FixedArray::make(444, b'\x00')
  for i = 0; i < 48; i = i + 1 {
    raw_all[i] = pos_raw[i]
    raw_all[48 + i] = norm_raw[i]
  }
  for i = 0; i < 32; i = i + 1 {
    raw_all[96 + i] = uv_raw[i]
  }
  for i = 0; i < 12; i = i + 1 {
    raw_all[128 + i] = idx_raw[i]
  }
  for i = 0; i < 304; i = i + 1 {
    raw_all[140 + i] = tail_raw[i]
  }
  let raw_bin = Bytes::from_array(raw_all)

  // Compress positions, normals, uv0, indices via Meshopt (compressed-only: buffer 1 is fallback-only!)
  let enc_pos = match @v4_gltf.encode_meshopt_vertex_buffer(pos_raw, 4, 12) {
    Ok(b) => b
    Err(e) => fail("encode pos failed: \{@v4_gltf.classify_refusal(e).reason}")
  }
  let enc_norm = match @v4_gltf.encode_meshopt_vertex_buffer(norm_raw, 4, 12) {
    Ok(b) => b
    Err(e) => fail("encode norm failed: \{@v4_gltf.classify_refusal(e).reason}")
  }
  let enc_uv = match @v4_gltf.encode_meshopt_vertex_buffer(uv_raw, 4, 8) {
    Ok(b) => b
    Err(e) => fail("encode uv failed: \{@v4_gltf.classify_refusal(e).reason}")
  }
  let enc_idx = match
    @v4_gltf.encode_meshopt_index_buffer(
      idx_raw,
      6,
      2,
      @v4_gltf.V4MeshoptMode::Triangles,
    ) {
    Ok(b) => b
    Err(e) => fail("encode idx failed: \{@v4_gltf.classify_refusal(e).reason}")
  }

  // Align tail offset to 4 bytes inside compressed BIN so accessors on uncompressed tail stay aligned
  let mo_off0 = 0
  let mo_off1 = enc_pos.length()
  let mo_off2 = mo_off1 + enc_norm.length()
  let mo_off3 = mo_off2 + enc_uv.length()
  let mo_comp_end = mo_off3 + enc_idx.length()
  let tail_off = (mo_comp_end + 3) / 4 * 4
  let mo_total = tail_off + tail_raw.length()
  let mo_arr = FixedArray::make(mo_total, b'\x00')
  for i = 0; i < enc_pos.length(); i = i + 1 {
    mo_arr[mo_off0 + i] = enc_pos[i]
  }
  for i = 0; i < enc_norm.length(); i = i + 1 {
    mo_arr[mo_off1 + i] = enc_norm[i]
  }
  for i = 0; i < enc_uv.length(); i = i + 1 {
    mo_arr[mo_off2 + i] = enc_uv[i]
  }
  for i = 0; i < enc_idx.length(); i = i + 1 {
    mo_arr[mo_off3 + i] = enc_idx[i]
  }
  for i = 0; i < tail_raw.length(); i = i + 1 {
    mo_arr[tail_off + i] = tail_raw[i]
  }
  let mo_bin = Bytes::from_array(mo_arr)

  let shared_tail_json = "\"images\":[{\"name\":\"png0\",\"mimeType\":\"image/png\",\"bufferView\":10},{\"name\":\"webp1\",\"uri\":\"\{img1_uri}\"}],\"scenes\":[{\"nodes\":[0,1]}],\"nodes\":[{\"name\":\"mesh_node\",\"mesh\":0,\"skin\":0,\"translation\":[1.0,2.0,3.0]},{\"name\":\"joint0\",\"children\":[2]},{\"name\":\"joint1\",\"translation\":[2.0,0.0,0.0]}],\"skins\":[{\"name\":\"rig0\",\"skeleton\":1,\"joints\":[1,2],\"inverseBindMatrices\":7}],\"animations\":[{\"name\":\"move_joint\",\"samplers\":[{\"input\":8,\"output\":9,\"interpolation\":\"LINEAR\"}],\"channels\":[{\"sampler\":0,\"target\":{\"node\":1,\"path\":\"translation\"}}]}],\"meshes\":[{\"name\":\"quad\",\"weights\":[0.5],\"primitives\":[{\"attributes\":{\"POSITION\":0,\"NORMAL\":1,\"TEXCOORD_0\":2,\"JOINTS_0\":4,\"WEIGHTS_0\":5},\"indices\":3,\"targets\":[{\"POSITION\":6}]}]}],\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":4,\"type\":\"VEC3\"},{\"bufferView\":1,\"componentType\":5126,\"count\":4,\"type\":\"VEC3\"},{\"bufferView\":2,\"componentType\":5126,\"count\":4,\"type\":\"VEC2\"},{\"bufferView\":3,\"componentType\":5123,\"count\":6,\"type\":\"SCALAR\"},{\"bufferView\":4,\"componentType\":5121,\"count\":4,\"type\":\"VEC4\"},{\"bufferView\":5,\"componentType\":5126,\"count\":4,\"type\":\"VEC4\"},{\"bufferView\":6,\"componentType\":5126,\"count\":4,\"type\":\"VEC3\"},{\"bufferView\":7,\"componentType\":5126,\"count\":2,\"type\":\"MAT4\"},{\"bufferView\":8,\"componentType\":5126,\"count\":2,\"type\":\"SCALAR\"},{\"bufferView\":9,\"componentType\":5126,\"count\":2,\"type\":\"VEC3\"}]"

  let raw_json = "{\"asset\":{\"version\":\"2.0\"},\{shared_tail_json},\"buffers\":[{\"byteLength\":444}],\"bufferViews\":[{\"buffer\":0,\"byteOffset\":0,\"byteLength\":48},{\"buffer\":0,\"byteOffset\":48,\"byteLength\":48},{\"buffer\":0,\"byteOffset\":96,\"byteLength\":32},{\"buffer\":0,\"byteOffset\":128,\"byteLength\":12},{\"buffer\":0,\"byteOffset\":140,\"byteLength\":16},{\"buffer\":0,\"byteOffset\":156,\"byteLength\":64},{\"buffer\":0,\"byteOffset\":220,\"byteLength\":48},{\"buffer\":0,\"byteOffset\":268,\"byteLength\":128},{\"buffer\":0,\"byteOffset\":396,\"byteLength\":8},{\"buffer\":0,\"byteOffset\":404,\"byteLength\":24},{\"buffer\":0,\"byteOffset\":428,\"byteLength\":16}]}"

  let mo_json = "{\"asset\":{\"version\":\"2.0\"},\"extensionsUsed\":[\"EXT_meshopt_compression\"],\"extensionsRequired\":[\"EXT_meshopt_compression\"],\{shared_tail_json},\"buffers\":[{\"byteLength\":\{mo_total}},{\"byteLength\":140,\"extensions\":{\"EXT_meshopt_compression\":{\"fallback\":true}}}],\"bufferViews\":[{\"buffer\":1,\"byteOffset\":0,\"byteLength\":48,\"extensions\":{\"EXT_meshopt_compression\":{\"buffer\":0,\"byteOffset\":\{mo_off0},\"byteLength\":\{enc_pos.length()},\"byteStride\":12,\"count\":4,\"mode\":\"ATTRIBUTES\",\"filter\":\"NONE\"}}},{\"buffer\":1,\"byteOffset\":48,\"byteLength\":48,\"extensions\":{\"EXT_meshopt_compression\":{\"buffer\":0,\"byteOffset\":\{mo_off1},\"byteLength\":\{enc_norm.length()},\"byteStride\":12,\"count\":4,\"mode\":\"ATTRIBUTES\",\"filter\":\"NONE\"}}},{\"buffer\":1,\"byteOffset\":96,\"byteLength\":32,\"extensions\":{\"EXT_meshopt_compression\":{\"buffer\":0,\"byteOffset\":\{mo_off2},\"byteLength\":\{enc_uv.length()},\"byteStride\":8,\"count\":4,\"mode\":\"ATTRIBUTES\",\"filter\":\"NONE\"}}},{\"buffer\":1,\"byteOffset\":128,\"byteLength\":12,\"extensions\":{\"EXT_meshopt_compression\":{\"buffer\":0,\"byteOffset\":\{mo_off3},\"byteLength\":\{enc_idx.length()},\"byteStride\":2,\"count\":6,\"mode\":\"TRIANGLES\"}}},{\"buffer\":0,\"byteOffset\":\{tail_off},\"byteLength\":16},{\"buffer\":0,\"byteOffset\":\{tail_off + 16},\"byteLength\":64},{\"buffer\":0,\"byteOffset\":\{tail_off + 80},\"byteLength\":48},{\"buffer\":0,\"byteOffset\":\{tail_off + 128},\"byteLength\":128},{\"buffer\":0,\"byteOffset\":\{tail_off + 256},\"byteLength\":8},{\"buffer\":0,\"byteOffset\":\{tail_off + 264},\"byteLength\":24},{\"buffer\":0,\"byteOffset\":\{tail_off + 288},\"byteLength\":16}]}"

  let a_raw = match @v4_gltf.decode_glb_v6(v6t_pack_glb(raw_json, raw_bin)) {
    Ok(a) => a
    Err(e) => fail("uncompressed twin failed: \{@v4_gltf.classify_refusal(e).reason}")
  }
  let a_mo = match @v4_gltf.decode_glb_v6(v6t_pack_glb(mo_json, mo_bin)) {
    Ok(a) => a
    Err(e) => fail("compressed-only Meshopt GLB failed: \{@v4_gltf.classify_refusal(e).reason}")
  }

  let p_raw = @v4_gltf.extract_v6_decoded_payload(a_raw)
  let p_mo = a_mo.decoded_payload()

  // 1. Canonical digests match and ALL 11 bufferViews match byte-for-byte (with Meshopt decompressed, never raw/zeroed)
  assert_eq(p_mo.canonical_digest, p_raw.canonical_digest)
  assert_eq(p_mo.buffer_views.length(), 11)
  assert_eq(p_raw.buffer_views.length(), 11)
  for bv_i = 0; bv_i < 11; bv_i = bv_i + 1 {
    assert_eq(p_mo.buffer_views[bv_i].data, p_raw.buffer_views[bv_i].data)
    assert_eq(p_mo.buffer_views[bv_i].byte_length, p_raw.buffer_views[bv_i].byte_length)
    assert_eq(p_mo.buffer_views[bv_i].was_meshopt_decoded, bv_i < 4)
    assert_false(p_raw.buffer_views[bv_i].was_meshopt_decoded)
  }
  // Confirm compressed-only view bytes are genuine decompressed bytes, NOT compressed stream bytes
  assert_true(p_mo.buffer_views[0].data != enc_pos)
  assert_true(p_mo.buffer_views[3].data != enc_idx)

  // 2. Primitive decoded typed arrays and raw LE byte buffers match byte-for-byte
  let prim_raw = p_raw.meshes[0].primitives[0]
  let prim_mo = p_mo.meshes[0].primitives[0]
  assert_eq(prim_mo.mode, 4)
  assert_eq(prim_mo.is_indexed, true)
  assert_eq(prim_mo.positions, prim_raw.positions)
  assert_eq(prim_mo.positions_f32_le, prim_raw.positions_f32_le)
  assert_eq(prim_mo.positions_f32_le, pos_raw)
  assert_eq(prim_mo.normals_f32_le, prim_raw.normals_f32_le)
  assert_eq(prim_mo.normals_f32_le, norm_raw)
  assert_eq(prim_mo.uv0_f32_le, prim_raw.uv0_f32_le)
  assert_eq(prim_mo.uv0_f32_le, uv_raw)
  assert_eq(prim_mo.indices, [0, 1, 2, 0, 2, 3])
  assert_eq(prim_mo.indices_u32_le, prim_raw.indices_u32_le)
  assert_eq(prim_mo.indices_u32_le.length(), 24)
  assert_eq(prim_mo.joints0_u16_le, prim_raw.joints0_u16_le)
  assert_eq(prim_mo.joints0_u16_le.length(), 32)
  assert_eq(prim_mo.weights0_f32_le, prim_raw.weights0_f32_le)
  assert_eq(prim_mo.morph_targets.length(), 1)
  assert_eq(
    prim_mo.morph_targets[0].position_deltas_f32_le,
    prim_raw.morph_targets[0].position_deltas_f32_le,
  )

  // 3. Nodes (TRS + 4x4 matrix), skins (joints + IBM), animations (samplers + channels), and images (resolved bytes + mime)
  assert_eq(p_mo.nodes[0].matrix_f32_le, p_raw.nodes[0].matrix_f32_le)
  assert_eq(p_mo.nodes[0].matrix_f32_le.length(), 64)
  assert_eq(p_mo.skins[0].joints, [1, 2])
  assert_eq(
    p_mo.skins[0].inverse_bind_matrices_f32_le,
    p_raw.skins[0].inverse_bind_matrices_f32_le,
  )
  assert_eq(p_mo.skins[0].inverse_bind_matrices_f32_le.length(), 128)
  assert_eq(p_mo.animations.length(), 1)
  assert_eq(p_mo.animations[0].samplers[0].interpolation_str, "LINEAR")
  assert_eq(
    p_mo.animations[0].samplers[0].input_times_f32_le,
    p_raw.animations[0].samplers[0].input_times_f32_le,
  )
  assert_eq(
    p_mo.animations[0].samplers[0].output_values_f32_le,
    p_raw.animations[0].samplers[0].output_values_f32_le,
  )
  assert_eq(p_mo.animations[0].channels[0].path_str, "translation")
  assert_eq(p_mo.images.length(), 2)
  assert_eq(p_mo.images[0].mime_type, "image/png")
  assert_eq(p_mo.images[0].data, img0_bytes)
  assert_eq(p_mo.images[1].mime_type, "image/webp")
  assert_eq(p_mo.images[1].data, img1_bytes)
}

///|
test "S-11 / SWB6-073: decoded payload materializes non-indexed triangles and bakes sparse accessor overrides" {
  // Sparse triangle overriding vertex 2 to (0, 2, 0.5), non-indexed (no indices property)
  let bin_arr = FixedArray::make(52, b'\x00')
  // Base positions @0..36: (0,0,0), (1,0,0), (0,0,0)
  v6t_write_f32_le(bin_arr, 12, 1.0)
  // Sparse indices u16 @36..38: [2]
  v6t_write_u16_le(bin_arr, 36, 2)
  // Sparse values VEC3 @40..52: (0, 2, 0.5)
  v6t_write_f32_le(bin_arr, 44, 2.0)
  v6t_write_f32_le(bin_arr, 48, 0.5)

  let dense_arr = FixedArray::make(36, b'\x00')
  v6t_write_f32_le(dense_arr, 12, 1.0)
  v6t_write_f32_le(dense_arr, 28, 2.0)
  v6t_write_f32_le(dense_arr, 32, 0.5)
  let dense_bytes = Bytes::from_array(dense_arr)

  let sparse_json = "{\"asset\":{\"version\":\"2.0\"},\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"name\":\"tri\",\"mesh\":0}],\"meshes\":[{\"name\":\"m\",\"primitives\":[{\"attributes\":{\"POSITION\":0}}]}],\"buffers\":[{\"byteLength\":52}],\"bufferViews\":[{\"buffer\":0,\"byteOffset\":0,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":36,\"byteLength\":2},{\"buffer\":0,\"byteOffset\":40,\"byteLength\":12}],\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\",\"sparse\":{\"count\":1,\"indices\":{\"bufferView\":1,\"componentType\":5123},\"values\":{\"bufferView\":2}}}]}"
  let asset = match
    @v4_gltf.decode_glb_v6(v6t_pack_glb(sparse_json, Bytes::from_array(bin_arr))) {
    Ok(a) => a
    Err(e) => fail("sparse non-indexed decode failed: \{@v4_gltf.classify_refusal(e).reason}")
  }
  let payload = @v4_gltf.extract_v6_decoded_payload(asset)
  let prim = payload.meshes[0].primitives[0]
  assert_eq(prim.mode, 4)
  assert_eq(prim.is_indexed, false)
  assert_eq(prim.indices, [0, 1, 2])
  assert_eq(prim.indices_u32_le.length(), 12)
  assert_eq(prim.positions_f32_le, dense_bytes)
}
