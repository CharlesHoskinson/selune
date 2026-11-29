///|
/// Held-out black-box acceptance suite for SC2-005 and SC2-006:
/// 36-slot inventory (9 hotbar + 27 backpack), stack 64/1 conservation across
/// pickup/drop/click/split/merge/shift, and 27-slot Moonstone Chest transfers.

///|
fn count_slot_item(slot : @survival.Slot, item : @survival.ItemId) -> Int {
  match slot {
    Empty => 0
    Stack(it, cnt, _) => if it == item { cnt } else { 0 }
  }
}

///|
fn total_with_cursor(
  inv : @survival.Inventory,
  item : @survival.ItemId,
) -> Int {
  let mut sum = count_slot_item(inv.cursor, item)
  for i in 0..<@survival.INVENTORY_SLOTS {
    sum += count_slot_item(inv.get_slot(i), item)
  }
  sum
}

///|
fn total_inv_and_chest(
  inv : @survival.Inventory,
  chest : @survival.Container,
  item : @survival.ItemId,
) -> Int {
  total_with_cursor(inv, item) + chest.total_count(item)
}

///|
test "sc2_005_inventory_dimensions_stack_limits_and_kernel_arithmetic" {
  assert_eq(@survival.HOTBAR_SLOTS, 9)
  assert_eq(@survival.BACKPACK_SLOTS, 27)
  assert_eq(@survival.INVENTORY_SLOTS, 36)
  let inv = @survival.Inventory::new()
  assert_eq(inv.slots.length(), 36)
  // Blocks & materials stack to 64
  let stack64 : Array[@survival.ItemId] = [
    Stone, Cobblestone, Planks, Coal, RawIron, IronIngot, TearsShard, GlowMutton,
  ]
  for it in stack64 {
    assert_eq(it.max_stack(), 64)
    assert_false(it.is_tool())
  }
  // All 16 tools stack to 1 with spec tier/speed/durability/melee damage
  let tools : Array[(@survival.ItemId, Int, Int, Int)] = [
    (WoodPickaxe, 1, 2, 60),
    (WoodAxe, 1, 2, 60),
    (WoodShovel, 1, 2, 60),
    (WoodSword, 1, 2, 60),
    (StonePickaxe, 2, 4, 132),
    (StoneAxe, 2, 4, 132),
    (StoneShovel, 2, 4, 132),
    (StoneSword, 2, 4, 132),
    (MoonsteelPickaxe, 3, 6, 251),
    (MoonsteelAxe, 3, 6, 251),
    (MoonsteelShovel, 3, 6, 251),
    (MoonsteelSword, 3, 6, 251),
    (SilverfirePickaxe, 4, 9, 1562),
    (SilverfireAxe, 4, 9, 1562),
    (SilverfireShovel, 4, 9, 1562),
    (SilverfireSword, 4, 9, 1562),
  ]
  for entry in tools {
    let (it, tier, speed, dur) = entry
    assert_true(it.is_tool())
    assert_eq(it.max_stack(), 1)
    assert_eq(it.tool_tier(), tier)
    assert_eq(it.tool_speed(), speed)
    assert_eq(it.max_durability(), dur)
  }
  assert_eq(@survival.ItemId::WoodSword.melee_damage(), 3)
  assert_eq(@survival.ItemId::StoneSword.melee_damage(), 5)
  assert_eq(@survival.ItemId::MoonsteelSword.melee_damage(), 7)
  assert_eq(@survival.ItemId::SilverfireSword.melee_damage(), 9)
  assert_eq(@survival.ItemId::Stone.melee_damage(), 1)
  // Kernel merge_stacks, split_stack, transfer conservation
  assert_eq(@kernel.merge_stacks(40, 50, 64), (64, 26))
  assert_eq(@kernel.merge_stacks(1, 1, 1), (1, 1))
  assert_eq(@kernel.merge_stacks(0, 12, 64), (12, 0))
  for n in 1..<=64 {
    let (a, b) = @kernel.split_stack(n)
    assert_true(a >= 0 && b >= 0)
    assert_eq(a + b, n)
  }
  let (s1, d1) = @kernel.transfer(50, 40, 50, 64)
  assert_eq(s1 + d1, 90)
  assert_true(d1 <= 64 && s1 >= 0)
}

