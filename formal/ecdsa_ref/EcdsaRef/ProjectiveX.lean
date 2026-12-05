module

public import EcdsaRef.ScalarCrossing

@[expose] public section

/-!
# Final verification-check refinement

The reference converts a Jacobian point to affine coordinates and reduces its
x-coordinate modulo `n`. The optimized verifier compares projective `X`
against one or two candidates multiplied by `Z²` in the base field, avoiding
field inversion. These are mathematical bridge lemmas; the Fe9 implementation
and its representation invariant remain separate obligations.
-/

namespace EcdsaRef.ProjectiveX

theorem affine_x_eq_iff_projective_x {Fp : Type*} [Field Fp]
    (X Z candidate : Fp) (hZ : Z ≠ 0) :
    X / Z ^ 2 = candidate ↔ X = candidate * Z ^ 2 := by
  exact div_eq_iff (pow_ne_zero 2 hZ)

open ScalarCrossing

/-- Since `x < p < 2*n`, reducing `x` modulo `n` yields either `x` or `x-n`.
    This is the exact candidate split used by the inversion-free verifier. -/
theorem x_mod_n_eq_iff_two_candidates (x r : Nat)
    (hx : x < p) (hr : r < n) :
    x % n = r ↔ x = r ∨ (r + n < p ∧ x = r + n) := by
  have hp := p_lt_two_n
  have hn := n_pos
  by_cases hxn : x < n
  · rw [Nat.mod_eq_of_lt hxn]
    omega
  · have hge : n ≤ x := Nat.le_of_not_gt hxn
    have hlt : x - n < n := by omega
    have hmod : x % n = x - n := by
      rw [Nat.mod_eq_sub_mod hge, Nat.mod_eq_of_lt hlt]
    rw [hmod]
    omega

end EcdsaRef.ProjectiveX
