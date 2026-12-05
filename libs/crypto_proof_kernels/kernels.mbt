///|
/// In-place `moon prove` verified cryptographic guard kernels
/// (`hoskinson/agentic_crypto_proof_kernels@0.3.0`).
///
/// Designed for direct import and invocation by production packages:
/// - `libs/crypto_codec` (`decode_der_uint256_at` DER short-form length & cursor guards)
/// - `libs/crypto_ecdsa` and `libs/crypto_field` (unified inclusive RFC 6979 retry fence `A6`)
/// - `libs/crypto_field` (`secp256k1` / `P-256` low-S selection & 15-entry comb table bounds)
///
/// Every exported function is bitwise-free (`ZERO &`, `ZERO >>`), division-free,
/// modulo-free, and discharges under BOTH the default prelude and
/// `prelude_proof_machine_int` with ZERO `proof_axiomatized` assumptions.

///|
/// Maximum short-form ASN.1 DER length (`0x7F = 127`; lengths `>= 0x80` are non-minimal).
pub const DER_SHORT_FORM_MAX_LEN : Int = 127

///|
/// Canonical inclusive RFC 6979 retry ceiling (`0 <= retry_idx <= 16`, 17 attempts max).
pub const RFC6979_CANONICAL_MAX_RETRIES : Int = 16

///|
/// Number of precomputed nonzero comb entries per group (`d in 1..15`).
pub const COMB_15_ENTRIES_PER_GROUP : Int = 15

///|
/// Number of 29-bit limbs per `Fe9` field element (`limb_i in 0..8`).
pub const COMB_15_LIMBS_PER_ENTRY : Int = 9

///|
/// Flat `UInt64` limb stride per 15-entry comb group (`15 * 9 = 135`).
pub const COMB_15_GROUP_STRIDE : Int = 135

///|
/// Upper bound on `Fe9Table` group/slot counts matching `FE9_TABLE_MAX_COUNT`.
pub const COMB_15_TABLE_MAX_GROUPS : Int = 65536

// ============================================================================
// 1. Strict BIP-66 ASN.1 DER Short-Form Length & Cursor Guards (libs/crypto_codec)
// ============================================================================

///|
/// Overflow-safe DER 2-byte TLV header check (`pos + 2 <= end_pos`).
/// Checks `end_pos - pos >= 2` before adding so `pos + 2` never overflows signed 32-bit `Int`.
pub fn der_header_bounds_ok(pos : Int, end_pos : Int) -> Bool where {
  proof_ensure: ok => if pos < 0 || end_pos < pos || end_pos - pos < 2 {
    !ok
  } else {
    ok && 0 <= pos && pos + 2 <= end_pos && pos + 2 > pos
  },
} {
  if pos < 0 || end_pos < pos || end_pos - pos < 2 {
    false
  } else {
    true
  }
}

///|
/// Strict BIP-66 DER `INTEGER` payload bounds guard for `decode_der_uint256_at`.
/// Rejects `int_len <= 0`, non-minimal long-form `int_len >= 0x80` (`128`),
/// negative `val_start`, inverted `end_pos < val_start`, and payload overrun
/// `int_len > end_pos - val_start` (subtract-before-add prevents signed `Int` overflow).
pub fn der_uint256_bounds_ok(
  int_len : Int,
  val_start : Int,
  end_pos : Int,
) -> Bool where {
  proof_ensure: ok => if int_len <= 0 ||
    int_len >= 128 ||
    val_start < 0 ||
    end_pos < val_start ||
    int_len > end_pos - val_start {
    !ok
  } else {
    ok &&
    1 <= int_len &&
    int_len < 128 &&
    0 <= val_start &&
    val_start + int_len <= end_pos &&
    val_start + int_len > val_start
  },
} {
  if int_len <= 0 ||
    int_len >= 128 ||
    val_start < 0 ||
    end_pos < val_start ||
    int_len > end_pos - val_start {
    false
  } else {
    true
  }
}

