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
test "player lands cleanly on terrain and never falls through floor or bedrock" {
  let w = @world.World::generate(42UL)
  let p = Player::spawn(w)
  let spawn_y = w.spawn_height(56, 56).to_double()

  // Simulate 120 frames (~2 seconds) of free-fall gravity
  for _i = 0; _i < 120; _i = _i + 1 {
    step_player(w, p, 0.016, 0.0, 0.0, 0.0, false)
  }
  assert_true(p.on_ground)
  assert_true((p.y - spawn_y).abs() < 0.05)
  assert_true(p.y >= 1.0)

  // Verify jumping lifts the player off the ground cleanly
  step_player(w, p, 0.016, 0.0, 0.0, 0.0, true)
  assert_false(p.on_ground)
  assert_true(p.vy > 0.0)

  // Verify player cannot fall through bedrock even if dropped from high altitude above empty column
  for y = 1; y < @world.WORLD_H; y = y + 1 {
    let _ = w.set_block(10, y, 10, @world.BLOCK_AIR)
  }
  p.x = 10.5
  p.z = 10.5
  p.y = 40.0
  p.vy = -30.0
  p.flying = false
  for _i = 0; _i < 180; _i = _i + 1 {
    step_player(w, p, 0.02, 0.0, 0.0, 0.0, false)
  }
  assert_true(p.y >= 1.0 && p.y <= 1.05)
  assert_true(p.on_ground)
}

///|
test "Amanatides-Woo 3D DDA hits exact voxel and face-normal placement coord, skipping water" {
  let w = @world.World::generate(99UL)
  // Clear a horizontal corridor along -Z at (20, 35, 15..25)
  for z = 15; z <= 25; z = z + 1 {
    for dy = -1; dy <= 2; dy = dy + 1 {
      let _ = w.set_block(20, 35 + dy, z, @world.BLOCK_AIR)
    }
  }
  // Place water along the ray path (must be skipped!) and MARBLE target at z = 18
  let _ = w.set_block(20, 35, 20, @world.BLOCK_WATER)
  let _ = w.set_block(20, 35, 18, @world.BLOCK_MARBLE)

  let hit = raycast_voxel(w, 20.5, 35.5, 22.5, 0.0, 0.0, -1.0, 7.0)
  assert_true(hit.hit)
  assert_eq(hit.bx, 20)
  assert_eq(hit.by, 35)
  assert_eq(hit.bz, 18)
  // Entry face is +Z face, so adjacent placement coord MUST be z = 19!
  assert_eq(hit.px, 20)
  assert_eq(hit.py, 35)
  assert_eq(hit.pz, 19)
  assert_eq(hit.block_id, @world.BLOCK_MARBLE)
  assert_true(hit.dist > 3.4 && hit.dist < 3.6)
}

///|
test "break_target and place_target update world and strictly block self-overlap placement" {
  let w = @world.World::generate(123UL)
  // Build a controlled stone platform at y = 30 around (30, 30, 30)
  for dz = -3; dz <= 3; dz = dz + 1 {
    for dx = -3; dx <= 3; dx = dx + 1 {
      let _ = w.set_block(30 + dx, 30, 30 + dz, @world.BLOCK_STONE)
      for y = 31; y <= 36; y = y + 1 {
        let _ = w.set_block(30 + dx, y, 30 + dz, @world.BLOCK_AIR)
      }
    }
  }
  // Place target pillar block at (30, 32, 33) directly in front of player looking along +Z (yaw=0, pitch=0)
  let _ = w.set_block(30, 32, 33, @world.BLOCK_MARBLE)

  let p = Player::spawn(w)
  p.x = 30.5
  p.y = 31.0
  p.z = 30.5
  p.yaw = 0.0
  p.pitch = 0.0
  p.selected_slot = 7 // BLOCK_LANTERN

  // 1. Place adjacent to (30, 32, 33) -> lands at (30, 32, 32)
  let placed = place_target(w, p)
  assert_eq(placed, @world.BLOCK_LANTERN)
  assert_eq(w.get_block(30, 32, 32), @world.BLOCK_LANTERN)
  assert_eq(p.blocks_placed, 1)

  // 2. Break newly placed lantern at (30, 32, 32)
  let broken = break_target(w, p)
  assert_eq(broken, @world.BLOCK_LANTERN)
  assert_eq(w.get_block(30, 32, 32), @world.BLOCK_AIR)
  assert_eq(p.blocks_broken, 1)

  // 3. Self-overlap block: stand directly on (30, 30, 30) and look straight down (-Y)
  // Target is floor (30, 30, 30), placement coord is (30, 31, 30) which overlaps player's feet!
  p.pitch = -1.55
  let blocked = place_target(w, p)
  assert_eq(blocked, 0)
  assert_eq(w.get_block(30, 31, 30), @world.BLOCK_AIR)
}

///|
test "eye_in_water stays false in 1-deep shallow pool (feet wet, eye above 14.88) and turns true when eye dives below 14.88" {
  let w = @world.World::generate(42UL)
  // Build a controlled pool at x=25, z=25: floor at y=13 (STONE), water at y=14, air above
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
  // 1. Standing on floor y=14.0 inside 1-deep water -> feet in water, eye at 15.52 -> NOT eye_in_water
  p.y = 14.0
  step_player(w, p, 0.0, 0.0, 0.0, 0.0, false)
  assert_true(p.in_water)
  assert_false(p.eye_in_water)

  // 2. Swimming with eye just above lowered water surface (14.92 > 14.88) -> NOT eye_in_water
  p.y = 13.40
  step_player(w, p, 0.0, 0.0, 0.0, 0.0, false)
  assert_true(p.in_water)
  assert_false(p.eye_in_water)

  // 3. Eye submerged strictly below 14.88 (eyeY = 14.72 < 14.88) -> eye_in_water TRUE
  p.y = 13.20
  step_player(w, p, 0.0, 0.0, 0.0, 0.0, false)
  assert_true(p.in_water)
  assert_true(p.eye_in_water)
}

