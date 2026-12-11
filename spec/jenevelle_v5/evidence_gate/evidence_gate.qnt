// Jenevelle v5 evidence_gate model (SWB5-127).
// Covers: preserving candidate tree match, exact observed verdict, scope separation
// (model receipts cannot close implementation obligations), and non-upgradable L0-L3
// evidence tier bounds during release gate assembly.
// Out of scope: cryptographic SHA-256 computation and external receipt serialization.
module evidence_gate {
  var candidateTree: int
  // Scope codes: 1 = model, 2 = implementation
  // Verdict codes: 0 = proved, 1 = passed, 6 = unknown
  // Tier codes: 0 = L0, 1 = L1, 2 = L2, 3 = L3
  var modelAttached: bool
  var modelTree: int
  var modelScope: int
  var modelObsVerdict: int
  var modelClaimedVerdict: int
  var modelObsTier: int
  var modelClaimedTier: int

  var implClosed: bool
  var implTree: int
  var implScope: int
  var implObsVerdict: int
  var implClaimedVerdict: int
  var implObsTier: int
  var implClaimedTier: int

  var staleTreeRefused: bool
  var tierUpgradeRefused: bool
  var scopePromotionRefused: bool

  action init = all {
    candidateTree' = 1,
    modelAttached' = false,
    modelTree' = 0,
    modelScope' = 0,
    modelObsVerdict' = 0,
    modelClaimedVerdict' = 0,
    modelObsTier' = 0,
    modelClaimedTier' = 0,
    implClosed' = false,
    implTree' = 0,
    implScope' = 0,
    implObsVerdict' = 0,
    implClaimedVerdict' = 0,
    implObsTier' = 0,
    implClaimedTier' = 0,
    staleTreeRefused' = false,
    tierUpgradeRefused' = false,
    scopePromotionRefused' = false,
  }

  action attachCurrentModelReceipt = all {
    not(modelAttached),
    candidateTree' = candidateTree,
    modelAttached' = true,
    modelTree' = candidateTree,
    modelScope' = 1,
    modelObsVerdict' = 1,
    modelClaimedVerdict' = 1,
    modelObsTier' = 1,
    modelClaimedTier' = 1,
    implClosed' = implClosed,
    implTree' = implTree,
    implScope' = implScope,
    implObsVerdict' = implObsVerdict,
    implClaimedVerdict' = implClaimedVerdict,
    implObsTier' = implObsTier,
    implClaimedTier' = implClaimedTier,
    staleTreeRefused' = staleTreeRefused,
    tierUpgradeRefused' = tierUpgradeRefused,
    scopePromotionRefused' = scopePromotionRefused,
  }

  action refuseStaleTreeReceipt = {
    val receiptTree = 0
    val admit = receiptTree == candidateTree
    all {
      not(staleTreeRefused),
      candidateTree' = candidateTree,
      modelAttached' = if (admit) true else modelAttached,
      modelTree' = if (admit) receiptTree else modelTree,
      modelScope' = modelScope,
      modelObsVerdict' = modelObsVerdict,
      modelClaimedVerdict' = modelClaimedVerdict,
      modelObsTier' = modelObsTier,
      modelClaimedTier' = modelClaimedTier,
      implClosed' = implClosed,
      implTree' = implTree,
      implScope' = implScope,
      implObsVerdict' = implObsVerdict,
      implClaimedVerdict' = implClaimedVerdict,
      implObsTier' = implObsTier,
      implClaimedTier' = implClaimedTier,
      staleTreeRefused' = if (admit) staleTreeRefused else true,
      tierUpgradeRefused' = tierUpgradeRefused,
      scopePromotionRefused' = scopePromotionRefused,
    }
  }

  action refuseTierUpgrade = {
    val claimedTier = 3
    val admit = claimedTier <= modelObsTier
    all {
      modelAttached,
      not(tierUpgradeRefused),
      candidateTree' = candidateTree,
      modelAttached' = modelAttached,
      modelTree' = modelTree,
      modelScope' = modelScope,
      modelObsVerdict' = modelObsVerdict,
      modelClaimedVerdict' = modelClaimedVerdict,
      modelObsTier' = modelObsTier,
      modelClaimedTier' = if (admit) claimedTier else modelClaimedTier,
      implClosed' = implClosed,
      implTree' = implTree,
      implScope' = implScope,
      implObsVerdict' = implObsVerdict,
      implClaimedVerdict' = implClaimedVerdict,
      implObsTier' = implObsTier,
      implClaimedTier' = implClaimedTier,
      staleTreeRefused' = staleTreeRefused,
      tierUpgradeRefused' = if (admit) tierUpgradeRefused else true,
      scopePromotionRefused' = scopePromotionRefused,
    }
  }

  action attemptPromoteModelToImpl = {
    val admit = modelScope == 2
    all {
      modelAttached,
      not(scopePromotionRefused),
      candidateTree' = candidateTree,
      modelAttached' = modelAttached,
      modelTree' = modelTree,
      modelScope' = modelScope,
      modelObsVerdict' = modelObsVerdict,
      modelClaimedVerdict' = modelClaimedVerdict,
      modelObsTier' = modelObsTier,
      modelClaimedTier' = modelClaimedTier,
      implClosed' = if (admit) true else implClosed,
      implTree' = if (admit) modelTree else implTree,
      implScope' = if (admit) modelScope else implScope,
      implObsVerdict' = if (admit) modelObsVerdict else implObsVerdict,
      implClaimedVerdict' = if (admit) modelClaimedVerdict else implClaimedVerdict,
      implObsTier' = if (admit) modelObsTier else implObsTier,
      implClaimedTier' = if (admit) modelClaimedTier else implClaimedTier,
      staleTreeRefused' = staleTreeRefused,
      tierUpgradeRefused' = tierUpgradeRefused,
      scopePromotionRefused' = if (admit) scopePromotionRefused else true,
    }
  }

  action idle = all {
    candidateTree' = candidateTree,
    modelAttached' = modelAttached,
    modelTree' = modelTree,
    modelScope' = modelScope,
    modelObsVerdict' = modelObsVerdict,
    modelClaimedVerdict' = modelClaimedVerdict,
    modelObsTier' = modelObsTier,
    modelClaimedTier' = modelClaimedTier,
    implClosed' = implClosed,
    implTree' = implTree,
    implScope' = implScope,
    implObsVerdict' = implObsVerdict,
    implClaimedVerdict' = implClaimedVerdict,
    implObsTier' = implObsTier,
    implClaimedTier' = implClaimedTier,
    staleTreeRefused' = staleTreeRefused,
    tierUpgradeRefused' = tierUpgradeRefused,
    scopePromotionRefused' = scopePromotionRefused,
  }

  action step = any {
    attachCurrentModelReceipt,
    refuseStaleTreeReceipt,
    refuseTierUpgrade,
    attemptPromoteModelToImpl,
    idle,
  }

  val inv_evidence_scope_is_preserved =
    (modelAttached implies (
      modelTree == candidateTree and
      modelScope == 1 and
      modelClaimedVerdict == modelObsVerdict and
      modelClaimedTier <= modelObsTier
    )) and
    (implClosed implies (
      implTree == candidateTree and
      implScope == 2 and
      implClaimedVerdict == implObsVerdict and
      implClaimedTier <= implObsTier
    ))

  val inv_all = inv_evidence_scope_is_preserved

  val wit_evidence_gate =
    modelAttached and
    not(implClosed) and
    staleTreeRefused and
    tierUpgradeRefused and
    scopePromotionRefused

  val not_wit_evidence_gate = not(wit_evidence_gate)
}
