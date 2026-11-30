///|
/// Pure MoonBit Deterministic Expedition Sites, Graded Trails & Walkability Verifier (`SCG-013`, `SCG-014`).
/// Places a reachable Highland Observatory, Canyon Lightwell, and Marked Prospect Cave with
/// graded 1-step walkable routes and lantern trail cues from the Moonstone Shrine on every preset.

///|
pub(all) struct ExpeditionSite {
  kind : String // "observatory", "lightwell", "prospect_cave"
  name : String
  x : Int
  y : Int // walkable floor standing Y
  z : Int
  deposit_x : Int
  deposit_y : Int
  deposit_z : Int
}

///|
pub(all) struct ExpeditionLayout {
  observatory : ExpeditionSite
  lightwell : ExpeditionSite
  prospect_cave : ExpeditionSite
}

///|
fn write_exp_voxel(w : World, x : Int, y : Int, z : Int, id : Int) -> Unit {
  if x >= 1 && x < WORLD_W - 1 && y >= 1 && y < WORLD_H - 1 && z >= 1 && z < WORLD_D - 1 {
    if w.get_block(x, y, z) != id {
      let _ = w.apply_saved_voxel(world_voxel_index(x, y, z), id, 0)
    }
  }
}

///|
fn pick_quadrant_site(
  w : World,
  x0 : Int,
  x1 : Int,
  z0 : Int,
  z1 : Int,
  prefer_high : Bool,
) -> (Int, Int, Int) {
  let mut best_x = (x0 + x1) / 2
  let mut best_z = (z0 + z1) / 2
  let mut best_y = w.spawn_height(best_x, best_z)
  let mut best_score = if prefer_high { -1000 } else { 1000 }
  for z in z0..<=z1 {
    for x in x0..<=x1 {
      let y = w.spawn_height(x, z)
      if y < WATER_LEVEL + 1 || y > WORLD_H - 9 {
        continue
      }
      if prefer_high {
        if y > best_score {
          best_score = y
          best_x = x
          best_y = y
          best_z = z
        }
      } else if y >= WATER_LEVEL + 1 && y < best_score {
        best_score = y
        best_x = x
        best_y = y
        best_z = z
      }
    }
  }
  let clamped_y = best_y.max(WATER_LEVEL + 1).min(WORLD_H - 9)
  (best_x, clamped_y, best_z)
}

///|
/// Carves a deterministic 3-wide graded stepped trail (`|dy| <= 1` per step, >=3 headroom,
/// solid causeway over water, lantern trail cues every 8 steps) between `(sx, sy, sz)` and `(gx, gy, gz)`.
fn carve_walkable_trail(
  w : World,
  sx : Int,
  sy : Int,
  sz : Int,
  gx : Int,
  gy : Int,
  gz : Int,
) -> Unit {
  let mut cx = sx
  let mut cy = sy.max(WATER_LEVEL + 1).min(WORLD_H - 6)
  let mut cz = sz
  let target_y = gy.max(WATER_LEVEL + 1).min(WORLD_H - 6)
  let mut step = 0
  while cx != gx || cz != gz {
    let rem_x = (gx - cx).abs()
    let rem_z = (gz - cz).abs()
    if rem_x >= rem_z {
      cx = cx + (if gx > cx { 1 } else { -1 })
    } else {
      cz = cz + (if gz > cz { 1 } else { -1 })
    }
    let rem = (gx - cx).abs() + (gz - cz).abs()
    let terrain_y = w.spawn_height(cx, cz).max(WATER_LEVEL + 1).min(WORLD_H - 6)
    let desired = if rem <= (target_y - cy).abs() + 2 { target_y } else { terrain_y }
    if desired > cy {
      cy = cy + 1
    } else if desired < cy {
      cy = cy - 1
    }
    // Lay 3-wide solid walkway + fill underside to ground + clear 3 blocks headroom
    for ox in -1..<=1 {
      for oz in -1..<=1 {
        let tx = cx + ox
        let tz = cz + oz
        if tx < 2 || tx >= WORLD_W - 2 || tz < 2 || tz >= WORLD_D - 2 {
          continue
        }
        // Preserve Moonstone Shrine core altar & Prospector Camp fixtures
        if tx >= 57 && tx <= 64 && tz >= 58 && tz <= 62 {
          continue
        }
        let floor_id = if ox == 0 && oz == 0 {
          BLOCK_MARBLE
        } else {
          BLOCK_COBBLESTONE
        }
        write_exp_voxel(w, tx, cy - 1, tz, floor_id)
        let mut fy = cy - 2
        while fy >= 1 && !w.is_solid_at(tx, fy, tz) {
          write_exp_voxel(w, tx, fy, tz, BLOCK_COBBLESTONE)
          fy = fy - 1
        }
        for dy in 0..<4 {
          write_exp_voxel(w, tx, cy + dy, tz, BLOCK_AIR)
        }
      }
    }
    step = step + 1
    if step % 9 == 0 && rem > 4 {
      let lx = cx + 2
      if lx < WORLD_W - 2 && !(lx >= 57 && lx <= 64 && cz >= 58 && cz <= 62) {
        write_exp_voxel(w, lx, cy - 1, cz, BLOCK_MARBLE)
        write_exp_voxel(w, lx, cy, cz, BLOCK_MARBLE)
        write_exp_voxel(w, lx, cy + 1, cz, BLOCK_LANTERN)
      }
    }
  }
}

