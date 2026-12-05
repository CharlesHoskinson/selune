///|
/// Whitebox differential, determinism, negative-control, and CT-evidence test suite
/// for `libs/crypto_core` (`SCR-002`, `SCR-004`, `SCR-008`).

///|
fn splitmix64(state : UInt64) -> UInt64 {
  let mut z = state + 0x9E37_79B9_7F4A_7C15UL
  z = (z ^ (z >> 30)) * 0xBF58_476D_1CE4_E5B9UL
  z = (z ^ (z >> 27)) * 0x94D0_49BB_1331_11EBUL
  z ^ (z >> 31)
}

///|
fn rotr32(x : UInt, n : Int) -> UInt {
  (x >> n) | (x << (32 - n))
}

///|
/// Minimal self-contained FIPS 180-4 SHA-256 used strictly inside tests to pin
/// exact byte-for-byte cross-target corpus agreement (`native`/`wasm`/`wasm-gc`/`js`).
fn test_sha256(data : Bytes) -> Bytes {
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
      let s0 = rotr32(w[i - 15], 7) ^ rotr32(w[i - 15], 18) ^ (w[i - 15] >> 3)
      let s1 = rotr32(w[i - 2], 17) ^ rotr32(w[i - 2], 19) ^ (w[i - 2] >> 10)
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
      let s1 = rotr32(e, 6) ^ rotr32(e, 11) ^ rotr32(e, 25)
      let ch = (e & f) ^ (e.lnot() & g)
      let temp1 = h + s1 + ch + k[i] + w[i]
      let s0 = rotr32(a, 2) ^ rotr32(a, 13) ^ rotr32(a, 22)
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

  let out = FixedArray::make(32, b'\x00')
  let hs : FixedArray[UInt] = [h0, h1, h2, h3, h4, h5, h6, h7]
  for i = 0; i < 8; i = i + 1 {
    let v = hs[i]
    out[i * 4] = ((v >> 24) & 0xFFU).to_byte()
    out[i * 4 + 1] = ((v >> 16) & 0xFFU).to_byte()
    out[i * 4 + 2] = ((v >> 8) & 0xFFU).to_byte()
    out[i * 4 + 3] = (v & 0xFFU).to_byte()
  }
  Bytes::from_array(out)
}

///|
fn u32_corpus() -> Array[UInt] {
  [
    0U, 1U, 2U, 3U, 0xFFFFU, 0x10000U, 0xFFFF_0000U, 0x7FFF_FFFFU, 0x8000_0000U,
    0xAAAA_AAAAU, 0x5555_5555U, 0xAAAA_5555U, 0x5555_AAAAU, 0xF0F0_F0F0U,
    0x0F0F_0F0FU, 0xFFFF_FFFEU, 0xFFFF_FFFFU,
  ]
}

///|
fn u64_corpus() -> Array[UInt64] {
  let xs : Array[UInt64] = [
    0UL, 1UL, 2UL, 3UL, 0xFFFF_FFFFUL, 0x1_0000_0000UL, 0xFFFF_FFFF_0000_0000UL,
    0x7FFF_FFFF_FFFF_FFFFUL, 0x8000_0000_0000_0000UL, 0xAAAA_AAAA_AAAA_AAAAUL,
    0x5555_5555_5555_5555UL, 0xAAAA_AAAA_5555_5555UL, 0x5555_5555_AAAA_AAAAUL,
    0xF0F0_F0F0_F0F0_F0F0UL, 0x0F0F_0F0F_0F0F_0F0FUL, 0x0123_4567_89AB_CDEFUL,
    0xFEDC_BA98_7654_3210UL, 0xFFFF_FFFF_FFFF_FFFEUL, 0xFFFF_FFFF_FFFF_FFFFUL,
  ]
  // Deterministic SplitMix64 supplement
  let mut st = 0x2026_1130_C006_0300UL
  for _i = 0; _i < 16; _i = _i + 1 {
    st = splitmix64(st)
    xs.push(st)
  }
  xs
}

///|
fn u256_to_bigint(x : U256) -> @bigint.BigInt {
  let b64 = @bigint.BigInt::from_int(1) << 64
  let b128 = @bigint.BigInt::from_int(1) << 128
  let b192 = @bigint.BigInt::from_int(1) << 192
  @bigint.BigInt::from_uint64(x.l0) +
  @bigint.BigInt::from_uint64(x.l1) * b64 +
  @bigint.BigInt::from_uint64(x.l2) * b128 +
  @bigint.BigInt::from_uint64(x.l3) * b192
}

///|
fn u512_to_bigint(x : U512) -> @bigint.BigInt {
  let b256 = @bigint.BigInt::from_int(1) << 256
  u256_to_bigint(x.lo) + u256_to_bigint(x.hi) * b256
}

///|
fn u256_corpus() -> Array[U256] {
  let m = 0xFFFF_FFFF_FFFF_FFFFUL
  let aa = 0xAAAA_AAAA_AAAA_AAAAUL
  let f5 = 0x5555_5555_5555_5555UL
  let ed25519_p = U256::from_hex_be(
    "7fffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffed",
  ).unwrap()
  let ed25519_l = U256::from_hex_be(
    "1000000000000000000000000000000014def9dea2f79cd65812631a5cf5d3ed",
  ).unwrap()
  let xs : Array[U256] = [
    U256::zero(),
    U256::one(),
    U256::max(),
    U256::from_limbs(m, 0UL, 0UL, 0UL),
    U256::from_limbs(0UL, 1UL, 0UL, 0UL),
    U256::from_limbs(m, m, 0UL, 0UL),
    U256::from_limbs(0UL, 0UL, 1UL, 0UL),
    U256::from_limbs(m, m, m, 0UL),
    U256::from_limbs(0UL, 0UL, 0UL, 1UL),
    U256::from_limbs(0UL, 0UL, 0UL, 0x8000_0000_0000_0000UL),
    U256::from_limbs(aa, aa, aa, aa),
    U256::from_limbs(f5, f5, f5, f5),
    U256::from_limbs(aa, f5, aa, f5),
    U256::from_limbs(f5, aa, f5, aa),
    ed25519_p,
    ed25519_l,
  ]
  let mut st = 0x5E10_0E30_2560_0006UL
  for _i = 0; _i < 12; _i = _i + 1 {
    let l0 = splitmix64(st)
    st = l0
    let l1 = splitmix64(st)
    st = l1
    let l2 = splitmix64(st)
    st = l2
    let l3 = splitmix64(st)
    st = l3
    xs.push(U256::from_limbs(l0, l1, l2, l3))
  }
  xs
}

///|
/// Reusable corpus verifier for 64x64 widening multiplication (`SCR-004`).
/// Returns the number of mismatched vectors against the unbounded `BigInt` oracle.
fn check_mul_wide_u64_mismatches(f : (UInt64, UInt64) -> WideU64) -> Int {
  let corpus = u64_corpus()
  let b64 = @bigint.BigInt::from_int(1) << 64
  let mut mismatches = 0
  for a in corpus {
    let ba = @bigint.BigInt::from_uint64(a)
    for b in corpus {
      let bb = @bigint.BigInt::from_uint64(b)
      let expected = ba * bb
      let got = f(a, b)
      let actual = @bigint.BigInt::from_uint64(got.lo) +
        @bigint.BigInt::from_uint64(got.hi) * b64
      if actual != expected {
        mismatches = mismatches + 1
      }
    }
  }
  mismatches
}

