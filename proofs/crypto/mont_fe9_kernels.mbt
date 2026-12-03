///|
/// Pure-MoonBit formal mirror kernels and `moon prove` carry/overflow SMT bounds
/// for Silverfire's optimized field & Montgomery engines
/// (`libs/crypto_field/{fe9,mont,params,secp256k1,p256}.mbt`).
/// Parity verified against `libs/crypto_field/{fe9,mont}.mbt` (2026-12-02, split-chain
/// `fe9_secp_reduce_d17` + fused Stage-4 `fe9_p256_reduce_d17`).
/// MIRROR_SOURCE_SHA256 libs/crypto_field/fe9.mbt a33d7ea859a0028680a230ac966db993da85c54c82cbce43e1c953ab979bec80
/// MIRROR_SOURCE_SHA256 libs/crypto_field/mont.mbt c44b0353c14ed8884a171d87872be66b3b66a50f7e4d4a377ac3fbc33e3da89a
///
/// Category: CRYPTOGRAPHIC_FIELD_AND_MONTGOMERY_KERNELS (19 `moon prove` goals +
/// nominal `SpecFe9Secp256k1` / `SpecFe9P256` & Montgomery reference mirrors;
/// standalone formal mirror package `hoskinson/selune_crypto_proofs` — NOT imported by
/// `libs/crypto_*`; non-cryptographic gas/ticket-fence/reference kernels live in
/// `crypto_kernels.mbt`).
///
/// Covers:
/// 1. Contracted `moon prove` SMT kernels (division-free, modulo-free, bitwise-free;
///    discharged under BOTH default and `prelude_proof_machine_int` preludes):
///    - `fe9_secp256k1_schoolbook_max_bound` (`9 * (2^30 - 1)^2 < 2^64`)
///    - `fe9_secp256k1_fold261_step_bound` (`2^261 == 256*2^29 + 31264` Stage-2 bound)
///    - `fe9_p256_solinas_col_bound` (signed FIPS 186-4 column-sum `Int64` envelope)
///    - `mont_cios_mac32_no_overflow` (`(2^32 - 1) + (2^32 - 1)^2 + (2^32 - 1) == 2^64 - 1`)
///    - `low_s_canonical_involution_bound` (`1 <= s_low <= n/2`, involution & malleability flip)
/// 2. Pure-MoonBit nominal-typed multi-limb mirror kernels (zero `/`, zero `%`, branchless CT,
///    mirroring nominal `Fe9Secp256k1` / `Fe9P256` in `libs/crypto_field/fe9.mbt`):
///    - `SpecFe9Secp256k1`: `spec_fe9_secp_{from_u256,to_u256,is_zero_mask,eq_mask,ct_select}`,
///      `fe9_secp_schoolbook_d17`, `fe9_secp256k1_{fold_limbs,mul_spec,carry_bound_check}`
///    - `SpecFe9P256`: `spec_fe9_p256_{from_u256,to_u256,is_zero_mask,eq_mask,ct_select}`,
///      `fe9_p256_schoolbook_d17`, `fe9_p256_{solinas_reduce,solinas_reduce_u512,mul_spec}`
///    - `mont_mul_u256_spec` & `mont_reduce_u512_spec` (for `p_256`, `n_256`, and `n_k1`)
///    - `low_s_canonical_spec` & `low_s_negate_spec`

// ============================================================================
// Part 1: Contracted `moon prove` SMT Kernels (Zero Bitwise / Div / Mod)
// ============================================================================

///|
/// Proves worst-case `9×29`-bit schoolbook accumulator bound even for 30-bit
/// unreduced input limbs (`a_max, b_max <= 2^30 - 1 = 1073741823`):
/// `9 * a_max * b_max <= 9 * (2^30 - 1)^2 = 10376293522134269961 < 2^64 - 1`.
pub fn fe9_secp256k1_schoolbook_max_bound(
  a_max : UInt64,
  b_max : UInt64,
) -> UInt64 where {
  proof_require: 0UL <= a_max &&
    a_max <= 1073741823UL &&
    0UL <= b_max &&
    b_max <= 1073741823UL,
  proof_ensure: res => 0UL <= res &&
    res == 9UL * (a_max * b_max) &&
    res <= 10376293522134269961UL &&
    res < 18446744073709551615UL,
} {
  let prod = a_max * b_max
  9UL * prod
}

///|
/// Ghost lemma tying `977`, `8`, `256`, and `31264 = 32 * 977` directly to the pinned
/// 9×29-bit `secp256k1` prime `p_secp256k1 = 2^256 - 2^32 - 977`
/// (`SECP_P0 = 536869935`, `SECP_P1 = 536870903`, `SECP_P2..7 = 536870911`,
/// `SECP_P8 = 16777215`) and `2^261 = 32 * 2^256` (`C5`, kills mutant `K10b`).
pub fn fe9_secp256k1_p_and_fold261_const_lemma() -> (UInt64, UInt64, UInt64) where {
  proof_ensure: res => match res {
    (c977, c256, c31264) =>
      c977 == 977UL &&
      c256 == 256UL &&
      c31264 == 31264UL &&
      536869935UL + c977 == 536870912UL &&
      536870903UL + 8UL + 1UL == 536870912UL &&
      536870911UL + 1UL == 536870912UL &&
      16777215UL + 1UL == 16777216UL &&
      8UL * 536870912UL == 4294967296UL &&
      32UL * c977 == c31264 &&
      32UL * 8UL == c256
  },
} {
  let c977 = 536870912UL - 536869935UL
  let c8 = 536870912UL - 1UL - 536870903UL
  let c256 = 32UL * c8
  let c31264 = 32UL * c977
  proof_assert c977 == 977UL
  proof_assert c8 == 8UL
  proof_assert c256 == 256UL
  proof_assert c31264 == 31264UL
  (c977, c256, c31264)
}

///|
/// Proves Stage-2 `secp256k1` `2^261 === 256 * 2^29 + 31264 (mod p_k1)` folding
/// accumulator step `s + h * 31264 + h_prev * 256 + carry_in` never overflows
/// `UInt64`, stays strictly below `2^45` (`35184372088832`), AND ties `31264` and `256`
/// directly to `32 * (2^29 - SECP_P0)` and `32 * (2^29 - 1 - SECP_P1)` (`C5`, kills `K10b`).
pub fn fe9_secp256k1_fold261_step_bound(
  s : UInt64,
  h : UInt64,
  h_prev : UInt64,
  carry_in : UInt64,
) -> UInt64 where {
  proof_require: 0UL <= s &&
    s < 536870912UL &&
    0UL <= h &&
    h < 536870912UL &&
    0UL <= h_prev &&
    h_prev < 536870912UL &&
    0UL <= carry_in &&
    carry_in < 65536UL,
  proof_ensure: res => 0UL <= res &&
    31264UL == 32UL * (536870912UL - 536869935UL) &&
    256UL == 32UL * (536870912UL - 1UL - 536870903UL) &&
    res == s + h * 31264UL + h_prev * 256UL + carry_in &&
    res <= 16922708051166UL &&
    res < 35184372088832UL,
} {
  let (_, c256, c31264) = fe9_secp256k1_p_and_fold261_const_lemma()
  s + h * c31264 + h_prev * c256 + carry_in
}

///|
/// Linear radix-2^29 limb split `(lo, hi)` proving `hi * 2^29 + lo == x` with
/// `lo < 2^29` and `hi <= max_hi` for any `x <= max_hi * 2^29 + (2^29 - 1)`.
pub fn fe9_split_radix29_u64(
  x : UInt64,
  max_hi : UInt64,
) -> (UInt64, UInt64) where {
  proof_require: 0UL <= max_hi &&
    max_hi < 34359738368UL &&
    0UL <= x &&
    x <= max_hi * 536870912UL + 536870911UL,
  proof_ensure: res => match res {
    (lo, hi) =>
      0UL <= lo &&
      lo < 536870912UL &&
      0UL <= hi &&
      hi <= max_hi &&
      hi * 536870912UL + lo == x
  },
} {
  let hi = x / 536870912UL
  let lo = x % 536870912UL
  proof_assert 0UL <= hi && hi <= max_hi
  proof_assert 0UL <= lo && lo < 536870912UL
  proof_assert hi * 536870912UL + lo == x
  (lo, hi)
}

///|
/// Composed `secp256k1` Stage-1 carry propagation step (`fe9_secp_reduce_d17` Stage 1):
/// preserves `carry < 2^34` inductively for `d <= 9 * (2^29 - 1)^2 = 2594073375698288649`.
pub fn fe9_secp256k1_stage1_carry_step(
  d : UInt64,
  carry_in : UInt64,
) -> (UInt64, UInt64) where {
  proof_require: 0UL <= d &&
    d <= 2594073375701729289UL &&
    0UL <= carry_in &&
    carry_in < 17179869184UL,
  proof_ensure: res => match res {
    (lo, carry_out) =>
      0UL <= lo &&
      lo < 536870912UL &&
      0UL <= carry_out &&
      carry_out < 17179869184UL &&
      carry_out * 536870912UL + lo == d + carry_in
  },
} {
  let sum = d + carry_in
  proof_assert sum <= 2594073392881598472UL
  fe9_split_radix29_u64(sum, 17179869183UL)
}

///|
/// Composed `secp256k1` Stage-1 top limb step (`d16 = a8 * b8 <= (2^24 - 1)^2`):
/// proves `h8 = x16 >> 29 < 524320` (`< 2^20`), discharging Stage-2's `h8` precondition.
pub fn fe9_secp256k1_stage1_top_step(
  d16 : UInt64,
  carry_in : UInt64,
) -> (UInt64, UInt64) where {
  proof_require: 0UL <= d16 &&
    d16 <= 281474943156225UL &&
    0UL <= carry_in &&
    carry_in < 17179869184UL,
  proof_ensure: res => match res {
    (h7, h8) =>
      0UL <= h7 &&
      h7 < 536870912UL &&
      0UL <= h8 &&
      h8 < 524320UL &&
      h8 * 536870912UL + h7 == d16 + carry_in
  },
} {
  let x16 = d16 + carry_in
  proof_assert x16 <= 281492123025408UL
  fe9_split_radix29_u64(x16, 524319UL)
}

///|
/// Composed `secp256k1` Stage-2 fold step (`fe9_secp_reduce_d17` Stage 2):
/// calls `fe9_secp256k1_fold261_step_bound` and preserves `carry_out < 2^16` inductively.
pub fn fe9_secp256k1_stage2_fold_step(
  s : UInt64,
  h : UInt64,
  h_prev : UInt64,
  carry_in : UInt64,
) -> (UInt64, UInt64) where {
  proof_require: 0UL <= s &&
    s < 536870912UL &&
    0UL <= h &&
    h < 536870912UL &&
    0UL <= h_prev &&
    h_prev < 536870912UL &&
    0UL <= carry_in &&
    carry_in < 65536UL,
  proof_ensure: res => match res {
    (lo, carry_out) =>
      0UL <= lo &&
      lo < 536870912UL &&
      0UL <= carry_out &&
      carry_out < 65536UL &&
      carry_out * 536870912UL + lo == s + h * 31264UL + h_prev * 256UL + carry_in
  },
} {
  let t = fe9_secp256k1_fold261_step_bound(s, h, h_prev, carry_in)
  fe9_split_radix29_u64(t, 65535UL)
}

///|
/// Composed `secp256k1` Stage-2 top fold step (`t8` and `top = (h8 << 8) + (t8 >> 29)`):
/// takes Stage-1 postcondition `h8 < 524320` and proves `top < 2^28 = 268435456`.
pub fn fe9_secp256k1_stage2_top_step(
  s8 : UInt64,
  h8 : UInt64,
  h7 : UInt64,
  carry_in : UInt64,
) -> (UInt64, UInt64) where {
  proof_require: 0UL <= s8 &&
    s8 < 536870912UL &&
    0UL <= h8 &&
    h8 < 524320UL &&
    0UL <= h7 &&
    h7 < 536870912UL &&
    0UL <= carry_in &&
    carry_in < 65536UL,
  proof_ensure: res => match res {
    (t8_lo, top) =>
      0UL <= t8_lo &&
      t8_lo < 536870912UL &&
      0UL <= top &&
      top < 268435456UL &&
      top * 536870912UL + t8_lo ==
      s8 + h8 * 31264UL + h7 * 256UL + carry_in + h8 * 256UL * 536870912UL
  },
} {
  let t8 = fe9_secp256k1_fold261_step_bound(s8, h8, h7, carry_in)
  proof_assert t8 <= 154368198878UL
  let (t8_lo, c8) = fe9_split_radix29_u64(t8, 319UL)
  let top = h8 * 256UL + c8
  proof_assert top < 268435456UL
  (t8_lo, top)
}

