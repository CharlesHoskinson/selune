///|
#derive(Debug, Eq)
pub(all) enum EnvCurve {
  Linear
  Exponential
}

///|
#derive(Debug, Eq)
pub(all) enum EnvStage {
  Idle
  Attack
  Decay
  Sustain
  Release
}

///|
fn bend_curve(progress : Double, curve : EnvCurve) -> Double {
  let x = clamp_double(progress, 0.0, 1.0)
  match curve {
    Linear => x
    Exponential => {
      // Normalized `1 - exp(-5*x)` hitting 0 at x=0 and 1 at x=1.
      let denom = 1.0 - @math.exp(-5.0)
      (1.0 - @math.exp(-5.0 * x)) / denom
    }
  }
}

///|
/// Click-free ADSR envelope generator with linear/exponential curves, velocity scaling,
/// smooth retriggering from current level (legato), and closed-form seek evaluation.
pub struct AdsrEnv {
  mut attack : Double
  mut decay : Double
  mut sustain : Double
  mut release : Double
  mut curve : EnvCurve
  mut stage : EnvStage
  mut stage_time : Double
  mut level : Double
  mut start_level : Double
  mut peak_level : Double
  mut velocity : Double
}

///|
pub fn AdsrEnv::new(
  attack? : Double = 0.01,
  decay? : Double = 0.1,
  sustain? : Double = 0.7,
  release? : Double = 0.2,
  curve? : EnvCurve = Exponential,
) -> AdsrEnv {
  {
    attack: clamp_double(attack, 0.0, 60.0),
    decay: clamp_double(decay, 0.0, 60.0),
    sustain: clamp_double(sustain, 0.0, 1.0),
    release: clamp_double(release, 0.0, 60.0),
    curve,
    stage: Idle,
    stage_time: 0.0,
    level: 0.0,
    start_level: 0.0,
    peak_level: 1.0,
    velocity: 1.0,
  }
}

///|
pub fn AdsrEnv::stage(self : AdsrEnv) -> EnvStage {
  self.stage
}

///|
pub fn AdsrEnv::level(self : AdsrEnv) -> Double {
  self.level
}

///|
pub fn AdsrEnv::is_active(self : AdsrEnv) -> Bool {
  self.stage != Idle
}

///|
pub fn AdsrEnv::set_params(
  self : AdsrEnv,
  attack? : Double = 0.01,
  decay? : Double = 0.1,
  sustain? : Double = 0.7,
  release? : Double = 0.2,
  curve? : EnvCurve = Exponential,
) -> Unit {
  self.attack = clamp_double(attack, 0.0, 60.0)
  self.decay = clamp_double(decay, 0.0, 60.0)
  self.sustain = clamp_double(sustain, 0.0, 1.0)
  self.release = clamp_double(release, 0.0, 60.0)
  self.curve = curve
}

///|
/// Triggers a fresh note from zero (or smoothly from current level via `smooth_retrigger`).
pub fn AdsrEnv::note_on(
  self : AdsrEnv,
  velocity? : Double = 1.0,
  smooth_retrigger? : Bool = true,
) -> Unit {
  let vel = clamp_double(velocity, 0.0, 1.0)
  self.velocity = vel
  self.peak_level = vel
  self.start_level = if smooth_retrigger { self.level } else { 0.0 }
  self.stage_time = 0.0
  if self.attack <= 1.0e-6 {
    self.level = vel
    if self.decay <= 1.0e-6 {
      self.level = vel * self.sustain
      self.stage = Sustain
    } else {
      self.stage = Decay
    }
  } else {
    self.level = self.start_level
    self.stage = Attack
  }
}

///|
/// Smoothly retriggers the attack ramp from the current instantaneous level without clicking.
pub fn AdsrEnv::retrigger(self : AdsrEnv, velocity? : Double = 1.0) -> Unit {
  self.note_on(velocity=velocity, smooth_retrigger=true)
}

///|
/// Closes the gate and begins releasing smoothly from the current level.
pub fn AdsrEnv::note_off(self : AdsrEnv) -> Unit {
  if self.stage == Idle {
    return
  }
  self.start_level = self.level
  self.stage_time = 0.0
  if self.release <= 1.0e-6 {
    self.level = 0.0
    self.stage = Idle
  } else {
    self.stage = Release
  }
}

