///|
/// ECDSA formal arithmetic & guard kernels for Selune (`SCR-010`, `FM-Q1`).
///
/// SCOPE & PROOF BOUNDARY (honest assurance boundary):
///   - What this file proves (`moon prove`, 13 SMT goals under both default and
///     `--machine-int` preludes + CT bitwise mirrors):
///     **limb arithmetic, fold-carry bounds, and guard totality** — specifically
///     radix-2^32 carry/borrow/MAC recombination (ZERO `/` and ZERO `%`),
///     `secp256k1` Fold-2 carry bound (`t1 * (2^32 + 977)`), scalar low-S selection
///     bound (`1 <= s_norm <= half_n`), strict BIP-66 DER length cursor guard,
///     4-bit comb window/flat-index bounds + branchless arithmetic mask selection
///     (ZERO secret branches), and RFC 6979 inclusive retry-index ceiling fence
///     (`0 <= retry_idx <= max_retries`, matching `libs/crypto_ecdsa/sign.mbt`).
///   - What this file does NOT prove:
///     Full end-to-end ECDSA signing/verification, elliptic-curve group laws,
///     RFC 6979 HMAC-DRBG determinism/security, cryptographic low-S malleability
///     resistance, or Jasmin SafeGCD/comb assembly correctness. Those algebraic,
///     curve-group, RFC 6979, low-S, and Jasmin SafeGCD/comb theorems live in
///     Lean 4: `spec/EcdsaProofAudit.lean` and `spec/JasminSilverfireProofAudit.lean`.
///
/// Category: CRYPTOGRAPHIC_ECDSA_KERNELS (13 `moon prove` goals + CT bitwise mirrors;
/// standalone formal mirror package `hoskinson/selune_crypto_proofs` — NOT imported by
/// `libs/crypto_*`; in-place `proof_enabled` production guards live in
/// `libs/crypto_proof_kernels/`, and non-cryptographic gas/ticket-fence/reference kernels
/// live in `crypto_kernels.mbt`).
///
/// Note on MoonBit 1.0 RC1 `moonc-prove` dogfooding:
/// `moonc-prove` currently rejects `&` / `>>` trait calls inside contracted bodies
/// (`Error [4207]`). The contracted kernels therefore discharge exact bounds and
/// branchless arithmetic mask selection (`mask_bit * if_true + (1 - mask_bit) * if_false`)
/// under BOTH `default` and `--machine-int` preludes with ZERO secret-dependent `if`
/// branches, and the companion pure bitwise CT mirrors (`ecdsa_ct_nibble_extract_mask`,
/// `ecdsa_ct_comb_window_mask_lookup`) are cross-checked exhaustively in
/// `crypto_kernels_wbtest.mbt`.

// ============================================================================
// Category: CRYPTOGRAPHIC_ECDSA_KERNELS — Radix-2^32 Arithmetic & Signing Guards
// ============================================================================

///|
/// Modular single-bit radix-2^32 reduction step for `1 <= bit_w <= 2^30` (zero `/` and zero `%`).
/// Preserves `hi_out * 2^32 + rem_out == hi * 2^32 + rem` with linear machine-int bounds.
pub fn ecdsa_radix32_bit_step(
  rem : UInt64,
  hi : UInt64,
  bit_w : UInt64,
) -> (UInt64, UInt64) where {
  proof_require: 1UL <= bit_w &&
    bit_w <= 1073741824UL &&
    0UL <= hi &&
    hi <= 4294967296UL - 2UL * bit_w &&
    0UL <= rem &&
    rem < bit_w * 8589934592UL,
  proof_ensure: res => match res {
    (rem_out, hi_out) =>
      0UL <= rem_out &&
      rem_out < bit_w * 4294967296UL &&
      0UL <= hi_out &&
      hi_out <= hi + bit_w &&
      hi_out <= 4294967296UL - bit_w &&
      hi_out * 4294967296UL + rem_out == hi * 4294967296UL + rem
  },
} {
  let shifted = bit_w * 4294967296UL
  if rem >= shifted {
    (rem - shifted, hi + bit_w)
  } else {
    (rem, hi)
  }
}