///|
test "movement feel: smooth glide on W release, 1-block auto-step with 2-block headroom, sprint speed, and sneak edge guard" {
  let w = @world.World::generate(42UL)
  // Build a flat marble test runway at y=30 across x=20..40, z=20..36 with clear sky above
  for z = 18; z <= 38; z = z + 1 {
    for x = 18; x <= 42; x = x + 1 {
      for y = 26; y <= 38; y = y + 1 {
        let _ = w.set_block(x, y, z, @world.BLOCK_AIR)
      }
    }
  }
  for z = 20; z <= 35; z = z + 1 {
    for x = 20; x <= 38; x = x + 1 {
      let _ = w.set_block(x, 30, z, @world.BLOCK_MARBLE)
    }
  }

  // 1. Glide test: accelerate forward along +Z, then release W and measure stopping glide (~0.3..0.6 blocks)
  let p = Player::spawn(w)
  p.x = 24.5
  p.y = 31.0
  p.z = 21.5
  p.yaw = 0.0
  p.on_ground = true
  for _i = 0; _i < 25; _i = _i + 1 {
    step_player(w, p, 0.016, 1.0, 0.0, 0.0, false)
  }
  let release_z = p.z
  assert_true(p.vz > 5.0)
  for _i = 0; _i < 40; _i = _i + 1 {
    step_player(w, p, 0.016, 0.0, 0.0, 0.0, false)
  }
  let glide = p.z - release_z
  assert_true(glide > 0.25 && glide < 0.70)
  assert_eq(p.vz, 0.0)

  // 2. Grounded 1-block auto-step onto ledge at z=29 (block at y=31, 2+ blocks headroom above)
  for x = 22; x <= 26; x = x + 1 {
    let _ = w.set_block(x, 31, 29, @world.BLOCK_MARBLE)
    let _ = w.set_block(x, 31, 30, @world.BLOCK_MARBLE)
  }
  p.x = 24.5
  p.y = 31.0
  p.z = 27.5
  p.vx = 0.0
  p.vz = 0.0
  p.on_ground = true
  for _i = 0; _i < 35; _i = _i + 1 {
    step_player(w, p, 0.016, 1.0, 0.0, 0.0, false)
  }
  assert_true(p.y >= 31.99 && p.y <= 32.02)
  assert_true(p.z > 29.0)

  // 2b. Auto-step MUST be blocked if ceiling leaves only 1 block of headroom (ceiling at y=33)
  for x = 28; x <= 32; x = x + 1 {
    let _ = w.set_block(x, 31, 29, @world.BLOCK_MARBLE)
    let _ = w.set_block(x, 33, 29, @world.BLOCK_MARBLE)
  }
  p.x = 30.5
  p.y = 31.0
  p.z = 27.5
  p.vx = 0.0
  p.vz = 0.0
  p.on_ground = true
  for _i = 0; _i < 35; _i = _i + 1 {
    step_player(w, p, 0.016, 1.0, 0.0, 0.0, false)
  }
  assert_true(p.y < 31.1)
  assert_true(p.z < 29.0)

  // 3. Sprint (bit 6 = 64) vs Walk vs Sneak (bit 7 = 128) speed ordering
  let p_walk = Player::spawn(w)
  let p_sprint = Player::spawn(w)
  let p_sneak = Player::spawn(w)
  p_walk.x = 21.5
  p_walk.y = 31.0
  p_walk.z = 21.5
  p_walk.yaw = 0.0
  p_walk.on_ground = true
  p_sprint.x = 21.5
  p_sprint.y = 31.0
  p_sprint.z = 21.5
  p_sprint.yaw = 0.0
  p_sprint.on_ground = true
  p_sneak.x = 21.5
  p_sneak.y = 31.0
  p_sneak.z = 21.5
  p_sneak.yaw = 0.0
  p_sneak.on_ground = true
  for _i = 0; _i < 30; _i = _i + 1 {
    step_player(w, p_walk, 0.016, 1.0, 0.0, 0.0, false)
    step_player(w, p_sprint, 0.016, 1.0, 0.0, 0.0, false, input_mask=INPUT_SPRINT)
    step_player(w, p_sneak, 0.016, 1.0, 0.0, 0.0, false, input_mask=INPUT_SNEAK)
  }
  assert_true(p_sprint.z > p_walk.z + 0.5)
  assert_true(p_sneak.z < p_walk.z - 0.8)
  assert_true(p_sprint.sprinting)
  assert_true(p_sneak.sneaking)

  // 4. Sneak edge guard prevents walking off cliff at z = 35 (drop > 4 blocks into air)
  p_sneak.x = 34.5
  p_sneak.y = 31.0
  p_sneak.z = 34.5
  p_sneak.vx = 0.0
  p_sneak.vz = 0.0
  p_sneak.on_ground = true
  for _i = 0; _i < 80; _i = _i + 1 {
    step_player(w, p_sneak, 0.016, 1.0, 0.0, 0.0, false, input_mask=INPUT_SNEAK)
  }
  assert_true(p_sneak.on_ground)
  assert_true((p_sneak.y - 31.0).abs() < 0.05)
  assert_true(p_sneak.z <= 36.35)
}
