///|
/// Wasm-GC target thin ABI v3 host adapters for `BrowserWebAudioPort` & `BrowserMediaDeckPort`.
/// Defaults strictly to headless mode (`NotBootstrapped`) until explicit bootstrap with
/// ABI v3 instance ID + `StagingArena`, preserving byte-identical 3-target `.mbti`.

///|
pub struct BrowserWebAudioPort {
  priv mut inst_id : Int
  priv mut arena : @arena.StagingArena?
  priv mut bootstrapped : Bool
  priv mut disposed : Bool
  priv mut next_abort_id : Int
}

///|
pub fn BrowserWebAudioPort::new_headless() -> BrowserWebAudioPort {
  { inst_id: 0, arena: None, bootstrapped: false, disposed: false, next_abort_id: 0 }
}

///|
pub fn BrowserWebAudioPort::bootstrap(
  self : BrowserWebAudioPort,
  inst_id : Int,
  arena : @arena.StagingArena,
) -> Unit {
  if !self.disposed {
    self.inst_id = inst_id
    self.arena = Some(arena)
    self.bootstrapped = true
  }
}

///|
pub fn BrowserWebAudioPort::is_bootstrapped(
  self : BrowserWebAudioPort,
) -> Bool {
  self.bootstrapped && !self.disposed && self.inst_id > 0 && self.arena is Some(_)
}

///|
pub impl WebAudioPort for BrowserWebAudioPort with ensure_and_resume(
  self,
  trusted_gesture,
  on_done,
) {
  if self.disposed {
    on_done(Err(ContextDisposed))
    return
  }
  if !self.bootstrapped {
    on_done(Err(BackendUnavailable("NotBootstrapped")))
    return
  }
  if !trusted_gesture {
    on_done(Err(GestureRequired))
    return
  }
  on_done(Err(BackendUnavailable("wasm-gc audio host bridge not attached")))
}

///|
pub impl WebAudioPort for BrowserWebAudioPort with suspend(self, _ctx, on_done) {
  if !self.bootstrapped || self.disposed {
    on_done(Err(BackendUnavailable("NotBootstrapped")))
    return
  }
  on_done(Err(BackendUnavailable("wasm-gc audio host bridge not attached")))
}

///|
pub impl WebAudioPort for BrowserWebAudioPort with dispose_context(self, _ctx) {
  self.disposed = true
  self.bootstrapped = false
}

///|
pub impl WebAudioPort for BrowserWebAudioPort with current_time_sec(_self, _ctx) {
  0.0
}

///|
pub impl WebAudioPort for BrowserWebAudioPort with set_listener_orientation(
  self,
  _ctx,
  forward,
  up,
) {
  // Stage floating-origin `(0,0,0)` + forward + up into uniform arena slot (36 B) when attached
  match self.arena {
    Some(a) if self.bootstrapped && !self.disposed => {
      let base = @arena.ARENA_UNIFORM_OFFSET
      let _ = a.write_f32(base, 0.0)
      let _ = a.write_f32(base + 4, 0.0)
      let _ = a.write_f32(base + 8, 0.0)
      let _ = a.write_f32(base + 12, Float::from_double(forward.x))
      let _ = a.write_f32(base + 16, Float::from_double(forward.y))
      let _ = a.write_f32(base + 20, Float::from_double(forward.z))
      let _ = a.write_f32(base + 24, Float::from_double(up.x))
      let _ = a.write_f32(base + 28, Float::from_double(up.y))
      let _ = a.write_f32(base + 32, Float::from_double(up.z))
    }
    _ => ()
  }
}

///|
pub impl WebAudioPort for BrowserWebAudioPort with decode_audio(
  self,
  _ctx,
  _take_key,
  encoded_bytes,
  on_done,
) {
  self.next_abort_id = self.next_abort_id + 1
  let aid = self.next_abort_id
  if !self.bootstrapped || self.disposed {
    on_done(Err(BackendUnavailable("NotBootstrapped")))
    return AbortHandle::new(aid, fn() { () })
  }
  match self.arena {
    Some(a) => {
      let _ = a.write_bytes(@arena.ARENA_BULK_OFFSET, encoded_bytes)
    }
    None => ()
  }
  on_done(Err(BackendUnavailable("wasm-gc audio decode bridge not attached")))
  AbortHandle::new(aid, fn() { () })
}

