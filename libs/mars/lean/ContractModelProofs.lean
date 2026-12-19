/-
  Silverfire v1.0.0 Q11 Contract Model, Propositional Witnesses, E4/E5 Release Path
  Linker, Contract-Digest Gate, and SoundnessRecord Release Gate Lean 4.36.0 Kernel Proofs
  (`libs/mars/lean/ContractModelProofs.lean`).

  Proves ALL 18 Wave-3 T12 L3 Lean obligations from `GAMEPLAN.md:189-213`:
    1.  `Q11-01`: `checkerRequireWitnessForAssumedProp`
    2.  `Q11-02`: `checkerRequireWitnessForForeignContract`
    3.  `Q11-03`: `checkerRequireWitnessForAxiomatizedItem`
    4.  `Q11-04`: `checkerExemptFlagAndHardnessWitness`
    5.  `Q11-06`: `checkerRequireJointGivenWitness`
    6.  `Q11-07`: `releaseLinkerFollowSelectedEdges`
    7.  `Q11-08`: `releaseLinkerFollowUndischargedGroup`
    8.  `Q11-09`: `releaseLinkerFailOnTargetOrActivePath`
    9.  `Q11-10`: `releaseLinkerFailOnAllGroupMembersFailed`
    10. `Q11-11`: `releaseLinkerUnknownOnUnsatisfiedObligation` (Erratum E5)
    11. `Q11-12`: `releaseLinkerUnknownOnOwedGivenPremise` (Erratum E4)
    12. `Q11-13`: `linkReceiptListUnsatisfiedPaths` (Erratum E5)
    13. `Q11-14`: `linkReceiptListLeftoverPremisesAndAssumptions`
    14. `Q11-15`: `linkReceiptRecordWeakestPathLevel`
    15. `Q11-16`: `releaseLinkerPreserveCallerLevelOnForeignContract`
    16. `Q11-17`: `proofGateRejectContractDigestChange`
    17. `Q11-18`: `proofGateRequireExpectedDigestList` (Erratum E5)
    18. `Q11-25`: `releaseGateBlockOnOpenBackendFault`

  Faithfully mirrors the production MoonBit implementation in
  `libs/mars/src/checker/q11_contract_model.mbt`,
  `libs/mars/src/checker/proofs/q11_kernel.mbt`, and
  `libs/evidence/soundness_record.mbt` with:
    - ZERO `sorry`
    - ZERO `native_decide`
    - ZERO `@[extern]`, `@[implemented_by]`, `unsafe`, or `partial` dependencies
      (passes `MarsAudit.lean` with empty trust budget `allow []`!)
    - Standard Lean 4 axioms ONLY (`propext`, `Classical.choice`, `Quot.sound`)
    - Positive non-vacuity witnesses (`*_witness`) AND premise-drop counterexamples
      (`*_drop_*`) for all 18 theorems.
-/

namespace ContractModelProofs

/-! ## Kernel-Pure Primitives (Zero `@[extern]` Runtime Dependencies) -/

/-- Kernel-pure structural equality on `Nat` (zero `@[extern]`). -/
def natEq (a b : Nat) : Bool :=
  match a with
  | Nat.zero =>
    match b with
    | Nat.zero => true
    | Nat.succ _ => false
  | Nat.succ a' =>
    match b with
    | Nat.zero => false
    | Nat.succ b' => natEq a' b'

/-- Kernel-pure existential predicate over a list. -/
def listAny {α : Type} (p : α → Bool) (xs : List α) : Bool :=
  match xs with
  | [] => false
  | x :: rest => p x || listAny p rest

/-- Kernel-pure universal predicate over a list. -/
def listAll {α : Type} (p : α → Bool) (xs : List α) : Bool :=
  match xs with
  | [] => true
  | x :: rest => p x && listAll p rest

/-- Kernel-pure membership test on `List Nat`. -/
def listMemNat (xs : List Nat) (target : Nat) : Bool :=
  listAny (fun x ↦ natEq x target) xs

/-- Kernel-pure list append (zero `@[extern]`). -/
def listAppend {α : Type} (xs ys : List α) : List α :=
  match xs with
  | [] => ys
  | x :: rest => x :: listAppend rest ys

/-- Kernel-pure flat-map over a list. -/
def listConcatMap {α β : Type} (f : α → List β) (xs : List α) : List β :=
  match xs with
  | [] => []
  | x :: rest => listAppend (f x) (listConcatMap f rest)

private theorem listAll_false_of_mem {α : Type} (p : α → Bool) {x : α} {xs : List α}
    (hmem : x ∈ xs) (hpx : p x = false) : listAll p xs = false := by
  induction hmem with
  | head _ => simp only [listAll, hpx, Bool.false_and]
  | tail _ _ ih => simp only [listAll, ih, Bool.and_false]

private theorem listAll_true_of_forall {α : Type} (p : α → Bool) :
    ∀ xs : List α, (∀ x, x ∈ xs → p x = true) → listAll p xs = true
  | [], _ => rfl
  | x :: xs, h => by
    have hx : p x = true := h x (List.Mem.head xs)
    have hxs : listAll p xs = true := listAll_true_of_forall p xs (fun y hy ↦ h y (List.Mem.tail x hy))
    simp only [listAll, hx, hxs, Bool.and_self]

private theorem listAny_of_mem {α : Type} (p : α → Bool) {x : α} {xs : List α}
    (hmem : x ∈ xs) (hpx : p x = true) : listAny p xs = true := by
  induction hmem with
  | head _ => simp only [listAny, hpx, Bool.true_or]
  | tail _ _ ih => simp only [listAny, ih, Bool.or_true]

private theorem mem_listAppend_left {α : Type} {x : α} {xs ys : List α}
    (h : x ∈ xs) : x ∈ listAppend xs ys := by
  induction h with
  | head _ => exact List.Mem.head _
  | tail _ _ ih => exact List.Mem.tail _ ih

private theorem mem_listAppend_right {α : Type} {x : α} (xs : List α) {ys : List α}
    (h : x ∈ ys) : x ∈ listAppend xs ys := by
  induction xs with
  | nil => exact h
  | cons a rest ih => exact List.Mem.tail a ih

private theorem mem_listConcatMap {α β : Type} (f : α → List β) {a : α} {b : β} {xs : List α}
    (ha : a ∈ xs) (hb : b ∈ f a) : b ∈ listConcatMap f xs := by
  induction ha with
  | head _ => exact mem_listAppend_left hb
  | tail _ _ ih => exact mem_listAppend_right _ ih

/-! ## Evidence Lattice & Propositional Witness Model (`Q11-01`..`Q11-06`) -/

/-- Non-upgradable 4-level Silverfire assurance lattice `L0 < L1 < L2 < L3`. -/
inductive EvidenceLevel where
  | l0
  | l1
  | l2
  | l3

/-- Kernel-pure structural lattice ordering `a ≤ b`. -/
def levelLe (a b : EvidenceLevel) : Bool :=
  EvidenceLevel.casesOn a
    true
    (EvidenceLevel.casesOn b false true true true)
    (EvidenceLevel.casesOn b false false true true)
    (EvidenceLevel.casesOn b false false false true)

/-- Kernel-pure lattice meet `min(a, b)`. -/
def levelMin (a b : EvidenceLevel) : EvidenceLevel :=
  match levelLe a b with
  | true => a
  | false => b

private theorem levelLe_refl (a : EvidenceLevel) : levelLe a a = true := by
  cases a <;> rfl

private theorem levelMin_le_left (a b : EvidenceLevel) : levelLe (levelMin a b) a = true := by
  cases a <;> cases b <;> rfl

private theorem levelMin_le_right (a b : EvidenceLevel) : levelLe (levelMin a b) b = true := by
  cases a <;> cases b <;> rfl

