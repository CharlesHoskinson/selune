module

public import EcdsaRef.GLVScalar

@[expose] public section

namespace EcdsaRef.GLVVerifier

open NativeSecpVerify EcdsaRef.NativeBridge EcdsaRef.MathlibBridge
open EcdsaRef.GLVPoint EcdsaRef.GLVLoop EcdsaRef.GLVScalar

local instance : Fact (Nat.Prime p) := ⟨EcdsaRef.Primality.secp256k1_p_prime⟩
local instance : Fact (Nat.Prime n) := ⟨EcdsaRef.Primality.secp256k1_n_prime⟩

theorem jointMulGlv_curveValid (a b : Nat) (q : Point)
    (hq : curveValid (jacobianOfAffine q)) :
    curveValid (jacobianJointMulGlv a b q) := by
  unfold jacobianJointMulGlv
  exact glvFourLoop4_curveValid _ _ _ _ _ _ _ _
    (signedPoint_valid generator generator_curveValid _)
    (signedPoint_valid (glvPhi generator)
      (phiPoint_valid generator generator_curveValid) _)
    (signedPoint_valid q hq _)
    (signedPoint_valid (glvPhi q) (phiPoint_valid q hq) _)

/-- The executable loop expanded into its four signed point terms. -/
theorem nativePoint_jointMulGlv_expanded (a b : Nat) (q : Point)
    (hq : curveValid (jacobianOfAffine q)) :
    let ap := glvSplit a
    let bp := glvSplit b
    nativePoint (jacobianJointMulGlv a b q) =
      ap.1.magnitude • nativePoint
        (jacobianOfAffine (glvSignedPoint generator ap.1.negative)) +
      ap.2.magnitude • nativePoint
        (jacobianOfAffine (glvSignedPoint (glvPhi generator) ap.2.negative)) +
      bp.1.magnitude • nativePoint
        (jacobianOfAffine (glvSignedPoint q bp.1.negative)) +
      bp.2.magnitude • nativePoint
        (jacobianOfAffine (glvSignedPoint (glvPhi q) bp.2.negative)) := by
  dsimp only
  unfold jacobianJointMulGlv
  exact nativePoint_glvFourLoop4 _ _ _ _ _ _ _ _
    (signedPoint_valid generator generator_curveValid _)
    (signedPoint_valid (glvPhi generator)
      (phiPoint_valid generator generator_curveValid) _)
    (signedPoint_valid q hq _)
    (signedPoint_valid (glvPhi q) (phiPoint_valid q hq) _)

/-- The executable four-way GLV multiplication refines the usual joint
scalar multiplication when the public key has the required `n`-torsion and
endomorphism properties. -/
theorem nativePoint_jointMulGlv (a b : Nat) (q : Point)
    (hq : curveValid (jacobianOfAffine q))
    (hnq : n • nativePoint (jacobianOfAffine q) = 0)
    (hphi : nativePoint (jacobianOfAffine (glvPhi q)) =
      glvLambda • nativePoint (jacobianOfAffine q)) :
    nativePoint (jacobianJointMulGlv a b q) =
      a • nativePoint (jacobianOfAffine generator) +
      b • nativePoint (jacobianOfAffine q) := by
  let ap := glvSplit a
  let bp := glvSplit b
  have hphiG : nativePoint (jacobianOfAffine (glvPhi generator)) =
      glvLambda • nativePoint (jacobianOfAffine generator) := by
    rw [← EcdsaRef.GLV.generator_phi_nativePoint,
      EcdsaRef.GLV.secp256k1Phi_generator]
  have hna : n • nativePoint (jacobianOfAffine generator) = 0 :=
    generator_nsmul_order
  rw [nativePoint_jointMulGlv_expanded a b q hq]
  rw [signedPoint_nativePoint generator generator_curveValid,
    signedPoint_nativePoint (glvPhi generator)
      (phiPoint_valid generator generator_curveValid),
    signedPoint_nativePoint q hq,
    signedPoint_nativePoint (glvPhi q) (phiPoint_valid q hq)]
  rw [hphiG, hphi]
  rw [show ap.1.magnitude •
      (if ap.1.negative then -nativePoint (jacobianOfAffine generator)
       else nativePoint (jacobianOfAffine generator)) +
      ap.2.magnitude •
        (if ap.2.negative then -(glvLambda • nativePoint (jacobianOfAffine generator))
         else glvLambda • nativePoint (jacobianOfAffine generator)) =
      a • nativePoint (jacobianOfAffine generator) from
      glvSplit_action _ hna a]
  rw [add_assoc]
  exact congrArg (a • nativePoint (jacobianOfAffine generator) + ·)
    (glvSplit_action _ hnq b)

