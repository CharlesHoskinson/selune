///|
/// Held-out black-box acceptance suite for SC2-001 through SC2-004:
/// Survival vs Creative rules, bounded health/hunger/regen/starvation,
/// oxygen/drowning/fall damage/water reset, and void/death drops/Shrine respawn.

///|
fn count_drops_total(drops : Array[@surv.ItemDrop]) -> Int {
  let mut total = 0
  for d in drops {
    total += d.count
  }
  total
}

///|
fn step_vitals_ms(
  vitals : @surv.Vitals,
  total_ms : Int,
  step_ms : Int,
  mode : @surv.GameMode,
  diff : @surv.Difficulty,
  player : @physics.Player,
  inv : @surv.Inventory,
  is_active? : Bool = false,
) -> (Bool, Array[@surv.ItemDrop]) {
  let mut elapsed = 0
  let mut died = false
  let all_drops : Array[@surv.ItemDrop] = []
  while elapsed < total_ms {
    let dt = if total_ms - elapsed < step_ms {
      total_ms - elapsed
    } else {
      step_ms
    }
    let (d, drops) = vitals.step(dt, mode, diff, player, inv, is_active~)
    if d {
      died = true
    }
    for item in drops {
      all_drops.push(item)
    }
    elapsed += dt
  }
  (died, all_drops)
}

///|
test "sc2_001_game_mode_rule_table_and_serialization" {
  // Survival rule table
  assert_true(@surv.mode_takes_damage(Survival))
  assert_true(@surv.mode_drains_hunger(Survival))
  assert_true(@surv.mode_drops_blocks(Survival))
  assert_true(@surv.mode_consumes_placed(Survival))
  assert_false(@surv.mode_allows_flight(Survival))
  assert_false(@surv.mode_instant_break(Survival))
  assert_eq(@surv.mode_void_death_y(Survival), -16.0)
  // Creative rule table
  assert_false(@surv.mode_takes_damage(Creative))
  assert_false(@surv.mode_drains_hunger(Creative))
  assert_false(@surv.mode_drops_blocks(Creative))
  assert_false(@surv.mode_consumes_placed(Creative))
  assert_true(@surv.mode_allows_flight(Creative))
  assert_true(@surv.mode_instant_break(Creative))
  assert_eq(@surv.mode_void_death_y(Creative), -64.0)
  // Enum round-trip
  assert_eq(@surv.GameMode::from_int(0), Survival)
  assert_eq(@surv.GameMode::from_int(1), Creative)
  assert_eq(@surv.GameMode::Survival.to_int(), 0)
  assert_eq(@surv.GameMode::Creative.to_int(), 1)
  assert_eq(
    @surv.GameMode::from_name(@surv.GameMode::Survival.to_name()),
    Some(Survival),
  )
  assert_eq(
    @surv.GameMode::from_name(@surv.GameMode::Creative.to_name()),
    Some(Creative),
  )
  // Difficulty rule table
  assert_eq(@surv.Difficulty::from_int(0), Moonmeadow)
  assert_eq(@surv.Difficulty::from_int(1), Astral)
  assert_eq(@surv.difficulty_starvation_floor(Moonmeadow), 1)
  assert_eq(@surv.difficulty_starvation_floor(Astral), 0)
  assert_eq(
    @surv.Difficulty::from_name(@surv.Difficulty::Moonmeadow.to_name()),
    Some(Moonmeadow),
  )
  assert_eq(
    @surv.Difficulty::from_name(@surv.Difficulty::Astral.to_name()),
    Some(Astral),
  )
}

