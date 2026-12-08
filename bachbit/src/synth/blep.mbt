///|
pub const PI : Double = 3.14159265358979323846

///|
pub const TAU : Double = 6.28318530717958647692

///|
pub const LN2 : Double = 0.69314718055994530942

///|
pub const MAX_NORM_FREQ : Double = 0.45

///|
pub fn clamp_double(x : Double, lo : Double, hi : Double) -> Double {
  if x.is_nan() || x < lo {
    lo
  } else if x > hi {
    hi
  } else {
    x
  }
}

///|
/// Wraps any finite phase into the half-open unit torus `[0.0, 1.0)`.
pub fn wrap_phase(phase : Double) -> Double {
  if phase.is_nan() || phase.is_inf() {
    return 0.0
  }
  let mut p = phase - phase.floor()
  if p < 0.0 {
    p = p + 1.0
  }
  if p >= 1.0 {
    0.0
  } else {
    p
  }
}

///|
/// Advances `phase` by signed increment `dt` and returns `(wrapped_phase, wrap_dir)`
/// where `wrap_dir` is `+1` on forward wrap, `-1` on backward wrap, or `0`.
pub fn wrap_phase_signed(phase : Double, dt : Double) -> (Double, Int) {
  if phase.is_nan() || phase.is_inf() || dt.is_nan() || dt.is_inf() {
    return (0.0, 0)
  }
  let raw = phase + dt
  let dir = if raw >= 1.0 {
    1
  } else if raw < 0.0 {
    -1
  } else {
    0
  }
  (wrap_phase(raw), dir)
}

///|
/// Signed 2-point quadratic PolyBLEP residual for a height-2 step at `phase = 0`.
/// Handles both positive (`dt > 0`) and negative (`dt < 0`) TZFM phase increments,
/// superposing both wrap boundaries when `|dt|` approaches Nyquist.
pub fn polyblep2(phase : Double, dt : Double) -> Double {
  let adt = dt.abs()
  if adt <= 1.0e-12 || adt.is_nan() || adt.is_inf() {
    return 0.0
  }
  let p = wrap_phase(phase)
  let mut sum = 0.0
  if p < adt {
    let t = p / adt
    sum = sum + (t + t - t * t - 1.0)
  }
  if p > 1.0 - adt {
    let t = (p - 1.0) / adt
    sum = sum + (t * t + t + t + 1.0)
  }
  sum
}

///|
/// Evaluates the 4-point cubic B-spline PolyBLEP residual (Esqueda et al., DAFx-16 Table 1)
/// scaled for a height-2 discontinuity at signed sample offset `u in (-2.0, 2.0)`.
fn polyblep4_kernel(u : Double) -> Double {
  if u >= 0.0 {
    if u < 1.0 {
      let u2 = u * u
      let u3 = u2 * u
      let u4 = u2 * u2
      -1.0 + (4.0 / 3.0) * u - (2.0 / 3.0) * u3 + 0.25 * u4
    } else if u < 2.0 {
      let v = 2.0 - u
      let v2 = v * v
      -(v2 * v2) / 12.0
    } else {
      0.0
    }
  } else if u > -1.0 {
    let u2 = u * u
    let u3 = u2 * u
    let u4 = u2 * u2
    1.0 + (4.0 / 3.0) * u - (2.0 / 3.0) * u3 - 0.25 * u4
  } else if u > -2.0 {
    let v = 2.0 + u
    let v2 = v * v
    v2 * v2 / 12.0
  } else {
    0.0
  }
}

///|
/// Signed 4-point cubic B-spline PolyBLEP residual for a height-2 step at `phase = 0`.
/// Handles both positive and negative phase increments (Through-Zero FM) and cleanly
/// sums overlapping boundary regions near Nyquist (`|dt| <= 0.45`).
pub fn polyblep4(phase : Double, dt : Double) -> Double {
  let adt = dt.abs()
  if adt <= 1.0e-12 || adt.is_nan() || adt.is_inf() {
    return 0.0
  }
  let p = wrap_phase(phase)
  let span = 2.0 * adt
  let mut sum = 0.0
  if p < span {
    sum = sum + polyblep4_kernel(p / adt)
  }
  if p > 1.0 - span {
    sum = sum + polyblep4_kernel((p - 1.0) / adt)
  }
  sum
}

