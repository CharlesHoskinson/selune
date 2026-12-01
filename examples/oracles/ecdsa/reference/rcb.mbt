///|
/// Complete homogeneous projective formulas (`Y^2 Z = X^3 + a X Z^2 + b Z^3`, identity `(0 : 1 : 0)`)
/// from Renes–Costello–Batina (ePrint 2015/1060) over unbounded `BigInt` (`ALG-Q2`, `ALG-F1`):
/// - `a = 0` (`secp256k1`, `toy_f79_b7`): Algorithm 7 (full add), Algorithm 8 (mixed add, finite Q), Algorithm 9 (doubling)
/// - `a = -3` (`secp256r1` / P-256): Algorithm 4 (full add), Algorithm 5 (mixed add, finite Q), Algorithm 6 (doubling)

///|
/// Homogeneous projective curve point `(X : Y : Z)`. Identity is `(0 : 1 : 0)`.
/// `(0, 0, 0)` is invalid and strictly rejected on affine conversion.
#derive(Eq, Debug)
pub(all) struct RefProjPoint {
  x : BigInt
  y : BigInt
  z : BigInt
}

///|
pub fn RefProjPoint::infinity() -> RefProjPoint {
  { x: 0N, y: 1N, z: 0N }
}

///|
pub fn RefProjPoint::from_affine(pt : RefPoint) -> RefProjPoint {
  match pt {
    Infinity => RefProjPoint::infinity()
    Affine(x, y) => { x, y, z: 1N }
  }
}

///|
/// Check whether `(X : Y : Z)` is a valid projective representative on `Y^2 Z = X^3 + a X Z^2 + b Z^3`.
/// Strictly rejects `(0, 0, 0)` and any `Z = 0` point with `X != 0`.
pub fn RefProjPoint::is_valid_on_curve(
  self : RefProjPoint,
  curve : RefCurve,
) -> Bool {
  let x = mod_pos(self.x, curve.p)
  let y = mod_pos(self.y, curve.p)
  let z = mod_pos(self.z, curve.p)
  if x == 0N && y == 0N && z == 0N {
    return false
  }
  if z == 0N {
    return x == 0N && y != 0N
  }
  let lhs = mod_pos(y * y * z, curve.p)
  let rhs = mod_pos(
    x * x * x + curve.a * x * z * z + curve.b * z * z * z,
    curve.p,
  )
  lhs == rhs
}

///|
/// Convert homogeneous projective point to canonical affine point (`ALG-Q2`).
/// Strictly gates affine recovery by `Z != 0` and rejects `(0, 0, 0)` or malformed `(X != 0, Y, 0)`.
pub fn RefProjPoint::to_affine(
  self : RefProjPoint,
  curve : RefCurve,
) -> RefPoint? {
  let x = mod_pos(self.x, curve.p)
  let y = mod_pos(self.y, curve.p)
  let z = mod_pos(self.z, curve.p)
  if z == 0N {
    if x == 0N && y != 0N {
      return Some(Infinity)
    }
    return None
  }
  let zinv = match mod_inv(z, curve.p) {
    None => return None
    Some(v) => v
  }
  let ax = mod_pos(x * zinv, curve.p)
  let ay = mod_pos(y * zinv, curve.p)
  let pt = RefPoint::Affine(ax, ay)
  if is_on_curve(curve, pt) {
    Some(pt)
  } else {
    None
  }
}

///|
/// Scale projective representative `(X : Y : Z) -> (λX : λY : λZ)` for testing arbitrary valid `Z != 1` representatives.
pub fn RefProjPoint::scale(
  self : RefProjPoint,
  curve : RefCurve,
  lambda : BigInt,
) -> RefProjPoint {
  let l = mod_pos(lambda, curve.p)
  {
    x: mod_pos(self.x * l, curve.p),
    y: mod_pos(self.y * l, curve.p),
    z: mod_pos(self.z * l, curve.p),
  }
}

// ============================================================================
// Renes–Costello–Batina (ePrint 2015/1060) — a = 0 Curves (Alg 7, Alg 8, Alg 9)
// ============================================================================

