///|
/// A point of the group G2: the subgroup of prime order `r` of
/// `E2: y^2 = x^3 + 4 (1 + u)` over `Fp2`.
///
/// The representation is Jacobian: the affine point is `(x / z^2, y / z^3)`,
/// and `z = 0` is the point at infinity. A value of this type that a public
/// function returns is always in the subgroup. Internal code also uses the
/// type for points of `E2` that are outside the subgroup.
struct G2 {
  x : Fp2
  y : Fp2
  z : Fp2
}

///|
/// The point at infinity, which is the identity of G2.
pub fn g2_zero() -> G2 {
  { x: fp2_zero, y: fp2_one, z: fp2_zero }
}

///|
fn g2_is_zero(p : G2) -> Bool {
  fp2_is_zero(p.z)
}

///|
fn g2_from_affine(x : Fp2, y : Fp2) -> G2 {
  { x, y, z: fp2_one }
}

///|
/// Point doubling for a curve with `a = 0`:
/// `S = 4 X Y^2`, `M = 3 X^2`, `X3 = M^2 - 2 S`, `Y3 = M (S - X3) - 8 Y^4`,
/// `Z3 = 2 Y Z`. The formulas give `Z3 = 0` for the point at infinity and for
/// a point with `y = 0` (a point of order 2). Both results are correct.
fn g2_double(p : G2) -> G2 {
  let yy = fp2_sq(p.y)
  let s = fp2_dbl(fp2_dbl(fp2_mul(p.x, yy)))
  let xx = fp2_sq(p.x)
  let m = fp2_add(fp2_dbl(xx), xx)
  let x3 = fp2_sub(fp2_sq(m), fp2_dbl(s))
  let y4_8 = fp2_dbl(fp2_dbl(fp2_dbl(fp2_sq(yy))))
  let y3 = fp2_sub(fp2_mul(m, fp2_sub(s, x3)), y4_8)
  let z3 = fp2_dbl(fp2_mul(p.y, p.z))
  { x: x3, y: y3, z: z3 }
}

///|
/// Complete point addition. It handles the point at infinity, equal inputs
/// and opposite inputs with explicit branches.
///
/// `U1 = X1 Z2^2`, `U2 = X2 Z1^2`, `S1 = Y1 Z2^3`, `S2 = Y2 Z1^3`,
/// `H = U2 - U1`, `R = S2 - S1`, `X3 = R^2 - H^3 - 2 U1 H^2`,
/// `Y3 = R (U1 H^2 - X3) - S1 H^3`, `Z3 = Z1 Z2 H`.
pub fn g2_add(p : G2, q : G2) -> G2 {
  if g2_is_zero(p) {
    return q
  }
  if g2_is_zero(q) {
    return p
  }
  // A point with `Z = 1` needs no scaling of the other point. The points
  // that `uncompress` returns have `Z = 1`.
  let p_affine = fp2_eq(p.z, fp2_one)
  let q_affine = fp2_eq(q.z, fp2_one)
  let (u1, s1) = if q_affine {
    (p.x, p.y)
  } else {
    let z2z2 = fp2_sq(q.z)
    (fp2_mul(p.x, z2z2), fp2_mul(p.y, fp2_mul(q.z, z2z2)))
  }
  let (u2, s2) = if p_affine {
    (q.x, q.y)
  } else {
    let z1z1 = fp2_sq(p.z)
    (fp2_mul(q.x, z1z1), fp2_mul(q.y, fp2_mul(p.z, z1z1)))
  }
  let h = fp2_sub(u2, u1)
  let r = fp2_sub(s2, s1)
  if fp2_is_zero(h) {
    return if fp2_is_zero(r) { g2_double(p) } else { g2_zero() }
  }
  let hh = fp2_sq(h)
  let hhh = fp2_mul(h, hh)
  let v = fp2_mul(u1, hh)
  let x3 = fp2_sub(fp2_sub(fp2_sq(r), hhh), fp2_dbl(v))
  let y3 = fp2_sub(fp2_mul(r, fp2_sub(v, x3)), fp2_mul(s1, hhh))
  let z3 = if q_affine {
    fp2_mul(p.z, h)
  } else if p_affine {
    fp2_mul(q.z, h)
  } else {
    fp2_mul(fp2_mul(p.z, q.z), h)
  }
  { x: x3, y: y3, z: z3 }
}

///|
/// The inverse of a point.
pub fn g2_neg(p : G2) -> G2 {
  { x: p.x, y: fp2_neg(p.y), z: p.z }
}

///|
/// `true` if the two values are the same point. The comparison does not
/// depend on the representation.
pub fn g2_equal(p : G2, q : G2) -> Bool {
  let pz = g2_is_zero(p)
  let qz = g2_is_zero(q)
  if pz || qz {
    return pz && qz
  }
  let z1z1 = fp2_sq(p.z)
  let z2z2 = fp2_sq(q.z)
  fp2_eq(fp2_mul(p.x, z2z2), fp2_mul(q.x, z1z1)) &&
  fp2_eq(fp2_mul(p.y, fp2_mul(q.z, z2z2)), fp2_mul(q.y, fp2_mul(p.z, z1z1)))
}

///|
/// The affine coordinates, or `None` for the point at infinity.
fn g2_to_affine(p : G2) -> (Fp2, Fp2)? {
  if g2_is_zero(p) {
    return None
  }
  let zi = fp2_inv(p.z)
  let zi2 = fp2_sq(zi)
  Some((fp2_mul(p.x, zi2), fp2_mul(p.y, fp2_mul(zi, zi2))))
}
