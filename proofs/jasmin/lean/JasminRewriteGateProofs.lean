/-
  Silverfire v1.0.0 Stage 5/6 Jasmin Rewrite Gate, Search Feedback Classifier,
  and Crypto Pack AArch64 L1 Cap — Lean 4.36.0 Kernel Proofs
  (`proofs/jasmin/lean/JasminRewriteGateProofs.lean`).

  Proves all 6 Wave-4 T15 L3 theorems:
    1. `JasminRewriteGateProofs.rewriteGateRequiresEasyCryptEquiv` (`Q12-04`)
    2. `JasminRewriteGateProofs.rewriteGateMissingObsIsNeedsRun` (`Q12-13`)
    3. `JasminRewriteGateProofs.rewriteGatePreservesSlhAndFlags` (`Q12-08`, `Q12-09`, `Q12-11`)
    4. `JasminRewriteGateProofs.rewriteGateCapsAArch64AtL1` (`Q12-20`)
    5. `JasminRewriteGateProofs.rewriteGateRejectsUnreproducedCounterexample` (`Q12-15`)
    6. `JasminRewriteGateProofs.rewriteGateRejectsProofGoalAsCounterexample` (`Q12-16`)

  Faithfully mirrors the production MoonBit checker in
  `libs/crypto_jasmin/rewrite_gate/` and dual-prelude kernel
  `libs/crypto_jasmin/rewrite_gate/proofs/rewrite_gate_kernel.mbt` with:
    - ZERO `sorry`
    - ZERO `native_decide`
    - ZERO `@[extern]`, `@[implemented_by]`, `unsafe`, or `partial` dependencies
      (passes `libs/mars/lean/MarsAudit.lean` with empty trust budget `allow []`!)
    - Standard Lean 4 axioms ONLY (zero custom axioms)
    - Positive non-vacuity witnesses (`*_witness`) AND premise-drop counterexamples
      (`*_drop_*`) for every theorem.
-/

namespace JasminRewriteGateProofs

/-! ## Kernel-Pure Primitives (Zero `@[extern]` Runtime Dependencies) -/

/-- Kernel-pure check that a `Nat` equals `Nat.zero`. -/
def isZeroNat (n : Nat) : Bool :=
  Nat.casesOn n true (fun _ ↦ false)

/-- Kernel-pure universal predicate over a list. -/
def listAll {α : Type} (p : α → Bool) (xs : List α) : Bool :=
  match xs with
  | [] => true
  | x :: rest => p x && listAll p rest

private def boolTrueP : Bool → Prop
  | true => True
  | false => False

private theorem false_eq_true_absurd (h : false = true) : False :=
  Eq.mp (congrArg boolTrueP h.symm) trivial

private theorem and_split {a b : Bool} (h : (a && b) = true) : a = true ∧ b = true := by
  cases a with
  | false => exact False.elim (false_eq_true_absurd h)
  | true =>
    cases b with
    | false => exact False.elim (false_eq_true_absurd h)
    | true => exact ⟨rfl, rfl⟩

private theorem not_eq_true_implies_false {b : Bool} (h : (!b) = true) : b = false := by
  cases b with
  | false => rfl
  | true => exact False.elim (false_eq_true_absurd h)

private theorem isZeroNat_eq_true_implies_zero (n : Nat) :
    isZeroNat n = true → n = Nat.zero :=
  Nat.casesOn (motive := fun k ↦ isZeroNat k = true → k = Nat.zero) n
    (fun _ ↦ rfl)
    (fun _ h ↦ False.elim (false_eq_true_absurd h))

private theorem listAll_true_of_mem {α : Type} (p : α → Bool) {x : α} {xs : List α}
    (hall : listAll p xs = true) (hmem : x ∈ xs) : p x = true := by
  induction hmem with
  | head _ =>
    exact (and_split hall).1
  | tail _ _ ih =>
    exact ih (and_split hall).2

/-! ## Rewrite Gate, Search Feedback, and Crypto Pack AArch64 Model -/