private theorem run_option_check (o : Option Nat) :
    (match o with
      | none => (pure false : Id Bool)
      | some x => (pure (x % n == sigR) : Id Bool)).run =
    (match o with
      | none => false
      | some x => x % n == sigR) := by
  cases o <;> rfl

theorem verifyJointGlv_eq_mathematical (q : Point) (z : Nat)
    (hq : curveValid (jacobianOfAffine q))
    (hnq : n • nativePoint (jacobianOfAffine q) = 0)
    (hphi : nativePoint (jacobianOfAffine (glvPhi q)) =
      glvLambda • nativePoint (jacobianOfAffine q)) :
    verifyJointGlv q z = pointXCheck (mathematicalVerificationPoint q z) := by
  have hR : sigR ≠ 0 ∧ sigR < n := by decide
  have hS : sigS ≠ 0 ∧ sigS < n ∧ sigS ≤ n / 2 := by decide
  have hguard : ¬((n ≤ sigR ∨ n ≤ sigS) ∨ n / 2 < sigS) := by omega
  unfold verifyJointGlv
  simp [hR.1, hS.1, hguard]
  let t := jacobianJointMulGlv
    (z * inverse sigS n % n) (sigR * inverse sigS n % n) q
  have ht : curveValid t := jointMulGlv_curveValid _ _ q hq
  have hpoint : nativePoint t = mathematicalVerificationPoint q z := by
    unfold mathematicalVerificationPoint
    rw [← verifier_u₁_eq z, ← verifier_u₂_eq]
    exact nativePoint_jointMulGlv _ _ q hq hnq hphi
  exact (run_option_check (jacobianAffineX? t)).trans
    ((pointXCheck_native t ht).symm.trans (congrArg pointXCheck hpoint))

theorem generated_key_conditions (q : Point)
    (hq : curveValid (jacobianOfAffine q)) (d : Nat)
    (hgen : nativePoint (jacobianOfAffine q) =
      d • nativePoint (jacobianOfAffine generator)) :
    n • nativePoint (jacobianOfAffine q) = 0 ∧
      nativePoint (jacobianOfAffine (glvPhi q)) =
        glvLambda • nativePoint (jacobianOfAffine q) := by
  constructor
  · rw [hgen, smul_comm]
    simp [generator_nsmul_order]
  · rw [← phiPoint_nativePoint q hq, hgen]
    exact EcdsaRef.GLV.secp256k1Phi_generator_multiple d

theorem verifyJointGlv_eq_verifyJointJacobian_of_generated
    (q : Point) (z d : Nat)
    (hq : curveValid (jacobianOfAffine q))
    (hgen : nativePoint (jacobianOfAffine q) =
      d • nativePoint (jacobianOfAffine generator)) :
    verifyJointGlv q z = verifyJointJacobian q z := by
  obtain ⟨hnq, hphi⟩ := generated_key_conditions q hq d hgen
  have hcurve : (q.y : ZMod p) ^ 2 = (q.x : ZMod p) ^ 3 + 7 := by
    simpa [jacobianOfAffine, EcdsaRef.Jacobian.onProjectiveCurve]
      using hq.2.resolve_left (by simp [jacobianOfAffine])
  rw [verifyJointGlv_eq_mathematical q z hq hnq hphi,
    verifyJointJacobian_eq_mathematical q z hq.1.1 hq.1.2.1 hcurve]

end EcdsaRef.GLVVerifier
