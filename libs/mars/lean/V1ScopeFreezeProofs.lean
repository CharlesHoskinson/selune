/-
  Silverfire v1.0.0 Q14 Scope Freeze Gate & Disabled-Path Credit Refusal
  Lean 4.36.0 Kernel Proofs (`libs/mars/lean/V1ScopeFreezeProofs.lean`).

  Proves all 4 Wave-4 T14 L3 obligations from `spec/SILVERFIRE.mars`:
    1. `V1ScopeFreezeProofs.freezeGateRejectsDigestMismatch` (`Q14-02`)
    2. `V1ScopeFreezeProofs.freezeGateRejectsOmittedReqId` (`Q14-03`)
    3. `V1ScopeFreezeProofs.freezeGateFailsWithoutPassedReceipt` (`Q14-04`)
    4. `V1ScopeFreezeProofs.releaseGateNoCreditDisabledPath` (`Q14-05`)

  Faithfully mirrors the production MoonBit checker in
  `libs/mars/src/checker/q14_v1_scope.mbt` and dual-prelude kernel
  `libs/mars/src/checker/proofs/q14_kernel.mbt` with:
    - ZERO `sorry`
    - ZERO `native_decide`
    - ZERO `@[extern]`, `@[implemented_by]`, `unsafe`, or `partial` dependencies
      (passes `MarsAudit.lean` with empty trust budget `allow []`!)
    - Standard Lean 4 axioms ONLY (`propext`, `Classical.choice`, `Quot.sound`)
    - Positive non-vacuity witnesses (`*_witness`) AND premise-drop counterexamples
      (`*_drop_*`) for every hypothesis of every theorem.
-/

namespace V1ScopeFreezeProofs

/-! ## Kernel-Pure Primitives (Zero `@[extern]` Runtime Dependencies) -/

/-- Kernel-pure structural equality on `Nat` (exhaustive match, zero `@[extern]`). -/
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

/-- Kernel-pure non-empty list check. -/
def listNonEmpty {α : Type} (xs : List α) : Bool :=
  match xs with
  | [] => false
  | _ :: _ => true

private theorem listAll_false_of_mem {α : Type} (p : α → Bool) {x : α} {xs : List α}
    (hmem : x ∈ xs) (hpx : p x = false) : listAll p xs = false := by
  induction hmem with
  | head _ =>
    simp only [listAll, hpx, Bool.false_and]
  | tail _ _ ih =>
    simp only [listAll, ih, Bool.and_false]

private theorem listAny_false_of_forall {α : Type} (p : α → Bool) :
    ∀ xs : List α, (∀ x ∈ xs, p x = false) → listAny p xs = false
  | [], _ => rfl
  | x :: rest, hall => by
    have hx : p x = false := hall x (List.Mem.head rest)
    have hrest : listAny p rest = false :=
      listAny_false_of_forall p rest (fun y hy ↦ hall y (List.Mem.tail x hy))
    simp only [listAny, hx, hrest, Bool.false_or]

/-! ## Scope Freeze Gate & Release Path Credit Model (`Q14-01`..`Q14-05`) -/

/-- Verification path execution state (`Q14-05`). -/
inductive PathState where
  | enabled
  | disabled
  | stubbed
  | omitted

/-- Structural predicate: true iff path is active (`enabled`), false for disabled/stubbed/omitted. -/
def isEnabledPath (s : PathState) : Bool :=
  PathState.casesOn s true false false false

/-- Receipt outcome verdict subset (`Q14-04`). -/
inductive ReceiptVerdict where
  | proved
  | passed
  | failed
  | unknown

/-- Structural predicate: true iff verdict is `proved` or `passed`. -/
def isPassingVerdict (v : ReceiptVerdict) : Bool :=
  ReceiptVerdict.casesOn v true true false false

/-- On-disk minimum requirement set binding against a verified run-open receipt
    and an out-of-band council-approved SHA-256 digest (`Q14-01`, `Q14-02`). -/
