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
name. The build fails when any of these is false:

* Every theorem uses only `propext`, `Classical.choice`, `Quot.sound` and the
  auxiliary axioms that `native_decide` generated (below). Any other axiom,
  including `Lean.ofReduceBool`, `Lean.trustCompiler` and any hand-written axiom
  whose name contains `_native`, fails.
* An accepted `native_decide` axiom is private, is named
  `<owner>._native.native_decide.ax_*`, has type `decide P = true`, and is
  declared in the module of its owner. The owner is a theorem in
  `nativeDecideOwners`, and the owner has exactly the listed number of such
  axioms.
* Only theorems in `nativeTrustAllowlist` use those axioms, and every listed
  theorem exists, is a theorem and still uses them (the list is exact).
* Every declaration in `headlineTheorems` exists and is a theorem.

Adding a `native_decide` proof, or a theorem to either list, widens the trust
base and needs the same review as the proof itself. See "Trust base" in
README.md.
-/

namespace EcdsaRef.AxiomAudit

open Lean Elab Command

/-- Theorems whose proofs call `native_decide`, with the number of auxiliary
    axioms each one generates. -/
def nativeDecideOwners : List (Name × Nat) := [
  (`EcdsaRef.GLV.generator_glv_nativePoint_eq, 4),
  (`EcdsaRef.GLV.generator_glv_normalized_x, 1),
  (`EcdsaRef.GLV.generator_glv_normalized_y, 1),
  (`EcdsaRef.GLV.generator_phi_nativePoint, 3),
  (`EcdsaRef.GLV.secp256k1_beta_cube, 1),
  (`EcdsaRef.GLV.secp256k1_beta_nontrivial, 1),
  (`EcdsaRef.GLV.secp256k1_lambda_cube, 1),
  (`EcdsaRef.GLV.secp256k1_lambda_nontrivial, 1),
  (`EcdsaRef.GLVPoint.generator_nsmul_order, 1),
  (`EcdsaRef.Primality.prime_107361793816595537, 8),
  (`EcdsaRef.Primality.prime_107590001, 12),
  (`EcdsaRef.Primality.prime_115792089237316195423570985008687907852837564279074904382605163141518161494337, 13),
  (`EcdsaRef.Primality.prime_115792089237316195423570985008687907853269984665640564039457584007908834671663, 6),
  (`EcdsaRef.Primality.prime_1206781, 6),
  (`EcdsaRef.Primality.prime_132896956044521568488119, 4),
  (`EcdsaRef.Primality.prime_13331831, 5),
  (`EcdsaRef.Primality.prime_1627771, 6),
  (`EcdsaRef.Primality.prime_173378833005251801, 9),
  (`EcdsaRef.Primality.prime_174723607534414371449, 9),
  (`EcdsaRef.Primality.prime_205115282021455665897114700593932402728804164701536103180137503955397371, 10),
  (`EcdsaRef.Primality.prime_22149492674086928081353, 7),
  (`EcdsaRef.Primality.prime_255515944373312847190720520512484175977, 14),
  (`EcdsaRef.Primality.prime_29047611873442575647497758179, 6),
  (`EcdsaRef.Primality.prime_297159362677, 8),
  (`EcdsaRef.Primality.prime_341948486974166000522343609283189, 8),
  (`EcdsaRef.Primality.prime_44706919, 5),
  (`EcdsaRef.Primality.prime_4681609, 7),
  (`EcdsaRef.Primality.prime_545358713, 7),
  (`EcdsaRef.Primality.prime_7240687, 4)
]

/-- Theorems allowed to depend on the `native_decide` axioms (exact set). -/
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

/-- Headline results; each must exist as a theorem. -/
def headlineTheorems : List Name := [
  `EcdsaRef.AffineBridge.verify_eq_mathematical,
  `EcdsaRef.AlgebraicECDSA.verifyAffineFor_eq_mathematical,
  `EcdsaRef.AlgebraicECDSA.verifyAffineFor_iff_acceptsProfile,
  `EcdsaRef.AlgebraicECDSA.verifyAffine_iff_accepts,
  `EcdsaRef.AlgebraicECDSA.verifyGlvFor_eq_mathematical,
  `EcdsaRef.AlgebraicECDSA.verifyGlvFor_iff_acceptsProfile,
  `EcdsaRef.AlgebraicECDSA.verifyJacobian_iff_accepts,
  `EcdsaRef.AlgebraicECDSA.verifyJointFor_eq_mathematical,
  `EcdsaRef.AlgebraicECDSA.verifyJointFor_iff_acceptsProfile,
  `EcdsaRef.AlgebraicECDSA.verifyJointGlv_iff_accepts,
  `EcdsaRef.AlgebraicECDSA.verifyJointJacobian_iff_accepts,
  `EcdsaRef.GLVPoint.generator_nsmul_order,
  `EcdsaRef.GLVVerifier.verifyJointGlv_eq_mathematical,
  `EcdsaRef.GLVVerifier.verifyJointGlv_eq_verifyJointJacobian_of_generated,
  `EcdsaRef.MathlibBridge.verifyJacobian_eq_mathematical,
  `EcdsaRef.MathlibBridge.verifyJointJacobian_eq_mathematical,
  `EcdsaRef.MathlibBridge.verifyJointJacobian_eq_verifyJacobian,
  `EcdsaRef.Primality.secp256k1_n_prime,
  `EcdsaRef.Primality.secp256k1_p_prime
]

def kernelAxioms : List Name := [``propext, ``Classical.choice, ``Quot.sound]

def auditedModule (m : Name) : Bool :=
  m.getRoot == `EcdsaRef || m == `NativeSecpVerify || m == `FixedField9 ||
    m.getRoot == `NativeCrossing || m == `ecdsa_algebra_proofs ||
    m == `silverfire_field_bv_proofs

/-- User-facing name of a possibly private declaration. -/
def userName (n : Name) : Name := (privateToUserName? n).getD n

/-- `some owner` when `n` is named `owner._native.native_decide.ax_*`. -/
def nativeDecideOwner? (n : Name) : Option Name :=
  match (userName n).components.reverse with
  | ax :: nd :: nat :: rest =>
      if nat == `_native && nd == `native_decide &&
          (ax.toString.startsWith "ax_") && !rest.isEmpty then
        some (Name.fromComponents rest.reverse)
      else none
  | _ => none

/-- `decide P = true`, the statement `native_decide` turns into an axiom. -/
def isDecideEqTrue (t : Expr) : Bool :=
  match t.eq? with
  | some (ty, lhs, rhs) =>
      ty.isConstOf ``Bool && lhs.isAppOf ``Decidable.decide && rhs.isConstOf ``Bool.true
  | none => false

elab "#audit_ecdsa_ref_axioms" : command => do
  let env ← getEnv
  let moduleOf (n : Name) : Option Name :=
    (env.getModuleIdxFor? n).map fun idx => env.header.moduleNames[idx.toNat]!
  let mut errors : Array String := #[]
  -- Declarations of this package by user-facing name.
  let mut decls : Std.HashMap Name ConstantInfo := {}
  let mut thms : Array Name := #[]
  for (n, ci) in env.constants.toList do
    if let some m := moduleOf n then
      if auditedModule m then
        let key := userName n
        unless key.isInternal do
          if let .thmInfo _ := ci then
            decls := decls.insert key ci
            thms := thms.push n
          else if nativeDecideOwner? n |>.isNone then
            decls := decls.insert key ci
  -- Accepted native_decide axioms: genuine shape, listed owner, exact count.
  let owners := Std.HashMap.ofList nativeDecideOwners
  let mut accepted : Std.HashSet Name := {}
  let mut counts : Std.HashMap Name Nat := {}
  for (n, ci) in env.constants.toList do
    if let .axiomInfo _ := ci then
      if let some owner := nativeDecideOwner? n then
        let some m := moduleOf n | continue
        unless auditedModule m do continue
        let ok := isPrivateName n && owners.contains owner &&
          isDecideEqTrue ci.type &&
          (match decls.get? owner with
           | some oci => oci.isTheorem && moduleOf oci.name == some m
           | none => false)
        if ok then
          accepted := accepted.insert n
          counts := counts.insert owner (counts.getD owner 0 + 1)
        else
          errors := errors.push s!"{n} is not an accepted native_decide axiom"
  for (owner, expected) in nativeDecideOwners do
    let actual := counts.getD owner 0
    unless actual == expected do
      errors := errors.push
        s!"{owner} has {actual} native_decide axioms, expected {expected}"
  -- Every theorem: only kernel axioms, plus accepted ones if allowlisted.
  let allow := Std.HashSet.ofList nativeTrustAllowlist
  let mut native : Std.HashSet Name := {}
  for n in thms do
    let key := userName n
    let axs ← liftCoreM <| collectAxioms n
    let bad := axs.filter fun a => !(kernelAxioms.contains a) && !accepted.contains a
    unless bad.isEmpty do
      errors := errors.push s!"{key} depends on unexpected axioms {bad.toList.map userName}"
    if axs.any accepted.contains then
      native := native.insert key
      unless allow.contains key do
        errors := errors.push s!"{key} depends on native_decide axioms and is not allowlisted"
  for n in nativeTrustAllowlist do
    match decls.get? n with
    | some ci =>
        unless ci.isTheorem do
          errors := errors.push s!"allowlisted {n} is not a theorem"
        unless native.contains n do
          errors := errors.push s!"allowlisted {n} no longer uses native_decide axioms; remove it"
    | none => errors := errors.push s!"allowlisted {n} does not exist"
  for n in headlineTheorems do
    match decls.get? n with
    | some ci =>
        unless ci.isTheorem do errors := errors.push s!"headline {n} is not a theorem"
    | none => errors := errors.push s!"headline {n} does not exist"
  unless errors.isEmpty do
    throwError (String.intercalate "\n" errors.toList)
  logInfo m!"axiom audit passed: {thms.size} theorems, {native.size} use {accepted.size} native_decide axioms from {nativeDecideOwners.length} proofs"

#audit_ecdsa_ref_axioms

end EcdsaRef.AxiomAudit
