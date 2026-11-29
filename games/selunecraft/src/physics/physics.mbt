///|
/// Player AABB & movement tuning constants matching GAME-CONTRACT.md.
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
/// Input mask bit 6 (`64`) = sprint (`1.3x` ground speed).
pub const INPUT_SPRINT : Int = 64

///|
/// Input mask bit 7 (`128`) = sneak (`0.45x` ground speed + edge guard).
pub const INPUT_SNEAK : Int = 128

///|
pub const ARENA_MIN : Double = 1.0

///|
pub const ARENA_MAX : Double = 111.0

///|
const EPS : Double = 0.0001

///|
/// Player entity state (contract-exact mutable fields + camera-eye underwater & stance flags).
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
}

///|
/// Hotbar slots `0..8` map to playable building blocks per GAME-CONTRACT.md.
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
/// Spawns the player safely above terrain at `(56.5, spawn_y + 0.1, 56.5)`.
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
  }
}

///|
/// Checks whether an AABB `[min_x, max_x] x [min_y, max_y] x [min_z, max_z]`
/// overlaps any solid voxel in `world`.
fn aabb_collides_solid(
  world : @world.World,
  x : Double,
  y : Double,
  z : Double,
) -> Bool {
  let min_bx = @math.floor(x - PLAYER_HALF_W + EPS).to_int()
  let max_bx = @math.floor(x + PLAYER_HALF_W - EPS).to_int()
  let min_by = @math.floor(y + EPS).to_int()
  let max_by = @math.floor(y + PLAYER_HEIGHT - EPS).to_int()
  let min_bz = @math.floor(z - PLAYER_HALF_W + EPS).to_int()
  let max_bz = @math.floor(z + PLAYER_HALF_W - EPS).to_int()
  for by = min_by; by <= max_by; by = by + 1 {
    if by < 0 {
      return true
    }
    for bz = min_bz; bz <= max_bz; bz = bz + 1 {
      for bx = min_bx; bx <= max_bx; bx = bx + 1 {
        if @world.block_is_solid(world.get_block(bx, by, bz)) {
          return true
        }
      }
    }
  }
  false
}

///|
/// Checks whether the player's horizontal footprint has any solid support block at voxel layer `by`.
fn feet_has_solid_at_layer(
  world : @world.World,
  x : Double,
  by : Int,
  z : Double,
) -> Bool {
  if by < 0 {
    return true
  }
  let min_bx = @math.floor(x - PLAYER_HALF_W + EPS).to_int()
  let max_bx = @math.floor(x + PLAYER_HALF_W - EPS).to_int()
  let min_bz = @math.floor(z - PLAYER_HALF_W + EPS).to_int()
  let max_bz = @math.floor(z + PLAYER_HALF_W - EPS).to_int()
  for bz = min_bz; bz <= max_bz; bz = bz + 1 {
    for bx = min_bx; bx <= max_bx; bx = bx + 1 {
      if @world.block_is_solid(world.get_block(bx, by, bz)) {
        return true
      }
    }
  }
  false
}

///|
/// Sneak edge-guard support check: returns `true` if solid ground exists at the current floor
/// level OR 1 block below (preventing walking off drops deeper than 1 block while sneaking).
fn has_safe_drop_support(
  world : @world.World,
  x : Double,
  y : Double,
  z : Double,
) -> Bool {
  let by0 = @math.floor(y - 0.05).to_int()
  let by1 = @math.floor(y - 1.05).to_int()
  feet_has_solid_at_layer(world, x, by0, z) ||
  feet_has_solid_at_layer(world, x, by1, z)
}

///|
/// Checks whether player body (feet/chest) is immersed in water for swimming physics.
fn player_is_in_water(
  world : @world.World,
  x : Double,
  y : Double,
  z : Double,
) -> Bool {
  let bx = @math.floor(x).to_int()
  let bz = @math.floor(z).to_int()
  let feet_y = @math.floor(y + 0.35).to_int()
  let chest_y = @math.floor(y + 1.2).to_int()
  world.get_block(bx, feet_y, bz) == @world.BLOCK_WATER ||
  world.get_block(bx, chest_y, bz) == @world.BLOCK_WATER
}