///|
/// Division-free, modulo-free radix-2^32 add-with-carry in `UInt64`.
/// Exact mathematical counterpart to shipped `libs/crypto_core/limbs.mbt::adc_u64` split halves.
pub fn ecdsa_shift_adc_u32_in_u64(
  a : UInt64,
  b : UInt64,
  carry_in : UInt64,
) -> (UInt64, UInt64) where {
  proof_require: 0UL <= a &&
    a < 4294967296UL &&
    0UL <= b &&
    b < 4294967296UL &&
    0UL <= carry_in &&
    carry_in <= 1UL,
  proof_ensure: res => match res {
    (lo, carry_out) =>
      0UL <= lo &&
      lo < 4294967296UL &&
      0UL <= carry_out &&
      carry_out <= 1UL &&
      lo + carry_out * 4294967296UL == a + b + carry_in
  },
} {
  let sum = a + b + carry_in
  if sum >= 4294967296UL {
    (sum - 4294967296UL, 1UL)
  } else {
    (sum, 0UL)
  }
}

///|
/// Division-free, modulo-free radix-2^32 subtract-with-borrow in `UInt64`.
/// Exact mathematical counterpart to shipped `libs/crypto_core/limbs.mbt::sbb_u64` split halves.
pub fn ecdsa_shift_sbb_u32_in_u64(
  a : UInt64,
  b : UInt64,
  borrow_in : UInt64,
) -> (UInt64, UInt64) where {
  proof_require: 0UL <= a &&
    a < 4294967296UL &&
    0UL <= b &&
    b < 4294967296UL &&
    0UL <= borrow_in &&
    borrow_in <= 1UL,
  proof_ensure: res => match res {
    (lo, borrow_out) =>
      0UL <= lo &&
      lo < 4294967296UL &&
      0UL <= borrow_out &&
      borrow_out <= 1UL &&
      lo + b + borrow_in == a + borrow_out * 4294967296UL
  },
} {
  let diff = 4294967296UL + a - b - borrow_in
  if diff >= 4294967296UL {
    (diff - 4294967296UL, 0UL)
  } else {
    (diff, 1UL)
  }
}

