module

public import EcdsaRef.Jacobian
public import EcdsaRef.NativeBridge
public import Mathlib.AlgebraicGeometry.EllipticCurve.Affine.Point
public import Mathlib.AlgebraicGeometry.EllipticCurve.Jacobian.Point
public import Mathlib.Algebra.Field.ZMod
import Mathlib.Tactic

@[expose] public section

/-! A coordinate-level abstraction into Mathlib's affine point type. -/

namespace EcdsaRef.MathlibBridge

variable {F : Type*} [Field F] [DecidableEq F]

def shortCurve (B : F) : WeierstrassCurve.Affine F :=
  { a₁ := 0, a₂ := 0, a₃ := 0, a₄ := 0, a₆ := B }

/-- Mathlib's already-proved additive equivalence between its Jacobian
    point classes and affine points on the same Weierstrass curve. -/
noncomputable def mathlibJacobianAffineEquiv (B : F) :
    (shortCurve B).toJacobian.Point ≃+ (shortCurve B).Point :=
  WeierstrassCurve.Jacobian.Point.toAffineAddEquiv (shortCurve B).toJacobian

omit [DecidableEq F] in
theorem shortCurve_equation_iff (B x y : F) :
    (shortCurve B).Equation x y ↔ EcdsaRef.Jacobian.onAffineCurve B x y := by
  simp [WeierstrassCurve.Affine.equation_iff, shortCurve,
    EcdsaRef.Jacobian.onAffineCurve]

/-- A finite Jacobian triple maps to its normalized affine point; a triple
    with zero scale maps to infinity. The discriminant premise is kept
    explicit so the map cannot silently assume a field characteristic. -/
noncomputable def toPoint (B : F)
    (hΔ : (shortCurve B).Δ ≠ 0)
    (X Y Z : F)
    (hvalid : Z = 0 ∨ EcdsaRef.Jacobian.onProjectiveCurve B X Y Z) :
    (shortCurve B).Point :=
  if hz : Z = 0 then 0
  else
    .some (X / Z ^ 2) (Y / Z ^ 3)
      ((shortCurve B).equation_iff_nonsingular_of_Δ_ne_zero hΔ |>.mp
        ((shortCurve_equation_iff B _ _).mpr
          (EcdsaRef.Jacobian.normalize_onAffineCurve B X Y Z hz
            (hvalid.resolve_left hz))))

@[simp]
theorem toPoint_zero (B : F) (hΔ : (shortCurve B).Δ ≠ 0)
    (X Y : F) :
    toPoint B hΔ X Y 0 (Or.inl rfl) = 0 := by
  simp [toPoint]

theorem toPoint_finite (B : F) (hΔ : (shortCurve B).Δ ≠ 0)
    (X Y Z : F) (hz : Z ≠ 0)
    (hvalid : Z = 0 ∨ EcdsaRef.Jacobian.onProjectiveCurve B X Y Z) :
    ∃ h : (shortCurve B).Nonsingular (X / Z ^ 2) (Y / Z ^ 3),
      toPoint B hΔ X Y Z hvalid =
        .some (X / Z ^ 2) (Y / Z ^ 3) h := by
  simp only [toPoint, dite_eq_right hz]
  refine ⟨((shortCurve B).equation_iff_nonsingular_of_Δ_ne_zero hΔ).mp ?_, trivial⟩
  exact (shortCurve_equation_iff B _ _).mpr
    (EcdsaRef.Jacobian.normalize_onAffineCurve B X Y Z hz
      (hvalid.resolve_left hz))

/-- Jacobian triples with the same normalized coordinates denote the same
    Mathlib point, regardless of their nonzero scales. -/
