///|
/// Exhaustive boundary & overflow whitebox tests for all 15 formal kernels
/// in `proofs/crypto` (`hoskinson/selune_crypto_proofs@0.3.0`).

let i64_max : Int64 = 9223372036854775807L
let i64_min : Int64 = -9223372036854775807L - 1L
let radix26 : Int64 = 67108864L
let max_limb26 : Int64 = 67108863L
let radix32_u64 : UInt64 = 4294967296UL
let max_u32_in_u64 : UInt64 = 4294967295UL

///|
test "widening_adc_and_sbb_limb26_exact_boundaries" {
  // Zero and non-carry cases
  assert_eq(widening_adc_limb26(0L, 0L, 0L), (0L, 0L))
  assert_eq(widening_adc_limb26(0L, 0L, 1L), (1L, 0L))
  assert_eq(widening_adc_limb26(max_limb26, 0L, 0L), (max_limb26, 0L))
  // Exact carry boundary
  assert_eq(widening_adc_limb26(max_limb26, 0L, 1L), (0L, 1L))
  assert_eq(widening_adc_limb26(max_limb26, 1L, 0L), (0L, 1L))
  // Max carry case: (2^26 - 1) + (2^26 - 1) + 1 = 2^27 - 1 = (2^26 - 1) + 1 * 2^26
  assert_eq(widening_adc_limb26(max_limb26, max_limb26, 1L), (max_limb26, 1L))

  // Subtract with borrow boundaries
  assert_eq(widening_sbb_limb26(0L, 0L, 0L), (0L, 0L))
  assert_eq(widening_sbb_limb26(0L, 0L, 1L), (max_limb26, 1L))
  assert_eq(widening_sbb_limb26(0L, max_limb26, 1L), (0L, 1L))
  assert_eq(widening_sbb_limb26(max_limb26, max_limb26, 0L), (0L, 0L))
  assert_eq(widening_sbb_limb26(max_limb26, max_limb26, 1L), (max_limb26, 1L))
  assert_eq(widening_sbb_limb26(radix26 - 1L, 1L, 1L), (radix26 - 3L, 0L))
}

///|
test "widening_mac_and_carry_bound_and_u32_adc" {
  // Max widening MAC: (2^26 - 1)^2 + 2*(2^26 - 1) = 2^52 - 1 = (2^26 - 1)*2^26 + (2^26 - 1)
  assert_eq(
    widening_mac_limb26(max_limb26, max_limb26, max_limb26, max_limb26),
    (max_limb26, max_limb26),
  )
  assert_eq(widening_mac_limb26(0L, 0L, 0L, 0L), (0L, 0L))
  assert_eq(widening_mac_limb26(2L, radix26 - 1L, 2L, 0L), (0L, 2L))

  // Carry normalization bound
  assert_eq(reduce_limb26_carry_bound(0L, 0L), (0L, 0L))
  assert_eq(reduce_limb26_carry_bound(max_limb26, 0L), (max_limb26, 0L))
  assert_eq(
    reduce_limb26_carry_bound(1048577L * radix26 - 1L, 1048576L),
    (max_limb26, 1048576L),
  )

  // UInt64 radix-2^32 add-with-carry
  assert_eq(widening_adc_u32_in_u64(0UL, 0UL, 0UL), (0UL, 0UL))
  assert_eq(widening_adc_u32_in_u64(max_u32_in_u64, 0UL, 1UL), (0UL, 1UL))
  assert_eq(
    widening_adc_u32_in_u64(max_u32_in_u64, max_u32_in_u64, 1UL),
    (max_u32_in_u64, 1UL),
  )
  assert_eq(radix32_u64 - 1UL, max_u32_in_u64)
}

