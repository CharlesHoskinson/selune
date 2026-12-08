///|
/// Direct Form II Transposed 2nd-order biquad filter used for BBD anti-aliasing/reconstruction
/// and 4th-order Linkwitz-Riley bass-mono crossovers.
struct Biquad {
  b0 : Double
  b1 : Double
  b2 : Double
  a1 : Double
  a2 : Double
  mut z1 : Double
  mut z2 : Double
}

///|
fn Biquad::butterworth_lowpass(sample_rate : Double, cutoff_hz : Double) -> Biquad {
  let fc = clamp_double(cutoff_hz, 10.0, sample_rate * 0.45)
  let w0 = TWO_PI * fc / sample_rate
  let cos_w0 = @math.cos(w0)
  let sin_w0 = @math.sin(w0)
  let alpha = sin_w0 / 1.4142135623730951
  let a0 = 1.0 + alpha
  {
    b0: (1.0 - cos_w0) * 0.5 / a0,
    b1: (1.0 - cos_w0) / a0,
    b2: (1.0 - cos_w0) * 0.5 / a0,
    a1: -2.0 * cos_w0 / a0,
    a2: (1.0 - alpha) / a0,
    z1: 0.0,
    z2: 0.0,
  }
}

///|
fn Biquad::butterworth_highpass(sample_rate : Double, cutoff_hz : Double) -> Biquad {
  let fc = clamp_double(cutoff_hz, 10.0, sample_rate * 0.45)
  let w0 = TWO_PI * fc / sample_rate
  let cos_w0 = @math.cos(w0)
  let sin_w0 = @math.sin(w0)
  let alpha = sin_w0 / 1.4142135623730951
  let a0 = 1.0 + alpha
  {
    b0: (1.0 + cos_w0) * 0.5 / a0,
    b1: -(1.0 + cos_w0) / a0,
    b2: (1.0 + cos_w0) * 0.5 / a0,
    a1: -2.0 * cos_w0 / a0,
    a2: (1.0 - alpha) / a0,
    z1: 0.0,
    z2: 0.0,
  }
}

///|
fn Biquad::process(self : Biquad, x : Double) -> Double {
  let y = self.b0 * x + self.z1
  self.z1 = flush_denormal(self.b1 * x - self.a1 * y + self.z2)
  self.z2 = flush_denormal(self.b2 * x - self.a2 * y)
  flush_denormal(y)
}

///|
fn Biquad::reset(self : Biquad) -> Unit {
  self.z1 = 0.0
  self.z2 = 0.0
}

///|
/// Configuration for `BbdChorus`.
#derive(Debug, Eq)
pub(all) struct BbdChorusConfig {
  rate_hz : Double
  depth_ms : Double
  center_delay_ms : Double
  bbd_cutoff_hz : Double
  feedback : Double
  mix : Double
  stereo_spread : Double
}

///|
/// Vintage stereo ensemble default configuration for `BbdChorus`.
pub fn BbdChorusConfig::default() -> BbdChorusConfig {
  {
    rate_hz: 0.65,
    depth_ms: 4.5,
    center_delay_ms: 11.0,
    bbd_cutoff_hz: 9500.0,
    feedback: 0.12,
    mix: 0.45,
    stereo_spread: 0.25,
  }
}

///|
/// Stereo 3-tap quadrature BBD chorus with mono-to-stereo promotion, Hermite4 interpolation,
/// BBD pre/post lowpass filtering, and gentle compander saturation.
pub struct BbdChorus {
  priv sample_rate : Double
  priv line_l : DelayLine
  priv line_r : DelayLine
  priv pre_lp_l : Biquad
  priv pre_lp_r : Biquad
  priv post_lp_l : Biquad
  priv post_lp_r : Biquad
  priv phases : FixedArray[Double]
  priv rate_mults : FixedArray[Double]
  priv rate_hz : Double
  priv depth_samples : Double
  priv center_samples : Double
  priv feedback : Double
  priv mix : Double
  priv stereo_spread : Double
  priv mut fb_l : Double
  priv mut fb_r : Double
}

