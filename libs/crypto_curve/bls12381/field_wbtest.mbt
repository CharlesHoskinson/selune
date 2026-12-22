///|
fn fp_edge_values() -> Array[@bigint.BigInt] {
  [
    tb_zero,
    tb_one,
    tb_int(2),
    tb_p - tb_one,
    tb_p - tb_int(2),
    (tb_p - tb_one) / tb_int(2),
    (tb_p + tb_one) / tb_int(2),
    (tb_one << 380) - tb_one,
    tb_one << 32,
    (tb_one << 32) - tb_one,
    tb_mod(tb_one << 384, tb_p),
  ]
}

///|
fn check_fp_pair(x : @bigint.BigInt, y : @bigint.BigInt) -> Unit raise {
  let a = fp_from_big(x)
  let b = fp_from_big(y)
  assert_eq(fp_to_big(a), x)
  assert_eq(fp_to_big(fp_add(a, b)), tb_mod(x + y, tb_p))
  assert_eq(fp_to_big(fp_sub(a, b)), tb_mod(x - y, tb_p))
  assert_eq(fp_to_big(fp_mul(a, b)), tb_mod(x * y, tb_p))
  assert_eq(fp_to_big(fp_sq(a)), tb_mod(x * x, tb_p))
  assert_eq(fp_to_big(fp_neg(a)), tb_mod(tb_zero - x, tb_p))
  assert_eq(fp_to_big(fp_dbl(a)), tb_mod(x + x, tb_p))
  assert_eq(fp_is_zero(a), x == tb_zero)
  assert_eq(fp_eq(a, b), x == y)
  assert_eq(fp_is_lex_largest(a), x > (tb_p - tb_one) / tb_int(2))
  assert_eq(fp_sgn0(a), (x & tb_one) == tb_one)
}

///|
test "fp: constants" {
  assert_eq(fp_to_big(fp_one), tb_one)
  assert_eq(fp_to_big(fp_zero), tb_zero)
  // fp_one holds R mod p and fp_r2 holds R^2 mod p as plain limbs.
  let r = tb_mod(tb_one << 384, tb_p)
  let raw_one : FixedArray[Byte] = FixedArray::make(48, b'\x00')
  for i = 0; i < 12; i = i + 1 {
    let v = fp_one[i]
    raw_one[44 - 4 * i] = (v >> 24).to_byte()
    raw_one[45 - 4 * i] = ((v >> 16) & 0xffU).to_byte()
    raw_one[46 - 4 * i] = ((v >> 8) & 0xffU).to_byte()
    raw_one[47 - 4 * i] = (v & 0xffU).to_byte()
  }
  assert_eq(@bigint.BigInt::from_octets(Bytes::from_array(raw_one)), r)
  // n0 * p = -1 mod 2^32
  assert_eq(FP_N0 * fp_p[0], 0xffffffffU)
  assert_eq(
    tb_p.to_string(radix=16),
    "1a0111ea397fe69a4b1ba7b6434bacd764774b84f38512bf6730d2a0f6b0f6241eabfffeb153ffffb9feffffffffaaab",
  )
}

///|
test "fp: arithmetic against BigInt, edge values" {
  let edges = fp_edge_values()
  for x in edges {
    for y in edges {
      check_fp_pair(x, y)
    }
  }
}

///|
test "fp: arithmetic against BigInt, random values" {
  let rng : Rng = { s: 0x1234_5678_9abc_def1UL }
  for i = 0; i < 300; i = i + 1 {
    check_fp_pair(tb_mod(rng.big(64), tb_p), tb_mod(rng.big(64), tb_p))
  }
}

///|
test "fp: fp_from_raw reduces every integer below 2^384" {
  let rng : Rng = { s: 77UL }
  for i = 0; i < 200; i = i + 1 {
    let b = rng.bytes(48)
    let x = @bigint.BigInt::from_octets(b)
    assert_eq(fp_to_big(fp_from_raw(limbs_from_be48(b, 0))), tb_mod(x, tb_p))
  }
  let ones : FixedArray[UInt] = FixedArray::make(12, 0xffffffffU)
  assert_eq(
    fp_to_big(fp_from_raw(ones)),
    tb_mod((tb_one << 384) - tb_one, tb_p),
  )
}

