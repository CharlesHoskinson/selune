///|
#derive(Debug, Eq)
pub(all) enum Waveform {
  Sine
  PolyBlepSaw
  PolyBlepPulse(Double)
  PolyBlampTriangle
  DpwSaw
  NoiseWhite
  NoisePink
}

///|
/// Naive (un-antialiased) rising sawtooth on `[0.0, 1.0)`, exposed for spectral comparison.
pub fn naive_saw(phase : Double) -> Double {
  2.0 * wrap_phase(phase) - 1.0
}

///|
/// Naive (un-antialiased) DC-balanced pulse wave on `[0.0, 1.0)`.
pub fn naive_pulse(phase : Double, pw : Double) -> Double {
  let w = clamp_double(pw, 0.01, 0.99)
  let p = wrap_phase(phase)
  let raw = if p < w { 1.0 } else { -1.0 }
  raw + 1.0 - 2.0 * w
}

///|
/// Naive (un-antialiased) triangle wave starting at `0.0` and peaking at `phase = 0.25`.
pub fn naive_triangle(phase : Double) -> Double {
  let p = wrap_phase(phase)
  if p < 0.25 {
    4.0 * p
  } else if p < 0.75 {
    2.0 - 4.0 * p
  } else {
    4.0 * p - 4.0
  }
}

///|
/// Band-limited 4-point PolyBLEP sawtooth on `[0.0, 1.0)` for signed step `dt`.
pub fn polyblep_saw_sample(phase : Double, dt : Double) -> Double {
  let p = wrap_phase(phase)
  2.0 * p - 1.0 - polyblep4(p, dt)
}

///|
/// Band-limited 4-point PolyBLEP pulse wave (DC-free) on `[0.0, 1.0)` for signed step `dt`.
pub fn polyblep_pulse_sample(
  phase : Double,
  dt : Double,
  pw : Double,
) -> Double {
  let w = clamp_double(pw, 0.01, 0.99)
  let p = wrap_phase(phase)
  // Equivalent to subtracting two phase-shifted PolyBLEP saws (naturally DC-free
  // and stable even when `w` is narrow relative to `|dt|`).
  let s1 = polyblep_saw_sample(p, dt)
  let s2 = polyblep_saw_sample(wrap_phase(p - w), dt)
  s2 - s1
}

///|
/// Band-limited 4-point PolyBLAMP triangle wave on `[0.0, 1.0)` for signed step `dt`.
/// Preserves exact `[-1.0, 1.0]` range via inward corner rounding (Esqueda et al., DAFx-16).
pub fn polyblamp_triangle_sample(phase : Double, dt : Double) -> Double {
  let p = wrap_phase(phase)
  let raw = naive_triangle(p)
  let peak_corr = -8.0 * polyblamp_at(p, 0.25, dt)
  let trough_corr = 8.0 * polyblamp_at(p, 0.75, dt)
  raw + peak_corr + trough_corr
}

///|
/// 4th-order DPW quartic saw polynomial `(x^4 - 2x^2) / 24` (`C^2` continuous at wrap `x = +/-1`).
fn dpw4_poly(p : Double) -> Double {
  let x = 2.0 * wrap_phase(p) - 1.0
  let x2 = x * x
  (x2 * x2 - 2.0 * x2) / 24.0
}

///|
/// 4th-order DPW sawtooth (3rd finite difference of quartic generator) with Surge-style
/// analytic wrap-away fallback, resilient to extreme FM, negative TZFM, and pitch sweeps.
pub fn dpw3_saw_sample(phase : Double, dt : Double) -> Double {
  let adt = dt.abs()
  let p = wrap_phase(phase)
  if adt <= 1.0e-4 {
    return 2.0 * p - 1.0
  }
  let p1 = wrap_phase(p - dt)
  let p2 = wrap_phase(p - 2.0 * dt)
  let p3 = wrap_phase(p - 3.0 * dt)
  // Away from the wrap discontinuity, the 3rd difference of `(x^4 - 2x^2)/24` equals
  // the exact analytic saw at the stencil center `p - 1.5*dt`.
  let near_wrap = if dt > 0.0 {
    p < 3.0 * adt
  } else {
    p > 1.0 - 3.0 * adt
  }
  if !near_wrap {
    2.0 * wrap_phase(p - 1.5 * dt) - 1.0
  } else {
    let d3 = dpw4_poly(p) -
      3.0 * dpw4_poly(p1) +
      3.0 * dpw4_poly(p2) -
      dpw4_poly(p3)
    clamp_double(d3 / (8.0 * dt * dt * dt), -1.25, 1.25)
  }
}

