module

public import EcdsaRef.GLV

@[expose] public section

/-!
# GLV scalar decomposition

The modular recombination identity follows from the definition of `r1`.
The useful 128-bit bounds depend on the rounded lattice constants and are
separate obligations.
-/

namespace EcdsaRef.GLVSplit

open NativeSecpVerify

def signedResidue (s : SignedScalar) : ZMod n :=
  if s.negative then -(s.magnitude : ZMod n) else (s.magnitude : ZMod n)

theorem signedResidue_glvSigned (r : Nat) (hr : r < n) :
    signedResidue (glvSigned r) = (r : ZMod n) := by
  by_cases h : r > n / 2
  · simp [signedResidue, glvSigned, h, Nat.cast_sub (Nat.le_of_lt hr)]
  · simp [signedResidue, glvSigned, h]

theorem sub_mod_cast (a b : Nat) :
    ((((a % n) + n - (b % n)) % n : Nat) : ZMod n) =
      (a : ZMod n) - (b : ZMod n) := by
  have hle : b % n ≤ a % n + n := by
    have hb : b % n < n := Nat.mod_lt _ (by decide)
    omega
  rw [ZMod.natCast_mod, Nat.cast_sub hle]
  simp [ZMod.natCast_mod]

set_option exponentiation.threshold 384 in
theorem glvSplit_recombines (k : Nat) :
    let pair := glvSplit k
    signedResidue pair.1 + signedResidue pair.2 * (glvLambda : ZMod n) =
      (k : ZMod n) := by
  unfold glvSplit
  dsimp only
  let c1 := (k * glvG1 + 2 ^ 383) / 2 ^ 384
  let c2 := (k * glvG2 + 2 ^ 383) / 2 ^ 384
  let r2 := ((c1 * glvMinusB1 % n) + n - (c2 * glvB2 % n)) % n
  let r1 := ((k % n) + n - (r2 * glvLambda % n)) % n
  have hr1 : r1 < n := Nat.mod_lt _ (by decide)
  have hr2 : r2 < n := Nat.mod_lt _ (by decide)
  rw [signedResidue_glvSigned r1 hr1, signedResidue_glvSigned r2 hr2]
  dsimp [r1]
  rw [sub_mod_cast k (r2 * glvLambda)]
  simp [Nat.cast_mul]

end EcdsaRef.GLVSplit
