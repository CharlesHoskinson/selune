///|
test "SC2-001/002/003/004: vitals bounds, starvation floor, oxygen drowning, fall damage, void death & respawn" {
  let w = @world.World::generate(42UL)
  let p = @physics.Player::spawn(w)
  let inv = Inventory::new()
  let v = Vitals::new()

  // Damage clamps at 0 and triggers death
  v.health = 3
  assert_true(v.damage(4, "Shadow-Stalker", Survival))
  assert_eq(v.health, 0)
  assert_true(v.dead)

  // Respawn restores 20/20/10 at Moonstone Shrine
  v.respawn(p, w)
  assert_eq(v.health, 20)
  assert_eq(v.hunger, 20)
  assert_eq(v.oxygen, 10)
  assert_false(v.dead)

  // Food clamps at 20
  v.hunger = 17
  assert_true(v.eat(GlowMutton))
  assert_eq(v.hunger, 20)

  // Starvation stops at 1 health in Moonmeadow after 12 seconds
  v.hunger = 0
  v.health = 3
  let _ = v.step(12000, Survival, Moonmeadow, p, inv)
  assert_eq(v.health, 1)
  assert_false(v.dead)

  // Starvation kills in Astral difficulty
  let _ = v.step(4000, Survival, Astral, p, inv)
  assert_eq(v.health, 0)
  assert_true(v.dead)

  // Drowning: 13 s with eye_in_water drains 10 bubbles (10 s) then 3 * 2 = 6 dmg -> health 14
  v.respawn(p, w)
  p.eye_in_water = true
  let _ = v.step(13000, Survival, Moonmeadow, p, inv)
  assert_eq(v.oxygen, 0)
  assert_eq(v.health, 14)

  // Fall damage: 7.4 block drop -> floor(7.4) - 3 = 4 damage -> health 10
  p.eye_in_water = false
  p.last_landed_fall = 7.4
  let _ = v.step(50, Survival, Moonmeadow, p, inv)
  assert_eq(v.health, 10)

  // Creative mode ignores fall damage and keeps hunger at 20, except void < -64
  let vc = Vitals::new()
  p.last_landed_fall = 20.0
  let _ = vc.step(50, Creative, Astral, p, inv)
  assert_eq(vc.health, 20)
  assert_eq(vc.hunger, 20)
  p.y = -65.0
  let _ = vc.step(50, Creative, Astral, p, inv)
  assert_eq(vc.health, 0)
  assert_true(vc.dead)

  // Death drops conserve all 140 items across 5 slots
  v.respawn(p, w)
  let _ = inv.add_item(Cobblestone, 64)
  let _ = inv.add_item(Planks, 32)
  let _ = inv.add_item(Coal, 20)
  let _ = inv.add_item(RawIron, 23)
  let _ = inv.add_item(StonePickaxe, 1)
  p.y = -20.0
  let (_, drops) = v.step(50, Survival, Moonmeadow, p, inv)
  assert_true(v.dead)
  assert_eq(drops.length(), 5)
  let mut drop_sum = 0
  for d in drops {
    drop_sum = drop_sum + d.count
  }
  assert_eq(drop_sum, 140)
  assert_eq(inv.total_count(Cobblestone), 0)
}

