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
  idx : Int32,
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
/// Serializes `st` as compact `selunecraft-save/2` JSON.
/// When `include_voxel_delta` is `false`, emits `"voxel_delta":[]` so IndexedDB
/// commits store voxel data strictly as binary `BytesVal` chunks without JSON duplication.
fn serialize_engine_state_json(
  st : EngineState,
  include_voxel_delta : Bool,
) -> String {
  let w = st.world
  let p = st.player
  let v = st.vitals

  let buf = StringBuilder(capacity=4096)
  buf.write_string("{\"schema\":\"")
  buf.write_string(SAVE_SCHEMA)
  buf.write_string("\",\"world_id\":")
  write_json_str(buf, st.world_id)
  buf.write_string(",\"world_name\":")
  write_json_str(buf, st.world_name)
  buf.write_string(",\"save_rev\":")
  buf.write_string(st.save_rev.to_string())
  buf.write_string(",\"seed\":\"")
  buf.write_string(w.seed.to_string())
  buf.write_string("\",\"mode\":")
  write_json_str(buf, st.mode.to_name())
  buf.write_string(",\"tod\":")
  buf.write_string(safe_finite(st.sky.tod).to_string())
  buf.write_string(",\"lunar_phase\":")
  buf.write_string(st.sky.lunar_phase.to_string())
  buf.write_string(",\"day_length_s\":")
  buf.write_string(st.sky.day_length_s.to_string())
  if st.v3_mode_enabled {
    buf.write_string(",\"v3_mode\":true")
  }
  if st.prospector_journey is Some(journey) {
    buf.write_string(",\"prospector_journey\":[")
    buf.write_string(journey.floor_y.to_string())
    buf.write_char(',')
    buf.write_string(journey.stage.save_id().to_string())
    buf.write_char(']')
  }
  if !st.shrine_bearing_enabled {
    buf.write_string(",\"shrine_bearing\":false")
  }
  if st.active_beacon_target != "" && st.active_beacon_target != "shrine" {
    buf.write_string(",\"beacon_target\":")
    write_json_str(buf, st.active_beacon_target)
  }
  if !st.captions_enabled {
    buf.write_string(",\"captions_enabled\":false")
  }
  if st.discoveries_claimed != 0 {
    buf.write_string(",\"discoveries_claimed\":")
    buf.write_string(st.discoveries_claimed.to_string())
  }
  if st.shrine_workshop_restored {
    buf.write_string(",\"shrine_workshop\":true")
  }
  if st.expeditions is Some(ex) {
    buf.write_string(",\"expeditions\":[")
    buf.write_string(ex.observatory.x.to_string())
    buf.write_char(',')
    buf.write_string(ex.observatory.y.to_string())
    buf.write_char(',')
    buf.write_string(ex.observatory.z.to_string())
    buf.write_char(',')
    buf.write_string(ex.lightwell.x.to_string())
    buf.write_char(',')
    buf.write_string(ex.lightwell.y.to_string())
    buf.write_char(',')
    buf.write_string(ex.lightwell.z.to_string())
    buf.write_char(',')
    buf.write_string(ex.prospect_cave.x.to_string())
    buf.write_char(',')
    buf.write_string(ex.prospect_cave.y.to_string())
    buf.write_char(',')
    buf.write_string(ex.prospect_cave.z.to_string())
    buf.write_char(',')
    buf.write_string(ex.prospect_cave.deposit_x.to_string())
    buf.write_char(',')
    buf.write_string(ex.prospect_cave.deposit_y.to_string())
    buf.write_char(',')
    buf.write_string(ex.prospect_cave.deposit_z.to_string())
    buf.write_char(']')
  }
  if !st.outposts.is_empty() {
    buf.write_string(",\"outposts\":[")
    for i in 0..<st.outposts.length() {
      if i > 0 {
        buf.write_char(',')
      }
      let out = st.outposts[i]
      buf.write_char('[')
      write_json_str(buf, out.name)
      buf.write_char(',')
      buf.write_string(out.x.to_string())
      buf.write_char(',')
      buf.write_string(out.y.to_string())
      buf.write_char(',')
      buf.write_string(out.z.to_string())
      buf.write_char(']')
    }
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
        if !first_inv {
          buf.write_char(',')
        }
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
        if !first_cg {
          buf.write_char(',')
        }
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
    if !first_c {
      buf.write_char(',')
    }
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
          if !first_cs {
            buf.write_char(',')
          }
          let _ = write_save_slot_tuple(buf, i, slot)
          first_cs = false
        }
      }
    }
    buf.write_string("]]")
  }
  buf.write_char(']')

  // Optional v3 chests (64-bit coordinates; omitted in v2 saves for backwards compatibility)
  if !st.v3_chests.is_empty() {
    buf.write_string(",\"v3_chests\":[")
    let mut first_vc = true
    for entry in st.v3_chests {
      let (pos, cont) = entry
      if !first_vc {
        buf.write_char(',')
      }
      first_vc = false
      buf.write_string("{\"bx\":\"")
      buf.write_string(pos.x.to_string())
      buf.write_string("\",\"by\":")
      buf.write_string(pos.y.to_string())
      buf.write_string(",\"bz\":\"")
      buf.write_string(pos.z.to_string())
      buf.write_string("\",\"slots\":[")
      let mut first_vcs = true
      for i in 0..<@survival.CHEST_SLOTS {
        match cont.slots[i] {
          Empty => ()
          slot => {
            if !first_vcs {
              buf.write_char(',')
            }
            let _ = write_save_slot_tuple(buf, i, slot)
            first_vcs = false
          }
        }
      }
      buf.write_string("]}")
    }
    buf.write_char(']')
  }

  // Furnaces: [[[x, y, z], {input, fuel, output, burn_left_ms, progress_ms, alloy_primed}]]
  buf.write_string(",\"furnaces\":[")
  let mut first_f = true
  for entry in st.furnaces.furnaces {
    let (pos, furn) = entry
    if !first_f {
      buf.write_char(',')
    }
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
        if !first_e {
          buf.write_char(',')
        }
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
        if !first_di {
          buf.write_char(',')
        }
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

  // Pending mob loot queue (`SCG-003`; omitted when empty to keep unedited saves compact)
  if !st.entities.pending_loot.is_empty() {
    buf.write_string(",\"pending_loot\":[")
    for i in 0..<st.entities.pending_loot.length() {
      if i > 0 {
        buf.write_char(',')
      }
      let pl = st.entities.pending_loot[i]
      buf.write_char('[')
      write_json_str(buf, pl.item.to_key())
      buf.write_char(',')
      buf.write_string(pl.count.to_string())
      buf.write_char(',')
      buf.write_string(pl.durability.to_string())
      buf.write_char(',')
      write_json_num3(buf, pl.x)
      buf.write_char(',')
      write_json_num3(buf, pl.y)
      buf.write_char(',')
      write_json_num3(buf, pl.z)
      buf.write_char(']')
    }
    buf.write_char(']')
  }

  // Falling gravity blocks (`P0-2`): [[block_id, meta, x, y, z, tick_acc_ms]]
  buf.write_string(",\"falling_blocks\":[")
  let mut first_fb = true
  for i in 0..<@entities.MAX_FALLING_BLOCKS {
    match st.entities.falling[i] {
      None => ()
      Some(fb) => {
        if !first_fb {
          buf.write_char(',')
        }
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

  // Sorted voxel_delta: [[index, id, meta], ...] in strictly ascending index order (`SC2-014`).
  // Iterating (y, cz, lz, cx, lx) visits voxels in exact ascending `(y * WORLD_D + z) * WORLD_W + x` order
  // while indexing chunk FixedArrays directly without world bounds/division lookups.
  // When v3 edits exist in `st.v3_edit_overlay`, merge in-bounds v3 edits into `voxel_delta`
  // so `mc_save()` / `F8c` dirty-edit verification observes v3 block breaks & placements cleanly.
  let v3_overlay_by_vidx : Map[Int32, Int32] = Map([])
  if include_voxel_delta && !st.v3_edit_overlay.is_empty() {
    for skey, edits in st.v3_edit_overlay {
      if skey.cx >= 0 &&
        skey.cx < @world.WORLD_CHUNKS_X &&
        skey.cz >= 0 &&
        skey.cz < @world.WORLD_CHUNKS_Z {
        for local_idx, packed in edits {
          let by = (local_idx >> 8) & 0x7F
          let lz = (local_idx >> 4) & 0xF
          let lx = local_idx & 0xF
          if by >= 0 && by < @world.WORLD_H {
            let bx = (skey.cx << 4) + lx
            let bz = (skey.cz << 4) + lz
            let vidx = (by * @world.WORLD_D + bz) * @world.WORLD_W + bx
            v3_overlay_by_vidx[vidx] = packed
          }
        }
      }
    }
  }
  let has_v3_overlay_delta = !v3_overlay_by_vidx.is_empty()
  buf.write_string(",\"voxel_delta\":[")
  if include_voxel_delta {
    let base = get_base_world_readonly(w.seed)
    let mut first_d = true
    let cur_chunks = w.chunks
    let base_chunks = base.chunks
    for y = 0; y < @world.WORLD_H; y = y + 1 {
      let y_off = y << 8
      let y_vbase = y * @world.WORLD_D * @world.WORLD_W
      for cz = 0; cz < @world.WORLD_CHUNKS_Z; cz = cz + 1 {
        let cz_row = cz * @world.WORLD_CHUNKS_X
        let z_base = cz << 4
        for lz = 0; lz < @world.CHUNK_D; lz = lz + 1 {
          let yz_off = y_off | (lz << 4)
          let row_vbase = y_vbase + (z_base + lz) * @world.WORLD_W
          for cx = 0; cx < @world.WORLD_CHUNKS_X; cx = cx + 1 {
            let cidx = cz_row + cx
            let cb = cur_chunks[cidx].blocks
            let cm = cur_chunks[cidx].meta
            let bb = base_chunks[cidx].blocks
            let bm = base_chunks[cidx].meta
            let x_vbase = row_vbase + (cx << 4)
            for lx = 0; lx < @world.CHUNK_W; lx = lx + 1 {
              let vidx = x_vbase + lx
              let overlay_hit = if has_v3_overlay_delta {
                v3_overlay_by_vidx.get(vidx)
              } else {
                None
              }
              match overlay_hit {
                Some(packed) => {
                  if !first_d {
                    buf.write_char(',')
                  }
                  first_d = false
                  buf.write_char('[')
                  write_nonneg_int(buf, vidx)
                  buf.write_char(',')
                  write_nonneg_int(buf, packed & 0xFF)
                  buf.write_char(',')
                  write_nonneg_int(buf, (packed >> 8) & 0xFF)
                  buf.write_char(']')
                }
                None => {
                  let lidx = yz_off | lx
                  let cur_b = cb[lidx]
                  let cur_m = cm[lidx]
                  if cur_b != bb[lidx] || cur_m != bm[lidx] {
                    if !first_d {
                      buf.write_char(',')
                    }
                    first_d = false
                    buf.write_char('[')
                    write_nonneg_int(buf, vidx)
                    buf.write_char(',')
                    write_nonneg_int(buf, cur_b.to_int())
                    buf.write_char(',')
                    write_nonneg_int(buf, cur_m.to_int())
                    buf.write_char(']')
                  }
                }
              }
            }
          }
        }
      }
    }
  }
  buf.write_char(']')
  if !st.v3_edit_overlay.is_empty() {
    let overlay_rows : Array[(Int32, Int32, Int32, Int32)] = []
    for skey, edits in st.v3_edit_overlay {
      for local_idx, packed in edits {
        overlay_rows.push((skey.cx, skey.cz, local_idx, packed))
      }
    }
    overlay_rows.sort_by(fn(a, b) {
      if a.0 != b.0 {
        a.0.compare(b.0)
      } else if a.1 != b.1 {
        a.1.compare(b.1)
      } else {
        a.2.compare(b.2)
      }
    })
    buf.write_string(",\"v3_edit_overlay\":[")
    for i = 0; i < overlay_rows.length(); i = i + 1 {
      if i > 0 {
        buf.write_char(',')
      }
      let (ocx, ocz, lidx, packed) = overlay_rows[i]
      buf.write_char('[')
      buf.write_string(ocx.to_string())
      buf.write_char(',')
      buf.write_string(ocz.to_string())
      buf.write_char(',')
      write_nonneg_int(buf, lidx)
      buf.write_char(',')
      write_nonneg_int(buf, packed & 0xFF)
      buf.write_char(',')
      write_nonneg_int(buf, (packed >> 8) & 0xFF)
      buf.write_char(']')
    }
    buf.write_char(']')
  }
  buf.write_char('}')
  buf.to_string()
}

///|
/// v2 export 20: Serialize full world state as compact JSON `selunecraft-save/2` (`SC2-014`).
#export_name("mc_save")
pub fn mc_save() -> String {
  serialize_engine_state_json(get_or_init_state(), true)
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
fn json_exact_int(j : Json) -> Int32? {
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
const SAVE_V3_MAX_ABS_XZ : Double = 1000000000000.0

///|
const SAVE_V3_MIN_Y : Double = -64.0

///|
const SAVE_V3_MAX_Y : Double = 512.0

///|
fn parse_i64_decimal(s : String) -> Int64? {
  let len = s.length()
  if len == 0 {
    return None
  }
  let mut neg = false
  let mut start = 0
  if s[0].to_int() == 45 { // '-'
    neg = true
    start = 1
    if len == 1 {
      return None
    }
  }
  let mut acc : UInt64 = 0UL
  for i = start; i < len; i = i + 1 {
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
  if neg {
    if acc > 9223372036854775808UL {
      None
    } else if acc == 9223372036854775808UL {
      Some(-9223372036854775808L)
    } else {
      Some(-acc.reinterpret_as_int64())
    }
  } else if acc > 9223372036854775807UL {
    None
  } else {
    Some(acc.reinterpret_as_int64())
  }
}

///|
fn json_exact_i64(j : Json) -> Int64? {
  match j {
    String(s) => parse_i64_decimal(s)
    Number(n, ..) =>
      if n.is_nan() ||
        n.is_inf() ||
        @math.floor(n) != n ||
        n < -9007199254740991.0 ||
        n > 9007199254740991.0 {
        None
      } else {
        Some(n.to_int64())
      }
    _ => None
  }
}

///|
fn is_valid_save_coord(
  x : Double,
  y : Double,
  z : Double,
  v3_mode? : Bool = false,
) -> Bool {
  if x.is_nan() ||
    x.is_inf() ||
    y.is_nan() ||
    y.is_inf() ||
    z.is_nan() ||
    z.is_inf() {
    return false
  }
  if v3_mode {
    x >= -SAVE_V3_MAX_ABS_XZ &&
    x <= SAVE_V3_MAX_ABS_XZ &&
    z >= -SAVE_V3_MAX_ABS_XZ &&
    z <= SAVE_V3_MAX_ABS_XZ &&
    y >= SAVE_V3_MIN_Y &&
    y <= SAVE_V3_MAX_Y
  } else {
    x >= SAVE_MIN_XZ &&
    x <= SAVE_MAX_X &&
    z >= SAVE_MIN_XZ &&
    z <= SAVE_MAX_Z &&
    y >= SAVE_MIN_Y &&
    y <= SAVE_MAX_Y
  }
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
            if d == 0 {
              0
            } else {
              return None
            }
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
      match
        (json_exact_int(arr[0]), json_exact_int(arr[1]), json_exact_int(arr[2])) {
        (Some(x), Some(y), Some(z)) => Some({ x, y, z, })
        _ => None
      }
    _ => None
  }
}

///|
fn maybe_schedule_dynamic_voxel(
  w : @world.World,
  x : Int32,
  y : Int32,
  z : Int32,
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
  applied_vidxs : Array[Int32],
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
/// Pure non-mutating decoder & strict validator for `selunecraft-save/2` JSON
/// with optional binary voxel chunks (`SC2-014`, `SCJ-002`, `SCJ-003`, `SCJ-008`).
/// Returns `None` on any schema, bounds, stack, container, entity, or chunk error
/// without touching live `engine_state`.
fn decode_engine_state_internal(
  save : String,
  binary_chunks : Array[WorldChunkRecord]?,
) -> EngineState? {
  let parsed = @json.parse(save) catch { _ => return None }
  let root = match parsed {
    Object(m) => m
    _ => return None
  }
  // Strictly enforce schema == "selunecraft-save/2"
  match root.get("schema") {
    Some(String(s)) if s == SAVE_SCHEMA => ()
    _ => return None
  }
  let seed = match root.get("seed") {
    Some(String(s)) =>
      match parse_u64_decimal(s) {
        Some(v) => v
        None => return None
      }
    Some(Number(n, ..)) => {
      if n.is_nan() ||
        n.is_inf() ||
        @math.floor(n) != n ||
        n < 0.0 ||
        n > 9007199254740991.0 {
        return None
      }
      n.to_int64().reinterpret_as_uint64()
    }
    _ => return None
  }
  let mode = match root.get("mode") {
    Some(String(ms)) =>
      match @survival.GameMode::from_name(ms) {
        Some(gm) => gm
        None => return None
      }
    None => @survival.Survival
    _ => return None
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
  match root.get("world_id") {
    Some(String(wid)) if wid.length() > 0 => st.world_id = wid
    None => st.world_id = "legacy-" + seed.to_string()
    _ => return None
  }
  match root.get("world_name") {
    Some(String(wname)) if wname.length() > 0 => st.world_name = wname
    None => st.world_name = "Legacy World (" + seed.to_string() + ")"
    _ => return None
  }
  match root.get("save_rev") {
    Some(j) =>
      match json_exact_int(j) {
        Some(r) if r >= 0 => st.save_rev = r
        _ => return None
      }
    None => st.save_rev = 0
  }
  match root.get("prospector_journey") {
    Some(value) if mode == Survival =>
      match decode_prospector_journey(value) {
        Some(journey) => st.prospector_journey = Some(journey)
        None => return None
      }
    Some(_) => return None
    None => ()
  }
  match root.get("shrine_bearing") {
    Some(True) | None => st.shrine_bearing_enabled = true
    Some(False) => st.shrine_bearing_enabled = false
    _ => return None
  }
  match root.get("beacon_target") {
    Some(String(bt)) => st.active_beacon_target = bt
    None => st.active_beacon_target = "shrine"
    _ => return None
  }
  match root.get("captions_enabled") {
    Some(True) | None => st.captions_enabled = true
    Some(False) => st.captions_enabled = false
    _ => return None
  }
  match root.get("discoveries_claimed") {
    Some(j) =>
      match json_exact_int(j) {
        Some(m) if m >= 0 && m <= 255 => st.discoveries_claimed = m
        _ => return None
      }
    None => st.discoveries_claimed = 0
  }
  match root.get("shrine_workshop") {
    Some(True) => st.shrine_workshop_restored = true
    Some(False) | None => st.shrine_workshop_restored = false
    _ => return None
  }
  match root.get("expeditions") {
    Some(Array(arr)) if arr.length() == 12 => {
      let vals : Array[Int32] = []
      for j in arr {
        match json_exact_int(j) {
          Some(v) => vals.push(v)
          None => return None
        }
      }
      st.expeditions = Some({
        observatory: {
          kind: "observatory",
          name: "Highland Observatory",
          x: vals[0],
          y: vals[1],
          z: vals[2],
          deposit_x: vals[0],
          deposit_y: vals[1],
          deposit_z: vals[2] - 2,
        },
        lightwell: {
          kind: "lightwell",
          name: "Canyon Lightwell",
          x: vals[3],
          y: vals[4],
          z: vals[5],
          deposit_x: vals[3],
          deposit_y: vals[4],
          deposit_z: vals[5] + 2,
        },
        prospect_cave: {
          kind: "prospect_cave",
          name: "Marked Prospect Cave",
          x: vals[6],
          y: vals[7],
          z: vals[8],
          deposit_x: vals[9],
          deposit_y: vals[10],
          deposit_z: vals[11],
        },
      })
    }
    None => ()
    _ => return None
  }
  match root.get("outposts") {
    Some(Array(list)) =>
      for entry in list {
        match entry {
          Array(arr) if arr.length() == 4 =>
            match
              (
                arr[0],
                json_exact_int(arr[1]),
                json_exact_int(arr[2]),
                json_exact_int(arr[3]),
              ) {
              (String(oname), Some(ox), Some(oy), Some(oz)) if oname.length() >
                0 &&
                ox >= 0 &&
                ox < @world.WORLD_W &&
                oy >= 1 &&
                oy < @world.WORLD_H &&
                oz >= 0 &&
                oz < @world.WORLD_D =>
                st.outposts.push({ name: oname, x: ox, y: oy, z: oz, })
              _ => return None
            }
          _ => return None
        }
      }
    None => ()
    _ => return None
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
  let applied_vidxs : Array[Int32] = []
  match root.get("voxel_delta") {
    Some(Array(deltas)) =>
      for entry in deltas {
        match entry {
          Array(triple) if triple.length() >= 3 => {
            let vidx = match json_exact_int(triple[0]) {
              Some(v) => v
              None => return None
            }
            let bid = match json_exact_int(triple[1]) {
              Some(v) => v
              None => return None
            }
            let meta = match json_exact_int(triple[2]) {
              Some(v) if v >= 0 && v <= 255 => v
              _ => return None
            }
            if !st.world.apply_saved_voxel(vidx, bid, meta) {
              return None
            }
            applied_vidxs.push(vidx)
          }
          _ => return None
        }
      }
    None => ()
    _ => return None
  }
  match root.get("v3_edit_overlay") {
    Some(Array(rows)) =>
      for row in rows {
        match row {
          Array(vals) if vals.length() >= 5 => {
            let ocx = match json_exact_int(vals[0]) {
              Some(v) => v
              None => return None
            }
            let ocz = match json_exact_int(vals[1]) {
              Some(v) => v
              None => return None
            }
            let lidx = match json_exact_int(vals[2]) {
              Some(v) if v >= 0 && v < @world.CHUNK_VOXEL_COUNT => v
              _ => return None
            }
            let bid = match json_exact_int(vals[3]) {
              Some(v) if v >= 0 && v <= @world.MAX_BLOCK_ID => v
              _ => return None
            }
            let meta = match json_exact_int(vals[4]) {
              Some(v) if v >= 0 && v <= 255 => v
              _ => return None
            }
            let skey : StreamChunkKey = { cx: ocx, cz: ocz }
            let packed = (bid & 0xFF) | ((meta & 0xFF) << 8)
            match st.v3_edit_overlay.get(skey) {
              Some(edits) => edits[lidx] = packed
              None => {
                let edits : Map[Int32, Int32] = Map([])
                edits[lidx] = packed
                st.v3_edit_overlay[skey] = edits
              }
            }
          }
          _ => return None
        }
      }
    None => ()
    _ => return None
  }
  let mut applied_binary_chunks = false
  match binary_chunks {
    None => ()
    Some(chunks) => {
      let base = get_base_world_readonly(seed)
      if !apply_binary_chunks_to_world(st, base, chunks, applied_vidxs) {
        return None
      }
      applied_binary_chunks = !chunks.is_empty()
    }
  }
  if !applied_vidxs.is_empty() || applied_binary_chunks {
    st.world.recompute_all_light()
  }
  st.world.mark_all_dirty()
  schedule_loaded_voxel_updates(st.world, applied_vidxs)

  // Restore sky
  match root.get("tod") {
    Some(j) =>
      match json_finite_double(j) {
        Some(v) => st.sky.tod = wrap_tod(v)
        None => return None
      }
    None => ()
  }
  match root.get("lunar_phase") {
    Some(j) =>
      match json_exact_int(j) {
        Some(lp) => st.sky.lunar_phase = (lp % 8 + 8) % 8
        None => return None
      }
    None => ()
  }
  let (loaded_day_len, day_len_err) = load_day_length(Json::object(root))
  let _ = st.sky.set_day_length(loaded_day_len)
  match day_len_err {
    Some(err) => {
      st.last_day_length_error = err
      st.set_hud_message(err)
    }
    None => st.last_day_length_error = ""
  }

  // Restore optional v3_mode flag (backwards-compatible when omitted)
  let v3_mode = match root.get("v3_mode") {
    Some(True) => true
    Some(False) | None => false
    _ => return None
  }
  st.v3_mode_enabled = v3_mode

  // Restore & validate player & vitals (`P0-1`)
  match root.get("player") {
    Some(Object(pm)) => {
      let px = match pm.get("x") {
        Some(j) =>
          match json_finite_double(j) {
            Some(v) => v
            None => return None
          }
        None => st.player.x
      }
      let py = match pm.get("y") {
        Some(j) =>
          match json_finite_double(j) {
            Some(v) => v
            None => return None
          }
        None => st.player.y
      }
      let pz = match pm.get("z") {
        Some(j) =>
          match json_finite_double(j) {
            Some(v) => v
            None => return None
          }
        None => st.player.z
      }
      if !is_valid_save_coord(px, py, pz, v3_mode=v3_mode) {
        return None
      }
      st.player.x = px
      st.player.y = py
      st.player.z = pz
      match pm.get("yaw") {
        Some(j) =>
          match json_finite_double(j) {
            Some(v) => st.player.yaw = v
            None => return None
          }
        None => ()
      }
      match pm.get("pitch") {
        Some(j) =>
          match json_finite_double(j) {
            Some(v) => st.player.pitch = clamp_d(v, -MAX_PITCH, MAX_PITCH)
            None => return None
          }
        None => ()
      }
      match pm.get("health") {
        Some(j) =>
          match json_exact_int(j) {
            Some(h) => st.vitals.health = @kernel.clamp_vital(h)
            None => return None
          }
        None => ()
      }
      match pm.get("hunger") {
        Some(j) =>
          match json_exact_int(j) {
            Some(h) => st.vitals.hunger = @kernel.clamp_vital(h)
            None => return None
          }
        None => ()
      }
      match pm.get("oxygen") {
        Some(j) =>
          match json_exact_int(j) {
            Some(ox) =>
              st.vitals.oxygen = if ox < 0 {
                0
              } else if ox > 10 {
                10
              } else {
                ox
              }
            None => return None
          }
        None => ()
      }
      st.vitals.dead = st.vitals.health <= 0
    }
    None => ()
    _ => return None
  }

  // Restore inventory with strict stack validation (`P1-1`)
  match root.get("inventory") {
    Some(Array(slots)) =>
      for entry in slots {
        match entry {
          Array(arr) if arr.length() == 3 || arr.length() == 4 => {
            let idx = match json_exact_int(arr[0]) {
              Some(i) if i >= 0 && i < @survival.INVENTORY_SLOTS => i
              _ => return None
            }
            let dur_j : Json? = if arr.length() == 4 {
              Some(arr[3])
            } else {
              None
            }
            match decode_validated_stack(arr[1], arr[2], dur_j) {
              Some(slot) => st.inv.slots[idx] = slot
              None => return None
            }
          }
          _ => return None
        }
      }
    None => ()
    _ => return None
  }

  // Restore cursor (`P0-2`, `P1-1`; backwards-compatible default Empty when omitted)
  match root.get("cursor") {
    Some(j) =>
      match parse_validated_slot_3(j) {
        Some(slot) => st.inv.cursor = slot
        None => return None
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
              _ => return None
            }
            let dur_j : Json? = if arr.length() == 4 {
              Some(arr[3])
            } else {
              None
            }
            match decode_validated_stack(arr[1], arr[2], dur_j) {
              Some(slot) => st.inv.craft_grid[idx] = slot
              None => return None
            }
          }
          _ => return None
        }
      }
    None => ()
    _ => return None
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
                  st.world.get_block(pos.x, pos.y, pos.z) ==
                  @world.BLOCK_FURNACE {
                  return None
                }
                let cont = st.chests.get_or_create(pos)
                for se in cslots {
                  match se {
                    Array(arr) if arr.length() == 3 || arr.length() == 4 => {
                      let idx = match json_exact_int(arr[0]) {
                        Some(i) if i >= 0 && i < @survival.CHEST_SLOTS => i
                        _ => return None
                      }
                      let dur_j : Json? = if arr.length() == 4 {
                        Some(arr[3])
                      } else {
                        None
                      }
                      match decode_validated_stack(arr[1], arr[2], dur_j) {
                        Some(slot) => cont.slots[idx] = slot
                        None => return None
                      }
                    }
                    _ => return None
                  }
                }
              }
              _ => return None
            }
          _ => return None
        }
      }
    None => ()
    _ => return None
  }

  // Restore optional v3_chests (64-bit coordinates; backwards-compatible when omitted)
  match root.get("v3_chests") {
    Some(Array(list)) =>
      for entry in list {
        match entry {
          Object(cm) => {
            let bx = match cm.get("bx") {
              Some(j) =>
                match json_exact_i64(j) {
                  Some(v) => v
                  None => return None
                }
              None => return None
            }
            let by = match cm.get("by") {
              Some(j) =>
                match json_exact_int(j) {
                  Some(v) if v >= 0 && v < @world.CHUNK_H => v
                  _ => return None
                }
              None => return None
            }
            let bz = match cm.get("bz") {
              Some(j) =>
                match json_exact_i64(j) {
                  Some(v) => v
                  None => return None
                }
              None => return None
            }
            let pos : V3BlockPos = { x: bx, y: by, z: bz }
            let cont = @survival.Container::new()
            match cm.get("slots") {
              Some(Array(slots)) =>
                for s_entry in slots {
                  match s_entry {
                    Array(arr) if arr.length() == 3 || arr.length() == 4 => {
                      let idx = match json_exact_int(arr[0]) {
                        Some(v) if v >= 0 && v < @survival.CHEST_SLOTS => v
                        _ => return None
                      }
                      let dur_j : Json? = if arr.length() == 4 {
                        Some(arr[3])
                      } else {
                        None
                      }
                      match decode_validated_stack(arr[1], arr[2], dur_j) {
                        Some(slot) => cont.slots[idx] = slot
                        None => return None
                      }
                    }
                    _ => return None
                  }
                }
              None => ()
              _ => return None
            }
            st.v3_chests[pos] = cont
          }
          _ => return None
        }
      }
    None => ()
    _ => return None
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
                  return None
                }
                let furn = st.furnaces.get_or_create(pos)
                match fm.get("input") {
                  Some(j) =>
                    match parse_validated_slot_3(j) {
                      Some(slot) => furn.input = slot
                      None => return None
                    }
                  None => ()
                }
                match fm.get("fuel") {
                  Some(j) =>
                    match parse_validated_slot_3(j) {
                      Some(slot) => furn.fuel = slot
                      None => return None
                    }
                  None => ()
                }
                match fm.get("output") {
                  Some(j) =>
                    match parse_validated_slot_3(j) {
                      Some(slot) => furn.output = slot
                      None => return None
                    }
                  None => ()
                }
                match fm.get("burn_left_ms") {
                  Some(j) =>
                    match json_exact_int(j) {
                      Some(b) if b >= 0 && b <= 80000 => furn.burn_left_ms = b
                      _ => return None
                    }
                  None => ()
                }
                match fm.get("progress_ms") {
                  Some(j) =>
                    match json_exact_int(j) {
                      Some(pr) if pr >= 0 && pr < 10000 => furn.progress_ms = pr
                      _ => return None
                    }
                  None => ()
                }
                match fm.get("alloy_primed") {
                  Some(True) => furn.alloy_primed = true
                  Some(False) | None => ()
                  _ => return None
                }
                furn.state = if furn.burn_left_ms > 0 { Burning } else { Idle }
              }
              _ => return None
            }
          _ => return None
        }
      }
    None => ()
    _ => return None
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
                      None => return None
                    }
                    let my = match json_finite_double(arr[2]) {
                      Some(v) => v
                      None => return None
                    }
                    let mz = match json_finite_double(arr[3]) {
                      Some(v) => v
                      None => return None
                    }
                    if !is_valid_save_coord(mx, my, mz, v3_mode=v3_mode) {
                      return None
                    }
                    // Enforce Moonstone Shrine sanctuary exclusion on save restore (`Audit3 P0-3`):
                    // instead of rejecting legacy saves containing a hostile inside the shrine,
                    // safely expel the hostile to the outer sanctuary perimeter on valid terrain.
                    let mut final_mx = mx
                    let mut final_my = my
                    let mut final_mz = mz
                    if kind.is_hostile() &&
                      @entities.is_in_shrine_sanctuary(mx, mz) {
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
                      _ => return None
                    }
                    let small = arr.length() >= 6 &&
                      (match arr[5] {
                        True => true
                        _ => false
                      })
                    let _ = st.entities.spawn_mob(
                      kind,
                      final_mx,
                      final_my,
                      final_mz,
                      health=hp,
                      is_small=small,
                    )
                  }
                  None => return None
                }
              _ => return None
            }
          _ => return None
        }
      }
    None => ()
    _ => return None
  }

  // Restore dropped items (`P0-2`, `P1-1`; backwards-compatible when omitted)
  match root.get("dropped_items") {
    Some(Array(list)) =>
      for entry in list {
        match entry {
          Array(arr) if arr.length() >= 6 && arr.length() <= 8 => {
            let slot = match
              decode_validated_stack(arr[0], arr[1], Some(arr[2])) {
              Some(s) => s
              None => return None
            }
            let ix = match json_finite_double(arr[3]) {
              Some(v) => v
              None => return None
            }
            let iy = match json_finite_double(arr[4]) {
              Some(v) => v
              None => return None
            }
            let iz = match json_finite_double(arr[5]) {
              Some(v) => v
              None => return None
            }
            if !is_valid_save_coord(ix, iy, iz, v3_mode=v3_mode) {
              return None
            }
            let age_ms = if arr.length() >= 7 {
              match json_exact_int(arr[6]) {
                Some(a) if a >= 0 && a < @entities.ITEM_DESPAWN_MS => a
                _ => return None
              }
            } else {
              0
            }
            let pickup_delay_ms = if arr.length() == 8 {
              match json_exact_int(arr[7]) {
                Some(ms) if ms >= 0 &&
                  ms <= @entities.MANUAL_DROP_PICKUP_DELAY_MS => ms
                _ => return None
              }
            } else {
              0
            }
            match slot {
              Stack(it, cnt, dur) =>
                if st.entities.restore_item(
                    it,
                    cnt,
                    dur,
                    ix,
                    iy,
                    iz,
                    age_ms,
                    pickup_delay_ms~,
                  ) <
                  0 {
                  return None
                }
              Empty => return None
            }
          }
          _ => return None
        }
      }
    None => ()
    _ => return None
  }

  // Restore pending mob loot queue (`SCG-003`; backwards-compatible when omitted)
  match root.get("pending_loot") {
    Some(Array(list)) =>
      for entry in list {
        match entry {
          Array(arr) if arr.length() == 6 => {
            let slot = match
              decode_validated_stack(arr[0], arr[1], Some(arr[2])) {
              Some(s) => s
              None => return None
            }
            let ix = match json_finite_double(arr[3]) {
              Some(v) => v
              None => return None
            }
            let iy = match json_finite_double(arr[4]) {
              Some(v) => v
              None => return None
            }
            let iz = match json_finite_double(arr[5]) {
              Some(v) => v
              None => return None
            }
            if !is_valid_save_coord(ix, iy, iz, v3_mode=v3_mode) {
              return None
            }
            match slot {
              Stack(it, cnt, dur) =>
                st.entities.restore_pending_loot({
                  item: it,
                  count: cnt,
                  durability: dur,
                  x: ix,
                  y: iy,
                  z: iz,
                })
              Empty => return None
            }
          }
          _ => return None
        }
      }
    None => ()
    _ => return None
  }

  // Restore falling blocks (`P0-2`; backwards-compatible when omitted)
  match root.get("falling_blocks") {
    Some(Array(list)) =>
      for entry in list {
        match entry {
          Array(arr) if arr.length() == 5 || arr.length() == 6 => {
            let bid = match json_exact_int(arr[0]) {
              Some(b) if @world.block_is_gravity(b) => b
              _ => return None
            }
            let meta = match json_exact_int(arr[1]) {
              Some(m) if m >= 0 && m <= 255 => m
              _ => return None
            }
            let fx = match json_exact_int(arr[2]) {
              Some(v) if v >= 0 && v < @world.WORLD_W => v
              _ => return None
            }
            let fy = match json_exact_int(arr[3]) {
              Some(v) if v >= 0 && v < @world.WORLD_H => v
              _ => return None
            }
            let fz = match json_exact_int(arr[4]) {
              Some(v) if v >= 0 && v < @world.WORLD_D => v
              _ => return None
            }
            let acc = if arr.length() == 6 {
              match json_exact_int(arr[5]) {
                Some(a) if a >= 0 && a < 50 => a
                _ => return None
              }
            } else {
              0
            }
            if !st.entities.restore_falling_block(bid, meta, fx, fy, fz, acc) {
              return None
            }
          }
          _ => return None
        }
      }
    None => ()
    _ => return None
  }

  // SC3-C-017: Spawn Moonglow companion pair within 2 blocks of restored player position on save load.
  st.moonglows = @entities.Moonglows::spawn_at(
    st.player.x,
    st.player.y,
    st.player.z,
  )
  Some(st)
}

