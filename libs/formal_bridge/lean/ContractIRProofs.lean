/-
  Silverfire v1.0.0 Q07 Host Language & Language-Neutral Contract Row IR
  Lean 4.36.0 Kernel Proofs (`libs/formal_bridge/lean/ContractIRProofs.lean`).

  Proves all 3 Wave-3 T11 L3 obligations (`GAMEPLAN.md:135-139`):
    1. `Q07-04`: `contractRowIdentityFields` (PROVE)
    2. `Q07-05`: `contractRowSemanticFields` (PROVE)
    3. `Q07-08`: `callerBindsInterfaceDigest` (PROVE)

  Guarantees:
    - ZERO `sorry`
    - ZERO `native_decide`
    - Standard Lean 4 axioms ONLY (`propext`, `Classical.choice`, `Quot.sound`)
    - Single-constructor structures + kernel-pure recursion only (ZERO `extern`,
      ZERO `implemented_by`, ZERO `unsafe`; passes BOTH `MarsAudit.lean`
      `#mars_audit ... allow []` AND `#mars_audit_impl` with an empty trust budget!)
    - Positive non-vacuity witnesses (`*_witness`) AND premise-drop
      counterexamples (`*_drop_*`) for every hypothesis of every theorem.
-/

namespace ContractIRProofs

/-- Kernel-pure structural equality on `Nat` (avoids `@[extern] Nat.beq` / `Nat.decEq`). -/
def natEq : Nat → Nat → Bool
  | 0, 0 => true
  | Nat.succ a, Nat.succ b => natEq a b
  | _, _ => false

/-- Kernel-pure strict positivity on `Nat` (avoids `@[extern] Nat.decLt`). -/
def natPos : Nat → Bool
  | 0 => false
  | Nat.succ _ => true

private theorem natEq_refl : ∀ n : Nat, natEq n n = true
  | 0 => rfl
  | Nat.succ n => natEq_refl n

private theorem natEq_eq_true_iff : ∀ a b : Nat, natEq a b = true ↔ a = b
  | 0, 0 => ⟨fun _ => rfl, fun _ => rfl⟩
  | 0, Nat.succ _ => ⟨fun h => Bool.noConfusion h, fun h => Nat.noConfusion h⟩
  | Nat.succ _, 0 => ⟨fun h => Bool.noConfusion h, fun h => Nat.noConfusion h⟩
  | Nat.succ a, Nat.succ b =>
    let ih := natEq_eq_true_iff a b
    ⟨fun h => congrArg Nat.succ (ih.mp h),
     fun h => ih.mpr (Nat.noConfusion h id)⟩

private theorem natEq_symm : ∀ a b : Nat, natEq a b = natEq b a
  | 0, 0 => rfl
  | 0, Nat.succ _ => rfl
  | Nat.succ _, 0 => rfl
  | Nat.succ a, Nat.succ b => natEq_symm a b

private theorem natPos_eq_true_iff : ∀ n : Nat, natPos n = true ↔ 0 < n
  | 0 => ⟨fun h => Bool.noConfusion h, fun h => Nat.not_lt_zero 0 h |>.elim⟩
  | Nat.succ n => ⟨fun _ => Nat.zero_lt_succ n, fun _ => rfl⟩

/-- Q07-04 identity fields carried by a `silverfire-contract-ir/1` ContractRowIR.
    Single-constructor structure aligned 1-to-1 with
    `libs/formal_bridge/contract_ir.mbt::validate_contract_row_ir` and
    `libs/formal_bridge/proofs/q07_kernel.mbt::contract_row_ir_admissible`. -/
structure ContractRowIdentity where
  hasTarget : Bool
  targetEqLanguage : Bool
  hasRowId : Bool
  hasModulePath : Bool
  hasSymbol : Bool
  hasStableGoalAlias : Bool
  interfaceDigestValid : Bool
  sourceDigestValid : Bool
  treeOidValidNonZero : Bool
  contractDigestValid : Bool
  contractDigestMatches : Bool

/-- Q07-05 semantic fields carried by a `silverfire-contract-ir/1` ContractRowIR.
    Single-constructor structure aligned 1-to-1 with
    `libs/formal_bridge/contract_ir.mbt::validate_contract_row_ir`. -/
