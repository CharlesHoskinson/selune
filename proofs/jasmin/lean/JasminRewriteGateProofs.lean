/-
  Silverfire v1.0.0 Stage 5/6 Jasmin Rewrite Gate, Search Feedback Classifier,
  and Crypto Pack AArch64 L1 Cap — Lean 4.36.0 Kernel Proofs
  (`proofs/jasmin/lean/JasminRewriteGateProofs.lean`).

  Proves all 10 Wave-4 R3 T15 L3 theorems:
    1. `JasminRewriteGateProofs.rewriteGateRequiresEasyCryptEquiv` (`Q12-04`)
    2. `JasminRewriteGateProofs.rewriteGateRejectsExtractionWithoutProof` (`Q12-04`)
    3. `JasminRewriteGateProofs.rewriteGateRejectsSyntheticOrEmptyReads` (`Q12-04..07, 10`)
    4. `JasminRewriteGateProofs.rewriteGateRequiresMeasuredInputsAndDualBuilds` (`Q12-08..14, 18, 19`)
    5. `JasminRewriteGateProofs.rewriteGateMissingObsIsNeedsRun` (`Q12-13`)
    6. `JasminRewriteGateProofs.rewriteGatePreservesSlhAndFlags` (`Q12-08`, `Q12-09`, `Q12-11`)
    7. `JasminRewriteGateProofs.rewriteGateCapsAArch64AtL1` (`Q12-20`)
    8. `JasminRewriteGateProofs.rewriteGateRejectsUnreproducedCounterexample` (`Q12-15`)
    9. `JasminRewriteGateProofs.rewriteGateRejectsProofGoalAsCounterexample` (`Q12-16`)
   10. `JasminRewriteGateProofs.rewriteGateRejectsVersionOnlyCommand` (`W4-05` / `Q12-04..10`)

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

/-- Kernel-pure check that a `Nat` is strictly positive (`n > 0`). -/
def isPosNat (n : Nat) : Bool :=
  Nat.casesOn n false (fun _ ↦ true)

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

private def isZeroNatP (n : Nat) : Prop :=
  Nat.casesOn n True (fun _ ↦ False)

private theorem succ_ne_zero (n : Nat) (h : Nat.succ n = Nat.zero) : False :=
  Eq.mp (congrArg isZeroNatP h.symm) trivial

private theorem isZeroNat_eq_true_implies_zero (n : Nat) :
    isZeroNat n = true → n = Nat.zero :=
  Nat.casesOn (motive := fun k ↦ isZeroNat k = true → k = Nat.zero) n
    (fun _ ↦ rfl)
    (fun _ h ↦ False.elim (false_eq_true_absurd h))

private theorem isPosNat_eq_true_implies_ne_zero (n : Nat) :
    isPosNat n = true → n ≠ Nat.zero :=
  Nat.casesOn (motive := fun k ↦ isPosNat k = true → k ≠ Nat.zero) n
    (fun h _ ↦ false_eq_true_absurd h)
    (fun k _ h ↦ succ_ne_zero k h)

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

/-- Stage 1 of `Q12-04` chain: `jasmin2ec` extraction receipt observation. -/
structure Jasmin2EcExtractObs where
  present : Bool
  gateVerified : Bool
  independentEnvelope : Bool
  isEvidence : Bool
  isPassing : Bool
  level : EvidenceLevel
  treeMatch : Bool
  dirtyCount : Nat
  toolchainPinned : Bool
  readsCount : Nat
  exactMethodMatch : Bool
  exitCode : Nat
  candReadMatch : Bool
  jasmin2ecPinReadMatch : Bool
  extractedEcRecorded : Bool
  commandInvocationValid : Bool
  executionLogAttested : Bool

/-- Stage 2 of `Q12-04` chain: EasyCrypt relational equivalence receipt observation. -/
structure EasyCryptEquivObs where
  present : Bool
  gateVerified : Bool
  independentEnvelope : Bool
  isEvidence : Bool
  isProved : Bool
  level : EvidenceLevel
  treeMatch : Bool
  dirtyCount : Nat
  toolchainPinned : Bool
  readsCount : Nat
  exactMethodMatch : Bool
  exitCode : Nat
  refSubjectMatch : Bool
  refEcReadMatch : Bool
  extractedEcReadMatch : Bool
  easycryptPinReadMatch : Bool
  candDigestMatch : Bool
  goalContractMatch : Bool
  parentLinksExtract : Bool
  commandInvocationValid : Bool
  executionLogAttested : Bool

/-- Single observation receipt (`Q12-05`, `Q12-06`, `Q12-07`, `Q12-10`, `Q12-14`). -/
structure SingleObs where
  present : Bool
  gateVerified : Bool
  independentEnvelope : Bool
  isEvidence : Bool
  isPassing : Bool
  level : EvidenceLevel
  treeMatch : Bool
  dirtyCount : Nat
  toolchainPinned : Bool
  readsCount : Nat
  exactMethodMatch : Bool
  exitCode : Nat
  candDigestMatch : Bool
  commandInvocationValid : Bool
  executionLogAttested : Bool

/-- Observed reproducible build receipt (`Q12-09`, `Q12-11`, `Q12-12`). -/
structure BuildObs where
  present : Bool
  gateVerified : Bool
  independentEnvelope : Bool
  isEvidence : Bool
  isPassing : Bool
  treeMatch : Bool
  dirtyCount : Nat
  toolchainPinned : Bool
  readsCount : Nat
  exactMethodMatch : Bool
  exitCode : Nat
  candJazzReadMatch : Bool
  jasmincBinReadMatch : Bool
  envMatch : Bool
  flagsMatch : Bool
  stackZeroMatch : Bool
  emittedAsmValid : Bool
  emittedBinValid : Bool
  commandInvocationValid : Bool
  executionLogAttested : Bool

