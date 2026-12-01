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
  let sec2 = SecretScalarSecp256k1::from_nonzero(s_one)
  assert_true(sec1.ct_eq(sec1).to_bool())
  assert_false(sec1.ct_eq(sec2).to_bool())
  assert_eq(sec1.to_nonzero_for_signing(), s_half)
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
  let sec2 = SecretScalarP256::from_nonzero(s_one)
  assert_true(sec1.ct_eq(sec1).to_bool())
  assert_false(sec1.ct_eq(sec2).to_bool())
  assert_eq(sec1.to_nonzero_for_signing(), s_half)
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
  let fa = fe9_zero()
  let fb = fe9_zero()
  let fo = fe9_zero()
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
    assert_eq(fe9_to_u256(fa), ua)

    // mul vs reduce_u512_mod_p_secp256k1
    let ref_mul = reduce_u512_mod_p_secp256k1(ua.mul_wide(ub)).to_u256()
    fe9_secp_mul(fo, fa, fb)
    assert_eq(fe9_to_u256(fo), ref_mul)
    // Aliasing safety (out == a)
    let fa_alias = fe9_zero()
    fe9_copy(fa_alias, fa)
    fe9_secp_mul(fa_alias, fa_alias, fb)
    assert_eq(fe9_to_u256(fa_alias), ref_mul)

    // sqr vs mul(a, a)
    let ref_sqr = reduce_u512_mod_p_secp256k1(ua.square_wide()).to_u256()
    fe9_secp_sqr(fo, fa)
    assert_eq(fe9_to_u256(fo), ref_sqr)

    // add, sub, neg, dbl, mul_small(21)
    let pa = FpSecp256k1::from_u256_checked(ua).unwrap()
    let pb = FpSecp256k1::from_u256_checked(ub).unwrap()
    fe9_secp_add(fo, fa, fb)
    assert_eq(fe9_to_u256(fo), pa.add(pb).to_u256())
    fe9_secp_sub(fo, fa, fb)
    assert_eq(fe9_to_u256(fo), pa.sub(pb).to_u256())
    fe9_secp_neg(fo, fa)
    assert_eq(fe9_to_u256(fo), pa.neg().to_u256())
    fe9_secp_dbl(fo, fa)
    assert_eq(fe9_to_u256(fo), pa.add(pa).to_u256())
    fe9_secp_mul_small(fo, fa, 21UL)
    assert_eq(fe9_to_u256(fo), pa.mul(FpSecp256k1::from_u64(21UL)).to_u256())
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
    fe9_p256_from_u256(fa, ua)
    fe9_p256_from_u256(fb, ub)
    assert_eq(fe9_to_u256(fa), ua)

    // mul vs CIOS FpP256::mul
    let ref_mul = pa.mul(pb).to_u256()
    fe9_p256_mul(fo, fa, fb)
    assert_eq(fe9_to_u256(fo), ref_mul)
    let fa_alias = fe9_zero()
    fe9_copy(fa_alias, fa)
    fe9_p256_mul(fa_alias, fa_alias, fb)
    assert_eq(fe9_to_u256(fa_alias), ref_mul)

    // sqr vs CIOS FpP256::sqr
    let ref_sqr = pa.sqr().to_u256()
    fe9_p256_sqr(fo, fa)
    assert_eq(fe9_to_u256(fo), ref_sqr)

    // add, sub, neg, dbl, mul3
    fe9_p256_add(fo, fa, fb)
    assert_eq(fe9_to_u256(fo), pa.add(pb).to_u256())
    fe9_p256_sub(fo, fa, fb)
    assert_eq(fe9_to_u256(fo), pa.sub(pb).to_u256())
    fe9_p256_neg(fo, fa)
    assert_eq(fe9_to_u256(fo), pa.neg().to_u256())
    fe9_p256_dbl(fo, fa)
    assert_eq(fe9_to_u256(fo), pa.add(pa).to_u256())
    fe9_p256_mul3(fo, fa)
    assert_eq(fe9_to_u256(fo), pa.add(pa).add(pa).to_u256())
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
  let fa = fe9_zero()
  let ip = fe9_zero()
  let ic = fe9_zero()
  for i = 0; i < 20; i = i + 1 {
    let vk = k1_cands[i]
    fe9_secp_from_u256(fa, vk)
    fe9_secp_inv_public(ip, fa)
    fe9_secp_inv_ct(ic, fa)
    assert_eq(fe9_to_u256(ip), fe9_to_u256(ic))
    let vp = p256_cands[i]
    fe9_p256_from_u256(fa, vp)
    fe9_p256_inv_public(ip, fa)
    fe9_p256_inv_ct(ic, fa)
    assert_eq(fe9_to_u256(ip), fe9_to_u256(ic))
  }
}

