///|
/// Ill-conditioning guard threshold for 1st-order ADAA (WM-008: `< 1e-6`).
pub const ADAA_EPS : Double = 1.0e-6

///|
/// Outer guard threshold for 2nd-order ADAA (`>= ADAA_EPS` to avoid `O(1/dx^2)` cancellation).
const ADAA2_EPS : Double = 1.0e-4

///|
const PI_SQ_OVER_24 : Double = 0.4112335167120566

///|
#derive(Debug, Eq)
pub(all) enum AdaaOrder {
  First
  Second
}

///|
fn sign_double(x : Double) -> Double {
  if x > 0.0 {
    1.0
  } else if x < 0.0 {
    -1.0
  } else {
    0.0
  }
}

///|
/// Overflow-free exact first antiderivative of `tanh(x)`: `ln(cosh(x))` with `F1(0) = 0`.
pub fn tanh_ad1(x : Double) -> Double {
  let ax = x.abs()
  ax + @math.ln_1p(@math.exp(-2.0 * ax)) - LN2
}

///|
/// Evaluates real dilogarithm `Li_2(z)` for `z in [-0.5, 0.5]` via rapidly converging series.
fn dilog_small(z : Double) -> Double {
  let mut term = z
  let mut sum = z
  for k = 2; k <= 52; k = k + 1 {
    term = term * z
    let kd = k.to_double()
    let add = term / (kd * kd)
    sum = sum + add
    if add.abs() <= 1.0e-17 * sum.abs() {
      break
    }
  }
  sum
}

///|
/// Exact real dilogarithm `Li_2(-u)` for `u in [0.0, 1.0]` using Landen's identity for `u > 0.5`.
fn dilog_neg_unit(u : Double) -> Double {
  if u <= 0.0 {
    return 0.0
  }
  if u <= 0.5 {
    dilog_small(-u)
  } else {
    let v = u / (1.0 + u)
    let l = @math.ln_1p(u)
    -dilog_small(v) - 0.5 * l * l
  }
}

///|
/// Exact second antiderivative of `tanh(x)`: `F2(x) = int_0^x ln(cosh(t)) dt` (odd, `F2(0)=0`).
pub fn tanh_ad2(x : Double) -> Double {
  let ax = x.abs()
  let u = @math.exp(-2.0 * ax)
  let mag = 0.5 * ax * ax - ax * LN2 + PI_SQ_OVER_24 + 0.5 * dilog_neg_unit(u)
  if x < 0.0 {
    -mag
  } else {
    mag
  }
}

///|
/// Cubic soft clipper `f(x) = 1.5*x - 0.5*x^3` for `|x| <= 1`, `sgn(x)` otherwise.
pub fn soft_clip_fn(x : Double) -> Double {
  if x >= 1.0 {
    1.0
  } else if x <= -1.0 {
    -1.0
  } else {
    1.5 * x - 0.5 * x * x * x
  }
}

///|
/// Exact first antiderivative of `soft_clip_fn(x)` (`F1(0) = 0`, `C^2` continuous at `|x|=1`).
pub fn soft_clip_ad1(x : Double) -> Double {
  let ax = x.abs()
  if ax <= 1.0 {
    let x2 = ax * ax
    0.75 * x2 - 0.125 * x2 * x2
  } else {
    ax - 0.375
  }
}

///|
/// Exact second antiderivative of `soft_clip_fn(x)` (`F2(0) = 0`, odd).
pub fn soft_clip_ad2(x : Double) -> Double {
  let ax = x.abs()
  let mag = if ax <= 1.0 {
    let x2 = ax * ax
    let x3 = x2 * ax
    0.25 * x3 - 0.025 * x3 * x2
  } else {
    0.5 * ax * ax - 0.375 * ax + 0.1
  }
  if x < 0.0 {
    -mag
  } else {
    mag
  }
}

///|
/// Hard clipper `clamp(x, -1.0, 1.0)`.
pub fn hard_clip_fn(x : Double) -> Double {
  clamp_double(x, -1.0, 1.0)
}