/-- Rewrite gate disposition status (`Q12-04`, `Q12-13`). -/
inductive GateDecision where
  | accepted
  | needsRun
  | rejected

private def isAcceptedP : GateDecision → Prop
  | .accepted => True
  | .needsRun => False
  | .rejected => False

private def isNeedsRunP : GateDecision → Prop
  | .accepted => False
  | .needsRun => True
  | .rejected => False

private theorem needsRun_ne_accepted (h : GateDecision.needsRun = GateDecision.accepted) : False :=
  Eq.mp (congrArg isAcceptedP h.symm) trivial

private theorem rejected_ne_accepted (h : GateDecision.rejected = GateDecision.accepted) : False :=
  Eq.mp (congrArg isAcceptedP h.symm) trivial

private theorem accepted_ne_needsRun (h : GateDecision.accepted = GateDecision.needsRun) : False :=
  Eq.mp (congrArg isNeedsRunP h.symm) trivial

private def isZeroNatP (n : Nat) : Prop :=
  Nat.casesOn n True (fun _ ↦ False)

private theorem succ_ne_zero (n : Nat) (h : Nat.succ n = Nat.zero) : False :=
  Eq.mp (congrArg isZeroNatP h.symm) trivial

/-- Four-tier non-upgradable evidence lattice (`L0`..`L3`). -/
inductive EvidenceLevel where
  | l0
  | l1
  | l2
  | l3

/-- Target architecture (`Q12-19`, `Q12-20`). -/
inductive TargetArch where
  | x86_64
  | aarch64
  | rv64
  | thumb2

/-- Search feedback event origin (`Q12-15`, `Q12-16`). -/
inductive FeedbackOrigin where
  | differentialTest
  | easyCryptProofGoal
  | abstractSolverFailure
  | irreproducibleTrace

/-- Search feedback classification (`Q12-15`, `Q12-16`). -/
inductive FeedbackKind where
  | counterexample
  | diagnostic

/-- Structural predicate: true iff level is `L2` or `L3`. -/
def levelAtLeastL2 (lv : EvidenceLevel) : Bool :=
  EvidenceLevel.casesOn lv false false true true

/-- Structural predicate: true iff level is at least `L1` (`L1`, `L2`, or `L3`). -/
def levelAtLeastL1 (lv : EvidenceLevel) : Bool :=
  EvidenceLevel.casesOn lv false true true true

/-- Structural predicate: true iff level is at most `L1` (`L0` or `L1`). -/
def levelAtMostL1 (lv : EvidenceLevel) : Bool :=
  EvidenceLevel.casesOn lv true true false false

/-- Structural predicate: true iff target architecture is `x86-64`. -/
def isX86_64 (a : TargetArch) : Bool :=
  TargetArch.casesOn a true false false false

/-- Structural predicate: true iff target architecture is `AArch64`. -/
def isAArch64 (a : TargetArch) : Bool :=
  TargetArch.casesOn a false true false false

/-- Structural predicate: true iff feedback origin is `differentialTest`. -/
def isDifferentialTest (o : FeedbackOrigin) : Bool :=
  FeedbackOrigin.casesOn o true false false false

/-- Structural predicate: true iff feedback origin is `easyCryptProofGoal`. -/
def isProofGoal (o : FeedbackOrigin) : Bool :=
  FeedbackOrigin.casesOn o false true false false

/-- Structural predicate: true iff feedback is tagged as `counterexample`. -/
def isCounterexample (k : FeedbackKind) : Bool :=
  FeedbackKind.casesOn k true false

/-- EasyCrypt relational equivalence receipt observation (`Q12-04`). -/
structure EasyCryptEquivObs where
  present : Bool
  gateVerified : Bool
  isEvidence : Bool
  isProved : Bool
  level : EvidenceLevel
  treeMatch : Bool
  dirtyCount : Nat
  isJasmin2Ec : Bool
  refSubjectMatch : Bool
  candDigestMatch : Bool