///|
/// Advances one sample at `sample_rate` Hz and returns the envelope amplitude in `[0.0, 1.0]`.
pub fn AdsrEnv::tick(self : AdsrEnv, sample_rate : Double) -> Double {
  if sample_rate <= 0.0 || sample_rate.is_nan() {
    return self.level
  }
  let dt = 1.0 / sample_rate
  match self.stage {
    Idle => {
      self.level = 0.0
      0.0
    }
    Attack => {
      self.stage_time = self.stage_time + dt
      if self.stage_time >= self.attack {
        self.level = self.peak_level
        self.stage_time = 0.0
        if self.decay <= 1.0e-6 {
          self.level = self.peak_level * self.sustain
          self.stage = Sustain
        } else {
          self.stage = Decay
        }
      } else {
        let frac = bend_curve(self.stage_time / self.attack, self.curve)
        self.level = self.start_level + (self.peak_level - self.start_level) * frac
      }
      self.level
    }
    Decay => {
      self.stage_time = self.stage_time + dt
      let target = self.peak_level * self.sustain
      if self.stage_time >= self.decay {
        self.level = target
        self.stage_time = 0.0
        self.stage = Sustain
      } else {
        let frac = bend_curve(self.stage_time / self.decay, self.curve)
        self.level = self.peak_level + (target - self.peak_level) * frac
      }
      self.level
    }
    Sustain => {
      self.level = self.peak_level * self.sustain
      self.level
    }
    Release => {
      self.stage_time = self.stage_time + dt
      if self.stage_time >= self.release {
        self.level = 0.0
        self.stage_time = 0.0
        self.stage = Idle
      } else {
        let frac = bend_curve(self.stage_time / self.release, self.curve)
        self.level = self.start_level * (1.0 - frac)
      }
      self.level
    }
  }
}

///|
/// Closed-form seek evaluation at time `t` seconds for a note with gate duration `gate` seconds
/// (safe for negative `t` and zero-duration stages).
pub fn AdsrEnv::eval_at(
  self : AdsrEnv,
  t : Double,
  gate : Double,
  velocity? : Double = 1.0,
) -> Double {
  if t < 0.0 || t.is_nan() || gate.is_nan() {
    return 0.0
  }
  let vel = clamp_double(velocity, 0.0, 1.0)
  let g = if gate < 0.0 { 0.0 } else { gate }
  let held = fn(time : Double) -> Double {
    if self.attack > 0.0 && time < self.attack {
      vel * bend_curve(time / self.attack, self.curve)
    } else {
      let td = time - self.attack
      if self.decay > 0.0 && td < self.decay {
        vel * (1.0 + (self.sustain - 1.0) * bend_curve(td / self.decay, self.curve))
      } else {
        vel * self.sustain
      }
    }
  }
  if t <= g {
    held(t)
  } else {
    let from = held(g)
    let tr = t - g
    if self.release <= 0.0 || tr >= self.release {
      0.0
    } else {
      from * (1.0 - bend_curve(tr / self.release, self.curve))
    }
  }
}

///|
pub const MIDI_CHANNELS : Int = 16

///|
/// Converts a fractional MIDI note number (`69.0 -> 440.0 Hz`) to frequency in Hz.
pub fn midi_to_hz(note : Double) -> Double {
  if note.is_nan() || note.is_inf() {
    return 440.0
  }
  440.0 * @math.pow(2.0, (note - 69.0) / 12.0)
}

///|
/// Per-note MIDI Polyphonic Expression (MPE M1-100-UM v1.1) modulation state for one voice/channel.
pub struct MpeVoiceMod {
  channel : Int
  mut active : Bool
  mut base_note : Double
  mut velocity : Double
  mut pitch_bend_range : Double
  mut pitch_bend_target : Double
  mut pitch_bend_smooth : Double
  mut slide_target : Double
  mut slide_smooth : Double
  mut pressure_target : Double
  mut pressure_smooth : Double
}

///|
pub fn MpeVoiceMod::new(
  channel : Int,
  pitch_bend_range? : Double = 48.0,
) -> MpeVoiceMod {
  {
    channel,
    active: false,
    base_note: 60.0,
    velocity: 0.0,
    pitch_bend_range: clamp_double(pitch_bend_range, 0.0, 96.0),
    pitch_bend_target: 0.0,
    pitch_bend_smooth: 0.0,
    slide_target: 0.5,
    slide_smooth: 0.5,
    pressure_target: 0.0,
    pressure_smooth: 0.0,
  }
}