theorem toPoint_eq_of_normalized_eq (B : F)
    (hΔ : (shortCurve B).Δ ≠ 0)
    (X₁ Y₁ Z₁ X₂ Y₂ Z₂ : F)
    (h₁ : Z₁ = 0 ∨ EcdsaRef.Jacobian.onProjectiveCurve B X₁ Y₁ Z₁)
    (h₂ : Z₂ = 0 ∨ EcdsaRef.Jacobian.onProjectiveCurve B X₂ Y₂ Z₂)
    (hz₁ : Z₁ ≠ 0) (hz₂ : Z₂ ≠ 0)
    (hx : X₁ / Z₁ ^ 2 = X₂ / Z₂ ^ 2)
    (hy : Y₁ / Z₁ ^ 3 = Y₂ / Z₂ ^ 3) :
    toPoint B hΔ X₁ Y₁ Z₁ h₁ =
      toPoint B hΔ X₂ Y₂ Z₂ h₂ := by
  rcases toPoint_finite B hΔ X₁ Y₁ Z₁ hz₁ h₁ with ⟨hn₁, he₁⟩
  rcases toPoint_finite B hΔ X₂ Y₂ Z₂ hz₂ h₂ with ⟨hn₂, he₂⟩
  rw [he₁, he₂]
  simp [hx, hy]

theorem shortCurve_secantX (B x₁ y₁ x₂ y₂ : F)
    (hx : x₁ ≠ x₂) :
    (shortCurve B).addX x₁ x₂
      ((shortCurve B).slope x₁ x₂ y₁ y₂) =
      ((y₂ - y₁) / (x₂ - x₁)) ^ 2 - x₁ - x₂ := by
  rw [WeierstrassCurve.Affine.slope_of_X_ne hx]
  simp only [WeierstrassCurve.Affine.addX, shortCurve, zero_mul, sub_zero]
  have hdx : x₂ - x₁ ≠ 0 := sub_ne_zero.mpr (Ne.symm hx)
  field_simp
  ring

theorem shortCurve_secantY (B x₁ y₁ x₂ y₂ : F)
    (hx : x₁ ≠ x₂) :
    (shortCurve B).addY x₁ x₂ y₁
      ((shortCurve B).slope x₁ x₂ y₁ y₂) =
      ((y₂ - y₁) / (x₂ - x₁)) *
        (x₁ - (((y₂ - y₁) / (x₂ - x₁)) ^ 2 - x₁ - x₂)) - y₁ := by
  rw [WeierstrassCurve.Affine.slope_of_X_ne hx]
  simp only [WeierstrassCurve.Affine.addY, WeierstrassCurve.Affine.addX,
    WeierstrassCurve.Affine.negY, WeierstrassCurve.Affine.negAddY,
    shortCurve, zero_mul, sub_zero]
  have hdx : x₂ - x₁ ≠ 0 := sub_ne_zero.mpr (Ne.symm hx)
  field_simp
  ring

/-- The affine secant formulas used by the reference are exactly Mathlib's
    group addition for points with different x-coordinates. -/
theorem shortCurve_secant_groupLaw (B x₁ y₁ x₂ y₂ : F)
    (h₁ : (shortCurve B).Nonsingular x₁ y₁)
    (h₂ : (shortCurve B).Nonsingular x₂ y₂)
    (hx : x₁ ≠ x₂) :
    let x₃ := ((y₂ - y₁) / (x₂ - x₁)) ^ 2 - x₁ - x₂
    let y₃ := ((y₂ - y₁) / (x₂ - x₁)) * (x₁ - x₃) - y₁
    ∃ h₃ : (shortCurve B).Nonsingular x₃ y₃,
      (WeierstrassCurve.Affine.Point.some x₃ y₃ h₃ :
        (shortCurve B).Point) =
      .some x₁ y₁ h₁ + .some x₂ y₂ h₂ := by
  let W := shortCurve B
  let x₃ := ((y₂ - y₁) / (x₂ - x₁)) ^ 2 - x₁ - x₂
  let y₃ := ((y₂ - y₁) / (x₂ - x₁)) * (x₁ - x₃) - y₁
  have hxy : ¬(x₁ = x₂ ∧ y₁ = W.negY x₂ y₂) :=
    fun h => hx h.1
  have hns := W.nonsingular_add h₁ h₂ hxy
  have hX := shortCurve_secantX B x₁ y₁ x₂ y₂ hx
  have hY := shortCurve_secantY B x₁ y₁ x₂ y₂ hx
  have h₃ : W.Nonsingular x₃ y₃ := by
    simpa only [W, x₃, y₃, hX, hY] using hns
  refine ⟨h₃, ?_⟩
  rw [WeierstrassCurve.Affine.Point.add_of_X_ne hx]
  simp only [hX, hY]