/-- Single observation receipt (`Q12-05`, `Q12-06`, `Q12-07`, `Q12-10`, `Q12-14`). -/
structure SingleObs where
  present : Bool
  gateVerified : Bool
  isEvidence : Bool
  isPassing : Bool
  level : EvidenceLevel
  treeMatch : Bool
  dirtyCount : Nat
  slotMatch : Bool
  candDigestMatch : Bool

/-- Full candidate rewrite state inspected by `evaluateRewriteGate` (`Q12-04`..`Q12-14`). -/
structure RewriteCandidateState where
  arch : TargetArch
  jasmincPinOk : Bool
  refDigestsOk : Bool
  ecEquiv : EasyCryptEquivObs
  ctDoit : SingleObs
  ctSct : SingleObs
  checkSafety : SingleObs
  binaryErasure : SingleObs
  missingSlhOps : Nat
  slhCountShortfalls : Nat
  stackZeroMatch : Bool
  compileFlagsMatch : Bool
  reproBuildsMatch : Bool
  hasNewInstr : Bool
  hwDiff : SingleObs
  hwDiffCoversAllNew : Bool

/-- Crypto domain pack entry (`Q12-20`). -/
structure PackEntry where
  arch : TargetArch
  level : EvidenceLevel
  definesRewriteLane : Bool

/-- Search service feedback payload (`Q12-15`, `Q12-16`). -/
structure SearchFeedback where
  origin : FeedbackOrigin
  kind : FeedbackKind
  reproduced : Bool
  hasConcreteInput : Bool
  outputsDiverge : Bool

/-- `Q12-13`: True iff ANY required observation receipt is absent (including
    `hwDiff` whenever `hasNewInstr = true`). -/
def hasMissingObservation (c : RewriteCandidateState) : Bool :=
  !c.ecEquiv.present ||
  !c.ctDoit.present ||
  !c.ctSct.present ||
  !c.checkSafety.present ||
  !c.binaryErasure.present ||
  (c.hasNewInstr && !c.hwDiff.present)

/-- `Q12-04`: EasyCrypt relational equivalence admissibility. -/
def easyCryptEquivAdmissible (o : EasyCryptEquivObs) : Bool :=
  o.present &&
  o.gateVerified &&
  o.isEvidence &&
  o.isProved &&
  levelAtLeastL2 o.level &&
  o.treeMatch &&
  isZeroNat o.dirtyCount &&
  o.isJasmin2Ec &&
  o.refSubjectMatch &&
  o.candDigestMatch

/-- `Q12-05`, `Q12-06`, `Q12-07`, `Q12-10`, `Q12-14`: Observation admissibility. -/
def singleObsAdmissible (requireL1 : Bool) (o : SingleObs) : Bool :=
  o.present &&
  o.gateVerified &&
  o.isEvidence &&
  o.isPassing &&
  (match requireL1 with | true => levelAtLeastL1 o.level | false => true) &&
  o.treeMatch &&
  isZeroNat o.dirtyCount &&
  o.slotMatch &&
  o.candDigestMatch

/-- `Q12-08`, `Q12-09`, `Q12-11`: SLH operator preservation + verbatim stack-zero and flags. -/
def slhAndFlagsAdmissible (c : RewriteCandidateState) : Bool :=
  isZeroNat c.missingSlhOps &&
  isZeroNat c.slhCountShortfalls &&
  c.stackZeroMatch &&
  c.compileFlagsMatch

/-- `Q12-14`: New-instruction hardware differential test admissibility. -/
def newInstrAdmissible (c : RewriteCandidateState) : Bool :=
  match c.hasNewInstr with
  | true => singleObsAdmissible false c.hwDiff && c.hwDiffCoversAllNew
  | false => true

/-- All non-missing gate predicates combined (`Q12-04`..`Q12-14`, `Q12-18`, `Q12-19`). -/
def allGateChecksPass (c : RewriteCandidateState) : Bool :=
  isX86_64 c.arch &&
  c.jasmincPinOk &&
  c.refDigestsOk &&
  easyCryptEquivAdmissible c.ecEquiv &&
  singleObsAdmissible true c.ctDoit &&
  singleObsAdmissible true c.ctSct &&
  singleObsAdmissible true c.checkSafety &&
  singleObsAdmissible false c.binaryErasure &&
  slhAndFlagsAdmissible c &&
  c.reproBuildsMatch &&
  newInstrAdmissible c

