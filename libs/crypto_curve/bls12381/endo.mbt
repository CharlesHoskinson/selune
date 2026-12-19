///|
/// Endomorphisms of the two curves, and the algorithms that use them: the
/// subgroup checks, scalar multiplication and multi-scalar multiplication.
///
/// G1. `phi(x, y) = (beta x, y)` with `beta^3 = 1`, `beta != 1`. On G1 it is
/// the multiplication by `-x^2`, where `x` is the curve parameter. A test
/// compares it with the plain multiplication. Write `z = |x|`.
///
/// G2. `psi` is the Frobenius map moved to E2 (see `g2_psi`). On G2 it is the
/// multiplication by `p`, and `p = x = -z` modulo the group order `r`.
let g1_beta : Fp = fp_from_hex(
  "5f19672fdf76ce51ba69c6076a0f77eaddb3a93be6f89688de17d813620a00022e01fffffffefffe",
)

///|
/// `phi(p)`. In Jacobian coordinates it is `(beta X, Y, Z)`.
fn g1_endo(p : G1) -> G1 {
  { x: fp_mul(p.x, g1_beta), y: p.y, z: p.z }
}

///|
/// `[z] p` for `z = |x|`. Correct for every point of the curve.
fn g1_mul_z(p : G1) -> G1 {
  let mut acc = p
  for i = 62; i >= 0; i = i - 1 {
    acc = g1_double(acc)
    if ((BLS_X_ABS >> i) & 1UL) == 1UL {
      acc = g1_add(acc, p)
    }
  }
  acc
}

///|
/// `true` if `p`, a point of the curve, is in G1.
///
/// The function tests `phi(p) = [-z^2] p`. The test is exact. `phi` satisfies
/// `phi^2 + phi + 1 = 0` on the curve, so `phi(p) = [-z^2] p` gives
/// `[z^4 - z^2 + 1] p = 0`, and `z^4 - z^2 + 1 = r`. In the other direction,
/// `phi` is the multiplication by `-z^2` on G1.
fn g1_in_subgroup(p : G1) -> Bool {
  g1_is_zero(p) || g1_equal(g1_endo(p), g1_neg(g1_mul_z(g1_mul_z(p))))
}

///|
/// `[z] p` for `z = |x|`. Correct for every point of the curve.
fn g2_mul_z(p : G2) -> G2 {
  let mut acc = p
  for i = 62; i >= 0; i = i - 1 {
    acc = g2_double(acc)
    if ((BLS_X_ABS >> i) & 1UL) == 1UL {
      acc = g2_add(acc, p)
    }
  }
  acc
}

///|
/// `true` if `p`, a point of the curve E2, is in G2.
///
/// The function tests `psi(p) = [x] p` (Scott, "A note on group membership
/// tests for G1, G2 and GT on BLS pairing-friendly curves", section 4).
///
/// Each point of G2 passes, because `psi` is the multiplication by `x` on G2.
/// A point that passes is in G2:
/// 1. `psi` satisfies `psi^2 - t psi + p = 0` on E2, with `t = x + 1`.
/// 2. With `psi(p) = [x] p` this gives `[x^2 - (x + 1) x + p] p = [p - x] p = 0`.
/// 3. `p - x = h1 r`, where `h1 = (x - 1)^2 / 3` is the cofactor of G1.
/// 4. The order of `p` also divides the order `h2 r` of E2.
/// 5. `gcd(h1, h2) = 1`, so the order of `p` divides `r`.
/// A test checks the integer facts of steps 3 to 5. Another test compares the
/// function with the multiplication by `r` on points inside and outside G2.
fn g2_in_subgroup(p : G2) -> Bool {
  g2_is_zero(p) || g2_equal(g2_psi(p), g2_neg(g2_mul_z(p)))
}

///|
/// Width of the signed windows of the scalar multiplications. A window
/// digit is 0 or an odd integer between `-(2^(W - 1) - 1)` and `2^(W - 1) - 1`.
const WNAF_W : Int = 4

///|
/// Number of entries of a table of odd multiples: `2^(W - 2)`.
const WNAF_TABLE : Int = 4

///|
/// Number of digits of the form of an integer below `2^128`.
const WNAF_LEN : Int = 130

