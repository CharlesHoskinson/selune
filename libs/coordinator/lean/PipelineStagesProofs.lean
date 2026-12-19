/-
  Silverfire v1.0.0 Q13 Six-Stage Pipeline Controller, Stage 4a/4b Split,
  ABBA Selector, Retry Cap, Erratum E2 Checker Fault, Stop-Trigger Precedence,
  and Erratum E3 Fallback Lean 4.36.0 Kernel Proofs
  (`libs/coordinator/lean/PipelineStagesProofs.lean`).

  Proves ALL 30 Wave-3 T13 L3 Lean obligations from `GAMEPLAN.md:237-281`:
    1.  `Q13-01`: `pipelineStageOrder`
    2.  `Q13-02`: `stageAdvanceRequiresGateReceipt`
    3.  `Q13-03`: `gateReceiptRequiresMatchingReplay`
    4.  `Q13-04`: `gateReceiptRequiresApprovedAudit`
    5.  `Q13-05`: `runOpenReceiptStage1Parent`
    6.  `Q13-06`: `stageGateReceiptBindsEvidence`
    7.  `Q13-07`: `stage2AttainableTarget`
    8.  `Q13-08`: `listedAssumptionExcluded`
    9.  `Q13-10`: `stage2FailsOnTargetL0`
    10. `Q13-11`: `stage2FailsOnFloorExceedsTarget`
    11. `Q13-12`: `stage4aDoneRequiresAllSatisfied`
    12. `Q13-13`: `stage4aNoSpeedComparison`
    13. `Q13-14`: `stage4bRequires4aDoneGate`
    14. `Q13-15`: `stage5Requires4bGateReceipt`
    15. `Q13-16`: `stage4bAdvancingFallbackTo4a`
    16. `Q13-18`: `rejectVerdictOrLevelRegression`
    17. `Q13-19`: `rejectAddedAxiom`
    18. `Q13-20`: `rejectFailedSecurityGate`
    19. `Q13-26`: `selectorUsesIncumbentBaseline`
    20. `Q13-27`: `selectorAcceptanceInequality`
    21. `Q13-32`: `retryCapOnToolErrorOrTimeout`
    22. `Q13-33`: `rejectCandidateAfterThirdAttempt`
    23. `Q13-34`: `openCheckerFaultThreeCandidates`
    24. `Q13-35`: `stage4aStopTriggerSet`
    25. `Q13-36`: `stage4bAnd6StopTriggerSet`
    26. `Q13-37`: `stopTriggerPrecedenceOrder`
    27. `Q13-41`: `nonDone4aBlocks4b`
    28. `Q13-42`: `contractDigestChangeReturnsStage2`
    29. `Q13-43`: `stage6FailedSearchKeepsReference`
    30. `Q13-45`: `resetConsecutiveCheckerToolErrorCount`

  Mirrors `libs/coordinator/q13_pipeline.mbt` and
  `libs/coordinator/proofs/pipeline_prove.mbt` with:
    - ZERO `sorry`
    - ZERO `native_decide`
    - ZERO `@[extern]`, `@[implemented_by]`, `unsafe`, or `partial` dependencies
      (uses explicit `casesOn` eliminators so Lean 4.36 `*.ctorIdx._impl` is NEVER referenced!)
    - Standard Lean 4 axioms ONLY (`propext`, `Classical.choice`, `Quot.sound`)
    - Positive non-vacuity witnesses (`*_witness`) AND premise-drop counterexamples
      (`*_drop_*`) for all 30 theorems.
-/

namespace PipelineStagesProofs

/-! ## Kernel-Pure Primitives (Zero `@[extern]` / `ctorIdx._impl` Dependencies) -/

/-- Kernel-pure structural equality on `Nat`. -/
def natEq : Nat → Nat → Bool
  | Nat.zero, Nat.zero => true
  | Nat.succ a, Nat.succ b => natEq a b
  | _, _ => false

/-- Kernel-pure `≤` on `Nat`. -/
def natLe : Nat → Nat → Bool
  | Nat.zero, _ => true
  | Nat.succ _, Nat.zero => false
  | Nat.succ a, Nat.succ b => natLe a b

/-- Kernel-pure `<` on `Nat`. -/
def natLt (a b : Nat) : Bool :=
  natLe (Nat.succ a) b

/-- Kernel-pure addition on `Nat`. -/
def natAdd : Nat → Nat → Nat
  | a, Nat.zero => a
  | a, Nat.succ b => Nat.succ (natAdd a b)

/-- Kernel-pure multiplication on `Nat`. -/
def natMul : Nat → Nat → Nat
  | _, Nat.zero => Nat.zero
  | a, Nat.succ b => natAdd (natMul a b) a

/-- Kernel-pure minimum on `Nat`. -/
def natMin (a b : Nat) : Nat :=
  match natLe a b with
  | true => a
  | false => b

/-- Kernel-pure list existential predicate. -/
def listAny {α : Type} (p : α → Bool) : List α → Bool
  | [] => false
  | x :: xs => p x || listAny p xs

/-- Kernel-pure list universal predicate. -/
def listAll {α : Type} (p : α → Bool) : List α → Bool
  | [] => true
  | x :: xs => p x && listAll p xs

/-- Kernel-pure `Nat` membership test. -/
def listMemNat (xs : List Nat) (target : Nat) : Bool :=
  listAny (fun x ↦ natEq x target) xs

/-- Kernel-pure `Nat` list length. -/
def listLen {α : Type} : List α → Nat
  | [] => Nat.zero
  | _ :: xs => Nat.succ (listLen xs)

/-- Kernel-pure list filter. -/
def listFilter {α : Type} (p : α → Bool) : List α → List α
  | [] => []
  | x :: xs =>
    match p x with
    | true => x :: listFilter p xs
    | false => listFilter p xs

private theorem natEq_refl : ∀ n : Nat, natEq n n = true
  | Nat.zero => rfl
  | Nat.succ n => natEq_refl n

private theorem natEq_eq_true : ∀ a b : Nat, natEq a b = true → a = b
  | Nat.zero, Nat.zero, _ => rfl
  | Nat.succ a, Nat.succ b, h => congrArg Nat.succ (natEq_eq_true a b h)

private theorem natEq_of_ne {a b : Nat} (h : a ≠ b) : natEq a b = false := by
  cases hEq : natEq a b with
  | false => rfl
  | true => exact absurd (natEq_eq_true a b hEq) h

private theorem natLe_refl : ∀ n : Nat, natLe n n = true
  | Nat.zero => rfl
  | Nat.succ n => natLe_refl n

private theorem natLe_false_of_lt : ∀ a b : Nat, natLt b a = true → natLe a b = false
  | Nat.zero, Nat.zero, h => Bool.noConfusion h
  | Nat.zero, Nat.succ _, h => Bool.noConfusion h
  | Nat.succ _, Nat.zero, _ => rfl
  | Nat.succ a, Nat.succ b, h => natLe_false_of_lt a b h

private theorem listAll_false_of_mem {α : Type} (p : α → Bool) {x : α} {xs : List α}
    (hmem : x ∈ xs) (hpx : p x = false) : listAll p xs = false := by
  induction hmem with
  | head _ => simp only [listAll, hpx, Bool.false_and]
  | tail _ _ ih => simp only [listAll, ih, Bool.and_false]

private theorem listAny_true_of_mem {α : Type} (p : α → Bool) {x : α} {xs : List α}
    (hmem : x ∈ xs) (hpx : p x = true) : listAny p xs = true := by
  induction hmem with
  | head _ => simp only [listAny, hpx, Bool.true_or]
  | tail _ _ ih => simp only [listAny, ih, Bool.or_true]

private theorem listMemNat_of_mem {x : Nat} {xs : List Nat} (hmem : x ∈ xs) :
    listMemNat xs x = true :=
  listAny_true_of_mem (fun y ↦ natEq y x) hmem (natEq_refl x)

/-! ## Domain Data Models Mirroring `q13_pipeline.mbt` -/

/-- Six typed pipeline stages plus RunOpen and Complete. -/
inductive Stage where
  | runOpen
  | stage1
  | stage2
  | stage3
  | stage4a
  | stage4b
  | stage5
  | stage6
  | complete

/-- Stage rank (`0..8`) via explicit `Stage.casesOn` (zero `ctorIdx._impl`). -/
def Stage.rank (s : Stage) : Nat :=
  Stage.casesOn s 0 1 2 3 4 5 6 7 8

/-- Next stage in fixed execution order (`Q13-01`). -/
def Stage.next? (s : Stage) : Option Stage :=
  Stage.casesOn s
    (some .stage1)
    (some .stage2)
    (some .stage3)
    (some .stage4a)
    (some .stage4b)
    (some .stage5)
    (some .stage6)
    (some .complete)
    none

/-- Pure predicate testing `s == .stage4a` without `ctorIdx`. -/
def Stage.isStage4a (s : Stage) : Bool :=
  Stage.casesOn s false false false false true false false false false

/-- Pure predicate testing `s == .stage1` without `ctorIdx`. -/
def Stage.isStage1 (s : Stage) : Bool :=
  Stage.casesOn s false true false false false false false false false

/-- Receipt issuer role. -/
inductive IssuerRole where
  | backendLane
  | masterCoordinator

def IssuerRole.isMaster (r : IssuerRole) : Bool :=
  IssuerRole.casesOn r false true

/-- Receipt kind (`silverfire-evidence/2`). -/
inductive ReceiptKind where
  | evidence
  | gate
  | runOpen

def ReceiptKind.isGate (k : ReceiptKind) : Bool :=
  ReceiptKind.casesOn k false true false

def ReceiptKind.isRunOpen (k : ReceiptKind) : Bool :=
  ReceiptKind.casesOn k false false true

/-- Stop trigger enum (`Q13-35`..`Q13-39`). -/
inductive StopTrigger where
  | soundnessBlock
  | done
  | targetMet
  | budget
  | plateau

def StopTrigger.isDone (t : StopTrigger) : Bool :=
  StopTrigger.casesOn t false true false false false

def StopTrigger.isSoundnessBlock (t : StopTrigger) : Bool :=
  StopTrigger.casesOn t true false false false false

def StopTrigger.isTargetMet (t : StopTrigger) : Bool :=
  StopTrigger.casesOn t false false true false false

/-- Canonical 10-value verdict vocabulary (`Q01-03`). -/
inductive Verdict where
  | proved
  | passed
  | failed
  | disproved
  | counterexample
  | timeout
  | unknown
  | unsupported
  | cancelled
  | toolError

def Verdict.isRetryable (v : Verdict) : Bool :=
  Verdict.casesOn v false false false false false true false false false true

