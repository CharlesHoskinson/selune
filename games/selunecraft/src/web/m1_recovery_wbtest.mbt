///|
/// Milestone 1 acceptance, state-machine, fault-injection, and seeded conservation tests
/// covering `SCG-001`, `SCG-002`, `SCG-003`, `SCG-007`, and `SCG-017`.

///|
test "SCG-001 Independent worlds with the same seed and legacy v2 migration" {
  let store = @browser.MockStorage::new()
  let port = @browser.Mock(store)

  // Seed a legacy selunecraft-save-v2 world (seed 42, custom edit + inventory)
  ignore(mc_new_world(0, 42, 0, 0))
  let leg_st = get_or_init_state()
  let _ = leg_st.world.set_block(50, 20, 50, @world.BLOCK_LANTERN)
  leg_st.inv.slots[5] = Stack(TearsShard, 7, 0)
  let legacy_raw = mc_save()
  assert_true(store.set_item(LEGACY_SAVE_KEY, legacy_raw))

  // World 1 with seed 42
  ignore(mc_new_world_with_journey(0, 42, 0, 0))
  let w1 = get_or_init_state()
  let (w1_id, w1_name) = allocate_unique_world_identity(port, "42", "survival")
  w1.world_id = w1_id
  w1.world_name = w1_name
  let _ = w1.world.set_block(48, 22, 48, @world.BLOCK_MARBLE)
  w1.inv.slots[6] = Stack(IronIngot, 9, 0)
  let h1 = w1.world.world_hash()
  match save_active_world_to_port(port) {
    Saved(rev) => assert_eq(rev, 1)
    _ => abort("expected World 1 save ok")
  }

  // World 2 with the EXACT SAME seed 42, distinct edit & inventory
  ignore(mc_new_world_with_journey(0, 42, 0, 0))
  let w2 = get_or_init_state()
  let (w2_id, w2_name) = allocate_unique_world_identity(port, "42", "survival")
  assert_true(w2_id != w1_id)
  w2.world_id = w2_id
  w2.world_name = w2_name
  let _ = w2.world.set_block(48, 22, 48, @world.BLOCK_GLASS)
  w2.inv.slots[6] = Stack(UmbraGel, 13, 0)
  let h2 = w2.world.world_hash()
  assert_true(h1 != h2)
  match save_active_world_to_port(port) {
    Saved(rev) => assert_eq(rev, 1)
    _ => abort("expected World 2 save ok")
  }

  // World list contains legacy + both same-seed worlds independently
  let idx = load_or_migrate_world_index(port)
  assert_eq(idx.slots.length(), 3)
  let p1 = read_world_slot_payload(port, w1_id).unwrap()
  let p2 = read_world_slot_payload(port, w2_id).unwrap()
  assert_true(mc_load(p1) != 0)
  let r1 = get_or_init_state()
  assert_eq(r1.world.get_block(48, 22, 48), @world.BLOCK_MARBLE)
  assert_eq(r1.inv.total_count(IronIngot), 9)
  assert_eq(r1.inv.total_count(UmbraGel), 0)
  assert_eq(r1.world.world_hash(), h1)

  assert_true(mc_load(p2) != 0)
  let r2 = get_or_init_state()
  assert_eq(r2.world.get_block(48, 22, 48), @world.BLOCK_GLASS)
  assert_eq(r2.inv.total_count(UmbraGel), 13)
  assert_eq(r2.inv.total_count(IronIngot), 0)
  assert_eq(r2.world.world_hash(), h2)
}

///|
test "SCG-001 Failed replacement preserves prior save under quota error and racing write while allowing export" {
  let store = @browser.MockStorage::new()
  let port = @browser.Mock(store)

  ignore(mc_new_world_with_journey(0, 42, 0, 0))
  let st = get_or_init_state()
  let (wid, wname) = allocate_unique_world_identity(port, "42", "survival")
  st.world_id = wid
  st.world_name = wname
  let _ = st.world.set_block(52, 22, 52, @world.BLOCK_LANTERN)
  st.inv.slots[7] = Stack(Coal, 5, 0)
  match save_active_world_to_port(port) {
    Saved(rev) => assert_eq(rev, 1)
    _ => abort("initial save failed")
  }
  let prior_hash = st.world.world_hash()

  // Edit world in memory, then inject QuotaExceeded on storage
  let _ = st.world.set_block(52, 22, 52, @world.BLOCK_TEARS_CRYSTAL)
  st.inv.slots[7] = Stack(Coal, 12, 0)
  let edited_hash = st.world.world_hash()
  assert_true(edited_hash != prior_hash)
  store.fault = QuotaExceeded
  match save_active_world_to_port(port) {
    QuotaError(_) => ()
    _ => abort("expected QuotaError")
  }
  // Export payload still reflects edited in-memory world
  let exported = mc_save()
  assert_true(exported.contains("\"world_id\":\"" + wid + "\""))

  // Also test index-write failure after staging write succeeds
  store.fault = FailOnKeyPrefix(WORLD_INDEX_KEY)
  match save_active_world_to_port(port) {
    QuotaError(_) => ()
    _ => abort("expected QuotaError on index write")
  }

  // Test racing write detection (expected_rev stale)
  store.fault = NoFault
  match save_active_world_to_port(port, expected_rev=0) {
    RaceError(_) => ()
    _ => abort("expected RaceError")
  }

  // Prior saved slot remains readable and exact!
  let prior_payload = read_world_slot_payload(port, wid).unwrap()
  assert_true(mc_load(prior_payload) != 0)
  let restored_prior = get_or_init_state()
  assert_eq(restored_prior.world.world_hash(), prior_hash)
  assert_eq(restored_prior.world.get_block(52, 22, 52), @world.BLOCK_LANTERN)
  assert_eq(restored_prior.inv.total_count(Coal), 5)

  // Exported edited world also loads cleanly with all edits intact!
  assert_true(mc_load(exported) != 0)
  let restored_edited = get_or_init_state()
  assert_eq(restored_edited.world.world_hash(), edited_hash)
  assert_eq(
    restored_edited.world.get_block(52, 22, 52),
    @world.BLOCK_TEARS_CRYSTAL,
  )
  assert_eq(restored_edited.inv.total_count(Coal), 12)
}