///|
/// The signed-window form of the integer `hi * 2^64 + lo`: digit `i` has the
/// weight `2^i`, and of each `WNAF_W` consecutive digits at most one is not 0.
/// The integer must be below `2^128 - 2^WNAF_W`.
fn wnaf(lo : UInt64, hi : UInt64) -> FixedArray[Int] {
  let out : FixedArray[Int] = FixedArray::make(WNAF_LEN, 0)
  let mask = (1UL << WNAF_W) - 1UL
  let half = 1UL << (WNAF_W - 1)
  let mut lo = lo
  let mut hi = hi
  let mut i = 0
  while lo != 0UL || hi != 0UL {
    if (lo & 1UL) == 1UL {
      let d = lo & mask
      if d >= half {
        // The digit is `d - 2^W`, which is negative. Add its absolute value.
        let add = mask + 1UL - d
        out[i] = -add.to_int()
        let s = lo + add
        if s < lo {
          hi = hi + 1UL
        }
        lo = s
      } else {
        out[i] = d.to_int()
        lo = lo - d
      }
    }
    lo = (lo >> 1) | (hi << 63)
    hi = hi >> 1
    i = i + 1
  }
  out
}

///|
fn u64_from_be(b : Bytes, off : Int) -> UInt64 {
  let mut v = 0UL
  for i = 0; i < 8; i = i + 1 {
    v = (v << 8) | b[off + i].to_uint64()
  }
  v
}

///|
let scalar_z : @bigint.BigInt = @bigint.BigInt::from_octets(bls_x_abs_be)

///|
let scalar_z2 : @bigint.BigInt = scalar_z * scalar_z

///|
/// `k mod r` in `[0, r)`.
fn scalar_reduce(k : @bigint.BigInt) -> @bigint.BigInt {
  let m = k % scalar_r
  if m < @bigint.BigInt::from_int(0) {
    m + scalar_r
  } else {
    m
  }
}

///|
/// `(d0, d1)` with `k mod r = d0 + d1 z^2` and `0 <= d0 < z^2`. Each
/// integer is a pair `(low 64 bits, high 64 bits)`. `d1` is below
/// `r / z^2 < z^2 < 2^128 - 16`.
fn scalar_split2(k : @bigint.BigInt) -> FixedArray[(UInt64, UInt64)] {
  let m = scalar_reduce(k)
  let b0 = (m % scalar_z2).to_octets(length=16)
  let b1 = (m / scalar_z2).to_octets(length=16)
  [
    (u64_from_be(b0, 8), u64_from_be(b0, 0)),
    (u64_from_be(b1, 8), u64_from_be(b1, 0)),
  ]
}

///|
/// The 4 digits of `k mod r` in base `z`, least significant digit first, in
/// the same form as the results of `scalar_split2`. `r < z^4`, so 4 digits
/// are sufficient.
fn scalar_split4(k : @bigint.BigInt) -> FixedArray[(UInt64, UInt64)] {
  let out : FixedArray[(UInt64, UInt64)] = FixedArray::make(4, (0UL, 0UL))
  let mut m = scalar_reduce(k)
  for i = 0; i < 4; i = i + 1 {
    let b = (m % scalar_z).to_octets(length=8)
    out[i] = (u64_from_be(b, 0), 0UL)
    m = m / scalar_z
  }
  out
}

///|
/// The digits of the integer `hi * 2^64 + lo` in base `2^c`, least
/// significant digit first, with each digit between `-2^(c - 1)` and
/// `2^(c - 1)`. `n * c` must be above the bit length of the integer.
fn signed_digits(lo : UInt64, hi : UInt64, c : Int, n : Int) -> FixedArray[Int] {
  let out : FixedArray[Int] = FixedArray::make(n, 0)
  let mask = (1UL << c) - 1UL
  let half = 1 << (c - 1)
  let mut carry = 0
  for w = 0; w < n; w = w + 1 {
    let pos = w * c
    let raw = if pos >= 128 {
      0UL
    } else if pos >= 64 {
      hi >> (pos - 64)
    } else if pos == 0 {
      lo
    } else {
      (lo >> pos) | (hi << (64 - pos))
    }
    let v = (raw & mask).to_int() + carry
    if v > half {
      out[w] = v - (1 << c)
      carry = 1
    } else {
      out[w] = v
      carry = 0
    }
  }
  out
}

