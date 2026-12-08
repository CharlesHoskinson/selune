///|
/// Overflow-safe first antiderivative of `tanh(u)`: `ln(cosh(u)) = |u| + ln(1 + exp(-2|u|)) - ln(2)`.
pub fn tanh_ad1(u : Double) -> Double {
  let a = u.abs()
  a + @math.ln(1.0 + @math.exp(-2.0 * a)) - 0.69314718055994530941723212145818
}

///|
/// 1st-order Antiderivative Antialiased (ADAA1) soft saturator with midpoint tolerance guard
/// and unity-passband DC blocking.
pub struct AdaaSaturator {
  priv drive : Double
  priv mix : Double
  priv mut prev_u_l : Double
  priv mut prev_f1_l : Double
  priv mut prev_u_r : Double
  priv mut prev_f1_r : Double
  priv dc_l : DcBlocker
  priv dc_r : DcBlocker
}

///|
/// Construct an ADAA1 `tanh` saturator. `drive == 1.0` with `mix == 0.0` is transparent bypass.
pub fn AdaaSaturator::new(
  sample_rate : Double,
  drive? : Double = 1.25,
  mix? : Double = 0.25,
) -> AdaaSaturator {
  {
    drive: clamp_double(drive, 0.1, 20.0),
    mix: clamp_double(mix, 0.0, 1.0),
    prev_u_l: 0.0,
    prev_f1_l: 0.0,
    prev_u_r: 0.0,
    prev_f1_r: 0.0,
    dc_l: DcBlocker::new(sample_rate, cutoff_hz=8.0),
    dc_r: DcBlocker::new(sample_rate, cutoff_hz=8.0),
  }
}

///|
/// Evaluate guarded 1st-order ADAA `tanh` step for one sample, returning `(y, next_u, next_f1)`.
pub fn adaa1_tanh_step(
  x : Double,
  drive : Double,
  prev_u : Double,
  prev_f1 : Double,
) -> (Double, Double, Double) {
  let u = x * drive
  let f1 = tanh_ad1(u)
  let delta = u - prev_u
  let raw = if delta.abs() < 1.0e-5 {
    @math.tanh(0.5 * (u + prev_u))
  } else {
    (f1 - prev_f1) / delta
  }
  let norm = @math.tanh(drive)
  let y = if norm > 1.0e-6 { raw / norm } else { raw }
  (y, u, f1)
}

///|
/// Process one stereo frame through ADAA1 soft saturation.
pub fn AdaaSaturator::process_frame(
  self : AdaaSaturator,
  input : StereoFrame,
) -> StereoFrame {
  if self.mix <= 0.0 {
    return input
  }
  let (sat_l, ul, fl) = adaa1_tanh_step(
    input.left,
    self.drive,
    self.prev_u_l,
    self.prev_f1_l,
  )
  self.prev_u_l = ul
  self.prev_f1_l = fl
  let (sat_r, ur, fr) = adaa1_tanh_step(
    input.right,
    self.drive,
    self.prev_u_r,
    self.prev_f1_r,
  )
  self.prev_u_r = ur
  self.prev_f1_r = fr
  let clean_l = self.dc_l.process_sample(sat_l)
  let clean_r = self.dc_r.process_sample(sat_r)
  let dry_g = 1.0 - self.mix
  {
    left: input.left * dry_g + clean_l * self.mix,
    right: input.right * dry_g + clean_r * self.mix,
  }
}

///|
/// Reset saturator antiderivative history and DC blockers.
pub fn AdaaSaturator::reset(self : AdaaSaturator) -> Unit {
  self.prev_u_l = 0.0
  self.prev_f1_l = 0.0
  self.prev_u_r = 0.0
  self.prev_f1_r = 0.0
  self.dc_l.reset()
  self.dc_r.reset()
}

///|
/// Configuration for the RMS/peak stereo-linked glue compressor.
#derive(Debug, Eq)
pub(all) struct GlueCompressorConfig {
  threshold_db : Double
  ratio : Double
  knee_db : Double
  attack_ms : Double
  release_ms : Double
  makeup_db : Double
  rms_mix : Double
  sidechain_hpf_hz : Double
}

