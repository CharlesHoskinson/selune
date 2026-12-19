///|
/// `-B' / A'`, used by `g2_sswu`.
let g2_sswu_c1 : Fp2 = fp2_mul(fp2_neg(g2_sswu_b), fp2_inv(g2_sswu_a))

///|
/// `B' / (Z A')`, used by `g2_sswu` for the exceptional case.
let g2_sswu_c2 : Fp2 = fp2_mul(g2_sswu_b, fp2_inv(fp2_mul(g2_sswu_z, g2_sswu_a)))

///|
/// `x^3 + A' x + B'`.
fn g2_sswu_g(x : Fp2) -> Fp2 {
  fp2_add(fp2_mul(fp2_add(fp2_sq(x), g2_sswu_a), x), g2_sswu_b)
}

///|
/// RFC 9380 section 6.6.2, the simplified SWU map to the isogenous curve:
/// 1. `tv1 = inv0(Z^2 u^4 + Z u^2)`
/// 2. `x1 = (-B / A) (1 + tv1)`; if `tv1 = 0` then `x1 = B / (Z A)`
/// 3. `x2 = Z u^2 x1`
/// 4. `x` is `x1` if `g(x1)` is a square, and `x2` if not; `y = sqrt(g(x))`
/// 5. the sign of `y` is made equal to the sign of `u`
fn g2_sswu(u : Fp2) -> (Fp2, Fp2) {
  let zu2 = fp2_mul(g2_sswu_z, fp2_sq(u))
  let tv1 = fp2_inv(fp2_add(fp2_sq(zu2), zu2))
  let x1 = if fp2_is_zero(tv1) {
    g2_sswu_c2
  } else {
    fp2_mul(g2_sswu_c1, fp2_add(fp2_one, tv1))
  }
  let (x, y0) = match fp2_sqrt(g2_sswu_g(x1)) {
    Some(y) => (x1, y)
    None => {
      let x2 = fp2_mul(zu2, x1)
      match fp2_sqrt(g2_sswu_g(x2)) {
        Some(y) => (x2, y)
        // One of g(x1), g(x2) is a square, because Z is not a square.
        None => abort("bls12_381 G2: simplified SWU found no square")
      }
    }
  }
  let y = if fp2_sgn0(u) == fp2_sgn0(y0) { y0 } else { fp2_neg(y0) }
  (x, y)
}

///|
/// The value at `x` of the polynomial with the coefficients `k`, lowest power
/// first. With `monic`, the polynomial has one more term, `x^n`.
fn g2_iso_poly(k : FixedArray[Fp2], x : Fp2, monic : Bool) -> Fp2 {
  let n = k.length()
  let mut acc = if monic { fp2_one } else { fp2_zero }
  for i = n - 1; i >= 0; i = i - 1 {
    acc = fp2_add(fp2_mul(acc, x), k[i])
  }
  acc
}

///|
/// The isogeny from the SSWU curve to the target curve (RFC 9380, appendix
/// E): `x = xnum / xden`, `y = y' ynum / yden`. The result is Jacobian with
/// `Z = xden yden`, so the function does no inversion. A zero denominator
/// gives the point at infinity, as the RFC requires.
fn g2_iso_map(x : Fp2, y : Fp2) -> G2 {
  let xnum = g2_iso_poly(g2_iso_xnum, x, false)
  let xden = g2_iso_poly(g2_iso_xden, x, true)
  let ynum = g2_iso_poly(g2_iso_ynum, x, false)
  let yden = g2_iso_poly(g2_iso_yden, x, true)
  let z = fp2_mul(xden, yden)
  if fp2_is_zero(z) {
    return g2_zero()
  }
  // X = (xnum / xden) Z^2 = xnum xden yden^2
  // Y = (y ynum / yden) Z^3 = y ynum xden^3 yden^2
  let yden2 = fp2_sq(yden)
  let xden_yden2 = fp2_mul(xden, yden2)
  {
    x: fp2_mul(xnum, xden_yden2),
    y: fp2_mul(fp2_mul(y, ynum), fp2_mul(fp2_sq(xden), xden_yden2)),
    z,
  }
}

///|
/// RFC 9380 `map_to_curve` for this suite. The result is on the curve; it is
/// in general not in G2.
fn g2_map_to_curve(u : Fp2) -> G2 {
  let (x, y) = g2_sswu(u)
  g2_iso_map(x, y)
}

///|
/// RFC 9380 `hash_to_curve` for the suite of this group
/// (`BLS12381G2_XMD:SHA-256_SSWU_RO_`), with the domain separation tag
/// `dst`. The result is in G2.
///
/// The function refuses a `dst` of more than 255 bytes. It does not apply the
/// RFC rule that replaces a long tag by its hash.
pub fn g2_hash_to_group(msg : Bytes, dst : Bytes) -> Result[G2, String] {
  if dst.length() > 255 {
    return Err(
      "bls12_381 G2: domain separation tag is longer than 255 bytes",
    )
  }
  let (u0, u1) = g2_hash_to_field(msg, dst)
  let q = g2_add(g2_map_to_curve(u0), g2_map_to_curve(u1))
  Ok(g2_clear_cofactor(q))
}