///|
/// Reusable corpus verifier for 64-bit `adc` (`SCR-004`).
fn check_adc_u64_mismatches(f : (UInt64, UInt64, UInt64) -> LimbCarryU64) -> Int {
  let corpus = u64_corpus()
  let b64 = @bigint.BigInt::from_int(1) << 64
  let mut mismatches = 0
  for a in corpus {
    let ba = @bigint.BigInt::from_uint64(a)
    for b in corpus {
      let bb = @bigint.BigInt::from_uint64(b)
      for cin = 0UL; cin <= 1UL; cin = cin + 1UL {
        let expected = ba + bb + @bigint.BigInt::from_uint64(cin)
        let got = f(a, b, cin)
        let actual = @bigint.BigInt::from_uint64(got.value) +
          @bigint.BigInt::from_uint64(got.carry) * b64
        if got.carry > 1UL || actual != expected {
          mismatches = mismatches + 1
        }
      }
    }
  }
  mismatches
}

///|
/// Reusable corpus verifier for 64-bit `sbb` (`SCR-004`).
fn check_sbb_u64_mismatches(
  f : (UInt64, UInt64, UInt64) -> LimbBorrowU64,
) -> Int {
  let corpus = u64_corpus()
  let b64 = @bigint.BigInt::from_int(1) << 64
  let mut mismatches = 0
  for a in corpus {
    let ba = @bigint.BigInt::from_uint64(a)
    for b in corpus {
      let bb = @bigint.BigInt::from_uint64(b)
      for bin = 0UL; bin <= 1UL; bin = bin + 1UL {
        let expected = ba - bb - @bigint.BigInt::from_uint64(bin)
        let got = f(a, b, bin)
        let actual = @bigint.BigInt::from_uint64(got.value) -
          @bigint.BigInt::from_uint64(got.borrow) * b64
        if got.borrow > 1UL || actual != expected {
          mismatches = mismatches + 1
        }
      }
    }
  }
  mismatches
}

///|
/// Reusable corpus verifier for `U256::adc` (`SCR-004`).
fn check_u256_adc_mismatches(f : (U256, U256, UInt64) -> U256Carry) -> Int {
  let corpus = u256_corpus()
  let b256 = @bigint.BigInt::from_int(1) << 256
  let mut mismatches = 0
  for a in corpus {
    let ba = u256_to_bigint(a)
    for b in corpus {
      let bb = u256_to_bigint(b)
      for cin = 0UL; cin <= 1UL; cin = cin + 1UL {
        let expected = ba + bb + @bigint.BigInt::from_uint64(cin)
        let got = f(a, b, cin)
        let actual = u256_to_bigint(got.value) +
          @bigint.BigInt::from_uint64(got.carry) * b256
        if got.carry > 1UL || actual != expected {
          mismatches = mismatches + 1
        }
      }
    }
  }
  mismatches
}

///|
/// Reusable corpus verifier for `U256::mul_wide` (`SCR-004`).
fn check_u256_mul_mismatches(f : (U256, U256) -> U512) -> Int {
  let corpus = u256_corpus()
  let mut mismatches = 0
  for a in corpus {
    let ba = u256_to_bigint(a)
    for b in corpus {
      let bb = u256_to_bigint(b)
      let expected = ba * bb
      let actual = u512_to_bigint(f(a, b))
      if actual != expected {
        mismatches = mismatches + 1
      }
    }
  }
  mismatches
}

///|
test "SCR-004: mul_wide_u32, adc_u32, sbb_u32 match BigInt oracle on full matrix" {
  let corpus = u32_corpus()
  let b32 = @bigint.BigInt::from_int(1) << 32
  for a in corpus {
    let ba = @bigint.BigInt::from_uint(a)
    for b in corpus {
      let bb = @bigint.BigInt::from_uint(b)
      let p = mul_wide_u32(a, b)
      let actual_p = @bigint.BigInt::from_uint(p.lo) +
        @bigint.BigInt::from_uint(p.hi) * b32
      assert_eq(actual_p, ba * bb)
      // Cross-check against 64-bit widening
      let p64 = a.to_uint64() * b.to_uint64()
      assert_eq(p.lo, (p64 & 0xFFFF_FFFFUL).to_uint())
      assert_eq(p.hi, (p64 >> 32).to_uint())

      for c = 0U; c <= 1U; c = c + 1U {
        let sum = adc_u32(a, b, c)
        assert_true(sum.carry <= 1U)
        let actual_s = @bigint.BigInt::from_uint(sum.value) +
          @bigint.BigInt::from_uint(sum.carry) * b32
        assert_eq(actual_s, ba + bb + @bigint.BigInt::from_uint(c))

        let diff = sbb_u32(a, b, c)
        assert_true(diff.borrow <= 1U)
        let actual_d = @bigint.BigInt::from_uint(diff.value) -
          @bigint.BigInt::from_uint(diff.borrow) * b32
        assert_eq(actual_d, ba - bb - @bigint.BigInt::from_uint(c))
      }
    }
  }
}

///|
test "SCR-004: mul_wide_u64, adc_u64, sbb_u64, mac_u64 match BigInt oracle" {
  // Explicit boundary spot checks
  let max = 0xFFFF_FFFF_FFFF_FFFFUL
  assert_eq(mul_wide_u64(max, max), { lo: 1UL, hi: max - 1UL })
  assert_eq(mul_wide_u64(0UL, max), { lo: 0UL, hi: 0UL })
  assert_eq(
    mul_wide_u64(0xAAAA_AAAA_AAAA_AAAAUL, 0x5555_5555_5555_5555UL),
    { lo: 0x1C71_C71C_71C7_1C72UL, hi: 0x38E3_8E38_E38E_38E3UL },
  )
  assert_eq(adc_u64(max, max, 1UL), { value: max, carry: 1UL })
  assert_eq(adc_u64(max, 0UL, 1UL), { value: 0UL, carry: 1UL })
  assert_eq(
    adc_u64(0xAAAA_AAAA_AAAA_AAAAUL, 0x5555_5555_5555_5555UL, 1UL),
    { value: 0UL, carry: 1UL },
  )
  assert_eq(sbb_u64(0UL, 0UL, 1UL), { value: max, borrow: 1UL })
  assert_eq(sbb_u64(0UL, max, 1UL), { value: 0UL, borrow: 1UL })
  assert_eq(sbb_u64(max, max, 1UL), { value: max, borrow: 1UL })
  assert_eq(mac_u64(max, max, max, max), { lo: max, hi: max })

  // Exhaustive matrix vs unbounded BigInt oracle (35x35 = 1225 pairs, 2450 triples)
  assert_eq(check_mul_wide_u64_mismatches(mul_wide_u64), 0)
  assert_eq(check_adc_u64_mismatches(adc_u64), 0)
  assert_eq(check_sbb_u64_mismatches(sbb_u64), 0)

  // mac_u64 differential matrix over special boundaries
  let edge : Array[UInt64] = [
    0UL, 1UL, 0xFFFF_FFFFUL, 0x1_0000_0000UL, 0x8000_0000_0000_0000UL,
    0xAAAA_AAAA_AAAA_AAAAUL, 0x5555_5555_5555_5555UL, max,
  ]
  let b64 = @bigint.BigInt::from_int(1) << 64
  for acc in edge {
    for a in edge {
      for b in edge {
        for c in [0UL, 1UL, 0xAAAA_AAAA_AAAA_AAAAUL, max] {
          let r = mac_u64(acc, a, b, c)
          let got = @bigint.BigInt::from_uint64(r.lo) +
            @bigint.BigInt::from_uint64(r.hi) * b64
          let exp = @bigint.BigInt::from_uint64(acc) +
            @bigint.BigInt::from_uint64(a) * @bigint.BigInt::from_uint64(b) +
            @bigint.BigInt::from_uint64(c)
          assert_eq(got, exp)
        }
      }
    }
  }
}

