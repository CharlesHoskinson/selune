module
public import Quint

quint_module "token_escrow.qnt" (main := token_escrow)
  (invariants := [inv_conserved, inv_nonnegative, inv_receipted, inv_all])
#gen_steps

private inductive Location : State FieldAbstractType → Prop where
  | sender (s) : s.sender = 1 → s.escrow = 0 → s.recipient = 0 → s.receipt = false → Location s
  | escrow (s) : s.sender = 0 → s.escrow = 1 → s.recipient = 0 → s.receipt = false → Location s
  | recipient (s) : s.sender = 0 → s.escrow = 0 → s.recipient = 1 → s.receipt = true → Location s

private theorem reachable_location (th : Theory) (s : State FieldAbstractType)
    (hr : relationalTransitionSystem.reachable th s) : Location s := by
  apply reachable_induction (P := fun _ t ↦ Location t) _ _ th s hr
  · intro _ _ _ h
    cases h
    apply Location.sender <;> grind
  · intro _ _ _ _ loc h
    cases h <;> cases loc <;>
      first | (apply Location.sender <;> grind) | (apply Location.escrow <;> grind)
            | (apply Location.recipient <;> grind)

theorem inv_conserved_holds : holds% inv_conserved := by
  intro th s hr
  cases reachable_location th s hr <;> dsimp [inv_conserved, FieldRepresentation.get, getFrom] <;> grind

theorem inv_nonnegative_holds : holds% inv_nonnegative := by
  intro th s hr
  cases reachable_location th s hr <;> dsimp [inv_nonnegative, FieldRepresentation.get, getFrom] <;> grind

theorem inv_receipted_holds : holds% inv_receipted := by
  intro th s hr
  cases reachable_location th s hr <;> dsimp [inv_receipted, FieldRepresentation.get, getFrom] <;> grind

theorem inv_all_holds : holds% inv_all := by
  intro th s hr
  cases reachable_location th s hr <;>
    dsimp [inv_all, inv_conserved, inv_nonnegative, inv_receipted, FieldRepresentation.get, getFrom] <;> grind

end token_escrow
