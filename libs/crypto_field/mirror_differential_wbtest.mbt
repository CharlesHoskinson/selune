///|
/// B2 Differential & Invariant Verification Suite (`libs/crypto_field/`):
/// Tests production `fe9_secp_*`, `fe9_p256_*`, and CIOS `mont_*` on critical edge inputs
/// (`0`, `1`, `p-1`, `p`, `n/2`, `n/2+1`, maximal 29-bit and 32-bit limbs) against exact
/// `@bigint.BigInt` arithmetic and mathematical invariants:
/// - `a op b mod p` agreement for all ops (`add`, `sub`, `neg`, `dbl`, `mul`, `sqr`, `mul3/8/21/small`)
/// - `(a * a^-1) mod p == 1` for both `inv_ct` and `inv_public`
/// - Strict canonical output invariants (`l0..l7 < 2^29`, `l8 < 2^24`, value `< p`)
/// - CIOS Montgomery `t8 <= 1` pass-by-pass bound and `a * b * R^{-1} mod m` agreement.

///|
fn b2_bi_mod(x : @bigint.BigInt, m : @bigint.BigInt) -> @bigint.BigInt {
  let r = x % m
  if r < @bigint.BigInt::from_int(0) {
    r + m
  } else {
    r
  }
}

///|
fn b2_assert_fe9_secp_canon(
  fe : Fe9Secp256k1,
  p_bi : @bigint.BigInt,
) -> @bigint.BigInt raise {
  for i = 0; i < 8; i = i + 1 {
    assert_true(fe.limbs[i] <= FE9_M29)
  }
  assert_true(fe.limbs[8] <= FE9_M24)
  let bi = u256_to_bi(fe9_secp_to_u256(fe))
  assert_true(bi < p_bi)
  bi
}

///|
fn b2_assert_fe9_p256_canon(
  fe : Fe9P256,
  p_bi : @bigint.BigInt,
) -> @bigint.BigInt raise {
  for i = 0; i < 8; i = i + 1 {
    assert_true(fe.limbs[i] <= FE9_M29)
  }
  assert_true(fe.limbs[8] <= FE9_M24)
  let bi = u256_to_bi(fe9_p256_to_u256(fe))
  assert_true(bi < p_bi)
  bi
}

