///|
/// Pure-MoonBit Jenevelle v3 Web Audio Mixer & Streaming OST Crossfade Director.
/// Implements `SWB3-022` through `SWB3-032` and `SWB3-078` with zero hand-written JS.

///|
fn clamp_d(v : Double, lo : Double, hi : Double) -> Double {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
fn is_hex_sha256(s : String) -> Bool {
  if s.length() != 64 {
    return false
  }
  for i = 0; i < 64; i = i + 1 {
    let c = s[i].to_int()
    let ok = (c >= 48 && c <= 57) ||
      (c >= 97 && c <= 102) ||
      (c >= 65 && c <= 70)
    if !ok {
      return false
    }
  }
  true
}

///|
/// Validates a v3 sound bank manifest (`SWB3-023`): exact cue & take counts,
/// unique cue/take/path IDs, 64-hex SHA-256 digests, non-zero byte sizes, and
/// finite positive spatial/sample metadata.
pub fn validate_sound_bank_manifest(
  manifest : SoundBankManifest,
) -> Result[Unit, AudioError] {
  if manifest.cues.length() != manifest.expected_cue_count {
    return Err(
      InvalidManifest(
        "cue count mismatch: got " +
        manifest.cues.length().to_string() +
        ", expected " +
        manifest.expected_cue_count.to_string(),
      ),
    )
  }
  let seen_cues : Map[String, Bool] = Map([])
  let seen_takes : Map[String, Bool] = Map([])
  let seen_paths : Map[String, Bool] = Map([])
  let mut total_takes = 0
  for cue in manifest.cues {
    if cue.cue_id.length() == 0 {
      return Err(InvalidManifest("empty cue_id"))
    }
    if seen_cues.contains(cue.cue_id) {
      return Err(InvalidManifest("duplicate cue_id: " + cue.cue_id))
    }
    seen_cues[cue.cue_id] = true
    if cue.max_voices < 1 {
      return Err(InvalidManifest("max_voices < 1 on cue: " + cue.cue_id))
    }
    if cue.ref_distance <= 0.0 || cue.max_distance <= cue.ref_distance {
      return Err(InvalidManifest("invalid spatial bounds on cue: " + cue.cue_id))
    }
    if cue.takes.length() == 0 {
      return Err(InvalidManifest("cue has zero takes: " + cue.cue_id))
    }
    for take in cue.takes {
      if take.take_id.length() == 0 || take.path.length() == 0 {
        return Err(InvalidManifest("empty take_id or path on cue: " + cue.cue_id))
      }
      if seen_takes.contains(take.take_id) {
        return Err(InvalidManifest("duplicate take_id: " + take.take_id))
      }
      if seen_paths.contains(take.path) {
        return Err(InvalidManifest("duplicate take path: " + take.path))
      }
      if !is_hex_sha256(take.sha256) {
        return Err(InvalidManifest("invalid sha256 on take: " + take.take_id))
      }
      if take.bytes <= 0 || take.sample_rate_hz <= 0 || take.channels < 1 {
        return Err(InvalidManifest("invalid audio metadata on take: " + take.take_id))
      }
      seen_takes[take.take_id] = true
      seen_paths[take.path] = true
      total_takes = total_takes + 1
    }
  }
  if total_takes != manifest.expected_take_count {
    return Err(
      InvalidManifest(
        "take count mismatch: got " +
        total_takes.to_string() +
        ", expected " +
        manifest.expected_take_count.to_string(),
      ),
    )
  }
  Ok(())
}

///|
/// Computes listener-relative 64-bit floating-origin spatial coordinates and
/// inverse-rolloff + zero-taper attenuation (`SWB3-029`).
/// Works cleanly past 1,000 blocks (including `x = 2147483656.0` with a source 5 blocks away).
pub fn compute_spatial_sample(
  listener : ListenerPose,
  source_pos : Vec3d,
  ref_distance : Double,
  max_distance : Double,
  rolloff_factor : Double,
) -> SpatialSample {
  let dx = source_pos.x - listener.pos.x
  let dy = source_pos.y - listener.pos.y
  let dz = source_pos.z - listener.pos.z
  let rel : Vec3d = { x: dx, y: dy, z: dz }
  let dist = (dx * dx + dy * dy + dz * dz).sqrt()
  if max_distance <= 0.0 || dist >= max_distance {
    return {
      relative_pos: rel,
      distance: dist,
      attenuation_gain: 0.0,
      audible: false,
    }
  }
  if dist <= ref_distance {
    return {
      relative_pos: rel,
      distance: dist,
      attenuation_gain: 1.0,
      audible: true,
    }
  }
  let rf = if rolloff_factor > 0.0 { rolloff_factor } else { 1.0 }
  let inv = ref_distance / (ref_distance + rf * (dist - ref_distance))
  let taper_start = if max_distance * 0.75 > ref_distance {
    max_distance * 0.75
  } else {
    ref_distance
  }
  let taper = if dist <= taper_start {
    1.0
  } else {
    clamp_d(
      (max_distance - dist) / (max_distance - taper_start),
      0.0,
      1.0,
    )
  }
  let gain = clamp_d(inv * taper, 0.0, 1.0)
  {
    relative_pos: rel,
    distance: dist,
    attenuation_gain: gain,
    audible: gain > 0.0,
  }
}

///|
/// Routes SeluneCraft combat gameplay events to canonical audio cues (`SWB3-031`).
/// Outgoing player melee damage emits `combat_swing` + `fx.combat.contact` and
/// NEVER routes to `act.player.hurt`.
pub fn route_gameplay_combat_cues(event : GameplayCombatEvent) -> Array[String] {
  match event {
    PlayerMeleeHit => ["combat_swing", "fx.combat.contact"]
    PlayerMeleeAirSwing => ["combat_swing"]
    PlayerMeleeGlance => ["fx.combat.glance"]
    PlayerIncomingDamage => ["act.player.hurt"]
  }
}

///|
/// Computes equal-power crossfade gains `(outgoing_gain, incoming_gain)` over
/// progress `u in [0.0, 1.0]` (`SWB3-078`), preserving `out^2 + in^2 == 1.0`.
pub fn equal_power_crossfade_gains(progress : Double) -> (Double, Double) {
  let u = clamp_d(progress, 0.0, 1.0)
  let angle = u * (@math.PI * 0.5)
  (@math.cos(angle), @math.sin(angle))
}

///|
/// Default category soft voice limits matching SeluneCraft v3 taxonomy.
pub fn category_voice_limit(category : String) -> Int {
  match category {
    "ui" => 2
    "stinger" => 1
    "footstep" => 2
    "mining" => 2
    "building" => 2
    "crafting" => 2
    "item" => 2
    "survival" => 2
    "combat" => 3
    "world" => 3
    "ambience" => 4
    "vfx" => 3
    "creature" => 4
    _ => 3
  }
}

///|
priv struct ActiveVoiceRecord {
  handle : VoiceNodeHandle
  voice_seq : Int
  cue_id : String
  category : String
  priority : Int
  started_at_ms : Double
  base_gain : Double
  mut settled : Bool
}

///|
priv struct AmbientBedRecord {
  handle : VoiceNodeHandle
  mut base_gain : Double
  mut settled : Bool
}

///|
priv struct CachedTakeBuffer {
  handle : BufferHandle
  mut last_used_seq : Int
}

///|
/// Deterministic pure-MoonBit Web Audio Mixer built on `WebAudioPort`.
pub struct WebAudioMixer[P] {
  priv port : P
  priv mut ctx : ContextHandle?
  priv mut phase : AudioContextPhase
  priv mut context_count : Int
  priv mut world_epoch : Int
  priv mut listener : ListenerPose
  priv mut voice_seq : Int
  priv mut use_seq : Int
  priv decode_cache_max_bytes : Int
  priv mut cached_pcm_bytes : Int
  priv cues : Map[String, CueSpec]
  priv replaces_v2 : Map[String, String]
  priv decoded_buffers : Map[String, CachedTakeBuffer]
  priv in_flight_decodes : Map[String, AbortHandle]
  priv rr_cursor : Map[String, Int]
  priv last_take_idx : Map[String, Int]
  priv cooldown_by_emitter : Map[String, Double]
  priv active_voices : Array[ActiveVoiceRecord]
  priv retiring_voices : Array[ActiveVoiceRecord]
  priv ambient_beds : Map[String, AmbientBedRecord]
  priv pending_ambient_decodes : Array[(Int, AbortHandle)]
  priv mut live_sfx_volume : Double
  priv mut live_ambient_volume : Double
  priv mut admitted_count : Int
  priv mut choked_count : Int
  priv mut stale_callbacks_ignored : Int
  priv mut duplicate_end_callbacks_ignored : Int
}

///|
pub fn[P] WebAudioMixer::new(
  port : P,
  decode_cache_max_bytes~ : Int = DEFAULT_DECODE_CACHE_MAX_BYTES,
) -> WebAudioMixer[P] {
  {
    port,
    ctx: None,
    phase: Uninitialized,
    context_count: 0,
    world_epoch: 1,
    listener: ListenerPose::default(),
    voice_seq: 0,
    use_seq: 0,
    decode_cache_max_bytes,
    cached_pcm_bytes: 0,
    cues: Map([]),
    replaces_v2: Map([]),
    decoded_buffers: Map([]),
    in_flight_decodes: Map([]),
    rr_cursor: Map([]),
    last_take_idx: Map([]),
    cooldown_by_emitter: Map([]),
    active_voices: [],
    retiring_voices: [],
    ambient_beds: Map([]),
    pending_ambient_decodes: [],
    live_sfx_volume: 1.0,
    live_ambient_volume: 1.0,
    admitted_count: 0,
    choked_count: 0,
    stale_callbacks_ignored: 0,
    duplicate_end_callbacks_ignored: 0,
  }
}

///|
pub fn[P] WebAudioMixer::phase(self : WebAudioMixer[P]) -> AudioContextPhase {
  self.phase
}

///|
pub fn[P] WebAudioMixer::context_handle(
  self : WebAudioMixer[P],
) -> ContextHandle? {
  self.ctx
}

///|
pub fn[P] WebAudioMixer::world_epoch(self : WebAudioMixer[P]) -> Int {
  self.world_epoch
}

///|
pub fn[P : WebAudioPort] WebAudioMixer::current_time_sec(
  self : WebAudioMixer[P],
) -> Double {
  match self.ctx {
    Some(ctx) => self.port.current_time_sec(ctx)
    None => 0.0
  }
}

///|
pub fn[P : WebAudioPort] WebAudioMixer::context_state_name(
  self : WebAudioMixer[P],
) -> String {
  match self.ctx {
    Some(ctx) => self.port.context_state_name(ctx)
    None => if self.phase == Disposed || self.phase == Closed { "closed" } else { "uninitialized" }
  }
}

///|
pub fn[P : WebAudioPort] WebAudioMixer::fetch_text(
  self : WebAudioMixer[P],
  url : String,
  timeout_ms : Int,
  on_done : (Result[String, AudioError]) -> Unit,
) -> AbortHandle {
  self.port.fetch_text(url, timeout_ms, on_done)
}

///|
pub fn[P] WebAudioMixer::live_sfx_volume(self : WebAudioMixer[P]) -> Double {
  self.live_sfx_volume
}

///|
pub fn[P] WebAudioMixer::live_ambient_volume(
  self : WebAudioMixer[P],
) -> Double {
  self.live_ambient_volume
}

///|
/// Immediately pushes live SFX gain scaling (including mute = 0.0) to all active
/// one-shot voices (`Claude P2-24`) and stores the scale for newly spawned voices.
pub fn[P : WebAudioPort] WebAudioMixer::set_live_sfx_volume(
  self : WebAudioMixer[P],
  volume : Double,
) -> Unit {
  let v_scale = clamp_d(volume, 0.0, 1.0)
  self.live_sfx_volume = v_scale
  let ctx = match self.ctx {
    Some(c) if self.phase == Running => c
    _ => return
  }
  let now_sec = self.port.current_time_sec(ctx)
  for v in self.active_voices {
    if !v.settled {
      let scaled = clamp_d(v.base_gain * v_scale, 0.0, MAX_RUNTIME_TRIM)
      let _ = self.port.set_voice_gain(ctx, v.handle, scaled, now_sec)
    }
  }
}

///|
pub fn[P] WebAudioMixer::has_ambient_bed(
  self : WebAudioMixer[P],
  bed_slot : String,
) -> Bool {
  match self.ambient_beds.get(bed_slot) {
    Some(bed) => !bed.settled
    None => false
  }
}

///|
/// Updates the base gain of one running ambient bed and immediately pushes the
/// scaled level (`base_gain * live_ambient_volume`) to its host GainNode.
pub fn[P : WebAudioPort] WebAudioMixer::set_ambient_bed_gain(
  self : WebAudioMixer[P],
  bed_slot : String,
  base_gain : Double,
) -> Bool {
  let clamped = clamp_d(base_gain, 0.0, MAX_RUNTIME_TRIM)
  match self.ambient_beds.get(bed_slot) {
    Some(bed) if !bed.settled => {
      bed.base_gain = clamped
      match self.ctx {
        Some(ctx) if self.phase == Running => {
          let scaled = clamp_d(
            clamped * self.live_ambient_volume,
            0.0,
            MAX_RUNTIME_TRIM,
          )
          let now_sec = self.port.current_time_sec(ctx)
          let _ = self.port.set_voice_gain(ctx, bed.handle, scaled, now_sec)
        }
        _ => ()
      }
      true
    }
    _ => false
  }
}

///|
/// Immediately pushes live ambient gain scaling (including mute = 0.0) to all
/// active looping ambient beds (`Claude P2-24`) and stores the scale for new beds.
pub fn[P : WebAudioPort] WebAudioMixer::set_live_ambient_volume(
  self : WebAudioMixer[P],
  volume : Double,
) -> Unit {
  let v_scale = clamp_d(volume, 0.0, 1.0)
  self.live_ambient_volume = v_scale
  let ctx = match self.ctx {
    Some(c) if self.phase == Running => c
    _ => return
  }
  let now_sec = self.port.current_time_sec(ctx)
  for _, bed in self.ambient_beds {
    if !bed.settled {
      let scaled = clamp_d(bed.base_gain * v_scale, 0.0, MAX_RUNTIME_TRIM)
      let _ = self.port.set_voice_gain(ctx, bed.handle, scaled, now_sec)
    }
  }
}

///|
pub fn[P] WebAudioMixer::has_decoded_take(
  self : WebAudioMixer[P],
  take_key : String,
) -> Bool {
  self.decoded_buffers.contains(take_key)
}

///|
pub fn[P] WebAudioMixer::is_decoding_take(
  self : WebAudioMixer[P],
  take_key : String,
) -> Bool {
  self.in_flight_decodes.contains(take_key)
}

///|
pub fn[P] WebAudioMixer::lookup_cue(
  self : WebAudioMixer[P],
  raw_id : String,
) -> CueSpec? {
  match self.resolve_cue_id(raw_id) {
    Some(id) => self.cues.get(id)
    None => None
  }
}

///|
/// Fetches and decodes one same-origin audio take URL via callback + `AbortHandle`,
/// deduplicating cached/in-flight requests and guarding against stale callbacks.
pub fn[P : WebAudioPort] WebAudioMixer::fetch_and_decode_take(
  self : WebAudioMixer[P],
  take_key : String,
  url : String,
  on_done : (Result[BufferHandle, AudioError]) -> Unit,
) -> AbortHandle {
  let ctx = match self.ctx {
    Some(c) if self.phase != Disposed && self.phase != Closed => c
    _ => {
      on_done(Err(ContextDisposed))
      return AbortHandle::new(0, fn() { () })
    }
  }
  match self.decoded_buffers.get(take_key) {
    Some(cached) => {
      self.use_seq = self.use_seq + 1
      cached.last_used_seq = self.use_seq
      on_done(Ok(cached.handle))
      return AbortHandle::new(0, fn() { () })
    }
    None => ()
  }
  match self.in_flight_decodes.get(take_key) {
    Some(existing) => return existing
    None => ()
  }
  let expected_gen = ctx.gen
  let handle = self.port.fetch_and_decode_audio(ctx, take_key, url, fn(res) {
    self.in_flight_decodes.remove(take_key)
    let is_live = match self.ctx {
      Some(cur) =>
        cur.gen == expected_gen &&
        self.phase != Disposed &&
        self.phase != Closed
      None => false
    }
    if !is_live {
      self.stale_callbacks_ignored = self.stale_callbacks_ignored + 1
      match res {
        Ok(buf) => self.port.release_buffer(ctx, buf)
        Err(_) => ()
      }
      return
    }
    match res {
      Ok(buf) => {
        self.use_seq = self.use_seq + 1
        self.decoded_buffers[take_key] = {
          handle: buf,
          last_used_seq: self.use_seq,
        }
        self.cached_pcm_bytes = self.cached_pcm_bytes + buf.byte_len
        self.evict_cache_if_needed(ctx, take_key)
        on_done(Ok(buf))
      }
      Err(e) => on_done(Err(e))
    }
  })
  self.in_flight_decodes[take_key] = handle
  handle
}

///|
pub fn[P : WebAudioPort] WebAudioMixer::telemetry(
  self : WebAudioMixer[P],
) -> AudioTelemetry {
  {
    phase: self.phase,
    context_count: self.context_count,
    world_epoch: self.world_epoch,
    active_voices: self.active_voices.length(),
    retiring_voices: self.retiring_voices.length(),
    active_ambient_beds: self.ambient_beds.length(),
    cached_buffers: self.decoded_buffers.length(),
    cached_pcm_bytes: self.cached_pcm_bytes,
    live_host_nodes: self.port.live_node_count(),
    admitted_count: self.admitted_count,
    choked_count: self.choked_count,
    stale_callbacks_ignored: self.stale_callbacks_ignored,
    duplicate_end_callbacks_ignored: self.duplicate_end_callbacks_ignored,
  }
}

///|
/// Registers and validates a complete sound bank manifest (`SWB3-023`).
pub fn[P] WebAudioMixer::load_manifest(
  self : WebAudioMixer[P],
  manifest : SoundBankManifest,
) -> Result[Unit, AudioError] {
  match validate_sound_bank_manifest(manifest) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  self.cues.clear()
  self.replaces_v2.clear()
  for cue in manifest.cues {
    self.cues[cue.cue_id] = cue
    match cue.replaces_v2 {
      Some(legacy) => self.replaces_v2[legacy] = cue.cue_id
      None => ()
    }
  }
  Ok(())
}

///|
/// Registers a single cue (useful in focused tests or incremental setup).
pub fn[P] WebAudioMixer::register_cue(
  self : WebAudioMixer[P],
  cue : CueSpec,
) -> Unit {
  self.cues[cue.cue_id] = cue
  match cue.replaces_v2 {
    Some(legacy) => self.replaces_v2[legacy] = cue.cue_id
    None => ()
  }
}

///|
pub fn[P] WebAudioMixer::resolve_cue_id(
  self : WebAudioMixer[P],
  raw_id : String,
) -> String? {
  if self.cues.contains(raw_id) {
    return Some(raw_id)
  }
  match self.replaces_v2.get(raw_id) {
    Some(mapped) => if self.cues.contains(mapped) { Some(mapped) } else { None }
    None => None
  }
}

///|
/// Ensures and resumes the single session AudioContext on trusted gesture (`SWB3-022`).
pub fn[P : WebAudioPort] WebAudioMixer::unlock_with_gesture(
  self : WebAudioMixer[P],
  trusted_gesture : Bool,
  on_done : (Result[AudioContextPhase, AudioError]) -> Unit,
) -> Unit {
  if self.phase == Disposed {
    on_done(Err(ContextDisposed))
    return
  }
  if !trusted_gesture {
    if self.phase == Uninitialized {
      self.phase = NeedsGesture
    }
    on_done(Err(GestureRequired))
    return
  }
  let had_ctx = self.ctx is Some(_)
  self.port.ensure_and_resume(true, fn(res) {
    if self.phase == Disposed {
      self.stale_callbacks_ignored = self.stale_callbacks_ignored + 1
      return
    }
    match res {
      Ok((handle, next_phase)) => {
        if !had_ctx {
          self.context_count = self.context_count + 1
        }
        self.ctx = Some(handle)
        self.phase = next_phase
        self.port.set_listener_orientation(
          handle,
          self.listener.forward,
          self.listener.up,
        )
        on_done(Ok(next_phase))
      }
      Err(e) => {
        if self.phase == Uninitialized {
          self.phase = NeedsGesture
        }
        on_done(Err(e))
      }
    }
  })
}

///|
pub fn[P : WebAudioPort] WebAudioMixer::suspend(
  self : WebAudioMixer[P],
  on_done : (Result[AudioContextPhase, AudioError]) -> Unit,
) -> Unit {
  let ctx = match self.ctx {
    Some(c) => c
    None => {
      on_done(Err(GestureRequired))
      return
    }
  }
  let expected_gen = ctx.gen
  self.port.suspend(ctx, fn(res) {
    let still_current = match self.ctx {
      Some(c) => c.gen == expected_gen && self.phase != Disposed
      None => false
    }
    if !still_current {
      self.stale_callbacks_ignored = self.stale_callbacks_ignored + 1
      return
    }
    match res {
      Ok(p) => {
        self.phase = p
        on_done(Ok(p))
      }
      Err(e) => on_done(Err(e))
    }
  })
}

///|
/// Updates the floating listener pose in 64-bit world coordinates (`SWB3-029`).
/// Keeps the host AudioListener at origin `(0, 0, 0)` and transmits only orientation.
pub fn[P : WebAudioPort] WebAudioMixer::set_listener_pose(
  self : WebAudioMixer[P],
  pose : ListenerPose,
) -> Unit {
  self.listener = pose
  match self.ctx {
    Some(ctx) =>
      if self.phase == Running {
        self.port.set_listener_orientation(ctx, pose.forward, pose.up)
      }
    None => ()
  }
}

///|
fn[P : WebAudioPort] WebAudioMixer::evict_cache_if_needed(
  self : WebAudioMixer[P],
  ctx : ContextHandle,
  protected_key : String,
) -> Unit {
  while self.cached_pcm_bytes > self.decode_cache_max_bytes &&
        self.decoded_buffers.length() > 1 {
    let mut oldest_key : String? = None
    let mut oldest_seq = 2147483647
    for k, entry in self.decoded_buffers {
      if k != protected_key && entry.last_used_seq < oldest_seq {
        oldest_seq = entry.last_used_seq
        oldest_key = Some(k)
      }
    }
    match oldest_key {
      None => break
      Some(k) =>
        match self.decoded_buffers.get(k) {
          Some(entry) => {
            self.decoded_buffers.remove(k)
            self.cached_pcm_bytes = self.cached_pcm_bytes - entry.handle.byte_len
            if self.cached_pcm_bytes < 0 {
              self.cached_pcm_bytes = 0
            }
            self.port.release_buffer(ctx, entry.handle)
          }
          None => break
        }
    }
  }
}

///|
/// Decodes one take via callback + `AbortHandle`, guarding against stale callbacks
/// after context reset/dispose (`SWB3-022`, `SWB3-032`).
pub fn[P : WebAudioPort] WebAudioMixer::decode_take(
  self : WebAudioMixer[P],
  take_key : String,
  encoded_bytes : Bytes,
  on_done : (Result[BufferHandle, AudioError]) -> Unit,
) -> AbortHandle {
  let ctx = match self.ctx {
    Some(c) if self.phase != Disposed && self.phase != Closed => c
    _ => {
      on_done(Err(ContextDisposed))
      return AbortHandle::new(0, fn() { () })
    }
  }
  match self.decoded_buffers.get(take_key) {
    Some(cached) => {
      self.use_seq = self.use_seq + 1
      cached.last_used_seq = self.use_seq
      on_done(Ok(cached.handle))
      return AbortHandle::new(0, fn() { () })
    }
    None => ()
  }
  let expected_gen = ctx.gen
  let handle = self.port.decode_audio(ctx, take_key, encoded_bytes, fn(res) {
    self.in_flight_decodes.remove(take_key)
    let is_live = match self.ctx {
      Some(cur) =>
        cur.gen == expected_gen &&
        self.phase != Disposed &&
        self.phase != Closed
      None => false
    }
    if !is_live {
      self.stale_callbacks_ignored = self.stale_callbacks_ignored + 1
      match res {
        Ok(buf) => self.port.release_buffer(ctx, buf)
        Err(_) => ()
      }
      return
    }
    match res {
      Ok(buf) => {
        self.use_seq = self.use_seq + 1
        self.decoded_buffers[take_key] = {
          handle: buf,
          last_used_seq: self.use_seq,
        }
        self.cached_pcm_bytes = self.cached_pcm_bytes + buf.byte_len
        self.evict_cache_if_needed(ctx, take_key)
        on_done(Ok(buf))
      }
      Err(e) => on_done(Err(e))
    }
  })
  self.in_flight_decodes[take_key] = handle
  handle
}

///|
/// Decoded-first round-robin take selection (`SWB3-024`):
/// 1. Unflagged decoded takes distinct from `last_idx`
/// 2. Single unflagged decoded take (reuse ready take instead of stalling!)
/// 3. Flagged decoded takes distinct from `last_idx`, then single flagged decoded take
fn[P] WebAudioMixer::select_decoded_take(
  self : WebAudioMixer[P],
  cue : CueSpec,
) -> (Int, TakeSpec, CachedTakeBuffer)? {
  let n = cue.takes.length()
  if n == 0 {
    return None
  }
  let cursor = self.rr_cursor.get(cue.cue_id).unwrap_or(0) % n
  let last_idx = self.last_take_idx.get(cue.cue_id).unwrap_or(-1)

  // Helper pass over ring order
  let find_pass = fn(
    require_unflagged : Bool,
    allow_repeat : Bool,
  ) -> (Int, TakeSpec, CachedTakeBuffer)? {
    for step = 0; step < n; step = step + 1 {
      let idx = (cursor + step) % n
      if !allow_repeat && idx == last_idx {
        continue
      }
      let take = cue.takes[idx]
      if require_unflagged && take.audition_flag {
        continue
      }
      match self.decoded_buffers.get(take.take_id) {
        Some(buf) => return Some((idx, take, buf))
        None => ()
      }
    }
    None
  }

  match find_pass(true, false) {
    Some(r) => return Some(r)
    None => ()
  }
  match find_pass(true, true) {
    Some(r) => return Some(r)
    None => ()
  }
  match find_pass(false, false) {
    Some(r) => return Some(r)
    None => ()
  }
  find_pass(false, true)
}

///|
fn[P] WebAudioMixer::count_active_for_cue(
  self : WebAudioMixer[P],
  cue_id : String,
) -> Int {
  let mut n = 0
  for v in self.active_voices {
    if v.cue_id == cue_id && !v.settled {
      n = n + 1
    }
  }
  n
}

///|
fn[P] WebAudioMixer::count_active_for_category(
  self : WebAudioMixer[P],
  category : String,
) -> Int {
  let mut n = 0
  for v in self.active_voices {
    if v.category == category && !v.settled {
      n = n + 1
    }
  }
  n
}

///|
fn[P] WebAudioMixer::settle_voice_once(
  self : WebAudioMixer[P],
  handle : VoiceNodeHandle,
) -> Unit {
  for i = 0; i < self.active_voices.length(); i = i + 1 {
    let v = self.active_voices[i]
    if v.handle == handle {
      if v.settled {
        self.duplicate_end_callbacks_ignored = self.duplicate_end_callbacks_ignored +
          1
        return
      }
      v.settled = true
      let _ = self.active_voices.remove(i)
      return
    }
  }
  for i = 0; i < self.retiring_voices.length(); i = i + 1 {
    let v = self.retiring_voices[i]
    if v.handle == handle {
      if v.settled {
        self.duplicate_end_callbacks_ignored = self.duplicate_end_callbacks_ignored +
          1
        return
      }
      v.settled = true
      let _ = self.retiring_voices.remove(i)
      return
    }
  }
  self.duplicate_end_callbacks_ignored = self.duplicate_end_callbacks_ignored + 1
}

///|
fn[P] WebAudioMixer::find_lowest_priority_active_index(
  self : WebAudioMixer[P],
) -> Int? {
  if self.active_voices.length() == 0 {
    return None
  }
  let mut best_idx = 0
  let mut best = self.active_voices[0]
  for i = 1; i < self.active_voices.length(); i = i + 1 {
    let v = self.active_voices[i]
    if v.priority < best.priority ||
      (v.priority == best.priority && v.started_at_ms < best.started_at_ms) ||
      (
        v.priority == best.priority &&
        v.started_at_ms == best.started_at_ms &&
        v.voice_seq < best.voice_seq
      ) {
      best_idx = i
      best = v
    }
  }
  Some(best_idx)
}

///|
/// Admits and starts a one-shot SFX cue under the `4+4` active/retiring-tail
/// voice pool, per-emitter cooldown, hard per-cue cap, priority >= 10
/// reservation, 30 ms anti-click choke fade, and floating-origin spatial rolloff.
pub fn[P : WebAudioPort] WebAudioMixer::play(
  self : WebAudioMixer[P],
  req : PlayRequest,
) -> VoiceAdmitDecision {
  let ctx = match self.ctx {
    Some(c) if self.phase == Running => c
    _ => return RejectedNotUnlocked
  }
  let canonical = match self.resolve_cue_id(req.cue_id) {
    Some(id) => id
    None => return RejectedUnknownCue
  }
  let cue = match self.cues.get(canonical) {
    Some(c) => c
    None => return RejectedUnknownCue
  }

  // 1. Per-emitter cooldown (`SWB3-025`): never advances any cursor when suppressed
  let emitter_key = if req.emitter_id.length() > 0 {
    canonical + ":" + req.emitter_id
  } else {
    canonical
  }
  if cue.cooldown_ms > 0 && !req.bypass_cooldown {
    match self.cooldown_by_emitter.get(emitter_key) {
      Some(prev_ms) =>
        if req.now_ms - prev_ms < cue.cooldown_ms.to_double() {
          return RejectedCooldown
        }
      None => ()
    }
  }

  // 2. Hard per-cue voice cap FIRST (`SWB3-027`, verified by `@proofs.v3_voice_admit`)
  let eff_priority = req.priority_override.unwrap_or(cue.priority)
  let cue_active = self.count_active_for_cue(canonical)
  let cat_active = self.count_active_for_category(cue.category)
  let cat_limit = category_voice_limit(cue.category)
  if !@proofs.v3_voice_admit(
      cue_active,
      cue.max_voices,
      cat_active,
      cat_limit,
      eff_priority,
    ) {
    if cue_active >= cue.max_voices {
      return RejectedCueCap
    }
    return RejectedCategoryCap
  }
  // Strict SWB3-026 reservation threshold: priority < 10 obeys ordinary category limit;
  // priority >= 10 bypasses soft category limit into the 4-voice priority admission path.
  if eff_priority < PRIORITY_RESERVATION_THRESHOLD && cat_active >= cat_limit {
    return RejectedCategoryCap
  }

  // 3. Spatial floating-origin attenuation (`SWB3-029`)
  let mut rel_pos : Vec3d? = None
  let mut spatial_gain = 1.0
  if cue.spatial {
    match req.world_pos {
      Some(wp) => {
        let sp = compute_spatial_sample(
          self.listener,
          wp,
          cue.ref_distance,
          cue.max_distance,
          cue.rolloff_factor,
        )
        if !sp.audible {
          return RejectedOutOfRange
        }
        rel_pos = Some(sp.relative_pos)
        spatial_gain = sp.attenuation_gain
      }
      None => ()
    }
  }

  // 4. Decoded-first variation selection (`SWB3-024`)
  let (chosen_idx, chosen_take, cached_buf) = match
    self.select_decoded_take(cue) {
    Some(r) => r
    None => return RejectedNoDecodedTake
  }

  // 5. 4+4 voice pool preemption with 30 ms choke fade (`SWB3-026`, `SWB3-028`)
  if self.active_voices.length() >= MAX_ACTIVE_VOICES {
    let victim_idx = match self.find_lowest_priority_active_index() {
      Some(idx) => idx
      None => return RejectedLowerPriority
    }
    let victim = self.active_voices[victim_idx]
    if eff_priority < victim.priority {
      return RejectedLowerPriority
    }
    if self.retiring_voices.length() >= MAX_RETIRING_VOICES {
      return RejectedRetiringPoolFull
    }
    // Reserve retiring slot BEFORE revoking victim voice (`SWB3-028`)
    let moved = self.active_voices.remove(victim_idx)
    self.retiring_voices.push(moved)
    let now_sec = self.port.current_time_sec(ctx)
    let _ = self.port.schedule_fade_and_stop(
      ctx,
      moved.handle,
      0.0,
      now_sec + CHOKE_FADE_SEC,
    )
    self.choked_count = self.choked_count + 1
  }

  // 6. Compute mastered runtime gain (capped at 0.95) and start voice on host port
  let lufs_trim = @math.pow(
    10.0,
    clamp_d(cue.target_lufs - chosen_take.measured_lufs, -12.0, 12.0) / 20.0,
  )
  let base_gain = clamp_d(
    req.gain_scale * lufs_trim * spatial_gain,
    0.001,
    MAX_RUNTIME_TRIM,
  )
  let final_gain = clamp_d(
    base_gain * self.live_sfx_volume,
    0.0,
    MAX_RUNTIME_TRIM,
  )
  let expected_gen = ctx.gen
  match
    self.port.start_buffer_source(
      ctx,
      cached_buf.handle,
      final_gain,
      clamp_d(req.playback_rate, 0.5, 2.0),
      cue.looping,
      rel_pos,
      cue.ref_distance,
      cue.max_distance,
      cue.rolloff_factor,
      fn(ended_handle) {
        let same_ctx = match self.ctx {
          Some(c) => c.gen == expected_gen
          None => false
        }
        if !same_ctx {
          self.stale_callbacks_ignored = self.stale_callbacks_ignored + 1
          return
        }
        self.settle_voice_once(ended_handle)
      },
    ) {
    Err(_) => RejectedNotUnlocked
    Ok(vhandle) => {
      self.voice_seq = self.voice_seq + 1
      self.use_seq = self.use_seq + 1
      cached_buf.last_used_seq = self.use_seq
      self.last_take_idx[canonical] = chosen_idx
      self.rr_cursor[canonical] = (chosen_idx + 1) % cue.takes.length()
      self.cooldown_by_emitter[emitter_key] = req.now_ms
      self.active_voices.push({
        handle: vhandle,
        voice_seq: self.voice_seq,
        cue_id: canonical,
        category: cue.category,
        priority: eff_priority,
        started_at_ms: req.now_ms,
        base_gain,
        settled: false,
      })
      self.admitted_count = self.admitted_count + 1
      Admitted(vhandle, chosen_take.take_id, final_gain)
    }
  }
}

///|
/// Starts or replaces a world-epoch-owned ambient bed (`SWB3-030`).
/// If the bed's take is not yet decoded, decodes it asynchronously tagged with
/// `current_epoch`; late decodes from a superseded world epoch are strictly ignored.
pub fn[P : WebAudioPort] WebAudioMixer::start_ambient_bed(
  self : WebAudioMixer[P],
  bed_slot : String,
  cue_id : String,
  encoded_bytes : Bytes,
  world_pos~ : Vec3d? = None,
  initial_gain~ : Double = 0.5,
  on_started : (Result[VoiceNodeHandle, AudioError]) -> Unit,
) -> AbortHandle {
  let ctx = match self.ctx {
    Some(c) if self.phase == Running => c
    _ => {
      on_started(Err(GestureRequired))
      return AbortHandle::new(0, fn() { () })
    }
  }
  let canonical = match self.resolve_cue_id(cue_id) {
    Some(id) => id
    None => {
      on_started(Err(InvalidManifest("unknown ambient cue: " + cue_id)))
      return AbortHandle::new(0, fn() { () })
    }
  }
  let cue = match self.cues.get(canonical) {
    Some(c) => c
    None => {
      on_started(Err(InvalidManifest("unknown ambient cue: " + cue_id)))
      return AbortHandle::new(0, fn() { () })
    }
  }
  let take = cue.takes[0]
  let capture_epoch = self.world_epoch
  let capture_gen = ctx.gen
  let abort = self.decode_take(take.take_id, encoded_bytes, fn(res) {
    let valid_owner = match self.ctx {
      Some(cur) =>
        cur.gen == capture_gen &&
        self.world_epoch == capture_epoch &&
        self.phase == Running
      None => false
    }
    if !valid_owner {
      self.stale_callbacks_ignored = self.stale_callbacks_ignored + 1
      return
    }
    match res {
      Err(e) => on_started(Err(e))
      Ok(buf) => {
        // Stop any existing loop in the same bed slot so only one permitted loop per bed remains
        match self.ambient_beds.get(bed_slot) {
          Some(old_bed) => {
            if !old_bed.settled {
              old_bed.settled = true
              self.port.stop_and_release_voice(ctx, old_bed.handle)
            }
            self.ambient_beds.remove(bed_slot)
          }
          None => ()
        }
        let rel_pos : Vec3d? = if cue.spatial {
          match world_pos {
            Some(wp) =>
              Some({
                x: wp.x - self.listener.pos.x,
                y: wp.y - self.listener.pos.y,
                z: wp.z - self.listener.pos.z,
              })
            None => None
          }
        } else {
          None
        }
        let bed_base_gain = clamp_d(initial_gain, 0.0, MAX_RUNTIME_TRIM)
        let bed_out_gain = clamp_d(
          bed_base_gain * self.live_ambient_volume,
          0.0,
          MAX_RUNTIME_TRIM,
        )
        match
          self.port.start_buffer_source(
            ctx,
            buf,
            bed_out_gain,
            1.0,
            true,
            rel_pos,
            cue.ref_distance,
            cue.max_distance,
            cue.rolloff_factor,
            fn(ended_h) {
              match self.ambient_beds.get(bed_slot) {
                Some(b) if b.handle == ended_h => {
                  if !b.settled {
                    b.settled = true
                    self.ambient_beds.remove(bed_slot)
                  } else {
                    self.duplicate_end_callbacks_ignored = self.duplicate_end_callbacks_ignored +
                      1
                  }
                }
                _ => ()
              }
            },
          ) {
          Err(e) => on_started(Err(e))
          Ok(vh) => {
            self.ambient_beds[bed_slot] = {
              handle: vh,
              base_gain: bed_base_gain,
              settled: false,
            }
            on_started(Ok(vh))
          }
        }
      }
    }
  })
  self.pending_ambient_decodes.push((capture_epoch, abort))
  abort
}

///|
/// Starts or replaces a world-epoch-owned ambient bed by fetching and decoding
/// its same-origin URL directly through `WebAudioPort::fetch_and_decode_audio`.
pub fn[P : WebAudioPort] WebAudioMixer::start_ambient_bed_url(
  self : WebAudioMixer[P],
  bed_slot : String,
  cue_id : String,
  url : String,
  world_pos~ : Vec3d? = None,
  initial_gain~ : Double = 0.5,
  on_started : (Result[VoiceNodeHandle, AudioError]) -> Unit,
) -> AbortHandle {
  let ctx = match self.ctx {
    Some(c) if self.phase == Running => c
    _ => {
      on_started(Err(GestureRequired))
      return AbortHandle::new(0, fn() { () })
    }
  }
  let canonical = match self.resolve_cue_id(cue_id) {
    Some(id) => id
    None => {
      on_started(Err(InvalidManifest("unknown ambient cue: " + cue_id)))
      return AbortHandle::new(0, fn() { () })
    }
  }
  let cue = match self.cues.get(canonical) {
    Some(c) => c
    None => {
      on_started(Err(InvalidManifest("unknown ambient cue: " + cue_id)))
      return AbortHandle::new(0, fn() { () })
    }
  }
  let take = cue.takes[0]
  let capture_epoch = self.world_epoch
  let capture_gen = ctx.gen
  let clamped_gain = clamp_d(initial_gain, 0.0, MAX_RUNTIME_TRIM)
  let abort = self.fetch_and_decode_take(take.take_id, url, fn(res) {
    let valid_owner = match self.ctx {
      Some(cur) =>
        cur.gen == capture_gen &&
        self.world_epoch == capture_epoch &&
        self.phase == Running
      None => false
    }
    if !valid_owner {
      self.stale_callbacks_ignored = self.stale_callbacks_ignored + 1
      return
    }
    match res {
      Err(e) => on_started(Err(e))
      Ok(buf) => {
        match self.ambient_beds.get(bed_slot) {
          Some(old_bed) => {
            if !old_bed.settled {
              old_bed.settled = true
              self.port.stop_and_release_voice(ctx, old_bed.handle)
            }
            self.ambient_beds.remove(bed_slot)
          }
          None => ()
        }
        let rel_pos : Vec3d? = if cue.spatial {
          match world_pos {
            Some(wp) =>
              Some({
                x: wp.x - self.listener.pos.x,
                y: wp.y - self.listener.pos.y,
                z: wp.z - self.listener.pos.z,
              })
            None => None
          }
        } else {
          None
        }
        let bed_out_gain = clamp_d(
          clamped_gain * self.live_ambient_volume,
          0.0,
          MAX_RUNTIME_TRIM,
        )
        match
          self.port.start_buffer_source(
            ctx,
            buf,
            bed_out_gain,
            1.0,
            true,
            rel_pos,
            cue.ref_distance,
            cue.max_distance,
            cue.rolloff_factor,
            fn(ended_h) {
              match self.ambient_beds.get(bed_slot) {
                Some(b) if b.handle == ended_h => {
                  if !b.settled {
                    b.settled = true
                    self.ambient_beds.remove(bed_slot)
                  } else {
                    self.duplicate_end_callbacks_ignored = self.duplicate_end_callbacks_ignored +
                      1
                  }
                }
                _ => ()
              }
            },
          ) {
          Err(e) => on_started(Err(e))
          Ok(vh) => {
            self.ambient_beds[bed_slot] = {
              handle: vh,
              base_gain: clamped_gain,
              settled: false,
            }
            on_started(Ok(vh))
          }
        }
      }
    }
  })
  self.pending_ambient_decodes.push((capture_epoch, abort))
  abort
}

///|
/// Advances world epoch (`SWB3-030`): stops all old-world ambient beds, aborts
/// pending old-world ambient decodes, and clears emitter cooldowns.
pub fn[P : WebAudioPort] WebAudioMixer::advance_world_epoch(
  self : WebAudioMixer[P],
) -> Int {
  self.world_epoch = self.world_epoch + 1
  for pair in self.pending_ambient_decodes {
    let (ep, abort) = pair
    if ep < self.world_epoch {
      abort.abort()
    }
  }
  self.pending_ambient_decodes.clear()
  match self.ctx {
    Some(ctx) =>
      for _, bed in self.ambient_beds {
        if !bed.settled {
          bed.settled = true
          self.port.stop_and_release_voice(ctx, bed.handle)
        }
      }
    None => ()
  }
  self.ambient_beds.clear()
  self.cooldown_by_emitter.clear()
  self.world_epoch
}

///|
/// Resets all live voices, ambient beds, in-flight decodes, and decoded buffers,
/// returning all live node and byte counters cleanly to baseline (`SWB3-032`).
pub fn[P : WebAudioPort] WebAudioMixer::reset(
  self : WebAudioMixer[P],
) -> Unit {
  for _, abort in self.in_flight_decodes {
    abort.abort()
  }
  self.in_flight_decodes.clear()
  for pair in self.pending_ambient_decodes {
    pair.1.abort()
  }
  self.pending_ambient_decodes.clear()
  match self.ctx {
    Some(ctx) => {
      for v in self.active_voices {
        if !v.settled {
          v.settled = true
          self.port.stop_and_release_voice(ctx, v.handle)
        }
      }
      for v in self.retiring_voices {
        if !v.settled {
          v.settled = true
          self.port.stop_and_release_voice(ctx, v.handle)
        }
      }
      for _, bed in self.ambient_beds {
        if !bed.settled {
          bed.settled = true
          self.port.stop_and_release_voice(ctx, bed.handle)
        }
      }
      for _, buf in self.decoded_buffers {
        self.port.release_buffer(ctx, buf.handle)
      }
    }
    None => ()
  }
  self.active_voices.clear()
  self.retiring_voices.clear()
  self.ambient_beds.clear()
  self.decoded_buffers.clear()
  self.cached_pcm_bytes = 0
  self.cooldown_by_emitter.clear()
  self.rr_cursor.clear()
  self.last_take_idx.clear()
}

///|
/// Permanently disposes the mixer and its AudioContext (`SWB3-022`, `SWB3-032`).
pub fn[P : WebAudioPort] WebAudioMixer::dispose(
  self : WebAudioMixer[P],
) -> Unit {
  self.reset()
  match self.ctx {
    Some(ctx) => self.port.dispose_context(ctx)
    None => ()
  }
  self.ctx = None
  self.phase = Disposed
}

///|
/// Pure-MoonBit Streaming OST Crossfade Director (`SWB3-078`).
/// Drives two `HTMLMediaElement` + `MediaElementAudioSourceNode` decks exclusively
/// from MoonBit with 4.0-second equal-power crossfade curves (zero hand-written JS).
pub struct OstCrossfadeDirector[M] {
  priv port : M
  priv mut deck_a : MediaDeckHandle?
  priv mut deck_b : MediaDeckHandle?
  priv mut active_slot : MediaDeckSlot
  priv mut active_track : String
  priv mut outgoing_slot : MediaDeckSlot?
  priv mut fade_start_sec : Double
  /// Length of the crossfade in flight, and of the next one (one-shot, then the default).
  priv mut fade_duration_sec : Double
  priv mut next_fade_duration_sec : Double
  priv mut fade_active : Bool
  priv mut base_volume : Double
  priv mut active_load : AbortHandle?
  priv mut switch_seq : Int
}

///|
pub fn[M] OstCrossfadeDirector::base_volume(
  self : OstCrossfadeDirector[M],
) -> Double {
  self.base_volume
}

///|
pub fn[M] OstCrossfadeDirector::active_track(
  self : OstCrossfadeDirector[M],
) -> String {
  self.active_track
}

///|
pub fn[M : MediaDeckPort] OstCrossfadeDirector::is_active_deck_playing(
  self : OstCrossfadeDirector[M],
) -> Bool {
  if self.active_track.length() == 0 {
    return false
  }
  match self.handle_for_slot(self.active_slot) {
    Some(h) => self.port.deck_is_playing(h)
    None => false
  }
}

///|
pub fn[M : MediaDeckPort] OstCrossfadeDirector::active_deck_time_sec(
  self : OstCrossfadeDirector[M],
) -> Double {
  match self.handle_for_slot(self.active_slot) {
    Some(h) => self.port.deck_current_time(h)
    None => 0.0
  }
}

///|
pub fn[M : MediaDeckPort] OstCrossfadeDirector::live_deck_voices(
  self : OstCrossfadeDirector[M],
) -> Int {
  self.port.live_deck_voices()
}

///|
pub fn[M : MediaDeckPort] OstCrossfadeDirector::stop_all(
  self : OstCrossfadeDirector[M],
) -> Unit {
  self.switch_seq = self.switch_seq + 1
  match self.active_load {
    Some(a) => a.abort()
    None => ()
  }
  self.active_load = None
  match self.deck_a {
    Some(h) => self.port.stop_deck(h)
    None => ()
  }
  match self.deck_b {
    Some(h) => self.port.stop_deck(h)
    None => ()
  }
  self.outgoing_slot = None
  self.active_track = ""
  self.fade_active = false
}

///|
/// Immediately updates the live streaming OST volume (including mute = 0.0) and
/// pushes scaled gain to both active and outgoing HTMLMediaElement decks (`Claude P2-24`).
pub fn[M : MediaDeckPort] OstCrossfadeDirector::set_volume(
  self : OstCrossfadeDirector[M],
  volume : Double,
  now_sec : Double,
) -> Unit {
  self.base_volume = clamp_d(volume, 0.0, 1.0)
  if self.fade_active {
    let _ = self.tick(now_sec)
  } else if self.active_track.length() > 0 {
    match self.handle_for_slot(self.active_slot) {
      Some(h) => {
        let _ = self.port.set_deck_gain(h, self.base_volume, now_sec)
      }
      None => ()
    }
  }
}

///|
pub fn[M] OstCrossfadeDirector::new(
  port : M,
  base_volume~ : Double = 0.75,
) -> OstCrossfadeDirector[M] {
  {
    port,
    deck_a: None,
    deck_b: None,
    active_slot: DeckA,
    active_track: "",
    outgoing_slot: None,
    fade_start_sec: 0.0,
    fade_duration_sec: OST_CROSSFADE_DURATION_SEC,
    next_fade_duration_sec: OST_CROSSFADE_DURATION_SEC,
    fade_active: false,
    base_volume: clamp_d(base_volume, 0.0, 1.0),
    active_load: None,
    switch_seq: 0,
  }
}

///|
pub fn[M : MediaDeckPort] OstCrossfadeDirector::init_decks(
  self : OstCrossfadeDirector[M],
  ctx : ContextHandle,
) -> Result[Unit, AudioError] {
  if self.deck_a is None {
    match self.port.create_deck(ctx, DeckA) {
      Ok(h) => self.deck_a = Some(h)
      Err(e) => return Err(e)
    }
  }
  if self.deck_b is None {
    match self.port.create_deck(ctx, DeckB) {
      Ok(h) => self.deck_b = Some(h)
      Err(e) => return Err(e)
    }
  }
  Ok(())
}

///|
fn[M] OstCrossfadeDirector::handle_for_slot(
  self : OstCrossfadeDirector[M],
  slot : MediaDeckSlot,
) -> MediaDeckHandle? {
  match slot {
    DeckA => self.deck_a
    DeckB => self.deck_b
  }
}

///|
fn other_deck_slot(slot : MediaDeckSlot) -> MediaDeckSlot {
  match slot {
    DeckA => DeckB
    DeckB => DeckA
  }
}

///|
/// Sets the length of the next crossfade only (0.35 s to 12 s). The one after it is
/// `OST_CROSSFADE_DURATION_SEC` again. Non-finite input is ignored.
pub fn[M] OstCrossfadeDirector::set_next_crossfade_sec(
  self : OstCrossfadeDirector[M],
  sec : Double,
) -> Unit {
  if sec == sec {
    self.next_fade_duration_sec = clamp_d(sec, 0.35, 12.0)
  }
}

///|
/// Length of the crossfade the next `switch_track` will use.
pub fn[M] OstCrossfadeDirector::next_crossfade_sec(
  self : OstCrossfadeDirector[M],
) -> Double {
  self.next_fade_duration_sec
}

///|
/// Length of the crossfade in flight (or of the last one).
pub fn[M] OstCrossfadeDirector::crossfade_sec(
  self : OstCrossfadeDirector[M],
) -> Double {
  self.fade_duration_sec
}

///|
/// Starts or crossfades to `track_id` on the standby HTMLMediaElement deck over
/// `4.0` seconds (`4,000` ms) using equal-power cosine/sine curves (`SWB3-078`).
pub fn[M : MediaDeckPort] OstCrossfadeDirector::switch_track(
  self : OstCrossfadeDirector[M],
  track_id : String,
  url : String,
  looping : Bool,
  now_sec : Double,
  on_ready : (Result[Unit, AudioError]) -> Unit,
) -> AbortHandle {
  match self.active_load {
    Some(prev) => prev.abort()
    None => ()
  }
  self.switch_seq = self.switch_seq + 1
  let my_seq = self.switch_seq
  let fade_sec = self.next_fade_duration_sec
  self.next_fade_duration_sec = OST_CROSSFADE_DURATION_SEC
  let had_active = self.active_track.length() > 0 && self.is_active_deck_playing()
  let target_slot = if had_active {
    other_deck_slot(self.active_slot)
  } else {
    self.active_slot
  }
  let target_deck = match self.handle_for_slot(target_slot) {
    Some(h) => h
    None => {
      on_ready(Err(MediaDeckError("decks not initialized")))
      return AbortHandle::new(0, fn() { () })
    }
  }
  let prev_slot = self.active_slot
  let init_gain = if had_active { 0.0 } else { self.base_volume }
  let abort = self.port.load_and_play(
    target_deck,
    track_id,
    url,
    looping,
    init_gain,
    fn(res) {
      if my_seq != self.switch_seq {
        // Stale load resolved after a newer track superseded it (`F6c`):
        // stop the stale deck unless it is currently playing the active slot.
        if self.active_slot != target_slot || self.active_track.length() == 0 {
          self.port.stop_deck(target_deck)
        }
        on_ready(Err(MediaDeckError("stale_attempt")))
        return
      }
      match res {
        Ok(_) => {
          if had_active {
            self.outgoing_slot = Some(prev_slot)
            self.active_slot = target_slot
            self.active_track = track_id
            self.fade_start_sec = now_sec
            self.fade_duration_sec = fade_sec
            self.fade_active = true
            let _ = self.tick(now_sec)
          } else {
            self.outgoing_slot = None
            self.active_slot = target_slot
            self.active_track = track_id
            self.fade_active = false
            let _ = self.port.set_deck_gain(
              target_deck,
              self.base_volume,
              now_sec,
            )
          }
          on_ready(Ok(()))
        }
        Err(e) => on_ready(Err(e))
      }
    },
  )
  self.active_load = Some(abort)
  abort
}

///|
/// Advances the 4.0-second equal-power OST crossfade at AudioContext time `now_sec`.
pub fn[M : MediaDeckPort] OstCrossfadeDirector::tick(
  self : OstCrossfadeDirector[M],
  now_sec : Double,
) -> OstCrossfadeSample {
  if !self.fade_active {
    return {
      active_deck: self.active_slot,
      outgoing_deck: None,
      incoming_gain: if self.active_track.length() > 0 {
        self.base_volume
      } else {
        0.0
      },
      outgoing_gain: 0.0,
      progress: 1.0,
      active: false,
    }
  }
  let progress = clamp_d(
    (now_sec - self.fade_start_sec) / self.fade_duration_sec,
    0.0,
    1.0,
  )
  let (w_out, w_in) = equal_power_crossfade_gains(progress)
  let out_g = self.base_volume * w_out
  let in_g = self.base_volume * w_in
  match self.handle_for_slot(self.active_slot) {
    Some(in_h) => {
      let _ = self.port.set_deck_gain(in_h, in_g, now_sec)
    }
    None => ()
  }
  let out_slot = self.outgoing_slot
  match out_slot {
    Some(os) =>
      match self.handle_for_slot(os) {
        Some(out_h) => {
          let _ = self.port.set_deck_gain(out_h, out_g, now_sec)
          if progress >= 1.0 {
            self.port.stop_deck(out_h)
            self.outgoing_slot = None
            self.fade_active = false
          }
        }
        None => ()
      }
    None =>
      if progress >= 1.0 {
        self.fade_active = false
      }
  }
  {
    active_deck: self.active_slot,
    outgoing_deck: out_slot,
    incoming_gain: in_g,
    outgoing_gain: out_g,
    progress,
    active: self.fade_active,
  }
}

///|
pub fn[M : MediaDeckPort] OstCrossfadeDirector::dispose(
  self : OstCrossfadeDirector[M],
) -> Unit {
  match self.active_load {
    Some(a) => a.abort()
    None => ()
  }
  self.active_load = None
  match self.deck_a {
    Some(h) => self.port.dispose_deck(h)
    None => ()
  }
  match self.deck_b {
    Some(h) => self.port.dispose_deck(h)
    None => ()
  }
  self.deck_a = None
  self.deck_b = None
  self.outgoing_slot = None
  self.active_track = ""
  self.fade_active = false
}