///|
test "SCR-004 NEGATIVE CONTROL: deliberate lost-carry and lost-borrow mutations MUST fail corpus" {
  // Mutant 1: drop middle carry c1 in split-limb 64x64 multiply
  let mutant_mul_drop_c1 = fn(a : UInt64, b : UInt64) -> WideU64 {
    let a0 = a & MASK32_U64
    let a1 = a >> 32
    let b0 = b & MASK32_U64
    let b1 = b >> 32
    let p00 = a0 * b0
    let p01 = a0 * b1
    let p10 = a1 * b0
    let p11 = a1 * b1
    let lo_0 = p00 & MASK32_U64
    let c0 = p00 >> 32
    let t1 = c0 + (p01 & MASK32_U64) + (p10 & MASK32_U64)
    let lo_1 = t1 & MASK32_U64
    // DELIBERATE BUG: dropped carry `c1 = t1 >> 32`
    let t2 = (p01 >> 32) + (p10 >> 32) + (p11 & MASK32_U64)
    let hi_0 = t2 & MASK32_U64
    let c2 = t2 >> 32
    let hi_1 = c2 + (p11 >> 32)
    { lo: (lo_1 << 32) | lo_0, hi: (hi_1 << 32) | hi_0 }
  }
  assert_true(check_mul_wide_u64_mismatches(mutant_mul_drop_c1) > 0)

  // Mutant 2: drop upper carry c2 in split-limb 64x64 multiply
  let mutant_mul_drop_c2 = fn(a : UInt64, b : UInt64) -> WideU64 {
    let a0 = a & MASK32_U64
    let a1 = a >> 32
    let b0 = b & MASK32_U64
    let b1 = b >> 32
    let p00 = a0 * b0
    let p01 = a0 * b1
    let p10 = a1 * b0
    let p11 = a1 * b1
    let lo_0 = p00 & MASK32_U64
    let c0 = p00 >> 32
    let t1 = c0 + (p01 & MASK32_U64) + (p10 & MASK32_U64)
    let lo_1 = t1 & MASK32_U64
    let c1 = t1 >> 32
    let t2 = c1 + (p01 >> 32) + (p10 >> 32) + (p11 & MASK32_U64)
    let hi_0 = t2 & MASK32_U64
    // DELIBERATE BUG: dropped carry `c2 = t2 >> 32`
    let hi_1 = p11 >> 32
    { lo: (lo_1 << 32) | lo_0, hi: (hi_1 << 32) | hi_0 }
  }
  assert_true(check_mul_wide_u64_mismatches(mutant_mul_drop_c2) > 0)

  // Mutant 3: drop carry-in on adc_u64
  let mutant_adc_drop_cin = fn(
    a : UInt64,
    b : UInt64,
    _cin : UInt64,
  ) -> LimbCarryU64 {
    adc_u64(a, b, 0UL)
  }
  assert_true(check_adc_u64_mismatches(mutant_adc_drop_cin) > 0)

  // Mutant 4: drop internal 32-bit half-limb carry on adc_u64
  let mutant_adc_drop_mid = fn(
    a : UInt64,
    b : UInt64,
    cin : UInt64,
  ) -> LimbCarryU64 {
    let lo_sum = (a & MASK32_U64) + (b & MASK32_U64) + (cin & 1UL)
    // DELIBERATE BUG: dropped `lo_sum >> 32`
    let hi_sum = (a >> 32) + (b >> 32)
    {
      value: ((hi_sum & MASK32_U64) << 32) | (lo_sum & MASK32_U64),
      carry: hi_sum >> 32,
    }
  }
  assert_true(check_adc_u64_mismatches(mutant_adc_drop_mid) > 0)

  // Mutant 5: drop borrow-in on sbb_u64
  let mutant_sbb_drop_bin = fn(
    a : UInt64,
    b : UInt64,
    _bin : UInt64,
  ) -> LimbBorrowU64 {
    sbb_u64(a, b, 0UL)
  }
  assert_true(check_sbb_u64_mismatches(mutant_sbb_drop_bin) > 0)

  // Mutant 6: drop limb-1 -> limb-2 carry in U256::adc
  let mutant_u256_adc_drop_l1_carry = fn(
    a : U256,
    b : U256,
    cin : UInt64,
  ) -> U256Carry {
    let r0 = adc_u64(a.l0, b.l0, cin)
    let r1 = adc_u64(a.l1, b.l1, r0.carry)
    // DELIBERATE BUG: dropped `r1.carry`
    let r2 = adc_u64(a.l2, b.l2, 0UL)
    let r3 = adc_u64(a.l3, b.l3, r2.carry)
    {
      value: { l0: r0.value, l1: r1.value, l2: r2.value, l3: r3.value },
      carry: r3.carry,
    }
  }
  assert_true(check_u256_adc_mismatches(mutant_u256_adc_drop_l1_carry) > 0)

  // Mutant 7: drop final row carry in U256::mul_wide
  let mutant_u256_mul_drop_carry = fn(a : U256, b : U256) -> U512 {
    let exact = a.mul_wide(b)
    // DELIBERATE BUG: zero out high limb carry propagation
    { lo: exact.lo, hi: { ..exact.hi, l3: 0UL } }
  }
  assert_true(check_u256_mul_mismatches(mutant_u256_mul_drop_carry) > 0)

  // Mutant 8: drop middle carry in 32-bit split-limb mul_wide_u32
  let mut mul32_mismatches = 0
  for a in u32_corpus() {
    for b in u32_corpus() {
      let a0 = a & MASK16_U32
      let a1 = a >> 16
      let b0 = b & MASK16_U32
      let b1 = b >> 16
      let p00 = a0 * b0
      let p01 = a0 * b1
      let p10 = a1 * b0
      let p11 = a1 * b1
      let lo_0 = p00 & MASK16_U32
      let c0 = p00 >> 16
      let t1 = c0 + (p01 & MASK16_U32) + (p10 & MASK16_U32)
      let lo_1 = t1 & MASK16_U32
      // DELIBERATE BUG: dropped `c1 = t1 >> 16`
      let t2 = (p01 >> 16) + (p10 >> 16) + (p11 & MASK16_U32)
      let hi_0 = t2 & MASK16_U32
      let hi_1 = (t2 >> 16) + (p11 >> 16)
      let buggy : WideU32 = { lo: (lo_1 << 16) | lo_0, hi: (hi_1 << 16) | hi_0 }
      if buggy != mul_wide_u32(a, b) {
        mul32_mismatches = mul32_mismatches + 1
      }
    }
  }
  assert_true(mul32_mismatches > 0)

  // Mutant 9: drop limb-2 -> limb-3 borrow in U256::sbb
  let mut u256_sbb_mismatches = 0
  for a in u256_corpus() {
    for b in u256_corpus() {
      let r0 = sbb_u64(a.l0, b.l0, 0UL)
      let r1 = sbb_u64(a.l1, b.l1, r0.borrow)
      let r2 = sbb_u64(a.l2, b.l2, r1.borrow)
      // DELIBERATE BUG: dropped `r2.borrow`
      let r3 = sbb_u64(a.l3, b.l3, 0UL)
      let buggy : U256Borrow = {
        value: { l0: r0.value, l1: r1.value, l2: r2.value, l3: r3.value },
        borrow: r3.borrow,
      }
      if buggy != a.sbb(b, 0UL) {
        u256_sbb_mismatches = u256_sbb_mismatches + 1
      }
    }
  }
  assert_true(u256_sbb_mismatches > 0)
}