def Verdict.isToolError (v : Verdict) : Bool :=
  Verdict.casesOn v false false false false false false false false false true

/-- Stage gate issuance request (`Q13-02`..`Q13-06`). -/
structure GateIssueInput where
  issuer : IssuerRole
  stage : Stage
  parentKind : ReceiptKind
  parentDigest : Nat
  expectedRunOpenDigest : Nat
  expectedTree : Nat
  replayTree : Nat
  expectedToolchain : Nat
  replayToolchain : Nat
  auditApproved : Bool
  stageEvidenceDigests : List Nat
  boundEvidenceDigests : List Nat

/-- Stage transition request (`Q13-01`, `Q13-02`, `Q13-14`, `Q13-15`, `Q13-41`, `W3-09`). -/
structure StageAdvanceInput where
  current : Stage
  target : Stage
  hasGateReceipt : Bool
  gateIssuer : IssuerRole
  gateKind : ReceiptKind
  gateAdvancing : Bool
  stage4aStop : Option StopTrigger
  stage4bAdvancingGate : Bool

/-- Obligation node in Stage 2 / Stage 4a (`Q13-07`, `Q13-08`, `Q13-10`, `Q13-11`, `Q13-12`). -/
structure ObligationRow where
  rowId : Nat
  backendCap : Nat
  usesFloor : Nat
  hasUsesEdges : Bool
  packFloor : Nat
  isNamedAssumption : Bool
  isProvisionalStage5 : Bool
  satisfied : Bool

/-- Hill-climb candidate record (`Q13-13`, `Q13-18`..`Q13-20`, `Q13-42`). -/
structure HillClimbEval where
  stage : Stage
  incumbentU : Nat
  candidateU : Nat
  incumbentLatency : Nat
  candidateLatency : Nat
  verdictRegressed : Bool
  levelRegressed : Bool
  candidateAxioms : List Nat
  incumbentAxioms : List Nat
  securityGatesPassed : Bool
  sealedContractDigest : Nat
  candidateContractDigest : Nat

/-- ABBA selector inputs (`Q13-26`, `Q13-27`), parameterized by fixed-point `scale`. -/
structure SelectorInput where
  incumbentId : Nat
  pairedBaselineId : Nat
  scale : Nat
  gainScaled : Nat
  nfScaled : Nat
  baselineP95 : Nat
  candidateP95 : Nat

/-- Retry decision result (`Q13-32`, `Q13-33`). -/
inductive RetryAction where
  | handleDefinitive
  | retrySameInputs
  | rejectRetryExhausted

def RetryAction.isRetry (a : RetryAction) : Bool :=
  RetryAction.casesOn a false true false

def RetryAction.isReject (a : RetryAction) : Bool :=
  RetryAction.casesOn a false false true

/-- Stage 4b fallback outcome (`Q13-16`, `Q13-48`). -/
inductive Stage4bFallbackOutcome where
  | blockStage5Keep4a
  | advanceStage4aToStage5
  | advanceIncumbentToStage5

def Stage4bFallbackOutcome.isAdvance4a (o : Stage4bFallbackOutcome) : Bool :=
  Stage4bFallbackOutcome.casesOn o false true false

/-- Stage 6 finalization outcome (`Q13-43`). -/
inductive Stage6FinalOutcome where
  | notApplicableNonStage6
  | keepStage5Reference
  | useAcceptedRewrite
  | continueSearch

def Stage6FinalOutcome.isKeepRef (o : Stage6FinalOutcome) : Bool :=
  Stage6FinalOutcome.casesOn o false true false false

/-! ## Pure Specification Functions (Zero `ctorIdx._impl`, Zero `@[extern]`) -/

/-- `Q13-01`: fixed forward order predicate. -/
def isValidStageStep (cur nxt : Stage) : Bool :=
  match cur.next? with
  | some s => natEq s.rank nxt.rank
  | none => false

/-- `Q13-02`, `Q13-14`, `Q13-15`, `Q13-41`, `W3-09`: master-coordinator gate advancement rule
    requiring `gateAdvancing = true` at ALL stages `stage1..stage6` (never ignored at stages 1–3). -/
def canAdvanceStage (inp : StageAdvanceInput) : Bool :=
  let orderOk := isValidStageStep inp.current inp.target
  let gateOk := inp.hasGateReceipt && inp.gateIssuer.isMaster && inp.gateKind.isGate
  let stage4aOk :=
    match inp.stage4aStop with
    | some st => st.isDone
    | none => false
  let stageSpecificOk :=
    Stage.casesOn inp.current
      true
      inp.gateAdvancing
      inp.gateAdvancing
      inp.gateAdvancing
      (inp.gateAdvancing && stage4aOk)
      (inp.gateAdvancing && inp.stage4bAdvancingGate)
      inp.gateAdvancing
      inp.gateAdvancing
      true
  orderOk && gateOk && stageSpecificOk

/-- `Q13-03`, `Q13-04`, `Q13-05`, `Q13-06`: master coordinator gate issuance rule. -/
def canIssueGateReceipt (inp : GateIssueInput) : Bool :=
  let masterOk := inp.issuer.isMaster
  let replayOk :=
    natEq inp.expectedTree inp.replayTree &&
    natEq inp.expectedToolchain inp.replayToolchain
  let parentOk :=
    match inp.stage.isStage1 with
    | true => inp.parentKind.isRunOpen && natEq inp.parentDigest inp.expectedRunOpenDigest
    | false => inp.parentKind.isGate
  let evidenceOk :=
    listAll (fun d ↦ listMemNat inp.boundEvidenceDigests d) inp.stageEvidenceDigests
  masterOk && replayOk && inp.auditApproved && parentOk && evidenceOk

/-- `Q13-07`: Stage 2 attainable target for a single row (`L3 = 3` default when no USES edges). -/
def computeAttainableTarget (backendCap usesFloor : Nat) (hasUsesEdges : Bool) : Nat :=
  let effFloor := match hasUsesEdges with | true => usesFloor | false => 3
  natMin backendCap effFloor

/-- `Q13-08`: Is a row excluded as a named assumption listed in the link Receipt? -/
def isExcludedNamedAssumption (row : ObligationRow) (listedAssumptions : List Nat) : Bool :=
  row.isNamedAssumption && listMemNat listedAssumptions row.rowId

/-- `Q13-08`, `Q13-12`: Stage 4a unsatisfied count `u` (non-provisional, non-excluded). -/
def unsatisfiedCountU (rows : List ObligationRow) (listedAssumptions : List Nat) : Nat :=
  listLen
    (listFilter
      (fun r ↦ !isExcludedNamedAssumption r listedAssumptions && !r.isProvisionalStage5 && !r.satisfied)
      rows)

/-- `Q13-10`, `Q13-11`: Stage 2 obligation feasibility gate. -/
def stage2RowFeasible (attainableTarget packFloor : Nat) : Bool :=
  natLe 1 attainableTarget && natLe packFloor attainableTarget

/-- `Q13-12`: Stage 4a `done` exit eligibility. -/
def stage4aCanExitDone (unsatU : Nat) (openCheckerFault : Bool) : Bool :=
  natEq unsatU 0 && !openCheckerFault

/-- `Q13-18`, `Q13-19`, `Q13-20`, `Q13-42`: Hill-climb admissibility check. -/
def hillClimbCandidateAdmissible (ev : HillClimbEval) : Bool :=
  !ev.verdictRegressed &&
  !ev.levelRegressed &&
  listAll (fun ax ↦ listMemNat ev.incumbentAxioms ax) ev.candidateAxioms &&
  ev.securityGatesPassed &&
  natEq ev.sealedContractDigest ev.candidateContractDigest

/-- `Q13-13`: Stage 4a candidate acceptance (strictly independent of latency/speed). -/
def stage4aAcceptsCandidate (ev : HillClimbEval) : Bool :=
  hillClimbCandidateAdmissible ev && natLt ev.candidateU ev.incumbentU

/-- `Q13-16`, `Q13-48` (Erratum E3): Stage 4b fallback decision. -/
def stage4bFallback (acceptedCount : Nat) (stop : StopTrigger) (hasAdvancingGate : Bool) :
    Stage4bFallbackOutcome :=
  match stop.isSoundnessBlock with
  | true => .blockStage5Keep4a
  | false =>
    match hasAdvancingGate with
    | false => .blockStage5Keep4a
    | true =>
      match natEq acceptedCount 0 with
      | true => .advanceStage4aToStage5
      | false => .advanceIncumbentToStage5

/-- `Q13-26`, `Q13-27`: ABBA candidate selector for any fixed-point scale `inp.scale`. -/
def abbaSelectorAccepts (inp : SelectorInput) : Bool :=
  let baselineOk := natEq inp.pairedBaselineId inp.incumbentId
  let gainOk := natLt (natMul 2 inp.nfScaled) inp.gainScaled
  let p95Ok :=
    natLe
      (natMul inp.candidateP95 inp.scale)
      (natMul inp.baselineP95 (natAdd inp.scale inp.nfScaled))
  baselineOk && gainOk && p95Ok

/-- `Q13-32`, `Q13-33`: Retry decision for `attempt` (`1, 2, 3`) and attempt verdict. -/
def retryActionForAttempt (attempt : Nat) (v : Verdict) : RetryAction :=
  match v.isRetryable with
  | false => .handleDefinitive
  | true =>
    match natLt attempt 3 with
    | true => .retrySameInputs
    | false => .rejectRetryExhausted

/-- `Q13-34`, `Q13-45` (Erratum E2): Update consecutive candidate tool-error streak. -/
def nextConsecutiveToolErrorCount (prevStreak : Nat) (candidateVerdict : Verdict) : Nat :=
  match candidateVerdict.isToolError with
  | false => 0
  | true =>
    match natLe 2 prevStreak with
    | true => 3
    | false => Nat.succ prevStreak

/-- `Q13-34` (Erratum E2): Open checker fault in `SoundnessRecord` iff streak reaches 3. -/
def shouldOpenCheckerFault (streak : Nat) : Bool :=
  natLe 3 streak

/-- `Q13-35`, `Q13-36`, `Q13-37`: Stage-scoped stop-trigger precedence resolution. -/
def resolveStopTrigger
    (stage : Stage)
    (soundnessBlock doneHolds targetMetHolds budgetHolds plateauHolds : Bool) :
    Option StopTrigger :=
  let is4a := stage.isStage4a
  match soundnessBlock with
  | true => some .soundnessBlock
  | false =>
    match is4a && doneHolds with
    | true => some .done
    | false =>
      match !is4a && targetMetHolds with
      | true => some .targetMet
      | false =>
        match budgetHolds with
        | true => some .budget
        | false =>
          match plateauHolds with
          | true => some .plateau
          | false => none

