// Mutant CM5: Cross-multiply `yes * qd >= denom * qn` without requiring `denom > 0`
// when `qn > 0`, allowing a proposal to falsely ratify on zero active stake denominator.
// Expected failure target: `invZeroDenomRejected`.

module cardano_conway_cm5 {
  import cardano_conway_core(
    MUT_REFUND_CURRENT_PARAM = false,
    MUT_OMIT_PRUNED_DEPOSIT = false,
    MUT_PHASE2_INVALID_GOV_LEAK = false,
    MUT_SKIP_TAG_MISMATCH = false,
    MUT_ZERO_DENOM_CROSS_MUL = true,
    MUT_OMIT_DELAYING_LOCK = false,
    MUT_SORT_TIES_BY_ID = false,
    MUT_DELETE_REF_INPUTS = false
  ).* from "../cardano_conway_core"

  run cm5ViolatesZeroDenomRejectedTest =
    init
      .then(applyValidTx(2, PURE_REF_TXIN, "none", "propose", 20, KIND_PARAM_CHANGE, false, 0, false))
      .then(applyValidTx(3, PURE_REF_TXIN, "none", "voteDrepAbstain", 0, KIND_INFO, false, 0, false))
      .then(epochRatifyEnact)
      .expect(not(invZeroDenomRejected) and invGlobalAdaConserved)
}