structure MinSetBinding where
  filePresent : Bool
  fileDigest : Nat
  runOpenVerified : Bool
  runOpenDigest : Nat
  expectedApprovedDigest : Nat

/-- Check receipt for one requirement identifier on a candidate release tree (`Q14-04`, `Q14-05`). -/
structure CheckReceipt where
  reqId : Nat
  treeOid : Nat
  dirtyCount : Nat
  toolchainDigest : Nat
  verdict : ReceiptVerdict
  pathState : PathState
  gateVerified : Bool

/-- `Q14-01` & `Q14-02`: Verify on-disk file digest AND run-open receipt digest against
    out-of-band `expectedApprovedDigest` (mirrors `@proofs.q14_min_set_digest_admissible`). -/
def verifyMinSetDigest (b : MinSetBinding) : Bool :=
  b.filePresent &&
  b.runOpenVerified &&
  natEq b.fileDigest b.runOpenDigest &&
  natEq b.fileDigest b.expectedApprovedDigest &&
  natEq b.runOpenDigest b.expectedApprovedDigest

/-- `Q14-03`: Release plan completeness check (exact set or superset accepted;
    omitting even one minimum requirement ID is rejected). -/
def checkPlanCompleteness (minReqIds planIds : List Nat) : Bool :=
  listNonEmpty minReqIds &&
  listAll (fun id ↦ listAny (natEq id) planIds) minReqIds

/-- `Q14-05`: Release gate path credit admissibility predicate
    (mirrors `@proofs.q14_path_credit_admissible`). -/
def pathCreditAllowed (r : CheckReceipt) (currentTree currentToolchain : Nat) : Bool :=
  isEnabledPath r.pathState &&
  r.gateVerified &&
  isPassingVerdict r.verdict &&
  natEq r.treeOid currentTree &&
  natEq r.dirtyCount Nat.zero &&
  natEq r.toolchainDigest currentToolchain

/-- `Q14-05`: Discharge credit tally awarded to a single verification path (`0` or `1`). -/
def tallyPathCredit (r : CheckReceipt) (currentTree currentToolchain : Nat) : Nat :=
  match pathCreditAllowed r currentTree currentToolchain with
  | true => Nat.succ Nat.zero
  | false => Nat.zero

/-- `Q14-04`: Whether `reqId` has at least one active, verified, passing check receipt
    on the exact current clean tree (`dirtyCount == 0`) and pinned toolchain. -/
def hasFreshPassedReceipt (receipts : List CheckReceipt)
    (currentTree currentToolchain reqId : Nat) : Bool :=
  listAny (fun r ↦ natEq r.reqId reqId && pathCreditAllowed r currentTree currentToolchain)
    receipts

/-- End-to-end Silverfire v1.0.0 Freeze Gate decision (`Q14-01`..`Q14-05`). -/
def evaluateFreezeGate (binding : MinSetBinding) (minReqIds planIds : List Nat)
    (receipts : List CheckReceipt) (currentTree currentToolchain : Nat) : Bool :=
  verifyMinSetDigest binding &&
  checkPlanCompleteness minReqIds planIds &&
  listAll (hasFreshPassedReceipt receipts currentTree currentToolchain) minReqIds

/-! ## Theorem 1 (`Q14-02`): Freeze Gate Rejects Unapproved Set Digest -/

/-- `Q14-02`: If either the on-disk minimum requirement set digest OR the run-open
    receipt's `min_requirements_sha256` differs from the out-of-band council-approved
    digest, the freeze gate strictly rejects (`false`). -/
theorem freezeGateRejectsDigestMismatch
    (binding : MinSetBinding) (minReqIds planIds : List Nat)
    (receipts : List CheckReceipt) (currentTree currentToolchain : Nat)
    (hmismatch : natEq binding.fileDigest binding.expectedApprovedDigest = false ∨
      natEq binding.runOpenDigest binding.expectedApprovedDigest = false) :
    evaluateFreezeGate binding minReqIds planIds receipts currentTree currentToolchain = false := by
  unfold evaluateFreezeGate verifyMinSetDigest
  cases hmismatch with
  | inl hfile =>
    simp only [hfile, Bool.and_false, Bool.false_and]
  | inr hro =>
    simp only [hro, Bool.and_false, Bool.false_and]

