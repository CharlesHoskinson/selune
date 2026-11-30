///|
/// Milestone 3 Acceptance Tests (`SCG-011`, `SCG-012`, `SCG-013`, `SCG-014`, `SCG-016`, `SCG-020`)
/// covering Starroot cultivation & reload, combat/mining press lock, preset 42/1337/777
/// walkable expedition routes & cave round trips, persistent discovery claim state,
/// Shadow-Stalker readable strike telegraph & evasion, and Shrine Workshop tool repair.

///|
test "SCG-011: Starroot repeat harvest and save/reload before moonrise preserves growth stage" {
  let _ = mc_new_world(0, 42, 0, 0)
  let st = get_or_init_state()
  let w = st.world
  let bx = 50
  let by = 24
  let bz = 50
  // Build a watered dirt bed right next to water
  for dx in -2..<=2 {
    for dz in -2..<=2 {
      let _ = w.set_block(bx + dx, by - 1, bz + dz, @world.BLOCK_DIRT)
      let _ = w.set_block(bx + dx, by, bz + dz, @world.BLOCK_AIR)
      let _ = w.set_block(bx + dx, by + 1, bz + dz, @world.BLOCK_AIR)
    }
  }
  let _ = w.set_block(bx + 1, by - 1, bz, @world.BLOCK_WATER)
  // 1. Place wild mature Starroot (`meta = 0`) and harvest it via step_mining -> yields edible Starroot + StarrootCutting!
  let _ = w.set_block_with_meta(bx, by, bz, @world.BLOCK_STARROOT, 0)
  let ray : @physics.RayHit = {
    hit: true,
    bx,
    by,
    bz,
    px: bx,
    py: by + 1,
    pz: bz,
    block_id: @world.BLOCK_STARROOT,
    dist: 2.0,
  }
  let bp = @survival.BreakProgress::new()
  let mut drops : Array[@survival.ItemDrop] = []
  for _ in 0..<20 {
    let (brk, ds) = @survival.step_mining(
      bp,
      w,
      st.inv,
      0,
      Survival,
      true,
      ray,
      100,
      st.rng,
    )
    if brk > 0 {
      drops = ds
      break
    }
  }
  assert_eq(w.get_block(bx, by, bz), @world.BLOCK_AIR)
  let mut got_food = false
  let mut got_cutting = false
  for d in drops {
    if d.item == Starroot && d.count >= 1 {
      got_food = true
    }
    if d.item == StarrootCutting && d.count >= 1 {
      got_cutting = true
    }
  }
  assert_true(got_food)
  assert_true(got_cutting)
  // 2. Replant the cutting -> stage 0 watered seedling
  assert_true(w.plant_starroot_cutting(bx, by, bz))
  let c0 = mc_crop_info(bx, by, bz)
  assert_true(c0.contains("\"planted\":true"))
  assert_true(c0.contains("\"stage\":0"))
  assert_true(c0.contains("\"watered\":true"))
  assert_true(c0.contains("\"mature\":false"))
  // 3. Save & reload BEFORE moonrise (`SCG-011` Save a crop) -> resumes at stage 0 without extra harvest!
  st.sky.tod = 0.48
  let saved = mc_save()
  assert_true(mc_load(saved) != 0)
  let c_reloaded = mc_crop_info(bx, by, bz)
  assert_true(c_reloaded.contains("\"stage\":0"))
  assert_true(c_reloaded.contains("\"mature\":false"))
  // Negative control: breaking an immature seedling before moonrise yields cutting ONLY, ZERO extra food!
  let st2 = get_or_init_state()
  let (_, imm_drops) = @survival.step_mining(
    @survival.BreakProgress::new(),
    st2.world,
    st2.inv,
    0,
    Survival,
    true,
    ray,
    1000,
    st2.rng,
  )
  for d in imm_drops {
    assert_true(d.item != Starroot)
  }
  // Replant and advance across 3 moonrises (`0 -> 1 -> 2 -> 3`) via `mc_step` crossing tod=0.5!
  assert_true(st2.world.plant_starroot_cutting(bx, by, bz))
  for expected_stage in 1..<=3 {
    st2.sky.tod = 0.499
    let _ = mc_step(0.05, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, 1.0, 0)
    assert_eq(@world.starroot_stage(st2.world.get_meta(bx, by, bz)), expected_stage)
  }
  assert_true(mc_crop_info(bx, by, bz).contains("\"mature\":true"))
}