///|
pub impl WebAudioPort for BrowserWebAudioPort with release_buffer(
  _self,
  _ctx,
  _buf,
) {
  ()
}

///|
pub impl WebAudioPort for BrowserWebAudioPort with start_buffer_source(
  self,
  _ctx,
  _buf,
  _gain,
  _playback_rate,
  _looping,
  _relative_pos,
  _ref_distance,
  _max_distance,
  _rolloff_factor,
  _on_ended,
) {
  if !self.bootstrapped || self.disposed {
    return Err(BackendUnavailable("NotBootstrapped"))
  }
  Err(BackendUnavailable("wasm-gc audio host bridge not attached"))
}

///|
pub impl WebAudioPort for BrowserWebAudioPort with schedule_fade_and_stop(
  self,
  _ctx,
  _voice,
  _target_gain,
  _end_time_sec,
) {
  if !self.bootstrapped || self.disposed {
    return Err(BackendUnavailable("NotBootstrapped"))
  }
  Err(BackendUnavailable("wasm-gc audio host bridge not attached"))
}

///|
pub impl WebAudioPort for BrowserWebAudioPort with set_voice_gain(
  self,
  _ctx,
  _voice,
  _gain,
  _at_time_sec,
) {
  if !self.bootstrapped || self.disposed {
    return Err(BackendUnavailable("NotBootstrapped"))
  }
  Err(BackendUnavailable("wasm-gc audio host bridge not attached"))
}

///|
pub impl WebAudioPort for BrowserWebAudioPort with stop_and_release_voice(
  _self,
  _ctx,
  _voice,
) {
  ()
}

///|
pub impl WebAudioPort for BrowserWebAudioPort with live_node_count(_self) {
  0
}

///|
pub struct BrowserMediaDeckPort {
  priv mut inst_id : Int
  priv mut arena : @arena.StagingArena?
  priv mut bootstrapped : Bool
  priv disposed : Bool
  priv mut next_abort_id : Int
}

///|
pub fn BrowserMediaDeckPort::new_headless() -> BrowserMediaDeckPort {
  { inst_id: 0, arena: None, bootstrapped: false, disposed: false, next_abort_id: 0 }
}

///|
pub fn BrowserMediaDeckPort::bootstrap(
  self : BrowserMediaDeckPort,
  inst_id : Int,
  arena : @arena.StagingArena,
) -> Unit {
  if !self.disposed {
    self.inst_id = inst_id
    self.arena = Some(arena)
    self.bootstrapped = true
  }
}

///|
pub fn BrowserMediaDeckPort::is_bootstrapped(
  self : BrowserMediaDeckPort,
) -> Bool {
  self.bootstrapped && !self.disposed && self.inst_id > 0 && self.arena is Some(_)
}

///|
pub impl MediaDeckPort for BrowserMediaDeckPort with create_deck(
  self,
  _ctx,
  _slot,
) {
  if !self.bootstrapped || self.disposed {
    return Err(BackendUnavailable("NotBootstrapped"))
  }
  Err(BackendUnavailable("wasm-gc media deck bridge not attached"))
}

///|
pub impl MediaDeckPort for BrowserMediaDeckPort with load_and_play(
  self,
  _deck,
  _track_id,
  _url,
  _looping,
  _initial_gain,
  on_ready,
) {
  self.next_abort_id = self.next_abort_id + 1
  let aid = self.next_abort_id
  if !self.bootstrapped || self.disposed {
    on_ready(Err(BackendUnavailable("NotBootstrapped")))
    return AbortHandle::new(aid, fn() { () })
  }
  on_ready(Err(BackendUnavailable("wasm-gc media deck bridge not attached")))
  AbortHandle::new(aid, fn() { () })
}

///|
pub impl MediaDeckPort for BrowserMediaDeckPort with set_deck_gain(
  self,
  _deck,
  _gain,
  _at_time_sec,
) {
  if !self.bootstrapped || self.disposed {
    return Err(BackendUnavailable("NotBootstrapped"))
  }
  Err(BackendUnavailable("wasm-gc media deck bridge not attached"))
}

///|
pub impl MediaDeckPort for BrowserMediaDeckPort with stop_deck(_self, _deck) {
  ()
}

///|
pub impl MediaDeckPort for BrowserMediaDeckPort with dispose_deck(_self, _deck) {
  ()
}