/-- Total Stage 5/6 rewrite gate decision function mirroring
    `@proofs.q12_rewrite_gate_decision`. -/
def evaluateRewriteGate (c : RewriteCandidateState) : GateDecision :=
  match hasMissingObservation c with
  | true => GateDecision.needsRun
  | false =>
    match allGateChecksPass c with
    | true => GateDecision.accepted
    | false => GateDecision.rejected

/-- `Q12-20`: Single crypto pack entry admissibility mirroring
    `@proofs.q12_aarch64_entry_admissible`. -/
def packEntryAdmissible (e : PackEntry) : Bool :=
  match isAArch64 e.arch with
  | true => levelAtMostL1 e.level && !e.definesRewriteLane
  | false => true

/-- `Q12-20`: Whole crypto domain pack validation. -/
def validateCryptoPack (entries : List PackEntry) : Bool :=
  listAll packEntryAdmissible entries

/-- `Q12-15` & `Q12-16`: Search feedback validation mirroring
    `@proofs.q12_feedback_admissible` + differential-test origin enforcement. -/
def validateFeedback (f : SearchFeedback) : Bool :=
  match isCounterexample f.kind with
  | true =>
    !isProofGoal f.origin &&
    isDifferentialTest f.origin &&
    f.reproduced &&
    f.hasConcreteInput &&
    f.outputsDiverge
  | false => true

/-! ## Helper Decomposition Lemmas -/

private theorem accepted_implies_allChecks (c : RewriteCandidateState)
    (hacc : evaluateRewriteGate c = GateDecision.accepted) :
    hasMissingObservation c = false ∧ allGateChecksPass c = true := by
  unfold evaluateRewriteGate at hacc
  cases hm : hasMissingObservation c with
  | true =>
    rw [hm] at hacc
    exact False.elim (needsRun_ne_accepted hacc)
  | false =>
    rw [hm] at hacc
    cases ha : allGateChecksPass c with
    | true => exact ⟨rfl, rfl⟩
    | false =>
      rw [ha] at hacc
      exact False.elim (rejected_ne_accepted hacc)

/-! ## Main L3 Soundness Theorems (6 Core Theorems) -/

/-- Theorem 1 (`Q12-04`): The rewrite gate accepts a candidate ONLY with a
    `GateVerifier`-verified `Proved` `L2+` EasyCrypt relational equivalence receipt
    through `jasmin2ec` bound to the frozen reference and candidate digest on the
    clean live tree. -/
theorem rewriteGateRequiresEasyCryptEquiv (c : RewriteCandidateState)
    (hacc : evaluateRewriteGate c = GateDecision.accepted) :
    c.ecEquiv.present = true ∧
    c.ecEquiv.gateVerified = true ∧
    c.ecEquiv.isEvidence = true ∧
    c.ecEquiv.isProved = true ∧
    levelAtLeastL2 c.ecEquiv.level = true ∧
    c.ecEquiv.treeMatch = true ∧
    c.ecEquiv.dirtyCount = Nat.zero ∧
    c.ecEquiv.isJasmin2Ec = true ∧
    c.ecEquiv.refSubjectMatch = true ∧
    c.ecEquiv.candDigestMatch = true := by
  have hall := (accepted_implies_allChecks c hacc).2
  unfold allGateChecksPass at hall
  have h10 := (and_split hall).1
  have h9 := (and_split h10).1
  have h8 := (and_split h9).1
  have h7 := (and_split h8).1
  have h6 := (and_split h7).1
  have h5 := (and_split h6).1
  have h4 := (and_split h5).1
  have hec : easyCryptEquivAdmissible c.ecEquiv = true := (and_split h4).2
  unfold easyCryptEquivAdmissible at hec
  have e9 := and_split hec
  have e8 := and_split e9.1
  have e7 := and_split e8.1
  have e6 := and_split e7.1
  have e5 := and_split e6.1
  have e4 := and_split e5.1
  have e3 := and_split e4.1
  have e2 := and_split e3.1
  have e1 := and_split e2.1
  exact ⟨e1.1, e1.2, e2.2, e3.2, e4.2, e5.2,
    isZeroNat_eq_true_implies_zero c.ecEquiv.dirtyCount e6.2,
    e7.2, e8.2, e9.2⟩