/-- Non-vacuity witness for `freezeGateRejectsDigestMismatch` (`Q14-02`). -/
theorem freezeGateRejectsDigestMismatch_witness :
    ∃ (binding : MinSetBinding) (minReqIds planIds : List Nat)
      (receipts : List CheckReceipt) (currentTree currentToolchain : Nat),
      (natEq binding.fileDigest binding.expectedApprovedDigest = false ∨
        natEq binding.runOpenDigest binding.expectedApprovedDigest = false) ∧
      evaluateFreezeGate binding minReqIds planIds receipts currentTree currentToolchain = false :=
  ⟨{ filePresent := true
   , fileDigest := 2
   , runOpenVerified := true
   , runOpenDigest := 2
   , expectedApprovedDigest := 1
   }, [1], [1],
   [{ reqId := 1, treeOid := 10, dirtyCount := 0, toolchainDigest := 7,
      verdict := .passed, pathState := .enabled, gateVerified := true }],
   10, 7, Or.inl rfl, rfl⟩

/-- Premise-drop counterexample for `freezeGateRejectsDigestMismatch`: dropping
    `hmismatch` admits a matching council-approved digest where the freeze gate PASSES. -/
theorem freezeGateRejectsDigestMismatch_drop_hmismatch :
    ∃ (binding : MinSetBinding) (minReqIds planIds : List Nat)
      (receipts : List CheckReceipt) (currentTree currentToolchain : Nat),
      evaluateFreezeGate binding minReqIds planIds receipts currentTree currentToolchain = true :=
  ⟨{ filePresent := true
   , fileDigest := 1
   , runOpenVerified := true
   , runOpenDigest := 1
   , expectedApprovedDigest := 1
   }, [1], [1],
   [{ reqId := 1, treeOid := 10, dirtyCount := 0, toolchainDigest := 7,
      verdict := .passed, pathState := .enabled, gateVerified := true }],
   10, 7, rfl⟩

/-! ## Theorem 2 (`Q14-03`): Freeze Gate Rejects Plan Omitting Any Minimum ID -/

/-- `Q14-03`: If any identifier `reqId` in the minimum requirement set is omitted from
    the release plan (`planIds`), the freeze gate strictly rejects (`false`). -/
theorem freezeGateRejectsOmittedReqId
    (binding : MinSetBinding) (minReqIds planIds : List Nat)
    (receipts : List CheckReceipt) (currentTree currentToolchain : Nat)
    (reqId : Nat)
    (hmem : reqId ∈ minReqIds)
    (homitted : listAny (natEq reqId) planIds = false) :
    evaluateFreezeGate binding minReqIds planIds receipts currentTree currentToolchain = false := by
  unfold evaluateFreezeGate checkPlanCompleteness
  have hallFalse : listAll (fun id ↦ listAny (natEq id) planIds) minReqIds = false :=
    listAll_false_of_mem (fun id ↦ listAny (natEq id) planIds) hmem homitted
  simp only [hallFalse, Bool.and_false, Bool.false_and]

/-- Non-vacuity witness for `freezeGateRejectsOmittedReqId` (`Q14-03`). -/
theorem freezeGateRejectsOmittedReqId_witness :
    ∃ (binding : MinSetBinding) (minReqIds planIds : List Nat)
      (receipts : List CheckReceipt) (currentTree currentToolchain reqId : Nat),
      reqId ∈ minReqIds ∧
      listAny (natEq reqId) planIds = false ∧
      evaluateFreezeGate binding minReqIds planIds receipts currentTree currentToolchain = false :=
  ⟨{ filePresent := true
   , fileDigest := 1
   , runOpenVerified := true
   , runOpenDigest := 1
   , expectedApprovedDigest := 1
   }, [1, 2], [1],
   [{ reqId := 1, treeOid := 10, dirtyCount := 0, toolchainDigest := 7,
      verdict := .passed, pathState := .enabled, gateVerified := true },
    { reqId := 2, treeOid := 10, dirtyCount := 0, toolchainDigest := 7,
      verdict := .passed, pathState := .enabled, gateVerified := true }],
   10, 7, 2, List.Mem.tail 1 (List.Mem.head []), rfl, rfl⟩