///|
test "SCG-002 Legacy world bootstrap: stone pickaxe -> iron ore -> smelt -> iron pickaxe -> RawMoonsteel" {
  // Legacy Survival world (no Prospector's Camp, no Moonsteel gear)
  ignore(mc_new_world(0, 42, 0, 0))
  let st = get_or_init_state()
  assert_true(st.prospector_journey is None)
  // Verify iron ore exists naturally in legacy world
  let iron_pos = st.world.find_nearest_block(
    56,
    20,
    56,
    @world.BLOCK_IRON_ORE,
    48,
  )
  assert_true(iron_pos is Some(_))

  // Equip Stone Pickaxe and mine 3 reachable iron ore blocks
  for i in 0..<@survival.INVENTORY_SLOTS {
    st.inv.slots[i] = Empty
  }
  st.inv.slots[0] = Stack(StonePickaxe, 1, 132)
  st.inv.slots[1] = Stack(Coal, 4, 0)
  st.inv.slots[2] = Stack(Stick, 4, 0)
  let py = st.world.spawn_height(56, 56)
  let _ = st.world.set_block(56, py, 58, @world.BLOCK_IRON_ORE)
  let _ = st.world.set_block(56, py + 1, 58, @world.BLOCK_FURNACE)
  let _ = st.world.set_block(57, py, 58, @world.BLOCK_CRAFTING_TABLE)
  let _ = st.world.set_block(55, py, 58, @world.BLOCK_MOONSTEEL_ORE)

  // Mine 3 Iron Ore via production hold-to-break path and collect drops
  ignore(mc_set_slot(0))
  for _ in 0..<3 {
    let _ = st.world.set_block(56, py, 58, @world.BLOCK_IRON_ORE)
    select_prospector_fixture(56, py, 58)
    ignore(mc_set_break_held(true))
    for _ in 0..<15 {
      ignore(mc_step(0.1, 0.0, 0.0, 0.0, 0.0, -0.46, false, false, 0.0, 0))
    }
    ignore(mc_set_break_held(false))
    // Walk onto the mined ore cell to pick up dropped RawIron
    st.player.x = 56.5
    st.player.z = 58.2
    ignore(mc_step(0.05, 0.0, 0.0, 0.0, 0.0, -0.46, false, false, 0.0, 0))
  }
  assert_true(st.inv.total_count(RawIron) >= 3)

  // Smelt 3 RawIron -> 3 IronIngot at furnace
  select_prospector_fixture(56, py + 1, 58)
  assert_eq(mc_use(), @world.BLOCK_FURNACE)
  assert_eq(
    mc_furnace_click(3 + prospector_inventory_slot(RawIron), 0, true),
    1,
  )
  assert_eq(mc_furnace_click(3 + prospector_inventory_slot(Coal), 0, true), 1)
  for _ in 0..<305 {
    ignore(mc_step(0.1, 0.0, 0.0, 0.0, 0.0, -0.46, false, false, 0.0, 0))
  }
  assert_eq(mc_furnace_click(2, 0, true), 1)
  mc_close_container()
  assert_true(st.inv.total_count(IronIngot) >= 3)

  // Craft IronPickaxe at crafting table
  select_prospector_fixture(57, py, 58)
  assert_eq(mc_use(), @world.BLOCK_CRAFTING_TABLE)
  assert_eq(mc_inv_click(prospector_inventory_slot(IronIngot), 0, false), 1)
  for slot in [36, 37, 38] {
    assert_eq(mc_inv_click(slot, 1, false), 1)
  }
  assert_eq(mc_inv_click(prospector_inventory_slot(Stick), 0, false), 1)
  for slot in [40, 43] {
    assert_eq(mc_inv_click(slot, 1, false), 1)
  }
  assert_eq(mc_craft_confirm(3), 1)
  mc_close_container()
  assert_eq(st.inv.total_count(IronPickaxe), 1)

  // Move IronPickaxe to slot 0 and mine Moonsteel ore -> drops RawMoonsteel
  let ip_slot = prospector_inventory_slot(IronPickaxe)
  if ip_slot != 0 {
    assert_eq(mc_inv_click(ip_slot, 0, false), 1)
    assert_eq(mc_inv_click(0, 0, false), 1)
    mc_close_container()
  }
  ignore(mc_set_slot(0))
  select_prospector_fixture(55, py, 58)
  ignore(mc_set_break_held(true))
  for _ in 0..<12 {
    ignore(mc_step(0.1, 0.0, 0.0, 0.0, 0.0, -0.46, false, false, 0.0, 0))
  }
  ignore(mc_set_break_held(false))
  assert_eq(st.world.get_block(55, py, 58), @world.BLOCK_AIR)
  assert_true(
    st.inv.total_count(RawMoonsteel) +
    st.entities.world_item_count(RawMoonsteel) >=
    1,
  )
}

///|
test "SCG-002 + SCG-007 Lost pickaxe reloads to iron recovery route and completes camp via IronPickaxe" {
  ignore(mc_new_world_with_journey(0, 42, 0, 0))
  let st = get_or_init_state()
  let journey = st.prospector_journey.unwrap()
  let cache = journey.cache()
  // Deplete camp chest and set stage to Mine with NO eligible pickaxe or Moonsteel
  let chest = st.chests.get_or_create(cache)
  for i in 0..<@survival.CHEST_SLOTS {
    chest.slots[i] = Empty
  }
  for i in 0..<@survival.INVENTORY_SLOTS {
    st.inv.slots[i] = Empty
  }
  st.inv.slots[0] = Stack(StonePickaxe, 1, 132)
  st.inv.slots[1] = Stack(Stick, 4, 0)
  st.inv.slots[2] = Stack(Coal, 4, 0)
  journey.stage = Mine

  // Save & reload -> journal directs player to iron recovery route (`SCG-007`)
  let saved = mc_save()
  assert_true(mc_load(saved) != 0)
  assert_eq(current_prospector_stage(), "recover_mine_iron")

  // Give 3 RawIron -> advances recovery guidance to smelt iron
  let loaded = get_or_init_state()
  loaded.inv.slots[3] = Stack(RawIron, 3, 0)
  assert_eq(current_prospector_stage(), "recover_smelt_iron")

  // Give 3 IronIngot -> advances recovery guidance to craft IronPickaxe
  loaded.inv.slots[3] = Stack(IronIngot, 3, 0)
  assert_eq(current_prospector_stage(), "recover_craft_iron")

  // Craft IronPickaxe at camp crafting table
  select_prospector_fixture(61, cache.y, cache.z)
  assert_eq(mc_use(), @world.BLOCK_CRAFTING_TABLE)
  assert_eq(mc_inv_click(prospector_inventory_slot(IronIngot), 0, false), 1)
  for slot in [36, 37, 38] {
    assert_eq(mc_inv_click(slot, 1, false), 1)
  }
  assert_eq(mc_inv_click(prospector_inventory_slot(Stick), 0, false), 1)
  for slot in [40, 43] {
    assert_eq(mc_inv_click(slot, 1, false), 1)
  }
  assert_eq(mc_craft_confirm(3), 1)
  mc_close_container()
  assert_eq(current_prospector_stage(), "mine")

  // Mine the marked Moonsteel seam with IronPickaxe -> drops RawMoonsteel & completes camp!
  let ip_slot = prospector_inventory_slot(IronPickaxe)
  if ip_slot != 0 {
    assert_eq(mc_inv_click(ip_slot, 0, false), 1)
    assert_eq(mc_inv_click(0, 0, false), 1)
    mc_close_container()
  }
  ignore(mc_set_slot(0))
  select_prospector_fixture(63, cache.y, cache.z)
  ignore(mc_set_break_held(true))
  for _ in 0..<12 {
    ignore(mc_step(0.1, 0.0, 0.0, 0.0, 0.0, -0.46, false, false, 0.0, 0))
  }
  ignore(mc_set_break_held(false))
  assert_eq(loaded.world.get_block(63, cache.y, cache.z), @world.BLOCK_AIR)
  assert_eq(current_prospector_stage(), "complete")
}