///|
/// RCB Algorithm 7: Complete projective addition for prime-order `a = 0` curves (`b3 = 3b mod p`).
/// Exception-free across ALL valid projective inputs (including `P = Q`, `P = -Q`, `P = 𝒪`, `Q = 𝒪`).
pub fn rcb_add_a0(
  curve : RefCurve,
  p1 : RefProjPoint,
  p2 : RefProjPoint,
) -> RefProjPoint {
  let p = curve.p
  let b3 = curve.b3
  let x1 = mod_pos(p1.x, p)
  let y1 = mod_pos(p1.y, p)
  let z1 = mod_pos(p1.z, p)
  let x2 = mod_pos(p2.x, p)
  let y2 = mod_pos(p2.y, p)
  let z2 = mod_pos(p2.z, p)

  let mut t0 = mod_pos(x1 * x2, p)
  let mut t1 = mod_pos(y1 * y2, p)
  let mut t2 = mod_pos(z1 * z2, p)
  let mut t3 = mod_pos(x1 + y1, p)
  let mut t4 = mod_pos(x2 + y2, p)
  t3 = mod_pos(t3 * t4, p)
  t4 = mod_pos(t0 + t1, p)
  t3 = mod_pos(t3 - t4, p)
  t4 = mod_pos(y1 + z1, p)
  let mut x3 = mod_pos(y2 + z2, p)
  t4 = mod_pos(t4 * x3, p)
  x3 = mod_pos(t1 + t2, p)
  t4 = mod_pos(t4 - x3, p)
  x3 = mod_pos(x1 + z1, p)
  let mut y3 = mod_pos(x2 + z2, p)
  x3 = mod_pos(x3 * y3, p)
  y3 = mod_pos(t0 + t2, p)
  y3 = mod_pos(x3 - y3, p)
  x3 = mod_pos(t0 + t0, p)
  t0 = mod_pos(x3 + t0, p)
  t2 = mod_pos(b3 * t2, p)
  let mut z3 = mod_pos(t1 + t2, p)
  t1 = mod_pos(t1 - t2, p)
  y3 = mod_pos(b3 * y3, p)
  x3 = mod_pos(t4 * y3, p)
  t2 = mod_pos(t3 * t1, p)
  x3 = mod_pos(t2 - x3, p)
  y3 = mod_pos(y3 * t0, p)
  t1 = mod_pos(t1 * z3, p)
  y3 = mod_pos(t1 + y3, p)
  t0 = mod_pos(t0 * t3, p)
  z3 = mod_pos(z3 * t4, p)
  z3 = mod_pos(z3 + t0, p)
  { x: x3, y: y3, z: z3 }
}

///|
/// RCB Algorithm 8: Complete mixed addition for prime-order `a = 0` curves.
/// Precondition (`ALG-Q2`): second operand MUST be a validated finite point `(x2, y2)` (`Q != 𝒪`, `Z2 = 1`).
pub fn rcb_add_mixed_a0(
  curve : RefCurve,
  p1 : RefProjPoint,
  x2_in : BigInt,
  y2_in : BigInt,
) -> RefProjPoint {
  let p = curve.p
  let b3 = curve.b3
  let x1 = mod_pos(p1.x, p)
  let y1 = mod_pos(p1.y, p)
  let z1 = mod_pos(p1.z, p)
  let x2 = mod_pos(x2_in, p)
  let y2 = mod_pos(y2_in, p)

  let mut t0 = mod_pos(x1 * x2, p)
  let mut t1 = mod_pos(y1 * y2, p)
  let mut t3 = mod_pos(x2 + y2, p)
  let mut t4 = mod_pos(x1 + y1, p)
  t3 = mod_pos(t3 * t4, p)
  t4 = mod_pos(t0 + t1, p)
  t3 = mod_pos(t3 - t4, p)
  t4 = mod_pos(y2 * z1, p)
  t4 = mod_pos(t4 + y1, p)
  let mut y3 = mod_pos(x2 * z1, p)
  y3 = mod_pos(y3 + x1, p)
  let mut x3 = mod_pos(t0 + t0, p)
  t0 = mod_pos(x3 + t0, p)
  let mut t2 = mod_pos(b3 * z1, p)
  let mut z3 = mod_pos(t1 + t2, p)
  t1 = mod_pos(t1 - t2, p)
  y3 = mod_pos(b3 * y3, p)
  x3 = mod_pos(t4 * y3, p)
  t2 = mod_pos(t3 * t1, p)
  x3 = mod_pos(t2 - x3, p)
  y3 = mod_pos(y3 * t0, p)
  t1 = mod_pos(t1 * z3, p)
  y3 = mod_pos(t1 + y3, p)
  t0 = mod_pos(t0 * t3, p)
  z3 = mod_pos(z3 * t4, p)
  z3 = mod_pos(z3 + t0, p)
  { x: x3, y: y3, z: z3 }
}

