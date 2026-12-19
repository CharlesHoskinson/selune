///|
/// Executable positive and negative witness tests for the dual-prelude
/// `moon prove` Q04 kernel (`hoskinson/formal_bridge/proofs`).

///|
test "Q04-03 kernel: cap clamping, monotonicity, and ceiling enforcement" {
  // Quint claiming L3 clamps to L1
  assert_eq(effective_plugin_registration_cap(1, 3, false), 1)
  assert_eq(quint_plugin_effective_cap(3), 1)
  assert_eq(quint_plugin_effective_cap(2), 1)
  assert_eq(quint_plugin_effective_cap(1), 1)
  assert_eq(quint_plugin_effective_cap(0), 0)

  // Empirical claiming L2/L3 clamps to L0
  assert_eq(effective_plugin_registration_cap(0, 3, false), 0)
  assert_eq(effective_plugin_registration_cap(0, 2, false), 0)

  // lean_bv_decide (4) and moon_prove (3) claiming L3 clamp to L2
  assert_eq(effective_plugin_registration_cap(4, 3, false), 2)
  assert_eq(effective_plugin_registration_cap(3, 3, false), 2)

  // SMT/BMC (2) bounded clamps to L1, exhaustive clamps to L2
  assert_eq(effective_plugin_registration_cap(2, 3, false), 1)
  assert_eq(effective_plugin_registration_cap(2, 3, true), 2)

  // Strict Lean (5) reaches L3 iff strict audit passes
  assert_eq(core_backend_cap_rank(5, true, true, true), 3)
  assert_eq(core_backend_cap_rank(5, true, false, true), 0)

  // Monotonicity witness
  assert_true(clamp_plugin_max_monotonic(1, 1, 3, 2))
  assert_true(clamp_plugin_max_monotonic(0, 0, 3, 3))

  // Runtime receipt cap check
  assert_true(receipt_level_within_cap(1, 1))
  assert_false(receipt_level_within_cap(2, 1))
}

///|
test "Q04-07 kernel: Backend interface allows only evidence from backend-lane" {
  assert_true(backend_receipt_kind_allowed(0, 0))
  assert_false(backend_receipt_kind_allowed(1, 0)) // gate prohibited
  assert_false(backend_receipt_kind_allowed(2, 0)) // run-open prohibited
  assert_false(backend_receipt_kind_allowed(0, 1)) // coordinator role prohibited
  assert_false(backend_receipt_kind_allowed(1, 1))
}

///|
test "Q04-06 & Q04-08 kernel: NEEDS-RUN and dirty-tree release rejections" {
  // Clean evidence receipt passes both stage and release gates
  assert_true(
    gate_check_passes_kernel(true, false, 0, 0, 1, true, true, true, 0, 0),
  )
  // NEEDS-RUN never passes
  assert_false(
    gate_check_passes_kernel(false, true, 0, 0, 1, true, true, false, 0, 0),
  )
  assert_false(
    gate_check_passes_kernel(true, true, 0, 0, 0, true, true, false, 0, 0),
  )
  // Gate receipt kind rejected
  assert_false(
    gate_check_passes_kernel(true, false, 1, 0, 0, true, true, false, 0, 0),
  )
  // Inconclusive verdicts (timeout=5, unknown=6, unsupported=7, cancelled=8, tool-error=9) never pass
  assert_false(
    gate_check_passes_kernel(true, false, 0, 0, 5, true, true, false, 0, 0),
  )
  assert_false(
    gate_check_passes_kernel(true, false, 0, 0, 6, true, true, false, 0, 0),
  )
  assert_false(
    gate_check_passes_kernel(true, false, 0, 0, 9, true, true, false, 0, 0),
  )
  // Dirty tree rejected at release gate
  assert_true(release_gate_clean_tree_kernel(0, 0))
  assert_false(release_gate_clean_tree_kernel(1, 0))
  assert_false(release_gate_clean_tree_kernel(0, 1))
  assert_false(release_gate_clean_tree_kernel(-1, 0))
  assert_false(
    gate_check_passes_kernel(true, false, 0, 0, 1, true, true, true, 1, 0),
  )
  assert_false(
    gate_check_passes_kernel(true, false, 0, 0, 1, true, true, true, 0, 2),
  )
  // Aggregate gate fails closed on any non-zero fault or zero checks
  assert_true(stage_gate_aggregate_passes_kernel(2, 2, 0, 0, 0, 0, 0))
  assert_false(stage_gate_aggregate_passes_kernel(0, 0, 0, 0, 0, 0, 0))
  assert_false(stage_gate_aggregate_passes_kernel(2, 1, 1, 0, 0, 0, 0))
  assert_false(stage_gate_aggregate_passes_kernel(2, 1, 0, 0, 1, 0, 0))
  assert_false(stage_gate_aggregate_passes_kernel(2, 1, 0, 0, 0, 1, 0))
  assert_false(stage_gate_aggregate_passes_kernel(2, 1, 0, 0, 0, 0, 1))
}

///|
test "W2-01 kernel: per-run effective cap recomputes from plan mode, recorded mode, exhaustive fields, and audited goals" {
  // CBMC (family 2): bounded plan or missing exhaustive fields -> cap is L1 (1), NEVER L2
  assert_eq(effective_run_cap_rank(2, 2, 2, false, false, false, false, 2, 2), 1)
  assert_eq(effective_run_cap_rank(2, 2, 3, true, false, false, false, 2, 2), 1)
  assert_eq(effective_run_cap_rank(2, 3, 2, true, false, false, false, 2, 2), 1)
  assert_eq(effective_run_cap_rank(2, 3, 3, false, false, false, false, 2, 2), 1)
  // CBMC exhaustive with all three true -> L2 (2), bounded by plugin_max and core_cap
  assert_eq(effective_run_cap_rank(2, 3, 3, true, false, false, false, 2, 2), 2)
  assert_eq(effective_run_cap_rank(2, 3, 3, true, false, false, false, 1, 2), 1)
  // Strict Lean (family 5): missing strict audit or empty audited goals -> L0 (0)
  assert_eq(effective_run_cap_rank(5, 3, 3, false, false, true, false, 3, 3), 0)
  assert_eq(effective_run_cap_rank(5, 3, 3, false, true, false, false, 3, 3), 0)
  // Strict Lean with strict audit + non-empty audited goals -> L3 (3), bounded by plugin_max
  assert_eq(effective_run_cap_rank(5, 3, 3, false, true, true, false, 3, 3), 3)
  assert_eq(effective_run_cap_rank(5, 3, 3, false, true, true, false, 2, 3), 2)
  // lean_bv_decide (family 4): requires bv_audit_passed && audited_goals_nonempty, NEVER L3
  assert_eq(effective_run_cap_rank(4, 3, 3, false, false, false, true, 3, 2), 0)
  assert_eq(effective_run_cap_rank(4, 3, 3, false, false, true, false, 3, 2), 0)
  assert_eq(effective_run_cap_rank(4, 3, 3, false, false, true, true, 3, 2), 2)

  // W2-02 / Q04-08: dirty request paired with clean receipt rejected at release gate
  assert_true(release_gate_request_and_receipt_clean_kernel(0, 0, 0, 0))
  assert_false(release_gate_request_and_receipt_clean_kernel(1, 0, 0, 0))
  assert_false(release_gate_request_and_receipt_clean_kernel(0, 1, 0, 0))
  assert_false(release_gate_request_and_receipt_clean_kernel(0, 0, 1, 0))
  assert_false(release_gate_request_and_receipt_clean_kernel(0, 0, 0, 1))
}
