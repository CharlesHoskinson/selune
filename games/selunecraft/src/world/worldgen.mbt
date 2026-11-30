///|
/// Deterministic SelûneCraft v2 world generator (`World::generate`):
/// 3 biomes (Moonmeadow, Silverpine Highlands w/ snow > y=38, Starlight Canyon),
/// 3D caves + 3 surface cave mouths, 4 ore bands, biome vegetation (Moonbirch,
/// tall Silverpine conifers, Glow Cacti, Moonflowers, Starroot), Moonstone Shrine,
/// and dual-channel block + sky light (`SC2-010`, `SC2-013`).

///|
/// Moonbirch tree in Moonmeadow (`BLOCK_WOOD`, `BLOCK_LEAVES`).
fn World::place_moonbirch(
  self : World,
  x : Int,
  ground_y : Int,
  z : Int,
  trunk_h : Int,
) -> Unit {
  if x < 3 || x >= WORLD_W - 3 || z < 3 || z >= WORLD_D - 3 {
    return
  }
  if ground_y + trunk_h + 3 >= WORLD_H {
    return
  }
  for dy in 1..<=trunk_h {
    self.set_raw(x, ground_y + dy, z, BLOCK_WOOD)
  }
  let top = ground_y + trunk_h
  for dy in -1..<=2 {
    let radius = if dy == 2 { 1 } else { 2 }
    for dx in -radius..<=radius {
      for dz in -radius..<=radius {
        if dy == 2 && dx != 0 && dz != 0 {
          continue
        }
        if dy != 2 &&
          (dx == radius || dx == -radius) &&
          (dz == radius || dz == -radius) {
          continue
        }
        let bx = x + dx
        let by = top + dy
        let bz = z + dz
        if self.get_block(bx, by, bz) == BLOCK_AIR {
          self.set_raw(bx, by, bz, BLOCK_LEAVES)
        }
      }
    }
  }
}

///|
/// Tall conical Silverpine conifer in Silverpine Highlands (`BLOCK_SILVERPINE_LOG`, `BLOCK_SILVERPINE_LEAVES`).
fn World::place_silverpine(
  self : World,
  x : Int,
  ground_y : Int,
  z : Int,
  trunk_h : Int,
) -> Unit {
  if x < 3 || x >= WORLD_W - 3 || z < 3 || z >= WORLD_D - 3 {
    return
  }
  if ground_y + trunk_h + 3 >= WORLD_H {
    return
  }
  for dy in 1..<=trunk_h {
    self.set_raw(x, ground_y + dy, z, BLOCK_SILVERPINE_LOG)
  }
  let top = ground_y + trunk_h
  for layer in 0..<5 {
    let by = top - 2 + layer
    if by >= WORLD_H - 1 {
      continue
    }
    let radius = if layer == 0 || layer == 1 {
      2
    } else if layer == 2 || layer == 3 {
      1
    } else {
      0
    }
    for dx in -radius..<=radius {
      for dz in -radius..<=radius {
        if radius == 2 &&
          (dx == 2 || dx == -2) &&
          (dz == 2 || dz == -2) {
          continue
        }
        if radius == 1 && layer == 3 && dx != 0 && dz != 0 {
          continue
        }
        let bx = x + dx
        let bz = z + dz
        if self.get_block(bx, by, bz) == BLOCK_AIR {
          self.set_raw(bx, by, bz, BLOCK_SILVERPINE_LEAVES)
        }
      }
    }
  }
}

