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
