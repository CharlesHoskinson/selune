///|
/// Whitebox tests for `hoskinson/agentic_crypto_wasm_prove_kernels`.

///|
test "widened scalar carry and range kernels satisfy boundary values" {
  let max32 = 4294967295UL
  assert_eq(
    widened_mac32_in_u64(max32, max32, max32, max32),
    18446744073709551615UL,
  )
  assert_eq(widened_add32_carry_in_u64(max32, max32, 1UL), 8589934591UL)
  assert_true(widened_384_schoolbook_index_ok(0, 0))
  assert_true(widened_384_schoolbook_index_ok(3, 7))
  assert_false(widened_384_schoolbook_index_ok(4, 0))
  assert_false(widened_384_schoolbook_index_ok(0, 8))
  assert_eq(widened_384_bit_schedule_step(383), (true, 382))
  assert_eq(widened_384_bit_schedule_step(256), (true, 255))
  assert_eq(widened_384_bit_schedule_step(0), (true, -1))
  assert_eq(widened_384_bit_schedule_step(384), (false, 384))
  assert_eq(widened_384_bit_schedule_step(-1), (false, -1))
  assert_eq(widened_scalar_range_bounds_u64(1UL, 1UL, 67UL, 100UL), 68UL)
  assert_eq(widened_scalar_range_bounds_u64(66UL, 100UL, 67UL, 100UL), 6766UL)
  assert_eq(
    widened_384_top_carry_zero(max32, max32, max32),
    18446744069414584320UL,
  )
}

///|
test "linear-memory abi layout, slice, transcript, and wipe bounds kernels" {
  assert_true(abi_layout_disjoint_and_bounded())
  assert_true(abi_region_slice_ok(0, 32, ABI_SECRET_BASE, ABI_SECRET_LEN))
  assert_false(abi_region_slice_ok(8190, 4, ABI_SECRET_BASE, ABI_SECRET_LEN))
  assert_false(abi_region_slice_ok(0, 32, 0, 4096))
  assert_true(abi_transcript_len_ok(0))
  assert_true(abi_transcript_len_ok(1048576))
  assert_false(abi_transcript_len_ok(1048577))
  assert_false(abi_transcript_len_ok(-1))
  assert_true(abi_secret_wipe_range_ok(4096, 8192))
  assert_false(abi_secret_wipe_range_ok(4096, 4096))
  assert_false(abi_secret_wipe_range_ok(0, 8192))
}

///|
test "rejection sampling, zero-share, and lifecycle kernels" {
  assert_eq(rejection_pool_draw_step(176, 32, 256), (true, 208))
  assert_eq(rejection_pool_draw_step(208, 32, 256), (true, 240))
  assert_eq(rejection_pool_draw_step(240, 32, 256), (false, 240))
  assert_eq(rejection_pool_draw_step(240, 16, 256), (true, 256))
  assert_false(r1_candidate_admitted(0UL, 0UL))
  assert_true(r1_candidate_admitted(1UL, 0UL))
  assert_true(r1_candidate_admitted(0UL, 1UL))
  assert_true(nonzero_mask_candidate_admitted(false, true))
  assert_false(nonzero_mask_candidate_admitted(true, true))
  assert_false(nonzero_mask_candidate_admitted(false, false))
  assert_eq(zero_share_from_one_based_u64(0UL, 67UL), (false, 0UL))
  assert_eq(zero_share_from_one_based_u64(1UL, 67UL), (true, 0UL))
  assert_eq(zero_share_from_one_based_u64(67UL, 67UL), (true, 66UL))
  assert_eq(zero_share_from_one_based_u64(68UL, 67UL), (false, 0UL))
  assert_eq(lifecycle_begin_transition(0), (true, 1))
  assert_eq(lifecycle_begin_transition(1), (false, 4))
  assert_eq(lifecycle_begin_transition(2), (false, 4))
  assert_eq(lifecycle_begin_transition(3), (false, 3))
  assert_eq(lifecycle_begin_transition(4), (false, 4))
  assert_eq(lifecycle_sign_check(1), 0)
  assert_eq(lifecycle_sign_check(2), -10)
  assert_eq(lifecycle_sign_check(3), -10)
  assert_eq(lifecycle_sign_check(0), -11)
  assert_eq(lifecycle_sign_check(4), -11)
}