///|
/// Band-limited multi-waveform oscillator with Double phase accumulator, TZFM support,
/// and allocation-free pink/white noise state.
pub struct Oscillator {
  mut waveform : Waveform
  mut phase : Double
  rng : Rng
  pink : FixedArray[Double]
}

///|
pub fn Oscillator::new(waveform : Waveform, seed? : UInt = 0x12345678U) -> Oscillator {
  { waveform, phase: 0.0, rng: Rng::new(seed), pink: FixedArray::make(7, 0.0) }
}

///|
pub fn Oscillator::phase(self : Oscillator) -> Double {
  self.phase
}

///|
pub fn Oscillator::set_phase(self : Oscillator, phase : Double) -> Unit {
  self.phase = wrap_phase(phase)
}

///|
pub fn Oscillator::set_waveform(self : Oscillator, waveform : Waveform) -> Unit {
  self.waveform = waveform
}

///|
fn Oscillator::tick_pink(self : Oscillator) -> Double {
  let white = self.rng.bipolar()
  let b = self.pink
  b[0] = 0.99886 * b[0] + white * 0.0555179
  b[1] = 0.99332 * b[1] + white * 0.0750759
  b[2] = 0.96900 * b[2] + white * 0.1538520
  b[3] = 0.86650 * b[3] + white * 0.3104856
  b[4] = 0.55000 * b[4] + white * 0.5329522
  b[5] = -0.7616 * b[5] - white * 0.0168980
  let out = (b[0] + b[1] + b[2] + b[3] + b[4] + b[5] + b[6] + white * 0.5362) *
    0.11
  b[6] = white * 0.115926
  clamp_double(out, -1.0, 1.0)
}

///|
fn Oscillator::tick_with_dt(self : Oscillator, dt_raw : Double) -> Double {
  let dt = clamp_double(dt_raw, -MAX_NORM_FREQ, MAX_NORM_FREQ)
  let p = self.phase
  let sample = match self.waveform {
    Sine => @math.sin(TAU * p)
    PolyBlepSaw => polyblep_saw_sample(p, dt)
    PolyBlepPulse(pw) => polyblep_pulse_sample(p, dt, pw)
    PolyBlampTriangle => polyblamp_triangle_sample(p, dt)
    DpwSaw => dpw3_saw_sample(p, dt)
    NoiseWhite => self.rng.bipolar()
    NoisePink => self.tick_pink()
  }
  self.phase = wrap_phase(p + dt)
  sample
}

///|
/// Advances one sample at `freq_hz` Hz and `sample_rate` Hz.
pub fn Oscillator::tick(
  self : Oscillator,
  freq_hz : Double,
  sample_rate : Double,
) -> Double {
  if sample_rate <= 0.0 || sample_rate.is_nan() || freq_hz.is_nan() {
    return 0.0
  }
  self.tick_with_dt(freq_hz / sample_rate)
}

///|
/// Advances one sample under Through-Zero Linear FM: instantaneous frequency
/// `freq_hz + fm_hz` may cross zero and run negative with smooth signed phase reversal.
pub fn Oscillator::tick_tzfm(
  self : Oscillator,
  freq_hz : Double,
  fm_hz : Double,
  sample_rate : Double,
) -> Double {
  if sample_rate <= 0.0 ||
    sample_rate.is_nan() ||
    freq_hz.is_nan() ||
    fm_hz.is_nan() {
    return 0.0
  }
  self.tick_with_dt((freq_hz + fm_hz) / sample_rate)
}

///|
/// Allocation-free block renderer writing `frames` samples into `out`.
pub fn Oscillator::render_block(
  self : Oscillator,
  freq_hz : Double,
  sample_rate : Double,
  out : FixedArray[Double],
  frames : Int,
) -> Unit {
  let n = if frames < out.length() { frames } else { out.length() }
  for i = 0; i < n; i = i + 1 {
    out[i] = self.tick(freq_hz, sample_rate)
  }
}
