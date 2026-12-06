module

public import Quint

/-!
  Machine-checked Lean 4.35.0 + Veil 2.0 proof of ALL safety invariants of
  `spec/jenevelle_v4/publication_evidence.qnt` (`publication_evidence`, SWB4-241):
    - `inv_validation_required`
    - `inv_payload_identity_bound`
    - `inv_all`

  Zero `sorry`, zero SMT trust — audited on Lean's standard axioms alone.
-/

quint_module "publication_evidence.qnt" (main := publication_evidence) (invariants := [
  inv_validation_required,
  inv_payload_identity_bound,
  inv_all
])

#gen_steps

private def Inv (st : State FieldAbstractType) : Prop :=
  (st.s.activePayload = 0 ∨ st.s.activeValidated = true) ∧
  (st.s.activePayload = 0 ∨
    (st.s.activePayload = st.s.activeValPayload ∧ st.s.activeScene = st.s.activeValScene))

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

theorem inv_validation_required_holds : holds% inv_validation_required := by
  intro th st hr
  rcases inv_reachable th st hr with ⟨h1, _⟩
  dsimp [inv_validation_required, FieldRepresentation.get, getFrom]
  grind

theorem inv_payload_identity_bound_holds : holds% inv_payload_identity_bound := by
  intro th st hr
  rcases inv_reachable th st hr with ⟨_, h2⟩
  dsimp [inv_payload_identity_bound, FieldRepresentation.get, getFrom]
  grind

theorem inv_all_holds : holds% inv_all := by
  intro th st hr
  exact ⟨inv_validation_required_holds th st hr, inv_payload_identity_bound_holds th st hr⟩

end publication_evidence