///|
/// Construct a stereo BBD chorus.
pub fn BbdChorus::new(
  sample_rate : Double,
  config : BbdChorusConfig,
) -> BbdChorus raise FxError {
  guard sample_rate > 0.0 && sample_rate.is_finite() else {
    raise InvalidSampleRate(sr=sample_rate)
  }
  let max_ms = clamp_double(config.center_delay_ms + config.depth_ms + 8.0, 12.0, 80.0)
  let cap_samples = (max_ms * 0.001 * sample_rate).ceil().to_int()
  let line_l = DelayLine::new(if cap_samples < 32 { 32 } else { cap_samples })
  let line_r = DelayLine::new(if cap_samples < 32 { 32 } else { cap_samples })
  let fc = clamp_double(config.bbd_cutoff_hz, 1200.0, sample_rate * 0.44)
  {
    sample_rate,
    line_l,
    line_r,
    pre_lp_l: Biquad::butterworth_lowpass(sample_rate, fc),
    pre_lp_r: Biquad::butterworth_lowpass(sample_rate, fc),
    post_lp_l: Biquad::butterworth_lowpass(sample_rate, fc),
    post_lp_r: Biquad::butterworth_lowpass(sample_rate, fc),
    phases: [0.0, 0.3333333333333333, 0.6666666666666666],
    rate_mults: [0.83, 1.0, 1.27],
    rate_hz: clamp_double(config.rate_hz, 0.05, 12.0),
    depth_samples: clamp_double(config.depth_ms, 0.1, 20.0) * 0.001 * sample_rate,
    center_samples: clamp_double(config.center_delay_ms, 2.0, 40.0) * 0.001 * sample_rate,
    feedback: clamp_double(config.feedback, -0.75, 0.75),
    mix: clamp_double(config.mix, 0.0, 1.0),
    stereo_spread: clamp_double(config.stereo_spread, 0.0, 0.5),
    fb_l: 0.0,
    fb_r: 0.0,
  }
}

///|
/// Process one stereo frame through the BBD chorus (promotes identical L/R mono inputs into stereo).
pub fn BbdChorus::process_frame(
  self : BbdChorus,
  input : StereoFrame,
) -> StereoFrame {
  // BBD input anti-aliasing LPF + subtle soft compander
  let drive_l = @math.tanh(self.pre_lp_l.process(input.left + self.fb_l * self.feedback))
  let drive_r = @math.tanh(self.pre_lp_r.process(input.right + self.fb_r * self.feedback))
  self.line_l.write(drive_l)
  self.line_r.write(drive_r)
  let mut sum_l = 0.0
  let mut sum_r = 0.0
  for k in 0..<3 {
    let p = self.phases[k]
    let next_p = p + self.rate_hz * self.rate_mults[k] / self.sample_rate
    self.phases[k] = if next_p >= 1.0 { next_p - 1.0 } else { next_p }
    let mod_l = @math.sin(TWO_PI * p)
    let mod_r = @math.sin(TWO_PI * (p + self.stereo_spread))
    let d_l = clamp_double(self.center_samples + self.depth_samples * mod_l, 1.0, (self.line_l.capacity() - 4).to_double())
    let d_r = clamp_double(self.center_samples + self.depth_samples * mod_r, 1.0, (self.line_r.capacity() - 4).to_double())
    sum_l = sum_l + self.line_l.read_hermite(d_l)
    sum_r = sum_r + self.line_r.read_hermite(d_r)
  }
  let wet_l = self.post_lp_l.process(sum_l / 3.0)
  let wet_r = self.post_lp_r.process(sum_r / 3.0)
  self.fb_l = wet_l
  self.fb_r = wet_r
  let dry_g = 1.0 - self.mix
  {
    left: input.left * dry_g + wet_l * self.mix,
    right: input.right * dry_g + wet_r * self.mix,
  }
}

