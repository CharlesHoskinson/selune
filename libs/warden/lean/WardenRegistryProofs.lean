/-
  Selune Warden Lean 4.36.0 Kernel Proofs for Q09-02 (`libs/warden/lean/WardenRegistryProofs.lean`).

  Faithfully models Warden check registration (core vs domain-pack vs overlay),
  pack/check disable and overlay actions, and authoritative registry-backed handler
  resolution matching `libs/warden/q09_registry.mbt` and `libs/warden/proofs/kernel.mbt`.

  Parametric over any decidable check-ID type `CheckId` and pack-tag type `PackTag`
  (covering `String`, `Nat`, or finite enums) so the core theorems require:
    - ZERO `sorry`
    - ZERO `native_decide`
    - ZERO custom axioms (and ZERO runtime `extern`/`unsafe` trust under `MarsAudit`!)
    - Positive non-vacuity witness (`registryProtectsCoreChecks_witness`)
    - Premise-drop counterexamples (`registryProtectsCoreChecks_drop`,
      `registryProtectsCoreChecks_drop_wf`, `registryProtectsCoreChecks_drop_not_dis`)
-/

namespace WardenRegistryProofs

/-- Classification of check packs in `WardenCheckRegistry`. -/
inductive PackKind (PackTag : Type) where
  | core
  | domainPack (tag : PackTag)
  | overlay (tag : PackTag)

/-- Registered check definition mirroring `CheckDefinitionRecord` in `q09_registry.mbt`. -/
structure CheckDef (CheckId PackTag : Type) where
  id : CheckId
  pack : PackKind PackTag
  isCore : Bool
  isOptional : Bool
  hasNativeHandler : Bool

/-- Well-formedness invariant enforced on every core check registered in `WardenCheckRegistry`. -/
def WellFormedCheck {CheckId PackTag : Type} (d : CheckDef CheckId PackTag) : Prop :=
  d.isCore = true →
    d.pack = PackKind.core ∧ d.isOptional = false ∧ d.hasNativeHandler = true

/-- Registry state: ordered list of registered check definitions. -/
abbrev Registry (CheckId PackTag : Type) := List (CheckDef CheckId PackTag)

/-- Lookup a registered check definition by identifier. -/
def lookupCheck {CheckId PackTag : Type} [DecidableEq CheckId]
    (reg : Registry CheckId PackTag) (id : CheckId) : Option (CheckDef CheckId PackTag) :=
  match reg with
  | [] => none
  | d :: rest =>
    match decEq d.id id with
    | isTrue _ => some d
    | isFalse _ => lookupCheck rest id

/-- Authoritative registry-backed handler resolution (`W2-07`, `Q09-06`):
    returns `true` iff `id` is registered with a native handler, ignoring caller flags. -/
def hasAuthoritativeNativeHandler {CheckId PackTag : Type} [DecidableEq CheckId]
    (reg : Registry CheckId PackTag) (id : CheckId) : Bool :=
  match lookupCheck reg id with
  | some d => d.hasNativeHandler
  | none => false

/-- Registry-backed handler resolution entry point: strictly ignores caller-supplied `claimedNative`. -/
def resolveHandler {CheckId PackTag : Type} [DecidableEq CheckId]
    (reg : Registry CheckId PackTag) (id : CheckId) (_claimedNative : Bool) : Bool :=
  hasAuthoritativeNativeHandler reg id

/-- Pack/overlay actions that may be attempted during tick configuration or validation. -/
inductive PackAction (CheckId PackTag : Type) where
  | disablePack (tag : PackTag)
  | disableCheck (tag : PackTag) (checkId : CheckId) (hasReason : Bool)
  | overlayOverride (checkId : CheckId) (claimedNative : Bool)

/-- Whether a pack tag matches a non-core pack kind. -/
def packMatchesTag {PackTag : Type} [DecidableEq PackTag]
    (pk : PackKind PackTag) (tag : PackTag) : Bool :=
  match pk with
  | PackKind.core => false
  | PackKind.domainPack t =>
    match decEq t tag with
    | isTrue _ => true
    | isFalse _ => false
  | PackKind.overlay t =>
    match decEq t tag with
    | isTrue _ => true
    | isFalse _ => false

