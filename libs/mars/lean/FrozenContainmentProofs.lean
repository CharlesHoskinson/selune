/-
  Silverfire v1.0.0 Q14 Frozen-Containment & Obligation-Ledger Lean 4.36.0 Kernel Proofs
  (`libs/mars/lean/FrozenContainmentProofs.lean`).

  Proves all 4 Wave-2 T08 Lean obligations (`Q14-19`, `Q14-20`, `Q14-21`, `Q14-22`)
  faithfully modeling the fixed W2-11 and W2-12 checker rules with:
    - ZERO `sorry`
    - ZERO `native_decide`
    - ZERO `@[extern]`, `@[implemented_by]`, `unsafe`, or `partial` dependencies
      (passes `MarsAudit.lean` with empty trust budget `allow []`!)
    - Standard Lean 4 axioms ONLY (`propext`, `Classical.choice`, `Quot.sound`)
    - Positive non-vacuity witnesses (`*_witness`) AND premise-drop
      counterexamples (`*_drop_*`) for every hypothesis of every theorem.
-/

namespace FrozenContainmentProofs

/-! ## Kernel-Pure Primitives (Zero `@[extern]` Runtime Dependencies) -/

/-- Kernel-pure zero test on `Nat` (avoids `@[extern] Nat.decEq`). -/
def isZeroNat : Nat → Bool
  | 0 => true
  | Nat.succ _ => false

/-- Kernel-pure structural equality on `Nat` (avoids `@[extern] Nat.beq`). -/
def natEq : Nat → Nat → Bool
  | 0, 0 => true
  | Nat.succ a, Nat.succ b => natEq a b
  | _, _ => false

private theorem natEq_refl : ∀ n : Nat, natEq n n = true
  | 0 => rfl
  | Nat.succ n => natEq_refl n

private theorem natEq_eq_true_iff : ∀ a b : Nat, natEq a b = true ↔ a = b
  | 0, 0 => ⟨fun _ => rfl, fun _ => rfl⟩
  | 0, Nat.succ _ => ⟨fun h => Bool.noConfusion h, fun h => Nat.noConfusion h⟩
  | Nat.succ _, 0 => ⟨fun h => Bool.noConfusion h, fun h => Nat.noConfusion h⟩
  | Nat.succ a, Nat.succ b => by
    constructor
    · intro h
      exact congrArg Nat.succ ((natEq_eq_true_iff a b).mp h)
    · intro h
      exact (natEq_eq_true_iff a b).mpr (Nat.succ.inj h)

/-- Kernel-pure Peano addition (avoids `@[extern] Nat.add`). -/
def countAdd : Nat → Nat → Nat
  | m, 0 => m
  | m, Nat.succ n => Nat.succ (countAdd m n)

private theorem countAdd_succ_left (m n : Nat) :
    countAdd (Nat.succ m) n = Nat.succ (countAdd m n) := by
  induction n with
  | zero => rfl
  | succ k ih => exact congrArg Nat.succ ih

/-- Kernel-pure list length (avoids `@[extern] Nat.add`). -/
def listLen {α : Type} : List α → Nat
  | [] => 0
  | _ :: xs => Nat.succ (listLen xs)

/-- Kernel-pure list emptiness test. -/
def listIsEmpty {α : Type} : List α → Bool
  | [] => true
  | _ :: _ => false

/-- Kernel-pure list filter. -/
def listFilter {α : Type} (p : α → Bool) : List α → List α
  | [] => []
  | x :: xs => if p x then x :: listFilter p xs else listFilter p xs

/-- Kernel-pure existential predicate over a list. -/
def listAny {α : Type} (p : α → Bool) : List α → Bool
  | [] => false
  | x :: xs => p x || listAny p xs

private theorem listAny_eq_true_iff {α : Type} (p : α → Bool) :
    ∀ xs : List α, listAny p xs = true ↔ ∃ x, x ∈ xs ∧ p x = true
  | [] => by
    constructor
    · intro h; exact Bool.noConfusion h
    · intro ⟨_, hmem, _⟩; cases hmem
  | x :: xs => by
    constructor
    · intro h
      cases hpx : p x with
      | true => exact ⟨x, List.Mem.head xs, hpx⟩
      | false =>
        simp only [listAny, hpx, Bool.false_or] at h
        have ⟨y, hymem, hpy⟩ := (listAny_eq_true_iff p xs).mp h
        exact ⟨y, List.Mem.tail x hymem, hpy⟩
    · intro ⟨y, hymem, hpy⟩
      cases hymem with
      | head =>
        simp only [listAny, hpy, Bool.true_or]
      | tail _ htail =>
        have hxs := (listAny_eq_true_iff p xs).mpr ⟨y, htail, hpy⟩
        cases hpx : p x <;> simp [listAny, hpx, hxs]

