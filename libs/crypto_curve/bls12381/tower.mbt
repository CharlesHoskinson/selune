///|
/// Element `c0 + c1 * u` of `Fp2 = Fp[u] / (u^2 + 1)`.
priv struct Fp2 {
  c0 : Fp
  c1 : Fp
}

///|
let fp2_zero : Fp2 = { c0: fp_zero, c1: fp_zero }

///|
let fp2_one : Fp2 = { c0: fp_one, c1: fp_zero }

///|
fn fp2_add(a : Fp2, b : Fp2) -> Fp2 {
  { c0: fp_add(a.c0, b.c0), c1: fp_add(a.c1, b.c1) }
}

///|
fn fp2_dbl(a : Fp2) -> Fp2 {
  { c0: fp_dbl(a.c0), c1: fp_dbl(a.c1) }
}

///|
fn fp2_sub(a : Fp2, b : Fp2) -> Fp2 {
  { c0: fp_sub(a.c0, b.c0), c1: fp_sub(a.c1, b.c1) }
}

///|
fn fp2_neg(a : Fp2) -> Fp2 {
  { c0: fp_neg(a.c0), c1: fp_neg(a.c1) }
}

///|
/// The image under the Frobenius map of `Fp2`: `c0 - c1 * u`.
fn fp2_conj(a : Fp2) -> Fp2 {
  { c0: a.c0, c1: fp_neg(a.c1) }
}

///|
fn fp2_is_zero(a : Fp2) -> Bool {
  fp_is_zero(a.c0) && fp_is_zero(a.c1)
}

///|
fn fp2_eq(a : Fp2, b : Fp2) -> Bool {
  fp_eq(a.c0, b.c0) && fp_eq(a.c1, b.c1)
}

///|
/// Karatsuba: `(a0 b0 - a1 b1) + ((a0 + a1)(b0 + b1) - a0 b0 - a1 b1) u`.
fn fp2_mul(a : Fp2, b : Fp2) -> Fp2 {
  let v0 = fp_mul(a.c0, b.c0)
  let v1 = fp_mul(a.c1, b.c1)
  let s = fp_mul(fp_add(a.c0, a.c1), fp_add(b.c0, b.c1))
  { c0: fp_sub(v0, v1), c1: fp_sub(fp_sub(s, v0), v1) }
}

///|
/// `(a0 + a1)(a0 - a1) + 2 a0 a1 u`.
fn fp2_sq(a : Fp2) -> Fp2 {
  let t = fp_mul(a.c0, a.c1)
  { c0: fp_mul(fp_add(a.c0, a.c1), fp_sub(a.c0, a.c1)), c1: fp_dbl(t) }
}

///|
fn fp2_mul_fp(a : Fp2, k : Fp) -> Fp2 {
  { c0: fp_mul(a.c0, k), c1: fp_mul(a.c1, k) }
}

///|
/// Multiply by `xi = 1 + u`, the non-residue that defines `Fp6`.
fn fp2_mul_xi(a : Fp2) -> Fp2 {
  { c0: fp_sub(a.c0, a.c1), c1: fp_add(a.c0, a.c1) }
}

///|
/// `a^-1`, or 0 for `a = 0`: `conj(a) / (a0^2 + a1^2)`.
fn fp2_inv(a : Fp2) -> Fp2 {
  let n = fp_inv(fp_add(fp_sq(a.c0), fp_sq(a.c1)))
  { c0: fp_mul(a.c0, n), c1: fp_neg(fp_mul(a.c1, n)) }
}

///|
/// `a^e` for an exponent given as plain limbs.
fn fp2_pow(a : Fp2, e : FixedArray[UInt]) -> Fp2 {
  let top = limbs_top_bit(e)
  if top < 0 {
    return fp2_one
  }
  let mut acc = a
  for i = top - 1; i >= 0; i = i - 1 {
    acc = fp2_sq(acc)
    if ((e[i / 32] >> (i % 32)) & 1U) == 1U {
      acc = fp2_mul(acc, a)
    }
  }
  acc
}

///|
let fp_inv_two : Fp = fp_inv(fp_from_uint(2U))

