module

public import Quint

/-!
  Machine-checked Lean 4.35.0 + Veil 2.0 proof of all safety invariants of
  `spec/jenevelle_v5/environment_publication/environment_publication.qnt`
  (`SWB5-045`, `SWB5-046`, `SWB5-047`):
    - `inv_active_environment_is_complete`
    - `inv_absent_hdr_uses_analytic_environment`
    - `inv_oversized_environment_bake_is_refused`
    - `inv_all`

  Zero `sorry`, zero custom axioms — standard Lean axioms only.
-/

quint_module "environment_publication.qnt" (main := environment_publication) (invariants := [
  inv_active_environment_is_complete,
  inv_absent_hdr_uses_analytic_environment,
  inv_oversized_environment_bake_is_refused,
  inv_all
])

#gen_steps

private def Inv (s : State FieldAbstractType) : Prop :=
  (s.activeEnvKind = 2 → s.activeBakeGen = s.curGen ∧ s.activeBakeComplete = true) ∧
  (s.envSettled = true ∧ s.activeEnvKind ≠ 2 → s.activeEnvKind = 1) ∧
  (0 ≤ s.allocatedBakeBytes ∧ s.allocatedBakeBytes ≤ 1024)

private theorem inv_init {th : Theory} {s : State FieldAbstractType}
    (h : Initial th s) : Inv s := by
  cases h
  dsimp [Inv]
  grind

private theorem inv_step {th : Theory} {s s' : State FieldAbstractType}
    (h : Inv s) (hs : Step th s s') : Inv s' := by
  rcases h with ⟨h1, h2, ⟨h3a, h3b⟩⟩
  cases hs <;> dsimp [Inv] at * <;> grind

private theorem inv_reachable (th : Theory) (s : State FieldAbstractType)
    (hr : relationalTransitionSystem.reachable th s) : Inv s :=
  reachable_induction
    (P := fun _ t ↦ Inv t)
    (fun _ _ _ hi ↦ inv_init hi)
    (fun _ _ _ _ hP hst ↦ inv_step hP hst) th s hr

theorem inv_active_environment_is_complete_holds :
    holds% inv_active_environment_is_complete := by
  intro th s hr
  rcases inv_reachable th s hr with ⟨h1, _, _⟩
  dsimp [inv_active_environment_is_complete, FieldRepresentation.get, getFrom]
  grind

theorem inv_absent_hdr_uses_analytic_environment_holds :
    holds% inv_absent_hdr_uses_analytic_environment := by
  intro th s hr
  rcases inv_reachable th s hr with ⟨_, h2, _⟩
  dsimp [inv_absent_hdr_uses_analytic_environment, FieldRepresentation.get, getFrom]
  grind

theorem inv_oversized_environment_bake_is_refused_holds :
    holds% inv_oversized_environment_bake_is_refused := by
  intro th s hr
  rcases inv_reachable th s hr with ⟨_, _, ⟨h3a, h3b⟩⟩
  dsimp [inv_oversized_environment_bake_is_refused, FieldRepresentation.get, getFrom]
  grind

theorem inv_all_holds : holds% inv_all := by
  intro th s hr
  exact ⟨⟨inv_active_environment_is_complete_holds th s hr,
    inv_absent_hdr_uses_analytic_environment_holds th s hr⟩,
    inv_oversized_environment_bake_is_refused_holds th s hr⟩

end environment_publication
