///|
/// Safe power-of-two masked circular delay line with preallocated flat `FixedArray[Double]`.
/// Every internal read and write index is strictly masked into `[0, cap)`.
pub struct DelayLine {
  priv buf : FixedArray[Double]
  priv cap : Int
  priv mask : Int
  priv mut write_idx : Int
}

///|
/// Allocate a circular delay line able to hold at least `min_samples` samples.
/// Internal capacity is rounded up to a power of two (minimum 8) for branch-free masking.
pub fn DelayLine::new(min_samples : Int) -> DelayLine raise FxError {
  guard min_samples >= 1 else { raise InvalidBufferSize(size=min_samples) }
  let cap = next_power_of_two(if min_samples + 4 < 8 { 8 } else { min_samples + 4 })
  {
    buf: FixedArray::make(cap, 0.0),
    cap,
    mask: cap - 1,
    write_idx: 0,
  }
}

///|
/// Return the power-of-two buffer capacity.
pub fn DelayLine::capacity(self : DelayLine) -> Int {
  self.cap
}

///|
/// Return the current write cursor (always strictly in `[0, cap)`).
pub fn DelayLine::write_index(self : DelayLine) -> Int {
  self.write_idx
}

///|
/// Clear the delay line to silence.
pub fn DelayLine::clear(self : DelayLine) -> Unit {
  for i in 0..<self.cap {
    self.buf[i] = 0.0
  }
  self.write_idx = 0
}

///|
/// Write one sample and advance the masked write cursor.
pub fn DelayLine::write(self : DelayLine, sample : Double) -> Unit {
  let idx = self.write_idx & self.mask
  self.buf[idx] = sample
  self.write_idx = (idx + 1) & self.mask
}

///|
/// Read an integer-delayed sample `delay` frames before the next write position (`delay >= 1`).
/// Delay is safely clamped to `[1, cap - 1]`.
pub fn DelayLine::read_int(self : DelayLine, delay : Int) -> Double {
  let d = if delay < 1 {
    1
  } else if delay >= self.cap {
    self.cap - 1
  } else {
    delay
  }
  let idx = (self.write_idx - d) & self.mask
  self.buf[idx]
}

///|
/// Read a fractional-delayed sample using 4-point Catmull-Rom / cubic Hermite interpolation.
/// Clamps `delay_samples` into `[1.0, cap - 3.0]` so all four taps remain strictly in bounds.
pub fn DelayLine::read_hermite(
  self : DelayLine,
  delay_samples : Double,
) -> Double {
  let max_d = (self.cap - 3).to_double()
  let d = clamp_double(delay_samples, 1.0, if max_d < 1.0 { 1.0 } else { max_d })
  let i_part = d.floor().to_int()
  let frac = d - i_part.to_double()
  let base = self.write_idx - i_part
  // Note: larger delay means further back in time (smaller ring index).
  let xm1 = self.buf[(base + 1) & self.mask]
  let x0 = self.buf[base & self.mask]
  let x1 = self.buf[(base - 1) & self.mask]
  let x2 = self.buf[(base - 2) & self.mask]
  hermite4(xm1, x0, x1, x2, frac)
}

///|
/// Push one sample and read the integer-delayed output (1-sample minimum causal delay).
pub fn DelayLine::push_and_read_int(
  self : DelayLine,
  sample : Double,
  delay : Int,
) -> Double {
  let out = self.read_int(delay)
  self.write(sample)
  out
}

///|
/// Configuration for `StereoDelay` supporting tempo sync, cross-feedback, and lowpass damping.
#derive(Debug, Eq)
pub(all) struct StereoDelayConfig {
  max_delay_sec : Double
  delay_l_sec : Double
  delay_r_sec : Double
  feedback : Double
  cross_feedback : Double
  damping_hz : Double
  mix : Double
  glide_sec : Double
}

///|
/// Sensible default stereo delay configuration (3/8 dotted eighth feel at 120 BPM).
pub fn StereoDelayConfig::default() -> StereoDelayConfig {
  {
    max_delay_sec: 2.0,
    delay_l_sec: 0.25,
    delay_r_sec: 0.375,
    feedback: 0.45,
    cross_feedback: 0.2,
    damping_hz: 6000.0,
    mix: 0.35,
    glide_sec: 0.04,
  }
}

///|
/// Tempo-synced stereo feedback delay with Hermite interpolation, ping-pong cross-feedback,
/// one-pole lowpass damping, and strict stability bounds.
pub struct StereoDelay {
  priv sample_rate : Double
  priv line_l : DelayLine
  priv line_r : DelayLine
  priv mut cur_delay_l : Double
  priv mut cur_delay_r : Double
  priv mut target_delay_l : Double
  priv mut target_delay_r : Double
  priv glide_coeff : Double
  priv mut feedback : Double
  priv mut cross_feedback : Double
  priv mut damp_coeff : Double
  priv mut lp_l : Double
  priv mut lp_r : Double
  priv mut mix : Double
  priv max_delay_samples : Double
}

