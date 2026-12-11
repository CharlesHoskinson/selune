module

public import Quint

/-!
  Machine-checked Lean 4.35.0 + Veil 2.0 proof of ALL safety invariants of
  `spec/jenevelle_v4/renderer_backend.qnt` (`renderer_backend`, SWB4-025):
    - `inv_ordered_selection` (all 3 branches: WebGPU -> WebGL2 -> StaticStep)
    - `inv_static_fallback_ready`
    - `inv_all`

  Zero `sorry`, zero SMT trust — audited on Lean's standard axioms alone.
-/

quint_module "renderer_backend.qnt" (main := renderer_backend) (invariants := [
  inv_ordered_selection,
  inv_static_fallback_ready,
  inv_all
])

#gen_steps

private def Inv (st : State FieldAbstractType) : Prop :=
  (st.s.started = true → st.s.selected = orderedChoice st.s.webgpuAvail st.s.webgl2Avail) ∧
  ((st.s.started = true ∧ st.s.selected = 3) →
    (st.s.staticCheckpointReady = true ∧ st.s.fallbackReasonRecorded = true))

private theorem inv_init {th : Theory} {st : State FieldAbstractType}
    (h : Initial th st) : Inv st := by
  cases h
  dsimp [Inv, orderedChoice]
  grind

private theorem inv_step {th : Theory} {st st' : State FieldAbstractType}
    (h : Inv st) (hs : Step th st st') : Inv st' := by
  rcases h with ⟨h1, h2⟩
  cases hs <;> dsimp [Inv, defect, orderedChoice] at * <;> grind

private theorem inv_reachable (th : Theory) (st : State FieldAbstractType)
    (hr : relationalTransitionSystem.reachable th st) : Inv st :=
  reachable_induction
    (P := fun _ s => Inv s)
    (fun _ _ _ hi => inv_init hi)
    (fun _ _ _ _ hP hst => inv_step hP hst) th st hr

theorem inv_ordered_selection_holds : holds% inv_ordered_selection := by
  intro th st hr
  rcases inv_reachable th st hr with ⟨h1, _⟩
  dsimp [inv_ordered_selection, orderedChoice, FieldRepresentation.get, getFrom] at *
  grind

theorem inv_static_fallback_ready_holds : holds% inv_static_fallback_ready := by
  intro th st hr
  rcases inv_reachable th st hr with ⟨_, h2⟩
  dsimp [inv_static_fallback_ready, FieldRepresentation.get, getFrom]
  grind

theorem inv_all_holds : holds% inv_all := by
  intro th st hr
  exact ⟨inv_ordered_selection_holds th st hr, inv_static_fallback_ready_holds th st hr⟩

end renderer_backend
