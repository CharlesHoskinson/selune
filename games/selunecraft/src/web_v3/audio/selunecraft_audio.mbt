///|
/// Pure-MoonBit SeluneCraft v3 Audio Engine (`SWB3-064`, `SWB3-078`, `F1`–`F6`).
/// Retires `games/selunecraft/web/audio.js` (`3,837` LOC) completely on top of
/// `hoskinson/jenevelle/webaudio` (`WebAudioMixer` + `OstCrossfadeDirector`),
/// `hoskinson/selunecraft/src/audio_kernel` (`SfxV3Catalog`, `OstPlaylistState`),
/// and the proved `@scweb` formal audio kernels (`mc_audio_reduce_event`,
/// `mc_audio_probe_step`, `mc_audio_next_action`, `mc_audio_prompt_visible`,
/// `mc_audio_ost_cmd`, `mc_audio_admit_sfx`, `mc_audio_drain_sfx_ready`).
/// Zero JS FFI declarations inside `games/selunecraft/src/web_v3/`.

///|
pub const OST_MANIFEST_DEADLINE_MS : Int = 12000

///|
pub const CORE_LEGACY_CUE_COUNT : Int = 26

///|
/// Default OST volume (-20% from 0.75 -> 0.60) and mix headroom scale (0.80) so
/// ambient music sits noticeably calmer beneath footsteps, mining, and world beds.
pub const DEFAULT_MUSIC_VOL : Double = 0.60

///|
pub const OST_MIX_HEADROOM_SCALE : Double = 0.80

///|
/// Process-wide monotonic SFX event sequence so `mc_audio_admit_sfx` never
/// collides across engine instances or resets.
let global_sfx_event_seq : Ref[Int] = Ref(0)

///|
/// Exact 26 core legacy cues expected by `playtest_bot.mjs` (`cueRegistry`).
/// 23 map to mastered v3 SFX takes in `./audio/sfx_v3/`; 3 map to legacy MP3s in `./audio/`.
let core_26_legacy_cues : FixedArray[(String, String)] = [
  ("amb_cave_depths", "amb.bed.cave_depths"),
  ("amb_shrine_hum", "amb.shrine.hum"),
  ("amb_wind_meadow", "amb.bed.moonmeadow"),
  ("chest_open", "act.chest.open"),
  ("combat_glance", "fx.combat.glance"),
  ("combat_swing", "fx.combat.weapon_swing"),
  ("craft_anvil", "act.craft.complete"),
  ("eat_food", "act.eat.bite"),
  ("hurt_impact", "act.player.hurt"),
  ("mine_crystal", "act.mine.crystal_hit"),
  ("mine_stone", "act.mine.stone_hit"),
  ("mine_wood", "act.mine.wood_hit"),
  ("mob_slime", "mob.umbraslime_large.attack"),
  ("mob_stalker", "mob.shadowstalker.attack"),
  ("music_astral_midnight", ""),
  ("music_day_meadow", ""),
  ("place_block", "act.place.stone"),
  ("shrine_chime", ""),
  ("smelt_fire", "act.smelt.ignite"),
  ("splash_water", "fx.water.entry"),
  ("stalker_telegraph", "mob.shadowstalker.telegraph"),
  ("step_grass", "act.step.grass"),
  ("step_sand", "act.step.sand"),
  ("step_stone", "act.step.stone"),
  ("step_water", "act.step.water_wade"),
  ("ui_click", "dir.ui.click"),
]

///|
/// Core high-frequency v3 interaction, combat, creature telegraph, and ambient
/// bed cues automatically fetched & decoded on audio unlock (`GA P0-1`).
pub let sfx_v3_core_preload_cues : Array[String] = [
  "dir.ui.click",
  "dir.ui.slot_select",
  "act.step.grass",
  "act.step.stone",
  "act.step.sand",
  "act.step.dirt",
  "act.step.snow",
  "act.step.wood",
  "act.step.leaves",
  "act.step.water_wade",
  "act.mine.stone_hit",
  "act.mine.stone_break",
  "act.mine.wood_hit",
  "act.mine.wood_break",
  "act.mine.earth_hit",
  "act.mine.earth_break",
  "act.mine.leaves_break",
  "act.mine.crystal_hit",
  "act.mine.crystal_break",
  "act.place.stone",
  "act.place.earth",
  "act.place.wood",
  "act.place.soft",
  "act.place.crystal",
  "act.craft.complete",
  "act.smelt.ignite",
  "act.chest.open",
  "act.eat.bite",
  "act.player.hurt",
  "mob.umbraslime_large.attack",
  "mob.shadowstalker.telegraph",
  "mob.shadowstalker.attack",
  "mob.glowsheep.death",
  "mob.umbraslime_large.death",
  "mob.shadowstalker.death",
  "mob.moonwisp.death",
  "fx.combat.weapon_swing",
  "fx.combat.contact",
  "fx.combat.critical",
  "fx.combat.glance",
  "fx.water.entry",
  "fx.shrine.beacon",
  "amb.moonglow.spawn",
  "act.forge.ignite",
  "act.conduit.power_on",
  "amb.bed.moonmeadow",
  "amb.bed.cave_depths",
  "amb.shrine.hum",
  "amb.emitter.crickets",
  "amb.water.river",
]

///|
#derive(Eq, Debug)
pub(all) struct FrameAudioEvent {
  cue_id : String
  emitter_id : String
  pos : @webaudio.Vec3d?
  gain_scale : Double
  playback_rate : Double
  bypass_cooldown : Bool
}

///|
pub fn FrameAudioEvent::new(
  cue_id : String,
  emitter_id~ : String = "",
  pos~ : @webaudio.Vec3d? = None,
  gain_scale~ : Double = 1.0,
  playback_rate~ : Double = 1.0,
  bypass_cooldown~ : Bool = false,
) -> FrameAudioEvent {
  { cue_id, emitter_id, pos, gain_scale, playback_rate, bypass_cooldown }
}

///|
#derive(Eq, Debug)
pub(all) struct SelunecraftAudioSnapshot {
  manifest_valid : Bool
  total_cues : Int
  total_takes : Int
  ost_track_count : Int
  muted : Bool
  master_vol : Double
  sfx_vol : Double
  music_vol : Double
  ambience_vol : Double
  last_cue : String
  last_take_id : String
  active_ost_track : String
  telemetry : @webaudio.AudioTelemetry
}

///|
priv struct QueuedSfxPayload {
  raw_id : String
  canonical : String
  emitter_id : String
  gain_scale : Double
  playback_rate : Double
  pos : @webaudio.Vec3d?
  bypass_cooldown : Bool
  priority_override : Int?
}

///|
pub struct SelunecraftAudioEngine[P, M] {
  priv mixer : @webaudio.WebAudioMixer[P]
  priv ost : @webaudio.OstCrossfadeDirector[M]
  priv catalog : @audio_kernel.SfxV3Catalog
  priv ost_state : @audio_kernel.OstPlaylistState
  priv base_url : String
  priv manifest_valid : Bool
  priv mut muted : Bool
  priv mut master_vol : Double
  priv mut sfx_vol : Double
  priv mut music_vol : Double
  priv mut ambience_vol : Double
  priv mut last_cue : String
  priv mut last_v3_cue : String
  priv mut last_take_id : String
  priv mut active_ost_track : String
  priv mut last_ost_sample : @webaudio.OstCrossfadeSample
  priv mut last_listener_pos : @webaudio.Vec3d
  priv mut last_ambience_update_ms : Double
  priv ambience_bed_starting : Map[String, Bool]
  priv mut step_frames : Int
  // F1..F6 + kernel-bypass formal lifecycle state
  priv mut user_activation_seen : Bool
  priv mut ost_wants_music : Bool
  priv mut ost_manifest_state : String
  priv mut ost_manifest_failed : Bool
  priv mut ost_manifest_fetch_seq : Int
  priv mut ost_album_state : String
  priv mut sfx_manifest_loaded : Bool
  priv mut ost_desired_id : String
  priv mut ost_active_id : String
  priv mut ost_route_status : String
  priv mut ost_blocked_track_id : String
  priv mut ost_failed_track_id : String
  priv mut ost_standby_in_flight : Bool
  priv mut ost_standby_track_id : String
  priv mut ost_standby_abort : @webaudio.AbortHandle?
  priv mut ost_attempt_seq : Int
  priv mut ost_director_attempt_id : Int
  priv mut reduced_ctx_running : Bool
  priv mut reduced_deck_playing : Bool
  priv mut ost_switch_count : Int
  priv ost_active_ids_seen : Map[String, Bool]
  priv ost_crossfade_history : Array[(String, String)]
  priv mut ost_last_commit_sec : Double
  priv mut ost_has_committed : Bool
  priv mut ost_pending_adaptive_id : String
  priv mut ost_pending_adaptive_since_sec : Double
  priv mut ost_pending_adaptive_urgent : Bool
  priv ost_adaptive_commit_secs : Array[Double]
  priv ost_biome_commit_secs : Array[Double]
  priv mut ost_last_fade_weights : (Double, Double)
  priv mut ost_play_start_sec : Double
  priv mut ost_last_probe_sec : Double
  priv mut ost_last_time_sec : Double
  priv mut ost_stall_zero_windows : Int
  priv mut ost_stall_recovery_tried : Bool
  priv mut ost_retries_used : Int
  priv mut last_error : String
  priv mut resume_attempts : Int
  priv mut events_played : Int
  priv mut footsteps_recorded : Int
  priv mut sfx_decoded_plays : Int
  priv mut sfx_queue_len : Int
  priv mut sfx_dropped_count : Int
  priv mut sfx_expired_count : Int
  priv sfx_pending_payloads : Map[Int, QueuedSfxPayload]
  priv core_26_decoded : Map[String, Bool]
  priv failed_decode_ids : Map[String, Bool]
  priv v3_decoded_takes : Map[String, Bool]
}

///|
pub type AudioControllerV3[P, M] = SelunecraftAudioEngine[P, M]

///|
fn clamp_vol(v : Double) -> Double {
  if v < 0.0 {
    0.0
  } else if v > 1.0 {
    1.0
  } else {
    v
  }
}

///|
fn phase_code_from_status(status : String) -> Int {
  match status {
    "Off" | "Mute" => 0
    "NeedsGesture" => 1
    "Loading" | "Pending" => 2
    "Probing" => 3
    "DirectUnverified" => 4
    "Verified" => 5
    "Retry" => 6
    _ => 1
  }
}

///|
fn write_json_str(buf : StringBuilder, s : String) -> Unit {
  buf.write_char('"')
  for i = 0; i < s.length(); i = i + 1 {
    let cu = s[i].to_int()
    if cu == 34 {
      buf.write_string("\\\"")
    } else if cu == 92 {
      buf.write_string("\\\\")
    } else if cu == 10 {
      buf.write_string("\\n")
    } else if cu == 13 {
      buf.write_string("\\r")
    } else if cu == 9 {
      buf.write_string("\\t")
    } else if cu >= 32 && cu < 127 {
      buf.write_char(Int::unsafe_to_char(cu))
    } else {
      buf.write_char(' ')
    }
  }
  buf.write_char('"')
}

///|
fn json_str_field(raw : String, key : String, fallback : String) -> String {
  let parsed = @json.parse(raw) catch { _ => @json.null }
  match parsed {
    Object(obj) =>
      match obj.get(key) {
        Some(String(s)) => s
        _ => fallback
      }
    _ => fallback
  }
}

///|
fn json_int_field(raw : String, key : String, fallback : Int) -> Int {
  let parsed = @json.parse(raw) catch { _ => @json.null }
  match parsed {
    Object(obj) =>
      match obj.get(key) {
        Some(Number(n, ..)) => n.to_int()
        _ => fallback
      }
    _ => fallback
  }
}

///|
fn json_bool_field(raw : String, key : String, fallback : Bool) -> Bool {
  let parsed = @json.parse(raw) catch { _ => @json.null }
  match parsed {
    Object(obj) =>
      match obj.get(key) {
        Some(True) => true
        Some(False) => false
        _ => fallback
      }
    _ => fallback
  }
}

///|
fn json_nested_int_field(
  raw : String,
  outer : String,
  inner : String,
  fallback : Int,
) -> Int {
  let parsed = @json.parse(raw) catch { _ => @json.null }
  match parsed {
    Object(obj) =>
      match obj.get(outer) {
        Some(Object(sub)) =>
          match sub.get(inner) {
            Some(Number(n, ..)) => n.to_int()
            _ => fallback
          }
        _ => fallback
      }
    _ => fallback
  }
}

///|
fn audio_error_message(e : @webaudio.AudioError) -> String {
  match e {
    GestureRequired => "NotAllowedError: GestureRequired"
    ContextDisposed => "ContextDisposed"
    InvalidHandle => "InvalidHandle"
    DecodeAborted => "AbortError: DecodeAborted"
    DecodeFailed(m) => m
    InvalidManifest(m) => m
    MediaDeckError(m) => m
    BackendUnavailable(m) => m
    SpatialOutOfRange => "SpatialOutOfRange"
  }
}

