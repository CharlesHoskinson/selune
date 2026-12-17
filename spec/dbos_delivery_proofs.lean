module
public import Quint

quint_module "dbos_delivery.qnt" (main := dbos_delivery)
  (invariants := [inv_unique, inv_cursor])
#gen_steps

theorem safe (th : Theory) (s : State FieldAbstractType)
    (hr : relationalTransitionSystem.reachable th s) :
    (s.sends ≤ 1 ∧ (s.reserved = false → s.sends = 0) ∧ (s.reserved = true → s.held = true ∨ s.confirmed = true) ∧ (s.confirmed = true → s.sends = 1) ∧ (s.failed = true → s.reserved = false)) ∧ (s.cursor = true → s.confirmed = true) ∧ (s.held = true → s.reserved = true ∧ s.confirmed = false) ∧ (s.sends = 1 → s.confirmed = false → s.held = true) := by
  apply reachable_induction (P := fun _ t ↦ (t.sends ≤ 1 ∧ (t.reserved = false → t.sends = 0) ∧ (t.reserved = true → t.held = true ∨ t.confirmed = true) ∧ (t.confirmed = true → t.sends = 1) ∧ (t.failed = true → t.reserved = false)) ∧ (t.cursor = true → t.confirmed = true) ∧ (t.held = true → t.reserved = true ∧ t.confirmed = false) ∧ (t.sends = 1 → t.confirmed = false → t.held = true)) _ _ th s hr
  · intro _ _ _ h
    cases h
    grind
  · intro _ _ _ _ prev h
    cases h <;> grind

theorem inv_unique_holds : holds% inv_unique := by
  intro th s hr
  have h := safe th s hr
  dsimp [inv_unique, FieldRepresentation.get, getFrom]
  grind

theorem inv_cursor_holds : holds% inv_cursor := by
  intro th s hr
  exact (safe th s hr).2.1

end dbos_delivery
