///|
/// Physically-informed TR-808 style bass drum combining a persistent-state
/// bridged-T SVF resonator, pitch-swept sub-punch, diode-clipped 1 ms trigger
/// pulse shaper, 6 ms attack frequency shift, click transient, and soft drive.
/// Retriggering injects fresh pulse energy without zeroing resonator state.
pub struct Kick808 {
  priv sample_rate : Double
  priv mut base_freq : Double
  priv mut decay : Double
  priv mut tone : Double
  priv mut drive : Double
  priv mut pulse_rem : Int
  priv mut fm_pulse_rem : Int
  priv mut pulse_val : Double
  priv mut pulse_height : Double
  priv mut pulse_lp : Double
  priv mut fm_pulse_lp : Double
  priv mut retrig_pulse : Double
  priv mut sub_phase : Double
  priv mut sub_env : Double
  priv mut click_env : Double
  priv mut lp_out : Double
  priv mut tone_lp : Double
  priv resonator : ZdfSvf
  priv rng : Rng
}

///|
pub fn Kick808::new(
  sample_rate? : Double = 48000.0,
  seed? : UInt = 0x808B0001U,
) -> Kick808 {
  let sr = sanitize_sample_rate(sample_rate)
  {
    sample_rate: sr,
    base_freq: 52.0,
    decay: 0.55,
    tone: 0.5,
    drive: 0.25,
    pulse_rem: 0,
    fm_pulse_rem: 0,
    pulse_val: 0.0,
    pulse_height: 0.0,
    pulse_lp: 0.0,
    fm_pulse_lp: 0.0,
    retrig_pulse: 0.0,
    sub_phase: 0.0,
    sub_env: 0.0,
    click_env: 0.0,
    lp_out: 0.0,
    tone_lp: 0.0,
    resonator: ZdfSvf::new(),
    rng: Rng::new(seed),
  }
}

///|
/// Trigger a kick hit. Preserves `resonator`, `sub_phase`, and `tone_lp` state
/// across retriggers to eliminate clicks and the machine-gun effect.
pub fn Kick808::trigger(
  self : Kick808,
  velocity : Double,
  freq_hz? : Double = 52.0,
  decay? : Double = 0.55,
  tone? : Double = 0.5,
  drive? : Double = 0.25,
) -> Unit {
  let vel = clamp_double(velocity, 0.0, 1.0)
  self.base_freq = clamp_double(freq_hz, 24.0, 260.0)
  self.decay = clamp_double(decay, 0.02, 2.5)
  self.tone = clamp_double(tone, 0.0, 1.0)
  self.drive = clamp_double(drive, 0.0, 1.0)

  let trig_len = (0.001 * self.sample_rate).floor().to_int()
  let fm_len = (0.006 * self.sample_rate).floor().to_int()
  self.pulse_rem = if trig_len < 1 { 1 } else { trig_len }
  self.fm_pulse_rem = if fm_len < 2 { 2 } else { fm_len }
  self.pulse_height = (0.45 + 0.95 * vel)
  self.sub_env = clamp_double(self.sub_env + vel * 0.75, 0.0, 1.4)
  self.click_env = clamp_double(self.click_env + vel * 0.45, 0.0, 1.2)
}

