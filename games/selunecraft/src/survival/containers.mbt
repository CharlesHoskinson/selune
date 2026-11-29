///|
/// Moonstone Chest 27-slot container storage (`SC2-006`).
/// Stored in `Map[BlockPos, Container]`, persisted by block position, and uses the
/// same `@kernel.merge_stacks`/`@kernel.split_stack`/`@kernel.transfer` verified primitives.

///|
pub const CHEST_SLOTS : Int = 27

///|
#derive(Eq, Debug, Hash)
pub(all) struct BlockPos {
  x : Int
  y : Int
  z : Int
}

///|
pub(all) struct Container {
  slots : FixedArray[Slot]
}

///|
pub fn Container::new() -> Container {
  { slots: FixedArray::make(CHEST_SLOTS, Empty) }
}

///|
/// Adds `count` of `item` into chest partial stacks then empty slots; returns leftover count.
pub fn Container::add_item(
  self : Container,
  item : ItemId,
  count : Int,
  durability? : Int = -1,
) -> Int {
  if count <= 0 {
    return 0
  }
  let max_s = item.max_stack()
  let dur = if durability >= 0 { durability } else { item.max_durability() }
  let mut rem = count
  if max_s > 1 {
    for i in 0..<CHEST_SLOTS {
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
  for i in 0..<CHEST_SLOTS {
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
/// Interacts with a chest slot (`0..26`) or inventory slot (`27..62`) using verified transfers.
pub fn Container::click_slot(
  self : Container,
  slot_idx : Int,
  inv : Inventory,
  button : Int,
  shift : Bool,
) -> Bool {
  if slot_idx < 0 || slot_idx >= CHEST_SLOTS + INVENTORY_SLOTS {
    return false
  }
  if slot_idx < CHEST_SLOTS {
    // Clicked inside chest (`0..26`)
    if shift {
      match self.slots[slot_idx] {
        Empty => return false
        Stack(it, c, d) => {
          let left = inv.add_item(it, c, durability=d)
          self.slots[slot_idx] = if left > 0 { Stack(it, left, d) } else { Empty }
          return left < c
        }
      }
    }
    let target = self.slots[slot_idx]
    if button == 1 {
      match (inv.cursor, target) {
        (Empty, Empty) => false
        (Empty, Stack(it, c, d)) => {
          let (take, rest) = @kernel.split_stack(c)
          inv.cursor = Stack(it, take, d)
          self.slots[slot_idx] = if rest > 0 { Stack(it, rest, d) } else { Empty }
          true
        }
        (Stack(cit, cc, cd), Empty) => {
          let (rem, placed) = @kernel.transfer(cc, 0, 1, cit.max_stack())
          self.slots[slot_idx] = Stack(cit, placed, cd)
          inv.cursor = if rem > 0 { Stack(cit, rem, cd) } else { Empty }
          true
        }
        (Stack(cit, cc, cd), Stack(tit, tc, td)) =>
          if cit == tit && cit.max_stack() > 1 && tc < cit.max_stack() {
            let (rem, new_dst) = @kernel.transfer(cc, tc, 1, cit.max_stack())
            self.slots[slot_idx] = Stack(tit, new_dst, td)
            inv.cursor = if rem > 0 { Stack(cit, rem, cd) } else { Empty }
            true
          } else {
            self.slots[slot_idx] = inv.cursor
            inv.cursor = target
            true
          }
      }
    } else {
      match (inv.cursor, target) {
        (Empty, Empty) => false
        (Empty, Stack(_, _, _)) => {
          inv.cursor = target
          self.slots[slot_idx] = Empty
          true
        }
        (Stack(_, _, _), Empty) => {
          self.slots[slot_idx] = inv.cursor
          inv.cursor = Empty
          true
        }
        (Stack(cit, cc, cd), Stack(tit, tc, td)) =>
          if cit == tit && cit.max_stack() > 1 {
            let (merged, rem) = @kernel.merge_stacks(tc, cc, cit.max_stack())
            self.slots[slot_idx] = Stack(tit, merged, td)
            inv.cursor = if rem > 0 { Stack(cit, rem, cd) } else { Empty }
            true
          } else if cit == tit && cit.max_stack() == 1 {
            false
          } else {
            self.slots[slot_idx] = inv.cursor
            inv.cursor = target
            true
          }
      }
    }
  } else {
    // Clicked inside player inventory (`27..62`) while chest is open
    let inv_idx = slot_idx - CHEST_SLOTS
    if shift {
      match inv.slots[inv_idx] {
        Empty => false
        Stack(it, c, d) => {
          let left = self.add_item(it, c, durability=d)
          inv.slots[inv_idx] = if left > 0 { Stack(it, left, d) } else { Empty }
          left < c
        }
      }
    } else {
      inv.click_slot(inv_idx, button, false)
    }
  }
}

///|
pub fn Container::drain_as_drops(
  self : Container,
  x : Double,
  y : Double,
  z : Double,
) -> Array[ItemDrop] {
  let drops : Array[ItemDrop] = []
  for i in 0..<CHEST_SLOTS {
    match self.slots[i] {
      Stack(it, c, d) => {
        self.slots[i] = Empty
        drops.push({ item: it, count: c, durability: d, x, y, z })
      }
      Empty => ()
    }
  }
  drops
}

///|
pub fn Container::total_count(self : Container, item : ItemId) -> Int {
  let mut sum = 0
  for i in 0..<CHEST_SLOTS {
    match self.slots[i] {
      Stack(it, c, _) if it == item => sum = sum + c
      _ => ()
    }
  }
  sum
}

///|
pub(all) struct ContainerStore {
  chests : Map[BlockPos, Container]
}

///|
pub fn ContainerStore::new() -> ContainerStore {
  { chests: {} }
}

///|
pub fn ContainerStore::get_or_create(
  self : ContainerStore,
  pos : BlockPos,
) -> Container {
  match self.chests.get(pos) {
    Some(c) => c
    None => {
      let c = Container::new()
      self.chests.set(pos, c)
      c
    }
  }
}

///|
/// Removes chest entry at `pos` and emits its stored contents as item drops (`SC2-006`).
pub fn ContainerStore::remove_and_drop(
  self : ContainerStore,
  pos : BlockPos,
) -> Array[ItemDrop] {
  match self.chests.get(pos) {
    Some(c) => {
      self.chests.remove(pos)
      c.drain_as_drops(
        pos.x.to_double() + 0.5,
        pos.y.to_double() + 0.5,
        pos.z.to_double() + 0.5,
      )
    }
    None => []
  }
}
