///|
/// BLS12-381 for public inputs.
///
/// This package implements the base field, the extension tower, the groups G1
/// and G2, the optimal ate pairing, the Zcash compressed point encoding and the
/// RFC 9380 hash-to-curve suites `BLS12381G1_XMD:SHA-256_SSWU_RO_` and
/// `BLS12381G2_XMD:SHA-256_SSWU_RO_`.
///
/// **All code in this package is variable-time.** Branches, loop counts and
/// table indexes depend on the operands. This is correct only because every
/// input is public: the package backs signature and proof verification (the
/// Plutus `bls12_381_*` builtins). Do not use it with a secret scalar or a
/// secret message.
///
/// Field element of GF(p) in Montgomery form with `R = 2^384`: 12 limbs of 32
/// bits, least significant limb first. Every `Fp` that a function of this file
/// returns is fully reduced (its value is below `p`) and every function expects
/// fully reduced inputs. No function mutates an `Fp` after it returns it, so
/// elements can be shared.
type Fp = FixedArray[UInt]

///|
const FP_HEX_P : String = "1a0111ea397fe69a4b1ba7b6434bacd764774b84f38512bf6730d2a0f6b0f6241eabfffeb153ffffb9feffffffffaaab"

///|
fn hex_digit_value(c : Int) -> Int {
  if c >= 48 && c <= 57 {
    c - 48
  } else if c >= 97 && c <= 102 {
    c - 87
  } else if c >= 65 && c <= 70 {
    c - 55
  } else {
    abort("bls12_381: invalid hexadecimal digit in a constant")
  }
}

///|
/// Parse a big-endian hexadecimal string of at most `8 * n` digits into `n`
/// limbs of 32 bits, least significant limb first. Used for constants only.
fn limbs_from_hex(s : String, n : Int) -> FixedArray[UInt] {
  let out : FixedArray[UInt] = FixedArray::make(n, 0U)
  let len = s.length()
  if len > 8 * n {
    abort("bls12_381: constant is too long")
  }
  for i = 0; i < len; i = i + 1 {
    // Digit `i` from the right goes to bit `4 * i`.
    let d = hex_digit_value(s[len - 1 - i].to_int()).reinterpret_as_uint()
    let limb = i / 8
    out[limb] = out[limb] | (d << (4 * (i % 8)))
  }
  out
}

///|
/// The modulus `p`.
let fp_p : FixedArray[UInt] = limbs_from_hex(FP_HEX_P, 12)

///|
/// `true` if `a >= b` as integers. Both have 12 limbs.
fn limbs_geq(a : FixedArray[UInt], b : FixedArray[UInt]) -> Bool {
  for i = 11; i >= 0; i = i - 1 {
    if a[i] != b[i] {
      return a[i] > b[i]
    }
  }
  true
}

///|
fn fp_dbl(a : Fp) -> Fp {
  fp_add(a, a)
}

///|
fn fp_is_zero(a : Fp) -> Bool {
  let mut acc = 0U
  for j = 0; j < 12; j = j + 1 {
    acc = acc | a[j]
  }
  acc == 0U
}

///|
fn fp_eq(a : Fp, b : Fp) -> Bool {
  let mut acc = 0U
  for j = 0; j < 12; j = j + 1 {
    acc = acc | (a[j] ^ b[j])
  }
  acc == 0U
}

///|
fn fp_neg(a : Fp) -> Fp {
  if fp_is_zero(a) {
    a
  } else {
    let t : FixedArray[UInt] = FixedArray::make(12, 0U)
    for j = 0; j < 12; j = j + 1 {
      t[j] = fp_p[j]
    }
    ignore(limbs_sub_in_place(t, a))
    t
  }
}

///|
/// The integer 1 as plain limbs (not in Montgomery form).
let limbs_one : FixedArray[UInt] = {
  let t : FixedArray[UInt] = FixedArray::make(12, 0U)
  t[0] = 1U
  t
}

