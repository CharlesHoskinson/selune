///|
/// Subnormal flush threshold matching WM-011 (states below 1e-18 flush to exact 0.0).
pub const SUBNORMAL_FLOOR : Double = 1.0e-18

///|
/// Minimum clamped cutoff frequency in Hz.
pub const MIN_CUTOFF_HZ : Double = 10.0

///|
/// Maximum normalized cutoff ratio below Nyquist to keep tan(pi * fc / sr) finite.
pub const MAX_NYQUIST_RATIO : Double = 0.49

///|
/// Fallback sample rate in Hz when a non-finite or non-positive rate is supplied.
pub const DEFAULT_SAMPLE_RATE : Double = 48000.0

///|
/// Finite amplitude ceiling preventing squared intermediates from overflowing to Inf.
pub const MAX_SAMPLE_ABS : Double = 1.0e6

///|
/// Returns true iff `x` is neither NaN nor positive/negative infinity.
pub fn is_finite(x : Double) -> Bool {
  !x.is_nan() && !x.is_inf()
}

///|
/// Sanitizes a single audio sample: substitutes 0.0 for NaN/Inf, flushes tiny magnitudes
/// below `SUBNORMAL_FLOOR` to exact 0.0, and clamps extreme finite magnitudes.
pub fn sanitize_sample(x : Double) -> Double {
  if !is_finite(x) {
    0.0
  } else if x.abs() < SUBNORMAL_FLOOR {
    0.0
  } else if x > MAX_SAMPLE_ABS {
    MAX_SAMPLE_ABS
  } else if x < -MAX_SAMPLE_ABS {
    -MAX_SAMPLE_ABS
  } else {
    x
  }
}

///|
/// Sanitizes a sample rate into `[1000.0, 768000.0]` Hz with fallback `DEFAULT_SAMPLE_RATE`.
pub fn sanitize_sample_rate(sr : Double) -> Double {
  if !is_finite(sr) || sr <= 0.0 {
    DEFAULT_SAMPLE_RATE
  } else if sr < 1000.0 {
    1000.0
  } else if sr > 768000.0 {
    768000.0
  } else {
    sr
  }
}

///|
/// Sanitizes a cutoff frequency in Hz into `[MIN_CUTOFF_HZ, sr * MAX_NYQUIST_RATIO]`.
/// Non-finite inputs fall back to `min(1000.0, sr * MAX_NYQUIST_RATIO)`.
pub fn sanitize_cutoff(hz : Double, sr : Double) -> Double {
  let safe_sr = sanitize_sample_rate(sr)
  let hi = safe_sr * MAX_NYQUIST_RATIO
  let fallback = if 1000.0 < hi { 1000.0 } else { hi }
  if !is_finite(hz) {
    fallback
  } else if hz < MIN_CUTOFF_HZ {
    MIN_CUTOFF_HZ
  } else if hz > hi {
    hi
  } else {
    hz
  }
}

///|
/// Clamps `x` to `[lo, hi]`, substituting `fallback` when `x` is non-finite.
pub fn sanitize_range(
  x : Double,
  lo : Double,
  hi : Double,
  fallback : Double,
) -> Double {
  if !is_finite(x) {
    fallback
  } else if x < lo {
    lo
  } else if x > hi {
    hi
  } else {
    x
  }
}

///|
/// Flushes non-finite values and magnitudes strictly below `SUBNORMAL_FLOOR` to exact `0.0`.
pub fn flush_subnormal(x : Double) -> Double {
  if !is_finite(x) || x.abs() < SUBNORMAL_FLOOR {
    0.0
  } else {
    x
  }
}

///|
/// Bilinear frequency prewarping `g = tan(pi * fc / sr)` with NaN/Inf-safe clamping.
pub fn prewarp(hz : Double, sr : Double) -> Double {
  let safe_sr = sanitize_sample_rate(sr)
  let safe_hz = sanitize_cutoff(hz, safe_sr)
  @math.tan(@math.PI * safe_hz / safe_sr)
}

///|
/// Exact chord transconductance `tanh(x) / x` with smooth Taylor limit at `x -> 0`.
/// Always returns a finite value strictly in `(0.0, 1.0]` for bounded inputs.
pub fn tanh_chord(x : Double) -> Double {
  let safe = sanitize_sample(x)
  let ax = safe.abs()
  if ax < 1.0e-5 {
    1.0 - safe * safe / 3.0
  } else {
    @math.tanh(safe) / safe
  }
}

///|
/// Smooth hyperbolic-tangent soft clipper with NaN/Inf safety.
pub fn soft_clip(x : Double) -> Double {
  @math.tanh(sanitize_sample(x))
}
