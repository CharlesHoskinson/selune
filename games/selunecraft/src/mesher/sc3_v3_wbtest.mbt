///|
test "SC3-B-004 pack_vertex and unpack_vertex exact 8-byte bit layout round-trip" {
  assert_eq(PACKED_VERTEX_LAYOUT_VERSION, 1)
  assert_eq(PACKED_VERTEX_BYTES, 8)
  let sample : VertexAttrs = {
    x: 13,
    y: 7,
    z: 16,
    normal: PACKED_NORMAL_POS_Z,
    ao: 2,
    u: 12,
    v: 9,
    emissive: 1,
    tile: 3001,
    block_light: 14,
    sky_light: 11,
    pass: PASS_WATER,
  }
  guard pack_vertex(sample) is Some((w0, w1)) else {
    fail("expected valid vertex to pack")
  }
  // Verify exact bit-field placement in Word 0 and Word 1
  assert_eq((w0 & 0x1FU).reinterpret_as_int(), 13)
  assert_eq(((w0 >> 5) & 0x1FU).reinterpret_as_int(), 7)
  assert_eq(((w0 >> 10) & 0x1FU).reinterpret_as_int(), 16)
  assert_eq(((w0 >> 15) & 0x7U).reinterpret_as_int(), 4)
  assert_eq(((w0 >> 18) & 0x3U).reinterpret_as_int(), 2)
  assert_eq(((w0 >> 20) & 0x1FU).reinterpret_as_int(), 12)
  assert_eq(((w0 >> 25) & 0x1FU).reinterpret_as_int(), 9)
  assert_eq(((w0 >> 30) & 0x1U).reinterpret_as_int(), 1)
  assert_eq((w0 >> 31) & 0x1U, 0U)

  assert_eq((w1 & 0xFFFU).reinterpret_as_int(), 3001)
  assert_eq(((w1 >> 12) & 0xFU).reinterpret_as_int(), 14)
  assert_eq(((w1 >> 16) & 0xFU).reinterpret_as_int(), 11)
  assert_eq(((w1 >> 20) & 0x3U).reinterpret_as_int(), 2)
  assert_eq(w1 >> 22, 0U)

  assert_eq(unpack_vertex(w0, w1), sample)

  // Verify exact 8-byte little-endian byte buffer round-trip
  guard pack_vertex_bytes(sample) is Some(bytes) else {
    fail("expected 8-byte buffer")
  }
  assert_eq(bytes.length(), 8)
  assert_eq(unpack_vertex_bytes(bytes), Some(sample))

  // Verify minimum and maximum legal boundaries
  let min_v : VertexAttrs = {
    x: 0,
    y: 0,
    z: 0,
    normal: 0,
    ao: 0,
    u: 0,
    v: 0,
    emissive: 0,
    tile: 0,
    block_light: 0,
    sky_light: 0,
    pass: 0,
  }
  let max_v : VertexAttrs = {
    x: 16,
    y: 16,
    z: 16,
    normal: 5,
    ao: 3,
    u: 16,
    v: 16,
    emissive: 1,
    tile: 4095,
    block_light: 15,
    sky_light: 15,
    pass: 2,
  }
  guard pack_vertex_bytes(min_v) is Some(min_b) else {
    fail("min_v should pack")
  }
  guard pack_vertex_bytes(max_v) is Some(max_b) else {
    fail("max_v should pack")
  }
  assert_eq(unpack_vertex_bytes(min_b), Some(min_v))
  assert_eq(unpack_vertex_bytes(max_b), Some(max_v))
  guard pack_vertices_bytes([min_v, sample, max_v]) is Some(batch) else {
    fail("batch should pack")
  }
  assert_eq(batch.length(), 24)
}

