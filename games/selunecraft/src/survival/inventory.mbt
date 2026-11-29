///|
/// 36-slot player inventory (0..8 hotbar, 9..35 backpack), cursor slot, and 9-slot crafting grid (`SC2-005`).
/// Every stack merge, split, and transfer delegates to the `moon prove`-verified `@kernel`.

///|
pub const HOTBAR_SLOTS : Int = 9

///|
pub const BACKPACK_SLOTS : Int = 27

///|
pub const INVENTORY_SLOTS : Int = 36

///|
pub const CRAFT_GRID_SLOTS : Int = 9

///|
#derive(Eq, Debug)
pub(all) enum Slot {
  Empty
  Stack(ItemId, Int, Int) // (item, count, durability)
}

///|
/// Drop request returned by `src/survival` so `src/web` spawns item entities in `src/entities`.
pub(all) struct ItemDrop {
  item : ItemId
  count : Int
  durability : Int
  x : Double
  y : Double
  z : Double
}

///|
pub(all) struct Inventory {
  slots : FixedArray[Slot]
  mut cursor : Slot
  craft_grid : FixedArray[Slot]
}

///|
pub fn Inventory::new() -> Inventory {
  {
    slots: FixedArray::make(INVENTORY_SLOTS, Empty),
    cursor: Empty,
    craft_grid: FixedArray::make(CRAFT_GRID_SLOTS, Empty),
  }
}

///|
/// Survival-mode starter kit: Moonsteel Sword (Slot 0), Stone Pickaxe, Wood Axe,
/// 8 Torches, and 6 Moonberries so the wanderer enters the dream ready to explore and defend.
pub fn Inventory::new_survival_starter() -> Inventory {
  let inv = Inventory::new()
  inv.slots[0] = Stack(MoonsteelSword, 1, ItemId::MoonsteelSword.max_durability())
  inv.slots[1] = Stack(StonePickaxe, 1, ItemId::StonePickaxe.max_durability())
  inv.slots[2] = Stack(WoodAxe, 1, ItemId::WoodAxe.max_durability())
  inv.slots[3] = Stack(Torch, 8, 0)
  inv.slots[4] = Stack(Moonberry, 6, 0)
  inv
}

///|
/// Creative-mode default hotbar matching v1's 9 building blocks.
pub fn Inventory::new_creative() -> Inventory {
  let inv = Inventory::new()
  let blocks : Array[ItemId] = [
    Grass,
    Dirt,
    Stone,
    Marble,
    Wood,
    Leaves,
    Glass,
    Lantern,
    TearsCrystal,
  ]
  for i in 0..<blocks.length() {
    inv.slots[i] = Stack(blocks[i], 64, 0)
  }
  inv
}

///|
pub fn Inventory::get_slot(self : Inventory, idx : Int) -> Slot {
  if idx >= 0 && idx < INVENTORY_SLOTS {
    self.slots[idx]
  } else if idx >= INVENTORY_SLOTS && idx < INVENTORY_SLOTS + CRAFT_GRID_SLOTS {
    self.craft_grid[idx - INVENTORY_SLOTS]
  } else {
    Empty
  }
}

///|
pub fn Inventory::set_slot(self : Inventory, idx : Int, slot : Slot) -> Unit {
  if idx >= 0 && idx < INVENTORY_SLOTS {
    self.slots[idx] = slot
  } else if idx >= INVENTORY_SLOTS && idx < INVENTORY_SLOTS + CRAFT_GRID_SLOTS {
    self.craft_grid[idx - INVENTORY_SLOTS] = slot
  }
}