private theorem levelLe_trans {a b c : EvidenceLevel}
    (hab : levelLe a b = true) (hbc : levelLe b c = true) : levelLe a c = true := by
  cases a <;> cases b <;> cases c <;> simp_all [levelLe]

/-- Closed Q11-01..Q11-04 witness item categories. -/
inductive WitnessItemKind where
  | assumedProp
  | foreignContract
  | proofAxiomatized
  | trustCatalogFlag
  | hardnessOrHardware

/-- Closed Q11-05 witness Receipt provenance values. -/
inductive WitnessProvenance where
  | prototypeRuntime
  | formalInhabitation

/-- Backend-checked propositional witness Receipt (`silverfire-evidence/2`). -/
structure WitnessReceipt where
  targetRowId : Nat
  provenance : WitnessProvenance
  isJoint : Bool
  coveredPremises : List Nat
  passing : Bool
  treeValid : Bool

/-- MARS item evaluated for witness Receipt coverage (`Q11-01`..`Q11-04`). -/
structure WitnessItem where
  rowId : Nat
  kind : WitnessItemKind
  statesProgramValueProp : Bool
  witness? : Option WitnessReceipt

/-- Decide whether a MARS item requires a witness Receipt (mirrors `q11_witness_required_for_item`). -/
def requiresWitness (kind : WitnessItemKind) (statesProgVal : Bool) : Bool :=
  match statesProgVal with
  | true => true
  | false =>
    WitnessItemKind.casesOn kind
      true   -- assumedProp
      true   -- foreignContract
      true   -- proofAxiomatized
      false  -- trustCatalogFlag
      false  -- hardnessOrHardware

/-- Validate an attached Backend-checked witness Receipt for `rowId`. -/
def witnessReceiptValid (rowId : Nat) (w : WitnessReceipt) : Bool :=
  natEq w.targetRowId rowId && w.passing && w.treeValid

/-- Check propositional witness coverage for a single MARS item (`Q11-01`..`Q11-04`). -/
def checkItemWitness (item : WitnessItem) : Bool :=
  let req := requiresWitness item.kind item.statesProgramValueProp
  match item.witness? with
  | none => !req
  | some w => witnessReceiptValid item.rowId w

/-- Effective EvidenceLevel of an assumed program-value proposition (never raised above `L0`). -/
def assumedPropEffectiveLevel (_accepted : Bool) : EvidenceLevel := .l0

/-- Check one joint witness covering all `GIVEN` premises of a row simultaneously (`Q11-06`). -/
def checkJointGivenWitness
    (rowId : Nat) (givenPremises : List Nat) (jointWitness? : Option WitnessReceipt) : Bool :=
  match givenPremises with
  | [] => true
  | _ :: _ =>
    match jointWitness? with
    | none => false
    | some w =>
      w.isJoint &&
      witnessReceiptValid rowId w &&
      listAll (fun p ↦ listMemNat w.coveredPremises p) givenPremises

/-! ## Theorem 1 (`Q11-01`): `checkerRequireWitnessForAssumedProp` -/

/-- Q11-01: The MARS checker rejects any assumed program-value proposition lacking a witness
    Receipt, and keeps the effective assurance level at `L0`. -/
theorem checkerRequireWitnessForAssumedProp
    (item : WitnessItem)
    (h_kind : item.kind = .assumedProp)
    (h_missing : item.witness? = none) :
    checkItemWitness item = false ∧ assumedPropEffectiveLevel true = .l0 := by
  cases h_pv : item.statesProgramValueProp with
  | true =>
    simp only [checkItemWitness, requiresWitness, h_pv, h_missing, Bool.not_true,
      assumedPropEffectiveLevel, and_self]
  | false =>
    simp only [checkItemWitness, requiresWitness, h_pv, h_kind, h_missing, Bool.not_true,
      assumedPropEffectiveLevel, and_self]

theorem checkerRequireWitnessForAssumedProp_witness :
    ∃ item : WitnessItem, item.kind = .assumedProp ∧ item.witness? = none :=
  ⟨{ rowId := 1, kind := .assumedProp, statesProgramValueProp := true, witness? := none }, rfl, rfl⟩

theorem checkerRequireWitnessForAssumedProp_drop_missing :
    ∃ item : WitnessItem,
      item.kind = .assumedProp ∧
      ¬ (item.witness? = none) ∧
      ¬ (checkItemWitness item = false ∧ assumedPropEffectiveLevel true = .l0) := by
  let w : WitnessReceipt :=
    { targetRowId := 1, provenance := .prototypeRuntime, isJoint := false,
      coveredPremises := [], passing := true, treeValid := true }
  let item : WitnessItem :=
    { rowId := 1, kind := .assumedProp, statesProgramValueProp := true, witness? := some w }
  exact ⟨item, rfl, (fun h ↦ by cases h), (fun h ↦ Bool.noConfusion h.1)⟩

theorem checkerRequireWitnessForAssumedProp_drop_kind :
    ∃ item : WitnessItem,
      item.witness? = none ∧
      ¬ (item.kind = .assumedProp) ∧
      ¬ (checkItemWitness item = false ∧ assumedPropEffectiveLevel true = .l0) :=
  ⟨{ rowId := 1, kind := .trustCatalogFlag, statesProgramValueProp := false, witness? := none },
   rfl, (fun h ↦ by cases h), (fun h ↦ Bool.noConfusion h.1)⟩

/-! ## Theorem 2 (`Q11-02`): `checkerRequireWitnessForForeignContract` -/

/-- Q11-02: The MARS checker rejects any foreign contract row lacking a witness Receipt. -/
theorem checkerRequireWitnessForForeignContract
    (item : WitnessItem)
    (h_kind : item.kind = .foreignContract)
    (h_missing : item.witness? = none) :
    checkItemWitness item = false := by
  cases h_pv : item.statesProgramValueProp with
  | true => simp only [checkItemWitness, requiresWitness, h_pv, h_missing, Bool.not_true]
  | false => simp only [checkItemWitness, requiresWitness, h_pv, h_kind, h_missing, Bool.not_true]

theorem checkerRequireWitnessForForeignContract_witness :
    ∃ item : WitnessItem, item.kind = .foreignContract ∧ item.witness? = none :=
  ⟨{ rowId := 2, kind := .foreignContract, statesProgramValueProp := false, witness? := none }, rfl, rfl⟩

theorem checkerRequireWitnessForForeignContract_drop_missing :
    ∃ item : WitnessItem,
      item.kind = .foreignContract ∧
      ¬ (item.witness? = none) ∧
      ¬ (checkItemWitness item = false) := by
  let w : WitnessReceipt :=
    { targetRowId := 2, provenance := .formalInhabitation, isJoint := false,
      coveredPremises := [], passing := true, treeValid := true }
  let item : WitnessItem :=
    { rowId := 2, kind := .foreignContract, statesProgramValueProp := false, witness? := some w }
  exact ⟨item, rfl, (fun h ↦ by cases h), (fun h ↦ Bool.noConfusion h)⟩

theorem checkerRequireWitnessForForeignContract_drop_kind :
    ∃ item : WitnessItem,
      item.witness? = none ∧
      ¬ (item.kind = .foreignContract) ∧
      ¬ (checkItemWitness item = false) :=
  ⟨{ rowId := 2, kind := .hardnessOrHardware, statesProgramValueProp := false, witness? := none },
   rfl, (fun h ↦ by cases h), (fun h ↦ Bool.noConfusion h)⟩

/-! ## Theorem 3 (`Q11-03`): `checkerRequireWitnessForAxiomatizedItem` -/

/-- Q11-03: The MARS checker rejects any `proof_axiomatized` item lacking a witness Receipt. -/
theorem checkerRequireWitnessForAxiomatizedItem
    (item : WitnessItem)
    (h_kind : item.kind = .proofAxiomatized)
    (h_missing : item.witness? = none) :
    checkItemWitness item = false := by
  cases h_pv : item.statesProgramValueProp with
  | true => simp only [checkItemWitness, requiresWitness, h_pv, h_missing, Bool.not_true]
  | false => simp only [checkItemWitness, requiresWitness, h_pv, h_kind, h_missing, Bool.not_true]