///|
/// Mastering bus glue default configuration.
pub fn GlueCompressorConfig::default() -> GlueCompressorConfig {
  {
    threshold_db: -12.0,
    ratio: 2.5,
    knee_db: 6.0,
    attack_ms: 15.0,
    release_ms: 120.0,
    makeup_db: 0.0,
    rms_mix: 0.5,
    sidechain_hpf_hz: 90.0,
  }
}

///|
/// Stereo-linked feedforward soft-knee glue compressor with peak/RMS hybrid detection
/// and sidechain high-pass filtering.
pub struct GlueCompressor {
  priv threshold_db : Double
  priv ratio : Double
  priv knee_db : Double
  priv attack_coeff : Double
  priv release_coeff : Double
  priv rms_coeff : Double
  priv makeup_lin : Double
  priv rms_mix : Double
  priv sc_hpf_l : Biquad
  priv sc_hpf_r : Biquad
  priv mut rms_sq : Double
  priv mut gain_db : Double
}

///|
/// Construct a stereo-linked glue compressor.
pub fn GlueCompressor::new(
  sample_rate : Double,
  config : GlueCompressorConfig,
) -> GlueCompressor raise FxError {
  guard sample_rate > 0.0 && sample_rate.is_finite() else {
    raise InvalidSampleRate(sr=sample_rate)
  }
  let att_s = clamp_double(config.attack_ms, 0.2, 500.0) * 0.001
  let rel_s = clamp_double(config.release_ms, 5.0, 3000.0) * 0.001
  let hpf_hz = clamp_double(config.sidechain_hpf_hz, 20.0, 500.0)
  {
    threshold_db: clamp_double(config.threshold_db, -60.0, 0.0),
    ratio: clamp_double(config.ratio, 1.0, 20.0),
    knee_db: clamp_double(config.knee_db, 0.0, 24.0),
    attack_coeff: @math.exp(-1.0 / (att_s * sample_rate)),
    release_coeff: @math.exp(-1.0 / (rel_s * sample_rate)),
    rms_coeff: @math.exp(-1.0 / (0.01 * sample_rate)),
    makeup_lin: dbfs_to_linear(clamp_double(config.makeup_db, -24.0, 24.0)),
    rms_mix: clamp_double(config.rms_mix, 0.0, 1.0),
    sc_hpf_l: Biquad::butterworth_highpass(sample_rate, hpf_hz),
    sc_hpf_r: Biquad::butterworth_highpass(sample_rate, hpf_hz),
    rms_sq: 0.0,
    gain_db: 0.0,
  }
}

///|
/// Process one stereo frame through the glue compressor.
pub fn GlueCompressor::process_frame(
  self : GlueCompressor,
  input : StereoFrame,
) -> StereoFrame {
  let sc_l = self.sc_hpf_l.process(input.left)
  let sc_r = self.sc_hpf_r.process(input.right)
  let peak = sc_l.abs().max(sc_r.abs())
  let inst_sq = 0.5 * (sc_l * sc_l + sc_r * sc_r)
  self.rms_sq = flush_denormal(inst_sq + self.rms_coeff * (self.rms_sq - inst_sq))
  let rms = self.rms_sq.sqrt()
  let level = peak * (1.0 - self.rms_mix) + rms * self.rms_mix
  let level_db = linear_to_dbfs(level)
  let over = level_db - self.threshold_db
  let slope = 1.0 / self.ratio - 1.0
  let half_knee = 0.5 * self.knee_db
  let target_db = if over <= -half_knee {
    0.0
  } else if self.knee_db > 0.0 && over < half_knee {
    let x = over + half_knee
    slope * x * x / (2.0 * self.knee_db)
  } else {
    slope * over
  }
  let c = if target_db < self.gain_db {
    self.attack_coeff
  } else {
    self.release_coeff
  }
  self.gain_db = target_db + (self.gain_db - target_db) * c
  let gain = dbfs_to_linear(self.gain_db) * self.makeup_lin
  { left: input.left * gain, right: input.right * gain }
}

///|
/// Reset glue compressor detector and gain-reduction states.
pub fn GlueCompressor::reset(self : GlueCompressor) -> Unit {
  self.sc_hpf_l.reset()
  self.sc_hpf_r.reset()
  self.rms_sq = 0.0
  self.gain_db = 0.0
}