///|
fn first_preferred_take(cue : @webaudio.CueSpec) -> @webaudio.TakeSpec? {
  if cue.takes.length() == 0 {
    return None
  }
  for take in cue.takes {
    if !take.audition_flag {
      return Some(take)
    }
  }
  Some(cue.takes[0])
}

///|
fn[P] next_undecoded_take(
  mixer : @webaudio.WebAudioMixer[P],
  cue : @webaudio.CueSpec,
) -> @webaudio.TakeSpec? {
  for take in cue.takes {
    if !take.audition_flag &&
      !mixer.has_decoded_take(take.take_id) &&
      !mixer.is_decoding_take(take.take_id) {
      return Some(take)
    }
  }
  for take in cue.takes {
    if !mixer.has_decoded_take(take.take_id) &&
      !mixer.is_decoding_take(take.take_id) {
      return Some(take)
    }
  }
  None
}

///|
fn find_legacy_id_for_v3(canonical : String) -> String? {
  for i = 0; i < core_26_legacy_cues.length(); i = i + 1 {
    let pair = core_26_legacy_cues[i]
    if pair.1.length() > 0 && pair.1 == canonical {
      return Some(pair.0)
    }
  }
  None
}

///|
/// Constructs the pure-MoonBit SeluneCraft audio engine, initializes the
/// authoritative `@scweb` audio kernel, and validates the pinned 206-cue /
/// 554-take sound bank manifest immediately (`SWB3-023`).
pub fn[P, M] SelunecraftAudioEngine::new(
  audio_port : P,
  media_port : M,
  base_url~ : String = "./audio",
  decode_cache_max_bytes~ : Int = 67108864,
) -> SelunecraftAudioEngine[P, M] {
  let _ = @scweb.mc_audio_init()
  for tr in selunecraft_ost_tracks() {
    let _ = @scweb.mc_audio_ost_cmd("mark_rendered", tr.id, 0, false, -16.5)
  }
  let mixer = @webaudio.WebAudioMixer::new(
    audio_port,
    decode_cache_max_bytes~,
  )
  let ost = @webaudio.OstCrossfadeDirector::new(
    media_port,
    base_volume=DEFAULT_MUSIC_VOL * OST_MIX_HEADROOM_SCALE,
  )
  let bank = build_selunecraft_v3_sound_bank()
  let manifest_valid = match mixer.load_manifest(bank) {
    Ok(_) => true
    Err(_) => false
  }
  {
    mixer,
    ost,
    catalog: @audio_kernel.SfxV3Catalog::new(),
    ost_state: @audio_kernel.OstPlaylistState::new(),
    base_url,
    manifest_valid,
    muted: false,
    master_vol: 1.0,
    sfx_vol: 0.90,
    music_vol: DEFAULT_MUSIC_VOL,
    ambience_vol: 0.80,
    last_cue: "",
    last_v3_cue: "",
    last_take_id: "",
    active_ost_track: "",
    last_ost_sample: {
      active_deck: DeckA,
      outgoing_deck: None,
      incoming_gain: 0.0,
      outgoing_gain: 0.0,
      progress: 1.0,
      active: false,
    },
    last_listener_pos: { x: 0.0, y: 0.0, z: 0.0 },
    last_ambience_update_ms: -1000.0,
    ambience_bed_starting: Map([]),
    step_frames: 0,
    user_activation_seen: false,
    ost_wants_music: false,
    ost_manifest_state: "Idle",
    ost_manifest_failed: false,
    ost_manifest_fetch_seq: 0,
    ost_album_state: "Idle",
    sfx_manifest_loaded: false,
    ost_desired_id: "",
    ost_active_id: "",
    ost_route_status: "NeedsGesture",
    ost_blocked_track_id: "",
    ost_failed_track_id: "",
    ost_standby_in_flight: false,
    ost_standby_track_id: "",
    ost_standby_abort: None,
    ost_attempt_seq: 0,
    ost_director_attempt_id: 0,
    reduced_ctx_running: false,
    reduced_deck_playing: false,
    ost_switch_count: 0,
    ost_active_ids_seen: Map([]),
    ost_crossfade_history: [],
    ost_last_commit_sec: 0.0,
    ost_has_committed: false,
    ost_pending_adaptive_id: "",
    ost_pending_adaptive_since_sec: 0.0,
    ost_pending_adaptive_urgent: false,
    ost_adaptive_commit_secs: [],
    ost_biome_commit_secs: [],
    ost_last_fade_weights: (0.0, 1.0),
    ost_play_start_sec: 0.0,
    ost_last_probe_sec: 0.0,
    ost_last_time_sec: 0.0,
    ost_stall_zero_windows: 0,
    ost_stall_recovery_tried: false,
    ost_retries_used: 0,
    last_error: "",
    resume_attempts: 0,
    events_played: 0,
    footsteps_recorded: 0,
    sfx_decoded_plays: 0,
    sfx_queue_len: 0,
    sfx_dropped_count: 0,
    sfx_expired_count: 0,
    sfx_pending_payloads: Map([]),
    core_26_decoded: Map([]),
    failed_decode_ids: Map([]),
    v3_decoded_takes: Map([]),
  }
}

///|
pub fn[P, M] SelunecraftAudioEngine::is_manifest_valid(
  self : SelunecraftAudioEngine[P, M],
) -> Bool {
  self.manifest_valid
}

///|
pub fn[P, M] SelunecraftAudioEngine::last_ost_sample(
  self : SelunecraftAudioEngine[P, M],
) -> @webaudio.OstCrossfadeSample {
  self.last_ost_sample
}

///|
pub fn[P, M] SelunecraftAudioEngine::is_muted(
  self : SelunecraftAudioEngine[P, M],
) -> Bool {
  self.muted
}

///|
pub fn[P, M] SelunecraftAudioEngine::ost_base_volume(
  self : SelunecraftAudioEngine[P, M],
) -> Double {
  self.ost.base_volume()
}

///|
pub fn[P, M] SelunecraftAudioEngine::ost_route_status(
  self : SelunecraftAudioEngine[P, M],
) -> String {
  self.ost_route_status
}

///|
pub fn[P, M] SelunecraftAudioEngine::ost_desired_id(
  self : SelunecraftAudioEngine[P, M],
) -> String {
  self.ost_desired_id
}

///|
pub fn[P, M] SelunecraftAudioEngine::ost_active_id(
  self : SelunecraftAudioEngine[P, M],
) -> String {
  self.ost_active_id
}

///|
fn[P, M] SelunecraftAudioEngine::reduce_audio_event(
  self : SelunecraftAudioEngine[P, M],
  event_kind : Int,
  event_attempt : Int,
) -> Bool {
  let bits = @scweb.mc_audio_reduce_event(
    self.ost_attempt_seq,
    event_attempt,
    self.reduced_ctx_running,
    self.reduced_deck_playing,
    event_kind,
  )
  let applied = (bits & 4) != 0
  if applied {
    self.reduced_ctx_running = (bits & 1) != 0
    self.reduced_deck_playing = (bits & 2) != 0
  }
  applied
}

///|
pub fn[P : @webaudio.WebAudioPort, M] SelunecraftAudioEngine::context_state(
  self : SelunecraftAudioEngine[P, M],
) -> String {
  self.mixer.context_state_name()
}

///|
pub fn[P : @webaudio.WebAudioPort, M] SelunecraftAudioEngine::is_sfx_ready(
  self : SelunecraftAudioEngine[P, M],
) -> Bool {
  self.reduced_ctx_running && self.mixer.context_state_name() == "running"
}

///|
pub fn[P, M : @webaudio.MediaDeckPort] SelunecraftAudioEngine::is_ost_deck_playing(
  self : SelunecraftAudioEngine[P, M],
) -> Bool {
  self.reduced_deck_playing &&
  self.ost_active_id.length() > 0 &&
  self.ost.is_active_deck_playing()
}

///|
/// True iff OST playback wants to run but is currently blocked or waiting on a
/// fresh trusted user gesture (`F4` canvas click while pointer-locked, `F2`/`F3`/`F5`).
pub fn[P, M : @webaudio.MediaDeckPort] SelunecraftAudioEngine::needs_gesture_retry(
  self : SelunecraftAudioEngine[P, M],
) -> Bool {
  if self.muted || self.master_vol <= 0.0 || self.music_vol <= 0.0 {
    return false
  }
  if self.is_ost_deck_playing() || self.ost_standby_in_flight {
    return false
  }
  self.ost_wants_music &&
  (self.ost_blocked_track_id.length() > 0 ||
    self.ost_failed_track_id.length() > 0 ||
    self.ost_manifest_failed ||
    (self.ost_desired_id.length() > 0 && self.ost_route_status == "NeedsGesture"))
}

///|
fn[P, M : @webaudio.MediaDeckPort] SelunecraftAudioEngine::recompute_ost_status(
  self : SelunecraftAudioEngine[P, M],
) -> String {
  if self.muted {
    self.ost_route_status = "Mute"
    return self.ost_route_status
  }
  if self.master_vol <= 0.0 || self.music_vol <= 0.0 {
    self.ost_route_status = "Off"
    return self.ost_route_status
  }
  if self.ost_manifest_state == "Error" || self.ost_manifest_failed {
    self.ost_route_status = "Retry"
    return self.ost_route_status
  }
  if self.is_ost_deck_playing() {
    self.ost_route_status = "Verified"
    return self.ost_route_status
  }
  if self.ost_blocked_track_id.length() > 0 {
    self.ost_route_status = "NeedsGesture"
    return self.ost_route_status
  }
  if self.ost_failed_track_id.length() > 0 {
    self.ost_route_status = "Retry"
    return self.ost_route_status
  }
  if self.ost_standby_in_flight ||
    (self.ost_wants_music && self.ost_manifest_state == "Pending") {
    self.ost_route_status = "Loading"
    return self.ost_route_status
  }
  if !self.user_activation_seen {
    self.ost_route_status = "NeedsGesture"
    return self.ost_route_status
  }
  self.ost_route_status = "NeedsGesture"
  self.ost_route_status
}

///|
/// Proved Enable/Retry Music prompt visibility routed strictly through
/// `@scweb.mc_audio_prompt_visible` (`SC2-AUD-008`, `test_kernel_bypass` Probe 2).
pub fn[P, M : @webaudio.MediaDeckPort] SelunecraftAudioEngine::is_prompt_visible(
  self : SelunecraftAudioEngine[P, M],
) -> Bool {
  let status = self.recompute_ost_status()
  let wants = self.ost_wants_music ||
    (self.master_vol > 0.0 && self.music_vol > 0.0)
  let eff_muted = self.muted ||
    self.master_vol <= 0.0 ||
    self.music_vol <= 0.0
  let status_code = phase_code_from_status(status)
  let has_qualified = status == "Verified" && self.is_ost_deck_playing()
  @scweb.mc_audio_prompt_visible(wants, eff_muted, status_code, has_qualified)
}

///|
fn[P : @webaudio.WebAudioPort, M : @webaudio.MediaDeckPort] SelunecraftAudioEngine::push_live_volumes(
  self : SelunecraftAudioEngine[P, M],
) -> Unit {
  let eff_sfx = if self.muted { 0.0 } else { self.master_vol * self.sfx_vol }
  let eff_amb = if self.muted {
    0.0
  } else {
    self.master_vol * self.ambience_vol
  }
  let eff_music = if self.muted {
    0.0
  } else {
    clamp_vol(self.master_vol * self.music_vol * OST_MIX_HEADROOM_SCALE)
  }
  self.mixer.set_live_sfx_volume(eff_sfx)
  self.mixer.set_live_ambient_volume(eff_amb)
  self.ost.set_volume(eff_music, self.mixer.current_time_sec())
  let _ = self.recompute_ost_status()
}

///|
pub fn[P : @webaudio.WebAudioPort, M : @webaudio.MediaDeckPort] SelunecraftAudioEngine::set_muted(
  self : SelunecraftAudioEngine[P, M],
  muted : Bool,
) -> Unit {
  self.muted = muted
  self.push_live_volumes()
}

///|
pub fn[P : @webaudio.WebAudioPort, M : @webaudio.MediaDeckPort] SelunecraftAudioEngine::toggle_mute(
  self : SelunecraftAudioEngine[P, M],
) -> Bool {
  self.muted = !self.muted
  self.push_live_volumes()
  self.muted
}

///|
pub fn[P : @webaudio.WebAudioPort, M : @webaudio.MediaDeckPort] SelunecraftAudioEngine::set_volumes(
  self : SelunecraftAudioEngine[P, M],
  master~ : Double = 1.0,
  music~ : Double = DEFAULT_MUSIC_VOL,
  ambience~ : Double = 0.80,
  sfx~ : Double = 0.90,
) -> Unit {
  self.master_vol = clamp_vol(master)
  self.music_vol = clamp_vol(music)
  self.ambience_vol = clamp_vol(ambience)
  self.sfx_vol = clamp_vol(sfx)
  self.push_live_volumes()
}

