///|
/// SelûneCraft v3 100% Pure-MoonBit Application Orchestrator (`SWB3-065`, `SWB3-070`, `SWB3-071`).
/// Pure MoonBit across all targets (zero inline JS FFI anywhere in `games/selunecraft/src/web_v3/`).
/// Wires ALL 8 `web_v3` subsystems (`atlas`, `hud`, `shell`, `render`, `audio`, `storage`,
/// `worker`, `worker_entry`) + `@scweb` game engine + Jenevelle v3 browser ports
/// (`BrowserCanvasPort`, `BrowserWebGL2Port`, `BrowserWebAudioPort`, `BrowserMediaDeckPort`,
/// `BrowserOpfsPort`, `BrowserIndexedDb`, `BrowserWorkerPort`, `StagingArena`).

///|
pub const APP_V3_WORKER_URL : String = "./selunecraft_worker_mbt.mjs?v=20261205v3"

///|
pub const APP_V3_WORKER_DIGEST : String = "selunecraft-v3-worker-entry"

///|
pub const APP_V3_GEN_VERSION : Int = 1

///|
const SAVE_STORAGE_KEY : String = "selunecraft_v3_last_save"

///|
const ARENA_VP_MAT_OFFSET : Int = 256

///|
const ARENA_INV_VP_MAT_OFFSET : Int = 320

///|
/// Target-agnostic assembled v3 application core for deterministic 3-target verification.
pub struct AppV3Core {
  shell : @shell_v3.ShellV3
  renderer : @render_v3.RendererV3
  audio : @audio_v3.SelunecraftAudioEngine[@webaudio.MockWebAudioPort, @webaudio.MockMediaDeckPort]
  storage_store : @storage_v3.V3RegionStore[@opfs.MockOpfsPort, @idb.MockIndexedDbPort]
  storage_session : @storage_v3.V3HydrationSession[@opfs.MockOpfsPort, @idb.MockIndexedDbPort]
  worker_client : @worker_v3.V3WorkerClient
  mock_canvas : @canvas.MockCanvasPort
  mock_gl : @webgl2.MockWebGL2
  mock_worker : @jworker.MockWorkerPort
}

///|
/// Assembles all 8 `web_v3` subsystems over deterministic mock ports for 3-target verification.
pub fn AppV3Core::new_mock(
  world_id? : String = "sc3-mock-world",
) -> Result[AppV3Core, String] {
  let shell = match
    @shell_v3.ShellV3::new_headless(
      css_width=1280,
      css_height=720,
      dpr=1.0,
      arena_bytes=1048576,
    ) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let mock_canvas = @canvas.MockCanvasPort::new()
  match shell.bootstrap(mock_canvas) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let mock_gl = @webgl2.MockWebGL2::new()
  let renderer = match
    @render_v3.RendererV3::init(mock_gl, shell.arena(), 1280, 720) {
    Ok(r) => r
    Err(_) => return Err("renderer init failed")
  }
  let audio = @audio_v3.SelunecraftAudioEngine::new(
    @webaudio.MockWebAudioPort::new(),
    @webaudio.MockMediaDeckPort::new(),
  )
  let mock_opfs_cluster = @opfs.MockOpfsCluster::new()
  let store = @storage_v3.V3RegionStore::new(
    mock_opfs_cluster.open_handle("mock-app"),
    @idb.MockIndexedDbPort::new(),
  )
  let session = @storage_v3.V3HydrationSession::new(store, world_id)
  let mock_worker = @jworker.MockWorkerPort::new(auto_handshake=true)
  let worker_cfg : @jworker.WorkerModuleConfig = {
    pinned_url: APP_V3_WORKER_URL,
    expected_digest: APP_V3_WORKER_DIGEST,
    abi_version: @jworker.WORKER_ABI_VERSION,
    schema_version: @jworker.WORKER_SCHEMA_VERSION,
  }
  let worker_client = @worker_v3.V3WorkerClient::new(mock_worker, worker_cfg)
  match worker_client.start() {
    Ok(_) => ()
    Err(_) => return Err("worker start failed")
  }
  Ok({
    shell,
    renderer,
    audio,
    storage_store: store,
    storage_session: session,
    worker_client,
    mock_canvas,
    mock_gl,
    mock_worker,
  })
}

///|
/// Live 100% pure-MoonBit browser runtime holding all Jenevelle v3 browser ports and `web_v3` subsystems.
pub struct LiveBrowserApp {
  shell : @shell_v3.ShellV3
  canvas_port : @canvas.BrowserCanvasPort
  gl_port : @webgl2.BrowserWebGL2Port
  renderer : @render_v3.RendererV3
  atlas : @atlas_v3.AtlasV3
  hud : @hud_v3.HudState
  opfs_port : @opfs.BrowserOpfsPort
  idb_port : @idb.BrowserIndexedDb
  store : @storage_v3.V3RegionStore[@opfs.BrowserOpfsPort, @idb.BrowserIndexedDb]
  session : @storage_v3.V3HydrationSession[@opfs.BrowserOpfsPort, @idb.BrowserIndexedDb]
  worker_port : @jworker.BrowserWorkerPort
  worker_client : @worker_v3.V3WorkerClient
  audio_port : @webaudio.BrowserWebAudioPort
  media_port : @webaudio.BrowserMediaDeckPort
  audio : @audio_v3.SelunecraftAudioEngine[@webaudio.BrowserWebAudioPort, @webaudio.BrowserMediaDeckPort]
  mut world_id : String
  mut world_seed_lo : Int
  mut world_seed_hi : Int
  mut world_seed : UInt64
  mut store_open : Bool
  mut world_storage_ready : Bool
  world_ready_waiters : Array[() -> Unit]
  mut hydration_epoch : Int
  mut in_flight_hydrations : Int
  mut pending_persists : Int
  persist_waiters : Array[() -> Unit]
  mut retry_timer_id : Int
  mut last_persist_unsaved : Bool
  mut worker_started : Bool
  mut playing : Bool
  mut world_entered_or_loaded : Bool
  mut v3_enabled : Bool
  mut last_raw_state : String
  mut cam_x : Double
  mut cam_y : Double
  mut cam_eye_y : Double
  mut cam_z : Double
  mut cam_yaw : Double
  mut cam_pitch : Double
  mut cur_tod : Double
  mut cur_lunar : Int
  mut cur_daylight : Double
  mut cur_in_water : Bool
  mut cur_pending_loads : Int
  mut aspect : Double
  mut time_sec : Double
  mut last_ts : Double
  mut warmed_frames : Int
  mut alloc_reset_done : Bool
  mut pump_timer_id : Int
  mut key_w : Bool
  mut key_s : Bool
  mut key_a : Bool
  mut key_d : Bool
  mut key_space : Bool
  mut key_shift : Bool
  mut key_ctrl : Bool
  mut key_c : Bool
  mut key_i : Bool
  mut key_j : Bool
  mut key_k : Bool
  mut key_l : Bool
  mut break_held : Bool
  mut has_entered_once : Bool
  mut lock_state : String
  mut raw_unsupported_latched : Bool
  mut lock_attempt_id : Int
  mut active_lock_request_id : Int
  mut active_lock_epoch : Int
  mut pending_promise_token : Int
  mut pending_void_lock : Bool
  mut void_lock_abandoned_until_settled : Bool
  mut lock_timeout_id : Int
  mut lock_call_count : Int
  mut escape_cooldown_until_ms : Double
  mut escape_pause_guard_until_ms : Double
  mut programmatic_exit_in_flight : Bool
  mut timed_out_lock_exit_pending : Bool
  mut was_dom_locked : Bool
  mut last_release_reason : String
  mut zombie_suspected : Bool
  mut needs_recovery_gesture : Bool
  mut zombie_detections : Int
  mut recovery_count : Int
  mut suppress_pointer_up_action : Bool
  mut lock_confirmed_at_ms : Double
  mut lock_grace_until_ms : Double
  mut first_nonzero_guard_pending : Bool
  mut last_locked_client_x : Double
  mut last_locked_client_y : Double
  mut has_last_locked_client : Bool
  mut zero_rel_stream_start_ms : Double
  mut input_epoch : Int
  mut frame_seq : Int
  mut focused_settings_input : String
  mut prev_modal_open : Bool
  mut in_sync_user_gesture : Bool
  mut last_w_press_ms : Double
  mut double_tap_sprint_active : Bool
  mut has_active_pointer : Bool
  mut active_pointer_id : Int
  mut active_pointer_button : Int
  mut active_pointer_epoch : Int
  mut active_pointer_had_buttons : Bool
  mut pointer_captured : Bool
  mut drag_engaged : Bool
  mut last_drag_x : Double
  mut last_drag_y : Double
  mut drag_total_dist : Double
  mut unlocked_mine_timer_id : Int
  mut unlocked_mine_started : Bool
  mut active_press_kind : String
  mut unwrapped_yaw : Double
  mut last_wrapped_yaw : Double
  mut has_last_wrapped_yaw : Bool
  mut last_sample_ms : Double
  mut last_eligible_look_ms : Double
  mut last_pointer_look_ms : Double
  mut stall_timer_start_ms : Double
  mut stall_hint_visible : Bool
  mut prev_step_x : Double
  mut prev_step_y : Double
  mut prev_step_z : Double
  mut has_prev_step_pos : Bool
  mut last_horiz_step : Double
  mut last_est_vy : Double
  mut last_step_dt_sec : Double
  mut cur_on_ground : Bool
  mut prev_on_ground : Bool
  mut cur_ground_block : Int
  mut cur_sky_light : Int
  mut cur_hit_block : Int
  mut last_amb_update_sec : Double
  mut cur_creative : Bool
  mut cur_slot : Int
  mut cur_held_block_id : Int
  mut cur_held_gear_id : Int
  mut cur_held_item_label : String
  mut cur_held_top : Int
  mut cur_held_side : Int
  mut cur_held_bottom : Int
  mut swing_progress : Double
  mut idle_tod_frames : Int
  mut cur_hit : Bool
  mut cur_hit_bx : Int
  mut cur_hit_by : Int
  mut cur_hit_bz : Int
  mut cur_broken : Int
  mut cur_placed : Int
  mut fps_frames : Int
  mut fps_accum_ms : Double
  mut hud_last_fps : Int
  mut hud_last_chunks : Int
  mut hud_last_quads : Int
  mut hud_last_sky : String
  mut hud_last_lunar : Int
  mut hud_last_mode : String
  mut hud_last_broken : Int
  mut hud_last_placed : Int
  mut hud_last_pos : String
  mut hud_last_target : String
  mut cur_health : Int
  mut cur_hunger : Int
  mut cur_oxygen : Int
  mut cur_dead : Bool
  mut cur_death_cause : String
  mut hud_last_health : Int
  mut hud_last_hunger : Int
  mut hud_last_oxygen : Int
  mut hud_last_in_water : Bool
  mut hud_last_creative : Bool
  mut hud_last_dead : Bool
  mut hud_last_biome : String
  mut hud_last_crosshair_hidden : Bool
  mut hud_mining_bar_visible : Bool
  mut hurt_timer_id : Int
  mut hud_last_journey_title : String
  mut hud_last_journey_hint : String
  mut hud_last_journey_dist : String
  mut hud_last_journey_bearing : String
  mut vitals_change_gen : Int
  mut last_dirty_gen : Int
  /// Chapter number of the engine's adaptive track at the last frame (-1 = not seen yet).
  mut last_scanned_ost_num : Int
  mut active_screen : String
  mut container_x : Int
  mut container_y : Int
  mut container_z : Int
  mut bench_open : Bool
  mut fly_enabled : Bool
  mut pending_fly_toggle : Bool
  mut selected_mode_creative : Bool
  mut selected_difficulty : Int
  mut mouse_sensitivity : Double
  mut fov_deg : Double
  mut render_dist : Double
  mut invert_y : Bool
  mut vol_master : Double
  mut vol_music : Double
  mut vol_ambience : Double
  mut vol_sfx : Double
  mut audio_unlocked : Bool
  mut audio_muted : Bool
  mut hud_last_audio_prompt : Bool
  mut ost_adaptive : Bool
  mut ost_index : Int
  mut cur_ost_track : String
  mut toast_timer_id : Int
  /// Set by the Snap button or F9; the next rendered frame is saved and the flag cleared.
  mut pending_debug_snap : Bool
  mut last_reseed_press_ms : Double
  mut glb_manifest_loaded : Bool
  mut glb_parsed_count : Int
  mut glb_error_count : Int
  mut glb_expected_count : Int
  mut context_restore_errors : Int
  mut perf_menu_open : Bool
  mut perf_ring_idx : Int
  mut perf_ring_count : Int
  mut perf_last_dom_ms : Double
  mut perf_last_draws : Int
  mut perf_gpu_label : String
  mut bench_running : Bool
  mut bench_count : Int
  mut bench_peak_heap_kib : Int
  mut bench_completed : Bool
  mut bench_completed_samples : Int
  mut bench_avg_fps : Double
  mut bench_low_fps : Double
  mut bench_p95_ms : Double
  mut bench_p99_ms : Double
  mut bench_max_frame_allocs : Int
  mut perf_last_bench_report : String
}

///|
/// Preallocated column-major 4x4 matrix scratch (`V_inv` and `P_inv` = 32 doubles, zero per-frame allocs).
let mat_scratch : FixedArray[Double] = FixedArray::make(48, 0.0)