///|
/// v2 export 21: Load a `selunecraft-save/2` JSON string (`SC2-014`).
/// Rejects any save whose `schema != "selunecraft-save/2"`, out-of-range coordinates (`P0-1`),
/// invalid item stacks (`P1-1`), contradictory containers (`P1-2`), or overflowing seed (`P2-7`)
/// (returns `0` without mutating live engine state).
/// On success, returns low 32 bits of `World::world_hash` (forced non-zero if low 32 bits == 0).
#export_name("mc_load")
pub fn mc_load(save : String) -> Int32 {
  match decode_engine_state_internal(save, None) {
    None => 0
    Some(st) => {
      engine_state.val = Some(st)
      browser_host_boot()
      refresh_browser_world_list(false)
      let h = st.world.world_hash()
      let low = (h & 0xFFFFFFFFUL).to_int()
      if low == 0 {
        1
      } else {
        low
      }
    }
  }
}

///|
/// Binary voxel chunk framing constants (`SCJ-001`, `SCJ-002`).
/// Header (16 bytes): `"SLNC"` (4) + version (1) + flags (1) + w/h/d u16be (6) + payload_len u32be (4).
/// Payload (24576 bytes): `blocks[12288]` followed by `meta[12288]`.
pub const WORLD_CHUNK_HEADER_BYTES : Int32 = 16

