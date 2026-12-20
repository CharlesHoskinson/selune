/-
  Standalone axiom-hygiene, MarsAudit kernel audit, and negative-control
  counterexample check for `libs/mars/lean/V1ScopeFreezeProofs.lean`
  (`Q14-01`..`Q14-05`, `W4-01`).
-/
import V1ScopeFreezeProofs

namespace V1ScopeFreezeNegControl

open V1ScopeFreezeProofs

private def validReceipts121 : List CheckReceipt :=
  makePassingReceipts 10 7 .passed canonicalMinReqIds

/-- Negative control W4-01a (`Q14-01`, `Q14-02`): joint 1-line substitution where file,
    run-open, expected digest, git HEAD, and 1-line plan ALL agree on rogue digest `2`
    and 1 ID `[1]` is strictly REJECTED by the freeze gate. -/
theorem neg_w4_01_joint_substitution_1line_rejected :
    let jointSub : MinSetBinding :=
      { filePresent := true
      , fileDigest := 2
      , minSetCount := 1
      , runOpenVerified := true
      , runOpenDigest := 2
      , expectedApprovedDigest := 2
      , gitHeadDigest := 2
      }
    evaluateFreezeGate jointSub [1] [1] (makePassingReceipts 10 7 .passed [1]) 10 7 = false :=
  rfl

/-- Negative control W4-01b (`Q14-02`): committed git `HEAD:spec/minimum-requirement-set.txt`
    mismatching canonical anchor is strictly REJECTED even if file/run-open/expected match. -/
theorem neg_w4_01_git_head_mismatch_rejected :
    let badGitBinding : MinSetBinding :=
      { canonicalValidBinding with gitHeadDigest := 9 }
    evaluateFreezeGate badGitBinding canonicalMinReqIds canonicalMinReqIds validReceipts121 10 7 =
      false := by
  intro badGitBinding
  exact freezeGateRejectsJointSubstitution badGitBinding canonicalMinReqIds canonicalMinReqIds
    validReceipts121 10 7 (Or.inr (Or.inr (Or.inl rfl)))

/-- Negative control 1 (`Q14-02`): edited minimum set file whose digest differs from
    the canonical anchor (even when a rogue run-open receipt matches the edit!)
    is strictly REJECTED by the freeze gate. -/
theorem neg_q14_02_unapproved_digest_rejected_even_with_matching_run_open :
    let rogueBinding : MinSetBinding :=
      { filePresent := true
      , fileDigest := 2
      , minSetCount := CANONICAL_MIN_REQ_SET_COUNT
      , runOpenVerified := true
      , runOpenDigest := 2
      , expectedApprovedDigest := CANONICAL_MIN_REQ_SET_ANCHOR
      , gitHeadDigest := CANONICAL_MIN_REQ_SET_ANCHOR
      }
    evaluateFreezeGate rogueBinding canonicalMinReqIds canonicalMinReqIds validReceipts121 10 7 =
      false := by
  intro rogueBinding
  exact freezeGateRejectsDigestMismatch rogueBinding canonicalMinReqIds canonicalMinReqIds
    validReceipts121 10 7 (Or.inl rfl)

/-- Positive companion control (`Q14-02`): matching frozen 121-ID canonical anchor
    with complete 121-ID plan and fresh passed receipts is ACCEPTED. -/
theorem pos_q14_02_approved_digest_accepted :
    evaluateFreezeGate canonicalValidBinding canonicalMinReqIds canonicalMinReqIds
      validReceipts121 10 7 = true :=
  canonicalFreezeGatePasses 10 7 .passed rfl canonicalMinReqIds (fun _ h ↦ h)

/-- Negative control 2 (`Q14-03`): release plan omitting ID `1` from canonical 121-ID
    minimum set is strictly REJECTED. -/
theorem neg_q14_03_omitted_req_id_rejected :
    evaluateFreezeGate canonicalValidBinding canonicalMinReqIds [] validReceipts121 10 7 = false :=
  freezeGateRejectsOmittedReqId canonicalValidBinding canonicalMinReqIds [] validReceipts121
    10 7 1 (List.Mem.head _) rfl

/-- Positive companion control (`Q14-03`): superset release plan containing all 121
    canonical minimum IDs plus an extra ID (`0`) is ACCEPTED. -/