/-- Full candidate rewrite state inspected by `evaluateRewriteGate` (`Q12-04`..`Q12-14`, `Q12-18`, `Q12-19`). -/
structure RewriteCandidateState where
  arch : TargetArch
  jasmincBinMeasuredMatch : Bool
  refJazzMeasuredMatch : Bool
  refEcMeasuredMatch : Bool
  ecExtract : Jasmin2EcExtractObs
  ecEquiv : EasyCryptEquivObs
  ctDoit : SingleObs
  ctSct : SingleObs
  checkSafety : SingleObs
  binaryErasure : SingleObs
  build1 : BuildObs
  build2 : BuildObs
  buildsDistinct : Bool
  emittedAsmBuildsEqual : Bool
  candAsmMeasuredMatch : Bool
  emittedBinBuildsEqual : Bool
  missingSlhOps : Nat
  slhCountShortfalls : Nat
  stackZeroMatch : Bool
  compileFlagsMatch : Bool
  hasNewInstr : Bool
  hwDiff : SingleObs
  hwDiffRefBinReadMatch : Bool
  hwDiffCoversAllNew : Bool

/-- Crypto domain pack entry (`Q12-20`). -/
structure PackEntry where
  arch : TargetArch
  level : EvidenceLevel
  definesRewriteLane : Bool

/-- Search service feedback payload (`Q12-15`, `Q12-16`, `W4-07`). -/
structure SearchFeedback where
  origin : FeedbackOrigin
  kind : FeedbackKind
  reproduced : Bool
  validHexInput : Bool
  validHexOutputs : Bool
  outputsDiverge : Bool
  replayBound : Bool

/-- `Q12-13`: True iff ANY required observation receipt is absent (including
    `ecExtract`, `ecEquiv`, `build1`, `build2`, and `hwDiff` whenever `hasNewInstr = true`). -/
def hasMissingObservation (c : RewriteCandidateState) : Bool :=
  !c.ecExtract.present ||
  !c.ecEquiv.present ||
  !c.ctDoit.present ||
  !c.ctSct.present ||
  !c.checkSafety.present ||
  !c.build1.present ||
  !c.build2.present ||
  !c.binaryErasure.present ||
  (c.hasNewInstr && !c.hwDiff.present)

/-- `Q12-04` (Stage 1): `jasmin2ec` extraction admissibility mirroring
    `@proofs.q12_jasmin2ec_extract_admissible`. -/
def jasmin2ecExtractAdmissible (e : Jasmin2EcExtractObs) : Bool :=
  e.present &&
  e.gateVerified &&
  e.independentEnvelope &&
  e.isEvidence &&
  e.isPassing &&
  levelAtLeastL1 e.level &&
  e.treeMatch &&
  isZeroNat e.dirtyCount &&
  e.toolchainPinned &&
  isPosNat e.readsCount &&
  e.exactMethodMatch &&
  isZeroNat e.exitCode &&
  e.candReadMatch &&
  e.jasmin2ecPinReadMatch &&
  e.extractedEcRecorded &&
  e.commandInvocationValid &&
  e.executionLogAttested

/-- `Q12-04` (Stage 2): Chained EasyCrypt relational equivalence admissibility mirroring
    `@proofs.q12_easycrypt_equiv_admissible`. -/
def easyCryptEquivAdmissible (ext : Jasmin2EcExtractObs) (o : EasyCryptEquivObs) : Bool :=
  jasmin2ecExtractAdmissible ext &&
  o.present &&
  o.gateVerified &&
  o.independentEnvelope &&
  o.isEvidence &&
  o.isProved &&
  levelAtLeastL2 o.level &&
  o.treeMatch &&
  isZeroNat o.dirtyCount &&
  o.toolchainPinned &&
  isPosNat o.readsCount &&
  o.exactMethodMatch &&
  isZeroNat o.exitCode &&
  o.refSubjectMatch &&
  o.refEcReadMatch &&
  o.extractedEcReadMatch &&
  o.easycryptPinReadMatch &&
  o.candDigestMatch &&
  o.goalContractMatch &&
  o.parentLinksExtract &&
  o.commandInvocationValid &&
  o.executionLogAttested

/-- `Q12-05`, `Q12-06`, `Q12-07`, `Q12-10`, `Q12-14`: Observation admissibility mirroring
    `@proofs.q12_observation_admissible`. -/
def singleObsAdmissible (requireL1 : Bool) (o : SingleObs) : Bool :=
  o.present &&
  o.gateVerified &&
  o.independentEnvelope &&
  o.isEvidence &&
  o.isPassing &&
  (match requireL1 with | true => levelAtLeastL1 o.level | false => true) &&
  o.treeMatch &&
  isZeroNat o.dirtyCount &&
  o.toolchainPinned &&
  isPosNat o.readsCount &&
  o.exactMethodMatch &&
  isZeroNat o.exitCode &&
  o.candDigestMatch &&
  o.commandInvocationValid &&
  o.executionLogAttested

/-- `Q12-12`: Single observed build receipt admissibility mirroring
    `@proofs.q12_build_obs_admissible`. -/
def buildObsAdmissible (b : BuildObs) : Bool :=
  b.present &&
  b.gateVerified &&
  b.independentEnvelope &&
  b.isEvidence &&
  b.isPassing &&
  b.treeMatch &&
  isZeroNat b.dirtyCount &&
  b.toolchainPinned &&
  isPosNat b.readsCount &&
  b.exactMethodMatch &&
  isZeroNat b.exitCode &&
  b.candJazzReadMatch &&
  b.jasmincBinReadMatch &&
  b.envMatch &&
  b.flagsMatch &&
  b.stackZeroMatch &&
  b.emittedAsmValid &&
  b.emittedBinValid &&
  b.commandInvocationValid &&
  b.executionLogAttested

/-- `Q12-12`: Dual distinct observed build receipts + mandatory measured candidate `.s`. -/
def dualReproBuildsAdmissible (c : RewriteCandidateState) : Bool :=
  buildObsAdmissible c.build1 &&
  buildObsAdmissible c.build2 &&
  c.buildsDistinct &&
  c.emittedAsmBuildsEqual &&
  c.candAsmMeasuredMatch &&
  c.emittedBinBuildsEqual

/-- `Q12-08`, `Q12-09`, `Q12-11`: SLH operator preservation + verbatim stack-zero and flags
    bound to mandatory measured candidate `.s`. -/
def slhAndFlagsAdmissible (c : RewriteCandidateState) : Bool :=
  isZeroNat c.missingSlhOps &&
  isZeroNat c.slhCountShortfalls &&
  c.stackZeroMatch &&
  c.compileFlagsMatch &&
  c.candAsmMeasuredMatch