/-- `Q13-42`: Next stage routing on contract digest check. -/
def routeOnContractDigest (cur : Stage) (sealedDigest candidateDigest : Nat) : Stage :=
  match natEq sealedDigest candidateDigest with
  | true => cur
  | false => .stage2

/-- `Q13-43`: Stage 6 finalization preserving frozen Stage 5 reference on zero accepted candidates. -/
def finalizeStage6 (stage : Stage) (acceptedCount : Nat) (stopped : Bool) : Stage6FinalOutcome :=
  let res6 :=
    match stopped with
    | false => .continueSearch
    | true =>
      match natEq acceptedCount 0 with
      | true => .keepStage5Reference
      | false => .useAcceptedRewrite
  Stage.casesOn stage
    .notApplicableNonStage6
    .notApplicableNonStage6
    .notApplicableNonStage6
    .notApplicableNonStage6
    .notApplicableNonStage6
    .notApplicableNonStage6
    .notApplicableNonStage6
    res6
    .notApplicableNonStage6

/-! ## Helper Discriminator Refutations (Zero `ctorIdx._impl`) -/

private theorem stop_ne_soundness_of_not_is (t : StopTrigger) (h : t ≠ .soundnessBlock) :
    t.isSoundnessBlock = false := by
  cases t with
  | soundnessBlock => exact absurd rfl h
  | done | targetMet | budget | plateau => rfl

private theorem verdict_not_toolError_of_ne (v : Verdict) (h : v ≠ .toolError) :
    v.isToolError = false := by
  cases v with
  | toolError => exact absurd rfl h
  | proved | passed | failed | disproved | counterexample | timeout | unknown | unsupported | cancelled =>
    rfl

private theorem false_of_opt_some_targetMet (o : Option StopTrigger)
    (h : o = some .targetMet) :
    (match o with | some st => st.isTargetMet | none => false) = true := by
  subst h
  rfl

private theorem false_of_opt_some_done (o : Option StopTrigger)
    (h : o = some .done) :
    (match o with | some st => st.isDone | none => false) = true := by
  subst h
  rfl

/-! ## All 30 Required L3 Theorems + Positive Witnesses + Premise-Drop Counterexamples -/

/-! ### 1. Q13-01: `pipelineStageOrder` -/
theorem pipelineStageOrder (cur nxt : Stage) (hValid : isValidStageStep cur nxt = true) :
    nxt.rank = Nat.succ cur.rank := by
  cases cur <;> cases nxt <;> first | rfl | exact Bool.noConfusion hValid

theorem pipelineStageOrder_witness :
    ∃ cur nxt : Stage, isValidStageStep cur nxt = true :=
  ⟨.stage3, .stage4a, rfl⟩

theorem pipelineStageOrder_drop_valid :
    ∃ cur nxt : Stage, ¬(isValidStageStep cur nxt = true) ∧ ¬(nxt.rank = Nat.succ cur.rank) :=
  ⟨.stage3, .stage4b, (fun h ↦ Bool.noConfusion h), (fun h ↦ Bool.noConfusion (congrArg (natEq 5) h))⟩

/-! ### 2. Q13-02: `stageAdvanceRequiresGateReceipt` -/
theorem stageAdvanceRequiresGateReceipt
    (inp : StageAdvanceInput)
    (hNoGate :
      inp.hasGateReceipt = false ∨
      inp.gateIssuer = .backendLane ∨
      inp.gateKind ≠ .gate) :
    canAdvanceStage inp = false := by
  rcases hNoGate with h1 | h2 | h3
  · simp only [canAdvanceStage, h1, Bool.false_and, Bool.and_false]
  · simp only [canAdvanceStage, h2, IssuerRole.isMaster, Bool.and_false, Bool.false_and]
  · cases hk : inp.gateKind with
    | gate => exact absurd hk h3
    | evidence => simp only [canAdvanceStage, hk, ReceiptKind.isGate, Bool.and_false, Bool.false_and]
    | runOpen => simp only [canAdvanceStage, hk, ReceiptKind.isGate, Bool.and_false, Bool.false_and]

theorem stageAdvanceRequiresGateReceipt_witness :
    ∃ inp : StageAdvanceInput,
      inp.hasGateReceipt = false ∨ inp.gateIssuer = .backendLane ∨ inp.gateKind ≠ .gate :=
  ⟨{ current := .stage1, target := .stage2, hasGateReceipt := false,
     gateIssuer := .masterCoordinator, gateKind := .gate, gateAdvancing := true,
     stage4aStop := none, stage4bAdvancingGate := false }, Or.inl rfl⟩

theorem stageAdvanceRequiresGateReceipt_drop_nogate :
    ∃ inp : StageAdvanceInput,
      ¬(inp.hasGateReceipt = false ∨ inp.gateIssuer = .backendLane ∨ inp.gateKind ≠ .gate) ∧
      ¬(canAdvanceStage inp = false) :=
  ⟨{ current := .stage1, target := .stage2, hasGateReceipt := true,
     gateIssuer := .masterCoordinator, gateKind := .gate, gateAdvancing := true,
     stage4aStop := none, stage4bAdvancingGate := false },
   (fun h ↦
     match h with
     | Or.inl h1 => Bool.noConfusion h1
     | Or.inr (Or.inl h2) => Bool.noConfusion (congrArg IssuerRole.isMaster h2)
     | Or.inr (Or.inr h3) => h3 rfl),
   (fun h ↦ Bool.noConfusion h)⟩

/-- `W3-09`: Non-advancing gate (`gateAdvancing = false`) is rejected at ALL stages 1..6. -/
theorem stageAdvanceRequiresAdvancingGate
    (inp : StageAdvanceInput)
    (hStage : inp.current ≠ .runOpen ∧ inp.current ≠ .complete)
    (hNotAdv : inp.gateAdvancing = false) :
    canAdvanceStage inp = false := by
  cases inp with
  | mk cur tgt hasGate issuer kind gateAdv stop4a adv4b =>
    simp only at hStage hNotAdv
    subst hNotAdv
    cases cur with
    | runOpen => exact absurd rfl hStage.1
    | complete => exact absurd rfl hStage.2
    | stage1 | stage2 | stage3 | stage4a | stage4b | stage5 | stage6 =>
      simp only [canAdvanceStage, Bool.false_and, Bool.and_false]

theorem stageAdvanceRequiresAdvancingGate_witness :
    ∃ inp : StageAdvanceInput,
      (inp.current ≠ .runOpen ∧ inp.current ≠ .complete) ∧ inp.gateAdvancing = false :=
  ⟨{ current := .stage2, target := .stage3, hasGateReceipt := true,
     gateIssuer := .masterCoordinator, gateKind := .gate, gateAdvancing := false,
     stage4aStop := none, stage4bAdvancingGate := false },
   ⟨(fun h ↦ Bool.noConfusion (congrArg (fun s ↦ natEq s.rank 2) h)),
    (fun h ↦ Bool.noConfusion (congrArg (fun s ↦ natEq s.rank 2) h))⟩, rfl⟩

theorem stageAdvanceRequiresAdvancingGate_drop_notadv :
    ∃ inp : StageAdvanceInput,
      (inp.current ≠ .runOpen ∧ inp.current ≠ .complete) ∧
      ¬(inp.gateAdvancing = false) ∧
      ¬(canAdvanceStage inp = false) :=
  ⟨{ current := .stage2, target := .stage3, hasGateReceipt := true,
     gateIssuer := .masterCoordinator, gateKind := .gate, gateAdvancing := true,
     stage4aStop := none, stage4bAdvancingGate := false },
   ⟨(fun h ↦ Bool.noConfusion (congrArg (fun s ↦ natEq s.rank 2) h)),
    (fun h ↦ Bool.noConfusion (congrArg (fun s ↦ natEq s.rank 2) h))⟩,
   (fun h ↦ Bool.noConfusion h), (fun h ↦ Bool.noConfusion h)⟩

/-! ### 3. Q13-03: `gateReceiptRequiresMatchingReplay` -/
theorem gateReceiptRequiresMatchingReplay
    (inp : GateIssueInput)
    (hMismatch : inp.expectedTree ≠ inp.replayTree ∨ inp.expectedToolchain ≠ inp.replayToolchain) :
    canIssueGateReceipt inp = false := by
  rcases hMismatch with ht | htc
  · simp only [canIssueGateReceipt, natEq_of_ne ht, Bool.false_and, Bool.and_false]
  · simp only [canIssueGateReceipt, natEq_of_ne htc, Bool.and_false, Bool.false_and]

theorem gateReceiptRequiresMatchingReplay_witness :
    ∃ inp : GateIssueInput,
      inp.expectedTree ≠ inp.replayTree ∨ inp.expectedToolchain ≠ inp.replayToolchain :=
  ⟨{ issuer := .masterCoordinator, stage := .stage1, parentKind := .runOpen,
     parentDigest := 1, expectedRunOpenDigest := 1,
     expectedTree := 10, replayTree := 20, expectedToolchain := 5, replayToolchain := 5,
     auditApproved := true, stageEvidenceDigests := [1], boundEvidenceDigests := [1] },
   Or.inl (fun h ↦ Bool.noConfusion (congrArg (natEq 10) h))⟩

theorem gateReceiptRequiresMatchingReplay_drop_mismatch :
    ∃ inp : GateIssueInput,
      ¬(inp.expectedTree ≠ inp.replayTree ∨ inp.expectedToolchain ≠ inp.replayToolchain) ∧
      ¬(canIssueGateReceipt inp = false) :=
  ⟨{ issuer := .masterCoordinator, stage := .stage1, parentKind := .runOpen,
     parentDigest := 1, expectedRunOpenDigest := 1,
     expectedTree := 10, replayTree := 10, expectedToolchain := 5, replayToolchain := 5,
     auditApproved := true, stageEvidenceDigests := [1], boundEvidenceDigests := [1] },
   (fun h ↦ match h with | Or.inl h1 => h1 rfl | Or.inr h2 => h2 rfl),
   (fun h ↦ Bool.noConfusion h)⟩

/-! ### 4. Q13-04: `gateReceiptRequiresApprovedAudit` -/
theorem gateReceiptRequiresApprovedAudit
    (inp : GateIssueInput)
    (hUnapproved : inp.auditApproved = false) :
    canIssueGateReceipt inp = false := by
  simp only [canIssueGateReceipt, hUnapproved, Bool.and_false, Bool.false_and]

