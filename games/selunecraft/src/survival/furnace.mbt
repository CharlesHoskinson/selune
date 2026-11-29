///|
/// Silverfire Furnace state machine (`Idle -> Burning -> Idle`) backed by the
/// `moon prove`-verified `@kernel.furnace_tick` (`SC2-008`, `SC2-016`).

///|
pub const SMELT_TIME_MS : Int = 10000

///|
#derive(Eq, Debug)
pub(all) enum FurnaceState {
  Idle
  Burning
}

///|
pub fn FurnaceState::to_name(self : FurnaceState) -> String {
  match self {
    Idle => "Idle"
    Burning => "Burning"
  }
}

///|
pub(all) struct Furnace {
  mut input : Slot
  mut fuel : Slot
  mut output : Slot
  mut burn_left_ms : Int
  mut burn_total_ms : Int
  mut progress_ms : Int
  mut state : FurnaceState
  mut alloy_primed : Bool
  mut active_input : ItemId?
  mut active_alloy_primed : Bool
}

///|
pub fn Furnace::new() -> Furnace {
  {
    input: Empty,
    fuel: Empty,
    output: Empty,
    burn_left_ms: 0,
    burn_total_ms: 0,
    progress_ms: 0,
    state: Idle,
    alloy_primed: false,
    active_input: None,
    active_alloy_primed: false,
  }
}

///|
fn slot_item_id(slot : Slot) -> ItemId? {
  match slot {
    Stack(it, c, _) if c > 0 => Some(it)
    _ => None
  }
}

///|
/// Ensures `progress_ms` is bound to the current input item and alloy phase (`P1-4`).
fn Furnace::sync_recipe_progress(self : Furnace) -> Unit {
  let cur_in = slot_item_id(self.input)
  match cur_in {
    None => {
      self.progress_ms = 0
      self.active_input = None
      self.active_alloy_primed = self.alloy_primed
    }
    Some(_) =>
      match self.active_input {
        None => {
          // First tick after construction or save load: bind existing progress to current recipe
          self.active_input = cur_in
          self.active_alloy_primed = self.alloy_primed
        }
        Some(_) =>
          if self.active_input != cur_in ||
            self.active_alloy_primed != self.alloy_primed {
            self.progress_ms = 0
            self.active_input = cur_in
            self.active_alloy_primed = self.alloy_primed
          }
      }
  }
}

///|
/// Smelting result table (`SC2-008`):
/// - RawIron -> IronIngot
/// - RawMoonsteel -> MoonsteelIngot
/// - Sand / StarlightSand -> Glass
/// - Cobblestone -> Stone
/// - RawGlowMutton -> GlowMutton
/// - Starroot -> BakedStarroot
/// - Two-step Silverfire alloy: IronIngot primes crucible, then TearsShard -> SilverfireIngot
pub fn smelt_output_for(input : ItemId, alloy_primed : Bool) -> (ItemId?, Bool) {
  match input {
    RawIron => (Some(IronIngot), false)
    RawMoonsteel => (Some(MoonsteelIngot), false)
    Sand | StarlightSand => (Some(Glass), false)
    Cobblestone => (Some(Stone), false)
    RawGlowMutton => (Some(GlowMutton), false)
    Starroot => (Some(BakedStarroot), false)
    IronIngot =>
      if !alloy_primed {
        (None, true) // primes crucible for TearsShard -> SilverfireIngot
      } else {
        (None, false)
      }
    TearsShard =>
      if alloy_primed {
        (Some(SilverfireIngot), false)
      } else {
        (None, false)
      }
    _ => (None, false)
  }
}

///|
fn Furnace::can_smelt_now(self : Furnace) -> (Bool, ItemId?, Bool) {
  match self.input {
    Stack(in_item, c, _) if c > 0 => {
      let (out_opt, primes) = smelt_output_for(in_item, self.alloy_primed)
      if primes {
        return (true, None, true)
      }
      match out_opt {
        None => (false, None, false)
        Some(out_item) =>
          match self.output {
            Empty => (true, Some(out_item), false)
            Stack(cur_out, oc, _) =>
              (cur_out == out_item && oc < 64, Some(out_item), false)
          }
      }
    }
    _ => (false, None, false)
  }
}