///|
/// Worst-case O(1) three-region sliding maximum queue (Zavalishin / Signalsmith algorithm).
/// Window length `window` is strictly even (`2 * half`); odd inputs round up by 1 sample.
pub struct O1PeakHold {
  priv half : Int
  priv mut back : FixedArray[Double]
  priv mut working : FixedArray[Double]
  priv mut work_suffix : FixedArray[Double]
  priv mut front : FixedArray[Double]
  priv mut mid_max : Double
  priv mut front_max : Double
  priv mut pos : Int
}

///|
/// Construct a worst-case O(1) sliding maximum queue of window length `>= 2` (even).
pub fn O1PeakHold::new(window : Int, init_val? : Double = 0.0) -> O1PeakHold {
  let half = if window <= 2 { 1 } else { (window + 1) / 2 }
  {
    half,
    back: FixedArray::make(half, init_val),
    working: FixedArray::make(half, init_val),
    work_suffix: FixedArray::make(half, init_val),
    front: FixedArray::make(half, init_val),
    mid_max: init_val,
    front_max: -1.0e300,
    pos: 0,
  }
}

///|
/// Return the exact window length (`2 * half`).
pub fn O1PeakHold::window_length(self : O1PeakHold) -> Int {
  self.half * 2
}

///|
/// Reset all stored elements to `val`.
pub fn O1PeakHold::reset(self : O1PeakHold, val : Double) -> Unit {
  for i in 0..<self.half {
    self.back[i] = val
    self.working[i] = val
    self.work_suffix[i] = val
    self.front[i] = val
  }
  self.mid_max = val
  self.front_max = -1.0e300
  self.pos = 0
}

///|
/// Push one new sample, drop the oldest sample, and return the exact maximum of the active
/// `window_length()` samples in strict worst-case O(1) time.
pub fn O1PeakHold::push(self : O1PeakHold, x : Double) -> Double {
  let k = self.pos
  let h = self.half
  self.front[k] = x
  if x > self.front_max {
    self.front_max = x
  }
  // Compute one reverse suffix-max element of `working` per step
  let rev_idx = h - 1 - k
  if k == 0 {
    self.work_suffix[rev_idx] = self.working[rev_idx]
  } else {
    let cur = self.working[rev_idx]
    let prev_s = self.work_suffix[rev_idx + 1]
    self.work_suffix[rev_idx] = if cur > prev_s { cur } else { prev_s }
  }
  let mut m = if self.mid_max > self.front_max {
    self.mid_max
  } else {
    self.front_max
  }
  if k + 1 < h {
    let b_rem = self.back[k + 1]
    if b_rem > m {
      m = b_rem
    }
    self.pos = k + 1
  } else {
    // Rotate regions in O(1) reference swaps
    let old_back = self.back
    let old_working = self.working
    self.back = self.work_suffix
    self.working = self.front
    self.work_suffix = old_back
    self.front = old_working
    self.mid_max = self.front_max
    self.front_max = -1.0e300
    self.pos = 0
  }
  m
}

///|
/// Exact zeroth-order modified Bessel function I0(x) for Kaiser window generation.
fn bessel_i0(x : Double) -> Double {
  let mut sum = 1.0
  let mut term = 1.0
  let half_x = 0.5 * x
  for k in 1..<25 {
    let kd = k.to_double()
    term = term * (half_x / kd) * (half_x / kd)
    sum = sum + term
    if term < 1.0e-15 * sum {
      break
    }
  }
  sum
}

///|
/// Build one normalized 12-tap polyphase branch for 4x oversampled true-peak FIR interpolation.
/// Phase `p` in `{0, 1, 2, 3}` evaluates `x(n - 5 + p/4)` with unit DC gain.
fn build_polyphase_branch(phase : Int) -> FixedArray[Double] {
  let taps = FixedArray::make(12, 0.0)
  if phase == 0 {
    taps[5] = 1.0
    return taps
  }
  let frac = phase.to_double() * 0.25
  let beta = 7.0
  let denom_i0 = bessel_i0(beta)
  let half_span = 7.0
  let mut sum = 0.0
  for k in 0..<12 {
    // Impulse response evaluates h(t) at u = (k - 5) + frac, symmetric around u = 0
    let u = (k - 5).to_double() + frac
    let sinc = if u.abs() < 1.0e-12 {
      1.0
    } else {
      let pu = @math.PI * u
      @math.sin(pu) / pu
    }
    let rel = u / half_span
    let arg = 1.0 - rel * rel
    let win = if arg > 0.0 {
      bessel_i0(beta * arg.sqrt()) / denom_i0
    } else {
      0.0
    }
    let w = sinc * win
    taps[k] = w
    sum = sum + w
  }
  let inv = 1.0 / sum
  for k in 0..<12 {
    taps[k] = taps[k] * inv
  }
  taps
}

