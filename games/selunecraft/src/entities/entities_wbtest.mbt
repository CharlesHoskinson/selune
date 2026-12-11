///|
test "SC2-012: hostile spawn light threshold (< 8), melee damage, knockback, 500ms invuln, loot & slime split" {
  let w = @world.World::generate(42UL)
  // Clear a dark flat arena at y = 30
  for z in 20..<=40 {
    for x in 20..<=40 {
      let _ = w.set_block(x, 30, z, @world.BLOCK_GRASS)
      for y in 31..<=35 {
        let _ = w.set_block(x, y, z, @world.BLOCK_AIR)
      }
    }
  }
  // Place Torch at (25, 31, 30) -> block light 14 at x=25, 8 at x=31, 7 at x=32!
  let _ = w.set_block(25, 31, 30, @world.BLOCK_TORCH)
  assert_eq(w.get_block_light(31, 31, 30), 8)
  assert_eq(w.get_block_light(32, 31, 30), 7)
  assert_false(can_spawn_hostile_at(w, 31, 30, 30, true))
  assert_true(can_spawn_hostile_at(w, 32, 30, 30, true))
  assert_false(can_spawn_hostile_at(w, 32, 30, 30, false)) // never during day!

  // Melee Wood Sword (damage 3) on Glow-Sheep (HP 8): knockback 0.4/0.36 + 500ms invuln ignores 2nd hit
  let ew = EntityWorld::new(42UL)
  let p = @physics.Player::spawn(w)
  p.x = 30.5
  p.y = 31.0
  p.z = 30.5
  p.yaw = 0.0
  p.pitch = 0.0
  let sid = ew.spawn_mob(GlowSheep, 30.5, 31.0, 32.5)
  assert_true(sid >= 0)
  let (d1, _) = ew.player_melee_attack(p, @survival.Stack(WoodSword, 1, 60))
  assert_eq(d1, 3)
  let sheep = ew.mobs[sid].unwrap()
  assert_eq(sheep.health, 5)
  assert_true(sheep.z >= 32.89) // 32.5 + 0.4 knockback
  assert_true(sheep.y >= 31.35) // 31.0 + 0.36 vertical knockback
  assert_eq(sheep.invuln_ms, 500)
  // Second hit within 500 ms is ignored!
  let (d2, _) = ew.player_melee_attack(p, @survival.Stack(WoodSword, 1, 60))
  assert_eq(d2, 0)
  assert_eq(sheep.health, 5)

  // Umbra-Slime splits once into 2 small slimes on kill
  let sl_id = ew.spawn_mob(UmbraSlime, 30.5, 31.0, 32.0, health=4)
  let before_mobs = ew.mob_count
  let dealt = ew.hit_mob(sl_id, 5, 30.5, 30.5)
  assert_eq(dealt, 5)
  // -1 dead large slime + 2 small slimes = +1 net mob
  assert_eq(ew.mob_count, before_mobs + 1)

  // Shadow-Stalker killed with Stone Sword (damage 5) removed & drops 0..2 ShadeBone
  let st_id = ew.spawn_mob(ShadowStalker, 30.5, 31.0, 32.0, health=4)
  let _ = ew.hit_mob(st_id, 5, 30.5, 30.5)
  assert_true(ew.mobs[st_id] is None)
  let bones = ew.world_item_count(ShadeBone)
  assert_true(bones >= 0 && bones <= 2)
}

