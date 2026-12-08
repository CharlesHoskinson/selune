///|
/// Normalized 8-point Fast Walsh-Hadamard orthogonal transform in-place (`scale = 1 / sqrt(8)`).
/// Preserves l2 vector energy: `sum(y[i]^2) == sum(x[i]^2)` up to floating-point rounding.
pub fn hadamard8_inplace(v : FixedArray[Double]) -> Unit {
  hadamard8_scaled_inplace(v, 0.35355339059327376220042218105242)
}

///|
/// Fast 8-point Walsh-Hadamard transform with explicit scaling factor.
/// Passing `scale = 1 / sqrt(8)` yields an exact orthogonal matrix (spectral radius 1.0).
pub fn hadamard8_scaled_inplace(v : FixedArray[Double], scale : Double) -> Unit {
  // Stage 1: stride 1
  let a0 = v[0] + v[1]
  let a1 = v[0] - v[1]
  let a2 = v[2] + v[3]
  let a3 = v[2] - v[3]
  let a4 = v[4] + v[5]
  let a5 = v[4] - v[5]
  let a6 = v[6] + v[7]
  let a7 = v[6] - v[7]
  // Stage 2: stride 2
  let b0 = a0 + a2
  let b1 = a1 + a3
  let b2 = a0 - a2
  let b3 = a1 - a3
  let b4 = a4 + a6
  let b5 = a5 + a7
  let b6 = a4 - a6
  let b7 = a5 - a7
  // Stage 3: stride 4 + orthogonal scale
  v[0] = (b0 + b4) * scale
  v[1] = (b1 + b5) * scale
  v[2] = (b2 + b6) * scale
  v[3] = (b3 + b7) * scale
  v[4] = (b0 - b4) * scale
  v[5] = (b1 - b5) * scale
  v[6] = (b2 - b6) * scale
  v[7] = (b3 - b7) * scale
}

///|
/// Single Schroeder allpass diffuser stage used ahead of the FDN tank.
struct SchroederAllpass {
  line : DelayLine
  delay : Int
  gain : Double
}

///|
fn SchroederAllpass::new(delay : Int, gain : Double) -> SchroederAllpass raise FxError {
  let d = if delay < 2 { 2 } else { delay }
  let line = DelayLine::new(d + 4)
  { line, delay: d, gain: clamp_double(gain, -0.85, 0.85) }
}

///|
fn SchroederAllpass::process(self : SchroederAllpass, x : Double) -> Double {
  let delayed = self.line.read_int(self.delay)
  let v = flush_denormal(x + self.gain * delayed)
  self.line.write(v)
  delayed - self.gain * v
}

///|
fn SchroederAllpass::clear(self : SchroederAllpass) -> Unit {
  self.line.clear()
}

///|
/// Configuration for the 8-channel modulated Hadamard FDN reverberator.
#derive(Debug, Eq)
pub(all) struct FdnReverbConfig {
  rt60_sec : Double
  damping_hz : Double
  mod_depth_samples : Double
  mod_rate_scale : Double
  pre_delay_sec : Double
  mix : Double
  stereo_width : Double
}

///|
/// Musical hall default configuration for `HadamardFdnReverb`.
pub fn FdnReverbConfig::default() -> FdnReverbConfig {
  {
    rt60_sec: 2.4,
    damping_hz: 6500.0,
    mod_depth_samples: 4.5,
    mod_rate_scale: 1.0,
    pre_delay_sec: 0.015,
    mix: 0.35,
    stereo_width: 1.0,
  }
}