/-- `Q12-14`: New-instruction hardware differential test admissibility requiring
    mandatory measured candidate `.s` and checker-measured reference+candidate binary reads. -/
def newInstrAdmissible (c : RewriteCandidateState) : Bool :=
  c.candAsmMeasuredMatch &&
  (match c.hasNewInstr with
  | true => singleObsAdmissible false c.hwDiff && c.hwDiffRefBinReadMatch && c.hwDiffCoversAllNew
  | false => true)

/-- All non-missing gate predicates combined (`Q12-04`..`Q12-14`, `Q12-18`, `Q12-19`). -/
def allGateChecksPass (c : RewriteCandidateState) : Bool :=
  isX86_64 c.arch &&
  c.jasmincBinMeasuredMatch &&
  c.refJazzMeasuredMatch &&
  c.refEcMeasuredMatch &&
  easyCryptEquivAdmissible c.ecExtract c.ecEquiv &&
  singleObsAdmissible true c.ctDoit &&
  singleObsAdmissible true c.ctSct &&
  singleObsAdmissible true c.checkSafety &&
  singleObsAdmissible false c.binaryErasure &&
  slhAndFlagsAdmissible c &&
  dualReproBuildsAdmissible c &&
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
    `@proofs.q12_feedback_admissible` + strict hex parsing & bound replay enforcement. -/
def validateFeedback (f : SearchFeedback) : Bool :=
  match isCounterexample f.kind with
  | true =>
    !isProofGoal f.origin &&
    isDifferentialTest f.origin &&
    f.reproduced &&
    f.validHexInput &&
    f.validHexOutputs &&
    f.outputsDiverge &&
    f.replayBound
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

private theorem allChecks_implies_ecEquiv (c : RewriteCandidateState)
    (hall : allGateChecksPass c = true) :
    easyCryptEquivAdmissible c.ecExtract c.ecEquiv = true := by
  unfold allGateChecksPass at hall
  have h11 := (and_split hall).1
  have h10 := (and_split h11).1
  have h9 := (and_split h10).1
  have h8 := (and_split h9).1
  have h7 := (and_split h8).1
  have h6 := (and_split h7).1
  have h5 := (and_split h6).1
  exact (and_split h5).2

private theorem allChecks_implies_ctDoit (c : RewriteCandidateState)
    (hall : allGateChecksPass c = true) :
    singleObsAdmissible true c.ctDoit = true := by
  unfold allGateChecksPass at hall
  have h11 := (and_split hall).1
  have h10 := (and_split h11).1
  have h9 := (and_split h10).1
  have h8 := (and_split h9).1
  have h7 := (and_split h8).1
  have h6 := (and_split h7).1
  exact (and_split h6).2

private theorem allChecks_implies_ctSct (c : RewriteCandidateState)
    (hall : allGateChecksPass c = true) :
    singleObsAdmissible true c.ctSct = true := by
  unfold allGateChecksPass at hall
  have h11 := (and_split hall).1
  have h10 := (and_split h11).1
  have h9 := (and_split h10).1
  have h8 := (and_split h9).1
  have h7 := (and_split h8).1
  exact (and_split h7).2

private theorem allChecks_implies_checkSafety (c : RewriteCandidateState)
    (hall : allGateChecksPass c = true) :
    singleObsAdmissible true c.checkSafety = true := by
  unfold allGateChecksPass at hall
  have h11 := (and_split hall).1
  have h10 := (and_split h11).1
  have h9 := (and_split h10).1
  have h8 := (and_split h9).1
  exact (and_split h8).2

private theorem allChecks_implies_binaryErasure (c : RewriteCandidateState)
    (hall : allGateChecksPass c = true) :
    singleObsAdmissible false c.binaryErasure = true := by
  unfold allGateChecksPass at hall
  have h11 := (and_split hall).1
  have h10 := (and_split h11).1
  have h9 := (and_split h10).1
  exact (and_split h9).2

private theorem singleObs_implies_cmd_and_log {reqL1 : Bool} {o : SingleObs}
    (h : singleObsAdmissible reqL1 o = true) :
    o.commandInvocationValid = true ∧ o.executionLogAttested = true := by
  unfold singleObsAdmissible at h
  have s14 := and_split h
  have s13 := and_split s14.1
  exact ⟨s13.2, s14.2⟩

private theorem allChecks_implies_dualBuilds (c : RewriteCandidateState)
    (hall : allGateChecksPass c = true) :
    dualReproBuildsAdmissible c = true := by
  unfold allGateChecksPass at hall
  have h11 := (and_split hall).1
  exact (and_split h11).2

private theorem buildObs_implies_cmd_and_log {b : BuildObs}
    (h : buildObsAdmissible b = true) :
    b.commandInvocationValid = true ∧ b.executionLogAttested = true := by
  unfold buildObsAdmissible at h
  have s19 := and_split h
  have s18 := and_split s19.1
  exact ⟨s18.2, s19.2⟩

/-! ## Main L3 Soundness Theorems (10 Core Theorems) -/

/-- Theorem 1 (`Q12-04`): The rewrite gate accepts a candidate ONLY with a chained
    verified `jasmin2ec` extraction receipt AND `GateVerifier`-verified `Proved` `L2+`
    EasyCrypt equivalence proof with independent envelopes, pinned toolchain, non-empty
    reads, exact canonical methods, `exit_code = 0`, reference+extracted `.ec` reads,
    goal contract match, and `parent_digests` linking the extraction receipt envelope. -/
