///|
/// Configuration for `TapeColorStage` (ChowTape-inspired analog stereo bus cohesion).
#derive(Debug, Eq)
pub(all) struct TapeColorConfig {
  head_bump_hz : Double
  head_bump_db : Double
  hf_rolloff_hz : Double
  hf_rolloff_mix : Double
  drive : Double
  asymmetry : Double
  wow_hz : Double
  wow_depth_ms : Double
  flutter_hz : Double
  flutter_depth_ms : Double
  air_floor_dbfs : Double
  enable_air_floor : Bool
}

///|
/// Warm 15 ips mastering tape default (`80 Hz` head bump, `11 kHz` HF spacing shelf,
/// asymmetric ADAA1 even+odd warmth, `0.5 Hz` stochastic wow + `6.5 Hz` flutter, `-66 dBFS` air floor).
pub fn TapeColorConfig::default() -> TapeColorConfig {
  {
    head_bump_hz: 80.0,
    head_bump_db: 1.8,
    hf_rolloff_hz: 11000.0,
    hf_rolloff_mix: 0.35,
    drive: 1.55,
    asymmetry: 0.22,
    wow_hz: 0.5,
    wow_depth_ms: 0.45,
    flutter_hz: 6.5,
    flutter_depth_ms: 0.08,
    air_floor_dbfs: -66.0,
    enable_air_floor: true,
  }
}

///|
/// Guarded 1st-order ADAA asymmetric `tanh` nonlinearity:
/// `f(u) = tanh(u + b) - tanh(b)` with exact antiderivative
/// `F1(u) = ln(cosh(u + b)) - u * tanh(b)`.
/// Generates rich musical even (2nd) and odd (3rd) harmonics without aliasing blowup.
pub fn adaa1_asym_tanh_step(
  x : Double,
  drive : Double,
  bias : Double,
  tanh_bias : Double,
  prev_u : Double,
  prev_f1 : Double,
) -> (Double, Double, Double) {
  let u = x * drive
  let f1 = tanh_ad1(u + bias) - u * tanh_bias
  let delta = u - prev_u
  let raw = if delta.abs() < 1.0e-5 {
    @math.tanh(0.5 * (u + prev_u) + bias) - tanh_bias
  } else {
    (f1 - prev_f1) / delta
  }
  // Normalize small-signal slope: f'(0) = sech^2(bias) = 1 - tanh^2(bias)
  let small_slope = drive * (1.0 - tanh_bias * tanh_bias)
  let y = if small_slope > 1.0e-6 { raw / small_slope } else { raw }
  (y, u, f1)
}

///|
/// Deterministic SplitMix64 PRNG step returning `(next_state, bipolar_sample_in_minus1_to_1)`.
fn splitmix64_bipolar(state : UInt64) -> (UInt64, Double) {
  let s = state + 0x9e37_79b9_7f4a_7c15UL
  let mut z = s
  z = (z ^ (z >> 30)) * 0xbf58_476d_1ce4_e5b9UL
  z = (z ^ (z >> 27)) * 0x94d0_49bb_1331_11ebUL
  z = z ^ (z >> 31)
  // Top 53 bits mapped to [-1.0, 1.0)
  let unit = (z >> 11).to_double() * (1.0 / 9007199254740992.0)
  (s, unit * 2.0 - 1.0)
}

///|
/// ChowTape-inspired stereo analog tape cohesion stage:
/// `80 Hz` head-bump bell -> `11 kHz` HF gap/spacing rolloff -> DC-blocked asymmetric ADAA1 warmth
/// (2nd + 3rd harmonics) -> stochastic slow wow (`0.5 Hz`) + 3-harmonic flutter (`6.5 Hz`)
/// Hermite4 transport modulation -> optional bounded shaped room air floor (`-66 dBFS` or `0.0`).
pub struct TapeColorStage {
  priv sample_rate : Double
  priv head_bump_l : TptSvf
  priv head_bump_r : TptSvf
  priv head_bump_gain : Double
  priv hf_coeff : Double
  priv hf_rolloff_mix : Double
  priv mut hf_lp_l : Double
  priv mut hf_lp_r : Double
  priv drive : Double
  priv asymmetry : Double
  priv tanh_bias : Double
  priv mut prev_u_l : Double
  priv mut prev_f1_l : Double
  priv mut prev_u_r : Double
  priv mut prev_f1_r : Double
  priv dc_l : DcBlocker
  priv dc_r : DcBlocker
  priv tape_delay_l : DelayLine
  priv tape_delay_r : DelayLine
  priv base_delay_samples : Double
  priv wow_hz : Double
  priv wow_depth_samples : Double
  priv flutter_hz : Double
  priv flutter_depth_samples : Double
  priv mut wow_phase : Double
  priv mut flutter_phase : Double
  priv mut wow_drift : Double
  priv mut prng_state : UInt64
  priv air_floor_lin : Double
  priv enable_air_floor : Bool
  priv mut air_lp_l : Double
  priv mut air_lp_r : Double
}