///|
/// Checked BIP-66 DER `INTEGER` cursor advance paired with `der_uint256_bounds_ok`.
/// Returns `(true, val_start + int_len)` when bounds hold and `(false, val_start)` otherwise.
pub fn der_uint256_advance_cursor(
  int_len : Int,
  val_start : Int,
  end_pos : Int,
) -> (Bool, Int) where {
  proof_ensure: res => match res {
    (ok, next_pos) =>
      if int_len <= 0 ||
        int_len >= 128 ||
        val_start < 0 ||
        end_pos < val_start ||
        int_len > end_pos - val_start {
        !ok && next_pos == val_start
      } else {
        ok &&
        next_pos == val_start + int_len &&
        next_pos > val_start &&
        next_pos <= end_pos &&
        next_pos - val_start == int_len
      }
  },
} {
  if der_uint256_bounds_ok(int_len, val_start, end_pos) {
    (true, val_start + int_len)
  } else {
    (false, val_start)
  }
}

// ============================================================================
// 2. Unified Inclusive RFC 6979 Retry Fence (A6: sign.mbt, rfc6979.mbt, secret_rfc6979.mbt)
// ============================================================================

///|
/// Canonical inclusive RFC 6979 retry admission predicate (`A6`).
/// Admits `0 <= retry_idx <= max_retries` (for `0 <= max_retries < Int.max_value`),
/// guaranteeing `retry_idx == max_retries` is allowed and `retry_idx == max_retries + 1`
/// is rejected without overflow.
pub fn rfc6979_retry_allowed(retry_idx : Int, max_retries : Int) -> Bool where {
  proof_ensure: ok => (if retry_idx < 0 ||
    max_retries < 0 ||
    max_retries >= 2147483647 ||
    retry_idx > max_retries {
    !ok
  } else {
    ok && 0 <= retry_idx && retry_idx <= max_retries && max_retries < 2147483647
  }) &&
    (if 0 <= max_retries && max_retries < 2147483647 && retry_idx == max_retries {
      ok
    } else {
      true
    }) &&
    (if 0 <= max_retries &&
      max_retries < 2147483647 &&
      retry_idx == max_retries + 1 {
      !ok
    } else {
      true
    }),
} {
  if retry_idx < 0 ||
    max_retries < 0 ||
    max_retries >= 2147483647 ||
    retry_idx > max_retries {
    false
  } else {
    true
  }
}

///|
/// Canonical inclusive RFC 6979 retry exhaustion predicate (`A6`).
/// Returns `false` at the inclusive ceiling `retry_idx == max_retries` and `true`
/// strictly beyond (`retry_idx > max_retries`, including `retry_idx == max_retries + 1`)
/// or when `max_retries < 0`.
pub fn rfc6979_retry_exhausted(
  retry_idx : Int,
  max_retries : Int,
) -> Bool where {
  proof_ensure: exhausted => (if max_retries < 0 || retry_idx > max_retries {
    exhausted
  } else {
    !exhausted && retry_idx <= max_retries && 0 <= max_retries
  }) &&
    (if 0 <= max_retries && max_retries < 2147483647 && retry_idx == max_retries {
      !exhausted
    } else {
      true
    }) &&
    (if 0 <= max_retries &&
      max_retries < 2147483647 &&
      retry_idx == max_retries + 1 {
      exhausted
    } else {
      true
    }),
} {
  max_retries < 0 || retry_idx > max_retries
}