///|
/// Division-free, modulo-free radix-2^32 multiply-accumulate in `UInt64`.
/// Max value `(2^32 - 1)^2 + 2*(2^32 - 1) = 2^64 - 1 <= UInt64.max_value` (zero overflow).
/// Extracts bit 31 directly and discharges bits 30..0 via modular radix-2^32 bit steps (zero `/` or `%`).
pub fn ecdsa_shift_mac_u32_in_u64(
  acc : UInt64,
  a : UInt64,
  b : UInt64,
  carry_in : UInt64,
) -> (UInt64, UInt64) where {
  proof_require: 0UL <= acc &&
    acc < 4294967296UL &&
    0UL <= a &&
    a < 4294967296UL &&
    0UL <= b &&
    b < 4294967296UL &&
    0UL <= carry_in &&
    carry_in < 4294967296UL,
  proof_ensure: res => match res {
    (lo, hi) =>
      0UL <= lo &&
      lo < 4294967296UL &&
      0UL <= hi &&
      hi < 4294967296UL &&
      hi * 4294967296UL + lo == a * b + acc + carry_in
  },
} {
  let total = a * b + acc + carry_in
  let (r31, h31) = if total >= 9223372036854775808UL {
    (total - 9223372036854775808UL, 2147483648UL)
  } else {
    (total, 0UL)
  }
  let (r30, h30) = ecdsa_radix32_bit_step(r31, h31, 1073741824UL)
  let (r29, h29) = ecdsa_radix32_bit_step(r30, h30, 536870912UL)
  let (r28, h28) = ecdsa_radix32_bit_step(r29, h29, 268435456UL)
  let (r27, h27) = ecdsa_radix32_bit_step(r28, h28, 134217728UL)
  let (r26, h26) = ecdsa_radix32_bit_step(r27, h27, 67108864UL)
  let (r25, h25) = ecdsa_radix32_bit_step(r26, h26, 33554432UL)
  let (r24, h24) = ecdsa_radix32_bit_step(r25, h25, 16777216UL)
  let (r23, h23) = ecdsa_radix32_bit_step(r24, h24, 8388608UL)
  let (r22, h22) = ecdsa_radix32_bit_step(r23, h23, 4194304UL)
  let (r21, h21) = ecdsa_radix32_bit_step(r22, h22, 2097152UL)
  let (r20, h20) = ecdsa_radix32_bit_step(r21, h21, 1048576UL)
  let (r19, h19) = ecdsa_radix32_bit_step(r20, h20, 524288UL)
  let (r18, h18) = ecdsa_radix32_bit_step(r19, h19, 262144UL)
  let (r17, h17) = ecdsa_radix32_bit_step(r18, h18, 131072UL)
  let (r16, h16) = ecdsa_radix32_bit_step(r17, h17, 65536UL)
  let (r15, h15) = ecdsa_radix32_bit_step(r16, h16, 32768UL)
  let (r14, h14) = ecdsa_radix32_bit_step(r15, h15, 16384UL)
  let (r13, h13) = ecdsa_radix32_bit_step(r14, h14, 8192UL)
  let (r12, h12) = ecdsa_radix32_bit_step(r13, h13, 4096UL)
  let (r11, h11) = ecdsa_radix32_bit_step(r12, h12, 2048UL)
  let (r10, h10) = ecdsa_radix32_bit_step(r11, h11, 1024UL)
  let (r9, h9) = ecdsa_radix32_bit_step(r10, h10, 512UL)
  let (r8, h8) = ecdsa_radix32_bit_step(r9, h9, 256UL)
  let (r7, h7) = ecdsa_radix32_bit_step(r8, h8, 128UL)
  let (r6, h6) = ecdsa_radix32_bit_step(r7, h7, 64UL)
  let (r5, h5) = ecdsa_radix32_bit_step(r6, h6, 32UL)
  let (r4, h4) = ecdsa_radix32_bit_step(r5, h5, 16UL)
  let (r3, h3) = ecdsa_radix32_bit_step(r4, h4, 8UL)
  let (r2, h2) = ecdsa_radix32_bit_step(r3, h3, 4UL)
  let (r1, h1) = ecdsa_radix32_bit_step(r2, h2, 2UL)
  ecdsa_radix32_bit_step(r1, h1, 1UL)
}

///|
/// Ghost lemma tying `977` and `2^32 + 977 = 4294968273` directly to the pinned
/// `secp256k1` prime `p_secp256k1 = 2^256 - 2^32 - 977` limb-by-limb in both
/// 4×64-bit (`p_l0 = 0xFFFF_FFFE_FFFF_FC2F`, `p_l1 = p_l2 = p_l3 = 2^64 - 1`)
/// and 9×29-bit (`SECP_P0 = 536869935`, `SECP_P1 = 536870903`, `SECP_P2..7 = 2^29 - 1`,
/// `SECP_P8 = 2^24 - 1`) representations (`C5`, kills mutant `K11`).
pub fn ecdsa_secp256k1_p_complement_lemma() -> (UInt64, UInt64) where {
  proof_ensure: res => match res {
    (c977, c_p) =>
      c977 == 977UL &&
      c_p == 4294968273UL &&
      c_p == 4294967296UL + c977 &&
      4294966319UL + c977 == 4294967296UL &&
      4294967294UL + 1UL + 1UL == 4294967296UL &&
      18446744069414583342UL + c_p == 18446744073709551615UL &&
      536869935UL + c977 == 536870912UL &&
      536870903UL + 8UL + 1UL == 536870912UL &&
      16777215UL + 1UL == 16777216UL
  },
} {
  let c977 = 536870912UL - 536869935UL
  let c_p = 4294967296UL + c977
  proof_assert c977 == 977UL
  proof_assert c_p == 4294968273UL
  proof_assert 4294966319UL + c977 == 4294967296UL
  proof_assert 18446744069414583342UL + c_p == 18446744073709551615UL
  (c977, c_p)
}

