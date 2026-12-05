///|
test "SWB3-018/OD-2: staging arena 600 warmed frames zero allocs + exact f32/uvec2/SC3C parity" {
  let arena = match StagingArena::init(capacity_bytes=1048576) {
    Ok(a) => a
    Err(_) => abort("arena init failed")
  }
  assert_eq(arena.capacity(), 1048576)
  assert_eq(arena.is_disposed(), false)

  // 600 warmed frames with varying entity & packed uvec2 counts
  for f = 0; f < 600; f = f + 1 {
    assert_eq(arena.begin_frame(), Ok(()))
    // Matrix at uniform offset
    for i = 0; i < 16; i = i + 1 {
      let v = Float::from_double((i + f).to_double() * 0.25)
      assert_eq(arena.write_f32(ARENA_UNIFORM_OFFSET + i * 4, v), Ok(()))
    }
    // Varying entity instances at instance offset
    let ent_count = f % 5 * 16
    for e = 0; e < ent_count; e = e + 1 {
      let off = ARENA_INSTANCE_OFFSET + e * 44
      assert_eq(arena.write_f32(off, Float::from_double(e.to_double())), Ok(()))
    }
    // Varying packed uvec2 vertices at bulk offset
    let vtx_count = 32 + f % 4 * 32
    for v = 0; v < vtx_count; v = v + 1 {
      let off = ARENA_BULK_OFFSET + v * 8
      assert_eq(
        arena.write_u32(off, ((v << 8) | (f & 0xFF)).reinterpret_as_uint()),
        Ok(()),
      )
      assert_eq(
        arena.write_u32(off + 4, (0xA5000000 | v).reinterpret_as_uint()),
        Ok(()),
      )
    }
    assert_eq(arena.end_frame(), 0)
  }

  // Verify final frame payload integrity
  assert_eq(
    arena.read_f32(ARENA_UNIFORM_OFFSET),
    Ok(Float::from_double(599.0 * 0.25)),
  )
  assert_eq(
    arena.read_f32(ARENA_UNIFORM_OFFSET + 60),
    Ok(Float::from_double((15 + 599).to_double() * 0.25)),
  )
  assert_eq(
    arena.read_u32(ARENA_BULK_OFFSET),
    Ok((599 & 0xFF).reinterpret_as_uint()),
  )
  assert_eq(
    arena.read_u32(ARENA_BULK_OFFSET + 4),
    Ok(0xA5000000U),
  )

  // Verify 24,588-byte canonical SC3C chunk round-trip
  let raw = FixedArray::make(24588, b'\x00')
  raw[0] = b'S'
  raw[1] = b'C'
  raw[2] = b'3'
  raw[3] = b'C'
  for i = 4; i < 24588; i = i + 1 {
    raw[i] = ((i * 17 + 3) & 0xFF).to_byte()
  }
  let sc3c = Bytes::from_array(raw)
  assert_eq(arena.write_bytes(ARENA_BULK_OFFSET, sc3c), Ok(24588))
  assert_eq(arena.read_bytes(ARENA_BULK_OFFSET, 24588), Ok(sc3c))

  // Negative controls: alignment, OOB, cap overflow, and disposal
  assert_eq(
    arena.write_f32(2, 1.0F),
    Err(UnalignedAccess(offset=2, align=4)),
  )
  assert_eq(
    arena.validate_slice(1048570, 16),
    Err(OutOfBounds(offset=1048570, len=16, capacity=1048576)),
  )
  assert_true(
    StagingArena::init(capacity_bytes=ARENA_MAX_BYTES + 1) is Err(InvalidCapacity(_)),
  )
  arena.dispose()
  assert_eq(arena.is_disposed(), true)
  assert_eq(arena.write_u8(0, b'\x01'), Err(Disposed))
}