///|
test "SC3-B-004 negative control rejects every out-of-range vertex field and bad reserved bits" {
  let ok : VertexAttrs = {
    x: 1,
    y: 2,
    z: 3,
    normal: 2,
    ao: 3,
    u: 1,
    v: 1,
    emissive: 0,
    tile: 10,
    block_light: 8,
    sky_light: 15,
    pass: PASS_OPAQUE,
  }
  let bad_cases : Array[VertexAttrs] = [
    { ..ok, x: -1 },
    { ..ok, x: 17 },
    { ..ok, y: -1 },
    { ..ok, y: 17 },
    { ..ok, z: -1 },
    { ..ok, z: 17 },
    { ..ok, normal: -1 },
    { ..ok, normal: 6 },
    { ..ok, ao: -1 },
    { ..ok, ao: 4 },
    { ..ok, u: -1 },
    { ..ok, u: 17 },
    { ..ok, v: -1 },
    { ..ok, v: 17 },
    { ..ok, emissive: -1 },
    { ..ok, emissive: 2 },
    { ..ok, tile: -1 },
    { ..ok, tile: 4096 },
    { ..ok, block_light: -1 },
    { ..ok, block_light: 16 },
    { ..ok, sky_light: -1 },
    { ..ok, sky_light: 16 },
    { ..ok, pass: -1 },
    { ..ok, pass: 3 },
  ]
  for bad in bad_cases {
    assert_eq(pack_vertex(bad), None)
    assert_eq(pack_vertex_bytes(bad), None)
  }
  // Reject non-8-byte buffers and buffers with reserved bits set
  assert_eq(unpack_vertex_bytes(Bytes::make(7, b'\x00')), None)
  assert_eq(unpack_vertex_bytes(Bytes::make(9, b'\x00')), None)
  let bad_reserved_w0 = Bytes::from_array([
    b'\x00', b'\x00', b'\x00', b'\x80', b'\x00', b'\x00', b'\x00', b'\x00',
  ])
  assert_eq(unpack_vertex_bytes(bad_reserved_w0), None)
  let bad_reserved_w1 = Bytes::from_array([
    b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x40', b'\x00',
  ])
  assert_eq(unpack_vertex_bytes(bad_reserved_w1), None)
}

///|
fn count_top_quads(quads : Array[GreedyQuad]) -> Int32 {
  let mut n = 0
  for q in quads {
    if q.normal == PACKED_NORMAL_POS_Y {
      n = n + 1
    }
  }
  n
}

///|
fn make_uniform_floor(
  block_id : Int32,
  material : Int32,
  pass : Int32,
  block_light : Int32,
  sky_light : Int32,
) -> SubchunkView {
  let sub = SubchunkView::new(default_sky_light=sky_light)
  let cell = VoxelCell::block(block_id, material, pass~)
  for z = 0; z < 16; z = z + 1 {
    for x = 0; x < 16; x = x + 1 {
      sub.set(x, 0, z, cell)
      sub.set_light(x, 1, z, block_light, sky_light)
    }
  }
  sub
}

///|
test "SC3-B-003 greedy_mesh merges flat, lit, water, and cutout 16x16 floors into 1 top quad matching unmerged" {
  // 1) Flat opaque floor
  let flat = make_uniform_floor(1, 3, PASS_OPAQUE, 0, 15)
  let flat_m = greedy_mesh(flat)
  let flat_u = unmerged_mesh(flat)
  assert_eq(count_top_quads(flat_m.opaque_quads), 1)
  assert_eq(count_top_quads(flat_u.opaque_quads), 256)
  assert_eq(flat_m.expand_faces(), flat_u.expand_faces())
  guard flat_m.pack_pass_bytes(PASS_OPAQUE) is Some(packed) else {
    fail("greedy opaque mesh should pack into 8-byte vertices")
  }
  assert_eq(packed.length(), flat_m.opaque_quads.length() * 6 * 8)

  // 2) Uniformly lit floor
  let lit = make_uniform_floor(1, 9, PASS_OPAQUE, 12, 4)
  let lit_m = greedy_mesh(lit)
  let lit_u = unmerged_mesh(lit)
  assert_eq(count_top_quads(lit_m.opaque_quads), 1)
  assert_eq(lit_m.expand_faces(), lit_u.expand_faces())

  // 3) Water floor
  let water = make_uniform_floor(2, 5, PASS_WATER, 0, 15)
  let water_m = greedy_mesh(water)
  let water_u = unmerged_mesh(water)
  assert_eq(count_top_quads(water_m.water_quads), 1)
  assert_eq(water_m.opaque_quads.length(), 0)
  assert_eq(water_m.expand_faces(), water_u.expand_faces())

  // 4) Cutout floor
  let cutout = make_uniform_floor(3, 8, PASS_CUTOUT, 0, 15)
  let cutout_m = greedy_mesh(cutout)
  let cutout_u = unmerged_mesh(cutout)
  assert_eq(count_top_quads(cutout_m.cutout_quads), 1)
  assert_eq(cutout_m.opaque_quads.length(), 0)
  assert_eq(cutout_m.expand_faces(), cutout_u.expand_faces())
}