///|
/// The window width for the bucket method with `n` terms of `bits` bits:
/// the width with the lowest estimate of the number of additions.
fn bucket_window(n : Int, bits : Int) -> Int {
  let mut best = 2
  let mut best_cost = -1
  for c = 2; c <= 14; c = c + 1 {
    let cost = ((bits + c) / c) * (n + 3 * (1 << (c - 1)))
    if best_cost < 0 || cost < best_cost {
      best = c
      best_cost = cost
    }
  }
  best
}

///|
/// The smallest number of terms for which the multi-scalar multiplications
/// use the bucket method.
const MSM_BUCKET_MIN : Int = 32

///|
/// Index of the highest digit that is not 0, or -1.
fn wnaf_top(d : FixedArray[Int]) -> Int {
  for i = d.length() - 1; i >= 0; i = i - 1 {
    if d[i] != 0 {
      return i
    }
  }
  -1
}

///|
/// `p, 3p, 5p, ...`: `WNAF_TABLE` odd multiples.
fn g1_odd_table(p : G1) -> FixedArray[G1] {
  let t : FixedArray[G1] = FixedArray::make(WNAF_TABLE, p)
  let p2 = g1_double(p)
  for i = 1; i < WNAF_TABLE; i = i + 1 {
    t[i] = g1_add(t[i - 1], p2)
  }
  t
}

///|
/// `sum([digits[i]] tables[i][0])`, where `tables[i]` holds the odd multiples
/// of a point and `digits[i]` is a signed-window form. All sums share one
/// sequence of doublings (the method of Straus).
fn g1_straus(
  tables : Array[FixedArray[G1]],
  digits : Array[FixedArray[Int]],
) -> G1 {
  let n = tables.length()
  let mut top = -1
  for i = 0; i < n; i = i + 1 {
    let t = wnaf_top(digits[i])
    if t > top {
      top = t
    }
  }
  let mut acc = g1_zero()
  for j = top; j >= 0; j = j - 1 {
    acc = g1_double(acc)
    for i = 0; i < n; i = i + 1 {
      let d = digits[i][j]
      if d > 0 {
        acc = g1_add(acc, tables[i][d >> 1])
      } else if d < 0 {
        acc = g1_add(acc, g1_neg(tables[i][(-d) >> 1]))
      }
    }
  }
  acc
}

///|
/// Give each point `Z = 1`, in place, with one field inversion for all
/// points (the method of Montgomery). No point can be the point at infinity.
fn g1_batch_normalize(pts : Array[G1]) -> Unit {
  let n = pts.length()
  if n == 0 {
    return
  }
  // prefix[i] = Z_0 * ... * Z_i
  let prefix : Array[Fp] = []
  let mut acc = fp_one
  for i = 0; i < n; i = i + 1 {
    acc = fp_mul(acc, pts[i].z)
    prefix.push(acc)
  }
  let mut inv = fp_inv(acc)
  for i = n - 1; i >= 0; i = i - 1 {
    let p = pts[i]
    let zi = if i == 0 { inv } else { fp_mul(inv, prefix[i - 1]) }
    inv = fp_mul(inv, p.z)
    let zi2 = fp_sq(zi)
    pts[i] = g1_from_affine(fp_mul(p.x, zi2), fp_mul(p.y, fp_mul(zi, zi2)))
  }
}

