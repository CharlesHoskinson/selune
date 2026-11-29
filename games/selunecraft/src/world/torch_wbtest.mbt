///|
test "torches attach to floor and four walls and detach when their support changes" {
  let w = World::generate(42UL)
  assert_true(w.set_block(16, 42, 16, BLOCK_STONE))
  let attachments = [
    (16, 43, 16, (0, -1, 0)),
    (15, 42, 16, (1, 0, 0)),
    (17, 42, 16, (-1, 0, 0)),
    (16, 42, 15, (0, 0, 1)),
    (16, 42, 17, (0, 0, -1)),
  ]
  for attachment in attachments {
    let (x, y, z, offset) = attachment
    assert_true(w.set_block(x, y, z, BLOCK_AIR))
    assert_true(w.place_torch(x, y, z, 16, 42, 16))
    assert_eq(torch_support_offset(w.get_meta(x, y, z)), Some(offset))
    assert_eq(w.get_block_light(x, y, z), 14)
  }
  assert_eq(w.get_block_light(14, 42, 16), 13)

  // Breaking the floor below a wall torch must leave it attached.
  assert_true(w.set_block(15, 41, 16, BLOCK_STONE))
  assert_true(w.set_block(15, 41, 16, BLOCK_AIR))
  assert_eq(w.get_block(15, 42, 16), BLOCK_TORCH)
  assert_true(w.set_block(16, 42, 16, BLOCK_MARBLE))
  assert_eq(w.get_block(15, 42, 16), BLOCK_TORCH)

  assert_true(w.set_block(16, 42, 16, BLOCK_WATER))
  for attachment in attachments {
    let (x, y, z, _) = attachment
    assert_eq(w.get_block(x, y, z), BLOCK_AIR)
    assert_eq(w.get_block_light(x, y, z), 0)
  }
  assert_eq(w.get_block_light(14, 42, 16), 0)
}

///|
test "torches refuse nonadjacent, ceiling, non-solid and occupied attachment sites" {
  let w = World::generate(42UL)
  assert_true(w.set_block(24, 42, 24, BLOCK_AIR))
  assert_true(w.set_block(24, 43, 24, BLOCK_STONE))
  assert_false(w.place_torch(24, 42, 24, 24, 43, 24))
  assert_true(w.set_block(24, 42, 25, BLOCK_MOONFLOWER))
  assert_false(w.place_torch(24, 42, 24, 24, 42, 25))
  assert_true(w.set_block(24, 42, 26, BLOCK_STONE))
  assert_false(w.place_torch(24, 42, 24, 24, 42, 26))
  assert_true(w.set_block(24, 41, 24, BLOCK_STONE))
  assert_false(w.place_torch(24, 42, 24, 24, 42, 25))
  assert_true(w.set_block(24, 42, 24, BLOCK_WATER))
  assert_false(w.place_torch(24, 42, 24, 24, 41, 24))
  assert_eq(w.get_block(24, 42, 24), BLOCK_WATER)
}
