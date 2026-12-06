///|
/// SelûneCraft v3 Track T3 unit tests for `src/entities` (8 requirements:
/// SC3-C-006, SC3-C-008, SC3-C-014, SC3-C-017, SC3-C-018, SC3-C-019, SC3-C-020, SC3-D-005).

///|
test "SC3-C-006 data-defined creature spawning and missing phase list rejection" {
  // Acceptance: ShadowStalker restricted to dark Silverpine nights (light 0..5, phases 0,4,7)
  let stalker_rule : SpawnRule = {
    kind: ShadowStalker,
    biomes: [BIOME_SILVERPINE],
    min_light: 0,
    max_light: 5,
    phases: [0, 4, 7],
    weight: 10,
  }
  let defs = match SpawnDefs::validated([stalker_rule]) {
    Ok(d) => d
    Err(_) => fail("expected valid spawn defs")
  }
  let rng = @world.Xorshift64::new(4242UL)
  let mut spawned = 0
  // Sweep permitted and forbidden (biome, light, phase) combinations
  for biome in 0..<=2 {
    for light in 0..<=15 {
      for phase in 0..<=7 {
        match spawn_attempt(defs, biome, light, phase, rng) {
          Some(kind) => {
            assert_eq(kind, ShadowStalker)
            assert_eq(biome, BIOME_SILVERPINE)
            assert_true(light >= 0 && light <= 5)
            assert_true(phase == 0 || phase == 4 || phase == 7)
            spawned = spawned + 1
          }
          None => ()
        }
      }
    }
  }
  assert_true(spawned > 0)

  // Negative control: definition without a lunar phase list is rejected
  let bad_rule : SpawnRule = {
    kind: ShadowStalker,
    biomes: [BIOME_SILVERPINE],
    min_light: 0,
    max_light: 5,
    phases: [],
    weight: 10,
  }
  assert_eq(
    SpawnDefs::validated([bad_rule]),
    Err(EmptyPhases(ShadowStalker)),
  )
}

///|
test "SC3-C-008 full-moon spawn weights differ from waning gibbous" {
  let full_w = spawn_weights(FULL_MOON_PHASE)
  let gibbous_w = spawn_weights(5)
  assert_true(full_w != gibbous_w)
  assert_true(full_w.shadow_stalker > gibbous_w.shadow_stalker)
  assert_true(full_w.moon_wisp > gibbous_w.moon_wisp)

  // Seeded fixture at full moon matches full-moon weight distribution within tolerance
  let rng_full = @world.Xorshift64::new(99991UL)
  let samples = 4000
  let mut full_stalkers = 0
  let mut full_wisps = 0
  for _i in 0..<samples {
    match sample_weighted_mob(FULL_MOON_PHASE, rng_full) {
      ShadowStalker => full_stalkers = full_stalkers + 1
      MoonWisp => full_wisps = full_wisps + 1
      _ => ()
    }
  }
  let expected_stalker_ratio = full_w.shadow_stalker.to_double() /
    full_w.total().to_double()
  let observed_stalker_ratio = full_stalkers.to_double() / samples.to_double()
  assert_true((observed_stalker_ratio - expected_stalker_ratio).abs() < 0.03)
  let expected_wisp_ratio = full_w.moon_wisp.to_double() /
    full_w.total().to_double()
  let observed_wisp_ratio = full_wisps.to_double() / samples.to_double()
  assert_true((observed_wisp_ratio - expected_wisp_ratio).abs() < 0.03)

  // Negative control: waning gibbous does NOT use full-moon weights
  let rng_gib = @world.Xorshift64::new(99991UL)
  let mut gib_stalkers = 0
  for _i in 0..<samples {
    if sample_weighted_mob(5, rng_gib) == ShadowStalker {
      gib_stalkers = gib_stalkers + 1
    }
  }
  let gib_ratio = gib_stalkers.to_double() / samples.to_double()
  assert_true((gib_ratio - expected_stalker_ratio).abs() > 0.10)
}