///|
test "SCR-004: U256 add/sub/mul/mul_u64/add_mod/sub_mod match BigInt oracle" {
  // Full carry-chain ripple across all 4 limbs
  let carry_chain = U256::max().adc(U256::zero(), 1UL)
  assert_eq(carry_chain.value, U256::zero())
  assert_eq(carry_chain.carry, 1UL)

  let borrow_chain = U256::zero().sbb(U256::zero(), 1UL)
  assert_eq(borrow_chain.value, U256::max())
  assert_eq(borrow_chain.borrow, 1UL)

  let aa = 0xAAAA_AAAA_AAAA_AAAAUL
  let f5 = 0x5555_5555_5555_5555UL
  let alt_sum = U256::from_limbs(aa, aa, aa, aa).adc(
    U256::from_limbs(f5, f5, f5, f5),
    1UL,
  )
  assert_eq(alt_sum.value, U256::zero())
  assert_eq(alt_sum.carry, 1UL)

  // Full matrix vs BigInt oracle
  assert_eq(check_u256_adc_mismatches(fn(a, b, c) { a.adc(b, c) }), 0)
  assert_eq(check_u256_mul_mismatches(fn(a, b) { a.mul_wide(b) }), 0)

  let corpus = u256_corpus()
  let b256 = @bigint.BigInt::from_int(1) << 256
  for a in corpus {
    let ba = u256_to_bigint(a)
    for b in corpus {
      let bb = u256_to_bigint(b)
      for bin = 0UL; bin <= 1UL; bin = bin + 1UL {
        let d = a.sbb(b, bin)
        assert_true(d.borrow <= 1UL)
        let got = u256_to_bigint(d.value) -
          @bigint.BigInt::from_uint64(d.borrow) * b256
        assert_eq(got, ba - bb - @bigint.BigInt::from_uint64(bin))
      }
      assert_eq(ct_lt_u256(a, b).to_bool(), ba < bb)
      assert_eq(ct_ge_u256(a, b).to_bool(), ba >= bb)
      assert_eq(ct_eq_u256(a, b).to_bool(), ba == bb)
    }
    for s in [0UL, 1UL, 0xAAAA_AAAA_AAAA_AAAAUL, 0xFFFF_FFFF_FFFF_FFFFUL] {
      let (lo, hi) = a.mul_u64(s)
      let got = u256_to_bigint(lo) + @bigint.BigInt::from_uint64(hi) * b256
      assert_eq(got, ba * @bigint.BigInt::from_uint64(s))
    }
  }

  // Modular add/sub against real cryptographic moduli + U256::max()
  let moduli : Array[U256] = [
    U256::from_hex_be(
      "7fffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffed",
    ).unwrap(), // Ed25519 p = 2^255 - 19
    U256::from_hex_be(
      "1000000000000000000000000000000014def9dea2f79cd65812631a5cf5d3ed",
    ).unwrap(), // Ed25519 L
    U256::from_hex_be(
      "fffffffffffffffffffffffffffffffffffffffffffffffffffffffefffffc2f",
    ).unwrap(), // secp256k1 p
    U256::max(),
  ]
  for m in moduli {
    let bm = u256_to_bigint(m)
    let m_minus_1 = m.wrapping_sub(U256::one())
    let samples : Array[U256] = [
      U256::zero(),
      U256::one(),
      m_minus_1,
      m.wrapping_sub(U256::from_u64(2UL)),
    ]
    for c in corpus {
      if ct_lt_u256(c, m).to_bool() {
        samples.push(c)
      }
    }
    for a in samples {
      let ba = u256_to_bigint(a)
      for b in samples {
        let bb = u256_to_bigint(b)
        let am = a.add_mod(b, m)
        assert_eq(u256_to_bigint(am), (ba + bb) % bm)
        let sm = a.sub_mod(b, m)
        assert_eq(u256_to_bigint(sm), (ba - bb + bm) % bm)
      }
    }
  }
}

