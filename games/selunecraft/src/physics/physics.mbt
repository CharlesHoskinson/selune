///|
/// Player AABB & movement physics (`SC2-003`, `SC2-004`, `SC2-011`).
/// `src/physics` NEVER imports `src/survival`: it reports raw physical facts
/// (`eye_in_water`, `fall_distance`, `last_landed_fall`, `y`) and checks
/// metadata-aware door collisions (`world.is_solid_at`).
pub const PLAYER_HALF_W : Double = 0.3

///|
pub const PLAYER_HEIGHT : Double = 1.7

///|
pub const PLAYER_EYE_HEIGHT : Double = 1.52

///|
pub const GRAVITY : Double = -22.0

///|
pub const JUMP_VEL : Double = 8.2

///|
pub const WALK_SPEED : Double = 5.4

///|
pub const FLY_SPEED : Double = 11.0

///|
pub const SWIM_SPEED : Double = 3.4

///|
pub const GROUND_ACCEL : Double = 50.0

///|
pub const GROUND_FRICTION : Double = 12.0

///|
pub const AIR_ACCEL : Double = 14.0

///|
pub const AIR_DRAG : Double = 1.5

///|
pub const SPRINT_MULT : Double = 1.3

///|
pub const SNEAK_MULT : Double = 0.45

///|
pub const INPUT_SPRINT : Int = 64

///|
pub const INPUT_SNEAK : Int = 128

///|
const EPS : Double = 0.0001

///|
/// Player kinematics state plus v2 fall-distance tracking and landing event facts.
pub(all) struct Player {
  mut x : Double
  mut y : Double
  mut z : Double
  mut vx : Double
  mut vy : Double
  mut vz : Double
  mut yaw : Double
  mut pitch : Double
  mut on_ground : Bool
  mut in_water : Bool
  mut eye_in_water : Bool
  mut flying : Bool
  mut sprinting : Bool
  mut sneaking : Bool
  mut selected_slot : Int
  mut blocks_broken : Int
  mut blocks_placed : Int
  mut highest_air_y : Double
  mut fall_distance : Double
  mut last_landed_fall : Double
}

///|
/// Legacy v1 hotbar block mapping (`0..8`) preserved for Creative defaults and v1 compat.
pub fn hotbar_block(slot : Int) -> Int {
  let s = ((slot % 9) + 9) % 9
  match s {
    0 => @world.BLOCK_GRASS
    1 => @world.BLOCK_DIRT
    2 => @world.BLOCK_STONE
    3 => @world.BLOCK_MARBLE
    4 => @world.BLOCK_WOOD
    5 => @world.BLOCK_LEAVES
    6 => @world.BLOCK_GLASS
    7 => @world.BLOCK_LANTERN
    _ => @world.BLOCK_TEARS_CRYSTAL
  }
}

///|
/// Spawns the player safely at the Moonstone Shrine plaza `(56.5, spawn_height(56, 56) + 0.1, 56.5)`.
pub fn Player::spawn(world : @world.World) -> Player {
  let sx = 56
  let sz = 56
  let sy = world.spawn_height(sx, sz)
  let spawn_y = if sy < 1 { 1.1 } else { sy.to_double() + 0.1 }
  let in_w = player_is_in_water(world, 56.5, spawn_y, 56.5)
  let eye_w = player_eye_in_water(world, 56.5, spawn_y, 56.5)
  {
    x: 56.5,
    y: spawn_y,
    z: 56.5,
    vx: 0.0,
    vy: 0.0,
    vz: 0.0,
    yaw: 0.0,
    pitch: -0.15,
    on_ground: false,
    in_water: in_w,
    eye_in_water: eye_w,
    flying: false,
    sprinting: false,
    sneaking: false,
    selected_slot: 0,
    blocks_broken: 0,
    blocks_placed: 0,
    highest_air_y: spawn_y,
    fall_distance: 0.0,
    last_landed_fall: 0.0,
  }
}