theorem checkerRequireWitnessForAxiomatizedItem_witness :
    ∃ item : WitnessItem, item.kind = .proofAxiomatized ∧ item.witness? = none :=
  ⟨{ rowId := 3, kind := .proofAxiomatized, statesProgramValueProp := false, witness? := none }, rfl, rfl⟩

theorem checkerRequireWitnessForAxiomatizedItem_drop_missing :
    ∃ item : WitnessItem,
      item.kind = .proofAxiomatized ∧
      ¬ (item.witness? = none) ∧
      ¬ (checkItemWitness item = false) := by
  let w : WitnessReceipt :=
    { targetRowId := 3, provenance := .formalInhabitation, isJoint := false,
      coveredPremises := [], passing := true, treeValid := true }
  let item : WitnessItem :=
    { rowId := 3, kind := .proofAxiomatized, statesProgramValueProp := false, witness? := some w }
  exact ⟨item, rfl, (fun h ↦ by cases h), (fun h ↦ Bool.noConfusion h)⟩

theorem checkerRequireWitnessForAxiomatizedItem_drop_kind :
    ∃ item : WitnessItem,
      item.witness? = none ∧
      ¬ (item.kind = .proofAxiomatized) ∧
      ¬ (checkItemWitness item = false) :=
  ⟨{ rowId := 3, kind := .trustCatalogFlag, statesProgramValueProp := false, witness? := none },
   rfl, (fun h ↦ by cases h), (fun h ↦ Bool.noConfusion h)⟩

/-! ## Theorem 4 (`Q11-04`): `checkerExemptFlagAndHardnessWitness` -/

/-- Q11-04: The MARS checker does not require a witness Receipt for a trust-catalog flag row
    or a hardness/hardware TrustAssumption that does not state a program-value proposition. -/
theorem checkerExemptFlagAndHardnessWitness
    (item : WitnessItem)
    (h_exempt : item.kind = .trustCatalogFlag ∨ item.kind = .hardnessOrHardware)
    (h_not_prog : item.statesProgramValueProp = false)
    (h_no_witness : item.witness? = none) :
    requiresWitness item.kind item.statesProgramValueProp = false ∧
    checkItemWitness item = true := by
  cases h_exempt with
  | inl hf =>
    simp only [requiresWitness, checkItemWitness, h_not_prog, hf, h_no_witness, Bool.not_false,
      and_self]
  | inr hh =>
    simp only [requiresWitness, checkItemWitness, h_not_prog, hh, h_no_witness, Bool.not_false,
      and_self]

theorem checkerExemptFlagAndHardnessWitness_witness :
    ∃ item : WitnessItem,
      (item.kind = .trustCatalogFlag ∨ item.kind = .hardnessOrHardware) ∧
      item.statesProgramValueProp = false ∧
      item.witness? = none :=
  ⟨{ rowId := 4, kind := .trustCatalogFlag, statesProgramValueProp := false, witness? := none },
   Or.inl rfl, rfl, rfl⟩

theorem checkerExemptFlagAndHardnessWitness_drop_not_prog :
    ∃ item : WitnessItem,
      (item.kind = .trustCatalogFlag ∨ item.kind = .hardnessOrHardware) ∧
      item.witness? = none ∧
      ¬ (item.statesProgramValueProp = false) ∧
      ¬ (requiresWitness item.kind item.statesProgramValueProp = false ∧ checkItemWitness item = true) :=
  ⟨{ rowId := 4, kind := .trustCatalogFlag, statesProgramValueProp := true, witness? := none },
   Or.inl rfl, rfl, (fun h ↦ Bool.noConfusion h), (fun h ↦ Bool.noConfusion h.1)⟩

theorem checkerExemptFlagAndHardnessWitness_drop_exempt :
    ∃ item : WitnessItem,
      item.statesProgramValueProp = false ∧
      item.witness? = none ∧
      ¬ (item.kind = .trustCatalogFlag ∨ item.kind = .hardnessOrHardware) ∧
      ¬ (requiresWitness item.kind item.statesProgramValueProp = false ∧ checkItemWitness item = true) :=
  ⟨{ rowId := 4, kind := .foreignContract, statesProgramValueProp := false, witness? := none },
   rfl, rfl, (fun h ↦ by cases h with | inl h1 => cases h1 | inr h2 => cases h2),
   (fun h ↦ Bool.noConfusion h.1)⟩

/-! ## Theorem 5 (`Q11-06`): `checkerRequireJointGivenWitness` -/

/-- Q11-06: Whenever a row declares a `GIVEN` premise `p` and lacks one joint witness Receipt
    covering `p` (either no joint witness, a non-joint receipt, or omitting `p`), the checker
    rejects the row. -/
theorem checkerRequireJointGivenWitness
    (rowId : Nat)
    (givenPremises : List Nat)
    (p : Nat)
    (jointWitness? : Option WitnessReceipt)
    (h_mem : p ∈ givenPremises)
    (h_uncovered :
      match jointWitness? with
      | none => True
      | some w => w.isJoint = false ∨ listMemNat w.coveredPremises p = false) :
    checkJointGivenWitness rowId givenPremises jointWitness? = false := by
  cases h_gp : givenPremises with
  | nil =>
    rw [h_gp] at h_mem
    cases h_mem
  | cons hd tl =>
    cases h_jw : jointWitness? with
    | none =>
      simp only [checkJointGivenWitness]
    | some w =>
      rw [h_jw] at h_uncovered
      simp only [checkJointGivenWitness]
      cases h_uncovered with
      | inl h_not_joint =>
        simp only [h_not_joint, Bool.false_and]
      | inr h_not_cov =>
        have h_mem' : p ∈ hd :: tl := h_gp ▸ h_mem
        have h_all_false := listAll_false_of_mem (fun q ↦ listMemNat w.coveredPremises q) h_mem' h_not_cov
        simp only [h_all_false, Bool.and_false]

theorem checkerRequireJointGivenWitness_witness :
    ∃ (_rowId : Nat) (givenPremises : List Nat) (p : Nat) (jointWitness? : Option WitnessReceipt),
      p ∈ givenPremises ∧
      (match jointWitness? with
       | none => True
       | some w => w.isJoint = false ∨ listMemNat w.coveredPremises p = false) := by
  let partialW : WitnessReceipt :=
    { targetRowId := 6, provenance := .prototypeRuntime, isJoint := true,
      coveredPremises := [10], passing := true, treeValid := true }
  exact ⟨6, [10, 20], 20, some partialW, List.Mem.tail 10 (List.Mem.head []), Or.inr rfl⟩

theorem checkerRequireJointGivenWitness_drop_uncovered :
    ∃ (rowId : Nat) (givenPremises : List Nat) (p : Nat) (jointWitness? : Option WitnessReceipt),
      p ∈ givenPremises ∧
      ¬ (match jointWitness? with
         | none => True
         | some w => w.isJoint = false ∨ listMemNat w.coveredPremises p = false) ∧
      ¬ (checkJointGivenWitness rowId givenPremises jointWitness? = false) := by
  let jointW : WitnessReceipt :=
    { targetRowId := 6, provenance := .formalInhabitation, isJoint := true,
      coveredPremises := [10, 20], passing := true, treeValid := true }
  refine ⟨6, [10, 20], 20, some jointW, List.Mem.tail 10 (List.Mem.head []), ?_, fun h ↦ Bool.noConfusion h⟩
  intro h
  cases h with
  | inl h1 => exact Bool.noConfusion h1
  | inr h2 => exact Bool.noConfusion h2

/-! ## E4 / E5 Release Path Linker Model (`Q11-07`..`Q11-16`) -/