structure ContractRowSemantics where
  validScope : Bool
  hasSignature : Bool
  hasSemanticProfile : Bool
  preconditionsWellFormed : Bool
  postconditionsCount : Nat
  guaranteesCount : Nat
  postconditionsEqGuarantees : Bool
  effectsCount : Nat
  dependenciesDeclared : Bool
  namedAssumptionsDeclared : Bool
  hasMemoryFootprint : Bool
  hasAliasDiscipline : Bool
  hasRepresentationLayout : Bool
  hasForeignContractRef : Bool

/-- Callee contract row digest record (`Q07-08`).
    Separates interface & contract digests from implementation body & source digests. -/
structure CalleeRecord where
  rowId : Nat
  interfaceDigest : Nat
  contractDigest : Nat
  bodyDigest : Nat
  sourceDigest : Nat
  valid : Bool

/-- Caller dependency binding reference (`Q07-08`). -/
structure CallerDepRef where
  calleeRowId : Nat
  usesInterfaceDigestKind : Bool
  usesBodyDigestKind : Bool
  hasNonEmptyDigests : Bool
  citedInterfaceDigest : Nat
  citedContractDigest : Nat

/-- Strict Q07-09 WhyML rejection predicate aligned with
    `whyml_format_rejected_kernel`. -/
def whymlFormatRejected (isCanonicalSchema hasWhyML : Bool) : Bool :=
  isCanonicalSchema && !hasWhyML

/-- Strict Q07-04 identity completeness check (includes non-zero git `tree_oid`
    and canonical `contract_digest` verification). -/
def identityComplete (id : ContractRowIdentity) : Bool :=
  id.hasTarget &&
  id.targetEqLanguage &&
  id.hasRowId &&
  id.hasModulePath &&
  id.hasSymbol &&
  id.hasStableGoalAlias &&
  id.interfaceDigestValid &&
  id.sourceDigestValid &&
  id.treeOidValidNonZero &&
  id.contractDigestValid &&
  id.contractDigestMatches

/-- Strict Q07-05 semantic completeness check. -/
def semanticsComplete (sem : ContractRowSemantics) : Bool :=
  sem.validScope &&
  sem.hasSignature &&
  sem.hasSemanticProfile &&
  sem.preconditionsWellFormed &&
  natPos sem.postconditionsCount &&
  natEq sem.postconditionsCount sem.guaranteesCount &&
  sem.postconditionsEqGuarantees &&
  natPos sem.effectsCount &&
  sem.dependenciesDeclared &&
  sem.namedAssumptionsDeclared &&
  sem.hasMemoryFootprint &&
  sem.hasAliasDiscipline &&
  sem.hasRepresentationLayout &&
  sem.hasForeignContractRef

/-- Fail-closed `ContractRowIR` admission predicate aligned 1-to-1 with
    `libs/formal_bridge/proofs/q07_kernel.mbt::contract_row_ir_admissible`. -/
def contractRowAdmissible
    (isCanonicalSchema hasWhyML : Bool)
    (id : ContractRowIdentity)
    (sem : ContractRowSemantics) : Bool :=
  whymlFormatRejected isCanonicalSchema hasWhyML &&
  identityComplete id &&
  semanticsComplete sem

/-- Whether a caller dependency cites a callee's body or source digest instead of
    its canonical interface/contract digests (`Q07-08`). -/
def citesBodyOrSourceDigest (dep : CallerDepRef) (callee : CalleeRecord) : Bool :=
  (!natEq callee.bodyDigest callee.interfaceDigest &&
    !natEq callee.bodyDigest callee.contractDigest &&
    (natEq dep.citedInterfaceDigest callee.bodyDigest ||
      natEq dep.citedContractDigest callee.bodyDigest)) ||
  (!natEq callee.sourceDigest callee.interfaceDigest &&
    !natEq callee.sourceDigest callee.contractDigest &&
    (natEq dep.citedInterfaceDigest callee.sourceDigest ||
      natEq dep.citedContractDigest callee.sourceDigest))

/-- Fail-closed caller-to-callee interface digest binding predicate aligned 1-to-1
    with `libs/formal_bridge/proofs/q07_kernel.mbt::caller_interface_binding_admissible`. -/
