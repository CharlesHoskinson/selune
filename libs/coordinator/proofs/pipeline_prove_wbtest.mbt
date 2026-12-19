///|
test "pipeline_prove concrete boundary witnesses match dual-prelude contracts" {
  // Q13-01: strict stage order
  for s in 0..<8 {
    assert_true(q13_stage_order_valid(s, s + 1))
    if s + 2 <= 8 {
      assert_false(q13_stage_order_valid(s, s + 2))
    }
  }
  assert_false(q13_stage_order_valid(8, 8))
  assert_false(q13_stage_order_valid(3, 5))

  // Q13-02..06: gate receipt issuance
  assert_true(q13_gate_receipt_issuable(true, true, true, true, true))
  assert_false(q13_gate_receipt_issuable(false, true, true, true, true))
  assert_false(q13_gate_receipt_issuable(true, false, true, true, true))
  assert_false(q13_gate_receipt_issuable(true, true, false, true, true))
  assert_false(q13_gate_receipt_issuable(true, true, true, false, true))
  assert_false(q13_gate_receipt_issuable(true, true, true, true, false))

  // Q13-14, Q13-15, Q13-17, Q13-41, W3-09: stage advancement requires gate_advancing=true at ALL stages 1..7
  for s in 1..<=7 {
    assert_false(q13_stage_advance_allowed(s, s + 1, true, false, true, true, true))
  }
  assert_true(q13_stage_advance_allowed(0, 1, true, false, false, false, false))
  assert_true(q13_stage_advance_allowed(1, 2, true, true, false, false, false))
  assert_true(q13_stage_advance_allowed(2, 3, true, true, false, false, false))
  assert_true(q13_stage_advance_allowed(3, 4, true, true, false, false, false))
  assert_true(q13_stage_advance_allowed(4, 5, true, true, true, false, false))
  assert_false(q13_stage_advance_allowed(4, 5, true, true, false, false, false))
  assert_true(q13_stage_advance_allowed(5, 6, true, true, true, true, false))
  assert_false(q13_stage_advance_allowed(5, 6, true, true, true, false, false))
  assert_true(q13_stage_advance_allowed(6, 7, true, true, true, true, true))
  assert_false(q13_stage_advance_allowed(6, 7, true, true, true, true, false))

  // Q13-07, Q13-10, Q13-11: Stage 2 target & floor checks
  assert_eq(q13_stage2_attainable_target(3, 0, false), 3)
  assert_eq(q13_stage2_attainable_target(3, 1, true), 1)
  assert_false(q13_stage2_gate_admissible(0, 0))
  assert_false(q13_stage2_gate_admissible(1, 2))
  assert_true(q13_stage2_gate_admissible(2, 2))

  // Q13-12, Q13-13: Stage 4a done & no-speed acceptance
  assert_true(q13_stage4a_done_eligible(0, false))
  assert_false(q13_stage4a_done_eligible(1, false))
  assert_false(q13_stage4a_done_eligible(0, true))
  assert_true(q13_stage4a_candidate_accepts(3, 2, true))
  assert_false(q13_stage4a_candidate_accepts(3, 3, true))

  // Q13-17..20, Q13-42
  assert_true(q13_stage5_discharges_foreign_contracts(2, 2, true, true, true))
  assert_false(q13_stage5_discharges_foreign_contracts(2, 1, true, true, true))
  assert_true(q13_candidate_monotonic_admissible(false, false, false, false, false))
  assert_false(q13_candidate_monotonic_admissible(true, false, false, false, false))
  assert_false(q13_candidate_monotonic_admissible(false, true, false, false, false))
  assert_false(q13_candidate_monotonic_admissible(false, false, true, false, false))
  assert_false(q13_candidate_monotonic_admissible(false, false, false, true, false))
  assert_false(q13_candidate_monotonic_admissible(false, false, false, false, true))

  // Q13-22, Q13-27, Q13-29..31
  assert_true(q13_benchmark_sample_count_valid(21, 10))
  assert_false(q13_benchmark_sample_count_valid(20, 10))
  assert_false(q13_benchmark_sample_count_valid(19, 10))
  assert_false(q13_benchmark_sample_count_valid(21, 9))
  assert_true(q13_abba_selector_accepts(60000L, 20000L, 100000L, 101000L))
  assert_false(q13_abba_selector_accepts(40000L, 20000L, 100000L, 100000L))
  assert_false(q13_abba_selector_accepts(60000L, 20000L, 100000L, 103000L))

  // Q13-32..34, Q13-45..47 (E2)
  assert_eq(q13_retry_decision(1, false), 0)
  assert_eq(q13_retry_decision(1, true), 1)
  assert_eq(q13_retry_decision(2, true), 1)
  assert_eq(q13_retry_decision(3, true), 2)
  assert_eq(q13_next_checker_tool_error_streak(0, true), 1)
  assert_eq(q13_next_checker_tool_error_streak(1, true), 2)
  assert_eq(q13_next_checker_tool_error_streak(2, true), 3)
  assert_eq(q13_next_checker_tool_error_streak(2, false), 0)
  assert_false(q13_checker_fault_should_open(0))
  assert_false(q13_checker_fault_should_open(1))
  assert_false(q13_checker_fault_should_open(2))
  assert_true(q13_checker_fault_should_open(3))

  // Q13-35..37, Q13-40..43, Q13-48 (E3)
  assert_false(q13_plateau_holds(2, 3, 2))
  assert_true(q13_plateau_holds(3, 3, 3))
  assert_eq(q13_resolve_stop_trigger_code(true, true, true, true, true, true), 1)
  assert_eq(q13_resolve_stop_trigger_code(true, false, true, true, true, true), 2)
  assert_eq(q13_resolve_stop_trigger_code(true, false, false, true, false, false), 0)
  assert_eq(q13_resolve_stop_trigger_code(false, false, true, true, true, true), 3)
  assert_eq(q13_resolve_stop_trigger_code(false, false, false, false, true, true), 4)
  assert_eq(q13_resolve_stop_trigger_code(false, false, false, false, false, true), 5)
  assert_eq(q13_non_done_4a_return_stage(2, false), 5)
  assert_eq(q13_non_done_4a_return_stage(4, false), 3)
  assert_eq(q13_non_done_4a_return_stage(5, true), 2)
  assert_eq(q13_contract_digest_route(5, true), 2)
  assert_eq(q13_contract_digest_route(5, false), 5)
  assert_eq(q13_stage4b_fallback_decision(0, 1, false), 0)
  assert_eq(q13_stage4b_fallback_decision(0, 1, true), 0)
  assert_eq(q13_stage4b_fallback_decision(0, 5, true), 1)
  assert_eq(q13_stage4b_fallback_decision(2, 3, true), 2)
  assert_eq(q13_stage6_fallback_decision(5, 0, true), 0)
  assert_eq(q13_stage6_fallback_decision(7, 0, true), 1)
  assert_eq(q13_stage6_fallback_decision(7, 1, true), 2)
  assert_eq(q13_stage6_fallback_decision(7, 0, false), 3)
}
