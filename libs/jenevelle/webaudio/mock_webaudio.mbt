///|
/// Fault-Injectable Deterministic Mock WebAudioPort & MediaDeckPort.
/// Supports deferred/out-of-order decodes, controlled AudioContext clock,
/// gain-ramp & choke-stop audit logs, duplicate `on_ended` injection, and
/// exact live node & PCM byte refcount verification (`SWB3-022..032`, `SWB3-078`).

///|
#derive(Eq, Debug)
pub(all) struct RecordedVoiceStart {
  handle : VoiceNodeHandle
  buf : BufferHandle
  gain : Double
  playback_rate : Double
  looping : Bool
  relative_pos : Vec3d?
  ref_distance : Double
  max_distance : Double
  rolloff_factor : Double
  started_at_sec : Double
}

///|
#derive(Eq, Debug)
pub(all) struct RecordedChokeRamp {
  handle : VoiceNodeHandle
  target_gain : Double
  start_time_sec : Double
  end_time_sec : Double
}

///|
pub(all) struct PendingMockDecode {
  id : Int
  take_key : String
  byte_len : Int
  mut settled : Bool
  mut aborted : Bool
  priv deliver_ok : (BufferHandle) -> Unit
  priv deliver_err : (AudioError) -> Unit
}

///|
pub struct MockWebAudioPort {
  priv mut next_ctx_id : Int
  priv mut next_buf_id : Int
  priv mut next_voice_id : Int
  priv mut next_abort_id : Int
  priv mut active_ctx : ContextHandle?
  priv mut ctx_phase : AudioContextPhase
  mut now_sec : Double
  mut defer_decodes : Bool
  mut fail_next_resume : Bool
  mut fail_next_decode : Bool
  mut contexts_created : Int
  mut buffers_live : Int
  mut buffer_bytes_live : Int
  mut last_listener_forward : Vec3d
  mut last_listener_up : Vec3d
  started_voices : Array[RecordedVoiceStart]
  choke_ramps : Array[RecordedChokeRamp]
  pending_decodes : Array[PendingMockDecode]
  fetched_urls : Array[(String, String)]
  voice_gain_updates : Array[(VoiceNodeHandle, Double, Double)]
  priv live_voices : Map[Int, (VoiceNodeHandle, (VoiceNodeHandle) -> Unit)]
  priv live_buffers : Map[Int, BufferHandle]
}

///|
pub fn MockWebAudioPort::new() -> MockWebAudioPort {
  {
    next_ctx_id: 0,
    next_buf_id: 0,
    next_voice_id: 0,
    next_abort_id: 0,
    active_ctx: None,
    ctx_phase: Uninitialized,
    now_sec: 1.0,
    defer_decodes: false,
    fail_next_resume: false,
    fail_next_decode: false,
    contexts_created: 0,
    buffers_live: 0,
    buffer_bytes_live: 0,
    last_listener_forward: { x: 0.0, y: 0.0, z: -1.0 },
    last_listener_up: { x: 0.0, y: 1.0, z: 0.0 },
    started_voices: [],
    choke_ramps: [],
    pending_decodes: [],
    fetched_urls: [],
    voice_gain_updates: [],
    live_voices: Map([]),
    live_buffers: Map([]),
  }
}

///|
pub fn MockWebAudioPort::live_nodes(self : MockWebAudioPort) -> Int {
  self.live_voices.length()
}

///|
pub fn MockWebAudioPort::set_defer_decodes(
  self : MockWebAudioPort,
  defer_decodes : Bool,
) -> Unit {
  self.defer_decodes = defer_decodes
}

///|
pub fn MockWebAudioPort::set_fail_next_resume(
  self : MockWebAudioPort,
  fail : Bool,
) -> Unit {
  self.fail_next_resume = fail
}

///|
pub fn MockWebAudioPort::set_fail_next_decode(
  self : MockWebAudioPort,
  fail : Bool,
) -> Unit {
  self.fail_next_decode = fail
}