theorem gateReceiptRequiresApprovedAudit_witness :
    ∃ inp : GateIssueInput, inp.auditApproved = false :=
  ⟨{ issuer := .masterCoordinator, stage := .stage1, parentKind := .runOpen,
     parentDigest := 1, expectedRunOpenDigest := 1,
     expectedTree := 10, replayTree := 10, expectedToolchain := 5, replayToolchain := 5,
     auditApproved := false, stageEvidenceDigests := [1], boundEvidenceDigests := [1] }, rfl⟩

theorem gateReceiptRequiresApprovedAudit_drop_unapproved :
    ∃ inp : GateIssueInput, ¬(inp.auditApproved = false) ∧ ¬(canIssueGateReceipt inp = false) :=
  ⟨{ issuer := .masterCoordinator, stage := .stage1, parentKind := .runOpen,
     parentDigest := 1, expectedRunOpenDigest := 1,
     expectedTree := 10, replayTree := 10, expectedToolchain := 5, replayToolchain := 5,
     auditApproved := true, stageEvidenceDigests := [1], boundEvidenceDigests := [1] },
   (fun h ↦ Bool.noConfusion h), (fun h ↦ Bool.noConfusion h)⟩

/-! ### 5. Q13-05: `runOpenReceiptStage1Parent` -/
theorem runOpenReceiptStage1Parent
    (inp : GateIssueInput)
    (hStage1 : inp.stage = .stage1)
    (hIssued : canIssueGateReceipt inp = true) :
    inp.parentKind = .runOpen ∧ inp.parentDigest = inp.expectedRunOpenDigest := by
  cases inp with
  | mk issuer stage parentKind parentDigest expRo expTree repTree expTc repTc audit evs bnds =>
    simp only at hStage1
    subst hStage1
    cases parentKind with
    | evidence =>
      simp only [canIssueGateReceipt, Stage.isStage1, ReceiptKind.isRunOpen,
        Bool.false_and, Bool.and_false] at hIssued
      exact Bool.noConfusion hIssued
    | gate =>
      simp only [canIssueGateReceipt, Stage.isStage1, ReceiptKind.isRunOpen,
        Bool.false_and, Bool.and_false] at hIssued
      exact Bool.noConfusion hIssued
    | runOpen =>
      simp only [canIssueGateReceipt, Stage.isStage1, ReceiptKind.isRunOpen,
        Bool.true_and, Bool.and_eq_true] at hIssued
      exact ⟨rfl, natEq_eq_true parentDigest expRo hIssued.1.2⟩

theorem runOpenReceiptStage1Parent_witness :
    ∃ inp : GateIssueInput, inp.stage = .stage1 ∧ canIssueGateReceipt inp = true :=
  ⟨{ issuer := .masterCoordinator, stage := .stage1, parentKind := .runOpen,
     parentDigest := 7, expectedRunOpenDigest := 7,
     expectedTree := 10, replayTree := 10, expectedToolchain := 5, replayToolchain := 5,
     auditApproved := true, stageEvidenceDigests := [1], boundEvidenceDigests := [1] },
   rfl, rfl⟩

theorem runOpenReceiptStage1Parent_drop_stage1 :
    ∃ inp : GateIssueInput,
      canIssueGateReceipt inp = true ∧
      ¬(inp.stage = .stage1) ∧
      ¬(inp.parentKind = .runOpen ∧ inp.parentDigest = inp.expectedRunOpenDigest) :=
  ⟨{ issuer := .masterCoordinator, stage := .stage2, parentKind := .gate,
     parentDigest := 9, expectedRunOpenDigest := 7,
     expectedTree := 10, replayTree := 10, expectedToolchain := 5, replayToolchain := 5,
     auditApproved := true, stageEvidenceDigests := [1], boundEvidenceDigests := [1] },
   rfl,
   (fun h ↦ Bool.noConfusion (congrArg Stage.isStage1 h)),
   (fun h ↦ Bool.noConfusion (congrArg ReceiptKind.isRunOpen h.1))⟩

theorem runOpenReceiptStage1Parent_drop_issued :
    ∃ inp : GateIssueInput,
      inp.stage = .stage1 ∧
      ¬(canIssueGateReceipt inp = true) ∧
      ¬(inp.parentKind = .runOpen ∧ inp.parentDigest = inp.expectedRunOpenDigest) :=
  ⟨{ issuer := .masterCoordinator, stage := .stage1, parentKind := .runOpen,
     parentDigest := 9, expectedRunOpenDigest := 7,
     expectedTree := 10, replayTree := 10, expectedToolchain := 5, replayToolchain := 5,
     auditApproved := true, stageEvidenceDigests := [1], boundEvidenceDigests := [1] },
   rfl,
   (fun h ↦ Bool.noConfusion h),
   (fun h ↦ Bool.noConfusion (congrArg (natEq 9) h.2))⟩

/-! ### 6. Q13-06: `stageGateReceiptBindsEvidence` -/
theorem stageGateReceiptBindsEvidence
    (inp : GateIssueInput)
    (d : Nat)
    (hInStage : d ∈ inp.stageEvidenceDigests)
    (hMissing : listMemNat inp.boundEvidenceDigests d = false) :
    canIssueGateReceipt inp = false := by
  have hall :
      listAll (fun x ↦ listMemNat inp.boundEvidenceDigests x) inp.stageEvidenceDigests = false :=
    listAll_false_of_mem (fun x ↦ listMemNat inp.boundEvidenceDigests x) hInStage hMissing
  simp only [canIssueGateReceipt, hall, Bool.and_false]

theorem stageGateReceiptBindsEvidence_witness :
    ∃ (inp : GateIssueInput) (d : Nat),
      d ∈ inp.stageEvidenceDigests ∧ listMemNat inp.boundEvidenceDigests d = false :=
  ⟨{ issuer := .masterCoordinator, stage := .stage1, parentKind := .runOpen,
     parentDigest := 1, expectedRunOpenDigest := 1,
     expectedTree := 10, replayTree := 10, expectedToolchain := 5, replayToolchain := 5,
     auditApproved := true, stageEvidenceDigests := [1, 2], boundEvidenceDigests := [1] },
   2, List.Mem.tail 1 (List.Mem.head []), rfl⟩

theorem stageGateReceiptBindsEvidence_drop_missing :
    ∃ (inp : GateIssueInput) (d : Nat),
      d ∈ inp.stageEvidenceDigests ∧
      ¬(listMemNat inp.boundEvidenceDigests d = false) ∧
      ¬(canIssueGateReceipt inp = false) :=
  ⟨{ issuer := .masterCoordinator, stage := .stage1, parentKind := .runOpen,
     parentDigest := 1, expectedRunOpenDigest := 1,
     expectedTree := 10, replayTree := 10, expectedToolchain := 5, replayToolchain := 5,
     auditApproved := true, stageEvidenceDigests := [1], boundEvidenceDigests := [1] },
   1, List.Mem.head [], (fun h ↦ Bool.noConfusion h), (fun h ↦ Bool.noConfusion h)⟩

/-! ### 7. Q13-07: `stage2AttainableTarget` -/
theorem stage2AttainableTarget
    (backendCap usesFloor : Nat)
    (hasUsesEdges : Bool)
    (hCap : natLe backendCap 3 = true) :
    natLe (computeAttainableTarget backendCap usesFloor hasUsesEdges) backendCap = true ∧
    (hasUsesEdges = true →
      natLe (computeAttainableTarget backendCap usesFloor hasUsesEdges) usesFloor = true) ∧
    (hasUsesEdges = false →
      computeAttainableTarget backendCap usesFloor hasUsesEdges = backendCap) := by
  cases hasUsesEdges with
  | false =>
    simp only [computeAttainableTarget, natMin, hCap]
    exact ⟨natLe_refl backendCap, fun h ↦ Bool.noConfusion h, fun _ ↦ trivial⟩
  | true =>
    simp only [computeAttainableTarget, natMin]
    cases hle : natLe backendCap usesFloor with
    | true =>
      exact ⟨natLe_refl backendCap, fun _ ↦ hle, fun h ↦ Bool.noConfusion h⟩
    | false =>
      have hflip : natLe usesFloor backendCap = true := by
        clear hCap
        induction backendCap generalizing usesFloor with
        | zero => exact Bool.noConfusion hle
        | succ a ih =>
          cases usesFloor with
          | zero => rfl
          | succ b => exact ih b hle
      exact ⟨hflip, fun _ ↦ natLe_refl usesFloor, fun h ↦ Bool.noConfusion h⟩

theorem stage2AttainableTarget_witness :
    ∃ backendCap _usesFloor : Nat, ∃ _hasUsesEdges : Bool, natLe backendCap 3 = true :=
  ⟨3, 1, true, rfl⟩

theorem stage2AttainableTarget_drop_cap :
    ∃ backendCap usesFloor : Nat, ∃ hasUsesEdges : Bool,
      ¬(natLe backendCap 3 = true) ∧
      ¬(natLe (computeAttainableTarget backendCap usesFloor hasUsesEdges) backendCap = true ∧
        (hasUsesEdges = true →
          natLe (computeAttainableTarget backendCap usesFloor hasUsesEdges) usesFloor = true) ∧
        (hasUsesEdges = false →
          computeAttainableTarget backendCap usesFloor hasUsesEdges = backendCap)) :=
  ⟨4, 3, false, (fun h ↦ Bool.noConfusion h),
   fun h ↦ Bool.noConfusion (congrArg (natEq 3) (h.2.2 rfl))⟩

/-! ### 8. Q13-08: `listedAssumptionExcluded` -/
theorem listedAssumptionExcluded
    (row : ObligationRow)
    (listedAssumptions : List Nat)
    (hNamed : row.isNamedAssumption = true)
    (hListed : row.rowId ∈ listedAssumptions) :
    isExcludedNamedAssumption row listedAssumptions = true ∧
    unsatisfiedCountU [row] listedAssumptions = 0 := by
  have hmem : listMemNat listedAssumptions row.rowId = true := listMemNat_of_mem hListed
  have hexcl : isExcludedNamedAssumption row listedAssumptions = true := by
    simp only [isExcludedNamedAssumption, hNamed, hmem, Bool.and_self]
  refine ⟨hexcl, ?_⟩
  simp only [unsatisfiedCountU, listFilter, listLen, hexcl, Bool.not_true, Bool.false_and]

theorem listedAssumptionExcluded_witness :
    ∃ (row : ObligationRow) (listed : List Nat),
      row.isNamedAssumption = true ∧ row.rowId ∈ listed :=
  ⟨{ rowId := 42, backendCap := 3, usesFloor := 3, hasUsesEdges := false, packFloor := 1,
     isNamedAssumption := true, isProvisionalStage5 := false, satisfied := false },
   [42], rfl, List.Mem.head []⟩