///|
test "sc2_001_survival_consumes_items_applies_fall_damage_and_disables_flight" {
  let w = @world.World::generate(42UL)
  let player = @physics.Player::spawn(w)
  let vitals = @surv.Vitals::new()
  let inv = @surv.Inventory::new()
  inv.set_slot(0, Stack(Stone, 10, 0))
  // Placing 1 Stone consumes from slot 0 in Survival
  assert_true(@surv.mode_consumes_placed(Survival))
  assert_true(inv.consume_one(0))
  assert_eq(inv.get_slot(0), Stack(Stone, 9, 0))
  // Flight starts off and is disallowed by Survival mode rules
  assert_false(player.flying)
  assert_false(@surv.mode_allows_flight(Survival))
  player.last_landed_fall = 6.0
  let (took_dmg, _) = vitals.step(50, Survival, Moonmeadow, player, inv)
  assert_true(took_dmg)
  assert_false(vitals.dead)
  assert_false(player.flying)
  assert_eq(vitals.health, 17)
}

///|
test "sc2_001_creative_ignores_damage_keeps_hunger_20_deep_void_and_instant_break" {
  let w = @world.World::generate(42UL)
  let player = @physics.Player::spawn(w)
  let vitals = @surv.Vitals::new()
  let inv = @surv.Inventory::new_creative()
  // 20-block fall ignored in Creative
  player.last_landed_fall = 20.0
  let (died1, _) = vitals.step(50, Creative, Astral, player, inv, is_active=true)
  assert_false(died1)
  assert_eq(vitals.health, 20)
  assert_eq(vitals.hunger, 20)
  // Direct damage ignored in Creative unless bypass_creative
  assert_false(vitals.damage(10, "mob", Creative))
  assert_eq(vitals.health, 20)
  // Active play for 80 seconds keeps hunger fixed at 20
  let (died2, _) = step_vitals_ms(
    vitals,
    80000,
    500,
    Creative,
    Astral,
    player,
    inv,
    is_active=true,
  )
  assert_false(died2)
  assert_eq(vitals.hunger, 20)
  // Above y = -64 (e.g. y = -20) does NOT kill in Creative
  player.y = -20.0
  let (died3, _) = vitals.step(50, Creative, Astral, player, inv)
  assert_false(died3)
  assert_false(vitals.dead)
  // Below y = -64 kills even in Creative
  player.y = -65.0
  let (died4, _) = vitals.step(50, Creative, Astral, player, inv)
  assert_true(died4 || vitals.dead)
  // Instant break in Creative drops nothing and sets block to AIR in one tick
  let bx = 56
  let by = 28
  let bz = 58
  assert_true(w.set_block(bx, by, bz, @world.BLOCK_STONE))
  let bp = @surv.BreakProgress::new()
  let hit : @physics.RayHit = {
    hit: true,
    bx,
    by,
    bz,
    px: bx,
    py: by + 1,
    pz: bz,
    block_id: @world.BLOCK_STONE,
    dist: 2.0,
  }
  let rng = @world.Xorshift64::new(7UL)
  let (broken, drops) = @surv.step_mining(
    bp,
    w,
    inv,
    0,
    Creative,
    true,
    hit,
    50,
    rng,
  )
  assert_eq(broken, @world.BLOCK_STONE)
  assert_eq(w.get_block(bx, by, bz), @world.BLOCK_AIR)
  assert_eq(drops.length(), 0)
}

