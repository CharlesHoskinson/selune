///|
test "hotbar_block maps all 9 slots to exact contract block IDs" {
  assert_eq(hotbar_block(0), @world.BLOCK_GRASS)
  assert_eq(hotbar_block(1), @world.BLOCK_DIRT)
  assert_eq(hotbar_block(2), @world.BLOCK_STONE)
  assert_eq(hotbar_block(3), @world.BLOCK_MARBLE)
  assert_eq(hotbar_block(4), @world.BLOCK_WOOD)
  assert_eq(hotbar_block(5), @world.BLOCK_LEAVES)
  assert_eq(hotbar_block(6), @world.BLOCK_GLASS)
  assert_eq(hotbar_block(7), @world.BLOCK_LANTERN)
  assert_eq(hotbar_block(8), @world.BLOCK_TEARS_CRYSTAL)
}

///|
test "player lands cleanly, tracks fall distance, resets in water, and can walk past world edge into void" {
  let w = @world.World::generate(42UL)
  let p = Player::spawn(w)
  let spawn_y = w.spawn_height(56, 56).to_double()

  for _i = 0; _i < 120; _i = _i + 1 {
    step_player(w, p, 0.016, 0.0, 0.0, 0.0, false)
  }
  assert_true(p.on_ground)
  assert_true((p.y - spawn_y).abs() < 0.05)
  assert_true(p.y >= 1.0)

  // Drop 7.4 blocks onto flat platform -> last_landed_fall ~ 7.4
  for dz = -1; dz <= 1; dz = dz + 1 {
    for dx = -1; dx <= 1; dx = dx + 1 {
      let _ = w.set_block(20 + dx, 20, 20 + dz, @world.BLOCK_STONE)
      for y = 21; y <= 35; y = y + 1 {
        let _ = w.set_block(20 + dx, y, 20 + dz, @world.BLOCK_AIR)
      }
    }
  }
  p.x = 20.5
  p.y = 28.4
  p.z = 20.5
  p.vx = 0.0
  p.vy = 0.0
  p.vz = 0.0
  p.on_ground = false
  p.highest_air_y = 28.4
  p.fall_distance = 0.0
  let mut landed_fall = 0.0
  for _i = 0; _i < 120; _i = _i + 1 {
    step_player(w, p, 0.016, 0.0, 0.0, 0.0, false)
    if p.last_landed_fall > 0.0 {
      landed_fall = p.last_landed_fall
    }
  }
  assert_true(p.on_ground)
  assert_true(landed_fall >= 7.3 && landed_fall <= 7.5)

  // Landing in water resets fall distance to 0
  let _ = w.set_block(20, 21, 20, @world.BLOCK_WATER)
  let _ = w.set_block(20, 22, 20, @world.BLOCK_WATER)
  p.x = 20.5
  p.y = 33.0
  p.z = 20.5
  p.vy = 0.0
  p.on_ground = false
  p.highest_air_y = 33.0
  p.fall_distance = 0.0
  let mut water_landed_fall = 0.0
  for _i = 0; _i < 120; _i = _i + 1 {
    step_player(w, p, 0.016, 0.0, 0.0, 0.0, false)
    if p.last_landed_fall > water_landed_fall {
      water_landed_fall = p.last_landed_fall
    }
  }
  assert_eq(water_landed_fall, 0.0)
  assert_eq(p.fall_distance, 0.0)

  // Arena clamp removed: walking past x = -1 lets player fall below y = -16 (SC2-004)
  p.x = -2.0
  p.y = 10.0
  p.z = 56.5
  p.vx = 0.0
  p.vy = 0.0
  p.vz = 0.0
  p.on_ground = false
  for _i = 0; _i < 160; _i = _i + 1 {
    step_player(w, p, 0.02, 0.0, 0.0, 0.0, false)
  }
  assert_true(p.x < 0.0)
  assert_true(p.y < -16.0)
}