///|
/// Resets player back to the Moonstone Shrine plaza (`SC2-004`).
pub fn Player::reset_to_spawn(self : Player, world : @world.World) -> Unit {
  let sy = world.spawn_height(56, 56)
  let spawn_y = if sy < 1 { 1.1 } else { sy.to_double() + 0.1 }
  self.x = 56.5
  self.y = spawn_y
  self.z = 56.5
  self.vx = 0.0
  self.vy = 0.0
  self.vz = 0.0
  self.yaw = 0.0
  self.pitch = -0.15
  self.on_ground = false
  self.in_water = player_is_in_water(world, 56.5, spawn_y, 56.5)
  self.eye_in_water = player_eye_in_water(world, 56.5, spawn_y, 56.5)
  self.flying = false
  self.sprinting = false
  self.sneaking = false
  self.highest_air_y = spawn_y
  self.fall_distance = 0.0
  self.last_landed_fall = 0.0
}

///|
fn is_finite_double(v : Double) -> Bool {
  !v.is_nan() && !v.is_inf()
}

///|
/// Intersects continuous interval `[lo_d, hi_d]` with integer voxel indices `[0, limit - 1]`
/// in `Double` space BEFORE `.to_int()`, preventing `Int32` saturation wrap hangs (`P0-1`).
fn clamp_voxel_range(lo_d : Double, hi_d : Double, limit : Int) -> (Int, Int)? {
  if !is_finite_double(lo_d) || !is_finite_double(hi_d) || limit <= 0 {
    return None
  }
  let lo_f = @math.floor(lo_d)
  let hi_f = @math.floor(hi_d)
  let max_d = (limit - 1).to_double()
  if hi_f < 0.0 || lo_f > max_d || lo_f > hi_f {
    return None
  }
  let lo_i = if lo_f < 0.0 { 0 } else { lo_f.to_int() }
  let hi_i = if hi_f > max_d { limit - 1 } else { hi_f.to_int() }
  if lo_i > hi_i {
    None
  } else {
    Some((lo_i, hi_i))
  }
}

///|
/// Checks whether an AABB overlaps any solid voxel (respecting open doors via `is_solid_at`).
/// Outside `[0..WORLD_W, 0..WORLD_D]` or below `y = 0`, voxels are non-solid so the void is reachable.
pub fn aabb_collides_world(
  world : @world.World,
  x : Double,
  y : Double,
  z : Double,
  half_w : Double,
  height : Double,
) -> Bool {
  if !is_finite_double(x) ||
    !is_finite_double(y) ||
    !is_finite_double(z) ||
    !is_finite_double(half_w) ||
    !is_finite_double(height) ||
    half_w < 0.0 ||
    height < 0.0 {
    return false
  }
  let (min_bx, max_bx) = match
    clamp_voxel_range(x - half_w + EPS, x + half_w - EPS, @world.WORLD_W) {
    Some(r) => r
    None => return false
  }
  let (min_by, max_by) = match
    clamp_voxel_range(y + EPS, y + height - EPS, @world.WORLD_H) {
    Some(r) => r
    None => return false
  }
  let (min_bz, max_bz) = match
    clamp_voxel_range(z - half_w + EPS, z + half_w - EPS, @world.WORLD_D) {
    Some(r) => r
    None => return false
  }
  for by = min_by; by <= max_by; by = by + 1 {
    for bz = min_bz; bz <= max_bz; bz = bz + 1 {
      for bx = min_bx; bx <= max_bx; bx = bx + 1 {
        if world.is_solid_at(bx, by, bz) {
          return true
        }
      }
    }
  }
  false
}

///|
fn aabb_collides_solid(
  world : @world.World,
  x : Double,
  y : Double,
  z : Double,
) -> Bool {
  aabb_collides_world(world, x, y, z, PLAYER_HALF_W, PLAYER_HEIGHT)
}