///|
/// Computes column-major `viewProj` and exact analytical `invViewProj` in pure MoonBit
/// directly into `StagingArena` (`ARENA_VP_MAT_OFFSET`, `ARENA_INV_VP_MAT_OFFSET`) with ZERO allocations.
fn write_camera_matrices_into_arena(
  arena : @arena.StagingArena,
  eye_x : Double,
  eye_y : Double,
  eye_z : Double,
  yaw : Double,
  pitch : Double,
  fov_deg : Double,
  aspect : Double,
) -> Unit {
  let cp = @math.cos(pitch)
  let sp = @math.sin(pitch)
  let sy = @math.sin(yaw)
  let cy = @math.cos(yaw)
  // Forward = (sy*cp, sp, cy*cp), z = -forward
  let zx = -(sy * cp)
  let zy = -sp
  let zz = -(cy * cp)
  // x = normalize(up x z) where up = (0, 1, 0) => (zz, 0, -zx)
  let mut xx = zz
  let mut xy = 0.0
  let mut xz = -zx
  let xlen = (xx * xx + xz * xz).sqrt()
  if xlen > 1.0e-12 {
    xx = xx / xlen
    xz = xz / xlen
  } else {
    xx = 1.0
    xy = 0.0
    xz = 0.0
  }
  // y = z x x
  let yx = zy * xz - zz * xy
  let yy = zz * xx - zx * xz
  let yz = zx * xy - zy * xx

  let tx = -(xx * eye_x + xy * eye_y + xz * eye_z)
  let ty = -(yx * eye_x + yy * eye_y + yz * eye_z)
  let tz = -(zx * eye_x + zy * eye_y + zz * eye_z)

  let near = 0.08
  let far = 260.0
  let fovy = fov_deg * (@math.PI / 180.0)
  let f = 1.0 / @math.tan(fovy * 0.5)
  let safe_aspect = if aspect > 0.01 { aspect } else { 1.7777 }
  let p00 = f / safe_aspect
  let p11 = f
  let nf = 1.0 / (near - far)
  let p22 = (far + near) * nf
  let p23 = 2.0 * far * near * nf

  // VP = P * V (column-major):
  // col 0: (p00*xx, p11*yx, p22*zx, -zx)
  // col 1: (p00*xy, p11*yy, p22*zy, -zy)
  // col 2: (p00*xz, p11*yz, p22*zz, -zz)
  // col 3: (p00*tx, p11*ty, p22*tz + p23, -tz)
  mat_scratch[0] = p00 * xx
  mat_scratch[1] = p11 * yx
  mat_scratch[2] = p22 * zx
  mat_scratch[3] = -zx
  mat_scratch[4] = p00 * xy
  mat_scratch[5] = p11 * yy
  mat_scratch[6] = p22 * zy
  mat_scratch[7] = -zy
  mat_scratch[8] = p00 * xz
  mat_scratch[9] = p11 * yz
  mat_scratch[10] = p22 * zz
  mat_scratch[11] = -zz
  mat_scratch[12] = p00 * tx
  mat_scratch[13] = p11 * ty
  mat_scratch[14] = p22 * tz + p23
  mat_scratch[15] = -tz

  for i = 0; i < 16; i = i + 1 {
    let _ = arena.write_f32(
      ARENA_VP_MAT_OFFSET + i * 4,
      Float::from_double(mat_scratch[i]),
    )
  }

  // Exact analytical invViewProj = V^-1 * P^-1
  // P^-1 non-zero entries:
  //   ip00 = 1/p00, ip11 = 1/p11, ip23 = -1, ip32 = 1/p23, ip33 = p22/p23
  // V^-1 columns:
  //   c0 = (xx, xy, xz, 0), c1 = (yx, yy, yz, 0), c2 = (zx, zy, zz, 0), c3 = (eye_x, eye_y, eye_z, 1)
  let ip00 = 1.0 / p00
  let ip11 = 1.0 / p11
  let ip32 = 1.0 / p23
  let ip33 = p22 / p23

  // col 0 = V^-1 * (ip00, 0, 0, 0)
  mat_scratch[16] = xx * ip00
  mat_scratch[17] = xy * ip00
  mat_scratch[18] = xz * ip00
  mat_scratch[19] = 0.0
  // col 1 = V^-1 * (0, ip11, 0, 0)
  mat_scratch[20] = yx * ip11
  mat_scratch[21] = yy * ip11
  mat_scratch[22] = yz * ip11
  mat_scratch[23] = 0.0
  // col 2 = V^-1 * (0, 0, 0, ip32)
  mat_scratch[24] = eye_x * ip32
  mat_scratch[25] = eye_y * ip32
  mat_scratch[26] = eye_z * ip32
  mat_scratch[27] = ip32
  // col 3 = V^-1 * (0, 0, -1, ip33)
  mat_scratch[28] = -zx + eye_x * ip33
  mat_scratch[29] = -zy + eye_y * ip33
  mat_scratch[30] = -zz + eye_z * ip33
  mat_scratch[31] = ip33

  for i = 0; i < 16; i = i + 1 {
    let _ = arena.write_f32(
      ARENA_INV_VP_MAT_OFFSET + i * 4,
      Float::from_double(mat_scratch[16 + i]),
    )
  }
}

///|
fn parse_u64_simple(s : String) -> UInt64 {
  let mut acc : UInt64 = 0UL
  for i = 0; i < s.length(); i = i + 1 {
    let c = s[i].to_int()
    if c >= 48 && c <= 57 {
      acc = acc * 10UL + (c - 48).to_uint64()
    }
  }
  acc
}

///|
fn parse_int_or(s : String, fallback : Int) -> Int {
  if s.length() == 0 {
    return fallback
  }
  let mut neg = false
  let mut start = 0
  if s[0].to_int() == 45 {
    neg = true
    start = 1
  }
  let mut acc = 0
  let mut any = false
  for i = start; i < s.length(); i = i + 1 {
    let c = s[i].to_int()
    if c >= 48 && c <= 57 {
      acc = acc * 10 + (c - 48)
      any = true
    } else {
      break
    }
  }
  if !any {
    fallback
  } else if neg {
    -acc
  } else {
    acc
  }
}

///|
fn floor_div_16(x : Double) -> Int {
  let f = x / 16.0
  let i = f.to_int()
  if f < i.to_double() {
    i - 1
  } else {
    i
  }
}

///|
fn json_num_or(obj : Map[String, @json.Json], key : String, def : Double) -> Double {
  match obj.get(key) {
    Some(Number(v, ..)) => v
    _ => def
  }
}

///|
fn json_bool_or(obj : Map[String, @json.Json], key : String, def : Bool) -> Bool {
  match obj.get(key) {
    Some(True) => true
    Some(False) => false
    _ => def
  }
}

///|
///|
fn block_display_name(id : Int) -> String {
  match id {
    1 => "Grass"
    2 => "Dirt"
    3 => "Stone"
    4 => "Sand"
    5 => "Water"
    6 => "Oak Wood"
    7 => "Oak Leaves"
    8 => "Moon Marble"
    9 => "Ice"
    10 => "Moonstone Ore"
    11 => "Astral Crystal"
    12 => "Bedrock"
    13 => "Cobblestone"
    14 => "Oak Planks"
    15 => "Silver Ore"
    16 => "Gravel"
    17 => "Glass"
    18 => "Crafting Table"
    19 => "Silverfire Furnace"
    20 => "Moonstone Chest"
    21 => "Torch"
    22 => "Oak Log"
    23 => "Snow"
    24 => "Mossy Stone"
    25 => "Prismarine"
    26 => "Terracotta"
    27 => "Sandstone"
    28 => "Starroot"
    29 => "Moonflower"
    30 => "Glow Moss"
    31 => "Silverfire Lantern"
    _ => "Block"
  }
}

///|
fn sky_phase_label(tod : Double) -> String {
  if tod < 0.06 || tod >= 0.94 {
    "DAWN"
  } else if tod < 0.44 {
    "DAY"
  } else if tod < 0.54 {
    "DUSK"
  } else if tod >= 0.68 && tod <= 0.82 {
    "ASTRAL MIDNIGHT"
  } else {
    "NIGHT"
  }
}

///|
fn lunar_phase_label(phase : Int) -> String {
  match phase & 7 {
    0 => "New Moon"
    1 => "Waxing Crescent"
    2 => "First Quarter"
    3 => "Waxing Gibbous"
    4 => "Full Selûne"
    5 => "Waning Gibbous"
    6 => "Last Quarter"
    _ => "Waning Crescent"
  }
}

///|
fn hotbar_slot_label(slot : Int) -> String {
  match slot {
    0 => "Grass"
    1 => "Stone"
    2 => "Dirt"
    3 => "Oak Wood"
    4 => "Oak Planks"
    5 => "Moon Marble"
    6 => "Glass"
    7 => "Torch"
    _ => "Astral Crystal"
  }
}

///|
/// Resolves the effective held 3D block ID (`Seat 1 F8` / `Seat 2 C.4 P2`):
/// - Held 3D gear (`gear_id > 0`) uses its GLB viewmodel -> `0`.
/// - Placeable blocks (`blk_id > 0`) render their true 3D block -> `blk_id`.
/// - Non-block items occupying the selected slot (`sel_count > 0 || sel_key != ""`, e.g. `Stick`)
///   render the clean hand/non-block viewmodel -> `0` (never a fake Creative Grass cube).
/// - Truly empty Creative hotbar slots fall back to `hotbar_slot_block_id(cur_slot)`.
fn resolve_effective_held_block_id(
  gear_id : Int,
  blk_id : Int,
  sel_key : String,
  sel_count : Int,
  cur_creative : Bool,
  cur_slot : Int,
) -> Int {
  if gear_id > 0 {
    0
  } else if blk_id > 0 {
    blk_id
  } else if sel_count > 0 || sel_key.length() > 0 {
    0
  } else if cur_creative {
    hotbar_slot_block_id(cur_slot)
  } else {
    0
  }
}

///|
fn hotbar_slot_block_id(slot : Int) -> Int {
  match slot {
    0 => 1
    1 => 3
    2 => 2
    3 => 6
    4 => 7
    5 => 10
    6 => 8
    7 => 9
    _ => 11
  }
}

///|
fn gear_glb_key_for_id(id : Int) -> String {
  match id {
    1 => "wood_pickaxe"
    2 => "wood_axe"
    3 => "wood_shovel"
    4 => "wood_sword"
    5 => "stone_pickaxe"
    6 => "stone_axe"
    7 => "stone_shovel"
    8 => "stone_sword"
    9 => "moonsteel_pickaxe"
    10 => "moonsteel_axe"
    11 => "moonsteel_shovel"
    12 => "moonsteel_sword"
    13 => "silverfire_pickaxe"
    14 => "silverfire_axe"
    15 => "silverfire_shovel"
    16 => "silverfire_sword"
    17 => "torch"
    18 => "moonberry"
    _ => ""
  }
}

///|
fn gear_id_is_sword(id : Int) -> Bool {
  id == 4 || id == 8 || id == 12 || id == 16
}

///|
fn gear_id_emissive(id : Int) -> Double {
  if id == 17 {
    0.52
  } else if id >= 13 && id <= 16 {
    0.30
  } else if id >= 9 && id <= 12 {
    0.16
  } else {
    0.08
  }
}

///|
fn held_tiles_for_block_or_slot(block_id : Int, slot : Int) -> (Int, Int, Int) {
  let bid = if block_id > 0 { block_id } else { hotbar_slot_block_id(slot) }
  let meta = @atlas_v3.face_meta(bid)
  let side = if meta.side >= 0 && meta.side < @atlas_v3.TOTAL_TILES {
    meta.side
  } else {
    3
  }
  let top = if meta.top >= 0 && meta.top < @atlas_v3.TOTAL_TILES {
    meta.top
  } else {
    side
  }
  let bottom = if meta.bottom >= 0 && meta.bottom < @atlas_v3.TOTAL_TILES {
    meta.bottom
  } else {
    side
  }
  (top, side, bottom)
}

///|
fn LiveBrowserApp::any_input_active(self : LiveBrowserApp) -> Bool {
  self.key_w ||
  self.key_s ||
  self.key_a ||
  self.key_d ||
  self.key_space ||
  self.key_shift ||
  self.key_ctrl ||
  self.key_c ||
  self.key_i ||
  self.key_j ||
  self.key_k ||
  self.key_l ||
  self.break_held ||
  self.drag_engaged
}

///|
fn LiveBrowserApp::set_key_state(
  self : LiveBrowserApp,
  code : String,
  down : Bool,
) -> Unit {
  match code {
    "KeyW" | "ArrowUp" => self.key_w = down
    "KeyS" | "ArrowDown" => self.key_s = down
    "KeyA" | "ArrowLeft" => self.key_a = down
    "KeyD" | "ArrowRight" => self.key_d = down
    "Space" => self.key_space = down
    "ShiftLeft" | "ShiftRight" => self.key_shift = down
    "KeyI" => self.key_i = down
    "KeyJ" => self.key_j = down
    "KeyK" => self.key_k = down
    "KeyL" => self.key_l = down
    _ => ()
  }
}

///|
fn LiveBrowserApp::clear_keys(self : LiveBrowserApp) -> Unit {
  self.key_w = false
  self.key_s = false
  self.key_a = false
  self.key_d = false
  self.key_space = false
  self.key_shift = false
  self.key_ctrl = false
  self.key_c = false
  self.key_i = false
  self.key_j = false
  self.key_k = false
  self.key_l = false
  self.drag_engaged = false
  if self.break_held {
    self.break_held = false
    let _ = @scweb.mc_set_break_held(false)
  }
}

