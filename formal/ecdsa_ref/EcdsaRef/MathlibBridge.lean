module

public import EcdsaRef.Jacobian
public import EcdsaRef.NativeBridge
public import EcdsaRef.Primality
public import EcdsaRef.InverseBridge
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

theorem shortCurve_tangentX (B x y : F)
    (hy : y ≠ 0) (h2 : (2 : F) ≠ 0) :
    (shortCurve B).addX x x ((shortCurve B).slope x x y y) =
      EcdsaRef.Jacobian.affineDoubleX x y := by
  have hyNeg : y ≠ (shortCurve B).negY x y := by
    simp only [WeierstrassCurve.Affine.negY, shortCurve, zero_mul, sub_zero]
    intro heq
    apply mul_ne_zero h2 hy
    linear_combination heq
  rw [WeierstrassCurve.Affine.slope_of_Y_ne rfl hyNeg]
  simp only [WeierstrassCurve.Affine.addX, shortCurve,
    WeierstrassCurve.Affine.negY, EcdsaRef.Jacobian.affineDoubleX]
  ring

theorem shortCurve_tangentY (B x y : F)
    (hy : y ≠ 0) (h2 : (2 : F) ≠ 0) :
    (shortCurve B).addY x x y ((shortCurve B).slope x x y y) =
      EcdsaRef.Jacobian.affineDoubleY x y := by
  have hyNeg : y ≠ (shortCurve B).negY x y := by
    simp only [WeierstrassCurve.Affine.negY, shortCurve, zero_mul, sub_zero]
    intro heq
    apply mul_ne_zero h2 hy
    linear_combination heq
  rw [WeierstrassCurve.Affine.slope_of_Y_ne rfl hyNeg]
  simp only [WeierstrassCurve.Affine.addY, WeierstrassCurve.Affine.addX,
    WeierstrassCurve.Affine.negAddY, WeierstrassCurve.Affine.negY,
    shortCurve, EcdsaRef.Jacobian.affineDoubleY,
    EcdsaRef.Jacobian.affineDoubleX]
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

/-- The affine tangent formula used by the reference is Mathlib's doubling
    operation when the tangent denominator is nonzero. -/
theorem shortCurve_tangent_groupLaw (B x y : F)
    (hn : (shortCurve B).Nonsingular x y)
    (hy : y ≠ 0) (h2 : (2 : F) ≠ 0) :
    ∃ hn₂ : (shortCurve B).Nonsingular
        (EcdsaRef.Jacobian.affineDoubleX x y)
        (EcdsaRef.Jacobian.affineDoubleY x y),
      (WeierstrassCurve.Affine.Point.some
        (EcdsaRef.Jacobian.affineDoubleX x y)
        (EcdsaRef.Jacobian.affineDoubleY x y) hn₂ :
        (shortCurve B).Point) =
      .some x y hn + .some x y hn := by
  let W := shortCurve B
  have hyNeg : y ≠ W.negY x y := by
    simp only [W, WeierstrassCurve.Affine.negY, shortCurve,
      zero_mul, sub_zero]
    intro heq
    apply mul_ne_zero h2 hy
    linear_combination heq
  have hxy : ¬(x = x ∧ y = W.negY x y) :=
    fun h => hyNeg h.2
  have hns := W.nonsingular_add hn hn hxy
  have hX := shortCurve_tangentX B x y hy h2
  have hY := shortCurve_tangentY B x y hy h2
  have hn₂ : W.Nonsingular
      (EcdsaRef.Jacobian.affineDoubleX x y)
      (EcdsaRef.Jacobian.affineDoubleY x y) := by
    simpa only [W, hX, hY] using hns
  refine ⟨hn₂, ?_⟩
  rw [WeierstrassCurve.Affine.Point.add_self_of_Y_ne hyNeg]
  simp only [W, hX, hY]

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

theorem toPoint_double_of_tangent_coordinates (B : F)
    (hΔ : (shortCurve B).Δ ≠ 0)
    (X Y Z X₂ Y₂ Z₂ : F)
    (h₁ : Z = 0 ∨ EcdsaRef.Jacobian.onProjectiveCurve B X Y Z)
    (h₂ : Z₂ = 0 ∨ EcdsaRef.Jacobian.onProjectiveCurve B X₂ Y₂ Z₂)
    (hz : Z ≠ 0) (hz₂ : Z₂ ≠ 0)
    (hy : Y / Z ^ 3 ≠ 0) (hchar2 : (2 : F) ≠ 0)
    (hX : X₂ / Z₂ ^ 2 =
      EcdsaRef.Jacobian.affineDoubleX (X / Z ^ 2) (Y / Z ^ 3))
    (hY : Y₂ / Z₂ ^ 3 =
      EcdsaRef.Jacobian.affineDoubleY (X / Z ^ 2) (Y / Z ^ 3)) :
    toPoint B hΔ X₂ Y₂ Z₂ h₂ =
      toPoint B hΔ X Y Z h₁ + toPoint B hΔ X Y Z h₁ := by
  rcases toPoint_finite B hΔ X Y Z hz h₁ with ⟨hn, he⟩
  rcases toPoint_finite B hΔ X₂ Y₂ Z₂ hz₂ h₂ with ⟨hn₂, he₂⟩
  rcases shortCurve_tangent_groupLaw B (X / Z ^ 2) (Y / Z ^ 3)
    hn hy hchar2 with ⟨hnSum, hgroup⟩
  rw [he, he₂]
  have hcoords : (WeierstrassCurve.Affine.Point.some
      (X₂ / Z₂ ^ 2) (Y₂ / Z₂ ^ 3) hn₂ :
      (shortCurve B).Point) =
      .some
        (EcdsaRef.Jacobian.affineDoubleX (X / Z ^ 2) (Y / Z ^ 3))
        (EcdsaRef.Jacobian.affineDoubleY (X / Z ^ 2) (Y / Z ^ 3))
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