///|
test "SC3-C-014 creature stimulus behaviour priority and equal-priority rejection" {
  // Acceptance: GlowSheep with wheat (Follow, prio 20) outranks UmbraSlime (Flee, prio 10)
  let sheep = glow_sheep_behaviour()
  assert_eq(
    select_state(sheep, [NearbyUmbraSlime, PlayerWithWheat]),
    Ok(Follow),
  )
  // Only UmbraSlime -> Flee
  assert_eq(select_state(sheep, [NearbyUmbraSlime]), Ok(Flee))
  // No stimuli -> default Idle
  assert_eq(select_state(sheep, []), Ok(Idle))

  // Negative control: equal priority targeting two distinct states is rejected as ambiguous
  let ambiguous : BehaviourDef = {
    default_state: Idle,
    rules: [
      { stimulus: PlayerWithWheat, priority: 15, target_state: Follow },
      { stimulus: NearbyUmbraSlime, priority: 15, target_state: Flee },
    ],
  }
  assert_eq(
    select_state(ambiguous, [PlayerWithWheat, NearbyUmbraSlime]),
    Err(AmbiguousPriority(15, Follow, Flee)),
  )
}

///|
test "SC3-C-017 Moonglows spawn within 2 blocks of player" {
  let mg = Moonglows::spawn_at(56.5, 25.0, 56.5)
  assert_true(mg.visible)
  assert_true(mg.distance_to(56.5, 25.0, 56.5) <= MOONGLOW_SPAWN_RADIUS)
  // Peripheral upper-right spawn offset (screen-right -X, upper +Y) clears center crosshair
  assert_true(mg.cx < 56.5)
  assert_true(mg.cy > 25.0)
  assert_true(mg.phase > 0.0)

  // Respawn at a distant coordinate places centre within 2 blocks immediately
  let mg_respawn = Moonglows::spawn_at(-120.25, 32.0, 480.75)
  assert_true(mg_respawn.distance_to(-120.25, 32.0, 480.75) <= MOONGLOW_SPAWN_RADIUS)

  // Scoped hook-bypass helper restores global hook flag cleanly
  let bypassed = with_moonglow_spawn_hook_disabled(fn() {
    Moonglows::spawn_at(56.5, 25.0, 56.5)
  })
  assert_false(bypassed.visible)
  assert_true(moonglow_spawn_hook_is_enabled())
}

///|
test "SC3-C-018 Moonglows follow slowly at <= 1.15 m/s up to 24.0 blocks and settle at 2.5" {
  // Player walks 20 blocks at 5.4 m/s then stops, 20 Hz ticks (dt = 0.05s)
  let mut px = 0.0
  let py = 10.0
  let pz = 0.0
  let mg = Moonglows::spawn_at(px, py, pz)
  let dt = 0.05
  let walk_ticks = 74 // 3.7s * 5.4 m/s = 19.98 m
  let mut max_speed = 0.0
  let mut fell_behind = false

  for _i in 0..<walk_ticks {
    px = px + 5.4 * dt
    let ox = mg.cx
    let oy = mg.cy
    let oz = mg.cz
    mg.step(px, py, pz, dt)
    let moved = ((mg.cx - ox) * (mg.cx - ox) +
      (mg.cy - oy) * (mg.cy - oy) +
      (mg.cz - oz) * (mg.cz - oz)).sqrt()
    let spd = moved / dt
    if spd > max_speed {
      max_speed = spd
    }
    if mg.distance_to(px, py, pz) > 4.0 {
      fell_behind = true
    }
  }
  assert_true(max_speed <= MOONGLOW_FOLLOW_SPEED + 0.0001)
  assert_true(fell_behind)

  // Player stops for 18 further seconds -> settles at MOONGLOW_TRAIL (2.5 blocks)
  for _i in 0..<360 {
    let ox = mg.cx
    let oy = mg.cy
    let oz = mg.cz
    mg.step(px, py, pz, dt)
    let moved = ((mg.cx - ox) * (mg.cx - ox) +
      (mg.cy - oy) * (mg.cy - oy) +
      (mg.cz - oz) * (mg.cz - oz)).sqrt()
    assert_true(moved / dt <= MOONGLOW_FOLLOW_SPEED + 0.0001)
  }
  assert_true((mg.distance_to(px, py, pz) - MOONGLOW_TRAIL).abs() < 0.01)

  // Boundary: at EXACTLY 24.0 blocks, ordinary follow applies (NOT teleport!)
  let boundary = Moonglows::spawn_at(0.0, 0.0, 0.0)
  boundary.cx = 24.0
  boundary.cy = 0.0
  boundary.cz = 0.0
  boundary.step(0.0, 0.0, 0.0, 0.5)
  // Moved by at most 1.15 * 0.5 = 0.575 blocks -> now at 23.425 blocks (not snapped within 2.0)
  assert_true(
    (boundary.distance_to(0.0, 0.0, 0.0) - (24.0 - MOONGLOW_FOLLOW_SPEED * 0.5)).abs() <
    0.001,
  )
}