///|
test "SCG-012: invulnerable mob in front of ore locks press in combat with glance and zero mining progress" {
  let _ = mc_new_world(0, 42, 0, 0)
  let st = get_or_init_state()
  let w = st.world
  let px = 40
  let py = 25
  let pz = 40
  for x in (px - 2)..<=(px + 2) {
    for z in (pz - 2)..<=(pz + 5) {
      let _ = w.set_block(x, py - 1, z, @world.BLOCK_STONE)
      for y in py..<(py + 4) {
        let _ = w.set_block(x, y, z, @world.BLOCK_AIR)
      }
    }
  }
  // Place mineable Iron Ore directly behind the mob along +Z
  let _ = w.set_block(px, py + 1, pz + 3, @world.BLOCK_IRON_ORE)
  st.player.x = px.to_double() + 0.5
  st.player.y = py.to_double()
  st.player.z = pz.to_double() + 0.5
  st.player.yaw = 0.0
  st.player.pitch = 0.0
  st.inv.slots[0] = Stack(StonePickaxe, 1, @survival.ItemId::StonePickaxe.max_durability())
  let _ = mc_set_slot(0)
  // Spawn a GlowSheep right in front of the ore and put it inside its invulnerability window
  let midx = st.entities.spawn_mob(
    GlowSheep,
    px.to_double() + 0.5,
    py.to_double(),
    (pz + 2).to_double(),
  )
  assert_true(midx >= 0)
  match st.entities.mobs[midx] {
    Some(m) => m.invuln_ms = 400
    None => fail("missing mob")
  }
  // Press and hold attack (`mc_attack()` followed by `mc_set_break_held(true)` just like `web/main.js`!)
  let dmg = mc_attack()
  assert_eq(dmg, 0)
  assert_eq(st.last_attack_outcome, "glance")
  assert_true(st.combat_press_locked)
  assert_eq(st.hud_message, "Glancing blow")
  let _ = mc_set_break_held(true)
  assert_false(st.break_held)
  // Hold for 500 ms: ZERO mining progress on the Iron Ore behind!
  for _ in 0..<10 {
    let _ = mc_step(0.05, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, 1.0, 0)
  }
  assert_false(st.mining.active)
  assert_eq(st.mining.elapsed_ms, 0)
  assert_eq(w.get_block(px, py + 1, pz + 3), @world.BLOCK_IRON_ORE)
  // Release button clears combat lock
  let _ = mc_set_break_held(false)
  assert_false(st.combat_press_locked)
}

