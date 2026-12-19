///|
/// Whitebox tests for the Ed25519 field and point layers:
/// - field operations against a `BigInt` reference, at random inputs and at the
///   limits of the limb bound contract
/// - the wNAF recoding and the variable-time double-scalar multiplication
///   against the constant-time ladder
/// - verification against a reference built from the constant-time ladder
let wb_ed_p : BigInt = (1N << 255) - 19N

///|
fn wb_mod_p(x : BigInt) -> BigInt {
  (x % wb_ed_p + wb_ed_p) % wb_ed_p
}

///|
fn wb_pow_p(base : BigInt, exp : BigInt) -> BigInt {
  let mut r = 1N
  let mut b = wb_mod_p(base)
  let mut e = exp
  while e > 0N {
    if e % 2N == 1N {
      r = r * b % wb_ed_p
    }
    b = b * b % wb_ed_p
    e = e / 2N
  }
  r
}

///|
fn wb_gf_limbs(a : Gf) -> FixedArray[Int64] {
  [a.l0, a.l1, a.l2, a.l3, a.l4, a.l5, a.l6, a.l7, a.l8, a.l9]
}

///|
/// The integer that the limbs represent, not reduced.
fn wb_gf_value(a : Gf) -> BigInt {
  let l = wb_gf_limbs(a)
  let mut v = 0N
  for i = 0; i < 10; i = i + 1 {
    v = v + BigInt::from_int64(l[i]) * (1N << ((51 * i + 1) / 2))
  }
  v
}

///|
fn wb_le_value(b : Bytes) -> BigInt {
  let mut v = 0N
  for i = b.length() - 1; i >= 0; i = i - 1 {
    v = v * 256N + BigInt::from_int(b[i].to_int())
  }
  v
}

///|
fn wb_le_bytes(v : BigInt) -> Bytes {
  let out : FixedArray[Byte] = FixedArray::make(32, b'\x00')
  let mut x = v
  for i = 0; i < 32; i = i + 1 {
    out[i] = (x % 256N).to_int().to_byte()
    x = x / 256N
  }
  Bytes::from_array(out)
}

///|
/// A field element with each limb at `sign * 5 U_i`, the input limit of
/// `gf_mul` and `gf_sq`. Bit `i` of `signs` sets the sign of limb `i`.
fn wb_gf_extreme(signs : Int) -> Gf {
  let l = FixedArray::make(10, 0L)
  for i = 0; i < 10; i = i + 1 {
    let mag = if (i & 1) == 0 { 167772160L } else { 83886080L }
    l[i] = if ((signs >> i) & 1) == 1 { -mag } else { mag }
  }
  {
    l0: l[0],
    l1: l[1],
    l2: l[2],
    l3: l[3],
    l4: l[4],
    l5: l[5],
    l6: l[6],
    l7: l[7],
    l8: l[8],
    l9: l[9],
  }
}

///|
/// True if each limb is in the output bound `1.01 U_i`.
fn wb_gf_reduced(a : Gf) -> Bool {
  let l = wb_gf_limbs(a)
  for i = 0; i < 10; i = i + 1 {
    let bound = if (i & 1) == 0 { 33889976L } else { 16944988L }
    if l[i] > bound || l[i] < -bound {
      return false
    }
  }
  true
}

///|
fn wb_point_reduced(p : EdPoint) -> Bool {
  wb_gf_reduced(p.x) &&
  wb_gf_reduced(p.y) &&
  wb_gf_reduced(p.z) &&
  wb_gf_reduced(p.t)
}

///|
/// Verification as it was before the variable-time multiplication: the same
/// checks, then `[S]B = R + [k]A` with two runs of the constant-time ladder.
fn wb_verify_reference(pk : Bytes, msg : Bytes, sig : Bytes) -> Bool {
  if pk.length() != 32 || sig.length() != 64 {
    return false
  }
  let r_bytes = ed_slice_bytes(sig, 0, 32)
  let s_bytes = ed_slice_bytes(sig, 32, 32)
  if !scalar_is_canonical(s_bytes) {
    return false
  }
  guard point_decode_strict(pk) is Ok(pt_a) else { return false }
  guard point_decode_strict(r_bytes) is Ok(pt_r) else { return false }
  if point_is_small_order(pt_a) || point_is_small_order(pt_r) {
    return false
  }
  let k = scalar_reduce64(sha512_bytes(ed_concat_bytes([r_bytes, pk, msg])))
  let lhs = point_scalar_mult(point_base(), s_bytes)
  let rhs = point_add(pt_r, point_scalar_mult(pt_a, k))
  point_eq(lhs, rhs)
}

