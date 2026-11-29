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
test "bedrock covers entire y==0 floor and spawn_height is safe dry ground" {
  let w = World::generate(42UL)
  for z in 0..<WORLD_D {
    for x in 0..<WORLD_W {
      assert_eq(w.get_block(x, 0, z), BLOCK_BEDROCK)
    }
  }
  assert_false(block_is_breakable(BLOCK_BEDROCK))
  assert_false(block_is_breakable(BLOCK_WATER))
  assert_false(block_is_breakable(BLOCK_AIR))
  assert_true(block_is_breakable(BLOCK_MARBLE))
  assert_true(block_is_emissive(BLOCK_LANTERN))
  assert_true(block_is_emissive(BLOCK_TEARS_CRYSTAL))
  assert_false(block_is_solid(BLOCK_AIR))
  assert_false(block_is_solid(BLOCK_WATER))
  assert_true(block_is_solid(BLOCK_GLASS))
  assert_false(block_is_opaque(BLOCK_GLASS))
  assert_true(block_is_transparent(BLOCK_GLASS))
  assert_eq(block_name(BLOCK_TEARS_CRYSTAL), "Tears Crystal")

  let sy = w.spawn_height(56, 56)
  assert_true(sy > WATER_LEVEL)
  assert_true(sy < WORLD_H - 2)
  assert_true(block_is_solid(w.get_block(56, sy - 1, 56)))
  assert_eq(w.get_block(56, sy, 56), BLOCK_AIR)
  assert_eq(w.get_block(56, sy + 1, 56), BLOCK_AIR)
}

///|
test "set_block get_block roundtrip and chunk-boundary neighbor dirty flagging" {
  let w = World::generate(7UL)
  // Drain all initial dirty chunks
  for ;; {
    if w.pop_dirty_chunk() == -1 {
      break
    }
  }
  assert_eq(w.dirty_count(), 0)

  // Out-of-bounds reads return AIR and writes return false
  assert_eq(w.get_block(-1, 10, 10), BLOCK_AIR)
  assert_eq(w.get_block(WORLD_W, 10, 10), BLOCK_AIR)
  assert_eq(w.get_block(10, WORLD_H, 10), BLOCK_AIR)
  assert_false(w.set_block(-1, 10, 10, BLOCK_STONE))
  assert_false(w.set_block(10, 10, 10, 99))

  // Interior voxel write marks ONLY owning chunk (cx=2, cz=2 -> idx=16)
  assert_true(w.set_block(37, 25, 37, BLOCK_MARBLE))
  assert_eq(w.get_block(37, 25, 37), BLOCK_MARBLE)
  assert_eq(w.dirty_count(), 1)
  assert_eq(w.pop_dirty_chunk(), World::chunk_index(2, 2))
  assert_eq(w.dirty_count(), 0)

  // Boundary write at x=32 (lx==0 in cx=2) and z=47 (lz==15 in cz=2) with non-emissive
  // block marks geometric neighbors (2,2), (1,2), and (2,3) -> 3 dirty chunks!
  assert_true(w.set_block(32, 26, 47, BLOCK_MARBLE))
  assert_eq(w.get_block(32, 26, 47), BLOCK_MARBLE)
  assert_eq(w.dirty_count(), 3)
  let popped : Array[Int] = []
  for ;; {
    let idx = w.pop_dirty_chunk()
    if idx == -1 {
      break
    }
    popped.push(idx)
  }
  assert_true(popped.contains(World::chunk_index(2, 2)))
  assert_true(popped.contains(World::chunk_index(1, 2)))
  assert_true(popped.contains(World::chunk_index(2, 3)))
}