///|
/// Adds `count` of `item` into matching partial stacks first, then empty slots (`SC2-005`).
/// Returns the leftover count that could not fit (`0` when completely absorbed).
pub fn Inventory::add_item(
  self : Inventory,
  item : ItemId,
  count : Int,
  durability? : Int = -1,
) -> Int {
  if count <= 0 {
    return 0
  }
  let max_s = item.max_stack()
  let dur = if durability >= 0 {
    durability
  } else {
    item.max_durability()
  }
  let mut rem = count

  // Pass 1: merge into matching partial stacks (never merges tools since max_stack == 1).
  if max_s > 1 {
    for i in 0..<INVENTORY_SLOTS {
      if rem <= 0 {
        break
      }
      match self.slots[i] {
        Stack(it, c, d) if it == item && c < max_s => {
          let add_now = if rem > 64 { 64 } else { rem }
          let (merged, left) = @kernel.merge_stacks(c, add_now, max_s)
          self.slots[i] = Stack(it, merged, d)
          rem = rem - (add_now - left)
        }
        _ => ()
      }
    }
  }

  // Pass 2: place into empty slots.
  for i in 0..<INVENTORY_SLOTS {
    if rem <= 0 {
      break
    }
    match self.slots[i] {
      Empty => {
        let put = if rem > max_s { max_s } else { rem }
        self.slots[i] = Stack(item, put, dur)
        rem = rem - put
      }
      _ => ()
    }
  }
  rem
}

///|
/// Checks whether `count` of `item` can fit completely into the 36 inventory slots without mutating.
pub fn Inventory::can_fit(self : Inventory, item : ItemId, count : Int) -> Bool {
  if count <= 0 {
    return true
  }
  let max_s = item.max_stack()
  let mut room = 0
  for i in 0..<INVENTORY_SLOTS {
    match self.slots[i] {
      Empty => room = room + max_s
      Stack(it, c, _) if it == item && max_s > 1 && c < max_s =>
        room = room + (max_s - c)
      _ => ()
    }
    if room >= count {
      return true
    }
  }
  false
}

///|
/// Consumes 1 item from hotbar slot `slot_idx` (for placing or eating). Returns `true` if consumed.
pub fn Inventory::consume_one(self : Inventory, slot_idx : Int) -> Bool {
  if slot_idx < 0 || slot_idx >= INVENTORY_SLOTS {
    return false
  }
  match self.slots[slot_idx] {
    Stack(it, c, d) =>
      if c <= 1 {
        self.slots[slot_idx] = Empty
        true
      } else {
        self.slots[slot_idx] = Stack(it, c - 1, d)
        true
      }
    Empty => false
  }
}

///|
/// Moves a stack from `src_slot` into range `[start_idx, end_idx)` conserving all items.
fn Inventory::shift_move_into_range(
  self : Inventory,
  src_idx : Int,
  start_idx : Int,
  end_idx : Int,
) -> Bool {
  let src = self.get_slot(src_idx)
  match src {
    Empty => false
    Stack(item, count, dur) => {
      let max_s = item.max_stack()
      let mut rem = count
      if max_s > 1 {
        for i in start_idx..<end_idx {
          if rem <= 0 {
            break
          }
          match self.slots[i] {
            Stack(it, c, d) if it == item && c < max_s => {
              let (new_src, new_dst) = @kernel.transfer(rem, c, rem, max_s)
              self.slots[i] = Stack(it, new_dst, d)
              rem = new_src
            }
            _ => ()
          }
        }
      }
      for i in start_idx..<end_idx {
        if rem <= 0 {
          break
        }
        match self.slots[i] {
          Empty => {
            let put = if rem > max_s { max_s } else { rem }
            self.slots[i] = Stack(item, put, dur)
            rem = rem - put
          }
          _ => ()
        }
      }
      if rem == 0 {
        self.set_slot(src_idx, Empty)
      } else {
        self.set_slot(src_idx, Stack(item, rem, dur))
      }
      rem < count
    }
  }
}