///|
test "SCG-013 + SCG-014: presets 42, 1337, 777 generate walkable Observatory, Lightwell, Cave round trip, distinct rewards, and persistent claim" {
  for seed_lo in [42, 1337, 777] {
    let _ = mc_new_world_with_journey(0, seed_lo, 0, 0)
    let st = get_or_init_state()
    let ex = match st.expeditions {
      Some(e) => e
      None => fail("expected expedition sites on survival world")
    }
    let shrine_y = st.world.spawn_height(56, 56)
    // 1. Walkable path (NO Creative flight!) from Shrine to Highland Observatory
    assert_true(
      st.world.is_walkable_path(
        56,
        shrine_y,
        56,
        ex.observatory.x,
        ex.observatory.y,
        ex.observatory.z,
      ),
    )
    // 2. Walkable path from Shrine to Canyon Lightwell
    assert_true(
      st.world.is_walkable_path(
        56,
        shrine_y,
        56,
        ex.lightwell.x,
        ex.lightwell.y,
        ex.lightwell.z,
      ),
    )
    // 3. Prospect Cave round trip: Surface -> underground deposit AND underground deposit -> Surface!
    assert_true(
      st.world.is_walkable_path(
        ex.prospect_cave.x,
        ex.prospect_cave.y,
        ex.prospect_cave.z,
        ex.prospect_cave.deposit_x,
        ex.prospect_cave.deposit_y,
        ex.prospect_cave.deposit_z,
      ),
    )
    assert_true(
      st.world.is_walkable_path(
        ex.prospect_cave.deposit_x,
        ex.prospect_cave.deposit_y,
        ex.prospect_cave.deposit_z,
        ex.prospect_cave.x,
        ex.prospect_cave.y,
        ex.prospect_cave.z,
      ),
    )
    // Verify Moonsteel ore deposit actually exists in the cave chamber
    assert_eq(
      st.world.get_block(
        ex.prospect_cave.deposit_x,
        ex.prospect_cave.deposit_y,
        ex.prospect_cave.deposit_z - 1,
      ),
      @world.BLOCK_MOONSTEEL_ORE,
    )
    // 4. H2: Claiming from spawn (~41-55 blocks away) MUST FAIL on all 3 sites & all 3 presets!
    for kind in ["observatory", "lightwell", "prospect_cave"] {
      let remote_res = mc_claim_discovery(kind)
      assert_true(remote_res.contains("\"granted\":false"))
      assert_true(remote_res.contains("\"reason\":\"not_at_site\""))
    }
    assert_eq(st.discoveries_claimed, 0)
    let exp_spawn = mc_expeditions()
    assert_true(exp_spawn.contains("\"rewardAvailable\":false"))
  }
  // Test arrival-gated discovery, distinct rewards (`SCG-013`), and persistent claim across reload (`SCG-014`) on preset 42
  let _ = mc_new_world_with_journey(0, 42, 0, 0)
  let st = get_or_init_state()
  let ex = st.expeditions.unwrap()
  for i in 0..<@survival.INVENTORY_SLOTS {
    st.inv.slots[i] = Empty
  }
  // Remote attempt from (40.5, 25, 40.5) MUST also fail (`H2`)
  st.player.x = 40.5
  st.player.y = 25.0
  st.player.z = 40.5
  let mid_claim = mc_claim_discovery("observatory")
  assert_true(mid_claim.contains("\"granted\":false"))
  assert_true(mid_claim.contains("\"reason\":\"not_at_site\""))
  assert_eq(st.discoveries_claimed, 0)

  // Move player to Highland Observatory -> arrival detected & claim succeeds!
  st.player.x = ex.observatory.x.to_double() + 0.5
  st.player.y = ex.observatory.y.to_double()
  st.player.z = ex.observatory.z.to_double() + 0.5
  let _ = mc_step(0.016, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, 1.0, 0)
  let exp_arrived = mc_expeditions()
  assert_true(
    exp_arrived.contains("\"discovered\":true,\"rewardAvailable\":true"),
  )
  let obs_claim = mc_claim_discovery("observatory")
  assert_true(obs_claim.contains("\"granted\":true"))
  assert_eq(st.inv.total_count(SilverfireIngot), 1)
  assert_eq(st.inv.total_count(TearsShard), 2)
  assert_eq(st.inv.total_count(StarrootCutting), 2)
  assert_eq(st.inv.total_count(MoonsteelIngot), 0)
  // Save & reload -> revisit Observatory: still in journal (`discovered:true`), reward UNAVAILABLE (`granted:false`)!
  let saved = mc_save()
  assert_true(mc_load(saved) != 0)
  let exp_json = mc_expeditions()
  assert_true(exp_json.contains("\"kind\":\"observatory\""))
  assert_true(exp_json.contains("\"discovered\":true,\"rewardAvailable\":false"))
  let obs_reclaim = mc_claim_discovery("observatory")
  assert_true(obs_reclaim.contains("\"granted\":false"))
  assert_true(obs_reclaim.contains("\"alreadyClaimed\":true"))
  let st_re = get_or_init_state()
  assert_eq(st_re.inv.total_count(SilverfireIngot), 1) // no duplicate reward!
  // Trying to claim Lightwell while still at Observatory MUST fail (`not_at_site`)
  let lw_remote = mc_claim_discovery("lightwell")
  assert_true(lw_remote.contains("\"granted\":false"))
  assert_true(lw_remote.contains("\"reason\":\"not_at_site\""))
  // Move to Canyon Lightwell -> claim succeeds and grants distinct reward (`MoonsteelIngot`, `Lantern`, `BakedStarroot`)
  let ex_re = st_re.expeditions.unwrap()
  st_re.player.x = ex_re.lightwell.x.to_double() + 0.5
  st_re.player.y = ex_re.lightwell.y.to_double()
  st_re.player.z = ex_re.lightwell.z.to_double() + 0.5
  let lw_claim = mc_claim_discovery("lightwell")
  assert_true(lw_claim.contains("\"granted\":true"))
  assert_eq(st_re.inv.total_count(MoonsteelIngot), 3)
  assert_eq(st_re.inv.total_count(Lantern), 2)
  assert_eq(st_re.inv.total_count(BakedStarroot), 4)
  // Move to Marked Prospect Cave deposit -> claim succeeds and grants distinct reward (`Torch`, `Coal`)
  st_re.player.x = ex_re.prospect_cave.deposit_x.to_double() + 0.5
  st_re.player.y = ex_re.prospect_cave.deposit_y.to_double()
  st_re.player.z = ex_re.prospect_cave.deposit_z.to_double() + 0.5
  let cave_claim = mc_claim_discovery("prospect_cave")
  assert_true(cave_claim.contains("\"granted\":true"))
  assert_eq(st_re.inv.total_count(Torch), 2)
  assert_eq(st_re.inv.total_count(Coal), 2)
}

