// Mutant CM1: Refund key deposit from current enactState.ppKeyDeposit instead of
// pre-CERTS accounts["acc2"].storedDeposit.
// Expected failure target: `invGlobalAdaConserved`.

module cardano_conway_cm1 {
  import cardano_conway_core(
    MUT_REFUND_CURRENT_PARAM = true,
    MUT_OMIT_PRUNED_DEPOSIT = false,
    MUT_PHASE2_INVALID_GOV_LEAK = false,
    MUT_SKIP_TAG_MISMATCH = false,
    MUT_ZERO_DENOM_CROSS_MUL = false,
    MUT_OMIT_DELAYING_LOCK = false,
    MUT_SORT_TIES_BY_ID = false,
    MUT_DELETE_REF_INPUTS = false
  ).* from "../cardano_conway_core"

  run cm1ViolatesGlobalAdaConservedTest =
    init
      .then(applyValidTx(2, PURE_REF_TXIN, "none", "propose", 20, KIND_PARAM_CHANGE, false, 0, false))
      .then(epochRatifyEnact)
      .then(applyValidTx(3, PURE_REF_TXIN, "deregAcc2", "none", 0, KIND_INFO, false, 0, false))
      .expect(not(invGlobalAdaConserved) and invDepositMatchesObligations)
}
