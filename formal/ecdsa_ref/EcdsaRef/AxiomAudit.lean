import Lean
import EcdsaRef
import EcdsaRef.ScalarCrossing
import EcdsaRef.ProjectiveX
import EcdsaRef.Jacobian
import EcdsaRef.MathlibBridge
import EcdsaRef.NativeBridge
import EcdsaRef.DoubleAndAdd
import EcdsaRef.AffineBridge
import EcdsaRef.InverseBridge
import EcdsaRef.Primality
import EcdsaRef.GLV
import EcdsaRef.GLVSplit
import EcdsaRef.GLVLoop
import EcdsaRef.GLVPoint
import EcdsaRef.GLVScalar
import EcdsaRef.GLVVerifier
import EcdsaRef.AlgebraicECDSA
import EcdsaRef.FixedField9Bounds
import EcdsaRef.ToyOracle
import EcdsaRef.Toy79Oracle

/-!
# Axiom audit for the ECDSA reference

Building this module checks every theorem declared in this package (modules
`EcdsaRef.*`, `NativeSecpVerify`, `FixedField9`, `NativeCrossing.*` and the
two `spec/` libraries), including private theorems under their user-facing
name. It fails the build when:

* a theorem depends on an axiom other than `propext`, `Classical.choice`,
  `Quot.sound` or the compiler trust base below, or
* a theorem depends on the compiler trust base (`Lean.ofReduceBool`,
  `Lean.trustCompiler`, or an axiom that `native_decide` generates) and is
  not in `nativeTrustAllowlist`.

The allowlist is the exact set of theorems that rest on `native_decide` today
(see "Trust base" in README.md). Adding a theorem to it widens the trust base
and needs the same review as adding `native_decide`. A listed theorem that no
longer needs the trust base is reported so the list can shrink.
-/

namespace EcdsaRef.AxiomAudit

open Lean Elab Command

