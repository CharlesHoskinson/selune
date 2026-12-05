module

public import EcdsaRef
public import NativeCrossing.Core

@[expose] public section

/-!
# First arithmetic refinement: coordinate `x` to signature scalar `r`

The reference computes `x % n`. The shipped `fp_to_fn_secp256k1` uses one
conditional subtraction, valid because every canonical coordinate satisfies
`x < p < 2*n`. This file proves the equivalence as a mathematical statement.
It does not yet prove that the MoonBit limb implementation realizes this Nat
function or that its conditional selection is constant time.
-/

namespace EcdsaRef.ScalarCrossing

def p : Nat := 0xFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEFFFFFC2F
def n : Nat := 0xFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEBAAEDCE6AF48A03BBFD25E8CD0364141

theorem p_lt_two_n : p < 2 * n := by decide
theorem n_pos : 0 < n := by decide

/-- Direct, executable reference crossing. -/
def reference (x : Nat) : Nat := x % n

/-- The first optimized form, corresponding to `ct_sub_if_ge(x, n)` at the
    mathematical-value level. -/
def subtractOnce (x : Nat) : Nat := if x < n then x else x - n

theorem subtractOnce_lt_n (x : Nat) (hx : x < p) : subtractOnce x < n := by
  unfold subtractOnce
  split_ifs with h
  · exact h
  · have hge : n ≤ x := Nat.le_of_not_gt h
    have := p_lt_two_n
    omega

theorem subtractOnce_eq_reference (x : Nat) (hx : x < p) :
    subtractOnce x = reference x := by
  unfold subtractOnce reference
  split_ifs with h
  · exact (Nat.mod_eq_of_lt h).symm
  · have hge : n ≤ x := Nat.le_of_not_gt h
    have hlt : x - n < n := by have := p_lt_two_n; omega
    rw [Nat.mod_eq_sub_mod hge, Nat.mod_eq_of_lt hlt]

/-- Mathlib coordinate-to-scalar crossing agrees with the optimized Nat form. -/
theorem coordToScalar_eq_subtractOnce (x : ZMod p) :
    EcdsaRef.coordToScalar p n x = (subtractOnce x.val : ZMod n) := by
  rw [subtractOnce_eq_reference x.val x.isLt]
  simp [EcdsaRef.coordToScalar, reference]

/-- The separately compiled native toy kernel computes the Mathlib crossing
    on every canonical coordinate of `Fp79`. -/
theorem native_toy_eq_mathlib (x : ZMod 79) :
    NativeCrossing.toy x.val = (EcdsaRef.coordToScalar 79 67 x).val := by
  unfold NativeCrossing.toy EcdsaRef.coordToScalar
  exact (ZMod.val_natCast 67 x.val).symm

end EcdsaRef.ScalarCrossing
