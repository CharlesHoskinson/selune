///|
/// Jenevelle v3 Pure-MoonBit Web Audio & Streaming Media Deck Types (`SWB3-022..032`, `SWB3-078`).
/// Callback-only async contract with zero public Promise types and byte-identical
/// `.mbti` across `native`, `js`, `wasm`, and `wasm-gc`.

///|
pub const MAX_ACTIVE_VOICES : Int = 4

///|
pub const MAX_RETIRING_VOICES : Int = 4

///|
pub const PRIORITY_RESERVATION_THRESHOLD : Int = 10

///|
pub const CHOKE_FADE_MS : Int = 30

///|
pub const CHOKE_FADE_SEC : Double = 0.030

///|
pub const OST_CROSSFADE_DURATION_MS : Int = 4000

///|
pub const OST_CROSSFADE_DURATION_SEC : Double = 4.0

///|
pub const MAX_RUNTIME_TRIM : Double = 0.95

///|
pub const EXPECTED_V3_CUE_COUNT : Int = 206

///|
pub const EXPECTED_V3_TAKE_COUNT : Int = 554

///|
pub const DEFAULT_DECODE_CACHE_MAX_BYTES : Int = 16777216

///|
#derive(Eq, Debug)
pub(all) enum AudioContextPhase {
  Uninitialized
  NeedsGesture
  Running
  Suspended
  Closed
  Disposed
}

///|
#derive(Eq, Debug)
pub(all) enum AudioError {
  GestureRequired
  ContextDisposed
  InvalidManifest(String)
  DecodeFailed(String)
  DecodeAborted
  InvalidHandle
  MediaDeckError(String)
  SpatialOutOfRange
  BackendUnavailable(String)
}

///|
#derive(Eq, Debug)
pub(all) struct ContextHandle {
  id : Int
  gen : Int
}

///|
#derive(Eq, Debug)
pub(all) struct BufferHandle {
  id : Int
  gen : Int
  byte_len : Int
}

///|
#derive(Eq, Debug)
pub(all) struct VoiceNodeHandle {
  id : Int
  gen : Int
}

///|
#derive(Eq, Debug)
pub(all) struct MediaDeckHandle {
  id : Int
  gen : Int
}

///|
/// Callback-only cooperative cancellation handle for in-flight decodes and deck loads.
pub struct AbortHandle {
  id : Int
  priv mut aborted : Bool
  priv on_abort : () -> Unit
}

///|
pub fn AbortHandle::new(id : Int, on_abort : () -> Unit) -> AbortHandle {
  { id, aborted: false, on_abort }
}

///|
pub fn AbortHandle::abort(self : AbortHandle) -> Unit {
  if !self.aborted {
    self.aborted = true
    (self.on_abort)()
  }
}

///|
pub fn AbortHandle::is_aborted(self : AbortHandle) -> Bool {
  self.aborted
}

///|
#derive(Eq, Debug)
pub(all) struct Vec3d {
  x : Double
  y : Double
  z : Double
}

///|
#derive(Eq, Debug)
pub(all) struct ListenerPose {
  pos : Vec3d
  forward : Vec3d
  up : Vec3d
}

///|
pub fn ListenerPose::default() -> ListenerPose {
  {
    pos: { x: 0.0, y: 0.0, z: 0.0 },
    forward: { x: 0.0, y: 0.0, z: -1.0 },
    up: { x: 0.0, y: 1.0, z: 0.0 },
  }
}