/-- Mirrors `@wproofs.q09_pack_can_disable_check` (`libs/warden/proofs/kernel.mbt`):
    core checks are strictly immune; non-core checks require owning pack and `isOptional = true`. -/
def packCanDisableCheck {CheckId PackTag : Type} [DecidableEq PackTag]
    (d : CheckDef CheckId PackTag) (tag : PackTag) : Bool :=
  match d.isCore with
  | true => false
  | false => packMatchesTag d.pack tag && d.isOptional

/-- Collect IDs of non-core checks belonging to `tag` for `disablePack`. -/
def collectPackDisableIds {CheckId PackTag : Type} [DecidableEq PackTag]
    (reg : Registry CheckId PackTag) (tag : PackTag) : List CheckId :=
  match reg with
  | [] => []
  | d :: rest =>
    match d.isCore with
    | true => collectPackDisableIds rest tag
    | false =>
      match packMatchesTag d.pack tag with
      | true => d.id :: collectPackDisableIds rest tag
      | false => collectPackDisableIds rest tag

/-- Pure membership check on `List CheckId` (zero runtime `extern` dependencies). -/
def memBool {CheckId : Type} [DecidableEq CheckId] (xs : List CheckId) (id : CheckId) : Bool :=
  match xs with
  | [] => false
  | y :: ys =>
    match decEq y id with
    | isTrue _ => true
    | isFalse _ => memBool ys id

/-- Pure list append (zero runtime `extern` dependencies under `MarsAudit`). -/
def listAppend {α : Type} : List α → List α → List α
  | [], ys => ys
  | x :: xs, ys => x :: listAppend xs ys

/-- Pure contradiction from `false = true` without invoking `Bool.noConfusion` (`Nat.beq`). -/
private theorem false_ne_true (h : false = true) : False :=
  Eq.rec (motive := fun b _ ↦ match b with | false => True | true => False) True.intro h

/-- Pure injectivity of `Option.some` without invoking `Option.noConfusion` (`Nat.beq`). -/
private theorem some_inj {α : Type} {a b : α} (h : some a = some b) : a = b :=
  congrArg (fun o ↦ match o with | some x => x | none => a) h

/-- Pure membership predicate for `List` (zero runtime `extern` dependencies under `MarsAudit`). -/
def InList {α : Type} (a : α) : List α → Prop
  | [] => False
  | x :: xs => a = x ∨ InList a xs

/-- Apply a single pack or overlay action to `(reg, disabled)`.
    Registry definitions are immutable and core checks can never be added to `disabled`. -/
def applyAction {CheckId PackTag : Type} [DecidableEq CheckId] [DecidableEq PackTag]
    (reg : Registry CheckId PackTag) (disabled : List CheckId)
    (act : PackAction CheckId PackTag) : Registry CheckId PackTag × List CheckId :=
  match act with
  | PackAction.disablePack tag =>
    (reg, listAppend (collectPackDisableIds reg tag) disabled)
  | PackAction.disableCheck tag checkId hasReason =>
    match hasReason with
    | false => (reg, disabled)
    | true =>
      match lookupCheck reg checkId with
      | some d =>
        match packCanDisableCheck d tag with
        | true => (reg, checkId :: disabled)
        | false => (reg, disabled)
      | none => (reg, disabled)
  | PackAction.overlayOverride _checkId _claimedNative =>
    (reg, disabled)

/-- Apply an arbitrary finite sequence of pack and overlay actions. -/
def applyActions {CheckId PackTag : Type} [DecidableEq CheckId] [DecidableEq PackTag]
    (reg : Registry CheckId PackTag) (disabled : List CheckId) :
    List (PackAction CheckId PackTag) → Registry CheckId PackTag × List CheckId
  | [] => (reg, disabled)
  | act :: rest =>
    let next := applyAction reg disabled act
    applyActions next.1 next.2 rest