///|
/// 4x oversampled polyphase FIR true-peak detector (4 phases x 12 taps = 48-tap Kaiser-sinc,
/// ITU-R BS.1770 style, exact 5-sample group delay on Phase 0).
pub struct TruePeakDetector4x {
  priv hist : FixedArray[Double]
  priv mut pos : Int
  priv p1 : FixedArray[Double]
  priv p2 : FixedArray[Double]
  priv p3 : FixedArray[Double]
}

///|
/// Construct a 4x polyphase FIR true-peak detector.
pub fn TruePeakDetector4x::new() -> TruePeakDetector4x {
  {
    hist: FixedArray::make(12, 0.0),
    pos: 0,
    p1: build_polyphase_branch(1),
    p2: build_polyphase_branch(2),
    p3: build_polyphase_branch(3),
  }
}

///|
/// Group delay of Phase 0 in integer input samples (5 samples).
pub fn TruePeakDetector4x::group_delay(_self : TruePeakDetector4x) -> Int {
  5
}

///|
/// Reset 12-tap FIR history to zero.
pub fn TruePeakDetector4x::reset(self : TruePeakDetector4x) -> Unit {
  for i in 0..<12 {
    self.hist[i] = 0.0
  }
  self.pos = 0
}

///|
/// Push one sample and return the maximum absolute value across all 4 interpolated sub-samples
/// `[x(n-5), x(n-4.75), x(n-4.5), x(n-4.25)]`.
pub fn TruePeakDetector4x::push_and_detect(
  self : TruePeakDetector4x,
  sample : Double,
) -> Double {
  self.hist[self.pos] = sample
  let mut y1 = 0.0
  let mut y2 = 0.0
  let mut y3 = 0.0
  // k = 0 corresponds to newest sample `n`; k = 5 is `x(n-5)`.
  // Wait: phase +frac moves forward in time (toward smaller k):
  // x(n - 5 + frac) = sum_k x[n - k] * sinc((k - 5) + frac).
  for k in 0..<12 {
    let idx = wrap_index(self.pos - k, 12)
    let v = self.hist[idx]
    y1 = y1 + v * self.p1[k]
    y2 = y2 + v * self.p2[k]
    y3 = y3 + v * self.p3[k]
  }
  let y0 = self.hist[wrap_index(self.pos - 5, 12)]
  self.pos = (self.pos + 1) % 12
  let m01 = y0.abs().max(y1.abs())
  let m23 = y2.abs().max(y3.abs())
  m01.max(m23)
}

///|
/// Measure the peak 4x oversampled true peak across a complete stream starting from silence.
pub fn measure_true_peak_4x(samples : ArrayView[Double]) -> Double {
  measure_true_peak_4x_from(samples, 0)
}

///|
/// Feed `samples[0..len)` continuously through `TruePeakDetector4x` (avoiding artificial slice
/// truncation Gibbs ringing) and return the maximum 4x true peak for frames `>= start`.
pub fn measure_true_peak_4x_from(
  samples : ArrayView[Double],
  start : Int,
) -> Double {
  let det = TruePeakDetector4x::new()
  let delay = det.group_delay()
  let min_idx = if start <= 0 { delay } else { start + delay }
  let mut peak = 0.0
  for i in 0..<samples.length() {
    let tp = det.push_and_detect(samples[i])
    if i >= min_idx && tp > peak {
      peak = tp
    }
  }
  peak
}

///|
/// Exact drift-free O(1) running box-filter FIR smoother.
struct BoxSmoother {
  buf : FixedArray[Double]
  len : Int
  inv_len : Double
  mut pos : Int
  mut sum : Double
  mut ticks : Int
}