///|
/// Advances furnace simulation by `dt_ms` (frozen when `paused` is true).
/// Delegates every step to `@kernel.furnace_tick`, resets progress when the active recipe
/// or alloy phase changes (`P1-4`), and advances by the exact consumed time across fuel
/// boundaries (`P1-5`). Returns `true` if `state` changed (`Idle <-> Burning`).
pub fn Furnace::tick(self : Furnace, dt_ms : Int, paused : Bool) -> Bool {
  if paused || dt_ms <= 0 {
    return false
  }
  let prev_state = self.state
  let mut rem_dt = dt_ms
  while rem_dt > 0 {
    self.sync_recipe_progress()
    let step_dt = if rem_dt > 10000 { 10000 } else { rem_dt }
    let (can_smelt, out_opt, primes_alloy) = self.can_smelt_now()
    if !can_smelt {
      self.progress_ms = 0
    }
    let f_in = if can_smelt {
      match self.input {
        Stack(_, c, _) => if c > 64 { 64 } else { c }
        Empty => 0
      }
    } else {
      0
    }
    let (f_fuel, fuel_ms) = match self.fuel {
      Stack(it, c, _) if it.fuel_burn_ms() > 0 =>
        (if c > 64 { 64 } else { c }, it.fuel_burn_ms())
      _ => (0, 0)
    }
    let f_out = match self.output {
      Stack(_, c, _) => if c > 64 { 64 } else { c }
      Empty => 0
    }
    // When priming alloy crucible (no output slot increment), pass f_out = 0 to kernel
    let kernel_out = if primes_alloy { 0 } else { f_out }
    let prev_burn = self.burn_left_ms
    let (ni, nf, no, nb, np, sm) = @kernel.furnace_tick(
      f_in,
      f_fuel,
      kernel_out,
      self.burn_left_ms,
      self.progress_ms,
      step_dt,
      fuel_ms,
    )
    let eff_burn = if prev_burn > 0 {
      prev_burn
    } else if nf < f_fuel {
      fuel_ms
    } else {
      0
    }
    let consumed_dt = if eff_burn > 0 { eff_burn - nb } else { 0 }
    if prev_burn == 0 && nb > 0 {
      self.burn_total_ms = fuel_ms
    }
    self.burn_left_ms = nb
    self.progress_ms = np
    // Update fuel slot if 1 fuel was consumed
    if nf < f_fuel {
      match self.fuel {
        Stack(it, c, d) =>
          self.fuel = if c <= 1 { Empty } else { Stack(it, c - 1, d) }
        Empty => ()
      }
    }
    // Update input & output if 1 smelt completed
    if sm == 1 {
      match self.input {
        Stack(it, _, d) =>
          self.input = if ni <= 0 { Empty } else { Stack(it, ni, d) }
        Empty => ()
      }
      if primes_alloy {
        self.alloy_primed = true
        self.progress_ms = 0
      } else {
        match out_opt {
          Some(out_item) => {
            if out_item == SilverfireIngot {
              self.alloy_primed = false
              self.progress_ms = 0
            }
            self.output = Stack(out_item, no, out_item.max_durability())
          }
          None => ()
        }
      }
      self.active_input = slot_item_id(self.input)
      self.active_alloy_primed = self.alloy_primed
    }
    if consumed_dt <= 0 {
      if self.burn_left_ms == 0 {
        self.burn_total_ms = 0
      }
      break
    }
    rem_dt = rem_dt - consumed_dt
    if self.burn_left_ms == 0 {
      self.burn_total_ms = 0
      // Check if we can immediately ignite again for remaining dt in a single long tick
      let (more_smelt, _, _) = self.can_smelt_now()
      let has_more_fuel = match self.fuel {
        Stack(it, c, _) => c > 0 && it.fuel_burn_ms() > 0
        Empty => false
      }
      if !(more_smelt && has_more_fuel) {
        self.state = Idle
        break
      }
    }
  }
  self.state = if self.burn_left_ms > 0 { Burning } else { Idle }
  self.state != prev_state
}

