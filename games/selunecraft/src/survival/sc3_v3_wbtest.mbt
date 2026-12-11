///|
/// SelûneCraft v3 Track T3 unit tests for `src/survival` (10 requirements:
/// SC3-C-001, SC3-C-002, SC3-C-003, SC3-C-004, SC3-C-005,
/// SC3-C-007, SC3-C-010, SC3-C-011, SC3-C-012, SC3-C-013).

///|
test "SC3-C-001 tiered tool progression acceptance and skipped-tier negative control" {
  // Starter material (Wood, Dirt) drops for every tool tier 0..4 in Survival
  for tier in 0..<=4 {
    let wood_drops = drops_for(@world.BLOCK_WOOD, tier, Survival)
    assert_eq(wood_drops.length(), 1)
    assert_eq(wood_drops[0].item, Wood)
    let dirt_drops = drops_for(@world.BLOCK_DIRT, tier, Survival)
    assert_eq(dirt_drops.length(), 1)
    assert_eq(dirt_drops[0].item, Dirt)
  }
  // Stone (min tier 1): hand fails, Wood(1)..Silverfire(4) drop Cobblestone
  assert_eq(drops_for(@world.BLOCK_STONE, 0, Survival).length(), 0)
  for tier in 1..<=4 {
    let d = drops_for(@world.BLOCK_STONE, tier, Survival)
    assert_eq(d.length(), 1)
    assert_eq(d[0].item, Cobblestone)
  }
  // Iron Ore (min tier 2): hand & Wood fail, Stone(2)+ drop RawIron
  assert_eq(drops_for(@world.BLOCK_IRON_ORE, 0, Survival).length(), 0)
  assert_eq(drops_for(@world.BLOCK_IRON_ORE, 1, Survival).length(), 0)
  for tier in 2..<=4 {
    let d = drops_for(@world.BLOCK_IRON_ORE, tier, Survival)
    assert_eq(d.length(), 1)
    assert_eq(d[0].item, RawIron)
  }
  // Moonsteel Ore & Tears Crystal (min tier 3): Wood/Stone fail, tier 3+ drop
  assert_eq(drops_for(@world.BLOCK_MOONSTEEL_ORE, 1, Survival).length(), 0)
  assert_eq(drops_for(@world.BLOCK_MOONSTEEL_ORE, 2, Survival).length(), 0)
  assert_eq(drops_for(@world.BLOCK_MOONSTEEL_ORE, 3, Survival)[0].item, RawMoonsteel)
  assert_eq(drops_for(@world.BLOCK_TEARS_CRYSTAL, 2, Survival).length(), 0)
  assert_eq(drops_for(@world.BLOCK_TEARS_CRYSTAL, 3, Survival)[0].item, TearsShard)
  // Creative drops nothing regardless of tier
  assert_eq(drops_for(@world.BLOCK_WOOD, 4, Creative).length(), 0)
  assert_eq(drops_for(@world.BLOCK_MOONSTEEL_ORE, 4, Creative).length(), 0)

  // Default tier table passes validation
  assert_true(validate_tier_table(default_tier_table()) is Ok(_))

  // Negative control: Moonsteel ore dropping for a wooden tool (tier 1) reports skipped tier
  let bad_table : Array[TierRule] = [
    {
      block_id: @world.BLOCK_MOONSTEEL_ORE,
      material_tier: TIER_MOONSTEEL,
      required_tool_tier: TIER_WOOD,
    },
  ]
  match validate_tier_table(bad_table) {
    Err(msg) => assert_true(msg.contains("skipped tier"))
    Ok(_) => fail("expected skipped tier error")
  }
}

///|
test "SC3-C-002 astral forge smelting with and without fuel" {
  // Acceptance: 1 MoonsteelOre + 1 Coal -> 1 MoonsteelIngot after cook time
  let forge = AstralForge::new()
  forge.input = Stack(MoonsteelOre, 1, 0)
  forge.fuel = Stack(Coal, 1, 0)
  forge.step(ASTRAL_FORGE_COOK_MS)
  assert_eq(forge.input, Empty)
  assert_eq(forge.output, Stack(MoonsteelIngot, 1, 0))

  // Negative control: same forge without fuel keeps input unchanged
  let unlit = AstralForge::new()
  unlit.input = Stack(MoonsteelOre, 1, 0)
  unlit.fuel = Empty
  unlit.step(ASTRAL_FORGE_COOK_MS * 3)
  assert_eq(unlit.input, Stack(MoonsteelOre, 1, 0))
  assert_eq(unlit.output, Empty)
  assert_eq(unlit.progress_ms, 0)
}

