///|
/// BachBit v2 Living Timbre, Tactile Physical Modeling & Persistent Percussion Pool Core
/// (`BB2-012`, `BB2-013`, `BB2-014`). Pure MoonBit 1.0 RC1, zero breaking changes to v1.

///|
pub const V2_MAX_TRACKS : Int32 = 32

///|
pub const V2_CTR_BLOCK : Int32 = 16

///|
/// Rich per-event specification for BachBit v2 living rendering (mirrors Score/DSL v2 EventV2).
#derive(Eq, Debug)
pub(all) struct EngineEventV2 {
  onset_sec : Double
  dur_sec : Double
  midi : Double
  velocity : Double
  gain : Double
  pan : Double
  lpf : Double
  hpf : Double
  resonance : Double
  fm : Double
  fmh : Double
  wt_pos : Double
  vibrato_depth : Double
  vibrato_delay_ms : Double
  glide_sec : Double
  synth : String
  ftype : String
  sample_name : String
  stage_plane : @score.DepthPlane
  body_preset : String
  exciter_kind : String
  coupled : Bool
  mod_preset : String
  vintage : Double
  room : Double
  rt60 : Double
  delay : Double
  delayfb : Double
  chorus : Double
  cut_group : Int32
  orbit : Int32
  track_id : Int32
  bar_index : Int32
  attack : Double
  decay : Double
  sustain : Double
  release : Double
  drive : Double
  mpe_bend : Double
  mpe_slide : Double
  mpe_pressure : Double
}

///|
/// Construct an `EngineEventV2` with musical defaults for concise score/DSL/test assembly.
pub fn EngineEventV2::default(
  onset_sec~ : Double,
  dur_sec~ : Double,
  midi~ : Double,
  synth? : String = "saw",
  velocity? : Double = 0.8,
  gain? : Double = 0.8,
  pan? : Double = 0.5,
  lpf? : Double = 3600.0,
  hpf? : Double = 0.0,
  resonance? : Double = 0.28,
  fm? : Double = 0.0,
  fmh? : Double = 2.0,
  wt_pos? : Double = 0.25,
  vibrato_depth? : Double = 0.0,
  vibrato_delay_ms? : Double = 180.0,
  glide_sec? : Double = 0.0,
  ftype? : String = "svf",
  sample_name? : String = "",
  stage_plane? : @score.DepthPlane = @score.DepthPlane::Midground,
  body_preset? : String = "",
  exciter_kind? : String = "",
  coupled? : Bool = true,
  mod_preset? : String = "",
  vintage? : Double = 0.25,
  room? : Double = 0.3,
  rt60? : Double = 2.4,
  delay? : Double = 0.0,
  delayfb? : Double = 0.3,
  chorus? : Double = 0.0,
  cut_group? : Int32 = -1,
  orbit? : Int32 = 1,
  track_id? : Int32 = 0,
  bar_index? : Int32 = 0,
  attack? : Double = 0.012,
  decay? : Double = 0.22,
  sustain? : Double = 0.65,
  release? : Double = 0.32,
  drive? : Double = 0.0,
  mpe_bend? : Double = 0.0,
  mpe_slide? : Double = 0.0,
  mpe_pressure? : Double = 0.0,
) -> EngineEventV2 {
  {
    onset_sec,
    dur_sec,
    midi,
    velocity,
    gain,
    pan,
    lpf,
    hpf,
    resonance,
    fm,
    fmh,
    wt_pos,
    vibrato_depth,
    vibrato_delay_ms,
    glide_sec,
    synth,
    ftype,
    sample_name,
    stage_plane,
    body_preset,
    exciter_kind,
    coupled,
    mod_preset,
    vintage,
    room,
    rt60,
    delay,
    delayfb,
    chorus,
    cut_group,
    orbit,
    track_id,
    bar_index,
    attack,
    decay,
    sustain,
    release,
    drive,
    mpe_bend,
    mpe_slide,
    mpe_pressure,
  }
}

///|
/// Master rendering & 3D soundstage configuration for `render_v2_events`.
#derive(Eq, Debug)
pub(all) struct RenderV2Config {
  sample_rate : Double
  bpm : Double
  beats_per_bar : Double
  total_bars : Int32
  tail_sec : Double
  max_polyphony : Int32
  seed : UInt64
  tuning : String
  room_preset : @fx.RoomSpacePreset
  hall_rt60 : Double
  tape_amount : Double
  sympathetic_db : Double
  sympathetic_chord_hz : Array[Double]
  master_ceiling_db : Double
  master_drive : Double
  track_curves : Array[(Int32, Array[@score.AutoCurve])]
  musicality_profile : @qa.MusicalityProfile
}

///|
pub fn RenderV2Config::default() -> RenderV2Config {
  {
    sample_rate: 48000.0,
    bpm: 120.0,
    beats_per_bar: 4.0,
    total_bars: 4,
    tail_sec: 1.8,
    max_polyphony: 48,
    seed: 0xBACC_B172_0000_0001UL,
    tuning: "12edo",
    room_preset: @fx.RoomSpacePreset::ConcertHall,
    hall_rt60: 2.5,
    tape_amount: 0.35,
    sympathetic_db: -24.0,
    sympathetic_chord_hz: [146.83, 174.61, 220.0, 293.66, 349.23, 440.0],
    master_ceiling_db: -1.0,
    master_drive: 0.2,
    track_curves: [],
    musicality_profile: @qa.MusicalityProfile::ClassicalContrapuntal,
  }
}

///|
/// Full stereo output + Dual-Domain QA v1/v2 metrics returned by `render_v2_events`.
pub(all) struct RenderV2Result {
  buffer : @rt.StereoBuffer
  wav_pcm16 : Bytes
  qa : @qa.AudioQaReport
  loudness : @samp.LoudnessReport
  musicality : @qa.MusicalityReport
  voices_triggered : Int32
  poly_peak : Int32
  subdry_wet_energy : Double
  checksum_pcm16 : UInt64
}

///|
/// Prebuilt mipmapped 2D wavetable preset cache shared across all voices in one render.
priv struct V2WavetableCache {
  warm_analog : @synth.WavetableSet
  formant_choir : @synth.WavetableSet
  glass_bell : @synth.WavetableSet
  brass_morph : @synth.WavetableSet
}

