///|
/// Pure-MoonBit glTF 2.0 binary loader tests & all 7 negative controls (`SWB3-077`, `SC3-D-015`).

///|
/// Builds a minimal valid synthetic GLB (1 triangle, 3 vertices) with optional overrides
/// for negative-control injection (`extensions_json`, `pos0_bits`, `col0_bits`, `idx2_val`).
fn make_synthetic_glb(
  extensions_json? : String = "",
  pos0_bits? : UInt = (0.0 : Float).reinterpret_as_uint(),
  col0_bits? : UInt = (0.5 : Float).reinterpret_as_uint(),
  idx2_val? : Int = 2,
) -> Bytes {
  let bin = FixedArray::make(116, b'\x00')
  let f0 = (0.0 : Float).reinterpret_as_uint()
  let f1 = (1.0 : Float).reinterpret_as_uint()
  write_u32_le_arr(bin, 0, pos0_bits)
  write_u32_le_arr(bin, 4, f0)
  write_u32_le_arr(bin, 8, f0)
  write_u32_le_arr(bin, 12, f1)
  write_u32_le_arr(bin, 16, f0)
  write_u32_le_arr(bin, 20, f0)
  write_u32_le_arr(bin, 24, f0)
  write_u32_le_arr(bin, 28, f1)
  write_u32_le_arr(bin, 32, f0)
  for v = 0; v < 3; v = v + 1 {
    write_u32_le_arr(bin, 36 + v * 12, f0)
    write_u32_le_arr(bin, 36 + v * 12 + 4, f0)
    write_u32_le_arr(bin, 36 + v * 12 + 8, f1)
  }
  let fh = (0.5 : Float).reinterpret_as_uint()
  for v = 0; v < 3; v = v + 1 {
    write_u32_le_arr(bin, 72 + v * 12, if v == 0 { col0_bits } else { fh })
    write_u32_le_arr(bin, 72 + v * 12 + 4, fh)
    write_u32_le_arr(bin, 72 + v * 12 + 8, fh)
  }
  write_u16_le_arr(bin, 108, 0)
  write_u16_le_arr(bin, 110, 1)
  write_u16_le_arr(bin, 112, idx2_val)

  let ext_field = if extensions_json.is_empty() {
    ""
  } else {
    "\"extensionsRequired\":\{extensions_json},"
  }
  let json_raw = "{\"asset\":{\"version\":\"2.0\"},\{ext_field}\"buffers\":[{\"byteLength\":114}],\"bufferViews\":[{\"buffer\":0,\"byteOffset\":0,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":36,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":72,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":108,\"byteLength\":6}],\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":1,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":2,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":3,\"componentType\":5123,\"count\":3,\"type\":\"SCALAR\"}],\"meshes\":[{\"name\":\"tri\",\"primitives\":[{\"attributes\":{\"POSITION\":0,\"NORMAL\":1,\"COLOR_0\":2},\"indices\":3}]}],\"nodes\":[{\"name\":\"root_tri\",\"mesh\":0,\"translation\":[0,0,0]}]}"
  let json_bytes = @utf8.encode(json_raw)
  let pad = (4 - json_bytes.length() % 4) % 4
  let json_len = json_bytes.length() + pad
  let total_len = 12 + 8 + json_len + 8 + bin.length()
  let out = FixedArray::make(total_len, b'\x00')
  write_u32_le_arr(out, 0, GLB_MAGIC)
  write_u32_le_arr(out, 4, 2U)
  write_u32_le_arr(out, 8, total_len.reinterpret_as_uint())
  write_u32_le_arr(out, 12, json_len.reinterpret_as_uint())
  write_u32_le_arr(out, 16, GLB_CHUNK_JSON)
  for i = 0; i < json_bytes.length(); i = i + 1 {
    out[20 + i] = json_bytes[i]
  }
  for i = 0; i < pad; i = i + 1 {
    out[20 + json_bytes.length() + i] = b' '
  }
  let bin_hdr = 20 + json_len
  write_u32_le_arr(out, bin_hdr, bin.length().reinterpret_as_uint())
  write_u32_le_arr(out, bin_hdr + 4, GLB_CHUNK_BIN)
  for i = 0; i < bin.length(); i = i + 1 {
    out[bin_hdr + 8 + i] = bin[i]
  }
  Bytes::from_array(out)
}