///|
fn BoxSmoother::new(len : Int, init_val : Double) -> BoxSmoother {
  let n = if len < 1 { 1 } else { len }
  {
    buf: FixedArray::make(n, init_val),
    len: n,
    inv_len: 1.0 / n.to_double(),
    pos: 0,
    sum: init_val * n.to_double(),
    ticks: 0,
  }
}

///|
fn BoxSmoother::reset(self : BoxSmoother, val : Double) -> Unit {
  for i in 0..<self.len {
    self.buf[i] = val
  }
  self.pos = 0
  self.sum = val * self.len.to_double()
  self.ticks = 0
}

///|
fn BoxSmoother::process(self : BoxSmoother, x : Double) -> Double {
  let old = self.buf[self.pos]
  self.buf[self.pos] = x
  self.pos = (self.pos + 1) % self.len
  self.sum = self.sum + (x - old)
  self.ticks = self.ticks + 1
  if self.ticks >= 4096 {
    // Periodic exact resummation prevents floating-point drift over hours of runtime.
    let mut exact = 0.0
    for i in 0..<self.len {
      exact = exact + self.buf[i]
    }
    self.sum = exact
    self.ticks = 0
  }
  self.sum * self.inv_len
}

///|
/// Stereo-linked 4x oversampled true-peak lookahead brickwall mastering limiter.
/// Guarantees zero sample overshoot AND zero 4x interpolated inter-sample peak overshoot above
/// `ceiling_dbfs` after the lookahead warmup window.
pub struct TruePeakLimiter {
  priv ceiling_lin : Double
  priv target_ceiling_lin : Double
  priv total_latency : Int
  priv tp_l : TruePeakDetector4x
  priv tp_r : TruePeakDetector4x
  priv min_hold : O1PeakHold
  priv smooth1 : BoxSmoother
  priv smooth2 : BoxSmoother
  priv delay_l : DelayLine
  priv delay_r : DelayLine
  priv release_slew : Double
  priv mut rel_env : Double
}

///|
/// Construct a 4x true-peak lookahead brickwall limiter.
pub fn TruePeakLimiter::new(
  sample_rate : Double,
  ceiling_dbfs? : Double = -1.0,
  lookahead_ms? : Double = 3.0,
  hold_ms? : Double = 2.0,
  release_ms? : Double = 60.0,
) -> TruePeakLimiter raise FxError {
  guard sample_rate > 0.0 && sample_rate.is_finite() else {
    raise InvalidSampleRate(sr=sample_rate)
  }
  guard ceiling_dbfs <= 0.0 && ceiling_dbfs >= -24.0 else {
    raise InvalidParameter(name="ceiling_dbfs", value=ceiling_dbfs)
  }
  let ceiling_lin = dbfs_to_linear(ceiling_dbfs)
  // Tiny -0.02 dB safety target absorbs FIR sidelobe modulation during rapid gain transitions
  let target_ceiling_lin = ceiling_lin * 0.9975
  let la_raw = (clamp_double(lookahead_ms, 0.5, 20.0) * 0.001 * sample_rate).round().to_int()
  let la = if la_raw < 16 { 16 } else { la_raw }
  let n1 = la / 2
  let n2 = la - n1
  // Hold spans at least 48 samples (4x the 12-tap polyphase FIR support) plus user hold_ms
  let hold_raw = (clamp_double(hold_ms, 0.5, 50.0) * 0.001 * sample_rate).round().to_int()
  let hold = if hold_raw < 48 { 48 } else { hold_raw }
  // Total min-hold covers attack lookahead + hold so smooth gain stays <= g_raw across the full FIR support
  let min_hold = O1PeakHold::new(la + hold, init_val=-1.0)
  let tp_l = TruePeakDetector4x::new()
  let tp_r = TruePeakDetector4x::new()
  // Place delayed audio right in the center of the flat min-hold plateau so the entire
  // 12-tap polyphase FIR neighborhood of every peak sees flat gain <= ceiling / peak.
  let total_latency = tp_l.group_delay() + la + hold / 2
  let delay_l = DelayLine::new(total_latency + 16)
  let delay_r = DelayLine::new(total_latency + 16)
  let rel_samples = clamp_double(release_ms, 5.0, 2000.0) * 0.001 * sample_rate
  let release_slew = 1.0 - @math.exp(-1.0 / rel_samples)
  {
    ceiling_lin,
    target_ceiling_lin,
    total_latency,
    tp_l,
    tp_r,
    min_hold,
    smooth1: BoxSmoother::new(n1, 1.0),
    smooth2: BoxSmoother::new(n2, 1.0),
    delay_l,
    delay_r,
    release_slew,
    rel_env: 1.0,
  }
}