/-- Theorems allowed to depend on the compiler trust base. -/
def nativeTrustAllowlist : List Name := [
  `EcdsaRef.AffineBridge.addWith_distinct_cast,
  `EcdsaRef.AffineBridge.addWith_distinct_refines,
  `EcdsaRef.AffineBridge.addWith_opposite_refines,
  `EcdsaRef.AffineBridge.addWith_refines,
  `EcdsaRef.AffineBridge.addWith_tangent_cast,
  `EcdsaRef.AffineBridge.addWith_tangent_refines,
  `EcdsaRef.AffineBridge.cast_ne_of_canonical,
  `EcdsaRef.AffineBridge.curve_check_of_valid,
  `EcdsaRef.AffineBridge.decode.eq_1,
  `EcdsaRef.AffineBridge.decode.eq_2,
  `EcdsaRef.AffineBridge.decode_some,
  `EcdsaRef.AffineBridge.instFactPrimeP_ecdsaRef,
  `EcdsaRef.AffineBridge.mulLoopWith_correct,
  `EcdsaRef.AffineBridge.mulWith_correct,
  `EcdsaRef.AffineBridge.pointXCheckFor_decode,
  `EcdsaRef.AffineBridge.pointXCheck_decode,
  `EcdsaRef.AffineBridge.same_x_not_opposite_same_y,
  `EcdsaRef.AffineBridge.valid.eq_1,
  `EcdsaRef.AffineBridge.valid.eq_2,
  `EcdsaRef.AffineBridge.valid_canonical,
  `EcdsaRef.AffineBridge.verify_eq_mathematical,
  `EcdsaRef.AlgebraicECDSA.acceptsProfile.eq_1,
  `EcdsaRef.AlgebraicECDSA.basePoint.eq_1,
  `EcdsaRef.AlgebraicECDSA.basePoint_order,
  `EcdsaRef.AlgebraicECDSA.instFactPrimeN_ecdsaRef,
  `EcdsaRef.AlgebraicECDSA.instFactPrimeP_ecdsaRef,
  `EcdsaRef.AlgebraicECDSA.mathematicalPointFor_eq_verificationPoint,
  `EcdsaRef.AlgebraicECDSA.mathematicalVerificationPoint_eq,
  `EcdsaRef.AlgebraicECDSA.pointCheck_iff_accepts,
  `EcdsaRef.AlgebraicECDSA.pointOfScalar.eq_1,
  `EcdsaRef.AlgebraicECDSA.pointOfScalar_mul,
  `EcdsaRef.AlgebraicECDSA.pointOfScalar_natCast,
  `EcdsaRef.AlgebraicECDSA.pointOfScalar_order,
  `EcdsaRef.AlgebraicECDSA.pointXCheckFor.eq_1,
  `EcdsaRef.AlgebraicECDSA.pointXCheckFor_iff_accepts,
  `EcdsaRef.AlgebraicECDSA.pointXCheckFor_iff_exists,
  `EcdsaRef.AlgebraicECDSA.pointXCheckFor_native,
  `EcdsaRef.AlgebraicECDSA.pointXCheck_iff_exists,
  `EcdsaRef.AlgebraicECDSA.scalarHom_val,
  `EcdsaRef.AlgebraicECDSA.scalar_identity_from_charles,
  `EcdsaRef.AlgebraicECDSA.scalar_nonzero_of_range,
  `EcdsaRef.AlgebraicECDSA.signing_accepts,
  `EcdsaRef.AlgebraicECDSA.signing_point_correct,
  `EcdsaRef.AlgebraicECDSA.verificationPoint_eq_nonce,
  `EcdsaRef.AlgebraicECDSA.verifierU₁For_eq,
  `EcdsaRef.AlgebraicECDSA.verifierU₂For_eq,
  `EcdsaRef.AlgebraicECDSA.verifier_iff_acceptsProfile,
  `EcdsaRef.AlgebraicECDSA.verifyAffineFor_eq_mathematical,
  `EcdsaRef.AlgebraicECDSA.verifyAffineFor_iff_acceptsProfile,
  `EcdsaRef.AlgebraicECDSA.verifyAffine_iff_accepts,
  `EcdsaRef.AlgebraicECDSA.verifyGlvFor_accepts_of_signing,
  `EcdsaRef.AlgebraicECDSA.verifyGlvFor_eq_mathematical,
  `EcdsaRef.AlgebraicECDSA.verifyGlvFor_iff_acceptsProfile,
  `EcdsaRef.AlgebraicECDSA.verifyJacobian_iff_accepts,
  `EcdsaRef.AlgebraicECDSA.verifyJointFor_accepts_of_signing,
  `EcdsaRef.AlgebraicECDSA.verifyJointFor_eq_mathematical,
  `EcdsaRef.AlgebraicECDSA.verifyJointFor_iff_acceptsProfile,
  `EcdsaRef.AlgebraicECDSA.verifyJointGlv_accepts_of_signing,
  `EcdsaRef.AlgebraicECDSA.verifyJointGlv_iff_accepts,
  `EcdsaRef.AlgebraicECDSA.verifyJointJacobian_accepts_of_signing,
  `EcdsaRef.AlgebraicECDSA.verifyJointJacobian_iff_accepts,
  `EcdsaRef.GLV.generator_glv_nativePoint_eq,
  `EcdsaRef.GLV.generator_glv_normalized_x,
  `EcdsaRef.GLV.generator_glv_normalized_y,
  `EcdsaRef.GLV.generator_phi_nativePoint,
  `EcdsaRef.GLV.instFactPrimeP_ecdsaRef,
  `EcdsaRef.GLV.secp256k1Phi.eq_1,
  `EcdsaRef.GLV.secp256k1Phi_generator,
  `EcdsaRef.GLV.secp256k1Phi_generator_multiple,
  `EcdsaRef.GLV.secp256k1Phi_on_generated,
  `EcdsaRef.GLV.secp256k1_beta_cube,
  `EcdsaRef.GLV.secp256k1_beta_nontrivial,
  `EcdsaRef.GLV.secp256k1_lambda_cube,
  `EcdsaRef.GLV.secp256k1_lambda_nontrivial,
  `EcdsaRef.GLV.secp256k1_phi_mathlib_equation,
  `EcdsaRef.GLV.secp256k1_phi_on_curve,
  `EcdsaRef.GLVLoop.glvFold_point,
  `EcdsaRef.GLVLoop.glvFourEntry_point_fold,
  `EcdsaRef.GLVLoop.glvFourTable_point,
  `EcdsaRef.GLVLoop.instFactPrimeP_ecdsaRef,
  `EcdsaRef.GLVLoop.nativePoint_fourLoop,
  `EcdsaRef.GLVLoop.nativePoint_glvFourLoop,
  `EcdsaRef.GLVLoop.nativePoint_glvFourLoop4,
  `EcdsaRef.GLVPoint.generator_nsmul_order,
  `EcdsaRef.GLVPoint.instFactPrimeP_ecdsaRef,
  `EcdsaRef.GLVPoint.phiPoint_nativePoint,
  `EcdsaRef.GLVPoint.phiPoint_valid,
  `EcdsaRef.GLVPoint.signedPoint_nativePoint,
  `EcdsaRef.GLVPoint.signedPoint_valid,
  `EcdsaRef.GLVPoint.signedY_cast,
  `EcdsaRef.GLVVerifier.generated_key_conditions,
  `EcdsaRef.GLVVerifier.instFactPrimeN_ecdsaRef,
  `EcdsaRef.GLVVerifier.instFactPrimeP_ecdsaRef,
  `EcdsaRef.GLVVerifier.jointMulGlv_curveValid,
  `EcdsaRef.GLVVerifier.nativePoint_jointMulGlv,
  `EcdsaRef.GLVVerifier.nativePoint_jointMulGlv_expanded,
  `EcdsaRef.GLVVerifier.verifyJointGlv_eq_mathematical,
  `EcdsaRef.GLVVerifier.verifyJointGlv_eq_verifyJointJacobian_of_generated,
  `EcdsaRef.InverseBridge.inverse_n_correct,
  `EcdsaRef.InverseBridge.inverse_p_correct,
  `EcdsaRef.MathlibBridge.cast_s_eq_of_native_s_eq,
  `EcdsaRef.MathlibBridge.cast_s_ne_of_native_s_ne,
  `EcdsaRef.MathlibBridge.cast_u_eq_of_native_u_eq,
  `EcdsaRef.MathlibBridge.cast_u_ne_of_native_u_ne,
  `EcdsaRef.MathlibBridge.cast_y_ne_zero_of_curveValid,
  `EcdsaRef.MathlibBridge.cast_z_ne_zero_of_curveValid,
  `EcdsaRef.MathlibBridge.instFactPrimeN_ecdsaRef,
  `EcdsaRef.MathlibBridge.instFactPrimeP_ecdsaRef,
  `EcdsaRef.MathlibBridge.jacobianAffineX?_correct,
  `EcdsaRef.MathlibBridge.jointMul_curveValid,
  `EcdsaRef.MathlibBridge.nativePoint.eq_1,
  `EcdsaRef.MathlibBridge.nativePoint_add,
  `EcdsaRef.MathlibBridge.nativePoint_double,
  `EcdsaRef.MathlibBridge.nativePoint_generator_mul,
  `EcdsaRef.MathlibBridge.nativePoint_jointDigit,
  `EcdsaRef.MathlibBridge.nativePoint_jointLoop,
  `EcdsaRef.MathlibBridge.nativePoint_jointMul,
  `EcdsaRef.MathlibBridge.nativePoint_mul,
  `EcdsaRef.MathlibBridge.nativePoint_of_valid,
  `EcdsaRef.MathlibBridge.nativePoint_verification_combination,
  `EcdsaRef.MathlibBridge.nativePoint_zero,
  `EcdsaRef.MathlibBridge.nativeToPoint.congr_simp,
  `EcdsaRef.MathlibBridge.nativeToPoint.eq_1,
  `EcdsaRef.MathlibBridge.nativeToPoint_add,
  `EcdsaRef.MathlibBridge.nativeToPoint_add_distinct,
  `EcdsaRef.MathlibBridge.nativeToPoint_add_left_zero,
  `EcdsaRef.MathlibBridge.nativeToPoint_add_right_zero,
  `EcdsaRef.MathlibBridge.nativeToPoint_add_same_u_opposite_s,
  `EcdsaRef.MathlibBridge.nativeToPoint_add_same_u_same_s,
  `EcdsaRef.MathlibBridge.nativeToPoint_double,
  `EcdsaRef.MathlibBridge.nativeToPoint_double_nonzero,
  `EcdsaRef.MathlibBridge.nativeToPoint_double_y_zero,
  `EcdsaRef.MathlibBridge.nativeToPoint_double_z_zero,
  `EcdsaRef.MathlibBridge.nativeToPoint_eq_of_same_u_same_s,
  `EcdsaRef.MathlibBridge.nativeToPoint_of_z_zero,
  `EcdsaRef.MathlibBridge.nativeToPoint_zero,
  `EcdsaRef.MathlibBridge.pointX?.eq_1,
  `EcdsaRef.MathlibBridge.pointX?.eq_2,
  `EcdsaRef.MathlibBridge.pointX?.match_1.eq_1,
  `EcdsaRef.MathlibBridge.pointX?.match_1.eq_2,
  `EcdsaRef.MathlibBridge.pointX?_native,
  `EcdsaRef.MathlibBridge.pointXCheck.eq_1,
  `EcdsaRef.MathlibBridge.pointXCheck_native,
  `EcdsaRef.MathlibBridge.secp_discriminant_ne_zero,
  `EcdsaRef.MathlibBridge.secp_two_ne_zero,
  `EcdsaRef.MathlibBridge.sigS_ne_zero_field,
  `EcdsaRef.MathlibBridge.verifier_u₁_eq,
  `EcdsaRef.MathlibBridge.verifier_u₂_eq,
  `EcdsaRef.MathlibBridge.verifyJacobian_eq_mathematical,
  `EcdsaRef.MathlibBridge.verifyJointJacobian_eq_mathematical,
  `EcdsaRef.MathlibBridge.verifyJointJacobian_eq_verifyJacobian,
  `EcdsaRef.Primality.prime_107361793816595537,
  `EcdsaRef.Primality.prime_107590001,
  `EcdsaRef.Primality.prime_115792089237316195423570985008687907852837564279074904382605163141518161494337,
  `EcdsaRef.Primality.prime_115792089237316195423570985008687907853269984665640564039457584007908834671663,
  `EcdsaRef.Primality.prime_1206781,
  `EcdsaRef.Primality.prime_132896956044521568488119,
  `EcdsaRef.Primality.prime_13331831,
  `EcdsaRef.Primality.prime_1627771,
  `EcdsaRef.Primality.prime_173378833005251801,
  `EcdsaRef.Primality.prime_174723607534414371449,
  `EcdsaRef.Primality.prime_205115282021455665897114700593932402728804164701536103180137503955397371,
  `EcdsaRef.Primality.prime_22149492674086928081353,
  `EcdsaRef.Primality.prime_255515944373312847190720520512484175977,
  `EcdsaRef.Primality.prime_29047611873442575647497758179,
  `EcdsaRef.Primality.prime_297159362677,
  `EcdsaRef.Primality.prime_341948486974166000522343609283189,
  `EcdsaRef.Primality.prime_44706919,
  `EcdsaRef.Primality.prime_4681609,
  `EcdsaRef.Primality.prime_545358713,
  `EcdsaRef.Primality.prime_7240687,
  `EcdsaRef.Primality.secp256k1_n_prime,
  `EcdsaRef.Primality.secp256k1_p_prime
]

def kernelAxioms : List Name := [``propext, ``Classical.choice, ``Quot.sound]

def isNativeAxiom (n : Name) : Bool :=
  n == `Lean.ofReduceBool || n == `Lean.trustCompiler ||
    n.components.any (· == `_native)