///|
fn LiveBrowserApp::update_mesh_hud_counters(self : LiveBrowserApp) -> Unit {
  let sc = self.renderer.subchunk_count()
  if sc != self.hud_last_chunks {
    self.hud_last_chunks = sc
    @canvas.host_el_set_text("hud-chunks", "\{sc} subchunks")
  }
  let q = self.renderer.total_quad_count()
  if q != self.hud_last_quads {
    self.hud_last_quads = q
    @canvas.host_el_set_text("hud-quads", q.to_string())
  }
}

///|
fn LiveBrowserApp::select_slot(self : LiveBrowserApp, slot : Int) -> Int {
  let s = if slot < 0 {
    ((slot % 9) + 9) % 9
  } else {
    slot % 9
  }
  self.cur_slot = s
  let bid = @scweb.mc_set_slot(s)
  if self.audio_unlocked {
    let _ = self.audio.play_slot(@canvas.host_now_ms())
  }
  for i = 0; i < 9; i = i + 1 {
    @canvas.host_el_set_class("hb-slot-\{i}", "selected", i == s)
  }
  self.refresh_hotbar_from_inventory()
  self.sync_state_from_json(
    @scweb.mc_step(
      0.0,
      0.0,
      0.0,
      0.0,
      self.cam_yaw,
      self.cam_pitch,
      false,
      false,
      0.0,
      0,
    ),
  )
  bid
}

///|
fn LiveBrowserApp::sync_adaptive_ost_track(
  self : LiveBrowserApp,
  next_track : String,
) -> Unit {
  if !self.ost_adaptive || !self.audio_unlocked || next_track.length() == 0 {
    return
  }
  if next_track == self.cur_ost_track {
    return
  }
  let prev_track = self.cur_ost_track
  self.cur_ost_track = next_track
  for i = 0; i < ost_chapters.length(); i = i + 1 {
    if ost_chapters[i] == next_track {
      self.ost_index = i
      break
    }
  }
  let _ = @scweb.mc_audio_ost_cmd(
    "select",
    next_track,
    self.ost_index,
    self.ost_adaptive,
    self.time_sec,
  )
  self.audio.set_next_ost_crossfade_sec(
    @audio_v3.ost_adaptive_crossfade_sec(prev_track, next_track),
  )
  let _ = self.audio.switch_ost_track(next_track, self.time_sec, fn(_) {
    self.sync_ost_metadata_ui()
  })
}

///|
fn LiveBrowserApp::toggle_day_night(self : LiveBrowserApp) -> Unit {
  let next_tod = if self.cur_tod < 0.5 { 0.75 } else { 0.25 }
  @scweb.mc_set_time(next_tod)
  self.cur_tod = next_tod
  self.sync_state_from_json(
    @scweb.mc_step(
      0.0,
      0.0,
      0.0,
      0.0,
      self.cam_yaw,
      self.cam_pitch,
      false,
      false,
      0.0,
      0,
    ),
  )
}

///|
fn LiveBrowserApp::build_hud_dom(self : LiveBrowserApp) -> Unit {
  for i = 0; i < 9; i = i + 1 {
    let slot_id = "hb-slot-\{i}"
    let cls = if i == self.cur_slot { "hotbar-slot selected" } else { "hotbar-slot" }
    @canvas.host_el_append_child("hotbar", "button", slot_id, cls, "")
    @canvas.host_el_append_child(slot_id, "span", "", "slot-num", "\{i + 1}")
    @canvas.host_el_append_child(slot_id, "span", "hb-icon-\{i}", "slot-icon-wrap", "")
    @canvas.host_el_append_child(slot_id, "span", "hb-count-\{i}", "slot-count", "")
    @canvas.host_el_append_child(slot_id, "span", "hb-dur-track-\{i}", "slot-dur-track hidden", "")
    @canvas.host_el_append_child("hb-dur-track-\{i}", "span", "hb-dur-fill-\{i}", "slot-dur-fill", "")
    let idx = i
    @canvas.host_on_click(slot_id, fn() { let _ = self.select_slot(idx) })
  }
  @canvas.host_el_set_text("hotbar-label", hotbar_slot_label(self.cur_slot))
}

///|
/// Zero-allocation pure-MoonBit JSON field scanner for idle-frame vitals/fly change detection.
fn json_find_key_value_start(raw : String, key_pat : String) -> Int {
  let n = raw.length()
  let m = key_pat.length()
  if m == 0 || n < m {
    return -1
  }
  let first = key_pat.code_unit_at(0)
  let limit = n - m
  let mut i = 0
  while i <= limit {
    if raw.code_unit_at(i) == first {
      let mut j = 1
      while j < m && raw.code_unit_at(i + j) == key_pat.code_unit_at(j) {
        j = j + 1
      }
      if j == m {
        let mut p = i + m
        while p < n &&
              (raw.code_unit_at(p) == 32 || raw.code_unit_at(p) == 9) {
          p = p + 1
        }
        return p
      }
    }
    i = i + 1
  }
  -1
}

///|
fn json_scan_int_after(raw : String, key_pat : String, fallback : Int) -> Int {
  let start = json_find_key_value_start(raw, key_pat)
  if start < 0 {
    return fallback
  }
  let n = raw.length()
  let mut p = start
  let mut neg = false
  if p < n && raw.code_unit_at(p) == 45 {
    neg = true
    p = p + 1
  }
  let mut acc = 0
  let mut seen = false
  while p < n {
    let c = raw.code_unit_at(p).to_int()
    if c >= 48 && c <= 57 {
      acc = acc * 10 + (c - 48)
      seen = true
      p = p + 1
    } else {
      break
    }
  }
  if !seen {
    fallback
  } else if neg {
    -acc
  } else {
    acc
  }
}

///|
fn json_scan_bool_after(
  raw : String,
  key_pat : String,
  fallback : Bool,
) -> Bool {
  let start = json_find_key_value_start(raw, key_pat)
  if start < 0 || start >= raw.length() {
    return fallback
  }
  let c = raw.code_unit_at(start).to_int()
  if c == 116 {
    true
  } else if c == 102 {
    false
  } else {
    fallback
  }
}

///|
/// Zero-allocation pure-MoonBit JSON floating-point field scanner for idle `tod` sync (`Audit P2-15`).
fn json_scan_double_after(
  raw : String,
  key_pat : String,
  fallback : Double,
) -> Double {
  let start = json_find_key_value_start(raw, key_pat)
  if start < 0 {
    return fallback
  }
  let n = raw.length()
  let mut p = start
  let mut neg = false
  if p < n && raw.code_unit_at(p) == 45 {
    neg = true
    p = p + 1
  }
  let mut whole = 0.0
  let mut frac = 0.0
  let mut frac_div = 1.0
  let mut in_frac = false
  let mut seen = false
  while p < n {
    let c = raw.code_unit_at(p).to_int()
    if c >= 48 && c <= 57 {
      seen = true
      let d = (c - 48).to_double()
      if in_frac {
        frac_div = frac_div * 10.0
        frac = frac + d / frac_div
      } else {
        whole = whole * 10.0 + d
      }
      p = p + 1
    } else if c == 46 && !in_frac {
      in_frac = true
      p = p + 1
    } else {
      break
    }
  }
  if !seen {
    fallback
  } else {
    let v = whole + frac
    if neg { -v } else { v }
  }
}

///|
fn utf8_bytes_from_string(s : String) -> Bytes {
  let n = s.length()
  let out = FixedArray::make(n, b'\x00')
  for i = 0; i < n; i = i + 1 {
    let cu = s.code_unit_at(i).to_int()
    out[i] = (if cu <= 127 { cu } else { 63 }).to_byte()
  }
  Bytes::from_array(out[:])
}

///|
fn LiveBrowserApp::update_vitals_dom(self : LiveBrowserApp) -> Unit {
  self.render_vitals_svg_dom()
}

///|
fn LiveBrowserApp::sync_state_from_json(
  self : LiveBrowserApp,
  raw : String,
) -> Unit {
  self.last_raw_state = raw
  if raw.length() < 2 {
    return
  }
  let parsed = @json.parse(raw) catch { _ => return }
  match parsed {
    Object(obj) => {
      self.cam_x = json_num_or(obj, "x", self.cam_x)
      self.cam_y = json_num_or(obj, "y", self.cam_y)
      self.cam_eye_y = match obj.get("eyeY") {
        Some(Number(v, ..)) => v
        _ => self.cam_y + 1.62
      }
      self.cam_z = json_num_or(obj, "z", self.cam_z)
      self.cam_yaw = json_num_or(obj, "yaw", self.cam_yaw)
      self.cam_pitch = json_num_or(obj, "pitch", self.cam_pitch)
      self.cur_tod = json_num_or(obj, "tod", self.cur_tod)
      self.cur_lunar = json_num_or(obj, "lunarPhase", self.cur_lunar.to_double()).to_int()
      self.cur_daylight = json_num_or(obj, "daylight", self.cur_daylight)
      self.cur_in_water = json_bool_or(obj, "inWater", self.cur_in_water)
      self.cur_pending_loads = json_num_or(obj, "v3PendingLoads", 0.0).to_int()
      self.v3_enabled = json_bool_or(obj, "v3Mode", self.v3_enabled)
      self.renderer.set_use_packed_vertices(self.v3_enabled)
      let pos_str = "\{self.cam_x.to_int()}, \{self.cam_y.to_int()}, \{self.cam_z.to_int()}"
      if pos_str != self.hud_last_pos {
        self.hud_last_pos = pos_str
        @canvas.host_el_set_text("hud-pos", pos_str)
      }
      let sky_str = sky_phase_label(self.cur_tod)
      if sky_str != self.hud_last_sky {
        self.hud_last_sky = sky_str
        @canvas.host_el_set_text("hud-sky", sky_str)
      }
      self.render_lunar_phase_svg()
      let biome_str = json_str_or(obj, "biome", "")
      if biome_str.length() > 0 && biome_str != self.hud_last_biome {
        self.hud_last_biome = biome_str
        @canvas.host_el_set_text("hud-biome", biome_str)
      }
      let ost_track = json_str_or(obj, "ostTrack", "")
      if ost_track.length() > 0 {
        self.sync_adaptive_ost_track(ost_track)
      }
      self.sync_journey_hud(obj)
      let mode_str = match obj.get("mode") {
        Some(String(m)) if m == "creative" || m == "CREATIVE" => "CREATIVE"
        _ => if self.cur_creative { "CREATIVE" } else { "SURVIVAL" }
      }
      if mode_str != self.hud_last_mode {
        self.hud_last_mode = mode_str
        @canvas.host_el_set_text("hud-mode", mode_str)
        @canvas.host_el_set_hidden("survival-vitals", mode_str == "CREATIVE")
      }
      let broken = json_num_or(obj, "broken", self.cur_broken.to_double()).to_int()
      let placed = json_num_or(obj, "placed", self.cur_placed.to_double()).to_int()
      let prev_broken = self.cur_broken
      let prev_placed = self.cur_placed
      self.cur_broken = broken
      self.cur_placed = placed
      self.cur_ground_block = json_num_or(
        obj,
        "groundBlock",
        self.cur_ground_block.to_double(),
      ).to_int()
      self.cur_sky_light = json_num_or(
        obj,
        "skyLight",
        self.cur_sky_light.to_double(),
      ).to_int()
      let mut inv_dirty = false
      if broken != self.hud_last_broken || placed != self.hud_last_placed {
        if self.audio_unlocked {
          let now_ms = @canvas.host_now_ms()
          if broken > prev_broken {
            let _ = self.audio.play_block_break(self.cur_hit_block, now_ms)
          }
          if placed > prev_placed {
            let pb = if self.cur_held_block_id > 0 {
              self.cur_held_block_id
            } else {
              1
            }
            let _ = self.audio.play_block_place(pb, now_ms)
          }
        }
        self.hud_last_broken = broken
        self.hud_last_placed = placed
        @canvas.host_el_set_text("hud-counts", "B:\{broken} P:\{placed}")
        inv_dirty = true
      }
      let slot = json_num_or(obj, "slot", self.cur_slot.to_double()).to_int()
      if slot != self.cur_slot && slot >= 0 && slot < 9 {
        self.cur_slot = slot
        inv_dirty = true
      }
      if inv_dirty {
        self.refresh_hotbar_from_inventory()
      }
      let blk_id = json_num_or(obj, "blockId", 0.0).to_int()
      let blk_name = json_str_or(obj, "blockName", "")
      let sel_key = json_str_or(obj, "selectedItem", "")
      let sel_count = json_num_or(obj, "selectedCount", 0.0).to_int()
      let gear_id = @scweb.mc_held_gear_id().to_int()
      self.cur_held_gear_id = gear_id
      let eff_blk = resolve_effective_held_block_id(
        gear_id,
        blk_id,
        sel_key,
        sel_count,
        self.cur_creative,
        self.cur_slot,
      )
      self.cur_held_block_id = eff_blk
      self.cur_held_item_label = if blk_name.length() > 0 {
        blk_name
      } else if self.cur_creative && sel_count == 0 && sel_key.length() == 0 {
        hotbar_slot_label(self.cur_slot)
      } else {
        "Empty Hand"
      }
      if eff_blk > 0 {
        let (ht, hs, hb) = held_tiles_for_block_or_slot(eff_blk, self.cur_slot)
        self.cur_held_top = ht
        self.cur_held_side = hs
        self.cur_held_bottom = hb
      }
      let hit = json_bool_or(obj, "hit", false)
      self.cur_hit = hit
      let target_str = if hit {
        let blk = json_num_or(obj, "hitBlock", 0.0).to_int()
        let bx = json_num_or(obj, "bx", 0.0).to_int()
        let by = json_num_or(obj, "by", 0.0).to_int()
        let bz = json_num_or(obj, "bz", 0.0).to_int()
        self.cur_hit_block = blk
        self.cur_hit_bx = bx
        self.cur_hit_by = by
        self.cur_hit_bz = bz
        "Target: \{block_display_name(blk)} (\{bx},\{by},\{bz})"
      } else {
        "Target: Sky"
      }
      if target_str != self.hud_last_target {
        self.hud_last_target = target_str
        @canvas.host_el_set_text("hud-target", target_str)
      }
      // Sync engine-authoritative flight & survival vitals/death (`Audit P1-1`, `Audit P0-1/P1-3/P2-23`)
      let eng_flying = json_bool_or(obj, "flying", self.fly_enabled)
      if eng_flying != self.fly_enabled {
        self.fly_enabled = eng_flying
        @canvas.host_el_set_attr(
          "btn-fly",
          "aria-pressed",
          if eng_flying { "true" } else { "false" },
        )
      }
      self.cur_health = json_num_or(obj, "health", self.cur_health.to_double()).to_int()
      self.cur_hunger = json_num_or(obj, "hunger", self.cur_hunger.to_double()).to_int()
      self.cur_oxygen = json_num_or(obj, "oxygen", self.cur_oxygen.to_double()).to_int()
      self.cur_dead = json_bool_or(obj, "dead", self.cur_dead)
      match obj.get("deathCause") {
        Some(String(dc)) => self.cur_death_cause = dc
        _ => ()
      }
      self.update_vitals_dom()
    }
    _ => ()
  }
}