section Secp

open NativeSecpVerify EcdsaRef.NativeBridge

local instance : Fact (Nat.Prime p) := ⟨EcdsaRef.Primality.secp256k1_p_prime⟩

theorem secp_discriminant_ne_zero :
    (shortCurve (7 : ZMod p)).Δ ≠ 0 := by
  norm_num [shortCurve, WeierstrassCurve.Δ, WeierstrassCurve.b₂,
    WeierstrassCurve.b₄, WeierstrassCurve.b₆, WeierstrassCurve.b₈, p]
  intro h
  have hval : ((21168 : ZMod p).val) = 21168 :=
    ZMod.val_cast_of_lt (by decide)
  rw [h] at hval
  simp at hval

/-- Concrete native-to-Mathlib abstraction. The pinned modulus primality
    certificate and curve nonsingularity are proved in this project. -/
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

theorem cast_y_ne_zero_of_curveValid
    (a : NativeSecpVerify.Jacobian)
    (ha : curveValid a) (hy : a.y ≠ 0) :
    (a.y : ZMod p) ≠ 0 := by
  intro hcast
  have hval : ((a.y : ZMod p).val) = a.y :=
    ZMod.val_cast_of_lt ha.1.2.1
  rw [hcast] at hval
  exact hy (by simpa using hval.symm)

theorem secp_two_ne_zero : (2 : ZMod p) ≠ 0 := by
  intro h
  have hval : ((2 : ZMod p).val) = 2 :=
    ZMod.val_cast_of_lt (by decide)
  rw [h] at hval
  simp at hval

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

theorem cast_u_eq_of_native_u_eq
    (a b : NativeSecpVerify.Jacobian)
    (hu : a.x * b.z ^ 2 % p = b.x * a.z ^ 2 % p) :
    (a.x : ZMod p) * (b.z : ZMod p) ^ 2 =
      (b.x : ZMod p) * (a.z : ZMod p) ^ 2 := by
  have hcast := (ZMod.natCast_eq_natCast_iff'
    (a.x * b.z ^ 2) (b.x * a.z ^ 2) p).mpr hu
  simpa only [Nat.cast_mul, Nat.cast_pow] using hcast

theorem cast_s_eq_of_native_s_eq
    (a b : NativeSecpVerify.Jacobian)
    (hs : a.y * b.z ^ 3 % p = b.y * a.z ^ 3 % p) :
    (a.y : ZMod p) * (b.z : ZMod p) ^ 3 =
      (b.y : ZMod p) * (a.z : ZMod p) ^ 3 := by
  have hcast := (ZMod.natCast_eq_natCast_iff'
    (a.y * b.z ^ 3) (b.y * a.z ^ 3) p).mpr hs
  simpa only [Nat.cast_mul, Nat.cast_pow] using hcast

theorem cast_s_ne_of_native_s_ne
    (a b : NativeSecpVerify.Jacobian)
    (hs : a.y * b.z ^ 3 % p ≠ b.y * a.z ^ 3 % p) :
    (a.y : ZMod p) * (b.z : ZMod p) ^ 3 ≠
      (b.y : ZMod p) * (a.z : ZMod p) ^ 3 := by
  intro hcast
  apply hs
  exact (ZMod.natCast_eq_natCast_iff'
    (a.y * b.z ^ 3) (b.y * a.z ^ 3) p).mp
    (by simpa only [Nat.cast_mul, Nat.cast_pow] using hcast)

theorem nativeToPoint_eq_of_same_u_same_s
    (a b : NativeSecpVerify.Jacobian)
    (ha : curveValid a) (hb : curveValid b)
    (hza : a.z ≠ 0) (hzb : b.z ≠ 0)
    (hu : a.x * b.z ^ 2 % p = b.x * a.z ^ 2 % p)
    (hs : a.y * b.z ^ 3 % p = b.y * a.z ^ 3 % p) :
    nativeToPoint a ha = nativeToPoint b hb := by
  have hzaF := cast_z_ne_zero_of_curveValid a ha hza
  have hzbF := cast_z_ne_zero_of_curveValid b hb hzb
  have hx : (a.x : ZMod p) / (a.z : ZMod p) ^ 2 =
      (b.x : ZMod p) / (b.z : ZMod p) ^ 2 := by
    apply (div_eq_div_iff (pow_ne_zero _ hzaF) (pow_ne_zero _ hzbF)).mpr
    exact cast_u_eq_of_native_u_eq a b hu
  have hy : (a.y : ZMod p) / (a.z : ZMod p) ^ 3 =
      (b.y : ZMod p) / (b.z : ZMod p) ^ 3 := by
    apply (div_eq_div_iff (pow_ne_zero _ hzaF) (pow_ne_zero _ hzbF)).mpr
    exact cast_s_eq_of_native_s_eq a b hs
  have hcurveA := ha.2.resolve_left hza
  have hcurveB := hb.2.resolve_left hzb
  change toPoint (7 : ZMod p) secp_discriminant_ne_zero
    (a.x : ZMod p) (a.y : ZMod p) (a.z : ZMod p) (Or.inr hcurveA) =
    toPoint (7 : ZMod p) secp_discriminant_ne_zero
      (b.x : ZMod p) (b.y : ZMod p) (b.z : ZMod p) (Or.inr hcurveB)
  exact toPoint_eq_of_normalized_eq (7 : ZMod p) secp_discriminant_ne_zero
    _ _ _ _ _ _ (Or.inr hcurveA) (Or.inr hcurveB) hzaF hzbF hx hy