///|
test "SCR-002: constant-time Choice, select, swap, eq, lt, cswap, and lookup" {
  // Choice bit discipline & masking
  assert_eq(Choice::from_bit(0UL).to_u64(), 0UL)
  assert_eq(Choice::from_bit(1UL).to_u64(), 1UL)
  assert_eq(Choice::from_bit(0xFFFF_FFFF_FFFF_FFFEUL).to_u64(), 0UL)
  assert_eq(Choice::from_bit(0xFFFF_FFFF_FFFF_FFFFUL).to_u64(), 1UL)
  assert_eq(Choice::false_().mask_u64(), 0UL)
  assert_eq(Choice::true_().mask_u64(), 0xFFFF_FFFF_FFFF_FFFFUL)
  assert_eq(Choice::false_().mask_u32(), 0U)
  assert_eq(Choice::true_().mask_u32(), 0xFFFF_FFFFU)
  assert_eq(Choice::false_().mask_byte(), b'\x00')
  assert_eq(Choice::true_().mask_byte(), b'\xff')

  // Choice combinators
  let f = Choice::false_()
  let t = Choice::true_()
  assert_eq(f.not(), t)
  assert_eq(t.not(), f)
  assert_eq(t.bit_and(t), t)
  assert_eq(t.bit_and(f), f)
  assert_eq(f.bit_or(t), t)
  assert_eq(f.bit_or(f), f)
  assert_eq(t.bit_xor(t), f)
  assert_eq(t.bit_xor(f), t)

  // Edge values including MSB (critical for JS/Wasm unsigned shift parity)
  for x in u64_corpus() {
    assert_eq(ct_is_zero_u64(x).to_bool(), x == 0UL)
    assert_eq(ct_is_nonzero_u64(x).to_bool(), x != 0UL)
    assert_eq(ct_eq_u64(x, x), t)
    assert_eq(ct_eq_u64(x, x ^ 1UL), f)
    assert_eq(ct_select_u64(t, x, x ^ 0xFFFF_FFFF_FFFF_FFFFUL), x)
    assert_eq(
      ct_select_u64(f, x, x ^ 0xFFFF_FFFF_FFFF_FFFFUL),
      x ^ 0xFFFF_FFFF_FFFF_FFFFUL,
    )
    let y = x ^ 0x5555_AAAA_5555_AAAAUL
    assert_eq(ct_swap_u64(f, x, y), (x, y))
    assert_eq(ct_swap_u64(t, x, y), (y, x))
    assert_eq(ct_lt_u64(x, y).to_bool(), x < y)
    assert_eq(ct_gt_u64(x, y).to_bool(), x > y)
    assert_eq(ct_le_u64(x, y).to_bool(), x <= y)
    assert_eq(ct_ge_u64(x, y).to_bool(), x >= y)
  }

  for x in u32_corpus() {
    assert_eq(ct_is_zero_u32(x).to_bool(), x == 0U)
    assert_eq(ct_is_nonzero_u32(x).to_bool(), x != 0U)
    let y = x ^ 0xA5A5_5A5AU
    assert_eq(ct_lt_u32(x, y).to_bool(), x < y)
    assert_eq(ct_select_u32(t, x, y), x)
    assert_eq(ct_select_u32(f, x, y), y)
    assert_eq(ct_swap_u32(t, x, y), (y, x))
    assert_eq(ct_swap_u32(f, x, y), (x, y))
  }

  // Byte and slice CT operations
  assert_eq(ct_eq_byte(b'\xaa', b'\xaa'), t)
  assert_eq(ct_eq_byte(b'\xaa', b'\x55'), f)
  assert_eq(ct_select_byte(t, b'\xaa', b'\x55'), b'\xaa')
  assert_eq(ct_select_byte(f, b'\xaa', b'\x55'), b'\x55')
  assert_eq(ct_eq_bytes(b"\x01\x02\x03", b"\x01\x02\x03"), t)
  assert_eq(ct_eq_bytes(b"\x01\x02\x03", b"\x01\x02\x04"), f)
  assert_eq(ct_eq_bytes(b"\x01\x02", b"\x01\x02\x03"), f)

  // In-place array cswap (distinct arrays, mismatched length, and aliased array safety!)
  let a : FixedArray[UInt64] = [1UL, 0xAAAA_AAAA_AAAA_AAAAUL]
  let b : FixedArray[UInt64] = [2UL, 0x5555_5555_5555_5555UL]
  assert_true(ct_cswap_u64_array(f, a, b))
  assert_eq(a[0], 1UL)
  assert_eq(b[0], 2UL)
  assert_true(ct_cswap_u64_array(t, a, b))
  assert_eq(a[0], 2UL)
  assert_eq(a[1], 0x5555_5555_5555_5555UL)
  assert_eq(b[0], 1UL)
  assert_eq(b[1], 0xAAAA_AAAA_AAAA_AAAAUL)
  assert_false(ct_cswap_u64_array(t, a, [9UL]))
  // Aliased array must NOT zero itself
  assert_true(ct_cswap_u64_array(t, a, a))
  assert_eq(a[0], 2UL)
  assert_eq(a[1], 0x5555_5555_5555_5555UL)

  let ba : FixedArray[Byte] = [b'\xaa', b'\x01']
  let bb : FixedArray[Byte] = [b'\x55', b'\xfe']
  assert_true(ct_cswap_bytes(t, ba, bb))
  assert_eq(ba[0], b'\x55')
  assert_eq(bb[0], b'\xaa')
  assert_true(ct_cswap_bytes(t, ba, ba))
  assert_eq(ba[0], b'\x55')
  assert_eq(ct_eq_fixed_bytes(ba, [b'\x55', b'\xfe']), t)
  assert_eq(ct_eq_fixed_bytes(ba, bb), f)

  // U256 ct_select, ct_swap, ct_lookup
  let u0 = U256::from_u64(11UL)
  let u1 = U256::from_u64(22UL)
  let u2 = U256::max()
  assert_eq(ct_select_u256(t, u0, u1), u0)
  assert_eq(ct_select_u256(f, u0, u1), u1)
  assert_eq(ct_swap_u256(t, u0, u1), (u1, u0))
  assert_eq(ct_swap_u256(f, u0, u1), (u0, u1))
  let utbl : FixedArray[U256] = [u0, u1, u2]
  assert_eq(ct_lookup_u256(utbl, 0U), u0)
  assert_eq(ct_lookup_u256(utbl, 1U), u1)
  assert_eq(ct_lookup_u256(utbl, 2U), u2)
  assert_eq(ct_lookup_u256(utbl, 9U), U256::zero())

  // Digest32 integration
  let d0 = u2.to_digest32_le()
  let d1 = u1.to_digest32_le()
  assert_eq(ct_eq_digest32(d0, d0), t)
  assert_eq(ct_eq_digest32(d0, d1), f)
}