private theorem mem_listFilter_iff {α : Type} (p : α → Bool) (x : α) :
    ∀ xs : List α, x ∈ listFilter p xs ↔ x ∈ xs ∧ p x = true
  | [] => by
    constructor
    · intro h; cases h
    · intro ⟨h, _⟩; cases h
  | y :: ys => by
    cases hpy : p y with
    | true =>
      simp only [listFilter, hpy, ↓reduceIte]
      constructor
      · intro h
        cases h with
        | head => exact ⟨List.Mem.head ys, hpy⟩
        | tail _ ht =>
          have ⟨hym, hpx⟩ := (mem_listFilter_iff p x ys).mp ht
          exact ⟨List.Mem.tail y hym, hpx⟩
      · intro ⟨hmem, hpx⟩
        cases hmem with
        | head => exact List.Mem.head _
        | tail _ ht =>
          exact List.Mem.tail y ((mem_listFilter_iff p x ys).mpr ⟨ht, hpx⟩)
    | false =>
      simp only [listFilter, hpy, Bool.false_eq_true, ↓reduceIte]
      constructor
      · intro h
        have ⟨hym, hpx⟩ := (mem_listFilter_iff p x ys).mp h
        exact ⟨List.Mem.tail y hym, hpx⟩
      · intro ⟨hmem, hpx⟩
        cases hmem with
        | head =>
          rw [hpy] at hpx
          exact Bool.noConfusion hpx
        | tail _ ht =>
          exact (mem_listFilter_iff p x ys).mpr ⟨ht, hpx⟩

/-! ## Part 1: Versioned TrustCatalog Default Enforcement & Inline Rejection (`Q14-19`, `Q14-20`, `W2-12`) -/

/-- Default TrustCatalog enforcement policy aligned 1-to-1 with
    `libs/mars/src/checker/proofs/kernel.mbt::trust_catalog_enforcement_required` (`W2-12`):
    Silverfire obligation ledgers ALWAYS enforce versioned TrustCatalog import,
    sha256 digest verification, and inline-copy rejection by default (regardless
    of `explicitStrict` or `legacyOptOut`). Legacy non-Silverfire ledgers enforce
    TrustCatalog checks when `explicitStrict` is true and `legacyOptOut` is false. -/
def trustCatalogEnforcementRequired
    (isSilverfireLedger explicitStrict legacyOptOut : Bool) : Bool :=
  isSilverfireLedger || (explicitStrict && !legacyOptOut)

/-- Strict TrustCatalog ledger admissibility aligned 1-to-1 with
    `libs/mars/src/checker/proofs/kernel.mbt::trust_catalog_ledger_admissible` (`Q14-19`, `Q14-20`):
    Requires a named+64-hex-digest import, resolution to a versioned TrustCatalog
    module, sha256 digest equality with the resolved catalog, and zero inline
    `trust` blocks inside the obligation ledger. -/
def trustCatalogLedgerAdmissible
    (hasNamedDigestImport resolvedVersionedCatalog digestMatchesImported : Bool)
    (inlineTrustBlocks : Nat) : Bool :=
  hasNamedDigestImport &&
  resolvedVersionedCatalog &&
  digestMatchesImported &&
  isZeroNat inlineTrustBlocks

/-- Full checker TrustCatalog gate (`Q14-19`, `Q14-20`, `W2-12`):
    1. Rejects `--legacy-trust-catalog` on Silverfire obligation ledgers.
    2. When enforcement is required (ALWAYS on Silverfire ledgers by default),
       passes iff `trustCatalogLedgerAdmissible` holds.
    3. Legacy non-Silverfire ledgers without strict enforcement pass for
       backward compatibility. -/
def checkLedgerTrustCatalog
    (isSilverfireLedger explicitStrict legacyOptOut : Bool)
    (hasNamedDigestImport resolvedVersionedCatalog digestMatchesImported : Bool)
    (inlineTrustBlocks : Nat) : Bool :=
  if isSilverfireLedger && legacyOptOut then
    false
  else if trustCatalogEnforcementRequired isSilverfireLedger explicitStrict legacyOptOut then
    trustCatalogLedgerAdmissible
      hasNamedDigestImport resolvedVersionedCatalog digestMatchesImported inlineTrustBlocks
  else
    true