///|
pub fn MockWebAudioPort::advance_time(
  self : MockWebAudioPort,
  delta_sec : Double,
) -> Unit {
  self.now_sec = self.now_sec + delta_sec
}

///|
/// Completes a deferred decode by index in `pending_decodes` (even out of order!).
pub fn MockWebAudioPort::complete_decode(
  self : MockWebAudioPort,
  pending_idx : Int,
) -> Bool {
  if pending_idx < 0 || pending_idx >= self.pending_decodes.length() {
    return false
  }
  let p = self.pending_decodes[pending_idx]
  if p.settled || p.aborted {
    return false
  }
  p.settled = true
  self.next_buf_id = self.next_buf_id + 1
  let ctx_gen = match self.active_ctx {
    Some(c) => c.gen
    None => 0
  }
  let bh : BufferHandle = { id: self.next_buf_id, gen: ctx_gen, byte_len: p.byte_len }
  self.live_buffers[bh.id] = bh
  self.buffers_live = self.buffers_live + 1
  self.buffer_bytes_live = self.buffer_bytes_live + bh.byte_len
  (p.deliver_ok)(bh)
  true
}

///|
/// Completes a deferred decode even after context reset/dispose to test stale callback rejection.
pub fn MockWebAudioPort::force_deliver_stale_decode(
  self : MockWebAudioPort,
  pending_idx : Int,
) -> Bool {
  if pending_idx < 0 || pending_idx >= self.pending_decodes.length() {
    return false
  }
  let p = self.pending_decodes[pending_idx]
  self.next_buf_id = self.next_buf_id + 1
  let bh : BufferHandle = { id: self.next_buf_id, gen: 999, byte_len: p.byte_len }
  self.live_buffers[bh.id] = bh
  self.buffers_live = self.buffers_live + 1
  self.buffer_bytes_live = self.buffer_bytes_live + bh.byte_len
  (p.deliver_ok)(bh)
  true
}

///|
pub fn MockWebAudioPort::fail_decode(
  self : MockWebAudioPort,
  pending_idx : Int,
  reason : String,
) -> Bool {
  if pending_idx < 0 || pending_idx >= self.pending_decodes.length() {
    return false
  }
  let p = self.pending_decodes[pending_idx]
  if p.settled || p.aborted {
    return false
  }
  p.settled = true
  (p.deliver_err)(DecodeFailed(reason))
  true
}

///|
/// Fires the `on_ended` callback for a voice handle (and removes it from live nodes).
pub fn MockWebAudioPort::fire_voice_ended(
  self : MockWebAudioPort,
  handle : VoiceNodeHandle,
) -> Unit {
  match self.live_voices.get(handle.id) {
    Some((_, cb)) => {
      self.live_voices.remove(handle.id)
      cb(handle)
    }
    None => ()
  }
}

///|
/// Fires `on_ended` twice on the same handle to exercise idempotent settlement (`SWB3-032`).
pub fn MockWebAudioPort::fire_duplicate_voice_ended(
  self : MockWebAudioPort,
  handle : VoiceNodeHandle,
) -> Unit {
  match self.live_voices.get(handle.id) {
    Some((_, cb)) => {
      self.live_voices.remove(handle.id)
      cb(handle)
      cb(handle)
    }
    None => ()
  }
}

///|
pub impl WebAudioPort for MockWebAudioPort with ensure_and_resume(
  self,
  trusted_gesture,
  on_done,
) {
  if !trusted_gesture {
    on_done(Err(GestureRequired))
    return
  }
  if self.fail_next_resume {
    self.fail_next_resume = false
    on_done(Err(GestureRequired))
    return
  }
  match self.active_ctx {
    Some(c) => {
      self.ctx_phase = Running
      on_done(Ok((c, Running)))
    }
    None => {
      self.next_ctx_id = self.next_ctx_id + 1
      self.contexts_created = self.contexts_created + 1
      let c : ContextHandle = { id: self.next_ctx_id, gen: self.next_ctx_id }
      self.active_ctx = Some(c)
      self.ctx_phase = Running
      on_done(Ok((c, Running)))
    }
  }
}