theorem listedAssumptionExcluded_drop_listed :
    ∃ (row : ObligationRow) (listed : List Nat),
      row.isNamedAssumption = true ∧
      ¬(row.rowId ∈ listed) ∧
      ¬(isExcludedNamedAssumption row listed = true ∧ unsatisfiedCountU [row] listed = 0) :=
  ⟨{ rowId := 42, backendCap := 3, usesFloor := 3, hasUsesEdges := false, packFloor := 1,
     isNamedAssumption := true, isProvisionalStage5 := false, satisfied := false },
   [], rfl, (fun h ↦ nomatch h), (fun h ↦ Bool.noConfusion h.1)⟩

/-! ### 9. Q13-10: `stage2FailsOnTargetL0` -/
theorem stage2FailsOnTargetL0
    (attainableTarget packFloor : Nat)
    (hL0 : attainableTarget = 0) :
    stage2RowFeasible attainableTarget packFloor = false := by
  subst hL0
  rfl

theorem stage2FailsOnTargetL0_witness :
    ∃ attainableTarget _packFloor : Nat, attainableTarget = 0 :=
  ⟨0, 0, rfl⟩

theorem stage2FailsOnTargetL0_drop_l0 :
    ∃ attainableTarget packFloor : Nat,
      ¬(attainableTarget = 0) ∧ ¬(stage2RowFeasible attainableTarget packFloor = false) :=
  ⟨2, 1, (fun h ↦ Bool.noConfusion (congrArg (natEq 2) h)), (fun h ↦ Bool.noConfusion h)⟩

/-! ### 10. Q13-11: `stage2FailsOnFloorExceedsTarget` -/
theorem stage2FailsOnFloorExceedsTarget
    (attainableTarget packFloor : Nat)
    (hExceeds : natLt attainableTarget packFloor = true) :
    stage2RowFeasible attainableTarget packFloor = false := by
  have hFalse : natLe packFloor attainableTarget = false :=
    natLe_false_of_lt packFloor attainableTarget hExceeds
  simp only [stage2RowFeasible, hFalse, Bool.and_false]

theorem stage2FailsOnFloorExceedsTarget_witness :
    ∃ attainableTarget packFloor : Nat, natLt attainableTarget packFloor = true :=
  ⟨1, 2, rfl⟩

theorem stage2FailsOnFloorExceedsTarget_drop_exceeds :
    ∃ attainableTarget packFloor : Nat,
      ¬(natLt attainableTarget packFloor = true) ∧
      ¬(stage2RowFeasible attainableTarget packFloor = false) :=
  ⟨2, 2, (fun h ↦ Bool.noConfusion h), (fun h ↦ Bool.noConfusion h)⟩

/-! ### 11. Q13-12: `stage4aDoneRequiresAllSatisfied` -/
theorem stage4aDoneRequiresAllSatisfied
    (unsatU : Nat)
    (openCheckerFault : Bool)
    (hBlocked : unsatU ≠ 0 ∨ openCheckerFault = true) :
    stage4aCanExitDone unsatU openCheckerFault = false := by
  rcases hBlocked with hu | hf
  · simp only [stage4aCanExitDone, natEq_of_ne hu, Bool.false_and]
  · simp only [stage4aCanExitDone, hf, Bool.not_true, Bool.and_false]

theorem stage4aDoneRequiresAllSatisfied_witness :
    ∃ (unsatU : Nat) (openFault : Bool), unsatU ≠ 0 ∨ openFault = true :=
  ⟨1, false, Or.inl (fun h ↦ Bool.noConfusion (congrArg (natEq 1) h))⟩

theorem stage4aDoneRequiresAllSatisfied_drop_blocked :
    ∃ (unsatU : Nat) (openFault : Bool),
      ¬(unsatU ≠ 0 ∨ openFault = true) ∧
      ¬(stage4aCanExitDone unsatU openFault = false) :=
  ⟨0, false,
   (fun h ↦ match h with | Or.inl h1 => h1 rfl | Or.inr h2 => Bool.noConfusion h2),
   (fun h ↦ Bool.noConfusion h)⟩

/-! ### 12. Q13-13: `stage4aNoSpeedComparison` -/
theorem stage4aNoSpeedComparison
    (ev : HillClimbEval)
    (slowLat fastLat : Nat)
    (hAdm : hillClimbCandidateAdmissible ev = true) :
    (natLt ev.candidateU ev.incumbentU = true →
      stage4aAcceptsCandidate { ev with candidateLatency := slowLat } = true) ∧
    (natLt ev.candidateU ev.incumbentU = false →
      stage4aAcceptsCandidate { ev with candidateLatency := fastLat } = false) ∧
    stage4aAcceptsCandidate { ev with candidateLatency := slowLat } =
    stage4aAcceptsCandidate { ev with candidateLatency := fastLat } := by
  have h1 :
      natLt ev.candidateU ev.incumbentU = true →
      stage4aAcceptsCandidate { ev with candidateLatency := slowLat } = true := by
    intro hlt
    have heq : hillClimbCandidateAdmissible { ev with candidateLatency := slowLat } =
        hillClimbCandidateAdmissible ev := rfl
    simp only [stage4aAcceptsCandidate, heq, hAdm, hlt, Bool.and_self]
  have h2 :
      natLt ev.candidateU ev.incumbentU = false →
      stage4aAcceptsCandidate { ev with candidateLatency := fastLat } = false := by
    intro hge
    have heq : hillClimbCandidateAdmissible { ev with candidateLatency := fastLat } =
        hillClimbCandidateAdmissible ev := rfl
    simp only [stage4aAcceptsCandidate, heq, hAdm, hge, Bool.and_false]
  exact ⟨h1, h2, rfl⟩

theorem stage4aNoSpeedComparison_witness :
    ∃ (ev : HillClimbEval) (slowLat fastLat : Nat),
      hillClimbCandidateAdmissible ev = true ∧
      natLt ev.incumbentLatency slowLat = true ∧
      natLt fastLat ev.incumbentLatency = true :=
  ⟨{ stage := .stage4a, incumbentU := 2, candidateU := 1,
     incumbentLatency := 10, candidateLatency := 20,
     verdictRegressed := false, levelRegressed := false,
     candidateAxioms := [1], incumbentAxioms := [1],
     securityGatesPassed := true,
     sealedContractDigest := 7, candidateContractDigest := 7 },
   25, 2, rfl, rfl, rfl⟩

theorem stage4aNoSpeedComparison_drop_adm :
    ∃ (ev : HillClimbEval) (slowLat fastLat : Nat),
      ¬(hillClimbCandidateAdmissible ev = true) ∧
      ¬((natLt ev.candidateU ev.incumbentU = true →
          stage4aAcceptsCandidate { ev with candidateLatency := slowLat } = true) ∧
        (natLt ev.candidateU ev.incumbentU = false →
          stage4aAcceptsCandidate { ev with candidateLatency := fastLat } = false) ∧
        stage4aAcceptsCandidate { ev with candidateLatency := slowLat } =
        stage4aAcceptsCandidate { ev with candidateLatency := fastLat }) :=
  ⟨{ stage := .stage4a, incumbentU := 2, candidateU := 1,
     incumbentLatency := 10, candidateLatency := 20,
     verdictRegressed := true, levelRegressed := false,
     candidateAxioms := [1], incumbentAxioms := [1],
     securityGatesPassed := true,
     sealedContractDigest := 7, candidateContractDigest := 7 },
   25, 2, (fun h ↦ Bool.noConfusion h), (fun h ↦ Bool.noConfusion (h.1 rfl))⟩

/-! ### 13. Q13-14: `stage4bRequires4aDoneGate` -/
theorem stage4bRequires4aDoneGate
    (inp : StageAdvanceInput)
    (hFrom4a : inp.current = .stage4a)
    (hNotDone : inp.stage4aStop ≠ some .done) :
    canAdvanceStage inp = false := by
  cases inp with
  | mk cur tgt hasGate issuer kind gateAdv stop4a adv4b =>
    simp only at hFrom4a hNotDone
    subst hFrom4a
    cases stop4a with
    | none => simp only [canAdvanceStage, Bool.and_false]
    | some st =>
      cases st with
      | done => exact absurd rfl hNotDone
      | soundnessBlock | targetMet | budget | plateau =>
        simp only [canAdvanceStage, StopTrigger.isDone, Bool.and_false]

theorem stage4bRequires4aDoneGate_witness :
    ∃ inp : StageAdvanceInput, inp.current = .stage4a ∧ inp.stage4aStop ≠ some .done :=
  ⟨{ current := .stage4a, target := .stage4b, hasGateReceipt := true,
     gateIssuer := .masterCoordinator, gateKind := .gate, gateAdvancing := true,
     stage4aStop := some .budget, stage4bAdvancingGate := false },
   rfl, (fun h ↦ Bool.noConfusion (false_of_opt_some_done (some .budget) h))⟩

theorem stage4bRequires4aDoneGate_drop_notdone :
    ∃ inp : StageAdvanceInput,
      inp.current = .stage4a ∧
      ¬(inp.stage4aStop ≠ some .done) ∧
      ¬(canAdvanceStage inp = false) :=
  ⟨{ current := .stage4a, target := .stage4b, hasGateReceipt := true,
     gateIssuer := .masterCoordinator, gateKind := .gate, gateAdvancing := true,
     stage4aStop := some .done, stage4bAdvancingGate := false },
   rfl, (fun h ↦ h rfl), (fun h ↦ Bool.noConfusion h)⟩

/-! ### 14. Q13-15: `stage5Requires4bGateReceipt` -/
theorem stage5Requires4bGateReceipt
    (inp : StageAdvanceInput)
    (hTo5 : inp.target = .stage5)
    (hCan : canAdvanceStage inp = true) :
    inp.current = .stage4b ∧
    inp.hasGateReceipt = true ∧
    inp.gateIssuer = .masterCoordinator ∧
    inp.gateKind = .gate ∧
    inp.stage4bAdvancingGate = true := by
  cases inp with
  | mk cur tgt hasGate issuer kind gateAdv stop4a adv4b =>
    simp only at hTo5
    subst hTo5
    cases cur with
    | runOpen | stage1 | stage2 | stage3 | stage4a | stage5 | stage6 | complete =>
      simp only [canAdvanceStage, isValidStageStep, Stage.next?, Stage.rank, natEq,
        Bool.false_and] at hCan
      exact Bool.noConfusion hCan
    | stage4b =>
      cases hasGate with
      | false =>
        simp only [canAdvanceStage, Bool.false_and, Bool.and_false] at hCan
        exact Bool.noConfusion hCan
      | true =>
        cases issuer with
        | backendLane =>
          simp only [canAdvanceStage, IssuerRole.isMaster, Bool.and_false, Bool.false_and] at hCan
          exact Bool.noConfusion hCan
        | masterCoordinator =>
          cases kind with
          | evidence | runOpen =>
            simp only [canAdvanceStage, ReceiptKind.isGate, Bool.and_false, Bool.false_and] at hCan
            exact Bool.noConfusion hCan
          | gate =>
            cases adv4b with
            | false =>
              simp only [canAdvanceStage, Bool.and_false] at hCan
              exact Bool.noConfusion hCan
            | true => exact ⟨rfl, rfl, rfl, rfl, rfl⟩

