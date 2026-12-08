///|
/// Built-in physical modal resonator presets derived from PDE eigenvalues.
#derive(Debug, Eq)
pub(all) enum ModalPreset {
  Marimba
  Vibraphone
  Bell
  SteelDrum
  Woodblock
}

///|
/// Parallel bank of up to 16 independent 2-pole modal resonators with Hertzian
/// raised-cosine mallet contact exciter. Pole radii are strictly clamped `< 0.9999`.
/// Retriggering preserves existing resonator states (`y1`, `y2`) without zeroing.
pub struct ModalBank {
  priv sample_rate : Double
  priv mut active_modes : Int
  priv mut base_freq : Double
  priv mode_freq : FixedArray[Double]
  priv mode_radius : FixedArray[Double]
  priv mode_a1 : FixedArray[Double]
  priv mode_a2 : FixedArray[Double]
  priv mode_b0 : FixedArray[Double]
  priv mode_y1 : FixedArray[Double]
  priv mode_y2 : FixedArray[Double]
  priv mut mallet_pos : Int
  priv mut mallet_len : Int
  priv mut mallet_amp : Double
  priv mut mallet_noise_amt : Double
  priv rng : Rng
}

///|
pub fn ModalBank::new(
  sample_rate? : Double = 48000.0,
  preset? : ModalPreset = ModalPreset::Marimba,
  base_freq? : Double = 261.625565,
  seed? : UInt = 0x2468ACE1U,
) -> ModalBank {
  let sr = sanitize_sample_rate(sample_rate)
  let bank : ModalBank = {
    sample_rate: sr,
    active_modes: 0,
    base_freq: clamp_double(base_freq, 20.0, sr * 0.4),
    mode_freq: FixedArray::make(MAX_MODAL_MODES, 0.0),
    mode_radius: FixedArray::make(MAX_MODAL_MODES, 0.0),
    mode_a1: FixedArray::make(MAX_MODAL_MODES, 0.0),
    mode_a2: FixedArray::make(MAX_MODAL_MODES, 0.0),
    mode_b0: FixedArray::make(MAX_MODAL_MODES, 0.0),
    mode_y1: FixedArray::make(MAX_MODAL_MODES, 0.0),
    mode_y2: FixedArray::make(MAX_MODAL_MODES, 0.0),
    mallet_pos: 0,
    mallet_len: 0,
    mallet_amp: 0.0,
    mallet_noise_amt: 0.0,
    rng: Rng::new(seed),
  }
  bank.load_preset(preset, base_freq)
  bank
}

///|
/// Configure a single mode `idx in 0..<16`. Explicitly sanitizes `pole_radius`
/// strictly below `0.9999` (`< 1.0`) to prevent exponential blowup.
pub fn ModalBank::set_mode(
  self : ModalBank,
  idx : Int,
  freq_hz : Double,
  pole_radius : Double,
  gain : Double,
) -> Unit {
  if idx < 0 || idx >= MAX_MODAL_MODES {
    return
  }
  let safe_f = clamp_double(freq_hz, 15.0, self.sample_rate * 0.45)
  let r = sanitize_pole_radius(pole_radius)
  let safe_g = clamp_double(gain, -4.0, 4.0)
  let theta = TAU * safe_f / self.sample_rate
  self.mode_freq[idx] = safe_f
  self.mode_radius[idx] = r
  self.mode_a1[idx] = 2.0 * r * @math.cos(theta)
  self.mode_a2[idx] = r * r
  // Impulse-invariant amplitude-normalized input gain: h[n] = g * r^(n+1) * sin((n+1)*theta)
  // Scales by 0.25 headroom so parallel multi-mode sums stay cleanly within musical bounds.
  let sin_t = @math.sin(theta)
  self.mode_b0[idx] = 0.25 * safe_g * r * (if sin_t.abs() < 0.005 { 0.005 } else { sin_t })
  if idx + 1 > self.active_modes {
    self.active_modes = idx + 1
  }
}