///|
fn feet_has_solid_at_layer(
  world : @world.World,
  x : Double,
  by : Int,
  z : Double,
) -> Bool {
  if by < 0 || by >= @world.WORLD_H {
    return false
  }
  let (min_bx, max_bx) = match
    clamp_voxel_range(
      x - PLAYER_HALF_W + EPS,
      x + PLAYER_HALF_W - EPS,
      @world.WORLD_W,
    ) {
    Some(r) => r
    None => return false
  }
  let (min_bz, max_bz) = match
    clamp_voxel_range(
      z - PLAYER_HALF_W + EPS,
      z + PLAYER_HALF_W - EPS,
      @world.WORLD_D,
    ) {
    Some(r) => r
    None => return false
  }
  for bz = min_bz; bz <= max_bz; bz = bz + 1 {
    for bx = min_bx; bx <= max_bx; bx = bx + 1 {
      if world.is_solid_at(bx, by, bz) {
        return true
      }
    }
  }
  false
}

///|
fn has_safe_drop_support(
  world : @world.World,
  x : Double,
  y : Double,
  z : Double,
) -> Bool {
  if !is_finite_double(x) || !is_finite_double(y) || !is_finite_double(z) {
    return false
  }
  let y0_f = @math.floor(y - 0.05)
  let y1_f = @math.floor(y - 1.05)
  let ok0 = if y0_f >= 0.0 && y0_f < @world.WORLD_H.to_double() {
    feet_has_solid_at_layer(world, x, y0_f.to_int(), z)
  } else {
    false
  }
  let ok1 = if y1_f >= 0.0 && y1_f < @world.WORLD_H.to_double() {
    feet_has_solid_at_layer(world, x, y1_f.to_int(), z)
  } else {
    false
  }
  ok0 || ok1
}

///|
fn player_is_in_water(
  world : @world.World,
  x : Double,
  y : Double,
  z : Double,
) -> Bool {
  if !is_finite_double(x) || !is_finite_double(y) || !is_finite_double(z) {
    return false
  }
  let bx_f = @math.floor(x)
  let bz_f = @math.floor(z)
  if bx_f < 0.0 ||
    bx_f >= @world.WORLD_W.to_double() ||
    bz_f < 0.0 ||
    bz_f >= @world.WORLD_D.to_double() {
    return false
  }
  let bx = bx_f.to_int()
  let bz = bz_f.to_int()
  let fy_f = @math.floor(y + 0.35)
  let cy_f = @math.floor(y + 1.2)
  let feet_w = fy_f >= 0.0 &&
    fy_f < @world.WORLD_H.to_double() &&
    world.get_block(bx, fy_f.to_int(), bz) == @world.BLOCK_WATER
  let chest_w = cy_f >= 0.0 &&
    cy_f < @world.WORLD_H.to_double() &&
    world.get_block(bx, cy_f.to_int(), bz) == @world.BLOCK_WATER
  feet_w || chest_w
}

///|
/// Checks whether the camera eye (`py + PLAYER_EYE_HEIGHT`) is submerged in water (`SC2-003`).
pub fn player_eye_in_water(
  world : @world.World,
  x : Double,
  y : Double,
  z : Double,
) -> Bool {
  if !is_finite_double(x) || !is_finite_double(y) || !is_finite_double(z) {
    return false
  }
  let bx_f = @math.floor(x)
  let bz_f = @math.floor(z)
  let eye_y = y + PLAYER_EYE_HEIGHT
  let wy_f = @math.floor(eye_y)
  if bx_f < 0.0 ||
    bx_f >= @world.WORLD_W.to_double() ||
    bz_f < 0.0 ||
    bz_f >= @world.WORLD_D.to_double() ||
    wy_f < 0.0 ||
    wy_f >= @world.WORLD_H.to_double() {
    return false
  }
  let bx = bx_f.to_int()
  let bz = bz_f.to_int()
  let wy = wy_f.to_int()
  if world.get_block(bx, wy, bz) != @world.BLOCK_WATER {
    return false
  }
  if world.get_block(bx, wy + 1, bz) == @world.BLOCK_WATER {
    return true
  }
  let lv = world.get_meta(bx, wy, bz) & 7
  let top = 0.88 - lv.to_double() * 0.10
  let surf = if top < 0.15 { 0.15 } else { top }
  eye_y < wy.to_double() + surf
}