/-- Q14-19: Any Silverfire obligation ledger accepted by the default checker gate
    MUST have TrustCatalog enforcement active, MUST NOT opt out via legacy mode,
    MUST declare a named+digest import resolved to a versioned TrustCatalog whose
    sha256 matches the pinned digest, and MUST contain zero inline `trust` blocks. -/
theorem ledgerImportsVersionedTrustCatalog
    (isSilverfireLedger explicitStrict legacyOptOut : Bool)
    (hasNamedDigestImport resolvedVersionedCatalog digestMatchesImported : Bool)
    (inlineTrustBlocks : Nat)
    (h_sf : isSilverfireLedger = true)
    (h_ok : checkLedgerTrustCatalog isSilverfireLedger explicitStrict legacyOptOut
      hasNamedDigestImport resolvedVersionedCatalog digestMatchesImported inlineTrustBlocks = true) :
    trustCatalogEnforcementRequired isSilverfireLedger explicitStrict legacyOptOut = true ∧
    legacyOptOut = false ∧
    hasNamedDigestImport = true ∧
    resolvedVersionedCatalog = true ∧
    digestMatchesImported = true ∧
    inlineTrustBlocks = 0 := by
  subst h_sf
  cases legacyOptOut with
  | true =>
    unfold checkLedgerTrustCatalog at h_ok
    cases h_ok
  | false =>
    unfold checkLedgerTrustCatalog trustCatalogEnforcementRequired trustCatalogLedgerAdmissible at h_ok
    cases hasNamedDigestImport with
    | false => cases h_ok
    | true =>
      cases resolvedVersionedCatalog with
      | false => cases h_ok
      | true =>
        cases digestMatchesImported with
        | false => cases h_ok
        | true =>
          cases inlineTrustBlocks with
          | succ _ => cases h_ok
          | zero => exact ⟨rfl, rfl, rfl, rfl, rfl, rfl⟩

theorem ledgerImportsVersionedTrustCatalog_witness :
    ∃ (isSilverfireLedger explicitStrict legacyOptOut : Bool)
      (hasNamedDigestImport resolvedVersionedCatalog digestMatchesImported : Bool)
      (inlineTrustBlocks : Nat),
      isSilverfireLedger = true ∧
      checkLedgerTrustCatalog isSilverfireLedger explicitStrict legacyOptOut
        hasNamedDigestImport resolvedVersionedCatalog digestMatchesImported inlineTrustBlocks = true :=
  ⟨true, false, false, true, true, true, 0, rfl, rfl⟩

theorem ledgerImportsVersionedTrustCatalog_drop_sf :
    ∃ (isSilverfireLedger explicitStrict legacyOptOut : Bool)
      (hasNamedDigestImport resolvedVersionedCatalog digestMatchesImported : Bool)
      (inlineTrustBlocks : Nat),
      checkLedgerTrustCatalog isSilverfireLedger explicitStrict legacyOptOut
        hasNamedDigestImport resolvedVersionedCatalog digestMatchesImported inlineTrustBlocks = true ∧
      ¬ (isSilverfireLedger = true) ∧
      ¬ (trustCatalogEnforcementRequired isSilverfireLedger explicitStrict legacyOptOut = true ∧
         legacyOptOut = false ∧
         hasNamedDigestImport = true ∧
         resolvedVersionedCatalog = true ∧
         digestMatchesImported = true ∧
         inlineTrustBlocks = 0) :=
  ⟨false, false, false, false, false, false, 0, rfl,
    fun h => Bool.noConfusion h,
    fun h => Bool.noConfusion h.1⟩

theorem ledgerImportsVersionedTrustCatalog_drop_ok :
    ∃ (isSilverfireLedger explicitStrict legacyOptOut : Bool)
      (hasNamedDigestImport resolvedVersionedCatalog digestMatchesImported : Bool)
      (inlineTrustBlocks : Nat),
      isSilverfireLedger = true ∧
      ¬ (checkLedgerTrustCatalog isSilverfireLedger explicitStrict legacyOptOut
          hasNamedDigestImport resolvedVersionedCatalog digestMatchesImported inlineTrustBlocks = true) ∧
      ¬ (trustCatalogEnforcementRequired isSilverfireLedger explicitStrict legacyOptOut = true ∧
         legacyOptOut = false ∧
         hasNamedDigestImport = true ∧
         resolvedVersionedCatalog = true ∧
         digestMatchesImported = true ∧
         inlineTrustBlocks = 0) :=
  ⟨true, false, false, false, false, false, 0, rfl,
    fun h => Bool.noConfusion h,
    fun h => Bool.noConfusion h.2.2.1⟩