///|
/// A square root of `a`, or `None` if `a` is not a square.
///
/// For `a = a0 + a1 u` with `a1 != 0`, a root `x0 + x1 u` satisfies
/// `x0^2 = (a0 +- sqrt(a0^2 + a1^2)) / 2` and `x1 = a1 / (2 x0)`. The function
/// finds the sign with one exponentiation and accepts the candidate only
/// after it squares it.
fn fp2_sqrt(a : Fp2) -> Fp2? {
  if fp_is_zero(a.c1) {
    // sqrt(a0) is in Fp, or sqrt(a0) = sqrt(-a0) * u.
    return match fp_sqrt(a.c0) {
      Some(r) => Some({ c0: r, c1: fp_zero })
      None =>
        match fp_sqrt(fp_neg(a.c0)) {
          Some(r) => Some({ c0: fp_zero, c1: r })
          None => None
        }
    }
  }
  let norm = fp_add(fp_sq(a.c0), fp_sq(a.c1))
  let s = match fp_sqrt(norm) {
    Some(s) => s
    None => return None
  }
  // t = (a0 + s) / 2 is not 0, because a1 is not 0. With e = t^((p - 3) / 4)
  // and c = e t: c^2 is t or -t.
  // If c^2 = t: x0 = c, and x1 = a1 / (2 c) = a1 e / 2, because 1 / c = e.
  // If c^2 = -t: the other sign gives x0^2 = (a0 - s) / 2 = -a1^2 / (4 t)
  // = a1^2 / (4 c^2). Thus x0 = a1 / (2 c) = -a1 e / 2, because 1 / c = -e,
  // and x1 = a1 / (2 x0) = c.
  let t = fp_mul(fp_add(a.c0, s), fp_inv_two)
  let e = fp_pow(t, fp_exp_p34)
  let c = fp_mul(e, t)
  let h = fp_mul(fp_mul(a.c1, fp_inv_two), e)
  let (x0, x1) = if fp_eq(fp_sq(c), t) { (c, h) } else { (fp_neg(h), c) }
  let cand : Fp2 = { c0: x0, c1: x1 }
  if fp2_eq(fp2_sq(cand), a) {
    Some(cand)
  } else {
    None
  }
}

///|
/// `true` if `a` is above `-a` in the order that compares `c1` first and then
/// `c0`, as canonical integers. This is the sign of the Zcash encoding.
fn fp2_is_lex_largest(a : Fp2) -> Bool {
  if fp_is_zero(a.c1) {
    fp_is_lex_largest(a.c0)
  } else {
    fp_is_lex_largest(a.c1)
  }
}

///|
/// RFC 9380 `sgn0` for `m = 2`.
fn fp2_sgn0(a : Fp2) -> Bool {
  if fp_is_zero(a.c0) {
    fp_sgn0(a.c1)
  } else {
    fp_sgn0(a.c0)
  }
}

///|
/// Element `c0 + c1 * v + c2 * v^2` of `Fp6 = Fp2[v] / (v^3 - xi)`.
priv struct Fp6 {
  c0 : Fp2
  c1 : Fp2
  c2 : Fp2
}

///|
let fp6_zero : Fp6 = { c0: fp2_zero, c1: fp2_zero, c2: fp2_zero }

///|
let fp6_one : Fp6 = { c0: fp2_one, c1: fp2_zero, c2: fp2_zero }

///|
fn fp6_add(a : Fp6, b : Fp6) -> Fp6 {
  { c0: fp2_add(a.c0, b.c0), c1: fp2_add(a.c1, b.c1), c2: fp2_add(a.c2, b.c2) }
}

///|
fn fp6_sub(a : Fp6, b : Fp6) -> Fp6 {
  { c0: fp2_sub(a.c0, b.c0), c1: fp2_sub(a.c1, b.c1), c2: fp2_sub(a.c2, b.c2) }
}

///|
fn fp6_neg(a : Fp6) -> Fp6 {
  { c0: fp2_neg(a.c0), c1: fp2_neg(a.c1), c2: fp2_neg(a.c2) }
}

///|
fn fp6_eq(a : Fp6, b : Fp6) -> Bool {
  fp2_eq(a.c0, b.c0) && fp2_eq(a.c1, b.c1) && fp2_eq(a.c2, b.c2)
}

///|
/// Karatsuba with `v^3 = xi`:
/// `c0 = v0 + xi ((a1 + a2)(b1 + b2) - v1 - v2)`,
/// `c1 = (a0 + a1)(b0 + b1) - v0 - v1 + xi v2`,
/// `c2 = (a0 + a2)(b0 + b2) - v0 - v2 + v1`, where `vi = ai bi`.
fn fp6_mul(a : Fp6, b : Fp6) -> Fp6 {
  let v0 = fp2_mul(a.c0, b.c0)
  let v1 = fp2_mul(a.c1, b.c1)
  let v2 = fp2_mul(a.c2, b.c2)
  let t0 = fp2_sub(
    fp2_sub(fp2_mul(fp2_add(a.c1, a.c2), fp2_add(b.c1, b.c2)), v1),
    v2,
  )
  let t1 = fp2_sub(
    fp2_sub(fp2_mul(fp2_add(a.c0, a.c1), fp2_add(b.c0, b.c1)), v0),
    v1,
  )
  let t2 = fp2_sub(
    fp2_sub(fp2_mul(fp2_add(a.c0, a.c2), fp2_add(b.c0, b.c2)), v0),
    v2,
  )
  {
    c0: fp2_add(v0, fp2_mul_xi(t0)),
    c1: fp2_add(t1, fp2_mul_xi(v2)),
    c2: fp2_add(t2, v1),
  }
}

///|
fn fp6_sq(a : Fp6) -> Fp6 {
  fp6_mul(a, a)
}

///|
/// Multiply by `v`: `(c0, c1, c2) -> (xi c2, c0, c1)`.
fn fp6_mul_v(a : Fp6) -> Fp6 {
  { c0: fp2_mul_xi(a.c2), c1: a.c0, c2: a.c1 }
}