///|
/// Performs a verified left/right/shift click between cursor and slot `slot_idx` (`0..44`).
/// `button`: `0 = left`, `1 = right`.
pub fn Inventory::click_slot(
  self : Inventory,
  slot_idx : Int,
  button : Int,
  shift : Bool,
) -> Bool {
  if slot_idx < 0 || slot_idx >= INVENTORY_SLOTS + CRAFT_GRID_SLOTS {
    return false
  }
  if shift {
    if slot_idx < HOTBAR_SLOTS {
      return self.shift_move_into_range(slot_idx, HOTBAR_SLOTS, INVENTORY_SLOTS)
    } else if slot_idx < INVENTORY_SLOTS {
      return self.shift_move_into_range(slot_idx, 0, HOTBAR_SLOTS)
    } else {
      // Craft grid -> inventory
      return self.shift_move_into_range(slot_idx, 0, INVENTORY_SLOTS)
    }
  }
  let target = self.get_slot(slot_idx)
  if button == 1 {
    // Right-click: split half if cursor empty; place 1 if cursor non-empty
    match (self.cursor, target) {
      (Empty, Empty) => false
      (Empty, Stack(it, c, d)) => {
        let (take, rest) = @kernel.split_stack(c)
        self.cursor = Stack(it, take, d)
        self.set_slot(slot_idx, if rest > 0 { Stack(it, rest, d) } else { Empty })
        true
      }
      (Stack(cit, cc, cd), Empty) => {
        let (rem, placed) = @kernel.transfer(cc, 0, 1, cit.max_stack())
        self.set_slot(slot_idx, Stack(cit, placed, cd))
        self.cursor = if rem > 0 { Stack(cit, rem, cd) } else { Empty }
        true
      }
      (Stack(cit, cc, cd), Stack(tit, tc, td)) =>
        if cit == tit && cit.max_stack() > 1 && tc < cit.max_stack() {
          let (rem, new_dst) = @kernel.transfer(cc, tc, 1, cit.max_stack())
          self.set_slot(slot_idx, Stack(tit, new_dst, td))
          self.cursor = if rem > 0 { Stack(cit, rem, cd) } else { Empty }
          true
        } else {
          // Swap when different or unstackable tool
          self.set_slot(slot_idx, self.cursor)
          self.cursor = target
          true
        }
    }
  } else {
    // Left-click: pick up, place whole stack, merge via `@kernel.merge_stacks`, or swap
    match (self.cursor, target) {
      (Empty, Empty) => false
      (Empty, Stack(_, _, _)) => {
        self.cursor = target
        self.set_slot(slot_idx, Empty)
        true
      }
      (Stack(_, _, _), Empty) => {
        self.set_slot(slot_idx, self.cursor)
        self.cursor = Empty
        true
      }
      (Stack(cit, cc, cd), Stack(tit, tc, td)) =>
        if cit == tit && cit.max_stack() > 1 {
          let (merged, rem) = @kernel.merge_stacks(tc, cc, cit.max_stack())
          self.set_slot(slot_idx, Stack(tit, merged, td))
          self.cursor = if rem > 0 { Stack(cit, rem, cd) } else { Empty }
          true
        } else if cit == tit && cit.max_stack() == 1 {
          // Tools NEVER stack: keep target and keep second tool on cursor (SC2-005).
          false
        } else {
          self.set_slot(slot_idx, self.cursor)
          self.cursor = target
          true
        }
    }
  }
}

///|
/// Drops 1 item (`Q`) or whole stack (`Ctrl+Q`) from `selected_slot` (`SC2-005`).
pub fn Inventory::drop_selected(
  self : Inventory,
  selected_slot : Int,
  whole_stack : Bool,
  x : Double,
  y : Double,
  z : Double,
) -> ItemDrop? {
  let s = ((selected_slot % HOTBAR_SLOTS) + HOTBAR_SLOTS) % HOTBAR_SLOTS
  match self.slots[s] {
    Empty => None
    Stack(it, c, d) =>
      if whole_stack || c <= 1 {
        self.slots[s] = Empty
        Some({ item: it, count: c, durability: d, x, y, z })
      } else {
        self.slots[s] = Stack(it, c - 1, d)
        Some({ item: it, count: 1, durability: d, x, y, z })
      }
  }
}

///|
/// Returns items left in the crafting grid and cursor back into inventory, emitting drops for any overflow.
pub fn Inventory::return_craft_and_cursor(
  self : Inventory,
  x : Double,
  y : Double,
  z : Double,
) -> Array[ItemDrop] {
  let drops : Array[ItemDrop] = []
  match self.cursor {
    Stack(it, c, d) => {
      self.cursor = Empty
      let left = self.add_item(it, c, durability=d)
      if left > 0 {
        drops.push({ item: it, count: left, durability: d, x, y, z })
      }
    }
    Empty => ()
  }
  for i in 0..<CRAFT_GRID_SLOTS {
    match self.craft_grid[i] {
      Stack(it, c, d) => {
        self.craft_grid[i] = Empty
        let left = self.add_item(it, c, durability=d)
        if left > 0 {
          drops.push({ item: it, count: left, durability: d, x, y, z })
        }
      }
      Empty => ()
    }
  }
  drops
}