///|
/// Interacts with furnace slots (`0=input, 1=fuel, 2=output, 3..38=inventory`).
pub fn Furnace::click_slot(
  self : Furnace,
  slot_idx : Int,
  inv : Inventory,
  button : Int,
  shift : Bool,
) -> Bool {
  let before_in = slot_item_id(self.input)
  let changed = self.click_slot_inner(slot_idx, inv, button, shift)
  let after_in = slot_item_id(self.input)
  if after_in != before_in {
    self.progress_ms = 0
    self.active_input = after_in
    self.active_alloy_primed = self.alloy_primed
  }
  changed
}

///|
fn Furnace::click_slot_inner(
  self : Furnace,
  slot_idx : Int,
  inv : Inventory,
  button : Int,
  shift : Bool,
) -> Bool {
  if slot_idx < 0 || slot_idx >= 3 + INVENTORY_SLOTS {
    return false
  }
  if slot_idx >= 3 {
    let inv_idx = slot_idx - 3
    if shift {
      match inv.slots[inv_idx] {
        Empty => return false
        Stack(it, c, d) => {
          // Route fuel items to fuel slot if empty/matching, else to input slot
          let try_fuel = it.fuel_burn_ms() > 0 &&
            (match self.fuel {
              Empty => true
              Stack(fit, fc, _) => fit == it && fc < 64
            })
          if try_fuel {
            match self.fuel {
              Empty => {
                self.fuel = Stack(it, c, d)
                inv.slots[inv_idx] = Empty
                return true
              }
              Stack(fit, fc, fd) => {
                let (m, rem) = @kernel.merge_stacks(fc, c, 64)
                self.fuel = Stack(fit, m, fd)
                inv.slots[inv_idx] = if rem > 0 { Stack(it, rem, d) } else { Empty }
                return rem < c
              }
            }
          } else {
            match self.input {
              Empty => {
                self.input = Stack(it, c, d)
                inv.slots[inv_idx] = Empty
                return true
              }
              Stack(iit, ic, idur) if iit == it && it.max_stack() > 1 => {
                let (m, rem) = @kernel.merge_stacks(ic, c, 64)
                self.input = Stack(iit, m, idur)
                inv.slots[inv_idx] = if rem > 0 { Stack(it, rem, d) } else { Empty }
                return rem < c
              }
              _ => return false
            }
          }
        }
      }
    }
    return inv.click_slot(inv_idx, button, false)
  }

  // Output slot (2): take-only!
  if slot_idx == 2 {
    match self.output {
      Empty => return false
      Stack(oit, oc, od) => {
        if shift {
          let left = inv.add_item(oit, oc, durability=od)
          self.output = if left > 0 { Stack(oit, left, od) } else { Empty }
          return left < oc
        }
        match inv.cursor {
          Empty => {
            inv.cursor = self.output
            self.output = Empty
            return true
          }
          Stack(cit, cc, cd) if cit == oit && oit.max_stack() > 1 => {
            let (m, rem) = @kernel.merge_stacks(cc, oc, 64)
            inv.cursor = Stack(cit, m, cd)
            self.output = if rem > 0 { Stack(oit, rem, od) } else { Empty }
            return rem < oc
          }
          _ => return false
        }
      }
    }
  }

  // Input (0) or Fuel (1) slot
  let cur_slot = if slot_idx == 0 { self.input } else { self.fuel }
  let set_target = fn(s : Slot) {
    if slot_idx == 0 {
      self.input = s
    } else {
      self.fuel = s
    }
  }
  if shift {
    match cur_slot {
      Empty => return false
      Stack(it, c, d) => {
        let left = inv.add_item(it, c, durability=d)
        set_target(if left > 0 { Stack(it, left, d) } else { Empty })
        return left < c
      }
    }
  }
  if button == 1 {
    match (inv.cursor, cur_slot) {
      (Empty, Empty) => false
      (Empty, Stack(it, c, d)) => {
        let (take, rest) = @kernel.split_stack(c)
        inv.cursor = Stack(it, take, d)
        set_target(if rest > 0 { Stack(it, rest, d) } else { Empty })
        true
      }
      (Stack(cit, cc, cd), Empty) => {
        if slot_idx == 1 && cit.fuel_burn_ms() <= 0 {
          return false
        }
        let (rem, placed) = @kernel.transfer(cc, 0, 1, cit.max_stack())
        set_target(Stack(cit, placed, cd))
        inv.cursor = if rem > 0 { Stack(cit, rem, cd) } else { Empty }
        true
      }
      (Stack(cit, cc, cd), Stack(tit, tc, td)) =>
        if cit == tit && cit.max_stack() > 1 && tc < cit.max_stack() {
          let (rem, new_dst) = @kernel.transfer(cc, tc, 1, cit.max_stack())
          set_target(Stack(tit, new_dst, td))
          inv.cursor = if rem > 0 { Stack(cit, rem, cd) } else { Empty }
          true
        } else {
          if slot_idx == 1 && cit.fuel_burn_ms() <= 0 {
            return false
          }
          set_target(inv.cursor)
          inv.cursor = cur_slot
          true
        }
    }
  } else {
    match (inv.cursor, cur_slot) {
      (Empty, Empty) => false
      (Empty, Stack(_, _, _)) => {
        inv.cursor = cur_slot
        set_target(Empty)
        true
      }
      (Stack(cit, _, _), Empty) => {
        if slot_idx == 1 && cit.fuel_burn_ms() <= 0 {
          return false
        }
        set_target(inv.cursor)
        inv.cursor = Empty
        true
      }
      (Stack(cit, cc, cd), Stack(tit, tc, td)) =>
        if cit == tit && cit.max_stack() > 1 {
          let (m, rem) = @kernel.merge_stacks(tc, cc, cit.max_stack())
          set_target(Stack(tit, m, td))
          inv.cursor = if rem > 0 { Stack(cit, rem, cd) } else { Empty }
          true
        } else {
          if slot_idx == 1 && cit.fuel_burn_ms() <= 0 {
            return false
          }
          set_target(inv.cursor)
          inv.cursor = cur_slot
          true
        }
    }
  }
}