theorem rewriteGateRequiresEasyCryptEquiv (c : RewriteCandidateState)
    (hacc : evaluateRewriteGate c = GateDecision.accepted) :
    c.ecExtract.present = true ∧
    c.ecExtract.gateVerified = true ∧
    c.ecExtract.independentEnvelope = true ∧
    c.ecExtract.toolchainPinned = true ∧
    c.ecExtract.readsCount ≠ Nat.zero ∧
    c.ecExtract.exactMethodMatch = true ∧
    c.ecExtract.exitCode = Nat.zero ∧
    c.ecExtract.extractedEcRecorded = true ∧
    c.ecEquiv.present = true ∧
    c.ecEquiv.gateVerified = true ∧
    c.ecEquiv.independentEnvelope = true ∧
    c.ecEquiv.isEvidence = true ∧
    c.ecEquiv.isProved = true ∧
    levelAtLeastL2 c.ecEquiv.level = true ∧
    c.ecEquiv.treeMatch = true ∧
    c.ecEquiv.dirtyCount = Nat.zero ∧
    c.ecEquiv.toolchainPinned = true ∧
    c.ecEquiv.readsCount ≠ Nat.zero ∧
    c.ecEquiv.exactMethodMatch = true ∧
    c.ecEquiv.exitCode = Nat.zero ∧
    c.ecEquiv.refSubjectMatch = true ∧
    c.ecEquiv.refEcReadMatch = true ∧
    c.ecEquiv.extractedEcReadMatch = true ∧
    c.ecEquiv.easycryptPinReadMatch = true ∧
    c.ecEquiv.candDigestMatch = true ∧
    c.ecEquiv.goalContractMatch = true ∧
    c.ecEquiv.parentLinksExtract = true := by
  have hec := allChecks_implies_ecEquiv c (accepted_implies_allChecks c hacc).2
  unfold easyCryptEquivAdmissible at hec
  have e21 := and_split hec
  have e20 := and_split e21.1
  have e19 := and_split e20.1
  have e18 := and_split e19.1
  have e17 := and_split e18.1
  have e16 := and_split e17.1
  have e15 := and_split e16.1
  have e14 := and_split e15.1
  have e13 := and_split e14.1
  have e12 := and_split e13.1
  have e11 := and_split e12.1
  have e10 := and_split e11.1
  have e9 := and_split e10.1
  have e8 := and_split e9.1
  have e7 := and_split e8.1
  have e6 := and_split e7.1
  have e5 := and_split e6.1
  have e4 := and_split e5.1
  have e3 := and_split e4.1
  have e2 := and_split e3.1
  have e1 := and_split e2.1
  have hext : jasmin2ecExtractAdmissible c.ecExtract = true := e1.1
  unfold jasmin2ecExtractAdmissible at hext
  have x16 := and_split hext
  have x15 := and_split x16.1
  have x14 := and_split x15.1
  have x13 := and_split x14.1
  have x12 := and_split x13.1
  have x11 := and_split x12.1
  have x10 := and_split x11.1
  have x9 := and_split x10.1
  have x8 := and_split x9.1
  have x7 := and_split x8.1
  have x6 := and_split x7.1
  have x5 := and_split x6.1
  have x4 := and_split x5.1
  have x3 := and_split x4.1
  have x2 := and_split x3.1
  have x1 := and_split x2.1
  exact ⟨x1.1, x1.2, x2.2, x8.2,
    isPosNat_eq_true_implies_ne_zero c.ecExtract.readsCount x9.2,
    x10.2,
    isZeroNat_eq_true_implies_zero c.ecExtract.exitCode x11.2,
    x14.2,
    e1.2, e2.2, e3.2, e4.2, e5.2, e6.2, e7.2,
    isZeroNat_eq_true_implies_zero c.ecEquiv.dirtyCount e8.2,
    e9.2,
    isPosNat_eq_true_implies_ne_zero c.ecEquiv.readsCount e10.2,
    e11.2,
    isZeroNat_eq_true_implies_zero c.ecEquiv.exitCode e12.2,
    e13.2, e14.2, e15.2, e16.2, e17.2, e18.2, e19.2⟩

/-- Theorem 2 (`Q12-04` extraction-without-proof): Extraction alone without a
    discharged, parent-linked L2 `Proved` EasyCrypt equivalence proof can NEVER be
    accepted. -/
theorem rewriteGateRejectsExtractionWithoutProof (c : RewriteCandidateState)
    (hfail : c.ecEquiv.present = false ∨
      c.ecEquiv.isProved = false ∨
      levelAtLeastL2 c.ecEquiv.level = false ∨
      c.ecEquiv.exactMethodMatch = false ∨
      c.ecEquiv.parentLinksExtract = false) :
    evaluateRewriteGate c ≠ GateDecision.accepted := by
  intro hacc
  have req := rewriteGateRequiresEasyCryptEquiv c hacc
  rcases hfail with hp | hpr | hlv | hm | hpar
  · exact false_eq_true_absurd (Eq.trans hp.symm req.2.2.2.2.2.2.2.2.1)
  · exact false_eq_true_absurd (Eq.trans hpr.symm req.2.2.2.2.2.2.2.2.2.2.2.2.1)
  · exact false_eq_true_absurd (Eq.trans hlv.symm req.2.2.2.2.2.2.2.2.2.2.2.2.2.1)
  · exact false_eq_true_absurd (Eq.trans hm.symm req.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.1)
  · exact false_eq_true_absurd (Eq.trans hpar.symm req.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2)

/-- Theorem 3 (`Q12-04..07, 10`): Any missing independent envelope, unpinned toolchain,
    or empty `reads` (`readsCount = 0`) prevents candidate acceptance. -/
theorem rewriteGateRejectsSyntheticOrEmptyReads (c : RewriteCandidateState)
    (hsyn : c.ecEquiv.independentEnvelope = false ∨
      c.ecEquiv.toolchainPinned = false ∨
      c.ecEquiv.readsCount = Nat.zero ∨
      c.ctDoit.independentEnvelope = false ∨
      c.ctDoit.toolchainPinned = false ∨
      c.ctDoit.readsCount = Nat.zero) :
    evaluateRewriteGate c ≠ GateDecision.accepted := by
  intro hacc
  have hall := (accepted_implies_allChecks c hacc).2
  have req := rewriteGateRequiresEasyCryptEquiv c hacc
  have hdoit := allChecks_implies_ctDoit c hall
  unfold singleObsAdmissible at hdoit
  have d14 := and_split hdoit
  have d13 := and_split d14.1
  have d12 := and_split d13.1
  have d11 := and_split d12.1
  have d10 := and_split d11.1
  have d9 := and_split d10.1
  have d8 := and_split d9.1
  have d7 := and_split d8.1
  have d6 := and_split d7.1
  have d5 := and_split d6.1
  have d4 := and_split d5.1
  have d3 := and_split d4.1
  have d2 := and_split d3.1
  rcases hsyn with henv | htc | hrd | denv | dtc | drd
  · exact false_eq_true_absurd (Eq.trans henv.symm req.2.2.2.2.2.2.2.2.2.2.1)
  · exact false_eq_true_absurd (Eq.trans htc.symm req.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.1)
  · exact req.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.1 hrd
  · exact false_eq_true_absurd (Eq.trans denv.symm d2.2)
  · exact false_eq_true_absurd (Eq.trans dtc.symm d8.2)
  · exact isPosNat_eq_true_implies_ne_zero c.ctDoit.readsCount d9.2 drd