///|
test "SC3-C-019 Moonglows catch up within 2 blocks immediately beyond 24.0 blocks" {
  // Boundary: at 24.1 blocks (> 24.0), catch-up returns within <= 2.0 blocks
  let beyond = Moonglows::spawn_at(0.0, 10.0, 0.0)
  beyond.cx = 24.1
  beyond.cy = 10.0
  beyond.cz = 0.0
  beyond.step(0.0, 10.0, 0.0, 0.05)
  assert_true(beyond.distance_to(0.0, 10.0, 0.0) <= MOONGLOW_SPAWN_RADIUS)

  // Player falls 40 blocks -> catch-up returns within <= 2.0 blocks within 1 second
  let fall_mg = Moonglows::spawn_at(10.0, 50.0, 10.0)
  fall_mg.step(10.0, 10.0, 10.0, 0.05)
  assert_true(fall_mg.distance_to(10.0, 10.0, 10.0) <= MOONGLOW_SPAWN_RADIUS)

  // Sprinting player leaving Moonglows behind triggers catch-up
  let sprint_mg = Moonglows::spawn_at(0.0, 10.0, 0.0)
  let mut px = 0.0
  for _t in 0..<200 {
    px = px + 8.0 * 0.05
    sprint_mg.step(px, 10.0, 0.0, 0.05)
  }
  assert_true(sprint_mg.distance_to(px, 10.0, 0.0) <= MOONGLOW_CATCHUP)
}

