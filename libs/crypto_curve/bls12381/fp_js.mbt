// Arithmetic of GF(p) for the JavaScript target.
//
// The other targets use `fp_unrolled.mbt`, which does the arithmetic on
// 64-bit integers. On JavaScript a 64-bit integer is not a machine word and
// each operation on it is slow. This file uses only 32-bit integers and
// floating-point numbers, which the engine holds in machine registers.
// `moon.pkg` selects one of the two files. The same tests run on each target.

///|
/// `-p^-1 mod 2^32`.
const FP_N0 : UInt = 0xfffcfffdU

///|
/// `-p^-1 mod 2^24`.
let fp_n0_24 : Int = (FP_N0 & 0xffffffU).reinterpret_as_int()

///|
const TWO24 : Double = 16777216.0

///|
/// `2^-24`. The product with this constant is exact.
const INV24 : Double = 5.9604644775390625e-8

///|
/// Regroup 12 limbs of 32 bits into 16 limbs of 24 bits. Each limb is an
/// integer below `2^24` in a `Double`.
fn limbs_to_24(a : FixedArray[UInt]) -> FixedArray[Double] {
  let out : FixedArray[Double] = FixedArray::make(16, 0.0)
  for g = 0; g < 4; g = g + 1 {
    let w0 = a[3 * g]
    let w1 = a[3 * g + 1]
    let w2 = a[3 * g + 2]
    out[4 * g] = (w0 & 0xffffffU).reinterpret_as_int().to_double()
    out[4 * g + 1] = ((w0 >> 24) | ((w1 & 0xffffU) << 8))
      .reinterpret_as_int()
      .to_double()
    out[4 * g + 2] = ((w1 >> 16) | ((w2 & 0xffU) << 16))
      .reinterpret_as_int()
      .to_double()
    out[4 * g + 3] = (w2 >> 8).reinterpret_as_int().to_double()
  }
  out
}

///|
/// The modulus `p` as 16 limbs of 24 bits.
let fp_p24 : FixedArray[Double] = limbs_to_24(fp_p)

///|
/// Subtract `p` in place if `t >= p`.
fn fp_reduce_once(t : FixedArray[UInt]) -> Unit {
  let p = fp_p
  if limbs_geq(t, p) {
    let mut borrow = 0U
    for j = 0; j < 12; j = j + 1 {
      let a = t[j]
      let d = a - p[j]
      let e = d - borrow
      borrow = if a < p[j] || d < borrow { 1U } else { 0U }
      t[j] = e
    }
  }
}

///|
fn fp_add(a : Fp, b : Fp) -> Fp {
  let t : FixedArray[UInt] = FixedArray::make(12, 0U)
  let mut carry = 0U
  for j = 0; j < 12; j = j + 1 {
    let s = a[j] + b[j]
    let u = s + carry
    carry = if s < a[j] || u < s { 1U } else { 0U }
    t[j] = u
  }
  // a + b < 2p < 2^382, so there is no carry out of limb 11.
  fp_reduce_once(t)
  t
}

///|
fn fp_sub(a : Fp, b : Fp) -> Fp {
  let t : FixedArray[UInt] = FixedArray::make(12, 0U)
  let mut borrow = 0U
  for j = 0; j < 12; j = j + 1 {
    let d = a[j] - b[j]
    let e = d - borrow
    borrow = if a[j] < b[j] || d < borrow { 1U } else { 0U }
    t[j] = e
  }
  if borrow != 0U {
    let p = fp_p
    let mut carry = 0U
    for j = 0; j < 12; j = j + 1 {
      let s = t[j] + p[j]
      let u = s + carry
      carry = if s < t[j] || u < s { 1U } else { 0U }
      t[j] = u
    }
  }
  t
}

///|
/// Montgomery multiplication: returns `a * b / R mod p`, fully reduced, with
/// `R = 2^384`.
///
/// `b` must be below `p`. `a` can be any integer below `2^384`; the result is
/// still fully reduced, because the value before the last subtraction is below
/// `(2^384 * p + 2^384 * p) / 2^384 = 2p`. `fp_from_raw` uses this.
///
/// The function works on 16 limbs of 24 bits, and `2^(16 * 24) = R`, so the
/// result is the same as with limbs of 32 bits. Each of the 16 rounds adds
/// `a * b[i]`, adds the multiple `m * p` that makes the lowest limb a multiple
/// of `2^24`, and drops that limb. The rounds do not propagate carries, except
/// the carry out of the dropped limb.
///
/// All values are exact. A cell of `t` moves down by one position in each
/// round and receives 2 products in each round, at most 32 in total, and one
/// carry. A product is at most `(2^24 - 1)^2`, and a carry is below `2^29`,
/// so a cell is below `32 * (2^24 - 1)^2 + 2^29 < 2^53`. A `Double` holds each
/// integer below `2^53`.
fn fp_mul(a : Fp, b : Fp) -> Fp {
  let x = limbs_to_24(a)
  let y = limbs_to_24(b)
  let p = fp_p24
  let p0 = p[0]
  let t : FixedArray[Double] = FixedArray::make(16, 0.0)
  for i = 0; i < 16; i = i + 1 {
    let bi = y[i]
    for j = 0; j < 16; j = j + 1 {
      t[j] = t[j] + x[j] * bi
    }
    let t0 = t[0]
    let lo = t0 - (t0 * INV24).floor() * TWO24
    let m = ((lo.to_int() * fp_n0_24) & 0xffffff).to_double()
    let carry = (t0 + m * p0) * INV24
    for j = 1; j < 16; j = j + 1 {
      t[j - 1] = t[j] + m * p[j]
    }
    t[0] = t[0] + carry
    t[15] = 0.0
  }
  // Propagate the carries and regroup into limbs of 32 bits.
  let l : FixedArray[UInt] = FixedArray::make(16, 0U)
  let mut c = 0.0
  for j = 0; j < 16; j = j + 1 {
    let v = t[j] + c
    c = (v * INV24).floor()
    l[j] = (v - c * TWO24).to_int().reinterpret_as_uint()
  }
  // The value is below 2p < 2^382, so `c` is 0 here.
  let out : FixedArray[UInt] = FixedArray::make(12, 0U)
  for g = 0; g < 4; g = g + 1 {
    let l0 = l[4 * g]
    let l1 = l[4 * g + 1]
    let l2 = l[4 * g + 2]
    let l3 = l[4 * g + 3]
    out[3 * g] = l0 | (l1 << 24)
    out[3 * g + 1] = (l1 >> 8) | (l2 << 16)
    out[3 * g + 2] = (l2 >> 16) | (l3 << 8)
  }
  fp_reduce_once(out)
  out
}

///|
fn fp_sq(a : Fp) -> Fp {
  fp_mul(a, a)
}