///|
pub fn MpeVoiceMod::note_on(
  self : MpeVoiceMod,
  note : Double,
  velocity : Double,
) -> Unit {
  self.active = true
  self.base_note = clamp_double(note, 0.0, 127.0)
  self.velocity = clamp_double(velocity, 0.0, 1.0)
  self.pitch_bend_smooth = self.pitch_bend_target
  self.slide_smooth = self.slide_target
  self.pressure_smooth = self.pressure_target
}

///|
pub fn MpeVoiceMod::note_off(self : MpeVoiceMod) -> Unit {
  self.active = false
  self.pressure_target = 0.0
}

///|
/// Sets per-note pitch bend from bipolar normalized value `[-1.0, 1.0]` scaled by `pitch_bend_range`.
pub fn MpeVoiceMod::set_pitch_bend(
  self : MpeVoiceMod,
  bipolar_norm : Double,
) -> Unit {
  self.pitch_bend_target = clamp_double(bipolar_norm, -1.0, 1.0) *
    self.pitch_bend_range
}

///|
pub fn MpeVoiceMod::set_pitch_bend_range(
  self : MpeVoiceMod,
  semitones : Double,
) -> Unit {
  self.pitch_bend_range = clamp_double(semitones, 0.0, 96.0)
}

///|
/// Sets per-note Y-axis timbre / slide (CC74) normalized in `[0.0, 1.0]`.
pub fn MpeVoiceMod::set_slide_cc74(self : MpeVoiceMod, norm : Double) -> Unit {
  self.slide_target = clamp_double(norm, 0.0, 1.0)
}

///|
/// Sets per-note Z-axis channel pressure (aftertouch) normalized in `[0.0, 1.0]`.
pub fn MpeVoiceMod::set_pressure(self : MpeVoiceMod, norm : Double) -> Unit {
  self.pressure_target = clamp_double(norm, 0.0, 1.0)
}

///|
/// Advances one-pole exponential smoothers by one audio frame (`tau_sec` default 5 ms).
pub fn MpeVoiceMod::tick_smooth(
  self : MpeVoiceMod,
  sample_rate : Double,
  tau_sec? : Double = 0.005,
) -> Unit {
  if sample_rate <= 0.0 || sample_rate.is_nan() {
    return
  }
  let alpha = if tau_sec <= 1.0e-6 {
    1.0
  } else {
    1.0 - @math.exp(-1.0 / (tau_sec * sample_rate))
  }
  self.pitch_bend_smooth = self.pitch_bend_smooth +
    alpha * (self.pitch_bend_target - self.pitch_bend_smooth)
  self.slide_smooth = self.slide_smooth +
    alpha * (self.slide_target - self.slide_smooth)
  self.pressure_smooth = self.pressure_smooth +
    alpha * (self.pressure_target - self.pressure_smooth)
}

///|
pub fn MpeVoiceMod::effective_note(
  self : MpeVoiceMod,
  master_bend_st? : Double = 0.0,
) -> Double {
  self.base_note + self.pitch_bend_smooth + master_bend_st
}

///|
pub fn MpeVoiceMod::freq_hz(
  self : MpeVoiceMod,
  master_bend_st? : Double = 0.0,
) -> Double {
  midi_to_hz(self.effective_note(master_bend_st=master_bend_st))
}

///|
pub fn MpeVoiceMod::slide(self : MpeVoiceMod) -> Double {
  self.slide_smooth
}

///|
pub fn MpeVoiceMod::pressure(self : MpeVoiceMod) -> Double {
  self.pressure_smooth
}

///|
#derive(Debug, Eq)
pub suberror MpeError {
  ZoneOverlap(lower_members~ : Int, upper_members~ : Int)
  InvalidChannel(channel~ : Int)
}

///|
/// 16-channel MPE Zone Router enforcing strict Lower/Upper zone channel disjointness
/// (Master ch 0 = MIDI 1, Lower members `1..=lower_members`; Master ch 15 = MIDI 16,
/// Upper members `15-upper_members..=14`) and per-member channel expression isolation.
pub struct MpeRouter {
  lower_members : Int
  upper_members : Int
  mut lower_master_bend_st : Double
  mut upper_master_bend_st : Double
  master_bend_range : Double
  voices : FixedArray[MpeVoiceMod]
}