///|
/// Builds the Highland Observatory, Canyon Lightwell, and Marked Prospect Cave with
/// graded walkable routes from the Moonstone Shrine (`SCG-013`).
pub fn World::place_expedition_sites(self : World) -> ExpeditionLayout {
  let shrine_x = 56
  let shrine_z = 56
  let shrine_y = self.spawn_height(shrine_x, shrine_z).max(WATER_LEVEL + 1)

  // 1. Highland Observatory (NE elevated highlands)
  let (ox, oy, oz) = pick_quadrant_site(self, 82, 98, 16, 32, true)
  for dx in -3..<=3 {
    for dz in -3..<=3 {
      write_exp_voxel(self, ox + dx, oy - 1, oz + dz, BLOCK_MARBLE)
      let mut fy = oy - 2
      while fy >= 1 && !self.is_solid_at(ox + dx, fy, oz + dz) {
        write_exp_voxel(self, ox + dx, fy, oz + dz, BLOCK_STONE)
        fy = fy - 1
      }
      for dy in 0..<6 {
        write_exp_voxel(self, ox + dx, oy + dy, oz + dz, BLOCK_AIR)
      }
    }
  }
  // Observatory corners + glass telescope arch + glowing Tears Crystal plinth
  for c in [(-3, -3), (3, -3), (-3, 3), (3, 3)] {
    write_exp_voxel(self, ox + c.0, oy, oz + c.1, BLOCK_MARBLE)
    write_exp_voxel(self, ox + c.0, oy + 1, oz + c.1, BLOCK_MARBLE)
    write_exp_voxel(self, ox + c.0, oy + 2, oz + c.1, BLOCK_LANTERN)
  }
  write_exp_voxel(self, ox, oy, oz - 2, BLOCK_MARBLE)
  write_exp_voxel(self, ox, oy + 1, oz - 2, BLOCK_GLASS)
  write_exp_voxel(self, ox, oy + 2, oz - 2, BLOCK_TEARS_CRYSTAL)

  // 2. Canyon Lightwell (SW Starlight Canyon basin)
  let (lx, ly, lz) = pick_quadrant_site(self, 16, 32, 82, 98, false)
  for dx in -3..<=3 {
    for dz in -3..<=3 {
      write_exp_voxel(self, lx + dx, ly - 1, lz + dz, BLOCK_CANYON_SANDSTONE)
      let mut fy = ly - 2
      while fy >= 1 && !self.is_solid_at(lx + dx, fy, lz + dz) {
        write_exp_voxel(self, lx + dx, fy, lz + dz, BLOCK_CANYON_SANDSTONE)
        fy = fy - 1
      }
      for dy in 0..<5 {
        write_exp_voxel(self, lx + dx, ly + dy, lz + dz, BLOCK_AIR)
      }
    }
  }
  // Central illuminated water lightwell + Starlight Glass beacon
  write_exp_voxel(self, lx, ly - 1, lz, BLOCK_LANTERN)
  write_exp_voxel(self, lx, ly - 2, lz, BLOCK_MARBLE)
  for c in [(-2, -2), (2, -2), (-2, 2), (2, 2)] {
    write_exp_voxel(self, lx + c.0, ly, lz + c.1, BLOCK_CANYON_SANDSTONE)
    write_exp_voxel(self, lx + c.0, ly + 1, lz + c.1, BLOCK_LANTERN)
  }
  write_exp_voxel(self, lx, ly, lz + 2, BLOCK_GLASS)
  write_exp_voxel(self, lx, ly + 1, lz + 2, BLOCK_TEARS_CRYSTAL)

  // 3. Marked Prospect Cave (NW ridge with graded walkable ramp down to ore chamber & back up)
  let (cx, cy_raw, cz) = pick_quadrant_site(self, 22, 34, 24, 34, true)
  let cy = cy_raw.max(12).min(WORLD_H - 6)
  // Entry platform at (cx, cy, cz)
  for dx in -2..<=2 {
    for dz in -2..<=2 {
      write_exp_voxel(self, cx + dx, cy - 1, cz + dz, BLOCK_COBBLESTONE)
      let mut fy = cy - 2
      while fy >= 1 && !self.is_solid_at(cx + dx, fy, cz + dz) {
        write_exp_voxel(self, cx + dx, fy, cz + dz, BLOCK_STONE)
        fy = fy - 1
      }
      for dy in 0..<4 {
        write_exp_voxel(self, cx + dx, cy + dy, cz + dz, BLOCK_AIR)
      }
    }
  }
  // Marked cave mouth pillars + lantern sign
  write_exp_voxel(self, cx - 2, cy, cz - 1, BLOCK_COBBLESTONE)
  write_exp_voxel(self, cx - 2, cy + 1, cz - 1, BLOCK_LANTERN)
  write_exp_voxel(self, cx + 2, cy, cz - 1, BLOCK_COBBLESTONE)
  write_exp_voxel(self, cx + 2, cy + 1, cz - 1, BLOCK_LANTERN)

  // Graded 6-step walkable descent ramp going north (-Z): each step drops exactly 1 voxel in Y!
  let ramp_depth = 6
  for s in 1..<=ramp_depth {
    let rx = cx
    let rz = cz - s
    let ry = cy - s
    for ox in -1..<=1 {
      write_exp_voxel(self, rx + ox, ry - 1, rz, BLOCK_COBBLESTONE)
      // Solid walls on sides + stone ceiling above ramp
      write_exp_voxel(self, rx - 2, ry, rz, BLOCK_STONE)
      write_exp_voxel(self, rx - 2, ry + 1, rz, BLOCK_STONE)
      write_exp_voxel(self, rx + 2, ry, rz, BLOCK_STONE)
      write_exp_voxel(self, rx + 2, ry + 1, rz, BLOCK_STONE)
      for dy in 0..<4 {
        write_exp_voxel(self, rx + ox, ry + dy, rz, BLOCK_AIR)
      }
    }
    if s % 3 == 0 {
      write_exp_voxel(self, rx - 1, ry + 1, rz, BLOCK_LANTERN)
    }
  }
  // Underground ore chamber at the bottom of the ramp
  let ch_y = cy - ramp_depth
  let ch_z = cz - ramp_depth - 2
  for dx in -2..<=2 {
    for dz in -2..<=2 {
      write_exp_voxel(self, cx + dx, ch_y - 1, ch_z + dz, BLOCK_COBBLESTONE)
      write_exp_voxel(self, cx + dx, ch_y + 3, ch_z + dz, BLOCK_STONE)
      for dy in 0..<3 {
        write_exp_voxel(self, cx + dx, ch_y + dy, ch_z + dz, BLOCK_AIR)
      }
    }
  }
  write_exp_voxel(self, cx - 2, ch_y + 1, ch_z, BLOCK_LANTERN)
  // Ore deposit at north end of the chamber (mineable Iron, Moonsteel, Coal!)
  let dep_x = cx
  let dep_y = ch_y
  let dep_z = ch_z - 2
  write_exp_voxel(self, dep_x, dep_y, dep_z, BLOCK_MOONSTEEL_ORE)
  write_exp_voxel(self, dep_x - 1, dep_y, dep_z, BLOCK_IRON_ORE)
  write_exp_voxel(self, dep_x + 1, dep_y, dep_z, BLOCK_COAL_ORE)
  write_exp_voxel(self, dep_x, dep_y + 1, dep_z, BLOCK_MOONSTEEL_ORE)

  // Grade walkable trails from Moonstone Shrine to all three sites
  carve_walkable_trail(self, shrine_x, shrine_y, shrine_z - 3, ox, oy, oz + 3)
  carve_walkable_trail(self, shrine_x - 3, shrine_y, shrine_z, lx + 3, ly, lz)
  carve_walkable_trail(self, shrine_x - 3, shrine_y, shrine_z - 3, cx, cy, cz + 2)

  self.recompute_all_light()
  {
    observatory: {
      kind: "observatory",
      name: "Highland Observatory",
      x: ox,
      y: oy,
      z: oz,
      deposit_x: ox,
      deposit_y: oy,
      deposit_z: oz - 2,
    },
    lightwell: {
      kind: "lightwell",
      name: "Canyon Lightwell",
      x: lx,
      y: ly,
      z: lz,
      deposit_x: lx,
      deposit_y: ly,
      deposit_z: lz + 2,
    },
    prospect_cave: {
      kind: "prospect_cave",
      name: "Marked Prospect Cave",
      x: cx,
      y: cy,
      z: cz,
      deposit_x: dep_x,
      deposit_y: dep_y,
      deposit_z: dep_z + 1, // standing tile directly in front of the ore deposit
    },
  }
}

