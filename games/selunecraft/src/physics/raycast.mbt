///|
/// Voxel raycast result carrying hit voxel `(bx, by, bz)` and adjacent placement voxel `(px, py, pz)`.
pub(all) struct RayHit {
  hit : Bool
  bx : Int
  by : Int
  bz : Int
  px : Int
  py : Int
  pz : Int
  block_id : Int
  dist : Double
}

///|
/// Unit look direction from `(yaw, pitch)` matching `src/web/bridge.mbt` and `GAME-CONTRACT.md`.
/// At `yaw = 0, pitch = 0`, looks along `(0, 0, +1)` facing the Selûne Moonstone Shrine.
pub fn look_direction(yaw : Double, pitch : Double) -> (Double, Double, Double) {
  let cp = @math.cos(pitch)
  (@math.sin(yaw) * cp, @math.sin(pitch), @math.cos(yaw) * cp)
}

///|
fn ray_miss() -> RayHit {
  {
    hit: false,
    bx: 0,
    by: 0,
    bz: 0,
    px: 0,
    py: 0,
    pz: 0,
    block_id: @world.BLOCK_AIR,
    dist: 0.0,
  }
}

///|
/// Exact Amanatides-Woo 3D DDA voxel traversal.
/// Skips `BLOCK_AIR` and `BLOCK_WATER`; hits any solid/transparent-solid block within `max_dist`.
pub fn raycast_voxel(
  world : @world.World,
  ox : Double,
  oy : Double,
  oz : Double,
  dx : Double,
  dy : Double,
  dz : Double,
  max_dist : Double,
) -> RayHit {
  let len = (dx * dx + dy * dy + dz * dz).sqrt()
  if len < 1.0e-12 || max_dist <= 0.0 {
    return ray_miss()
  }
  let ndx = dx / len
  let ndy = dy / len
  let ndz = dz / len

  let mut ix = @math.floor(ox).to_int()
  let mut iy = @math.floor(oy).to_int()
  let mut iz = @math.floor(oz).to_int()
  let mut prev_x = ix
  let mut prev_y = iy
  let mut prev_z = iz

  let step_x = if ndx > 0.0 { 1 } else if ndx < 0.0 { -1 } else { 0 }
  let step_y = if ndy > 0.0 { 1 } else if ndy < 0.0 { -1 } else { 0 }
  let step_z = if ndz > 0.0 { 1 } else if ndz < 0.0 { -1 } else { 0 }

  let inf = 1.0e30
  let t_delta_x = if ndx == 0.0 { inf } else { (1.0 / ndx).abs() }
  let t_delta_y = if ndy == 0.0 { inf } else { (1.0 / ndy).abs() }
  let t_delta_z = if ndz == 0.0 { inf } else { (1.0 / ndz).abs() }

  let mut t_max_x = if ndx > 0.0 {
    (@math.floor(ox) + 1.0 - ox) * t_delta_x
  } else if ndx < 0.0 {
    (ox - @math.floor(ox)) * t_delta_x
  } else {
    inf
  }
  let mut t_max_y = if ndy > 0.0 {
    (@math.floor(oy) + 1.0 - oy) * t_delta_y
  } else if ndy < 0.0 {
    (oy - @math.floor(oy)) * t_delta_y
  } else {
    inf
  }
  let mut t_max_z = if ndz > 0.0 {
    (@math.floor(oz) + 1.0 - oz) * t_delta_z
  } else if ndz < 0.0 {
    (oz - @math.floor(oz)) * t_delta_z
  } else {
    inf
  }

  let mut t = 0.0
  let mut iter = 0
  while t <= max_dist && iter < 256 {
    let blk = world.get_block(ix, iy, iz)
    if blk != @world.BLOCK_AIR && blk != @world.BLOCK_WATER {
      return {
        hit: true,
        bx: ix,
        by: iy,
        bz: iz,
        px: prev_x,
        py: prev_y,
        pz: prev_z,
        block_id: blk,
        dist: t,
      }
    }
    prev_x = ix
    prev_y = iy
    prev_z = iz
    if t_max_x <= t_max_y && t_max_x <= t_max_z {
      t = t_max_x
      ix = ix + step_x
      t_max_x = t_max_x + t_delta_x
    } else if t_max_y <= t_max_z {
      t = t_max_y
      iy = iy + step_y
      t_max_y = t_max_y + t_delta_y
    } else {
      t = t_max_z
      iz = iz + step_z
      t_max_z = t_max_z + t_delta_z
    }
    iter = iter + 1
  }
  ray_miss()
}