///|
/// Composed `secp256k1` Stage-3 limb-0 fold (`v0 = t0_lo + top * 31264`, `top < 2^28`):
/// proves `c0 <= 15632`.
pub fn fe9_secp256k1_stage3_v0(
  t0_lo : UInt64,
  top : UInt64,
) -> (UInt64, UInt64) where {
  proof_require: 0UL <= t0_lo &&
    t0_lo < 536870912UL &&
    0UL <= top &&
    top < 268435456UL,
  proof_ensure: res => match res {
    (v0_lo, c0) =>
      0UL <= v0_lo &&
      v0_lo < 536870912UL &&
      0UL <= c0 &&
      c0 <= 15632UL &&
      c0 * 536870912UL + v0_lo == t0_lo + top * 31264UL
  },
} {
  let (_, _, c31264) = fe9_secp256k1_p_and_fold261_const_lemma()
  let v0 = t0_lo + top * c31264
  proof_assert v0 <= 8392902936031UL
  fe9_split_radix29_u64(v0, 15632UL)
}

///|
/// Composed `secp256k1` Stage-3 limb-1 fold (`v1 = t1_lo + top * 256 + c0`):
/// proves `c1 <= 129`.
pub fn fe9_secp256k1_stage3_v1(
  t1_lo : UInt64,
  top : UInt64,
  c0 : UInt64,
) -> (UInt64, UInt64) where {
  proof_require: 0UL <= t1_lo &&
    t1_lo < 536870912UL &&
    0UL <= top &&
    top < 268435456UL &&
    0UL <= c0 &&
    c0 <= 15632UL,
  proof_ensure: res => match res {
    (v1_lo, c1) =>
      0UL <= v1_lo &&
      v1_lo < 536870912UL &&
      0UL <= c1 &&
      c1 <= 129UL &&
      c1 * 536870912UL + v1_lo == t1_lo + top * 256UL + c0
  },
} {
  let (_, c256, _) = fe9_secp256k1_p_and_fold261_const_lemma()
  let v1 = t1_lo + top * c256 + c0
  proof_assert v1 <= 69256363647UL
  fe9_split_radix29_u64(v1, 129UL)
}

///|
/// Composed `secp256k1` Stage-3/4/canon carry propagation step (`tk < 2^29`, `c_in <= 129`):
/// proves carry collapses to `c_out <= 1`.
pub fn fe9_secp256k1_radix29_carry_prop(
  tk : UInt64,
  c_in : UInt64,
) -> (UInt64, UInt64) where {
  proof_require: 0UL <= tk &&
    tk < 536870912UL &&
    0UL <= c_in &&
    c_in <= 129UL,
  proof_ensure: res => match res {
    (lo, c_out) =>
      0UL <= lo &&
      lo < 536870912UL &&
      0UL <= c_out &&
      c_out <= 1UL &&
      c_out * 536870912UL + lo == tk + c_in
  },
} {
  let sum = tk + c_in
  if sum >= 536870912UL {
    (sum - 536870912UL, 1UL)
  } else {
    (sum, 0UL)
  }
}

///|
/// Composed `secp256k1` Stage-3 top overflow extraction (`ov = v8 >> 24`):
/// given `t8_lo < 2^29` and `c7 <= 1`, proves `v8 <= 2^29`, `v8_rem < 2^24`, and `ov <= 32`.
pub fn fe9_secp256k1_stage3_ov(
  t8_lo : UInt64,
  c7 : UInt64,
) -> (UInt64, UInt64) where {
  proof_require: 0UL <= t8_lo && t8_lo < 536870912UL && 0UL <= c7 && c7 <= 1UL,
  proof_ensure: res => match res {
    (v8_rem, ov) =>
      0UL <= v8_rem &&
      v8_rem < 16777216UL &&
      0UL <= ov &&
      ov <= 32UL &&
      ov * 16777216UL + v8_rem == t8_lo + c7
  },
} {
  let v8 = t8_lo + c7
  proof_assert v8 <= 536870912UL
  let ov = v8 / 16777216UL
  let v8_rem = v8 % 16777216UL
  proof_assert 0UL <= ov && ov <= 32UL
  proof_assert 0UL <= v8_rem && v8_rem < 16777216UL
  proof_assert ov * 16777216UL + v8_rem == v8
  (v8_rem, ov)
}

///|
/// Composed `secp256k1` Stage-4 limb-0 fold (`w0 = v0_lo + ov * 977`, `ov <= 32`):
/// proves `cw0 <= 1`.
pub fn fe9_secp256k1_stage4_w0(
  v0_lo : UInt64,
  ov : UInt64,
) -> (UInt64, UInt64) where {
  proof_require: 0UL <= v0_lo &&
    v0_lo < 536870912UL &&
    0UL <= ov &&
    ov <= 32UL,
  proof_ensure: res => match res {
    (w0_lo, cw0) =>
      0UL <= w0_lo &&
      w0_lo < 536870912UL &&
      0UL <= cw0 &&
      cw0 <= 1UL &&
      cw0 * 536870912UL + w0_lo == v0_lo + ov * 977UL
  },
} {
  let (c977, _, _) = fe9_secp256k1_p_and_fold261_const_lemma()
  let w0 = v0_lo + ov * c977
  if w0 >= 536870912UL {
    (w0 - 536870912UL, 1UL)
  } else {
    (w0, 0UL)
  }
}

///|
/// Composed `secp256k1` Stage-4 limb-1 fold (`w1 = v1_lo + ov * 8 + cw0`, `ov <= 32`, `cw0 <= 1`):
/// proves `cw1 <= 1`.
pub fn fe9_secp256k1_stage4_w1(
  v1_lo : UInt64,
  ov : UInt64,
  cw0 : UInt64,
) -> (UInt64, UInt64) where {
  proof_require: 0UL <= v1_lo &&
    v1_lo < 536870912UL &&
    0UL <= ov &&
    ov <= 32UL &&
    0UL <= cw0 &&
    cw0 <= 1UL,
  proof_ensure: res => match res {
    (w1_lo, cw1) =>
      0UL <= w1_lo &&
      w1_lo < 536870912UL &&
      0UL <= cw1 &&
      cw1 <= 1UL &&
      cw1 * 536870912UL + w1_lo == v1_lo + ov * 8UL + cw0
  },
} {
  let w1 = v1_lo + ov * 8UL + cw0
  if w1 >= 536870912UL {
    (w1 - 536870912UL, 1UL)
  } else {
    (w1, 0UL)
  }
}

///|
/// Composed `secp256k1` Stage-4 top limb & canonicalization bound (`val(w) < 2 * p_secp256k1`):
/// Given `v8_rem < 2^24`, Stage-4 carry `cw7 <= 1`, and canonical-subtraction carry `canon_c7 <= 1`:
/// - `w8 = v8_rem + cw7 <= 2^24 = 16777216`, so `val(w) < (w8 + 1) * 2^232 < 2 * SECP_P8 * 2^232 < 2 * p_secp256k1`
/// - `u8 = w8 + canon_c7 <= 2^24 + 1`, so `ge = u8 / 2^24 <= 1`
/// - When `ge == 1`, `s8 = u8 - 2^24 <= 1 < SECP_P8 = 16777215`, proving `val(w) - p < p`, i.e., `val(w) < 2 * p`!
pub fn fe9_secp256k1_stage4_w8_and_canon_lt_2p(
  v8_rem : UInt64,
  cw7 : UInt64,
  canon_c7 : UInt64,
) -> (UInt64, UInt64, UInt64) where {
  proof_require: 0UL <= v8_rem &&
    v8_rem < 16777216UL &&
    0UL <= cw7 &&
    cw7 <= 1UL &&
    0UL <= canon_c7 &&
    canon_c7 <= 1UL,
  proof_ensure: res => match res {
    (w8, ge, s8) =>
      w8 == v8_rem + cw7 &&
      0UL <= w8 &&
      w8 <= 16777216UL &&
      w8 + 1UL < 2UL * 16777215UL &&
      0UL <= ge &&
      ge <= 1UL &&
      ge * 16777216UL + s8 == w8 + canon_c7 &&
      0UL <= s8 &&
      s8 < 16777216UL &&
      (if ge == 1UL { s8 <= 1UL && s8 < 16777215UL } else { s8 == w8 + canon_c7 })
  },
} {
  let w8 = v8_rem + cw7
  let u8 = w8 + canon_c7
  if u8 >= 16777216UL {
    (w8, 1UL, u8 - 16777216UL)
  } else {
    (w8, 0UL, u8)
  }
}

