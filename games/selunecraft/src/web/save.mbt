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
    acc = acc * 10UL + (ch - 48).to_uint64()
  }
  Some(acc)
}

///|
fn json_num_int(j : Json, fallback : Int) -> Int {
  match j {
    Number(n, ..) => n.to_int()
    _ => fallback
  }
}

///|
fn json_num_double(j : Json, fallback : Double) -> Double {
  match j {
    Number(n, ..) => n
    _ => fallback
  }
}

///|
fn parse_slot_3(j : Json) -> @survival.Slot {
  match j {
    Array(arr) if arr.length() >= 2 =>
      match arr[0] {
        String(key) =>
          match @survival.ItemId::from_key(key) {
            Some(it) => {
              let cnt = json_num_int(arr[1], 1)
              let dur = if arr.length() >= 3 {
                json_num_int(arr[2], it.max_durability())
              } else {
                it.max_durability()
              }
              if cnt > 0 { Stack(it, cnt, dur) } else { Empty }
            }
            None => Empty
          }
        _ => Empty
      }
    _ => Empty
  }
}

///|
fn parse_pos_3(j : Json) -> @survival.BlockPos? {
  match j {
    Array(arr) if arr.length() >= 3 =>
      Some({
        x: json_num_int(arr[0], 0),
        y: json_num_int(arr[1], 0),
        z: json_num_int(arr[2], 0),
      })
    _ => None
  }
}