///|
pub fn MpeRouter::new(
  lower_members? : Int = 14,
  upper_members? : Int = 0,
  member_bend_range? : Double = 48.0,
  master_bend_range? : Double = 2.0,
) -> MpeRouter raise MpeError {
  let lm = if lower_members < 0 { 0 } else { lower_members }
  let um = if upper_members < 0 { 0 } else { upper_members }
  if lm + um > 14 {
    raise ZoneOverlap(lower_members=lm, upper_members=um)
  }
  let voices = FixedArray::makei(MIDI_CHANNELS, ch => {
    MpeVoiceMod::new(ch, pitch_bend_range=member_bend_range)
  })
  {
    lower_members: lm,
    upper_members: um,
    lower_master_bend_st: 0.0,
    upper_master_bend_st: 0.0,
    master_bend_range: clamp_double(master_bend_range, 0.0, 24.0),
    voices,
  }
}

///|
fn MpeRouter::is_lower_member(self : MpeRouter, ch : Int) -> Bool {
  self.lower_members > 0 && ch >= 1 && ch <= self.lower_members
}

///|
fn MpeRouter::is_upper_member(self : MpeRouter, ch : Int) -> Bool {
  self.upper_members > 0 && ch >= 15 - self.upper_members && ch <= 14
}

///|
pub fn MpeRouter::note_on(
  self : MpeRouter,
  channel : Int,
  note : Double,
  velocity : Double,
) -> Unit raise MpeError {
  if channel < 0 || channel >= MIDI_CHANNELS {
    raise InvalidChannel(channel=channel)
  }
  self.voices[channel].note_on(note, velocity)
}

///|
pub fn MpeRouter::note_off(
  self : MpeRouter,
  channel : Int,
) -> Unit raise MpeError {
  if channel < 0 || channel >= MIDI_CHANNELS {
    raise InvalidChannel(channel=channel)
  }
  self.voices[channel].note_off()
}

///|
/// Routes pitch bend (`bipolar_norm in [-1, 1]`): Master ch 0 / 15 sets zone master bend;
/// Member channels update ONLY that single member channel's voice pitch bend.
pub fn MpeRouter::on_pitch_bend(
  self : MpeRouter,
  channel : Int,
  bipolar_norm : Double,
) -> Unit raise MpeError {
  if channel < 0 || channel >= MIDI_CHANNELS {
    raise InvalidChannel(channel=channel)
  }
  let b = clamp_double(bipolar_norm, -1.0, 1.0)
  if channel == 0 && self.lower_members > 0 {
    self.lower_master_bend_st = b * self.master_bend_range
  } else if channel == 15 && self.upper_members > 0 {
    self.upper_master_bend_st = b * self.master_bend_range
  } else {
    self.voices[channel].set_pitch_bend(b)
  }
}

///|
/// Routes CC74 (Y-axis timbre/slide) strictly to the target member channel.
pub fn MpeRouter::on_cc74(
  self : MpeRouter,
  channel : Int,
  norm : Double,
) -> Unit raise MpeError {
  if channel < 0 || channel >= MIDI_CHANNELS {
    raise InvalidChannel(channel=channel)
  }
  self.voices[channel].set_slide_cc74(norm)
}

///|
/// Routes Channel Pressure (Z-axis) strictly to the target member channel.
pub fn MpeRouter::on_channel_pressure(
  self : MpeRouter,
  channel : Int,
  norm : Double,
) -> Unit raise MpeError {
  if channel < 0 || channel >= MIDI_CHANNELS {
    raise InvalidChannel(channel=channel)
  }
  self.voices[channel].set_pressure(norm)
}

///|
pub fn MpeRouter::tick_smoothers(
  self : MpeRouter,
  sample_rate : Double,
  tau_sec? : Double = 0.005,
) -> Unit {
  for ch = 0; ch < MIDI_CHANNELS; ch = ch + 1 {
    self.voices[ch].tick_smooth(sample_rate, tau_sec=tau_sec)
  }
}

///|
pub fn MpeRouter::voice_freq_hz(self : MpeRouter, channel : Int) -> Double {
  if channel < 0 || channel >= MIDI_CHANNELS {
    return 440.0
  }
  let master = if self.is_lower_member(channel) {
    self.lower_master_bend_st
  } else if self.is_upper_member(channel) {
    self.upper_master_bend_st
  } else {
    0.0
  }
  self.voices[channel].freq_hz(master_bend_st=master)
}

///|
pub fn MpeRouter::voice_mod(self : MpeRouter, channel : Int) -> MpeVoiceMod {
  let ch = if channel < 0 {
    0
  } else if channel >= MIDI_CHANNELS {
    MIDI_CHANNELS - 1
  } else {
    channel
  }
  self.voices[ch]
}
