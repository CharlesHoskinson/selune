///|
/// Whitebox tests for `libs/crypto_jasmin/rewrite_gate/proofs/` dual-prelude kernels.

///|
test "q12_rewrite_gate_decision: missing obs always NEEDS-RUN, all ok Accepted, else Rejected" {
  assert_eq(
    q12_rewrite_gate_decision(
      0, true, true, true, true, true, true, true, true, true, true, true,
    ),
    GATE_CODE_ACCEPTED,
  )
  assert_eq(
    q12_rewrite_gate_decision(
      1, true, true, true, true, true, true, true, true, true, true, true,
    ),
    GATE_CODE_NEEDS_RUN,
  )
  assert_eq(
    q12_rewrite_gate_decision(
      2, false, true, true, true, false, true, true, true, true, true, true,
    ),
    GATE_CODE_NEEDS_RUN,
  )
  assert_eq(
    q12_rewrite_gate_decision(
      0, false, true, true, true, true, true, true, true, true, true, true,
    ),
    GATE_CODE_REJECTED,
  )
}

///|
test "q12 kernels: extract, equiv, obs, slh, flags, repro, new-instr, feedback, ro, ref, pin, aarch64" {
  assert_true(
    q12_jasmin2ec_extract_admissible(
      true, true, true, true, 1, true, 0, true, 2, true, 0, true, true, true,
      true, true,
    ),
  )
  assert_false(
    q12_jasmin2ec_extract_admissible(
      true, false, true, true, 1, true, 0, true, 2, true, 0, true, true, true,
      true, true,
    ),
  )
  assert_false(
    q12_jasmin2ec_extract_admissible(
      true, true, true, true, 1, true, 0, true, 0, true, 0, true, true, true,
      true, true,
    ),
  )
  assert_false(
    q12_jasmin2ec_extract_admissible(
      true, true, true, true, 1, true, 0, true, 2, true, 0, true, true, true,
      false, true,
    ),
  )
  assert_false(
    q12_jasmin2ec_extract_admissible(
      true, true, true, true, 1, true, 0, true, 2, true, 0, true, true, true,
      true, false,
    ),
  )
  assert_true(
    q12_easycrypt_equiv_admissible(
      true, true, true, true, true, 2, true, 0, true, 3, true, 0, true, true, true,
      true, true, true, true, true, true,
    ),
  )
  assert_false(
    q12_easycrypt_equiv_admissible(
      false, true, true, true, true, 2, true, 0, true, 3, true, 0, true, true, true,
      true, true, true, true, true, true,
    ),
  )
  assert_false(
    q12_easycrypt_equiv_admissible(
      true, true, true, true, true, 1, true, 0, true, 3, true, 0, true, true, true,
      true, true, true, true, true, true,
    ),
  )
  assert_false(
    q12_easycrypt_equiv_admissible(
      true, true, true, true, false, 2, true, 0, true, 3, true, 0, true, true, true,
      true, true, true, true, true, true,
    ),
  )
  assert_false(
    q12_easycrypt_equiv_admissible(
      true, true, true, true, true, 2, true, 0, true, 0, true, 0, true, true, true,
      true, true, true, true, true, true,
    ),
  )
  assert_false(
    q12_easycrypt_equiv_admissible(
      true, true, true, true, true, 2, true, 0, true, 3, true, 0, true, true, true,
      true, true, true, false, true, true,
    ),
  )
  assert_false(
    q12_easycrypt_equiv_admissible(
      true, true, true, true, true, 2, true, 0, true, 3, true, 0, true, true, true,
      true, true, true, true, false, true,
    ),
  )
  assert_false(
    q12_easycrypt_equiv_admissible(
      true, true, true, true, true, 2, true, 0, true, 3, true, 0, true, true, true,
      true, true, true, true, true, false,
    ),
  )
  assert_true(
    q12_observation_admissible(
      true, true, true, true, 1, 1, true, 0, true, 1, true, 0, true, true, true,
    ),
  )
  assert_false(
    q12_observation_admissible(
      true, true, true, true, 0, 1, true, 0, true, 1, true, 0, true, true, true,
    ),
  )
  assert_false(
    q12_observation_admissible(
      true, true, true, true, 1, 1, true, 0, true, 0, true, 0, true, true, true,
    ),
  )
  assert_false(
    q12_observation_admissible(
      true, false, true, true, 1, 1, true, 0, true, 1, true, 0, true, true, true,
    ),
  )
  assert_false(
    q12_observation_admissible(
      true, true, true, true, 1, 1, true, 0, false, 1, true, 0, true, true, true,
    ),
  )
  assert_false(
    q12_observation_admissible(
      true, true, true, true, 1, 1, true, 0, true, 1, true, 0, true, false, true,
    ),
  )
  assert_false(
    q12_observation_admissible(
      true, true, true, true, 1, 1, true, 0, true, 1, true, 0, true, true, false,
    ),
  )
  assert_true(q12_slh_preserved(0, 0, true))
  assert_false(q12_slh_preserved(0, 0, false))
  assert_false(q12_slh_preserved(1, 0, true))
  assert_false(q12_slh_preserved(0, 1, true))
  assert_true(
    q12_flags_and_stack_zero_admissible(true, true, true, true, true, true),
  )
  assert_false(
    q12_flags_and_stack_zero_admissible(true, false, true, true, true, true),
  )
  assert_false(
    q12_flags_and_stack_zero_admissible(true, true, true, true, false, true),
  )
  assert_false(
    q12_flags_and_stack_zero_admissible(true, true, true, true, true, false),
  )
  assert_true(
    q12_build_obs_admissible(
      true, true, true, true, true, 0, true, 2, true, 0, true, true, true, true,
      true, true, true, true, true,
    ),
  )
  assert_false(
    q12_build_obs_admissible(
      true, true, true, true, true, 0, true, 0, true, 0, true, true, true, true,
      true, true, true, true, true,
    ),
  )
  assert_false(
    q12_build_obs_admissible(
      true, true, true, true, true, 0, true, 2, true, 0, true, true, true, true,
      true, true, true, false, true,
    ),
  )
  assert_false(
    q12_build_obs_admissible(
      true, true, true, true, true, 0, true, 2, true, 0, true, true, true, true,
      true, true, true, true, false,
    ),
  )
  assert_true(
    q12_reproducible_build_admissible(
      true, true, true, true, true, true, true, true, true, true,
    ),
  )
  assert_false(
    q12_reproducible_build_admissible(
      true, true, false, true, true, true, true, true, true, true,
    ),
  )
  assert_false(
    q12_reproducible_build_admissible(
      true, true, true, true, true, true, true, false, true, true,
    ),
  )
  assert_true(q12_new_instructions_admissible(true, 0, false, false, 0))
  assert_false(q12_new_instructions_admissible(false, 0, false, false, 0))
  assert_false(q12_new_instructions_admissible(true, 1, false, false, 1))
  assert_false(q12_new_instructions_admissible(true, 1, true, true, 1))
  assert_true(q12_new_instructions_admissible(true, 1, true, true, 0))
  assert_true(
    q12_feedback_admissible(false, true, true, true, true, true, true, true),
  )
  assert_false(
    q12_feedback_admissible(false, true, true, false, true, true, true, true),
  )
  assert_false(
    q12_feedback_admissible(false, true, true, true, false, true, true, true),
  )
  assert_false(
    q12_feedback_admissible(false, true, true, true, true, false, true, true),
  )
  assert_false(
    q12_feedback_admissible(false, true, true, true, true, true, true, false),
  )
  assert_false(
    q12_feedback_admissible(true, false, true, true, true, true, true, true),
  )
  assert_true(
    q12_feedback_admissible(true, false, false, false, false, false, false, false),
  )
  assert_true(q12_checker_cell_ro_ok(true, false, 0, 0, true))
  assert_false(q12_checker_cell_ro_ok(true, false, 128, 0, true))
  assert_false(q12_checker_cell_ro_ok(true, false, 0, 0, false))
  assert_true(q12_reference_digests_ok(true, true, true, true, true, true))
  assert_false(q12_reference_digests_ok(true, true, false, true, true, true))
  assert_true(q12_lane_arch_and_jasminc_ok(true, true, true, true, true))
  assert_false(q12_lane_arch_and_jasminc_ok(false, true, true, true, true))
  assert_true(q12_aarch64_entry_admissible(true, 0, false))
  assert_true(q12_aarch64_entry_admissible(true, 1, false))
  assert_false(q12_aarch64_entry_admissible(true, 2, false))
  assert_false(q12_aarch64_entry_admissible(true, 3, false))
  assert_false(q12_aarch64_entry_admissible(true, 1, true))
  assert_true(q12_aarch64_entry_admissible(false, 2, true))
  assert_true(q12_log_outcome_admissible(true, 1, 0, true, true, true))
  assert_false(q12_log_outcome_admissible(false, 1, 0, true, true, true))
  assert_false(q12_log_outcome_admissible(true, 0, 0, true, true, true))
  assert_false(q12_log_outcome_admissible(true, 2, 0, true, true, true))
  assert_false(q12_log_outcome_admissible(true, -1, 0, true, true, true))
  assert_false(q12_log_outcome_admissible(true, 1, 1, true, true, true))
  assert_false(q12_log_outcome_admissible(true, 1, -1, true, true, true))
  assert_false(q12_log_outcome_admissible(true, 1, 0, false, true, true))
  assert_false(q12_log_outcome_admissible(true, 1, 0, true, false, true))
  assert_false(q12_log_outcome_admissible(true, 1, 0, true, true, false))
}