/-- Q14-20: Whenever TrustCatalog policy is enforced (ALWAYS by default on any
    Silverfire obligation ledger, or explicitly on a legacy ledger), ANY inline
    TrustCatalog copy (`0 < inlineTrustBlocks`) is strictly rejected — EVEN IF
    the ledger also declares a valid external versioned TrustCatalog import. -/
theorem checkerRejectsInlineTrustCatalog
    (isSilverfireLedger explicitStrict legacyOptOut : Bool)
    (hasNamedDigestImport resolvedVersionedCatalog digestMatchesImported : Bool)
    (inlineTrustBlocks : Nat)
    (h_enforced : isSilverfireLedger = true ∨ (explicitStrict = true ∧ legacyOptOut = false))
    (h_inline : 0 < inlineTrustBlocks) :
    trustCatalogLedgerAdmissible
      hasNamedDigestImport resolvedVersionedCatalog digestMatchesImported inlineTrustBlocks = false ∧
    checkLedgerTrustCatalog isSilverfireLedger explicitStrict legacyOptOut
      hasNamedDigestImport resolvedVersionedCatalog digestMatchesImported inlineTrustBlocks = false := by
  cases inlineTrustBlocks with
  | zero => cases h_inline
  | succ k =>
    have h_adm :
        trustCatalogLedgerAdmissible
          hasNamedDigestImport resolvedVersionedCatalog digestMatchesImported (Nat.succ k) = false := by
      unfold trustCatalogLedgerAdmissible isZeroNat
      cases hasNamedDigestImport <;> cases resolvedVersionedCatalog <;>
        cases digestMatchesImported <;> rfl
    refine ⟨h_adm, ?_⟩
    unfold checkLedgerTrustCatalog trustCatalogEnforcementRequired
    rcases h_enforced with h_sf | ⟨h_strict, h_noleg⟩
    · subst h_sf
      cases legacyOptOut with
      | true => rfl
      | false =>
        change trustCatalogLedgerAdmissible
          hasNamedDigestImport resolvedVersionedCatalog digestMatchesImported (Nat.succ k) = false
        exact h_adm
    · subst h_strict
      subst h_noleg
      cases isSilverfireLedger with
      | true =>
        change trustCatalogLedgerAdmissible
          hasNamedDigestImport resolvedVersionedCatalog digestMatchesImported (Nat.succ k) = false
        exact h_adm
      | false =>
        change trustCatalogLedgerAdmissible
          hasNamedDigestImport resolvedVersionedCatalog digestMatchesImported (Nat.succ k) = false
        exact h_adm

theorem checkerRejectsInlineTrustCatalog_witness :
    ∃ (isSilverfireLedger explicitStrict legacyOptOut : Bool)
      (_hasNamedDigestImport _resolvedVersionedCatalog _digestMatchesImported : Bool)
      (inlineTrustBlocks : Nat),
      (isSilverfireLedger = true ∨ (explicitStrict = true ∧ legacyOptOut = false)) ∧
      0 < inlineTrustBlocks :=
  ⟨true, false, false, true, true, true, 1, Or.inl rfl, Nat.le.refl⟩

theorem checkerRejectsInlineTrustCatalog_drop_enforced :
    ∃ (isSilverfireLedger explicitStrict legacyOptOut : Bool)
      (hasNamedDigestImport resolvedVersionedCatalog digestMatchesImported : Bool)
      (inlineTrustBlocks : Nat),
      0 < inlineTrustBlocks ∧
      ¬ (isSilverfireLedger = true ∨ (explicitStrict = true ∧ legacyOptOut = false)) ∧
      ¬ (trustCatalogLedgerAdmissible
          hasNamedDigestImport resolvedVersionedCatalog digestMatchesImported inlineTrustBlocks = false ∧
         checkLedgerTrustCatalog isSilverfireLedger explicitStrict legacyOptOut
          hasNamedDigestImport resolvedVersionedCatalog digestMatchesImported inlineTrustBlocks = false) :=
  ⟨false, false, false, true, true, true, 1, Nat.le.refl,
    by
      intro h
      rcases h with h1 | ⟨h2, _⟩
      · exact Bool.noConfusion h1
      · exact Bool.noConfusion h2,
    fun h => Bool.noConfusion h.2⟩