///|
/// Empties every non-empty slot (hotbar + backpack + cursor + craft grid) as item drops on death (`SC2-004`).
pub fn Inventory::drain_all_as_drops(
  self : Inventory,
  x : Double,
  y : Double,
  z : Double,
) -> Array[ItemDrop] {
  let drops : Array[ItemDrop] = []
  for i in 0..<INVENTORY_SLOTS {
    match self.slots[i] {
      Stack(it, c, d) => {
        self.slots[i] = Empty
        drops.push({ item: it, count: c, durability: d, x, y, z })
      }
      Empty => ()
    }
  }
  match self.cursor {
    Stack(it, c, d) => {
      self.cursor = Empty
      drops.push({ item: it, count: c, durability: d, x, y, z })
    }
    Empty => ()
  }
  for i in 0..<CRAFT_GRID_SLOTS {
    match self.craft_grid[i] {
      Stack(it, c, d) => {
        self.craft_grid[i] = Empty
        drops.push({ item: it, count: c, durability: d, x, y, z })
      }
      Empty => ()
    }
  }
  drops
}

///|
/// Counts total items of kind `item` across slots, cursor, and crafting grid (for conservation tests).
pub fn Inventory::total_count(self : Inventory, item : ItemId) -> Int {
  let mut sum = 0
  for i in 0..<INVENTORY_SLOTS {
    match self.slots[i] {
      Stack(it, c, _) if it == item => sum = sum + c
      _ => ()
    }
  }
  match self.cursor {
    Stack(it, c, _) if it == item => sum = sum + c
    _ => ()
  }
  for i in 0..<CRAFT_GRID_SLOTS {
    match self.craft_grid[i] {
      Stack(it, c, _) if it == item => sum = sum + c
      _ => ()
    }
  }
  sum
}

///|
/// Restores an unplaced overflow stack back into player storage with 100% conservation:
/// fills the 36 main slots first, then `cursor`, then `craft_grid[0..3]`.
/// Used on death at world-entity capacity (`Audit3 P0-4`) so carried cursor/craft-grid items
/// are never discarded even when all 256 world slots and 36 inventory slots are occupied.
pub fn Inventory::restore_overflow_stack(
  self : Inventory,
  item : ItemId,
  count : Int,
  durability? : Int = 0,
) -> Int {
  if count <= 0 {
    return 0
  }
  let mut rem = self.add_item(item, count, durability~)
  if rem <= 0 {
    return 0
  }
  let max_s = item.max_stack()
  // Try merging/placing into cursor slot
  match self.cursor {
    Empty => {
      let put = if rem > max_s { max_s } else { rem }
      self.cursor = Stack(item, put, durability)
      rem = rem - put
    }
    Stack(it, c, d) if it == item && d == durability && max_s > 1 && c < max_s => {
      let space = max_s - c
      let add = if rem < space { rem } else { space }
      self.cursor = Stack(it, c + add, d)
      rem = rem - add
    }
    _ => ()
  }
  if rem <= 0 {
    return 0
  }
  // Try merging into existing compatible crafting-grid stacks
  if max_s > 1 {
    for i in 0..<CRAFT_GRID_SLOTS {
      if rem <= 0 {
        break
      }
      match self.craft_grid[i] {
        Stack(it, c, d) if it == item && d == durability && c < max_s => {
          let space = max_s - c
          let add = if rem < space { rem } else { space }
          self.craft_grid[i] = Stack(it, c + add, d)
          rem = rem - add
        }
        _ => ()
      }
    }
  }
  // Place into empty crafting-grid slots
  for i in 0..<CRAFT_GRID_SLOTS {
    if rem <= 0 {
      break
    }
    match self.craft_grid[i] {
      Empty => {
        let put = if rem > max_s { max_s } else { rem }
        self.craft_grid[i] = Stack(item, put, durability)
        rem = rem - put
      }
      _ => ()
    }
  }
  rem
}