///|
test "ed25519 field: constants match their definitions" {
  let d = wb_mod_p(-121665N * wb_pow_p(121666N, wb_ed_p - 2N))
  assert_eq(wb_gf_value(gf_d), d)
  assert_eq(wb_gf_value(gf_d2), wb_mod_p(2N * d))
  assert_eq(wb_gf_value(gf_by), wb_mod_p(4N * wb_pow_p(5N, wb_ed_p - 2N)))
  let i = wb_gf_value(gf_sqrt_m1)
  assert_eq(wb_mod_p(i * i), wb_ed_p - 1N)
  // The base point is on the curve: -x^2 + y^2 = 1 + d x^2 y^2.
  let x = wb_gf_value(gf_bx)
  let y = wb_gf_value(gf_by)
  assert_eq(wb_mod_p(y * y - x * x), wb_mod_p(1N + d * x * x % wb_ed_p * y * y))
  assert_eq(x % 2N, 0N)
}

///|
test "ed25519 field: byte decoding and canonical encoding match BigInt at the edges of p" {
  let two255 = 1N << 255
  let edges : Array[BigInt] = [
    0N,
    1N,
    2N,
    19N,
    wb_ed_p - 2N,
    wb_ed_p - 1N,
    wb_ed_p,
    wb_ed_p + 1N,
    wb_ed_p + 18N,
    two255 - 1N,
    (1N << 26) - 1N,
    1N << 26,
    (1N << 51) - 1N,
    1N << 51,
    1N << 254,
  ]
  for v in edges {
    let g = gf_from_bytes(wb_le_bytes(v))
    assert_true(wb_gf_reduced(g))
    assert_eq(wb_mod_p(wb_gf_value(g)), wb_mod_p(v))
    assert_eq(wb_le_value(gf_to_bytes(g)), wb_mod_p(v))
    // Bit 255 is not part of the field element.
    let with_top = gf_from_bytes(wb_le_bytes(v + two255))
    assert_eq(wb_le_value(gf_to_bytes(with_top)), wb_mod_p(v))
    // Negative representatives encode to the canonical value.
    assert_eq(wb_le_value(gf_to_bytes(gf_neg(g))), wb_mod_p(-v))
  }
  for n = 0; n < 200; n = n + 1 {
    let b = wb_rand32(b"gf-bytes", n)
    let v = wb_le_value(b) % two255
    assert_eq(wb_le_value(gf_to_bytes(gf_from_bytes(b))), wb_mod_p(v))
  }
}

///|
test "ed25519 field: add, sub, mul, sq, carry match BigInt on random elements" {
  for n = 0; n < 300; n = n + 1 {
    let a = gf_from_bytes(wb_rand32(b"gf-a", n))
    let b = gf_from_bytes(wb_rand32(b"gf-b", n))
    let va = wb_gf_value(a)
    let vb = wb_gf_value(b)
    assert_eq(wb_le_value(gf_to_bytes(gf_add(a, b))), wb_mod_p(va + vb))
    assert_eq(wb_le_value(gf_to_bytes(gf_sub(a, b))), wb_mod_p(va - vb))
    let m = gf_mul(a, b)
    assert_true(wb_gf_reduced(m))
    assert_eq(wb_le_value(gf_to_bytes(m)), wb_mod_p(va * vb))
    let s = gf_sq(a)
    assert_true(wb_gf_reduced(s))
    assert_eq(wb_le_value(gf_to_bytes(s)), wb_mod_p(va * va))
    // Sums of four reduced elements are valid multiplication inputs.
    let a3 = gf_add(gf_add(gf_add(a, b), m), s)
    let b3 = gf_sub(gf_sub(gf_sub(b, a), s), m)
    let m3 = gf_mul(a3, b3)
    assert_true(wb_gf_reduced(m3))
    assert_eq(
      wb_le_value(gf_to_bytes(m3)),
      wb_mod_p(wb_gf_value(a3) * wb_gf_value(b3)),
    )
    let s3 = gf_sq(b3)
    assert_true(wb_gf_reduced(s3))
    assert_eq(
      wb_le_value(gf_to_bytes(s3)),
      wb_mod_p(wb_gf_value(b3) * wb_gf_value(b3)),
    )
    let c = gf_carry(a3)
    assert_true(wb_gf_reduced(c))
    assert_eq(wb_mod_p(wb_gf_value(c)), wb_mod_p(wb_gf_value(a3)))
  }
}