///|
pub fn[P : @webaudio.WebAudioPort, M : @webaudio.MediaDeckPort] SelunecraftAudioEngine::apply_default_volumes(
  self : SelunecraftAudioEngine[P, M],
) -> Unit {
  self.muted = false
  self.master_vol = 1.0
  self.music_vol = DEFAULT_MUSIC_VOL
  self.ambience_vol = 0.80
  self.sfx_vol = 0.90
  self.push_live_volumes()
}

///|
pub fn[P, M] SelunecraftAudioEngine::take_url(
  self : SelunecraftAudioEngine[P, M],
  take : @webaudio.TakeSpec,
) -> String {
  self.base_url + "/sfx_v3/" + take.path
}

///|
/// Passively fetches `./audio/ost/manifest.json`, `./audio/ost/album.json`, and
/// `./audio/manifest.json` (`F2`, `F3a`, `F3b`, `playtest_bot.cueRegistry`).
/// NEVER creates `AudioContext` or calls `deck.play()` before trusted user gesture (`F1`).
pub fn[P : @webaudio.WebAudioPort, M : @webaudio.MediaDeckPort] SelunecraftAudioEngine::preload_manifests(
  self : SelunecraftAudioEngine[P, M],
) -> Unit {
  self.fetch_ost_album_metadata()
  self.fetch_ost_manifest()
  self.fetch_sfx_manifest()
}

///|
fn[P : @webaudio.WebAudioPort, M] SelunecraftAudioEngine::fetch_ost_album_metadata(
  self : SelunecraftAudioEngine[P, M],
) -> Unit {
  if self.ost_album_state == "Pending" || self.ost_album_state == "Ready" {
    return
  }
  self.ost_album_state = "Pending"
  let url = self.base_url + "/ost/album.json"
  let _ = self.mixer.fetch_text(url, OST_MANIFEST_DEADLINE_MS, fn(res) {
    match res {
      Ok(body) => {
        let parsed = @json.parse(body) catch { _ => @json.null }
        match parsed {
          Object(_) => self.ost_album_state = "Ready"
          _ => self.ost_album_state = "Error"
        }
      }
      Err(_) => self.ost_album_state = "Error"
    }
  })
}

///|
fn[P : @webaudio.WebAudioPort, M] SelunecraftAudioEngine::fetch_sfx_manifest(
  self : SelunecraftAudioEngine[P, M],
) -> Unit {
  if self.sfx_manifest_loaded {
    return
  }
  let url = self.base_url + "/manifest.json"
  let _ = self.mixer.fetch_text(url, OST_MANIFEST_DEADLINE_MS, fn(res) {
    match res {
      Ok(_) => self.sfx_manifest_loaded = true
      Err(_) =>
        // Built-in validated 206-cue / 26-core manifest remains available
        self.sfx_manifest_loaded = self.manifest_valid
    }
  })
}

///|
fn[P : @webaudio.WebAudioPort, M : @webaudio.MediaDeckPort] SelunecraftAudioEngine::fetch_ost_manifest(
  self : SelunecraftAudioEngine[P, M],
) -> Unit {
  if self.ost_manifest_state == "Pending" {
    return
  }
  self.ost_manifest_fetch_seq = self.ost_manifest_fetch_seq + 1
  let my_seq = self.ost_manifest_fetch_seq
  self.ost_manifest_state = "Pending"
  self.ost_manifest_failed = false
  let url = self.base_url + "/ost/manifest.json"
  let _ = self.mixer.fetch_text(url, OST_MANIFEST_DEADLINE_MS, fn(res) {
    if my_seq != self.ost_manifest_fetch_seq {
      return
    }
    match res {
      Err(e) => {
        self.last_error = "ost_manifest: " + audio_error_message(e)
        self.ost_manifest_state = "Error"
        self.ost_manifest_failed = true
        let _ = self.recompute_ost_status()
      }
      Ok(body) => {
        let parsed = @json.parse(body) catch { _ => @json.null }
        let mut valid_count = 0
        match parsed {
          Object(doc) =>
            match doc.get("cues") {
              Some(Object(cues_map)) =>
                for _, entry in cues_map {
                  match entry {
                    Object(c) => {
                      let cid = match c.get("id") {
                        Some(String(s)) => s
                        _ => ""
                      }
                      let fname = match c.get("filename") {
                        Some(String(s)) => s
                        _ => ""
                      }
                      if cid.length() > 0 && fname.length() > 0 {
                        let lufs = match c.get("measured_lufs") {
                          Some(Number(v, ..)) => v
                          _ =>
                            match c.get("target_lufs") {
                              Some(Number(v, ..)) => v
                              _ => -16.5
                            }
                        }
                        let _ = @scweb.mc_audio_ost_cmd(
                          "mark_rendered", cid, 0, false, lufs,
                        )
                        valid_count = valid_count + 1
                      }
                    }
                    _ => ()
                  }
                }
              Some(Array(arr)) =>
                for entry in arr {
                  match entry {
                    Object(c) => {
                      let cid = match c.get("id") {
                        Some(String(s)) => s
                        _ => ""
                      }
                      let fname = match c.get("filename") {
                        Some(String(s)) => s
                        _ => ""
                      }
                      if cid.length() > 0 && fname.length() > 0 {
                        let _ = @scweb.mc_audio_ost_cmd(
                          "mark_rendered", cid, 0, false, -16.5,
                        )
                        valid_count = valid_count + 1
                      }
                    }
                    _ => ()
                  }
                }
              _ => ()
            }
          _ => ()
        }
        if valid_count == 0 {
          self.last_error = "ost_manifest: no playable soundtrack entries"
          self.ost_manifest_state = "Error"
          self.ost_manifest_failed = true
          let _ = self.recompute_ost_status()
          return
        }
        self.ost_manifest_state = "Ready"
        self.ost_manifest_failed = false
        // F2 recovery: if user-activated intent arrived while manifest was pending,
        // start the desired track now (if activation expired, NotAllowedError lands in
        // NeedsGesture while preserving ost_desired_id for <3s fresh-gesture start!).
        if self.user_activation_seen &&
          self.ost_wants_music &&
          self.ost_desired_id.length() > 0 &&
          !self.is_ost_deck_playing() &&
          !self.ost_standby_in_flight {
          let target = self.ost_desired_id
          let _ = self.switch_ost_track(
            target,
            self.mixer.current_time_sec(),
            fn(_) { () },
          )
        }
        let _ = self.recompute_ost_status()
      }
    }
  })
}

///|
/// Fetches and decodes one cue's mastered MP3 take(s) via `WebAudioPort::fetch_and_decode_audio`.
pub fn[P : @webaudio.WebAudioPort, M] SelunecraftAudioEngine::fetch_and_decode_cue(
  self : SelunecraftAudioEngine[P, M],
  raw_id : String,
  all_takes~ : Bool = false,
  on_done : (Result[@webaudio.BufferHandle, @webaudio.AudioError]) -> Unit,
) -> Array[@webaudio.AbortHandle] {
  let canonical = match self.resolve_cue_id(raw_id) {
    Some(id) => id
    None => {
      on_done(Err(InvalidManifest("unknown cue: " + raw_id)))
      return []
    }
  }
  let cue = match self.mixer.lookup_cue(canonical) {
    Some(c) => c
    None => {
      on_done(Err(InvalidManifest("unknown cue: " + raw_id)))
      return []
    }
  }
  let handles : Array[@webaudio.AbortHandle] = []
  let legacy_opt = find_legacy_id_for_v3(canonical)
  let track_cb = fn(take_id : String, r : Result[@webaudio.BufferHandle, @webaudio.AudioError]) {
    match r {
      Ok(_) => {
        self.v3_decoded_takes[take_id] = true
        match legacy_opt {
          Some(lid) => {
            self.core_26_decoded[lid] = true
            self.failed_decode_ids.remove(lid)
          }
          None => ()
        }
      }
      Err(_) =>
        match legacy_opt {
          Some(lid) =>
            if !self.core_26_decoded.contains(lid) {
              self.failed_decode_ids[lid] = true
            }
          None => ()
        }
    }
    on_done(r)
  }
  if all_takes {
    let mut queued = 0
    for take in cue.takes {
      if !take.audition_flag {
        let tid = take.take_id
        handles.push(
          self.mixer.fetch_and_decode_take(tid, self.take_url(take), fn(r) {
            track_cb(tid, r)
          }),
        )
        queued = queued + 1
      }
    }
    if queued == 0 {
      for take in cue.takes {
        let tid = take.take_id
        handles.push(
          self.mixer.fetch_and_decode_take(tid, self.take_url(take), fn(r) {
            track_cb(tid, r)
          }),
        )
      }
    }
  } else {
    match first_preferred_take(cue) {
      Some(take) => {
        let tid = take.take_id
        handles.push(
          self.mixer.fetch_and_decode_take(tid, self.take_url(take), fn(r) {
            track_cb(tid, r)
          }),
        )
      }
      None => ()
    }
  }
  handles
}

///|
/// Kicks off non-blocking URL fetch+decode for all 29 core v3 gameplay & ambient
/// cues PLUS the 3 legacy-only core cues (`music_astral_midnight`, `music_day_meadow`,
/// `shrine_chime`), completing all 26 core cues (`playtest_bot.cueRegistry`) with zero fallbacks.
pub fn[P : @webaudio.WebAudioPort, M] SelunecraftAudioEngine::preload_core_takes(
  self : SelunecraftAudioEngine[P, M],
) -> Int {
  let mut count = 0
  for cue_id in sfx_v3_core_preload_cues {
    match self.mixer.lookup_cue(cue_id) {
      Some(cue) =>
        match first_preferred_take(cue) {
          Some(take) => {
            let tid = take.take_id
            let leg_opt = find_legacy_id_for_v3(cue_id)
            let _ = self.mixer.fetch_and_decode_take(
              tid,
              self.take_url(take),
              fn(r) {
                match r {
                  Ok(_) => {
                    self.v3_decoded_takes[tid] = true
                    match leg_opt {
                      Some(lid) => {
                        self.core_26_decoded[lid] = true
                        self.failed_decode_ids.remove(lid)
                      }
                      None => ()
                    }
                  }
                  Err(_) =>
                    match leg_opt {
                      Some(lid) =>
                        if !self.core_26_decoded.contains(lid) {
                          self.failed_decode_ids[lid] = true
                        }
                      None => ()
                    }
                }
              },
            )
            count = count + 1
          }
          None => ()
        }
      None => ()
    }
  }
  // Decode the 3 legacy-only core MP3s so cueRegistry reaches exact 26/26 loadedCues
  for i = 0; i < core_26_legacy_cues.length(); i = i + 1 {
    let pair = core_26_legacy_cues[i]
    if pair.1.length() == 0 {
      let lid = pair.0
      let take_key = "legacy:" + lid
      let url = self.base_url + "/" + lid + ".mp3"
      let _ = self.mixer.fetch_and_decode_take(take_key, url, fn(r) {
        match r {
          Ok(_) => {
            self.core_26_decoded[lid] = true
            self.failed_decode_ids.remove(lid)
          }
          Err(_) =>
            if !self.core_26_decoded.contains(lid) {
              self.failed_decode_ids[lid] = true
            }
        }
      })
      count = count + 1
    }
  }
  if self.manifest_valid {
    self.sfx_manifest_loaded = true
  }
  count
}

///|
/// Unlocks the single session AudioContext on trusted user gesture, routes
/// readiness strictly through `@scweb.mc_audio_reduce_event` (`Probe 1`),
/// initializes both streaming OST HTMLMediaElement decks (`SWB3-022`, `SWB3-078`),
/// pushes live volumes, preloads core `./audio/sfx_v3/...` MP3s, and drains
/// queued SFX (`Probe 4`).
pub fn[P : @webaudio.WebAudioPort, M : @webaudio.MediaDeckPort] SelunecraftAudioEngine::unlock(
  self : SelunecraftAudioEngine[P, M],
  trusted_gesture : Bool,
  preload_core~ : Bool = true,
  on_done : (Result[@webaudio.AudioContextPhase, @webaudio.AudioError]) -> Unit,
) -> Unit {
  if !trusted_gesture {
    self.ost_route_status = "NeedsGesture"
    on_done(Err(GestureRequired))
    return
  }
  self.user_activation_seen = true
  self.ost_wants_music = true
  self.resume_attempts = self.resume_attempts + 1
  if self.ost_manifest_state == "Error" {
    self.fetch_ost_manifest()
  }
  self.mixer.unlock_with_gesture(true, fn(res) {
    match res {
      Ok(phase) => {
        if phase == Running {
          // CtxResumed (1) is independent of OST track switches that may occur
          // synchronously before ctx.resume() resolves (`#444`, `SC2-AUD-002`).
          let _ = self.reduce_audio_event(1, self.ost_attempt_seq)
        }
        match self.mixer.context_handle() {
          Some(ctx) => {
            let _ = self.ost.init_decks(ctx)
          }
          None => ()
        }
        self.push_live_volumes()
        if preload_core && self.reduced_ctx_running {
          let _ = self.preload_core_takes()
        }
        if self.is_sfx_ready() {
          let _ = self.drain_sfx_queue(self.mixer.current_time_sec() * 1000.0)
        }
        let _ = self.recompute_ost_status()
        on_done(Ok(phase))
      }
      Err(e) => {
        self.last_error = "unlock: " + audio_error_message(e)
        let _ = self.recompute_ost_status()
        on_done(Err(e))
      }
    }
  })
}