theorem nativeToPoint_double_nonzero
    (a : NativeSecpVerify.Jacobian)
    (ha : curveValid a) (hz : a.z ≠ 0) (hy : a.y ≠ 0) :
    nativeToPoint (jacobianDouble a) (curveValid_double a ha) =
      nativeToPoint a ha + nativeToPoint a ha := by
  have hzF := cast_z_ne_zero_of_curveValid a ha hz
  have hyF := cast_y_ne_zero_of_curveValid a ha hy
  have hzoutF : ((jacobianDouble a).z : ZMod p) ≠ 0 := by
    rw [jacobianDouble_z_poly a hz hy]
    exact mul_ne_zero (mul_ne_zero secp_two_ne_zero hyF) hzF
  have hzout : (jacobianDouble a).z ≠ 0 := by
    intro h
    simp [h] at hzoutF
  have hcurveA := ha.2.resolve_left hz
  have hout := curveValid_double a ha
  have hcurveOut := hout.2.resolve_left hzout
  have hYnorm : (a.y : ZMod p) / (a.z : ZMod p) ^ 3 ≠ 0 :=
    div_ne_zero hyF (pow_ne_zero _ hzF)
  have hX :
      ((jacobianDouble a).x : ZMod p) /
        ((jacobianDouble a).z : ZMod p) ^ 2 =
      EcdsaRef.Jacobian.affineDoubleX
        ((a.x : ZMod p) / (a.z : ZMod p) ^ 2)
        ((a.y : ZMod p) / (a.z : ZMod p) ^ 3) := by
    rw [jacobianDouble_x_poly a hz hy, jacobianDouble_z_poly a hz hy]
    exact EcdsaRef.Jacobian.doubleX_normalized
      (a.x : ZMod p) (a.y : ZMod p) (a.z : ZMod p)
      hyF hzF secp_two_ne_zero
  have hY :
      ((jacobianDouble a).y : ZMod p) /
        ((jacobianDouble a).z : ZMod p) ^ 3 =
      EcdsaRef.Jacobian.affineDoubleY
        ((a.x : ZMod p) / (a.z : ZMod p) ^ 2)
        ((a.y : ZMod p) / (a.z : ZMod p) ^ 3) := by
    rw [jacobianDouble_y_poly a hz hy, jacobianDouble_z_poly a hz hy]
    exact EcdsaRef.Jacobian.doubleY_normalized
      (a.x : ZMod p) (a.y : ZMod p) (a.z : ZMod p)
      hyF hzF secp_two_ne_zero
  change toPoint (7 : ZMod p) secp_discriminant_ne_zero
    ((jacobianDouble a).x : ZMod p)
    ((jacobianDouble a).y : ZMod p)
    ((jacobianDouble a).z : ZMod p) (Or.inr hcurveOut) =
    toPoint (7 : ZMod p) secp_discriminant_ne_zero
      (a.x : ZMod p) (a.y : ZMod p) (a.z : ZMod p)
      (Or.inr hcurveA) +
    toPoint (7 : ZMod p) secp_discriminant_ne_zero
      (a.x : ZMod p) (a.y : ZMod p) (a.z : ZMod p)
      (Or.inr hcurveA)
  exact toPoint_double_of_tangent_coordinates
    (7 : ZMod p) secp_discriminant_ne_zero
    (a.x : ZMod p) (a.y : ZMod p) (a.z : ZMod p)
    ((jacobianDouble a).x : ZMod p)
    ((jacobianDouble a).y : ZMod p)
    ((jacobianDouble a).z : ZMod p)
    (Or.inr hcurveA) (Or.inr hcurveOut)
    hzF hzoutF hYnorm secp_two_ne_zero hX hY

theorem nativeToPoint_of_z_zero
    (a : NativeSecpVerify.Jacobian)
    (ha : curveValid a) (hz : a.z = 0) :
    nativeToPoint a ha = 0 := by
  simp [nativeToPoint, toPoint, hz]

theorem nativeToPoint_double_z_zero
    (a : NativeSecpVerify.Jacobian)
    (ha : curveValid a) (hz : a.z = 0) :
    nativeToPoint (jacobianDouble a) (curveValid_double a ha) =
      nativeToPoint a ha + nativeToPoint a ha := by
  have hzDouble : (jacobianDouble a).z = 0 := by
    simp [jacobianDouble_zero_of_z_zero a hz, jacobianZero]
  simp [nativeToPoint_of_z_zero a ha hz,
    nativeToPoint_of_z_zero (jacobianDouble a) (curveValid_double a ha) hzDouble]

