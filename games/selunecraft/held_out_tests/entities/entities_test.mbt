///|
/// Held-out black-box acceptance suite for SC2-012 (plus SC2-004/005/011 entity
/// hooks): 64-mob / 256-item / 64-falling pool caps, 4 mob kinds, light-gated
/// spawning, melee damage/knockback/500ms invuln/loot, A* 256-node budget,
/// item pickup/despawn, sand falling 1 voxel/50ms, and seeded night replay trace.

///|
fn fnv_mix(h : UInt64, v : Int) -> UInt64 {
  (h ^ v.to_uint64()) * 1099511628211UL
}

///|
fn run_seeded_night_replay(seed : UInt64) -> (UInt64, Int, Int) {
  let w = @world.World::generate(seed)
  let player = @physics.Player::spawn(w)
  let vitals = @survival.Vitals::new()
  let inv = @survival.Inventory::new()
  let sky = @survival.SkyState::new(tod=0.5, lunar_phase=0)
  let ew = @ent.EntityWorld::new(seed)
  let mut trace_hash = 14695981039346656037UL
  let mut total_spawned = 0
  // Simulate 200 deterministic night ticks (dt = 50ms) advancing across night
  for tick in 0..<200 {
    // Advance sky across night (0.5 -> 0.99)
    sky.tod = 0.5 + tick.to_double() * 0.0024
    if tick % 20 == 0 {
      total_spawned += ew.run_spawn_pass(w, player, sky)
    }
    let fwd = if tick % 40 < 20 { 0.5 } else { -0.5 }
    @physics.step_player(w, player, 0.05, fwd, 0.0, 0.0, false)
    let _ = ew.step(w, player, vitals, inv, Survival, sky, 50)
    trace_hash = fnv_mix(trace_hash, ew.mob_count)
    trace_hash = fnv_mix(trace_hash, ew.item_count)
    trace_hash = fnv_mix(trace_hash, vitals.health)
    for i in 0..<@ent.MAX_MOBS {
      match ew.mobs[i] {
        Some(m) => {
          trace_hash = fnv_mix(trace_hash, m.kind.to_int())
          trace_hash = fnv_mix(trace_hash, m.health)
          trace_hash = fnv_mix(trace_hash, (m.x * 100.0).to_int())
          trace_hash = fnv_mix(trace_hash, (m.y * 100.0).to_int())
          trace_hash = fnv_mix(trace_hash, (m.z * 100.0).to_int())
        }
        None => ()
      }
    }
  }
  let packed = ew.pack_instances()
  trace_hash = fnv_mix(trace_hash, packed.length())
  (trace_hash, total_spawned, packed.length())
}