///|
test "H1: discovery claims reject atomically when inventory and item pool are full, queue partial overflow durably across reload, and reject duplicates" {
  let _ = mc_new_world_with_journey(0, 42, 0, 0)
  let st = get_or_init_state()
  let ex = st.expeditions.unwrap()
  // Stand at Highland Observatory
  st.player.x = ex.observatory.x.to_double() + 0.5
  st.player.y = ex.observatory.y.to_double()
  st.player.z = ex.observatory.z.to_double() + 0.5
  // (a) Fill all 36 inventory slots and all 256 world item slots with incompatible Dirt stacks
  for i in 0..<@survival.INVENTORY_SLOTS {
    st.inv.slots[i] = Stack(Dirt, 64, 0)
  }
  for i in 0..<@entities.MAX_ITEMS {
    let fx = 10.0 + (i % 16).to_double()
    let fz = 10.0 + (i / 16).to_double()
    let _ = st.entities.restore_item(Dirt, 64, 0, fx, 22.0, fz, 0)
  }
  assert_eq(st.entities.item_count, @entities.MAX_ITEMS)
  let full_res = mc_claim_discovery("observatory")
  assert_true(full_res.contains("\"granted\":false"))
  assert_true(full_res.contains("\"reason\":\"inventory_and_pool_full\""))
  assert_eq(st.discoveries_claimed, 0) // MUST remain unclaimed!
  assert_eq(st.entities.pending_loot.length(), 0)
  assert_eq(st.inv.total_count(SilverfireIngot), 0)
  assert_eq(st.inv.total_count(TearsShard), 0)
  assert_eq(st.inv.total_count(StarrootCutting), 0)

  // (b) Free exactly 1 inventory slot while item pool stays full (256/256):
  //     SilverfireIngot enters slot 0, remaining 2 stacks queue durably in `pending_loot`!
  st.inv.slots[0] = Empty
  let partial_res = mc_claim_discovery("observatory")
  assert_true(partial_res.contains("\"granted\":true"))
  assert_eq(st.discoveries_claimed, 1)
  assert_eq(st.inv.total_count(SilverfireIngot), 1)
  assert_eq(st.entities.pending_loot.length(), 2)
  assert_eq(st.entities.pending_item_count(TearsShard), 2)
  assert_eq(st.entities.pending_item_count(StarrootCutting), 2)
  // Save & reload preserves durable pending_loot + claim state
  let saved = mc_save()
  assert_true(mc_load(saved) != 0)
  let st2 = get_or_init_state()
  assert_eq(st2.discoveries_claimed, 1)
  assert_eq(st2.inv.total_count(SilverfireIngot), 1)
  assert_eq(st2.entities.pending_loot.length(), 2)
  assert_eq(st2.entities.pending_item_count(TearsShard), 2)
  assert_eq(st2.entities.pending_item_count(StarrootCutting), 2)
  // Free 2 item pool slots -> drain delivers TearsShard x2 and StarrootCutting x2 cleanly once!
  st2.entities.items[0] = None
  st2.entities.items[1] = None
  st2.entities.item_count = st2.entities.item_count - 2
  assert_eq(st2.entities.drain_pending_loot(), 2)
  assert_eq(st2.entities.pending_loot.length(), 0)
  assert_eq(st2.entities.world_item_count(TearsShard), 2)
  assert_eq(st2.entities.world_item_count(StarrootCutting), 2)
  assert_eq(st2.entities.drain_pending_loot(), 0)

  // (c) Duplicate claim after valid claim returns granted == false and grants 0 extra items
  st2.inv.slots[1] = Empty
  let dup_res = mc_claim_discovery("observatory")
  assert_true(dup_res.contains("\"granted\":false"))
  assert_true(dup_res.contains("\"alreadyClaimed\":true"))
  assert_eq(st2.inv.total_count(SilverfireIngot), 1)
  assert_eq(st2.entities.world_item_count(TearsShard), 2)
  assert_eq(st2.entities.world_item_count(StarrootCutting), 2)
}

