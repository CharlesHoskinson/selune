/-
  Silverfire v1.0.0 Q14 Scope Freeze Gate & Disabled-Path Credit Refusal
  Lean 4.36.0 Kernel Proofs (`libs/mars/lean/V1ScopeFreezeProofs.lean`).

  Proves all 5 Wave-4 T14 L3 obligations from `spec/SILVERFIRE.mars` + W4-01:
    1. `V1ScopeFreezeProofs.freezeGateRejectsDigestMismatch` (`Q14-02`)
    2. `V1ScopeFreezeProofs.freezeGateRejectsJointSubstitution` (`Q14-01`, `Q14-02` / `W4-01`)
    3. `V1ScopeFreezeProofs.freezeGateRejectsOmittedReqId` (`Q14-03`)
    4. `V1ScopeFreezeProofs.freezeGateFailsWithoutPassedReceipt` (`Q14-04`)
    5. `V1ScopeFreezeProofs.releaseGateNoCreditDisabledPath` (`Q14-05`)

  Faithfully mirrors the production MoonBit checker in
  `libs/mars/src/checker/q14_v1_scope.mbt` and dual-prelude kernel
  `libs/mars/src/checker/proofs/q14_kernel.mbt` with:
    - Unconditional canonical v1.0.0 anchor (`CANONICAL_MIN_REQ_SET_ANCHOR`) and
      exact 121-ID cardinality (`CANONICAL_MIN_REQ_SET_COUNT = 121`) + git HEAD binding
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

/-- Frozen Silverfire v1.0.0 canonical minimum requirement set cardinality (`121` IDs). -/
def CANONICAL_MIN_REQ_SET_COUNT : Nat := 121

/-- Frozen Silverfire v1.0.0 canonical approval anchor identifier representing
    `fbe51f99bec9f18df5ed910da30bd297090e8d738323c8ab89d327fe5d93c894`. -/
def CANONICAL_MIN_REQ_SET_ANCHOR : Nat := 1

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

/-- Kernel-pure list length (exhaustive match, zero `@[extern]`). -/
def listLen {α : Type} (xs : List α) : Nat :=
  match xs with
  | [] => Nat.zero
  | _ :: rest => Nat.succ (listLen rest)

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

/-- Kernel-pure builder for `[start, start+1, ..., start+count-1]`. -/
def buildRange (start : Nat) : Nat → List Nat
  | Nat.zero => []
  | Nat.succ n => start :: buildRange (Nat.succ start) n

/-- Kernel-pure canonical 121-ID list (`[1, 2, ..., 121]`). -/
def canonicalMinReqIds : List Nat :=
  buildRange (Nat.succ Nat.zero) CANONICAL_MIN_REQ_SET_COUNT

private theorem natEq_refl : ∀ n : Nat, natEq n n = true
  | Nat.zero => rfl
  | Nat.succ n => natEq_refl n

private theorem listLen_buildRange (start : Nat) :
    ∀ n : Nat, listLen (buildRange start n) = n
  | Nat.zero => rfl
  | Nat.succ n => congrArg Nat.succ (listLen_buildRange (Nat.succ start) n)

private theorem listAll_false_of_mem {α : Type} (p : α → Bool) {x : α} {xs : List α}
    (hmem : x ∈ xs) (hpx : p x = false) : listAll p xs = false := by
  induction hmem with
  | head _ =>
    simp only [listAll, hpx, Bool.false_and]
  | tail _ _ ih =>
    simp only [listAll, ih, Bool.and_false]

private theorem listAll_true_of_forall {α : Type} (p : α → Bool) :
    ∀ xs : List α, (∀ x ∈ xs, p x = true) → listAll p xs = true
  | [], _ => rfl
  | x :: rest, hall => by
    have hx : p x = true := hall x (List.Mem.head rest)
    have hrest : listAll p rest = true :=
      listAll_true_of_forall p rest (fun y hy ↦ hall y (List.Mem.tail x hy))
    simp only [listAll, hx, hrest, Bool.true_and]