///|
test "sc2_002_kernel_and_vitals_bounds_damage_and_eating" {
  // Verified kernel arithmetic bounds
  assert_eq(@kernel.clamp_vital(-50), 0)
  assert_eq(@kernel.clamp_vital(-1), 0)
  assert_eq(@kernel.clamp_vital(0), 0)
  assert_eq(@kernel.clamp_vital(13), 13)
  assert_eq(@kernel.clamp_vital(20), 20)
  assert_eq(@kernel.clamp_vital(99), 20)
  assert_eq(@kernel.apply_damage(3, 4), 0)
  assert_eq(@kernel.apply_damage(20, 7), 13)
  assert_eq(@kernel.apply_food(17, 6), 20)
  assert_eq(@kernel.apply_food(10, 5), 15)
  // Food values per spec
  assert_eq(@surv.ItemId::GlowMutton.food_value(), 6)
  assert_eq(@surv.ItemId::Moonberry.food_value(), 2)
  assert_eq(@surv.ItemId::BakedStarroot.food_value(), 5)
  assert_eq(@surv.ItemId::Stone.food_value(), 0)
  // Damage never drives health below 0 and enters death state
  let v = @surv.Vitals::new()
  v.health = 3
  assert_true(v.damage(4, "shadow_stalker", Survival))
  assert_eq(v.health, 0)
  assert_true(v.dead)
  // Eating clamps hunger at 20
  let v2 = @surv.Vitals::new()
  v2.hunger = 17
  assert_true(v2.eat(GlowMutton))
  assert_eq(v2.hunger, 20)
  // Eating non-food is refused
  v2.hunger = 10
  assert_false(v2.eat(Stone))
  assert_eq(v2.hunger, 10)
  assert_true(v2.eat(Moonberry))
  assert_eq(v2.hunger, 12)
  assert_true(v2.eat(BakedStarroot))
  assert_eq(v2.hunger, 17)
}

///|
test "sc2_002_hunger_drain_sprint_double_regen_and_starvation" {
  let w = @world.World::generate(42UL)
  let inv = @surv.Inventory::new()
  // Hunger drains by 1 every 40s of activity
  let p1 = @physics.Player::spawn(w)
  let v1 = @surv.Vitals::new()
  let _ = step_vitals_ms(
    v1,
    @surv.HUNGER_DRAIN_MS,
    100,
    Survival,
    Moonmeadow,
    p1,
    inv,
    is_active=true,
  )
  assert_eq(v1.hunger, 19)
  // Sprinting doubles hunger drain rate (20s -> -1)
  let p2 = @physics.Player::spawn(w)
  p2.sprinting = true
  let v2 = @surv.Vitals::new()
  let _ = step_vitals_ms(
    v2,
    @surv.HUNGER_DRAIN_MS / 2,
    100,
    Survival,
    Moonmeadow,
    p2,
    inv,
    is_active=true,
  )
  assert_eq(v2.hunger, 19)
  // Regeneration: 1 health per 4s when hunger >= 18
  let p3 = @physics.Player::spawn(w)
  let v3 = @surv.Vitals::new()
  v3.health = 15
  v3.hunger = 18
  let _ = step_vitals_ms(
    v3,
    @surv.REGEN_INTERVAL_MS,
    100,
    Survival,
    Moonmeadow,
    p3,
    inv,
  )
  assert_eq(v3.health, 16)
  // No regen when hunger < 18
  v3.hunger = 17
  let _ = step_vitals_ms(
    v3,
    @surv.REGEN_INTERVAL_MS * 2,
    100,
    Survival,
    Moonmeadow,
    p3,
    inv,
  )
  assert_eq(v3.health, 16)
  // Starvation stops at 1 health in Moonmeadow difficulty (hunger 0, health 3, 12s)
  let p4 = @physics.Player::spawn(w)
  let v4 = @surv.Vitals::new()
  v4.hunger = 0
  v4.health = 3
  let (took_mm, _) = step_vitals_ms(
    v4,
    12000,
    100,
    Survival,
    Moonmeadow,
    p4,
    inv,
  )
  assert_true(took_mm)
  assert_false(v4.dead)
  assert_eq(v4.health, 1)
  assert_eq(v4.hunger, 0)
  // Even after 12 more seconds in Moonmeadow, health stays at 1 and takes no further damage
  let (took_mm2, _) = step_vitals_ms(
    v4,
    12000,
    100,
    Survival,
    Moonmeadow,
    p4,
    inv,
  )
  assert_false(took_mm2)
  assert_false(v4.dead)
  assert_eq(v4.health, 1)
  // Starvation reaches 0 and kills in Astral difficulty
  let p5 = @physics.Player::spawn(w)
  let v5 = @surv.Vitals::new()
  v5.hunger = 0
  v5.health = 3
  let (died_as, _) = step_vitals_ms(
    v5,
    12000,
    100,
    Survival,
    Astral,
    p5,
    inv,
  )
  assert_true(died_as || v5.dead)
  assert_eq(v5.health, 0)
}