///|
test "SCG-003 Full item pool queues Glow-Sheep loot across save/reload and delivers exactly once" {
  ignore(mc_new_world(0, 42, 0, 0))
  let st = get_or_init_state()
  // Fill all 256 item slots far away from player with incompatible Dirt stacks
  for i in 0..<@entities.MAX_ITEMS {
    let fx = 10.0 + (i % 16).to_double()
    let fz = 10.0 + (i / 16).to_double()
    let _ = st.entities.restore_item(Dirt, 64, 0, fx, 22.0, fz, 0)
  }
  assert_eq(st.entities.item_count, @entities.MAX_ITEMS)
  // Spawn a Glow-Sheep at 1 HP in front of the player
  let sx = st.player.x
  let sy = st.player.y
  let sz = st.player.z + 1.8
  let sheep_idx = st.entities.spawn_mob(GlowSheep, sx, sy, sz, health=1)
  assert_true(sheep_idx >= 0)
  // Kill Glow-Sheep via lethal melee hit
  let dealt = st.entities.hit_mob(sheep_idx, 7, st.player.x, st.player.z)
  assert_eq(dealt, 7)
  assert_true(st.entities.mobs[sheep_idx] is None)
  // Undelivered meat and fleece are queued in pending_loot (2 entries)
  assert_eq(st.entities.pending_loot.length(), 2)
  let queued_mutton = st.entities.pending_item_count(RawGlowMutton)
  let queued_wool = st.entities.pending_item_count(GlowWool)
  assert_true(queued_mutton >= 1)
  assert_eq(queued_wool, 1)

  // Save and reload while item pool is still full -> pending_loot preserved
  let saved = mc_save()
  assert_true(mc_load(saved) != 0)
  let loaded = get_or_init_state()
  assert_eq(loaded.entities.item_count, @entities.MAX_ITEMS)
  assert_eq(loaded.entities.pending_loot.length(), 2)
  assert_eq(loaded.entities.pending_item_count(RawGlowMutton), queued_mutton)
  assert_eq(loaded.entities.pending_item_count(GlowWool), queued_wool)

  // Free exactly 2 item pool slots and step simulation
  loaded.entities.items[0] = None
  loaded.entities.items[1] = None
  loaded.entities.item_count = loaded.entities.item_count - 2
  // Move player away so drops stay in world for exact world-item verification
  loaded.player.x = 80.0
  loaded.player.z = 80.0
  let delivered = loaded.entities.drain_pending_loot()
  assert_eq(delivered, 2)
  assert_eq(loaded.entities.pending_loot.length(), 0)
  assert_eq(loaded.entities.world_item_count(RawGlowMutton), queued_mutton)
  assert_eq(loaded.entities.world_item_count(GlowWool), queued_wool)
  // Stepping again must NOT duplicate any loot
  assert_eq(loaded.entities.drain_pending_loot(), 0)
  assert_eq(loaded.entities.world_item_count(RawGlowMutton), queued_mutton)
  assert_eq(loaded.entities.world_item_count(GlowWool), queued_wool)
}

///|
test "SCG-017 Rejects unsupported door on wall face above air and drops at most 1 door on floor removal" {
  ignore(mc_new_world(0, 42, 0, 0))
  let st = get_or_init_state()
  let w = st.world
  // Clear a test column with solid wall at (56, 30, 60) and Air at (56, 29..31, 59)
  for y in 27..<=33 {
    for z in 57..<=61 {
      let _ = w.set_block(56, y, z, @world.BLOCK_AIR)
    }
  }
  let _ = w.set_block(56, 30, 60, @world.BLOCK_STONE)
  // Stand on a solid platform at (56, 29, 57), aim horizontally at wall face (56, 30, 60)
  let _ = w.set_block(56, 28, 57, @world.BLOCK_STONE)
  st.player.x = 56.5
  st.player.y = 29.0
  st.player.z = 57.5
  st.player.yaw = 0.0
  st.player.pitch = 0.0
  st.inv.slots[0] = Stack(Door, 3, 0)
  ignore(mc_set_slot(0))
  // Target cell (56, 30, 59) has Air directly below at (56, 29, 59) -> must reject!
  assert_eq(mc_place(), 0)
  assert_eq(w.get_block(56, 30, 59), @world.BLOCK_AIR)
  assert_eq(w.get_block(56, 31, 59), @world.BLOCK_AIR)
  assert_eq(st.inv.total_count(Door), 3)

  // Now add solid floor at (56, 29, 59) -> door placement succeeds consuming 1 door
  let _ = w.set_block(56, 29, 59, @world.BLOCK_STONE)
  assert_eq(mc_place(), @world.BLOCK_DOOR)
  assert_eq(w.get_block(56, 30, 59), @world.BLOCK_DOOR)
  assert_eq(w.get_block(56, 31, 59), @world.BLOCK_DOOR)
  assert_eq(st.inv.total_count(Door), 2)

  // Mine the floor block (56, 29, 59) in Survival -> BOTH door halves removed, at most 1 Door drop!
  st.inv.slots[1] = Stack(StonePickaxe, 1, 132)
  ignore(mc_set_slot(1))
  let ray : @physics.RayHit = {
    hit: true,
    bx: 56,
    by: 29,
    bz: 59,
    px: 56,
    py: 29,
    pz: 58,
    block_id: @world.BLOCK_STONE,
    dist: 2.0,
  }
  let (broken, drops) = @survival.step_mining(
    st.mining,
    w,
    st.inv,
    1,
    Survival,
    true,
    ray,
    10000,
    st.rng,
  )
  assert_eq(broken, @world.BLOCK_STONE)
  assert_eq(w.get_block(56, 29, 59), @world.BLOCK_AIR)
  assert_eq(w.get_block(56, 30, 59), @world.BLOCK_AIR)
  assert_eq(w.get_block(56, 31, 59), @world.BLOCK_AIR)
  let mut door_drop_total = 0
  for d in drops {
    if d.item == Door {
      door_drop_total = door_drop_total + d.count
    }
  }
  assert_eq(door_drop_total, 1)
}

///|
test "Seeded property check: 64 deterministic trials of A/B slot rollback & loot queue conservation" {
  let rng = @world.Xorshift64::new(0x5E10E001UL)
  let store = @browser.MockStorage::new()
  let port = @browser.Mock(store)
  let mut last_good = ""
  let mut expected_rev = 0
  for step in 0..<64 {
    let payload = "{\"schema\":\"selunecraft-save/2\",\"seed\":\"42\",\"mode\":\"survival\",\"step\":" +
      step.to_string() +
      "}"
    let fault_roll = rng.next_int(4)
    store.fault = match fault_roll {
      0 => QuotaExceeded
      1 => FailOnKeyPrefix(WORLD_INDEX_KEY)
      _ => NoFault
    }
    let meta : WorldSlotMeta = {
      id: "prop-slot",
      name: "Prop World",
      seed: "42",
      mode: "survival",
      difficulty: "moonmeadow",
      active_buf: 0,
      active_key: "",
      rev: expected_rev,
      updated_ms: step.to_double(),
      voxel_edits: step,
      inv_items: 1,
    }
    match save_world_slot_atomic(port, meta, payload, expected_rev~) {
      Saved(r) => {
        assert_eq(r, expected_rev + 1)
        expected_rev = r
        last_good = payload
      }
      QuotaError(_) | RaceError(_) => ()
    }
    store.fault = NoFault
    if last_good.length() > 0 {
      assert_eq(read_world_slot_payload(port, "prop-slot"), Some(last_good))
    }
    // Check loot conservation identity across randomized pool capacities
    let produced = rng.next_int(16)
    let free = rng.next_int(12)
    let pending = rng.next_int(30)
    let (deliv, next_pend) = @formal_kernels.loot_pool_queue_step(
      produced, free, pending,
    )
    assert_eq(deliv + next_pend, produced + pending)
    let (drained, rem) = @formal_kernels.loot_pool_drain_step(next_pend, free)
    assert_eq(drained + rem, next_pend)
  }
}