theorem nativeToPoint_double_y_zero
    (a : NativeSecpVerify.Jacobian)
    (ha : curveValid a) (hz : a.z ≠ 0) (hy : a.y = 0) :
    nativeToPoint (jacobianDouble a) (curveValid_double a ha) =
      nativeToPoint a ha + nativeToPoint a ha := by
  have hzDouble : (jacobianDouble a).z = 0 := by
    simp [jacobianDouble_zero_of_y_zero a hy, jacobianZero]
  have hleft : nativeToPoint (jacobianDouble a) (curveValid_double a ha) = 0 :=
    nativeToPoint_of_z_zero (jacobianDouble a) (curveValid_double a ha) hzDouble
  rw [hleft]
  have hzF := cast_z_ne_zero_of_curveValid a ha hz
  have hcurve := ha.2.resolve_left hz
  have he := toPoint_finite (7 : ZMod p) secp_discriminant_ne_zero
    (a.x : ZMod p) (a.y : ZMod p) (a.z : ZMod p)
    hzF (Or.inr hcurve)
  rcases he with ⟨hn, heq⟩
  change 0 = toPoint (7 : ZMod p) secp_discriminant_ne_zero
    (a.x : ZMod p) (a.y : ZMod p) (a.z : ZMod p)
    (Or.inr hcurve) +
    toPoint (7 : ZMod p) secp_discriminant_ne_zero
      (a.x : ZMod p) (a.y : ZMod p) (a.z : ZMod p)
      (Or.inr hcurve)
  rw [heq]
  simpa [hy] using (WeierstrassCurve.Affine.Point.add_self_of_Y_eq
    (x₁ := (a.x : ZMod p) / (a.z : ZMod p) ^ 2)
    (y₁ := (0 : ZMod p)) (h₁ := by simpa [hy] using hn)
    (by simp [WeierstrassCurve.Affine.negY, shortCurve])).symm

/-- Native Jacobian doubling denotes Mathlib group doubling for every valid
    native point. -/
theorem nativeToPoint_double
    (a : NativeSecpVerify.Jacobian) (ha : curveValid a) :
    nativeToPoint (jacobianDouble a) (curveValid_double a ha) =
      nativeToPoint a ha + nativeToPoint a ha := by
  by_cases hz : a.z = 0
  · exact nativeToPoint_double_z_zero a ha hz
  by_cases hy : a.y = 0
  · exact nativeToPoint_double_y_zero a ha hz hy
  · exact nativeToPoint_double_nonzero a ha hz hy

theorem nativeToPoint_add_same_u_same_s
    (a b : NativeSecpVerify.Jacobian)
    (ha : curveValid a) (hb : curveValid b)
    (hza : a.z ≠ 0) (hzb : b.z ≠ 0)
    (hu : a.x * b.z ^ 2 % p = b.x * a.z ^ 2 % p)
    (hs : a.y * b.z ^ 3 % p = b.y * a.z ^ 3 % p) :
    nativeToPoint (jacobianAdd a b) (curveValid_add a b ha hb) =
      nativeToPoint a ha + nativeToPoint b hb := by
  have heq := nativeToPoint_eq_of_same_u_same_s a b ha hb hza hzb hu hs
  have hleft : nativeToPoint (jacobianAdd a b) (curveValid_add a b ha hb) =
      nativeToPoint (jacobianDouble a) (curveValid_double a ha) := by
    simp [nativeToPoint, jacobianAdd_same_u_same_s a b hza hzb hu hs]
  rw [hleft, ← heq]
  exact nativeToPoint_double a ha

