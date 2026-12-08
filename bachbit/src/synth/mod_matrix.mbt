///|
pub const CTR_BLOCK_FRAMES : Int = 16

///|
pub const MOD_MAX_SLOTS : Int = 16

///|
pub const MOD_MAX_MACROS : Int = 8

///|
const MOD_SOURCE_COUNT : Int = 25

///|
const MOD_TARGET_COUNT : Int = 10

///|
#derive(Debug, Eq)
pub(all) enum ModSource {
  EnvAmp
  EnvFilter
  EnvFm
  EnvPitch
  Lfo0
  Lfo1
  Lfo2
  Lfo3
  Drift
  ChaosL
  ChaosR
  Velocity
  KeyTrack
  MpePitch
  MpeSlide
  MpePressure
  VoiceRandom
  Macro(Int)
}

///|
#derive(Debug, Eq)
pub(all) enum ModTarget {
  PitchCents
  CutoffOctaves
  Resonance
  PulseWidth
  WavetablePos
  FmIndex
  SupersawDetune
  Drive
  Pan
  GainDb
}

///|
#derive(Debug, Eq)
pub(all) struct ModSlot {
  source : ModSource
  target : ModTarget
  depth : Double
  via_source : ModSource?
}

///|
fn mod_source_index(src : ModSource) -> Int {
  match src {
    EnvAmp => 0
    EnvFilter => 1
    EnvFm => 2
    EnvPitch => 3
    Lfo0 => 4
    Lfo1 => 5
    Lfo2 => 6
    Lfo3 => 7
    Drift => 8
    ChaosL => 9
    ChaosR => 10
    Velocity => 11
    KeyTrack => 12
    MpePitch => 13
    MpeSlide => 14
    MpePressure => 15
    VoiceRandom => 16
    Macro(m) => {
      let clamped = if m < 0 {
        0
      } else if m >= MOD_MAX_MACROS {
        MOD_MAX_MACROS - 1
      } else {
        m
      }
      17 + clamped
    }
  }
}

///|
fn mod_target_index(tgt : ModTarget) -> Int {
  match tgt {
    PitchCents => 0
    CutoffOctaves => 1
    Resonance => 2
    PulseWidth => 3
    WavetablePos => 4
    FmIndex => 5
    SupersawDetune => 6
    Drive => 7
    Pan => 8
    GainDb => 9
  }
}

///|
fn clamp_mod_target(t_idx : Int, val : Double) -> Double {
  match t_idx {
    0 => clamp_double(val, -4800.0, 4800.0) // PitchCents (+/- 4 octaves)
    1 => clamp_double(val, -6.0, 6.0)       // CutoffOctaves (+/- 6 octaves)
    2 => clamp_double(val, -3.0, 3.0)       // Resonance
    3 => clamp_double(val, -0.45, 0.45)     // PulseWidth offset
    4 => clamp_double(val, -1.0, 1.0)       // WavetablePos offset
    5 => clamp_double(val, -32.0, 32.0)     // FmIndex offset
    6 => clamp_double(val, -1.0, 1.0)       // SupersawDetune offset
    7 => clamp_double(val, -8.0, 8.0)       // Drive offset
    8 => clamp_double(val, -1.0, 1.0)       // Pan offset
    _ => clamp_double(val, -60.0, 24.0)     // GainDb offset
  }
}

///|
/// Zero-allocation 16-slot `CtrRate` modulation routing matrix supporting optional
/// multiplicative `via_source` depth modulation (e.g., MPE Pressure -> Vibrato depth).
pub struct ModMatrix {
  slots : FixedArray[ModSlot]
  mut count : Int
}

///|
pub fn ModMatrix::new() -> ModMatrix {
  let empty_slot : ModSlot = {
    source: EnvAmp,
    target: GainDb,
    depth: 0.0,
    via_source: None,
  }
  { slots: FixedArray::make(MOD_MAX_SLOTS, empty_slot), count: 0 }
}

///|
pub fn ModMatrix::clear(self : ModMatrix) -> Unit {
  self.count = 0
}

///|
pub fn ModMatrix::slot_count(self : ModMatrix) -> Int {
  self.count
}