/-- Theorem 4 (`W4-06` / `Q12-08..14, 18, 19`): Every accepted candidate carries
    checker-measured reference `.jazz`/`.ec` digests, checker-measured `jasminc` binary,
    two distinct observed builds with matching emitted `.s` and binary digests, and
    mandatory measured candidate `.s` assembly. -/
theorem rewriteGateRequiresMeasuredInputsAndDualBuilds (c : RewriteCandidateState)
    (hacc : evaluateRewriteGate c = GateDecision.accepted) :
    c.jasmincBinMeasuredMatch = true ∧
    c.refJazzMeasuredMatch = true ∧
    c.refEcMeasuredMatch = true ∧
    c.build1.present = true ∧
    c.build2.present = true ∧
    c.buildsDistinct = true ∧
    c.emittedAsmBuildsEqual = true ∧
    c.candAsmMeasuredMatch = true ∧
    c.emittedBinBuildsEqual = true := by
  have hall := (accepted_implies_allChecks c hacc).2
  unfold allGateChecksPass at hall
  have h11 := (and_split hall).1
  have hrepro : dualReproBuildsAdmissible c = true := (and_split h11).2
  have h10 := (and_split h11).1
  have h9 := (and_split h10).1
  have h8 := (and_split h9).1
  have h7 := (and_split h8).1
  have h6 := (and_split h7).1
  have h5 := (and_split h6).1
  have h4 := (and_split h5).1
  have h3 := (and_split h4).1
  have h2 := (and_split h3).1
  have hjasminc := (and_split h2).2
  have hrefjazz := (and_split h3).2
  have hrefec := (and_split h4).2
  unfold dualReproBuildsAdmissible at hrepro
  have r5 := and_split hrepro
  have r4 := and_split r5.1
  have r3 := and_split r4.1
  have r2 := and_split r3.1
  have r1 := and_split r2.1
  have hb1 : buildObsAdmissible c.build1 = true := r1.1
  have hb2 : buildObsAdmissible c.build2 = true := r1.2
  unfold buildObsAdmissible at hb1
  have b1_19 := (and_split hb1).1
  have b1_18 := (and_split b1_19).1
  have b1_17 := (and_split b1_18).1
  have b1_16 := (and_split b1_17).1
  have b1_15 := (and_split b1_16).1
  have b1_14 := (and_split b1_15).1
  have b1_13 := (and_split b1_14).1
  have b1_12 := (and_split b1_13).1
  have b1_11 := (and_split b1_12).1
  have b1_10 := (and_split b1_11).1
  have b1_9 := (and_split b1_10).1
  have b1_8 := (and_split b1_9).1
  have b1_7 := (and_split b1_8).1
  have b1_6 := (and_split b1_7).1
  have b1_5 := (and_split b1_6).1
  have b1_4 := (and_split b1_5).1
  have b1_3 := (and_split b1_4).1
  have b1_2 := (and_split b1_3).1
  have b1_1 := (and_split b1_2).1
  unfold buildObsAdmissible at hb2
  have b2_19 := (and_split hb2).1
  have b2_18 := (and_split b2_19).1
  have b2_17 := (and_split b2_18).1
  have b2_16 := (and_split b2_17).1
  have b2_15 := (and_split b2_16).1
  have b2_14 := (and_split b2_15).1
  have b2_13 := (and_split b2_14).1
  have b2_12 := (and_split b2_13).1
  have b2_11 := (and_split b2_12).1
  have b2_10 := (and_split b2_11).1
  have b2_9 := (and_split b2_10).1
  have b2_8 := (and_split b2_9).1
  have b2_7 := (and_split b2_8).1
  have b2_6 := (and_split b2_7).1
  have b2_5 := (and_split b2_6).1
  have b2_4 := (and_split b2_5).1
  have b2_3 := (and_split b2_4).1
  have b2_2 := (and_split b2_3).1
  have b2_1 := (and_split b2_2).1
  exact ⟨hjasminc, hrefjazz, hrefec, b1_1, b2_1, r2.2, r3.2, r4.2, r5.2⟩

/-- Theorem 5 (`Q12-13`): Whenever ANY required observation receipt is missing,
    the rewrite gate strictly returns `GateDecision.needsRun` (never `accepted`). -/
theorem rewriteGateMissingObsIsNeedsRun (c : RewriteCandidateState)
    (hmissing : hasMissingObservation c = true) :
    evaluateRewriteGate c = GateDecision.needsRun := by
  unfold evaluateRewriteGate
  rw [hmissing]

/-- Theorem 6 (`Q12-08`, `Q12-09`, `Q12-11`): Every accepted candidate strictly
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
  have h11 := (and_split hall).1
  have h10 := (and_split h11).1
  have hslh : slhAndFlagsAdmissible c = true := (and_split h10).2
  unfold slhAndFlagsAdmissible at hslh
  have s4 := and_split hslh
  have s3 := and_split s4.1
  have s2 := and_split s3.1
  have s1 := and_split s2.1
  exact ⟨isZeroNat_eq_true_implies_zero c.missingSlhOps s1.1,
    isZeroNat_eq_true_implies_zero c.slhCountShortfalls s1.2,
    s2.2, s3.2⟩

/-- Theorem 6 (`Q12-20`): Any validated crypto domain pack strictly caps every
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

/-- Theorem 8 (`Q12-15` / `W4-07`): The search feedback validator strictly rejects any
    counterexample lacking reproduction, valid hex input, valid diverging hex outputs,
    or verified independent replay binding. -/