///|
/// Construct a preallocated zero-allocation `TapeColorStage`.
pub fn TapeColorStage::new(
  sample_rate : Double,
  config : TapeColorConfig,
  seed? : UInt64 = 0x5441_5045_434f_4c52UL,
) -> TapeColorStage raise FxError {
  guard sample_rate > 0.0 && sample_rate.is_finite() else {
    raise InvalidSampleRate(sr=sample_rate)
  }
  let bump_hz = clamp_double(config.head_bump_hz, 35.0, 220.0)
  let bump_db = clamp_double(config.head_bump_db, 0.0, 6.0)
  let hf_hz = clamp_double(config.hf_rolloff_hz, 3000.0, sample_rate * 0.45)
  let hf_coeff = @math.exp(-TWO_PI * hf_hz / sample_rate)
  let drive = clamp_double(config.drive, 0.2, 8.0)
  let asym = clamp_double(config.asymmetry, 0.0, 0.65)
  let wow_depth_s = clamp_double(config.wow_depth_ms, 0.0, 3.0) * 0.001 * sample_rate
  let flut_depth_s = clamp_double(config.flutter_depth_ms, 0.0, 0.8) * 0.001 * sample_rate
  let base_delay = wow_depth_s * 1.5 + flut_depth_s * 2.0 + 6.0
  let cap_needed = (base_delay * 2.0).ceil().to_int() + 16
  let tape_delay_l = DelayLine::new(if cap_needed < 32 { 32 } else { cap_needed })
  let tape_delay_r = DelayLine::new(if cap_needed < 32 { 32 } else { cap_needed })
  let air_lin = if config.enable_air_floor {
    dbfs_to_linear(clamp_double(config.air_floor_dbfs, -120.0, -40.0))
  } else {
    0.0
  }
  {
    sample_rate,
    head_bump_l: TptSvf::new(sample_rate, bump_hz, 0.85),
    head_bump_r: TptSvf::new(sample_rate, bump_hz, 0.85),
    head_bump_gain: dbfs_to_linear(bump_db),
    hf_coeff,
    hf_rolloff_mix: clamp_double(config.hf_rolloff_mix, 0.0, 1.0),
    hf_lp_l: 0.0,
    hf_lp_r: 0.0,
    drive,
    asymmetry: asym,
    tanh_bias: @math.tanh(asym),
    prev_u_l: 0.0,
    prev_f1_l: 0.0,
    prev_u_r: 0.0,
    prev_f1_r: 0.0,
    dc_l: DcBlocker::new(sample_rate, cutoff_hz=10.0),
    dc_r: DcBlocker::new(sample_rate, cutoff_hz=10.0),
    tape_delay_l,
    tape_delay_r,
    base_delay_samples: base_delay,
    wow_hz: clamp_double(config.wow_hz, 0.05, 3.0),
    wow_depth_samples: wow_depth_s,
    flutter_hz: clamp_double(config.flutter_hz, 2.0, 20.0),
    flutter_depth_samples: flut_depth_s,
    wow_phase: 0.0,
    flutter_phase: 0.0,
    wow_drift: 0.0,
    prng_state: seed,
    air_floor_lin: air_lin,
    enable_air_floor: config.enable_air_floor,
    air_lp_l: 0.0,
    air_lp_r: 0.0,
  }
}

///|
/// Return the linear amplitude scale of the shaped room air floor (`0.0` when disabled).
pub fn TapeColorStage::air_floor_linear(self : TapeColorStage) -> Double {
  self.air_floor_lin
}