/-- Whether check `id` is active (registered and not in `disabled`). -/
def isActive {CheckId PackTag : Type} [DecidableEq CheckId]
    (reg : Registry CheckId PackTag) (disabled : List CheckId) (id : CheckId) : Bool :=
  match lookupCheck reg id with
  | some _ => !(memBool disabled id)
  | none => false

/-- Registry-backed overlay validation (`W2-07`, `Q09-06`): rejects any spoofed `claimedNative`
    flag that disagrees with `hasAuthoritativeNativeHandler reg id`. -/
def validateOverlayClaim {CheckId PackTag : Type} [DecidableEq CheckId]
    (reg : Registry CheckId PackTag) (id : CheckId) (claimedNative : Bool) : Bool :=
  match lookupCheck reg id with
  | none => false
  | some d =>
    match d.hasNativeHandler with
    | true => claimedNative
    | false =>
      match claimedNative with
      | true => false
      | false => true

private theorem not_mem_collectPackDisableIds_of_core
    {CheckId PackTag : Type} [DecidableEq PackTag]
    (reg : Registry CheckId PackTag) (id : CheckId) (tag : PackTag)
    (h_uniq : ∀ d', InList d' reg → d'.id = id → d'.isCore = true) :
    ¬ InList id (collectPackDisableIds reg tag) := by
  induction reg with
  | nil => intro h; exact h
  | cons x xs ih =>
    have h_xs : ∀ d', InList d' xs → d'.id = id → d'.isCore = true := fun d' hd' hid ↦
      h_uniq d' (Or.inr hd') hid
    have ih_xs := ih h_xs
    unfold collectPackDisableIds
    cases hxcore : x.isCore
    · cases hmatch : packMatchesTag x.pack tag
      · exact ih_xs
      · intro hmem
        cases hmem with
        | inl heq =>
          have htrue : x.isCore = true := h_uniq x (Or.inl rfl) heq.symm
          rw [hxcore] at htrue
          exact false_ne_true htrue
        | inr htail =>
          exact ih_xs htail
    · exact ih_xs

private theorem not_mem_listAppend
    {α : Type} {a : α} {xs ys : List α} (hx : ¬ InList a xs) (hy : ¬ InList a ys) :
    ¬ InList a (listAppend xs ys) := by
  induction xs with
  | nil => exact hy
  | cons z zs ih =>
    intro hmem
    cases hmem with
    | inl heq => exact hx (Or.inl heq)
    | inr htail => exact ih (fun hz ↦ hx (Or.inr hz)) htail

private theorem applyAction_preserves_reg
    {CheckId PackTag : Type} [DecidableEq CheckId] [DecidableEq PackTag]
    (reg : Registry CheckId PackTag) (disabled : List CheckId)
    (act : PackAction CheckId PackTag) :
    (applyAction reg disabled act).1 = reg := by
  cases act with
  | disablePack _ => rfl
  | disableCheck tag checkId hasReason =>
    cases hasReason
    · rfl
    · unfold applyAction
      dsimp only
      cases lookupCheck reg checkId with
      | none => rfl
      | some d =>
        dsimp only
        cases packCanDisableCheck d tag <;> rfl
  | overlayOverride _ _ => rfl

private theorem applyAction_preserves_core_not_disabled
    {CheckId PackTag : Type} [DecidableEq CheckId] [DecidableEq PackTag]
    (reg : Registry CheckId PackTag) (disabled : List CheckId)
    (act : PackAction CheckId PackTag)
    (id : CheckId) (d : CheckDef CheckId PackTag)
    (h_lookup : lookupCheck reg id = some d)
    (h_core : d.isCore = true)
    (h_uniq : ∀ d', InList d' reg → d'.id = id → d'.isCore = true)
    (h_not_dis : ¬ InList id disabled) :
    ¬ InList id (applyAction reg disabled act).2 := by
  cases act with
  | disablePack tag =>
    exact not_mem_listAppend
      (not_mem_collectPackDisableIds_of_core reg id tag h_uniq)
      h_not_dis
  | disableCheck tag checkId hasReason =>
    cases hasReason
    · exact h_not_dis
    · unfold applyAction
      dsimp only
      cases hlu : lookupCheck reg checkId with
      | none => exact h_not_dis
      | some d' =>
        dsimp only
        cases hcan : packCanDisableCheck d' tag
        · exact h_not_dis
        · intro hmem
          cases hmem with
          | inl heq =>
            subst heq
            rw [h_lookup] at hlu
            have hdd : d = d' := some_inj hlu
            subst hdd
            unfold packCanDisableCheck at hcan
            rw [h_core] at hcan
            exact false_ne_true hcan
          | inr htail =>
            exact h_not_dis htail
  | overlayOverride _ _ =>
    exact h_not_dis