theorem nativeToPoint_add_same_u_opposite_s
    (a b : NativeSecpVerify.Jacobian)
    (ha : curveValid a) (hb : curveValid b)
    (hza : a.z ≠ 0) (hzb : b.z ≠ 0)
    (hu : a.x * b.z ^ 2 % p = b.x * a.z ^ 2 % p)
    (hs : a.y * b.z ^ 3 % p ≠ b.y * a.z ^ 3 % p) :
    nativeToPoint (jacobianAdd a b) (curveValid_add a b ha hb) =
      nativeToPoint a ha + nativeToPoint b hb := by
  have hleft : nativeToPoint (jacobianAdd a b) (curveValid_add a b ha hb) = 0 := by
    simp [nativeToPoint, jacobianAdd_same_u_opposite_s a b hza hzb hu hs,
      jacobianZero, toPoint]
  rw [hleft]
  have hzaF := cast_z_ne_zero_of_curveValid a ha hza
  have hzbF := cast_z_ne_zero_of_curveValid b hb hzb
  have hcurveA := ha.2.resolve_left hza
  have hcurveB := hb.2.resolve_left hzb
  rcases toPoint_finite (7 : ZMod p) secp_discriminant_ne_zero
    (a.x : ZMod p) (a.y : ZMod p) (a.z : ZMod p) hzaF
    (Or.inr hcurveA) with ⟨hnA, heqA⟩
  rcases toPoint_finite (7 : ZMod p) secp_discriminant_ne_zero
    (b.x : ZMod p) (b.y : ZMod p) (b.z : ZMod p) hzbF
    (Or.inr hcurveB) with ⟨hnB, heqB⟩
  have hx : (a.x : ZMod p) / (a.z : ZMod p) ^ 2 =
      (b.x : ZMod p) / (b.z : ZMod p) ^ 2 := by
    apply (div_eq_div_iff (pow_ne_zero _ hzaF) (pow_ne_zero _ hzbF)).mpr
    exact cast_u_eq_of_native_u_eq a b hu
  have hy : (a.y : ZMod p) / (a.z : ZMod p) ^ 3 ≠
      (b.y : ZMod p) / (b.z : ZMod p) ^ 3 := by
    intro heq
    apply cast_s_ne_of_native_s_ne a b hs
    exact (div_eq_div_iff (pow_ne_zero _ hzaF) (pow_ne_zero _ hzbF)).mp heq
  change 0 = toPoint (7 : ZMod p) secp_discriminant_ne_zero
    (a.x : ZMod p) (a.y : ZMod p) (a.z : ZMod p) (Or.inr hcurveA) +
    toPoint (7 : ZMod p) secp_discriminant_ne_zero
      (b.x : ZMod p) (b.y : ZMod p) (b.z : ZMod p) (Or.inr hcurveB)
  rw [heqA, heqB]
  have hrep :
      (WeierstrassCurve.Affine.Point.some
        ((a.x : ZMod p) / (a.z : ZMod p) ^ 2)
        ((a.y : ZMod p) / (a.z : ZMod p) ^ 3) hnA :
        (shortCurve (7 : ZMod p)).Point).xRep =
      (WeierstrassCurve.Affine.Point.some
        ((b.x : ZMod p) / (b.z : ZMod p) ^ 2)
        ((b.y : ZMod p) / (b.z : ZMod p) ^ 3) hnB :
        (shortCurve (7 : ZMod p)).Point).xRep := by
    simp [hx]
  rcases WeierstrassCurve.Affine.Point.eq_or_eq_neg_of_xRep_eq_xRep hrep with heq | hneg
  · have hyeq : (a.y : ZMod p) / (a.z : ZMod p) ^ 3 =
        (b.y : ZMod p) / (b.z : ZMod p) ^ 3 := by
      have hpair :
          (a.x : ZMod p) / (a.z : ZMod p) ^ 2 =
            (b.x : ZMod p) / (b.z : ZMod p) ^ 2 ∧
          (a.y : ZMod p) / (a.z : ZMod p) ^ 3 =
            (b.y : ZMod p) / (b.z : ZMod p) ^ 3 := by
        simpa using heq
      exact hpair.2
    exact (hy hyeq).elim
  · rw [hneg, neg_add_cancel]

/-- Native distinct-point Jacobian addition denotes Mathlib group addition. -/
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

theorem nativeToPoint_add_left_zero
    (a b : NativeSecpVerify.Jacobian)
    (ha : curveValid a) (hb : curveValid b) (hza : a.z = 0) :
    nativeToPoint (jacobianAdd a b) (curveValid_add a b ha hb) =
      nativeToPoint a ha + nativeToPoint b hb := by
  have hleft : nativeToPoint (jacobianAdd a b) (curveValid_add a b ha hb) =
      nativeToPoint b hb := by
    simp [nativeToPoint, jacobianAdd, hza]
  rw [hleft, nativeToPoint_of_z_zero a ha hza, zero_add]

theorem nativeToPoint_add_right_zero
    (a b : NativeSecpVerify.Jacobian)
    (ha : curveValid a) (hb : curveValid b)
    (hza : a.z ≠ 0) (hzb : b.z = 0) :
    nativeToPoint (jacobianAdd a b) (curveValid_add a b ha hb) =
      nativeToPoint a ha + nativeToPoint b hb := by
  have hleft : nativeToPoint (jacobianAdd a b) (curveValid_add a b ha hb) =
      nativeToPoint a ha := by
    simp [nativeToPoint, jacobianAdd, hza, hzb]
  rw [hleft, nativeToPoint_of_z_zero b hb hzb, add_zero]

/-- The native Jacobian addition routine denotes Mathlib group addition for
    every pair of valid points. -/
theorem nativeToPoint_add
    (a b : NativeSecpVerify.Jacobian)
    (ha : curveValid a) (hb : curveValid b) :
    nativeToPoint (jacobianAdd a b) (curveValid_add a b ha hb) =
      nativeToPoint a ha + nativeToPoint b hb := by
  by_cases hza : a.z = 0
  · exact nativeToPoint_add_left_zero a b ha hb hza
  by_cases hzb : b.z = 0
  · exact nativeToPoint_add_right_zero a b ha hb hza hzb
  by_cases hu : a.x * b.z ^ 2 % p = b.x * a.z ^ 2 % p
  · by_cases hs : a.y * b.z ^ 3 % p = b.y * a.z ^ 3 % p
    · exact nativeToPoint_add_same_u_same_s a b ha hb hza hzb hu hs
    · exact nativeToPoint_add_same_u_opposite_s a b ha hb hza hzb hu hs
  · exact nativeToPoint_add_distinct a b ha hb hza hzb hu

/-- A total abstraction for the generic loop refinement theorem. Invalid
    triples map to zero; the loop below is proved to stay on valid triples. -/
noncomputable def nativePoint (a : NativeSecpVerify.Jacobian) :
    (shortCurve (7 : ZMod p)).Point := by
  classical
  exact if ha : curveValid a then nativeToPoint a ha else 0