///|
pub const WORLD_CHUNK_FORMAT_VERSION : Int32 = 1

///|
pub const WORLD_CHUNK_BINARY_BYTES : Int32 = 24592

///|
/// Encodes raw `blocks` and `meta` arrays (`CHUNK_VOXEL_COUNT` bytes each) into
/// the versioned binary `"SLNC"` chunk record format stored as `@idb.BytesVal`.
pub fn encode_raw_chunk_binary(
  blocks : FixedArray[Byte],
  meta : FixedArray[Byte],
) -> Result[Bytes, String] {
  let vc = @world.CHUNK_VOXEL_COUNT
  if blocks.length() != vc || meta.length() != vc {
    return Err("chunk arrays must match CHUNK_VOXEL_COUNT (12288)")
  }
  for i = 0; i < vc; i = i + 1 {
    let b = blocks[i].to_int() & 0xFF
    if b > @world.MAX_BLOCK_ID {
      return Err("invalid block id in chunk: " + b.to_string())
    }
  }
  let payload_len = vc * 2
  let total = WORLD_CHUNK_HEADER_BYTES + payload_len
  let out = FixedArray::make(total, b'\x00')
  out[0] = b'S'
  out[1] = b'L'
  out[2] = b'N'
  out[3] = b'C'
  out[4] = WORLD_CHUNK_FORMAT_VERSION.to_byte()
  out[5] = b'\x00'
  // width (16), height (48), depth (16) big-endian u16
  out[6] = ((@world.CHUNK_W >> 8) & 0xFF).to_byte()
  out[7] = (@world.CHUNK_W & 0xFF).to_byte()
  out[8] = ((@world.CHUNK_H >> 8) & 0xFF).to_byte()
  out[9] = (@world.CHUNK_H & 0xFF).to_byte()
  out[10] = ((@world.CHUNK_D >> 8) & 0xFF).to_byte()
  out[11] = (@world.CHUNK_D & 0xFF).to_byte()
  // payload_len big-endian u32
  out[12] = ((payload_len >> 24) & 0xFF).to_byte()
  out[13] = ((payload_len >> 16) & 0xFF).to_byte()
  out[14] = ((payload_len >> 8) & 0xFF).to_byte()
  out[15] = (payload_len & 0xFF).to_byte()
  for i = 0; i < vc; i = i + 1 {
    out[WORLD_CHUNK_HEADER_BYTES + i] = blocks[i]
    out[WORLD_CHUNK_HEADER_BYTES + vc + i] = meta[i]
  }
  Ok(Bytes::from_array(out))
}