///|
test "sc2_003_oxygen_drain_drowning_and_air_refill" {
  let w = @world.World::generate(42UL)
  let player = @physics.Player::spawn(w)
  let inv = @surv.Inventory::new()
  let vitals = @surv.Vitals::new()
  assert_eq(vitals.oxygen, @surv.MAX_OXYGEN)
  // Eye voxel in water for 10s drains all 10 bubbles without losing health yet
  player.eye_in_water = true
  let _ = step_vitals_ms(vitals, 10000, 100, Survival, Moonmeadow, player, inv)
  assert_eq(vitals.oxygen, 0)
  assert_eq(vitals.health, 20)
  // 3 more seconds underwater (total 13s) applies 2 damage/s -> health 14
  let _ = step_vitals_ms(vitals, 3000, 100, Survival, Moonmeadow, player, inv)
  assert_eq(vitals.oxygen, 0)
  assert_eq(vitals.health, 14)
  // Emerging into air refills oxygen at 5 bubbles per second
  player.eye_in_water = false
  let _ = step_vitals_ms(vitals, 1000, 100, Survival, Moonmeadow, player, inv)
  assert_eq(vitals.oxygen, 5)
  let _ = step_vitals_ms(vitals, 2000, 100, Survival, Moonmeadow, player, inv)
  assert_eq(vitals.oxygen, 10)
}

///|
test "sc2_003_fall_damage_formula_and_water_reset" {
  let w = @world.World::generate(42UL)
  let inv = @surv.Inventory::new()
  // Fall of 7.4 blocks -> max(0, floor(7.4) - 3) = 4 damage
  let p = @physics.Player::spawn(w)
  let v = @surv.Vitals::new()
  p.last_landed_fall = 7.4
  let _ = v.step(50, Survival, Moonmeadow, p, inv)
  assert_eq(v.health, 16)
  // Fall of 3.9 blocks -> floor(3.9) - 3 = 0 damage
  p.last_landed_fall = 3.9
  let _ = v.step(50, Survival, Moonmeadow, p, inv)
  assert_eq(v.health, 16)
  // Real physics: falling 12 blocks into a water pool resets fall distance to 0
  let px = 30
  let pz = 30
  // Clear a 3x3 vertical shaft from y=10..42 and put stone floor at y=10, water at y=11..13
  for dx in -1..<=1 {
    for dz in -1..<=1 {
      let _ = w.set_block(px + dx, 10, pz + dz, @world.BLOCK_STONE)
      for y in 11..<=13 {
        let _ = w.set_block(px + dx, y, pz + dz, @world.BLOCK_WATER)
      }
      for y in 14..<=42 {
        let _ = w.set_block(px + dx, y, pz + dz, @world.BLOCK_AIR)
      }
    }
  }
  let p_water = @physics.Player::spawn(w)
  p_water.x = px.to_double() + 0.5
  p_water.y = 26.0
  p_water.z = pz.to_double() + 0.5
  p_water.vx = 0.0
  p_water.vy = 0.0
  p_water.vz = 0.0
  p_water.on_ground = false
  p_water.in_water = false
  p_water.highest_air_y = 26.0
  p_water.fall_distance = 0.0
  p_water.last_landed_fall = 0.0
  let v_water = @surv.Vitals::new()
  let mut entered_water = false
  for _ in 0..<80 {
    @physics.step_player(w, p_water, 0.05, 0.0, 0.0, 0.0, false)
    let _ = v_water.step(50, Survival, Moonmeadow, p_water, inv)
    if p_water.in_water {
      entered_water = true
      assert_eq(p_water.fall_distance, 0.0)
      break
    }
  }
  assert_true(entered_water)
  assert_eq(v_water.health, 20)
  // Check eye_in_water detection matches water voxel
  assert_true(
    @physics.player_eye_in_water(
      w,
      px.to_double() + 0.5,
      11.0,
      pz.to_double() + 0.5,
    ),
  )
}

