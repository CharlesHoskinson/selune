/-
  Standalone axiom-hygiene and concrete negative-control counterexample check
  for `libs/mars/lean/ContractModelProofs.lean` (ALL 18 Q11 L3 theorems,
  Errata E4 & E5).
-/
import ContractModelProofs

namespace ContractModelNegControl

open ContractModelProofs

/-- Negative control 1 (Q11-01): assumed program-value prop without witness is REJECTED. -/
theorem neg_q11_01_missing_assumed_prop_witness :
    checkItemWitness
      { rowId := 1, kind := .assumedProp, statesProgramValueProp := true, witness? := none } = false :=
  rfl

/-- Positive companion (Q11-01): assumed program-value prop with valid witness passes while staying L0. -/
theorem pos_q11_01_witness_stays_l0 :
    let w : WitnessReceipt :=
      { targetRowId := 1, provenance := .prototypeRuntime, isJoint := false,
        coveredPremises := [], passing := true, treeValid := true }
    checkItemWitness
      { rowId := 1, kind := .assumedProp, statesProgramValueProp := true, witness? := some w } = true ∧
    assumedPropEffectiveLevel true = .l0 :=
  ⟨rfl, rfl⟩

/-- Negative control 2 (Q11-02): foreign contract without precondition witness is REJECTED. -/
theorem neg_q11_02_missing_foreign_witness :
    checkItemWitness
      { rowId := 2, kind := .foreignContract, statesProgramValueProp := false, witness? := none } = false :=
  rfl

/-- Negative control 3 (Q11-03): proof_axiomatized item without witness is REJECTED. -/
theorem neg_q11_03_missing_axiomatized_witness :
    checkItemWitness
      { rowId := 3, kind := .proofAxiomatized, statesProgramValueProp := false, witness? := none } = false :=
  rfl

/-- Positive + negative control 4 (Q11-04): flag & hardness assumptions exempt; misclassified program-value prop REJECTED. -/
theorem ctrl_q11_04_exempt_vs_misclassified :
    checkItemWitness
      { rowId := 4, kind := .trustCatalogFlag, statesProgramValueProp := false, witness? := none } = true ∧
    checkItemWitness
      { rowId := 5, kind := .hardnessOrHardware, statesProgramValueProp := false, witness? := none } = true ∧
    checkItemWitness
      { rowId := 6, kind := .trustCatalogFlag, statesProgramValueProp := true, witness? := none } = false :=
  ⟨rfl, rfl, rfl⟩

/-- Negative control 5 (Q11-06): partial witness missing one GIVEN premise is REJECTED. -/
theorem neg_q11_06_partial_given_witness_rejected :
    let partialW : WitnessReceipt :=
      { targetRowId := 10, provenance := .formalInhabitation, isJoint := true,
        coveredPremises := [100], passing := true, treeValid := true }
    checkJointGivenWitness 10 [100, 200] (some partialW) = false :=
  rfl

/-- Negative control 6 (Q11-07 / Q11-08): discharged USES ANY skips unselected member; undischarged follows all. -/
theorem ctrl_q11_07_08_discharged_vs_undischarged :
    let gDis : UsesAnyGroup := { members := [10, 11], selected? := some 10 }
    let gUnd : UsesAnyGroup := { members := [20, 21, 22], selected? := none }
    followedUsesAnyTargets gDis = [10] ∧
    followedUsesAnyTargets gUnd = [20, 21, 22] :=
  ⟨rfl, rfl⟩

/-- Negative control 7 (Q11-09 / Q11-26, Erratum E4): failed GIVEN precedes owed sibling -> failed, not unknown. -/
theorem ctrl_q11_09_e4_failed_precedes_unknown :
    computeReleaseVerdict
      { invalidInput := false, targetOrActiveFailed := true, undischargedGroupAllFailed := false,
        hasUnsatisfiedObligation := true, hasUnsatisfiedUnlistedGiven := true,
        contractDigestOk := true, soundnessGateOk := true } = .failed :=
  rfl

/-- Negative control 8 (Q11-10 / Q11-11): mixed undischarged USES ANY [failed, owed] yields unknown, all-failed yields failed. -/
theorem ctrl_q11_10_11_mixed_vs_all_failed :
    let grp : UsesAnyGroup := { members := [1, 2], selected? := none }
    let mixedFail : Nat → Bool := fun n ↦ natEq n 1
    let allFail : Nat → Bool := fun _ ↦ true
    anyUndischargedGroupAllFailed mixedFail [grp] = false ∧
    anyUndischargedGroupAllFailed allFail [grp] = true :=
  ⟨rfl, rfl⟩

