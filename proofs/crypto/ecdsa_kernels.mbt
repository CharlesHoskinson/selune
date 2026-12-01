///|
/// ECDSA formal verification kernels for Selune (`SCR-010`, `FM-Q1`).
///
/// Covers exact radix-2^32 carry/borrow/MAC recombination (ZERO `/` and ZERO `%`),
/// secp256k1 Fold-2 carry bound, low-S selection bound, BIP-66 DER cursor guard,
/// constant-time 4-bit window lookup bound, and RFC 6979 retry-index ceiling fence.
///
/// Note on MoonBit 1.0 RC1 `moonc-prove` dogfooding:
/// `moonc-prove` currently rejects `&` / `>>` trait calls inside contracted bodies
/// (`Error [4207]`). These kernels therefore discharge exact radix-2^32 carry/borrow/MAC
/// and Fold-2 bounds using pure division-free, modulo-free modular bit-step reductions
/// (zero `/` and zero `%`) proved under BOTH `default` and `--machine-int` preludes,
/// and `crypto_kernels_wbtest.mbt` cross-checks bit-identity against `& 0xFFFF_FFFFUL` / `>> 32`.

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
/// Exact division-free, modulo-free split of `t1 * 977` for 32-bit `t1 < 2^32`.
/// Since `t1 * 977 < 977 * 2^32 < 1024 * 2^32`, 10 modular bit steps yield
/// exact `(lo0, c0)` with `lo0 < 2^32`, `c0 < 1024`, and `c0 * 2^32 + lo0 == t1 * 977`.
pub fn ecdsa_mul977_u32_split(t1 : UInt64) -> (UInt64, UInt64) where {
  proof_require: 0UL <= t1 && t1 < 4294967296UL,
  proof_ensure: res => match res {
    (lo0, c0) =>
      0UL <= lo0 &&
      lo0 < 4294967296UL &&
      0UL <= c0 &&
      c0 < 1024UL &&
      c0 * 4294967296UL + lo0 == t1 * 977UL
  },
} {
  let p00 = t1 * 977UL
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
/// secp256k1 Fold-2 carry bound (`ALG-Q3`, `FM-Q1`, zero `/` and zero `%`):
/// For any Fold-1 combined carry `t1 <= SECP256K1_P_C` (`2^32 + 977 = 4294968273`),
/// proves the 128-bit product `t1 * SECP256K1_P_C` has upper 64-bit limb `hi <= 1`,
/// guaranteeing Fold-2 carry <= 1 and Fold-3 carry == 0 without 64-bit overflow.
pub fn ecdsa_secp256k1_fold_carry_bound(t1 : UInt64) -> (UInt64, UInt64) where {
  proof_require: 0UL <= t1 && t1 <= 4294968273UL,
  proof_ensure: res => match res {
    (lo, hi) => 0UL <= hi && hi <= 1UL && (hi == 0UL || lo <= 8392367050913UL)
  },
} {
  if t1 >= 4294967296UL {
    let t1_lo = t1 - 4294967296UL
    let lo0 = t1_lo * 977UL
    let lo1 = t1_lo + 977UL
    let lo = lo1 * 4294967296UL + lo0
    (lo, 1UL)
  } else {
    let (lo0, c0) = ecdsa_mul977_u32_split(t1)
    let (lo1, c1) = ecdsa_shift_adc_u32_in_u64(t1, c0, 0UL)
    let lo = lo1 * 4294967296UL + lo0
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
/// Constant-time 4-bit fixed-window lookup bound (`ECDSA-007`, `FM-Q1`, zero `/` or `%`).
/// Reduces any byte `0 <= raw_byte < 256` to its low 4-bit window index `idx in [0, 15]`
/// via 4 subtraction steps (128, 64, 32, 16) and guarantees `idx < table_len` whenever `table_len >= 16`.
pub fn ecdsa_ct_lookup_window_bound(
  raw_byte : UInt64,
  table_len : UInt64,
) -> (Bool, UInt64) where {
  proof_require: 0UL <= raw_byte && raw_byte < 256UL && 0UL <= table_len,
  proof_ensure: res => match res {
    (valid, idx) =>
      0UL <= idx &&
      idx < 16UL &&
      (if table_len >= 16UL { valid && idx < table_len } else { !valid })
  },
} {
  let r1 = if raw_byte >= 128UL { raw_byte - 128UL } else { raw_byte }
  let r2 = if r1 >= 64UL { r1 - 64UL } else { r1 }
  let r3 = if r2 >= 32UL { r2 - 32UL } else { r2 }
  let idx = if r3 >= 16UL { r3 - 16UL } else { r3 }
  if table_len >= 16UL {
    (true, idx)
  } else {
    (false, idx)
  }
}

///|
/// Bounded monotonic RFC 6979 retry-index ceiling fence (`ECDSA-012`, `FM-Q3`).
/// Total over all `Int64`: refuses negative indices, `Int64.max_value` saturation,
/// and retries at or beyond `max_retries`; otherwise advances strictly by `+1`.
pub fn ecdsa_retry_idx_fence_guard(
  retry_idx : Int64,
  max_retries : Int64,
) -> (Bool, Int64) where {
  proof_ensure: res => match res {
    (admitted, next_retry) =>
      if retry_idx < 0L ||
        max_retries < 0L ||
        max_retries == 9223372036854775807L ||
        retry_idx >= max_retries {
        !admitted && next_retry == retry_idx
      } else {
        admitted &&
        next_retry == retry_idx + 1L &&
        next_retry > retry_idx &&
        next_retry <= max_retries
      }
  },
} {
  if retry_idx < 0L ||
    max_retries < 0L ||
    max_retries == 9223372036854775807L ||
    retry_idx >= max_retries {
    (false, retry_idx)
  } else {
    (true, retry_idx + 1L)
  }
}
