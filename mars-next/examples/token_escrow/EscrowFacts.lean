namespace Escrow

/-- A debit removes one token from a funded account. -/
theorem withdraw (amount : Nat) (funded : 0 < amount) : amount - 1 < amount := by omega

theorem fundedWitness : ∃ amount : Nat, 0 < amount := ⟨1, by decide⟩

theorem fundedDrop : ∃ amount : Nat, (¬ (0 < amount)) ∧ (¬ (amount - 1 < amount)) :=
  ⟨0, by decide, by decide⟩

/-- Highest settlement sequence number durably acknowledged by the journal. -/
def record (previous incoming : Nat) : Nat := max previous incoming

end Escrow