private theorem applyActions_preserves_reg_and_core_not_disabled
    {CheckId PackTag : Type} [DecidableEq CheckId] [DecidableEq PackTag]
    (reg : Registry CheckId PackTag) (disabled : List CheckId)
    (acts : List (PackAction CheckId PackTag))
    (id : CheckId) (d : CheckDef CheckId PackTag)
    (h_lookup : lookupCheck reg id = some d)
    (h_core : d.isCore = true)
    (h_uniq : ∀ d', InList d' reg → d'.id = id → d'.isCore = true)
    (h_not_dis : ¬ InList id disabled) :
    (applyActions reg disabled acts).1 = reg ∧ ¬ InList id (applyActions reg disabled acts).2 := by
  induction acts generalizing disabled with
  | nil => exact ⟨rfl, h_not_dis⟩
  | cons act rest ih =>
    simp only [applyActions]
    have hreg : (applyAction reg disabled act).1 = reg := applyAction_preserves_reg reg disabled act
    have hnd : ¬ InList id (applyAction reg disabled act).2 :=
      applyAction_preserves_core_not_disabled reg disabled act id d h_lookup h_core h_uniq h_not_dis
    rw [hreg]
    exact ih (applyAction reg disabled act).2 hnd

private theorem memBool_eq_false_of_not_mem
    {CheckId : Type} [DecidableEq CheckId] {xs : List CheckId} {id : CheckId}
    (h : ¬ InList id xs) :
    memBool xs id = false := by
  induction xs with
  | nil => rfl
  | cons y ys ih =>
    unfold memBool
    cases decEq y id with
    | isTrue heq =>
      exact False.elim (h (Or.inl heq.symm))
    | isFalse _ =>
      exact ih (fun hmem ↦ h (Or.inr hmem))

/-- Q09-02 Main Theorem: Any registered, well-formed core check (with unique core ID in `reg`)
    cannot be disabled by any sequence of pack or overlay actions, keeps its authoritative native
    registry handler regardless of any caller-supplied boolean flag, and preserves its definition. -/
theorem registryProtectsCoreChecks
    {CheckId PackTag : Type} [DecidableEq CheckId] [DecidableEq PackTag]
    (reg : Registry CheckId PackTag) (disabled : List CheckId)
    (acts : List (PackAction CheckId PackTag))
    (id : CheckId) (d : CheckDef CheckId PackTag) (claimedNative : Bool)
    (h_lookup : lookupCheck reg id = some d)
    (h_core : d.isCore = true)
    (h_wf : WellFormedCheck d)
    (h_uniq : ∀ d', InList d' reg → d'.id = id → d'.isCore = true)
    (h_not_dis : ¬ InList id disabled) :
    let res := applyActions reg disabled acts
    isActive res.1 res.2 id = true ∧
    resolveHandler res.1 id claimedNative = true ∧
    lookupCheck res.1 id = some d := by
  have ⟨hreg, hnd⟩ :=
    applyActions_preserves_reg_and_core_not_disabled reg disabled acts id d h_lookup h_core h_uniq
      h_not_dis
  have hnative : d.hasNativeHandler = true := (h_wf h_core).2.2
  dsimp only
  rw [hreg]
  refine ⟨?_, ?_, h_lookup⟩
  · unfold isActive
    rw [h_lookup, memBool_eq_false_of_not_mem hnd]
    rfl
  · unfold resolveHandler hasAuthoritativeNativeHandler
    rw [h_lookup]
    exact hnative