///|
pub fn ModMatrix::add_slot(
  self : ModMatrix,
  source~ : ModSource,
  target~ : ModTarget,
  depth~ : Double,
  via_source? : ModSource? = None,
) -> Bool {
  if self.count >= MOD_MAX_SLOTS {
    return false
  }
  let safe_depth = if depth.is_finite() { depth } else { 0.0 }
  self.slots[self.count] = { source, target, depth: safe_depth, via_source }
  self.count = self.count + 1
  true
}

///|
/// Musical preset for expressive analog lead: delayed Lfo0 vibrato, filter env sweep,
/// velocity-to-brightness & drive, keyboard tracking, thermal pitch drift, and Macro(0) cutoff.
pub fn ModMatrix::preset_analog_lead() -> ModMatrix {
  let m = ModMatrix::new()
  let _ = m.add_slot(source=EnvFilter, target=CutoffOctaves, depth=2.2)
  let _ = m.add_slot(source=Velocity, target=CutoffOctaves, depth=1.4)
  let _ = m.add_slot(source=Velocity, target=Drive, depth=1.2)
  let _ = m.add_slot(source=KeyTrack, target=CutoffOctaves, depth=0.6)
  let _ = m.add_slot(source=Lfo0, target=PitchCents, depth=22.0)
  let _ = m.add_slot(
    source=Lfo0,
    target=PitchCents,
    depth=35.0,
    via_source=Some(MpePressure),
  )
  let _ = m.add_slot(source=Drift, target=PitchCents, depth=7.0)
  let _ = m.add_slot(source=MpePitch, target=PitchCents, depth=100.0)
  let _ = m.add_slot(source=MpeSlide, target=CutoffOctaves, depth=1.5)
  let _ = m.add_slot(source=Macro(0), target=CutoffOctaves, depth=2.0)
  m
}

///|
/// Musical preset for lush evolving pad: polyrhythmic LFOs on cutoff/PWM/wavetable morph,
/// stereo Lorenz chaos on pan & supersaw detune, thermal drift, and multi-bar macros.
pub fn ModMatrix::preset_evolving_pad() -> ModMatrix {
  let m = ModMatrix::new()
  let _ = m.add_slot(source=EnvFilter, target=CutoffOctaves, depth=1.6)
  let _ = m.add_slot(source=Lfo0, target=CutoffOctaves, depth=0.9)
  let _ = m.add_slot(source=Lfo1, target=WavetablePos, depth=0.45)
  let _ = m.add_slot(source=Lfo1, target=PulseWidth, depth=0.25)
  let _ = m.add_slot(source=ChaosL, target=Pan, depth=0.35)
  let _ = m.add_slot(source=ChaosR, target=SupersawDetune, depth=0.22)
  let _ = m.add_slot(source=Drift, target=PitchCents, depth=9.0)
  let _ = m.add_slot(source=Velocity, target=CutoffOctaves, depth=1.0)
  let _ = m.add_slot(source=KeyTrack, target=CutoffOctaves, depth=0.5)
  let _ = m.add_slot(source=Macro(0), target=CutoffOctaves, depth=2.5)
  let _ = m.add_slot(source=Macro(1), target=WavetablePos, depth=0.8)
  m
}

///|
/// Musical preset for dynamic Chowning FM bell/keys: EnvFm -> FmIndex, velocity scales
/// Bessel brightness and cutoff, thermal pitch micro-drift, gentle stereo pan motion.
pub fn ModMatrix::preset_fm_bell() -> ModMatrix {
  let m = ModMatrix::new()
  let _ = m.add_slot(source=EnvFm, target=FmIndex, depth=4.5)
  let _ = m.add_slot(
    source=EnvFm,
    target=FmIndex,
    depth=3.0,
    via_source=Some(Velocity),
  )
  let _ = m.add_slot(source=Velocity, target=CutoffOctaves, depth=1.2)
  let _ = m.add_slot(source=KeyTrack, target=CutoffOctaves, depth=0.5)
  let _ = m.add_slot(source=Drift, target=PitchCents, depth=5.0)
  let _ = m.add_slot(source=Lfo0, target=Pan, depth=0.25)
  let _ = m.add_slot(source=MpeSlide, target=FmIndex, depth=2.0)
  let _ = m.add_slot(source=Macro(0), target=FmIndex, depth=2.5)
  m
}

