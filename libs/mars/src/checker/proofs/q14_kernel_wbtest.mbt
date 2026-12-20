///|
/// Whitebox unit tests for the Q14 dual-prelude `moon prove` kernel functions.

///|
test "Q14 proofs kernel: freeze gate, path credit, closure, clean-install, stages, and EasyCrypt spec" {
  // Q14-01 & Q14-02 (canonical 121-ID anchor + git object match)
  assert_true(
    q14_min_set_digest_admissible(
      true, true, 121, true, true, true, true, true, true, true, true, true,
      true,
    ),
  )
  // Unapproved digest mismatch
  assert_false(
    q14_min_set_digest_admissible(
      true, true, 121, true, true, true, true, false, false, true, true, true,
      true,
    ),
  )
  // Joint substitution: file/run-open/expected agree, but NOT canonical anchor or count != 121
  assert_false(
    q14_min_set_digest_admissible(
      true, true, 1, true, true, true, true, true, true, false, false, false,
      true,
    ),
  )
  assert_false(
    q14_min_set_digest_admissible(
      true, true, 121, true, true, true, true, true, true, true, true, true,
      false,
    ),
  )
  assert_false(
    q14_min_set_digest_admissible(
      false, true, 121, true, true, true, true, true, true, true, true, true,
      true,
    ),
  )

  // Q14-03
  assert_true(q14_plan_completeness_admissible(121, 0))
  assert_false(q14_plan_completeness_admissible(121, 1))
  assert_false(q14_plan_completeness_admissible(1, 0))
  assert_false(q14_plan_completeness_admissible(0, 0))

  // Q14-04
  assert_true(q14_receipts_on_tree_admissible(121, 121, 0, 0, true, true))
  assert_false(q14_receipts_on_tree_admissible(1, 1, 0, 0, true, true))
  assert_false(q14_receipts_on_tree_admissible(121, 120, 1, 0, true, true))
  assert_false(q14_receipts_on_tree_admissible(121, 121, 0, 1, true, true))

  // Q14-05
  assert_true(q14_path_credit_admissible(false, false, false, true, true, true))
  assert_false(q14_path_credit_admissible(true, false, false, true, true, true))
  assert_false(q14_path_credit_admissible(false, true, false, true, true, true))
  assert_false(q14_path_credit_admissible(false, false, true, true, true, true))

  // Q14-11
  assert_true(q14_core_closure_admissible(10, 0, 0, 0))
  assert_false(q14_core_closure_admissible(9, 0, 0, 0))
  assert_false(q14_core_closure_admissible(1, 0, 0, 0))
  assert_false(q14_core_closure_admissible(10, 1, 0, 0))
  assert_false(q14_core_closure_admissible(10, 0, 1, 0))
  assert_false(q14_core_closure_admissible(10, 0, 0, 1))
  assert_false(q14_core_closure_admissible(0, 0, 0, 0))

  // Q14-06
  assert_true(q14_clean_install_admissible(true, true, true, 0))
  assert_false(q14_clean_install_admissible(true, true, false, 0))
  assert_false(q14_clean_install_admissible(true, false, true, 0))
  assert_false(q14_clean_install_admissible(true, true, true, 1))

  // Q14-07
  assert_true(
    q14_crypto_pack_six_stages_admissible(
      true, true, true, true, true, true, true, true, true, true, true, true, true,
      true, true, true,
    ),
  )
  assert_false(
    q14_crypto_pack_six_stages_admissible(
      true, true, true, true, true, true, true, true, true, true, true, true, false,
      true, true, true,
    ),
  )
  assert_false(
    q14_crypto_pack_six_stages_admissible(
      true, true, true, true, true, true, true, true, true, true, true, true, true,
      true, false, true,
    ),
  )

  // Q14-08
  assert_true(
    q14_noncrypto_stages1to4_admissible(true, true, true, true, true, true, true),
  )
  assert_false(
    q14_noncrypto_stages1to4_admissible(
      false, true, true, true, true, true, true,
    ),
  )

  // Q14-10
  assert_true(
    non_crypto_stage5_easycrypt_spec_ok(true, true, true, true, true, true),
  )
  assert_false(
    non_crypto_stage5_easycrypt_spec_ok(true, false, false, false, false, true),
  )
  assert_false(
    non_crypto_stage5_easycrypt_spec_ok(true, true, true, true, true, false),
  )
}
