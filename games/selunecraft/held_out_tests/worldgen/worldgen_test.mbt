///|
/// Held-out black-box acceptance suite for SC2-010 and SC2-011:
/// Deterministic world_hash across same seed, 3 biomes, snow > y=38,
/// >=2 surface cave mouths, 4 ore depth bands, 32-ID block table,
/// flowing water, 512 update budget, gravity sand, and door collision.

///|
fn is_tree_or_decor(id : Int) -> Bool {
  id == @world.BLOCK_WOOD ||
  id == @world.BLOCK_LEAVES ||
  id == @world.BLOCK_SILVERPINE_LOG ||
  id == @world.BLOCK_SILVERPINE_LEAVES ||
  id == @world.BLOCK_MOONFLOWER ||
  id == @world.BLOCK_GLOW_CACTUS ||
  id == @world.BLOCK_STARROOT ||
  id == @world.BLOCK_MARBLE ||
  id == @world.BLOCK_LANTERN ||
  id == @world.BLOCK_TEARS_CRYSTAL ||
  id == @world.BLOCK_WATER
}

///|
fn top_terrain_block(w : @world.World, x : Int, z : Int) -> (Int, Int) {
  for y = @world.WORLD_H - 1; y >= 0; y = y - 1 {
    let id = w.get_block(x, y, z)
    if id != @world.BLOCK_AIR && !is_tree_or_decor(id) {
      return (y, id)
    }
  }
  (0, @world.BLOCK_AIR)
}

///|
fn is_shrine_plaza(x : Int, z : Int) -> Bool {
  (x - 56).abs() <= 12 && (z - 56).abs() <= 12
}

///|
fn count_surface_cave_mouths(w : @world.World) -> Int {
  // Detect air pockets below a solid overhang (roof above) that directly border
  // an open-sky air column above water level, then cluster into distinct mouths.
  let open_sky_y : FixedArray[Int] = FixedArray::make(
    @world.WORLD_W * @world.WORLD_D,
    0,
  )
  for x in 0..<@world.WORLD_W {
    for z in 0..<@world.WORLD_D {
      let mut highest = 0
      for y = @world.WORLD_H - 1; y >= 0; y = y - 1 {
        let id = w.get_block(x, y, z)
        if id != @world.BLOCK_AIR && !is_tree_or_decor(id) {
          highest = y
          break
        }
      }
      open_sky_y[z * @world.WORLD_W + x] = highest
    }
  }
  let mouth_x : Array[Int] = []
  let mouth_z : Array[Int] = []
  let dirs : Array[(Int, Int)] = [(1, 0), (-1, 0), (0, 1), (0, -1)]
  for x in 2..<(@world.WORLD_W - 2) {
    for z in 2..<(@world.WORLD_D - 2) {
      let top_y = open_sky_y[z * @world.WORLD_W + x]
      let mut is_mouth = false
      // Look for roofed cave air underneath terrain that opens horizontally to open sky
      for y in 4..<(top_y - 1) {
        if w.get_block(x, y, z) == @world.BLOCK_AIR {
          // Verify solid rock roof somewhere above
          let mut has_roof = false
          for ry in (y + 1)..<=top_y {
            let rid = w.get_block(x, ry, z)
            if rid != @world.BLOCK_AIR && !is_tree_or_decor(rid) {
              has_roof = true
              break
            }
          }
          if has_roof {
            for d in dirs {
              let nx = x + d.0
              let nz = z + d.1
              if w.get_block(nx, y, nz) == @world.BLOCK_AIR &&
                y > open_sky_y[nz * @world.WORLD_W + nx] {
                is_mouth = true
                break
              }
            }
          }
        }
        if is_mouth {
          break
        }
      }
      if is_mouth {
        // Cluster points within distance 6 into one distinct cave mouth
        let mut merged = false
        for i in 0..<mouth_x.length() {
          let dx = mouth_x[i] - x
          let dz = mouth_z[i] - z
          if dx * dx + dz * dz <= 36 {
            merged = true
            break
          }
        }
        if !merged {
          mouth_x.push(x)
          mouth_z.push(z)
        }
      }
    }
  }
  mouth_x.length()
}

///|
test "sc2_010_deterministic_world_hash_dimensions_and_meta_hashing" {
  let w1 = @world.World::generate(20261128UL)
  let w2 = @world.World::generate(20261128UL)
  let w3 = @world.World::generate(1337UL)
  assert_eq(@world.WORLD_W, 112)
  assert_eq(@world.WORLD_H, 48)
  assert_eq(@world.WORLD_D, 112)
  assert_eq(w1.chunks.length(), 49)
  assert_eq(w1.chunks[0].blocks.length(), 12288)
  assert_eq(w1.world_hash(), w2.world_hash())
  assert_true(w1.world_hash() != w3.world_hash())
  // world_hash covers meta byte changes too
  let h_before = w1.world_hash()
  let old_meta = w1.get_meta(56, 10, 56)
  assert_true(w1.set_meta(56, 10, 56, old_meta ^ 0x05))
  assert_true(w1.world_hash() != h_before)
}

