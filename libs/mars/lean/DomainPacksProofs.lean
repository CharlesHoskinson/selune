/-
  Silverfire v1.0.0 Q10 Domain-Pack Loader & Extension-Field Gate Lean 4.36.0 Kernel Proofs
  (`libs/mars/lean/DomainPacksProofs.lean`).

  Proves all 5 Wave-2 T07 Lean obligations from `GAMEPLAN.md:179-187`:
    1. `packLoaderMapEvidenceKind` (`Q10-02`)
    2. `packLoaderRejectL3EvidenceKind` (`Q10-03`)
    3. `packLoaderRejectBackendCapRaise` (`Q10-04`)
    4. `packLoaderRejectFloorAboveCap` (`Q10-05`)
    5. `marsCheckerRejectUnregisteredExtField` (`Q10-10`)

  Faithfully mirrors the production MoonBit loader and extension gate in
  `libs/mars/src/checker/domain_packs.mbt` and `libs/mars/src/checker/proofs/kernel.mbt` with:
    - ZERO `sorry`
    - ZERO `native_decide`
    - ZERO `@[extern]`, `@[implemented_by]`, `unsafe`, or `partial` dependencies
      (passes `MarsAudit.lean` with empty trust budget `allow []`!)
    - Standard Lean 4 axioms ONLY (`propext`, `Classical.choice`, `Quot.sound`)
    - Positive non-vacuity witnesses (`*_witness`) AND premise-drop counterexamples
      (`*_drop_*`) for every hypothesis of every theorem.
-/

namespace DomainPacksProofs

/-! ## Kernel-Pure Primitives (Zero `@[extern]` Runtime Dependencies) -/

/-- Kernel-pure structural equality on `Nat` (single-arg exhaustive match, zero `@[extern]`). -/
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

private theorem listAll_of_mem {α : Type} (p : α → Bool) {x : α} {xs : List α}
    (hmem : x ∈ xs) : listAll p xs = true → p x = true := by
  induction hmem with
  | head _ =>
    intro h
    simp only [listAll, Bool.and_eq_true] at h
    exact h.1
  | tail _ _ ih =>
    intro h
    simp only [listAll, Bool.and_eq_true] at h
    exact ih h.2

private theorem listAll_false_of_mem {α : Type} (p : α → Bool) {x : α} {xs : List α}
    (hmem : x ∈ xs) (hpx : p x = false) : listAll p xs = false := by
  induction hmem with
  | head _ =>
    simp only [listAll, hpx, Bool.false_and]
  | tail _ _ ih =>
    simp only [listAll, ih, Bool.and_false]

private theorem listAny_of_mem {α : Type} (p : α → Bool) {x : α} {xs : List α}
    (hmem : x ∈ xs) (hpx : p x = true) : listAny p xs = true := by
  induction hmem with
  | head _ =>
    simp only [listAny, hpx, Bool.true_or]
  | tail _ _ ih =>
    simp only [listAny, ih, Bool.or_true]

private theorem listAny_exists {α : Type} (p : α → Bool) :
    ∀ xs : List α, listAny p xs = true → ∃ x, x ∈ xs ∧ p x = true
  | [] => fun h ↦ Bool.noConfusion h
  | x :: xs => by
    intro h
    cases hpx : p x with
    | true => exact ⟨x, List.Mem.head xs, hpx⟩
    | false =>
      simp only [listAny, hpx, Bool.false_or] at h
      have ⟨y, hymem, hpy⟩ := listAny_exists p xs h
      exact ⟨y, List.Mem.tail x hymem, hpy⟩

/-! ## Evidence Lattice & Domain-Pack Model (`Q10-02`..`Q10-05`, `Q10-10`) -/

/-- Non-upgradable 4-level Silverfire assurance lattice `L0 < L1 < L2 < L3`. -/
inductive EvidenceLevel where
  | l0
  | l1
  | l2
  | l3

/-- Structural lattice ordering `a ≤ b` via kernel `EvidenceLevel.casesOn` (zero `@[extern]`). -/
def levelLe (a b : EvidenceLevel) : Bool :=
  EvidenceLevel.casesOn a
    true
    (EvidenceLevel.casesOn b false true true true)
    (EvidenceLevel.casesOn b false false true true)
    (EvidenceLevel.casesOn b false false false true)