///|
/// Build the iconic white-marble Selûne Moonstone Shrine near spawn `(56, *, 67)`
/// with glowing `BLOCK_TEARS_CRYSTAL` altar, reflective moon-pool, glass skylight,
/// and `BLOCK_LANTERN` pillars so the player spawns facing a memorable landmark.
fn World::build_moonstone_shrine(self : World, heights : FixedArray[Int]) -> Unit {
  let cx = 56
  let cz = 67
  let base_y = heights[cz * WORLD_W + cx] + 1
  if base_y + 11 >= WORLD_H {
    return
  }

  for dx in -4..<=4 {
    for dz in -4..<=4 {
      let wx = cx + dx
      let wz = cz + dz
      let is_corner = (dx == -4 || dx == 4) && (dz == -4 || dz == 4)
      if is_corner {
        continue
      }
      let th = heights[wz * WORLD_W + wx]
      let start_y = if th < base_y - 4 { th } else { base_y - 4 }
      for y in start_y..<=base_y {
        if y > 0 {
          self.set_raw(wx, y, wz, BLOCK_MARBLE)
        }
      }
      for y in (base_y + 1)..<=(base_y + 10) {
        self.set_raw(wx, y, wz, BLOCK_AIR)
      }
    }
  }

  for dx in -2..<=2 {
    for dz in -2..<=2 {
      let abs_dx = if dx < 0 { -dx } else { dx }
      let abs_dz = if dz < 0 { -dz } else { dz }
      if (abs_dx == 2 || abs_dz == 2) && !(abs_dx == 2 && abs_dz == 2) {
        self.set_raw(cx + dx, base_y, cz + dz, BLOCK_WATER)
      }
    }
  }

  let pillar_offsets : Array[(Int, Int)] = [(-3, -3), (3, -3), (-3, 3), (3, 3)]
  for pos in pillar_offsets {
    let (px, pz) = pos
    for dy in 1..<=5 {
      self.set_raw(cx + px, base_y + dy, cz + pz, BLOCK_MARBLE)
    }
    self.set_raw(cx + px, base_y + 6, cz + pz, BLOCK_LANTERN)
    self.set_raw(cx + px, base_y + 7, cz + pz, BLOCK_MARBLE)
  }

  for dx in -3..<=3 {
    self.set_raw(cx + dx, base_y + 6, cz - 3, BLOCK_MARBLE)
    self.set_raw(cx + dx, base_y + 6, cz + 3, BLOCK_MARBLE)
  }
  for dz in -3..<=3 {
    self.set_raw(cx - 3, base_y + 6, cz + dz, BLOCK_MARBLE)
    self.set_raw(cx + 3, base_y + 6, cz + dz, BLOCK_MARBLE)
  }
  for dx in -2..<=2 {
    for dz in -2..<=2 {
      let abs_dx = if dx < 0 { -dx } else { dx }
      let abs_dz = if dz < 0 { -dz } else { dz }
      if abs_dx == 2 || abs_dz == 2 {
        self.set_raw(cx + dx, base_y + 7, cz + dz, BLOCK_GLASS)
      }
    }
  }
  for pos in pillar_offsets {
    let (px, pz) = pos
    self.set_raw(cx + px, base_y + 6, cz + pz, BLOCK_LANTERN)
  }

  self.set_raw(cx, base_y + 1, cz, BLOCK_MARBLE)
  self.set_raw(cx - 1, base_y + 1, cz, BLOCK_MARBLE)
  self.set_raw(cx + 1, base_y + 1, cz, BLOCK_MARBLE)
  self.set_raw(cx, base_y + 1, cz - 1, BLOCK_MARBLE)
  self.set_raw(cx, base_y + 1, cz + 1, BLOCK_MARBLE)
  self.set_raw(cx, base_y + 2, cz, BLOCK_TEARS_CRYSTAL)
  self.set_raw(cx, base_y + 3, cz, BLOCK_TEARS_CRYSTAL)
  self.set_raw(cx, base_y + 4, cz, BLOCK_LANTERN)

  self.set_raw(cx - 2, base_y + 1, cz - 4, BLOCK_TEARS_CRYSTAL)
  self.set_raw(cx + 2, base_y + 1, cz - 4, BLOCK_TEARS_CRYSTAL)

  for wz in 58..<=62 {
    let ty = heights[wz * WORLD_W + cx]
    self.set_raw(cx, ty, wz, BLOCK_MARBLE)
    self.set_raw(cx - 1, ty, wz, BLOCK_MARBLE)
    self.set_raw(cx + 1, ty, wz, BLOCK_MARBLE)
    for dy in 1..<=4 {
      self.set_raw(cx, ty + dy, wz, BLOCK_AIR)
      self.set_raw(cx - 1, ty + dy, wz, BLOCK_AIR)
      self.set_raw(cx + 1, ty + dy, wz, BLOCK_AIR)
    }
  }

  let bx = 56
  let bz = 48
  let by = heights[bz * WORLD_W + bx]
  if by + 6 < WORLD_H && by >= WATER_LEVEL {
    self.set_raw(bx, by + 1, bz, BLOCK_MARBLE)
    self.set_raw(bx, by + 2, bz, BLOCK_MARBLE)
    self.set_raw(bx, by + 3, bz, BLOCK_TEARS_CRYSTAL)
    self.set_raw(bx, by + 4, bz, BLOCK_LANTERN)
  }
}