/-- Release linker verdict subset of the 10-word Silverfire EvidenceVerdict vocabulary. -/
inductive LinkVerdict where
  | passed
  | failed
  | unknown

/-- One `USES ANY` group with optional selected qualifying member. -/
structure UsesAnyGroup where
  members : List Nat
  selected? : Option Nat

/-- Release-link graph node (`plainUses`, `given`, `usesAny`). -/
structure LinkNode where
  nodeId : Nat
  level : EvidenceLevel
  plainUses : List Nat
  given : List Nat
  usesAny : List UsesAnyGroup

/-- Targets followed for a `USES ANY` group: ONLY `selected` when discharged (`Q11-07`),
    ALL `members` when undischarged (`Q11-08`). -/
def followedUsesAnyTargets (g : UsesAnyGroup) : List Nat :=
  match g.selected? with
  | some m => [m]
  | none => g.members

/-- All direct dependency targets followed from `node` by the release linker. -/
def directFollowedEdges (node : LinkNode) : List Nat :=
  listAppend node.plainUses
    (listAppend node.given (listConcatMap followedUsesAnyTargets node.usesAny))

/-! ## Theorem 6 (`Q11-07`): `releaseLinkerFollowSelectedEdges` -/

/-- Q11-07: The release linker follows every plain `USES` edge, every `GIVEN` edge,
    and the selected member of every discharged `USES ANY` group. -/
theorem releaseLinkerFollowSelectedEdges
    (node : LinkNode)
    (u g m : Nat)
    (grp : UsesAnyGroup)
    (h_u : u ∈ node.plainUses)
    (h_g : g ∈ node.given)
    (h_grp : grp ∈ node.usesAny)
    (h_sel : grp.selected? = some m) :
    u ∈ directFollowedEdges node ∧
    g ∈ directFollowedEdges node ∧
    m ∈ directFollowedEdges node := by
  refine ⟨?_, ?_, ?_⟩
  · exact mem_listAppend_left h_u
  · exact mem_listAppend_right _ (mem_listAppend_left h_g)
  · have hm : m ∈ followedUsesAnyTargets grp := by
      simp only [followedUsesAnyTargets, h_sel]
      exact List.Mem.head []
    exact mem_listAppend_right _ (mem_listAppend_right _ (mem_listConcatMap followedUsesAnyTargets h_grp hm))

theorem releaseLinkerFollowSelectedEdges_witness :
    ∃ (node : LinkNode) (u g m : Nat) (grp : UsesAnyGroup),
      u ∈ node.plainUses ∧ g ∈ node.given ∧ grp ∈ node.usesAny ∧ grp.selected? = some m := by
  let grp : UsesAnyGroup := { members := [30, 31], selected? := some 30 }
  let node : LinkNode := { nodeId := 1, level := .l3, plainUses := [10], given := [20], usesAny := [grp] }
  exact ⟨node, 10, 20, 30, grp, List.Mem.head [], List.Mem.head [], List.Mem.head [], rfl⟩

theorem releaseLinkerFollowSelectedEdges_drop_sel :
    ∃ (node : LinkNode) (u g m : Nat) (grp : UsesAnyGroup),
      u ∈ node.plainUses ∧ g ∈ node.given ∧ grp ∈ node.usesAny ∧
      ¬ (grp.selected? = some m) ∧
      ¬ (u ∈ directFollowedEdges node ∧ g ∈ directFollowedEdges node ∧ m ∈ directFollowedEdges node) := by
  let grp : UsesAnyGroup := { members := [30, 31], selected? := some 30 }
  let node : LinkNode := { nodeId := 1, level := .l3, plainUses := [10], given := [20], usesAny := [grp] }
  refine ⟨node, 10, 20, 31, grp, List.Mem.head [], List.Mem.head [], List.Mem.head [], ?_, ?_⟩
  · intro h
    have heq := Option.some.inj h
    cases heq
  · intro h
    have h31 : (31 : Nat) ∈ [10, 20, 30] := h.2.2
    cases h31 with
    | tail _ h2 =>
      cases h2 with
      | tail _ h3 =>
        cases h3 with
        | tail _ h4 => cases h4

/-! ## Theorem 7 (`Q11-08`): `releaseLinkerFollowUndischargedGroup` -/

/-- Q11-08: The release linker follows EVERY member of any `USES ANY` group that has
    no selected qualifying member (`selected? = none`). -/
theorem releaseLinkerFollowUndischargedGroup
    (node : LinkNode)
    (grp : UsesAnyGroup)
    (m : Nat)
    (h_grp : grp ∈ node.usesAny)
    (h_undischarged : grp.selected? = none)
    (h_mem : m ∈ grp.members) :
    m ∈ directFollowedEdges node := by
  have hm : m ∈ followedUsesAnyTargets grp := by
    simp only [followedUsesAnyTargets, h_undischarged]
    exact h_mem
  exact mem_listAppend_right _ (mem_listAppend_right _ (mem_listConcatMap followedUsesAnyTargets h_grp hm))

theorem releaseLinkerFollowUndischargedGroup_witness :
    ∃ (node : LinkNode) (grp : UsesAnyGroup) (m : Nat),
      grp ∈ node.usesAny ∧ grp.selected? = none ∧ m ∈ grp.members := by
  let grp : UsesAnyGroup := { members := [40, 41, 42], selected? := none }
  let node : LinkNode := { nodeId := 1, level := .l3, plainUses := [], given := [], usesAny := [grp] }
  exact ⟨node, grp, 41, List.Mem.head [], rfl, List.Mem.tail 40 (List.Mem.head [42])⟩

theorem releaseLinkerFollowUndischargedGroup_drop_undischarged :
    ∃ (node : LinkNode) (grp : UsesAnyGroup) (m : Nat),
      grp ∈ node.usesAny ∧ m ∈ grp.members ∧
      ¬ (grp.selected? = none) ∧
      ¬ (m ∈ directFollowedEdges node) := by
  let grp : UsesAnyGroup := { members := [40, 41], selected? := some 40 }
  let node : LinkNode := { nodeId := 1, level := .l3, plainUses := [], given := [], usesAny := [grp] }
  refine ⟨node, grp, 41, List.Mem.head [], List.Mem.tail 40 (List.Mem.head []),
    (fun h ↦ by cases h), ?_⟩
  intro h
  have h41 : (41 : Nat) ∈ [40] := h
  cases h41 with
  | tail _ h2 => cases h2

/-! ## Verdict Precedence Kernel (Errata E4 & E5, `Q11-09`..`Q11-12`) -/

/-- Signals summarizing release path traversal, contract-digest gate, and SoundnessRecord gate. -/
structure LinkEvalSignals where
  invalidInput : Bool
  targetOrActiveFailed : Bool
  undischargedGroupAllFailed : Bool
  hasUnsatisfiedObligation : Bool
  hasUnsatisfiedUnlistedGiven : Bool
  contractDigestOk : Bool
  soundnessGateOk : Bool

/-- Total E4/E5 release verdict function (exact mirror of `@proofs.q11_release_verdict_code`). -/
def computeReleaseVerdict (s : LinkEvalSignals) : LinkVerdict :=
  match s.invalidInput || !s.contractDigestOk || !s.soundnessGateOk ||
        s.targetOrActiveFailed || s.undischargedGroupAllFailed with
  | true => .failed
  | false =>
    match s.hasUnsatisfiedObligation || s.hasUnsatisfiedUnlistedGiven with
    | true => .unknown
    | false => .passed

/-- Predicate: `g` is a non-empty undischarged `USES ANY` group whose every member failed. -/
def groupAllMembersFailed (nodeFailed : Nat → Bool) (g : UsesAnyGroup) : Bool :=
  match g.selected? with
  | some _ => false
  | none =>
    match g.members with
    | [] => false
    | ms => listAll nodeFailed ms