///|
/// Encodes a live `@world.Chunk` into the versioned binary `"SLNC"` chunk record format.
pub fn encode_chunk_binary(chunk : @world.Chunk) -> Bytes {
  let vc = @world.CHUNK_VOXEL_COUNT
  let payload_len = vc * 2
  let total = WORLD_CHUNK_HEADER_BYTES + payload_len
  let out = FixedArray::make(total, b'\x00')
  out[0] = b'S'
  out[1] = b'L'
  out[2] = b'N'
  out[3] = b'C'
  out[4] = WORLD_CHUNK_FORMAT_VERSION.to_byte()
  out[5] = b'\x00'
  out[6] = ((@world.CHUNK_W >> 8) & 0xFF).to_byte()
  out[7] = (@world.CHUNK_W & 0xFF).to_byte()
  out[8] = ((@world.CHUNK_H >> 8) & 0xFF).to_byte()
  out[9] = (@world.CHUNK_H & 0xFF).to_byte()
  out[10] = ((@world.CHUNK_D >> 8) & 0xFF).to_byte()
  out[11] = (@world.CHUNK_D & 0xFF).to_byte()
  out[12] = ((payload_len >> 24) & 0xFF).to_byte()
  out[13] = ((payload_len >> 16) & 0xFF).to_byte()
  out[14] = ((payload_len >> 8) & 0xFF).to_byte()
  out[15] = (payload_len & 0xFF).to_byte()
  let blocks = chunk.blocks
  let meta = chunk.meta
  for i = 0; i < vc; i = i + 1 {
    out[WORLD_CHUNK_HEADER_BYTES + i] = blocks[i]
    out[WORLD_CHUNK_HEADER_BYTES + vc + i] = meta[i]
  }
  Bytes::from_array(out)
}