///|
test "SCR-008: canonical byte/hex encodings and stable error codes" {
  let v = U256::from_limbs(
    0x0123_4567_89AB_CDEFUL,
    0xFEDC_BA98_7654_3210UL,
    0xAAAA_AAAA_AAAA_AAAAUL,
    0x5555_5555_5555_5555UL,
  )
  assert_eq(
    v.to_hex_be(),
    "5555555555555555aaaaaaaaaaaaaaaafedcba98765432100123456789abcdef",
  )
  assert_eq(U256::from_le_bytes(v.to_le_bytes()), Ok(v))
  assert_eq(U256::from_be_bytes(v.to_be_bytes()), Ok(v))
  assert_eq(U256::from_hex_be(v.to_hex_be()), Ok(v))
  assert_eq(U256::from_digest32_le(v.to_digest32_le()), v)
  assert_eq(U256::from_digest32_be(v.to_digest32_be()), v)

  // Stable cross-target error codes
  assert_eq(
    U256::from_le_bytes(Bytes::make(31, b'\x00')),
    Err(@ct.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(
    U256::from_le_bytes(Bytes::make(33, b'\x00')),
    Err(@ct.ProtocolErrorCode::TrailingBytes),
  )
  assert_eq(
    U256::from_be_bytes(Bytes::make(0, b'\x00')),
    Err(@ct.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(
    U256::from_be_bytes(Bytes::make(64, b'\x00')),
    Err(@ct.ProtocolErrorCode::TrailingBytes),
  )
  // Reject non-canonical uppercase hex and bad lengths
  assert_eq(
    U256::from_hex_be(
      "5555555555555555AAAAAAAAAAAAAAAAfedcba98765432100123456789abcdef",
    ),
    Err(@ct.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(
    U256::from_hex_be("00"),
    Err(@ct.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(
    U256::from_hex_be(
      "5555555555555555aaaaaaaaaaaaaaaafedcba98765432100123456789abcdef00",
    ),
    Err(@ct.ProtocolErrorCode::TrailingBytes),
  )
}

///|
test "SCR-008: 4-target bit-exact deterministic corpus fingerprint" {
  // First verify internal test_sha256 against FIPS 180-4 "abc" reference vector
  assert_eq(
    bytes_to_hex(test_sha256(b"abc")),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )

  // Fold EVERY limb, U256, U512, CT, and CT-tuple output into a single byte transcript
  let buf : Array[Byte] = []
  let push_u64 = fn(v : UInt64) {
    for i = 0; i < 8; i = i + 1 {
      buf.push(((v >> (i * 8)) & 0xFFUL).to_byte())
    }
  }
  let push_bytes = fn(bs : Bytes) {
    for i = 0; i < bs.length(); i = i + 1 {
      buf.push(bs[i])
    }
  }

  for a in u32_corpus() {
    for b in u32_corpus() {
      let p = mul_wide_u32(a, b)
      push_u64(p.lo.to_uint64() | (p.hi.to_uint64() << 32))
      let s = adc_u32(a, b, 1U)
      push_u64(s.value.to_uint64() | (s.carry.to_uint64() << 32))
      let d = sbb_u32(a, b, 1U)
      push_u64(d.value.to_uint64() | (d.borrow.to_uint64() << 32))
    }
  }

  for a in u64_corpus() {
    for b in u64_corpus() {
      let p = mul_wide_u64(a, b)
      push_u64(p.lo)
      push_u64(p.hi)
      let s = adc_u64(a, b, 1UL)
      push_u64(s.value)
      push_u64(s.carry)
      let d = sbb_u64(a, b, 1UL)
      push_u64(d.value)
      push_u64(d.borrow)
      push_u64(ct_select_u64(ct_lt_u64(a, b), a, b))
    }
  }

  for a in u256_corpus() {
    for b in u256_corpus() {
      let s = a.adc(b, 1UL)
      push_bytes(s.value.to_le_bytes())
      push_u64(s.carry)
      let d = a.sbb(b, 1UL)
      push_bytes(d.value.to_le_bytes())
      push_u64(d.borrow)
      let p = a.mul_wide(b)
      push_bytes(p.to_le_bytes())
    }
  }

  let sample_tuple : ConstantTimeTuple = {
    primitive_id: "crypto_core.mul_wide_u64",
    suite: @ct.CryptoSuite::Ed25519Pure,
    target: @ct.TargetArch::Native,
    source_digest: "sha256:source-v030",
    build_flags: ["-O2", "-target=native"],
    toolchain_version: "moonc-v1.0.0-rc1+3c0520448",
    binary_digest: "sha256:bin-v030",
  }
  push_bytes(sample_tuple.canonical_bytes())

  let digest = bytes_to_hex(test_sha256(Bytes::from_array(buf)))
  // Pin exact digest across all 4 targets (`native`, `wasm`, `wasm-gc`, `js`):
  // any 1-bit divergence on any target fails this assertion.
  assert_eq(
    digest,
    "0bc9d48a4a3c8bbc236a12fe8eab57969ee6f02aa9d1e46e2ce1bd0122805b46",
  )
}

///|
test "SCR-002: constant-time release gate accepts valid receipt and rejects mutations" {
  // Honest catalog & posture checks (Non-Upgradable Evidence)
  let catalog = core_primitive_catalog()
  assert_true(catalog.length() >= 18)
  for entry in catalog {
    assert_true(entry.branch_free_source)
    assert_false(entry.secret_memory_indexing)
    assert_false(entry.uses_integer_division)
    // Pure source MUST stay StaticSourceOnly, never pre-upgraded to TargetVerified
    assert_eq(entry.default_evidence_tier, StaticSourceOnly)
  }

  for t in [
    @ct.TargetArch::Native,
    @ct.TargetArch::Wasm,
    @ct.TargetArch::WasmGc,
    @ct.TargetArch::Js,
  ] {
    let posture = target_default_ct_posture(t)
    assert_true(posture.requires_target_receipt_for_secret_ops)
    assert_true(posture.default_tier != TargetVerified)
    assert_false(posture.known_limitations.is_empty())
  }

  let expected : ConstantTimeTuple = {
    primitive_id: "crypto_core.mul_wide_u64",
    suite: @ct.CryptoSuite::Ed25519Pure,
    target: @ct.TargetArch::Native,
    source_digest: "sha256:1111111111111111",
    build_flags: ["-O2", "-fno-exceptions"],
    toolchain_version: "tc:sha256:ea963b821b50400d",
    binary_digest: "sha256:2222222222222222",
  }
  let valid_receipt : ConstantTimeEvidenceReceipt = {
    schema_version: CT_EVIDENCE_SCHEMA_VERSION,
    tuple: expected,
    leakage_model: BranchMemoryAndOperandTiming,
    evidence_tier: TargetVerified,
    branch_trace: {
      status: Passed,
      tool_name: "ctgrind-aarch64",
      leak_count: 0,
      notes: "0 secret-dependent branches or addresses",
    },
    operand_check: {
      status: Passed,
      checked_instructions: ["mul", "umulh", "adds", "subs"],
      flagged_instructions: [],
    },
    timing: {
      status: Passed,
      hardware_profile: "nvidia-spark-n1x-aarch64",
      cpu_features: ["aarch64", "dit"],
      fixed_vs_random_samples: 1000000L,
      max_abs_t_statistic_milli: 1420L,
      threshold_t_statistic_milli: 4500L,
      positive_control_detected: true,
      positive_control_t_milli: 28500L,
      clean_baseline_passed: true,
      clean_baseline_t_milli: 890L,
    },
    tool_limitations: [
      "Measured on single declared aarch64 host; re-verify on other microarchitectures",
    ],
  }

  let policy = ConstantTimeGatePolicy::default_v030()

  // Positive case: exact valid receipt admitted under independent policy
  let ok = validate_constant_time_receipt(valid_receipt, expected, policy)
  assert_true(ok.is_admitted())
  assert_eq(ok.error_code(), @ct.ProtocolErrorCode::Ok)

  // Scenario: change optimizer flag (-O2 -> -O3) MUST reject with BoundaryMismatch
  let changed_opt = { ..expected, build_flags: ["-O3", "-fno-exceptions"] }
  let v_opt = validate_constant_time_receipt(valid_receipt, changed_opt, policy)
  assert_false(v_opt.is_admitted())
  assert_eq(v_opt.error_code(), @ct.ProtocolErrorCode::BoundaryMismatch)

  // Scenario: change target (Native -> Wasm) MUST reject with BoundaryMismatch
  let changed_target = { ..expected, target: @ct.TargetArch::Wasm }
  let v_tgt = validate_constant_time_receipt(
    valid_receipt,
    changed_target,
    policy,
  )
  assert_false(v_tgt.is_admitted())
  assert_eq(v_tgt.error_code(), @ct.ProtocolErrorCode::BoundaryMismatch)

  // Scenario: change source, toolchain, or binary digest MUST reject
  assert_eq(
    validate_constant_time_receipt(
      valid_receipt,
      { ..expected, source_digest: "sha256:changed" },
      policy,
    ).error_code(),
    @ct.ProtocolErrorCode::BoundaryMismatch,
  )
  assert_eq(
    validate_constant_time_receipt(
      valid_receipt,
      { ..expected, toolchain_version: "tc:sha256:changed" },
      policy,
    ).error_code(),
    @ct.ProtocolErrorCode::BoundaryMismatch,
  )
  assert_eq(
    validate_constant_time_receipt(
      valid_receipt,
      { ..expected, binary_digest: "sha256:changed" },
      policy,
    ).error_code(),
    @ct.ProtocolErrorCode::BoundaryMismatch,
  )

  // Non-upgradable tier: StaticSourceOnly & NotClaimed MUST be rejected
  assert_eq(
    validate_constant_time_receipt(
      { ..valid_receipt, evidence_tier: StaticSourceOnly },
      expected,
      policy,
    ),
    Rejected(@ct.ProtocolErrorCode::InvalidProof, [InsufficientEvidenceTier]),
  )
  assert_eq(
    validate_constant_time_receipt(
      { ..valid_receipt, evidence_tier: NotClaimed },
      expected,
      policy,
    ),
    Rejected(@ct.ProtocolErrorCode::InvalidProof, [InsufficientEvidenceTier]),
  )

  // Branch leak detected MUST fail
  assert_eq(
    validate_constant_time_receipt(
      {
        ..valid_receipt,
        branch_trace: { ..valid_receipt.branch_trace, leak_count: 1 },
      },
      expected,
      policy,
    ),
    Rejected(@ct.ProtocolErrorCode::InvalidProof, [BranchOrAddressLeakDetected]),
  )

  // Flagged operand-sensitive instruction MUST fail
  assert_eq(
    validate_constant_time_receipt(
      {
        ..valid_receipt,
        operand_check: {
          ..valid_receipt.operand_check,
          flagged_instructions: ["udiv"],
        },
      },
      expected,
      policy,
    ),
    Rejected(
      @ct.ProtocolErrorCode::InvalidProof,
      [OperandSensitiveInstructionFlagged],
    ),
  )

  // Missing positive control MUST fail
  assert_eq(
    validate_constant_time_receipt(
      {
        ..valid_receipt,
        timing: { ..valid_receipt.timing, positive_control_detected: false },
      },
      expected,
      policy,
    ),
    Rejected(@ct.ProtocolErrorCode::InvalidProof, [MissingPositiveControl]),
  )

  // Weak positive control (below policy threshold) MUST fail
  assert_eq(
    validate_constant_time_receipt(
      {
        ..valid_receipt,
        timing: { ..valid_receipt.timing, positive_control_t_milli: 2000L },
      },
      expected,
      policy,
    ),
    Rejected(@ct.ProtocolErrorCode::InvalidProof, [MissingPositiveControl]),
  )

  // Failed clean baseline MUST fail
  assert_eq(
    validate_constant_time_receipt(
      {
        ..valid_receipt,
        timing: { ..valid_receipt.timing, clean_baseline_passed: false },
      },
      expected,
      policy,
    ),
    Rejected(@ct.ProtocolErrorCode::InvalidProof, [MissingCleanBaseline]),
  )

  // Empirical timing t-statistic reaching policy threshold MUST fail
  assert_eq(
    validate_constant_time_receipt(
      {
        ..valid_receipt,
        timing: { ..valid_receipt.timing, max_abs_t_statistic_milli: 4500L },
      },
      expected,
      policy,
    ),
    Rejected(@ct.ProtocolErrorCode::InvalidProof, [EmpiricalTimingFailed]),
  )

  // Missing tool limitations or CPU features MUST fail
  assert_eq(
    validate_constant_time_receipt(
      { ..valid_receipt, tool_limitations: [] },
      expected,
      policy,
    ),
    Rejected(@ct.ProtocolErrorCode::InvalidProof, [MissingHardwareOrLimitations]),
  )
  assert_eq(
    validate_constant_time_receipt(
      { ..valid_receipt, timing: { ..valid_receipt.timing, cpu_features: [""] } },
      expected,
      policy,
    ),
    Rejected(@ct.ProtocolErrorCode::InvalidProof, [MissingHardwareOrLimitations]),
  )

  // Canonical tuple encoding differentiates flag order/content deterministically
  assert_true(expected.canonical_bytes() != changed_opt.canonical_bytes())
  assert_true(expected.canonical_bytes() != changed_target.canonical_bytes())

  // Schema version & empty-field rejections map deterministically to InvalidEncoding
  assert_eq(
    validate_constant_time_receipt(
      { ..valid_receipt, schema_version: 99 },
      expected,
      policy,
    ),
    Rejected(@ct.ProtocolErrorCode::InvalidEncoding, [UnsupportedSchemaVersion]),
  )
  assert_eq(
    validate_constant_time_receipt(
      { ..valid_receipt, leakage_model: Custom("") },
      expected,
      policy,
    ),
    Rejected(
      @ct.ProtocolErrorCode::InvalidEncoding,
      [EmptyTupleField("leakage_model")],
    ),
  )
  let empty_src_tuple = { ..expected, source_digest: "" }
  assert_eq(
    validate_constant_time_receipt(
      { ..valid_receipt, tuple: empty_src_tuple },
      empty_src_tuple,
      policy,
    ),
    Rejected(
      @ct.ProtocolErrorCode::InvalidEncoding,
      [EmptyTupleField("source_digest")],
    ),
  )
}

///|
test "SCR-002 NEGATIVE CONTROL: reject self-attested permissive receipt threshold" {
  let strict_policy : ConstantTimeGatePolicy = {
    max_allowed_abs_t_milli: 4500L, // 4.5
    min_positive_control_t_milli: 4500L, // 4.5
    min_samples: 10000L,
  }
  let expected : ConstantTimeTuple = {
    primitive_id: "crypto_core.mul_wide_u64",
    suite: @ct.CryptoSuite::Ed25519Pure,
    target: @ct.TargetArch::Native,
    source_digest: "sha256:aaaa1111",
    build_flags: ["-O2"],
    toolchain_version: "tc:sha256:ea963b821b50400d",
    binary_digest: "sha256:bbbb2222",
  }
  let base_receipt : ConstantTimeEvidenceReceipt = {
    schema_version: CT_EVIDENCE_SCHEMA_VERSION,
    tuple: expected,
    leakage_model: BranchMemoryAndOperandTiming,
    evidence_tier: TargetVerified,
    branch_trace: {
      status: Passed,
      tool_name: "ctgrind-aarch64",
      leak_count: 0,
      notes: "clean",
    },
    operand_check: {
      status: Passed,
      checked_instructions: ["mul", "umulh"],
      flagged_instructions: [],
    },
    timing: {
      status: Passed,
      hardware_profile: "nvidia-spark-n1x-aarch64",
      cpu_features: ["aarch64", "dit"],
      fixed_vs_random_samples: 100000L,
      max_abs_t_statistic_milli: 1200L,
      threshold_t_statistic_milli: 4500L,
      positive_control_detected: true,
      positive_control_t_milli: 25000L,
      clean_baseline_passed: true,
      clean_baseline_t_milli: 900L,
    },
    tool_limitations: ["Single host measurement"],
  }
  assert_true(
    validate_constant_time_receipt(base_receipt, expected, strict_policy).is_admitted(),
  )

  // Self-attestation attack 1: permissive threshold (100.0) with leaky observed t (12.0)
  // MUST be rejected by strict policy (max_t = 4.5).
  let self_attested_leaky : ConstantTimeEvidenceReceipt = {
    ..base_receipt,
    timing: {
      ..base_receipt.timing,
      threshold_t_statistic_milli: 100000L, // 100.0
      max_abs_t_statistic_milli: 12000L, // 12.0
      positive_control_t_milli: 200000L, // 200.0
    },
  }
  assert_eq(
    validate_constant_time_receipt(
      self_attested_leaky,
      expected,
      strict_policy,
    ),
    Rejected(
      @ct.ProtocolErrorCode::InvalidProof,
      [PermissiveReceiptThreshold, EmpiricalTimingFailed],
    ),
  )

  // Self-attestation attack 2: declared threshold looser than policy (10.0 > 4.5)
  // MUST be rejected even when observed t (1.2) is below 4.5.
  let looser_threshold_only : ConstantTimeEvidenceReceipt = {
    ..base_receipt,
    timing: { ..base_receipt.timing, threshold_t_statistic_milli: 10000L },
  }
  assert_eq(
    validate_constant_time_receipt(
      looser_threshold_only,
      expected,
      strict_policy,
    ),
    Rejected(@ct.ProtocolErrorCode::InvalidProof, [PermissiveReceiptThreshold]),
  )

  // Self-attestation attack 3: weak positive control (1.5) trying to hide under
  // a tiny declared threshold (1.0) MUST still be judged against policy (4.5).
  let tiny_threshold_weak_pc : ConstantTimeEvidenceReceipt = {
    ..base_receipt,
    timing: {
      ..base_receipt.timing,
      threshold_t_statistic_milli: 1000L,
      max_abs_t_statistic_milli: 500L,
      positive_control_t_milli: 1500L,
    },
  }
  assert_eq(
    validate_constant_time_receipt(
      tiny_threshold_weak_pc,
      expected,
      strict_policy,
    ),
    Rejected(@ct.ProtocolErrorCode::InvalidProof, [MissingPositiveControl]),
  )

  // Self-attestation attack 4: clean baseline (6.0) exceeding policy (4.5) under
  // looser declared threshold (10.0) MUST be rejected.
  let bad_baseline_looser_thresh : ConstantTimeEvidenceReceipt = {
    ..base_receipt,
    timing: {
      ..base_receipt.timing,
      threshold_t_statistic_milli: 10000L,
      clean_baseline_t_milli: 6000L,
    },
  }
  assert_eq(
    validate_constant_time_receipt(
      bad_baseline_looser_thresh,
      expected,
      strict_policy,
    ),
    Rejected(
      @ct.ProtocolErrorCode::InvalidProof,
      [PermissiveReceiptThreshold, MissingCleanBaseline],
    ),
  )

  // Insufficient samples below policy.min_samples MUST be rejected.
  let too_few_samples : ConstantTimeEvidenceReceipt = {
    ..base_receipt,
    timing: { ..base_receipt.timing, fixed_vs_random_samples: 500L },
  }
  assert_eq(
    validate_constant_time_receipt(too_few_samples, expected, strict_policy),
    Rejected(@ct.ProtocolErrorCode::InvalidProof, [EmpiricalTimingFailed]),
  )

  // Stricter independent policy (max_t = 1.0) rejects previously passing 1.2 receipt.
  let tighter_policy : ConstantTimeGatePolicy = {
    max_allowed_abs_t_milli: 1000L,
    min_positive_control_t_milli: 4500L,
    min_samples: 10000L,
  }
  assert_eq(
    validate_constant_time_receipt(base_receipt, expected, tighter_policy),
    Rejected(
      @ct.ProtocolErrorCode::InvalidProof,
      [PermissiveReceiptThreshold, EmpiricalTimingFailed],
    ),
  )

  // Invalid gate policy (zero/negative threshold) fails closed with InvalidEncoding.
  let bad_policy : ConstantTimeGatePolicy = {
    max_allowed_abs_t_milli: 0L,
    min_positive_control_t_milli: 4500L,
    min_samples: 10000L,
  }
  let v_bad = validate_constant_time_receipt(base_receipt, expected, bad_policy)
  assert_false(v_bad.is_admitted())
  assert_eq(v_bad.error_code(), @ct.ProtocolErrorCode::InvalidEncoding)
}

///|
test "U256::add_mod and sub_mod: canonical boundary guarantees vs non-canonical out-of-contract regime" {
  let ed25519_p = U256::from_hex_be(
    "7fffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffed",
  ).unwrap()
  let secp256k1_p = U256::from_hex_be(
    "fffffffffffffffffffffffffffffffffffffffffffffffffffffffefffffc2f",
  ).unwrap()
  let p256_p = U256::from_hex_be(
    "ffffffff00000001000000000000000000000000ffffffffffffffffffffffff",
  ).unwrap()

  // 1. Canonical regime (`m > 0`, `a < m`, `b < m`): exact modular result AND strictly `< m`
  //    across tiny moduli (1, 2, 3), 255-bit, 256-bit cryptographic primes, and U256::max().
  let canonical_moduli : Array[U256] = [
    U256::one(),
    U256::from_u64(2UL),
    U256::from_u64(3UL),
    ed25519_p,
    secp256k1_p,
    p256_p,
    U256::max(),
  ]
  for m in canonical_moduli {
    let bm = u256_to_bigint(m)
    let m_minus_1 = m.wrapping_sub(U256::one())
    let edges : Array[U256] = [U256::zero(), m_minus_1]
    if ct_lt_u256(U256::one(), m).to_bool() {
      edges.push(U256::one())
    }
    if ct_lt_u256(U256::from_u64(2UL), m).to_bool() {
      edges.push(m.wrapping_sub(U256::from_u64(2UL)))
    }
    for a in edges {
      assert_true(ct_lt_u256(a, m).to_bool())
      let ba = u256_to_bigint(a)
      for b in edges {
        assert_true(ct_lt_u256(b, m).to_bool())
        let bb = u256_to_bigint(b)
        let am = a.add_mod(b, m)
        assert_true(ct_lt_u256(am, m).to_bool())
        assert_eq(u256_to_bigint(am), (ba + bb) % bm)
        let sm = a.sub_mod(b, m)
        assert_true(ct_lt_u256(sm, m).to_bool())
        assert_eq(u256_to_bigint(sm), (ba - bb + bm) % bm)
      }
    }
  }

  // 2. Non-canonical out-of-contract regime (`a >= m` or `b >= m`):
  //    Pin why callers MUST canonicalize inputs before invoking single-reduction add_mod/sub_mod.
  //
  // 2a. `add_mod(m, m, m)` yields non-canonical `m` (`>= m`), whereas `(m + m) mod m == 0`.
  assert_eq(ed25519_p.add_mod(ed25519_p, ed25519_p), ed25519_p)
  assert_false(ct_lt_u256(ed25519_p.add_mod(ed25519_p, ed25519_p), ed25519_p).to_bool())
  assert_eq(secp256k1_p.add_mod(secp256k1_p, secp256k1_p), secp256k1_p)
  assert_false(
    ct_lt_u256(secp256k1_p.add_mod(secp256k1_p, secp256k1_p), secp256k1_p).to_bool(),
  )

  // 2b. `add_mod(max, max, secp256k1_p)`: since `max + max >= 2^256 + secp256k1_p`,
  //     single subtraction drops 2^256 and yields a different residue class modulo secp256k1_p.
  let max_u = U256::max()
  let bad_add_overflow = max_u.add_mod(max_u, secp256k1_p)
  let expected_add_mod = (u256_to_bigint(max_u) + u256_to_bigint(max_u)) %
    u256_to_bigint(secp256k1_p)
  assert_true(
    u256_to_bigint(bad_add_overflow) % u256_to_bigint(secp256k1_p) !=
    expected_add_mod,
  )

  // 2c. `sub_mod(m, 0, m)` yields non-canonical `m` (`>= m`), whereas `(m - 0) mod m == 0`.
  assert_eq(ed25519_p.sub_mod(U256::zero(), ed25519_p), ed25519_p)
  assert_eq(secp256k1_p.sub_mod(U256::zero(), secp256k1_p), secp256k1_p)

  // 2d. `sub_mod(0, m + 1, secp256k1_p)`: `other - self > m` wraps to `U256::max()` (`>= m`
  //     and wrong residue class compared to `(0 - (m + 1)) mod m == m - 1`).
  let k1_p_plus_1 = secp256k1_p.adc(U256::one(), 0UL).value
  let bad_sub_k1 = U256::zero().sub_mod(k1_p_plus_1, secp256k1_p)
  assert_eq(bad_sub_k1, U256::max())
  assert_false(ct_lt_u256(bad_sub_k1, secp256k1_p).to_bool())
  assert_true(
    u256_to_bigint(bad_sub_k1) % u256_to_bigint(secp256k1_p) !=
    u256_to_bigint(secp256k1_p.wrapping_sub(U256::one())),
  )

  // 2e. `sub_mod(0, 2*ed25519_p, ed25519_p)`: non-canonical `> m` and non-zero residue mod m.
  let two_ed_p = ed25519_p.adc(ed25519_p, 0UL).value
  let bad_sub_ed = U256::zero().sub_mod(two_ed_p, ed25519_p)
  assert_false(ct_lt_u256(bad_sub_ed, ed25519_p).to_bool())
  assert_true(u256_to_bigint(bad_sub_ed) % u256_to_bigint(ed25519_p) != 0N)
}