///|
test "SWB3-077 parse real Blender 5.3 static and rigid-part GLB fixtures across all targets" {
  // 1. Static GLB: ambient_motes.glb (36 triangles)
  let am = match parse_glb(fixture_ambient_motes_glb()) {
    Ok(a) => a
    Err(_) => abort("ambient_motes parse failed")
  }
  assert_eq(am.total_triangles, 36)
  assert_eq(am.meshes.length(), 1)
  assert_eq(
    am.meshes[0].vertices.length(),
    am.meshes[0].vertex_count * GLB_INTERLEAVED_STRIDE,
  )
  assert_eq(am.meshes[0].indices.length(), am.meshes[0].index_count * 2)

  // 2. Multi-part rigid rig GLB: astral_focus.glb (3 parts, 108 triangles)
  let af = match parse_glb(fixture_astral_focus_glb()) {
    Ok(a) => a
    Err(_) => abort("astral_focus parse failed")
  }
  assert_eq(af.total_triangles, 108)
  assert_eq(af.meshes.length(), 3)
  let af_specs : Array[GlbRigPartSpec] = [
    { name: "staff", parent: "root", rest_offset: (0.0, 0.0, 0.0), pivot_only: false },
    { name: "ring", parent: "staff", rest_offset: (0.0, 0.49, 0.0), pivot_only: false },
    { name: "crystal", parent: "staff", rest_offset: (0.0, 0.49, 0.0), pivot_only: false },
  ]
  match validate_rig_nodes(af, "astral_focus", af_specs) {
    Ok(mapped) => assert_eq(mapped.length(), 3)
    Err(_) => abort("astral_focus rig parity failed")
  }

  // 3. Rigid rig with pivot_only socket: viewmodel_hand.glb (72 triangles, item_socket pivot)
  let vh = match parse_glb(fixture_viewmodel_hand_glb()) {
    Ok(a) => a
    Err(_) => abort("viewmodel_hand parse failed")
  }
  assert_eq(vh.total_triangles, 72)
  assert_eq(vh.meshes.length(), 2)
  let vh_specs : Array[GlbRigPartSpec] = [
    { name: "forearm", parent: "root", rest_offset: (0.0, -0.18, -0.04), pivot_only: false },
    { name: "hand", parent: "forearm", rest_offset: (0.0, 0.18, 0.04), pivot_only: false },
    { name: "item_socket", parent: "hand", rest_offset: (0.0, 0.0, 0.0), pivot_only: true },
  ]
  match validate_rig_nodes(vh, "viewmodel_hand", vh_specs) {
    Ok(mapped) => {
      assert_eq(mapped.length(), 3)
      assert_eq(vh.nodes[mapped[2]].mesh, -1)
    }
    Err(_) => abort("viewmodel_hand rig parity failed")
  }
}

///|
test "SWB3-077 GLB GPU upload and SWB3-019 context-loss restore with zero leaks" {
  let mock = MockWebGL2::new()
  assert_eq(
    WebGL2Port::open_context(mock, ContextProfile::selunecraft_v3()),
    Ok(1),
  )
  let reg = GlbGpuRegistry::new()

  let am = match parse_glb(fixture_ambient_motes_glb()) {
    Ok(a) => a
    Err(_) => abort("ambient_motes parse failed")
  }
  let af = match parse_glb(fixture_astral_focus_glb()) {
    Ok(a) => a
    Err(_) => abort("astral_focus parse failed")
  }
  let gpu_am = match reg.register_parsed(mock, "ambient_motes", am) {
    Ok(g) => g
    Err(_) => abort("register ambient_motes failed")
  }
  let _ = match reg.register_parsed(mock, "astral_focus", af) {
    Ok(g) => g
    Err(_) => abort("register astral_focus failed")
  }
  // 1 mesh (VBO+IBO+VAO=3) + 3 meshes (9) = 12 live handles
  assert_eq(mock.live_resource_count(), 12)
  let old_vao = gpu_am.primitives[0].vao

  mock.simulate_context_loss()
  let gen2 = mock.simulate_context_restore()
  assert_eq(gen2, 2)
  assert_eq(mock.live_resource_count(), 0)
  match WebGL2Port::delete_vao(mock, old_vao) {
    Err(GlError::StaleHandle(_)) => ()
    _ => abort("expected StaleHandle on pre-loss VAO")
  }
  assert_eq(reg.restore_all(mock), Ok(2))
  assert_eq(mock.live_resource_count(), 12)
  match reg.get("ambient_motes") {
    Some(restored) => assert_eq(restored.ctx_gen, 2)
    None => abort("missing restored asset")
  }
}

