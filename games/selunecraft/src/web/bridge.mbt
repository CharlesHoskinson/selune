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
const MAX_PITCH : Double = 1.55

///|
const DEFAULT_TOD : Double = 0.25

///|
const TOTAL_WORLD_VOXELS : Int = 602112

///|
priv struct AudioEvent {
  cue : String
  x : Double
  y : Double
  z : Double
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
  rng : @world.Xorshift64
  mut break_held : Bool
  mut open_screen : String
  mut open_pos : @survival.BlockPos?
  mut tick_acc_ms : Int
  mut spawn_grace_ms : Int
  mut has_seen_night : Bool
  audio_queue : Array[AudioEvent]
  mut last_bin_solid : Float32Buf
  mut last_bin_water : Float32Buf
  mut last_bin_glass : Float32Buf
  mut last_bin_cutout : Float32Buf
}

///|
let engine_state : Ref[EngineState?] = { val: None }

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
fn normalize_slot(slot : Int) -> Int {
  let r = slot % 9
  if r < 0 {
    r + 9
  } else {
    r
  }
}

///|
fn write_json_num3(buf : StringBuilder, raw : Double) -> Unit {
  let v = safe_finite(raw)
  let scaled_d = @math.round(v * 1000.0)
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
  let d2 = (frac_part / 10) % 10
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
  buf.write_char('"')
  for i = 0; i < s.length(); i = i + 1 {
    let c = s[i].to_int()
    match c {
      34 => buf.write_string("\\\"")
      92 => buf.write_string("\\\\")
      10 => buf.write_string("\\n")
      13 => buf.write_string("\\r")
      9 => buf.write_string("\\t")
      _ => buf.write_string(s[i:i + 1].to_owned())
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
fn EngineState::push_audio(
  self : EngineState,
  cue : String,
  x : Double,
  y : Double,
  z : Double,
) -> Unit {
  if self.audio_queue.length() < 64 {
    self.audio_queue.push({ cue, x, y, z })
  }
}

///|
fn mine_cue_for_block(block_id : Int) -> String {
  match block_id {
    6 | 7 | 14 | 18 | 20 | 22 | 24 | 25 => "mine_wood"
    10 | 11 | 9 | 21 => "mine_crystal"
    _ => "mine_stone"
  }
}

///|
fn create_engine_state(
  seed : UInt64,
  mode : @survival.GameMode,
  difficulty : @survival.Difficulty,
) -> EngineState {
  let w = @world.World::generate(seed)
  let p = @physics.Player::spawn(w)
  let inv = match mode {
    Creative => @survival.Inventory::new_creative()
    Survival => @survival.Inventory::new_survival_starter()
  }
  let entities = @entities.EntityWorld::new(seed)
  let sky = @survival.SkyState::new(tod=DEFAULT_TOD, lunar_phase=0)
  // Seed a few initial scenic passive mobs in Moonmeadow around spawn
  let _ = entities.run_spawn_pass(w, p, sky)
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
    rng: @world.Xorshift64::new(seed ^ 0x5E10EC2AF7000002UL),
    break_held: false,
    open_screen: "",
    open_pos: None,
    tick_acc_ms: 0,
    spawn_grace_ms: 15000,
    has_seen_night: false,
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
fn player_facing(yaw : Double) -> Int {
  // 0=South(+Z), 1=West(-X), 2=North(-Z), 3=East(+X)
  let sx = @math.sin(yaw)
  let cz = @math.cos(yaw)
  if sx.abs() > cz.abs() {
    if sx > 0.0 { 3 } else { 1 }
  } else if cz >= 0.0 {
    0
  } else {
    2
  }
}

///|
fn count_chunk_solid_blocks(w : @world.World, idx : Int) -> Int {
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
fn selected_slot_info(st : EngineState) -> (Int, String, String, Int, Int, Int) {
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
/// Compiled MoonBit Adaptive 10-Track Soundtrack Director ("The Silk of Seven Stars").
/// Evaluates biome, depth/caverns, crafting screens, twilight/midnight/dawn, and exact
/// EntityWorld hostile proximity at native speed with zero JS entity deserialization.
fn compute_ost_track(st : EngineState) -> (String, String) {
  let p = st.player
  let w = st.world
  let px = @math.floor(p.x).to_int()
  let pz = @math.floor(p.z).to_int()
  let biome_name = @world.biome_at(w.seed, px, pz).name()
  let tod = st.sky.tod
  let is_night = st.sky.is_night()
  if is_night || tod >= 0.56 {
    st.has_seen_night = true
  }
  let track = if st.open_screen == "crafting" || st.open_screen == "furnace" {
    "ost_06_hands_of_silverfire"
  } else if p.y < 18.0 {
    "ost_05_caverns_of_liquid_starlight"
  } else if is_night &&
    (st.entities.has_nearby_hostile(p.x, p.y, p.z, 18.0) ||
    p.x < 10.0 || p.x > 102.0 || p.z < 10.0 || p.z > 102.0) {
    "ost_09_ripples_at_the_edge_of_sleep"
  } else if tod >= 0.44 && tod < 0.58 {
    "ost_07_turning_of_the_eight_moons"
  } else if tod >= 0.58 {
    "ost_08_astral_midnight"
  } else if tod >= 0.0 &&
    tod < 0.12 &&
    (st.has_seen_night ||
    (p.x - 56.5) * (p.x - 56.5) + (p.z - 56.5) * (p.z - 56.5) < 484.0) {
    "ost_10_silver_dawn"
  } else if biome_name == "Starlight Canyon" {
    "ost_04_starlight_canyon"
  } else if biome_name == "Silverpine Highlands" {
    "ost_03_silverpine_highlands"
  } else {
    "ost_02_sunlit_moonmeadow"
  }
  (biome_name, track)
}

///|
fn serialize_hud(st : EngineState) -> String {
  let p = st.player
  let w = st.world
  let v = st.vitals
  let eye_y = p.y + EYE_HEIGHT
  let (dx, dy, dz) = look_dir(p.yaw, p.pitch)
  let ray = @physics.raycast_voxel(w, p.x, eye_y, p.z, dx, dy, dz, RAY_MAX_DIST)
  let slot = normalize_slot(p.selected_slot)
  let (block_id, block_name, sel_key, sel_count, sel_dur, sel_max_dur) = selected_slot_info(st)
  let buf = StringBuilder(capacity=420)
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
  buf.write_string(slot.to_string())
  buf.write_string(",\"blockId\":")
  buf.write_string(block_id.to_string())
  buf.write_string(",\"blockName\":")
  write_json_str(buf, block_name)
  buf.write_string(",\"broken\":")
  buf.write_string(p.blocks_broken.to_string())
  buf.write_string(",\"placed\":")
  buf.write_string(p.blocks_placed.to_string())
  buf.write_string(",\"dirty\":")
  buf.write_string(w.dirty_count().to_string())
  buf.write_string(",\"tod\":")
  write_json_num3(buf, st.sky.tod)
  buf.write_string(",\"hit\":")
  buf.write_string(if ray.hit { "true" } else { "false" })
  buf.write_string(",\"bx\":")
  buf.write_string(ray.bx.to_string())
  buf.write_string(",\"by\":")
  buf.write_string(ray.by.to_string())
  buf.write_string(",\"bz\":")
  buf.write_string(ray.bz.to_string())
  buf.write_string(",\"px\":")
  buf.write_string(ray.px.to_string())
  buf.write_string(",\"py\":")
  buf.write_string(ray.py.to_string())
  buf.write_string(",\"pz\":")
  buf.write_string(ray.pz.to_string())
  buf.write_string(",\"hitBlock\":")
  buf.write_string(ray.block_id.to_string())
  // v2 HUD fields (`design.md` §3)
  buf.write_string(",\"health\":")
  buf.write_string(v.health.to_string())
  buf.write_string(",\"hunger\":")
  buf.write_string(v.hunger.to_string())
  buf.write_string(",\"oxygen\":")
  buf.write_string(v.oxygen.to_string())
  buf.write_string(",\"mode\":")
  write_json_str(buf, st.mode.to_name())
  buf.write_string(",\"difficulty\":")
  write_json_str(buf, st.difficulty.to_name())
  buf.write_string(",\"dead\":")
  buf.write_string(if v.dead { "true" } else { "false" })
  buf.write_string(",\"deathCause\":")
  write_json_str(buf, v.death_cause)
  buf.write_string(",\"lunarPhase\":")
  buf.write_string(st.sky.lunar_phase.to_string())
  buf.write_string(",\"breakStage\":")
  buf.write_string(st.mining.stage.to_string())
  buf.write_string(",\"selectedItem\":")
  write_json_str(buf, sel_key)
  buf.write_string(",\"selectedCount\":")
  buf.write_string(sel_count.to_string())
  buf.write_string(",\"selectedDurability\":")
  buf.write_string(sel_dur.to_string())
  buf.write_string(",\"selectedMaxDurability\":")
  buf.write_string(sel_max_dur.to_string())
  buf.write_string(",\"openScreen\":")
  write_json_str(buf, st.open_screen)
  let (biome_name, ost_track) = compute_ost_track(st)
  buf.write_string(",\"biome\":")
  write_json_str(buf, biome_name)
  buf.write_string(",\"ostTrack\":")
  write_json_str(buf, ost_track)
  buf.write_char('}')
  buf.to_string()
}

///|
fn handle_broken_container_drops(
  st : EngineState,
  broken_id : Int,
  bx : Int,
  by : Int,
  bz : Int,
) -> Unit {
  if broken_id == @world.BLOCK_CHEST {
    let pos : @survival.BlockPos = { x: bx, y: by, z: bz }
    st.entities.spawn_drops(st.chests.remove_and_drop(pos))
    match st.open_pos {
      Some(op) if op == pos => {
        st.open_screen = ""
        st.open_pos = None
      }
      _ => ()
    }
  } else if broken_id == @world.BLOCK_FURNACE {
    let pos : @survival.BlockPos = { x: bx, y: by, z: bz }
    st.entities.spawn_drops(st.furnaces.remove_and_drop(pos))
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
/// v1 export 1: Initialize Creative world from 32-bit `seed` and return HUD JSON.
#export_name("mc_init")
pub fn mc_init(seed : Int) -> String {
  let s64 = seed.to_int64().reinterpret_as_uint64()
  let st = create_engine_state(s64, Creative, Moonmeadow)
  engine_state.val = Some(st)
  serialize_hud(st)
}

///|
/// v2 export 1: Create a new Survival (`mode=0`) or Creative (`mode=1`) world with full 64-bit seed (`SC2-001`, `SC2-010`).
#export_name("mc_new_world")
pub fn mc_new_world(
  seed_hi : Int,
  seed_lo : Int,
  mode : Int,
  difficulty : Int,
) -> String {
  let hi = seed_hi.reinterpret_as_uint().to_uint64()
  let lo = seed_lo.reinterpret_as_uint().to_uint64()
  let s64 = (hi << 32) | lo
  let m = @survival.GameMode::from_int(mode)
  let d = @survival.Difficulty::from_int(difficulty)
  let st = create_engine_state(s64, m, d)
  engine_state.val = Some(st)
  serialize_hud(st)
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
  input_mask : Int,
) -> String {
  let st = get_or_init_state()
  let p = st.player
  let w = st.world
  let clamped_dt = clamp_d(dt, 0.0, MAX_DT)
  let dt_ms = @math.round(clamped_dt * 1000.0).to_int()
  let mask = input_mask & 255
  p.yaw = safe_finite(yaw)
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

  let was_in_water = p.in_water
  if !st.vitals.dead {
    @physics.step_player(
      w,
      p,
      clamped_dt,
      clamp_d(fwd, -1.0, 1.0),
      clamp_d(strafe, -1.0, 1.0),
      clamp_d(vert, -1.0, 1.0),
      jump,
      input_mask=mask,
    )
    if !was_in_water && p.in_water {
      st.push_audio("splash_water", p.x, p.y, p.z)
    }
  }

  // Sky clock (`SC2-013`): continuous 20-min day (or custom time_speed > 0; < 0 pauses)
  let ts = safe_finite(time_speed)
  let paused = dt_ms <= 0 || ts < 0.0
  if !paused {
    if ts > 0.0 {
      st.sky.step(clamped_dt * ts * @survival.DAY_DURATION_S)
    } else {
      st.sky.step(clamped_dt)
    }
  }

  if !paused {
    // Hold-to-break mining (`SC2-009`)
    if st.break_held && !st.vitals.dead {
      let eye_y = p.y + EYE_HEIGHT
      let (dx, dy, dz) = look_dir(p.yaw, p.pitch)
      let ray = @physics.raycast_voxel(w, p.x, eye_y, p.z, dx, dy, dz, RAY_MAX_DIST)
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
      )
      if broken > 0 {
        p.blocks_broken = p.blocks_broken + 1
        handle_broken_container_drops(st, broken, ray.bx, ray.by, ray.bz)
        st.entities.spawn_drops(drops)
        st.push_audio(
          mine_cue_for_block(broken),
          ray.bx.to_double() + 0.5,
          ray.by.to_double() + 0.5,
          ray.bz.to_double() + 0.5,
        )
      }
    } else {
      st.mining.reset()
    }

    // Fixed 50 ms simulation sub-ticks for water spreading & gravity sand (`SC2-011`)
    st.tick_acc_ms = st.tick_acc_ms + dt_ms
    while st.tick_acc_ms >= 50 {
      st.tick_acc_ms = st.tick_acc_ms - 50
      let (_, falls) = w.step_block_updates()
      for ev in falls {
        if !st.entities.spawn_falling_block(ev) {
          w.defer_falling_block(ev)
        }
      }
    }

    // Furnaces tick while world runs (`SC2-008`)
    for entry in st.furnaces.furnaces {
      let (pos, furn) = entry
      if furn.tick(dt_ms, false) {
        let cur_meta = w.get_meta(pos.x, pos.y, pos.z)
        let next_meta = if furn.state == Burning {
          cur_meta | 1
        } else {
          cur_meta & 0xFE
        }
        let _ = w.set_meta(pos.x, pos.y, pos.z, next_meta)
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
      st.entities.spawn_drops(death_drops)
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

    // Living entities, A* mobs, combat, item pickup & falling blocks (`SC2-011`, `SC2-012`)
    let (mob_hurt, hints) = st.entities.step(
      w,
      p,
      st.vitals,
      st.inv,
      entity_mode,
      st.sky,
      dt_ms,
    )
    if mob_hurt && st.vitals.dead {
      // Drop inventory if mob attack killed the player this tick
      let m_drops = if @survival.mode_drops_blocks(st.mode) {
        st.inv.drain_all_as_drops(p.x, p.y + 0.5, p.z)
      } else {
        []
      }
      st.entities.spawn_drops(m_drops)
    }
    for h in hints {
      st.push_audio(h.cue, h.x, h.y, h.z)
    }
  }

  serialize_hud(st)
}

///|
/// v1 export 3: Select hotbar slot `0..8` and return placeable block ID (or 0 for tool/hand).
#export_name("mc_set_slot")
pub fn mc_set_slot(slot : Int) -> Int {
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
/// v1 export 5 (v2 behavior per `design.md` §3):
/// In Creative, breaks instantly and returns broken block ID.
/// In Survival, starts hold-to-break progress instead of instant breaking and returns target block ID.
#export_name("mc_break")
pub fn mc_break() -> Int {
  let st = get_or_init_state()
  if st.vitals.dead {
    return 0
  }
  let p = st.player
  let w = st.world
  let ray = @physics.raycast_player(w, p, RAY_MAX_DIST)
  if !ray.hit || !@world.block_is_breakable(ray.block_id) {
    return 0
  }
  if @survival.mode_instant_break(st.mode) {
    let broken = ray.block_id
    if broken == @world.BLOCK_DOOR {
      w.break_door_pair(ray.bx, ray.by, ray.bz)
    } else {
      let _ = w.set_block(ray.bx, ray.by, ray.bz, @world.BLOCK_AIR)
    }
    p.blocks_broken = p.blocks_broken + 1
    handle_broken_container_drops(st, broken, ray.bx, ray.by, ray.bz)
    st.push_audio(
      mine_cue_for_block(broken),
      ray.bx.to_double() + 0.5,
      ray.by.to_double() + 0.5,
      ray.bz.to_double() + 0.5,
    )
    broken
  } else {
    st.break_held = true
    let _ = @survival.step_mining(
      st.mining,
      w,
      st.inv,
      p.selected_slot,
      st.mode,
      true,
      ray,
      0,
      st.rng,
    )
    ray.block_id
  }
}

///|
/// v1 export 6 (v2 survival consumption & functional block metadata):
/// Places the selected hotbar block; consumes 1 item in Survival, unlimited in Creative (`SC2-001`).
#export_name("mc_place")
pub fn mc_place() -> Int {
  let st = get_or_init_state()
  if st.vitals.dead {
    return 0
  }
  let p = st.player
  let w = st.world
  let ray = @physics.raycast_player(w, p, RAY_MAX_DIST)
  if !ray.hit {
    return 0
  }
  if ray.px == ray.bx && ray.py == ray.by && ray.pz == ray.bz {
    return 0
  }
  if ray.px < 0 ||
    ray.px >= @world.WORLD_W ||
    ray.py < 1 ||
    ray.py >= @world.WORLD_H ||
    ray.pz < 0 ||
    ray.pz >= @world.WORLD_D {
    return 0
  }
  let existing = w.get_block(ray.px, ray.py, ray.pz)
  if existing != @world.BLOCK_AIR && existing != @world.BLOCK_WATER {
    return 0
  }
  let slot = normalize_slot(p.selected_slot)
  let bid = match st.inv.slots[slot] {
    Stack(it, c, _) if c > 0 => it.placeable_block()
    _ =>
      if !@survival.mode_consumes_placed(st.mode) {
        @physics.hotbar_block(slot)
      } else {
        0
      }
  }
  if bid <= 0 {
    return 0
  }
  if @world.block_is_solid(bid) &&
    @physics.voxel_overlaps_player(p, ray.px, ray.py, ray.pz) {
    return 0
  }
  let facing = player_facing(p.yaw)
  let placed_ok = if bid == @world.BLOCK_DOOR {
    w.place_door(ray.px, ray.py, ray.pz, facing)
  } else if bid == @world.BLOCK_CHEST ||
    bid == @world.BLOCK_FURNACE ||
    bid == @world.BLOCK_TORCH {
    w.set_block_with_meta(ray.px, ray.py, ray.pz, bid, (facing & 3) << 4)
  } else {
    w.set_block(ray.px, ray.py, ray.pz, bid)
  }
  if !placed_ok {
    return 0
  }
  if @survival.mode_consumes_placed(st.mode) {
    let _ = st.inv.consume_one(slot)
  }
  p.blocks_placed = p.blocks_placed + 1
  st.push_audio(
    "place_block",
    ray.px.to_double() + 0.5,
    ray.py.to_double() + 0.5,
    ray.pz.to_double() + 0.5,
  )
  bid
}

///|
/// v1 export 7: Return count of dirty chunks awaiting remeshing.
#export_name("mc_dirty_count")
pub fn mc_dirty_count() -> Int {
  get_or_init_state().world.dirty_count()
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
    (mesh.solid.length() + mesh.water.length() + mesh.glass.length() + mesh.cutout.length()) *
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
pub fn mc_pop_chunk_mesh_bin() -> Int {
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
pub fn mc_mesh_buffer(kind : Int) -> Float32Buf {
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
/// v2 export 2: Set hold-to-break input state and return current crack stage (`0..4`, `SC2-009`).
#export_name("mc_set_break_held")
pub fn mc_set_break_held(held : Bool) -> Int {
  let st = get_or_init_state()
  st.break_held = held
  if !held {
    st.mining.reset()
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
pub fn mc_use() -> Int {
  let st = get_or_init_state()
  if st.vitals.dead {
    return 0
  }
  let p = st.player
  let w = st.world
  let ray = @physics.raycast_player(w, p, RAY_MAX_DIST)
  if ray.hit {
    let bid = ray.block_id
    if bid == @world.BLOCK_DOOR {
      if w.toggle_door(ray.bx, ray.by, ray.bz) {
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
      let pos : @survival.BlockPos = { x: ray.bx, y: ray.by, z: ray.bz }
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
      st.open_pos = Some({ x: ray.bx, y: ray.by, z: ray.bz })
      st.push_audio(
        "ui_click",
        ray.bx.to_double() + 0.5,
        ray.by.to_double() + 0.5,
        ray.bz.to_double() + 0.5,
      )
      return bid
    }
    if bid == @world.BLOCK_FURNACE {
      let pos : @survival.BlockPos = { x: ray.bx, y: ray.by, z: ray.bz }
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
  if ray.hit { 0 } else { -1 }
}

///|
/// v2 export 5: Melee attack against the closest mob within 3 blocks (`SC2-012`); returns damage dealt.
#export_name("mc_attack")
pub fn mc_attack() -> Int {
  let st = get_or_init_state()
  if st.vitals.dead {
    return 0
  }
  let slot = normalize_slot(st.player.selected_slot)
  let held = st.inv.slots[slot]
  let (dmg, hint_opt) = st.entities.player_melee_attack(st.player, held)
  match hint_opt {
    Some(h) => st.push_audio(h.cue, h.x, h.y, h.z)
    None => ()
  }
  dmg
}

///|
/// v2 export 6: Return full 36-slot inventory + cursor + 9-slot crafting grid JSON (`SC2-005`).
#export_name("mc_inventory")
pub fn mc_inventory() -> String {
  let st = get_or_init_state()
  let buf = StringBuilder(capacity=1024)
  buf.write_string("{\"slots\":[")
  for i in 0..<@survival.INVENTORY_SLOTS {
    if i > 0 { buf.write_char(',') }
    write_slot_json(buf, st.inv.slots[i])
  }
  buf.write_string("],\"cursor\":")
  write_slot_json(buf, st.inv.cursor)
  buf.write_string(",\"craftGrid\":[")
  for i in 0..<@survival.CRAFT_GRID_SLOTS {
    if i > 0 { buf.write_char(',') }
    write_slot_json(buf, st.inv.craft_grid[i])
  }
  buf.write_string("],\"selected\":")
  buf.write_string(normalize_slot(st.player.selected_slot).to_string())
  buf.write_char('}')
  buf.to_string()
}

///|
/// v2 export 7: Click inventory slot `0..35` or craft grid `36..44` (`button`: 0=left, 1=right; `shift`).
#export_name("mc_inv_click")
pub fn mc_inv_click(slot : Int, button : Int, shift : Bool) -> Int {
  let st = get_or_init_state()
  // If a chest is open and shift-clicking an inventory slot, transfer directly into chest!
  if shift && slot >= 0 && slot < @survival.INVENTORY_SLOTS && st.open_screen == "chest" {
    match st.open_pos {
      Some(pos) => {
        let chest = st.chests.get_or_create(pos)
        if chest.click_slot(@survival.CHEST_SLOTS + slot, st.inv, button, true) {
          st.push_audio("ui_click", st.player.x, st.player.y, st.player.z)
          return 1
        }
        return 0
      }
      None => ()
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
#export_name("mc_drop_selected")
pub fn mc_drop_selected(whole_stack : Bool) -> Int {
  let st = get_or_init_state()
  if st.vitals.dead {
    return 0
  }
  let p = st.player
  let (dx, _, dz) = look_dir(p.yaw, 0.0)
  match st.inv.drop_selected(
    p.selected_slot,
    whole_stack,
    p.x + dx * 1.2,
    p.y + 1.1,
    p.z + dz * 1.2,
  ) {
    Some(drop) => {
      let _ = st.entities.spawn_item(drop)
      drop.count
    }
    None => 0
  }
}

///|
/// v2 export 9: Preview crafting output for 2x2 (`grid_size=2`) or 3x3 (`grid_size=3`) grid, or `""` if none.
#export_name("mc_craft_preview")
pub fn mc_craft_preview(grid_size : Int) -> String {
  let st = get_or_init_state()
  match @survival.craft_preview(st.inv.craft_grid, grid_size) {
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
#export_name("mc_craft_confirm")
pub fn mc_craft_confirm(grid_size : Int) -> Int {
  let st = get_or_init_state()
  let crafted = @survival.craft_confirm(st.inv, grid_size)
  if crafted > 0 {
    st.push_audio("craft_anvil", st.player.x, st.player.y, st.player.z)
  }
  crafted
}

///|
/// v2 export 11: Open Moonstone Chest at `(x, y, z)` and return 27-slot JSON (`SC2-006`).
#export_name("mc_chest_open")
pub fn mc_chest_open(x : Int, y : Int, z : Int) -> String {
  let st = get_or_init_state()
  let pos : @survival.BlockPos = { x, y, z }
  let chest = st.chests.get_or_create(pos)
  st.open_screen = "chest"
  st.open_pos = Some(pos)
  let buf = StringBuilder(capacity=512)
  buf.write_string("{\"pos\":[")
  buf.write_string(x.to_string())
  buf.write_char(',')
  buf.write_string(y.to_string())
  buf.write_char(',')
  buf.write_string(z.to_string())
  buf.write_string("],\"slots\":[")
  for i in 0..<@survival.CHEST_SLOTS {
    if i > 0 { buf.write_char(',') }
    write_slot_json(buf, chest.slots[i])
  }
  buf.write_string("]}")
  buf.to_string()
}

///|
/// v2 export 12: Click slot inside currently open Moonstone Chest (`0..26` chest, `27..62` player inv).
#export_name("mc_chest_click")
pub fn mc_chest_click(slot : Int, button : Int, shift : Bool) -> Int {
  let st = get_or_init_state()
  match st.open_pos {
    Some(pos) => {
      let chest = st.chests.get_or_create(pos)
      if chest.click_slot(slot, st.inv, button, shift) {
        st.push_audio("ui_click", st.player.x, st.player.y, st.player.z)
        1
      } else {
        0
      }
    }
    None => 0
  }
}

///|
/// v2 export 13: Open/query Silverfire Furnace at `(x, y, z)` and return state JSON (`SC2-008`).
#export_name("mc_furnace_state")
pub fn mc_furnace_state(x : Int, y : Int, z : Int) -> String {
  let st = get_or_init_state()
  let pos : @survival.BlockPos = { x, y, z }
  let furn = st.furnaces.get_or_create(pos)
  st.open_screen = "furnace"
  st.open_pos = Some(pos)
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
/// v2 export 14: Click slot in currently open Silverfire Furnace (`0=in, 1=fuel, 2=out, 3..38=inv`).
#export_name("mc_furnace_click")
pub fn mc_furnace_click(slot : Int, button : Int, shift : Bool) -> Int {
  let st = get_or_init_state()
  match st.open_pos {
    Some(pos) => {
      let furn = st.furnaces.get_or_create(pos)
      if furn.click_slot(slot, st.inv, button, shift) {
        st.push_audio("ui_click", st.player.x, st.player.y, st.player.z)
        1
      } else {
        0
      }
    }
    None => 0
  }
}

///|
/// v2 export 15: Close active chest/crafting/furnace screen, returning crafting grid & cursor items safely.
#export_name("mc_close_container")
pub fn mc_close_container() -> Unit {
  let st = get_or_init_state()
  let overflow = st.inv.return_craft_and_cursor(
    st.player.x,
    st.player.y + 0.5,
    st.player.z,
  )
  st.entities.spawn_drops(overflow)
  st.open_screen = ""
  st.open_pos = None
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
    if i > 0 { buf.write_char(',') }
    let ev = st.audio_queue[i]
    buf.write_string("{\"cue\":")
    write_json_str(buf, ev.cue)
    buf.write_string(",\"x\":")
    write_json_num3(buf, ev.x)
    buf.write_string(",\"y\":")
    write_json_num3(buf, ev.y)
    buf.write_string(",\"z\":")
    write_json_num3(buf, ev.z)
    buf.write_char('}')
  }
  buf.write_char(']')
  st.audio_queue.clear()
  buf.to_string()
}

///|
/// v2 export 19: Respawn player at Moonstone Shrine with 20 health, 20 hunger, 10 oxygen (`SC2-004`).
/// Clears nearby hostiles around the shrine, grants spawn grace, and ensures a starter sword in Survival.
#export_name("mc_respawn")
pub fn mc_respawn() -> String {
  let st = get_or_init_state()
  st.vitals.respawn(st.player, st.world)
  st.mining.reset()
  st.break_held = false
  st.spawn_grace_ms = 12000
  let _ = st.entities.clear_hostiles_near(56.5, 56.5, 20.0)
  if st.mode == Survival {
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
fn clamp_bench_n(iterations : Int) -> Int {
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
pub fn mc_bench_raycast(n : Int) -> Int {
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
    let r = @physics.raycast_voxel(w, eye_x, eye_y, eye_z, dx, dy, dz, RAY_MAX_DIST)
    if r.hit {
      hits = hits + 1
    }
  }
  hits
}

///|
/// v1 export 10: Micro-bench swept-AABB physics steps on a cloned player.
#export_name("mc_bench_step")
pub fn mc_bench_step(n : Int) -> Int {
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
    let fwd = if (i / 32) % 2 == 0 { 0.5 } else { -0.5 }
    @physics.step_player(w, sim_p, 0.016, fwd, 0.0, 0.0, i % 60 == 0)
    acc = acc + sim_p.x
  }
  if acc.is_nan() { 0 } else { count }
}

///|
/// v1 export 11: Micro-bench chunk meshing for chunk `(cx, cz)`.
#export_name("mc_bench_mesh")
pub fn mc_bench_mesh(cx : Int, cz : Int) -> Int {
  let st = get_or_init_state()
  if cx < 0 || cx >= @world.WORLD_CHUNKS_X || cz < 0 || cz >= @world.WORLD_CHUNKS_Z {
    return 0
  }
  let idx = @world.World::chunk_index(cx, cz)
  @mesher.mesh_chunk(st.world, idx).quad_count
}

///|
/// v1 export 12: Combined MoonBit micro-benchmark without mutating live player state.
#export_name("mc_bench_tick")
pub fn mc_bench_tick(iterations : Int) -> String {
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
