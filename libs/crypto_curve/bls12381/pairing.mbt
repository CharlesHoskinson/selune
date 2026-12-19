///|
/// The result of a Miller loop, or a product of such results: a non-zero
/// element of `Fp12`. Two values are equivalent if `final_verify` accepts
/// them. The value is not the reduced pairing, and equal pairings can have
/// different values of this type.
struct MlResult {
  f : Fp12
}

///|
/// Multiply `f` by the line value `l0 + l1 v + l2 v w`.
///
/// In `Fp12 = Fp6[w]`, the line is `A + B w` with `A = (l0, l1, 0)` and
/// `B = (0, l2, 0)`. The product uses the Karatsuba form of `fp12_mul` with
/// sparse `Fp6` products.
fn fp12_mul_line(f : Fp12, l0 : Fp2, l1 : Fp2, l2 : Fp2) -> Fp12 {
  let va = fp6_mul_sparse01(f.c0, l0, l1)
  // f.c1 * (l2 v) = l2 * (xi c2, c0, c1)
  let vb : Fp6 = {
    c0: fp2_mul_xi(fp2_mul(f.c1.c2, l2)),
    c1: fp2_mul(f.c1.c0, l2),
    c2: fp2_mul(f.c1.c1, l2),
  }
  let s = fp6_mul_sparse01(fp6_add(f.c0, f.c1), l0, fp2_add(l1, l2))
  { c0: fp6_add(va, fp6_mul_v(vb)), c1: fp6_sub(fp6_sub(s, va), vb) }
}

///|
/// `a * (b0 + b1 v)`:
/// `c0 = a0 b0 + xi a2 b1`, `c1 = a0 b1 + a1 b0`, `c2 = a1 b1 + a2 b0`.
fn fp6_mul_sparse01(a : Fp6, b0 : Fp2, b1 : Fp2) -> Fp6 {
  let v0 = fp2_mul(a.c0, b0)
  let v1 = fp2_mul(a.c1, b1)
  let c0 = fp2_add(v0, fp2_mul_xi(fp2_mul(a.c2, b1)))
  let c1 = fp2_sub(
    fp2_sub(fp2_mul(fp2_add(a.c0, a.c1), fp2_add(b0, b1)), v0),
    v1,
  )
  let c2 = fp2_add(v1, fp2_mul(a.c2, b0))
  { c0, c1, c2 }
}

