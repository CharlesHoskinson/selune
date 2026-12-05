module

public import EcdsaRef.GLVPoint

@[expose] public section

namespace EcdsaRef.GLVScalar

open NativeSecpVerify EcdsaRef.GLVSplit

local instance : NeZero n := ⟨by decide⟩

/-- Evaluate a scalar modulo `n` at a point annihilated by `n`. This uses
Mathlib's universal lift of the integers through `ZMod`, so equal residues
produce equal curve points without a separate modular-arithmetic proof. -/
def scalarHom {E : Type*} [AddCommGroup E] (P : E) (hn : n • P = 0) :
    ZMod n →+ E :=
  ZMod.lift n ⟨
    { toFun := fun z : ℤ => z • P
      map_zero' := by simp
      map_add' := by intro a b; simp [add_zsmul] },
    by simpa using hn⟩

@[simp]
theorem scalarHom_natCast {E : Type*} [AddCommGroup E]
    (P : E) (hn : n • P = 0) (k : Nat) :
    scalarHom P hn (k : ZMod n) = k • P := by
  change scalarHom P hn ((k : ℤ) : ZMod n) = k • P
  unfold scalarHom
  rw [ZMod.lift_coe]
  simp

theorem signedScalar_action {E : Type*} [AddCommGroup E]
    (P : E) (hn : n • P = 0) (s : SignedScalar) :
    s.magnitude • (if s.negative then -P else P) =
      scalarHom P hn (signedResidue s) := by
  cases h : s.negative with
  | false => simp [signedResidue, h]
  | true => simp [signedResidue, h, map_neg]

theorem scalarHom_mul_nat {E : Type*} [AddCommGroup E]
    (P : E) (hn : n • P = 0) (z : ZMod n) (k : Nat) :
    scalarHom P hn (z * (k : ZMod n)) =
      scalarHom (k • P) (by simp [smul_comm, hn]) z := by
  have hz : ((z.val : Nat) : ZMod n) = z := ZMod.natCast_zmod_val z
  calc
    scalarHom P hn (z * (k : ZMod n)) =
        scalarHom P hn ((z.val * k : Nat) : ZMod n) := by
          simp only [Nat.cast_mul, hz]
    _ = (z.val * k) • P := scalarHom_natCast P hn _
    _ = z.val • (k • P) := by rw [mul_nsmul]; exact smul_comm k z.val P
    _ = scalarHom (k • P) (by simp [smul_comm, hn])
        ((z.val : Nat) : ZMod n) :=
          (scalarHom_natCast (k • P) (by simp [smul_comm, hn]) z.val).symm
    _ = _ := by rw [hz]

theorem glvSplit_action {E : Type*} [AddCommGroup E]
    (P : E) (hn : n • P = 0) (k : Nat) :
    let pair := glvSplit k
    pair.1.magnitude • (if pair.1.negative then -P else P) +
      pair.2.magnitude •
        (if pair.2.negative then -(glvLambda • P) else glvLambda • P) =
      k • P := by
  dsimp only
  have hnPhi : n • (glvLambda • P) = 0 := by
    simp [smul_comm, hn]
  rw [signedScalar_action P hn, signedScalar_action (glvLambda • P) hnPhi]
  rw [← scalarHom_mul_nat P hn (signedResidue (glvSplit k).2) glvLambda]
  rw [← map_add]
  rw [glvSplit_recombines k, scalarHom_natCast]

end EcdsaRef.GLVScalar