///|
/// Construct a stereo delay line with preallocated buffers.
pub fn StereoDelay::new(
  sample_rate : Double,
  config : StereoDelayConfig,
) -> StereoDelay raise FxError {
  guard sample_rate > 0.0 && sample_rate.is_finite() else {
    raise InvalidSampleRate(sr=sample_rate)
  }
  guard config.max_delay_sec > 0.0 && config.max_delay_sec <= 16.0 else {
    raise InvalidParameter(name="max_delay_sec", value=config.max_delay_sec)
  }
  let max_samples = (config.max_delay_sec * sample_rate).ceil().to_int()
  let line_l = DelayLine::new(if max_samples < 16 { 16 } else { max_samples })
  let line_r = DelayLine::new(if max_samples < 16 { 16 } else { max_samples })
  let max_d = (line_l.capacity() - 4).to_double()
  let dl = clamp_double(config.delay_l_sec * sample_rate, 1.0, max_d)
  let dr = clamp_double(config.delay_r_sec * sample_rate, 1.0, max_d)
  let glide_s = clamp_double(config.glide_sec, 0.001, 2.0)
  let glide_coeff = @math.exp(-1.0 / (glide_s * sample_rate))
  let damp_hz = clamp_double(config.damping_hz, 80.0, sample_rate * 0.45)
  let damp_coeff = @math.exp(-TWO_PI * damp_hz / sample_rate)
  let (fb, xfb) = clamp_feedback_pair(config.feedback, config.cross_feedback)
  {
    sample_rate,
    line_l,
    line_r,
    cur_delay_l: dl,
    cur_delay_r: dr,
    target_delay_l: dl,
    target_delay_r: dr,
    glide_coeff,
    feedback: fb,
    cross_feedback: xfb,
    damp_coeff,
    lp_l: 0.0,
    lp_r: 0.0,
    mix: clamp_double(config.mix, 0.0, 1.0),
    max_delay_samples: max_d,
  }
}

///|
/// Ensure total feedback norm (|fb| + |xfb|) stays strictly below 0.995 for guaranteed BIBO stability.
fn clamp_feedback_pair(fb : Double, xfb : Double) -> (Double, Double) {
  let f = clamp_double(fb, -0.99, 0.99)
  let x = clamp_double(xfb, -0.99, 0.99)
  let sum = f.abs() + x.abs()
  if sum > 0.99 {
    let scale = 0.99 / sum
    (f * scale, x * scale)
  } else {
    (f, x)
  }
}

///|
/// Set delay times in beats synchronized to `bpm` (e.g., 0.5 = eighth, 0.75 = dotted eighth).
pub fn StereoDelay::set_tempo_sync(
  self : StereoDelay,
  bpm : Double,
  beats_l : Double,
  beats_r : Double,
) -> Unit {
  let safe_bpm = clamp_double(bpm, 20.0, 400.0)
  let sec_per_beat = 60.0 / safe_bpm
  let dl = clamp_double(
    beats_l * sec_per_beat * self.sample_rate,
    1.0,
    self.max_delay_samples,
  )
  let dr = clamp_double(
    beats_r * sec_per_beat * self.sample_rate,
    1.0,
    self.max_delay_samples,
  )
  self.target_delay_l = dl
  self.target_delay_r = dr
}

///|
/// Update feedback and ping-pong cross-feedback safely within the contraction bound.
pub fn StereoDelay::set_feedback(
  self : StereoDelay,
  feedback : Double,
  cross_feedback : Double,
) -> Unit {
  let (fb, xfb) = clamp_feedback_pair(feedback, cross_feedback)
  self.feedback = fb
  self.cross_feedback = xfb
}

///|
/// Update feedback lowpass damping cutoff in Hz.
pub fn StereoDelay::set_damping_hz(self : StereoDelay, hz : Double) -> Unit {
  let fc = clamp_double(hz, 80.0, self.sample_rate * 0.45)
  self.damp_coeff = @math.exp(-TWO_PI * fc / self.sample_rate)
}

///|
/// Update wet/dry mix in `[0.0, 1.0]`.
pub fn StereoDelay::set_mix(self : StereoDelay, mix : Double) -> Unit {
  self.mix = clamp_double(mix, 0.0, 1.0)
}

///|
/// Expose internal ring buffer capacities and cursors for invariant checks.
pub fn StereoDelay::ring_cursors(self : StereoDelay) -> (Int, Int, Int, Int) {
  (
    self.line_l.write_index(),
    self.line_l.capacity(),
    self.line_r.write_index(),
    self.line_r.capacity(),
  )
}

///|
/// Process one stereo frame through the tempo-synced damped delay.
pub fn StereoDelay::process_frame(
  self : StereoDelay,
  input : StereoFrame,
) -> StereoFrame {
  self.cur_delay_l = self.target_delay_l +
    self.glide_coeff * (self.cur_delay_l - self.target_delay_l)
  self.cur_delay_r = self.target_delay_r +
    self.glide_coeff * (self.cur_delay_r - self.target_delay_r)
  let wet_l = self.line_l.read_hermite(self.cur_delay_l)
  let wet_r = self.line_r.read_hermite(self.cur_delay_r)
  let b = 1.0 - self.damp_coeff
  self.lp_l = flush_denormal(b * wet_l + self.damp_coeff * self.lp_l)
  self.lp_r = flush_denormal(b * wet_r + self.damp_coeff * self.lp_r)
  let fb_l = self.feedback * self.lp_l + self.cross_feedback * self.lp_r
  let fb_r = self.feedback * self.lp_r + self.cross_feedback * self.lp_l
  self.line_l.write(input.left + fb_l)
  self.line_r.write(input.right + fb_r)
  let dry_g = 1.0 - self.mix
  {
    left: input.left * dry_g + wet_l * self.mix,
    right: input.right * dry_g + wet_r * self.mix,
  }
}

///|
/// Reset delay state to silence.
pub fn StereoDelay::reset(self : StereoDelay) -> Unit {
  self.line_l.clear()
  self.line_r.clear()
  self.lp_l = 0.0
  self.lp_r = 0.0
  self.cur_delay_l = self.target_delay_l
  self.cur_delay_r = self.target_delay_r
}

///|
pub impl StereoFx for StereoDelay with fn process_frame(self, input) {
  StereoDelay::process_frame(self, input)
}

///|
pub impl StereoFx for StereoDelay with fn reset(self) {
  StereoDelay::reset(self)
}

///|
pub impl StereoFx for StereoDelay with fn latency_samples(_self) {
  0
}
