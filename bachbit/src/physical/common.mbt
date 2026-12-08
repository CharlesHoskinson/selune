///|
pub const MAX_DAMPING_GAIN : Double = 0.9995

///|
pub const MAX_MODAL_POLE_RADIUS : Double = 0.999899

///|
pub const ALLPASS_MIN_DELAY : Double = 0.1

///|
pub const ALLPASS_MAX_DELAY : Double = 1.1

///|
pub const MAX_MODAL_MODES : Int = 16

///|
pub const GRAIN_POOL_CAPACITY : Int = 32

///|
pub const TAU : Double = 6.283185307179586476925286766559

///|
pub suberror PhysicalError {
  InvalidSampleRate(sr~ : Double)
  InvalidFrequency(freq~ : Double)
  InvalidCapacity(cap~ : Int)
  InvalidExpression(msg~ : String)
}

///|
pub fn validate_sample_rate(sr : Double) -> Double raise PhysicalError {
  guard is_finite(sr) && sr >= 8000.0 && sr <= 384000.0 else {
    raise PhysicalError::InvalidSampleRate(sr~)
  }
  sr
}

///|
pub fn validate_frequency(
  freq : Double,
  sr : Double,
) -> Double raise PhysicalError {
  let safe_sr = validate_sample_rate(sr)
  guard is_finite(freq) && freq > 0.0 && freq < safe_sr * 0.49 else {
    raise PhysicalError::InvalidFrequency(freq~)
  }
  freq
}

///|
pub fn validate_capacity(cap : Int) -> Int raise PhysicalError {
  guard cap >= 64 && cap <= 65536 else {
    raise PhysicalError::InvalidCapacity(cap~)
  }
  cap
}

///|
pub fn validate_bytebeat_depth(depth : Int) -> Int raise PhysicalError {
  guard depth >= 1 && depth <= 128 else {
    raise PhysicalError::InvalidExpression(msg="bytebeat depth out of bounds")
  }
  depth
}

///|
pub fn is_finite(x : Double) -> Bool {
  !x.is_nan() && !x.is_inf()
}

///|
pub fn sanitize_finite(x : Double) -> Double {
  if is_finite(x) {
    x
  } else {
    0.0
  }
}

///|
pub fn clamp_double(x : Double, lo : Double, hi : Double) -> Double {
  if !is_finite(x) {
    lo
  } else if x < lo {
    lo
  } else if x > hi {
    hi
  } else {
    x
  }
}

///|
pub fn sanitize_sample_rate(sr : Double) -> Double {
  if !is_finite(sr) || sr <= 0.0 {
    48000.0
  } else {
    clamp_double(sr, 8000.0, 384000.0)
  }
}

///|
pub fn sanitize_damping_gain(g : Double) -> Double {
  if !is_finite(g) {
    0.0
  } else if g < 0.0 {
    0.0
  } else if g > MAX_DAMPING_GAIN {
    MAX_DAMPING_GAIN
  } else {
    g
  }
}

///|
pub fn sanitize_pole_radius(r : Double) -> Double {
  if !is_finite(r) {
    0.0
  } else if r < 0.0 {
    0.0
  } else if r > MAX_MODAL_POLE_RADIUS {
    MAX_MODAL_POLE_RADIUS
  } else {
    r
  }
}

///|
pub fn midi_to_hz(midi : Double) -> Double {
  let m = clamp_double(midi, 0.0, 127.0)
  440.0 * @math.pow(2.0, (m - 69.0) / 12.0)
}

///|
pub fn soft_clip(x : Double) -> Double {
  let v = sanitize_finite(x)
  let a = v.abs()
  if a < 1.0e-12 {
    v
  } else {
    v / (1.0 + a)
  }
}

///|
pub fn diode_clip(x : Double) -> Double {
  let v = sanitize_finite(x)
  if v >= 0.0 {
    v
  } else {
    let s = v * 2.0
    0.71 * s / (1.0 + s.abs())
  }
}

///|
pub fn ring_back_index(write : Int, back : Int, cap : Int) -> Int {
  if cap <= 0 {
    return 0
  }
  let w = ((write % cap) + cap) % cap
  let b = ((back % cap) + cap) % cap
  let diff = w - b
  if diff >= 0 {
    diff
  } else {
    diff + cap
  }
}

///|
pub fn hermite4(
  y0 : Double,
  y1 : Double,
  y2 : Double,
  y3 : Double,
  frac : Double,
) -> Double {
  let t = clamp_double(frac, 0.0, 1.0)
  let c0 = y1
  let c1 = 0.5 * (y2 - y0)
  let c2 = y0 - 2.5 * y1 + 2.0 * y2 - 0.5 * y3
  let c3 = 0.5 * (y3 - y0) + 1.5 * (y1 - y2)
  ((c3 * t + c2) * t + c1) * t + c0
}

