///|
/// Boundary and overflow whitebox tests for `hoskinson/agentic_crypto_proof_kernels`.

let int_max : Int = 2147483647
let int_min : Int = -2147483647 - 1

///|
test "der_uint256_bounds_and_advance_cursor" {
  assert_true(der_header_bounds_ok(0, 2))
  assert_false(der_header_bounds_ok(1, 2))
  assert_false(der_header_bounds_ok(-1, 10))
  assert_false(der_header_bounds_ok(int_max, int_max))
  assert_true(der_header_bounds_ok(int_max - 2, int_max))

  assert_true(der_uint256_bounds_ok(32, 2, 34))
  assert_true(der_uint256_bounds_ok(1, 0, 1))
  assert_true(der_uint256_bounds_ok(127, 0, 127))
  assert_false(der_uint256_bounds_ok(0, 2, 34))
  assert_false(der_uint256_bounds_ok(-1, 2, 34))
  assert_false(der_uint256_bounds_ok(128, 0, 200))
  assert_false(der_uint256_bounds_ok(32, 3, 34))
  assert_false(der_uint256_bounds_ok(1, -1, 10))
  assert_false(der_uint256_bounds_ok(1, 10, 5))
  assert_false(der_uint256_bounds_ok(10, int_max - 5, int_max))

  assert_eq(der_uint256_advance_cursor(32, 2, 70), (true, 34))
  assert_eq(der_uint256_advance_cursor(32, 38, 70), (true, 70))
  assert_eq(der_uint256_advance_cursor(32, 39, 70), (false, 39))
  assert_eq(der_uint256_advance_cursor(128, 2, 200), (false, 2))
  assert_eq(der_uint256_advance_cursor(0, 2, 70), (false, 2))
}

///|
test "rfc6979_unified_inclusive_retry_fence" {
  // Canonical inclusive ceiling: 0..=16 allowed (17 attempts), 17 rejected
  assert_true(rfc6979_retry_allowed(0, RFC6979_CANONICAL_MAX_RETRIES))
  assert_true(rfc6979_retry_allowed(16, RFC6979_CANONICAL_MAX_RETRIES))
  assert_false(rfc6979_retry_allowed(17, RFC6979_CANONICAL_MAX_RETRIES))
  assert_false(rfc6979_retry_allowed(-1, RFC6979_CANONICAL_MAX_RETRIES))
  assert_false(rfc6979_retry_allowed(0, -1))
  assert_false(rfc6979_retry_allowed(0, int_max))
  assert_true(rfc6979_retry_allowed(0, 0))
  assert_false(rfc6979_retry_allowed(1, 0))

  // Exhausted matches strict > max_retries
  assert_false(rfc6979_retry_exhausted(0, 16))
  assert_false(rfc6979_retry_exhausted(16, 16))
  assert_true(rfc6979_retry_exhausted(17, 16))
  assert_true(rfc6979_retry_exhausted(0, -1))
  assert_false(rfc6979_retry_exhausted(0, 0))
  assert_true(rfc6979_retry_exhausted(1, 0))

  // Step & clamp
  assert_eq(rfc6979_retry_step(0, 16), (true, 1))
  assert_eq(rfc6979_retry_step(16, 16), (true, 17))
  assert_eq(rfc6979_retry_step(17, 16), (false, 17))
  assert_eq(rfc6979_retry_step(-1, 16), (false, -1))
  assert_eq(rfc6979_clamp_max_retries(-5, 16), 0)
  assert_eq(rfc6979_clamp_max_retries(0, 16), 0)
  assert_eq(rfc6979_clamp_max_retries(7, 16), 7)
  assert_eq(rfc6979_clamp_max_retries(99, 16), 16)
}

///|
test "low_s_select_limb_and_predicates" {
  assert_eq(low_s_select_limb(0, 42, -99), 42)
  assert_eq(low_s_select_limb(1, 42, -99), -99)
  assert_eq(low_s_select_limb(0, int_min, int_max), int_min)
  assert_eq(low_s_select_limb(1, int_min, int_max), int_max)

  assert_eq(
    low_s_select_u64_limb(0UL, 0xFFFF_FFFF_FFFF_FFFFUL, 123UL),
    0xFFFF_FFFF_FFFF_FFFFUL,
  )
  assert_eq(
    low_s_select_u64_limb(1UL, 0xFFFF_FFFF_FFFF_FFFFUL, 123UL),
    123UL,
  )
  assert_eq(
    low_s_select_u64_limb(1UL, 0UL, 0xFFFF_FFFF_FFFF_FFFFUL),
    0xFFFF_FFFF_FFFF_FFFFUL,
  )
  assert_eq(low_s_select_u64_limb(0UL, 0UL, 0xFFFF_FFFF_FFFF_FFFFUL), 0UL)

  assert_true(low_s_needs_negation(true))
  assert_false(low_s_needs_negation(false))
  assert_false(low_s_is_canonical(true))
  assert_true(low_s_is_canonical(false))
}

///|
test "comb_15_table_bounds_and_flat_index" {
  assert_true(comb_table_15_offset_in_bounds(0, 135))
  assert_true(comb_table_15_offset_in_bounds(135, 270))
  assert_false(comb_table_15_offset_in_bounds(1, 135))
  assert_false(comb_table_15_offset_in_bounds(0, 134))
  assert_false(comb_table_15_offset_in_bounds(-1, 270))
  assert_false(comb_table_15_offset_in_bounds(int_max, int_max))
  assert_true(comb_table_15_offset_in_bounds(int_max - 135, int_max))

  assert_false(comb_15_entry_index_ok(0))
  for d = 1; d <= 15; d = d + 1 {
    assert_true(comb_15_entry_index_ok(d))
  }
  assert_false(comb_15_entry_index_ok(16))
  assert_false(comb_15_entry_index_ok(-1))

  // 64 groups * 15 slots = 960 slots, 8640 limbs (standard 4-bit comb table)
  assert_eq(comb_15_group_bounds_ok(0, 960, 8640), (true, 0))
  assert_eq(comb_15_group_bounds_ok(63, 960, 8640), (true, 8505))
  assert_eq(comb_15_group_bounds_ok(64, 960, 8640), (false, 0))
  assert_eq(comb_15_group_bounds_ok(63, 960, 8639), (false, 0))
  assert_eq(comb_15_group_bounds_ok(-1, 960, 8640), (false, 0))

  // Exhaustive limb flat index check for group 63
  for d = 1; d <= 15; d = d + 1 {
    for l = 0; l < 9; l = l + 1 {
      let idx = comb_15_limb_flat_index(8505, 8640, d, l)
      assert_true(idx >= 8505 && idx < 8640)
    }
  }
}