///|
test "SC2-004/011/012: pool caps (64 mobs, 256 items), 5-min despawn, sand 1-voxel/50ms fall & A* <= 256 nodes" {
  let w = @world.World::generate(42UL)
  let ew = EntityWorld::new(99UL)

  // Fill mob pool to 64 -> 65th refused
  for i in 0..<MAX_MOBS {
    assert_true(ew.spawn_mob(MoonWisp, 30.0 + (i % 8).to_double(), 32.0, 30.0) >= 0)
  }
  assert_eq(ew.mob_count, 64)
  assert_eq(ew.spawn_mob(MoonWisp, 35.0, 32.0, 35.0), -1)
  assert_eq(ew.mob_count, 64)

  // Fill item pool to 256 -> 257th refused
  for _i in 0..<MAX_ITEMS {
    assert_true(
      ew.spawn_item({ item: Dirt, count: 1, durability: 0, x: 10.5, y: 35.0, z: 10.5 }) >=
      0,
    )
  }
  assert_eq(ew.item_count, 256)
  assert_eq(
    ew.spawn_item({ item: Dirt, count: 1, durability: 0, x: 10.5, y: 35.0, z: 10.5 }),
    -1,
  )

  // After 5 minutes (300,000 ms), all uncollected items despawn
  let p = @physics.Player::spawn(w)
  let v = @survival.Vitals::new()
  let inv = @survival.Inventory::new()
  let sky = @survival.SkyState::new(tod=0.25)
  let _ = ew.step(w, p, v, inv, Survival, sky, ITEM_DESPAWN_MS)
  assert_eq(ew.item_count, 0)

  // Falling sand drops 1 voxel per 50 ms tick (y=30 -> 4 ticks -> y=26 -> 5th tick lands at y=26 on floor y=25)
  let _ = w.set_block(25, 25, 25, @world.BLOCK_STONE)
  for y in 26..<=31 {
    let _ = w.set_block(25, y, 25, @world.BLOCK_AIR)
  }
  let ew2 = EntityWorld::new(7UL)
  assert_true(
    ew2.spawn_falling_block({ x: 25, y: 30, z: 25, block_id: @world.BLOCK_SAND, meta: 0 }),
  )
  for _t in 0..<4 {
    let _ = ew2.step(w, p, v, inv, Survival, sky, 50)
  }
  assert_eq(ew2.falling_count, 1)
  assert_eq(ew2.falling[0].unwrap().y, 26)
  assert_eq(w.get_block(25, 26, 25), @world.BLOCK_AIR)
  // 5th tick lands as Sand block at y=26!
  let _ = ew2.step(w, p, v, inv, Survival, sky, 50)
  assert_eq(ew2.falling_count, 0)
  assert_eq(w.get_block(25, 26, 25), @world.BLOCK_SAND)

  // A* pathfinding respects node budget <= 256 around a wall
  for z in 20..<=40 {
    for x in 20..<=40 {
      let _ = w.set_block(x, 35, z, @world.BLOCK_STONE)
      let _ = w.set_block(x, 36, z, @world.BLOCK_AIR)
      let _ = w.set_block(x, 37, z, @world.BLOCK_AIR)
    }
  }
  for z in 25..<=35 {
    let _ = w.set_block(30, 36, z, @world.BLOCK_STONE)
    let _ = w.set_block(30, 37, z, @world.BLOCK_STONE)
  }
  let ps = find_next_step(w, 24, 36, 30, 38, 36, 30)
  assert_true(ps.nodes_expanded <= ASTAR_MAX_NODES)
  assert_true(ps.nodes_expanded > 0)

  // Deterministic night replay: same seed gives identical entity buffers
  let sim1 = EntityWorld::new(20261128UL)
  let sim2 = EntityWorld::new(20261128UL)
  let sky1 = @survival.SkyState::new(tod=0.75, lunar_phase=0)
  let sky2 = @survival.SkyState::new(tod=0.75, lunar_phase=0)
  let _ = sim1.run_spawn_pass(w, p, sky1)
  let _ = sim2.run_spawn_pass(w, p, sky2)
  assert_eq(sim1.mob_count, sim2.mob_count)
  let buf1 = sim1.pack_instances()
  let buf2 = sim2.pack_instances()
  assert_eq(buf1.length(), buf2.length())
  for j in 0..<buf1.length() {
    assert_eq(buf1[j], buf2[j])
  }
}

