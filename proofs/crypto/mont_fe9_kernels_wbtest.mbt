///|
/// Whitebox tests cross-checking every pure-MoonBit mirror kernel and `moon prove`
/// SMT kernel in `proofs/crypto/mont_fe9_kernels.mbt` against exact `BigInt`
/// reference arithmetic on edge values (`0`, `1`, `p-1`, `2^256-1`, `2^512-1`)
/// and carry/borrow saturation corners across all 4 targets.

///|
fn spec_u256_to_bi(x : SpecU256) -> BigInt {
  let b64 = BigInt::from_int(1) << 64
  let b128 = BigInt::from_int(1) << 128
  let b192 = BigInt::from_int(1) << 192
  BigInt::from_uint64(x.l0) +
  BigInt::from_uint64(x.l1) * b64 +
  BigInt::from_uint64(x.l2) * b128 +
  BigInt::from_uint64(x.l3) * b192
}

///|
fn spec_u512_to_bi(x : SpecU512) -> BigInt {
  let b256 = BigInt::from_int(1) << 256
  spec_u256_to_bi(x.lo) + spec_u256_to_bi(x.hi) * b256
}

///|
fn spec_fe9_secp_to_bi(a : SpecFe9Secp256k1) -> BigInt {
  BigInt::from_uint64(a.l0) +
  (BigInt::from_uint64(a.l1) << 29) +
  (BigInt::from_uint64(a.l2) << 58) +
  (BigInt::from_uint64(a.l3) << 87) +
  (BigInt::from_uint64(a.l4) << 116) +
  (BigInt::from_uint64(a.l5) << 145) +
  (BigInt::from_uint64(a.l6) << 174) +
  (BigInt::from_uint64(a.l7) << 203) +
  (BigInt::from_uint64(a.l8) << 232)
}

///|
fn spec_fe9_p256_to_bi(a : SpecFe9P256) -> BigInt {
  BigInt::from_uint64(a.l0) +
  (BigInt::from_uint64(a.l1) << 29) +
  (BigInt::from_uint64(a.l2) << 58) +
  (BigInt::from_uint64(a.l3) << 87) +
  (BigInt::from_uint64(a.l4) << 116) +
  (BigInt::from_uint64(a.l5) << 145) +
  (BigInt::from_uint64(a.l6) << 174) +
  (BigInt::from_uint64(a.l7) << 203) +
  (BigInt::from_uint64(a.l8) << 232)
}

///|
fn d17_to_bi(d : FixedArray[UInt64]) -> BigInt {
  let mut acc = BigInt::from_int(0)
  for i = 0; i < 17; i = i + 1 {
    acc = acc + (BigInt::from_uint64(d[i]) << (29 * i))
  }
  acc
}

///|
fn assert_fe9_secp_canonical(x : SpecFe9Secp256k1, p_bi : BigInt) -> Unit raise {
  assert_true(x.l0 < (1UL << 29))
  assert_true(x.l1 < (1UL << 29))
  assert_true(x.l2 < (1UL << 29))
  assert_true(x.l3 < (1UL << 29))
  assert_true(x.l4 < (1UL << 29))
  assert_true(x.l5 < (1UL << 29))
  assert_true(x.l6 < (1UL << 29))
  assert_true(x.l7 < (1UL << 29))
  assert_true(x.l8 < (1UL << 24))
  let x_bi = spec_fe9_secp_to_bi(x)
  assert_true(x_bi >= BigInt::from_int(0))
  assert_true(x_bi < p_bi)
  assert_eq(spec_u256_to_bi(spec_fe9_secp_to_u256(x)), x_bi)
}

