///|
test "world generation is deterministic for same seed and differs across seeds" {
  let w1 = World::generate(42UL)
  let w2 = World::generate(42UL)
  let w3 = World::generate(1337UL)
  assert_eq(w1.world_hash(), w2.world_hash())
  assert_true(w1.world_hash() != w3.world_hash())
  assert_eq(w1.chunks.length(), WORLD_CHUNKS_X * WORLD_CHUNKS_Z)
  assert_eq(w1.dirty_count(), 49)
  // Spawn chunk (3, 3) = idx 24 streams FIRST!
  assert_eq(w1.pop_dirty_chunk(), 24)
  assert_eq(w1.dirty_count(), 48)
}

///|
test "block table has 32 IDs with v2 torch, door, crafting table, furnace, chest and ores" {
  assert_eq(BLOCK_COUNT, 32)
  assert_eq(MAX_BLOCK_ID, 31)
  for id in 0..<BLOCK_COUNT {
    assert_true(block_name(id) != "Unknown")
  }
  assert_eq(block_emission(BLOCK_LANTERN), 15)
  assert_eq(block_emission(BLOCK_TORCH), 14)
  assert_eq(block_emission(BLOCK_TEARS_CRYSTAL), 13)
  assert_eq(block_emission_with_meta(BLOCK_FURNACE, 0), 0)
  assert_eq(block_emission_with_meta(BLOCK_FURNACE, 1), 13)
  assert_true(block_is_solid_with_meta(BLOCK_DOOR, 0))
  assert_false(block_is_solid_with_meta(BLOCK_DOOR, 1))
  assert_true(block_is_gravity(BLOCK_SAND))
  assert_true(block_is_gravity(BLOCK_STARLIGHT_SAND))
  assert_true(block_is_cutout(BLOCK_TORCH))
  assert_true(block_is_cutout(BLOCK_DOOR))
  assert_true(block_is_cross_quad(BLOCK_TORCH))
  assert_false(block_is_breakable(BLOCK_BEDROCK))
  assert_false(block_is_breakable(BLOCK_WATER))
  assert_false(block_is_breakable(BLOCK_AIR))
  assert_true(block_is_breakable(BLOCK_MARBLE))
  assert_eq(block_name(BLOCK_TEARS_CRYSTAL), "Tears Crystal")
}

///|
test "bedrock covers y==0, spawn_height is safe dry ground, all 3 biomes & 4 ore bands valid" {
  let w = World::generate(20261128UL)
  for z in 0..<WORLD_D {
    for x in 0..<WORLD_W {
      assert_eq(w.get_block(x, 0, z), BLOCK_BEDROCK)
    }
  }
  let sy = w.spawn_height(56, 56)
  assert_true(sy > WATER_LEVEL)
  assert_true(sy < WORLD_H - 2)
  assert_true(block_is_solid(w.get_block(56, sy - 1, 56)))
  assert_eq(w.get_block(56, sy, 56), BLOCK_AIR)
  assert_eq(w.get_block(56, sy + 1, 56), BLOCK_AIR)

  // Verify all 3 biomes appear and Silverpine snow caps strictly obey y > 38.
  let mut meadow_cols = 0
  let mut highland_cols = 0
  let mut canyon_cols = 0
  let mut snow_above_38 = 0
  for z in 0..<WORLD_D {
    for x in 0..<WORLD_W {
      let b = biome_at(20261128UL, x, z)
      match b {
        Moonmeadow => meadow_cols = meadow_cols + 1
        SilverpineHighlands => highland_cols = highland_cols + 1
        StarlightCanyon => canyon_cols = canyon_cols + 1
      }
      for y in 1..<WORLD_H {
        if w.get_block(x, y, z) == BLOCK_SNOW {
          assert_true(y > 38)
          snow_above_38 = snow_above_38 + 1
        }
      }
    }
  }
  assert_true(meadow_cols > 500)
  assert_true(highland_cols > 200)
  assert_true(canyon_cols > 200)
  assert_true(snow_above_38 > 0)

  // Verify all 4 ore bands strictly stay within SC2-010 depth bands.
  let mut coal = 0
  let mut iron = 0
  let mut moonsteel = 0
  let mut deep_crystals = 0
  for y in 0..<WORLD_H {
    for z in 0..<WORLD_D {
      for x in 0..<WORLD_W {
        match w.get_block(x, y, z) {
          15 => {
            assert_true(y >= 5 && y <= 40)
            coal = coal + 1
          }
          16 => {
            assert_true(y >= 4 && y <= 28)
            iron = iron + 1
          }
          17 => {
            assert_true(y >= 2 && y <= 14)
            moonsteel = moonsteel + 1
          }
          11 => if y <= 10 { deep_crystals = deep_crystals + 1 }
          _ => ()
        }
      }
    }
  }
  assert_true(coal >= 50)
  assert_true(iron >= 30)
  assert_true(moonsteel >= 15)
  assert_true(deep_crystals >= 5)
}