theorem nativePoint_of_valid (a : NativeSecpVerify.Jacobian)
    (ha : curveValid a) : nativePoint a = nativeToPoint a ha := by
  simp [nativePoint, ha]

theorem nativePoint_add (a b : NativeSecpVerify.Jacobian)
    (ha : curveValid a) (hb : curveValid b) :
    nativePoint (jacobianAdd a b) = nativePoint a + nativePoint b := by
  rw [nativePoint_of_valid _ (curveValid_add a b ha hb),
    nativePoint_of_valid a ha, nativePoint_of_valid b hb]
  exact nativeToPoint_add a b ha hb

theorem nativePoint_double (a : NativeSecpVerify.Jacobian)
    (ha : curveValid a) :
    nativePoint (jacobianDouble a) = nativePoint a + nativePoint a := by
  rw [nativePoint_of_valid _ (curveValid_double a ha),
    nativePoint_of_valid a ha]
  exact nativeToPoint_double a ha

theorem nativePoint_zero : nativePoint jacobianZero = 0 := by
  simp [nativePoint_of_valid jacobianZero curveValid_zero, nativeToPoint_zero]

theorem nativePoint_jointDigit (a b : Nat)
    (g q gq : NativeSecpVerify.Jacobian)
    (hgq : nativePoint gq = nativePoint g + nativePoint q) :
    nativePoint (jacobianJointDigit a b g q gq) =
      EcdsaRef.DoubleAndAdd.jointDigit a b (nativePoint g) (nativePoint q) := by
  by_cases ha : a % 2 == 1 <;> by_cases hb : b % 2 == 1 <;>
    simp [jacobianJointDigit, EcdsaRef.DoubleAndAdd.jointDigit,
      ha, hb, hgq, nativePoint_zero]

theorem nativePoint_jointLoop (a b : Nat)
    (g q gq : NativeSecpVerify.Jacobian)
    (hg : curveValid g) (hq : curveValid q) (hgq : curveValid gq)
    (hpoint : nativePoint gq = nativePoint g + nativePoint q) :
    nativePoint (jacobianJointLoop a b g q gq) =
      a • nativePoint g + b • nativePoint q := by
  induction hsum : a + b using Nat.strong_induction_on generalizing a b with
  | ind k ih =>
    by_cases hz : a + b = 0
    · have ha : a = 0 := by omega
      have hb : b = 0 := by omega
      subst a; subst b
      simp [jacobianJointLoop, nativePoint_zero]
    · have hlt : a / 2 + b / 2 < k := by omega
      let high := jacobianJointLoop (a / 2) (b / 2) g q gq
      have hhigh : curveValid high :=
        jacobianJointLoop_curveValid _ _ g q gq hg hq hgq
      rw [jacobianJointLoop, dite_eq_right hz,
        nativePoint_add _ _ (curveValid_double high hhigh)
          (jacobianJointDigit_curveValid a b g q gq hg hq hgq),
        nativePoint_double high hhigh]
      change nativePoint high + nativePoint high +
        nativePoint (jacobianJointDigit a b g q gq) = _
      rw [ih (a / 2 + b / 2) hlt (a / 2) (b / 2) rfl,
        nativePoint_jointDigit a b g q gq hpoint]
      exact (EcdsaRef.DoubleAndAdd.jointDigit_decompose a b
        (nativePoint g) (nativePoint q)).symm

theorem jointMul_curveValid (a b : Nat) (q : NativeSecpVerify.Point)
    (hx : q.x < p) (hy : q.y < p)
    (hcurve : (q.y : ZMod p) ^ 2 = (q.x : ZMod p) ^ 3 + 7) :
    curveValid (jacobianJointMul a b q) := by
  unfold jacobianJointMul
  exact jacobianJointLoop_curveValid a b _ _ _ generator_curveValid
    (curveValid_ofAffine q hx hy hcurve)
    (curveValid_add _ _ generator_curveValid
      (curveValid_ofAffine q hx hy hcurve))

theorem nativePoint_jointMul (a b : Nat) (q : NativeSecpVerify.Point)
    (hx : q.x < p) (hy : q.y < p)
    (hcurve : (q.y : ZMod p) ^ 2 = (q.x : ZMod p) ^ 3 + 7) :
    nativePoint (jacobianJointMul a b q) =
      a • nativePoint (jacobianOfAffine generator) +
      b • nativePoint (jacobianOfAffine q) := by
  unfold jacobianJointMul
  exact nativePoint_jointLoop a b _ _ _ generator_curveValid
    (curveValid_ofAffine q hx hy hcurve)
    (curveValid_add _ _ generator_curveValid
      (curveValid_ofAffine q hx hy hcurve))
    (nativePoint_add _ _ generator_curveValid
      (curveValid_ofAffine q hx hy hcurve))

/-- Executable native scalar multiplication refines Mathlib scalar
    multiplication for any bounded affine input on the secp256k1 curve. -/
