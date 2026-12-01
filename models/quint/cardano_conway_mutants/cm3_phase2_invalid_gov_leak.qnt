// Mutant CM3: Leak staged governance / DRep expiry update during Phase2Invalid
// collateral settlement.
// Expected failure target: `invPhase2InvalidNoGovLeak`.

module cardano_conway_cm3 {
  import cardano_conway_core(
    MUT_REFUND_CURRENT_PARAM = false,
    MUT_OMIT_PRUNED_DEPOSIT = false,
    MUT_PHASE2_INVALID_GOV_LEAK = true,
    MUT_SKIP_TAG_MISMATCH = false,
    MUT_ZERO_DENOM_CROSS_MUL = false,
    MUT_OMIT_DELAYING_LOCK = false,
    MUT_SORT_TIES_BY_ID = false,
    MUT_DELETE_REF_INPUTS = false
  ).* from "../cardano_conway_core"

  run cm3ViolatesPhase2InvalidNoGovLeakTest =
    init
      .then(applyPhase2InvalidTx(4, false, false))
      .expect(not(invPhase2InvalidNoGovLeak) and invGlobalAdaConserved)
}
