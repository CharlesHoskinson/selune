///|
/// Pure-MoonBit SeluneCraft v3 Audio Engine (`SWB3-064`, `SWB3-078`).
/// Retires `games/selunecraft/web/audio.js` (`3,837` LOC) completely on top of
/// `hoskinson/jenevelle/webaudio` (`WebAudioMixer` + `OstCrossfadeDirector`) and
/// `hoskinson/selunecraft/src/audio_kernel` (`SfxV3Catalog`, `OstPlaylistState`).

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
  priv mut last_take_id : String
  priv mut active_ost_track : String
  priv mut last_ost_sample : @webaudio.OstCrossfadeSample
  priv mut step_frames : Int
}

///|
/// Core high-frequency v3 interaction, combat, creature telegraph, and ambient
/// bed cues automatically fetched & decoded on audio unlock (`Claude P0-1`).
pub let sfx_v3_core_preload_cues : Array[String] = [
  "dir.ui.click",
  "dir.ui.slot_select",
  "act.step.grass",
  "act.step.stone",
  "act.step.sand",
  "act.step.water_wade",
  "act.mine.stone_hit",
  "act.mine.wood_hit",
  "act.mine.crystal_hit",
  "act.place.stone",
  "act.craft.complete",
  "act.smelt.ignite",
  "act.chest.open",
  "act.eat.bite",
  "act.player.hurt",
  "mob.umbraslime_large.attack",
  "mob.shadowstalker.telegraph",
  "mob.shadowstalker.attack",
  "fx.combat.weapon_swing",
  "fx.combat.contact",
  "fx.combat.critical",
  "fx.combat.glance",
  "fx.water.entry",
  "amb.moonglow.spawn",
  "act.forge.ignite",
  "act.conduit.power_on",
  "amb.bed.moonmeadow",
  "amb.bed.cave_depths",
  "amb.shrine.hum",
]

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
/// Constructs the pure-MoonBit SeluneCraft audio engine and validates the
/// pinned 206-cue / 554-take sound bank manifest immediately (`SWB3-023`).
pub fn[P, M] SelunecraftAudioEngine::new(
  audio_port : P,
  media_port : M,
  base_url~ : String = "./audio",
  decode_cache_max_bytes~ : Int = @webaudio.DEFAULT_DECODE_CACHE_MAX_BYTES,
) -> SelunecraftAudioEngine[P, M] {
  let mixer = @webaudio.WebAudioMixer::new(
    audio_port,
    decode_cache_max_bytes~,
  )
  let ost = @webaudio.OstCrossfadeDirector::new(media_port, base_volume=0.75)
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
    music_vol: 0.75,
    ambience_vol: 0.80,
    last_cue: "",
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
    step_frames: 0,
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
    self.master_vol * self.music_vol
  }
  self.mixer.set_live_sfx_volume(eff_sfx)
  self.mixer.set_live_ambient_volume(eff_amb)
  self.ost.set_volume(eff_music, self.mixer.current_time_sec())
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
  music~ : Double = 0.75,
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
  self.music_vol = 0.75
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
  if all_takes {
    let mut queued = 0
    for take in cue.takes {
      if !take.audition_flag {
        handles.push(
          self.mixer.fetch_and_decode_take(
            take.take_id,
            self.take_url(take),
            on_done,
          ),
        )
        queued = queued + 1
      }
    }
    if queued == 0 {
      for take in cue.takes {
        handles.push(
          self.mixer.fetch_and_decode_take(
            take.take_id,
            self.take_url(take),
            on_done,
          ),
        )
      }
    }
  } else {
    match first_preferred_take(cue) {
      Some(take) =>
        handles.push(
          self.mixer.fetch_and_decode_take(
            take.take_id,
            self.take_url(take),
            on_done,
          ),
        )
      None => ()
    }
  }
  handles
}