private theorem listAny_true_of_mem {α : Type} (p : α → Bool) {x : α} {xs : List α}
    (hmem : x ∈ xs) (hpx : p x = true) : listAny p xs = true := by
  induction hmem with
  | head _ =>
    simp only [listAny, hpx, Bool.true_or]
  | tail _ _ ih =>
    simp only [listAny, ih, Bool.or_true]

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

/-- On-disk minimum requirement set binding against a verified run-open receipt,
    out-of-band council-approved SHA-256 digest, committed git HEAD object,
    and frozen v1.0.0 canonical anchor (`Q14-01`, `Q14-02`, `W4-01`). -/
structure MinSetBinding where
  filePresent : Bool
  fileDigest : Nat
  minSetCount : Nat
  runOpenVerified : Bool
  runOpenDigest : Nat
  expectedApprovedDigest : Nat
  gitHeadDigest : Nat

/-- Check receipt for one requirement identifier on a candidate release tree (`Q14-04`, `Q14-05`). -/
structure CheckReceipt where
  reqId : Nat
  treeOid : Nat
  dirtyCount : Nat
  toolchainDigest : Nat
  verdict : ReceiptVerdict
  pathState : PathState
  gateVerified : Bool

/-- `Q14-01` & `Q14-02` (`W4-01`): Verify on-disk file digest, run-open receipt digest,
    out-of-band `expectedApprovedDigest`, and committed git HEAD object unconditionally
    against the frozen `CANONICAL_MIN_REQ_SET_ANCHOR` AND exact `CANONICAL_MIN_REQ_SET_COUNT`
    (121 IDs). Mirrors `@proofs.q14_min_set_digest_admissible`. -/
def verifyMinSetDigest (b : MinSetBinding) : Bool :=
  b.filePresent &&
  b.runOpenVerified &&
  natEq b.minSetCount CANONICAL_MIN_REQ_SET_COUNT &&
  natEq b.fileDigest CANONICAL_MIN_REQ_SET_ANCHOR &&
  natEq b.runOpenDigest CANONICAL_MIN_REQ_SET_ANCHOR &&
  natEq b.expectedApprovedDigest CANONICAL_MIN_REQ_SET_ANCHOR &&
  natEq b.gitHeadDigest CANONICAL_MIN_REQ_SET_ANCHOR &&
  natEq b.fileDigest b.runOpenDigest &&
  natEq b.fileDigest b.expectedApprovedDigest &&
  natEq b.runOpenDigest b.expectedApprovedDigest

/-- `Q14-03`: Release plan completeness check on the canonical 121-ID minimum set
    (exact 121-ID set or superset accepted; wrong cardinality or omitting even one
    minimum requirement ID is rejected). -/
def checkPlanCompleteness (minReqIds planIds : List Nat) : Bool :=
  natEq (listLen minReqIds) CANONICAL_MIN_REQ_SET_COUNT &&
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

/-- End-to-end Silverfire v1.0.0 Freeze Gate decision (`Q14-01`..`Q14-05`, `W4-01`). -/
def evaluateFreezeGate (binding : MinSetBinding) (minReqIds planIds : List Nat)
    (receipts : List CheckReceipt) (currentTree currentToolchain : Nat) : Bool :=
  verifyMinSetDigest binding &&
  checkPlanCompleteness minReqIds planIds &&
  listAll (hasFreshPassedReceipt receipts currentTree currentToolchain) minReqIds

/-! ## Canonical 121-ID Witness Helpers (Kernel-Pure) -/

/-- Canonical valid binding matching the frozen v1.0.0 121-ID anchor. -/
def canonicalValidBinding : MinSetBinding :=
  { filePresent := true
  , fileDigest := CANONICAL_MIN_REQ_SET_ANCHOR
  , minSetCount := CANONICAL_MIN_REQ_SET_COUNT
  , runOpenVerified := true
  , runOpenDigest := CANONICAL_MIN_REQ_SET_ANCHOR
  , expectedApprovedDigest := CANONICAL_MIN_REQ_SET_ANCHOR
  , gitHeadDigest := CANONICAL_MIN_REQ_SET_ANCHOR
  }

