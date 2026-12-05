module

public import EcdsaRef.GLVLoop
public import EcdsaRef.GLVSplit

@[expose] public section

namespace EcdsaRef.GLVPoint

open NativeSecpVerify EcdsaRef.NativeBridge EcdsaRef.MathlibBridge

local instance : Fact (Nat.Prime p) := ⟨EcdsaRef.Primality.secp256k1_p_prime⟩

private theorem signedY_cast (y : Nat) (hy : y < p) :
    ((if y == 0 then 0 else p - y : Nat) : ZMod p) = -(y : ZMod p) := by
  by_cases hz : y = 0
  · simp [hz]
  · simp [hz, Nat.cast_sub (Nat.le_of_lt hy)]

theorem signedPoint_valid (q : Point)
    (hq : curveValid (jacobianOfAffine q)) (negative : Bool) :
    curveValid (jacobianOfAffine (glvSignedPoint q negative)) := by
  cases negative with
  | false => simpa [glvSignedPoint] using hq
  | true =>
    obtain ⟨hc, hv⟩ := hq
    have hx : q.x < p := hc.1
    have hy : q.y < p := hc.2.1
    have hcurve : (q.y : ZMod p) ^ 2 = (q.x : ZMod p) ^ 3 + 7 := by
      simpa [jacobianOfAffine, EcdsaRef.Jacobian.onProjectiveCurve] using hv.resolve_left (by simp [jacobianOfAffine])
    apply curveValid_ofAffine
    · simpa [glvSignedPoint] using hx
    · by_cases hz : q.y = 0
      · simp [glvSignedPoint, hz, p]
      · have hpos : 0 < q.y := Nat.pos_of_ne_zero hz
        change (if q.y == 0 then 0 else p - q.y) < p
        simp only [beq_iff_eq, hz, ↓reduceIte]
        omega
    · change (((if q.y == 0 then 0 else p - q.y : Nat) : ZMod p) ^ 2) =
        (q.x : ZMod p) ^ 3 + 7
      rw [signedY_cast q.y hy, even_two.neg_pow]
      exact hcurve

theorem signedPoint_nativePoint (q : Point)
    (hq : curveValid (jacobianOfAffine q)) (negative : Bool) :
    nativePoint (jacobianOfAffine (glvSignedPoint q negative)) =
      if negative then -nativePoint (jacobianOfAffine q)
      else nativePoint (jacobianOfAffine q) := by
  cases negative with
  | false => simp [glvSignedPoint]
  | true =>
    have hs := signedPoint_valid q hq true
    rw [nativePoint_of_valid _ hs, nativePoint_of_valid _ hq]
    have hy : q.y < p := hq.1.2.1
    simp only [nativeToPoint, toPoint, jacobianOfAffine, glvSignedPoint]
    have h1 : (1 : ZMod p) ≠ 0 := one_ne_zero
    simp only [Nat.cast_one, h1, dite_false, one_pow, div_one, ite_true]
    simp only [WeierstrassCurve.Affine.Point.neg_some]
    by_cases hz : q.y = 0
    · simp [hz, EcdsaRef.MathlibBridge.shortCurve,
        WeierstrassCurve.Affine.negY]
    · simp [hz, Nat.cast_sub (Nat.le_of_lt hy),
        EcdsaRef.MathlibBridge.shortCurve, WeierstrassCurve.Affine.negY]

theorem phiPoint_valid (q : Point)
    (hq : curveValid (jacobianOfAffine q)) :
    curveValid (jacobianOfAffine (glvPhi q)) := by
  have hcurve : (q.y : ZMod p) ^ 2 = (q.x : ZMod p) ^ 3 + 7 := by
    simpa [jacobianOfAffine, EcdsaRef.Jacobian.onProjectiveCurve]
      using hq.2.resolve_left (by simp [jacobianOfAffine])
  apply curveValid_ofAffine
  · exact Nat.mod_lt _ (by decide)
  · exact hq.1.2.1
  · simpa [glvPhi, ZMod.natCast_mod, Nat.cast_mul, mul_pow,
      EcdsaRef.GLV.secp256k1_beta_cube] using hcurve

theorem phiPoint_nativePoint (q : Point)
    (hq : curveValid (jacobianOfAffine q)) :
    EcdsaRef.GLV.secp256k1Phi (nativePoint (jacobianOfAffine q)) =
      nativePoint (jacobianOfAffine (glvPhi q)) := by
  have hphi := phiPoint_valid q hq
  rw [nativePoint_of_valid _ hq, nativePoint_of_valid _ hphi]
  simp [nativeToPoint, toPoint, EcdsaRef.GLV.secp256k1Phi,
    EcdsaRef.GLV.scaleXAddHom, EcdsaRef.GLV.scaleXPoint,
    jacobianOfAffine, glvPhi, ZMod.natCast_mod, Nat.cast_mul]

theorem generator_nsmul_order :
    n • nativePoint (jacobianOfAffine generator) = 0 := by
  rw [← nativePoint_generator_mul]
  have hz : (jacobianMul n generator).z = 0 := by native_decide
  rw [nativePoint_of_valid _ (generator_mul_curveValid n),
    nativeToPoint_of_z_zero _ (generator_mul_curveValid n) hz]

end EcdsaRef.GLVPoint