///|
/// RCB Algorithm 9: Exception-free projective doubling for prime-order `a = 0` curves.
pub fn rcb_double_a0(curve : RefCurve, pt : RefProjPoint) -> RefProjPoint {
  let p = curve.p
  let b3 = curve.b3
  let x = mod_pos(pt.x, p)
  let y = mod_pos(pt.y, p)
  let z = mod_pos(pt.z, p)

  let mut t0 = mod_pos(y * y, p)
  let mut z3 = mod_pos(t0 + t0, p)
  z3 = mod_pos(z3 + z3, p)
  z3 = mod_pos(z3 + z3, p)
  let mut t1 = mod_pos(y * z, p)
  let mut t2 = mod_pos(z * z, p)
  t2 = mod_pos(b3 * t2, p)
  let mut x3 = mod_pos(t2 * z3, p)
  let mut y3 = mod_pos(t0 + t2, p)
  z3 = mod_pos(t1 * z3, p)
  t1 = mod_pos(t2 + t2, p)
  t2 = mod_pos(t1 + t2, p)
  t0 = mod_pos(t0 - t2, p)
  y3 = mod_pos(t0 * y3, p)
  y3 = mod_pos(x3 + y3, p)
  t1 = mod_pos(x * y, p)
  x3 = mod_pos(t0 * t1, p)
  x3 = mod_pos(x3 + x3, p)
  { x: x3, y: y3, z: z3 }
}

// ============================================================================
// Renes–Costello–Batina (ePrint 2015/1060) — a = -3 Curves (Alg 4, Alg 5, Alg 6)
// ============================================================================

///|
/// RCB Algorithm 4: Complete projective addition for prime-order `a = -3` curves (e.g. `secp256r1` / P-256).
/// Exception-free across ALL valid projective inputs (including `P = Q`, `P = -Q`, `P = 𝒪`, `Q = 𝒪`).
pub fn rcb_add_a_minus_3(
  curve : RefCurve,
  p1 : RefProjPoint,
  p2 : RefProjPoint,
) -> RefProjPoint {
  let p = curve.p
  let b = curve.b
  let x1 = mod_pos(p1.x, p)
  let y1 = mod_pos(p1.y, p)
  let z1 = mod_pos(p1.z, p)
  let x2 = mod_pos(p2.x, p)
  let y2 = mod_pos(p2.y, p)
  let z2 = mod_pos(p2.z, p)

  let mut t0 = mod_pos(x1 * x2, p) // u = X1*X2
  let mut t1 = mod_pos(y1 * y2, p) // v = Y1*Y2
  let mut t2 = mod_pos(z1 * z2, p) // w = Z1*Z2
  let mut t3 = mod_pos(x1 + y1, p)
  let mut t4 = mod_pos(x2 + y2, p)
  t3 = mod_pos(t3 * t4, p)
  t4 = mod_pos(t0 + t1, p)
  t3 = mod_pos(t3 - t4, p) // s = X1*Y2 + X2*Y1
  t4 = mod_pos(y1 + z1, p)
  let mut x3 = mod_pos(y2 + z2, p)
  t4 = mod_pos(t4 * x3, p)
  x3 = mod_pos(t1 + t2, p)
  t4 = mod_pos(t4 - x3, p) // pp = Y1*Z2 + Y2*Z1
  x3 = mod_pos(x1 + z1, p)
  let mut y3 = mod_pos(x2 + z2, p)
  x3 = mod_pos(x3 * y3, p)
  y3 = mod_pos(t0 + t2, p)
  y3 = mod_pos(x3 - y3, p) // q = X1*Z2 + X2*Z1
  let mut z3 = mod_pos(b * t2, p) // b*w
  x3 = mod_pos(y3 - z3, p) // q - b*w
  z3 = mod_pos(x3 + x3, p)
  x3 = mod_pos(x3 + z3, p) // 3*(q - b*w)
  let a_for_z = mod_pos(t1 - x3, p) // v - 3*(q - b*w) = v + a*q + 3*b*w
  let a_for_x = mod_pos(t1 + x3, p) // v + 3*(q - b*w) = v - a*q - 3*b*w
  y3 = mod_pos(b * y3, p) // b*q
  t1 = mod_pos(t2 + t2, p)
  t2 = mod_pos(t1 + t2, p) // 3*w
  y3 = mod_pos(y3 - t2, p) // b*q - 3*w
  y3 = mod_pos(y3 - t0, p) // b*q - 3*w - u
  t1 = mod_pos(y3 + y3, p)
  y3 = mod_pos(t1 + y3, p) // B = 3*(b*q - 3*w - u) = a*u + 3*b*q - a^2*w
  t1 = mod_pos(t0 + t0, p)
  t0 = mod_pos(t1 + t0, p) // 3*u
  t0 = mod_pos(t0 - t2, p) // C = 3*u - 3*w = 3*u + a*w
  t1 = mod_pos(t4 * y3, p) // pp * B
  t2 = mod_pos(t0 * y3, p) // C * B
  y3 = mod_pos(a_for_x * a_for_z, p)
  y3 = mod_pos(y3 + t2, p) // Y3 = A_for_X*A_for_Z + C*B
  x3 = mod_pos(t3 * a_for_x, p)
  x3 = mod_pos(x3 - t1, p) // X3 = s*A_for_X - pp*B
  z3 = mod_pos(t4 * a_for_z, p)
  t1 = mod_pos(t3 * t0, p)
  z3 = mod_pos(z3 + t1, p) // Z3 = pp*A_for_Z + s*C
  { x: x3, y: y3, z: z3 }
}

