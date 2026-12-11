module

public import Quint

/-!
  Machine-checked Lean 4.35.0 + Veil 2.0 proof of all safety invariants of
  `spec/jenevelle_v5/evidence_gate/evidence_gate.qnt`
  (`SWB5-127`):
    - `inv_evidence_scope_is_preserved`
    - `inv_all`

  Zero `sorry`, zero custom axioms — standard Lean axioms only.
-/

quint_module "evidence_gate.qnt" (main := evidence_gate) (invariants := [
  inv_evidence_scope_is_preserved,
  inv_all
])

#gen_steps

private def Inv (s : State FieldAbstractType) : Prop :=
  s.candidateTree = 1 ∧
  (s.modelAttached = true →
    s.modelTree = s.candidateTree ∧
    s.modelScope = 1 ∧
    s.modelClaimedVerdict = s.modelObsVerdict ∧
    s.modelClaimedTier ≤ s.modelObsTier) ∧
  (s.implClosed = true →
    s.implTree = s.candidateTree ∧
    s.implScope = 2 ∧
    s.implClaimedVerdict = s.implObsVerdict ∧
    s.implClaimedTier ≤ s.implObsTier)

private theorem inv_init {th : Theory} {s : State FieldAbstractType}
    (h : Initial th s) : Inv s := by
  cases h
  dsimp [Inv]
  grind

private theorem inv_step {th : Theory} {s s' : State FieldAbstractType}
    (h : Inv s) (hs : Step th s s') : Inv s' := by
  rcases h with ⟨h0, h1, h2⟩
  cases hs <;> dsimp [Inv] at * <;> grind

private theorem inv_reachable (th : Theory) (s : State FieldAbstractType)
    (hr : relationalTransitionSystem.reachable th s) : Inv s :=
  reachable_induction
    (P := fun _ t ↦ Inv t)
    (fun _ _ _ hi ↦ inv_init hi)
    (fun _ _ _ _ hP hst ↦ inv_step hP hst) th s hr

theorem inv_evidence_scope_is_preserved_holds :
    holds% inv_evidence_scope_is_preserved := by
  intro th s hr
  rcases inv_reachable th s hr with ⟨_, h1, h2⟩
  dsimp [inv_evidence_scope_is_preserved, FieldRepresentation.get, getFrom]
  grind

theorem inv_all_holds : holds% inv_all := by
  intro th s hr
  exact inv_evidence_scope_is_preserved_holds th s hr

end evidence_gate
