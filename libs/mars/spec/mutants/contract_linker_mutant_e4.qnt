// Single-fault mutant 1 for Q11 contract_linker (Erratum E4 violation):
// Evaluates `unknown` BEFORE checking failed `GIVEN` premises on active paths!
// MUST be killed ([violation]) by `inv_q11_e4_failed_precedence` / `inv_all`.
module contract_linker_mutant_e4 {
  pure val BACKENDS = Set("lean", "moon_prove", "easycrypt", "quint", "cbmc")
  pure val GIVEN_STATES = Set("satisfied", "owed_unlisted", "failed", "authorized_assumption")
  pure val OBLIGATION_STATES = Set("satisfied", "owed", "failed")
  pure val GROUP_STATES = Set("discharged_ok", "undischarged_mixed", "undischarged_all_failed")

  var violated_e4_failed_masked: bool

  action init = {
    violated_e4_failed_masked' = false
  }

  action step = {
    nondet ob_state = OBLIGATION_STATES.oneOf()
    nondet given_state = GIVEN_STATES.oneOf()
    nondet grp_state = GROUP_STATES.oneOf()

    val has_unsat_ob = (ob_state == "owed") or (grp_state == "undischarged_mixed") or (grp_state == "undischarged_all_failed")
    val has_unlisted_given = (given_state == "owed_unlisted")
    val active_failed = (ob_state == "failed") or (given_state == "failed")
    val all_grp_failed = (grp_state == "undischarged_all_failed")

    // PLANTED MUTANT FAULT (Erratum E4): checks unknown BEFORE failed!
    val verdict =
      if (has_unsat_ob or has_unlisted_given)
        "unknown"
      else if (active_failed or all_grp_failed)
        "failed"
      else
        "passed"

    val v_e4_masked = (given_state == "failed") and (verdict != "failed")
    val next_v = violated_e4_failed_masked or v_e4_masked
    violated_e4_failed_masked' = next_v
  }

  val inv_q11_e4_failed_precedence = not(violated_e4_failed_masked)
}