/-- Predicate: at least one undischarged `USES ANY` group has all members reaching failure. -/
def anyUndischargedGroupAllFailed (nodeFailed : Nat → Bool) (groups : List UsesAnyGroup) : Bool :=
  listAny (groupAllMembersFailed nodeFailed) groups

/-! ## Theorem 8 (`Q11-09`): `releaseLinkerFailOnTargetOrActivePath` -/

/-- Q11-09: Whenever the 0-hop release target, a plain `USES` edge, a `GIVEN` edge, or a
    selected `USES ANY` member reaches a failed row, the linker returns `failed` (taking
    precedence over any `unknown` obligation or premise). -/
theorem releaseLinkerFailOnTargetOrActivePath
    (s : LinkEvalSignals)
    (h_active_fail : s.targetOrActiveFailed = true) :
    computeReleaseVerdict s = .failed := by
  simp only [computeReleaseVerdict, h_active_fail, Bool.or_true, Bool.true_or]

theorem releaseLinkerFailOnTargetOrActivePath_witness :
    ∃ s : LinkEvalSignals, s.targetOrActiveFailed = true :=
  ⟨{ invalidInput := false, targetOrActiveFailed := true, undischargedGroupAllFailed := false,
     hasUnsatisfiedObligation := true, hasUnsatisfiedUnlistedGiven := false,
     contractDigestOk := true, soundnessGateOk := true }, rfl⟩

theorem releaseLinkerFailOnTargetOrActivePath_drop_fail :
    ∃ s : LinkEvalSignals,
      ¬ (s.targetOrActiveFailed = true) ∧ ¬ (computeReleaseVerdict s = .failed) :=
  ⟨{ invalidInput := false, targetOrActiveFailed := false, undischargedGroupAllFailed := false,
     hasUnsatisfiedObligation := false, hasUnsatisfiedUnlistedGiven := false,
     contractDigestOk := true, soundnessGateOk := true },
   (fun h ↦ Bool.noConfusion h), (fun h ↦ by cases h)⟩

/-! ## Theorem 9 (`Q11-10`): `releaseLinkerFailOnAllGroupMembersFailed` -/

/-- Q11-10: When every member of a non-empty undischarged `USES ANY` group reaches a failed
    row, `anyUndischargedGroupAllFailed` holds and the release linker returns `failed`. -/
theorem releaseLinkerFailOnAllGroupMembersFailed
    (nodeFailed : Nat → Bool)
    (groups : List UsesAnyGroup)
    (grp : UsesAnyGroup)
    (m0 : Nat)
    (rest : List Nat)
    (s : LinkEvalSignals)
    (h_grp : grp ∈ groups)
    (h_undischarged : grp.selected? = none)
    (h_nonempty : grp.members = m0 :: rest)
    (h_all_fail : ∀ m, m ∈ grp.members → nodeFailed m = true)
    (h_bind : s.undischargedGroupAllFailed = anyUndischargedGroupAllFailed nodeFailed groups) :
    anyUndischargedGroupAllFailed nodeFailed groups = true ∧
    computeReleaseVerdict s = .failed := by
  have h_all_bool : listAll nodeFailed (m0 :: rest) = true :=
    listAll_true_of_forall nodeFailed (m0 :: rest) (fun m hm ↦ h_all_fail m (h_nonempty.symm ▸ hm))
  have h_g_fail : groupAllMembersFailed nodeFailed grp = true := by
    simp only [groupAllMembersFailed, h_undischarged, h_nonempty, h_all_bool]
  have h_any : anyUndischargedGroupAllFailed nodeFailed groups = true :=
    listAny_of_mem (groupAllMembersFailed nodeFailed) h_grp h_g_fail
  refine ⟨h_any, ?_⟩
  simp only [computeReleaseVerdict, h_bind, h_any, Bool.or_true]

theorem releaseLinkerFailOnAllGroupMembersFailed_witness :
    ∃ (nodeFailed : Nat → Bool) (groups : List UsesAnyGroup) (grp : UsesAnyGroup)
      (m0 : Nat) (rest : List Nat) (s : LinkEvalSignals),
      grp ∈ groups ∧ grp.selected? = none ∧ grp.members = m0 :: rest ∧
      (∀ m, m ∈ grp.members → nodeFailed m = true) ∧
      s.undischargedGroupAllFailed = anyUndischargedGroupAllFailed nodeFailed groups := by
  let grp : UsesAnyGroup := { members := [1, 2], selected? := none }
  let nf : Nat → Bool := fun _ ↦ true
  let s : LinkEvalSignals :=
    { invalidInput := false, targetOrActiveFailed := false,
      undischargedGroupAllFailed := anyUndischargedGroupAllFailed nf [grp],
      hasUnsatisfiedObligation := true, hasUnsatisfiedUnlistedGiven := false,
      contractDigestOk := true, soundnessGateOk := true }
  exact ⟨nf, [grp], grp, 1, [2], s, List.Mem.head [], rfl, rfl, (fun _ _ ↦ rfl), rfl⟩

theorem releaseLinkerFailOnAllGroupMembersFailed_drop_all_fail :
    ∃ (nodeFailed : Nat → Bool) (groups : List UsesAnyGroup) (grp : UsesAnyGroup)
      (m0 : Nat) (rest : List Nat) (s : LinkEvalSignals),
      grp ∈ groups ∧ grp.selected? = none ∧ grp.members = m0 :: rest ∧
      s.undischargedGroupAllFailed = anyUndischargedGroupAllFailed nodeFailed groups ∧
      ¬ (∀ m, m ∈ grp.members → nodeFailed m = true) ∧
      ¬ (anyUndischargedGroupAllFailed nodeFailed groups = true ∧ computeReleaseVerdict s = .failed) := by
  let grp : UsesAnyGroup := { members := [1, 2], selected? := none }
  let nf : Nat → Bool := fun n ↦ natEq n 1
  let s : LinkEvalSignals :=
    { invalidInput := false, targetOrActiveFailed := false,
      undischargedGroupAllFailed := anyUndischargedGroupAllFailed nf [grp],
      hasUnsatisfiedObligation := true, hasUnsatisfiedUnlistedGiven := false,
      contractDigestOk := true, soundnessGateOk := true }
  refine ⟨nf, [grp], grp, 1, [2], s, List.Mem.head [], rfl, rfl, rfl, ?_, fun h ↦ Bool.noConfusion h.1⟩
  intro hall
  have h2 := hall 2 (List.Mem.tail 1 (List.Mem.head []))
  exact Bool.noConfusion h2

/-! ## Theorem 10 (`Q11-11`, Erratum E5): `releaseLinkerUnknownOnUnsatisfiedObligation` -/

/-- Q11-11 (Erratum E5): When a release path reaches an unsatisfied release obligation and
    no failed rule applies, the release linker returns `unknown`. -/
theorem releaseLinkerUnknownOnUnsatisfiedObligation
    (s : LinkEvalSignals)
    (h_valid : s.invalidInput = false)
    (h_dig : s.contractDigestOk = true)
    (h_sr : s.soundnessGateOk = true)
    (h_no_active : s.targetOrActiveFailed = false)
    (h_no_grp : s.undischargedGroupAllFailed = false)
    (h_unsat : s.hasUnsatisfiedObligation = true) :
    computeReleaseVerdict s = .unknown := by
  simp only [computeReleaseVerdict, h_valid, h_dig, h_sr, h_no_active, h_no_grp, h_unsat,
    Bool.not_true, Bool.false_or, Bool.true_or]