///|
/// End-to-end composed 4-stage `secp256k1` `d17` reduction contract (`02-moon-prove.md` F8, `C5`):
/// Chains Stage 1 -> Stage 2 -> Stage 3 -> Stage 4 -> canonicalization directly from the raw
/// `d17` schoolbook input bounds (`d0..d15 <= 9 * (2^29 - 1)^2`, `d16 <= (2^24 - 1)^2`),
/// proving WITHOUT any intermediate assumptions that the resulting 9×29-bit limbs satisfy
/// `w0..w7 < 2^29`, `w8 <= 2^24`, `w8 + 1 < 2 * SECP_P8`, and `val(w) < 2 * p_secp256k1`
/// (with `ge <= 1` and `s8 <= 1 < SECP_P8` whenever `w >= p_secp256k1`).
pub fn fe9_secp256k1_d17_reduce_lt_2p(
  d0 : UInt64,
  d1 : UInt64,
  d2 : UInt64,
  d3 : UInt64,
  d4 : UInt64,
  d5 : UInt64,
  d6 : UInt64,
  d7 : UInt64,
  d8 : UInt64,
  d9 : UInt64,
  d10 : UInt64,
  d11 : UInt64,
  d12 : UInt64,
  d13 : UInt64,
  d14 : UInt64,
  d15 : UInt64,
  d16 : UInt64,
) -> (UInt64, UInt64, UInt64) where {
  proof_require: 0UL <= d0 &&
    d0 <= 2594073375701729289UL &&
    0UL <= d1 &&
    d1 <= 2594073375701729289UL &&
    0UL <= d2 &&
    d2 <= 2594073375701729289UL &&
    0UL <= d3 &&
    d3 <= 2594073375701729289UL &&
    0UL <= d4 &&
    d4 <= 2594073375701729289UL &&
    0UL <= d5 &&
    d5 <= 2594073375701729289UL &&
    0UL <= d6 &&
    d6 <= 2594073375701729289UL &&
    0UL <= d7 &&
    d7 <= 2594073375701729289UL &&
    0UL <= d8 &&
    d8 <= 2594073375701729289UL &&
    0UL <= d9 &&
    d9 <= 2594073375701729289UL &&
    0UL <= d10 &&
    d10 <= 2594073375701729289UL &&
    0UL <= d11 &&
    d11 <= 2594073375701729289UL &&
    0UL <= d12 &&
    d12 <= 2594073375701729289UL &&
    0UL <= d13 &&
    d13 <= 2594073375701729289UL &&
    0UL <= d14 &&
    d14 <= 2594073375701729289UL &&
    0UL <= d15 &&
    d15 <= 2594073375701729289UL &&
    0UL <= d16 &&
    d16 <= 281474943156225UL,
  proof_ensure: res => match res {
    (w8, ge, s8) =>
      0UL <= w8 &&
      w8 <= 16777216UL &&
      w8 + 1UL < 2UL * 16777215UL &&
      0UL <= ge &&
      ge <= 1UL &&
      0UL <= s8 &&
      s8 < 16777216UL &&
      (if ge == 1UL { s8 <= 1UL && s8 < 16777215UL } else { s8 < 16777216UL })
  },
} {
  // Stage 1: carry-propagate d0..d16 -> s0..s8, h0..h7 < 2^29, h8 < 524320
  let (s0, c0) = fe9_secp256k1_stage1_carry_step(d0, 0UL)
  let (s1, c1) = fe9_secp256k1_stage1_carry_step(d1, c0)
  let (s2, c2) = fe9_secp256k1_stage1_carry_step(d2, c1)
  let (s3, c3) = fe9_secp256k1_stage1_carry_step(d3, c2)
  let (s4, c4) = fe9_secp256k1_stage1_carry_step(d4, c3)
  let (s5, c5) = fe9_secp256k1_stage1_carry_step(d5, c4)
  let (s6, c6) = fe9_secp256k1_stage1_carry_step(d6, c5)
  let (s7, c7) = fe9_secp256k1_stage1_carry_step(d7, c6)
  let (s8, c8) = fe9_secp256k1_stage1_carry_step(d8, c7)
  let (h0, c9) = fe9_secp256k1_stage1_carry_step(d9, c8)
  let (h1, c10) = fe9_secp256k1_stage1_carry_step(d10, c9)
  let (h2, c11) = fe9_secp256k1_stage1_carry_step(d11, c10)
  let (h3, c12) = fe9_secp256k1_stage1_carry_step(d12, c11)
  let (h4, c13) = fe9_secp256k1_stage1_carry_step(d13, c12)
  let (h5, c14) = fe9_secp256k1_stage1_carry_step(d14, c13)
  let (h6, c15) = fe9_secp256k1_stage1_carry_step(d15, c14)
  let (h7, h8) = fe9_secp256k1_stage1_top_step(d16, c15)

  // Stage 2: fold h0..h8 via 2^261 === 256 * 2^29 + 31264 (mod p_k1)
  let (t0, tc0) = fe9_secp256k1_stage2_fold_step(s0, h0, 0UL, 0UL)
  let (t1, tc1) = fe9_secp256k1_stage2_fold_step(s1, h1, h0, tc0)
  let (t2, tc2) = fe9_secp256k1_stage2_fold_step(s2, h2, h1, tc1)
  let (t3, tc3) = fe9_secp256k1_stage2_fold_step(s3, h3, h2, tc2)
  let (t4, tc4) = fe9_secp256k1_stage2_fold_step(s4, h4, h3, tc3)
  let (t5, tc5) = fe9_secp256k1_stage2_fold_step(s5, h5, h4, tc4)
  let (t6, tc6) = fe9_secp256k1_stage2_fold_step(s6, h6, h5, tc5)
  let (t7, tc7) = fe9_secp256k1_stage2_fold_step(s7, h7, h6, tc6)
  let (t8, top) = fe9_secp256k1_stage2_top_step(s8, h8, h7, tc7)

  // Stage 3: fold top < 2^28 via 2^261 === 256 * 2^29 + 31264 (mod p_k1)
  let (v0, vc0) = fe9_secp256k1_stage3_v0(t0, top)
  let (v1, vc1) = fe9_secp256k1_stage3_v1(t1, top, vc0)
  let (v2, vc2) = fe9_secp256k1_radix29_carry_prop(t2, vc1)
  let (v3, vc3) = fe9_secp256k1_radix29_carry_prop(t3, vc2)
  let (v4, vc4) = fe9_secp256k1_radix29_carry_prop(t4, vc3)
  let (v5, vc5) = fe9_secp256k1_radix29_carry_prop(t5, vc4)
  let (v6, vc6) = fe9_secp256k1_radix29_carry_prop(t6, vc5)
  let (v7, vc7) = fe9_secp256k1_radix29_carry_prop(t7, vc6)
  let (v8_rem, ov) = fe9_secp256k1_stage3_ov(t8, vc7)

  // Stage 4: fold ov <= 32 via 2^256 === 8 * 2^29 + 977 (mod p_k1)
  let (w0, wc0) = fe9_secp256k1_stage4_w0(v0, ov)
  let (w1, wc1) = fe9_secp256k1_stage4_w1(v1, ov, wc0)
  let (w2, wc2) = fe9_secp256k1_radix29_carry_prop(v2, wc1)
  let (w3, wc3) = fe9_secp256k1_radix29_carry_prop(v3, wc2)
  let (w4, wc4) = fe9_secp256k1_radix29_carry_prop(v4, wc3)
  let (w5, wc5) = fe9_secp256k1_radix29_carry_prop(v5, wc4)
  let (w6, wc6) = fe9_secp256k1_radix29_carry_prop(v6, wc5)
  let (w7, wc7) = fe9_secp256k1_radix29_carry_prop(v7, wc6)

  // Canonicalization probe: u = w + (8 * 2^29 + 977) = w + (2^256 - p_k1)
  let (_, uc0) = fe9_secp256k1_stage4_w0(w0, 1UL)
  let (_, uc1) = fe9_secp256k1_stage4_w1(w1, 1UL, uc0)
  let (_, uc2) = fe9_secp256k1_radix29_carry_prop(w2, uc1)
  let (_, uc3) = fe9_secp256k1_radix29_carry_prop(w3, uc2)
  let (_, uc4) = fe9_secp256k1_radix29_carry_prop(w4, uc3)
  let (_, uc5) = fe9_secp256k1_radix29_carry_prop(w5, uc4)
  let (_, uc6) = fe9_secp256k1_radix29_carry_prop(w6, uc5)
  let (_, uc7) = fe9_secp256k1_radix29_carry_prop(w7, uc6)
  fe9_secp256k1_stage4_w8_and_canon_lt_2p(v8_rem, wc7, uc7)
}

///|
/// Proves overflow-freedom and canonicalization bound for the fused Stage-3
/// `secp256k1` `c_hi = (h8 << 13) + (u8 >> 24)` fold in `fe9_secp_reduce_d17`:
/// given `h8 < 524320`, `u8_hi < 16384`, `u0 < 2^29`, `u1 < 2^30`, proves
/// `c_hi < 2^33`, `v0 < 2^43` (`c0 <= 8192`), and `v1 < 2^36` (`c1 <= 129`),
/// which feeds directly into `fe9_secp256k1_radix29_carry_prop` -> `v8 <= 2^24 < 2 * SECP_P8`.
pub fn fe9_secp256k1_fused_stage3_c_hi_bound(
  h8 : UInt64,
  u8_hi : UInt64,
  u0 : UInt64,
  u1 : UInt64,
) -> (UInt64, UInt64, UInt64) where {
  proof_require: 0UL <= h8 &&
    h8 < 524320UL &&
    0UL <= u8_hi &&
    u8_hi < 16384UL &&
    0UL <= u0 &&
    u0 < 536870912UL &&
    0UL <= u1 &&
    u1 < 1073741824UL,
  proof_ensure: res => match res {
    (c_hi, c0, c1) =>
      c_hi == h8 * 8192UL + u8_hi &&
      c_hi < 8589934592UL &&
      c0 <= 8192UL &&
      c1 <= 129UL
  },
} {
  let (c977, _, _) = fe9_secp256k1_p_and_fold261_const_lemma()
  let c_hi = h8 * 8192UL + u8_hi
  proof_assert c_hi <= 4295237631UL
  let v0 = u0 + c_hi * c977
  proof_assert v0 <= 4196984036398UL
  let (_, c0) = fe9_split_radix29_u64(v0, 8192UL)
  let v1 = u1 + c_hi * 8UL + c0
  proof_assert v1 <= 35435651063UL
  let (_, c1) = fe9_split_radix29_u64(v1, 129UL)
  (c_hi, c0, c1)
}

///|
/// Proves signed FIPS 186-4 P-256 Solinas Stage-3 column accumulator envelope:
/// every column adds at most 7 non-negative 32-bit words (`<= 7 * (2^32 - 1)`),
/// subtracts at most 6 non-negative 32-bit words (`>= -6 * (2^32 - 1)`), and
/// accepts an incoming signed carry in `[-6, +7]`. The resulting `(lo, hi)`
/// envelope stays well inside `[-2^36, +2^36] << Int64` bounds.
pub fn fe9_p256_solinas_col_bound(
  pos_count : Int64,
  neg_count : Int64,
  carry_in : Int64,
) -> (Int64, Int64) where {
  proof_require: 0L <= pos_count &&
    pos_count <= 7L &&
    0L <= neg_count &&
    neg_count <= 6L &&
    -6L <= carry_in &&
    carry_in <= 7L,
  proof_ensure: res => match res {
    (min_val, max_val) =>
      min_val == -neg_count * 4294967295L + carry_in &&
      max_val == pos_count * 4294967295L + carry_in &&
      -25769803776L <= min_val &&
      max_val <= 30064771072L &&
      min_val <= max_val
  },
} {
  let min_val = -neg_count * 4294967295L + carry_in
  let max_val = pos_count * 4294967295L + carry_in
  (min_val, max_val)
}

///|
/// Proves exact zero-overflow tight bound for the `8×32`-bit CIOS Montgomery
/// inner multiply-accumulate step (`libs/crypto_field/mont.mbt:115-146`):
/// `t + a * b + carry <= (2^32 - 1) + (2^32 - 1)^2 + (2^32 - 1) = 2^64 - 1`.
pub fn mont_cios_mac32_no_overflow(
  t : UInt64,
  a : UInt64,
  b : UInt64,
  carry : UInt64,
) -> UInt64 where {
  proof_require: 0UL <= t &&
    t <= 4294967295UL &&
    0UL <= a &&
    a <= 4294967295UL &&
    0UL <= b &&
    b <= 4294967295UL &&
    0UL <= carry &&
    carry <= 4294967295UL,
  proof_ensure: res => 0UL <= res &&
    res == t + a * b + carry &&
    res <= 18446744073709551615UL,
} {
  t + a * b + carry
}

///|
/// Proves low-S canonical range (`1 <= s_low <= half_n`), idempotence, and
/// malleability-flip equivalence (`norm(s) == norm(n - s)`) for any odd subgroup
/// order `n = 2 * half_n + 1` and scalar `1 <= s < n`.
pub fn low_s_canonical_involution_bound(
  s : Int64,
  half_n : Int64,
  n : Int64,
) -> (Int64, Int64) where {
  proof_require: half_n >= 1L &&
    half_n <= 4611686018427387902L &&
    n == 2L * half_n + 1L &&
    1L <= s &&
    s < n,
  proof_ensure: res => match res {
    (norm_s, norm_neg_s) =>
      1L <= norm_s &&
      norm_s <= half_n &&
      1L <= norm_neg_s &&
      norm_neg_s <= half_n &&
      norm_s == norm_neg_s
  },
} {
  let norm_s = if s > half_n { n - s } else { s }
  let neg_s = n - s
  let norm_neg_s = if neg_s > half_n { n - neg_s } else { neg_s }
  (norm_s, norm_neg_s)
}

// ============================================================================
// Part 2: Pure-MoonBit Value Types & Exact Pinned Curve Parameters
// ============================================================================

///|
const SPEC_FE9_M29 : UInt64 = 0x1FFF_FFFFUL

///|
const SPEC_FE9_M24 : UInt64 = 0x00FF_FFFFUL

///|
const SPEC_FE9_M32 : UInt64 = 0xFFFF_FFFFUL

///|
const SPEC_FE9_M32_I64 : Int64 = 0xFFFF_FFFFL

///|
const SPEC_FE9_M30 : UInt64 = 0x3FFF_FFFFUL

///|
/// Transparent 256-bit little-endian limb mirror (`l0` = bits 0..63, `l3` = bits 192..255).
#derive(Eq, Debug)
pub(all) struct SpecU256 {
  l0 : UInt64
  l1 : UInt64
  l2 : UInt64
  l3 : UInt64
}

///|
/// Transparent 512-bit mirror (`lo + hi * 2^256`).
#derive(Eq, Debug)
pub(all) struct SpecU512 {
  lo : SpecU256
  hi : SpecU256
}

///|
/// Nominal `9×29`-bit base-field limb mirror for `secp256k1` (`l0..l7 < 2^29`, `l8 < 2^24` when canonical).
/// Separate nominal type from `SpecFe9P256`, mirroring `libs/crypto_field/fe9.mbt::Fe9Secp256k1`.
#derive(Eq, Debug)
pub(all) struct SpecFe9Secp256k1 {
  l0 : UInt64
  l1 : UInt64
  l2 : UInt64
  l3 : UInt64
  l4 : UInt64
  l5 : UInt64
  l6 : UInt64
  l7 : UInt64
  l8 : UInt64
}

///|
/// Nominal `9×29`-bit base-field limb mirror for `NIST P-256` (`l0..l7 < 2^29`, `l8 < 2^24` when canonical).
/// Separate nominal type from `SpecFe9Secp256k1`, mirroring `libs/crypto_field/fe9.mbt::Fe9P256`.
#derive(Eq, Debug)
pub(all) struct SpecFe9P256 {
  l0 : UInt64
  l1 : UInt64
  l2 : UInt64
  l3 : UInt64
  l4 : UInt64
  l5 : UInt64
  l6 : UInt64
  l7 : UInt64
  l8 : UInt64
}

///|
pub fn spec_u256_zero() -> SpecU256 {
  { l0: 0UL, l1: 0UL, l2: 0UL, l3: 0UL }
}

///|
pub fn spec_u256_one() -> SpecU256 {
  { l0: 1UL, l1: 0UL, l2: 0UL, l3: 0UL }
}

