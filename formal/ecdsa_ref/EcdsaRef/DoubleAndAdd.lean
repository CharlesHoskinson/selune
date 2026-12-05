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

/-- Recursive mathematical model of the executable's binary scalar loop. -/
def loop (k : Nat) (acc base : E) : E :=
  if k = 0 then acc
  else loop (k / 2)
    (acc + if k % 2 == 1 then base else 0)
    (base + base)
termination_by k
decreasing_by omega

theorem loop_correct (k : Nat) (acc base : E) :
    loop k acc base = acc + k • base := by
  induction k using Nat.strong_induction_on generalizing acc base with
  | h k ih =>
    by_cases hk : k = 0
    · subst k
      simp [loop]
    · have hlt : k / 2 < k := Nat.div_lt_self (Nat.pos_of_ne_zero hk) (by decide)
      rw [loop, ite_eq_right hk]
      rw [ih (k / 2) hlt]
      exact (step_preserves k acc base).symm

end EcdsaRef.DoubleAndAdd