///|
/// Exact division-free, modulo-free split of `t1 * 977` for 32-bit `t1 < 2^32`.
/// Ties `977` directly to `p_secp256k1`'s low 32-bit limb `0xFFFF_FC2F = 4294966319`
/// (`4294966319 + 977 == 2^32`) so mutating `977 -> 976` in both body and contract
/// (`K11`) fails `moon prove`.
pub fn ecdsa_mul977_u32_split(t1 : UInt64) -> (UInt64, UInt64) where {
  proof_require: 0UL <= t1 && t1 < 4294967296UL,
  proof_ensure: res => match res {
    (lo0, c0) =>
      0UL <= lo0 &&
      lo0 < 4294967296UL &&
      0UL <= c0 &&
      c0 < 1024UL &&
      4294966319UL + 977UL == 4294967296UL &&
      c0 * 4294967296UL + lo0 == t1 * 977UL
  },
} {
  let (c977, _) = ecdsa_secp256k1_p_complement_lemma()
  let p00 = t1 * c977
  let (r9, h9) = ecdsa_radix32_bit_step(p00, 0UL, 512UL)
  let (r8, h8) = ecdsa_radix32_bit_step(r9, h9, 256UL)
  let (r7, h7) = ecdsa_radix32_bit_step(r8, h8, 128UL)
  let (r6, h6) = ecdsa_radix32_bit_step(r7, h7, 64UL)
  let (r5, h5) = ecdsa_radix32_bit_step(r6, h6, 32UL)
  let (r4, h4) = ecdsa_radix32_bit_step(r5, h5, 16UL)
  let (r3, h3) = ecdsa_radix32_bit_step(r4, h4, 8UL)
  let (r2, h2) = ecdsa_radix32_bit_step(r3, h3, 4UL)
  let (r1, h1) = ecdsa_radix32_bit_step(r2, h2, 2UL)
  ecdsa_radix32_bit_step(r1, h1, 1UL)
}