/-- A finite output with the secant coordinates denotes Mathlib's sum of
    the two finite input points. This isolates the group-law step from the
    executable coordinate calculations. -/
theorem toPoint_add_of_secant_coordinates (B : F)
    (hΔ : (shortCurve B).Δ ≠ 0)
    (X₁ Y₁ Z₁ X₂ Y₂ Z₂ X₃ Y₃ Z₃ : F)
    (h₁ : Z₁ = 0 ∨ EcdsaRef.Jacobian.onProjectiveCurve B X₁ Y₁ Z₁)
    (h₂ : Z₂ = 0 ∨ EcdsaRef.Jacobian.onProjectiveCurve B X₂ Y₂ Z₂)
    (h₃ : Z₃ = 0 ∨ EcdsaRef.Jacobian.onProjectiveCurve B X₃ Y₃ Z₃)
    (hz₁ : Z₁ ≠ 0) (hz₂ : Z₂ ≠ 0) (hz₃ : Z₃ ≠ 0)
    (hx : X₁ / Z₁ ^ 2 ≠ X₂ / Z₂ ^ 2)
    (hX : X₃ / Z₃ ^ 2 =
      ((Y₂ / Z₂ ^ 3 - Y₁ / Z₁ ^ 3) /
        (X₂ / Z₂ ^ 2 - X₁ / Z₁ ^ 2)) ^ 2 -
        X₁ / Z₁ ^ 2 - X₂ / Z₂ ^ 2)
    (hY : Y₃ / Z₃ ^ 3 =
      ((Y₂ / Z₂ ^ 3 - Y₁ / Z₁ ^ 3) /
        (X₂ / Z₂ ^ 2 - X₁ / Z₁ ^ 2)) *
        (X₁ / Z₁ ^ 2 -
          (((Y₂ / Z₂ ^ 3 - Y₁ / Z₁ ^ 3) /
            (X₂ / Z₂ ^ 2 - X₁ / Z₁ ^ 2)) ^ 2 -
            X₁ / Z₁ ^ 2 - X₂ / Z₂ ^ 2)) -
        Y₁ / Z₁ ^ 3) :
    toPoint B hΔ X₃ Y₃ Z₃ h₃ =
      toPoint B hΔ X₁ Y₁ Z₁ h₁ +
        toPoint B hΔ X₂ Y₂ Z₂ h₂ := by
  rcases toPoint_finite B hΔ X₁ Y₁ Z₁ hz₁ h₁ with ⟨hn₁, he₁⟩
  rcases toPoint_finite B hΔ X₂ Y₂ Z₂ hz₂ h₂ with ⟨hn₂, he₂⟩
  rcases toPoint_finite B hΔ X₃ Y₃ Z₃ hz₃ h₃ with ⟨hn₃, he₃⟩
  rcases shortCurve_secant_groupLaw B
    (X₁ / Z₁ ^ 2) (Y₁ / Z₁ ^ 3)
    (X₂ / Z₂ ^ 2) (Y₂ / Z₂ ^ 3) hn₁ hn₂ hx with ⟨hnSum, hgroup⟩
  rw [he₁, he₂, he₃]
  have hcoords : (WeierstrassCurve.Affine.Point.some
      (X₃ / Z₃ ^ 2) (Y₃ / Z₃ ^ 3) hn₃ :
      (shortCurve B).Point) =
      .some
        (((Y₂ / Z₂ ^ 3 - Y₁ / Z₁ ^ 3) /
          (X₂ / Z₂ ^ 2 - X₁ / Z₁ ^ 2)) ^ 2 -
          X₁ / Z₁ ^ 2 - X₂ / Z₂ ^ 2)
        (((Y₂ / Z₂ ^ 3 - Y₁ / Z₁ ^ 3) /
          (X₂ / Z₂ ^ 2 - X₁ / Z₁ ^ 2)) *
          (X₁ / Z₁ ^ 2 -
            (((Y₂ / Z₂ ^ 3 - Y₁ / Z₁ ^ 3) /
              (X₂ / Z₂ ^ 2 - X₁ / Z₁ ^ 2)) ^ 2 -
              X₁ / Z₁ ^ 2 - X₂ / Z₂ ^ 2)) -
          Y₁ / Z₁ ^ 3)
        hnSum := by
    simp [hX, hY]
  exact hcoords.trans hgroup