///|
pub fn Kick808::tick(self : Kick808) -> Double {
  let sr = self.sample_rate
  let pulse_decay = @math.exp(-1.0 / (0.0002 * sr))
  let pulse_lp_coef = 1.0 - @math.exp(-1.0 / (0.00015 * sr))
  let retrig_decay = @math.exp(-1.0 / (0.05 * sr))
  let sub_decay = @math.exp(-1.0 / (self.decay * 0.55 * sr))
  let click_decay = @math.exp(-1.0 / (0.0035 * sr))

  // 1 ms trigger pulse + exponential tail
  let mut pulse = 0.0
  if self.pulse_rem > 0 {
    self.pulse_rem = self.pulse_rem - 1
    pulse = if self.pulse_rem > 0 {
      self.pulse_height
    } else {
      self.pulse_height * 0.85
    }
    self.pulse_val = pulse
  } else {
    self.pulse_val = self.pulse_val * pulse_decay
    pulse = self.pulse_val
  }

  // Diode-clipped low-shelf pulse shaper
  self.pulse_lp = self.pulse_lp + pulse_lp_coef * (pulse - self.pulse_lp)
  let shaped_pulse = diode_clip((pulse - self.pulse_lp) + pulse * 0.044)

  // 6 ms attack frequency shift + retrigger pulse
  let mut fm_pulse = 0.0
  if self.fm_pulse_rem > 0 {
    self.fm_pulse_rem = self.fm_pulse_rem - 1
    fm_pulse = 1.0
    if self.fm_pulse_rem == 0 {
      self.retrig_pulse = -0.35 * self.pulse_height
    }
  } else {
    self.retrig_pulse = self.retrig_pulse * retrig_decay
  }
  self.fm_pulse_lp = self.fm_pulse_lp + pulse_lp_coef * (fm_pulse - self.fm_pulse_lp)

  // Q43 leakage pitch sigh (self-FM) + attack FM
  let punch = 0.7 + diode_clip(4.0 * self.lp_out - 0.35)
  let inst_freq = clamp_double(
    self.base_freq * (1.0 + 1.85 * self.fm_pulse_lp + 0.09 * punch),
    20.0,
    sr * 0.4,
  )
  // Resonator Q mapped from decay time so ring decays cleanly and stays strictly passive
  let q = clamp_double(8.0 + self.decay * 65.0, 4.0, 180.0)
  self.resonator.set_freq_q(inst_freq, q, sr)
  let exc = (shaped_pulse - self.retrig_pulse * 0.2) * 0.65
  let (lp, bp, _) = self.resonator.tick_outputs(exc)
  self.lp_out = lp

  // Pitch-swept sine sub-punch reinforcing low-end continuity
  self.sub_phase = self.sub_phase + inst_freq / sr
  if self.sub_phase >= 1.0 {
    self.sub_phase = self.sub_phase - self.sub_phase.floor()
  }
  let sub = @math.sin(TAU * self.sub_phase) * self.sub_env * 0.55
  self.sub_env = self.sub_env * sub_decay

  // Shaped beater click transient
  let click = self.rng.next_bipolar() * self.click_env * (0.15 + 0.45 * self.tone)
  self.click_env = self.click_env * click_decay

  // Passive tone lowpass + soft saturation drive
  let tone_hz = clamp_double(
    self.base_freq * 3.0 * @math.pow(2.0, self.tone * 6.0),
    120.0,
    sr * 0.42,
  )
  let tone_coef = 1.0 - @math.exp(-TAU * tone_hz / sr)
  let raw = bp * 0.7 + sub + click + shaped_pulse * (0.05 + 0.08 * self.tone)
  self.tone_lp = sanitize_finite(self.tone_lp + tone_coef * (raw - self.tone_lp))

  let pre_drive = self.tone_lp * (1.0 + self.drive * 2.5)
  sanitize_finite(soft_clip(pre_drive))
}

///|
pub fn Kick808::render_block(
  self : Kick808,
  out : FixedArray[Double],
  frames : Int,
) -> Unit {
  let n = if frames < out.length() { frames } else { out.length() }
  if n <= 0 {
    return
  }
  for i in 0..<n {
    out[i] = self.tick()
  }
}

///|
pub fn Kick808::resonator_energy(self : Kick808) -> Double {
  self.resonator.energy() + self.sub_env * self.sub_env
}

///|
/// Procedural TR-909/808 hybrid snare drum: dual persistent-state modal shell
/// resonators (`f0` and `1.83 * f0`) plus sample-rate-normalized bandpass noise snap.
pub struct Snare909 {
  priv sample_rate : Double
  priv mut base_freq : Double
  priv mut decay : Double
  priv mut snappy : Double
  priv mut tone : Double
  priv mut pulse_rem : Int
  priv mut pulse_val : Double
  priv mut pulse_height : Double
  priv mut noise_env : Double
  priv shell_lo : ZdfSvf
  priv shell_hi : ZdfSvf
  priv noise_bp : ZdfSvf
  priv noise_hp : ZdfSvf
  priv rng : Rng
}

///|
pub fn Snare909::new(
  sample_rate? : Double = 48000.0,
  seed? : UInt = 0x90950002U,
) -> Snare909 {
  let sr = sanitize_sample_rate(sample_rate)
  {
    sample_rate: sr,
    base_freq: 185.0,
    decay: 0.2,
    snappy: 0.65,
    tone: 0.5,
    pulse_rem: 0,
    pulse_val: 0.0,
    pulse_height: 0.0,
    noise_env: 0.0,
    shell_lo: ZdfSvf::new(),
    shell_hi: ZdfSvf::new(),
    noise_bp: ZdfSvf::new(),
    noise_hp: ZdfSvf::new(),
    rng: Rng::new(seed),
  }
}