/-- Build passing enabled receipts for every ID in `ids`. -/
def makePassingReceipts (tree tc : Nat) (v : ReceiptVerdict) : List Nat → List CheckReceipt
  | [] => []
  | id :: rest =>
    { reqId := id
    , treeOid := tree
    , dirtyCount := Nat.zero
    , toolchainDigest := tc
    , verdict := v
    , pathState := .enabled
    , gateVerified := true
    } :: makePassingReceipts tree tc v rest

private theorem mem_makePassingReceipts {tree tc : Nat} {v : ReceiptVerdict} {id : Nat} :
    ∀ {ids : List Nat}, id ∈ ids →
      ({ reqId := id
       , treeOid := tree
       , dirtyCount := Nat.zero
       , toolchainDigest := tc
       , verdict := v
       , pathState := .enabled
       , gateVerified := true
       } : CheckReceipt) ∈ makePassingReceipts tree tc v ids
  | _ :: _, List.Mem.head _ => List.Mem.head _
  | _ :: _, List.Mem.tail _ h => List.Mem.tail _ (mem_makePassingReceipts h)

/-- Helper: `evaluateFreezeGate` succeeds on `canonicalValidBinding`, `canonicalMinReqIds`,
    any superset plan `planIds`, and passing receipts built from `canonicalMinReqIds`. -/
theorem canonicalFreezeGatePasses (tree tc : Nat) (v : ReceiptVerdict)
    (hv : isPassingVerdict v = true)
    (planIds : List Nat)
    (hplan : ∀ id ∈ canonicalMinReqIds, id ∈ planIds) :
    evaluateFreezeGate canonicalValidBinding canonicalMinReqIds planIds
      (makePassingReceipts tree tc v canonicalMinReqIds) tree tc = true := by
  unfold evaluateFreezeGate
  have hbind : verifyMinSetDigest canonicalValidBinding = true := by
    unfold verifyMinSetDigest canonicalValidBinding
    simp only [natEq_refl, Bool.and_true]
  have hlen : natEq (listLen canonicalMinReqIds) CANONICAL_MIN_REQ_SET_COUNT = true := by
    unfold canonicalMinReqIds
    rw [listLen_buildRange]
    exact natEq_refl CANONICAL_MIN_REQ_SET_COUNT
  have hcomp : checkPlanCompleteness canonicalMinReqIds planIds = true := by
    unfold checkPlanCompleteness
    rw [hlen, Bool.true_and]
    exact listAll_true_of_forall _ canonicalMinReqIds (fun id hid ↦
      listAny_true_of_mem (natEq id) (hplan id hid) (natEq_refl id))
  have hrcpts :
      listAll (hasFreshPassedReceipt (makePassingReceipts tree tc v canonicalMinReqIds) tree tc)
        canonicalMinReqIds = true := by
    exact listAll_true_of_forall _ canonicalMinReqIds (fun id hid ↦ by
      unfold hasFreshPassedReceipt
      refine listAny_true_of_mem _ (mem_makePassingReceipts hid) ?_
      unfold pathCreditAllowed isEnabledPath
      simp only [natEq_refl, hv, Bool.and_true])
  rw [hbind, hcomp, hrcpts]
  rfl

private theorem mem_buildRange_head (start n : Nat) :
    start ∈ buildRange start (Nat.succ n) :=
  List.Mem.head _

private theorem not_mem_buildRange_lt :
    ∀ (k start n : Nat),
      natEq k start = false →
      (∀ x ∈ buildRange (Nat.succ start) n, natEq k x = false) →
      ∀ x ∈ buildRange start (Nat.succ n), natEq k x = false
  | _, _, _, h0, _, _, List.Mem.head _ => h0
  | _, _, _, _, hrest, y, List.Mem.tail _ hy => hrest y hy

private theorem natEq_zero_succ (n : Nat) : natEq Nat.zero (Nat.succ n) = false := rfl