/-- Theorem 2 (`Q12-13`): Whenever ANY required observation receipt is missing,
    the rewrite gate strictly returns `GateDecision.needsRun` (never `accepted`). -/
theorem rewriteGateMissingObsIsNeedsRun (c : RewriteCandidateState)
    (hmissing : hasMissingObservation c = true) :
    evaluateRewriteGate c = GateDecision.needsRun := by
  unfold evaluateRewriteGate
  rw [hmissing]

/-- Theorem 3 (`Q12-08`, `Q12-09`, `Q12-11`): Every accepted candidate strictly
    preserves all reference SLH operators (zero missing ops, zero count shortfalls)
    and matches the frozen reference `-stack-zero` mode and compile flag vector. -/
theorem rewriteGatePreservesSlhAndFlags (c : RewriteCandidateState)
    (hacc : evaluateRewriteGate c = GateDecision.accepted) :
    c.missingSlhOps = Nat.zero ∧
    c.slhCountShortfalls = Nat.zero ∧
    c.stackZeroMatch = true ∧
    c.compileFlagsMatch = true := by
  have hall := (accepted_implies_allChecks c hacc).2
  unfold allGateChecksPass at hall
  have h10 := (and_split hall).1
  have h9 := (and_split h10).1
  have hslh : slhAndFlagsAdmissible c = true := (and_split h9).2
  unfold slhAndFlagsAdmissible at hslh
  have s3 := and_split hslh
  have s2 := and_split s3.1
  have s1 := and_split s2.1
  exact ⟨isZeroNat_eq_true_implies_zero c.missingSlhOps s1.1,
    isZeroNat_eq_true_implies_zero c.slhCountShortfalls s1.2,
    s2.2, s3.2⟩

/-- Theorem 4 (`Q12-20`): Any validated crypto domain pack strictly caps every
    AArch64 Jasmin entry at assurance level `<= L1` and forbids any AArch64
    rewrite lane. -/
theorem rewriteGateCapsAArch64AtL1 (entries : List PackEntry) (e : PackEntry)
    (hpack : validateCryptoPack entries = true)
    (hmem : e ∈ entries)
    (harm : e.arch = TargetArch.aarch64) :
    levelAtMostL1 e.level = true ∧ e.definesRewriteLane = false := by
  have he : packEntryAdmissible e = true := listAll_true_of_mem packEntryAdmissible hpack hmem
  unfold packEntryAdmissible at he
  rw [harm] at he
  have hsplit := and_split he
  exact ⟨hsplit.1, not_eq_true_implies_false hsplit.2⟩

/-- Theorem 5 (`Q12-15`): The search feedback validator strictly rejects any
    counterexample that lacks a reproduced concrete input with diverging outputs. -/
theorem rewriteGateRejectsUnreproducedCounterexample (f : SearchFeedback)
    (hce : f.kind = FeedbackKind.counterexample)
    (hunrep : f.reproduced = false ∨ f.hasConcreteInput = false ∨ f.outputsDiverge = false) :
    validateFeedback f = false := by
  unfold validateFeedback
  rw [hce]
  rcases hunrep with hr | hi | hd
  · simp only [isCounterexample, hr, Bool.and_false, Bool.false_and]
  · simp only [isCounterexample, hi, Bool.and_false, Bool.false_and]
  · simp only [isCounterexample, hd, Bool.and_false]