///|
fn V2WavetableCache::new() -> V2WavetableCache {
  {
    warm_analog: @synth.WavetableSet::preset(
      @synth.WavetablePreset::WarmAnalog,
      table_size=256,
      num_levels=8,
    ),
    formant_choir: @synth.WavetableSet::preset(
      @synth.WavetablePreset::FormantChoir,
      table_size=256,
      num_levels=8,
    ),
    glass_bell: @synth.WavetableSet::preset(
      @synth.WavetablePreset::GlassBell,
      table_size=256,
      num_levels=8,
    ),
    brass_morph: @synth.WavetableSet::preset(
      @synth.WavetablePreset::BrassMorph,
      table_size=256,
      num_levels=8,
    ),
  }
}

///|
fn v2_clamp(x : Double, lo : Double, hi : Double) -> Double {
  if x < lo {
    lo
  } else if x > hi {
    hi
  } else {
    x
  }
}

///|
fn v2_sanitize(x : Double) -> Double {
  if x.is_nan() || x.is_inf() {
    0.0
  } else if x.abs() < 1.0e-24 {
    0.0
  } else {
    x
  }
}

///|
fn v2_to_fx_plane(plane : @score.DepthPlane) -> @fx.StagePlane {
  match plane {
    @score.DepthPlane::SubDry => @fx.StagePlane::SubDry
    @score.DepthPlane::Foreground => @fx.StagePlane::Foreground
    @score.DepthPlane::Midground => @fx.StagePlane::Midground
    @score.DepthPlane::Background => @fx.StagePlane::Background
  }
}

///|
fn v2_is_percussion_or_modal(synth : String) -> Bool {
  match synth {
    "bd" | "kick" | "sn" | "snare" | "hh" | "hat" | "ch" | "oh" | "cp" | "clap" =>
      true
    "marimba" | "vibraphone" | "bell" | "steeldrum" | "woodblock" => true
    _ => false
  }
}

///|
fn v2_is_acoustic_string(synth : String) -> Bool {
  match synth {
    "pluck" | "harp" | "lute" | "piano" | "felt" | "cello" | "flute" => true
    _ => false
  }
}

///|
fn v2_resolve_body_preset(
  body_preset : String,
  synth : String,
) -> @phys.BodyPreset {
  match body_preset {
    "felt" | "upright" | "felt_upright" => @phys.BodyPreset::FeltUprightPiano
    "grand" | "piano" | "concert_grand" => @phys.BodyPreset::ConcertGrandBoard
    "guitar" | "lute" | "classical_guitar" => @phys.BodyPreset::ClassicalGuitar
    "cello" | "strings" | "cello_body" => @phys.BodyPreset::CelloBody
    "wood" | "box" | "intimate_wood" => @phys.BodyPreset::IntimateWoodBox
    _ =>
      match synth {
        "felt" => @phys.BodyPreset::FeltUprightPiano
        "piano" | "harp" => @phys.BodyPreset::ConcertGrandBoard
        "cello" => @phys.BodyPreset::CelloBody
        "flute" => @phys.BodyPreset::IntimateWoodBox
        _ => @phys.BodyPreset::ClassicalGuitar
      }
  }
}

///|
fn v2_resolve_exciter_kind(
  exciter_kind : String,
  synth : String,
) -> @phys.ExciterKind {
  match exciter_kind {
    "plectrum" | "pluck" => @phys.ExciterKind::Plectrum
    "hammer" | "felt" | "felt_hammer" => @phys.ExciterKind::FeltHammer
    "bow" | "bow_stick_slip" => @phys.ExciterKind::BowStickSlip
    "breath" | "chiff" | "breath_chiff" => @phys.ExciterKind::BreathChiff
    _ =>
      match synth {
        "piano" | "felt" => @phys.ExciterKind::FeltHammer
        "cello" => @phys.ExciterKind::BowStickSlip
        "flute" => @phys.ExciterKind::BreathChiff
        _ => @phys.ExciterKind::Plectrum
      }
  }
}

///|
fn v2_resolve_modal_preset(synth : String) -> @phys.ModalPreset {
  match synth {
    "vibraphone" => @phys.ModalPreset::Vibraphone
    "bell" => @phys.ModalPreset::Bell
    "steeldrum" => @phys.ModalPreset::SteelDrum
    "woodblock" => @phys.ModalPreset::Woodblock
    _ => @phys.ModalPreset::Marimba
  }
}

///|
fn v2_midi_to_freq(tuning : @harm.TuningTable, midi : Double) -> Double {
  let lo = midi.floor().to_int()
  let frac = midi - lo.to_double()
  let f0 = tuning.freq_hz(lo)
  if frac.abs() < 1.0e-9 {
    f0
  } else {
    let f1 = tuning.freq_hz(lo + 1)
    if f0 > 0.0 && f1 > 0.0 {
      f0 * @math.pow(f1 / f0, frac)
    } else {
      @synth.midi_to_hz(midi)
    }
  }
}

///|
/// Persistent per-track drum & modal resonator pool (`BB2-014`).
/// Instantiated ONCE per track and kept alive across all hits so consecutive
/// triggers inherit residual resonator phase/energy plus seeded +/-1.5% variation.
priv struct PersistentTrackPool {
  mut kick_active : Bool
  mut snare_active : Bool
  mut hat_active : Bool
  mut clap_active : Bool
  mut modal_active : Bool
  kick : @phys.Kick808
  snare : @phys.Snare909
  hat : @phys.HiHatMetal
  clap : @phys.Clap909
  modal : @phys.ModalBank
  mut plane : @score.DepthPlane
  mut pan : Double
  mut gain : Double
  mut delay : Double
  mut chorus : Double
  mut cut_group : Int32
  panner : @fx.ItdMicPanner
  rng : @synth.Rng
}

///|
fn PersistentTrackPool::new(
  sr : Double,
  track_id : Int32,
  seed : UInt64,
) -> PersistentTrackPool raise EngineError {
  let s32 = ((seed ^ (track_id.to_int64().reinterpret_as_uint64() * 0x9E37_79B9UL)) &
    0xFFFF_FFFFUL).to_uint()
  let s_base = if s32 == 0U { 0xCAFE_BABEU } else { s32 }
  let panner = @fx.ItdMicPanner::new(sr, max_itd_ms=0.6) catch {
    e => raise FxFailed(Debug::to_repr(e).to_string())
  }
  {
    kick_active: false,
    snare_active: false,
    hat_active: false,
    clap_active: false,
    modal_active: false,
    kick: @phys.Kick808::new(sample_rate=sr, seed=s_base),
    snare: @phys.Snare909::new(sample_rate=sr, seed=s_base ^ 0x1111_2222U),
    hat: @phys.HiHatMetal::new(sample_rate=sr, seed=s_base ^ 0x3333_4444U),
    clap: @phys.Clap909::new(sample_rate=sr, seed=s_base ^ 0x5555_6666U),
    modal: @phys.ModalBank::new(
      sample_rate=sr,
      preset=@phys.ModalPreset::Marimba,
      base_freq=261.63,
      seed=s_base ^ 0x7777_8888U,
    ),
    plane: @score.DepthPlane::Foreground,
    pan: 0.5,
    gain: 0.85,
    delay: 0.0,
    chorus: 0.0,
    cut_group: -1,
    panner,
    rng: @synth.Rng::new(s_base ^ 0x9999_AAAAU),
  }
}