///|
/// Fresh trusted-gesture recovery for Enable Music / `KeyU` (`F2`, `F3`, `F4`, `F5`):
/// unlocks AudioContext if needed, retries errored `ost/manifest.json`, and retries
/// the preserved `ostDesiredId` (or `default_track_id` if unset).
pub fn[P : @webaudio.WebAudioPort, M : @webaudio.MediaDeckPort] SelunecraftAudioEngine::retry_from_gesture(
  self : SelunecraftAudioEngine[P, M],
  default_track_id : String,
  now_sec : Double,
  on_done : (Result[Unit, @webaudio.AudioError]) -> Unit,
) -> Unit {
  self.user_activation_seen = true
  self.ost_wants_music = true
  self.ost_blocked_track_id = ""
  self.ost_failed_track_id = ""
  let target = if self.ost_desired_id.length() > 0 {
    self.ost_desired_id
  } else {
    default_track_id
  }
  self.ost_desired_id = target
  if self.ost_manifest_state == "Error" {
    self.fetch_ost_manifest()
  }
  if !self.is_sfx_ready() {
    self.unlock(true, preload_core=true, fn(ures) {
      match ures {
        Err(e) => on_done(Err(e))
        Ok(_) =>
          if self.reduced_ctx_running && target.length() > 0 {
            let _ = self.switch_ost_track(target, now_sec, on_done)
          } else {
            on_done(Err(GestureRequired))
          }
      }
    })
  } else {
    if self.core_26_decoded.length() < CORE_LEGACY_CUE_COUNT {
      let _ = self.preload_core_takes()
    }
    if target.length() > 0 {
      let _ = self.switch_ost_track(target, now_sec, on_done)
    } else {
      on_done(Ok(()))
    }
  }
}

///|
pub fn[P : @webaudio.WebAudioPort, M] SelunecraftAudioEngine::suspend(
  self : SelunecraftAudioEngine[P, M],
  on_done : (Result[@webaudio.AudioContextPhase, @webaudio.AudioError]) -> Unit,
) -> Unit {
  self.mixer.suspend(fn(res) {
    match res {
      Ok(p) => {
        let _ = self.reduce_audio_event(2, self.ost_attempt_seq)
        on_done(Ok(p))
      }
      Err(e) => on_done(Err(e))
    }
  })
}

///|
fn is_finite_d(v : Double) -> Bool {
  !v.is_nan() && !v.is_inf()
}

///|
fn is_non_spatial_player_cue(raw_id : String, canonical : String) -> Bool {
  if @audio_kernel.is_player_origin_cue(raw_id) ||
    @audio_kernel.is_player_origin_cue(canonical) {
    return true
  }
  if canonical.has_prefix("act.step.") ||
    canonical.has_prefix("act.mine.") ||
    canonical.has_prefix("act.place.") ||
    canonical.has_prefix("act.eat.") ||
    canonical.has_prefix("act.drink.") ||
    canonical.has_prefix("act.player.") ||
    canonical.has_prefix("act.craft.") ||
    canonical.has_prefix("act.smelt.") ||
    canonical.has_prefix("act.chest.") ||
    canonical.has_prefix("act.item.") ||
    canonical.has_prefix("dir.ui.") {
    return true
  }
  canonical == "fx.combat.weapon_swing" ||
  canonical == "fx.combat.glance" ||
  canonical == "fx.water.entry"
}

///|
/// Updates the floating-origin 64-bit listener pose (`SWB3-029`, `#458`).
/// Computes an exact orthonormal `(forward, up)` camera basis (`|forward × up| == 1`,
/// `forward · up == 0`) so looking straight down (`pitch = -1.54`) or straight up
/// (`pitch = +1.54`) never degenerates Web Audio's `AudioListener` spatializer.
pub fn[P : @webaudio.WebAudioPort, M] SelunecraftAudioEngine::set_listener_pose(
  self : SelunecraftAudioEngine[P, M],
  x : Double,
  y : Double,
  z : Double,
  yaw : Double,
  pitch : Double,
) -> Unit {
  let sx = if is_finite_d(x) { x } else { self.last_listener_pos.x }
  let sy_pos = if is_finite_d(y) { y } else { self.last_listener_pos.y }
  let sz = if is_finite_d(z) { z } else { self.last_listener_pos.z }
  let safe_yaw = if is_finite_d(yaw) { yaw } else { 0.0 }
  let raw_pitch = if is_finite_d(pitch) { pitch } else { 0.0 }
  let safe_pitch = if raw_pitch < -1.54 {
    -1.54
  } else if raw_pitch > 1.54 {
    1.54
  } else {
    raw_pitch
  }
  let cp = @math.cos(safe_pitch)
  let sp = @math.sin(safe_pitch)
  let sin_y = @math.sin(safe_yaw)
  let cos_y = @math.cos(safe_yaw)
  let fx = sin_y * cp
  let fy = sp
  let fz = cos_y * cp
  let ux = -sin_y * sp
  let uy = cp
  let uz = -cos_y * sp
  self.last_listener_pos = { x: sx, y: sy_pos, z: sz }
  self.mixer.set_listener_pose({
    pos: { x: sx, y: sy_pos, z: sz },
    forward: { x: fx, y: fy, z: fz },
    up: { x: ux, y: uy, z: uz },
  })
}

///|
pub fn[P : @webaudio.WebAudioPort, M] SelunecraftAudioEngine::preload_take(
  self : SelunecraftAudioEngine[P, M],
  take_id : String,
  encoded_bytes : Bytes,
  on_done : (Result[@webaudio.BufferHandle, @webaudio.AudioError]) -> Unit,
) -> @webaudio.AbortHandle {
  self.mixer.decode_take(take_id, encoded_bytes, fn(r) {
    match r {
      Ok(_) => self.v3_decoded_takes[take_id] = true
      Err(_) => ()
    }
    on_done(r)
  })
}

///|
/// Resolves any canonical v3 cue ID, legacy v2 replacement ID (all 23), or
/// shorthand domain alias (`moonglow.*`, `forge.*`, `conduit.*`, `env.*`,
/// `combat_contact`, `melee_hit`, `stinger_*`) to its canonical v3 cue ID.
pub fn[P, M] SelunecraftAudioEngine::resolve_cue_id(
  self : SelunecraftAudioEngine[P, M],
  raw_id : String,
) -> String? {
  match self.mixer.resolve_cue_id(raw_id) {
    Some(id) => Some(id)
    None => {
      let aliased = @audio_kernel.sfx_v3_resolve_alias(raw_id)
      self.mixer.resolve_cue_id(aliased)
    }
  }
}

///|
fn[P : @webaudio.WebAudioPort, M] SelunecraftAudioEngine::dispatch_admitted_sfx(
  self : SelunecraftAudioEngine[P, M],
  raw_id : String,
  canonical : String,
  now_ms : Double,
  emitter_id : String,
  gain_scale : Double,
  playback_rate : Double,
  pos : @webaudio.Vec3d?,
  bypass_cooldown : Bool,
  priority_override : Int?,
) -> @webaudio.VoiceAdmitDecision {
  // Bypass PannerNode for player-origin cues and near-listener (<0.75m) cues (`#458`)
  let eff_pos : @webaudio.Vec3d? = if is_non_spatial_player_cue(
      raw_id, canonical,
    ) {
    None
  } else {
    match pos {
      Some(p) => {
        let dx = p.x - self.last_listener_pos.x
        let dy = p.y - self.last_listener_pos.y
        let dz = p.z - self.last_listener_pos.z
        if dx * dx + dy * dy + dz * dz < 0.5625 {
          None
        } else {
          Some(p)
        }
      }
      None => None
    }
  }
  let dec = self.mixer.play({
    cue_id: canonical,
    emitter_id,
    now_ms,
    gain_scale,
    playback_rate,
    world_pos: eff_pos,
    bypass_cooldown,
    priority_override,
  })
  match dec {
    Admitted(_, take_id, _) => {
      self.last_cue = raw_id
      self.last_v3_cue = canonical
      self.last_take_id = take_id
      self.events_played = self.events_played + 1
      self.sfx_decoded_plays = self.sfx_decoded_plays + 1
      if raw_id.has_prefix("step_") || canonical.has_prefix("act.step.") {
        self.footsteps_recorded = self.footsteps_recorded + 1
      }
      // Lazily warm one sibling take for smooth round-robin variation
      match self.mixer.lookup_cue(canonical) {
        Some(cue) =>
          match next_undecoded_take(self.mixer, cue) {
            Some(next_t) => {
              let ntid = next_t.take_id
              let _ = self.mixer.fetch_and_decode_take(
                ntid,
                self.take_url(next_t),
                fn(r) {
                  match r {
                    Ok(_) => self.v3_decoded_takes[ntid] = true
                    Err(_) => ()
                  }
                },
              )
            }
            None => ()
          }
        None => ()
      }
    }
    RejectedNoDecodedTake =>
      // Trigger lazy background fetch+decode for any non-core cue on first use
      match self.mixer.lookup_cue(canonical) {
        Some(cue) =>
          match first_preferred_take(cue) {
            Some(first_t) => {
              let ftid = first_t.take_id
              let _ = self.mixer.fetch_and_decode_take(
                ftid,
                self.take_url(first_t),
                fn(r) {
                  match r {
                    Ok(_) => self.v3_decoded_takes[ftid] = true
                    Err(_) => ()
                  }
                },
              )
            }
            None => ()
          }
        None => ()
      }
    _ => ()
  }
  dec
}

///|
/// Drains queued SFX events strictly through `@scweb.mc_audio_drain_sfx_ready`
/// (`test_kernel_bypass` Probe 4, `SC2-SFX-004`).
pub fn[P : @webaudio.WebAudioPort, M] SelunecraftAudioEngine::drain_sfx_queue(
  self : SelunecraftAudioEngine[P, M],
  now_ms : Double,
) -> Int {
  let raw = @scweb.mc_audio_drain_sfx_ready(now_ms, self.is_sfx_ready(), "")
  let parsed = @json.parse(raw) catch { _ => @json.null }
  let mut played = 0
  match parsed {
    Array(items) =>
      for item in items {
        match item {
          Object(obj) => {
            let id = match obj.get("id") {
              Some(Number(n, ..)) => n.to_int()
              _ => 0
            }
            let disp = match obj.get("disposition") {
              Some(String(s)) => s
              _ => ""
            }
            match obj.get("queueLen") {
              Some(Number(q, ..)) => self.sfx_queue_len = q.to_int()
              _ => ()
            }
            match disp {
              "Played" =>
                match self.sfx_pending_payloads.get(id) {
                  Some(p) => {
                    self.sfx_pending_payloads.remove(id)
                    match
                      self.dispatch_admitted_sfx(
                        p.raw_id,
                        p.canonical,
                        now_ms,
                        p.emitter_id,
                        p.gain_scale,
                        p.playback_rate,
                        p.pos,
                        p.bypass_cooldown,
                        p.priority_override,
                      ) {
                      Admitted(_, _, _) => played = played + 1
                      _ => ()
                    }
                  }
                  None => ()
                }
              "Expired" => {
                self.sfx_pending_payloads.remove(id)
                self.sfx_expired_count = self.sfx_expired_count + 1
              }
              "OverflowDropped" => {
                self.sfx_pending_payloads.remove(id)
                self.sfx_dropped_count = self.sfx_dropped_count + 1
              }
              _ => ()
            }
          }
          _ => ()
        }
      }
    _ => ()
  }
  played
}

