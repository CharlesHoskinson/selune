// SeluneCraft v2 survival and crafting protocol model (Quint 0.35.0).
//
// One player, one Moonstone Chest, one Silverfire Furnace and the dropped item
// entities in the world. Item kinds are abstracted to 8 representatives. Ghost
// counters `minted` and `burned` record every legitimate creation and
// destruction of an item, so conservation is a state invariant. `prev_dur` and
// `prev_serial` hold the tool state of the previous step, so durability
// monotonicity is a state invariant as well.
//
// Requirements: SC2-002 (vitals), SC2-004 (death drops), SC2-005 (inventory),
// SC2-006 (chest), SC2-007 (crafting), SC2-008 (furnace), SC2-009 (durability).
module survival_crafting {
  // ---- constants --------------------------------------------------------
  pure val MAX_VITAL = 20
  pure val STACK = 64
  pure val INV_CAP = 36 * STACK      // 27 backpack + 9 hotbar slots
  pure val CHEST_CAP = 27 * STACK
  pure val SMELT_TICKS = 2           // ticks of burn time per smelted item
  pure val COAL_BURN = 8             // ticks of burn time per coal
  pure val PICK_DUR = 3              // durability of a crafted pickaxe
  pure val KINDS = Set("log", "plank", "stick", "coal", "raw_iron", "ingot", "pick", "berry")
  pure val ZERO = KINDS.mapBy(k => 0)

  type State = {
    inv: str -> int,         // player inventory (backpack + hotbar)
    chest: str -> int,       // Moonstone Chest contents
    world: str -> int,       // dropped item entities
    f_in: int,               // furnace input slot (raw_iron)
    f_fuel: int,             // furnace fuel slot (coal)
    f_out: int,              // furnace output slot (ingot)
    burn_left: int,          // remaining burn ticks of the current fuel item
    progress: int,           // smelt progress of the current input item
    health: int,
    hunger: int,
    tool_dur: int,           // durability of the single pickaxe (0 = none)
    tool_serial: int,        // incremented when a new pickaxe is crafted
    minted: str -> int,      // ghost: items legitimately created
    burned: str -> int,      // ghost: items legitimately destroyed
    chest_in: str -> int,    // ghost: items moved into the chest
    chest_out: str -> int,   // ghost: items moved out of the chest
    prev_dur: int,           // ghost: tool_dur in the previous state
    prev_serial: int,        // ghost: tool_serial in the previous state
  }

  var s: State

  // ---- helpers ----------------------------------------------------------
  pure def add(m: str -> int, k: str, n: int): str -> int = m.set(k, m.get(k) + n)
  pure def clampVital(v: int): int = if (v < 0) 0 else if (v > MAX_VITAL) MAX_VITAL else v
  pure def furnaceHeld(st: State, k: str): int =
    if (k == "raw_iron") st.f_in else if (k == "coal") st.f_fuel else if (k == "ingot") st.f_out else 0
  pure def total(st: State, k: str): int =
    st.inv.get(k) + st.chest.get(k) + st.world.get(k) + furnaceHeld(st, k)
  pure def invTotal(st: State): int = KINDS.fold(0, (acc, k) => acc + st.inv.get(k))
  pure def chestTotal(st: State): int = KINDS.fold(0, (acc, k) => acc + st.chest.get(k))
  pure def hasTool(st: State): bool = total(st, "pick") > 0

  // Every transition records the tool state it started from.
  action commit(nx: State): bool = s' = { ...nx, prev_dur: s.tool_dur, prev_serial: s.tool_serial }