///|
/// Trigger a hit inside the track's persistent resonator pool with organic +/-1.5% variation.
fn PersistentTrackPool::trigger_event(
  self : PersistentTrackPool,
  ev : EngineEventV2,
  freq_hz : Double,
) -> Unit {
  self.plane = ev.stage_plane
  self.pan = v2_clamp(ev.pan, 0.0, 1.0)
  self.gain = v2_clamp(ev.gain, 0.0, 2.0)
  self.delay = v2_clamp(ev.delay, 0.0, 1.0)
  self.chorus = v2_clamp(ev.chorus, 0.0, 1.0)
  self.cut_group = ev.cut_group
  let vel = v2_clamp(ev.velocity, 0.02, 1.0)
  // Seeded +/-1.5% organic micro-variation on pitch, decay, and tone/hardness
  let v_pitch = 1.0 + self.rng.bipolar() * 0.015
  let v_decay = 1.0 + self.rng.bipolar() * 0.015
  let v_tone = 1.0 + self.rng.bipolar() * 0.015
  match ev.synth {
    "bd" | "kick" => {
      self.kick_active = true
      let kf = v2_clamp(if freq_hz > 140.0 { 52.0 } else { freq_hz }, 32.0, 140.0) *
        v_pitch
      self.kick.trigger(
        vel,
        freq_hz=kf,
        decay=0.38 * v_decay,
        tone=v2_clamp(0.46 * v_tone, 0.1, 0.95),
        drive=v2_clamp(1.35 + ev.drive * 1.5, 0.8, 3.5),
      )
    }
    "sn" | "snare" => {
      self.snare_active = true
      let sf = v2_clamp(if freq_hz < 120.0 || freq_hz > 360.0 { 195.0 } else { freq_hz }, 120.0, 360.0) *
        v_pitch
      self.snare.trigger(
        vel,
        freq_hz=sf,
        decay=0.22 * v_decay,
        snappy=v2_clamp(0.72 * v_tone, 0.2, 1.0),
        tone=v2_clamp(0.55 * v_tone, 0.15, 0.95),
      )
    }
    "hh" | "hat" | "ch" | "oh" => {
      self.hat_active = true
      let is_open = ev.synth == "oh" || ev.dur_sec > 0.28
      let dec = (if is_open { 0.36 } else { 0.068 }) * v_decay
      self.hat.trigger(
        vel,
        open=is_open,
        decay=dec,
        tone=v2_clamp(0.66 * v_tone, 0.2, 0.98),
        pitch_hz=310.0 * v_pitch,
      )
    }
    "cp" | "clap" => {
      self.clap_active = true
      self.clap.trigger(
        vel,
        decay=0.24 * v_decay,
        tone=v2_clamp(0.60 * v_tone, 0.2, 0.95),
      )
    }
    _ => {
      self.modal_active = true
      let preset = v2_resolve_modal_preset(ev.synth)
      self.modal.load_preset(
        preset,
        v2_clamp(freq_hz * v_pitch, 55.0, 4800.0),
        decay_scale=v_decay,
      )
      self.modal.strike(
        vel,
        hardness=v2_clamp((0.45 + 0.5 * vel) * v_tone, 0.1, 1.0),
      )
    }
  }
}

///|
/// Tick persistent pool one sample, returning `(left, right, kick_mono)` for stage routing & ducking.
fn PersistentTrackPool::tick(
  self : PersistentTrackPool,
) -> (Double, Double, Double) {
  let mut k_sig = 0.0
  let mut sum = 0.0
  if self.kick_active {
    k_sig = v2_sanitize(self.kick.tick())
    sum = sum + k_sig
  }
  if self.snare_active {
    sum = sum + v2_sanitize(self.snare.tick())
  }
  if self.hat_active {
    sum = sum + v2_sanitize(self.hat.tick())
  }
  if self.clap_active {
    sum = sum + v2_sanitize(self.clap.tick())
  }
  if self.modal_active {
    sum = sum + v2_sanitize(self.modal.tick())
  }
  if sum == 0.0 {
    return (0.0, 0.0, 0.0)
  }
  let scaled = sum * self.gain * 0.72
  match self.plane {
    @score.DepthPlane::SubDry => (scaled, scaled, k_sig * self.gain * 0.72)
    _ => {
      let (l, r) = self.panner.tick(scaled, self.pan)
      (v2_sanitize(l), v2_sanitize(r), k_sig * self.gain * 0.72)
    }
  }
}

///|
priv struct AcousticCoupledState {
  exciter : @phys.ExciterBank
  pair : @phys.CoupledStringPair
  body : @phys.AcousticBodyResonator
  is_bowed : Bool
  mut last_str : Double
}

///|
priv struct SamplePlayState {
  sample : @samp.AudioSample
  mut pos : Double
  rate : Double
}

///|
priv enum VoiceSourceV2 {
  Osc(@synth.Oscillator)
  Super(@synth.Supersaw)
  Fm(@synth.TzfmSynth)
  Wt2D(@synth.Wavetable2DOsc)
  AcousticCoupled(AcousticCoupledState)
  AcousticSingle(
    exciter~ : @phys.ExciterBank,
    wg~ : @phys.WaveguideString,
    body~ : @phys.AcousticBodyResonator,
  )
  SamplePlay(SamplePlayState)
}

///|
priv enum VoiceFilterV2 {
  None
  Svf(@filt.ZdfSvf)
  Ladder(@filt.MoogLadder)
  Sallen(@filt.SallenKey)
  Formant(@filt.FormantBank)
}