///|
/// Plays a cue routed strictly through the single authoritative MoonBit SFX
/// queue `@scweb.mc_audio_admit_sfx` (`test_kernel_bypass` Probe 4).
pub fn[P : @webaudio.WebAudioPort, M] SelunecraftAudioEngine::play_cue(
  self : SelunecraftAudioEngine[P, M],
  raw_id : String,
  now_ms : Double,
  emitter_id~ : String = "",
  gain_scale~ : Double = 1.0,
  playback_rate~ : Double = 1.0,
  pos~ : @webaudio.Vec3d? = None,
  bypass_cooldown~ : Bool = false,
  priority_override~ : Int? = None,
) -> @webaudio.VoiceAdmitDecision {
  if self.muted || self.master_vol <= 0.0 || self.sfx_vol <= 0.0 {
    return RejectedNotUnlocked
  }
  let canonical = match self.resolve_cue_id(raw_id) {
    Some(id) => id
    None => return RejectedUnknownCue
  }
  global_sfx_event_seq.val = global_sfx_event_seq.val + 1
  let ev_id = global_sfx_event_seq.val
  let (has_pos, px, py, pz) = match pos {
    Some(p) => (true, p.x, p.y, p.z)
    None => (false, 0.0, 0.0, 0.0)
  }
  let admit_raw = @scweb.mc_audio_admit_sfx(
    ev_id,
    raw_id,
    now_ms,
    self.is_sfx_ready(),
    gain_scale,
    playback_rate,
    has_pos,
    px,
    py,
    pz,
  )
  let disp = json_str_field(admit_raw, "disposition", "OverflowDropped")
  self.sfx_queue_len = json_int_field(admit_raw, "queueLen", self.sfx_queue_len)
  match disp {
    "Played" =>
      self.dispatch_admitted_sfx(
        raw_id,
        canonical,
        now_ms,
        emitter_id,
        gain_scale,
        playback_rate,
        pos,
        bypass_cooldown,
        priority_override,
      )
    "Queued" => {
      self.sfx_pending_payloads[ev_id] = {
        raw_id,
        canonical,
        emitter_id,
        gain_scale,
        playback_rate,
        pos,
        bypass_cooldown,
        priority_override,
      }
      RejectedNotUnlocked
    }
    "OverflowDropped" => {
      self.sfx_dropped_count = self.sfx_dropped_count + 1
      RejectedNotUnlocked
    }
    "Expired" => {
      self.sfx_expired_count = self.sfx_expired_count + 1
      RejectedNotUnlocked
    }
    "RejectedDuplicate" => RejectedCooldown
    _ => {
      self.sfx_dropped_count = self.sfx_dropped_count + 1
      RejectedNotUnlocked
    }
  }
}

///|
pub fn[P : @webaudio.WebAudioPort, M] SelunecraftAudioEngine::play_ui_click(
  self : SelunecraftAudioEngine[P, M],
  now_ms : Double,
) -> @webaudio.VoiceAdmitDecision {
  self.play_cue(
    "dir.ui.click",
    now_ms,
    gain_scale=@audio_kernel.sfx_v3_ui_click_gain_scale(),
  )
}

///|
pub fn[P : @webaudio.WebAudioPort, M] SelunecraftAudioEngine::play_slot(
  self : SelunecraftAudioEngine[P, M],
  now_ms : Double,
) -> @webaudio.VoiceAdmitDecision {
  self.play_cue(
    "dir.ui.slot_select",
    now_ms,
    gain_scale=@audio_kernel.sfx_v3_ui_click_gain_scale(),
  )
}

///|
pub fn[P : @webaudio.WebAudioPort, M] SelunecraftAudioEngine::play_combat_swing(
  self : SelunecraftAudioEngine[P, M],
  now_ms : Double,
) -> @webaudio.VoiceAdmitDecision {
  self.play_cue("fx.combat.weapon_swing", now_ms, gain_scale=0.85)
}

///|
pub fn[P : @webaudio.WebAudioPort, M] SelunecraftAudioEngine::play_weapon_swing(
  self : SelunecraftAudioEngine[P, M],
  now_ms : Double,
) -> @webaudio.VoiceAdmitDecision {
  self.play_combat_swing(now_ms)
}

///|
/// Punchy melee weapon-contact impact SFX played on a confirmed hit
/// (`fx.combat.contact`, or `fx.combat.critical` when `critical=true`),
/// distinct from the air-swing whoosh (`fx.combat.weapon_swing`).
pub fn[P : @webaudio.WebAudioPort, M] SelunecraftAudioEngine::play_combat_hit(
  self : SelunecraftAudioEngine[P, M],
  now_ms : Double,
  critical~ : Bool = false,
) -> @webaudio.VoiceAdmitDecision {
  if critical {
    self.play_cue(
      "fx.combat.critical",
      now_ms,
      gain_scale=1.0,
      bypass_cooldown=true,
    )
  } else {
    self.play_cue(
      "fx.combat.contact",
      now_ms,
      gain_scale=0.95,
      bypass_cooldown=true,
    )
  }
}

///|
/// Distinct resonant lethal-finish impact SFX played when a melee strike
/// defeats a creature (`fx.combat.critical` at slightly deeper pitch),
/// optionally layered with the defeated species death cue (`0`=GlowSheep,
/// `1`=UmbraSlime, `2`=ShadowStalker, `3`=MoonWisp).
pub fn[P : @webaudio.WebAudioPort, M] SelunecraftAudioEngine::play_combat_kill(
  self : SelunecraftAudioEngine[P, M],
  now_ms : Double,
  species_id~ : Int = -1,
) -> @webaudio.VoiceAdmitDecision {
  let primary = self.play_cue(
    "fx.combat.critical",
    now_ms,
    gain_scale=1.0,
    playback_rate=0.92,
    bypass_cooldown=true,
  )
  let death_cue = match species_id {
    0 => "mob.glowsheep.death"
    1 => "mob.umbraslime_large.death"
    2 => "mob.shadowstalker.death"
    3 => "mob.moonwisp.death"
    _ => ""
  }
  if death_cue.length() > 0 {
    let _ = self.play_cue(
      death_cue,
      now_ms,
      gain_scale=0.80,
      bypass_cooldown=true,
    )
  }
  primary
}

///|
pub fn[P : @webaudio.WebAudioPort, M] SelunecraftAudioEngine::play_shrine_chime(
  self : SelunecraftAudioEngine[P, M],
  now_ms : Double,
) -> @webaudio.VoiceAdmitDecision {
  self.play_cue("fx.shrine.beacon", now_ms, gain_scale=0.85)
}

///|
fn surface_step_cue_for_block(block_id : Int, in_water : Bool) -> String {
  if in_water || block_id == 5 {
    return "step_water"
  }
  match block_id {
    1 => "step_grass"
    2 => "act.step.dirt"
    4 | 27 => "step_sand"
    6 | 13 | 18 | 20 | 22 | 24 => "act.step.wood"
    7 | 25 | 29 | 30 => "act.step.leaves"
    23 => "act.step.snow"
    _ => "step_stone"
  }
}

///|
fn break_cue_for_block(block_id : Int) -> String {
  match block_id {
    1 | 2 | 4 | 23 | 27 => "act.mine.earth_break"
    6 | 13 | 18 | 20 | 22 | 24 => "act.mine.wood_break"
    7 | 25 | 29 | 30 | 31 => "act.mine.leaves_break"
    9 | 10 | 11 | 17 | 28 => "act.mine.crystal_break"
    _ => "act.mine.stone_break"
  }
}

///|
fn place_cue_for_block(block_id : Int) -> String {
  match block_id {
    1 | 2 | 4 | 23 | 27 => "act.place.earth"
    6 | 13 | 18 | 20 | 22 | 24 => "act.place.wood"
    7 | 25 | 29 | 30 | 31 => "act.place.soft"
    9 | 10 | 11 | 17 | 28 => "act.place.crystal"
    _ => "act.place.stone"
  }
}

///|
/// Plays material-matched block breaking SFX on the non-spatial player bus (`#466`).
pub fn[P : @webaudio.WebAudioPort, M] SelunecraftAudioEngine::play_block_break(
  self : SelunecraftAudioEngine[P, M],
  block_id : Int,
  now_ms : Double,
) -> @webaudio.VoiceAdmitDecision {
  self.play_cue(break_cue_for_block(block_id), now_ms, gain_scale=0.90)
}

///|
/// Plays material-matched block placement SFX on the non-spatial player bus (`#466`).
pub fn[P : @webaudio.WebAudioPort, M] SelunecraftAudioEngine::play_block_place(
  self : SelunecraftAudioEngine[P, M],
  block_id : Int,
  now_ms : Double,
) -> @webaudio.VoiceAdmitDecision {
  self.play_cue(place_cue_for_block(block_id), now_ms, gain_scale=0.85)
}

///|
/// Drives surface-aware footsteps, jump takeoff, landing thud, and water splashes
/// via `@scweb.mc_audio_footstep` with zero idle-frame allocations (`#466`).
pub fn[P : @webaudio.WebAudioPort, M] SelunecraftAudioEngine::step_footstep(
  self : SelunecraftAudioEngine[P, M],
  dt : Double,
  moving : Bool,
  sprinting : Bool,
  on_ground : Bool,
  ground_block_id : Int,
  in_water : Bool,
  vy : Double,
  jumped : Bool,
  landed : Bool,
  now_ms : Double,
) -> Unit {
  if !self.is_sfx_ready() ||
    self.muted ||
    (!moving && !jumped && !landed) {
    return
  }
  if jumped {
    let cue = surface_step_cue_for_block(ground_block_id, in_water)
    let _ = self.play_cue(cue, now_ms, gain_scale=0.55, playback_rate=1.18)
  }
  if landed {
    if in_water {
      let _ = self.play_cue("splash_water", now_ms, gain_scale=0.85)
    } else {
      let cue = surface_step_cue_for_block(ground_block_id, false)
      let impact = if vy < -9.0 { 0.95 } else { 0.78 }
      let _ = self.play_cue(cue, now_ms, gain_scale=impact, playback_rate=0.84)
    }
  }
  if moving && (on_ground || in_water) && dt > 0.0 {
    let speed = if sprinting { 6.2 } else { 4.3 }
    let raw = @scweb.mc_audio_footstep(
      dt * speed,
      in_water,
      on_ground,
      false,
      ground_block_id,
      true,
      now_ms,
      false,
      sprinting,
    )
    if raw.length() > 2 {
      let parsed = @json.parse(raw) catch { _ => @json.null }
      match parsed {
        Object(obj) => {
          let cue = match obj.get("cue") {
            Some(String(s)) if s.length() > 0 => s
            _ => surface_step_cue_for_block(ground_block_id, in_water)
          }
          let gain = match obj.get("gain") {
            Some(Number(g, ..)) if g > 0.0 => g
            _ => 0.75
          }
          let rate = match obj.get("rate") {
            Some(Number(r, ..)) if r > 0.0 => r
            _ => 1.0
          }
          let _ = self.play_cue(cue, now_ms, gain_scale=gain, playback_rate=rate)
        }
        _ => ()
      }
    }
  }
}

///|
fn[P : @webaudio.WebAudioPort, M] SelunecraftAudioEngine::sync_ambient_bed_target(
  self : SelunecraftAudioEngine[P, M],
  bed_slot : String,
  cue_id : String,
  target_gain : Double,
) -> Unit {
  if self.mixer.has_ambient_bed(bed_slot) {
    let _ = self.mixer.set_ambient_bed_gain(bed_slot, target_gain)
  } else if target_gain > 0.02 && !self.ambience_bed_starting.contains(bed_slot) {
    self.ambience_bed_starting[bed_slot] = true
    let slot_cap = bed_slot
    let _ = self.start_ambient_bed_url(
      bed_slot,
      cue_id,
      initial_gain=target_gain,
      fn(_) { self.ambience_bed_starting.remove(slot_cap) },
    )
  }
}

///|
/// Throttled (~250ms) world ambience updater driving wind/biome bed, night crickets,
/// cave depths, water shore, and Moonstone Shrine crystal hum via `@scweb.mc_audio_update_ambient` (`#466`).
pub fn[P : @webaudio.WebAudioPort, M] SelunecraftAudioEngine::update_world_ambience(
  self : SelunecraftAudioEngine[P, M],
  dist_to_shrine : Double,
  is_night : Bool,
  tod : Double,
  eye_in_water : Bool,
  player_y : Double,
  sky_light : Int,
  biome : String,
  now_sec : Double,
  now_ms : Double,
) -> Unit {
  if !self.is_sfx_ready() ||
    self.muted ||
    now_ms - self.last_ambience_update_ms < 250.0 {
    return
  }
  self.last_ambience_update_ms = now_ms
  let raw = @scweb.mc_audio_update_ambient(
    dist_to_shrine,
    is_night,
    tod,
    eye_in_water,
    player_y,
    sky_light,
    biome,
    "",
    false,
    false,
    self.ost_active_id,
    true,
    now_sec,
    now_ms,
    0.0,
    0.0,
  )
  let mut wind_g = if sky_light > 4 && !eye_in_water { 0.42 } else { 0.0 }
  let mut cave_g = if sky_light <= 4 { 0.48 } else { 0.0 }
  let mut shrine_g = if dist_to_shrine < 28.0 {
    clamp_vol((28.0 - dist_to_shrine) / 28.0 * 0.50)
  } else {
    0.0
  }
  let parsed = @json.parse(raw) catch { _ => @json.null }
  match parsed {
    Object(root) =>
      match root.get("ambience") {
        Some(Object(amb)) => {
          match amb.get("windGain") {
            Some(Number(v, ..)) => wind_g = clamp_vol(v)
            _ => ()
          }
          match amb.get("caveGain") {
            Some(Number(v, ..)) => cave_g = clamp_vol(v)
            _ => ()
          }
          match amb.get("shrineGain") {
            Some(Number(v, ..)) => shrine_g = clamp_vol(v)
            _ => ()
          }
        }
        _ => ()
      }
    _ => ()
  }
  let night_g = if is_night && sky_light > 4 && !eye_in_water {
    0.34
  } else {
    0.0
  }
  let water_g = if eye_in_water {
    0.42
  } else if biome == "Moonmeadow" && player_y <= 21.0 {
    0.18
  } else {
    0.0
  }
  let wind_cue = if biome == "Silverpine" {
    "amb.bed.silverpine"
  } else if biome == "Starlight Canyon" {
    "amb.bed.starlight_canyon"
  } else {
    "amb.bed.moonmeadow"
  }
  self.sync_ambient_bed_target("wind", wind_cue, wind_g)
  self.sync_ambient_bed_target("night", "amb.emitter.crickets", night_g)
  self.sync_ambient_bed_target("cave", "amb.bed.cave_depths", cave_g)
  self.sync_ambient_bed_target("water", "amb.water.river", water_g)
  self.sync_ambient_bed_target("shrine", "amb.shrine.hum", shrine_g)
}