/-- Interpret the ordinary Jacobian addition polynomial as a Mathlib point.
    The input curve proofs supply the output curve proof by ring algebra. -/
noncomputable def polynomialAddPoint (B : F)
    (hΔ : (shortCurve B).Δ ≠ 0)
    (X₁ Y₁ Z₁ X₂ Y₂ Z₂ : F)
    (h₁ : EcdsaRef.Jacobian.onProjectiveCurve B X₁ Y₁ Z₁)
    (h₂ : EcdsaRef.Jacobian.onProjectiveCurve B X₂ Y₂ Z₂) :
    (shortCurve B).Point :=
  let u₁ := X₁ * Z₂ ^ 2
  let u₂ := X₂ * Z₁ ^ 2
  let s₁ := Y₁ * Z₂ ^ 3
  let s₂ := Y₂ * Z₁ ^ 3
  toPoint B hΔ
    (EcdsaRef.Jacobian.addX u₁ (u₂ - u₁) (s₂ - s₁))
    (EcdsaRef.Jacobian.addY u₁ s₁ (u₂ - u₁) (s₂ - s₁))
    (EcdsaRef.Jacobian.addZ (u₂ - u₁) Z₁ Z₂)
    (Or.inr (EcdsaRef.Jacobian.add_onProjectiveCurve
      B X₁ Y₁ Z₁ X₂ Y₂ Z₂ h₁ h₂))

/-- For distinct affine x-coordinates, the Jacobian addition polynomial
    denotes exactly Mathlib's group sum. -/