///|
test "P0-1 & P0-2 (CAG-02/03): fe9 safe pub boundary, canonical reduction, mul_small overflow immunity, inv_public termination" {
  let sp = secp256k1_p()
  let pp = p256_p()
  let sn = secp256k1_n()
  let pn = p256_n()

  // 1. Short arrays (< 9) and >29-bit limbs cleanly return None (zero native OOB UB!)
  assert_true(fe9_secp_from_raw_limbs([]) is None)
  assert_true(fe9_secp_from_raw_limbs([1UL, 2UL, 3UL]) is None)
  assert_true(fe9_secp_from_raw_limbs(FixedArray::make(8, 0UL)) is None)
  assert_true(fe9_p256_from_raw_limbs(FixedArray::make(8, 0UL)) is None)
  let bad_limb = FixedArray::make(9, 0UL)
  bad_limb[8] = 0x2000_0000UL // 2^29 (out of range!)
  assert_true(fe9_secp_from_raw_limbs(bad_limb) is None)
  assert_true(fe9_p256_from_raw_limbs(bad_limb) is None)

  // 2. Fe9Table out-of-range bounds cleanly return false (zero native OOB UB!)
  let tbl = Fe9Table::new(4)
  let tmp = fe9_zero()
  assert_false(tbl.load_into(-1, tmp))
  assert_false(tbl.load_into(4, tmp))
  assert_false(tbl.store_from(-1, tmp))
  assert_false(tbl.store_from(4, tmp))
  assert_false(Fe9Table::ct_lookup_comb_pair(tbl, tbl, 0, 1UL, tmp, tmp))

  // 3. Unreduced raw limbs equal to exact p and max 2^261-1 reduce canonically < p
  let p_secp_raw : FixedArray[UInt64] = [
    0x1FFF_FC2FUL, 0x1FFF_FFF7UL, 0x1FFF_FFFFUL, 0x1FFF_FFFFUL, 0x1FFF_FFFFUL,
    0x1FFF_FFFFUL, 0x1FFF_FFFFUL, 0x1FFF_FFFFUL, 0x00FF_FFFFUL,
  ]
  let reduced_p_k1 = fe9_secp_from_raw_limbs(p_secp_raw).unwrap()
  assert_true(fe9_is_zero(reduced_p_k1))
  assert_eq(fe9_secp_to_fp(reduced_p_k1), FpSecp256k1::zero())

  let p_p256_raw : FixedArray[UInt64] = [
    0x1FFF_FFFFUL, 0x1FFF_FFFFUL, 0x1FFF_FFFFUL, 0x0000_01FFUL, 0x0000_0000UL,
    0x0000_0000UL, 0x0004_0000UL, 0x1FE0_0000UL, 0x00FF_FFFFUL,
  ]
  let reduced_p_p2 = fe9_p256_from_raw_limbs(p_p256_raw).unwrap()
  assert_true(fe9_is_zero(reduced_p_p2))
  assert_eq(fe9_p256_to_fp(reduced_p_p2), FpP256::zero())

  // Maximal all-29-bit limbs (2^261 - 1) reduce cleanly < p and match BigInt
  let all29 = FixedArray::make(9, 0x1FFF_FFFFUL)
  let r_k1_max = fe9_secp_from_raw_limbs(all29).unwrap()
  assert_true(@core.ct_lt_u256(fe9_to_u256(r_k1_max), sp).to_bool())
  let bi_max261 = (@bigint.BigInt::from_int(1) << 261) - @bigint.BigInt::from_int(1)
  assert_eq(u256_to_bi(fe9_to_u256(r_k1_max)), bi_max261 % u256_to_bi(sp))

  let r_p2_max = fe9_p256_from_raw_limbs(all29).unwrap()
  assert_true(@core.ct_lt_u256(fe9_to_u256(r_p2_max), pp).to_bool())
  assert_eq(u256_to_bi(fe9_to_u256(r_p2_max)), bi_max261 % u256_to_bi(pp))

  // fe9_secp_from_u256 & fe9_p256_from_u256 canonicalize U256 >= p
  fe9_secp_from_u256(tmp, sp)
  assert_true(fe9_is_zero(tmp))
  fe9_p256_from_u256(tmp, pp)
  assert_true(fe9_is_zero(tmp))

  // 4. fe9_secp_mul_small handles ALL UInt64 k (0, 64, 65, 2^35, UInt64::MAX) with zero overflow
  let pm1_u = sp.sbb(@core.U256::one(), 0UL).value
  let pm1_fe = fe9_zero()
  fe9_secp_from_u256(pm1_fe, pm1_u)
  let pm1_fp = FpSecp256k1::from_u256_checked(pm1_u).unwrap()
  let ks : Array[UInt64] = [
    0UL, 1UL, 3UL, 8UL, 21UL, 64UL, 65UL, 0x0000_0008_0000_0000UL,
    0xFFFF_FFFF_FFFF_FFFFUL,
  ]
  for k in ks {
    fe9_secp_mul_small(tmp, pm1_fe, k)
    assert_eq(fe9_to_u256(tmp), pm1_fp.mul(FpSecp256k1::from_u64(k)).to_u256())
  }
  // Fixed branchless helpers mul3, mul8, mul21 match
  fe9_secp_mul3(tmp, pm1_fe)
  assert_eq(fe9_to_u256(tmp), pm1_fp.mul(FpSecp256k1::from_u64(3UL)).to_u256())
  fe9_secp_mul8(tmp, pm1_fe)
  assert_eq(fe9_to_u256(tmp), pm1_fp.mul(FpSecp256k1::from_u64(8UL)).to_u256())
  fe9_secp_mul21(tmp, pm1_fe)
  assert_eq(fe9_to_u256(tmp), pm1_fp.mul(FpSecp256k1::from_u64(21UL)).to_u256())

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
  let inv_out = fe9_zero()
  fe9_secp_inv_public(inv_out, fe9_zero())
  assert_true(fe9_is_zero(inv_out))
  fe9_p256_inv_public(inv_out, fe9_zero())
  assert_true(fe9_is_zero(inv_out))
  // fe9_wipe clears all limbs
  fe9_wipe(pm1_fe)
  assert_true(fe9_is_zero(pm1_fe))
}