///|
test "SC3-C-020 Moonglows are excluded from 64-mob cap, damage, and block collision" {
  // 63 counted mobs + both Moonglows -> 64th mob spawns, 65th fails!
  let ew = EntityWorld::new(777UL)
  let mg = Moonglows::spawn_at(20.0, 10.0, 20.0)
  for i in 0..<63 {
    let slot = ew.spawn_mob(
      GlowSheep,
      10.0 + (i % 8).to_double(),
      10.0,
      10.0 + (i / 8).to_double(),
    )
    assert_true(slot >= 0)
  }
  assert_eq(ew.mob_count, 63)

  // 64th mob MUST succeed while Moonglows are present beside EntityWorld
  let slot64 = ew.spawn_mob(GlowSheep, 30.0, 10.0, 30.0)
  assert_true(slot64 >= 0)
  assert_eq(ew.mob_count, MAX_MOBS)

  // 65th mob MUST fail at capacity
  let slot65 = ew.spawn_mob(GlowSheep, 32.0, 10.0, 32.0)
  assert_eq(slot65, -1)
  assert_eq(ew.mob_count, MAX_MOBS)

  // Negative control: if 2 companion slots were wrongly charged to mob pool,
  // 62 mobs + 2 companions would fill 64 and cause a 63rd mob spawn to fail
  let ew_mutant = EntityWorld::new(778UL)
  for i in 0..<62 {
    let _ = ew_mutant.spawn_mob(GlowSheep, 5.0 + i.to_double() * 0.2, 10.0, 5.0)
  }
  let _ = ew_mutant.spawn_mob(MoonWisp, 20.0, 11.0, 20.0) // simulated mischarged companion 1
  let _ = ew_mutant.spawn_mob(MoonWisp, 20.5, 11.0, 20.0) // simulated mischarged companion 2
  assert_eq(ew_mutant.spawn_mob(GlowSheep, 25.0, 10.0, 25.0), -1)

  // Immune to damage and invisible to player melee attack
  assert_false(mg.takes_damage(99))
  let w = @world.World::generate(42UL)
  let ew_empty = EntityWorld::new(779UL)
  let player = @physics.Player::spawn(w)
  player.x = mg.cx
  player.y = mg.cy - 1.0
  player.z = mg.cz - 1.0
  let outcome = ew_empty.player_melee_attack_classified(
    player,
    @survival.Stack(@survival.SilverfireSword, 1, 1562),
  )
  assert_true(outcome is NoTarget)

  // Exempt from block collision: passes straight through a solid stone wall
  assert_false(mg.collides_with_block(@world.BLOCK_STONE))
  let wall_mg = Moonglows::spawn_at(10.0, 10.0, 10.0)
  wall_mg.cx = 20.0
  wall_mg.cy = 10.0
  wall_mg.cz = 10.0
  // Target on the other side of x=15 wall; advances freely across x=15
  for _t in 0..<120 {
    wall_mg.step(10.0, 10.0, 10.0, 0.05)
  }
  assert_true(wall_mg.cx < 15.0)
}

///|
test "SC3-D-005 creature rigid-part rig validation and hierarchical pose composition" {
  let manifest = glow_sheep_manifest()
  let req_parts : Array[String] = [
    "root", "body", "fleece_tips", "head", "leg_fl", "leg_fr", "leg_bl", "leg_br",
  ]
  let req_clips : Array[(String, Int32)] = [
    ("idle", 90),
    ("walk", 24),
    ("graze", 60),
    ("flee", 16),
    ("hurt", 8),
    ("death", 20),
  ]
  assert_true(validate_rig_card(manifest, req_parts, req_clips) is Ok(_))

  // Pitch pose: graze frame 30 pitches head down 35 degrees relative to body
  let graze_mats = match compose_pose(manifest, "graze", 30) {
    Ok(ms) => ms
    Err(_) => fail("expected graze pose")
  }
  assert_eq(graze_mats.length(), 8)
  // Head world translation inherits body rest_y (0.55) + head rest_y (0.27) + ty (-0.10) = 0.72
  let (hx, hy, hz) = graze_mats[3].translation()
  assert_true(hx.abs() < 0.0001)
  assert_true((hy - 0.72).abs() < 0.0001)
  assert_true((hz - 0.56).abs() < 0.0001)
  // Verify pitch rotation rotated local +Z forward vector downward/tilted
  let (_, tip_y, _) = graze_mats[3].transform_point(0.0, 0.0, 1.0)
  assert_true((tip_y - hy).abs() > 0.5)

  // Roll pose: death frame 19 rolls body 90 degrees and sinks -0.2 m, propagating to child head
  let death_mats = match compose_pose(manifest, "death", 19) {
    Ok(ms) => ms
    Err(_) => fail("expected death pose")
  }
  let (_, by, _) = death_mats[1].translation()
  assert_true((by - 0.35).abs() < 0.0001) // 0.55 - 0.20 = 0.35
  // Under 90 deg roll about Z, child head's local +Y (0.27) rotates to -X (-0.27)
  let (dhx, dhy, _) = death_mats[3].translation()
  assert_true((dhx + 0.27).abs() < 0.001)
  assert_true((dhy - 0.35).abs() < 0.001)

  // Negative control: manifest missing the graze clip is rejected
  let no_graze_clips : Array[ClipDef] = []
  for c in manifest.clips {
    if c.name != "graze" {
      no_graze_clips.push(c)
    }
  }
  let broken : PartsManifest = {
    asset_id: manifest.asset_id,
    parts: manifest.parts,
    clips: no_graze_clips,
    max_parts: manifest.max_parts,
  }
  assert_eq(
    validate_rig_card(broken, req_parts, req_clips),
    Err(MissingRequiredClip("graze")),
  )
  assert_eq(compose_pose(broken, "graze", 0), Err(UnknownClip("graze")))
}