///|
fn LiveBrowserApp::worker_active_jobs(self : LiveBrowserApp) -> Int {
  self.in_flight_hydrations +
  self.worker_client.pool().in_flight_count() +
  self.worker_client.pool().pending_count()
}

///|
fn LiveBrowserApp::worker_is_dead(self : LiveBrowserApp) -> Bool {
  match self.worker_client.pool().lifecycle() {
    @jworker.Unavailable(_) | @jworker.Terminated => true
    _ => false
  }
}

///|
/// Computes active chunk horizon radius (`2..5`, default `3` -> 7x7 = 49 columns) from `render_dist`.
fn LiveBrowserApp::active_chunk_radius(self : LiveBrowserApp) -> Int {
  if self.render_dist <= 56.0 {
    2
  } else if self.render_dist <= 96.0 {
    3
  } else if self.render_dist <= 104.0 {
    4
  } else {
    5
  }
}

///|
fn LiveBrowserApp::count_local_ring_pending(self : LiveBrowserApp) -> Int {
  let cx = floor_div_16(self.cam_x)
  let cz = floor_div_16(self.cam_z)
  let r = self.active_chunk_radius()
  let mut n = 0
  for dx = -r; dx <= r; dx = dx + 1 {
    for dz = -r; dz <= r; dz = dz + 1 {
      if @scweb.mc_v3_is_pending(cx + dx, cz + dz) {
        n = n + 1
      }
    }
  }
  n
}

///|
fn LiveBrowserApp::upload_chunk_column(
  self : LiveBrowserApp,
  cx : Int,
  cz : Int,
) -> Unit {
  for sy = 0; sy < 3; sy = sy + 1 {
    let solid_bytes = @scweb.mc_v3_packed_mesh_bytes(cx, cz, sy)
    let cutout_bytes = @scweb.mc_v3_packed_cutout_bytes(cx, cz, sy)
    let flora_bytes = @scweb.mc_v3_cutout_flora_bytes(cx, cz, sy)
    let water_bytes = @scweb.mc_v3_packed_translucent_bytes(cx, cz, sy)
    let _ = self.renderer.upload_v3_subchunk_passes(
      self.gl_port,
      cx,
      sy,
      cz,
      solid_bytes,
      cutout_bytes,
      flora_bytes,
      water_bytes,
    )
  }
  self.update_mesh_hud_counters()
}

///|
///|
fn LiveBrowserApp::stop_retry_timer(self : LiveBrowserApp) -> Unit {
  if self.retry_timer_id > 0 {
    @canvas.host_clear_interval(self.retry_timer_id)
    self.retry_timer_id = 0
  }
}

///|
/// Non-leaking active persist count sourced strictly from `V3HydrationSession` (`Audit P1-2/3`).
fn LiveBrowserApp::active_persist_count(self : LiveBrowserApp) -> Int {
  self.session.active_non_conflicted_pending_count() +
  self.session.in_flight_persist_count()
}

///|
fn LiveBrowserApp::note_persist_settled(self : LiveBrowserApp) -> Unit {
  let active = self.active_persist_count()
  self.pending_persists = active
  if active == 0 {
    self.stop_retry_timer()
    if self.persist_waiters.length() > 0 {
      let waiters : Array[() -> Unit] = []
      for cb in self.persist_waiters {
        waiters.push(cb)
      }
      self.persist_waiters.clear()
      for cb in waiters {
        cb()
      }
    }
  }
}

///|
///|
/// Updates and shows/hides `#screen-conflict` based on `session.first_conflict()` (`Audit P1-2`).
fn LiveBrowserApp::show_conflict_dialog(self : LiveBrowserApp) -> Unit {
  match self.session.first_conflict() {
    Some(snap) => {
      self.clear_keys()
      @canvas.CanvasPort::exit_pointer_lock(self.canvas_port)
      @canvas.host_el_set_text(
        "conflict-summary",
        "Chunk (\{snap.cx}, \{snap.cz}) was updated on disk (rev \{snap.disk_revision}). Keep the durable disk version or overwrite disk with your current local edits.",
      )
      @canvas.host_el_set_hidden("screen-conflict", false)
    }
    None => @canvas.host_el_set_hidden("screen-conflict", true)
  }
}

///|
fn LiveBrowserApp::hide_conflict_dialog(self : LiveBrowserApp) -> Unit {
  ignore(self)
  @canvas.host_el_set_hidden("screen-conflict", true)
}

///|
/// Resolves a chunk conflict by keeping disk bytes, re-hydrating the live engine chunk
/// (`mc_v3_replace_chunk_canonical` clears `v3_edit_overlay`) and re-meshing GPU subchunks (`Audit P1-3`).
fn LiveBrowserApp::apply_conflict_keep_disk(
  self : LiveBrowserApp,
  cx : Int,
  cz : Int,
) -> Bool {
  match self.session.resolve_conflict_keep_disk(cx, cz) {
    Some((disk_rev, disk_payload)) => {
      let replaced = @scweb.mc_v3_replace_chunk_canonical(cx, cz, disk_payload)
      if replaced {
        self.upload_chunk_column(cx, cz)
      }
      self.show_conflict_dialog()
      self.show_toast("Kept durable disk rev \{disk_rev} for chunk (\{cx}, \{cz})")
      replaced
    }
    None => {
      self.show_conflict_dialog()
      false
    }
  }
}

///|
/// Resolves a chunk conflict by reading fresh live canonical bytes from the engine and
/// overwriting disk at `disk_rev + 1` (`Audit P1-3`).
fn LiveBrowserApp::apply_conflict_overwrite(
  self : LiveBrowserApp,
  cx : Int,
  cz : Int,
) -> Bool {
  let fresh = @scweb.mc_v3_chunk_canonical_bytes(cx, cz)
  if fresh.length() != 24588 {
    return false
  }
  let _ = self.session.resolve_conflict_overwrite(
    cx,
    cz,
    fresh,
    @canvas.host_now_ms().to_int64(),
    fn(res) { self.handle_persist_result(res) },
  )
  self.pending_persists = self.active_persist_count()
  self.show_conflict_dialog()
  self.show_toast("Overwriting chunk (\{cx}, \{cz}) on disk with current local edits")
  true
}

///|
fn LiveBrowserApp::handle_persist_result(
  self : LiveBrowserApp,
  res : @storage_v3.PersistResult,
) -> Unit {
  match res {
    @storage_v3.PersistedDurable(_)
    | @storage_v3.ReconciledAndPersisted(_, ..)
    | @storage_v3.PersistSuperseded
    | @storage_v3.PersistIgnoredStaleEpoch => self.note_persist_settled()
    @storage_v3.PersistedUnsaved(_) => {
      self.last_persist_unsaved = true
      if self.session.unsaved_indicator_visible() {
        @canvas.host_el_set_text("status-banner", "Unsaved memory-only mode")
        self.show_toast("Storage unavailable: edit kept in memory only")
      }
      self.note_persist_settled()
    }
    @storage_v3.PreservedDiskConflict(_) => {
      self.show_conflict_dialog()
      self.show_toast("Chunk conflict preserved; resolve in Save Conflict dialog")
      self.note_persist_settled()
    }
    @storage_v3.PersistFailed(_) => {
      self.show_toast("Chunk save failed after retry cap")
      self.note_persist_settled()
    }
    @storage_v3.PersistRefused(_) => {
      self.show_toast("Chunk save refused by storage authority")
      self.note_persist_settled()
    }
    @storage_v3.DeferredRetry(..) | @storage_v3.QueuedWhileOpening => {
      self.pending_persists = self.active_persist_count()
      self.ensure_retry_timer()
    }
  }
}

///|
fn LiveBrowserApp::ensure_retry_timer(self : LiveBrowserApp) -> Unit {
  if self.retry_timer_id == 0 {
    self.retry_timer_id = @canvas.host_set_interval(50, fn() {
      if self.active_persist_count() == 0 {
        self.note_persist_settled()
        return
      }
      let _ = self.session.flush_due_retries(
        @canvas.host_now_ms().to_int64(),
        fn(_cx, _cz, res) { self.handle_persist_result(res) },
      )
      if self.active_persist_count() == 0 {
        self.note_persist_settled()
      }
    })
  }
}

///|
fn LiveBrowserApp::when_persists_idle(
  self : LiveBrowserApp,
  cb : () -> Unit,
) -> Unit {
  if self.active_persist_count() == 0 {
    self.session.when_persists_idle(cb)
  } else {
    self.ensure_retry_timer()
    self.persist_waiters.push(fn() { self.session.when_persists_idle(cb) })
  }
}

///|
fn LiveBrowserApp::save_world_durable(
  self : LiveBrowserApp,
  on_done : (Bool, Int, Bool, String) -> Unit,
) -> Unit {
  self.drain_dirty_and_evicted(true)
  self.when_persists_idle(fn() {
    if self.session.has_conflicts() {
      let cc = self.session.conflict_count()
      self.show_conflict_dialog()
      on_done(
        false,
        0,
        true,
        "Save blocked: \{cc} unresolved chunk conflict(s)",
      )
      return
    }
    if self.session.has_terminal_failures() {
      let fc = self.session.terminal_failure_count()
      on_done(
        false,
        0,
        false,
        "Save failed: \{fc} chunk write(s) failed durably",
      )
      return
    }
    let authority_unsaved = self.session.unsaved_indicator_visible() ||
      self.session.authority() == @opfs.UnsavedAuthority ||
      !self.store_open ||
      self.session.is_writable_refused()
    if authority_unsaved || self.last_persist_unsaved {
      on_done(
        false,
        0,
        false,
        "Save failed: durable storage unavailable (Unsaved mode)",
      )
      return
    }
    let json = @scweb.mc_save()
    let meta_bytes = utf8_bytes_from_string(json)
    // Publish LocalStorage Resume key ONLY AFTER durable metadata commit succeeds (`Audit P2-1`)
    let _ = self.store.write_world_meta(self.world_id, meta_bytes, fn(mres) {
      match mres {
        Ok(_) => {
          let ls_ok = @canvas.host_storage_set_checked(SAVE_STORAGE_KEY, json)
          if !ls_ok {
            on_done(
              false,
              0,
              false,
              "Save failed: browser resume key storage denied or full",
            )
            return
          }
          @canvas.host_el_set_hidden("btn-resume-save", false)
          on_done(true, json.length(), false, "World saved (\{json.length()} B)")
        }
        Err(_) =>
          on_done(
            false,
            0,
            false,
            "Save failed: durable metadata write rejected",
          )
      }
    })
  })
}

///|
fn LiveBrowserApp::when_world_storage_ready(
  self : LiveBrowserApp,
  cb : () -> Unit,
) -> Unit {
  if self.world_storage_ready {
    cb()
  } else {
    self.world_ready_waiters.push(cb)
  }
}

///|
fn LiveBrowserApp::open_world_storage(
  self : LiveBrowserApp,
  wid : String,
  create_new~ : Bool,
  migrate_legacy? : Bool = false,
  on_done : () -> Unit,
) -> Unit {
  self.world_id = wid
  self.world_seed = @worker_v3.seed_from_halves(
    self.world_seed_lo,
    self.world_seed_hi,
  )
  self.store_open = false
  self.world_storage_ready = false
  self.last_persist_unsaved = false
  self.hide_conflict_dialog()
  self.hydration_epoch = self.hydration_epoch + 1
  self.in_flight_hydrations = 0
  let _ = self.worker_client.replace_world()
  if self.worker_started {
    match self.worker_client.respawn() {
      Ok(_) => ()
      Err(_) => self.worker_started = false
    }
  }
  let _ = self.audio.advance_world_epoch()
  if self.audio_unlocked {
    let _ = self.audio.start_ambient_bed_url(
      "wind",
      "amb_wind_meadow",
      fn(_) { () },
    )
    let ch_id = ost_chapters[self.ost_index]
    self.cur_ost_track = ch_id
    let _ = self.audio.switch_ost_track(ch_id, self.time_sec, fn(_) { () })
  }
  self.when_persists_idle(fn() {
    let _ = self.session.switch_world(wid)
    let now_ms = @canvas.host_now_ms().to_int64()
    let _ = self.session.open_active_world(
      now_ms,
      create_new~,
      migrate_legacy~,
      fn(res) {
        match res {
          Ok(auth) =>
            self.store_open = auth != @opfs.UnsavedAuthority
          Err(_) => self.store_open = false
        }
        if self.session.unsaved_indicator_visible() {
          @canvas.host_el_set_text("status-banner", "Unsaved memory-only mode (storage unavailable)")
        }
        self.world_storage_ready = true
        let waiters : Array[() -> Unit] = []
        for w in self.world_ready_waiters {
          waiters.push(w)
        }
        self.world_ready_waiters.clear()
        on_done()
        for w in waiters {
          w()
        }
      },
    )
  })
}

