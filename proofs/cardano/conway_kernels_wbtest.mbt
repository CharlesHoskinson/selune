///|
/// Boundary, overflow, and exact-semantics whitebox tests for all Cardano Conway
/// formal kernels in `proofs/cardano` (`hoskinson/selune_cardano_proofs@0.3.0`).

let i64_max : Int64 = 9223372036854775807L

let u64_max : UInt64 = 18446744073709551615UL

///|
test "conway_value_conserved_and_donation_accrual_boundaries" {
  // Exact conservation with and without donation
  assert_true(conway_value_conserved(1000L, 50L, 25L, 800L, 200L, 50L, 25L))
  assert_true(conway_value_conserved(1000L, 0L, 0L, 800L, 200L, 0L, 0L))
  assert_false(conway_value_conserved(1000L, 0L, 0L, 800L, 200L, 0L, 1L))
  // Negative inputs rejected
  assert_false(conway_value_conserved(-1L, 1L, 0L, 0L, 0L, 0L, 0L))
  assert_false(conway_value_conserved(10L, 0L, 0L, 11L, -1L, 0L, 0L))
  assert_false(conway_value_conserved(10L, 0L, 0L, 11L, 0L, 0L, -1L))
  // Int64 wraparound rejected
  assert_false(conway_value_conserved(i64_max, 1L, 0L, i64_max, 1L, 0L, 0L))
  assert_false(conway_value_conserved(i64_max, 0L, 0L, i64_max, 1L, 0L, 0L))
  assert_true(conway_value_conserved(i64_max, 0L, 0L, i64_max, 0L, 0L, 0L))

  // Phase2Invalid never increments utxosDonation; Phase2Valid accrues without overflow
  assert_eq(donation_accrual_gated(false, 100L, 500L), (true, 100L))
  assert_eq(donation_accrual_gated(false, i64_max, i64_max), (true, i64_max))
  assert_eq(donation_accrual_gated(true, 100L, 500L), (true, 600L))
  assert_eq(donation_accrual_gated(true, i64_max, 1L), (false, i64_max))
  assert_eq(donation_accrual_gated(true, -1L, 5L), (false, -1L))
  assert_eq(donation_accrual_gated(false, 10L, -1L), (false, 10L))
}

///|
test "conway_min_fee_checked_and_monotone_boundaries" {
  // Typical Conway min fee: a=155381, b=44, size=300, script=50000, ref_script=12000
  assert_eq(
    conway_min_fee_checked(155381L, 44L, 300L, 50000L, 12000L),
    (true, 230581L),
  )
  // Zero per-byte fee with huge size still succeeds without division by zero
  assert_eq(conway_min_fee_checked(100L, 0L, i64_max, 25L, 10L), (true, 135L))
  // Overflow on multiplication or addition fails closed
  assert_eq(conway_min_fee_checked(0L, 2L, i64_max, 0L, 0L), (false, 0L))
  assert_eq(conway_min_fee_checked(i64_max, 0L, 0L, 1L, 0L), (false, 0L))
  assert_eq(conway_min_fee_checked(-1L, 44L, 10L, 0L, 0L), (false, 0L))

  // Monotonicity in tx_size and ref_script_fee
  let (f1, f2) = conway_min_fee_monotone(
    155381L, 44L, 300L, 600L, 50000L, 1000L, 5000L,
  )
  assert_true(f1 <= f2)
  assert_eq(f1, 219581L)
  assert_eq(f2, 236781L)
}

///|
test "conway_collateral_sufficient_and_conservation" {
  // Exact 150% collateral threshold: fee=200000, net=300000 -> 300000*100 >= 200000*150
  assert_true(conway_collateral_sufficient(500000UL, 200000UL, 200000UL, 150UL))
  assert_false(
    conway_collateral_sufficient(499999UL, 200000UL, 200000UL, 150UL),
  )
  assert_false(conway_collateral_sufficient(100UL, 101UL, 0UL, 150UL))
  // Extreme 64-bit stress past signed Int64.max (widened arithmetic never wraps!)
  let big_fee : UInt64 = 9223372036854775800UL
  let big_net : UInt64 = 13835058055282163700UL // exact 1.5 * big_fee
  assert_true(conway_collateral_sufficient(big_net, 0UL, big_fee, 150UL))
  assert_false(conway_collateral_sufficient(big_net - 1UL, 0UL, big_fee, 150UL))
  // Bounded kernel matches exact direct product
  assert_true(
    conway_collateral_sufficient_bounded(500000UL, 200000UL, 200000UL, 150UL),
  )
  assert_false(
    conway_collateral_sufficient_bounded(499999UL, 200000UL, 200000UL, 150UL),
  )

  // Collateral Ada conservation
  assert_eq(collateral_conserves_ada(500000L, 200000L, 10000L), (true, 310000L))
  assert_eq(collateral_conserves_ada(100L, 200L, 10000L), (false, 10000L))
  assert_eq(collateral_conserves_ada(10L, 0L, i64_max), (false, i64_max))
}