///|
/// Overflow-safe monotonic RFC 6979 retry advance using the canonical inclusive fence (`A6`).
/// Returns `(true, retry_idx + 1)` when `rfc6979_retry_allowed(retry_idx, max_retries)` holds,
/// and `(false, retry_idx)` otherwise.
pub fn rfc6979_retry_step(
  retry_idx : Int,
  max_retries : Int,
) -> (Bool, Int) where {
  proof_ensure: res => match res {
    (admitted, next_retry) =>
      if retry_idx < 0 ||
        max_retries < 0 ||
        max_retries >= 2147483647 ||
        retry_idx > max_retries {
        !admitted && next_retry == retry_idx
      } else {
        admitted &&
        next_retry == retry_idx + 1 &&
        next_retry > retry_idx &&
        next_retry <= max_retries + 1
      }
  },
} {
  if rfc6979_retry_allowed(retry_idx, max_retries) {
    (true, retry_idx + 1)
  } else {
    (false, retry_idx)
  }
}

///|
/// Clamp a caller-supplied retry limit into `[0, hard_cap]` (with `hard_cap < Int.max_value`).
pub fn rfc6979_clamp_max_retries(requested : Int, hard_cap : Int) -> Int where {
  proof_require: 0 <= hard_cap && hard_cap < 2147483647,
  proof_ensure: res => 0 <= res &&
    res <= hard_cap &&
    res < 2147483647 &&
    (if requested < 0 {
      res == 0
    } else if requested > hard_cap {
      res == hard_cap
    } else {
      res == requested
    }),
} {
  if requested < 0 {
    0
  } else if requested > hard_cap {
    hard_cap
  } else {
    requested
  }
}

// ============================================================================
// 3. Low-S Selection on Comparison Result (libs/crypto_field/{secp256k1,p256}.mbt)
// ============================================================================

///|
/// Branchless arithmetic low-S `Int` limb selector on comparison bit `cmp_gt_half_n in {0, 1}`.
/// Proves exact functional equality `if cmp_gt_half_n == 1 { negated_limb } else { raw_limb }`.
pub fn low_s_select_limb(
  cmp_gt_half_n : Int,
  raw_limb : Int,
  negated_limb : Int,
) -> Int where {
  proof_require: cmp_gt_half_n == 0 || cmp_gt_half_n == 1,
  proof_ensure: res => res ==
    (if cmp_gt_half_n == 1 { negated_limb } else { raw_limb }) &&
    (if cmp_gt_half_n == 1 { res == negated_limb } else { res == raw_limb }),
} {
  cmp_gt_half_n * negated_limb + (1 - cmp_gt_half_n) * raw_limb
}

///|
/// Branchless arithmetic low-S `UInt64` limb selector on comparison bit `cmp_gt_half_n in {0, 1}`.
/// Zero secret branches; exact functional equality for all 64-bit limbs.
pub fn low_s_select_u64_limb(
  cmp_gt_half_n : UInt64,
  raw_limb : UInt64,
  negated_limb : UInt64,
) -> UInt64 where {
  proof_require: (cmp_gt_half_n == 0UL || cmp_gt_half_n == 1UL) &&
    0UL <= raw_limb &&
    0UL <= negated_limb,
  proof_ensure: res => if cmp_gt_half_n == 1UL {
    res == negated_limb
  } else {
    res == raw_limb
  },
} {
  cmp_gt_half_n * negated_limb + (1UL - cmp_gt_half_n) * raw_limb
}

///|
/// Exact functional predicate confirming whether a non-zero scalar with `s > floor(n / 2)`
/// requires low-S negation (`res == is_gt_half_n`).
pub fn low_s_needs_negation(is_gt_half_n : Bool) -> Bool where {
  proof_ensure: res => res == is_gt_half_n,
} {
  is_gt_half_n
}

///|
/// Exact functional predicate confirming whether a non-zero scalar is already canonical low-S
/// (`s <= floor(n / 2)`, i.e. `res == !is_gt_half_n`).
pub fn low_s_is_canonical(is_gt_half_n : Bool) -> Bool where {
  proof_ensure: res => res == !is_gt_half_n,
} {
  !is_gt_half_n
}

// ============================================================================
// 4. 15-Entry Comb Table Bounds (libs/crypto_field/fe9.mbt::fe9_table_ct_lookup_comb_pair_raw)
// ============================================================================