///|
test "fp: decoding refuses values that are not below p" {
  assert_true(fp_from_be48(tb_p.to_octets(length=48), 0) is None)
  assert_true(fp_from_be48((tb_p + tb_one).to_octets(length=48), 0) is None)
  assert_true(
    fp_from_be48(((tb_one << 384) - tb_one).to_octets(length=48), 0) is None,
  )
  assert_true(fp_from_be48((tb_p - tb_one).to_octets(length=48), 0) is Some(_))
}

///|
test "fp: inverse and square root" {
  let rng : Rng = { s: 99UL }
  assert_true(fp_is_zero(fp_inv(fp_zero)))
  let mut squares = 0
  for i = 0; i < 40; i = i + 1 {
    let x = tb_mod(rng.big(64), tb_p)
    let a = fp_from_big(x)
    assert_eq(fp_to_big(fp_inv(a)), x.pow(tb_p - tb_int(2), modulus=tb_p))
    assert_eq(fp_to_big(fp_mul(a, fp_inv(a))), tb_one)
    // Euler criterion from the reference.
    let euler = x.pow((tb_p - tb_one) / tb_int(2), modulus=tb_p)
    match fp_sqrt(a) {
      Some(r) => {
        assert_eq(euler, tb_one)
        assert_eq(fp_to_big(fp_sq(r)), x)
        squares = squares + 1
      }
      None => assert_eq(euler, tb_p - tb_one)
    }
    let s = fp_sqrt(fp_sq(a)).unwrap()
    assert_true(fp_eq(s, a) || fp_eq(s, fp_neg(a)))
  }
  assert_true(squares > 5 && squares < 35)
  assert_true(fp_is_zero(fp_sqrt(fp_zero).unwrap()))
}

///|
fn fp2_edge_values() -> Array[Fp2] {
  let m1 = fp_neg(fp_one)
  [
    fp2_zero,
    fp2_one,
    { c0: fp_zero, c1: fp_one },
    { c0: m1, c1: m1 },
    { c0: m1, c1: fp_zero },
    { c0: fp_zero, c1: m1 },
    { c0: fp_one, c1: fp_one },
  ]
}

///|
fn check_fp2_pair(a : Fp2, b : Fp2) -> Unit raise {
  let ra = ref_of_fp12(fp12_of_fp2(a))
  let rb = ref_of_fp12(fp12_of_fp2(b))
  assert_eq(fp12_show(fp12_of_fp2(fp2_mul(a, b))), ref_show(ref_mul(ra, rb)))
  assert_eq(fp12_show(fp12_of_fp2(fp2_sq(a))), ref_show(ref_mul(ra, ra)))
  // xi = 1 + u = w^6
  let xi : Fp2 = { c0: fp_one, c1: fp_one }
  assert_true(fp2_eq(fp2_mul_xi(a), fp2_mul(a, xi)))
  assert_true(fp2_eq(fp2_add(fp2_sub(a, b), b), a))
  assert_true(fp2_eq(fp2_add(a, fp2_neg(a)), fp2_zero))
  assert_true(fp2_eq(fp2_dbl(a), fp2_add(a, a)))
  assert_true(fp2_eq(fp2_mul_fp(a, b.c0), fp2_mul(a, { c0: b.c0, c1: fp_zero })))
  if fp2_is_zero(a) {
    assert_true(fp2_is_zero(fp2_inv(a)))
  } else {
    assert_true(fp2_eq(fp2_mul(a, fp2_inv(a)), fp2_one))
  }
  // conj(a) = a^p
  assert_true(fp2_eq(fp2_conj(a), fp2_pow(a, fp_p)))
}

///|
test "fp2: arithmetic against the reference model" {
  let edges = fp2_edge_values()
  for a in edges {
    for b in edges {
      check_fp2_pair(a, b)
    }
  }
  let rng : Rng = { s: 4242UL }
  for i = 0; i < 40; i = i + 1 {
    check_fp2_pair(rng.fp2(), rng.fp2())
  }
}