///|
/// Instrumented 8x32 CIOS mirror asserting the exact `t8 <= 1` and `acc < 2*m` bounds
/// on every pass, and returning the resulting `U256` to diff against production `mont_mul_u256`.
fn b2_cios_instrumented(
  a : @core.U256,
  b : @core.U256,
  m : @core.U256,
  m0inv : UInt64,
) -> @core.U256 raise {
  let mask32 = 0xFFFF_FFFFUL
  let m0inv32 = m0inv & mask32
  let b0 = b.l0 & mask32
  let b1 = b.l0 >> 32
  let b2 = b.l1 & mask32
  let b3 = b.l1 >> 32
  let b4 = b.l2 & mask32
  let b5 = b.l2 >> 32
  let b6 = b.l3 & mask32
  let b7 = b.l3 >> 32
  let m0 = m.l0 & mask32
  let m1 = m.l0 >> 32
  let m2 = m.l1 & mask32
  let m3 = m.l1 >> 32
  let m4 = m.l2 & mask32
  let m5 = m.l2 >> 32
  let m6 = m.l3 & mask32
  let m7 = m.l3 >> 32

  let mut t0 = 0UL
  let mut t1 = 0UL
  let mut t2 = 0UL
  let mut t3 = 0UL
  let mut t4 = 0UL
  let mut t5 = 0UL
  let mut t6 = 0UL
  let mut t7 = 0UL
  let mut t8 = 0UL

  for pass = 0; pass < 8; pass = pass + 1 {
    assert_true(t8 <= 1UL)
    let ai = match pass {
      0 => a.l0 & mask32
      1 => a.l0 >> 32
      2 => a.l1 & mask32
      3 => a.l1 >> 32
      4 => a.l2 & mask32
      5 => a.l2 >> 32
      6 => a.l3 & mask32
      _ => a.l3 >> 32
    }
    let p0 = t0 + ai * b0
    let p1 = t1 + ai * b1 + (p0 >> 32)
    let p2 = t2 + ai * b2 + (p1 >> 32)
    let p3 = t3 + ai * b3 + (p2 >> 32)
    let p4 = t4 + ai * b4 + (p3 >> 32)
    let p5 = t5 + ai * b5 + (p4 >> 32)
    let p6 = t6 + ai * b6 + (p5 >> 32)
    let p7 = t7 + ai * b7 + (p6 >> 32)
    let p8 = t8 + (p7 >> 32)
    assert_true(p8 <= (1UL << 32))

    let u0 = p0 & mask32
    let u1 = p1 & mask32
    let u2 = p2 & mask32
    let u3 = p3 & mask32
    let u4 = p4 & mask32
    let u5 = p5 & mask32
    let u6 = p6 & mask32
    let u7 = p7 & mask32
    let u8 = p8 & mask32
    let u9 = p8 >> 32
    assert_true(u9 <= 1UL)

    let q = (u0 * m0inv32) & mask32
    let r0 = u0 + q * m0
    assert_eq(r0 & mask32, 0UL)
    let r1 = u1 + q * m1 + (r0 >> 32)
    let r2 = u2 + q * m2 + (r1 >> 32)
    let r3 = u3 + q * m3 + (r2 >> 32)
    let r4 = u4 + q * m4 + (r3 >> 32)
    let r5 = u5 + q * m5 + (r4 >> 32)
    let r6 = u6 + q * m6 + (r5 >> 32)
    let r7 = u7 + q * m7 + (r6 >> 32)
    let r8 = u8 + (r7 >> 32)

    t0 = r1 & mask32
    t1 = r2 & mask32
    t2 = r3 & mask32
    t3 = r4 & mask32
    t4 = r5 & mask32
    t5 = r6 & mask32
    t6 = r7 & mask32
    t7 = r8 & mask32
    t8 = u9 + (r8 >> 32)
    assert_true(t8 <= 1UL)
  }

  let l0 = t0 | (t1 << 32)
  let l1 = t2 | (t3 << 32)
  let l2 = t4 | (t5 << 32)
  let l3 = t6 | (t7 << 32)
  let acc_u256 = @core.U256::from_limbs(l0, l1, l2, l3)
  let b256 = @bigint.BigInt::from_int(1) << 256
  let acc_bi = u256_to_bi(acc_u256) + @bigint.BigInt::from_uint64(t8) * b256
  let m_bi = u256_to_bi(m)
  assert_true(acc_bi < m_bi + m_bi)

  let sub = acc_u256.sbb(m, 0UL)
  let do_sub = t8 | (1UL ^ sub.borrow)
  let mask = 0UL - do_sub
  @core.U256::from_limbs(
    l0 ^ (mask & (l0 ^ sub.value.l0)),
    l1 ^ (mask & (l1 ^ sub.value.l1)),
    l2 ^ (mask & (l2 ^ sub.value.l2)),
    l3 ^ (mask & (l3 ^ sub.value.l3)),
  )
}