///|
/// Strictly validates a binary `"SLNC"` chunk record (magic, version, flags,
/// dimensions, exact byte length, and every block ID in `0..=MAX_BLOCK_ID`).
pub fn validate_chunk_binary(data : Bytes) -> Result[Unit, String] {
  if data.length() != WORLD_CHUNK_BINARY_BYTES {
    return Err(
      "invalid binary chunk length: expected " +
      WORLD_CHUNK_BINARY_BYTES.to_string() +
      ", got " +
      data.length().to_string(),
    )
  }
  if data[0] != b'S' ||
    data[1] != b'L' ||
    data[2] != b'N' ||
    data[3] != b'C' {
    return Err("invalid binary chunk magic header")
  }
  let ver = data[4].to_int() & 0xFF
  if ver != WORLD_CHUNK_FORMAT_VERSION {
    return Err("unsupported binary chunk version: " + ver.to_string())
  }
  let flags = data[5].to_int() & 0xFF
  if flags != 0 {
    return Err("unsupported binary chunk flags: " + flags.to_string())
  }
  let w = ((data[6].to_int() & 0xFF) << 8) | (data[7].to_int() & 0xFF)
  let h = ((data[8].to_int() & 0xFF) << 8) | (data[9].to_int() & 0xFF)
  let d = ((data[10].to_int() & 0xFF) << 8) | (data[11].to_int() & 0xFF)
  if w != @world.CHUNK_W || h != @world.CHUNK_H || d != @world.CHUNK_D {
    return Err("invalid binary chunk dimensions")
  }
  let payload_len = ((data[12].to_int() & 0xFF) << 24) |
    ((data[13].to_int() & 0xFF) << 16) |
    ((data[14].to_int() & 0xFF) << 8) |
    (data[15].to_int() & 0xFF)
  let vc = @world.CHUNK_VOXEL_COUNT
  if payload_len != vc * 2 {
    return Err("invalid binary chunk payload length")
  }
  for i = 0; i < vc; i = i + 1 {
    let bid = data[WORLD_CHUNK_HEADER_BYTES + i].to_int() & 0xFF
    if bid > @world.MAX_BLOCK_ID {
      return Err("out-of-range block id in binary chunk: " + bid.to_string())
    }
  }
  Ok(())
}