///|
test "fp2: square root" {
  let rng : Rng = { s: 555UL }
  // (p^2 - 1) / 2 as 24 plain limbs, for the Euler criterion in Fp2.
  let p2 = tb_p * tb_p
  let e_big = (p2 - tb_one) / tb_int(2)
  let e_bytes = e_big.to_octets(length=96)
  let e : FixedArray[UInt] = FixedArray::make(24, 0U)
  for i = 0; i < 24; i = i + 1 {
    let k = 92 - 4 * i
    e[i] = (e_bytes[k].to_uint() << 24) |
      (e_bytes[k + 1].to_uint() << 16) |
      (e_bytes[k + 2].to_uint() << 8) |
      e_bytes[k + 3].to_uint()
  }
  let mut squares = 0
  let mut inputs : Array[Fp2] = fp2_edge_values()
  for i = 0; i < 40; i = i + 1 {
    inputs.push(rng.fp2())
  }
  // Elements with one zero part use the special branch.
  for i = 0; i < 10; i = i + 1 {
    inputs.push({ c0: rng.fp(), c1: fp_zero })
    inputs.push({ c0: fp_zero, c1: rng.fp() })
  }
  inputs = inputs
  for a in inputs {
    let is_square = fp2_is_zero(a) || fp2_eq(fp2_pow(a, e), fp2_one)
    match fp2_sqrt(a) {
      Some(r) => {
        assert_true(is_square)
        assert_true(fp2_eq(fp2_sq(r), a))
        squares = squares + 1
      }
      None => assert_true(!is_square)
    }
    let s = fp2_sqrt(fp2_sq(a)).unwrap()
    assert_true(fp2_eq(s, a) || fp2_eq(s, fp2_neg(a)))
  }
  assert_true(squares > 15 && squares < 55)
}

///|
test "fp2: sign functions" {
  let rng : Rng = { s: 31337UL }
  let half = (tb_p - tb_one) / tb_int(2)
  for i = 0; i < 30; i = i + 1 {
    let a = if i % 3 == 0 {
      ({ c0: rng.fp(), c1: fp_zero } : Fp2)
    } else if i % 3 == 1 {
      { c0: fp_zero, c1: rng.fp() }
    } else {
      rng.fp2()
    }
    let x0 = fp_to_big(a.c0)
    let x1 = fp_to_big(a.c1)
    // RFC 9380 section 4.1, m = 2
    let sign_0 = (x0 & tb_one) == tb_one
    let zero_0 = x0 == tb_zero
    let sign_1 = (x1 & tb_one) == tb_one
    assert_eq(fp2_sgn0(a), sign_0 || (zero_0 && sign_1))
    // Zcash: compare c1 first, then c0.
    let largest = if x1 == tb_zero { x0 > half } else { x1 > half }
    assert_eq(fp2_is_lex_largest(a), largest)
  }
}

///|
test "fp6: arithmetic against the reference model" {
  let rng : Rng = { s: 6006UL }
  for i = 0; i < 20; i = i + 1 {
    let a = rng.fp6()
    let b = rng.fp6()
    let ra = ref_of_fp12(fp12_of_fp6(a))
    let rb = ref_of_fp12(fp12_of_fp6(b))
    assert_eq(fp12_show(fp12_of_fp6(fp6_mul(a, b))), ref_show(ref_mul(ra, rb)))
    assert_eq(fp12_show(fp12_of_fp6(fp6_sq(a))), ref_show(ref_mul(ra, ra)))
    // v = w^2
    let v : Array[@bigint.BigInt] = Array::make(12, tb_zero)
    v[2] = tb_one
    assert_eq(fp12_show(fp12_of_fp6(fp6_mul_v(a))), ref_show(ref_mul(ra, v)))
    assert_true(fp6_eq(fp6_mul(a, fp6_inv(a)), fp6_one))
    assert_true(fp6_eq(fp6_add(fp6_sub(a, b), b), a))
    assert_true(fp6_is_zero(fp6_add(a, fp6_neg(a))))
    assert_true(
      fp6_eq(
        fp6_mul_sparse01(a, b.c0, b.c1),
        fp6_mul(a, { c0: b.c0, c1: b.c1, c2: fp2_zero }),
      ),
    )
  }
  assert_true(fp6_is_zero(fp6_inv(fp6_zero)))
  assert_true(fp6_eq(fp6_inv(fp6_one), fp6_one))
}