def callerDepAdmissible (dep : CallerDepRef) (callee : CalleeRecord) : Bool :=
  callee.valid &&
  natEq dep.calleeRowId callee.rowId &&
  dep.usesInterfaceDigestKind &&
  !dep.usesBodyDigestKind &&
  dep.hasNonEmptyDigests &&
  natEq dep.citedInterfaceDigest callee.interfaceDigest &&
  natEq dep.citedContractDigest callee.contractDigest &&
  !citesBodyOrSourceDigest dep callee

/-- Body-only edit to a callee: updates implementation `bodyDigest` and whole-file
    `sourceDigest` while leaving `rowId`, `interfaceDigest`, `contractDigest`,
    and `valid` untouched (`Q07-08`). -/
def bodyOnlyEdit (callee : CalleeRecord) (newBodyDigest newSourceDigest : Nat) : CalleeRecord :=
  { callee with bodyDigest := newBodyDigest, sourceDigest := newSourceDigest }

private def sampleValidId : ContractRowIdentity :=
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

private def sampleValidSem : ContractRowSemantics :=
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

private theorem not_eq_and_eq_false (x a b : Nat) :
    (!natEq x a && !natEq x b && (natEq a x || natEq b x)) = false := by
  rw [natEq_symm a x, natEq_symm b x]
  cases natEq x a <;> cases natEq x b <;> rfl

/-- Q07-04: Every admitted `ContractRowIR` records non-empty target (matching language),
    row id, module path, symbol, stable goal alias, valid interface digest, source
    digest, non-zero tree OID, and matching canonical contract digest, under the
    canonical non-WhyML schema. -/