///|
test "conway_rational_ratification_threshold_and_u64_overflow_witness" {
  // Zero denominator strictly rejected for positive thresholds
  assert_false(conway_meets_threshold(0UL, 0UL, 2UL, 3UL))
  assert_false(conway_meets_threshold_zero_guard(0UL, 0UL, 2UL, 3UL))
  // Explicit zero threshold accepted even at denom == 0 (when thresh_den > 0)
  assert_true(conway_meets_threshold_zero_guard(0UL, 0UL, 0UL, 1UL))
  // Invalid thresh_den == 0 or yes > denom rejected
  assert_false(conway_meets_threshold_zero_guard(0UL, 0UL, 0UL, 0UL))
  assert_false(conway_meets_threshold_zero_guard(5UL, 4UL, 1UL, 2UL))
  assert_false(conway_meets_threshold(5UL, 4UL, 1UL, 2UL))

  // Exact overflow witness at t = 2^61 - 1, yes = 2*t, denom = 3*t, thresh = 2/3
  // Note: yes * 3 = 6 * (2^61 - 1) > 2^63 - 1 (would overflow naive Int64!)
  let t : UInt64 = 2305843009213693951UL
  let yes : UInt64 = 2UL * t
  let denom : UInt64 = 3UL * t
  assert_true(conway_meets_threshold(yes, denom, 2UL, 3UL))
  assert_false(conway_meets_threshold(yes - 1UL, denom, 2UL, 3UL))
  assert_true(conway_meets_threshold_zero_guard(yes, denom, 2UL, 3UL))
  assert_false(conway_meets_threshold_zero_guard(yes - 1UL, denom, 2UL, 3UL))

  // Extreme UInt64.max stake stress (denom = u64_max, thresh = 1/1)
  assert_true(conway_meets_threshold(u64_max, u64_max, 1UL, 1UL))
  assert_false(conway_meets_threshold(u64_max - 1UL, u64_max, 1UL, 1UL))

  // Monotonicity in yes
  assert_eq(conway_meets_threshold_monotone(66UL, 67UL, 100UL, 2UL, 3UL), (false, true))
  assert_eq(conway_meets_threshold_monotone(67UL, 90UL, 100UL, 2UL, 3UL), (true, true))
  assert_eq(conway_meets_threshold_monotone(0UL, 0UL, 0UL, 0UL, 3UL), (true, true))
  assert_eq(conway_meets_threshold_monotone(0UL, 0UL, 0UL, 2UL, 3UL), (false, false))
}

///|
test "conway_epoch_reconcile_obligation_conservation" {
  // prev_deposited(1000) == new_obligations(400) + refund_paid(350) + unclaimed(250)
  // new_treasury = prev_treasury(5000) + prev_donation(120) + unclaimed(250) = 5370
  // total Ada: 1000 + 5000 + 120 = 6120 == 400 + 5370 + 350
  assert_eq(
    conway_epoch_reconcile(1000L, 5000L, 120L, 350L, 250L, 400L),
    (true, 5370L),
  )
  // Mismatched obligation deposit partition fails closed
  assert_eq(
    conway_epoch_reconcile(1000L, 5000L, 120L, 350L, 250L, 401L),
    (false, 5000L),
  )
  // Negative or overflow fails closed
  assert_eq(
    conway_epoch_reconcile(1000L, i64_max, 1L, 0L, 0L, 1000L),
    (false, i64_max),
  )
  assert_eq(conway_epoch_reconcile(-1L, 0L, 0L, 0L, 0L, 0L), (false, 0L))
}
