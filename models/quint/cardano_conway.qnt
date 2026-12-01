// Clean Cardano Conway Ledger + CIP-1694 Governance Quint Specification
// (`CLG-002`..`CLG-005`, `CLG-014`..`CLG-019`, `CLG-023`, `qa-3roles.md`).
//
// Instantiates `cardano_conway_core` with all 8 mutant flags disabled (false),
// checks all 8 safety invariants (`invAll`), provides 3 reachability witnesses
// (`witnessValidTxCommit`, `witnessCollateralSettlement`, `witnessEpochRatifyAndPrune`),
// and deterministic unit traces for every Conway STS & CIP-1694 rule.

module cardano_conway {
  import cardano_conway_core(
    MUT_REFUND_CURRENT_PARAM = false,
    MUT_OMIT_PRUNED_DEPOSIT = false,
    MUT_PHASE2_INVALID_GOV_LEAK = false,
    MUT_SKIP_TAG_MISMATCH = false,
    MUT_ZERO_DENOM_CROSS_MUL = false,
    MUT_OMIT_DELAYING_LOCK = false,
    MUT_SORT_TIES_BY_ID = false,
    MUT_DELETE_REF_INPUTS = false
  ).* from "./cardano_conway_core"

  // 1. Valid tx commit with CERTS -> GOV intra-tx DRep registration + proposal + pure ref preservation
  run witnessValidTxCommitTest =
    init
      .then(applyValidTx(2, PURE_REF_TXIN, "regDrep2", "propose", 20, KIND_PARAM_CHANGE, false, 25, true))
      .then(all {
        assert(invAll),
        assert(witnessValidTxCommit),
        assert(dreps.get("drep2").registered),
        assert(accounts.get("acc1").balance == 0),
        assert(utxo.keys().contains(PURE_REF_TXIN)),
        assert(not(utxo.keys().contains(2))),
        assert(proposals.length() == 1),
        assert(donations == 25),
        epoch' = epoch,
        utxo' = utxo,
        nextTxIn' = nextTxIn,
        accounts' = accounts,
        dreps' = dreps,
        enactState' = enactState,
        epochStartEnactSnapshot' = epochStartEnactSnapshot,
        proposals' = proposals,
        usedGovIds' = usedGovIds,
        reserves' = reserves,
        fees' = fees,
        utxosDeposited' = utxosDeposited,
        donations' = donations,
        validTxCommittedCount' = validTxCommittedCount,
        collateralSettledCount' = collateralSettledCount,
        tagMismatchRejectedCount' = tagMismatchRejectedCount,
        totalEnactedCount' = totalEnactedCount,
        totalPrunedCount' = totalPrunedCount,
        totalExpiredCount' = totalExpiredCount,
        maxEpochDelayingEnacted' = maxEpochDelayingEnacted,
        phase2InvalidLeaked' = phase2InvalidLeaked,
        tagMismatchCommitted' = tagMismatchCommitted,
        zeroDenomRatified' = zeroDenomRatified,
        tieOrderViolation' = tieOrderViolation,
        refInputDeleted' = refInputDeleted,
      })

  // 2. Phase-2 invalid tx collateral settlement + tag-mismatch no-op rejection
  run witnessCollateralSettlementTest =
    init
      .then(applyPhase2InvalidTx(4, false, false))
      .then(rejectTagMismatch(false, true))
      .then(rejectTagMismatch(true, false))
      .expect(
        invAll and
        witnessCollateralSettlement and
        fees == COLLATERAL_NET and
        tagMismatchRejectedCount == 2 and
        proposals.length() == 0 and
        dreps.get("drep1").expiryEpoch == 3 and
        utxo.keys().contains(PURE_REF_TXIN)
      )

  // 3. Epoch ratification, insertion-order tie-breaking, non-delaying chaining, sibling pruning, deposit refunds
  run witnessEpochRatifyAndPruneTest =
    init
      // Insert govId 20 first, then competing sibling 10, then chained descendant 15 of 20.
      // ParameterChange is non-delaying, so 20 enacts, 10 is pruned, and 15 chains & enacts!
      .then(applyValidTx(2, PURE_REF_TXIN, "none", "propose", 20, KIND_PARAM_CHANGE, false, 25, false))
      .then(applyValidTx(3, PURE_REF_TXIN, "none", "propose", 10, KIND_PARAM_CHANGE, false, 0, false))
      .then(applyValidTx(4, PURE_REF_TXIN, "none", "propose", 15, KIND_PARAM_CHANGE, true, 0, false))
      .then(epochRatifyEnact)
      .expect(
        invAll and
        witnessEpochRatifyAndPrune and
        enactState.prevIds.pparam == 15 and
        enactState.ppKeyDeposit == UPDATED_KEY_DEPOSIT and
        totalEnactedCount == 2 and
        totalPrunedCount == 1 and
        proposals.length() == 0 and
        donations == 0 and
        enactState.treasury == 1025 and
        accounts.get("acc1").balance == 100 + 3 * INITIAL_GOV_DEPOSIT
      )