theorem polynomialAddPoint_eq_add_of_distinct (B : F)
    (hΔ : (shortCurve B).Δ ≠ 0)
    (X₁ Y₁ Z₁ X₂ Y₂ Z₂ : F)
    (h₁ : EcdsaRef.Jacobian.onProjectiveCurve B X₁ Y₁ Z₁)
    (h₂ : EcdsaRef.Jacobian.onProjectiveCurve B X₂ Y₂ Z₂)
    (hz₁ : Z₁ ≠ 0) (hz₂ : Z₂ ≠ 0)
    (hx : X₁ / Z₁ ^ 2 ≠ X₂ / Z₂ ^ 2) :
    polynomialAddPoint B hΔ X₁ Y₁ Z₁ X₂ Y₂ Z₂ h₁ h₂ =
      toPoint B hΔ X₁ Y₁ Z₁ (Or.inr h₁) +
        toPoint B hΔ X₂ Y₂ Z₂ (Or.inr h₂) := by
  let u₁ := X₁ * Z₂ ^ 2
  let u₂ := X₂ * Z₁ ^ 2
  let s₁ := Y₁ * Z₂ ^ 3
  let s₂ := Y₂ * Z₁ ^ 3
  let h := u₂ - u₁
  let r := s₂ - s₁
  let X₃ := EcdsaRef.Jacobian.addX u₁ h r
  let Y₃ := EcdsaRef.Jacobian.addY u₁ s₁ h r
  let Z₃ := EcdsaRef.Jacobian.addZ h Z₁ Z₂
  have hsum : EcdsaRef.Jacobian.onProjectiveCurve B X₃ Y₃ Z₃ :=
    EcdsaRef.Jacobian.add_onProjectiveCurve B X₁ Y₁ Z₁ X₂ Y₂ Z₂ h₁ h₂
  have hscale : h = (X₂ / Z₂ ^ 2 - X₁ / Z₁ ^ 2) * (Z₁ * Z₂) ^ 2 := by
    dsimp [h, u₁, u₂]
    field_simp
  have hz₃ : Z₃ ≠ 0 := by
    dsimp [Z₃, EcdsaRef.Jacobian.addZ]
    rw [hscale]
    exact mul_ne_zero
      (mul_ne_zero
        (mul_ne_zero (sub_ne_zero.mpr (Ne.symm hx))
          (pow_ne_zero _ (mul_ne_zero hz₁ hz₂)))
        hz₁)
      hz₂
  have hX : X₃ / Z₃ ^ 2 =
      ((Y₂ / Z₂ ^ 3 - Y₁ / Z₁ ^ 3) /
        (X₂ / Z₂ ^ 2 - X₁ / Z₁ ^ 2)) ^ 2 -
        X₁ / Z₁ ^ 2 - X₂ / Z₂ ^ 2 :=
    EcdsaRef.Jacobian.addX_normalized X₁ Y₁ Z₁ X₂ Y₂ Z₂
      hz₁ hz₂ (sub_ne_zero.mpr (Ne.symm hx))
  have hY : Y₃ / Z₃ ^ 3 =
      ((Y₂ / Z₂ ^ 3 - Y₁ / Z₁ ^ 3) /
        (X₂ / Z₂ ^ 2 - X₁ / Z₁ ^ 2)) *
        (X₁ / Z₁ ^ 2 -
          (((Y₂ / Z₂ ^ 3 - Y₁ / Z₁ ^ 3) /
            (X₂ / Z₂ ^ 2 - X₁ / Z₁ ^ 2)) ^ 2 -
            X₁ / Z₁ ^ 2 - X₂ / Z₂ ^ 2)) -
        Y₁ / Z₁ ^ 3 :=
    EcdsaRef.Jacobian.addY_normalized X₁ Y₁ Z₁ X₂ Y₂ Z₂
      hz₁ hz₂ (sub_ne_zero.mpr (Ne.symm hx))
  change toPoint B hΔ X₃ Y₃ Z₃ (Or.inr hsum) =
    toPoint B hΔ X₁ Y₁ Z₁ (Or.inr h₁) +
      toPoint B hΔ X₂ Y₂ Z₂ (Or.inr h₂)
  exact toPoint_add_of_secant_coordinates B hΔ
    X₁ Y₁ Z₁ X₂ Y₂ Z₂ X₃ Y₃ Z₃
    (Or.inr h₁) (Or.inr h₂) (Or.inr hsum)
    hz₁ hz₂ hz₃ hx hX hY

section SecpConditional

open NativeSecpVerify EcdsaRef.NativeBridge

variable [Fact (Nat.Prime p)]

theorem secp_discriminant_ne_zero :
    (shortCurve (7 : ZMod p)).Δ ≠ 0 := by
  norm_num [shortCurve, WeierstrassCurve.Δ, WeierstrassCurve.b₂,
    WeierstrassCurve.b₄, WeierstrassCurve.b₆, WeierstrassCurve.b₈, p]
  intro h
  have hval : ((21168 : ZMod p).val) = 21168 :=
    ZMod.val_cast_of_lt (by decide)
  rw [h] at hval
  simp at hval