///|
test "C1 Stale snapshot overwrite is rejected when disk has newer revision (+22 coal preserved)" {
  let store = @browser.MockStorage::new()
  let port = @browser.Mock(store)

  ignore(mc_new_world_with_journey(0, 42, 0, 0))
  let st = get_or_init_state()
  let (wid, wname) = allocate_unique_world_identity(port, "42", "survival")
  st.world_id = wid
  st.world_name = wname
  for i in 0..<@survival.INVENTORY_SLOTS {
    st.inv.slots[i] = Empty
  }
  // Save rev 1 with 0 coal
  match save_active_world_to_port(port) {
    Saved(rev) => assert_eq(rev, 1)
    _ => abort("expected rev 1 save ok")
  }
  assert_eq(st.save_rev, 1)
  let stale_stored = read_world_slot_payload(port, wid).unwrap()
  let stale_exported = mc_save()

  // Receive 22 coal and save rev 2
  st.inv.slots[0] = Stack(Coal, 22, 0)
  match save_active_world_to_port(port) {
    Saved(rev) => assert_eq(rev, 2)
    _ => abort("expected rev 2 save ok")
  }
  assert_eq(st.save_rev, 2)

  // Load older rev-1 snapshot (0 coal) and attempt normal autosave -> MUST reject!
  assert_true(mc_load(stale_stored) != 0)
  assert_eq(get_or_init_state().save_rev, 1)
  assert_eq(get_or_init_state().inv.total_count(Coal), 0)
  match save_active_world_to_port(port) {
    RaceError(_) => ()
    _ => abort("stale snapshot autosave MUST be rejected")
  }
  // Explicit wildcard -1 MUST also be rejected
  match save_active_world_to_port(port, expected_rev=-1) {
    RaceError(_) => ()
    _ => abort("negative expected_rev MUST be rejected")
  }
  // Exported stale snapshot via loaded-rev helper MUST also be rejected
  assert_true(mc_load(stale_exported) != 0)
  match save_active_world_with_loaded_rev(port) {
    RaceError(_) => ()
    _ => abort("exported stale snapshot save MUST be rejected")
  }

  // Reloading from disk preserves the winning rev-2 save with all 22 coal!
  let winner = read_world_slot_payload(port, wid).unwrap()
  assert_true(mc_load(winner) != 0)
  let reloaded = get_or_init_state()
  assert_eq(reloaded.save_rev, 2)
  assert_eq(reloaded.inv.total_count(Coal), 22)

  // Advancing from the reloaded rev-2 world succeeds cleanly to rev 3
  reloaded.inv.slots[0] = Stack(Coal, 25, 0)
  match save_active_world_to_port(port) {
    Saved(rev) => assert_eq(rev, 3)
    _ => abort("expected rev 3 save ok after reloading latest rev")
  }
  let rev3 = read_world_slot_payload(port, wid).unwrap()
  assert_true(mc_load(rev3) != 0)
  assert_eq(get_or_init_state().inv.total_count(Coal), 25)
  assert_eq(get_or_init_state().save_rev, 3)
}