/-- Premise-drop counterexample 1 (`hmem`): an omitted extra ID NOT in `minReqIds`
    does NOT cause the freeze gate to fail. -/
theorem freezeGateRejectsOmittedReqId_drop_hmem :
    ∃ (binding : MinSetBinding) (minReqIds planIds : List Nat)
      (receipts : List CheckReceipt) (currentTree currentToolchain reqId : Nat),
      listAny (natEq reqId) planIds = false ∧
      evaluateFreezeGate binding minReqIds planIds receipts currentTree currentToolchain = true :=
  ⟨{ filePresent := true
   , fileDigest := 1
   , runOpenVerified := true
   , runOpenDigest := 1
   , expectedApprovedDigest := 1
   }, [1], [1],
   [{ reqId := 1, treeOid := 10, dirtyCount := 0, toolchainDigest := 7,
      verdict := .passed, pathState := .enabled, gateVerified := true }],
   10, 7, 99, rfl, rfl⟩

/-- Premise-drop counterexample 2 (`homitted`): when `reqId ∈ minReqIds` IS included
    in `planIds`, the freeze gate succeeds. -/
theorem freezeGateRejectsOmittedReqId_drop_homitted :
    ∃ (binding : MinSetBinding) (minReqIds planIds : List Nat)
      (receipts : List CheckReceipt) (currentTree currentToolchain reqId : Nat),
      reqId ∈ minReqIds ∧
      evaluateFreezeGate binding minReqIds planIds receipts currentTree currentToolchain = true :=
  ⟨{ filePresent := true
   , fileDigest := 1
   , runOpenVerified := true
   , runOpenDigest := 1
   , expectedApprovedDigest := 1
   }, [1], [1, 2, 3],
   [{ reqId := 1, treeOid := 10, dirtyCount := 0, toolchainDigest := 7,
      verdict := .passed, pathState := .enabled, gateVerified := true }],
   10, 7, 1, List.Mem.head [], rfl⟩

/-! ## Theorem 3 (`Q14-04`): Freeze Gate Fails On Missing / Stale / Failed Receipt -/

private theorem receiptMatchesAndCreditsFalse
    (r : CheckReceipt) (currentTree currentToolchain reqId : Nat)
    (hbad : natEq r.reqId reqId = true →
      r.gateVerified = false ∨
      isPassingVerdict r.verdict = false ∨
      natEq r.treeOid currentTree = false ∨
      natEq r.dirtyCount Nat.zero = false ∨
      natEq r.toolchainDigest currentToolchain = false ∨
      isEnabledPath r.pathState = false) :
    (natEq r.reqId reqId && pathCreditAllowed r currentTree currentToolchain) = false := by
  cases hreq : natEq r.reqId reqId with
  | false => rfl
  | true =>
    unfold pathCreditAllowed
    rcases hbad hreq with hg | hv | ht | hd | htc | hp
    · simp only [hg, Bool.and_false, Bool.false_and]
    · simp only [hv, Bool.and_false, Bool.false_and]
    · simp only [ht, Bool.and_false, Bool.false_and]
    · simp only [hd, Bool.and_false, Bool.false_and]
    · simp only [htc, Bool.and_false]
    · simp only [hp, Bool.false_and, Bool.and_false]

/-- `Q14-04`: While any identifier `reqId` in the minimum requirement set has no
    active, verified, passing check receipt on the exact current clean tree
    (`dirtyCount == 0`) and pinned toolchain, the freeze gate strictly fails (`false`). -/
