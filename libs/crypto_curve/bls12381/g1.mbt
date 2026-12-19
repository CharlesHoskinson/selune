///|
/// A point of the group G1: the subgroup of prime order `r` of
/// `E: y^2 = x^3 + 4` over `Fp`.
///
/// The representation is Jacobian: the affine point is `(x / z^2, y / z^3)`,
/// and `z = 0` is the point at infinity. A value of this type that a public
/// function returns is always in the subgroup. Internal code also uses the
/// type for points of `E` that are outside the subgroup.
struct G1 {
  x : Fp
  y : Fp
  z : Fp
}

///|
/// The point at infinity, which is the identity of G1.
pub fn g1_zero() -> G1 {
  { x: fp_zero, y: fp_one, z: fp_zero }
}

///|
fn g1_is_zero(p : G1) -> Bool {
  fp_is_zero(p.z)
}

///|
fn g1_from_affine(x : Fp, y : Fp) -> G1 {
  { x, y, z: fp_one }
}

///|
/// Point doubling for a curve with `a = 0`:
/// `S = 4 X Y^2`, `M = 3 X^2`, `X3 = M^2 - 2 S`, `Y3 = M (S - X3) - 8 Y^4`,
/// `Z3 = 2 Y Z`. The formulas give `Z3 = 0` for the point at infinity and for
/// a point with `y = 0` (a point of order 2). Both results are correct.
fn g1_double(p : G1) -> G1 {
  let yy = fp_sq(p.y)
  let s = fp_dbl(fp_dbl(fp_mul(p.x, yy)))
  let xx = fp_sq(p.x)
  let m = fp_add(fp_dbl(xx), xx)
  let x3 = fp_sub(fp_sq(m), fp_dbl(s))
  let y4_8 = fp_dbl(fp_dbl(fp_dbl(fp_sq(yy))))
  let y3 = fp_sub(fp_mul(m, fp_sub(s, x3)), y4_8)
  let z3 = fp_dbl(fp_mul(p.y, p.z))
  { x: x3, y: y3, z: z3 }
}

///|
/// Complete point addition. It handles the point at infinity, equal inputs
/// and opposite inputs with explicit branches.
///
/// `U1 = X1 Z2^2`, `U2 = X2 Z1^2`, `S1 = Y1 Z2^3`, `S2 = Y2 Z1^3`,
/// `H = U2 - U1`, `R = S2 - S1`, `X3 = R^2 - H^3 - 2 U1 H^2`,
/// `Y3 = R (U1 H^2 - X3) - S1 H^3`, `Z3 = Z1 Z2 H`.
pub fn g1_add(p : G1, q : G1) -> G1 {
  if g1_is_zero(p) {
    return q
  }
  if g1_is_zero(q) {
    return p
  }
  // A point with `Z = 1` needs no scaling of the other point. The points
  // that `uncompress` returns have `Z = 1`.
  let p_affine = fp_eq(p.z, fp_one)
  let q_affine = fp_eq(q.z, fp_one)
  let (u1, s1) = if q_affine {
    (p.x, p.y)
  } else {
    let z2z2 = fp_sq(q.z)
    (fp_mul(p.x, z2z2), fp_mul(p.y, fp_mul(q.z, z2z2)))
  }
  let (u2, s2) = if p_affine {
    (q.x, q.y)
  } else {
    let z1z1 = fp_sq(p.z)
    (fp_mul(q.x, z1z1), fp_mul(q.y, fp_mul(p.z, z1z1)))
  }
  let h = fp_sub(u2, u1)
  let r = fp_sub(s2, s1)
  if fp_is_zero(h) {
    return if fp_is_zero(r) { g1_double(p) } else { g1_zero() }
  }
  let hh = fp_sq(h)
  let hhh = fp_mul(h, hh)
  let v = fp_mul(u1, hh)
  let x3 = fp_sub(fp_sub(fp_sq(r), hhh), fp_dbl(v))
  let y3 = fp_sub(fp_mul(r, fp_sub(v, x3)), fp_mul(s1, hhh))
  let z3 = if q_affine {
    fp_mul(p.z, h)
  } else if p_affine {
    fp_mul(q.z, h)
  } else {
    fp_mul(fp_mul(p.z, q.z), h)
  }
  { x: x3, y: y3, z: z3 }
}

///|
/// The inverse of a point.
pub fn g1_neg(p : G1) -> G1 {
  { x: p.x, y: fp_neg(p.y), z: p.z }
}

///|
/// `true` if the two values are the same point. The comparison does not
/// depend on the representation.
pub fn g1_equal(p : G1, q : G1) -> Bool {
  let pz = g1_is_zero(p)
  let qz = g1_is_zero(q)
  if pz || qz {
    return pz && qz
  }
  let z1z1 = fp_sq(p.z)
  let z2z2 = fp_sq(q.z)
  fp_eq(fp_mul(p.x, z2z2), fp_mul(q.x, z1z1)) &&
  fp_eq(fp_mul(p.y, fp_mul(q.z, z2z2)), fp_mul(q.y, fp_mul(p.z, z1z1)))
}

///|
/// The affine coordinates, or `None` for the point at infinity.
fn g1_to_affine(p : G1) -> (Fp, Fp)? {
  if g1_is_zero(p) {
    return None
  }
  let zi = fp_inv(p.z)
  let zi2 = fp_sq(zi)
  Some((fp_mul(p.x, zi2), fp_mul(p.y, fp_mul(zi, zi2))))
}