///|
/// Reset chorus delay lines and BBD filter states.
pub fn BbdChorus::reset(self : BbdChorus) -> Unit {
  self.line_l.clear()
  self.line_r.clear()
  self.pre_lp_l.reset()
  self.pre_lp_r.reset()
  self.post_lp_l.reset()
  self.post_lp_r.reset()
  self.phases[0] = 0.0
  self.phases[1] = 0.3333333333333333
  self.phases[2] = 0.6666666666666666
  self.fb_l = 0.0
  self.fb_r = 0.0
}

///|
pub impl StereoFx for BbdChorus with fn process_frame(self, input) {
  BbdChorus::process_frame(self, input)
}

///|
pub impl StereoFx for BbdChorus with fn reset(self) {
  BbdChorus::reset(self)
}

///|
pub impl StereoFx for BbdChorus with fn latency_samples(_self) {
  0
}

///|
/// Configuration for `StereoPhaser` supporting 4-stage or 6-stage allpass cascades.
#derive(Debug, Eq)
pub(all) struct StereoPhaserConfig {
  stages : Int
  rate_hz : Double
  min_hz : Double
  max_hz : Double
  feedback : Double
  depth : Double
  stereo_phase : Double
}

///|
/// Default 4-stage stereo phaser configuration.
pub fn StereoPhaserConfig::default() -> StereoPhaserConfig {
  {
    stages: 4,
    rate_hz: 0.45,
    min_hz: 300.0,
    max_hz: 2800.0,
    feedback: 0.5,
    depth: 0.8,
    stereo_phase: 0.25,
  }
}

///|
/// Multi-stage (4/6/8) stereo allpass phaser with quadrature stereo LFO phase offset,
/// resonance feedback, and smooth per-sample allpass coefficient modulation.
pub struct StereoPhaser {
  priv sample_rate : Double
  priv stages : Int
  priv x_l : FixedArray[Double]
  priv y_l : FixedArray[Double]
  priv x_r : FixedArray[Double]
  priv y_r : FixedArray[Double]
  priv mut phase : Double
  priv rate_hz : Double
  priv min_hz : Double
  priv max_hz : Double
  priv feedback : Double
  priv depth : Double
  priv stereo_phase : Double
  priv mut fb_l : Double
  priv mut fb_r : Double
}

///|
/// Construct a stereo phaser with `stages` clamped to `[2, 8]` (supports 4- and 6-stage modes).
pub fn StereoPhaser::new(
  sample_rate : Double,
  config : StereoPhaserConfig,
) -> StereoPhaser raise FxError {
  guard sample_rate > 0.0 && sample_rate.is_finite() else {
    raise InvalidSampleRate(sr=sample_rate)
  }
  guard config.stages == 4 || config.stages == 6 || (config.stages >= 2 && config.stages <= 8) else {
    raise InvalidParameter(name="stages", value=config.stages.to_double())
  }
  let lo = clamp_double(config.min_hz, 40.0, sample_rate * 0.42)
  let hi = clamp_double(config.max_hz, lo + 10.0, sample_rate * 0.45)
  {
    sample_rate,
    stages: config.stages,
    x_l: FixedArray::make(config.stages, 0.0),
    y_l: FixedArray::make(config.stages, 0.0),
    x_r: FixedArray::make(config.stages, 0.0),
    y_r: FixedArray::make(config.stages, 0.0),
    phase: 0.0,
    rate_hz: clamp_double(config.rate_hz, 0.01, 20.0),
    min_hz: lo,
    max_hz: hi,
    feedback: clamp_double(config.feedback, -0.92, 0.92),
    depth: clamp_double(config.depth, 0.0, 1.0),
    stereo_phase: clamp_double(config.stereo_phase, 0.0, 0.5),
    fb_l: 0.0,
    fb_r: 0.0,
  }
}

///|
/// Compute 1st-order bilinear allpass coefficient for break frequency `hz`.
fn allpass1_coeff(hz : Double, sr : Double) -> Double {
  let t = @math.tan(@math.PI * clamp_double(hz / sr, 1.0e-4, 0.46))
  (1.0 - t) / (1.0 + t)
}