/-- Theorem 6 (`Q12-16`): The search feedback validator strictly rejects any
    failed EasyCrypt proof goal misclassified as a counterexample. -/
theorem rewriteGateRejectsProofGoalAsCounterexample (f : SearchFeedback)
    (hgoal : f.origin = FeedbackOrigin.easyCryptProofGoal)
    (hce : f.kind = FeedbackKind.counterexample) :
    validateFeedback f = false := by
  unfold validateFeedback
  rw [hgoal, hce]
  rfl

/-! ## Non-Vacuity Witnesses (`*_witness`) & Premise-Drop Counterexamples (`*_drop_*`) -/

private def samplePassingObs (lv : EvidenceLevel) : SingleObs :=
  { present := true, gateVerified := true, isEvidence := true, isPassing := true,
    level := lv, treeMatch := true, dirtyCount := Nat.zero, slotMatch := true,
    candDigestMatch := true }

private def sampleValidCandidate : RewriteCandidateState :=
  { arch := .x86_64
  , jasmincPinOk := true
  , refDigestsOk := true
  , ecEquiv :=
      { present := true, gateVerified := true, isEvidence := true, isProved := true,
        level := .l2, treeMatch := true, dirtyCount := Nat.zero, isJasmin2Ec := true,
        refSubjectMatch := true, candDigestMatch := true }
  , ctDoit := samplePassingObs .l1
  , ctSct := samplePassingObs .l1
  , checkSafety := samplePassingObs .l1
  , binaryErasure := samplePassingObs .l0
  , missingSlhOps := Nat.zero
  , slhCountShortfalls := Nat.zero
  , stackZeroMatch := true
  , compileFlagsMatch := true
  , reproBuildsMatch := true
  , hasNewInstr := false
  , hwDiff := samplePassingObs .l0
  , hwDiffCoversAllNew := true
  }

/-- Witness for Theorems 1 & 3: a concrete valid candidate is accepted. -/
theorem rewriteGateAccepted_witness :
    ∃ c : RewriteCandidateState, evaluateRewriteGate c = GateDecision.accepted :=
  ⟨sampleValidCandidate, rfl⟩

/-- Premise-drop counterexample for Theorem 1: dropping `hacc` allows a diff-test-only
    candidate (`isProved := false`, `level := .l0`) to exist and violate the L2 Proved conclusion. -/
theorem rewriteGateRequiresEasyCryptEquiv_drop_hacc :
    ∃ c : RewriteCandidateState,
      c.ecEquiv.isProved = false ∧ levelAtLeastL2 c.ecEquiv.level = false :=
  ⟨{ sampleValidCandidate with
      ecEquiv := { sampleValidCandidate.ecEquiv with isProved := false, level := .l0 } },
    ⟨rfl, rfl⟩⟩

/-- Witness for Theorem 2: a candidate omitting `binaryErasure` satisfies `hasMissingObservation`. -/
theorem rewriteGateMissingObsIsNeedsRun_witness :
    ∃ c : RewriteCandidateState, hasMissingObservation c = true :=
  ⟨{ sampleValidCandidate with
      binaryErasure := { sampleValidCandidate.binaryErasure with present := false } }, rfl⟩

/-- Premise-drop counterexample for Theorem 2: dropping `hmissing` allows an accepted candidate
    whose gate decision is NOT `needsRun`. -/
theorem rewriteGateMissingObsIsNeedsRun_drop_hmissing :
    ∃ c : RewriteCandidateState, evaluateRewriteGate c ≠ GateDecision.needsRun :=
  ⟨sampleValidCandidate, fun h ↦ accepted_ne_needsRun h⟩

/-- Premise-drop counterexample for Theorem 3: dropping `hacc` allows a candidate with
    dropped SLH (`missingSlhOps := 1`) that violates SLH preservation. -/
theorem rewriteGatePreservesSlhAndFlags_drop_hacc :
    ∃ c : RewriteCandidateState, c.missingSlhOps ≠ Nat.zero :=
  ⟨{ sampleValidCandidate with missingSlhOps := Nat.succ Nat.zero },
    fun h ↦ succ_ne_zero Nat.zero h⟩