///|
/// Kicks off non-blocking URL fetch+decode for the 29 core gameplay & ambient
/// cues (`Claude P0-1`), returning the number of takes queued or already cached.
pub fn[P : @webaudio.WebAudioPort, M] SelunecraftAudioEngine::preload_core_takes(
  self : SelunecraftAudioEngine[P, M],
) -> Int {
  let mut count = 0
  for cue_id in sfx_v3_core_preload_cues {
    match self.mixer.lookup_cue(cue_id) {
      Some(cue) =>
        match first_preferred_take(cue) {
          Some(take) => {
            let _ = self.mixer.fetch_and_decode_take(
              take.take_id,
              self.take_url(take),
              fn(_) { () },
            )
            count = count + 1
          }
          None => ()
        }
      None => ()
    }
  }
  count
}

///|
/// Unlocks the single session AudioContext on trusted user gesture, initializes
/// both streaming OST HTMLMediaElement decks (`SWB3-022`, `SWB3-078`), pushes
/// live volumes, and optionally preloads the 29 core `./audio/sfx_v3/...` MP3s.
pub fn[P : @webaudio.WebAudioPort, M : @webaudio.MediaDeckPort] SelunecraftAudioEngine::unlock(
  self : SelunecraftAudioEngine[P, M],
  trusted_gesture : Bool,
  preload_core~ : Bool = true,
  on_done : (Result[@webaudio.AudioContextPhase, @webaudio.AudioError]) -> Unit,
) -> Unit {
  self.mixer.unlock_with_gesture(trusted_gesture, fn(res) {
    match res {
      Ok(phase) => {
        match self.mixer.context_handle() {
          Some(ctx) => {
            let _ = self.ost.init_decks(ctx)
          }
          None => ()
        }
        self.push_live_volumes()
        if preload_core {
          let _ = self.preload_core_takes()
        }
        on_done(Ok(phase))
      }
      Err(e) => on_done(Err(e))
    }
  })
}

///|
pub fn[P : @webaudio.WebAudioPort, M] SelunecraftAudioEngine::suspend(
  self : SelunecraftAudioEngine[P, M],
  on_done : (Result[@webaudio.AudioContextPhase, @webaudio.AudioError]) -> Unit,
) -> Unit {
  self.mixer.suspend(on_done)
}

///|
/// Updates the floating-origin 64-bit listener pose (`SWB3-029`).
/// Matches `src/physics/physics.mbt` forward `(sin(yaw)*cos(pitch), sin(pitch), cos(yaw)*cos(pitch))`.
pub fn[P : @webaudio.WebAudioPort, M] SelunecraftAudioEngine::set_listener_pose(
  self : SelunecraftAudioEngine[P, M],
  x : Double,
  y : Double,
  z : Double,
  yaw : Double,
  pitch : Double,
) -> Unit {
  let cp = @math.cos(pitch)
  let fx = @math.sin(yaw) * cp
  let fy = @math.sin(pitch)
  let fz = @math.cos(yaw) * cp
  self.mixer.set_listener_pose({
    pos: { x, y, z },
    forward: { x: fx, y: fy, z: fz },
    up: { x: 0.0, y: 1.0, z: 0.0 },
  })
}