/-- Concrete native-to-Mathlib abstraction, conditional on a certificate
    that the pinned modulus is prime. Curve nonsingularity is proved above. -/
noncomputable def nativeToPoint
    (a : NativeSecpVerify.Jacobian) (ha : curveValid a) :
    (shortCurve (7 : ZMod p)).Point :=
  toPoint (7 : ZMod p) secp_discriminant_ne_zero
    (a.x : ZMod p) (a.y : ZMod p) (a.z : ZMod p)
    (by
      rcases ha.2 with hz | hcurve
      · left
        simp [hz]
      · exact Or.inr hcurve)

@[simp]
theorem nativeToPoint_zero :
    nativeToPoint jacobianZero curveValid_zero = 0 := by
  simp [nativeToPoint, jacobianZero, toPoint]

theorem cast_z_ne_zero_of_curveValid
    (a : NativeSecpVerify.Jacobian)
    (ha : curveValid a) (hz : a.z ≠ 0) :
    (a.z : ZMod p) ≠ 0 := by
  intro hcast
  have hval : ((a.z : ZMod p).val) = a.z :=
    ZMod.val_cast_of_lt ha.1.2.2
  rw [hcast] at hval
  exact hz (by simpa using hval.symm)

theorem cast_u_ne_of_native_u_ne
    (a b : NativeSecpVerify.Jacobian)
    (hu : a.x * b.z ^ 2 % p ≠ b.x * a.z ^ 2 % p) :
    (a.x : ZMod p) * (b.z : ZMod p) ^ 2 ≠
      (b.x : ZMod p) * (a.z : ZMod p) ^ 2 := by
  intro hcast
  apply hu
  exact (ZMod.natCast_eq_natCast_iff'
    (a.x * b.z ^ 2) (b.x * a.z ^ 2) p).mp
    (by simpa only [Nat.cast_mul, Nat.cast_pow] using hcast)

/-- Native distinct-point Jacobian addition denotes Mathlib group addition,
    conditional only on the pinned modulus primality certificate. -/