/-- Witness for Theorem 4: a valid pack containing an AArch64 L1 non-rewrite entry. -/
theorem rewriteGateCapsAArch64AtL1_witness :
    ∃ (entries : List PackEntry) (e : PackEntry),
      validateCryptoPack entries = true ∧ e ∈ entries ∧ e.arch = TargetArch.aarch64 :=
  let e : PackEntry := { arch := .aarch64, level := .l1, definesRewriteLane := false }
  ⟨[e], e, rfl, List.Mem.head [], rfl⟩

/-- Premise-drop counterexample for Theorem 4: dropping `hpack` allows an AArch64 L2 entry. -/
theorem rewriteGateCapsAArch64AtL1_drop_hpack :
    ∃ (entries : List PackEntry) (e : PackEntry),
      e ∈ entries ∧ e.arch = TargetArch.aarch64 ∧ levelAtMostL1 e.level = false :=
  let e : PackEntry := { arch := .aarch64, level := .l2, definesRewriteLane := false }
  ⟨[e], e, List.Mem.head [], rfl, rfl⟩

/-- Premise-drop counterexample for Theorem 4: dropping `harm` allows an x86-64 L2 rewrite entry
    in a valid pack. -/
theorem rewriteGateCapsAArch64AtL1_drop_harm :
    ∃ (entries : List PackEntry) (e : PackEntry),
      validateCryptoPack entries = true ∧ e ∈ entries ∧
      (levelAtMostL1 e.level = false ∧ e.definesRewriteLane = true) :=
  let e : PackEntry := { arch := .x86_64, level := .l2, definesRewriteLane := true }
  ⟨[e], e, rfl, List.Mem.head [], ⟨rfl, rfl⟩⟩

/-- Witness for Theorem 5: an unreproduced counterexample satisfies the hypotheses. -/
theorem rewriteGateRejectsUnreproducedCounterexample_witness :
    ∃ f : SearchFeedback,
      f.kind = FeedbackKind.counterexample ∧ f.reproduced = false :=
  ⟨{ origin := .differentialTest, kind := .counterexample, reproduced := false,
     hasConcreteInput := true, outputsDiverge := true }, ⟨rfl, rfl⟩⟩

/-- Premise-drop counterexample for Theorem 5: dropping `hunrep` allows a valid reproduced
    concrete diverging counterexample to pass (`validateFeedback = true`). -/
theorem rewriteGateRejectsUnreproducedCounterexample_drop_hunrep :
    ∃ f : SearchFeedback,
      f.kind = FeedbackKind.counterexample ∧ validateFeedback f = true :=
  ⟨{ origin := .differentialTest, kind := .counterexample, reproduced := true,
     hasConcreteInput := true, outputsDiverge := true }, ⟨rfl, rfl⟩⟩

/-- Witness for Theorem 6: a proof goal misclassified as counterexample. -/
theorem rewriteGateRejectsProofGoalAsCounterexample_witness :
    ∃ f : SearchFeedback,
      f.origin = FeedbackOrigin.easyCryptProofGoal ∧ f.kind = FeedbackKind.counterexample :=
  ⟨{ origin := .easyCryptProofGoal, kind := .counterexample, reproduced := true,
     hasConcreteInput := true, outputsDiverge := true }, ⟨rfl, rfl⟩⟩

/-- Premise-drop counterexample for Theorem 6: dropping `hce` (classifying the proof goal
    properly as `diagnostic`) passes validation (`validateFeedback = true`). -/
theorem rewriteGateRejectsProofGoalAsCounterexample_drop_hce :
    ∃ f : SearchFeedback,
      f.origin = FeedbackOrigin.easyCryptProofGoal ∧ validateFeedback f = true :=
  ⟨{ origin := .easyCryptProofGoal, kind := .diagnostic, reproduced := false,
     hasConcreteInput := false, outputsDiverge := false }, ⟨rfl, rfl⟩⟩

end JasminRewriteGateProofs