///|
test "sc2_012_pool_caps_and_four_mob_kind_stats" {
  assert_eq(@ent.MAX_MOBS, 64)
  assert_eq(@ent.MAX_ITEMS, 256)
  assert_eq(@ent.MAX_FALLING_BLOCKS, 64)
  assert_eq(@ent.ENTITY_INSTANCE_FLOATS, 8)
  // 4 mob kinds stats
  assert_false(@ent.MobKind::MoonWisp.is_hostile())
  assert_eq(@ent.MobKind::MoonWisp.max_health(), 4)
  assert_eq(@ent.MobKind::MoonWisp.attack_damage(false), 0)
  assert_false(@ent.MobKind::GlowSheep.is_hostile())
  assert_eq(@ent.MobKind::GlowSheep.max_health(), 8)
  assert_eq(@ent.MobKind::GlowSheep.attack_damage(false), 0)
  assert_true(@ent.MobKind::UmbraSlime.is_hostile())
  assert_eq(@ent.MobKind::UmbraSlime.max_health(), 8)
  assert_eq(@ent.MobKind::UmbraSlime.attack_damage(false), 2)
  assert_true(@ent.MobKind::ShadowStalker.is_hostile())
  assert_eq(@ent.MobKind::ShadowStalker.max_health(), 20)
  assert_eq(@ent.MobKind::ShadowStalker.attack_damage(false), 4)
  // Key round-trip
  let kinds : Array[@ent.MobKind] = [
    MoonWisp, GlowSheep, UmbraSlime, ShadowStalker,
  ]
  for k in kinds {
    assert_eq(@ent.MobKind::from_key(k.to_key()), Some(k))
  }
  // Fill 64 mobs, 256 items, 64 falling blocks; verify 65th / 257th / 65th refused
  let ew = @ent.EntityWorld::new(42UL)
  for i in 0..<64 {
    let idx = ew.spawn_mob(GlowSheep, 20.0 + i.to_double() * 0.5, 20.0, 20.0)
    assert_true(idx >= 0)
  }
  assert_eq(ew.mob_count, 64)
  assert_eq(ew.spawn_mob(GlowSheep, 50.0, 20.0, 50.0), -1)
  assert_eq(ew.mob_count, 64)
  for i in 0..<256 {
    let drop : @survival.ItemDrop = {
      item: Stone,
      count: 1,
      durability: 0,
      x: 30.0 + i.to_double() * 0.1,
      y: 20.0,
      z: 30.0,
    }
    let idx = ew.spawn_item(drop)
    assert_true(idx >= 0)
  }
  assert_eq(ew.item_count, 256)
  let extra_drop : @survival.ItemDrop = {
    item: Stone,
    count: 1,
    durability: 0,
    x: 40.0,
    y: 20.0,
    z: 40.0,
  }
  assert_eq(ew.spawn_item(extra_drop), -1)
  assert_eq(ew.item_count, 256)
  for i in 0..<64 {
    let fb : @world.FallingBlockSpawn = {
      x: 10 + i % 16,
      y: 30,
      z: 10 + i / 16,
      block_id: @world.BLOCK_SAND,
      meta: 0,
    }
    assert_true(ew.spawn_falling_block(fb))
  }
  assert_eq(ew.falling_count, 64)
  assert_false(
    ew.spawn_falling_block({
      x: 90,
      y: 30,
      z: 90,
      block_id: @world.BLOCK_SAND,
      meta: 0,
    }),
  )
  assert_eq(ew.falling_count, 64)
  // pack_instances has stride 8 and exact count (64 + 256 + 64) * 8
  let packed = ew.pack_instances()
  assert_eq(packed.length(), (64 + 256 + 64) * @ent.ENTITY_INSTANCE_FLOATS)
}

///|
test "sc2_012_hostile_spawns_only_in_dark_at_night_and_passive_on_lit_grass" {
  let w = @world.World::generate(42UL)
  // Build a sealed stone box (no sky light) with grass floor at y=20, air at y=21..23, roof at y=24
  for x in 20..<=40 {
    for z in 20..<=30 {
      let _ = w.set_block(x, 19, z, @world.BLOCK_STONE)
      let _ = w.set_block(x, 20, z, @world.BLOCK_GRASS)
      for y in 21..<=23 {
        let _ = w.set_block(x, y, z, @world.BLOCK_AIR)
      }
      let _ = w.set_block(x, 24, z, @world.BLOCK_STONE)
    }
  }
  // Seal walls around the box
  for y in 20..<=24 {
    for x in 20..<=40 {
      let _ = w.set_block(x, y, 20, @world.BLOCK_STONE)
      let _ = w.set_block(x, y, 30, @world.BLOCK_STONE)
    }
    for z in 20..<=30 {
      let _ = w.set_block(20, y, z, @world.BLOCK_STONE)
      let _ = w.set_block(40, y, z, @world.BLOCK_STONE)
    }
  }
  // Place a Torch (light 14) at (22, 21, 25):
  //   At (28, 21, 25): distance 6 -> block light = 14 - 6 = 8
  //   At (29, 21, 25): distance 7 -> block light = 14 - 7 = 7
  assert_true(w.set_block(22, 21, 25, @world.BLOCK_TORCH))
  w.recompute_all_light()
  assert_eq(w.get_block_light(28, 21, 25), 8)
  assert_eq(w.get_block_light(29, 21, 25), 7)
  // Hostile spawn at night (is_night=true) on surface block y=20:
  // allowed at light 7 (29, 20, 25), refused at light 8 (28, 20, 25)
  assert_true(@ent.can_spawn_hostile_at(w, 29, 20, 25, true))
  assert_false(@ent.can_spawn_hostile_at(w, 28, 20, 25, true))
  // Hostile spawn during day (is_night=false): refused even at light 7
  assert_false(@ent.can_spawn_hostile_at(w, 29, 20, 25, false))
  // Passive spawn on lit grass (light >= 8): allowed at (28, 20, 25), refused in total dark (38, 20, 25)
  assert_true(@ent.can_spawn_passive_at(w, 28, 20, 25))
  assert_eq(w.get_max_light(38, 21, 25), 0)
  assert_false(@ent.can_spawn_passive_at(w, 38, 20, 25))
}

