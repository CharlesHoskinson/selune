///|
/// Bounded 3D voxel A* pathfinder for Shadow-Stalkers (`SC2-012`).
/// Strictly enforces:
/// - Search radius <= `ASTAR_MAX_RADIUS` (16 blocks)
/// - Expanded nodes <= `ASTAR_MAX_NODES` (256 nodes per mob per tick)

///|
pub const ASTAR_MAX_RADIUS : Int = 16

///|
pub const ASTAR_MAX_NODES : Int = 256

///|
pub(all) struct PathStep {
  found : Bool
  next_x : Int
  next_y : Int
  next_z : Int
  nodes_expanded : Int
}

///|
fn is_walkable_cell(world : @world.World, x : Int, y : Int, z : Int) -> Bool {
  if x < 1 || x >= @world.WORLD_W - 1 || z < 1 || z >= @world.WORLD_D - 1 {
    return false
  }
  if y < 1 || y + 1 >= @world.WORLD_H {
    return false
  }
  world.is_solid_at(x, y - 1, z) &&
  !world.is_solid_at(x, y, z) &&
  !world.is_solid_at(x, y + 1, z)
}

///|
fn pack_node(x : Int, y : Int, z : Int) -> Int {
  (y << 14) | (z << 7) | x
}

///|
fn heuristic(x : Int, y : Int, z : Int, gx : Int, gy : Int, gz : Int) -> Int {
  (x - gx).abs() + (y - gy).abs() + (z - gz).abs()
}

///|
/// Runs bounded A* from `(sx, sy, sz)` toward `(gx, gy, gz)` within `ASTAR_MAX_RADIUS` (16)
/// and expanding at most `ASTAR_MAX_NODES` (256) nodes.
/// Returns the immediate next voxel waypoint and the exact count of expanded nodes.
pub fn find_next_step(
  world : @world.World,
  sx : Int,
  sy : Int,
  sz : Int,
  gx : Int,
  gy : Int,
  gz : Int,
) -> PathStep {
  if sx == gx && sy == gy && sz == gz {
    return { found: true, next_x: sx, next_y: sy, next_z: sz, nodes_expanded: 0 }
  }
  if (gx - sx).abs() > ASTAR_MAX_RADIUS || (gz - sz).abs() > ASTAR_MAX_RADIUS {
    return { found: false, next_x: sx, next_y: sy, next_z: sz, nodes_expanded: 0 }
  }
  let start_key = pack_node(sx, sy, sz)
  let open : Array[(Int, Int)] = [(heuristic(sx, sy, sz, gx, gy, gz), start_key)] // (f_score, key)
  let g_score : Map[Int, Int] = Map([])
  let parent : Map[Int, Int] = Map([])
  let closed : Map[Int, Bool] = Map([])
  g_score.set(start_key, 0)

  let mut expanded = 0
  let mut best_key = start_key
  let mut best_h = heuristic(sx, sy, sz, gx, gy, gz)
  let mut reached = false

  let dirs : Array[(Int, Int)] = [(1, 0), (-1, 0), (0, 1), (0, -1)]

  while !open.is_empty() && expanded < ASTAR_MAX_NODES {
    // Pop lowest f-score from bounded open array (size <= ~512)
    let mut best_idx = 0
    let mut best_f = open[0].0
    for i in 1..<open.length() {
      if open[i].0 < best_f {
        best_f = open[i].0
        best_idx = i
      }
    }
    let cur = open[best_idx].1
    let last = open.length() - 1
    if best_idx != last {
      open[best_idx] = open[last]
    }
    let _ = open.pop()
    if closed.contains(cur) {
      continue
    }
    closed.set(cur, true)
    expanded = expanded + 1

    let cx = cur & 127
    let cz = (cur >> 7) & 127
    let cy = cur >> 14
    let cur_h = heuristic(cx, cy, cz, gx, gy, gz)
    if cur_h < best_h {
      best_h = cur_h
      best_key = cur
    }
    if cx == gx && cz == gz && (cy - gy).abs() <= 1 {
      best_key = cur
      reached = true
      break
    }

    let cur_g = g_score.get(cur).unwrap_or(0)
    for d in dirs {
      let nx = cx + d.0
      let nz = cz + d.1
      if (nx - sx).abs() > ASTAR_MAX_RADIUS || (nz - sz).abs() > ASTAR_MAX_RADIUS {
        continue
      }
      // Allow level step, 1-block climb up, or up to 2-block drop down
      let mut ny = -1
      if is_walkable_cell(world, nx, cy, nz) {
        ny = cy
      } else if is_walkable_cell(world, nx, cy + 1, nz) &&
        !world.is_solid_at(cx, cy + 2, cz) {
        ny = cy + 1
      } else if is_walkable_cell(world, nx, cy - 1, nz) {
        ny = cy - 1
      } else if is_walkable_cell(world, nx, cy - 2, nz) {
        ny = cy - 2
      }
      if ny < 0 {
        continue
      }
      let nkey = pack_node(nx, ny, nz)
      if closed.contains(nkey) {
        continue
      }
      let tent_g = cur_g + 1
      let prev_g = g_score.get(nkey).unwrap_or(1000000)
      if tent_g < prev_g {
        g_score.set(nkey, tent_g)
        parent.set(nkey, cur)
        let f = tent_g + heuristic(nx, ny, nz, gx, gy, gz)
        open.push((f, nkey))
      }
    }
  }

  // Walk parent chain back from `best_key` to immediate neighbor of `start_key`
  if best_key == start_key {
    return {
      found: false,
      next_x: sx,
      next_y: sy,
      next_z: sz,
      nodes_expanded: expanded,
    }
  }
  let mut step_key = best_key
  let mut limit = 0
  while limit < 512 {
    limit = limit + 1
    match parent.get(step_key) {
      Some(p) =>
        if p == start_key {
          break
        } else {
          step_key = p
        }
      None => break
    }
  }
  let rx = step_key & 127
  let rz = (step_key >> 7) & 127
  let ry = step_key >> 14
  {
    found: reached || best_key != start_key,
    next_x: rx,
    next_y: ry,
    next_z: rz,
    nodes_expanded: expanded,
  }
}