theorem nativeToPoint_add_distinct
    (a b : NativeSecpVerify.Jacobian)
    (ha : curveValid a) (hb : curveValid b)
    (hza : a.z ≠ 0) (hzb : b.z ≠ 0)
    (hu : a.x * b.z ^ 2 % p ≠ b.x * a.z ^ 2 % p) :
    nativeToPoint (jacobianAdd a b) (curveValid_add a b ha hb) =
      nativeToPoint a ha + nativeToPoint b hb := by
  have hzaF := cast_z_ne_zero_of_curveValid a ha hza
  have hzbF := cast_z_ne_zero_of_curveValid b hb hzb
  have huF := cast_u_ne_of_native_u_ne a b hu
  have hxnorm :
      (a.x : ZMod p) / (a.z : ZMod p) ^ 2 ≠
        (b.x : ZMod p) / (b.z : ZMod p) ^ 2 := by
    intro heq
    apply huF
    field_simp [hzaF, hzbF] at heq
    simpa [mul_comm] using heq
  have hzoutF : ((jacobianAdd a b).z : ZMod p) ≠ 0 := by
    rw [jacobianAdd_z_cast a b hza hzb hu]
    exact mul_ne_zero
      (mul_ne_zero (sub_ne_zero.mpr (Ne.symm huF)) hzaF) hzbF
  have hzout : (jacobianAdd a b).z ≠ 0 := by
    intro hz
    simp [hz] at hzoutF
  have hout := curveValid_add a b ha hb
  have hcurveA := ha.2.resolve_left hza
  have hcurveB := hb.2.resolve_left hzb
  have hcurveOut := hout.2.resolve_left hzout
  have hX :
      ((jacobianAdd a b).x : ZMod p) /
        ((jacobianAdd a b).z : ZMod p) ^ 2 =
      (((b.y : ZMod p) / (b.z : ZMod p) ^ 3 -
          (a.y : ZMod p) / (a.z : ZMod p) ^ 3) /
        ((b.x : ZMod p) / (b.z : ZMod p) ^ 2 -
          (a.x : ZMod p) / (a.z : ZMod p) ^ 2)) ^ 2 -
        (a.x : ZMod p) / (a.z : ZMod p) ^ 2 -
        (b.x : ZMod p) / (b.z : ZMod p) ^ 2 := by
    rw [jacobianAdd_x_cast a b hza hzb hu,
      jacobianAdd_z_cast a b hza hzb hu]
    exact EcdsaRef.Jacobian.addX_normalized
      (a.x : ZMod p) (a.y : ZMod p) (a.z : ZMod p)
      (b.x : ZMod p) (b.y : ZMod p) (b.z : ZMod p)
      hzaF hzbF (sub_ne_zero.mpr (Ne.symm hxnorm))
  have hY :
      ((jacobianAdd a b).y : ZMod p) /
        ((jacobianAdd a b).z : ZMod p) ^ 3 =
      (((b.y : ZMod p) / (b.z : ZMod p) ^ 3 -
          (a.y : ZMod p) / (a.z : ZMod p) ^ 3) /
        ((b.x : ZMod p) / (b.z : ZMod p) ^ 2 -
          (a.x : ZMod p) / (a.z : ZMod p) ^ 2)) *
        ((a.x : ZMod p) / (a.z : ZMod p) ^ 2 -
          ((((b.y : ZMod p) / (b.z : ZMod p) ^ 3 -
              (a.y : ZMod p) / (a.z : ZMod p) ^ 3) /
            ((b.x : ZMod p) / (b.z : ZMod p) ^ 2 -
              (a.x : ZMod p) / (a.z : ZMod p) ^ 2)) ^ 2 -
            (a.x : ZMod p) / (a.z : ZMod p) ^ 2 -
            (b.x : ZMod p) / (b.z : ZMod p) ^ 2)) -
        (a.y : ZMod p) / (a.z : ZMod p) ^ 3 := by
    rw [jacobianAdd_y_cast a b hza hzb hu,
      jacobianAdd_z_cast a b hza hzb hu]
    exact EcdsaRef.Jacobian.addY_normalized
      (a.x : ZMod p) (a.y : ZMod p) (a.z : ZMod p)
      (b.x : ZMod p) (b.y : ZMod p) (b.z : ZMod p)
      hzaF hzbF (sub_ne_zero.mpr (Ne.symm hxnorm))
  change toPoint (7 : ZMod p) secp_discriminant_ne_zero
    ((jacobianAdd a b).x : ZMod p)
    ((jacobianAdd a b).y : ZMod p)
    ((jacobianAdd a b).z : ZMod p) (Or.inr hcurveOut) =
    toPoint (7 : ZMod p) secp_discriminant_ne_zero
      (a.x : ZMod p) (a.y : ZMod p) (a.z : ZMod p)
      (Or.inr hcurveA) +
    toPoint (7 : ZMod p) secp_discriminant_ne_zero
      (b.x : ZMod p) (b.y : ZMod p) (b.z : ZMod p)
      (Or.inr hcurveB)
  exact toPoint_add_of_secant_coordinates
    (7 : ZMod p) secp_discriminant_ne_zero
    (a.x : ZMod p) (a.y : ZMod p) (a.z : ZMod p)
    (b.x : ZMod p) (b.y : ZMod p) (b.z : ZMod p)
    ((jacobianAdd a b).x : ZMod p)
    ((jacobianAdd a b).y : ZMod p)
    ((jacobianAdd a b).z : ZMod p)
    (Or.inr hcurveA) (Or.inr hcurveB) (Or.inr hcurveOut)
    hzaF hzbF hzoutF hxnorm hX hY

end SecpConditional

end EcdsaRef.MathlibBridge
