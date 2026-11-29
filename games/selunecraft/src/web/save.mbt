///|
/// Deterministic `selunecraft-save/2` persistence (`SC2-014`).
/// Computes a sorted `[index, id, meta]` `voxel_delta` relative to `World::generate(seed)`,
/// serializes in under 2 KiB for an unedited world, rejects any schema != `selunecraft-save/2`,
/// and round-trips to an identical `World::world_hash`.

///|
pub const SAVE_SCHEMA : String = "selunecraft-save/2"

///|
fn write_save_slot_tuple(
  buf : StringBuilder,
  idx : Int,
  slot : @survival.Slot,
) -> Bool {
  match slot {
    Empty => false
    Stack(it, c, dur) => {
      buf.write_char('[')
      buf.write_string(idx.to_string())
      buf.write_char(',')
      write_json_str(buf, it.to_key())
      buf.write_char(',')
      buf.write_string(c.to_string())
      buf.write_char(',')
      buf.write_string(dur.to_string())
      buf.write_char(']')
      true
    }
  }
}

///|
fn write_furnace_slot_json(buf : StringBuilder, slot : @survival.Slot) -> Unit {
  match slot {
    Empty => buf.write_string("null")
    Stack(it, c, dur) => {
      buf.write_char('[')
      write_json_str(buf, it.to_key())
      buf.write_char(',')
      buf.write_string(c.to_string())
      buf.write_char(',')
      buf.write_string(dur.to_string())
      buf.write_char(']')
    }
  }
}