///|
test "ed25519 field: mul and sq are correct and reduced at the limb bound 5 U" {
  // All 1024 sign patterns for one operand, against a set of patterns for the other.
  let others = [0, 1023, 0x155, 0x2aa, 0x0f0, 0x30f, 1, 512]
  for sa = 0; sa < 1024; sa = sa + 1 {
    let a = wb_gf_extreme(sa)
    let va = wb_gf_value(a)
    let s = gf_sq(a)
    assert_true(wb_gf_reduced(s))
    assert_eq(wb_le_value(gf_to_bytes(s)), wb_mod_p(va * va))
    for sb in others {
      let b = wb_gf_extreme(sb)
      let m = gf_mul(a, b)
      assert_true(wb_gf_reduced(m))
      assert_eq(wb_le_value(gf_to_bytes(m)), wb_mod_p(va * wb_gf_value(b)))
    }
  }
}

///|
test "ed25519 field: inversion and the (p-5)/8 power match BigInt" {
  assert_true(gf_is_zero(gf_inv(gf_zero())))
  assert_eq(wb_le_value(gf_to_bytes(gf_inv(gf_one()))), 1N)
  for n = 0; n < 40; n = n + 1 {
    let a = gf_from_bytes(wb_rand32(b"gf-inv", n))
    let va = wb_mod_p(wb_gf_value(a))
    assert_eq(wb_le_value(gf_to_bytes(gf_inv(a))), wb_pow_p(va, wb_ed_p - 2N))
    assert_eq(wb_le_value(gf_to_bytes(gf_mul(a, gf_inv(a)))), 1N)
    assert_eq(
      wb_le_value(gf_to_bytes(gf_pow2523(a))),
      wb_pow_p(va, (wb_ed_p - 5N) / 8N),
    )
  }
}

///|
test "ed25519 wNAF: digits are odd, bounded, sparse, and sum to the scalar" {
  let all_ones : FixedArray[Byte] = FixedArray::make(32, b'\xff')
  let l_minus_1 : FixedArray[Byte] = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    l_minus_1[i] = ed25519_l_bytes[i].to_byte()
  }
  l_minus_1[0] = (ed25519_l_bytes[0] - 1).to_byte()
  let scalars : Array[Bytes] = [
    wb_le_bytes(0N),
    wb_le_bytes(1N),
    wb_le_bytes(2N),
    wb_le_bytes(15N),
    wb_le_bytes(16N),
    wb_le_bytes(127N),
    wb_le_bytes(128N),
    wb_le_bytes((1N << 255) - 1N),
    wb_le_bytes(1N << 255),
    Bytes::from_array(all_ones),
    Bytes::from_array(l_minus_1),
  ]
  for n = 0; n < 200; n = n + 1 {
    scalars.push(wb_rand32(b"wnaf", n))
  }
  for s in scalars {
    for w in [2, 3, 4, 5, 6, 7, 8] {
      let digits = scalar_wnaf_vartime(s, w)
      assert_eq(digits.length(), 257)
      let mut sum = 0N
      let mut last = -w
      for i = 256; i >= 0; i = i - 1 {
        sum = sum * 2N + BigInt::from_int(digits[i])
      }
      for i = 0; i < 257; i = i + 1 {
        let d = digits[i]
        if d != 0 {
          assert_true((d & 1) == 1)
          assert_true(d < 1 << (w - 1) && d > -(1 << (w - 1)))
          assert_true(i - last >= w)
          last = i
        }
      }
      assert_eq(sum, wb_le_value(s))
    }
  }
}

///|
test "ed25519 points: dedicated doubling equals unified addition and keeps limbs reduced" {
  let mut p = point_base()
  assert_true(wb_point_reduced(p))
  let id = point_identity()
  assert_true(point_eq(point_double(id), id))
  for n = 0; n < 300; n = n + 1 {
    let d = point_double(p)
    assert_true(wb_point_reduced(d))
    assert_true(point_eq(d, point_add(p, p)))
    // T * Z = X * Y holds for the extended coordinates.
    assert_true(gf_eq(gf_mul(d.t, d.z), gf_mul(d.x, d.y)))
    let s = point_add(d, point_base())
    assert_true(wb_point_reduced(s))
    assert_true(point_eq(point_add(s, point_neg(s)), id))
    p = if (n & 1) == 0 { d } else { s }
  }
}