///|
fn LiveBrowserApp::ensure_worker(self : LiveBrowserApp) -> Unit {
  if !self.worker_started {
    self.worker_started = match self.worker_client.start() {
      Ok(_) => true
      Err(_) => false
    }
  }
}

///|
fn LiveBrowserApp::persist_chunk_edit(
  self : LiveBrowserApp,
  cx : Int,
  cz : Int,
) -> Unit {
  let canonical = @scweb.mc_v3_chunk_canonical_bytes(cx, cz)
  if canonical.length() != 24588 {
    return
  }
  let now_ms = @canvas.host_now_ms().to_int64()
  let _ = self.session.persist_edit(cx, cz, canonical, now_ms, fn(res) {
    self.handle_persist_result(res)
  })
  self.pending_persists = self.active_persist_count()
}

///|
fn LiveBrowserApp::drain_dirty_and_evicted(
  self : LiveBrowserApp,
  persist_edited : Bool,
) -> Unit {
  let raw_dirty = @scweb.mc_v3_drain_dirty_coords()
  if raw_dirty.length() > 2 {
    let parsed = @json.parse(raw_dirty) catch { _ => @json.null }
    match parsed {
      Array(items) =>
        for item in items {
          match item {
            Array(pair) if pair.length() >= 2 =>
              match (pair[0], pair[1]) {
                (Number(fx, ..), Number(fz, ..)) => {
                  let cx = fx.to_int()
                  let cz = fz.to_int()
                  self.upload_chunk_column(cx, cz)
                  if persist_edited {
                    self.persist_chunk_edit(cx, cz)
                  }
                }
                _ => ()
              }
            _ => ()
          }
        }
      _ => ()
    }
  }
  let raw_evict = @scweb.mc_v3_drain_evicted_coords()
  if raw_evict.length() > 2 {
    let parsed = @json.parse(raw_evict) catch { _ => @json.null }
    match parsed {
      Array(items) =>
        for item in items {
          match item {
            Array(pair) if pair.length() >= 2 =>
              match (pair[0], pair[1]) {
                (Number(fx, ..), Number(fz, ..)) => {
                  let _ = self.renderer.evict_v3_chunk(
                    self.gl_port,
                    fx.to_int(),
                    fz.to_int(),
                  )
                  self.update_mesh_hud_counters()
                }
                _ => ()
              }
            _ => ()
          }
        }
      _ => ()
    }
  }
}

///|
fn LiveBrowserApp::request_chunk_hydrated(
  self : LiveBrowserApp,
  cx : Int,
  cz : Int,
  residency_str : String,
) -> Unit {
  let res_u64 = parse_u64_simple(residency_str)
  if !self.store_open {
    let _ = self.worker_client.request_chunk(
      cx,
      cz,
      res_u64,
      self.world_seed,
      APP_V3_GEN_VERSION,
    )
    return
  }
  let my_epoch = self.hydration_epoch
  self.in_flight_hydrations = self.in_flight_hydrations + 1
  let _ = self.session.hydrate_chunk(cx, cz, fn(outcome) {
    if my_epoch != self.hydration_epoch {
      return
    }
    if self.in_flight_hydrations > 0 {
      self.in_flight_hydrations = self.in_flight_hydrations - 1
    }
    match outcome {
      @storage_v3.HydratedFromStorage(rec) => {
        self.worker_client.mark_hydrated(cx, cz, res_u64)
        let _ = @scweb.mc_v3_apply_worker_chunk(
          cx,
          cz,
          residency_str,
          rec.payload,
        )
        self.upload_chunk_column(cx, cz)
        self.sync_state_from_json(
          @scweb.mc_step(
            0.0,
            0.0,
            0.0,
            0.0,
            self.cam_yaw,
            self.cam_pitch,
            false,
            false,
            0.0,
            0,
          ),
        )
      }
      @storage_v3.NeedsWorkerGeneration | @storage_v3.HydrationFailed(_) => {
        let _ = self.worker_client.request_chunk(
          cx,
          cz,
          res_u64,
          self.world_seed,
          APP_V3_GEN_VERSION,
        )
      }
      @storage_v3.HydrationIgnoredStaleEpoch => ()
    }
  })
}

///|
fn LiveBrowserApp::pump_v3_streaming(self : LiveBrowserApp) -> Unit {
  if !self.v3_enabled {
    return
  }
  let _ = self.session.flush_due_retries(
    @canvas.host_now_ms().to_int64(),
    fn(_cx, _cz, res) { self.handle_persist_result(res) },
  )
  let completed = self.worker_client.poll_completed(
    self.world_seed,
    APP_V3_GEN_VERSION,
  )
  for rq in self.worker_client.take_requeue_keys() {
    let (ck, res_u64) = rq
    let _ = @scweb.mc_v3_requeue_gen_request(ck.cx, ck.cz, res_u64.to_string())
  }
  let mut applied = 0
  for item in completed {
    let res_str = item.residency.to_string()
    let _ = @scweb.mc_v3_apply_worker_chunk(
      item.cx,
      item.cz,
      res_str,
      item.envelope,
    )
    self.upload_chunk_column(item.cx, item.cz)
    applied = applied + 1
  }
  if applied > 0 {
    self.sync_state_from_json(
      @scweb.mc_step(
        0.0,
        0.0,
        0.0,
        0.0,
        self.cam_yaw,
        self.cam_pitch,
        false,
        false,
        0.0,
        0,
      ),
    )
  }
  let local_pending = self.count_local_ring_pending()
  let active_jobs = self.worker_active_jobs()
  let avail_slots = 8 - active_jobs
  let need_more = local_pending - active_jobs
  let to_pop = if avail_slots <= 0 || need_more <= 0 {
    0
  } else if avail_slots < need_more {
    avail_slots
  } else {
    need_more
  }
  let sc_count = self.renderer.subchunk_count()
  if self.world_storage_ready &&
    (to_pop > 0 || (sc_count == 0 && active_jobs < 8)) {
    let count = if to_pop > 0 { to_pop } else { 1 }
    let raw_reqs = @scweb.mc_v3_poll_gen_requests(count)
    if raw_reqs.length() > 2 {
      let parsed = @json.parse(raw_reqs) catch { _ => @json.null }
      match parsed {
        Array(reqs) =>
          for req in reqs {
            match req {
              Object(obj) => {
                let cx = json_num_or(obj, "cx", 0.0).to_int()
                let cz = json_num_or(obj, "cz", 0.0).to_int()
                let res_str = match obj.get("residency") {
                  Some(String(s)) => s
                  Some(Number(v, ..)) => v.to_int64().to_string()
                  _ => "1"
                }
                self.request_chunk_hydrated(cx, cz, res_str)
              }
              _ => ()
            }
          }
        _ => ()
      }
    }
    if self.worker_is_dead() && self.worker_started {
      let fb_raw = @scweb.mc_v3_sync_fallback_step(2, true)
      if fb_raw.length() > 2 {
        let fb_parsed = @json.parse(fb_raw) catch { _ => @json.null }
        match fb_parsed {
          Array(items) =>
            for item in items {
              match item {
                Array(pair) if pair.length() >= 2 =>
                  match (pair[0], pair[1]) {
                    (Number(fx, ..), Number(fz, ..)) =>
                      self.upload_chunk_column(fx.to_int(), fz.to_int())
                    _ => ()
                  }
                Object(obj) =>
                  self.upload_chunk_column(
                    json_num_or(obj, "cx", 0.0).to_int(),
                    json_num_or(obj, "cz", 0.0).to_int(),
                  )
                _ => ()
              }
            }
          _ => ()
        }
      }
    }
  }
  self.drain_dirty_and_evicted(false)
}

///|
fn LiveBrowserApp::stop_pump_timer(self : LiveBrowserApp) -> Unit {
  if self.pump_timer_id > 0 {
    @canvas.host_clear_interval(self.pump_timer_id)
    self.pump_timer_id = 0
  }
}

///|
fn LiveBrowserApp::is_streaming_idle(self : LiveBrowserApp) -> Bool {
  !self.v3_enabled ||
  (
    self.world_storage_ready &&
    self.count_local_ring_pending() == 0 &&
    self.worker_active_jobs() == 0 &&
    self.renderer.subchunk_count() > 0
  )
}

///|
fn LiveBrowserApp::ensure_pump_timer(self : LiveBrowserApp) -> Unit {
  if self.pump_timer_id == 0 {
    self.pump_timer_id = @canvas.host_set_interval(4, fn() {
      if !self.v3_enabled || self.is_streaming_idle() {
        self.stop_pump_timer()
        return
      }
      self.pump_v3_streaming()
    })
  }
}

///|
fn LiveBrowserApp::apply_resize(
  self : LiveBrowserApp,
  css_w : Int,
  css_h : Int,
  dpr : Double,
) -> Unit {
  let safe_w = if css_w > 0 { css_w } else { 1280 }
  let safe_h = if css_h > 0 { css_h } else { 720 }
  let clamped_dpr = if dpr < 1.0 { 1.0 } else if dpr > 2.0 { 2.0 } else { dpr }
  match self.shell.resize(self.canvas_port, safe_w, safe_h, clamped_dpr) {
    Ok(snap) => {
      self.gl_port.set_viewport(0, 0, snap.backing_width, snap.backing_height)
      let _ = self.renderer.resize(
        self.gl_port,
        snap.backing_width,
        snap.backing_height,
      )
      self.aspect = snap.backing_width.to_double() /
        snap.backing_height.to_double()
    }
    Err(_) => ()
  }
}

///|
fn LiveBrowserApp::enable_v3_mode(self : LiveBrowserApp, on : Bool) -> Bool {
  self.ensure_worker()
  let _ = @scweb.mc_v3_enable_mode(on)
  self.v3_enabled = on
  self.renderer.set_use_packed_vertices(on)
  @canvas.host_el_set_attr(
    "btn-toggle-v3",
    "aria-pressed",
    if on { "true" } else { "false" },
  )
  @canvas.host_el_set_text(
    "btn-toggle-v3",
    if on { "World: v3 Infinite" } else { "World: v2" },
  )
  @canvas.host_el_set_text(
    "hud-brand-tag",
    if on { "v3 · MoonBit" } else { "v2 · MoonBit" },
  )
  if on {
    self.alloc_reset_done = false
    self.warmed_frames = 0
    self.sync_state_from_json(
      @scweb.mc_step(
        0.0,
        0.0,
        0.0,
        0.0,
        self.cam_yaw,
        self.cam_pitch,
        false,
        false,
        0.0,
        0,
      ),
    )
    self.when_world_storage_ready(fn() {
      self.pump_v3_streaming()
      self.ensure_pump_timer()
    })
  } else {
    self.stop_pump_timer()
    let _ = self.renderer.clear_all_subchunks(self.gl_port)
    self.update_mesh_hud_counters()
  }
  on
}

///|
fn LiveBrowserApp::start_new_world(
  self : LiveBrowserApp,
  seed : Int,
  creative : Bool,
  passive_autostart? : Bool = false,
) -> Unit {
  self.world_seed_lo = seed
  self.world_seed_hi = 0
  self.cur_creative = creative
  self.stop_pump_timer()
  let _ = self.renderer.clear_all_subchunks(self.gl_port)
  self.update_mesh_hud_counters()
  let raw = @scweb.mc_new_world(
    0,
    seed,
    if creative { 1 } else { 0 },
    self.selected_difficulty,
  )
  @canvas.host_el_set_text("hud-seed", seed.to_string())
  @canvas.host_el_set_text(
    "hud-mode",
    if creative { "CREATIVE" } else { "SURVIVAL" },
  )
  self.hud_last_mode = if creative { "CREATIVE" } else { "SURVIVAL" }
  self.hud_last_health = -1
  self.hud_last_lunar = -1
  self.sync_state_from_json(raw)
  @scweb.mc_cam_set_angles(self.cam_yaw, self.cam_pitch)
  self.reset_unwrapped_yaw(self.cam_yaw)
  let next_wid = @scweb.mc_world_id()
  self.when_persists_idle(fn() {
    self.open_world_storage(next_wid, create_new=true, fn() { () })
    let _ = self.enable_v3_mode(true)
  })
  self.playing = true
  self.has_entered_once = true
  if !passive_autostart {
    self.world_entered_or_loaded = true
  }
  self.focused_settings_input = ""
  @canvas.host_el_set_hidden("btn-quit-title", false)
  @canvas.host_el_set_hidden("title-overlay", true)
  @canvas.host_el_set_text("status-banner", "Ready — MoonBit v3")
  self.refresh_hotbar_from_inventory()
  self.sync_crosshair_visibility()
  self.sync_look_hint()
  self.sync_input_recovery_hint()
}