theorem freezeGateFailsWithoutPassedReceipt
    (binding : MinSetBinding) (minReqIds planIds : List Nat)
    (receipts : List CheckReceipt) (currentTree currentToolchain : Nat)
    (reqId : Nat)
    (hmem : reqId ∈ minReqIds)
    (hnoPassed : ∀ r ∈ receipts,
      natEq r.reqId reqId = true →
        r.gateVerified = false ∨
        isPassingVerdict r.verdict = false ∨
        natEq r.treeOid currentTree = false ∨
        natEq r.dirtyCount Nat.zero = false ∨
        natEq r.toolchainDigest currentToolchain = false ∨
        isEnabledPath r.pathState = false) :
    evaluateFreezeGate binding minReqIds planIds receipts currentTree currentToolchain = false := by
  unfold evaluateFreezeGate
  have hmissing : hasFreshPassedReceipt receipts currentTree currentToolchain reqId = false := by
    unfold hasFreshPassedReceipt
    exact listAny_false_of_forall
      (fun r ↦ natEq r.reqId reqId && pathCreditAllowed r currentTree currentToolchain)
      receipts
      (fun r hr ↦ receiptMatchesAndCreditsFalse r currentTree currentToolchain reqId (hnoPassed r hr))
  have hallFalse :
      listAll (hasFreshPassedReceipt receipts currentTree currentToolchain) minReqIds = false :=
    listAll_false_of_mem
      (hasFreshPassedReceipt receipts currentTree currentToolchain)
      hmem
      hmissing
  simp only [hallFalse, Bool.and_false]

/-- Non-vacuity witness for `freezeGateFailsWithoutPassedReceipt` (`Q14-04`). -/
theorem freezeGateFailsWithoutPassedReceipt_witness :
    ∃ (binding : MinSetBinding) (minReqIds planIds : List Nat)
      (receipts : List CheckReceipt) (currentTree currentToolchain reqId : Nat),
      reqId ∈ minReqIds ∧
      (∀ r ∈ receipts,
        natEq r.reqId reqId = true →
          r.gateVerified = false ∨
          isPassingVerdict r.verdict = false ∨
          natEq r.treeOid currentTree = false ∨
          natEq r.dirtyCount Nat.zero = false ∨
          natEq r.toolchainDigest currentToolchain = false ∨
          isEnabledPath r.pathState = false) ∧
      evaluateFreezeGate binding minReqIds planIds receipts currentTree currentToolchain = false :=
  ⟨{ filePresent := true
   , fileDigest := 1
   , runOpenVerified := true
   , runOpenDigest := 1
   , expectedApprovedDigest := 1
   }, [1], [1],
   [{ reqId := 1, treeOid := 999, dirtyCount := 0, toolchainDigest := 7,
      verdict := .passed, pathState := .enabled, gateVerified := true }],
   10, 7, 1, List.Mem.head [],
   (by
     intro r hr _
     cases hr with
     | head => exact Or.inr (Or.inr (Or.inl rfl))
     | tail _ h => cases h),
   rfl⟩

/-- Premise-drop counterexample 1 (`hmem`): a stale receipt for an ID outside
    `minReqIds` does NOT block freeze when all `minReqIds` have fresh passed receipts. -/
theorem freezeGateFailsWithoutPassedReceipt_drop_hmem :
    ∃ (binding : MinSetBinding) (minReqIds planIds : List Nat)
      (receipts : List CheckReceipt) (currentTree currentToolchain reqId : Nat),
      (∀ r ∈ receipts,
        natEq r.reqId reqId = true →
          r.gateVerified = false ∨
          isPassingVerdict r.verdict = false ∨
          natEq r.treeOid currentTree = false ∨
          natEq r.dirtyCount Nat.zero = false ∨
          natEq r.toolchainDigest currentToolchain = false ∨
          isEnabledPath r.pathState = false) ∧
      evaluateFreezeGate binding minReqIds planIds receipts currentTree currentToolchain = true :=
  ⟨{ filePresent := true
   , fileDigest := 1
   , runOpenVerified := true
   , runOpenDigest := 1
   , expectedApprovedDigest := 1
   }, [1], [1],
   [{ reqId := 1, treeOid := 10, dirtyCount := 0, toolchainDigest := 7,
      verdict := .passed, pathState := .enabled, gateVerified := true }],
   10, 7, 99,
   (by
     intro r hr hreq
     cases hr with
     | head => exact Bool.noConfusion hreq
     | tail _ h => cases h),
   rfl⟩