///|
let fp_zero : Fp = FixedArray::make(12, 0U)

///|
/// `R mod p`: the element 1.
let fp_one : Fp = {
  let mut t : Fp = limbs_one
  for i = 0; i < 384; i = i + 1 {
    t = fp_add(t, t)
  }
  t
}

///|
/// `R^2 mod p`: the element `R`. `fp_mul(x, fp_r2)` converts plain limbs to
/// Montgomery form.
let fp_r2 : Fp = {
  let mut t : Fp = fp_one
  for i = 0; i < 384; i = i + 1 {
    t = fp_add(t, t)
  }
  t
}

///|
/// Convert an integer below `2^384`, given as plain limbs, to a field element.
fn fp_from_raw(limbs : FixedArray[UInt]) -> Fp {
  fp_mul(limbs, fp_r2)
}

///|
/// The canonical integer below `p`, as plain limbs.
fn fp_to_raw(a : Fp) -> FixedArray[UInt] {
  fp_mul(a, limbs_one)
}

///|
fn fp_from_hex(s : String) -> Fp {
  let raw = limbs_from_hex(s, 12)
  if limbs_geq(raw, fp_p) {
    abort("bls12_381: field constant is not reduced")
  }
  fp_from_raw(raw)
}

///|
fn fp_from_uint(v : UInt) -> Fp {
  let t : FixedArray[UInt] = FixedArray::make(12, 0U)
  t[0] = v
  fp_from_raw(t)
}

///|
/// Plain limbs from 48 big-endian bytes starting at `off`.
fn limbs_from_be48(b : Bytes, off : Int) -> FixedArray[UInt] {
  let t : FixedArray[UInt] = FixedArray::make(12, 0U)
  for i = 0; i < 12; i = i + 1 {
    let k = off + 44 - 4 * i
    t[i] = (b[k].to_uint() << 24) |
      (b[k + 1].to_uint() << 16) |
      (b[k + 2].to_uint() << 8) |
      b[k + 3].to_uint()
  }
  t
}

///|
/// Decode 48 big-endian bytes at `off`. Returns `None` if the integer is not
/// below `p`.
fn fp_from_be48(b : Bytes, off : Int) -> Fp? {
  let raw = limbs_from_be48(b, off)
  if limbs_geq(raw, fp_p) {
    None
  } else {
    Some(fp_from_raw(raw))
  }
}

///|
/// Write the canonical value as 48 big-endian bytes at `off`.
fn fp_write_be48(a : Fp, out : FixedArray[Byte], off : Int) -> Unit {
  let raw = fp_to_raw(a)
  for i = 0; i < 12; i = i + 1 {
    let k = off + 44 - 4 * i
    let v = raw[i]
    out[k] = (v >> 24).to_byte()
    out[k + 1] = ((v >> 16) & 0xffU).to_byte()
    out[k + 2] = ((v >> 8) & 0xffU).to_byte()
    out[k + 3] = (v & 0xffU).to_byte()
  }
}

///|
/// `a - v` for plain limbs and a small `v`. The caller ensures `a >= v`.
fn limbs_sub_small(a : FixedArray[UInt], v : UInt) -> FixedArray[UInt] {
  let n = a.length()
  let t : FixedArray[UInt] = FixedArray::make(n, 0U)
  let mut borrow = v.to_uint64()
  for j = 0; j < n; j = j + 1 {
    let d = a[j].to_uint64() - borrow
    t[j] = d.to_uint()
    borrow = d >> 63
  }
  t
}

///|
/// `a + v` for plain limbs and a small `v`. The caller ensures no overflow.
fn limbs_add_small(a : FixedArray[UInt], v : UInt) -> FixedArray[UInt] {
  let n = a.length()
  let t : FixedArray[UInt] = FixedArray::make(n, 0U)
  let mut carry = v.to_uint64()
  for j = 0; j < n; j = j + 1 {
    let s = a[j].to_uint64() + carry
    t[j] = s.to_uint()
    carry = s >> 32
  }
  t
}