///|
test "SCG-016: shrine workshop requires standing at intact shrine altar, restores bounded durability once, and rejects remote or invalid repairs atomically" {
  let _ = mc_new_world_with_journey(0, 42, 0, 0)
  let st = get_or_init_state()
  for i in 0..<@survival.INVENTORY_SLOTS {
    st.inv.slots[i] = Empty
  }
  // Place worn Moonsteel Pickaxe (durability 200 / 251) in slot 0 and 2 ingots in slot 1
  st.inv.slots[0] = Stack(MoonsteelPickaxe, 1, 200)
  st.inv.slots[1] = Stack(MoonsteelIngot, 2, 0)

  // 0. H3: Remote restore & repair from (40.5, 25, 40.5) MUST FAIL leaving state unchanged!
  st.player.x = 40.5
  st.player.y = 25.0
  st.player.z = 40.5
  let inv_before_remote = mc_inventory()
  let remote_restore = mc_restore_shrine_workshop()
  assert_true(remote_restore.contains("\"ok\":false"))
  assert_true(remote_restore.contains("\"reason\":\"not_at_shrine\""))
  assert_false(st.shrine_workshop_restored)
  let remote_repair = mc_shrine_repair(0)
  assert_true(remote_repair.contains("\"ok\":false"))
  assert_true(remote_repair.contains("\"reason\":\"not_at_shrine\""))
  assert_eq(mc_inventory(), inv_before_remote)

  // Move player onto the Moonstone Shrine pavilion directly beside the intact shrine altar
  let (fx, fy, fz) = match find_shrine_workshop_fixture(st.world) {
    Some(pos) => pos
    None => fail("expected intact Moonstone Shrine altar fixture")
  }
  st.player.x = fx.to_double() + 0.5
  st.player.y = fy.to_double()
  st.player.z = (fz - 2).to_double() + 0.5
  st.inv.slots[1] = Empty

  // 1. Unrestored workshop at shrine rejects repair with zero mutation
  let unrestored_res = mc_shrine_repair(0)
  assert_true(unrestored_res.contains("\"ok\":false"))
  assert_true(unrestored_res.contains("workshop_unrestored"))
  assert_eq(st.inv.slots[0], Stack(MoonsteelPickaxe, 1, 200))

  // 2. Restore workshop at the shrine (`SCG-016`) and verify persistence across reload
  assert_true(mc_restore_shrine_workshop().contains("\"restored\":true"))
  let saved = mc_save()
  assert_true(mc_load(saved) != 0)
  let st2 = get_or_init_state()
  assert_true(st2.shrine_workshop_restored)

  // 2b. H3: Even AFTER restoring workshop, walking away to (40.5, 25, 40.5) rejects repair!
  st2.inv.slots[1] = Stack(MoonsteelIngot, 2, 0)
  st2.player.x = 40.5
  st2.player.y = 25.0
  st2.player.z = 40.5
  let inv_before_away = mc_inventory()
  let away_repair = mc_shrine_repair(0)
  assert_true(away_repair.contains("\"ok\":false"))
  assert_true(away_repair.contains("\"reason\":\"not_at_shrine\""))
  assert_eq(mc_inventory(), inv_before_away)

  // Return to the Moonstone Shrine altar
  st2.player.x = fx.to_double() + 0.5
  st2.player.y = fy.to_double()
  st2.player.z = (fz - 2).to_double() + 0.5
  st2.inv.slots[1] = Empty

  // 3. Invalid repair (too little material): inventory and durability remain bit-for-bit unchanged
  let inv_before_invalid = mc_inventory()
  let bad_res = mc_shrine_repair(0)
  assert_true(bad_res.contains("\"ok\":false"))
  assert_true(bad_res.contains("insufficient_material"))
  assert_eq(mc_inventory(), inv_before_invalid)

  // 4. Valid repair at shrine: add 2 MoonsteelIngots -> consumes exactly 1, clamps durability at max (251) without exceeding!
  st2.inv.slots[1] = Stack(MoonsteelIngot, 2, 0)
  let ok_res = mc_shrine_repair(0)
  assert_true(ok_res.contains("\"ok\":true"))
  assert_eq(st2.inv.total_count(MoonsteelIngot), 1)
  match st2.inv.slots[0] {
    Stack(MoonsteelPickaxe, 1, dur) => assert_eq(dur, 251)
    _ => fail("expected repaired MoonsteelPickaxe")
  }

  // 5. Attempting repair at full durability leaves material untouched!
  assert_true(mc_shrine_repair(0).contains("\"ok\":false"))
  assert_eq(st2.inv.total_count(MoonsteelIngot), 1)

  // 6. H3: If the shrine altar fixture itself is destroyed, repair is rejected!
  st2.inv.slots[0] = Stack(MoonsteelPickaxe, 1, 180)
  let _ = st2.world.set_block(fx, fy, fz, @world.BLOCK_AIR)
  let _ = st2.world.set_block(fx, fy + 1, fz, @world.BLOCK_AIR)
  let broken_fixture_res = mc_shrine_repair(0)
  assert_true(broken_fixture_res.contains("\"ok\":false"))
  assert_true(broken_fixture_res.contains("\"reason\":\"not_at_shrine\""))
  assert_eq(st2.inv.total_count(MoonsteelIngot), 1)
}