///|
test "C1 Interleaved two-writer race preserves winning buffer across rollback in both directions" {
  let store = @browser.MockStorage::new()
  let port = @browser.Mock(store)
  let wid = "race-world"
  let payload_r1 = "{\"schema\":\"selunecraft-save/2\",\"world_id\":\"race-world\",\"seed\":\"42\",\"mode\":\"survival\",\"save_rev\":1,\"tag\":\"r1\"}"
  let payload_w1 = "{\"schema\":\"selunecraft-save/2\",\"world_id\":\"race-world\",\"seed\":\"42\",\"mode\":\"survival\",\"save_rev\":2,\"tag\":\"w1\"}"
  let payload_w2 = "{\"schema\":\"selunecraft-save/2\",\"world_id\":\"race-world\",\"seed\":\"42\",\"mode\":\"survival\",\"save_rev\":2,\"tag\":\"w2-wins\"}"
  let payload_w1_r3 = "{\"schema\":\"selunecraft-save/2\",\"world_id\":\"race-world\",\"seed\":\"42\",\"mode\":\"survival\",\"save_rev\":3,\"tag\":\"w1-wins-r3\"}"
  let payload_w2_r3 = "{\"schema\":\"selunecraft-save/2\",\"world_id\":\"race-world\",\"seed\":\"42\",\"mode\":\"survival\",\"save_rev\":3,\"tag\":\"w2-loses-r3\"}"
  let make_meta = fn(rev : Int32) -> WorldSlotMeta {
    {
      id: wid,
      name: "Race World",
      seed: "42",
      mode: "survival",
      difficulty: "moonmeadow",
      active_buf: 0,
      active_key: "",
      rev,
      updated_ms: 1.0,
      voxel_edits: rev,
      inv_items: rev,
    }
  }

  // Initial commit rev 1
  match save_world_slot_atomic(port, make_meta(0), payload_r1, expected_rev=0) {
    Saved(1) => ()
    _ => abort("initial rev 1 commit failed")
  }
  let idx1 = load_or_migrate_world_index(port)
  let key_r1 = idx1.slots[0].active_key
  assert_true(key_r1.length() > 0)

  // Direction 1: Writer 1 stages, Writer 2 interrupts and wins rev 2, Writer 1 rolls back
  let w1_staged_key : Ref[String] = { val: "", }
  let w2_won_key : Ref[String] = { val: "", }
  store.on_set_hook = Some(fn(m, key, _val) {
    if key.has_prefix("selunecraft:slot:race-world:w:2:") {
      m.on_set_hook = None
      w1_staged_key.val = key
      match
        save_world_slot_atomic(port, make_meta(1), payload_w2, expected_rev=1) {
        Saved(2) => {
          let idx2 = load_or_migrate_world_index(port)
          w2_won_key.val = idx2.slots[0].active_key
        }
        _ => abort("interleaved writer 2 should win rev 2")
      }
    }
  })
  match save_world_slot_atomic(port, make_meta(1), payload_w1, expected_rev=1) {
    RaceError(_) => ()
    _ => abort("interrupted writer 1 must report RaceError")
  }
  assert_true(w1_staged_key.val.length() > 0)
  assert_true(w2_won_key.val.length() > 0)
  assert_true(w1_staged_key.val != w2_won_key.val)
  // Loser's staged buffer and superseded rev-1 buffer are cleaned up; winner's buffer stays readable!
  assert_eq(store.get_item(w1_staged_key.val), None)
  assert_eq(store.get_item(key_r1), None)
  assert_eq(store.get_item(w2_won_key.val), Some(payload_w2))
  assert_eq(read_world_slot_payload(port, wid), Some(payload_w2))

  // Direction 2: Writer 2 stages for rev 3, Writer 1 interrupts and wins rev 3, Writer 2 rolls back
  let w2_staged_key : Ref[String] = { val: "", }
  let w1_won_key : Ref[String] = { val: "", }
  store.on_set_hook = Some(fn(m, key, _val) {
    if key.has_prefix("selunecraft:slot:race-world:w:3:") {
      m.on_set_hook = None
      w2_staged_key.val = key
      match
        save_world_slot_atomic(
          port,
          make_meta(2),
          payload_w1_r3,
          expected_rev=2,
        ) {
        Saved(3) => {
          let idx3 = load_or_migrate_world_index(port)
          w1_won_key.val = idx3.slots[0].active_key
        }
        _ => abort("interleaved writer 1 should win rev 3")
      }
    }
  })
  match
    save_world_slot_atomic(port, make_meta(2), payload_w2_r3, expected_rev=2) {
    RaceError(_) => ()
    _ => abort("interrupted writer 2 must report RaceError")
  }
  assert_true(w2_staged_key.val != w1_won_key.val)
  assert_eq(store.get_item(w2_staged_key.val), None)
  assert_eq(store.get_item(w2_won_key.val), None)
  assert_eq(store.get_item(w1_won_key.val), Some(payload_w1_r3))
  assert_eq(read_world_slot_payload(port, wid), Some(payload_w1_r3))

  // Direction 3: Post-index-write overwrite race does not delete winner or keep loser stage
  let post_loser_key : Ref[String] = { val: "", }
  let payload_r4_other = "{\"schema\":\"selunecraft-save/2\",\"world_id\":\"race-world\",\"seed\":\"42\",\"mode\":\"survival\",\"save_rev\":4,\"tag\":\"other-r4\"}"
  let other_r4_key = slot_write_buf_key(wid, 4, "other-winner")
  assert_true(store.set_item(other_r4_key, payload_r4_other))
  store.on_set_hook = Some(fn(m, key, _val) {
    if key.has_prefix("selunecraft:slot:race-world:w:4:") {
      post_loser_key.val = key
    } else if key == WORLD_INDEX_KEY {
      m.on_set_hook = None
      let winning_idx : WorldIndex = {
        version: 1,
        active_id: wid,
        next_seq: 2,
        slots: [
          {
            id: wid,
            name: "Race World",
            seed: "42",
            mode: "survival",
            difficulty: "moonmeadow",
            active_buf: 0,
            active_key: other_r4_key,
            rev: 4,
            updated_ms: 4.0,
            voxel_edits: 4,
            inv_items: 4,
          },
        ],
      }
      let _ = m.set_item(WORLD_INDEX_KEY, serialize_world_index_json(winning_idx))
    }
  })
  match save_world_slot_atomic(port, make_meta(3), payload_w1, expected_rev=3) {
    RaceError(_) => ()
    _ => abort("post-index overwrite must report RaceError")
  }
  assert_eq(store.get_item(post_loser_key.val), None)
  assert_eq(store.get_item(other_r4_key), Some(payload_r4_other))
  assert_eq(read_world_slot_payload(port, wid), Some(payload_r4_other))
}

///|
test "C1 One-way legacy migration ignores subsequent writes to LEGACY_SAVE_KEY" {
  let store = @browser.MockStorage::new()
  let port = @browser.Mock(store)

  // Seed an old-style legacy save without world_id or save_rev
  let legacy_v1 = "{\"schema\":\"selunecraft-save/2\",\"seed\":\"42\",\"mode\":\"survival\",\"inventory\":[[0,\"tears_shard\",7,0]]}"
  assert_true(store.set_item(LEGACY_SAVE_KEY, legacy_v1))

  // First load migrates once and persists WORLD_MIGRATED_KEY
  let idx1 = load_or_migrate_world_index(port)
  assert_eq(idx1.slots.length(), 1)
  assert_eq(idx1.slots[0].id, "legacy-42")
  assert_eq(idx1.slots[0].rev, 0)
  assert_eq(store.get_item(WORLD_MIGRATED_KEY), Some("1"))
  assert_eq(read_world_slot_payload(port, "legacy-42"), Some(legacy_v1))

  // Simulate web/main.js subsequently overwriting LEGACY_SAVE_KEY with another world
  let main_js_overwrite = "{\"schema\":\"selunecraft-save/2\",\"world_id\":\"stale-from-main-js\",\"seed\":\"999\",\"mode\":\"survival\",\"inventory\":[]}"
  assert_true(store.set_item(LEGACY_SAVE_KEY, main_js_overwrite))

  // Migration marker prevents re-import or overwriting v2 slots
  let idx2 = load_or_migrate_world_index(port)
  assert_eq(idx2.slots.length(), 1)
  assert_eq(idx2.slots[0].id, "legacy-42")
  assert_eq(read_world_slot_payload(port, "legacy-42"), Some(legacy_v1))
  assert_eq(read_world_slot_payload(port, "stale-from-main-js"), None)
}