///|
/// `sum([scalars[i]] points[i])` for `i` below `n`, with the method of
/// Straus. The points must be in G1.
///
/// `[k] p = [d0] p + [d1] ([z^2] p)` for the result `(d0, d1)` of
/// `scalar_split2`, and `[z^2] p = -phi(p)`.
/// The function builds the table of odd multiples of each point and gives
/// each entry `Z = 1`, because an addition of such a point costs less.
fn g1_msm_straus(
  scalars : Array[@bigint.BigInt],
  points : Array[G1],
  n : Int,
) -> G1 {
  let index : Array[Int] = []
  let flat : Array[G1] = []
  for i = 0; i < n; i = i + 1 {
    if !g1_is_zero(points[i]) {
      index.push(i)
      // An odd multiple below 8 of a point of order `r` is not the point
      // at infinity.
      let t = g1_odd_table(points[i])
      for j = 0; j < WNAF_TABLE; j = j + 1 {
        flat.push(t[j])
      }
    }
  }
  g1_batch_normalize(flat)
  let tables : Array[FixedArray[G1]] = []
  let digits : Array[FixedArray[Int]] = []
  for m = 0; m < index.length(); m = m + 1 {
    let i = index[m]
    let t0 : FixedArray[G1] = FixedArray::make(WNAF_TABLE, flat[0])
    for j = 0; j < WNAF_TABLE; j = j + 1 {
      t0[j] = flat[WNAF_TABLE * m + j]
    }
    let d = scalar_split2(scalars[i])
    tables.push(t0)
    digits.push(wnaf(d[0].0, d[0].1))
    // The table of `-phi(p)` is the image of the table of `p`.
    let t1 : FixedArray[G1] = FixedArray::make(WNAF_TABLE, t0[0])
    for j = 0; j < WNAF_TABLE; j = j + 1 {
      let e = t0[j]
      t1[j] = { x: fp_mul(e.x, g1_beta), y: fp_neg(e.y), z: e.z }
    }
    tables.push(t1)
    digits.push(wnaf(d[1].0, d[1].1))
  }
  g1_straus(tables, digits)
}

///|
/// `[k] p` for any integer `k`. The function reduces `k` modulo the group
/// order `r`, so a negative `k` gives `[k mod r] p`.
pub fn g1_scalar_mul(k : @bigint.BigInt, p : G1) -> G1 {
  g1_msm_straus([k], [p], 1)
}

///|
/// `p` with `Z = 1`. `p` must not be the point at infinity.
fn g1_normalize(p : G1) -> G1 {
  if fp_eq(p.z, fp_one) {
    return p
  }
  match g1_to_affine(p) {
    Some((x, y)) => g1_from_affine(x, y)
    None => p
  }
}

///|
/// The bucket method (Pippenger) for `sum([scalars[i]] points[i])`, for
/// `i` below `n`. The points must be in G1.
///
/// Each term becomes 2 terms with scalars below `2^128`, as in
/// `g1_msm_straus`. The function reads the scalars in signed windows of
/// `c` bits, most significant window first. For one window it adds each
/// point to the bucket of its digit, and `sum(d * bucket[d])` is then
/// `sum of the running sums` of the buckets from the highest one down.
fn g1_msm_buckets(
  scalars : Array[@bigint.BigInt],
  points : Array[G1],
  n : Int,
) -> G1 {
  let terms : Array[G1] = []
  let parts : Array[(UInt64, UInt64)] = []
  for i = 0; i < n; i = i + 1 {
    if g1_is_zero(points[i]) {
      continue
    }
    let p = g1_normalize(points[i])
    let q : G1 = { x: fp_mul(p.x, g1_beta), y: fp_neg(p.y), z: p.z }
    let d = scalar_split2(scalars[i])
    terms.push(p)
    parts.push(d[0])
    terms.push(q)
    parts.push(d[1])
  }
  let m = terms.length()
  let c = bucket_window(m, 128)
  let windows = (128 + c) / c
  let digits : Array[FixedArray[Int]] = []
  for i = 0; i < m; i = i + 1 {
    digits.push(signed_digits(parts[i].0, parts[i].1, c, windows))
  }
  let half = 1 << (c - 1)
  let buckets : FixedArray[G1] = FixedArray::make(half + 1, g1_zero())
  let mut acc = g1_zero()
  for w = windows - 1; w >= 0; w = w - 1 {
    for j = 0; j < c; j = j + 1 {
      acc = g1_double(acc)
    }
    for b = 1; b <= half; b = b + 1 {
      buckets[b] = g1_zero()
    }
    for i = 0; i < m; i = i + 1 {
      let d = digits[i][w]
      if d > 0 {
        buckets[d] = g1_add(buckets[d], terms[i])
      } else if d < 0 {
        buckets[-d] = g1_add(buckets[-d], g1_neg(terms[i]))
      }
    }
    let mut running = g1_zero()
    let mut total = g1_zero()
    for b = half; b >= 1; b = b - 1 {
      running = g1_add(running, buckets[b])
      total = g1_add(total, running)
    }
    acc = g1_add(acc, total)
  }
  acc
}