///|
test "SOL-01 & LOW-01: Fe9Table allocation bounds/overflow guards and exact small-modulus inv_mod_odd_u256_public" {
  // 1. Fe9Table::new_checked rejects negative, >max, and Int*9 overflow boundaries
  assert_true(Fe9Table::new_checked(-1) is None)
  assert_true(Fe9Table::new_checked(-2_147_483_648) is None)
  assert_true(Fe9Table::new_checked(FE9_TABLE_MAX_COUNT + 1) is None)
  assert_true(Fe9Table::new_checked(238_609_295) is None)
  assert_true(Fe9Table::new_checked(2_147_483_647) is None)

  // 2. Zero and boundary valid sizes work cleanly without OOB UB
  let t_zero = Fe9Table::new_checked(0).unwrap()
  assert_eq(t_zero.len(), 0)
  let tmp = fe9_zero()
  assert_false(t_zero.load_into(0, tmp))
  assert_false(t_zero.store_from(0, tmp))
  assert_true(t_zero.copy_range_from(0, t_zero, 0, 0))
  assert_false(t_zero.copy_range_from(0, t_zero, 0, 1))

  let t_max = Fe9Table::new_checked(FE9_TABLE_MAX_COUNT).unwrap()
  assert_eq(t_max.len(), FE9_TABLE_MAX_COUNT)
  let marker = fe9_zero()
  fe9_set_u64(marker, 0x123456UL)
  assert_true(t_max.store_from(FE9_TABLE_MAX_COUNT - 1, marker))
  assert_true(t_max.load_into(FE9_TABLE_MAX_COUNT - 1, tmp))
  assert_eq(fe9_to_u256(tmp), @core.U256::from_u64(0x123456UL))
  assert_false(t_max.load_into(FE9_TABLE_MAX_COUNT, tmp))
  assert_false(t_max.store_from(FE9_TABLE_MAX_COUNT, tmp))
  t_max.wipe()

  // 3. Overflow-attack indices on copy_range_from & ct_lookup_comb_pair fail closed (no Int wraparound!)
  let t15 = Fe9Table::new(15)
  assert_false(t15.copy_range_from(2_147_483_640, t15, 0, 16))
  assert_false(t15.copy_range_from(0, t15, 2_147_483_640, 16))
  assert_false(t15.copy_range_from(10, t15, 0, 2_147_483_647))
  assert_false(t15.copy_range_from(-1, t15, 0, 1))
  assert_false(t15.copy_range_from(0, t15, -1, 1))
  assert_false(t15.copy_range_from(0, t15, 0, -1))
  assert_false(Fe9Table::ct_lookup_comb_pair(t15, t15, -1, 1UL, tmp, tmp))
  assert_false(Fe9Table::ct_lookup_comb_pair(t15, t15, 1, 1UL, tmp, tmp))
  assert_false(Fe9Table::ct_lookup_comb_pair(t15, t15, FE9_TABLE_MAX_COUNT, 1UL, tmp, tmp))
  assert_false(Fe9Table::ct_lookup_comb_pair(t15, t15, 2_147_483_647, 1UL, tmp, tmp))
  assert_false(Fe9Table::ct_lookup_comb_pair(t15, t15, 143_165_577, 1UL, tmp, tmp))
  assert_true(Fe9Table::ct_lookup_comb_pair(t15, t15, 0, 1UL, tmp, tmp))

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
test "panic SOL-01: Fe9Table::new rejects negative count" {
  let _ = Fe9Table::new(-1)
}

///|
test "panic SOL-01: Fe9Table::new rejects oversized Int*9 overflow count" {
  let _ = Fe9Table::new(238_609_295)
}