/-- Finite concrete check identifiers mirroring `WD-ATTR-001`, `WD-API-001`, `WD-SF-001`,
    and an ill-formed test check `WD-BAD-CORE`. -/
inductive SampleCheckId where
  | wdAttr001
  | wdApi001
  | wdSf001
  | wdBadCore
  deriving DecidableEq

/-- Finite concrete domain/overlay pack tags mirroring `"crypto"` and `"silverfire"`. -/
inductive SamplePackTag where
  | crypto
  | silverfire
  deriving DecidableEq

def coreAttrDef : CheckDef SampleCheckId SamplePackTag :=
  { id := SampleCheckId.wdAttr001, pack := PackKind.core, isCore := true, isOptional := false,
    hasNativeHandler := true }

def optionalCryptoDef : CheckDef SampleCheckId SamplePackTag :=
  { id := SampleCheckId.wdApi001, pack := PackKind.domainPack SamplePackTag.crypto,
    isCore := false, isOptional := true, hasNativeHandler := true }

def unbackedOverlayDef : CheckDef SampleCheckId SamplePackTag :=
  { id := SampleCheckId.wdSf001, pack := PackKind.overlay SamplePackTag.silverfire,
    isCore := false, isOptional := true, hasNativeHandler := false }

def sampleRegistry : Registry SampleCheckId SamplePackTag :=
  [coreAttrDef, optionalCryptoDef, unbackedOverlayDef]

/-- Positive non-vacuity witness for `registryProtectsCoreChecks`:
    all hypotheses are jointly satisfiable under hostile pack/overlay actions. -/
theorem registryProtectsCoreChecks_witness :
    ∃ (reg : Registry SampleCheckId SamplePackTag) (disabled : List SampleCheckId)
      (_acts : List (PackAction SampleCheckId SamplePackTag))
      (id : SampleCheckId) (d : CheckDef SampleCheckId SamplePackTag) (_claimedNative : Bool),
      lookupCheck reg id = some d ∧
      d.isCore = true ∧
      WellFormedCheck d ∧
      (∀ d', InList d' reg → d'.id = id → d'.isCore = true) ∧
      ¬ InList id disabled := by
  refine ⟨sampleRegistry, [],
    [PackAction.disablePack SamplePackTag.crypto,
     PackAction.disableCheck SamplePackTag.crypto SampleCheckId.wdAttr001 true,
     PackAction.overlayOverride SampleCheckId.wdAttr001 false],
    SampleCheckId.wdAttr001, coreAttrDef, false, rfl, rfl, ?_, ?_, ?_⟩
  · intro _; exact ⟨rfl, rfl, rfl⟩
  · intro d' hd' hid
    rcases hd' with rfl | rfl | rfl | hfalse
    · rfl
    · cases hid
    · cases hid
    · exact False.elim hfalse
  · intro h; exact h

/-- Premise-drop counterexample (`h_core` dropped):
    when `d.isCore = false`, an optional domain-pack check (`WD-API-001`) CAN be disabled
    by `disableCheck`, so the conclusion fails. -/
theorem registryProtectsCoreChecks_drop :
    ∃ (reg : Registry SampleCheckId SamplePackTag) (disabled : List SampleCheckId)
      (acts : List (PackAction SampleCheckId SamplePackTag))
      (id : SampleCheckId) (d : CheckDef SampleCheckId SamplePackTag) (claimedNative : Bool),
      lookupCheck reg id = some d ∧
      (¬ (d.isCore = true)) ∧
      WellFormedCheck d ∧
      (¬ InList id disabled) ∧
      ¬ (let res := applyActions reg disabled acts
         isActive res.1 res.2 id = true ∧
         resolveHandler res.1 id claimedNative = true ∧
         lookupCheck res.1 id = some d) := by
  refine ⟨sampleRegistry, [],
    [PackAction.disableCheck SamplePackTag.crypto SampleCheckId.wdApi001 true],
    SampleCheckId.wdApi001, optionalCryptoDef, true, rfl, ?_, ?_, ?_, ?_⟩
  · exact false_ne_true
  · intro h; exact False.elim (false_ne_true h)
  · intro h; exact h
  · intro h
    have hact : isActive sampleRegistry [SampleCheckId.wdApi001] SampleCheckId.wdApi001 = true :=
      h.1
    exact false_ne_true hact