///|
/// Living BachBit v2 melodic/harmonic voice with 16-sample CtrRate ModMatrix,
/// analog slop, 2D wavetable morphing, tactile acoustic body/coupled strings, and ITD panning.
priv struct ActiveVoiceV2 {
  mut active : Bool
  track_id : Int32
  cut_group : Int32
  stage_plane : @score.DepthPlane
  release_frame : Int64
  mut released : Bool
  mut steal_frames_left : Int32
  steal_fade_total : Int32
  base_freq_hz : Double
  mut cur_freq_hz : Double
  glide_coeff : Double
  velocity : Double
  mut base_gain : Double
  mut base_pan : Double
  mut base_lpf : Double
  mut base_res : Double
  mut base_wt_pos : Double
  mut base_fm : Double
  fm_ratio : Double
  delay_send : Double
  chorus_send : Double
  source : VoiceSourceV2
  filter_l : VoiceFilterV2
  filter_r : VoiceFilterV2
  hpf_l : @filt.ZdfSvf?
  hpf_r : @filt.ZdfSvf?
  shaper_l : @synth.AdaaTanh?
  shaper_r : @synth.AdaaTanh?
  amp_env : @synth.AdsrEnv
  filt_env : @synth.AdsrEnv
  fm_env : @synth.MsegEnv
  slop : @synth.VoiceAnalogSlop
  mod_matrix : @synth.ModMatrix
  mod_state : @synth.ModState
  lfo0 : @synth.EnvelopedLfo
  lfo1 : @synth.EnvelopedLfo
  drift : @synth.DriftLfo
  chaos : @synth.LorenzChaos
  mpe : @synth.MpeVoiceMod
  panner : @fx.ItdMicPanner
}

///|
fn make_voice_filter_v2(
  ftype : String,
  sr : Double,
  cutoff : Double,
  res : Double,
  drive : Double,
) -> VoiceFilterV2 {
  let c = v2_clamp(cutoff, 30.0, sr * 0.44)
  let r = v2_clamp(res, 0.0, 3.6)
  match ftype {
    "none" | "bypass" => VoiceFilterV2::None
    "ladder" | "moog" =>
      VoiceFilterV2::Ladder(
        @filt.MoogLadder::new(
          sr~,
          cutoff_hz=c,
          resonance=v2_clamp(r, 0.0, 3.6),
          drive=1.0 + v2_clamp(drive, 0.0, 4.0) * 0.35,
        ),
      )
    "sallenkey" | "ms20" =>
      VoiceFilterV2::Sallen(
        @filt.SallenKey::new(
          sr~,
          cutoff_hz=c,
          resonance=v2_clamp(r * 0.55, 0.0, 1.9),
          drive=1.0 + v2_clamp(drive, 0.0, 4.0) * 0.3,
        ),
      )
    "formant" | "vowel" =>
      VoiceFilterV2::Formant(
        @filt.FormantBank::new(sr~, vowel=@filt.VowelPreset::A),
      )
    "hp" | "highpass" =>
      VoiceFilterV2::Svf(
        @filt.ZdfSvf::new(
          sr~,
          cutoff_hz=c,
          q=v2_clamp(0.707 + r * 0.8, 0.5, 8.0),
          mode=@filt.SvfMode::Highpass,
        ),
      )
    "bp" | "bandpass" =>
      VoiceFilterV2::Svf(
        @filt.ZdfSvf::new(
          sr~,
          cutoff_hz=c,
          q=v2_clamp(0.707 + r * 0.85, 0.5, 8.0),
          mode=@filt.SvfMode::Bandpass,
        ),
      )
    "notch" =>
      VoiceFilterV2::Svf(
        @filt.ZdfSvf::new(
          sr~,
          cutoff_hz=c,
          q=v2_clamp(0.707 + r * 0.8, 0.5, 8.0),
          mode=@filt.SvfMode::Notch,
        ),
      )
    _ =>
      VoiceFilterV2::Svf(
        @filt.ZdfSvf::new(
          sr~,
          cutoff_hz=c,
          q=v2_clamp(0.707 + r * 0.8, 0.5, 8.0),
          mode=@filt.SvfMode::Lowpass,
        ),
      )
  }
}

///|
fn tick_voice_filter_v2(
  flt : VoiceFilterV2,
  x : Double,
  cutoff_hz : Double,
  res : Double,
  wt_morph : Double,
) -> Double {
  let r = v2_clamp(res, 0.0, 3.6)
  match flt {
    VoiceFilterV2::None => x
    VoiceFilterV2::Svf(svf) =>
      svf.tick_fm(x, cutoff_hz~, q=v2_clamp(0.707 + r * 0.8, 0.5, 8.0))
    VoiceFilterV2::Ladder(lad) =>
      lad.tick_fm(x, cutoff_hz~, resonance=v2_clamp(r, 0.0, 3.6))
    VoiceFilterV2::Sallen(sk) =>
      sk.tick_fm(x, cutoff_hz~, resonance=v2_clamp(r * 0.55, 0.0, 1.9))
    VoiceFilterV2::Formant(fb) => {
      fb.set_morph(
        a=@filt.VowelPreset::A,
        b=@filt.VowelPreset::O,
        mix=v2_clamp(wt_morph, 0.0, 1.0),
      )
      fb.tick(x)
    }
  }
}

///|
fn build_mod_matrix_v2(ev : EngineEventV2) -> @synth.ModMatrix {
  let preset_name = if ev.mod_preset != "" {
    ev.mod_preset
  } else {
    match ev.synth {
      "pad" | "choir" | "supersaw" => "pad"
      "tzfm" | "glass" => "bell"
      "saw" | "square" | "pulse" if ev.stage_plane == @score.DepthPlane::SubDry =>
        "bass"
      "wavetable" | "brass" | "saw" | "square" | "pulse" | "triangle" => "lead"
      _ => "none"
    }
  }
  let m = match preset_name {
    "lead" => @synth.ModMatrix::preset_analog_lead()
    "bass" => @synth.ModMatrix::preset_bass_punch()
    "pad" => @synth.ModMatrix::preset_evolving_pad()
    "bell" => @synth.ModMatrix::preset_fm_bell()
    _ => @synth.ModMatrix::new()
  }
  // Wire delayed vibrato Lfo0 -> PitchCents if event requests explicit vibrato
  if ev.vibrato_depth > 0.0 {
    let _ = m.add_slot(
      source=@synth.ModSource::Lfo0,
      target=@synth.ModTarget::PitchCents,
      depth=ev.vibrato_depth,
    )
  }
  // Ensure 2D wavetable presets have continuous timbral morphing across held notes
  match ev.synth {
    "wavetable" | "choir" | "glass" | "brass" | "pad" => {
      let _ = m.add_slot(
        source=@synth.ModSource::Lfo1,
        target=@synth.ModTarget::WavetablePos,
        depth=0.24,
      )
      let _ = m.add_slot(
        source=@synth.ModSource::EnvFilter,
        target=@synth.ModTarget::WavetablePos,
        depth=0.22,
      )
    }
    _ => ()
  }
  // Wire live MPE Slide -> CutoffOctaves and Pressure -> CutoffOctaves/GainDb
  if ev.mpe_slide > 0.001 {
    let _ = m.add_slot(
      source=@synth.ModSource::MpeSlide,
      target=@synth.ModTarget::CutoffOctaves,
      depth=1.5,
    )
  }
  if ev.mpe_pressure > 0.001 {
    let _ = m.add_slot(
      source=@synth.ModSource::MpePressure,
      target=@synth.ModTarget::CutoffOctaves,
      depth=1.2,
    )
  }
  m
}

