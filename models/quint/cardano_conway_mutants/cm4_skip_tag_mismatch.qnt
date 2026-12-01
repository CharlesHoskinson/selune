// Mutant CM4: Accept Phase2Invalid transaction (isValidTag == false) even when
// the script verification hook returned pass (scriptHookPass == true).
// Expected failure target: `invValidationTagChecked`.

module cardano_conway_cm4 {
  import cardano_conway_core(
    MUT_REFUND_CURRENT_PARAM = false,
    MUT_OMIT_PRUNED_DEPOSIT = false,
    MUT_PHASE2_INVALID_GOV_LEAK = false,
    MUT_SKIP_TAG_MISMATCH = true,
    MUT_ZERO_DENOM_CROSS_MUL = false,
    MUT_OMIT_DELAYING_LOCK = false,
    MUT_SORT_TIES_BY_ID = false,
    MUT_DELETE_REF_INPUTS = false
  ).* from "../cardano_conway_core"

  run cm4ViolatesValidationTagCheckedTest =
    init
      .then(applyPhase2InvalidTx(4, false, true))
      .expect(not(invValidationTagChecked) and invGlobalAdaConserved)
}