///|
/// RCB Algorithm 5: Complete mixed addition for prime-order `a = -3` curves.
/// Precondition (`ALG-Q2`): second operand MUST be a validated finite point `(x2, y2)` (`Q != 𝒪`, `Z2 = 1`).
pub fn rcb_add_mixed_a_minus_3(
  curve : RefCurve,
  p1 : RefProjPoint,
  x2_in : BigInt,
  y2_in : BigInt,
) -> RefProjPoint {
  let p = curve.p
  let b = curve.b
  let x1 = mod_pos(p1.x, p)
  let y1 = mod_pos(p1.y, p)
  let z1 = mod_pos(p1.z, p)
  let x2 = mod_pos(x2_in, p)
  let y2 = mod_pos(y2_in, p)

  let mut t0 = mod_pos(x1 * x2, p) // u = X1*X2
  let mut t1 = mod_pos(y1 * y2, p) // v = Y1*Y2
  let mut t3 = mod_pos(x2 + y2, p)
  let mut t4 = mod_pos(x1 + y1, p)
  t3 = mod_pos(t3 * t4, p)
  t4 = mod_pos(t0 + t1, p)
  t3 = mod_pos(t3 - t4, p) // s = X1*Y2 + X2*Y1
  t4 = mod_pos(y2 * z1, p)
  t4 = mod_pos(t4 + y1, p) // pp = Y1 + Y2*Z1
  let mut y3 = mod_pos(x2 * z1, p)
  y3 = mod_pos(y3 + x1, p) // q = X1 + X2*Z1
  let mut z3 = mod_pos(b * z1, p) // b*Z1
  let mut x3 = mod_pos(y3 - z3, p) // q - b*Z1
  z3 = mod_pos(x3 + x3, p)
  x3 = mod_pos(x3 + z3, p) // 3*(q - b*Z1)
  let a_for_z = mod_pos(t1 - x3, p)
  let a_for_x = mod_pos(t1 + x3, p)
  y3 = mod_pos(b * y3, p) // b*q
  t1 = mod_pos(z1 + z1, p)
  let mut t2 = mod_pos(t1 + z1, p) // 3*Z1
  y3 = mod_pos(y3 - t2, p) // b*q - 3*Z1
  y3 = mod_pos(y3 - t0, p) // b*q - 3*Z1 - u
  t1 = mod_pos(y3 + y3, p)
  y3 = mod_pos(t1 + y3, p) // B = 3*(b*q - 3*Z1 - u)
  t1 = mod_pos(t0 + t0, p)
  t0 = mod_pos(t1 + t0, p) // 3*u
  t0 = mod_pos(t0 - t2, p) // C = 3*u - 3*Z1
  t1 = mod_pos(t4 * y3, p)
  t2 = mod_pos(t0 * y3, p)
  y3 = mod_pos(a_for_x * a_for_z, p)
  y3 = mod_pos(y3 + t2, p)
  x3 = mod_pos(t3 * a_for_x, p)
  x3 = mod_pos(x3 - t1, p)
  z3 = mod_pos(t4 * a_for_z, p)
  t1 = mod_pos(t3 * t0, p)
  z3 = mod_pos(z3 + t1, p)
  { x: x3, y: y3, z: z3 }
}