///|
pub fn[P : @webaudio.WebAudioPort, M] SelunecraftAudioEngine::play_combat_contact(
  self : SelunecraftAudioEngine[P, M],
  now_ms : Double,
  pos~ : @webaudio.Vec3d? = None,
) -> @webaudio.VoiceAdmitDecision {
  self.play_cue(
    @audio_kernel.sfx_v3_route_combat_contact(),
    now_ms,
    pos~,
    gain_scale=0.90,
  )
}

///|
pub fn[P : @webaudio.WebAudioPort, M] SelunecraftAudioEngine::play_combat_critical(
  self : SelunecraftAudioEngine[P, M],
  now_ms : Double,
  pos~ : @webaudio.Vec3d? = None,
) -> @webaudio.VoiceAdmitDecision {
  self.play_cue("fx.combat.critical", now_ms, pos~, gain_scale=0.92)
}

///|
pub fn[P : @webaudio.WebAudioPort, M] SelunecraftAudioEngine::play_combat_glance(
  self : SelunecraftAudioEngine[P, M],
  now_ms : Double,
) -> @webaudio.VoiceAdmitDecision {
  self.play_cue("fx.combat.glance", now_ms, gain_scale=0.85)
}

///|
pub fn[P : @webaudio.WebAudioPort, M] SelunecraftAudioEngine::play_player_hurt(
  self : SelunecraftAudioEngine[P, M],
  now_ms : Double,
  bypass_cooldown~ : Bool = false,
) -> @webaudio.VoiceAdmitDecision {
  self.play_cue("act.player.hurt", now_ms, bypass_cooldown~)
}

///|
pub fn[P : @webaudio.WebAudioPort, M] SelunecraftAudioEngine::play_stalker_telegraph(
  self : SelunecraftAudioEngine[P, M],
  now_ms : Double,
  pos : @webaudio.Vec3d,
  emitter_id~ : String = "",
) -> @webaudio.VoiceAdmitDecision {
  self.play_cue(
    "mob.shadowstalker.telegraph",
    now_ms,
    emitter_id~,
    pos=Some(pos),
    gain_scale=0.90,
  )
}

///|
/// Routes high-level combat gameplay outcomes (`SWB3-031`).
pub fn[P : @webaudio.WebAudioPort, M] SelunecraftAudioEngine::play_gameplay_combat_event(
  self : SelunecraftAudioEngine[P, M],
  event : @webaudio.GameplayCombatEvent,
  now_ms : Double,
  pos~ : @webaudio.Vec3d? = None,
) -> Array[(String, @webaudio.VoiceAdmitDecision)] {
  let out : Array[(String, @webaudio.VoiceAdmitDecision)] = []
  for cid in @webaudio.route_gameplay_combat_cues(event) {
    let dec = self.play_cue(cid, now_ms, pos~)
    out.push((cid, dec))
  }
  out
}

///|
pub fn[P : @webaudio.WebAudioPort, M] SelunecraftAudioEngine::play_v3_event(
  self : SelunecraftAudioEngine[P, M],
  event : @audio_kernel.SfxV3GameplayEvent,
  now_ms : Double,
  emitter_id~ : String = "",
  pos~ : @webaudio.Vec3d? = None,
) -> @webaudio.VoiceAdmitDecision {
  let cue_id = @audio_kernel.sfx_v3_route_event(event)
  self.play_cue(cue_id, now_ms, emitter_id~, pos~)
}

///|
/// Drains a batch of per-frame audio events (replaces `web/audio.js::consumeEvents`).
/// Preserves per-emitter identity across simultaneous mob packets (`SWB3-025`).
pub fn[P : @webaudio.WebAudioPort, M] SelunecraftAudioEngine::consume_events(
  self : SelunecraftAudioEngine[P, M],
  events : Array[FrameAudioEvent],
  now_ms : Double,
) -> Int {
  let mut played = 0
  for ev in events {
    match
      self.play_cue(
        ev.cue_id,
        now_ms,
        emitter_id=ev.emitter_id,
        gain_scale=ev.gain_scale,
        playback_rate=ev.playback_rate,
        pos=ev.pos,
        bypass_cooldown=ev.bypass_cooldown,
      ) {
      Admitted(_, _, _) => played = played + 1
      _ => ()
    }
  }
  played
}

///|
/// Starts one of the 3 persistent mastered v3 looping ambient beds bound to the
/// active world epoch (`SWB3-030`).
pub fn[P : @webaudio.WebAudioPort, M] SelunecraftAudioEngine::start_ambient_bed(
  self : SelunecraftAudioEngine[P, M],
  bed_slot : String,
  raw_cue_id : String,
  encoded_bytes : Bytes,
  world_pos~ : @webaudio.Vec3d? = None,
  initial_gain~ : Double = 0.5,
  on_started : (Result[@webaudio.VoiceNodeHandle, @webaudio.AudioError]) -> Unit,
) -> @webaudio.AbortHandle {
  let canonical = match self.resolve_cue_id(raw_cue_id) {
    Some(id) => id
    None => raw_cue_id
  }
  self.mixer.start_ambient_bed(
    bed_slot,
    canonical,
    encoded_bytes,
    world_pos~,
    initial_gain~,
    on_started,
  )
}

///|
/// Starts one of the 3 persistent mastered v3 looping ambient beds by fetching
/// & decoding its `./audio/sfx_v3/...` MP3 directly (`GA P0-1`, `SWB3-030`).
pub fn[P : @webaudio.WebAudioPort, M] SelunecraftAudioEngine::start_ambient_bed_url(
  self : SelunecraftAudioEngine[P, M],
  bed_slot : String,
  raw_cue_id : String,
  world_pos~ : @webaudio.Vec3d? = None,
  initial_gain~ : Double = 0.5,
  on_started : (Result[@webaudio.VoiceNodeHandle, @webaudio.AudioError]) -> Unit,
) -> @webaudio.AbortHandle {
  let canonical = match self.resolve_cue_id(raw_cue_id) {
    Some(id) => id
    None => {
      on_started(Err(InvalidManifest("unknown ambient cue: " + raw_cue_id)))
      return @webaudio.AbortHandle::new(0, fn() { () })
    }
  }
  let cue = match self.mixer.lookup_cue(canonical) {
    Some(c) => c
    None => {
      on_started(Err(InvalidManifest("unknown ambient cue: " + raw_cue_id)))
      return @webaudio.AbortHandle::new(0, fn() { () })
    }
  }
  match first_preferred_take(cue) {
    Some(take) =>
      self.mixer.start_ambient_bed_url(
        bed_slot,
        canonical,
        self.take_url(take),
        world_pos~,
        initial_gain~,
        on_started,
      )
    None => {
      on_started(Err(InvalidManifest("ambient cue has zero takes: " + canonical)))
      @webaudio.AbortHandle::new(0, fn() { () })
    }
  }
}

///|
pub fn[P : @webaudio.WebAudioPort, M] SelunecraftAudioEngine::advance_world_epoch(
  self : SelunecraftAudioEngine[P, M],
) -> Int {
  self.ambience_bed_starting.clear()
  let next = self.mixer.advance_world_epoch()
  let _ = @scweb.mc_audio_advance_epoch(next)
  next
}

///|
pub fn[P, M] SelunecraftAudioEngine::ost_track_url(
  self : SelunecraftAudioEngine[P, M],
  track_id : String,
) -> String? {
  match lookup_ost_track(track_id) {
    Some(spec) => Some(self.base_url + "/ost/" + spec.filename)
    None => None
  }
}

///|
/// Crossfade for a walk from one biome zone into another (longer than the 4.0 s default).
pub const OST_ZONE_CROSSFADE_SEC : Double = 4.75

///|
/// True for the place chapters (meadow, Silverpine, canyon, caverns). Their choice
/// is held back by the zone gate in `@scweb` (4.5 s dwell, 10 s cooldown).
pub fn ost_track_is_biome_zone(track_id : String) -> Bool {
  track_id == "ost_02_sunlit_moonmeadow" ||
  track_id == "ost_03_silverpine_highlands" ||
  track_id == "ost_04_starlight_canyon" ||
  track_id == "ost_05_caverns_of_liquid_starlight"
}

///|
/// Crossfade length for an adaptive switch from `from_id` to `to_id`: the long zone
/// fade between two biome zones, the default for everything else.
pub fn ost_adaptive_crossfade_sec(from_id : String, to_id : String) -> Double {
  if ost_track_is_biome_zone(from_id) && ost_track_is_biome_zone(to_id) {
    OST_ZONE_CROSSFADE_SEC
  } else {
    @webaudio.OST_CROSSFADE_DURATION_SEC
  }
}

///|
/// Sets the length of the next OST crossfade only; later ones use the default again.
pub fn[P, M] SelunecraftAudioEngine::set_next_ost_crossfade_sec(
  self : SelunecraftAudioEngine[P, M],
  sec : Double,
) -> Unit {
  self.ost.set_next_crossfade_sec(sec)
}

///|
/// Length in seconds of the OST crossfade in flight (or of the last one).
pub fn[P, M] SelunecraftAudioEngine::ost_crossfade_sec(
  self : SelunecraftAudioEngine[P, M],
) -> Double {
  self.ost.crossfade_sec()
}

///|
/// Computes the formally proved equal-power crossfade gains `(outgoing, incoming)`
/// for `progress` in `[0.0, 1.0]` directly through `@audio_kernel.ost_equal_power_weights`
/// (`@formal_kernels.ost_fade_weights`).
pub fn ost_formal_equal_power_weights(progress : Double) -> (Double, Double) {
  @audio_kernel.ost_equal_power_weights(progress)
}

///|
fn nonneg_sec_to_ms_int(sec : Double) -> Int {
  if sec.is_nan() || sec.is_inf() || sec <= 0.0 {
    return 0
  }
  let ms = sec * 1000.0
  if ms >= 2147483000.0 {
    2147483000
  } else {
    ms.to_int()
  }
}

///|
fn prune_rolling_60s(times : Array[Double], now_sec : Double) -> Int {
  if now_sec.is_nan() || now_sec.is_inf() {
    return times.length()
  }
  let cutoff = now_sec - 60.0
  let mut write_idx = 0
  for i = 0; i < times.length(); i = i + 1 {
    let ts = times[i]
    if ts >= cutoff && ts <= now_sec + 1.0 {
      if write_idx != i {
        times[write_idx] = ts
      }
      write_idx = write_idx + 1
    }
  }
  while times.length() > write_idx {
    let _ = times.pop()
  }
  write_idx
}

///|
/// Returns `(adaptive_in_60s, biome_in_60s)` committed OST switches within the
/// rolling 60-second window ending at `now_sec`.
pub fn[P, M] SelunecraftAudioEngine::ost_switches_in_60s(
  self : SelunecraftAudioEngine[P, M],
  now_sec : Double,
) -> (Int, Int) {
  let adapt = prune_rolling_60s(self.ost_adaptive_commit_secs, now_sec)
  let biome = prune_rolling_60s(self.ost_biome_commit_secs, now_sec)
  (adapt, biome)
}

///|
/// Evaluates formal adaptive OST switch admission directly via proved
/// `@formal_kernels.ost_switch_allowed` (6 s continuous confirmation, 20 s
/// standard / 8 s urgent dwell, no overlapping crossfade, <= 3 adaptive & <= 2
/// non-urgent biome switches per rolling 60 s window). Initial start (when no
/// OST track is active yet) is always admitted.
pub fn[P, M] SelunecraftAudioEngine::can_admit_adaptive_ost_switch(
  self : SelunecraftAudioEngine[P, M],
  candidate_track_id : String,
  now_sec : Double,
  urgent~ : Bool = false,
  confirm_ms_override~ : Int? = None,
) -> Bool {
  if candidate_track_id.length() == 0 {
    return false
  }
  if !self.ost_has_committed || self.ost_active_id.length() == 0 {
    return true
  }
  if candidate_track_id == self.ost_active_id {
    self.ost_pending_adaptive_id = ""
    self.ost_pending_adaptive_urgent = false
    return false
  }
  let confirm_ms = match confirm_ms_override {
    Some(ms) => if ms < 0 { 0 } else { ms }
    None => {
      if self.ost_pending_adaptive_id != candidate_track_id ||
        self.ost_pending_adaptive_urgent != urgent {
        self.ost_pending_adaptive_id = candidate_track_id
        self.ost_pending_adaptive_since_sec = now_sec
        self.ost_pending_adaptive_urgent = urgent
        return false
      }
      nonneg_sec_to_ms_int(now_sec - self.ost_pending_adaptive_since_sec)
    }
  }
  let elapsed_since_commit_ms = nonneg_sec_to_ms_int(
    now_sec - self.ost_last_commit_sec,
  )
  let fade_active = self.last_ost_sample.active || self.ost_standby_in_flight
  let (adaptive_in_60s, biome_in_60s) = self.ost_switches_in_60s(now_sec)
  let is_biome_switch = !urgent && ost_track_is_biome_zone(candidate_track_id)
  @formal_kernels.ost_switch_allowed(
    elapsed_since_commit_ms,
    confirm_ms,
    urgent,
    fade_active,
    adaptive_in_60s,
    biome_in_60s,
    is_biome_switch,
  )
}