///|
fn spawn_voice_v2(
  ev : EngineEventV2,
  onset_frame : Int64,
  sr : Double,
  tuning : @harm.TuningTable,
  wt_cache : V2WavetableCache,
  voice_seed : UInt32,
  prev_track_freq : Double,
) -> ActiveVoiceV2 raise EngineError {
  let raw_freq = v2_midi_to_freq(tuning, ev.midi + ev.mpe_bend)
  let slop = @synth.VoiceAnalogSlop::new(
    vintage=v2_clamp(ev.vintage, 0.0, 1.0),
    seed=voice_seed,
  )
  let target_freq = v2_clamp(raw_freq * slop.pitch_ratio(), 16.0, sr * 0.44)
  let start_freq = if ev.glide_sec > 0.0005 && prev_track_freq > 16.0 {
    prev_track_freq
  } else {
    target_freq
  }
  let glide_coeff = if ev.glide_sec > 0.0005 {
    1.0 - @math.exp(-1.0 / (ev.glide_sec * sr))
  } else {
    1.0
  }
  let vel = v2_clamp(ev.velocity, 0.02, 1.0)
  // Velocity-to-attack: louder hits speak faster, softer hits bloom gently
  let vel_atk_scale = 1.35 - 0.65 * vel
  let atk = v2_clamp(ev.attack * vel_atk_scale * slop.env_time_mul, 0.001, 4.0)
  let dec = v2_clamp(ev.decay * slop.env_time_mul, 0.005, 8.0)
  let sus = v2_clamp(ev.sustain, 0.0, 1.0)
  let rel = v2_clamp(ev.release * slop.env_time_mul, 0.015, 8.0)
  let is_ac = v2_is_acoustic_string(ev.synth)

  let amp_env = @synth.AdsrEnv::new(
    attack=if is_ac { 0.0015 } else { atk },
    decay=if is_ac { 0.45 } else { dec },
    sustain=if is_ac { 0.92 } else { sus },
    release=if is_ac { v2_clamp(ev.release, 0.18, 4.0) } else { rel },
    curve=@synth.EnvCurve::Exponential,
  )
  amp_env.note_on(velocity=vel)

  let filt_env = @synth.AdsrEnv::new(
    attack=v2_clamp(atk * 0.8, 0.002, 2.0),
    decay=v2_clamp(dec * 1.25, 0.02, 4.0),
    sustain=0.22,
    release=v2_clamp(rel * 0.9, 0.02, 4.0),
    curve=@synth.EnvCurve::Exponential,
  )
  filt_env.note_on(velocity=vel)

  let fm_env = @synth.MsegEnv::dx7_fm_decay(
    attack_sec=v2_clamp(atk * 0.5, 0.002, 0.5),
    decay1_sec=v2_clamp(dec * 0.8, 0.04, 1.5),
    decay2_sec=v2_clamp(dec * 2.4, 0.15, 4.0),
    release_sec=v2_clamp(rel, 0.05, 2.5),
  )
  fm_env.note_on(velocity=vel)

  let fm_idx = if ev.fm > 0.0 {
    ev.fm
  } else if ev.synth == "tzfm" {
    1.8
  } else {
    0.0
  }
  let fm_rat = if ev.fmh > 0.05 { ev.fmh } else { 2.0 }

  let source : VoiceSourceV2 = match ev.synth {
    "sine" =>
      VoiceSourceV2::Osc(
        @synth.Oscillator::new(@synth.Waveform::Sine, seed=voice_seed),
      )
    "saw" =>
      VoiceSourceV2::Osc(
        @synth.Oscillator::new(@synth.Waveform::PolyBlepSaw, seed=voice_seed),
      )
    "square" | "pulse" =>
      VoiceSourceV2::Osc(
        @synth.Oscillator::new(
          @synth.Waveform::PolyBlepPulse(0.5),
          seed=voice_seed,
        ),
      )
    "triangle" =>
      VoiceSourceV2::Osc(
        @synth.Oscillator::new(
          @synth.Waveform::PolyBlampTriangle,
          seed=voice_seed,
        ),
      )
    "supersaw" =>
      VoiceSourceV2::Super(
        @synth.Supersaw::new(
          detune=0.32,
          mix=0.72,
          spread=0.82,
          seed=voice_seed,
        ),
      )
    "tzfm" => {
      let fm = @synth.TzfmSynth::new(mode=@synth.FmMode::TzLinearFm)
      fm.set_op(0, ratio=1.0, level=1.0, out_gain=1.0)
      fm.set_op(1, ratio=fm_rat, level=1.0, feedback=0.14, out_gain=0.0)
      fm.set_op(2, ratio=fm_rat * 1.5, level=0.45, feedback=0.0, out_gain=0.0)
      fm.set_mod(src=1, dst=0, amount=fm_idx * (0.45 + 0.55 * vel))
      fm.set_mod(src=2, dst=1, amount=0.35 * vel)
      VoiceSourceV2::Fm(fm)
    }
    "wavetable" | "pad" =>
      VoiceSourceV2::Wt2D(
        @synth.Wavetable2DOsc::new(wt_cache.warm_analog, use_hermite=true),
      )
    "choir" =>
      VoiceSourceV2::Wt2D(
        @synth.Wavetable2DOsc::new(wt_cache.formant_choir, use_hermite=true),
      )
    "glass" =>
      VoiceSourceV2::Wt2D(
        @synth.Wavetable2DOsc::new(wt_cache.glass_bell, use_hermite=true),
      )
    "brass" =>
      VoiceSourceV2::Wt2D(
        @synth.Wavetable2DOsc::new(wt_cache.brass_morph, use_hermite=true),
      )
    "pluck" | "harp" | "lute" | "piano" | "felt" | "cello" | "flute" => {
      let body_p = v2_resolve_body_preset(ev.body_preset, ev.synth)
      let exc_k = v2_resolve_exciter_kind(ev.exciter_kind, ev.synth)
      let exciter = @phys.ExciterBank::new(
        sample_rate=sr,
        kind=exc_k,
        seed=voice_seed,
      )
      let hardness = match ev.synth {
        "felt" => v2_clamp(0.28 + 0.35 * vel, 0.15, 0.7)
        "piano" => v2_clamp(0.45 + 0.50 * vel, 0.2, 0.98)
        "cello" => v2_clamp(0.4 + 0.45 * vel, 0.2, 0.95)
        "flute" => v2_clamp(0.35 + 0.4 * vel, 0.15, 0.85)
        _ => v2_clamp(0.35 + 0.60 * vel, 0.15, 0.98)
      }
      exciter.trigger(vel, hardness~)
      let body = @phys.AcousticBodyResonator::new(
        sample_rate=sr,
        preset=body_p,
        dry_mix=0.30,
        body_mix=0.70,
      )
      if ev.coupled {
        let gamma = match ev.synth {
          "felt" => 0.014
          "piano" => 0.010
          "harp" => 0.012
          "cello" => 0.006
          "flute" => 0.004
          _ => 0.009
        }
        let det = match ev.synth {
          "felt" | "piano" => 1.6
          "harp" => 1.1
          _ => 0.8
        }
        let pair = @phys.CoupledStringPair::new(
          sample_rate=sr,
          max_delay=4096,
          detune_cents=det,
          gamma~,
        )
        let damp = match ev.synth {
          "piano" | "harp" => 0.9965
          "felt" => 0.994
          "cello" | "flute" => 0.995
          _ => 0.995
        }
        pair.note_on(target_freq, vel, damping=damp)
        VoiceSourceV2::AcousticCoupled({
          exciter,
          pair,
          body,
          is_bowed: exc_k == @phys.ExciterKind::BowStickSlip,
          last_str: 0.0,
        })
      } else {
        let wg = @phys.WaveguideString::new(
          sample_rate=sr,
          max_delay=4096,
          seed=voice_seed,
        )
        wg.pluck(target_freq, velocity=vel, pluck_pos=0.28)
        VoiceSourceV2::AcousticSingle(exciter~, wg~, body~)
      }
    }
    "sample" => {
      let cls = @samp.classify_asset(
        if ev.sample_name == "" { "piano" } else { ev.sample_name },
      )
      let sample = @samp.render_fallback_sample(
        cls,
        target_freq,
        v2_clamp(ev.dur_sec + rel, 0.12, 4.0),
        sr.to_int(),
      )
      VoiceSourceV2::SamplePlay({ sample, pos: 0.0, rate: 1.0 })
    }
    _ =>
      VoiceSourceV2::Osc(
        @synth.Oscillator::new(@synth.Waveform::PolyBlepSaw, seed=voice_seed),
      )
  }

  // Velocity-to-cutoff brightness + analog slop tolerance
  let base_lpf_raw = if ev.lpf > 20.0 {
    ev.lpf
  } else if is_ac {
    12000.0
  } else {
    3800.0
  }
  let base_lpf = v2_clamp(
    base_lpf_raw * (0.55 + 0.65 * vel) * slop.cutoff_mul,
    60.0,
    sr * 0.44,
  )
  let base_res = v2_clamp(ev.resonance, 0.0, 3.6)
  let flt_kind = if is_ac && ev.ftype == "svf" && ev.lpf <= 20.0 {
    "none"
  } else {
    ev.ftype
  }
  let filter_l = make_voice_filter_v2(flt_kind, sr, base_lpf, base_res, ev.drive)
  let filter_r = make_voice_filter_v2(flt_kind, sr, base_lpf, base_res, ev.drive)
  let hpf_l = if ev.hpf > 25.0 {
    Some(
      @filt.ZdfSvf::new(
        sr~,
        cutoff_hz=v2_clamp(ev.hpf, 25.0, sr * 0.35),
        q=0.707,
        mode=@filt.SvfMode::Highpass,
      ),
    )
  } else {
    None
  }
  let hpf_r = if ev.hpf > 25.0 {
    Some(
      @filt.ZdfSvf::new(
        sr~,
        cutoff_hz=v2_clamp(ev.hpf, 25.0, sr * 0.35),
        q=0.707,
        mode=@filt.SvfMode::Highpass,
      ),
    )
  } else {
    None
  }
  let shaper_l = if ev.drive > 0.01 {
    Some(
      @synth.AdaaTanh::new(
        order=@synth.AdaaOrder::First,
        drive=1.0 + v2_clamp(ev.drive, 0.0, 1.0) * 4.0,
      ),
    )
  } else {
    None
  }
  let shaper_r = if ev.drive > 0.01 {
    Some(
      @synth.AdaaTanh::new(
        order=@synth.AdaaOrder::First,
        drive=1.0 + v2_clamp(ev.drive, 0.0, 1.0) * 4.0,
      ),
    )
  } else {
    None
  }

  let mod_matrix = build_mod_matrix_v2(ev)
  let mod_state = @synth.ModState::new(up_tau=0.008, down_tau=0.022)
  mod_state.set_keytrack_midi(ev.midi)
  mod_state.set_source(@synth.ModSource::Velocity, vel)
  mod_state.set_source(@synth.ModSource::VoiceRandom, slop.voice_random)

  let lfo0 = @synth.EnvelopedLfo::new(
    shape=@synth.LfoShape::Sine,
    rate_hz=5.35,
    delay_sec=v2_clamp(ev.vibrato_delay_ms / 1000.0, 0.0, 2.0),
    fade_in_sec=0.22,
    phase_rand=0.2,
    seed=voice_seed ^ 0x1234_5678U,
  )
  let lfo1 = @synth.EnvelopedLfo::new(
    shape=@synth.LfoShape::Perlin,
    rate_hz=0.55,
    delay_sec=0.0,
    fade_in_sec=0.08,
    phase_rand=1.0,
    seed=voice_seed ^ 0x8765_4321U,
  )
  let drift = @synth.DriftLfo::new(
    alpha=0.006,
    nonzero_init=true,
    seed=voice_seed ^ 0x2468_ACE0U,
  )
  let chaos = @synth.LorenzChaos::new(
    rate_hz=0.85,
    seed=voice_seed ^ 0x1357_9BDFU,
  )
  let mpe = @synth.MpeVoiceMod::new(0, pitch_bend_range=48.0)
  mpe.note_on(ev.midi, vel)
  mpe.set_pitch_bend(v2_clamp(ev.mpe_bend / 48.0, -1.0, 1.0))
  mpe.set_slide_cc74(v2_clamp(ev.mpe_slide, 0.0, 1.0))
  mpe.set_pressure(v2_clamp(ev.mpe_pressure, 0.0, 1.0))

  let panner = @fx.ItdMicPanner::new(sr, max_itd_ms=0.65) catch {
    e => raise FxFailed(Debug::to_repr(e).to_string())
  }
  let dur_frames = (v2_clamp(ev.dur_sec, 0.015, 32.0) * sr).to_int64()
  let base_pan = v2_clamp(ev.pan + slop.pan_offset, 0.02, 0.98)

  {
    active: true,
    track_id: ev.track_id,
    cut_group: ev.cut_group,
    stage_plane: ev.stage_plane,
    release_frame: onset_frame + dur_frames,
    released: false,
    steal_frames_left: 0,
    steal_fade_total: (sr * 0.008).to_int(),
    base_freq_hz: target_freq,
    cur_freq_hz: start_freq,
    glide_coeff,
    velocity: vel,
    base_gain: v2_clamp(ev.gain, 0.0, 2.0),
    base_pan,
    base_lpf,
    base_res,
    base_wt_pos: v2_clamp(ev.wt_pos, 0.0, 1.0),
    base_fm: fm_idx,
    fm_ratio: fm_rat,
    delay_send: v2_clamp(ev.delay, 0.0, 1.0),
    chorus_send: v2_clamp(ev.chorus, 0.0, 1.0),
    source,
    filter_l,
    filter_r,
    hpf_l,
    hpf_r,
    shaper_l,
    shaper_r,
    amp_env,
    filt_env,
    fm_env,
    slop,
    mod_matrix,
    mod_state,
    lfo0,
    lfo1,
    drift,
    chaos,
    mpe,
    panner,
  }
}

