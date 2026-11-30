///|
/// Deterministic ore vein placement in fixed depth bands (`SC2-010`):
/// - Coal Ore (`BLOCK_COAL_ORE`): `y` in `5..=40`
/// - Iron Ore (`BLOCK_IRON_ORE`): `y` in `4..=28`
/// - Moonsteel Ore (`BLOCK_MOONSTEEL_ORE`): `y` in `2..=14`
/// - Tears Crystal (`BLOCK_TEARS_CRYSTAL`): `y` in `1..=10`, clusters of `1..=4`

///|
fn World::place_ore_vein(
  self : World,
  rng : Xorshift64,
  block_id : Int,
  min_y : Int,
  max_y : Int,
  cluster_min : Int,
  cluster_max : Int,
  attempts : Int,
) -> Unit {
  let y_span = max_y - min_y + 1
  if y_span <= 0 {
    return
  }
  for _a in 0..<attempts {
    let mut x = 2 + rng.next_int(WORLD_W - 4)
    let mut y = min_y + rng.next_int(y_span)
    let mut z = 2 + rng.next_int(WORLD_D - 4)
    let size = cluster_min + rng.next_int(cluster_max - cluster_min + 1)
    let mut placed = 0
    for _step in 0..<(size * 3) {
      if placed >= size {
        break
      }
      if x >= 1 &&
        x < WORLD_W - 1 &&
        z >= 1 &&
        z < WORLD_D - 1 &&
        y >= min_y &&
        y <= max_y {
        let cur = self.get_block(x, y, z)
        if cur == BLOCK_STONE || cur == BLOCK_CANYON_SANDSTONE {
          self.set_raw(x, y, z, block_id)
          placed = placed + 1
        }
      }
      // Random 6-neighbor walk staying strictly within `[min_y, max_y]`.
      match rng.next_int(6) {
        0 => x = x + 1
        1 => x = x - 1
        2 => if y + 1 <= max_y { y = y + 1 }
        3 => if y - 1 >= min_y { y = y - 1 }
        4 => z = z + 1
        _ => z = z - 1
      }
    }
  }
}

///|
/// Populate one deterministic ore band (`0=Coal, 1=Iron, 2=Moonsteel, 3=Tears Crystal`)
/// from `rng` so `WorldGenStepper` can execute each band as a bounded work unit.
fn World::generate_ores_band(
  self : World,
  rng : Xorshift64,
  band : Int,
) -> Unit {
  match band {
    0 => self.place_ore_vein(rng, BLOCK_COAL_ORE, 5, 40, 4, 8, 220)
    1 => self.place_ore_vein(rng, BLOCK_IRON_ORE, 4, 28, 3, 6, 150)
    2 => self.place_ore_vein(rng, BLOCK_MOONSTEEL_ORE, 2, 14, 2, 5, 90)
    _ => self.place_ore_vein(rng, BLOCK_TEARS_CRYSTAL, 1, 10, 1, 4, 48)
  }
}