///|
/// Return the number of cascaded allpass stages.
pub fn StereoPhaser::stages(self : StereoPhaser) -> Int {
  self.stages
}

///|
/// Process one stereo frame through the allpass cascade.
pub fn StereoPhaser::process_frame(
  self : StereoPhaser,
  input : StereoFrame,
) -> StereoFrame {
  let next_p = self.phase + self.rate_hz / self.sample_rate
  self.phase = if next_p >= 1.0 { next_p - 1.0 } else { next_p }
  let u_l = 0.5 * (1.0 + @math.sin(TWO_PI * self.phase))
  let u_r = 0.5 * (1.0 + @math.sin(TWO_PI * (self.phase + self.stereo_phase)))
  // Exponential frequency sweep for perceptually linear notch motion
  let ratio = self.max_hz / self.min_hz
  let hz_l = self.min_hz * @math.pow(ratio, u_l)
  let hz_r = self.min_hz * @math.pow(ratio, u_r)
  let a_l = allpass1_coeff(hz_l, self.sample_rate)
  let a_r = allpass1_coeff(hz_r, self.sample_rate)
  let mut sig_l = input.left + self.fb_l * self.feedback
  let mut sig_r = input.right + self.fb_r * self.feedback
  for s in 0..<self.stages {
    let yl = flush_denormal(-a_l * sig_l + self.x_l[s] + a_l * self.y_l[s])
    self.x_l[s] = sig_l
    self.y_l[s] = yl
    sig_l = yl
    let yr = flush_denormal(-a_r * sig_r + self.x_r[s] + a_r * self.y_r[s])
    self.x_r[s] = sig_r
    self.y_r[s] = yr
    sig_r = yr
  }
  self.fb_l = sig_l
  self.fb_r = sig_r
  let norm = 1.0 / (1.0 + self.depth)
  {
    left: (input.left + self.depth * sig_l) * norm,
    right: (input.right + self.depth * sig_r) * norm,
  }
}

///|
/// Reset phaser allpass history.
pub fn StereoPhaser::reset(self : StereoPhaser) -> Unit {
  for s in 0..<self.stages {
    self.x_l[s] = 0.0
    self.y_l[s] = 0.0
    self.x_r[s] = 0.0
    self.y_r[s] = 0.0
  }
  self.phase = 0.0
  self.fb_l = 0.0
  self.fb_r = 0.0
}

///|
pub impl StereoFx for StereoPhaser with fn process_frame(self, input) {
  StereoPhaser::process_frame(self, input)
}

///|
pub impl StereoFx for StereoPhaser with fn reset(self) {
  StereoPhaser::reset(self)
}

///|
pub impl StereoFx for StereoPhaser with fn latency_samples(_self) {
  0
}

///|
/// Mid-Side spatial imager with 4th-order Linkwitz-Riley (24 dB/oct) bass-mono crossover.
/// Attenuates low-frequency Side energy below `bass_mono_hz` while scaling upper-band Side width.
pub struct MidSideImager {
  priv sample_rate : Double
  priv mut width : Double
  priv mut bass_mono_hz : Double
  priv mut side_hp1 : Biquad
  priv mut side_hp2 : Biquad
  // Phase-matched LR4 allpass pair on Mid (LP4 + HP4) so M and S_high remain phase-coherent
  priv mut mid_lp1 : Biquad
  priv mut mid_lp2 : Biquad
  priv mut mid_hp1 : Biquad
  priv mut mid_hp2 : Biquad
}