///|
test "sc2_010_all_3_biomes_snow_above_y38_and_at_least_2_cave_mouths" {
  let seeds : Array[UInt64] = [42UL, 1337UL, 777UL, 20261128UL]
  let mut saw_high_snow = false
  for seed in seeds {
    let w = @world.World::generate(seed)
    let mut meadow_cols = 0
    let mut silverpine_cols = 0
    let mut canyon_cols = 0
    for x in 0..<@world.WORLD_W {
      for z in 0..<@world.WORLD_D {
        let b = @world.biome_at(seed, x, z)
        match b {
          Moonmeadow => meadow_cols += 1
          SilverpineHighlands => {
            silverpine_cols += 1
            if !is_shrine_plaza(x, z) {
              let (ty, tid) = top_terrain_block(w, x, z)
              if ty > 38 {
                assert_eq(tid, @world.BLOCK_SNOW)
                saw_high_snow = true
              } else if ty <= 38 && ty > @world.WATER_LEVEL {
                assert_true(tid != @world.BLOCK_SNOW)
              }
            }
          }
          StarlightCanyon => canyon_cols += 1
        }
      }
    }
    assert_true(meadow_cols > 0)
    assert_true(silverpine_cols > 0)
    assert_true(canyon_cols > 0)
    // At least 2 surface cave mouths per world
    let mouths = count_surface_cave_mouths(w)
    assert_true(mouths >= 2)
  }
  assert_true(saw_high_snow)
}

///|
test "sc2_010_four_ore_bands_and_tears_crystal_cluster_bounds" {
  let seeds : Array[UInt64] = [42UL, 1337UL, 777UL, 20261128UL]
  for seed in seeds {
    let w = @world.World::generate(seed)
    let mut coal_count = 0
    let mut iron_count = 0
    let mut moonsteel_count = 0
    let mut tears_ore_count = 0
    let tears_visited : Map[Int, Bool] = Map([])
    let mut small_clusters = 0
    let mut big_clusters = 0
    for x in 0..<@world.WORLD_W {
      for z in 0..<@world.WORLD_D {
        for y in 0..<@world.WORLD_H {
          let id = w.get_block(x, y, z)
          if id == @world.BLOCK_COAL_ORE {
            assert_true(y >= 5 && y <= 40)
            coal_count += 1
          } else if id == @world.BLOCK_IRON_ORE {
            assert_true(y >= 4 && y <= 28)
            iron_count += 1
          } else if id == @world.BLOCK_MOONSTEEL_ORE {
            assert_true(y >= 2 && y <= 14)
            moonsteel_count += 1
          } else if id == @world.BLOCK_TEARS_CRYSTAL {
            if !is_shrine_plaza(x, z) || y <= 10 {
              assert_true(y >= 1 && y <= 10)
              tears_ore_count += 1
              let key = @world.world_voxel_index(x, y, z)
              if !tears_visited.contains(key) {
                // BFS 6-neighbor cluster size: individual veins are 1..4 voxels
                // (at most two randomly adjacent 1..4 veins may touch -> <= 8).
                let q : Array[(Int, Int, Int)] = [(x, y, z)]
                tears_visited[key] = true
                let mut head = 0
                let mut cluster = 0
                while head < q.length() {
                  let (cx, cy, cz) = q[head]
                  head += 1
                  cluster += 1
                  let nbs : Array[(Int, Int, Int)] = [
                    (cx + 1, cy, cz),
                    (cx - 1, cy, cz),
                    (cx, cy + 1, cz),
                    (cx, cy - 1, cz),
                    (cx, cy, cz + 1),
                    (cx, cy, cz - 1),
                  ]
                  for nb in nbs {
                    let (nx, ny, nz) = nb
                    if nx >= 0 &&
                      nx < @world.WORLD_W &&
                      ny >= 1 &&
                      ny <= 10 &&
                      nz >= 0 &&
                      nz < @world.WORLD_D {
                      if w.get_block(nx, ny, nz) == @world.BLOCK_TEARS_CRYSTAL {
                        let nk = @world.world_voxel_index(nx, ny, nz)
                        if !tears_visited.contains(nk) {
                          tears_visited[nk] = true
                          q.push((nx, ny, nz))
                        }
                      }
                    }
                  }
                }
                assert_true(cluster >= 1 && cluster <= 8)
                if cluster <= 4 {
                  small_clusters += 1
                } else {
                  big_clusters += 1
                }
              }
            }
          }
        }
      }
    }
    let total_clusters = small_clusters + big_clusters
    assert_true(small_clusters >= 30)
    // At least 95% of 6-connected components are isolated 1..4 voxel veins
    assert_true(small_clusters * 100 >= total_clusters * 95)
    assert_true(coal_count > 0)
    assert_true(iron_count > 0)
    assert_true(moonsteel_count > 0)
    assert_true(tears_ore_count > 0)
  }
}