///|
test "canonical_gas_and_weighted_credit_bounds" {
  // Exact gas charge
  assert_eq(charge_gas_exact(100L, 40L), (true, 60L))
  assert_eq(charge_gas_exact(100L, 100L), (true, 0L))
  assert_eq(charge_gas_exact(100L, 101L), (false, 100L))
  assert_eq(charge_gas_exact(0L, 0L), (true, 0L))
  assert_eq(charge_gas_exact(-1L, 0L), (false, -1L))
  assert_eq(charge_gas_exact(10L, -1L), (false, 10L))
  assert_eq(charge_gas_exact(i64_max, i64_max), (true, 0L))
  assert_eq(charge_gas_exact(i64_min, 1L), (false, i64_min))

  // Cumulative gas step (overflow-safe)
  assert_eq(admit_gas_step(i64_max, i64_max - 5L, 5L), (true, i64_max))
  assert_eq(admit_gas_step(i64_max, i64_max - 5L, 6L), (false, i64_max - 5L))
  assert_eq(admit_gas_step(i64_max, 1L, i64_max), (false, 1L))
  assert_eq(admit_gas_step(50L, 51L, 0L), (false, 51L))

  // Weighted credit reservation & release
  assert_eq(admit_weighted_credit(100L, 40L, 60L), (true, 100L))
  assert_eq(admit_weighted_credit(100L, 40L, 61L), (false, 40L))
  assert_eq(admit_weighted_credit(100L, 40L, 0L), (false, 40L))
  assert_eq(admit_weighted_credit(100L, 40L, -5L), (false, 40L))
  assert_eq(admit_weighted_credit(i64_max, i64_max - 1L, 1L), (true, i64_max))
  assert_eq(
    admit_weighted_credit(i64_max, i64_max - 1L, 2L),
    (false, i64_max - 1L),
  )

  assert_eq(release_weighted_credit(100L, 60L), (true, 40L))
  assert_eq(release_weighted_credit(100L, 100L), (true, 0L))
  assert_eq(release_weighted_credit(100L, 101L), (false, 100L))
  assert_eq(release_weighted_credit(100L, 0L), (false, 100L))
  assert_eq(release_weighted_credit(-1L, 1L), (false, -1L))

  // Canonical frame parser budget
  assert_true(admit_canonical_frame_budget(1048576, 1048576, 32, 32))
  assert_false(admit_canonical_frame_budget(1048577, 1048576, 32, 32))
  assert_false(admit_canonical_frame_budget(100, 1048576, 33, 32))
  assert_false(admit_canonical_frame_budget(-1, 1048576, 0, 32))
}

///|
test "ticket_fence_monotonicity_and_ordered_cursor_commit" {
  // Advance fence boundaries
  assert_eq(advance_ticket_fence(0L), (true, 1L))
  assert_eq(advance_ticket_fence(i64_max - 1L), (true, i64_max))
  assert_eq(advance_ticket_fence(i64_max), (false, i64_max))
  assert_eq(advance_ticket_fence(-1L), (false, -1L))
  assert_eq(advance_ticket_fence(i64_min), (false, i64_min))

  // Check ticket fence exact matching & rejections
  assert_true(check_ticket_fence(7L, 7L, 2L, 2L))
  assert_false(check_ticket_fence(6L, 7L, 2L, 2L))
  assert_false(check_ticket_fence(8L, 7L, 2L, 2L))
  assert_false(check_ticket_fence(7L, 7L, 1L, 2L))
  assert_false(check_ticket_fence(-1L, -1L, 2L, 2L))
  assert_false(check_ticket_fence(0L, 0L, -1L, -1L))

  // Stale ticket permanently fenced after advance
  assert_false(stale_ticket_rejected_after_advance(5L, 5L, 1L))
  assert_false(stale_ticket_rejected_after_advance(5L, 0L, 1L))
  assert_true(ticket_fence_chain_strict(0L, 1L, 2L))

  // Ordered commit cursor advancement
  assert_eq(admit_ordered_cursor_commit(0L, 0L, 1L, 1L), (true, 1L))
  assert_eq(admit_ordered_cursor_commit(5L, 4L, 1L, 1L), (false, 5L))
  assert_eq(admit_ordered_cursor_commit(5L, 5L, 1L, 2L), (false, 5L))
  assert_eq(admit_ordered_cursor_commit(i64_max, i64_max, 1L, 1L), (false, i64_max))
  assert_eq(admit_ordered_cursor_commit(-1L, -1L, 1L, 1L), (false, -1L))
}