///|
fn assert_fe9_p256_canonical(x : SpecFe9P256, p_bi : BigInt) -> Unit raise {
  assert_true(x.l0 < (1UL << 29))
  assert_true(x.l1 < (1UL << 29))
  assert_true(x.l2 < (1UL << 29))
  assert_true(x.l3 < (1UL << 29))
  assert_true(x.l4 < (1UL << 29))
  assert_true(x.l5 < (1UL << 29))
  assert_true(x.l6 < (1UL << 29))
  assert_true(x.l7 < (1UL << 29))
  assert_true(x.l8 < (1UL << 24))
  let x_bi = spec_fe9_p256_to_bi(x)
  assert_true(x_bi >= BigInt::from_int(0))
  assert_true(x_bi < p_bi)
  assert_eq(spec_u256_to_bi(spec_fe9_p256_to_u256(x)), x_bi)
}

///|
fn spec_u256_sub1(x : SpecU256) -> SpecU256 {
  let d0 = x.l0 - 1UL
  let b0 = if x.l0 == 0UL { 1UL } else { 0UL }
  let d1 = x.l1 - b0
  let b1 = if x.l1 < b0 { 1UL } else { 0UL }
  let d2 = x.l2 - b1
  let b2 = if x.l2 < b1 { 1UL } else { 0UL }
  let d3 = x.l3 - b2
  { l0: d0, l1: d1, l2: d2, l3: d3 }
}

///|
fn spec_u256_add1(x : SpecU256) -> SpecU256 {
  let s0 = x.l0 + 1UL
  let c0 = if s0 == 0UL { 1UL } else { 0UL }
  let s1 = x.l1 + c0
  let c1 = if s1 < x.l1 { 1UL } else { 0UL }
  let s2 = x.l2 + c1
  let c2 = if s2 < x.l2 { 1UL } else { 0UL }
  let s3 = x.l3 + c2
  { l0: s0, l1: s1, l2: s2, l3: s3 }
}

///|
fn spec_u256_max() -> SpecU256 {
  {
    l0: 0xFFFF_FFFF_FFFF_FFFFUL,
    l1: 0xFFFF_FFFF_FFFF_FFFFUL,
    l2: 0xFFFF_FFFF_FFFF_FFFFUL,
    l3: 0xFFFF_FFFF_FFFF_FFFFUL,
  }
}

