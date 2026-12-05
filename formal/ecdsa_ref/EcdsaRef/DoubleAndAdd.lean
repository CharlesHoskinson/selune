module

public import Mathlib.Algebra.Group.Defs
import Mathlib.Tactic

@[expose] public section

namespace EcdsaRef.DoubleAndAdd

variable {E : Type*} [AddCommMonoid E]

/-- One binary double-and-add step preserves the scalar multiple represented
    by the accumulator, remaining scalar, and current base point. -/
theorem step_preserves (k : Nat) (acc base : E) :
    acc + k • base =
      (acc + (if k % 2 == 1 then base else 0)) +
        (k / 2) • (base + base) := by
  have hmod : k % 2 < 2 := Nat.mod_lt _ (by decide)
  have hsplit : k = (k / 2) * 2 + k % 2 := by omega
  have hkey : k • base = ((k / 2) * 2 + k % 2) • base :=
    congrArg (· • base) hsplit
  rw [hkey]
  interval_cases h : k % 2
  · simp [mul_nsmul, two_nsmul]
  · simp [add_nsmul, mul_nsmul, two_nsmul]
    abel

end EcdsaRef.DoubleAndAdd
