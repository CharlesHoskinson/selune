module

public import Quint

/-!
  Machine-checked Lean 4.35.0 + Veil 2.0 proof of all safety invariants of
  `spec/jenevelle_v5/gpu_lifecycle/gpu_lifecycle.qnt`
  (`SWB5-083`, `SWB5-084`, `SWB5-085`):
    - `inv_recovery_preserves_snapshot`
    - `inv_submitted_handles_are_current`
    - `inv_startup_fallback_replaces_bound_canvas`
    - `inv_all`

  Zero `sorry`, zero custom axioms — standard Lean axioms only.
-/

quint_module "gpu_lifecycle.qnt" (main := gpu_lifecycle) (invariants := [
  inv_recovery_preserves_snapshot,
  inv_submitted_handles_are_current,
  inv_startup_fallback_replaces_bound_canvas,
  inv_all
])

#gen_steps

private def Inv (s : State FieldAbstractType) : Prop :=
  (s.activeScene = s.snapScene ∧
   s.activeClip = s.snapClip ∧
   s.activeTime = s.snapTime ∧
   s.activeBone = s.snapBone ∧
   s.activeCamera = s.snapCamera ∧
   s.activeFocus = s.snapFocus) ∧
  (s.activeGen ≥ 1 ∧
   (s.hasSubmission = true →
     s.lastSubmitHandleGen = s.lastSubmitActiveGen ∧ s.lastSubmitHandleGen ≥ 1)) ∧
  (s.wgpuCanvasId ≥ 0 ∧
   (s.startupPhase = 3 ∧ s.wgpuCanvasId > 0 →
     s.wglCanvasId ≠ s.wgpuCanvasId ∧ s.wglCanvasId > 0))

private theorem inv_init {th : Theory} {s : State FieldAbstractType}
    (h : Initial th s) : Inv s := by
  cases h
  dsimp [Inv]
  grind

private theorem inv_step {th : Theory} {s s' : State FieldAbstractType}
    (h : Inv s) (hs : Step th s s') : Inv s' := by
  rcases h with ⟨⟨h1a, h1b, h1c, h1d, h1e, h1f⟩, ⟨h2a, h2b⟩, ⟨h3a, h3b⟩⟩
  cases hs <;> dsimp [Inv] at * <;> grind

private theorem inv_reachable (th : Theory) (s : State FieldAbstractType)
    (hr : relationalTransitionSystem.reachable th s) : Inv s :=
  reachable_induction
    (P := fun _ t ↦ Inv t)
    (fun _ _ _ hi ↦ inv_init hi)
    (fun _ _ _ _ hP hst ↦ inv_step hP hst) th s hr

theorem inv_recovery_preserves_snapshot_holds :
    holds% inv_recovery_preserves_snapshot := by
  intro th s hr
  rcases inv_reachable th s hr with ⟨⟨h1a, h1b, h1c, h1d, h1e, h1f⟩, _, _⟩
  dsimp [inv_recovery_preserves_snapshot, FieldRepresentation.get, getFrom]
  grind

theorem inv_submitted_handles_are_current_holds :
    holds% inv_submitted_handles_are_current := by
  intro th s hr
  rcases inv_reachable th s hr with ⟨_, ⟨_, h2b⟩, _⟩
  dsimp [inv_submitted_handles_are_current, FieldRepresentation.get, getFrom]
  grind

theorem inv_startup_fallback_replaces_bound_canvas_holds :
    holds% inv_startup_fallback_replaces_bound_canvas := by
  intro th s hr
  rcases inv_reachable th s hr with ⟨_, _, ⟨_, h3b⟩⟩
  dsimp [inv_startup_fallback_replaces_bound_canvas, FieldRepresentation.get, getFrom]
  grind

theorem inv_all_holds : holds% inv_all := by
  intro th s hr
  exact ⟨⟨inv_recovery_preserves_snapshot_holds th s hr,
    inv_submitted_handles_are_current_holds th s hr⟩,
    inv_startup_fallback_replaces_bound_canvas_holds th s hr⟩

end gpu_lifecycle