///|
test "ecdsa_shift_adc_sbb_mac_matches_bitwise_shift_and_mask" {
  let vals : Array[UInt64] = [
    0UL, 1UL, 2UL, 977UL, 0xFFFFUL, 0x10000UL, 0x7FFF_FFFFUL, 0x8000_0000UL,
    0xAAAA_AAAAUL, 0x5555_5555UL, max_u32_in_u64 - 1UL, max_u32_in_u64,
  ]
  for a in vals {
    for b in vals {
      for c = 0UL; c <= 1UL; c = c + 1UL {
        // Cross-check adc against literal bitwise shift-and-mask
        let sum = a + b + c
        let exp_adc = (sum & 0xFFFF_FFFFUL, sum >> 32)
        assert_eq(ecdsa_shift_adc_u32_in_u64(a, b, c), exp_adc)

        // Cross-check sbb against literal bitwise shift-and-mask
        let diff = 0x1_0000_0000UL + a - b - c
        let exp_sbb = (diff & 0xFFFF_FFFFUL, 1UL - (diff >> 32))
        assert_eq(ecdsa_shift_sbb_u32_in_u64(a, b, c), exp_sbb)
      }
      // Cross-check mac against literal bitwise shift-and-mask (incl. max 2^64 - 1)
      for acc in [0UL, 1UL, 0xAAAA_AAAAUL, max_u32_in_u64] {
        for cin in [0UL, 1UL, 0x5555_5555UL, max_u32_in_u64] {
          let total = a * b + acc + cin
          let exp_mac = (total & 0xFFFF_FFFFUL, total >> 32)
          assert_eq(ecdsa_shift_mac_u32_in_u64(acc, a, b, cin), exp_mac)
        }
      }
    }
  }
}