///|
/// Trigger a snare hit without clearing shell or snare-wire resonator memory.
pub fn Snare909::trigger(
  self : Snare909,
  velocity : Double,
  freq_hz? : Double = 185.0,
  decay? : Double = 0.2,
  snappy? : Double = 0.65,
  tone? : Double = 0.5,
) -> Unit {
  let vel = clamp_double(velocity, 0.0, 1.0)
  self.base_freq = clamp_double(freq_hz, 80.0, 600.0)
  self.decay = clamp_double(decay, 0.03, 1.2)
  self.snappy = clamp_double(snappy, 0.0, 1.0)
  self.tone = clamp_double(tone, 0.0, 1.0)

  let trig_len = (0.001 * self.sample_rate).floor().to_int()
  self.pulse_rem = if trig_len < 1 { 1 } else { trig_len }
  self.pulse_height = 0.5 + 0.9 * vel
  self.noise_env = clamp_double(self.noise_env + vel * 1.15, 0.0, 1.6)

  let q_lo = clamp_double(10.0 + self.decay * 38.0, 6.0, 80.0)
  let q_hi = clamp_double(8.0 + self.decay * 24.0, 5.0, 60.0)
  self.shell_lo.set_freq_q(self.base_freq, q_lo, self.sample_rate)
  self.shell_hi.set_freq_q(self.base_freq * 1.83, q_hi, self.sample_rate)
  let wire_hz = clamp_double(1400.0 + self.tone * 3600.0, 800.0, self.sample_rate * 0.42)
  self.noise_bp.set_freq_q(wire_hz, 1.1 + self.tone * 1.2, self.sample_rate)
  self.noise_hp.set_freq_q(600.0 + self.tone * 800.0, 0.7071, self.sample_rate)
}

///|
pub fn Snare909::tick(self : Snare909) -> Double {
  let sr = self.sample_rate
  let pulse_decay = @math.exp(-1.0 / (0.00018 * sr))
  let noise_decay = @math.exp(-1.0 / (self.decay * 0.42 * sr))

  let mut pulse = 0.0
  if self.pulse_rem > 0 {
    self.pulse_rem = self.pulse_rem - 1
    pulse = self.pulse_height
    self.pulse_val = pulse
  } else {
    self.pulse_val = self.pulse_val * pulse_decay
    pulse = self.pulse_val
  }

  let s1 = self.shell_lo.tick_bp(pulse * 0.85)
  let s2 = self.shell_hi.tick_bp(pulse * 0.55)
  let shell = soft_clip((s1 * (1.2 - 0.4 * self.tone) + s2 * (0.5 + 0.6 * self.tone)) * 0.85)

  let raw_noise = self.rng.next_bipolar()
  let snap_raw = self.noise_hp.tick_hp(self.noise_bp.tick_bp(raw_noise))
  let wire = snap_raw * self.noise_env * self.snappy * 0.95
  self.noise_env = self.noise_env * noise_decay

  sanitize_finite(soft_clip(shell * (1.0 - 0.35 * self.snappy) + wire))
}

///|
pub fn Snare909::render_block(
  self : Snare909,
  out : FixedArray[Double],
  frames : Int,
) -> Unit {
  let n = if frames < out.length() { frames } else { out.length() }
  if n <= 0 {
    return
  }
  for i in 0..<n {
    out[i] = self.tick()
  }
}

///|
pub fn Snare909::resonator_energy(self : Snare909) -> Double {
  self.shell_lo.energy() + self.shell_hi.energy() + self.noise_env * self.noise_env
}

///|
/// 6-oscillator inharmonic TR-808 metallic hi-hat synthesizer with resonant
/// bandpass/highpass shaping, asymmetric SwingVCA, two-stage decay, and smooth choke.
pub struct HiHatMetal {
  priv sample_rate : Double
  priv phases : FixedArray[UInt]
  priv increments : FixedArray[UInt]
  priv mut env : Double
  priv mut decay_fast : Double
  priv mut decay_tail : Double
  priv mut choking : Bool
  priv choke_coef : Double
  priv mut tone : Double
  priv bp_filter : ZdfSvf
  priv hp_filter : ZdfSvf
  priv rng : Rng
}

