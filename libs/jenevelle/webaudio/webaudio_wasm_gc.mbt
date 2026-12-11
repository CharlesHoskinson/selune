///|
/// Wasm-GC target thin ABI v3 host adapters for `BrowserWebAudioPort` & `BrowserMediaDeckPort`.
/// Attaches cleanly to `selune_wasm_gc_bridge_v3.mjs` via `WasmAudioV3Bridge` /
/// `WasmMediaV3Bridge` + `StagingArena` (zero hand-written JS, byte-identical 3-target `.mbti`).

///|
pub struct BrowserWebAudioPort {
  priv state : V3AudioBridgeState
}

///|
pub fn BrowserWebAudioPort::new_headless() -> BrowserWebAudioPort {
  { state: V3AudioBridgeState::new() }
}

///|
pub fn BrowserWebAudioPort::bootstrap(
  self : BrowserWebAudioPort,
  inst_id : Int,
  arena : @arena.StagingArena,
) -> Unit {
  self.state.bootstrap(inst_id, arena)
}

///|
pub fn BrowserWebAudioPort::attach_v3_bridge(
  self : BrowserWebAudioPort,
  bridge : WasmAudioV3Bridge,
) -> Unit {
  self.state.attach(bridge)
}

///|
pub fn BrowserWebAudioPort::has_v3_bridge(self : BrowserWebAudioPort) -> Bool {
  self.state.has_bridge()
}

///|
pub fn BrowserWebAudioPort::is_bootstrapped(
  self : BrowserWebAudioPort,
) -> Bool {
  self.state.is_bootstrapped()
}

///|
pub impl WebAudioPort for BrowserWebAudioPort with ensure_and_resume(
  self,
  trusted_gesture,
  on_done,
) {
  self.state.ensure_and_resume(trusted_gesture, on_done)
}

///|
pub impl WebAudioPort for BrowserWebAudioPort with suspend(self, ctx, on_done) {
  self.state.suspend(ctx, on_done)
}

///|
pub impl WebAudioPort for BrowserWebAudioPort with dispose_context(self, ctx) {
  self.state.dispose_context(ctx)
}

///|
pub impl WebAudioPort for BrowserWebAudioPort with current_time_sec(self, ctx) {
  self.state.current_time_sec(ctx)
}

///|
pub impl WebAudioPort for BrowserWebAudioPort with context_state_name(self, ctx) {
  self.state.context_state_name(ctx)
}

///|
pub impl WebAudioPort for BrowserWebAudioPort with fetch_text(
  self,
  url,
  timeout_ms,
  on_done,
) {
  self.state.fetch_text(url, timeout_ms, on_done)
}

///|
pub impl WebAudioPort for BrowserWebAudioPort with set_listener_orientation(
  self,
  ctx,
  forward,
  up,
) {
  self.state.set_listener_orientation(ctx, forward, up)
}

///|
pub impl WebAudioPort for BrowserWebAudioPort with decode_audio(
  self,
  ctx,
  _take_key,
  encoded_bytes,
  on_done,
) {
  self.state.decode_audio(ctx, encoded_bytes, on_done)
}

///|
pub impl WebAudioPort for BrowserWebAudioPort with fetch_and_decode_audio(
  self,
  ctx,
  _take_key,
  url,
  on_done,
) {
  self.state.fetch_and_decode_audio(ctx, url, on_done)
}

///|
pub impl WebAudioPort for BrowserWebAudioPort with release_buffer(
  self,
  _ctx,
  buf,
) {
  self.state.release_buffer(buf)
}

///|
pub impl WebAudioPort for BrowserWebAudioPort with start_buffer_source(
  self,
  ctx,
  buf,
  gain,
  playback_rate,
  looping,
  relative_pos,
  _ref_distance,
  _max_distance,
  _rolloff_factor,
  on_ended,
) {
  self.state.start_buffer_source(
    ctx,
    buf,
    gain,
    playback_rate,
    looping,
    relative_pos,
    on_ended,
  )
}

///|
pub impl WebAudioPort for BrowserWebAudioPort with schedule_fade_and_stop(
  self,
  ctx,
  voice,
  target_gain,
  end_time_sec,
) {
  self.state.schedule_fade_and_stop(ctx, voice, target_gain, end_time_sec)
}

///|
pub impl WebAudioPort for BrowserWebAudioPort with set_voice_gain(
  self,
  ctx,
  voice,
  gain,
  at_time_sec,
) {
  self.state.set_voice_gain(ctx, voice, gain, at_time_sec)
}

///|
pub impl WebAudioPort for BrowserWebAudioPort with stop_and_release_voice(
  self,
  ctx,
  voice,
) {
  self.state.stop_and_release_voice(ctx, voice)
}

///|
pub impl WebAudioPort for BrowserWebAudioPort with live_node_count(self) {
  self.state.live_node_count()
}

///|
pub struct BrowserMediaDeckPort {
  priv state : V3MediaBridgeState
}

///|
pub fn BrowserMediaDeckPort::new_headless() -> BrowserMediaDeckPort {
  { state: V3MediaBridgeState::new() }
}

///|
pub fn BrowserMediaDeckPort::bootstrap(
  self : BrowserMediaDeckPort,
  inst_id : Int,
  arena : @arena.StagingArena,
) -> Unit {
  self.state.bootstrap(inst_id, arena)
}

///|
pub fn BrowserMediaDeckPort::attach_v3_bridge(
  self : BrowserMediaDeckPort,
  bridge : WasmMediaV3Bridge,
) -> Unit {
  self.state.attach(bridge)
}

///|
pub fn BrowserMediaDeckPort::has_v3_bridge(
  self : BrowserMediaDeckPort,
) -> Bool {
  self.state.has_bridge()
}

///|
pub fn BrowserMediaDeckPort::is_bootstrapped(
  self : BrowserMediaDeckPort,
) -> Bool {
  self.state.is_bootstrapped()
}

///|
pub impl MediaDeckPort for BrowserMediaDeckPort with create_deck(
  self,
  ctx,
  _slot,
) {
  self.state.create_deck(ctx)
}

///|
pub impl MediaDeckPort for BrowserMediaDeckPort with load_and_play(
  self,
  deck,
  _track_id,
  url,
  looping,
  initial_gain,
  on_ready,
) {
  self.state.load_and_play(deck, url, looping, initial_gain, on_ready)
}

///|
pub impl MediaDeckPort for BrowserMediaDeckPort with set_deck_gain(
  self,
  deck,
  gain,
  _at_time_sec,
) {
  self.state.set_deck_gain(deck, gain)
}

///|
pub impl MediaDeckPort for BrowserMediaDeckPort with stop_deck(self, deck) {
  self.state.stop_deck(deck)
}

///|
pub impl MediaDeckPort for BrowserMediaDeckPort with dispose_deck(self, deck) {
  self.state.dispose_deck(deck)
}

///|
pub impl MediaDeckPort for BrowserMediaDeckPort with deck_is_playing(self, deck) {
  self.state.deck_is_playing(deck)
}

///|
pub impl MediaDeckPort for BrowserMediaDeckPort with deck_current_time(self, deck) {
  self.state.deck_current_time(deck)
}

///|
pub impl MediaDeckPort for BrowserMediaDeckPort with live_deck_voices(self) {
  self.state.live_deck_voices()
}
