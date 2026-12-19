///|
/// Runtime boundary tests and non-vacuity witness/drop controls for the Q02 proof kernel.

///|
test "Q02 proof kernel: 9-test closure ordering and Erratum E1 precedence" {
  // Test 1 (blocked) preempts everything
  assert_eq(
    classify_formal_closure_code(
      true, true, false, true, true, false, false, true, 2,
    ),
    0,
  )
  // Test 2 (assumed) preempts open/owed/stale/not-audited
  assert_eq(
    classify_formal_closure_code(
      false, true, false, true, true, false, false, true, 2,
    ),
    1,
  )
  // Test 3 (open: zero bindings)
  assert_eq(
    classify_formal_closure_code(
      false, false, false, true, true, false, false, true, 2,
    ),
    2,
  )
  // Test 4 (binding owed) preempts Test 5 (stale) and Test 6 (not-audited) (Erratum E1 / Q02-57)
  assert_eq(
    classify_formal_closure_code(
      false, false, true, true, true, false, false, true, 2,
    ),
    3,
  )
  // Test 5 (stale-source) preempts Test 6 (not-audited) (Erratum E1 / Q02-58)
  assert_eq(
    classify_formal_closure_code(
      false, false, true, false, true, false, false, true, 2,
    ),
    4,
  )
  // Test 6 (not-audited) when tests 1-5 fall through and no current receipt (Q02-05)
  assert_eq(
    classify_formal_closure_code(
      false, false, true, false, false, false, false, true, 2,
    ),
    5,
  )
  // Test 7 (failed) when receipt outside accept set (Q02-04)
  assert_eq(
    classify_formal_closure_code(
      false, false, true, false, false, true, false, true, 2,
    ),
    6,
  )
  // Test 8 (dependency owed)
  assert_eq(
    classify_formal_closure_code(
      false, false, true, false, false, true, true, true, 2,
    ),
    3,
  )
  // Test 9 (closed targets: 0->proved(7), 1->refuted(8), 2->model-proved(9), 3->implementation-proved(10))
  assert_eq(
    classify_formal_closure_code(
      false, false, true, false, false, true, true, false, 0,
    ),
    7,
  )
  assert_eq(
    classify_formal_closure_code(
      false, false, true, false, false, true, true, false, 1,
    ),
    8,
  )
  assert_eq(
    classify_formal_closure_code(
      false, false, true, false, false, true, true, false, 2,
    ),
    9,
  )
  assert_eq(
    classify_formal_closure_code(
      false, false, true, false, false, true, true, false, 3,
    ),
    10,
  )
}

///|
test "Q02 proof kernel: eligibility, backend caps, exclusions, monotonicity, satisfaction" {
  // Unclosed codes 0..6 => L0 (0); closed codes 7..10 => L3 (3)
  for c in 0..<=6 {
    assert_eq(closure_eligibility_rank(c), 0)
  }
  for c in 7..<=10 {
    assert_eq(closure_eligibility_rank(c), 3)
  }
  // Backend caps
  assert_eq(backend_cap_rank(5, false, false, false, true, false), 3)
  assert_eq(backend_cap_rank(5, false, false, false, false, false), 0)
  assert_eq(backend_cap_rank(4, false, false, false, true, true), 2)
  assert_eq(backend_cap_rank(4, false, false, false, true, false), 0)
  assert_eq(backend_cap_rank(3, false, false, false, false, false), 2)
  assert_eq(backend_cap_rank(2, true, true, true, false, false), 2)
  assert_eq(backend_cap_rank(2, false, true, true, false, false), 1)
  assert_eq(backend_cap_rank(2, true, false, true, false, false), 1)
  assert_eq(backend_cap_rank(2, true, true, false, false, false), 1)
  assert_eq(backend_cap_rank(1, false, false, false, false, false), 1)
  assert_eq(backend_cap_rank(0, true, true, true, true, true), 0)

  // Exclusions fire before positive levels
  assert_eq(compute_evidence_level_rank(true, false, false, 9, 3, 3), 0)
  assert_eq(compute_evidence_level_rank(false, true, false, 9, 3, 3), 0)
  assert_eq(compute_evidence_level_rank(false, false, true, 10, 3, 3), 0)
  // Zero eligibility cannot upgrade
  assert_eq(compute_evidence_level_rank(false, false, false, 3, 3, 3), 0)
  assert_eq(compute_evidence_level_rank(false, false, false, 6, 3, 3), 0)
  // Exact min formula on closed rows
  assert_eq(compute_evidence_level_rank(false, false, false, 10, 3, 3), 3)
  assert_eq(compute_evidence_level_rank(false, false, false, 10, 2, 3), 2)
  assert_eq(compute_evidence_level_rank(false, false, false, 9, 3, 1), 1)
  // Monotonicity & neutral USES floor
  assert_eq(neutral_uses_floor_rank(), 3)
  assert_eq(combine_uses_floor_rank(3, 2), 2)
  assert_true(evidence_level_monotonic(0, 2, 1, 3, 3, 2))
  // Plain USES & USES ANY qualification reject refuted (8)
  assert_true(plain_uses_edge_closed_kernel(7))
  assert_false(plain_uses_edge_closed_kernel(8))
  assert_true(plain_uses_edge_closed_kernel(9))
  assert_true(plain_uses_edge_closed_kernel(10))
  assert_true(uses_any_member_qualifies_kernel(9, true))
  assert_false(uses_any_member_qualifies_kernel(9, false))
  assert_false(uses_any_member_qualifies_kernel(8, true))
  // Obligation satisfaction & required observations
  assert_false(obligation_is_satisfied_kernel(6, false, true, 0, 0, 0))
  assert_false(obligation_is_satisfied_kernel(8, false, true, 3, 1, 1))
  assert_true(obligation_is_satisfied_kernel(8, true, true, 3, 2, 1))
  assert_true(obligation_is_satisfied_kernel(10, false, true, 2, 2, 1))
  assert_false(obligation_is_satisfied_kernel(10, false, true, 1, 1, 2))
  assert_true(required_observation_passes_kernel(true, true))
  assert_false(required_observation_passes_kernel(true, false))
  assert_false(required_observation_passes_kernel(false, true))
}