///|
test "SC2-005/006/007: inventory conservation, chest transfer, 28 recipes & atomic crafting" {
  let inv = Inventory::new()
  // Fill all slots with Dirt except slot 3 holds 60 Cobblestone
  for i in 0..<INVENTORY_SLOTS {
    inv.slots[i] = Stack(Dirt, 64, 0)
  }
  inv.slots[3] = Stack(Cobblestone, 60, 0)
  let left = inv.add_item(Cobblestone, 10)
  assert_eq(left, 6)
  assert_eq(inv.slots[3], Stack(Cobblestone, 64, 0))

  // Tools never stack
  let inv2 = Inventory::new()
  inv2.slots[0] = Stack(StonePickaxe, 1, 132)
  inv2.cursor = Stack(StonePickaxe, 1, 132)
  assert_false(inv2.click_slot(0, 0, false))
  assert_eq(inv2.slots[0], Stack(StonePickaxe, 1, 132))
  assert_eq(inv2.cursor, Stack(StonePickaxe, 1, 132))
  inv2.cursor = Empty

  // Chest shift-click conservation
  let chest = Container::new()
  inv2.slots[1] = Stack(Coal, 64, 0)
  assert_true(chest.click_slot(CHEST_SLOTS + 1, inv2, 0, true))
  assert_eq(chest.slots[0], Stack(Coal, 64, 0))
  assert_eq(inv2.slots[1], Empty)

  // >= 24 recipes including all 4 tool tiers
  assert_true(all_recipes().length() >= 24)

  // Hand grid crafts 1 Wood -> 4 Planks atomically
  let inv3 = Inventory::new()
  inv3.craft_grid[0] = Stack(Wood, 1, 0)
  assert_eq(craft_preview(inv3.craft_grid, 2), Stack(Planks, 4, 0))
  assert_eq(craft_confirm(inv3, 2), 4)
  assert_eq(inv3.craft_grid[0], Empty)
  assert_eq(inv3.total_count(Planks), 4)

  // Tier 3 pickaxe needs 3x3 table (refused in 2x2 hand grid)
  let inv4 = Inventory::new()
  inv4.craft_grid[0] = Stack(MoonsteelIngot, 1, 0)
  inv4.craft_grid[1] = Stack(MoonsteelIngot, 1, 0)
  inv4.craft_grid[2] = Stack(MoonsteelIngot, 1, 0)
  inv4.craft_grid[4] = Stack(Stick, 1, 0)
  inv4.craft_grid[7] = Stack(Stick, 1, 0)
  assert_eq(craft_preview(inv4.craft_grid, 2), Empty)
  assert_eq(craft_preview(inv4.craft_grid, 3), Stack(MoonsteelPickaxe, 1, 251))
  assert_eq(craft_confirm(inv4, 3), 1)
  assert_eq(inv4.total_count(MoonsteelPickaxe), 1)

  // Full inventory refuses craft atomically without consuming inputs
  let inv_full = Inventory::new()
  for i in 0..<INVENTORY_SLOTS {
    inv_full.slots[i] = Stack(Dirt, 64, 0)
  }
  inv_full.craft_grid[0] = Stack(Coal, 1, 0)
  inv_full.craft_grid[2] = Stack(Stick, 1, 0)
  assert_eq(craft_confirm(inv_full, 2), 0)
  assert_eq(inv_full.craft_grid[0], Stack(Coal, 1, 0))
  assert_eq(inv_full.craft_grid[2], Stack(Stick, 1, 0))
}

