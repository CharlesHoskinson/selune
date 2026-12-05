///|
/// Whitebox differential, addition-chain exponent verification, total U512 reduction,
/// negative-control, and 4-target determinism test suite for `libs/crypto_field`.

///|
fn splitmix64_field(state : UInt64) -> UInt64 {
  let mut z = state + 0x9E37_79B9_7F4A_7C15UL
  z = (z ^ (z >> 30)) * 0xBF58_476D_1CE4_E5B9UL
  z = (z ^ (z >> 27)) * 0x94D0_49BB_1331_11EBUL
  z ^ (z >> 31)
}

///|
fn u256_to_bi(x : @core.U256) -> @bigint.BigInt {
  let b64 = @bigint.BigInt::from_int(1) << 64
  let b128 = @bigint.BigInt::from_int(1) << 128
  let b192 = @bigint.BigInt::from_int(1) << 192
  @bigint.BigInt::from_uint64(x.l0) +
  @bigint.BigInt::from_uint64(x.l1) * b64 +
  @bigint.BigInt::from_uint64(x.l2) * b128 +
  @bigint.BigInt::from_uint64(x.l3) * b192
}

///|
fn u512_to_bi(x : @core.U512) -> @bigint.BigInt {
  let b256 = @bigint.BigInt::from_int(1) << 256
  u256_to_bi(x.lo) + u256_to_bi(x.hi) * b256
}

///|
fn hex_to_bi(hex : String) -> @bigint.BigInt {
  u256_to_bi(@core.U256::from_hex_be(hex).unwrap())
}

///|
/// Unbounded exponent interpreter for `AdditionChain` (`ALG-Q4`).
/// Starts with `exp[0] = 1`, maps `Sqr(dst, src, k) => exp[src] << k`,
/// `Mul(dst, l, r) => exp[l] + exp[r]`, and returns `exp[out_slot]`.
fn eval_chain_exponent(chain : AdditionChain) -> @bigint.BigInt {
  let slots = FixedArray::make(18, @bigint.BigInt::from_int(0))
  slots[0] = @bigint.BigInt::from_int(1)
  for op in chain.ops {
    match op {
      Sqr(dst, src, count) => {
        if count < 1 {
          abort("ChainOp::Sqr count must be >= 1")
        }
        slots[dst] = slots[src] << count
      }
      Mul(dst, lhs, rhs) => slots[dst] = slots[lhs] + slots[rhs]
    }
  }
  slots[chain.out_slot]
}

///|
fn rotr32_f(x : UInt, n : Int) -> UInt {
  (x >> n) | (x << (32 - n))
}

///|
fn test_sha256_field(data : Bytes) -> String {
  let k : FixedArray[UInt] = [
    0x428a2f98U, 0x71374491U, 0xb5c0fbcfU, 0xe9b5dba5U, 0x3956c25bU, 0x59f111f1U,
    0x923f82a4U, 0xab1c5ed5U, 0xd807aa98U, 0x12835b01U, 0x243185beU, 0x550c7dc3U,
    0x72be5d74U, 0x80deb1feU, 0x9bdc06a7U, 0xc19bf174U, 0xe49b69c1U, 0xefbe4786U,
    0x0fc19dc6U, 0x240ca1ccU, 0x2de92c6fU, 0x4a7484aaU, 0x5cb0a9dcU, 0x76f988daU,
    0x983e5152U, 0xa831c66dU, 0xb00327c8U, 0xbf597fc7U, 0xc6e00bf3U, 0xd5a79147U,
    0x06ca6351U, 0x14292967U, 0x27b70a85U, 0x2e1b2138U, 0x4d2c6dfcU, 0x53380d13U,
    0x650a7354U, 0x766a0abbU, 0x81c2c92eU, 0x92722c85U, 0xa2bfe8a1U, 0xa81a664bU,
    0xc24b8b70U, 0xc76c51a3U, 0xd192e819U, 0xd6990624U, 0xf40e3585U, 0x106aa070U,
    0x19a4c116U, 0x1e376c08U, 0x2748774cU, 0x34b0bcb5U, 0x391c0cb3U, 0x4ed8aa4aU,
    0x5b9cca4fU, 0x682e6ff3U, 0x748f82eeU, 0x78a5636fU, 0x84c87814U, 0x8cc70208U,
    0x90befffaU, 0xa4506cebU, 0xbef9a3f7U, 0xc67178f2U,
  ]
  let mut h0 = 0x6a09e667U
  let mut h1 = 0xbb67ae85U
  let mut h2 = 0x3c6ef372U
  let mut h3 = 0xa54ff53aU
  let mut h4 = 0x510e527fU
  let mut h5 = 0x9b05688cU
  let mut h6 = 0x1f83d9abU
  let mut h7 = 0x5be0cd19U
  let msg_len = data.length()
  let bit_len = msg_len.to_uint64() * 8UL
  let pad_len = {
    let rem = (msg_len + 9) % 64
    if rem == 0 {
      msg_len + 9
    } else {
      msg_len + 9 + (64 - rem)
    }
  }
  let padded = FixedArray::make(pad_len, b'\x00')
  for i = 0; i < msg_len; i = i + 1 {
    padded[i] = data[i]
  }
  padded[msg_len] = b'\x80'
  for i = 0; i < 8; i = i + 1 {
    padded[pad_len - 8 + i] = ((bit_len >> (56 - i * 8)) & 0xFFUL).to_byte()
  }
  let w = FixedArray::make(64, 0U)
  let mut off = 0
  while off < pad_len {
    for i = 0; i < 16; i = i + 1 {
      let j = off + i * 4
      w[i] = (padded[j].to_uint() << 24) |
        (padded[j + 1].to_uint() << 16) |
        (padded[j + 2].to_uint() << 8) |
        padded[j + 3].to_uint()
    }
    for i = 16; i < 64; i = i + 1 {
      let s0 = rotr32_f(w[i - 15], 7) ^ rotr32_f(w[i - 15], 18) ^ (w[i - 15] >> 3)
      let s1 = rotr32_f(w[i - 2], 17) ^ rotr32_f(w[i - 2], 19) ^ (w[i - 2] >> 10)
      w[i] = w[i - 16] + s0 + w[i - 7] + s1
    }
    let mut a = h0
    let mut b = h1
    let mut c = h2
    let mut d = h3
    let mut e = h4
    let mut f = h5
    let mut g = h6
    let mut h = h7
    for i = 0; i < 64; i = i + 1 {
      let s1 = rotr32_f(e, 6) ^ rotr32_f(e, 11) ^ rotr32_f(e, 25)
      let ch = (e & f) ^ (e.lnot() & g)
      let temp1 = h + s1 + ch + k[i] + w[i]
      let s0 = rotr32_f(a, 2) ^ rotr32_f(a, 13) ^ rotr32_f(a, 22)
      let maj = (a & b) ^ (a & c) ^ (b & c)
      let temp2 = s0 + maj
      h = g
      g = f
      f = e
      e = d + temp1
      d = c
      c = b
      b = a
      a = temp1 + temp2
    }
    h0 = h0 + a
    h1 = h1 + b
    h2 = h2 + c
    h3 = h3 + d
    h4 = h4 + e
    h5 = h5 + f
    h6 = h6 + g
    h7 = h7 + h
    off = off + 64
  }
  let hs : FixedArray[UInt] = [h0, h1, h2, h3, h4, h5, h6, h7]
  let lut = "0123456789abcdef"
  let sb = StringBuilder(capacity=64)
  for i = 0; i < 8; i = i + 1 {
    let v = hs[i]
    for sh = 28; sh >= 0; sh = sh - 4 {
      sb.write_char(lut.get_char(((v >> sh) & 0xFU).reinterpret_as_int()).unwrap())
    }
  }
  sb.to_string()
}

///|
test "ALG-Q4: all 6 fixed addition-chain schedules match pinned curve-params.json exponents" {
  // Pinned constants from openspec/changes/selune-ecdsa/curve-params.json
  assert_eq(
    eval_chain_exponent(secp256k1_p_inv_chain()),
    hex_to_bi(
      "fffffffffffffffffffffffffffffffffffffffffffffffffffffffefffffc2d",
    ),
  )
  assert_eq(
    eval_chain_exponent(secp256k1_n_inv_chain()),
    hex_to_bi(
      "fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd036413f",
    ),
  )
  assert_eq(
    eval_chain_exponent(secp256k1_sqrt_chain()),
    hex_to_bi(
      "3fffffffffffffffffffffffffffffffffffffffffffffffffffffffbfffff0c",
    ),
  )
  assert_eq(
    eval_chain_exponent(p256_p_inv_chain()),
    hex_to_bi(
      "ffffffff00000001000000000000000000000000fffffffffffffffffffffffd",
    ),
  )
  assert_eq(
    eval_chain_exponent(p256_n_inv_chain()),
    hex_to_bi(
      "ffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc63254f",
    ),
  )
  assert_eq(
    eval_chain_exponent(p256_sqrt_chain()),
    hex_to_bi(
      "3fffffffc0000000400000000000000000000000400000000000000000000000",
    ),
  )

  // Also verify pinned domain constants algebraically
  let b256 = @bigint.BigInt::from_int(1) << 256
  let b64 = @bigint.BigInt::from_int(1) << 64
  assert_eq(
    b256 % u256_to_bi(secp256k1_p()),
    @bigint.BigInt::from_uint64(SECP256K1_P_C),
  )
  assert_eq(b256 % u256_to_bi(secp256k1_n()), u256_to_bi(secp256k1_n_c()))
  assert_eq(
    u256_to_bi(secp256k1_half_n()) * @bigint.BigInt::from_int(2) +
    @bigint.BigInt::from_int(1),
    u256_to_bi(secp256k1_n()),
  )
  assert_eq(b256 % u256_to_bi(p256_p()), u256_to_bi(p256_p_mont_r()))
  assert_eq((b256 * b256) % u256_to_bi(p256_p()), u256_to_bi(p256_p_mont_r2()))
  assert_eq(
    (u256_to_bi(p256_p()) * @bigint.BigInt::from_uint64(P256_P_M0INV)) % b64,
    b64 - @bigint.BigInt::from_int(1),
  )
  assert_eq(b256 % u256_to_bi(p256_n()), u256_to_bi(p256_n_mont_r()))
  assert_eq((b256 * b256) % u256_to_bi(p256_n()), u256_to_bi(p256_n_mont_r2()))
  assert_eq(
    (u256_to_bi(p256_n()) * @bigint.BigInt::from_uint64(P256_N_M0INV)) % b64,
    b64 - @bigint.BigInt::from_int(1),
  )
  assert_eq(
    u256_to_bi(p256_half_n()) * @bigint.BigInt::from_int(2) +
    @bigint.BigInt::from_int(1),
    u256_to_bi(p256_n()),
  )
}

///|
fn build_u512_stress_corpus(m : @core.U256) -> Array[@core.U512] {
  let zero = @core.U256::zero()
  let one = @core.U256::one()
  let two = @core.U256::from_u64(2UL)
  let max = @core.U256::max()
  let m_minus_1 = m.wrapping_sub(one)
  let m_plus_1 = m.wrapping_add(one)
  let m_sq = m.mul_wide(m)
  let m_sq_minus_1 : @core.U512 = {
    let sub_lo = m_sq.lo.sbb(one, 0UL)
    let sub_hi = m_sq.hi.sbb(@core.U256::from_u64(sub_lo.borrow), 0UL)
    { lo: sub_lo.value, hi: sub_hi.value }
  }
  let aa = @core.U256::from_limbs(
    0xAAAA_AAAA_AAAA_AAAAUL,
    0xAAAA_AAAA_AAAA_AAAAUL,
    0xAAAA_AAAA_AAAA_AAAAUL,
    0xAAAA_AAAA_AAAA_AAAAUL,
  )
  let f5 = @core.U256::from_limbs(
    0x5555_5555_5555_5555UL,
    0x5555_5555_5555_5555UL,
    0x5555_5555_5555_5555UL,
    0x5555_5555_5555_5555UL,
  )
  let xs : Array[@core.U512] = [
    { lo: zero, hi: zero },
    { lo: one, hi: zero },
    { lo: two, hi: zero },
    { lo: m_minus_1, hi: zero },
    { lo: m, hi: zero },
    { lo: m_plus_1, hi: zero },
    { lo: max, hi: zero },
    { lo: zero, hi: one },
    { lo: max, hi: one },
    { lo: zero, hi: m },
    { lo: m_minus_1, hi: m_minus_1 },
    m_minus_1.mul_wide(m_minus_1), // (m - 1)^2
    m_sq_minus_1, // m^2 - 1
    m_sq, // m^2 == 0 mod m
    { lo: max, hi: max }, // 2^512 - 1
    { lo: zero, hi: max }, // 2^512 - 2^256
    { lo: aa, hi: f5 },
    { lo: f5, hi: aa },
    { lo: aa, hi: max },
    { lo: max, hi: f5 },
    // Carry-chain stress specifically targeting fold 2 carry == 1 on secp256k1
    {
      lo: @core.U256::from_limbs(
        0xFFFF_FFFF_FFFF_FFFFUL,
        0xFFFF_FFFF_FFFF_FFFFUL,
        0xFFFF_FFFF_FFFF_FFFFUL,
        0xFFFF_FFFF_FFFF_FFFFUL,
      ),
      hi: @core.U256::from_limbs(
        0xFFFF_FFFF_FFFF_FFFFUL,
        0xFFFF_FFFF_FFFF_FFFFUL,
        0xFFFF_FFFF_FFFF_FFFFUL,
        0xFFFF_FFFF_FFFF_FFFEUL,
      ),
    },
  ]
  let mut st = 0xEECD_5A06_5120_0001UL
  for _i = 0; _i < 24; _i = _i + 1 {
    let a0 = splitmix64_field(st)
    st = a0
    let a1 = splitmix64_field(st)
    st = a1
    let a2 = splitmix64_field(st)
    st = a2
    let a3 = splitmix64_field(st)
    st = a3
    let b0 = splitmix64_field(st)
    st = b0
    let b1 = splitmix64_field(st)
    st = b1
    let b2 = splitmix64_field(st)
    st = b2
    let b3 = splitmix64_field(st)
    st = b3
    xs.push({
      lo: @core.U256::from_limbs(a0, a1, a2, a3),
      hi: @core.U256::from_limbs(b0, b1, b2, b3),
    })
  }
  xs
}

///|
test "ALG-Q3 & ALG-F2: total U512 reduction exact on all 4 moduli up to 2^512 - 1 + negative controls" {
  // 1. secp256k1 Fp
  let sp = secp256k1_p()
  let bi_sp = u256_to_bi(sp)
  for x in build_u512_stress_corpus(sp) {
    let r = reduce_u512_mod_p_secp256k1(x)
    assert_true(@core.ct_lt_u256(r.to_u256(), sp).to_bool())
    assert_eq(u256_to_bi(r.to_u256()), u512_to_bi(x) % bi_sp)
  }

  // 2. secp256k1 Fn
  let sn = secp256k1_n()
  let bi_sn = u256_to_bi(sn)
  for x in build_u512_stress_corpus(sn) {
    let r = reduce_u512_mod_n_secp256k1(x)
    assert_true(@core.ct_lt_u256(r.to_u256(), sn).to_bool())
    assert_eq(u256_to_bi(r.to_u256()), u512_to_bi(x) % bi_sn)
  }

  // 3. P-256 Fp
  let pp = p256_p()
  let bi_pp = u256_to_bi(pp)
  for x in build_u512_stress_corpus(pp) {
    let r = reduce_u512_mod_p_p256(x)
    assert_true(@core.ct_lt_u256(r.mont, pp).to_bool())
    assert_true(@core.ct_lt_u256(r.to_u256(), pp).to_bool())
    assert_eq(u256_to_bi(r.to_u256()), u512_to_bi(x) % bi_pp)
  }

  // 4. P-256 Fn
  let pn = p256_n()
  let bi_pn = u256_to_bi(pn)
  for x in build_u512_stress_corpus(pn) {
    let r = reduce_u512_mod_n_p256(x)
    assert_true(@core.ct_lt_u256(r.mont, pn).to_bool())
    assert_true(@core.ct_lt_u256(r.to_u256(), pn).to_bool())
    assert_eq(u256_to_bi(r.to_u256()), u512_to_bi(x) % bi_pn)
  }

  // NEGATIVE CONTROL: dropping Fold 3 on secp256k1 Fp MUST fail on 2^512 - 1!
  let max512 : @core.U512 = { lo: @core.U256::max(), hi: @core.U256::max() }
  let (p_lo, p_hi) = max512.hi.mul_u64(SECP256K1_P_C)
  let s1 = max512.lo.adc(p_lo, 0UL)
  let t1 = p_hi + s1.carry
  let t1_c = @core.mul_wide_u64(t1, SECP256K1_P_C)
  let s2 = s1.value.adc(@core.U256::from_limbs(t1_c.lo, t1_c.hi, 0UL, 0UL), 0UL)
  // Prove s2.carry == 1 actually triggers on 2^512 - 1 so Fold 3 is non-vacuous!
  assert_eq(s2.carry, 1UL)
  let buggy_no_fold3 = ct_sub_if_ge(s2.value, sp)
  assert_true(
    u256_to_bi(buggy_no_fold3) != u512_to_bi(max512) % bi_sp,
  )
}