///|
test "set_block get_block roundtrip, meta-sensitive world_hash, and local neighbor dirty flagging" {
  let w = World::generate(7UL)
  for ;; {
    if w.pop_dirty_chunk() == -1 {
      break
    }
  }
  assert_eq(w.dirty_count(), 0)

  assert_eq(w.get_block(-1, 10, 10), BLOCK_AIR)
  assert_eq(w.get_block(WORLD_W, 10, 10), BLOCK_AIR)
  assert_eq(w.get_block(10, WORLD_H, 10), BLOCK_AIR)
  assert_false(w.set_block(-1, 10, 10, BLOCK_STONE))
  assert_false(w.set_block(10, 10, 10, 99))

  // Interior edit marks only touched chunk (2,2) (and any neighbor whose light changed, strictly within neighbors).
  assert_true(w.set_block(37, 25, 37, BLOCK_MARBLE))
  assert_eq(w.get_block(37, 25, 37), BLOCK_MARBLE)
  let dirty_int : Array[Int] = []
  for ;; {
    let idx = w.pop_dirty_chunk()
    if idx == -1 {
      break
    }
    dirty_int.push(idx)
  }
  assert_true(dirty_int.contains(World::chunk_index(2, 2)))
  // Every dirty chunk must be within 1 chunk of (2, 2)
  for idx in dirty_int {
    let cx = idx % WORLD_CHUNKS_X
    let cz = idx / WORLD_CHUNKS_X
    assert_true((cx - 2).abs() <= 1 && (cz - 2).abs() <= 1)
  }

  // world_hash covers meta byte as well as block ID
  let h1 = w.world_hash()
  assert_true(w.set_meta(37, 25, 37, 3))
  let h2 = w.world_hash()
  assert_true(h1 != h2)
}

///|
test "BFS block light (lantern 15, torch 14, crystal 13) and sky light (open 15, sealed cave 0)" {
  let w = World::generate(42UL)
  for y in 34..<=40 {
    for z in 24..<=40 {
      for x in 20..<=44 {
        let _ = w.set_block(x, y, z, BLOCK_AIR)
      }
    }
  }
  for ;; {
    if w.pop_dirty_chunk() == -1 {
      break
    }
  }
  assert_eq(w.get_block_light(32, 36, 32), 0)
  assert_eq(w.get_sky_light(32, 36, 32), 15)

  // Lantern emits 15 and attenuates -1 per voxel across chunk boundary
  assert_true(w.set_block(34, 36, 32, BLOCK_LANTERN))
  assert_eq(w.get_block_light(34, 36, 32), 15)
  assert_eq(w.get_block_light(33, 36, 32), 14)
  assert_eq(w.get_block_light(31, 36, 32), 12)
  assert_eq(w.get_block_light(20, 36, 32), 1)
  assert_eq(w.get_block_light(19, 36, 32), 0)

  // Torch emits 14 -> 5 steps away has light 9 (SC2-013)
  assert_true(w.set_block(34, 36, 32, BLOCK_TORCH))
  assert_eq(w.get_block_light(34, 36, 32), 14)
  assert_eq(w.get_block_light(29, 36, 32), 9)

  // Tears Crystal emits 13
  assert_true(w.set_block(34, 36, 32, BLOCK_TEARS_CRYSTAL))
  assert_eq(w.get_block_light(34, 36, 32), 13)
  assert_eq(w.get_block_light(35, 36, 32), 12)
  assert_true(w.set_block(34, 36, 32, BLOCK_AIR))

  // Build sealed 5x5x5 stone box at (30..34, 34..38, 30..34) -> interior has sky light 0!
  for y in 34..<=38 {
    for z in 30..<=34 {
      for x in 30..<=34 {
        let on_shell = x == 30 || x == 34 || y == 34 || y == 38 || z == 30 || z == 34
        let _ = w.set_block(x, y, z, if on_shell { BLOCK_STONE } else { BLOCK_AIR })
      }
    }
  }
  assert_eq(w.get_sky_light(32, 36, 32), 0)
  assert_eq(w.get_sky_light(32, 39, 32), 15)
}

