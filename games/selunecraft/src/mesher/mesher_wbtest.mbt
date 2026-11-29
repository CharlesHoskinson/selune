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
test "mesh_chunk face culling dramatically reduces faces vs naive 6 per block and keeps AO in [0.45, 1.0]" {
  let w = @world.World::generate(42UL)
  let center_idx = @world.World::chunk_index(3, 3)
  let mesh = mesh_chunk(w, center_idx)

  // Count non-air blocks in center chunk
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
  // Face culling must eliminate at least 75% of naive 6 faces per solid block.
  assert_true(mesh.quad_count * 4 < non_air * 6)
  // Exact 10 floats/vertex * 6 vertices/quad = 60 floats/quad.
  assert_eq(VERTEX_FLOATS, 10)
  assert_eq(
    mesh.solid.length() + mesh.water.length() + mesh.glass.length(),
    mesh.quad_count * 60,
  )
  assert_eq(mesh.solid.length() % 60, 0)
  assert_eq(mesh.water.length() % 60, 0)
  assert_eq(mesh.glass.length() % 60, 0)
  assert_eq(mesh.glass.length(), mesh.glass_quads * 60)

  // Verify every vertex has AO in [0.45, 1.0], valid tile ID in [0, 14], valid shade, and blockLight in [0, 1].
  let mut saw_ao_shadow = false
  let mut saw_block_light = false
  let mut i = 0
  while i < mesh.solid.length() {
    let tile = mesh.solid[i + 5]
    let shade = mesh.solid[i + 6]
    let ao = mesh.solid[i + 7]
    let em = mesh.solid[i + 8]
    let bl = mesh.solid[i + 9]
    assert_true(tile >= 0.0 && tile <= 14.0)
    assert_true(shade >= 0.54 && shade <= 1.01)
    assert_true(ao >= 0.45 && ao <= 1.0)
    assert_true(em == 0.0 || em == 1.0)
    assert_true(bl >= 0.0 && bl <= 1.0)
    if ao < 1.0 {
      saw_ao_shadow = true
    }
    if em == 0.0 && bl > 0.2 {
      saw_block_light = true
    }
    i = i + 10
  }
  assert_true(saw_ao_shadow)
  assert_true(saw_block_light)
}

///|
test "mesh_chunk separates water and glass buffers cleanly and culls glass-to-glass while keeping solid behind glass" {
  let w = @world.World::generate(7UL)
  // Clear a controlled 7x6x7 air chamber in chunk (0, 0) high above terrain (y = 32..37)
  for dy = 0; dy <= 5; dy = dy + 1 {
    for dz = 2; dz <= 8; dz = dz + 1 {
      for dx = 2; dx <= 8; dx = dx + 1 {
        let _ = w.set_block(dx, 32 + dy, dz, @world.BLOCK_AIR)
      }
    }
  }
  // Place a water pair, a 2-block glass pane next to marble, and a Tears Crystal next to Grass.
  let _ = w.set_block(4, 34, 4, @world.BLOCK_WATER)
  let _ = w.set_block(5, 34, 4, @world.BLOCK_WATER)
  let _ = w.set_block(4, 34, 6, @world.BLOCK_GLASS)
  let _ = w.set_block(5, 34, 6, @world.BLOCK_GLASS)
  let _ = w.set_block(6, 34, 6, @world.BLOCK_MARBLE)
  let _ = w.set_block(4, 34, 8, @world.BLOCK_TEARS_CRYSTAL)
  let _ = w.set_block(5, 33, 8, @world.BLOCK_GRASS)

  let mesh = mesh_chunk(w, @world.World::chunk_index(0, 0))
  assert_true(mesh.water.length() > 0)
  // 2 adjacent glass blocks have 12 total faces - 2 internal glass-to-glass culled faces = 10 glass quads!
  // Glass face touching marble at (6, 34, 6) MUST still be emitted!
  assert_eq(mesh.glass_quads, 10)
  assert_eq(mesh.glass.length(), 10 * 60)

  // Verify every glass vertex carries TILE_GLASS (10.0) and NO glass vertex appears in solid!
  let mut g = 0
  while g < mesh.glass.length() {
    assert_eq(mesh.glass[g + 5], TILE_GLASS)
    assert_true(mesh.glass[g + 9] >= 0.0 && mesh.glass[g + 9] <= 1.0)
    g = g + 10
  }

  // Verify all water vertices carry TILE_WATER (5.0) and emissive 0.0
  let mut i = 0
  while i < mesh.water.length() {
    assert_eq(mesh.water[i + 5], TILE_WATER)
    assert_eq(mesh.water[i + 8], 0.0)
    i = i + 10
  }

  // Verify solid buffer contains NO glass tiles, DOES contain marble face behind glass,
  // DOES contain emissive TEARS_CRYSTAL, and DOES light the Grass top face beside the crystal!
  let mut saw_crystal = false
  let mut saw_lit_grass = false
  let mut saw_marble_behind_glass = false
  let mut j = 0
  while j < mesh.solid.length() {
    let vx = mesh.solid[j]
    let vy = mesh.solid[j + 1]
    let vz = mesh.solid[j + 2]
    let tile = mesh.solid[j + 5]
    let em = mesh.solid[j + 8]
    let bl = mesh.solid[j + 9]
    assert_true(tile != TILE_GLASS)
    if tile == TILE_TEARS_CRYSTAL && em == 1.0 && bl == 1.0 {
      saw_crystal = true
    }
    if tile == TILE_GRASS_TOP && vy == 34.0 && vx >= 5.0 && vx <= 6.0 && vz >= 8.0 && vz <= 9.0 && bl > 0.7 {
      saw_lit_grass = true
    }
    // Marble at (6, 34, 6) West face sits at x == 6.0 facing Glass at (5, 34, 6)
    if (tile == TILE_MARBLE || tile == TILE_MARBLE_RUNE) && vx == 6.0 && vy >= 34.0 && vy <= 35.0 && vz >= 6.0 && vz <= 7.0 {
      saw_marble_behind_glass = true
    }
    j = j + 10
  }
  assert_true(saw_crystal)
  assert_true(saw_lit_grass)
  assert_true(saw_marble_behind_glass)
}
