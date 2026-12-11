///|
/// SelûneCraft v3 Astral Forge (`SC3-C-002`, `SC3-C-012`).
/// Distinct from the v2 `Furnace`, with strict output-slot capacity checks
/// BEFORE consuming fuel or input.

///|
pub const ASTRAL_FORGE_COOK_MS : Int32 = 10000

///|
/// Maps an Astral Forge input item to its smelted output item.
pub fn astral_smelt_output(input : ItemId) -> ItemId? {
  match input {
    MoonsteelOre | RawMoonsteel => Some(MoonsteelIngot)
    IronOre | RawIron => Some(IronIngot)
    Sand | StarlightSand => Some(Glass)
    Cobblestone => Some(Stone)
    RawGlowMutton => Some(GlowMutton)
    Starroot => Some(BakedStarroot)
    TearsShard => Some(SilverfireIngot)
    _ => None
  }
}

///|
pub(all) struct AstralForge {
  mut input : Slot
  mut fuel : Slot
  mut output : Slot
  mut burn_left_ms : Int32
  mut burn_total_ms : Int32
  mut progress_ms : Int32
  mut cook_time_ms : Int32
  mut active_input : ItemId?
}

///|
pub fn AstralForge::new(
  cook_time_ms? : Int32 = ASTRAL_FORGE_COOK_MS,
) -> AstralForge {
  let ct = if cook_time_ms > 0 { cook_time_ms } else { ASTRAL_FORGE_COOK_MS }
  {
    input: Empty,
    fuel: Empty,
    output: Empty,
    burn_left_ms: 0,
    burn_total_ms: 0,
    progress_ms: 0,
    cook_time_ms: ct,
    active_input: None,
  }
}

///|
/// True iff `self.output` can accept one additional unit of `out_item`.
pub fn AstralForge::can_accept_output(
  self : AstralForge,
  out_item : ItemId,
) -> Bool {
  match self.output {
    Empty => true
    Stack(it, c, _) => it == out_item && c > 0 && c < out_item.max_stack()
  }
}

///|
fn AstralForge::current_recipe(self : AstralForge) -> (ItemId, ItemId)? {
  match self.input {
    Stack(it, c, _) if c > 0 =>
      match astral_smelt_output(it) {
        Some(out_item) => Some((it, out_item))
        None => None
      }
    _ => None
  }
}

///|
fn AstralForge::ignite_fuel(self : AstralForge) -> Bool {
  match self.fuel {
    Stack(it, c, d) if c > 0 => {
      let burn_ms = it.fuel_burn_ms()
      if burn_ms <= 0 {
        return false
      }
      if c <= 1 {
        self.fuel = Empty
      } else {
        self.fuel = Stack(it, c - 1, d)
      }
      self.burn_left_ms = burn_ms
      self.burn_total_ms = burn_ms
      true
    }
    _ => false
  }
}

///|
fn AstralForge::complete_one(self : AstralForge, out_item : ItemId) -> Bool {
  if !self.can_accept_output(out_item) {
    return false
  }
  match self.input {
    Stack(it, c, d) if c > 0 =>
      if c <= 1 {
        self.input = Empty
      } else {
        self.input = Stack(it, c - 1, d)
      }
    _ => return false
  }
  match self.output {
    Empty => self.output = Stack(out_item, 1, out_item.max_durability())
    Stack(it, c, d) => self.output = Stack(it, c + 1, d)
  }
  self.progress_ms = 0
  true
}

///|
/// Advances the Astral Forge by `dt_ms` milliseconds (`SC3-C-002`, `SC3-C-012`).
/// Strictly checks output capacity BEFORE consuming fuel or input so a blocked
/// output preserves both input and fuel, resuming cleanly once space opens.
pub fn AstralForge::step(self : AstralForge, dt_ms : Int32) -> Unit {
  if dt_ms <= 0 {
    return
  }
  let cook_ms = if self.cook_time_ms > 0 {
    self.cook_time_ms
  } else {
    ASTRAL_FORGE_COOK_MS
  }
  let mut rem = dt_ms
  while rem > 0 {
    let (in_item, out_item) = match self.current_recipe() {
      Some(pair) => pair
      None => {
        self.progress_ms = 0
        self.active_input = None
        return
      }
    }
    if self.active_input != Some(in_item) {
      self.progress_ms = 0
      self.active_input = Some(in_item)
    }
    // SC3-C-012: Check output capacity BEFORE consuming fuel or input.
    if !self.can_accept_output(out_item) {
      return
    }
    if self.burn_left_ms <= 0 {
      if !self.ignite_fuel() {
        self.progress_ms = 0
        return
      }
    }
    let need_cook = cook_ms - self.progress_ms
    let mut step_dt = rem
    if self.burn_left_ms < step_dt {
      step_dt = self.burn_left_ms
    }
    if need_cook > 0 && need_cook < step_dt {
      step_dt = need_cook
    }
    if step_dt <= 0 {
      step_dt = 1
    }
    self.burn_left_ms = self.burn_left_ms - step_dt
    self.progress_ms = self.progress_ms + step_dt
    rem = rem - step_dt
    if self.progress_ms >= cook_ms {
      let _ = self.complete_one(out_item)
    }
  }
}
