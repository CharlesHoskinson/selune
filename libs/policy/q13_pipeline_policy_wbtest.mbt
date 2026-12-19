///|
test "Q13-18, Q13-19, Q13-20, Q13-42 policy checks enforce monotonicity, axioms, security gates, and contract digests" {
  let inc_v : Array[(String, AuditEvidence)] = [("R1", Proved), ("R2", Passed)]
  let inc_l : Array[(String, Int32)] = [("R1", 3), ("R2", 2)]
  let inc_ax = ["propext"]
  let sec_ok : Array[(String, AuditEvidence)] = [("ct-check", Passed)]
  let dig_ok = [("C1", "sha256:111")]

  // Positive control: monotonic, subset axioms, passed security, unchanged digests
  let d_ok = evaluate_q13_hill_climb_policy(
    incumbent_verdicts=inc_v,
    candidate_verdicts=[("R1", Proved), ("R2", Proved)],
    incumbent_levels=inc_l,
    candidate_levels=[("R1", 3), ("R2", 2)],
    incumbent_axioms=inc_ax,
    candidate_axioms=[],
    security_gates=sec_ok,
    sealed_contract_digests=dig_ok,
    candidate_contract_digests=dig_ok,
  )
  assert_true(d_ok.allowed)
  assert_false(d_ok.return_to_stage2)

  // Q13-18 negative: verdict regression (Proved -> Unknown) & level regression (2 -> 1)
  let d_reg = evaluate_q13_hill_climb_policy(
    incumbent_verdicts=inc_v,
    candidate_verdicts=[("R1", Unknown), ("R2", Passed)],
    incumbent_levels=inc_l,
    candidate_levels=[("R1", 3), ("R2", 1)],
    incumbent_axioms=inc_ax,
    candidate_axioms=inc_ax,
    security_gates=sec_ok,
    sealed_contract_digests=dig_ok,
    candidate_contract_digests=dig_ok,
  )
  assert_false(d_reg.allowed)
  assert_true(d_reg.verdict_regressed)
  assert_true(d_reg.level_regressed)

  // Q13-19 negative: added axiom rejected
  let d_ax = evaluate_q13_hill_climb_policy(
    incumbent_verdicts=inc_v,
    candidate_verdicts=inc_v,
    incumbent_levels=inc_l,
    candidate_levels=inc_l,
    incumbent_axioms=inc_ax,
    candidate_axioms=["propext", "bad_axiom"],
    security_gates=sec_ok,
    sealed_contract_digests=dig_ok,
    candidate_contract_digests=dig_ok,
  )
  assert_false(d_ax.allowed)
  assert_true(d_ax.added_axiom)

  // Q13-20 negative: failed security gate rejected
  let d_sec = evaluate_q13_hill_climb_policy(
    incumbent_verdicts=inc_v,
    candidate_verdicts=inc_v,
    incumbent_levels=inc_l,
    candidate_levels=inc_l,
    incumbent_axioms=inc_ax,
    candidate_axioms=inc_ax,
    security_gates=[("ct-check", Failed)],
    sealed_contract_digests=dig_ok,
    candidate_contract_digests=dig_ok,
  )
  assert_false(d_sec.allowed)
  assert_true(d_sec.security_gate_failed)

  // Q13-42 negative: changed contract digest rejects & signals return to Stage 2
  let d_dig = evaluate_q13_hill_climb_policy(
    incumbent_verdicts=inc_v,
    candidate_verdicts=inc_v,
    incumbent_levels=inc_l,
    candidate_levels=inc_l,
    incumbent_axioms=inc_ax,
    candidate_axioms=inc_ax,
    security_gates=sec_ok,
    sealed_contract_digests=dig_ok,
    candidate_contract_digests=[("C1", "sha256:222")],
  )
  assert_false(d_dig.allowed)
  assert_true(d_dig.contract_digest_changed)
  assert_true(d_dig.return_to_stage2)
}
