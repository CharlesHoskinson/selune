module
public import Quint

quint_module "dbos_workflow.qnt" (main := dbos_workflow)
  (invariants := [inv_order, inv_evidence, inv_once, inv_failure, inv_all])
#gen_steps

private def Safe (s : State FieldAbstractType) : Prop :=
  (s.tests = 0 → s.testOK = false ∧ s.proofs = 0 ∧ s.accepted = false) ∧
  (s.proofs > 0 → s.testOK = true) ∧
  (s.accepted = true → s.testOK = true ∧ s.proofOK = true) ∧
  s.tests ≤ 1 ∧ s.proofs ≤ 1 ∧ (s.failed = true → s.accepted = false)

private theorem reachable_safe (th : Theory) (s : State FieldAbstractType)
    (hr : relationalTransitionSystem.reachable th s) : Safe s := by
  apply reachable_induction (P := fun _ t ↦ Safe t) _ _ th s hr
  · intro _ _ _ h
    cases h
    unfold Safe
    grind
  · intro _ _ _ _ prev h
    unfold Safe at prev ⊢
    cases h <;> grind

theorem inv_order_holds : holds% inv_order := by
  intro th s hr
  have hs := reachable_safe th s hr
  unfold Safe at hs
  dsimp [inv_all, inv_order, inv_evidence, inv_once, inv_failure, FieldRepresentation.get, getFrom]
  grind

theorem inv_evidence_holds : holds% inv_evidence := by
  intro th s hr
  have hs := reachable_safe th s hr
  unfold Safe at hs
  dsimp [inv_all, inv_order, inv_evidence, inv_once, inv_failure, FieldRepresentation.get, getFrom]
  grind

theorem inv_once_holds : holds% inv_once := by
  intro th s hr
  have hs := reachable_safe th s hr
  unfold Safe at hs
  dsimp [inv_all, inv_order, inv_evidence, inv_once, inv_failure, FieldRepresentation.get, getFrom]
  grind

theorem inv_failure_holds : holds% inv_failure := by
  intro th s hr
  have hs := reachable_safe th s hr
  unfold Safe at hs
  dsimp [inv_all, inv_order, inv_evidence, inv_once, inv_failure, FieldRepresentation.get, getFrom]
  grind

theorem inv_all_holds : holds% inv_all := by
  intro th s hr
  have hs := reachable_safe th s hr
  unfold Safe at hs
  dsimp [inv_all, inv_order, inv_evidence, inv_once, inv_failure, FieldRepresentation.get, getFrom]
  grind

end dbos_workflow
