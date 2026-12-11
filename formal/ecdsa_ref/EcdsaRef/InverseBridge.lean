module

public import EcdsaRef.Primality
public import Mathlib.FieldTheory.Finite.Basic

@[expose] public section

namespace EcdsaRef.InverseBridge

/-- The executable square-and-multiply inverse is the field inverse for a
    nonzero residue modulo any prime. -/
theorem inverse_correct (m a : Nat) [Fact (Nat.Prime m)]
    (ha : (a : ZMod m) ≠ 0) :
    (NativeSecpVerify.inverse a m : ZMod m) = (a : ZMod m)⁻¹ := by
  have hm : m - 2 + 1 = m - 1 := by
    have hp := (Fact.out : Nat.Prime m).two_le
    omega
  have hfermat : (a : ZMod m) ^ (m - 1) = 1 :=
    ZMod.pow_card_sub_one_eq_one ha
  have hmul : (a : ZMod m) ^ (m - 2) * (a : ZMod m) = 1 := by
    rw [← pow_succ, hm]
    exact hfermat
  have hcast : (NativeSecpVerify.inverse a m : ZMod m) =
      (a : ZMod m) ^ (m - 2) := by
    simp [NativeSecpVerify.inverse, NativeSecpVerify.powMod,
      Nat.powMod_def]
  rw [hcast]
  exact eq_inv_of_mul_eq_one_left hmul

theorem inverse_p_correct (a : Nat) (ha : (a : ZMod NativeSecpVerify.p) ≠ 0) :
    (NativeSecpVerify.inverse a NativeSecpVerify.p : ZMod NativeSecpVerify.p) =
      (a : ZMod NativeSecpVerify.p)⁻¹ := by
  exact @inverse_correct NativeSecpVerify.p a
    ⟨EcdsaRef.Primality.secp256k1_p_prime⟩ ha

theorem inverse_n_correct (a : Nat) (ha : (a : ZMod NativeSecpVerify.n) ≠ 0) :
    (NativeSecpVerify.inverse a NativeSecpVerify.n : ZMod NativeSecpVerify.n) =
      (a : ZMod NativeSecpVerify.n)⁻¹ := by
  exact @inverse_correct NativeSecpVerify.n a
    ⟨EcdsaRef.Primality.secp256k1_n_prime⟩ ha

end EcdsaRef.InverseBridge