///|
/// Exact flat-array bounds guard for a 15-entry `Fe9` comb group (`15 * 9 = 135` limbs).
/// Checks `g_off <= tbl_len - 135` before adding so `g_off + 135 <= tbl_len` never overflows.
pub fn comb_table_15_offset_in_bounds(g_off : Int, tbl_len : Int) -> Bool where {
  proof_ensure: ok => if g_off < 0 || tbl_len < 135 || g_off > tbl_len - 135 {
    !ok
  } else {
    ok && 0 <= g_off && 135 <= tbl_len && g_off + 135 <= tbl_len
  },
} {
  if g_off < 0 || tbl_len < 135 || g_off > tbl_len - 135 {
    false
  } else {
    true
  }
}

///|
/// Exact entry-index validator for the real 15-entry comb table (`entry_idx in [1, 15]`).
/// Explicitly pins both endpoints (`entry_idx == 1` and `entry_idx == 15` accepted;
/// `entry_idx == 0` and `entry_idx == 16` rejected) so dropping entry 15 fails `moon prove`.
pub fn comb_15_entry_index_ok(entry_idx : Int) -> Bool where {
  proof_ensure: ok => (if entry_idx < 1 || entry_idx > 15 {
    !ok
  } else {
    ok &&
    1 <= entry_idx &&
    entry_idx <= 15 &&
    0 <= (entry_idx - 1) * 9 &&
    (entry_idx - 1) * 9 + 8 < 135
  }) &&
    (if entry_idx == 1 || entry_idx == 15 { ok } else { true }) &&
    (if entry_idx == 0 || entry_idx == 16 { !ok } else { true }),
} {
  entry_idx >= 1 && entry_idx <= 15
}

///|
/// Full group-level comb table guard matching `fe9_table_ct_lookup_comb_pair_raw`
/// (`group_idx in [0, 65535]`, `(group_idx + 1) * 15 <= slot_count <= 65536`,
/// `g_off = group_idx * 135`, and `g_off + 135 <= tbl_len`).
pub fn comb_15_group_bounds_ok(
  group_idx : Int,
  slot_count : Int,
  tbl_len : Int,
) -> (Bool, Int) where {
  proof_ensure: res => match res {
    (ok, g_off) =>
      if group_idx < 0 ||
        group_idx >= 65536 ||
        slot_count < 0 ||
        slot_count > 65536 ||
        (group_idx + 1) * 15 > slot_count ||
        tbl_len < 135 ||
        group_idx * 135 > tbl_len - 135 {
        !ok && g_off == 0
      } else {
        ok &&
        g_off == group_idx * 135 &&
        0 <= g_off &&
        g_off + 135 <= tbl_len &&
        (group_idx + 1) * 15 <= slot_count
      }
  },
} {
  if group_idx < 0 ||
    group_idx >= 65536 ||
    slot_count < 0 ||
    slot_count > 65536 {
    (false, 0)
  } else {
    let needed_slots = (group_idx + 1) * 15
    if needed_slots > slot_count {
      (false, 0)
    } else {
      let g_off = group_idx * 135
      if comb_table_15_offset_in_bounds(g_off, tbl_len) {
        (true, g_off)
      } else {
        (false, 0)
      }
    }
  }
}

///|
/// Exact flat limb index `g_off + (entry_idx - 1) * 9 + limb_i` memory-safety proof
/// for every `unsafe_get` in `fe9_table_ct_lookup_comb_pair_raw`:
/// given `comb_table_15_offset_in_bounds(g_off, tbl_len)`, `entry_idx in [1, 15]`,
/// and `limb_i in [0, 8]`, proves `0 <= idx < tbl_len`.
pub fn comb_15_limb_flat_index(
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
  proof_ensure: idx => idx == g_off + (entry_idx - 1) * 9 + limb_i &&
    0 <= idx &&
    idx < tbl_len,
} {
  g_off + (entry_idx - 1) * 9 + limb_i
}