///|
pub fn Furnace::drain_as_drops(
  self : Furnace,
  x : Double,
  y : Double,
  z : Double,
) -> Array[ItemDrop] {
  let drops : Array[ItemDrop] = []
  match self.input {
    Stack(it, c, d) => {
      self.input = Empty
      drops.push({ item: it, count: c, durability: d, x, y, z })
    }
    Empty => ()
  }
  match self.fuel {
    Stack(it, c, d) => {
      self.fuel = Empty
      drops.push({ item: it, count: c, durability: d, x, y, z })
    }
    Empty => ()
  }
  match self.output {
    Stack(it, c, d) => {
      self.output = Empty
      drops.push({ item: it, count: c, durability: d, x, y, z })
    }
    Empty => ()
  }
  if self.alloy_primed {
    self.alloy_primed = false
    drops.push({ item: IronIngot, count: 1, durability: 0, x, y, z })
  }
  drops
}

///|
pub(all) struct FurnaceStore {
  furnaces : Map[BlockPos, Furnace]
}

///|
pub fn FurnaceStore::new() -> FurnaceStore {
  { furnaces: {} }
}

///|
pub fn FurnaceStore::get_or_create(
  self : FurnaceStore,
  pos : BlockPos,
) -> Furnace {
  match self.furnaces.get(pos) {
    Some(f) => f
    None => {
      let f = Furnace::new()
      self.furnaces.set(pos, f)
      f
    }
  }
}

///|
pub fn FurnaceStore::remove_and_drop(
  self : FurnaceStore,
  pos : BlockPos,
) -> Array[ItemDrop] {
  match self.furnaces.get(pos) {
    Some(f) => {
      self.furnaces.remove(pos)
      f.drain_as_drops(
        pos.x.to_double() + 0.5,
        pos.y.to_double() + 0.5,
        pos.z.to_double() + 0.5,
      )
    }
    None => []
  }
}