///|
test "ed25519 points: variable-time double-scalar multiplication equals two constant-time ladders" {
  let id = point_identity()
  // A point of order 4, and the point of order 2.
  let order4 = point_decode_strict(wb_le_bytes(0N)).unwrap()
  let order2 = point_decode_strict(wb_le_bytes(wb_ed_p - 1N)).unwrap()
  let base = point_base()
  let points : Array[EdPoint] = [base, id, order4, order2, point_neg(base)]
  for n = 0; n < 6; n = n + 1 {
    points.push(point_scalar_mult(base, wb_rand32(b"dsm-point", n)))
  }
  let all_ones : FixedArray[Byte] = FixedArray::make(32, b'\xff')
  let scalars : Array[Bytes] = [
    wb_le_bytes(0N),
    wb_le_bytes(1N),
    wb_le_bytes(2N),
    wb_le_bytes(8N),
    wb_le_bytes((1N << 252) + 27742317777372353535851937790883648493N),
    wb_le_bytes((1N << 252) + 27742317777372353535851937790883648492N),
    wb_le_bytes((1N << 255) - 1N),
    Bytes::from_array(all_ones),
  ]
  let mut n = 0
  for p in points {
    for a in scalars {
      for b in scalars {
        let got = point_double_scalar_mult_vartime(a, b, p)
        let want = point_add(
          point_scalar_mult(base, a),
          point_scalar_mult(p, b),
        )
        assert_true(point_eq(got, want))
      }
    }
    for _j = 0; _j < 6; _j = _j + 1 {
      let a = wb_rand32(b"dsm-a", n)
      let b = wb_rand32(b"dsm-b", n)
      n = n + 1
      let got = point_double_scalar_mult_vartime(a, b, p)
      assert_true(wb_point_reduced(got))
      let want = point_add(point_scalar_mult(base, a), point_scalar_mult(p, b))
      assert_true(point_eq(got, want))
    }
  }
}

///|
test "ed25519 points: encode and strict decode round-trip" {
  for n = 0; n < 40; n = n + 1 {
    let p = point_scalar_mult(point_base(), wb_rand32(b"codec", n))
    let enc = point_encode(p)
    let q = point_decode_strict(enc).unwrap()
    assert_true(wb_point_reduced(q))
    assert_true(point_eq(p, q))
    assert_eq(point_encode(q), enc)
    assert_eq(point_encode(point_neg(p)), wb_flip_bit(enc, 255))
  }
}

///|
test "ed25519 verify: result equals the constant-time reference on valid and mutated inputs" {
  let mut accepted = 0
  let mut rejected = 0
  let check = fn(pk : Bytes, msg : Bytes, sig : Bytes) {
    let want = wb_verify_reference(pk, msg, sig)
    let got = ed25519_verify_strict(pk, msg, sig) is Ok(_)
    if want {
      accepted = accepted + 1
    } else {
      rejected = rejected + 1
    }
    got == want
  }
  for n = 0; n < 24; n = n + 1 {
    let seed = wb_rand32(b"verify-seed", n)
    let msg = ed_slice_bytes(wb_rand32(b"verify-msg", n), 0, n % 33)
    let pk = ed25519_public_key_from_seed(seed).unwrap()
    let sig = ed25519_sign(seed, msg).unwrap()
    assert_true(ed25519_verify_strict(pk, msg, sig) is Ok(_))
    assert_true(check(pk, msg, sig))
    // One flipped bit in each of: R, S, the public key, the message.
    for j = 0; j < 6; j = j + 1 {
      let r = wb_rand32(b"verify-flip", n * 16 + j)
      let bit = r[0].to_int() | (r[1].to_int() << 8)
      assert_true(check(pk, msg, wb_flip_bit(sig, bit % 256)))
      assert_true(check(pk, msg, wb_flip_bit(sig, 256 + bit % 256)))
      assert_true(check(wb_flip_bit(pk, bit % 256), msg, sig))
      if msg.length() > 0 {
        assert_true(check(pk, wb_flip_bit(msg, bit % (8 * msg.length())), sig))
      }
    }
    // A signature from a different key, and a signature of a different message.
    let other_seed = wb_rand32(b"verify-other", n)
    let other_pk = ed25519_public_key_from_seed(other_seed).unwrap()
    assert_true(check(other_pk, msg, sig))
    assert_true(check(pk, msg, ed25519_sign(other_seed, msg).unwrap()))
  }
  // Each valid signature was accepted and the mutations were exercised.
  assert_true(accepted >= 24)
  assert_true(rejected >= 24 * 10)
}