///|
test "door collision respects open/closed meta state" {
  let w = @world.World::generate(42UL)
  for z = 28; z <= 34; z = z + 1 {
    for x = 28; x <= 32; x = x + 1 {
      let _ = w.set_block(x, 30, z, @world.BLOCK_STONE)
      for y = 31; y <= 35; y = y + 1 {
        let _ = w.set_block(x, y, z, @world.BLOCK_AIR)
      }
    }
  }
  // Wall across z=31 with a 2-tall door at x=30
  for x = 28; x <= 32; x = x + 1 {
    if x != 30 {
      let _ = w.set_block(x, 31, 31, @world.BLOCK_STONE)
      let _ = w.set_block(x, 32, 31, @world.BLOCK_STONE)
    }
  }
  assert_true(w.place_door(30, 31, 31, 0))

  // Closed door blocks movement along +Z
  let p = Player::spawn(w)
  p.x = 30.5
  p.y = 31.0
  p.z = 29.5
  p.yaw = 0.0
  p.on_ground = true
  for _i = 0; _i < 40; _i = _i + 1 {
    step_player(w, p, 0.016, 1.0, 0.0, 0.0, false)
  }
  assert_true(p.z < 31.0)

  // Open door lets player walk straight through
  assert_true(w.toggle_door(30, 31, 31))
  for _i = 0; _i < 40; _i = _i + 1 {
    step_player(w, p, 0.016, 1.0, 0.0, 0.0, false)
  }
  assert_true(p.z > 32.0)
}

///|
test "Amanatides-Woo 3D DDA hits exact voxel and face-normal placement coord, skipping water" {
  let w = @world.World::generate(99UL)
  for z = 15; z <= 25; z = z + 1 {
    for dy = -1; dy <= 2; dy = dy + 1 {
      let _ = w.set_block(20, 35 + dy, z, @world.BLOCK_AIR)
    }
  }
  let _ = w.set_block(20, 35, 20, @world.BLOCK_WATER)
  let _ = w.set_block(20, 35, 18, @world.BLOCK_MARBLE)

  let hit = raycast_voxel(w, 20.5, 35.5, 22.5, 0.0, 0.0, -1.0, 7.0)
  assert_true(hit.hit)
  assert_eq(hit.bx, 20)
  assert_eq(hit.by, 35)
  assert_eq(hit.bz, 18)
  assert_eq(hit.px, 20)
  assert_eq(hit.py, 35)
  assert_eq(hit.pz, 19)
  assert_eq(hit.block_id, @world.BLOCK_MARBLE)
  assert_true(hit.dist > 3.4 && hit.dist < 3.6)
}

///|
test "eye_in_water stays false in 1-deep shallow pool and turns true when eye dives below 14.88" {
  let w = @world.World::generate(42UL)
  for dz = -1; dz <= 1; dz = dz + 1 {
    for dx = -1; dx <= 1; dx = dx + 1 {
      let _ = w.set_block(25 + dx, 13, 25 + dz, @world.BLOCK_STONE)
      let _ = w.set_block(25 + dx, 14, 25 + dz, @world.BLOCK_WATER)
      for y = 15; y <= 20; y = y + 1 {
        let _ = w.set_block(25 + dx, y, 25 + dz, @world.BLOCK_AIR)
      }
    }
  }
  let p = Player::spawn(w)
  p.x = 25.5
  p.z = 25.5
  p.y = 14.0
  step_player(w, p, 0.0, 0.0, 0.0, 0.0, false)
  assert_true(p.in_water)
  assert_false(p.eye_in_water)
  p.y = 13.40
  step_player(w, p, 0.0, 0.0, 0.0, 0.0, false)
  assert_true(p.in_water)
  assert_false(p.eye_in_water)
  p.y = 13.20
  step_player(w, p, 0.0, 0.0, 0.0, 0.0, false)
  assert_true(p.in_water)
  assert_true(p.eye_in_water)
}