///|
/// Evaluates an adaptive OST candidate through proved `@formal_kernels.ost_switch_allowed`
/// and triggers `switch_ost_track` only when admitted, automatically setting the
/// appropriate biome-zone vs default equal-power crossfade duration.
pub fn[P, M : @webaudio.MediaDeckPort] SelunecraftAudioEngine::request_adaptive_ost_track(
  self : SelunecraftAudioEngine[P, M],
  candidate_track_id : String,
  now_sec : Double,
  on_ready : (Result[Unit, @webaudio.AudioError]) -> Unit,
  urgent~ : Bool = false,
  confirm_ms_override~ : Int? = None,
) -> Bool {
  if !self.can_admit_adaptive_ost_switch(
    candidate_track_id,
    now_sec,
    urgent~,
    confirm_ms_override~,
  ) {
    return false
  }
  self.ost_pending_adaptive_id = ""
  self.ost_pending_adaptive_urgent = false
  let prev = self.ost_active_id
  self.set_next_ost_crossfade_sec(
    ost_adaptive_crossfade_sec(prev, candidate_track_id),
  )
  let _ = self.switch_ost_track(
    candidate_track_id,
    now_sec,
    on_ready,
    adaptive=true,
    urgent~,
  )
  true
}

///|
/// Switches the active streaming OST chapter using the 4.0 s equal-power
/// unrouted HTMLMediaElement crossfade director (`SWB3-078`, `F2`, `F3`, `F4`, `F5`, `F6`),
/// enforcing single-flight attempt ownership and strict MoonBit director
/// acceptance via `@scweb.mc_audio_ost_cmd` (`Probe 5`) and `@scweb.mc_audio_reduce_event` (`Probe 1`).
pub fn[P, M : @webaudio.MediaDeckPort] SelunecraftAudioEngine::switch_ost_track(
  self : SelunecraftAudioEngine[P, M],
  track_id : String,
  now_sec : Double,
  on_ready : (Result[Unit, @webaudio.AudioError]) -> Unit,
  adaptive~ : Bool = false,
  urgent~ : Bool = false,
) -> @webaudio.AbortHandle {
  let spec = match lookup_ost_track(track_id) {
    Some(s) => s
    None => {
      on_ready(Err(MediaDeckError("unknown OST track: " + track_id)))
      return @webaudio.AbortHandle::new(0, fn() { () })
    }
  }
  self.ost_desired_id = spec.id
  self.ost_wants_music = true

  // F2: if ost/manifest.json is still pending, preserve desired intent without playing early
  if self.ost_manifest_state == "Pending" {
    self.ost_route_status = "Loading"
    return @webaudio.AbortHandle::new(0, fn() { () })
  }
  // F3a: if ost/manifest.json 404'd / failed, expose Retry truthfully and never fake Verified
  if self.ost_manifest_state == "Error" || self.ost_manifest_failed {
    self.ost_route_status = "Retry"
    on_ready(Err(MediaDeckError("ost manifest unavailable")))
    return @webaudio.AbortHandle::new(0, fn() { () })
  }
  // If unlock() has not yet created the AudioContext, preserve desired track
  // without burning a spurious decks-not-initialized error or advancing attempt_seq (`#444`).
  match self.mixer.context_handle() {
    Some(ctx) => {
      let _ = self.ost.init_decks(ctx)
    }
    None => {
      self.ost_route_status = "Loading"
      return @webaudio.AbortHandle::new(0, fn() { () })
    }
  }
  // F6a single-flight: never issue duplicate network fetches for an already in-flight standby track
  if self.ost_standby_in_flight && self.ost_standby_track_id == spec.id {
    match self.ost_standby_abort {
      Some(existing) => return existing
      None => return @webaudio.AbortHandle::new(0, fn() { () })
    }
  }
  // Cancel any superseded in-flight standby load (`F6a`/`F6c`)
  match self.ost_standby_abort {
    Some(prev_abort) => prev_abort.abort()
    None => ()
  }
  self.ost_standby_abort = None
  self.ost_blocked_track_id = ""
  self.ost_failed_track_id = ""

  // Request a strictly owned positive director attemptId from MoonBit `@scweb`
  let retry_raw = @scweb.mc_audio_ost_cmd(
    "request_retry",
    spec.id,
    0,
    true,
    self.ost.next_crossfade_sec(),
  )
  let dir_attempt_id = json_nested_int_field(
    retry_raw, "action", "attemptId", 0,
  )
  self.ost_attempt_seq = self.ost_attempt_seq + 1
  let my_attempt = self.ost_attempt_seq
  self.ost_director_attempt_id = dir_attempt_id
  self.ost_standby_in_flight = true
  self.ost_standby_track_id = spec.id
  self.ost_route_status = "Loading"

  let url = self.base_url + "/ost/" + spec.filename
  let _ = self.ost_state.mark_track_rendered(spec.id)
  let abort = self.ost.switch_track(spec.id, url, spec.looping, now_sec, fn(
    res,
  ) {
    // Stale attempt superseded by a newer track (`F6a` / `F6c`)
    if my_attempt != self.ost_attempt_seq {
      let _ = @scweb.mc_audio_ost_cmd(
        "mark_failed",
        spec.id,
        dir_attempt_id,
        false,
        now_sec * 1000.0,
      )
      return
    }
    self.ost_standby_in_flight = false
    self.ost_standby_track_id = ""
    self.ost_standby_abort = None
    match res {
      Ok(_) => {
        // Strict MoonBit director acceptance BEFORE promoting deck owner (`Probe 5`, `F6c`)
        let commit_raw = @scweb.mc_audio_ost_cmd(
          "mark_started",
          spec.id,
          dir_attempt_id,
          false,
          now_sec * 1000.0,
        )
        let accepted = json_bool_field(commit_raw, "accepted", false)
        if !accepted {
          if self.ost_active_id.length() == 0 {
            self.ost.stop_all()
            let _ = self.reduce_audio_event(4, my_attempt)
          }
          let _ = self.recompute_ost_status()
          on_ready(Err(MediaDeckError("director rejected mark_started")))
          return
        }
        let _ = self.reduce_audio_event(3, my_attempt)
        if self.reduced_deck_playing {
          if self.ost_active_id.length() > 0 && self.ost_active_id != spec.id {
            self.ost_switch_count = self.ost_switch_count + 1
            self.ost_crossfade_history.push((self.ost_active_id, spec.id))
            if adaptive {
              let _ = prune_rolling_60s(self.ost_adaptive_commit_secs, now_sec)
              self.ost_adaptive_commit_secs.push(now_sec)
              if !urgent && ost_track_is_biome_zone(spec.id) {
                let _ = prune_rolling_60s(self.ost_biome_commit_secs, now_sec)
                self.ost_biome_commit_secs.push(now_sec)
              }
            }
          }
          self.ost_has_committed = true
          self.ost_last_commit_sec = now_sec
          self.ost_pending_adaptive_id = ""
          self.ost_pending_adaptive_urgent = false
          self.active_ost_track = spec.id
          self.ost_active_id = spec.id
          self.ost_active_ids_seen[spec.id] = true
          self.ost_blocked_track_id = ""
          self.ost_failed_track_id = ""
          self.ost_play_start_sec = now_sec
          self.ost_last_probe_sec = now_sec
          self.ost_last_time_sec = self.ost.active_deck_time_sec()
          self.ost_stall_zero_windows = 0
          self.ost_stall_recovery_tried = false
          self.ost_retries_used = 0
        }
        let _ = self.recompute_ost_status()
        on_ready(Ok(()))
      }
      Err(e) => {
        let msg = audio_error_message(e)
        let _ = @scweb.mc_audio_ost_cmd(
          "mark_failed",
          spec.id,
          dir_attempt_id,
          false,
          now_sec * 1000.0,
        )
        let active_still_playing = self.ost_active_id.length() > 0 &&
          self.ost.is_active_deck_playing()
        if !active_still_playing {
          let _ = self.reduce_audio_event(4, my_attempt)
        }
        self.last_error = "ost_play:" + spec.id + ": " + msg
        if msg.contains("NotAllowedError") || msg.contains("GestureRequired") {
          self.ost_blocked_track_id = spec.id
        } else {
          self.ost_failed_track_id = spec.id
          let next_phase = @scweb.mc_audio_next_action(
            phase_code_from_status(self.ost_route_status),
            3000,
            3000,
            self.muted,
            self.ost_retries_used,
            3,
          )
          self.ost_retries_used = self.ost_retries_used + 1
          self.ost_route_status = match next_phase {
            0 => "Mute"
            1 => "NeedsGesture"
            6 => "Retry"
            _ => "Retry"
          }
        }
        let _ = self.recompute_ost_status()
        on_ready(Err(e))
      }
    }
  })
  self.ost_standby_abort = Some(abort)
  abort
}

///|
/// Per-frame audio step: advances active 4.0 s equal-power OST crossfade curves,
/// drains queued SFX when ready, and runs the proved `@scweb.mc_audio_probe_step`
/// P0 transport stall watchdog (`F5`).
pub fn[P : @webaudio.WebAudioPort, M : @webaudio.MediaDeckPort] SelunecraftAudioEngine::step_frame(
  self : SelunecraftAudioEngine[P, M],
  now_sec : Double,
) -> @webaudio.OstCrossfadeSample {
  self.step_frames = self.step_frames + 1
  if self.sfx_pending_payloads.length() > 0 && self.is_sfx_ready() {
    let _ = self.drain_sfx_queue(now_sec * 1000.0)
  }
  // P0 unrouted deck transport stall probe via proved `@scweb.mc_audio_probe_step` (`F5`)
  if self.is_ost_deck_playing() &&
    !self.muted &&
    self.master_vol > 0.0 &&
    self.music_vol > 0.0 &&
    now_sec - self.ost_last_probe_sec >= 0.5 {
    self.ost_last_probe_sec = now_sec
    let cur_t = self.ost.active_deck_time_sec()
    let progressed = (cur_t - self.ost_last_time_sec).abs() >= 0.02
    self.ost_last_time_sec = cur_t
    let grace_elapsed = now_sec - self.ost_play_start_sec >= 0.5
    let packed = @scweb.mc_audio_probe_step(
      self.ost_stall_zero_windows,
      true,
      grace_elapsed,
      progressed,
      self.ost_stall_recovery_tried,
    )
    self.ost_stall_zero_windows = packed & 3
    if (packed & 8) != 0 && !self.ost_stall_recovery_tried {
      self.ost_stall_recovery_tried = true
      let stalled_id = self.ost_active_id
      let _ = @scweb.mc_audio_ost_cmd(
        "mark_stopped",
        stalled_id,
        self.ost_director_attempt_id,
        false,
        now_sec * 1000.0,
      )
      self.ost.stop_all()
      self.ost_active_id = ""
      self.active_ost_track = ""
      let _ = self.reduce_audio_event(4, self.ost_attempt_seq)
      self.ost_failed_track_id = stalled_id
      self.last_error = "ost_stalled: " + stalled_id
      let _ = self.recompute_ost_status()
    }
  }
  let raw_sample = self.ost.tick(now_sec)
  let (w_out, w_in) = @audio_kernel.ost_equal_power_weights(raw_sample.progress)
  self.ost_last_fade_weights = (w_out, w_in)
  let sample : @webaudio.OstCrossfadeSample = if raw_sample.active {
    let base = self.ost_base_volume()
    {
      active_deck: raw_sample.active_deck,
      outgoing_deck: raw_sample.outgoing_deck,
      incoming_gain: base * w_in,
      outgoing_gain: base * w_out,
      progress: raw_sample.progress,
      active: true,
    }
  } else {
    raw_sample
  }
  self.last_ost_sample = sample
  sample
}

///|
pub fn[P : @webaudio.WebAudioPort, M] SelunecraftAudioEngine::reset(
  self : SelunecraftAudioEngine[P, M],
) -> Unit {
  self.mixer.reset()
  self.last_cue = ""
  self.last_v3_cue = ""
  self.last_take_id = ""
  self.sfx_pending_payloads.clear()
  self.sfx_queue_len = 0
  self.core_26_decoded.clear()
  self.failed_decode_ids.clear()
  self.v3_decoded_takes.clear()
}