///|
test "H5 Out-of-range revisions (>1_000_000 and <0) are rejected cleanly" {
  // Parser rejects rev > MAX_SLOT_REV and rev < 0
  let over_json = "{\"version\":1,\"activeId\":\"w1\",\"nextSeq\":2,\"slots\":[{\"id\":\"w1\",\"name\":\"W1\",\"seed\":\"42\",\"mode\":\"survival\",\"difficulty\":\"moonmeadow\",\"activeBuf\":0,\"activeKey\":\"k1\",\"rev\":1000001,\"updatedMs\":0,\"voxelEdits\":0,\"invItems\":0}]}"
  assert_true(parse_world_index_json(over_json) is None)
  let neg_json = "{\"version\":1,\"activeId\":\"w1\",\"nextSeq\":2,\"slots\":[{\"id\":\"w1\",\"name\":\"W1\",\"seed\":\"42\",\"mode\":\"survival\",\"difficulty\":\"moonmeadow\",\"activeBuf\":0,\"activeKey\":\"k1\",\"rev\":-1,\"updatedMs\":0,\"voxelEdits\":0,\"invItems\":0}]}"
  assert_true(parse_world_index_json(neg_json) is None)

  // Exact upper boundary 1_000_000 parses for read, but saving past 1_000_000 is rejected
  let max_json = "{\"version\":1,\"activeId\":\"w1\",\"nextSeq\":2,\"slots\":[{\"id\":\"w1\",\"name\":\"W1\",\"seed\":\"42\",\"mode\":\"survival\",\"difficulty\":\"moonmeadow\",\"activeBuf\":0,\"activeKey\":\"kmax\",\"rev\":1000000,\"updatedMs\":0,\"voxelEdits\":0,\"invItems\":0}]}"
  assert_true(parse_world_index_json(max_json) is Some(_))

  let store = @browser.MockStorage::new()
  let port = @browser.Mock(store)
  let p_max = "{\"schema\":\"selunecraft-save/2\",\"world_id\":\"w1\",\"seed\":\"42\",\"mode\":\"survival\",\"save_rev\":1000000}"
  assert_true(store.set_item("kmax", p_max))
  assert_true(store.set_item(WORLD_INDEX_KEY, max_json))
  assert_true(store.set_item(WORLD_MIGRATED_KEY, "1"))
  let meta_at_max : WorldSlotMeta = {
    id: "w1",
    name: "W1",
    seed: "42",
    mode: "survival",
    difficulty: "moonmeadow",
    active_buf: 0,
    active_key: "kmax",
    rev: MAX_SLOT_REV,
    updated_ms: 0.0,
    voxel_edits: 0,
    inv_items: 0,
  }
  match
    save_world_slot_atomic(
      port,
      meta_at_max,
      p_max,
      expected_rev=MAX_SLOT_REV,
    ) {
    RaceError(_) => ()
    _ => abort("saving past MAX_SLOT_REV must be rejected")
  }
  // Prior max-rev save remains intact
  assert_eq(read_world_slot_payload(port, "w1"), Some(p_max))

  // Explicit out-of-range expected_rev rejected cleanly
  match save_world_slot_atomic(port, meta_at_max, p_max, expected_rev=1000001) {
    RaceError(_) => ()
    _ => abort("expected_rev > MAX_SLOT_REV must be rejected")
  }
  match save_world_slot_atomic(port, meta_at_max, p_max, expected_rev=-1) {
    RaceError(_) => ()
    _ => abort("expected_rev < 0 must be rejected")
  }

  // Corrupt out-of-domain index on disk is rejected without wiping storage
  assert_true(store.set_item(WORLD_INDEX_KEY, over_json))
  let meta0 : WorldSlotMeta = {
    id: "w1",
    name: "W1",
    seed: "42",
    mode: "survival",
    difficulty: "moonmeadow",
    active_buf: 0,
    active_key: "",
    rev: 0,
    updated_ms: 0.0,
    voxel_edits: 0,
    inv_items: 0,
  }
  match save_world_slot_atomic(port, meta0, p_max, expected_rev=0) {
    RaceError(_) => ()
    _ => abort("out-of-domain disk index must reject write cleanly")
  }
  assert_eq(store.get_item(WORLD_INDEX_KEY), Some(over_json))
}

///|
test "H4 Unconditional Stalker directional attack cue formats all directions with captions disabled" {
  ignore(mc_new_world(0, 42, 0, 0))
  let _ = mc_set_captions_enabled(false)
  assert_false(get_or_init_state().captions_enabled)

  // Inactive telegraph produces hidden cue
  let (act0, dir0, arr0, txt0) = format_stalker_direction_cue(
    false, 10.0, 10.0, 0.0, 14.0, 10.0,
  )
  assert_false(act0)
  assert_eq(dir0, "none")
  assert_eq(arr0, "")
  assert_eq(txt0, "")

  // Player facing +Z (yaw = 0.0): left is +X, right is -X, ahead is +Z, behind is -Z
  let (al, dl, arl, tl) = format_stalker_direction_cue(
    true, 10.0, 10.0, 0.0, 15.0, 10.0,
  )
  assert_true(al)
  assert_eq(dl, "left")
  assert_eq(arl, "←")
  assert_eq(tl, "← Stalker Left")

  let (ar, dr, arr, tr) = format_stalker_direction_cue(
    true, 10.0, 10.0, 0.0, 5.0, 10.0,
  )
  assert_true(ar)
  assert_eq(dr, "right")
  assert_eq(arr, "→")
  assert_eq(tr, "→ Stalker Right")

  let (af, df, arf, tf) = format_stalker_direction_cue(
    true, 10.0, 10.0, 0.0, 10.0, 15.0,
  )
  assert_true(af)
  assert_eq(df, "ahead")
  assert_eq(arf, "↑")
  assert_eq(tf, "↑ Stalker Ahead")

  let (ab, db, arb, tb) = format_stalker_direction_cue(
    true, 10.0, 10.0, 0.0, 10.0, 5.0,
  )
  assert_true(ab)
  assert_eq(db, "behind")
  assert_eq(arb, "↓")
  assert_eq(tb, "↓ Stalker Behind")
}

