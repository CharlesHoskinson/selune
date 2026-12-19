///|
/// Dual-prelude `moon prove` verified Q13 hill-climb policy kernel
/// (`hoskinson/agentic_policy/proofs`, `Q13-18`, `Q13-19`, `Q13-20`, `Q13-42`).
pub fn q13_policy_hill_climb_admissible(
  verdict_regressed : Bool,
  level_regressed : Bool,
  added_axiom : Bool,
  security_gate_failed : Bool,
  contract_digest_changed : Bool,
) -> Bool where {
  proof_ensure: res => {
    (if verdict_regressed { !res } else { true }) &&
    (if level_regressed { !res } else { true }) &&
    (if added_axiom { !res } else { true }) &&
    (if security_gate_failed { !res } else { true }) &&
    (if contract_digest_changed { !res } else { true }) &&
    res ==
    (
      !verdict_regressed &&
      !level_regressed &&
      !added_axiom &&
      !security_gate_failed &&
      !contract_digest_changed
    )
  },
} {
  !verdict_regressed &&
  !level_regressed &&
  !added_axiom &&
  !security_gate_failed &&
  !contract_digest_changed
}

///|
test "q13 policy proof kernel witnesses" {
  assert_true(q13_policy_hill_climb_admissible(false, false, false, false, false))
  assert_false(q13_policy_hill_climb_admissible(true, false, false, false, false))
  assert_false(q13_policy_hill_climb_admissible(false, true, false, false, false))
  assert_false(q13_policy_hill_climb_admissible(false, false, true, false, false))
  assert_false(q13_policy_hill_climb_admissible(false, false, false, true, false))
  assert_false(q13_policy_hill_climb_admissible(false, false, false, false, true))
}
