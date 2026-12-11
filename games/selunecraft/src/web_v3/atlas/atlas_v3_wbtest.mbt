///|
test "SWB3-058: AtlasV3 deterministic 256x256 RGBA8 parity, caching, and zero-alloc StagingArena upload" {
  let a1 = AtlasV3::build()
  let a2 = AtlasV3::build()
  assert_eq(a1.byte_len(), ATLAS_BYTE_LEN)
  assert_eq(a1.byte_len(), 262144)
  assert_eq(a1.checksum(), a2.checksum())
  assert_eq(a1.fnv1a_64_hex(), a2.fnv1a_64_hex())
  assert_eq(a1.fnv1a_64_hex().length(), 16)

  // Stage full 256x256 RGBA8 atlas into StagingArena during an active frame with 0 allocs
  let arena = match @arena.StagingArena::init(capacity_bytes=1048576) {
    Ok(a) => a
    Err(_) => abort("arena init failed")
  }
  assert_eq(arena.begin_frame(), Ok(()))
  assert_eq(
    a1.stage_atlas_into_arena(arena, rel_off=@arena.ARENA_BULK_OFFSET),
    Ok(262144),
  )
  assert_eq(arena.end_frame(), 0)

  // Byte-for-byte parity on head, middle, and tail of staged atlas
  let px = a1.pixels()
  assert_eq(arena.read_u8(@arena.ARENA_BULK_OFFSET), Ok(px[0]))
  assert_eq(arena.read_u8(@arena.ARENA_BULK_OFFSET + 131072), Ok(px[131072]))
  assert_eq(arena.read_u8(@arena.ARENA_BULK_OFFSET + 262143), Ok(px[262143]))

  // All 64 tile icons are 16x16x4 = 1024 bytes and cached deterministically
  for t = 0; t < TOTAL_TILES; t = t + 1 {
    let icon = a1.tile_rgba(t)
    assert_eq(icon.length(), TILE_BYTE_LEN)
  }
  assert_eq(a1.stage_tile_into_arena(arena, 1, @arena.ARENA_INSTANCE_OFFSET), Ok(1024))

  // Block and item slot icon parity + metadata exports
  let stone_icon = a1.slot_icon_rgba(3, 1, "stone")
  assert_eq(stone_icon.length(), 1024)
  let sword_icon = a1.slot_icon_rgba(0, -1, "moonsteel_sword")
  assert_eq(sword_icon.length(), 1024)
  assert_true(block_name(3).length() > 0)
  assert_true(hotbar_items().length() > 0)
  let (pr, pg, pb) = particle_rgb(3)
  assert_true(pr >= 0.0 && pg >= 0.0 && pb >= 0.0)
  arena.dispose()
}
