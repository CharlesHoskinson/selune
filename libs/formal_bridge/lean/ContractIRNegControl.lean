/-
  Standalone axiom-hygiene and negative-control counterexample check for
  `libs/formal_bridge/lean/ContractIRProofs.lean` (`Q07-04`, `Q07-05`, `Q07-08`).
-/
import ContractIRProofs

namespace ContractIRNegControl

open ContractIRProofs

private def baseId : ContractRowIdentity :=
  { hasTarget := true
  , targetEqLanguage := true
  , hasRowId := true
  , hasModulePath := true
  , hasSymbol := true
  , hasStableGoalAlias := true
  , interfaceDigestValid := true
  , sourceDigestValid := true
  , treeOidValidNonZero := true
  , contractDigestValid := true
  , contractDigestMatches := true
  }

private def baseSem : ContractRowSemantics :=
  { validScope := true
  , hasSignature := true
  , hasSemanticProfile := true
  , preconditionsWellFormed := true
  , postconditionsCount := 1
  , guaranteesCount := 1
  , postconditionsEqGuarantees := true
  , effectsCount := 1
  , dependenciesDeclared := true
  , namedAssumptionsDeclared := true
  , hasMemoryFootprint := true
  , hasAliasDiscipline := true
  , hasRepresentationLayout := true
  , hasForeignContractRef := true
  }

/-- Negative control 1a (Q07-04): omitting `stable_goal_alias` or `interface_digest`
    or supplying a zero placeholder `tree_oid` is strictly REJECTED. -/
theorem neg_q07_04_missing_identity_or_zero_tree_rejected :
    contractRowAdmissible true false { baseId with hasStableGoalAlias := false } baseSem = false ∧
    contractRowAdmissible true false { baseId with interfaceDigestValid := false } baseSem = false ∧
    contractRowAdmissible true false { baseId with treeOidValidNonZero := false } baseSem = false ∧
    contractRowAdmissible true false { baseId with contractDigestMatches := false } baseSem = false := by
  decide

/-- Negative control 1b (Q07-09): WhyML format marker is strictly REJECTED even when
    all identity and semantic fields are populated. -/
theorem neg_q07_09_whyml_rejected :
    contractRowAdmissible true true baseId baseSem = false := by
  decide

/-- Negative control 2 (Q07-05): omitting `semantic_profile`, `named_assumptions`,
    `postconditions`/`guarantees`, or `effects` is strictly REJECTED. -/
theorem neg_q07_05_missing_semantic_fields_rejected :
    contractRowAdmissible true false baseId { baseSem with hasSemanticProfile := false } = false ∧
    contractRowAdmissible true false baseId { baseSem with namedAssumptionsDeclared := false } = false ∧
    contractRowAdmissible true false baseId { baseSem with postconditionsCount := 0, guaranteesCount := 0 } = false ∧
    contractRowAdmissible true false baseId { baseSem with effectsCount := 0 } = false := by
  decide

private def sampleCallee : CalleeRecord :=
  { rowId := 7
  , interfaceDigest := 11
  , contractDigest := 22
  , bodyDigest := 33
  , sourceDigest := 44
  , valid := true
  }

/-- Negative control 3a (Q07-08): caller citing `BodyDigest` (either by kind or by
    sneaking the callee's body/source digest value) is strictly REJECTED. -/
theorem neg_q07_08_body_digest_citation_rejected :
    let depKindBody : CallerDepRef :=
      { calleeRowId := 7
      , usesInterfaceDigestKind := false
      , usesBodyDigestKind := true
      , hasNonEmptyDigests := true
      , citedInterfaceDigest := 33
      , citedContractDigest := 22
      }
    let depSneakyBody : CallerDepRef :=
      { calleeRowId := 7
      , usesInterfaceDigestKind := true
      , usesBodyDigestKind := false
      , hasNonEmptyDigests := true
      , citedInterfaceDigest := 33
      , citedContractDigest := 22
      }
    let depNameOnly : CallerDepRef :=
      { calleeRowId := 7
      , usesInterfaceDigestKind := true
      , usesBodyDigestKind := false
      , hasNonEmptyDigests := false
      , citedInterfaceDigest := 11
      , citedContractDigest := 22
      }
    callerDepAdmissible depKindBody sampleCallee = false ∧
    callerDepAdmissible depSneakyBody sampleCallee = false ∧
    callerDepAdmissible depNameOnly sampleCallee = false :=
  ⟨rfl, rfl, rfl⟩

/-- Positive companion control 3b (Q07-08): interface-digest-bound caller stays
    ADMITTED across a body-only callee edit (`bodyDigest` 33 -> 99, `sourceDigest`
    44 -> 88), and is REJECTED when callee's `interfaceDigest` changes (`11 -> 55`). -/
theorem neg_q07_08_body_edit_intact_vs_interface_change_rejected :
    let depGood : CallerDepRef :=
      { calleeRowId := 7
      , usesInterfaceDigestKind := true
      , usesBodyDigestKind := false
      , hasNonEmptyDigests := true
      , citedInterfaceDigest := 11
      , citedContractDigest := 22
      }
    callerDepAdmissible depGood (bodyOnlyEdit sampleCallee 99 88) = true ∧
    callerDepAdmissible depGood { sampleCallee with interfaceDigest := 55 } = false :=
  ⟨rfl, rfl⟩

#print axioms ContractIRProofs.contractRowIdentityFields
#print axioms ContractIRProofs.contractRowSemanticFields
#print axioms ContractIRProofs.callerBindsInterfaceDigest

end ContractIRNegControl