///|
test "mont_fe9_proved_smt_bounds_boundaries" {
  // 1. 9x29 schoolbook bound (29-bit canonical & 30-bit saturation max)
  assert_eq(fe9_secp256k1_schoolbook_max_bound(0UL, 0UL), 0UL)
  assert_eq(
    fe9_secp256k1_schoolbook_max_bound(0x1FFF_FFFFUL, 0x1FFF_FFFFUL),
    2594073375701729289UL,
  )
  assert_eq(
    fe9_secp256k1_schoolbook_max_bound(0x3FFF_FFFFUL, 0x3FFF_FFFFUL),
    10376293522134269961UL,
  )

  // 2. Stage-2 secp256k1 2^261 fold step max bound
  assert_eq(fe9_secp256k1_fold261_step_bound(0UL, 0UL, 0UL, 0UL), 0UL)
  assert_eq(
    fe9_secp256k1_fold261_step_bound(
      0x1FFF_FFFFUL, 0x1FFF_FFFFUL, 0x1FFF_FFFFUL, 65535UL,
    ),
    16922708051166UL,
  )

  // 3. P-256 Solinas signed column envelope
  assert_eq(fe9_p256_solinas_col_bound(7L, 6L, 0L), (-25769803770L, 30064771065L))
  assert_eq(fe9_p256_solinas_col_bound(7L, 6L, -6L), (-25769803776L, 30064771059L))
  assert_eq(fe9_p256_solinas_col_bound(7L, 6L, 7L), (-25769803763L, 30064771072L))

  // 4. 8x32 CIOS inner MAC exact tight 2^64 - 1 bound
  assert_eq(
    mont_cios_mac32_no_overflow(
      0xFFFF_FFFFUL, 0xFFFF_FFFFUL, 0xFFFF_FFFFUL, 0xFFFF_FFFFUL,
    ),
    0xFFFF_FFFF_FFFF_FFFFUL,
  )

  // 5. Low-S involution & malleability flip bound
  assert_eq(low_s_canonical_involution_bound(1L, 33L, 67L), (1L, 1L))
  assert_eq(low_s_canonical_involution_bound(33L, 33L, 67L), (33L, 33L))
  assert_eq(low_s_canonical_involution_bound(34L, 33L, 67L), (33L, 33L))
  assert_eq(low_s_canonical_involution_bound(66L, 33L, 67L), (1L, 1L))

  // 6. Ghost prime/fold261 constant lemma & composed d17 reduction chain (val(w) < 2p)
  assert_eq(fe9_secp256k1_p_and_fold261_const_lemma(), (977UL, 256UL, 31264UL))
  let (w8_zero, ge_zero, s8_zero) = fe9_secp256k1_d17_reduce_lt_2p(
    0UL, 0UL, 0UL, 0UL, 0UL, 0UL, 0UL, 0UL, 0UL, 0UL, 0UL, 0UL, 0UL, 0UL, 0UL,
    0UL, 0UL,
  )
  assert_eq((w8_zero, ge_zero, s8_zero), (0UL, 0UL, 0UL))
  let dmax = 2594073375701729289UL
  let d16max = 281474943156225UL
  let (w8_max, ge_max, s8_max) = fe9_secp256k1_d17_reduce_lt_2p(
    dmax, dmax, dmax, dmax, dmax, dmax, dmax, dmax, dmax, dmax, dmax, dmax,
    dmax, dmax, dmax, dmax, d16max,
  )
  assert_true(w8_max <= 16777216UL && ge_max <= 1UL && s8_max < 16777216UL)

  // 7. Fused Stage-3 c_hi = (h8 << 13) + (u8 >> 24) fold bound (split-chain fe9_secp_reduce_d17)
  assert_eq(fe9_secp256k1_fused_stage3_c_hi_bound(0UL, 0UL, 0UL, 0UL), (0UL, 0UL, 0UL))
  let (c_hi_max, c0_max, c1_max) = fe9_secp256k1_fused_stage3_c_hi_bound(
    524319UL, 16383UL, 0x1FFF_FFFFUL, 0x3FFF_FFFFUL,
  )
  assert_eq(c_hi_max, 4295237631UL)
  assert_true(c_hi_max < 8589934592UL && c0_max <= 8192UL && c1_max <= 129UL)
}