///|
/// The Miller loop of the optimal ate pairing for `p` in G1 and `q` in G2.
/// The result for a point at infinity is 1.
///
/// Derivation of the line values. The map `(x, y) -> (x / w^2, y / w^3)` sends
/// `E2` to `E` over `Fp12`. A line of slope `lambda` through the point
/// `T = (xT, yT)` of `E2` becomes a line of slope `lambda / w`. Its value at
/// `p = (xP, yP)`, multiplied by `w^3`, is
/// `(lambda xT - yT) - lambda xP v + yP v w`, because `w^2 = v`. The factor
/// `w^3` is in `Fp4`, and so is each denominator that the code clears; the
/// final exponentiation sends every element of a proper subfield to 1.
///
/// For the tangent at the Jacobian point `(X, Y, Z)`: `lambda = M / Z3` with
/// `M = 3 X^2` and `Z3 = 2 Y Z`. The line value times `Z3 Z^2` is
/// `(M X - 2 Y^2) - (M Z^2) xP v + (Z3 Z^2) yP v w`.
///
/// For the chord through `(X, Y, Z)` and the affine point `(xQ, yQ)`:
/// `lambda = R / Z3` with `R = yQ Z^3 - Y`, `H = xQ Z^2 - X` and `Z3 = Z H`.
/// The line value times `Z3` is `(R xQ - yQ Z3) - R xP v + Z3 yP v w`.
///
/// The loop runs over the bits of `|x|`. The parameter `x` is negative, so the
/// function conjugates the result; in the cyclotomic subgroup that is the
/// inverse. The points `T` and `q` are never equal or opposite inside the
/// loop, because `q` has prime order `r` and each multiple is below `|x| < r`.
pub fn miller_loop(p : G1, q : G2) -> MlResult {
  let (xp, yp) = match g1_to_affine(p) {
    Some(a) => a
    None => return { f: fp12_one }
  }
  let (xq, yq) = match g2_to_affine(q) {
    Some(a) => a
    None => return { f: fp12_one }
  }
  let xp_neg = fp_neg(xp)
  let mut tx = xq
  let mut ty = yq
  let mut tz = fp2_one
  let mut f = fp12_one
  for i = 62; i >= 0; i = i - 1 {
    // Doubling step.
    let zz = fp2_sq(tz)
    let yy = fp2_sq(ty)
    let xx = fp2_sq(tx)
    let m = fp2_add(fp2_dbl(xx), xx)
    let s = fp2_dbl(fp2_dbl(fp2_mul(tx, yy)))
    let x3 = fp2_sub(fp2_sq(m), fp2_dbl(s))
    let y3 = fp2_sub(
      fp2_mul(m, fp2_sub(s, x3)),
      fp2_dbl(fp2_dbl(fp2_dbl(fp2_sq(yy)))),
    )
    let z3 = fp2_dbl(fp2_mul(ty, tz))
    let l0 = fp2_sub(fp2_mul(m, tx), fp2_dbl(yy))
    let l1 = fp2_mul_fp(fp2_mul(m, zz), xp_neg)
    let l2 = fp2_mul_fp(fp2_mul(z3, zz), yp)
    f = fp12_mul_line(fp12_sq(f), l0, l1, l2)
    tx = x3
    ty = y3
    tz = z3
    if ((BLS_X_ABS >> i) & 1UL) == 1UL {
      // Addition step.
      let zz = fp2_sq(tz)
      let u2 = fp2_mul(xq, zz)
      let s2 = fp2_mul(yq, fp2_mul(tz, zz))
      let h = fp2_sub(u2, tx)
      let r = fp2_sub(s2, ty)
      let hh = fp2_sq(h)
      let hhh = fp2_mul(h, hh)
      let v = fp2_mul(tx, hh)
      let x3 = fp2_sub(fp2_sub(fp2_sq(r), hhh), fp2_dbl(v))
      let y3 = fp2_sub(fp2_mul(r, fp2_sub(v, x3)), fp2_mul(ty, hhh))
      let z3 = fp2_mul(tz, h)
      let l0 = fp2_sub(fp2_mul(r, xq), fp2_mul(yq, z3))
      let l1 = fp2_mul_fp(r, xp_neg)
      let l2 = fp2_mul_fp(z3, yp)
      f = fp12_mul_line(f, l0, l1, l2)
      tx = x3
      ty = y3
      tz = z3
    }
  }
  { f: fp12_conj(f) }
}

///|
/// The product of two Miller loop results. The final exponentiation of the
/// product is the product of the two reduced pairings.
pub fn ml_mul(a : MlResult, b : MlResult) -> MlResult {
  { f: fp12_mul(a.f, b.f) }
}

///|
/// `conj(a^|x|)`. For `a` in the cyclotomic subgroup this is `a^x`, because
/// `x` is negative and the conjugate is the inverse there.
fn fp12_cyc_exp_x(a : Fp12) -> Fp12 {
  let mut acc = a
  for i = 62; i >= 0; i = i - 1 {
    acc = fp12_cyc_sq(acc)
    if ((BLS_X_ABS >> i) & 1UL) == 1UL {
      acc = fp12_mul(acc, a)
    }
  }
  fp12_conj(acc)
}

///|
/// `(a + b s)^2` in `Fp4 = Fp2[s] / (s^2 - xi)`: `(a^2 + xi b^2, 2 a b)`.
fn fp4_sq(a : Fp2, b : Fp2) -> (Fp2, Fp2) {
  let t0 = fp2_sq(a)
  let t1 = fp2_sq(b)
  let c0 = fp2_add(fp2_mul_xi(t1), t0)
  let c1 = fp2_sub(fp2_sub(fp2_sq(fp2_add(a, b)), t0), t1)
  (c0, c1)
}