///|
test "sc2_005_partial_stack_fill_and_remainder" {
  let inv = @survival.Inventory::new()
  for i in 0..<@survival.INVENTORY_SLOTS {
    inv.set_slot(i, Stack(Stone, 64, 0))
  }
  inv.set_slot(3, Stack(Cobblestone, 60, 0))
  // Add 10 Cobblestone: fills slot 3 to 64 and leaves 6 unadded
  let rem = inv.add_item(Cobblestone, 10)
  assert_eq(inv.get_slot(3), Stack(Cobblestone, 64, 0))
  assert_eq(inv.total_count(Cobblestone), 64)
  assert_eq(rem, 6)
}

///|
test "sc2_005_drop_selected_single_and_whole_stack" {
  let inv = @survival.Inventory::new()
  inv.set_slot(2, Stack(Dirt, 10, 0))
  // Q: drop single item
  match inv.drop_selected(2, false, 10.5, 20.0, 30.5) {
    Some(d) => {
      assert_eq(d.item, Dirt)
      assert_eq(d.count, 1)
      assert_eq(d.x, 10.5)
      assert_eq(d.y, 20.0)
      assert_eq(d.z, 30.5)
    }
    None => fail("expected single-item drop")
  }
  assert_eq(inv.get_slot(2), Stack(Dirt, 9, 0))
  // Ctrl+Q: drop whole stack
  match inv.drop_selected(2, true, 10.5, 20.0, 30.5) {
    Some(d) => {
      assert_eq(d.item, Dirt)
      assert_eq(d.count, 9)
    }
    None => fail("expected whole-stack drop")
  }
  assert_eq(inv.get_slot(2), Empty)
  // Empty slot drop returns None
  assert_true(inv.drop_selected(2, false, 0.0, 0.0, 0.0) is None)
}

///|
test "sc2_005_click_merge_split_shift_and_tool_non_stacking" {
  let inv = @survival.Inventory::new()
  inv.set_slot(0, Stack(Planks, 40, 0))
  inv.set_slot(1, Stack(Planks, 50, 0))
  // Left-click slot 0 to pick up 40 Planks, left-click slot 1 to merge -> (64, 26)
  assert_true(inv.click_slot(0, 0, false))
  assert_eq(inv.get_slot(0), Empty)
  assert_eq(inv.cursor, Stack(Planks, 40, 0))
  assert_true(inv.click_slot(1, 0, false))
  assert_eq(inv.get_slot(1), Stack(Planks, 64, 0))
  assert_eq(inv.cursor, Stack(Planks, 26, 0))
  assert_eq(total_with_cursor(inv, Planks), 90)
  // Right-click empty slot 2 places 1 Plank from cursor
  assert_true(inv.click_slot(2, 1, false))
  assert_eq(inv.get_slot(2), Stack(Planks, 1, 0))
  assert_eq(inv.cursor, Stack(Planks, 25, 0))
  assert_eq(total_with_cursor(inv, Planks), 90)
  // Place cursor onto empty slot 3
  assert_true(inv.click_slot(3, 0, false))
  assert_eq(inv.cursor, Empty)
  assert_eq(inv.get_slot(3), Stack(Planks, 25, 0))
  // Right-click slot 3 with empty cursor splits stack in half conserving 25
  assert_true(inv.click_slot(3, 1, false))
  assert_eq(total_with_cursor(inv, Planks), 90)
  let c_cnt = count_slot_item(inv.cursor, Planks)
  let s_cnt = count_slot_item(inv.get_slot(3), Planks)
  assert_eq(c_cnt + s_cnt, 25)
  assert_true(c_cnt >= 12 && s_cnt >= 12)
  // Deposit cursor into slot 4
  assert_true(inv.click_slot(4, 0, false))
  assert_eq(inv.cursor, Empty)
  // Shift-click moves stack between hotbar (0..8) and backpack (9..35)
  inv.set_slot(5, Stack(Coal, 32, 0))
  assert_true(inv.click_slot(5, 0, true))
  assert_eq(inv.get_slot(5), Empty)
  assert_eq(total_with_cursor(inv, Coal), 32)
  let mut coal_bp_slot = -1
  for i in 9..<@survival.INVENTORY_SLOTS {
    if count_slot_item(inv.get_slot(i), Coal) == 32 {
      coal_bp_slot = i
      break
    }
  }
  assert_true(coal_bp_slot >= 9)
  // Shift-click back from backpack to hotbar
  assert_true(inv.click_slot(coal_bp_slot, 0, true))
  assert_eq(inv.get_slot(coal_bp_slot), Empty)
  assert_eq(total_with_cursor(inv, Coal), 32)
  let mut in_hotbar = false
  for i in 0..<9 {
    if count_slot_item(inv.get_slot(i), Coal) == 32 {
      in_hotbar = true
      break
    }
  }
  assert_true(in_hotbar)
  // Tools never stack: placing a second StonePickaxe onto a StonePickaxe slot keeps count 1
  inv.set_slot(6, Stack(StonePickaxe, 1, 132))
  inv.cursor = Stack(StonePickaxe, 1, 100)
  let _ = inv.click_slot(6, 0, false)
  match inv.get_slot(6) {
    Stack(StonePickaxe, cnt, _) => assert_eq(cnt, 1)
    _ => fail("expected 1 StonePickaxe in slot 6")
  }
  match inv.cursor {
    Stack(StonePickaxe, cnt, _) => assert_eq(cnt, 1)
    _ => fail("expected 1 StonePickaxe on cursor")
  }
  assert_eq(total_with_cursor(inv, StonePickaxe), 2)
}