///|
test "SCG-020: Shadow-Stalker strike telegraphs direction before impact and misses when player sidesteps" {
  let _ = mc_new_world(0, 42, 0, 0)
  let st = get_or_init_state()
  let w = st.world
  // Flat arena outside the 18-block Shrine sanctuary (`x = 20, z = 20`)
  let ax = 20
  let ay = 24
  let az = 20
  for x in (ax - 4)..<=(ax + 4) {
    for z in (az - 4)..<=(az + 4) {
      let _ = w.set_block(x, ay - 1, z, @world.BLOCK_STONE)
      for y in ay..<(ay + 4) {
        let _ = w.set_block(x, y, z, @world.BLOCK_AIR)
      }
    }
  }
  st.spawn_grace_ms = 0
  st.sky.tod = 0.75 // night
  st.player.x = ax.to_double() + 0.5
  st.player.y = ay.to_double()
  st.player.z = az.to_double() + 0.5
  st.player.yaw = 0.0
  // Spawn Stalker 1.6 blocks ahead along +Z
  let midx = st.entities.spawn_mob(
    ShadowStalker,
    ax.to_double() + 0.5,
    ay.to_double(),
    (az + 2).to_double() - 0.2,
  )
  assert_true(midx >= 0)
  // Step 50 ms -> Stalker commits to strike telegraph BEFORE dealing any damage!
  let hud_tele = mc_step(0.05, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, 1.0, 0)
  assert_eq(st.vitals.health, 20)
  assert_true(hud_tele.contains("\"stalkerStrike\":{\"active\":true"))
  assert_true(mc_captions().contains("Shadow-Stalker strike incoming"))
  // Player reads the telegraph cue and sidesteps 1.6 blocks off the committed Z attack lane!
  st.player.x = st.player.x + 1.6
  for _ in 0..<16 {
    let _ = mc_step(0.05, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, 1.0, 0)
  }
  // Strike resolves and MISSES cleanly -> player keeps full 20 health!
  assert_eq(st.vitals.health, 20)
  // Positive control: when player stays in the committed strike lane without evading, the strike lands!
  let _ = st.entities.clear_hostiles_near(ax.to_double(), az.to_double(), 10.0)
  st.player.x = ax.to_double() + 0.5
  st.player.z = az.to_double() + 0.5
  let _ = st.entities.spawn_mob(
    ShadowStalker,
    ax.to_double() + 0.5,
    ay.to_double(),
    (az + 2).to_double() - 0.2,
  )
  for _ in 0..<18 {
    let _ = mc_step(0.05, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, 1.0, 0)
  }
  assert_true(st.vitals.health < 20)
}