theorem nativePoint_mul (k : Nat) (point : NativeSecpVerify.Point)
    (hx : point.x < p) (hy : point.y < p)
    (hcurve : (point.y : ZMod p) ^ 2 =
      (point.x : ZMod p) ^ 3 + 7) :
    nativePoint (jacobianMul k point) =
      k • nativePoint (jacobianOfAffine point) := by
  exact jacobianMul_refines_curveValid nativePoint
    (by simp [nativePoint_of_valid jacobianZero curveValid_zero,
      nativeToPoint_zero])
    nativePoint_add nativePoint_double k point hx hy hcurve

theorem nativePoint_generator_mul (k : Nat) :
    nativePoint (jacobianMul k generator) =
      k • nativePoint (jacobianOfAffine generator) := by
  have hcurve := generator_curveValid.2.resolve_left (by decide)
  exact nativePoint_mul k generator (by decide) (by decide)
    (by simpa [EcdsaRef.Jacobian.onProjectiveCurve, jacobianOfAffine] using hcurve)

theorem nativePoint_verification_combination
    (u₁ u₂ : Nat) (q : NativeSecpVerify.Point)
    (hx : q.x < p) (hy : q.y < p)
    (hcurve : (q.y : ZMod p) ^ 2 = (q.x : ZMod p) ^ 3 + 7) :
    nativePoint (jacobianAdd (jacobianMul u₁ generator) (jacobianMul u₂ q)) =
      u₁ • nativePoint (jacobianOfAffine generator) +
      u₂ • nativePoint (jacobianOfAffine q) := by
  rw [nativePoint_add _ _ (generator_mul_curveValid u₁)
    (jacobianMul_curveValid u₂ q hx hy hcurve),
    nativePoint_generator_mul, nativePoint_mul u₂ q hx hy hcurve]

/-- The executable final normalization returns the mathematical affine
    x-coordinate for every valid Jacobian triple. -/
theorem jacobianAffineX?_correct
    (a : NativeSecpVerify.Jacobian) (ha : curveValid a) :
    Option.map (fun x : Nat => (x : ZMod p)) (jacobianAffineX? a) =
      if a.z = 0 then none
      else some ((a.x : ZMod p) / (a.z : ZMod p) ^ 2) := by
  by_cases hz : a.z = 0
  · simp [jacobianAffineX?, hz]
  · simp only [jacobianAffineX?, hz]
    have h := EcdsaRef.InverseBridge.inverse_p_correct a.z
      (cast_z_ne_zero_of_curveValid a ha hz)
    simp [hz, h, div_eq_mul_inv, pow_two, mul_assoc]

/-- Extract the affine x-coordinate from a Mathlib point, returning `none`
    at infinity. -/
def pointX? : (shortCurve (7 : ZMod p)).Point → Option (ZMod p)
  | .zero => none
  | .some x _ _ => some x

theorem pointX?_native
    (a : NativeSecpVerify.Jacobian) (ha : curveValid a) :
    pointX? (nativePoint a) =
      Option.map (fun x : Nat => (x : ZMod p)) (jacobianAffineX? a) := by
  by_cases hz : a.z = 0
  · rw [nativePoint_of_valid a ha, nativeToPoint_of_z_zero a ha hz]
    simp [pointX?, jacobianAffineX?, hz]
  · have hzF := cast_z_ne_zero_of_curveValid a ha hz
    have hcurve := ha.2.resolve_left hz
    rw [nativePoint_of_valid a ha]
    change pointX? (toPoint (7 : ZMod p) secp_discriminant_ne_zero
      (a.x : ZMod p) (a.y : ZMod p) (a.z : ZMod p)
      (Or.inr hcurve)) = _
    rcases toPoint_finite (7 : ZMod p) secp_discriminant_ne_zero
      (a.x : ZMod p) (a.y : ZMod p) (a.z : ZMod p) hzF
      (Or.inr hcurve) with ⟨hn, heq⟩
    rw [heq, jacobianAffineX?_correct a ha]
    simp [pointX?, hz]

local instance : Fact (Nat.Prime n) :=
  ⟨EcdsaRef.Primality.secp256k1_n_prime⟩

theorem sigS_ne_zero_field : (sigS : ZMod n) ≠ 0 := by
  intro h
  have hv : ((sigS : ZMod n).val) = sigS :=
    ZMod.val_cast_of_lt (by decide)
  rw [h] at hv
  simp [sigS] at hv

theorem verifier_u₁_eq (z : Nat) :
    z * inverse sigS n % n =
      ((z : ZMod n) * (sigS : ZMod n)⁻¹).val := by
  rw [← EcdsaRef.InverseBridge.inverse_n_correct sigS sigS_ne_zero_field]
  simp only [← Nat.cast_mul, ZMod.val_natCast]

theorem verifier_u₂_eq :
    sigR * inverse sigS n % n =
      ((sigR : ZMod n) * (sigS : ZMod n)⁻¹).val := by
  rw [← EcdsaRef.InverseBridge.inverse_n_correct sigS sigS_ne_zero_field]
  simp only [← Nat.cast_mul, ZMod.val_natCast]

def pointXCheck (P : (shortCurve (7 : ZMod p)).Point) : Bool :=
  match pointX? P with
  | none => false
  | some x => x.val % n == sigR

theorem jacobianAffineX?_bounded
    (a : NativeSecpVerify.Jacobian) (x : Nat)
    (hx : jacobianAffineX? a = some x) : x < p := by
  by_cases hz : a.z = 0
  · simp [jacobianAffineX?, hz] at hx
  · simp [jacobianAffineX?, hz] at hx
    cases hx
    exact Nat.mod_lt _ (by decide)

