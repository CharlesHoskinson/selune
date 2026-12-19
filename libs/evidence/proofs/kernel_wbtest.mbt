///|
/// Executable positive and negative witness tests for the Q01 `moon prove` kernel.

///|
test "q01 kernel: 10-word verdict passing and cache-servable partition" {
  // Passing: proved (0), passed (1)
  assert_true(q01_verdict_is_passing(0))
  assert_true(q01_verdict_is_passing(1))
  // Failing: failed (2), disproved (3), counterexample (4)
  for v = 2; v <= 4; v = v + 1 {
    assert_false(q01_verdict_is_passing(v))
    assert_true(q01_verdict_is_cache_servable(v))
  }
  // Inconclusive: timeout (5), unknown (6), unsupported (7), cancelled (8), tool-error (9)
  for v = 5; v <= 9; v = v + 1 {
    assert_false(q01_verdict_is_passing(v))
    assert_false(q01_verdict_is_cache_servable(v))
  }
  // Out-of-range (e.g. NEEDS-RUN / skipped / ok)
  assert_false(q01_verdict_is_passing(-1))
  assert_false(q01_verdict_is_passing(10))
  assert_false(q01_verdict_is_cache_servable(-1))
  assert_false(q01_verdict_is_cache_servable(10))
}

///|
test "q01 kernel: no-upgrade lattice rejects every strengthening" {
  // Reflexive valid transitions allowed
  for v = 0; v <= 9; v = v + 1 {
    assert_true(q01_verdict_no_upgrade(v, v))
  }
  // Promotion to Proved or Passed from any distinct code forbidden
  assert_false(q01_verdict_no_upgrade(1, 0))
  for v = 2; v <= 9; v = v + 1 {
    assert_false(q01_verdict_no_upgrade(v, 0))
    assert_false(q01_verdict_no_upgrade(v, 1))
  }
  // Invalid codes rejected
  assert_false(q01_verdict_no_upgrade(-1, -1))
  assert_false(q01_verdict_no_upgrade(0, 10))
}

///|
test "q01 kernel: issuer role separation and stage gate rejection of evidence kind" {
  // Evidence requires registered backend-lane (0)
  assert_true(q01_issuer_authorized_for_kind(0, 0, true))
  assert_false(q01_issuer_authorized_for_kind(0, 1, true))
  assert_false(q01_issuer_authorized_for_kind(0, 0, false))
  // Gate (1) and RunOpen (2) require registered master-coordinator (1)
  assert_true(q01_issuer_authorized_for_kind(1, 1, true))
  assert_true(q01_issuer_authorized_for_kind(2, 1, true))
  assert_false(q01_issuer_authorized_for_kind(1, 0, true))
  assert_false(q01_issuer_authorized_for_kind(2, 0, true))
  assert_false(q01_issuer_authorized_for_kind(1, 1, false))
  assert_false(q01_issuer_authorized_for_kind(3, 1, true))
  // Stage gate accepts ONLY verified gate receipt from master coordinator with verified approval
  assert_true(q01_stage_gate_accepts_receipt(1, 1, true, true, true, true))
  assert_false(q01_stage_gate_accepts_receipt(0, 0, true, true, true, true))
  assert_false(q01_stage_gate_accepts_receipt(0, 1, true, true, true, true))
  assert_false(q01_stage_gate_accepts_receipt(2, 1, true, true, true, true))
  assert_false(q01_stage_gate_accepts_receipt(1, 0, true, true, true, true))
  assert_false(q01_stage_gate_accepts_receipt(1, 1, false, true, true, true))
  assert_false(q01_stage_gate_accepts_receipt(1, 1, true, false, true, true))
  assert_false(q01_stage_gate_accepts_receipt(1, 1, true, true, false, true))
  assert_false(q01_stage_gate_accepts_receipt(1, 1, true, true, true, false))
}

///|
test "q01 kernel: replay issuance, single-parent chain, and cache invalidation" {
  // Replay gate issuance
  assert_true(
    q01_gate_issuance_replay_ok(
      true, 0, true, true, true, true, true, true, 1, true,
    ),
  )
  assert_false(
    q01_gate_issuance_replay_ok(
      true, 1, true, true, true, true, true, true, 1, true,
    ),
  )
  assert_false(
    q01_gate_issuance_replay_ok(
      true, 0, false, true, true, true, true, true, 1, true,
    ),
  )
  assert_false(
    q01_gate_issuance_replay_ok(
      true, 0, true, false, true, true, true, true, 1, true,
    ),
  )
  assert_false(
    q01_gate_issuance_replay_ok(
      true, 0, true, true, false, true, true, true, 1, true,
    ),
  )
  assert_false(
    q01_gate_issuance_replay_ok(
      true, 0, true, true, true, false, true, true, 1, true,
    ),
  )
  assert_false(
    q01_gate_issuance_replay_ok(
      true, 0, true, true, true, true, false, true, 1, true,
    ),
  )
  assert_false(
    q01_gate_issuance_replay_ok(
      true, 0, true, true, true, true, true, false, 1, true,
    ),
  )
  assert_false(
    q01_gate_issuance_replay_ok(
      true, 0, true, true, true, true, true, true, 0, true,
    ),
  )
  assert_false(
    q01_gate_issuance_replay_ok(
      true, 0, true, true, true, true, true, true, 1, false,
    ),
  )
  // Single-parent chain
  assert_true(q01_single_parent_link_valid(2, 0, -1, false, false))
  assert_false(q01_single_parent_link_valid(2, 1, 2, true, false))
  assert_true(q01_single_parent_link_valid(1, 1, 2, true, false))
  assert_true(q01_single_parent_link_valid(1, 1, 1, true, false))
  assert_false(q01_single_parent_link_valid(1, 0, 2, true, false))
  assert_false(q01_single_parent_link_valid(1, 2, 1, true, false))
  assert_false(q01_single_parent_link_valid(1, 1, 0, true, false))
  assert_false(q01_single_parent_link_valid(1, 1, 1, false, false))
  assert_false(q01_single_parent_link_valid(1, 1, 1, true, true))
  assert_false(q01_single_parent_link_valid(0, 1, 1, true, false))
  // Cache hit soundness
  assert_true(q01_cache_hit_allowed(0, 2, 2, true, true, true))
  assert_false(q01_cache_hit_allowed(0, 2, 2, true, true, false))
  assert_false(q01_cache_hit_allowed(0, 2, 2, false, true, true))
  assert_false(q01_cache_hit_allowed(0, 2, 1, true, true, true))
  assert_false(q01_cache_hit_allowed(0, 2, 2, true, false, true))
  assert_false(q01_cache_hit_allowed(5, 2, 2, true, true, true))
}