///|
/// RCB Algorithm 6: Exception-free projective doubling for prime-order `a = -3` curves.
pub fn rcb_double_a_minus_3(
  curve : RefCurve,
  pt : RefProjPoint,
) -> RefProjPoint {
  let p = curve.p
  let b = curve.b
  let x = mod_pos(pt.x, p)
  let y = mod_pos(pt.y, p)
  let z = mod_pos(pt.z, p)

  let t0 = mod_pos(x * x, p) // X^2
  let t1 = mod_pos(y * y, p) // Y^2
  let t2 = mod_pos(z * z, p) // Z^2
  let mut t3 = mod_pos(x * y, p)
  t3 = mod_pos(t3 + t3, p) // 2*X*Y
  let mut z_xz = mod_pos(x * z, p)
  z_xz = mod_pos(z_xz + z_xz, p) // 2*X*Z
  let y_tmp = mod_pos(b * t2 - z_xz, p) // b*Z^2 - 2*X*Z
  let three_y_tmp = mod_pos(y_tmp + y_tmp + y_tmp, p) // 3*(b*Z^2 - 2*X*Z)
  let a_for_z = mod_pos(t1 + three_y_tmp, p) // Y^2 + 3*b*Z^2 - 6*X*Z
  let a_for_x = mod_pos(t1 - three_y_tmp, p) // Y^2 - 3*b*Z^2 + 6*X*Z
  let y_prod = mod_pos(a_for_x * a_for_z, p)
  let x_part = mod_pos(a_for_x * t3, p) // 2*X*Y * A_for_X
  let b_inner = mod_pos(b * z_xz - (t2 + t2 + t2) - t0, p) // 2*b*X*Z - 3*Z^2 - X^2
  let b_term = mod_pos(b_inner + b_inner + b_inner, p) // 3*(2*b*X*Z - 3*Z^2 - X^2)
  let c_inner = mod_pos(t0 - t2, p)
  let c_term = mod_pos(c_inner + c_inner + c_inner, p) // 3*(X^2 - Z^2)
  let y3 = mod_pos(y_prod + c_term * b_term, p)
  let t_yz = mod_pos(y * z + y * z, p) // 2*Y*Z
  let x3 = mod_pos(x_part - t_yz * b_term, p)
  let z3 = mod_pos(t_yz * a_for_z + t3 * c_term, p)
  { x: x3, y: y3, z: z3 }
}

///|
/// Dispatch complete projective addition according to curve family (`a = 0` vs `a = -3`).
pub fn rcb_add(
  curve : RefCurve,
  p1 : RefProjPoint,
  p2 : RefProjPoint,
) -> RefProjPoint {
  if curve.is_a_zero() {
    rcb_add_a0(curve, p1, p2)
  } else if curve.is_a_minus_3() {
    rcb_add_a_minus_3(curve, p1, p2)
  } else {
    abort("rcb_add supports a=0 or a=-3 curves")
  }
}

///|
/// Dispatch complete mixed addition (`Q` MUST be finite!) according to curve family.
pub fn rcb_add_mixed(
  curve : RefCurve,
  p1 : RefProjPoint,
  x2 : BigInt,
  y2 : BigInt,
) -> RefProjPoint {
  if curve.is_a_zero() {
    rcb_add_mixed_a0(curve, p1, x2, y2)
  } else if curve.is_a_minus_3() {
    rcb_add_mixed_a_minus_3(curve, p1, x2, y2)
  } else {
    abort("rcb_add_mixed supports a=0 or a=-3 curves")
  }
}

///|
/// Dispatch exception-free projective doubling according to curve family.
pub fn rcb_double(curve : RefCurve, pt : RefProjPoint) -> RefProjPoint {
  if curve.is_a_zero() {
    rcb_double_a0(curve, pt)
  } else if curve.is_a_minus_3() {
    rcb_double_a_minus_3(curve, pt)
  } else {
    abort("rcb_double supports a=0 or a=-3 curves")
  }
}

///|
/// Complete projective scalar multiplication `[k]P` using RCB doubling and full addition.
pub fn rcb_scalar_mul(
  curve : RefCurve,
  k : BigInt,
  pt : RefProjPoint,
) -> RefProjPoint {
  if k == 0N {
    return RefProjPoint::infinity()
  }
  let (scalar, base) = if k < 0N {
    (-k, { x: pt.x, y: mod_pos(-pt.y, curve.p), z: pt.z })
  } else {
    (k, pt)
  }
  let mut acc = RefProjPoint::infinity()
  let mut cur = base
  let mut rem = scalar
  while rem > 0N {
    if (rem & 1N) == 1N {
      acc = rcb_add(curve, acc, cur)
    }
    rem = rem >> 1
    if rem > 0N {
      cur = rcb_double(curve, cur)
    }
  }
  acc
}
