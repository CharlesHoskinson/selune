///|
/// Held-out black-box acceptance suite for SC2-013:
/// Continuous tod at 1/24000 per tick (20-minute day), 8 lunar phases with
/// brightness/spawn multipliers, block light propagation (torch 14, lantern 15,
/// Tears Crystal 15), local chunk relighting, sky light, and 11-float vertex stride.

///|
test "sc2_013_continuous_24000_tick_day_and_8_lunar_phases" {
  assert_eq(@survival.DAY_TICKS, 24000)
  assert_eq(@survival.DAY_DURATION_S, 1200.0)
  assert_eq(@survival.LUNAR_PHASES, 8)
  // Start at tod = 0.0, phase 0 (New Moon); 24000 ticks -> tod back at ~0.0, phase 1
  let sky = @survival.SkyState::new(tod=0.0, lunar_phase=0)
  for _ in 0..<24000 {
    sky.step_tick()
  }
  assert_true(sky.tod < 0.0001 || (1.0 - sky.tod) < 0.0001)
  assert_eq(sky.lunar_phase, 1)
  // Advancing 7 more full days cycles through all 8 lunar phases back to 0
  for day in 2..<=8 {
    sky.step(@survival.DAY_DURATION_S)
    assert_eq(sky.lunar_phase, day % 8)
  }
  // New Moon (phase 0): night_brightness = 0.15, spawn_mult = 1.5
  assert_true((@survival.lunar_night_brightness(0) - 0.15).abs() < 0.0001)
  assert_true((@survival.lunar_spawn_mult(0) - 1.5).abs() < 0.0001)
  // Full Selune (phase 4): night_brightness = 0.45, spawn_mult = 0.5
  assert_true((@survival.lunar_night_brightness(4) - 0.45).abs() < 0.0001)
  assert_true((@survival.lunar_spawn_mult(4) - 0.5).abs() < 0.0001)
  // All 8 phases stay bounded in [0.15, 0.45] / [0.5, 1.5], named, monotonic 0..4
  for p in 0..<8 {
    let b = @survival.lunar_night_brightness(p)
    let sm = @survival.lunar_spawn_mult(p)
    assert_true(b >= 0.15 - 0.0001 && b <= 0.45 + 0.0001)
    assert_true(sm >= 0.5 - 0.0001 && sm <= 1.5 + 0.0001)
    let s = @survival.SkyState::new(tod=0.75, lunar_phase=p)
    assert_true(s.phase_name().length() > 0)
    assert_true((s.night_brightness() - b).abs() < 0.0001)
    assert_true((s.spawn_mult() - sm).abs() < 0.0001)
  }
  for p in 0..<4 {
    assert_true(
      @survival.lunar_night_brightness(p) <
      @survival.lunar_night_brightness(p + 1),
    )
    assert_true(@survival.lunar_spawn_mult(p) > @survival.lunar_spawn_mult(p + 1))
  }
  // Noon vs Midnight daylight & is_night
  let noon = @survival.SkyState::new(tod=0.25, lunar_phase=0)
  let midnight = @survival.SkyState::new(tod=0.75, lunar_phase=0)
  assert_false(noon.is_night())
  assert_true(midnight.is_night())
  assert_true(noon.daylight() > midnight.daylight())
}

///|
test "sc2_013_block_light_propagation_torch_lantern_tears_and_local_relight" {
  let w = @world.World::generate(42UL)
  // Build a dark sealed stone corridor: floor y=18, corridor air y=19..21, roof y=22,
  // along x=18..42, z=18..22 (interior x=19..41, z=19..21)
  for x in 18..<=42 {
    for z in 18..<=22 {
      for y in 18..<=22 {
        let is_wall = x == 18 ||
          x == 42 ||
          z == 18 ||
          z == 22 ||
          y == 18 ||
          y == 22
        let _ = w.set_block(
          x,
          y,
          z,
          if is_wall {
            @world.BLOCK_STONE
          } else {
            @world.BLOCK_AIR
          },
        )
      }
    }
  }
  w.recompute_all_light()
  // Sealed chamber starts completely dark (block light 0, sky light 0)
  assert_eq(w.get_block_light(20, 20, 20), 0)
  assert_eq(w.get_sky_light(20, 20, 20), 0)
  // Place Torch at (20, 20, 20): light 14 at source, 13 at +1, 9 at +5, 0 at +14
  assert_true(w.set_block(20, 20, 20, @world.BLOCK_TORCH))
  assert_eq(w.get_block_light(20, 20, 20), 14)
  assert_eq(w.get_block_light(21, 20, 20), 13)
  assert_eq(w.get_block_light(25, 20, 20), 9)
  assert_eq(w.get_block_light(34, 20, 20), 0)
  // Remove Torch -> light returns to 0
  assert_true(w.set_block(20, 20, 20, @world.BLOCK_AIR))
  assert_eq(w.get_block_light(20, 20, 20), 0)
  assert_eq(w.get_block_light(25, 20, 20), 0)
  // Place Lantern (level 15): 15 at source, 10 at +5
  assert_eq(@world.block_emission(@world.BLOCK_LANTERN), 15)
  assert_true(w.set_block(20, 20, 20, @world.BLOCK_LANTERN))
  assert_eq(w.get_block_light(20, 20, 20), 15)
  assert_eq(w.get_block_light(25, 20, 20), 10)
  assert_true(w.set_block(20, 20, 20, @world.BLOCK_AIR))
  // Place Tears Crystal: emissive light drops by 1 per voxel from its emission level
  let tears_emit = @world.block_emission(@world.BLOCK_TEARS_CRYSTAL)
  assert_true(tears_emit >= 12 && tears_emit <= 15)
  assert_true(w.set_block(20, 20, 20, @world.BLOCK_TEARS_CRYSTAL))
  assert_eq(w.get_block_light(20, 20, 20), tears_emit)
  assert_eq(w.get_block_light(23, 20, 20), tears_emit - 3)
  assert_true(w.set_block(20, 20, 20, @world.BLOCK_AIR))
  // Local relight: clear all chunk dirty flags, edit in center chunk (3,3) at (56,28,56)
  while w.pop_dirty_chunk() >= 0 {
    ()
  }
  assert_eq(w.dirty_count(), 0)
  assert_true(w.set_block(56, 28, 56, @world.BLOCK_TORCH))
  let mut touched = 0
  let mut idx = w.pop_dirty_chunk()
  while idx >= 0 {
    let cx = idx % @world.WORLD_CHUNKS_X
    let cz = idx / @world.WORLD_CHUNKS_X
    assert_true((cx - 3).abs() <= 1 && (cz - 3).abs() <= 1)
    touched += 1
    idx = w.pop_dirty_chunk()
  }
  assert_true(touched >= 1 && touched <= 9)
}

