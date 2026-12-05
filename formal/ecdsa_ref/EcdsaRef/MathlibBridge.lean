module

public import EcdsaRef.Jacobian
public import Mathlib.AlgebraicGeometry.EllipticCurve.Affine.Point
public import Mathlib.AlgebraicGeometry.EllipticCurve.Jacobian.Point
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

end EcdsaRef.MathlibBridge