///|
test "fe9_secp256k1_fold_limbs_and_carry_bound_vs_bigint" {
  let p_u256 = spec_secp256k1_p()
  let p_bi = spec_u256_to_bi(p_u256)
  let b256 = BigInt::from_int(1) << 256
  let b261 = BigInt::from_int(1) << 261
  let b29 = BigInt::from_int(1) << 29

  // Verify exact algebraic identity 2^261 === 256 * 2^29 + 31264 (mod p_k1)
  assert_eq(
    b261 % p_bi,
    (BigInt::from_int(256) * b29 + BigInt::from_int(31264)) % p_bi,
  )
  assert_eq(
    b256 % p_bi,
    BigInt::from_uint64(SPEC_SECP256K1_P_C),
  )

  // Verify 30-bit carry-saturation corner & overflow rejection control
  let max30 : SpecFe9Secp256k1 = {
    l0: 0x3FFF_FFFFUL,
    l1: 0x3FFF_FFFFUL,
    l2: 0x3FFF_FFFFUL,
    l3: 0x3FFF_FFFFUL,
    l4: 0x3FFF_FFFFUL,
    l5: 0x3FFF_FFFFUL,
    l6: 0x3FFF_FFFFUL,
    l7: 0x3FFF_FFFFUL,
    l8: 0x3FFF_FFFFUL,
  }
  let (ok30, peak30) = fe9_secp256k1_carry_bound_check(max30, max30)
  assert_true(ok30)
  assert_eq(peak30, 10376293522134269961UL)
  let bad31 : SpecFe9Secp256k1 = { ..max30, l4: 0x4000_0000UL }
  let (ok31, _) = fe9_secp256k1_carry_bound_check(bad31, max30)
  assert_false(ok31)

  // Nominal CT masks on SpecFe9Secp256k1
  let z_secp = spec_fe9_secp_from_u256(spec_u256_zero())
  let o_secp = spec_fe9_secp_from_u256(spec_u256_one())
  assert_eq(spec_fe9_secp_is_zero_mask(z_secp), 0xFFFF_FFFF_FFFF_FFFFUL)
  assert_eq(spec_fe9_secp_is_zero_mask(o_secp), 0UL)
  assert_eq(spec_fe9_secp_eq_mask(o_secp, o_secp), 0xFFFF_FFFF_FFFF_FFFFUL)
  assert_eq(spec_fe9_secp_eq_mask(z_secp, o_secp), 0UL)
  assert_eq(spec_fe9_secp_ct_select(0xFFFF_FFFF_FFFF_FFFFUL, o_secp, z_secp), o_secp)
  assert_eq(spec_fe9_secp_ct_select(0UL, o_secp, z_secp), z_secp)

  // Exhaustive edge values & carry-saturation corners
  let p_m1 = spec_u256_sub1(p_u256)
  let p_m2 = spec_u256_sub1(p_m1)
  let p_p1 = spec_u256_add1(p_u256)
  let edges : Array[SpecU256] = [
    spec_u256_zero(),
    spec_u256_one(),
    { l0: 2UL, l1: 0UL, l2: 0UL, l3: 0UL },
    { l0: 977UL, l1: 0UL, l2: 0UL, l3: 0UL },
    { l0: SPEC_SECP256K1_P_C, l1: 0UL, l2: 0UL, l3: 0UL },
    { l0: 0xFFFF_FFFF_FFFF_FFFFUL, l1: 0UL, l2: 0UL, l3: 0UL },
    {
      l0: 0x1FFF_FFFFUL,
      l1: 0xFFFF_FFFF_FFFF_FFFFUL,
      l2: 0x0000_0000_0000_0000UL,
      l3: 0xFFFF_FFFF_FFFF_FFFFUL,
    },
    {
      l0: 0x1234_5678_9ABC_DEF0UL,
      l1: 0xFEDC_BA98_7654_3210UL,
      l2: 0x0F1E_2D3C_4B5A_6978UL,
      l3: 0x8796_A5B4_C3D2_E1F0UL,
    },
    p_m2,
    p_m1,
    p_u256,
    p_p1,
    spec_u256_max(),
  ]
  for a_u in edges {
    let a_fe = spec_fe9_secp_from_u256(a_u)
    assert_eq(spec_fe9_secp_to_u256(a_fe), a_u)
    let a_bi = spec_u256_to_bi(a_u)
    for b_u in edges {
      let b_fe = spec_fe9_secp_from_u256(b_u)
      let (bound_ok, _) = fe9_secp256k1_carry_bound_check(a_fe, b_fe)
      assert_true(bound_ok)
      let d = fe9_secp_schoolbook_d17(a_fe, b_fe)
      let expected = (a_bi * spec_u256_to_bi(b_u)) % p_bi
      assert_eq(d17_to_bi(d), a_bi * spec_u256_to_bi(b_u))
      let res = fe9_secp256k1_fold_limbs(d)
      assert_fe9_secp_canonical(res, p_bi)
      assert_eq(spec_fe9_secp_to_bi(res), expected)
      assert_eq(fe9_secp256k1_mul_spec(a_fe, b_fe), res)
    }
  }

  // Direct carry-saturation corner on single high limbs (2^261, 2^290, 2^493)
  for k = 0; k < 17; k = k + 1 {
    let d : FixedArray[UInt64] = FixedArray::make(17, 0UL)
    d[k] = if k == 16 { 0x0000_FFFF_FFFF_FFFFUL } else { 0x0FFF_FFFF_FFFF_FFFFUL }
    let res = fe9_secp256k1_fold_limbs(d)
    assert_fe9_secp_canonical(res, p_bi)
    assert_eq(spec_fe9_secp_to_bi(res), d17_to_bi(d) % p_bi)
  }
}

