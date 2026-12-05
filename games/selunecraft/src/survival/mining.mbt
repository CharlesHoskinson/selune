///|
/// Hold-to-break mining, 4 crack stages, tier-gated drops, and verified durability wear (`SC2-009`).

///|
pub(all) struct BreakProgress {
  mut active : Bool
  mut bx : Int32
  mut by : Int32
  mut bz : Int32
  mut elapsed_ms : Int32
  mut required_ms : Int32
  mut stage : Int32
}

///|
pub fn BreakProgress::new() -> BreakProgress {
  {
    active: false,
    bx: 0,
    by: 0,
    bz: 0,
    elapsed_ms: 0,
    required_ms: 0,
    stage: 0,
  }
}

///|
pub fn BreakProgress::reset(self : BreakProgress) -> Unit {
  self.active = false
  self.elapsed_ms = 0
  self.required_ms = 0
  self.stage = 0
}

///|
/// Computes `(required_ms, tier_ok)` for breaking `block_id` with `held` slot (`SC2-009`).
/// Under-tier tools take 5x as long and produce no drops.
pub fn calc_break_time(block_id : Int32, held : Slot) -> (Int32, Bool) {
  let base = @world.block_hardness_ms(block_id)
  if base <= 0 {
    return (0, false)
  }
  let min_tier = @world.block_min_tier(block_id)
  let pref = @world.block_preferred_tool_kind(block_id)
  let (held_tier, held_kind, held_speed) = match held {
    Stack(it, c, _) if c > 0 =>
      (it.tool_tier(), it.tool_kind(), it.tool_speed())
    _ => (0, @world.TOOL_KIND_NONE, 1)
  }
  let matching_tool = pref != @world.TOOL_KIND_NONE && held_kind == pref
  let tier_ok = min_tier == 0 || (matching_tool && held_tier >= min_tier)
  if !tier_ok {
    // Under-tier break takes 5x base time and drops nothing.
    (base * 5, false)
  } else {
    let spd = if matching_tool && held_speed > 1 { held_speed } else { 1 }
    let req = base / spd
    (if req < 50 { 50 } else { req }, true)
  }
}

///|
/// Maps elapsed/required ms to crack decal stage `0..4` (25%, 50%, 75%, 100%).
pub fn crack_stage(elapsed_ms : Int32, required_ms : Int32) -> Int32 {
  if elapsed_ms <= 0 || required_ms <= 0 {
    return 0
  }
  let pct = elapsed_ms * 100 / required_ms
  if pct >= 100 {
    4
  } else if pct >= 75 {
    3
  } else if pct >= 50 {
    2
  } else if pct >= 25 {
    1
  } else {
    0
  }
}

///|
/// Applies verified tool wear (`@kernel.wear_tool`) to `inv.slots[selected_slot]`.
/// Removes tool when durability reaches 0 (`SC2-009`).
pub fn wear_held_tool(inv : Inventory, selected_slot : Int32) -> Unit {
  let s = (selected_slot % HOTBAR_SLOTS + HOTBAR_SLOTS) % HOTBAR_SLOTS
  match inv.slots[s] {
    Stack(it, c, dur) if it.is_tool() && c > 0 =>
      if dur >= 1 {
        let next_dur = @kernel.wear_tool(dur)
        if next_dur == 0 {
          inv.slots[s] = Empty
        } else {
          inv.slots[s] = Stack(it, c, next_dur)
        }
      } else {
        inv.slots[s] = Empty
      }
    _ => ()
  }
}