theorem checkerRejectsInlineTrustCatalog_drop_inline :
    ∃ (isSilverfireLedger explicitStrict legacyOptOut : Bool)
      (hasNamedDigestImport resolvedVersionedCatalog digestMatchesImported : Bool)
      (inlineTrustBlocks : Nat),
      (isSilverfireLedger = true ∨ (explicitStrict = true ∧ legacyOptOut = false)) ∧
      ¬ (0 < inlineTrustBlocks) ∧
      ¬ (trustCatalogLedgerAdmissible
          hasNamedDigestImport resolvedVersionedCatalog digestMatchesImported inlineTrustBlocks = false ∧
         checkLedgerTrustCatalog isSilverfireLedger explicitStrict legacyOptOut
          hasNamedDigestImport resolvedVersionedCatalog digestMatchesImported inlineTrustBlocks = false) :=
  ⟨true, false, false, true, true, true, 0, Or.inl rfl,
    (by intro h; cases h),
    fun h => Bool.noConfusion h.1⟩

/-! ## Part 2: Exact Per-Case Coverage & Named-Case-Only Credit (`Q14-21`, `Q14-22`, `W2-11`) -/

/-- A case token in a MARS obligation row (`Q14-21`, `Q14-22`, `W2-11`):
    either an explicitly named case identifier (`isWildcard = false`, `caseId = id`)
    or a forbidden wildcard token (`isWildcard = true`, e.g., `*` or `all`/`ALL`).
    Represented as a single-constructor structure so Lean 4.36 does not emit
    multi-constructor `ctorIdx._impl` compiler hooks under `#mars_audit_impl`. -/
structure CaseToken where
  isWildcard : Bool
  caseId : Nat

def CaseToken.named (id : Nat) : CaseToken :=
  { isWildcard := false, caseId := id }

def CaseToken.wildcardStar : CaseToken :=
  { isWildcard := true, caseId := 0 }

def CaseToken.wildcardAll : CaseToken :=
  { isWildcard := true, caseId := 1 }

/-- Kernel-pure structural equality on `Bool`. -/
def boolEq : Bool → Bool → Bool
  | false, false => true
  | true, true => true
  | _, _ => false

private theorem boolEq_eq_true_iff : ∀ a b : Bool, boolEq a b = true ↔ a = b
  | false, false => ⟨fun _ => rfl, fun _ => rfl⟩
  | true, true => ⟨fun _ => rfl, fun _ => rfl⟩
  | false, true => ⟨fun h => Bool.noConfusion h, fun h => Bool.noConfusion h⟩
  | true, false => ⟨fun h => Bool.noConfusion h, fun h => Bool.noConfusion h⟩

/-- Kernel-pure structural equality on `CaseToken`. -/
def caseTokenEq (a b : CaseToken) : Bool :=
  boolEq a.isWildcard b.isWildcard && natEq a.caseId b.caseId

private theorem caseTokenEq_eq_true_iff (a b : CaseToken) :
    caseTokenEq a b = true ↔ a = b := by
  cases a with
  | mk wa ia =>
    cases b with
    | mk wb ib =>
      unfold caseTokenEq
      constructor
      · intro h
        cases hbw : boolEq wa wb with
        | false =>
          rw [hbw] at h
          cases h
        | true =>
          rw [hbw] at h
          have hw := (boolEq_eq_true_iff wa wb).mp hbw
          have hi := (natEq_eq_true_iff ia ib).mp h
          subst hw
          subst hi
          rfl
      · intro h
        cases h
        have hw : boolEq wa wa = true := (boolEq_eq_true_iff wa wa).mpr rfl
        have hi : natEq ia ia = true := natEq_refl ia
        rw [hw, hi]
        rfl

/-- Wildcard predicate rejecting `*`, `all`, and `ALL` (`Q14-22`, `W2-11`). -/
def isWildcardCaseToken (t : CaseToken) : Bool :=
  t.isWildcard

/-- Kernel-pure case-list membership check. -/
def caseListContains (xs : List CaseToken) (c : CaseToken) : Bool :=
  listAny (fun x => caseTokenEq x c) xs