///|
/// v2 export 20: Serialize full world state as compact JSON `selunecraft-save/2` (`SC2-014`).
#export_name("mc_save")
pub fn mc_save() -> String {
  let st = get_or_init_state()
  let w = st.world
  let p = st.player
  let v = st.vitals
  let base = @world.World::generate(w.seed)

  let buf = StringBuilder(capacity=512)
  buf.write_string("{\"schema\":\"")
  buf.write_string(SAVE_SCHEMA)
  buf.write_string("\",\"seed\":\"")
  buf.write_string(w.seed.to_string())
  buf.write_string("\",\"mode\":")
  write_json_str(buf, st.mode.to_name())
  buf.write_string(",\"tod\":")
  write_json_num3(buf, st.sky.tod)
  buf.write_string(",\"lunar_phase\":")
  buf.write_string(st.sky.lunar_phase.to_string())
  if st.prospector_journey is Some(journey) {
    buf.write_string(",\"prospector_journey\":[")
    buf.write_string(journey.floor_y.to_string())
    buf.write_char(',')
    buf.write_string(journey.stage.save_id().to_string())
    buf.write_char(']')
  }

  // Player object
  buf.write_string(",\"player\":{\"x\":")
  write_json_num3(buf, p.x)
  buf.write_string(",\"y\":")
  write_json_num3(buf, p.y)
  buf.write_string(",\"z\":")
  write_json_num3(buf, p.z)
  buf.write_string(",\"yaw\":")
  write_json_num3(buf, p.yaw)
  buf.write_string(",\"pitch\":")
  write_json_num3(buf, p.pitch)
  buf.write_string(",\"health\":")
  buf.write_string(v.health.to_string())
  buf.write_string(",\"hunger\":")
  buf.write_string(v.hunger.to_string())
  buf.write_string(",\"oxygen\":")
  buf.write_string(v.oxygen.to_string())
  buf.write_string(",\"difficulty\":")
  write_json_str(buf, st.difficulty.to_name())
  buf.write_char('}')

  // Inventory: non-empty [slot, key, count, durability]
  buf.write_string(",\"inventory\":[")
  let mut first_inv = true
  for i in 0..<@survival.INVENTORY_SLOTS {
    match st.inv.slots[i] {
      Empty => ()
      slot => {
        if !first_inv { buf.write_char(',') }
        let _ = write_save_slot_tuple(buf, i, slot)
        first_inv = false
      }
    }
  }
  buf.write_char(']')

  // Cursor & crafting grid (`P0-2`)
  buf.write_string(",\"cursor\":")
  write_furnace_slot_json(buf, st.inv.cursor)
  buf.write_string(",\"craft_grid\":[")
  let mut first_cg = true
  for i in 0..<@survival.CRAFT_GRID_SLOTS {
    match st.inv.craft_grid[i] {
      Empty => ()
      slot => {
        if !first_cg { buf.write_char(',') }
        let _ = write_save_slot_tuple(buf, i, slot)
        first_cg = false
      }
    }
  }
  buf.write_char(']')

  // Containers: [[[x, y, z], [[slot, key, count, dur], ...]]]
  buf.write_string(",\"containers\":[")
  let mut first_c = true
  for entry in st.chests.chests {
    let (pos, cont) = entry
    if !first_c { buf.write_char(',') }
    first_c = false
    buf.write_string("[[")
    buf.write_string(pos.x.to_string())
    buf.write_char(',')
    buf.write_string(pos.y.to_string())
    buf.write_char(',')
    buf.write_string(pos.z.to_string())
    buf.write_string("],[")
    let mut first_cs = true
    for i in 0..<@survival.CHEST_SLOTS {
      match cont.slots[i] {
        Empty => ()
        slot => {
          if !first_cs { buf.write_char(',') }
          let _ = write_save_slot_tuple(buf, i, slot)
          first_cs = false
        }
      }
    }
    buf.write_string("]]")
  }
  buf.write_char(']')

  // Furnaces: [[[x, y, z], {input, fuel, output, burn_left_ms, progress_ms, alloy_primed}]]
  buf.write_string(",\"furnaces\":[")
  let mut first_f = true
  for entry in st.furnaces.furnaces {
    let (pos, furn) = entry
    if !first_f { buf.write_char(',') }
    first_f = false
    buf.write_string("[[")
    buf.write_string(pos.x.to_string())
    buf.write_char(',')
    buf.write_string(pos.y.to_string())
    buf.write_char(',')
    buf.write_string(pos.z.to_string())
    buf.write_string("],{\"input\":")
    write_furnace_slot_json(buf, furn.input)
    buf.write_string(",\"fuel\":")
    write_furnace_slot_json(buf, furn.fuel)
    buf.write_string(",\"output\":")
    write_furnace_slot_json(buf, furn.output)
    buf.write_string(",\"burn_left_ms\":")
    buf.write_string(furn.burn_left_ms.to_string())
    buf.write_string(",\"progress_ms\":")
    buf.write_string(furn.progress_ms.to_string())
    buf.write_string(",\"alloy_primed\":")
    buf.write_string(if furn.alloy_primed { "true" } else { "false" })
    buf.write_string("}]")
  }
  buf.write_char(']')

  // Entities: [[kind_key, x, y, z, health]] (plus optional 6th bool for small slime)
  buf.write_string(",\"entities\":[")
  let mut first_e = true
  for i in 0..<@entities.MAX_MOBS {
    match st.entities.mobs[i] {
      None => ()
      Some(m) => {
        if !first_e { buf.write_char(',') }
        first_e = false
        buf.write_char('[')
        write_json_str(buf, m.kind.to_key())
        buf.write_char(',')
        write_json_num3(buf, m.x)
        buf.write_char(',')
        write_json_num3(buf, m.y)
        buf.write_char(',')
        write_json_num3(buf, m.z)
        buf.write_char(',')
        buf.write_string(m.health.to_string())
        if m.is_small {
          buf.write_string(",true")
        }
        buf.write_char(']')
      }
    }
  }
  buf.write_char(']')

  // Dropped item entities: [key, count, durability, x, y, z, age_ms, pickup_delay_ms?]
  buf.write_string(",\"dropped_items\":[")
  let mut first_di = true
  for i in 0..<@entities.MAX_ITEMS {
    match st.entities.items[i] {
      None => ()
      Some(ent) => {
        if !first_di { buf.write_char(',') }
        first_di = false
        buf.write_char('[')
        write_json_str(buf, ent.item.to_key())
        buf.write_char(',')
        buf.write_string(ent.count.to_string())
        buf.write_char(',')
        buf.write_string(ent.durability.to_string())
        buf.write_char(',')
        write_json_num3(buf, ent.x)
        buf.write_char(',')
        write_json_num3(buf, ent.y)
        buf.write_char(',')
        write_json_num3(buf, ent.z)
        buf.write_char(',')
        buf.write_string(ent.age_ms.to_string())
        if ent.pickup_delay_ms > 0 {
          buf.write_char(',')
          buf.write_string(ent.pickup_delay_ms.to_string())
        }
        buf.write_char(']')
      }
    }
  }
  buf.write_char(']')

  // Falling gravity blocks (`P0-2`): [[block_id, meta, x, y, z, tick_acc_ms]]
  buf.write_string(",\"falling_blocks\":[")
  let mut first_fb = true
  for i in 0..<@entities.MAX_FALLING_BLOCKS {
    match st.entities.falling[i] {
      None => ()
      Some(fb) => {
        if !first_fb { buf.write_char(',') }
        first_fb = false
        buf.write_char('[')
        buf.write_string(fb.block_id.to_string())
        buf.write_char(',')
        buf.write_string(fb.meta.to_string())
        buf.write_char(',')
        buf.write_string(fb.x.to_string())
        buf.write_char(',')
        buf.write_string(fb.y.to_string())
        buf.write_char(',')
        buf.write_string(fb.z.to_string())
        buf.write_char(',')
        buf.write_string(fb.tick_acc_ms.to_string())
        buf.write_char(']')
      }
    }
  }
  buf.write_char(']')

  // Sorted voxel_delta: [[index, id, meta], ...] in strictly ascending index order (`SC2-014`)
  buf.write_string(",\"voxel_delta\":[")
  let mut first_d = true
  for y in 0..<@world.WORLD_H {
    for z in 0..<@world.WORLD_D {
      for x in 0..<@world.WORLD_W {
        let cur_b = w.get_block(x, y, z)
        let cur_m = w.get_meta(x, y, z)
        let base_b = base.get_block(x, y, z)
        let base_m = base.get_meta(x, y, z)
        if cur_b != base_b || cur_m != base_m {
          let vidx = @world.world_voxel_index(x, y, z)
          if !first_d { buf.write_char(',') }
          first_d = false
          buf.write_char('[')
          buf.write_string(vidx.to_string())
          buf.write_char(',')
          buf.write_string(cur_b.to_string())
          buf.write_char(',')
          buf.write_string(cur_m.to_string())
          buf.write_char(']')
        }
      }
    }
  }
  buf.write_string("]}")
  buf.to_string()
}