///|
fn LiveBrowserApp::resume_saved_world(self : LiveBrowserApp) -> Unit {
  let saved = @canvas.host_storage_get(SAVE_STORAGE_KEY)
  if saved.length() == 0 {
    return
  }
  self.stop_pump_timer()
  let _ = self.renderer.clear_all_subchunks(self.gl_port)
  let parsed_save = @json.parse(saved) catch { _ => @json.null }
  let needs_v2_migration = @storage_v3.needs_v2_migration(parsed_save)
  let ok = @scweb.mc_load(saved)
  if ok == 0 {
    self.show_toast("Failed to load saved world")
    return
  }
  self.sync_state_from_json(
    @scweb.mc_step(
      0.0,
      0.0,
      0.0,
      0.0,
      self.cam_yaw,
      self.cam_pitch,
      false,
      false,
      0.0,
      0,
    ),
  )
  // Open destination world BEFORE calling V3StagedMigrator::run (`Audit P1-5`, `P2-14`)
  // Fail-closed reopen (`create_new=false`) unless explicitly migrating a legacy v2 save (`migrate_legacy=needs_v2_migration`)
  self.open_world_storage(
    @scweb.mc_world_id(),
    create_new=false,
    migrate_legacy=needs_v2_migration,
    fn() {
    let finish_resume = fn() {
      self.ensure_worker()
      if self.v3_enabled {
        @canvas.host_el_set_attr("btn-toggle-v3", "aria-pressed", "true")
        @canvas.host_el_set_text("btn-toggle-v3", "World: v3 Infinite")
        @canvas.host_el_set_text("hud-brand-tag", "v3 · MoonBit")
        self.renderer.set_use_packed_vertices(true)
        self.alloc_reset_done = false
        self.warmed_frames = 0
        self.pump_v3_streaming()
        self.ensure_pump_timer()
      }
      self.playing = true
      self.world_entered_or_loaded = true
      @canvas.host_el_set_hidden("btn-quit-title", false)
      @canvas.host_el_set_hidden("title-overlay", true)
    }
    if needs_v2_migration && self.store_open {
      // Pass validated committed revision from legacy save (or 0UL), NEVER self.world_seed (`Audit P1-2`, `P2-5`)
      let src_rev : UInt64 = match parsed_save {
        Object(sobj) => {
          let r = json_num_or(
            sobj,
            "committed_rev",
            json_num_or(sobj, "committedRev", json_num_or(sobj, "revision", 0.0)),
          )
          if r > 0.0 { r.to_int64().reinterpret_as_uint64() } else { 0UL }
        }
        _ => 0UL
      }
      let migrator = @storage_v3.V3StagedMigrator::new(parsed_save, src_rev)
      migrator.run(self.store, fn(mres) {
        match mres {
          Ok(_) => {
            let _ = self.enable_v3_mode(true)
            self.show_toast("Migrated legacy v2 save to v3 storage")
          }
          Err(err_msg) =>
            self.show_toast("Legacy save migration deferred: \{err_msg}")
        }
        finish_resume()
      })
    } else {
      finish_resume()
    }
  })
}

///|
/// Per-frame pure-MoonBit tick (`0` JS/Wasm allocations in warmed steady state across 600+ frames).
fn LiveBrowserApp::on_frame(self : LiveBrowserApp, ts : Double) -> Unit {
  let dt = if self.last_ts > 0.0 {
    let raw_dt = (ts - self.last_ts) * 0.001
    if raw_dt < 0.001 {
      0.001
    } else if raw_dt > 0.05 {
      0.05
    } else {
      raw_dt
    }
  } else {
    0.016
  }
  self.last_ts = ts
  self.time_sec = self.time_sec + dt
  self.fps_frames = self.fps_frames + 1
  self.fps_accum_ms = self.fps_accum_ms + dt * 1000.0
  if self.fps_accum_ms >= 500.0 {
    let fps_i = (self.fps_frames.to_double() * 1000.0 / self.fps_accum_ms + 0.5).to_int()
    if fps_i != self.hud_last_fps {
      self.hud_last_fps = fps_i
      @canvas.host_el_set_text("hud-fps", fps_i.to_string())
    }
    self.fps_frames = 0
    self.fps_accum_ms = 0.0
  }

  self.frame_seq = self.frame_seq + 1
  let now_perf = @canvas.host_perf_now_ms()
  let modal_open = self.is_any_modal_open()
  let can_move = self.playing && !modal_open
  let has_input = self.any_input_active()
  let mut fwd = 0.0
  let mut strafe = 0.0
  let mut vert = 0.0
  let mut jump = false
  let mut extra_flags = 0
  let mut moving_horiz = false
  if can_move {
    if self.key_w {
      fwd = fwd + 1.0
      moving_horiz = true
    }
    if self.key_s {
      fwd = fwd - 1.0
      moving_horiz = true
    }
    if self.key_d {
      strafe = strafe + 1.0
      moving_horiz = true
    }
    if self.key_a {
      strafe = strafe - 1.0
      moving_horiz = true
    }
    if self.key_space {
      vert = vert + 1.0
      jump = true
    }
    if self.key_shift {
      if self.fly_enabled {
        vert = vert - 1.0
      } else {
        extra_flags = extra_flags | NAV_INPUT_SNEAK
      }
    }
    if self.key_c && !self.fly_enabled {
      extra_flags = extra_flags | NAV_INPUT_SNEAK
    }
    if (self.key_ctrl || (self.double_tap_sprint_active && self.key_w)) &&
      !self.fly_enabled {
      extra_flags = extra_flags | NAV_INPUT_SPRINT
    }
  }
  let eff_fov = self.step_camera_nav(dt, now_perf, moving_horiz, extra_flags)

  let streaming_idle = self.is_streaming_idle()
  if self.v3_enabled && !streaming_idle {
    self.ensure_pump_timer()
    self.pump_v3_streaming()
  } else if self.v3_enabled {
    self.stop_pump_timer()
    if !self.alloc_reset_done {
      self.warmed_frames = self.warmed_frames + 1
      if self.warmed_frames >= 3 {
        @scweb.mc_v3_reset_render_alloc_stats()
        self.alloc_reset_done = true
      }
    }
  }

  @scweb.mc_v3_begin_render_alloc_frame()

  let measure_perf = self.perf_menu_open || self.bench_running
  let t_sim_start = if measure_perf { @canvas.host_perf_now_ms() } else { 0.0 }
  if self.playing {
    let req_fly = self.pending_fly_toggle
    self.pending_fly_toggle = false
    let raw = @scweb.mc_step(
      dt,
      fwd,
      strafe,
      vert,
      self.cam_yaw,
      self.cam_pitch,
      jump,
      req_fly,
      0.0,
      extra_flags,
    )
    self.last_raw_state = raw
    self.cur_on_ground = json_scan_bool_after(raw, "\"onGround\":", self.cur_on_ground)
    let sx = json_scan_double_after(raw, "\"x\":", self.cam_x)
    let sy = json_scan_double_after(raw, "\"y\":", self.cam_eye_y - 1.62)
    let sz = json_scan_double_after(raw, "\"z\":", self.cam_z)
    if self.has_prev_step_pos && dt > 0.0001 {
      let dxp = sx - self.prev_step_x
      let dzp = sz - self.prev_step_z
      self.last_horiz_step = (dxp * dxp + dzp * dzp).sqrt()
      self.last_est_vy = (sy - self.prev_step_y) / dt
      self.last_step_dt_sec = dt
    }
    self.prev_step_x = sx
    self.prev_step_y = sy
    self.prev_step_z = sz
    self.has_prev_step_pos = true
    if self.break_held {
      self.drain_dirty_and_evicted(true)
    }
    self.sync_mining_bar_hud()
    let cur_dirty_gen = @scweb.mc_voxel_dirty_gen()
    let dirty_changed = cur_dirty_gen != self.last_dirty_gen
    if dirty_changed {
      self.last_dirty_gen = cur_dirty_gen
    }
    // Zero-alloc idle-frame change scan for vitals/death/flying (`Audit P0-1/P2-23`, `Audit P1-1`)
    let scanned_health = json_scan_int_after(raw, "\"health\":", self.cur_health)
    let scanned_hunger = json_scan_int_after(raw, "\"hunger\":", self.cur_hunger)
    let scanned_dead = json_scan_bool_after(raw, "\"dead\":", self.cur_dead)
    let scanned_flying = json_scan_bool_after(raw, "\"flying\":", self.fly_enabled)
    let vitals_or_fly_changed = req_fly ||
      scanned_health != self.cur_health ||
      scanned_hunger != self.cur_hunger ||
      scanned_dead != self.cur_dead ||
      scanned_flying != self.fly_enabled
    // The music zone gate can commit a new track while the player stands still, so an
    // idle frame must also sync when the engine's chapter number changes (zero-alloc scan).
    let scanned_ost_num = json_scan_int_after(
      raw,
      "\"ostTrack\":\"ost_",
      self.last_scanned_ost_num,
    )
    let ost_changed = scanned_ost_num != self.last_scanned_ost_num
    self.last_scanned_ost_num = scanned_ost_num
    if has_input ||
      !streaming_idle ||
      dirty_changed ||
      vitals_or_fly_changed ||
      ost_changed {
      self.sync_state_from_json(raw)
      if self.audio_unlocked {
        self.audio.set_listener_pose(
          self.cam_x,
          self.cam_eye_y,
          self.cam_z,
          self.cam_yaw,
          self.cam_pitch,
        )
      }
    }
    // Zero-alloc idle-frame tod/sky sync every 15 frames (`Audit P2-15`)
    self.idle_tod_frames = self.idle_tod_frames + 1
    if self.idle_tod_frames >= 15 {
      self.idle_tod_frames = 0
      self.cur_tod = json_scan_double_after(raw, "\"tod\":", self.cur_tod)
      let sky_str = sky_phase_label(self.cur_tod)
      if sky_str != self.hud_last_sky {
        self.hud_last_sky = sky_str
        @canvas.host_el_set_text("hud-sky", sky_str)
      }
    }
    // Drain engine spatial audio events even while idle (`Audit P2-22`, 0 allocs when "[]")
    if self.audio_unlocked {
      let jumped_now = jump && self.prev_on_ground && !self.cur_on_ground
      let landed_now = !self.prev_on_ground && self.cur_on_ground
      self.prev_on_ground = self.cur_on_ground
      let sprinting_now = (extra_flags & NAV_INPUT_SPRINT) != 0
      if moving_horiz || jumped_now || landed_now || self.cur_in_water {
        self.audio.step_footstep(
          dt,
          moving_horiz,
          sprinting_now,
          self.cur_on_ground,
          self.cur_ground_block,
          self.cur_in_water,
          self.last_est_vy,
          jumped_now,
          landed_now,
          @canvas.host_now_ms(),
        )
      }
      if self.time_sec - self.last_amb_update_sec >= 0.25 {
        self.last_amb_update_sec = self.time_sec
        let sdx = self.cam_x - 56.5
        let sdz = self.cam_z - 56.5
        let dist_shrine = (sdx * sdx + sdz * sdz).sqrt()
        let is_night = self.cur_tod >= 0.54 || self.cur_tod < 0.04
        self.audio.update_world_ambience(
          dist_shrine,
          is_night,
          self.cur_tod,
          self.cur_in_water,
          self.cam_y,
          self.cur_sky_light,
          self.hud_last_biome,
          self.time_sec,
          @canvas.host_now_ms(),
        )
      }
      self.drain_engine_audio_events()
    }
  }
  if self.audio_unlocked {
    let _ = self.audio.step_frame(self.time_sec)
  }
  self.sync_audio_prompt_ui()
  let sim_ms = if measure_perf {
    @canvas.host_perf_now_ms() - t_sim_start
  } else {
    0.0
  }
  let t_ren_start = if measure_perf { @canvas.host_perf_now_ms() } else { 0.0 }

  // Zero-alloc live textured extra passes sampling u_atlas: held block, crack decal, mobs & dropped items (`Audit P1-4`, `P3-19`, `#442`)
  if self.break_held {
    self.swing_progress = self.swing_progress + dt * 3.8
    if self.swing_progress >= 1.0 {
      self.swing_progress = self.swing_progress - 1.0
    }
  } else if self.swing_progress > 0.0 {
    self.swing_progress = self.swing_progress + dt * 4.2
    if self.swing_progress >= 1.0 {
      self.swing_progress = 0.0
    }
  }
  self.renderer.begin_live_extras()
  self.renderer.begin_live_mobs()
  if self.playing {
    let fwd_x = @math.sin(self.cam_yaw) * @math.cos(self.cam_pitch)
    let fwd_y = @math.sin(self.cam_pitch)
    let fwd_z = @math.cos(self.cam_yaw) * @math.cos(self.cam_pitch)
    let r_x = -@math.cos(self.cam_yaw)
    let r_z = @math.sin(self.cam_yaw)
    if !self.cur_dead && self.cur_held_gear_id <= 0 && self.cur_held_block_id > 0 {
      let _ = self.renderer.push_live_block_extra(
        @render_v3.EXTRA_KIND_HELD_ITEM,
        self.cur_held_top,
        self.cur_held_side,
        self.cur_held_bottom,
        self.cam_x + fwd_x * 0.55 + r_x * 0.28,
        self.cam_eye_y + fwd_y * 0.55 - 0.22,
        self.cam_z + fwd_z * 0.55 + r_z * 0.28,
        0.16,
        0.92,
        0.95,
        1.0,
        1.0,
      )
    }
    if self.break_held && self.cur_hit {
      let _ = self.renderer.push_live_textured_extra(
        @render_v3.EXTRA_KIND_CRACK_DECAL,
        @atlas_v3.TILE_CRACK_BASE,
        self.cur_hit_bx.to_double() + 0.5,
        self.cur_hit_by.to_double() + 0.5,
        self.cur_hit_bz.to_double() + 0.5,
        1.01,
        0.15,
        0.12,
        0.10,
        0.65,
      )
    }
    // Zero-alloc live v3 articulated creature telemetry -> RendererV3 (`#464`, `#465`, `#467`)
    let v3_mob_floats = @scweb.mc_v3_pack_mobs(self.time_sec)
    let v3_mob_buf = @scweb.mc_v3_mob_buf()
    let mut mi = 0
    while mi + 7 < v3_mob_floats {
      let _ = self.renderer.push_live_mob(
        v3_mob_buf.get(mi + 6).to_double().to_int(),
        v3_mob_buf.get(mi).to_double(),
        v3_mob_buf.get(mi + 1).to_double(),
        v3_mob_buf.get(mi + 2).to_double(),
        v3_mob_buf.get(mi + 3).to_double(),
        v3_mob_buf.get(mi + 4).to_double(),
        v3_mob_buf.get(mi + 5).to_double(),
        v3_mob_buf.get(mi + 7).to_double(),
      )
      mi = mi + 8
    }
    @scweb.mc_pack_entities(self.time_sec)
    let item_buf = @scweb.mc_entity_buf_static(1)
    let item_len = @scweb.mc_entity_buf_len(1)
    let mut ii = 0
    while ii + 5 < item_len {
      let ix = item_buf.get(ii).to_double()
      let iy = item_buf.get(ii + 1).to_double()
      let iz = item_buf.get(ii + 2).to_double()
      let iscale = item_buf.get(ii + 3).to_double()
      let itile = item_buf.get(ii + 5).to_double().to_int()
      let _ = self.renderer.push_live_textured_extra(
        @render_v3.EXTRA_KIND_ITEM,
        if itile >= 0 && itile < @atlas_v3.TOTAL_TILES { itile } else { 3 },
        ix,
        iy,
        iz,
        if iscale > 0.05 { iscale } else { 0.35 },
        1.0,
        1.0,
        1.0,
        1.0,
      )
      ii = ii + 6
    }
  }

  // Zero-alloc camera matrices + Selûne sky uniforms + WebGL2 render passes in pure MoonBit
  write_camera_matrices_into_arena(
    self.shell.arena(),
    self.cam_x,
    self.cam_eye_y,
    self.cam_z,
    self.cam_yaw,
    self.cam_pitch,
    eff_fov,
    self.aspect,
  )
  let sky = @render_sky.compute_sky_uniforms(
    self.cur_tod,
    self.cur_lunar,
    0.30,
    self.cur_in_water,
    96.0,
    self.time_sec,
  )
  let r_blocks = self.active_chunk_radius().to_double() * 16.0
  let fog_near = r_blocks * 0.50
  let fog_far = r_blocks * 0.90
  let (scene_draws, packed_draws) = self.renderer.render_live_v3_scene(
    self.gl_port,
    ARENA_VP_MAT_OFFSET,
    ARENA_INV_VP_MAT_OFFSET,
    sky.sun_dir_x,
    sky.sun_dir_y,
    sky.sun_dir_z,
    sky.day_factor,
    self.cur_lunar.to_double(),
    0.30,
    self.time_sec,
    if self.cur_in_water { 1.0 } else { 0.0 },
    self.cur_daylight,
    self.cam_x,
    self.cam_eye_y,
    self.cam_z,
    sky.fog_r,
    sky.fog_g,
    sky.fog_b,
    fog_near,
    fog_far,
    self.cur_hit,
    self.cur_hit_bx,
    self.cur_hit_by,
    self.cur_hit_bz,
  )
  let mut held_draws = 0
  if self.playing && !self.cur_dead {
    let g_id = self.cur_held_gear_id
    if g_id > 0 {
      let g_key = gear_glb_key_for_id(g_id)
      if g_key.length() > 0 {
        held_draws = self.renderer.render_held_glb_viewmodel(
          self.gl_port,
          g_key,
          true,
          self.aspect,
          self.cur_daylight,
          self.time_sec,
          self.swing_progress,
          0.0,
          0.0,
          gear_id_is_sword(g_id),
          g_id == 18,
          gear_id_emissive(g_id),
        )
      }
    } else if self.cur_held_block_id <= 0 {
      held_draws = self.renderer.render_held_glb_viewmodel(
        self.gl_port,
        "viewmodel_hand",
        false,
        self.aspect,
        self.cur_daylight,
        self.time_sec,
        self.swing_progress,
        0.0,
        0.0,
        false,
        false,
        0.06,
      )
    }
  }
  let total_draws = scene_draws + held_draws

  let _ = @scweb.mc_v3_end_render_alloc_frame()

  if measure_perf {
    let ren_ms = @canvas.host_perf_now_ms() - t_ren_start
    self.record_perf_sample(ts, dt * 1000.0, sim_ms, ren_ms, total_draws)
  }

  @canvas.host_update_render_stats(
    total_draws,
    self.renderer.subchunk_count(),
    packed_draws,
    self.v3_enabled,
    self.renderer.frames_rendered(),
  )
  // Debug snap: the frame drawn above is still in the WebGL drawing buffer here.
  if self.pending_debug_snap {
    self.pending_debug_snap = false
    self.save_debug_snap()
  }
}