///|
test "sc2_004_death_conserves_items_and_void_respawns_at_shrine" {
  let w = @world.World::generate(42UL)
  let player = @physics.Player::spawn(w)
  player.x = 40.5
  player.y = 20.0
  player.z = 44.5
  let inv = @surv.Inventory::new()
  // 5 non-empty slots across hotbar and backpack totaling 140 items
  inv.set_slot(0, Stack(Stone, 64, 0))
  inv.set_slot(3, Stack(Wood, 32, 0))
  inv.set_slot(8, Stack(StonePickaxe, 1, 120))
  inv.set_slot(12, Stack(Coal, 20, 0))
  inv.set_slot(35, Stack(Cobblestone, 23, 0))
  let vitals = @surv.Vitals::new()
  vitals.health = 5
  // Lethal fall damage triggers death and emits all 5 slots (140 items) at death pos
  player.last_landed_fall = 10.0
  let (died, drops) = vitals.step(50, Survival, Moonmeadow, player, inv)
  assert_true(died)
  assert_true(vitals.dead)
  assert_eq(drops.length(), 5)
  assert_eq(count_drops_total(drops), 140)
  // Inventory is completely empty after death
  for i in 0..<@surv.INVENTORY_SLOTS {
    assert_eq(inv.get_slot(i), Empty)
  }
  // Drops carry the death position (waist height y + 0.5 above feet)
  for d in drops {
    assert_eq(d.x, 40.5)
    assert_true(d.y >= 20.0 && d.y <= 21.0)
    assert_eq(d.z, 44.5)
  }
  // Respawn places player at Moonstone Shrine with 20 health, 20 hunger, 10 oxygen
  vitals.hunger = 4
  vitals.oxygen = 2
  vitals.respawn(player, w)
  assert_false(vitals.dead)
  assert_eq(vitals.health, 20)
  assert_eq(vitals.hunger, 20)
  assert_eq(vitals.oxygen, 10)
  assert_eq(player.x, 56.5)
  assert_eq(player.z, 56.5)
  let expected_y = w.spawn_height(56, 56).to_double() + 0.1
  assert_true((player.y - expected_y).abs() < 0.01)
  // World edge has no invisible wall (can walk beyond x = 112.0)
  player.x = 110.5
  player.y = 40.0
  player.z = 56.5
  // Pick yaw that points along +X using look_direction
  let pos_yaw = 1.5707963267948966
  let (lx_p, _, _) = @physics.look_direction(pos_yaw, 0.0)
  player.yaw = if lx_p > 0.5 { pos_yaw } else { -pos_yaw }
  player.flying = true
  for _ in 0..<30 {
    @physics.step_player(w, player, 0.05, 1.0, 0.0, 0.0, false)
  }
  if !(player.x > 112.0) {
    fail("diag edge walk: x=\{player.x} z=\{player.z} lx_p=\{lx_p}")
  }
  // Falling below y = -16 in Survival kills the player and drops carried items
  let inv2 = @surv.Inventory::new()
  inv2.set_slot(0, Stack(Planks, 16, 0))
  player.flying = false
  player.y = -17.0
  let (void_died, void_drops) = vitals.step(
    50,
    Survival,
    Moonmeadow,
    player,
    inv2,
  )
  assert_true(void_died)
  assert_true(vitals.dead)
  assert_true(vitals.death_cause.length() > 0)
  assert_eq(count_drops_total(void_drops), 16)
  vitals.respawn(player, w)
  assert_false(vitals.dead)
  assert_eq(vitals.health, 20)
  assert_eq(vitals.hunger, 20)
  assert_eq(vitals.oxygen, 10)
  assert_eq(player.x, 56.5)
  assert_eq(player.z, 56.5)
}