///|
const U64_MAX_DIV_10 : UInt64 = 1844674407370955161UL

///|
const U64_MAX_MOD_10 : UInt64 = 5UL

///|
const SAVE_MIN_XZ : Double = -64.0

///|
const SAVE_MAX_X : Double = 176.0 // WORLD_W (112) + 64

///|
const SAVE_MAX_Z : Double = 176.0 // WORLD_D (112) + 64

///|
const SAVE_MIN_Y : Double = -64.0

///|
const SAVE_MAX_Y : Double = 176.0 // WORLD_H (48) + 128

///|
/// Overflow-checked decimal `UInt64` parser (`P2-7`).
fn parse_u64_decimal(s : String) -> UInt64? {
  if s.length() == 0 {
    return None
  }
  let mut acc : UInt64 = 0UL
  for i = 0; i < s.length(); i = i + 1 {
    let ch = s[i].to_int()
    if ch < 48 || ch > 57 {
      return None
    }
    let digit = (ch - 48).to_uint64()
    if acc > U64_MAX_DIV_10 || (acc == U64_MAX_DIV_10 && digit > U64_MAX_MOD_10) {
      return None
    }
    acc = acc * 10UL + digit
  }
  Some(acc)
}

///|
fn json_finite_double(j : Json) -> Double? {
  match j {
    Number(n, ..) => if n.is_nan() || n.is_inf() { None } else { Some(n) }
    _ => None
  }
}

///|
fn json_exact_int(j : Json) -> Int? {
  match j {
    Number(n, ..) =>
      if n.is_nan() ||
        n.is_inf() ||
        @math.floor(n) != n ||
        n < -2147483648.0 ||
        n > 2147483647.0 {
        None
      } else {
        Some(n.to_int())
      }
    _ => None
  }
}

///|
fn is_valid_save_coord(x : Double, y : Double, z : Double) -> Bool {
  !x.is_nan() &&
  !x.is_inf() &&
  !y.is_nan() &&
  !y.is_inf() &&
  !z.is_nan() &&
  !z.is_inf() &&
  x >= SAVE_MIN_XZ &&
  x <= SAVE_MAX_X &&
  z >= SAVE_MIN_XZ &&
  z <= SAVE_MAX_Z &&
  y >= SAVE_MIN_Y &&
  y <= SAVE_MAX_Y
}