///|
test "P0-3: item pool capacity check and nearby merge prevent silent item loss" {
  let ew = EntityWorld::new(501UL)
  // Fill 255 slots with full stacks of Stone far away, and 1 slot nearby with partial Dirt(60)
  for _i in 0..<255 {
    assert_true(
      ew.spawn_item({ item: Stone, count: 64, durability: 0, x: 10.5, y: 30.0, z: 10.5 }) >=
      0,
    )
  }
  assert_true(
    ew.spawn_item({ item: Dirt, count: 60, durability: 0, x: 40.5, y: 30.0, z: 40.5 }) >=
    0,
  )
  assert_eq(ew.item_count, 256)
  // Nearby compatible Dirt(4) CAN merge into Dirt(60) -> accepted without needing a new slot!
  let drop_ok : @survival.ItemDrop = {
    item: Dirt,
    count: 4,
    durability: 0,
    x: 41.0,
    y: 30.0,
    z: 40.5,
  }
  assert_true(ew.can_accept_item(drop_ok))
  assert_eq(ew.spawn_item_or_merge(drop_ok), 4)
  assert_eq(ew.item_count, 256)
  assert_eq(ew.world_item_count(Dirt), 64)
  // Now Dirt is full (64) and all 256 slots are full -> another Dirt or Wood is refused cleanly!
  let drop_full : @survival.ItemDrop = {
    item: Wood,
    count: 1,
    durability: 0,
    x: 41.0,
    y: 30.0,
    z: 40.5,
  }
  assert_false(ew.can_accept_item(drop_full))
  assert_eq(ew.spawn_item_or_merge(drop_full), 0)
  let rem = ew.spawn_drops_or_merge([drop_full])
  assert_eq(rem.length(), 1)
  assert_eq(rem[0].count, 1)
}

///|
test "P0-4: falling sand never overwrites occupied block and converts into dropped Sand item" {
  let w = @world.World::generate(42UL)
  let p = @physics.Player::spawn(w)
  p.x = 20.5
  p.z = 20.5
  let v = @survival.Vitals::new()
  let inv = @survival.Inventory::new()
  let sky = @survival.SkyState::new(tod=0.25)
  let _ = w.set_block(75, 25, 75, @world.BLOCK_STONE)
  for y in 26..<=30 {
    let _ = w.set_block(75, y, 75, @world.BLOCK_AIR)
  }
  let ew = EntityWorld::new(502UL)
  assert_true(
    ew.spawn_falling_block({ x: 75, y: 28, z: 75, block_id: @world.BLOCK_SAND, meta: 0 }),
  )
  // Step 2 ticks so falling sand reaches y = 26 (just above stone floor at y = 25)
  let _ = ew.step(w, p, v, inv, Survival, sky, 100)
  assert_eq(ew.falling_count, 1)
  assert_eq(ew.falling[0].unwrap().y, 26)
  // Player places a Moonstone Chest into (75, 26, 75) right before landing!
  assert_true(w.set_block(75, 26, 75, @world.BLOCK_CHEST))
  // Next tick: Chest MUST be preserved and Sand converted into a dropped item entity!
  let _ = ew.step(w, p, v, inv, Survival, sky, 50)
  assert_eq(ew.falling_count, 0)
  assert_eq(w.get_block(75, 26, 75), @world.BLOCK_CHEST)
  assert_eq(ew.world_item_count(Sand), 1)
}