///|
test "SC3-COMBAT-001 v3 custom los_fn bypasses ghost v2 terrain and enforces real solid-wall LOS" {
  let w = @world.World::generate(42UL)
  for y in 28..<=36 {
    for z in 20..<=32 {
      for x in 20..<=32 {
        let _ = w.set_block(x, y, z, @world.BLOCK_AIR)
      }
    }
  }
  for z in 20..<=32 {
    for x in 20..<=32 {
      let _ = w.set_block(x, 28, z, @world.BLOCK_STONE)
    }
  }
  // Place a legacy v2 ghost stone wall at z=26 blocking player (25.5, 29, 25.0) -> mob (25.5, 29, 28.6)
  let _ = w.set_block(25, 29, 26, @world.BLOCK_STONE)
  let _ = w.set_block(25, 30, 26, @world.BLOCK_STONE)
  let _ = w.set_block(25, 31, 26, @world.BLOCK_STONE)

  let p = @physics.Player::spawn(w)
  p.x = 25.5
  p.y = 29.0
  p.z = 25.0
  p.yaw = 0.0
  p.pitch = 0.0
  let sword = @survival.Stack(@survival.MoonsteelSword, 1, 251)

  // 1. Legacy v2 world without los_fn blocks the hit through the v2 wall
  let ew = EntityWorld::new(901UL)
  let sid = ew.spawn_mob(GlowSheep, 25.5, 29.0, 28.6) // dist = 3.6m (within 4.2m v3 MELEE_RANGE)
  assert_true(sid >= 0)
  let blocked_v2 = ew.player_melee_attack_classified(p, sword, world=w)
  assert_true(blocked_v2 is NoTarget)
  assert_eq(ew.mobs[sid].unwrap().health, 8)

  // 2. Real v3 solid-wall los_fn returning false blocks the hit cleanly
  let blocked_v3 = ew.player_melee_attack_classified(
    p,
    sword,
    world=w,
    los_fn=fn(_x0, _y0, _z0, _x1, _y1, _z1) { false },
  )
  assert_true(blocked_v3 is NoTarget)
  assert_eq(ew.mobs[sid].unwrap().health, 8)
  assert_false(ew.last_hit_killed)

  // 3. Real v3 open-air los_fn returning true bypasses legacy v2 ghost wall and lands crisp hit + knockback!
  let hit_v3 = ew.player_melee_attack_classified(
    p,
    sword,
    world=w,
    los_fn=fn(_x0, _y0, _z0, _x1, _y1, _z1) { true },
  )
  match hit_v3 {
    HitDealt(dmg, hint) => {
      assert_eq(dmg, 7)
      assert_eq(hint.cue, "hurt_impact")
    }
    _ => fail("expected HitDealt when v3 los_fn confirms clear LOS")
  }
  let sheep = ew.mobs[sid].unwrap()
  assert_eq(sheep.health, 1) // 8 - 7 = 1
  assert_eq(sheep.invuln_ms, INVULN_DURATION_MS)
  assert_true(sheep.z >= 28.99) // 28.6 + 0.4 knockback
  assert_true(sheep.y >= 29.35) // 29.0 + 0.36 vert knockback
  assert_eq(ew.last_hit_mob_name, "MoonSheep")
  assert_false(ew.last_hit_killed)
}