///|
/// Musical preset for punchy analog bass: snappy filter + pitch attack transient,
/// velocity-to-cutoff & drive saturation, macro filter sweep and resonance lift.
pub fn ModMatrix::preset_bass_punch() -> ModMatrix {
  let m = ModMatrix::new()
  let _ = m.add_slot(source=EnvFilter, target=CutoffOctaves, depth=2.8)
  let _ = m.add_slot(source=EnvPitch, target=PitchCents, depth=120.0)
  let _ = m.add_slot(source=Velocity, target=CutoffOctaves, depth=1.5)
  let _ = m.add_slot(source=Velocity, target=Drive, depth=1.8)
  let _ = m.add_slot(source=KeyTrack, target=CutoffOctaves, depth=0.35)
  let _ = m.add_slot(source=Drift, target=PitchCents, depth=3.5)
  let _ = m.add_slot(source=Macro(0), target=CutoffOctaves, depth=2.2)
  let _ = m.add_slot(source=Macro(1), target=Resonance, depth=1.0)
  m
}

///|
/// Pre-allocated per-voice `CtrRate` modulation state evaluated once per 16-sample sub-block
/// with `AsymSlew` click-free smoothing and linear `AudRate` ramp interpolation.
pub struct ModState {
  sources : FixedArray[Double]
  accum : FixedArray[Double]
  targets_prev : FixedArray[Double]
  targets_curr : FixedArray[Double]
  targets_step : FixedArray[Double]
  targets_interp : FixedArray[Double]
  slews : FixedArray[AsymSlew]
  mut primed : Bool
}

///|
pub fn ModState::new(
  up_tau? : Double = 0.004,
  down_tau? : Double = 0.015,
) -> ModState {
  let slews = FixedArray::makei(MOD_TARGET_COUNT, _i => {
    AsymSlew::new(up_tau~, down_tau~, initial=0.0)
  })
  {
    sources: FixedArray::make(MOD_SOURCE_COUNT, 0.0),
    accum: FixedArray::make(MOD_TARGET_COUNT, 0.0),
    targets_prev: FixedArray::make(MOD_TARGET_COUNT, 0.0),
    targets_curr: FixedArray::make(MOD_TARGET_COUNT, 0.0),
    targets_step: FixedArray::make(MOD_TARGET_COUNT, 0.0),
    targets_interp: FixedArray::make(MOD_TARGET_COUNT, 0.0),
    slews,
    primed: false,
  }
}

///|
pub fn ModState::reset(self : ModState) -> Unit {
  for i = 0; i < MOD_SOURCE_COUNT; i = i + 1 {
    self.sources[i] = 0.0
  }
  for t = 0; t < MOD_TARGET_COUNT; t = t + 1 {
    self.accum[t] = 0.0
    self.targets_prev[t] = 0.0
    self.targets_curr[t] = 0.0
    self.targets_step[t] = 0.0
    self.targets_interp[t] = 0.0
    self.slews[t].reset(value=0.0)
  }
  self.primed = false
}

///|
pub fn ModState::set_source(
  self : ModState,
  src : ModSource,
  value : Double,
) -> Unit {
  let idx = mod_source_index(src)
  self.sources[idx] = if value.is_finite() {
    clamp_double(value, -100.0, 100.0)
  } else {
    0.0
  }
}

///|
pub fn ModState::get_source(self : ModState, src : ModSource) -> Double {
  self.sources[mod_source_index(src)]
}

///|
/// Helper setting `KeyTrack` from a MIDI note (`(midi_note - 60.0) / 60.0` in `[-1.0, 1.2]`).
pub fn ModState::set_keytrack_midi(self : ModState, midi_note : Double) -> Unit {
  let kt = clamp_double((midi_note - 60.0) / 60.0, -1.0, 1.2)
  self.set_source(KeyTrack, kt)
}

