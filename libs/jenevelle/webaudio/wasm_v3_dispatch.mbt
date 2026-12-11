///|
/// Shared target-independent ABI v3 bridge dispatcher for `WasmAudioV3Bridge`
/// and `WasmMediaV3Bridge` over `@arena.StagingArena`.
/// Used directly by `webaudio_wasm_gc.mbt` and `webaudio_other.mbt`, and by
/// `webaudio_js.mbt` when an explicit ABI v3 bridge is attached.

///|
fn encode_ascii_utf8(s : String) -> Bytes {
  let out : Array[Byte] = []
  for i = 0; i < s.length(); i = i + 1 {
    let cu = s[i].to_int()
    if cu < 0x80 {
      out.push(cu.to_byte())
    } else if cu < 0x800 {
      out.push((0xC0 | (cu >> 6)).to_byte())
      out.push((0x80 | (cu & 0x3F)).to_byte())
    } else {
      out.push((0xE0 | (cu >> 12)).to_byte())
      out.push((0x80 | ((cu >> 6) & 0x3F)).to_byte())
      out.push((0x80 | (cu & 0x3F)).to_byte())
    }
  }
  Bytes::from_array(out)
}

///|
priv struct V3VoiceBinding {
  src_h : Int
  gain_h : Int
  pan_h : Int
}

///|
priv struct V3AudioBridgeState {
  mut inst_id : Int
  mut arena : @arena.StagingArena?
  mut bridge : WasmAudioV3Bridge?
  mut bootstrapped : Bool
  mut disposed : Bool
  mut ctx_id : Int
  mut ctx_gen : Int
  mut next_abort_id : Int
  voices : Map[Int, V3VoiceBinding]
}

///|
fn V3AudioBridgeState::new() -> V3AudioBridgeState {
  {
    inst_id: 0,
    arena: None,
    bridge: None,
    bootstrapped: false,
    disposed: false,
    ctx_id: 0,
    ctx_gen: 0,
    next_abort_id: 0,
    voices: Map([]),
  }
}