///|
/// secp256k1 Fold-2 exact 128-bit multiplication and carry bound (`ALG-Q3`, `FM-Q1`, `C5`):
/// For any Fold-1 combined carry `t1 <= SECP256K1_P_C` (`2^32 + 977 = 4294968273`),
/// proves BOTH the carry bound `hi <= 1` AND the exact 128-bit functional equality
/// `hi * 2^64 + lo == t1 * 4294968273` (expressed overflow-free over `UInt64` across
/// the exact carry threshold `t1 == 2^32 - 977 = 4294966319` where
/// `(2^32 - 977) * (2^32 + 977) = 2^64 - 977^2 < 2^64`). Kills mutant `K3`!
pub fn ecdsa_secp256k1_fold_carry_bound(t1 : UInt64) -> (UInt64, UInt64) where {
  proof_require: 0UL <= t1 && t1 <= 4294968273UL,
  proof_ensure: res => match res {
    (lo, hi) =>
      0UL <= hi &&
      hi <= 1UL &&
      18446744069414583342UL + 4294968273UL == 18446744073709551615UL &&
      (if t1 <= 4294966319UL {
        hi == 0UL && lo == t1 * 4294968273UL
      } else {
        hi == 1UL &&
        lo == 4294013744UL + (t1 - 4294966320UL) * 4294968273UL &&
        lo <= 8392367050913UL
      })
  },
} {
  let (c977, c_p) = ecdsa_secp256k1_p_complement_lemma()
  if t1 >= 4294967296UL {
    let t1_lo = t1 - 4294967296UL
    let lo0 = t1_lo * c977
    let lo1 = t1_lo + c977
    let lo = lo1 * 4294967296UL + lo0
    proof_assert t1 - 4294966320UL == t1_lo + 976UL
    proof_assert 4294013744UL + (t1_lo + 976UL) * c_p == lo
    (lo, 1UL)
  } else {
    let (lo0, c0) = ecdsa_mul977_u32_split(t1)
    let (lo1, c1) = ecdsa_shift_adc_u32_in_u64(t1, c0, 0UL)
    let lo = lo1 * 4294967296UL + lo0
    if t1 <= 4294966319UL {
      proof_assert t1 * 977UL <= 4196182093663UL
      proof_assert c0 <= 976UL
      proof_assert t1 + c0 < 4294967296UL
      proof_assert c1 == 0UL
      proof_assert lo1 == t1 + c0
      proof_assert lo == t1 * 4294967296UL + (c0 * 4294967296UL + lo0)
      proof_assert lo == t1 * 4294968273UL
    } else {
      proof_assert t1 >= 4294966320UL
      proof_assert t1 * 977UL >= 4196182094640UL
      proof_assert t1 * 977UL <= 4196183047215UL
      proof_assert c0 == 976UL
      proof_assert t1 + c0 >= 4294967296UL
      proof_assert c1 == 1UL
      proof_assert lo1 == t1 - 4294966320UL
      proof_assert lo0 == 4294013744UL + (t1 - 4294966320UL) * 977UL
      proof_assert lo == 4294013744UL + (t1 - 4294966320UL) * 4294968273UL
    }
    (lo, c1)
  }
}

///|
/// ECDSA low-S normalization bound (`ECDSA-010`, `FM-Q1`):
/// For any odd group order `n = 2 * half_n + 1` and non-zero scalar `1 <= s < n`,
/// normalization always produces `1 <= s_norm <= half_n` and preserves the negation law.
pub fn ecdsa_low_s_select_bound(
  s : Int64,
  half_n : Int64,
  n : Int64,
) -> (Int64, Bool) where {
  proof_require: half_n >= 1L &&
    half_n <= 4611686018427387902L &&
    n == 2L * half_n + 1L &&
    1L <= s &&
    s < n,
  proof_ensure: res => match res {
    (s_norm, was_high) =>
      1L <= s_norm &&
      s_norm <= half_n &&
      (if was_high {
        s > half_n && s_norm == n - s
      } else {
        s <= half_n && s_norm == s
      })
  },
} {
  let was_high = s > half_n
  let s_norm = if was_high { n - s } else { s }
  (s_norm, was_high)
}

///|
/// Strict BIP-66 DER short-form length cursor advancement guard (`ECDSA-008`, `FM-Q1`).
/// Total over all `Int`: checks `field_len <= total_len - offset` BEFORE adding so
/// `offset + field_len` never overflows `Int` and never reads past `total_len`.
pub fn ecdsa_der_length_cursor_guard(
  total_len : Int,
  offset : Int,
  field_len : Int,
) -> (Bool, Int) where {
  proof_ensure: res => match res {
    (ok, next_offset) =>
      if total_len < 0 ||
        offset < 0 ||
        offset > total_len ||
        field_len < 1 ||
        field_len > 127 ||
        field_len > total_len - offset {
        !ok && next_offset == offset
      } else {
        ok &&
        next_offset == offset + field_len &&
        next_offset > offset &&
        next_offset <= total_len &&
        next_offset - offset == field_len
      }
  },
} {
  if total_len < 0 ||
    offset < 0 ||
    offset > total_len ||
    field_len < 1 ||
    field_len > 127 ||
    field_len > total_len - offset {
    (false, offset)
  } else {
    (true, offset + field_len)
  }
}

