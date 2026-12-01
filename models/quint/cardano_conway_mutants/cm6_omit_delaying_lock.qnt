// Mutant CM6: Omit the delaying-action lock so two delaying actions enact within a single epoch.
// Expected failure target: `invSingleDelayingAction`.

module cardano_conway_cm6 {
  import cardano_conway_core(
    MUT_REFUND_CURRENT_PARAM = false,
    MUT_OMIT_PRUNED_DEPOSIT = false,
    MUT_PHASE2_INVALID_GOV_LEAK = false,
    MUT_SKIP_TAG_MISMATCH = false,
    MUT_ZERO_DENOM_CROSS_MUL = false,
    MUT_OMIT_DELAYING_LOCK = true,
    MUT_SORT_TIES_BY_ID = false,
    MUT_DELETE_REF_INPUTS = false
  ).* from "../cardano_conway_core"

  run cm6ViolatesSingleDelayingActionTest =
    init
      .then(applyValidTx(2, PURE_REF_TXIN, "none", "propose", 20, KIND_NEW_CONSTITUTION, false, 0, false))
      .then(applyValidTx(3, PURE_REF_TXIN, "none", "propose", 10, KIND_UPDATE_COMMITTEE, false, 0, false))
      .then(epochRatifyEnact)
      .expect(not(invSingleDelayingAction) and invGlobalAdaConserved)
}