theorem pointXCheck_native
    (a : NativeSecpVerify.Jacobian) (ha : curveValid a) :
    pointXCheck (nativePoint a) =
      match jacobianAffineX? a with
      | none => false
      | some x => x % n == sigR := by
  have h := pointX?_native a ha
  unfold pointXCheck
  cases hx : jacobianAffineX? a with
  | none => simp [hx] at h ⊢; rw [h]
  | some x =>
    have hval : ((x : ZMod p).val) = x :=
      ZMod.val_cast_of_lt (jacobianAffineX?_bounded a x hx)
    simp [hx] at h ⊢
    rw [h]
    simp [hval]

/-- ECDSA verification point computed in the Mathlib curve group. The
    signature constants are those of the executable frozen vector. -/
noncomputable def mathematicalVerificationPoint (q : NativeSecpVerify.Point) (z : Nat) :
    (shortCurve (7 : ZMod p)).Point :=
  (((z : ZMod n) * (sigS : ZMod n)⁻¹).val) •
      nativePoint (jacobianOfAffine generator) +
    (((sigR : ZMod n) * (sigS : ZMod n)⁻¹).val) •
      nativePoint (jacobianOfAffine q)

private theorem run_option_check (o : Option Nat) :
    (match o with
      | none => (pure false : Id Bool)
      | some x => (pure (x % n == sigR) : Id Bool)).run =
    (match o with
      | none => false
      | some x => x % n == sigR) := by
  cases o <;> rfl

theorem verifyJacobian_eq_mathematical
    (q : NativeSecpVerify.Point) (z : Nat)
    (hx : q.x < p) (hy : q.y < p)
    (hcurve : (q.y : ZMod p) ^ 2 = (q.x : ZMod p) ^ 3 + 7) :
    verifyJacobian q z = pointXCheck (mathematicalVerificationPoint q z) := by
  have hR : sigR ≠ 0 ∧ sigR < n := by decide
  have hS : sigS ≠ 0 ∧ sigS < n ∧ sigS ≤ n / 2 := by decide
  have hguard : ¬((n ≤ sigR ∨ n ≤ sigS) ∨ n / 2 < sigS) := by omega
  unfold verifyJacobian
  simp [hR.1, hS.1, hguard]
  let a := jacobianAdd
    (jacobianMul (z * inverse sigS n % n) generator)
    (jacobianMul (sigR * inverse sigS n % n) q)
  have ha : curveValid a :=
    curveValid_add _ _ (generator_mul_curveValid _)
      (jacobianMul_curveValid _ q hx hy hcurve)
  have hpoint : nativePoint a = mathematicalVerificationPoint q z := by
    unfold mathematicalVerificationPoint
    rw [← verifier_u₁_eq z, ← verifier_u₂_eq]
    exact nativePoint_verification_combination
      (z * inverse sigS n % n) (sigR * inverse sigS n % n)
      q hx hy hcurve
  exact (run_option_check (jacobianAffineX? a)).trans
    ((pointXCheck_native a ha).symm.trans (congrArg pointXCheck hpoint))

/-- The executable joint-loop verifier makes the same mathematical ECDSA
    point check as the separately computed Jacobian reference. -/
theorem verifyJointJacobian_eq_mathematical
    (q : NativeSecpVerify.Point) (z : Nat)
    (hx : q.x < p) (hy : q.y < p)
    (hcurve : (q.y : ZMod p) ^ 2 = (q.x : ZMod p) ^ 3 + 7) :
    verifyJointJacobian q z = pointXCheck (mathematicalVerificationPoint q z) := by
  have hR : sigR ≠ 0 ∧ sigR < n := by decide
  have hS : sigS ≠ 0 ∧ sigS < n ∧ sigS ≤ n / 2 := by decide
  have hguard : ¬((n ≤ sigR ∨ n ≤ sigS) ∨ n / 2 < sigS) := by omega
  unfold verifyJointJacobian
  simp [hR.1, hS.1, hguard]
  let a := jacobianJointMul
    (z * inverse sigS n % n) (sigR * inverse sigS n % n) q
  have ha : curveValid a := jointMul_curveValid _ _ q hx hy hcurve
  have hpoint : nativePoint a = mathematicalVerificationPoint q z := by
    unfold mathematicalVerificationPoint
    rw [← verifier_u₁_eq z, ← verifier_u₂_eq]
    exact nativePoint_jointMul
      (z * inverse sigS n % n) (sigR * inverse sigS n % n)
      q hx hy hcurve
  exact (run_option_check (jacobianAffineX? a)).trans
    ((pointXCheck_native a ha).symm.trans (congrArg pointXCheck hpoint))

theorem verifyJointJacobian_eq_verifyJacobian
    (q : NativeSecpVerify.Point) (z : Nat)
    (hx : q.x < p) (hy : q.y < p)
    (hcurve : (q.y : ZMod p) ^ 2 = (q.x : ZMod p) ^ 3 + 7) :
    verifyJointJacobian q z = verifyJacobian q z := by
  exact (verifyJointJacobian_eq_mathematical q z hx hy hcurve).trans
    (verifyJacobian_eq_mathematical q z hx hy hcurve).symm

end Secp

end EcdsaRef.MathlibBridge