///|
test "sc2_013_mesher_11_float_stride_sky_light_and_cutout_geometry" {
  assert_eq(@mesher.VERTEX_FLOATS, 11)
  let w = @world.World::generate(42UL)
  // Build inside chunk (3, 3) (x=48..63, z=48..63):
  // 1) Open-sky grass platform at (52, 34, 52) with clear air all the way to y=47
  // 2) Sealed dark stone cave at x=54..60, z=54..60, floor y=18, air y=19..21, roof y=22
  for x in 50..<=54 {
    for z in 50..<=54 {
      let _ = w.set_block(x, 34, z, @world.BLOCK_GRASS)
      for y in 35..<@world.WORLD_H {
        let _ = w.set_block(x, y, z, @world.BLOCK_AIR)
      }
    }
  }
  for x in 54..<=60 {
    for z in 54..<=60 {
      for y in 18..<=22 {
        let is_shell = x == 54 ||
          x == 60 ||
          z == 54 ||
          z == 60 ||
          y == 18 ||
          y == 22
        let _ = w.set_block(
          x,
          y,
          z,
          if is_shell {
            @world.BLOCK_STONE
          } else {
            @world.BLOCK_AIR
          },
        )
      }
    }
  }
  // Also place a Torch on the open platform to verify cutout geometry
  assert_true(w.set_block(51, 35, 51, @world.BLOCK_TORCH))
  w.recompute_all_light()
  // Verify voxel sky light values before meshing
  assert_eq(w.get_sky_light(52, 35, 52), 15)
  assert_eq(w.get_sky_light(57, 19, 57), 0)
  // Mesh chunk (3, 3)
  let cidx = @world.World::chunk_index(3, 3)
  let mesh = @mesher.mesh_chunk(w, cidx)
  let quad_floats = 6 * @mesher.VERTEX_FLOATS
  assert_eq(quad_floats, 66)
  assert_eq(mesh.solid.length() % quad_floats, 0)
  assert_eq(mesh.water.length() % quad_floats, 0)
  assert_eq(mesh.glass.length() % quad_floats, 0)
  assert_eq(mesh.cutout.length() % quad_floats, 0)
  assert_true(mesh.cutout_quads > 0)
  // Scan solid vertices: find top face of open-sky grass at (52..53, 35.0, 52..53)
  // and top face of sealed cave floor at (57..58, 19.0, 57..58)
  let mut found_open_sky_vert = false
  let mut found_cave_floor_vert = false
  let n_verts = mesh.solid.length() / @mesher.VERTEX_FLOATS
  for i in 0..<n_verts {
    let base = i * @mesher.VERTEX_FLOATS
    let vx = mesh.solid[base]
    let vy = mesh.solid[base + 1]
    let vz = mesh.solid[base + 2]
    let face_shade = mesh.solid[base + 6]
    let sky_l = mesh.solid[base + 10]
    assert_true(sky_l >= 0.0 && sky_l <= 15.0)
    // Open-sky grass top face (+Y has face_shade == 1.0, y == 35.0)
    if (vy - 35.0).abs() < 0.01 &&
      vx >= 52.0 &&
      vx <= 53.0 &&
      vz >= 52.0 &&
      vz <= 53.0 &&
      (face_shade - 1.0).abs() < 0.01 {
      assert_true((sky_l - 15.0).abs() < 0.01)
      found_open_sky_vert = true
    }
    // Sealed cave floor top face (y == 19.0, x in 57..58, z in 57..58)
    if (vy - 19.0).abs() < 0.01 &&
      vx >= 57.0 &&
      vx <= 58.0 &&
      vz >= 57.0 &&
      vz <= 58.0 &&
      (face_shade - 1.0).abs() < 0.01 {
      assert_true(sky_l.abs() < 0.01)
      found_cave_floor_vert = true
    }
  }
  assert_true(found_open_sky_vert)
  assert_true(found_cave_floor_vert)
}
