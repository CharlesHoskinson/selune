///|
/// `-B' / A'`, used by `g1_sswu`.
let g1_sswu_c1 : Fp = fp_mul(fp_neg(g1_sswu_b), fp_inv(g1_sswu_a))

///|
/// `B' / (Z A')`, used by `g1_sswu` for the exceptional case.
let g1_sswu_c2 : Fp = fp_mul(g1_sswu_b, fp_inv(fp_mul(g1_sswu_z, g1_sswu_a)))

///|
/// `sqrt(-Z^3)`. `Z` and `-1` are not squares, so `-Z^3` is a square.
let g1_sswu_sqrt_neg_z3 : Fp = match
  fp_sqrt(fp_neg(fp_mul(fp_sq(g1_sswu_z), g1_sswu_z))) {
  Some(r) => r
  None => abort("bls12_381 G1: -Z^3 is not a square")
}

///|
/// `x^3 + A' x + B'`.
fn g1_sswu_g(x : Fp) -> Fp {
  fp_add(fp_mul(fp_add(fp_sq(x), g1_sswu_a), x), g1_sswu_b)
}

///|
/// RFC 9380 section 6.6.2, the simplified SWU map to the isogenous curve:
/// 1. `tv1 = inv0(Z^2 u^4 + Z u^2)`
/// 2. `x1 = (-B / A) (1 + tv1)`; if `tv1 = 0` then `x1 = B / (Z A)`
/// 3. `x2 = Z u^2 x1`
/// 4. `x` is `x1` if `g(x1)` is a square, and `x2` if not; `y = sqrt(g(x))`
/// 5. the sign of `y` is made equal to the sign of `u`
fn g1_sswu(u : Fp) -> (Fp, Fp) {
  let zu2 = fp_mul(g1_sswu_z, fp_sq(u))
  let tv1 = fp_inv(fp_add(fp_sq(zu2), zu2))
  let x1 = if fp_is_zero(tv1) {
    g1_sswu_c2
  } else {
    fp_mul(g1_sswu_c1, fp_add(fp_one, tv1))
  }
  // c = g(x1)^((p + 1) / 4). c^2 is g(x1) or -g(x1).
  let gx1 = g1_sswu_g(x1)
  let c = fp_pow(gx1, fp_exp_sqrt)
  let (x, y0) = if fp_eq(fp_sq(c), gx1) {
    (x1, c)
  } else {
    // g(x2) = Z^3 u^6 g(x1) = (u^3 c)^2 (-Z^3) if x2 = Z u^2 x1 came from the
    // regular x1. The function checks the candidate and, for the exceptional
    // x1, computes the root directly.
    let x2 = fp_mul(zu2, x1)
    let gx2 = g1_sswu_g(x2)
    let cand = fp_mul(fp_mul(fp_mul(fp_sq(u), u), c), g1_sswu_sqrt_neg_z3)
    if fp_eq(fp_sq(cand), gx2) {
      (x2, cand)
    } else {
      match fp_sqrt(gx2) {
        Some(y) => (x2, y)
        // One of g(x1), g(x2) is a square, because Z is not a square.
        None => abort("bls12_381 G1: simplified SWU found no square")
      }
    }
  }
  let y = if fp_sgn0(u) == fp_sgn0(y0) { y0 } else { fp_neg(y0) }
  (x, y)
}

///|
/// The value at `x` of the polynomial with the coefficients `k`, lowest power
/// first. With `monic`, the polynomial has one more term, `x^n`.
fn g1_iso_poly(k : FixedArray[Fp], x : Fp, monic : Bool) -> Fp {
  let n = k.length()
  let mut acc = if monic { fp_one } else { fp_zero }
  for i = n - 1; i >= 0; i = i - 1 {
    acc = fp_add(fp_mul(acc, x), k[i])
  }
  acc
}

///|
/// The isogeny from the SSWU curve to the target curve (RFC 9380, appendix
/// E): `x = xnum / xden`, `y = y' ynum / yden`. The result is Jacobian with
/// `Z = xden yden`, so the function does no inversion. A zero denominator
/// gives the point at infinity, as the RFC requires.
fn g1_iso_map(x : Fp, y : Fp) -> G1 {
  let xnum = g1_iso_poly(g1_iso_xnum, x, false)
  let xden = g1_iso_poly(g1_iso_xden, x, true)
  let ynum = g1_iso_poly(g1_iso_ynum, x, false)
  let yden = g1_iso_poly(g1_iso_yden, x, true)
  let z = fp_mul(xden, yden)
  if fp_is_zero(z) {
    return g1_zero()
  }
  // X = (xnum / xden) Z^2 = xnum xden yden^2
  // Y = (y ynum / yden) Z^3 = y ynum xden^3 yden^2
  let yden2 = fp_sq(yden)
  let xden_yden2 = fp_mul(xden, yden2)
  {
    x: fp_mul(xnum, xden_yden2),
    y: fp_mul(fp_mul(y, ynum), fp_mul(fp_sq(xden), xden_yden2)),
    z,
  }
}

///|
/// RFC 9380 `map_to_curve` for this suite. The result is on the curve; it is
/// in general not in G1.
fn g1_map_to_curve(u : Fp) -> G1 {
  let (x, y) = g1_sswu(u)
  g1_iso_map(x, y)
}

///|
/// RFC 9380 `hash_to_curve` for the suite of this group
/// (`BLS12381G1_XMD:SHA-256_SSWU_RO_`), with the domain separation tag
/// `dst`. The result is in G1.
///
/// The function refuses a `dst` of more than 255 bytes. It does not apply the
/// RFC rule that replaces a long tag by its hash.
pub fn g1_hash_to_group(msg : Bytes, dst : Bytes) -> Result[G1, String] {
  if dst.length() > 255 {
    return Err(
      "bls12_381 G1: domain separation tag is longer than 255 bytes",
    )
  }
  let (u0, u1) = g1_hash_to_field(msg, dst)
  let q = g1_add(g1_map_to_curve(u0), g1_map_to_curve(u1))
  Ok(g1_clear_cofactor(q))
}