///|
test "fe9_p256_solinas_reduce_edges_and_signed_carry_corners_vs_bigint" {
  let p_u256 = spec_p256_p()
  let p_bi = spec_u256_to_bi(p_u256)
  let p_m1 = spec_u256_sub1(p_u256)
  let p_m2 = spec_u256_sub1(p_m1)
  let p_p1 = spec_u256_add1(p_u256)

  // Nominal CT masks on SpecFe9P256
  let z_p256 = spec_fe9_p256_from_u256(spec_u256_zero())
  let o_p256 = spec_fe9_p256_from_u256(spec_u256_one())
  assert_eq(spec_fe9_p256_is_zero_mask(z_p256), 0xFFFF_FFFF_FFFF_FFFFUL)
  assert_eq(spec_fe9_p256_is_zero_mask(o_p256), 0UL)
  assert_eq(spec_fe9_p256_eq_mask(o_p256, o_p256), 0xFFFF_FFFF_FFFF_FFFFUL)
  assert_eq(spec_fe9_p256_eq_mask(z_p256, o_p256), 0UL)
  assert_eq(spec_fe9_p256_ct_select(0xFFFF_FFFF_FFFF_FFFFUL, o_p256, z_p256), o_p256)
  assert_eq(spec_fe9_p256_ct_select(0UL, o_p256, z_p256), z_p256)

  // Edge values & 9x29 schoolbook pairs
  let edges : Array[SpecU256] = [
    spec_u256_zero(),
    spec_u256_one(),
    { l0: 2UL, l1: 0UL, l2: 0UL, l3: 0UL },
    { l0: 0xFFFF_FFFF_FFFF_FFFFUL, l1: 0UL, l2: 0UL, l3: 0UL },
    { l0: 0UL, l1: 0x0000_0001_0000_0000UL, l2: 0UL, l3: 0UL },
    {
      l0: 0xFFFF_FFFF_FFFF_FFFFUL,
      l1: 0xFFFF_FFFF_FFFF_FFFFUL,
      l2: 0UL,
      l3: 0UL,
    },
    {
      l0: 0x0000_0000_0000_0000UL,
      l1: 0x0000_0000_0000_0000UL,
      l2: 0xFFFF_FFFF_FFFF_FFFFUL,
      l3: 0xFFFF_FFFF_FFFF_FFFFUL,
    },
    {
      l0: 0xCAFE_BABE_DEAD_BEEFUL,
      l1: 0x0123_4567_89AB_CDEFUL,
      l2: 0xAAAA_5555_CCCC_3333UL,
      l3: 0x7FFF_FFFF_8000_0001UL,
    },
    p_m2,
    p_m1,
    p_u256,
    p_p1,
    spec_u256_max(),
  ]
  for a_u in edges {
    let a_fe = spec_fe9_p256_from_u256(a_u)
    assert_eq(spec_fe9_p256_to_u256(a_fe), a_u)
    let a_bi = spec_u256_to_bi(a_u)
    for b_u in edges {
      let b_fe = spec_fe9_p256_from_u256(b_u)
      let expected = (a_bi * spec_u256_to_bi(b_u)) % p_bi
      let res = fe9_p256_mul_spec(a_fe, b_fe)
      assert_fe9_p256_canonical(res, p_bi)
      assert_eq(spec_fe9_p256_to_bi(res), expected)

      // Also cross-check direct U512 Solinas reducer on exact wide product
      let prod512 = spec_u256_mul_wide(a_u, b_u)
      assert_eq(spec_u512_to_bi(prod512), a_bi * spec_u256_to_bi(b_u))
      let res512 = fe9_p256_solinas_reduce_u512(prod512)
      assert_fe9_p256_canonical(res512, p_bi)
      assert_eq(res512, res)
    }
  }

  // Extreme U512 Solinas signed-carry/borrow corners (forcing k = -4..+6, k2 in {-1,0,+1})
  let u512_corners : Array[SpecU512] = [
    { lo: spec_u256_zero(), hi: spec_u256_zero() },
    { lo: spec_u256_one(), hi: spec_u256_zero() },
    { lo: p_m1, hi: spec_u256_zero() },
    { lo: p_u256, hi: spec_u256_zero() },
    { lo: spec_u256_max(), hi: spec_u256_zero() },
    { lo: spec_u256_zero(), hi: spec_u256_one() },
    { lo: spec_u256_max(), hi: spec_u256_max() },
    // Max negative carry pressure: c10..c14 = 0xFFFF_FFFF, others 0
    {
      lo: spec_u256_zero(),
      hi: {
        l0: 0UL,
        l1: 0xFFFF_FFFF_FFFF_FFFFUL,
        l2: 0xFFFF_FFFF_FFFF_FFFFUL,
        l3: 0x0000_0000_FFFF_FFFFUL,
      },
    },
    // Max positive carry pressure: c7=c8=c15=0xFFFF_FFFF, c10..c13=0
    {
      lo: { l0: 0UL, l1: 0UL, l2: 0UL, l3: 0xFFFF_FFFF_0000_0000UL },
      hi: {
        l0: 0x0000_0000_FFFF_FFFFUL,
        l1: 0UL,
        l2: 0UL,
        l3: 0xFFFF_FFFF_0000_0000UL,
      },
    },
    // Every individual 32-bit high word 2^256 .. 2^480
    { lo: spec_u256_zero(), hi: { l0: 1UL, l1: 0UL, l2: 0UL, l3: 0UL } },
    {
      lo: spec_u256_zero(),
      hi: { l0: 0x0000_0001_0000_0000UL, l1: 0UL, l2: 0UL, l3: 0UL },
    },
    { lo: spec_u256_zero(), hi: { l0: 0UL, l1: 1UL, l2: 0UL, l3: 0UL } },
    {
      lo: spec_u256_zero(),
      hi: { l0: 0UL, l1: 0x0000_0001_0000_0000UL, l2: 0UL, l3: 0UL },
    },
    { lo: spec_u256_zero(), hi: { l0: 0UL, l1: 0UL, l2: 1UL, l3: 0UL } },
    {
      lo: spec_u256_zero(),
      hi: { l0: 0UL, l1: 0UL, l2: 0x0000_0001_0000_0000UL, l3: 0UL },
    },
    { lo: spec_u256_zero(), hi: { l0: 0UL, l1: 0UL, l2: 0UL, l3: 1UL } },
    {
      lo: spec_u256_zero(),
      hi: { l0: 0UL, l1: 0UL, l2: 0UL, l3: 0x0000_0001_0000_0000UL },
    },
  ]
  for x in u512_corners {
    let res = fe9_p256_solinas_reduce_u512(x)
    assert_fe9_p256_canonical(res, p_bi)
    assert_eq(spec_fe9_p256_to_bi(res), spec_u512_to_bi(x) % p_bi)
  }
}