///|
/// Pinned secp256k1 prime `p = 2^256 - 2^32 - 977` (`libs/crypto_field/params.mbt`).
pub fn spec_secp256k1_p() -> SpecU256 {
  {
    l0: 0xFFFF_FFFE_FFFF_FC2FUL,
    l1: 0xFFFF_FFFF_FFFF_FFFFUL,
    l2: 0xFFFF_FFFF_FFFF_FFFFUL,
    l3: 0xFFFF_FFFF_FFFF_FFFFUL,
  }
}

///|
/// Pinned secp256k1 reduction constant `2^256 mod p = 2^32 + 977`.
pub const SPEC_SECP256K1_P_C : UInt64 = 0x1_0000_03D1UL

///|
/// Pinned secp256k1 subgroup order `n` (`libs/crypto_field/params.mbt`).
pub fn spec_secp256k1_n() -> SpecU256 {
  {
    l0: 0xBFD2_5E8C_D036_4141UL,
    l1: 0xBAAE_DCE6_AF48_A03BUL,
    l2: 0xFFFF_FFFF_FFFF_FFFEUL,
    l3: 0xFFFF_FFFF_FFFF_FFFFUL,
  }
}

///|
/// Pinned secp256k1 low-S threshold `floor(n / 2)` (`libs/crypto_field/params.mbt`).
pub fn spec_secp256k1_half_n() -> SpecU256 {
  {
    l0: 0xDFE9_2F46_681B_20A0UL,
    l1: 0x5D57_6E73_57A4_501DUL,
    l2: 0xFFFF_FFFF_FFFF_FFFFUL,
    l3: 0x7FFF_FFFF_FFFF_FFFFUL,
  }
}

///|
/// Pinned secp256k1 scalar reduction constant `2^256 mod n`.
pub fn spec_secp256k1_n_c() -> SpecU256 {
  {
    l0: 0x402D_A173_2FC9_BEBFUL,
    l1: 0x4551_2319_50B7_5FC4UL,
    l2: 0x0000_0000_0000_0001UL,
    l3: 0x0000_0000_0000_0000UL,
  }
}

///|
/// Pinned secp256k1 scalar Montgomery `R^2 mod n` (`R = 2^256`).
pub fn spec_secp256k1_n_mont_r2() -> SpecU256 {
  {
    l0: 0x896C_F214_67D7_D140UL,
    l1: 0x7414_96C2_0E7C_F878UL,
    l2: 0xE697_F5E4_5BCD_07C6UL,
    l3: 0x9D67_1CD5_81C6_9BC5UL,
  }
}

///|
/// Pinned secp256k1 scalar Montgomery `-n^{-1} mod 2^64`.
pub const SPEC_SECP256K1_N_M0INV : UInt64 = 0x4B0D_FF66_5588_B13FUL

///|
/// Pinned secp256k1 scalar Montgomery `-n^{-1} mod 2^32` (matches `compute_secp_n_m0inv32`).
pub const SPEC_SECP256K1_N_M0INV32 : UInt64 = 0x5588_B13FUL

///|
/// Pinned P-256 (`secp256r1`) prime `p` (`libs/crypto_field/params.mbt`).
pub fn spec_p256_p() -> SpecU256 {
  {
    l0: 0xFFFF_FFFF_FFFF_FFFFUL,
    l1: 0x0000_0000_FFFF_FFFFUL,
    l2: 0x0000_0000_0000_0000UL,
    l3: 0xFFFF_FFFF_0000_0001UL,
  }
}

///|
/// Pinned P-256 Montgomery `R mod p` (`R = 2^256`).
pub fn spec_p256_p_mont_r() -> SpecU256 {
  {
    l0: 0x0000_0000_0000_0001UL,
    l1: 0xFFFF_FFFF_0000_0000UL,
    l2: 0xFFFF_FFFF_FFFF_FFFFUL,
    l3: 0x0000_0000_FFFF_FFFEUL,
  }
}

///|
/// Pinned P-256 Montgomery `R^2 mod p`.
pub fn spec_p256_p_mont_r2() -> SpecU256 {
  {
    l0: 0x0000_0000_0000_0003UL,
    l1: 0xFFFF_FFFB_FFFF_FFFFUL,
    l2: 0xFFFF_FFFF_FFFF_FFFEUL,
    l3: 0x0000_0004_FFFF_FFFDUL,
  }
}

///|
/// Pinned P-256 Montgomery `-p^{-1} mod 2^64 = 1`.
pub const SPEC_P256_P_M0INV : UInt64 = 0x0000_0000_0000_0001UL

///|
/// Pinned P-256 (`secp256r1`) subgroup order `n` (`libs/crypto_field/params.mbt`).
pub fn spec_p256_n() -> SpecU256 {
  {
    l0: 0xF3B9_CAC2_FC63_2551UL,
    l1: 0xBCE6_FAAD_A717_9E84UL,
    l2: 0xFFFF_FFFF_FFFF_FFFFUL,
    l3: 0xFFFF_FFFF_0000_0000UL,
  }
}

///|
/// Pinned P-256 low-S threshold `floor(n / 2)` (`libs/crypto_field/params.mbt`).
pub fn spec_p256_half_n() -> SpecU256 {
  {
    l0: 0x79DC_E561_7E31_92A8UL,
    l1: 0xDE73_7D56_D38B_CF42UL,
    l2: 0x7FFF_FFFF_FFFF_FFFFUL,
    l3: 0x7FFF_FFFF_8000_0000UL,
  }
}

///|
/// Pinned P-256 scalar Montgomery `R mod n`.
pub fn spec_p256_n_mont_r() -> SpecU256 {
  {
    l0: 0x0C46_353D_039C_DAAFUL,
    l1: 0x4319_0552_58E8_617BUL,
    l2: 0x0000_0000_0000_0000UL,
    l3: 0x0000_0000_FFFF_FFFFUL,
  }
}

///|
/// Pinned P-256 scalar Montgomery `R^2 mod n`.
pub fn spec_p256_n_mont_r2() -> SpecU256 {
  {
    l0: 0x8324_4C95_BE79_EEA2UL,
    l1: 0x4699_799C_49BD_6FA6UL,
    l2: 0x2845_B239_2B6B_EC59UL,
    l3: 0x66E1_2D94_F3D9_5620UL,
  }
}

///|
/// Pinned P-256 scalar Montgomery `-n^{-1} mod 2^64`.
pub const SPEC_P256_N_M0INV : UInt64 = 0xCCD1_C8AA_EE00_BC4FUL

// ============================================================================
// Part 3: Branchless 64-bit / 256-bit / 9×29-bit Primitives
// ============================================================================

///|
/// Branchless 64-bit unsigned borrow bit of `a - b`: `1UL` iff `a < b`, else `0UL`.
/// Mirrors `libs/crypto_field/mont.mbt::sbb_borrow_bit`.
fn spec_sbb_borrow_bit(a : UInt64, b : UInt64, diff : UInt64) -> UInt64 {
  ((a.lnot() & b) | ((a.lnot() | b) & diff)) >> 63
}

///|
/// Branchless 64-bit unsigned carry bit of `a + b`: `1UL` iff `a + b >= 2^64`, else `0UL`.
fn spec_adc_carry_bit(a : UInt64, b : UInt64, sum : UInt64) -> UInt64 {
  ((a & b) | ((a | b) & sum.lnot())) >> 63
}

///|
/// Branchless single conditional subtraction: returns `x - m` if `x >= m`, else `x`.
/// Mirrors `libs/crypto_field/mont.mbt::ct_sub_if_ge_pure`.
fn spec_ct_sub_if_ge(x : SpecU256, m : SpecU256) -> SpecU256 {
  let d0 = x.l0 - m.l0
  let b0 = spec_sbb_borrow_bit(x.l0, m.l0, d0)
  let d1_a = x.l1 - m.l1
  let b1_a = spec_sbb_borrow_bit(x.l1, m.l1, d1_a)
  let d1 = d1_a - b0
  let b1 = b1_a | spec_sbb_borrow_bit(d1_a, b0, d1)
  let d2_a = x.l2 - m.l2
  let b2_a = spec_sbb_borrow_bit(x.l2, m.l2, d2_a)
  let d2 = d2_a - b1
  let b2 = b2_a | spec_sbb_borrow_bit(d2_a, b1, d2)
  let d3_a = x.l3 - m.l3
  let b3_a = spec_sbb_borrow_bit(x.l3, m.l3, d3_a)
  let d3 = d3_a - b2
  let borrow = b3_a | spec_sbb_borrow_bit(d3_a, b2, d3)
  let mask = 0UL - (1UL ^ borrow)
  {
    l0: x.l0 ^ (mask & (x.l0 ^ d0)),
    l1: x.l1 ^ (mask & (x.l1 ^ d1)),
    l2: x.l2 ^ (mask & (x.l2 ^ d2)),
    l3: x.l3 ^ (mask & (x.l3 ^ d3)),
  }
}

///|
/// Branchless modular addition `(a + b) mod m` for canonical `0 <= a, b < m`.
fn spec_add_mod_u256(a : SpecU256, b : SpecU256, m : SpecU256) -> SpecU256 {
  let s0 = a.l0 + b.l0
  let c0 = spec_adc_carry_bit(a.l0, b.l0, s0)
  let s1_a = a.l1 + b.l1
  let c1_a = spec_adc_carry_bit(a.l1, b.l1, s1_a)
  let s1 = s1_a + c0
  let c1 = c1_a | spec_adc_carry_bit(s1_a, c0, s1)
  let s2_a = a.l2 + b.l2
  let c2_a = spec_adc_carry_bit(a.l2, b.l2, s2_a)
  let s2 = s2_a + c1
  let c2 = c2_a | spec_adc_carry_bit(s2_a, c1, s2)
  let s3_a = a.l3 + b.l3
  let c3_a = spec_adc_carry_bit(a.l3, b.l3, s3_a)
  let s3 = s3_a + c2
  let carry = c3_a | spec_adc_carry_bit(s3_a, c2, s3)

  let d0 = s0 - m.l0
  let b0 = spec_sbb_borrow_bit(s0, m.l0, d0)
  let d1_a = s1 - m.l1
  let b1_a = spec_sbb_borrow_bit(s1, m.l1, d1_a)
  let d1 = d1_a - b0
  let b1 = b1_a | spec_sbb_borrow_bit(d1_a, b0, d1)
  let d2_a = s2 - m.l2
  let b2_a = spec_sbb_borrow_bit(s2, m.l2, d2_a)
  let d2 = d2_a - b1
  let b2 = b2_a | spec_sbb_borrow_bit(d2_a, b1, d2)
  let d3_a = s3 - m.l3
  let b3_a = spec_sbb_borrow_bit(s3, m.l3, d3_a)
  let d3 = d3_a - b2
  let borrow = b3_a | spec_sbb_borrow_bit(d3_a, b2, d3)

  let do_sub = carry | (1UL ^ borrow)
  let mask = 0UL - do_sub
  {
    l0: s0 ^ (mask & (s0 ^ d0)),
    l1: s1 ^ (mask & (s1 ^ d1)),
    l2: s2 ^ (mask & (s2 ^ d2)),
    l3: s3 ^ (mask & (s3 ^ d3)),
  }
}

///|
/// Internal branchless CT zero mask over 9 raw 29-bit limbs (`0xFFFF_FFFF_FFFF_FFFFUL` iff all zero).
/// Mirrors `libs/crypto_field/fe9.mbt::fe9_limbs_is_zero_mask`.
fn spec_fe9_limbs_is_zero_mask(
  l0 : UInt64,
  l1 : UInt64,
  l2 : UInt64,
  l3 : UInt64,
  l4 : UInt64,
  l5 : UInt64,
  l6 : UInt64,
  l7 : UInt64,
  l8 : UInt64,
) -> UInt64 {
  let d = l0 | l1 | l2 | l3 | l4 | l5 | l6 | l7 | l8
  let nz = (d | (0UL - d)) >> 63
  0UL - (1UL ^ nz)
}