  action init = s' = {
    inv: ZERO, chest: ZERO, world: ZERO,
    f_in: 0, f_fuel: 0, f_out: 0, burn_left: 0, progress: 0,
    health: MAX_VITAL, hunger: MAX_VITAL,
    tool_dur: 0, tool_serial: 0,
    minted: ZERO, burned: ZERO, chest_in: ZERO, chest_out: ZERO,
    prev_dur: 0, prev_serial: 0,
  }

  // ---- mining (SC2-009) -------------------------------------------------
  // Logs and berries need no tool. Coal and iron ore need the pickaxe, which
  // loses 1 durability per block and breaks at 0.
  action mine_hand(k: str): bool = all {
    k.in(Set("log", "berry")),
    commit({ ...s, world: add(s.world, k, 1), minted: add(s.minted, k, 1) }),
  }

  action mine_tool(k: str): bool = all {
    k.in(Set("coal", "raw_iron")),
    s.inv.get("pick") > 0,
    s.tool_dur > 0,
    val dur = s.tool_dur - 1
    val broke = dur == 0
    commit({ ...s,
      world: add(s.world, k, 1),
      minted: add(s.minted, k, 1),
      tool_dur: dur,
      inv: if (broke) add(s.inv, "pick", -1) else s.inv,
      burned: if (broke) add(s.burned, "pick", 1) else s.burned,
    }),
  }

  // ---- inventory (SC2-005) ----------------------------------------------
  action pickup(k: str): bool = all {
    s.world.get(k) > 0,
    invTotal(s) < INV_CAP,
    commit({ ...s, world: add(s.world, k, -1), inv: add(s.inv, k, 1) }),
  }

  action drop(k: str): bool = all {
    s.inv.get(k) > 0,
    commit({ ...s, inv: add(s.inv, k, -1), world: add(s.world, k, 1) }),
  }

  // ---- chest (SC2-006) --------------------------------------------------
  action to_chest(k: str, n: int): bool = all {
    n > 0,
    s.inv.get(k) >= n,
    chestTotal(s) + n <= CHEST_CAP,
    commit({ ...s,
      inv: add(s.inv, k, -n),
      chest: add(s.chest, k, n),
      chest_in: add(s.chest_in, k, n),
    }),
  }

  action from_chest(k: str, n: int): bool = all {
    n > 0,
    s.chest.get(k) >= n,
    invTotal(s) + n <= INV_CAP,
    commit({ ...s,
      chest: add(s.chest, k, -n),
      inv: add(s.inv, k, n),
      chest_out: add(s.chest_out, k, n),
    }),
  }

  // ---- crafting (SC2-007): atomic consume and produce --------------------
  action craft(inputs: str -> int, out: str, n: int): bool = all {
    inputs.keys().forall(k => s.inv.get(k) >= inputs.get(k)),
    val used = inputs.keys().fold(0, (acc, k) => acc + inputs.get(k))
    invTotal(s) - used + n <= INV_CAP,
    val inv1 = inputs.keys().fold(s.inv, (m, k) => add(m, k, -inputs.get(k)))
    val burned1 = inputs.keys().fold(s.burned, (m, k) => add(m, k, inputs.get(k)))
    commit({ ...s, inv: add(inv1, out, n), burned: burned1, minted: add(s.minted, out, n) }),
  }

  action craft_planks = craft(Map("log" -> 1), "plank", 4)
  action craft_sticks = craft(Map("plank" -> 2), "stick", 4)
  // A pickaxe is a new tool: full durability and a new serial number.
  action craft_pick = all {
    not(hasTool(s)),
    s.inv.get("plank") >= 3,
    s.inv.get("stick") >= 2,
    commit({ ...s,
      inv: add(add(add(s.inv, "plank", -3), "stick", -2), "pick", 1),
      burned: add(add(s.burned, "plank", 3), "stick", 2),
      minted: add(s.minted, "pick", 1),
      tool_dur: PICK_DUR,
      tool_serial: s.tool_serial + 1,
    }),
  }

  // ---- furnace (SC2-008) ------------------------------------------------
  action load_input = all {
    s.inv.get("raw_iron") > 0,
    commit({ ...s, inv: add(s.inv, "raw_iron", -1), f_in: s.f_in + 1 }),
  }

  action load_fuel = all {
    s.inv.get("coal") > 0,
    commit({ ...s, inv: add(s.inv, "coal", -1), f_fuel: s.f_fuel + 1 }),
  }

  // Ignite: burn one coal when the fire is out and there is work to do.
  action furnace_ignite = all {
    s.burn_left == 0,
    s.f_fuel > 0,
    s.f_in > 0,
    s.f_out < STACK,
    commit({ ...s, f_fuel: s.f_fuel - 1, burned: add(s.burned, "coal", 1), burn_left: COAL_BURN }),
  }

  // One burn tick. Smelting advances only with input and room for output.
  action furnace_tick = all {
    s.burn_left > 0,
    val canSmelt = s.f_in > 0 and s.f_out < STACK
    val p = if (canSmelt) s.progress + 1 else 0
    val done = canSmelt and p == SMELT_TICKS
    commit({ ...s,
      burn_left: s.burn_left - 1,
      progress: if (done) 0 else p,
      f_in: if (done) s.f_in - 1 else s.f_in,
      f_out: if (done) s.f_out + 1 else s.f_out,
      burned: if (done) add(s.burned, "raw_iron", 1) else s.burned,
      minted: if (done) add(s.minted, "ingot", 1) else s.minted,
    }),
  }

  action take_output = all {
    s.f_out > 0,
    invTotal(s) < INV_CAP,
    commit({ ...s, f_out: s.f_out - 1, inv: add(s.inv, "ingot", 1) }),
  }

  // ---- vitals (SC2-002, SC2-004) ----------------------------------------
  action take_damage(n: int): bool = all {
    s.health > 0,
    n > 0,
    commit({ ...s, health: clampVital(s.health - n) }),
  }

  action hunger_tick = all {
    s.health > 0,
    commit(if (s.hunger > 0) { ...s, hunger: s.hunger - 1 }
           else { ...s, health: clampVital(s.health - 1) }),
  }

  action regen_tick = all {
    s.health > 0,
    s.health < MAX_VITAL,
    s.hunger >= 18,
    commit({ ...s, health: clampVital(s.health + 1) }),
  }

  action eat = all {
    s.health > 0,
    s.inv.get("berry") > 0,
    commit({ ...s,
      inv: add(s.inv, "berry", -1),
      burned: add(s.burned, "berry", 1),
      hunger: clampVital(s.hunger + 2),
    }),
  }

  // Death drops every inventory item as world item entities, then respawns at
  // the Moonstone Shrine with full vitals.
  action respawn = all {
    s.health == 0,
    commit({ ...s,
      world: KINDS.mapBy(k => s.world.get(k) + s.inv.get(k)),
      inv: ZERO,
      health: MAX_VITAL,
      hunger: MAX_VITAL,
    }),
  }

  action step = {
    nondet k = KINDS.oneOf()
    nondet n = 1.to(6).oneOf()
    any {
      mine_hand(k), mine_tool(k), pickup(k), drop(k),
      to_chest(k, n), from_chest(k, n),
      craft_planks, craft_sticks, craft_pick,
      load_input, load_fuel, furnace_ignite, furnace_tick, take_output,
      take_damage(n), hunger_tick, regen_tick, eat, respawn,
    }
  }

  // ---- invariants -------------------------------------------------------
  // SC2-005, SC2-007, SC2-008: no item is created or destroyed outside the
  // recorded mining, crafting, smelting, eating and tool-wear events.
  val inv_items_conserved = KINDS.forall(k => total(s, k) == s.minted.get(k) - s.burned.get(k))

  // SC2-002: health and hunger stay in [0, 20].
  val inv_vitals_bounded = 0 <= s.health and s.health <= MAX_VITAL and 0 <= s.hunger and s.hunger <= MAX_VITAL

  // SC2-009: the durability of the same tool never increases.
  val inv_durability_monotone = (s.tool_serial == s.prev_serial) implies (s.tool_dur <= s.prev_dur)

  // SC2-006: chest contents equal the net transfers into the chest.
  val inv_chest_conserved = KINDS.forall(k => s.chest.get(k) == s.chest_in.get(k) - s.chest_out.get(k))

  // SC2-008: furnace slots and timers stay in range.
  val inv_furnace_bounded = all {
    s.f_in >= 0, s.f_fuel >= 0, s.f_out >= 0, s.f_out <= STACK,
    s.burn_left >= 0, s.burn_left <= COAL_BURN,
    s.progress >= 0, s.progress < SMELT_TICKS,
  }

  // SC2-005, SC2-006: slot counts are nonnegative and within capacity.
  val inv_capacity = all {
    KINDS.forall(k => s.inv.get(k) >= 0 and s.chest.get(k) >= 0 and s.world.get(k) >= 0),
    invTotal(s) <= INV_CAP,
    chestTotal(s) <= CHEST_CAP,
    s.tool_dur >= 0, s.tool_dur <= PICK_DUR,
  }

  val inv_all = inv_items_conserved and inv_vitals_bounded and inv_durability_monotone
    and inv_chest_conserved and inv_furnace_bounded and inv_capacity

  // ---- witnesses --------------------------------------------------------
  // Reached by random simulation: a crafted pickaxe has lost durability by
  // mining, so crafting, pickup and tool wear all fire.
  val wit_tool_worn = s.tool_serial > 0 and s.tool_dur < PICK_DUR

  // Reached by the run craftAndSmeltTest below (19 steps; random simulation
  // does not find it): a worn pickaxe and a smelted ingot in the inventory.
  val wit_crafted_and_smelted = s.tool_serial > 0 and s.tool_dur < PICK_DUR and s.inv.get("ingot") > 0

  run craftAndSmeltTest =
    init
      .then(mine_hand("log")).then(pickup("log"))
      .then(mine_hand("log")).then(pickup("log"))
      .then(craft_planks).then(craft_planks)
      .then(craft_sticks)
      .then(craft_pick)
      .then(mine_tool("coal")).then(pickup("coal"))
      .then(mine_tool("raw_iron")).then(pickup("raw_iron"))
      .then(load_input).then(load_fuel)
      .then(furnace_ignite)
      .then(furnace_tick).then(furnace_tick)
      .then(take_output)
      .expect(wit_crafted_and_smelted and inv_all)

  run chestRoundTripTest =
    init
      .then(mine_hand("log")).then(pickup("log"))
      .then(to_chest("log", 1)).then(from_chest("log", 1))
      .expect(inv_all and s.inv.get("log") == 1 and s.chest.get("log") == 0)

  run deathDropsTest =
    init
      .then(mine_hand("berry")).then(pickup("berry"))
      .then(take_damage(6)).then(take_damage(6)).then(take_damage(6)).then(take_damage(6))
      .then(respawn)
      .expect(inv_all and s.health == MAX_VITAL and s.world.get("berry") == 1 and s.inv.get("berry") == 0)
}