///|
/// Checks whether the camera eye (`py + PLAYER_EYE_HEIGHT`) is strictly below the lowered
/// water top surface (`wy + 0.88`, or submerged beneath another water block above).
pub fn player_eye_in_water(
  world : @world.World,
  x : Double,
  y : Double,
  z : Double,
) -> Bool {
  let bx = @math.floor(x).to_int()
  let bz = @math.floor(z).to_int()
  let eye_y = y + PLAYER_EYE_HEIGHT
  let wy = @math.floor(eye_y).to_int()
  if world.get_block(bx, wy, bz) != @world.BLOCK_WATER {
    return false
  }
  if world.get_block(bx, wy + 1, bz) == @world.BLOCK_WATER {
    return true
  }
  eye_y < wy.to_double() + 0.88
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
/// Sweeps along X resolving solid voxel collisions, grounded 1-block auto-step, and sneak edge guard.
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
  let target_x = clamp_double(player.x + dx, ARENA_MIN, ARENA_MAX)
  if !aabb_collides_solid(world, target_x, player.y, player.z) {
    if sneak_guard &&
      has_safe_drop_support(world, player.x, player.y, player.z) &&
      !has_safe_drop_support(world, target_x, player.y, player.z) {
      // Slide cleanly up to the exact safe brink without stepping off a drop > 1 block.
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
  // Grounded 1-block auto-step: step up when moving into a single-block ledge with >=2 blocks headroom.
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
    player.x = clamp_double(bx.to_double() - PLAYER_HALF_W - EPS, ARENA_MIN, ARENA_MAX)
  } else {
    let bx = @math.floor(target_x - PLAYER_HALF_W + EPS).to_int()
    player.x = clamp_double((bx + 1).to_double() + PLAYER_HALF_W + EPS, ARENA_MIN, ARENA_MAX)
  }
  player.vx = 0.0
}

///|
/// Sweeps along Z resolving solid voxel collisions, grounded 1-block auto-step, and sneak edge guard.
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
  let target_z = clamp_double(player.z + dz, ARENA_MIN, ARENA_MAX)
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
    player.z = clamp_double(bz.to_double() - PLAYER_HALF_W - EPS, ARENA_MIN, ARENA_MAX)
  } else {
    let bz = @math.floor(target_z - PLAYER_HALF_W + EPS).to_int()
    player.z = clamp_double((bz + 1).to_double() + PLAYER_HALF_W + EPS, ARENA_MIN, ARENA_MAX)
  }
  player.vz = 0.0
}

///|
/// Sweeps along Y resolving floor/ceiling collisions cleanly.
fn move_axis_y(world : @world.World, player : Player, dy : Double) -> Unit {
  if dy == 0.0 {
    // Re-check ground contact when stationary
    player.on_ground = aabb_collides_solid(world, player.x, player.y - 0.02, player.z)
    return
  }
  let max_y = @world.WORLD_H.to_double() - PLAYER_HEIGHT - 0.1
  let target_y = clamp_double(player.y + dy, 0.0, max_y)
  if !aabb_collides_solid(world, player.x, target_y, player.z) {
    player.y = target_y
    player.on_ground = false
    return
  }
  if dy < 0.0 {
    let by = @math.floor(target_y + EPS).to_int()
    let landed_y = if by < 0 { 1.0 } else { (by + 1).to_double() }
    player.y = landed_y
    player.vy = 0.0
    player.on_ground = true
  } else {
    let by = @math.floor(target_y + PLAYER_HEIGHT - EPS).to_int()
    player.y = clamp_double(by.to_double() - PLAYER_HEIGHT - EPS, 1.0, max_y)
    player.vy = 0.0
  }
}

///|
/// Accelerates horizontal velocity `(vx, vz)` smoothly toward `(target_vx, target_vz)` capped by `accel * dt`.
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
/// Applies horizontal exponential friction damping so releasing movement keys glides smoothly.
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
/// Steps player kinematics and per-axis swept AABB collision for timestep `dt`.
/// Supports smooth acceleration/friction, grounded 1-block auto-step, and `input_mask`
/// bit 6 (`64`) = sprint (`1.3x`), bit 7 (`128`) = sneak (`0.45x` + drop > 1 block edge guard).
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
  player.in_water = player_is_in_water(world, player.x, player.y, player.z)
  player.eye_in_water = player_eye_in_water(world, player.x, player.y, player.z)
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
      // Gentle buoyancy damping in water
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

  // Sub-step large displacements so fast falls never tunnel through 1-block floors.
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

  // Arena bounds & bedrock floor invariant safety clamp.
  player.x = clamp_double(player.x, ARENA_MIN, ARENA_MAX)
  player.z = clamp_double(player.z, ARENA_MIN, ARENA_MAX)
  if player.y < 1.0 {
    player.y = 1.0
    if player.vy < 0.0 {
      player.vy = 0.0
    }
    player.on_ground = true
  }
  player.in_water = player_is_in_water(world, player.x, player.y, player.z)
  player.eye_in_water = player_eye_in_water(world, player.x, player.y, player.z)
}