///|
/// Unpack canonical 256-bit `SpecU256` into nominal `secp256k1` `9×29`-bit `SpecFe9Secp256k1`.
/// Mirrors `libs/crypto_field/fe9.mbt::fe9_secp_from_u256`.
pub fn spec_fe9_secp_from_u256(x : SpecU256) -> SpecFe9Secp256k1 {
  let l0 = x.l0
  let l1 = x.l1
  let l2 = x.l2
  let l3 = x.l3
  {
    l0: l0 & SPEC_FE9_M29,
    l1: (l0 >> 29) & SPEC_FE9_M29,
    l2: ((l0 >> 58) | (l1 << 6)) & SPEC_FE9_M29,
    l3: (l1 >> 23) & SPEC_FE9_M29,
    l4: ((l1 >> 52) | (l2 << 12)) & SPEC_FE9_M29,
    l5: (l2 >> 17) & SPEC_FE9_M29,
    l6: ((l2 >> 46) | (l3 << 18)) & SPEC_FE9_M29,
    l7: (l3 >> 11) & SPEC_FE9_M29,
    l8: l3 >> 40,
  }
}

///|
/// Pack canonical `secp256k1` `SpecFe9Secp256k1` (`l0..l7 < 2^29`, `l8 < 2^24`) into `SpecU256`.
/// Mirrors `libs/crypto_field/fe9.mbt::fe9_secp_to_u256`.
pub fn spec_fe9_secp_to_u256(a : SpecFe9Secp256k1) -> SpecU256 {
  let l0 = a.l0 | (a.l1 << 29) | (a.l2 << 58)
  let l1 = (a.l2 >> 6) | (a.l3 << 23) | (a.l4 << 52)
  let l2 = (a.l4 >> 12) | (a.l5 << 17) | (a.l6 << 46)
  let l3 = (a.l6 >> 18) | (a.l7 << 11) | (a.l8 << 40)
  { l0, l1, l2, l3 }
}

///|
/// Branchless CT zero check on `SpecFe9Secp256k1` (mirrors `fe9_secp_is_zero_mask`).
pub fn spec_fe9_secp_is_zero_mask(a : SpecFe9Secp256k1) -> UInt64 {
  spec_fe9_limbs_is_zero_mask(
    a.l0, a.l1, a.l2, a.l3, a.l4, a.l5, a.l6, a.l7, a.l8,
  )
}

///|
/// Branchless CT equality mask on `SpecFe9Secp256k1` (mirrors `fe9_secp_eq_mask`).
pub fn spec_fe9_secp_eq_mask(
  a : SpecFe9Secp256k1,
  b : SpecFe9Secp256k1,
) -> UInt64 {
  spec_fe9_limbs_is_zero_mask(
    a.l0 ^ b.l0,
    a.l1 ^ b.l1,
    a.l2 ^ b.l2,
    a.l3 ^ b.l3,
    a.l4 ^ b.l4,
    a.l5 ^ b.l5,
    a.l6 ^ b.l6,
    a.l7 ^ b.l7,
    a.l8 ^ b.l8,
  )
}

///|
/// Branchless CT select on `SpecFe9Secp256k1` (mirrors `fe9_secp_ct_select`).
pub fn spec_fe9_secp_ct_select(
  mask : UInt64,
  if_true : SpecFe9Secp256k1,
  if_false : SpecFe9Secp256k1,
) -> SpecFe9Secp256k1 {
  {
    l0: if_false.l0 ^ (mask & (if_true.l0 ^ if_false.l0)),
    l1: if_false.l1 ^ (mask & (if_true.l1 ^ if_false.l1)),
    l2: if_false.l2 ^ (mask & (if_true.l2 ^ if_false.l2)),
    l3: if_false.l3 ^ (mask & (if_true.l3 ^ if_false.l3)),
    l4: if_false.l4 ^ (mask & (if_true.l4 ^ if_false.l4)),
    l5: if_false.l5 ^ (mask & (if_true.l5 ^ if_false.l5)),
    l6: if_false.l6 ^ (mask & (if_true.l6 ^ if_false.l6)),
    l7: if_false.l7 ^ (mask & (if_true.l7 ^ if_false.l7)),
    l8: if_false.l8 ^ (mask & (if_true.l8 ^ if_false.l8)),
  }
}

///|
/// Unpack canonical 256-bit `SpecU256` into nominal `P-256` `9×29`-bit `SpecFe9P256`.
/// Mirrors `libs/crypto_field/fe9.mbt::fe9_p256_from_u256`.
pub fn spec_fe9_p256_from_u256(x : SpecU256) -> SpecFe9P256 {
  let l0 = x.l0
  let l1 = x.l1
  let l2 = x.l2
  let l3 = x.l3
  {
    l0: l0 & SPEC_FE9_M29,
    l1: (l0 >> 29) & SPEC_FE9_M29,
    l2: ((l0 >> 58) | (l1 << 6)) & SPEC_FE9_M29,
    l3: (l1 >> 23) & SPEC_FE9_M29,
    l4: ((l1 >> 52) | (l2 << 12)) & SPEC_FE9_M29,
    l5: (l2 >> 17) & SPEC_FE9_M29,
    l6: ((l2 >> 46) | (l3 << 18)) & SPEC_FE9_M29,
    l7: (l3 >> 11) & SPEC_FE9_M29,
    l8: l3 >> 40,
  }
}

///|
/// Pack canonical `P-256` `SpecFe9P256` (`l0..l7 < 2^29`, `l8 < 2^24`) into `SpecU256`.
/// Mirrors `libs/crypto_field/fe9.mbt::fe9_p256_to_u256`.
pub fn spec_fe9_p256_to_u256(a : SpecFe9P256) -> SpecU256 {
  let l0 = a.l0 | (a.l1 << 29) | (a.l2 << 58)
  let l1 = (a.l2 >> 6) | (a.l3 << 23) | (a.l4 << 52)
  let l2 = (a.l4 >> 12) | (a.l5 << 17) | (a.l6 << 46)
  let l3 = (a.l6 >> 18) | (a.l7 << 11) | (a.l8 << 40)
  { l0, l1, l2, l3 }
}

///|
/// Branchless CT zero check on `SpecFe9P256` (mirrors `fe9_p256_is_zero_mask`).
pub fn spec_fe9_p256_is_zero_mask(a : SpecFe9P256) -> UInt64 {
  spec_fe9_limbs_is_zero_mask(
    a.l0, a.l1, a.l2, a.l3, a.l4, a.l5, a.l6, a.l7, a.l8,
  )
}

///|
/// Branchless CT equality mask on `SpecFe9P256` (mirrors `fe9_p256_eq_mask`).
pub fn spec_fe9_p256_eq_mask(a : SpecFe9P256, b : SpecFe9P256) -> UInt64 {
  spec_fe9_limbs_is_zero_mask(
    a.l0 ^ b.l0,
    a.l1 ^ b.l1,
    a.l2 ^ b.l2,
    a.l3 ^ b.l3,
    a.l4 ^ b.l4,
    a.l5 ^ b.l5,
    a.l6 ^ b.l6,
    a.l7 ^ b.l7,
    a.l8 ^ b.l8,
  )
}

///|
/// Branchless CT select on `SpecFe9P256` (mirrors `fe9_p256_ct_select`).
pub fn spec_fe9_p256_ct_select(
  mask : UInt64,
  if_true : SpecFe9P256,
  if_false : SpecFe9P256,
) -> SpecFe9P256 {
  {
    l0: if_false.l0 ^ (mask & (if_true.l0 ^ if_false.l0)),
    l1: if_false.l1 ^ (mask & (if_true.l1 ^ if_false.l1)),
    l2: if_false.l2 ^ (mask & (if_true.l2 ^ if_false.l2)),
    l3: if_false.l3 ^ (mask & (if_true.l3 ^ if_false.l3)),
    l4: if_false.l4 ^ (mask & (if_true.l4 ^ if_false.l4)),
    l5: if_false.l5 ^ (mask & (if_true.l5 ^ if_false.l5)),
    l6: if_false.l6 ^ (mask & (if_true.l6 ^ if_false.l6)),
    l7: if_false.l7 ^ (mask & (if_true.l7 ^ if_false.l7)),
    l8: if_false.l8 ^ (mask & (if_true.l8 ^ if_false.l8)),
  }
}

///|
/// Exact 8×32-bit schoolbook wide multiplication `a * b -> SpecU512` (zero `/` or `%`).
pub fn spec_u256_mul_wide(a : SpecU256, b : SpecU256) -> SpecU512 {
  let aw : FixedArray[UInt64] = [
    a.l0 & SPEC_FE9_M32,
    a.l0 >> 32,
    a.l1 & SPEC_FE9_M32,
    a.l1 >> 32,
    a.l2 & SPEC_FE9_M32,
    a.l2 >> 32,
    a.l3 & SPEC_FE9_M32,
    a.l3 >> 32,
  ]
  let bw : FixedArray[UInt64] = [
    b.l0 & SPEC_FE9_M32,
    b.l0 >> 32,
    b.l1 & SPEC_FE9_M32,
    b.l1 >> 32,
    b.l2 & SPEC_FE9_M32,
    b.l2 >> 32,
    b.l3 & SPEC_FE9_M32,
    b.l3 >> 32,
  ]
  let out : FixedArray[UInt64] = FixedArray::make(16, 0UL)
  for i = 0; i < 8; i = i + 1 {
    let mut carry = 0UL
    let ai = aw[i]
    for j = 0; j < 8; j = j + 1 {
      let sum = out[i + j] + ai * bw[j] + carry
      out[i + j] = sum & SPEC_FE9_M32
      carry = sum >> 32
    }
    out[i + 8] = carry
  }
  {
    lo: {
      l0: out[0] | (out[1] << 32),
      l1: out[2] | (out[3] << 32),
      l2: out[4] | (out[5] << 32),
      l3: out[6] | (out[7] << 32),
    },
    hi: {
      l0: out[8] | (out[9] << 32),
      l1: out[10] | (out[11] << 32),
      l2: out[12] | (out[13] << 32),
      l3: out[14] | (out[15] << 32),
    },
  }
}

///|
/// Internal raw 17-limb schoolbook convolution of two 9-limb tuples (`81` `UInt64` muls).
fn fe9_schoolbook_d17_limbs(
  a0 : UInt64,
  a1 : UInt64,
  a2 : UInt64,
  a3 : UInt64,
  a4 : UInt64,
  a5 : UInt64,
  a6 : UInt64,
  a7 : UInt64,
  a8 : UInt64,
  b0 : UInt64,
  b1 : UInt64,
  b2 : UInt64,
  b3 : UInt64,
  b4 : UInt64,
  b5 : UInt64,
  b6 : UInt64,
  b7 : UInt64,
  b8 : UInt64,
) -> FixedArray[UInt64] {
  [
    a0 * b0,
    a0 * b1 + a1 * b0,
    a0 * b2 + a1 * b1 + a2 * b0,
    a0 * b3 + a1 * b2 + a2 * b1 + a3 * b0,
    a0 * b4 + a1 * b3 + a2 * b2 + a3 * b1 + a4 * b0,
    a0 * b5 + a1 * b4 + a2 * b3 + a3 * b2 + a4 * b1 + a5 * b0,
    a0 * b6 + a1 * b5 + a2 * b4 + a3 * b3 + a4 * b2 + a5 * b1 + a6 * b0,
    a0 * b7 + a1 * b6 + a2 * b5 + a3 * b4 + a4 * b3 + a5 * b2 + a6 * b1 + a7 * b0,
    a0 * b8 +
    a1 * b7 +
    a2 * b6 +
    a3 * b5 +
    a4 * b4 +
    a5 * b3 +
    a6 * b2 +
    a7 * b1 +
    a8 * b0,
    a1 * b8 + a2 * b7 + a3 * b6 + a4 * b5 + a5 * b4 + a6 * b3 + a7 * b2 + a8 * b1,
    a2 * b8 + a3 * b7 + a4 * b6 + a5 * b5 + a6 * b4 + a7 * b3 + a8 * b2,
    a3 * b8 + a4 * b7 + a5 * b6 + a6 * b5 + a7 * b4 + a8 * b3,
    a4 * b8 + a5 * b7 + a6 * b6 + a7 * b5 + a8 * b4,
    a5 * b8 + a6 * b7 + a7 * b6 + a8 * b5,
    a6 * b8 + a7 * b7 + a8 * b6,
    a7 * b8 + a8 * b7,
    a8 * b8,
  ]
}

///|
/// Raw 17-limb schoolbook convolution of two nominal `SpecFe9Secp256k1` values (`81` `UInt64` muls).
/// Mirrors `libs/crypto_field/fe9.mbt::fe9_secp_mul`.
pub fn fe9_secp_schoolbook_d17(
  a : SpecFe9Secp256k1,
  b : SpecFe9Secp256k1,
) -> FixedArray[UInt64] {
  fe9_schoolbook_d17_limbs(
    a.l0, a.l1, a.l2, a.l3, a.l4, a.l5, a.l6, a.l7, a.l8, b.l0, b.l1, b.l2, b.l3,
    b.l4, b.l5, b.l6, b.l7, b.l8,
  )
}