///|
/// Resumable, bounded-work world generator (`SOL-R1-04`, `SC2-NAV-013`).
/// Executes the exact deterministic `World::generate(seed)` pipeline in small
/// bounded units (~0.5–1.5 ms each) so foreground cold-cache baseline preparation
/// can yield between animation frames under `@formal_kernels.budgeted_slice_admit`
/// without ever freezing a 60 Hz frame.
pub struct WorldGenStepper {
  seed : UInt64
  compute_light : Bool
  world : World
  lake_cx : Double
  lake_cz : Double
  heights : FixedArray[Int]
  biomes : FixedArray[Biome]
  cave_seed : UInt64
  ore_rng : Xorshift64
  flora_rng : Xorshift64
  forest_seed : UInt64
  grid_w : Int
  grid_d : Int
  occ : FixedArray[Int]
  tree_xs : Array[Int]
  tree_zs : Array[Int]
  mut stage : Int
  mut cursor_z : Int
  mut cursor_x : Int
  mut cursor_sub : Int
}

///|
/// Construct a resumable generator for `seed`. Pass `compute_light=false` when
/// only voxel `blocks` and `meta` are needed (e.g. cold baseline diffing).
pub fn WorldGenStepper::new(
  seed : UInt64,
  compute_light? : Bool = true,
) -> WorldGenStepper {
  let chunks : Array[Chunk] = []
  for cz in 0..<WORLD_CHUNKS_Z {
    for cx in 0..<WORLD_CHUNKS_X {
      chunks.push({
        cx,
        cz,
        blocks: FixedArray::make(CHUNK_VOXEL_COUNT, b'\x00'),
        meta: FixedArray::make(CHUNK_VOXEL_COUNT, b'\x00'),
        light: FixedArray::make(CHUNK_VOXEL_COUNT, b'\x00'),
        dirty: true,
      })
    }
  }
  let world : World = {
    seed,
    chunks,
    dirty_list: [],
    update_queue: [],
    update_head: 0,
    update_queued: Map([]),
    chunk_edit_gen: FixedArray::make(WORLD_CHUNKS_X * WORLD_CHUNKS_Z, 0),
    voxel_edit_epoch: 0,
  }
  let (lake_cx, lake_cz) = lake_center(seed)
  let grid_w = WORLD_W / 4 + 1
  let grid_d = WORLD_D / 4 + 1
  {
    seed,
    compute_light,
    world,
    lake_cx,
    lake_cz,
    heights: FixedArray::make(WORLD_W * WORLD_D, 16),
    biomes: FixedArray::make(WORLD_W * WORLD_D, Moonmeadow),
    cave_seed: seed ^ 0xCAFEBABE12345678UL,
    ore_rng: Xorshift64::new(seed ^ 0x0AE500010AE50002UL),
    flora_rng: Xorshift64::new(seed ^ 0x13579BDF2468ACE0UL),
    forest_seed: seed ^ 0xF0FE57B10AE00001UL,
    grid_w,
    grid_d,
    occ: FixedArray::make(grid_w * grid_d, -1),
    tree_xs: [],
    tree_zs: [],
    stage: 0,
    cursor_z: 0,
    cursor_x: 0,
    cursor_sub: 0,
  }
}