private theorem caseListContains_eq_true_iff (xs : List CaseToken) (c : CaseToken) :
    caseListContains xs c = true ↔ c ∈ xs := by
  unfold caseListContains
  rw [listAny_eq_true_iff]
  constructor
  · intro ⟨x, hmem, heq⟩
    have hx := (caseTokenEq_eq_true_iff x c).mp heq
    subst hx
    exact hmem
  · intro hmem
    exact ⟨c, hmem, (caseTokenEq_eq_true_iff c c).mpr rfl⟩

/-- A declared `x-case.proof` binding on a specific obligation row (`W2-11`). -/
structure DeclaredCaseProof where
  rowId : Nat
  proofTarget : Nat
  namedCases : List CaseToken

/-- A verified `VerifiedCaseProofEvidence` record bound strictly to one
    `(rowId, proofTarget, namedCases)` tuple (`W2-11`). -/
structure VerifiedCaseEvidence where
  rowId : Nat
  proofTarget : Nat
  namedCases : List CaseToken
  verdictProved : Bool

/-- Exact `(row_id, proof_target, explicit_named_case)` credit predicate (`Q14-22`, `W2-11`).
    Mirrors `libs/mars/src/checker/proofs/kernel.mbt::case_proof_binding_admissible` and
    `extract_document_case_coverage`:
    - Requires `verdictProved = true`.
    - Requires exact `rowId` match on BOTH declaration and evidence (prevents cross-row borrowing).
    - Requires exact `proofTarget` match between evidence and declaration (prevents cross-proof borrowing on the same row).
    - Rejects wildcard case tokens (`*`, `all`, `ALL`).
    - Requires `caseTok` to be explicitly listed in BOTH `decl.namedCases` and `ev.namedCases`. -/
def evidenceCreditsCase
    (ev : VerifiedCaseEvidence)
    (decl : DeclaredCaseProof)
    (rowId : Nat)
    (caseTok : CaseToken) : Bool :=
  ev.verdictProved &&
  natEq ev.rowId rowId &&
  natEq decl.rowId rowId &&
  natEq ev.proofTarget decl.proofTarget &&
  (!isWildcardCaseToken caseTok) &&
  caseListContains decl.namedCases caseTok &&
  caseListContains ev.namedCases caseTok

/-- A single case `caseTok` of row `rowId` is covered iff there exists a declared
    case proof on `rowId` paired with matching verified evidence for that exact
    `(rowId, proofTarget, caseTok)` tuple. -/
def isCaseCovered
    (evs : List VerifiedCaseEvidence)
    (decls : List DeclaredCaseProof)
    (rowId : Nat)
    (caseTok : CaseToken) : Bool :=
  listAny (fun d => listAny (fun ev => evidenceCreditsCase ev d rowId caseTok) evs) decls

/-- Per-row covered case list. -/
def coveredCasesOf
    (cases : List CaseToken)
    (evs : List VerifiedCaseEvidence)
    (decls : List DeclaredCaseProof)
    (rowId : Nat) : List CaseToken :=
  listFilter (isCaseCovered evs decls rowId) cases

/-- Per-row uncovered case list. -/
def uncoveredCasesOf
    (cases : List CaseToken)
    (evs : List VerifiedCaseEvidence)
    (decls : List DeclaredCaseProof)
    (rowId : Nat) : List CaseToken :=
  listFilter (fun c => !(isCaseCovered evs decls rowId c)) cases

/-- Row completeness predicate aligned with `row_case_coverage_complete` (`Q14-21`):
    a row is complete iff it declares at least one case and zero cases remain uncovered. -/
def rowCoverageComplete
    (cases : List CaseToken)
    (evs : List VerifiedCaseEvidence)
    (decls : List DeclaredCaseProof)
    (rowId : Nat) : Bool :=
  (!listIsEmpty cases) && listIsEmpty (uncoveredCasesOf cases evs decls rowId)

private theorem listFilter_compl_len {α : Type} (p : α → Bool) :
    ∀ xs : List α,
      countAdd (listLen (listFilter p xs)) (listLen (listFilter (fun x => !p x) xs)) = listLen xs
  | [] => rfl
  | x :: xs => by
    have ih := listFilter_compl_len p xs
    cases hpx : p x with
    | true =>
      simp only [listFilter, hpx, ↓reduceIte, Bool.not_true, Bool.false_eq_true, listLen]
      rw [countAdd_succ_left, ih]
    | false =>
      simp only [listFilter, hpx, Bool.false_eq_true, ↓reduceIte, Bool.not_false, listLen]
      exact congrArg Nat.succ ih