///|
test "P0-5, P1-7 & P1-8: shrine sanctuary blocks slime splits & hostile melee, walls block melee, and chasing slime hops" {
  let w = @world.World::generate(42UL)
  // Clear a flat arena inside sanctuary around (56, 30, 56) and outside at (25, 30, 22..40)
  for x in 22..<=28 {
    for z in 22..<=40 {
      let _ = w.set_block(x, 30, z, @world.BLOCK_STONE)
      for y in 31..<=34 {
        let _ = w.set_block(x, y, z, @world.BLOCK_AIR)
      }
    }
  }
  // P0-5a: Killing a large Umbra-Slime inside the 18-block shrine sanctuary via player_melee_attack
  // MUST NOT spawn hostile split slimes inside the sanctuary!
  let ew_s = EntityWorld::new(503UL)
  let p_shrine = @physics.Player::spawn(w)
  p_shrine.x = 56.5
  p_shrine.y = 31.0
  p_shrine.z = 56.5
  p_shrine.yaw = 0.0
  p_shrine.pitch = 0.0
  let sl_in = ew_s.spawn_mob(UmbraSlime, 56.5, 31.0, 58.0, health=4, is_small=false)
  assert_true(sl_in >= 0)
  let (d_sl, _) = ew_s.player_melee_attack(
    p_shrine,
    @survival.Stack(MoonsteelSword, 1, 250),
  )
  assert_eq(d_sl, 7)
  assert_eq(ew_s.mob_count, 0) // Zero split slimes spawned inside shrine sanctuary!

  // P0-5b: Hostile mob adjacent to player inside 18-block shrine sanctuary cannot deal melee damage!
  let ew_atk = EntityWorld::new(504UL)
  let _ = ew_atk.spawn_mob(ShadowStalker, 56.5, 31.0, 57.5)
  let v_shrine = @survival.Vitals::new()
  let inv = @survival.Inventory::new()
  let night = @survival.SkyState::new(tod=0.75)
  let (hurt_in_shrine, _) = ew_atk.step(w, p_shrine, v_shrine, inv, Survival, night, 50)
  assert_false(hurt_in_shrine)
  assert_eq(v_shrine.health, 20)

  // P1-7: Solid wall blocks BOTH player melee AND hostile mob melee outside sanctuary
  let ew_wall = EntityWorld::new(505UL)
  let p_out = @physics.Player::spawn(w)
  p_out.x = 25.5
  p_out.y = 31.0
  p_out.z = 25.5
  p_out.yaw = 0.0
  p_out.pitch = 0.0
  let _ = w.set_block(25, 31, 26, @world.BLOCK_STONE)
  let _ = w.set_block(25, 32, 26, @world.BLOCK_STONE)
  let mob_behind = ew_wall.spawn_mob(ShadowStalker, 25.5, 31.0, 27.1)
  assert_true(mob_behind >= 0)
  let (d_blocked, _) = ew_wall.player_melee_attack(
    p_out,
    @survival.Stack(MoonsteelSword, 1, 250),
    world=w,
  )
  assert_eq(d_blocked, 0)
  let v_wall = @survival.Vitals::new()
  let (mob_hurt_wall, _) = ew_wall.step(w, p_out, v_wall, inv, Survival, night, 50)
  assert_false(mob_hurt_wall)
  assert_eq(v_wall.health, 20)

  // Remove the wall -> both player melee and mob melee succeed!
  let _ = w.set_block(25, 31, 26, @world.BLOCK_AIR)
  let _ = w.set_block(25, 32, 26, @world.BLOCK_AIR)
  let (d_clear, _) = ew_wall.player_melee_attack(
    p_out,
    @survival.Stack(MoonsteelSword, 1, 250),
    world=w,
  )
  assert_eq(d_clear, 7)

  // P1-8: Chasing Umbra-Slime decrements its hop timer and hops repeatedly during uninterrupted pursuit!
  let ew_hop = EntityWorld::new(506UL)
  let sl_chase = ew_hop.spawn_mob(UmbraSlime, 25.5, 31.0, 38.5)
  assert_true(sl_chase >= 0)
  let timer_before = ew_hop.mobs[sl_chase].unwrap().state_timer_ms
  let v_hop = @survival.Vitals::new()
  let _ = ew_hop.step(w, p_out, v_hop, inv, Survival, night, 50)
  assert_true(ew_hop.mobs[sl_chase].unwrap().state_timer_ms < timer_before)
  let mut hop_count = 0
  for _t in 0..<100 {
    let _ = ew_hop.step(w, p_out, v_hop, inv, Survival, night, 50)
    match ew_hop.mobs[sl_chase] {
      Some(m) =>
        if m.vy > 3.0 {
          hop_count = hop_count + 1
        }
      None => ()
    }
  }
  assert_true(hop_count >= 2)
}