///|
test "B2: fe9_secp_* differential & canonical invariants on critical edge inputs" {
  let p = secp256k1_p()
  let p_bi = u256_to_bi(p)
  let n = secp256k1_n()
  let half_n = secp256k1_half_n()
  let one = @core.U256::one()
  let max_u256 = @core.U256::from_limbs(
    0xFFFF_FFFF_FFFF_FFFFUL,
    0xFFFF_FFFF_FFFF_FFFFUL,
    0xFFFF_FFFF_FFFF_FFFFUL,
    0xFFFF_FFFF_FFFF_FFFFUL,
  )

  let raw_edges : Array[@core.U256] = [
    @core.U256::zero(),
    one,
    @core.U256::from_u64(2UL),
    @core.U256::from_u64(3UL),
    @core.U256::from_u64(7UL),
    @core.U256::from_u64(21UL),
    @core.U256::from_u64(977UL),
    @core.U256::from_u64(0x1FFF_FFFFUL), // max 29-bit limb
    @core.U256::from_u64(0xFFFF_FFFFUL), // max 32-bit limb
    @core.U256::from_u64(SECP256K1_P_C), // 2^32 + 977
    @core.U256::from_u64(0xFFFF_FFFF_FFFF_FFFFUL),
    half_n,
    half_n.adc(one, 0UL).value, // n/2 + 1
    n.sbb(one, 0UL).value, // n - 1
    n,
    p.sbb(@core.U256::from_u64(SECP256K1_P_C), 0UL).value,
    p.sbb(@core.U256::from_u64(2UL), 0UL).value, // p - 2
    p.sbb(one, 0UL).value, // p - 1
    p, // exact modulus -> reduces to 0
    p.adc(one, 0UL).value, // p + 1 -> reduces to 1
    max_u256, // 2^256 - 1 -> reduces to 2^32 + 976
    @core.U256::from_limbs(
      0xFFFF_FFFF_FFFF_FFFFUL,
      0xFFFF_FFFF_FFFF_FFFFUL,
      0xFFFF_FFFF_FFFF_FFFFUL,
      0x7FFF_FFFF_FFFF_FFFFUL,
    ),
    @core.U256::from_limbs(0UL, 0UL, 0UL, 0x8000_0000_0000_0000UL),
  ]

  // Build Fe9Secp256k1 edge array including maximal 9x29-bit raw limbs (2^261 - 1)
  let fes : Array[Fe9Secp256k1] = []
  let bis : Array[@bigint.BigInt] = []
  for u in raw_edges {
    let fe = fe9_secp_zero()
    fe9_secp_from_u256(fe, u)
    let got_bi = b2_assert_fe9_secp_canon(fe, p_bi)
    let exp_bi = b2_bi_mod(u256_to_bi(u), p_bi)
    assert_eq(got_bi, exp_bi)
    fes.push(fe)
    bis.push(exp_bi)
  }

  // Raw maximal 29-bit limbs: [2^29 - 1; 9] == 2^261 - 1
  let max29_limbs : FixedArray[UInt64] = FixedArray::make(9, FE9_M29)
  let fe_max29 = fe9_secp_from_raw_limbs(max29_limbs).unwrap()
  let bi_max29_exp = b2_bi_mod(
    (@bigint.BigInt::from_int(1) << 261) - @bigint.BigInt::from_int(1),
    p_bi,
  )
  assert_eq(b2_assert_fe9_secp_canon(fe_max29, p_bi), bi_max29_exp)
  fes.push(fe_max29)
  bis.push(bi_max29_exp)

  // Raw limbs with max 29-bit low limbs and max 24-bit top limb == 2^256 - 1
  let max256_limbs : FixedArray[UInt64] = [
    FE9_M29, FE9_M29, FE9_M29, FE9_M29, FE9_M29, FE9_M29, FE9_M29, FE9_M29, FE9_M24,
  ]
  let fe_max256 = fe9_secp_from_raw_limbs(max256_limbs).unwrap()
  let bi_max256_exp = b2_bi_mod(
    (@bigint.BigInt::from_int(1) << 256) - @bigint.BigInt::from_int(1),
    p_bi,
  )
  assert_eq(b2_assert_fe9_secp_canon(fe_max256, p_bi), bi_max256_exp)
  fes.push(fe_max256)
  bis.push(bi_max256_exp)

  // Reject out-of-range raw limbs (>= 2^29) and bad lengths
  let bad_limb = FixedArray::make(9, FE9_M29)
  bad_limb[4] = FE9_M29 + 1UL
  assert_true(fe9_secp_from_raw_limbs(bad_limb) is None)
  assert_true(fe9_secp_from_raw_limbs(FixedArray::make(8, 0UL)) is None)
  assert_true(fe9_secp_from_raw_limbs(FixedArray::make(10, 0UL)) is None)

  let out = fe9_secp_zero()
  let inv_c = fe9_secp_zero()
  let inv_p = fe9_secp_zero()
  let prod = fe9_secp_zero()
  let sq = fe9_secp_zero()
  let count = fes.length()
  let zero_bi = @bigint.BigInt::from_int(0)
  let one_bi = @bigint.BigInt::from_int(1)

  // All unary ops & inversion on every edge element
  for i = 0; i < count; i = i + 1 {
    let a = fes[i]
    let ab = bis[i]

    fe9_secp_neg(out, a)
    assert_eq(b2_assert_fe9_secp_canon(out, p_bi), b2_bi_mod(p_bi - ab, p_bi))

    fe9_secp_dbl(out, a)
    assert_eq(b2_assert_fe9_secp_canon(out, p_bi), b2_bi_mod(ab + ab, p_bi))

    fe9_secp_sqr(out, a)
    assert_eq(b2_assert_fe9_secp_canon(out, p_bi), b2_bi_mod(ab * ab, p_bi))

    fe9_secp_mul3(out, a)
    assert_eq(
      b2_assert_fe9_secp_canon(out, p_bi),
      b2_bi_mod(ab * @bigint.BigInt::from_int(3), p_bi),
    )

    fe9_secp_mul8(out, a)
    assert_eq(
      b2_assert_fe9_secp_canon(out, p_bi),
      b2_bi_mod(ab * @bigint.BigInt::from_int(8), p_bi),
    )

    fe9_secp_mul21(out, a)
    assert_eq(
      b2_assert_fe9_secp_canon(out, p_bi),
      b2_bi_mod(ab * @bigint.BigInt::from_int(21), p_bi),
    )

    for k in [0UL, 1UL, 6UL, 21UL, 63UL] {
      fe9_secp_mul_small_ct(out, a, k)
      assert_eq(
        b2_assert_fe9_secp_canon(out, p_bi),
        b2_bi_mod(ab * @bigint.BigInt::from_uint64(k), p_bi),
      )
    }

    for k in [0UL, 64UL, 65UL, 977UL, 0xFFFF_FFFFUL, 0xFFFF_FFFF_FFFF_FFFFUL] {
      fe9_secp_mul_small(out, a, k)
      assert_eq(
        b2_assert_fe9_secp_canon(out, p_bi),
        b2_bi_mod(ab * @bigint.BigInt::from_uint64(k), p_bi),
      )
    }

    // Inversion invariants: inv_ct == inv_public, and a * a^-1 == 1 mod p (or 0 for 0)
    fe9_secp_inv_ct(inv_c, a)
    fe9_secp_inv_public(inv_p, a)
    let inv_c_bi = b2_assert_fe9_secp_canon(inv_c, p_bi)
    let inv_p_bi = b2_assert_fe9_secp_canon(inv_p, p_bi)
    assert_eq(inv_c_bi, inv_p_bi)
    assert_true(fe9_secp_eq(inv_c, inv_p))
    if ab == zero_bi {
      assert_eq(inv_c_bi, zero_bi)
    } else {
      fe9_secp_mul(prod, a, inv_c)
      assert_eq(b2_assert_fe9_secp_canon(prod, p_bi), one_bi)
    }

    // Square-root consistency
    if fe9_secp_sqrt_opt(sq, a) {
      let sq_bi = b2_assert_fe9_secp_canon(sq, p_bi)
      assert_eq(b2_bi_mod(sq_bi * sq_bi, p_bi), ab)
    }
  }

  // All pairwise binary ops (add, sub, mul) across the full edge matrix
  for i = 0; i < count; i = i + 1 {
    for j = 0; j < count; j = j + 1 {
      let a = fes[i]
      let b = fes[j]
      let ab = bis[i]
      let bb = bis[j]

      fe9_secp_add(out, a, b)
      assert_eq(b2_assert_fe9_secp_canon(out, p_bi), b2_bi_mod(ab + bb, p_bi))

      fe9_secp_sub(out, a, b)
      assert_eq(
        b2_assert_fe9_secp_canon(out, p_bi),
        b2_bi_mod(ab - bb + p_bi, p_bi),
      )

      fe9_secp_mul(out, a, b)
      assert_eq(b2_assert_fe9_secp_canon(out, p_bi), b2_bi_mod(ab * bb, p_bi))
    }
  }
}