///|
test "q01 kernel: pre-payload verification barrier fails closed on any missing check or unavailable reads" {
  // Positive control with declared reads > 0: all checks and read bytes present
  assert_true(q01_pre_payload_checks_ok(true, true, true, true, 2, true, true))
  // Positive control with 0 declared reads (e.g. run-open): reads_available may be false
  assert_true(q01_pre_payload_checks_ok(true, true, true, true, 0, false, false))
  // Single-premise drops (negative controls)
  assert_false(
    q01_pre_payload_checks_ok(false, true, true, true, 2, true, true),
  )
  assert_false(
    q01_pre_payload_checks_ok(true, false, true, true, 2, true, true),
  )
  assert_false(
    q01_pre_payload_checks_ok(true, true, false, true, 2, true, true),
  )
  assert_false(
    q01_pre_payload_checks_ok(true, true, true, false, 2, true, true),
  )
  // Fail-closed when reads are declared but unavailable or unverified
  assert_false(
    q01_pre_payload_checks_ok(true, true, true, true, 1, false, true),
  )
  assert_false(
    q01_pre_payload_checks_ok(true, true, true, true, 1, true, false),
  )
  assert_false(
    q01_pre_payload_checks_ok(true, true, true, true, -1, true, true),
  )
}

///|
test "q01 kernel: structured audit approval binding requires exact decision, subject, tree, digest, and round" {
  // Positive control: resolved, digest verified, decision=Approved(1), subject & tree match, round >= 1
  assert_true(q01_audit_approval_binding_ok(true, true, 1, true, true, 1))
  assert_true(q01_audit_approval_binding_ok(true, true, 1, true, true, 3))
  // Single-premise drops (negative controls)
  assert_false(q01_audit_approval_binding_ok(false, true, 1, true, true, 1))
  assert_false(q01_audit_approval_binding_ok(true, false, 1, true, true, 1))
  assert_false(q01_audit_approval_binding_ok(true, true, 0, true, true, 1))
  assert_false(q01_audit_approval_binding_ok(true, true, 2, true, true, 1))
  assert_false(q01_audit_approval_binding_ok(true, true, 3, true, true, 1))
  assert_false(q01_audit_approval_binding_ok(true, true, 4, true, true, 1))
  assert_false(q01_audit_approval_binding_ok(true, true, 1, false, true, 1))
  assert_false(q01_audit_approval_binding_ok(true, true, 1, true, false, 1))
  assert_false(q01_audit_approval_binding_ok(true, true, 1, true, true, 0))
  assert_false(q01_audit_approval_binding_ok(true, true, 1, true, true, -1))
}

///|
test "q11 kernel: SoundnessRecord kind partition, append-only history, and release gate blocker" {
  for k = 0; k <= 3; k = k + 1 {
    assert_true(q11_soundness_kind_valid(k))
  }
  assert_false(q11_soundness_kind_valid(-1))
  assert_false(q11_soundness_kind_valid(4))
  assert_true(
    q11_soundness_entry_admissible(
      0, 0, true, true, true, true, true, true, true, true, true,
    ),
  )
  assert_false(
    q11_soundness_entry_admissible(
      4, 0, true, true, true, true, true, true, true, true, true,
    ),
  )
  assert_false(
    q11_soundness_entry_admissible(
      0, 2, true, true, true, true, true, true, true, true, true,
    ),
  )
  assert_false(
    q11_soundness_entry_admissible(
      0, 0, true, true, false, true, true, true, true, true, true,
    ),
  )
  assert_false(
    q11_soundness_entry_admissible(
      0, 0, true, true, true, true, false, true, true, true, true,
    ),
  )
  assert_true(q11_soundness_history_append_only(2, 3, true, true, true))
  assert_true(q11_soundness_history_append_only(2, 2, true, true, true))
  assert_false(q11_soundness_history_append_only(3, 2, true, true, true))
  assert_false(q11_soundness_history_append_only(2, 3, true, true, false))
  assert_false(q11_soundness_history_append_only(2, 3, true, false, true))
  assert_true(q11_soundness_release_gate_allowed(true, 0))
  assert_false(q11_soundness_release_gate_allowed(true, 1))
  assert_false(q11_soundness_release_gate_allowed(false, 0))
  assert_false(q11_soundness_release_gate_allowed(true, -1))
  // W3-05: anchored mandatory soundness history gate
  assert_true(q11_soundness_anchored_gate_allowed(true, true, true, 0))
  assert_false(q11_soundness_anchored_gate_allowed(false, true, true, 0))
  assert_false(q11_soundness_anchored_gate_allowed(true, false, true, 0))
  assert_false(q11_soundness_anchored_gate_allowed(true, true, false, 0))
  assert_false(q11_soundness_anchored_gate_allowed(true, true, true, 1))
}