///|
/// 8-channel modulated Hadamard Feedback Delay Network reverberator.
/// Uses mutually prime delay lengths, dual 4-stage stereo Schroeder input diffusers,
/// orthogonal Walsh-Hadamard mixing (`1 / sqrt(8)`), per-line RT60 absorption strictly `< 1.0`,
/// one-pole HF damping, and prime-detuned LFO Hermite modulation.
pub struct HadamardFdnReverb {
  priv sample_rate : Double
  priv pre_l : DelayLine
  priv pre_r : DelayLine
  priv pre_delay_samples : Int
  priv diff_l : FixedArray[SchroederAllpass]
  priv diff_r : FixedArray[SchroederAllpass]
  priv lines : FixedArray[DelayLine]
  priv base_delays : FixedArray[Double]
  priv gains : FixedArray[Double]
  priv damp_states : FixedArray[Double]
  priv lfo_phases : FixedArray[Double]
  priv lfo_incs : FixedArray[Double]
  priv scratch : FixedArray[Double]
  priv mut rt60_sec : Double
  priv mut damp_coeff : Double
  priv mod_depth : Double
  priv mut mix : Double
  priv width : Double
}

///|
/// Construct a preallocated 8-channel Hadamard FDN reverberator.
pub fn HadamardFdnReverb::new(
  sample_rate : Double,
  config : FdnReverbConfig,
) -> HadamardFdnReverb raise FxError {
  guard sample_rate > 0.0 && sample_rate.is_finite() else {
    raise InvalidSampleRate(sr=sample_rate)
  }
  guard config.rt60_sec >= 0.05 && config.rt60_sec <= 60.0 else {
    raise InvalidParameter(name="rt60_sec", value=config.rt60_sec)
  }
  let sr_scale = sample_rate / 48000.0
  // Mutually prime hall-scale delay lengths at 48 kHz (22.6 ms .. 67.7 ms)
  let primes_48k : FixedArray[Int] = [
    1087, 1283, 1511, 1777, 2081, 2417, 2801, 3251,
  ]
  let lfo_rates_hz : FixedArray[Double] = [
    0.29, 0.37, 0.43, 0.53, 0.61, 0.71, 0.79, 0.83,
  ]
  let mod_depth = clamp_double(config.mod_depth_samples, 0.0, 24.0)
  let rate_scale = clamp_double(config.mod_rate_scale, 0.0, 4.0)
  let base_delays = FixedArray::make(8, 0.0)
  let gains = FixedArray::make(8, 0.0)
  let lfo_phases = FixedArray::make(8, 0.0)
  let lfo_incs = FixedArray::make(8, 0.0)
  let first_line = DelayLine::new(16)
  let lines = FixedArray::make(8, first_line)
  for i in 0..<8 {
    let scaled = (primes_48k[i].to_double() * sr_scale).round().to_int()
    let len = if scaled < 32 { 32 } else { scaled }
    let needed = len + mod_depth.ceil().to_int() + 16
    lines[i] = DelayLine::new(needed)
    base_delays[i] = len.to_double()
    lfo_phases[i] = i.to_double() * 0.125
    lfo_incs[i] = lfo_rates_hz[i] * rate_scale / sample_rate
  }
  // Dual 4-stage Schroeder diffusers (R offset +23 samples for stereo decorrelation)
  let diff_primes : FixedArray[Int] = [149, 211, 281, 379]
  let diff_gains : FixedArray[Double] = [0.68, 0.65, 0.60, 0.58]
  let d_dummy = SchroederAllpass::new(8, 0.5)
  let diff_l = FixedArray::make(4, d_dummy)
  let diff_r = FixedArray::make(4, d_dummy)
  for i in 0..<4 {
    let dl = (diff_primes[i].to_double() * sr_scale).round().to_int()
    let dr = ((diff_primes[i] + 23).to_double() * sr_scale).round().to_int()
    diff_l[i] = SchroederAllpass::new(if dl < 4 { 4 } else { dl }, diff_gains[i])
    diff_r[i] = SchroederAllpass::new(if dr < 4 { 4 } else { dr }, diff_gains[i])
  }
  let pre_sec = clamp_double(config.pre_delay_sec, 0.0, 0.5)
  let pre_samples = (pre_sec * sample_rate).round().to_int()
  let pre_cap = if pre_samples < 8 { 8 } else { pre_samples + 8 }
  let pre_l = DelayLine::new(pre_cap)
  let pre_r = DelayLine::new(pre_cap)
  let damp_hz = clamp_double(config.damping_hz, 200.0, sample_rate * 0.45)
  let damp_coeff = @math.exp(-TWO_PI * damp_hz / sample_rate)
  let rev : HadamardFdnReverb = {
    sample_rate,
    pre_l,
    pre_r,
    pre_delay_samples: pre_samples,
    diff_l,
    diff_r,
    lines,
    base_delays,
    gains,
    damp_states: FixedArray::make(8, 0.0),
    lfo_phases,
    lfo_incs,
    scratch: FixedArray::make(8, 0.0),
    rt60_sec: config.rt60_sec,
    damp_coeff,
    mod_depth,
    mix: clamp_double(config.mix, 0.0, 1.0),
    width: clamp_double(config.stereo_width, 0.0, 1.0),
  }
  rev.update_rt60_gains()
  rev
}