///|
test "flowing water spreads 7 blocks and stops, update queue caps at 512/tick, sand emits fall events, doors toggle" {
  let w = World::generate(42UL)
  // Flat stone floor at y = 35 across x = 20..42, z = 20..42, air above
  for z in 20..<=42 {
    for x in 20..<=42 {
      let _ = w.set_block(x, 35, z, BLOCK_STONE)
      for y in 36..<=40 {
        let _ = w.set_block(x, y, z, BLOCK_AIR)
      }
    }
  }
  // Drain any unrelated updates
  for _t in 0..<20 {
    let (p, _) = w.step_block_updates()
    if p == 0 {
      break
    }
  }

  // Place 1 water source at (31, 36, 31) and step until queue empties
  assert_true(w.set_block_with_meta(31, 36, 31, BLOCK_WATER, 0))
  for _t in 0..<40 {
    let (p, _) = w.step_block_updates()
    if p == 0 {
      break
    }
  }
  assert_eq(w.get_block(31, 36, 31), BLOCK_WATER)
  assert_eq(w.get_meta(31, 36, 31), 0)
  for d in 1..<=7 {
    assert_eq(w.get_block(31 + d, 36, 31), BLOCK_WATER)
    assert_eq(w.get_meta(31 + d, 36, 31) & 7, d)
  }
  // 8th voxel stays AIR!
  assert_eq(w.get_block(39, 36, 31), BLOCK_AIR)

  // Queue cap check: schedule 2000 updates -> 1 tick processes 512, leaves 1488
  let mut scheduled = 0
  for z in 10..<60 {
    for x in 10..<50 {
      if scheduled < 2000 {
        w.schedule_block_update(x, 42, z)
        scheduled = scheduled + 1
      }
    }
  }
  assert_eq(w.pending_update_count(), 2000)
  let (proc1, _) = w.step_block_updates()
  assert_eq(proc1, 512)
  assert_eq(w.pending_update_count(), 1488)
  for _t in 0..<5 {
    let _ = w.step_block_updates()
  }

  // Gravity sand unsupported at y=39 above air -> emits FallingBlockSpawn
  assert_true(w.set_block(25, 39, 25, BLOCK_SAND))
  let (_, falls) = w.step_block_updates()
  assert_eq(falls.length(), 1)
  assert_eq(falls[0].block_id, BLOCK_SAND)
  assert_eq(falls[0].y, 39)
  assert_eq(w.get_block(25, 39, 25), BLOCK_AIR)

  // 2-tall door placement & toggle changes collision
  assert_true(w.place_door(22, 36, 22, 0))
  assert_eq(w.get_block(22, 36, 22), BLOCK_DOOR)
  assert_eq(w.get_block(22, 37, 22), BLOCK_DOOR)
  assert_true(w.is_solid_at(22, 36, 22))
  assert_true(w.is_solid_at(22, 37, 22))
  assert_true(w.toggle_door(22, 36, 22))
  assert_false(w.is_solid_at(22, 36, 22))
  assert_false(w.is_solid_at(22, 37, 22))
  assert_true(w.toggle_door(22, 37, 22))
  assert_true(w.is_solid_at(22, 36, 22))
  assert_true(w.is_solid_at(22, 37, 22))
}

///|
test "P2-4: corner voxel edit dirties diagonal chunk neighbor for ambient occlusion" {
  let w = World::generate(42UL)
  // Drain all initial dirty chunks
  while w.pop_dirty_chunk() >= 0 {
    ()
  }
  assert_eq(w.dirty_count(), 0)
  // Edit voxel (16, 2, 16): lx=0, lz=0 in chunk (1,1) -> must dirty (1,1), (0,1), (1,0), AND diagonal (0,0)!
  let cur = w.get_block(16, 2, 16)
  let next_blk = if cur == BLOCK_STONE { BLOCK_MARBLE } else { BLOCK_STONE }
  assert_true(w.set_block(16, 2, 16, next_blk))
  let mut saw_diag = false
  let diag_idx = World::chunk_index(0, 0)
  while true {
    let idx = w.pop_dirty_chunk()
    if idx < 0 {
      break
    }
    if idx == diag_idx {
      saw_diag = true
    }
  }
  assert_true(saw_diag)

  // Also verify upper-right corner (15, 2, 15): lx=15, lz=15 in chunk (0,0) -> dirties diagonal (1,1)!
  let cur2 = w.get_block(15, 2, 15)
  let next_blk2 = if cur2 == BLOCK_STONE { BLOCK_MARBLE } else { BLOCK_STONE }
  assert_true(w.set_block(15, 2, 15, next_blk2))
  let mut saw_diag2 = false
  let diag_idx2 = World::chunk_index(1, 1)
  while true {
    let idx = w.pop_dirty_chunk()
    if idx < 0 {
      break
    }
    if idx == diag_idx2 {
      saw_diag2 = true
    }
  }
  assert_true(saw_diag2)
}