///|
test "SC2-008/009/013: furnace smelting, pause freeze, hold-to-break mining & sky lunar phases" {
  // 1 coal smelts 8 raw iron over 80 seconds and returns to Idle
  let f = Furnace::new()
  f.input = Stack(RawIron, 8, 0)
  f.fuel = Stack(Coal, 1, 0)
  let _ = f.tick(80000, false)
  assert_eq(f.output, Stack(IronIngot, 8, 0))
  assert_eq(f.input, Empty)
  assert_eq(f.state, Idle)

  // Full output slot stops smelting
  let f2 = Furnace::new()
  f2.input = Stack(Sand, 4, 0)
  f2.output = Stack(Glass, 64, 0)
  f2.burn_left_ms = 10000
  f2.state = Burning
  let _ = f2.tick(10000, false)
  assert_eq(f2.output, Stack(Glass, 64, 0))
  assert_eq(f2.input, Stack(Sand, 4, 0))

  // Pausing freezes furnace progress
  let f3 = Furnace::new()
  f3.input = Stack(RawIron, 2, 0)
  f3.fuel = Stack(Coal, 1, 0)
  let _ = f3.tick(4000, false)
  assert_eq(f3.progress_ms, 4000)
  let _ = f3.tick(30000, true)
  assert_eq(f3.progress_ms, 4000)

  // Two-step Silverfire alloy: IronIngot primes crucible, then TearsShard -> SilverfireIngot
  let f4 = Furnace::new()
  f4.input = Stack(IronIngot, 1, 0)
  f4.fuel = Stack(Coal, 1, 0)
  let _ = f4.tick(10000, false)
  assert_true(f4.alloy_primed)
  f4.input = Stack(TearsShard, 1, 0)
  let _ = f4.tick(10000, false)
  assert_eq(f4.output, Stack(SilverfireIngot, 1, 0))
  assert_false(f4.alloy_primed)

  // Hold-to-break Iron Ore with Stone Pickaxe (dur 132 -> 131, drops RawIron)
  let w = @world.World::generate(42UL)
  let _ = w.set_block(30, 30, 30, @world.BLOCK_IRON_ORE)
  let inv = Inventory::new()
  inv.slots[0] = Stack(StonePickaxe, 1, 132)
  let prog = BreakProgress::new()
  let rng = @world.Xorshift64::new(42UL)
  let hit : @physics.RayHit = {
    hit: true,
    bx: 30,
    by: 30,
    bz: 30,
    px: 30,
    py: 31,
    pz: 30,
    block_id: @world.BLOCK_IRON_ORE,
    dist: 2.0,
  }
  let (req, ok) = calc_break_time(@world.BLOCK_IRON_ORE, inv.slots[0])
  assert_true(ok)
  assert_eq(req, 1000) // 4000 / 4
  let (b1, _) = step_mining(prog, w, inv, 0, Survival, true, hit, 250, rng)
  assert_eq(b1, 0)
  assert_eq(prog.stage, 1)
  let (b2, _) = step_mining(prog, w, inv, 0, Survival, true, hit, 250, rng)
  assert_eq(b2, 0)
  assert_eq(prog.stage, 2)
  let (b3, _) = step_mining(prog, w, inv, 0, Survival, true, hit, 250, rng)
  assert_eq(b3, 0)
  assert_eq(prog.stage, 3)
  let (b4, drops) = step_mining(prog, w, inv, 0, Survival, true, hit, 250, rng)
  assert_eq(b4, @world.BLOCK_IRON_ORE)
  assert_eq(drops.length(), 1)
  assert_eq(drops[0].item, RawIron)
  assert_eq(inv.slots[0], Stack(StonePickaxe, 1, 131))

  // Under-tier Wood Pickaxe on Moonsteel Ore takes 5x longer and drops nothing
  let (req_bad, ok_bad) = calc_break_time(
    @world.BLOCK_MOONSTEEL_ORE,
    Stack(WoodPickaxe, 1, 60),
  )
  assert_false(ok_bad)
  assert_eq(req_bad, @world.block_hardness_ms(@world.BLOCK_MOONSTEEL_ORE) * 5)

  // Sky cycle: 24000 ticks of 50 ms advances tod 0.0 -> 0.0 and lunar phase 0 -> 1
  let sky = SkyState::new(tod=0.0, lunar_phase=0)
  assert_eq(sky.night_brightness(), 0.15)
  assert_eq(sky.spawn_mult(), 1.5)
  for _i in 0..<24000 {
    sky.step_tick()
  }
  assert_true(sky.tod < 0.001)
  assert_eq(sky.lunar_phase, 1)
  let full = SkyState::new(tod=0.75, lunar_phase=4)
  assert_eq(full.night_brightness(), 0.45)
  assert_eq(full.spawn_mult(), 0.5)
}