///|
/// Control-rate (`CTR_BLOCK_FRAMES = 16`) modulation update for one living voice.
fn ActiveVoiceV2::eval_control_block(
  self : ActiveVoiceV2,
  sr : Double,
  cps : Double,
  track_lpf : Double?,
  track_pan : Double?,
  track_gain : Double?,
  track_wt : Double?,
  track_fm : Double?,
  track_res : Double?,
  track_macros : FixedArray[Double],
) -> Unit {
  let dt_sec = V2_CTR_BLOCK.to_double() / sr
  match track_lpf {
    Some(v) =>
      self.base_lpf = v2_clamp(
        v * (0.6 + 0.55 * self.velocity) * self.slop.cutoff_mul,
        40.0,
        sr * 0.44,
      )
    None => ()
  }
  match track_pan {
    Some(v) => self.base_pan = v2_clamp(v + self.slop.pan_offset, 0.02, 0.98)
    None => ()
  }
  match track_gain {
    Some(v) => self.base_gain = v2_clamp(v, 0.0, 2.0)
    None => ()
  }
  match track_wt {
    Some(v) => self.base_wt_pos = v2_clamp(v, 0.0, 1.0)
    None => ()
  }
  match track_fm {
    Some(v) => self.base_fm = v2_clamp(v, 0.0, 16.0)
    None => ()
  }
  match track_res {
    Some(v) => self.base_res = v2_clamp(v, 0.0, 3.6)
    None => ()
  }

  let l0 = self.lfo0.tick_block(dt_sec, cycles_per_sec=cps)
  let l1 = self.lfo1.tick_block(dt_sec, cycles_per_sec=cps)
  let dr = self.drift.tick_normalized()
  let (ch_l, ch_r) = self.chaos.tick_block(dt_sec)
  self.mpe.tick_smooth(dt_sec, tau_sec=0.015)
  let fm_lvl = self.fm_env.tick_block(dt_sec)

  self.mod_state.set_source(@synth.ModSource::EnvAmp, self.amp_env.level())
  self.mod_state.set_source(@synth.ModSource::EnvFilter, self.filt_env.level())
  self.mod_state.set_source(@synth.ModSource::EnvFm, fm_lvl)
  self.mod_state.set_source(@synth.ModSource::Lfo0, l0)
  self.mod_state.set_source(@synth.ModSource::Lfo1, l1)
  self.mod_state.set_source(@synth.ModSource::Drift, dr)
  self.mod_state.set_source(@synth.ModSource::ChaosL, ch_l)
  self.mod_state.set_source(@synth.ModSource::ChaosR, ch_r)
  self.mod_state.set_source(@synth.ModSource::Velocity, self.velocity)
  self.mod_state.set_source(@synth.ModSource::MpeSlide, self.mpe.slide())
  self.mod_state.set_source(@synth.ModSource::MpePressure, self.mpe.pressure())
  for m = 0; m < 8; m = m + 1 {
    self.mod_state.set_source(@synth.ModSource::Macro(m), track_macros[m])
  }
  self.mod_state.eval_block(
    self.mod_matrix,
    block_frames=V2_CTR_BLOCK,
    sample_rate=sr,
  )
}

