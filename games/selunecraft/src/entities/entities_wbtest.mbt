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