/-- Lattice meet `min(a, b)` matching `@proofs.pack_effective_backend_cap`. -/
def levelMin (a b : EvidenceLevel) : EvidenceLevel :=
  match levelLe a b with
  | true => a
  | false => b

/-- Pack evidence-kind ceiling predicate (`Q10-03`): strictly forbids `L3`. -/
def isNonL3Level (l : EvidenceLevel) : Bool :=
  EvidenceLevel.casesOn l true true true false

private theorem levelLe_refl (l : EvidenceLevel) : levelLe l l = true := by
  cases l <;> rfl

private theorem levelMin_le_right (a b : EvidenceLevel) : levelLe (levelMin a b) b = true := by
  cases a <;> cases b <;> rfl

/-- Registered Silverfire core Backend with its core Q02 assurance cap. -/
structure RegisteredBackend where
  backendId : Nat
  coreCap : EvidenceLevel

/-- Pack-declared Backend cap override (`Q10-04`): may keep or lower core cap, never raise it. -/
structure PackCapOverride where
  backendId : Nat
  requestedCap : EvidenceLevel

/-- Pack-declared custom evidence kind mapped to a registered core Backend (`Q10-02`, `Q10-03`). -/
structure PackEvidenceKind where
  kindId : Nat
  backendId : Nat
  declaredLevel : EvidenceLevel

/-- Pack-declared gate definition with `lattice_floor` bound to a core Backend (`Q10-05`). -/
structure PackGate where
  gateId : Nat
  backendId : Nat
  latticeFloor : EvidenceLevel

/-- Pack-declared `x-*` extension field registration (`Q10-09`, `Q10-10`). -/
structure PackExtField where
  fieldId : Nat
  hasValidType : Bool
  hasValidEffect : Bool

/-- Domain pack record (`silverfire-domain-pack/1`) modeled for `Q10-02`..`Q10-05`, `Q10-10`. -/
structure DomainPack where
  capOverrides : List PackCapOverride
  evidenceKinds : List PackEvidenceKind
  gates : List PackGate
  extFields : List PackExtField

/-- Look up a registered core Backend by ID (`none` for unregistered Backends, `Q10-02`). -/
def lookupCoreBackend (backends : List RegisteredBackend) (bid : Nat) : Option RegisteredBackend :=
  match backends with
  | [] => none
  | b :: bs =>
    match natEq b.backendId bid with
    | true => some b
    | false => lookupCoreBackend bs bid

/-- Look up a pack's cap override for a core Backend ID. -/
def lookupCapOverride (overrides : List PackCapOverride) (bid : Nat) : Option PackCapOverride :=
  match overrides with
  | [] => none
  | ov :: rest =>
    match natEq ov.backendId bid with
    | true => some ov
    | false => lookupCapOverride rest bid

/-- Compute effective Backend cap after applying any pack override (always `≤ coreCap`). -/
def effectiveBackendCap
    (backends : List RegisteredBackend)
    (overrides : List PackCapOverride)
    (bid : Nat) : Option EvidenceLevel :=
  match lookupCoreBackend backends bid with
  | none => none
  | some b =>
    match lookupCapOverride overrides bid with
    | none => some b.coreCap
    | some ov => some (levelMin ov.requestedCap b.coreCap)

/-- Single Backend cap override validator (`Q10-04`): mirrors `pack_backend_cap_override_allowed`. -/
def validateCapOverride (backends : List RegisteredBackend) (ov : PackCapOverride) : Bool :=
  match lookupCoreBackend backends ov.backendId with
  | none => false
  | some b => levelLe ov.requestedCap b.coreCap

/-- Single evidence kind validator (`Q10-02`, `Q10-03`): mirrors `pack_evidence_kind_admissible`. -/
def validatePackEvidenceKind
    (backends : List RegisteredBackend)
    (overrides : List PackCapOverride)
    (ek : PackEvidenceKind) : Bool :=
  match effectiveBackendCap backends overrides ek.backendId with
  | none => false
  | some cap => isNonL3Level ek.declaredLevel && levelLe ek.declaredLevel cap