///|
/// Exact first antiderivative of `hard_clip_fn(x)` (`F1(0) = 0`).
pub fn hard_clip_ad1(x : Double) -> Double {
  let ax = x.abs()
  if ax <= 1.0 {
    0.5 * ax * ax
  } else {
    ax - 0.5
  }
}

///|
/// Exact second antiderivative of `hard_clip_fn(x)` (`F2(0) = 0`, odd).
pub fn hard_clip_ad2(x : Double) -> Double {
  let ax = x.abs()
  let mag = if ax <= 1.0 {
    ax * ax * ax / 6.0
  } else {
    0.5 * ax * ax - 0.5 * ax + 1.0 / 6.0
  }
  if x < 0.0 {
    -mag
  } else {
    mag
  }
}

///|
struct AdaaCore {
  order : AdaaOrder
  mut drive : Double
  mut x1 : Double
  mut x2 : Double
  mut ad1_x1 : Double
  mut ad2_x1 : Double
  mut d2 : Double
  mut primed : Bool
}

///|
fn AdaaCore::new(order : AdaaOrder, drive : Double) -> AdaaCore {
  {
    order,
    drive: clamp_double(drive, 0.0, 100.0),
    x1: 0.0,
    x2: 0.0,
    ad1_x1: 0.0,
    ad2_x1: 0.0,
    d2: 0.0,
    primed: false,
  }
}

///|
fn AdaaCore::reset(self : AdaaCore) -> Unit {
  self.x1 = 0.0
  self.x2 = 0.0
  self.ad1_x1 = 0.0
  self.ad2_x1 = 0.0
  self.d2 = 0.0
  self.primed = false
}

///|
fn AdaaCore::step(
  self : AdaaCore,
  input : Double,
  f : (Double) -> Double,
  ad1 : (Double) -> Double,
  ad2 : (Double) -> Double,
) -> Double {
  let clean = if input.is_nan() || input.is_inf() {
    0.0
  } else {
    input * self.drive
  }
  let x0 = clamp_double(clean, -1.0e6, 1.0e6)
  match self.order {
    First => {
      let f1_x0 = ad1(x0)
      let y = if !self.primed {
        self.primed = true
        f(x0)
      } else {
        let dx = x0 - self.x1
        if dx.abs() < ADAA_EPS {
          f(0.5 * (x0 + self.x1))
        } else {
          (f1_x0 - self.ad1_x1) / dx
        }
      }
      self.x1 = x0
      self.ad1_x1 = f1_x0
      y
    }
    Second => {
      let f2_x0 = ad2(x0)
      if !self.primed {
        self.primed = true
        self.x1 = x0
        self.x2 = x0
        self.ad2_x1 = f2_x0
        self.d2 = ad1(x0)
        return f(x0)
      }
      let dx1 = x0 - self.x1
      let d1 = if dx1.abs() < ADAA2_EPS {
        ad1(0.5 * (x0 + self.x1))
      } else {
        (f2_x0 - self.ad2_x1) / dx1
      }
      let dx2 = x0 - self.x2
      let y = if dx2.abs() < ADAA2_EPS {
        let x_bar = 0.5 * (x0 + self.x2)
        let delta = x_bar - self.x1
        if delta.abs() < ADAA2_EPS {
          f(0.5 * (x_bar + self.x1))
        } else {
          (2.0 / delta) * (ad1(x_bar) + (self.ad2_x1 - ad2(x_bar)) / delta)
        }
      } else {
        (2.0 / dx2) * (d1 - self.d2)
      }
      self.d2 = d1
      self.x2 = self.x1
      self.x1 = x0
      self.ad2_x1 = f2_x0
      // Weighted MVT guarantees exact output lies in [-1, 1] for unit-bounded curves.
      clamp_double(y, -1.0, 1.0)
    }
  }
}

///|
/// Antiderivative Anti-Aliased `tanh` waveshaper (1st or 2nd order, strictly bounded `[-1, 1]`).
pub struct AdaaTanh {
  core : AdaaCore
}