///|
/// Return the configured linear ceiling.
pub fn TruePeakLimiter::ceiling_linear(self : TruePeakLimiter) -> Double {
  self.ceiling_lin
}

///|
/// Return total lookahead + polyphase alignment latency in samples.
pub fn TruePeakLimiter::latency_samples(self : TruePeakLimiter) -> Int {
  self.total_latency
}

///|
/// Process one stereo frame through the 4x true-peak lookahead brickwall limiter.
pub fn TruePeakLimiter::process_frame(
  self : TruePeakLimiter,
  input : StereoFrame,
) -> StereoFrame {
  // 1. 4x oversampled true-peak detection (aligned at n - 5)
  let tp_l = self.tp_l.push_and_detect(input.left)
  let tp_r = self.tp_r.push_and_detect(input.right)
  let peak = tp_l.max(tp_r)
  let g_max = if peak > self.target_ceiling_lin {
    self.target_ceiling_lin / peak
  } else {
    1.0
  }
  // 2. Worst-case O(1) sliding minimum via inverted peak-hold
  let g_min = -self.min_hold.push(-g_max)
  // 3. Monotonic exponential release (never exceeds g_min)
  let stepped = self.rel_env + (g_min - self.rel_env) * self.release_slew
  self.rel_env = if stepped < g_min { stepped } else { g_min }
  // 4. 2-stage cascaded FIR box smoother (unit-sum non-negative weights -> zero overshoot!)
  let g_smooth = self.smooth2.process(self.smooth1.process(self.rel_env))
  // 5. Align stereo audio via lookahead delay lines and apply stereo-linked gain
  let delayed_l = self.delay_l.push_and_read_int(input.left, self.total_latency)
  let delayed_r = self.delay_r.push_and_read_int(input.right, self.total_latency)
  let out_l = clamp_double(delayed_l * g_smooth, -self.ceiling_lin, self.ceiling_lin)
  let out_r = clamp_double(delayed_r * g_smooth, -self.ceiling_lin, self.ceiling_lin)
  { left: out_l, right: out_r }
}

///|
/// Reset limiter lookahead buffers and gain envelope.
pub fn TruePeakLimiter::reset(self : TruePeakLimiter) -> Unit {
  self.tp_l.reset()
  self.tp_r.reset()
  self.min_hold.reset(-1.0)
  self.smooth1.reset(1.0)
  self.smooth2.reset(1.0)
  self.delay_l.clear()
  self.delay_r.clear()
  self.rel_env = 1.0
}

///|
pub impl StereoFx for TruePeakLimiter with fn process_frame(self, input) {
  TruePeakLimiter::process_frame(self, input)
}

///|
pub impl StereoFx for TruePeakLimiter with fn reset(self) {
  TruePeakLimiter::reset(self)
}

///|
pub impl StereoFx for TruePeakLimiter with fn latency_samples(self) {
  TruePeakLimiter::latency_samples(self)
}

///|
/// Limiter operating mode for `MasterBus` (includes negative-control modes).
#derive(Debug, Eq)
pub(all) enum MasterLimiterMode {
  TruePeakBrickwall
  HardClipNonLookahead
  Bypass
}

///|
/// Configuration for the complete mastering stage (`MasterBus`).
#derive(Debug, Eq)
pub(all) struct MasterBusConfig {
  input_gain_db : Double
  sat_drive : Double
  sat_mix : Double
  compressor : GlueCompressorConfig
  enable_compressor : Bool
  limiter_mode : MasterLimiterMode
  ceiling_dbfs : Double
  lookahead_ms : Double
  hold_ms : Double
  release_ms : Double
}