/-- Single gate floor validator (`Q10-05`): mirrors `pack_gate_floor_admissible`. -/
def validatePackGate
    (backends : List RegisteredBackend)
    (overrides : List PackCapOverride)
    (g : PackGate) : Bool :=
  match effectiveBackendCap backends overrides g.backendId with
  | none => false
  | some cap => levelLe g.latticeFloor cap

/-- Whole domain-pack loader validator combining `Q10-02`, `Q10-03`, `Q10-04`, and `Q10-05`. -/
def validateDomainPack (backends : List RegisteredBackend) (pack : DomainPack) : Bool :=
  listAll (validateCapOverride backends) pack.capOverrides &&
  listAll (validatePackEvidenceKind backends pack.capOverrides) pack.evidenceKinds &&
  listAll (validatePackGate backends pack.capOverrides) pack.gates

/-- Core MARS grammar `x-*` field lookup (`Q10-08`). -/
def isCoreExtField (coreFields : List Nat) (fid : Nat) : Bool :=
  listAny (fun k ↦ natEq k fid) coreFields

/-- Loaded domain-pack `x-*` field registration check (`Q10-09`, `Q10-10`): requires BOTH valid
    value type and valid checking effect. -/
def isRegisteredPackExtField (packs : List DomainPack) (fid : Nat) : Bool :=
  listAny
    (fun p ↦
      listAny
        (fun ef ↦ natEq ef.fieldId fid && ef.hasValidType && ef.hasValidEffect)
        p.extFields)
    packs

/-- Core MARS checker `x-*` extension field admissibility (`Q10-10`), mirroring
    `@proofs.ext_field_admissible`. -/
def checkExtFieldAdmissible
    (coreFields : List Nat)
    (packs : List DomainPack)
    (fid : Nat) : Bool :=
  isCoreExtField coreFields fid || isRegisteredPackExtField packs fid

/-! ## Theorem 1 (`Q10-02`): `packLoaderMapEvidenceKind` -/

/-- Q10-02: Every evidence kind in a pack accepted by the pack loader maps to a registered
    core Backend, inherits an effective cap bounded by that core Backend's cap, respects
    that inherited cap, and remains strictly below `L3`. -/
theorem packLoaderMapEvidenceKind
    (backends : List RegisteredBackend)
    (pack : DomainPack)
    (ek : PackEvidenceKind)
    (h_valid : validateDomainPack backends pack = true)
    (h_mem : ek ∈ pack.evidenceKinds) :
    ∃ b effCap,
      lookupCoreBackend backends ek.backendId = some b ∧
      effectiveBackendCap backends pack.capOverrides ek.backendId = some effCap ∧
      levelLe effCap b.coreCap = true ∧
      levelLe ek.declaredLevel effCap = true ∧
      isNonL3Level ek.declaredLevel = true := by
  unfold validateDomainPack at h_valid
  simp only [Bool.and_eq_true] at h_valid
  have h_ek_ok : validatePackEvidenceKind backends pack.capOverrides ek = true :=
    listAll_of_mem _ h_mem h_valid.1.2
  unfold validatePackEvidenceKind effectiveBackendCap at h_ek_ok
  cases h_lu : lookupCoreBackend backends ek.backendId with
  | none =>
    simp only [h_lu] at h_ek_ok
    exact Bool.noConfusion h_ek_ok
  | some b =>
    simp only [h_lu] at h_ek_ok
    cases h_ov : lookupCapOverride pack.capOverrides ek.backendId with
    | none =>
      simp only [h_ov, Bool.and_eq_true] at h_ek_ok
      refine ⟨b, b.coreCap, rfl, ?_, levelLe_refl b.coreCap, h_ek_ok.2, h_ek_ok.1⟩
      simp only [effectiveBackendCap, h_lu, h_ov]
    | some ov =>
      simp only [h_ov, Bool.and_eq_true] at h_ek_ok
      refine ⟨b, levelMin ov.requestedCap b.coreCap, rfl, ?_,
        levelMin_le_right ov.requestedCap b.coreCap, h_ek_ok.2, h_ek_ok.1⟩
      simp only [effectiveBackendCap, h_lu, h_ov]

