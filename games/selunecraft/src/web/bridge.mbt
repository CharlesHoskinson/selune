///|
/// SelûneCraft v2 JS ESM & Wasm-GC browser bridge (`hoskinson/selunecraft/src/web`).
/// Preserves ALL 12 v1 exports and adds ALL 23 v2 `mc_*` exports (`design.md` §3):
///
/// v1 (12):
///   mc_init, mc_step, mc_set_slot, mc_set_time, mc_break, mc_place,
///   mc_dirty_count, mc_pop_chunk_mesh, mc_bench_raycast, mc_bench_step,
///   mc_bench_mesh, mc_bench_tick
///
/// v2 (23):
///   mc_new_world, mc_set_break_held, mc_mining_progress, mc_use, mc_attack,
///   mc_inventory, mc_inv_click, mc_drop_selected, mc_craft_preview,
///   mc_craft_confirm, mc_chest_open, mc_chest_click, mc_furnace_state,
///   mc_furnace_click, mc_close_container, mc_entities, mc_sky,
///   mc_audio_events, mc_respawn, mc_save, mc_load,
///   mc_pop_chunk_mesh_bin, mc_mesh_buffer

///|
const EYE_HEIGHT : Double = 1.52

///|
const RAY_MAX_DIST : Double = 7.0

///|
const MAX_DT : Double = 0.1

///|
const MAX_PITCH : Double = 1.54

///|
const PI_RAD : Double = 3.141592653589793

///|
const TWO_PI_RAD : Double = 6.283185307179586

///|
const CAVE_SKY_LIGHT_MAX : Int32 = 4

///|
const NIGHT_EDGE_FRINGE_BLOCKS : Double = 4.0

///|
const DEFAULT_TOD : Double = 0.25

///|
const TOTAL_WORLD_VOXELS : Int32 = 602112

///|
priv struct AudioEvent {
  cue : String
  x : Double
  y : Double
  z : Double
  emitter_id : Int32
}

///|
priv struct OutpostRecord {
  name : String
  x : Int32
  y : Int32
  z : Int32
}

///|
#derive(Eq, Hash)
priv struct V3BlockPos {
  x : Int64
  y : Int32
  z : Int64
}

///|
priv struct EngineState {
  world : @world.World
  player : @physics.Player
  mode : @survival.GameMode
  difficulty : @survival.Difficulty
  vitals : @survival.Vitals
  inv : @survival.Inventory
  chests : @survival.ContainerStore
  furnaces : @survival.FurnaceStore
  mining : @survival.BreakProgress
  sky : @survival.SkyState
  entities : @entities.EntityWorld
  mut moonglows : @entities.Moonglows
  v3_streamer : ChunkStreamer
  v3_world_chunks : Map[StreamChunkKey, @world.ChunkData]
  v3_edit_overlay : Map[StreamChunkKey, Map[Int32, Int32]]
  v3_chests : Map[V3BlockPos, @survival.Container]
  v3_furnaces : Map[V3BlockPos, @survival.Furnace]
  v3_door_open : Map[V3BlockPos, Bool]
  mut v3_open_pos : V3BlockPos?
  v3_recent_evicts : Array[StreamChunkKey]
  v3_dirty_chunks : Array[StreamChunkKey]
  v3_portals : @render_math.PortalGraph
  mut v3_mode_enabled : Bool
  mut v3_needs_safe_placement : Bool
  v3_conduits : @survival.ConduitNetwork
  v3_forges : Map[@survival.BlockPos, @survival.AstralForge]
  v3_spawn_defs : @entities.SpawnDefs
  v3_bloom : BloomState
  v3_batcher : InstanceBatcher
  v3_alloc_tracker : SteadyStateAllocTracker
  mut last_day_length_error : String
  rng : @world.Xorshift64
  mut break_held : Bool
  mut open_screen : String
  mut open_pos : @survival.BlockPos?
  mut tick_acc_ms : Int32
  mut spawn_grace_ms : Int32
  mut has_seen_night : Bool
  mut hud_message : String
  mut hud_message_seq : Int32
  mut hud_message_ms : Int32
  mut prospector_journey : ProspectorJourney?
  mut world_id : String
  mut world_name : String
  mut save_rev : Int32
  mut shrine_bearing_enabled : Bool
  mut active_beacon_target : String
  outposts : Array[OutpostRecord]
  mut captions_enabled : Bool
  captions : Array[@audio_kernel.GameplayCaption]
  mut selected_journal_recipe : String
  kbd : KeyboardPlayState
  mut combat_press_locked : Bool
  mut last_attack_outcome : String
  mut effective_ost_biome : Int32
  /// Play time in seconds (sum of clamped step dt): the clock of the music zone gate.
  mut ost_clock_sec : Double
  ost_zone_gate : OstZoneGate
  mut mining_cue_active : Bool
  mut mining_cue_bx : Int32
  mut mining_cue_by : Int32
  mut mining_cue_bz : Int32
  mut mining_cue_last_stage : Int32
  mut voxel_dirty_gen : Int32
  mut dirty_chunk_mask : UInt64
  mut nav_epoch : Int32
  mut expeditions : @world.ExpeditionLayout?
  mut discoveries_claimed : Int32
  mut discoveries_visited : Int32
  mut shrine_workshop_restored : Bool
  saved_region_chunks : Map[(Int32, Int32), @world.Chunk]
  audio_queue : Array[AudioEvent]
  mut last_bin_solid : Float32Buf
  mut last_bin_water : Float32Buf
  mut last_bin_glass : Float32Buf
  mut last_bin_cutout : Float32Buf
}

///|
let engine_state : Ref[EngineState?] = { val: None, }

///|
let nav_input_epoch : Ref[Int32] = { val: 1, }

///|
fn safe_finite(v : Double) -> Double {
  if v.is_nan() || v.is_inf() {
    0.0
  } else {
    v
  }
}

///|
fn clamp_d(v : Double, lo : Double, hi : Double) -> Double {
  let x = safe_finite(v)
  if x < lo {
    lo
  } else if x > hi {
    hi
  } else {
    x
  }
}

///|
fn wrap_yaw_rad(yaw : Double) -> Double {
  let y = safe_finite(yaw)
  if y >= -PI_RAD && y <= PI_RAD {
    return y
  }
  let mut w = y - @math.floor((y + PI_RAD) / TWO_PI_RAD) * TWO_PI_RAD
  if w > PI_RAD {
    w = w - TWO_PI_RAD
  } else if w < -PI_RAD {
    w = w + TWO_PI_RAD
  }
  w
}

///|
fn biome_to_id(b : @world.Biome) -> Int32 {
  match b {
    @world.Moonmeadow => 0
    @world.SilverpineHighlands => 1
    @world.StarlightCanyon => 2
  }
}

///|
fn biome_id_name(id : Int32) -> String {
  match id {
    1 => "Silverpine Highlands"
    2 => "Starlight Canyon"
    3 => "Lunar Grotto"
    4 => "Crystal Cavern"
    _ => "Moonmeadow"
  }
}

///|
fn v3_biome_id_name(id : Int32) -> String {
  match id {
    1 => "Silverpine"
    2 => "Starlight Canyon"
    3 => "Lunar Grotto"
    4 => "Crystal Cavern"
    _ => "Moonmeadow"
  }
}

///|
let v3_cached_gen_params : Ref[(UInt64, @world.GenParams)?] = { val: None, }

///|
let v3_biome_cache_seed : Ref[UInt64] = { val: 0UL, }

///|
let v3_biome_cache_wx : Ref[Int64] = { val: 0L, }

///|
let v3_biome_cache_wy : Ref[Int32] = { val: -999, }

///|
let v3_biome_cache_wz : Ref[Int64] = { val: 0L, }

///|
let v3_biome_cache_id : Ref[Int32] = { val: 0, }

///|
fn get_v3_gen_params_cached(seed : UInt64) -> @world.GenParams {
  match v3_cached_gen_params.val {
    Some((cached_seed, params)) if cached_seed == seed => params
    _ => {
      let params = @world.GenParams::default(seed)
      v3_cached_gen_params.val = Some((seed, params))
      params
    }
  }
}

///|
fn v3_biome_id_at_cached(
  seed : UInt64,
  wx : Int64,
  wy : Int32,
  wz : Int64,
) -> Int32 {
  if v3_biome_cache_wy.val == wy &&
    v3_biome_cache_seed.val == seed &&
    v3_biome_cache_wx.val == wx &&
    v3_biome_cache_wz.val == wz {
    return v3_biome_cache_id.val
  }
  let params = get_v3_gen_params_cached(seed)
  let bid = @world.route_biome(
    params.biomes,
    @world.climate_at_v3(params, wx, wy, wz),
  ).0
  v3_biome_cache_seed.val = seed
  v3_biome_cache_wx.val = wx
  v3_biome_cache_wy.val = wy
  v3_biome_cache_wz.val = wz
  v3_biome_cache_id.val = bid
  bid
}

///|
fn popcount_u64(mask : UInt64) -> Int32 {
  let mut m = mask
  let mut count = 0
  while m != 0UL {
    m = m & (m - 1UL)
    count = count + 1
  }
  count
}

///|
fn mark_chunk_index_dirty(st : EngineState, idx : Int32) -> Unit {
  if idx >= 0 && idx < 64 {
    st.dirty_chunk_mask = st.dirty_chunk_mask | (1UL << idx)
  }
  st.voxel_dirty_gen = st.voxel_dirty_gen + 1
}

///|
fn mark_voxel_dirty(st : EngineState, x : Int32, z : Int32) -> Unit {
  if x >= 0 && x < @world.WORLD_W && z >= 0 && z < @world.WORLD_D {
    let idx = @world.World::chunk_index(x / @world.CHUNK_W, z / @world.CHUNK_D)
    mark_chunk_index_dirty(st, idx)
  } else {
    st.voxel_dirty_gen = st.voxel_dirty_gen + 1
  }
}

///|
fn mark_voxel_dirty_with_neighbors(
  st : EngineState,
  x : Int32,
  z : Int32,
) -> Unit {
  if x >= 0 && x < @world.WORLD_W && z >= 0 && z < @world.WORLD_D {
    let cx = x / @world.CHUNK_W
    let cz = z / @world.CHUNK_D
    let idx = @world.World::chunk_index(cx, cz)
    if idx >= 0 && idx < 64 {
      st.dirty_chunk_mask = st.dirty_chunk_mask | (1UL << idx)
    }
    let lx = x % @world.CHUNK_W
    let lz = z % @world.CHUNK_D
    if lx == 0 && cx > 0 {
      let nidx = @world.World::chunk_index(cx - 1, cz)
      if nidx >= 0 && nidx < 64 {
        st.dirty_chunk_mask = st.dirty_chunk_mask | (1UL << nidx)
      }
    } else if lx == @world.CHUNK_W - 1 && cx + 1 < @world.WORLD_CHUNKS_X {
      let nidx = @world.World::chunk_index(cx + 1, cz)
      if nidx >= 0 && nidx < 64 {
        st.dirty_chunk_mask = st.dirty_chunk_mask | (1UL << nidx)
      }
    }
    if lz == 0 && cz > 0 {
      let nidx = @world.World::chunk_index(cx, cz - 1)
      if nidx >= 0 && nidx < 64 {
        st.dirty_chunk_mask = st.dirty_chunk_mask | (1UL << nidx)
      }
    } else if lz == @world.CHUNK_D - 1 && cz + 1 < @world.WORLD_CHUNKS_Z {
      let nidx = @world.World::chunk_index(cx, cz + 1)
      if nidx >= 0 && nidx < 64 {
        st.dirty_chunk_mask = st.dirty_chunk_mask | (1UL << nidx)
      }
    }
  }
  st.voxel_dirty_gen = st.voxel_dirty_gen + 1
}

///|
fn reset_mining_cue_state(st : EngineState) -> Unit {
  st.mining_cue_active = false
  st.mining_cue_bx = 0
  st.mining_cue_by = 0
  st.mining_cue_bz = 0
  st.mining_cue_last_stage = -1
}

///|
fn emit_mining_progress_cue(
  st : EngineState,
  block_id : Int32,
  bx : Int32,
  by : Int32,
  bz : Int32,
  stage : Int32,
) -> Unit {
  let clamped_stage = if stage < 0 { 0 } else if stage > 3 { 3 } else { stage }
  let target_changed = !st.mining_cue_active ||
    st.mining_cue_bx != bx ||
    st.mining_cue_by != by ||
    st.mining_cue_bz != bz
  if target_changed {
    st.mining_cue_active = true
    st.mining_cue_bx = bx
    st.mining_cue_by = by
    st.mining_cue_bz = bz
    st.mining_cue_last_stage = clamped_stage
    st.push_audio(
      mine_cue_for_block(block_id),
      bx.to_double() + 0.5,
      by.to_double() + 0.5,
      bz.to_double() + 0.5,
    )
  } else if clamped_stage > st.mining_cue_last_stage {
    st.mining_cue_last_stage = clamped_stage
    st.push_audio(
      mine_cue_for_block(block_id),
      bx.to_double() + 0.5,
      by.to_double() + 0.5,
      bz.to_double() + 0.5,
    )
  }
}

///|
fn wrap_tod(t : Double) -> Double {
  let x = safe_finite(t)
  let frac = x - @math.floor(x)
  if frac < 0.0 {
    frac + 1.0
  } else if frac >= 1.0 {
    0.0
  } else {
    frac
  }
}

///|
fn normalize_slot(slot : Int32) -> Int32 {
  let r = slot % 9
  if r < 0 {
    r + 9
  } else {
    r
  }
}

///|
///|
let write_int_digits_scratch : FixedArray[Int32] = FixedArray::make(12, 0)

///|
fn write_nonneg_int(buf : StringBuilder, n : Int32) -> Unit {
  if n < 10 {
    buf.write_char((48 + n).unsafe_to_char())
    return
  }
  if n < 100 {
    buf.write_char((48 + n / 10).unsafe_to_char())
    buf.write_char((48 + n % 10).unsafe_to_char())
    return
  }
  if n < 1000 {
    let q = n / 10
    buf.write_char((48 + q / 10).unsafe_to_char())
    buf.write_char((48 + q % 10).unsafe_to_char())
    buf.write_char((48 + n % 10).unsafe_to_char())
    return
  }
  // General positive Int32 without heap Array/String allocation
  let digits = write_int_digits_scratch
  let mut v = n
  let mut k = 0
  while v > 0 {
    let q = v / 10
    digits[k] = v - q * 10
    v = q
    k = k + 1
  }
  for i = k - 1; i >= 0; i = i - 1 {
    buf.write_char((48 + digits[i]).unsafe_to_char())
  }
}

///|
fn write_int(buf : StringBuilder, n : Int32) -> Unit {
  if n >= 0 {
    write_nonneg_int(buf, n)
  } else if n == -2147483648 {
    buf.write_string("-2147483648")
  } else {
    buf.write_char('-')
    write_nonneg_int(buf, -n)
  }
}

///|
let cached_seed_str_val : Ref[UInt64] = { val: 0UL, }

///|
let cached_seed_str_text : Ref[String] = { val: "0", }

///|
fn seed_to_string_cached(seed : UInt64) -> String {
  if seed == cached_seed_str_val.val {
    cached_seed_str_text.val
  } else {
    let s = seed.to_string()
    cached_seed_str_val.val = seed
    cached_seed_str_text.val = s
    s
  }
}

///|
fn write_json_num3(buf : StringBuilder, raw : Double) -> Unit {
  let v = safe_finite(raw)
  let scaled_d = @math.round(v * 1000.0)
  if scaled_d >= -2000000000.0 && scaled_d <= 2000000000.0 {
    let scaled = scaled_d.to_int()
    if scaled == 0 {
      buf.write_char('0')
      return
    }
    let abs_val = if scaled < 0 {
      buf.write_char('-')
      -scaled
    } else {
      scaled
    }
    let int_part = abs_val / 1000
    let frac_part = abs_val - int_part * 1000
    write_nonneg_int(buf, int_part)
    if frac_part == 0 {
      return
    }
    buf.write_char('.')
    let d1 = frac_part / 100
    let rem = frac_part - d1 * 100
    let d2 = rem / 10
    let d3 = rem - d2 * 10
    buf.write_char((48 + d1).unsafe_to_char())
    if d2 != 0 || d3 != 0 {
      buf.write_char((48 + d2).unsafe_to_char())
    }
    if d3 != 0 {
      buf.write_char((48 + d3).unsafe_to_char())
    }
    return
  }
  if scaled_d > 9.0e15 || scaled_d < -9.0e15 {
    buf.write_string("0")
    return
  }
  let scaled = scaled_d.to_int64()
  if scaled == 0L {
    buf.write_char('0')
    return
  }
  let neg = scaled < 0L
  let abs_val = if neg { -scaled } else { scaled }
  let int_part = abs_val / 1000L
  let frac_part = (abs_val % 1000L).to_int()
  if neg {
    buf.write_char('-')
  }
  buf.write_string(int_part.to_string())
  if frac_part == 0 {
    return
  }
  buf.write_char('.')
  let d1 = frac_part / 100
  let d2 = frac_part / 10 % 10
  let d3 = frac_part % 10
  buf.write_char((48 + d1).unsafe_to_char())
  if d2 != 0 || d3 != 0 {
    buf.write_char((48 + d2).unsafe_to_char())
  }
  if d3 != 0 {
    buf.write_char((48 + d3).unsafe_to_char())
  }
}

///|
fn write_json_str(buf : StringBuilder, s : String) -> Unit {
  let n = s.length()
  let mut needs_escape = false
  for i = 0; i < n; i = i + 1 {
    let c = s[i].to_int()
    if c == 34 || c == 92 || c == 10 || c == 13 || c == 9 {
      needs_escape = true
      break
    }
  }
  buf.write_char('"')
  if !needs_escape {
    buf.write_string(s)
  } else {
    let mut chunk_start = 0
    for i = 0; i < n; i = i + 1 {
      let c = s[i].to_int()
      if c == 34 || c == 92 || c == 10 || c == 13 || c == 9 {
        if i > chunk_start {
          buf.write_string(s[chunk_start:i].to_owned())
        }
        match c {
          34 => buf.write_string("\\\"")
          92 => buf.write_string("\\\\")
          10 => buf.write_string("\\n")
          13 => buf.write_string("\\r")
          _ => buf.write_string("\\t")
        }
        chunk_start = i + 1
      }
    }
    if chunk_start < n {
      buf.write_string(s[chunk_start:n].to_owned())
    }
  }
  buf.write_char('"')
}

///|
fn write_num_array(buf : StringBuilder, arr : Array[Double]) -> Unit {
  buf.write_char('[')
  for i = 0; i < arr.length(); i = i + 1 {
    if i > 0 {
      buf.write_char(',')
    }
    write_json_num3(buf, arr[i])
  }
  buf.write_char(']')
}

///|
fn write_slot_json(buf : StringBuilder, slot : @survival.Slot) -> Unit {
  match slot {
    Empty => buf.write_string("null")
    Stack(it, count, dur) => {
      buf.write_string("{\"id\":")
      write_json_str(buf, it.to_key())
      buf.write_string(",\"name\":")
      write_json_str(buf, it.display_name())
      buf.write_string(",\"count\":")
      buf.write_string(count.to_string())
      buf.write_string(",\"durability\":")
      buf.write_string(dur.to_string())
      buf.write_string(",\"maxDurability\":")
      buf.write_string(it.max_durability().to_string())
      buf.write_string(",\"tile\":")
      buf.write_string(it.tile_id().to_string())
      buf.write_string(",\"blockId\":")
      buf.write_string(it.placeable_block().to_string())
      buf.write_string(",\"isTool\":")
      buf.write_string(if it.is_tool() { "true" } else { "false" })
      buf.write_string(",\"isFood\":")
      buf.write_string(if it.food_value() > 0 { "true" } else { "false" })
      buf.write_char('}')
    }
  }
}

///|
fn nearest_mob_emitter_id(st : EngineState, x : Double, z : Double) -> Int32 {
  let mut best_id = 0
  let mut best_d2 = 16.0
  for i in 0..<st.entities.mobs.length() {
    match st.entities.mobs[i] {
      Some(m) => {
        let dx = m.x - x
        let dz = m.z - z
        let d2 = dx * dx + dz * dz
        if d2 <= best_d2 {
          best_d2 = d2
          best_id = i + 1
        }
      }
      None => ()
    }
  }
  best_id
}

///|
fn EngineState::push_audio(
  self : EngineState,
  cue : String,
  x : Double,
  y : Double,
  z : Double,
  emitter_id? : Int32 = 0,
) -> Unit {
  if self.audio_queue.length() < 64 {
    self.audio_queue.push({ cue, x, y, z, emitter_id })
  }
  if self.captions_enabled {
    match
      @audio_kernel.build_gameplay_caption(
        cue,
        self.player.x,
        self.player.z,
        self.player.yaw,
        x,
        z,
      ) {
      Some(cap) => {
        // Deduplicate rapid identical cues by refreshing TTL
        let mut updated = false
        for i in 0..<self.captions.length() {
          if self.captions[i].cue == cap.cue &&
            self.captions[i].direction == cap.direction {
            self.captions[i] = cap
            updated = true
            break
          }
        }
        if !updated {
          self.captions.push(cap)
          while self.captions.length() > 6 {
            let _ = self.captions.remove(0)
          }
        }
      }
      None => ()
    }
  }
}

///|
fn EngineState::set_hud_message(self : EngineState, msg : String) -> Unit {
  self.hud_message = msg
  self.hud_message_seq = self.hud_message_seq + 1
  self.hud_message_ms = 2500
}

///|
fn mine_cue_for_block(block_id : Int32) -> String {
  match block_id {
    6 | 7 | 14 | 18 | 20 | 22 | 24 | 25 => "mine_wood"
    10 | 11 | 9 | 21 => "mine_crystal"
    _ => "mine_stone"
  }
}

///|
let cached_base_world_seed : Ref[UInt64] = { val: 0UL, }

///|
let cached_base_world : Ref[@world.World?] = { val: None, }

///|
let cached_base_blocks_seed : Ref[UInt64] = { val: 0UL, }

///|
let cached_base_blocks : Ref[@world.World?] = { val: None, }

///|
/// O(1) read-only lookup for a resident baseline world's `blocks` + `meta` without
/// ever performing synchronous whole-world generation (`R1-04`).
fn get_cached_base_blocks_fast(seed : UInt64) -> @world.World? {
  match cached_base_world.val {
    Some(w) if cached_base_world_seed.val == seed => Some(w)
    _ =>
      match cached_base_blocks.val {
        Some(w) if cached_base_blocks_seed.val == seed => Some(w)
        _ => None
      }
  }
}

///|
fn store_cached_base_blocks(seed : UInt64, w : @world.World) -> Unit {
  cached_base_blocks_seed.val = seed
  cached_base_blocks.val = Some(w)
}

///|
/// Returns an immutable cached baseline `World::generate(seed)` for the active seed.
/// NEVER mutate the returned world; callers wanting a mutable world call `.clone_clean()`.
fn get_base_world_readonly(seed : UInt64) -> @world.World {
  match cached_base_world.val {
    Some(w) if cached_base_world_seed.val == seed => w
    _ => {
      let w = @world.World::generate(seed)
      cached_base_world_seed.val = seed
      cached_base_world.val = Some(w)
      cached_base_blocks_seed.val = seed
      cached_base_blocks.val = Some(w)
      w
    }
  }
}

///|
fn create_engine_state(
  seed : UInt64,
  mode : @survival.GameMode,
  difficulty : @survival.Difficulty,
) -> EngineState {
  let w = get_base_world_readonly(seed).clone_clean()
  let p = @physics.Player::spawn(w)
  let inv = match mode {
    Creative => @survival.Inventory::new_creative()
    Survival => @survival.Inventory::new_survival_starter()
  }
  let entities = @entities.EntityWorld::new(seed)
  let sky = @survival.SkyState::new(tod=DEFAULT_TOD, lunar_phase=0)
  // Seed a few initial scenic passive mobs in Moonmeadow around spawn
  let _ = entities.run_spawn_pass(w, p, sky)
  let (world_id, world_name) = allocate_unique_world_identity(
    LiveBrowser,
    seed.to_string(),
    mode.to_name(),
  )
  let v3_streamer = ChunkStreamer::new(settings=StreamSettings::default())
  reset_live_gen_counters()
  {
    world: w,
    player: p,
    mode,
    difficulty,
    vitals: @survival.Vitals::new(),
    inv,
    chests: @survival.ContainerStore::new(),
    furnaces: @survival.FurnaceStore::new(),
    mining: @survival.BreakProgress::new(),
    sky,
    entities,
    moonglows: @entities.Moonglows::spawn_at(p.x, p.y, p.z),
    v3_streamer,
    v3_world_chunks: Map([]),
    v3_edit_overlay: Map([]),
    v3_chests: Map([]),
    v3_furnaces: Map([]),
    v3_door_open: Map([]),
    v3_open_pos: None,
    v3_recent_evicts: [],
    v3_dirty_chunks: [],
    v3_portals: @render_math.PortalGraph::new(),
    v3_mode_enabled: false,
    v3_needs_safe_placement: false,
    v3_conduits: @survival.ConduitNetwork::new(),
    v3_forges: Map([]),
    v3_spawn_defs: @entities.default_spawn_defs(),
    v3_bloom: BloomState::new(true),
    v3_batcher: InstanceBatcher::new(),
    v3_alloc_tracker: SteadyStateAllocTracker::new(),
    last_day_length_error: "",
    rng: @world.Xorshift64::new(seed ^ 0x5E10EC2AF7000002UL),
    break_held: false,
    open_screen: "",
    open_pos: None,
    tick_acc_ms: 0,
    spawn_grace_ms: 15000,
    has_seen_night: false,
    hud_message: "",
    hud_message_seq: 0,
    hud_message_ms: 0,
    prospector_journey: None,
    world_id,
    world_name,
    save_rev: 0,
    shrine_bearing_enabled: true,
    active_beacon_target: "shrine",
    outposts: [],
    captions_enabled: true,
    captions: [],
    selected_journal_recipe: "moonsteel_pickaxe",
    kbd: KeyboardPlayState::new(),
    combat_press_locked: false,
    last_attack_outcome: "",
    ost_clock_sec: 0.0,
    ost_zone_gate: OstZoneGate::new(),
    effective_ost_biome: biome_to_id(
      @world.biome_at(
        seed,
        @math.floor(p.x).to_int(),
        @math.floor(p.z).to_int(),
      ),
    ),
    mining_cue_active: false,
    mining_cue_bx: 0,
    mining_cue_by: 0,
    mining_cue_bz: 0,
    mining_cue_last_stage: -1,
    voxel_dirty_gen: 0,
    dirty_chunk_mask: 0UL,
    nav_epoch: nav_input_epoch.val,
    expeditions: None,
    discoveries_claimed: 0,
    discoveries_visited: 0,
    shrine_workshop_restored: false,
    saved_region_chunks: Map([]),
    audio_queue: [],
    last_bin_solid: float32_buf_empty(),
    last_bin_water: float32_buf_empty(),
    last_bin_glass: float32_buf_empty(),
    last_bin_cutout: float32_buf_empty(),
  }
}

///|
fn get_or_init_state() -> EngineState {
  match engine_state.val {
    Some(st) => st
    None => {
      let st = create_engine_state(42UL, Creative, Moonmeadow)
      engine_state.val = Some(st)
      st
    }
  }
}

///|
fn look_dir(yaw : Double, pitch : Double) -> (Double, Double, Double) {
  @physics.look_direction(yaw, pitch)
}

///|
fn player_facing(yaw : Double) -> Int32 {
  // 0=South(+Z), 1=West(-X), 2=North(-Z), 3=East(+X)
  let sx = @math.sin(yaw)
  let cz = @math.cos(yaw)
  if sx.abs() > cz.abs() {
    if sx > 0.0 {
      3
    } else {
      1
    }
  } else if cz >= 0.0 {
    0
  } else {
    2
  }
}

///|
fn count_chunk_solid_blocks(w : @world.World, idx : Int32) -> Int32 {
  if idx < 0 || idx >= w.chunks.length() {
    return 0
  }
  let blocks = w.chunks[idx].blocks
  let mut count = 0
  for i = 0; i < blocks.length(); i = i + 1 {
    if blocks[i] != b'\x00' {
      count = count + 1
    }
  }
  count
}

///|
fn selected_slot_info(
  st : EngineState,
) -> (Int32, String, String, Int32, Int32, Int32) {
  let slot = normalize_slot(st.player.selected_slot)
  match st.inv.slots[slot] {
    Stack(it, c, dur) =>
      (
        it.placeable_block(),
        it.display_name(),
        it.to_key(),
        c,
        dur,
        it.max_durability(),
      )
    Empty =>
      match st.mode {
        Creative => {
          let bid = @physics.hotbar_block(slot)
          (bid, @world.block_name(bid), "", 0, 0, 0)
        }
        Survival => (0, "Hand", "", 0, 0, 0)
      }
  }
}

///|
/// Samples actual `World::get_sky_light` at the player's eye cell and checks for solid
/// opaque overhead roof cover (`SC2-OST-001`). Out-of-bounds / missing light data returns
/// `(15, false)` so missing data or open-air low elevations can never select cave.
fn player_eye_sky_light_and_cover(
  w : @world.World,
  p : @physics.Player,
) -> (Int32, Bool) {
  let px = @math.floor(p.x).to_int()
  let pz = @math.floor(p.z).to_int()
  let eye_y = @math.floor(p.y + EYE_HEIGHT).to_int()
  if px < 0 ||
    px >= @world.WORLD_W ||
    pz < 0 ||
    pz >= @world.WORLD_D ||
    eye_y < 0 ||
    eye_y >= @world.WORLD_H {
    return (15, false)
  }
  let sky_light = w.get_sky_light(px, eye_y, pz)
  let mut covered = false
  for y = eye_y + 1; y < @world.WORLD_H; y = y + 1 {
    let bid = w.get_block(px, y, pz)
    if @world.block_is_opaque(bid) && w.is_solid_at(px, y, pz) {
      covered = true
      break
    }
  }
  (sky_light, covered)
}

///|
/// Compiled MoonBit Adaptive 10-Track Soundtrack Director ("The Silk of Seven Stars").
/// Evaluates real overhead `sky_light` + solid cover (`SC2-OST-001`), climate hysteresis
/// (`SC2-OST-002`, `±0.045` deadband via `@formal_kernels.biome_hysteresis_step`),
/// crafting screens, twilight/midnight/dawn, and narrowed hostile/border night tension.
/// Returns `(raw_biome_name, effective_biome_name, ost_track, eye_sky_light)`.
fn compute_ost_track(st : EngineState) -> (String, String, String, Int32) {
  let p = st.player
  let w = st.world
  let (biome_name, effective_biome_name, sky_light, has_overhead_cover, in_cave) = if st.v3_mode_enabled {
    let wx = @math.floor(p.x).to_int64()
    let wz = @math.floor(p.z).to_int64()
    let raw_py = @math.floor(p.y).to_int()
    let py = if raw_py < 0 {
      0
    } else if raw_py >= @world.CHUNK_H {
      @world.CHUNK_H - 1
    } else {
      raw_py
    }
    let raw_eye_y = @math.floor(p.y + @physics.PLAYER_EYE_HEIGHT).to_int()
    let eye_y = if raw_eye_y < 0 {
      0
    } else if raw_eye_y >= @world.CHUNK_H {
      @world.CHUNK_H - 1
    } else {
      raw_eye_y
    }
    let top_opaque = v3_column_top_opaque_y(st, wx, wz)
    let (sl, covered) = if top_opaque >= 0 && eye_y <= top_opaque - 2 {
      (0, true)
    } else if top_opaque >= 0 && eye_y <= top_opaque {
      (4, true)
    } else {
      (15, false)
    }
    let cave_cover = sl <= CAVE_SKY_LIGHT_MAX && covered
    let params = get_v3_gen_params_cached(w.seed)
    let mut bid = v3_biome_id_at_cached(w.seed, wx, py, wz)
    if cave_cover && bid < @world.BIOME_ID_LUNAR_GROTTO {
      let deep_y = if py < 7 { py } else { 7 }
      bid = v3_biome_id_at_cached(w.seed, wx, deep_y, wz)
    } else if !cave_cover && bid >= @world.BIOME_ID_LUNAR_GROTTO {
      bid = v3_biome_id_at_cached(w.seed, wx, 24, wz)
    }
    let bname = v3_biome_id_name(bid)
    let cave = cave_cover ||
      bid == @world.BIOME_ID_LUNAR_GROTTO ||
      bid == @world.BIOME_ID_CRYSTAL_CAVERN
    let eff_bid = if cave || bid >= @world.BIOME_ID_LUNAR_GROTTO {
      bid
    } else {
      let prev_surf = st.effective_ost_biome
      let dx_step = p.x - st.ost_zone_gate.last_x
      let dy_step = p.y - st.ost_zone_gate.last_y
      let dz_step = p.z - st.ost_zone_gate.last_z
      let teleported = st.ost_zone_gate.committed.length() == 0 ||
        dx_step * dx_step + dy_step * dy_step + dz_step * dz_step >
          OST_ZONE_TELEPORT_M * OST_ZONE_TELEPORT_M
      let (temp_milli, moist_milli) = if teleported ||
        prev_surf < 0 ||
        prev_surf > 2 ||
        prev_surf == bid {
        if bid == 1 {
          (200, 500)
        } else if bid == 2 {
          (800, 200)
        } else {
          (500, 500)
        }
      } else {
        // Measure 6D Voronoi margin between winning surface biome and previous biome;
        // inside a thin seam (< 1_200_000L), route through `@formal_kernels.biome_hysteresis_step`
        // at the proved deadband midpoint so border walking never flaps.
        let clim = @world.climate_at_v3(params, wx, py, wz)
        let mut d_bid : Int64 = 9223372036854775807L
        let mut d_prev : Int64 = 9223372036854775807L
        for entry in params.biomes.entries {
          let eid = entry.id.0
          if eid == bid || eid == prev_surf {
            let d = @world.climate_distance_sq(clim, entry.target)
            if eid == bid && d < d_bid {
              d_bid = d
            }
            if eid == prev_surf && d < d_prev {
              d_prev = d
            }
          }
        }
        let near_seam = d_prev >= d_bid && d_prev - d_bid < 1200000L
        if near_seam {
          if prev_surf == 1 || bid == 1 {
            (360, 500)
          } else {
            (640, 540)
          }
        } else if bid == 1 {
          (200, 500)
        } else if bid == 2 {
          (800, 200)
        } else {
          (500, 500)
        }
      }
      @formal_kernels.biome_hysteresis_step(
        temp_milli,
        moist_milli,
        if prev_surf >= 0 && prev_surf <= 2 { prev_surf } else { 0 },
      )
    }
    st.effective_ost_biome = eff_bid
    let eff_name = v3_biome_id_name(eff_bid)
    (bname, eff_name, sl, covered, cave)
  } else {
    let px = @math.floor(p.x).to_int()
    let pz = @math.floor(p.z).to_int()
    let bname = @world.biome_at(w.seed, px, pz).name()
    let (temp, moist) = @world.climate_at(w.seed, px, pz)
    let temp_milli = @math.round(clamp_d(temp, 0.0, 1.0) * 1000.0).to_int()
    let moist_milli = @math.round(clamp_d(moist, 0.0, 1.0) * 1000.0).to_int()
    let eff_biome_id = @formal_kernels.biome_hysteresis_step(
      temp_milli,
      moist_milli,
      st.effective_ost_biome,
    )
    st.effective_ost_biome = eff_biome_id
    let eff_name = biome_id_name(eff_biome_id)
    let (sl, covered) = player_eye_sky_light_and_cover(w, p)
    (bname, eff_name, sl, covered, sl <= CAVE_SKY_LIGHT_MAX && covered)
  }
  ignore(has_overhead_cover)
  let max_x_fringe = @world.WORLD_W.to_double() - NIGHT_EDGE_FRINGE_BLOCKS
  let max_z_fringe = @world.WORLD_D.to_double() - NIGHT_EDGE_FRINGE_BLOCKS
  let near_extreme_border = !st.v3_mode_enabled &&
    (
      p.x <= NIGHT_EDGE_FRINGE_BLOCKS ||
      p.x >= max_x_fringe ||
      p.z <= NIGHT_EDGE_FRINGE_BLOCKS ||
      p.z >= max_z_fringe
    )
  let tod = st.sky.tod
  let is_night = st.sky.is_night()
  if is_night || tod >= 0.56 {
    st.has_seen_night = true
  }
  // Where the player is decides the place track (cave or biome zone). It is admitted
  // through the formally proved `@formal_kernels.ost_switch_allowed` kernel (6 s confirm,
  // 20 s standard dwell, 4 s crossfade, rolling 60 s churn caps); crafting, hostiles,
  // teleports, and time of day switch cleanly.
  let target_place_track = if in_cave {
    OST_CAVE_TRACK
  } else {
    ost_zone_track(effective_biome_name)
  }
  let place_track = if st.v3_mode_enabled {
    st.ost_zone_gate.step_formal(
      st.ost_clock_sec,
      target_place_track,
      p.x,
      p.y,
      p.z,
      !in_cave,
    )
  } else {
    st.ost_zone_gate.step(
      st.ost_clock_sec,
      target_place_track,
      p.x,
      p.y,
      p.z,
    )
  }
  let track = if st.open_screen == "crafting" || st.open_screen == "furnace" {
    "ost_06_hands_of_silverfire"
  } else if place_track == OST_CAVE_TRACK {
    OST_CAVE_TRACK
  } else if is_night &&
    (
      st.entities.has_nearby_hostile(p.x, p.y, p.z, 18.0) ||
      near_extreme_border
    ) {
    "ost_09_ripples_at_the_edge_of_sleep"
  } else if tod >= 0.44 && tod < 0.58 {
    "ost_07_turning_of_the_eight_moons"
  } else if tod >= 0.58 {
    "ost_08_astral_midnight"
  } else if tod >= 0.0 &&
    tod < 0.12 &&
    (
      st.has_seen_night ||
      (p.x - 56.5) * (p.x - 56.5) + (p.z - 56.5) * (p.z - 56.5) < 484.0
    ) {
    "ost_10_silver_dawn"
  } else {
    place_track
  }
  (biome_name, effective_biome_name, track, sky_light)
}

///|
const OST_CAVE_TRACK : String = "ost_05_caverns_of_liquid_starlight"

///|
/// Seconds the player must stay in a new biome zone before its music takes over.
const OST_ZONE_DWELL_SEC : Double = 4.5

///|
/// Seconds after a biome-driven music switch before the next one is allowed.
const OST_ZONE_COOLDOWN_SEC : Double = 10.0

///|
/// A move longer than this between two evaluations is a teleport: the zone snaps.
const OST_ZONE_TELEPORT_M : Double = 24.0

///|
/// Biome zone soundtrack for an effective biome name.
fn ost_zone_track(effective_biome_name : String) -> String {
  if effective_biome_name == "Starlight Canyon" {
    "ost_04_starlight_canyon"
  } else if effective_biome_name == "Silverpine Highlands" ||
    effective_biome_name == "Silverpine" {
    "ost_03_silverpine_highlands"
  } else {
    "ost_02_sunlit_moonmeadow"
  }
}

///|
/// Hysteresis for place-driven music (the three biome zones and the cave). A new
/// place takes over only after `OST_ZONE_DWELL_SEC` of unbroken presence (stepping back
/// resets the count) and not within `OST_ZONE_COOLDOWN_SEC` of the previous place-driven
/// switch. The first evaluation, a teleport and a clock that runs backwards take the
/// place at once.
priv struct OstZoneGate {
  mut committed : String
  mut candidate : String
  mut candidate_since : Double
  mut cooldown_until : Double
  mut last_now : Double
  mut last_x : Double
  mut last_y : Double
  mut last_z : Double
  mut switches : Int
  mut last_commit_sec : Double
  mut has_committed : Bool
  switch_ts : FixedArray[Double]
  switch_is_biome : FixedArray[Bool]
  mut switch_hist_len : Int
}

///|
fn OstZoneGate::new() -> OstZoneGate {
  {
    committed: "",
    candidate: "",
    candidate_since: 0.0,
    cooldown_until: 0.0,
    last_now: 0.0,
    last_x: 0.0,
    last_y: 0.0,
    last_z: 0.0,
    switches: 0,
    last_commit_sec: -1000.0,
    has_committed: false,
    switch_ts: FixedArray::make(8, -1000.0),
    switch_is_biome: FixedArray::make(8, false),
    switch_hist_len: 0,
  }
}

///|
/// Forgets the zone (new world, respawn): the next step takes its zone at once.
fn OstZoneGate::reset(self : OstZoneGate) -> Unit {
  self.committed = ""
  self.candidate = ""
  self.cooldown_until = 0.0
  self.last_commit_sec = -1000.0
  self.has_committed = false
  self.switch_hist_len = 0
}

///|
/// Formally proved adaptive OST place-track admission using `@formal_kernels.ost_switch_allowed`
/// (6 s confirm, 20 s standard dwell, 4 s crossfade, rolling 60 s caps `< 3` adaptive / `< 2` biome).
/// World entry, QA teleports (> 24 m), and clock resets snap immediately.
fn OstZoneGate::step_formal(
  self : OstZoneGate,
  now_sec : Double,
  zone : String,
  x : Double,
  y : Double,
  z : Double,
  is_biome_switch : Bool,
) -> String {
  if !(now_sec == now_sec && x == x && y == y && z == z) {
    return if self.committed.length() > 0 { self.committed } else { zone }
  }
  let dx = x - self.last_x
  let dy = y - self.last_y
  let dz = z - self.last_z
  let jumped = dx * dx + dy * dy + dz * dz >
    OST_ZONE_TELEPORT_M * OST_ZONE_TELEPORT_M
  self.last_x = x
  self.last_y = y
  self.last_z = z
  if self.committed.length() == 0 || jumped || now_sec < self.last_now {
    self.committed = zone
    self.candidate = zone
    self.candidate_since = now_sec
    self.last_now = now_sec
    if now_sec < self.last_now {
      self.switch_hist_len = 0
    }
    return zone
  }
  self.last_now = now_sec
  if zone == self.committed {
    self.candidate = zone
    self.candidate_since = now_sec
    return self.committed
  }
  if zone != self.candidate {
    self.candidate = zone
    self.candidate_since = now_sec
    return self.committed
  }
  let confirm_ms = ((now_sec - self.candidate_since) * 1000.0).to_int()
  let elapsed_since_commit_ms = if self.has_committed {
    let dt_ms = ((now_sec - self.last_commit_sec) * 1000.0).to_int()
    if dt_ms < 0 { 0 } else { dt_ms }
  } else {
    60000
  }
  let fade_active = self.has_committed && elapsed_since_commit_ms < 4000
  let mut adaptive_in_60s = 0
  let mut biome_in_60s = 0
  let mut w_idx = 0
  for i = 0; i < self.switch_hist_len; i = i + 1 {
    let ts = self.switch_ts[i]
    if now_sec - ts <= 60.0 && now_sec >= ts {
      self.switch_ts[w_idx] = ts
      self.switch_is_biome[w_idx] = self.switch_is_biome[i]
      w_idx = w_idx + 1
      adaptive_in_60s = adaptive_in_60s + 1
      if self.switch_is_biome[i] {
        biome_in_60s = biome_in_60s + 1
      }
    }
  }
  self.switch_hist_len = w_idx
  if @formal_kernels.ost_switch_allowed(
      elapsed_since_commit_ms,
      confirm_ms,
      false,
      fade_active,
      adaptive_in_60s,
      biome_in_60s,
      is_biome_switch,
    ) {
    self.committed = zone
    self.last_commit_sec = now_sec
    self.has_committed = true
    if self.switch_hist_len < self.switch_ts.length() {
      self.switch_ts[self.switch_hist_len] = now_sec
      self.switch_is_biome[self.switch_hist_len] = is_biome_switch
      self.switch_hist_len = self.switch_hist_len + 1
    }
    self.switches = self.switches + 1
  }
  self.committed
}

///|
/// Returns the place track to play at `now_sec` for a player at `(x, y, z)` whose
/// surroundings ask for `zone`. Calling it again with the same arguments changes nothing.
fn OstZoneGate::step(
  self : OstZoneGate,
  now_sec : Double,
  zone : String,
  x : Double,
  y : Double,
  z : Double,
) -> String {
  if !(now_sec == now_sec && x == x && y == y && z == z) {
    return if self.committed.length() > 0 { self.committed } else { zone }
  }
  let dx = x - self.last_x
  let dy = y - self.last_y
  let dz = z - self.last_z
  let jumped = dx * dx + dy * dy + dz * dz >
    OST_ZONE_TELEPORT_M * OST_ZONE_TELEPORT_M
  self.last_x = x
  self.last_y = y
  self.last_z = z
  if self.committed.length() == 0 || jumped || now_sec < self.last_now {
    self.committed = zone
    self.candidate = zone
    self.candidate_since = now_sec
    self.last_now = now_sec
    return zone
  }
  self.last_now = now_sec
  if zone == self.committed {
    self.candidate = zone
    self.candidate_since = now_sec
    return self.committed
  }
  if zone != self.candidate {
    self.candidate = zone
    self.candidate_since = now_sec
  }
  if now_sec - self.candidate_since >= OST_ZONE_DWELL_SEC &&
    now_sec >= self.cooldown_until {
    self.committed = zone
    self.cooldown_until = now_sec + OST_ZONE_COOLDOWN_SEC
    self.switches = self.switches + 1
  }
  self.committed
}

///|
/// Samples the supporting voxel's block ID directly beneath the player's feet (`P2-groundBlock`),
/// checking the center point first and then the 4 foot AABB corners when overhanging an edge.
fn supporting_ground_block(w : @world.World, p : @physics.Player) -> Int32 {
  let gy = @math.floor(p.y - 0.05).to_int()
  if gy < 0 || gy >= @world.WORLD_H {
    return @world.BLOCK_AIR
  }
  let gx = @math.floor(p.x).to_int()
  let gz = @math.floor(p.z).to_int()
  if gx >= 0 && gx < @world.WORLD_W && gz >= 0 && gz < @world.WORLD_D {
    let center_blk = w.get_block(gx, gy, gz)
    if w.is_solid_at(gx, gy, gz) {
      return center_blk
    }
    let offsets = [(-0.28, -0.28), (0.28, -0.28), (-0.28, 0.28), (0.28, 0.28)]
    for off in offsets {
      let cx = @math.floor(p.x + off.0).to_int()
      let cz = @math.floor(p.z + off.1).to_int()
      if cx >= 0 &&
        cx < @world.WORLD_W &&
        cz >= 0 &&
        cz < @world.WORLD_D &&
        w.is_solid_at(cx, gy, cz) {
        return w.get_block(cx, gy, cz)
      }
    }
    center_blk
  } else {
    @world.BLOCK_AIR
  }
}

///|
fn supporting_ground_block_active(st : EngineState) -> Int32 {
  if st.v3_mode_enabled {
    let p = st.player
    let gy = @math.floor(p.y - 0.05).to_int()
    if gy >= 0 && gy < @world.CHUNK_H {
      let gx = @math.floor(p.x).to_int64()
      let gz = @math.floor(p.z).to_int64()
      match v3_block_at(st, gx, gy, gz) {
        Some(bid) => {
          if @world.block_is_solid(bid) {
            return bid
          }
          let offsets = [
            (-0.28, -0.28),
            (0.28, -0.28),
            (-0.28, 0.28),
            (0.28, 0.28),
          ]
          for off in offsets {
            let cx = @math.floor(p.x + off.0).to_int64()
            let cz = @math.floor(p.z + off.1).to_int64()
            match v3_block_at(st, cx, gy, cz) {
              Some(ob) if @world.block_is_solid(ob) => return ob
              _ => ()
            }
          }
          return bid
        }
        None => ()
      }
    }
  }
  supporting_ground_block(st.world, st.player)
}

///|
fn serialize_hud(st : EngineState) -> String {
  let (v3_hit, ray) = raycast_active_world_v3(st, RAY_MAX_DIST)
  let pv = compute_placement_preview_with_ray(st, ray, v3_hit=Some(v3_hit))
  serialize_hud_with_ray(st, ray, pv, v3_hit=Some(v3_hit))
}

///|
fn serialize_hud_with_ray(
  st : EngineState,
  ray : @physics.RayHit,
  pv : PlacementPreview,
  v3_hit? : V3RayHit? = None,
) -> String {
  let p = st.player
  let w = st.world
  let v = st.vitals
  let eye_y = p.y + EYE_HEIGHT
  let slot = normalize_slot(p.selected_slot)
  let (block_id, block_name, sel_key, sel_count, sel_dur, sel_max_dur) = selected_slot_info(
    st,
  )
  let buf = StringBuilder(capacity=2400)
  buf.write_string("{\"x\":")
  write_json_num3(buf, p.x)
  buf.write_string(",\"y\":")
  write_json_num3(buf, p.y)
  buf.write_string(",\"z\":")
  write_json_num3(buf, p.z)
  buf.write_string(",\"eyeY\":")
  write_json_num3(buf, eye_y)
  buf.write_string(",\"yaw\":")
  write_json_num3(buf, p.yaw)
  buf.write_string(",\"pitch\":")
  write_json_num3(buf, p.pitch)
  buf.write_string(",\"onGround\":")
  buf.write_string(if p.on_ground { "true" } else { "false" })
  buf.write_string(",\"inWater\":")
  buf.write_string(if p.in_water { "true" } else { "false" })
  buf.write_string(",\"eye_in_water\":")
  buf.write_string(if p.eye_in_water { "true" } else { "false" })
  buf.write_string(",\"flying\":")
  buf.write_string(if p.flying { "true" } else { "false" })
  buf.write_string(",\"sprinting\":")
  buf.write_string(if p.sprinting { "true" } else { "false" })
  buf.write_string(",\"sneaking\":")
  buf.write_string(if p.sneaking { "true" } else { "false" })
  buf.write_string(",\"slot\":")
  write_int(buf, slot)
  buf.write_string(",\"blockId\":")
  write_int(buf, block_id)
  buf.write_string(",\"blockName\":")
  write_json_str(buf, block_name)
  buf.write_string(",\"broken\":")
  write_int(buf, p.blocks_broken)
  buf.write_string(",\"placed\":")
  write_int(buf, p.blocks_placed)
  buf.write_string(",\"dirty\":")
  write_int(buf, w.dirty_count())
  buf.write_string(",\"tod\":")
  write_json_num3(buf, st.sky.tod)
  let (hud_bx, hud_bz, hud_px, hud_pz) = match v3_hit {
    Some(vh) if vh.hit => (vh.bx, vh.bz, vh.px, vh.pz)
    _ =>
      (
        ray.bx.to_int64(),
        ray.bz.to_int64(),
        ray.px.to_int64(),
        ray.pz.to_int64(),
      )
  }
  buf.write_string(",\"hit\":")
  buf.write_string(if ray.hit { "true" } else { "false" })
  buf.write_string(",\"bx\":")
  buf.write_string(hud_bx.to_string())
  buf.write_string(",\"by\":")
  write_int(buf, ray.by)
  buf.write_string(",\"bz\":")
  buf.write_string(hud_bz.to_string())
  buf.write_string(",\"px\":")
  buf.write_string(hud_px.to_string())
  buf.write_string(",\"py\":")
  write_int(buf, ray.py)
  buf.write_string(",\"pz\":")
  buf.write_string(hud_pz.to_string())
  buf.write_string(",\"hitBlock\":")
  write_int(buf, ray.block_id)
  // v2 HUD fields (`design.md` §3)
  buf.write_string(",\"health\":")
  write_int(buf, v.health)
  buf.write_string(",\"hunger\":")
  write_int(buf, v.hunger)
  buf.write_string(",\"oxygen\":")
  write_int(buf, v.oxygen)
  buf.write_string(",\"mode\":")
  write_json_str(buf, st.mode.to_name())
  buf.write_string(",\"difficulty\":")
  write_json_str(buf, st.difficulty.to_name())
  buf.write_string(",\"dead\":")
  buf.write_string(if v.dead { "true" } else { "false" })
  buf.write_string(",\"deathCause\":")
  write_json_str(buf, v.death_cause)
  buf.write_string(",\"lunarPhase\":")
  write_int(buf, st.sky.lunar_phase)
  buf.write_string(",\"dayLengthS\":")
  write_int(buf, st.sky.day_length_s)
  buf.write_string(",\"dayLengthError\":")
  write_json_str(buf, st.last_day_length_error)
  buf.write_string(",\"v3ResidentChunks\":")
  write_int(buf, st.v3_streamer.resident_count())
  buf.write_string(",\"v3PendingLoads\":")
  write_int(
    buf,
    if st.v3_mode_enabled { st.v3_streamer.pending_load_count() } else { 0 },
  )
  buf.write_string(",\"v3RenderThreadGenCalls\":")
  write_int(buf, live_render_thread_gen_count())
  buf.write_string(",\"v3WorkerGenCompletions\":")
  write_int(buf, live_worker_gen_completed_count())
  let (shrine_mask, shrine_beacon_y) = compute_shrine_pillar_info(w)
  buf.write_string(",\"shrinePillarMask\":")
  write_int(buf, shrine_mask)
  buf.write_string(",\"shrineBeaconY\":")
  write_json_num3(buf, shrine_beacon_y)
  buf.write_string(",\"v3AllocClean\":")
  buf.write_string(if st.v3_alloc_tracker.is_clean() { "true" } else { "false" })
  buf.write_string(",\"v3LastFrameAllocs\":")
  write_int(buf, st.v3_alloc_tracker.last_frame_allocs())
  buf.write_string(",\"v3MaxFrameAllocs\":")
  write_int(buf, st.v3_alloc_tracker.max_frame_allocs())
  buf.write_string(",\"v3CheckedFrames\":")
  write_int(buf, st.v3_alloc_tracker.checked_frames())
  buf.write_string(",\"v3Mode\":")
  buf.write_string(if st.v3_mode_enabled { "true" } else { "false" })
  buf.write_string(",\"v3BloomActive\":")
  buf.write_string(if st.v3_bloom.is_bloom_pass_active() { "true" } else { "false" })
  buf.write_string(",\"v3BatchDraws\":")
  write_int(buf, st.v3_batcher.draw_call_count())
  buf.write_string(",\"v3SpawnRuleCount\":")
  write_int(buf, st.v3_spawn_defs.rules.length())
  buf.write_string(",\"breakStage\":")
  write_int(buf, st.mining.stage)
  buf.write_string(",\"selectedItem\":")
  write_json_str(buf, sel_key)
  buf.write_string(",\"selectedCount\":")
  write_int(buf, sel_count)
  buf.write_string(",\"selectedDurability\":")
  write_int(buf, sel_dur)
  buf.write_string(",\"selectedMaxDurability\":")
  write_int(buf, sel_max_dur)
  buf.write_string(",\"openScreen\":")
  write_json_str(buf, st.open_screen)
  let (biome_name, effective_biome_name, ost_track, sky_light) = compute_ost_track(
    st,
  )
  let ground_block = supporting_ground_block_active(st)
  buf.write_string(",\"biome\":")
  write_json_str(buf, biome_name)
  buf.write_string(",\"effectiveBiome\":")
  write_json_str(buf, effective_biome_name)
  buf.write_string(",\"skyLight\":")
  write_int(buf, sky_light)
  buf.write_string(",\"ostTrack\":")
  write_json_str(buf, ost_track)
  buf.write_string(",\"groundBlock\":")
  write_int(buf, ground_block)
  buf.write_string(",\"voxelDirtyGen\":")
  write_int(buf, st.voxel_dirty_gen)
  buf.write_string(",\"dirtyChunkCount\":")
  write_int(buf, popcount_u64(st.dirty_chunk_mask))
  buf.write_string(",\"inputEpoch\":")
  write_int(buf, st.nav_epoch)
  buf.write_string(",\"seed\":")
  write_json_str(buf, seed_to_string_cached(w.seed))
  buf.write_string(",\"worldId\":")
  write_json_str(buf, st.world_id)
  buf.write_string(",\"worldName\":")
  write_json_str(buf, st.world_name)
  buf.write_string(",\"pendingLoot\":")
  write_int(buf, st.entities.pending_loot.length())
  buf.write_string(",\"hudMessage\":")
  write_json_str(buf, st.hud_message)
  buf.write_string(",\"hudMessageSeq\":")
  write_int(buf, st.hud_message_seq)
  buf.write_string(",\"placePreview\":")
  write_placement_preview_json(buf, pv)
  buf.write_string(",\"shrineBearing\":")
  buf.write_string(if st.shrine_bearing_enabled { "true" } else { "false" })
  buf.write_string(",\"shrineTarget\":")
  write_shrine_target_json(buf, st)
  buf.write_string(",\"beaconTarget\":")
  write_json_str(buf, st.active_beacon_target)
  buf.write_string(",\"outpostCount\":")
  write_int(buf, st.outposts.length())
  buf.write_string(",\"captionsEnabled\":")
  buf.write_string(if st.captions_enabled { "true" } else { "false" })
  buf.write_string(",\"captions\":")
  write_captions_json(buf, st.captions)
  buf.write_string(",\"lastAttackOutcome\":")
  write_json_str(buf, st.last_attack_outcome)
  buf.write_string(",\"combatLocked\":")
  buf.write_string(if st.combat_press_locked { "true" } else { "false" })
  buf.write_string(",\"discoveriesClaimed\":")
  write_int(buf, st.discoveries_claimed)
  buf.write_string(",\"shrineWorkshopRestored\":")
  buf.write_string(if st.shrine_workshop_restored { "true" } else { "false" })
  buf.write_string(",\"atShrineWorkshop\":")
  buf.write_string(if player_at_shrine_workshop(st) { "true" } else { "false" })
  let (st_active, st_ox, st_oz, st_dx, st_dz, st_rem) = st.entities.active_stalker_telegraph()
  let (st_dir_label, st_arrow) = if st_active {
    @audio_kernel.caption_relative_direction(
      p.x,
      p.z,
      p.yaw,
      st_ox,
      st_oz,
    )
  } else {
    ("none", "")
  }
  buf.write_string(",\"stalkerStrike\":{\"active\":")
  buf.write_string(if st_active { "true" } else { "false" })
  buf.write_string(",\"originX\":")
  write_json_num3(buf, st_ox)
  buf.write_string(",\"originZ\":")
  write_json_num3(buf, st_oz)
  buf.write_string(",\"dirX\":")
  write_json_num3(buf, st_dx)
  buf.write_string(",\"dirZ\":")
  write_json_num3(buf, st_dz)
  buf.write_string(",\"direction\":")
  write_json_str(buf, st_dir_label)
  buf.write_string(",\"arrow\":")
  write_json_str(buf, st_arrow)
  buf.write_string(",\"remainingMs\":")
  write_int(buf, st_rem)
  buf.write_char('}')
  write_moonglow_hud(buf, st)
  write_prospector_hud(buf, st)
  buf.write_char('}')
  buf.to_string()
}

///|
fn write_moonglow_hud(buf : StringBuilder, st : EngineState) -> Unit {
  let ((sox, soy, soz), (lox, loy, loz)) = @render_particles.moonglow_orbit(
    st.moonglows.phase,
  )
  let solar_yaw = wrap_yaw_rad(
    st.moonglows.phase * @render_particles.MOONGLOW_ORBIT_OMEGA,
  )
  let lunar_yaw = wrap_yaw_rad(solar_yaw + PI_RAD)
  buf.write_string(",\"moonglowSolar\":[")
  write_json_num3(buf, st.moonglows.cx + sox)
  buf.write_char(',')
  write_json_num3(buf, st.moonglows.cy + soy)
  buf.write_char(',')
  write_json_num3(buf, st.moonglows.cz + soz)
  buf.write_string(",1,")
  write_json_num3(buf, solar_yaw)
  buf.write_string("],\"moonglowLunar\":[")
  write_json_num3(buf, st.moonglows.cx + lox)
  buf.write_char(',')
  write_json_num3(buf, st.moonglows.cy + loy)
  buf.write_char(',')
  write_json_num3(buf, st.moonglows.cz + loz)
  buf.write_string(",1,")
  write_json_num3(buf, lunar_yaw)
  buf.write_char(']')
}

///|
fn has_valid_block_at(
  st : EngineState,
  pos : @survival.BlockPos,
  expected_block : Int32,
) -> Bool {
  pos.x >= 0 &&
  pos.x < @world.WORLD_W &&
  pos.y >= 0 &&
  pos.y < @world.WORLD_H &&
  pos.z >= 0 &&
  pos.z < @world.WORLD_D &&
  st.world.get_block(pos.x, pos.y, pos.z) == expected_block
}

///|
fn is_within_reach(p : @physics.Player, pos : @survival.BlockPos) -> Bool {
  let dx = pos.x.to_double() + 0.5 - p.x
  let dy = pos.y.to_double() + 0.5 - (p.y + EYE_HEIGHT)
  let dz = pos.z.to_double() + 0.5 - p.z
  let max_r = RAY_MAX_DIST + 1.0
  dx * dx + dy * dy + dz * dz <= max_r * max_r
}

///|
fn has_active_crafting_table(st : EngineState) -> Bool {
  if st.vitals.dead || st.open_screen != "crafting" {
    return false
  }
  if st.v3_mode_enabled {
    return match st.v3_open_pos {
      Some(vpos) =>
        v3_has_valid_block_at(st, vpos, @world.BLOCK_CRAFTING_TABLE) &&
        v3_is_within_reach(st.player, vpos)
      None => false
    }
  }
  match st.open_pos {
    Some(pos) =>
      has_valid_block_at(st, pos, @world.BLOCK_CRAFTING_TABLE) &&
      is_within_reach(st.player, pos)
    None => false
  }
}

///|
/// Attempts merge-first world item drops, falling back to player inventory if requested (`P0-3`).
/// Returns any drops that still could not be placed.
fn emit_drops_conserving(
  st : EngineState,
  drops : Array[@survival.ItemDrop],
  fallback_to_inv : Bool,
) -> Array[@survival.ItemDrop] {
  let unplaced = st.entities.spawn_drops_or_merge(drops)
  if !fallback_to_inv || unplaced.is_empty() {
    return unplaced
  }
  let still_unplaced : Array[@survival.ItemDrop] = []
  for d in unplaced {
    let rem = st.inv.restore_overflow_stack(
      d.item,
      d.count,
      durability=d.durability,
    )
    if rem > 0 {
      still_unplaced.push({
        item: d.item,
        count: rem,
        durability: d.durability,
        x: d.x,
        y: d.y,
        z: d.z,
      })
    }
  }
  still_unplaced
}

///|
/// Places `drops` into player inventory first, then merges/spawns any remainder into the world pool (`P0-3`/`P0-4`).
fn emit_drops_inv_first(
  st : EngineState,
  drops : Array[@survival.ItemDrop],
) -> Array[@survival.ItemDrop] {
  let overflow : Array[@survival.ItemDrop] = []
  for d in drops {
    if d.count <= 0 {
      continue
    }
    let rem = st.inv.add_item(d.item, d.count, durability=d.durability)
    if rem > 0 {
      overflow.push({
        item: d.item,
        count: rem,
        durability: d.durability,
        x: d.x,
        y: d.y,
        z: d.z,
      })
    }
  }
  if overflow.is_empty() {
    []
  } else {
    st.entities.spawn_drops_or_merge(overflow)
  }
}

///|
const MAX_PENDING_LOOT_QUEUE : Int32 = 1024

///|
/// Pure non-mutating capacity pre-check for atomic discovery reward delivery (`SCG-013`, `SCG-014`).
/// Returns `true` iff at least one reward item can be delivered immediately into inventory or the
/// world item pool (rejecting when BOTH 36 inventory slots and 256 world item slots are completely
/// full with incompatible stacks) AND every remaining overflow stack fits within the durable
/// `pending_loot` queue capacity (`<= 1024`), guaranteeing zero discarded reward items.
fn can_deliver_discovery_rewards(
  st : EngineState,
  drops : Array[@survival.ItemDrop],
) -> Bool {
  let mut inv_empty = 0
  let slot_room : FixedArray[Int32] = FixedArray::make(
    @survival.INVENTORY_SLOTS,
    0,
  )
  let slot_item : FixedArray[@survival.ItemId?] = FixedArray::make(
    @survival.INVENTORY_SLOTS,
    None,
  )
  for i in 0..<@survival.INVENTORY_SLOTS {
    match st.inv.slots[i] {
      Empty => inv_empty = inv_empty + 1
      Stack(it, cnt, _) => {
        let max_s = it.max_stack()
        if max_s > 1 && cnt < max_s {
          slot_item[i] = Some(it)
          slot_room[i] = max_s - cnt
        }
      }
    }
  }
  let mut inv_absorbed = 0
  let overflow : Array[@survival.ItemDrop] = []
  for d in drops {
    if d.count <= 0 {
      continue
    }
    let max_s = d.item.max_stack().max(1)
    let mut rem = d.count
    if max_s > 1 {
      for i in 0..<@survival.INVENTORY_SLOTS {
        if rem <= 0 {
          break
        }
        match slot_item[i] {
          Some(it) if it == d.item && slot_room[i] > 0 => {
            let take = if rem < slot_room[i] { rem } else { slot_room[i] }
            slot_room[i] = slot_room[i] - take
            rem = rem - take
            inv_absorbed = inv_absorbed + take
          }
          _ => ()
        }
      }
    }
    while rem > 0 && inv_empty > 0 {
      let take = if rem > max_s { max_s } else { rem }
      inv_empty = inv_empty - 1
      rem = rem - take
      inv_absorbed = inv_absorbed + take
    }
    while rem > 0 {
      let put = if rem > max_s { max_s } else { rem }
      overflow.push({
        item: d.item,
        count: put,
        durability: d.durability,
        x: d.x,
        y: d.y,
        z: d.z,
      })
      rem = rem - put
    }
  }
  if overflow.is_empty() {
    return true
  }
  let mut pool_free = (@entities.MAX_ITEMS - st.entities.item_count).max(0)
  let ent_room : FixedArray[Int32] = FixedArray::make(@entities.MAX_ITEMS, 0)
  for i in 0..<@entities.MAX_ITEMS {
    match st.entities.items[i] {
      Some(ent) => {
        let max_s = ent.item.max_stack()
        if max_s > 1 && ent.count < max_s {
          ent_room[i] = max_s - ent.count
        }
      }
      None => ()
    }
  }
  let r2 = @entities.ITEM_MERGE_RADIUS * @entities.ITEM_MERGE_RADIUS
  let mut pool_absorbed = 0
  let mut need_pending = 0
  for od in overflow {
    let mut rem = od.count
    let max_s = od.item.max_stack()
    if max_s > 1 {
      for i in 0..<@entities.MAX_ITEMS {
        if rem <= 0 {
          break
        }
        if ent_room[i] <= 0 {
          continue
        }
        match st.entities.items[i] {
          Some(ent) if ent.item == od.item && ent.durability == od.durability => {
            let dx = ent.x - od.x
            let dy = ent.y - od.y
            let dz = ent.z - od.z
            if dx * dx + dy * dy + dz * dz <= r2 {
              let take = if rem < ent_room[i] { rem } else { ent_room[i] }
              ent_room[i] = ent_room[i] - take
              rem = rem - take
              pool_absorbed = pool_absorbed + take
            }
          }
          _ => ()
        }
      }
    }
    if rem > 0 {
      if pool_free > 0 {
        pool_free = pool_free - 1
        pool_absorbed = pool_absorbed + rem
      } else {
        need_pending = need_pending + 1
      }
    }
  }
  if inv_absorbed == 0 && pool_absorbed == 0 {
    return false
  }
  st.entities.pending_loot.length() + need_pending <= MAX_PENDING_LOOT_QUEUE
}

///|
/// Delivers `drops` into inventory first, then spawns or durably queues any remaining stacks
/// into `st.entities.pending_loot` via `@formal_kernels.loot_pool_queue_step` (zero discarded items).
fn emit_drops_inv_or_queue(
  st : EngineState,
  drops : Array[@survival.ItemDrop],
) -> (Int32, Int32) {
  let mut inv_added = 0
  let overflow : Array[@survival.ItemDrop] = []
  for d in drops {
    if d.count <= 0 {
      continue
    }
    let rem = st.inv.add_item(d.item, d.count, durability=d.durability)
    inv_added = inv_added + (d.count - rem)
    if rem > 0 {
      overflow.push({
        item: d.item,
        count: rem,
        durability: d.durability,
        x: d.x,
        y: d.y,
        z: d.z,
      })
    }
  }
  let queued = if overflow.is_empty() {
    0
  } else {
    st.entities.spawn_drops_or_queue(overflow)
  }
  (inv_added, queued)
}

///|
/// Collects all item drops that breaking a chest or furnace at `(bx, by, bz)` would produce,
/// without mutating the container or world (`P0-3`/`P0-4`).
fn collect_container_break_drops(
  st : EngineState,
  block_id : Int32,
  bx : Int32,
  by : Int32,
  bz : Int32,
  include_block_drop : Bool,
  v3_pos? : V3BlockPos? = None,
) -> Array[@survival.ItemDrop] {
  if st.v3_mode_enabled {
    let vpos : V3BlockPos = match v3_pos {
      Some(vp) => vp
      None => { x: bx.to_int64(), y: by, z: bz.to_int64(), }
    }
    let x = vpos.x.to_double() + 0.5
    let y = vpos.y.to_double() + 0.5
    let z = vpos.z.to_double() + 0.5
    let drops : Array[@survival.ItemDrop] = []
    if block_id == @world.BLOCK_CHEST {
      match st.v3_chests.get(vpos) {
        Some(c) =>
          for i in 0..<@survival.CHEST_SLOTS {
            match c.slots[i] {
              Stack(it, cnt, dur) if cnt > 0 =>
                drops.push({ item: it, count: cnt, durability: dur, x, y, z, })
              _ => ()
            }
          }
        None => ()
      }
      if include_block_drop {
        drops.push({ item: @survival.Chest, count: 1, durability: 0, x, y, z, })
      }
    } else if block_id == @world.BLOCK_FURNACE {
      match st.v3_furnaces.get(vpos) {
        Some(f) => {
          match f.input {
            Stack(it, cnt, dur) if cnt > 0 =>
              drops.push({ item: it, count: cnt, durability: dur, x, y, z, })
            _ => ()
          }
          match f.fuel {
            Stack(it, cnt, dur) if cnt > 0 =>
              drops.push({ item: it, count: cnt, durability: dur, x, y, z, })
            _ => ()
          }
          match f.output {
            Stack(it, cnt, dur) if cnt > 0 =>
              drops.push({ item: it, count: cnt, durability: dur, x, y, z, })
            _ => ()
          }
        }
        None => ()
      }
      if include_block_drop {
        drops.push({ item: @survival.Furnace, count: 1, durability: 0, x, y, z, })
      }
    }
    return drops
  }
  let pos : @survival.BlockPos = { x: bx, y: by, z: bz, }
  let x = bx.to_double() + 0.5
  let y = by.to_double() + 0.5
  let z = bz.to_double() + 0.5
  let drops : Array[@survival.ItemDrop] = []
  if block_id == @world.BLOCK_CHEST {
    match st.chests.chests.get(pos) {
      Some(c) =>
        for i in 0..<@survival.CHEST_SLOTS {
          match c.slots[i] {
            Stack(it, cnt, dur) if cnt > 0 =>
              drops.push({ item: it, count: cnt, durability: dur, x, y, z, })
            _ => ()
          }
        }
      None => ()
    }
    if include_block_drop {
      drops.push({ item: @survival.Chest, count: 1, durability: 0, x, y, z, })
    }
  } else if block_id == @world.BLOCK_FURNACE {
    match st.furnaces.furnaces.get(pos) {
      Some(f) => {
        match f.input {
          Stack(it, cnt, dur) if cnt > 0 =>
            drops.push({ item: it, count: cnt, durability: dur, x, y, z, })
          _ => ()
        }
        match f.fuel {
          Stack(it, cnt, dur) if cnt > 0 =>
            drops.push({ item: it, count: cnt, durability: dur, x, y, z, })
          _ => ()
        }
        match f.output {
          Stack(it, cnt, dur) if cnt > 0 =>
            drops.push({ item: it, count: cnt, durability: dur, x, y, z, })
          _ => ()
        }
        if f.alloy_primed {
          drops.push({
            item: @survival.IronIngot,
            count: 1,
            durability: 0,
            x,
            y,
            z,
          })
        }
      }
      None => ()
    }
    if include_block_drop {
      drops.push({ item: @survival.Furnace, count: 1, durability: 0, x, y, z, })
    }
  }
  drops
}

///|
/// Exact zero-mutation preflight verifying whether `st.inv` (filled first) plus free/mergeable
/// world dropped-item slots can hold 100% of `drops` (`P0-3`/`P0-4`).
fn can_fit_drops_in_inv_and_world(
  st : EngineState,
  drops : Array[@survival.ItemDrop],
) -> Bool {
  if drops.is_empty() {
    return true
  }
  // 1. Virtual copy of player inventory slots (36 slots)
  let v_inv : Array[@survival.Slot] = Array::make(
    @survival.INVENTORY_SLOTS,
    Empty,
  )
  for i in 0..<@survival.INVENTORY_SLOTS {
    v_inv[i] = st.inv.slots[i]
  }
  // 2. Virtual remaining merge capacity of existing world item slots (256 slots)
  let w_rem_space : Array[Int32] = Array::make(@entities.MAX_ITEMS, 0)
  for i in 0..<@entities.MAX_ITEMS {
    match st.entities.items[i] {
      Some(ent) => {
        let max_s = ent.item.max_stack()
        if max_s > 1 && ent.count < max_s {
          w_rem_space[i] = max_s - ent.count
        }
      }
      None => ()
    }
  }
  let mut free_world_slots = @entities.MAX_ITEMS - st.entities.item_count
  if free_world_slots < 0 {
    free_world_slots = 0
  }
  // Track virtual newly-allocated world slots: (item, dur, x, y, z, rem_space)
  let new_world : Array[
    (@survival.ItemId, Int32, Double, Double, Double, Int32),
  ] = []
  let r2 = @entities.ITEM_MERGE_RADIUS * @entities.ITEM_MERGE_RADIUS

  for d in drops {
    if d.count <= 0 {
      continue
    }
    let max_s = d.item.max_stack()
    let mut rem = d.count
    // Pass 1: spill into player inventory (existing stacks first, then empty slots)
    if max_s > 1 {
      for i in 0..<@survival.INVENTORY_SLOTS {
        if rem <= 0 {
          break
        }
        match v_inv[i] {
          Stack(it, cnt, dur) if it == d.item &&
            dur == d.durability &&
            cnt < max_s => {
            let space = max_s - cnt
            let add = if rem < space { rem } else { space }
            v_inv[i] = Stack(it, cnt + add, dur)
            rem = rem - add
          }
          _ => ()
        }
      }
    }
    for i in 0..<@survival.INVENTORY_SLOTS {
      if rem <= 0 {
        break
      }
      match v_inv[i] {
        Empty => {
          let put = if rem > max_s { max_s } else { rem }
          v_inv[i] = Stack(d.item, put, d.durability)
          rem = rem - put
        }
        _ => ()
      }
    }
    // Pass 2: merge into compatible existing world dropped items within ITEM_MERGE_RADIUS
    if rem > 0 && max_s > 1 {
      for i in 0..<@entities.MAX_ITEMS {
        if rem <= 0 {
          break
        }
        if w_rem_space[i] > 0 {
          match st.entities.items[i] {
            Some(ent) if ent.item == d.item && ent.durability == d.durability => {
              let dx = ent.x - d.x
              let dy = ent.y - d.y
              let dz = ent.z - d.z
              if dx * dx + dy * dy + dz * dz <= r2 {
                let add = if rem < w_rem_space[i] {
                  rem
                } else {
                  w_rem_space[i]
                }
                w_rem_space[i] = w_rem_space[i] - add
                rem = rem - add
              }
            }
            _ => ()
          }
        }
      }
      // Also merge into newly allocated virtual world slots within radius
      for j in 0..<new_world.length() {
        if rem <= 0 {
          break
        }
        let (nit, ndur, nx, ny, nz, nspace) = new_world[j]
        if nspace > 0 && nit == d.item && ndur == d.durability {
          let dx = nx - d.x
          let dy = ny - d.y
          let dz = nz - d.z
          if dx * dx + dy * dy + dz * dz <= r2 {
            let add = if rem < nspace { rem } else { nspace }
            new_world[j] = (nit, ndur, nx, ny, nz, nspace - add)
            rem = rem - add
          }
        }
      }
    }
    // Pass 3: allocate free world slots
    while rem > 0 && free_world_slots > 0 {
      let put = if rem > max_s { max_s } else { rem }
      free_world_slots = free_world_slots - 1
      new_world.push((d.item, d.durability, d.x, d.y, d.z, max_s - put))
      rem = rem - put
    }
    if rem > 0 {
      return false
    }
  }
  true
}

///|
/// Preflights breaking a chest or furnace so container contents are never deleted at capacity (`P0-3`/`P0-4`).
fn can_break_container_safely(
  st : EngineState,
  block_id : Int32,
  bx : Int32,
  by : Int32,
  bz : Int32,
  v3_pos? : V3BlockPos? = None,
) -> Bool {
  if block_id != @world.BLOCK_CHEST && block_id != @world.BLOCK_FURNACE {
    return true
  }
  let include_block_drop = if @survival.mode_drops_blocks(st.mode) {
    let slot = normalize_slot(st.player.selected_slot)
    let (_, tier_ok) = @survival.calc_break_time(block_id, st.inv.slots[slot])
    tier_ok
  } else {
    false
  }
  let drops = collect_container_break_drops(
    st, block_id, bx, by, bz, include_block_drop, v3_pos~,
  )
  if !st.v3_mode_enabled && @survival.mode_drops_blocks(st.mode) {
    for drop in @survival.attached_torch_drops(st.world, bx, by, bz) {
      drops.push(drop)
    }
  }
  can_fit_drops_in_inv_and_world(st, drops)
}

///|
fn refuse_full_container_break(st : EngineState, block_id : Int32) -> Unit {
  let label = if block_id == @world.BLOCK_FURNACE { "furnace" } else { "chest" }
  st.set_hud_message(
    "Cannot break " + label + ": inventory and world item pool are full",
  )
  st.mining.reset()
  st.break_held = false
}

///|
fn v3_get_or_create_chest(
  st : EngineState,
  pos : V3BlockPos,
) -> @survival.Container {
  match st.v3_chests.get(pos) {
    Some(c) => c
    None => {
      let c = @survival.Container::new()
      st.v3_chests[pos] = c
      c
    }
  }
}

///|
fn v3_get_or_create_furnace(
  st : EngineState,
  pos : V3BlockPos,
) -> @survival.Furnace {
  match st.v3_furnaces.get(pos) {
    Some(f) => f
    None => {
      let f = @survival.Furnace::new()
      st.v3_furnaces[pos] = f
      f
    }
  }
}

///|
fn v3_has_valid_block_at(
  st : EngineState,
  pos : V3BlockPos,
  expected_block : Int32,
) -> Bool {
  v3_block_at(st, pos.x, pos.y, pos.z) == Some(expected_block)
}

///|
fn v3_is_within_reach(p : @physics.Player, pos : V3BlockPos) -> Bool {
  let dx = pos.x.to_double() + 0.5 - p.x
  let dy = pos.y.to_double() + 0.5 - (p.y + EYE_HEIGHT)
  let dz = pos.z.to_double() + 0.5 - p.z
  let max_r = RAY_MAX_DIST + 1.0
  dx * dx + dy * dy + dz * dz <= max_r * max_r
}

///|
fn v3_voxel_overlaps_player(
  p : @physics.Player,
  bx : Int64,
  by : Int32,
  bz : Int64,
) -> Bool {
  let min_x = bx.to_double()
  let min_y = by.to_double()
  let min_z = bz.to_double()
  p.x + 0.30 > min_x &&
  p.x - 0.30 < min_x + 1.0 &&
  p.z + 0.30 > min_z &&
  p.z - 0.30 < min_z + 1.0 &&
  p.y + 1.8 > min_y &&
  p.y < min_y + 1.0
}

///|
fn handle_broken_container_drops(
  st : EngineState,
  broken_id : Int32,
  bx : Int32,
  by : Int32,
  bz : Int32,
  v3_pos? : V3BlockPos? = None,
) -> Unit {
  if st.v3_mode_enabled {
    let vpos : V3BlockPos = match v3_pos {
      Some(vp) => vp
      None => { x: bx.to_int64(), y: by, z: bz.to_int64(), }
    }
    if broken_id == @world.BLOCK_CHEST {
      match st.v3_chests.get(vpos) {
        Some(c) => {
          st.v3_chests.remove(vpos)
          let drops = c.drain_as_drops(
            vpos.x.to_double() + 0.5,
            vpos.y.to_double() + 0.5,
            vpos.z.to_double() + 0.5,
          )
          let _ = emit_drops_inv_first(st, drops)
        }
        None => ()
      }
      match st.v3_open_pos {
        Some(op) if op == vpos => {
          st.open_screen = ""
          st.open_pos = None
          st.v3_open_pos = None
        }
        _ => ()
      }
    } else if broken_id == @world.BLOCK_FURNACE {
      match st.v3_furnaces.get(vpos) {
        Some(f) => {
          st.v3_furnaces.remove(vpos)
          let drops = f.drain_as_drops(
            vpos.x.to_double() + 0.5,
            vpos.y.to_double() + 0.5,
            vpos.z.to_double() + 0.5,
          )
          let _ = emit_drops_inv_first(st, drops)
        }
        None => ()
      }
      match st.v3_open_pos {
        Some(op) if op == vpos => {
          st.open_screen = ""
          st.open_pos = None
          st.v3_open_pos = None
        }
        _ => ()
      }
    } else if broken_id == @world.BLOCK_DOOR {
      st.v3_door_open.remove(vpos)
    } else if broken_id == @world.BLOCK_CRAFTING_TABLE {
      match st.v3_open_pos {
        Some(op) if op == vpos => {
          st.open_screen = ""
          st.open_pos = None
          st.v3_open_pos = None
        }
        _ => ()
      }
    }
    return
  }
  if broken_id == @world.BLOCK_CHEST {
    let pos : @survival.BlockPos = { x: bx, y: by, z: bz, }
    let _ = emit_drops_inv_first(st, st.chests.remove_and_drop(pos))
    match st.open_pos {
      Some(op) if op == pos => {
        st.open_screen = ""
        st.open_pos = None
      }
      _ => ()
    }
  } else if broken_id == @world.BLOCK_FURNACE {
    let pos : @survival.BlockPos = { x: bx, y: by, z: bz, }
    let _ = emit_drops_inv_first(st, st.furnaces.remove_and_drop(pos))
    match st.open_pos {
      Some(op) if op == pos => {
        st.open_screen = ""
        st.open_pos = None
      }
      _ => ()
    }
  } else if broken_id == @world.BLOCK_CRAFTING_TABLE {
    let pos : @survival.BlockPos = { x: bx, y: by, z: bz, }
    match st.open_pos {
      Some(op) if op == pos => {
        st.open_screen = ""
        st.open_pos = None
      }
      _ => ()
    }
  }
}

///|
/// Unified block-break completion handler (`P1-6`): updates counter, drops containers,
/// spawns block loot with merge/conservation, and emits the mining audio cue.
fn complete_block_break(
  st : EngineState,
  broken : Int32,
  bx : Int32,
  by : Int32,
  bz : Int32,
  drops : Array[@survival.ItemDrop],
  v3_pos? : V3BlockPos? = None,
) -> Unit {
  st.player.blocks_broken = st.player.blocks_broken + 1
  st.observe_prospector_mining(broken, drops)
  handle_broken_container_drops(st, broken, bx, by, bz, v3_pos~)
  if !drops.is_empty() {
    if broken == @world.BLOCK_CHEST || broken == @world.BLOCK_FURNACE {
      let _ = emit_drops_inv_first(st, drops)
    } else {
      let _ = emit_drops_conserving(st, drops, true)
    }
  }
  let (ax, ay, az) = match v3_pos {
    Some(vp) if st.v3_mode_enabled =>
      (vp.x.to_double() + 0.5, vp.y.to_double() + 0.5, vp.z.to_double() + 0.5)
    _ => (bx.to_double() + 0.5, by.to_double() + 0.5, bz.to_double() + 0.5)
  }
  st.push_audio(mine_cue_for_block(broken), ax, ay, az)
}

///|
/// v1 export 1: Initialize Creative world from 32-bit `seed` and return HUD JSON.
#export_name("mc_init")
pub fn mc_init(seed : Int32) -> String {
  let s64 = seed.to_int64().reinterpret_as_uint64()
  let st = create_engine_state(s64, Creative, Moonmeadow)
  engine_state.val = Some(st)
  browser_host_boot()
  refresh_browser_world_list(false)
  serialize_hud(st)
}

///|
/// v2 export 1: Create a new Survival (`mode=0`) or Creative (`mode=1`) world with full 64-bit seed (`SC2-001`, `SC2-010`).
#export_name("mc_new_world")
pub fn mc_new_world(
  seed_hi : Int32,
  seed_lo : Int32,
  mode : Int32,
  difficulty : Int32,
) -> String {
  initialize_world(seed_hi, seed_lo, mode, difficulty, false)
}

///|
/// Start a new world from the play menu, with the Prospector's Camp in Survival.
#export_name("mc_new_world_with_journey")
pub fn mc_new_world_with_journey(
  seed_hi : Int32,
  seed_lo : Int32,
  mode : Int32,
  difficulty : Int32,
) -> String {
  initialize_world(seed_hi, seed_lo, mode, difficulty, true)
}

///|
fn initialize_world(
  seed_hi : Int32,
  seed_lo : Int32,
  mode : Int32,
  difficulty : Int32,
  with_journey : Bool,
) -> String {
  let hi = seed_hi.reinterpret_as_uint().to_uint64()
  let lo = seed_lo.reinterpret_as_uint().to_uint64()
  let s64 = (hi << 32) | lo
  let m = @survival.GameMode::from_int(mode)
  let d = @survival.Difficulty::from_int(difficulty)
  let st = create_engine_state(s64, m, d)
  if with_journey && m == Survival {
    st.place_prospector_camp()
    st.expeditions = Some(st.world.place_expedition_sites())
  }
  engine_state.val = Some(st)
  browser_host_boot()
  refresh_browser_world_list(false)
  serialize_hud(st)
}

///|
/// Create a new world from an exact 64-bit unsigned decimal seed string (falls back to `42UL` if invalid/zero).
#export_name("mc_new_world_seed_str")
pub fn mc_new_world_seed_str(
  seed_str : String,
  mode : Int32,
  difficulty : Int32,
) -> String {
  let trimmed = seed_str.trim().to_owned()
  let s64 = match parse_u64_decimal(trimmed) {
    Some(v) if v != 0UL => v
    _ => 42UL
  }
  let m = @survival.GameMode::from_int(mode)
  let d = @survival.Difficulty::from_int(difficulty)
  let st = create_engine_state(s64, m, d)
  engine_state.val = Some(st)
  browser_host_boot()
  refresh_browser_world_list(false)
  serialize_hud(st)
}

///|
/// `SCG-001` export: Returns the active world's unique slot ID.
#export_name("mc_world_id")
pub fn mc_world_id() -> String {
  get_or_init_state().world_id
}

///|
/// `SCG-001` export: Saves the active world atomically to its own browser storage slot.
/// Returns JSON `{"ok":bool,"worldId":"...","rev":N,"error":"..."}`.
#export_name("mc_autosave_world")
pub fn mc_autosave_world() -> String {
  let st = get_or_init_state()
  let buf = StringBuilder(capacity=160)
  match save_active_world_to_port(LiveBrowser) {
    Saved(rev) => {
      buf.write_string("{\"ok\":true,\"worldId\":")
      write_json_str(buf, st.world_id)
      buf.write_string(",\"rev\":")
      buf.write_string(rev.to_string())
      buf.write_string(",\"error\":\"\"}")
    }
    QuotaError(msg) | RaceError(msg) => {
      buf.write_string("{\"ok\":false,\"worldId\":")
      write_json_str(buf, st.world_id)
      buf.write_string(",\"rev\":")
      buf.write_string(st.save_rev.to_string())
      buf.write_string(",\"error\":")
      write_json_str(buf, msg)
      buf.write_char('}')
    }
  }
  buf.to_string()
}

///|
/// `SCG-001` export: Lists all saved worlds in browser storage (migrating legacy v2 save if present).
#export_name("mc_list_worlds")
pub fn mc_list_worlds() -> String {
  let idx = load_or_migrate_world_index(LiveBrowser)
  serialize_world_index_json(idx)
}

///|
/// `SCG-001` export: Loads a saved world slot by its unique `world_id` from browser storage,
/// binding `world_id` and `save_rev` directly from that single snapshot without re-reading the index.
#export_name("mc_load_world_slot")
pub fn mc_load_world_slot(world_id : String) -> Int32 {
  match read_world_slot_snapshot(LiveBrowser, world_id) {
    Some((payload, snapshot_rev)) => {
      let loaded = mc_load(payload)
      if loaded != 0 {
        bind_loaded_slot_identity(world_id, snapshot_rev)
      }
      loaded
    }
    None => 0
  }
}

///|
/// `SCG-003` export: Returns the current number of queued undelivered mob loot entries.
#export_name("mc_pending_loot_count")
pub fn mc_pending_loot_count() -> Int32 {
  get_or_init_state().entities.pending_loot.length()
}

///|
fn write_captions_json(
  buf : StringBuilder,
  captions : Array[@audio_kernel.GameplayCaption],
) -> Unit {
  buf.write_char('[')
  for i in 0..<captions.length() {
    if i > 0 {
      buf.write_char(',')
    }
    let c = captions[i]
    buf.write_string("{\"cue\":")
    write_json_str(buf, c.cue)
    buf.write_string(",\"label\":")
    write_json_str(buf, c.label)
    buf.write_string(",\"direction\":")
    write_json_str(buf, c.direction)
    buf.write_string(",\"arrow\":")
    write_json_str(buf, c.arrow)
    buf.write_string(",\"text\":")
    write_json_str(buf, c.text)
    buf.write_string(",\"ttlMs\":")
    buf.write_string(c.ttl_ms.to_string())
    buf.write_char('}')
  }
  buf.write_char(']')
}

///|
/// `SCG-010` export: Returns the live unified placement preview JSON.
#export_name("mc_placement_preview")
pub fn mc_placement_preview() -> String {
  let st = get_or_init_state()
  let buf = StringBuilder(capacity=256)
  write_placement_preview_json(buf, compute_placement_preview(st))
  buf.to_string()
}

///|
/// `SCG-006` export: Read-only recipe journal & primed furnace inspection JSON.
/// Never mutates inventory or furnace state.
#export_name("mc_recipe_journal")
pub fn mc_recipe_journal(
  station : String,
  selected_id : String,
  fx : Int32,
  fy : Int32,
  fz : Int32,
) -> String {
  let st = get_or_init_state()
  let buf = StringBuilder(capacity=1024)
  if station == "furnace" {
    let pos : @survival.BlockPos = { x: fx, y: fy, z: fz, }
    let furn = match st.furnaces.furnaces.get(pos) {
      Some(f) => f
      None =>
        match st.open_pos {
          Some(op) =>
            match st.furnaces.furnaces.get(op) {
              Some(f2) => f2
              None => @survival.Furnace::new()
            }
          None => @survival.Furnace::new()
        }
    }
    let info = @survival.inspect_furnace_recipes(furn)
    buf.write_string("{\"station\":\"furnace\",\"primed\":")
    buf.write_string(if info.primed { "true" } else { "false" })
    buf.write_string(",\"title\":")
    write_json_str(buf, info.active_title)
    buf.write_string(",\"nextInput\":")
    write_json_str(buf, info.next_input_name)
    buf.write_string(",\"expectedOutput\":")
    write_json_str(buf, info.expected_output_name)
    buf.write_string(",\"hint\":")
    write_json_str(buf, info.hint)
    buf.write_string(",\"recipes\":[")
    for i in 0..<info.recipes.length() {
      if i > 0 {
        buf.write_char(',')
      }
      let r = info.recipes[i]
      buf.write_string("{\"input\":")
      write_json_str(buf, r.input_name)
      buf.write_string(",\"output\":")
      write_json_str(buf, r.output_name)
      buf.write_string(",\"note\":")
      write_json_str(buf, r.note)
      buf.write_string(",\"active\":")
      buf.write_string(if r.active { "true" } else { "false" })
      buf.write_char('}')
    }
    buf.write_string("]}")
    return buf.to_string()
  }
  let list = @survival.recipes_for_station(station)
  let eff_sel = if selected_id.length() > 0 {
    selected_id
  } else if st.selected_journal_recipe.length() > 0 {
    st.selected_journal_recipe
  } else if !list.is_empty() {
    list[0].id
  } else {
    ""
  }
  buf.write_string("{\"station\":")
  write_json_str(buf, station)
  buf.write_string(",\"recipes\":[")
  for i in 0..<list.length() {
    if i > 0 {
      buf.write_char(',')
    }
    let r = list[i]
    let craftable = match @survival.inspect_crafting_recipe(r.id, st.inv) {
      Some(ins) => ins.craftable
      None => false
    }
    buf.write_string("{\"id\":")
    write_json_str(buf, r.id)
    buf.write_string(",\"output\":")
    write_json_str(buf, r.output.display_name())
    buf.write_string(",\"outputKey\":")
    write_json_str(buf, r.output.to_key())
    buf.write_string(",\"count\":")
    buf.write_string(r.output_count.to_string())
    buf.write_string(",\"needsTable\":")
    buf.write_string(if r.needs_table { "true" } else { "false" })
    buf.write_string(",\"craftable\":")
    buf.write_string(if craftable { "true" } else { "false" })
    buf.write_char('}')
  }
  buf.write_string("],\"selected\":")
  match @survival.inspect_crafting_recipe(eff_sel, st.inv) {
    Some(ins) => {
      buf.write_string("{\"id\":")
      write_json_str(buf, ins.id)
      buf.write_string(",\"output\":")
      write_json_str(buf, ins.output.display_name())
      buf.write_string(",\"outputKey\":")
      write_json_str(buf, ins.output.to_key())
      buf.write_string(",\"count\":")
      buf.write_string(ins.output_count.to_string())
      buf.write_string(",\"needsTable\":")
      buf.write_string(if ins.needs_table { "true" } else { "false" })
      buf.write_string(",\"width\":")
      buf.write_string(ins.width.to_string())
      buf.write_string(",\"height\":")
      buf.write_string(ins.height.to_string())
      buf.write_string(",\"shapeless\":")
      buf.write_string(if ins.shapeless { "true" } else { "false" })
      buf.write_string(",\"craftable\":")
      buf.write_string(if ins.craftable { "true" } else { "false" })
      buf.write_string(",\"pattern\":[")
      for i in 0..<ins.pattern.length() {
        if i > 0 {
          buf.write_char(',')
        }
        match ins.pattern[i] {
          Some(it) => write_json_str(buf, it.display_name())
          None => buf.write_string("null")
        }
      }
      buf.write_string("],\"missing\":[")
      for i in 0..<ins.missing.length() {
        if i > 0 {
          buf.write_char(',')
        }
        let m = ins.missing[i]
        buf.write_string("{\"item\":")
        write_json_str(buf, m.item.display_name())
        buf.write_string(",\"key\":")
        write_json_str(buf, m.item.to_key())
        buf.write_string(",\"required\":")
        buf.write_string(m.required.to_string())
        buf.write_string(",\"have\":")
        buf.write_string(m.have.to_string())
        buf.write_string(",\"missing\":")
        buf.write_string(m.missing.to_string())
        buf.write_char('}')
      }
      buf.write_string("]}")
    }
    None => buf.write_string("null")
  }
  buf.write_char('}')
  buf.to_string()
}

///|
/// `SCG-006` export: Select a recipe in the journal without mutating inventory.
#export_name("mc_select_journal_recipe")
pub fn mc_select_journal_recipe(recipe_id : String) -> String {
  let st = get_or_init_state()
  st.selected_journal_recipe = recipe_id
  let station = if st.open_screen == "inventory" {
    "inventory"
  } else {
    "crafting"
  }
  let res = mc_recipe_journal(station, recipe_id, 0, 0, 0)
  browser_sync_recipe_journal(st, st.open_screen, 0, 0, 0)
  res
}

///|
/// `SCG-008` export: Toggle persistent Moonstone Shrine / Outpost return bearing.
#export_name("mc_toggle_shrine_bearing")
pub fn mc_toggle_shrine_bearing() -> Bool {
  let st = get_or_init_state()
  st.shrine_bearing_enabled = !st.shrine_bearing_enabled
  st.shrine_bearing_enabled
}

///|
/// `SCG-008`/`SCG-009` export: Point the active return beacon to `"shrine"` or a named outpost.
#export_name("mc_set_beacon_target")
pub fn mc_set_beacon_target(target : String) -> String {
  let st = get_or_init_state()
  let trimmed = target.trim().to_owned()
  if trimmed == "" || trimmed == "shrine" {
    st.active_beacon_target = "shrine"
  } else {
    for out in st.outposts {
      if out.name == trimmed {
        st.active_beacon_target = trimmed
        st.shrine_bearing_enabled = true
        return st.active_beacon_target
      }
    }
  }
  st.active_beacon_target
}

///|
/// `SCG-009` export: Register or update a named outpost at the player's current room if enclosed & lit.
#export_name("mc_register_outpost")
pub fn mc_register_outpost(name : String) -> String {
  let st = get_or_init_state()
  let px = @math.floor(st.player.x).to_int()
  let py = @math.floor(st.player.y).to_int()
  let pz = @math.floor(st.player.z).to_int()
  let rep = @world.validate_shelter_room(st.world, px, py, pz)
  let clean_name = {
    let t = name.trim().to_owned()
    if t.length() > 0 {
      t
    } else {
      "Outpost " + (st.outposts.length() + 1).to_string()
    }
  }
  let buf = StringBuilder(capacity=256)
  if rep.status != "enclosed" {
    buf.write_string("{\"ok\":false,\"status\":")
    write_json_str(buf, rep.status)
    buf.write_string(",\"enclosed\":")
    buf.write_string(if rep.enclosed { "true" } else { "false" })
    buf.write_string(",\"lit\":")
    buf.write_string(if rep.lit { "true" } else { "false" })
    buf.write_string(",\"reason\":")
    write_json_str(
      buf,
      if !rep.enclosed {
        "Shelter is exposed (enclose walls, roof, and close door)."
      } else {
        "Shelter is unlit (place a torch or lantern inside)."
      },
    )
    buf.write_char('}')
    return buf.to_string()
  }
  let mut replaced = false
  for i in 0..<st.outposts.length() {
    if st.outposts[i].name == clean_name {
      st.outposts[i] = { name: clean_name, x: px, y: py, z: pz, }
      replaced = true
      break
    }
  }
  if !replaced {
    st.outposts.push({ name: clean_name, x: px, y: py, z: pz, })
  }
  st.active_beacon_target = clean_name
  st.shrine_bearing_enabled = true
  st.set_hud_message("Outpost registered: " + clean_name)
  buf.write_string("{\"ok\":true,\"name\":")
  write_json_str(buf, clean_name)
  buf.write_string(",\"x\":")
  buf.write_string(px.to_string())
  buf.write_string(",\"y\":")
  buf.write_string(py.to_string())
  buf.write_string(",\"z\":")
  buf.write_string(pz.to_string())
  buf.write_string(",\"status\":\"enclosed\",\"enclosed\":true,\"lit\":true}")
  buf.to_string()
}

///|
/// `SCG-009` export: Inspect current player shelter status AND live enclosure state of all saved outposts.
#export_name("mc_outpost_status")
pub fn mc_outpost_status() -> String {
  let st = get_or_init_state()
  let px = @math.floor(st.player.x).to_int()
  let py = @math.floor(st.player.y).to_int()
  let pz = @math.floor(st.player.z).to_int()
  let here = @world.validate_shelter_room(st.world, px, py, pz)
  let buf = StringBuilder(capacity=512)
  buf.write_string("{\"here\":{\"status\":")
  write_json_str(buf, here.status)
  buf.write_string(",\"enclosed\":")
  buf.write_string(if here.enclosed { "true" } else { "false" })
  buf.write_string(",\"lit\":")
  buf.write_string(if here.lit { "true" } else { "false" })
  buf.write_string(",\"cells\":")
  buf.write_string(here.cell_count.to_string())
  buf.write_string("},\"activeBeacon\":")
  write_json_str(buf, st.active_beacon_target)
  buf.write_string(",\"outposts\":[")
  for i in 0..<st.outposts.length() {
    if i > 0 {
      buf.write_char(',')
    }
    let o = st.outposts[i]
    let rep = @world.validate_shelter_room(st.world, o.x, o.y, o.z)
    let dx = o.x.to_double() + 0.5 - st.player.x
    let dz = o.z.to_double() + 0.5 - st.player.z
    buf.write_string("{\"name\":")
    write_json_str(buf, o.name)
    buf.write_string(",\"x\":")
    buf.write_string(o.x.to_string())
    buf.write_string(",\"y\":")
    buf.write_string(o.y.to_string())
    buf.write_string(",\"z\":")
    buf.write_string(o.z.to_string())
    buf.write_string(",\"status\":")
    write_json_str(buf, rep.status)
    buf.write_string(",\"enclosed\":")
    buf.write_string(if rep.enclosed { "true" } else { "false" })
    buf.write_string(",\"lit\":")
    buf.write_string(if rep.lit { "true" } else { "false" })
    buf.write_string(",\"distance\":")
    write_json_num3(buf, (dx * dx + dz * dz).sqrt())
    buf.write_string(",\"markerAvailable\":true}")
  }
  buf.write_string("]}")
  buf.to_string()
}

///|
/// `SCG-015` export: Toggle gameplay cue captions (independent of audio mute state).
#export_name("mc_set_captions_enabled")
pub fn mc_set_captions_enabled(enabled : Bool) -> Bool {
  let st = get_or_init_state()
  st.captions_enabled = enabled
  if !enabled {
    st.captions.clear()
  }
  browser_sync_hud_overlays(st)
  st.captions_enabled
}

///|
/// `SCG-015` export: Return active gameplay cue captions JSON without mutating or starting Web Audio.
#export_name("mc_captions")
pub fn mc_captions() -> String {
  let st = get_or_init_state()
  let buf = StringBuilder(capacity=256)
  buf.write_string("{\"enabled\":")
  buf.write_string(if st.captions_enabled { "true" } else { "false" })
  buf.write_string(",\"captions\":")
  write_captions_json(buf, st.captions)
  buf.write_char('}')
  buf.to_string()
}

///|
/// Applies the formally proved `@formal_kernels.combat_mining_dispatch` transition directly to
/// `EngineState` so `combat_press_locked`, `break_held`, `mining`, and glance outcomes are driven
/// exclusively by proved contract outputs (`SCG-012`).
fn apply_combat_mining_dispatch(
  st : EngineState,
  press_active : Int32,
  prev_lock : Int32,
  mob_in_arc : Int32,
  mob_invuln : Int32,
) -> (Int32, Int32, Int32) {
  let (next_lock, mining_ok, glance) = @formal_kernels.combat_mining_dispatch(
    press_active, prev_lock, mob_in_arc, mob_invuln,
  )
  st.combat_press_locked = next_lock != 0
  if mining_ok == 0 {
    st.break_held = false
    st.mining.reset()
    reset_mining_cue_state(st)
  }
  (next_lock, mining_ok, glance)
}

///|
/// Advances `nav_input_epoch` via `@formal_kernels.nav_reset_epoch`, discards unapplied look
/// targets from the old epoch, preserves bounded published angles, and clears held/press latches (`SC2-NAV-007`).
fn advance_nav_epoch(st : EngineState) -> Int32 {
  let c = cam_ctrl.val
  let bounded_yaw = wrap_yaw_rad(c.yaw)
  let bounded_pitch = clamp_d(c.pitch, -MAX_PITCH, MAX_PITCH)
  let yaw_mrad = @math.round(bounded_yaw * 1000.0).to_int()
  let pitch_mrad = @math.round(bounded_pitch * 1000.0).to_int()
  let (next_ep, kept_yaw, kept_pitch, held_cleared, press_cleared) = @formal_kernels.nav_reset_epoch(
    nav_input_epoch.val,
    yaw_mrad,
    pitch_mrad,
  )
  nav_input_epoch.val = next_ep
  c.input_epoch = next_ep
  st.nav_epoch = next_ep
  audio_mixer.val.begin_frame(
    audio_mixer.val.current_frame,
    epoch=Some(next_ep),
  )
  let safe_yaw = if bounded_yaw.is_nan() || bounded_yaw.is_inf() {
    kept_yaw.to_double() / 1000.0
  } else {
    bounded_yaw
  }
  let safe_pitch = if bounded_pitch.is_nan() ||
    bounded_pitch.is_inf() ||
    bounded_pitch < -MAX_PITCH ||
    bounded_pitch > MAX_PITCH {
    kept_pitch.to_double() / 1000.0
  } else {
    bounded_pitch
  }
  c.set_angles(safe_yaw, safe_pitch)
  c.on_pointer_lock_released()
  st.player.yaw = safe_yaw
  st.player.pitch = safe_pitch
  if held_cleared {
    st.break_held = false
    st.mining.reset()
    reset_mining_cue_state(st)
  }
  if press_cleared {
    st.combat_press_locked = false
  }
  next_ep
}

///|
/// `SCG-004` export: Keyboard-only attack / hold-to-mine action (no pointer lock required).
/// Returns `2` if melee hit or glanced a mob, `1` if mining started, `0` otherwise.
#export_name("mc_keyboard_mine")
pub fn mc_keyboard_mine(
  pressed : Bool,
  repeat : Bool,
  modal_open : Bool,
) -> Int32 {
  let st = get_or_init_state()
  let prev_lock = if st.combat_press_locked { 1 } else { 0 }
  if !pressed {
    st.kbd.on_mine_key_up()
    st.combat_press_locked = false
    let _ = apply_combat_mining_dispatch(st, 0, prev_lock, 0, 0)
    return 0
  }
  if modal_open || st.vitals.dead {
    st.kbd.cancel_held_input()
    st.combat_press_locked = false
    let _ = apply_combat_mining_dispatch(st, 0, prev_lock, 0, 0)
    return 0
  }
  if !st.kbd.on_mine_key_down(repeat) {
    return 0
  }
  let _ = mc_attack()
  let (_, mining_ok, _) = apply_combat_mining_dispatch(
    st,
    1,
    if st.combat_press_locked { 1 } else { 0 },
    0,
    0,
  )
  if mining_ok == 0 {
    return 2
  }
  if @survival.mode_instant_break(st.mode) {
    let broken = mc_break()
    if broken > 0 {
      1
    } else {
      0
    }
  } else {
    st.break_held = true
    let ray = raycast_active_world(st, RAY_MAX_DIST)
    if ray.hit && @world.block_is_breakable(ray.block_id) {
      @survival.begin_mining(st.mining, st.inv, st.player.selected_slot, ray)
      emit_mining_progress_cue(
        st,
        ray.block_id,
        ray.bx,
        ray.by,
        ray.bz,
        st.mining.stage,
      )
      1
    } else {
      reset_mining_cue_state(st)
      0
    }
  }
}

///|
/// `SCG-004` / `SC2-NAV-007` export: Cancels held keyboard/mouse mining, clears `combat_press_locked`
/// unconditionally, and advances `nav_reset_epoch` when a modal opens or focus blurs.
#export_name("mc_cancel_held_input")
pub fn mc_cancel_held_input() -> Unit {
  let st = get_or_init_state()
  st.kbd.cancel_held_input()
  st.combat_press_locked = false
  let _ = apply_combat_mining_dispatch(st, 0, 0, 0, 0)
  let _ = advance_nav_epoch(st)
}

///|
fn count_claimed_bits(mask : Int32) -> Int32 {
  let mut n = 0
  if (mask & 1) != 0 {
    n = n + 1
  }
  if (mask & 2) != 0 {
    n = n + 1
  }
  if (mask & 4) != 0 {
    n = n + 1
  }
  n
}

///|
fn consume_inventory_material(
  inv : @survival.Inventory,
  item : @survival.ItemId,
  amount : Int32,
) -> Bool {
  if amount <= 0 {
    return true
  }
  if inv.total_count(item) < amount {
    return false
  }
  let mut rem = amount
  for i in 0..<@survival.INVENTORY_SLOTS {
    if rem <= 0 {
      break
    }
    match inv.slots[i] {
      Stack(it, cnt, dur) if it == item && cnt > 0 =>
        if cnt <= rem {
          inv.slots[i] = Empty
          rem = rem - cnt
        } else {
          inv.slots[i] = Stack(it, cnt - rem, dur)
          rem = 0
        }
      _ => ()
    }
  }
  rem == 0
}

///|
/// `SCG-011` export: Inspect a Starroot crop voxel's cultivation state.
#export_name("mc_crop_info")
pub fn mc_crop_info(x : Int32, y : Int32, z : Int32) -> String {
  let st = get_or_init_state()
  let blk = st.world.get_block(x, y, z)
  let meta = st.world.get_meta(x, y, z)
  let is_sr = blk == @world.BLOCK_STARROOT
  let planted = is_sr && @world.starroot_is_planted(meta)
  let stage = if is_sr { @world.starroot_stage(meta) } else { -1 }
  let watered = is_sr && st.world.is_starroot_bed_watered(x, y, z)
  let mature = is_sr && @world.starroot_is_mature(meta)
  let buf = StringBuilder(capacity=160)
  buf.write_string("{\"isStarroot\":")
  buf.write_string(if is_sr { "true" } else { "false" })
  buf.write_string(",\"planted\":")
  buf.write_string(if planted { "true" } else { "false" })
  buf.write_string(",\"stage\":")
  buf.write_string(stage.to_string())
  buf.write_string(",\"watered\":")
  buf.write_string(if watered { "true" } else { "false" })
  buf.write_string(",\"mature\":")
  buf.write_string(if mature { "true" } else { "false" })
  buf.write_char('}')
  buf.to_string()
}

///|
const EXPEDITION_ARRIVAL_RADIUS_H : Double = 8.0

///|
const EXPEDITION_ARRIVAL_RADIUS_V : Double = 6.0

///|
const SHRINE_WORKSHOP_X : Int32 = 56

///|
const SHRINE_WORKSHOP_Z : Int32 = 67

///|
const SHRINE_WORKSHOP_RANGE_H : Double = 6.0

///|
const SHRINE_WORKSHOP_RANGE_V : Double = 4.0

///|
fn player_within_point(
  p : @physics.Player,
  tx : Int32,
  ty : Int32,
  tz : Int32,
  max_h : Double,
  max_v : Double,
) -> Bool {
  let dx = tx.to_double() + 0.5 - p.x
  let dz = tz.to_double() + 0.5 - p.z
  let dy = ty.to_double() - p.y
  dx * dx + dz * dz <= max_h * max_h && dy.abs() <= max_v
}

///|
/// True iff the player is physically within arrival/interaction range of `site` (`SCG-013`, `SCG-014`).
fn player_at_expedition_site(
  p : @physics.Player,
  site : @world.ExpeditionSite,
) -> Bool {
  if player_within_point(
      p,
      site.x,
      site.y,
      site.z,
      EXPEDITION_ARRIVAL_RADIUS_H,
      EXPEDITION_ARRIVAL_RADIUS_V,
    ) {
    return true
  }
  if site.kind == "prospect_cave" {
    return player_within_point(
      p,
      site.deposit_x,
      site.deposit_y,
      site.deposit_z,
      EXPEDITION_ARRIVAL_RADIUS_H,
      EXPEDITION_ARRIVAL_RADIUS_V,
    )
  }
  false
}

///|
/// Tracks expedition arrival when the player walks into a site's beacon/entry radius (`SCG-013`).
fn observe_expedition_arrival(st : EngineState) -> Unit {
  if st.expeditions is Some(ex) {
    for pair in [
      (ex.observatory, 1),
      (ex.lightwell, 2),
      (ex.prospect_cave, 4),
    ] {
      let (site, bit) = pair
      if (st.discoveries_visited & bit) == 0 &&
        player_at_expedition_site(st.player, site) {
        st.discoveries_visited = st.discoveries_visited | bit
        if (st.discoveries_claimed & bit) == 0 {
          st.set_hud_message(
            "Reached " + site.name + " — claim discovery reward!",
          )
        }
      }
    }
  }
}

///|
/// Locates the intact Moonstone Shrine workshop altar pedestal at `(56, *, 67)` (`SCG-016`).
fn find_shrine_workshop_fixture(w : @world.World) -> (Int32, Int32, Int32)? {
  let fx = SHRINE_WORKSHOP_X
  let fz = SHRINE_WORKSHOP_Z
  // Primary check: intact marble altar pedestal with Tears Crystal above.
  for y in 2..<(@world.WORLD_H - 3) {
    if w.get_block(fx, y, fz) == @world.BLOCK_MARBLE &&
      w.get_block(fx, y - 1, fz) == @world.BLOCK_MARBLE &&
      w.get_block(fx, y + 1, fz) == @world.BLOCK_TEARS_CRYSTAL {
      return Some((fx, y, fz))
    }
  }
  // Secondary check: intact cross-shaped marble dais even if top crystal was harvested.
  let mut y = @world.WORLD_H - 4
  while y >= 2 {
    if w.get_block(fx, y, fz) == @world.BLOCK_MARBLE &&
      w.get_block(fx, y - 1, fz) == @world.BLOCK_MARBLE &&
      w.get_block(fx - 1, y, fz) == @world.BLOCK_MARBLE &&
      w.get_block(fx + 1, y, fz) == @world.BLOCK_MARBLE &&
      w.get_block(fx, y, fz - 1) == @world.BLOCK_MARBLE &&
      w.get_block(fx, y, fz + 1) == @world.BLOCK_MARBLE &&
      !w.is_solid_at(fx, y + 1, fz) {
      return Some((fx, y, fz))
    }
    y = y - 1
  }
  None
}

///|
/// True iff the Moonstone Shrine workshop altar fixture is intact and the player is within
/// reachable interaction range (`<= 6.0` blocks horizontally, `<= 4.0` vertically, unobstructed) (`SCG-016`).
fn player_at_shrine_workshop(st : EngineState) -> Bool {
  match find_shrine_workshop_fixture(st.world) {
    None => false
    Some((fx, fy, fz)) => {
      let p = st.player
      if !player_within_point(
          p,
          fx,
          fy,
          fz,
          SHRINE_WORKSHOP_RANGE_H,
          SHRINE_WORKSHOP_RANGE_V,
        ) {
        return false
      }
      let eye_y = p.y + EYE_HEIGHT
      // Check unobstructed line of sight to any open air cell directly bordering the altar crystal
      let altar_air_points : Array[(Double, Double, Double)] = [
        (fx.to_double() + 0.5, fy.to_double() + 1.5, fz.to_double() - 0.5),
        (fx.to_double() + 0.5, fy.to_double() + 1.5, fz.to_double() + 1.5),
        (fx.to_double() - 0.5, fy.to_double() + 1.5, fz.to_double() + 0.5),
        (fx.to_double() + 1.5, fy.to_double() + 1.5, fz.to_double() + 0.5),
      ]
      for pt in altar_air_points {
        if @physics.has_solid_line_of_sight(
            st.world,
            p.x,
            eye_y,
            p.z,
            pt.0,
            pt.1,
            pt.2,
          ) {
          return true
        }
      }
      let px_i = @math.floor(p.x).to_int()
      let py_i = @math.floor(p.y).to_int()
      let pz_i = @math.floor(p.z).to_int()
      let on_shrine_marble = (
          py_i >= 1 &&
          st.world.get_block(px_i, py_i - 1, pz_i) == @world.BLOCK_MARBLE
        ) ||
        (
          py_i >= 2 &&
          st.world.get_block(px_i, py_i - 2, pz_i) == @world.BLOCK_MARBLE
        )
      on_shrine_marble &&
      st.world.is_walkable_path(px_i, py_i, pz_i, fx, fy, fz - 3, goal_radius=2)
    }
  }
}

///|
/// `SCG-013`/`SCG-014` export: Return expedition destination coordinates, journal entries, and claim states.
#export_name("mc_expeditions")
pub fn mc_expeditions() -> String {
  let st = get_or_init_state()
  let buf = StringBuilder(capacity=512)
  buf.write_string("{\"claimedMask\":")
  buf.write_string(st.discoveries_claimed.to_string())
  buf.write_string(",\"sites\":[")
  match st.expeditions {
    Some(ex) => {
      let entries : Array[(@world.ExpeditionSite, Int32, String)] = [
        (
          ex.observatory,
          1,
          "Silverfire Ingot + 2 Tears Shards + 2 Starroot Cuttings",
        ),
        (ex.lightwell, 2, "3 Moonsteel Ingots + 2 Lanterns + 4 Baked Starroot"),
        (ex.prospect_cave, 4, "2 Torches + 2 Coal + Underground Ore Seam"),
      ]
      for i in 0..<entries.length() {
        if i > 0 {
          buf.write_char(',')
        }
        let (site, bit, reward_desc) = entries[i]
        let claimed = (st.discoveries_claimed & bit) != 0
        let at_site = player_at_expedition_site(st.player, site)
        let discovered = claimed ||
          at_site ||
          (st.discoveries_visited & bit) != 0
        let reward_available = !claimed && at_site
        let dx = site.x.to_double() + 0.5 - st.player.x
        let dz = site.z.to_double() + 0.5 - st.player.z
        buf.write_string("{\"kind\":")
        write_json_str(buf, site.kind)
        buf.write_string(",\"name\":")
        write_json_str(buf, site.name)
        buf.write_string(",\"x\":")
        buf.write_string(site.x.to_string())
        buf.write_string(",\"y\":")
        buf.write_string(site.y.to_string())
        buf.write_string(",\"z\":")
        buf.write_string(site.z.to_string())
        buf.write_string(",\"depositX\":")
        buf.write_string(site.deposit_x.to_string())
        buf.write_string(",\"depositY\":")
        buf.write_string(site.deposit_y.to_string())
        buf.write_string(",\"depositZ\":")
        buf.write_string(site.deposit_z.to_string())
        buf.write_string(",\"claimed\":")
        buf.write_string(if claimed { "true" } else { "false" })
        buf.write_string(",\"discovered\":")
        buf.write_string(if discovered { "true" } else { "false" })
        buf.write_string(",\"rewardAvailable\":")
        buf.write_string(if reward_available { "true" } else { "false" })
        buf.write_string(",\"atSite\":")
        buf.write_string(if at_site { "true" } else { "false" })
        buf.write_string(",\"rewardDesc\":")
        write_json_str(buf, reward_desc)
        buf.write_string(",\"distance\":")
        write_json_num3(buf, (dx * dx + dz * dz).sqrt())
        buf.write_char('}')
      }
    }
    None => ()
  }
  buf.write_string("]}")
  buf.to_string()
}

///|
/// `SCG-013`/`SCG-014` export: Claim a destination discovery reward once at the site
/// (verified by `@formal_kernels.discovery_claim_step`), committing the claim only when every
/// reward item can be atomically delivered to inventory or durably queued with zero loss.
#export_name("mc_claim_discovery")
pub fn mc_claim_discovery(kind : String) -> String {
  let st = get_or_init_state()
  let ex = match st.expeditions {
    Some(e) => e
    None => return "{\"ok\":false,\"granted\":false,\"reason\":\"no_expeditions\"}"
  }
  let (bit, title, site) = match kind {
    "observatory" => (1, "Highland Observatory", ex.observatory)
    "lightwell" => (2, "Canyon Lightwell", ex.lightwell)
    "prospect_cave" => (4, "Marked Prospect Cave", ex.prospect_cave)
    _ => return "{\"ok\":false,\"granted\":false,\"reason\":\"unknown_site\"}"
  }
  let buf = StringBuilder(capacity=220)
  let already = if (st.discoveries_claimed & bit) != 0 { 1 } else { 0 }
  let total_before = count_claimed_bits(st.discoveries_claimed)
  if already == 1 {
    let (_granted, _next_claimed, _next_total) = @formal_kernels.discovery_claim_step(
      1, total_before,
    )
    buf.write_string(
      "{\"ok\":false,\"granted\":false,\"alreadyClaimed\":true,\"discovered\":true,\"reason\":\"already_claimed\",\"site\":",
    )
    write_json_str(buf, title)
    buf.write_char('}')
    return buf.to_string()
  }
  if !player_at_expedition_site(st.player, site) {
    st.set_hud_message("Reach " + title + " to claim its discovery reward.")
    buf.write_string(
      "{\"ok\":false,\"granted\":false,\"alreadyClaimed\":false,\"discovered\":",
    )
    buf.write_string(
      if (st.discoveries_visited & bit) != 0 { "true" } else { "false" },
    )
    buf.write_string(",\"reason\":\"not_at_site\",\"site\":")
    write_json_str(buf, title)
    buf.write_char('}')
    return buf.to_string()
  }
  st.discoveries_visited = st.discoveries_visited | bit
  let px = st.player.x
  let py = st.player.y + 0.5
  let pz = st.player.z
  let drops : Array[@survival.ItemDrop] = match kind {
    "observatory" =>
      [
        { item: SilverfireIngot, count: 1, durability: 0, x: px, y: py, z: pz },
        { item: TearsShard, count: 2, durability: 0, x: px, y: py, z: pz },
        { item: StarrootCutting, count: 2, durability: 0, x: px, y: py, z: pz },
      ]
    "lightwell" =>
      [
        { item: MoonsteelIngot, count: 3, durability: 0, x: px, y: py, z: pz },
        { item: Lantern, count: 2, durability: 0, x: px, y: py, z: pz },
        { item: BakedStarroot, count: 4, durability: 0, x: px, y: py, z: pz },
      ]
    _ =>
      [
        { item: Torch, count: 2, durability: 0, x: px, y: py, z: pz },
        { item: Coal, count: 2, durability: 0, x: px, y: py, z: pz },
      ]
  }
  if !can_deliver_discovery_rewards(st, drops) {
    st.set_hud_message(
      "Inventory and item pool full — free space to claim " + title + " reward.",
    )
    buf.write_string(
      "{\"ok\":false,\"granted\":false,\"alreadyClaimed\":false,\"discovered\":true,\"reason\":\"inventory_and_pool_full\",\"site\":",
    )
    write_json_str(buf, title)
    buf.write_char('}')
    return buf.to_string()
  }
  let (granted, next_claimed, _next_total) = @formal_kernels.discovery_claim_step(
    already, total_before,
  )
  if granted == 0 {
    buf.write_string(
      "{\"ok\":false,\"granted\":false,\"alreadyClaimed\":true,\"discovered\":true,\"reason\":\"already_claimed\",\"site\":",
    )
    write_json_str(buf, title)
    buf.write_char('}')
    return buf.to_string()
  }
  let (_inv_added, queued_entries) = emit_drops_inv_or_queue(st, drops)
  if next_claimed == 1 {
    st.discoveries_claimed = st.discoveries_claimed | bit
  }
  st.push_audio("shrine_chime", px, py, pz)
  st.set_hud_message("Discovered " + title + " — reward claimed!")
  buf.write_string(
    "{\"ok\":true,\"granted\":true,\"alreadyClaimed\":false,\"discovered\":true,\"site\":",
  )
  write_json_str(buf, title)
  buf.write_string(",\"claimedMask\":")
  buf.write_string(st.discoveries_claimed.to_string())
  buf.write_string(",\"queuedOverflow\":")
  buf.write_string(queued_entries.to_string())
  buf.write_char('}')
  buf.to_string()
}

///|
/// `SCG-016` export: Restores the Moonstone Shrine Workshop so worn equipment can be repaired.
/// Requires the player to be within interaction range of the intact Moonstone Shrine altar.
#export_name("mc_restore_shrine_workshop")
pub fn mc_restore_shrine_workshop() -> String {
  let st = get_or_init_state()
  if !player_at_shrine_workshop(st) {
    st.set_hud_message(
      "Stand at the Moonstone Shrine altar to restore the workshop.",
    )
    return "{\"ok\":false,\"restored\":false,\"reason\":\"not_at_shrine\"}"
  }
  if st.shrine_workshop_restored {
    return "{\"ok\":true,\"restored\":true,\"alreadyRestored\":true}"
  }
  st.shrine_workshop_restored = true
  st.push_audio("shrine_chime", st.player.x, st.player.y, st.player.z)
  st.set_hud_message("Moonstone Shrine Workshop restored.")
  "{\"ok\":true,\"restored\":true,\"alreadyRestored\":false}"
}

///|
/// `SCG-016` export: Repairs the tool in `slot_idx` at the restored shrine workshop,
/// verified by `@formal_kernels.shrine_repair_step`. Requires the player to be within range
/// of the intact Moonstone Shrine altar. Consumes 1 matching tier material once and clamps
/// durability strictly within `[cur_dur, max_dur]`. Invalid repairs mutate nothing.
#export_name("mc_shrine_repair")
pub fn mc_shrine_repair(slot_idx : Int32) -> String {
  let st = get_or_init_state()
  if !player_at_shrine_workshop(st) {
    st.set_hud_message(
      "Stand at the Moonstone Shrine altar to repair equipment.",
    )
    return "{\"ok\":false,\"reason\":\"not_at_shrine\"}"
  }
  if !st.shrine_workshop_restored {
    return "{\"ok\":false,\"reason\":\"workshop_unrestored\"}"
  }
  if slot_idx < 0 || slot_idx >= @survival.INVENTORY_SLOTS {
    return "{\"ok\":false,\"reason\":\"invalid_slot\"}"
  }
  match st.inv.slots[slot_idx] {
    Stack(it, cnt, cur_dur) if cnt > 0 && it.is_tool() => {
      let max_dur = it.max_durability()
      let mat = match it.repair_material() {
        Some(m) => m
        None => return "{\"ok\":false,\"reason\":\"not_repairable\"}"
      }
      let mat_avail = st.inv.total_count(mat).min(640)
      let mat_cost = 1
      let restore_amt = (max_dur / 3).max(25)
      let (ok_flag, next_dur, next_mat) = @formal_kernels.shrine_repair_step(
        1, cur_dur, max_dur, restore_amt, mat_avail, mat_cost,
      )
      if ok_flag == 0 || next_dur == cur_dur || next_mat == mat_avail {
        let reason = if cur_dur >= max_dur {
          "already_full"
        } else {
          "insufficient_material"
        }
        return "{\"ok\":false,\"reason\":\"" + reason + "\"}"
      }
      // Atomic consume + update
      if !consume_inventory_material(st.inv, mat, mat_cost) {
        return "{\"ok\":false,\"reason\":\"insufficient_material\"}"
      }
      st.inv.slots[slot_idx] = Stack(it, cnt, next_dur)
      st.push_audio("craft_anvil", st.player.x, st.player.y, st.player.z)
      st.set_hud_message(
        "Repaired " +
        it.display_name() +
        " (" +
        next_dur.to_string() +
        "/" +
        max_dur.to_string() +
        ")",
      )
      let buf = StringBuilder(capacity=200)
      buf.write_string("{\"ok\":true,\"item\":")
      write_json_str(buf, it.display_name())
      buf.write_string(",\"material\":")
      write_json_str(buf, mat.display_name())
      buf.write_string(",\"before\":")
      buf.write_string(cur_dur.to_string())
      buf.write_string(",\"after\":")
      buf.write_string(next_dur.to_string())
      buf.write_string(",\"max\":")
      buf.write_string(max_dur.to_string())
      buf.write_char('}')
      buf.to_string()
    }
    _ => "{\"ok\":false,\"reason\":\"not_a_tool\"}"
  }
}

///|
/// Marks every world chunk dirty for full GPU VBO re-upload (e.g. WebGL context restoration)
/// without resetting world time, blocks, entities, or inventory.
#export_name("mc_mark_all_chunks_dirty")
pub fn mc_mark_all_chunks_dirty() -> Int32 {
  let st = get_or_init_state()
  st.world.mark_all_dirty()
  st.world.dirty_count()
}

///|
/// v1 export 2 (extended for v2): Advance physics, vitals, mining, furnaces, fluids/sand, entities & sky; return HUD JSON.
#export_name("mc_step")
pub fn mc_step(
  dt : Double,
  fwd : Double,
  strafe : Double,
  vert : Double,
  yaw : Double,
  pitch : Double,
  jump : Bool,
  toggle_fly : Bool,
  time_speed : Double,
  input_mask : Int32,
) -> String {
  let st = get_or_init_state()
  let p = st.player
  let w = st.world
  let clamped_dt = clamp_d(dt, 0.0, MAX_DT)
  // The music clock follows real frame time (up to 0.25 s a frame), so a slow frame
  // rate does not stretch the dwell and cooldown times.
  st.ost_clock_sec = st.ost_clock_sec + clamp_d(dt, 0.0, 0.25)
  let dt_ms = @math.round(clamped_dt * 1000.0).to_int()
  let mask = input_mask & 255
  p.yaw = wrap_yaw_rad(yaw)
  p.pitch = clamp_d(pitch, -MAX_PITCH, MAX_PITCH)

  // Flight toggle strictly gated by GameMode (`SC2-001`)
  if toggle_fly && @survival.mode_allows_flight(st.mode) {
    p.flying = !p.flying
    if p.flying {
      p.vy = 0.0
    }
  } else if !@survival.mode_allows_flight(st.mode) {
    p.flying = false
  }

  // Sky & simulation pause (`SC2-013`, `P1-16`): continuous 20-min day (or custom time_speed > 0; < 0 pauses).
  // Pause applies uniformly to physics, sky, mining, fluids, furnaces, vitals, and entities!
  let ts = safe_finite(time_speed)
  let paused = dt_ms <= 0 || ts < 0.0

  if !paused {
    if st.hud_message_ms > 0 {
      st.hud_message_ms = st.hud_message_ms - dt_ms
      if st.hud_message_ms <= 0 {
        st.hud_message_ms = 0
        st.hud_message = ""
      }
    }
    // Step physics on the same clock as survival (splitting > 50 ms into <= 50 ms substeps
    // while preserving any landing event for vitals fall-damage accounting, `P1-16`).
    let was_in_water = p.in_water
    if !st.vitals.dead {
      let c_fwd = clamp_d(fwd, -1.0, 1.0)
      let c_strafe = clamp_d(strafe, -1.0, 1.0)
      let c_vert = clamp_d(vert, -1.0, 1.0)
      let mut rem_phys = clamped_dt
      let mut max_landed = 0.0
      let mut first_sub = true
      while rem_phys > 1.0e-9 {
        let sub_dt = if rem_phys > 0.05 { 0.05 } else { rem_phys }
        rem_phys = rem_phys - sub_dt
        if st.v3_mode_enabled {
          apply_v3_safe_placement_if_needed(st)
        }
        let sub_jump = if first_sub { jump } else { false }
        let sub_prev_x = p.x
        let sub_prev_y = p.y
        let sub_prev_z = p.z
        let cur_ck = chunk_key_from_world_pos(p.x, p.z)
        if st.v3_mode_enabled {
          if st.v3_world_chunks.contains(cur_ck) {
            step_player_v3_substep(
              st, p, sub_dt, c_fwd, c_strafe, c_vert, sub_jump, mask,
            )
            let dest_ck = chunk_key_from_world_pos(p.x, p.z)
            if st.v3_streamer.is_pending(dest_ck) {
              p.x = sub_prev_x
              p.z = sub_prev_z
              p.vx = 0.0
              p.vz = 0.0
            }
          } else {
            // Suspend player cleanly while v3 chunk streams in from OPFS/worker (never fall through to v2!)
            p.vx = 0.0
            p.vy = 0.0
            p.vz = 0.0
            p.fall_distance = 0.0
            p.last_landed_fall = 0.0
          }
        } else {
          @physics.step_player(
            w,
            p,
            sub_dt,
            c_fwd,
            c_strafe,
            c_vert,
            sub_jump,
            input_mask=mask,
          )
          if st.v3_mode_enabled {
            let dest_ck = chunk_key_from_world_pos(p.x, p.z)
            if st.v3_streamer.is_pending(dest_ck) {
              p.x = sub_prev_x
              p.z = sub_prev_z
              p.vx = 0.0
              p.vz = 0.0
            } else if p.x < 0.0 || p.x >= 112.0 || p.z < 0.0 || p.z >= 112.0 {
              resolve_v3_voxel_collision(
                st,
                p,
                sub_prev_x,
                sub_prev_z,
                prev_py=sub_prev_y,
              )
            }
          }
        }
        first_sub = false
        if p.last_landed_fall > max_landed {
          max_landed = p.last_landed_fall
        }
      }
      p.last_landed_fall = max_landed
      if !was_in_water && p.in_water {
        st.push_audio("splash_water", p.x, p.y, p.z)
      }
    }

    let prev_tod = st.sky.tod
    if ts > 0.0 {
      st.sky.step(clamped_dt * ts * @survival.DAY_DURATION_S)
    } else {
      st.sky.step(clamped_dt)
    }
    // Starroot moonrise growth step on day -> night crossing (`SCG-011`)
    if prev_tod < 0.5 && st.sky.tod >= 0.5 {
      let sr_dirty_before = w.dirty_list.length()
      let grown = w.advance_starroot_moonrise()
      if grown > 0 {
        for di = sr_dirty_before; di < w.dirty_list.length(); di = di + 1 {
          let idx = w.dirty_list[di]
          if idx >= 0 && idx < 64 {
            st.dirty_chunk_mask = st.dirty_chunk_mask | (1UL << idx)
          }
        }
        st.voxel_dirty_gen = st.voxel_dirty_gen + 1
      }
    }

    // Track physical arrival at expedition sites (`SCG-013`, `SCG-014`)
    observe_expedition_arrival(st)

    // Hold-to-break mining (`SC2-009`, `P1-6`, `P0-3`/`P0-4` container preflight, `SCG-012` combat lock, `SC2-SFX-003`)
    let (_, step_mining_ok, _) = @formal_kernels.combat_mining_dispatch(
      if st.break_held && !st.vitals.dead { 1 } else { 0 },
      if st.combat_press_locked { 1 } else { 0 },
      0,
      0,
    )
    if step_mining_ok != 0 {
      let (v3_hit, ray) = raycast_active_world_v3(st, RAY_MAX_DIST)
      if ray.hit &&
        (
          ray.block_id == @world.BLOCK_CHEST ||
          ray.block_id == @world.BLOCK_FURNACE
        ) &&
        !can_break_container_safely(
          st,
          ray.block_id,
          ray.bx,
          ray.by,
          ray.bz,
          v3_pos=if st.v3_mode_enabled {
            Some({ x: v3_hit.bx, y: v3_hit.by, z: v3_hit.bz })
          } else {
            None
          },
        ) {
        refuse_full_container_break(st, ray.block_id)
        st.mining.reset()
        reset_mining_cue_state(st)
      } else {
        let (broken, drops) = @survival.step_mining(
          st.mining,
          w,
          st.inv,
          p.selected_slot,
          st.mode,
          true,
          ray,
          dt_ms,
          st.rng,
          mutate_world=!st.v3_mode_enabled,
          target_block_override=if st.v3_mode_enabled {
            v3_hit.block_id
          } else {
            -1
          },
        )
        if broken > 0 {
          if st.v3_mode_enabled {
            if v3_set_block_at(
                st,
                v3_hit.bx,
                v3_hit.by,
                v3_hit.bz,
                @world.BLOCK_AIR,
                0,
              ) {
              let v3_drops : Array[@survival.ItemDrop] = []
              for d in drops {
                v3_drops.push({
                  ..d,
                  x: v3_hit.bx.to_double() + 0.5,
                  y: v3_hit.by.to_double() + 0.5,
                  z: v3_hit.bz.to_double() + 0.5,
                })
              }
              reset_mining_cue_state(st)
              complete_block_break(
                st,
                broken,
                ray.bx,
                ray.by,
                ray.bz,
                v3_drops,
                v3_pos=Some({ x: v3_hit.bx, y: v3_hit.by, z: v3_hit.bz }),
              )
            }
          } else {
            mark_voxel_dirty_with_neighbors(st, ray.bx, ray.bz)
            reset_mining_cue_state(st)
            complete_block_break(st, broken, ray.bx, ray.by, ray.bz, drops)
          }
        } else if st.mining.active &&
          ray.hit &&
          @world.block_is_breakable(ray.block_id) {
          emit_mining_progress_cue(
            st,
            ray.block_id,
            ray.bx,
            ray.by,
            ray.bz,
            st.mining.stage,
          )
        } else {
          reset_mining_cue_state(st)
        }
      }
    } else {
      st.mining.reset()
      reset_mining_cue_state(st)
    }

    // Fixed 50 ms simulation sub-ticks for water spreading & gravity sand (`SC2-011`, `SC2-NAV-013`)
    st.tick_acc_ms = st.tick_acc_ms + dt_ms
    while st.tick_acc_ms >= 50 {
      st.tick_acc_ms = st.tick_acc_ms - 50
      let dirty_before = w.dirty_list.length()
      let (processed, falls) = w.step_block_updates()
      let mut tick_mutated = false
      for ev in falls {
        mark_voxel_dirty(st, ev.x, ev.z)
        tick_mutated = true
        if !st.entities.spawn_falling_block(ev) {
          w.defer_falling_block(ev)
        }
      }
      if w.dirty_list.length() > dirty_before {
        for di = dirty_before; di < w.dirty_list.length(); di = di + 1 {
          let idx = w.dirty_list[di]
          if idx >= 0 && idx < 64 {
            st.dirty_chunk_mask = st.dirty_chunk_mask | (1UL << idx)
          }
        }
        if !tick_mutated {
          st.voxel_dirty_gen = st.voxel_dirty_gen + 1
          tick_mutated = true
        }
      } else if processed > 0 && !tick_mutated {
        st.voxel_dirty_gen = st.voxel_dirty_gen + 1
      }
    }

    // Furnaces tick while world runs (`SC2-008`), only for real Furnace blocks (`P1-2`)
    if st.v3_mode_enabled {
      for entry in st.v3_furnaces {
        let (vpos, furn) = entry
        if !v3_has_valid_block_at(st, vpos, @world.BLOCK_FURNACE) {
          continue
        }
        if furn.tick(dt_ms, false) {
          if furn.state == Burning {
            st.push_audio(
              "smelt_fire",
              vpos.x.to_double() + 0.5,
              vpos.y.to_double() + 0.5,
              vpos.z.to_double() + 0.5,
            )
          }
        }
      }
    } else {
      for entry in st.furnaces.furnaces {
        let (pos, furn) = entry
        if !has_valid_block_at(st, pos, @world.BLOCK_FURNACE) {
          continue
        }
        if furn.tick(dt_ms, false) {
          let cur_meta = w.get_meta(pos.x, pos.y, pos.z)
          let next_meta = if furn.state == Burning {
            cur_meta | 1
          } else {
            cur_meta & 0xFE
          }
          if next_meta != cur_meta {
            if w.set_meta(pos.x, pos.y, pos.z, next_meta) {
              mark_voxel_dirty(st, pos.x, pos.z)
            }
          } else {
            let _ = w.set_meta(pos.x, pos.y, pos.z, next_meta)
          }
          if furn.state == Burning {
            st.push_audio(
              "smelt_fire",
              pos.x.to_double() + 0.5,
              pos.y.to_double() + 0.5,
              pos.z.to_double() + 0.5,
            )
          }
        }
      }
    }

    // Player vitals (hunger, regen, starvation, oxygen/drowning, fall damage, void) (`SC2-002`..`SC2-004`)
    let moving = fwd.abs() > 0.01 || strafe.abs() > 0.01 || jump
    let (vitals_hurt, death_drops) = st.vitals.step(
      dt_ms,
      st.mode,
      st.difficulty,
      p,
      st.inv,
      is_active=moving || p.sprinting,
    )
    if vitals_hurt {
      st.push_audio("hurt_impact", p.x, p.y, p.z)
    }
    if !death_drops.is_empty() {
      let _ = emit_drops_conserving(st, death_drops, true)
    }

    // Spawn sanctuary protection grace window (prevents instant monster death on spawn/respawn)
    let entity_mode = if st.spawn_grace_ms > 0 {
      st.spawn_grace_ms = st.spawn_grace_ms - dt_ms
      if st.spawn_grace_ms < 0 {
        st.spawn_grace_ms = 0
      }
      @survival.GameMode::Creative
    } else {
      st.mode
    }

    // Living entities, A* mobs, combat, item pickup & falling blocks (`SC2-011`, `SC2-012`, `SC2-SFX-002`)
    let (was_stalker_telegraph, _, _, _, _, _) = st.entities.active_stalker_telegraph()
    let prev_falling_count = st.entities.falling_count
    let ent_dirty_before = w.dirty_list.length()
    let (mob_hurt, hints) = st.entities.step(
      w,
      p,
      st.vitals,
      st.inv,
      entity_mode,
      st.sky,
      dt_ms,
      skip_items=st.v3_mode_enabled,
    )
    if st.v3_mode_enabled {
      resolve_v3_dropped_items(st, clamped_dt)
      resolve_v3_mobs_grounding(st, clamped_dt)
    }
    // Moonglow companion pair follows player independently of EntityWorld (`SC3-C-017`..`SC3-C-020`)
    st.moonglows.step(p.x, p.y, p.z, clamped_dt)

    // Step live SelûneCraft v3 subsystems (Astral Forges, Lunar Conduits, signed-key ChunkStreamer)
    for _, forge in st.v3_forges {
      forge.step(dt_ms)
    }
    if !st.v3_conduits.is_settled() {
      st.v3_conduits.apply_tick([])
    }
    if st.v3_mode_enabled {
      let _ = st.v3_streamer.update(
        chunk_key_from_world_pos(p.x, p.z),
        st.v3_streamer.settings(),
      )
    }
    st.v3_batcher.begin_frame()
    let _ = st.v3_batcher.finalize_batches()
    if w.dirty_list.length() > ent_dirty_before {
      for di = ent_dirty_before; di < w.dirty_list.length(); di = di + 1 {
        let idx = w.dirty_list[di]
        if idx >= 0 && idx < 64 {
          st.dirty_chunk_mask = st.dirty_chunk_mask | (1UL << idx)
        }
      }
      st.voxel_dirty_gen = st.voxel_dirty_gen + 1
    } else if st.entities.falling_count < prev_falling_count {
      st.voxel_dirty_gen = st.voxel_dirty_gen + 1
    }
    if st.vitals.dead {
      st.combat_press_locked = false
      st.break_held = false
      st.mining.reset()
      reset_mining_cue_state(st)
    }
    if mob_hurt && st.vitals.dead {
      // Drop inventory if mob attack killed the player this tick
      let m_drops = if @survival.mode_drops_blocks(st.mode) {
        st.inv.drain_all_as_drops(p.x, p.y + 0.5, p.z)
      } else {
        []
      }
      let _ = emit_drops_conserving(st, m_drops, true)
    }
    let mut saw_stalker_telegraph_hint = false
    for h in hints {
      if h.cue == "stalker_telegraph" {
        saw_stalker_telegraph_hint = true
      }
      st.push_audio(
        h.cue,
        h.x,
        h.y,
        h.z,
        emitter_id=if h.entity_id > 0 {
          h.entity_id
        } else {
          nearest_mob_emitter_id(st, h.x, h.z)
        },
      )
    }
    let (now_stalker_telegraph, st_ox, st_oz, _, _, _) = st.entities.active_stalker_telegraph()
    if !was_stalker_telegraph &&
      now_stalker_telegraph &&
      !saw_stalker_telegraph_hint {
      st.push_audio(
        "stalker_telegraph",
        st_ox,
        p.y + EYE_HEIGHT,
        st_oz,
        emitter_id=nearest_mob_emitter_id(st, st_ox, st_oz),
      )
    }
    st.observe_prospector_inventory()
    // Decay and expire gameplay cue captions (`SCG-015`)
    let mut ci = 0
    while ci < st.captions.length() {
      st.captions[ci].ttl_ms = st.captions[ci].ttl_ms - dt_ms
      if st.captions[ci].ttl_ms <= 0 {
        let _ = st.captions.remove(ci)
      } else {
        ci = ci + 1
      }
    }
  }

  let (v3_hit_end, ray) = raycast_active_world_v3(st, RAY_MAX_DIST)
  let pv = compute_placement_preview_with_ray(st, ray, v3_hit=Some(v3_hit_end))
  browser_sync_hud_overlays_with_preview(st, pv)
  serialize_hud_with_ray(st, ray, pv, v3_hit=Some(v3_hit_end))
}

///|
/// v1 export 3: Select hotbar slot `0..8` and return placeable block ID (or 0 for tool/hand).
#export_name("mc_set_slot")
pub fn mc_set_slot(slot : Int32) -> Int32 {
  let st = get_or_init_state()
  let s = normalize_slot(slot)
  st.player.selected_slot = s
  let (bid, _, _, _, _, _) = selected_slot_info(st)
  bid
}

///|
/// v1 export 4: Set time-of-day in `[0.0, 1.0)`.
#export_name("mc_set_time")
pub fn mc_set_time(tod : Double) -> Unit {
  let st = get_or_init_state()
  st.sky.tod = wrap_tod(tod)
}

///|
/// Lightweight O(1) query returning the engine's current recommended OST chapter ID
/// after a time/position change, avoiding a full telemetry snapshot in key handlers.
#export_name("mc_current_ost_track")
pub fn mc_current_ost_track() -> String {
  let st = get_or_init_state()
  let (_, _, ost_track, _) = compute_ost_track(st)
  ost_track
}

///|
/// v1 export 5 (v2 behavior per `design.md` §3):
/// In Creative, breaks instantly and returns broken block ID.
/// In Survival, starts hold-to-break progress instead of instant breaking and returns target block ID.
#export_name("mc_break")
pub fn mc_break() -> Int32 {
  let st = get_or_init_state()
  if st.vitals.dead {
    return 0
  }
  let (_, break_mining_ok, _) = @formal_kernels.combat_mining_dispatch(
    1,
    if st.combat_press_locked { 1 } else { 0 },
    0,
    0,
  )
  if break_mining_ok == 0 {
    return 0
  }
  let p = st.player
  let w = st.world
  let (v3_hit, ray) = raycast_active_world_v3(st, RAY_MAX_DIST)
  if !ray.hit || !@world.block_is_breakable(ray.block_id) {
    return 0
  }
  if (
      ray.block_id == @world.BLOCK_CHEST || ray.block_id == @world.BLOCK_FURNACE
    ) &&
    !can_break_container_safely(
      st,
      ray.block_id,
      ray.bx,
      ray.by,
      ray.bz,
      v3_pos=if st.v3_mode_enabled {
        Some({ x: v3_hit.bx, y: v3_hit.by, z: v3_hit.bz })
      } else {
        None
      },
    ) {
    refuse_full_container_break(st, ray.block_id)
    st.mining.reset()
    reset_mining_cue_state(st)
    return 0
  }
  if @survival.mode_instant_break(st.mode) {
    let broken = ray.block_id
    if st.v3_mode_enabled {
      if !v3_set_block_at(
          st,
          v3_hit.bx,
          v3_hit.by,
          v3_hit.bz,
          @world.BLOCK_AIR,
          0,
        ) {
        return 0
      }
    } else {
      let had_door_above = w.supported_door_above(ray.bx, ray.by, ray.bz)
      if broken == @world.BLOCK_DOOR {
        w.break_door_pair(ray.bx, ray.by, ray.bz)
      } else {
        let _ = w.set_block(ray.bx, ray.by, ray.bz, @world.BLOCK_AIR)
        if had_door_above {
          w.break_door_pair(ray.bx, ray.by + 1, ray.bz)
        }
      }
      mark_voxel_dirty_with_neighbors(st, ray.bx, ray.bz)
    }
    reset_mining_cue_state(st)
    complete_block_break(
      st,
      broken,
      ray.bx,
      ray.by,
      ray.bz,
      [],
      v3_pos=if st.v3_mode_enabled {
        Some({ x: v3_hit.bx, y: v3_hit.by, z: v3_hit.bz })
      } else {
        None
      },
    )
    broken
  } else {
    st.break_held = true
    @survival.begin_mining(st.mining, st.inv, p.selected_slot, ray)
    emit_mining_progress_cue(
      st,
      ray.block_id,
      ray.bx,
      ray.by,
      ray.bz,
      st.mining.stage,
    )
    ray.block_id
  }
}

///|
/// v1 export 6 (v2 survival consumption, functional block metadata, half blocks, unified preview):
/// Places the selected hotbar block using `compute_placement_preview(st)` as its single source of truth
/// (`SC2-001`, `SCG-010`, `SCG-017`, `SCG-018`, `SCG-019`).
#export_name("mc_place")
pub fn mc_place() -> Int32 {
  let st = get_or_init_state()
  let pv = compute_placement_preview(st)
  if !pv.active || !pv.valid {
    return 0
  }
  let p = st.player
  let w = st.world
  let slot = normalize_slot(p.selected_slot)
  let bid = pv.block_id
  let facing = player_facing(p.yaw)
  let placed_ok = if st.v3_mode_enabled {
    v3_set_block_at(
      st,
      pv.target_x64,
      pv.target_y,
      pv.target_z64,
      bid,
      pv.half_block_meta,
    )
  } else if pv.shape == "starroot_cutting" {
    w.plant_starroot_cutting(pv.target_x, pv.target_y, pv.target_z)
  } else if bid == @world.BLOCK_DOOR {
    w.place_door(pv.target_x, pv.target_y, pv.target_z, facing)
  } else if bid == @world.BLOCK_TORCH {
    w.place_torch(
      pv.target_x,
      pv.target_y,
      pv.target_z,
      pv.hit_x,
      pv.hit_y,
      pv.hit_z,
    )
  } else if pv.half_block_meta == 1 || pv.half_block_meta == 2 {
    w.set_block_with_meta(
      pv.target_x,
      pv.target_y,
      pv.target_z,
      bid,
      pv.half_block_meta,
    )
  } else if bid == @world.BLOCK_CHEST || bid == @world.BLOCK_FURNACE {
    w.set_block_with_meta(
      pv.target_x,
      pv.target_y,
      pv.target_z,
      bid,
      (facing & 3) << 4,
    )
  } else {
    w.set_block(pv.target_x, pv.target_y, pv.target_z, bid)
  }
  if !placed_ok {
    return 0
  }
  if !st.v3_mode_enabled {
    mark_voxel_dirty(st, pv.target_x, pv.target_z)
  }
  if @survival.mode_consumes_placed(st.mode) {
    let _ = st.inv.consume_one(slot)
  }
  p.blocks_placed = p.blocks_placed + 1
  st.push_audio(
    "place_block",
    pv.target_x.to_double() + 0.5,
    pv.target_y.to_double() + 0.5,
    pv.target_z.to_double() + 0.5,
  )
  bid
}

///|
/// `SCG-018` export: Explicit placement against any block (including chests, furnaces, crafting tables,
/// and doors) without opening or toggling the target block.
#export_name("mc_place_explicit")
pub fn mc_place_explicit() -> Int32 {
  mc_place()
}

///|
/// v1 export 7: Return count of dirty chunks awaiting remeshing.
#export_name("mc_dirty_count")
pub fn mc_dirty_count() -> Int32 {
  get_or_init_state().world.dirty_count()
}

///|
/// `SC2-NAV-013` export: Monotonic voxel mutation generation counter so autosave avoids
/// full 602k-voxel hashing on unchanged ticks.
#export_name("mc_voxel_dirty_gen")
pub fn mc_voxel_dirty_gen() -> Int32 {
  get_or_init_state().voxel_dirty_gen
}

///|
/// `SC2-NAV-013` export: Count of chunks marked mutated in `dirty_chunk_mask`.
#export_name("mc_dirty_chunk_count")
pub fn mc_dirty_chunk_count() -> Int32 {
  popcount_u64(get_or_init_state().dirty_chunk_mask)
}

///|
/// `SC2-NAV-007` export: Current monotonic navigation input ownership epoch.
#export_name("mc_nav_epoch")
pub fn mc_nav_epoch() -> Int32 {
  nav_input_epoch.val
}

///|
/// `SC2-NAV-011` export: Arm the 220 ms post-unlock Escape routing guard on pointer-lock exit.
#export_name("mc_arm_escape_guard")
pub fn mc_arm_escape_guard(now_ms : Double) -> Double {
  get_or_init_state().kbd.arm_escape_unlock_guard(now_ms)
}

///|
/// `SC2-NAV-011` export: Check whether the 220 ms Escape routing guard is active at `now_ms`.
#export_name("mc_escape_guard_active")
pub fn mc_escape_guard_active(now_ms : Double) -> Bool {
  get_or_init_state().kbd.is_escape_guarded(now_ms)
}

///|
/// v1 export 8 (v2 stride 11 + cutout buffer): Pop next dirty chunk as JSON (or `""` if none).
#export_name("mc_pop_chunk_mesh")
pub fn mc_pop_chunk_mesh() -> String {
  let st = get_or_init_state()
  let w = st.world
  let idx = w.pop_dirty_chunk()
  if idx < 0 {
    return ""
  }
  let mesh = @mesher.mesh_chunk(w, idx)
  let solid_blocks = count_chunk_solid_blocks(w, idx)
  let est_bytes = 220 +
    (
      mesh.solid.length() +
      mesh.water.length() +
      mesh.glass.length() +
      mesh.cutout.length()
    ) *
    6
  let buf = StringBuilder(capacity=est_bytes)
  buf.write_string("{\"idx\":")
  buf.write_string(idx.to_string())
  buf.write_string(",\"cx\":")
  buf.write_string(mesh.cx.to_string())
  buf.write_string(",\"cz\":")
  buf.write_string(mesh.cz.to_string())
  buf.write_string(",\"stride\":")
  buf.write_string(@mesher.VERTEX_FLOATS.to_string())
  buf.write_string(",\"quads\":")
  buf.write_string(mesh.quad_count.to_string())
  buf.write_string(",\"glass_quads\":")
  buf.write_string(mesh.glass_quads.to_string())
  buf.write_string(",\"cutout_quads\":")
  buf.write_string(mesh.cutout_quads.to_string())
  buf.write_string(",\"solidBlocks\":")
  buf.write_string(solid_blocks.to_string())
  buf.write_string(",\"worldVoxels\":")
  buf.write_string(TOTAL_WORLD_VOXELS.to_string())
  buf.write_string(",\"solid\":")
  write_num_array(buf, mesh.solid)
  buf.write_string(",\"water\":")
  write_num_array(buf, mesh.water)
  buf.write_string(",\"glass\":")
  write_num_array(buf, mesh.glass)
  buf.write_string(",\"cutout\":")
  write_num_array(buf, mesh.cutout)
  buf.write_char('}')
  buf.to_string()
}

///|
/// v2 export 22: Pop next dirty chunk into binary `Float32Array` buffers (`mc_mesh_buffer`).
/// Returns chunk index (`0..48`) or `-1` when no dirty chunk remains.
#export_name("mc_pop_chunk_mesh_bin")
pub fn mc_pop_chunk_mesh_bin() -> Int32 {
  let st = get_or_init_state()
  let w = st.world
  let idx = w.pop_dirty_chunk()
  if idx < 0 {
    return -1
  }
  let mesh = @mesher.mesh_chunk(w, idx)
  st.last_bin_solid = float32_buf_from_doubles(mesh.solid)
  st.last_bin_water = float32_buf_from_doubles(mesh.water)
  st.last_bin_glass = float32_buf_from_doubles(mesh.glass)
  st.last_bin_cutout = float32_buf_from_doubles(mesh.cutout)
  idx
}

///|
/// v2 export 23: Return the `Float32Array` buffer for the last popped chunk (`kind`: 0=solid, 1=water, 2=glass, 3=cutout).
#export_name("mc_mesh_buffer")
pub fn mc_mesh_buffer(kind : Int32) -> Float32Buf {
  let st = get_or_init_state()
  match kind {
    0 => st.last_bin_solid
    1 => st.last_bin_water
    2 => st.last_bin_glass
    3 => st.last_bin_cutout
    _ => float32_buf_empty()
  }
}

///|
/// v2 export 2: Set hold-to-break input state and return current crack stage (`0..4`, `SC2-009`, `SCG-012`, `SC2-SFX-003`).
/// Unconditionally clears `combat_press_locked` on release (`held == false`).
/// When unlocked and holding break on a solid breakable voxel in Survival, emits immediate
/// stage-0 mining contact SFX on frame 0 without waiting for stage 1.
#export_name("mc_set_break_held")
pub fn mc_set_break_held(held : Bool) -> Int32 {
  let st = get_or_init_state()
  if !held {
    st.combat_press_locked = false
    let _ = apply_combat_mining_dispatch(st, 0, 0, 0, 0)
    st.break_held = false
    st.mining.reset()
    reset_mining_cue_state(st)
    return 0
  }
  if st.vitals.dead {
    st.break_held = false
    st.mining.reset()
    reset_mining_cue_state(st)
    return 0
  }
  let (_, mining_ok, _) = apply_combat_mining_dispatch(
    st,
    1,
    if st.combat_press_locked { 1 } else { 0 },
    0,
    0,
  )
  st.break_held = mining_ok != 0
  if mining_ok == 0 {
    reset_mining_cue_state(st)
    return 0
  }
  if !@survival.mode_instant_break(st.mode) {
    let ray = raycast_active_world(st, RAY_MAX_DIST)
    if ray.hit && @world.block_is_breakable(ray.block_id) {
      if (
          ray.block_id == @world.BLOCK_CHEST ||
          ray.block_id == @world.BLOCK_FURNACE
        ) &&
        !can_break_container_safely(st, ray.block_id, ray.bx, ray.by, ray.bz) {
        refuse_full_container_break(st, ray.block_id)
        st.mining.reset()
        reset_mining_cue_state(st)
        return 0
      }
      @survival.begin_mining(st.mining, st.inv, st.player.selected_slot, ray)
      emit_mining_progress_cue(
        st,
        ray.block_id,
        ray.bx,
        ray.by,
        ray.bz,
        st.mining.stage,
      )
    } else {
      st.mining.reset()
      reset_mining_cue_state(st)
    }
  }
  st.mining.stage
}

///|
/// v2 export 3: Return active mining break progress JSON (`{pos, elapsed_ms, required_ms, stage, active}`).
#export_name("mc_mining_progress")
pub fn mc_mining_progress() -> String {
  let st = get_or_init_state()
  let m = st.mining
  let buf = StringBuilder(capacity=96)
  buf.write_string("{\"pos\":[")
  buf.write_string(m.bx.to_string())
  buf.write_char(',')
  buf.write_string(m.by.to_string())
  buf.write_char(',')
  buf.write_string(m.bz.to_string())
  buf.write_string("],\"elapsed_ms\":")
  buf.write_string(m.elapsed_ms.to_string())
  buf.write_string(",\"required_ms\":")
  buf.write_string(m.required_ms.to_string())
  buf.write_string(",\"stage\":")
  buf.write_string(m.stage.to_string())
  buf.write_string(",\"active\":")
  buf.write_string(if m.active { "true" } else { "false" })
  buf.write_char('}')
  buf.to_string()
}

///|
/// v2 export 4: Interact with targeted block (Door toggle, Chest, Crafting Table, Furnace) or eat held food (`100`).
/// Returns block ID used (`18/19/20/22`), `100` if food eaten, `0` if refused, or `-1` if no target.
#export_name("mc_use")
pub fn mc_use() -> Int32 {
  let st = get_or_init_state()
  if st.vitals.dead {
    return 0
  }
  let p = st.player
  let w = st.world
  let (v3_hit, ray) = raycast_active_world_v3(st, RAY_MAX_DIST)
  if ray.hit {
    let bid = ray.block_id
    if st.v3_mode_enabled {
      let vpos : V3BlockPos = { x: v3_hit.bx, y: v3_hit.by, z: v3_hit.bz }
      if bid == @world.BLOCK_DOOR {
        let is_open = st.v3_door_open.get(vpos).unwrap_or(false)
        if is_open && v3_voxel_overlaps_player(p, vpos.x, vpos.y, vpos.z) {
          return 0
        }
        let next_open = !is_open
        st.v3_door_open[vpos] = next_open
        let _ = v3_set_block_at(
          st,
          vpos.x,
          vpos.y,
          vpos.z,
          @world.BLOCK_DOOR,
          if next_open { 1 } else { 0 },
        )
        st.push_audio(
          "ui_click",
          vpos.x.to_double() + 0.5,
          vpos.y.to_double() + 0.5,
          vpos.z.to_double() + 0.5,
        )
        return bid
      }
      if bid == @world.BLOCK_CHEST {
        let _ = v3_get_or_create_chest(st, vpos)
        st.open_screen = "chest"
        st.v3_open_pos = Some(vpos)
        st.open_pos = Some({ x: ray.bx, y: ray.by, z: ray.bz })
        st.push_audio(
          "chest_open",
          vpos.x.to_double() + 0.5,
          vpos.y.to_double() + 0.5,
          vpos.z.to_double() + 0.5,
        )
        return bid
      }
      if bid == @world.BLOCK_CRAFTING_TABLE {
        st.open_screen = "crafting"
        st.v3_open_pos = Some(vpos)
        st.open_pos = Some({ x: ray.bx, y: ray.by, z: ray.bz })
        st.push_audio(
          "ui_click",
          vpos.x.to_double() + 0.5,
          vpos.y.to_double() + 0.5,
          vpos.z.to_double() + 0.5,
        )
        return bid
      }
      if bid == @world.BLOCK_FURNACE {
        let _ = v3_get_or_create_furnace(st, vpos)
        st.open_screen = "furnace"
        st.v3_open_pos = Some(vpos)
        st.open_pos = Some({ x: ray.bx, y: ray.by, z: ray.bz })
        st.push_audio(
          "ui_click",
          vpos.x.to_double() + 0.5,
          vpos.y.to_double() + 0.5,
          vpos.z.to_double() + 0.5,
        )
        return bid
      }
    } else if bid == @world.BLOCK_DOOR {
      let dmeta = w.get_meta(ray.bx, ray.by, ray.bz)
      let is_open = (dmeta & 1) != 0
      if is_open {
        // Closing an open door makes both halves solid: reject if player overlaps either half (`P1-9`)
        let is_upper = (dmeta & 2) != 0
        let lower_y = if is_upper { ray.by - 1 } else { ray.by }
        let upper_y = lower_y + 1
        if @physics.voxel_overlaps_player(p, ray.bx, lower_y, ray.bz) ||
          @physics.voxel_overlaps_player(p, ray.bx, upper_y, ray.bz) {
          return 0
        }
      }
      if w.toggle_door(ray.bx, ray.by, ray.bz) {
        mark_voxel_dirty(st, ray.bx, ray.bz)
        st.push_audio(
          "ui_click",
          ray.bx.to_double() + 0.5,
          ray.by.to_double() + 0.5,
          ray.bz.to_double() + 0.5,
        )
        return bid
      }
      return 0
    }
    if bid == @world.BLOCK_CHEST {
      let pos : @survival.BlockPos = { x: ray.bx, y: ray.by, z: ray.bz, }
      let _ = st.chests.get_or_create(pos)
      st.open_screen = "chest"
      st.open_pos = Some(pos)
      st.push_audio(
        "chest_open",
        ray.bx.to_double() + 0.5,
        ray.by.to_double() + 0.5,
        ray.bz.to_double() + 0.5,
      )
      return bid
    }
    if bid == @world.BLOCK_CRAFTING_TABLE {
      st.open_screen = "crafting"
      st.open_pos = Some({ x: ray.bx, y: ray.by, z: ray.bz, })
      st.push_audio(
        "ui_click",
        ray.bx.to_double() + 0.5,
        ray.by.to_double() + 0.5,
        ray.bz.to_double() + 0.5,
      )
      return bid
    }
    if bid == @world.BLOCK_FURNACE {
      let pos : @survival.BlockPos = { x: ray.bx, y: ray.by, z: ray.bz, }
      let _ = st.furnaces.get_or_create(pos)
      st.open_screen = "furnace"
      st.open_pos = Some(pos)
      st.push_audio(
        "ui_click",
        ray.bx.to_double() + 0.5,
        ray.by.to_double() + 0.5,
        ray.bz.to_double() + 0.5,
      )
      return bid
    }
  }
  // Check if holding edible food (`SC2-002`)
  let slot = normalize_slot(p.selected_slot)
  match st.inv.slots[slot] {
    Stack(it, c, _) if c > 0 && it.food_value() > 0 =>
      if st.vitals.eat(it) {
        if @survival.mode_consumes_placed(st.mode) {
          let _ = st.inv.consume_one(slot)
        }
        st.push_audio("eat_food", p.x, p.y + EYE_HEIGHT, p.z)
        return 100
      } else {
        return 0
      }
    _ => ()
  }
  if ray.hit {
    0
  } else {
    -1
  }
}

///|
/// Solid line-of-sight check over live loaded v3 chunks (`st.v3_world_chunks`)
/// so v3 melee attacks raycast real v3 terrain instead of ghost v2 `st.world`.
fn v3_has_solid_los(
  st : EngineState,
  x0 : Double,
  y0 : Double,
  z0 : Double,
  x1 : Double,
  y1 : Double,
  z1 : Double,
) -> Bool {
  let dx = x1 - x0
  let dy = y1 - y0
  let dz = z1 - z0
  let dist = (dx * dx + dy * dy + dz * dz).sqrt()
  if dist <= 0.15 {
    return true
  }
  let steps = (dist / 0.2).to_int()
  let n = if steps < 1 { 1 } else { steps }
  for s = 1; s < n; s = s + 1 {
    let t = s.to_double() / n.to_double()
    let sx = @math.floor(x0 + dx * t).to_int64()
    let sy = @math.floor(y0 + dy * t).to_int()
    let sz = @math.floor(z0 + dz * t).to_int64()
    match v3_block_at(st, sx, sy, sz) {
      Some(bid) =>
        if @world.block_is_solid(bid) &&
          !@world.block_is_cross_quad(bid) &&
          bid != @world.BLOCK_WATER &&
          bid != @world.BLOCK_GLASS &&
          bid != @world.BLOCK_LEAVES &&
          bid != @world.BLOCK_SILVERPINE_LEAVES {
          return false
        }
      None => ()
    }
  }
  true
}

///|
/// v2/v3 export 5: Melee attack against the closest mob within range (`SC2-012`, `SCG-012`, `SC2-SFX-002`);
/// classifies HitDealt vs GlancedInvuln vs NoTarget via `@formal_kernels.combat_mining_dispatch`.
/// In v3 mode, uses real `v3_block_at` LOS, syncs pending `cam_ctrl` mouse angles,
/// decrements held weapon durability on confirmed hit, and emits crisp HUD + audio feedback.
#export_name("mc_attack")
pub fn mc_attack() -> Int32 {
  let st = get_or_init_state()
  if st.vitals.dead {
    return 0
  }
  let c = cam_ctrl.val
  if (c.target_yaw - c.yaw).abs() > 1.0e-9 ||
    (c.target_pitch - c.pitch).abs() > 1.0e-9 {
    let ny = wrap_yaw_rad(c.target_yaw)
    let np = clamp_d(c.target_pitch, -MAX_PITCH, MAX_PITCH)
    c.set_angles(ny, np)
    st.player.yaw = ny
    st.player.pitch = np
  }
  let slot = normalize_slot(st.player.selected_slot)
  let held = st.inv.slots[slot]
  let outcome = if st.v3_mode_enabled {
    st.entities.player_melee_attack_classified(
      st.player,
      held,
      los_fn=fn(x0, y0, z0, x1, y1, z1) {
        v3_has_solid_los(st, x0, y0, z0, x1, y1, z1)
      },
    )
  } else {
    st.entities.player_melee_attack_classified(st.player, held, world=st.world)
  }
  let (mob_in_arc, mob_invuln, dealt_dmg, audio_hint) = match outcome {
    HitDealt(dmg, h) => (1, 0, dmg, Some(h))
    GlancedInvuln(h) => (1, 1, 0, Some(h))
    NoTarget => (0, 0, 0, None)
  }
  let (next_lock, mining_ok, glance) = apply_combat_mining_dispatch(
    st, 1, 0, mob_in_arc, mob_invuln,
  )
  if glance != 0 {
    st.last_attack_outcome = "glance"
    st.set_hud_message("Glancing blow")
    match audio_hint {
      Some(h) =>
        st.push_audio(
          "combat_glance",
          h.x,
          h.y,
          h.z,
          emitter_id=nearest_mob_emitter_id(st, h.x, h.z),
        )
      None =>
        st.push_audio(
          "combat_glance",
          st.player.x,
          st.player.y + EYE_HEIGHT,
          st.player.z,
        )
    }
    0
  } else if next_lock != 0 && mining_ok == 0 {
    st.last_attack_outcome = "hit"
    if dealt_dmg > 0 {
      if st.mode != @survival.Creative {
        match st.inv.slots[slot] {
          @survival.Stack(it, cnt, dur) if cnt > 0 && it.max_durability() > 0 => {
            let next_dur = dur - 1
            if next_dur <= 0 {
              st.inv.slots[slot] = @survival.Empty
            } else {
              st.inv.slots[slot] = @survival.Stack(it, cnt, next_dur)
            }
          }
          _ => ()
        }
      }
      let target_name = if st.entities.last_hit_mob_name.length() > 0 {
        st.entities.last_hit_mob_name
      } else {
        "Creature"
      }
      if st.entities.last_hit_killed {
        st.set_hud_message("Defeated " + target_name + "!")
      } else {
        st.set_hud_message(
          "Hit " + target_name + " (-" + dealt_dmg.to_string() + ")",
        )
      }
    }
    match audio_hint {
      Some(h) =>
        st.push_audio(
          "hurt_impact",
          h.x,
          h.y,
          h.z,
          emitter_id=nearest_mob_emitter_id(st, h.x, h.z),
        )
      None =>
        st.push_audio(
          "hurt_impact",
          st.player.x,
          st.player.y + EYE_HEIGHT,
          st.player.z,
        )
    }
    dealt_dmg
  } else {
    st.last_attack_outcome = "none"
    st.push_audio(
      "combat_swing",
      st.player.x,
      st.player.y + EYE_HEIGHT,
      st.player.z,
    )
    0
  }
}

///|
/// Returns true iff the most recent `mc_attack()` defeated a creature.
pub fn mc_last_attack_killed() -> Bool {
  match engine_state.val {
    Some(st) => st.entities.last_hit_killed
    None => false
  }
}

///|
/// Returns the last melee attack classification (`"hit"`, `"glance"`, `"none"`).
pub fn mc_last_attack_outcome() -> String {
  match engine_state.val {
    Some(st) => st.last_attack_outcome
    None => ""
  }
}

///|
/// v2 export 6: Return full 36-slot inventory + cursor + 9-slot crafting grid JSON (`SC2-005`).
#export_name("mc_inventory")
pub fn mc_inventory() -> String {
  let st = get_or_init_state()
  let buf = StringBuilder(capacity=1024)
  buf.write_string("{\"slots\":[")
  for i in 0..<@survival.INVENTORY_SLOTS {
    if i > 0 {
      buf.write_char(',')
    }
    write_slot_json(buf, st.inv.slots[i])
  }
  buf.write_string("],\"cursor\":")
  write_slot_json(buf, st.inv.cursor)
  buf.write_string(",\"craftGrid\":[")
  for i in 0..<@survival.CRAFT_GRID_SLOTS {
    if i > 0 {
      buf.write_char(',')
    }
    write_slot_json(buf, st.inv.craft_grid[i])
  }
  buf.write_string("],\"selected\":")
  buf.write_string(normalize_slot(st.player.selected_slot).to_string())
  buf.write_char('}')
  buf.to_string()
}

///|
fn serialize_chest_json(
  x : Int32,
  y : Int32,
  z : Int32,
  chest : @survival.Container,
) -> String {
  let buf = StringBuilder(capacity=512)
  buf.write_string("{\"pos\":[")
  buf.write_string(x.to_string())
  buf.write_char(',')
  buf.write_string(y.to_string())
  buf.write_char(',')
  buf.write_string(z.to_string())
  buf.write_string("],\"slots\":[")
  for i in 0..<@survival.CHEST_SLOTS {
    if i > 0 {
      buf.write_char(',')
    }
    write_slot_json(buf, chest.slots[i])
  }
  buf.write_string("]}")
  buf.to_string()
}

///|
fn serialize_furnace_json(
  x : Int32,
  y : Int32,
  z : Int32,
  furn : @survival.Furnace,
) -> String {
  let buf = StringBuilder(capacity=256)
  buf.write_string("{\"pos\":[")
  buf.write_string(x.to_string())
  buf.write_char(',')
  buf.write_string(y.to_string())
  buf.write_char(',')
  buf.write_string(z.to_string())
  buf.write_string("],\"input\":")
  write_slot_json(buf, furn.input)
  buf.write_string(",\"fuel\":")
  write_slot_json(buf, furn.fuel)
  buf.write_string(",\"output\":")
  write_slot_json(buf, furn.output)
  buf.write_string(",\"burn_left_ms\":")
  buf.write_string(furn.burn_left_ms.to_string())
  buf.write_string(",\"burn_total_ms\":")
  buf.write_string(furn.burn_total_ms.to_string())
  buf.write_string(",\"progress_ms\":")
  buf.write_string(furn.progress_ms.to_string())
  buf.write_string(",\"smelt_total_ms\":")
  buf.write_string(@survival.SMELT_TIME_MS.to_string())
  buf.write_string(",\"state\":")
  write_json_str(buf, furn.state.to_name())
  buf.write_char('}')
  buf.to_string()
}

///|
/// v2 export 7: Click inventory slot `0..35` or craft grid `36..44` (`button`: 0=left, 1=right; `shift`).
/// Enforces 2x2 hand crafting slots (`36..39`) unless backed by an active nearby Crafting Table (`P1-3`).
#export_name("mc_inv_click")
pub fn mc_inv_click(slot : Int32, button : Int32, shift : Bool) -> Int32 {
  let st = get_or_init_state()
  if st.vitals.dead {
    return 0
  }
  // Enforce 2x2 crafting grid away from a Crafting Table (`P1-3`)
  if slot >= @survival.INVENTORY_SLOTS + 4 && !has_active_crafting_table(st) {
    return 0
  }
  // If a chest is open and shift-clicking an inventory slot, transfer directly into chest!
  if shift &&
    slot >= 0 &&
    slot < @survival.INVENTORY_SLOTS &&
    st.open_screen == "chest" {
    if st.v3_mode_enabled {
      match st.v3_open_pos {
        Some(vpos) if v3_has_valid_block_at(st, vpos, @world.BLOCK_CHEST) &&
          v3_is_within_reach(st.player, vpos) => {
          let chest = v3_get_or_create_chest(st, vpos)
          if chest.click_slot(@survival.CHEST_SLOTS + slot, st.inv, button, true) {
            st.push_audio("ui_click", st.player.x, st.player.y, st.player.z)
            return 1
          }
          return 0
        }
        _ => ()
      }
    } else {
      match st.open_pos {
        Some(pos) if has_valid_block_at(st, pos, @world.BLOCK_CHEST) &&
          is_within_reach(st.player, pos) => {
          let chest = st.chests.get_or_create(pos)
          if chest.click_slot(@survival.CHEST_SLOTS + slot, st.inv, button, true) {
            st.push_audio("ui_click", st.player.x, st.player.y, st.player.z)
            return 1
          }
          return 0
        }
        _ => ()
      }
    }
  }
  if st.inv.click_slot(slot, button, shift) {
    st.push_audio("ui_click", st.player.x, st.player.y, st.player.z)
    1
  } else {
    0
  }
}

///|
/// v2 export 8: Drop 1 (`Q`) or whole stack (`Ctrl+Q`) from selected hotbar slot; returns dropped item count.
/// Checks merge/pool capacity before consuming from inventory so a full item pool never destroys items (`P0-3`).
#export_name("mc_drop_selected")
pub fn mc_drop_selected(whole_stack : Bool) -> Int32 {
  let st = get_or_init_state()
  if st.vitals.dead {
    return 0
  }
  let p = st.player
  let s = normalize_slot(p.selected_slot)
  let (dx, _, dz) = look_dir(p.yaw, 0.0)
  let drop_y = p.y + 1.1
  let block_y = @math.floor(drop_y).to_int()
  let mut drop_x = p.x
  let mut drop_z = p.z
  for distance in [1.2, 0.8, 0.4] {
    let x = p.x + dx * distance
    let z = p.z + dz * distance
    let bx = @math.floor(x).to_int()
    let bz = @math.floor(z).to_int()
    if bx >= 0 &&
      bx < @world.WORLD_W &&
      bz >= 0 &&
      bz < @world.WORLD_D &&
      !st.world.is_solid_at(bx, block_y, bz) &&
      @physics.has_solid_line_of_sight(st.world, p.x, drop_y, p.z, x, drop_y, z) {
      drop_x = x
      drop_z = z
      break
    }
  }
  match st.inv.slots[s] {
    Empty => 0
    Stack(it, c, d) => {
      let drop_count = if whole_stack || c <= 1 { c } else { 1 }
      let candidate : @survival.ItemDrop = {
        item: it,
        count: drop_count,
        durability: d,
        x: drop_x,
        y: drop_y,
        z: drop_z,
      }
      if !st.entities.can_accept_item(candidate) {
        return 0
      }
      match st.inv.drop_selected(s, whole_stack, drop_x, drop_y, drop_z) {
        Some(drop) => {
          let accepted = st.entities.spawn_item_or_merge(
            drop,
            pickup_delay_ms=@entities.MANUAL_DROP_PICKUP_DELAY_MS,
          )
          if accepted < drop.count {
            let _ = st.inv.add_item(
              drop.item,
              drop.count - accepted,
              durability=drop.durability,
            )
          }
          accepted
        }
        None => 0
      }
    }
  }
}

///|
/// v2 export 9: Preview crafting output for 2x2 (`grid_size=2`) or 3x3 (`grid_size=3`) grid, or `""` if none.
/// Refuses 3x3 preview unless backed by an active nearby Crafting Table session (`P1-3`).
#export_name("mc_craft_preview")
pub fn mc_craft_preview(grid_size : Int32) -> String {
  let st = get_or_init_state()
  if st.vitals.dead {
    return ""
  }
  let eff_size = if grid_size == 3 {
    if has_active_crafting_table(st) {
      3
    } else {
      return ""
    }
  } else {
    2
  }
  match @survival.craft_preview(st.inv.craft_grid, eff_size) {
    Empty => ""
    slot => {
      let buf = StringBuilder(capacity=128)
      write_slot_json(buf, slot)
      buf.to_string()
    }
  }
}

///|
/// v2 export 10: Atomically confirm crafting recipe (`SC2-007`); returns output item count added or `0`.
/// Refuses 3x3 crafting unless backed by an active nearby Crafting Table session (`P1-3`).
#export_name("mc_craft_confirm")
pub fn mc_craft_confirm(grid_size : Int32) -> Int32 {
  let st = get_or_init_state()
  if st.vitals.dead {
    return 0
  }
  let eff_size = if grid_size == 3 {
    if has_active_crafting_table(st) {
      3
    } else {
      return 0
    }
  } else {
    2
  }
  let crafted = @survival.craft_confirm(st.inv, eff_size)
  if crafted > 0 {
    st.observe_prospector_craft()
    st.push_audio("craft_anvil", st.player.x, st.player.y, st.player.z)
  }
  crafted
}

///|
/// v2 export 11: Open/query Moonstone Chest at `(x, y, z)` and return 27-slot JSON (`SC2-006`).
/// Only creates a store and opens a mutating session for a real reachable `BLOCK_CHEST` (`P1-2`).
#export_name("mc_chest_open")
pub fn mc_chest_open(x : Int32, y : Int32, z : Int32) -> String {
  let st = get_or_init_state()
  if st.v3_mode_enabled {
    let vpos : V3BlockPos = { x: x.to_int64(), y, z: z.to_int64(), }
    if v3_has_valid_block_at(st, vpos, @world.BLOCK_CHEST) {
      if !st.vitals.dead && v3_is_within_reach(st.player, vpos) {
        let chest = v3_get_or_create_chest(st, vpos)
        st.open_screen = "chest"
        st.v3_open_pos = Some(vpos)
        st.open_pos = Some({ x, y, z, })
        return serialize_chest_json(x, y, z, chest)
      }
      match st.v3_chests.get(vpos) {
        Some(chest) => return serialize_chest_json(x, y, z, chest)
        None => return ""
      }
    }
    match st.v3_chests.get(vpos) {
      Some(chest) => return serialize_chest_json(x, y, z, chest)
      None => return ""
    }
  }
  let pos : @survival.BlockPos = { x, y, z, }
  if has_valid_block_at(st, pos, @world.BLOCK_CHEST) {
    if !st.vitals.dead && is_within_reach(st.player, pos) {
      let chest = st.chests.get_or_create(pos)
      st.open_screen = "chest"
      st.open_pos = Some(pos)
      return serialize_chest_json(x, y, z, chest)
    }
    match st.chests.chests.get(pos) {
      Some(chest) => return serialize_chest_json(x, y, z, chest)
      None => return ""
    }
  }
  // Read-only query for an existing loaded chest record without creating new phantom stores
  match st.chests.chests.get(pos) {
    Some(chest) => serialize_chest_json(x, y, z, chest)
    None => ""
  }
}

///|
/// v2 export 12: Click slot inside currently open Moonstone Chest (`0..26` chest, `27..62` player inv).
/// Requires an active `"chest"` session backed by a real reachable `BLOCK_CHEST` (`P1-2`).
#export_name("mc_chest_click")
pub fn mc_chest_click(slot : Int32, button : Int32, shift : Bool) -> Int32 {
  let st = get_or_init_state()
  if st.vitals.dead || st.open_screen != "chest" {
    return 0
  }
  if st.v3_mode_enabled {
    match st.v3_open_pos {
      Some(vpos) if v3_has_valid_block_at(st, vpos, @world.BLOCK_CHEST) &&
        v3_is_within_reach(st.player, vpos) => {
        let chest = v3_get_or_create_chest(st, vpos)
        if chest.click_slot(slot, st.inv, button, shift) {
          st.observe_prospector_inventory()
          st.push_audio("ui_click", st.player.x, st.player.y, st.player.z)
          return 1
        }
        return 0
      }
      _ => return 0
    }
  }
  match st.open_pos {
    Some(pos) if has_valid_block_at(st, pos, @world.BLOCK_CHEST) &&
      is_within_reach(st.player, pos) => {
      let chest = st.chests.get_or_create(pos)
      if chest.click_slot(slot, st.inv, button, shift) {
        st.observe_prospector_inventory()
        st.push_audio("ui_click", st.player.x, st.player.y, st.player.z)
        1
      } else {
        0
      }
    }
    _ => 0
  }
}

///|
/// v2 export 13: Open/query Silverfire Furnace at `(x, y, z)` and return state JSON (`SC2-008`).
/// Only creates a store and opens a mutating session for a real reachable `BLOCK_FURNACE` (`P1-2`).
#export_name("mc_furnace_state")
pub fn mc_furnace_state(x : Int32, y : Int32, z : Int32) -> String {
  let st = get_or_init_state()
  if st.v3_mode_enabled {
    let vpos : V3BlockPos = { x: x.to_int64(), y, z: z.to_int64(), }
    if v3_has_valid_block_at(st, vpos, @world.BLOCK_FURNACE) {
      if !st.vitals.dead && v3_is_within_reach(st.player, vpos) {
        let furn = v3_get_or_create_furnace(st, vpos)
        st.open_screen = "furnace"
        st.v3_open_pos = Some(vpos)
        st.open_pos = Some({ x, y, z, })
        return serialize_furnace_json(x, y, z, furn)
      }
      match st.v3_furnaces.get(vpos) {
        Some(furn) => return serialize_furnace_json(x, y, z, furn)
        None => return ""
      }
    }
    match st.v3_furnaces.get(vpos) {
      Some(furn) => return serialize_furnace_json(x, y, z, furn)
      None => return ""
    }
  }
  let pos : @survival.BlockPos = { x, y, z, }
  if has_valid_block_at(st, pos, @world.BLOCK_FURNACE) {
    if !st.vitals.dead && is_within_reach(st.player, pos) {
      let furn = st.furnaces.get_or_create(pos)
      st.open_screen = "furnace"
      st.open_pos = Some(pos)
      return serialize_furnace_json(x, y, z, furn)
    }
    match st.furnaces.furnaces.get(pos) {
      Some(furn) => return serialize_furnace_json(x, y, z, furn)
      None => return ""
    }
  }
  // Read-only query for an existing loaded furnace record without creating new phantom stores
  match st.furnaces.furnaces.get(pos) {
    Some(furn) => serialize_furnace_json(x, y, z, furn)
    None => ""
  }
}

///|
/// v2 export 14: Click slot in currently open Silverfire Furnace (`0=in, 1=fuel, 2=out, 3..38=inv`).
/// Requires an active `"furnace"` session backed by a real reachable `BLOCK_FURNACE` (`P1-2`).
#export_name("mc_furnace_click")
pub fn mc_furnace_click(slot : Int32, button : Int32, shift : Bool) -> Int32 {
  let st = get_or_init_state()
  if st.vitals.dead || st.open_screen != "furnace" {
    return 0
  }
  if st.v3_mode_enabled {
    match st.v3_open_pos {
      Some(vpos) if v3_has_valid_block_at(st, vpos, @world.BLOCK_FURNACE) &&
        v3_is_within_reach(st.player, vpos) => {
        let furn = v3_get_or_create_furnace(st, vpos)
        if furn.click_slot(slot, st.inv, button, shift) {
          st.observe_prospector_inventory()
          st.push_audio("ui_click", st.player.x, st.player.y, st.player.z)
          return 1
        }
        return 0
      }
      _ => return 0
    }
  }
  match st.open_pos {
    Some(pos) if has_valid_block_at(st, pos, @world.BLOCK_FURNACE) &&
      is_within_reach(st.player, pos) => {
      let furn = st.furnaces.get_or_create(pos)
      if furn.click_slot(slot, st.inv, button, shift) {
        st.observe_prospector_inventory()
        st.push_audio("ui_click", st.player.x, st.player.y, st.player.z)
        1
      } else {
        0
      }
    }
    _ => 0
  }
}

///|
/// v2 export 15: Close active chest/crafting/furnace screen, returning crafting grid & cursor items safely.
/// Any overflow that cannot fit into a full 256-slot world item pool is retained in cursor/grid (`P0-3`).
#export_name("mc_close_container")
pub fn mc_close_container() -> Unit {
  let st = get_or_init_state()
  let overflow = st.inv.return_craft_and_cursor(
    st.player.x,
    st.player.y + 0.5,
    st.player.z,
  )
  let unplaced = st.entities.spawn_drops_or_merge(overflow)
  for d in unplaced {
    if st.inv.cursor is Empty {
      st.inv.cursor = Stack(d.item, d.count, d.durability)
    } else {
      for i in 0..<@survival.CRAFT_GRID_SLOTS {
        if st.inv.craft_grid[i] is Empty {
          st.inv.craft_grid[i] = Stack(d.item, d.count, d.durability)
          break
        }
      }
    }
  }
  st.open_screen = ""
  st.open_pos = None
  st.v3_open_pos = None
}

///|
/// v2 export 16: Return stride-8 `Float32Array` of active mobs, item entities & falling blocks (`SC2-012`).
#export_name("mc_entities")
pub fn mc_entities() -> Float32Buf {
  let st = get_or_init_state()
  float32_buf_from_fixed(st.entities.pack_instances())
}

///|
/// v2 export 17: Return sky & lunar phase telemetry JSON (`SC2-013`, `SC2-015`).
#export_name("mc_sky")
pub fn mc_sky() -> String {
  let st = get_or_init_state()
  let buf = StringBuilder(capacity=140)
  buf.write_string("{\"tod\":")
  write_json_num3(buf, st.sky.tod)
  buf.write_string(",\"lunar_phase\":")
  buf.write_string(st.sky.lunar_phase.to_string())
  buf.write_string(",\"phase_name\":")
  write_json_str(buf, st.sky.phase_name())
  buf.write_string(",\"night_brightness\":")
  write_json_num3(buf, st.sky.night_brightness())
  buf.write_string(",\"spawn_mult\":")
  write_json_num3(buf, st.sky.spawn_mult())
  buf.write_string(",\"daylight\":")
  write_json_num3(buf, st.sky.daylight())
  buf.write_char('}')
  buf.to_string()
}

///|
/// v2 export 18: Drain queued spatial audio events since last call as JSON array (`SC2-015`).
#export_name("mc_audio_events")
pub fn mc_audio_events() -> String {
  let st = get_or_init_state()
  let buf = StringBuilder(capacity=128)
  buf.write_char('[')
  for i in 0..<st.audio_queue.length() {
    if i > 0 {
      buf.write_char(',')
    }
    let ev = st.audio_queue[i]
    buf.write_string("{\"cue\":")
    write_json_str(buf, ev.cue)
    buf.write_string(",\"x\":")
    write_json_num3(buf, ev.x)
    buf.write_string(",\"y\":")
    write_json_num3(buf, ev.y)
    buf.write_string(",\"z\":")
    write_json_num3(buf, ev.z)
    if ev.emitter_id > 0 {
      buf.write_string(",\"emitterId\":")
      write_int(buf, ev.emitter_id)
    }
    buf.write_char('}')
  }
  buf.write_char(']')
  st.audio_queue.clear()
  buf.to_string()
}

///|
/// v2 export 19: Respawn player at Moonstone Shrine with 20 health, 20 hunger, 10 oxygen (`SC2-004`).
/// Requires `st.vitals.dead == true` (`P1-15`); no-op while alive.
/// Clears nearby hostiles around the shrine, grants spawn grace, and ensures a starter sword in Survival.
#export_name("mc_respawn")
pub fn mc_respawn() -> String {
  let st = get_or_init_state()
  st.combat_press_locked = false
  if !st.vitals.dead {
    return serialize_hud(st)
  }
  st.vitals.respawn(st.player, st.world)
  if st.v3_mode_enabled {
    let ck = chunk_key_from_world_pos(st.player.x, st.player.z)
    if !st.v3_world_chunks.contains(ck) {
      let _ = st.v3_streamer.update(ck, st.v3_streamer.settings())
      let _ = ensure_v3_chunk_loaded(st, ck.cx, ck.cz)
      if st.v3_streamer.residency_of(ck) is Some(r) {
        let _ = st.v3_streamer.mark_loaded(ck, r)
      }
    }
    st.v3_needs_safe_placement = true
    apply_v3_safe_placement_if_needed(st)
  }
  st.moonglows = @entities.Moonglows::spawn_at(
    st.player.x,
    st.player.y,
    st.player.z,
  )
  st.kbd.cancel_held_input()
  st.mining.reset()
  reset_mining_cue_state(st)
  st.break_held = false
  st.combat_press_locked = false
  let _ = advance_nav_epoch(st)
  st.ost_zone_gate.reset()
  st.effective_ost_biome = biome_to_id(
    @world.biome_at(
      st.world.seed,
      @math.floor(st.player.x).to_int(),
      @math.floor(st.player.z).to_int(),
    ),
  )
  st.open_screen = ""
  st.open_pos = None
  st.v3_open_pos = None
  st.spawn_grace_ms = 12000
  let _ = st.entities.clear_hostiles_near(56.5, 56.5, 20.0)
  if st.mode == Survival && st.inv.total_count(MoonsteelSword) == 0 {
    match st.inv.slots[0] {
      Empty =>
        st.inv.slots[0] = Stack(
          MoonsteelSword,
          1,
          @survival.ItemId::MoonsteelSword.max_durability(),
        )
      _ => ()
    }
  }
  st.push_audio("shrine_chime", st.player.x, st.player.y, st.player.z)
  serialize_hud(st)
}

///|
fn clamp_bench_n(iterations : Int32) -> Int32 {
  if iterations < 1 {
    1
  } else if iterations > 100000 {
    100000
  } else {
    iterations
  }
}

///|
/// v1 export 9: Micro-bench DDA raycasts.
#export_name("mc_bench_raycast")
pub fn mc_bench_raycast(n : Int32) -> Int32 {
  let st = get_or_init_state()
  let w = st.world
  let count = clamp_bench_n(n)
  let eye_x = st.player.x
  let eye_y = st.player.y + EYE_HEIGHT
  let eye_z = st.player.z
  let mut hits = 0
  for i = 0; i < count; i = i + 1 {
    let angle = i.to_double() * 0.017453292519943295
    let pitch = -0.35 + (i % 7).to_double() * 0.1
    let (dx, dy, dz) = look_dir(angle, pitch)
    let r = @physics.raycast_voxel(
      w,
      eye_x,
      eye_y,
      eye_z,
      dx,
      dy,
      dz,
      RAY_MAX_DIST,
    )
    if r.hit {
      hits = hits + 1
    }
  }
  hits
}

///|
/// v1 export 10: Micro-bench swept-AABB physics steps on a cloned player.
#export_name("mc_bench_step")
pub fn mc_bench_step(n : Int32) -> Int32 {
  let st = get_or_init_state()
  let w = st.world
  let count = clamp_bench_n(n)
  let sim_p : @physics.Player = {
    x: st.player.x,
    y: st.player.y,
    z: st.player.z,
    vx: 0.0,
    vy: 0.0,
    vz: 0.0,
    yaw: st.player.yaw,
    pitch: 0.0,
    on_ground: st.player.on_ground,
    in_water: st.player.in_water,
    eye_in_water: st.player.eye_in_water,
    flying: false,
    sprinting: false,
    sneaking: false,
    selected_slot: st.player.selected_slot,
    blocks_broken: 0,
    blocks_placed: 0,
    highest_air_y: st.player.y,
    fall_distance: 0.0,
    last_landed_fall: 0.0,
  }
  let mut acc = 0.0
  for i = 0; i < count; i = i + 1 {
    let fwd = if i / 32 % 2 == 0 { 0.5 } else { -0.5 }
    @physics.step_player(w, sim_p, 0.016, fwd, 0.0, 0.0, i % 60 == 0)
    acc = acc + sim_p.x
  }
  if acc.is_nan() {
    0
  } else {
    count
  }
}

///|
/// v1 export 11: Micro-bench chunk meshing for chunk `(cx, cz)`.
#export_name("mc_bench_mesh")
pub fn mc_bench_mesh(cx : Int32, cz : Int32) -> Int32 {
  let st = get_or_init_state()
  if cx < 0 ||
    cx >= @world.WORLD_CHUNKS_X ||
    cz < 0 ||
    cz >= @world.WORLD_CHUNKS_Z {
    return 0
  }
  let idx = @world.World::chunk_index(cx, cz)
  @mesher.mesh_chunk(st.world, idx).quad_count
}

///|
/// v1 export 12: Combined MoonBit micro-benchmark without mutating live player state.
#export_name("mc_bench_tick")
pub fn mc_bench_tick(iterations : Int32) -> String {
  let st = get_or_init_state()
  let w = st.world
  let n = clamp_bench_n(iterations)
  let hits = mc_bench_raycast(n)
  let steps_done = mc_bench_step(n)
  let spawn_idx = @world.World::chunk_index(3, 3)
  let mesh = @mesher.mesh_chunk(w, spawn_idx)
  let solid_blocks = count_chunk_solid_blocks(w, spawn_idx)
  let naive_faces = (solid_blocks * 6).to_double()
  let cull_ratio = if naive_faces > 0.0 {
    clamp_d(1.0 - mesh.quad_count.to_double() / naive_faces, 0.0, 1.0)
  } else {
    0.0
  }
  let buf = StringBuilder(capacity=200)
  buf.write_string("{\"raycasts\":")
  buf.write_string(n.to_string())
  buf.write_string(",\"steps\":")
  buf.write_string(steps_done.to_string())
  buf.write_string(",\"quads\":")
  buf.write_string(mesh.quad_count.to_string())
  buf.write_string(",\"glass_quads\":")
  buf.write_string(mesh.glass_quads.to_string())
  buf.write_string(",\"cutout_quads\":")
  buf.write_string(mesh.cutout_quads.to_string())
  buf.write_string(",\"cullRatio\":")
  write_json_num3(buf, cull_ratio)
  buf.write_string(",\"worldVoxels\":")
  buf.write_string(TOTAL_WORLD_VOXELS.to_string())
  buf.write_string(",\"solidBlocks\":")
  buf.write_string(solid_blocks.to_string())
  buf.write_string(",\"hits\":")
  buf.write_string(hits.to_string())
  buf.write_char('}')
  buf.to_string()
}

// ============================================================================
// Pure-MoonBit Thin Browser Host Bridge Exports (7 Kernel Packages)
// Pre-`mc_init` safe singletons so Node ESM imports work before `mc_init(42)`.
// ============================================================================

///|
let atlas_rgba_cache : Ref[FixedArray[Byte]?] = { val: None, }

///|
let cam_ctrl : Ref[@render_math.CameraController] = {
  val: @render_math.CameraController::new(),
}

///|
let last_view_proj : Ref[@render_math.Mat4] = {
  val: @render_math.Mat4::identity(),
}

///|
let last_frustum : Ref[@render_math.Frustum?] = { val: None, }

///|
let particle_pool : Ref[@render_particles.ParticlePool] = {
  val: @render_particles.ParticlePool::new(0x5E10EC2AF7001337UL),
}

///|
let audio_mixer : Ref[@audio_kernel.AudioMixerKernel] = {
  val: @audio_kernel.AudioMixerKernel::new(),
}

///|
let telemetry_host : Ref[@host_kernel.TelemetryHost] = {
  val: @host_kernel.TelemetryHost::new(),
}

///|
let host_settings : Ref[@host_kernel.HostSettings] = {
  val: @host_kernel.HostSettings::defaults(),
}

///|
let reset_guard : Ref[@host_kernel.ResetGuard] = {
  val: @host_kernel.ResetGuard::new(),
}

///|
let ui_vm_engine : Ref[@ui_vm.UiVmEngine] = { val: @ui_vm.UiVmEngine::new(), }

///|
fn get_atlas_bytes() -> FixedArray[Byte] {
  match atlas_rgba_cache.val {
    Some(bytes) => bytes
    None => {
      let bytes = @atlas.synthesize_atlas_rgba()
      atlas_rgba_cache.val = Some(bytes)
      bytes
    }
  }
}

///|
/// Atlas export 1: Bit-exact 256x256 RGBA8 atlas buffer (`262,144` bytes).
#export_name("mc_atlas_rgba")
pub fn mc_atlas_rgba() -> Uint8Buf {
  uint8_buf_from_fixed(get_atlas_bytes())
}

///|
/// Atlas export 2: 16x16 tile icon RGBA8 (`1,024` bytes, glass alpha boosted).
#export_name("mc_atlas_tile_rgba")
pub fn mc_atlas_tile_rgba(tile_id : Int32) -> Uint8Buf {
  uint8_buf_from_fixed(@atlas.tile_icon_rgba(get_atlas_bytes(), tile_id))
}

///|
/// Atlas export 3: Procedural 16x16 item/tool/food sprite RGBA8 (`1,024` bytes).
#export_name("mc_atlas_item_rgba")
pub fn mc_atlas_item_rgba(item_id : String) -> Uint8Buf {
  uint8_buf_from_fixed(@atlas.synthesize_item_sprite_rgba(item_id))
}

///|
/// Render an inventory slot using the atlas tile hint and the canonical item ID.
#export_name("mc_atlas_slot_rgba")
pub fn mc_atlas_slot_rgba(
  block_id : Int32,
  tile_id : Int32,
  item_id : String,
) -> Uint8Buf {
  let icon = @atlas.item_icon_rgba(
    get_atlas_bytes(),
    block_id,
    tile_id,
    false,
    false,
    item_id,
  )
  uint8_buf_from_fixed(icon)
}

///|
/// Atlas export 4: Human-readable display name for block ID `0..31`.
#export_name("mc_block_name")
pub fn mc_block_name(block_id : Int32) -> String {
  @atlas.block_display_name(block_id)
}

///|
/// Atlas export 5: Full static atlas metadata JSON (`blockNames`, `hotbarItems`,
/// `particleColors`, `faceTiles`) synchronized with `src/atlas`.
#export_name("mc_atlas_meta")
pub fn mc_atlas_meta() -> String {
  let buf = StringBuilder(capacity=4096)
  buf.write_string("{\"blockNames\":{")
  for id in 0..<=31 {
    if id > 0 {
      buf.write_char(',')
    }
    buf.write_char('"')
    buf.write_string(id.to_string())
    buf.write_string("\":")
    write_json_str(buf, @atlas.block_display_name(id))
  }
  buf.write_string("},\"hotbarItems\":[")
  let items = @atlas.hotbar_items()
  for i in 0..<items.length() {
    if i > 0 {
      buf.write_char(',')
    }
    let it = items[i]
    buf.write_string("{\"slot\":")
    buf.write_string(it.slot.to_string())
    buf.write_string(",\"blockId\":")
    buf.write_string(it.block_id.to_string())
    buf.write_string(",\"tileId\":")
    buf.write_string(it.tile_id.to_string())
    buf.write_string(",\"name\":")
    write_json_str(buf, it.name)
    buf.write_char('}')
  }
  buf.write_string("],\"particleColors\":{")
  for id in 1..<=31 {
    if id > 1 {
      buf.write_char(',')
    }
    let (r, g, b) = @atlas.block_particle_rgb(id)
    buf.write_char('"')
    buf.write_string(id.to_string())
    buf.write_string("\":[")
    write_json_num3(buf, r)
    buf.write_char(',')
    write_json_num3(buf, g)
    buf.write_char(',')
    write_json_num3(buf, b)
    buf.write_char(']')
  }
  buf.write_string("},\"faceTiles\":{")
  for id in 1..<=31 {
    if id > 1 {
      buf.write_char(',')
    }
    let f = @atlas.block_face_meta(id)
    buf.write_char('"')
    buf.write_string(id.to_string())
    buf.write_string("\":{\"top\":")
    buf.write_string(f.top.to_string())
    buf.write_string(",\"side\":")
    buf.write_string(f.side.to_string())
    buf.write_string(",\"bottom\":")
    buf.write_string(f.bottom.to_string())
    buf.write_string(",\"emissive\":")
    write_json_num3(buf, f.emissive)
    buf.write_string(",\"translucent\":")
    buf.write_string(if f.translucent { "true" } else { "false" })
    buf.write_string(",\"cutout\":")
    buf.write_string(if f.cutout { "true" } else { "false" })
    buf.write_char('}')
  }
  buf.write_string("}}")
  buf.to_string()
}

///|
/// Render-sky export 1: Returns WebGL2 GLSL ES 3.00 shader source for all 12 shaders.
#export_name("mc_shader_source")
pub fn mc_shader_source(name : String) -> String {
  match name {
    "sky_vs" => @render_sky.sky_vertex_shader()
    "sky_fs" => @render_sky.sky_fragment_shader()
    "chunk_vs" | "terrain_vs" => @render_sky.terrain_vertex_shader()
    "chunk_fs" | "terrain_fs" => @render_sky.terrain_fragment_shader()
    "cutout_vs" => @render_sky.cutout_vertex_shader()
    "cutout_fs" => @render_sky.cutout_fragment_shader()
    "water_vs" => @render_sky.water_vertex_shader()
    "water_fs" => @render_sky.water_fragment_shader()
    "glass_vs" => @render_sky.glass_vertex_shader()
    "glass_fs" => @render_sky.glass_fragment_shader()
    "crack_vs" | "crack_overlay_vs" => @render_sky.crack_overlay_vertex_shader()
    "crack_fs" | "crack_overlay_fs" =>
      @render_sky.crack_overlay_fragment_shader()
    "viewmodel_vs" => @render_sky.viewmodel_vertex_shader()
    "viewmodel_fs" => @render_sky.viewmodel_fragment_shader()
    "mob_vs" | "entities_mob_vs" => @render_sky.entities_mob_vertex_shader()
    "mob_fs" | "entities_mob_fs" => @render_sky.entities_mob_fragment_shader()
    "item_vs" | "entities_item_vs" => @render_sky.entities_item_vertex_shader()
    "item_fs" | "entities_item_fs" =>
      @render_sky.entities_item_fragment_shader()
    "wireframe_vs" | "solid_vs" => @render_sky.wireframe_vertex_shader()
    "wireframe_fs" | "solid_fs" => @render_sky.wireframe_fragment_shader()
    "particle_vs" => @render_sky.particle_vertex_shader()
    "particle_fs" => @render_sky.particle_fragment_shader()
    _ => ""
  }
}

///|
let sky_uniforms_ring : FixedArray[Float32Buf] = FixedArray::makei(8, fn(_) {
  float32_buf_alloc(32)
})

///|
let sky_uniforms_ring_idx : Ref[Int] = { val: 0, }

///|
let view_proj_ring : FixedArray[Float32Buf] = FixedArray::makei(8, fn(_) {
  float32_buf_alloc(35)
})

///|
let view_proj_ring_idx : Ref[Int] = { val: 0, }

///|
let model_mvp_ring : FixedArray[Float32Buf] = FixedArray::makei(8, fn(_) {
  float32_buf_alloc(16)
})

///|
let model_mvp_ring_idx : Ref[Int] = { val: 0, }

///|
let viewmodel_mvp_ring : FixedArray[Float32Buf] = FixedArray::makei(8, fn(_) {
  float32_buf_alloc(16)
})

///|
let viewmodel_mvp_ring_idx : Ref[Int] = { val: 0, }

///|
let cam_step_ring : FixedArray[Float32Buf] = FixedArray::makei(8, fn(_) {
  float32_buf_alloc(4)
})

///|
let cam_step_ring_idx : Ref[Int] = { val: 0, }

///|
let mob_inst_pool : Map[Int, Float32Buf] = Map([])

///|
let item_inst_pool : Map[Int, Float32Buf] = Map([])

///|
let particle_inst_pool : Map[Int, Float32Buf] = Map([])

///|
let vp_proj_d : FixedArray[Double] = FixedArray::make(16, 0.0)

///|
let vp_view_d : FixedArray[Double] = FixedArray::make(16, 0.0)

///|
let vp_raw_d : FixedArray[Double] = FixedArray::make(16, 0.0)

///|
let vp_inv_d : FixedArray[Double] = FixedArray::make(16, 0.0)

///|
let model_tr_d : FixedArray[Double] = FixedArray::make(16, 0.0)

///|
let model_mvp_d : FixedArray[Double] = FixedArray::make(16, 0.0)

///|
let vm_proj_d : FixedArray[Double] = FixedArray::make(16, 0.0)

///|
let vm_mod_d : FixedArray[Double] = FixedArray::make(16, 0.0)

///|
let vm_mvp_d : FixedArray[Double] = FixedArray::make(16, 0.0)

///|
fn mat4_d_all_f32_finite(a : FixedArray[Double]) -> Bool {
  for i in 0..<16 {
    let v = a[i]
    if v.is_nan() || v.is_inf() {
      return false
    }
    let f = Float::from_double(v).to_double()
    if f.is_nan() || f.is_inf() {
      return false
    }
  }
  true
}

///|
fn mat4_invert_into(m : FixedArray[Double], out : FixedArray[Double]) -> Bool {
  let m00 = m[0]
  let m01 = m[1]
  let m02 = m[2]
  let m03 = m[3]
  let m10 = m[4]
  let m11 = m[5]
  let m12 = m[6]
  let m13 = m[7]
  let m20 = m[8]
  let m21 = m[9]
  let m22 = m[10]
  let m23 = m[11]
  let m30 = m[12]
  let m31 = m[13]
  let m32 = m[14]
  let m33 = m[15]
  let b00 = m00 * m11 - m01 * m10
  let b01 = m00 * m12 - m02 * m10
  let b02 = m00 * m13 - m03 * m10
  let b03 = m01 * m12 - m02 * m11
  let b04 = m01 * m13 - m03 * m11
  let b05 = m02 * m13 - m03 * m12
  let b06 = m20 * m31 - m21 * m30
  let b07 = m20 * m32 - m22 * m30
  let b08 = m20 * m33 - m23 * m30
  let b09 = m21 * m32 - m22 * m31
  let b10 = m21 * m33 - m23 * m31
  let b11 = m22 * m33 - m23 * m32
  let det = b00 * b11 - b01 * b10 + b02 * b09 + b03 * b08 - b04 * b07 + b05 * b06
  if det.abs() < 1.0e-18 || det.is_nan() || det.is_inf() {
    mat4_write_identity(out)
    return false
  }
  let inv = 1.0 / det
  out[0] = (m11 * b11 - m12 * b10 + m13 * b09) * inv
  out[1] = (m02 * b10 - m01 * b11 - m03 * b09) * inv
  out[2] = (m31 * b05 - m32 * b04 + m33 * b03) * inv
  out[3] = (m22 * b04 - m21 * b05 - m23 * b03) * inv
  out[4] = (m12 * b08 - m10 * b11 - m13 * b07) * inv
  out[5] = (m00 * b11 - m02 * b08 + m03 * b07) * inv
  out[6] = (m32 * b02 - m30 * b05 - m33 * b01) * inv
  out[7] = (m20 * b05 - m22 * b02 + m23 * b01) * inv
  out[8] = (m10 * b10 - m11 * b08 + m13 * b06) * inv
  out[9] = (m01 * b08 - m00 * b10 - m03 * b06) * inv
  out[10] = (m30 * b04 - m31 * b02 + m33 * b00) * inv
  out[11] = (m21 * b02 - m20 * b04 - m23 * b00) * inv
  out[12] = (m11 * b07 - m10 * b09 - m12 * b06) * inv
  out[13] = (m00 * b09 - m01 * b07 + m02 * b06) * inv
  out[14] = (m31 * b01 - m30 * b03 - m32 * b00) * inv
  out[15] = (m20 * b03 - m21 * b01 + m22 * b00) * inv
  true
}

///|
/// Render-sky export 2: Packed 32-float sky/fog/lunar/underwater uniforms (zero-alloc).
#export_name("mc_sky_uniforms")
pub fn mc_sky_uniforms(
  tod : Double,
  lunar_phase : Int32,
  night_brightness : Double,
  eye_in_water : Bool,
  render_dist : Double,
  time_sec : Double,
) -> Float32Buf {
  let u = @render_sky.compute_sky_uniforms(
    tod, lunar_phase, night_brightness, eye_in_water, render_dist, time_sec,
  )
  let idx = sky_uniforms_ring_idx.val
  sky_uniforms_ring_idx.val = (idx + 1) & 7
  let dst = sky_uniforms_ring[idx]
  float32_buf_set_double(dst, 0, u.sun_dir_x)
  float32_buf_set_double(dst, 1, u.sun_dir_y)
  float32_buf_set_double(dst, 2, u.sun_dir_z)
  float32_buf_set_double(dst, 3, u.day_factor)
  float32_buf_set_double(dst, 4, u.moon_dir_x)
  float32_buf_set_double(dst, 5, u.moon_dir_y)
  float32_buf_set_double(dst, 6, u.moon_dir_z)
  float32_buf_set_double(dst, 7, u.daylight)
  float32_buf_set_double(dst, 8, u.fog_r)
  float32_buf_set_double(dst, 9, u.fog_g)
  float32_buf_set_double(dst, 10, u.fog_b)
  float32_buf_set_double(dst, 11, u.fog_start)
  float32_buf_set_double(dst, 12, u.fog_end)
  float32_buf_set_double(dst, 13, u.lunar_phase.to_double())
  float32_buf_set_double(dst, 14, u.night_brightness)
  float32_buf_set_double(dst, 15, u.star_scale)
  float32_buf_set_double(dst, 16, u.underwater_tint_r)
  float32_buf_set_double(dst, 17, u.underwater_tint_g)
  float32_buf_set_double(dst, 18, u.underwater_tint_b)
  float32_buf_set_double(dst, 19, u.underwater_tint_alpha)
  float32_buf_set_double(dst, 20, u.in_water)
  float32_buf_set_double(dst, 21, u.twilight)
  float32_buf_set_double(dst, 22, u.moon_lift)
  float32_buf_set_double(dst, 23, u.moon_halo_strength)
  float32_buf_set_double(dst, 24, u.time_sec)
  float32_buf_set_double(dst, 25, u.horizon_r)
  float32_buf_set_double(dst, 26, u.horizon_g)
  float32_buf_set_double(dst, 27, u.horizon_b)
  float32_buf_set_double(dst, 28, u.zenith_r)
  float32_buf_set_double(dst, 29, u.zenith_g)
  float32_buf_set_double(dst, 30, u.zenith_b)
  float32_buf_set_double(dst, 31, u.viewmodel_daylight)
  dst
}

///|
/// Render-sky export 3: Human-readable Selûne lunar phase name (`0..7`).
#export_name("mc_lunar_phase_name")
pub fn mc_lunar_phase_name(phase : Int32) -> String {
  @render_sky.lunar_phase_name(phase)
}

///|
/// Render-math export 1: Computes `[viewProj(16), invViewProj(16), eye(3)]`
/// (35 floats total) and updates cached frustum + viewProj for culling & overlays.
/// Validates all inputs and packed Float32 outputs for finiteness so even `1e39`
/// Double inputs that overflow IEEE-754 Float32 never emit NaN/Inf (`Audit3 P2-1`).
#export_name("mc_view_proj_mat4")
pub fn mc_view_proj_mat4(
  px : Double,
  eye_y : Double,
  pz : Double,
  yaw : Double,
  pitch : Double,
  fov_deg : Double,
  aspect : Double,
  bob_x : Double,
  bob_y : Double,
) -> Float32Buf {
  let s_px = safe_finite(px)
  let s_eye_y = safe_finite(eye_y)
  let s_pz = safe_finite(pz)
  let s_yaw = safe_finite(yaw)
  let s_pitch = clamp_d(pitch, -MAX_PITCH, MAX_PITCH)
  let s_bob_x = safe_finite(bob_x)
  let s_bob_y = safe_finite(bob_y)
  let (rx, _ry, rz) = @render_math.look_right(s_yaw)
  let ex = safe_finite(s_px + rx * s_bob_x)
  let ey = safe_finite(s_eye_y + s_bob_y)
  let ez = safe_finite(s_pz + rz * s_bob_x)
  let safe_fov = if !fov_deg.is_nan() &&
    !fov_deg.is_inf() &&
    fov_deg > 1.0 &&
    fov_deg < 179.0 {
    fov_deg
  } else {
    72.0
  }
  let safe_aspect = if !aspect.is_nan() &&
    !aspect.is_inf() &&
    aspect > 0.01 &&
    aspect < 100.0 {
    aspect
  } else {
    1.0
  }
  mat4_write_perspective(
    vp_proj_d,
    @render_math.deg_to_rad(safe_fov),
    safe_aspect,
    @render_math.DEFAULT_NEAR,
    @render_math.DEFAULT_FAR,
  )
  mat4_write_look_at_fps(vp_view_d, ex, ey, ez, s_yaw, s_pitch)
  mat4_mul_into(vp_raw_d, vp_proj_d, vp_view_d)
  let inv_ok = mat4_invert_into(vp_raw_d, vp_inv_d)
  let mut oex = ex
  let mut oey = ey
  let mut oez = ez
  let eye_ok = !Float::from_double(ex).to_double().is_nan() &&
    !Float::from_double(ex).to_double().is_inf() &&
    !Float::from_double(ey).to_double().is_nan() &&
    !Float::from_double(ey).to_double().is_inf() &&
    !Float::from_double(ez).to_double().is_nan() &&
    !Float::from_double(ez).to_double().is_inf()
  if !inv_ok || !eye_ok || !mat4_d_all_f32_finite(vp_raw_d) ||
    !mat4_d_all_f32_finite(vp_inv_d) {
    mat4_write_perspective(
      vp_proj_d,
      @render_math.deg_to_rad(72.0),
      1.0,
      @render_math.DEFAULT_NEAR,
      @render_math.DEFAULT_FAR,
    )
    mat4_write_look_at_fps(vp_view_d, 0.0, 0.0, 0.0, 0.0, 0.0)
    mat4_mul_into(vp_raw_d, vp_proj_d, vp_view_d)
    let _ = mat4_invert_into(vp_raw_d, vp_inv_d)
    oex = 0.0
    oey = 0.0
    oez = 0.0
  }
  for i in 0..<16 {
    last_view_proj.val.m[i] = vp_raw_d[i]
  }
  last_frustum.val = Some(@render_math.Frustum::from_view_proj(last_view_proj.val))
  let idx = view_proj_ring_idx.val
  view_proj_ring_idx.val = (idx + 1) & 7
  let dst = view_proj_ring[idx]
  for i in 0..<16 {
    float32_buf_set_double(dst, i, vp_raw_d[i])
    float32_buf_set_double(dst, 16 + i, vp_inv_d[i])
  }
  float32_buf_set_double(dst, 32, oex)
  float32_buf_set_double(dst, 33, oey)
  float32_buf_set_double(dst, 34, oez)
  dst
}

///|
/// Render-math export 2: Cached `viewProj * translation(tx, ty, tz)` for selection & crack decals (zero-alloc).
#export_name("mc_model_mvp_mat4")
pub fn mc_model_mvp_mat4(tx : Double, ty : Double, tz : Double) -> Float32Buf {
  mat4_write_identity(model_tr_d)
  model_tr_d[12] = safe_finite(tx)
  model_tr_d[13] = safe_finite(ty)
  model_tr_d[14] = safe_finite(tz)
  mat4_mul_into(model_mvp_d, last_view_proj.val.m, model_tr_d)
  if !mat4_d_all_f32_finite(model_mvp_d) {
    mat4_write_identity(model_mvp_d)
  }
  let idx = model_mvp_ring_idx.val
  model_mvp_ring_idx.val = (idx + 1) & 7
  float32_buf_copy_fixed_doubles(model_mvp_ring[idx], model_mvp_d)
}

///|
/// Render-math export 3: Held-block viewmodel `proj * TRS` matrix (16 floats).
#export_name("mc_viewmodel_mvp_mat4")
pub fn mc_viewmodel_mvp_mat4(
  aspect : Double,
  bob_x : Double,
  bob_y : Double,
  swing_progress : Double,
  slot_pop : Double,
) -> Float32Buf {
  let s_bx = safe_finite(bob_x)
  let s_by = safe_finite(bob_y)
  let s_sw = safe_finite(swing_progress)
  let s_sp = safe_finite(slot_pop)
  let swing_arc = @math.sin(s_sw * 3.141592653589793)
  let safe_aspect = if !aspect.is_nan() &&
    !aspect.is_inf() &&
    aspect > 0.01 &&
    aspect < 100.0 {
    aspect
  } else {
    1.0
  }
  mat4_write_perspective(
    vm_proj_d,
    @render_math.deg_to_rad(48.0),
    safe_aspect,
    0.05,
    10.0,
  )
  mat4_write_trs(
    vm_mod_d,
    0.64 + s_bx * 1.4 - swing_arc * 0.14,
    -0.52 + s_by * 1.3 - s_sp * 0.12 - swing_arc * 0.08,
    -1.36 - swing_arc * 0.12,
    0.24 + swing_arc * 0.52,
    -0.62 - swing_arc * 0.35,
    0.08,
    0.38,
    0.38,
    0.38,
  )
  mat4_mul_into(vm_mvp_d, vm_proj_d, vm_mod_d)
  if !mat4_d_all_f32_finite(vm_mvp_d) {
    mat4_write_identity(vm_mvp_d)
  }
  let idx = viewmodel_mvp_ring_idx.val
  viewmodel_mvp_ring_idx.val = (idx + 1) & 7
  float32_buf_copy_fixed_doubles(viewmodel_mvp_ring[idx], vm_mvp_d)
}

///|
/// Render-math export 4: Frustum AABB visibility test for chunk `(cx, cz)`.
#export_name("mc_chunk_visible")
pub fn mc_chunk_visible(
  cx : Int32,
  cz : Int32,
  min_y : Double,
  max_y : Double,
) -> Bool {
  match last_frustum.val {
    Some(f) => @render_math.chunk_visible(f, cx, cz, min_y, max_y)
    None => true
  }
}

///|
/// Shared epoch-checked camera delta pipeline (`SC2-NAV-001`, `SC2-NAV-007`, `SC2-NAV-009`, `SC2-NAV-012`):
/// delegates directly to `CameraController::apply_locked_mouse_delta_in_epoch` /
/// `CameraController::apply_drag_delta_in_epoch` (routed through `@formal_kernels.nav_zero_sample_step`,
/// `@formal_kernels.nav_frame_heading`, `@formal_kernels.apply_pitch_step_mrad`, and
/// `@formal_kernels.clamp_pitch_mrad`) with ZERO shadow arithmetic and publishes same-frame
/// heading immediately before `mc_step` physics runs.
fn apply_cam_mouse_delta_with_epoch(
  dx : Double,
  dy : Double,
  locked : Bool,
  now_ms : Double,
  sens_scale : Double,
  invert_y : Bool,
  sample_epoch : Int32,
) -> Bool {
  let c = cam_ctrl.val
  let finite = !dx.is_nan() &&
    !dx.is_inf() &&
    !dy.is_nan() &&
    !dy.is_inf() &&
    !now_ms.is_nan() &&
    !now_ms.is_inf() &&
    !sens_scale.is_nan() &&
    !sens_scale.is_inf()
  if !finite {
    return false
  }
  c.input_epoch = nav_input_epoch.val
  let safe_sens = clamp_d(sens_scale, 0.0, 5.0)
  let applied = if locked {
    c.apply_locked_mouse_delta_in_epoch(
      dx, dy, now_ms, safe_sens, invert_y, sample_epoch,
    )
  } else {
    c.apply_drag_delta_in_epoch(dx, dy, safe_sens, invert_y, sample_epoch)
  }
  if !applied {
    return false
  }
  if engine_state.val is Some(st) {
    st.player.yaw = c.yaw
    st.player.pitch = c.pitch
  }
  true
}

///|
/// Formally proved pointer-lock admission policy (`SC2-NAV-011`) routed directly
/// through `@formal_kernels.nav_lock_policy`.
/// Returns `0` (deny), `1` (allow standard), or `2` (allow raw unadjustedMovement).
#export_name("mc_nav_lock_policy")
pub fn mc_nav_lock_policy(
  has_activation : Bool,
  want_raw : Bool,
  raw_unsupported : Bool,
  pending : Bool,
  calls_in_2s : Int32,
  escape_cooldown_remaining_ms : Int32,
) -> Int32 {
  @formal_kernels.nav_lock_policy(
    has_activation, want_raw, raw_unsupported, pending, calls_in_2s, escape_cooldown_remaining_ms,
  )
}

///|
/// Camera controller export 1: Snap bounded yaw & pitch immediately.
#export_name("mc_cam_set_angles")
pub fn mc_cam_set_angles(yaw : Double, pitch : Double) -> Unit {
  let ny = wrap_yaw_rad(yaw)
  let np = clamp_d(pitch, -MAX_PITCH, MAX_PITCH)
  cam_ctrl.val.set_angles(ny, np)
  if engine_state.val is Some(st) {
    st.player.yaw = ny
    st.player.pitch = np
  }
}

///|
/// Camera controller export 2: Notify pointer lock acquired/released.
#export_name("mc_cam_pointer_lock")
pub fn mc_cam_pointer_lock(locked : Bool, now_ms : Double) -> Unit {
  let c = cam_ctrl.val
  if locked {
    c.on_pointer_lock_acquired(now_ms)
  } else {
    c.on_pointer_lock_released()
    c.set_angles(wrap_yaw_rad(c.yaw), clamp_d(c.pitch, -MAX_PITCH, MAX_PITCH))
  }
}

///|
/// Camera controller export 3: Apply pointer-locked or drag mouse delta in the active nav epoch
/// and publish same-frame heading immediately before physics runs.
#export_name("mc_cam_mouse_delta")
pub fn mc_cam_mouse_delta(
  dx : Double,
  dy : Double,
  locked : Bool,
  now_ms : Double,
  sens_scale : Double,
  invert_y : Bool,
) -> Bool {
  apply_cam_mouse_delta_with_epoch(
    dx,
    dy,
    locked,
    now_ms,
    sens_scale,
    invert_y,
    nav_input_epoch.val,
  )
}

///|
/// Camera controller export 3b: Apply pointer-locked or drag mouse delta tagged with `sample_epoch`,
/// rejecting stale samples from prior `nav_reset_epoch` generations (`SC2-NAV-007`).
#export_name("mc_cam_mouse_delta_epoch")
pub fn mc_cam_mouse_delta_epoch(
  dx : Double,
  dy : Double,
  locked : Bool,
  now_ms : Double,
  sens_scale : Double,
  invert_y : Bool,
  sample_epoch : Int32,
) -> Bool {
  apply_cam_mouse_delta_with_epoch(
    dx, dy, locked, now_ms, sens_scale, invert_y, sample_epoch,
  )
}

///|
/// Camera controller export 4: Publish bounded same-frame heading immediately (zero smoothing lag)
/// before `mc_step` physics runs and advance head-bob, landing dip, and sprint FOV.
/// Returns `[current_fov_deg, bob_x, bob_y, landing_dip]`.
#export_name("mc_cam_step")
pub fn mc_cam_step(
  dt_sec : Double,
  can_move : Bool,
  on_ground : Bool,
  flying : Bool,
  in_water : Bool,
  sprinting : Bool,
  h_speed : Double,
  est_vy : Double,
  base_fov_deg : Double,
) -> Float32Buf {
  let c = cam_ctrl.val
  c.set_base_fov(base_fov_deg)
  let ny = wrap_yaw_rad(c.target_yaw)
  let np = clamp_d(c.target_pitch, -MAX_PITCH, MAX_PITCH)
  c.set_angles(ny, np)
  if engine_state.val is Some(st) {
    st.player.yaw = ny
    st.player.pitch = np
  }
  c.step_motion(
    dt_sec, can_move, on_ground, flying, in_water, sprinting, h_speed, est_vy,
  )
  let idx = cam_step_ring_idx.val
  cam_step_ring_idx.val = (idx + 1) & 7
  let dst = cam_step_ring[idx]
  float32_buf_set_double(dst, 0, c.current_fov_deg)
  float32_buf_set_double(dst, 1, c.bob_x)
  float32_buf_set_double(dst, 2, c.bob_y)
  float32_buf_set_double(dst, 3, c.landing_dip)
  dst
}

///|
/// Camera controller export 5: Unquantized 64-bit IEEE camera angles getters.
#export_name("mc_cam_yaw")
pub fn mc_cam_yaw() -> Double {
  cam_ctrl.val.yaw
}

///|
#export_name("mc_cam_pitch")
pub fn mc_cam_pitch() -> Double {
  cam_ctrl.val.pitch
}

///|
#export_name("mc_cam_target_yaw")
pub fn mc_cam_target_yaw() -> Double {
  cam_ctrl.val.target_yaw
}

///|
#export_name("mc_cam_target_pitch")
pub fn mc_cam_target_pitch() -> Double {
  cam_ctrl.val.target_pitch
}

///|
/// Particle pool export 1: Emit block-break debris burst.
#export_name("mc_particles_spawn_break")
pub fn mc_particles_spawn_break(
  bx : Double,
  by : Double,
  bz : Double,
  block_id : Int32,
  count : Int32,
) -> Unit {
  particle_pool.val.spawn_break_burst(bx, by, bz, block_id, count)
}

///|
/// Particle pool export 2: Step active particles and return live count.
#export_name("mc_particles_step")
pub fn mc_particles_step(dt_sec : Double) -> Int32 {
  particle_pool.val.step(dt_sec)
  particle_pool.val.active_count()
}

///|
/// Particle pool export 3: Pack active particles into stride-8 Float32Buf
/// `[x, y, z, size, r, g, b, alpha]`.
#export_name("mc_particles_pack")
pub fn mc_particles_pack() -> Float32Buf {
  float32_buf_copy_fixed_doubles_pooled(
    particle_inst_pool,
    particle_pool.val.pack_gpu_buffer(),
  )
}

///|
let particle_inst_static : Float32Buf = float32_buf_alloc_static(4096)

///|
let particle_pack_d : FixedArray[Double] = FixedArray::make(4096, 0.0)

///|
let last_particle_inst_len : Ref[Int32] = { val: 0 }

///|
/// Zero-alloc fixed-capacity particle buffer upload (`RC8` — 0 JS arrays even with active particles).
#export_name("mc_particles_pack_static")
pub fn mc_particles_pack_static() -> Float32Buf {
  let written = particle_pool.val.pack_gpu_buffer_into(particle_pack_d)
  let floats = written * 8
  let capped = if floats > 4096 { 4096 } else { floats }
  for i in 0..<capped {
    float32_buf_set_double(particle_inst_static, i, particle_pack_d[i])
  }
  last_particle_inst_len.val = capped
  particle_inst_static
}

///|
#export_name("mc_particles_pack_len")
pub fn mc_particles_pack_len() -> Int32 {
  last_particle_inst_len.val
}

///|
/// Particle pool export 4: Clear all active particles.
#export_name("mc_particles_clear")
pub fn mc_particles_clear() -> Unit {
  particle_pool.val.clear()
}

///|
fn write_music_cmd_json(
  buf : StringBuilder,
  cmd : @audio_kernel.MusicBedCommand,
) -> Unit {
  buf.write_string("{\"activeBed\":")
  write_json_str(buf, cmd.active_bed.name())
  buf.write_string(",\"musicActive\":")
  buf.write_string(if cmd.music_active { "true" } else { "false" })
  buf.write_string(",\"dayTarget\":")
  write_json_num3(buf, cmd.day_target)
  buf.write_string(",\"nightTarget\":")
  write_json_num3(buf, cmd.night_target)
  buf.write_string(",\"changed\":")
  buf.write_string(if cmd.changed { "true" } else { "false" })
  buf.write_string(",\"crossfadeStarted\":")
  buf.write_string(if cmd.crossfade_started { "true" } else { "false" })
  match cmd.ramp {
    Hold => buf.write_string(",\"ramp\":\"hold\",\"rampParam\":0}")
    ExponentialTarget(tau) => {
      buf.write_string(",\"ramp\":\"exp\",\"rampParam\":")
      write_json_num3(buf, tau)
      buf.write_char('}')
    }
    LinearRamp(dur) => {
      buf.write_string(",\"ramp\":\"linear\",\"rampParam\":")
      write_json_num3(buf, dur)
      buf.write_char('}')
    }
  }
}

///|
fn write_ost_action_json(
  buf : StringBuilder,
  act : @audio_kernel.OstPlaybackAction,
  attempt_id~ : Int32 = 0,
) -> Unit {
  match act {
    NoChange => buf.write_string("{\"kind\":\"none\"}")
    PlayOstTrack(
      track_id~,
      crossfade_sec~,
      trim_gain~,
      looping~,
      fade_legacy_sec~,
    ) => {
      buf.write_string("{\"kind\":\"play\",\"trackId\":")
      write_json_str(buf, track_id)
      buf.write_string(",\"attemptId\":")
      buf.write_string(attempt_id.to_string())
      buf.write_string(",\"crossfadeSec\":")
      write_json_num3(buf, crossfade_sec)
      buf.write_string(",\"trimGain\":")
      write_json_num3(buf, trim_gain)
      buf.write_string(",\"looping\":")
      buf.write_string(if looping { "true" } else { "false" })
      buf.write_string(",\"fadeLegacySec\":")
      write_json_num3(buf, fade_legacy_sec)
      buf.write_char('}')
    }
    FadeOutOst(tau_sec~, fade_legacy_sec~) => {
      buf.write_string("{\"kind\":\"fade_out\",\"tauSec\":")
      write_json_num3(buf, tau_sec)
      buf.write_string(",\"fadeLegacySec\":")
      write_json_num3(buf, fade_legacy_sec)
      buf.write_char('}')
    }
    FallbackToLegacyBed(bed~, fade_sec~) => {
      buf.write_string("{\"kind\":\"fallback_bed\",\"bed\":")
      write_json_str(buf, bed.name())
      buf.write_string(",\"fadeSec\":")
      write_json_num3(buf, fade_sec)
      buf.write_char('}')
    }
  }
}

///|
fn write_cue_cmd_json(
  buf : StringBuilder,
  cmd : @audio_kernel.CueCommand,
) -> Unit {
  buf.write_string("{\"cueId\":")
  write_json_str(buf, cmd.cue_id)
  buf.write_string(",\"bus\":")
  write_json_str(buf, cmd.bus.name())
  buf.write_string(",\"gain\":")
  write_json_num3(buf, cmd.gain)
  buf.write_string(",\"playbackRate\":")
  write_json_num3(buf, cmd.playback_rate)
  buf.write_string(",\"spatial\":")
  buf.write_string(if cmd.spatial { "true" } else { "false" })
  match cmd.panner {
    Some(p) => {
      buf.write_string(",\"panner\":{\"x\":")
      write_json_num3(buf, p.x)
      buf.write_string(",\"y\":")
      write_json_num3(buf, p.y)
      buf.write_string(",\"z\":")
      write_json_num3(buf, p.z)
      buf.write_string(",\"refDistance\":")
      write_json_num3(buf, p.ref_distance)
      buf.write_string(",\"maxDistance\":")
      write_json_num3(buf, p.max_distance)
      buf.write_string(",\"rolloffFactor\":")
      write_json_num3(buf, p.rolloff_factor)
      buf.write_char('}')
    }
    None => buf.write_string(",\"panner\":null")
  }
  let t = cmd.fallback_tone
  buf.write_string(",\"fallbackTone\":{\"startHz\":")
  write_json_num3(buf, t.start_hz)
  buf.write_string(",\"endHz\":")
  write_json_num3(buf, t.end_hz)
  buf.write_string(",\"durationSec\":")
  write_json_num3(buf, t.duration_sec)
  buf.write_string(",\"amplitude\":")
  write_json_num3(buf, t.amplitude)
  buf.write_string(",\"waveform\":")
  write_json_str(buf, t.waveform)
  buf.write_string("},\"duck\":{\"active\":")
  buf.write_string(if cmd.duck.active { "true" } else { "false" })
  buf.write_string(",\"gainDb\":")
  write_json_num3(buf, cmd.duck.gain_db)
  buf.write_string(",\"attackSec\":")
  write_json_num3(buf, cmd.duck.attack_sec)
  buf.write_string(",\"releaseSec\":")
  write_json_num3(buf, cmd.duck.release_sec)
  buf.write_string("}}")
}

///|
fn write_headroom_plan_json(
  buf : StringBuilder,
  hr : @audio_kernel.HeadroomPlan,
) -> Unit {
  buf.write_string("{\"preLimiterMaster\":")
  write_json_num3(buf, hr.pre_limiter_master)
  buf.write_string(",\"downstreamBoost\":")
  write_json_num3(buf, hr.downstream_boost)
  buf.write_string(",\"limiterThresholdDb\":")
  write_json_num3(buf, hr.limiter_threshold_db)
  buf.write_string(",\"limiterKneeDb\":")
  write_json_num3(buf, hr.limiter_knee_db)
  buf.write_string(",\"limiterRatio\":")
  write_json_num3(buf, hr.limiter_ratio)
  buf.write_string(",\"limiterAttackSec\":")
  write_json_num3(buf, hr.limiter_attack_sec)
  buf.write_string(",\"limiterReleaseSec\":")
  write_json_num3(buf, hr.limiter_release_sec)
  buf.write_string(",\"directOstMaxVolume\":")
  write_json_num3(buf, hr.direct_ost_max_volume)
  buf.write_string(",\"sfxBusBaseGain\":")
  write_json_num3(buf, hr.sfx_bus_base_gain)
  buf.write_string(",\"ambienceBusBaseGain\":")
  write_json_num3(buf, hr.ambience_bus_base_gain)
  buf.write_string(",\"sfxPeakCeilingDbtp\":")
  write_json_num3(buf, hr.sfx_peak_ceiling_dbtp)
  buf.write_string(",\"sfxMaxConcurrentVoices\":")
  buf.write_string(hr.sfx_max_concurrent_voices.to_string())
  buf.write_string(",\"directOstTwoDeckPeakLinear\":")
  write_json_num3(buf, hr.direct_ost_two_deck_peak_linear)
  buf.write_string(",\"webaudioWorstCasePeakLinear\":")
  write_json_num3(buf, hr.webaudio_worst_case_peak_linear)
  buf.write_string(",\"combinedPeakLinear\":")
  write_json_num3(buf, hr.combined_peak_linear)
  buf.write_string(",\"valid\":")
  buf.write_string(if hr.valid { "true" } else { "false" })
  buf.write_char('}')
}

///|
fn write_ost_info_json(
  buf : StringBuilder,
  m : @audio_kernel.AudioMixerKernel,
  accepted~ : Bool? = None,
) -> Unit {
  let info = m.ost.info()
  buf.write_string("{\"title\":")
  write_json_str(buf, info.title)
  buf.write_string(",\"subtitle\":")
  write_json_str(buf, info.subtitle)
  buf.write_string(",\"trackCount\":")
  buf.write_string(info.track_count.to_string())
  buf.write_string(",\"renderedCount\":")
  buf.write_string(info.rendered_count.to_string())
  buf.write_string(",\"mode\":")
  write_json_str(buf, info.mode.name())
  buf.write_string(",\"usingAlbumAudio\":")
  buf.write_string(if info.using_album_audio { "true" } else { "false" })
  buf.write_string(",\"currentTrackId\":")
  write_json_str(buf, info.current_track_id)
  buf.write_string(",\"currentTrackNumber\":")
  buf.write_string(info.current_track_number.to_string())
  buf.write_string(",\"currentTrackTitle\":")
  write_json_str(buf, info.current_track_title)
  buf.write_string(",\"currentKeyMode\":")
  write_json_str(buf, info.current_key_mode)
  buf.write_string(",\"shouldLoop\":")
  buf.write_string(if info.should_loop { "true" } else { "false" })
  buf.write_string(",\"activeMusicBed\":")
  write_json_str(buf, m.active_music_bed.name())
  buf.write_string(",\"musicActive\":")
  buf.write_string(if m.music_active { "true" } else { "false" })
  buf.write_string(",\"musicStarted\":")
  buf.write_string(if m.music_started { "true" } else { "false" })
  buf.write_string(",\"ambienceStarted\":")
  buf.write_string(if m.ambience_started { "true" } else { "false" })
  buf.write_string(",\"muted\":")
  buf.write_string(if m.muted { "true" } else { "false" })
  buf.write_string(",\"eyeUnderwater\":")
  buf.write_string(if m.eye_underwater { "true" } else { "false" })
  buf.write_string(",\"eventsPlayed\":")
  buf.write_string(m.events_played.to_string())
  buf.write_string(",\"fallbackCount\":")
  buf.write_string(m.fallback_count.to_string())
  buf.write_string(",\"lastCue\":")
  match m.last_cue {
    Some(id) => write_json_str(buf, id)
    None => buf.write_string("null")
  }
  buf.write_string(",\"volumes\":{\"master\":")
  write_json_num3(buf, m.volumes.master)
  buf.write_string(",\"music\":")
  write_json_num3(buf, m.volumes.music)
  buf.write_string(",\"ambience\":")
  write_json_num3(buf, m.volumes.ambience)
  buf.write_string(",\"sfx\":")
  write_json_num3(buf, m.volumes.sfx)
  buf.write_char('}')
  match accepted {
    Some(ok) => {
      buf.write_string(",\"accepted\":")
      buf.write_string(if ok { "true" } else { "false" })
    }
    None => ()
  }
  buf.write_char('}')
}

///|
/// Audio kernel export 1: Initial seeded 23 cues, mixer constants, and OST defaults JSON.
#export_name("mc_audio_init")
pub fn mc_audio_init() -> String {
  let m = audio_mixer.val
  let cues = @audio_kernel.fallback_manifest_cues()
  let buf = StringBuilder(capacity=4096)
  buf.write_string("{\"shrinePos\":[")
  write_json_num3(buf, @audio_kernel.SHRINE_POS_X)
  buf.write_char(',')
  write_json_num3(buf, @audio_kernel.SHRINE_POS_Y)
  buf.write_char(',')
  write_json_num3(buf, @audio_kernel.SHRINE_POS_Z)
  buf.write_string("],\"underwaterCutoffHz\":")
  write_json_num3(buf, @audio_kernel.UNDERWATER_CUTOFF_HZ)
  buf.write_string(",\"airCutoffHz\":")
  write_json_num3(buf, @audio_kernel.AIR_CUTOFF_HZ)
  buf.write_string(",\"filterQ\":")
  write_json_num3(buf, @audio_kernel.UNDERWATER_FILTER_Q)
  buf.write_string(",\"crossfadeSec\":")
  write_json_num3(buf, @audio_kernel.MUSIC_CROSSFADE_SEC)
  buf.write_string(",\"footstepStrideBlocks\":")
  write_json_num3(buf, @audio_kernel.FOOTSTEP_STRIDE_BLOCKS)
  buf.write_string(",\"compressor\":{\"threshold\":")
  write_json_num3(buf, @audio_kernel.COMPRESSOR_THRESHOLD_DB)
  buf.write_string(",\"knee\":")
  write_json_num3(buf, @audio_kernel.COMPRESSOR_KNEE_DB)
  buf.write_string(",\"ratio\":")
  write_json_num3(buf, @audio_kernel.COMPRESSOR_RATIO)
  buf.write_string(",\"attack\":")
  write_json_num3(buf, @audio_kernel.COMPRESSOR_ATTACK_SEC)
  buf.write_string(",\"release\":")
  write_json_num3(buf, @audio_kernel.COMPRESSOR_RELEASE_SEC)
  buf.write_string("},\"headroom\":")
  write_headroom_plan_json(buf, m.plan_headroom())
  buf.write_string(",\"cues\":[")
  for i in 0..<cues.length() {
    if i > 0 {
      buf.write_char(',')
    }
    let c = cues[i]
    buf.write_string("{\"id\":")
    write_json_str(buf, c.id)
    buf.write_string(",\"filename\":")
    write_json_str(buf, c.filename)
    buf.write_string(",\"category\":")
    write_json_str(buf, c.category)
    buf.write_string(",\"kind\":")
    write_json_str(buf, c.kind)
    buf.write_string(",\"loop\":")
    buf.write_string(if c.looping { "true" } else { "false" })
    buf.write_string(",\"spatial\":")
    buf.write_string(if c.spatial { "true" } else { "false" })
    buf.write_string(",\"target_lufs\":")
    write_json_num3(buf, c.target_lufs)
    buf.write_string(",\"trim\":")
    write_json_num3(buf, c.trim_gain)
    buf.write_char('}')
  }
  buf.write_string("],\"ost\":")
  write_ost_info_json(buf, m)
  buf.write_char('}')
  buf.to_string()
}

///|
/// Audio kernel export 2: Register/update a manifest cue and return its LUFS trim gain.
#export_name("mc_audio_register_cue")
pub fn mc_audio_register_cue(
  id : String,
  filename : String,
  category : String,
  kind : String,
  looping : Bool,
  spatial : Bool,
  target_lufs : Double,
) -> Double {
  audio_mixer.val.register_cue(
    id, filename, category, kind, looping, spatial, target_lufs,
  ).trim_gain
}

///|
/// Audio kernel export 3: Set volume sliders (`< 0` leaves unchanged) and return
/// `[master, music, ambience, sfx, tau_sec]` (5 floats).
#export_name("mc_audio_set_volumes")
pub fn mc_audio_set_volumes(
  master : Double,
  music : Double,
  ambience : Double,
  sfx : Double,
  tau_sec : Double,
) -> Float32Buf {
  let t = audio_mixer.val.set_volumes(
    master=if master >= 0.0 { Some(master) } else { None },
    music=if music >= 0.0 { Some(music) } else { None },
    ambience=if ambience >= 0.0 { Some(ambience) } else { None },
    sfx=if sfx >= 0.0 { Some(sfx) } else { None },
    tau_sec=if tau_sec > 0.0 {
      tau_sec
    } else {
      @audio_kernel.DEFAULT_BUS_VOL_TAU_SEC
    },
  )
  let out = FixedArray::make(5, 0.0F)
  out[0] = Float::from_double(t.master)
  out[1] = Float::from_double(t.music)
  out[2] = Float::from_double(t.ambience)
  out[3] = Float::from_double(t.sfx)
  out[4] = Float::from_double(t.tau_sec)
  float32_buf_from_fixed(out)
}

///|
/// Audio kernel export 4: Toggle mute and return `[muted, master, music, ambience, sfx, tau_sec]`.
#export_name("mc_audio_toggle_mute")
pub fn mc_audio_toggle_mute() -> Float32Buf {
  let m = audio_mixer.val
  let t = m.toggle_mute()
  let out = FixedArray::make(6, 0.0F)
  out[0] = if m.muted { 1.0F } else { 0.0F }
  out[1] = Float::from_double(t.master)
  out[2] = Float::from_double(t.music)
  out[3] = Float::from_double(t.ambience)
  out[4] = Float::from_double(t.sfx)
  out[5] = Float::from_double(t.tau_sec)
  float32_buf_from_fixed(out)
}

///|
/// Audio kernel export 5: Compute 9-float Web Audio listener pose `[pos(3), fwd(3), up(3)]`.
#export_name("mc_audio_listener_pose")
pub fn mc_audio_listener_pose(
  x : Double,
  eye_y : Double,
  z : Double,
  yaw : Double,
  pitch : Double,
) -> Float32Buf {
  let p = @audio_kernel.compute_listener_pose(x, eye_y, z, yaw, pitch)
  let out = FixedArray::make(9, 0.0F)
  out[0] = Float::from_double(p.x)
  out[1] = Float::from_double(p.y)
  out[2] = Float::from_double(p.z)
  out[3] = Float::from_double(p.forward_x)
  out[4] = Float::from_double(p.forward_y)
  out[5] = Float::from_double(p.forward_z)
  out[6] = Float::from_double(p.up_x)
  out[7] = Float::from_double(p.up_y)
  out[8] = Float::from_double(p.up_z)
  float32_buf_from_fixed(out)
}

///|
/// Audio kernel export 6: Per-frame ambience, underwater filter, 4s dusk/dawn crossfade,
/// and 10-track adaptive OST controller update.
#export_name("mc_audio_update_ambient")
pub fn mc_audio_update_ambient(
  dist_to_shrine : Double,
  is_night : Bool,
  tod : Double,
  eye_in_water : Bool,
  player_y : Double,
  sky_light : Int32,
  biome : String,
  open_screen : String,
  nearby_hostile : Bool,
  near_world_edge : Bool,
  moonbit_ost_track : String,
  active : Bool,
  now_sec : Double,
  now_ms : Double,
  cur_day_gain : Double,
  cur_night_gain : Double,
) -> String {
  let amb : @audio_kernel.AmbienceInput = {
    dist_to_shrine,
    is_night,
    eye_in_water,
    player_y,
    sky_light,
    active,
  }
  let ost_ctx : @audio_kernel.OstAdaptiveContext = {
    dist_to_shrine,
    is_night,
    tod: if tod >= 0.0 {
      Some(tod)
    } else {
      None
    },
    player_y,
    sky_light,
    biome,
    open_screen,
    nearby_hostile,
    near_world_edge,
    moonbit_ost_track: if moonbit_ost_track.length() > 0 {
      Some(moonbit_ost_track)
    } else {
      None
    },
    active,
  }
  let cmds = audio_mixer.val.update_ambient(
    amb,
    ost_ctx,
    now_sec,
    now_ms,
    current_day_gain=cur_day_gain,
    current_night_gain=cur_night_gain,
  )
  let buf = StringBuilder(capacity=512)
  buf.write_string("{\"filter\":{\"changed\":")
  buf.write_string(if cmds.filter.changed { "true" } else { "false" })
  buf.write_string(",\"cutoffHz\":")
  write_json_num3(buf, cmds.filter.cutoff_hz)
  buf.write_string(",\"tauSec\":")
  write_json_num3(buf, cmds.filter.tau_sec)
  buf.write_string("},\"music\":")
  write_music_cmd_json(buf, cmds.music)
  buf.write_string(",\"ambience\":{\"windGain\":")
  write_json_num3(buf, cmds.ambience.wind_gain)
  buf.write_string(",\"caveGain\":")
  write_json_num3(buf, cmds.ambience.cave_gain)
  buf.write_string(",\"shrineGain\":")
  write_json_num3(buf, cmds.ambience.shrine_gain)
  buf.write_string(",\"procWindGain\":")
  write_json_num3(buf, cmds.ambience.proc_wind_gain)
  buf.write_string(",\"procShrineGain\":")
  write_json_num3(buf, cmds.ambience.proc_shrine_gain)
  buf.write_string(",\"windTau\":")
  write_json_num3(buf, cmds.ambience.wind_tau_sec)
  buf.write_string(",\"caveTau\":")
  write_json_num3(buf, cmds.ambience.cave_tau_sec)
  buf.write_string(",\"shrineTau\":")
  write_json_num3(buf, cmds.ambience.shrine_tau_sec)
  buf.write_string(",\"procTau\":")
  write_json_num3(buf, cmds.ambience.proc_tau_sec)
  buf.write_string("},\"ostAction\":")
  write_ost_action_json(
    buf,
    cmds.ost_action,
    attempt_id=audio_mixer.val.ost.issued_start_attempt_id,
  )
  buf.write_char('}')
  buf.to_string()
}

///|
/// Audio kernel export 7: Plan any named or convenience audio cue (returns `""` if muted/no-op).
#export_name("mc_audio_plan_cue")
pub fn mc_audio_plan_cue(
  kind : String,
  arg_str : String,
  arg_int : Int32,
  gain_scale : Double,
  playback_rate : Double,
  has_pos : Bool,
  x : Double,
  y : Double,
  z : Double,
) -> String {
  let m = audio_mixer.val
  let pos : @audio_kernel.Vec3? = if has_pos {
    Some({ x, y, z, })
  } else {
    None
  }
  let g = if gain_scale > 0.0 { gain_scale } else { 1.0 }
  let r = if playback_rate > 0.0 { playback_rate } else { 1.0 }
  if kind == "toggle_time" {
    let (mcmd, chime) = m.plan_toggle_time(arg_int != 0, x)
    let buf = StringBuilder(capacity=256)
    buf.write_string("{\"music\":")
    write_music_cmd_json(buf, mcmd)
    buf.write_string(",\"cue\":")
    match chime {
      Some(c) => write_cue_cmd_json(buf, c)
      None => buf.write_string("null")
    }
    buf.write_char('}')
    return buf.to_string()
  }
  let planned : @audio_kernel.CueCommand? = match kind {
    "cue" => m.plan_cue(arg_str, gain_scale=g, playback_rate=r, pos~)
    "frame_event" => m.plan_frame_event(arg_str, pos~)
    "break" => {
      let base = m.plan_break(arg_int, pos~, gain_scale=g)
      match base {
        Some(c) =>
          if playback_rate > 0.0 {
            Some({ ..c, playback_rate: r, })
          } else {
            Some(c)
          }
        None => None
      }
    }
    "place" => m.plan_place(arg_int, pos~)
    "splash" => m.plan_splash(entering=arg_int != 0, pos~)
    "land" => {
      let (ground_block, in_water) = if arg_int > 0 {
        (arg_int, arg_int == @world.BLOCK_WATER)
      } else {
        match engine_state.val {
          Some(st) =>
            if st.player.in_water {
              (@world.BLOCK_WATER, true)
            } else {
              (supporting_ground_block(st.world, st.player), false)
            }
          None => (@world.BLOCK_GRASS, false)
        }
      }
      let is_water_land = in_water || ground_block == @world.BLOCK_WATER
      let (base_cue, land_rate, land_scale) = @audio_kernel.land_cue_params(g)
      let land_cue = if base_cue == "hurt_impact" {
        "hurt_impact"
      } else {
        @audio_kernel.footstep_cue_for_block(ground_block, is_water_land)
      }
      let eff_rate = if playback_rate > 0.0 { r } else { land_rate }
      m.plan_cue(land_cue, playback_rate=eff_rate, gain_scale=land_scale, pos~)
    }
    "slot" => m.plan_slot()
    "ui_click" => m.plan_ui_click()
    "craft" => m.plan_craft()
    "chest_open" => m.plan_chest_open(pos~)
    "smelt" => m.plan_smelt(pos~)
    "eat" => m.plan_eat()
    "hurt" => m.plan_hurt()
    "shrine_chime" => m.plan_shrine_chime(pos~)
    _ => m.plan_cue(arg_str, gain_scale=g, playback_rate=r, pos~)
  }
  match planned {
    Some(c) => {
      let buf = StringBuilder(capacity=256)
      write_cue_cmd_json(buf, c)
      buf.to_string()
    }
    None => ""
  }
}

///|
/// Audio kernel export 8: Footstep stride accumulator or rate-limited step.
/// Resolves actual `supporting_ground_block` when `ground_block_id <= 0` so material
/// routing always matches grass/dirt (`step_grass`), sand (`step_sand`), stone (`step_stone`),
/// or water (`step_water`).
#export_name("mc_audio_footstep")
pub fn mc_audio_footstep(
  horiz_dist : Double,
  in_water : Bool,
  on_ground : Bool,
  flying : Bool,
  ground_block_id : Int32,
  active : Bool,
  now_ms : Double,
  rate_limited : Bool,
  sprinting : Bool,
) -> String {
  let m = audio_mixer.val
  let resolved_block = if ground_block_id > 0 {
    ground_block_id
  } else {
    match engine_state.val {
      Some(st) => supporting_ground_block(st.world, st.player)
      None => @world.BLOCK_GRASS
    }
  }
  let eff_in_water = in_water || resolved_block == @world.BLOCK_WATER
  let planned = if rate_limited {
    m.play_step(
      now_ms,
      in_water=eff_in_water,
      sprinting~,
      ground_block_id=resolved_block,
    )
  } else {
    m.update_footsteps(
      horiz_dist,
      in_water=eff_in_water,
      on_ground~,
      flying~,
      ground_block_id=resolved_block,
      active~,
    )
  }
  match planned {
    Some(c) => {
      let buf = StringBuilder(capacity=256)
      write_cue_cmd_json(buf, c)
      buf.to_string()
    }
    None => ""
  }
}

///|
/// Audio kernel export 9: OST playlist & mixer lifecycle commands (`set_mode`,
/// `select_id`, `select_index`, `step`, `on_ended`, `start_playing`, `sync_music`,
/// `mark_rendered`, `mark_started`, `mark_stopped`, `mark_music_started`,
/// `mark_ambience_started`, `record_fallback`, `info`).
#export_name("mc_audio_ost_cmd")
pub fn mc_audio_ost_cmd(
  cmd : String,
  arg_str : String,
  arg_int : Int32,
  arg_bool : Bool,
  arg_num : Double,
) -> String {
  let m = audio_mixer.val
  let buf = StringBuilder(capacity=512)
  match cmd {
    "mark_rendered" => {
      let lufs : Double? = if arg_num < 0.0 { Some(arg_num) } else { None }
      m.ost.mark_track_rendered(arg_str, target_lufs=lufs)
      write_ost_info_json(buf, m)
    }
    "mark_started" => {
      let ts : Double? = if arg_num >= 0.0 && !arg_num.is_nan() && !arg_num.is_inf() {
        Some(arg_num)
      } else {
        None
      }
      let ok = m.ost.mark_track_started_strict(arg_str, arg_int, now_ms=ts)
      write_ost_info_json(buf, m, accepted=Some(ok))
    }
    "mark_failed" => {
      let ok = m.ost.mark_track_failed_strict(arg_int, track_id=arg_str)
      write_ost_info_json(buf, m, accepted=Some(ok))
    }
    "mark_stopped" => {
      let ok = m.ost.mark_track_stopped_strict(arg_int, track_id=arg_str)
      write_ost_info_json(buf, m, accepted=Some(ok))
    }
    "request_retry" => {
      let cf = if arg_num > 0.0 && !arg_num.is_nan() && !arg_num.is_inf() {
        arg_num
      } else {
        2.0
      }
      let act = m.ost.issue_owned_play(arg_str, cf, replace_pending=arg_bool)
      buf.write_string("{\"action\":")
      write_ost_action_json(buf, act, attempt_id=m.ost.issued_start_attempt_id)
      buf.write_string(",\"info\":")
      write_ost_info_json(buf, m)
      buf.write_char('}')
    }
    "seed_track" => {
      m.ost.seed_initial_track(arg_str)
      write_ost_info_json(buf, m)
    }
    "mark_music_started" => {
      m.mark_music_started(arg_bool)
      write_ost_info_json(buf, m)
    }
    "mark_ambience_started" => {
      m.mark_ambience_started(arg_bool)
      write_ost_info_json(buf, m)
    }
    "record_fallback" => {
      m.record_fallback()
      write_ost_info_json(buf, m)
    }
    "set_mode" => {
      let _ = m.ost.set_mode(@audio_kernel.OstMode::from_name(arg_str))
      write_ost_info_json(buf, m)
    }
    "select_id" => {
      let (_, act) = m.ost.select_track_by_id(arg_str, preview=arg_bool)
      buf.write_string("{\"action\":")
      write_ost_action_json(buf, act, attempt_id=m.ost.issued_start_attempt_id)
      buf.write_string(",\"info\":")
      write_ost_info_json(buf, m)
      buf.write_char('}')
    }
    "select_index" => {
      let (_, act) = m.ost.select_track_by_index(arg_int, preview=arg_bool)
      buf.write_string("{\"action\":")
      write_ost_action_json(buf, act, attempt_id=m.ost.issued_start_attempt_id)
      buf.write_string(",\"info\":")
      write_ost_info_json(buf, m)
      buf.write_char('}')
    }
    "step" => {
      let (_, act) = m.ost.step_track(delta=arg_int, preview=arg_bool)
      buf.write_string("{\"action\":")
      write_ost_action_json(buf, act, attempt_id=m.ost.issued_start_attempt_id)
      buf.write_string(",\"info\":")
      write_ost_info_json(buf, m)
      buf.write_char('}')
    }
    "on_ended" => {
      let act = m.ost.on_track_ended(m.music_active, ended_track_id=arg_str)
      buf.write_string("{\"action\":")
      write_ost_action_json(buf, act, attempt_id=m.ost.issued_start_attempt_id)
      buf.write_string(",\"info\":")
      write_ost_info_json(buf, m)
      buf.write_char('}')
    }
    "start_playing" => {
      let (mcmd, act) = m.start_playing(arg_num, arg_int.to_double() * 0.001)
      buf.write_string("{\"music\":")
      write_music_cmd_json(buf, mcmd)
      buf.write_string(",\"action\":")
      write_ost_action_json(buf, act, attempt_id=m.ost.issued_start_attempt_id)
      buf.write_string(",\"info\":")
      write_ost_info_json(buf, m)
      buf.write_char('}')
    }
    "sync_music" => {
      let fade = if arg_num > 0.0 { arg_num } else { 0.45 }
      let mcmd = m.sync_music_gains(arg_int.to_double() * 0.001, fade_sec=fade)
      write_music_cmd_json(buf, mcmd)
    }
    "update_music" => {
      let mcmd = m.update_music(arg_num, arg_bool, arg_int.to_double() * 0.001)
      write_music_cmd_json(buf, mcmd)
    }
    _ => write_ost_info_json(buf, m)
  }
  buf.to_string()
}

///|
/// Audio kernel export 10: Convert linear RMS to dBFS (`-120` floor).
#export_name("mc_audio_rms_db")
pub fn mc_audio_rms_db(rms : Double) -> Double {
  @audio_kernel.rms_to_db(rms)
}

///|
/// Audio kernel export 11: Register cue with measured LUFS + true-peak ceiling and
/// return the single authoritative MoonBit trim gain (`SC2-SFX-005`).
#export_name("mc_audio_register_cue_lufs")
pub fn mc_audio_register_cue_lufs(
  id : String,
  filename : String,
  category : String,
  kind : String,
  looping : Bool,
  spatial : Bool,
  target_lufs : Double,
  measured_lufs : Double,
  true_peak_dbtp : Double,
) -> Double {
  let meas : Double? = if measured_lufs.is_nan() || measured_lufs.is_inf() {
    None
  } else {
    Some(measured_lufs)
  }
  let tp = if true_peak_dbtp.is_nan() || true_peak_dbtp.is_inf() {
    -2.8
  } else {
    true_peak_dbtp
  }
  audio_mixer.val.register_cue(
    id,
    filename,
    category,
    kind,
    looping,
    spatial,
    target_lufs,
    measured_lufs=meas,
    true_peak_dbtp=tp,
  ).trim_gain
}

///|
/// Audio kernel export 12: Active pre-limiter headroom & normative limiter plan JSON
/// routed through `@formal_kernels.headroom_plan` and `combined_mix_headroom_ok` (`SC2-SFX-005`).
#export_name("mc_audio_headroom_plan")
pub fn mc_audio_headroom_plan() -> String {
  let buf = StringBuilder(capacity=256)
  write_headroom_plan_json(buf, audio_mixer.val.plan_headroom())
  buf.to_string()
}

///|
/// Audio kernel export 13: Proved equal-power `(outgoing, incoming)` crossfade weights
/// routed through `@audio_kernel.ost_equal_power_weights` -> `@formal_kernels.ost_fade_weights`.
#export_name("mc_audio_fade_weights")
pub fn mc_audio_fade_weights(progress : Double) -> Float32Buf {
  let (w_out, w_in) = @audio_kernel.ost_equal_power_weights(progress)
  let out = FixedArray::make(2, 0.0F)
  out[0] = Float::from_double(w_out)
  out[1] = Float::from_double(w_in)
  float32_buf_from_fixed(out)
}

///|
/// Audio kernel export 14: Proved async readiness reducer (`SC2-AUD-005`) routed directly
/// through `@formal_kernels.audio_reduce_event`.
/// Returns bitmask: bit 0 = `next_ctx_running`, bit 1 = `next_deck_playing`, bit 2 = `applied`.
#export_name("mc_audio_reduce_event")
pub fn mc_audio_reduce_event(
  current_attempt : Int32,
  event_attempt : Int32,
  ctx_running : Bool,
  deck_playing : Bool,
  event_kind : Int32,
) -> Int32 {
  let (next_ctx, next_deck, applied) = @formal_kernels.audio_reduce_event(
    current_attempt, event_attempt, ctx_running, deck_playing, event_kind,
  )
  (if next_ctx { 1 } else { 0 }) |
  (if next_deck { 2 } else { 0 }) |
  (if applied { 4 } else { 0 })
}

///|
/// Audio kernel export 15: Proved silence-probe watchdog step (`SC2-AUD-006`) routed directly
/// through `@formal_kernels.audio_probe_step`.
/// Returns packed int: low 2 bits = `next_zero_windows` (`0..3`), bit 3 (`8`) = `trigger_recovery`.
#export_name("mc_audio_probe_step")
pub fn mc_audio_probe_step(
  zero_windows : Int32,
  current_route_match : Bool,
  elapsed_after_grace : Bool,
  ost_rms_positive : Bool,
  recovery_tried : Bool,
) -> Int32 {
  let clamped_zeros = if zero_windows < 0 {
    0
  } else if zero_windows > 3 {
    3
  } else {
    zero_windows
  }
  let (next_zeros, trigger_recovery) = @formal_kernels.audio_probe_step(
    clamped_zeros, current_route_match, elapsed_after_grace, ost_rms_positive, recovery_tried,
  )
  next_zeros | (if trigger_recovery { 8 } else { 0 })
}

///|
/// Audio kernel export 16: Proved bounded audio lifecycle phase step (`SC2-AUD-007`)
/// routed directly through `@formal_kernels.audio_next_action` (`0..6`).
#export_name("mc_audio_next_action")
pub fn mc_audio_next_action(
  phase : Int32,
  elapsed_ms : Int32,
  deadline_ms : Int32,
  muted : Bool,
  retries_used : Int32,
  max_retries : Int32,
) -> Int32 {
  let safe_phase = if phase < 0 { 0 } else if phase > 6 { 6 } else { phase }
  let safe_elapsed = if elapsed_ms < 0 { 0 } else { elapsed_ms }
  let safe_deadline = if deadline_ms < 0 { 0 } else { deadline_ms }
  let safe_retries = if retries_used < 0 { 0 } else { retries_used }
  let safe_max = if max_retries < 0 { 0 } else { max_retries }
  @formal_kernels.audio_next_action(
    safe_phase, safe_elapsed, safe_deadline, muted, safe_retries, safe_max,
  )
}

///|
/// Audio kernel export 17: Proved Enable/Retry Music prompt visibility (`SC2-AUD-008`)
/// routed directly through `@formal_kernels.audio_prompt_visible`.
#export_name("mc_audio_prompt_visible")
pub fn mc_audio_prompt_visible(
  wants_music : Bool,
  muted : Bool,
  status : Int32,
  has_qualified_signal : Bool,
) -> Bool {
  @formal_kernels.audio_prompt_visible(
    wants_music, muted, status, has_qualified_signal,
  )
}

///|
/// Audio kernel export 18: Advance audio frame counter & ownership epoch before
/// listener publication (`SC2-SFX-006`).
#export_name("mc_audio_begin_frame")
pub fn mc_audio_begin_frame(frame_seq : Int32, epoch : Int32) -> Unit {
  let ep : Int? = if epoch >= 0 { Some(epoch) } else { None }
  audio_mixer.val.begin_frame(frame_seq, epoch=ep)
}

///|
/// Audio kernel export 19: Advance audio ownership epoch on ownership loss/load/respawn,
/// expiring stale-epoch queued SFX events (`SC2-SFX-004`, `SC2-SFX-006`).
#export_name("mc_audio_advance_epoch")
pub fn mc_audio_advance_epoch(epoch : Int32) -> Int32 {
  let m = audio_mixer.val
  if epoch > m.current_epoch {
    m.begin_frame(m.current_frame, epoch=Some(epoch))
    epoch
  } else {
    m.bump_epoch()
  }
}

///|
/// Audio kernel export 20: Validate & publish current-frame listener pose without
/// pre-sanitizing invalid coordinates (`SC2-SFX-006`), returning 10 floats:
/// `[valid (1.0/0.0), pos(3), fwd(3), up(3)]`.
let listener_pose_ring : FixedArray[Float32Buf] = FixedArray::makei(8, fn(_) {
  float32_buf_alloc_static(10)
})

///|
let listener_pose_ring_idx : Ref[Int] = { val: 0, }

///|
#export_name("mc_audio_listener_pose_frame")
pub fn mc_audio_listener_pose_frame(
  x : Double,
  eye_y : Double,
  z : Double,
  yaw : Double,
  pitch : Double,
  frame_seq : Int32,
  epoch : Int32,
) -> Float32Buf {
  let f : Int? = if frame_seq >= 0 { Some(frame_seq) } else { None }
  let e : Int? = if epoch >= 0 { Some(epoch) } else { None }
  let (p, valid) = audio_mixer.val.update_listener(
    x,
    eye_y,
    z,
    yaw,
    pitch,
    frame=f,
    epoch=e,
  )
  let idx = listener_pose_ring_idx.val
  listener_pose_ring_idx.val = (idx + 1) & 7
  let dst = listener_pose_ring[idx]
  float32_buf_set_double(dst, 0, if valid { 1.0 } else { 0.0 })
  float32_buf_set_double(dst, 1, p.x)
  float32_buf_set_double(dst, 2, p.y)
  float32_buf_set_double(dst, 3, p.z)
  float32_buf_set_double(dst, 4, p.forward_x)
  float32_buf_set_double(dst, 5, p.forward_y)
  float32_buf_set_double(dst, 6, p.forward_z)
  float32_buf_set_double(dst, 7, p.up_x)
  float32_buf_set_double(dst, 8, p.up_y)
  float32_buf_set_double(dst, 9, p.up_z)
  dst
}

///|
fn sfx_disposition_name(d : @audio_kernel.SfxDisposition) -> String {
  match d {
    Played => "Played"
    Queued => "Queued"
    Expired => "Expired"
    OverflowDropped => "OverflowDropped"
    RejectedDuplicate => "RejectedDuplicate"
  }
}

///|
fn write_sfx_admit_json(
  buf : StringBuilder,
  res : @audio_kernel.SfxAdmitResult,
) -> Unit {
  buf.write_string("{\"id\":")
  buf.write_string(res.id.to_string())
  buf.write_string(",\"disposition\":")
  write_json_str(buf, sfx_disposition_name(res.disposition))
  buf.write_string(",\"queueLen\":")
  buf.write_string(res.queue_len.to_string())
  buf.write_string(",\"command\":")
  match res.command {
    Some(cmd) => write_cue_cmd_json(buf, cmd)
    None => buf.write_string("null")
  }
  buf.write_char('}')
}

///|
/// Audio kernel export 21: Admit one sequenced SFX event through
/// `AudioMixerKernel::admit_sfx_event` -> `@formal_kernels.sfx_queue_step` (`SC2-SFX-004`).
#export_name("mc_audio_admit_sfx")
pub fn mc_audio_admit_sfx(
  event_id : Int32,
  cue_id : String,
  now_ms : Double,
  ctx_running : Bool,
  gain_scale : Double,
  playback_rate : Double,
  has_pos : Bool,
  x : Double,
  y : Double,
  z : Double,
) -> String {
  let m = audio_mixer.val
  m.set_sfx_context_running(ctx_running)
  let pos : @audio_kernel.Vec3? = if has_pos {
    Some({ x, y, z, })
  } else {
    None
  }
  let g = if gain_scale > 0.0 && !gain_scale.is_nan() && !gain_scale.is_inf() {
    gain_scale
  } else {
    1.0
  }
  let r = if playback_rate > 0.0 &&
    !playback_rate.is_nan() &&
    !playback_rate.is_inf() {
    playback_rate
  } else {
    1.0
  }
  let res = m.admit_sfx_event(
    event_id,
    cue_id,
    now_ms,
    ctx_running=Some(ctx_running),
    gain_scale=g,
    playback_rate=r,
    pos~,
  )
  let buf = StringBuilder(capacity=320)
  write_sfx_admit_json(buf, res)
  buf.to_string()
}

///|
/// Audio kernel export 22: Drain/expire queued SFX events through
/// `AudioMixerKernel::drain_sfx_queue` -> `@formal_kernels.sfx_queue_step` (`SC2-SFX-004`).
#export_name("mc_audio_drain_sfx")
pub fn mc_audio_drain_sfx(now_ms : Double, ctx_running : Bool) -> String {
  mc_audio_drain_sfx_ready(now_ms, ctx_running, "")
}

///|
/// Audio kernel export 22b: Drain/expire queued SFX events while preserving original IDs
/// and immutable 350 ms deadlines for cue IDs listed in `pending_cues_csv` (`R3-02`).
#export_name("mc_audio_drain_sfx_ready")
pub fn mc_audio_drain_sfx_ready(
  now_ms : Double,
  ctx_running : Bool,
  pending_cues_csv : String,
) -> String {
  let m = audio_mixer.val
  m.set_sfx_context_running(ctx_running)
  let items = m.drain_sfx_queue(
    now_ms,
    ctx_running=Some(ctx_running),
    pending_cues_csv~,
  )
  let buf = StringBuilder(capacity=512)
  buf.write_char('[')
  for i in 0..<items.length() {
    if i > 0 {
      buf.write_char(',')
    }
    write_sfx_admit_json(buf, items[i])
  }
  buf.write_char(']')
  buf.to_string()
}

///|
/// Host autosave export 1: Report current-frame DOM update duration (ms) with shared
/// frame sequence identity and timestamp so budgeted autosave slices share the exact
/// `8000 us` foreground budget with DOM work (`SC2-NAV-013`, `R1-04`).
#export_name("mc_host_report_frame_dom_ms")
pub fn mc_host_report_frame_dom_ms(dom_ms : Double) -> Unit {
  record_frame_dom_timing(
    current_frame_seq.val + 1,
    dom_ms,
    @browser.now_ms(),
  )
}

///|
/// Host autosave export 1b: Report DOM duration bound to an explicit browser `frame_seq`
/// and `perf_now_ms` timestamp so multiple DOM passes + autosave slices in the SAME frame
/// sum against the shared 8 ms ceiling (`R1-04`, `N-3`).
#export_name("mc_host_report_frame_dom")
pub fn mc_host_report_frame_dom(
  frame_seq : Int32,
  dom_ms : Double,
  perf_now_ms : Double,
) -> Unit {
  record_frame_dom_timing(frame_seq, dom_ms, perf_now_ms)
}

///|
/// Host autosave export 1c: Reset window-scoped frame pacing peaks, slice count,
/// and per-frame/per-slice traces together at the start of a steady-state window
/// without disturbing cumulative autosave commit totals.
#export_name("mc_host_reset_pacing_peaks")
pub fn mc_host_reset_pacing_peaks() -> Unit {
  reset_frame_pacing_peaks()
}

///|
/// Host autosave export 2: Export real timed budgeted autosave + DOM telemetry JSON (`SC2-NAV-013`).
#export_name("mc_autosave_telemetry")
pub fn mc_autosave_telemetry() -> String {
  let buf = StringBuilder(capacity=384)
  buf.write_string("{\"lastWorkMs\":")
  write_json_num3(buf, last_autosave_work_ms.val)
  buf.write_string(",\"lastSliceMs\":")
  write_json_num3(buf, last_autosave_slice_ms.val)
  buf.write_string(",\"maxSliceMs\":")
  write_json_num3(buf, max_autosave_slice_ms.val)
  buf.write_string(",\"maxSlicePerfMs\":")
  write_json_num3(buf, max_autosave_slice_perf_ms.val)
  buf.write_string(",\"maxFrameDomMs\":")
  write_json_num3(buf, max_frame_dom_ms.val)
  buf.write_string(",\"maxFrameDomPerfMs\":")
  write_json_num3(buf, max_frame_dom_perf_ms.val)
  buf.write_string(",\"maxCombinedSaveDomMs\":")
  write_json_num3(buf, max_combined_save_dom_ms.val)
  buf.write_string(",\"maxCombinedSaveDomPerfMs\":")
  write_json_num3(buf, max_combined_save_dom_perf_ms.val)
  buf.write_string(",\"currentFrameSeq\":")
  buf.write_string(current_frame_seq.val.to_string())
  buf.write_string(",\"sliceCount\":")
  buf.write_string(autosave_slice_count.val.to_string())
  buf.write_string(",\"commitCount\":")
  buf.write_string(autosave_commits_count.val.to_string())
  buf.write_string(",\"lastDirtyChunks\":")
  buf.write_string(last_autosave_dirty_chunks.val.to_string())
  buf.write_string(",\"lastChangedChunks\":")
  buf.write_string(last_autosave_changed_chunks.val.to_string())
  buf.write_string(",\"lastCleanChunksSkipped\":")
  buf.write_string(last_autosave_clean_chunks_skipped.val.to_string())
  buf.write_string(",\"lastEditedDuringPrep\":")
  buf.write_string(
    if last_autosave_edited_during_prep.val { "true" } else { "false" },
  )
  buf.write_char('}')
  buf.to_string()
}

///|
/// Host autosave export 2b: Export per-frame DOM duration samples (0.01 ms ints)
/// and per-slice autosave + DOM combined timing trace (`R1-04`, `R1-13`).
/// Read-only snapshot intended to be queried once at the end of a measurement window.
#export_name("mc_host_frame_budget_trace")
pub fn mc_host_frame_budget_trace() -> String {
  let buf = StringBuilder(capacity=2048)
  buf.write_string("{\"frameDomMsHundredths\":[")
  let n_dom = frame_dom_samples_hundredths.length()
  let mut wrote_dom = false
  for i = 0; i < n_dom; i = i + 1 {
    if wrote_dom {
      buf.write_char(',')
    }
    buf.write_string(frame_dom_samples_hundredths[i].to_string())
    wrote_dom = true
  }
  if current_frame_seq.val > 0 && last_frame_dom_ms.val > 0.0 {
    let cur_h = @math.round(last_frame_dom_ms.val * 100.0).to_int()
    if wrote_dom {
      buf.write_char(',')
    }
    buf.write_string(cur_h.to_string())
  }
  buf.write_string("],\"sliceTrace\":[")
  let n_sl = autosave_slice_trace.length()
  for i = 0; i < n_sl; i = i + 1 {
    if i > 0 {
      buf.write_char(',')
    }
    let (fseq, dms, sms, cms, pms) = autosave_slice_trace[i]
    buf.write_char('[')
    buf.write_string(fseq.to_string())
    buf.write_char(',')
    write_json_num3(buf, dms)
    buf.write_char(',')
    write_json_num3(buf, sms)
    buf.write_char(',')
    write_json_num3(buf, cms)
    buf.write_char(',')
    write_json_num3(buf, pms)
    buf.write_char(']')
  }
  buf.write_string("]}")
  buf.to_string()
}

///|
/// Host kernel export 1: Parse URL launcher query string into validated JSON.
#export_name("mc_parse_launch")
pub fn mc_parse_launch(search : String) -> String {
  @host_kernel.LaunchConfig::parse(search).to_json_string()
}

///|
/// Host kernel export 2: Clamp & normalize user settings JSON (defaults + range guards).
#export_name("mc_clamp_settings")
pub fn mc_clamp_settings(raw_json : String) -> String {
  let clamped = @host_kernel.HostSettings::from_json(raw_json).clamped()
  host_settings.val = clamped
  clamped.to_json_string()
}

///|
/// Host kernel export 3: Push sample to telemetry ring (`0=raf, 1=cpu, 2=step, 3=mesh_mbt, 4=mesh_parse`).
#export_name("mc_telemetry_push")
pub fn mc_telemetry_push(ring_id : Int32, val : Double) -> Unit {
  let t = telemetry_host.val
  match ring_id {
    0 => t.raf.push(val)
    1 => t.cpu_frame.push(val)
    2 => t.step.push(val)
    3 => t.mesh_mbt.push(val)
    4 => t.mesh_parse.push(val)
    _ => ()
  }
}

///|
fn write_ring_summary_json(
  buf : StringBuilder,
  s : @host_kernel.RingSummary,
) -> Unit {
  buf.write_string("{\"p50\":")
  write_json_num3(buf, s.p50)
  buf.write_string(",\"p95\":")
  write_json_num3(buf, s.p95)
  buf.write_string(",\"p99\":")
  write_json_num3(buf, s.p99)
  buf.write_string(",\"avg\":")
  write_json_num3(buf, s.avg)
  buf.write_string(",\"fps\":")
  buf.write_string(s.fps.to_string())
  buf.write_string(",\"fps1Low\":")
  buf.write_string(s.fps_1pct_low.to_string())
  buf.write_char('}')
}

///|
/// Host kernel export 4: 10 Hz throttled telemetry snapshot (percentiles, FPS,
/// face-culling %, and normalized sparkline frame). Returns `""` when throttled.
#export_name("mc_telemetry_snapshot")
pub fn mc_telemetry_snapshot(
  now_ms : Double,
  force : Bool,
  loaded_chunks : Int32,
  rendered_quads : Int32,
  solid_blocks : Int32,
) -> String {
  let t = telemetry_host.val
  if !t.should_refresh_ui(now_ms, force) {
    return ""
  }
  let raf = t.raf.percentiles()
  let cpu = t.cpu_frame.percentiles()
  let step = t.step.percentiles()
  let mesh_mbt = t.mesh_mbt.percentiles()
  let mesh_parse = t.mesh_parse.percentiles()
  let cull = t.face_culling(loaded_chunks, rendered_quads, solid_blocks)
  let spark = t.sparkline()
  let buf = StringBuilder(capacity=1024)
  buf.write_string("{\"raf\":")
  write_ring_summary_json(buf, raf)
  buf.write_string(",\"cpu\":")
  write_ring_summary_json(buf, cpu)
  buf.write_string(",\"step\":")
  write_ring_summary_json(buf, step)
  buf.write_string(",\"meshMbt\":")
  write_ring_summary_json(buf, mesh_mbt)
  buf.write_string(",\"meshParse\":")
  write_ring_summary_json(buf, mesh_parse)
  buf.write_string(",\"cullPct\":")
  write_json_num3(buf, cull.display_cull_pct)
  buf.write_string(",\"spark\":{\"scaleMs\":")
  write_json_num3(buf, spark.scale_ms)
  buf.write_string(",\"ready\":")
  buf.write_string(if spark.ready { "true" } else { "false" })
  buf.write_string(",\"primary\":")
  write_num_array(buf, spark.primary_norm)
  buf.write_string(",\"secondary\":")
  write_num_array(buf, spark.secondary_norm)
  buf.write_string("}}")
  buf.to_string()
}

///|
fn parse_json_num_array(raw : String) -> Array[Double] {
  let out : Array[Double] = []
  let parsed = Some(@json.parse(raw)) catch { _ => None }
  match parsed {
    Some(Array(items)) =>
      for item in items {
        match item {
          Number(n, ..) => out.push(n)
          _ => ()
        }
      }
    _ => ()
  }
  out
}

///|
/// Host kernel export 5: Compute median-of-N micro-benchmark summary JSON & cache cull ratio.
#export_name("mc_telemetry_microbench")
pub fn mc_telemetry_microbench(
  iterations : Int32,
  ray_json : String,
  step_json : String,
  mesh_json : String,
  quads : Int32,
  cull_ratio : Double,
) -> String {
  if cull_ratio > 0.0 {
    telemetry_host.val.record_cull_ratio(cull_ratio)
  }
  let ray = parse_json_num_array(ray_json)
  let step = parse_json_num_array(step_json)
  let mesh = parse_json_num_array(mesh_json)
  let res = @host_kernel.compute_micro_bench(iterations, ray, step, mesh, quads)
  let buf = StringBuilder(capacity=256)
  buf.write_string("{\"runs\":")
  buf.write_string(ray.length().to_string())
  buf.write_string(",\"iterations\":")
  buf.write_string(res.iterations.to_string())
  buf.write_string(",\"rayMs\":")
  write_json_num3(buf, res.ray_ms)
  buf.write_string(",\"stepMs\":")
  write_json_num3(buf, res.step_ms)
  buf.write_string(",\"meshMs\":")
  write_json_num3(buf, res.mesh_ms)
  buf.write_string(",\"raycasts_per_sec\":")
  buf.write_string(res.raycasts_per_sec.to_string())
  buf.write_string(",\"steps_per_sec\":")
  buf.write_string(res.steps_per_sec.to_string())
  buf.write_string(",\"chunks_per_sec\":")
  write_json_num3(buf, res.chunks_per_sec_tenths.to_double() / 10.0)
  buf.write_string(",\"quads_per_sec\":")
  buf.write_string(res.quads_per_sec.to_string())
  buf.write_string(",\"quads\":")
  buf.write_string(res.quads.to_string())
  buf.write_char('}')
  buf.to_string()
}

///|
/// Host kernel export 6: Two-press 2-second R world-reset guard + deterministic seed step.
#export_name("mc_reset_guard")
pub fn mc_reset_guard(
  now_ms : Double,
  from_key : Bool,
  current_seed : Int32,
  unit_rand : Double,
) -> String {
  let decision = reset_guard.val.request(now_ms, from_key)
  let confirmed = decision.is_confirmed()
  let next_seed = if confirmed {
    @host_kernel.next_regen_seed(current_seed.to_uint64(), unit_rand)
  } else {
    current_seed.to_uint64()
  }
  let buf = StringBuilder(capacity=96)
  buf.write_string("{\"confirmed\":")
  buf.write_string(if confirmed { "true" } else { "false" })
  buf.write_string(",\"nextSeed\":")
  buf.write_string(next_seed.to_string())
  buf.write_char('}')
  buf.to_string()
}

///|
fn survival_slot_to_ui(slot : @survival.Slot) -> @ui_vm.SlotInput? {
  match slot {
    Empty => None
    Stack(it, count, dur) =>
      Some(
        @ui_vm.SlotInput::new(
          it.to_key(),
          name=it.display_name(),
          count~,
          durability=dur,
          max_durability=it.max_durability(),
          tile=it.tile_id(),
          block_id=it.placeable_block(),
          is_tool=it.is_tool(),
          is_food=it.food_value() > 0,
        ),
      )
  }
}

///|
/// UI-VM export 1: Vitals view-model + rendered SVG strips (hearts, hunger, oxygen).
#export_name("mc_ui_vitals_html")
pub fn mc_ui_vitals_html(
  health : Double,
  hunger : Double,
  oxygen : Double,
  eye_in_water : Bool,
  is_creative : Bool,
) -> String {
  let vm = @ui_vm.compute_vitals(
    @ui_vm.VitalsInput::from_doubles(
      health, hunger, oxygen, eye_in_water, is_creative,
    ),
  )
  let hearts_sb = StringBuilder(capacity=1600)
  for f in vm.hearts {
    hearts_sb.write_string(@ui_vm.heart_svg(f))
  }
  let hunger_sb = StringBuilder(capacity=1600)
  for f in vm.hunger_icons {
    hunger_sb.write_string(@ui_vm.hunger_svg(f))
  }
  let oxygen_sb = StringBuilder(capacity=1200)
  if vm.show_oxygen {
    for b in vm.oxygen_icons {
      oxygen_sb.write_string(@ui_vm.bubble_svg(b))
    }
  }
  let buf = StringBuilder(capacity=4600)
  buf.write_string("{\"visible\":")
  buf.write_string(if vm.visible { "true" } else { "false" })
  buf.write_string(",\"health\":")
  buf.write_string(vm.health.to_string())
  buf.write_string(",\"hunger\":")
  buf.write_string(vm.hunger.to_string())
  buf.write_string(",\"oxygen\":")
  buf.write_string(vm.oxygen.to_string())
  buf.write_string(",\"showOxygen\":")
  buf.write_string(if vm.show_oxygen { "true" } else { "false" })
  buf.write_string(",\"heartsHtml\":")
  write_json_str(buf, hearts_sb.to_string())
  buf.write_string(",\"hungerHtml\":")
  write_json_str(buf, hunger_sb.to_string())
  buf.write_string(",\"oxygenHtml\":")
  write_json_str(buf, oxygen_sb.to_string())
  buf.write_char('}')
  buf.to_string()
}

///|
/// UI-VM export 2: Lunar phase name + SVG disc (`0..7`).
#export_name("mc_ui_lunar_html")
pub fn mc_ui_lunar_html(phase : Int32, name_override : String) -> String {
  let vm = @ui_vm.compute_lunar_phase(phase, name_override~)
  let buf = StringBuilder(capacity=512)
  buf.write_string("{\"index\":")
  buf.write_string(vm.index.to_string())
  buf.write_string(",\"name\":")
  write_json_str(buf, vm.name)
  buf.write_string(",\"svg\":")
  write_json_str(buf, @ui_vm.lunar_phase_svg(vm.index))
  buf.write_char('}')
  buf.to_string()
}

///|
/// UI-VM export 3: Mining progress bar view-model JSON.
#export_name("mc_ui_mining_vm")
pub fn mc_ui_mining_vm(
  active : Bool,
  elapsed_ms : Int32,
  required_ms : Int32,
  break_stage : Int32,
) -> String {
  @ui_vm.compute_mining_bar(
    @ui_vm.MiningInput::new(active~, elapsed_ms~, required_ms~, break_stage~),
  ).to_json()
}

///|
/// UI-VM export 4: Full reactive UI view-model directly computed from live `EngineState`
/// via `src/ui_vm` (hotbar, inventory/2x2/3x3 crafting preview, furnace, chest, cursor, death).
#export_name("mc_ui_frame_vm")
pub fn mc_ui_frame_vm(
  active_screen : String,
  cx : Int32,
  cy : Int32,
  cz : Int32,
  dead : Bool,
  death_cause : String,
) -> String {
  let st = get_or_init_state()
  let slots : Array[@ui_vm.SlotInput?] = []
  for i in 0..<@survival.INVENTORY_SLOTS {
    slots.push(survival_slot_to_ui(st.inv.slots[i]))
  }
  let craft_grid : Array[@ui_vm.SlotInput?] = []
  for i in 0..<@survival.CRAFT_GRID_SLOTS {
    craft_grid.push(survival_slot_to_ui(st.inv.craft_grid[i]))
  }
  let screen = @ui_vm.ActiveScreen::from_name(active_screen)
  let craft_preview : @ui_vm.SlotInput? = match screen {
    Crafting =>
      if has_active_crafting_table(st) {
        survival_slot_to_ui(@survival.craft_preview(st.inv.craft_grid, 3))
      } else {
        None
      }
    Inventory =>
      survival_slot_to_ui(@survival.craft_preview(st.inv.craft_grid, 2))
    _ => None
  }
  let pos : @survival.BlockPos = { x: cx, y: cy, z: cz, }
  let furnace : @ui_vm.FurnaceInput? = match screen {
    Furnace => {
      let opt_f = if st.v3_mode_enabled {
        match st.v3_open_pos {
          Some(vpos) => st.v3_furnaces.get(vpos)
          None => None
        }
      } else {
        st.furnaces.furnaces.get(pos)
      }
      match opt_f {
        Some(furn) => {
          let state_name = match furn.state {
            Burning => "Burning"
            Idle => "Idle"
          }
          Some({
            pos_x: cx,
            pos_y: cy,
            pos_z: cz,
            input_slot: survival_slot_to_ui(furn.input),
            fuel_slot: survival_slot_to_ui(furn.fuel),
            output_slot: survival_slot_to_ui(furn.output),
            burn_left_ms: furn.burn_left_ms,
            burn_total_ms: furn.burn_total_ms,
            progress_ms: furn.progress_ms,
            smelt_total_ms: @ui_vm.DEFAULT_SMELT_TOTAL_MS,
            state_name,
          })
        }
        None => Some(@ui_vm.FurnaceInput::idle(pos_x=cx, pos_y=cy, pos_z=cz))
      }
    }
    _ => None
  }
  let chest : @ui_vm.ChestInput? = match screen {
    Chest => {
      let opt_c = if st.v3_mode_enabled {
        match st.v3_open_pos {
          Some(vpos) => st.v3_chests.get(vpos)
          None => None
        }
      } else {
        st.chests.chests.get(pos)
      }
      match opt_c {
        Some(c) => {
          let cslots : Array[@ui_vm.SlotInput?] = []
          for i in 0..<@survival.CHEST_SLOTS {
            cslots.push(survival_slot_to_ui(c.slots[i]))
          }
          Some({ pos_x: cx, pos_y: cy, pos_z: cz, slots: cslots, })
        }
        None => Some(@ui_vm.ChestInput::empty(pos_x=cx, pos_y=cy, pos_z=cz))
      }
    }
    _ => None
  }
  let input : @ui_vm.UiFrameInput = {
    vitals: @ui_vm.VitalsInput::new(
      health=st.vitals.health,
      hunger=st.vitals.hunger,
      oxygen=st.vitals.oxygen,
      eye_in_water=st.player.eye_in_water,
      is_creative=st.mode == Creative,
    ),
    lunar_phase: st.sky.lunar_phase,
    lunar_name_override: "",
    mining: @ui_vm.MiningInput::new(
      active=st.mining.active,
      elapsed_ms=st.mining.elapsed_ms,
      required_ms=st.mining.required_ms,
      break_stage=st.mining.stage,
    ),
    slots,
    selected_slot: normalize_slot(st.player.selected_slot),
    active_screen: screen,
    craft_grid,
    craft_preview,
    cursor: survival_slot_to_ui(st.inv.cursor),
    furnace,
    chest,
    dead,
    death_cause,
  }
  let patch = ui_vm_engine.val.update(input)
  browser_sync_recipe_journal(st, active_screen, cx, cy, cz)
  patch.vm.to_json()
}

///|
/// UI-VM export 5: Tool durability bar color (`#38E8C6` / `#FBBF24` / `#FF758F`).
#export_name("mc_ui_durability_color")
pub fn mc_ui_durability_color(ratio : Double) -> String {
  @ui_vm.durability_color(ratio)
}

///|
fn push_box_tris(
  out : Array[Float],
  x0 : Double,
  y0 : Double,
  z0 : Double,
  x1 : Double,
  y1 : Double,
  z1 : Double,
) -> Unit {
  let faces : Array[Array[(Double, Double, Double)]] = [
    [(x0, y1, z0), (x1, y1, z0), (x1, y1, z1), (x0, y1, z1)],
    [(x0, y0, z1), (x1, y0, z1), (x1, y0, z0), (x0, y0, z0)],
    [(x1, y0, z0), (x1, y1, z0), (x1, y1, z1), (x1, y0, z1)],
    [(x0, y0, z1), (x0, y1, z1), (x0, y1, z0), (x0, y0, z0)],
    [(x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)],
    [(x1, y0, z0), (x0, y0, z0), (x0, y1, z0), (x1, y1, z0)],
  ]
  for f in faces {
    for pt in [f[0], f[1], f[2], f[0], f[2], f[3]] {
      out.push(Float::from_double(pt.0))
      out.push(Float::from_double(pt.1))
      out.push(Float::from_double(pt.2))
    }
  }
}

///|
fn array_to_f32buf(arr : Array[Float]) -> Float32Buf {
  float32_buf_from_floats(arr)
}

///|
fn cube_face_specs() -> Array[
  (
    (Double, Double, Double),
    Double,
    Int32,
    Array[(Double, Double, Double, Double, Double)],
  ),
] {
  [
    (
      (0.0, 1.0, 0.0),
      1.0,
      0,
      [
        (-0.5, 0.5, -0.5, 0.0, 0.0),
        (0.5, 0.5, -0.5, 1.0, 0.0),
        (0.5, 0.5, 0.5, 1.0, 1.0),
        (-0.5, 0.5, 0.5, 0.0, 1.0),
      ],
    ),
    (
      (0.0, -1.0, 0.0),
      0.62,
      2,
      [
        (-0.5, -0.5, 0.5, 0.0, 0.0),
        (0.5, -0.5, 0.5, 1.0, 0.0),
        (0.5, -0.5, -0.5, 1.0, 1.0),
        (-0.5, -0.5, -0.5, 0.0, 1.0),
      ],
    ),
    (
      (1.0, 0.0, 0.0),
      0.86,
      1,
      [
        (0.5, 0.5, -0.5, 0.0, 0.0),
        (0.5, 0.5, 0.5, 1.0, 0.0),
        (0.5, -0.5, 0.5, 1.0, 1.0),
        (0.5, -0.5, -0.5, 0.0, 1.0),
      ],
    ),
    (
      (-1.0, 0.0, 0.0),
      0.78,
      1,
      [
        (-0.5, 0.5, 0.5, 0.0, 0.0),
        (-0.5, 0.5, -0.5, 1.0, 0.0),
        (-0.5, -0.5, -0.5, 1.0, 1.0),
        (-0.5, -0.5, 0.5, 0.0, 1.0),
      ],
    ),
    (
      (0.0, 0.0, 1.0),
      0.92,
      1,
      [
        (-0.5, 0.5, 0.5, 0.0, 0.0),
        (0.5, 0.5, 0.5, 1.0, 0.0),
        (0.5, -0.5, 0.5, 1.0, 1.0),
        (-0.5, -0.5, 0.5, 0.0, 1.0),
      ],
    ),
    (
      (0.0, 0.0, -1.0),
      0.74,
      1,
      [
        (0.5, 0.5, -0.5, 0.0, 0.0),
        (-0.5, 0.5, -0.5, 1.0, 0.0),
        (-0.5, -0.5, -0.5, 1.0, 1.0),
        (0.5, -0.5, -0.5, 0.0, 1.0),
      ],
    ),
  ]
}

///|
/// Static WebGL2 geometry generator in pure MoonBit:
/// `0`=unit cube normal, `1`=textured item cube, `2`=selection outer bars,
/// `3`=selection inner bars, `4`=highlight faces, `5`=crack decal (`arg=tile`),
/// `6`=viewmodel cube (`arg=block_id`).
#export_name("mc_static_mesh")
pub fn mc_static_mesh(kind : Int32, arg : Int32) -> Float32Buf {
  let out : Array[Float] = []
  match kind {
    0 =>
      for spec in cube_face_specs() {
        let (n, _, _, v) = spec
        for pt in [v[0], v[1], v[2], v[0], v[2], v[3]] {
          out.push(Float::from_double(pt.0))
          out.push(Float::from_double(pt.1))
          out.push(Float::from_double(pt.2))
          out.push(Float::from_double(n.0))
          out.push(Float::from_double(n.1))
          out.push(Float::from_double(n.2))
        }
      }
    1 =>
      for spec in cube_face_specs() {
        let (_, sh, _, v) = spec
        for pt in [v[0], v[1], v[2], v[0], v[2], v[3]] {
          out.push(Float::from_double(pt.0))
          out.push(Float::from_double(pt.1))
          out.push(Float::from_double(pt.2))
          out.push(Float::from_double(pt.3))
          out.push(Float::from_double(pt.4))
          out.push(Float::from_double(sh))
        }
      }
    2 | 3 => {
      let thick = if kind == 2 { 0.024 } else { 0.012 }
      let exp = if kind == 2 { 0.005 } else { 0.0065 }
      let lo = -exp
      let hi = 1.0 + exp
      let t = thick * 0.5
      for y in [lo, hi] {
        for z in [lo, hi] {
          push_box_tris(out, lo - t, y - t, z - t, hi + t, y + t, z + t)
        }
      }
      for x in [lo, hi] {
        for z in [lo, hi] {
          push_box_tris(out, x - t, lo - t, z - t, x + t, hi + t, z + t)
        }
      }
      for x in [lo, hi] {
        for y in [lo, hi] {
          push_box_tris(out, x - t, y - t, lo - t, x + t, y + t, hi + t)
        }
      }
    }
    4 => {
      let lo = -0.004
      let hi = 1.004
      let quads : Array[Array[(Double, Double, Double)]] = [
        [(hi, 0.0, 0.0), (hi, 1.0, 0.0), (hi, 1.0, 1.0), (hi, 0.0, 1.0)],
        [(lo, 0.0, 1.0), (lo, 1.0, 1.0), (lo, 1.0, 0.0), (lo, 0.0, 0.0)],
        [(0.0, hi, 0.0), (1.0, hi, 0.0), (1.0, hi, 1.0), (0.0, hi, 1.0)],
        [(0.0, lo, 1.0), (1.0, lo, 1.0), (1.0, lo, 0.0), (0.0, lo, 0.0)],
        [(0.0, 0.0, hi), (1.0, 0.0, hi), (1.0, 1.0, hi), (0.0, 1.0, hi)],
        [(1.0, 0.0, lo), (0.0, 0.0, lo), (0.0, 1.0, lo), (1.0, 1.0, lo)],
      ]
      for q in quads {
        for pt in [q[0], q[1], q[2], q[0], q[2], q[3]] {
          out.push(Float::from_double(pt.0))
          out.push(Float::from_double(pt.1))
          out.push(Float::from_double(pt.2))
        }
      }
    }
    5 => {
      let lo = -0.0025
      let hi = 1.0025
      let tid = Float::from_double(arg.to_double())
      let faces : Array[Array[(Double, Double, Double, Double, Double)]] = [
        [
          (lo, hi, hi, 0.0, 1.0),
          (hi, hi, hi, 1.0, 1.0),
          (hi, hi, lo, 1.0, 0.0),
          (lo, hi, lo, 0.0, 0.0),
        ],
        [
          (lo, lo, lo, 0.0, 0.0),
          (hi, lo, lo, 1.0, 0.0),
          (hi, lo, hi, 1.0, 1.0),
          (lo, lo, hi, 0.0, 1.0),
        ],
        [
          (hi, lo, hi, 0.0, 1.0),
          (hi, lo, lo, 1.0, 1.0),
          (hi, hi, lo, 1.0, 0.0),
          (hi, hi, hi, 0.0, 0.0),
        ],
        [
          (lo, lo, lo, 0.0, 1.0),
          (lo, lo, hi, 1.0, 1.0),
          (lo, hi, hi, 1.0, 0.0),
          (lo, hi, lo, 0.0, 0.0),
        ],
        [
          (lo, lo, hi, 0.0, 1.0),
          (hi, lo, hi, 1.0, 1.0),
          (hi, hi, hi, 1.0, 0.0),
          (lo, hi, hi, 0.0, 0.0),
        ],
        [
          (hi, lo, lo, 0.0, 1.0),
          (lo, lo, lo, 1.0, 1.0),
          (lo, hi, lo, 1.0, 0.0),
          (hi, hi, lo, 0.0, 0.0),
        ],
      ]
      for f in faces {
        for pt in [f[0], f[1], f[2], f[0], f[2], f[3]] {
          out.push(Float::from_double(pt.0))
          out.push(Float::from_double(pt.1))
          out.push(Float::from_double(pt.2))
          out.push(Float::from_double(pt.3))
          out.push(Float::from_double(pt.4))
          out.push(tid)
          out.push(1.0F)
          out.push(1.0F)
          out.push(0.0F)
          out.push(15.0F)
          out.push(15.0F)
        }
      }
    }
    6 => {
      let bid = if arg > 0 && arg <= 31 { arg } else { 1 }
      let fm = @atlas.block_face_meta(bid)
      let em = Float::from_double(fm.emissive)
      for spec in cube_face_specs() {
        let (_, sh, k, v) = spec
        let tile = Float::from_double(
          (if k == 0 { fm.top } else if k == 2 { fm.bottom } else { fm.side }).to_double(),
        )
        for pt in [v[0], v[1], v[2], v[0], v[2], v[3]] {
          out.push(Float::from_double(pt.0))
          out.push(Float::from_double(pt.1))
          out.push(Float::from_double(pt.2))
          out.push(Float::from_double(pt.3))
          out.push(Float::from_double(pt.4))
          out.push(tile)
          out.push(Float::from_double(sh))
          out.push(1.0F)
          out.push(em)
          out.push(4.0F)
          out.push(15.0F)
        }
      }
    }
    _ => ()
  }
  array_to_f32buf(out)
}

///|
let mob_pack_scratch : Array[Float] = Array(capacity=512)

///|
let item_pack_scratch : Array[Float] = Array(capacity=256)

///|
fn push_mob_part(
  mobs : Array[Float],
  mob_n : Int32,
  px : Double,
  py : Double,
  pz : Double,
  sx : Double,
  sy : Double,
  sz : Double,
  yaw : Double,
  r : Double,
  g : Double,
  b : Double,
  invuln : Bool,
  burning : Bool,
) -> Int32 {
  if mob_n >= 256 {
    return mob_n
  }
  let mut tr = r
  let mut tg = g
  let mut tb = b
  if invuln {
    tr = clamp_d(r * 0.45 + 0.72, 0.0, 1.0)
    tg = g * 0.25
    tb = b * 0.25
  } else if burning {
    tr = clamp_d(r * 0.6 + 0.55, 0.0, 1.0)
    tg = clamp_d(g * 0.5 + 0.28, 0.0, 1.0)
    tb = b * 0.2
  }
  mobs.push(Float::from_double(px))
  mobs.push(Float::from_double(py))
  mobs.push(Float::from_double(pz))
  mobs.push(Float::from_double(sx))
  mobs.push(Float::from_double(sy))
  mobs.push(Float::from_double(sz))
  mobs.push(Float::from_double(yaw))
  mobs.push(Float::from_double(tr))
  mobs.push(Float::from_double(tg))
  mobs.push(Float::from_double(tb))
  mobs.push(1.0F)
  mob_n + 1
}

///|
/// Packs active mobs and item drops into the buffers for their GPU meshes.
/// Read cube instances via `mc_entity_buf(0|1)` and gear via `mc_gear_instances(id)`.
#export_name("mc_pack_entities")
pub fn mc_pack_entities(time_sec : Double) -> Unit {
  let st = get_or_init_state()
  let ents = st.entities
  let mobs = mob_pack_scratch
  let items = item_pack_scratch
  mobs.clear()
  items.clear()
  let mut mob_n = 0
  let mut item_n = pack_item_models(
    ents.items,
    ents.item_count,
    time_sec,
    items,
  )
  if ents.mob_count > 0 {
    for i in 0..<@entities.MAX_MOBS {
      match ents.mobs[i] {
        None => ()
        Some(m) => {
          let kind = m.kind.to_int()
          let x = m.x
          let y = m.y
          let z = m.z
          let yaw = m.yaw
          let anim = m.anim
          let invuln = m.invuln_ms > 0
          let burning = m.burning
          if kind == 0 {
            let hover = @math.sin(time_sec * 4.0 + anim) * 0.14
            mob_n = push_mob_part(
              mobs, mob_n, x, y + 0.65 + hover, z, 0.42, 0.42, 0.42, yaw, 0.32, 0.94,
              0.86, invuln, burning,
            )
            mob_n = push_mob_part(
              mobs, mob_n, x, y + 0.72 + hover, z, 0.78, 0.14, 0.16, yaw, 0.84, 0.96,
              1.0, invuln, burning,
            )
          } else if kind == 1 {
            let sy = @math.sin(yaw)
            let cy = @math.cos(yaw)
            mob_n = push_mob_part(
              mobs, mob_n, x, y + 0.58, z, 0.72, 0.62, 1.05, yaw, 0.82, 0.95, 0.92,
              invuln, burning,
            )
            mob_n = push_mob_part(
              mobs, mob_n, x + sy * 0.56, y + 0.82, z + cy * 0.56, 0.42, 0.42, 0.44,
              yaw, 0.66, 0.76, 0.84, invuln, burning,
            )
          } else if kind == 2 {
            let s = if m.is_small { 0.46 } else { 0.82 }
            let sq = 1.0 + @math.sin(time_sec * 6.0 + anim) * 0.08
            let inv_sq = s / sq
            let h_sq = s * sq
            mob_n = push_mob_part(
              mobs, mob_n, x, y + h_sq * 0.5, z, inv_sq, h_sq, inv_sq, yaw, 0.46,
              0.24, 0.76, invuln, burning,
            )
          } else if kind == 3 {
            let sy = @math.sin(yaw)
            let cy = @math.cos(yaw)
            mob_n = push_mob_part(
              mobs, mob_n, x, y + 0.92, z, 0.58, 1.38, 0.42, yaw, 0.14, 0.12, 0.24,
              invuln, burning,
            )
            mob_n = push_mob_part(
              mobs, mob_n, x, y + 1.82, z, 0.48, 0.46, 0.48, yaw, 0.20, 0.16, 0.34,
              invuln, burning,
            )
            mob_n = push_mob_part(
              mobs, mob_n, x + sy * 0.22, y + 1.84, z + cy * 0.22, 0.34, 0.10, 0.08,
              yaw, 0.98, 0.36, 0.54, invuln, burning,
            )
          }
        }
      }
    }
  }
  if ents.falling_count > 0 {
    for i in 0..<@entities.MAX_FALLING_BLOCKS {
      match ents.falling[i] {
        None => ()
        Some(fb) =>
          if item_n < 384 {
            let tile = if fb.block_id == @world.BLOCK_STARLIGHT_SAND {
              38
            } else {
              4
            }
            item_n = item_n + 1
            items.push(Float::from_double(fb.x.to_double() + 1.0))
            items.push(Float::from_double(fb.y.to_double() + 0.5))
            items.push(Float::from_double(fb.z.to_double() + 1.0))
            items.push(1.0F)
            items.push(0.0F)
            items.push(Float::from_double(tile.to_double()))
          }
      }
    }
  }
  last_mob_inst_len.val = float32_buf_copy_floats_into(mob_inst_static, mobs)
  last_item_inst_len.val = float32_buf_copy_floats_into(item_inst_static, items)
}

///|
let mob_inst_static : Float32Buf = float32_buf_alloc_static(6144)

///|
let item_inst_static : Float32Buf = float32_buf_alloc_static(2304)

///|
let last_mob_inst_len : Ref[Int32] = { val: 0 }

///|
let last_item_inst_len : Ref[Int32] = { val: 0 }

///|
/// Zero-alloc fixed-capacity GPU instance buffer from last `mc_pack_entities`: `0`=mobs, `1`=items.
#export_name("mc_entity_buf_static")
pub fn mc_entity_buf_static(kind : Int32) -> Float32Buf {
  if kind == 0 {
    mob_inst_static
  } else {
    item_inst_static
  }
}

///|
/// Active float count written into `mc_entity_buf_static(kind)`.
#export_name("mc_entity_buf_len")
pub fn mc_entity_buf_len(kind : Int32) -> Int32 {
  if kind == 0 {
    last_mob_inst_len.val
  } else {
    last_item_inst_len.val
  }
}

///|
/// Returns packed GPU instance buffer from last `mc_pack_entities`: `0`=mobs, `1`=items.
#export_name("mc_entity_buf")
pub fn mc_entity_buf(kind : Int32) -> Float32Buf {
  let (src, n) = if kind == 0 {
    (mob_inst_static, last_mob_inst_len.val)
  } else {
    (item_inst_static, last_item_inst_len.val)
  }
  if n <= 0 {
    return float32_buf_empty()
  }
  let arr : Array[Float] = Array(capacity=n)
  for i in 0..<n {
    arr.push(src.get(i))
  }
  float32_buf_copy_floats_pooled(
    if kind == 0 { mob_inst_pool } else { item_inst_pool },
    arr,
  )
}

///|
/// Sets live configurable day length in seconds (`120..=7200`, `SC3-C-010`, `SC3-C-016`).
/// Rejects invalid values without mutating the current day length.
#export_name("mc_set_day_length")
pub fn mc_set_day_length(seconds : Int32) -> String {
  let st = get_or_init_state()
  let buf = StringBuilder(capacity=160)
  match st.sky.set_day_length(seconds) {
    Ok(_) => {
      st.last_day_length_error = ""
      buf.write_string("{\"ok\":true,\"dayLengthS\":")
      write_int(buf, st.sky.day_length_s)
      buf.write_string(",\"error\":\"\"}")
    }
    Err(err) => {
      st.last_day_length_error = err
      buf.write_string("{\"ok\":false,\"dayLengthS\":")
      write_int(buf, st.sky.day_length_s)
      buf.write_string(",\"error\":")
      write_json_str(buf, err)
      buf.write_char('}')
    }
  }
  buf.to_string()
}

///|
/// Alias for `mc_set_day_length` under the `mc_v3_*` live bridge namespace.
#export_name("mc_v3_set_day_length")
pub fn mc_v3_set_day_length(seconds : Int32) -> String {
  mc_set_day_length(seconds)
}

///|
fn update_v3_chunk_portals(
  st : EngineState,
  skey : StreamChunkKey,
  chunk : @world.ChunkData,
) -> Unit {
  for sy in 0..<8 {
    let sub = chunk.subchunk(sy)
    let mask = @render_math.portal_mask_from_voxels(fn(x, y, z) {
      let (bid, _) = sub.get(x, y, z)
      bid.to_int() != @world.BLOCK_AIR
    })
    st.v3_portals.set_portal(
      { cx: skey.cx, cy: sy, cz: skey.cz },
      Known(mask),
      meshed=true,
    )
  }
}

///|
fn compute_shrine_pillar_info(w : @world.World) -> (Int32, Double) {
  // Real Moonstone Shrine pillar coordinates from worldgen.mbt:105-152:
  // center (56, 67), pillar offsets (-3,-3), (3,-3), (-3,3), (3,3) -> (53,64), (59,64), (53,70), (59,70)
  let coords : FixedArray[(Int32, Int32)] = [
    (53, 64),
    (59, 64),
    (53, 70),
    (59, 70),
  ]
  let mut mask = 0
  let mut beacon_y = 20.0
  let mut found_y = false
  for i in 0..<4 {
    let (px, pz) = coords[i]
    let mut intact = false
    for py in 8..<48 {
      if w.get_block(px, py, pz) == @world.BLOCK_LANTERN {
        intact = true
        if !found_y {
          beacon_y = py.to_double() + 0.5
          found_y = true
        }
        break
      }
    }
    if intact {
      mask = mask | (1 << i)
    }
  }
  (mask, beacon_y)
}

///|
fn prune_v3_chunk_cache(st : EngineState) -> Unit {
  let res_cap = st.v3_streamer.resident_count() + 64
  let cap = if res_cap > 352 { res_cap } else { 352 }
  if st.v3_world_chunks.length() <= cap {
    return
  }
  let drop : Array[StreamChunkKey] = []
  for skey, _ in st.v3_world_chunks {
    if !st.v3_streamer.is_resident(skey) && !st.v3_streamer.is_loaded(skey) {
      drop.push(skey)
    }
  }
  for skey in drop {
    st.v3_world_chunks.remove(skey)
    for sy in 0..<8 {
      let pkey : @render_math.SubchunkKey = { cx: skey.cx, cy: sy, cz: skey.cz }
      st.v3_portals.states.remove(pkey)
      st.v3_portals.meshed.remove(pkey)
    }
  }
}

///|
fn replay_v3_edit_overlay(
  st : EngineState,
  skey : StreamChunkKey,
  chunk : @world.ChunkData,
) -> Unit {
  match st.v3_edit_overlay.get(skey) {
    None => ()
    Some(edits) =>
      for local_idx, packed in edits {
        let by = (local_idx >> 8) & 0x7F
        let lz = (local_idx >> 4) & 0xF
        let lx = local_idx & 0xF
        let bid = (packed & 0xFF).to_byte()
        let meta = ((packed >> 8) & 0xFF).to_byte()
        chunk.subchunk(by >> 4).set(lx, by & 15, lz, bid, meta)
      }
  }
}

///|
fn ensure_v3_chunk_loaded(
  st : EngineState,
  cx : Int32,
  cz : Int32,
) -> @world.ChunkData {
  let skey : StreamChunkKey = { cx, cz }
  match st.v3_world_chunks.get(skey) {
    Some(existing) => existing
    None => {
      let _ = record_render_thread_gen()
      let generated = @world.generate_chunk(
        @world.GenParams::default(st.world.seed),
        @world.ChunkKey::new(cx, cz),
      )
      replay_v3_edit_overlay(st, skey, generated)
      st.v3_world_chunks[skey] = generated
      update_v3_chunk_portals(st, skey, generated)
      prune_v3_chunk_cache(st)
      generated
    }
  }
}

///|
fn parse_int64_decimal(s : String) -> Int64? {
  let len = s.length()
  if len == 0 {
    return None
  }
  let mut idx = 0
  let mut neg = false
  if s[0] == '-' {
    neg = true
    idx = 1
    if len == 1 {
      return None
    }
  }
  let mut acc = 0L
  while idx < len {
    let c = s[idx].to_int()
    if c < 48 || c > 57 {
      return None
    }
    acc = acc * 10L + (c - 48).to_int64()
    idx = idx + 1
  }
  Some(if neg { -acc } else { acc })
}

///|
fn decode_sc3c_canonical_chunk(
  cx : Int32,
  cz : Int32,
  bytes : Bytes,
) -> Result[@world.ChunkData, String] {
  let expected_len = 12 + @world.CHUNK_VOXEL_COUNT * 2
  if bytes.length() != expected_len {
    return Err("invalid SC3C canonical chunk length")
  }
  if bytes[0] != b'S' ||
    bytes[1] != b'C' ||
    bytes[2] != b'3' ||
    bytes[3] != b'C' {
    return Err("invalid SC3C canonical chunk magic")
  }
  let hdr_cx = (
      (bytes[4].to_uint() << 24) |
      (bytes[5].to_uint() << 16) |
      (bytes[6].to_uint() << 8) |
      bytes[7].to_uint()
    ).reinterpret_as_int()
  let hdr_cz = (
      (bytes[8].to_uint() << 24) |
      (bytes[9].to_uint() << 16) |
      (bytes[10].to_uint() << 8) |
      bytes[11].to_uint()
    ).reinterpret_as_int()
  if hdr_cx != cx || hdr_cz != cz {
    return Err("SC3C canonical chunk coordinate mismatch")
  }
  let chunk = @world.ChunkData::empty(@world.ChunkKey::new(cx, cz))
  let mut pos = 12
  for y in 0..<@world.CHUNK_H {
    let sy = y >> 4
    let ly = y & 15
    let sub = chunk.subchunk(sy)
    for lz in 0..<@world.CHUNK_D {
      for lx in 0..<@world.CHUNK_W {
        let id = bytes[pos]
        let meta = bytes[pos + 1]
        if id != b'\x00' || meta != b'\x00' {
          sub.set(lx, ly, lz, id, meta)
        }
        pos = pos + 2
      }
    }
  }
  Ok(chunk)
}

///|
fn decode_sc3c_worker_chunk(
  cx : Int32,
  cz : Int32,
  residency : Int64,
  bytes : Bytes,
) -> Result[@world.ChunkData, String] {
  if !gen_chunk_payload_valid(bytes, cx, cz, residency) {
    return Err("invalid SC3C worker chunk header or residency mismatch")
  }
  let chunk = @world.ChunkData::empty(@world.ChunkKey::new(cx, cz))
  let mut pos = 28
  for y in 0..<@world.CHUNK_H {
    let sy = y >> 4
    let ly = y & 15
    let sub = chunk.subchunk(sy)
    for lz in 0..<@world.CHUNK_D {
      for lx in 0..<@world.CHUNK_W {
        let id = bytes[pos]
        let meta = bytes[pos + 1]
        if id != b'\x00' || meta != b'\x00' {
          sub.set(lx, ly, lz, id, meta)
        }
        pos = pos + 2
      }
    }
  }
  Ok(chunk)
}

///|
fn v3_block_at(
  st : EngineState,
  bx : Int64,
  by : Int32,
  bz : Int64,
) -> Int32? {
  if by < 0 || by >= @world.CHUNK_H {
    return None
  }
  let cx = @world.floor_div_16(bx).to_int()
  let cz = @world.floor_div_16(bz).to_int()
  match st.v3_world_chunks.get({ cx, cz }) {
    None => None
    Some(chunk) => {
      let lx = @world.floor_mod_16(bx)
      let lz = @world.floor_mod_16(bz)
      let (bid, _) = chunk.subchunk(by >> 4).get(lx, by & 15, lz)
      Some(bid.to_int())
    }
  }
}

///|
priv struct V3RayHit {
  hit : Bool
  bx : Int64
  by : Int32
  bz : Int64
  px : Int64
  py : Int32
  pz : Int64
  block_id : Int32
  dist : Double
}

///|
/// Block-light emission level (`0..15`) for v3 3D BFS torchlight propagation.
fn v3_block_emission(bid : Int32) -> Int {
  if bid == @world.BLOCK_LANTERN {
    15
  } else if bid == @world.BLOCK_TORCH {
    14
  } else if bid == @world.BLOCK_TEARS_CRYSTAL {
    12
  } else if bid == @world.BLOCK_MOONFLOWER {
    8
  } else if bid == @world.BLOCK_STARROOT || bid == @world.BLOCK_MOONSTEEL_ORE {
    6
  } else if @world.block_is_emissive(bid) {
    13
  } else {
    0
  }
}

///|
/// Per-voxel attenuation step (`1` for air/cross-quad/glass/leaves/door, `2` for water, `0` opaque).
fn v3_block_light_step(bid : Int32) -> Int {
  if bid == @world.BLOCK_AIR ||
    @world.block_is_cross_quad(bid) ||
    bid == @world.BLOCK_GLASS ||
    bid == @world.BLOCK_LEAVES ||
    bid == @world.BLOCK_SILVERPINE_LEAVES ||
    bid == @world.BLOCK_DOOR {
    1
  } else if bid == @world.BLOCK_WATER {
    2
  } else {
    0
  }
}

///|
/// Reusable flat scratch buffers for zero-alloc 3D 6-neighbor block-light BFS
/// (`32 * 32 * 28 = 28,672` cells covering `dx,dz in -8..23`, `dy in -6..21`).
let v3_bfs_blocks : FixedArray[Byte] = FixedArray::make(28672, b'\x00')

///|
let v3_bfs_light : FixedArray[Byte] = FixedArray::make(28672, b'\x00')

///|
let v3_bfs_queue : FixedArray[Int] = FixedArray::make(65536, 0)

///|
fn mark_v3_neighbor_chunks_dirty(
  st : EngineState,
  cx : Int32,
  cz : Int32,
  lx : Int32,
  lz : Int32,
  margin : Int32,
) -> Unit {
  let dx_lo = if lx < margin { -1 } else { 0 }
  let dx_hi = if lx >= 16 - margin { 1 } else { 0 }
  let dz_lo = if lz < margin { -1 } else { 0 }
  let dz_hi = if lz >= 16 - margin { 1 } else { 0 }
  for ddz = dz_lo; ddz <= dz_hi; ddz = ddz + 1 {
    for ddx = dx_lo; ddx <= dx_hi; ddx = ddx + 1 {
      if ddx != 0 || ddz != 0 {
        let nkey : StreamChunkKey = { cx: cx + ddx, cz: cz + ddz }
        if st.v3_world_chunks.contains(nkey) {
          mark_v3_chunk_dirty_unique(st, nkey)
        }
      }
    }
  }
}

///|
fn v3_set_block_at(
  st : EngineState,
  bx : Int64,
  by : Int32,
  bz : Int64,
  bid : Int32,
  meta : Int32,
) -> Bool {
  if by < 0 || by >= @world.CHUNK_H {
    return false
  }
  let cx = @world.floor_div_16(bx).to_int()
  let cz = @world.floor_div_16(bz).to_int()
  let skey : StreamChunkKey = { cx, cz }
  match st.v3_world_chunks.get(skey) {
    None => false
    Some(chunk) => {
      let lx = @world.floor_mod_16(bx)
      let lz = @world.floor_mod_16(bz)
      let (old_b, _) = chunk.subchunk(by >> 4).get(lx, by & 15, lz)
      let old_bid = old_b.to_int()
      let mut emissive_changed = v3_block_emission(old_bid) > 0 ||
        v3_block_emission(bid) > 0
      chunk.subchunk(by >> 4).set(lx, by & 15, lz, bid.to_byte(), meta.to_byte())
      let local_idx = (by << 8) | (lz << 4) | lx
      let packed = (bid & 0xFF) | ((meta & 0xFF) << 8)
      let edits = match st.v3_edit_overlay.get(skey) {
        Some(existing) => existing
        None => {
          let fresh : Map[Int32, Int32] = Map([])
          st.v3_edit_overlay[skey] = fresh
          fresh
        }
      }
      edits[local_idx] = packed
      // Detach cross-quad flora/torch above when its supporting block is cleared to Air (`#464`).
      if bid == @world.BLOCK_AIR && by + 1 < @world.CHUNK_H {
        let ay = by + 1
        let (above_b, _) = chunk.subchunk(ay >> 4).get(lx, ay & 15, lz)
        let above_bid = above_b.to_int()
        if @world.block_is_cross_quad(above_bid) {
          if v3_block_emission(above_bid) > 0 {
            emissive_changed = true
          }
          chunk.subchunk(ay >> 4).set(lx, ay & 15, lz, b'\x00', b'\x00')
          edits[(ay << 8) | (lz << 4) | lx] = 0
        }
      }
      update_v3_chunk_portals(st, skey, chunk)
      mark_v3_chunk_dirty_unique(st, skey)
      // Spill block-light changes smoothly across chunk borders (`margin=12` for emissives, `1` for borders).
      mark_v3_neighbor_chunks_dirty(
        st,
        cx,
        cz,
        lx,
        lz,
        if emissive_changed { 12 } else { 1 },
      )
      st.voxel_dirty_gen = st.voxel_dirty_gen + 1
      true
    }
  }
}

///|
/// 3D DDA voxel raycast over loaded `st.v3_world_chunks` preserving full 64-bit `Int64` X/Z (`RC8`).
fn raycast_v3_world_i64(
  st : EngineState,
  ox : Double,
  oy : Double,
  oz : Double,
  dx : Double,
  dy : Double,
  dz : Double,
  max_dist : Double,
) -> V3RayHit {
  let no_hit : V3RayHit = {
    hit: false,
    bx: 0L,
    by: 0,
    bz: 0L,
    px: 0L,
    py: 0,
    pz: 0L,
    block_id: 0,
    dist: max_dist,
  }
  let mut bx = @math.floor(ox).to_int64()
  let mut by = @math.floor(oy).to_int()
  let mut bz = @math.floor(oz).to_int64()
  // Origin chunk must be cached in st.v3_world_chunks before raycast can hit anything (RC9)
  let origin_ck : StreamChunkKey = {
    cx: @world.floor_div_16(bx).to_int(),
    cz: @world.floor_div_16(bz).to_int(),
  }
  if !st.v3_world_chunks.contains(origin_ck) {
    return no_hit
  }
  let mut px = bx
  let mut py = by
  let mut pz = bz
  let step_x : Int64 = if dx > 0.0 { 1L } else if dx < 0.0 { -1L } else { 0L }
  let step_y : Int32 = if dy > 0.0 { 1 } else if dy < 0.0 { -1 } else { 0 }
  let step_z : Int64 = if dz > 0.0 { 1L } else if dz < 0.0 { -1L } else { 0L }
  let big = 1.0e30
  let t_delta_x = if dx.abs() > 1.0e-12 { (1.0 / dx).abs() } else { big }
  let t_delta_y = if dy.abs() > 1.0e-12 { (1.0 / dy).abs() } else { big }
  let t_delta_z = if dz.abs() > 1.0e-12 { (1.0 / dz).abs() } else { big }
  let mut t_max_x = if dx > 1.0e-12 {
    (bx.to_double() + 1.0 - ox) / dx
  } else if dx < -1.0e-12 {
    (ox - bx.to_double()) / -dx
  } else {
    big
  }
  let mut t_max_y = if dy > 1.0e-12 {
    (by.to_double() + 1.0 - oy) / dy
  } else if dy < -1.0e-12 {
    (oy - by.to_double()) / -dy
  } else {
    big
  }
  let mut t_max_z = if dz > 1.0e-12 {
    (bz.to_double() + 1.0 - oz) / dz
  } else if dz < -1.0e-12 {
    (oz - bz.to_double()) / -dz
  } else {
    big
  }
  let mut t = 0.0
  for _ in 0..<128 {
    if t > max_dist {
      break
    }
    match v3_block_at(st, bx, by, bz) {
      Some(blk) =>
        if blk != @world.BLOCK_AIR && blk != @world.BLOCK_WATER {
          return {
            hit: true,
            bx,
            by,
            bz,
            px,
            py,
            pz,
            block_id: blk,
            dist: t,
          }
        }
      None => {
        let step_ck : StreamChunkKey = {
          cx: @world.floor_div_16(bx).to_int(),
          cz: @world.floor_div_16(bz).to_int(),
        }
        if !st.v3_world_chunks.contains(step_ck) {
          break
        }
      }
    }
    px = bx
    py = by
    pz = bz
    if t_max_x < t_max_y {
      if t_max_x < t_max_z {
        bx = bx + step_x
        t = t_max_x
        t_max_x = t_max_x + t_delta_x
      } else {
        bz = bz + step_z
        t = t_max_z
        t_max_z = t_max_z + t_delta_z
      }
    } else if t_max_y < t_max_z {
      by = by + step_y
      t = t_max_y
      t_max_y = t_max_y + t_delta_y
    } else {
      bz = bz + step_z
      t = t_max_z
      t_max_z = t_max_z + t_delta_z
    }
  }
  no_hit
}

///|
fn v3_hit_to_ray_hit(vh : V3RayHit) -> @physics.RayHit {
  {
    hit: vh.hit,
    bx: vh.bx.to_int(),
    by: vh.by,
    bz: vh.bz.to_int(),
    px: vh.px.to_int(),
    py: vh.py,
    pz: vh.pz.to_int(),
    block_id: vh.block_id,
    dist: vh.dist,
  }
}

///|
/// Active-world raycast: in v3 mode strictly queries loaded v3 chunks (returning NO-HIT
/// when the chunk is not yet loaded — NEVER falling back to legacy v2 voxels!).
fn raycast_active_world_v3(
  st : EngineState,
  max_dist : Double,
) -> (V3RayHit, @physics.RayHit) {
  let p = st.player
  if st.v3_mode_enabled {
    let eye_y = p.y + EYE_HEIGHT
    let (dx, dy, dz) = look_dir(p.yaw, p.pitch)
    let vh = raycast_v3_world_i64(st, p.x, eye_y, p.z, dx, dy, dz, max_dist)
    return (vh, v3_hit_to_ray_hit(vh))
  }
  let r = @physics.raycast_player(st.world, p, max_dist)
  let vh : V3RayHit = {
    hit: r.hit,
    bx: r.bx.to_int64(),
    by: r.by,
    bz: r.bz.to_int64(),
    px: r.px.to_int64(),
    py: r.py,
    pz: r.pz.to_int64(),
    block_id: r.block_id,
    dist: r.dist,
  }
  (vh, r)
}

///|
fn raycast_active_world(st : EngineState, max_dist : Double) -> @physics.RayHit {
  let (_, r) = raycast_active_world_v3(st, max_dist)
  r
}

///|
/// Single-pass swept v3 dropped item gravity, floor collision & pickup directly against
/// loaded v3 voxels (legacy entity step runs with `skip_items=true` in v3 mode, so legacy
/// v2 blocks never touch item positions or steal pickup; drops over unloaded v3 chunks
/// gently suspend until the chunk finishes streaming).
///|
fn v3_mob_cruise_speed(kind : @entities.MobKind) -> Double {
  match kind {
    @entities.MobKind::MoonWisp => 1.35
    @entities.MobKind::GlowSheep => 1.15
    @entities.MobKind::UmbraSlime => 1.45
    @entities.MobKind::ShadowStalker => 2.15
  }
}

///|
fn resolve_v3_mobs_grounding(st : EngineState, dt : Double) -> Unit {
  let step_dt = clamp_d(dt, 0.0, MAX_DT)
  for slot_idx = 0; slot_idx < st.entities.mobs.length(); slot_idx = slot_idx + 1 {
    match st.entities.mobs[slot_idx] {
      None => ()
      Some(m) => {
        let ck = chunk_key_from_world_pos(m.x, m.z)
        if st.v3_world_chunks.contains(ck) {
          let cur_bx = @math.floor(m.x).to_int64()
          let cur_bz = @math.floor(m.z).to_int64()
          let gy_cur = v3_ground_height_at(st, cur_bx, cur_bz)
          let cruise = v3_mob_cruise_speed(m.kind)
          let h_spd_sq = m.vx * m.vx + m.vz * m.vz
          if h_spd_sq < 0.09 {
            // Re-energize patrol heading when legacy v2 AABB stone stalled horizontal velocity
            let steer_yaw = m.yaw +
              0.42 * @math.sin(m.anim * 0.7 + slot_idx.to_double() * 1.7)
            m.vx = @math.sin(steer_yaw) * cruise
            m.vz = @math.cos(steer_yaw) * cruise
            m.yaw = wrap_yaw_rad(steer_yaw)
          }
          let mut gy_final = gy_cur
          if step_dt > 0.0 {
            // Gentle natural heading drift so creatures roam smoothly instead of straight-line pacing
            let drift = 0.28 *
              @math.sin(m.anim * 0.65 + slot_idx.to_double() * 2.1) *
              step_dt
            let cur_spd = clamp_d((m.vx * m.vx + m.vz * m.vz).sqrt(), cruise * 0.65, cruise * 1.6)
            let desired_yaw = wrap_yaw_rad(@math.atan2(m.vx, m.vz) + drift)
            m.vx = @math.sin(desired_yaw) * cur_spd
            m.vz = @math.cos(desired_yaw) * cur_spd
            m.yaw = desired_yaw
            let nx = m.x + m.vx * step_dt
            let nz = m.z + m.vz * step_dt
            let nck = chunk_key_from_world_pos(nx, nz)
            let hostile_blocked = m.kind.is_hostile() &&
              @entities.is_in_shrine_sanctuary(nx, nz)
            let mut moved = false
            if !hostile_blocked && st.v3_world_chunks.contains(nck) {
              let nbx = @math.floor(nx).to_int64()
              let nbz = @math.floor(nz).to_int64()
              let gy_next = v3_ground_height_at(st, nbx, nbz)
              if gy_next > 0.0 {
                let top_by = gy_next.to_int()
                let in_water = match v3_block_at(st, nbx, top_by, nbz) {
                  Some(b) => b == @world.BLOCK_WATER
                  None => false
                }
                let slope_ok = m.kind == @entities.MobKind::MoonWisp ||
                  gy_cur <= 0.0 ||
                  (gy_next - gy_cur).abs() <= 1.25
                if slope_ok && (!in_water || m.kind == @entities.MobKind::MoonWisp) {
                  m.x = nx
                  m.z = nz
                  gy_final = gy_next
                  moved = true
                }
              }
            }
            if !moved {
              let turn_yaw = wrap_yaw_rad(m.yaw + 1.15)
              m.yaw = turn_yaw
              m.vx = @math.sin(turn_yaw) * cruise
              m.vz = @math.cos(turn_yaw) * cruise
            }
          }
          if gy_final > 0.0 {
            match m.kind {
              @entities.MobKind::MoonWisp => {
                // Keep flying MoonWisp hovered smoothly 1.25..2.05m above v3 ground
                let bob = 1.65 +
                  0.22 * @math.sin(m.anim * 2.1 + slot_idx.to_double() * 1.3)
                m.y = gy_final + bob
                m.vy = 0.0
              }
              _ => {
                // Keep all non-flying creatures strictly grounded on live v3 terrain
                m.y = gy_final
                m.vy = 0.0
              }
            }
          }
        }
      }
    }
  }
}

///|
let v3_mob_pack_buf : Float32Buf = float32_buf_alloc_static(64 * 8)

///|
/// Zero-alloc static mob telemetry packer (`#464`): writes 8 floats per living mob
/// (`[x, y, z, yaw, speed, hurt_01, kind_id, anim_phase]`) into `v3_mob_pack_buf`
/// and returns the total float count (`mobs * 8`).
#export_name("mc_v3_pack_mobs")
pub fn mc_v3_pack_mobs(time_sec : Double) -> Int32 {
  let st = get_or_init_state()
  let t = safe_finite(time_sec)
  let mut count = 0
  for slot_idx = 0; slot_idx < st.entities.mobs.length(); slot_idx = slot_idx + 1 {
    if count >= 64 {
      break
    }
    match st.entities.mobs[slot_idx] {
      None => ()
      Some(m) => {
        if st.v3_mode_enabled {
          let ck = chunk_key_from_world_pos(m.x, m.z)
          if !st.v3_world_chunks.contains(ck) {
            continue
          }
        }
        let base = count * 8
        let spd = (m.vx * m.vx + m.vz * m.vz).sqrt()
        let hurt = if m.invuln_ms > 0 {
          clamp_d(m.invuln_ms.to_double() / 500.0, 0.0, 1.0)
        } else {
          0.0
        }
        let phase = m.anim * 3.8 + t * 0.5 + slot_idx.to_double() * 1.13
        float32_buf_set_double(v3_mob_pack_buf, base, m.x)
        float32_buf_set_double(v3_mob_pack_buf, base + 1, m.y)
        float32_buf_set_double(v3_mob_pack_buf, base + 2, m.z)
        float32_buf_set_double(v3_mob_pack_buf, base + 3, m.yaw)
        float32_buf_set_double(v3_mob_pack_buf, base + 4, spd)
        float32_buf_set_double(v3_mob_pack_buf, base + 5, hurt)
        float32_buf_set_double(v3_mob_pack_buf, base + 6, m.kind.to_int().to_double())
        float32_buf_set_double(v3_mob_pack_buf, base + 7, phase)
        count = count + 1
      }
    }
  }
  count * 8
}

///|
/// Returns the pre-allocated static `Float32Buf` populated by `mc_v3_pack_mobs` (0 allocs).
#export_name("mc_v3_mob_buf")
pub fn mc_v3_mob_buf() -> Float32Buf {
  v3_mob_pack_buf
}

///|
fn resolve_v3_dropped_items(st : EngineState, dt : Double) -> Unit {
  let p = st.player
  let ents = st.entities
  let step_dt = clamp_d(dt, 0.0, MAX_DT)
  for i in 0..<ents.items.length() {
    match ents.items[i] {
      None => ()
      Some(it) => {
        let ck = chunk_key_from_world_pos(it.x, it.z)
        if !st.v3_world_chunks.contains(ck) {
          // Gently suspend drop until its v3 chunk finishes streaming
          it.vx = 0.0
          it.vy = 0.0
          it.vz = 0.0
        } else {
          it.vy = clamp_d(it.vy - 18.0 * step_dt, -24.0, 20.0)
          let nx = it.x + it.vx * step_dt
          let nz = it.z + it.vz * step_dt
          let cur_by = @math.floor(it.y).to_int()
          let nbx = @math.floor(nx).to_int64()
          let nbz = @math.floor(nz).to_int64()
          if !v3_is_solid_at(st, nbx, cur_by, nbz) {
            it.x = nx
            it.z = nz
          } else {
            it.vx = 0.0
            it.vz = 0.0
          }
          let bx = @math.floor(it.x).to_int64()
          let bz = @math.floor(it.z).to_int64()
          let start_by = @math.floor(it.y).to_int()
          let ny = it.y + it.vy * step_dt
          let nby = @math.floor(ny).to_int()
          if it.vy <= 0.0 {
            let mut landed = false
            let mut cy = start_by
            while cy >= nby {
              if v3_is_solid_at(st, bx, cy, bz) {
                it.y = (cy + 1).to_double()
                it.vy = 0.0
                it.vx = it.vx * 0.6
                it.vz = it.vz * 0.6
                landed = true
                break
              }
              cy = cy - 1
            }
            if !landed {
              it.y = ny
            }
          } else if v3_is_solid_at(st, bx, nby, bz) {
            let mut probe = nby + 1
            while probe < @world.CHUNK_H - 1 &&
              v3_is_solid_at(st, bx, probe, bz) {
              probe = probe + 1
            }
            it.y = probe.to_double()
            it.vy = 0.0
          } else {
            it.y = ny
          }
        }
        if !st.vitals.dead && it.pickup_delay_ms <= 0 {
          let dx = it.x - p.x
          let dy = it.y - (p.y + 0.6)
          let dz = it.z - p.z
          if dx * dx + dy * dy + dz * dz <= 3.24 {
            let rem = st.inv.add_item(
              it.item,
              it.count,
              durability=it.durability,
            )
            if rem < it.count {
              st.push_audio("item_pickup", p.x, p.y + 0.6, p.z)
              if rem <= 0 {
                ents.items[i] = None
                if ents.item_count > 0 {
                  ents.item_count = ents.item_count - 1
                }
              } else {
                it.count = rem
              }
            }
          }
        }
      }
    }
  }
}

///|
fn v2_player_aabb_collides(w : @world.World, p : @physics.Player) -> Bool {
  let half_w = 0.30
  let min_bx = @math.floor(p.x - half_w).to_int()
  let max_bx = @math.floor(p.x + half_w).to_int()
  let min_bz = @math.floor(p.z - half_w).to_int()
  let max_bz = @math.floor(p.z + half_w).to_int()
  let min_by = @math.floor(p.y + 0.05).to_int()
  let max_by = @math.floor(p.y + 1.72).to_int()
  for bx in min_bx..<=max_bx {
    for bz in min_bz..<=max_bz {
      for by in min_by..<=max_by {
        if bx < 0 ||
          bx >= @world.WORLD_W ||
          bz < 0 ||
          bz >= @world.WORLD_D ||
          by < 0 ||
          by >= @world.WORLD_H ||
          w.is_solid_at(bx, by, bz) {
          return true
        }
      }
    }
  }
  false
}

///|
fn v2_ground_y_below(
  w : @world.World,
  px : Double,
  py : Double,
  pz : Double,
) -> Double? {
  let bx = @math.floor(px).to_int()
  let bz = @math.floor(pz).to_int()
  if bx < 0 || bx >= @world.WORLD_W || bz < 0 || bz >= @world.WORLD_D {
    return None
  }
  let mut by = @math.floor(py).to_int()
  if by >= @world.WORLD_H {
    by = @world.WORLD_H - 1
  }
  while by >= 0 {
    if w.is_solid_at(bx, by, bz) {
      return Some((by + 1).to_double())
    }
    by = by - 1
  }
  None
}

///|
fn v3_is_solid_at(
  st : EngineState,
  bx : Int64,
  by : Int32,
  bz : Int64,
) -> Bool {
  match v3_block_at(st, bx, by, bz) {
    Some(bid) => {
      if bid == @world.BLOCK_DOOR {
        let vpos : V3BlockPos = { x: bx, y: by, z: bz }
        if st.v3_door_open.get(vpos) == Some(true) {
          return false
        }
      }
      @world.block_is_solid(bid)
    }
    None => false
  }
}

///|
fn v3_aabb_collides(
  st : EngineState,
  px : Double,
  py : Double,
  pz : Double,
) -> Bool {
  let half_w = 0.28
  let min_bx = @math.floor(px - half_w).to_int64()
  let max_bx = @math.floor(px + half_w).to_int64()
  let min_bz = @math.floor(pz - half_w).to_int64()
  let max_bz = @math.floor(pz + half_w).to_int64()
  let min_by = @math.floor(py + 0.05).to_int()
  let max_by = @math.floor(py + 1.72).to_int()
  let mut bx = min_bx
  while bx <= max_bx {
    let mut bz = min_bz
    while bz <= max_bz {
      for by in min_by..<=max_by {
        if v3_is_solid_at(st, bx, by, bz) {
          return true
        }
      }
      bz = bz + 1L
    }
    bx = bx + 1L
  }
  false
}

///|
fn v3_find_floor_top_at_y(
  st : EngineState,
  px : Double,
  pz : Double,
  by : Int32,
) -> Int32? {
  if by < 0 || by >= @world.CHUNK_H {
    return None
  }
  let half_w = 0.28
  let min_bx = @math.floor(px - half_w).to_int64()
  let max_bx = @math.floor(px + half_w).to_int64()
  let min_bz = @math.floor(pz - half_w).to_int64()
  let max_bz = @math.floor(pz + half_w).to_int64()
  let mut bx = min_bx
  while bx <= max_bx {
    let mut bz = min_bz
    while bz <= max_bz {
      if v3_is_solid_at(st, bx, by, bz) && !v3_is_solid_at(st, bx, by + 1, bz) {
        return Some(by + 1)
      }
      bz = bz + 1L
    }
    bx = bx + 1L
  }
  None
}

///|
fn resolve_v3_voxel_collision(
  st : EngineState,
  p : @physics.Player,
  prev_px : Double,
  prev_pz : Double,
  prev_py? : Double = p.y,
) -> Unit {
  let ck = chunk_key_from_world_pos(p.x, p.z)
  if !st.v3_world_chunks.contains(ck) {
    // Chunk still loading from worker: hold vertical position safely until worker reply arrives
    if p.y < 1.0 {
      p.y = 20.0
    }
    p.vy = 0.0
    p.on_ground = true
    p.last_landed_fall = 0.0
    return
  }
  // Horizontal axis-separated AABB collision against real v3 solid voxels (allows caves/cliffs)
  if v3_aabb_collides(st, p.x, prev_py, prev_pz) {
    p.x = prev_px
    p.vx = 0.0
  }
  if v3_aabb_collides(st, p.x, prev_py, p.z) {
    p.z = prev_pz
    p.vz = 0.0
  }
  // Water detection (non-solid swimmable liquid)
  let cbx = @math.floor(p.x).to_int64()
  let cbz = @math.floor(p.z).to_int64()
  let feet_by = @math.floor(p.y + 0.1).to_int()
  let chest_by = @math.floor(p.y + 1.0).to_int()
  let eye_by = @math.floor(p.y + 1.62).to_int()
  let in_w = v3_block_at(st, cbx, feet_by, cbz) == Some(@world.BLOCK_WATER) ||
    v3_block_at(st, cbx, chest_by, cbz) == Some(@world.BLOCK_WATER)
  p.in_water = in_w
  p.eye_in_water = v3_block_at(st, cbx, eye_by, cbz) == Some(@world.BLOCK_WATER)
  // Swept vertical floor collision: check EVERY integer Y layer crossed from prev_py down to p.y
  // so high downward velocity or large dt substeps never tunnel through 1-block-thick floors!
  let mut landed_top : Int32? = None
  if p.vy <= 0.0 {
    let start_by = @math.floor(prev_py - 0.01).to_int()
    let end_by = @math.floor(p.y - 0.02).to_int()
    let hi_by = if start_by >= end_by { start_by } else { end_by }
    let lo_by = if end_by <= start_by { end_by } else { start_by }
    let mut by = hi_by
    while by >= lo_by {
      if v3_find_floor_top_at_y(st, p.x, p.z, by) is Some(top) {
        let top_d = top.to_double()
        if prev_py >= top_d - 0.05 && p.y <= top_d + 0.05 {
          landed_top = Some(top)
          break
        }
      }
      by = by - 1
    }
  }
  match landed_top {
    Some(top_y) => {
      let fy = top_y.to_double()
      if !p.on_ground && p.highest_air_y > fy {
        p.last_landed_fall = p.highest_air_y - fy
      }
      p.y = fy
      p.vy = 0.0
      p.on_ground = true
      p.highest_air_y = fy
      p.fall_distance = 0.0
    }
    None =>
      if p.y < 1.0 {
        p.y = 1.0
        p.vy = 0.0
        p.on_ground = true
      } else {
        p.on_ground = false
        if p.y > p.highest_air_y {
          p.highest_air_y = p.y
        }
      }
  }
  // Swept full-footprint ceiling bump when moving upward (checks all 4 horizontal AABB corners)
  if p.vy > 0.0 {
    let half_w = 0.28
    let min_bx = @math.floor(p.x - half_w).to_int64()
    let max_bx = @math.floor(p.x + half_w).to_int64()
    let min_bz = @math.floor(p.z - half_w).to_int64()
    let max_bz = @math.floor(p.z + half_w).to_int64()
    let start_h = @math.floor(prev_py + 1.75).to_int()
    let end_h = @math.floor(p.y + 1.8).to_int()
    let mut hy = start_h
    let mut hit_ceil = false
    while hy <= end_h && !hit_ceil {
      if hy >= 0 && hy < @world.CHUNK_H {
        let mut bx = min_bx
        while bx <= max_bx && !hit_ceil {
          let mut bz = min_bz
          while bz <= max_bz && !hit_ceil {
            if v3_is_solid_at(st, bx, hy, bz) {
              p.y = hy.to_double() - 1.801
              p.vy = 0.0
              hit_ceil = true
            }
            bz = bz + 1L
          }
          bx = bx + 1L
        }
      }
      hy = hy + 1
    }
  }
}

///|
fn find_nearest_dry_v3_spawn(
  chunk : @world.ChunkData,
  wx : Double,
  wz : Double,
) -> (Double, Double, Double)? {
  let key = chunk.chunk_key()
  let base_x = key.cx.to_int64() * 16L
  let base_z = key.cz.to_int64() * 16L
  let clx = @world.floor_mod_16(@math.floor(wx).to_int64())
  let clz = @world.floor_mod_16(@math.floor(wz).to_int64())
  let mut best : (Double, Double, Double)? = None
  let mut best_d2 = 1000000
  for lx in 0..<16 {
    for lz in 0..<16 {
      let dx = lx - clx
      let dz = lz - clz
      let d2 = dx * dx + dz * dz
      if d2 >= best_d2 {
        continue
      }
      for y = @world.CHUNK_H - 3; y >= 1; y = y - 1 {
        let (bid0, _) = chunk.subchunk(y >> 4).get(lx, y & 15, lz)
        let b0 = bid0.to_int()
        if @world.block_is_solid(b0) && b0 != @world.BLOCK_WATER {
          let (bid1, _) = chunk.subchunk((y + 1) >> 4).get(lx, (y + 1) & 15, lz)
          let (bid2, _) = chunk.subchunk((y + 2) >> 4).get(lx, (y + 2) & 15, lz)
          let b1 = bid1.to_int()
          let b2 = bid2.to_int()
          if !@world.block_is_solid(b1) &&
            b1 != @world.BLOCK_WATER &&
            !@world.block_is_solid(b2) &&
            b2 != @world.BLOCK_WATER {
            best_d2 = d2
            best = Some(
              (
                (base_x + lx.to_int64()).to_double() + 0.5,
                (y + 1).to_double(),
                (base_z + lz.to_int64()).to_double() + 0.5,
              ),
            )
          }
          break
        }
      }
    }
  }
  best
}

///|
fn apply_v3_safe_placement_if_needed(st : EngineState) -> Unit {
  if !st.v3_needs_safe_placement {
    return
  }
  let ck = chunk_key_from_world_pos(st.player.x, st.player.z)
  match st.v3_world_chunks.get(ck) {
    None => ()
    Some(chunk) => {
      st.v3_needs_safe_placement = false
      let p = st.player
      let cbx = @math.floor(p.x).to_int64()
      let cbz = @math.floor(p.z).to_int64()
      let fy = @math.floor(p.y + 0.1).to_int()
      let hy = @math.floor(p.y + 1.5).to_int()
      let in_water = v3_block_at(st, cbx, fy, cbz) == Some(@world.BLOCK_WATER) ||
        v3_block_at(st, cbx, hy, cbz) == Some(@world.BLOCK_WATER)
      let embedded = v3_aabb_collides(st, p.x, p.y, p.z)
      let has_floor = v3_find_floor_top_at_y(
          st,
          p.x,
          p.z,
          @math.floor(p.y - 0.1).to_int(),
        )
        is Some(_)
      if embedded || in_water || !has_floor {
        match find_nearest_dry_v3_spawn(chunk, p.x, p.z) {
          Some((sx, sy, sz)) => {
            p.x = sx
            p.y = sy
            p.z = sz
          }
          None => p.y = v3_surface_height_at(st, p.x, p.z)
        }
        p.vx = 0.0
        p.vy = 0.0
        p.vz = 0.0
        p.on_ground = true
        p.in_water = false
        p.eye_in_water = false
        p.highest_air_y = p.y
        p.fall_distance = 0.0
        p.last_landed_fall = 0.0
        st.vitals.oxygen = 10
      }
    }
  }
}

///|
/// Unified single-substep player physics against real v3 chunks (used everywhere when
/// `v3_mode_enabled` and the player's v3 chunk is loaded — both inside and outside 0..112).
fn step_player_v3_substep(
  st : EngineState,
  p : @physics.Player,
  dt : Double,
  fwd : Double,
  strafe : Double,
  vert : Double,
  jump : Bool,
  input_mask : Int32,
) -> Unit {
  let prev_px = p.x
  let prev_py = p.y
  let prev_pz = p.z
  p.last_landed_fall = 0.0
  let sprinting = (input_mask & 64) != 0 && fwd > 0.1
  let sneaking = (input_mask & 128) != 0
  p.sprinting = sprinting
  p.sneaking = sneaking
  let base_speed = if p.flying {
    10.8
  } else if p.in_water {
    3.1
  } else if sneaking {
    2.2
  } else if sprinting {
    6.2
  } else {
    4.6
  }
  // Exact match to physics.mbt:965-970: forward=(sin(yaw), cos(yaw)), strafe=(-cos(yaw), sin(yaw))
  let sy = @math.sin(p.yaw)
  let cy = @math.cos(p.yaw)
  let wish_x = sy * fwd - cy * strafe
  let wish_z = cy * fwd + sy * strafe
  let wlen = (wish_x * wish_x + wish_z * wish_z).sqrt()
  if wlen > 1.0e-6 {
    p.vx = wish_x / wlen * base_speed
    p.vz = wish_z / wlen * base_speed
  } else {
    p.vx = 0.0
    p.vz = 0.0
  }
  if p.flying {
    p.vy = vert * 7.5
  } else if p.in_water {
    if jump || vert > 0.1 {
      p.vy = 3.2
    } else {
      p.vy = p.vy - 9.0 * dt
      if p.vy < -3.5 {
        p.vy = -3.5
      }
    }
  } else {
    if jump && p.on_ground {
      p.vy = 8.4
      p.on_ground = false
      p.highest_air_y = p.y
    }
    p.vy = p.vy - 24.0 * dt
    if p.vy < -42.0 {
      p.vy = -42.0
    }
  }
  p.x = p.x + p.vx * dt
  p.z = p.z + p.vz * dt
  p.y = p.y + p.vy * dt
  resolve_v3_voxel_collision(st, p, prev_px, prev_pz, prev_py=prev_py)
}

///|
fn evict_v3_chunk_if_unloaded(
  st : EngineState,
  skey : StreamChunkKey,
) -> Bool {
  // Validate eviction against active residency so re-loaded chunks are never dropped
  if st.v3_streamer.is_loaded(skey) || st.v3_streamer.is_resident(skey) {
    return false
  }
  st.v3_world_chunks.remove(skey)
  st.v3_recent_evicts.push(skey)
  for sy in 0..<8 {
    let pkey : @render_math.SubchunkKey = { cx: skey.cx, cy: sy, cz: skey.cz }
    st.v3_portals.states.remove(pkey)
    st.v3_portals.meshed.remove(pkey)
  }
  true
}

///|
fn v3_surface_height_at(st : EngineState, wx : Double, wz : Double) -> Double {
  let skey = chunk_key_from_world_pos(wx, wz)
  let chunk = ensure_v3_chunk_loaded(st, skey.cx, skey.cz)
  let bx = @math.floor(wx).to_int64()
  let bz = @math.floor(wz).to_int64()
  let lx = @world.floor_mod_16(bx)
  let lz = @world.floor_mod_16(bz)
  let mut top_y = 18
  for sy = 7; sy >= 0; sy = sy - 1 {
    let sub = chunk.subchunk(sy)
    for ly = 15; ly >= 0; ly = ly - 1 {
      let (bid, _) = sub.get(lx, ly, lz)
      if bid.to_int() != @world.BLOCK_AIR {
        top_y = sy * 16 + ly + 1
        return top_y.to_double()
      }
    }
  }
  top_y.to_double()
}

///|
/// Steps the live v3 signed-key `ChunkStreamer`, generates bounded missing chunks into
/// `st.v3_world_chunks`, populates `st.v3_portals`, evicts out-of-range clean chunks,
/// and returns JSON telemetry.
#export_name("mc_v3_stream_step")
pub fn mc_v3_stream_step(px : Double, pz : Double) -> String {
  let st = get_or_init_state()
  let player_key = chunk_key_from_world_pos(safe_finite(px), safe_finite(pz))
  let actions = st.v3_streamer.update(player_key, st.v3_streamer.settings())
  let mut generated = 0
  let mut evicted = 0
  for item in st.v3_streamer.drain_pending_loads(4) {
    let (skey, res) = item
    let _ = ensure_v3_chunk_loaded(st, skey.cx, skey.cz)
    let _ = st.v3_streamer.mark_loaded(skey, res)
    generated = generated + 1
  }
  for skey in st.v3_streamer.drain_pending_evicts(64) {
    if evict_v3_chunk_if_unloaded(st, skey) {
      evicted = evicted + 1
    }
  }
  let buf = StringBuilder(capacity=192)
  buf.write_string("{\"resident\":")
  write_int(buf, st.v3_streamer.resident_count())
  buf.write_string(",\"loaded\":")
  write_int(buf, st.v3_streamer.loaded_count())
  buf.write_string(",\"pendingLoads\":")
  write_int(buf, st.v3_streamer.pending_load_count())
  buf.write_string(",\"cached\":")
  write_int(buf, st.v3_world_chunks.length())
  buf.write_string(",\"generated\":")
  write_int(buf, generated)
  buf.write_string(",\"evicted\":")
  write_int(buf, evicted)
  buf.write_string(",\"actions\":")
  write_int(buf, actions.length())
  buf.write_char('}')
  buf.to_string()
}

///|
/// Generates (or reuses cached) v3 chunk at signed `(cx, cz)` and returns its SHA-256 hex digest.
#export_name("mc_v3_generate_chunk_digest")
pub fn mc_v3_generate_chunk_digest(cx : Int32, cz : Int32) -> String {
  let st = get_or_init_state()
  let chunk = ensure_v3_chunk_loaded(st, cx, cz)
  chunk.canonical_digest()
}

///|
fn v3_render_pass_for_block(bid : Int32) -> Int32 {
  if bid == @world.BLOCK_WATER || bid == @world.BLOCK_GLASS {
    @mesher.PASS_WATER
  } else if bid == @world.BLOCK_LEAVES ||
    bid == @world.BLOCK_SILVERPINE_LEAVES ||
    bid == @world.BLOCK_DOOR {
    @mesher.PASS_CUTOUT
  } else {
    @mesher.PASS_OPAQUE
  }
}

///|
fn v3_column_top_opaque_y(st : EngineState, wx : Int64, wz : Int64) -> Int32 {
  let cx = @world.floor_div_16(wx).to_int()
  let cz = @world.floor_div_16(wz).to_int()
  match st.v3_world_chunks.get({ cx, cz }) {
    None => -1
    Some(chunk) => {
      let lx = @world.floor_mod_16(wx)
      let lz = @world.floor_mod_16(wz)
      for y = @world.CHUNK_H - 1; y >= 0; y = y - 1 {
        let (bid, _) = chunk.subchunk(y >> 4).get(lx, y & 15, lz)
        let bid_i = bid.to_int()
        if bid_i != @world.BLOCK_AIR &&
          !@world.block_is_cross_quad(bid_i) &&
          v3_render_pass_for_block(bid_i) == @mesher.PASS_OPAQUE {
          return y
        }
      }
      -1
    }
  }
}

///|
/// Builds a 1-voxel-padded `SubchunkView` (`-1..=16` on X/Y/Z) from loaded
/// `st.v3_world_chunks` with true render passes, column sunlight heights, and
/// full 3D 6-neighbor BFS block-light propagation across chunk borders (`dx,dz in -8..23`, `dy in -6..21`).
/// Cross-quad flora (`Moonflower`, `Starroot`, `Torch`) is intentionally left
/// as air here so solid terrain beneath flora ALWAYS emits its full top face.
fn build_v3_subchunk_view(
  st : EngineState,
  cx : Int32,
  cz : Int32,
  sub_y : Int32,
) -> @mesher.SubchunkView {
  let _ = ensure_v3_chunk_loaded(st, cx, cz)
  let view = @mesher.SubchunkView::new(default_sky_light=15)
  let base_wx = cx.to_int64() * 16L
  let base_wy = sub_y * 16
  let base_wz = cz.to_int64() * 16L
  let col_top = FixedArray::make(18 * 18, -1)
  for dz in -1..<=16 {
    let wz = base_wz + dz.to_int64()
    for dx in -1..<=16 {
      let wx = base_wx + dx.to_int64()
      col_top[(dz + 1) * 18 + (dx + 1)] = v3_column_top_opaque_y(st, wx, wz)
    }
  }
  // Cache 3x3 neighbor chunk pointers once so the 28,672-cell BFS grid avoids map lookups.
  let chunks_3x3 : FixedArray[@world.ChunkData?] = FixedArray::make(9, None)
  for dcz = -1; dcz <= 1; dcz = dcz + 1 {
    for dcx = -1; dcx <= 1; dcx = dcx + 1 {
      chunks_3x3[(dcz + 1) * 3 + (dcx + 1)] = st.v3_world_chunks.get({
        cx: cx + dcx,
        cz: cz + dcz,
      })
    }
  }
  // Pass 1: Populate padded 32x32x28 block grid and seed all emissive light sources.
  let mut q_head = 0
  let mut q_tail = 0
  for oy = 0; oy < 28; oy = oy + 1 {
    let wy = base_wy + oy - 6
    let valid_y = wy >= 0 && wy < @world.CHUNK_H
    let sy = wy >> 4
    let ly = wy & 15
    let y_off = oy << 10
    for oz = 0; oz < 32; oz = oz + 1 {
      let dz = oz - 8
      let dcz_i = if dz < 0 { 0 } else if dz < 16 { 1 } else { 2 }
      let lz = dz & 15
      let z_off = y_off | (oz << 5)
      let row_chunk_base = dcz_i * 3
      for ox = 0; ox < 32; ox = ox + 1 {
        let idx = z_off | ox
        let bid_i = if !valid_y {
          @world.BLOCK_AIR
        } else {
          let dx = ox - 8
          let dcx_i = if dx < 0 { 0 } else if dx < 16 { 1 } else { 2 }
          match chunks_3x3[row_chunk_base + dcx_i] {
            Some(ch) => {
              let (b, _) = ch.subchunk(sy).get(dx & 15, ly, lz)
              b.to_int()
            }
            None => @world.BLOCK_AIR
          }
        }
        v3_bfs_blocks[idx] = bid_i.to_byte()
        let em = v3_block_emission(bid_i)
        if em > 0 {
          v3_bfs_light[idx] = em.to_byte()
          v3_bfs_queue[q_tail & 65535] = idx
          q_tail = q_tail + 1
        } else {
          v3_bfs_light[idx] = b'\x00'
        }
      }
    }
  }
  // Pass 2: 6-neighbor flood-fill BFS (attenuate 1 in air/cross-quad/glass, 2 in water, stop at opaques).
  while q_head != q_tail {
    let idx = v3_bfs_queue[q_head & 65535]
    q_head = q_head + 1
    let lvl = v3_bfs_light[idx].to_int()
    if lvl <= 1 {
      continue
    }
    let ox = idx & 31
    let oz = (idx >> 5) & 31
    let oy = idx >> 10
    if ox > 0 {
      let nidx = idx - 1
      let step = v3_block_light_step(v3_bfs_blocks[nidx].to_int())
      if step > 0 {
        let nlvl = lvl - step
        if nlvl > v3_bfs_light[nidx].to_int() {
          v3_bfs_light[nidx] = nlvl.to_byte()
          v3_bfs_queue[q_tail & 65535] = nidx
          q_tail = q_tail + 1
        }
      }
    }
    if ox < 31 {
      let nidx = idx + 1
      let step = v3_block_light_step(v3_bfs_blocks[nidx].to_int())
      if step > 0 {
        let nlvl = lvl - step
        if nlvl > v3_bfs_light[nidx].to_int() {
          v3_bfs_light[nidx] = nlvl.to_byte()
          v3_bfs_queue[q_tail & 65535] = nidx
          q_tail = q_tail + 1
        }
      }
    }
    if oz > 0 {
      let nidx = idx - 32
      let step = v3_block_light_step(v3_bfs_blocks[nidx].to_int())
      if step > 0 {
        let nlvl = lvl - step
        if nlvl > v3_bfs_light[nidx].to_int() {
          v3_bfs_light[nidx] = nlvl.to_byte()
          v3_bfs_queue[q_tail & 65535] = nidx
          q_tail = q_tail + 1
        }
      }
    }
    if oz < 31 {
      let nidx = idx + 32
      let step = v3_block_light_step(v3_bfs_blocks[nidx].to_int())
      if step > 0 {
        let nlvl = lvl - step
        if nlvl > v3_bfs_light[nidx].to_int() {
          v3_bfs_light[nidx] = nlvl.to_byte()
          v3_bfs_queue[q_tail & 65535] = nidx
          q_tail = q_tail + 1
        }
      }
    }
    if oy > 0 {
      let nidx = idx - 1024
      let step = v3_block_light_step(v3_bfs_blocks[nidx].to_int())
      if step > 0 {
        let nlvl = lvl - step
        if nlvl > v3_bfs_light[nidx].to_int() {
          v3_bfs_light[nidx] = nlvl.to_byte()
          v3_bfs_queue[q_tail & 65535] = nidx
          q_tail = q_tail + 1
        }
      }
    }
    if oy < 27 {
      let nidx = idx + 1024
      let step = v3_block_light_step(v3_bfs_blocks[nidx].to_int())
      if step > 0 {
        let nlvl = lvl - step
        if nlvl > v3_bfs_light[nidx].to_int() {
          v3_bfs_light[nidx] = nlvl.to_byte()
          v3_bfs_queue[q_tail & 65535] = nidx
          q_tail = q_tail + 1
        }
      }
    }
  }
  // Pass 3: Populate 18x18x18 padded SubchunkView with BFS block light and sunlight.
  for y in -1..<=16 {
    let wy = base_wy + y
    let y_off = (y + 6) << 10
    for z in -1..<=16 {
      let row_off = (z + 1) * 18
      let z_off = y_off | ((z + 8) << 5)
      for x in -1..<=16 {
        let top_y = col_top[row_off + (x + 1)]
        let sky_l : Int32 = if wy > top_y {
          15
        } else if wy >= top_y - 1 {
          4
        } else {
          0
        }
        let idx = z_off | (x + 8)
        let bid_i = v3_bfs_blocks[idx].to_int()
        let bl : Int32 = v3_bfs_light[idx].to_int()
        if bid_i == @world.BLOCK_AIR || @world.block_is_cross_quad(bid_i) {
          view.set(x, y, z, @mesher.VoxelCell::air(block_light=bl, sky_light=sky_l))
        } else {
          let pass = v3_render_pass_for_block(bid_i)
          let is_em = @world.block_is_emissive(bid_i)
          let em_flag : Int32 = if is_em { 1 } else { 0 }
          view.set(
            x,
            y,
            z,
            @mesher.VoxelCell::block(
              bid_i,
              bid_i,
              pass~,
              emissive=em_flag,
              block_light=bl,
              sky_light=sky_l,
            ),
          )
        }
      }
    }
  }
  view
}

///|
fn write_f32_le_at(buf : FixedArray[Byte], off : Int, v : Float) -> Unit {
  let bits = v.reinterpret_as_uint()
  buf[off] = (bits & 0xFFU).to_byte()
  buf[off + 1] = ((bits >> 8) & 0xFFU).to_byte()
  buf[off + 2] = ((bits >> 16) & 0xFFU).to_byte()
  buf[off + 3] = ((bits >> 24) & 0xFFU).to_byte()
}

///|
fn emit_flora_vertex_32b(
  buf : FixedArray[Byte],
  off : Int,
  wx : Float,
  wy : Float,
  wz : Float,
  u : Float,
  v : Float,
  tile : Float,
  light01 : Float,
  emissive01 : Float,
) -> Int {
  write_f32_le_at(buf, off, wx)
  write_f32_le_at(buf, off + 4, wy)
  write_f32_le_at(buf, off + 8, wz)
  write_f32_le_at(buf, off + 12, u)
  write_f32_le_at(buf, off + 16, v)
  write_f32_le_at(buf, off + 20, tile)
  write_f32_le_at(buf, off + 24, light01)
  write_f32_le_at(buf, off + 28, emissive01)
  off + 32
}

///|
/// Greedily meshes the OPAQUE pass (`PASS_OPAQUE = 0`) of v3 subchunk `(cx, cz, sub_y)`
/// into 8-byte packed terrain vertices (`SC3-B-003`/`B-004`) with 1-voxel neighbor borders.
#export_name("mc_v3_packed_mesh_bytes")
pub fn mc_v3_packed_mesh_bytes(cx : Int32, cz : Int32, sub_y : Int32) -> Bytes {
  let st = get_or_init_state()
  let max_subchunks = @world.CHUNK_H >> 4
  if sub_y < 0 || sub_y >= max_subchunks {
    return Bytes::make(0, b'\x00')
  }
  let view = build_v3_subchunk_view(st, cx, cz, sub_y)
  let mesh = @mesher.greedy_mesh(view)
  match mesh.pack_pass_bytes(@mesher.PASS_OPAQUE) {
    Some(bytes) => bytes
    None => Bytes::make(0, b'\x00')
  }
}

///|
/// Greedily meshes the CUTOUT cube pass (`PASS_CUTOUT = 1`: Leaves, SilverpineLeaves, Door)
/// of v3 subchunk `(cx, cz, sub_y)` into 8-byte packed vertices.
#export_name("mc_v3_packed_cutout_bytes")
pub fn mc_v3_packed_cutout_bytes(cx : Int32, cz : Int32, sub_y : Int32) -> Bytes {
  let st = get_or_init_state()
  let max_subchunks = @world.CHUNK_H >> 4
  if sub_y < 0 || sub_y >= max_subchunks {
    return Bytes::make(0, b'\x00')
  }
  let view = build_v3_subchunk_view(st, cx, cz, sub_y)
  let mesh = @mesher.greedy_mesh(view)
  match mesh.pack_pass_bytes(@mesher.PASS_CUTOUT) {
    Some(bytes) => bytes
    None => Bytes::make(0, b'\x00')
  }
}

///|
/// Greedily meshes the TRANSLUCENT pass (`PASS_WATER = 2`: Water, Starlight Glass)
/// of v3 subchunk `(cx, cz, sub_y)` into 8-byte packed vertices with 1-voxel neighbor borders.
#export_name("mc_v3_packed_translucent_bytes")
pub fn mc_v3_packed_translucent_bytes(
  cx : Int32,
  cz : Int32,
  sub_y : Int32,
) -> Bytes {
  let st = get_or_init_state()
  let max_subchunks = @world.CHUNK_H >> 4
  if sub_y < 0 || sub_y >= max_subchunks {
    return Bytes::make(0, b'\x00')
  }
  let view = build_v3_subchunk_view(st, cx, cz, sub_y)
  let mesh = @mesher.greedy_mesh(view)
  match mesh.pack_pass_bytes(@mesher.PASS_WATER) {
    Some(bytes) => bytes
    None => Bytes::make(0, b'\x00')
  }
}

///|
/// Emits crossed diagonal alpha-cutout billboards for non-solid cross-quad flora & torches
/// (`BLOCK_TORCH=21`, `BLOCK_MOONFLOWER=29`, `BLOCK_STARROOT=30`) in v3 subchunk `(cx, cz, sub_y)`.
/// Binary layout: little-endian `f32`, 32 B/vert (8 floats):
/// `[wx, wy, wz, u, v, atlas_tile, light_01, emissive_01]`, 2 diagonal quads (12 verts = 384 B) per block.
#export_name("mc_v3_cutout_flora_bytes")
pub fn mc_v3_cutout_flora_bytes(cx : Int32, cz : Int32, sub_y : Int32) -> Bytes {
  let st = get_or_init_state()
  let max_subchunks = @world.CHUNK_H >> 4
  if sub_y < 0 || sub_y >= max_subchunks {
    return Bytes::make(0, b'\x00')
  }
  let chunk = ensure_v3_chunk_loaded(st, cx, cz)
  let sub = chunk.subchunk(sub_y)
  let mut flora_count = 0
  for y in 0..<16 {
    for z in 0..<16 {
      for x in 0..<16 {
        let (bid, _) = sub.get(x, y, z)
        if @world.block_is_cross_quad(bid.to_int()) {
          flora_count = flora_count + 1
        }
      }
    }
  }
  if flora_count == 0 {
    return Bytes::make(0, b'\x00')
  }
  // 2 crossed quads * 6 verts * 32 bytes = 384 bytes per flora block.
  let out = FixedArray::make(flora_count * 384, b'\x00')
  let base_wx = cx.to_int64() * 16L
  let base_wy = sub_y * 16
  let base_wz = cz.to_int64() * 16L
  let mut off = 0
  for y in 0..<16 {
    let wy_i = base_wy + y
    for z in 0..<16 {
      let wz_i = base_wz + z.to_int64()
      for x in 0..<16 {
        let (bid, _) = sub.get(x, y, z)
        let bid_i = bid.to_int()
        if !@world.block_is_cross_quad(bid_i) {
          continue
        }
        let wx_i = base_wx + x.to_int64()
        let top_y = v3_column_top_opaque_y(st, wx_i, wz_i)
        let light01 : Float = if wy_i > top_y {
          1.0F
        } else if wy_i >= top_y - 2 {
          0.60F
        } else {
          0.25F
        }
        let (tile, em01) : (Float, Float) = match bid_i {
          21 => (29.0F, 1.0F) // BLOCK_TORCH -> TILE_TORCH
          29 => (41.0F, 0.65F) // BLOCK_MOONFLOWER -> TILE_MOONFLOWER
          30 => (42.0F, 0.30F) // BLOCK_STARROOT -> TILE_STARROOT
          _ => (41.0F, 0.30F)
        }
        let fx = Float::from_double(wx_i.to_double())
        let fy = Float::from_double(wy_i.to_double())
        let fz = Float::from_double(wz_i.to_double())
        let x0 = fx + 0.15F
        let x1 = fx + 0.85F
        let z0 = fz + 0.15F
        let z1 = fz + 0.85F
        let y0 = fy
        let y1 = fy + 0.92F
        // Diagonal A: (x0,z0) -> (x1,z1), upright v=0 top / v=1 bottom
        off = emit_flora_vertex_32b(out, off, x0, y0, z0, 0.0F, 1.0F, tile, light01, em01)
        off = emit_flora_vertex_32b(out, off, x1, y0, z1, 1.0F, 1.0F, tile, light01, em01)
        off = emit_flora_vertex_32b(out, off, x1, y1, z1, 1.0F, 0.0F, tile, light01, em01)
        off = emit_flora_vertex_32b(out, off, x0, y0, z0, 0.0F, 1.0F, tile, light01, em01)
        off = emit_flora_vertex_32b(out, off, x1, y1, z1, 1.0F, 0.0F, tile, light01, em01)
        off = emit_flora_vertex_32b(out, off, x0, y1, z0, 0.0F, 0.0F, tile, light01, em01)
        // Diagonal B: (x0,z1) -> (x1,z0), upright v=0 top / v=1 bottom
        off = emit_flora_vertex_32b(out, off, x0, y0, z1, 0.0F, 1.0F, tile, light01, em01)
        off = emit_flora_vertex_32b(out, off, x1, y0, z0, 1.0F, 1.0F, tile, light01, em01)
        off = emit_flora_vertex_32b(out, off, x1, y1, z0, 1.0F, 0.0F, tile, light01, em01)
        off = emit_flora_vertex_32b(out, off, x0, y0, z1, 0.0F, 1.0F, tile, light01, em01)
        off = emit_flora_vertex_32b(out, off, x1, y1, z0, 1.0F, 0.0F, tile, light01, em01)
        off = emit_flora_vertex_32b(out, off, x0, y1, z1, 0.0F, 0.0F, tile, light01, em01)
      }
    }
  }
  Bytes::from_array(out)
}

///|
fn v3_ground_height_at(st : EngineState, bx : Int64, bz : Int64) -> Double {
  for y = @world.CHUNK_H - 1; y >= 0; y = y - 1 {
    match v3_block_at(st, bx, y, bz) {
      Some(b) if @world.block_is_solid(b) &&
        b != @world.BLOCK_LEAVES &&
        b != @world.BLOCK_SILVERPINE_LEAVES => return (y + 1).to_double()
      _ => ()
    }
  }
  0.0
}

///|
/// Read-only visual & world-richness audit snapshot inspecting real resident
/// `st.v3_world_chunks`, spawn Moonstone Shrine blocks, trees, water/sand,
/// flora support integrity, grounded creatures, and active dropped items.
#export_name("mc_v3_visual_audit_json")
pub fn mc_v3_visual_audit_json() -> String {
  let st = get_or_init_state()
  let mut shrine_marble = 0
  let mut shrine_lantern = 0
  let mut shrine_crystal = 0
  let mut shrine_water = 0
  let mut shrine_glass = 0
  for wz = 65L; wz <= 75L; wz = wz + 1L {
    for wx = 51L; wx <= 61L; wx = wx + 1L {
      for y in 0..<@world.CHUNK_H {
        match v3_block_at(st, wx, y, wz) {
          Some(b) =>
            if b == @world.BLOCK_MARBLE {
              shrine_marble = shrine_marble + 1
            } else if b == @world.BLOCK_LANTERN {
              shrine_lantern = shrine_lantern + 1
            } else if b == @world.BLOCK_TEARS_CRYSTAL {
              shrine_crystal = shrine_crystal + 1
            } else if b == @world.BLOCK_WATER {
              shrine_water = shrine_water + 1
            } else if b == @world.BLOCK_GLASS {
              shrine_glass = shrine_glass + 1
            }
          None => ()
        }
      }
    }
  }

  let seen_ids = FixedArray::make(32, false)
  let mut tree_columns = 0
  let mut water_blocks = 0
  let mut sand_blocks = 0
  let mut flora_blocks = 0
  let mut flora_with_solid_ground = 0
  let mut flora_missing_ground = 0
  for cz in 1..<=5 {
    for cx in 1..<=5 {
      match st.v3_world_chunks.get({ cx, cz }) {
        None => ()
        Some(chunk) =>
          for lz in 0..<16 {
            for lx in 0..<16 {
              let mut col_log = false
              let mut col_leaf = false
              for y in 0..<@world.CHUNK_H {
                let (bid, _) = chunk.subchunk(y >> 4).get(lx, y & 15, lz)
                let b = bid.to_int()
                if b > 0 && b < 32 {
                  seen_ids[b] = true
                }
                if b == @world.BLOCK_WOOD || b == @world.BLOCK_SILVERPINE_LOG {
                  col_log = true
                } else if b == @world.BLOCK_LEAVES ||
                  b == @world.BLOCK_SILVERPINE_LEAVES {
                  col_leaf = true
                } else if b == @world.BLOCK_WATER {
                  water_blocks = water_blocks + 1
                } else if b == @world.BLOCK_SAND ||
                  b == @world.BLOCK_STARLIGHT_SAND {
                  sand_blocks = sand_blocks + 1
                } else if @world.block_is_cross_quad(b) {
                  flora_blocks = flora_blocks + 1
                  if y > 0 {
                    let (below, _) = chunk.subchunk((y - 1) >> 4).get(
                      lx,
                      (y - 1) & 15,
                      lz,
                    )
                    if @world.block_is_solid(below.to_int()) {
                      flora_with_solid_ground = flora_with_solid_ground + 1
                    } else {
                      flora_missing_ground = flora_missing_ground + 1
                    }
                  } else {
                    flora_missing_ground = flora_missing_ground + 1
                  }
                }
              }
              if col_log && col_leaf {
                tree_columns = tree_columns + 1
              }
            }
          }
      }
    }
  }
  let mut distinct_ids = 0
  for b in 1..<32 {
    if seen_ids[b] {
      distinct_ids = distinct_ids + 1
    }
  }
  let mut drop_count = 0
  for item_opt in st.entities.items {
    if item_opt is Some(_) {
      drop_count = drop_count + 1
    }
  }

  let buf = StringBuilder(capacity=512)
  buf.write_string("{\"residentChunks\":")
  write_int(buf, st.v3_world_chunks.length())
  buf.write_string(",\"shrineMarble\":")
  write_int(buf, shrine_marble)
  buf.write_string(",\"shrineLantern\":")
  write_int(buf, shrine_lantern)
  buf.write_string(",\"shrineCrystal\":")
  write_int(buf, shrine_crystal)
  buf.write_string(",\"shrineWater\":")
  write_int(buf, shrine_water)
  buf.write_string(",\"shrineGlass\":")
  write_int(buf, shrine_glass)
  buf.write_string(",\"treeColumns\":")
  write_int(buf, tree_columns)
  buf.write_string(",\"waterBlocks\":")
  write_int(buf, water_blocks)
  buf.write_string(",\"sandBlocks\":")
  write_int(buf, sand_blocks)
  buf.write_string(",\"floraBlocks\":")
  write_int(buf, flora_blocks)
  buf.write_string(",\"floraWithSolidGround\":")
  write_int(buf, flora_with_solid_ground)
  buf.write_string(",\"floraMissingGround\":")
  write_int(buf, flora_missing_ground)
  buf.write_string(",\"distinctBlockIds\":")
  write_int(buf, distinct_ids)
  buf.write_string(",\"dropCount\":")
  write_int(buf, drop_count)
  buf.write_string(",\"drops\":[")
  let mut first_drop = true
  for item_idx = 0; item_idx < st.entities.items.length(); item_idx = item_idx + 1 {
    match st.entities.items[item_idx] {
      None => ()
      Some(it) => {
        let ibx = @math.floor(it.x).to_int64()
        let ibz = @math.floor(it.z).to_int64()
        let gy = if st.v3_mode_enabled {
          v3_ground_height_at(st, ibx, ibz)
        } else {
          st.world.spawn_height(ibx.to_int(), ibz.to_int()).to_double()
        }
        let settled = gy > 0.0 && (it.y - gy).abs() <= 0.35 && it.vy.abs() <= 0.25
        if !first_drop {
          buf.write_char(',')
        }
        first_drop = false
        buf.write_string("{\"id\":")
        write_int(buf, item_idx)
        buf.write_string(",\"item\":")
        write_json_str(buf, it.item.to_key())
        buf.write_string(",\"count\":")
        write_int(buf, it.count)
        buf.write_string(",\"x\":")
        write_json_num3(buf, it.x)
        buf.write_string(",\"y\":")
        write_json_num3(buf, it.y)
        buf.write_string(",\"z\":")
        write_json_num3(buf, it.z)
        buf.write_string(",\"groundY\":")
        write_json_num3(buf, gy)
        buf.write_string(",\"settled\":")
        buf.write_string(if settled { "true" } else { "false" })
        buf.write_char('}')
      }
    }
  }
  buf.write_string("],\"creatures\":[")
  let mut first_mob = true
  for mob_idx = 0; mob_idx < st.entities.mobs.length(); mob_idx = mob_idx + 1 {
    match st.entities.mobs[mob_idx] {
      None => ()
      Some(m) => {
        let mbx = @math.floor(m.x).to_int64()
        let mbz = @math.floor(m.z).to_int64()
        if st.v3_mode_enabled {
          let ck = chunk_key_from_world_pos(m.x, m.z)
          if !st.v3_world_chunks.contains(ck) {
            continue
          }
        }
        let gy = if st.v3_mode_enabled {
          v3_ground_height_at(st, mbx, mbz)
        } else {
          st.world.spawn_height(mbx.to_int(), mbz.to_int()).to_double()
        }
        let gap = m.y - gy
        if !first_mob {
          buf.write_char(',')
        }
        first_mob = false
        buf.write_string("{\"id\":")
        write_int(buf, mob_idx)
        buf.write_string(",\"species\":")
        write_json_str(buf, m.kind.to_key())
        buf.write_string(",\"flying\":")
        buf.write_string(
          if m.kind == @entities.MobKind::MoonWisp { "true" } else { "false" },
        )
        buf.write_string(",\"x\":")
        write_json_num3(buf, m.x)
        buf.write_string(",\"y\":")
        write_json_num3(buf, m.y)
        buf.write_string(",\"z\":")
        write_json_num3(buf, m.z)
        buf.write_string(",\"groundY\":")
        write_json_num3(buf, gy)
        buf.write_string(",\"feetGap\":")
        write_json_num3(buf, gap)
        buf.write_char('}')
      }
    }
  }
  buf.write_string("]}")
  buf.to_string()
}

///|
fn mark_v3_chunk_dirty_unique(st : EngineState, skey : StreamChunkKey) -> Unit {
  for existing in st.v3_dirty_chunks {
    if existing == skey {
      return
    }
  }
  st.v3_dirty_chunks.push(skey)
}

///|
/// QA helper (`#394` / `block_biome_qa_suite.mjs`): writes block `bid` into loaded
/// v3 world coordinates `(x, y, z)`, marks the owning chunk (and adjacent chunks on
/// borders) dirty, and increments `voxel_dirty_gen` so the next frame remeshes.
#export_name("mc_v3_set_block")
pub fn mc_v3_set_block(x : Int32, y : Int32, z : Int32, bid : Int32) -> Bool {
  let st = get_or_init_state()
  if y < 0 || y >= @world.CHUNK_H || bid < 0 || bid > @world.MAX_BLOCK_ID {
    return false
  }
  let bx = x.to_int64()
  let bz = z.to_int64()
  let cx = @world.floor_div_16(bx).to_int()
  let cz = @world.floor_div_16(bz).to_int()
  let _ = ensure_v3_chunk_loaded(st, cx, cz)
  let ok = v3_set_block_at(st, bx, y, bz, bid, 0)
  if ok {
    let lx = @world.floor_mod_16(bx)
    let lz = @world.floor_mod_16(bz)
    if lx == 0 {
      mark_v3_chunk_dirty_unique(st, { cx: cx - 1, cz })
    } else if lx == 15 {
      mark_v3_chunk_dirty_unique(st, { cx: cx + 1, cz })
    }
    if lz == 0 {
      mark_v3_chunk_dirty_unique(st, { cx, cz: cz - 1 })
    } else if lz == 15 {
      mark_v3_chunk_dirty_unique(st, { cx, cz: cz + 1 })
    }
  }
  ok
}

///|
/// QA helper (`#499` / `block_biome_qa_suite.mjs`): reads back the live resident
/// v3 block ID at world coordinates `(x, y, z)`. Returns `-1` when `y` is out of
/// range or the owning chunk is not currently resident in `st.v3_world_chunks`.
#export_name("mc_v3_get_block")
pub fn mc_v3_get_block(x : Int32, y : Int32, z : Int32) -> Int32 {
  let st = get_or_init_state()
  if y < 0 || y >= @world.CHUNK_H {
    return -1
  }
  match v3_block_at(st, x.to_int64(), y, z.to_int64()) {
    Some(bid) => bid
    None => -1
  }
}

///|
/// QA helper (`#394`, `#499` / `block_biome_qa_suite.mjs`): locates deterministic coordinates
/// `{"x":...,"y":...,"z":...,"biome":...,"skyLight":...,"resident":true,"chunkX":...,"chunkZ":...,"signatureBlocks":{...}}`
/// for any of the 5 SelûneCraft v3 biomes (`0..4`), reading `signatureBlocks` and real
/// overhead-measured `skyLight` strictly from the live resident chunk in `st.v3_world_chunks`.
#export_name("mc_v3_find_biome_coords")
pub fn mc_v3_find_biome_coords(biome_id : Int32) -> String {
  let st = get_or_init_state()
  if biome_id < 0 || biome_id > 4 {
    return ""
  }
  let params = get_v3_gen_params_cached(st.world.seed)
  let is_cave = biome_id == @world.BIOME_ID_LUNAR_GROTTO ||
    biome_id == @world.BIOME_ID_CRYSTAL_CAVERN
  let mut found_x = 0
  let mut found_y = 0
  let mut found_z = 0
  let mut found_cx = 0
  let mut found_cz = 0
  let mut found_look_yaw = 0.0
  let mut found_look_pitch = -0.18
  let mut found_target_block = 0
  let mut found_open_air = 4
  let mut best_cave_score = -1
  let mut found = false
  for ring in 0..<=24 {
    if found && (!is_cave || best_cave_score >= 100) {
      break
    }
    for dz in -ring..<=ring {
      if found && (!is_cave || best_cave_score >= 100) {
        break
      }
      for dx in -ring..<=ring {
        if dx.abs() != ring && dz.abs() != ring {
          continue
        }
        let cx = 3 + dx
        let cz = 3 + dz
        let wx_mid = cx.to_int64() * 16L + 8L
        let wz_mid = cz.to_int64() * 16L + 8L
        let probe_y = if is_cave { 7 } else { 24 }
        let b = @world.route_biome(
          params.biomes,
          @world.climate_at_v3(params, wx_mid, probe_y, wz_mid),
        ).0
        if b != biome_id {
          continue
        }
        let skey : StreamChunkKey = { cx, cz }
        let chunk = match st.v3_world_chunks.get(skey) {
          Some(existing) => existing
          None => @world.generate_chunk(params, @world.ChunkKey::new(cx, cz))
        }
        if !is_cave {
          for lz in 3..<=12 {
            if found {
              break
            }
            for lx in 3..<=12 {
              let wx = cx.to_int64() * 16L + lx.to_int64()
              let wz = cz.to_int64() * 16L + lz.to_int64()
              let mut top_y = 0
              for y = @world.CHUNK_H - 1; y >= 0; y = y - 1 {
                let (id, _) = chunk.subchunk(y >> 4).get(lx, y & 15, lz)
                if @world.block_is_solid(id.to_int()) {
                  top_y = y
                  break
                }
              }
              if top_y >= 16 && top_y + 3 < @world.CHUNK_H {
                let (a1, _) = chunk.subchunk((top_y + 1) >> 4).get(
                  lx,
                  (top_y + 1) & 15,
                  lz,
                )
                let (a2, _) = chunk.subchunk((top_y + 2) >> 4).get(
                  lx,
                  (top_y + 2) & 15,
                  lz,
                )
                if a1.to_int() == @world.BLOCK_AIR &&
                  a2.to_int() == @world.BLOCK_AIR &&
                  @world.route_biome(
                    params.biomes,
                    @world.climate_at_v3(params, wx, top_y + 1, wz),
                  ).0 == biome_id {
                  found_x = wx.to_int()
                  found_y = top_y + 1
                  found_z = wz.to_int()
                  found_cx = cx
                  found_cz = cz
                  found_look_yaw = 0.0
                  found_look_pitch = -0.18
                  found_target_block = 0
                  found_open_air = 4
                  found = true
                  break
                }
              }
            }
          }
        } else {
          for lz in 2..<=13 {
            if found && best_cave_score >= 100 {
              break
            }
            for lx in 2..<=13 {
              let wx = cx.to_int64() * 16L + lx.to_int64()
              let wz = cz.to_int64() * 16L + lz.to_int64()
              let mut top_opaque = 0
              for y = @world.CHUNK_H - 1; y >= 0; y = y - 1 {
                let (id, _) = chunk.subchunk(y >> 4).get(lx, y & 15, lz)
                let id_i = id.to_int()
                if id_i != @world.BLOCK_AIR &&
                  !@world.block_is_cross_quad(id_i) &&
                  v3_render_pass_for_block(id_i) == @mesher.PASS_OPAQUE {
                  top_opaque = y
                  break
                }
              }
              for y in 3..<=11 {
                if y + 3 >= top_opaque {
                  continue
                }
                let (bf, _) = chunk.subchunk((y - 1) >> 4).get(lx, (y - 1) & 15, lz)
                let (b0, _) = chunk.subchunk(y >> 4).get(lx, y & 15, lz)
                let (b1, _) = chunk.subchunk((y + 1) >> 4).get(lx, (y + 1) & 15, lz)
                if @world.block_is_solid(bf.to_int()) &&
                  b0.to_int() == @world.BLOCK_AIR &&
                  b1.to_int() == @world.BLOCK_AIR {
                  let ub = @world.route_biome(
                    params.biomes,
                    @world.climate_at_v3(params, wx, y, wz),
                  ).0
                  if ub == biome_id {
                    // Measure natural open-cavern clearance (adjacent 2-tall AIR columns)
                    let mut open_n = 0
                    let dirs : FixedArray[Int32] = [1, 0, -1, 0, 0, 1, 0, -1]
                    for di = 0; di < 8; di = di + 2 {
                      let nlx = lx + dirs[di]
                      let nlz = lz + dirs[di + 1]
                      if nlx >= 0 && nlx < 16 && nlz >= 0 && nlz < 16 {
                        let (na0, _) = chunk.subchunk(y >> 4).get(nlx, y & 15, nlz)
                        let (na1, _) = chunk.subchunk((y + 1) >> 4).get(
                          nlx,
                          (y + 1) & 15,
                          nlz,
                        )
                        if na0.to_int() == @world.BLOCK_AIR &&
                          na1.to_int() == @world.BLOCK_AIR {
                          open_n = open_n + 1
                        }
                      }
                    }
                    // Locate best natural luminous/signature block in view within ±5 blocks
                    let mut sig_score = 0
                    let mut sig_bid = 0
                    let mut sig_lx = lx
                    let mut sig_ty = y
                    let mut sig_lz = lz
                    let mut best_d2 = 999
                    for oz = -5; oz <= 5; oz = oz + 1 {
                      let tlz = lz + oz
                      if tlz < 0 || tlz >= 16 {
                        continue
                      }
                      for ox = -5; ox <= 5; ox = ox + 1 {
                        let tlx = lx + ox
                        if tlx < 0 || tlx >= 16 || (ox == 0 && oz == 0) {
                          continue
                        }
                        let d2 = ox * ox + oz * oz
                        if d2 < 2 || d2 > 25 {
                          continue
                        }
                        for ty = y - 1; ty <= y + 3; ty = ty + 1 {
                          if ty < 1 || ty >= @world.CHUNK_H {
                            continue
                          }
                          let (tb, _) = chunk.subchunk(ty >> 4).get(tlx, ty & 15, tlz)
                          let tbi = tb.to_int()
                          let prio = if biome_id == @world.BIOME_ID_CRYSTAL_CAVERN {
                            if tbi == @world.BLOCK_TEARS_CRYSTAL {
                              100
                            } else if tbi == @world.BLOCK_MOONSTEEL_ORE {
                              55
                            } else if tbi == @world.BLOCK_IRON_ORE {
                              25
                            } else if tbi == @world.BLOCK_COAL_ORE {
                              15
                            } else {
                              0
                            }
                          } else if tbi == @world.BLOCK_MOONSTEEL_ORE {
                            100
                          } else if tbi == @world.BLOCK_WATER {
                            80
                          } else if tbi == @world.BLOCK_IRON_ORE {
                            50
                          } else if tbi == @world.BLOCK_COAL_ORE {
                            30
                          } else {
                            0
                          }
                          if prio > 0 && (prio > sig_score || (prio == sig_score && d2 < best_d2)) {
                            // Check first air step toward target isn't immediately solid stone
                            let sx = if ox > 0 { 1 } else if ox < 0 { -1 } else { 0 }
                            let sz = if oz > 0 { 1 } else if oz < 0 { -1 } else { 0 }
                            let step_x = lx + sx
                            let step_z = lz + sz
                            let (mid_b, _) = chunk.subchunk((y + 1) >> 4).get(
                              step_x,
                              (y + 1) & 15,
                              step_z,
                            )
                            if mid_b.to_int() == @world.BLOCK_AIR ||
                              (step_x == tlx && step_z == tlz) {
                              sig_score = prio
                              sig_bid = tbi
                              sig_lx = tlx
                              sig_ty = ty
                              sig_lz = tlz
                              best_d2 = d2
                            }
                          }
                        }
                      }
                    }
                    let total_score = sig_score + open_n * 8
                    if !found || total_score > best_cave_score {
                      found_x = wx.to_int()
                      found_y = y
                      found_z = wz.to_int()
                      found_cx = cx
                      found_cz = cz
                      found_open_air = open_n
                      found_target_block = sig_bid
                      if sig_bid > 0 {
                        let ddx = (sig_lx - lx).to_double()
                        let ddy = (sig_ty.to_double() + 0.5) - (y.to_double() + 1.62)
                        let ddz = (sig_lz - lz).to_double()
                        let horiz = (ddx * ddx + ddz * ddz).sqrt()
                        found_look_yaw = @math.atan2(ddx, ddz)
                        found_look_pitch = clamp_d(
                          @math.atan2(ddy, if horiz < 0.001 { 0.001 } else { horiz }),
                          -1.1,
                          1.1,
                        )
                      } else {
                        found_look_yaw = 0.0
                        found_look_pitch = -0.12
                      }
                      best_cave_score = total_score
                      found = true
                      if best_cave_score >= 100 && open_n >= 2 {
                        break
                      }
                    }
                  }
                }
              }
            }
          }
        }
      }
    }
  }
  if !found {
    return ""
  }
  // Ensure the target chunk is resident in `st.v3_world_chunks` and measure BOTH
  // `signatureBlocks` and `skyLight` strictly from live resident voxel state.
  let resident_chunk = ensure_v3_chunk_loaded(st, found_cx, found_cz)
  let counts = FixedArray::make(32, 0)
  for y in 0..<@world.CHUNK_H {
    let sub = resident_chunk.subchunk(y >> 4)
    let ly = y & 15
    for lz in 0..<16 {
      for lx in 0..<16 {
        let (bid, _) = sub.get(lx, ly, lz)
        let bi = bid.to_int()
        if bi > 0 && bi < 32 {
          counts[bi] = counts[bi] + 1
        }
      }
    }
  }
  let top_opaque = v3_column_top_opaque_y(
    st,
    found_x.to_int64(),
    found_z.to_int64(),
  )
  let eye_y = found_y + 1
  let measured_sky_light : Int32 = if top_opaque >= 0 && eye_y <= top_opaque - 2 {
    0
  } else if top_opaque >= 0 && eye_y <= top_opaque {
    4
  } else {
    15
  }
  let flx = @world.floor_mod_16(found_x.to_int64())
  let flz = @world.floor_mod_16(found_z.to_int64())
  let mut overhead_solid_count = 0
  for oy in (eye_y + 1)..<@world.CHUNK_H {
    let (ob, _) = resident_chunk.subchunk(oy >> 4).get(flx, oy & 15, flz)
    let obi = ob.to_int()
    if obi != @world.BLOCK_AIR &&
      !@world.block_is_cross_quad(obi) &&
      v3_render_pass_for_block(obi) == @mesher.PASS_OPAQUE {
      overhead_solid_count = overhead_solid_count + 1
    }
  }
  let eye_block_light = if eye_y >= 0 && eye_y < @world.CHUNK_H {
    let sub_view = build_v3_subchunk_view(st, found_cx, found_cz, eye_y >> 4)
    sub_view.get(flx, eye_y & 15, flz).block_light
  } else {
    0
  }
  let buf = StringBuilder(capacity=384)
  buf.write_string("{\"x\":")
  write_int(buf, found_x)
  buf.write_string(",\"y\":")
  write_int(buf, found_y)
  buf.write_string(",\"z\":")
  write_int(buf, found_z)
  buf.write_string(",\"chunkX\":")
  write_int(buf, found_cx)
  buf.write_string(",\"chunkZ\":")
  write_int(buf, found_cz)
  buf.write_string(",\"resident\":true,\"biome\":")
  write_int(buf, biome_id)
  buf.write_string(",\"skyLight\":")
  write_int(buf, measured_sky_light)
  buf.write_string(",\"skyCoverLight\":")
  write_int(buf, measured_sky_light)
  buf.write_string(",\"overheadSolidCount\":")
  write_int(buf, overhead_solid_count)
  buf.write_string(",\"eyeBlockLight\":")
  write_int(buf, eye_block_light)
  buf.write_string(",\"lookYaw\":")
  write_json_num3(buf, found_look_yaw)
  buf.write_string(",\"lookPitch\":")
  write_json_num3(buf, found_look_pitch)
  buf.write_string(",\"targetBlock\":")
  write_int(buf, found_target_block)
  buf.write_string(",\"cavernClearance\":")
  write_int(buf, found_open_air)
  buf.write_string(",\"signatureBlocks\":{")
  let mut first_b = true
  for bi in 1..<32 {
    if counts[bi] > 0 {
      if !first_b {
        buf.write_char(',')
      }
      first_b = false
      buf.write_char('"')
      write_int(buf, bi)
      buf.write_string("\":")
      write_int(buf, counts[bi])
    }
  }
  buf.write_string("}}")
  buf.to_string()
}

///|
/// QA helper (`#394` / `block_biome_qa_suite.mjs`): teleports player cleanly to
/// `(x, y, z)` with exact `(yaw, pitch)` synced through the camera kernel.
#export_name("mc_v3_teleport_player")
pub fn mc_v3_teleport_player(
  x : Double,
  y : Double,
  z : Double,
  yaw : Double,
  pitch : Double,
) -> Bool {
  let st = get_or_init_state()
  if x.is_nan() || x.is_inf() || y.is_nan() || y.is_inf() || z.is_nan() || z.is_inf() {
    return false
  }
  st.player.x = x
  st.player.y = y
  st.player.z = z
  st.player.vx = 0.0
  st.player.vy = 0.0
  st.player.vz = 0.0
  st.player.on_ground = false
  st.v3_needs_safe_placement = false
  mc_cam_set_angles(yaw, pitch)
  if st.v3_mode_enabled {
    let ck = chunk_key_from_world_pos(x, z)
    let _ = ensure_v3_chunk_loaded(st, ck.cx, ck.cz)
  }
  true
}

///|
/// Worker-fed v3 streaming poll (`SC3-A-012`): updates `v3_streamer` for the active player chunk,
/// drains evictions, and returns up to `max_count` queued `(cx, cz, residency)` jobs as JSON
/// WITHOUT performing any synchronous main-thread chunk generation.
#export_name("mc_v3_poll_gen_requests")
pub fn mc_v3_poll_gen_requests(max_count : Int32) -> String {
  let st = get_or_init_state()
  if !st.v3_mode_enabled {
    return "[]"
  }
  let ck = chunk_key_from_world_pos(st.player.x, st.player.z)
  let _ = st.v3_streamer.update(ck, st.v3_streamer.settings())
  for skey in st.v3_streamer.drain_pending_evicts(64) {
    let _ = evict_v3_chunk_if_unloaded(st, skey)
  }
  let limit = if max_count > 0 { max_count } else { 4 }
  let reqs = st.v3_streamer.drain_pending_loads(limit)
  let buf = StringBuilder(capacity=256)
  buf.write_char('[')
  for i in 0..<reqs.length() {
    if i > 0 {
      buf.write_char(',')
    }
    let (skey, res) = reqs[i]
    buf.write_string("{\"cx\":")
    write_int(buf, skey.cx)
    buf.write_string(",\"cz\":")
    write_int(buf, skey.cz)
    buf.write_string(",\"residency\":")
    write_json_str(buf, res.to_string())
    buf.write_char('}')
  }
  buf.write_char(']')
  buf.to_string()
}

///|
/// Applies a completed off-thread Web Worker `SC3C` chunk payload into `st.v3_world_chunks`,
/// validating active residency and canonical format, updating `PortalGraph`, marking the chunk
/// loaded, and incrementing `live_worker_gen_completed_count()` (`SC3-A-012`/`A-020`).
#export_name("mc_v3_apply_worker_chunk")
pub fn mc_v3_apply_worker_chunk(
  cx : Int32,
  cz : Int32,
  residency_str : String,
  bytes : Bytes,
) -> String {
  let st = get_or_init_state()
  let residency = match parse_int64_decimal(residency_str) {
    Some(r) => r
    None => return "{\"applied\":false,\"reason\":\"bad_residency\"}"
  }
  let skey : StreamChunkKey = { cx, cz }
  if st.v3_streamer.residency_of(skey) != Some(residency) {
    return "{\"applied\":false,\"reason\":\"stale_residency\"}"
  }
  let canonical_len = 12 + @world.CHUNK_VOXEL_COUNT * 2
  let decoded = if bytes.length() == canonical_len {
    decode_sc3c_canonical_chunk(cx, cz, bytes)
  } else {
    decode_sc3c_worker_chunk(cx, cz, residency, bytes)
  }
  match decoded {
    Err(msg) => {
      let fb_before = st.v3_streamer.fallback_sync_count()
      let requeued = st.v3_streamer.requeue_failed_load(cx, cz, residency, 3)
      let fb_after = st.v3_streamer.fallback_sync_count()
      let status = if requeued {
        "requeued"
      } else if fb_after > fb_before {
        "fallback"
      } else {
        "ignored"
      }
      let buf = StringBuilder(capacity=160)
      buf.write_string("{\"applied\":false,\"requeued\":")
      buf.write_string(if requeued { "true" } else { "false" })
      buf.write_string(",\"status\":")
      write_json_str(buf, status)
      buf.write_string(",\"reason\":")
      write_json_str(buf, msg)
      buf.write_char('}')
      buf.to_string()
    }
    Ok(chunk) => {
      replay_v3_edit_overlay(st, skey, chunk)
      st.v3_world_chunks[skey] = chunk
      update_v3_chunk_portals(st, skey, chunk)
      let marked = st.v3_streamer.mark_loaded(skey, residency)
      if marked {
        let _ = record_worker_gen_completed()
      }
      apply_v3_safe_placement_if_needed(st)
      resolve_v3_mobs_grounding(st, 0.0)
      prune_v3_chunk_cache(st)
      let buf = StringBuilder(capacity=192)
      buf.write_string("{\"applied\":")
      buf.write_string(if marked { "true" } else { "false" })
      buf.write_string(",\"cx\":")
      write_int(buf, cx)
      buf.write_string(",\"cz\":")
      write_int(buf, cz)
      buf.write_string(",\"loaded\":")
      write_int(buf, st.v3_streamer.loaded_count())
      buf.write_string(",\"workerCompletions\":")
      write_int(buf, live_worker_gen_completed_count())
      buf.write_string(",\"renderThreadGenCalls\":")
      write_int(buf, live_render_thread_gen_count())
      buf.write_char('}')
      buf.to_string()
    }
  }
}

///|
/// Requeues a failed off-thread worker chunk load up to 3 retries (`SC3-A-019`).
/// Returns `false` when the residency is stale or retries are exhausted.
#export_name("mc_v3_requeue_gen_request")
pub fn mc_v3_requeue_gen_request(
  cx : Int32,
  cz : Int32,
  residency_str : String,
) -> Bool {
  let st = get_or_init_state()
  match parse_int64_decimal(residency_str) {
    Some(res) => st.v3_streamer.requeue_failed_load(cx, cz, res, 3)
    None => false
  }
}

///|
/// Bounded synchronous fallback step: drains per-chunk retry-exhausted keys from
/// `fallback_sync_queue`, and ONLY drains `pending_loads` when `worker_dead` is true
/// (never flipping the entire world sticky on a single exhausted chunk).
/// Returns JSON `[[cx,cz],...]`.
#export_name("mc_v3_sync_fallback_step")
pub fn mc_v3_sync_fallback_step(
  max_count : Int32,
  worker_dead : Bool,
) -> String {
  let st = get_or_init_state()
  if !st.v3_mode_enabled {
    return "[]"
  }
  let ck = chunk_key_from_world_pos(st.player.x, st.player.z)
  let _ = st.v3_streamer.update(ck, st.v3_streamer.settings())
  for skey in st.v3_streamer.drain_pending_evicts(64) {
    let _ = evict_v3_chunk_if_unloaded(st, skey)
  }
  let limit = if max_count > 0 && max_count <= 2 { max_count } else { 1 }
  let buf = StringBuilder(capacity=96)
  buf.write_char('[')
  let mut count = 0
  for item in st.v3_streamer.drain_fallback_sync_loads(limit) {
    let (skey, res) = item
    let _ = ensure_v3_chunk_loaded(st, skey.cx, skey.cz)
    let _ = st.v3_streamer.mark_loaded(skey, res)
    if count > 0 {
      buf.write_char(',')
    }
    buf.write_char('[')
    write_int(buf, skey.cx)
    buf.write_char(',')
    write_int(buf, skey.cz)
    buf.write_char(']')
    count = count + 1
  }
  if worker_dead && count < limit {
    for item in st.v3_streamer.drain_pending_loads(limit - count) {
      let (skey, res) = item
      let _ = ensure_v3_chunk_loaded(st, skey.cx, skey.cz)
      let _ = st.v3_streamer.mark_loaded(skey, res)
      if count > 0 {
        buf.write_char(',')
      }
      buf.write_char('[')
      write_int(buf, skey.cx)
      buf.write_char(',')
      write_int(buf, skey.cz)
      buf.write_char(']')
      count = count + 1
    }
  }
  if count > 0 {
    apply_v3_safe_placement_if_needed(st)
  }
  buf.write_char(']')
  buf.to_string()
}

///|
/// Returns JSON `[[cx,cz],...]` of all currently loaded resident v3 chunks so
/// re-enabling v3 mode (`v3 -> v2 -> v3`) immediately restores packed subchunk VAOs.
#export_name("mc_v3_resident_chunk_coords")
pub fn mc_v3_resident_chunk_coords() -> String {
  let st = get_or_init_state()
  let buf = StringBuilder(capacity=256)
  buf.write_char('[')
  let mut first = true
  for skey, _ in st.v3_world_chunks {
    if st.v3_streamer.is_loaded(skey) || st.v3_streamer.is_resident(skey) {
      if !first {
        buf.write_char(',')
      }
      first = false
      buf.write_char('[')
      write_int(buf, skey.cx)
      buf.write_char(',')
      write_int(buf, skey.cz)
      buf.write_char(']')
    }
  }
  buf.write_char(']')
  buf.to_string()
}

///|
/// Drains and returns JSON `[[cx,cz],...]` of v3 chunks mutated by mining/placing
/// so `main.js` immediately re-uploads their packed subchunk meshes.
#export_name("mc_v3_drain_dirty_coords")
pub fn mc_v3_drain_dirty_coords() -> String {
  let st = get_or_init_state()
  if st.v3_dirty_chunks.is_empty() {
    return "[]"
  }
  let buf = StringBuilder(capacity=128)
  buf.write_char('[')
  for i in 0..<st.v3_dirty_chunks.length() {
    if i > 0 {
      buf.write_char(',')
    }
    let skey = st.v3_dirty_chunks[i]
    buf.write_char('[')
    write_int(buf, skey.cx)
    buf.write_char(',')
    write_int(buf, skey.cz)
    buf.write_char(']')
  }
  buf.write_char(']')
  st.v3_dirty_chunks.clear()
  buf.to_string()
}

///|
/// Drains and returns JSON `[[cx,cz],...]` of recently evicted v3 chunks so `webgl.js`
/// frees their packed subchunk GPU VAOs/VBOs.
#export_name("mc_v3_drain_evicted_coords")
pub fn mc_v3_drain_evicted_coords() -> String {
  let st = get_or_init_state()
  if st.v3_recent_evicts.is_empty() {
    return "[]"
  }
  let buf = StringBuilder(capacity=128)
  buf.write_char('[')
  for i in 0..<st.v3_recent_evicts.length() {
    if i > 0 {
      buf.write_char(',')
    }
    let skey = st.v3_recent_evicts[i]
    buf.write_char('[')
    write_int(buf, skey.cx)
    buf.write_char(',')
    write_int(buf, skey.cz)
    buf.write_char(']')
  }
  buf.write_char(']')
  st.v3_recent_evicts.clear()
  buf.to_string()
}

///|
/// Resets `v3_alloc_tracker` warmup peak statistics so steady-state B-009
/// measures only warmed production frames (`frame >= 5`).
#export_name("mc_v3_reset_render_alloc_stats")
pub fn mc_v3_reset_render_alloc_stats() -> Unit {
  let st = get_or_init_state()
  st.v3_alloc_tracker.reset_stats()
}

///|
/// Opens the production steady-state render allocation check window (`SC3-B-009`)
/// across live `webgl.js render()` buffer/matrix/entity/gear exports.
#export_name("mc_v3_begin_render_alloc_frame")
pub fn mc_v3_begin_render_alloc_frame() -> Unit {
  let st = get_or_init_state()
  st.v3_alloc_tracker.begin_frame_alloc_check()
}

///|
/// Closes the production steady-state render allocation check window (`SC3-B-009`).
#export_name("mc_v3_end_render_alloc_frame")
pub fn mc_v3_end_render_alloc_frame() -> Bool {
  let st = get_or_init_state()
  st.v3_alloc_tracker.end_frame_alloc_check()
}

///|
/// Toggles live v3 unlimited-world streaming & pending-chunk guard mode.
/// Queues chunks for off-thread worker generation (`mc_v3_poll_gen_requests` -> `mc_v3_apply_worker_chunk`)
/// without synchronous main-thread generation. Places player onto safe dry v3 ground
/// on entry and safely relocates player back to legacy spawn on exit if outside bounds or embedded.
#export_name("mc_v3_enable_mode")
pub fn mc_v3_enable_mode(enabled : Bool) -> String {
  let st = get_or_init_state()
  st.v3_mode_enabled = enabled
  let mut relocated = false
  if st.v3_mode_enabled {
    st.v3_needs_safe_placement = true
    let ck = chunk_key_from_world_pos(st.player.x, st.player.z)
    let _ = st.v3_streamer.update(ck, st.v3_streamer.settings())
    for skey in st.v3_streamer.drain_pending_evicts(64) {
      let _ = evict_v3_chunk_if_unloaded(st, skey)
    }
    apply_v3_safe_placement_if_needed(st)
    resolve_v3_mobs_grounding(st, 0.0)
  } else {
    st.v3_needs_safe_placement = false
    let out_of_bounds = st.player.x < 1.0 ||
      st.player.x >= 111.0 ||
      st.player.z < 1.0 ||
      st.player.z >= 111.0 ||
      st.player.y < 1.0
    let bx = @math.floor(st.player.x).to_int()
    let by = @math.floor(st.player.y + 0.1).to_int()
    let bz = @math.floor(st.player.z).to_int()
    let in_v2_water = !out_of_bounds &&
      st.world.get_block(bx, by, bz) == @world.BLOCK_WATER
    let aabb_collides = !out_of_bounds &&
      v2_player_aabb_collides(st.world, st.player)
    let high_above_v2_ground = if out_of_bounds {
      false
    } else {
      match v2_ground_y_below(st.world, st.player.x, st.player.y, st.player.z) {
        Some(gy) => st.player.y - gy > 1.5
        None => true
      }
    }
    if out_of_bounds || aabb_collides || in_v2_water || high_above_v2_ground {
      st.player.reset_to_spawn(st.world)
      relocated = true
    } else {
      st.player.vy = 0.0
      st.player.fall_distance = 0.0
      st.player.last_landed_fall = 0.0
      st.player.highest_air_y = st.player.y
    }
  }
  let buf = StringBuilder(capacity=256)
  buf.write_string("{\"v3Mode\":")
  buf.write_string(if st.v3_mode_enabled { "true" } else { "false" })
  buf.write_string(",\"relocated\":")
  buf.write_string(if relocated { "true" } else { "false" })
  buf.write_string(",\"x\":")
  write_json_num3(buf, st.player.x)
  buf.write_string(",\"y\":")
  write_json_num3(buf, st.player.y)
  buf.write_string(",\"z\":")
  write_json_num3(buf, st.player.z)
  buf.write_string(",\"resident\":")
  write_int(buf, st.v3_streamer.resident_count())
  buf.write_string(",\"loaded\":")
  write_int(buf, st.v3_streamer.loaded_count())
  buf.write_string(",\"pendingLoads\":")
  write_int(
    buf,
    if st.v3_mode_enabled { st.v3_streamer.pending_load_count() } else { 0 },
  )
  buf.write_string(",\"cached\":")
  write_int(buf, st.v3_world_chunks.length())
  buf.write_char('}')
  buf.to_string()
}

///|
/// Returns true iff signed chunk `(cx, cz)` is currently pending in `st.v3_streamer` (`SC3-A-017`).
#export_name("mc_v3_is_pending")
pub fn mc_v3_is_pending(cx : Int32, cz : Int32) -> Bool {
  let st = get_or_init_state()
  st.v3_streamer.is_pending({ cx, cz })
}

///|
/// Moves the player into any signed chunk `(cx, cz)` (including negative coords and beyond
/// the v2 `7x7` world), generates & loads the target chunk + neighbors, updates `PortalGraph`,
/// and returns JSON telemetry.
#export_name("mc_v3_move_to_chunk")
pub fn mc_v3_move_to_chunk(cx : Int32, cz : Int32) -> String {
  let st = get_or_init_state()
  st.v3_mode_enabled = true
  let wx = cx.to_int64().to_double() * 16.0 + 8.0
  let wz = cz.to_int64().to_double() * 16.0 + 8.0
  st.player.x = wx
  st.player.z = wz
  let target_key : StreamChunkKey = { cx, cz }
  let _ = st.v3_streamer.update(target_key, st.v3_streamer.settings())
  let target_chunk = ensure_v3_chunk_loaded(st, cx, cz)
  if wx < 0.0 || wx >= 112.0 || wz < 0.0 || wz >= 112.0 {
    let surf_y = v3_surface_height_at(st, wx, wz)
    st.player.y = surf_y
    st.player.vy = 0.0
    st.player.on_ground = true
  }
  if st.v3_streamer.residency_of(target_key) is Some(target_res) {
    let _ = st.v3_streamer.mark_loaded(target_key, target_res)
  }
  for item in st.v3_streamer.drain_pending_loads(9) {
    let (skey, res) = item
    let _ = ensure_v3_chunk_loaded(st, skey.cx, skey.cz)
    let _ = st.v3_streamer.mark_loaded(skey, res)
  }
  for skey in st.v3_streamer.drain_pending_evicts(64) {
    let _ = evict_v3_chunk_if_unloaded(st, skey)
  }
  let buf = StringBuilder(capacity=256)
  buf.write_string("{\"cx\":")
  write_int(buf, cx)
  buf.write_string(",\"cz\":")
  write_int(buf, cz)
  buf.write_string(",\"x\":")
  write_json_num3(buf, wx)
  buf.write_string(",\"z\":")
  write_json_num3(buf, wz)
  buf.write_string(",\"pending\":")
  buf.write_string(
    if st.v3_streamer.is_pending(target_key) { "true" } else { "false" },
  )
  buf.write_string(",\"resident\":")
  write_int(buf, st.v3_streamer.resident_count())
  buf.write_string(",\"loaded\":")
  write_int(buf, st.v3_streamer.loaded_count())
  buf.write_string(",\"cached\":")
  write_int(buf, st.v3_world_chunks.length())
  buf.write_string(",\"digest\":")
  write_json_str(buf, target_chunk.canonical_digest())
  buf.write_char('}')
  buf.to_string()
}

///|
/// Runs live `@render_math.visible_subchunks` over `st.v3_portals` from `(cx, cy, cz)`.
#export_name("mc_v3_visible_subchunks")
pub fn mc_v3_visible_subchunks(cx : Int32, cy : Int32, cz : Int32) -> String {
  let st = get_or_init_state()
  let _ = ensure_v3_chunk_loaded(st, cx, cz)
  let eye_x = cx.to_int64().to_double() * 16.0 + 8.0
  let eye_y = cy.to_double() * 16.0 + 8.0
  let eye_z = cz.to_int64().to_double() * 16.0 + 8.0
  let proj = @render_math.Mat4::perspective(1.22, 1.6, 0.1, 256.0)
  let view = @render_math.Mat4::look_at_fps(
    eye_x,
    eye_y,
    eye_z,
    st.player.yaw,
    st.player.pitch,
  )
  let vp = proj.mul(view)
  let frustum = @render_math.Frustum::from_view_proj(vp)
  let vis = @render_math.visible_subchunks(
    st.v3_portals,
    { cx, cy, cz },
    frustum,
  )
  let buf = StringBuilder(capacity=160)
  buf.write_string("{\"camera\":[")
  write_int(buf, cx)
  buf.write_char(',')
  write_int(buf, cy)
  buf.write_char(',')
  write_int(buf, cz)
  buf.write_string("],\"visibleCount\":")
  write_int(buf, vis.length())
  buf.write_string(",\"portalGraphNodes\":")
  write_int(buf, st.v3_portals.states.length())
  buf.write_char('}')
  buf.to_string()
}

///|
/// Returns canonical bytes for v3 chunk `(cx, cz)` for live OPFS/IDB region persistence.
#export_name("mc_v3_chunk_canonical_bytes")
pub fn mc_v3_chunk_canonical_bytes(cx : Int32, cz : Int32) -> Bytes {
  let st = get_or_init_state()
  let chunk = ensure_v3_chunk_loaded(st, cx, cz)
  chunk.canonical_bytes()
}

///|
/// Replaces live v3 chunk `(cx, cz)` from canonical `SC3C` bytes (e.g. Keep Disk conflict resolution),
/// clearing stale `v3_edit_overlay` and `v3_dirty_chunks` entries, updating portals, and bumping `voxel_dirty_gen`.
#export_name("mc_v3_replace_chunk_canonical")
pub fn mc_v3_replace_chunk_canonical(
  cx : Int32,
  cz : Int32,
  bytes : Bytes,
) -> Bool {
  let st = get_or_init_state()
  let skey : StreamChunkKey = { cx, cz }
  match decode_sc3c_canonical_chunk(cx, cz, bytes) {
    Err(_) => false
    Ok(chunk) => {
      st.v3_edit_overlay.remove(skey)
      st.v3_dirty_chunks.retain(fn(k) { k != skey })
      st.v3_world_chunks[skey] = chunk
      update_v3_chunk_portals(st, skey, chunk)
      st.voxel_dirty_gen = st.voxel_dirty_gen + 1
      true
    }
  }
}

///|
/// Checks whether moving to world coordinates `(nx, nz)` would enter a pending v3 chunk (`SC3-A-017`).
#export_name("mc_v3_pending_move_guard")
pub fn mc_v3_pending_move_guard(nx : Double, nz : Double) -> Bool {
  let st = get_or_init_state()
  st.v3_streamer.is_pending(
    chunk_key_from_world_pos(safe_finite(nx), safe_finite(nz)),
  )
}

///|
/// Places or steps a live v3 `AstralForge` at `(bx, by, bz)` for `dt_ms` ms (`SC3-C-002`/`C-012`).
#export_name("mc_v3_forge_place_and_step")
pub fn mc_v3_forge_place_and_step(
  bx : Int32,
  by : Int32,
  bz : Int32,
  dt_ms : Int32,
) -> String {
  let st = get_or_init_state()
  let pos : @survival.BlockPos = { x: bx, y: by, z: bz }
  let forge = match st.v3_forges.get(pos) {
    Some(f) => f
    None => {
      let f = @survival.AstralForge::new()
      st.v3_forges[pos] = f
      f
    }
  }
  if dt_ms > 0 {
    forge.step(dt_ms)
  }
  let buf = StringBuilder(capacity=128)
  buf.write_string("{\"count\":")
  write_int(buf, st.v3_forges.length())
  buf.write_string(",\"progressMs\":")
  write_int(buf, forge.progress_ms)
  buf.write_string(",\"burnLeftMs\":")
  write_int(buf, forge.burn_left_ms)
  buf.write_string(",\"active\":")
  buf.write_string(if forge.burn_left_ms > 0 { "true" } else { "false" })
  buf.write_char('}')
  buf.to_string()
}

///|
/// Toggles a live v3 lunar conduit switch at `(bx, by, bz)` and returns settled network telemetry (`SC3-C-004`/`C-013`).
#export_name("mc_v3_conduit_toggle")
pub fn mc_v3_conduit_toggle(bx : Int32, by : Int32, bz : Int32) -> String {
  let st = get_or_init_state()
  let x64 = bx.to_int64()
  let z64 = bz.to_int64()
  let events = st.v3_conduits.toggle_switch(x64, by, z64)
  let strength = st.v3_conduits.strength_at(x64, by, z64)
  let buf = StringBuilder(capacity=128)
  buf.write_string("{\"events\":")
  write_int(buf, events.length())
  buf.write_string(",\"strength\":")
  write_int(buf, strength)
  buf.write_string(",\"settled\":")
  buf.write_string(if st.v3_conduits.is_settled() { "true" } else { "false" })
  buf.write_char('}')
  buf.to_string()
}
