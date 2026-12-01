// Mutant CM2: Omit proposal deposit refund on pruned competing siblings.
// Expected failure target: `invDepositMatchesObligations`.

module cardano_conway_cm2 {
  import cardano_conway_core(
    MUT_REFUND_CURRENT_PARAM = false,
    MUT_OMIT_PRUNED_DEPOSIT = true,
    MUT_PHASE2_INVALID_GOV_LEAK = false,
    MUT_SKIP_TAG_MISMATCH = false,
    MUT_ZERO_DENOM_CROSS_MUL = false,
    MUT_OMIT_DELAYING_LOCK = false,
    MUT_SORT_TIES_BY_ID = false,
    MUT_DELETE_REF_INPUTS = false
  ).* from "../cardano_conway_core"

  run cm2ViolatesDepositMatchesObligationsTest =
    init
      .then(applyValidTx(2, PURE_REF_TXIN, "none", "propose", 20, KIND_PARAM_CHANGE, false, 0, false))
      .then(applyValidTx(3, PURE_REF_TXIN, "none", "propose", 10, KIND_PARAM_CHANGE, false, 0, false))
      .then(epochRatifyEnact)
      .expect(not(invDepositMatchesObligations) and invGlobalAdaConserved)
}