///|
test "ecdsa_secp256k1_fold_carry_bound_and_guards" {
  // Exact secp256k1 Fold-2 carry bound checks up to c = 2^32 + 977 = 4294968273
  assert_eq(ecdsa_secp256k1_fold_carry_bound(0UL), (0UL, 0UL))
  assert_eq(ecdsa_secp256k1_fold_carry_bound(1UL), (4294968273UL, 0UL))
  assert_eq(
    ecdsa_secp256k1_fold_carry_bound(4294967295UL),
    (4191888079919UL, 1UL),
  )
  assert_eq(
    ecdsa_secp256k1_fold_carry_bound(4294967296UL),
    (4196183048192UL, 1UL),
  )
  assert_eq(
    ecdsa_secp256k1_fold_carry_bound(4294968273UL),
    (8392367050913UL, 1UL),
  )
  assert_eq(ecdsa_mul977_u32_split(0UL), (0UL, 0UL))
  assert_eq(ecdsa_mul977_u32_split(4294967295UL), (4294966319UL, 976UL))

  // Low-S select bound (toy n = 67, half_n = 33)
  assert_eq(ecdsa_low_s_select_bound(1L, 33L, 67L), (1L, false))
  assert_eq(ecdsa_low_s_select_bound(33L, 33L, 67L), (33L, false))
  assert_eq(ecdsa_low_s_select_bound(34L, 33L, 67L), (33L, true))
  assert_eq(ecdsa_low_s_select_bound(47L, 33L, 67L), (20L, true))
  assert_eq(ecdsa_low_s_select_bound(66L, 33L, 67L), (1L, true))

  // BIP-66 DER short-form cursor guard
  assert_eq(ecdsa_der_length_cursor_guard(70, 2, 32), (true, 34))
  assert_eq(ecdsa_der_length_cursor_guard(70, 38, 32), (true, 70))
  assert_eq(ecdsa_der_length_cursor_guard(70, 39, 32), (false, 39))
  assert_eq(ecdsa_der_length_cursor_guard(70, 2, 0), (false, 2))
  assert_eq(ecdsa_der_length_cursor_guard(200, 2, 128), (false, 2))
  assert_eq(ecdsa_der_length_cursor_guard(-1, 0, 1), (false, 0))

  // Exact 4-bit nibble decomposition (`idx + 16*q == raw_byte`) & 15-entry comb table bounds
  assert_eq(ecdsa_secp256k1_p_complement_lemma(), (977UL, 4294968273UL))
  assert_eq(ecdsa_secp256k1_fold_carry_bound(4294966319UL), (18446744073708597087UL, 0UL))
  assert_eq(ecdsa_secp256k1_fold_carry_bound(4294966320UL), (4294013744UL, 1UL))

  // 15-entry comb group (15 * 9 = 135 limbs, d = 1..15)
  let tbl : FixedArray[UInt64] = FixedArray::make(270, 0UL)
  for d = 1; d <= 15; d = d + 1 {
    let base = 135 + (d - 1) * 9
    for l = 0; l < 9; l = l + 1 {
      tbl[base + l] = 0xCAFE_0000_0000_0000UL | (d.to_uint64() * 0x100UL + l.to_uint64())
    }
  }
  for b = 0UL; b < 256UL; b = b + 1UL {
    let nib = ecdsa_ct_nibble_extract_mask(b, 0)
    let q = b >> 4
    assert_eq(ecdsa_ct_lookup_window_bound(b, 135, 270), (true, nib, q))
    let looked = ecdsa_ct_comb_window_mask_lookup(b, tbl, 135)
    let expected_d = if nib == 0UL { 1 } else { nib.to_int() }
    for l = 0; l < 9; l = l + 1 {
      let flat = ecdsa_ct_comb_15_limb_bound(135, 270, expected_d, l)
      assert_eq(looked[l], tbl[flat])
    }
  }
  assert_eq(ecdsa_ct_lookup_window_bound(255UL, 136, 270), (false, 15UL, 15UL))
  assert_eq(ecdsa_ct_lookup_window_bound(0UL, 0, 134), (false, 0UL, 0UL))
  assert_eq(ecdsa_ct_mask_select_u64(1UL, 0xFFFF_FFFF_FFFF_FFFFUL, 42UL), 0xFFFF_FFFF_FFFF_FFFFUL)
  assert_eq(ecdsa_ct_mask_select_u64(0UL, 0xFFFF_FFFF_FFFF_FFFFUL, 42UL), 42UL)
  assert_eq(ecdsa_ct_mask_select_u64(1UL, 0UL, 0xFFFF_FFFF_FFFF_FFFFUL), 0UL)
  assert_eq(ecdsa_ct_mask_select_u64(0UL, 0UL, 0xFFFF_FFFF_FFFF_FFFFUL), 0xFFFF_FFFF_FFFF_FFFFUL)

  // RFC 6979 inclusive retry-index ceiling fence (`0 <= retry_idx <= max_retries`)
  assert_eq(ecdsa_retry_idx_fence_guard(0L, 0L), (true, 1L))
  assert_eq(ecdsa_retry_idx_fence_guard(1L, 0L), (false, 1L))
  assert_eq(ecdsa_retry_idx_fence_guard(0L, 64L), (true, 1L))
  assert_eq(ecdsa_retry_idx_fence_guard(63L, 64L), (true, 64L))
  assert_eq(ecdsa_retry_idx_fence_guard(64L, 64L), (true, 65L))
  assert_eq(ecdsa_retry_idx_fence_guard(65L, 64L), (false, 65L))
  assert_eq(ecdsa_retry_idx_fence_guard(-1L, 64L), (false, -1L))
  assert_eq(ecdsa_retry_idx_fence_guard(0L, i64_max), (false, 0L))
}