///|
/// Evaluates all active slots of `matrix` for one `CtrRate` sub-block of `block_frames`
/// samples at `sample_rate` Hz, applying `AsymSlew`, strict target safety bounds, and
/// computing per-sample linear ramp increments. Strictly zero heap allocations!
pub fn ModState::eval_block(
  self : ModState,
  matrix : ModMatrix,
  block_frames? : Int = CTR_BLOCK_FRAMES,
  sample_rate? : Double = 48000.0,
) -> Unit {
  let frames = if block_frames < 1 { 1 } else { block_frames }
  let sr = if sample_rate <= 0.0 || !sample_rate.is_finite() {
    48000.0
  } else {
    sample_rate
  }
  let dt_sec = frames.to_double() / sr
  let inv_frames = 1.0 / frames.to_double()
  for t = 0; t < MOD_TARGET_COUNT; t = t + 1 {
    self.accum[t] = 0.0
  }
  let n_slots = matrix.count
  for i = 0; i < n_slots; i = i + 1 {
    let slot = matrix.slots[i]
    let s_val = self.sources[mod_source_index(slot.source)]
    let via_mul = match slot.via_source {
      Some(vs) => self.sources[mod_source_index(vs)]
      None => 1.0
    }
    let contrib = s_val * slot.depth * via_mul
    if contrib.is_finite() {
      let t_idx = mod_target_index(slot.target)
      self.accum[t_idx] = self.accum[t_idx] + contrib
    }
  }
  for t = 0; t < MOD_TARGET_COUNT; t = t + 1 {
    let clamped = clamp_mod_target(t, self.accum[t])
    let smoothed = clamp_mod_target(t, self.slews[t].tick(clamped, dt_sec))
    if !self.primed {
      self.targets_prev[t] = smoothed
      self.targets_curr[t] = smoothed
      self.targets_interp[t] = smoothed
      self.targets_step[t] = 0.0
    } else {
      self.targets_prev[t] = self.targets_curr[t]
      self.targets_curr[t] = smoothed
      self.targets_interp[t] = self.targets_prev[t]
      self.targets_step[t] = (smoothed - self.targets_prev[t]) * inv_frames
    }
  }
  self.primed = true
}

///|
/// Advances all 10 targets by one `AudRate` sample along their linear block ramp.
pub fn ModState::advance_sample(self : ModState) -> Unit {
  for t = 0; t < MOD_TARGET_COUNT; t = t + 1 {
    self.targets_interp[t] = self.targets_interp[t] + self.targets_step[t]
  }
}

///|
/// Reads the current `AudRate` linearly interpolated modulation value for `target`.
pub fn ModState::target(self : ModState, tgt : ModTarget) -> Double {
  self.targets_interp[mod_target_index(tgt)]
}

///|
/// Applies `CutoffOctaves` modulation to `base_cutoff_hz` safely bounded in `[25 Hz, 0.45 * sr]`.
pub fn ModState::apply_cutoff_hz(
  self : ModState,
  base_cutoff_hz : Double,
  sample_rate : Double,
) -> Double {
  let sr = if sample_rate <= 0.0 || !sample_rate.is_finite() {
    48000.0
  } else {
    sample_rate
  }
  let base = clamp_double(base_cutoff_hz, 20.0, sr * 0.45)
  let oct = self.target(CutoffOctaves)
  clamp_double(base * @math.pow(2.0, oct), 25.0, sr * 0.45)
}

///|
/// Applies `PitchCents` modulation to `base_freq_hz` safely bounded in `[8 Hz, 0.45 * sr]`.
pub fn ModState::apply_pitch_hz(
  self : ModState,
  base_freq_hz : Double,
  sample_rate : Double,
) -> Double {
  let sr = if sample_rate <= 0.0 || !sample_rate.is_finite() {
    48000.0
  } else {
    sample_rate
  }
  let base = clamp_double(base_freq_hz, 8.0, sr * 0.45)
  let cents = self.target(PitchCents)
  clamp_double(base * @math.pow(2.0, cents / 1200.0), 8.0, sr * 0.45)
}

///|
/// Applies `FmIndex` modulation to `base_index` under Carson's anti-aliasing ceiling.
pub fn ModState::apply_fm_index(
  self : ModState,
  base_index : Double,
  carrier_hz : Double,
  mod_hz : Double,
  sample_rate : Double,
) -> Double {
  let raw = base_index + self.target(FmIndex)
  clamp_fm_index_carson(raw, carrier_hz, mod_hz, sample_rate)
}