///|
const MIN_WORLD_CHUNK_COORD : Int32 = -64

///|
const MAX_WORLD_CHUNK_COORD : Int32 = 63

///|
fn is_valid_world_chunk_coord(cx : Int32, cz : Int32) -> Bool {
  cx >= MIN_WORLD_CHUNK_COORD &&
  cx <= MAX_WORLD_CHUNK_COORD &&
  cz >= MIN_WORLD_CHUNK_COORD &&
  cz <= MAX_WORLD_CHUNK_COORD
}

///|
/// Decodes and validates a binary `"SLNC"` chunk record into a game-readable
/// `@world.Chunk` (`SCJ-002`, `SCJ-007`, `SCJ-008`).
fn decode_chunk_binary(
  cx : Int32,
  cz : Int32,
  data : Bytes,
) -> Result[@world.Chunk, String] {
  match validate_chunk_binary(data) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let vc = @world.CHUNK_VOXEL_COUNT
  let blocks = FixedArray::make(vc, b'\x00')
  let meta = FixedArray::make(vc, b'\x00')
  let light = FixedArray::make(vc, b'\x00')
  for lidx = 0; lidx < vc; lidx = lidx + 1 {
    blocks[lidx] = data[WORLD_CHUNK_HEADER_BYTES + lidx]
    meta[lidx] = data[WORLD_CHUNK_HEADER_BYTES + vc + lidx]
  }
  Ok({ cx, cz, blocks, meta, light, dirty: true })
}