/-- Q10-02 corollary: any pack declaring an evidence kind for an unregistered Backend is rejected. -/
theorem packLoaderRejectUnmappedEvidenceKind
    (backends : List RegisteredBackend)
    (pack : DomainPack)
    (ek : PackEvidenceKind)
    (h_mem : ek ∈ pack.evidenceKinds)
    (h_unmapped : lookupCoreBackend backends ek.backendId = none) :
    validateDomainPack backends pack = false := by
  have h_bad : validatePackEvidenceKind backends pack.capOverrides ek = false := by
    simp only [validatePackEvidenceKind, effectiveBackendCap, h_unmapped]
  have h_all_false := listAll_false_of_mem _ h_mem h_bad
  simp only [validateDomainPack, h_all_false, Bool.and_false, Bool.false_and]

theorem packLoaderMapEvidenceKind_witness :
    ∃ (backends : List RegisteredBackend) (pack : DomainPack) (ek : PackEvidenceKind),
      validateDomainPack backends pack = true ∧ ek ∈ pack.evidenceKinds := by
  let b : RegisteredBackend := { backendId := 1, coreCap := .l2 }
  let ek : PackEvidenceKind := { kindId := 10, backendId := 1, declaredLevel := .l1 }
  let pack : DomainPack := { capOverrides := [], evidenceKinds := [ek], gates := [], extFields := [] }
  exact ⟨[b], pack, ek, rfl, List.Mem.head []⟩

theorem packLoaderMapEvidenceKind_drop_valid :
    ∃ (backends : List RegisteredBackend) (pack : DomainPack) (ek : PackEvidenceKind),
      ek ∈ pack.evidenceKinds ∧
      ¬ (validateDomainPack backends pack = true) ∧
      ¬ (∃ b effCap,
        lookupCoreBackend backends ek.backendId = some b ∧
        effectiveBackendCap backends pack.capOverrides ek.backendId = some effCap ∧
        levelLe effCap b.coreCap = true ∧
        levelLe ek.declaredLevel effCap = true ∧
        isNonL3Level ek.declaredLevel = true) := by
  let ek : PackEvidenceKind := { kindId := 10, backendId := 99, declaredLevel := .l1 }
  let pack : DomainPack := { capOverrides := [], evidenceKinds := [ek], gates := [], extFields := [] }
  refine ⟨[], pack, ek, List.Mem.head [], fun h ↦ Bool.noConfusion h, ?_⟩
  intro ⟨_, _, h_lu, _⟩
  cases h_lu

theorem packLoaderMapEvidenceKind_drop_mem :
    ∃ (backends : List RegisteredBackend) (pack : DomainPack) (ek : PackEvidenceKind),
      validateDomainPack backends pack = true ∧
      ¬ (ek ∈ pack.evidenceKinds) ∧
      ¬ (∃ b effCap,
        lookupCoreBackend backends ek.backendId = some b ∧
        effectiveBackendCap backends pack.capOverrides ek.backendId = some effCap ∧
        levelLe effCap b.coreCap = true ∧
        levelLe ek.declaredLevel effCap = true ∧
        isNonL3Level ek.declaredLevel = true) := by
  let ek : PackEvidenceKind := { kindId := 10, backendId := 99, declaredLevel := .l1 }
  let pack : DomainPack := { capOverrides := [], evidenceKinds := [], gates := [], extFields := [] }
  refine ⟨[], pack, ek, rfl, (fun h ↦ by cases h), ?_⟩
  intro ⟨_, _, h_lu, _⟩
  cases h_lu

/-! ## Theorem 2 (`Q10-03`): `packLoaderRejectL3EvidenceKind` -/

/-- Q10-03: The pack loader strictly rejects any domain pack that declares an `L3`
    evidence kind, even when referencing an `L3`-capped core Backend (such as `Lean`). -/
