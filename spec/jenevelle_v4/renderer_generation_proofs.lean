module

public import Quint

/-!
  Machine-checked Lean 4.35.0 + Veil 2.0 proof of ALL safety invariants of
  `spec/jenevelle_v4/renderer_generation.qnt` (`renderer_generation`, SWB4-040):
    - `inv_handle_generation`
    - `inv_envelope_validated`
    - `inv_all`

  Zero `sorry`, zero SMT trust — audited on Lean's standard axioms alone.
-/

quint_module "renderer_generation.qnt" (main := renderer_generation) (invariants := [
  inv_handle_generation,
  inv_envelope_validated,
  inv_all
])

#gen_steps

private def Inv (st : State FieldAbstractType) : Prop :=
  (st.s.acceptedHandleGen = -1 ∨ st.s.acceptedHandleGen = st.s.activeGen) ∧
  st.s.acceptedUnvalidated = false

private theorem inv_init {th : Theory} {st : State FieldAbstractType}
    (h : Initial th st) : Inv st := by
  cases h
  dsimp [Inv]
  grind

private theorem inv_step {th : Theory} {st st' : State FieldAbstractType}
    (h : Inv st) (hs : Step th st st') : Inv st' := by
  rcases h with ⟨h1, h2⟩
  cases hs <;> dsimp [Inv, defect] at * <;> grind

private theorem inv_reachable (th : Theory) (st : State FieldAbstractType)
    (hr : relationalTransitionSystem.reachable th st) : Inv st :=
  reachable_induction
    (P := fun _ s => Inv s)
    (fun _ _ _ hi => inv_init hi)
    (fun _ _ _ _ hP hst => inv_step hP hst) th st hr

theorem inv_handle_generation_holds : holds% inv_handle_generation := by
  intro th st hr
  rcases inv_reachable th st hr with ⟨h1, _⟩
  dsimp [inv_handle_generation, FieldRepresentation.get, getFrom]
  grind

theorem inv_envelope_validated_holds : holds% inv_envelope_validated := by
  intro th st hr
  rcases inv_reachable th st hr with ⟨_, h2⟩
  dsimp [inv_envelope_validated, FieldRepresentation.get, getFrom]
  grind

theorem inv_all_holds : holds% inv_all := by
  intro th st hr
  exact ⟨inv_handle_generation_holds th st hr, inv_envelope_validated_holds th st hr⟩

end renderer_generation