///|
fn V3AudioBridgeState::bootstrap(
  self : V3AudioBridgeState,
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
fn V3AudioBridgeState::attach(
  self : V3AudioBridgeState,
  bridge : WasmAudioV3Bridge,
) -> Unit {
  if !self.disposed {
    self.bridge = Some(bridge)
  }
}

///|
fn V3AudioBridgeState::has_bridge(self : V3AudioBridgeState) -> Bool {
  self.bridge is Some(_)
}

///|
fn V3AudioBridgeState::is_bootstrapped(self : V3AudioBridgeState) -> Bool {
  self.bootstrapped && !self.disposed && self.inst_id > 0 && self.arena is Some(_)
}

///|
fn V3AudioBridgeState::ensure_and_resume(
  self : V3AudioBridgeState,
  trusted_gesture : Bool,
  on_done : (Result[(ContextHandle, AudioContextPhase), AudioError]) -> Unit,
) -> Unit {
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
  let br = match self.bridge {
    Some(b) => b
    None => {
      on_done(Err(BackendUnavailable("v3 audio host bridge not attached")))
      return
    }
  }
  if self.ctx_id == 0 {
    let cid = (br.audio_ctx_create)(self.inst_id)
    if cid <= 0 {
      on_done(Err(BackendUnavailable("audio_ctx_create failed")))
      return
    }
    self.ctx_id = cid
    self.ctx_gen = self.ctx_gen + 1
  }
  let handle : ContextHandle = { id: self.ctx_id, gen: self.ctx_gen }
  let _ = (br.audio_ctx_resume)(
    self.inst_id,
    self.ctx_id,
    fn(_) {
      let st = (br.audio_ctx_state)(self.inst_id, self.ctx_id)
      let ph = if st == 1 { Running } else { Suspended }
      on_done(Ok((handle, ph)))
    },
    fn(_) { on_done(Err(GestureRequired)) },
  )
}

///|
fn V3AudioBridgeState::suspend(
  self : V3AudioBridgeState,
  ctx : ContextHandle,
  on_done : (Result[AudioContextPhase, AudioError]) -> Unit,
) -> Unit {
  if !self.bootstrapped || self.disposed || ctx.id != self.ctx_id {
    on_done(Err(BackendUnavailable("NotBootstrapped")))
    return
  }
  match self.bridge {
    Some(br) => {
      let _ = (br.audio_ctx_suspend)(
        self.inst_id,
        ctx.id,
        fn(_) { on_done(Ok(Suspended)) },
        fn(_) { on_done(Err(InvalidHandle)) },
      )
    }
    None => on_done(Err(BackendUnavailable("v3 audio host bridge not attached")))
  }
}

///|
fn V3AudioBridgeState::dispose_context(
  self : V3AudioBridgeState,
  ctx : ContextHandle,
) -> Unit {
  match self.bridge {
    Some(br) if ctx.id > 0 && ctx.id == self.ctx_id => {
      for _, vb in self.voices {
        (br.audio_node_disconnect)(self.inst_id, vb.src_h)
        (br.audio_node_disconnect)(self.inst_id, vb.gain_h)
        if vb.pan_h > 0 {
          (br.audio_node_disconnect)(self.inst_id, vb.pan_h)
          (br.handle_release)(self.inst_id, vb.pan_h)
        }
        (br.handle_release)(self.inst_id, vb.src_h)
        (br.handle_release)(self.inst_id, vb.gain_h)
      }
      self.voices.clear()
      (br.audio_ctx_close)(self.inst_id, ctx.id)
      self.ctx_id = 0
    }
    _ => ()
  }
  self.disposed = true
  self.bootstrapped = false
}

///|
fn V3AudioBridgeState::current_time_sec(
  self : V3AudioBridgeState,
  ctx : ContextHandle,
) -> Double {
  match self.bridge {
    Some(br) if self.bootstrapped && !self.disposed && ctx.id == self.ctx_id =>
      (br.audio_ctx_current_time)(self.inst_id, ctx.id)
    _ => 0.0
  }
}

///|
fn V3AudioBridgeState::context_state_name(
  self : V3AudioBridgeState,
  ctx : ContextHandle,
) -> String {
  match self.bridge {
    Some(br) if self.bootstrapped && !self.disposed && ctx.id == self.ctx_id =>
      match (br.audio_ctx_state)(self.inst_id, ctx.id) {
        1 => "running"
        2 => "suspended"
        3 => "closed"
        _ => "uninitialized"
      }
    _ => if self.disposed { "closed" } else { "uninitialized" }
  }
}

///|
fn V3AudioBridgeState::fetch_text(
  self : V3AudioBridgeState,
  _url : String,
  _timeout_ms : Int,
  on_done : (Result[String, AudioError]) -> Unit,
) -> AbortHandle {
  self.next_abort_id = self.next_abort_id + 1
  on_done(Err(BackendUnavailable("v3 fetch_text bridge unavailable")))
  AbortHandle::new(self.next_abort_id, fn() { () })
}

///|
fn V3AudioBridgeState::set_listener_orientation(
  self : V3AudioBridgeState,
  ctx : ContextHandle,
  forward : Vec3d,
  up : Vec3d,
) -> Unit {
  // Stage floating-origin `(0,0,0)` + forward + up into uniform arena slot (36 B)
  match (self.arena, self.bridge) {
    (Some(a), Some(br)) if self.bootstrapped &&
      !self.disposed &&
      ctx.id == self.ctx_id => {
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
      let _ = (br.audio_listener_set_pose_arena)(
        self.inst_id,
        ctx.id,
        a.base_offset() + base,
      )
    }
    _ => ()
  }
}

///|
fn V3AudioBridgeState::decode_audio(
  self : V3AudioBridgeState,
  ctx : ContextHandle,
  encoded_bytes : Bytes,
  on_done : (Result[BufferHandle, AudioError]) -> Unit,
) -> AbortHandle {
  self.next_abort_id = self.next_abort_id + 1
  let aid = self.next_abort_id
  if !self.bootstrapped || self.disposed || ctx.id != self.ctx_id {
    on_done(Err(BackendUnavailable("NotBootstrapped")))
    return AbortHandle::new(aid, fn() { () })
  }
  match (self.arena, self.bridge) {
    (Some(a), Some(br)) =>
      match a.write_bytes(@arena.ARENA_BULK_OFFSET, encoded_bytes) {
        Err(_) => {
          on_done(Err(DecodeFailed("arena write failed")))
          AbortHandle::new(aid, fn() { () })
        }
        Ok(n) => {
          let cancelled = Ref(false)
          let _ = (br.audio_ctx_decode_arena)(
            self.inst_id,
            ctx.id,
            a.base_offset() + @arena.ARENA_BULK_OFFSET,
            n,
            fn(bh) {
              if cancelled.val {
                (br.handle_release)(self.inst_id, bh)
              } else {
                on_done(Ok({ id: bh, gen: ctx.gen, byte_len: n * 4 }))
              }
            },
            fn(_) {
              if !cancelled.val {
                on_done(Err(DecodeFailed("audio_ctx_decode_arena failed")))
              }
            },
          )
          AbortHandle::new(aid, fn() { cancelled.val = true })
        }
      }
    _ => {
      on_done(Err(BackendUnavailable("v3 audio decode bridge not attached")))
      AbortHandle::new(aid, fn() { () })
    }
  }
}

///|
fn V3AudioBridgeState::fetch_and_decode_audio(
  self : V3AudioBridgeState,
  ctx : ContextHandle,
  url : String,
  on_done : (Result[BufferHandle, AudioError]) -> Unit,
) -> AbortHandle {
  self.next_abort_id = self.next_abort_id + 1
  let aid = self.next_abort_id
  if !self.bootstrapped || self.disposed || ctx.id != self.ctx_id {
    on_done(Err(BackendUnavailable("NotBootstrapped")))
    return AbortHandle::new(aid, fn() { () })
  }
  match (self.arena, self.bridge) {
    (Some(a), Some(br)) => {
      let utf8 = encode_ascii_utf8(url)
      match a.write_bytes(@arena.ARENA_BULK_OFFSET, utf8) {
        Err(_) => {
          on_done(Err(DecodeFailed("arena url write failed")))
          AbortHandle::new(aid, fn() { () })
        }
        Ok(n) => {
          let cancelled = Ref(false)
          let _ = (br.audio_fetch_decode_arena)(
            self.inst_id,
            ctx.id,
            a.base_offset() + @arena.ARENA_BULK_OFFSET,
            n,
            fn(bh) {
              if cancelled.val {
                (br.handle_release)(self.inst_id, bh)
              } else {
                on_done(Ok({ id: bh, gen: ctx.gen, byte_len: 16384 }))
              }
            },
            fn(_) {
              if !cancelled.val {
                on_done(Err(DecodeFailed("audio_fetch_decode_arena failed")))
              }
            },
          )
          AbortHandle::new(aid, fn() { cancelled.val = true })
        }
      }
    }
    _ => {
      on_done(Err(BackendUnavailable("v3 audio fetch bridge not attached")))
      AbortHandle::new(aid, fn() { () })
    }
  }
}

///|
fn V3AudioBridgeState::release_buffer(
  self : V3AudioBridgeState,
  buf : BufferHandle,
) -> Unit {
  match self.bridge {
    Some(br) if self.bootstrapped && buf.id > 0 =>
      (br.handle_release)(self.inst_id, buf.id)
    _ => ()
  }
}

///|
fn V3AudioBridgeState::start_buffer_source(
  self : V3AudioBridgeState,
  ctx : ContextHandle,
  buf : BufferHandle,
  gain : Double,
  playback_rate : Double,
  looping : Bool,
  relative_pos : Vec3d?,
  on_ended : (VoiceNodeHandle) -> Unit,
) -> Result[VoiceNodeHandle, AudioError] {
  if !self.bootstrapped || self.disposed || ctx.id != self.ctx_id {
    return Err(BackendUnavailable("NotBootstrapped"))
  }
  let br = match self.bridge {
    Some(b) => b
    None => return Err(BackendUnavailable("v3 audio host bridge not attached"))
  }
  let src_h = (br.audio_create_buffer_source)(self.inst_id, ctx.id)
  let gain_h = (br.audio_create_gain)(self.inst_id, ctx.id)
  if src_h <= 0 || gain_h <= 0 {
    return Err(BackendUnavailable("audio node creation failed"))
  }
  let now = (br.audio_ctx_current_time)(self.inst_id, ctx.id)
  let _ = (br.audio_source_set_buffer)(self.inst_id, src_h, buf.id)
  let _ = (br.audio_source_set_loop)(
    self.inst_id,
    src_h,
    if looping { 1 } else { 0 },
  )
  // Param IDs: 0 = gain, 1 = playbackRate, 2/3/4 = positionX/Y/Z
  let _ = (br.audio_param_set_value_at_time)(
    self.inst_id,
    src_h,
    1,
    playback_rate,
    now,
  )
  let _ = (br.audio_param_set_value_at_time)(
    self.inst_id,
    gain_h,
    0,
    gain,
    now,
  )
  let pan_h = match relative_pos {
    Some(rp) => {
      let ph = (br.audio_create_panner)(self.inst_id, ctx.id)
      if ph > 0 {
        let _ = (br.audio_param_set_value_at_time)(
          self.inst_id,
          ph,
          2,
          rp.x,
          now,
        )
        let _ = (br.audio_param_set_value_at_time)(
          self.inst_id,
          ph,
          3,
          rp.y,
          now,
        )
        let _ = (br.audio_param_set_value_at_time)(
          self.inst_id,
          ph,
          4,
          rp.z,
          now,
        )
        let _ = (br.audio_node_connect)(self.inst_id, src_h, ph)
        let _ = (br.audio_node_connect)(self.inst_id, ph, gain_h)
        ph
      } else {
        let _ = (br.audio_node_connect)(self.inst_id, src_h, gain_h)
        0
      }
    }
    None => {
      let _ = (br.audio_node_connect)(self.inst_id, src_h, gain_h)
      0
    }
  }
  let _ = (br.audio_node_connect)(self.inst_id, gain_h, ctx.id)
  self.voices[src_h] = { src_h, gain_h, pan_h }
  let vh : VoiceNodeHandle = { id: src_h, gen: ctx.gen }
  let _ = (br.audio_source_on_ended)(self.inst_id, src_h, fn() {
    match self.voices.get(src_h) {
      Some(vb) => {
        self.voices.remove(src_h)
        (br.audio_node_disconnect)(self.inst_id, vb.src_h)
        (br.audio_node_disconnect)(self.inst_id, vb.gain_h)
        if vb.pan_h > 0 {
          (br.audio_node_disconnect)(self.inst_id, vb.pan_h)
          (br.handle_release)(self.inst_id, vb.pan_h)
        }
        (br.handle_release)(self.inst_id, vb.src_h)
        (br.handle_release)(self.inst_id, vb.gain_h)
        on_ended(vh)
      }
      None => ()
    }
  })
  let _ = (br.audio_source_start)(self.inst_id, src_h, now)
  Ok(vh)
}

///|
fn V3AudioBridgeState::schedule_fade_and_stop(
  self : V3AudioBridgeState,
  ctx : ContextHandle,
  voice : VoiceNodeHandle,
  target_gain : Double,
  end_time_sec : Double,
) -> Result[Unit, AudioError] {
  if !self.bootstrapped || self.disposed || ctx.id != self.ctx_id {
    return Err(BackendUnavailable("NotBootstrapped"))
  }
  match (self.bridge, self.voices.get(voice.id)) {
    (Some(br), Some(vb)) => {
      let now = (br.audio_ctx_current_time)(self.inst_id, ctx.id)
      let _ = (br.audio_param_cancel_scheduled)(self.inst_id, vb.gain_h, 0, now)
      let _ = (br.audio_param_linear_ramp)(
        self.inst_id,
        vb.gain_h,
        0,
        target_gain,
        end_time_sec,
      )
      let _ = (br.audio_source_stop)(self.inst_id, vb.src_h, end_time_sec)
      Ok(())
    }
    (None, _) => Err(BackendUnavailable("v3 audio host bridge not attached"))
    (_, None) => Err(InvalidHandle)
  }
}

///|
fn V3AudioBridgeState::set_voice_gain(
  self : V3AudioBridgeState,
  ctx : ContextHandle,
  voice : VoiceNodeHandle,
  gain : Double,
  at_time_sec : Double,
) -> Result[Unit, AudioError] {
  if !self.bootstrapped || self.disposed || ctx.id != self.ctx_id {
    return Err(BackendUnavailable("NotBootstrapped"))
  }
  match (self.bridge, self.voices.get(voice.id)) {
    (Some(br), Some(vb)) => {
      let _ = (br.audio_param_set_value_at_time)(
        self.inst_id,
        vb.gain_h,
        0,
        gain,
        at_time_sec,
      )
      Ok(())
    }
    (None, _) => Err(BackendUnavailable("v3 audio host bridge not attached"))
    (_, None) => Err(InvalidHandle)
  }
}

///|
fn V3AudioBridgeState::stop_and_release_voice(
  self : V3AudioBridgeState,
  ctx : ContextHandle,
  voice : VoiceNodeHandle,
) -> Unit {
  match (self.bridge, self.voices.get(voice.id)) {
    (Some(br), Some(vb)) => {
      self.voices.remove(voice.id)
      let now = (br.audio_ctx_current_time)(self.inst_id, ctx.id)
      let _ = (br.audio_source_stop)(self.inst_id, vb.src_h, now)
      (br.audio_node_disconnect)(self.inst_id, vb.src_h)
      (br.audio_node_disconnect)(self.inst_id, vb.gain_h)
      if vb.pan_h > 0 {
        (br.audio_node_disconnect)(self.inst_id, vb.pan_h)
        (br.handle_release)(self.inst_id, vb.pan_h)
      }
      (br.handle_release)(self.inst_id, vb.src_h)
      (br.handle_release)(self.inst_id, vb.gain_h)
    }
    _ => ()
  }
}

///|
fn V3AudioBridgeState::live_node_count(self : V3AudioBridgeState) -> Int {
  self.voices.length()
}

///|
priv struct V3MediaBridgeState {
  mut inst_id : Int
  mut arena : @arena.StagingArena?
  mut bridge : WasmMediaV3Bridge?
  mut bootstrapped : Bool
  disposed : Bool
  mut next_abort_id : Int
  playing_decks : Map[Int, Bool]
}

///|
fn V3MediaBridgeState::new() -> V3MediaBridgeState {
  {
    inst_id: 0,
    arena: None,
    bridge: None,
    bootstrapped: false,
    disposed: false,
    next_abort_id: 0,
    playing_decks: Map([]),
  }
}

///|
fn V3MediaBridgeState::bootstrap(
  self : V3MediaBridgeState,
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
fn V3MediaBridgeState::attach(
  self : V3MediaBridgeState,
  bridge : WasmMediaV3Bridge,
) -> Unit {
  if !self.disposed {
    self.bridge = Some(bridge)
  }
}

///|
fn V3MediaBridgeState::has_bridge(self : V3MediaBridgeState) -> Bool {
  self.bridge is Some(_)
}

///|
fn V3MediaBridgeState::is_bootstrapped(self : V3MediaBridgeState) -> Bool {
  self.bootstrapped && !self.disposed && self.inst_id > 0 && self.arena is Some(_)
}

///|
fn V3MediaBridgeState::create_deck(
  self : V3MediaBridgeState,
  ctx : ContextHandle,
) -> Result[MediaDeckHandle, AudioError] {
  if !self.bootstrapped || self.disposed {
    return Err(BackendUnavailable("NotBootstrapped"))
  }
  match self.bridge {
    Some(br) => {
      let mh = (br.media_audio_create)(self.inst_id)
      if mh <= 0 {
        Err(MediaDeckError("media_audio_create failed"))
      } else {
        Ok({ id: mh, gen: ctx.gen })
      }
    }
    None => Err(BackendUnavailable("v3 media deck bridge not attached"))
  }
}

///|
fn V3MediaBridgeState::load_and_play(
  self : V3MediaBridgeState,
  deck : MediaDeckHandle,
  url : String,
  looping : Bool,
  initial_gain : Double,
  on_ready : (Result[Unit, AudioError]) -> Unit,
) -> AbortHandle {
  self.next_abort_id = self.next_abort_id + 1
  let aid = self.next_abort_id
  if !self.bootstrapped || self.disposed {
    on_ready(Err(BackendUnavailable("NotBootstrapped")))
    return AbortHandle::new(aid, fn() { () })
  }
  match (self.arena, self.bridge) {
    (Some(a), Some(br)) => {
      let utf8 = encode_ascii_utf8(url)
      match a.write_bytes(@arena.ARENA_BULK_OFFSET, utf8) {
        Err(_) => {
          on_ready(Err(MediaDeckError("arena url write failed")))
          AbortHandle::new(aid, fn() { () })
        }
        Ok(n) => {
          let rc = (br.media_audio_set_src_arena)(
            self.inst_id,
            deck.id,
            a.base_offset() + @arena.ARENA_BULK_OFFSET,
            n,
          )
          if rc < 0 {
            on_ready(Err(MediaDeckError("media_audio_set_src_arena rejected url")))
            return AbortHandle::new(aid, fn() { () })
          }
          let _ = (br.media_audio_set_loop)(
            self.inst_id,
            deck.id,
            if looping { 1 } else { 0 },
          )
          let _ = (br.media_audio_set_volume)(
            self.inst_id,
            deck.id,
            initial_gain,
          )
          let cancelled = Ref(false)
          let _ = (br.media_audio_play)(
            self.inst_id,
            deck.id,
            fn(_) {
              if cancelled.val {
                (br.media_audio_pause)(self.inst_id, deck.id)
                self.playing_decks[deck.id] = false
              } else {
                self.playing_decks[deck.id] = true
                on_ready(Ok(()))
              }
            },
            fn(_) {
              self.playing_decks[deck.id] = false
              if !cancelled.val {
                on_ready(Err(MediaDeckError("media_audio_play failed")))
              }
            },
          )
          AbortHandle::new(aid, fn() {
            cancelled.val = true
            self.playing_decks[deck.id] = false
            (br.media_audio_pause)(self.inst_id, deck.id)
          })
        }
      }
    }
    _ => {
      on_ready(Err(BackendUnavailable("v3 media deck bridge not attached")))
      AbortHandle::new(aid, fn() { () })
    }
  }
}

///|
fn V3MediaBridgeState::set_deck_gain(
  self : V3MediaBridgeState,
  deck : MediaDeckHandle,
  gain : Double,
) -> Result[Unit, AudioError] {
  if !self.bootstrapped || self.disposed {
    return Err(BackendUnavailable("NotBootstrapped"))
  }
  match self.bridge {
    Some(br) =>
      if (br.media_audio_set_volume)(self.inst_id, deck.id, gain) >= 0 {
        Ok(())
      } else {
        Err(InvalidHandle)
      }
    None => Err(BackendUnavailable("v3 media deck bridge not attached"))
  }
}

///|
fn V3MediaBridgeState::stop_deck(
  self : V3MediaBridgeState,
  deck : MediaDeckHandle,
) -> Unit {
  self.playing_decks[deck.id] = false
  match self.bridge {
    Some(br) if self.bootstrapped && deck.id > 0 =>
      (br.media_audio_pause)(self.inst_id, deck.id)
    _ => ()
  }
}

///|
fn V3MediaBridgeState::dispose_deck(
  self : V3MediaBridgeState,
  deck : MediaDeckHandle,
) -> Unit {
  self.playing_decks.remove(deck.id)
  match self.bridge {
    Some(br) if self.bootstrapped && deck.id > 0 => {
      (br.media_audio_pause)(self.inst_id, deck.id)
      (br.handle_release)(self.inst_id, deck.id)
    }
    _ => ()
  }
}

///|
fn V3MediaBridgeState::deck_is_playing(
  self : V3MediaBridgeState,
  deck : MediaDeckHandle,
) -> Bool {
  match self.playing_decks.get(deck.id) {
    Some(true) => self.bootstrapped && !self.disposed
    _ => false
  }
}

///|
fn V3MediaBridgeState::deck_current_time(
  self : V3MediaBridgeState,
  deck : MediaDeckHandle,
) -> Double {
  match self.bridge {
    Some(br) if self.bootstrapped && !self.disposed && deck.id > 0 =>
      (br.media_audio_current_time)(self.inst_id, deck.id)
    _ => 0.0
  }
}

///|
fn V3MediaBridgeState::live_deck_voices(self : V3MediaBridgeState) -> Int {
  let mut n = 0
  for _, playing in self.playing_decks {
    if playing {
      n = n + 1
    }
  }
  n
}