///|
/// Returns the game-readable `@world.Chunk` at chunk coordinates `(cx, cz)` from
/// either the live 7x7 active grid or the decoded `saved_region_chunks` table.
pub fn world_chunk_at(cx : Int32, cz : Int32) -> @world.Chunk? {
  let st = get_or_init_state()
  if cx >= 0 &&
    cx < @world.WORLD_CHUNKS_X &&
    cz >= 0 &&
    cz < @world.WORLD_CHUNKS_Z {
    Some(st.world.chunks[@world.World::chunk_index(cx, cz)])
  } else {
    st.saved_region_chunks.get((cx, cz))
  }
}

///|
/// Reads the restored `(block_id, meta)` voxel at chunk `(cx, cz)` and chunk-local
/// coordinates `(lx, y, lz)` across both active-grid and decoded region chunks.
pub fn world_get_restored_block(
  cx : Int32,
  cz : Int32,
  lx : Int32,
  y : Int32,
  lz : Int32,
) -> (Byte, Byte)? {
  if lx < 0 ||
    lx >= @world.CHUNK_W ||
    y < 0 ||
    y >= @world.CHUNK_H ||
    lz < 0 ||
    lz >= @world.CHUNK_D {
    return None
  }
  match world_chunk_at(cx, cz) {
    Some(ch) => {
      let lidx = @world.chunk_local_index(lx, y, lz)
      Some((ch.blocks[lidx], ch.meta[lidx]))
    }
    None => None
  }
}

///|
fn engine_world_hash_with_base(base_h : UInt64, st : EngineState) -> UInt64 {
  let mut h = base_h
  if st.saved_region_chunks.is_empty() {
    return h
  }
  let prime : UInt64 = 1099511628211UL
  let vc = @world.CHUNK_VOXEL_COUNT
  let payload_len = vc * 2
  let coords : Array[(Int32, Int32)] = []
  for k, _ in st.saved_region_chunks {
    coords.push(k)
  }
  coords.sort_by(fn(a, b) { compare_chunk_coords(a.0, a.1, b.0, b.1) })
  // Preserve wire-compatible Confirm2 domain tag ("SLNEXTRA") and canonical "SLNC"
  // binary chunk byte order over the decoded `@world.Chunk`s so existing snapshots
  // and SHA-256 backups remain valid while every voxel is live-decoded (`SCJ-002/007/008`).
  h = (h ^ 0x534C4E4558545241UL) * prime
  h = (h ^ coords.length().to_uint64()) * prime
  let hdr0 = (b'S'.to_int() & 0xFF).to_uint64()
  let hdr1 = (b'L'.to_int() & 0xFF).to_uint64()
  let hdr2 = (b'N'.to_int() & 0xFF).to_uint64()
  let hdr3 = (b'C'.to_int() & 0xFF).to_uint64()
  let hdr4 = (WORLD_CHUNK_FORMAT_VERSION & 0xFF).to_uint64()
  let hdr5 = 0UL
  let hdr6 = ((@world.CHUNK_W >> 8) & 0xFF).to_uint64()
  let hdr7 = (@world.CHUNK_W & 0xFF).to_uint64()
  let hdr8 = ((@world.CHUNK_H >> 8) & 0xFF).to_uint64()
  let hdr9 = (@world.CHUNK_H & 0xFF).to_uint64()
  let hdr10 = ((@world.CHUNK_D >> 8) & 0xFF).to_uint64()
  let hdr11 = (@world.CHUNK_D & 0xFF).to_uint64()
  let hdr12 = ((payload_len >> 24) & 0xFF).to_uint64()
  let hdr13 = ((payload_len >> 16) & 0xFF).to_uint64()
  let hdr14 = ((payload_len >> 8) & 0xFF).to_uint64()
  let hdr15 = (payload_len & 0xFF).to_uint64()
  for coord in coords {
    h = (h ^ coord.0.to_int64().reinterpret_as_uint64()) * prime
    h = (h ^ coord.1.to_int64().reinterpret_as_uint64()) * prime
    match st.saved_region_chunks.get(coord) {
      Some(ch) => {
        h = (h ^ hdr0) * prime
        h = (h ^ hdr1) * prime
        h = (h ^ hdr2) * prime
        h = (h ^ hdr3) * prime
        h = (h ^ hdr4) * prime
        h = (h ^ hdr5) * prime
        h = (h ^ hdr6) * prime
        h = (h ^ hdr7) * prime
        h = (h ^ hdr8) * prime
        h = (h ^ hdr9) * prime
        h = (h ^ hdr10) * prime
        h = (h ^ hdr11) * prime
        h = (h ^ hdr12) * prime
        h = (h ^ hdr13) * prime
        h = (h ^ hdr14) * prime
        h = (h ^ hdr15) * prime
        let blocks = ch.blocks
        let meta = ch.meta
        for i = 0; i < vc; i = i + 1 {
          h = (h ^ (blocks[i].to_int() & 0xFF).to_uint64()) * prime
        }
        for i = 0; i < vc; i = i + 1 {
          h = (h ^ (meta[i].to_int() & 0xFF).to_uint64()) * prime
        }
      }
      None => ()
    }
  }
  h
}

///|
fn engine_world_hash(st : EngineState) -> UInt64 {
  engine_world_hash_with_base(st.world.world_hash(), st)
}

///|
fn engine_legacy_world_hash(st : EngineState) -> UInt64 {
  engine_world_hash_with_base(st.world.legacy_world_hash(), st)
}

///|
/// Validates a stored `world_hash` against the current per-chunk-folded digest,
/// falling back ONLY on mismatch to the exact legacy v0.2.0 (`2aa69a7`) single-pass
/// digest so pre-upgrade IndexedDB slots and backup files load cleanly and migrate
/// on next save (`R2-01` / `N-1`).
fn matches_engine_world_hash(
  st : EngineState,
  stored : String,
  computed_hash : String,
) -> Bool {
  if stored.length() == 0 || stored == computed_hash {
    return true
  }
  stored == engine_legacy_world_hash(st).to_string()
}

