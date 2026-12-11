module

public import Quint

/-!
  Machine-checked Lean 4.35.0 + Veil 2.0 proof of all safety invariants of
  `spec/jenevelle_v5/material_admission/material_admission.qnt`
  (`SWB5-010`, `SWB5-011`, `SWB5-012`):
    - `inv_invalid_material_never_activates`
    - `inv_material_bytes_are_canonical`
    - `inv_binding_matches_full_key`
    - `inv_all`

  Zero `sorry`, zero custom axioms — standard Lean axioms only.
-/

quint_module "material_admission.qnt" (main := material_admission) (invariants := [
  inv_invalid_material_never_activates,
  inv_material_bytes_are_canonical,
  inv_binding_matches_full_key,
  inv_all
])

#gen_steps

private def Inv (s : State FieldAbstractType) : Prop :=
  (s.activeMatValid = true ∧ s.activeMatId ≠ 99) ∧
  (s.reservedBytesZero = true ∧
   (s.encodedOrderA = 0 ∨ s.encodedOrderA = 12) ∧
   (s.encodedOrderB = 0 ∨ s.encodedOrderB = 12)) ∧
  (s.returnedBindValid = true →
    s.retVariant = s.reqVariant ∧
    s.retAbi = s.reqAbi ∧
    s.retTex = s.reqTex ∧
    s.retSampler = s.reqSampler ∧
    s.retTransfer = s.reqTransfer ∧
    s.retProfile = s.reqProfile ∧
    s.retBackend = s.reqBackend ∧
    s.retGen = s.deviceGen)

private theorem inv_init {th : Theory} {s : State FieldAbstractType}
    (h : Initial th s) : Inv s := by
  cases h
  dsimp [Inv]
  grind

private theorem inv_step {th : Theory} {s s' : State FieldAbstractType}
    (h : Inv s) (hs : Step th s s') : Inv s' := by
  rcases h with ⟨⟨h1a, h1b⟩, ⟨h2a, h2b, h2c⟩, h3⟩
  cases hs <;> dsimp [Inv] at * <;> grind

private theorem inv_reachable (th : Theory) (s : State FieldAbstractType)
    (hr : relationalTransitionSystem.reachable th s) : Inv s :=
  reachable_induction
    (P := fun _ t ↦ Inv t)
    (fun _ _ _ hi ↦ inv_init hi)
    (fun _ _ _ _ hP hst ↦ inv_step hP hst) th s hr

theorem inv_invalid_material_never_activates_holds :
    holds% inv_invalid_material_never_activates := by
  intro th s hr
  rcases inv_reachable th s hr with ⟨⟨h1a, h1b⟩, _, _⟩
  dsimp [inv_invalid_material_never_activates, FieldRepresentation.get, getFrom]
  grind

theorem inv_material_bytes_are_canonical_holds :
    holds% inv_material_bytes_are_canonical := by
  intro th s hr
  rcases inv_reachable th s hr with ⟨_, ⟨h2a, h2b, h2c⟩, _⟩
  dsimp [inv_material_bytes_are_canonical, FieldRepresentation.get, getFrom]
  grind

theorem inv_binding_matches_full_key_holds :
    holds% inv_binding_matches_full_key := by
  intro th s hr
  rcases inv_reachable th s hr with ⟨_, _, h3⟩
  dsimp [inv_binding_matches_full_key, FieldRepresentation.get, getFrom]
  grind

theorem inv_all_holds : holds% inv_all := by
  intro th s hr
  exact ⟨⟨inv_invalid_material_never_activates_holds th s hr,
    inv_material_bytes_are_canonical_holds th s hr⟩,
    inv_binding_matches_full_key_holds th s hr⟩

end material_admission