///|
test "SWB3-077 negative controls reject corrupt magic, truncated BIN, Draco, NaN, RGB>1, OOB index, and rig mismatch" {
  let valid = make_synthetic_glb()
  match parse_glb(valid) {
    Ok(a) => assert_eq(a.total_triangles, 1)
    Err(_) => abort("baseline synthetic GLB failed")
  }

  // NC-1: 1-byte corrupt magic
  let bad_magic = FixedArray::make(valid.length(), b'\x00')
  for i = 0; i < valid.length(); i = i + 1 {
    bad_magic[i] = valid[i]
  }
  bad_magic[0] = (bad_magic[0].to_int() ^ 1).to_byte()
  match parse_glb(Bytes::from_array(bad_magic)) {
    Err(GlbError::BadMagic) => ()
    _ => abort("expected BadMagic")
  }

  // NC-2: Truncated BIN chunk
  let trunc = FixedArray::make(valid.length() - 16, b'\x00')
  for i = 0; i < trunc.length(); i = i + 1 {
    trunc[i] = valid[i]
  }
  match parse_glb(Bytes::from_array(trunc)) {
    Err(GlbError::TruncatedChunk(_)) => ()
    _ => abort("expected TruncatedChunk")
  }

  // NC-3: Required Draco compression extension
  let draco = make_synthetic_glb(
    extensions_json="[\"KHR_draco_mesh_compression\"]",
  )
  match parse_glb(draco) {
    Err(GlbError::UnsupportedExtension("KHR_draco_mesh_compression")) => ()
    _ => abort("expected UnsupportedExtension(KHR_draco_mesh_compression)")
  }

  // NC-4: Non-finite NaN in POSITION
  let nan_glb = make_synthetic_glb(pos0_bits=0x7FC00000U)
  match parse_glb(nan_glb) {
    Err(GlbError::NonFiniteFloat(_)) => ()
    _ => abort("expected NonFiniteFloat")
  }

  // NC-5: COLOR_0 channel > 1.0
  let bad_col = make_synthetic_glb(col0_bits=(1.25 : Float).reinterpret_as_uint())
  match parse_glb(bad_col) {
    Err(GlbError::ColorOutOfRange(_)) => ()
    _ => abort("expected ColorOutOfRange")
  }

  // NC-6: Out-of-bounds index >= vertex_count
  let oob_idx = make_synthetic_glb(idx2_val=99)
  match parse_glb(oob_idx) {
    Err(GlbError::IndexOutOfRange(99, 3)) => ()
    _ => abort("expected IndexOutOfRange(99, 3)")
  }

  // NC-7: Rig parent / rest_offset mismatch on real astral_focus GLB
  let af = match parse_glb(fixture_astral_focus_glb()) {
    Ok(a) => a
    Err(_) => abort("astral_focus parse failed")
  }
  let bad_parent_specs : Array[GlbRigPartSpec] = [
    { name: "staff", parent: "root", rest_offset: (0.0, 0.0, 0.0), pivot_only: false },
    { name: "ring", parent: "crystal", rest_offset: (0.0, 0.49, 0.0), pivot_only: false },
  ]
  match validate_rig_nodes(af, "astral_focus", bad_parent_specs) {
    Err(GlbError::RigMismatch(_)) => ()
    _ => abort("expected RigMismatch for wrong parent")
  }
  let bad_offset_specs : Array[GlbRigPartSpec] = [
    { name: "staff", parent: "root", rest_offset: (0.0, 0.0, 0.0), pivot_only: false },
    { name: "ring", parent: "staff", rest_offset: (0.0, 0.99, 0.0), pivot_only: false },
  ]
  match validate_rig_nodes(af, "astral_focus", bad_offset_specs) {
    Err(GlbError::RigMismatch(_)) => ()
    _ => abort("expected RigMismatch for wrong offset")
  }
}