///|
fn is_valid_container_pos(pos : @survival.BlockPos) -> Bool {
  pos.x >= 0 &&
  pos.x < @world.WORLD_W &&
  pos.y >= 1 &&
  pos.y < @world.WORLD_H &&
  pos.z >= 0 &&
  pos.z < @world.WORLD_D
}

///|
/// Shared validated stack decoder enforcing integral counts in `[1, max_stack()]`
/// and legal durability (`0` for non-tools, `[1, max_dur]` for tools) (`P1-1`).
fn decode_validated_stack(
  key_j : Json,
  count_j : Json,
  dur_j : Json?,
) -> @survival.Slot? {
  let key = match key_j {
    String(k) => k
    _ => return None
  }
  let it = match @survival.ItemId::from_key(key) {
    Some(item) => item
    None => return None
  }
  let cnt = match json_exact_int(count_j) {
    Some(c) if c >= 1 && c <= it.max_stack() => c
    _ => return None
  }
  let max_dur = it.max_durability()
  let dur = match dur_j {
    Some(dj) =>
      match json_exact_int(dj) {
        Some(d) =>
          if max_dur == 0 {
            if d == 0 { 0 } else { return None }
          } else if d >= 1 && d <= max_dur {
            d
          } else {
            return None
          }
        None => return None
      }
    None => max_dur
  }
  Some(Stack(it, cnt, dur))
}

///|
fn parse_validated_slot_3(j : Json) -> @survival.Slot? {
  match j {
    Null => Some(Empty)
    Array(arr) if arr.length() == 2 =>
      decode_validated_stack(arr[0], arr[1], None)
    Array(arr) if arr.length() == 3 =>
      decode_validated_stack(arr[0], arr[1], Some(arr[2]))
    _ => None
  }
}

///|
fn parse_pos_3(j : Json) -> @survival.BlockPos? {
  match j {
    Array(arr) if arr.length() == 3 =>
      match (json_exact_int(arr[0]), json_exact_int(arr[1]), json_exact_int(arr[2])) {
        (Some(x), Some(y), Some(z)) => Some({ x, y, z })
        _ => None
      }
    _ => None
  }
}

///|
fn maybe_schedule_dynamic_voxel(
  w : @world.World,
  x : Int,
  y : Int,
  z : Int,
) -> Unit {
  if x < 0 ||
    x >= @world.WORLD_W ||
    y < 0 ||
    y >= @world.WORLD_H ||
    z < 0 ||
    z >= @world.WORLD_D {
    return
  }
  let blk = w.get_block(x, y, z)
  if blk == @world.BLOCK_WATER || @world.block_is_gravity(blk) {
    w.schedule_block_update(x, y, z)
  }
}

///|
/// Deterministically re-schedules water/sand updates for delta-edited voxels and neighbors (`P0-2`).
fn schedule_loaded_voxel_updates(
  w : @world.World,
  applied_vidxs : Array[Int],
) -> Unit {
  applied_vidxs.sort()
  for vidx in applied_vidxs {
    let (x, y, z) = @world.unpack_voxel_index(vidx)
    maybe_schedule_dynamic_voxel(w, x, y, z)
    maybe_schedule_dynamic_voxel(w, x + 1, y, z)
    maybe_schedule_dynamic_voxel(w, x - 1, y, z)
    maybe_schedule_dynamic_voxel(w, x, y + 1, z)
    maybe_schedule_dynamic_voxel(w, x, y - 1, z)
    maybe_schedule_dynamic_voxel(w, x, y, z + 1)
    maybe_schedule_dynamic_voxel(w, x, y, z - 1)
  }
}