///|
#derive(Eq, Debug)
pub(all) struct SpatialSample {
  relative_pos : Vec3d
  distance : Double
  attenuation_gain : Double
  audible : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct TakeSpec {
  take_id : String
  path : String
  sha256 : String
  bytes : Int
  sample_rate_hz : Int
  channels : Int
  measured_lufs : Double
  true_peak_dbtp : Double
  audition_flag : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct CueSpec {
  cue_id : String
  category : String
  replaces_v2 : String?
  looping : Bool
  target_lufs : Double
  cooldown_ms : Int
  max_voices : Int
  priority : Int
  spatial : Bool
  ref_distance : Double
  max_distance : Double
  rolloff_factor : Double
  duck_eligible : Bool
  takes : Array[TakeSpec]
}

///|
#derive(Eq, Debug)
pub(all) struct SoundBankManifest {
  schema : String
  expected_cue_count : Int
  expected_take_count : Int
  cues : Array[CueSpec]
}

///|
#derive(Eq, Debug)
pub(all) struct PlayRequest {
  cue_id : String
  emitter_id : String
  now_ms : Double
  gain_scale : Double
  playback_rate : Double
  world_pos : Vec3d?
  bypass_cooldown : Bool
  priority_override : Int?
}

///|
pub fn PlayRequest::new(
  cue_id : String,
  now_ms : Double,
  emitter_id~ : String = "",
  gain_scale~ : Double = 1.0,
  playback_rate~ : Double = 1.0,
  world_pos~ : Vec3d? = None,
  bypass_cooldown~ : Bool = false,
  priority_override~ : Int? = None,
) -> PlayRequest {
  {
    cue_id,
    emitter_id,
    now_ms,
    gain_scale,
    playback_rate,
    world_pos,
    bypass_cooldown,
    priority_override,
  }
}

///|
#derive(Eq, Debug)
pub(all) enum VoiceAdmitDecision {
  Admitted(VoiceNodeHandle, String, Double)
  RejectedNotUnlocked
  RejectedUnknownCue
  RejectedNoDecodedTake
  RejectedCooldown
  RejectedCueCap
  RejectedCategoryCap
  RejectedLowerPriority
  RejectedRetiringPoolFull
  RejectedOutOfRange
}

///|
#derive(Eq, Debug)
pub(all) enum GameplayCombatEvent {
  PlayerMeleeHit
  PlayerMeleeAirSwing
  PlayerMeleeGlance
  PlayerIncomingDamage
}

///|
#derive(Eq, Debug)
pub(all) enum MediaDeckSlot {
  DeckA
  DeckB
}

///|
#derive(Eq, Debug)
pub(all) struct OstCrossfadeSample {
  active_deck : MediaDeckSlot
  outgoing_deck : MediaDeckSlot?
  incoming_gain : Double
  outgoing_gain : Double
  progress : Double
  active : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct AudioTelemetry {
  phase : AudioContextPhase
  context_count : Int
  world_epoch : Int
  active_voices : Int
  retiring_voices : Int
  active_ambient_beds : Int
  cached_buffers : Int
  cached_pcm_bytes : Int
  live_host_nodes : Int
  admitted_count : Int
  choked_count : Int
  stale_callbacks_ignored : Int
  duplicate_end_callbacks_ignored : Int
}

///|
/// ABI v3 host bridge function table matching `libs/jenevelle/wasm_bridge/glue/selune_wasm_gc_bridge_v3.mjs`
/// (`audio_*` ops + `StagingArena` byte/UTF-8 slices). Allows `BrowserWebAudioPort`
/// to attach cleanly on `wasm-gc`, `js`, and headless tests with byte-identical `.mbti`.
pub(all) struct WasmAudioV3Bridge {
  audio_ctx_create : (Int) -> Int
  audio_ctx_resume : (Int, Int, (Int) -> Unit, (Int) -> Unit) -> Int
  audio_ctx_suspend : (Int, Int, (Int) -> Unit, (Int) -> Unit) -> Int
  audio_ctx_close : (Int, Int) -> Unit
  audio_ctx_state : (Int, Int) -> Int
  audio_ctx_current_time : (Int, Int) -> Double
  audio_ctx_decode_arena : (Int, Int, Int, Int, (Int) -> Unit, (Int) -> Unit) -> Int
  audio_fetch_decode_arena : (Int, Int, Int, Int, (Int) -> Unit, (Int) -> Unit) -> Int
  audio_create_gain : (Int, Int) -> Int
  audio_create_buffer_source : (Int, Int) -> Int
  audio_create_panner : (Int, Int) -> Int
  audio_node_connect : (Int, Int, Int) -> Int
  audio_node_disconnect : (Int, Int) -> Unit
  audio_param_set_value : (Int, Int, Int, Double) -> Int
  audio_param_set_value_at_time : (Int, Int, Int, Double, Double) -> Int
  audio_param_linear_ramp : (Int, Int, Int, Double, Double) -> Int
  audio_param_cancel_scheduled : (Int, Int, Int, Double) -> Int
  audio_source_set_buffer : (Int, Int, Int) -> Int
  audio_source_set_loop : (Int, Int, Int) -> Int
  audio_source_start : (Int, Int, Double) -> Int
  audio_source_stop : (Int, Int, Double) -> Int
  audio_source_on_ended : (Int, Int, () -> Unit) -> Int
  audio_listener_set_pose_arena : (Int, Int, Int) -> Int
  handle_release : (Int, Int) -> Unit
}

///|
/// ABI v3 streaming HTMLMediaElement bridge function table matching
/// `libs/jenevelle/wasm_bridge/glue/selune_wasm_gc_bridge_v3.mjs` (`media_audio_*`).
pub(all) struct WasmMediaV3Bridge {
  media_audio_create : (Int) -> Int
  media_audio_set_src_arena : (Int, Int, Int, Int) -> Int
  media_audio_set_loop : (Int, Int, Int) -> Int
  media_audio_set_volume : (Int, Int, Double) -> Int
  media_audio_play : (Int, Int, (Int) -> Unit, (Int) -> Unit) -> Int
  media_audio_pause : (Int, Int) -> Unit
  media_audio_current_time : (Int, Int) -> Double
  handle_release : (Int, Int) -> Unit
}
