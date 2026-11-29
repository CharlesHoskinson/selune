///|
/// Held-out black-box acceptance suite for SC2-007 and SC2-008:
/// 2x2 & 3x3 shaped/shapeless crafting recipes (>=24, 4 tool tiers, atomic
/// craft refusal on full inventory) and Silverfire Furnace fuel/smelt machine.

///|
fn clear_grid(grid : FixedArray[@survival.Slot]) -> Unit {
  for i in 0..<grid.length() {
    grid[i] = Empty
  }
}

///|
fn tick_furnace_ms(
  f : @survival.Furnace,
  total_ms : Int,
  step_ms : Int,
  paused : Bool,
) -> Int {
  let mut elapsed = 0
  let mut produced = 0
  while elapsed < total_ms {
    let dt = if total_ms - elapsed < step_ms {
      total_ms - elapsed
    } else {
      step_ms
    }
    if f.tick(dt, paused) {
      produced += 1
    }
    elapsed += dt
  }
  produced
}

///|
test "sc2_007_recipe_book_has_at_least_24_recipes_and_all_4_tool_tiers" {
  let recipes = @survival.all_recipes()
  assert_true(recipes.length() >= 24)
  let required : Array[@survival.ItemId] = [
    Planks,
    Stick,
    CraftingTable,
    Furnace,
    Chest,
    Torch,
    Door,
    WoodPickaxe,
    WoodAxe,
    WoodShovel,
    WoodSword,
    StonePickaxe,
    StoneAxe,
    StoneShovel,
    StoneSword,
    MoonsteelPickaxe,
    MoonsteelAxe,
    MoonsteelShovel,
    MoonsteelSword,
    SilverfirePickaxe,
    SilverfireAxe,
    SilverfireShovel,
    SilverfireSword,
  ]
  for req in required {
    let mut found = false
    for r in recipes {
      if r.output == req {
        found = true
        break
      }
    }
    assert_true(found)
  }
}

///|
test "sc2_007_hand_grid_crafts_planks_and_trims_shaped_patterns" {
  let inv = @survival.Inventory::new()
  // 1 Wood log in 2x2 hand grid -> 4 Planks atomically
  clear_grid(inv.craft_grid)
  inv.craft_grid[0] = Stack(Wood, 1, 0)
  assert_eq(@survival.craft_preview(inv.craft_grid, 2), Stack(Planks, 4, 0))
  let crafted = @survival.craft_confirm(inv, 2)
  assert_true(crafted > 0)
  assert_eq(inv.craft_grid[0], Empty)
  assert_eq(inv.total_count(Planks), 4)
  // Shaped trimming: Planks over Planks in left col vs right col both craft Sticks
  clear_grid(inv.craft_grid)
  inv.craft_grid[0] = Stack(Planks, 1, 0)
  inv.craft_grid[2] = Stack(Planks, 1, 0)
  match @survival.craft_preview(inv.craft_grid, 2) {
    Stack(Stick, cnt, _) => assert_true(cnt >= 2)
    _ => fail("expected Stick preview in left col of 2x2 grid")
  }
  clear_grid(inv.craft_grid)
  inv.craft_grid[1] = Stack(Planks, 1, 0)
  inv.craft_grid[3] = Stack(Planks, 1, 0)
  match @survival.craft_preview(inv.craft_grid, 2) {
    Stack(Stick, cnt, _) => assert_true(cnt >= 2)
    _ => fail("expected Stick preview in right col of 2x2 grid")
  }
}

///|
test "sc2_007_tier3_pickaxe_requires_3x3_table_and_crafts_atomically" {
  let inv = @survival.Inventory::new()
  // 3x3 Moonsteel Pickaxe pattern:
  // [M, M, M]
  // [_, S, _]
  // [_, S, _]
  clear_grid(inv.craft_grid)
  inv.craft_grid[0] = Stack(MoonsteelIngot, 1, 0)
  inv.craft_grid[1] = Stack(MoonsteelIngot, 1, 0)
  inv.craft_grid[2] = Stack(MoonsteelIngot, 1, 0)
  inv.craft_grid[4] = Stack(Stick, 1, 0)
  inv.craft_grid[7] = Stack(Stick, 1, 0)
  // 2x2 hand grid cannot craft 3x3 Moonsteel Pickaxe
  assert_eq(@survival.craft_preview(inv.craft_grid, 2), Empty)
  assert_eq(@survival.craft_confirm(inv, 2), 0)
  // 3x3 Crafting Table matches and produces MoonsteelPickaxe with durability 251
  assert_eq(
    @survival.craft_preview(inv.craft_grid, 3),
    Stack(MoonsteelPickaxe, 1, 251),
  )
  let ok = @survival.craft_confirm(inv, 3)
  assert_true(ok > 0)
  // All 5 inputs consumed atomically
  for i in 0..<9 {
    assert_eq(inv.craft_grid[i], Empty)
  }
  assert_eq(inv.total_count(MoonsteelPickaxe), 1)
  match inv.get_slot(0) {
    Stack(MoonsteelPickaxe, 1, dur) => assert_eq(dur, 251)
    _ => fail("expected crafted MoonsteelPickaxe in inventory slot 0")
  }
}

///|
test "sc2_007_full_inventory_refuses_craft_without_consuming_inputs" {
  let inv = @survival.Inventory::new()
  for i in 0..<@survival.INVENTORY_SLOTS {
    inv.set_slot(i, Stack(Stone, 64, 0))
  }
  // Torch recipe (Coal over Stick) in 2x2 grid
  clear_grid(inv.craft_grid)
  inv.craft_grid[0] = Stack(Coal, 2, 0)
  inv.craft_grid[2] = Stack(Stick, 2, 0)
  match @survival.craft_preview(inv.craft_grid, 2) {
    Stack(Torch, cnt, _) => {
      assert_true(cnt > 0)
      assert_false(inv.can_fit(Torch, cnt))
    }
    _ => fail("expected Torch recipe preview")
  }
  // Confirm must refuse and leave inputs untouched
  assert_eq(@survival.craft_confirm(inv, 2), 0)
  assert_eq(inv.craft_grid[0], Stack(Coal, 2, 0))
  assert_eq(inv.craft_grid[2], Stack(Stick, 2, 0))
  assert_eq(inv.total_count(Torch), 0)
}

