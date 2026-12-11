module

public import Quint

/-!
  Machine-checked Lean 4.35.0 + Veil 2.0 proof of ALL safety invariants of
  `spec/jenevelle_v4/glb_accessor.qnt` (`glb_accessor`, SWB4-041/SWB4-042):
    - `inv_valid_envelope`
    - `inv_accessor_within_view`
    - `inv_accessor_aligned`
    - `inv_all`

  Zero `sorry`, zero SMT trust — audited on Lean's standard axioms alone.
-/

quint_module "glb_accessor.qnt" (main := glb_accessor) (invariants := [
  inv_valid_envelope,
  inv_accessor_within_view,
  inv_accessor_aligned,
  inv_all
])

#gen_steps

private def Inv (st : State FieldAbstractType) : Prop :=
  st.s.viewByteLen = VIEW_LEN ∧
  (st.s.admittedHeader = true → (st.s.headerValid = true ∧ st.s.chunksValid = true)) ∧
  (0 ≤ st.s.admittedSpanEnd ∧ st.s.admittedSpanEnd ≤ st.s.viewByteLen) ∧
  st.s.admittedStrideAligned = true

private theorem inv_init {th : Theory} {st : State FieldAbstractType}
    (h : Initial th st) : Inv st := by
  cases h
  dsimp [Inv, VIEW_LEN]
  grind

private theorem inv_step {th : Theory} {st st' : State FieldAbstractType}
    (h : Inv st) (hs : Step th st st') : Inv st' := by
  rcases h with ⟨h0, h1, ⟨h2a, h2b⟩, h3⟩
  have hmod : Quint.Int.mod 18 4 ≠ 0 := by decide
  cases hs <;> dsimp [Inv, defect, VIEW_LEN, spanFits] at * <;> grind

private theorem inv_reachable (th : Theory) (st : State FieldAbstractType)
    (hr : relationalTransitionSystem.reachable th st) : Inv st :=
  reachable_induction
    (P := fun _ s => Inv s)
    (fun _ _ _ hi => inv_init hi)
    (fun _ _ _ _ hP hst => inv_step hP hst) th st hr

theorem inv_valid_envelope_holds : holds% inv_valid_envelope := by
  intro th st hr
  rcases inv_reachable th st hr with ⟨_, h1, _, _⟩
  dsimp [inv_valid_envelope, FieldRepresentation.get, getFrom]
  grind

theorem inv_accessor_within_view_holds : holds% inv_accessor_within_view := by
  intro th st hr
  rcases inv_reachable th st hr with ⟨_, _, ⟨h2a, h2b⟩, _⟩
  dsimp [inv_accessor_within_view, FieldRepresentation.get, getFrom]
  grind

theorem inv_accessor_aligned_holds : holds% inv_accessor_aligned := by
  intro th st hr
  rcases inv_reachable th st hr with ⟨_, _, _, h3⟩
  dsimp [inv_accessor_aligned, FieldRepresentation.get, getFrom]
  grind

theorem inv_all_holds : holds% inv_all := by
  intro th st hr
  exact ⟨⟨inv_valid_envelope_holds th st hr, inv_accessor_within_view_holds th st hr⟩,
    inv_accessor_aligned_holds th st hr⟩

end glb_accessor