  // 3b. Delaying-action descendant survives for next epoch while competing sibling is pruned
  run delayingDescendantSurvivesAndSiblingPrunedTest =
    init
      .then(applyValidTx(2, PURE_REF_TXIN, "none", "propose", 20, KIND_NEW_CONSTITUTION, false, 0, false))
      .then(applyValidTx(3, PURE_REF_TXIN, "none", "propose", 10, KIND_NEW_CONSTITUTION, false, 0, false))
      .then(applyValidTx(4, PURE_REF_TXIN, "none", "propose", 15, KIND_NEW_CONSTITUTION, true, 0, false))
      .then(epochRatifyEnact)
      .expect(
        invAll and
        witnessEpochRatifyAndPrune and
        enactState.prevIds.constitution == 20 and
        totalEnactedCount == 1 and
        totalPrunedCount == 1 and
        maxEpochDelayingEnacted == 1 and
        proposals.length() == 1 and
        proposals.head().govId == 15 and
        accounts.get("acc1").balance == 100 + 2 * INITIAL_GOV_DEPOSIT
      )

  // 4. Pre-CERTS storedDeposit refund after ParameterChange raises ppKeyDeposit (200 -> 300)
  run storedDepositRefundAfterParamChangeTest =
    init
      .then(applyValidTx(2, PURE_REF_TXIN, "none", "propose", 20, KIND_PARAM_CHANGE, false, 0, false))
      .then(epochRatifyEnact)
      .then(applyValidTx(3, PURE_REF_TXIN, "deregAcc2", "none", 0, KIND_INFO, false, 0, false))
      .expect(
        invAll and
        enactState.ppKeyDeposit == UPDATED_KEY_DEPOSIT and
        not(accounts.get("acc2").registered) and
        accounts.get("acc2").storedDeposit == 0 and
        utxosDeposited == totalObligations and
        globalAda == INITIAL_GLOBAL_ADA
      )

  // 5. Zero-denominator guard rejects ratification when all active DReps abstain
  run zeroDenomRejectedCleanTest =
    init
      .then(applyValidTx(2, PURE_REF_TXIN, "none", "propose", 20, KIND_PARAM_CHANGE, false, 0, false))
      .then(applyValidTx(3, PURE_REF_TXIN, "none", "voteDrepAbstain", 0, KIND_INFO, false, 0, false))
      .then(epochRatifyEnact)
      .expect(
        invAll and
        totalEnactedCount == 0 and
        proposals.length() == 1 and
        not(zeroDenomRatified)
      )

  // 6. Delaying-action isolation: at most 1 delaying action enacts per epoch (priority order respected)
  run singleDelayingActionIsolationTest =
    init
      .then(applyValidTx(2, PURE_REF_TXIN, "none", "propose", 20, KIND_NEW_CONSTITUTION, false, 0, false))
      .then(applyValidTx(3, PURE_REF_TXIN, "none", "propose", 10, KIND_UPDATE_COMMITTEE, false, 0, false))
      .then(epochRatifyEnact)
      .expect(
        invAll and
        totalEnactedCount == 1 and
        maxEpochDelayingEnacted == 1 and
        enactState.prevIds.committee == 10 and
        enactState.prevIds.constitution == 0 and
        proposals.length() == 1 and
        proposals.head().govId == 20
      )

  // 7. Unregistered return account falls back to treasury on expired InfoAction deposit refund
  run unregisteredReturnAccountToTreasuryTest =
    init
      .then(applyValidTx(2, PURE_REF_TXIN, "none", "propose", 20, KIND_INFO, false, 0, false))
      .then(applyValidTx(3, PURE_REF_TXIN, "deregAcc2", "none", 0, KIND_INFO, false, 0, false))
      // expiresAfter = 1 + 1 = 2; epoch 1 -> 2 -> 3 -> 4 (at epoch 3, 2 < 3 so expires!)
      .then(epochRatifyEnact)
      .then(epochRatifyEnact)
      .then(epochRatifyEnact)
      .expect(
        invAll and
        totalExpiredCount == 1 and
        proposals.length() == 0 and
        enactState.treasury == 1000 + INITIAL_GOV_DEPOSIT
      )
}