///|
/// `floor(a / d)` for plain limbs and a small divisor `d > 0`.
fn limbs_div_small(a : FixedArray[UInt], d : UInt) -> FixedArray[UInt] {
  let n = a.length()
  let t : FixedArray[UInt] = FixedArray::make(n, 0U)
  let dd = d.to_uint64()
  let mut rem = 0UL
  for j = n - 1; j >= 0; j = j - 1 {
    let cur = (rem << 32) | a[j].to_uint64()
    t[j] = (cur / dd).to_uint()
    rem = cur % dd
  }
  t
}

///|
/// Index of the highest set bit of plain limbs, or -1 for zero.
fn limbs_top_bit(e : FixedArray[UInt]) -> Int {
  for i = e.length() * 32 - 1; i >= 0; i = i - 1 {
    if ((e[i / 32] >> (i % 32)) & 1U) == 1U {
      return i
    }
  }
  -1
}

///|
/// `a^e` for an exponent given as plain limbs. The function reads the
/// exponent in windows of 4 bits, most significant window first.
fn fp_pow(a : Fp, e : FixedArray[UInt]) -> Fp {
  let top = limbs_top_bit(e)
  if top < 0 {
    return fp_one
  }
  let table : FixedArray[Fp] = FixedArray::make(16, fp_one)
  for i = 1; i < 16; i = i + 1 {
    table[i] = fp_mul(table[i - 1], a)
  }
  let mut acc = fp_one
  for w = top / 4; w >= 0; w = w - 1 {
    acc = fp_sq(fp_sq(fp_sq(fp_sq(acc))))
    let d = ((e[w / 8] >> (4 * (w % 8))) & 15U).reinterpret_as_int()
    if d != 0 {
      acc = fp_mul(acc, table[d])
    }
  }
  acc
}

///|
/// `(p - 3) / 4`. For `c = a^((p - 3) / 4)`, `(c a)^2` is `a` if `a` is a
/// square and `-a` if not, and in both cases `c a` has the inverse `+- c`.
let fp_exp_p34 : FixedArray[UInt] = limbs_div_small(limbs_sub_small(fp_p, 3U), 4U)

///|
/// `(p + 1) / 4`. `p = 3 mod 4`, so `a^((p + 1) / 4)` is a square root of a
/// square `a`.
let fp_exp_sqrt : FixedArray[UInt] = limbs_div_small(
  limbs_add_small(fp_p, 1U),
  4U,
)

///|
/// `(p - 1) / 2`.
let fp_half_p : FixedArray[UInt] = limbs_div_small(limbs_sub_small(fp_p, 1U), 2U)

///|
/// `R^3 mod p`: the element `R^2`.
let fp_r3 : Fp = fp_mul(fp_r2, fp_r2)

///|
/// `t = t / 2` in place.
fn limbs_shr1(t : FixedArray[UInt]) -> Unit {
  for j = 0; j < 11; j = j + 1 {
    t[j] = (t[j] >> 1) | (t[j + 1] << 31)
  }
  t[11] = t[11] >> 1
}

///|
/// `t = (t + p) / 2` in place, for `t` below `p`.
fn limbs_add_p_shr1(t : FixedArray[UInt]) -> Unit {
  // t + p < 2p < 2^382, so there is no carry out of limb 11.
  limbs_add_p(t)
  limbs_shr1(t)
}

///|
/// `t = t - s` in place. Returns `true` if the result is negative; the
/// limbs then hold the result plus `2^384`.
///
/// The functions of this group use only 32-bit operations, because 64-bit
/// operations are slow on the JavaScript target. A carry or a borrow comes
/// from a comparison: `a - b` wraps if and only if `a < b`.
fn limbs_sub_in_place(t : FixedArray[UInt], s : FixedArray[UInt]) -> Bool {
  let mut borrow = 0U
  for j = 0; j < 12; j = j + 1 {
    let a = t[j]
    let b = s[j]
    let d = a - b
    t[j] = d - borrow
    borrow = if a < b || d < borrow { 1U } else { 0U }
  }
  borrow != 0U
}