///|
/// Tier-gated block loot table (`SC2-009`):
/// Stone->Cobblestone, Grass->Dirt, CoalOre->Coal, IronOre->RawIron,
/// MoonsteelOre->RawMoonsteel, TearsCrystal->1..3 TearsShard,
/// Leaves->5% Moonberry, Glass->none.
pub fn block_break_drops(
  block_id : Int32,
  tier_ok : Bool,
  bx : Int32,
  by : Int32,
  bz : Int32,
  rng : @world.Xorshift64,
) -> Array[ItemDrop] {
  if !tier_ok {
    return []
  }
  let x = bx.to_double() + 0.5
  let y = by.to_double() + 0.5
  let z = bz.to_double() + 0.5
  match block_id {
    1 => [{ item: Dirt, count: 1, durability: 0, x, y, z, }] // Grass -> Dirt
    3 => [{ item: Cobblestone, count: 1, durability: 0, x, y, z, }] // Stone -> Cobblestone
    7 | 25 =>
      if rng.next_int(20) == 0 {
        [{ item: Moonberry, count: 1, durability: 0, x, y, z, }]
      } else {
        []
      }
    9 => [] // Glass -> nothing
    11 => {
      let n = 1 + rng.next_int(3)
      [{ item: TearsShard, count: n, durability: 0, x, y, z, }]
    }
    15 => [{ item: Coal, count: 1, durability: 0, x, y, z, }]
    16 => [{ item: RawIron, count: 1, durability: 0, x, y, z, }]
    17 => [{ item: RawMoonsteel, count: 1, durability: 0, x, y, z, }]
    30 => [{ item: Starroot, count: 1, durability: 0, x, y, z, }]
    _ =>
      match item_from_block(block_id) {
        Some(it) => [{ item: it, count: 1, durability: 0, x, y, z, }]
        None => []
      }
  }
}

///|
/// Collect the drops for every torch that will detach when this support breaks.
pub fn attached_torch_drops(
  world : @world.World,
  x : Int32,
  y : Int32,
  z : Int32,
) -> Array[ItemDrop] {
  world
  .attached_torches(x, y, z)
  .map(fn(coords) {
    let (tx, ty, tz) = coords
    {
      item: Torch,
      count: 1,
      durability: 0,
      x: tx.to_double() + 0.5,
      y: ty.to_double() + 0.5,
      z: tz.to_double() + 0.5,
    }
  })
}

///|
/// Collect the door drop (at most 1) when breaking the supporting floor beneath a door (`SCG-017`).
pub fn attached_door_drops(
  world : @world.World,
  x : Int32,
  y : Int32,
  z : Int32,
  drops_blocks : Bool,
) -> Array[ItemDrop] {
  let has_door = if world.supported_door_above(x, y, z) { 1 } else { 0 }
  let drop_flag = if drops_blocks { 1 } else { 0 }
  let count = @formal_kernels.door_floor_removed_drops(has_door, drop_flag)
  if count == 1 {
    [
      {
        item: Door,
        count: 1,
        durability: 0,
        x: x.to_double() + 0.5,
        y: (y + 1).to_double() + 0.5,
        z: z.to_double() + 0.5,
      },
    ]
  } else {
    []
  }
}

///|
/// Initializes hold-to-break tracking for `ray` without advancing elapsed time or breaking a block (`P1-6`).
pub fn begin_mining(
  progress : BreakProgress,
  inv : Inventory,
  selected_slot : Int32,
  ray : @physics.RayHit,
  target_block_override? : Int32 = -1,
) -> Unit {
  let target_block = if target_block_override >= 0 {
    target_block_override
  } else {
    ray.block_id
  }
  if !ray.hit || !@world.block_is_breakable(target_block) {
    progress.reset()
    return
  }
  let s = (selected_slot % HOTBAR_SLOTS + HOTBAR_SLOTS) % HOTBAR_SLOTS
  let held_slot = inv.slots[s]
  let (req_ms, _) = calc_break_time(target_block, held_slot)
  if !progress.active ||
    progress.bx != ray.bx ||
    progress.by != ray.by ||
    progress.bz != ray.bz ||
    progress.required_ms != req_ms {
    progress.active = true
    progress.bx = ray.bx
    progress.by = ray.by
    progress.bz = ray.bz
    progress.elapsed_ms = 0
    progress.required_ms = req_ms
    progress.stage = 0
  }
}