///|
test "SC3-C-003 phase-bound Moonwell attunement" {
  let sword = Stack(MoonsteelSword, 1, MoonsteelSword.max_durability())
  let full_table = attunement_table_for_phase(4)
  let rng = @world.Xorshift64::new(12345UL)

  // Acceptance: full-moon phase (4) always picks from full-moon entries
  for _i in 0..<64 {
    match attune(sword, 4, rng) {
      Some(att) => {
        assert_eq(att.phase, 4)
        assert_true(full_table.contains(att))
      }
      None => fail("expected attunement for valid sword")
    }
  }

  // Negative control: new-moon phase (0) can never produce a full-moon-only attunement
  let new_table = attunement_table_for_phase(0)
  for _i in 0..<128 {
    match attune(sword, 0, rng) {
      Some(att) => {
        assert_eq(att.phase, 0)
        assert_true(new_table.contains(att))
        assert_false(full_table.contains(att))
      }
      None => fail("expected attunement for valid sword")
    }
  }

  // Non-tool slot returns None
  assert_eq(attune(Stack(Cobblestone, 4, 0), 4, rng), None)
  assert_eq(attune(Empty, 4, rng), None)
}

///|
test "SC3-C-004 lunar conduit decay, stronger branch merge, cut branch, and cycle" {
  let net = ConduitNetwork::new()
  // Line of 10 conduits from source of strength 8 at x=0
  let setup : Array[ConduitChange] = [
    { pos: { x: 0L, y: 1, z: 0L }, kind: Some(Source(8)) },
  ]
  for i in 1..<=10 {
    setup.push({ pos: { x: i.to_int64(), y: 1, z: 0L }, kind: Some(Wire) })
  }
  net.apply_tick(setup)
  assert_true(net.is_settled())
  assert_eq(net.strength_at(0L, 1, 0L), 8)
  assert_eq(net.strength_at(1L, 1, 0L), 7)
  assert_eq(net.strength_at(7L, 1, 0L), 1)
  assert_eq(net.strength_at(8L, 1, 0L), 0)
  assert_eq(net.strength_at(10L, 1, 0L), 0)

  // Join a stronger branch at x=6 (from source at (6,1,2) -> (6,1,1) -> (6,1,0))
  net.apply_tick([
    { pos: { x: 6L, y: 1, z: 2L }, kind: Some(Source(8)) },
    { pos: { x: 6L, y: 1, z: 1L }, kind: Some(Wire) },
  ])
  // At x=6: original path gave 2, new branch gives 6 -> takes max = 6!
  assert_eq(net.strength_at(6L, 1, 0L), 6)
  assert_eq(net.strength_at(7L, 1, 0L), 5)
  assert_eq(net.strength_at(10L, 1, 0L), 2)
  // Never exceeds 8 even with Source(99)
  net.set_node(0L, 1, 0L, Some(Source(99)))
  assert_eq(net.strength_at(0L, 1, 0L), CONDUIT_MAX_STRENGTH)

  // Negative control: cycle connected to source, then cut source -> drops cleanly to 0
  let cyc = ConduitNetwork::new()
  cyc.apply_tick([
    { pos: { x: 0L, y: 0, z: 0L }, kind: Some(Source(8)) },
    { pos: { x: 1L, y: 0, z: 0L }, kind: Some(Wire) },
    { pos: { x: 2L, y: 0, z: 0L }, kind: Some(Wire) },
    { pos: { x: 2L, y: 0, z: 1L }, kind: Some(Wire) },
    { pos: { x: 1L, y: 0, z: 1L }, kind: Some(Wire) },
  ])
  assert_eq(cyc.strength_at(1L, 0, 0L), 7)
  assert_eq(cyc.strength_at(2L, 0, 0L), 6)
  assert_eq(cyc.strength_at(1L, 0, 1L), 6)
  assert_eq(cyc.strength_at(2L, 0, 1L), 5)
  // Cut the source: entire cycle drops to 0 (no stale strength retained)
  cyc.set_node(0L, 0, 0L, None)
  assert_eq(cyc.strength_at(1L, 0, 0L), 0)
  assert_eq(cyc.strength_at(2L, 0, 0L), 0)
  assert_eq(cyc.strength_at(1L, 0, 1L), 0)
  assert_eq(cyc.strength_at(2L, 0, 1L), 0)
}