///|
test "SC3-B-003 negative control never merges across darkened AO corner, light, material, tiling, shade, or pass" {
  // 1) Single corner darkened by ambient occlusion: opaque block at (5, 1, 5)
  let ao_sub = make_uniform_floor(1, 3, PASS_OPAQUE, 0, 15)
  ao_sub.set(5, 1, 5, VoxelCell::block(1, 3, pass=PASS_OPAQUE))
  let ao_m = greedy_mesh(ao_sub)
  let ao_u = unmerged_mesh(ao_sub)
  assert_true(count_top_quads(ao_m.opaque_quads) > 1)
  assert_eq(ao_m.expand_faces(), ao_u.expand_faces())
  // Verify every quad touching a darkened cell around (5, 0, 5) has AO < 3 and
  // no quad spans both darkened and un-darkened faces.
  for q in ao_m.opaque_quads {
    if q.normal == PACKED_NORMAL_POS_Y && q.slice == 0 {
      let has_dark = q.ao00 < 3 || q.ao10 < 3 || q.ao11 < 3 || q.ao01 < 3
      if has_dark {
        // Must be inside the 3x3 ring around (5, 5), never spanning across the floor
        assert_true(q.width <= 3 && q.height <= 3)
      }
    }
  }

  // 2) Single cell with differing block light
  let light_sub = make_uniform_floor(1, 3, PASS_OPAQUE, 0, 15)
  light_sub.set_light(7, 1, 7, 14, 15)
  let light_m = greedy_mesh(light_sub)
  let light_u = unmerged_mesh(light_sub)
  assert_true(count_top_quads(light_m.opaque_quads) > 1)
  assert_eq(light_m.expand_faces(), light_u.expand_faces())

  // 3) Single cell with differing material
  let mat_sub = make_uniform_floor(1, 3, PASS_OPAQUE, 0, 15)
  mat_sub.set(4, 0, 4, VoxelCell::block(1, 15, pass=PASS_OPAQUE))
  let mat_m = greedy_mesh(mat_sub)
  let mat_u = unmerged_mesh(mat_sub)
  assert_true(count_top_quads(mat_m.opaque_quads) > 1)
  assert_eq(mat_m.expand_faces(), mat_u.expand_faces())

  // 4) Single cell with differing tiling — verify tiling is preserved in packed vertices
  let tile_sub = make_uniform_floor(1, 3, PASS_OPAQUE, 0, 15)
  tile_sub.set(4, 0, 4, VoxelCell::block(1, 3, pass=PASS_OPAQUE, tiling=2))
  let tile_m = greedy_mesh(tile_sub)
  let tile_u = unmerged_mesh(tile_sub)
  assert_true(count_top_quads(tile_m.opaque_quads) > 1)
  assert_eq(tile_m.expand_faces(), tile_u.expand_faces())
  let mut saw_tiling_vertex = false
  for q in tile_m.opaque_quads {
    if q.normal == PACKED_NORMAL_POS_Y && q.tiling == 2 {
      let verts = q.triangle_vertices()
      assert_eq(verts[0].tile, (2 << 8) | 3)
      guard pack_vertex_bytes(verts[0]) is Some(vb) else {
        fail("tiling vertex must pack")
      }
      assert_eq(unpack_vertex_bytes(vb), Some(verts[0]))
      saw_tiling_vertex = true
    }
  }
  assert_true(saw_tiling_vertex)

  // 5) Single cell with differing shade — verify shade is preserved in packed vertices
  let shade_sub = make_uniform_floor(1, 3, PASS_OPAQUE, 0, 15)
  shade_sub.set(4, 0, 4, VoxelCell::block(1, 3, pass=PASS_OPAQUE, shade=1))
  let shade_m = greedy_mesh(shade_sub)
  let shade_u = unmerged_mesh(shade_sub)
  assert_true(count_top_quads(shade_m.opaque_quads) > 1)
  assert_eq(shade_m.expand_faces(), shade_u.expand_faces())
  let mut saw_shaded_vertex = false
  let mut saw_unshaded_vertex = false
  for q in shade_m.opaque_quads {
    if q.normal == PACKED_NORMAL_POS_Y && q.slice == 0 {
      let verts = q.triangle_vertices()
      if q.shade == 1 {
        assert_eq(verts[0].ao, 2)
        guard pack_vertex_bytes(verts[0]) is Some(vb) else {
          fail("shaded vertex must pack")
        }
        assert_eq(unpack_vertex_bytes(vb), Some(verts[0]))
        saw_shaded_vertex = true
      } else {
        assert_eq(verts[0].ao, 3)
        saw_unshaded_vertex = true
      }
    }
  }
  assert_true(saw_shaded_vertex)
  assert_true(saw_unshaded_vertex)

  // 6) Single cell with differing pass (cutout inside opaque floor)
  let pass_sub = make_uniform_floor(1, 3, PASS_OPAQUE, 0, 15)
  pass_sub.set(4, 0, 4, VoxelCell::block(3, 3, pass=PASS_CUTOUT))
  let pass_m = greedy_mesh(pass_sub)
  let pass_u = unmerged_mesh(pass_sub)
  assert_true(count_top_quads(pass_m.opaque_quads) > 1)
  assert_eq(count_top_quads(pass_m.cutout_quads), 1)
  assert_eq(pass_m.expand_faces(), pass_u.expand_faces())
}