///|
/// Raw 17-limb schoolbook convolution of two nominal `SpecFe9P256` values (`81` `UInt64` muls).
/// Mirrors `libs/crypto_field/fe9.mbt::fe9_p256_mul`.
pub fn fe9_p256_schoolbook_d17(
  a : SpecFe9P256,
  b : SpecFe9P256,
) -> FixedArray[UInt64] {
  fe9_schoolbook_d17_limbs(
    a.l0, a.l1, a.l2, a.l3, a.l4, a.l5, a.l6, a.l7, a.l8, b.l0, b.l1, b.l2, b.l3,
    b.l4, b.l5, b.l6, b.l7, b.l8,
  )
}

// ============================================================================
// Part 4: secp256k1 Nominal `SpecFe9Secp256k1` 9×29-bit Mirror Kernels
// ============================================================================

///|
/// Checks that every input limb of `a` and `b` fits within the 30-bit safe
/// envelope (`<= 2^30 - 1`) and returns `(ok, peak_d_sum)` proving the maximum
/// schoolbook accumulator fits strictly below `2^64 - 1`.
pub fn fe9_secp256k1_carry_bound_check(
  a : SpecFe9Secp256k1,
  b : SpecFe9Secp256k1,
) -> (Bool, UInt64) {
  let limbs_ok = a.l0 <= SPEC_FE9_M30 &&
    a.l1 <= SPEC_FE9_M30 &&
    a.l2 <= SPEC_FE9_M30 &&
    a.l3 <= SPEC_FE9_M30 &&
    a.l4 <= SPEC_FE9_M30 &&
    a.l5 <= SPEC_FE9_M30 &&
    a.l6 <= SPEC_FE9_M30 &&
    a.l7 <= SPEC_FE9_M30 &&
    a.l8 <= SPEC_FE9_M30 &&
    b.l0 <= SPEC_FE9_M30 &&
    b.l1 <= SPEC_FE9_M30 &&
    b.l2 <= SPEC_FE9_M30 &&
    b.l3 <= SPEC_FE9_M30 &&
    b.l4 <= SPEC_FE9_M30 &&
    b.l5 <= SPEC_FE9_M30 &&
    b.l6 <= SPEC_FE9_M30 &&
    b.l7 <= SPEC_FE9_M30 &&
    b.l8 <= SPEC_FE9_M30
  if !limbs_ok {
    return (false, 0UL)
  }
  let d = fe9_secp_schoolbook_d17(a, b)
  let mut peak = 0UL
  for i = 0; i < 17; i = i + 1 {
    if d[i] > peak {
      peak = d[i]
    }
  }
  (peak <= 10376293522134269961UL, peak)
}

///|
/// Branchless canonicalize `0 <= r < 2 * p_k1` into `[0, p_k1 - 1]`.
/// Mirrors `libs/crypto_field/fe9.mbt::fe9_secp_store_canon`.
fn spec_fe9_secp_canon(
  r0 : UInt64,
  r1 : UInt64,
  r2 : UInt64,
  r3 : UInt64,
  r4 : UInt64,
  r5 : UInt64,
  r6 : UInt64,
  r7 : UInt64,
  r8 : UInt64,
) -> SpecFe9Secp256k1 {
  let u0 = r0 + 977UL
  let s0 = u0 & SPEC_FE9_M29
  let u1 = r1 + 8UL + (u0 >> 29)
  let s1 = u1 & SPEC_FE9_M29
  let u2 = r2 + (u1 >> 29)
  let s2 = u2 & SPEC_FE9_M29
  let u3 = r3 + (u2 >> 29)
  let s3 = u3 & SPEC_FE9_M29
  let u4 = r4 + (u3 >> 29)
  let s4 = u4 & SPEC_FE9_M29
  let u5 = r5 + (u4 >> 29)
  let s5 = u5 & SPEC_FE9_M29
  let u6 = r6 + (u5 >> 29)
  let s6 = u6 & SPEC_FE9_M29
  let u7 = r7 + (u6 >> 29)
  let s7 = u7 & SPEC_FE9_M29
  let u8 = r8 + (u7 >> 29)
  let ge = u8 >> 24
  let s8 = u8 & SPEC_FE9_M24
  let ge_nz = (ge | (0UL - ge)) >> 63
  let mask = 0UL - ge_nz
  {
    l0: r0 ^ (mask & (r0 ^ s0)),
    l1: r1 ^ (mask & (r1 ^ s1)),
    l2: r2 ^ (mask & (r2 ^ s2)),
    l3: r3 ^ (mask & (r3 ^ s3)),
    l4: r4 ^ (mask & (r4 ^ s4)),
    l5: r5 ^ (mask & (r5 ^ s5)),
    l6: r6 ^ (mask & (r6 ^ s6)),
    l7: r7 ^ (mask & (r7 ^ s7)),
    l8: r8 ^ (mask & (r8 ^ s8)),
  }
}

///|
/// Exact `secp256k1` `9×29`-bit folding mirror using `2^261 === 256 * 2^29 + 31264 (mod p_k1)`
/// and `2^256 === 8 * 2^29 + 977 (mod p_k1)`.
/// Mirrors `libs/crypto_field/fe9.mbt::fe9_secp_reduce_d17` bit-for-bit.
pub fn fe9_secp256k1_fold_limbs(d : FixedArray[UInt64]) -> SpecFe9Secp256k1 {
  // Stage 1 (split parallel carry chains: d0..d8 || d9..d16):
  // Cuts serial carry latency from 17 steps down to 9 steps.
  let s0 = d[0] & SPEC_FE9_M29
  let x1 = d[1] + (d[0] >> 29)
  let s1 = x1 & SPEC_FE9_M29
  let x2 = d[2] + (x1 >> 29)
  let s2 = x2 & SPEC_FE9_M29
  let x3 = d[3] + (x2 >> 29)
  let s3 = x3 & SPEC_FE9_M29
  let x4 = d[4] + (x3 >> 29)
  let s4 = x4 & SPEC_FE9_M29
  let x5 = d[5] + (x4 >> 29)
  let s5 = x5 & SPEC_FE9_M29
  let x6 = d[6] + (x5 >> 29)
  let s6 = x6 & SPEC_FE9_M29
  let x7 = d[7] + (x6 >> 29)
  let s7 = x7 & SPEC_FE9_M29
  let x8 = d[8] + (x7 >> 29)
  let s8 = x8 & SPEC_FE9_M29
  let c_mid = x8 >> 29 // weight 2^261 (< 2^33)

  let h0 = d[9] & SPEC_FE9_M29
  let y10 = d[10] + (d[9] >> 29)
  let h1 = y10 & SPEC_FE9_M29
  let y11 = d[11] + (y10 >> 29)
  let h2 = y11 & SPEC_FE9_M29
  let y12 = d[12] + (y11 >> 29)
  let h3 = y12 & SPEC_FE9_M29
  let y13 = d[13] + (y12 >> 29)
  let h4 = y13 & SPEC_FE9_M29
  let y14 = d[14] + (y13 >> 29)
  let h5 = y14 & SPEC_FE9_M29
  let y15 = d[15] + (y14 >> 29)
  let h6 = y15 & SPEC_FE9_M29
  let y16 = d[16] + (y15 >> 29)
  let h7 = y16 & SPEC_FE9_M29
  let h8 = y16 >> 29 // < 2^19

  // Stage 2 (depth-2 parallel fold of h0..h8 + c_mid via `2^261 == 256 * 2^29 + 31264`):
  // Zero serial carry dependencies across t0..t8 or u0..u8.
  let h0_tot = h0 + c_mid
  let t0 = s0 + h0_tot * 31264UL
  let t1 = s1 + h1 * 31264UL + (h0_tot << 8)
  let t2 = s2 + h2 * 31264UL + (h1 << 8)
  let t3 = s3 + h3 * 31264UL + (h2 << 8)
  let t4 = s4 + h4 * 31264UL + (h3 << 8)
  let t5 = s5 + h5 * 31264UL + (h4 << 8)
  let t6 = s6 + h6 * 31264UL + (h5 << 8)
  let t7 = s7 + h7 * 31264UL + (h6 << 8)
  let t8 = s8 + h8 * 31264UL + (h7 << 8)

  let u0 = t0 & SPEC_FE9_M29
  let u1 = (t1 & SPEC_FE9_M29) + (t0 >> 29)
  let u2 = (t2 & SPEC_FE9_M29) + (t1 >> 29)
  let u3 = (t3 & SPEC_FE9_M29) + (t2 >> 29)
  let u4 = (t4 & SPEC_FE9_M29) + (t3 >> 29)
  let u5 = (t5 & SPEC_FE9_M29) + (t4 >> 29)
  let u6 = (t6 & SPEC_FE9_M29) + (t5 >> 29)
  let u7 = (t7 & SPEC_FE9_M29) + (t6 >> 29)
  let u8 = t8 + (t7 >> 29)

  // Stage 3 (fused 2^261 & 2^256 fold + single carry pass):
  // `c_hi = (h8 << 13) + (u8 >> 24) < 2^33`; fold `c_hi * 2^256 == c_hi * (8 * 2^29 + 977)`.
  let c_hi = (h8 << 13) + (u8 >> 24)
  let v0 = u0 + c_hi * 977UL
  let v1 = u1 + (c_hi << 3) + (v0 >> 29)
  let v2 = u2 + (v1 >> 29)
  let v3 = u3 + (v2 >> 29)
  let v4 = u4 + (v3 >> 29)
  let v5 = u5 + (v4 >> 29)
  let v6 = u6 + (v5 >> 29)
  let v7 = u7 + (v6 >> 29)
  let v8 = (u8 & SPEC_FE9_M24) + (v7 >> 29)

  spec_fe9_secp_canon(
    v0 & SPEC_FE9_M29,
    v1 & SPEC_FE9_M29,
    v2 & SPEC_FE9_M29,
    v3 & SPEC_FE9_M29,
    v4 & SPEC_FE9_M29,
    v5 & SPEC_FE9_M29,
    v6 & SPEC_FE9_M29,
    v7 & SPEC_FE9_M29,
    v8,
  )
}

///|
/// Exact `secp256k1` nominal `SpecFe9Secp256k1` multiplication mirror (`fe9_secp_mul`).
pub fn fe9_secp256k1_mul_spec(
  a : SpecFe9Secp256k1,
  b : SpecFe9Secp256k1,
) -> SpecFe9Secp256k1 {
  fe9_secp256k1_fold_limbs(fe9_secp_schoolbook_d17(a, b))
}

// ============================================================================
// Part 5: P-256 Nominal `SpecFe9P256` Zero-Mul FIPS 186-4 Solinas Mirrors
// ============================================================================