///|
test "ECDSA-003 & ECDSA-004: secp256k1 Fp/Fn arithmetic, inv_ct, sqrt_opt, crossings, low-S" {
  let p = secp256k1_p()
  let n = secp256k1_n()
  let bi_p = u256_to_bi(p)
  let bi_n = u256_to_bi(n)

  // Reject >= p and >= n on checked constructors
  assert_eq(
    FpSecp256k1::from_u256_checked(p),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(
    FpSecp256k1::from_u256_checked(@core.U256::max()),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(
    FnSecp256k1::from_u256_checked(n),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(NonZeroScalarSecp256k1::from_fn(FnSecp256k1::zero()), None)

  // Verify secp256k1 generator G satisfies y^2 = x^3 + 7 (mod p)
  let gx = FpSecp256k1::from_u256_checked(
    @core.U256::from_hex_be(
      "79be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798",
    ).unwrap(),
  ).unwrap()
  let gy = FpSecp256k1::from_u256_checked(
    @core.U256::from_hex_be(
      "483ada7726a3c4655da4fbfc0e1108a8fd17b448a68554199c47d08ffb10d4b8",
    ).unwrap(),
  ).unwrap()
  let rhs = gx.sqr().mul(gx).add(FpSecp256k1::from_u64(7UL))
  assert_eq(gy.sqr(), rhs)

  // sqrt_opt: valid quadratic residues (0, 1, 4, rhs = gy^2)
  assert_eq(FpSecp256k1::zero().sqrt_opt(), Some(FpSecp256k1::zero()))
  assert_eq(FpSecp256k1::one().sqrt_opt().unwrap().sqr(), FpSecp256k1::one())
  let sqrt_rhs = rhs.sqrt_opt().unwrap()
  assert_eq(sqrt_rhs.sqr(), rhs)
  assert_true(sqrt_rhs == gy || sqrt_rhs == gy.neg())

  // sqrt_opt: non-residues (-1 since p == 3 mod 4; -rhs; x = 5 since 5^3 + 7 = 132? check -4)
  assert_eq(FpSecp256k1::one().neg().sqrt_opt(), None)
  assert_eq(rhs.neg().sqrt_opt(), None)
  assert_eq(FpSecp256k1::from_u64(4UL).neg().sqrt_opt(), None)

  // inv_ct(0) == 0; x * inv_ct(x) == 1 across boundaries
  assert_eq(FpSecp256k1::zero().inv_ct(), FpSecp256k1::zero())
  assert_eq(FnSecp256k1::zero().inv_ct(), FnSecp256k1::zero())

  let fp_samples : Array[FpSecp256k1] = [
    FpSecp256k1::zero(),
    FpSecp256k1::one(),
    FpSecp256k1::from_u64(2UL),
    FpSecp256k1::from_u64(7UL),
    FpSecp256k1::one().neg(),
    FpSecp256k1::from_u64(2UL).neg(),
    gx,
    gy,
  ]
  for a in fp_samples {
    let ba = u256_to_bi(a.to_u256())
    assert_eq(u256_to_bi(a.neg().to_u256()), (bi_p - ba) % bi_p)
    assert_eq(a.is_zero_choice().to_bool(), a == FpSecp256k1::zero())
    assert_eq(a.is_odd_choice().to_bool(), (a.to_u256().l0 & 1UL) == 1UL)
    if a != FpSecp256k1::zero() {
      assert_eq(a.mul(a.inv_ct()), FpSecp256k1::one())
    }
    for b in fp_samples {
      let bb = u256_to_bi(b.to_u256())
      assert_eq(u256_to_bi(a.add(b).to_u256()), (ba + bb) % bi_p)
      assert_eq(u256_to_bi(a.sub(b).to_u256()), (ba - bb + bi_p) % bi_p)
      assert_eq(u256_to_bi(a.mul(b).to_u256()), (ba * bb) % bi_p)
    }
  }

  let fn_samples : Array[FnSecp256k1] = [
    FnSecp256k1::zero(),
    FnSecp256k1::one(),
    FnSecp256k1::from_u64(2UL),
    FnSecp256k1::from_u256_checked(secp256k1_half_n()).unwrap(),
    FnSecp256k1::from_u256_checked(
      secp256k1_half_n().wrapping_add(@core.U256::one()),
    ).unwrap(),
    FnSecp256k1::one().neg(),
  ]
  for a in fn_samples {
    let ba = u256_to_bi(a.to_u256())
    assert_eq(u256_to_bi(a.neg().to_u256()), (bi_n - ba) % bi_n)
    if a != FnSecp256k1::zero() {
      let nz = a.to_nonzero().unwrap()
      let inv_nz = nz.inv()
      assert_eq(nz.mul(inv_nz).to_fn(), FnSecp256k1::one())
    }
    for b in fn_samples {
      let bb = u256_to_bi(b.to_u256())
      assert_eq(u256_to_bi(a.add(b).to_u256()), (ba + bb) % bi_n)
      assert_eq(u256_to_bi(a.sub(b).to_u256()), (ba - bb + bi_n) % bi_n)
      assert_eq(u256_to_bi(a.mul(b).to_u256()), (ba * bb) % bi_n)
    }
  }

  // Named crossing fp_to_fn_secp256k1 explicitly handling x_R >= n
  let fp_eq_n = FpSecp256k1::from_u256_checked(n).unwrap()
  assert_eq(fp_to_fn_secp256k1(fp_eq_n), FnSecp256k1::zero())
  let fp_n_plus_5 = FpSecp256k1::from_u256_checked(
    n.wrapping_add(@core.U256::from_u64(5UL)),
  ).unwrap()
  assert_eq(fp_to_fn_secp256k1(fp_n_plus_5), FnSecp256k1::from_u64(5UL))
  let fp_p_minus_1 = FpSecp256k1::one().neg()
  assert_eq(
    u256_to_bi(fp_to_fn_secp256k1(fp_p_minus_1).to_u256()),
    (bi_p - @bigint.BigInt::from_int(1)) % bi_n,
  )

  // bits2int_mod_n_secp256k1 on 0, n-1, n, n+1, 2^256-1
  for z in [
    @core.U256::zero(),
    n.wrapping_sub(@core.U256::one()),
    n,
    n.wrapping_add(@core.U256::one()),
    @core.U256::max(),
  ] {
    let got = bits2int_mod_n_secp256k1(z.to_digest32_be())
    assert_eq(u256_to_bi(got.to_u256()), u256_to_bi(z) % bi_n)
  }

  // Low-S normalization boundaries: 1, half_n, half_n + 1, n - 1
  let s_one = NonZeroScalarSecp256k1::from_u256_checked(@core.U256::one()).unwrap()
  let s_half = NonZeroScalarSecp256k1::from_u256_checked(secp256k1_half_n()).unwrap()
  let s_half_p1 = NonZeroScalarSecp256k1::from_u256_checked(
    secp256k1_half_n().wrapping_add(@core.U256::one()),
  ).unwrap()
  let s_max = s_one.neg()
  assert_true(is_low_s_secp256k1(s_one))
  assert_true(is_low_s_secp256k1(s_half))
  assert_false(is_low_s_secp256k1(s_half_p1))
  assert_false(is_low_s_secp256k1(s_max))
  assert_eq(normalize_low_s_secp256k1(s_half), (s_half, false))
  assert_eq(normalize_low_s_secp256k1(s_half_p1), (s_half, true))
  assert_eq(normalize_low_s_secp256k1(s_max), (s_one, true))

  // SecretScalarSecp256k1 discipline
  match SecretScalarSecp256k1::from_be_bytes(@core.U256::zero().to_be_bytes()) {
    Err(e) => assert_eq(e, @crypto_types.ProtocolErrorCode::InvalidEncoding)
    Ok(_) => fail("expected zero secret scalar rejection")
  }
  match SecretScalarSecp256k1::from_be_bytes(n.to_be_bytes()) {
    Err(e) => assert_eq(e, @crypto_types.ProtocolErrorCode::InvalidEncoding)
    Ok(_) => fail("expected >= n secret scalar rejection")
  }
  let sec1 = SecretScalarSecp256k1::from_be_bytes(s_half.to_be_bytes()).unwrap()
  let sec1_nz = SecretScalarSecp256k1::from_nonzero(s_half)
  let sec2 = SecretScalarSecp256k1::from_nonzero(s_one)
  assert_true(sec1.ct_eq(sec1_nz).to_bool())
  assert_false(sec1.ct_eq(sec2).to_bool())
  assert_eq(sec1.key_material_fingerprint(), sec1_nz.key_material_fingerprint())
  let k_sec1 = sec1.derive_rfc6979_k(@crypto_types.Digest32::zero()).unwrap()
  let s_sec1 = SecretScalarSecp256k1::ct_sign_s(
    k_sec1,
    s_one,
    sec1,
    FnSecp256k1::zero(),
  ).unwrap()
  assert_eq(
    s_sec1,
    SecretScalarSecp256k1::ct_sign_s(
      k_sec1,
      s_one,
      sec1_nz,
      FnSecp256k1::zero(),
    ).unwrap(),
  )
  let picked = SecretScalarSecp256k1::ct_select(@core.Choice::true_(), sec2, sec1)
  assert_true(picked.ct_eq(sec2).to_bool())
}

///|
test "ECDSA-003 & ECDSA-004: P-256 CIOS Montgomery Fp/Fn arithmetic, inv_ct, sqrt_opt, crossings, low-S" {
  let p = p256_p()
  let n = p256_n()
  let bi_p = u256_to_bi(p)
  let bi_n = u256_to_bi(n)

  // Verify encapsulated Montgomery form invariants
  assert_eq(FpP256::one().mont, p256_p_mont_r())
  assert_eq(FpP256::one().to_u256(), @core.U256::one())
  assert_eq(FnP256::one().mont, p256_n_mont_r())
  assert_eq(FnP256::one().to_u256(), @core.U256::one())

  // Parity check MUST reflect normal form, NOT Montgomery form!
  // Note: for FpP256::from_u64(2UL), mont = 2 * R mod p has l0 = 2 (even),
  // whereas for some elements normal parity != mont parity; test 0..15 explicitly!
  for k = 0UL; k < 16UL; k = k + 1UL {
    let fp = FpP256::from_u64(k)
    assert_eq(fp.to_u256(), @core.U256::from_u64(k))
    assert_eq(fp.is_odd_choice().to_bool(), (k & 1UL) == 1UL)
    let fn_v = FnP256::from_u64(k)
    assert_eq(fn_v.to_u256(), @core.U256::from_u64(k))
    assert_eq(fn_v.is_odd_choice().to_bool(), (k & 1UL) == 1UL)
  }

  // Reject >= p and >= n on checked constructors
  assert_eq(
    FpP256::from_u256_checked(p),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(
    FnP256::from_u256_checked(n),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(NonZeroScalarP256::from_fn(FnP256::zero()), None)

  // Verify P-256 generator G satisfies y^2 = x^3 - 3x + b (mod p)
  let gx = FpP256::from_u256_checked(
    @core.U256::from_hex_be(
      "6b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c296",
    ).unwrap(),
  ).unwrap()
  let gy = FpP256::from_u256_checked(
    @core.U256::from_hex_be(
      "4fe342e2fe1a7f9b8ee7eb4a7c0f9e162bce33576b315ececbb6406837bf51f5",
    ).unwrap(),
  ).unwrap()
  let b_const = FpP256::from_u256_checked(
    @core.U256::from_hex_be(
      "5ac635d8aa3a93e7b3ebbd55769886bc651d06b0cc53b0f63bce3c3e27d2604b",
    ).unwrap(),
  ).unwrap()
  let three = FpP256::from_u64(3UL)
  let rhs = gx.sqr().mul(gx).sub(three.mul(gx)).add(b_const)
  assert_eq(gy.sqr(), rhs)

  // sqrt_opt: residues and non-residues
  assert_eq(FpP256::zero().sqrt_opt(), Some(FpP256::zero()))
  let sqrt_rhs = rhs.sqrt_opt().unwrap()
  assert_eq(sqrt_rhs.sqr(), rhs)
  assert_true(sqrt_rhs == gy || sqrt_rhs == gy.neg())
  assert_eq(FpP256::one().neg().sqrt_opt(), None)
  assert_eq(rhs.neg().sqrt_opt(), None)

  // inv_ct(0) == 0; x * inv_ct(x) == 1
  assert_eq(FpP256::zero().inv_ct(), FpP256::zero())
  assert_eq(FnP256::zero().inv_ct(), FnP256::zero())

  let fp_samples : Array[FpP256] = [
    FpP256::zero(),
    FpP256::one(),
    FpP256::from_u64(2UL),
    FpP256::one().neg(),
    FpP256::from_u64(2UL).neg(),
    gx,
    gy,
    b_const,
  ]
  for a in fp_samples {
    let ba = u256_to_bi(a.to_u256())
    assert_eq(u256_to_bi(a.neg().to_u256()), (bi_p - ba) % bi_p)
    if a != FpP256::zero() {
      assert_eq(a.mul(a.inv_ct()), FpP256::one())
    }
    for b in fp_samples {
      let bb = u256_to_bi(b.to_u256())
      assert_eq(u256_to_bi(a.add(b).to_u256()), (ba + bb) % bi_p)
      assert_eq(u256_to_bi(a.sub(b).to_u256()), (ba - bb + bi_p) % bi_p)
      assert_eq(u256_to_bi(a.mul(b).to_u256()), (ba * bb) % bi_p)
    }
  }

  let fn_samples : Array[FnP256] = [
    FnP256::zero(),
    FnP256::one(),
    FnP256::from_u64(2UL),
    FnP256::from_u256_checked(p256_half_n()).unwrap(),
    FnP256::from_u256_checked(p256_half_n().wrapping_add(@core.U256::one())).unwrap(),
    FnP256::one().neg(),
  ]
  for a in fn_samples {
    let ba = u256_to_bi(a.to_u256())
    assert_eq(u256_to_bi(a.neg().to_u256()), (bi_n - ba) % bi_n)
    if a != FnP256::zero() {
      let nz = a.to_nonzero().unwrap()
      assert_eq(nz.mul(nz.inv()).to_fn(), FnP256::one())
    }
    for b in fn_samples {
      let bb = u256_to_bi(b.to_u256())
      assert_eq(u256_to_bi(a.add(b).to_u256()), (ba + bb) % bi_n)
      assert_eq(u256_to_bi(a.sub(b).to_u256()), (ba - bb + bi_n) % bi_n)
      assert_eq(u256_to_bi(a.mul(b).to_u256()), (ba * bb) % bi_n)
    }
  }

  // Named crossing fp_to_fn_p256 explicitly handling x_R >= n
  assert_eq(fp_to_fn_p256(FpP256::from_u256_checked(n).unwrap()), FnP256::zero())
  let fp_n_p9 = FpP256::from_u256_checked(
    n.wrapping_add(@core.U256::from_u64(9UL)),
  ).unwrap()
  assert_eq(fp_to_fn_p256(fp_n_p9), FnP256::from_u64(9UL))
  assert_eq(
    u256_to_bi(fp_to_fn_p256(FpP256::one().neg()).to_u256()),
    (bi_p - @bigint.BigInt::from_int(1)) % bi_n,
  )

  // bits2int_mod_n_p256 on 0, n-1, n, n+1, 2^256-1
  for z in [
    @core.U256::zero(),
    n.wrapping_sub(@core.U256::one()),
    n,
    n.wrapping_add(@core.U256::one()),
    @core.U256::max(),
  ] {
    let got = bits2int_mod_n_p256(z.to_digest32_be())
    assert_eq(u256_to_bi(got.to_u256()), u256_to_bi(z) % bi_n)
  }

  // Low-S normalization boundaries
  let s_one = NonZeroScalarP256::from_u256_checked(@core.U256::one()).unwrap()
  let s_half = NonZeroScalarP256::from_u256_checked(p256_half_n()).unwrap()
  let s_half_p1 = NonZeroScalarP256::from_u256_checked(
    p256_half_n().wrapping_add(@core.U256::one()),
  ).unwrap()
  let s_max = s_one.neg()
  assert_true(is_low_s_p256(s_one))
  assert_true(is_low_s_p256(s_half))
  assert_false(is_low_s_p256(s_half_p1))
  assert_false(is_low_s_p256(s_max))
  assert_eq(normalize_low_s_p256(s_half), (s_half, false))
  assert_eq(normalize_low_s_p256(s_half_p1), (s_half, true))
  assert_eq(normalize_low_s_p256(s_max), (s_one, true))

  // SecretScalarP256 discipline
  match SecretScalarP256::from_be_bytes(@core.U256::zero().to_be_bytes()) {
    Err(e) => assert_eq(e, @crypto_types.ProtocolErrorCode::InvalidEncoding)
    Ok(_) => fail("expected zero P-256 secret scalar rejection")
  }
  match SecretScalarP256::from_be_bytes(n.to_be_bytes()) {
    Err(e) => assert_eq(e, @crypto_types.ProtocolErrorCode::InvalidEncoding)
    Ok(_) => fail("expected >= n P-256 secret scalar rejection")
  }
  let sec1 = SecretScalarP256::from_be_bytes(s_half.to_be_bytes()).unwrap()
  let sec1_nz = SecretScalarP256::from_nonzero(s_half)
  let sec2 = SecretScalarP256::from_nonzero(s_one)
  assert_true(sec1.ct_eq(sec1_nz).to_bool())
  assert_false(sec1.ct_eq(sec2).to_bool())
  assert_eq(sec1.key_material_fingerprint(), sec1_nz.key_material_fingerprint())
  let k_sec1 = sec1.derive_rfc6979_k(@crypto_types.Digest32::zero()).unwrap()
  let s_sec1 = SecretScalarP256::ct_sign_s(
    k_sec1,
    s_one,
    sec1,
    FnP256::zero(),
  ).unwrap()
  assert_eq(
    s_sec1,
    SecretScalarP256::ct_sign_s(k_sec1, s_one, sec1_nz, FnP256::zero()).unwrap(),
  )
}

///|
test "ALG-Q1: exhaustive Fp79 and Fn67 arithmetic, sqrt_opt, and curve-params toy vectors" {
  // Exhaustive Fp79: all 79 x 79 pairs + inv_ct + sqrt_opt
  let mut qr_count = 0
  let mut curve_valid_x_count = 0
  let seven = Fp79::from_int_checked(7).unwrap()
  for i = 0; i < 79; i = i + 1 {
    let a = Fp79::from_int_checked(i).unwrap()
    assert_eq(a.neg().to_int(), (79 - i) % 79)
    if i == 0 {
      assert_eq(a.inv_ct(), Fp79::zero())
    } else {
      assert_eq(a.mul(a.inv_ct()), Fp79::one())
    }
    match a.sqrt_opt() {
      Some(y) => {
        assert_eq(y.sqr(), a)
        qr_count = qr_count + 1
      }
      None => ()
    }
    // Check E(F_79): y^2 = x^3 + 7 has exactly 33 valid x values (66 affine + O = 67)
    let rhs = a.sqr().mul(a).add(seven)
    match rhs.sqrt_opt() {
      Some(y) => {
        assert_eq(y.sqr(), rhs)
        curve_valid_x_count = curve_valid_x_count + 1
      }
      None => ()
    }
    for j = 0; j < 79; j = j + 1 {
      let b = Fp79::from_int_checked(j).unwrap()
      assert_eq(a.add(b).to_int(), (i + j) % 79)
      assert_eq(a.sub(b).to_int(), (i - j + 79) % 79)
      assert_eq(a.mul(b).to_int(), (i * j) % 79)
    }
  }
  assert_eq(qr_count, 40) // 0 + 39 non-zero QRs
  assert_eq(curve_valid_x_count, 33) // 33 * 2 = 66 affine points + O = 67
  // Pinned non-residues on E(F_79): x in {0, 2, 3, 4, 5}
  for bad_x in [0, 2, 3, 4, 5] {
    let x = Fp79::from_int_checked(bad_x).unwrap()
    assert_eq(x.sqr().mul(x).add(seven).sqrt_opt(), None)
  }

  // Exhaustive Fn67: all 67 x 67 pairs + inv_ct
  for i = 0; i < 67; i = i + 1 {
    let a = Fn67::from_int_checked(i).unwrap()
    assert_eq(a.neg().to_int(), (67 - i) % 67)
    if i == 0 {
      assert_eq(a.inv_ct(), Fn67::zero())
      assert_eq(a.to_nonzero(), None)
    } else {
      let nz = a.to_nonzero().unwrap()
      assert_eq(nz.mul(nz.inv()).to_fn(), Fn67::one())
    }
    for j = 0; j < 67; j = j + 1 {
      let b = Fn67::from_int_checked(j).unwrap()
      assert_eq(a.add(b).to_int(), (i + j) % 67)
      assert_eq(a.sub(b).to_int(), (i - j + 67) % 67)
      assert_eq(a.mul(b).to_int(), (i * j) % 67)
    }
  }

  // Pinned toy adversarial vectors from curve-params.json
  assert_eq(fp79_to_fn67(Fp79::from_int_checked(75).unwrap()).to_int(), 8)
  assert_eq(fp79_to_fn67(Fp79::from_int_checked(68).unwrap()).to_int(), 1)
  let s47 = NonZeroScalar67::from_u64_checked(47UL).unwrap()
  let (s20, was_high) = normalize_low_s_fn67(s47)
  assert_true(was_high)
  assert_eq(s20.to_u64(), 20UL)
  assert_true(is_low_s_fn67(s20))
  let s33 = NonZeroScalar67::from_u64_checked(33UL).unwrap()
  assert_eq(normalize_low_s_fn67(s33), (s33, false))
  let s34 = NonZeroScalar67::from_u64_checked(34UL).unwrap()
  assert_eq(normalize_low_s_fn67(s34), (s33, true))

  // Exhaustive 7-bit bits2int over all 256 byte values
  for b = 0; b < 256; b = b + 1 {
    let got = bits2int_7bit_mod_67(b.to_byte()).to_int()
    assert_eq(got, (b >> 1) % 67)
  }
}

///|
test "SCR-008: 4-target bit-exact deterministic field corpus fingerprint" {
  let buf : Array[Byte] = []
  let push_bytes = fn(bs : Bytes) {
    for i = 0; i < bs.length(); i = i + 1 {
      buf.push(bs[i])
    }
  }
  let sp = secp256k1_p()
  let sn = secp256k1_n()
  let pp = p256_p()
  let pn = p256_n()
  for x in build_u512_stress_corpus(sp) {
    push_bytes(reduce_u512_mod_p_secp256k1(x).to_be_bytes())
  }
  for x in build_u512_stress_corpus(sn) {
    push_bytes(reduce_u512_mod_n_secp256k1(x).to_be_bytes())
  }
  for x in build_u512_stress_corpus(pp) {
    push_bytes(reduce_u512_mod_p_p256(x).to_be_bytes())
  }
  for x in build_u512_stress_corpus(pn) {
    push_bytes(reduce_u512_mod_n_p256(x).to_be_bytes())
  }
  push_bytes(FpSecp256k1::from_u64(7UL).inv_ct().to_be_bytes())
  push_bytes(FnSecp256k1::from_u64(7UL).inv_ct().to_be_bytes())
  push_bytes(FpP256::from_u64(7UL).inv_ct().to_be_bytes())
  push_bytes(FnP256::from_u64(7UL).inv_ct().to_be_bytes())
  push_bytes(FpSecp256k1::from_u64(4UL).sqrt_opt().unwrap().to_be_bytes())
  push_bytes(FpP256::from_u64(4UL).sqrt_opt().unwrap().to_be_bytes())

  let digest = test_sha256_field(Bytes::from_array(buf))
  assert_eq(
    digest,
    "99bff527be275fc6d32c7269118c67e11cfb79fdb71734d1d3aeadb5e4981737",
  )
}

///|
fn hc_splitmix64(state : Ref[UInt64]) -> UInt64 {
  state.val = state.val + 0x9E37_79B9_7F4A_7C15UL
  let mut z = state.val
  z = (z ^ (z >> 30)) * 0xBF58_476D_1CE4_E5B9UL
  z = (z ^ (z >> 27)) * 0x94D0_49BB_1331_11EBUL
  z ^ (z >> 31)
}

///|
fn hc_rand_u256_below(state : Ref[UInt64], m : @core.U256) -> @core.U256 {
  let u = @core.U256::from_limbs(
    hc_splitmix64(state),
    hc_splitmix64(state),
    hc_splitmix64(state),
    hc_splitmix64(state),
  )
  ct_sub_if_ge(u, m)
}

///|
test "RUNG1: fe9_secp and fe9_p256 exact bit-equivalence vs U512/CIOS references" {
  let rng : Ref[UInt64] = { val: 0x5E10_FE90_2026_0001UL }
  let sp = secp256k1_p()
  let pp = p256_p()

  // Edge cases for secp256k1
  let k1_edges : Array[@core.U256] = [
    @core.U256::zero(),
    @core.U256::one(),
    @core.U256::from_u64(2UL),
    @core.U256::from_u64(21UL),
    sp.sbb(@core.U256::one(), 0UL).value,
    sp.sbb(@core.U256::from_u64(2UL), 0UL).value,
    @core.U256::from_limbs(0UL, 0UL, 0UL, 0x8000_0000_0000_0000UL),
    @core.U256::from_limbs(
      0xFFFF_FFFF_FFFF_FFFFUL,
      0xFFFF_FFFF_FFFF_FFFFUL,
      0xFFFF_FFFF_FFFF_FFFFUL,
      0x7FFF_FFFF_FFFF_FFFFUL,
    ),
  ]
  for _i = 0; _i < 120; _i = _i + 1 {
    k1_edges.push(hc_rand_u256_below(rng, sp))
  }
  let fa = fe9_secp_zero()
  let fb = fe9_secp_zero()
  let fo = fe9_secp_zero()
  let mut kb_idx = 3
  for i = 0; i < k1_edges.length(); i = i + 1 {
    let ua = k1_edges[i]
    let ub = k1_edges[kb_idx]
    kb_idx = kb_idx + 7
    if kb_idx >= k1_edges.length() {
      kb_idx = kb_idx - k1_edges.length()
    }
    fe9_secp_from_u256(fa, ua)
    fe9_secp_from_u256(fb, ub)
    assert_eq(fe9_secp_to_u256(fa), ua)

    // mul vs reduce_u512_mod_p_secp256k1
    let ref_mul = reduce_u512_mod_p_secp256k1(ua.mul_wide(ub)).to_u256()
    fe9_secp_mul(fo, fa, fb)
    assert_eq(fe9_secp_to_u256(fo), ref_mul)
    // Aliasing safety (out == a)
    let fa_alias = fe9_secp_zero()
    fe9_secp_copy(fa_alias, fa)
    fe9_secp_mul(fa_alias, fa_alias, fb)
    assert_eq(fe9_secp_to_u256(fa_alias), ref_mul)

    // sqr vs mul(a, a)
    let ref_sqr = reduce_u512_mod_p_secp256k1(ua.square_wide()).to_u256()
    fe9_secp_sqr(fo, fa)
    assert_eq(fe9_secp_to_u256(fo), ref_sqr)

    // add, sub, neg, dbl, mul_small(21)
    let pa = FpSecp256k1::from_u256_checked(ua).unwrap()
    let pb = FpSecp256k1::from_u256_checked(ub).unwrap()
    fe9_secp_add(fo, fa, fb)
    assert_eq(fe9_secp_to_u256(fo), pa.add(pb).to_u256())
    fe9_secp_sub(fo, fa, fb)
    assert_eq(fe9_secp_to_u256(fo), pa.sub(pb).to_u256())
    fe9_secp_neg(fo, fa)
    assert_eq(fe9_secp_to_u256(fo), pa.neg().to_u256())
    fe9_secp_dbl(fo, fa)
    assert_eq(fe9_secp_to_u256(fo), pa.add(pa).to_u256())
    fe9_secp_mul_small(fo, fa, 21UL)
    assert_eq(
      fe9_secp_to_u256(fo),
      pa.mul(FpSecp256k1::from_u64(21UL)).to_u256(),
    )
  }

  // Edge cases for P-256 Solinas reduction (including 2^96, 2^192, 2^224, p-1, (p-1)^2)
  let p256_edges : Array[@core.U256] = [
    @core.U256::zero(),
    @core.U256::one(),
    @core.U256::from_u64(2UL),
    @core.U256::from_u64(3UL),
    pp.sbb(@core.U256::one(), 0UL).value,
    pp.sbb(@core.U256::from_u64(2UL), 0UL).value,
    @core.U256::from_limbs(0xFFFF_FFFF_FFFF_FFFFUL, 0x0000_0000_FFFF_FFFFUL, 0UL, 0UL),
    @core.U256::from_limbs(0UL, 0x0000_0001_0000_0000UL, 0UL, 0UL),
    @core.U256::from_limbs(0UL, 0UL, 0UL, 0x0000_0000_0000_0001UL),
    @core.U256::from_limbs(0UL, 0UL, 0UL, 0xFFFF_FFFF_0000_0000UL),
    @core.U256::from_limbs(0UL, 0UL, 0UL, 0x8000_0000_0000_0000UL),
    @core.U256::from_limbs(
      0xFFFF_FFFF_FFFF_FFFFUL,
      0xFFFF_FFFF_FFFF_FFFFUL,
      0xFFFF_FFFF_FFFF_FFFFUL,
      0x7FFF_FFFF_FFFF_FFFFUL,
    ),
  ]
  for _i = 0; _i < 150; _i = _i + 1 {
    p256_edges.push(hc_rand_u256_below(rng, pp))
  }
  let pfa = fe9_p256_zero()
  let pfb = fe9_p256_zero()
  let pfo = fe9_p256_zero()
  let mut pb_idx = 5
  for i = 0; i < p256_edges.length(); i = i + 1 {
    let ua = p256_edges[i]
    let ub = p256_edges[pb_idx]
    pb_idx = pb_idx + 11
    if pb_idx >= p256_edges.length() {
      pb_idx = pb_idx - p256_edges.length()
    }
    let pa = FpP256::from_u256_checked(ua).unwrap()
    let pb = FpP256::from_u256_checked(ub).unwrap()
    fe9_p256_from_u256(pfa, ua)
    fe9_p256_from_u256(pfb, ub)
    assert_eq(fe9_p256_to_u256(pfa), ua)

    // mul vs CIOS FpP256::mul
    let ref_mul = pa.mul(pb).to_u256()
    fe9_p256_mul(pfo, pfa, pfb)
    assert_eq(fe9_p256_to_u256(pfo), ref_mul)
    let fa_alias = fe9_p256_zero()
    fe9_p256_copy(fa_alias, pfa)
    fe9_p256_mul(fa_alias, fa_alias, pfb)
    assert_eq(fe9_p256_to_u256(fa_alias), ref_mul)

    // sqr vs CIOS FpP256::sqr
    let ref_sqr = pa.sqr().to_u256()
    fe9_p256_sqr(pfo, pfa)
    assert_eq(fe9_p256_to_u256(pfo), ref_sqr)

    // add, sub, neg, dbl, mul3
    fe9_p256_add(pfo, pfa, pfb)
    assert_eq(fe9_p256_to_u256(pfo), pa.add(pb).to_u256())
    fe9_p256_sub(pfo, pfa, pfb)
    assert_eq(fe9_p256_to_u256(pfo), pa.sub(pb).to_u256())
    fe9_p256_neg(pfo, pfa)
    assert_eq(fe9_p256_to_u256(pfo), pa.neg().to_u256())
    fe9_p256_dbl(pfo, pfa)
    assert_eq(fe9_p256_to_u256(pfo), pa.add(pa).to_u256())
    fe9_p256_mul3(pfo, pfa)
    assert_eq(fe9_p256_to_u256(pfo), pa.add(pa).add(pa).to_u256())
  }
}

///|
test "RUNG1: inv_public (Binary Extended GCD) bit-identical to inv_ct on both curves" {
  let rng : Ref[UInt64] = { val: 0x5E10_1A00_2026_0002UL }
  let sn = secp256k1_n()
  let pn = p256_n()
  let k1_cands : Array[@core.U256] = [
    @core.U256::one(),
    @core.U256::from_u64(2UL),
    @core.U256::from_u64(3UL),
    @core.U256::from_u64(65537UL),
    secp256k1_half_n(),
    secp256k1_half_n().wrapping_add(@core.U256::one()),
    sn.sbb(@core.U256::one(), 0UL).value,
    sn.sbb(@core.U256::from_u64(2UL), 0UL).value,
    @core.U256::from_limbs(0UL, 0UL, 1UL, 0UL),
    @core.U256::from_limbs(0UL, 0UL, 0UL, 0x8000_0000_0000_0000UL),
  ]
  for _i = 0; _i < 100; _i = _i + 1 {
    let v = hc_rand_u256_below(rng, sn)
    if !@core.ct_is_zero_u256(v).to_bool() {
      k1_cands.push(v)
    }
  }
  for v in k1_cands {
    let nz = NonZeroScalarSecp256k1::from_u256_checked(v).unwrap()
    let inv_p = nz.inv_public()
    let inv_c = nz.inv()
    assert_eq(inv_p, inv_c)
    assert_eq(nz.mul(inv_p).to_fn(), FnSecp256k1::one())
  }

  let p256_cands : Array[@core.U256] = [
    @core.U256::one(),
    @core.U256::from_u64(2UL),
    @core.U256::from_u64(3UL),
    @core.U256::from_u64(65537UL),
    p256_half_n(),
    p256_half_n().wrapping_add(@core.U256::one()),
    pn.sbb(@core.U256::one(), 0UL).value,
    pn.sbb(@core.U256::from_u64(2UL), 0UL).value,
    @core.U256::from_limbs(0UL, 0UL, 1UL, 0UL),
    @core.U256::from_limbs(0UL, 0UL, 0UL, 0x8000_0000_0000_0000UL),
  ]
  for _i = 0; _i < 100; _i = _i + 1 {
    let v = hc_rand_u256_below(rng, pn)
    if !@core.ct_is_zero_u256(v).to_bool() {
      p256_cands.push(v)
    }
  }
  for v in p256_cands {
    let nz = NonZeroScalarP256::from_u256_checked(v).unwrap()
    let inv_p = nz.inv_public()
    let inv_c = nz.inv()
    assert_eq(inv_p, inv_c)
    assert_eq(nz.mul(inv_p).to_fn(), FnP256::one())
  }

  // Also verify fe9_secp_inv_public == fe9_secp_inv_ct and fe9_p256_inv_public == fe9_p256_inv_ct
  let fa_k1 = fe9_secp_zero()
  let ip_k1 = fe9_secp_zero()
  let ic_k1 = fe9_secp_zero()
  let fa_p2 = fe9_p256_zero()
  let ip_p2 = fe9_p256_zero()
  let ic_p2 = fe9_p256_zero()
  for i = 0; i < 20; i = i + 1 {
    let vk = k1_cands[i]
    fe9_secp_from_u256(fa_k1, vk)
    fe9_secp_inv_public(ip_k1, fa_k1)
    fe9_secp_inv_ct(ic_k1, fa_k1)
    assert_eq(fe9_secp_to_u256(ip_k1), fe9_secp_to_u256(ic_k1))
    let vp = p256_cands[i]
    fe9_p256_from_u256(fa_p2, vp)
    fe9_p256_inv_public(ip_p2, fa_p2)
    fe9_p256_inv_ct(ic_p2, fa_p2)
    assert_eq(fe9_p256_to_u256(ip_p2), fe9_p256_to_u256(ic_p2))
  }
}

///|
test "P0-1 & P0-2 (CAG-02/03): fe9 safe pub boundary, canonical reduction, mul_small overflow immunity, inv_public termination" {
  let sp = secp256k1_p()
  let pp = p256_p()
  let sn = secp256k1_n()
  let pn = p256_n()

  // 1. Short (< 9), overlong (> 9), and >29-bit limbs cleanly return None (zero native OOB UB!)
  assert_true(fe9_secp_from_raw_limbs([]) is None)
  assert_true(fe9_secp_from_raw_limbs([1UL, 2UL, 3UL]) is None)
  assert_true(fe9_secp_from_raw_limbs(FixedArray::make(8, 0UL)) is None)
  assert_true(fe9_p256_from_raw_limbs(FixedArray::make(8, 0UL)) is None)
  assert_true(fe9_secp_from_raw_limbs(FixedArray::make(10, 0UL)) is None)
  assert_true(fe9_p256_from_raw_limbs(FixedArray::make(10, 0UL)) is None)
  let bad_limb = FixedArray::make(9, 0UL)
  bad_limb[8] = 0x2000_0000UL // 2^29 (out of range!)
  assert_true(fe9_secp_from_raw_limbs(bad_limb) is None)
  assert_true(fe9_p256_from_raw_limbs(bad_limb) is None)

  // 2. Fe9TableSecp256k1 & Fe9TableP256 out-of-range bounds cleanly return false (zero native OOB UB!)
  let tbl_k1 = Fe9TableSecp256k1::new(4)
  let tmp_k1 = fe9_secp_zero()
  assert_false(tbl_k1.load_into(-1, tmp_k1))
  assert_false(tbl_k1.load_into(4, tmp_k1))
  assert_false(tbl_k1.store_from(-1, tmp_k1))
  assert_false(tbl_k1.store_from(4, tmp_k1))
  assert_false(
    Fe9TableSecp256k1::ct_lookup_comb_pair(tbl_k1, tbl_k1, 0, 1UL, tmp_k1, tmp_k1),
  )

  let tbl_p2 = Fe9TableP256::new(4)
  let tmp_p2 = fe9_p256_zero()
  assert_false(tbl_p2.load_into(-1, tmp_p2))
  assert_false(tbl_p2.load_into(4, tmp_p2))
  assert_false(tbl_p2.store_from(-1, tmp_p2))
  assert_false(tbl_p2.store_from(4, tmp_p2))
  assert_false(
    Fe9TableP256::ct_lookup_comb_pair(tbl_p2, tbl_p2, 0, 1UL, tmp_p2, tmp_p2),
  )

  // 3. Unreduced raw limbs equal to exact p and max 2^261-1 reduce canonically < p
  let p_secp_raw : FixedArray[UInt64] = [
    0x1FFF_FC2FUL, 0x1FFF_FFF7UL, 0x1FFF_FFFFUL, 0x1FFF_FFFFUL, 0x1FFF_FFFFUL,
    0x1FFF_FFFFUL, 0x1FFF_FFFFUL, 0x1FFF_FFFFUL, 0x00FF_FFFFUL,
  ]
  let reduced_p_k1 = fe9_secp_from_raw_limbs(p_secp_raw).unwrap()
  assert_true(fe9_secp_is_zero(reduced_p_k1))
  assert_eq(fe9_secp_to_fp(reduced_p_k1), FpSecp256k1::zero())

  let p_p256_raw : FixedArray[UInt64] = [
    0x1FFF_FFFFUL, 0x1FFF_FFFFUL, 0x1FFF_FFFFUL, 0x0000_01FFUL, 0x0000_0000UL,
    0x0000_0000UL, 0x0004_0000UL, 0x1FE0_0000UL, 0x00FF_FFFFUL,
  ]
  let reduced_p_p2 = fe9_p256_from_raw_limbs(p_p256_raw).unwrap()
  assert_true(fe9_p256_is_zero(reduced_p_p2))
  assert_eq(fe9_p256_to_fp(reduced_p_p2), FpP256::zero())

  // Maximal all-29-bit limbs (2^261 - 1) reduce cleanly < p (l0..l7 < 2^29, l8 < 2^24) and match BigInt
  let all29 = FixedArray::make(9, 0x1FFF_FFFFUL)
  let r_k1_max = fe9_secp_from_raw_limbs(all29).unwrap()
  assert_true(@core.ct_lt_u256(fe9_secp_to_u256(r_k1_max), sp).to_bool())
  for i = 0; i < 8; i = i + 1 {
    assert_true(r_k1_max.limbs[i] <= FE9_M29)
  }
  assert_true(r_k1_max.limbs[8] <= FE9_M24)
  let bi_max261 = (@bigint.BigInt::from_int(1) << 261) - @bigint.BigInt::from_int(1)
  assert_eq(u256_to_bi(fe9_secp_to_u256(r_k1_max)), bi_max261 % u256_to_bi(sp))

  let r_p2_max = fe9_p256_from_raw_limbs(all29).unwrap()
  assert_true(@core.ct_lt_u256(fe9_p256_to_u256(r_p2_max), pp).to_bool())
  for i = 0; i < 8; i = i + 1 {
    assert_true(r_p2_max.limbs[i] <= FE9_M29)
  }
  assert_true(r_p2_max.limbs[8] <= FE9_M24)
  assert_eq(u256_to_bi(fe9_p256_to_u256(r_p2_max)), bi_max261 % u256_to_bi(pp))

  // fe9_secp_from_u256 & fe9_p256_from_u256 canonicalize U256 >= p
  fe9_secp_from_u256(tmp_k1, sp)
  assert_true(fe9_secp_is_zero(tmp_k1))
  fe9_p256_from_u256(tmp_p2, pp)
  assert_true(fe9_p256_is_zero(tmp_p2))

  // 4. fe9_secp_mul_small handles ALL UInt64 k (0, 64, 65, 2^35, UInt64::MAX) with zero overflow
  let pm1_u = sp.sbb(@core.U256::one(), 0UL).value
  let pm1_fe = fe9_secp_zero()
  fe9_secp_from_u256(pm1_fe, pm1_u)
  let pm1_fp = FpSecp256k1::from_u256_checked(pm1_u).unwrap()
  let ks : Array[UInt64] = [
    0UL, 1UL, 3UL, 8UL, 21UL, 64UL, 65UL, 0x0000_0008_0000_0000UL,
    0xFFFF_FFFF_FFFF_FFFFUL,
  ]
  for k in ks {
    fe9_secp_mul_small(tmp_k1, pm1_fe, k)
    assert_eq(
      fe9_secp_to_u256(tmp_k1),
      pm1_fp.mul(FpSecp256k1::from_u64(k)).to_u256(),
    )
  }
  // Fixed branchless helpers mul3, mul8, mul21 match
  fe9_secp_mul3(tmp_k1, pm1_fe)
  assert_eq(
    fe9_secp_to_u256(tmp_k1),
    pm1_fp.mul(FpSecp256k1::from_u64(3UL)).to_u256(),
  )
  fe9_secp_mul8(tmp_k1, pm1_fe)
  assert_eq(
    fe9_secp_to_u256(tmp_k1),
    pm1_fp.mul(FpSecp256k1::from_u64(8UL)).to_u256(),
  )
  fe9_secp_mul21(tmp_k1, pm1_fe)
  assert_eq(
    fe9_secp_to_u256(tmp_k1),
    pm1_fp.mul(FpSecp256k1::from_u64(21UL)).to_u256(),
  )

  // 5. P0-2: inv_mod_odd_u256_public & fe9_*_inv_public terminate cleanly on 0, m, even m, non-coprime!
  assert_eq(inv_mod_odd_u256_public(@core.U256::zero(), sp), @core.U256::zero())
  assert_eq(inv_mod_odd_u256_public(sp, sp), @core.U256::zero())
  assert_eq(inv_mod_odd_u256_public(@core.U256::zero(), pp), @core.U256::zero())
  assert_eq(inv_mod_odd_u256_public(pp, pp), @core.U256::zero())
  assert_eq(inv_mod_odd_u256_public(@core.U256::zero(), sn), @core.U256::zero())
  assert_eq(inv_mod_odd_u256_public(sn, sn), @core.U256::zero())
  assert_eq(inv_mod_odd_u256_public(@core.U256::zero(), pn), @core.U256::zero())
  assert_eq(inv_mod_odd_u256_public(pn, pn), @core.U256::zero())
  // Non-coprime / even modulus / tiny modulus terminate cleanly returning zero
  assert_eq(
    inv_mod_odd_u256_public(@core.U256::from_u64(6UL), @core.U256::from_u64(15UL)),
    @core.U256::zero(),
  )
  assert_eq(
    inv_mod_odd_u256_public(@core.U256::from_u64(3UL), @core.U256::from_u64(16UL)),
    @core.U256::zero(),
  )
  // 1 and m-1 invert cleanly
  assert_eq(inv_mod_odd_u256_public(@core.U256::one(), sp), @core.U256::one())
  assert_eq(inv_mod_odd_u256_public(pm1_u, sp), pm1_u)
  // fe9_*_inv_public on zero terminates immediately returning canonical zero
  let inv_out_k1 = fe9_secp_zero()
  fe9_secp_inv_public(inv_out_k1, fe9_secp_zero())
  assert_true(fe9_secp_is_zero(inv_out_k1))
  let inv_out_p2 = fe9_p256_zero()
  fe9_p256_inv_public(inv_out_p2, fe9_p256_zero())
  assert_true(fe9_p256_is_zero(inv_out_p2))
  // fe9_*_wipe clears all limbs
  fe9_secp_wipe(pm1_fe)
  assert_true(fe9_secp_is_zero(pm1_fe))
  fe9_p256_set_u64(tmp_p2, 42UL)
  fe9_p256_wipe(tmp_p2)
  assert_true(fe9_p256_is_zero(tmp_p2))
}

///|
test "SOL-01 & LOW-01: Fe9Table allocation bounds/overflow guards and exact small-modulus inv_mod_odd_u256_public" {
  // 1. Fe9TableSecp256k1 & Fe9TableP256::new_checked reject negative, >max, and Int*9 overflow boundaries
  assert_true(Fe9TableSecp256k1::new_checked(-1) is None)
  assert_true(Fe9TableSecp256k1::new_checked(-2_147_483_648) is None)
  assert_true(Fe9TableSecp256k1::new_checked(FE9_TABLE_MAX_COUNT + 1) is None)
  assert_true(Fe9TableSecp256k1::new_checked(238_609_295) is None)
  assert_true(Fe9TableSecp256k1::new_checked(2_147_483_647) is None)
  assert_true(Fe9TableP256::new_checked(-1) is None)
  assert_true(Fe9TableP256::new_checked(FE9_TABLE_MAX_COUNT + 1) is None)
  assert_true(Fe9TableP256::new_checked(238_609_295) is None)

  // 2. Zero and boundary valid sizes work cleanly without OOB UB
  let t_zero = Fe9TableSecp256k1::new_checked(0).unwrap()
  assert_eq(t_zero.len(), 0)
  let tmp = fe9_secp_zero()
  assert_false(t_zero.load_into(0, tmp))
  assert_false(t_zero.store_from(0, tmp))
  assert_true(t_zero.copy_range_from(0, t_zero, 0, 0))
  assert_false(t_zero.copy_range_from(0, t_zero, 0, 1))

  let t_max = Fe9TableSecp256k1::new_checked(FE9_TABLE_MAX_COUNT).unwrap()
  assert_eq(t_max.len(), FE9_TABLE_MAX_COUNT)
  let marker = fe9_secp_zero()
  fe9_secp_set_u64(marker, 0x123456UL)
  assert_true(t_max.store_from(FE9_TABLE_MAX_COUNT - 1, marker))
  assert_true(t_max.load_into(FE9_TABLE_MAX_COUNT - 1, tmp))
  assert_eq(fe9_secp_to_u256(tmp), @core.U256::from_u64(0x123456UL))
  assert_false(t_max.load_into(FE9_TABLE_MAX_COUNT, tmp))
  assert_false(t_max.store_from(FE9_TABLE_MAX_COUNT, tmp))
  t_max.wipe()

  let t_p2 = Fe9TableP256::new_checked(15).unwrap()
  let tmp_p2 = fe9_p256_zero()
  fe9_p256_set_u64(tmp_p2, 0xCAFEUL)
  assert_true(t_p2.store_from(14, tmp_p2))
  let out_p2 = fe9_p256_zero()
  assert_true(t_p2.load_into(14, out_p2))
  assert_eq(fe9_p256_to_u256(out_p2), @core.U256::from_u64(0xCAFEUL))
  assert_true(
    Fe9TableP256::ct_lookup_comb_pair(t_p2, t_p2, 0, 15UL, out_p2, tmp_p2),
  )
  assert_eq(fe9_p256_to_u256(out_p2), @core.U256::from_u64(0xCAFEUL))
  t_p2.wipe()

  // 3. Overflow-attack indices on copy_range_from & ct_lookup_comb_pair fail closed (no Int wraparound!)
  let t15 = Fe9TableSecp256k1::new(15)
  assert_false(t15.copy_range_from(2_147_483_640, t15, 0, 16))
  assert_false(t15.copy_range_from(0, t15, 2_147_483_640, 16))
  assert_false(t15.copy_range_from(10, t15, 0, 2_147_483_647))
  assert_false(t15.copy_range_from(-1, t15, 0, 1))
  assert_false(t15.copy_range_from(0, t15, -1, 1))
  assert_false(t15.copy_range_from(0, t15, 0, -1))
  assert_false(Fe9TableSecp256k1::ct_lookup_comb_pair(t15, t15, -1, 1UL, tmp, tmp))
  assert_false(Fe9TableSecp256k1::ct_lookup_comb_pair(t15, t15, 1, 1UL, tmp, tmp))
  assert_false(Fe9TableSecp256k1::ct_lookup_comb_pair(t15, t15, FE9_TABLE_MAX_COUNT, 1UL, tmp, tmp))
  assert_false(Fe9TableSecp256k1::ct_lookup_comb_pair(t15, t15, 2_147_483_647, 1UL, tmp, tmp))
  assert_false(Fe9TableSecp256k1::ct_lookup_comb_pair(t15, t15, 143_165_577, 1UL, tmp, tmp))
  assert_true(Fe9TableSecp256k1::ct_lookup_comb_pair(t15, t15, 0, 1UL, tmp, tmp))

  // 4. LOW-01: inv_mod_odd_u256_public handles huge 256-bit `a` on small odd moduli cleanly via exact binary remainder
  let max256 = @core.U256::from_limbs(
    0xFFFF_FFFF_FFFF_FFFFUL,
    0xFFFF_FFFF_FFFF_FFFFUL,
    0xFFFF_FFFF_FFFF_FFFFUL,
    0xFFFF_FFFF_FFFF_FFFFUL,
  )
  let huge_inputs : Array[@core.U256] = [
    max256,
    secp256k1_p(),
    p256_p(),
    @core.U256::from_limbs(0xDEAD_BEEF_CAFE_BABEUL, 0x1122_3344_5566_7788UL, 0x99AA_BBCC_DDEE_FF01UL, 0x7FFF_FFFF_FFFF_FFFFUL),
  ]
  let small_odd_mods : Array[UInt64] = [3UL, 5UL, 7UL, 15UL, 67UL, 79UL, 65537UL]
  for m_u64 in small_odd_mods {
    let m_u = @core.U256::from_u64(m_u64)
    let m_bi = BigInt::from_uint64(m_u64)
    for a in huge_inputs {
      let a_bi = u256_to_bi(a)
      let a_rem = a_bi % m_bi
      let got = inv_mod_odd_u256_public(a, m_u)
      let got_bi = u256_to_bi(got)
      if a_rem == BigInt::from_int(0) {
        assert_eq(got, @core.U256::zero())
      } else {
        // Verify gcd(a_rem, m) == 1 => (got * a) mod m == 1, else got == 0
        let mut g_a = a_rem
        let mut g_b = m_bi
        while g_b != BigInt::from_int(0) {
          let t = g_a % g_b
          g_a = g_b
          g_b = t
        }
        if g_a == BigInt::from_int(1) {
          assert_true(got_bi > BigInt::from_int(0) && got_bi < m_bi)
          assert_eq((got_bi * a_rem) % m_bi, BigInt::from_int(1))
        } else {
          assert_eq(got, @core.U256::zero())
        }
      }
    }
  }
}

///|
test "panic SOL-01: Fe9TableSecp256k1::new rejects negative count" {
  let _ = Fe9TableSecp256k1::new(-1)
}

///|
test "panic SOL-01: Fe9TableSecp256k1::new rejects oversized Int*9 overflow count" {
  let _ = Fe9TableSecp256k1::new(238_609_295)
}

///|
test "panic SOL-01: Fe9TableP256::new rejects negative count" {
  let _ = Fe9TableP256::new(-1)
}

///|
test "Bone 4a: LowSScalarSecp256k1 & LowSScalarP256 quotient laws q(j(x))=x, j(q(s))=min(s,n-s), boundary rejection" {
  let sn = secp256k1_n()
  let sh = secp256k1_half_n()
  let sh_plus1 = sh.wrapping_add(@core.U256::one())
  let sn_minus1 = sn.sbb(@core.U256::one(), 0UL).value

  // secp256k1 exact boundaries: 1, floor(n/2), floor(n/2)+1, n-1
  let k1_one = NonZeroScalarSecp256k1::from_u256_checked(@core.U256::one()).unwrap()
  let k1_half = NonZeroScalarSecp256k1::from_u256_checked(sh).unwrap()
  let k1_half1 = NonZeroScalarSecp256k1::from_u256_checked(sh_plus1).unwrap()
  let k1_nm1 = NonZeroScalarSecp256k1::from_u256_checked(sn_minus1).unwrap()

  // Checked admission accepts 1 and floor(n/2), rejects 0, floor(n/2)+1, n-1, n
  let low_k1_one = LowSScalarSecp256k1::from_nonzero_checked(k1_one).unwrap()
  let low_k1_half = LowSScalarSecp256k1::from_nonzero_checked(k1_half).unwrap()
  assert_true(low_k1_one.is_low_s())
  assert_true(low_k1_half.is_low_s())
  assert_eq(low_k1_one.as_nonzero(), k1_one)
  assert_eq(low_k1_half.as_nonzero(), k1_half)
  assert_true(LowSScalarSecp256k1::from_nonzero_checked(k1_half1) is None)
  assert_true(LowSScalarSecp256k1::from_nonzero_checked(k1_nm1) is None)
  assert_true(LowSScalarSecp256k1::from_u256_checked(@core.U256::zero()) is Err(_))
  assert_true(LowSScalarSecp256k1::from_u256_checked(sh_plus1) is Err(_))
  assert_true(LowSScalarSecp256k1::from_u256_checked(sn_minus1) is Err(_))
  assert_true(LowSScalarSecp256k1::from_u256_checked(sn) is Err(_))
  assert_eq(
    LowSScalarSecp256k1::from_be_bytes(low_k1_half.to_be_bytes()),
    Ok(low_k1_half),
  )
  assert_true(LowSScalarSecp256k1::from_be_bytes(k1_half1.to_be_bytes()) is Err(_))

  // Split quotient laws: q(j(x)) = (x, false), q(s) = q(n-s), j(q(s)) = min(s, n-s)
  let (q_one, f_one) = normalize_low_s_typed_secp256k1(low_k1_one.as_nonzero())
  assert_eq(q_one, low_k1_one)
  assert_false(f_one)
  let (q_half, f_half) = normalize_low_s_typed_secp256k1(low_k1_half.as_nonzero())
  assert_eq(q_half, low_k1_half)
  assert_false(f_half)
  let (q_half1, f_half1) = normalize_low_s_typed_secp256k1(k1_half1)
  assert_eq(q_half1, low_k1_half)
  assert_true(f_half1)
  assert_eq(q_half1.as_nonzero(), k1_half1.neg())
  let (q_nm1, f_nm1) = normalize_low_s_typed_secp256k1(k1_nm1)
  assert_eq(q_nm1, low_k1_one)
  assert_true(f_nm1)
  assert_eq(q_nm1.as_nonzero(), k1_one)

  // ct_select on LowSScalarSecp256k1
  assert_eq(
    LowSScalarSecp256k1::ct_select(@core.Choice::from_bit(1UL), low_k1_one, low_k1_half),
    low_k1_one,
  )
  assert_eq(
    LowSScalarSecp256k1::ct_select(@core.Choice::from_bit(0UL), low_k1_one, low_k1_half),
    low_k1_half,
  )

  // P-256 exact boundaries: 1, floor(n/2), floor(n/2)+1, n-1
  let pn = p256_n()
  let ph = p256_half_n()
  let ph_plus1 = ph.wrapping_add(@core.U256::one())
  let pn_minus1 = pn.sbb(@core.U256::one(), 0UL).value
  let p2_one = NonZeroScalarP256::from_u256_checked(@core.U256::one()).unwrap()
  let p2_half = NonZeroScalarP256::from_u256_checked(ph).unwrap()
  let p2_half1 = NonZeroScalarP256::from_u256_checked(ph_plus1).unwrap()
  let p2_nm1 = NonZeroScalarP256::from_u256_checked(pn_minus1).unwrap()

  let low_p2_one = LowSScalarP256::from_nonzero_checked(p2_one).unwrap()
  let low_p2_half = LowSScalarP256::from_nonzero_checked(p2_half).unwrap()
  assert_true(low_p2_one.is_low_s())
  assert_true(low_p2_half.is_low_s())
  assert_true(LowSScalarP256::from_nonzero_checked(p2_half1) is None)
  assert_true(LowSScalarP256::from_nonzero_checked(p2_nm1) is None)
  assert_true(LowSScalarP256::from_u256_checked(@core.U256::zero()) is Err(_))
  assert_true(LowSScalarP256::from_u256_checked(ph_plus1) is Err(_))
  assert_true(LowSScalarP256::from_u256_checked(pn) is Err(_))
  assert_eq(
    LowSScalarP256::from_be_bytes(low_p2_half.to_be_bytes()),
    Ok(low_p2_half),
  )
  assert_true(LowSScalarP256::from_be_bytes(p2_half1.to_be_bytes()) is Err(_))

  let (pq_half, pf_half) = normalize_low_s_typed_p256(low_p2_half.as_nonzero())
  assert_eq(pq_half, low_p2_half)
  assert_false(pf_half)
  let (pq_half1, pf_half1) = normalize_low_s_typed_p256(p2_half1)
  assert_eq(pq_half1, low_p2_half)
  assert_true(pf_half1)
  let (pq_nm1, pf_nm1) = normalize_low_s_typed_p256(p2_nm1)
  assert_eq(pq_nm1, low_p2_one)
  assert_true(pf_nm1)

  // Randomized quotient/section laws over 80 samples per curve
  let rng : Ref[UInt64] = { val: 0x4A00_B04E_2026_1201UL }
  for _i = 0; _i < 80; _i = _i + 1 {
    let uk = hc_rand_u256_below(rng, sn)
    if !@core.ct_is_zero_u256(uk).to_bool() {
      let s = NonZeroScalarSecp256k1::from_u256_checked(uk).unwrap()
      let (q, was_hi) = normalize_low_s_typed_secp256k1(s)
      assert_true(q.is_low_s())
      assert_eq(was_hi, !is_low_s_secp256k1(s))
      // q ∘ j = id
      let (qj, qj_hi) = normalize_low_s_typed_secp256k1(q.as_nonzero())
      assert_eq(qj, q)
      assert_false(qj_hi)
      // C_2 invariance: q(s) = q(-s)
      let (q_neg, neg_hi) = normalize_low_s_typed_secp256k1(s.neg())
      assert_eq(q_neg, q)
      assert_eq(neg_hi, !was_hi)
      // Delegation parity with legacy normalize_low_s_secp256k1
      let (leg_s, leg_hi) = normalize_low_s_secp256k1(s)
      assert_eq(leg_s, q.as_nonzero())
      assert_eq(leg_hi, was_hi)
    }

    let up = hc_rand_u256_below(rng, pn)
    if !@core.ct_is_zero_u256(up).to_bool() {
      let s = NonZeroScalarP256::from_u256_checked(up).unwrap()
      let (q, was_hi) = normalize_low_s_typed_p256(s)
      assert_true(q.is_low_s())
      assert_eq(was_hi, !is_low_s_p256(s))
      let (qj, qj_hi) = normalize_low_s_typed_p256(q.as_nonzero())
      assert_eq(qj, q)
      assert_false(qj_hi)
      let (q_neg, neg_hi) = normalize_low_s_typed_p256(s.neg())
      assert_eq(q_neg, q)
      assert_eq(neg_hi, !was_hi)
      let (leg_s, leg_hi) = normalize_low_s_p256(s)
      assert_eq(leg_s, q.as_nonzero())
      assert_eq(leg_hi, was_hi)
    }
  }
}

///|
test "Bone 5a: SecretScalar* & SecretResidue* CT arithmetic, zero-residue handling, and ct_sign_s parity" {
  let sn = secp256k1_n()
  let pn = p256_n()
  let rng : Ref[UInt64] = { val: 0x5A00_B05E_2026_1201UL }
  let one_k1_sec = SecretScalarSecp256k1::from_be_bytes(
    @core.U256::one().to_be_bytes(),
  ).unwrap()
  let one_p2_sec = SecretScalarP256::from_be_bytes(
    @core.U256::one().to_be_bytes(),
  ).unwrap()

  // secp256k1: ct_inv, ct_mul_mod_n, ct_mul_secret, ct_add_mod_n (zero & non-zero), ct_sign_s
  for _i = 0; _i < 40; _i = _i + 1 {
    let uk = hc_rand_u256_below(rng, sn)
    let ud = hc_rand_u256_below(rng, sn)
    let ur = hc_rand_u256_below(rng, sn)
    let uz = hc_rand_u256_below(rng, sn)
    if @core.ct_is_zero_u256(uk).to_bool() ||
      @core.ct_is_zero_u256(ud).to_bool() ||
      @core.ct_is_zero_u256(ur).to_bool() {
      continue
    }
    let k_nz = NonZeroScalarSecp256k1::from_u256_checked(uk).unwrap()
    let d_nz = NonZeroScalarSecp256k1::from_u256_checked(ud).unwrap()
    let r_nz = NonZeroScalarSecp256k1::from_u256_checked(ur).unwrap()
    let z_fn = FnSecp256k1::from_u256_checked(uz).unwrap()
    let k_sec = SecretScalarSecp256k1::from_nonzero(k_nz)
    let d_sec = SecretScalarSecp256k1::from_nonzero(d_nz)

    // ct_inv & ct_mul_secret: k * k^{-1} == 1
    let k_inv_sec = k_sec.ct_inv()
    assert_true(k_sec.ct_mul_secret(k_inv_sec).ct_eq(one_k1_sec).to_bool())
    assert_true(
      k_inv_sec
      .ct_eq(SecretScalarSecp256k1::from_nonzero(k_nz.inv()))
      .to_bool(),
    )

    // ct_mul_mod_n: d * r mod n
    let rd_sec = d_sec.ct_mul_mod_n(r_nz)
    assert_true(
      rd_sec
      .ct_eq(SecretScalarSecp256k1::from_nonzero(d_nz.mul(r_nz)))
      .to_bool(),
    )

    // ct_add_mod_n zero case: rd + (-rd) == 0 => SecretResidue reports zero & None promotion
    let neg_rd_fn = d_nz.mul(r_nz).to_fn().neg()
    let zero_res = rd_sec.ct_add_mod_n(neg_rd_fn)
    assert_true(zero_res.is_zero_choice().to_bool())
    assert_true(zero_res.ct_to_secret_scalar() is None)
    assert_true(SecretScalarSecp256k1::ct_sign_s(k_sec, r_nz, d_sec, neg_rd_fn) is None)

    // ct_add_mod_n non-zero case + ct_sign_s exact parity with reference formula
    let expected_s = k_nz
      .inv()
      .to_fn()
      .mul(z_fn.add(r_nz.to_fn().mul(d_nz.to_fn())))
      .to_nonzero()
    let got_s = SecretScalarSecp256k1::ct_sign_s(k_sec, r_nz, d_sec, z_fn)
    assert_eq(got_s, expected_s)
  }

  // P-256: ct_inv, ct_mul_mod_n, ct_mul_secret, ct_add_mod_n (zero & non-zero), ct_sign_s
  for _i = 0; _i < 40; _i = _i + 1 {
    let uk = hc_rand_u256_below(rng, pn)
    let ud = hc_rand_u256_below(rng, pn)
    let ur = hc_rand_u256_below(rng, pn)
    let uz = hc_rand_u256_below(rng, pn)
    if @core.ct_is_zero_u256(uk).to_bool() ||
      @core.ct_is_zero_u256(ud).to_bool() ||
      @core.ct_is_zero_u256(ur).to_bool() {
      continue
    }
    let k_nz = NonZeroScalarP256::from_u256_checked(uk).unwrap()
    let d_nz = NonZeroScalarP256::from_u256_checked(ud).unwrap()
    let r_nz = NonZeroScalarP256::from_u256_checked(ur).unwrap()
    let z_fn = FnP256::from_u256_checked(uz).unwrap()
    let k_sec = SecretScalarP256::from_nonzero(k_nz)
    let d_sec = SecretScalarP256::from_nonzero(d_nz)

    let k_inv_sec = k_sec.ct_inv()
    assert_true(k_sec.ct_mul_secret(k_inv_sec).ct_eq(one_p2_sec).to_bool())
    assert_true(
      k_inv_sec.ct_eq(SecretScalarP256::from_nonzero(k_nz.inv())).to_bool(),
    )

    let rd_sec = d_sec.ct_mul_mod_n(r_nz)
    assert_true(
      rd_sec
      .ct_eq(SecretScalarP256::from_nonzero(d_nz.mul(r_nz)))
      .to_bool(),
    )

    let neg_rd_fn = d_nz.mul(r_nz).to_fn().neg()
    let zero_res = rd_sec.ct_add_mod_n(neg_rd_fn)
    assert_true(zero_res.is_zero_choice().to_bool())
    assert_true(zero_res.ct_to_secret_scalar() is None)
    assert_true(SecretScalarP256::ct_sign_s(k_sec, r_nz, d_sec, neg_rd_fn) is None)

    let expected_s = k_nz
      .inv()
      .to_fn()
      .mul(z_fn.add(r_nz.to_fn().mul(d_nz.to_fn())))
      .to_nonzero()
    let got_s = SecretScalarP256::ct_sign_s(k_sec, r_nz, d_sec, z_fn)
    assert_eq(got_s, expected_s)
  }

  // SecretScalar*::ct_comb_lookup bounds & mask parity
  let cx_k1 = Fe9TableSecp256k1::new(240)
  let cy_k1 = Fe9TableSecp256k1::new(240)
  let ox_k1 = fe9_secp_zero()
  let oy_k1 = fe9_secp_zero()
  let v_k1 = fe9_secp_zero()
  fe9_secp_set_u64(v_k1, 0x1111UL)
  assert_true(cx_k1.store_from(0, v_k1))
  fe9_secp_set_u64(v_k1, 0x2222UL)
  assert_true(cy_k1.store_from(0, v_k1))
  // Scalar = 1 => phase 0, group 0 has nibble 1 (mask = all-ones); phase 1, group 0 has nibble 0 (mask = 0)
  assert_eq(
    one_k1_sec.ct_comb_lookup(cx_k1, cy_k1, 0, 0, ox_k1, oy_k1),
    0xFFFF_FFFF_FFFF_FFFFUL,
  )
  assert_eq(fe9_secp_to_u256(ox_k1), @core.U256::from_u64(0x1111UL))
  assert_eq(fe9_secp_to_u256(oy_k1), @core.U256::from_u64(0x2222UL))
  assert_eq(one_k1_sec.ct_comb_lookup(cx_k1, cy_k1, 1, 0, ox_k1, oy_k1), 0UL)
  assert_eq(one_k1_sec.ct_comb_lookup(cx_k1, cy_k1, -1, 0, ox_k1, oy_k1), 0UL)
  assert_eq(one_k1_sec.ct_comb_lookup(cx_k1, cy_k1, 4, 0, ox_k1, oy_k1), 0UL)
  assert_eq(one_k1_sec.ct_comb_lookup(cx_k1, cy_k1, 0, 16, ox_k1, oy_k1), 0UL)

  let cx_p2 = Fe9TableP256::new(240)
  let cy_p2 = Fe9TableP256::new(240)
  let ox_p2 = fe9_p256_zero()
  let oy_p2 = fe9_p256_zero()
  let v_p2 = fe9_p256_zero()
  fe9_p256_set_u64(v_p2, 0x3333UL)
  assert_true(cx_p2.store_from(0, v_p2))
  fe9_p256_set_u64(v_p2, 0x4444UL)
  assert_true(cy_p2.store_from(0, v_p2))
  assert_eq(
    one_p2_sec.ct_comb_lookup(cx_p2, cy_p2, 0, 0, ox_p2, oy_p2),
    0xFFFF_FFFF_FFFF_FFFFUL,
  )
  assert_eq(fe9_p256_to_u256(ox_p2), @core.U256::from_u64(0x3333UL))
  assert_eq(fe9_p256_to_u256(oy_p2), @core.U256::from_u64(0x4444UL))
  assert_eq(one_p2_sec.ct_comb_lookup(cx_p2, cy_p2, 1, 0, ox_p2, oy_p2), 0UL)
}

///|
fn wb_bytes_to_hex(src : Bytes) -> String {
  let lut = "0123456789abcdef"
  let sb = StringBuilder(capacity=src.length() * 2)
  for i = 0; i < src.length(); i = i + 1 {
    let b = src[i].to_int()
    sb.write_char(lut.get_char((b >> 4) & 0xF).unwrap())
    sb.write_char(lut.get_char(b & 0xF).unwrap())
  }
  sb.to_string()
}

///|
fn wb_digest_from_hex(hex : String) -> @crypto_types.Digest32 {
  @crypto_types.Digest32::from_bytes(
    @core.U256::from_hex_be(hex).unwrap().to_be_bytes(),
  ).unwrap()
}

///|
test "Gate 5A: SecretScalar* derive_rfc6979_k KATs (RFC 6979 A.2.5 P-256 & secp256k1) and key_material_fingerprint" {
  // 0. Private FIPS 180-4 SHA-256 KATs (empty, "abc", 56-byte 2-block, and in-place aliasing)
  let sha_out = FixedArray::make(32, b'\x00')
  let empty_buf = FixedArray::make(0, b'\x00')
  secret_sha256_fixed(empty_buf, 0, sha_out)
  assert_eq(
    wb_bytes_to_hex(Bytes::from_array(sha_out)),
    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
  )
  let abc_b = b"abc"
  let abc_buf = FixedArray::make(3, b'\x00')
  for i = 0; i < 3; i = i + 1 {
    abc_buf[i] = abc_b[i]
  }
  secret_sha256_fixed(abc_buf, 3, sha_out)
  assert_eq(
    wb_bytes_to_hex(Bytes::from_array(sha_out)),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )
  let two_blk_b = b"abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq"
  let two_blk_buf = FixedArray::make(56, b'\x00')
  for i = 0; i < 56; i = i + 1 {
    two_blk_buf[i] = two_blk_b[i]
  }
  secret_sha256_fixed(two_blk_buf, 56, sha_out)
  assert_eq(
    wb_bytes_to_hex(Bytes::from_array(sha_out)),
    "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1",
  )
  // Aliasing: out == msg on 32-byte input
  let alias_buf = FixedArray::make(32, b'\x00')
  alias_buf[31] = b'\x01'
  secret_sha256_fixed(alias_buf, 32, alias_buf)
  assert_eq(
    wb_bytes_to_hex(Bytes::from_array(alias_buf)),
    "ec4916dd28fc4c10d78e287ca5d9cc51ee1ae73cbfde08c6b37324cbfaac8bc5",
  )

  // 1. P-256 RFC 6979 §A.2.5 KATs ("sample", "test", retries 0..2, and digest >= n bits2octets)
  let x_rfc_bytes = @core.U256::from_hex_be(
    "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721",
  ).unwrap().to_be_bytes()
  let x_one_bytes = @core.U256::one().to_be_bytes()
  let x_two_bytes = @core.U256::from_u64(2UL).to_be_bytes()
  let dig_sample = wb_digest_from_hex(
    "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf",
  )
  let dig_test = wb_digest_from_hex(
    "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08",
  )
  let dig_ff = wb_digest_from_hex(
    "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff",
  )

  let d_p2_rfc = SecretScalarP256::from_be_bytes(x_rfc_bytes).unwrap()
  let p256_kats : Array[(@crypto_types.Digest32, Int, String)] = [
    // RFC 6979 A.2.5 "sample"
    (dig_sample, 0, "a6e3c57dd01abe90086538398355dd4c3b17aa873382b0f24d6129493d8aad60"),
    (dig_sample, 1, "8e83dc490bc5fc4d5992bd63cd87f254adffcb930f8a8011702a88870f638fdb"),
    (dig_sample, 2, "7b8dc9ad8ce159abca1b9915fc1470e91d5ad2443b3032557e78f47e180ab702"),
    // RFC 6979 A.2.5 "test"
    (dig_test, 0, "d16b6ae827f17175e040871a1c7ec3500192c4c92677336ec2537acaee0008e0"),
    (dig_test, 1, "ed6fc87dcb558274e84d7d3799f12f8f279c07fa5301a7cd33f0ad9866cd8ca0"),
    (dig_test, 2, "10a9228c3b8f4976949c8375c3a49fb658c3283afe7280e492708e56c5e653df"),
    // Digest >= order (bits2octets reduction mod p256_n)
    (dig_ff, 0, "a2d7ccca091233c3888120593a491e2281e641361334223e6e5c3c7a217b7c8d"),
  ]
  for kat in p256_kats {
    let (dig, retry, want_hex) = kat
    let got_k = d_p2_rfc.derive_rfc6979_k(dig, retry_idx=retry).unwrap()
    assert_eq(got_k.inner.to_hex_be(), want_hex)
  }
  // Default retry_idx=0 matches explicit retry_idx=0
  assert_true(
    d_p2_rfc
    .derive_rfc6979_k(dig_sample)
    .unwrap()
    .ct_eq(d_p2_rfc.derive_rfc6979_k(dig_sample, retry_idx=0).unwrap())
    .to_bool(),
  )
  // Retry bounds on P-256 (unified SizeLimitExceeded for < 0 and > max, A2-13)
  assert_eq(
    d_p2_rfc.derive_rfc6979_k(dig_sample, retry_idx=-1) is Err(@crypto_types.ProtocolErrorCode::SizeLimitExceeded),
    true,
  )
  assert_eq(
    d_p2_rfc.derive_rfc6979_k(dig_sample, retry_idx=17) is Err(@crypto_types.ProtocolErrorCode::SizeLimitExceeded),
    true,
  )
  assert_true(d_p2_rfc.derive_rfc6979_k(dig_sample, retry_idx=16) is Ok(_))

  // 2. secp256k1 RFC 6979 KATs (priv=1 "sample" retries 0..2, digest >= n retries 0..2)
  let d_k1_one = SecretScalarSecp256k1::from_be_bytes(x_one_bytes).unwrap()
  let secp_kats : Array[(@crypto_types.Digest32, Int, String)] = [
    (dig_sample, 0, "0f23d7a2ba580b716ff2a03d43e26b3148eea2eb3a1fc6e7abf7cef3877b35be"),
    (dig_sample, 1, "58156259476fb9ff5093bd38a8277da74e2e8ef3234b3558707bdc3feb46d99d"),
    (dig_sample, 2, "690a246dcb65c9233435209a56481d30ada2119b3dd11d0ddfcd2134c54926f0"),
    (dig_ff, 0, "71139aac71b52f7d5961915af1b30f94baf35e39b0043c33d41a57d476a8905c"),
    (dig_ff, 1, "19cc9347ed732f3767db0ada1223abd6e4aa4a164499f28b9f373eb957054dc9"),
    (dig_ff, 2, "5ef6c90e521ded31fae9a687d3fbbf9039816c6e77ed053290477c28547750c6"),
  ]
  for kat in secp_kats {
    let (dig, retry, want_hex) = kat
    let got_k = d_k1_one.derive_rfc6979_k(dig, retry_idx=retry).unwrap()
    assert_eq(got_k.inner.to_hex_be(), want_hex)
  }
  assert_true(
    d_k1_one
    .derive_rfc6979_k(dig_sample)
    .unwrap()
    .ct_eq(d_k1_one.derive_rfc6979_k(dig_sample, retry_idx=0).unwrap())
    .to_bool(),
  )
  // Retry bounds on secp256k1 (unified SizeLimitExceeded for < 0 and > max, A2-13)
  assert_eq(
    d_k1_one.derive_rfc6979_k(dig_sample, retry_idx=-1) is Err(@crypto_types.ProtocolErrorCode::SizeLimitExceeded),
    true,
  )
  assert_eq(
    d_k1_one.derive_rfc6979_k(dig_sample, retry_idx=17) is Err(@crypto_types.ProtocolErrorCode::SizeLimitExceeded),
    true,
  )
  assert_true(d_k1_one.derive_rfc6979_k(dig_sample, retry_idx=16) is Ok(_))

  // 3. key_material_fingerprint: exact SHA-256 KATs, determinism, domain separation, distinctness, cross-curve parity
  let d_k1_rfc = SecretScalarSecp256k1::from_be_bytes(x_rfc_bytes).unwrap()
  let d_k1_two = SecretScalarSecp256k1::from_be_bytes(x_two_bytes).unwrap()
  let d_p2_one = SecretScalarP256::from_be_bytes(x_one_bytes).unwrap()
  let d_p2_two = SecretScalarP256::from_be_bytes(x_two_bytes).unwrap()

  let fp_k1_one = d_k1_one.key_material_fingerprint()
  let fp_p2_one = d_p2_one.key_material_fingerprint()
  let fp_k1_rfc = d_k1_rfc.key_material_fingerprint()
  let fp_p2_rfc = d_p2_rfc.key_material_fingerprint()
  let fp_k1_two = d_k1_two.key_material_fingerprint()
  let fp_p2_two = d_p2_two.key_material_fingerprint()

  assert_eq(fp_k1_one.length(), 32)
  assert_eq(fp_p2_one.length(), 32)
  // Exact match against independent SHA-256("silverfire.key_material_fp.v1" || 32-byte secret)
  assert_eq(
    wb_bytes_to_hex(fp_k1_one),
    "4b3ea392d2fc609af8edf5bb7ed8e30f8777a885fc6ac6586a4c0dc41b550499",
  )
  assert_eq(
    wb_bytes_to_hex(fp_k1_rfc),
    "cb17f84fc6e347458bb5ea1801f8d6f3d09e3b0abde6567d0890593132d00238",
  )
  // Domain separation: differs from raw SHA-256(32-byte secret)
  assert_not_eq(
    wb_bytes_to_hex(fp_k1_one),
    "ec4916dd28fc4c10d78e287ca5d9cc51ee1ae73cbfde08c6b37324cbfaac8bc5",
  )
  // Determinism & cross-curve consistency for identical secret scalar bytes
  assert_eq(fp_k1_one, d_k1_one.key_material_fingerprint())
  assert_eq(fp_k1_one, fp_p2_one)
  assert_eq(fp_k1_rfc, fp_p2_rfc)
  assert_eq(fp_k1_two, fp_p2_two)
  // Distinctness across different secrets
  assert_not_eq(fp_k1_one, fp_k1_two)
  assert_not_eq(fp_k1_one, fp_k1_rfc)
  assert_not_eq(fp_p2_one, fp_p2_rfc)
}

///|
test "Audit 01 F4 & Audit 02 INFO-1: Fe9Table overlapping forward/backward memmove copies and 64-bit secp256k1 m0inv" {
  // 1. Audit 02 INFO-1: verify k_secp256k1_n_m0inv is exact full 64-bit -n^{-1} mod 2^64
  let b64 = @bigint.BigInt::from_int(1) << 64
  assert_eq(
    (u256_to_bi(secp256k1_n()) * @bigint.BigInt::from_uint64(k_secp256k1_n_m0inv)) % b64,
    b64 - @bigint.BigInt::from_int(1),
  )
  assert_eq(k_secp256k1_n_m0inv & 0xFFFF_FFFFUL, 0x5588_B13FUL)

  // 2. Audit 01 F4: Fe9TableSecp256k1 overlapping backward (dst > src), forward (dst < src), same-offset, distinct-table
  let vals_k1 : Array[@core.U256] = []
  for i = 0; i < 8; i = i + 1 {
    let u = @core.U256::from_limbs(
      0x1000_0000_0000_0001UL + i.to_uint64() * 0x0101_0101UL,
      0x2000_0000_0000_0000UL + i.to_uint64() * 0x1111UL,
      0x3000_0000_0000_0000UL + i.to_uint64() * 0x2222UL,
      0x0000_0000_0000_0000UL + i.to_uint64(),
    )
    vals_k1.push(u)
  }

  // Overlapping right shift (dst_start = 2 > src_start = 0, count = 5) on same secp256k1 table
  let tk = Fe9TableSecp256k1::new(8)
  let fe_k = fe9_secp_zero()
  for i = 0; i < 8; i = i + 1 {
    fe9_secp_from_u256(fe_k, vals_k1[i])
    assert_true(tk.store_from(i, fe_k))
  }
  assert_true(tk.copy_range_from(2, tk, 0, 5))
  // Expected slots: [0, 1, 0, 1, 2, 3, 4, 7]
  let want_right = [0, 1, 0, 1, 2, 3, 4, 7]
  for i = 0; i < 8; i = i + 1 {
    assert_true(tk.load_into(i, fe_k))
    assert_eq(fe9_secp_to_u256(fe_k), vals_k1[want_right[i]])
  }

  // Single-slot right overlap (dst_start = 1 > src_start = 0, count = 6) after reset
  for i = 0; i < 8; i = i + 1 {
    fe9_secp_from_u256(fe_k, vals_k1[i])
    assert_true(tk.store_from(i, fe_k))
  }
  assert_true(tk.copy_range_from(1, tk, 0, 6))
  let want_right1 = [0, 0, 1, 2, 3, 4, 5, 7]
  for i = 0; i < 8; i = i + 1 {
    assert_true(tk.load_into(i, fe_k))
    assert_eq(fe9_secp_to_u256(fe_k), vals_k1[want_right1[i]])
  }

  // Overlapping left shift (dst_start = 0 < src_start = 2, count = 5) after reset
  for i = 0; i < 8; i = i + 1 {
    fe9_secp_from_u256(fe_k, vals_k1[i])
    assert_true(tk.store_from(i, fe_k))
  }
  assert_true(tk.copy_range_from(0, tk, 2, 5))
  let want_left = [2, 3, 4, 5, 6, 5, 6, 7]
  for i = 0; i < 8; i = i + 1 {
    assert_true(tk.load_into(i, fe_k))
    assert_eq(fe9_secp_to_u256(fe_k), vals_k1[want_left[i]])
  }

  // Same-offset self-copy no-op
  assert_true(tk.copy_range_from(2, tk, 2, 4))
  for i = 0; i < 8; i = i + 1 {
    assert_true(tk.load_into(i, fe_k))
    assert_eq(fe9_secp_to_u256(fe_k), vals_k1[want_left[i]])
  }

  // Distinct-table copy with dst_start > src_start
  let tk_dst = Fe9TableSecp256k1::new(8)
  assert_true(tk_dst.copy_range_from(3, tk, 0, 4))
  for i = 0; i < 4; i = i + 1 {
    assert_true(tk_dst.load_into(3 + i, fe_k))
    assert_eq(fe9_secp_to_u256(fe_k), vals_k1[want_left[i]])
  }

  // 3. Audit 01 F4: Fe9TableP256 overlapping backward (dst > src), forward (dst < src), same-offset
  let tp = Fe9TableP256::new(8)
  let fe_p = fe9_p256_zero()
  for i = 0; i < 8; i = i + 1 {
    fe9_p256_from_u256(fe_p, vals_k1[i])
    assert_true(tp.store_from(i, fe_p))
  }
  assert_true(tp.copy_range_from(2, tp, 0, 5))
  for i = 0; i < 8; i = i + 1 {
    assert_true(tp.load_into(i, fe_p))
    assert_eq(fe9_p256_to_u256(fe_p), vals_k1[want_right[i]])
  }

  for i = 0; i < 8; i = i + 1 {
    fe9_p256_from_u256(fe_p, vals_k1[i])
    assert_true(tp.store_from(i, fe_p))
  }
  assert_true(tp.copy_range_from(0, tp, 2, 5))
  for i = 0; i < 8; i = i + 1 {
    assert_true(tp.load_into(i, fe_p))
    assert_eq(fe9_p256_to_u256(fe_p), vals_k1[want_left[i]])
  }

  assert_true(tp.copy_range_from(1, tp, 1, 5))
  for i = 0; i < 8; i = i + 1 {
    assert_true(tp.load_into(i, fe_p))
    assert_eq(fe9_p256_to_u256(fe_p), vals_k1[want_left[i]])
  }
}

///|
test "SF-01: RFC 6979 branchless fixed window skips natural P-256 first-candidate rejection and rejects arbitrary orders" {
  assert_eq(SECRET_RFC6979_FIXED_EXTRA_ROUNDS, 4)

  // Natural P-256 first-candidate rejection fixture:
  // d = 1, digest = 0x...94695db3, retry_idx = 0
  // Step 0 produces 0xffffffff9ce94cb75a9d00b77d5e9bfb28c75875e806fcd298a4c856499489c4 >= p256_n (rejected),
  // Step 1 produces 0x3568cf63ebe2ada21805fe18189ea4b7212d1fe8cf877a7375b97154b5ada988 (accepted).
  let x_one = @core.U256::one()
  let d_p2_one = SecretScalarP256::from_be_bytes(x_one.to_be_bytes()).unwrap()
  let dig_rej = wb_digest_from_hex(
    "0000000000000000000000000000000000000000000000000000000094695db3",
  )

  // Independently confirm DRBG step 0 produces the rejected candidate >= p256_n.
  let v = FixedArray::make(32, b'\x01')
  let k = FixedArray::make(32, b'\x00')
  let seed = FixedArray::make(97, b'\x00')
  secret_u256_to_be_fixed(x_one, seed, 33)
  secret_u256_to_be_fixed(@core.U256::from_digest32_be(dig_rej), seed, 65)
  for i = 0; i < 32; i = i + 1 {
    seed[i] = v[i]
  }
  seed[32] = b'\x00'
  secret_hmac_sha256_k32(k, seed, 97, k)
  secret_hmac_sha256_k32(k, v, 32, v)
  for i = 0; i < 32; i = i + 1 {
    seed[i] = v[i]
  }
  seed[32] = b'\x01'
  secret_hmac_sha256_k32(k, seed, 97, k)
  secret_hmac_sha256_k32(k, v, 32, v)
  secret_hmac_sha256_k32(k, v, 32, v)
  let rejected_cand0 = secret_u256_from_be_fixed(v)
  assert_eq(
    rejected_cand0.to_hex_be(),
    "ffffffff9ce94cb75a9d00b77d5e9bfb28c75875e806fcd298a4c856499489c4",
  )
  assert_false(@core.ct_lt_u256(rejected_cand0, k_p256_n).to_bool())

  // Branchless fixed-window derivation must skip rejected_cand0 and emit exact step-1 candidate.
  let k0 = d_p2_one.derive_rfc6979_k(dig_rej, retry_idx=0).unwrap()
  assert_not_eq(k0.inner.to_hex_be(), rejected_cand0.to_hex_be())
  assert_eq(
    k0.inner.to_hex_be(),
    "3568cf63ebe2ada21805fe18189ea4b7212d1fe8cf877a7375b97154b5ada988",
  )
  // retry_idx=1 and retry_idx=2 confirm `accepted` did not increment on rejected step 0.
  let k1 = d_p2_one.derive_rfc6979_k(dig_rej, retry_idx=1).unwrap()
  assert_eq(
    k1.inner.to_hex_be(),
    "848559d3ade62332edff8132394d0ee85fa9388675b91a19a6936cad1015806e",
  )
  let k2 = d_p2_one.derive_rfc6979_k(dig_rej, retry_idx=2).unwrap()
  assert_eq(
    k2.inner.to_hex_be(),
    "155805b6d358e1a2786cb568eadc9acb05eeb15a0e973f0b964c7984590fc7b4",
  )

  // Unsupported / arbitrary orders MUST be rejected with InvalidEncoding.
  let bad_orders : Array[@core.U256] = [
    @core.U256::zero(),
    @core.U256::one(),
    @core.U256::from_u64(0x12345UL),
    k_p256_n.sbb(@core.U256::one(), 0UL).value,
    k_secp256k1_n.sbb(@core.U256::one(), 0UL).value,
  ]
  for bad_order in bad_orders {
    assert_true(
      secret_derive_rfc6979_u256(x_one, dig_rej, bad_order, 0)
      is Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
    )
  }
}

///|
test "R2 SafeGCD30: 1000+ random & boundary inversions across Fp/Fn secp256k1 and P-256 (CT == public, 0 -> 0, aliasing)" {
  let sp = secp256k1_p()
  let sn = secp256k1_n()
  let pp = p256_p()
  let pn = p256_n()
  let zero_u = @core.U256::zero()
  let one_u = @core.U256::one()

  // 1. Fail-closed 0 -> 0 across all CT and public entrypoints
  let z_k1 = fe9_secp_zero()
  let o_k1 = fe9_secp_zero()
  fe9_secp_set_u64(o_k1, 42UL)
  fe9_secp_inv_ct(o_k1, z_k1)
  assert_true(fe9_secp_is_zero(o_k1))
  fe9_secp_set_u64(o_k1, 42UL)
  fe9_secp_inv_public(o_k1, z_k1)
  assert_true(fe9_secp_is_zero(o_k1))

  let z_p2 = fe9_p256_zero()
  let o_p2 = fe9_p256_zero()
  fe9_p256_set_u64(o_p2, 42UL)
  fe9_p256_inv_ct(o_p2, z_p2)
  assert_true(fe9_p256_is_zero(o_p2))
  fe9_p256_set_u64(o_p2, 42UL)
  fe9_p256_inv_public(o_p2, z_p2)
  assert_true(fe9_p256_is_zero(o_p2))

  assert_eq(FnSecp256k1::zero().inv_ct(), FnSecp256k1::zero())
  assert_eq(FnP256::zero().inv_ct(), FnP256::zero())

  // Helper: deterministic edge + power-of-two + alternating + 1,000 PRNG candidates < m
  fn build_cands(m : @core.U256, seed : UInt64) -> Array[@core.U256] {
    let rng : Ref[UInt64] = { val: seed }
    let half_m = @core.U256::from_limbs(
      (m.l0 >> 1) | (m.l1 << 63),
      (m.l1 >> 1) | (m.l2 << 63),
      (m.l2 >> 1) | (m.l3 << 63),
      m.l3 >> 1,
    )
    let out : Array[@core.U256] = [
      one_u,
      @core.U256::from_u64(2UL),
      @core.U256::from_u64(3UL),
      @core.U256::from_u64(4UL),
      @core.U256::from_u64(0x1FFF_FFFFUL),
      @core.U256::from_u64(0x2000_0000UL),
      @core.U256::from_u64(0x3FFF_FFFFUL),
      @core.U256::from_u64(0x4000_0000UL),
      @core.U256::from_u64(0xFFFF_FFFF_FFFF_FFFFUL),
      @core.U256::from_limbs(0UL, 1UL, 0UL, 0UL),
      @core.U256::from_limbs(0UL, 0UL, 1UL, 0UL),
      @core.U256::from_limbs(0UL, 0UL, 0UL, 1UL),
      @core.U256::from_limbs(0UL, 0UL, 0UL, 0x8000_0000_0000_0000UL),
      @core.U256::from_limbs(
        0x5555_5555_5555_5555UL,
        0x5555_5555_5555_5555UL,
        0x5555_5555_5555_5555UL,
        0x5555_5555_5555_5555UL,
      ),
      @core.U256::from_limbs(
        0xAAAA_AAAA_AAAA_AAAAUL,
        0xAAAA_AAAA_AAAA_AAAAUL,
        0xAAAA_AAAA_AAAA_AAAAUL,
        0xAAAA_AAAA_AAAA_AAAAUL,
      ),
      half_m,
      half_m.wrapping_add(one_u),
      m.sbb(one_u, 0UL).value,
      m.sbb(@core.U256::from_u64(2UL), 0UL).value,
      m.sbb(@core.U256::from_u64(3UL), 0UL).value,
    ]
    // Powers of 2 (2^k and m - 2^k) across every 8th bit + 29/30/64 boundaries
    for bit = 0; bit < 256; bit = bit + 7 {
      let limb_idx = bit / 64
      let shift = bit % 64
      let bit_val = 1UL << shift
      let pow2 = match limb_idx {
        0 => @core.U256::from_limbs(bit_val, 0UL, 0UL, 0UL)
        1 => @core.U256::from_limbs(0UL, bit_val, 0UL, 0UL)
        2 => @core.U256::from_limbs(0UL, 0UL, bit_val, 0UL)
        _ => @core.U256::from_limbs(0UL, 0UL, 0UL, bit_val)
      }
      if @core.ct_lt_u256(pow2, m).to_bool() {
        out.push(pow2)
        let neg_pow2 = m.sbb(pow2, 0UL).value
        if !@core.ct_is_zero_u256(neg_pow2).to_bool() {
          out.push(neg_pow2)
        }
      }
    }
    // 1,000 deterministic PRNG values
    for _i = 0; _i < 1000; _i = _i + 1 {
      let v = hc_rand_u256_below(rng, m)
      if !@core.ct_is_zero_u256(v).to_bool() {
        out.push(v)
      }
    }
    out
  }

  // 2. FpSecp256k1 (fe9_secp_inv_ct, fe9_secp_inv_public, aliasing, a * inv == 1)
  let fa_k1 = fe9_secp_zero()
  let ic_k1 = fe9_secp_zero()
  let ip_k1 = fe9_secp_zero()
  let prod_k1 = fe9_secp_zero()
  let k1_p_cands = build_cands(sp, 0xA11CE_2026_0001UL)
  assert_true(k1_p_cands.length() > 1050)
  for idx = 0; idx < k1_p_cands.length(); idx = idx + 1 {
    let v = k1_p_cands[idx]
    fe9_secp_from_u256(fa_k1, v)
    fe9_secp_inv_ct(ic_k1, fa_k1)
    fe9_secp_inv_public(ip_k1, fa_k1)
    let u_ct = fe9_secp_to_u256(ic_k1)
    let u_pub = fe9_secp_to_u256(ip_k1)
    assert_eq(u_ct, u_pub)
    assert_true(@core.ct_lt_u256(u_ct, sp).to_bool())
    fe9_secp_mul(prod_k1, fa_k1, ic_k1)
    assert_eq(fe9_secp_to_u256(prod_k1), one_u)
    // Check in-place aliasing on first 16 edge cases
    if idx < 16 {
      fe9_secp_copy(prod_k1, fa_k1)
      fe9_secp_inv_ct(prod_k1, prod_k1)
      assert_eq(fe9_secp_to_u256(prod_k1), u_ct)
      fe9_secp_copy(prod_k1, fa_k1)
      fe9_secp_inv_public(prod_k1, prod_k1)
      assert_eq(fe9_secp_to_u256(prod_k1), u_pub)
    }
  }

  // 3. FpP256 (fe9_p256_inv_ct, fe9_p256_inv_public, aliasing, a * inv == 1)
  let fa_p2 = fe9_p256_zero()
  let ic_p2 = fe9_p256_zero()
  let ip_p2 = fe9_p256_zero()
  let prod_p2 = fe9_p256_zero()
  let p2_p_cands = build_cands(pp, 0xA11CE_2026_0002UL)
  assert_true(p2_p_cands.length() > 1050)
  for idx = 0; idx < p2_p_cands.length(); idx = idx + 1 {
    let v = p2_p_cands[idx]
    fe9_p256_from_u256(fa_p2, v)
    fe9_p256_inv_ct(ic_p2, fa_p2)
    fe9_p256_inv_public(ip_p2, fa_p2)
    let u_ct = fe9_p256_to_u256(ic_p2)
    let u_pub = fe9_p256_to_u256(ip_p2)
    assert_eq(u_ct, u_pub)
    assert_true(@core.ct_lt_u256(u_ct, pp).to_bool())
    fe9_p256_mul(prod_p2, fa_p2, ic_p2)
    assert_eq(fe9_p256_to_u256(prod_p2), one_u)
    if idx < 16 {
      fe9_p256_copy(prod_p2, fa_p2)
      fe9_p256_inv_ct(prod_p2, prod_p2)
      assert_eq(fe9_p256_to_u256(prod_p2), u_ct)
      fe9_p256_copy(prod_p2, fa_p2)
      fe9_p256_inv_public(prod_p2, prod_p2)
      assert_eq(fe9_p256_to_u256(prod_p2), u_pub)
    }
  }

  // 4. FnSecp256k1 & SecretScalarSecp256k1 (1000+ values)
  let k1_n_cands = build_cands(sn, 0xA11CE_2026_0003UL)
  assert_true(k1_n_cands.length() > 1050)
  let sec_one_k1 = SecretScalarSecp256k1::from_nonzero(
    NonZeroScalarSecp256k1::from_u256_checked(one_u).unwrap(),
  )
  for idx = 0; idx < k1_n_cands.length(); idx = idx + 1 {
    let v = k1_n_cands[idx]
    let f = FnSecp256k1::from_u256_checked(v).unwrap()
    let nz = f.to_nonzero().unwrap()
    let ic = f.inv_ct()
    let ip = nz.inv_public().to_fn()
    assert_eq(ic, ip)
    assert_eq(f.mul(ic), FnSecp256k1::one())
    if idx < 64 {
      let s = SecretScalarSecp256k1::from_nonzero(nz)
      let sinv = s.ct_inv()
      assert_eq(sinv.inner, ic.to_u256())
      assert_true(s.ct_mul_secret(sinv).ct_eq(sec_one_k1).to_bool())
    }
  }

  // 5. FnP256 & SecretScalarP256 (1000+ values)
  let p2_n_cands = build_cands(pn, 0xA11CE_2026_0004UL)
  assert_true(p2_n_cands.length() > 1050)
  let sec_one_p2 = SecretScalarP256::from_nonzero(
    NonZeroScalarP256::from_u256_checked(one_u).unwrap(),
  )
  for idx = 0; idx < p2_n_cands.length(); idx = idx + 1 {
    let v = p2_n_cands[idx]
    let f = FnP256::from_u256_checked(v).unwrap()
    let nz = f.to_nonzero().unwrap()
    let ic = f.inv_ct()
    let ip = nz.inv_public().to_fn()
    assert_eq(ic, ip)
    assert_eq(f.mul(ic), FnP256::one())
    if idx < 64 {
      let s = SecretScalarP256::from_nonzero(nz)
      let sinv = s.ct_inv()
      assert_eq(sinv.inner, ic.to_u256())
      assert_true(s.ct_mul_secret(sinv).ct_eq(sec_one_p2).to_bool())
    }
  }
  let _ = zero_u
}

///|
test "R2 Fe9 fused parallel reduction, direct sub/neg, and single-pass p256 mul3 vs BigInt oracle" {
  let sp = secp256k1_p()
  let pp = p256_p()
  let sp_bi = u256_to_bi(sp)
  let pp_bi = u256_to_bi(pp)
  let rng : Ref[UInt64] = { val: 0xF00D_CAFE_2026_0005UL }

  let k1_vals : Array[@core.U256] = [
    @core.U256::zero(),
    @core.U256::one(),
    @core.U256::from_u64(0x1FFF_FFFFUL),
    @core.U256::from_u64(0x2000_0000UL),
    @core.U256::from_u64(0x1_0000_03D1UL),
    sp.sbb(@core.U256::one(), 0UL).value,
    sp.sbb(@core.U256::from_u64(2UL), 0UL).value,
    sp.sbb(@core.U256::from_u64(0x1FFF_FFFFUL), 0UL).value,
    sp.sbb(@core.U256::from_u64(0x2000_0000UL), 0UL).value,
  ]
  for _i = 0; _i < 128; _i = _i + 1 {
    k1_vals.push(hc_rand_u256_below(rng, sp))
  }
  let fa = fe9_secp_zero()
  let fb = fe9_secp_zero()
  let fo = fe9_secp_zero()
  for i = 0; i < k1_vals.length(); i = i + 1 {
    let a = k1_vals[i]
    let b = k1_vals[(i * 7 + 3) % k1_vals.length()]
    let a_bi = u256_to_bi(a)
    let b_bi = u256_to_bi(b)
    fe9_secp_from_u256(fa, a)
    fe9_secp_from_u256(fb, b)
    // mul
    fe9_secp_mul(fo, fa, fb)
    assert_eq(u256_to_bi(fe9_secp_to_u256(fo)), (a_bi * b_bi) % sp_bi)
    assert_true(@core.ct_lt_u256(fe9_secp_to_u256(fo), sp).to_bool())
    // sqr
    fe9_secp_sqr(fo, fa)
    assert_eq(u256_to_bi(fe9_secp_to_u256(fo)), (a_bi * a_bi) % sp_bi)
    // sub (both directions + aliasing)
    fe9_secp_sub(fo, fa, fb)
    assert_eq(u256_to_bi(fe9_secp_to_u256(fo)), (a_bi - b_bi + sp_bi) % sp_bi)
    fe9_secp_sub(fo, fb, fa)
    assert_eq(u256_to_bi(fe9_secp_to_u256(fo)), (b_bi - a_bi + sp_bi) % sp_bi)
    // neg (including 0 and aliasing)
    fe9_secp_neg(fo, fa)
    assert_eq(u256_to_bi(fe9_secp_to_u256(fo)), (sp_bi - a_bi) % sp_bi)
    fe9_secp_copy(fo, fa)
    fe9_secp_neg(fo, fo)
    assert_eq(u256_to_bi(fe9_secp_to_u256(fo)), (sp_bi - a_bi) % sp_bi)
  }

  let p2_vals : Array[@core.U256] = [
    @core.U256::zero(),
    @core.U256::one(),
    @core.U256::from_u64(0x1FFF_FFFFUL),
    @core.U256::from_u64(0x2000_0000UL),
    @core.U256::from_limbs(0UL, 0x1_0000_0000UL, 0UL, 0UL),
    @core.U256::from_limbs(
      0xFFFF_FFFF_FFFF_FFFFUL,
      0x0000_0000_FFFF_FFFFUL,
      0UL,
      0UL,
    ),
    pp.sbb(@core.U256::one(), 0UL).value,
    pp.sbb(@core.U256::from_u64(2UL), 0UL).value,
    pp.sbb(@core.U256::from_u64(0x1FFF_FFFFUL), 0UL).value,
  ]
  for _i = 0; _i < 128; _i = _i + 1 {
    p2_vals.push(hc_rand_u256_below(rng, pp))
  }
  let pa = fe9_p256_zero()
  let pb = fe9_p256_zero()
  let po = fe9_p256_zero()
  for i = 0; i < p2_vals.length(); i = i + 1 {
    let a = p2_vals[i]
    let b = p2_vals[(i * 7 + 3) % p2_vals.length()]
    let a_bi = u256_to_bi(a)
    let b_bi = u256_to_bi(b)
    fe9_p256_from_u256(pa, a)
    fe9_p256_from_u256(pb, b)
    // mul (fused Stage 4+5A Solinas!)
    fe9_p256_mul(po, pa, pb)
    assert_eq(u256_to_bi(fe9_p256_to_u256(po)), (a_bi * b_bi) % pp_bi)
    assert_true(@core.ct_lt_u256(fe9_p256_to_u256(po), pp).to_bool())
    // sqr
    fe9_p256_sqr(po, pa)
    assert_eq(u256_to_bi(fe9_p256_to_u256(po)), (a_bi * a_bi) % pp_bi)
    // sub
    fe9_p256_sub(po, pa, pb)
    assert_eq(u256_to_bi(fe9_p256_to_u256(po)), (a_bi - b_bi + pp_bi) % pp_bi)
    fe9_p256_sub(po, pb, pa)
    assert_eq(u256_to_bi(fe9_p256_to_u256(po)), (b_bi - a_bi + pp_bi) % pp_bi)
    // neg (including 0 and aliasing)
    fe9_p256_neg(po, pa)
    assert_eq(u256_to_bi(fe9_p256_to_u256(po)), (pp_bi - a_bi) % pp_bi)
    fe9_p256_copy(po, pa)
    fe9_p256_neg(po, po)
    assert_eq(u256_to_bi(fe9_p256_to_u256(po)), (pp_bi - a_bi) % pp_bi)
    // mul3 (single-pass < 3p -> < 2p -> < p + aliasing)
    fe9_p256_mul3(po, pa)
    assert_eq(
      u256_to_bi(fe9_p256_to_u256(po)),
      (a_bi * @bigint.BigInt::from_int(3)) % pp_bi,
    )
    fe9_p256_copy(po, pa)
    fe9_p256_mul3(po, po)
    assert_eq(
      u256_to_bi(fe9_p256_to_u256(po)),
      (a_bi * @bigint.BigInt::from_int(3)) % pp_bi,
    )
  }
}

///|
test "CAG-22: Show and Debug formatting on scalar types are strictly redacted and leak zero hex digits" {
  let secret_u256 = @core.U256::from_limbs(
    0x1357_9BDF_2468_ACE0UL,
    0xCAFE_BABE_DEAD_BEEFUL,
    0x0123_4567_89AB_CDEFUL,
    0x0F1E_2D3C_4B5A_6978UL,
  )
  let k1_fn = FnSecp256k1::from_u256_checked(secret_u256).unwrap()
  let k1_nz = NonZeroScalarSecp256k1::from_fn(k1_fn).unwrap()
  let p2_fn = FnP256::from_u256_checked(secret_u256).unwrap()
  let p2_nz = NonZeroScalarP256::from_fn(p2_fn).unwrap()

  // Show outputs exact "<redacted>"
  let show_k1_fn = Show::to_string(k1_fn)
  let show_k1_nz = Show::to_string(k1_nz)
  let show_p2_fn = Show::to_string(p2_fn)
  let show_p2_nz = Show::to_string(p2_nz)
  assert_eq(show_k1_fn, "<redacted>")
  assert_eq(show_k1_nz, "<redacted>")
  assert_eq(show_p2_fn, "<redacted>")
  assert_eq(show_p2_nz, "<redacted>")
  assert_eq("\{k1_fn}", "<redacted>")
  assert_eq("\{k1_nz}", "<redacted>")
  assert_eq("\{p2_fn}", "<redacted>")
  assert_eq("\{p2_nz}", "<redacted>")

  // Debug outputs redacted ctor representation
  let dbg_k1_fn = @debug.to_string(k1_fn)
  let dbg_k1_nz = @debug.to_string(k1_nz)
  let dbg_p2_fn = @debug.to_string(p2_fn)
  let dbg_p2_nz = @debug.to_string(p2_nz)
  assert_eq(dbg_k1_fn, "FnSecp256k1(\"<redacted>\")")
  assert_eq(dbg_k1_nz, "NonZeroScalarSecp256k1(\"<redacted>\")")
  assert_eq(dbg_p2_fn, "FnP256(\"<redacted>\")")
  assert_eq(dbg_p2_nz, "NonZeroScalarP256(\"<redacted>\")")

  // Verify zero hex substrings or decimal limb representations appear in Show or Debug
  let k1_hex = k1_fn.to_hex_be()
  let p2_hex = p2_fn.to_hex_be()
  let leak_tokens : Array[String] = [
    k1_hex,
    p2_hex,
    secret_u256.l0.to_string(),
    secret_u256.l1.to_string(),
    secret_u256.l2.to_string(),
    secret_u256.l3.to_string(),
    "1357",
    "9bdf",
    "2468",
    "ace0",
    "cafe",
    "babe",
    "dead",
    "beef",
    "0123",
    "4567",
    "89ab",
    "cdef",
    "0f1e",
    "2d3c",
    "4b5a",
    "6978",
  ]
  for out in [
    show_k1_fn,
    show_k1_nz,
    show_p2_fn,
    show_p2_nz,
    dbg_k1_fn,
    dbg_k1_nz,
    dbg_p2_fn,
    dbg_p2_nz,
  ] {
    assert_true(out.contains("<redacted>"))
    for tok in leak_tokens {
      assert_false(out.contains(tok))
    }
  }

  // Verify Show contains zero ASCII digits 0..9
  for out in [show_k1_fn, show_k1_nz, show_p2_fn, show_p2_nz] {
    for d in ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9"] {
      assert_false(out.contains(d))
    }
  }
}

///|
test "AdditionChain immutability: ops() returns detached copy and cannot mutate schedule" {
  let c = secp256k1_p_inv_chain()
  let before_len = c.ops().length()
  let copy_ops = c.ops()
  copy_ops.clear()
  assert_eq(c.ops().length(), before_len)
  assert_eq(secp256k1_p_inv_chain().ops().length(), before_len)
  assert_eq(c.out_slot(), 10)
}

///|
test "V032-H-005: shared portable RFC 6979 retry bounds, endpoint indices, and out-of-range / short-circuit negative controls" {
  // 1. Shared retry schedule constants match native C mbcrypto.h (MAX_RETRIES=16, EXTRA=4, MAX_STEPS=128)
  assert_eq(SECRET_RFC6979_MAX_RETRIES, 16)
  assert_eq(SECRET_RFC6979_FIXED_EXTRA_ROUNDS, 4)
  assert_eq(SECRET_RFC6979_MAX_DRBG_STEPS, 128)
  assert_eq(secret_rfc6979_fixed_window_steps(0), Ok(5))
  assert_eq(
    secret_rfc6979_fixed_window_steps(SECRET_RFC6979_MAX_RETRIES),
    Ok(21),
  )

  // 2. Endpoint retry indices (0..=16) succeed deterministically on both secp256k1 and P-256
  let x_one = @core.U256::one()
  let d_k1 = SecretScalarSecp256k1::from_be_bytes(x_one.to_be_bytes()).unwrap()
  let d_p2 = SecretScalarP256::from_be_bytes(x_one.to_be_bytes()).unwrap()
  let dig_rej = wb_digest_from_hex(
    "0000000000000000000000000000000000000000000000000000000094695db3",
  )

  let seen_k1 : Array[String] = []
  let seen_p2 : Array[String] = []
  for r = 0; r <= SECRET_RFC6979_MAX_RETRIES; r = r + 1 {
    let k1_a = d_k1.derive_rfc6979_k(dig_rej, retry_idx=r).unwrap()
    let k1_b = d_k1.derive_rfc6979_k(dig_rej, retry_idx=r).unwrap()
    assert_eq(k1_a.inner, k1_b.inner)
    assert_true(@core.ct_is_zero_u256(k1_a.inner).not().to_bool())
    assert_true(@core.ct_lt_u256(k1_a.inner, k_secp256k1_n).to_bool())
    let h1 = k1_a.inner.to_hex_be()
    assert_false(seen_k1.contains(h1))
    seen_k1.push(h1)

    let p2_a = d_p2.derive_rfc6979_k(dig_rej, retry_idx=r).unwrap()
    let p2_b = d_p2.derive_rfc6979_k(dig_rej, retry_idx=r).unwrap()
    assert_eq(p2_a.inner, p2_b.inner)
    assert_true(@core.ct_is_zero_u256(p2_a.inner).not().to_bool())
    assert_true(@core.ct_lt_u256(p2_a.inner, k_p256_n).to_bool())
    let h2 = p2_a.inner.to_hex_be()
    assert_false(seen_p2.contains(h2))
    seen_p2.push(h2)
  }
  assert_eq(seen_k1.length(), 17)
  assert_eq(seen_p2.length(), 17)
  // Pinned P-256 natural-rejection step-1 candidate at retry_idx=0
  assert_eq(
    seen_p2[0],
    "3568cf63ebe2ada21805fe18189ea4b7212d1fe8cf877a7375b97154b5ada988",
  )

  // 3. Negative control: out-of-range retry indices (> 16 and < 0) fail closed on both curves
  for bad_hi in [SECRET_RFC6979_MAX_RETRIES + 1, 32, 128, 0x7FFF_FFFF] {
    assert_eq(
      secret_rfc6979_fixed_window_steps(bad_hi),
      Err(@crypto_types.ProtocolErrorCode::SizeLimitExceeded),
    )
    assert_true(
      d_k1.derive_rfc6979_k(dig_rej, retry_idx=bad_hi)
      is Err(@crypto_types.ProtocolErrorCode::SizeLimitExceeded),
    )
    assert_true(
      d_p2.derive_rfc6979_k(dig_rej, retry_idx=bad_hi)
      is Err(@crypto_types.ProtocolErrorCode::SizeLimitExceeded),
    )
    assert_eq(
      secret_derive_rfc6979_u256(x_one, dig_rej, k_p256_n, bad_hi),
      Err(@crypto_types.ProtocolErrorCode::SizeLimitExceeded),
    )
  }
  for bad_lo in [-1, -16, -2147483648] {
    assert_eq(
      secret_rfc6979_fixed_window_steps(bad_lo),
      Err(@crypto_types.ProtocolErrorCode::SizeLimitExceeded),
    )
    assert_true(
      d_k1.derive_rfc6979_k(dig_rej, retry_idx=bad_lo)
      is Err(@crypto_types.ProtocolErrorCode::SizeLimitExceeded),
    )
    assert_true(
      d_p2.derive_rfc6979_k(dig_rej, retry_idx=bad_lo)
      is Err(@crypto_types.ProtocolErrorCode::SizeLimitExceeded),
    )
    assert_eq(
      secret_derive_rfc6979_u256(x_one, dig_rej, k_p256_n, bad_lo),
      Err(@crypto_types.ProtocolErrorCode::SizeLimitExceeded),
    )
  }

  // 4. Negative control & precedence pin (`A2-12`, `A2-13`):
  //    - `retry_idx` out-of-range (`< 0` or `> 16`) takes precedence over unsupported
  //      order and invalid secret scalar, returning unified `SizeLimitExceeded`.
  //    - Unsupported order takes precedence over invalid secret scalar (`InvalidEncoding`).
  //    - Explicit public-error declassification for `d == 0` or `d >= order` returns
  //      `InvalidEncoding` on both curves.
  let bad_order = @core.U256::from_u64(0xFFFF_FFFF_FFFF_FFFFUL)
  assert_eq(
    secret_derive_rfc6979_u256(@core.U256::zero(), dig_rej, bad_order, -1),
    Err(@crypto_types.ProtocolErrorCode::SizeLimitExceeded),
  )
  assert_eq(
    secret_derive_rfc6979_u256(
      @core.U256::zero(),
      dig_rej,
      bad_order,
      SECRET_RFC6979_MAX_RETRIES + 1,
    ),
    Err(@crypto_types.ProtocolErrorCode::SizeLimitExceeded),
  )
  assert_eq(
    secret_derive_rfc6979_u256(@core.U256::zero(), dig_rej, bad_order, 0),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(
    secret_derive_rfc6979_u256(@core.U256::zero(), dig_rej, k_p256_n, 0),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(
    secret_derive_rfc6979_u256(@core.U256::zero(), dig_rej, k_secp256k1_n, 0),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(
    secret_derive_rfc6979_u256(k_p256_n, dig_rej, k_p256_n, 0),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(
    secret_derive_rfc6979_u256(k_secp256k1_n, dig_rej, k_secp256k1_n, 0),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  let p256_n_plus_1 = @core.U256::from_limbs(
    k_p256_n.l0 + 1UL,
    k_p256_n.l1,
    k_p256_n.l2,
    k_p256_n.l3,
  )
  let secp_n_plus_1 = @core.U256::from_limbs(
    k_secp256k1_n.l0 + 1UL,
    k_secp256k1_n.l1,
    k_secp256k1_n.l2,
    k_secp256k1_n.l3,
  )
  assert_eq(
    secret_derive_rfc6979_u256(p256_n_plus_1, dig_rej, k_p256_n, 0),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(
    secret_derive_rfc6979_u256(secp_n_plus_1, dig_rej, k_secp256k1_n, 0),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  // Valid boundary keys `d = 1` and `d = n - 1` still succeed cleanly
  let secp_nm1 = @core.U256::from_limbs(
    k_secp256k1_n.l0 - 1UL,
    k_secp256k1_n.l1,
    k_secp256k1_n.l2,
    k_secp256k1_n.l3,
  )
  assert_true(
    secret_derive_rfc6979_u256(secp_nm1, dig_rej, k_secp256k1_n, 0) is Ok(_),
  )
  // Constant parity with proved kernel (`@proof_kernels.RFC6979_CANONICAL_MAX_RETRIES`)
  assert_eq(SECRET_RFC6979_MAX_RETRIES, @proof_kernels.RFC6979_CANONICAL_MAX_RETRIES)

  // 5. Negative control: mutated short-circuit window (1 draw only, extra_rounds=0)
  //    on the pinned P-256 natural rejection fixture fails to select a valid candidate.
  let v = FixedArray::make(32, b'\x01')
  let k = FixedArray::make(32, b'\x00')
  let seed = FixedArray::make(97, b'\x00')
  secret_u256_to_be_fixed(x_one, seed, 33)
  secret_u256_to_be_fixed(@core.U256::from_digest32_be(dig_rej), seed, 65)
  for i = 0; i < 32; i = i + 1 {
    seed[i] = v[i]
  }
  seed[32] = b'\x00'
  secret_hmac_sha256_k32(k, seed, 97, k)
  secret_hmac_sha256_k32(k, v, 32, v)
  for i = 0; i < 32; i = i + 1 {
    seed[i] = v[i]
  }
  seed[32] = b'\x01'
  secret_hmac_sha256_k32(k, seed, 97, k)
  secret_hmac_sha256_k32(k, v, 32, v)
  secret_hmac_sha256_k32(k, v, 32, v)
  let first_draw = secret_u256_from_be_fixed(v)
  let first_valid = @core.ct_is_zero_u256(first_draw)
    .not()
    .bit_and(@core.ct_lt_u256(first_draw, k_p256_n))
  assert_false(first_valid.to_bool())
}