///|
test "P0-3/P0-4: falling sand blocked by torch stays pending when 256-slot item pool is full and drops when space opens" {
  let w = @world.World::generate(507UL)
  for x in 20..<=28 {
    for z in 20..<=28 {
      let _ = w.set_block(x, 30, z, @world.BLOCK_STONE)
      for y in 31..<=35 {
        let _ = w.set_block(x, y, z, @world.BLOCK_AIR)
      }
    }
  }
  // Place torch at (24, 31, 24) and drop falling sand directly above at (24, 32, 24)
  let _ = w.set_block(24, 31, 24, @world.BLOCK_TORCH)
  let ew = EntityWorld::new(507UL)
  // Fill all 256 item slots with incompatible faraway Stone stacks
  for i in 0..<MAX_ITEMS {
    assert_true(
      ew.spawn_item({
        item: @survival.Stone,
        count: 64,
        durability: 0,
        x: 90.5,
        y: 31.5,
        z: 90.5 + (i % 4).to_double(),
      }) >= 0,
    )
  }
  assert_eq(ew.item_count, MAX_ITEMS)
  assert_true(
    ew.spawn_falling_block({
      block_id: @world.BLOCK_SAND,
      meta: 0,
      x: 24,
      y: 32,
      z: 24,
    }),
  )
  assert_eq(ew.falling_count, 1)

  let p = @physics.Player::spawn(w)
  p.x = 20.5
  p.y = 31.0
  p.z = 20.5
  let v = @survival.Vitals::new()
  let inv = @survival.Inventory::new()
  let sky = @survival.SkyState::new(tod=0.25)

  // Step 5 ticks while pool is full: torch remains intact AND falling sand remains pending (not deleted!)
  for _ in 0..<5 {
    let _ = ew.step(w, p, v, inv, Survival, sky, 60)
  }
  assert_eq(w.get_block(24, 31, 24), @world.BLOCK_TORCH)
  assert_eq(ew.falling_count, 1)
  assert_eq(ew.world_item_count(@survival.Sand), 0)

  // Free 1 item slot -> next tick cleanly drops Sand as an item entity and clears pending falling block!
  ew.items[0] = None
  ew.item_count = ew.item_count - 1
  let _ = ew.step(w, p, v, inv, Survival, sky, 60)
  assert_eq(ew.falling_count, 0)
  assert_eq(ew.world_item_count(@survival.Sand), 1)
  assert_eq(w.get_block(24, 31, 24), @world.BLOCK_TORCH)
}

///|
test "P1-shrine: hostile movement cannot cross sanctuary perimeter and stray hostiles inside are repelled out" {
  let w = @world.World::generate(508UL)
  for x in 35..<=82 {
    for z in 52..<=60 {
      let _ = w.set_block(x, 30, z, @world.BLOCK_STONE)
      for y in 31..<=34 {
        let _ = w.set_block(x, y, z, @world.BLOCK_AIR)
      }
    }
  }
  let ew = EntityWorld::new(508UL)
  let p = @physics.Player::spawn(w)
  p.x = 56.5
  p.y = 31.0
  p.z = 56.5
  let v = @survival.Vitals::new()
  let inv = @survival.Inventory::new()
  let night = @survival.SkyState::new(tod=0.75)

  // Hostile placed just outside the 18-block eastern perimeter, aimed directly inward toward shrine center
  let idx_edge = ew.spawn_mob(ShadowStalker, 75.2, 31.0, 56.5)
  assert_true(idx_edge >= 0)
  assert_false(is_in_shrine_sanctuary(75.2, 56.5))
  // Force westward velocity toward shrine
  match ew.mobs[idx_edge] {
    Some(m) => {
      m.vx = -3.1
      m.vz = 0.0
      m.ai = Wander
      m.yaw = -1.5707963
      m.state_timer_ms = 5000
    }
    None => abort("missing mob")
  }
  for _ in 0..<40 {
    let _ = ew.step(w, p, v, inv, Survival, night, 50)
    match ew.mobs[idx_edge] {
      Some(m) => assert_false(is_in_shrine_sanctuary(m.x, m.z))
      None => abort("hostile disappeared unexpectedly")
    }
  }

  // Hostile forcibly placed at shrine center MUST be clamped/repelled strictly outside sanctuary on step
  let idx_in = ew.spawn_mob(UmbraSlime, 56.5, 31.0, 56.5)
  assert_true(idx_in >= 0)
  let _ = ew.step(w, p, v, inv, Survival, night, 50)
  match ew.mobs[idx_in] {
    Some(m) => assert_false(is_in_shrine_sanctuary(m.x, m.z))
    None => abort("repelled mob disappeared unexpectedly")
  }
}