theorem packLoaderRejectL3EvidenceKind
    (backends : List RegisteredBackend)
    (pack : DomainPack)
    (ek : PackEvidenceKind)
    (h_mem : ek ∈ pack.evidenceKinds)
    (h_l3 : ek.declaredLevel = EvidenceLevel.l3) :
    validateDomainPack backends pack = false := by
  have h_bad : validatePackEvidenceKind backends pack.capOverrides ek = false := by
    unfold validatePackEvidenceKind
    cases effectiveBackendCap backends pack.capOverrides ek.backendId with
    | none => rfl
    | some _ => simp only [h_l3, isNonL3Level, Bool.false_and]
  have h_all_false := listAll_false_of_mem _ h_mem h_bad
  simp only [validateDomainPack, h_all_false, Bool.and_false, Bool.false_and]

theorem packLoaderRejectL3EvidenceKind_witness :
    ∃ (_backends : List RegisteredBackend) (pack : DomainPack) (ek : PackEvidenceKind),
      ek ∈ pack.evidenceKinds ∧ ek.declaredLevel = EvidenceLevel.l3 := by
  let leanBackend : RegisteredBackend := { backendId := 1, coreCap := .l3 }
  let ek : PackEvidenceKind := { kindId := 10, backendId := 1, declaredLevel := .l3 }
  let pack : DomainPack := { capOverrides := [], evidenceKinds := [ek], gates := [], extFields := [] }
  exact ⟨[leanBackend], pack, ek, List.Mem.head [], rfl⟩

theorem packLoaderRejectL3EvidenceKind_drop_mem :
    ∃ (backends : List RegisteredBackend) (pack : DomainPack) (ek : PackEvidenceKind),
      ek.declaredLevel = EvidenceLevel.l3 ∧
      ¬ (ek ∈ pack.evidenceKinds) ∧
      ¬ (validateDomainPack backends pack = false) := by
  let leanBackend : RegisteredBackend := { backendId := 1, coreCap := .l3 }
  let ek : PackEvidenceKind := { kindId := 10, backendId := 1, declaredLevel := .l3 }
  let pack : DomainPack := { capOverrides := [], evidenceKinds := [], gates := [], extFields := [] }
  exact ⟨[leanBackend], pack, ek, rfl, (fun h ↦ by cases h), (fun h ↦ Bool.noConfusion h)⟩

theorem packLoaderRejectL3EvidenceKind_drop_l3 :
    ∃ (backends : List RegisteredBackend) (pack : DomainPack) (ek : PackEvidenceKind),
      ek ∈ pack.evidenceKinds ∧
      ¬ (ek.declaredLevel = EvidenceLevel.l3) ∧
      ¬ (validateDomainPack backends pack = false) := by
  let l2Backend : RegisteredBackend := { backendId := 2, coreCap := .l2 }
  let ek : PackEvidenceKind := { kindId := 11, backendId := 2, declaredLevel := .l2 }
  let pack : DomainPack := { capOverrides := [], evidenceKinds := [ek], gates := [], extFields := [] }
  exact ⟨[l2Backend], pack, ek, List.Mem.head [], (fun h ↦ by cases h), (fun h ↦ Bool.noConfusion h)⟩

/-! ## Theorem 3 (`Q10-04`): `packLoaderRejectBackendCapRaise` -/

/-- Q10-04: The pack loader strictly rejects any domain pack whose `backend_cap_overrides`
    attempts to raise a core Backend's assurance cap above its core Q02 ceiling. -/
theorem packLoaderRejectBackendCapRaise
    (backends : List RegisteredBackend)
    (pack : DomainPack)
    (ov : PackCapOverride)
    (b : RegisteredBackend)
    (h_mem : ov ∈ pack.capOverrides)
    (h_lookup : lookupCoreBackend backends ov.backendId = some b)
    (h_raise : levelLe ov.requestedCap b.coreCap = false) :
    validateDomainPack backends pack = false := by
  have h_bad : validateCapOverride backends ov = false := by
    simp only [validateCapOverride, h_lookup, h_raise]
  have h_all_false := listAll_false_of_mem _ h_mem h_bad
  simp only [validateDomainPack, h_all_false, Bool.false_and]