///|
fn check_mont_suite(
  m : SpecU256,
  r2 : SpecU256,
  m0inv : UInt64,
) -> Unit raise {
  let m_bi = spec_u256_to_bi(m)
  let b64 = BigInt::from_int(1) << 64
  let r_bi = BigInt::from_int(1) << 256

  // 1. Pinned constants match exact Montgomery identities
  assert_eq((r_bi * r_bi) % m_bi, spec_u256_to_bi(r2))
  assert_eq((m_bi * BigInt::from_uint64(m0inv)) % b64, b64 - BigInt::from_int(1))

  // 2. Canonical operands for mont_mul_u256_spec
  let m_m1 = spec_u256_sub1(m)
  let m_m2 = spec_u256_sub1(m_m1)
  let canon : Array[SpecU256] = [
    spec_u256_zero(),
    spec_u256_one(),
    { l0: 2UL, l1: 0UL, l2: 0UL, l3: 0UL },
    { l0: 0xFFFF_FFFFUL, l1: 0UL, l2: 0UL, l3: 0UL },
    { l0: 0xFFFF_FFFF_FFFF_FFFFUL, l1: 0UL, l2: 0UL, l3: 0UL },
    {
      l0: 0x0123_4567_89AB_CDEFUL,
      l1: 0xFEDC_BA98_7654_3210UL,
      l2: 0x1111_2222_3333_4444UL,
      l3: 0x5555_6666_7777_8888UL,
    },
    r2,
    m_m2,
    m_m1,
  ]
  for a in canon {
    let a_bi = spec_u256_to_bi(a)
    assert_true(a_bi < m_bi)
    // Roundtrip normal -> mont -> normal
    let a_mont = mont_from_normal_spec(a, r2, m, m0inv)
    assert_true(spec_u256_to_bi(a_mont) < m_bi)
    assert_eq(spec_u256_to_bi(a_mont), (a_bi * r_bi) % m_bi)
    let a_back = mont_to_normal_spec(a_mont, m, m0inv)
    assert_eq(a_back, a)

    for b in canon {
      let b_bi = spec_u256_to_bi(b)
      // Direct CIOS REDC equation: mont_mul(a, b) * R === a * b (mod m)
      let c = mont_mul_u256_spec(a, b, m, m0inv)
      let c_bi = spec_u256_to_bi(c)
      assert_true(c_bi < m_bi)
      assert_eq((c_bi * r_bi) % m_bi, (a_bi * b_bi) % m_bi)

      // Full Montgomery multiply matches (a * b) mod m
      let b_mont = mont_from_normal_spec(b, r2, m, m0inv)
      let ab_mont = mont_mul_u256_spec(a_mont, b_mont, m, m0inv)
      let ab_norm = mont_to_normal_spec(ab_mont, m, m0inv)
      assert_eq(spec_u256_to_bi(ab_norm), (a_bi * b_bi) % m_bi)
    }
  }

  // 3. Total U512 reduction corners up to 2^512 - 1
  let m_p1 = spec_u256_add1(m)
  let u512_cases : Array[SpecU512] = [
    { lo: spec_u256_zero(), hi: spec_u256_zero() },
    { lo: spec_u256_one(), hi: spec_u256_zero() },
    { lo: m_m1, hi: spec_u256_zero() },
    { lo: m, hi: spec_u256_zero() },
    { lo: m_p1, hi: spec_u256_zero() },
    { lo: spec_u256_max(), hi: spec_u256_zero() },
    { lo: spec_u256_zero(), hi: spec_u256_one() },
    { lo: spec_u256_zero(), hi: m_m1 },
    { lo: spec_u256_zero(), hi: m },
    { lo: m_m1, hi: m_m1 },
    { lo: spec_u256_max(), hi: spec_u256_max() },
    spec_u256_mul_wide(m_m1, m_m1),
    spec_u256_mul_wide(spec_u256_max(), spec_u256_max()),
  ]
  for x in u512_cases {
    let x_bi = spec_u512_to_bi(x)
    let x_mont = mont_reduce_u512_spec(x, r2, m, m0inv)
    assert_true(spec_u256_to_bi(x_mont) < m_bi)
    assert_eq(spec_u256_to_bi(x_mont), ((x_bi % m_bi) * r_bi) % m_bi)
    let x_norm = mont_to_normal_spec(x_mont, m, m0inv)
    assert_eq(spec_u256_to_bi(x_norm), x_bi % m_bi)
  }
}