///|
/// Signed-jump 4-point PolyBLEP residual when explicitly scaling a discontinuity of height
/// `jump` triggered by a signed phase increment `dt` (inverts polarity on `dt < 0` TZFM).
pub fn polyblep4_signed(phase : Double, dt : Double, jump : Double) -> Double {
  if dt == 0.0 || dt.is_nan() || dt.is_inf() {
    return 0.0
  }
  let sign = if dt < 0.0 { -1.0 } else { 1.0 }
  0.5 * jump * sign * polyblep4(phase, dt)
}

///|
/// Evaluates the even 4-point cubic B-spline PolyBLAMP residual (Esqueda et al., DAFx-16 Table 1)
/// for a unit slope discontinuity at sample distance `a = |u| in [0.0, 2.0)`.
fn polyblamp4_kernel(a : Double) -> Double {
  if a < 1.0 {
    let a2 = a * a
    let a4 = a2 * a2
    let a5 = a4 * a
    a5 / 40.0 - a4 / 12.0 + a2 / 3.0 - 0.5 * a + 7.0 / 30.0
  } else if a < 2.0 {
    let v = 2.0 - a
    let v2 = v * v
    v2 * v2 * v / 120.0
  } else {
    0.0
  }
}

///|
/// Signed 4-point cubic B-spline PolyBLAMP residual for a unit slope corner at `phase = 0`.
/// Returns `|dt| * L(|u|)` supporting both positive and negative (`dt < 0`) phase increments.
pub fn polyblamp(phase : Double, dt : Double) -> Double {
  let adt = dt.abs()
  if adt <= 1.0e-12 || adt.is_nan() || adt.is_inf() {
    return 0.0
  }
  let p = wrap_phase(phase)
  let span = 2.0 * adt
  let mut sum = 0.0
  if p < span {
    sum = sum + polyblamp4_kernel(p / adt)
  }
  if p > 1.0 - span {
    sum = sum + polyblamp4_kernel((1.0 - p) / adt)
  }
  sum * adt
}

///|
/// Lightweight 2-point quadratic PolyBLAMP residual for a unit slope corner at `phase = 0`.
pub fn polyblamp2(phase : Double, dt : Double) -> Double {
  let adt = dt.abs()
  if adt <= 1.0e-12 || adt.is_nan() || adt.is_inf() {
    return 0.0
  }
  let p = wrap_phase(phase)
  let mut sum = 0.0
  if p < adt {
    let v = 1.0 - p / adt
    sum = sum + v * v * v / 6.0
  }
  if p > 1.0 - adt {
    let v = 1.0 - (1.0 - p) / adt
    sum = sum + v * v * v / 6.0
  }
  sum * adt
}

///|
/// Evaluates `polyblep4` centered at an arbitrary phase edge `edge in [0.0, 1.0)`.
pub fn polyblep4_at(phase : Double, edge : Double, dt : Double) -> Double {
  polyblep4(wrap_phase(phase - edge), dt)
}

///|
/// Evaluates `polyblamp` centered at an arbitrary slope corner `corner in [0.0, 1.0)`.
pub fn polyblamp_at(phase : Double, corner : Double, dt : Double) -> Double {
  polyblamp(wrap_phase(phase - corner), dt)
}

///|
/// Deterministic xorshift32 PRNG for allocation-free cross-target noise & unison seeding.
pub struct Rng {
  mut state : UInt
}

///|
pub fn Rng::new(seed : UInt) -> Rng {
  let s = if seed == 0U { 0x6D2B79F5U } else { seed }
  { state: s }
}

///|
pub fn Rng::next_u32(self : Rng) -> UInt {
  let mut x = self.state
  x = x ^ (x << 13)
  x = x ^ (x >> 17)
  x = x ^ (x << 5)
  self.state = x
  x
}

///|
/// Uniform sample in `[0.0, 1.0)`.
pub fn Rng::unipolar(self : Rng) -> Double {
  let hi = self.next_u32() >> 8
  hi.to_double() / 16777216.0
}

///|
/// Uniform sample in `[-1.0, 1.0]`.
pub fn Rng::bipolar(self : Rng) -> Double {
  self.unipolar() * 2.0 - 1.0
}