theorem releaseLinkerUnknownOnUnsatisfiedObligation_witness :
    ∃ s : LinkEvalSignals,
      s.invalidInput = false ∧ s.contractDigestOk = true ∧ s.soundnessGateOk = true ∧
      s.targetOrActiveFailed = false ∧ s.undischargedGroupAllFailed = false ∧
      s.hasUnsatisfiedObligation = true :=
  ⟨{ invalidInput := false, targetOrActiveFailed := false, undischargedGroupAllFailed := false,
     hasUnsatisfiedObligation := true, hasUnsatisfiedUnlistedGiven := false,
     contractDigestOk := true, soundnessGateOk := true },
   rfl, rfl, rfl, rfl, rfl, rfl⟩

theorem releaseLinkerUnknownOnUnsatisfiedObligation_drop_no_active :
    ∃ s : LinkEvalSignals,
      s.invalidInput = false ∧ s.contractDigestOk = true ∧ s.soundnessGateOk = true ∧
      s.undischargedGroupAllFailed = false ∧ s.hasUnsatisfiedObligation = true ∧
      ¬ (s.targetOrActiveFailed = false) ∧ ¬ (computeReleaseVerdict s = .unknown) :=
  ⟨{ invalidInput := false, targetOrActiveFailed := true, undischargedGroupAllFailed := false,
     hasUnsatisfiedObligation := true, hasUnsatisfiedUnlistedGiven := false,
     contractDigestOk := true, soundnessGateOk := true },
   rfl, rfl, rfl, rfl, rfl, (fun h ↦ Bool.noConfusion h), (fun h ↦ by cases h)⟩

/-! ## Theorem 11 (`Q11-12`, Erratum E4): `releaseLinkerUnknownOnOwedGivenPremise` -/

/-- Q11-12 (Erratum E4): When a `GIVEN` premise is neither satisfied nor a listed named
    assumption and no failed rule applies, the release linker returns `unknown`. -/
theorem releaseLinkerUnknownOnOwedGivenPremise
    (s : LinkEvalSignals)
    (h_valid : s.invalidInput = false)
    (h_dig : s.contractDigestOk = true)
    (h_sr : s.soundnessGateOk = true)
    (h_no_active : s.targetOrActiveFailed = false)
    (h_no_grp : s.undischargedGroupAllFailed = false)
    (h_unlisted : s.hasUnsatisfiedUnlistedGiven = true) :
    computeReleaseVerdict s = .unknown := by
  simp only [computeReleaseVerdict, h_valid, h_dig, h_sr, h_no_active, h_no_grp, h_unlisted,
    Bool.not_true, Bool.false_or, Bool.or_true]

theorem releaseLinkerUnknownOnOwedGivenPremise_witness :
    ∃ s : LinkEvalSignals,
      s.invalidInput = false ∧ s.contractDigestOk = true ∧ s.soundnessGateOk = true ∧
      s.targetOrActiveFailed = false ∧ s.undischargedGroupAllFailed = false ∧
      s.hasUnsatisfiedUnlistedGiven = true :=
  ⟨{ invalidInput := false, targetOrActiveFailed := false, undischargedGroupAllFailed := false,
     hasUnsatisfiedObligation := false, hasUnsatisfiedUnlistedGiven := true,
     contractDigestOk := true, soundnessGateOk := true },
   rfl, rfl, rfl, rfl, rfl, rfl⟩

theorem releaseLinkerUnknownOnOwedGivenPremise_drop_no_active :
    ∃ s : LinkEvalSignals,
      s.invalidInput = false ∧ s.contractDigestOk = true ∧ s.soundnessGateOk = true ∧
      s.undischargedGroupAllFailed = false ∧ s.hasUnsatisfiedUnlistedGiven = true ∧
      ¬ (s.targetOrActiveFailed = false) ∧ ¬ (computeReleaseVerdict s = .unknown) :=
  ⟨{ invalidInput := false, targetOrActiveFailed := true, undischargedGroupAllFailed := false,
     hasUnsatisfiedObligation := false, hasUnsatisfiedUnlistedGiven := true,
     contractDigestOk := true, soundnessGateOk := true },
   rfl, rfl, rfl, rfl, rfl, (fun h ↦ Bool.noConfusion h), (fun h ↦ by cases h)⟩

/-! ## Link Receipt Completeness & Weakest Path Level (`Q11-13`..`Q11-16`) -/

/-- A traversed release path with its nodes, weakest level, and unsatisfied-obligation flag. -/
structure ReleasePath where
  nodes : List Nat
  weakestLevel : EvidenceLevel
  reachesUnsatisfied : Bool

/-- Link Receipt data structure recording unsatisfied paths, leftovers, and named assumptions. -/
structure LinkReceiptModel where
  unsatisfiedPaths : List (List Nat)
  leftoverPremises : List Nat
  activeAssumptions : List Nat

/-- Collect every release path reaching an unsatisfied release obligation (Erratum E5). -/
def collectUnsatisfiedPaths (paths : List ReleasePath) : List (List Nat) :=
  match paths with
  | [] => []
  | p :: rest =>
    match p.reachesUnsatisfied with
    | true => p.nodes :: collectUnsatisfiedPaths rest
    | false => collectUnsatisfiedPaths rest

/-- Emit a canonical LinkReceiptModel from traversed paths, leftover premises, and assumptions. -/
def emitLinkReceipt
    (paths : List ReleasePath) (leftovers : List Nat) (assumptions : List Nat) : LinkReceiptModel :=
  { unsatisfiedPaths := collectUnsatisfiedPaths paths
  , leftoverPremises := leftovers
  , activeAssumptions := assumptions
  }

/-- Fold weakest EvidenceLevel along a release path (`Q11-15`). -/
def computePathWeakestLevel (levels : List EvidenceLevel) : EvidenceLevel :=
  match levels with
  | [] => .l3
  | l :: rest => levelMin l (computePathWeakestLevel rest)

/-- Caller EvidenceLevel across a dependency edge (`Q11-16` vs plain `USES` `Q02-07`):
    - Discharged foreign contract (`isForeign = true`, `foreignDischarged = true`): preserves
      `callerBase` (never lowered to `depLevel`).
    - Undischarged foreign contract (`isForeign = true`, `foreignDischarged = false`): `l0`.
    - Plain non-foreign dependency (`isForeign = false`): `levelMin callerBase depLevel`. -/
def linkCallerEffectiveLevel
    (callerBase : EvidenceLevel)
    (isForeign : Bool)
    (foreignDischarged : Bool)
    (depLevel : EvidenceLevel) : EvidenceLevel :=
  match isForeign with
  | false => levelMin callerBase depLevel
  | true =>
    match foreignDischarged with
    | true => callerBase
    | false => .l0

/-! ## Theorem 12 (`Q11-13`, Erratum E5): `linkReceiptListUnsatisfiedPaths` -/

/-- Q11-13 (Erratum E5): Every traversed release path that reaches an unsatisfied release
    obligation is listed on the emitted link Receipt. -/
theorem linkReceiptListUnsatisfiedPaths
    (paths : List ReleasePath)
    (leftovers assumptions : List Nat)
    (p : ReleasePath)
    (h_mem : p ∈ paths)
    (h_unsat : p.reachesUnsatisfied = true) :
    p.nodes ∈ (emitLinkReceipt paths leftovers assumptions).unsatisfiedPaths := by
  simp only [emitLinkReceipt]
  induction h_mem with
  | head rest =>
    simp only [collectUnsatisfiedPaths, h_unsat]
    exact List.Mem.head _
  | tail hd rest ih =>
    cases hhd : hd.reachesUnsatisfied with
    | true =>
      simp only [collectUnsatisfiedPaths, hhd]
      exact List.Mem.tail _ ih
    | false =>
      simp only [collectUnsatisfiedPaths, hhd]
      exact ih

theorem linkReceiptListUnsatisfiedPaths_witness :
    ∃ (paths : List ReleasePath) (_leftovers _assumptions : List Nat) (p : ReleasePath),
      p ∈ paths ∧ p.reachesUnsatisfied = true := by
  let p : ReleasePath := { nodes := [1, 2, 3], weakestLevel := .l0, reachesUnsatisfied := true }
  exact ⟨[p], [], [], p, List.Mem.head [], rfl⟩