private theorem forall_buildRange_natEq_zero :
    ∀ (start n : Nat), ∀ x ∈ buildRange (Nat.succ start) n, natEq Nat.zero x = false
  | _, Nat.zero, _, h => nomatch h
  | start, Nat.succ n, _, List.Mem.head _ => rfl
  | start, Nat.succ n, y, List.Mem.tail _ hy =>
    forall_buildRange_natEq_zero (Nat.succ start) n y hy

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
   , minSetCount := CANONICAL_MIN_REQ_SET_COUNT
   , runOpenVerified := true
   , runOpenDigest := 2
   , expectedApprovedDigest := CANONICAL_MIN_REQ_SET_ANCHOR
   , gitHeadDigest := CANONICAL_MIN_REQ_SET_ANCHOR
   }, canonicalMinReqIds, canonicalMinReqIds,
   makePassingReceipts 10 7 .passed canonicalMinReqIds,
   10, 7, Or.inl rfl, rfl⟩

/-- Premise-drop counterexample for `freezeGateRejectsDigestMismatch`: dropping
    `hmismatch` admits the canonical 121-ID anchor where the freeze gate PASSES. -/
theorem freezeGateRejectsDigestMismatch_drop_hmismatch :
    ∃ (binding : MinSetBinding) (minReqIds planIds : List Nat)
      (receipts : List CheckReceipt) (currentTree currentToolchain : Nat),
      evaluateFreezeGate binding minReqIds planIds receipts currentTree currentToolchain = true :=
  ⟨canonicalValidBinding, canonicalMinReqIds, canonicalMinReqIds,
   makePassingReceipts 10 7 .passed canonicalMinReqIds,
   10, 7,
   canonicalFreezeGatePasses 10 7 .passed rfl canonicalMinReqIds (fun _ h ↦ h)⟩

/-! ## Theorem 1b (`W4-01` / `Q14-01`, `Q14-02`): Reject Joint Substitution -/

/-- `W4-01`: Even when `fileDigest`, `runOpenDigest`, `expectedApprovedDigest`, and
    `gitHeadDigest` all agree with each other, if the digest differs from the frozen
    canonical anchor `CANONICAL_MIN_REQ_SET_ANCHOR` OR `minSetCount != 121` OR
    `gitHeadDigest` differs from `CANONICAL_MIN_REQ_SET_ANCHOR`, the freeze gate
    strictly rejects (`false`). -/
theorem freezeGateRejectsJointSubstitution
    (binding : MinSetBinding) (minReqIds planIds : List Nat)
    (receipts : List CheckReceipt) (currentTree currentToolchain : Nat)
    (hunapproved :
      natEq binding.fileDigest CANONICAL_MIN_REQ_SET_ANCHOR = false ∨
      natEq binding.expectedApprovedDigest CANONICAL_MIN_REQ_SET_ANCHOR = false ∨
      natEq binding.gitHeadDigest CANONICAL_MIN_REQ_SET_ANCHOR = false ∨
      natEq binding.minSetCount CANONICAL_MIN_REQ_SET_COUNT = false) :
    evaluateFreezeGate binding minReqIds planIds receipts currentTree currentToolchain = false := by
  unfold evaluateFreezeGate verifyMinSetDigest
  rcases hunapproved with hf | he | hg | hc
  · simp only [hf, Bool.and_false, Bool.false_and]
  · simp only [he, Bool.and_false, Bool.false_and]
  · simp only [hg, Bool.and_false, Bool.false_and]
  · simp only [hc, Bool.and_false, Bool.false_and]

/-- Non-vacuity witness for `freezeGateRejectsJointSubstitution` (`W4-01`):
    a 1-line joint substitution where file, run-open, expected, git HEAD, and plan all
    agree on rogue digest `2` and 1 ID `[1]` is strictly REJECTED. -/