///|
test "SC2-SFX-002: combat distinguishes hurt_impact, combat_glance, combat_swing, and stalker_telegraph cues" {
  let w = @world.World::generate(42UL)
  for x in 22..<=34 {
    for z in 22..<=34 {
      let _ = w.set_block(x, 30, z, @world.BLOCK_STONE)
      for y in 31..<=35 {
        let _ = w.set_block(x, y, z, @world.BLOCK_AIR)
      }
    }
  }
  let ew = EntityWorld::new(605UL)
  let p = @physics.Player::spawn(w)
  p.x = 28.5
  p.y = 31.0
  p.z = 26.5
  p.yaw = 0.0
  p.pitch = 0.0
  let sword = @survival.Stack(WoodSword, 1, 60)

  // 1. Air miss (no mob in melee arc) -> NoTarget with exact `combat_swing` cue
  let (miss_outcome, miss_hint) = ew.player_melee_attack_cue(p, sword, world=w)
  assert_true(miss_outcome is NoTarget)
  assert_eq(miss_outcome.cue_id(), "combat_swing")
  assert_eq(miss_hint.cue, "combat_swing")
  assert_eq(ew.last_combat_cue, "combat_swing")
  let (miss_dmg, miss_legacy_hint) = ew.player_melee_attack(p, sword, world=w)
  assert_eq(miss_dmg, 0)
  assert_eq(miss_legacy_hint.unwrap().cue, "combat_swing")

  // 2. Clean hit on ShadowStalker -> HitDealt with exact `hurt_impact` cue
  let st_id = ew.spawn_mob(ShadowStalker, 28.5, 31.0, 28.2, health=14)
  assert_true(st_id >= 0)
  let (hit_outcome, hit_hint) = ew.player_melee_attack_cue(p, sword, world=w)
  match hit_outcome {
    HitDealt(dmg, h) => {
      assert_eq(dmg, 3)
      assert_eq(h.cue, "hurt_impact")
    }
    _ => abort("expected HitDealt on vulnerable ShadowStalker")
  }
  assert_eq(hit_outcome.cue_id(), "hurt_impact")
  assert_eq(hit_hint.cue, "hurt_impact")
  assert_eq(ew.last_combat_cue, "hurt_impact")

  // 3. Immediate follow-up within 500ms invulnerability -> GlancedInvuln with `combat_glance` cue
  let (glance_outcome, glance_hint) = ew.player_melee_attack_cue(
    p,
    sword,
    world=w,
  )
  match glance_outcome {
    GlancedInvuln(h) => assert_eq(h.cue, "combat_glance")
    _ => abort("expected GlancedInvuln during 500ms invulnerability")
  }
  assert_eq(glance_outcome.cue_id(), "combat_glance")
  assert_eq(glance_hint.cue, "combat_glance")
  assert_eq(ew.last_combat_cue, "combat_glance")

  // 4. Clean hit on UmbraSlime also emits `hurt_impact` (not mob_slime)
  let ew_sl = EntityWorld::new(606UL)
  let _ = ew_sl.spawn_mob(UmbraSlime, 28.5, 31.0, 28.0, health=10)
  let (sl_dmg, sl_hint) = ew_sl.player_melee_attack(p, sword, world=w)
  assert_eq(sl_dmg, 3)
  assert_eq(sl_hint.unwrap().cue, "hurt_impact")

  // 5. ShadowStalker strike wind-up emits exactly one `stalker_telegraph` cue per telegraph
  let ew_tel = EntityWorld::new(607UL)
  let tel_id = ew_tel.spawn_mob(ShadowStalker, 28.5, 31.0, 28.2, health=14)
  assert_true(tel_id >= 0)
  let v = @survival.Vitals::new()
  let inv = @survival.Inventory::new()
  let night = @survival.SkyState::new(tod=0.75)
  let (_, hints1) = ew_tel.step(w, p, v, inv, Survival, night, 50)
  let mut tel_count1 = 0
  for h in hints1 {
    if h.cue == "stalker_telegraph" {
      tel_count1 = tel_count1 + 1
    }
  }
  assert_eq(tel_count1, 1)
  assert_eq(ew_tel.last_combat_cue, "stalker_telegraph")
  let (active_tel, _, _, _, _, rem_ms) = ew_tel.active_stalker_telegraph()
  assert_true(active_tel)
  assert_eq(rem_ms, STALKER_TELEGRAPH_MS)

  // Next tick during same wind-up MUST NOT re-emit duplicate `stalker_telegraph`
  let (_, hints2) = ew_tel.step(w, p, v, inv, Survival, night, 100)
  let mut tel_count2 = 0
  for h in hints2 {
    if h.cue == "stalker_telegraph" {
      tel_count2 = tel_count2 + 1
    }
  }
  assert_eq(tel_count2, 0)
}

