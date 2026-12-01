///|
/// Boundary, overflow, and exact-semantics whitebox tests for canonical proved
/// Cardano Conway kernels (`hoskinson/selune_cardano_conway/kernels`).

///|
let i64_max : Int64 = 9223372036854775807L

///|
let u64_max : UInt64 = 18446744073709551615UL

///|
test "kernels_value_conserved_and_donation_accrual_boundaries" {
  assert_true(conway_value_conserved(1000L, 50L, 25L, 800L, 200L, 50L, 25L))
  assert_true(conway_value_conserved(1000L, 0L, 0L, 800L, 200L, 0L, 0L))
  assert_false(conway_value_conserved(1000L, 0L, 0L, 800L, 200L, 0L, 1L))
  assert_false(conway_value_conserved(-1L, 1L, 0L, 0L, 0L, 0L, 0L))
  assert_false(conway_value_conserved(i64_max, 1L, 0L, i64_max, 1L, 0L, 0L))
  assert_true(conway_value_conserved(i64_max, 0L, 0L, i64_max, 0L, 0L, 0L))
  assert_eq(donation_accrual_gated(false, 100L, 500L), (true, 100L))
  assert_eq(donation_accrual_gated(true, 100L, 500L), (true, 600L))
  assert_eq(donation_accrual_gated(true, i64_max, 1L), (false, i64_max))
}

///|
test "kernels_min_fee_collateral_threshold_and_epoch_reconcile" {
  assert_eq(
    conway_min_fee_checked(155381L, 44L, 300L, 50000L, 12000L),
    (true, 230581L),
  )
  assert_eq(conway_min_fee_checked(0L, 2L, i64_max, 0L, 0L), (false, 0L))
  assert_true(conway_collateral_sufficient(500000UL, 200000UL, 200000UL, 150UL))
  assert_false(conway_collateral_sufficient(499999UL, 200000UL, 200000UL, 150UL))
  assert_eq(collateral_conserves_ada(500000L, 200000L, 10000L), (true, 310000L))
  let t : UInt64 = 2305843009213693951UL
  assert_true(conway_meets_threshold_zero_guard(2UL * t, 3UL * t, 2UL, 3UL))
  assert_false(conway_meets_threshold_zero_guard(2UL * t - 1UL, 3UL * t, 2UL, 3UL))
  assert_true(conway_meets_threshold_zero_guard(0UL, 0UL, 0UL, 1UL))
  assert_false(conway_meets_threshold_zero_guard(0UL, 0UL, 2UL, 3UL))
  assert_true(conway_meets_threshold(u64_max, u64_max, 1UL, 1UL))
  assert_eq(
    conway_epoch_reconcile(1000L, 5000L, 120L, 350L, 250L, 400L),
    (true, 5370L),
  )
}
