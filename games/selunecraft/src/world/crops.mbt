///|
/// Pure MoonBit Starroot Cultivation & Moonrise Growth (`SCG-011`).
/// Keeps `BLOCK_COUNT == 32` by encoding planted growth state in `BLOCK_STARROOT` metadata:
/// - Wild worldgen Starroot: `meta == 0` -> mature (`stage == 3`).
/// - Planted Starroot bed: `meta = STARROOT_PLANTED_FLAG (16) | (watered << 2) | stage (0..3)`.
/// Growth on moonrise is governed by the formally proved `@formal_kernels.starroot_moonrise_step`.

///|
pub const STARROOT_PLANTED_FLAG : Int = 16

///|
pub fn starroot_is_planted(meta : Int) -> Bool {
  (meta & STARROOT_PLANTED_FLAG) != 0
}

///|
pub fn starroot_stage(meta : Int) -> Int {
  if !starroot_is_planted(meta) {
    3
  } else {
    meta & 3
  }
}

///|
pub fn starroot_is_mature(meta : Int) -> Bool {
  starroot_stage(meta) >= 3
}

///|
pub fn starroot_is_watered_meta(meta : Int) -> Bool {
  !starroot_is_planted(meta) || ((meta >> 2) & 1) != 0
}

///|
pub fn starroot_encode_planted(stage : Int, watered : Bool) -> Int {
  let s = if stage < 0 { 0 } else if stage > 3 { 3 } else { stage }
  STARROOT_PLANTED_FLAG | (if watered { 4 } else { 0 }) | s
}

///|
/// Returns true when `(x, y - 1, z)` is soil (`BLOCK_DIRT` or `BLOCK_GRASS`) and
/// there is `BLOCK_WATER` within 4 blocks horizontally at `y - 1` or `y`.
pub fn World::is_starroot_bed_watered(
  self : World,
  x : Int,
  y : Int,
  z : Int,
) -> Bool {
  if x < 0 || x >= WORLD_W || y < 1 || y >= WORLD_H || z < 0 || z >= WORLD_D {
    return false
  }
  let soil = self.get_block(x, y - 1, z)
  if soil != BLOCK_DIRT && soil != BLOCK_GRASS {
    return false
  }
  for dz in -4..<=4 {
    for dx in -4..<=4 {
      let wx = x + dx
      let wz = z + dz
      if wx >= 0 && wx < WORLD_W && wz >= 0 && wz < WORLD_D {
        if self.get_block(wx, y - 1, wz) == BLOCK_WATER ||
          self.get_block(wx, y, wz) == BLOCK_WATER {
          return true
        }
      }
    }
  }
  false
}

///|
/// Plants a Starroot cutting as a stage-0 seedling at `(x, y, z)` on valid Dirt/Grass soil.
pub fn World::plant_starroot_cutting(
  self : World,
  x : Int,
  y : Int,
  z : Int,
) -> Bool {
  if x < 0 || x >= WORLD_W || y < 1 || y >= WORLD_H || z < 0 || z >= WORLD_D {
    return false
  }
  if self.get_block(x, y, z) != BLOCK_AIR {
    return false
  }
  let soil = self.get_block(x, y - 1, z)
  if soil != BLOCK_DIRT && soil != BLOCK_GRASS {
    return false
  }
  let watered = self.is_starroot_bed_watered(x, y, z)
  let meta = starroot_encode_planted(0, watered)
  self.set_block_with_meta(x, y, z, BLOCK_STARROOT, meta)
}

///|
/// Advances every planted and watered Starroot bed by 1 growth stage on moonrise (`SCG-011`),
/// using the formally proved `@formal_kernels.starroot_moonrise_step` contract.
/// Returns the number of beds that advanced a stage.
pub fn World::advance_starroot_moonrise(self : World) -> Int {
  let mut advanced = 0
  for y in 1..<WORLD_H {
    for z in 0..<WORLD_D {
      for x in 0..<WORLD_W {
        if self.get_block(x, y, z) == BLOCK_STARROOT {
          let meta = self.get_meta(x, y, z)
          if !starroot_is_planted(meta) {
            continue
          }
          let stage = starroot_stage(meta)
          let watered = self.is_starroot_bed_watered(x, y, z)
          let w_flag = if watered { 1 } else { 0 }
          let next_stage = @formal_kernels.starroot_moonrise_step(
            stage, w_flag, 1,
          )
          let next_meta = starroot_encode_planted(next_stage, watered)
          if next_meta != meta {
            let _ = self.set_meta(x, y, z, next_meta)
            if next_stage > stage {
              advanced = advanced + 1
            }
          }
        }
      }
    }
  }
  advanced
}