/-- Premise-drop counterexample (`h_wf` dropped):
    an ill-formed core check lacking a native handler fails `resolveHandler = true`. -/
theorem registryProtectsCoreChecks_drop_wf :
    ∃ (reg : Registry SampleCheckId SamplePackTag) (disabled : List SampleCheckId)
      (acts : List (PackAction SampleCheckId SamplePackTag))
      (id : SampleCheckId) (d : CheckDef SampleCheckId SamplePackTag) (claimedNative : Bool),
      lookupCheck reg id = some d ∧
      d.isCore = true ∧
      (¬ WellFormedCheck d) ∧
      (∀ d', InList d' reg → d'.id = id → d'.isCore = true) ∧
      (¬ InList id disabled) ∧
      ¬ (let res := applyActions reg disabled acts
         isActive res.1 res.2 id = true ∧
         resolveHandler res.1 id claimedNative = true ∧
         lookupCheck res.1 id = some d) := by
  let badDef : CheckDef SampleCheckId SamplePackTag :=
    { id := SampleCheckId.wdBadCore, pack := PackKind.core, isCore := true, isOptional := false,
      hasNativeHandler := false }
  refine ⟨[badDef], [], [], SampleCheckId.wdBadCore, badDef, true, rfl, rfl, ?_, ?_, ?_, ?_⟩
  · intro hwf
    exact false_ne_true (hwf rfl).2.2
  · intro d' hd' _
    rcases hd' with rfl | hfalse
    · rfl
    · exact False.elim hfalse
  · intro h; exact h
  · intro h
    exact false_ne_true h.2.1

/-- Premise-drop counterexample (`h_not_dis` dropped):
    an initially disabled check does not satisfy `isActive = true`. -/
theorem registryProtectsCoreChecks_drop_not_dis :
    ∃ (reg : Registry SampleCheckId SamplePackTag) (disabled : List SampleCheckId)
      (acts : List (PackAction SampleCheckId SamplePackTag))
      (id : SampleCheckId) (d : CheckDef SampleCheckId SamplePackTag) (claimedNative : Bool),
      lookupCheck reg id = some d ∧
      d.isCore = true ∧
      WellFormedCheck d ∧
      (∀ d', InList d' reg → d'.id = id → d'.isCore = true) ∧
      (¬ (¬ InList id disabled)) ∧
      ¬ (let res := applyActions reg disabled acts
         isActive res.1 res.2 id = true ∧
         resolveHandler res.1 id claimedNative = true ∧
         lookupCheck res.1 id = some d) := by
  refine ⟨sampleRegistry, [SampleCheckId.wdAttr001], [], SampleCheckId.wdAttr001, coreAttrDef, true,
    rfl, rfl, ?_, ?_, ?_, ?_⟩
  · intro _; exact ⟨rfl, rfl, rfl⟩
  · intro d' hd' hid
    rcases hd' with rfl | rfl | rfl | hfalse
    · rfl
    · cases hid
    · cases hid
    · exact False.elim hfalse
  · intro h; exact h (Or.inl rfl)
  · intro h
    exact false_ne_true h.1

/-- W2-07 / Q09-06 companion theorem: an unbacked overlay check (`hasNativeHandler = false`)
    cannot spoof a native handler via caller-supplied `claimedNative = true`. -/
theorem overlayCannotSpoofNativeHandler
    {CheckId PackTag : Type} [DecidableEq CheckId]
    (reg : Registry CheckId PackTag) (id : CheckId) (d : CheckDef CheckId PackTag)
    (h_lookup : lookupCheck reg id = some d)
    (h_unbacked : d.hasNativeHandler = false) :
    resolveHandler reg id true = false ∧ validateOverlayClaim reg id true = false := by
  simp [resolveHandler, hasAuthoritativeNativeHandler, validateOverlayClaim, h_lookup,
    h_unbacked]

end WardenRegistryProofs