///|
pub fn HiHatMetal::new(
  sample_rate? : Double = 48000.0,
  seed? : UInt = 0x8084A703U,
) -> HiHatMetal {
  let sr = sanitize_sample_rate(sample_rate)
  let h : HiHatMetal = {
    sample_rate: sr,
    phases: FixedArray::make(6, 0U),
    increments: FixedArray::make(6, 0U),
    env: 0.0,
    decay_fast: @math.exp(-1.0 / (0.045 * sr)),
    decay_tail: @math.exp(-1.0 / (0.09 * sr)),
    choking: false,
    choke_coef: @math.exp(-1.0 / (0.003 * sr)),
    tone: 0.7,
    bp_filter: ZdfSvf::new(),
    hp_filter: ZdfSvf::new(),
    rng: Rng::new(seed),
  }
  h.set_osc_frequencies(414.0)
  h.bp_filter.set_freq_q(7800.0, 2.2, sr)
  h.hp_filter.set_freq_q(5200.0, 0.7071, sr)
  h
}

///|
fn HiHatMetal::set_osc_frequencies(self : HiHatMetal, base_hz : Double) -> Unit {
  // Authentic TR-808 / Plaits 6-square inharmonic ratios
  let ratios : FixedArray[Double] = [1.0, 1.304, 1.466, 1.787, 1.932, 2.536]
  let f0 = clamp_double(base_hz, 120.0, 1600.0)
  let sr = self.sample_rate
  for i in 0..<6 {
    let fi = clamp_double(f0 * ratios[i], 40.0, sr * 0.48)
    let step = (fi / sr * 4294967296.0).floor()
    self.increments[i] = step.to_int64().to_uint()
  }
}

///|
/// Trigger closed or open hi-hat while preserving 6-oscillator phases and filter memory.
pub fn HiHatMetal::trigger(
  self : HiHatMetal,
  velocity : Double,
  open? : Bool = false,
  decay? : Double = 0.075,
  tone? : Double = 0.7,
  pitch_hz? : Double = 414.0,
) -> Unit {
  let vel = clamp_double(velocity, 0.0, 1.0)
  self.tone = clamp_double(tone, 0.0, 1.0)
  self.choking = false
  self.set_osc_frequencies(pitch_hz)

  let base_d = clamp_double(decay, 0.015, 2.0)
  let d_sec = if open { clamp_double(base_d * 3.5, 0.08, 2.5) } else { base_d }
  self.decay_fast = @math.exp(-1.0 / (d_sec * 0.45 * self.sample_rate))
  self.decay_tail = @math.exp(-1.0 / (d_sec * 1.15 * self.sample_rate))

  let bp_hz = clamp_double(4200.0 + self.tone * 6500.0, 2000.0, self.sample_rate * 0.44)
  let hp_hz = clamp_double(3000.0 + self.tone * 4500.0, 1500.0, self.sample_rate * 0.42)
  self.bp_filter.set_freq_q(bp_hz, 1.8 + 1.8 * self.tone, self.sample_rate)
  self.hp_filter.set_freq_q(hp_hz, 0.7071, self.sample_rate)

  // Continuous additive trigger energy (never drops sharply to zero)
  let target = (0.35 + 0.65 * vel)
  self.env = clamp_double(if self.env > target { self.env } else { target }, 0.0, 1.2)
}

///|
/// Smoothly choke an open hi-hat (e.g. cut-group closed hat hit) over ~3 ms.
pub fn HiHatMetal::choke(self : HiHatMetal) -> Unit {
  self.choking = true
}

///|
pub fn HiHatMetal::tick(self : HiHatMetal) -> Double {
  let mut bits = 0
  for i in 0..<6 {
    self.phases[i] = self.phases[i] + self.increments[i]
    if (self.phases[i] >> 31) != 0U {
      bits = bits + 1
    }
  }
  let metal = bits.to_double() * (1.0 / 3.0) - 1.0
  let noise = self.rng.next_bipolar() * 0.15
  let colored = self.bp_filter.tick_bp(metal + noise)

  // Asymmetric SwingVCA saturation
  let driven = if colored > 0.0 { colored * 3.2 } else { colored * 0.25 }
  let shaped = driven / (1.0 + driven.abs())
  let vca_out = (shaped + 0.08) * self.env

  // Two-stage envelope decay (or fast choke)
  if self.choking {
    self.env = self.env * self.choke_coef
  } else if self.env > 0.35 {
    self.env = self.env * self.decay_fast
  } else {
    self.env = self.env * self.decay_tail
  }

  let hp_out = self.hp_filter.tick_hp(vca_out)
  sanitize_finite(soft_clip(hp_out * 1.4))
}