///|
fn is_walkable_stand_cell(w : World, x : Int, y : Int, z : Int) -> Bool {
  if x < 1 || x >= WORLD_W - 1 || y < 1 || y >= WORLD_H - 2 || z < 1 || z >= WORLD_D - 1 {
    return false
  }
  w.is_solid_at(x, y - 1, z) &&
  !w.is_solid_at(x, y, z) &&
  !w.is_solid_at(x, y + 1, z) &&
  w.get_block(x, y, z) != BLOCK_WATER
}

///|
/// Deterministic 3D walkable-step BFS (`|dy| <= 1`, solid ground, 2 air blocks headroom, NO Creative flight!)
/// verifying that a Survival player can walk from `(sx, sy, sz)` to within `goal_radius` of `(gx, gy, gz)` (`SCG-013`).
pub fn World::is_walkable_path(
  self : World,
  sx : Int,
  sy : Int,
  sz : Int,
  gx : Int,
  gy : Int,
  gz : Int,
  goal_radius~ : Int = 2,
) -> Bool {
  if !is_walkable_stand_cell(self, sx, sy, sz) {
    return false
  }
  let visited : Map[Int, Bool] = Map([])
  let queue : Array[(Int, Int, Int)] = [(sx, sy, sz)]
  visited[world_voxel_index(sx, sy, sz)] = true
  let mut head = 0
  let dirs : FixedArray[(Int, Int)] = [(1, 0), (-1, 0), (0, 1), (0, -1)]
  while head < queue.length() && head < 24000 {
    let (cx, cy, cz) = queue[head]
    head = head + 1
    if (cx - gx).abs() <= goal_radius &&
      (cy - gy).abs() <= goal_radius &&
      (cz - gz).abs() <= goal_radius {
      return true
    }
    for i in 0..<4 {
      let (dx, dz) = dirs[i]
      let nx = cx + dx
      let nz = cz + dz
      for dy in -1..<=1 {
        let ny = cy + dy
        if dy == 1 && self.is_solid_at(cx, cy + 2, cz) {
          continue // need ceiling clearance before stepping up 1 block
        }
        if !is_walkable_stand_cell(self, nx, ny, nz) {
          continue
        }
        let vidx = world_voxel_index(nx, ny, nz)
        if visited.get(vidx) is None {
          visited[vidx] = true
          queue.push((nx, ny, nz))
        }
      }
    }
  }
  false
}