///|
test "B2: fe9_p256_* differential & canonical invariants on critical edge inputs" {
  let p = p256_p()
  let p_bi = u256_to_bi(p)
  let n = p256_n()
  let half_n = p256_half_n()
  let one = @core.U256::one()
  let max_u256 = @core.U256::from_limbs(
    0xFFFF_FFFF_FFFF_FFFFUL,
    0xFFFF_FFFF_FFFF_FFFFUL,
    0xFFFF_FFFF_FFFF_FFFFUL,
    0xFFFF_FFFF_FFFF_FFFFUL,
  )

  let raw_edges : Array[@core.U256] = [
    @core.U256::zero(),
    one,
    @core.U256::from_u64(2UL),
    @core.U256::from_u64(3UL),
    @core.U256::from_u64(0x1FFF_FFFFUL),
    @core.U256::from_u64(0xFFFF_FFFFUL),
    @core.U256::from_u64(0xFFFF_FFFF_FFFF_FFFFUL),
    @core.U256::from_limbs(0UL, 0x0000_0001_0000_0000UL, 0UL, 0UL), // 2^96
    @core.U256::from_limbs(
      0xFFFF_FFFF_FFFF_FFFFUL,
      0x0000_0000_FFFF_FFFFUL,
      0UL,
      0UL,
    ), // 2^96 - 1
    @core.U256::from_limbs(0UL, 0UL, 0UL, 0x0000_0001_0000_0000UL), // 2^224
    @core.U256::from_limbs(
      0xFFFF_FFFF_FFFF_FFFFUL,
      0xFFFF_FFFF_FFFF_FFFFUL,
      0xFFFF_FFFF_FFFF_FFFFUL,
      0x0000_0000_FFFF_FFFFUL,
    ), // 2^224 - 1
    half_n,
    half_n.adc(one, 0UL).value, // n/2 + 1
    n.sbb(one, 0UL).value, // n - 1
    n,
    p.sbb(@core.U256::from_u64(2UL), 0UL).value, // p - 2
    p.sbb(one, 0UL).value, // p - 1
    p, // exact modulus -> 0
    p.adc(one, 0UL).value, // p + 1 -> 1
    max_u256, // 2^256 - 1
    @core.U256::from_limbs(0UL, 0UL, 0UL, 0x8000_0000_0000_0000UL),
  ]

  let fes : Array[Fe9P256] = []
  let bis : Array[@bigint.BigInt] = []
  for u in raw_edges {
    let fe = fe9_p256_zero()
    fe9_p256_from_u256(fe, u)
    let got_bi = b2_assert_fe9_p256_canon(fe, p_bi)
    let exp_bi = b2_bi_mod(u256_to_bi(u), p_bi)
    assert_eq(got_bi, exp_bi)
    fes.push(fe)
    bis.push(exp_bi)
  }

  // Raw maximal 29-bit limbs: [2^29 - 1; 9] == 2^261 - 1
  let max29_limbs : FixedArray[UInt64] = FixedArray::make(9, FE9_M29)
  let fe_max29 = fe9_p256_from_raw_limbs(max29_limbs).unwrap()
  let bi_max29_exp = b2_bi_mod(
    (@bigint.BigInt::from_int(1) << 261) - @bigint.BigInt::from_int(1),
    p_bi,
  )
  assert_eq(b2_assert_fe9_p256_canon(fe_max29, p_bi), bi_max29_exp)
  fes.push(fe_max29)
  bis.push(bi_max29_exp)

  // Raw limbs with max 29-bit low limbs and max 24-bit top limb == 2^256 - 1
  let max256_limbs : FixedArray[UInt64] = [
    FE9_M29, FE9_M29, FE9_M29, FE9_M29, FE9_M29, FE9_M29, FE9_M29, FE9_M29, FE9_M24,
  ]
  let fe_max256 = fe9_p256_from_raw_limbs(max256_limbs).unwrap()
  let bi_max256_exp = b2_bi_mod(
    (@bigint.BigInt::from_int(1) << 256) - @bigint.BigInt::from_int(1),
    p_bi,
  )
  assert_eq(b2_assert_fe9_p256_canon(fe_max256, p_bi), bi_max256_exp)
  fes.push(fe_max256)
  bis.push(bi_max256_exp)

  // Reject invalid raw limbs
  let bad_limb = FixedArray::make(9, FE9_M29)
  bad_limb[8] = FE9_M29 + 1UL
  assert_true(fe9_p256_from_raw_limbs(bad_limb) is None)
  assert_true(fe9_p256_from_raw_limbs(FixedArray::make(8, 0UL)) is None)

  let out = fe9_p256_zero()
  let inv_c = fe9_p256_zero()
  let inv_p = fe9_p256_zero()
  let prod = fe9_p256_zero()
  let sq = fe9_p256_zero()
  let count = fes.length()
  let zero_bi = @bigint.BigInt::from_int(0)
  let one_bi = @bigint.BigInt::from_int(1)

  for i = 0; i < count; i = i + 1 {
    let a = fes[i]
    let ab = bis[i]

    fe9_p256_neg(out, a)
    assert_eq(b2_assert_fe9_p256_canon(out, p_bi), b2_bi_mod(p_bi - ab, p_bi))

    fe9_p256_dbl(out, a)
    assert_eq(b2_assert_fe9_p256_canon(out, p_bi), b2_bi_mod(ab + ab, p_bi))

    fe9_p256_mul3(out, a)
    assert_eq(
      b2_assert_fe9_p256_canon(out, p_bi),
      b2_bi_mod(ab * @bigint.BigInt::from_int(3), p_bi),
    )

    fe9_p256_sqr(out, a)
    assert_eq(b2_assert_fe9_p256_canon(out, p_bi), b2_bi_mod(ab * ab, p_bi))

    fe9_p256_inv_ct(inv_c, a)
    fe9_p256_inv_public(inv_p, a)
    let inv_c_bi = b2_assert_fe9_p256_canon(inv_c, p_bi)
    let inv_p_bi = b2_assert_fe9_p256_canon(inv_p, p_bi)
    assert_eq(inv_c_bi, inv_p_bi)
    assert_true(fe9_p256_eq(inv_c, inv_p))
    if ab == zero_bi {
      assert_eq(inv_c_bi, zero_bi)
    } else {
      fe9_p256_mul(prod, a, inv_c)
      assert_eq(b2_assert_fe9_p256_canon(prod, p_bi), one_bi)
    }

    if fe9_p256_sqrt_opt(sq, a) {
      let sq_bi = b2_assert_fe9_p256_canon(sq, p_bi)
      assert_eq(b2_bi_mod(sq_bi * sq_bi, p_bi), ab)
    }
  }

  for i = 0; i < count; i = i + 1 {
    for j = 0; j < count; j = j + 1 {
      let a = fes[i]
      let b = fes[j]
      let ab = bis[i]
      let bb = bis[j]

      fe9_p256_add(out, a, b)
      assert_eq(b2_assert_fe9_p256_canon(out, p_bi), b2_bi_mod(ab + bb, p_bi))

      fe9_p256_sub(out, a, b)
      assert_eq(
        b2_assert_fe9_p256_canon(out, p_bi),
        b2_bi_mod(ab - bb + p_bi, p_bi),
      )

      fe9_p256_mul(out, a, b)
      assert_eq(b2_assert_fe9_p256_canon(out, p_bi), b2_bi_mod(ab * bb, p_bi))
    }
  }
}