///|
test "sc2_006_moonstone_chest_transfers_conservation_and_break_drops" {
  assert_eq(@survival.CHEST_SLOTS, 27)
  let store = @survival.ContainerStore::new()
  let pos_a : @survival.BlockPos = { x: 40, y: 20, z: 41 }
  let pos_b : @survival.BlockPos = { x: 41, y: 20, z: 41 }
  let chest_a = store.get_or_create(pos_a)
  let chest_b = store.get_or_create(pos_b)
  assert_eq(chest_a.slots.length(), 27)
  let inv = @survival.Inventory::new()
  // Put 64 Coal in inventory slot 0 and transfer to chest_a via cursor + click
  inv.set_slot(0, Stack(Coal, 64, 0))
  assert_true(inv.click_slot(0, 0, false))
  assert_true(chest_a.click_slot(0, inv, 0, false))
  assert_eq(chest_a.slots[0], Stack(Coal, 64, 0))
  assert_eq(inv.cursor, Empty)
  assert_eq(total_inv_and_chest(inv, chest_a, Coal), 64)
  // Shift-click chest slot 0 moves whole 64 Coal stack back into inventory
  assert_true(chest_a.click_slot(0, inv, 0, true))
  assert_eq(chest_a.slots[0], Empty)
  assert_eq(inv.total_count(Coal), 64)
  assert_eq(total_inv_and_chest(inv, chest_a, Coal), 64)
  // Partial merge and right-click split inside chest preserve totals
  let rem = chest_a.add_item(RawIron, 50)
  assert_eq(rem, 0)
  inv.cursor = Stack(RawIron, 30, 0)
  assert_true(chest_a.click_slot(0, inv, 0, false))
  assert_eq(chest_a.slots[0], Stack(RawIron, 64, 0))
  assert_eq(inv.cursor, Stack(RawIron, 16, 0))
  assert_eq(total_inv_and_chest(inv, chest_a, RawIron), 80)
  // Deposit cursor into chest slot 1 and verify independent chest_b unaffected
  assert_true(chest_a.click_slot(1, inv, 0, false))
  assert_eq(inv.cursor, Empty)
  assert_eq(chest_a.total_count(RawIron), 80)
  assert_eq(chest_b.total_count(RawIron), 0)
  // Add a 3rd non-empty slot to chest_a (a damaged tool)
  let tool_rem = chest_a.add_item(MoonsteelPickaxe, 1, durability=200)
  assert_eq(tool_rem, 0)
  // Breaking chest_a drops all 3 non-empty slots and removes container entry
  let drops = store.remove_and_drop(pos_a)
  assert_eq(drops.length(), 3)
  let mut dropped_iron = 0
  let mut dropped_pick = 0
  for d in drops {
    if d.item == RawIron {
      dropped_iron += d.count
    } else if d.item == MoonsteelPickaxe {
      dropped_pick += d.count
      assert_eq(d.durability, 200)
    }
  }
  assert_eq(dropped_iron, 80)
  assert_eq(dropped_pick, 1)
  assert_true(store.chests.get(pos_a) is None)
  // chest_b remains in store
  assert_false(store.chests.get(pos_b) is None)
}