///|
test "fp12: arithmetic against the reference model" {
  let rng : Rng = { s: 1212UL }
  for i = 0; i < 20; i = i + 1 {
    let a = rng.fp12()
    let b = rng.fp12()
    let ra = ref_of_fp12(a)
    let rb = ref_of_fp12(b)
    assert_eq(fp12_show(fp12_mul(a, b)), ref_show(ref_mul(ra, rb)))
    assert_eq(fp12_show(fp12_sq(a)), ref_show(ref_mul(ra, ra)))
    assert_true(fp12_is_one(fp12_mul(a, fp12_inv(a))))
    // w itself
    let w : Array[@bigint.BigInt] = Array::make(12, tb_zero)
    w[1] = tb_one
    let w12 : Fp12 = { c0: fp6_zero, c1: fp6_one }
    assert_eq(fp12_show(fp12_mul(a, w12)), ref_show(ref_mul(ra, w)))
    // Sparse line product against the full product.
    let l0 = rng.fp2()
    let l1 = rng.fp2()
    let l2 = rng.fp2()
    let line : Fp12 = {
      c0: { c0: l0, c1: l1, c2: fp2_zero },
      c1: { c0: fp2_zero, c1: l2, c2: fp2_zero },
    }
    assert_true(fp12_eq(fp12_mul_line(a, l0, l1, l2), fp12_mul(a, line)))
  }
  assert_true(fp12_is_one(fp12_mul(fp12_one, fp12_one)))
  assert_true(fp12_is_one(fp12_inv(fp12_one)))
}

///|
test "fp12: Frobenius map and conjugation are power maps" {
  let rng : Rng = { s: 808UL }
  for i = 0; i < 2; i = i + 1 {
    let a = rng.fp12()
    assert_true(fp12_eq(fp12_frob(a), fp12_pow_big(a, tb_p)))
    let mut f6 = a
    for k = 0; k < 6; k = k + 1 {
      f6 = fp12_frob(f6)
    }
    assert_true(fp12_eq(f6, fp12_conj(a)))
    let mut f12 = f6
    for k = 0; k < 6; k = k + 1 {
      f12 = fp12_frob(f12)
    }
    assert_true(fp12_eq(f12, a))
  }
}

///|
test "final exponentiation is the cube of the (p^12 - 1) / r power" {
  let rng : Rng = { s: 2718UL }
  let r = scalar_r
  let mut p12 = tb_one
  for i = 0; i < 12; i = i + 1 {
    p12 = p12 * tb_p
  }
  assert_eq((p12 - tb_one) % r, tb_zero)
  let e = tb_int(3) * ((p12 - tb_one) / r)
  // The identity that the hard part uses.
  let x = tb_zero - @bigint.BigInt::from_uint64(BLS_X_ABS)
  let p2 = tb_p * tb_p
  let hard = (p2 * p2 - p2 + tb_one) / r
  assert_eq((p2 * p2 - p2 + tb_one) % r, tb_zero)
  assert_eq(
    tb_int(3) * hard,
    (x - tb_one) * (x - tb_one) * (x + tb_p) * (x * x + p2 - tb_one) + tb_int(3),
  )
  // r = x^4 - x^2 + 1 and p = (x - 1)^2 r / 3 + x
  assert_eq(r, x * x * x * x - x * x + tb_one)
  assert_eq(tb_p, (x - tb_one) * (x - tb_one) * r / tb_int(3) + x)
  let a = rng.fp12()
  let got = final_exp(a)
  assert_true(fp12_eq(got, fp12_pow_big(a, e)))
  // The result has an order that divides r.
  assert_true(fp12_is_one(fp12_pow_big(got, r)))
  assert_true(!fp12_is_one(got))
  // Cyclotomic squaring agrees with the plain squaring on the subgroup. The
  // output of the easy part is in the subgroup and has a large order.
  assert_true(fp12_eq(fp12_cyc_sq(got), fp12_sq(got)))
  for i = 0; i < 5; i = i + 1 {
    let f = rng.fp12()
    let t = fp12_mul(fp12_conj(f), fp12_inv(f))
    let m = fp12_mul(fp12_frob(fp12_frob(t)), t)
    assert_true(fp12_eq(fp12_cyc_sq(m), fp12_sq(m)))
    assert_true(fp12_is_one(fp12_mul(m, fp12_conj(m))))
    // The function is not a squaring outside the subgroup.
    assert_true(!fp12_eq(fp12_cyc_sq(f), fp12_sq(f)))
  }
  assert_true(fp12_is_one(fp12_cyc_sq(fp12_one)))
  assert_true(
    fp12_eq(
      fp12_cyc_exp_x(got),
      fp12_inv(fp12_pow_big(got, @bigint.BigInt::from_uint64(BLS_X_ABS))),
    ),
  )
}