///|
test "SC3-C-005 deterministic position-sorted conduit tick settlement" {
  // Competing edits at the same position (0, 1, 0) produce observably different
  // strengths: Source(2) yields 2/1 while Source(7) yields 7/6 across the wire.
  let c_low : ConduitChange = { pos: { x: 0L, y: 1, z: 0L }, kind: Some(Source(2)) }
  let c_high : ConduitChange = { pos: { x: 0L, y: 1, z: 0L }, kind: Some(Source(7)) }
  let c_wire : ConduitChange = { pos: { x: 1L, y: 1, z: 0L }, kind: Some(Wire) }
  let c_tail : ConduitChange = { pos: { x: 2L, y: 1, z: 0L }, kind: Some(Wire) }

  let net_a = ConduitNetwork::new()
  let net_b = ConduitNetwork::new()
  net_a.apply_tick([c_low, c_wire, c_tail, c_high])
  net_b.apply_tick([c_high, c_tail, c_wire, c_low])

  for x in 0L..<=2L {
    assert_eq(net_a.strength_at(x, 1, 0L), net_b.strength_at(x, 1, 0L))
  }
  assert_eq(net_a.strength_at(0L, 1, 0L), 7)
  assert_eq(net_a.strength_at(1L, 1, 0L), 6)
  assert_eq(net_a.strength_at(2L, 1, 0L), 5)

  // Confirm the competing change alone yields a different observable strength (2, not 7).
  let net_low_only = ConduitNetwork::new()
  net_low_only.apply_tick([c_low, c_wire, c_tail])
  assert_eq(net_low_only.strength_at(0L, 1, 0L), 2)
  assert_eq(net_low_only.strength_at(1L, 1, 0L), 1)
  assert_eq(net_low_only.strength_at(2L, 1, 0L), 0)

  // Collision-free ranking: Source(8) vs Source(20) and negative Custom(-190) vs Source(5)
  // never collide regardless of arrival order.
  let s8 : ConduitChange = { pos: { x: 5L, y: 1, z: 0L }, kind: Some(Source(8)) }
  let s20 : ConduitChange = { pos: { x: 5L, y: 1, z: 0L }, kind: Some(Source(20)) }
  let n1 = ConduitNetwork::new()
  let n2 = ConduitNetwork::new()
  n1.apply_tick([s8, s20])
  n2.apply_tick([s20, s8])
  assert_eq(n1.nodes.get({ x: 5L, y: 1, z: 0L }), Some(Source(20)))
  assert_eq(n2.nodes.get({ x: 5L, y: 1, z: 0L }), Some(Source(20)))

  let src5 : ConduitChange = { pos: { x: 8L, y: 1, z: 0L }, kind: Some(Source(5)) }
  let cust_neg : ConduitChange = {
    pos: { x: 8L, y: 1, z: 0L },
    kind: Some(Actuator(Custom(-190))),
  }
  let n3 = ConduitNetwork::new()
  let n4 = ConduitNetwork::new()
  n3.apply_tick([src5, cust_neg])
  n4.apply_tick([cust_neg, src5])
  assert_eq(n3.nodes.get({ x: 8L, y: 1, z: 0L }), Some(Actuator(Custom(-190))))
  assert_eq(n4.nodes.get({ x: 8L, y: 1, z: 0L }), Some(Actuator(Custom(-190))))
  assert_eq(n3.strength_at(8L, 1, 0L), 0)
  assert_eq(n4.strength_at(8L, 1, 0L), 0)
}