///|
test "P0-1 & P1-7: aabb_collides_world handles extreme/non-finite coords without hanging and has_solid_line_of_sight respects walls and doors" {
  let w = @world.World::generate(42UL)
  let nan = 0.0 / 0.0
  let inf = 1.0 / 0.0
  // Extreme coordinates that previously saturated Int32::max_value and looped forever
  assert_false(aabb_collides_world(w, 1.0e20, 20.0, 56.5, 0.3, 1.8))
  assert_false(aabb_collides_world(w, -1.0e20, 20.0, 56.5, 0.3, 1.8))
  assert_false(aabb_collides_world(w, 56.5, 1.0e20, 56.5, 0.3, 1.8))
  assert_false(aabb_collides_world(w, 56.5, 20.0, 1.0e20, 0.3, 1.8))
  assert_false(aabb_collides_world(w, 2147483647.0, 20.0, 2147483647.0, 0.3, 1.8))
  assert_false(aabb_collides_world(w, nan, 20.0, 56.5, 0.3, 1.8))
  assert_false(aabb_collides_world(w, 56.5, inf, 56.5, 0.3, 1.8))
  assert_false(aabb_collides_world(w, 56.5, 20.0, -inf, 0.3, 1.8))
  assert_false(player_eye_in_water(w, 1.0e20, 20.0, 56.5))
  assert_false(player_eye_in_water(w, nan, 20.0, 56.5))

  // Line-of-sight across open air vs solid stone wall vs open/closed door
  for x in 28..<=34 {
    for z in 28..<=34 {
      let _ = w.set_block(x, 30, z, @world.BLOCK_STONE)
      for y in 31..<=34 {
        let _ = w.set_block(x, y, z, @world.BLOCK_AIR)
      }
    }
  }
  assert_true(has_solid_line_of_sight(w, 30.5, 32.0, 29.5, 30.5, 32.0, 32.5))
  let _ = w.set_block(30, 31, 31, @world.BLOCK_STONE)
  let _ = w.set_block(30, 32, 31, @world.BLOCK_STONE)
  assert_false(has_solid_line_of_sight(w, 30.5, 32.0, 29.5, 30.5, 32.0, 32.5))
  // Replace stone wall with closed door -> blocked; open door -> clear!
  let _ = w.set_block(30, 31, 31, @world.BLOCK_AIR)
  let _ = w.set_block(30, 32, 31, @world.BLOCK_AIR)
  assert_true(w.place_door(30, 31, 31, 0))
  assert_false(has_solid_line_of_sight(w, 30.5, 32.0, 29.5, 30.5, 32.0, 32.5))
  assert_true(w.toggle_door(30, 31, 31))
  assert_true(has_solid_line_of_sight(w, 30.5, 32.0, 29.5, 30.5, 32.0, 32.5))
}

///|
fn build_water_exit_fixture(
  w : @world.World,
  origin_x : Int,
  origin_z : Int,
  bank_top_block_y : Int,
  obstruct_bank : Bool,
  low_ceiling : Bool,
) -> Unit {
  // Carve a 3-wide pool (z = origin_z-1..origin_z+1) with water at x = origin_x..origin_x+1
  // (y = 12..14 water over y = 11 stone floor) and bank at x = origin_x+2..origin_x+7.
  for dz = -1; dz <= 1; dz = dz + 1 {
    let z = origin_z + dz
    for dx = 0; dx <= 7; dx = dx + 1 {
      let x = origin_x + dx
      for y = 11; y <= 22; y = y + 1 {
        let _ = w.set_block(x, y, z, @world.BLOCK_AIR)
      }
      let _ = w.set_block(x, 11, z, @world.BLOCK_STONE)
      if dx <= 1 {
        for y = 12; y <= @world.WATER_LEVEL; y = y + 1 {
          let _ = w.set_block(x, y, z, @world.BLOCK_WATER)
        }
      } else {
        for y = 12; y <= bank_top_block_y; y = y + 1 {
          let _ = w.set_block(x, y, z, @world.BLOCK_SAND)
        }
        if obstruct_bank && dx == 2 {
          // Place a solid wall block atop the bank edge so no legal exit exists
          let _ = w.set_block(x, bank_top_block_y + 1, z, @world.BLOCK_STONE)
          let _ = w.set_block(x, bank_top_block_y + 2, z, @world.BLOCK_STONE)
        }
      }
      if low_ceiling && dx <= 2 {
        // Low overhang only 1 block above bank top (insufficient for 1.7-tall player)
        let _ = w.set_block(x, bank_top_block_y + 2, z, @world.BLOCK_STONE)
      }
    }
  }
}