///|
pub impl WebAudioPort for MockWebAudioPort with suspend(self, ctx, on_done) {
  match self.active_ctx {
    Some(c) if c == ctx => {
      self.ctx_phase = Suspended
      on_done(Ok(Suspended))
    }
    _ => on_done(Err(InvalidHandle))
  }
}

///|
pub impl WebAudioPort for MockWebAudioPort with dispose_context(self, ctx) {
  match self.active_ctx {
    Some(c) if c == ctx => {
      self.active_ctx = None
      self.ctx_phase = Disposed
      self.live_voices.clear()
    }
    _ => ()
  }
}

///|
pub impl WebAudioPort for MockWebAudioPort with current_time_sec(self, _ctx) {
  self.now_sec
}

///|
pub impl WebAudioPort for MockWebAudioPort with set_listener_orientation(
  self,
  _ctx,
  forward,
  up,
) {
  self.last_listener_forward = forward
  self.last_listener_up = up
}

///|
pub impl WebAudioPort for MockWebAudioPort with decode_audio(
  self,
  ctx,
  take_key,
  encoded_bytes,
  on_done,
) {
  self.next_abort_id = self.next_abort_id + 1
  let aid = self.next_abort_id
  let pcm_len = if encoded_bytes.length() > 0 {
    encoded_bytes.length() * 4
  } else {
    1024
  }
  if self.fail_next_decode {
    self.fail_next_decode = false
    on_done(Err(DecodeFailed("injected decode failure")))
    return AbortHandle::new(aid, fn() { () })
  }
  if self.defer_decodes {
    let rec : PendingMockDecode = {
      id: aid,
      take_key,
      byte_len: pcm_len,
      settled: false,
      aborted: false,
      deliver_ok: fn(bh) { on_done(Ok(bh)) },
      deliver_err: fn(e) { on_done(Err(e)) },
    }
    self.pending_decodes.push(rec)
    return AbortHandle::new(aid, fn() {
      if !rec.settled && !rec.aborted {
        rec.aborted = true
        (rec.deliver_err)(DecodeAborted)
      }
    })
  }
  self.next_buf_id = self.next_buf_id + 1
  let bh : BufferHandle = { id: self.next_buf_id, gen: ctx.gen, byte_len: pcm_len }
  self.live_buffers[bh.id] = bh
  self.buffers_live = self.buffers_live + 1
  self.buffer_bytes_live = self.buffer_bytes_live + bh.byte_len
  on_done(Ok(bh))
  AbortHandle::new(aid, fn() { () })
}

///|
pub impl WebAudioPort for MockWebAudioPort with fetch_and_decode_audio(
  self,
  ctx,
  take_key,
  url,
  on_done,
) {
  self.fetched_urls.push((take_key, url))
  WebAudioPort::decode_audio(self, ctx, take_key, Bytes::make(64, b'\x02'), on_done)
}

///|
pub impl WebAudioPort for MockWebAudioPort with release_buffer(
  self,
  _ctx,
  buf,
) {
  match self.live_buffers.get(buf.id) {
    Some(b) => {
      self.live_buffers.remove(buf.id)
      self.buffers_live = self.buffers_live - 1
      self.buffer_bytes_live = self.buffer_bytes_live - b.byte_len
    }
    None => ()
  }
}

///|
pub impl WebAudioPort for MockWebAudioPort with start_buffer_source(
  self,
  ctx,
  buf,
  gain,
  playback_rate,
  looping,
  relative_pos,
  ref_distance,
  max_distance,
  rolloff_factor,
  on_ended,
) {
  match self.active_ctx {
    Some(c) if c == ctx && self.ctx_phase == Running => ()
    _ => return Err(ContextDisposed)
  }
  self.next_voice_id = self.next_voice_id + 1
  let vh : VoiceNodeHandle = { id: self.next_voice_id, gen: ctx.gen }
  self.live_voices[vh.id] = (vh, on_ended)
  self.started_voices.push({
    handle: vh,
    buf,
    gain,
    playback_rate,
    looping,
    relative_pos,
    ref_distance,
    max_distance,
    rolloff_factor,
    started_at_sec: self.now_sec,
  })
  Ok(vh)
}