///|
test "mont_mul_and_reduce_u512_spec_p256_n256_nk1_vs_bigint" {
  // P-256 base field p_256
  check_mont_suite(spec_p256_p(), spec_p256_p_mont_r2(), SPEC_P256_P_M0INV)
  // P-256 scalar order n_256
  check_mont_suite(spec_p256_n(), spec_p256_n_mont_r2(), SPEC_P256_N_M0INV)
  // secp256k1 scalar order n_k1 (both 64-bit & 32-bit m0inv match CIOS)
  check_mont_suite(
    spec_secp256k1_n(),
    spec_secp256k1_n_mont_r2(),
    SPEC_SECP256K1_N_M0INV,
  )
  assert_eq(
    SPEC_SECP256K1_N_M0INV & 0xFFFF_FFFFUL,
    SPEC_SECP256K1_N_M0INV32,
  )
}

///|
fn check_low_s_suite(n : SpecU256, half_n : SpecU256) -> Unit raise {
  let n_bi = spec_u256_to_bi(n)
  let half_bi = spec_u256_to_bi(half_n)
  // Verify exact odd order n = 2 * half_n + 1
  assert_eq(half_bi * BigInt::from_int(2) + BigInt::from_int(1), n_bi)

  let half_m1 = spec_u256_sub1(half_n)
  let half_p1 = spec_u256_add1(half_n)
  let half_p2 = spec_u256_add1(half_p1)
  let n_m1 = spec_u256_sub1(n)
  let n_m2 = spec_u256_sub1(n_m1)

  let low_cases : Array[SpecU256] = [
    spec_u256_one(),
    { l0: 2UL, l1: 0UL, l2: 0UL, l3: 0UL },
    half_m1,
    half_n,
  ]
  for s in low_cases {
    let s_bi = spec_u256_to_bi(s)
    assert_true(s_bi >= BigInt::from_int(1) && s_bi <= half_bi)
    let (s_norm, was_high) = low_s_canonical_spec(s, n, half_n)
    assert_false(was_high)
    assert_eq(s_norm, s)
    // Idempotence
    let (s_norm2, was_high2) = low_s_canonical_spec(s_norm, n, half_n)
    assert_false(was_high2)
    assert_eq(s_norm2, s_norm)
    // Malleability flip: n - s is high and normalizes back to s
    let neg_s = low_s_negate_spec(s, n)
    let neg_bi = spec_u256_to_bi(neg_s)
    assert_eq((s_bi + neg_bi) % n_bi, BigInt::from_int(0))
    assert_true(neg_bi > half_bi && neg_bi < n_bi)
    let (neg_norm, neg_was_high) = low_s_canonical_spec(neg_s, n, half_n)
    assert_true(neg_was_high)
    assert_eq(neg_norm, s)
    // Double negation involution
    assert_eq(low_s_negate_spec(neg_s, n), s)
  }

  let high_cases : Array[SpecU256] = [half_p1, half_p2, n_m2, n_m1]
  for s in high_cases {
    let s_bi = spec_u256_to_bi(s)
    assert_true(s_bi > half_bi && s_bi < n_bi)
    let (s_norm, was_high) = low_s_canonical_spec(s, n, half_n)
    assert_true(was_high)
    let norm_bi = spec_u256_to_bi(s_norm)
    assert_true(norm_bi >= BigInt::from_int(1) && norm_bi <= half_bi)
    assert_eq((s_bi + norm_bi) % n_bi, BigInt::from_int(0))
    // Idempotence on normalized output
    let (s_norm2, was_high2) = low_s_canonical_spec(s_norm, n, half_n)
    assert_false(was_high2)
    assert_eq(s_norm2, s_norm)
  }
}

///|
test "low_s_canonical_spec_secp256k1_and_p256_involution_and_flip" {
  check_low_s_suite(spec_secp256k1_n(), spec_secp256k1_half_n())
  check_low_s_suite(spec_p256_n(), spec_p256_half_n())
  // Zero scalar negates to zero
  assert_eq(low_s_negate_spec(spec_u256_zero(), spec_secp256k1_n()), spec_u256_zero())
  assert_eq(low_s_negate_spec(spec_u256_zero(), spec_p256_n()), spec_u256_zero())
}