theorem rewriteGateRejectsUnreproducedCounterexample (f : SearchFeedback)
    (hce : f.kind = FeedbackKind.counterexample)
    (hunrep : f.reproduced = false ∨ f.validHexInput = false ∨
      f.validHexOutputs = false ∨ f.outputsDiverge = false ∨ f.replayBound = false) :
    validateFeedback f = false := by
  unfold validateFeedback
  rw [hce]
  rcases hunrep with hr | hi | ho | hd | hb
  · simp only [isCounterexample, hr, Bool.and_false, Bool.false_and]
  · simp only [isCounterexample, hi, Bool.and_false, Bool.false_and]
  · simp only [isCounterexample, ho, Bool.and_false, Bool.false_and]
  · simp only [isCounterexample, hd, Bool.and_false, Bool.false_and]
  · simp only [isCounterexample, hb, Bool.and_false]

/-- Theorem 9 (`Q12-16`): The search feedback validator strictly rejects any
    failed EasyCrypt proof goal misclassified as a counterexample. -/
theorem rewriteGateRejectsProofGoalAsCounterexample (f : SearchFeedback)
    (hgoal : f.origin = FeedbackOrigin.easyCryptProofGoal)
    (hce : f.kind = FeedbackKind.counterexample) :
    validateFeedback f = false := by
  unfold validateFeedback
  rw [hgoal, hce]
  rfl

/-- Theorem 10 (`W4-05` / `W4-06` / `Q12-04..12`): Any observation or build receipt
    with an invalid / version-only command invocation (`commandInvocationValid = false`)
    or missing / unattested execution/build log (`executionLogAttested = false`) can
    NEVER be accepted. -/
theorem rewriteGateRejectsVersionOnlyCommand (c : RewriteCandidateState)
    (hbad :
      c.ecExtract.commandInvocationValid = false ∨
      c.ecExtract.executionLogAttested = false ∨
      c.ecEquiv.commandInvocationValid = false ∨
      c.ecEquiv.executionLogAttested = false ∨
      c.ctDoit.commandInvocationValid = false ∨
      c.ctDoit.executionLogAttested = false ∨
      c.ctSct.commandInvocationValid = false ∨
      c.ctSct.executionLogAttested = false ∨
      c.checkSafety.commandInvocationValid = false ∨
      c.checkSafety.executionLogAttested = false ∨
      c.binaryErasure.commandInvocationValid = false ∨
      c.binaryErasure.executionLogAttested = false ∨
      c.build1.commandInvocationValid = false ∨
      c.build1.executionLogAttested = false ∨
      c.build2.commandInvocationValid = false ∨
      c.build2.executionLogAttested = false) :
    evaluateRewriteGate c ≠ GateDecision.accepted := by
  intro hacc
  have hall := (accepted_implies_allChecks c hacc).2
  have hec := allChecks_implies_ecEquiv c hall
  unfold easyCryptEquivAdmissible at hec
  have e21 := and_split hec
  have e20 := and_split e21.1
  have e19 := and_split e20.1
  have e18 := and_split e19.1
  have e17 := and_split e18.1
  have e16 := and_split e17.1
  have e15 := and_split e16.1
  have e14 := and_split e15.1
  have e13 := and_split e14.1
  have e12 := and_split e13.1
  have e11 := and_split e12.1
  have e10 := and_split e11.1
  have e9 := and_split e10.1
  have e8 := and_split e9.1
  have e7 := and_split e8.1
  have e6 := and_split e7.1
  have e5 := and_split e6.1
  have e4 := and_split e5.1
  have e3 := and_split e4.1
  have e2 := and_split e3.1
  have e1 := and_split e2.1
  have hext : jasmin2ecExtractAdmissible c.ecExtract = true := e1.1
  unfold jasmin2ecExtractAdmissible at hext
  have x16 := and_split hext
  have x15 := and_split x16.1
  have hdoit := singleObs_implies_cmd_and_log (allChecks_implies_ctDoit c hall)
  have hsct := singleObs_implies_cmd_and_log (allChecks_implies_ctSct c hall)
  have hsafe := singleObs_implies_cmd_and_log (allChecks_implies_checkSafety c hall)
  have her := singleObs_implies_cmd_and_log (allChecks_implies_binaryErasure c hall)
  have hrepro := allChecks_implies_dualBuilds c hall
  unfold dualReproBuildsAdmissible at hrepro
  have r5 := and_split hrepro
  have r4 := and_split r5.1
  have r3 := and_split r4.1
  have r2 := and_split r3.1
  have r1 := and_split r2.1
  have hb1 := buildObs_implies_cmd_and_log r1.1
  have hb2 := buildObs_implies_cmd_and_log r1.2
  rcases hbad with h1 | h2 | h3 | h4 | h5 | h6 | h7 | h8 | h9 | h10 | h11 | h12 | h13 | h14 | h15 | h16
  · exact false_eq_true_absurd (Eq.trans h1.symm x15.2)
  · exact false_eq_true_absurd (Eq.trans h2.symm x16.2)
  · exact false_eq_true_absurd (Eq.trans h3.symm e20.2)
  · exact false_eq_true_absurd (Eq.trans h4.symm e21.2)
  · exact false_eq_true_absurd (Eq.trans h5.symm hdoit.1)
  · exact false_eq_true_absurd (Eq.trans h6.symm hdoit.2)
  · exact false_eq_true_absurd (Eq.trans h7.symm hsct.1)
  · exact false_eq_true_absurd (Eq.trans h8.symm hsct.2)
  · exact false_eq_true_absurd (Eq.trans h9.symm hsafe.1)
  · exact false_eq_true_absurd (Eq.trans h10.symm hsafe.2)
  · exact false_eq_true_absurd (Eq.trans h11.symm her.1)
  · exact false_eq_true_absurd (Eq.trans h12.symm her.2)
  · exact false_eq_true_absurd (Eq.trans h13.symm hb1.1)
  · exact false_eq_true_absurd (Eq.trans h14.symm hb1.2)
  · exact false_eq_true_absurd (Eq.trans h15.symm hb2.1)
  · exact false_eq_true_absurd (Eq.trans h16.symm hb2.2)

/-! ## Non-Vacuity Witnesses (`*_witness`) & Premise-Drop Counterexamples (`*_drop_*`) -/

private def samplePassingObs (lv : EvidenceLevel) : SingleObs :=
  { present := true, gateVerified := true, independentEnvelope := true, isEvidence := true,
    isPassing := true, level := lv, treeMatch := true, dirtyCount := Nat.zero,
    toolchainPinned := true, readsCount := Nat.succ Nat.zero, exactMethodMatch := true,
    exitCode := Nat.zero, candDigestMatch := true, commandInvocationValid := true,
    executionLogAttested := true }