///|
fn apply_binary_chunks_to_world(
  st : EngineState,
  base : @world.World,
  chunks : Array[WorldChunkRecord],
  applied_vidxs : Array[Int32],
) -> Bool {
  let w = st.world
  let seen : Map[String, Bool] = Map([])
  let vc = @world.CHUNK_VOXEL_COUNT
  st.saved_region_chunks.clear()
  for ch in chunks {
    if !is_valid_world_chunk_coord(ch.cx, ch.cz) {
      return false
    }
    let coord_key = ch.cx.to_string() + ":" + ch.cz.to_string()
    if seen.contains(coord_key) {
      return false
    }
    seen[coord_key] = true
    if ch.cx >= 0 &&
      ch.cx < @world.WORLD_CHUNKS_X &&
      ch.cz >= 0 &&
      ch.cz < @world.WORLD_CHUNKS_Z {
      match validate_chunk_binary(ch.bytes) {
        Err(_) => return false
        Ok(_) => ()
      }
      let cidx = @world.World::chunk_index(ch.cx, ch.cz)
      let dst_blocks = w.chunks[cidx].blocks
      let dst_meta = w.chunks[cidx].meta
      let base_blocks = base.chunks[cidx].blocks
      let base_meta = base.chunks[cidx].meta
      let x_base = ch.cx << 4
      let z_base = ch.cz << 4
      for lidx = 0; lidx < vc; lidx = lidx + 1 {
        let b = ch.bytes[WORLD_CHUNK_HEADER_BYTES + lidx]
        let m = ch.bytes[WORLD_CHUNK_HEADER_BYTES + vc + lidx]
        dst_blocks[lidx] = b
        dst_meta[lidx] = m
        if b != base_blocks[lidx] || m != base_meta[lidx] {
          let y = lidx >> 8
          let lz = (lidx >> 4) & 15
          let lx = lidx & 15
          let vidx = (y * @world.WORLD_D + (z_base | lz)) * @world.WORLD_W +
            (x_base | lx)
          applied_vidxs.push(vidx)
        }
      }
      w.chunks[cidx].dirty = true
      w.record_chunk_voxel_edit(cidx)
    } else {
      match decode_chunk_binary(ch.cx, ch.cz, ch.bytes) {
        Err(_) => return false
        Ok(decoded_chunk) =>
          st.saved_region_chunks[(ch.cx, ch.cz)] = decoded_chunk
      }
    }
  }
  true
}

///|
fn extract_engine_chunks(
  st : EngineState,
  only_changed : Bool,
) -> (Array[WorldChunkRecord], Int32) {
  let base = get_base_world_readonly(st.world.seed)
  let chunks : Array[WorldChunkRecord] = []
  let mut voxel_edits = 0
  let vc = @world.CHUNK_VOXEL_COUNT
  for cz = 0; cz < @world.WORLD_CHUNKS_Z; cz = cz + 1 {
    for cx = 0; cx < @world.WORLD_CHUNKS_X; cx = cx + 1 {
      let cidx = @world.World::chunk_index(cx, cz)
      let cur_ch = st.world.chunks[cidx]
      let base_ch = base.chunks[cidx]
      let mut ch_edits = 0
      for i = 0; i < vc; i = i + 1 {
        if cur_ch.blocks[i] != base_ch.blocks[i] ||
          cur_ch.meta[i] != base_ch.meta[i] {
          ch_edits = ch_edits + 1
        }
      }
      voxel_edits = voxel_edits + ch_edits
      if !only_changed || ch_edits > 0 {
        chunks.push({ cx, cz, bytes: encode_chunk_binary(cur_ch) })
      }
    }
  }
  if !st.saved_region_chunks.is_empty() {
    let region_coords : Array[(Int32, Int32)] = []
    for k, _ in st.saved_region_chunks {
      region_coords.push(k)
    }
    region_coords.sort_by(fn(a, b) { compare_chunk_coords(a.0, a.1, b.0, b.1) })
    for coord in region_coords {
      match st.saved_region_chunks.get(coord) {
        Some(ch) =>
          chunks.push({
            cx: coord.0,
            cz: coord.1,
            bytes: encode_chunk_binary(ch),
          })
        None => ()
      }
    }
  }
  if !st.v3_edit_overlay.is_empty() {
    for _, edits in st.v3_edit_overlay {
      voxel_edits = voxel_edits + edits.length()
    }
  }
  (chunks, voxel_edits)
}

///|
fn count_engine_inventory_items(st : EngineState) -> Int32 {
  let mut total = 0
  for i = 0; i < @survival.INVENTORY_SLOTS; i = i + 1 {
    match st.inv.slots[i] {
      Stack(_, c, _) => total = total + c
      Empty => ()
    }
  }
  total
}

///|
fn build_snapshot_from_engine(
  st : EngineState,
  only_changed_chunks : Bool,
  updated_ms : Double,
) -> WorldSnapshot {
  let (chunks, voxel_edits) = extract_engine_chunks(st, only_changed_chunks)
  let inv_items = count_engine_inventory_items(st)
  let world_hash = engine_world_hash(st).to_string()
  let chunks_sha256 = compute_chunks_sha256(chunks)
  let state_json = serialize_engine_state_json(st, false)
  let meta : WorldRecordMeta = {
    id: st.world_id,
    name: st.world_name,
    seed: st.world.seed.to_string(),
    mode: st.mode.to_name(),
    difficulty: st.difficulty.to_name(),
    rev: st.save_rev,
    created_ms: updated_ms,
    updated_ms,
    world_hash,
    chunks_sha256,
    voxel_edits,
    inv_items,
    chunk_count: chunks.length(),
  }
  { meta, state_json, chunks }
}

///|
/// Captures the active in-memory engine world as a self-contained `WorldSnapshot`
/// (Survival Depth non-voxel JSON state + binary voxel chunks + exact `world_hash`).
pub fn capture_active_world_snapshot(
  only_changed_chunks? : Bool = true,
) -> WorldSnapshot {
  let st = get_or_init_state()
  build_snapshot_from_engine(st, only_changed_chunks, @browser.now_ms())
}

///|
/// Captures the active in-memory engine world as an atomic `WorldSaveRequest`
/// bound to `expected_rev` (defaulting to the engine's tracked `save_rev`).
pub fn capture_active_world_save_request(
  expected_rev? : Int32,
  only_changed_chunks? : Bool = true,
  replace_all_chunks? : Bool = true,
  set_active? : Bool = true,
) -> WorldSaveRequest {
  let snap = capture_active_world_snapshot(only_changed_chunks~)
  let exp = match expected_rev {
    Some(r) => Some(r)
    None => Some(snap.meta.rev)
  }
  {
    meta: snap.meta,
    state_json: snap.state_json,
    changed_chunks: snap.chunks,
    removed_chunks: [],
    replace_all_chunks,
    expected_rev: exp,
    set_active,
  }
}

///|
/// Validates and installs a loaded `WorldSnapshot` into the live MoonBit engine
/// state without mutating `localStorage` or DOM (`SCJ-002`, `SCJ-006`).
/// Returns `Ok(world_hash)` on success or `Err(reason)` leaving live state untouched.
pub fn apply_world_snapshot_to_engine(
  snapshot : WorldSnapshot,
) -> Result[UInt64, String] {
  match decode_engine_state_internal(snapshot.state_json, Some(snapshot.chunks)) {
    None => Err("world snapshot failed Survival Depth state or chunk validation")
    Some(st) => {
      let computed_hash = engine_world_hash(st)
      let computed_str = computed_hash.to_string()
      if !matches_engine_world_hash(st, snapshot.meta.world_hash, computed_str) {
        return Err(
          "world_hash mismatch: expected " +
          snapshot.meta.world_hash +
          ", computed " +
          computed_str,
        )
      }
      st.world_id = snapshot.meta.id
      st.world_name = snapshot.meta.name
      st.save_rev = snapshot.meta.rev
      engine_state.val = Some(st)
      Ok(computed_hash)
    }
  }
}