///|
fn clamp_double(v : Double, lo : Double, hi : Double) -> Double {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
fn move_axis_x(
  world : @world.World,
  player : Player,
  dx : Double,
  allow_step : Bool,
  sneak_guard : Bool,
) -> Unit {
  if dx == 0.0 {
    return
  }
  let target_x = player.x + dx
  if !aabb_collides_solid(world, target_x, player.y, player.z) {
    if sneak_guard &&
      has_safe_drop_support(world, player.x, player.y, player.z) &&
      !has_safe_drop_support(world, target_x, player.y, player.z) {
      let mut lo = player.x
      let mut hi = target_x
      for _i = 0; _i < 5; _i = _i + 1 {
        let mid = 0.5 * (lo + hi)
        if has_safe_drop_support(world, mid, player.y, player.z) &&
          !aabb_collides_solid(world, mid, player.y, player.z) {
          lo = mid
        } else {
          hi = mid
        }
      }
      player.x = lo
      player.vx = 0.0
      return
    }
    player.x = target_x
    return
  }
  if allow_step {
    let step_y = (@math.floor(player.y + EPS).to_int() + 1).to_double()
    if step_y - player.y <= 1.02 &&
      !aabb_collides_solid(world, player.x, step_y, player.z) &&
      !aabb_collides_solid(world, target_x, step_y, player.z) &&
      aabb_collides_solid(world, target_x, step_y - 0.05, player.z) {
      player.y = step_y
      player.x = target_x
      player.on_ground = true
      return
    }
  }
  if dx > 0.0 {
    let bx = @math.floor(target_x + PLAYER_HALF_W - EPS).to_int()
    player.x = bx.to_double() - PLAYER_HALF_W - EPS
  } else {
    let bx = @math.floor(target_x - PLAYER_HALF_W + EPS).to_int()
    player.x = (bx + 1).to_double() + PLAYER_HALF_W + EPS
  }
  player.vx = 0.0
}

///|
fn move_axis_z(
  world : @world.World,
  player : Player,
  dz : Double,
  allow_step : Bool,
  sneak_guard : Bool,
) -> Unit {
  if dz == 0.0 {
    return
  }
  let target_z = player.z + dz
  if !aabb_collides_solid(world, player.x, player.y, target_z) {
    if sneak_guard &&
      has_safe_drop_support(world, player.x, player.y, player.z) &&
      !has_safe_drop_support(world, player.x, player.y, target_z) {
      let mut lo = player.z
      let mut hi = target_z
      for _i = 0; _i < 5; _i = _i + 1 {
        let mid = 0.5 * (lo + hi)
        if has_safe_drop_support(world, player.x, player.y, mid) &&
          !aabb_collides_solid(world, player.x, player.y, mid) {
          lo = mid
        } else {
          hi = mid
        }
      }
      player.z = lo
      player.vz = 0.0
      return
    }
    player.z = target_z
    return
  }
  if allow_step {
    let step_y = (@math.floor(player.y + EPS).to_int() + 1).to_double()
    if step_y - player.y <= 1.02 &&
      !aabb_collides_solid(world, player.x, step_y, player.z) &&
      !aabb_collides_solid(world, player.x, step_y, target_z) &&
      aabb_collides_solid(world, player.x, step_y - 0.05, target_z) {
      player.y = step_y
      player.z = target_z
      player.on_ground = true
      return
    }
  }
  if dz > 0.0 {
    let bz = @math.floor(target_z + PLAYER_HALF_W - EPS).to_int()
    player.z = bz.to_double() - PLAYER_HALF_W - EPS
  } else {
    let bz = @math.floor(target_z - PLAYER_HALF_W + EPS).to_int()
    player.z = (bz + 1).to_double() + PLAYER_HALF_W + EPS
  }
  player.vz = 0.0
}

///|
fn move_axis_y(world : @world.World, player : Player, dy : Double) -> Unit {
  if dy == 0.0 {
    player.on_ground = aabb_collides_solid(world, player.x, player.y - 0.02, player.z)
    return
  }
  let max_y = @world.WORLD_H.to_double() + 16.0
  let raw_y = player.y + dy
  let target_y = if raw_y > max_y { max_y } else { raw_y }
  if !aabb_collides_solid(world, player.x, target_y, player.z) {
    player.y = target_y
    player.on_ground = false
    return
  }
  if dy < 0.0 {
    let by = @math.floor(target_y + EPS).to_int()
    player.y = (by + 1).to_double()
    player.vy = 0.0
    player.on_ground = true
  } else {
    let by = @math.floor(target_y + PLAYER_HEIGHT - EPS).to_int()
    player.y = by.to_double() - PLAYER_HEIGHT - EPS
    player.vy = 0.0
  }
}

///|
fn accelerate_horiz(
  player : Player,
  target_vx : Double,
  target_vz : Double,
  accel : Double,
  dt : Double,
) -> Unit {
  let dvx = target_vx - player.vx
  let dvz = target_vz - player.vz
  let dlen = (dvx * dvx + dvz * dvz).sqrt()
  let max_dv = accel * dt
  if dlen <= max_dv || dlen <= 0.000001 {
    player.vx = target_vx
    player.vz = target_vz
  } else {
    let scale = max_dv / dlen
    player.vx = player.vx + dvx * scale
    player.vz = player.vz + dvz * scale
  }
}

///|
fn damp_horiz(player : Player, friction : Double, dt : Double) -> Unit {
  let damp = clamp_double(1.0 - friction * dt, 0.0, 1.0)
  player.vx = player.vx * damp
  player.vz = player.vz * damp
  if player.vx * player.vx + player.vz * player.vz < 0.0004 {
    player.vx = 0.0
    player.vz = 0.0
  }
}

///|
/// Steps player kinematics, swept AABB collision, fall-distance tracking, and landing events.
/// No `1.0..111.0` arena clamp: walking past the world edge drops into the void (`SC2-004`).
pub fn step_player(
  world : @world.World,
  player : Player,
  dt : Double,
  fwd : Double,
  strafe : Double,
  vertical : Double,
  jump : Bool,
  input_mask? : Int = 0,
) -> Unit {
  player.last_landed_fall = 0.0
  let was_on_ground = player.on_ground
  player.in_water = player_is_in_water(world, player.x, player.y, player.z)
  player.eye_in_water = player_eye_in_water(world, player.x, player.y, player.z)
  if player.in_water || player.flying {
    player.highest_air_y = player.y
    player.fall_distance = 0.0
  }
  let clamped_dt = clamp_double(dt, 0.0, 0.05)
  if clamped_dt <= 0.0 {
    return
  }

  let fx = @math.sin(player.yaw)
  let fz = @math.cos(player.yaw)
  let rx = -@math.cos(player.yaw)
  let rz = @math.sin(player.yaw)
  let mut mx = fx * fwd + rx * strafe
  let mut mz = fz * fwd + rz * strafe
  let mlen = (mx * mx + mz * mz).sqrt()
  if mlen > 1.0 {
    mx = mx / mlen
    mz = mz / mlen
  }

  let sneaking = (input_mask & INPUT_SNEAK) != 0 && !player.flying
  let sprinting = !sneaking && (input_mask & INPUT_SPRINT) != 0 && mlen > 0.001
  player.sneaking = sneaking
  player.sprinting = sprinting

  let base_speed = if player.flying {
    if (input_mask & INPUT_SPRINT) != 0 {
      FLY_SPEED * SPRINT_MULT
    } else {
      FLY_SPEED
    }
  } else if player.in_water {
    SWIM_SPEED
  } else if sneaking {
    WALK_SPEED * SNEAK_MULT
  } else if sprinting {
    WALK_SPEED * SPRINT_MULT
  } else {
    WALK_SPEED
  }
  let target_vx = mx * base_speed
  let target_vz = mz * base_speed

  if player.flying {
    if mlen > 0.0001 {
      accelerate_horiz(player, target_vx, target_vz, 60.0, clamped_dt)
    } else {
      damp_horiz(player, GROUND_FRICTION, clamped_dt)
    }
  } else if player.in_water {
    if mlen > 0.0001 {
      accelerate_horiz(player, target_vx, target_vz, 22.0, clamped_dt)
    } else {
      damp_horiz(player, 6.0, clamped_dt)
    }
  } else if player.on_ground {
    if mlen > 0.0001 {
      accelerate_horiz(player, target_vx, target_vz, GROUND_ACCEL, clamped_dt)
    } else {
      damp_horiz(player, GROUND_FRICTION, clamped_dt)
    }
  } else if mlen > 0.0001 {
    accelerate_horiz(player, target_vx, target_vz, AIR_ACCEL, clamped_dt)
  } else {
    damp_horiz(player, AIR_DRAG, clamped_dt)
  }

  if player.flying {
    let v_in = if vertical != 0.0 {
      clamp_double(vertical, -1.0, 1.0)
    } else if jump {
      1.0
    } else {
      0.0
    }
    player.vy = v_in * FLY_SPEED
    player.on_ground = false
  } else if player.in_water {
    if jump || vertical > 0.0 {
      player.vy = 4.2
    } else if vertical < 0.0 {
      player.vy = -3.6
    } else {
      player.vy = clamp_double(player.vy * 0.88 - 5.5 * clamped_dt, -4.5, 4.5)
    }
    player.on_ground = false
  } else {
    if jump && player.on_ground {
      player.vy = JUMP_VEL
      player.on_ground = false
    }
    player.vy = clamp_double(player.vy + GRAVITY * clamped_dt, -40.0, 40.0)
  }

  let total_dx = player.vx * clamped_dt
  let total_dy = player.vy * clamped_dt
  let total_dz = player.vz * clamped_dt
  let max_disp = {
    let ax = total_dx.abs()
    let ay = total_dy.abs()
    let az = total_dz.abs()
    let m1 = if ax > ay { ax } else { ay }
    if m1 > az { m1 } else { az }
  }
  let steps = if max_disp > 0.25 {
    (@math.floor(max_disp / 0.25).to_int()) + 1
  } else {
    1
  }
  let inv = 1.0 / steps.to_double()
  let step_dx = total_dx * inv
  let step_dy = total_dy * inv
  let step_dz = total_dz * inv

  let allow_step = player.on_ground && !player.flying && !player.in_water && !jump
  let sneak_guard = sneaking && player.on_ground && !player.flying && !player.in_water && !jump

  for _s = 0; _s < steps; _s = _s + 1 {
    move_axis_x(world, player, step_dx, allow_step, sneak_guard)
    move_axis_z(world, player, step_dz, allow_step, sneak_guard)
    move_axis_y(world, player, step_dy)
  }

  player.in_water = player_is_in_water(world, player.x, player.y, player.z)
  player.eye_in_water = player_eye_in_water(world, player.x, player.y, player.z)

  // Fall-distance tracking & landing event (`SC2-003`)
  if player.in_water || player.flying {
    player.highest_air_y = player.y
    player.fall_distance = 0.0
    player.last_landed_fall = 0.0
  } else if player.on_ground {
    if !was_on_ground {
      let drop = player.highest_air_y - player.y
      if drop > 0.0 {
        player.last_landed_fall = drop
      }
    }
    player.highest_air_y = player.y
    player.fall_distance = 0.0
  } else {
    if player.y > player.highest_air_y {
      player.highest_air_y = player.y
    }
    let cur_drop = player.highest_air_y - player.y
    player.fall_distance = if cur_drop > 0.0 { cur_drop } else { 0.0 }
  }
}