///|
/// Process one stereo frame through the complete tape coloration stage with zero heap allocations.
pub fn TapeColorStage::tick(
  self : TapeColorStage,
  input : StereoFrame,
) -> StereoFrame {
  // 1. 80 Hz head-bump peaking resonance
  let b_l = self.head_bump_l.tick_bell(input.left, self.head_bump_gain)
  let b_r = self.head_bump_r.tick_bell(input.right, self.head_bump_gain)

  // 2. HF spacing / gap rolloff shelf (~11 kHz)
  let hf_b = 1.0 - self.hf_coeff
  self.hf_lp_l = flush_denormal(hf_b * b_l + self.hf_coeff * self.hf_lp_l)
  self.hf_lp_r = flush_denormal(hf_b * b_r + self.hf_coeff * self.hf_lp_r)
  let shaped_l = b_l * (1.0 - self.hf_rolloff_mix) + self.hf_lp_l * self.hf_rolloff_mix
  let shaped_r = b_r * (1.0 - self.hf_rolloff_mix) + self.hf_lp_r * self.hf_rolloff_mix

  // 3. Asymmetric ADAA1 tape saturation (2nd + 3rd harmonics) + unity-passband DC blocker
  let (sat_l, ul, fl) = adaa1_asym_tanh_step(
    shaped_l,
    self.drive,
    self.asymmetry,
    self.tanh_bias,
    self.prev_u_l,
    self.prev_f1_l,
  )
  self.prev_u_l = ul
  self.prev_f1_l = fl
  let (sat_r, ur, fr) = adaa1_asym_tanh_step(
    shaped_r,
    self.drive,
    self.asymmetry,
    self.tanh_bias,
    self.prev_u_r,
    self.prev_f1_r,
  )
  self.prev_u_r = ur
  self.prev_f1_r = fr
  let dc_clean_l = self.dc_l.process_sample(sat_l)
  let dc_clean_r = self.dc_r.process_sample(sat_r)

  // 4. Stochastic slow wow (0.5 Hz) + 3-harmonic flutter (6.5 Hz) transport modulation
  let (s1, rnd_w) = splitmix64_bipolar(self.prng_state)
  self.prng_state = s1
  // Slow Ornstein-Uhlenbeck-like random walk smoothing on wow modulation depth
  self.wow_drift = flush_denormal(self.wow_drift * 0.9992 + rnd_w * 0.012)
  let drift_clamped = clamp_double(self.wow_drift, -0.45, 0.45)
  let next_wp = self.wow_phase + (self.wow_hz * (1.0 + 0.25 * drift_clamped)) / self.sample_rate
  self.wow_phase = if next_wp >= 1.0 { next_wp - 1.0 } else { next_wp }
  let next_fp = self.flutter_phase + self.flutter_hz / self.sample_rate
  self.flutter_phase = if next_fp >= 1.0 { next_fp - 1.0 } else { next_fp }
  let wow_l = @math.sin(TWO_PI * self.wow_phase) * (1.0 + 0.3 * drift_clamped)
  let wow_r = @math.sin(TWO_PI * (self.wow_phase + 0.03)) * (1.0 - 0.3 * drift_clamped)
  let flut_l = 0.65 * @math.sin(TWO_PI * self.flutter_phase) +
    0.25 * @math.sin(TWO_PI * 2.0 * self.flutter_phase) +
    0.10 * @math.sin(TWO_PI * 3.0 * self.flutter_phase)
  let flut_r = 0.65 * @math.sin(TWO_PI * (self.flutter_phase + 0.07)) +
    0.25 * @math.sin(TWO_PI * 2.0 * (self.flutter_phase + 0.07)) +
    0.10 * @math.sin(TWO_PI * 3.0 * (self.flutter_phase + 0.07))
  let del_l = self.base_delay_samples +
    self.wow_depth_samples * wow_l +
    self.flutter_depth_samples * flut_l
  let del_r = self.base_delay_samples +
    self.wow_depth_samples * wow_r +
    self.flutter_depth_samples * flut_r
  self.tape_delay_l.write(dc_clean_l)
  self.tape_delay_r.write(dc_clean_r)
  let mut out_l = self.tape_delay_l.read_hermite(del_l)
  let mut out_r = self.tape_delay_r.read_hermite(del_r)

  // 5. Optional bounded shaped room air floor (soft pink-ish stereo noise, strictly bounded)
  if self.enable_air_floor && self.air_floor_lin > 0.0 {
    let (s2, n_l) = splitmix64_bipolar(self.prng_state)
    let (s3, n_r) = splitmix64_bipolar(s2)
    self.prng_state = s3
    self.air_lp_l = flush_denormal(0.35 * n_l + 0.65 * self.air_lp_l)
    self.air_lp_r = flush_denormal(0.35 * n_r + 0.65 * self.air_lp_r)
    let bound = self.air_floor_lin * 2.5
    out_l = out_l + clamp_double(self.air_lp_l * self.air_floor_lin, -bound, bound)
    out_r = out_r + clamp_double(self.air_lp_r * self.air_floor_lin, -bound, bound)
  }
  { left: out_l, right: out_r }
}

///|
/// Process one `StereoFrame` through the tape stage.
pub fn TapeColorStage::process_frame(
  self : TapeColorStage,
  input : StereoFrame,
) -> StereoFrame {
  self.tick(input)
}

///|
/// Reset tape stage filters, ADAA memory, transport delay lines, and noise state.
pub fn TapeColorStage::reset(self : TapeColorStage) -> Unit {
  self.head_bump_l.reset()
  self.head_bump_r.reset()
  self.hf_lp_l = 0.0
  self.hf_lp_r = 0.0
  self.prev_u_l = 0.0
  self.prev_f1_l = 0.0
  self.prev_u_r = 0.0
  self.prev_f1_r = 0.0
  self.dc_l.reset()
  self.dc_r.reset()
  self.tape_delay_l.clear()
  self.tape_delay_r.clear()
  self.wow_phase = 0.0
  self.flutter_phase = 0.0
  self.wow_drift = 0.0
  self.air_lp_l = 0.0
  self.air_lp_r = 0.0
}

///|
pub impl StereoFx for TapeColorStage with fn process_frame(self, input) {
  TapeColorStage::process_frame(self, input)
}

///|
pub impl StereoFx for TapeColorStage with fn reset(self) {
  TapeColorStage::reset(self)
}

///|
pub impl StereoFx for TapeColorStage with fn latency_samples(self) {
  self.base_delay_samples.round().to_int()
}