///|
test "sc2_008_furnace_fuel_times_smelt_table_and_8_iron_on_1_coal" {
  // Fuel burn durations per spec
  assert_eq(@survival.ItemId::Wood.fuel_burn_ms(), 15000)
  assert_eq(@survival.ItemId::Planks.fuel_burn_ms(), 15000)
  assert_eq(@survival.ItemId::Stick.fuel_burn_ms(), 5000)
  assert_eq(@survival.ItemId::Coal.fuel_burn_ms(), 80000)
  // Smelting table
  assert_eq(@survival.smelt_output_for(RawIron, false).0, Some(IronIngot))
  assert_eq(
    @survival.smelt_output_for(RawMoonsteel, false).0,
    Some(MoonsteelIngot),
  )
  assert_eq(@survival.smelt_output_for(Sand, false).0, Some(Glass))
  assert_eq(@survival.smelt_output_for(Cobblestone, false).0, Some(Stone))
  assert_eq(
    @survival.smelt_output_for(RawGlowMutton, false).0,
    Some(GlowMutton),
  )
  // Scenario: 8 Raw Iron + 1 Coal over 80 seconds -> 8 Iron Ingots, Idle
  let f = @survival.Furnace::new()
  assert_eq(f.state, Idle)
  f.input = Stack(RawIron, 8, 0)
  f.fuel = Stack(Coal, 1, 0)
  // First tick ignites fuel (Idle -> Burning)
  let _ = f.tick(50, false)
  assert_eq(f.state, Burning)
  assert_eq(f.fuel, Empty)
  // Remaining 79,950 ms produces all 8 ingots
  let _ = tick_furnace_ms(f, 79950, 50, false)
  // One extra tick to settle to Idle once burn_left_ms == 0
  let _ = f.tick(50, false)
  assert_eq(f.output, Stack(IronIngot, 8, 0))
  assert_eq(f.input, Empty)
  assert_eq(f.fuel, Empty)
  assert_eq(f.state, Idle)
}

///|
test "sc2_008_furnace_full_output_stops_smelting_and_pause_freezes_progress" {
  // Full 64-item output slot stops smelting without destroying Sand
  let f1 = @survival.Furnace::new()
  f1.input = Stack(Sand, 5, 0)
  f1.fuel = Stack(Coal, 1, 0)
  f1.output = Stack(Glass, 64, 0)
  let _ = tick_furnace_ms(f1, 15000, 100, false)
  assert_eq(f1.output, Stack(Glass, 64, 0))
  assert_eq(f1.input, Stack(Sand, 5, 0))
  // Pausing freezes furnace progress
  let f2 = @survival.Furnace::new()
  f2.input = Stack(RawIron, 2, 0)
  f2.fuel = Stack(Coal, 1, 0)
  let _ = tick_furnace_ms(f2, 4000, 100, false)
  assert_eq(f2.state, Burning)
  assert_eq(f2.progress_ms, 4000)
  let burn_before = f2.burn_left_ms
  // Pause for 30 seconds: progress and burn timer stay frozen
  let _ = tick_furnace_ms(f2, 30000, 100, true)
  assert_eq(f2.progress_ms, 4000)
  assert_eq(f2.burn_left_ms, burn_before)
  assert_eq(f2.output, Empty)
  // Resume for 6 seconds -> completes 1st Iron Ingot
  let _ = tick_furnace_ms(f2, 6000, 100, false)
  assert_eq(f2.output, Stack(IronIngot, 1, 0))
  assert_eq(f2.input, Stack(RawIron, 1, 0))
  // Kernel furnace_tick conservation check
  let (ni, nf, no, bl, pr, sm) = @kernel.furnace_tick(
    4,
    1,
    10,
    5000,
    9500,
    500,
    15000,
  )
  assert_true(ni >= 0 && nf >= 0 && no >= 0 && no <= 64 && bl >= 0 && pr >= 0)
  assert_eq(ni + no, 4 + 10)
  assert_eq(sm, 1)
  // FurnaceStore drops contents on break
  let store = @survival.FurnaceStore::new()
  let pos : @survival.BlockPos = { x: 42, y: 20, z: 41 }
  let fs = store.get_or_create(pos)
  fs.input = Stack(RawIron, 3, 0)
  fs.fuel = Stack(Coal, 2, 0)
  fs.output = Stack(IronIngot, 1, 0)
  let drops = store.remove_and_drop(pos)
  assert_eq(drops.length(), 3)
  assert_true(store.furnaces.get(pos) is None)
  // Two-step Silverfire alloy: IronIngot primes alloy, then TearsShard smelts SilverfireIngot
  let f_alloy = @survival.Furnace::new()
  f_alloy.fuel = Stack(Coal, 1, 0)
  f_alloy.input = Stack(IronIngot, 1, 0)
  let _ = tick_furnace_ms(f_alloy, 10000, 100, false)
  assert_true(f_alloy.alloy_primed)
  assert_eq(f_alloy.input, Empty)
  f_alloy.input = Stack(TearsShard, 1, 0)
  let _ = tick_furnace_ms(f_alloy, 10000, 100, false)
  assert_eq(f_alloy.output, Stack(SilverfireIngot, 1, 0))
  assert_false(f_alloy.alloy_primed)
}