/-- Positive + negative control 9 (Q11-12 / Q11-27 / Q11-28, Erratum E4): unlisted owed GIVEN -> unknown; authorized listed -> passed. -/
theorem ctrl_q11_12_e4_owed_vs_authorized :
    computeReleaseVerdict
      { invalidInput := false, targetOrActiveFailed := false, undischargedGroupAllFailed := false,
        hasUnsatisfiedObligation := false, hasUnsatisfiedUnlistedGiven := true,
        contractDigestOk := true, soundnessGateOk := true } = .unknown ∧
    computeReleaseVerdict
      { invalidInput := false, targetOrActiveFailed := false, undischargedGroupAllFailed := false,
        hasUnsatisfiedObligation := false, hasUnsatisfiedUnlistedGiven := false,
        contractDigestOk := true, soundnessGateOk := true } = .passed :=
  ⟨rfl, rfl⟩

/-- Positive + negative control 10 (Q11-15 / Q11-16): L3 caller + discharged L2 foreign contract keeps caller L3 while weakest path level is L2; plain L2 USES lowers to L2; undischarged foreign drops to L0. -/
theorem ctrl_q11_15_16_caller_l3_path_l2 :
    linkCallerEffectiveLevel .l3 true true .l2 = .l3 ∧
    linkCallerEffectiveLevel .l3 false true .l2 = .l2 ∧
    linkCallerEffectiveLevel .l3 true false .l2 = .l0 ∧
    computePathWeakestLevel [.l3, .l2] = .l2 ∧
    levelLe (computePathWeakestLevel [.l3, .l2]) .l3 = true :=
  ⟨rfl, rfl, rfl, rfl, rfl⟩

/-- Negative control 11 (Q11-17 / Q11-18): changed contract digest and empty expected digest list both REJECTED. -/
theorem neg_q11_17_18_digest_change_and_empty_rejected :
    checkContractDigestGate [{ symId := 1, digest := 10 }] [{ symId := 1, digest := 20 }] = false ∧
    checkContractDigestGate [] [{ symId := 1, digest := 10 }] = false ∧
    checkContractDigestGate [{ symId := 1, digest := 10 }] [{ symId := 1, digest := 10 }] = true :=
  ⟨rfl, rfl, rfl⟩

/-- Positive + negative control 12 (Q11-25): open fault on used Backend blocks; open fault ONLY on unused Backend does NOT block. -/
theorem ctrl_q11_25_used_vs_unused_backend_fault :
    let faults : List SoundnessFault := [{ backendId := 7, isOpen := true }]
    releaseGateSoundnessAllowed true faults [1, 7] = false ∧
    releaseGateSoundnessAllowed true faults [1, 2] = true :=
  ⟨rfl, rfl⟩

#print axioms ContractModelProofs.checkerRequireWitnessForAssumedProp
#print axioms ContractModelProofs.checkerRequireWitnessForForeignContract
#print axioms ContractModelProofs.checkerRequireWitnessForAxiomatizedItem
#print axioms ContractModelProofs.checkerExemptFlagAndHardnessWitness
#print axioms ContractModelProofs.checkerRequireJointGivenWitness
#print axioms ContractModelProofs.releaseLinkerFollowSelectedEdges
#print axioms ContractModelProofs.releaseLinkerFollowUndischargedGroup
#print axioms ContractModelProofs.releaseLinkerFailOnTargetOrActivePath
#print axioms ContractModelProofs.releaseLinkerFailOnAllGroupMembersFailed
#print axioms ContractModelProofs.releaseLinkerUnknownOnUnsatisfiedObligation
#print axioms ContractModelProofs.releaseLinkerUnknownOnOwedGivenPremise
#print axioms ContractModelProofs.linkReceiptListUnsatisfiedPaths
#print axioms ContractModelProofs.linkReceiptListLeftoverPremisesAndAssumptions
#print axioms ContractModelProofs.linkReceiptRecordWeakestPathLevel
#print axioms ContractModelProofs.releaseLinkerPreserveCallerLevelOnForeignContract
#print axioms ContractModelProofs.proofGateRejectContractDigestChange
#print axioms ContractModelProofs.proofGateRequireExpectedDigestList
#print axioms ContractModelProofs.releaseGateBlockOnOpenBackendFault

end ContractModelNegControl