private def sampleBuildObs : BuildObs :=
  { present := true, gateVerified := true, independentEnvelope := true, isEvidence := true,
    isPassing := true, treeMatch := true, dirtyCount := Nat.zero, toolchainPinned := true,
    readsCount := Nat.succ (Nat.succ Nat.zero), exactMethodMatch := true, exitCode := Nat.zero,
    candJazzReadMatch := true, jasmincBinReadMatch := true, envMatch := true,
    flagsMatch := true, stackZeroMatch := true, emittedAsmValid := true, emittedBinValid := true,
    commandInvocationValid := true, executionLogAttested := true }

private def sampleValidCandidate : RewriteCandidateState :=
  { arch := .x86_64
  , jasmincBinMeasuredMatch := true
  , refJazzMeasuredMatch := true
  , refEcMeasuredMatch := true
  , ecExtract :=
      { present := true, gateVerified := true, independentEnvelope := true, isEvidence := true,
        isPassing := true, level := .l1, treeMatch := true, dirtyCount := Nat.zero,
        toolchainPinned := true, readsCount := Nat.succ (Nat.succ Nat.zero),
        exactMethodMatch := true, exitCode := Nat.zero, candReadMatch := true,
        jasmin2ecPinReadMatch := true, extractedEcRecorded := true,
        commandInvocationValid := true, executionLogAttested := true }
  , ecEquiv :=
      { present := true, gateVerified := true, independentEnvelope := true, isEvidence := true,
        isProved := true, level := .l2, treeMatch := true, dirtyCount := Nat.zero,
        toolchainPinned := true, readsCount := Nat.succ (Nat.succ (Nat.succ Nat.zero)),
        exactMethodMatch := true, exitCode := Nat.zero, refSubjectMatch := true,
        refEcReadMatch := true, extractedEcReadMatch := true, easycryptPinReadMatch := true,
        candDigestMatch := true, goalContractMatch := true, parentLinksExtract := true,
        commandInvocationValid := true, executionLogAttested := true }
  , ctDoit := samplePassingObs .l1
  , ctSct := samplePassingObs .l1
  , checkSafety := samplePassingObs .l1
  , binaryErasure := samplePassingObs .l0
  , build1 := sampleBuildObs
  , build2 := sampleBuildObs
  , buildsDistinct := true
  , emittedAsmBuildsEqual := true
  , candAsmMeasuredMatch := true
  , emittedBinBuildsEqual := true
  , missingSlhOps := Nat.zero
  , slhCountShortfalls := Nat.zero
  , stackZeroMatch := true
  , compileFlagsMatch := true
  , hasNewInstr := false
  , hwDiff := samplePassingObs .l0
  , hwDiffRefBinReadMatch := true
  , hwDiffCoversAllNew := true
  }

/-- Witness for Theorems 1, 4 & 6: a concrete valid candidate is accepted. -/
theorem rewriteGateAccepted_witness :
    ∃ c : RewriteCandidateState, evaluateRewriteGate c = GateDecision.accepted :=
  ⟨sampleValidCandidate, rfl⟩

/-- Premise-drop counterexample for Theorem 4: dropping `hacc` allows an unmeasured `.ec`
    or missing candidate `.s` to exist. -/
theorem rewriteGateRequiresMeasuredInputsAndDualBuilds_drop_hacc :
    ∃ c : RewriteCandidateState,
      c.refEcMeasuredMatch = false ∧ c.candAsmMeasuredMatch = false :=
  ⟨{ sampleValidCandidate with refEcMeasuredMatch := false, candAsmMeasuredMatch := false },
    ⟨rfl, rfl⟩⟩

/-- Premise-drop counterexample for Theorem 1: dropping `hacc` allows a diff-test-only
    candidate (`isProved := false`, `level := .l0`) to exist and violate the L2 Proved conclusion. -/
theorem rewriteGateRequiresEasyCryptEquiv_drop_hacc :
    ∃ c : RewriteCandidateState,
      c.ecEquiv.isProved = false ∧ levelAtLeastL2 c.ecEquiv.level = false :=
  ⟨{ sampleValidCandidate with
      ecEquiv := { sampleValidCandidate.ecEquiv with isProved := false, level := .l0 } },
    ⟨rfl, rfl⟩⟩

/-- Witness for Theorem 2: extraction present with absent equivalence proof. -/
theorem rewriteGateRejectsExtractionWithoutProof_witness :
    ∃ c : RewriteCandidateState,
      c.ecExtract.present = true ∧ c.ecEquiv.present = false :=
  ⟨{ sampleValidCandidate with
      ecEquiv := { sampleValidCandidate.ecEquiv with present := false } },
    ⟨rfl, rfl⟩⟩

/-- Premise-drop counterexample for Theorem 2: dropping `hfail` allows `sampleValidCandidate`
    to be accepted. -/
theorem rewriteGateRejectsExtractionWithoutProof_drop_hfail :
    ∃ c : RewriteCandidateState, evaluateRewriteGate c = GateDecision.accepted :=
  ⟨sampleValidCandidate, rfl⟩

/-- Witness for Theorem 3: empty-reads receipt satisfies `hsyn`. -/
theorem rewriteGateRejectsSyntheticOrEmptyReads_witness :
    ∃ c : RewriteCandidateState, c.ctDoit.readsCount = Nat.zero :=
  ⟨{ sampleValidCandidate with
      ctDoit := { sampleValidCandidate.ctDoit with readsCount := Nat.zero } }, rfl⟩

/-- Premise-drop counterexample for Theorem 3: dropping `hsyn` allows `sampleValidCandidate`
    to be accepted. -/
theorem rewriteGateRejectsSyntheticOrEmptyReads_drop_hsyn :
    ∃ c : RewriteCandidateState, evaluateRewriteGate c = GateDecision.accepted :=
  ⟨sampleValidCandidate, rfl⟩

/-- Witness for Theorem 4: a candidate omitting `binaryErasure` satisfies `hasMissingObservation`. -/
theorem rewriteGateMissingObsIsNeedsRun_witness :
    ∃ c : RewriteCandidateState, hasMissingObservation c = true :=
  ⟨{ sampleValidCandidate with
      binaryErasure := { sampleValidCandidate.binaryErasure with present := false } }, rfl⟩