/-- Premise-drop counterexample 2 (`hnoPassed`): when `reqId ∈ minReqIds` DOES carry
    a fresh verified passed receipt on the current clean tree, freeze succeeds. -/
theorem freezeGateFailsWithoutPassedReceipt_drop_hnoPassed :
    ∃ (binding : MinSetBinding) (minReqIds planIds : List Nat)
      (receipts : List CheckReceipt) (currentTree currentToolchain reqId : Nat),
      reqId ∈ minReqIds ∧
      evaluateFreezeGate binding minReqIds planIds receipts currentTree currentToolchain = true :=
  ⟨{ filePresent := true
   , fileDigest := 1
   , runOpenVerified := true
   , runOpenDigest := 1
   , expectedApprovedDigest := 1
   }, [1], [1],
   [{ reqId := 1, treeOid := 10, dirtyCount := 0, toolchainDigest := 7,
      verdict := .proved, pathState := .enabled, gateVerified := true }],
   10, 7, 1, List.Mem.head [], rfl⟩

/-! ## Theorem 4 (`Q14-05`): Release Gate Awards Zero Credit To Disabled Paths -/

/-- `Q14-05`: Any verification or native path that is disabled, stubbed, or omitted
    from active execution (`isEnabledPath r.pathState = false`) receives strictly
    ZERO discharge credit regardless of receipt verification status or tree match. -/
theorem releaseGateNoCreditDisabledPath
    (r : CheckReceipt) (currentTree currentToolchain : Nat)
    (hdisabled : isEnabledPath r.pathState = false) :
    pathCreditAllowed r currentTree currentToolchain = false ∧
    tallyPathCredit r currentTree currentToolchain = Nat.zero := by
  have hall : pathCreditAllowed r currentTree currentToolchain = false := by
    unfold pathCreditAllowed
    simp only [hdisabled, Bool.false_and]
  constructor
  · exact hall
  · unfold tallyPathCredit
    simp only [hall]

/-- Non-vacuity witness for `releaseGateNoCreditDisabledPath` (`Q14-05`). -/
theorem releaseGateNoCreditDisabledPath_witness :
    ∃ (r : CheckReceipt) (currentTree currentToolchain : Nat),
      isEnabledPath r.pathState = false ∧
      pathCreditAllowed r currentTree currentToolchain = false ∧
      tallyPathCredit r currentTree currentToolchain = Nat.zero :=
  ⟨{ reqId := 1, treeOid := 10, dirtyCount := 0, toolchainDigest := 7,
     verdict := .passed, pathState := .disabled, gateVerified := true },
   10, 7, rfl, rfl, rfl⟩

/-- Premise-drop counterexample (`hdisabled`): an enabled verified path on the current
    clean tree receives normal discharge credit (`1`). -/
theorem releaseGateNoCreditDisabledPath_drop_hdisabled :
    ∃ (r : CheckReceipt) (currentTree currentToolchain : Nat),
      pathCreditAllowed r currentTree currentToolchain = true ∧
      tallyPathCredit r currentTree currentToolchain = Nat.succ Nat.zero :=
  ⟨{ reqId := 1, treeOid := 10, dirtyCount := 0, toolchainDigest := 7,
     verdict := .passed, pathState := .enabled, gateVerified := true },
   10, 7, rfl, rfl⟩

end V1ScopeFreezeProofs