theorem packLoaderRejectBackendCapRaise_witness :
    ∃ (backends : List RegisteredBackend) (pack : DomainPack) (ov : PackCapOverride)
      (b : RegisteredBackend),
      ov ∈ pack.capOverrides ∧
      lookupCoreBackend backends ov.backendId = some b ∧
      levelLe ov.requestedCap b.coreCap = false := by
  let b : RegisteredBackend := { backendId := 3, coreCap := .l1 }
  let ov : PackCapOverride := { backendId := 3, requestedCap := .l2 }
  let pack : DomainPack := { capOverrides := [ov], evidenceKinds := [], gates := [], extFields := [] }
  exact ⟨[b], pack, ov, b, List.Mem.head [], rfl, rfl⟩

theorem packLoaderRejectBackendCapRaise_drop_mem :
    ∃ (backends : List RegisteredBackend) (pack : DomainPack) (ov : PackCapOverride)
      (b : RegisteredBackend),
      lookupCoreBackend backends ov.backendId = some b ∧
      levelLe ov.requestedCap b.coreCap = false ∧
      ¬ (ov ∈ pack.capOverrides) ∧
      ¬ (validateDomainPack backends pack = false) := by
  let b : RegisteredBackend := { backendId := 3, coreCap := .l1 }
  let ov : PackCapOverride := { backendId := 3, requestedCap := .l2 }
  let pack : DomainPack := { capOverrides := [], evidenceKinds := [], gates := [], extFields := [] }
  exact ⟨[b], pack, ov, b, rfl, rfl, (fun h ↦ by cases h), (fun h ↦ Bool.noConfusion h)⟩

theorem packLoaderRejectBackendCapRaise_drop_lookup :
    ∃ (backends : List RegisteredBackend) (pack : DomainPack) (ov : PackCapOverride)
      (b : RegisteredBackend),
      ov ∈ pack.capOverrides ∧
      levelLe ov.requestedCap b.coreCap = false ∧
      ¬ (lookupCoreBackend backends ov.backendId = some b) ∧
      ¬ (validateDomainPack backends pack = false) := by
  let actualB : RegisteredBackend := { backendId := 3, coreCap := .l2 }
  let wrongB : RegisteredBackend := { backendId := 3, coreCap := .l1 }
  let ov : PackCapOverride := { backendId := 3, requestedCap := .l2 }
  let pack : DomainPack := { capOverrides := [ov], evidenceKinds := [], gates := [], extFields := [] }
  refine ⟨[actualB], pack, ov, wrongB, List.Mem.head [], rfl, ?_, fun h ↦ Bool.noConfusion h⟩
  intro h
  have h_eq := Option.some.inj h
  have h_cap : actualB.coreCap = wrongB.coreCap := congrArg RegisteredBackend.coreCap h_eq
  cases h_cap

theorem packLoaderRejectBackendCapRaise_drop_raise :
    ∃ (backends : List RegisteredBackend) (pack : DomainPack) (ov : PackCapOverride)
      (b : RegisteredBackend),
      ov ∈ pack.capOverrides ∧
      lookupCoreBackend backends ov.backendId = some b ∧
      ¬ (levelLe ov.requestedCap b.coreCap = false) ∧
      ¬ (validateDomainPack backends pack = false) := by
  let b : RegisteredBackend := { backendId := 3, coreCap := .l2 }
  let ov : PackCapOverride := { backendId := 3, requestedCap := .l1 }
  let pack : DomainPack := { capOverrides := [ov], evidenceKinds := [], gates := [], extFields := [] }
  exact ⟨[b], pack, ov, b, List.Mem.head [], rfl, fun h ↦ Bool.noConfusion h, fun h ↦ Bool.noConfusion h⟩

/-! ## Theorem 4 (`Q10-05`): `packLoaderRejectFloorAboveCap` -/

/-- Q10-05: The pack loader strictly rejects any domain pack gate whose `lattice_floor`
    exceeds its mapped core Backend's effective assurance cap. -/