///|
test "SC3-C-007 eight-phase lunar cycle advances only on midnight wrap" {
  let sky = SkyState::new(tod=0.0, lunar_phase=0)
  let observed : Array[Int32] = []

  // Step through 16 full days (16 midnights and 16 day wraps)
  for _day in 0..<16 {
    // Advance from 0.0 (dawn) to 0.70 (before midnight): phase MUST NOT change
    let phase_before = sky.lunar_phase
    sky.advance(840000) // 0.70 * 1200s = 840s
    assert_eq(sky.lunar_phase, phase_before)

    // Cross midnight (0.70 -> 0.80): phase advances by exactly 1
    sky.advance(120000) // +120s -> tod = 0.80
    assert_eq(sky.lunar_phase, (phase_before + 1) % 8)
    observed.push(sky.lunar_phase)

    // Cross day wrap (0.80 -> 0.00): phase MUST NOT change!
    let phase_after_midnight = sky.lunar_phase
    sky.advance(240000) // +240s -> wraps to 0.00
    assert_eq(sky.lunar_phase, phase_after_midnight)
  }

  // Sequence repeats 1..7,0 twice over 16 midnights
  assert_eq(observed.length(), 16)
  for i in 0..<8 {
    assert_eq(observed[i], observed[i + 8])
  }
  assert_eq(sky.lunar_phase, 0)

  // Save/reload boundary check just before and just after midnight
  let before_mid = SkyState::new(tod=0.74, lunar_phase=3)
  before_mid.advance(24000) // +24s -> tod = 0.76 (crosses 0.75)
  assert_eq(before_mid.lunar_phase, 4)

  let after_mid = SkyState::new(tod=0.76, lunar_phase=4)
  after_mid.advance(360000) // +360s -> wraps past 1.0 to 0.06 (no midnight)
  assert_eq(after_mid.lunar_phase, 4)
}

///|
test "SC3-C-010 configurable day length range validation and non-mutation on error" {
  let sky = SkyState::new(tod=0.0, lunar_phase=0)
  assert_eq(sky.day_length(), DEFAULT_DAY_LENGTH_S)

  // Set day length to 24 real minutes (1440 seconds)
  assert_true(sky.set_day_length(1440) is Ok(_))
  assert_eq(sky.day_length(), 1440)
  // After 720 s (half day), tod is 0.50; after another 720 s, full day elapsed
  sky.step(720.0)
  assert_true((sky.tod - 0.5).abs() < 0.0001)
  sky.step(720.0)
  assert_true(sky.tod < 0.0001 || sky.tod > 0.9999)
  assert_eq(sky.lunar_phase, 1)

  // Boundary values 120 and 7200 accepted
  assert_true(sky.set_day_length(120) is Ok(_))
  assert_eq(sky.day_length(), 120)
  assert_true(sky.set_day_length(7200) is Ok(_))
  assert_eq(sky.day_length(), 7200)

  // Negative controls: <= 0 and out-of-range rejected WITHOUT mutating current value (7200)
  assert_true(sky.set_day_length(0) is Err(_))
  assert_eq(sky.day_length(), 7200)
  assert_true(sky.set_day_length(-300) is Err(_))
  assert_eq(sky.day_length(), 7200)
  assert_true(sky.set_day_length(119) is Err(_))
  assert_eq(sky.day_length(), 7200)
  assert_true(sky.set_day_length(7201) is Err(_))
  assert_eq(sky.day_length(), 7200)
}

///|
test "SC3-C-011 unlock-gated tool crafting requires unlocked recipe and all ingredients" {
  // Negative control 1: locked recipe with all ingredients present -> rejected, nothing consumed
  let inv = Inventory::new()
  let _ = inv.add_item(MoonsteelIngot, 3)
  let _ = inv.add_item(Stick, 2)
  let locked_res = craft_tool(inv, RECIPE_MOONSTEEL_PICKAXE, [RECIPE_WOOD_PICKAXE])
  assert_eq(locked_res, Err(RecipeLocked(RECIPE_MOONSTEEL_PICKAXE)))
  assert_eq(inv.total_count(MoonsteelIngot), 3)
  assert_eq(inv.total_count(Stick), 2)

  // Negative control 2: unlocked recipe missing 1 ingredient -> rejected, nothing consumed
  let inv_short = Inventory::new()
  let _ = inv_short.add_item(MoonsteelIngot, 2)
  let _ = inv_short.add_item(Stick, 2)
  let short_res = craft_tool(inv_short, RECIPE_MOONSTEEL_PICKAXE, [
    RECIPE_MOONSTEEL_PICKAXE,
  ])
  assert_eq(short_res, Err(MissingIngredient(MoonsteelIngot, 1)))
  assert_eq(inv_short.total_count(MoonsteelIngot), 2)
  assert_eq(inv_short.total_count(Stick), 2)

  // Acceptance: unlocked recipe with all ingredients -> crafts tool & consumes ingredients
  let ok_res = craft_tool(inv, RECIPE_MOONSTEEL_PICKAXE, [
    RECIPE_MOONSTEEL_PICKAXE,
  ])
  assert_eq(
    ok_res,
    Ok(Stack(MoonsteelPickaxe, 1, MoonsteelPickaxe.max_durability())),
  )
  assert_eq(inv.total_count(MoonsteelIngot), 0)
  assert_eq(inv.total_count(Stick), 0)

  // Unknown recipe ID rejected cleanly
  assert_eq(craft_tool(inv, 999, [999]), Err(UnknownRecipe(999)))
}