///|
/// v2 export 21: Load a `selunecraft-save/2` JSON string (`SC2-014`).
/// Rejects any save whose `schema != "selunecraft-save/2"`, out-of-range coordinates (`P0-1`),
/// invalid item stacks (`P1-1`), contradictory containers (`P1-2`), or overflowing seed (`P2-7`)
/// (returns `0` without mutating live engine state).
/// On success, returns low 32 bits of `World::world_hash` (forced non-zero if low 32 bits == 0).
#export_name("mc_load")
pub fn mc_load(save : String) -> Int {
  let parsed = @json.parse(save) catch { _ => return 0 }
  let root = match parsed {
    Object(m) => m
    _ => return 0
  }
  // Strictly enforce schema == "selunecraft-save/2"
  match root.get("schema") {
    Some(String(s)) if s == SAVE_SCHEMA => ()
    _ => return 0
  }
  let seed = match root.get("seed") {
    Some(String(s)) =>
      match parse_u64_decimal(s) {
        Some(v) => v
        None => return 0
      }
    Some(Number(n, ..)) => {
      if n.is_nan() ||
        n.is_inf() ||
        @math.floor(n) != n ||
        n < 0.0 ||
        n > 9007199254740991.0 {
        return 0
      }
      n.to_int64().reinterpret_as_uint64()
    }
    _ => return 0
  }
  let mode = match root.get("mode") {
    Some(String(ms)) =>
      match @survival.GameMode::from_name(ms) {
        Some(gm) => gm
        None => return 0
      }
    None => @survival.Survival
    _ => return 0
  }
  let mut difficulty = @survival.Moonmeadow
  match root.get("player") {
    Some(Object(pm)) =>
      match pm.get("difficulty") {
        Some(String(ds)) =>
          match @survival.Difficulty::from_name(ds) {
            Some(df) => difficulty = df
            None => ()
          }
        _ => ()
      }
    _ => ()
  }

  // Generate fresh base world for `seed` and clear auto-spawned mobs before restoring saved ones
  let st = create_engine_state(seed, mode, difficulty)
  match root.get("prospector_journey") {
    Some(value) if mode == Survival =>
      match decode_prospector_journey(value) {
        Some(journey) => st.prospector_journey = Some(journey)
        None => return 0
      }
    Some(_) => return 0
    None => ()
  }
  for i in 0..<@entities.MAX_MOBS {
    st.entities.mobs[i] = None
  }
  st.entities.mob_count = 0
  // Clear starter hotbar before loading saved inventory
  for i in 0..<@survival.INVENTORY_SLOTS {
    st.inv.slots[i] = Empty
  }

  // Apply voxel_delta and collect edited voxel indices for deterministic fluid/sand resumption (`P0-2`)
  let applied_vidxs : Array[Int] = []
  match root.get("voxel_delta") {
    Some(Array(deltas)) =>
      for entry in deltas {
        match entry {
          Array(triple) if triple.length() >= 3 => {
            let vidx = match json_exact_int(triple[0]) {
              Some(v) => v
              None => return 0
            }
            let bid = match json_exact_int(triple[1]) {
              Some(v) => v
              None => return 0
            }
            let meta = match json_exact_int(triple[2]) {
              Some(v) if v >= 0 && v <= 255 => v
              _ => return 0
            }
            if !st.world.apply_saved_voxel(vidx, bid, meta) {
              return 0
            }
            applied_vidxs.push(vidx)
          }
          _ => return 0
        }
      }
    None => ()
    _ => return 0
  }
  st.world.recompute_all_light()
  st.world.mark_all_dirty()
  schedule_loaded_voxel_updates(st.world, applied_vidxs)

  // Restore sky
  match root.get("tod") {
    Some(j) =>
      match json_finite_double(j) {
        Some(v) => st.sky.tod = wrap_tod(v)
        None => return 0
      }
    None => ()
  }
  match root.get("lunar_phase") {
    Some(j) =>
      match json_exact_int(j) {
        Some(lp) => st.sky.lunar_phase = ((lp % 8) + 8) % 8
        None => return 0
      }
    None => ()
  }

  // Restore & validate player & vitals (`P0-1`)
  match root.get("player") {
    Some(Object(pm)) => {
      let px = match pm.get("x") {
        Some(j) =>
          match json_finite_double(j) {
            Some(v) => v
            None => return 0
          }
        None => st.player.x
      }
      let py = match pm.get("y") {
        Some(j) =>
          match json_finite_double(j) {
            Some(v) => v
            None => return 0
          }
        None => st.player.y
      }
      let pz = match pm.get("z") {
        Some(j) =>
          match json_finite_double(j) {
            Some(v) => v
            None => return 0
          }
        None => st.player.z
      }
      if !is_valid_save_coord(px, py, pz) {
        return 0
      }
      st.player.x = px
      st.player.y = py
      st.player.z = pz
      match pm.get("yaw") {
        Some(j) =>
          match json_finite_double(j) {
            Some(v) => st.player.yaw = v
            None => return 0
          }
        None => ()
      }
      match pm.get("pitch") {
        Some(j) =>
          match json_finite_double(j) {
            Some(v) => st.player.pitch = clamp_d(v, -MAX_PITCH, MAX_PITCH)
            None => return 0
          }
        None => ()
      }
      match pm.get("health") {
        Some(j) =>
          match json_exact_int(j) {
            Some(h) => st.vitals.health = @kernel.clamp_vital(h)
            None => return 0
          }
        None => ()
      }
      match pm.get("hunger") {
        Some(j) =>
          match json_exact_int(j) {
            Some(h) => st.vitals.hunger = @kernel.clamp_vital(h)
            None => return 0
          }
        None => ()
      }
      match pm.get("oxygen") {
        Some(j) =>
          match json_exact_int(j) {
            Some(ox) =>
              st.vitals.oxygen = if ox < 0 { 0 } else if ox > 10 { 10 } else { ox }
            None => return 0
          }
        None => ()
      }
      st.vitals.dead = st.vitals.health <= 0
    }
    None => ()
    _ => return 0
  }

  // Restore inventory with strict stack validation (`P1-1`)
  match root.get("inventory") {
    Some(Array(slots)) =>
      for entry in slots {
        match entry {
          Array(arr) if arr.length() == 3 || arr.length() == 4 => {
            let idx = match json_exact_int(arr[0]) {
              Some(i) if i >= 0 && i < @survival.INVENTORY_SLOTS => i
              _ => return 0
            }
            let dur_j : Json? = if arr.length() == 4 { Some(arr[3]) } else { None }
            match decode_validated_stack(arr[1], arr[2], dur_j) {
              Some(slot) => st.inv.slots[idx] = slot
              None => return 0
            }
          }
          _ => return 0
        }
      }
    None => ()
    _ => return 0
  }

  // Restore cursor (`P0-2`, `P1-1`; backwards-compatible default Empty when omitted)
  match root.get("cursor") {
    Some(j) =>
      match parse_validated_slot_3(j) {
        Some(slot) => st.inv.cursor = slot
        None => return 0
      }
    None => ()
  }

  // Restore crafting grid (`P0-2`, `P1-1`; backwards-compatible default empty when omitted)
  match root.get("craft_grid") {
    Some(Array(cslots)) =>
      for entry in cslots {
        match entry {
          Array(arr) if arr.length() == 3 || arr.length() == 4 => {
            let idx = match json_exact_int(arr[0]) {
              Some(i) if i >= 0 && i < @survival.CRAFT_GRID_SLOTS => i
              _ => return 0
            }
            let dur_j : Json? = if arr.length() == 4 { Some(arr[3]) } else { None }
            match decode_validated_stack(arr[1], arr[2], dur_j) {
              Some(slot) => st.inv.craft_grid[idx] = slot
              None => return 0
            }
          }
          _ => return 0
        }
      }
    None => ()
    _ => return 0
  }

  // Restore containers (`P1-1`, `P1-2`)
  match root.get("containers") {
    Some(Array(list)) =>
      for entry in list {
        match entry {
          Array(pair) if pair.length() == 2 =>
            match (parse_pos_3(pair[0]), pair[1]) {
              (Some(pos), Array(cslots)) => {
                if !is_valid_container_pos(pos) ||
                  st.world.get_block(pos.x, pos.y, pos.z) == @world.BLOCK_FURNACE {
                  return 0
                }
                let cont = st.chests.get_or_create(pos)
                for se in cslots {
                  match se {
                    Array(arr) if arr.length() == 3 || arr.length() == 4 => {
                      let idx = match json_exact_int(arr[0]) {
                        Some(i) if i >= 0 && i < @survival.CHEST_SLOTS => i
                        _ => return 0
                      }
                      let dur_j : Json? = if arr.length() == 4 {
                        Some(arr[3])
                      } else {
                        None
                      }
                      match decode_validated_stack(arr[1], arr[2], dur_j) {
                        Some(slot) => cont.slots[idx] = slot
                        None => return 0
                      }
                    }
                    _ => return 0
                  }
                }
              }
              _ => return 0
            }
          _ => return 0
        }
      }
    None => ()
    _ => return 0
  }

  // Restore furnaces (`P1-1`, `P1-2`)
  match root.get("furnaces") {
    Some(Array(list)) =>
      for entry in list {
        match entry {
          Array(pair) if pair.length() == 2 =>
            match (parse_pos_3(pair[0]), pair[1]) {
              (Some(pos), Object(fm)) => {
                if !is_valid_container_pos(pos) ||
                  st.world.get_block(pos.x, pos.y, pos.z) == @world.BLOCK_CHEST ||
                  st.chests.chests.get(pos) is Some(_) {
                  return 0
                }
                let furn = st.furnaces.get_or_create(pos)
                match fm.get("input") {
                  Some(j) =>
                    match parse_validated_slot_3(j) {
                      Some(slot) => furn.input = slot
                      None => return 0
                    }
                  None => ()
                }
                match fm.get("fuel") {
                  Some(j) =>
                    match parse_validated_slot_3(j) {
                      Some(slot) => furn.fuel = slot
                      None => return 0
                    }
                  None => ()
                }
                match fm.get("output") {
                  Some(j) =>
                    match parse_validated_slot_3(j) {
                      Some(slot) => furn.output = slot
                      None => return 0
                    }
                  None => ()
                }
                match fm.get("burn_left_ms") {
                  Some(j) =>
                    match json_exact_int(j) {
                      Some(b) if b >= 0 && b <= 80000 => furn.burn_left_ms = b
                      _ => return 0
                    }
                  None => ()
                }
                match fm.get("progress_ms") {
                  Some(j) =>
                    match json_exact_int(j) {
                      Some(pr) if pr >= 0 && pr < 10000 => furn.progress_ms = pr
                      _ => return 0
                    }
                  None => ()
                }
                match fm.get("alloy_primed") {
                  Some(True) => furn.alloy_primed = true
                  Some(False) | None => ()
                  _ => return 0
                }
                furn.state = if furn.burn_left_ms > 0 { Burning } else { Idle }
              }
              _ => return 0
            }
          _ => return 0
        }
      }
    None => ()
    _ => return 0
  }

  // Restore entities with strict coordinate validation (`P0-1`)
  match root.get("entities") {
    Some(Array(list)) =>
      for entry in list {
        match entry {
          Array(arr) if arr.length() >= 5 =>
            match arr[0] {
              String(kstr) =>
                match @entities.MobKind::from_key(kstr) {
                  Some(kind) => {
                    let mx = match json_finite_double(arr[1]) {
                      Some(v) => v
                      None => return 0
                    }
                    let my = match json_finite_double(arr[2]) {
                      Some(v) => v
                      None => return 0
                    }
                    let mz = match json_finite_double(arr[3]) {
                      Some(v) => v
                      None => return 0
                    }
                    if !is_valid_save_coord(mx, my, mz) {
                      return 0
                    }
                    // Enforce Moonstone Shrine sanctuary exclusion on save restore (`Audit3 P0-3`):
                    // instead of rejecting legacy saves containing a hostile inside the shrine,
                    // safely expel the hostile to the outer sanctuary perimeter on valid terrain.
                    let mut final_mx = mx
                    let mut final_my = my
                    let mut final_mz = mz
                    if kind.is_hostile() && @entities.is_in_shrine_sanctuary(mx, mz) {
                      let dx = mx - @entities.SHRINE_CENTER_X
                      let dz = mz - @entities.SHRINE_CENTER_Z
                      let dist = (dx * dx + dz * dz).sqrt()
                      let (ux, uz) = if dist > 0.001 {
                        (dx / dist, dz / dist)
                      } else {
                        (1.0, 0.0)
                      }
                      let expel_r = @entities.SHRINE_SANCTUARY_RADIUS + 2.5
                      let raw_rx = @entities.SHRINE_CENTER_X + ux * expel_r
                      let raw_rz = @entities.SHRINE_CENTER_Z + uz * expel_r
                      let max_w = (@world.WORLD_W - 2).to_double()
                      let max_d = (@world.WORLD_D - 2).to_double()
                      final_mx = if raw_rx < 2.0 {
                        2.0
                      } else if raw_rx > max_w {
                        max_w
                      } else {
                        raw_rx
                      }
                      final_mz = if raw_rz < 2.0 {
                        2.0
                      } else if raw_rz > max_d {
                        max_d
                      } else {
                        raw_rz
                      }
                      if @entities.is_in_shrine_sanctuary(final_mx, final_mz) {
                        final_mx = @entities.SHRINE_CENTER_X + expel_r
                        final_mz = @entities.SHRINE_CENTER_Z
                      }
                      let gx = @math.floor(final_mx).to_int()
                      let gz = @math.floor(final_mz).to_int()
                      final_my = st.world.spawn_height(gx, gz).to_double() + 1.0
                    }
                    let hp = match json_exact_int(arr[4]) {
                      Some(h) if h >= 1 && h <= kind.max_health() => h
                      _ => return 0
                    }
                    let small = arr.length() >= 6 &&
                      (match arr[5] { True => true; _ => false })
                    let _ = st.entities.spawn_mob(
                      kind,
                      final_mx,
                      final_my,
                      final_mz,
                      health=hp,
                      is_small=small,
                    )
                  }
                  None => return 0
                }
              _ => return 0
            }
          _ => return 0
        }
      }
    None => ()
    _ => return 0
  }

  // Restore dropped items (`P0-2`, `P1-1`; backwards-compatible when omitted)
  match root.get("dropped_items") {
    Some(Array(list)) =>
      for entry in list {
        match entry {
          Array(arr) if arr.length() >= 6 && arr.length() <= 8 => {
            let slot = match decode_validated_stack(arr[0], arr[1], Some(arr[2])) {
              Some(s) => s
              None => return 0
            }
            let ix = match json_finite_double(arr[3]) {
              Some(v) => v
              None => return 0
            }
            let iy = match json_finite_double(arr[4]) {
              Some(v) => v
              None => return 0
            }
            let iz = match json_finite_double(arr[5]) {
              Some(v) => v
              None => return 0
            }
            if !is_valid_save_coord(ix, iy, iz) {
              return 0
            }
            let age_ms = if arr.length() >= 7 {
              match json_exact_int(arr[6]) {
                Some(a) if a >= 0 && a < @entities.ITEM_DESPAWN_MS => a
                _ => return 0
              }
            } else {
              0
            }
            let pickup_delay_ms = if arr.length() == 8 {
              match json_exact_int(arr[7]) {
                Some(ms) if ms >= 0 && ms <= @entities.MANUAL_DROP_PICKUP_DELAY_MS => ms
                _ => return 0
              }
            } else {
              0
            }
            match slot {
              Stack(it, cnt, dur) => {
                if st.entities.restore_item(
                  it, cnt, dur, ix, iy, iz, age_ms, pickup_delay_ms~,
                ) < 0 {
                  return 0
                }
              }
              Empty => return 0
            }
          }
          _ => return 0
        }
      }
    None => ()
    _ => return 0
  }

  // Restore falling blocks (`P0-2`; backwards-compatible when omitted)
  match root.get("falling_blocks") {
    Some(Array(list)) =>
      for entry in list {
        match entry {
          Array(arr) if arr.length() == 5 || arr.length() == 6 => {
            let bid = match json_exact_int(arr[0]) {
              Some(b) if @world.block_is_gravity(b) => b
              _ => return 0
            }
            let meta = match json_exact_int(arr[1]) {
              Some(m) if m >= 0 && m <= 255 => m
              _ => return 0
            }
            let fx = match json_exact_int(arr[2]) {
              Some(v) if v >= 0 && v < @world.WORLD_W => v
              _ => return 0
            }
            let fy = match json_exact_int(arr[3]) {
              Some(v) if v >= 0 && v < @world.WORLD_H => v
              _ => return 0
            }
            let fz = match json_exact_int(arr[4]) {
              Some(v) if v >= 0 && v < @world.WORLD_D => v
              _ => return 0
            }
            let acc = if arr.length() == 6 {
              match json_exact_int(arr[5]) {
                Some(a) if a >= 0 && a < 50 => a
                _ => return 0
              }
            } else {
              0
            }
            if !st.entities.restore_falling_block(bid, meta, fx, fy, fz, acc) {
              return 0
            }
          }
          _ => return 0
        }
      }
    None => ()
    _ => return 0
  }

  engine_state.val = Some(st)
  let h = st.world.world_hash()
  let low = (h & 0xFFFFFFFFUL).to_int()
  if low == 0 { 1 } else { low }
}