///|
/// `t = t + p` in place, modulo `2^384`.
fn limbs_add_p(t : FixedArray[UInt]) -> Unit {
  let p = fp_p
  let mut carry = 0U
  for j = 0; j < 12; j = j + 1 {
    let a = t[j]
    let s = a + p[j]
    let u = s + carry
    t[j] = u
    carry = if s < a || u < s { 1U } else { 0U }
  }
}

///|
fn limbs_is_one(t : FixedArray[UInt]) -> Bool {
  let mut acc = t[0] ^ 1U
  for j = 1; j < 12; j = j + 1 {
    acc = acc | t[j]
  }
  acc == 0U
}

///|
/// `a^-1`, or 0 for `a = 0`.
///
/// The function uses the binary extended Euclidean algorithm on the limbs
/// `n = a R mod p` of `a`. It keeps `x1 n = u` and `x2 n = v` modulo `p`,
/// with `u` and `v` positive, `gcd(u, v) = 1` and `x1`, `x2` below `p`.
/// Each step halves an even `u` or `v`, or replaces the larger one by the
/// difference, so one of them reaches 1. The matching `x` is then
/// `n^-1 mod p`, and the product with `R^3` gives `a^-1 R`.
fn fp_inv(a : Fp) -> Fp {
  if fp_is_zero(a) {
    return a
  }
  let u : FixedArray[UInt] = FixedArray::make(12, 0U)
  let v : FixedArray[UInt] = FixedArray::make(12, 0U)
  let x1 : FixedArray[UInt] = FixedArray::make(12, 0U)
  let x2 : FixedArray[UInt] = FixedArray::make(12, 0U)
  for j = 0; j < 12; j = j + 1 {
    u[j] = a[j]
    v[j] = fp_p[j]
  }
  x1[0] = 1U
  while !limbs_is_one(u) && !limbs_is_one(v) {
    while (u[0] & 1U) == 0U {
      limbs_shr1(u)
      if (x1[0] & 1U) == 0U {
        limbs_shr1(x1)
      } else {
        limbs_add_p_shr1(x1)
      }
    }
    while (v[0] & 1U) == 0U {
      limbs_shr1(v)
      if (x2[0] & 1U) == 0U {
        limbs_shr1(x2)
      } else {
        limbs_add_p_shr1(x2)
      }
    }
    if limbs_geq(u, v) {
      ignore(limbs_sub_in_place(u, v))
      if limbs_sub_in_place(x1, x2) {
        limbs_add_p(x1)
      }
    } else {
      ignore(limbs_sub_in_place(v, u))
      if limbs_sub_in_place(x2, x1) {
        limbs_add_p(x2)
      }
    }
  }
  fp_mul(if limbs_is_one(u) { x1 } else { x2 }, fp_r3)
}

///|
/// A square root of `a`, or `None` if `a` is not a square.
fn fp_sqrt(a : Fp) -> Fp? {
  let c = fp_pow(a, fp_exp_sqrt)
  if fp_eq(fp_sq(c), a) {
    Some(c)
  } else {
    None
  }
}

///|
/// `true` if the canonical value of `a` is above `(p - 1) / 2`.
fn fp_is_lex_largest(a : Fp) -> Bool {
  let raw = fp_to_raw(a)
  !limbs_geq(fp_half_p, raw)
}

///|
/// RFC 9380 `sgn0` for `m = 1`: the parity of the canonical value.
fn fp_sgn0(a : Fp) -> Bool {
  (fp_to_raw(a)[0] & 1U) == 1U
}