/-- Premise-drop counterexample for Theorem 4: dropping `hmissing` allows an accepted candidate
    whose gate decision is NOT `needsRun`. -/
theorem rewriteGateMissingObsIsNeedsRun_drop_hmissing :
    ∃ c : RewriteCandidateState, evaluateRewriteGate c ≠ GateDecision.needsRun :=
  ⟨sampleValidCandidate, fun h ↦ accepted_ne_needsRun h⟩

/-- Premise-drop counterexample for Theorem 5: dropping `hacc` allows a candidate with
    dropped SLH (`missingSlhOps := 1`) that violates SLH preservation. -/
theorem rewriteGatePreservesSlhAndFlags_drop_hacc :
    ∃ c : RewriteCandidateState, c.missingSlhOps ≠ Nat.zero :=
  ⟨{ sampleValidCandidate with missingSlhOps := Nat.succ Nat.zero },
    fun h ↦ succ_ne_zero Nat.zero h⟩

/-- Witness for Theorem 6: a valid pack containing an AArch64 L1 non-rewrite entry. -/
theorem rewriteGateCapsAArch64AtL1_witness :
    ∃ (entries : List PackEntry) (e : PackEntry),
      validateCryptoPack entries = true ∧ e ∈ entries ∧ e.arch = TargetArch.aarch64 :=
  let e : PackEntry := { arch := .aarch64, level := .l1, definesRewriteLane := false }
  ⟨[e], e, rfl, List.Mem.head [], rfl⟩

/-- Premise-drop counterexample for Theorem 6: dropping `hpack` allows an AArch64 L2 entry. -/
theorem rewriteGateCapsAArch64AtL1_drop_hpack :
    ∃ (entries : List PackEntry) (e : PackEntry),
      e ∈ entries ∧ e.arch = TargetArch.aarch64 ∧ levelAtMostL1 e.level = false :=
  let e : PackEntry := { arch := .aarch64, level := .l2, definesRewriteLane := false }
  ⟨[e], e, List.Mem.head [], rfl, rfl⟩

/-- Premise-drop counterexample for Theorem 6: dropping `harm` allows an x86-64 L2 rewrite entry
    in a valid pack. -/
theorem rewriteGateCapsAArch64AtL1_drop_harm :
    ∃ (entries : List PackEntry) (e : PackEntry),
      validateCryptoPack entries = true ∧ e ∈ entries ∧
      (levelAtMostL1 e.level = false ∧ e.definesRewriteLane = true) :=
  let e : PackEntry := { arch := .x86_64, level := .l2, definesRewriteLane := true }
  ⟨[e], e, rfl, List.Mem.head [], ⟨rfl, rfl⟩⟩

/-- Witness for Theorem 8: an unparseable or unbound counterexample satisfies the hypotheses. -/
theorem rewriteGateRejectsUnreproducedCounterexample_witness :
    ∃ f : SearchFeedback,
      f.kind = FeedbackKind.counterexample ∧ f.validHexInput = false :=
  ⟨{ origin := .differentialTest, kind := .counterexample, reproduced := true,
     validHexInput := false, validHexOutputs := false, outputsDiverge := true,
     replayBound := false }, ⟨rfl, rfl⟩⟩

/-- Premise-drop counterexample for Theorem 8: dropping `hunrep` allows a valid reproduced,
    parseable hex, replay-bound counterexample to pass (`validateFeedback = true`). -/
theorem rewriteGateRejectsUnreproducedCounterexample_drop_hunrep :
    ∃ f : SearchFeedback,
      f.kind = FeedbackKind.counterexample ∧ validateFeedback f = true :=
  ⟨{ origin := .differentialTest, kind := .counterexample, reproduced := true,
     validHexInput := true, validHexOutputs := true, outputsDiverge := true,
     replayBound := true }, ⟨rfl, rfl⟩⟩

/-- Witness for Theorem 9: a proof goal misclassified as counterexample. -/
theorem rewriteGateRejectsProofGoalAsCounterexample_witness :
    ∃ f : SearchFeedback,
      f.origin = FeedbackOrigin.easyCryptProofGoal ∧ f.kind = FeedbackKind.counterexample :=
  ⟨{ origin := .easyCryptProofGoal, kind := .counterexample, reproduced := true,
     validHexInput := true, validHexOutputs := true, outputsDiverge := true,
     replayBound := true }, ⟨rfl, rfl⟩⟩

/-- Premise-drop counterexample for Theorem 9: dropping `hce` (classifying the proof goal
    properly as `diagnostic`) passes validation (`validateFeedback = true`). -/
theorem rewriteGateRejectsProofGoalAsCounterexample_drop_hce :
    ∃ f : SearchFeedback,
      f.origin = FeedbackOrigin.easyCryptProofGoal ∧ validateFeedback f = true :=
  ⟨{ origin := .easyCryptProofGoal, kind := .diagnostic, reproduced := false,
     validHexInput := false, validHexOutputs := false, outputsDiverge := false,
     replayBound := false }, ⟨rfl, rfl⟩⟩

/-- Witness for Theorem 10 (`W4-05`): a candidate whose EasyCrypt command is
    version-only (`commandInvocationValid := false`) satisfies `hbad`. -/
theorem rewriteGateRejectsVersionOnlyCommand_witness :
    ∃ c : RewriteCandidateState,
      c.ecEquiv.commandInvocationValid = false ∧
      evaluateRewriteGate c = GateDecision.rejected :=
  ⟨{ sampleValidCandidate with
      ecEquiv := { sampleValidCandidate.ecEquiv with commandInvocationValid := false } },
    ⟨rfl, rfl⟩⟩

/-- Premise-drop counterexample for Theorem 10 (`W4-05`): dropping `hbad` allows
    `sampleValidCandidate` (with valid invocations and attested logs) to be accepted. -/
theorem rewriteGateRejectsVersionOnlyCommand_drop_hbad :
    ∃ c : RewriteCandidateState, evaluateRewriteGate c = GateDecision.accepted :=
  ⟨sampleValidCandidate, rfl⟩

end JasminRewriteGateProofs