theorem freezeGateRejectsJointSubstitution_witness :
    ∃ (binding : MinSetBinding) (minReqIds planIds : List Nat)
      (receipts : List CheckReceipt) (currentTree currentToolchain : Nat),
      (natEq binding.fileDigest CANONICAL_MIN_REQ_SET_ANCHOR = false ∨
       natEq binding.expectedApprovedDigest CANONICAL_MIN_REQ_SET_ANCHOR = false ∨
       natEq binding.gitHeadDigest CANONICAL_MIN_REQ_SET_ANCHOR = false ∨
       natEq binding.minSetCount CANONICAL_MIN_REQ_SET_COUNT = false) ∧
      evaluateFreezeGate binding minReqIds planIds receipts currentTree currentToolchain = false :=
  ⟨{ filePresent := true
   , fileDigest := 2
   , minSetCount := 1
   , runOpenVerified := true
   , runOpenDigest := 2
   , expectedApprovedDigest := 2
   , gitHeadDigest := 2
   }, [1], [1],
   makePassingReceipts 10 7 .passed [1],
   10, 7, Or.inl rfl, rfl⟩

/-- Premise-drop counterexample for `freezeGateRejectsJointSubstitution`: dropping
    `hunapproved` admits the canonical 121-ID anchor where the freeze gate PASSES. -/
theorem freezeGateRejectsJointSubstitution_drop_hunapproved :
    ∃ (binding : MinSetBinding) (minReqIds planIds : List Nat)
      (receipts : List CheckReceipt) (currentTree currentToolchain : Nat),
      evaluateFreezeGate binding minReqIds planIds receipts currentTree currentToolchain = true :=
  ⟨canonicalValidBinding, canonicalMinReqIds, canonicalMinReqIds,
   makePassingReceipts 10 7 .passed canonicalMinReqIds,
   10, 7,
   canonicalFreezeGatePasses 10 7 .passed rfl canonicalMinReqIds (fun _ h ↦ h)⟩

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
  ⟨canonicalValidBinding, canonicalMinReqIds, [],
   makePassingReceipts 10 7 .passed canonicalMinReqIds,
   10, 7, 1, mem_buildRange_head 1 120, rfl,
   freezeGateRejectsOmittedReqId canonicalValidBinding canonicalMinReqIds []
     (makePassingReceipts 10 7 .passed canonicalMinReqIds) 10 7 1
     (mem_buildRange_head 1 120) rfl⟩

/-- Premise-drop counterexample 1 (`hmem`): an omitted extra ID (`0`) NOT in
    `canonicalMinReqIds` (`[1..121]`) does NOT cause the freeze gate to fail. -/
theorem freezeGateRejectsOmittedReqId_drop_hmem :
    ∃ (binding : MinSetBinding) (minReqIds planIds : List Nat)
      (receipts : List CheckReceipt) (currentTree currentToolchain reqId : Nat),
      listAny (natEq reqId) planIds = false ∧
      evaluateFreezeGate binding minReqIds planIds receipts currentTree currentToolchain = true :=
  ⟨canonicalValidBinding, canonicalMinReqIds, canonicalMinReqIds,
   makePassingReceipts 10 7 .passed canonicalMinReqIds,
   10, 7, Nat.zero,
   listAny_false_of_forall (natEq Nat.zero) canonicalMinReqIds
     (forall_buildRange_natEq_zero Nat.zero CANONICAL_MIN_REQ_SET_COUNT),
   canonicalFreezeGatePasses 10 7 .passed rfl canonicalMinReqIds (fun _ h ↦ h)⟩

/-- Premise-drop counterexample 2 (`homitted`): when `reqId ∈ canonicalMinReqIds` IS
    included in a superset `planIds`, the freeze gate succeeds. -/