///|
pub fn HiHatMetal::render_block(
  self : HiHatMetal,
  out : FixedArray[Double],
  frames : Int,
) -> Unit {
  let n = if frames < out.length() { frames } else { out.length() }
  if n <= 0 {
    return
  }
  for i in 0..<n {
    out[i] = self.tick()
  }
}

///|
pub fn HiHatMetal::envelope_level(self : HiHatMetal) -> Double {
  self.env
}

///|
/// Multi-burst TR-909/808 handclap synthesizer: 4 staggered micro-bursts
/// (0, 10, 20, 30 ms) plus exponential reverb tail through a sample-rate-normalized
/// resonant ~1.25 kHz bandpass filter. Preserves filter & tail state across retriggers.
pub struct Clap909 {
  priv sample_rate : Double
  priv mut elapsed : Int
  priv mut active_burst : Bool
  priv mut burst_vel : Double
  priv mut tail_env : Double
  priv mut tail_decay : Double
  priv mut tone : Double
  priv bp_filter : ZdfSvf
  priv hp_filter : ZdfSvf
  priv rng : Rng
}

///|
pub fn Clap909::new(
  sample_rate? : Double = 48000.0,
  seed? : UInt = 0x909C1A04U,
) -> Clap909 {
  let sr = sanitize_sample_rate(sample_rate)
  let c : Clap909 = {
    sample_rate: sr,
    elapsed: 0,
    active_burst: false,
    burst_vel: 0.0,
    tail_env: 0.0,
    tail_decay: @math.exp(-1.0 / (0.14 * sr)),
    tone: 0.55,
    bp_filter: ZdfSvf::new(),
    hp_filter: ZdfSvf::new(),
    rng: Rng::new(seed),
  }
  c.bp_filter.set_freq_q(1250.0, 2.4, sr)
  c.hp_filter.set_freq_q(420.0, 0.7071, sr)
  c
}

///|
pub fn Clap909::trigger(
  self : Clap909,
  velocity : Double,
  decay? : Double = 0.22,
  tone? : Double = 0.55,
) -> Unit {
  let vel = clamp_double(velocity, 0.0, 1.0)
  let d = clamp_double(decay, 0.04, 1.5)
  self.tone = clamp_double(tone, 0.0, 1.0)
  self.elapsed = 0
  self.active_burst = true
  self.burst_vel = vel
  self.tail_env = clamp_double(self.tail_env + vel * 0.65, 0.0, 1.4)
  self.tail_decay = @math.exp(-1.0 / (d * 0.55 * self.sample_rate))

  let center_hz = clamp_double(950.0 + self.tone * 900.0, 600.0, self.sample_rate * 0.4)
  self.bp_filter.set_freq_q(center_hz, 2.0 + self.tone * 1.4, self.sample_rate)
  self.hp_filter.set_freq_q(350.0 + self.tone * 300.0, 0.7071, self.sample_rate)
}

///|
pub fn Clap909::tick(self : Clap909) -> Double {
  let sr = self.sample_rate
  let mut burst_env = 0.0
  if self.active_burst {
    let t = self.elapsed.to_double() / sr
    // 4 staggered micro-bursts at 0, 10, 20, 30 ms (characteristic analog clap flam)
    let offsets : FixedArray[Double] = [0.0, 0.010, 0.020, 0.030]
    for i in 0..<4 {
      let dt = t - offsets[i]
      if dt >= 0.0 && dt < 0.045 {
        let w = if i == 3 { 1.0 } else { 0.78 }
        burst_env = burst_env + w * @math.exp(-dt * 210.0)
      }
    }
    self.elapsed = self.elapsed + 1
    if t > 0.08 {
      self.active_burst = false
    }
  }

  let env = burst_env * self.burst_vel * 0.6 + self.tail_env * 0.45
  self.tail_env = self.tail_env * self.tail_decay

  let n = self.rng.next_bipolar()
  let shaped = self.hp_filter.tick_hp(self.bp_filter.tick_bp(n * env))
  sanitize_finite(soft_clip(shaped * 2.4))
}

///|
pub fn Clap909::render_block(
  self : Clap909,
  out : FixedArray[Double],
  frames : Int,
) -> Unit {
  let n = if frames < out.length() { frames } else { out.length() }
  if n <= 0 {
    return
  }
  for i in 0..<n {
    out[i] = self.tick()
  }
}

///|
pub fn Clap909::resonator_energy(self : Clap909) -> Double {
  self.bp_filter.energy() + self.tail_env * self.tail_env
}