theorem linkReceiptListUnsatisfiedPaths_drop_unsat :
    ∃ (paths : List ReleasePath) (leftovers assumptions : List Nat) (p : ReleasePath),
      p ∈ paths ∧
      ¬ (p.reachesUnsatisfied = true) ∧
      ¬ (p.nodes ∈ (emitLinkReceipt paths leftovers assumptions).unsatisfiedPaths) := by
  let p : ReleasePath := { nodes := [1, 2], weakestLevel := .l3, reachesUnsatisfied := false }
  exact ⟨[p], [], [], p, List.Mem.head [], (fun h ↦ Bool.noConfusion h), (fun h ↦ by cases h)⟩

/-! ## Theorem 13 (`Q11-14`): `linkReceiptListLeftoverPremisesAndAssumptions` -/

/-- Q11-14: Every leftover premise and every active named assumption relied on by the release
    target is listed on the emitted link Receipt. -/
theorem linkReceiptListLeftoverPremisesAndAssumptions
    (paths : List ReleasePath)
    (leftovers assumptions : List Nat)
    (lp a : Nat)
    (h_lp : lp ∈ leftovers)
    (h_a : a ∈ assumptions) :
    lp ∈ (emitLinkReceipt paths leftovers assumptions).leftoverPremises ∧
    a ∈ (emitLinkReceipt paths leftovers assumptions).activeAssumptions :=
  ⟨h_lp, h_a⟩

theorem linkReceiptListLeftoverPremisesAndAssumptions_witness :
    ∃ (_paths : List ReleasePath) (leftovers assumptions : List Nat) (lp a : Nat),
      lp ∈ leftovers ∧ a ∈ assumptions :=
  ⟨[], [101], [201], 101, 201, List.Mem.head [], List.Mem.head []⟩

theorem linkReceiptListLeftoverPremisesAndAssumptions_drop_assumption :
    ∃ (paths : List ReleasePath) (leftovers assumptions : List Nat) (lp a : Nat),
      lp ∈ leftovers ∧
      ¬ (a ∈ assumptions) ∧
      ¬ (lp ∈ (emitLinkReceipt paths leftovers assumptions).leftoverPremises ∧
         a ∈ (emitLinkReceipt paths leftovers assumptions).activeAssumptions) :=
  ⟨[], [101], [], 101, 201, List.Mem.head [], (fun h ↦ by cases h), (fun h ↦ by cases h.2)⟩

/-! ## Theorem 14 (`Q11-15`): `linkReceiptRecordWeakestPathLevel` -/

/-- Q11-15: The weakest level recorded for a release path is bounded above by the EvidenceLevel
    of EVERY row along that path (so a path traversing a discharged `L2` foreign contract can
    never report `L3`). -/
theorem linkReceiptRecordWeakestPathLevel
    (levels : List EvidenceLevel)
    (l : EvidenceLevel)
    (h_mem : l ∈ levels) :
    levelLe (computePathWeakestLevel levels) l = true := by
  induction h_mem with
  | head rest =>
    simp only [computePathWeakestLevel]
    exact levelMin_le_left l (computePathWeakestLevel rest)
  | tail hd _ ih =>
    simp only [computePathWeakestLevel]
    exact levelLe_trans (levelMin_le_right hd _) ih

theorem linkReceiptRecordWeakestPathLevel_witness :
    ∃ (levels : List EvidenceLevel) (l : EvidenceLevel), l ∈ levels :=
  ⟨[.l3, .l2], .l2, List.Mem.tail EvidenceLevel.l3 (List.Mem.head [])⟩

theorem linkReceiptRecordWeakestPathLevel_drop_mem :
    ∃ (levels : List EvidenceLevel) (l : EvidenceLevel),
      ¬ (l ∈ levels) ∧ ¬ (levelLe (computePathWeakestLevel levels) l = true) :=
  ⟨[.l3], .l2, (fun h ↦ by cases h with | tail _ h2 => cases h2), (fun h ↦ Bool.noConfusion h)⟩

/-! ## Theorem 15 (`Q11-16`): `releaseLinkerPreserveCallerLevelOnForeignContract` -/

/-- Q11-16: A discharged foreign contract (e.g., `L2`) never lowers the caller's own
    EvidenceLevel (`L3`), while the link Receipt weakest-level field along the path records
    at most the foreign contract's level. -/
theorem releaseLinkerPreserveCallerLevelOnForeignContract
    (callerBase foreignLevel : EvidenceLevel)
    (isForeign foreignDischarged : Bool)
    (h_foreign : isForeign = true)
    (h_discharged : foreignDischarged = true) :
    linkCallerEffectiveLevel callerBase isForeign foreignDischarged foreignLevel = callerBase ∧
    levelLe (computePathWeakestLevel [callerBase, foreignLevel]) foreignLevel = true := by
  refine ⟨?_, ?_⟩
  · simp only [linkCallerEffectiveLevel, h_foreign, h_discharged]
  · exact linkReceiptRecordWeakestPathLevel [callerBase, foreignLevel] foreignLevel
      (List.Mem.tail callerBase (List.Mem.head []))

theorem releaseLinkerPreserveCallerLevelOnForeignContract_witness :
    ∃ (_callerBase _foreignLevel : EvidenceLevel) (isForeign foreignDischarged : Bool),
      isForeign = true ∧ foreignDischarged = true :=
  ⟨.l3, .l2, true, true, rfl, rfl⟩

theorem releaseLinkerPreserveCallerLevelOnForeignContract_drop_foreign :
    ∃ (callerBase foreignLevel : EvidenceLevel) (isForeign foreignDischarged : Bool),
      foreignDischarged = true ∧
      ¬ (isForeign = true) ∧
      ¬ (linkCallerEffectiveLevel callerBase isForeign foreignDischarged foreignLevel = callerBase ∧
         levelLe (computePathWeakestLevel [callerBase, foreignLevel]) foreignLevel = true) :=
  ⟨.l3, .l2, false, true, rfl, (fun h ↦ Bool.noConfusion h), (fun h ↦ by cases h.1)⟩

theorem releaseLinkerPreserveCallerLevelOnForeignContract_drop_discharged :
    ∃ (callerBase foreignLevel : EvidenceLevel) (isForeign foreignDischarged : Bool),
      isForeign = true ∧
      ¬ (foreignDischarged = true) ∧
      ¬ (linkCallerEffectiveLevel callerBase isForeign foreignDischarged foreignLevel = callerBase ∧
         levelLe (computePathWeakestLevel [callerBase, foreignLevel]) foreignLevel = true) :=
  ⟨.l3, .l2, true, false, rfl, (fun h ↦ Bool.noConfusion h), (fun h ↦ by cases h.1)⟩

/-! ## Contract-Digest Proof Gate (`Q11-17`, `Q11-18`) -/

/-- Symbol-to-contract-digest binding (`Q11-17`, `Q11-18`). -/
structure DigestPair where
  symId : Nat
  digest : Nat

/-- Look up the expected contract digest for `symId`. -/
def lookupExpectedDigest (expected : List DigestPair) (symId : Nat) : Option Nat :=
  match expected with
  | [] => none
  | p :: rest =>
    match natEq p.symId symId with
    | true => some p.digest
    | false => lookupExpectedDigest rest symId

/-- Verify one actual symbol contract digest against the expected list (`Q11-17`). -/
def checkSymbolContractDigest (expected : List DigestPair) (actual : DigestPair) : Bool :=
  match lookupExpectedDigest expected actual.symId with
  | none => false
  | some expDig => natEq expDig actual.digest

/-- Contract-digest proof gate (`Q11-17`, `Q11-18`): requires a non-empty expected digest list
    AND exact digest equality for every symbol. -/
