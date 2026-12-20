/-
  Standalone axiom-hygiene, MarsAudit kernel audit, and negative-control
  counterexample check for `libs/mars/lean/V1ScopeFreezeProofs.lean`
  (`Q14-02`, `Q14-03`, `Q14-04`, `Q14-05`).
-/
import V1ScopeFreezeProofs

namespace V1ScopeFreezeNegControl

open V1ScopeFreezeProofs

private def validBinding : MinSetBinding :=
  { filePresent := true
  , fileDigest := 1
  , runOpenVerified := true
  , runOpenDigest := 1
  , expectedApprovedDigest := 1
  }

private def validReceipts : List CheckReceipt :=
  [ { reqId := 1, treeOid := 10, dirtyCount := 0, toolchainDigest := 7,
      verdict := .passed, pathState := .enabled, gateVerified := true }
  , { reqId := 2, treeOid := 10, dirtyCount := 0, toolchainDigest := 7,
      verdict := .proved, pathState := .enabled, gateVerified := true }
  ]

/-- Negative control 1 (`Q14-02`): edited minimum set file whose digest differs from
    the out-of-band council-approved digest (even when a rogue run-open receipt matches
    the edit!) is strictly REJECTED by the freeze gate. -/
theorem neg_q14_02_unapproved_digest_rejected_even_with_matching_run_open :
    let rogueBinding : MinSetBinding :=
      { filePresent := true
      , fileDigest := 2
      , runOpenVerified := true
      , runOpenDigest := 2
      , expectedApprovedDigest := 1
      }
    evaluateFreezeGate rogueBinding [1, 2] [1, 2] validReceipts 10 7 = false :=
  rfl

/-- Positive companion control (`Q14-02`): matching out-of-band council-approved digest
    with complete plan and fresh passed receipts is ACCEPTED. -/
theorem pos_q14_02_approved_digest_accepted :
    evaluateFreezeGate validBinding [1, 2] [1, 2] validReceipts 10 7 = true :=
  rfl

/-- Negative control 2 (`Q14-03`): release plan omitting ID `2` from minimum set `[1, 2]`
    is strictly REJECTED. -/
theorem neg_q14_03_omitted_req_id_rejected :
    evaluateFreezeGate validBinding [1, 2] [1] validReceipts 10 7 = false :=
  rfl

/-- Positive companion control (`Q14-03`): superset release plan `[1, 2, 3, 4]`
    containing all minimum IDs plus two extra IDs is ACCEPTED. -/
theorem pos_q14_03_superset_plan_accepted :
    evaluateFreezeGate validBinding [1, 2] [1, 2, 3, 4] validReceipts 10 7 = true :=
  rfl

/-- Negative control 3 (`Q14-04`): stale receipt from older tree (`treeOid := 9 != 10`)
    for ID `2` blocks freeze. -/
theorem neg_q14_04_stale_tree_receipt_rejected :
    let staleReceipts : List CheckReceipt :=
      [ { reqId := 1, treeOid := 10, dirtyCount := 0, toolchainDigest := 7,
          verdict := .passed, pathState := .enabled, gateVerified := true }
      , { reqId := 2, treeOid := 9, dirtyCount := 0, toolchainDigest := 7,
          verdict := .passed, pathState := .enabled, gateVerified := true }
      ]
    evaluateFreezeGate validBinding [1, 2] [1, 2] staleReceipts 10 7 = false :=
  rfl

/-- Negative control 4 (`Q14-04`): dirty tree (`dirtyCount := 1`) or `failed` verdict
    blocks freeze. -/
theorem neg_q14_04_dirty_and_failed_receipt_rejected :
    let dirtyReceipts : List CheckReceipt :=
      [ { reqId := 1, treeOid := 10, dirtyCount := 1, toolchainDigest := 7,
          verdict := .passed, pathState := .enabled, gateVerified := true }
      ]
    let failedReceipts : List CheckReceipt :=
      [ { reqId := 1, treeOid := 10, dirtyCount := 0, toolchainDigest := 7,
          verdict := .failed, pathState := .enabled, gateVerified := true }
      ]
    evaluateFreezeGate validBinding [1] [1] dirtyReceipts 10 7 = false ∧
    evaluateFreezeGate validBinding [1] [1] failedReceipts 10 7 = false :=
  ⟨rfl, rfl⟩

/-- Negative control 5 (`Q14-05`): disabled, stubbed, and omitted paths ALL receive
    strictly zero discharge credit and fail the freeze gate even with `verdict := .passed`
    on the current clean tree. -/
theorem neg_q14_05_disabled_stubbed_omitted_zero_credit :
    let rDis : CheckReceipt :=
      { reqId := 1, treeOid := 10, dirtyCount := 0, toolchainDigest := 7,
        verdict := .passed, pathState := .disabled, gateVerified := true }
    let rStub : CheckReceipt :=
      { reqId := 1, treeOid := 10, dirtyCount := 0, toolchainDigest := 7,
        verdict := .passed, pathState := .stubbed, gateVerified := true }
    let rOmit : CheckReceipt :=
      { reqId := 1, treeOid := 10, dirtyCount := 0, toolchainDigest := 7,
        verdict := .passed, pathState := .omitted, gateVerified := true }
    tallyPathCredit rDis 10 7 = 0 ∧
    tallyPathCredit rStub 10 7 = 0 ∧
    tallyPathCredit rOmit 10 7 = 0 ∧
    evaluateFreezeGate validBinding [1] [1] [rDis] 10 7 = false :=
  ⟨rfl, rfl, rfl, rfl⟩

/-- Positive companion control (`Q14-05`): enabled verified path on the current clean
    tree receives normal credit (`1`). -/
theorem pos_q14_05_enabled_verified_path_credited :
    let rOk : CheckReceipt :=
      { reqId := 1, treeOid := 10, dirtyCount := 0, toolchainDigest := 7,
        verdict := .passed, pathState := .enabled, gateVerified := true }
    pathCreditAllowed rOk 10 7 = true ∧
    tallyPathCredit rOk 10 7 = 1 :=
  ⟨rfl, rfl⟩

#print axioms V1ScopeFreezeProofs.freezeGateRejectsDigestMismatch
#print axioms V1ScopeFreezeProofs.freezeGateRejectsOmittedReqId
#print axioms V1ScopeFreezeProofs.freezeGateFailsWithoutPassedReceipt
#print axioms V1ScopeFreezeProofs.releaseGateNoCreditDisabledPath

end V1ScopeFreezeNegControl
