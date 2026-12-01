// Mutant CM8: Delete pure reference inputs R from UTxO alongside spend inputs S.
// Expected failure target: `invPureRefInputPreserved`.

module cardano_conway_cm8 {
  import cardano_conway_core(
    MUT_REFUND_CURRENT_PARAM = false,
    MUT_OMIT_PRUNED_DEPOSIT = false,
    MUT_PHASE2_INVALID_GOV_LEAK = false,
    MUT_SKIP_TAG_MISMATCH = false,
    MUT_ZERO_DENOM_CROSS_MUL = false,
    MUT_OMIT_DELAYING_LOCK = false,
    MUT_SORT_TIES_BY_ID = false,
    MUT_DELETE_REF_INPUTS = true
  ).* from "../cardano_conway_core"

  run cm8ViolatesPureRefInputPreservedTest =
    init
      .then(applyValidTx(2, PURE_REF_TXIN, "none", "none", 0, KIND_INFO, false, 0, false))
      .expect(not(invPureRefInputPreserved) and not(utxo.keys().contains(PURE_REF_TXIN)))
}