///|
/// Checks whether the segment from `(x0, y0, z0)` to `(x1, y1, z1)` has unobstructed
/// line-of-sight against solid voxels (`world.is_solid_at`, respecting open doors) (`P1-7`).
pub fn has_solid_line_of_sight(
  world : @world.World,
  x0 : Double,
  y0 : Double,
  z0 : Double,
  x1 : Double,
  y1 : Double,
  z1 : Double,
) -> Bool {
  if !is_finite_double(x0) ||
    !is_finite_double(y0) ||
    !is_finite_double(z0) ||
    !is_finite_double(x1) ||
    !is_finite_double(y1) ||
    !is_finite_double(z1) {
    return false
  }
  let dx = x1 - x0
  let dy = y1 - y0
  let dz = z1 - z0
  let dist = (dx * dx + dy * dy + dz * dz).sqrt()
  if !is_finite_double(dist) {
    return false
  }
  if dist < 1.0e-6 {
    let bx_f = @math.floor(x0)
    let by_f = @math.floor(y0)
    let bz_f = @math.floor(z0)
    if bx_f < 0.0 ||
      bx_f >= @world.WORLD_W.to_double() ||
      by_f < 0.0 ||
      by_f >= @world.WORLD_H.to_double() ||
      bz_f < 0.0 ||
      bz_f >= @world.WORLD_D.to_double() {
      return true
    }
    return !world.is_solid_at(bx_f.to_int(), by_f.to_int(), bz_f.to_int())
  }
  let ndx = dx / dist
  let ndy = dy / dist
  let ndz = dz / dist

  let fx0 = @math.floor(x0)
  let fy0 = @math.floor(y0)
  let fz0 = @math.floor(z0)
  let mut ix = fx0.to_int()
  let mut iy = fy0.to_int()
  let mut iz = fz0.to_int()

  let step_x = if ndx > 0.0 { 1 } else if ndx < 0.0 { -1 } else { 0 }
  let step_y = if ndy > 0.0 { 1 } else if ndy < 0.0 { -1 } else { 0 }
  let step_z = if ndz > 0.0 { 1 } else if ndz < 0.0 { -1 } else { 0 }

  let inf = 1.0e30
  let t_delta_x = if ndx == 0.0 { inf } else { (1.0 / ndx).abs() }
  let t_delta_y = if ndy == 0.0 { inf } else { (1.0 / ndy).abs() }
  let t_delta_z = if ndz == 0.0 { inf } else { (1.0 / ndz).abs() }

  let mut t_max_x = if ndx > 0.0 {
    (fx0 + 1.0 - x0) * t_delta_x
  } else if ndx < 0.0 {
    (x0 - fx0) * t_delta_x
  } else {
    inf
  }
  let mut t_max_y = if ndy > 0.0 {
    (fy0 + 1.0 - y0) * t_delta_y
  } else if ndy < 0.0 {
    (y0 - fy0) * t_delta_y
  } else {
    inf
  }
  let mut t_max_z = if ndz > 0.0 {
    (fz0 + 1.0 - z0) * t_delta_z
  } else if ndz < 0.0 {
    (z0 - fz0) * t_delta_z
  } else {
    inf
  }

  let limit = dist - 1.0e-4
  let mut t = 0.0
  let mut iter = 0
  while t < limit && iter < 128 {
    if world.is_solid_at(ix, iy, iz) {
      return false
    }
    if t_max_x <= t_max_y && t_max_x <= t_max_z {
      t = t_max_x
      ix = ix + step_x
      t_max_x = t_max_x + t_delta_x
    } else if t_max_y <= t_max_z {
      t = t_max_y
      iy = iy + step_y
      t_max_y = t_max_y + t_delta_y
    } else {
      t = t_max_z
      iz = iz + step_z
      t_max_z = t_max_z + t_delta_z
    }
    iter = iter + 1
  }
  true
}