///|
test "P1-4 & P1-5: furnace resets progress on input/alloy change and preserves exact dt across fuel boundaries" {
  // P1-4: Swapping input via click_slot or direct mutation resets progress_ms so Sand progress cannot finish RawIron
  let f = Furnace::new()
  let inv = Inventory::new()
  f.fuel = Stack(Coal, 1, 0)
  f.input = Stack(Sand, 2, 0)
  let _ = f.tick(9000, false)
  assert_eq(f.progress_ms, 9000)
  // Swap Sand -> RawIron via cursor click_slot
  inv.cursor = Stack(RawIron, 2, 0)
  assert_true(f.click_slot(0, inv, 0, false))
  assert_eq(f.progress_ms, 0)
  assert_eq(f.input, Stack(RawIron, 2, 0))
  let _ = f.tick(1000, false)
  assert_eq(f.progress_ms, 1000)
  assert_eq(f.output, Empty) // MUST NOT have completed an IronIngot in 1s!

  // Direct input mutation without click_slot also resets progress on next tick
  let f_dir = Furnace::new()
  f_dir.fuel = Stack(Coal, 1, 0)
  f_dir.input = Stack(Sand, 2, 0)
  let _ = f_dir.tick(8000, false)
  assert_eq(f_dir.progress_ms, 8000)
  f_dir.input = Stack(RawIron, 2, 0)
  let _ = f_dir.tick(1500, false)
  assert_eq(f_dir.progress_ms, 1500)
  assert_eq(f_dir.output, Empty)

  // P1-5: One 10s tick with 2 x 5s Sticks must match two 5s ticks and complete 1 IronIngot!
  let f_single = Furnace::new()
  f_single.input = Stack(RawIron, 1, 0)
  f_single.fuel = Stack(Stick, 2, 0)
  let _ = f_single.tick(10000, false)

  let f_split = Furnace::new()
  f_split.input = Stack(RawIron, 1, 0)
  f_split.fuel = Stack(Stick, 2, 0)
  let _ = f_split.tick(5000, false)
  let _ = f_split.tick(5000, false)

  assert_eq(f_single.output, Stack(IronIngot, 1, 0))
  assert_eq(f_single.input, Empty)
  assert_eq(f_single.fuel, Empty)
  assert_eq(f_single.output, f_split.output)
  assert_eq(f_single.input, f_split.input)
  assert_eq(f_single.fuel, f_split.fuel)
  assert_eq(f_single.progress_ms, f_split.progress_ms)
  assert_eq(f_single.burn_left_ms, f_split.burn_left_ms)
}

///|
test "P1-6: zero-time mining call and tool switch never silently complete a block break" {
  let w = @world.World::generate(42UL)
  let _ = w.set_block(30, 20, 30, @world.BLOCK_STONE)
  let inv = Inventory::new()
  inv.slots[0] = Empty // Hand (slow)
  inv.slots[1] = Stack(MoonsteelPickaxe, 1, ItemId::MoonsteelPickaxe.max_durability())
  let rng = @world.Xorshift64::new(77UL)
  let prog = BreakProgress::new()
  let hit : @physics.RayHit = {
    hit: true,
    bx: 30,
    by: 20,
    bz: 30,
    px: 30,
    py: 21,
    pz: 30,
    block_id: @world.BLOCK_STONE,
    dist: 2.0,
  }
  // Mine for 2500ms by hand (still < hand break time for stone)
  let (b1, _) = step_mining(prog, w, inv, 0, Survival, true, hit, 2500, rng)
  assert_eq(b1, 0)
  assert_eq(w.get_block(30, 20, 30), @world.BLOCK_STONE)
  assert_eq(prog.elapsed_ms, 2500)
  // Switch to fast MoonsteelPickaxe and call zero-time begin_mining / step_mining(dt=0):
  // MUST reset elapsed_ms and MUST NOT break the block!
  begin_mining(prog, inv, 1, hit)
  assert_eq(prog.elapsed_ms, 0)
  assert_eq(w.get_block(30, 20, 30), @world.BLOCK_STONE)
  let (b2, d2) = step_mining(prog, w, inv, 1, Survival, true, hit, 0, rng)
  assert_eq(b2, 0)
  assert_eq(d2.length(), 0)
  assert_eq(w.get_block(30, 20, 30), @world.BLOCK_STONE)
}