///|
/// Deterministic xorshift32 PRNG (strictly non-zero state, cross-target parity).
pub struct Rng {
  priv mut state : UInt
}

///|
pub fn Rng::new(seed : UInt) -> Rng {
  let s = if seed == 0U { 0x9E3779B9U } else { seed }
  { state: s }
}

///|
pub fn Rng::next_u32(self : Rng) -> UInt {
  let mut x = self.state
  x = x ^ (x << 13)
  x = x ^ (x >> 17)
  x = x ^ (x << 5)
  if x == 0U {
    x = 0x6D2B79F5U
  }
  self.state = x
  x
}

///|
pub fn Rng::next_unipolar(self : Rng) -> Double {
  let bits = self.next_u32() >> 8
  bits.to_double() / 16777216.0
}

///|
pub fn Rng::next_bipolar(self : Rng) -> Double {
  self.next_unipolar() * 2.0 - 1.0
}

///|
/// Zero-Delay-Feedback State Variable Filter (Andrew Simper / Cytomic topology).
/// Unconditionally stable under fast cutoff/Q modulation when f < 0.49 * sr and Q >= 0.5.
pub struct ZdfSvf {
  priv mut ic1eq : Double
  priv mut ic2eq : Double
  priv mut k : Double
  priv mut a1 : Double
  priv mut a2 : Double
  priv mut a3 : Double
}

///|
pub fn ZdfSvf::new() -> ZdfSvf {
  let svf = {
    ic1eq: 0.0,
    ic2eq: 0.0,
    k: 1.0,
    a1: 0.0,
    a2: 0.0,
    a3: 0.0,
  }
  svf.set_freq_q(1000.0, 0.70710678, 48000.0)
  svf
}

///|
pub fn ZdfSvf::reset(self : ZdfSvf) -> Unit {
  self.ic1eq = 0.0
  self.ic2eq = 0.0
}

///|
pub fn ZdfSvf::set_freq_q(
  self : ZdfSvf,
  freq_hz : Double,
  q : Double,
  sr : Double,
) -> Unit {
  let safe_sr = sanitize_sample_rate(sr)
  let safe_f = clamp_double(freq_hz, 5.0, safe_sr * 0.45)
  let safe_q = clamp_double(q, 0.5, 400.0)
  let g = @math.tan(@math.PI * safe_f / safe_sr)
  let k = 1.0 / safe_q
  let a1 = 1.0 / (1.0 + g * (g + k))
  let a2 = g * a1
  let a3 = g * a2
  self.k = k
  self.a1 = a1
  self.a2 = a2
  self.a3 = a3
}

///|
pub fn ZdfSvf::tick_outputs(
  self : ZdfSvf,
  x : Double,
) -> (Double, Double, Double) {
  let v0 = sanitize_finite(x)
  let v3 = v0 - self.ic2eq
  let v1 = self.a1 * self.ic1eq + self.a2 * v3
  let v2 = self.ic2eq + self.a2 * self.ic1eq + self.a3 * v3
  let next_ic1 = 2.0 * v1 - self.ic1eq
  let next_ic2 = 2.0 * v2 - self.ic2eq
  self.ic1eq = if is_finite(next_ic1) {
    clamp_double(next_ic1, -1.0e6, 1.0e6)
  } else {
    0.0
  }
  self.ic2eq = if is_finite(next_ic2) {
    clamp_double(next_ic2, -1.0e6, 1.0e6)
  } else {
    0.0
  }
  let lp = sanitize_finite(v2)
  let bp = sanitize_finite(v1)
  let hp = sanitize_finite(v0 - self.k * v1 - v2)
  (lp, bp, hp)
}

///|
pub fn ZdfSvf::tick_lp(self : ZdfSvf, x : Double) -> Double {
  let (lp, _, _) = self.tick_outputs(x)
  lp
}

///|
pub fn ZdfSvf::tick_bp(self : ZdfSvf, x : Double) -> Double {
  let (_, bp, _) = self.tick_outputs(x)
  bp
}

///|
pub fn ZdfSvf::tick_hp(self : ZdfSvf, x : Double) -> Double {
  let (_, _, hp) = self.tick_outputs(x)
  hp
}

///|
pub fn ZdfSvf::energy(self : ZdfSvf) -> Double {
  self.ic1eq * self.ic1eq + self.ic2eq * self.ic2eq
}