///|
fn configure_modes_from_ratios(
  bank : ModalBank,
  base_freq : Double,
  ratios : FixedArray[Double],
  gains : FixedArray[Double],
  base_decay_sec : Double,
  loss_alpha : Double,
) -> Unit {
  let sr = bank.sample_rate
  let f0 = clamp_double(base_freq, 25.0, sr * 0.35)
  bank.base_freq = f0
  let count = if ratios.length() < MAX_MODAL_MODES {
    ratios.length()
  } else {
    MAX_MODAL_MODES
  }
  let mut active = 0
  for i in 0..<MAX_MODAL_MODES {
    if i < count {
      let fm = f0 * ratios[i]
      if fm < sr * 0.44 {
        // Frequency-dependent decay: tau_m = tau_0 * (f0 / fm)^alpha
        let tau = clamp_double(
          base_decay_sec * @math.pow(1.0 / ratios[i], loss_alpha),
          0.008,
          6.0,
        )
        // r = exp(-3 / (tau * sr)) (~ -26 dB per tau, ~ -60 dB at ~2.3*tau)
        let r = @math.exp(-3.0 / (tau * sr))
        bank.set_mode(active, fm, r, gains[i])
        active = active + 1
      }
    }
  }
  // Zero unused mode gains without clearing active state
  for i in active..<MAX_MODAL_MODES {
    bank.mode_radius[i] = 0.0
    bank.mode_a1[i] = 0.0
    bank.mode_a2[i] = 0.0
    bank.mode_b0[i] = 0.0
    bank.mode_y1[i] = 0.0
    bank.mode_y2[i] = 0.0
  }
  bank.active_modes = active
}

///|
/// Load one of the 5 built-in physical percussion presets.
pub fn ModalBank::load_preset(
  self : ModalBank,
  preset : ModalPreset,
  base_freq : Double,
  decay_scale? : Double = 1.0,
) -> Unit {
  let ds = clamp_double(decay_scale, 0.1, 4.0)
  match preset {
    ModalPreset::Marimba => {
      // Undercut rosewood bar: aligned 4.0x overtone, rapid woody high-frequency damping
      let ratios : FixedArray[Double] = [
        1.0, 3.98, 9.21, 13.42, 18.1, 22.8, 28.4, 34.1,
      ]
      let gains : FixedArray[Double] = [
        1.0, 0.42, 0.22, 0.12, 0.07, 0.04, 0.025, 0.015,
      ]
      configure_modes_from_ratios(self, base_freq, ratios, gains, 0.45 * ds, 1.35)
    }
    ModalPreset::Vibraphone => {
      // Undercut aluminum bar: long sustain, harmonic 4.0x and 9.0x partials
      let ratios : FixedArray[Double] = [
        1.0, 4.0, 9.02, 15.65, 22.1, 29.5, 37.2, 45.8,
      ]
      let gains : FixedArray[Double] = [
        1.0, 0.48, 0.26, 0.16, 0.10, 0.06, 0.04, 0.025,
      ]
      configure_modes_from_ratios(self, base_freq, ratios, gains, 1.65 * ds, 0.45)
    }
    ModalPreset::Bell => {
      // Tuned church bell hierarchy: hum 0.5, prime 1.0, minor-3rd tierce 1.189, quint 1.5, nominal 2.0
      let ratios : FixedArray[Double] = [
        0.5, 1.0, 1.189, 1.5, 2.0, 2.514, 2.74, 3.0, 3.34, 4.0, 4.78, 5.42,
      ]
      let gains : FixedArray[Double] = [
        0.55, 1.0, 0.68, 0.52, 0.82, 0.34, 0.40, 0.28, 0.22, 0.30, 0.16, 0.12,
      ]
      configure_modes_from_ratios(self, base_freq, ratios, gains, 1.9 * ds, 0.55)
    }
    ModalPreset::SteelDrum => {
      // Trinidadian steel pan: tuned octave + fifth + shimmering coupled plate modes
      let ratios : FixedArray[Double] = [
        1.0, 2.0, 2.98, 4.03, 5.14, 6.28, 7.62, 9.11, 10.75, 12.4,
      ]
      let gains : FixedArray[Double] = [
        1.0, 0.72, 0.48, 0.32, 0.20, 0.14, 0.10, 0.07, 0.05, 0.035,
      ]
      configure_modes_from_ratios(self, base_freq, ratios, gains, 0.85 * ds, 0.65)
    }
    ModalPreset::Woodblock => {
      // Hollow resonant cavity + dense wooden body modes
      let ratios : FixedArray[Double] = [
        1.0, 2.38, 3.87, 5.41, 7.12, 9.05, 11.4, 14.2,
      ]
      let gains : FixedArray[Double] = [
        1.0, 0.58, 0.35, 0.22, 0.14, 0.08, 0.05, 0.03,
      ]
      configure_modes_from_ratios(self, base_freq, ratios, gains, 0.14 * ds, 1.55)
    }
  }
}