///|
test "R1 Single-snapshot load binds rev 1 during concurrent rev 2 commit (55 coal preserved)" {
  let store = @browser.MockStorage::new()
  let port = @browser.Mock(store)

  ignore(mc_new_world_with_journey(0, 42, 0, 0))
  let st = get_or_init_state()
  let (wid, wname) = allocate_unique_world_identity(port, "42", "survival")
  st.world_id = wid
  st.world_name = wname
  for i in 0..<@survival.INVENTORY_SLOTS {
    st.inv.slots[i] = Empty
  }
  st.inv.slots[0] = Stack(Coal, 4, 0)
  match save_active_world_to_port(port) {
    Saved(1) => ()
    _ => abort("expected initial rev 1 save ok")
  }
  let idx1 = load_or_migrate_world_index(port)
  let old_slot = idx1.slots[index_find_slot(idx1, wid)]
  let old_key = old_slot.active_key

  // Prepare a newer rev-2 payload with 55 coal
  st.inv.slots[0] = Stack(Coal, 55, 0)
  st.save_rev = 2
  let rev2_payload = mc_save()
  // Reset in-memory state to unrelated inventory before clicking Load
  st.inv.slots[0] = Empty
  st.save_rev = 0

  let newer_key = slot_write_buf_key(wid, 2, "audit-writer-between-load-and-rev-read")
  let injected : Ref[Bool] = { val: false, }
  store.on_get_hook = Some(fn(m, key, _val) {
    if key == old_key && !injected.val {
      injected.val = true
      m.on_get_hook = None
      let cur_idx = parse_world_index_json(m.entries.get(WORLD_INDEX_KEY).unwrap()).unwrap()
      let pos = index_find_slot(cur_idx, wid)
      cur_idx.slots[pos].rev = 2
      cur_idx.slots[pos].active_buf = 1 - cur_idx.slots[pos].active_buf
      cur_idx.slots[pos].active_key = newer_key
      cur_idx.slots[pos].inv_items = 55
      m.entries[newer_key] = rev2_payload
      m.entries[WORLD_INDEX_KEY] = serialize_world_index_json(cur_idx)
      m.entries.remove(old_key)
    }
  })

  // Single-snapshot UI Load path: must return rev 1 with 4 coal, never rev 2!
  match read_world_slot_snapshot(port, wid) {
    Some((payload, snapshot_rev)) => {
      assert_true(injected.val)
      assert_eq(snapshot_rev, 1)
      assert_true(mc_load(payload) != 0)
      bind_loaded_slot_identity(wid, snapshot_rev)
    }
    None => abort("expected rev 1 snapshot payload")
  }
  let loaded = get_or_init_state()
  assert_eq(loaded.world_id, wid)
  assert_eq(loaded.save_rev, 1)
  assert_eq(loaded.inv.total_count(Coal), 4)

  // Subsequent autosave with stale rev 1 MUST fail with conflict and preserve 55 coal!
  match save_active_world_with_loaded_rev(port) {
    RaceError(_) => ()
    _ => abort("stale rev-1 autosave MUST fail after R1 snapshot load")
  }
  match read_world_slot_snapshot(port, wid) {
    Some((final_payload, final_rev)) => {
      assert_eq(final_rev, 2)
      assert_true(mc_load(final_payload) != 0)
      bind_loaded_slot_identity(wid, final_rev)
    }
    None => abort("expected winning rev-2 slot to remain readable")
  }
  assert_eq(get_or_init_state().save_rev, 2)
  assert_eq(get_or_init_state().inv.total_count(Coal), 55)

  // Also verify payload without embedded save_rev binds snapshot_rev from the single index read
  let legacy_store = @browser.MockStorage::new()
  let legacy_port = @browser.Mock(legacy_store)
  let leg_key1 = slot_write_buf_key("leg-r1", 1, "k1")
  let leg_key2 = slot_write_buf_key("leg-r1", 2, "k2")
  let leg_p1 = "{\"schema\":\"selunecraft-save/2\",\"world_id\":\"leg-r1\",\"seed\":\"42\",\"mode\":\"survival\",\"tag\":\"v1\"}"
  let leg_p2 = "{\"schema\":\"selunecraft-save/2\",\"world_id\":\"leg-r1\",\"seed\":\"42\",\"mode\":\"survival\",\"tag\":\"v2\"}"
  legacy_store.entries[leg_key1] = leg_p1
  let leg_idx : WorldIndex = {
    version: 1,
    active_id: "leg-r1",
    next_seq: 2,
    slots: [
      {
        id: "leg-r1",
        name: "Leg",
        seed: "42",
        mode: "survival",
        difficulty: "moonmeadow",
        active_buf: 0,
        active_key: leg_key1,
        rev: 1,
        updated_ms: 1.0,
        voxel_edits: 0,
        inv_items: 0,
      },
    ],
  }
  legacy_store.entries[WORLD_INDEX_KEY] = serialize_world_index_json(leg_idx)
  legacy_store.entries[WORLD_MIGRATED_KEY] = "1"
  legacy_store.on_get_hook = Some(fn(m, k, _v) {
    if k == leg_key1 {
      m.on_get_hook = None
      leg_idx.slots[0].rev = 2
      leg_idx.slots[0].active_key = leg_key2
      m.entries[leg_key2] = leg_p2
      m.entries[WORLD_INDEX_KEY] = serialize_world_index_json(leg_idx)
    }
  })
  match read_world_slot_snapshot(legacy_port, "leg-r1") {
    Some((p, r)) => {
      assert_eq(p, leg_p1)
      assert_eq(r, 1)
    }
    None => abort("expected rev-1 legacy snapshot")
  }
}