///|
/// Advances hold-to-break state by `dt_ms`.
/// Returns `(completed_block_id, drops)`: `completed_block_id == 0` while still mining or idle.
/// When `mutate_world` is `false` (e.g. v3 chunk-streamed mode), computes break timing,
/// tool wear, and drops against `target_block_override` (or `ray.block_id`) without
/// mutating or dirtying legacy `world`.
pub fn step_mining(
  progress : BreakProgress,
  world : @world.World,
  inv : Inventory,
  selected_slot : Int32,
  mode : GameMode,
  held : Bool,
  ray : @physics.RayHit,
  dt_ms : Int32,
  rng : @world.Xorshift64,
  mutate_world? : Bool = true,
  target_block_override? : Int32 = -1,
) -> (Int32, Array[ItemDrop]) {
  let target_block = if target_block_override >= 0 {
    target_block_override
  } else {
    ray.block_id
  }
  if !held || !ray.hit || !@world.block_is_breakable(target_block) {
    progress.reset()
    return (0, [])
  }
  // Creative mode breaks instantly with zero drops (`SC2-001`, `SCG-017`)
  if mode_instant_break(mode) {
    progress.reset()
    let broken = target_block
    if mutate_world {
      let had_door_above = world.supported_door_above(ray.bx, ray.by, ray.bz)
      if broken == @world.BLOCK_DOOR {
        world.break_door_pair(ray.bx, ray.by, ray.bz)
      } else {
        let _ = world.set_block(ray.bx, ray.by, ray.bz, @world.BLOCK_AIR)
        if had_door_above {
          world.break_door_pair(ray.bx, ray.by + 1, ray.bz)
        }
      }
    }
    return (broken, [])
  }
  // Reset elapsed time when crosshair moves to a different block or tool speed changes (`SC2-009`, `P1-6`)
  let s = (selected_slot % HOTBAR_SLOTS + HOTBAR_SLOTS) % HOTBAR_SLOTS
  let held_slot = inv.slots[s]
  let (req_ms, tier_ok) = calc_break_time(target_block, held_slot)
  if !progress.active ||
    progress.bx != ray.bx ||
    progress.by != ray.by ||
    progress.bz != ray.bz ||
    progress.required_ms != req_ms {
    progress.active = true
    progress.bx = ray.bx
    progress.by = ray.by
    progress.bz = ray.bz
    progress.elapsed_ms = 0
    progress.required_ms = req_ms
    progress.stage = 0
  }
  if dt_ms <= 0 {
    progress.stage = crack_stage(progress.elapsed_ms, progress.required_ms)
    return (0, [])
  }
  progress.elapsed_ms = progress.elapsed_ms + dt_ms
  progress.stage = crack_stage(progress.elapsed_ms, progress.required_ms)
  if progress.elapsed_ms >= progress.required_ms {
    let broken = target_block
    let bx = ray.bx
    let by = ray.by
    let bz = ray.bz
    let broken_meta = if mutate_world { world.get_meta(bx, by, bz) } else { 0 }
    let drops_enabled = mode_drops_blocks(mode)
    let detached_drops = if mutate_world && drops_enabled {
      attached_torch_drops(world, bx, by, bz)
    } else {
      []
    }
    let door_drops = if mutate_world {
      attached_door_drops(world, bx, by, bz, drops_enabled)
    } else {
      []
    }
    if mutate_world {
      let had_door_above = world.supported_door_above(bx, by, bz)
      if broken == @world.BLOCK_DOOR {
        world.break_door_pair(bx, by, bz)
      } else {
        let _ = world.set_block(bx, by, bz, @world.BLOCK_AIR)
        if had_door_above {
          world.break_door_pair(bx, by + 1, bz)
        }
      }
    }
    wear_held_tool(inv, s)
    let drops = if drops_enabled {
      if tier_ok && @world.is_half_block(broken, broken_meta) {
        [
          {
            item: MoonwoodSlab,
            count: 1,
            durability: 0,
            x: bx.to_double() + 0.5,
            y: by.to_double() + 0.5,
            z: bz.to_double() + 0.5,
          },
        ]
      } else if broken == @world.BLOCK_STARROOT {
        let sx = bx.to_double() + 0.5
        let sy = by.to_double() + 0.5
        let sz = bz.to_double() + 0.5
        if @world.starroot_is_mature(broken_meta) {
          [
            { item: Starroot, count: 1, durability: 0, x: sx, y: sy, z: sz },
            {
              item: StarrootCutting,
              count: 1,
              durability: 0,
              x: sx,
              y: sy,
              z: sz,
            },
          ]
        } else {
          [{ item: StarrootCutting, count: 1, durability: 0, x: sx, y: sy, z: sz }]
        }
      } else {
        block_break_drops(broken, tier_ok, bx, by, bz, rng)
      }
    } else {
      []
    }
    for drop in detached_drops {
      drops.push(drop)
    }
    for drop in door_drops {
      drops.push(drop)
    }
    progress.reset()
    (broken, drops)
  } else {
    (0, [])
  }
}