///|
/// Mastering defaults targeting -1.0 dBFS true-peak brickwall ceiling.
pub fn MasterBusConfig::default() -> MasterBusConfig {
  {
    input_gain_db: 0.0,
    sat_drive: 1.2,
    sat_mix: 0.15,
    compressor: GlueCompressorConfig::default(),
    enable_compressor: true,
    limiter_mode: TruePeakBrickwall,
    ceiling_dbfs: -1.0,
    lookahead_ms: 3.0,
    hold_ms: 2.0,
    release_ms: 60.0,
  }
}

///|
/// Complete mastering dynamics stage: input trim -> DC blocker -> ADAA1 soft saturator ->
/// stereo-linked RMS/peak glue compressor -> 4x oversampled true-peak lookahead brickwall limiter.
pub struct MasterBus {
  priv input_gain_lin : Double
  priv dc_l : DcBlocker
  priv dc_r : DcBlocker
  priv saturator : AdaaSaturator
  priv compressor : GlueCompressor
  priv enable_compressor : Bool
  priv limiter : TruePeakLimiter
  priv limiter_mode : MasterLimiterMode
  priv ceiling_lin : Double
}

///|
/// Construct a mastering bus with preallocated buffers.
pub fn MasterBus::new(
  sample_rate : Double,
  config : MasterBusConfig,
) -> MasterBus raise FxError {
  guard sample_rate > 0.0 && sample_rate.is_finite() else {
    raise InvalidSampleRate(sr=sample_rate)
  }
  let compressor = GlueCompressor::new(sample_rate, config.compressor)
  let limiter = TruePeakLimiter::new(
    sample_rate,
    ceiling_dbfs=config.ceiling_dbfs,
    lookahead_ms=config.lookahead_ms,
    hold_ms=config.hold_ms,
    release_ms=config.release_ms,
  )
  {
    input_gain_lin: dbfs_to_linear(clamp_double(config.input_gain_db, -24.0, 24.0)),
    dc_l: DcBlocker::new(sample_rate, cutoff_hz=10.0),
    dc_r: DcBlocker::new(sample_rate, cutoff_hz=10.0),
    saturator: AdaaSaturator::new(
      sample_rate,
      drive=config.sat_drive,
      mix=config.sat_mix,
    ),
    compressor,
    enable_compressor: config.enable_compressor,
    limiter,
    limiter_mode: config.limiter_mode,
    ceiling_lin: dbfs_to_linear(config.ceiling_dbfs),
  }
}

///|
/// Return the configured linear ceiling.
pub fn MasterBus::ceiling_linear(self : MasterBus) -> Double {
  self.ceiling_lin
}

///|
/// Return total mastering latency in samples (0 when limiter is bypassed/hard-clipped).
pub fn MasterBus::latency_samples(self : MasterBus) -> Int {
  match self.limiter_mode {
    TruePeakBrickwall => self.limiter.latency_samples()
    HardClipNonLookahead => 0
    Bypass => 0
  }
}

///|
/// Process one stereo frame through the mastering chain.
pub fn MasterBus::process_frame(
  self : MasterBus,
  input : StereoFrame,
) -> StereoFrame {
  let trimmed : StereoFrame = {
    left: self.dc_l.process_sample(input.left * self.input_gain_lin),
    right: self.dc_r.process_sample(input.right * self.input_gain_lin),
  }
  let sat = self.saturator.process_frame(trimmed)
  let glued = if self.enable_compressor {
    self.compressor.process_frame(sat)
  } else {
    sat
  }
  match self.limiter_mode {
    TruePeakBrickwall => self.limiter.process_frame(glued)
    HardClipNonLookahead =>
      {
        left: clamp_double(glued.left, -self.ceiling_lin, self.ceiling_lin),
        right: clamp_double(glued.right, -self.ceiling_lin, self.ceiling_lin),
      }
    Bypass => glued
  }
}

///|
/// Reset all mastering stages.
pub fn MasterBus::reset(self : MasterBus) -> Unit {
  self.dc_l.reset()
  self.dc_r.reset()
  self.saturator.reset()
  self.compressor.reset()
  self.limiter.reset()
}

///|
pub impl StereoFx for MasterBus with fn process_frame(self, input) {
  MasterBus::process_frame(self, input)
}

///|
pub impl StereoFx for MasterBus with fn reset(self) {
  MasterBus::reset(self)
}

///|
pub impl StereoFx for MasterBus with fn latency_samples(self) {
  MasterBus::latency_samples(self)
}