///|
pub fn AdaaTanh::new(
  order? : AdaaOrder = First,
  drive? : Double = 1.0,
) -> AdaaTanh {
  { core: AdaaCore::new(order, drive) }
}

///|
pub fn AdaaTanh::set_drive(self : AdaaTanh, drive : Double) -> Unit {
  self.core.drive = clamp_double(drive, 0.0, 100.0)
}

///|
pub fn AdaaTanh::reset(self : AdaaTanh) -> Unit {
  self.core.reset()
}

///|
pub fn AdaaTanh::tick(self : AdaaTanh, x : Double) -> Double {
  let y = self.core.step(x, v => @math.tanh(v), tanh_ad1, tanh_ad2)
  clamp_double(y, -1.0, 1.0)
}

///|
pub fn AdaaTanh::render_block(
  self : AdaaTanh,
  buf : FixedArray[Double],
  frames : Int,
) -> Unit {
  let n = if frames < buf.length() { frames } else { buf.length() }
  for i = 0; i < n; i = i + 1 {
    buf[i] = self.tick(buf[i])
  }
}

///|
/// Antiderivative Anti-Aliased cubic soft clipper (`1.5x - 0.5x^3` saturated to `[-1, 1]`).
pub struct AdaaSoftClip {
  core : AdaaCore
}

///|
pub fn AdaaSoftClip::new(
  order? : AdaaOrder = First,
  drive? : Double = 1.0,
) -> AdaaSoftClip {
  { core: AdaaCore::new(order, drive) }
}

///|
pub fn AdaaSoftClip::set_drive(self : AdaaSoftClip, drive : Double) -> Unit {
  self.core.drive = clamp_double(drive, 0.0, 100.0)
}

///|
pub fn AdaaSoftClip::reset(self : AdaaSoftClip) -> Unit {
  self.core.reset()
}

///|
pub fn AdaaSoftClip::tick(self : AdaaSoftClip, x : Double) -> Double {
  let y = self.core.step(x, soft_clip_fn, soft_clip_ad1, soft_clip_ad2)
  clamp_double(y, -1.0, 1.0)
}

///|
pub fn AdaaSoftClip::render_block(
  self : AdaaSoftClip,
  buf : FixedArray[Double],
  frames : Int,
) -> Unit {
  let n = if frames < buf.length() { frames } else { buf.length() }
  for i = 0; i < n; i = i + 1 {
    buf[i] = self.tick(buf[i])
  }
}

///|
/// Antiderivative Anti-Aliased hard clipper (`clamp(x, -1, 1)`).
pub struct AdaaHardClip {
  core : AdaaCore
}

///|
pub fn AdaaHardClip::new(
  order? : AdaaOrder = First,
  drive? : Double = 1.0,
) -> AdaaHardClip {
  { core: AdaaCore::new(order, drive) }
}

///|
pub fn AdaaHardClip::set_drive(self : AdaaHardClip, drive : Double) -> Unit {
  self.core.drive = clamp_double(drive, 0.0, 100.0)
}

///|
pub fn AdaaHardClip::reset(self : AdaaHardClip) -> Unit {
  self.core.reset()
}

///|
pub fn AdaaHardClip::tick(self : AdaaHardClip, x : Double) -> Double {
  let y = self.core.step(x, hard_clip_fn, hard_clip_ad1, hard_clip_ad2)
  clamp_double(y, -1.0, 1.0)
}

///|
pub fn AdaaHardClip::render_block(
  self : AdaaHardClip,
  buf : FixedArray[Double],
  frames : Int,
) -> Unit {
  let n = if frames < buf.length() { frames } else { buf.length() }
  for i = 0; i < n; i = i + 1 {
    buf[i] = self.tick(buf[i])
  }
}

///|
/// Suppresses unused helper warning if sign_double is needed externally.
pub fn shaper_sign(x : Double) -> Double {
  sign_double(x)
}
