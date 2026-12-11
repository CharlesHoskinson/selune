module

public import Quint

/-!
  Machine-checked Lean 4.35.0 + Veil 2.0 proof of ALL safety invariants of
  `spec/jenevelle_v4/atomic_publication.qnt` (`atomic_publication`, SWB4-242/SWB4-246):
    - `inv_no_partial_active`
    - `inv_single_step_advance`
    - `inv_all`

  Zero `sorry`, zero SMT trust — audited on Lean's standard axioms alone.
-/

quint_module "atomic_publication.qnt" (main := atomic_publication) (invariants := [
  inv_no_partial_active,
  inv_single_step_advance,
  inv_all
])

#gen_steps

private def Inv (st : State FieldAbstractType) : Prop :=
  st.s.activeBytesVerified = true ∧
  (st.s.lastStepDelta = 0 ∨ st.s.lastStepDelta = 1) ∧
  (0 ≤ st.s.activeRev ∧ st.s.activeRev ≤ 4) ∧
  st.s.stagedRev ≤ 4

private theorem inv_init {th : Theory} {st : State FieldAbstractType}
    (h : Initial th st) : Inv st := by
  cases h
  dsimp [Inv]
  grind

private theorem inv_step {th : Theory} {st st' : State FieldAbstractType}
    (h : Inv st) (hs : Step th st st') : Inv st' := by
  rcases h with ⟨h1, h2, ⟨h3a, h3b⟩, h4⟩
  cases hs <;> dsimp [Inv, defect] at * <;> grind

private theorem inv_reachable (th : Theory) (st : State FieldAbstractType)
    (hr : relationalTransitionSystem.reachable th st) : Inv st :=
  reachable_induction
    (P := fun _ s => Inv s)
    (fun _ _ _ hi => inv_init hi)
    (fun _ _ _ _ hP hst => inv_step hP hst) th st hr

theorem inv_no_partial_active_holds : holds% inv_no_partial_active := by
  intro th st hr
  rcases inv_reachable th st hr with ⟨h1, _, _, _⟩
  dsimp [inv_no_partial_active, FieldRepresentation.get, getFrom]
  grind

theorem inv_single_step_advance_holds : holds% inv_single_step_advance := by
  intro th st hr
  rcases inv_reachable th st hr with ⟨_, h2, ⟨h3a, h3b⟩, _⟩
  dsimp [inv_single_step_advance, FieldRepresentation.get, getFrom]
  grind

theorem inv_all_holds : holds% inv_all := by
  intro th st hr
  exact ⟨inv_no_partial_active_holds th st hr, inv_single_step_advance_holds th st hr⟩

end atomic_publication