///|
/// v2 export 21: Load a `selunecraft-save/2` JSON string (`SC2-014`).
/// Rejects any save whose `schema != "selunecraft-save/2"` (returns `0`).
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
    Some(Number(n, ..)) => n.to_int64().reinterpret_as_uint64()
    _ => return 0
  }
  let mode = match root.get("mode") {
    Some(String(ms)) =>
      match @survival.GameMode::from_name(ms) {
        Some(gm) => gm
        None => return 0
      }
    _ => @survival.Survival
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
  for i in 0..<@entities.MAX_MOBS {
    st.entities.mobs[i] = None
  }
  st.entities.mob_count = 0
  // Clear starter creative hotbar before loading saved inventory
  for i in 0..<@survival.INVENTORY_SLOTS {
    st.inv.slots[i] = Empty
  }

  // Apply voxel_delta
  match root.get("voxel_delta") {
    Some(Array(deltas)) =>
      for entry in deltas {
        match entry {
          Array(triple) if triple.length() >= 3 => {
            let vidx = json_num_int(triple[0], -1)
            let bid = json_num_int(triple[1], -1)
            let meta = json_num_int(triple[2], 0)
            let _ = st.world.apply_saved_voxel(vidx, bid, meta)
          }
          _ => ()
        }
      }
    _ => ()
  }
  st.world.recompute_all_light()
  st.world.mark_all_dirty()

  // Restore sky
  match root.get("tod") {
    Some(j) => st.sky.tod = wrap_tod(json_num_double(j, DEFAULT_TOD))
    None => ()
  }
  match root.get("lunar_phase") {
    Some(j) => {
      let lp = json_num_int(j, 0)
      st.sky.lunar_phase = ((lp % 8) + 8) % 8
    }
    None => ()
  }

  // Restore player & vitals
  match root.get("player") {
    Some(Object(pm)) => {
      match pm.get("x") { Some(j) => st.player.x = safe_finite(json_num_double(j, st.player.x)); None => () }
      match pm.get("y") { Some(j) => st.player.y = safe_finite(json_num_double(j, st.player.y)); None => () }
      match pm.get("z") { Some(j) => st.player.z = safe_finite(json_num_double(j, st.player.z)); None => () }
      match pm.get("yaw") { Some(j) => st.player.yaw = safe_finite(json_num_double(j, 0.0)); None => () }
      match pm.get("pitch") { Some(j) => st.player.pitch = clamp_d(json_num_double(j, 0.0), -MAX_PITCH, MAX_PITCH); None => () }
      match pm.get("health") { Some(j) => st.vitals.health = @kernel.clamp_vital(json_num_int(j, 20)); None => () }
      match pm.get("hunger") { Some(j) => st.vitals.hunger = @kernel.clamp_vital(json_num_int(j, 20)); None => () }
      match pm.get("oxygen") {
        Some(j) => {
          let ox = json_num_int(j, 10)
          st.vitals.oxygen = if ox < 0 { 0 } else if ox > 10 { 10 } else { ox }
        }
        None => ()
      }
      st.vitals.dead = st.vitals.health <= 0
    }
    _ => ()
  }

  // Restore inventory
  match root.get("inventory") {
    Some(Array(slots)) =>
      for entry in slots {
        match entry {
          Array(arr) if arr.length() >= 3 => {
            let idx = json_num_int(arr[0], -1)
            if idx >= 0 && idx < @survival.INVENTORY_SLOTS {
              match arr[1] {
                String(key) =>
                  match @survival.ItemId::from_key(key) {
                    Some(it) => {
                      let cnt = json_num_int(arr[2], 1)
                      let dur = if arr.length() >= 4 {
                        json_num_int(arr[3], it.max_durability())
                      } else {
                        it.max_durability()
                      }
                      if cnt > 0 {
                        st.inv.slots[idx] = Stack(it, cnt, dur)
                      }
                    }
                    None => ()
                  }
                _ => ()
              }
            }
          }
          _ => ()
        }
      }
    _ => ()
  }

  // Restore containers
  match root.get("containers") {
    Some(Array(list)) =>
      for entry in list {
        match entry {
          Array(pair) if pair.length() >= 2 =>
            match parse_pos_3(pair[0]) {
              Some(pos) => {
                let cont = st.chests.get_or_create(pos)
                match pair[1] {
                  Array(cslots) =>
                    for se in cslots {
                      match se {
                        Array(arr) if arr.length() >= 3 => {
                          let idx = json_num_int(arr[0], -1)
                          if idx >= 0 && idx < @survival.CHEST_SLOTS {
                            match arr[1] {
                              String(key) =>
                                match @survival.ItemId::from_key(key) {
                                  Some(it) => {
                                    let cnt = json_num_int(arr[2], 1)
                                    let dur = if arr.length() >= 4 {
                                      json_num_int(arr[3], it.max_durability())
                                    } else {
                                      it.max_durability()
                                    }
                                    if cnt > 0 {
                                      cont.slots[idx] = Stack(it, cnt, dur)
                                    }
                                  }
                                  None => ()
                                }
                              _ => ()
                            }
                          }
                        }
                        _ => ()
                      }
                    }
                  _ => ()
                }
              }
              None => ()
            }
          _ => ()
        }
      }
    _ => ()
  }

  // Restore furnaces
  match root.get("furnaces") {
    Some(Array(list)) =>
      for entry in list {
        match entry {
          Array(pair) if pair.length() >= 2 =>
            match (parse_pos_3(pair[0]), pair[1]) {
              (Some(pos), Object(fm)) => {
                let furn = st.furnaces.get_or_create(pos)
                match fm.get("input") { Some(j) => furn.input = parse_slot_3(j); None => () }
                match fm.get("fuel") { Some(j) => furn.fuel = parse_slot_3(j); None => () }
                match fm.get("output") { Some(j) => furn.output = parse_slot_3(j); None => () }
                match fm.get("burn_left_ms") {
                  Some(j) => {
                    let b = json_num_int(j, 0)
                    furn.burn_left_ms = if b < 0 { 0 } else if b > 80000 { 80000 } else { b }
                  }
                  None => ()
                }
                match fm.get("progress_ms") {
                  Some(j) => {
                    let pr = json_num_int(j, 0)
                    furn.progress_ms = if pr < 0 { 0 } else if pr >= 10000 { 9999 } else { pr }
                  }
                  None => ()
                }
                match fm.get("alloy_primed") {
                  Some(True) => furn.alloy_primed = true
                  _ => ()
                }
                furn.state = if furn.burn_left_ms > 0 { Burning } else { Idle }
              }
              _ => ()
            }
          _ => ()
        }
      }
    _ => ()
  }

  // Restore entities
  match root.get("entities") {
    Some(Array(list)) =>
      for entry in list {
        match entry {
          Array(arr) if arr.length() >= 5 =>
            match arr[0] {
              String(kstr) =>
                match @entities.MobKind::from_key(kstr) {
                  Some(kind) => {
                    let mx = safe_finite(json_num_double(arr[1], 56.5))
                    let my = safe_finite(json_num_double(arr[2], 20.0))
                    let mz = safe_finite(json_num_double(arr[3], 56.5))
                    let hp = json_num_int(arr[4], kind.max_health())
                    let small = arr.length() >= 6 &&
                      (match arr[5] { True => true; _ => false })
                    let _ = st.entities.spawn_mob(
                      kind,
                      mx,
                      my,
                      mz,
                      health=hp,
                      is_small=small,
                    )
                  }
                  None => ()
                }
              _ => ()
            }
          _ => ()
        }
      }
    _ => ()
  }

  engine_state.val = Some(st)
  let h = st.world.world_hash()
  let low = (h & 0xFFFFFFFFUL).to_int()
  if low == 0 { 1 } else { low }
}
