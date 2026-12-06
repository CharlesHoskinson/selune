module

public import Quint

/-!
  Machine-checked Lean 4.35.0 + Veil 2.0 proof of ALL safety invariants of
  `spec/jenevelle_v4/animation_transition.qnt` (`animation_transition`, SWB4-004):
    - `inv_guarded_start`
    - `inv_blend_schedule`
    - `inv_all`

  Zero `sorry`, zero SMT trust — audited on Lean's standard axioms alone.
-/

quint_module "animation_transition.qnt" (main := animation_transition) (invariants := [
  inv_guarded_start,
  inv_blend_schedule,
  inv_all
])

#gen_steps

private def Inv (st : State FieldAbstractType) : Prop :=
  ((st.s.blending = true ∨ st.s.activeClip = 1) → st.s.startedWithGuard = true) ∧
  (0 ≤ st.s.blendStep ∧ st.s.blendStep ≤ BLEND_STEPS) ∧
  (st.s.activeClip = 1 → st.s.reachedFullSchedule = true)

private theorem inv_init {th : Theory} {st : State FieldAbstractType}
    (h : Initial th st) : Inv st := by
  cases h
  dsimp [Inv, BLEND_STEPS]
  grind

private theorem inv_step {th : Theory} {st st' : State FieldAbstractType}
    (h : Inv st) (hs : Step th st st') : Inv st' := by
  rcases h with ⟨h1, ⟨h2a, h2b⟩, h3⟩
  cases hs <;> dsimp [Inv, defect, BLEND_STEPS] at * <;> grind

private theorem inv_reachable (th : Theory) (st : State FieldAbstractType)
    (hr : relationalTransitionSystem.reachable th st) : Inv st :=
  reachable_induction
    (P := fun _ s => Inv s)
    (fun _ _ _ hi => inv_init hi)
    (fun _ _ _ _ hP hst => inv_step hP hst) th st hr

theorem inv_guarded_start_holds : holds% inv_guarded_start := by
  intro th st hr
  rcases inv_reachable th st hr with ⟨h1, _, _⟩
  dsimp [inv_guarded_start, FieldRepresentation.get, getFrom]
  grind

theorem inv_blend_schedule_holds : holds% inv_blend_schedule := by
  intro th st hr
  rcases inv_reachable th st hr with ⟨_, ⟨h2a, h2b⟩, h3⟩
  dsimp [inv_blend_schedule, BLEND_STEPS, FieldRepresentation.get, getFrom] at *
  grind

theorem inv_all_holds : holds% inv_all := by
  intro th st hr
  exact ⟨inv_guarded_start_holds th st hr, inv_blend_schedule_holds th st hr⟩

end animation_transition
