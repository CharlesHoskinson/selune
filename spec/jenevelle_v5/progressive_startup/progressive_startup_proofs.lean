module

public import Quint

/-!
  Machine-checked Lean 4.35.0 + Veil 2.0 proof of all safety invariants of
  `spec/jenevelle_v5/progressive_startup/progressive_startup.qnt`
  (`SWB5-123`):
    - `inv_gpu_work_follows_hydration`
    - `inv_all`

  Zero `sorry`, zero custom axioms — standard Lean axioms only.
-/

quint_module "progressive_startup.qnt" (main := progressive_startup) (invariants := [
  inv_gpu_work_follows_hydration,
  inv_all
])

#gen_steps

private def Inv (s : State FieldAbstractType) : Prop :=
  s.checkpointServed = true ∧
  ((s.deferredShaderTriggered = true ∨ s.heavyWorkStarted = true) →
    s.semanticPainted = true ∧ s.controlsHydrated = true)

private theorem inv_init {th : Theory} {s : State FieldAbstractType}
    (h : Initial th s) : Inv s := by
  cases h
  dsimp [Inv]
  grind

private theorem inv_step {th : Theory} {s s' : State FieldAbstractType}
    (h : Inv s) (hs : Step th s s') : Inv s' := by
  rcases h with ⟨h1, h2⟩
  cases hs <;> dsimp [Inv] at * <;> grind

private theorem inv_reachable (th : Theory) (s : State FieldAbstractType)
    (hr : relationalTransitionSystem.reachable th s) : Inv s :=
  reachable_induction
    (P := fun _ t ↦ Inv t)
    (fun _ _ _ hi ↦ inv_init hi)
    (fun _ _ _ _ hP hst ↦ inv_step hP hst) th s hr

theorem inv_gpu_work_follows_hydration_holds :
    holds% inv_gpu_work_follows_hydration := by
  intro th s hr
  rcases inv_reachable th s hr with ⟨h1, h2⟩
  dsimp [inv_gpu_work_follows_hydration, FieldRepresentation.get, getFrom]
  grind

theorem inv_all_holds : holds% inv_all := by
  intro th s hr
  exact inv_gpu_work_follows_hydration_holds th s hr

end progressive_startup