///|
/// Squaring of an element of the cyclotomic subgroup (Granger and Scott,
/// "Faster squaring in the cyclotomic subgroup of sixth degree extensions").
/// The result is wrong for an element outside the subgroup. `final_exp` calls
/// the function only after the easy part. A test compares it with `fp12_sq`.
fn fp12_cyc_sq(f : Fp12) -> Fp12 {
  let z0 = f.c0.c0
  let z4 = f.c0.c1
  let z3 = f.c0.c2
  let z2 = f.c1.c0
  let z1 = f.c1.c1
  let z5 = f.c1.c2
  let (a0, a1) = fp4_sq(z0, z1)
  let (b0, b1) = fp4_sq(z2, z3)
  let (c0, c1) = fp4_sq(z4, z5)
  // r = 3 t - 2 z for the first part of each pair, 3 t + 2 z for the second.
  let r0 = fp2_add(fp2_dbl(fp2_sub(a0, z0)), a0)
  let r1 = fp2_add(fp2_dbl(fp2_add(a1, z1)), a1)
  let r4 = fp2_add(fp2_dbl(fp2_sub(b0, z4)), b0)
  let r5 = fp2_add(fp2_dbl(fp2_add(b1, z5)), b1)
  let t = fp2_mul_xi(c1)
  let r2 = fp2_add(fp2_dbl(fp2_add(t, z2)), t)
  let r3 = fp2_add(fp2_dbl(fp2_sub(c0, z3)), c0)
  { c0: { c0: r0, c1: r4, c2: r3 }, c1: { c0: r2, c1: r1, c2: r5 } }
}

///|
/// `f^(3 (p^12 - 1) / r)`: the cube of the usual final exponentiation.
///
/// The cube is harmless for `final_verify`: the usual result has an order
/// that divides the prime `r`, and `r != 3`, so the cube is 1 if and only if
/// the usual result is 1.
///
/// Easy part: `m = f^((p^6 - 1)(p^2 + 1))`, which is in the cyclotomic
/// subgroup. Hard part: `m^(3 (p^4 - p^2 + 1) / r)`, with the identity
/// `3 (p^4 - p^2 + 1) / r = (x - 1)^2 (x + p)(x^2 + p^2 - 1) + 3`.
fn final_exp(f : Fp12) -> Fp12 {
  let t = fp12_mul(fp12_conj(f), fp12_inv(f))
  let m = fp12_mul(fp12_frob(fp12_frob(t)), t)
  // a = m^(x - 1), b = a^(x - 1)
  let a = fp12_mul(fp12_cyc_exp_x(m), fp12_conj(m))
  let b = fp12_mul(fp12_cyc_exp_x(a), fp12_conj(a))
  // c = b^(x + p)
  let c = fp12_mul(fp12_cyc_exp_x(b), fp12_frob(b))
  // d = c^(x^2 + p^2 - 1)
  let d = fp12_mul(
    fp12_mul(fp12_cyc_exp_x(fp12_cyc_exp_x(c)), fp12_frob(fp12_frob(c))),
    fp12_conj(c),
  )
  fp12_mul(d, fp12_mul(fp12_cyc_sq(m), m))
}

///|
/// `true` if the two values have the same final exponentiation, that is, if
/// they represent the same element of the target group.
///
/// The function computes one final exponentiation, of `a * conj(b)`, and
/// compares it with 1. This is equivalent: the final exponentiation `e` is a
/// homomorphism, `conj(b) = b^(p^6)`, and `e(b)` has an order that divides
/// `r`, which divides `p^6 + 1`. Thus `e(conj(b)) = e(b)^(p^6) = e(b)^-1`.
pub fn final_verify(a : MlResult, b : MlResult) -> Bool {
  fp12_is_one(final_exp(fp12_mul(a.f, fp12_conj(b.f))))
}
