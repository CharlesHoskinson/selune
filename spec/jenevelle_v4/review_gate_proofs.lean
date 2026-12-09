module

public import Quint

/-!
  Machine-checked Lean 4.35.0 + Veil 2.0 proof of ALL safety invariants of
  `spec/jenevelle_v4/review_gate.qnt` (`review_gate`, SWB4-124/SWB4-126):
    - `inv_stage_evidence_current`
    - `inv_human_final_approval`
    - `inv_all`

  Zero `sorry`, zero SMT trust — audited on Lean's standard axioms alone.
-/

quint_module "review_gate.qnt" (main := review_gate) (invariants := [
  inv_stage_evidence_current,
  inv_human_final_approval,
  inv_all
])

#gen_steps

private def Inv (st : State FieldAbstractType) : Prop :=
  (st.s.stage > 0 → st.s.stageEvidenced = true) ∧
  (st.s.stage = 3 → (st.s.polishHumanApproved = true ∧ st.s.humanApprovalRev = st.s.rev))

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

theorem inv_stage_evidence_current_holds : holds% inv_stage_evidence_current := by
  intro th st hr
  rcases inv_reachable th st hr with ⟨h1, _⟩
  dsimp [inv_stage_evidence_current, FieldRepresentation.get, getFrom]
  grind

theorem inv_human_final_approval_holds : holds% inv_human_final_approval := by
  intro th st hr
  rcases inv_reachable th st hr with ⟨_, h2⟩
  dsimp [inv_human_final_approval, FieldRepresentation.get, getFrom]
  grind

theorem inv_all_holds : holds% inv_all := by
  intro th st hr
  exact ⟨inv_stage_evidence_current_holds th st hr, inv_human_final_approval_holds th st hr⟩

end review_gate