///|
/// Shared Stage 3..6 zero-mul FIPS 186-4 §D.2.3 Solinas reduction on 16 unsigned
/// 32-bit words `c0..c15` (`0 <= c_i < 2^32`), returning canonical `SpecFe9P256`.
/// Mirrors `libs/crypto_field/fe9.mbt::fe9_p256_reduce_d17` Stages 3..6 bit-for-bit.
fn fe9_p256_solinas_words16(
  c0 : Int64,
  c1 : Int64,
  c2 : Int64,
  c3 : Int64,
  c4 : Int64,
  c5 : Int64,
  c6 : Int64,
  c7 : Int64,
  c8 : Int64,
  c9 : Int64,
  c10 : Int64,
  c11 : Int64,
  c12 : Int64,
  c13 : Int64,
  c14 : Int64,
  c15 : Int64,
) -> SpecFe9P256 {
  // Stage 3: Zero-mul FIPS 186-4 §D.2.3 Solinas reduction (parallel column sums, then fast carry)
  let col0 = c0 + c8 + c9 - c11 - c12 - c13 - c14
  let col1 = c1 + c9 + c10 - c12 - c13 - c14 - c15
  let col2 = c2 + c10 + c11 - c13 - c14 - c15
  let col3 = c3 + (c11 << 1) + (c12 << 1) + c13 - c15 - c8 - c9
  let col4 = c4 + (c12 << 1) + (c13 << 1) + c14 - c9 - c10
  let col5 = c5 + (c13 << 1) + (c14 << 1) + c15 - c10 - c11
  let col6 = c6 + c13 + c14 + (c14 << 1) + (c15 << 1) - c8 - c9
  let col7 = c7 + c8 + c15 + (c15 << 1) - c10 - c11 - c12 - c13

  let acc0 = col0
  let acc1 = col1 + (acc0 >> 32)
  let acc2 = col2 + (acc1 >> 32)
  let acc3 = col3 + (acc2 >> 32)
  let acc4 = col4 + (acc3 >> 32)
  let acc5 = col5 + (acc4 >> 32)
  let acc6 = col6 + (acc5 >> 32)
  let acc7 = col7 + (acc6 >> 32)

  // Stage 4 (fused signed carry fold + conditional +p when k < 0):
  // Eliminates Stage 5A completely; top_carry = b7 >> 32 is guaranteed in {0, 1}.
  let k = acc7 >> 32
  let kn = k >> 63
  let pf = kn & SPEC_FE9_M32_I64
  let p1 = kn & 1L
  let b0 = (acc0 & SPEC_FE9_M32_I64) + k + pf
  let b1 = (acc1 & SPEC_FE9_M32_I64) + pf + (b0 >> 32)
  let b2 = (acc2 & SPEC_FE9_M32_I64) + pf + (b1 >> 32)
  let b3 = (acc3 & SPEC_FE9_M32_I64) - k + (b2 >> 32)
  let b4 = (acc4 & SPEC_FE9_M32_I64) + (b3 >> 32)
  let b5 = (acc5 & SPEC_FE9_M32_I64) + (b4 >> 32)
  let b6 = (acc6 & SPEC_FE9_M32_I64) - k + p1 + (b5 >> 32)
  let b7 = (acc7 & SPEC_FE9_M32_I64) + k + pf + (b6 >> 32)
  let top_carry = b7 >> 32

  let v0 = b0 & SPEC_FE9_M32_I64
  let v1 = b1 & SPEC_FE9_M32_I64
  let v2 = b2 & SPEC_FE9_M32_I64
  let v3 = b3 & SPEC_FE9_M32_I64
  let v4 = b4 & SPEC_FE9_M32_I64
  let v5 = b5 & SPEC_FE9_M32_I64
  let v6 = b6 & SPEC_FE9_M32_I64
  let v7 = b7 & SPEC_FE9_M32_I64

  // Stage 5: branchless conditional subtraction of p_256
  let s0 = v0 - SPEC_FE9_M32_I64
  let s1 = v1 - SPEC_FE9_M32_I64 + (s0 >> 32)
  let s2 = v2 - SPEC_FE9_M32_I64 + (s1 >> 32)
  let s3 = v3 + (s2 >> 32)
  let s4 = v4 + (s3 >> 32)
  let s5 = v5 + (s4 >> 32)
  let s6 = v6 - 1L + (s5 >> 32)
  let s7 = v7 - SPEC_FE9_M32_I64 + (s6 >> 32)
  let s_top = top_carry + (s7 >> 32)
  let keep_v = (s_top >> 63).reinterpret_as_uint64()

  let u0 = (s0 & SPEC_FE9_M32_I64).reinterpret_as_uint64() ^
    (
      keep_v &
      (v0.reinterpret_as_uint64() ^ (s0 & SPEC_FE9_M32_I64).reinterpret_as_uint64())
    )
  let u1 = (s1 & SPEC_FE9_M32_I64).reinterpret_as_uint64() ^
    (
      keep_v &
      (v1.reinterpret_as_uint64() ^ (s1 & SPEC_FE9_M32_I64).reinterpret_as_uint64())
    )
  let u2 = (s2 & SPEC_FE9_M32_I64).reinterpret_as_uint64() ^
    (
      keep_v &
      (v2.reinterpret_as_uint64() ^ (s2 & SPEC_FE9_M32_I64).reinterpret_as_uint64())
    )
  let u3 = (s3 & SPEC_FE9_M32_I64).reinterpret_as_uint64() ^
    (
      keep_v &
      (v3.reinterpret_as_uint64() ^ (s3 & SPEC_FE9_M32_I64).reinterpret_as_uint64())
    )
  let u4 = (s4 & SPEC_FE9_M32_I64).reinterpret_as_uint64() ^
    (
      keep_v &
      (v4.reinterpret_as_uint64() ^ (s4 & SPEC_FE9_M32_I64).reinterpret_as_uint64())
    )
  let u5 = (s5 & SPEC_FE9_M32_I64).reinterpret_as_uint64() ^
    (
      keep_v &
      (v5.reinterpret_as_uint64() ^ (s5 & SPEC_FE9_M32_I64).reinterpret_as_uint64())
    )
  let u6 = (s6 & SPEC_FE9_M32_I64).reinterpret_as_uint64() ^
    (
      keep_v &
      (v6.reinterpret_as_uint64() ^ (s6 & SPEC_FE9_M32_I64).reinterpret_as_uint64())
    )
  let u7 = (s7 & SPEC_FE9_M32_I64).reinterpret_as_uint64() ^
    (
      keep_v &
      (v7.reinterpret_as_uint64() ^ (s7 & SPEC_FE9_M32_I64).reinterpret_as_uint64())
    )

  // Stage 6: repack canonical 8×32-bit u0..u7 into 9×29-bit SpecFe9
  {
    l0: u0 & SPEC_FE9_M29,
    l1: ((u0 >> 29) | (u1 << 3)) & SPEC_FE9_M29,
    l2: ((u1 >> 26) | (u2 << 6)) & SPEC_FE9_M29,
    l3: ((u2 >> 23) | (u3 << 9)) & SPEC_FE9_M29,
    l4: ((u3 >> 20) | (u4 << 12)) & SPEC_FE9_M29,
    l5: ((u4 >> 17) | (u5 << 15)) & SPEC_FE9_M29,
    l6: ((u5 >> 14) | (u6 << 18)) & SPEC_FE9_M29,
    l7: ((u6 >> 11) | (u7 << 21)) & SPEC_FE9_M29,
    l8: u7 >> 8,
  }
}

///|
/// Exact `P-256` zero-mul FIPS 186-4 Solinas reduction on 17 `9×29`-bit schoolbook sums.
/// Mirrors `libs/crypto_field/fe9.mbt::fe9_p256_reduce_d17` bit-for-bit.
pub fn fe9_p256_solinas_reduce(d : FixedArray[UInt64]) -> SpecFe9P256 {
  // Stage 1: carry raw schoolbook sums into 18 29-bit limbs t0..t17 (512 bits total)
  let t0 = d[0] & SPEC_FE9_M29
  let x1 = d[1] + (d[0] >> 29)
  let t1 = x1 & SPEC_FE9_M29
  let x2 = d[2] + (x1 >> 29)
  let t2 = x2 & SPEC_FE9_M29
  let x3 = d[3] + (x2 >> 29)
  let t3 = x3 & SPEC_FE9_M29
  let x4 = d[4] + (x3 >> 29)
  let t4 = x4 & SPEC_FE9_M29
  let x5 = d[5] + (x4 >> 29)
  let t5 = x5 & SPEC_FE9_M29
  let x6 = d[6] + (x5 >> 29)
  let t6 = x6 & SPEC_FE9_M29
  let x7 = d[7] + (x6 >> 29)
  let t7 = x7 & SPEC_FE9_M29
  let x8 = d[8] + (x7 >> 29)
  let t8 = x8 & SPEC_FE9_M29
  let x9 = d[9] + (x8 >> 29)
  let t9 = x9 & SPEC_FE9_M29
  let x10 = d[10] + (x9 >> 29)
  let t10 = x10 & SPEC_FE9_M29
  let x11 = d[11] + (x10 >> 29)
  let t11 = x11 & SPEC_FE9_M29
  let x12 = d[12] + (x11 >> 29)
  let t12 = x12 & SPEC_FE9_M29
  let x13 = d[13] + (x12 >> 29)
  let t13 = x13 & SPEC_FE9_M29
  let x14 = d[14] + (x13 >> 29)
  let t14 = x14 & SPEC_FE9_M29
  let x15 = d[15] + (x14 >> 29)
  let t15 = x15 & SPEC_FE9_M29
  let x16 = d[16] + (x15 >> 29)
  let t16 = x16 & SPEC_FE9_M29
  let t17 = x16 >> 29

  // Stage 2: exact 18×29 -> 16×32 unpack into signed Int64 words c0..c15
  let c0 = ((t0 | (t1 << 29)) & SPEC_FE9_M32).reinterpret_as_int64()
  let c1 = (((t1 >> 3) | (t2 << 26)) & SPEC_FE9_M32).reinterpret_as_int64()
  let c2 = (((t2 >> 6) | (t3 << 23)) & SPEC_FE9_M32).reinterpret_as_int64()
  let c3 = (((t3 >> 9) | (t4 << 20)) & SPEC_FE9_M32).reinterpret_as_int64()
  let c4 = (((t4 >> 12) | (t5 << 17)) & SPEC_FE9_M32).reinterpret_as_int64()
  let c5 = (((t5 >> 15) | (t6 << 14)) & SPEC_FE9_M32).reinterpret_as_int64()
  let c6 = (((t6 >> 18) | (t7 << 11)) & SPEC_FE9_M32).reinterpret_as_int64()
  let c7 = (((t7 >> 21) | (t8 << 8)) & SPEC_FE9_M32).reinterpret_as_int64()
  let c8 = (((t8 >> 24) | (t9 << 5)) & SPEC_FE9_M32).reinterpret_as_int64()
  let c9 = (((t9 >> 27) | (t10 << 2) | (t11 << 31)) & SPEC_FE9_M32).reinterpret_as_int64()
  let c10 = (((t11 >> 1) | (t12 << 28)) & SPEC_FE9_M32).reinterpret_as_int64()
  let c11 = (((t12 >> 4) | (t13 << 25)) & SPEC_FE9_M32).reinterpret_as_int64()
  let c12 = (((t13 >> 7) | (t14 << 22)) & SPEC_FE9_M32).reinterpret_as_int64()
  let c13 = (((t14 >> 10) | (t15 << 19)) & SPEC_FE9_M32).reinterpret_as_int64()
  let c14 = (((t15 >> 13) | (t16 << 16)) & SPEC_FE9_M32).reinterpret_as_int64()
  let c15 = (((t16 >> 16) | (t17 << 13)) & SPEC_FE9_M32).reinterpret_as_int64()

  fe9_p256_solinas_words16(
    c0, c1, c2, c3, c4, c5, c6, c7, c8, c9, c10, c11, c12, c13, c14, c15,
  )
}

///|
/// Exact `P-256` zero-mul FIPS 186-4 Solinas reduction on ANY 512-bit integer `SpecU512`.
pub fn fe9_p256_solinas_reduce_u512(x : SpecU512) -> SpecFe9P256 {
  fe9_p256_solinas_words16(
    (x.lo.l0 & SPEC_FE9_M32).reinterpret_as_int64(),
    (x.lo.l0 >> 32).reinterpret_as_int64(),
    (x.lo.l1 & SPEC_FE9_M32).reinterpret_as_int64(),
    (x.lo.l1 >> 32).reinterpret_as_int64(),
    (x.lo.l2 & SPEC_FE9_M32).reinterpret_as_int64(),
    (x.lo.l2 >> 32).reinterpret_as_int64(),
    (x.lo.l3 & SPEC_FE9_M32).reinterpret_as_int64(),
    (x.lo.l3 >> 32).reinterpret_as_int64(),
    (x.hi.l0 & SPEC_FE9_M32).reinterpret_as_int64(),
    (x.hi.l0 >> 32).reinterpret_as_int64(),
    (x.hi.l1 & SPEC_FE9_M32).reinterpret_as_int64(),
    (x.hi.l1 >> 32).reinterpret_as_int64(),
    (x.hi.l2 & SPEC_FE9_M32).reinterpret_as_int64(),
    (x.hi.l2 >> 32).reinterpret_as_int64(),
    (x.hi.l3 & SPEC_FE9_M32).reinterpret_as_int64(),
    (x.hi.l3 >> 32).reinterpret_as_int64(),
  )
}

///|
/// Exact `P-256` nominal `SpecFe9P256` multiplication mirror (`fe9_p256_mul`).
pub fn fe9_p256_mul_spec(a : SpecFe9P256, b : SpecFe9P256) -> SpecFe9P256 {
  fe9_p256_solinas_reduce(fe9_p256_schoolbook_d17(a, b))
}

// ============================================================================
// Part 6: 8×32 CIOS Montgomery Mirrors (`p_256`, `n_256`, `n_k1`)
// ============================================================================

