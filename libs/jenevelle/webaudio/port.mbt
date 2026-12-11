///|
/// Jenevelle v3 WebAudioPort & MediaDeckPort Traits (`SWB3-022..032`, `SWB3-078`).
/// All asynchronous operations use explicit completion callbacks + `AbortHandle`
/// (zero public Promise types in `.mbti`).

///|
pub(open) trait WebAudioPort {
  /// Ensures a single AudioContext exists for the active session and resumes it
  /// only when `trusted_gesture` is true (`SWB3-022`).
  ensure_and_resume(
    Self,
    trusted_gesture : Bool,
    on_done : (Result[(ContextHandle, AudioContextPhase), AudioError]) -> Unit,
  ) -> Unit

  /// Suspends the active AudioContext cleanly.
  suspend(
    Self,
    ctx : ContextHandle,
    on_done : (Result[AudioContextPhase, AudioError]) -> Unit,
  ) -> Unit

  /// Closes and disposes the AudioContext, invalidating its generation.
  dispose_context(Self, ctx : ContextHandle) -> Unit

  /// Current AudioContext time in seconds.
  current_time_sec(Self, ctx : ContextHandle) -> Double

  /// Real AudioContext state name (`"running"`, `"suspended"`, `"closed"`, or `"uninitialized"`).
  context_state_name(Self, ctx : ContextHandle) -> String

  /// Fetches a same-origin text/JSON manifest URL with timeout + AbortHandle (no Promise in `.mbti`).
  fetch_text(
    Self,
    url : String,
    timeout_ms : Int,
    on_done : (Result[String, AudioError]) -> Unit,
  ) -> AbortHandle

  /// Updates listener orientation at the floating origin `(0, 0, 0)` (`SWB3-029`).
  set_listener_orientation(
    Self,
    ctx : ContextHandle,
    forward : Vec3d,
    up : Vec3d,
  ) -> Unit

  /// Decodes encoded audio bytes into a host AudioBuffer via callback + AbortHandle.
  decode_audio(
    Self,
    ctx : ContextHandle,
    take_key : String,
    encoded_bytes : Bytes,
    on_done : (Result[BufferHandle, AudioError]) -> Unit,
  ) -> AbortHandle

  /// Fetches a same-origin audio asset URL and decodes it into a host AudioBuffer
  /// via callback + AbortHandle (no public Promise; `SWB3-022`, `SWB3-024`).
  fetch_and_decode_audio(
    Self,
    ctx : ContextHandle,
    take_key : String,
    url : String,
    on_done : (Result[BufferHandle, AudioError]) -> Unit,
  ) -> AbortHandle

  /// Releases a decoded host AudioBuffer, decrementing live PCM byte tracking.
  release_buffer(Self, ctx : ContextHandle, buf : BufferHandle) -> Unit

  /// Starts a buffer source node (one-shot or looping) with optional listener-relative
  /// spatial panner offset (`SWB3-029`). Calls `on_ended` when playback finishes.
  start_buffer_source(
    Self,
    ctx : ContextHandle,
    buf : BufferHandle,
    gain : Double,
    playback_rate : Double,
    looping : Bool,
    relative_pos : Vec3d?,
    ref_distance : Double,
    max_distance : Double,
    rolloff_factor : Double,
    on_ended : (VoiceNodeHandle) -> Unit,
  ) -> Result[VoiceNodeHandle, AudioError]

  /// Schedules a linear gain ramp from current gain to `target_gain` at `end_time_sec`
  /// and stops/releases the source at `end_time_sec` (`SWB3-028` 30 ms choke fade).
  schedule_fade_and_stop(
    Self,
    ctx : ContextHandle,
    voice : VoiceNodeHandle,
    target_gain : Double,
    end_time_sec : Double,
  ) -> Result[Unit, AudioError]

  /// Updates live gain on a running source (e.g. ambient bed level or spatial taper).
  set_voice_gain(
    Self,
    ctx : ContextHandle,
    voice : VoiceNodeHandle,
    gain : Double,
    at_time_sec : Double,
  ) -> Result[Unit, AudioError]

  /// Immediately stops and releases a voice node (used on world reset / dispose).
  stop_and_release_voice(Self, ctx : ContextHandle, voice : VoiceNodeHandle) -> Unit

  /// Live host node count for lifetime leak verification (`SWB3-032`).
  live_node_count(Self) -> Int
}

///|
/// Streaming HTMLMediaElement + MediaElementAudioSourceNode deck port driven
/// exclusively from MoonBit (`SWB3-078` — zero hand-written JS music deck code).
pub(open) trait MediaDeckPort {
  /// Allocates and connects an HTMLMediaElement + MediaElementAudioSourceNode deck.
  create_deck(
    Self,
    ctx : ContextHandle,
    slot : MediaDeckSlot,
  ) -> Result[MediaDeckHandle, AudioError]

  /// Loads a streaming track URL and starts playback on the deck at initial gain.
  load_and_play(
    Self,
    deck : MediaDeckHandle,
    track_id : String,
    url : String,
    looping : Bool,
    initial_gain : Double,
    on_ready : (Result[Unit, AudioError]) -> Unit,
  ) -> AbortHandle

  /// Applies an equal-power gain value to the deck at the given AudioContext time.
  set_deck_gain(
    Self,
    deck : MediaDeckHandle,
    gain : Double,
    at_time_sec : Double,
  ) -> Result[Unit, AudioError]

  /// Pauses and unloads the deck cleanly.
  stop_deck(Self, deck : MediaDeckHandle) -> Unit

  /// Releases the deck and disconnects its MediaElementAudioSourceNode.
  dispose_deck(Self, deck : MediaDeckHandle) -> Unit

  /// True iff the underlying HTMLMediaElement is actively playing (`!paused && !ended`).
  deck_is_playing(Self, deck : MediaDeckHandle) -> Bool

  /// Current playback time (`currentTime`) of the HTMLMediaElement deck in seconds.
  deck_current_time(Self, deck : MediaDeckHandle) -> Double

  /// Count of live playing HTMLMediaElement decks (must remain `<= 2` per `F6`).
  live_deck_voices(Self) -> Int
}
