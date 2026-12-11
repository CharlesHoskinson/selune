module

public import Quint

/-!
  Machine-checked Lean 4.35.0 + Veil 2.0 proof of all safety invariants of
  `spec/jenevelle_v5/capture_pair/capture_pair.qnt`
  (`SWB5-068`, `SWB5-070`):
    - `inv_compared_capture_has_matching_identity`
    - `inv_sealed_tolerance_uses_reference_envelope`
    - `inv_all`

  Zero `sorry`, zero custom axioms — standard Lean axioms only.
-/

quint_module "capture_pair.qnt" (main := capture_pair) (invariants := [
  inv_compared_capture_has_matching_identity,
  inv_sealed_tolerance_uses_reference_envelope,
  inv_all
])

#gen_steps

private def Inv (s : State FieldAbstractType) : Prop :=
  (s.lhsAsset = s.rhsAsset ∧
   s.lhsProfile = s.rhsProfile ∧
   s.lhsFixture = s.rhsFixture ∧
   s.lhsClip = s.rhsClip ∧
   s.lhsSampleNum = s.rhsSampleNum ∧
   s.lhsSampleDen = s.rhsSampleDen ∧
   s.lhsSampleDen ≥ 1 ∧
   s.lhsColorProfile = s.rhsColorProfile ∧
   s.lhsColorProfile = 1) ∧
  (s.profileSealed = true →
    s.repeatPairsCount = 2 ∧
    s.crossPairsCount = 4 ∧
    s.faultControlsCount = 4 ∧
    s.fromFrozenRefsOnly = true ∧
    s.envP ≥ 0 ∧
    s.envP < s.envN ∧
    s.envTwoT = s.envP + s.envN)

private theorem inv_init {th : Theory} {s : State FieldAbstractType}
    (h : Initial th s) : Inv s := by
  cases h
  dsimp [Inv]
  grind

private theorem inv_step {th : Theory} {s s' : State FieldAbstractType}
    (h : Inv s) (hs : Step th s s') : Inv s' := by
  rcases h with ⟨⟨h1a, h1b, h1c, h1d, h1e, h1f, h1g, h1h, h1i⟩, h2⟩
  cases hs <;> dsimp [Inv] at * <;> grind

private theorem inv_reachable (th : Theory) (s : State FieldAbstractType)
    (hr : relationalTransitionSystem.reachable th s) : Inv s :=
  reachable_induction
    (P := fun _ t ↦ Inv t)
    (fun _ _ _ hi ↦ inv_init hi)
    (fun _ _ _ _ hP hst ↦ inv_step hP hst) th s hr

theorem inv_compared_capture_has_matching_identity_holds :
    holds% inv_compared_capture_has_matching_identity := by
  intro th s hr
  rcases inv_reachable th s hr with ⟨⟨h1a, h1b, h1c, h1d, h1e, h1f, h1g, h1h, _⟩, _⟩
  dsimp [inv_compared_capture_has_matching_identity, FieldRepresentation.get, getFrom]
  grind

theorem inv_sealed_tolerance_uses_reference_envelope_holds :
    holds% inv_sealed_tolerance_uses_reference_envelope := by
  intro th s hr
  rcases inv_reachable th s hr with ⟨_, h2⟩
  dsimp [inv_sealed_tolerance_uses_reference_envelope, FieldRepresentation.get, getFrom]
  grind

theorem inv_all_holds : holds% inv_all := by
  intro th s hr
  exact ⟨inv_compared_capture_has_matching_identity_holds th s hr,
    inv_sealed_tolerance_uses_reference_envelope_holds th s hr⟩

end capture_pair