theorem stage5Requires4bGateReceipt_witness :
    ∃ inp : StageAdvanceInput, inp.target = .stage5 ∧ canAdvanceStage inp = true :=
  ⟨{ current := .stage4b, target := .stage5, hasGateReceipt := true,
     gateIssuer := .masterCoordinator, gateKind := .gate, gateAdvancing := true,
     stage4aStop := some .done, stage4bAdvancingGate := true }, rfl, rfl⟩

theorem stage5Requires4bGateReceipt_drop_can :
    ∃ inp : StageAdvanceInput,
      inp.target = .stage5 ∧
      ¬(canAdvanceStage inp = true) ∧
      ¬(inp.current = .stage4b ∧ inp.hasGateReceipt = true ∧
        inp.gateIssuer = .masterCoordinator ∧ inp.gateKind = .gate ∧
        inp.stage4bAdvancingGate = true) :=
  ⟨{ current := .stage4a, target := .stage5, hasGateReceipt := true,
     gateIssuer := .masterCoordinator, gateKind := .gate, gateAdvancing := true,
     stage4aStop := some .done, stage4bAdvancingGate := false },
   rfl, (fun h ↦ Bool.noConfusion h), (fun h ↦ Bool.noConfusion (congrArg Stage.isStage4a h.1))⟩

/-! ### 15. Q13-16: `stage4bAdvancingFallbackTo4a` (Erratum E3) -/
theorem stage4bAdvancingFallbackTo4a
    (acceptedCount : Nat)
    (stop : StopTrigger)
    (hasAdvancingGate : Bool)
    (hZero : acceptedCount = 0)
    (hNotSound : stop ≠ .soundnessBlock)
    (hAdv : hasAdvancingGate = true) :
    stage4bFallback acceptedCount stop hasAdvancingGate = .advanceStage4aToStage5 := by
  subst hZero
  subst hAdv
  have hns : stop.isSoundnessBlock = false := stop_ne_soundness_of_not_is stop hNotSound
  simp only [stage4bFallback, hns, natEq]

theorem stage4bAdvancingFallbackTo4a_witness :
    ∃ (acceptedCount : Nat) (stop : StopTrigger) (hasAdv : Bool),
      acceptedCount = 0 ∧ stop ≠ .soundnessBlock ∧ hasAdv = true :=
  ⟨0, .plateau, true, rfl, (fun h ↦ Bool.noConfusion (congrArg StopTrigger.isSoundnessBlock h)), rfl⟩

theorem stage4bAdvancingFallbackTo4a_drop_notsound :
    ∃ (acceptedCount : Nat) (stop : StopTrigger) (hasAdv : Bool),
      acceptedCount = 0 ∧
      hasAdv = true ∧
      ¬(stop ≠ .soundnessBlock) ∧
      ¬(stage4bFallback acceptedCount stop hasAdv = .advanceStage4aToStage5) :=
  ⟨0, .soundnessBlock, true, rfl, rfl, (fun h ↦ h rfl),
   (fun h ↦ Bool.noConfusion (congrArg Stage4bFallbackOutcome.isAdvance4a h))⟩

theorem stage4bAdvancingFallbackTo4a_drop_adv :
    ∃ (acceptedCount : Nat) (stop : StopTrigger) (hasAdv : Bool),
      acceptedCount = 0 ∧
      stop ≠ .soundnessBlock ∧
      ¬(hasAdv = true) ∧
      ¬(stage4bFallback acceptedCount stop hasAdv = .advanceStage4aToStage5) :=
  ⟨0, .plateau, false, rfl,
   (fun h ↦ Bool.noConfusion (congrArg StopTrigger.isSoundnessBlock h)),
   (fun h ↦ Bool.noConfusion h),
   (fun h ↦ Bool.noConfusion (congrArg Stage4bFallbackOutcome.isAdvance4a h))⟩

/-! ### 16. Q13-18: `rejectVerdictOrLevelRegression` -/
theorem rejectVerdictOrLevelRegression
    (ev : HillClimbEval)
    (hReg : ev.verdictRegressed = true ∨ ev.levelRegressed = true) :
    hillClimbCandidateAdmissible ev = false := by
  rcases hReg with hv | hl
  · simp only [hillClimbCandidateAdmissible, hv, Bool.not_true, Bool.false_and]
  · simp only [hillClimbCandidateAdmissible, hl, Bool.not_true, Bool.and_false, Bool.false_and]

theorem rejectVerdictOrLevelRegression_witness :
    ∃ ev : HillClimbEval, ev.verdictRegressed = true ∨ ev.levelRegressed = true :=
  ⟨{ stage := .stage4b, incumbentU := 0, candidateU := 0,
     incumbentLatency := 10, candidateLatency := 8,
     verdictRegressed := false, levelRegressed := true,
     candidateAxioms := [], incumbentAxioms := [],
     securityGatesPassed := true, sealedContractDigest := 1, candidateContractDigest := 1 },
   Or.inr rfl⟩

theorem rejectVerdictOrLevelRegression_drop_reg :
    ∃ ev : HillClimbEval,
      ¬(ev.verdictRegressed = true ∨ ev.levelRegressed = true) ∧
      ¬(hillClimbCandidateAdmissible ev = false) :=
  ⟨{ stage := .stage4b, incumbentU := 0, candidateU := 0,
     incumbentLatency := 10, candidateLatency := 8,
     verdictRegressed := false, levelRegressed := false,
     candidateAxioms := [], incumbentAxioms := [],
     securityGatesPassed := true, sealedContractDigest := 1, candidateContractDigest := 1 },
   (fun h ↦ match h with | Or.inl h1 => Bool.noConfusion h1 | Or.inr h2 => Bool.noConfusion h2),
   (fun h ↦ Bool.noConfusion h)⟩

/-! ### 17. Q13-19: `rejectAddedAxiom` -/
theorem rejectAddedAxiom
    (ev : HillClimbEval)
    (ax : Nat)
    (hInCand : ax ∈ ev.candidateAxioms)
    (hNotInInc : listMemNat ev.incumbentAxioms ax = false) :
    hillClimbCandidateAdmissible ev = false := by
  have hall : listAll (fun x ↦ listMemNat ev.incumbentAxioms x) ev.candidateAxioms = false :=
    listAll_false_of_mem (fun x ↦ listMemNat ev.incumbentAxioms x) hInCand hNotInInc
  simp only [hillClimbCandidateAdmissible, hall, Bool.and_false, Bool.false_and]

theorem rejectAddedAxiom_witness :
    ∃ (ev : HillClimbEval) (ax : Nat),
      ax ∈ ev.candidateAxioms ∧ listMemNat ev.incumbentAxioms ax = false :=
  ⟨{ stage := .stage4b, incumbentU := 0, candidateU := 0,
     incumbentLatency := 10, candidateLatency := 8,
     verdictRegressed := false, levelRegressed := false,
     candidateAxioms := [1, 9], incumbentAxioms := [1],
     securityGatesPassed := true, sealedContractDigest := 1, candidateContractDigest := 1 },
   9, List.Mem.tail 1 (List.Mem.head []), rfl⟩

theorem rejectAddedAxiom_drop_notin :
    ∃ (ev : HillClimbEval) (ax : Nat),
      ax ∈ ev.candidateAxioms ∧
      ¬(listMemNat ev.incumbentAxioms ax = false) ∧
      ¬(hillClimbCandidateAdmissible ev = false) :=
  ⟨{ stage := .stage4b, incumbentU := 0, candidateU := 0,
     incumbentLatency := 10, candidateLatency := 8,
     verdictRegressed := false, levelRegressed := false,
     candidateAxioms := [1], incumbentAxioms := [1],
     securityGatesPassed := true, sealedContractDigest := 1, candidateContractDigest := 1 },
   1, List.Mem.head [], (fun h ↦ Bool.noConfusion h), (fun h ↦ Bool.noConfusion h)⟩

/-! ### 18. Q13-20: `rejectFailedSecurityGate` -/
theorem rejectFailedSecurityGate
    (ev : HillClimbEval)
    (hSecFail : ev.securityGatesPassed = false) :
    hillClimbCandidateAdmissible ev = false := by
  simp only [hillClimbCandidateAdmissible, hSecFail, Bool.and_false, Bool.false_and]

theorem rejectFailedSecurityGate_witness :
    ∃ ev : HillClimbEval, ev.securityGatesPassed = false :=
  ⟨{ stage := .stage6, incumbentU := 0, candidateU := 0,
     incumbentLatency := 10, candidateLatency := 5,
     verdictRegressed := false, levelRegressed := false,
     candidateAxioms := [], incumbentAxioms := [],
     securityGatesPassed := false, sealedContractDigest := 1, candidateContractDigest := 1 }, rfl⟩

theorem rejectFailedSecurityGate_drop_fail :
    ∃ ev : HillClimbEval,
      ¬(ev.securityGatesPassed = false) ∧ ¬(hillClimbCandidateAdmissible ev = false) :=
  ⟨{ stage := .stage6, incumbentU := 0, candidateU := 0,
     incumbentLatency := 10, candidateLatency := 5,
     verdictRegressed := false, levelRegressed := false,
     candidateAxioms := [], incumbentAxioms := [],
     securityGatesPassed := true, sealedContractDigest := 1, candidateContractDigest := 1 },
   (fun h ↦ Bool.noConfusion h), (fun h ↦ Bool.noConfusion h)⟩

/-! ### 19. Q13-26: `selectorUsesIncumbentBaseline` -/
theorem selectorUsesIncumbentBaseline
    (inp : SelectorInput)
    (hAcc : abbaSelectorAccepts inp = true) :
    inp.pairedBaselineId = inp.incumbentId := by
  simp only [abbaSelectorAccepts, Bool.and_eq_true] at hAcc
  exact natEq_eq_true inp.pairedBaselineId inp.incumbentId hAcc.1.1

