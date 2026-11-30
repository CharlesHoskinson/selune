///|
/// Pure MoonBit Bounded Shelter Validator (`SCG-009`).
/// Evaluates whether the space around `(start_x, start_y, start_z)` is an enclosed,
/// lit player-built room. Closed doors seal the room; opening a door lets the flood
/// fill escape so the room immediately reports `"exposed"`.

///|
pub const MAX_SHELTER_CELLS : Int32 = 512

///|
pub const MAX_SHELTER_RADIUS : Int32 = 10

///|
pub const SHELTER_MIN_LIGHT : Int32 = 6

///|
pub(all) struct ShelterReport {
  enclosed : Bool
  lit : Bool
  cell_count : Int32
  max_block_light : Int32
  status : String // "enclosed", "exposed", "unlit"
}

///|
fn has_solid_roof_above(world : World, x : Int32, y : Int32, z : Int32) -> Bool {
  for ry in (y + 1)..<WORLD_H {
    if world.is_solid_at(x, ry, z) {
      return true
    }
  }
  false
}

///|
/// Bounded 3D BFS from `(start_x, start_y, start_z)` checking enclosure and interior light.
pub fn validate_shelter_room(
  world : World,
  start_x : Int32,
  start_y : Int32,
  start_z : Int32,
) -> ShelterReport {
  if start_x < 1 ||
    start_x >= WORLD_W - 1 ||
    start_y < 1 ||
    start_y >= WORLD_H - 2 ||
    start_z < 1 ||
    start_z >= WORLD_D - 1 {
    return {
      enclosed: false,
      lit: false,
      cell_count: 0,
      max_block_light: 0,
      status: "exposed",
    }
  }
  // If starting cell is occupied by a solid block (e.g., player standing on slab), step up 1.
  let sy = if world.is_solid_at(start_x, start_y, start_z) &&
    !world.is_solid_at(start_x, start_y + 1, start_z) {
    start_y + 1
  } else {
    start_y
  }
  if world.is_solid_at(start_x, sy, start_z) {
    return {
      enclosed: false,
      lit: false,
      cell_count: 0,
      max_block_light: 0,
      status: "exposed",
    }
  }
  let visited : Map[Int32, Bool] = Map([])
  let queue : Array[(Int32, Int32, Int32)] = [(start_x, sy, start_z)]
  visited[world_voxel_index(start_x, sy, start_z)] = true
  let mut head = 0
  let mut enclosed = true
  let mut max_bl = 0
  let mut has_emissive = false
  let dirs : FixedArray[(Int32, Int32, Int32)] = [
    (1, 0, 0),
    (-1, 0, 0),
    (0, 1, 0),
    (0, -1, 0),
    (0, 0, 1),
    (0, 0, -1),
  ]

  while head < queue.length() {
    if queue.length() > MAX_SHELTER_CELLS {
      enclosed = false
      break
    }
    let (cx, cy, cz) = queue[head]
    head = head + 1
    let bl = world.get_block_light(cx, cy, cz)
    if bl > max_bl {
      max_bl = bl
    }
    let cid = world.get_block(cx, cy, cz)
    let cmeta = world.get_meta(cx, cy, cz)
    if block_emission_with_meta(cid, cmeta) > 0 {
      has_emissive = true
    }
    // Check world edge or unroofed sky escape
    if cx <= 0 ||
      cx >= WORLD_W - 1 ||
      cy <= 0 ||
      cy >= WORLD_H - 1 ||
      cz <= 0 ||
      cz >= WORLD_D - 1 ||
      !has_solid_roof_above(world, cx, cy, cz) {
      enclosed = false
      break
    }
    // Check horizontal distance bound from start
    let dx0 = (cx - start_x).abs()
    let dy0 = (cy - sy).abs()
    let dz0 = (cz - start_z).abs()
    if dx0 > MAX_SHELTER_RADIUS ||
      dy0 > MAX_SHELTER_RADIUS ||
      dz0 > MAX_SHELTER_RADIUS {
      enclosed = false
      break
    }
    for i in 0..<6 {
      let (ox, oy, oz) = dirs[i]
      let nx = cx + ox
      let ny = cy + oy
      let nz = cz + oz
      if nx < 0 ||
        nx >= WORLD_W ||
        ny < 0 ||
        ny >= WORLD_H ||
        nz < 0 ||
        nz >= WORLD_D {
        enclosed = false
        break
      }
      let nid = world.get_block(nx, ny, nz)
      let nmeta = world.get_meta(nx, ny, nz)
      if block_emission_with_meta(nid, nmeta) > 0 {
        has_emissive = true
      }
      if world.is_solid_at(nx, ny, nz) {
        continue
      }
      let vidx = world_voxel_index(nx, ny, nz)
      if visited.get(vidx) is None {
        visited[vidx] = true
        queue.push((nx, ny, nz))
      }
    }
    if !enclosed {
      break
    }
  }

  let lit = has_emissive || max_bl >= SHELTER_MIN_LIGHT
  let status = if !enclosed {
    "exposed"
  } else if !lit {
    "unlit"
  } else {
    "enclosed"
  }
  {
    enclosed,
    lit,
    cell_count: queue.length(),
    max_block_light: max_bl,
    status,
  }
}