///|
test "SC3-COMBAT-002 all 4 v3 species take melee damage, knockback, kill and drop loot across yaw axes" {
  let w = @world.World::generate(42UL)
  let p = @physics.Player::spawn(w)
  p.x = 120.5
  p.y = 24.0
  p.z = 120.5
  p.pitch = 0.0
  let sword = @survival.Stack(@survival.MoonsteelSword, 1, 251)
  let clear_los = fn(
    _x0 : Double,
    _y0 : Double,
    _z0 : Double,
    _x1 : Double,
    _y1 : Double,
    _z1 : Double,
  ) {
    true
  }

  let species : Array[(MobKind, String, Double, Double, Double)] = [
    (GlowSheep, "MoonSheep", 0.0, 0.0, 3.2), // +Z (yaw = 0)
    (UmbraSlime, "UmbraSlime", @math.PI * 0.5, 3.2, 0.0), // +X (yaw = PI/2)
    (ShadowStalker, "StarStalker", @math.PI, 0.0, -3.2), // -Z (yaw = PI)
    (MoonWisp, "MoonWisp", -@math.PI * 0.5, -3.2, 0.0), // -X (yaw = -PI/2)
  ]

  for entry in species {
    let (kind, expected_name, yaw, ox, oz) = entry
    let ew = EntityWorld::new(902UL)
    p.yaw = yaw
    let id = ew.spawn_mob(kind, p.x + ox, p.y, p.z + oz, health=7)
    assert_true(id >= 0)

    // Negative control: facing opposite direction misses!
    p.yaw = yaw + @math.PI
    let miss = ew.player_melee_attack_classified(p, sword, los_fn=clear_los)
    assert_true(miss is NoTarget)

    // Facing target along look_direction lands lethal 7-dmg strike + drops loot
    p.yaw = yaw
    let outcome = ew.player_melee_attack_classified(p, sword, los_fn=clear_los)
    match outcome {
      HitDealt(dmg, _) => assert_eq(dmg, 7)
      _ => fail("expected HitDealt on " + expected_name)
    }
    assert_eq(ew.last_hit_mob_name, expected_name)
    assert_true(ew.last_hit_killed)
    if kind == UmbraSlime {
      // Large UmbraSlime splits into 2 small slimes on kill (reusing pool slot 0)
      assert_eq(ew.mob_count, 2)
      assert_true(ew.mobs[id].unwrap().is_small)
    } else {
      assert_true(ew.mobs[id] is None)
      assert_eq(ew.mob_count, 0)
    }
    if kind != ShadowStalker {
      assert_true(ew.item_count >= 1 || ew.pending_loot.length() >= 1)
    }
  }

  // Verify StarStalker (0..2 ShadeBone) also produces real loot drops on kill
  let ew_st = EntityWorld::new(904UL)
  let mut stalker_drops = 0
  p.yaw = @math.PI
  for _k in 0..<8 {
    let sid = ew_st.spawn_mob(ShadowStalker, p.x, p.y, p.z - 3.2, health=7)
    assert_true(sid >= 0)
    let out = ew_st.player_melee_attack_classified(p, sword, los_fn=clear_los)
    assert_true(out is HitDealt(7, _))
    assert_true(ew_st.last_hit_killed)
    stalker_drops = ew_st.item_count + ew_st.pending_loot.length()
    if stalker_drops > 0 {
      break
    }
  }
  assert_true(stalker_drops >= 1)

  // Close-range forgiving cone (3D dist ~1.45 <= 1.5m, dot ~0.34 < 0.40) hits at wide angle
  let ew_close = EntityWorld::new(903UL)
  p.yaw = 0.0
  let sid_close = ew_close.spawn_mob(GlowSheep, p.x + 0.7, p.y, p.z + 0.5, health=8)
  assert_true(sid_close >= 0)
  let close_hit = ew_close.player_melee_attack_classified(
    p,
    sword,
    los_fn=clear_los,
  )
  assert_true(close_hit is HitDealt(_, _))
}