theorem selectorUsesIncumbentBaseline_witness :
    ∃ inp : SelectorInput, abbaSelectorAccepts inp = true :=
  ⟨{ incumbentId := 2, pairedBaselineId := 2, scale := 5, gainScaled := 3, nfScaled := 1,
     baselineP95 := 5, candidateP95 := 6 }, rfl⟩

theorem selectorUsesIncumbentBaseline_drop_acc :
    ∃ inp : SelectorInput,
      ¬(abbaSelectorAccepts inp = true) ∧ ¬(inp.pairedBaselineId = inp.incumbentId) :=
  ⟨{ incumbentId := 2, pairedBaselineId := 1, scale := 5, gainScaled := 3, nfScaled := 1,
     baselineP95 := 5, candidateP95 := 6 },
   (fun h ↦ Bool.noConfusion h), (fun h ↦ Bool.noConfusion (congrArg (natEq 1) h))⟩

/-! ### 20. Q13-27: `selectorAcceptanceInequality` -/
theorem selectorAcceptanceInequality
    (inp : SelectorInput)
    (hFail :
      natLt (natMul 2 inp.nfScaled) inp.gainScaled = false ∨
      natLe
        (natMul inp.candidateP95 inp.scale)
        (natMul inp.baselineP95 (natAdd inp.scale inp.nfScaled)) = false) :
    abbaSelectorAccepts inp = false := by
  rcases hFail with hg | hp
  · simp only [abbaSelectorAccepts, hg, Bool.and_false, Bool.false_and]
  · simp only [abbaSelectorAccepts, hp, Bool.and_false]

theorem selectorAcceptanceInequality_witness :
    ∃ inp : SelectorInput,
      natLt (natMul 2 inp.nfScaled) inp.gainScaled = false ∨
      natLe
        (natMul inp.candidateP95 inp.scale)
        (natMul inp.baselineP95 (natAdd inp.scale inp.nfScaled)) = false :=
  ⟨{ incumbentId := 1, pairedBaselineId := 1, scale := 5, gainScaled := 2, nfScaled := 1,
     baselineP95 := 5, candidateP95 := 5 }, Or.inl rfl⟩

theorem selectorAcceptanceInequality_drop_fail :
    ∃ inp : SelectorInput,
      ¬(natLt (natMul 2 inp.nfScaled) inp.gainScaled = false ∨
        natLe
          (natMul inp.candidateP95 inp.scale)
          (natMul inp.baselineP95 (natAdd inp.scale inp.nfScaled)) = false) ∧
      ¬(abbaSelectorAccepts inp = false) :=
  ⟨{ incumbentId := 1, pairedBaselineId := 1, scale := 5, gainScaled := 3, nfScaled := 1,
     baselineP95 := 5, candidateP95 := 6 },
   (fun h ↦ match h with | Or.inl h1 => Bool.noConfusion h1 | Or.inr h2 => Bool.noConfusion h2),
   (fun h ↦ Bool.noConfusion h)⟩

/-! ### 21. Q13-32: `retryCapOnToolErrorOrTimeout` -/
theorem retryCapOnToolErrorOrTimeout
    (attempt : Nat)
    (v : Verdict)
    (hCap : natLe 3 attempt = true ∨ v.isRetryable = false) :
    retryActionForAttempt attempt v ≠ .retrySameInputs := by
  rcases hCap with h3 | hnr
  · cases hrv : v.isRetryable with
    | false =>
      intro hEq
      have hb : (retryActionForAttempt attempt v).isRetry = true := by rw [hEq]; rfl
      simp only [retryActionForAttempt, hrv, RetryAction.isRetry] at hb
      exact Bool.noConfusion hb
    | true =>
      have hlt : natLt attempt 3 = false := by
        cases h : natLt attempt 3 with
        | false => rfl
        | true =>
          have hle : natLe 3 attempt = false := natLe_false_of_lt 3 attempt h
          rw [h3] at hle
          exact Bool.noConfusion hle
      intro hEq
      have hb : (retryActionForAttempt attempt v).isRetry = true := by rw [hEq]; rfl
      simp only [retryActionForAttempt, hrv, hlt, RetryAction.isRetry] at hb
      exact Bool.noConfusion hb
  · intro hEq
    have hb : (retryActionForAttempt attempt v).isRetry = true := by rw [hEq]; rfl
    simp only [retryActionForAttempt, hnr, RetryAction.isRetry] at hb
    exact Bool.noConfusion hb

theorem retryCapOnToolErrorOrTimeout_witness :
    ∃ (attempt : Nat) (v : Verdict), natLe 3 attempt = true ∨ v.isRetryable = false :=
  ⟨3, .toolError, Or.inl rfl⟩

theorem retryCapOnToolErrorOrTimeout_drop_cap :
    ∃ (attempt : Nat) (v : Verdict),
      ¬(natLe 3 attempt = true ∨ v.isRetryable = false) ∧
      ¬(retryActionForAttempt attempt v ≠ .retrySameInputs) :=
  ⟨1, .timeout,
   (fun h ↦ match h with | Or.inl h1 => Bool.noConfusion h1 | Or.inr h2 => Bool.noConfusion h2),
   (fun h ↦ h rfl)⟩

/-! ### 22. Q13-33: `rejectCandidateAfterThirdAttempt` -/
theorem rejectCandidateAfterThirdAttempt
    (attempt : Nat)
    (v : Verdict)
    (hThird : attempt = 3)
    (hRetryable : v.isRetryable = true) :
    retryActionForAttempt attempt v = .rejectRetryExhausted := by
  subst hThird
  simp only [retryActionForAttempt, hRetryable, natLt, natLe]

theorem rejectCandidateAfterThirdAttempt_witness :
    ∃ (attempt : Nat) (v : Verdict), attempt = 3 ∧ v.isRetryable = true :=
  ⟨3, .toolError, rfl, rfl⟩

theorem rejectCandidateAfterThirdAttempt_drop_third :
    ∃ (attempt : Nat) (v : Verdict),
      v.isRetryable = true ∧
      ¬(attempt = 3) ∧
      ¬(retryActionForAttempt attempt v = .rejectRetryExhausted) :=
  ⟨2, .toolError, rfl,
   (fun h ↦ Bool.noConfusion (congrArg (natEq 2) h)),
   (fun h ↦ Bool.noConfusion (congrArg RetryAction.isReject h))⟩

theorem rejectCandidateAfterThirdAttempt_drop_retryable :
    ∃ (attempt : Nat) (v : Verdict),
      attempt = 3 ∧
      ¬(v.isRetryable = true) ∧
      ¬(retryActionForAttempt attempt v = .rejectRetryExhausted) :=
  ⟨3, .passed, rfl,
   (fun h ↦ Bool.noConfusion h),
   (fun h ↦ Bool.noConfusion (congrArg RetryAction.isReject h))⟩

/-! ### 23. Q13-34: `openCheckerFaultThreeCandidates` (Erratum E2) -/
theorem openCheckerFaultThreeCandidates
    (prevStreak : Nat)
    (v : Verdict)
    (hPrev : natLe 2 prevStreak = true)
    (hErr : v = .toolError) :
    shouldOpenCheckerFault (nextConsecutiveToolErrorCount prevStreak v) = true := by
  subst hErr
  simp only [nextConsecutiveToolErrorCount, Verdict.isToolError, hPrev, shouldOpenCheckerFault, natLe]

theorem openCheckerFaultThreeCandidates_witness :
    ∃ (prevStreak : Nat) (v : Verdict), natLe 2 prevStreak = true ∧ v = .toolError :=
  ⟨2, .toolError, rfl, rfl⟩

theorem openCheckerFaultThreeCandidates_drop_prev :
    ∃ (prevStreak : Nat) (v : Verdict),
      v = .toolError ∧
      ¬(natLe 2 prevStreak = true) ∧
      ¬(shouldOpenCheckerFault (nextConsecutiveToolErrorCount prevStreak v) = true) :=
  ⟨0, .toolError, rfl, (fun h ↦ Bool.noConfusion h), (fun h ↦ Bool.noConfusion h)⟩

theorem openCheckerFaultThreeCandidates_drop_err :
    ∃ (prevStreak : Nat) (v : Verdict),
      natLe 2 prevStreak = true ∧
      ¬(v = .toolError) ∧
      ¬(shouldOpenCheckerFault (nextConsecutiveToolErrorCount prevStreak v) = true) :=
  ⟨2, .passed, rfl, (fun h ↦ Bool.noConfusion (congrArg Verdict.isToolError h)),
   (fun h ↦ Bool.noConfusion h)⟩

/-! ### 24. Q13-35: `stage4aStopTriggerSet` -/
theorem stage4aStopTriggerSet
    (soundnessBlock doneHolds targetMetHolds budgetHolds plateauHolds : Bool) :
    resolveStopTrigger .stage4a soundnessBlock doneHolds targetMetHolds budgetHolds plateauHolds ≠
    some .targetMet := by
  intro hEq
  have hb := false_of_opt_some_targetMet _ hEq
  cases soundnessBlock <;> cases doneHolds <;> cases targetMetHolds <;>
    cases budgetHolds <;> cases plateauHolds <;>
    exact Bool.noConfusion hb

theorem stage4aStopTriggerSet_witness :
    ∃ sb dn tm bd pl : Bool,
      tm = true ∧
      resolveStopTrigger .stage4a sb dn tm bd pl = none :=
  ⟨false, false, true, false, false, rfl, rfl⟩

/-! ### 25. Q13-36: `stage4bAnd6StopTriggerSet` -/
theorem stage4bAnd6StopTriggerSet
    (stage : Stage)
    (hPerf : stage = .stage4b ∨ stage = .stage6)
    (soundnessBlock doneHolds targetMetHolds budgetHolds plateauHolds : Bool) :
    resolveStopTrigger stage soundnessBlock doneHolds targetMetHolds budgetHolds plateauHolds ≠
    some .done := by
  intro hEq
  have hb := false_of_opt_some_done _ hEq
  rcases hPerf with h4b | h6
  · subst h4b
    cases soundnessBlock <;> cases doneHolds <;> cases targetMetHolds <;>
      cases budgetHolds <;> cases plateauHolds <;>
      exact Bool.noConfusion hb
  · subst h6
    cases soundnessBlock <;> cases doneHolds <;> cases targetMetHolds <;>
      cases budgetHolds <;> cases plateauHolds <;>
      exact Bool.noConfusion hb