///|
pub impl WebAudioPort for MockWebAudioPort with schedule_fade_and_stop(
  self,
  _ctx,
  voice,
  target_gain,
  end_time_sec,
) {
  if !self.live_voices.contains(voice.id) {
    return Err(InvalidHandle)
  }
  self.choke_ramps.push({
    handle: voice,
    target_gain,
    start_time_sec: self.now_sec,
    end_time_sec,
  })
  Ok(())
}

///|
pub impl WebAudioPort for MockWebAudioPort with set_voice_gain(
  self,
  _ctx,
  voice,
  gain,
  at_time_sec,
) {
  if !self.live_voices.contains(voice.id) {
    return Err(InvalidHandle)
  }
  self.voice_gain_updates.push((voice, gain, at_time_sec))
  Ok(())
}

///|
pub impl WebAudioPort for MockWebAudioPort with stop_and_release_voice(
  self,
  _ctx,
  voice,
) {
  self.live_voices.remove(voice.id)
}

///|
pub impl WebAudioPort for MockWebAudioPort with live_node_count(self) {
  self.live_voices.length()
}

///|
#derive(Eq, Debug)
pub(all) struct RecordedDeckGain {
  deck : MediaDeckHandle
  gain : Double
  at_time_sec : Double
}

///|
pub struct MockMediaDeckPort {
  priv mut next_id : Int
  priv mut next_abort_id : Int
  live_decks : Map[Int, MediaDeckSlot]
  gain_log : Array[RecordedDeckGain]
  stopped_decks : Array[MediaDeckHandle]
  loaded_tracks : Array[(MediaDeckHandle, String, String)]
}

///|
pub fn MockMediaDeckPort::new() -> MockMediaDeckPort {
  {
    next_id: 0,
    next_abort_id: 0,
    live_decks: Map([]),
    gain_log: [],
    stopped_decks: [],
    loaded_tracks: [],
  }
}

///|
pub impl MediaDeckPort for MockMediaDeckPort with create_deck(self, ctx, slot) {
  self.next_id = self.next_id + 1
  let h : MediaDeckHandle = { id: self.next_id, gen: ctx.gen }
  self.live_decks[h.id] = slot
  Ok(h)
}

///|
pub impl MediaDeckPort for MockMediaDeckPort with load_and_play(
  self,
  deck,
  track_id,
  url,
  _looping,
  initial_gain,
  on_ready,
) {
  self.next_abort_id = self.next_abort_id + 1
  let aid = self.next_abort_id
  if !self.live_decks.contains(deck.id) {
    on_ready(Err(InvalidHandle))
    return AbortHandle::new(aid, fn() { () })
  }
  self.loaded_tracks.push((deck, track_id, url))
  self.gain_log.push({ deck, gain: initial_gain, at_time_sec: 0.0 })
  on_ready(Ok(()))
  AbortHandle::new(aid, fn() { () })
}

///|
pub impl MediaDeckPort for MockMediaDeckPort with set_deck_gain(
  self,
  deck,
  gain,
  at_time_sec,
) {
  if !self.live_decks.contains(deck.id) {
    return Err(InvalidHandle)
  }
  self.gain_log.push({ deck, gain, at_time_sec })
  Ok(())
}

///|
pub impl MediaDeckPort for MockMediaDeckPort with stop_deck(self, deck) {
  self.stopped_decks.push(deck)
}

///|
pub impl MediaDeckPort for MockMediaDeckPort with dispose_deck(self, deck) {
  self.live_decks.remove(deck.id)
}