///|
test "sc2_012_melee_damage_knockback_500ms_invuln_range_and_loot_drops" {
  let w = @world.World::generate(42UL)
  let player = @physics.Player::spawn(w)
  player.x = 56.5
  player.y = 25.0
  player.z = 56.5
  player.yaw = 0.0 // facing -Z in standard look_direction; let's place mob along look_direction
  player.pitch = 0.0
  let (lx, _, lz) = @physics.look_direction(player.yaw, player.pitch)
  let ew = @ent.EntityWorld::new(101UL)
  // Spawn GlowSheep 2.0 blocks ahead of player (within 3.0 block MELEE_RANGE)
  let mx = player.x + lx * 2.0
  let mz = player.z + lz * 2.0
  let idx = ew.spawn_mob(GlowSheep, mx, player.y, mz)
  assert_true(idx >= 0)
  // Hit 1 with WoodSword (3 dmg): takes 3 dmg, knockback applied, invuln = 500ms
  let (dmg1, _) = ew.player_melee_attack(player, Stack(WoodSword, 1, 60))
  assert_eq(dmg1, 3)
  match ew.mobs[idx] {
    Some(m) => {
      assert_eq(m.health, 5)
      assert_eq(m.invuln_ms, @ent.INVULN_DURATION_MS)
      let horiz_kb = (m.vx * m.vx + m.vz * m.vz).sqrt()
      assert_true(horiz_kb >= @ent.KNOCKBACK_HORIZ - 0.05)
      assert_true(m.vy >= @ent.KNOCKBACK_VERT - 0.05)
    }
    None => fail("sheep should still be alive at health 5")
  }
  // Immediate second hit within 500ms invuln is ignored
  let (dmg2, _) = ew.player_melee_attack(player, Stack(WoodSword, 1, 60))
  assert_eq(dmg2, 0)
  match ew.mobs[idx] {
    Some(m) => assert_eq(m.health, 5)
    None => fail("sheep should still have health 5 during invuln")
  }
  // Out-of-range mob (> 3 blocks) cannot be hit
  let ew_far = @ent.EntityWorld::new(102UL)
  let _ = ew_far.spawn_mob(
    GlowSheep,
    player.x + lx * 4.5,
    player.y,
    player.z + lz * 4.5,
  )
  let (dmg_far, _) = ew_far.player_melee_attack(player, Stack(WoodSword, 1, 60))
  assert_eq(dmg_far, 0)
  // Kill Shadow-Stalker (health 4) with StoneSword (5 dmg) -> removed, 0..2 ShadeBone drops
  let mut saw_bone = false
  for seed_i in 1..<15 {
    let ew_ss = @ent.EntityWorld::new(seed_i.to_uint64())
    let si = ew_ss.spawn_mob(ShadowStalker, mx, player.y, mz, health=4)
    let (d_ss, _) = ew_ss.player_melee_attack(
      player,
      Stack(StoneSword, 1, 132),
    )
    assert_eq(d_ss, 5)
    assert_true(ew_ss.mobs[si] is None)
    let bones = ew_ss.world_item_count(ShadeBone)
    assert_true(bones >= 0 && bones <= 2)
    if bones > 0 {
      saw_bone = true
    }
  }
  assert_true(saw_bone)
  // Kill MoonWisp (health 4) -> 1 WispDust
  let ew_mw = @ent.EntityWorld::new(200UL)
  let mi = ew_mw.spawn_mob(MoonWisp, mx, player.y, mz)
  let _ = ew_mw.hit_mob(mi, 4, 1.0, 0.0)
  assert_true(ew_mw.mobs[mi] is None)
  assert_eq(ew_mw.world_item_count(WispDust), 1)
  // Kill GlowSheep (health 8) -> 1..2 RawGlowMutton AND 1 GlowWool
  let ew_gs = @ent.EntityWorld::new(201UL)
  let gi = ew_gs.spawn_mob(GlowSheep, mx, player.y, mz)
  let _ = ew_gs.hit_mob(gi, 8, 1.0, 0.0)
  assert_true(ew_gs.mobs[gi] is None)
  let mutton = ew_gs.world_item_count(RawGlowMutton)
  assert_true(mutton >= 1 && mutton <= 2)
  assert_eq(ew_gs.world_item_count(GlowWool), 1)
  // Kill large UmbraSlime -> splits into small slimes; killing small slime drops 1..2 UmbraGel
  let ew_sl = @ent.EntityWorld::new(202UL)
  let sli = ew_sl.spawn_mob(UmbraSlime, mx, player.y, mz, is_small=false)
  let _ = ew_sl.hit_mob(sli, 8, 1.0, 0.0)
  assert_true(ew_sl.mob_count >= 1)
  let mut killed_small = false
  for i in 0..<@ent.MAX_MOBS {
    match ew_sl.mobs[i] {
      Some(m) =>
        if m.kind == UmbraSlime && m.is_small {
          let _ = ew_sl.hit_mob(i, m.health, 1.0, 0.0)
          killed_small = true
        }
      None => ()
    }
  }
  assert_true(killed_small)
  assert_true(ew_sl.world_item_count(UmbraGel) >= 1)
}