///|
/// Recompute per-line RT60 absorption gains `g_i = 10^(-3 * L_i / (sr * rt60))`, strictly `< 1.0`.
fn HadamardFdnReverb::update_rt60_gains(self : HadamardFdnReverb) -> Unit {
  let rt60 = clamp_double(self.rt60_sec, 0.05, 60.0)
  for i in 0..<8 {
    let g = @math.pow(10.0, -3.0 * self.base_delays[i] / (self.sample_rate * rt60))
    self.gains[i] = clamp_double(g, 0.0, 0.9995)
  }
}

///|
/// Update RT60 reverberation decay time in seconds (clamped to `[0.05, 60.0]`).
pub fn HadamardFdnReverb::set_rt60(
  self : HadamardFdnReverb,
  rt60_sec : Double,
) -> Unit {
  self.rt60_sec = clamp_double(rt60_sec, 0.05, 60.0)
  self.update_rt60_gains()
}

///|
/// Update one-pole high-frequency damping cutoff in Hz.
pub fn HadamardFdnReverb::set_damping_hz(
  self : HadamardFdnReverb,
  hz : Double,
) -> Unit {
  let fc = clamp_double(hz, 200.0, self.sample_rate * 0.45)
  self.damp_coeff = @math.exp(-TWO_PI * fc / self.sample_rate)
}

///|
/// Update wet/dry mix in `[0.0, 1.0]`.
pub fn HadamardFdnReverb::set_mix(
  self : HadamardFdnReverb,
  mix : Double,
) -> Unit {
  self.mix = clamp_double(mix, 0.0, 1.0)
}

///|
/// Return per-line absorption gain for line `idx` in `0..<8` (always strictly `< 1.0`).
pub fn HadamardFdnReverb::line_gain(self : HadamardFdnReverb, idx : Int) -> Double {
  self.gains[wrap_index(idx, 8)]
}

///|
/// Check that every internal circular buffer write cursor is strictly below its capacity.
pub fn HadamardFdnReverb::all_indices_in_bounds(self : HadamardFdnReverb) -> Bool {
  if self.pre_l.write_index() < 0 ||
    self.pre_l.write_index() >= self.pre_l.capacity() ||
    self.pre_r.write_index() < 0 ||
    self.pre_r.write_index() >= self.pre_r.capacity() {
    return false
  }
  for i in 0..<8 {
    let w = self.lines[i].write_index()
    let c = self.lines[i].capacity()
    if w < 0 || w >= c {
      return false
    }
  }
  true
}