///|
/// `sum([scalars[i]] points[i])` for `i` below the shorter of the two
/// lengths. Extra scalars or extra points are ignored. The result for no
/// pairs is the point at infinity. Each scalar can be any integer.
pub fn g1_multi_scalar_mul(
  scalars : Array[@bigint.BigInt],
  points : Array[G1],
) -> G1 {
  let n = if scalars.length() < points.length() {
    scalars.length()
  } else {
    points.length()
  }
  if n >= MSM_BUCKET_MIN {
    return g1_msm_buckets(scalars, points, n)
  }
  g1_msm_straus(scalars, points, n)
}

///|
/// `p, 3p, 5p, ...`: `WNAF_TABLE` odd multiples.
fn g2_odd_table(p : G2) -> FixedArray[G2] {
  let t : FixedArray[G2] = FixedArray::make(WNAF_TABLE, p)
  let p2 = g2_double(p)
  for i = 1; i < WNAF_TABLE; i = i + 1 {
    t[i] = g2_add(t[i - 1], p2)
  }
  t
}

///|
/// The same function as `g1_straus`, for G2.
fn g2_straus(
  tables : Array[FixedArray[G2]],
  digits : Array[FixedArray[Int]],
) -> G2 {
  let n = tables.length()
  let mut top = -1
  for i = 0; i < n; i = i + 1 {
    let t = wnaf_top(digits[i])
    if t > top {
      top = t
    }
  }
  let mut acc = g2_zero()
  for j = top; j >= 0; j = j - 1 {
    acc = g2_double(acc)
    for i = 0; i < n; i = i + 1 {
      let d = digits[i][j]
      if d > 0 {
        acc = g2_add(acc, tables[i][d >> 1])
      } else if d < 0 {
        acc = g2_add(acc, g2_neg(tables[i][(-d) >> 1]))
      }
    }
  }
  acc
}

///|
/// Give each point `Z = 1`, in place, with one field inversion for all
/// points (the method of Montgomery). No point can be the point at infinity.
fn g2_batch_normalize(pts : Array[G2]) -> Unit {
  let n = pts.length()
  if n == 0 {
    return
  }
  // prefix[i] = Z_0 * ... * Z_i
  let prefix : Array[Fp2] = []
  let mut acc = fp2_one
  for i = 0; i < n; i = i + 1 {
    acc = fp2_mul(acc, pts[i].z)
    prefix.push(acc)
  }
  let mut inv = fp2_inv(acc)
  for i = n - 1; i >= 0; i = i - 1 {
    let p = pts[i]
    let zi = if i == 0 { inv } else { fp2_mul(inv, prefix[i - 1]) }
    inv = fp2_mul(inv, p.z)
    let zi2 = fp2_sq(zi)
    pts[i] = g2_from_affine(fp2_mul(p.x, zi2), fp2_mul(p.y, fp2_mul(zi, zi2)))
  }
}

///|
/// `sum([scalars[i]] points[i])` for `i` below `n`, with the method of
/// Straus. The points must be in G2.
///
/// With the digits `d0 .. d3` of `k mod r` in base `z`, and `psi = [-z]` on
/// G2: `[k] p = [d0] p - [d1] psi(p) + [d2] psi^2(p) - [d3] psi^3(p)`.
/// The function builds the table of odd multiples of each point and gives
/// each entry `Z = 1`, because an addition of such a point costs less.
fn g2_msm_straus(
  scalars : Array[@bigint.BigInt],
  points : Array[G2],
  n : Int,
) -> G2 {
  let index : Array[Int] = []
  let flat : Array[G2] = []
  for i = 0; i < n; i = i + 1 {
    if !g2_is_zero(points[i]) {
      index.push(i)
      // An odd multiple below 8 of a point of order `r` is not the point
      // at infinity.
      let t = g2_odd_table(points[i])
      for j = 0; j < WNAF_TABLE; j = j + 1 {
        flat.push(t[j])
      }
    }
  }
  g2_batch_normalize(flat)
  let tables : Array[FixedArray[G2]] = []
  let digits : Array[FixedArray[Int]] = []
  for m = 0; m < index.length(); m = m + 1 {
    let i = index[m]
    let t0 : FixedArray[G2] = FixedArray::make(WNAF_TABLE, flat[0])
    for j = 0; j < WNAF_TABLE; j = j + 1 {
      t0[j] = flat[WNAF_TABLE * m + j]
    }
    let d = scalar_split4(scalars[i])
    let mut t = t0
    for j = 0; j < 4; j = j + 1 {
      if j > 0 {
        // The table of `-psi(q)` is the image of the table of `q`.
        let u : FixedArray[G2] = FixedArray::make(WNAF_TABLE, t[0])
        for e = 0; e < WNAF_TABLE; e = e + 1 {
          u[e] = g2_neg(g2_psi(t[e]))
        }
        t = u
      }
      tables.push(t)
      digits.push(wnaf(d[j].0, d[j].1))
    }
  }
  g2_straus(tables, digits)
}