///|
test "sc2_012_astar_budget_item_pickup_despawn_and_falling_sand" {
  let w = @world.World::generate(42UL)
  // Flat arena at y=34 with a wall at x=50 from z=46..54 (leaves bypass at z=45 and z=55)
  for x in 40..<=62 {
    for z in 44..<=56 {
      let _ = w.set_block(x, 34, z, @world.BLOCK_STONE)
      for y in 35..<=38 {
        let _ = w.set_block(x, y, z, @world.BLOCK_AIR)
      }
    }
  }
  for z in 46..<=54 {
    let _ = w.set_block(50, 35, z, @world.BLOCK_STONE)
    let _ = w.set_block(50, 36, z, @world.BLOCK_STONE)
  }
  let step = @ent.find_next_step(w, 44, 35, 50, 56, 35, 50)
  assert_true(step.nodes_expanded <= @ent.ASTAR_MAX_NODES)
  assert_true(step.found)
  // Item pickup within 1.5 blocks fills partial stack (60 -> 64) and leaves remainder (6)
  let ew = @ent.EntityWorld::new(300UL)
  let player = @physics.Player::spawn(w)
  player.x = 45.5
  player.y = 35.0
  player.z = 50.5
  let inv = @survival.Inventory::new()
  for i in 0..<@survival.INVENTORY_SLOTS {
    inv.set_slot(i, Stack(Stone, 64, 0))
  }
  inv.set_slot(3, Stack(Cobblestone, 60, 0))
  let item_idx = ew.spawn_item({
    item: Cobblestone,
    count: 10,
    durability: 0,
    x: 46.7,
    y: 35.0,
    z: 50.5,
  })
  assert_true(item_idx >= 0)
  let vitals = @survival.Vitals::new()
  let sky = @survival.SkyState::new()
  let _ = ew.step(w, player, vitals, inv, Survival, sky, 50)
  assert_eq(inv.get_slot(3), Stack(Cobblestone, 64, 0))
  assert_eq(ew.world_item_count(Cobblestone), 6)
  // Item entity despawns after 5 minutes (300,000 ms) when out of pickup range
  let ew_desp = @ent.EntityWorld::new(301UL)
  let _ = ew_desp.spawn_item({
    item: Dirt,
    count: 5,
    durability: 0,
    x: 20.5,
    y: 35.0,
    z: 20.5,
  })
  assert_eq(ew_desp.item_count, 1)
  for _ in 0..<600 {
    let _ = ew_desp.step(w, player, vitals, inv, Survival, sky, 500)
  }
  assert_eq(ew_desp.item_count, 0)
  // Gravity sand falls 1 voxel per 50ms tick from y=30 down onto stone floor at y=25
  for y in 26..<=31 {
    let _ = w.set_block(70, y, 70, @world.BLOCK_AIR)
  }
  let _ = w.set_block(70, 25, 70, @world.BLOCK_STONE)
  let ew_sand = @ent.EntityWorld::new(302UL)
  assert_true(
    ew_sand.spawn_falling_block({
      x: 70,
      y: 30,
      z: 70,
      block_id: @world.BLOCK_SAND,
      meta: 0,
    }),
  )
  // After 4 ticks of 50ms: at y = 26
  for _ in 0..<4 {
    let _ = ew_sand.step(w, player, vitals, inv, Survival, sky, 50)
  }
  // On 5th tick it has landed as BLOCK_SAND at y = 26
  let _ = ew_sand.step(w, player, vitals, inv, Survival, sky, 50)
  assert_eq(w.get_block(70, 26, 70), @world.BLOCK_SAND)
  assert_eq(ew_sand.falling_count, 0)
}