///|
/// `a^-1`, or 0 for `a = 0`.
fn fp6_inv(a : Fp6) -> Fp6 {
  let t0 = fp2_sub(fp2_sq(a.c0), fp2_mul_xi(fp2_mul(a.c1, a.c2)))
  let t1 = fp2_sub(fp2_mul_xi(fp2_sq(a.c2)), fp2_mul(a.c0, a.c1))
  let t2 = fp2_sub(fp2_sq(a.c1), fp2_mul(a.c0, a.c2))
  let d = fp2_add(
    fp2_mul(a.c0, t0),
    fp2_mul_xi(fp2_add(fp2_mul(a.c2, t1), fp2_mul(a.c1, t2))),
  )
  let di = fp2_inv(d)
  { c0: fp2_mul(t0, di), c1: fp2_mul(t1, di), c2: fp2_mul(t2, di) }
}

///|
/// Element `c0 + c1 * w` of `Fp12 = Fp6[w] / (w^2 - v)`.
priv struct Fp12 {
  c0 : Fp6
  c1 : Fp6
}

///|
let fp12_one : Fp12 = { c0: fp6_one, c1: fp6_zero }

///|
fn fp12_eq(a : Fp12, b : Fp12) -> Bool {
  fp6_eq(a.c0, b.c0) && fp6_eq(a.c1, b.c1)
}

///|
fn fp12_is_one(a : Fp12) -> Bool {
  fp12_eq(a, fp12_one)
}

///|
/// `(a0 b0 + v a1 b1) + ((a0 + a1)(b0 + b1) - a0 b0 - a1 b1) w`.
fn fp12_mul(a : Fp12, b : Fp12) -> Fp12 {
  let v0 = fp6_mul(a.c0, b.c0)
  let v1 = fp6_mul(a.c1, b.c1)
  let s = fp6_mul(fp6_add(a.c0, a.c1), fp6_add(b.c0, b.c1))
  { c0: fp6_add(v0, fp6_mul_v(v1)), c1: fp6_sub(fp6_sub(s, v0), v1) }
}

///|
/// `((a0 + a1)(a0 + v a1) - a0 a1 - v a0 a1) + 2 a0 a1 w`.
fn fp12_sq(a : Fp12) -> Fp12 {
  let t = fp6_mul(a.c0, a.c1)
  let s = fp6_mul(fp6_add(a.c0, a.c1), fp6_add(a.c0, fp6_mul_v(a.c1)))
  { c0: fp6_sub(fp6_sub(s, t), fp6_mul_v(t)), c1: fp6_add(t, t) }
}

///|
/// The image under the `p^6` power map: `c0 - c1 w`. For an element of the
/// cyclotomic subgroup this is the inverse.
fn fp12_conj(a : Fp12) -> Fp12 {
  { c0: a.c0, c1: fp6_neg(a.c1) }
}

///|
/// `a^-1`, or 0 for `a = 0`: `(a0 - a1 w) / (a0^2 - v a1^2)`.
fn fp12_inv(a : Fp12) -> Fp12 {
  let d = fp6_inv(fp6_sub(fp6_sq(a.c0), fp6_mul_v(fp6_sq(a.c1))))
  { c0: fp6_mul(a.c0, d), c1: fp6_neg(fp6_mul(a.c1, d)) }
}

///|
/// `gamma^k` for `k = 0..5`, where `gamma = xi^((p - 1) / 6)`.
///
/// Write an element of `Fp12` as `sum(a_k w^k)` with `a_k` in `Fp2` and
/// `w^6 = xi`. Then `(a_k w^k)^p = conj(a_k) * gamma^k * w^k`, because
/// `w^(k (p - 1)) = xi^(k (p - 1) / 6)`.
let fp12_frob_gamma : FixedArray[Fp2] = {
  let xi : Fp2 = { c0: fp_one, c1: fp_one }
  let e = limbs_div_small(limbs_sub_small(fp_p, 1U), 6U)
  let g = fp2_pow(xi, e)
  let t : FixedArray[Fp2] = FixedArray::make(6, fp2_one)
  for k = 1; k < 6; k = k + 1 {
    t[k] = fp2_mul(t[k - 1], g)
  }
  t
}

///|
/// The `p` power map. The coefficient of `w^k` is: `c0.c0` for `k = 0`,
/// `c1.c0` for 1, `c0.c1` for 2, `c1.c1` for 3, `c0.c2` for 4, `c1.c2` for 5.
fn fp12_frob(a : Fp12) -> Fp12 {
  let g = fp12_frob_gamma
  {
    c0: {
      c0: fp2_conj(a.c0.c0),
      c1: fp2_mul(fp2_conj(a.c0.c1), g[2]),
      c2: fp2_mul(fp2_conj(a.c0.c2), g[4]),
    },
    c1: {
      c0: fp2_mul(fp2_conj(a.c1.c0), g[1]),
      c1: fp2_mul(fp2_conj(a.c1.c1), g[3]),
      c2: fp2_mul(fp2_conj(a.c1.c2), g[5]),
    },
  }
}