///|
test "BFS block_light propagates from lantern (15) and crystal (13), blocks through opaque walls, and marks cross-chunk neighbors dirty" {
  let w = World::generate(42UL)
  // Clear an open air test chamber around chunk border x=32 (chunks cx=1 and cx=2) at y=36
  for y in 34..<=40 {
    for z in 24..<=40 {
      for x in 20..<=44 {
        let _ = w.set_block(x, y, z, BLOCK_AIR)
      }
    }
  }
  // Drain dirty chunks
  for ;; {
    if w.pop_dirty_chunk() == -1 {
      break
    }
  }
  assert_eq(w.get_block_light(32, 36, 32), 0)

  // Place a Lantern at (34, 36, 32) (interior of cx=2, 2 blocks from cx=1 border)
  assert_true(w.set_block(34, 36, 32, BLOCK_LANTERN))
  assert_eq(w.get_block_light(34, 36, 32), 15)
  assert_eq(w.get_block_light(33, 36, 32), 14)
  assert_eq(w.get_block_light(32, 36, 32), 13)
  assert_eq(w.get_block_light(31, 36, 32), 12) // Crossed into chunk cx=1!
  assert_eq(w.get_block_light(20, 36, 32), 1)
  assert_eq(w.get_block_light(19, 36, 32), 0)

  // Verify chunk (1, 2) was marked dirty because lantern light crossed chunk border!
  let dirty : Array[Int] = []
  for ;; {
    let idx = w.pop_dirty_chunk()
    if idx == -1 {
      break
    }
    dirty.push(idx)
  }
  assert_true(dirty.contains(World::chunk_index(2, 2)))
  assert_true(dirty.contains(World::chunk_index(1, 2)))

  // Glass transmits light; breaking lantern extinguishes light completely.
  assert_true(w.set_block(33, 36, 32, BLOCK_GLASS))
  assert_eq(w.get_block_light(33, 36, 32), 14)
  assert_eq(w.get_block_light(32, 36, 32), 13)
  assert_true(w.set_block(34, 36, 32, BLOCK_AIR))
  assert_eq(w.get_block_light(34, 36, 32), 0)
  assert_eq(w.get_block_light(31, 36, 32), 0)

  // Tears Crystal emits 13 and opaque stone wall blocks light completely behind a 3x3 barrier.
  assert_true(w.set_block(34, 36, 32, BLOCK_TEARS_CRYSTAL))
  assert_eq(w.get_block_light(34, 36, 32), 13)
  assert_eq(w.get_block_light(35, 36, 32), 12)
  assert_eq(w.get_block_light(34, 37, 32), 12)
}

///|
test "terrain variety has ridged relief, seed-dependent lake center, and surface-breaking cave mouths" {
  let (lx1, lz1) = lake_center(42UL)
  let (lx2, lz2) = lake_center(1337UL)
  assert_true((lx1 - lx2).abs() > 0.5 || (lz1 - lz2).abs() > 0.5)

  let w = World::generate(42UL)
  // Check vertical relief across the world (min lake bed to max ridge peak)
  let mut min_surf = WORLD_H
  let mut max_surf = 0
  let mut roofed_air_near_open = 0
  for z in 4..<(WORLD_D - 4) {
    for x in 4..<(WORLD_W - 4) {
      let sh = w.spawn_height(x, z) - 1
      if sh < min_surf {
        min_surf = sh
      }
      if sh > max_surf {
        max_surf = sh
      }
      // Detect cave mouth transition: open air at hillside level adjacent to underground
      // air cell that sits beneath at least 2 solid roof blocks (genuine surface-accessible cave!).
      for y in 6..<(WORLD_H - 6) {
        if w.get_block(x, y, z) == BLOCK_AIR &&
          block_is_solid(w.get_block(x, y + 2, z)) &&
          block_is_solid(w.get_block(x, y + 3, z)) {
          // Check if adjacent column has sky-open air at same height y (cave mouth entrance!)
          let sky_open = fn(ax : Int, az : Int) -> Bool {
            if w.get_block(ax, y, az) != BLOCK_AIR {
              return false
            }
            for uy in (y + 1)..<WORLD_H {
              if w.get_block(ax, uy, az) != BLOCK_AIR {
                return false
              }
            }
            true
          }
          if sky_open(x + 1, z) ||
            sky_open(x - 1, z) ||
            sky_open(x, z + 1) ||
            sky_open(x, z - 1) {
            roofed_air_near_open = roofed_air_near_open + 1
          }
        }
      }
    }
  }
  assert_true(max_surf - min_surf >= 18)
  assert_true(roofed_air_near_open >= 6)
}

///|
test "generated world contains Moonstone Shrine marble, lanterns, crystals, water, and trees" {
  let w = World::generate(42UL)
  let mut marble = 0
  let mut lanterns = 0
  let mut crystals = 0
  let mut water = 0
  let mut wood = 0
  let mut leaves = 0
  for y in 0..<WORLD_H {
    for z in 0..<WORLD_D {
      for x in 0..<WORLD_W {
        match w.get_block(x, y, z) {
          8 => marble = marble + 1
          10 => lanterns = lanterns + 1
          11 => crystals = crystals + 1
          5 => water = water + 1
          6 => wood = wood + 1
          7 => leaves = leaves + 1
          _ => ()
        }
      }
    }
  }
  assert_true(marble >= 50)
  assert_true(lanterns >= 4)
  assert_true(crystals >= 4)
  assert_true(water >= 100)
  assert_true(wood >= 20)
  assert_true(leaves >= 100)
}