///|
test "sc2_012_seeded_deterministic_night_replay_trace" {
  let (h1, sp1, len1) = run_seeded_night_replay(20261128UL)
  let (h2, sp2, len2) = run_seeded_night_replay(20261128UL)
  assert_eq(h1, h2)
  assert_eq(sp1, sp2)
  assert_eq(len1, len2)
  assert_eq(len1 % @ent.ENTITY_INSTANCE_FLOATS, 0)
  // Sunrise burn: hostile Shadow-Stalker exposed to open daylight burns, while shaded one does not
  let w = @world.World::generate(42UL)
  for x in 30..<=40 {
    for z in 30..<=40 {
      let _ = w.set_block(x, 30, z, @world.BLOCK_STONE)
      for y in 31..<@world.WORLD_H {
        let _ = w.set_block(x, y, z, @world.BLOCK_AIR)
      }
    }
  }
  // Build an enclosed shaded stone hut at x=36..40, z=36..40 (walls + roof) so
  // sky_light == 0 inside and the shaded mob cannot wander out into sunlight.
  for x in 36..<=40 {
    for z in 36..<=40 {
      for y in 31..<=34 {
        let is_shell = x == 36 || x == 40 || z == 36 || z == 40 || y == 34
        let _ = w.set_block(
          x,
          y,
          z,
          if is_shell {
            @world.BLOCK_STONE
          } else {
            @world.BLOCK_AIR
          },
        )
      }
    }
  }
  w.recompute_all_light()
  assert_eq(w.get_sky_light(32, 31, 32), 15)
  assert_eq(w.get_sky_light(38, 31, 38), 0)
  let ew_sun = @ent.EntityWorld::new(404UL)
  let exposed = ew_sun.spawn_mob(ShadowStalker, 32.5, 31.0, 32.5)
  let shaded = ew_sun.spawn_mob(ShadowStalker, 38.5, 31.0, 38.5)
  let p_far = @physics.Player::spawn(w)
  p_far.x = 90.5
  p_far.z = 90.5
  let vitals = @survival.Vitals::new()
  let inv = @survival.Inventory::new()
  let day_sky = @survival.SkyState::new(tod=0.25, lunar_phase=0)
  for _ in 0..<40 {
    let _ = ew_sun.step(w, p_far, vitals, inv, Survival, day_sky, 100)
  }
  match ew_sun.mobs[exposed] {
    Some(m) => assert_true(m.burning || m.health < 20)
    None => () // burned completely away
  }
  match ew_sun.mobs[shaded] {
    Some(m) => assert_eq(m.health, 20)
    None => fail("shaded Shadow-Stalker should not burn away in shade")
  }
}
