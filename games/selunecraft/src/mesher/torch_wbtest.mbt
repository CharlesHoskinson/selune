///|
test "torch mesh rests on the floor or leans out of the recorded wall face" {
  let w = @world.World::generate(42UL)
  let x = 6
  let y = 42
  let z = 6
  assert_true(w.set_block(x, y, z, @world.BLOCK_AIR))
  assert_true(w.set_block(x, y - 1, z, @world.BLOCK_STONE))
  assert_true(w.place_torch(x, y, z, x, y - 1, z))
  assert_torch_mesh(w, 42.0, 6.5, 6.5)
  assert_true(w.set_block(x, y - 1, z, @world.BLOCK_AIR))
  assert_true(w.set_block(x, y, z + 1, @world.BLOCK_STONE))
  assert_true(w.place_torch(x, y, z, x, y, z + 1))
  assert_torch_mesh(w, 42.25, 6.98, 6.65)
  assert_true(w.set_block(x, y, z + 1, @world.BLOCK_AIR))
  assert_true(w.set_block_with_meta(x, y, z, @world.BLOCK_TORCH, 48))
  assert_torch_mesh(w, 42.0, 6.5, 6.5)
}

///|
fn assert_torch_mesh(
  world : @world.World,
  base_y : Double,
  base_z : Double,
  top_z : Double,
) -> Unit raise {
  let mesh = mesh_chunk(world, 0).cutout
  let mut verts = 0
  let mut sum_base_z = 0.0
  let mut sum_top_z = 0.0
  for i = 0; i < mesh.length(); i = i + VERTEX_FLOATS {
    if mesh[i + 5] == TILE_TORCH {
      assert_eq(mesh[i + 9], 14.0)
      if mesh[i + 4] == 1.0 {
        assert_true((mesh[i + 1] - base_y).abs() < 0.001)
        sum_base_z = sum_base_z + mesh[i + 2]
      } else {
        sum_top_z = sum_top_z + mesh[i + 2]
      }
      verts = verts + 1
    }
  }
  assert_eq(verts, 24)
  assert_true((sum_base_z / 12.0 - base_z).abs() < 0.001)
  assert_true((sum_top_z / 12.0 - top_z).abs() < 0.001)
}