///|
pub fn[P : @webaudio.WebAudioPort, M] SelunecraftAudioEngine::preload_take(
  self : SelunecraftAudioEngine[P, M],
  take_id : String,
  encoded_bytes : Bytes,
  on_done : (Result[@webaudio.BufferHandle, @webaudio.AudioError]) -> Unit,
) -> @webaudio.AbortHandle {
  self.mixer.decode_take(take_id, encoded_bytes, on_done)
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
  let dec = self.mixer.play({
    cue_id: canonical,
    emitter_id,
    now_ms,
    gain_scale,
    playback_rate,
    world_pos: pos,
    bypass_cooldown,
    priority_override,
  })
  match dec {
    Admitted(_, take_id, _) => {
      self.last_cue = canonical
      self.last_take_id = take_id
      // Lazily warm one sibling take for smooth round-robin variation
      match self.mixer.lookup_cue(canonical) {
        Some(cue) =>
          match next_undecoded_take(self.mixer, cue) {
            Some(next_t) => {
              let _ = self.mixer.fetch_and_decode_take(
                next_t.take_id,
                self.take_url(next_t),
                fn(_) { () },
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
              let _ = self.mixer.fetch_and_decode_take(
                first_t.take_id,
                self.take_url(first_t),
                fn(_) { () },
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
pub fn[P : @webaudio.WebAudioPort, M] SelunecraftAudioEngine::play_ui_click(
  self : SelunecraftAudioEngine[P, M],
  now_ms : Double,
) -> @webaudio.VoiceAdmitDecision {
  // Unity scale (`1.0`, zero x1.45 boost per RC2/RC3 mastering rules)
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
/// Routes high-level combat gameplay outcomes (`SWB3-031`):
/// - `PlayerMeleeHit` -> `combat_swing` + `fx.combat.contact` (NEVER `act.player.hurt`)
/// - `PlayerIncomingDamage` -> `act.player.hurt`
/// - `PlayerMeleeGlance` -> `fx.combat.glance`
/// - `PlayerMeleeAirSwing` -> `combat_swing`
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
/// Starts one of the 3 persistent mastered v3 looping ambient beds (`wind` ->
/// `amb.bed.moonmeadow`, `cave` -> `amb.bed.cave_depths`, `shrine` -> `amb.shrine.hum`)
/// bound to the active world epoch (`SWB3-030`).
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
/// & decoding its `./audio/sfx_v3/...` MP3 directly (`Claude P0-1`, `SWB3-030`).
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
  self.mixer.advance_world_epoch()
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
/// Switches the active streaming OST chapter using the 4.0 s equal-power
/// HTMLMediaElement crossfade director (`SWB3-078`).
pub fn[P, M : @webaudio.MediaDeckPort] SelunecraftAudioEngine::switch_ost_track(
  self : SelunecraftAudioEngine[P, M],
  track_id : String,
  now_sec : Double,
  on_ready : (Result[Unit, @webaudio.AudioError]) -> Unit,
) -> @webaudio.AbortHandle {
  let spec = match lookup_ost_track(track_id) {
    Some(s) => s
    None => {
      on_ready(Err(MediaDeckError("unknown OST track: " + track_id)))
      return @webaudio.AbortHandle::new(0, fn() { () })
    }
  }
  let url = self.base_url + "/ost/" + spec.filename
  let _ = self.ost_state.mark_track_rendered(spec.id)
  self.ost.switch_track(spec.id, url, spec.looping, now_sec, fn(res) {
    match res {
      Ok(_) => {
        self.active_ost_track = spec.id
        on_ready(Ok(()))
      }
      Err(e) => on_ready(Err(e))
    }
  })
}

///|
/// Zero-allocation steady-state per-frame audio step: advances active 4.0 s
/// equal-power OST crossfade curves cleanly without allocating temporary buffers.
pub fn[P, M : @webaudio.MediaDeckPort] SelunecraftAudioEngine::step_frame(
  self : SelunecraftAudioEngine[P, M],
  now_sec : Double,
) -> @webaudio.OstCrossfadeSample {
  self.step_frames = self.step_frames + 1
  let sample = self.ost.tick(now_sec)
  self.last_ost_sample = sample
  sample
}

///|
pub fn[P : @webaudio.WebAudioPort, M] SelunecraftAudioEngine::reset(
  self : SelunecraftAudioEngine[P, M],
) -> Unit {
  self.mixer.reset()
  self.last_cue = ""
  self.last_take_id = ""
}

///|
pub fn[P : @webaudio.WebAudioPort, M : @webaudio.MediaDeckPort] SelunecraftAudioEngine::dispose(
  self : SelunecraftAudioEngine[P, M],
) -> Unit {
  self.ost.dispose()
  self.mixer.dispose()
  self.active_ost_track = ""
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