theorem packLoaderRejectFloorAboveCap
    (backends : List RegisteredBackend)
    (pack : DomainPack)
    (g : PackGate)
    (cap : EvidenceLevel)
    (h_mem : g ∈ pack.gates)
    (h_cap : effectiveBackendCap backends pack.capOverrides g.backendId = some cap)
    (h_above : levelLe g.latticeFloor cap = false) :
    validateDomainPack backends pack = false := by
  have h_bad : validatePackGate backends pack.capOverrides g = false := by
    simp only [validatePackGate, h_cap, h_above]
  have h_all_false := listAll_false_of_mem _ h_mem h_bad
  simp only [validateDomainPack, h_all_false, Bool.and_false]

theorem packLoaderRejectFloorAboveCap_witness :
    ∃ (backends : List RegisteredBackend) (pack : DomainPack) (g : PackGate)
      (cap : EvidenceLevel),
      g ∈ pack.gates ∧
      effectiveBackendCap backends pack.capOverrides g.backendId = some cap ∧
      levelLe g.latticeFloor cap = false := by
  let b : RegisteredBackend := { backendId := 4, coreCap := .l1 }
  let g : PackGate := { gateId := 1, backendId := 4, latticeFloor := .l2 }
  let pack : DomainPack := { capOverrides := [], evidenceKinds := [], gates := [g], extFields := [] }
  exact ⟨[b], pack, g, .l1, List.Mem.head [], rfl, rfl⟩

theorem packLoaderRejectFloorAboveCap_drop_mem :
    ∃ (backends : List RegisteredBackend) (pack : DomainPack) (g : PackGate)
      (cap : EvidenceLevel),
      effectiveBackendCap backends pack.capOverrides g.backendId = some cap ∧
      levelLe g.latticeFloor cap = false ∧
      ¬ (g ∈ pack.gates) ∧
      ¬ (validateDomainPack backends pack = false) := by
  let b : RegisteredBackend := { backendId := 4, coreCap := .l1 }
  let g : PackGate := { gateId := 1, backendId := 4, latticeFloor := .l2 }
  let pack : DomainPack := { capOverrides := [], evidenceKinds := [], gates := [], extFields := [] }
  exact ⟨[b], pack, g, .l1, rfl, rfl, (fun h ↦ by cases h), (fun h ↦ Bool.noConfusion h)⟩

theorem packLoaderRejectFloorAboveCap_drop_cap :
    ∃ (backends : List RegisteredBackend) (pack : DomainPack) (g : PackGate)
      (cap : EvidenceLevel),
      g ∈ pack.gates ∧
      levelLe g.latticeFloor cap = false ∧
      ¬ (effectiveBackendCap backends pack.capOverrides g.backendId = some cap) ∧
      ¬ (validateDomainPack backends pack = false) := by
  let b : RegisteredBackend := { backendId := 4, coreCap := .l2 }
  let g : PackGate := { gateId := 1, backendId := 4, latticeFloor := .l2 }
  let pack : DomainPack := { capOverrides := [], evidenceKinds := [], gates := [g], extFields := [] }
  refine ⟨[b], pack, g, .l1, List.Mem.head [], rfl, ?_, fun h ↦ Bool.noConfusion h⟩
  intro h
  have h_eq := Option.some.inj h
  cases h_eq

theorem packLoaderRejectFloorAboveCap_drop_above :
    ∃ (backends : List RegisteredBackend) (pack : DomainPack) (g : PackGate)
      (cap : EvidenceLevel),
      g ∈ pack.gates ∧
      effectiveBackendCap backends pack.capOverrides g.backendId = some cap ∧
      ¬ (levelLe g.latticeFloor cap = false) ∧
      ¬ (validateDomainPack backends pack = false) := by
  let b : RegisteredBackend := { backendId := 4, coreCap := .l2 }
  let g : PackGate := { gateId := 1, backendId := 4, latticeFloor := .l1 }
  let pack : DomainPack := { capOverrides := [], evidenceKinds := [], gates := [g], extFields := [] }
  exact ⟨[b], pack, g, .l2, List.Mem.head [], rfl, fun h ↦ Bool.noConfusion h, fun h ↦ Bool.noConfusion h⟩