///|
/// Construct a Mid-Side imager with stereo `width` (`0.0..=2.0`) and `bass_mono_hz` crossover.
pub fn MidSideImager::new(
  sample_rate : Double,
  width? : Double = 1.0,
  bass_mono_hz? : Double = 140.0,
) -> MidSideImager raise FxError {
  guard sample_rate > 0.0 && sample_rate.is_finite() else {
    raise InvalidSampleRate(sr=sample_rate)
  }
  let fc = clamp_double(bass_mono_hz, 20.0, sample_rate * 0.25)
  {
    sample_rate,
    width: clamp_double(width, 0.0, 2.0),
    bass_mono_hz: fc,
    side_hp1: Biquad::butterworth_highpass(sample_rate, fc),
    side_hp2: Biquad::butterworth_highpass(sample_rate, fc),
    mid_lp1: Biquad::butterworth_lowpass(sample_rate, fc),
    mid_lp2: Biquad::butterworth_lowpass(sample_rate, fc),
    mid_hp1: Biquad::butterworth_highpass(sample_rate, fc),
    mid_hp2: Biquad::butterworth_highpass(sample_rate, fc),
  }
}

///|
/// Return the configured bass-mono crossover frequency in Hz.
pub fn MidSideImager::bass_mono_hz(self : MidSideImager) -> Double {
  self.bass_mono_hz
}

///|
/// Update stereo width multiplier (`0.0` = mono, `1.0` = unchanged, `2.0` = wide).
pub fn MidSideImager::set_width(self : MidSideImager, width : Double) -> Unit {
  self.width = clamp_double(width, 0.0, 2.0)
}

///|
/// Update bass-mono crossover frequency in Hz.
pub fn MidSideImager::set_bass_mono_hz(
  self : MidSideImager,
  hz : Double,
) -> Unit {
  let fc = clamp_double(hz, 20.0, self.sample_rate * 0.25)
  self.bass_mono_hz = fc
  self.side_hp1 = Biquad::butterworth_highpass(self.sample_rate, fc)
  self.side_hp2 = Biquad::butterworth_highpass(self.sample_rate, fc)
  self.mid_lp1 = Biquad::butterworth_lowpass(self.sample_rate, fc)
  self.mid_lp2 = Biquad::butterworth_lowpass(self.sample_rate, fc)
  self.mid_hp1 = Biquad::butterworth_highpass(self.sample_rate, fc)
  self.mid_hp2 = Biquad::butterworth_highpass(self.sample_rate, fc)
}

///|
/// Process one stereo frame through orthonormal Mid-Side encoding, LR4 bass-mono high-pass on
/// the Side channel, width scaling, and orthonormal decode.
pub fn MidSideImager::process_frame(
  self : MidSideImager,
  input : StereoFrame,
) -> StereoFrame {
  let inv_sqrt2 = 0.70710678118654752440084436210485
  let mid_in = (input.left + input.right) * inv_sqrt2
  let side_in = (input.left - input.right) * inv_sqrt2
  let mid_low = self.mid_lp2.process(self.mid_lp1.process(mid_in))
  let mid_high = self.mid_hp2.process(self.mid_hp1.process(mid_in))
  let mid_out = mid_low + mid_high
  let side_high = self.side_hp2.process(self.side_hp1.process(side_in))
  let side_out = side_high * self.width
  {
    left: (mid_out + side_out) * inv_sqrt2,
    right: (mid_out - side_out) * inv_sqrt2,
  }
}

///|
/// Reset crossover filter states.
pub fn MidSideImager::reset(self : MidSideImager) -> Unit {
  self.side_hp1.reset()
  self.side_hp2.reset()
  self.mid_lp1.reset()
  self.mid_lp2.reset()
  self.mid_hp1.reset()
  self.mid_hp2.reset()
}

///|
pub impl StereoFx for MidSideImager with fn process_frame(self, input) {
  MidSideImager::process_frame(self, input)
}

///|
pub impl StereoFx for MidSideImager with fn reset(self) {
  MidSideImager::reset(self)
}

///|
pub impl StereoFx for MidSideImager with fn latency_samples(_self) {
  0
}