///|
test "B2: CIOS mont_* differential, t8 <= 1 invariant, and low-S edges on P-256 p/n and secp256k1 n" {
  let one = @core.U256::one()
  let b256 = @bigint.BigInt::from_int(1) << 256
  let max_u256 = @core.U256::from_limbs(
    0xFFFF_FFFF_FFFF_FFFFUL,
    0xFFFF_FFFF_FFFF_FFFFUL,
    0xFFFF_FFFF_FFFF_FFFFUL,
    0xFFFF_FFFF_FFFF_FFFFUL,
  )

  // Three Montgomery domains used in production:
  // 1) P-256 base prime p
  // 2) P-256 scalar order n
  // 3) secp256k1 scalar order n (used inside eval_chain_fn_secp256k1)
  let domains : Array[
    (@core.U256, @core.U256, @core.U256, UInt64, @core.U256),
  ] = [
    (
      p256_p(),
      p256_p_mont_r(),
      p256_p_mont_r2(),
      P256_P_M0INV,
      p256_half_n(),
    ),
    (
      p256_n(),
      p256_n_mont_r(),
      p256_n_mont_r2(),
      P256_N_M0INV,
      p256_half_n(),
    ),
    (
      secp256k1_n(),
      secp256k1_n_c(),
      k_secp256k1_n_mont_r2,
      k_secp256k1_n_m0inv,
      secp256k1_half_n(),
    ),
  ]

  for dom in domains {
    let (m, r_mod, r2_mod, m0inv, half_m) = dom
    let m_bi = u256_to_bi(m)
    assert_eq(u256_to_bi(r_mod), b2_bi_mod(b256, m_bi))
    assert_eq(u256_to_bi(r2_mod), b2_bi_mod(b256 * b256, m_bi))
    // Verify -m^{-1} mod 2^64 relation: (m.l0 * m0inv) == 0xFFFF_FFFF_FFFF_FFFFUL
    assert_eq(m.l0 * m0inv, 0xFFFF_FFFF_FFFF_FFFFUL)

    let edges : Array[@core.U256] = [
      @core.U256::zero(),
      one,
      @core.U256::from_u64(2UL),
      @core.U256::from_u64(0xFFFF_FFFFUL), // max 32-bit limb
      @core.U256::from_u64(0xFFFF_FFFF_FFFF_FFFFUL), // max 64-bit limb
      @core.U256::from_limbs(
        0xFFFF_FFFF_FFFF_FFFFUL,
        0xFFFF_FFFF_FFFF_FFFFUL,
        0UL,
        0UL,
      ),
      @core.U256::from_limbs(
        0xFFFF_FFFF_FFFF_FFFFUL,
        0xFFFF_FFFF_FFFF_FFFFUL,
        0xFFFF_FFFF_FFFF_FFFFUL,
        0UL,
      ),
      half_m,
      half_m.adc(one, 0UL).value,
      r_mod,
      r2_mod,
      m.sbb(@core.U256::from_u64(2UL), 0UL).value, // m - 2
      m.sbb(one, 0UL).value, // m - 1 (maximizes CIOS carry & t8!)
    ]

    let count = edges.length()
    for i = 0; i < count; i = i + 1 {
      let a = edges[i]
      assert_true(u256_to_bi(a) < m_bi)
      let am = mont_from_normal(a, r2_mod, m, m0inv)
      assert_true(u256_to_bi(am) < m_bi)
      assert_eq(u256_to_bi(am), b2_bi_mod(u256_to_bi(a) * b256, m_bi))
      assert_eq(mont_to_normal(am, m, m0inv), a)

      for j = 0; j < count; j = j + 1 {
        let b = edges[j]
        // Direct CIOS on canonical inputs checking t8 <= 1 on every pass
        let prod_raw = mont_mul_u256(a, b, m, m0inv)
        let prod_inst = b2_cios_instrumented(a, b, m, m0inv)
        assert_eq(prod_raw, prod_inst)
        assert_true(u256_to_bi(prod_raw) < m_bi)
        // Montgomery multiplication property: prod_raw * R == a * b mod m
        assert_eq(
          b2_bi_mod(u256_to_bi(prod_raw) * b256, m_bi),
          b2_bi_mod(u256_to_bi(a) * u256_to_bi(b), m_bi),
        )

        // Full Montgomery domain multiply round-trip: (a*R)*(b*R)*R^{-1} -> normal == a*b mod m
        let bm = mont_from_normal(b, r2_mod, m, m0inv)
        let abm = mont_mul_u256(am, bm, m, m0inv)
        assert_eq(abm, b2_cios_instrumented(am, bm, m, m0inv))
        let ab_norm = mont_to_normal(abm, m, m0inv)
        assert_eq(
          u256_to_bi(ab_norm),
          b2_bi_mod(u256_to_bi(a) * u256_to_bi(b), m_bi),
        )
      }
    }

    // Total U512 Montgomery reducer on extremal 512-bit inputs
    let u512_edges : Array[@core.U512] = [
      { lo: @core.U256::zero(), hi: @core.U256::zero() },
      { lo: m.sbb(one, 0UL).value, hi: @core.U256::zero() },
      { lo: m, hi: @core.U256::zero() },
      { lo: max_u256, hi: @core.U256::zero() },
      { lo: @core.U256::zero(), hi: one },
      { lo: m.sbb(one, 0UL).value, hi: m.sbb(one, 0UL).value },
      { lo: m, hi: m },
      { lo: max_u256, hi: max_u256 },
    ]
    for x512 in u512_edges {
      let red_mont = mont_reduce_u512_total(x512, r2_mod, m, m0inv)
      assert_true(u256_to_bi(red_mont) < m_bi)
      let red_norm = mont_to_normal(red_mont, m, m0inv)
      assert_eq(u256_to_bi(red_norm), b2_bi_mod(u512_to_bi(x512), m_bi))
    }
  }

  // Exact low-S boundaries (n/2, n/2 + 1, 1, n - 1) on both curves
  let k1_half = NonZeroScalarSecp256k1::from_u256_checked(secp256k1_half_n()).unwrap()
  let k1_high = NonZeroScalarSecp256k1::from_u256_checked(
    secp256k1_half_n().adc(one, 0UL).value,
  ).unwrap()
  assert_true(is_low_s_secp256k1(k1_half))
  assert_false(is_low_s_secp256k1(k1_high))
  let (k1_norm_half, k1_flip_half) = normalize_low_s_secp256k1(k1_half)
  assert_eq(k1_norm_half, k1_half)
  assert_false(k1_flip_half)
  let (k1_norm_high, k1_flip_high) = normalize_low_s_secp256k1(k1_high)
  assert_eq(k1_norm_high, k1_half)
  assert_true(k1_flip_high)

  let p2_half = NonZeroScalarP256::from_u256_checked(p256_half_n()).unwrap()
  let p2_high = NonZeroScalarP256::from_u256_checked(
    p256_half_n().adc(one, 0UL).value,
  ).unwrap()
  assert_true(is_low_s_p256(p2_half))
  assert_false(is_low_s_p256(p2_high))
  let (p2_norm_half, p2_flip_half) = normalize_low_s_p256(p2_half)
  assert_eq(p2_norm_half, p2_half)
  assert_false(p2_flip_half)
  let (p2_norm_high, p2_flip_high) = normalize_low_s_p256(p2_high)
  assert_eq(p2_norm_high, p2_half)
  assert_true(p2_flip_high)
}