///|
/// `YYYYMMDDTHHMMSSZ` for a Unix time in milliseconds (UTC, proleptic Gregorian).
fn debug_snap_utc_stamp(epoch_ms : Double) -> String {
  let ms = if epoch_ms == epoch_ms && epoch_ms > 0.0 && epoch_ms < 4.0e14 {
    epoch_ms
  } else {
    0.0
  }
  let total_s = (ms / 1000.0).to_int64()
  let days = total_s / 86400L
  let rem = (total_s % 86400L).to_int()
  // Civil date from a day count (Howard Hinnant's algorithm).
  let z = days + 719468L
  let era = z / 146097L
  let doe = (z - era * 146097L).to_int()
  let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
  let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
  let mp = (5 * doy + 2) / 153
  let day = doy - (153 * mp + 2) / 5 + 1
  let month = if mp < 10 { mp + 3 } else { mp - 9 }
  let year = yoe + era.to_int() * 400 + (if month <= 2 { 1 } else { 0 })
  fn two(n : Int) -> String {
    if n < 10 { "0\{n}" } else { n.to_string() }
  }
  "\{year}\{two(month)}\{two(day)}T\{two(rem / 3600)}\{two(rem % 3600 / 60)}\{two(rem % 60)}Z"
}

///|
/// Asks for a debug snap (PNG of the next frame plus a state JSON). Safe to call at
/// any time; a second request before the frame is drawn changes nothing.
fn LiveBrowserApp::request_debug_snap(self : LiveBrowserApp) -> Unit {
  self.pending_debug_snap = true
}

///|
/// Full state JSON for a debug snap. Every section is the same text the QA bridge returns.
fn LiveBrowserApp::debug_snap_json(
  self : LiveBrowserApp,
  now_ms : Double,
  stamp : String,
  png_file : String,
  png_saved : Bool,
) -> String {
  let world = self.dispatch_bridge_op("getWorldStatus", "")
  let audit = self.dispatch_bridge_op("getVisualAuditState", "")
  let audio = self.dispatch_bridge_op("getAudioDebug", "")
  let player = "{\"x\":\{nav_safe_finite(self.cam_x, 0.0)},\"eyeY\":\{nav_safe_finite(self.cam_eye_y, 0.0)},\"z\":\{nav_safe_finite(self.cam_z, 0.0)},\"yaw\":\{nav_safe_finite(self.cam_yaw, 0.0)},\"pitch\":\{nav_safe_finite(self.cam_pitch, 0.0)},\"health\":\{self.cur_health},\"hunger\":\{self.cur_hunger},\"dead\":\{self.cur_dead},\"flying\":\{self.fly_enabled},\"playing\":\{self.playing},\"inWater\":\{self.cur_in_water},\"timeSec\":\{nav_safe_finite(self.time_sec, 0.0)},\"daylight\":\{nav_safe_finite(self.cur_daylight, 0.0)}}"
  "{\"schema\":\"selunecraft-debug-snap/1\",\"timestampUtc\":\"\{stamp}\",\"timestampMs\":\{now_ms.to_int64()},\"seed\":\"\{self.world_seed}\",\"page\":\{@canvas.host_page_info_json()},\"pngFile\":\"\{png_file}\",\"pngSaved\":\{png_saved},\"player\":\{player},\"worldStatus\":\{world},\"inputDebug\":\{self.input_debug_json()},\"visualAuditState\":\{audit},\"perfSnapshot\":\{self.perf_snapshot_json()},\"audioDebug\":\{audio}}"
}

///|
/// Saves the frame that was just drawn as a PNG and the state as JSON, with matching
/// names. Runs inside the animation-frame callback, after the scene is rendered.
/// Posts straight to the local play server's default `target/bugshots/` directory
/// when available (no Save-As prompt), and falls back to browser downloads on
/// static hosting.
fn LiveBrowserApp::save_debug_snap(self : LiveBrowserApp) -> Unit {
  let now_ms = @canvas.host_now_ms()
  let stamp = debug_snap_utc_stamp(now_ms)
  let base = "selunecraft-debug-\{stamp}-seed\{self.world_seed}"
  let png_file = "\{base}.png"
  let png_data_url = @canvas.host_capture_canvas_png_data_url("gl-canvas")
  let png_saved = png_data_url.length() > 0
  let json = self.debug_snap_json(now_ms, stamp, png_file, png_saved)
  @canvas.host_save_debug_snap_payload(base, png_data_url, json, fn(msg) {
    self.show_toast(msg)
  })
}

///|
fn LiveBrowserApp::schedule_next_frame(self : LiveBrowserApp) -> Unit {
  let _ = @canvas.CanvasPort::request_raf(self.canvas_port, fn(ts) {
    self.schedule_next_frame()
    self.on_frame(ts)
  })
}