def auditedModule (m : Name) : Bool :=
  m.getRoot == `EcdsaRef || m == `NativeSecpVerify || m == `FixedField9 ||
    m.getRoot == `NativeCrossing || m == `ecdsa_algebra_proofs ||
    m == `silverfire_field_bv_proofs

elab "#audit_ecdsa_ref_axioms" : command => do
  let env ← getEnv
  let mut thms : Array Name := #[]
  for (n, ci) in env.constants.toList do
    if let .thmInfo _ := ci then
      if let some idx := env.getModuleIdxFor? n then
        -- Private theorems are audited under their user-facing name.
        let key := (privateToUserName? n).getD n
        if auditedModule env.header.moduleNames[idx.toNat]! && !key.isInternal then
          thms := thms.push n
  let allow := Std.HashSet.ofList nativeTrustAllowlist
  let mut errors : Array String := #[]
  let mut native : Array Name := #[]
  for n in thms do
    let axs ← liftCoreM <| collectAxioms n
    let bad := axs.filter fun a => !(kernelAxioms.contains a) && !isNativeAxiom a
    unless bad.isEmpty do
      errors := errors.push s!"{n} depends on unexpected axioms {bad.toList}"
    if axs.any isNativeAxiom then
      let key := (privateToUserName? n).getD n
      native := native.push key
      unless allow.contains key do
        errors := errors.push s!"{key} depends on the compiler trust base and is not allowlisted"
  let nativeSet := Std.HashSet.ofArray native
  for n in nativeTrustAllowlist do
    unless nativeSet.contains n do
      logInfo m!"{n} is allowlisted but no longer needs the compiler trust base"
  unless errors.isEmpty do
    throwError (String.intercalate "\n" errors.toList)
  logInfo m!"axiom audit passed: {thms.size} theorems, {native.size} use the compiler trust base"

#audit_ecdsa_ref_axioms

end EcdsaRef.AxiomAudit