///|
test "SC3-C-012 astral forge blocked output preserves input and fuel then resumes" {
  // Case 1: full stack of the same output blocks smelting
  let f_full = AstralForge::new()
  f_full.input = Stack(MoonsteelOre, 2, 0)
  f_full.fuel = Stack(Coal, 1, 0)
  f_full.output = Stack(MoonsteelIngot, 64, 0)
  f_full.step(ASTRAL_FORGE_COOK_MS * 2)
  assert_eq(f_full.input, Stack(MoonsteelOre, 2, 0))
  assert_eq(f_full.fuel, Stack(Coal, 1, 0))
  assert_eq(f_full.output, Stack(MoonsteelIngot, 64, 0))

  // Empty output -> resumes cleanly, produces 1 ingot, consumes 1 ore
  f_full.output = Empty
  f_full.step(ASTRAL_FORGE_COOK_MS)
  assert_eq(f_full.input, Stack(MoonsteelOre, 1, 0))
  assert_eq(f_full.output, Stack(MoonsteelIngot, 1, 0))

  // Case 2: unrelated item in output slot blocks smelting
  let f_other = AstralForge::new()
  f_other.input = Stack(MoonsteelOre, 1, 0)
  f_other.fuel = Stack(Coal, 1, 0)
  f_other.output = Stack(Cobblestone, 1, 0)
  f_other.step(ASTRAL_FORGE_COOK_MS * 2)
  assert_eq(f_other.input, Stack(MoonsteelOre, 1, 0))
  assert_eq(f_other.fuel, Stack(Coal, 1, 0))
  assert_eq(f_other.output, Stack(Cobblestone, 1, 0))

  // Empty output -> resumes cleanly
  f_other.output = Empty
  f_other.step(ASTRAL_FORGE_COOK_MS)
  assert_eq(f_other.input, Empty)
  assert_eq(f_other.output, Stack(MoonsteelIngot, 1, 0))
}

///|
test "SC3-C-013 lunar switch drives moonlit door and lamp actuators after settle" {
  let net = ConduitNetwork::new()
  // Switch at (0,1,0) -> Wire at (1,1,0) -> Door at (2,1,0) and Lamp at (1,1,1)
  net.apply_tick([
    { pos: { x: 0L, y: 1, z: 0L }, kind: Some(Switch(false)) },
    { pos: { x: 1L, y: 1, z: 0L }, kind: Some(Wire) },
    { pos: { x: 2L, y: 1, z: 0L }, kind: Some(Actuator(MoonlitDoor)) },
    { pos: { x: 1L, y: 1, z: 1L }, kind: Some(Actuator(Lamp)) },
  ])
  assert_true(net.is_settled())
  assert_false(net.actuator_powered(2L, 1, 0L))
  assert_false(net.actuator_powered(1L, 1, 1L))

  // Toggle switch ON -> settled before events emitted; both actuators change state ONCE
  let on_events = net.toggle_switch(0L, 1, 0L)
  assert_true(net.is_settled())
  assert_eq(on_events.length(), 2)
  assert_true(net.actuator_powered(2L, 1, 0L))
  assert_true(net.actuator_powered(1L, 1, 1L))
  for ev in on_events {
    assert_true(ev.powered)
    assert_eq(ev.strength, 6)
  }

  // Toggle switch OFF -> both actuators turn off cleanly in one settled pass
  let off_events = net.toggle_switch(0L, 1, 0L)
  assert_true(net.is_settled())
  assert_eq(off_events.length(), 2)
  assert_false(net.actuator_powered(2L, 1, 0L))
  assert_false(net.actuator_powered(1L, 1, 1L))
  for ev in off_events {
    assert_false(ev.powered)
    assert_eq(ev.strength, 0)
  }
}
