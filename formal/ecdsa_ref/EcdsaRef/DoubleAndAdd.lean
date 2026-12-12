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
  | ind k ih =>
    by_cases hk : k = 0
    · subst k
      simp [loop]
    · have hlt : k / 2 < k := Nat.div_lt_self (Nat.pos_of_ne_zero hk) (by decide)
      rw [loop, ite_eq_right hk]
      rw [ih (k / 2) hlt]
      exact (step_preserves k acc base).symm

/-- The point selected by the low bits of two scalars. The sum of both
    bases is precomputed, so a pair of set bits costs one point addition. -/
def jointDigit (a b : Nat) (P Q : E) : E :=
  if a % 2 == 1 then
    if b % 2 == 1 then P + Q else P
  else if b % 2 == 1 then Q else 0

/-- Simultaneous left-to-right scalar multiplication. -/
def jointLoop (a b : Nat) (P Q : E) : E :=
  if _h : a + b = 0 then 0
  else
    let high := jointLoop (a / 2) (b / 2) P Q
    (high + high) + jointDigit a b P Q
termination_by a + b
decreasing_by omega

theorem jointDigit_decompose (a b : Nat) (P Q : E) :
    a • P + b • Q =
      ((a / 2) • P + (b / 2) • Q) +
      ((a / 2) • P + (b / 2) • Q) + jointDigit a b P Q := by
  have ha : a = (a / 2) * 2 + a % 2 := by omega
  have hb : b = (b / 2) * 2 + b % 2 := by omega
  have ha' : a • P = (a / 2) • P + (a / 2) • P + (a % 2) • P := by
    conv_lhs => rw [ha]
    simp [add_nsmul, mul_nsmul, two_nsmul]
  have hb' : b • Q = (b / 2) • Q + (b / 2) • Q + (b % 2) • Q := by
    conv_lhs => rw [hb]
    simp [add_nsmul, mul_nsmul, two_nsmul]
  rw [ha', hb']
  have har : a % 2 < 2 := Nat.mod_lt _ (by decide)
  have hbr : b % 2 < 2 := Nat.mod_lt _ (by decide)
  interval_cases h₁ : a % 2 <;> interval_cases h₂ : b % 2 <;>
    simp [jointDigit, h₁, h₂] <;> abel

theorem jointLoop_correct (a b : Nat) (P Q : E) :
    jointLoop a b P Q = a • P + b • Q := by
  induction hsum : a + b using Nat.strong_induction_on generalizing a b with
  | ind k ih =>
    by_cases hz : a + b = 0
    · have ha : a = 0 := by omega
      have hb : b = 0 := by omega
      subst a; subst b
      simp [jointLoop]
    · have hlt : a / 2 + b / 2 < k := by omega
      rw [jointLoop, dite_eq_right hz]
      rw [ih (a / 2 + b / 2) hlt (a / 2) (b / 2) rfl]
      exact (jointDigit_decompose a b P Q).symm

end EcdsaRef.DoubleAndAdd
