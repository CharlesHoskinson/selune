namespace Dbos

/-- Abstract the successful-prefix branch of the MoonBit decision contract.
    This theorem does not assume a faithful SQLite or host implementation. -/
def validPrefix (expected seen : Nat) (lastOK : Bool) : Bool :=
  decide (0 < seen ∧ seen ≤ expected) && (!lastOK || decide (seen = expected))

theorem complete (expected seen : Nat) (accepted : validPrefix expected seen true = true) :
    seen = expected := by
  simp [validPrefix] at accepted
  exact accepted.2

theorem completeWitness : ∃ expected seen : Nat, validPrefix expected seen true = true :=
  ⟨2, 2, by decide⟩

theorem completeDrop : ∃ expected seen : Nat,
    (¬ (validPrefix expected seen true = true)) ∧ (¬ (seen = expected)) :=
  ⟨2, 1, by decide⟩

end Dbos
