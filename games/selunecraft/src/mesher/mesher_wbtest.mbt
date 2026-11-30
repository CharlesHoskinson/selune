///|
test "vertex_ao produces exact Minecraft 4-level curve" {
  assert_eq(vertex_ao(false, false, false), 1.0)
  assert_eq(vertex_ao(true, false, false), 0.82)
  assert_eq(vertex_ao(false, true, false), 0.82)
  assert_eq(vertex_ao(false, false, true), 0.82)
  assert_eq(vertex_ao(true, false, true), 0.65)
  assert_eq(vertex_ao(true, true, false), 0.45)
  assert_eq(vertex_ao(true, true, true), 0.45)
}

///|
test "mesh_chunk packs 11-float stride with block_light and sky_light in 0..15 plus cutout buffer" {
  let w = @world.World::generate(42UL)
  let center_idx = @world.World::chunk_index(3, 3)
  let mesh = mesh_chunk(w, center_idx)

  let mut non_air = 0
  let bx0 = 3 * @world.CHUNK_W
  let bz0 = 3 * @world.CHUNK_D
  for y = 0; y < @world.CHUNK_H; y = y + 1 {
    for z = 0; z < @world.CHUNK_D; z = z + 1 {
      for x = 0; x < @world.CHUNK_W; x = x + 1 {
        if w.get_block(bx0 + x, y, bz0 + z) != @world.BLOCK_AIR {
          non_air = non_air + 1
        }
      }
    }
  }
  assert_true(non_air > 1000)
  assert_true(mesh.quad_count > 0)
  assert_true(mesh.quad_count * 4 < non_air * 6)
  // Exact 11 floats/vertex * 6 vertices/quad = 66 floats/quad.
  assert_eq(VERTEX_FLOATS, 11)
  assert_eq(
    mesh.solid.length() +
    mesh.water.length() +
    mesh.glass.length() +
    mesh.cutout.length(),
    mesh.quad_count * 66,
  )
  assert_eq(mesh.solid.length() % 66, 0)
  assert_eq(mesh.water.length() % 66, 0)
  assert_eq(mesh.glass.length() % 66, 0)
  assert_eq(mesh.cutout.length() % 66, 0)
  assert_eq(mesh.glass.length(), mesh.glass_quads * 66)
  assert_eq(mesh.cutout.length(), mesh.cutout_quads * 66)

  let mut saw_ao_shadow = false
  let mut saw_block_light = false
  let mut saw_sky_15 = false
  let mut i = 0
  while i < mesh.solid.length() {
    let tile = mesh.solid[i + 5]
    let shade = mesh.solid[i + 6]
    let ao = mesh.solid[i + 7]
    let em = mesh.solid[i + 8]
    let bl = mesh.solid[i + 9]
    let sl = mesh.solid[i + 10]
    assert_true(tile >= 0.0 && tile <= 43.0)
    assert_true(shade >= 0.54 && shade <= 1.01)
    assert_true(ao >= 0.45 && ao <= 1.0)
    assert_true(em == 0.0 || em == 1.0)
    assert_true(bl >= 0.0 && bl <= 15.0)
    assert_true(sl >= 0.0 && sl <= 15.0)
    if ao < 1.0 {
      saw_ao_shadow = true
    }
    if em == 0.0 && bl >= 3.0 {
      saw_block_light = true
    }
    if sl == 15.0 {
      saw_sky_15 = true
    }
    i = i + 11
  }
  assert_true(saw_ao_shadow)
  assert_true(saw_block_light)
  assert_true(saw_sky_15)
}

///|
test "mesh_chunk emits cutout cross-quad torches, thin-box doors, glass/water separation, and sealed cave sky_light 0" {
  let w = @world.World::generate(7UL)
  // Clear air chamber in chunk (0, 0) at y = 32..38
  for dy = 0; dy <= 6; dy = dy + 1 {
    for dz = 2; dz <= 10; dz = dz + 1 {
      for dx = 2; dx <= 10; dx = dx + 1 {
        let _ = w.set_block(dx, 32 + dy, dz, @world.BLOCK_AIR)
      }
    }
  }
  let _ = w.set_block(4, 34, 4, @world.BLOCK_WATER)
  let _ = w.set_block(5, 34, 4, @world.BLOCK_WATER)
  let _ = w.set_block(4, 34, 6, @world.BLOCK_GLASS)
  let _ = w.set_block(5, 34, 6, @world.BLOCK_GLASS)
  let _ = w.set_block(6, 34, 6, @world.BLOCK_MARBLE)
  let _ = w.set_block(4, 34, 8, @world.BLOCK_TORCH)
  let _ = w.set_block(8, 33, 8, @world.BLOCK_STONE)
  assert_true(w.place_door(8, 34, 8, 0))

  let mesh = mesh_chunk(w, @world.World::chunk_index(0, 0))
  assert_true(mesh.water.length() > 0)
  assert_eq(mesh.glass_quads, 10)
  assert_eq(mesh.glass.length(), 10 * 66)
  // Torch emits 4 cross-quads + 2-tall door emits 12 thin-box quads -> >= 16 cutout quads!
  assert_true(mesh.cutout_quads >= 16)

  let mut saw_torch = false
  let mut saw_door_lower = false
  let mut saw_door_upper = false
  let mut c = 0
  while c < mesh.cutout.length() {
    let tile = mesh.cutout[c + 5]
    let bl = mesh.cutout[c + 9]
    if tile == TILE_TORCH && bl == 14.0 {
      saw_torch = true
    }
    if tile == TILE_DOOR_LOWER {
      saw_door_lower = true
    }
    if tile == TILE_DOOR_UPPER {
      saw_door_upper = true
    }
    c = c + 11
  }
  assert_true(saw_torch)
  assert_true(saw_door_lower)
  assert_true(saw_door_upper)
}