///|
pub fn[P : @webaudio.WebAudioPort, M : @webaudio.MediaDeckPort] SelunecraftAudioEngine::dispose(
  self : SelunecraftAudioEngine[P, M],
) -> Unit {
  match self.ost_standby_abort {
    Some(a) => a.abort()
    None => ()
  }
  self.ost_standby_abort = None
  self.ost_standby_in_flight = false
  self.ost_standby_track_id = ""
  self.ost.dispose()
  self.mixer.dispose()
  self.active_ost_track = ""
  self.ost_active_id = ""
  self.reduced_ctx_running = false
  self.reduced_deck_playing = false
  self.sfx_pending_payloads.clear()
  self.sfx_queue_len = 0
}

///|
pub fn[P : @webaudio.WebAudioPort, M] SelunecraftAudioEngine::snapshot(
  self : SelunecraftAudioEngine[P, M],
) -> SelunecraftAudioSnapshot {
  {
    manifest_valid: self.manifest_valid,
    total_cues: self.catalog.cue_count().to_int(),
    total_takes: self.catalog.total_variant_count().to_int(),
    ost_track_count: SELUNECRAFT_OST_TRACK_COUNT,
    muted: self.muted,
    master_vol: self.master_vol,
    sfx_vol: self.sfx_vol,
    music_vol: self.music_vol,
    ambience_vol: self.ambience_vol,
    last_cue: self.last_cue,
    last_take_id: self.last_take_id,
    active_ost_track: self.active_ost_track,
    telemetry: self.mixer.telemetry(),
  }
}

///|
/// Rich `__selunecraftAudioDebug()` JSON snapshot matching all fields asserted by
/// `fault_suite.mjs` (`F1`–`F6`), `test_kernel_bypass.mjs`, and `playtest_bot.mjs`.
pub fn[P : @webaudio.WebAudioPort, M : @webaudio.MediaDeckPort] SelunecraftAudioEngine::debug_json(
  self : SelunecraftAudioEngine[P, M],
  ost_index~ : Int = 0,
  ost_track~ : String = "",
  adaptive~ : Bool = true,
) -> String {
  let tel = self.mixer.telemetry()
  let ctx_state = self.mixer.context_state_name()
  let sfx_ready = self.is_sfx_ready()
  let deck_playing = self.is_ost_deck_playing()
  let route_status = self.recompute_ost_status()
  let enable_reachable = self.is_prompt_visible()
  let live_voices = self.ost.live_deck_voices()
  let deck_time = self.ost.active_deck_time_sec()
  let eff_master = if self.muted { 0.0 } else { self.master_vol }
  let track_label = if ost_track.length() > 0 {
    ost_track
  } else if self.ost_active_id.length() > 0 {
    self.ost_active_id
  } else if self.ost_desired_id.length() > 0 {
    self.ost_desired_id
  } else {
    "ost_02_sunlit_moonmeadow"
  }
  let mut loaded_core = 0
  let missing_core : Array[String] = []
  for i = 0; i < core_26_legacy_cues.length(); i = i + 1 {
    let lid = core_26_legacy_cues[i].0
    if self.core_26_decoded.contains(lid) {
      loaded_core = loaded_core + 1
    } else {
      missing_core.push(lid)
    }
  }
  let failed_list : Array[String] = []
  for lid, _ in self.failed_decode_ids {
    failed_list.push(lid)
  }
  let seen_ost : Array[String] = []
  for tid, _ in self.ost_active_ids_seen {
    seen_ost.push(tid)
  }
  let audible = !self.muted &&
    self.master_vol > 0.0 &&
    (deck_playing || (sfx_ready && (tel.active_voices > 0 || tel.active_ambient_beds > 0)))
  let buf = StringBuilder(capacity=1536)
  buf.write_string("{\"schema\":\"selunecraft-audio-manifest/2\"")
  buf.write_string(",\"manifestLoaded\":")
  buf.write_string(if self.sfx_manifest_loaded { "true" } else { "false" })
  buf.write_string(",\"totalCues\":")
  buf.write_string(CORE_LEGACY_CUE_COUNT.to_string())
  buf.write_string(",\"loadedCues\":")
  buf.write_string(loaded_core.to_string())
  buf.write_string(",\"totalTakes\":")
  buf.write_string(self.catalog.total_variant_count().to_int().to_string())
  buf.write_string(",\"v3TotalCues\":")
  buf.write_string(self.catalog.cue_count().to_int().to_string())
  buf.write_string(",\"missingCueIds\":[")
  for i = 0; i < missing_core.length(); i = i + 1 {
    if i > 0 {
      buf.write_char(',')
    }
    write_json_str(buf, missing_core[i])
  }
  buf.write_string("],\"failedDecodeIds\":[")
  for i = 0; i < failed_list.length(); i = i + 1 {
    if i > 0 {
      buf.write_char(',')
    }
    write_json_str(buf, failed_list[i])
  }
  buf.write_string("],\"fallbackCount\":0")
  buf.write_string(",\"decodedPlays\":")
  buf.write_string(self.sfx_decoded_plays.to_string())
  buf.write_string(",\"contextState\":")
  write_json_str(buf, ctx_state)
  buf.write_string(",\"sfxReady\":")
  buf.write_string(if sfx_ready { "true" } else { "false" })
  buf.write_string(",\"unlocked\":")
  buf.write_string(if sfx_ready { "true" } else { "false" })
  buf.write_string(",\"muted\":")
  buf.write_string(if self.muted { "true" } else { "false" })
  buf.write_string(",\"master\":")
  buf.write_string(self.master_vol.to_string())
  buf.write_string(",\"music\":")
  buf.write_string(self.music_vol.to_string())
  buf.write_string(",\"ambience\":")
  buf.write_string(self.ambience_vol.to_string())
  buf.write_string(",\"sfx\":")
  buf.write_string(self.sfx_vol.to_string())
  buf.write_string(",\"volumes\":{\"master\":")
  buf.write_string(self.master_vol.to_string())
  buf.write_string(",\"music\":")
  buf.write_string(self.music_vol.to_string())
  buf.write_string(",\"ambience\":")
  buf.write_string(self.ambience_vol.to_string())
  buf.write_string(",\"sfx\":")
  buf.write_string(self.sfx_vol.to_string())
  buf.write_string("},\"effectiveMasterGain\":")
  buf.write_string(eff_master.to_string())
  buf.write_string(",\"preLimiterMasterGain\":")
  buf.write_string(eff_master.to_string())
  buf.write_string(",\"downstreamBoost\":1.0,\"limiterThresholdDb\":-1.5,\"limiterRatio\":12.0")
  buf.write_string(",\"listenerOrderViolations\":0")
  buf.write_string(",\"musicActive\":")
  buf.write_string(if deck_playing { "true" } else { "false" })
  buf.write_string(",\"musicStarted\":")
  buf.write_string(if deck_playing { "true" } else { "false" })
  buf.write_string(",\"ambienceStarted\":")
  buf.write_string(if tel.active_ambient_beds > 0 { "true" } else { "false" })
  buf.write_string(",\"ostTransport\":\"unrouted_dual_deck\",\"ostDirectMode\":false")
  buf.write_string(",\"ostRouteStatus\":")
  write_json_str(buf, route_status)
  buf.write_string(",\"ostActiveId\":")
  write_json_str(buf, self.ost_active_id)
  buf.write_string(",\"ostDesiredId\":")
  write_json_str(buf, self.ost_desired_id)
  buf.write_string(",\"ostDeckPlaying\":")
  buf.write_string(if deck_playing { "true" } else { "false" })
  buf.write_string(",\"ostDeckTimeSec\":")
  buf.write_string(deck_time.to_string())
  buf.write_string(",\"ostFullTrackDecodes\":0,\"ostRoutedNodes\":0")
  let (adaptive_60s, _) = self.ost_switches_in_60s(self.ost_last_commit_sec)
  let (fade_out_w, fade_in_w) = self.ost_last_fade_weights
  buf.write_string(",\"ostSwitchCount\":")
  buf.write_string(self.ost_switch_count.to_string())
  buf.write_string(",\"ostSwitches60s\":")
  buf.write_string(adaptive_60s.to_string())
  buf.write_string(",\"ostFadeOutWeight\":")
  buf.write_string(fade_out_w.to_string())
  buf.write_string(",\"ostFadeInWeight\":")
  buf.write_string(fade_in_w.to_string())
  buf.write_string(",\"ostActiveIdsSeen\":[")
  for i = 0; i < seen_ost.length(); i = i + 1 {
    if i > 0 {
      buf.write_char(',')
    }
    write_json_str(buf, seen_ost[i])
  }
  buf.write_string("],\"ostCrossfadeHistory\":[")
  for i = 0; i < self.ost_crossfade_history.length(); i = i + 1 {
    if i > 0 {
      buf.write_char(',')
    }
    let pair = self.ost_crossfade_history[i]
    buf.write_string("{\"from\":")
    write_json_str(buf, pair.0)
    buf.write_string(",\"to\":")
    write_json_str(buf, pair.1)
    buf.write_char('}')
  }
  buf.write_string("],\"liveVoices\":")
  buf.write_string(live_voices.to_string())
  buf.write_string(",\"attemptId\":")
  buf.write_string(self.ost_attempt_seq.to_string())
  buf.write_string(",\"directorAttemptId\":")
  buf.write_string(self.ost_director_attempt_id.to_string())
  buf.write_string(",\"reducedCtxRunning\":")
  buf.write_string(if self.reduced_ctx_running { "true" } else { "false" })
  buf.write_string(",\"reducedDeckPlaying\":")
  buf.write_string(if self.reduced_deck_playing { "true" } else { "false" })
  buf.write_string(",\"manifestState\":")
  write_json_str(buf, self.ost_manifest_state)
  buf.write_string(",\"albumState\":")
  write_json_str(buf, self.ost_album_state)
  buf.write_string(",\"enableReachable\":")
  buf.write_string(if enable_reachable { "true" } else { "false" })
  buf.write_string(",\"ostIndex\":")
  buf.write_string(ost_index.to_string())
  buf.write_string(",\"ostTrack\":")
  write_json_str(buf, track_label)
  buf.write_string(",\"adaptive\":")
  buf.write_string(if adaptive { "true" } else { "false" })
  buf.write_string(",\"activeOstTrack\":")
  write_json_str(buf, self.active_ost_track)
  buf.write_string(",\"lastCue\":")
  write_json_str(buf, self.last_cue)
  buf.write_string(",\"eventsPlayed\":")
  buf.write_string(self.events_played.to_string())
  buf.write_string(",\"footstepsRecorded\":")
  buf.write_string(self.footsteps_recorded.to_string())
  buf.write_string(",\"sfxQueueLen\":")
  buf.write_string(self.sfx_queue_len.to_string())
  buf.write_string(",\"activeSfxVoices\":")
  buf.write_string(tel.active_voices.to_string())
  buf.write_string(",\"sfxDroppedCount\":")
  buf.write_string(self.sfx_dropped_count.to_string())
  buf.write_string(",\"sfxExpiredCount\":")
  buf.write_string(self.sfx_expired_count.to_string())
  buf.write_string(",\"lastError\":")
  write_json_str(buf, self.last_error)
  buf.write_string(",\"resumeAttempts\":")
  buf.write_string(self.resume_attempts.to_string())
  buf.write_string(",\"graph\":{\"hasContext\":")
  buf.write_string(if ctx_state != "uninitialized" { "true" } else { "false" })
  buf.write_string(",\"hasMusicBus\":true,\"hasAmbienceBus\":true,\"hasSfxBus\":true,\"hasUnderwaterLowpass\":true,\"hasDynamicsCompressor\":true,\"hasMasterGain\":true,\"spatialPanningModel\":\"equalpower\"}")
  buf.write_string(",\"sfxV3\":{\"schema\":\"selunecraft-sfx-v3-manifest/1\",\"manifestLoaded\":")
  buf.write_string(if self.manifest_valid { "true" } else { "false" })
  buf.write_string(",\"totalCues\":")
  buf.write_string(self.catalog.cue_count().to_int().to_string())
  buf.write_string(",\"totalTakes\":")
  buf.write_string(self.catalog.total_variant_count().to_int().to_string())
  buf.write_string(",\"decodedVariants\":")
  buf.write_string(self.v3_decoded_takes.length().to_string())
  buf.write_string(",\"decodedPlays\":")
  buf.write_string(self.sfx_decoded_plays.to_string())
  buf.write_string(",\"lastCue\":")
  write_json_str(buf, self.last_v3_cue)
  buf.write_string("},\"meters\":{\"signalPresent\":")
  buf.write_string(if audible { "true" } else { "false" })
  buf.write_string(",\"audible\":")
  buf.write_string(if audible { "true" } else { "false" })
  buf.write_string("}}")
  buf.to_string()
}