///|
/// Exact 4-bit window nibble decomposition & 15-entry comb table bounds contract
/// (`ECDSA-007`, `FM-Q1`, `C5`, aligned with `libs/crypto_proof_kernels`).
///
/// Decomposes any byte `0 <= raw_byte < 256` into `(idx, q)` with ZERO `/` and ZERO `%`
/// satisfying the exact functional equality `idx + 16 * q == raw_byte` (`0 <= idx < 16`,
/// `0 <= q < 16` — kills mutant `K1` where `idx` ignores `raw_byte`), and validates the
/// real 15-entry comb group stride (`15 * 9 = 135` limbs: `0 <= g_off && g_off + 135 <= tbl_len`,
/// matching `libs/crypto_field/fe9.mbt::fe9_table_ct_lookup_comb_pair_raw`).
pub fn ecdsa_ct_lookup_window_bound(
  raw_byte : UInt64,
  g_off : Int,
  tbl_len : Int,
) -> (Bool, UInt64, UInt64) where {
  proof_require: 0UL <= raw_byte && raw_byte < 256UL,
  proof_ensure: res => match res {
    (valid, idx, q) =>
      0UL <= idx &&
      idx < 16UL &&
      0UL <= q &&
      q < 16UL &&
      idx + 16UL * q == raw_byte &&
      (if g_off < 0 || tbl_len < 135 || g_off > tbl_len - 135 {
        !valid
      } else {
        valid &&
        0 <= g_off &&
        135 <= tbl_len &&
        g_off + 135 <= tbl_len &&
        (if idx >= 1UL { (idx - 1UL) * 9UL + 8UL < 135UL } else { true })
      })
  },
} {
  let (r3, q3) = if raw_byte >= 128UL {
    (raw_byte - 128UL, 8UL)
  } else {
    (raw_byte, 0UL)
  }
  let (r2, q2) = if r3 >= 64UL { (r3 - 64UL, q3 + 4UL) } else { (r3, q3) }
  let (r1, q1) = if r2 >= 32UL { (r2 - 32UL, q2 + 2UL) } else { (r2, q2) }
  let (idx, q) = if r1 >= 16UL { (r1 - 16UL, q1 + 1UL) } else { (r1, q1) }
  if g_off < 0 || tbl_len < 135 || g_off > tbl_len - 135 {
    (false, idx, q)
  } else {
    (true, idx, q)
  }
}

///|
/// Exact 15-entry comb table flat limb index memory-safety contract (`ECDSA-007`, `C5`,
/// aligned with `libs/crypto_proof_kernels::comb_15_limb_flat_index`):
/// given `0 <= g_off && 135 <= tbl_len && g_off <= tbl_len - 135`, every entry
/// `entry_idx in [1, 15]` and limb `limb_i in [0, 8]` maps in bounds to `0 <= idx < tbl_len`.
pub fn ecdsa_ct_comb_15_limb_bound(
  g_off : Int,
  tbl_len : Int,
  entry_idx : Int,
  limb_i : Int,
) -> Int where {
  proof_require: 0 <= g_off &&
    135 <= tbl_len &&
    g_off <= tbl_len - 135 &&
    1 <= entry_idx &&
    entry_idx <= 15 &&
    0 <= limb_i &&
    limb_i < 9,
  proof_ensure: flat_idx => flat_idx == g_off + (entry_idx - 1) * 9 + limb_i &&
    0 <= flat_idx &&
    flat_idx < tbl_len,
} {
  g_off + (entry_idx - 1) * 9 + limb_i
}