///|
/// Trigger-driven sidechain ducker using smooth raised-cosine attack and release curves
/// (eliminating clicks from piecewise-linear ramps).
pub struct SidechainDucker {
  priv sample_rate : Double
  priv mut gain : Double
  priv mut stage : Int // 0 = idle, 1 = attack (dipping), 2 = release (recovering)
  priv mut start_gain : Double
  priv mut floor_gain : Double
  priv mut pos : Int
  priv mut attack_samples : Int
  priv mut release_samples : Int
}

///|
/// Construct a sidechain ducker initialized at unity gain (`1.0`).
pub fn SidechainDucker::new(sample_rate : Double) -> SidechainDucker raise FxError {
  guard sample_rate > 0.0 && sample_rate.is_finite() else {
    raise InvalidSampleRate(sr=sample_rate)
  }
  {
    sample_rate,
    gain: 1.0,
    stage: 0,
    start_gain: 1.0,
    floor_gain: 1.0,
    pos: 0,
    attack_samples: 1,
    release_samples: 1,
  }
}

///|
/// Trigger a duck dip to `1.0 - depth` over `attack_sec`, recovering smoothly over `release_sec`.
pub fn SidechainDucker::trigger(
  self : SidechainDucker,
  depth : Double,
  attack_sec : Double,
  release_sec : Double,
) -> Unit {
  let d = clamp_double(depth, 0.0, 1.0)
  let target_floor = 1.0 - d
  self.start_gain = self.gain
  self.floor_gain = if target_floor < self.gain { target_floor } else { self.gain }
  let att = (clamp_double(attack_sec, 0.0002, 5.0) * self.sample_rate).round().to_int()
  let rel = (clamp_double(release_sec, 0.002, 10.0) * self.sample_rate).round().to_int()
  self.attack_samples = if att < 1 { 1 } else { att }
  self.release_samples = if rel < 1 { 1 } else { rel }
  self.pos = 0
  self.stage = 1
}

///|
/// Return the current ducking gain multiplier in `[0.0, 1.0]`.
pub fn SidechainDucker::current_gain(self : SidechainDucker) -> Double {
  self.gain
}

///|
/// Advance the ducking envelope by one frame and return the gain multiplier.
pub fn SidechainDucker::tick_gain(self : SidechainDucker) -> Double {
  if self.stage == 1 {
    self.pos = self.pos + 1
    let t = clamp_double(
      self.pos.to_double() / self.attack_samples.to_double(),
      0.0,
      1.0,
    )
    let curve = 0.5 * (1.0 - @math.cos(@math.PI * t))
    self.gain = self.start_gain + (self.floor_gain - self.start_gain) * curve
    if self.pos >= self.attack_samples {
      self.gain = self.floor_gain
      self.pos = 0
      self.stage = 2
    }
  } else if self.stage == 2 {
    self.pos = self.pos + 1
    let t = clamp_double(
      self.pos.to_double() / self.release_samples.to_double(),
      0.0,
      1.0,
    )
    let curve = 0.5 * (1.0 - @math.cos(@math.PI * t))
    self.gain = self.floor_gain + (1.0 - self.floor_gain) * curve
    if self.pos >= self.release_samples {
      self.gain = 1.0
      self.pos = 0
      self.stage = 0
    }
  }
  self.gain
}

///|
/// Apply the ducking envelope to one stereo frame.
pub fn SidechainDucker::process_frame(
  self : SidechainDucker,
  input : StereoFrame,
) -> StereoFrame {
  let g = self.tick_gain()
  { left: input.left * g, right: input.right * g }
}

///|
/// Reset ducker to idle unity gain.
pub fn SidechainDucker::reset(self : SidechainDucker) -> Unit {
  self.gain = 1.0
  self.stage = 0
  self.start_gain = 1.0
  self.floor_gain = 1.0
  self.pos = 0
}

///|
pub impl StereoFx for SidechainDucker with fn process_frame(self, input) {
  SidechainDucker::process_frame(self, input)
}

///|
pub impl StereoFx for SidechainDucker with fn reset(self) {
  SidechainDucker::reset(self)
}

///|
pub impl StereoFx for SidechainDucker with fn latency_samples(_self) {
  0
}
