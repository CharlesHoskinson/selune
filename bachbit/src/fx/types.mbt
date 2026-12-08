///|
/// Stereo audio sample frame in 64-bit IEEE-754 floating point.
#derive(Debug, Eq)
pub(all) struct StereoFrame {
  left : Double
  right : Double
}

///|
/// Construct a stereo frame.
pub fn StereoFrame::new(left : Double, right : Double) -> StereoFrame {
  { left, right }
}

///|
/// Silent stereo frame.
pub fn StereoFrame::zero() -> StereoFrame {
  { left: 0.0, right: 0.0 }
}

///|
/// Typed configuration errors for spatial FX, convolution, and mastering processors.
#derive(Debug, Eq)
pub suberror FxError {
  InvalidSampleRate(sr~ : Double)
  InvalidBufferSize(size~ : Int)
  InvalidParameter(name~ : String, value~ : Double)
  EmptyImpulseResponse
}

///|
/// Common block-processing interface for stereo audio effects.
pub(open) trait StereoFx {
  fn process_frame(Self, input : StereoFrame) -> StereoFrame
  fn reset(Self) -> Unit
  fn latency_samples(Self) -> Int
}

///|
/// Two times pi constant.
pub const TWO_PI : Double = 6.283185307179586476925286766559

///|
/// Convert decibels relative to full scale (dBFS) to linear amplitude.
pub fn dbfs_to_linear(db : Double) -> Double {
  @math.pow(10.0, db / 20.0)
}

///|
/// Convert linear amplitude to dBFS with a -180 dBFS floor.
pub fn linear_to_dbfs(amp : Double) -> Double {
  let a = amp.abs()
  if a <= 1.0e-9 {
    -180.0
  } else {
    20.0 * @math.log10(a)
  }
}

///|
/// Clamp a double value into [lo, hi].
pub fn clamp_double(x : Double, lo : Double, hi : Double) -> Double {
  if x < lo {
    lo
  } else if x > hi {
    hi
  } else {
    x
  }
}

///|
/// Flush subnormal floating-point values to zero to prevent CPU slowdowns in IIR loops.
pub fn flush_denormal(x : Double) -> Double {
  if x.abs() < 1.0e-20 {
    0.0
  } else {
    x
  }
}

///|
/// Check whether `n` is a positive power of two.
pub fn is_power_of_two(n : Int) -> Bool {
  n > 0 && (n & (n - 1)) == 0
}

///|
/// Return the smallest power of two >= `n` (minimum 2).
pub fn next_power_of_two(n : Int) -> Int {
  let mut p = 2
  while p < n && p < 1073741824 {
    p = p << 1
  }
  p
}

///|
/// Safe non-negative modulo wrap keeping the result strictly in `[0, cap)`.
pub fn wrap_index(idx : Int, cap : Int) -> Int {
  let m = idx % cap
  if m < 0 {
    m + cap
  } else {
    m
  }
}

///|
/// 4-point Catmull-Rom / cubic Hermite interpolation at fractional offset `t` in `[0, 1)`.
pub fn hermite4(
  xm1 : Double,
  x0 : Double,
  x1 : Double,
  x2 : Double,
  t : Double,
) -> Double {
  let c0 = x0
  let c1 = 0.5 * (x1 - xm1)
  let c2 = xm1 - 2.5 * x0 + 2.0 * x1 - 0.5 * x2
  let c3 = 0.5 * (x2 - xm1) + 1.5 * (x0 - x1)
  ((c3 * t + c2) * t + c1) * t + c0
}

///|
/// First-order unity-passband DC blocking high-pass filter.
pub struct DcBlocker {
  priv coeff : Double
  priv norm : Double
  priv mut prev_x : Double
  priv mut prev_y : Double
}

///|
/// Create a DC blocker tuned to `cutoff_hz` (typically 5-20 Hz) at `sample_rate`.
pub fn DcBlocker::new(
  sample_rate : Double,
  cutoff_hz? : Double = 10.0,
) -> DcBlocker {
  let sr = if sample_rate > 0.0 { sample_rate } else { 48000.0 }
  let fc = clamp_double(cutoff_hz, 0.5, sr * 0.1)
  let r = @math.exp(-TWO_PI * fc / sr)
  { coeff: r, norm: 0.5 * (1.0 + r), prev_x: 0.0, prev_y: 0.0 }
}

///|
/// Process one sample through the DC blocker.
pub fn DcBlocker::process_sample(self : DcBlocker, x : Double) -> Double {
  let y = self.norm * (x - self.prev_x) + self.coeff * self.prev_y
  let y_clean = flush_denormal(y)
  self.prev_x = x
  self.prev_y = y_clean
  y_clean
}

///|
/// Reset DC blocker state to silence.
pub fn DcBlocker::reset(self : DcBlocker) -> Unit {
  self.prev_x = 0.0
  self.prev_y = 0.0
}