///|
/// Core FDN frame step parameterized by mixing matrix scale.
/// Standard normalized Hadamard uses `scale = 1 / sqrt(8)`; exposed for spectral-radius
/// negative-control testing.
pub fn HadamardFdnReverb::process_frame_with_matrix_scale(
  self : HadamardFdnReverb,
  input : StereoFrame,
  matrix_scale : Double,
) -> StereoFrame {
  // 1. Optional predelay
  let mut xl = input.left
  let mut xr = input.right
  if self.pre_delay_samples > 0 {
    let dl = self.pre_l.read_int(self.pre_delay_samples)
    let dr = self.pre_r.read_int(self.pre_delay_samples)
    self.pre_l.write(xl)
    self.pre_r.write(xr)
    xl = dl
    xr = dr
  }
  // 2. Dual 4-stage Schroeder input diffusion
  for s in 0..<4 {
    xl = self.diff_l[s].process(xl)
    xr = self.diff_r[s].process(xr)
  }
  // 3. Read modulated delay lines with Hermite4 interpolation + one-pole HF damping
  let damp_b = 1.0 - self.damp_coeff
  for i in 0..<8 {
    let phase = self.lfo_phases[i]
    let next_p = phase + self.lfo_incs[i]
    self.lfo_phases[i] = if next_p >= 1.0 { next_p - 1.0 } else { next_p }
    let mod_offset = self.mod_depth * @math.sin(TWO_PI * phase)
    let tap = self.lines[i].read_hermite(self.base_delays[i] + mod_offset)
    let damped = flush_denormal(
      damp_b * tap + self.damp_coeff * self.damp_states[i],
    )
    self.damp_states[i] = damped
    self.scratch[i] = damped * self.gains[i]
  }
  // 4. Stereo decorrelated tap extraction before orthogonal mixing
  // Even lines weight left with alternating signs; odd lines weight right.
  let tap_l = 0.5 *
    (
      self.scratch[0] -
      self.scratch[2] +
      self.scratch[4] -
      self.scratch[6]
    )
  let tap_r = 0.5 *
    (
      self.scratch[1] -
      self.scratch[3] +
      self.scratch[5] -
      self.scratch[7]
    )
  let mid = 0.5 * (tap_l + tap_r)
  let side = 0.5 * (tap_l - tap_r) * self.width
  let wet_l = mid + side
  let wet_r = mid - side
  // 5. Orthogonal Walsh-Hadamard feedback mixing + stereo-alternating input injection
  hadamard8_scaled_inplace(self.scratch, matrix_scale)
  let inj = 0.35355339059327376
  self.lines[0].write(self.scratch[0] + xl * inj)
  self.lines[1].write(self.scratch[1] + xr * inj)
  self.lines[2].write(self.scratch[2] - xl * inj)
  self.lines[3].write(self.scratch[3] - xr * inj)
  self.lines[4].write(self.scratch[4] + xl * inj)
  self.lines[5].write(self.scratch[5] - xr * inj)
  self.lines[6].write(self.scratch[6] - xl * inj)
  self.lines[7].write(self.scratch[7] + xr * inj)
  let dry_g = 1.0 - self.mix
  {
    left: input.left * dry_g + wet_l * self.mix,
    right: input.right * dry_g + wet_r * self.mix,
  }
}

///|
/// Process one stereo frame with exact normalized orthogonal Hadamard mixing (`scale = 1/sqrt(8)`).
pub fn HadamardFdnReverb::process_frame(
  self : HadamardFdnReverb,
  input : StereoFrame,
) -> StereoFrame {
  self.process_frame_with_matrix_scale(input, 0.35355339059327376220042218105242)
}

///|
/// Reset all delay lines, diffusers, and damping filters to silence.
pub fn HadamardFdnReverb::reset(self : HadamardFdnReverb) -> Unit {
  self.pre_l.clear()
  self.pre_r.clear()
  for i in 0..<4 {
    self.diff_l[i].clear()
    self.diff_r[i].clear()
  }
  for i in 0..<8 {
    self.lines[i].clear()
    self.damp_states[i] = 0.0
    self.scratch[i] = 0.0
    self.lfo_phases[i] = i.to_double() * 0.125
  }
}

///|
pub impl StereoFx for HadamardFdnReverb with fn process_frame(self, input) {
  HadamardFdnReverb::process_frame(self, input)
}

///|
pub impl StereoFx for HadamardFdnReverb with fn reset(self) {
  HadamardFdnReverb::reset(self)
}

///|
pub impl StereoFx for HadamardFdnReverb with fn latency_samples(_self) {
  0
}