theorem stage4bAnd6StopTriggerSet_witness :
    ∃ stage : Stage, stage = .stage4b ∨ stage = .stage6 :=
  ⟨.stage4b, Or.inl rfl⟩

theorem stage4bAnd6StopTriggerSet_drop_perf :
    ∃ stage : Stage,
      ¬(stage = .stage4b ∨ stage = .stage6) ∧
      ¬(∀ sb dn tm bd pl : Bool,
        resolveStopTrigger stage sb dn tm bd pl ≠ some .done) :=
  ⟨.stage4a,
   (fun h ↦
     match h with
     | Or.inl h1 => Bool.noConfusion (congrArg Stage.isStage4a h1)
     | Or.inr h2 => Bool.noConfusion (congrArg Stage.isStage4a h2)),
   (fun h ↦ h false true false false false rfl)⟩

/-! ### 26. Q13-37: `stopTriggerPrecedenceOrder` -/
theorem stopTriggerPrecedenceOrder
    (stage : Stage)
    (sb dn tm bd pl : Bool) :
    (sb = true → resolveStopTrigger stage sb dn tm bd pl = some .soundnessBlock) ∧
    (stage = .stage4a → sb = false → dn = true →
      resolveStopTrigger stage sb dn tm bd pl = some .done) ∧
    (stage ≠ .stage4a → sb = false → tm = true →
      resolveStopTrigger stage sb dn tm bd pl = some .targetMet) ∧
    (sb = false → (stage = .stage4a → dn = false) → (stage ≠ .stage4a → tm = false) →
      bd = true → resolveStopTrigger stage sb dn tm bd pl = some .budget) ∧
    (sb = false → (stage = .stage4a → dn = false) → (stage ≠ .stage4a → tm = false) →
      bd = false → pl = true → resolveStopTrigger stage sb dn tm bd pl = some .plateau) := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · intro hsb; subst hsb; rfl
  · intro hs hsb hdn; subst hs; subst hsb; subst hdn; rfl
  · intro hns hsb htm
    subst hsb; subst htm
    cases stage with
    | stage4a => exact absurd rfl hns
    | runOpen | stage1 | stage2 | stage3 | stage4b | stage5 | stage6 | complete => rfl
  · intro hsb hdn htm hbd
    subst hsb; subst hbd
    cases stage with
    | stage4a =>
      have hd : dn = false := hdn rfl
      subst hd; rfl
    | runOpen | stage1 | stage2 | stage3 | stage4b | stage5 | stage6 | complete =>
      have ht : tm = false := htm (fun h ↦ Bool.noConfusion (congrArg Stage.isStage4a h))
      subst ht; rfl
  · intro hsb hdn htm hbd hpl
    subst hsb; subst hbd; subst hpl
    cases stage with
    | stage4a =>
      have hd : dn = false := hdn rfl
      subst hd; rfl
    | runOpen | stage1 | stage2 | stage3 | stage4b | stage5 | stage6 | complete =>
      have ht : tm = false := htm (fun h ↦ Bool.noConfusion (congrArg Stage.isStage4a h))
      subst ht; rfl

theorem stopTriggerPrecedenceOrder_witness :
    ∃ stage : Stage,
      resolveStopTrigger stage true true true true true = some .soundnessBlock :=
  ⟨.stage4a, rfl⟩

/-! ### 27. Q13-41: `nonDone4aBlocks4b` -/
theorem nonDone4aBlocks4b
    (inp : StageAdvanceInput)
    (h4aTo4b : inp.current = .stage4a ∧ inp.target = .stage4b)
    (hStopNonDone :
      inp.stage4aStop = none ∨
      inp.stage4aStop = some .soundnessBlock ∨
      inp.stage4aStop = some .budget ∨
      inp.stage4aStop = some .plateau) :
    canAdvanceStage inp = false := by
  cases inp with
  | mk cur tgt hasGate issuer kind gateAdv stop4a adv4b =>
    simp only at h4aTo4b hStopNonDone
    rcases h4aTo4b with ⟨rfl, rfl⟩
    rcases hStopNonDone with h | h | h | h <;> subst h <;>
      simp only [canAdvanceStage, StopTrigger.isDone, Bool.and_false]

theorem nonDone4aBlocks4b_witness :
    ∃ inp : StageAdvanceInput,
      (inp.current = .stage4a ∧ inp.target = .stage4b) ∧
      (inp.stage4aStop = none ∨ inp.stage4aStop = some .soundnessBlock ∨
       inp.stage4aStop = some .budget ∨ inp.stage4aStop = some .plateau) :=
  ⟨{ current := .stage4a, target := .stage4b, hasGateReceipt := true,
     gateIssuer := .masterCoordinator, gateKind := .gate, gateAdvancing := true,
     stage4aStop := some .plateau, stage4bAdvancingGate := false },
   ⟨rfl, rfl⟩, Or.inr (Or.inr (Or.inr rfl))⟩

theorem nonDone4aBlocks4b_drop_nondone :
    ∃ inp : StageAdvanceInput,
      (inp.current = .stage4a ∧ inp.target = .stage4b) ∧
      ¬(inp.stage4aStop = none ∨ inp.stage4aStop = some .soundnessBlock ∨
        inp.stage4aStop = some .budget ∨ inp.stage4aStop = some .plateau) ∧
      ¬(canAdvanceStage inp = false) :=
  ⟨{ current := .stage4a, target := .stage4b, hasGateReceipt := true,
     gateIssuer := .masterCoordinator, gateKind := .gate, gateAdvancing := true,
     stage4aStop := some .done, stage4bAdvancingGate := false },
   ⟨rfl, rfl⟩,
   (fun h ↦
     match h with
     | Or.inl h1 => Bool.noConfusion (congrArg Option.isSome h1)
     | Or.inr (Or.inl h2) =>
       Bool.noConfusion (congrArg (fun o ↦ match o with | some s => s.isDone | none => false) h2)
     | Or.inr (Or.inr (Or.inl h3)) =>
       Bool.noConfusion (congrArg (fun o ↦ match o with | some s => s.isDone | none => false) h3)
     | Or.inr (Or.inr (Or.inr h4)) =>
       Bool.noConfusion (congrArg (fun o ↦ match o with | some s => s.isDone | none => false) h4)),
   (fun h ↦ Bool.noConfusion h)⟩

/-! ### 28. Q13-42: `contractDigestChangeReturnsStage2` -/
theorem contractDigestChangeReturnsStage2
    (cur : Stage)
    (sealedDigest candidateDigest : Nat)
    (hChanged : sealedDigest ≠ candidateDigest) :
    routeOnContractDigest cur sealedDigest candidateDigest = .stage2 := by
  simp only [routeOnContractDigest, natEq_of_ne hChanged]

theorem contractDigestChangeReturnsStage2_witness :
    ∃ (_cur : Stage) (s c : Nat), s ≠ c :=
  ⟨.stage4b, 1, 2, fun h ↦ Bool.noConfusion (congrArg (natEq 1) h)⟩

theorem contractDigestChangeReturnsStage2_drop_changed :
    ∃ (cur : Stage) (s c : Nat),
      ¬(s ≠ c) ∧ ¬(routeOnContractDigest cur s c = .stage2) :=
  ⟨.stage4b, 1, 1, (fun h ↦ h rfl),
   (fun h ↦ Bool.noConfusion (congrArg (fun s ↦ natEq s.rank 2) h))⟩

/-! ### 29. Q13-43: `stage6FailedSearchKeepsReference` -/
theorem stage6FailedSearchKeepsReference
    (stage : Stage)
    (acceptedCount : Nat)
    (stopped : Bool)
    (hStage6 : stage = .stage6)
    (hZero : acceptedCount = 0)
    (hStopped : stopped = true) :
    finalizeStage6 stage acceptedCount stopped = .keepStage5Reference := by
  subst hStage6
  subst hZero
  subst hStopped
  rfl

theorem stage6FailedSearchKeepsReference_witness :
    ∃ (stage : Stage) (acceptedCount : Nat) (stopped : Bool),
      stage = .stage6 ∧ acceptedCount = 0 ∧ stopped = true :=
  ⟨.stage6, 0, true, rfl, rfl, rfl⟩

theorem stage6FailedSearchKeepsReference_drop_stage6 :
    ∃ (stage : Stage) (acceptedCount : Nat) (stopped : Bool),
      acceptedCount = 0 ∧
      stopped = true ∧
      ¬(stage = .stage6) ∧
      ¬(finalizeStage6 stage acceptedCount stopped = .keepStage5Reference) :=
  ⟨.stage4b, 0, true, rfl, rfl,
   (fun h ↦ Bool.noConfusion (congrArg (fun s ↦ natEq s.rank 5) h)),
   (fun h ↦ Bool.noConfusion (congrArg Stage6FinalOutcome.isKeepRef h))⟩

theorem stage6FailedSearchKeepsReference_drop_zero :
    ∃ (stage : Stage) (acceptedCount : Nat) (stopped : Bool),
      stage = .stage6 ∧
      stopped = true ∧
      ¬(acceptedCount = 0) ∧
      ¬(finalizeStage6 stage acceptedCount stopped = .keepStage5Reference) :=
  ⟨.stage6, 1, true, rfl, rfl,
   (fun h ↦ Bool.noConfusion (congrArg (natEq 1) h)),
   (fun h ↦ Bool.noConfusion (congrArg Stage6FinalOutcome.isKeepRef h))⟩

/-! ### 30. Q13-45: `resetConsecutiveCheckerToolErrorCount` (Erratum E2) -/
theorem resetConsecutiveCheckerToolErrorCount
    (prevStreak : Nat)
    (v : Verdict)
    (hNonErr : v ≠ .toolError) :
    nextConsecutiveToolErrorCount prevStreak v = 0 := by
  have hnt : v.isToolError = false := verdict_not_toolError_of_ne v hNonErr
  simp only [nextConsecutiveToolErrorCount, hnt]

theorem resetConsecutiveCheckerToolErrorCount_witness :
    ∃ (_prevStreak : Nat) (v : Verdict), v ≠ .toolError :=
  ⟨2, .passed, fun h ↦ Bool.noConfusion (congrArg Verdict.isToolError h)⟩

theorem resetConsecutiveCheckerToolErrorCount_drop_nonerr :
    ∃ (prevStreak : Nat) (v : Verdict),
      ¬(v ≠ .toolError) ∧ ¬(nextConsecutiveToolErrorCount prevStreak v = 0) :=
  ⟨2, .toolError, (fun h ↦ h rfl), (fun h ↦ Bool.noConfusion (congrArg (natEq 3) h))⟩

end PipelineStagesProofs