def checkContractDigestGate (expected actuals : List DigestPair) : Bool :=
  match expected with
  | [] => false
  | _ :: _ => listAll (checkSymbolContractDigest expected) actuals

/-! ## Theorem 16 (`Q11-17`): `proofGateRejectContractDigestChange` -/

/-- Q11-17: Any symbol whose actual contract digest differs from its expected digest in the
    release target contract digest list is strictly rejected by the proof gate. -/
theorem proofGateRejectContractDigestChange
    (expected actuals : List DigestPair)
    (actual : DigestPair)
    (expDig : Nat)
    (h_mem : actual ∈ actuals)
    (h_lookup : lookupExpectedDigest expected actual.symId = some expDig)
    (h_diff : natEq expDig actual.digest = false) :
    checkContractDigestGate expected actuals = false := by
  cases expected with
  | nil => rfl
  | cons hd tl =>
    have h_bad : checkSymbolContractDigest (hd :: tl) actual = false := by
      simp only [checkSymbolContractDigest, h_lookup, h_diff]
    exact listAll_false_of_mem (checkSymbolContractDigest (hd :: tl)) h_mem h_bad

theorem proofGateRejectContractDigestChange_witness :
    ∃ (expected actuals : List DigestPair) (actual : DigestPair) (expDig : Nat),
      actual ∈ actuals ∧
      lookupExpectedDigest expected actual.symId = some expDig ∧
      natEq expDig actual.digest = false := by
  let exp : DigestPair := { symId := 1, digest := 100 }
  let act : DigestPair := { symId := 1, digest := 200 }
  exact ⟨[exp], [act], act, 100, List.Mem.head [], rfl, rfl⟩

theorem proofGateRejectContractDigestChange_drop_diff :
    ∃ (expected actuals : List DigestPair) (actual : DigestPair) (expDig : Nat),
      actual ∈ actuals ∧
      lookupExpectedDigest expected actual.symId = some expDig ∧
      ¬ (natEq expDig actual.digest = false) ∧
      ¬ (checkContractDigestGate expected actuals = false) := by
  let exp : DigestPair := { symId := 1, digest := 100 }
  let act : DigestPair := { symId := 1, digest := 100 }
  exact ⟨[exp], [act], act, 100, List.Mem.head [], rfl,
    (fun h ↦ Bool.noConfusion h), (fun h ↦ Bool.noConfusion h)⟩

/-! ## Theorem 17 (`Q11-18`): `proofGateRequireExpectedDigestList` -/

/-- Q11-18 (Erratum E5): The proof gate strictly rejects any release target supplying an
    empty expected contract digest list. -/
theorem proofGateRequireExpectedDigestList
    (expected actuals : List DigestPair)
    (h_empty : expected = []) :
    checkContractDigestGate expected actuals = false := by
  simp only [h_empty, checkContractDigestGate]

theorem proofGateRequireExpectedDigestList_witness :
    ∃ (expected _actuals : List DigestPair), expected = [] :=
  ⟨[], [{ symId := 1, digest := 100 }], rfl⟩

theorem proofGateRequireExpectedDigestList_drop_empty :
    ∃ (expected actuals : List DigestPair),
      ¬ (expected = []) ∧ ¬ (checkContractDigestGate expected actuals = false) := by
  let p : DigestPair := { symId := 1, digest := 100 }
  exact ⟨[p], [p], (fun h ↦ by cases h), (fun h ↦ Bool.noConfusion h)⟩

/-! ## SoundnessRecord Release Gate Blocker (`Q11-25`) -/

/-- SoundnessRecord entry projection relevant to Backend release blocking (`Q11-25`). -/
structure SoundnessFault where
  backendId : Nat
  isOpen : Bool

/-- Whether Backend `bid` has at least one open soundness fault in `faults`. -/
def backendHasOpenFault (faults : List SoundnessFault) (bid : Nat) : Bool :=
  listAny (fun f ↦ natEq f.backendId bid && f.isOpen) faults

/-- Release Gate soundness check (`Q11-25`): permits release iff the ledger is valid AND
    zero Backends in `usedBackends` have an open soundness fault. -/
def releaseGateSoundnessAllowed
    (ledgerValid : Bool) (faults : List SoundnessFault) (usedBackends : List Nat) : Bool :=
  ledgerValid && listAll (fun b ↦ !(backendHasOpenFault faults b)) usedBackends

/-! ## Theorem 18 (`Q11-25`): `releaseGateBlockOnOpenBackendFault` -/

/-- Q11-25: Whenever a Backend used by a release target has an open soundness fault in
    `SoundnessRecord`, the release Gate strictly blocks the release (`= false`). -/
theorem releaseGateBlockOnOpenBackendFault
    (ledgerValid : Bool)
    (faults : List SoundnessFault)
    (usedBackends : List Nat)
    (b : Nat)
    (f : SoundnessFault)
    (h_used : b ∈ usedBackends)
    (h_fault : f ∈ faults)
    (h_same : natEq f.backendId b = true)
    (h_open : f.isOpen = true) :
    releaseGateSoundnessAllowed ledgerValid faults usedBackends = false := by
  have hf_match : (natEq f.backendId b && f.isOpen) = true := by
    simp only [h_same, h_open, Bool.and_self]
  have h_has_open : backendHasOpenFault faults b = true :=
    listAny_of_mem (fun (x : SoundnessFault) ↦ natEq x.backendId b && x.isOpen) h_fault hf_match
  have h_not_clean : (!backendHasOpenFault faults b) = false := by
    simp only [h_has_open, Bool.not_true]
  have h_all_false :=
    listAll_false_of_mem (fun x ↦ !backendHasOpenFault faults x) h_used h_not_clean
  simp only [releaseGateSoundnessAllowed, h_all_false, Bool.and_false]

theorem releaseGateBlockOnOpenBackendFault_witness :
    ∃ (_ledgerValid : Bool) (faults : List SoundnessFault) (usedBackends : List Nat)
      (b : Nat) (f : SoundnessFault),
      b ∈ usedBackends ∧ f ∈ faults ∧ natEq f.backendId b = true ∧ f.isOpen = true := by
  let f : SoundnessFault := { backendId := 7, isOpen := true }
  exact ⟨true, [f], [1, 7], 7, f, List.Mem.tail 1 (List.Mem.head []), List.Mem.head [], rfl, rfl⟩

theorem releaseGateBlockOnOpenBackendFault_drop_used :
    ∃ (ledgerValid : Bool) (faults : List SoundnessFault) (usedBackends : List Nat)
      (b : Nat) (f : SoundnessFault),
      f ∈ faults ∧ natEq f.backendId b = true ∧ f.isOpen = true ∧
      ¬ (b ∈ usedBackends) ∧
      ¬ (releaseGateSoundnessAllowed ledgerValid faults usedBackends = false) := by
  let f : SoundnessFault := { backendId := 7, isOpen := true }
  exact ⟨true, [f], [1], 7, f, List.Mem.head [], rfl, rfl,
    (fun h ↦ by cases h with | tail _ h2 => cases h2),
    (fun h ↦ Bool.noConfusion h)⟩

theorem releaseGateBlockOnOpenBackendFault_drop_open :
    ∃ (ledgerValid : Bool) (faults : List SoundnessFault) (usedBackends : List Nat)
      (b : Nat) (f : SoundnessFault),
      b ∈ usedBackends ∧ f ∈ faults ∧ natEq f.backendId b = true ∧
      ¬ (f.isOpen = true) ∧
      ¬ (releaseGateSoundnessAllowed ledgerValid faults usedBackends = false) := by
  let f : SoundnessFault := { backendId := 7, isOpen := false }
  exact ⟨true, [f], [7], 7, f, List.Mem.head [], List.Mem.head [], rfl,
    (fun h ↦ Bool.noConfusion h), (fun h ↦ Bool.noConfusion h)⟩

end ContractModelProofs