///|
test "sc2_011_32_block_ids_water_spread_512_budget_sand_and_door" {
  // 32 block IDs with names and functional block definitions
  assert_eq(@world.BLOCK_COUNT, 32)
  assert_eq(@world.MAX_BLOCK_ID, 31)
  for id in 0..<@world.BLOCK_COUNT {
    assert_true(@world.block_name(id).length() > 0)
  }
  assert_eq(@world.block_emission(@world.BLOCK_TORCH), 14)
  assert_true(@world.block_is_interactive(@world.BLOCK_DOOR))
  assert_true(@world.block_is_interactive(@world.BLOCK_CRAFTING_TABLE))
  assert_true(@world.block_is_interactive(@world.BLOCK_FURNACE))
  assert_true(@world.block_is_interactive(@world.BLOCK_CHEST))
  assert_true(@world.block_is_gravity(@world.BLOCK_SAND))
  assert_true(@world.block_is_gravity(@world.BLOCK_STARLIGHT_SAND))
  // Update queue caps at 512 updates per tick (2000 scheduled -> 512 processed, 1488 queued)
  let w = @world.World::generate(42UL)
  // Clear any existing pending updates
  while w.pending_update_count() > 0 {
    let _ = w.step_block_updates()
  }
  let mut scheduled = 0
  for x in 10..<60 {
    for z in 10..<50 {
      if scheduled < 2000 {
        w.schedule_block_update(x, 3, z)
        scheduled += 1
      }
    }
  }
  assert_eq(w.pending_update_count(), 2000)
  let (processed, _) = w.step_block_updates()
  assert_eq(processed, @world.MAX_UPDATES_PER_TICK)
  assert_eq(processed, 512)
  assert_eq(w.pending_update_count(), 1488)
  // Drain remaining
  while w.pending_update_count() > 0 {
    let _ = w.step_block_updates()
  }
  // Flowing water spreads 7 blocks and stops before the 8th
  for x in 18..<=42 {
    for z in 19..<=21 {
      let _ = w.set_block(x, 35, z, @world.BLOCK_STONE)
      for y in 36..<=39 {
        if z == 20 && x >= 20 && x <= 40 {
          let _ = w.set_block(x, y, z, @world.BLOCK_AIR)
        } else {
          let _ = w.set_block(x, y, z, @world.BLOCK_STONE)
        }
      }
    }
  }
  while w.pending_update_count() > 0 {
    let _ = w.step_block_updates()
  }
  assert_true(w.set_block_with_meta(20, 36, 20, @world.BLOCK_WATER, 0))
  w.schedule_block_update(20, 36, 20)
  while w.pending_update_count() > 0 {
    let _ = w.step_block_updates()
  }
  for d in 1..<=7 {
    assert_eq(w.get_block(20 + d, 36, 20), @world.BLOCK_WATER)
    assert_eq(w.get_meta(20 + d, 36, 20) & 0x0F, d)
  }
  assert_eq(w.get_block(28, 36, 20), @world.BLOCK_AIR)
  // Door collision toggles open/closed
  for y in 36..<=39 {
    let _ = w.set_block(80, y, 80, @world.BLOCK_AIR)
  }
  let _ = w.set_block(80, 35, 80, @world.BLOCK_STONE)
  assert_true(w.place_door(80, 36, 80, 0))
  assert_true(
    @physics.aabb_collides_world(
      w,
      80.5,
      36.0,
      80.5,
      @physics.PLAYER_HALF_W,
      @physics.PLAYER_HEIGHT,
    ),
  )
  assert_true(w.toggle_door(80, 36, 80))
  assert_false(
    @physics.aabb_collides_world(
      w,
      80.5,
      36.0,
      80.5,
      @physics.PLAYER_HALF_W,
      @physics.PLAYER_HEIGHT,
    ),
  )
  assert_true(w.toggle_door(80, 36, 80))
  assert_true(
    @physics.aabb_collides_world(
      w,
      80.5,
      36.0,
      80.5,
      @physics.PLAYER_HALF_W,
      @physics.PLAYER_HEIGHT,
    ),
  )
  w.break_door_pair(80, 36, 80)
  assert_eq(w.get_block(80, 36, 80), @world.BLOCK_AIR)
  assert_eq(w.get_block(80, 37, 80), @world.BLOCK_AIR)
}