///|
test "RC7-AUDIO-001: adjacent mobs emit distinct non-zero AudioHint.entity_id" {
  let w = @world.World::generate(42UL)
  for x in 36..<=48 {
    for z in 24..<=32 {
      let _ = w.set_block(x, 30, z, @world.BLOCK_STONE)
      for y in 31..<=35 {
        let _ = w.set_block(x, y, z, @world.BLOCK_AIR)
      }
    }
  }
  let p = @physics.Player::spawn(w)
  p.x = 44.5
  p.y = 31.0
  p.z = 28.5
  let ew = EntityWorld::new(707UL)
  let s1 = ew.spawn_mob(UmbraSlime, 40.5, 31.0, 28.5, health=10)
  let s2 = ew.spawn_mob(UmbraSlime, 40.4, 31.0, 28.5, health=10)
  assert_true(s1 >= 0 && s2 >= 0 && s1 != s2)
  // Zero state_timer_ms so both slimes hop on the first chase tick
  match ew.mobs[s1] {
    Some(m) => m.state_timer_ms = 0
    None => ()
  }
  match ew.mobs[s2] {
    Some(m) => m.state_timer_ms = 0
    None => ()
  }
  let v = @survival.Vitals::new()
  let inv = @survival.Inventory::new()
  let night = @survival.SkyState::new(tod=0.75)
  let (_, hints) = ew.step(w, p, v, inv, Survival, night, 50)
  let ids : Array[Int] = []
  for h in hints {
    if h.cue == "mob_slime" {
      ids.push(h.entity_id)
    }
  }
  assert_eq(ids.length(), 2)
  assert_true(ids[0] > 0 && ids[1] > 0)
  assert_true(ids[0] != ids[1])
  assert_eq(ids[0], s1 + 1)
  assert_eq(ids[1], s2 + 1)
  // Non-mob miss swing hint defaults to entity_id == 0
  let p_far = @physics.Player::spawn(w)
  p_far.x = 10.0
  p_far.y = 31.0
  p_far.z = 10.0
  let (_, miss_hint) = ew.player_melee_attack_cue(
    p_far,
    @survival.Empty,
    world=w,
  )
  assert_eq(miss_hint.cue, "combat_swing")
  assert_eq(miss_hint.entity_id, 0)
}

///|
test "RC10-ENT-001: EntityWorld::step skip_items=true leaves dropped item physics & pickup untouched" {
  let w = @world.World::generate(42UL)
  let p = @physics.Player::spawn(w)
  p.x = 40.5
  p.y = 31.0
  p.z = 40.5
  let ew = EntityWorld::new(808UL)
  let idx = ew.restore_item(
    Cobblestone,
    3,
    0,
    40.5,
    31.5,
    40.5,
    0,
    pickup_delay_ms=0,
  )
  assert_true(idx >= 0)
  let v = @survival.Vitals::new()
  let inv = @survival.Inventory::new()
  let day = @survival.SkyState::new(tod=0.25)

  // With skip_items=true, neither legacy gravity nor pickup touches the item
  let _ = ew.step(w, p, v, inv, Survival, day, 50, skip_items=true)
  assert_eq(ew.item_count, 1)
  assert_eq(inv.total_count(Cobblestone), 0)
  match ew.items[idx] {
    Some(it) => {
      assert_eq(it.y, 31.5)
      assert_eq(it.vy, 0.0)
      assert_eq(it.age_ms, 50)
    }
    None => abort("expected item to remain unpicked when skip_items=true")
  }

  // With default skip_items=false, legacy step picks up the item at player's feet
  let _ = ew.step(w, p, v, inv, Survival, day, 50)
  assert_eq(ew.item_count, 0)
  assert_eq(inv.total_count(Cobblestone), 3)
}