///|
/// Convenience helper casting from player's eye `(x, y + 1.52, z)` along `(yaw, pitch)`.
pub fn raycast_player(
  world : @world.World,
  player : Player,
  max_dist : Double,
) -> RayHit {
  let (dx, dy, dz) = look_direction(player.yaw, player.pitch)
  raycast_voxel(
    world,
    player.x,
    player.y + PLAYER_EYE_HEIGHT,
    player.z,
    dx,
    dy,
    dz,
    max_dist,
  )
}

///|
/// Breaks the targeted voxel within 7.0 blocks if breakable; returns broken block ID or 0.
pub fn break_target(world : @world.World, player : Player) -> Int {
  let hit = raycast_player(world, player, 7.0)
  if !hit.hit || !@world.block_is_breakable(hit.block_id) {
    return 0
  }
  if world.set_block(hit.bx, hit.by, hit.bz, @world.BLOCK_AIR) {
    player.blocks_broken = player.blocks_broken + 1
    hit.block_id
  } else {
    0
  }
}

///|
/// Checks whether unit voxel `[bx, bx+1] x [by, by+1] x [bz, bz+1]` intersects player's AABB.
pub fn voxel_overlaps_player(
  player : Player,
  bx : Int,
  by : Int,
  bz : Int,
) -> Bool {
  let vx0 = bx.to_double()
  let vx1 = vx0 + 1.0
  let vy0 = by.to_double()
  let vy1 = vy0 + 1.0
  let vz0 = bz.to_double()
  let vz1 = vz0 + 1.0

  let px0 = player.x - PLAYER_HALF_W
  let px1 = player.x + PLAYER_HALF_W
  let py0 = player.y
  let py1 = player.y + PLAYER_HEIGHT
  let pz0 = player.z - PLAYER_HALF_W
  let pz1 = player.z + PLAYER_HALF_W

  px0 < vx1 && px1 > vx0 && py0 < vy1 && py1 > vy0 && pz0 < vz1 && pz1 > vz0
}

///|
/// Places the currently selected hotbar block adjacent to the targeted face within 7.0 blocks,
/// strictly preventing placement inside the player's own AABB. Returns placed block ID or 0.
pub fn place_target(world : @world.World, player : Player) -> Int {
  let hit = raycast_player(world, player, 7.0)
  if !hit.hit {
    return 0
  }
  // If ray started inside a solid voxel, px/py/pz == bx/by/bz -> cannot place.
  if hit.px == hit.bx && hit.py == hit.by && hit.pz == hit.bz {
    return 0
  }
  if hit.px < 0 ||
    hit.px >= @world.WORLD_W ||
    hit.py < 1 ||
    hit.py >= @world.WORLD_H ||
    hit.pz < 0 ||
    hit.pz >= @world.WORLD_D {
    return 0
  }
  let existing = world.get_block(hit.px, hit.py, hit.pz)
  if existing != @world.BLOCK_AIR && existing != @world.BLOCK_WATER {
    return 0
  }
  if voxel_overlaps_player(player, hit.px, hit.py, hit.pz) {
    return 0
  }
  let bid = hotbar_block(player.selected_slot)
  if world.set_block(hit.px, hit.py, hit.pz, bid) {
    player.blocks_placed = player.blocks_placed + 1
    bid
  } else {
    0
  }
}