theorem pos_q14_03_superset_plan_accepted :
    evaluateFreezeGate canonicalValidBinding canonicalMinReqIds (0 :: canonicalMinReqIds)
      validReceipts121 10 7 = true :=
  canonicalFreezeGatePasses 10 7 .passed rfl (0 :: canonicalMinReqIds)
    (fun _ h ↦ List.Mem.tail 0 h)

/-- Negative control 3 (`Q14-04`): stale receipt from older tree (`treeOid := 9 != 10`)
    for ID `1` blocks freeze. -/
theorem neg_q14_04_stale_tree_receipt_rejected :
    let staleReceipts : List CheckReceipt :=
      [ { reqId := 1, treeOid := 9, dirtyCount := 0, toolchainDigest := 7,
          verdict := .passed, pathState := .enabled, gateVerified := true } ]
    evaluateFreezeGate canonicalValidBinding canonicalMinReqIds canonicalMinReqIds
      staleReceipts 10 7 = false :=
  freezeGateFailsWithoutPassedReceipt canonicalValidBinding canonicalMinReqIds canonicalMinReqIds
    [ { reqId := 1, treeOid := 9, dirtyCount := 0, toolchainDigest := 7,
        verdict := .passed, pathState := .enabled, gateVerified := true } ]
    10 7 1 (List.Mem.head _) (by
      intro r hr _
      cases hr with
      | head => exact Or.inr (Or.inr (Or.inl rfl))
      | tail _ h => cases h)

/-- Negative control 4 (`Q14-04`): dirty tree (`dirtyCount := 1`) or `failed` verdict
    blocks freeze. -/
theorem neg_q14_04_dirty_and_failed_receipt_rejected :
    let dirtyReceipts : List CheckReceipt :=
      [ { reqId := 1, treeOid := 10, dirtyCount := 1, toolchainDigest := 7,
          verdict := .passed, pathState := .enabled, gateVerified := true } ]
    let failedReceipts : List CheckReceipt :=
      [ { reqId := 1, treeOid := 10, dirtyCount := 0, toolchainDigest := 7,
          verdict := .failed, pathState := .enabled, gateVerified := true } ]
    evaluateFreezeGate canonicalValidBinding canonicalMinReqIds canonicalMinReqIds
      dirtyReceipts 10 7 = false ∧
    evaluateFreezeGate canonicalValidBinding canonicalMinReqIds canonicalMinReqIds
      failedReceipts 10 7 = false :=
  ⟨freezeGateFailsWithoutPassedReceipt canonicalValidBinding canonicalMinReqIds canonicalMinReqIds
     [ { reqId := 1, treeOid := 10, dirtyCount := 1, toolchainDigest := 7,
         verdict := .passed, pathState := .enabled, gateVerified := true } ]
     10 7 1 (List.Mem.head _) (by
       intro r hr _
       cases hr with
       | head => exact Or.inr (Or.inr (Or.inr (Or.inl rfl)))
       | tail _ h => cases h),
   freezeGateFailsWithoutPassedReceipt canonicalValidBinding canonicalMinReqIds canonicalMinReqIds
     [ { reqId := 1, treeOid := 10, dirtyCount := 0, toolchainDigest := 7,
         verdict := .failed, pathState := .enabled, gateVerified := true } ]
     10 7 1 (List.Mem.head _) (by
       intro r hr _
       cases hr with
       | head => exact Or.inr (Or.inl rfl)
       | tail _ h => cases h)⟩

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
    evaluateFreezeGate canonicalValidBinding canonicalMinReqIds canonicalMinReqIds [rDis] 10 7 =
      false :=
  ⟨rfl, rfl, rfl,
   freezeGateFailsWithoutPassedReceipt canonicalValidBinding canonicalMinReqIds canonicalMinReqIds
     [ { reqId := 1, treeOid := 10, dirtyCount := 0, toolchainDigest := 7,
         verdict := .passed, pathState := .disabled, gateVerified := true } ]
     10 7 1 (List.Mem.head _) (by
       intro r hr _
       cases hr with
       | head => exact Or.inr (Or.inr (Or.inr (Or.inr (Or.inr rfl))))
       | tail _ h => cases h)⟩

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
#print axioms V1ScopeFreezeProofs.freezeGateRejectsJointSubstitution
#print axioms V1ScopeFreezeProofs.freezeGateRejectsOmittedReqId
#print axioms V1ScopeFreezeProofs.freezeGateFailsWithoutPassedReceipt
#print axioms V1ScopeFreezeProofs.releaseGateNoCreditDisabledPath

end V1ScopeFreezeNegControl