private theorem listFilter_not_isEmpty_iff {α : Type} (p : α → Bool) :
    ∀ xs : List α,
      listIsEmpty (listFilter (fun x => !p x) xs) = true ↔ ∀ x, x ∈ xs → p x = true
  | [] => by
    constructor
    · intro _ _ h; cases h
    · intro _; rfl
  | x :: xs => by
    have ih := listFilter_not_isEmpty_iff p xs
    cases hpx : p x with
    | true =>
      simp only [listFilter, hpx, Bool.not_true, Bool.false_eq_true, ↓reduceIte]
      constructor
      · intro h y hym
        cases hym with
        | head => exact hpx
        | tail _ ht => exact ih.mp h y ht
      · intro hall
        exact ih.mpr (fun y hy => hall y (List.Mem.tail x hy))
    | false =>
      simp only [listFilter, hpx, Bool.not_false, ↓reduceIte, listIsEmpty]
      constructor
      · intro h; exact Bool.noConfusion h
      · intro hall
        have hx := hall x (List.Mem.head xs)
        rw [hpx] at hx
        exact Bool.noConfusion hx

/-- Q14-21: The obligation checker computes coverage per case of each non-empty row:
    1. Covered and uncovered cases partition `cases` exactly (`countAdd coveredLen uncoveredLen = totalLen`).
    2. Row completeness holds iff EVERY declared case of the row is individually covered.
    3. Any single uncovered case appears in `uncoveredCasesOf` and forces `rowCoverageComplete = false`. -/
theorem checkerComputesPerCaseCoverage
    (cases : List CaseToken)
    (evs : List VerifiedCaseEvidence)
    (decls : List DeclaredCaseProof)
    (rowId : Nat)
    (h_nonempty : cases ≠ []) :
    countAdd (listLen (coveredCasesOf cases evs decls rowId))
      (listLen (uncoveredCasesOf cases evs decls rowId)) = listLen cases ∧
    (rowCoverageComplete cases evs decls rowId = true ↔
      ∀ c, c ∈ cases → isCaseCovered evs decls rowId c = true) ∧
    (∀ c, c ∈ cases → isCaseCovered evs decls rowId c = false →
      c ∈ uncoveredCasesOf cases evs decls rowId ∧
      rowCoverageComplete cases evs decls rowId = false) := by
  have h_part :
      countAdd (listLen (coveredCasesOf cases evs decls rowId))
        (listLen (uncoveredCasesOf cases evs decls rowId)) = listLen cases :=
    listFilter_compl_len (isCaseCovered evs decls rowId) cases
  have h_not_empty : listIsEmpty cases = false := by
    cases cases with
    | nil => exact False.elim (h_nonempty rfl)
    | cons _ _ => rfl
  have h_iff :
      rowCoverageComplete cases evs decls rowId = true ↔
        ∀ c, c ∈ cases → isCaseCovered evs decls rowId c = true := by
    unfold rowCoverageComplete uncoveredCasesOf
    rw [h_not_empty]
    exact listFilter_not_isEmpty_iff (isCaseCovered evs decls rowId) cases
  refine ⟨h_part, h_iff, ?_⟩
  intro c hc hunc
  refine ⟨?_, ?_⟩
  · unfold uncoveredCasesOf
    rw [mem_listFilter_iff]
    refine ⟨hc, ?_⟩
    rw [hunc]
    rfl
  · cases hcomp : rowCoverageComplete cases evs decls rowId with
    | false => rfl
    | true =>
      have hcov := (h_iff.mp hcomp) c hc
      rw [hunc] at hcov
      exact Bool.noConfusion hcov

theorem checkerComputesPerCaseCoverage_witness :
    ∃ (cases : List CaseToken) (_evs : List VerifiedCaseEvidence)
      (_decls : List DeclaredCaseProof) (_rowId : Nat),
      cases ≠ [] :=
  ⟨[CaseToken.named 1, CaseToken.named 2, CaseToken.named 3], [], [], 3,
    by
      intro h
      cases h⟩