///|
test "SWB3-077 multi-primitive mesh parsing, sparse accessor rejection, and real GLB VAO binding" {
  // Build a 1-mesh, 2-primitive GLB and verify both primitives + mesh_prim_ranges
  let bin = FixedArray::make(116, b'\x00')
  let f1 = (1.0 : Float).reinterpret_as_uint()
  let fh = (0.5 : Float).reinterpret_as_uint()
  write_u32_le_arr(bin, 12, f1)
  write_u32_le_arr(bin, 28, f1)
  for v = 0; v < 3; v = v + 1 {
    write_u32_le_arr(bin, 36 + v * 12 + 8, f1)
    write_u32_le_arr(bin, 72 + v * 12, fh)
    write_u32_le_arr(bin, 72 + v * 12 + 4, fh)
    write_u32_le_arr(bin, 72 + v * 12 + 8, fh)
  }
  write_u16_le_arr(bin, 108, 0)
  write_u16_le_arr(bin, 110, 1)
  write_u16_le_arr(bin, 112, 2)
  let prim_json = "{\"attributes\":{\"POSITION\":0,\"NORMAL\":1,\"COLOR_0\":2},\"indices\":3}"
  let json_raw = "{\"asset\":{\"version\":\"2.0\"},\"buffers\":[{\"byteLength\":114}],\"bufferViews\":[{\"buffer\":0,\"byteOffset\":0,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":36,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":72,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":108,\"byteLength\":6}],\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":1,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":2,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":3,\"componentType\":5123,\"count\":3,\"type\":\"SCALAR\"}],\"meshes\":[{\"name\":\"multi\",\"primitives\":[\{prim_json},\{prim_json}]}],\"nodes\":[{\"name\":\"root_multi\",\"mesh\":0}]}"
  let jb = @utf8.encode(json_raw)
  let pad = (4 - jb.length() % 4) % 4
  let jlen = jb.length() + pad
  let tlen = 12 + 8 + jlen + 8 + bin.length()
  let out = FixedArray::make(tlen, b'\x00')
  write_u32_le_arr(out, 0, GLB_MAGIC)
  write_u32_le_arr(out, 4, 2U)
  write_u32_le_arr(out, 8, tlen.reinterpret_as_uint())
  write_u32_le_arr(out, 12, jlen.reinterpret_as_uint())
  write_u32_le_arr(out, 16, GLB_CHUNK_JSON)
  for i = 0; i < jb.length(); i = i + 1 { out[20 + i] = jb[i] }
  for i = 0; i < pad; i = i + 1 { out[20 + jb.length() + i] = b' ' }
  let bh = 20 + jlen
  write_u32_le_arr(out, bh, bin.length().reinterpret_as_uint())
  write_u32_le_arr(out, bh + 4, GLB_CHUNK_BIN)
  for i = 0; i < bin.length(); i = i + 1 { out[bh + 8 + i] = bin[i] }

  let parsed = match parse_glb(Bytes::from_array(out)) {
    Ok(a) => a
    Err(_) => abort("multi-primitive GLB parse failed")
  }
  assert_eq(parsed.meshes.length(), 2)
  assert_eq(parsed.mesh_prim_ranges, [(0, 2)])
  assert_eq(parsed.total_triangles, 2)

  // Verify upload_glb_asset binds real interleaved GLB VAOs (BindGlbVao op per primitive)
  let mock = MockWebGL2::new()
  assert_eq(
    WebGL2Port::open_context(mock, ContextProfile::selunecraft_v3()),
    Ok(1),
  )
  let gpu = match upload_glb_asset(mock, "multi", parsed) {
    Ok(g) => g
    Err(_) => abort("upload_glb_asset failed")
  }
  assert_eq(gpu.primitives.length(), 2)
  let mut bind_glb_count = 0
  for op in mock.recorded_ops() {
    match op {
      MockOp::BindGlbVao(_, _, _, stride) => {
        assert_eq(stride, GLB_INTERLEAVED_STRIDE)
        bind_glb_count = bind_glb_count + 1
      }
      _ => ()
    }
  }
  assert_eq(bind_glb_count, 2)

  // Negative control: sparse accessor rejected cleanly
  let sparse_raw = "{\"asset\":{\"version\":\"2.0\"},\"buffers\":[{\"byteLength\":114}],\"bufferViews\":[{\"buffer\":0,\"byteOffset\":0,\"byteLength\":36}],\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\",\"sparse\":{\"count\":1}}],\"meshes\":[]}"
  let sb = @utf8.encode(sparse_raw)
  let spad = (4 - sb.length() % 4) % 4
  let sjlen = sb.length() + spad
  let stlen = 12 + 8 + sjlen + 8 + bin.length()
  let sout = FixedArray::make(stlen, b'\x00')
  write_u32_le_arr(sout, 0, GLB_MAGIC)
  write_u32_le_arr(sout, 4, 2U)
  write_u32_le_arr(sout, 8, stlen.reinterpret_as_uint())
  write_u32_le_arr(sout, 12, sjlen.reinterpret_as_uint())
  write_u32_le_arr(sout, 16, GLB_CHUNK_JSON)
  for i = 0; i < sb.length(); i = i + 1 { sout[20 + i] = sb[i] }
  for i = 0; i < spad; i = i + 1 { sout[20 + sb.length() + i] = b' ' }
  let sbh = 20 + sjlen
  write_u32_le_arr(sout, sbh, bin.length().reinterpret_as_uint())
  write_u32_le_arr(sout, sbh + 4, GLB_CHUNK_BIN)
  for i = 0; i < bin.length(); i = i + 1 { sout[sbh + 8 + i] = bin[i] }
  match parse_glb(Bytes::from_array(sout)) {
    Err(GlbError::BadAttributeFormat(_)) => ()
    _ => abort("expected BadAttributeFormat for sparse accessor")
  }
}