///|
/// Boots the 100% pure-MoonBit browser application (no-op in non-browser/native headless contexts).
pub fn boot_browser_app() -> Unit {
  if !@canvas.host_is_browser() {
    return
  }
  let init_w = @canvas.host_window_width()
  let init_h = @canvas.host_window_height()
  let init_dpr = @canvas.host_window_dpr()
  let shell = match
    @shell_v3.ShellV3::new_headless(
      css_width=init_w,
      css_height=init_h,
      dpr=init_dpr,
      arena_bytes=2097152,
    ) {
    Ok(s) => s
    Err(_) => return
  }
  let canvas_port = @canvas.BrowserCanvasPort::new_headless("gl-canvas")
  canvas_port.bootstrap()
  match shell.bootstrap(canvas_port) {
    Ok(_) => ()
    Err(_) => return
  }
  let gl_port = @webgl2.BrowserWebGL2Port::new_headless(shell.arena())
  let ch = gl_port.register_canvas_by_id("gl-canvas")
  if ch <= 0 {
    @canvas.host_el_set_hidden("play-error-recovery", false)
    @canvas.host_el_set_class("play-error-recovery", "hidden", false)
    @canvas.host_el_set_text("status-banner", "WebGL2 context unavailable.")
    return
  }
  gl_port.bootstrap(1, ch)
  let snap = shell.controller().viewport()
  let renderer = match
    @render_v3.RendererV3::init(
      gl_port,
      shell.arena(),
      snap.backing_width,
      snap.backing_height,
    ) {
    Ok(r) => r
    Err(_) => {
      @canvas.host_el_set_hidden("play-error-recovery", false)
      @canvas.host_el_set_class("play-error-recovery", "hidden", false)
      @canvas.host_el_set_text("status-banner", "WebGL2 context unavailable.")
      return
    }
  }
  renderer.init_live_primitives(gl_port)
  gl_port.set_viewport(0, 0, snap.backing_width, snap.backing_height)

  let atlas = @atlas_v3.AtlasV3::build()
  let hud = @hud_v3.HudState::new()
  let opfs_port = @opfs.BrowserOpfsPort::new_headless(
    shell.arena(),
    app_namespace=@storage_v3.SELUNECRAFT_OPFS_NAMESPACE,
  )
  opfs_port.bootstrap(1)
  let idb_port = @idb.BrowserIndexedDb::new(client_id="selunecraft-v3")
  let store = @storage_v3.V3RegionStore::new(opfs_port, idb_port)
  let session = @storage_v3.V3HydrationSession::new(
    store,
    "selunecraft-v3-default",
  )
  let worker_port = @jworker.BrowserWorkerPort::new_headless(shell.arena())
  worker_port.bootstrap(1)
  let worker_cfg : @jworker.WorkerModuleConfig = {
    pinned_url: APP_V3_WORKER_URL,
    expected_digest: APP_V3_WORKER_DIGEST,
    abi_version: @jworker.WORKER_ABI_VERSION,
    schema_version: @jworker.WORKER_SCHEMA_VERSION,
  }
  let worker_client = @worker_v3.V3WorkerClient::new(worker_port, worker_cfg)
  let audio_port = @webaudio.BrowserWebAudioPort::new_headless()
  let media_port = @webaudio.BrowserMediaDeckPort::new_headless()
  let audio = @audio_v3.SelunecraftAudioEngine::new(audio_port, media_port)

  let app : LiveBrowserApp = {
    shell,
    canvas_port,
    gl_port,
    renderer,
    atlas,
    hud,
    opfs_port,
    idb_port,
    store,
    session,
    worker_port,
    worker_client,
    audio_port,
    media_port,
    audio,
    world_id: "selunecraft-v3-default",
    world_seed_lo: 42,
    world_seed_hi: 0,
    world_seed: 42UL,
    store_open: false,
    world_storage_ready: false,
    world_ready_waiters: [],
    hydration_epoch: 0,
    in_flight_hydrations: 0,
    pending_persists: 0,
    persist_waiters: [],
    retry_timer_id: 0,
    last_persist_unsaved: false,
    worker_started: false,
    playing: false,
    world_entered_or_loaded: false,
    v3_enabled: false,
    last_raw_state: "",
    cam_x: 56.5,
    cam_y: 20.0,
    cam_eye_y: 21.62,
    cam_z: 56.5,
    cam_yaw: 0.0,
    cam_pitch: -0.25,
    cur_tod: 0.25,
    cur_lunar: 0,
    cur_daylight: 1.0,
    cur_in_water: false,
    cur_pending_loads: 0,
    aspect: snap.backing_width.to_double() / snap.backing_height.to_double(),
    time_sec: 0.0,
    last_ts: 0.0,
    warmed_frames: 0,
    alloc_reset_done: false,
    pump_timer_id: 0,
    key_w: false,
    key_s: false,
    key_a: false,
    key_d: false,
    key_space: false,
    key_shift: false,
    key_ctrl: false,
    key_c: false,
    key_i: false,
    key_j: false,
    key_k: false,
    key_l: false,
    break_held: false,
    has_entered_once: false,
    lock_state: "None",
    raw_unsupported_latched: @canvas.host_is_linux_platform(),
    lock_attempt_id: 0,
    active_lock_request_id: 0,
    active_lock_epoch: 0,
    pending_promise_token: 0,
    pending_void_lock: false,
    void_lock_abandoned_until_settled: false,
    lock_timeout_id: 0,
    lock_call_count: 0,
    escape_cooldown_until_ms: 0.0,
    escape_pause_guard_until_ms: 0.0,
    programmatic_exit_in_flight: false,
    timed_out_lock_exit_pending: false,
    was_dom_locked: false,
    last_release_reason: "None",
    zombie_suspected: false,
    needs_recovery_gesture: false,
    zombie_detections: 0,
    recovery_count: 0,
    suppress_pointer_up_action: false,
    lock_confirmed_at_ms: 0.0,
    lock_grace_until_ms: 0.0,
    first_nonzero_guard_pending: false,
    last_locked_client_x: 0.0,
    last_locked_client_y: 0.0,
    has_last_locked_client: false,
    zero_rel_stream_start_ms: 0.0,
    input_epoch: @scweb.mc_nav_epoch(),
    frame_seq: 0,
    focused_settings_input: "",
    prev_modal_open: false,
    in_sync_user_gesture: false,
    last_w_press_ms: 0.0,
    double_tap_sprint_active: false,
    has_active_pointer: false,
    active_pointer_id: -1,
    active_pointer_button: -1,
    active_pointer_epoch: -1,
    active_pointer_had_buttons: false,
    pointer_captured: false,
    drag_engaged: false,
    last_drag_x: 0.0,
    last_drag_y: 0.0,
    drag_total_dist: 0.0,
    unlocked_mine_timer_id: 0,
    unlocked_mine_started: false,
    active_press_kind: "None",
    unwrapped_yaw: 0.0,
    last_wrapped_yaw: 0.0,
    has_last_wrapped_yaw: false,
    last_sample_ms: 0.0,
    last_eligible_look_ms: 0.0,
    last_pointer_look_ms: 0.0,
    stall_timer_start_ms: 0.0,
    stall_hint_visible: false,
    prev_step_x: 56.0,
    prev_step_y: 24.0,
    prev_step_z: 56.0,
    has_prev_step_pos: false,
    last_horiz_step: 0.0,
    last_est_vy: 0.0,
    last_step_dt_sec: 0.016,
    cur_on_ground: true,
    prev_on_ground: true,
    cur_ground_block: 1,
    cur_sky_light: 15,
    cur_hit_block: 1,
    last_amb_update_sec: -1.0,
    cur_creative: false,
    cur_slot: 0,
    cur_held_block_id: 0,
    cur_held_gear_id: 0,
    cur_held_item_label: "",
    cur_held_top: 0,
    cur_held_side: 1,
    cur_held_bottom: 2,
    swing_progress: 0.0,
    idle_tod_frames: 0,
    cur_hit: false,
    cur_hit_bx: 0,
    cur_hit_by: 0,
    cur_hit_bz: 0,
    cur_broken: 0,
    cur_placed: 0,
    fps_frames: 0,
    fps_accum_ms: 0.0,
    hud_last_fps: -1,
    hud_last_chunks: -1,
    hud_last_quads: -1,
    hud_last_sky: "",
    hud_last_lunar: -1,
    hud_last_mode: "",
    hud_last_broken: -1,
    hud_last_placed: -1,
    hud_last_pos: "",
    hud_last_target: "",
    cur_health: 20,
    cur_hunger: 20,
    cur_oxygen: 10,
    cur_dead: false,
    cur_death_cause: "",
    hud_last_health: -1,
    hud_last_hunger: -1,
    hud_last_oxygen: -1,
    hud_last_in_water: false,
    hud_last_creative: false,
    hud_last_dead: false,
    hud_last_biome: "",
    hud_last_crosshair_hidden: false,
    hud_mining_bar_visible: false,
    hurt_timer_id: 0,
    hud_last_journey_title: "",
    hud_last_journey_hint: "",
    hud_last_journey_dist: "",
    hud_last_journey_bearing: "",
    vitals_change_gen: 0,
    last_dirty_gen: -1,
    last_scanned_ost_num: -1,
    active_screen: "",
    container_x: 0,
    container_y: 0,
    container_z: 0,
    bench_open: false,
    fly_enabled: false,
    pending_fly_toggle: false,
    selected_mode_creative: false,
    selected_difficulty: 0,
    mouse_sensitivity: 1.0,
    fov_deg: 72.0,
    render_dist: 96.0,
    invert_y: false,
    vol_master: 1.0,
    vol_music: 0.60,
    vol_ambience: 0.80,
    vol_sfx: 0.90,
    audio_unlocked: false,
    audio_muted: false,
    hud_last_audio_prompt: false,
    ost_adaptive: true,
    ost_index: 1,
    cur_ost_track: "",
    toast_timer_id: 0,
    pending_debug_snap: false,
    last_reseed_press_ms: 0.0,
    glb_manifest_loaded: false,
    glb_parsed_count: 0,
    glb_error_count: 0,
    glb_expected_count: 59,
    context_restore_errors: 0,
    perf_menu_open: false,
    perf_ring_idx: 0,
    perf_ring_count: 0,
    perf_last_dom_ms: 0.0,
    perf_last_draws: 0,
    perf_gpu_label: "",
    bench_running: false,
    bench_count: 0,
    bench_peak_heap_kib: -1,
    bench_completed: false,
    bench_completed_samples: 0,
    bench_avg_fps: 0.0,
    bench_low_fps: 0.0,
    bench_p95_ms: 0.0,
    bench_p99_ms: 0.0,
    bench_max_frame_allocs: 0,
    perf_last_bench_report: "",
  }
  let _ = gl_port.attach_context_listeners(
    fn() { () },
    fn(_gen) {
      match renderer.on_context_restored_live(gl_port) {
        Ok(_) => ()
        Err(_) => {
          app.context_restore_errors = app.context_restore_errors + 1
          app.show_toast("WebGL context restore error")
        }
      }
    },
  )
  app.build_hud_dom()
  app.audio_port.bootstrap(1, app.shell.arena())
  app.audio.preload_manifests()
  app.load_all_glb_models()

  // Wire browser input & UI callbacks directly to pure MoonBit navigation/camera kernel handlers
  @canvas.host_on_resize(fn(w, h, dpr) { app.apply_resize(w, h, dpr) })
  @canvas.host_on_wheel(fn(delta_y) {
    if !app.playing || app.is_any_modal_open() {
      return
    }
    if delta_y > 0.0 {
      let _ = app.select_slot(app.cur_slot + 1)
    } else if delta_y < 0.0 {
      let _ = app.select_slot(app.cur_slot - 1)
    }
  })
  app.wire_input_nav_listeners()
  app.wire_all_ui_controls()

  // Expose thin verification & telemetry bridge delegating 100% to pure MoonBit
  @canvas.host_expose_runtime_bridge(
    APP_GLOBAL_BRIDGE_NAME,
    fn() { app.playing },
    fn(on) { app.enable_v3_mode(on) },
    fn() { app.last_raw_state },
    fn() { nav_safe_finite(@scweb.mc_cam_yaw(), app.cam_yaw) },
    fn() { nav_safe_finite(@scweb.mc_cam_pitch(), app.cam_pitch) },
    fn(s) { app.select_slot(s) },
    fn(cx, cz) { @scweb.mc_v3_is_pending(cx, cz) },
    fn() {
      let before_broken = app.cur_broken
      let broken = @scweb.mc_break()
      if !app.cur_creative {
        let _ = @scweb.mc_set_break_held(true)
        for _step = 0; _step < 40; _step = _step + 1 {
          let raw = @scweb.mc_step(
            0.05, 0.0, 0.0, 0.0, app.cam_yaw, app.cam_pitch, false, false, 0.0, 0,
          )
          app.sync_state_from_json(raw)
          if app.cur_broken > before_broken {
            break
          }
        }
        let _ = @scweb.mc_set_break_held(false)
      }
      app.drain_dirty_and_evicted(true)
      app.sync_state_from_json(
        @scweb.mc_step(
          0.0,
          0.0,
          0.0,
          0.0,
          app.cam_yaw,
          app.cam_pitch,
          false,
          false,
          0.0,
          0,
        ),
      )
      broken
    },
    fn() {
      let placed = @scweb.mc_place()
      app.drain_dirty_and_evicted(true)
      app.sync_state_from_json(
        @scweb.mc_step(
          0.0,
          0.0,
          0.0,
          0.0,
          app.cam_yaw,
          app.cam_pitch,
          false,
          false,
          0.0,
          0,
        ),
      )
      placed
    },
    fn(cx, cz, on_res) {
      app.when_world_storage_ready(fn() {
        app.when_persists_idle(fn() {
          let _ = app.store.read_chunk(app.world_id, cx, cz, fn(res) {
            match res {
              Ok(@opfs.Found(rec)) =>
                on_res(true, rec.revision.to_double(), rec.payload)
              _ => on_res(false, 0.0, Bytes::make(0, b'\x00'))
            }
          })
        })
      })
    },
    fn(on_saved) {
      app.save_world_durable(fn(ok, bytes, conflict, _msg) {
        on_saved(if conflict { -1 } else if ok { bytes } else { 0 })
      })
    },
    fn(op, arg) { app.dispatch_bridge_op(op, arg) },
  )
  bind_extended_debug_methods()
  // Parent launcher acknowledged save & exit handshake (`SC2-NAV-013`, `F8c`)
  @canvas.host_on_parent_exit_request(fn(req_id_json, discard) {
    app.reset_input_ownership(clear_zombie=false, exit_lock=true)
    let payload = "{\"requestId\":" +
      req_id_json +
      ",\"discard\":" +
      (if discard { "true" } else { "false" }) +
      "}"
    @canvas.host_call_mbt_async("requestLauncherExitAsync", payload, fn(
      ok,
      raw,
    ) {
      let mut outcome = "failed"
      let mut save_rev = 0
      let mut err = ""
      if ok {
        let parsed = @json.parse(raw) catch { _ => @json.null }
        match parsed {
          Object(obj) => {
            let p_out = json_str_or(obj, "outcome", "")
            let p_saved = json_bool_or(obj, "saved", false)
            let p_rev = json_num_or(
              obj,
              "saveRev",
              json_num_or(obj, "rev", 0.0),
            ).to_int()
            let p_err = json_str_or(obj, "error", "")
            save_rev = p_rev
            if p_saved && (p_out == "saved" || p_out == "clean") {
              outcome = p_out
            } else {
              outcome = "failed"
              err = if p_err.length() > 0 { p_err } else { "save_failed" }
            }
          }
          _ => {
            outcome = "failed"
            err = "malformed_exit_response"
          }
        }
      } else if !app.world_entered_or_loaded {
        outcome = "clean"
        save_rev = 0
      } else {
        outcome = "failed"
        err = if raw.length() > 0 { raw } else { "host_save_bridge_unavailable" }
      }
      let saved = outcome == "saved" || outcome == "clean"
      @canvas.host_post_parent_exit_ready(
        req_id_json, outcome, saved, save_rev, err,
      )
    })
  })

  // Boot from URL query params or show title overlay + Resume Saved World
  let seed = parse_int_or(@canvas.host_query_param("seed"), 42)
  let mode = @canvas.host_query_param("mode")
  let autostart = @canvas.host_query_param("autostart") == "1"
  let has_saved = @canvas.host_storage_get(SAVE_STORAGE_KEY).length() > 0
  @canvas.host_el_set_hidden("btn-resume-save", !has_saved)
  @canvas.host_el_set_text(
    "status-banner",
    "Ready — Pure MoonBit Engine · 5 Biomes · 59 Models",
  )
  if autostart {
    app.start_new_world(
      seed,
      mode == "creative" || mode == "CREATIVE",
      passive_autostart=true,
    )
  } else {
    app.sync_state_from_json(@scweb.mc_init(seed))
    app.open_world_storage(@scweb.mc_world_id(), create_new=true, fn() { () })
    let _ = app.enable_v3_mode(true)
    app.render_vitals_svg_dom()
    app.render_lunar_phase_svg()
    app.refresh_hotbar_from_inventory()
    app.sync_crosshair_visibility()
    @canvas.host_el_set_hidden("pause-actions", true)
    @canvas.host_el_set_hidden("title-overlay", false)
  }
  app.schedule_next_frame()
}