///|
test "SC2-NAV-013: continuous swim+jump exits clear h=14 and h=15 banks cleanly via water_exit_clearance" {
  let w = @world.World::generate(42UL)

  // Case 1: Clear h=14 bank (top surface at y = 15.0)
  build_water_exit_fixture(w, 20, 20, 14, false, false)
  let p14 = Player::spawn(w)
  p14.x = 21.4
  p14.y = 13.8
  p14.z = 20.5
  p14.yaw = @math.PI * 0.5 // +X forward (sin(pi/2)=1, cos(pi/2)=0)
  p14.vx = 0.0
  p14.vy = 0.0
  p14.vz = 0.0
  p14.on_ground = false
  for _i = 0; _i < 90; _i = _i + 1 {
    step_player(w, p14, 0.016, 1.0, 0.0, 0.0, true)
    if p14.x > 22.5 {
      break
    }
  }
  // Release jump and settle on top of the h=14 bank
  for _i = 0; _i < 60; _i = _i + 1 {
    step_player(w, p14, 0.016, 0.0, 0.0, 0.0, false)
  }
  assert_true(p14.x > 22.2 && p14.x < 27.5)
  assert_true(p14.y >= 14.99 && p14.y <= 15.05)
  assert_true(p14.on_ground)
  assert_false(p14.in_water)

  // Case 2: Clear h=15 bank (top surface at y = 16.0), starting from pool
  build_water_exit_fixture(w, 20, 30, 15, false, false)
  let p15 = Player::spawn(w)
  p15.x = 21.4
  p15.y = 13.8
  p15.z = 30.5
  p15.yaw = @math.PI * 0.5 // +X forward
  p15.vx = 0.0
  p15.vy = 0.0
  p15.vz = 0.0
  p15.on_ground = false
  for _i = 0; _i < 120; _i = _i + 1 {
    step_player(w, p15, 0.016, 1.0, 0.0, 0.0, true)
    if p15.x > 22.5 {
      break
    }
  }
  for _i = 0; _i < 60; _i = _i + 1 {
    step_player(w, p15, 0.016, 0.0, 0.0, 0.0, false)
  }
  assert_true(p15.x > 22.2 && p15.x < 27.5)
  assert_true(p15.y >= 15.99 && p15.y <= 16.05)
  assert_true(p15.on_ground)
  assert_false(p15.in_water)

  // Case 3: Direct bank-trap regression starting at y=14.95 pressed against h=15 bank
  p15.x = 21.69
  p15.y = 14.95
  p15.z = 30.5
  p15.vx = 0.0
  p15.vy = 0.0
  p15.vz = 0.0
  p15.on_ground = false
  for _i = 0; _i < 90; _i = _i + 1 {
    step_player(w, p15, 0.016, 1.0, 0.0, 0.0, true)
    if p15.x > 22.5 {
      break
    }
  }
  for _i = 0; _i < 60; _i = _i + 1 {
    step_player(w, p15, 0.016, 0.0, 0.0, 0.0, false)
  }
  assert_true(p15.x > 22.2 && p15.x < 27.5)
  assert_true(p15.y >= 15.99 && p15.y <= 16.05)
  assert_true(p15.on_ground)
  assert_false(p15.in_water)
}

///|
test "SC2-NAV-013: obstructed banks and low-headroom ceilings keep collision intact and block water exit" {
  let w = @world.World::generate(42UL)

  // Obstructed h=15 bank (wall on bank edge -> wall_blocked = true)
  build_water_exit_fixture(w, 30, 20, 15, true, false)
  let p_wall = Player::spawn(w)
  p_wall.x = 31.4
  p_wall.y = 13.8
  p_wall.z = 20.5
  p_wall.yaw = @math.PI * 0.5 // +X forward
  p_wall.vx = 0.0
  p_wall.vy = 0.0
  p_wall.vz = 0.0
  p_wall.on_ground = false
  for _i = 0; _i < 120; _i = _i + 1 {
    step_player(w, p_wall, 0.016, 1.0, 0.0, 0.0, true)
  }
  assert_true(p_wall.x < 32.0 - PLAYER_HALF_W + 0.01)
  assert_true(p_wall.y < 15.5)

  // Low-headroom ceiling over h=14 bank (headroom_clear = false)
  build_water_exit_fixture(w, 30, 30, 14, false, true)
  let p_ceil = Player::spawn(w)
  p_ceil.x = 31.4
  p_ceil.y = 13.8
  p_ceil.z = 30.5
  p_ceil.yaw = @math.PI * 0.5 // +X forward
  p_ceil.vx = 0.0
  p_ceil.vy = 0.0
  p_ceil.vz = 0.0
  p_ceil.on_ground = false
  for _i = 0; _i < 120; _i = _i + 1 {
    step_player(w, p_ceil, 0.016, 1.0, 0.0, 0.0, true)
  }
  assert_true(p_ceil.x < 32.0 - PLAYER_HALF_W + 0.01)
  assert_true(p_ceil.y + PLAYER_HEIGHT <= 16.01)
}