///|
test "C1 Post-comparison pre-index-write race heals index and preserves winning 55-coal commit" {
  // Part A: Competing external commit arrives right BEFORE set(WORLD_INDEX_KEY) (`late = true`)
  let store = @browser.MockStorage::new()
  let port = @browser.Mock(store)

  ignore(mc_new_world_with_journey(0, 42, 0, 0))
  let st = get_or_init_state()
  let (wid, wname) = allocate_unique_world_identity(port, "42", "survival")
  st.world_id = wid
  st.world_name = wname
  for i in 0..<@survival.INVENTORY_SLOTS {
    st.inv.slots[i] = Empty
  }
  st.inv.slots[0] = Stack(Coal, 5, 0)
  match save_active_world_to_port(port) {
    Saved(1) => ()
    _ => abort("expected rev 1 save ok")
  }
  let idx1 = load_or_migrate_world_index(port)
  let old_key = idx1.slots[index_find_slot(idx1, wid)].active_key

  // Build competing rev-2 payload with 55 coal
  st.inv.slots[0] = Stack(Coal, 55, 0)
  st.save_rev = 2
  let winner_payload = mc_save()
  let winner_key = slot_write_buf_key(wid, 2, "audit-other-writer")

  // Current tab holds stale rev 1 with 11 coal and attempts to save
  st.inv.slots[0] = Stack(Coal, 11, 0)
  st.save_rev = 1
  let inserted : Ref[Bool] = { val: false, }
  let loser_stage_key : Ref[String] = { val: "", }
  let loser_commit_key : Ref[String] = { val: "", }
  store.on_set_hook = Some(fn(_m, key, _val) {
    if key.has_prefix(slot_write_prefix(wid) + "2:") && key != winner_key {
      loser_stage_key.val = key
    } else if key.has_prefix(slot_commit_prefix(wid) + "2:") {
      loser_commit_key.val = key
    }
  })
  store.before_set_hook = Some(fn(m, key, _val) {
    if key == WORLD_INDEX_KEY && !inserted.val && loser_stage_key.val.length() > 0 {
      inserted.val = true
      m.before_set_hook = None
      let cur_idx = parse_world_index_json(m.entries.get(WORLD_INDEX_KEY).unwrap()).unwrap()
      let pos = index_find_slot(cur_idx, wid)
      cur_idx.slots[pos].active_buf = 1 - cur_idx.slots[pos].active_buf
      cur_idx.slots[pos].active_key = winner_key
      cur_idx.slots[pos].rev = 2
      cur_idx.slots[pos].inv_items = 55
      m.entries[winner_key] = winner_payload
      m.entries[WORLD_INDEX_KEY] = serialize_world_index_json(cur_idx)
      m.entries.remove(old_key)
    }
  })
  match save_active_world_to_port(port) {
    RaceError(_) => ()
    _ => abort("late TOCTOU writer MUST return RaceError")
  }
  assert_true(inserted.val)
  assert_eq(st.save_rev, 1)
  assert_true(loser_stage_key.val.length() > 0)
  assert_true(loser_commit_key.val.length() > 0)
  // Loser's staged buffer and commit record are both removed; winner is healed in WORLD_INDEX_KEY!
  assert_eq(store.entries.get(loser_stage_key.val), None)
  assert_eq(store.entries.get(loser_commit_key.val), None)
  assert_eq(store.entries.get(winner_key), Some(winner_payload))
  let disk_idx = parse_world_index_json(store.entries.get(WORLD_INDEX_KEY).unwrap()).unwrap()
  let disk_slot = disk_idx.slots[index_find_slot(disk_idx, wid)]
  assert_eq(disk_slot.rev, 2)
  assert_eq(disk_slot.active_key, winner_key)
  match read_world_slot_snapshot(port, wid) {
    Some((reloaded_payload, reloaded_rev)) => {
      assert_eq(reloaded_rev, 2)
      assert_true(mc_load(reloaded_payload) != 0)
      assert_eq(get_or_init_state().inv.total_count(Coal), 55)
    }
    None => abort("expected healed winning 55-coal payload to load")
  }

  // Part B: Two concurrent protocol writers attempting rev 1 -> 2 with competing `:c:2:*` records
  let pstore = @browser.MockStorage::new()
  let pport = @browser.Mock(pstore)
  let pwid = "proto-race"
  let base_p1 = "{\"schema\":\"selunecraft-save/2\",\"world_id\":\"proto-race\",\"seed\":\"42\",\"mode\":\"survival\",\"save_rev\":1,\"inventory\":[[0,\"coal\",5,0]]}"
  let win_p2 = "{\"schema\":\"selunecraft-save/2\",\"world_id\":\"proto-race\",\"seed\":\"42\",\"mode\":\"survival\",\"save_rev\":2,\"inventory\":[[0,\"coal\",55,0]]}"
  let lose_p2 = "{\"schema\":\"selunecraft-save/2\",\"world_id\":\"proto-race\",\"seed\":\"42\",\"mode\":\"survival\",\"save_rev\":2,\"inventory\":[[0,\"coal\",11,0]]}"
  let pmeta = fn(rev : Int32, ts : Double) -> WorldSlotMeta {
    {
      id: pwid,
      name: "Proto Race",
      seed: "42",
      mode: "survival",
      difficulty: "moonmeadow",
      active_buf: 0,
      active_key: "",
      rev,
      updated_ms: ts,
      voxel_edits: rev,
      inv_items: 5,
    }
  }
  match save_world_slot_atomic(pport, pmeta(0, 10.0), base_p1, expected_rev=0) {
    Saved(1) => ()
    _ => abort("expected base rev 1 ok")
  }
  // Inject an earlier-timestamp protocol commit record `c:2:peer` + `w:2:peer` right before `set(WORLD_INDEX_KEY)`
  let peer_w = slot_write_buf_key(pwid, 2, "a-peer-wins")
  let peer_c = slot_commit_key(pwid, 2, "a-peer-wins")
  let peer_meta : WorldSlotMeta = {
    id: pwid,
    name: "Proto Race",
    seed: "42",
    mode: "survival",
    difficulty: "moonmeadow",
    active_buf: 1,
    active_key: peer_w,
    rev: 2,
    updated_ms: 15.0,
    voxel_edits: 2,
    inv_items: 55,
  }
  let p_injected : Ref[Bool] = { val: false, }
  pstore.before_set_hook = Some(fn(m, key, _val) {
    if key == WORLD_INDEX_KEY && !p_injected.val {
      p_injected.val = true
      m.before_set_hook = None
      m.entries[peer_w] = win_p2
      m.entries[peer_c] = serialize_world_slot_meta_json(peer_meta)
    }
  })
  // Slower writer (updated_ms = 20.0 > 15.0) MUST lose cleanly, heal index to peer, and keep 55 coal
  match save_world_slot_atomic(pport, pmeta(1, 20.0), lose_p2, expected_rev=1) {
    RaceError(_) => ()
    _ => abort("losing protocol writer MUST return RaceError")
  }
  assert_true(p_injected.val)
  match read_world_slot_snapshot(pport, pwid) {
    Some((loaded_p, loaded_r)) => {
      assert_eq(loaded_r, 2)
      assert_eq(loaded_p, win_p2)
    }
    None => abort("expected winning protocol commit to load")
  }
  // Sequential protocol interleaving inside before_set_hook: exactly ONE writer wins!
  let nested_res : Ref[SaveSlotStatus] = { val: RaceError("unset"), }
  let nested_ran : Ref[Bool] = { val: false, }
  pstore.before_set_hook = Some(fn(m, key, _val) {
    if key == WORLD_INDEX_KEY && !nested_ran.val {
      nested_ran.val = true
      m.before_set_hook = None
      nested_res.val = save_world_slot_atomic(
        pport,
        pmeta(2, 25.0),
        lose_p2,
        expected_rev=2,
      )
    }
  })
  let outer_res = save_world_slot_atomic(
    pport,
    pmeta(2, 30.0),
    "{\"schema\":\"selunecraft-save/2\",\"world_id\":\"proto-race\",\"seed\":\"42\",\"mode\":\"survival\",\"save_rev\":3,\"inventory\":[[0,\"coal\",55,0]]}",
    expected_rev=2,
  )
  assert_true(nested_ran.val)
  // Outer already published `:c:3:` before `set(WORLD_INDEX_KEY)`, so inner saw rev 3 and rejected;
  // exactly one succeeded (`Saved(3)`) and the other got `RaceError`!
  match (outer_res, nested_res.val) {
    (Saved(3), RaceError(_)) => ()
    _ => abort("expected outer Saved(3) and inner RaceError")
  }
}

///|
test "C1 first-save: two fresh instances on same seed allocate distinct IDs and both save independently" {
  let store = @browser.MockStorage::new()
  let port = @browser.StoragePort::Mock(store)
  // Simulate two independent fresh browser contexts opening seed 31415 BEFORE either saves
  let (id_a, name_a) = allocate_unique_world_identity_with_tag(
    port, "31415", "survival", "b111111x222222",
  )
  // Reset local_world_seq as a separate tab's fresh JS heap would have seq=0
  local_world_seq.val = 0
  let (id_b, name_b) = allocate_unique_world_identity_with_tag(
    port, "31415", "survival", "b333333x444444",
  )
  assert_true(id_a != id_b)
  let payload_a = "{\"schema\":\"selunecraft-save/2\",\"world_id\":\"" +
    id_a +
    "\",\"seed\":\"31415\",\"mode\":\"survival\",\"save_rev\":1,\"inventory\":[[0,\"coal\",5,0]]}"
  let payload_b = "{\"schema\":\"selunecraft-save/2\",\"world_id\":\"" +
    id_b +
    "\",\"seed\":\"31415\",\"mode\":\"survival\",\"save_rev\":1,\"inventory\":[[0,\"coal\",22,0]]}"
  let meta_a : WorldSlotMeta = {
    id: id_a,
    name: name_a,
    seed: "31415",
    mode: "survival",
    difficulty: "moonmeadow",
    active_buf: 0,
    active_key: "",
    rev: 0,
    updated_ms: 100.0,
    voxel_edits: 0,
    inv_items: 5,
  }
  let meta_b : WorldSlotMeta = {
    id: id_b,
    name: name_b,
    seed: "31415",
    mode: "survival",
    difficulty: "moonmeadow",
    active_buf: 0,
    active_key: "",
    rev: 0,
    updated_ms: 200.0,
    voxel_edits: 0,
    inv_items: 22,
  }
  assert_eq(save_world_slot_atomic(port, meta_a, payload_a, expected_rev=0), Saved(1))
  assert_eq(save_world_slot_atomic(port, meta_b, payload_b, expected_rev=0), Saved(1))
  let idx = load_or_migrate_world_index(port)
  assert_eq(idx.slots.length(), 2)
  match read_world_slot_snapshot(port, id_a) {
    Some((p, r)) => {
      assert_eq(r, 1)
      assert_true(p.contains("\"coal\",5"))
    }
    None => abort("expected first fresh world to load with 5 coal")
  }
  match read_world_slot_snapshot(port, id_b) {
    Some((p, r)) => {
      assert_eq(r, 1)
      assert_true(p.contains("\"coal\",22"))
    }
    None => abort("expected second fresh world to load with 22 coal")
  }
}