/-! ## Theorem 5 (`Q10-10`): `marsCheckerRejectUnregisteredExtField` -/

/-- Q10-10: The MARS checker strictly rejects any `x-*` extension field that is neither
    defined in the core MARS grammar nor registered (with valid type and checking effect)
    by a loaded `silverfire-domain-pack/1`. -/
theorem marsCheckerRejectUnregisteredExtField
    (coreFields : List Nat)
    (packs : List DomainPack)
    (fid : Nat)
    (h_not_core : isCoreExtField coreFields fid = false)
    (h_not_pack : isRegisteredPackExtField packs fid = false) :
    checkExtFieldAdmissible coreFields packs fid = false := by
  simp only [checkExtFieldAdmissible, h_not_core, h_not_pack, Bool.false_or]

/-- Q10-10 soundness characterization: an accepted `x-*` field MUST be either defined in the
    core grammar or explicitly registered with both type and checking effect by a loaded pack. -/
theorem marsCheckerExtFieldAdmissible_iff
    (coreFields : List Nat)
    (packs : List DomainPack)
    (fid : Nat) :
    checkExtFieldAdmissible coreFields packs fid = true ↔
      (isCoreExtField coreFields fid = true ∨
        ∃ p ef,
          p ∈ packs ∧
          ef ∈ p.extFields ∧
          natEq ef.fieldId fid = true ∧
          ef.hasValidType = true ∧
          ef.hasValidEffect = true) := by
  unfold checkExtFieldAdmissible isRegisteredPackExtField
  simp only [Bool.or_eq_true]
  constructor
  · intro h
    cases h with
    | inl hc => exact Or.inl hc
    | inr hp =>
      rcases listAny_exists _ packs hp with ⟨p, hp_mem, hef_any⟩
      rcases listAny_exists _ p.extFields hef_any with ⟨ef, hef_mem, hef_ok⟩
      simp only [Bool.and_eq_true] at hef_ok
      exact Or.inr ⟨p, ef, hp_mem, hef_mem, hef_ok.1.1, hef_ok.1.2, hef_ok.2⟩
  · intro h
    rcases h with hc | ⟨p, ef, hp_mem, hef_mem, hid, hty, heff⟩
    · exact Or.inl hc
    · refine Or.inr (listAny_of_mem _ hp_mem ?_)
      refine listAny_of_mem _ hef_mem ?_
      simp only [hid, hty, heff, Bool.and_self]

theorem marsCheckerRejectUnregisteredExtField_witness :
    ∃ (coreFields : List Nat) (packs : List DomainPack) (fid : Nat),
      isCoreExtField coreFields fid = false ∧
      isRegisteredPackExtField packs fid = false :=
  ⟨[1, 2], [], 99, rfl, rfl⟩

theorem marsCheckerRejectUnregisteredExtField_drop_not_core :
    ∃ (coreFields : List Nat) (packs : List DomainPack) (fid : Nat),
      isRegisteredPackExtField packs fid = false ∧
      ¬ (isCoreExtField coreFields fid = false) ∧
      ¬ (checkExtFieldAdmissible coreFields packs fid = false) :=
  ⟨[1, 2], [], 1, rfl, fun h ↦ Bool.noConfusion h, fun h ↦ Bool.noConfusion h⟩

theorem marsCheckerRejectUnregisteredExtField_drop_not_pack :
    ∃ (coreFields : List Nat) (packs : List DomainPack) (fid : Nat),
      isCoreExtField coreFields fid = false ∧
      ¬ (isRegisteredPackExtField packs fid = false) ∧
      ¬ (checkExtFieldAdmissible coreFields packs fid = false) := by
  let ef : PackExtField := { fieldId := 11, hasValidType := true, hasValidEffect := true }
  let pack : DomainPack := { capOverrides := [], evidenceKinds := [], gates := [], extFields := [ef] }
  exact ⟨[1, 2], [pack], 11, rfl, fun h ↦ Bool.noConfusion h, fun h ↦ Bool.noConfusion h⟩

end DomainPacksProofs
