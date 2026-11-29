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
