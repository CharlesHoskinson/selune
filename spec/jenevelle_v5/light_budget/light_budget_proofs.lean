module

public import Quint

/-!
  Machine-checked Lean 4.35.0 + Veil 2.0 proof of all safety invariants of
  `spec/jenevelle_v5/light_budget/light_budget.qnt`
  (`SWB5-023`, `SWB5-027`, `SWB5-028`):
    - `inv_light_selection_is_bounded_and_stable`
    - `inv_oversized_shadow_is_refused`
    - `inv_shadow_writes_precede_reads`
    - `inv_all`

  Zero `sorry`, zero custom axioms — standard Lean axioms only.
-/

quint_module "light_budget.qnt" (main := light_budget) (invariants := [
  inv_light_selection_is_bounded_and_stable,
  inv_oversized_shadow_is_refused,
  inv_shadow_writes_precede_reads,
  inv_all
])

#gen_steps

private def Inv (s : State FieldAbstractType) : Prop :=
  (0 ≤ s.selCountA ∧ s.selCountA ≤ 2 ∧
   0 ≤ s.selCountB ∧ s.selCountB ≤ 2 ∧
   (s.selCountA > 0 → s.selCountA = 2 ∧ s.selFirstA = 1 ∧ s.selSecondA = 2) ∧
   (s.selCountB > 0 → s.selCountB = 2 ∧ s.selFirstB = 1 ∧ s.selSecondB = 2)) ∧
  (0 ≤ s.admittedShadowSlices ∧ s.admittedShadowSlices ≤ 4) ∧
  (s.passesScheduled = true →
    0 ≤ s.passL1F0 ∧
    s.passL1F0 < s.passL1F1 ∧
    s.passL1F1 < s.passL2F0 ∧
    s.passL2F0 < s.passL2F1 ∧
    s.passL2F1 < s.passReceiver)

private theorem inv_init {th : Theory} {s : State FieldAbstractType}
    (h : Initial th s) : Inv s := by
  cases h
  dsimp [Inv]
  grind

private theorem inv_step {th : Theory} {s s' : State FieldAbstractType}
    (h : Inv s) (hs : Step th s s') : Inv s' := by
  rcases h with ⟨⟨h1a, h1b, h1c, h1d, h1e, h1f⟩, ⟨h2a, h2b⟩, h3⟩
  cases hs <;> dsimp [Inv] at * <;> grind

private theorem inv_reachable (th : Theory) (s : State FieldAbstractType)
    (hr : relationalTransitionSystem.reachable th s) : Inv s :=
  reachable_induction
    (P := fun _ t ↦ Inv t)
    (fun _ _ _ hi ↦ inv_init hi)
    (fun _ _ _ _ hP hst ↦ inv_step hP hst) th s hr

theorem inv_light_selection_is_bounded_and_stable_holds :
    holds% inv_light_selection_is_bounded_and_stable := by
  intro th s hr
  rcases inv_reachable th s hr with ⟨⟨h1a, h1b, h1c, h1d, h1e, h1f⟩, _, _⟩
  dsimp [inv_light_selection_is_bounded_and_stable, FieldRepresentation.get, getFrom]
  grind

theorem inv_oversized_shadow_is_refused_holds :
    holds% inv_oversized_shadow_is_refused := by
  intro th s hr
  rcases inv_reachable th s hr with ⟨_, ⟨h2a, h2b⟩, _⟩
  dsimp [inv_oversized_shadow_is_refused, FieldRepresentation.get, getFrom]
  grind

theorem inv_shadow_writes_precede_reads_holds :
    holds% inv_shadow_writes_precede_reads := by
  intro th s hr
  rcases inv_reachable th s hr with ⟨_, _, h3⟩
  dsimp [inv_shadow_writes_precede_reads, FieldRepresentation.get, getFrom]
  grind

theorem inv_all_holds : holds% inv_all := by
  intro th s hr
  exact ⟨⟨inv_light_selection_is_bounded_and_stable_holds th s hr,
    inv_oversized_shadow_is_refused_holds th s hr⟩,
    inv_shadow_writes_precede_reads_holds th s hr⟩

end light_budget