theorem checkerComputesPerCaseCoverage_drop_nonempty :
    ∃ (cases : List CaseToken) (evs : List VerifiedCaseEvidence)
      (decls : List DeclaredCaseProof) (rowId : Nat),
      ¬ (cases ≠ []) ∧
      ¬ (countAdd (listLen (coveredCasesOf cases evs decls rowId))
           (listLen (uncoveredCasesOf cases evs decls rowId)) = listLen cases ∧
         (rowCoverageComplete cases evs decls rowId = true ↔
           ∀ c, c ∈ cases → isCaseCovered evs decls rowId c = true) ∧
         (∀ c, c ∈ cases → isCaseCovered evs decls rowId c = false →
           c ∈ uncoveredCasesOf cases evs decls rowId ∧
           rowCoverageComplete cases evs decls rowId = false)) := by
  refine ⟨[], [], [], 0, fun h => h rfl, ?_⟩
  intro ⟨_, h_iff, _⟩
  have h_vac : ∀ c, c ∈ ([] : List CaseToken) → isCaseCovered [] [] 0 c = true := by
    intro c hc
    cases hc
  have h_comp := h_iff.mpr h_vac
  cases h_comp

/-- Q14-22: A covering proof credits ONLY explicitly named cases on the exact bound
    `(rowId, proofTarget, caseTok)` tuple — never wildcards, never unverified proofs,
    never unnamed cases, never another proof on the same row, and never another row
    reusing the same proof name (`W2-11`). -/
theorem coveringProofNamedCasesOnly
    (evs : List VerifiedCaseEvidence)
    (decls : List DeclaredCaseProof)
    (rowId : Nat)
    (caseTok : CaseToken)
    (h_cov : isCaseCovered evs decls rowId caseTok = true) :
    isWildcardCaseToken caseTok = false ∧
    ∃ decl ev,
      decl ∈ decls ∧
      ev ∈ evs ∧
      ev.verdictProved = true ∧
      ev.rowId = rowId ∧
      decl.rowId = rowId ∧
      ev.proofTarget = decl.proofTarget ∧
      caseTok ∈ decl.namedCases ∧
      caseTok ∈ ev.namedCases := by
  unfold isCaseCovered at h_cov
  rcases (listAny_eq_true_iff _ decls).mp h_cov with ⟨decl, h_decl_mem, h_ev_any⟩
  rcases (listAny_eq_true_iff _ evs).mp h_ev_any with ⟨ev, h_ev_mem, h_cred⟩
  unfold evidenceCreditsCase at h_cred
  simp only [Bool.and_eq_true, Bool.not_eq_true'] at h_cred
  rcases h_cred with ⟨⟨⟨⟨⟨⟨h_proved, h_ev_row⟩, h_decl_row⟩, h_target⟩, h_not_wild⟩, h_decl_case⟩, h_ev_case⟩
  exact ⟨h_not_wild, decl, ev, h_decl_mem, h_ev_mem, h_proved,
    (natEq_eq_true_iff ev.rowId rowId).mp h_ev_row,
    (natEq_eq_true_iff decl.rowId rowId).mp h_decl_row,
    (natEq_eq_true_iff ev.proofTarget decl.proofTarget).mp h_target,
    (caseListContains_eq_true_iff decl.namedCases caseTok).mp h_decl_case,
    (caseListContains_eq_true_iff ev.namedCases caseTok).mp h_ev_case⟩

theorem coveringProofNamedCasesOnly_witness :
    ∃ (evs : List VerifiedCaseEvidence) (decls : List DeclaredCaseProof)
      (rowId : Nat) (caseTok : CaseToken),
      isCaseCovered evs decls rowId caseTok = true :=
  ⟨[{ rowId := 1, proofTarget := 10, namedCases := [CaseToken.named 1], verdictProved := true }],
   [{ rowId := 1, proofTarget := 10, namedCases := [CaseToken.named 1] }],
   1, CaseToken.named 1, rfl⟩

theorem coveringProofNamedCasesOnly_drop_cov :
    ∃ (evs : List VerifiedCaseEvidence) (decls : List DeclaredCaseProof)
      (rowId : Nat) (caseTok : CaseToken),
      ¬ (isCaseCovered evs decls rowId caseTok = true) ∧
      ¬ (isWildcardCaseToken caseTok = false ∧
         ∃ decl ev,
           decl ∈ decls ∧
           ev ∈ evs ∧
           ev.verdictProved = true ∧
           ev.rowId = rowId ∧
           decl.rowId = rowId ∧
           ev.proofTarget = decl.proofTarget ∧
           caseTok ∈ decl.namedCases ∧
           caseTok ∈ ev.namedCases) := by
  refine ⟨[], [], 1, CaseToken.named 2, fun h => Bool.noConfusion h, ?_⟩
  intro ⟨_, decl, _, h_mem, _⟩
  cases h_mem

end FrozenContainmentProofs