///|
pub fn WorldGenStepper::is_done(self : WorldGenStepper) -> Bool {
  self.stage >= 9
}

///|
/// Execute one small bounded unit of deterministic world generation.
/// Returns `true` if more units remain, or `false` once finished.
pub fn WorldGenStepper::step_unit(self : WorldGenStepper) -> Bool {
  if self.stage >= 9 {
    return false
  }
  match self.stage {
    0 => {
      // Stage 0: Precompute biomes and blended surface heights (8 columns of 1 z row per unit, ~0.07 ms)
      let z = self.cursor_z
      let x_end = if self.cursor_x + 8 < WORLD_W {
        self.cursor_x + 8
      } else {
        WORLD_W
      }
      for x in self.cursor_x..<x_end {
        let col = z * WORLD_W + x
        self.biomes[col] = biome_at(self.seed, x, z)
        self.heights[col] = terrain_height(
          self.seed,
          x,
          z,
          self.lake_cx,
          self.lake_cz,
        )
      }
      self.cursor_x = x_end
      if self.cursor_x >= WORLD_W {
        self.cursor_x = 0
        self.cursor_z = self.cursor_z + 1
        if self.cursor_z >= WORLD_D {
          self.cursor_z = 0
          self.cursor_x = 0
          self.stage = 1
        }
      }
    }
    1 => {
      // Stage 1: Fill biome-specific strata + bedrock + 3D noise worm caves + water
      // Bounded to 4 columns of one z row per unit (~0.13 ms warm).
      let z = self.cursor_z
      let x_end = if self.cursor_x + 4 < WORLD_W {
        self.cursor_x + 4
      } else {
        WORLD_W
      }
      for x in self.cursor_x..<x_end {
        let col = z * WORLD_W + x
        let h = self.heights[col]
        let biome = self.biomes[col]
        let dx_sp = x - 56
        let dz_sp = z - 59
        let near_landmark = dx_sp * dx_sp + dz_sp * dz_sp < 169

        self.world.set_raw(x, 0, z, BLOCK_BEDROCK)
        for y in 1..<=h {
          let mut block = match biome {
            Moonmeadow =>
              if y == h {
                if h <= WATER_LEVEL + 1 { BLOCK_SAND } else { BLOCK_GRASS }
              } else if y >= h - 3 {
                if h <= WATER_LEVEL + 1 { BLOCK_SAND } else { BLOCK_DIRT }
              } else {
                BLOCK_STONE
              }
            SilverpineHighlands =>
              if y == h {
                if h > 38 {
                  BLOCK_SNOW
                } else if h >= 32 && (hash2d_u64(self.seed, x, z) & 3UL) == 0UL {
                  BLOCK_STONE
                } else if h <= WATER_LEVEL + 1 {
                  BLOCK_SAND
                } else {
                  BLOCK_GRASS
                }
              } else if y >= h - 2 && h <= 36 {
                BLOCK_DIRT
              } else {
                BLOCK_STONE
              }
            StarlightCanyon =>
              if y == h {
                if h <= WATER_LEVEL + 2 {
                  BLOCK_STARLIGHT_SAND
                } else {
                  BLOCK_CANYON_SANDSTONE
                }
              } else if y >= h - 4 {
                BLOCK_CANYON_SANDSTONE
              } else {
                BLOCK_STONE
              }
          }
          // Carve smooth subterranean 3D noise worm caves away from spawn shrine foundation
          if !near_landmark && y >= 2 && y <= h - 4 && y <= 20 {
            let cn = fbm_3d(
              self.cave_seed,
              x.to_double() * 0.085,
              y.to_double() * 0.11,
              z.to_double() * 0.085,
              2,
            )
            if cn > 0.67 {
              block = BLOCK_AIR
            }
          }
          self.world.set_raw(x, y, z, block)
        }
        if h < WATER_LEVEL {
          for y in (h + 1)..<=WATER_LEVEL {
            self.world.set_raw(x, y, z, BLOCK_WATER)
          }
        }
      }
      self.cursor_x = x_end
      if self.cursor_x >= WORLD_W {
        self.cursor_x = 0
        self.cursor_z = self.cursor_z + 1
        if self.cursor_z >= WORLD_D {
          self.cursor_z = 0
          self.stage = 2
        }
      }
    }
    2 => {
      // Stage 2: Carve 3 deterministic hillside cave mouths (1 sector per micro-unit, ~0.2 ms)
      self.world.carve_surface_cave_sector(
        self.heights,
        self.lake_cx,
        self.lake_cz,
        self.cursor_sub,
      )
      self.cursor_sub = self.cursor_sub + 1
      if self.cursor_sub >= 4 {
        self.cursor_sub = 0
        self.stage = 3
      }
    }
    3 => {
      // Stage 3: Populate 4 deterministic ore bands in 17 micro-slices (<= 32 veins/unit, ~0.12 ms)
      let more_ores = self.world.generate_ores_slice(
        self.ore_rng,
        self.cursor_sub,
      )
      if !more_ores {
        self.cursor_sub = 0
        self.stage = 4
      } else {
        self.cursor_sub = self.cursor_sub + 1
      }
    }
    4 => {
      // Stage 4: Build scenic Selûne Moonstone Shrine & walkways near spawn
      self.world.build_moonstone_shrine(self.heights)
      self.cursor_sub = 0
      self.stage = 5
    }
    5 => {
      // Stage 5: Biome-aware flora trees & cacti (48 Poisson-disc attempts per unit, ~0.1 ms)
      let min_dist_sq = 36
      let end_att = if self.cursor_sub + 48 < 860 {
        self.cursor_sub + 48
      } else {
        860
      }
      for _attempt in self.cursor_sub..<end_att {
        let tx = 4 + self.flora_rng.next_int(WORLD_W - 8)
        let tz = 4 + self.flora_rng.next_int(WORLD_D - 8)
        let dx_s = tx - 56
        let dz_s = tz - 59
        if dx_s * dx_s + dz_s * dz_s <= 225 {
          continue
        }
        let col = tz * WORLD_W + tx
        let h = self.heights[col]
        let biome = self.biomes[col]
        if h < WATER_LEVEL + 2 || h > WORLD_H - 9 {
          continue
        }
        let surf = self.world.get_block(tx, h, tz)
        if biome == StarlightCanyon {
          if (surf == BLOCK_CANYON_SANDSTONE || surf == BLOCK_STARLIGHT_SAND) &&
            self.world.get_block(tx, h + 1, tz) == BLOCK_AIR &&
            self.flora_rng.next_int(6) == 0 {
            let ch = 2 + self.flora_rng.next_int(2)
            for dy in 1..<=ch {
              if h + dy < WORLD_H - 1 {
                self.world.set_raw(tx, h + dy, tz, BLOCK_GLOW_CACTUS)
              }
            }
          }
          continue
        }
        if surf != BLOCK_GRASS {
          continue
        }
        let grove = fbm_2d(
          self.forest_seed,
          tx.to_double() * 0.045,
          tz.to_double() * 0.045,
          2,
        )
        if grove < 0.24 {
          continue
        }
        let gx = tx / 4
        let gz = tz / 4
        let mut too_close = false
        for dgz in -2..<=2 {
          let ngz = gz + dgz
          if ngz < 0 || ngz >= self.grid_d {
            continue
          }
          for dgx in -2..<=2 {
            let ngx = gx + dgx
            if ngx < 0 || ngx >= self.grid_w {
              continue
            }
            let ti = self.occ[ngz * self.grid_w + ngx]
            if ti >= 0 {
              let ox = self.tree_xs[ti] - tx
              let oz = self.tree_zs[ti] - tz
              if ox * ox + oz * oz < min_dist_sq {
                too_close = true
                break
              }
            }
          }
          if too_close {
            break
          }
        }
        if too_close {
          continue
        }
        let idx = self.tree_xs.length()
        self.tree_xs.push(tx)
        self.tree_zs.push(tz)
        self.occ[gz * self.grid_w + gx] = idx
        if biome == SilverpineHighlands {
          let trunk_h = 6 + self.flora_rng.next_int(3)
          self.world.place_silverpine(tx, h, tz, trunk_h)
        } else {
          let trunk_h = 4 + self.flora_rng.next_int(3)
          self.world.place_moonbirch(tx, h, tz, trunk_h)
        }
      }
      self.cursor_sub = end_att
      if self.cursor_sub >= 860 {
        self.stage = 6
      }
    }
    6 => {
      // Stage 6: Scatter Moonflowers & edible Starroot crops in Moonmeadow clearings
      for _f in 0..<180 {
        let fx = 4 + self.flora_rng.next_int(WORLD_W - 8)
        let fz = 4 + self.flora_rng.next_int(WORLD_D - 8)
        let dx_s = fx - 56
        let dz_s = fz - 59
        if dx_s * dx_s + dz_s * dz_s <= 144 {
          continue
        }
        let col = fz * WORLD_W + fx
        if self.biomes[col] != Moonmeadow {
          continue
        }
        let h = self.heights[col]
        if h >= WATER_LEVEL + 2 &&
          h + 1 < WORLD_H &&
          self.world.get_block(fx, h, fz) == BLOCK_GRASS &&
          self.world.get_block(fx, h + 1, fz) == BLOCK_AIR {
          let plant = if self.flora_rng.next_int(4) == 0 {
            BLOCK_STARROOT
          } else {
            BLOCK_MOONFLOWER
          }
          self.world.set_raw(fx, h + 1, fz, plant)
        }
      }
      self.stage = 7
    }
    7 => {
      // Stage 7: Optional initial block light + sky light (`0..15`)
      if self.compute_light {
        self.world.recompute_all_light()
      }
      self.stage = 8
    }
    _ => {
      // Stage 8: Populate dirty_list ordered farthest-to-nearest from spawn chunk (3, 3)
      let chunk_order : Array[(Int, Int)] = []
      for cz in 0..<WORLD_CHUNKS_Z {
        for cx in 0..<WORLD_CHUNKS_X {
          let dx = cx - 3
          let dz = cz - 3
          let dist_sq = dx * dx + dz * dz
          chunk_order.push((dist_sq, World::chunk_index(cx, cz)))
        }
      }
      for i in 1..<chunk_order.length() {
        let key = chunk_order[i]
        let mut j = i
        for ;; {
          if j <= 0 {
            break
          }
          let prev = chunk_order[j - 1]
          if prev.0 < key.0 || (prev.0 == key.0 && prev.1 < key.1) {
            chunk_order[j] = prev
            j = j - 1
          } else {
            break
          }
        }
        chunk_order[j] = key
      }
      for item in chunk_order {
        self.world.dirty_list.push(item.1)
      }
      self.stage = 9
    }
  }
  self.stage < 9
}

///|
/// Return the generated `World` once `is_done()` is true (completes any remaining
/// units first if called early).
pub fn WorldGenStepper::into_world(self : WorldGenStepper) -> World {
  while self.step_unit() {
    ()
  }
  self.world
}

///|
/// Generate a complete deterministic 7x7 chunk world (`112 x 48 x 112`) from `seed`.
pub fn World::generate(seed : UInt64) -> World {
  let stepper = WorldGenStepper::new(seed, compute_light=true)
  while stepper.step_unit() {
    ()
  }
  stepper.into_world()
}