theorem contractRowIdentityFields
    (isCanonicalSchema hasWhyML : Bool)
    (id : ContractRowIdentity)
    (sem : ContractRowSemantics)
    (h_admit : contractRowAdmissible isCanonicalSchema hasWhyML id sem = true) :
    isCanonicalSchema = true ∧
    hasWhyML = false ∧
    id.hasTarget = true ∧
    id.targetEqLanguage = true ∧
    id.hasRowId = true ∧
    id.hasModulePath = true ∧
    id.hasSymbol = true ∧
    id.hasStableGoalAlias = true ∧
    id.interfaceDigestValid = true ∧
    id.sourceDigestValid = true ∧
    id.treeOidValidNonZero = true ∧
    id.contractDigestValid = true ∧
    id.contractDigestMatches = true := by
  unfold contractRowAdmissible whymlFormatRejected identityComplete at h_admit
  simp only [Bool.and_eq_true, Bool.not_eq_true'] at h_admit
  rcases h_admit with ⟨⟨⟨h_canon, h_whyml⟩,
    ⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨h_t, h_tl⟩, h_id⟩, h_mod⟩, h_sym⟩, h_alias⟩, h_if⟩, h_src⟩, h_tree⟩, h_cdv⟩, h_cdm⟩⟩,
    _h_sem⟩
  exact ⟨h_canon, h_whyml, h_t, h_tl, h_id, h_mod, h_sym, h_alias, h_if, h_src, h_tree, h_cdv, h_cdm⟩

theorem contractRowIdentityFields_witness :
    ∃ (isCanonicalSchema hasWhyML : Bool)
      (id : ContractRowIdentity)
      (sem : ContractRowSemantics),
      contractRowAdmissible isCanonicalSchema hasWhyML id sem = true :=
  ⟨true, false, sampleValidId, sampleValidSem, rfl⟩

theorem contractRowIdentityFields_drop_admit :
    ∃ (isCanonicalSchema hasWhyML : Bool)
      (id : ContractRowIdentity)
      (sem : ContractRowSemantics),
      ¬ (contractRowAdmissible isCanonicalSchema hasWhyML id sem = true) ∧
      ¬ (isCanonicalSchema = true ∧
        hasWhyML = false ∧
        id.hasTarget = true ∧
        id.targetEqLanguage = true ∧
        id.hasRowId = true ∧
        id.hasModulePath = true ∧
        id.hasSymbol = true ∧
        id.hasStableGoalAlias = true ∧
        id.interfaceDigestValid = true ∧
        id.sourceDigestValid = true ∧
        id.treeOidValidNonZero = true ∧
        id.contractDigestValid = true ∧
        id.contractDigestMatches = true) :=
  ⟨true, false, { sampleValidId with hasStableGoalAlias := false }, sampleValidSem,
    (fun h => Bool.noConfusion h),
    (fun h => Bool.noConfusion h.2.2.2.2.2.2.2.1)⟩

/-- Q07-05: Every admitted `ContractRowIR` records valid scope, signature, semantic
    profile, well-formed preconditions, non-empty matching postconditions/guarantees,
    non-empty effects, declared dependencies, declared named assumptions, memory
    footprint, alias discipline, representation layout, and foreign contract ref. -/
theorem contractRowSemanticFields
    (isCanonicalSchema hasWhyML : Bool)
    (id : ContractRowIdentity)
    (sem : ContractRowSemantics)
    (h_admit : contractRowAdmissible isCanonicalSchema hasWhyML id sem = true) :
    sem.validScope = true ∧
    sem.hasSignature = true ∧
    sem.hasSemanticProfile = true ∧
    sem.preconditionsWellFormed = true ∧
    0 < sem.postconditionsCount ∧
    sem.postconditionsCount = sem.guaranteesCount ∧
    sem.postconditionsEqGuarantees = true ∧
    0 < sem.effectsCount ∧
    sem.dependenciesDeclared = true ∧
    sem.namedAssumptionsDeclared = true ∧
    sem.hasMemoryFootprint = true ∧
    sem.hasAliasDiscipline = true ∧
    sem.hasRepresentationLayout = true ∧
    sem.hasForeignContractRef = true := by
  unfold contractRowAdmissible semanticsComplete at h_admit
  simp only [Bool.and_eq_true] at h_admit
  rcases h_admit with ⟨_h_head,
    ⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨h_scope, h_sig⟩, h_prof⟩, h_pre⟩, h_ppos⟩, h_peq⟩, h_pstr⟩, h_eff⟩,
      h_deps⟩, h_na⟩, h_mem⟩, h_alias⟩, h_rep⟩, h_fcr⟩⟩
  exact ⟨h_scope, h_sig, h_prof, h_pre,
    (natPos_eq_true_iff _).mp h_ppos,
    (natEq_eq_true_iff _ _).mp h_peq,
    h_pstr,
    (natPos_eq_true_iff _).mp h_eff,
    h_deps, h_na, h_mem, h_alias, h_rep, h_fcr⟩

theorem contractRowSemanticFields_witness :
    ∃ (isCanonicalSchema hasWhyML : Bool)
      (id : ContractRowIdentity)
      (sem : ContractRowSemantics),
      contractRowAdmissible isCanonicalSchema hasWhyML id sem = true :=
  ⟨true, false, sampleValidId, sampleValidSem, rfl⟩

theorem contractRowSemanticFields_drop_admit :
    ∃ (isCanonicalSchema hasWhyML : Bool)
      (id : ContractRowIdentity)
      (sem : ContractRowSemantics),
      ¬ (contractRowAdmissible isCanonicalSchema hasWhyML id sem = true) ∧
      ¬ (sem.validScope = true ∧
        sem.hasSignature = true ∧
        sem.hasSemanticProfile = true ∧
        sem.preconditionsWellFormed = true ∧
        0 < sem.postconditionsCount ∧
        sem.postconditionsCount = sem.guaranteesCount ∧
        sem.postconditionsEqGuarantees = true ∧
        0 < sem.effectsCount ∧
        sem.dependenciesDeclared = true ∧
        sem.namedAssumptionsDeclared = true ∧
        sem.hasMemoryFootprint = true ∧
        sem.hasAliasDiscipline = true ∧
        sem.hasRepresentationLayout = true ∧
        sem.hasForeignContractRef = true) :=
  ⟨true, false, sampleValidId, { sampleValidSem with hasSemanticProfile := false },
    (fun h => Bool.noConfusion h),
    (fun h => Bool.noConfusion h.2.2.1)⟩

/-- Q07-08: Every admitted caller dependency binds strictly to callee row id and
    canonical interface & contract digests (never body digest, never name-only),
    and stays intact across arbitrary body-only callee edits that leave the
    callee's interface and contract digests unchanged. -/
theorem callerBindsInterfaceDigest
    (dep : CallerDepRef)
    (callee : CalleeRecord)
    (newBodyDigest newSourceDigest : Nat)
    (h_admit : callerDepAdmissible dep callee = true) :
    callee.valid = true ∧
    dep.calleeRowId = callee.rowId ∧
    dep.usesInterfaceDigestKind = true ∧
    dep.usesBodyDigestKind = false ∧
    dep.hasNonEmptyDigests = true ∧
    dep.citedInterfaceDigest = callee.interfaceDigest ∧
    dep.citedContractDigest = callee.contractDigest ∧
    callerDepAdmissible dep (bodyOnlyEdit callee newBodyDigest newSourceDigest) = true := by
  unfold callerDepAdmissible at h_admit ⊢
  simp only [Bool.and_eq_true, Bool.not_eq_true'] at h_admit
  rcases h_admit with ⟨⟨⟨⟨⟨⟨⟨h_valid, h_row_b⟩, h_ikind⟩, h_bkind⟩, h_nonempty⟩, h_iface_b⟩, h_contract_b⟩, _h_cites⟩
  have h_row : dep.calleeRowId = callee.rowId := (natEq_eq_true_iff _ _).mp h_row_b
  have h_iface : dep.citedInterfaceDigest = callee.interfaceDigest := (natEq_eq_true_iff _ _).mp h_iface_b
  have h_contract : dep.citedContractDigest = callee.contractDigest := (natEq_eq_true_iff _ _).mp h_contract_b
  refine ⟨h_valid, h_row, h_ikind, h_bkind, h_nonempty, h_iface, h_contract, ?_⟩
  unfold bodyOnlyEdit citesBodyOrSourceDigest
  rw [h_valid, h_row, h_ikind, h_bkind, h_nonempty, h_iface, h_contract]
  rw [natEq_refl callee.rowId, natEq_refl callee.interfaceDigest, natEq_refl callee.contractDigest]
  rw [not_eq_and_eq_false newBodyDigest callee.interfaceDigest callee.contractDigest]
  rw [not_eq_and_eq_false newSourceDigest callee.interfaceDigest callee.contractDigest]
  rfl

theorem callerBindsInterfaceDigest_witness :
    ∃ (dep : CallerDepRef) (callee : CalleeRecord) (_newBody _newSrc : Nat),
      callerDepAdmissible dep callee = true :=
  ⟨{ calleeRowId := 42
   , usesInterfaceDigestKind := true
   , usesBodyDigestKind := false
   , hasNonEmptyDigests := true
   , citedInterfaceDigest := 10
   , citedContractDigest := 20
   },
   { rowId := 42
   , interfaceDigest := 10
   , contractDigest := 20
   , bodyDigest := 30
   , sourceDigest := 40
   , valid := true
   },
   50, 60, rfl⟩

theorem callerBindsInterfaceDigest_drop_admit :
    ∃ (dep : CallerDepRef) (callee : CalleeRecord) (newBody newSrc : Nat),
      ¬ (callerDepAdmissible dep callee = true) ∧
      ¬ (callee.valid = true ∧
        dep.calleeRowId = callee.rowId ∧
        dep.usesInterfaceDigestKind = true ∧
        dep.usesBodyDigestKind = false ∧
        dep.hasNonEmptyDigests = true ∧
        dep.citedInterfaceDigest = callee.interfaceDigest ∧
        dep.citedContractDigest = callee.contractDigest ∧
        callerDepAdmissible dep (bodyOnlyEdit callee newBody newSrc) = true) :=
  ⟨{ calleeRowId := 42
   , usesInterfaceDigestKind := false
   , usesBodyDigestKind := true
   , hasNonEmptyDigests := true
   , citedInterfaceDigest := 30
   , citedContractDigest := 20
   },
   { rowId := 42
   , interfaceDigest := 10
   , contractDigest := 20
   , bodyDigest := 30
   , sourceDigest := 40
   , valid := true
   },
   50, 60,
   (fun h => Bool.noConfusion h),
   (fun h => Bool.noConfusion h.2.2.1)⟩

end ContractIRProofs