///|
/// Branchless constant-time mask selection step (`ECDSA-007`, ZERO secret branches).
/// Models the per-entry linear-scan selection `cur ^ (eq_mask & (entry ^ cur))`
/// from `libs/crypto_field/fe9.mbt::fe9_table_ct_lookup_comb_pair_raw` in pure
/// overflow-free arithmetic form: `mask_bit * if_true + (1 - mask_bit) * if_false`
/// for `mask_bit in {0, 1}`. Proved under BOTH default and `--machine-int` preludes.
pub fn ecdsa_ct_mask_select_u64(
  mask_bit : UInt64,
  if_true : UInt64,
  if_false : UInt64,
) -> UInt64 where {
  proof_require: (mask_bit == 0UL || mask_bit == 1UL) &&
    0UL <= if_true &&
    0UL <= if_false,
  proof_ensure: res => if mask_bit == 1UL {
    res == if_true
  } else {
    res == if_false
  },
} {
  mask_bit * if_true + (1UL - mask_bit) * if_false
}

///|
/// Pure branchless bitwise 4-bit nibble extraction mirror matching production
/// `SecretScalar*::ct_comb_lookup` (`(limb >> shift) & 0xFUL`).
pub fn ecdsa_ct_nibble_extract_mask(limb : UInt64, shift : Int) -> UInt64 {
  (limb >> shift) & 0xFUL
}

///|
/// Pure branchless constant-time 15-entry masked comb table lookup mirror matching
/// `libs/crypto_field/fe9.mbt::fe9_table_ct_lookup_comb_pair_raw` (15 stored entries
/// `d in 1..15`, 9 limbs each, group stride `135`; entry `d = 1` loaded as default
/// and entries `d = 2..15` scanned unconditionally with full-width equality masks).
pub fn ecdsa_ct_comb_window_mask_lookup(
  nib : UInt64,
  table : FixedArray[UInt64],
  g_off : Int,
) -> FixedArray[UInt64] {
  let out = FixedArray::make(9, 0UL)
  if g_off < 0 || table.length() < 135 || g_off > table.length() - 135 {
    return out
  }
  let target = nib & 0xFUL
  for limb_i = 0; limb_i < 9; limb_i = limb_i + 1 {
    out[limb_i] = table[g_off + limb_i]
  }
  for d = 2; d <= 15; d = d + 1 {
    let diff = target ^ d.to_uint64()
    let nz_bit = (diff | (0UL - diff)) >> 63
    let eq_mask = 0UL - (1UL ^ nz_bit)
    let off = g_off + (d - 1) * 9
    for limb_i = 0; limb_i < 9; limb_i = limb_i + 1 {
      let cur = out[limb_i]
      out[limb_i] = cur ^ (eq_mask & (table[off + limb_i] ^ cur))
    }
  }
  out
}

///|
/// Bounded monotonic RFC 6979 retry-index ceiling fence (`ECDSA-012`, `FM-Q3`).
/// Matches production `libs/crypto_ecdsa/sign.mbt` loop `for retry_idx = 0; retry_idx <= max_retries`:
/// admits inclusive `0 <= retry_idx <= max_retries` (`max_retries + 1` total attempts),
/// refuses negative indices, `Int64.max_value` saturation (preventing `max_retries + 1`
/// or `retry_idx + 1` overflow), and indices strictly beyond `max_retries`.
pub fn ecdsa_retry_idx_fence_guard(
  retry_idx : Int64,
  max_retries : Int64,
) -> (Bool, Int64) where {
  proof_ensure: res => match res {
    (admitted, next_retry) =>
      if retry_idx < 0L ||
        max_retries < 0L ||
        max_retries == 9223372036854775807L ||
        retry_idx > max_retries {
        !admitted && next_retry == retry_idx
      } else {
        admitted &&
        next_retry == retry_idx + 1L &&
        next_retry > retry_idx &&
        next_retry <= max_retries + 1L
      }
  },
} {
  if retry_idx < 0L ||
    max_retries < 0L ||
    max_retries == 9223372036854775807L ||
    retry_idx > max_retries {
    (false, retry_idx)
  } else {
    (true, retry_idx + 1L)
  }
}