theorem freezeGateRejectsOmittedReqId_drop_homitted :
    ∃ (binding : MinSetBinding) (minReqIds planIds : List Nat)
      (receipts : List CheckReceipt) (currentTree currentToolchain reqId : Nat),
      reqId ∈ minReqIds ∧
      evaluateFreezeGate binding minReqIds planIds receipts currentTree currentToolchain = true :=
  ⟨canonicalValidBinding, canonicalMinReqIds, Nat.zero :: canonicalMinReqIds,
   makePassingReceipts 10 7 .passed canonicalMinReqIds,
   10, 7, 1, mem_buildRange_head 1 120,
   canonicalFreezeGatePasses 10 7 .passed rfl (Nat.zero :: canonicalMinReqIds)
     (fun _ h ↦ List.Mem.tail Nat.zero h)⟩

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
  ⟨canonicalValidBinding, canonicalMinReqIds, canonicalMinReqIds,
   [{ reqId := 1, treeOid := 999, dirtyCount := 0, toolchainDigest := 7,
      verdict := .passed, pathState := .enabled, gateVerified := true }],
   10, 7, 1, mem_buildRange_head 1 120,
   (by
     intro r hr _
     cases hr with
     | head => exact Or.inr (Or.inr (Or.inl rfl))
     | tail _ h => cases h),
   freezeGateFailsWithoutPassedReceipt canonicalValidBinding canonicalMinReqIds canonicalMinReqIds
     [{ reqId := 1, treeOid := 999, dirtyCount := 0, toolchainDigest := 7,
        verdict := .passed, pathState := .enabled, gateVerified := true }]
     10 7 1 (mem_buildRange_head 1 120) (by
       intro r hr _
       cases hr with
       | head => exact Or.inr (Or.inr (Or.inl rfl))
       | tail _ h => cases h)⟩

private theorem makePassingReceipts_reqId_mem {tree tc : Nat} {v : ReceiptVerdict} :
    ∀ {ids : List Nat} {r : CheckReceipt}, r ∈ makePassingReceipts tree tc v ids → r.reqId ∈ ids
  | _ :: _, _, List.Mem.head _ => List.Mem.head _
  | _ :: _, _, List.Mem.tail _ h => List.Mem.tail _ (makePassingReceipts_reqId_mem h)

/-- Premise-drop counterexample 1 (`hmem`): an ID (`0`) outside `canonicalMinReqIds`
    (`1..121`) lacking receipts does NOT block freeze when all 121 canonical IDs pass. -/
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
  ⟨canonicalValidBinding, canonicalMinReqIds, canonicalMinReqIds,
   makePassingReceipts 10 7 .passed canonicalMinReqIds,
   10, 7, Nat.zero,
   (by
     intro r hr hreq
     have hid : r.reqId ∈ canonicalMinReqIds := makePassingReceipts_reqId_mem hr
     have hne : natEq Nat.zero r.reqId = false :=
       forall_buildRange_natEq_zero Nat.zero CANONICAL_MIN_REQ_SET_COUNT r.reqId hid
     have hne' : natEq r.reqId Nat.zero = false := by
       cases hrid : r.reqId with
       | zero =>
         rw [hrid] at hne
         exact Bool.noConfusion hne
       | succ _ => rfl
     rw [hne'] at hreq
     exact Bool.noConfusion hreq),
   canonicalFreezeGatePasses 10 7 .passed rfl canonicalMinReqIds (fun _ h ↦ h)⟩

/-- Premise-drop counterexample 2 (`hnoPassed`): when all 121 `canonicalMinReqIds` carry
    fresh verified proved receipts on the current clean tree, freeze succeeds. -/
theorem freezeGateFailsWithoutPassedReceipt_drop_hnoPassed :
    ∃ (binding : MinSetBinding) (minReqIds planIds : List Nat)
      (receipts : List CheckReceipt) (currentTree currentToolchain reqId : Nat),
      reqId ∈ minReqIds ∧
      evaluateFreezeGate binding minReqIds planIds receipts currentTree currentToolchain = true :=
  ⟨canonicalValidBinding, canonicalMinReqIds, canonicalMinReqIds,
   makePassingReceipts 10 7 .proved canonicalMinReqIds,
   10, 7, 1, mem_buildRange_head 1 120,
   canonicalFreezeGatePasses 10 7 .proved rfl canonicalMinReqIds (fun _ h ↦ h)⟩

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