///|
/// Excite the resonator bank with a Hertzian raised-cosine mallet impulse.
/// Preserves existing resonator states (`y1`, `y2`) across retriggers.
pub fn ModalBank::strike(
  self : ModalBank,
  velocity : Double,
  hardness? : Double = 0.65,
) -> Unit {
  let vel = clamp_double(velocity, 0.0, 1.0)
  let hard = clamp_double(hardness, 0.0, 1.0)
  // Contact duration T_c: 0.7 ms (hard) to 12 ms (soft), scaled by v^(-1/5)
  let base_ms = 12.0 - 11.3 * hard
  let vel_scale = @math.pow(clamp_double(vel, 0.05, 1.0), -0.2)
  let tc_sec = clamp_double(base_ms * 0.001 * vel_scale, 0.0005, 0.018)
  let len = (tc_sec * self.sample_rate).floor().to_int()
  self.mallet_pos = 0
  self.mallet_len = if len < 4 { 4 } else { len }
  self.mallet_amp = vel * (0.6 + 1.2 * hard)
  self.mallet_noise_amt = 0.18 * hard * vel
}

///|
pub fn ModalBank::reset(self : ModalBank) -> Unit {
  for i in 0..<MAX_MODAL_MODES {
    self.mode_y1[i] = 0.0
    self.mode_y2[i] = 0.0
  }
  self.mallet_pos = 0
  self.mallet_len = 0
  self.mallet_amp = 0.0
  self.mallet_noise_amt = 0.0
}

///|
/// Advance all active parallel modal resonators by one sample.
pub fn ModalBank::tick(self : ModalBank, external_exc? : Double = 0.0) -> Double {
  let mut exc = sanitize_finite(external_exc)
  if self.mallet_pos < self.mallet_len {
    let len_f = self.mallet_len.to_double()
    let phase = self.mallet_pos.to_double() / len_f
    // Area-normalized raised-cosine force pulse (integral over [0, T_c] == mallet_amp)
    let raised_cos = (1.0 - @math.cos(TAU * phase)) / len_f
    let impact_noise = self.rng.next_bipolar() * self.mallet_noise_amt / len_f.sqrt()
    exc = exc + raised_cos * self.mallet_amp + impact_noise
    self.mallet_pos = self.mallet_pos + 1
  }

  let mut sum = 0.0
  let n = self.active_modes
  for i in 0..<n {
    let y1 = self.mode_y1[i]
    let y2 = self.mode_y2[i]
    let y = sanitize_finite(
      self.mode_a1[i] * y1 - self.mode_a2[i] * y2 + self.mode_b0[i] * exc,
    )
    self.mode_y2[i] = y1
    self.mode_y1[i] = y
    sum = sum + y
  }
  sanitize_finite(sum)
}

///|
pub fn ModalBank::render_block(
  self : ModalBank,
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
pub fn ModalBank::active_modes(self : ModalBank) -> Int {
  self.active_modes
}

///|
pub fn ModalBank::base_freq(self : ModalBank) -> Double {
  self.base_freq
}

///|
pub fn ModalBank::mode_radius(self : ModalBank, idx : Int) -> Double {
  if idx < 0 || idx >= MAX_MODAL_MODES {
    0.0
  } else {
    self.mode_radius[idx]
  }
}

///|
pub fn ModalBank::resonator_energy(self : ModalBank) -> Double {
  let mut sum = 0.0
  for i in 0..<self.active_modes {
    let y1 = self.mode_y1[i]
    let y2 = self.mode_y2[i]
    sum = sum + y1 * y1 + y2 * y2
  }
  sum
}
