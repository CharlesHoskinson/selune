// Mutant CM7: Sort equal-priority proposals by ascending GovActionId instead of
// preserving insertion order (`List` / OMap tie-break order).
// Expected failure target: `invInsertionOrderTies`.

module cardano_conway_cm7 {
  import cardano_conway_core(
    MUT_REFUND_CURRENT_PARAM = false,
    MUT_OMIT_PRUNED_DEPOSIT = false,
    MUT_PHASE2_INVALID_GOV_LEAK = false,
    MUT_SKIP_TAG_MISMATCH = false,
    MUT_ZERO_DENOM_CROSS_MUL = false,
    MUT_OMIT_DELAYING_LOCK = false,
    MUT_SORT_TIES_BY_ID = true,
    MUT_DELETE_REF_INPUTS = false
  ).* from "../cardano_conway_core"

  run cm7ViolatesInsertionOrderTiesTest =
    init
      .then(applyValidTx(2, PURE_REF_TXIN, "none", "propose", 20, KIND_PARAM_CHANGE, false, 0, false))
      .then(applyValidTx(3, PURE_REF_TXIN, "none", "propose", 10, KIND_PARAM_CHANGE, false, 0, false))
      .then(epochRatifyEnact)
      .expect(not(invInsertionOrderTies) and enactState.prevIds.pparam == 10 and invGlobalAdaConserved)
}