///|
test "ed25519 verify: small-order and non-canonical encodings are rejected" {
  let seed = derive_ed25519_seed("wb-edge")
  let pk = ed25519_public_key_from_seed(seed).unwrap()
  let sig = ed25519_sign(seed, b"edge").unwrap()
  let s = ed_slice_bytes(sig, 32, 32)
  let r = ed_slice_bytes(sig, 0, 32)
  // y = 0 (order 4), y = 1 (identity), y = -1 (order 2), y = p and y = p + 1
  // (non-canonical), and y = 1 with the sign bit set (negative zero x).
  let bad_points : Array[Bytes] = [
    wb_le_bytes(0N),
    wb_le_bytes(1N),
    wb_le_bytes(wb_ed_p - 1N),
    wb_le_bytes(wb_ed_p),
    wb_le_bytes(wb_ed_p + 1N),
    wb_le_bytes(1N + (1N << 255)),
    wb_le_bytes((1N << 255) - 1N),
  ]
  for bad in bad_points {
    assert_true(ed25519_verify_strict(bad, b"edge", sig) is Err(_))
    assert_true(
      ed25519_verify_strict(pk, b"edge", ed_concat_bytes([bad, s])) is Err(_),
    )
    assert_true(!wb_verify_reference(bad, b"edge", sig))
  }
  // S = 0 does not verify for an honest R.
  assert_true(
    ed25519_verify_strict(pk, b"edge", ed_concat_bytes([r, wb_le_bytes(0N)]))
    is Err(_),
  )
  assert_true(ed25519_verify_strict(pk, b"edge", sig) is Ok(_))
}

///|
test "ed25519 field: constants have canonical limbs" {
  for c in [gf_d, gf_d2, gf_bx, gf_by, gf_sqrt_m1] {
    let l = wb_gf_limbs(c)
    for i = 0; i < 10; i = i + 1 {
      assert_true(l[i] >= 0L && l[i] < 1L << (26 - (i & 1)))
    }
    assert_true(wb_gf_value(c) < wb_ed_p)
  }
}

///|
/// A field element with each limb random in `[-5 U_i, 5 U_i]`.
fn wb_gf_wide(tag : Bytes, n : Int) -> Gf {
  let r = sha512_bytes(ed_concat_bytes([tag, wb_rand32(b"wide", n)]))
  let l = FixedArray::make(10, 0L)
  for i = 0; i < 10; i = i + 1 {
    let mut v = 0L
    for j = 0; j < 5; j = j + 1 {
      v = (v << 8) | r[5 * i + j].to_int64()
    }
    let bound = if (i & 1) == 0 { 167772160L } else { 83886080L }
    l[i] = v % (2L * bound + 1L) - bound
  }
  {
    l0: l[0],
    l1: l[1],
    l2: l[2],
    l3: l[3],
    l4: l[4],
    l5: l[5],
    l6: l[6],
    l7: l[7],
    l8: l[8],
    l9: l[9],
  }
}

///|
test "ed25519 field: mul, sq, carry and encoding match BigInt for random limbs within 5 U" {
  for n = 0; n < 500; n = n + 1 {
    let a = wb_gf_wide(b"a", n)
    let b = wb_gf_wide(b"b", n)
    let va = wb_gf_value(a)
    let vb = wb_gf_value(b)
    let m = gf_mul(a, b)
    assert_true(wb_gf_reduced(m))
    assert_eq(wb_le_value(gf_to_bytes(m)), wb_mod_p(va * vb))
    let s = gf_sq(a)
    assert_true(wb_gf_reduced(s))
    assert_eq(wb_le_value(gf_to_bytes(s)), wb_mod_p(va * va))
    let c = gf_carry(a)
    assert_true(wb_gf_reduced(c))
    assert_eq(wb_mod_p(wb_gf_value(c)), wb_mod_p(va))
    assert_eq(wb_le_value(gf_to_bytes(a)), wb_mod_p(va))
    assert_eq(gf_eq(a, b), wb_mod_p(va) == wb_mod_p(vb))
  }
}

///|
test "ed25519 wNAF: scalars of the form 2^a - 2^b and with long runs of ones sum to the scalar" {
  let two256 = 1N << 256
  let check = fn(v : BigInt) {
    let s = wb_le_bytes(v)
    for w in [2, 5, 8] {
      let digits = scalar_wnaf_vartime(s, w)
      let half = 1 << (w - 1)
      let mut sum = 0N
      for i = 256; i >= 0; i = i - 1 {
        let d = digits[i]
        if d != 0 && ((d & 1) == 0 || d >= half || d <= -half) {
          return false
        }
        sum = sum * 2N + BigInt::from_int(d)
      }
      if sum != v {
        return false
      }
    }
    true
  }
  for a = 1; a <= 256; a = a + 5 {
    for b = 0; b < a; b = b + 7 {
      let v = (1N << a) - (1N << b)
      assert_true(check(v))
      if v + 1N < two256 {
        assert_true(check(v + 1N))
      }
      if v > 0N {
        assert_true(check(v - 1N))
      }
      // The same run of ones at the top of the scalar.
      assert_true(check(two256 - (1N << (256 - a + b))))
    }
  }
}