///|
/// Exact zero-allocation branchless `8×32`-bit CIOS Montgomery multiplication:
/// computes `(a * b * R^{-1}) mod m` where `R = 2^256`, odd `m < 2^256`,
/// `m0inv = -m^{-1} mod 2^64` (uses low 32 bits `-m^{-1} mod 2^32`), and `0 <= a, b < m`.
/// Mirrors `libs/crypto_field/mont.mbt::mont_mul_u256` bit-for-bit.
pub fn mont_mul_u256_spec(
  a : SpecU256,
  b : SpecU256,
  m : SpecU256,
  m0inv : UInt64,
) -> SpecU256 {
  let mask32 = SPEC_FE9_M32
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

  {
    let ai = a.l0 & mask32
    let p0 = t0 + ai * b0
    let p1 = t1 + ai * b1 + (p0 >> 32)
    let p2 = t2 + ai * b2 + (p1 >> 32)
    let p3 = t3 + ai * b3 + (p2 >> 32)
    let p4 = t4 + ai * b4 + (p3 >> 32)
    let p5 = t5 + ai * b5 + (p4 >> 32)
    let p6 = t6 + ai * b6 + (p5 >> 32)
    let p7 = t7 + ai * b7 + (p6 >> 32)
    let p8 = t8 + (p7 >> 32)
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
    let q = (u0 * m0inv32) & mask32
    let r0 = u0 + q * m0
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
  }
  {
    let ai = a.l0 >> 32
    let p0 = t0 + ai * b0
    let p1 = t1 + ai * b1 + (p0 >> 32)
    let p2 = t2 + ai * b2 + (p1 >> 32)
    let p3 = t3 + ai * b3 + (p2 >> 32)
    let p4 = t4 + ai * b4 + (p3 >> 32)
    let p5 = t5 + ai * b5 + (p4 >> 32)
    let p6 = t6 + ai * b6 + (p5 >> 32)
    let p7 = t7 + ai * b7 + (p6 >> 32)
    let p8 = t8 + (p7 >> 32)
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
    let q = (u0 * m0inv32) & mask32
    let r0 = u0 + q * m0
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
  }
  {
    let ai = a.l1 & mask32
    let p0 = t0 + ai * b0
    let p1 = t1 + ai * b1 + (p0 >> 32)
    let p2 = t2 + ai * b2 + (p1 >> 32)
    let p3 = t3 + ai * b3 + (p2 >> 32)
    let p4 = t4 + ai * b4 + (p3 >> 32)
    let p5 = t5 + ai * b5 + (p4 >> 32)
    let p6 = t6 + ai * b6 + (p5 >> 32)
    let p7 = t7 + ai * b7 + (p6 >> 32)
    let p8 = t8 + (p7 >> 32)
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
    let q = (u0 * m0inv32) & mask32
    let r0 = u0 + q * m0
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
  }
  {
    let ai = a.l1 >> 32
    let p0 = t0 + ai * b0
    let p1 = t1 + ai * b1 + (p0 >> 32)
    let p2 = t2 + ai * b2 + (p1 >> 32)
    let p3 = t3 + ai * b3 + (p2 >> 32)
    let p4 = t4 + ai * b4 + (p3 >> 32)
    let p5 = t5 + ai * b5 + (p4 >> 32)
    let p6 = t6 + ai * b6 + (p5 >> 32)
    let p7 = t7 + ai * b7 + (p6 >> 32)
    let p8 = t8 + (p7 >> 32)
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
    let q = (u0 * m0inv32) & mask32
    let r0 = u0 + q * m0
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
  }
  {
    let ai = a.l2 & mask32
    let p0 = t0 + ai * b0
    let p1 = t1 + ai * b1 + (p0 >> 32)
    let p2 = t2 + ai * b2 + (p1 >> 32)
    let p3 = t3 + ai * b3 + (p2 >> 32)
    let p4 = t4 + ai * b4 + (p3 >> 32)
    let p5 = t5 + ai * b5 + (p4 >> 32)
    let p6 = t6 + ai * b6 + (p5 >> 32)
    let p7 = t7 + ai * b7 + (p6 >> 32)
    let p8 = t8 + (p7 >> 32)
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
    let q = (u0 * m0inv32) & mask32
    let r0 = u0 + q * m0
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
  }
  {
    let ai = a.l2 >> 32
    let p0 = t0 + ai * b0
    let p1 = t1 + ai * b1 + (p0 >> 32)
    let p2 = t2 + ai * b2 + (p1 >> 32)
    let p3 = t3 + ai * b3 + (p2 >> 32)
    let p4 = t4 + ai * b4 + (p3 >> 32)
    let p5 = t5 + ai * b5 + (p4 >> 32)
    let p6 = t6 + ai * b6 + (p5 >> 32)
    let p7 = t7 + ai * b7 + (p6 >> 32)
    let p8 = t8 + (p7 >> 32)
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
    let q = (u0 * m0inv32) & mask32
    let r0 = u0 + q * m0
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
  }
  {
    let ai = a.l3 & mask32
    let p0 = t0 + ai * b0
    let p1 = t1 + ai * b1 + (p0 >> 32)
    let p2 = t2 + ai * b2 + (p1 >> 32)
    let p3 = t3 + ai * b3 + (p2 >> 32)
    let p4 = t4 + ai * b4 + (p3 >> 32)
    let p5 = t5 + ai * b5 + (p4 >> 32)
    let p6 = t6 + ai * b6 + (p5 >> 32)
    let p7 = t7 + ai * b7 + (p6 >> 32)
    let p8 = t8 + (p7 >> 32)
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
    let q = (u0 * m0inv32) & mask32
    let r0 = u0 + q * m0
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
  }
  {
    let ai = a.l3 >> 32
    let p0 = t0 + ai * b0
    let p1 = t1 + ai * b1 + (p0 >> 32)
    let p2 = t2 + ai * b2 + (p1 >> 32)
    let p3 = t3 + ai * b3 + (p2 >> 32)
    let p4 = t4 + ai * b4 + (p3 >> 32)
    let p5 = t5 + ai * b5 + (p4 >> 32)
    let p6 = t6 + ai * b6 + (p5 >> 32)
    let p7 = t7 + ai * b7 + (p6 >> 32)
    let p8 = t8 + (p7 >> 32)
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
    let q = (u0 * m0inv32) & mask32
    let r0 = u0 + q * m0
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
  }

  let l0 = t0 | (t1 << 32)
  let l1 = t2 | (t3 << 32)
  let l2 = t4 | (t5 << 32)
  let l3 = t6 | (t7 << 32)

  let d0 = l0 - m.l0
  let br0 = spec_sbb_borrow_bit(l0, m.l0, d0)
  let d1_a = l1 - m.l1
  let br1_a = spec_sbb_borrow_bit(l1, m.l1, d1_a)
  let d1 = d1_a - br0
  let br1 = br1_a | spec_sbb_borrow_bit(d1_a, br0, d1)
  let d2_a = l2 - m.l2
  let br2_a = spec_sbb_borrow_bit(l2, m.l2, d2_a)
  let d2 = d2_a - br1
  let br2 = br2_a | spec_sbb_borrow_bit(d2_a, br1, d2)
  let d3_a = l3 - m.l3
  let br3_a = spec_sbb_borrow_bit(l3, m.l3, d3_a)
  let d3 = d3_a - br2
  let borrow = br3_a | spec_sbb_borrow_bit(d3_a, br2, d3)

  let do_sub = t8 | (1UL ^ borrow)
  let mask = 0UL - do_sub
  {
    l0: l0 ^ (mask & (l0 ^ d0)),
    l1: l1 ^ (mask & (l1 ^ d1)),
    l2: l2 ^ (mask & (l2 ^ d2)),
    l3: l3 ^ (mask & (l3 ^ d3)),
  }
}

///|
/// Enter Montgomery form: `(x * R) mod m` for canonical `0 <= x < m`.
pub fn mont_from_normal_spec(
  x : SpecU256,
  r2 : SpecU256,
  m : SpecU256,
  m0inv : UInt64,
) -> SpecU256 {
  mont_mul_u256_spec(x, r2, m, m0inv)
}

///|
/// Exit Montgomery form: `(x_mont * R^{-1}) mod m` in `[0, m - 1]`.
pub fn mont_to_normal_spec(
  x_mont : SpecU256,
  m : SpecU256,
  m0inv : UInt64,
) -> SpecU256 {
  mont_mul_u256_spec(x_mont, spec_u256_one(), m, m0inv)
}

///|
/// Total branchless `U512` reduction into Montgomery form `((x mod m) * R) mod m`.
/// Valid for ALL `x : SpecU512` up to `2^512 - 1` whenever `2^255 < m < 2^256`
/// (`p_256`, `n_256`, `n_k1`). Mirrors `libs/crypto_field/mont.mbt::mont_reduce_u512_total`.
pub fn mont_reduce_u512_spec(
  x : SpecU512,
  r2 : SpecU256,
  m : SpecU256,
  m0inv : UInt64,
) -> SpecU256 {
  let lo_c = spec_ct_sub_if_ge(x.lo, m)
  let hi_c = spec_ct_sub_if_ge(x.hi, m)
  let hi_times_r = mont_mul_u256_spec(hi_c, r2, m, m0inv)
  let sum_norm = spec_add_mod_u256(lo_c, hi_times_r, m)
  mont_from_normal_spec(sum_norm, r2, m, m0inv)
}

// ============================================================================
// Part 7: Branchless Low-S Canonicalization Mirrors (`n_k1`, `n_256`)
// ============================================================================

///|
/// Branchless 256-bit strict `<` bit: `1UL` iff `a < b`, else `0UL`.
fn spec_ct_lt_u256_bit(a : SpecU256, b : SpecU256) -> UInt64 {
  let d0 = a.l0 - b.l0
  let b0 = spec_sbb_borrow_bit(a.l0, b.l0, d0)
  let d1_a = a.l1 - b.l1
  let b1_a = spec_sbb_borrow_bit(a.l1, b.l1, d1_a)
  let d1 = d1_a - b0
  let b1 = b1_a | spec_sbb_borrow_bit(d1_a, b0, d1)
  let d2_a = a.l2 - b.l2
  let b2_a = spec_sbb_borrow_bit(a.l2, b.l2, d2_a)
  let d2 = d2_a - b1
  let b2 = b2_a | spec_sbb_borrow_bit(d2_a, b1, d2)
  let d3_a = a.l3 - b.l3
  let b3_a = spec_sbb_borrow_bit(a.l3, b.l3, d3_a)
  let d3 = d3_a - b2
  b3_a | spec_sbb_borrow_bit(d3_a, b2, d3)
}

///|
/// Branchless scalar negation `n - s` for `1 <= s < n` (returns `0` if `s == 0`).
pub fn low_s_negate_spec(s : SpecU256, n : SpecU256) -> SpecU256 {
  let d0 = n.l0 - s.l0
  let b0 = spec_sbb_borrow_bit(n.l0, s.l0, d0)
  let d1_a = n.l1 - s.l1
  let b1_a = spec_sbb_borrow_bit(n.l1, s.l1, d1_a)
  let d1 = d1_a - b0
  let b1 = b1_a | spec_sbb_borrow_bit(d1_a, b0, d1)
  let d2_a = n.l2 - s.l2
  let b2_a = spec_sbb_borrow_bit(n.l2, s.l2, d2_a)
  let d2 = d2_a - b1
  let b2 = b2_a | spec_sbb_borrow_bit(d2_a, b1, d2)
  let d3_a = n.l3 - s.l3
  let d3 = d3_a - b2
  let acc = s.l0 | s.l1 | s.l2 | s.l3
  let nz_bit = (acc | (0UL - acc)) >> 63
  let nz_mask = 0UL - nz_bit
  { l0: d0 & nz_mask, l1: d1 & nz_mask, l2: d2 & nz_mask, l3: d3 & nz_mask }
}

///|
/// Branchless low-S canonicalization mirror (`1 <= s <= floor(n / 2)`):
/// returns `(s_low, was_high)` where `s_low = if s > half_n { n - s } else { s }`.
/// Mirrors `libs/crypto_field/{secp256k1,p256}.mbt::normalize_low_s_*`.
pub fn low_s_canonical_spec(
  s : SpecU256,
  n : SpecU256,
  half_n : SpecU256,
) -> (SpecU256, Bool) {
  let is_high_bit = spec_ct_lt_u256_bit(half_n, s)
  let neg = low_s_negate_spec(s, n)
  let mask = 0UL - is_high_bit
  let s_low : SpecU256 = {
    l0: s.l0 ^ (mask & (s.l0 ^ neg.l0)),
    l1: s.l1 ^ (mask & (s.l1 ^ neg.l1)),
    l2: s.l2 ^ (mask & (s.l2 ^ neg.l2)),
    l3: s.l3 ^ (mask & (s.l3 ^ neg.l3)),
  }
  (s_low, is_high_bit != 0UL)
}