///|
/// Render one audio sample from a living v2 voice, returning `(left, right, sympathetic_mono)`.
fn ActiveVoiceV2::tick(
  self : ActiveVoiceV2,
  frame : Int64,
  sr : Double,
) -> (Double, Double, Double) {
  if !self.active {
    return (0.0, 0.0, 0.0)
  }
  if !self.released && frame >= self.release_frame {
    self.amp_env.note_off()
    self.filt_env.note_off()
    self.fm_env.note_off()
    self.released = true
  }
  self.mod_state.advance_sample()
  let env_amp = self.amp_env.tick(sr)
  let _ = self.filt_env.tick(sr)
  if !self.amp_env.is_active() {
    self.active = false
    return (0.0, 0.0, 0.0)
  }

  // Smooth exponential portamento glide + ModMatrix pitch modulation
  self.cur_freq_hz = self.cur_freq_hz +
    (self.base_freq_hz - self.cur_freq_hz) * self.glide_coeff
  let freq = self.mod_state.apply_pitch_hz(self.cur_freq_hz, sr)
  let cutoff = self.mod_state.apply_cutoff_hz(self.base_lpf, sr)
  let res = v2_clamp(
    self.base_res + self.mod_state.target(@synth.ModTarget::Resonance),
    0.0,
    3.6,
  )
  let wt_pos = v2_clamp(
    self.base_wt_pos + self.mod_state.target(@synth.ModTarget::WavetablePos),
    0.0,
    1.0,
  )
  let pan = v2_clamp(
    self.base_pan + self.mod_state.target(@synth.ModTarget::Pan) * 0.5,
    0.0,
    1.0,
  )

  let mut sig_l = 0.0
  let mut sig_r = 0.0
  let mut symp_feed = 0.0
  let mut already_stereo = false

  match self.source {
    VoiceSourceV2::Osc(osc) => {
      let s = osc.tick(freq, sr)
      sig_l = s
      sig_r = s
    }
    VoiceSourceV2::Super(ss) => {
      let det_mod = self.mod_state.target(@synth.ModTarget::SupersawDetune)
      if det_mod != 0.0 {
        ss.set_detune(v2_clamp(0.32 + det_mod, 0.02, 0.95))
      }
      let (l, r) = ss.tick_stereo(freq, sr)
      sig_l = l
      sig_r = r
      already_stereo = true
    }
    VoiceSourceV2::Fm(fm) => {
      // Chowning FM-index MSEG + Carson anti-aliasing bound!
      let mod_hz = freq * self.fm_ratio
      let raw_idx = self.base_fm * (0.25 + 0.75 * self.fm_env.level())
      let safe_idx = self.mod_state.apply_fm_index(raw_idx, freq, mod_hz, sr)
      fm.set_mod(src=1, dst=0, amount=safe_idx)
      let s = fm.tick(freq, sr)
      sig_l = s
      sig_r = s
    }
    VoiceSourceV2::Wt2D(wt) => {
      let s = wt.tick(freq, sr, wt_pos)
      sig_l = s
      sig_r = s
    }
    VoiceSourceV2::AcousticCoupled(ac) => {
      let (exc, thump) = if ac.is_bowed {
        if self.released {
          (0.0, 0.0)
        } else {
          ac.exciter.tick_bowed(ac.last_str)
        }
      } else {
        ac.exciter.tick()
      }
      let str_out = ac.pair.tick(exc)
      ac.last_str = str_out
      let (bl, br) = ac.body.tick_with_thump(str_out, thump)
      sig_l = bl * 1.4
      sig_r = br * 1.4
      symp_feed = str_out * 0.55
      already_stereo = true
    }
    VoiceSourceV2::AcousticSingle(exciter~, wg~, body~) => {
      let (_exc, thump) = exciter.tick()
      let str_out = wg.tick()
      let (bl, br) = body.tick_with_thump(str_out, thump)
      sig_l = bl * 1.4
      sig_r = br * 1.4
      symp_feed = str_out * 0.45
      already_stereo = true
    }
    VoiceSourceV2::SamplePlay(sp) => {
      let idx = sp.pos.to_int()
      if idx >= sp.sample.frames - 1 {
        self.active = false
        return (0.0, 0.0, 0.0)
      }
      let s_l = @samp.eval_hermite4(
        sp.sample.left,
        sp.pos,
        0,
        sp.sample.frames,
        false,
      )
      let s_r = match sp.sample.right {
        Some(rb) =>
          @samp.eval_hermite4(rb, sp.pos, 0, sp.sample.frames, false)
        None => s_l
      }
      sig_l = s_l
      sig_r = s_r
      already_stereo = sp.sample.right is Some(_)
      sp.pos = sp.pos + sp.rate
    }
  }

  // Per-voice filter + optional HPF + optional ADAA1 saturation
  let mut fl = tick_voice_filter_v2(self.filter_l, sig_l, cutoff, res, wt_pos)
  let mut fr = if already_stereo {
    tick_voice_filter_v2(self.filter_r, sig_r, cutoff, res, wt_pos)
  } else {
    fl
  }
  match self.hpf_l {
    Some(h) => fl = h.tick(fl)
    None => ()
  }
  match self.hpf_r {
    Some(h) => fr = if already_stereo { h.tick(fr) } else { fl }
    None => ()
  }
  match self.shaper_l {
    Some(sh) => fl = sh.tick(fl)
    None => ()
  }
  match self.shaper_r {
    Some(sh) => fr = if already_stereo { sh.tick(fr) } else { fl }
    None => ()
  }

  // Steal fade envelope (linear/smooth release when voice stolen)
  let mut steal_g = 1.0
  if self.steal_frames_left > 0 {
    steal_g = self.steal_frames_left.to_double() /
      self.steal_fade_total.to_double()
    self.steal_frames_left = self.steal_frames_left - 1
    if self.steal_frames_left <= 0 {
      self.active = false
    }
  }

  let gain_db = self.mod_state.target(@synth.ModTarget::GainDb)
  let gain_mod = if gain_db == 0.0 {
    1.0
  } else {
    @fx.dbfs_to_linear(v2_clamp(gain_db, -18.0, 12.0))
  }
  let amp = env_amp * self.base_gain * gain_mod * steal_g * 0.65
  fl = v2_sanitize(fl * amp)
  fr = v2_sanitize(fr * amp)

  match self.stage_plane {
    @score.DepthPlane::SubDry => {
      // SubDry is strictly centered mono with zero sympathetic bleed
      let mono = 0.5 * (fl + fr)
      (mono, mono, 0.0)
    }
    _ =>
      if already_stereo {
        // Stereo sources (Supersaw, 12-mode AcousticBodyResonator): blend pan smoothly while preserving L/R decorrelation
        let angle = pan * 0.5 * @math.PI
        let gl = @math.cos(angle) * 1.4142135623730951
        let gr = @math.sin(angle) * 1.4142135623730951
        (v2_sanitize(fl * gl), v2_sanitize(fr * gr), v2_sanitize(symp_feed * amp))
      } else {
        // Mono sources placed in 3D space via fractional ITD + head-shadow ItdMicPanner
        let (pl, pr) = self.panner.tick(fl, pan)
        (v2_sanitize(pl), v2_sanitize(pr), v2_sanitize(symp_feed * amp))
      }
  }
}