///|
/// `[k] p` for any integer `k`. The function reduces `k` modulo the group
/// order `r`, so a negative `k` gives `[k mod r] p`.
pub fn g2_scalar_mul(k : @bigint.BigInt, p : G2) -> G2 {
  g2_msm_straus([k], [p], 1)
}

///|
/// `p` with `Z = 1`. `p` must not be the point at infinity.
fn g2_normalize(p : G2) -> G2 {
  if fp2_eq(p.z, fp2_one) {
    return p
  }
  match g2_to_affine(p) {
    Some((x, y)) => g2_from_affine(x, y)
    None => p
  }
}

///|
/// The bucket method (Pippenger) for `sum([scalars[i]] points[i])`, for
/// `i` below `n`. The points must be in G2.
///
/// Each term becomes 4 terms with scalars below `2^64`, as in
/// `g2_msm_straus`. The function reads the scalars in signed windows of
/// `c` bits, most significant window first. For one window it adds each
/// point to the bucket of its digit, and `sum(d * bucket[d])` is then
/// `sum of the running sums` of the buckets from the highest one down.
fn g2_msm_buckets(
  scalars : Array[@bigint.BigInt],
  points : Array[G2],
  n : Int,
) -> G2 {
  let terms : Array[G2] = []
  let parts : Array[(UInt64, UInt64)] = []
  for i = 0; i < n; i = i + 1 {
    if g2_is_zero(points[i]) {
      continue
    }
    let p = g2_normalize(points[i])
    let d = scalar_split4(scalars[i])
    let mut q = p
    for j = 0; j < 4; j = j + 1 {
      if j > 0 {
        q = g2_neg(g2_psi(q))
      }
      terms.push(q)
      parts.push(d[j])
    }
  }
  let m = terms.length()
  let c = bucket_window(m, 64)
  let windows = (64 + c) / c
  let digits : Array[FixedArray[Int]] = []
  for i = 0; i < m; i = i + 1 {
    digits.push(signed_digits(parts[i].0, parts[i].1, c, windows))
  }
  let half = 1 << (c - 1)
  let buckets : FixedArray[G2] = FixedArray::make(half + 1, g2_zero())
  let mut acc = g2_zero()
  for w = windows - 1; w >= 0; w = w - 1 {
    for j = 0; j < c; j = j + 1 {
      acc = g2_double(acc)
    }
    for b = 1; b <= half; b = b + 1 {
      buckets[b] = g2_zero()
    }
    for i = 0; i < m; i = i + 1 {
      let d = digits[i][w]
      if d > 0 {
        buckets[d] = g2_add(buckets[d], terms[i])
      } else if d < 0 {
        buckets[-d] = g2_add(buckets[-d], g2_neg(terms[i]))
      }
    }
    let mut running = g2_zero()
    let mut total = g2_zero()
    for b = half; b >= 1; b = b - 1 {
      running = g2_add(running, buckets[b])
      total = g2_add(total, running)
    }
    acc = g2_add(acc, total)
  }
  acc
}

///|
/// `sum([scalars[i]] points[i])` for `i` below the shorter of the two
/// lengths. Extra scalars or extra points are ignored. The result for no
/// pairs is the point at infinity. Each scalar can be any integer.
pub fn g2_multi_scalar_mul(
  scalars : Array[@bigint.BigInt],
  points : Array[G2],
) -> G2 {
  let n = if scalars.length() < points.length() {
    scalars.length()
  } else {
    points.length()
  }
  if n >= MSM_BUCKET_MIN {
    return g2_msm_buckets(scalars, points, n)
  }
  g2_msm_straus(scalars, points, n)
}
