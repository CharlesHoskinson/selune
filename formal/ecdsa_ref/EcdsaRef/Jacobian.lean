module

public import Mathlib.Tactic

@[expose] public section

/-! Algebraic refinement lemmas for the `a = 0` Jacobian doubling rung. -/

namespace EcdsaRef.Jacobian

section Polynomial

variable {F : Type*} [CommRing F]

def onProjectiveCurve (B X Y Z : F) : Prop :=
  Y ^ 2 = X ^ 3 + B * Z ^ 6

def doubleX (X Y : F) : F :=
  let yy := Y ^ 2
  let s := 4 * X * yy
  let m := 3 * X ^ 2
  m ^ 2 - 2 * s

def doubleY (X Y : F) : F :=
  let yy := Y ^ 2
  let yyyy := yy ^ 2
  let s := 4 * X * yy
  let m := 3 * X ^ 2
  let x := doubleX X Y
  m * (s - x) - 8 * yyyy

def doubleZ (Y Z : F) : F := 2 * Y * Z

/-- Polynomial doubling preserves the projective curve equation, including
    the point at infinity. No inversion or nonzero-coordinate assumption is
    needed for this algebraic fact. -/
theorem double_onProjectiveCurve (B X Y Z : F)
    (hcurve : onProjectiveCurve B X Y Z) :
    onProjectiveCurve B (doubleX X Y) (doubleY X Y) (doubleZ Y Z) := by
  unfold onProjectiveCurve at hcurve ⊢
  simp only [doubleX, doubleY, doubleZ]
  linear_combination (64 * Y ^ 6) * hcurve

end Polynomial

section Field

variable {F : Type*} [Field F]

def onAffineCurve (B x y : F) : Prop := y ^ 2 = x ^ 3 + B

def affineDoubleX (x y : F) : F :=
  ((3 * x ^ 2) / (2 * y)) ^ 2 - 2 * x

def affineDoubleY (x y : F) : F :=
  ((3 * x ^ 2) / (2 * y)) * (x - affineDoubleX x y) - y

/-- The tangent formula preserves every short Weierstrass curve `y²=x³+B`.
    The identity holds with `B = y²-x³`, so no special property of 7 is used. -/
theorem affineDouble_onCurve (B x y : F)
    (hcurve : onAffineCurve B x y) (hy : y ≠ 0) (h2 : (2 : F) ≠ 0) :
    onAffineCurve B (affineDoubleX x y) (affineDoubleY x y) := by
  unfold onAffineCurve at hcurve ⊢
  have hid : (affineDoubleY x y) ^ 2 =
      (affineDoubleX x y) ^ 3 + (y ^ 2 - x ^ 3) := by
    simp only [affineDoubleY, affineDoubleX]
    field_simp [hy, h2]
    ring
  rw [hid]
  linear_combination hcurve

/-- Doubling a Jacobian encoding of `(x,y)` produces the tangent numerator,
    scaled by the eighth power of the input scale. -/
theorem doubleX_scaled (x y z : F) :
    doubleX (x * z ^ 2) (y * z ^ 3) =
      ((3 * x ^ 2) ^ 2 - 8 * x * y ^ 2) * z ^ 8 := by
  unfold doubleX
  ring

theorem doubleY_scaled (x y z : F) :
    doubleY (x * z ^ 2) (y * z ^ 3) =
      (3 * x ^ 2 * (12 * x * y ^ 2 - 9 * x ^ 4) - 8 * y ^ 4) * z ^ 12 := by
  unfold doubleY doubleX
  ring

theorem doubleZ_scaled (y z : F) :
    doubleZ (y * z ^ 3) z = 2 * y * z ^ 4 := by
  unfold doubleZ
  ring

/-- The normalized x-coordinate after Jacobian doubling equals the affine
    tangent formula whenever the denominators are nonzero. -/
theorem doubleX_affine (x y z : F) (hy : y ≠ 0) (hz : z ≠ 0)
    (h2 : (2 : F) ≠ 0) :
    doubleX (x * z ^ 2) (y * z ^ 3) /
      (doubleZ (y * z ^ 3) z) ^ 2 =
      ((3 * x ^ 2) / (2 * y)) ^ 2 - 2 * x := by
  rw [doubleX_scaled, doubleZ_scaled]
  field_simp
  ring

theorem doubleY_affine (x y z : F) (hy : y ≠ 0) (hz : z ≠ 0)
    (h2 : (2 : F) ≠ 0) :
    doubleY (x * z ^ 2) (y * z ^ 3) /
      (doubleZ (y * z ^ 3) z) ^ 3 =
      ((3 * x ^ 2) / (2 * y)) *
        (x - (((3 * x ^ 2) / (2 * y)) ^ 2 - 2 * x)) - y := by
  rw [doubleY_scaled, doubleZ_scaled]
  field_simp
  ring

def addX (u₁ h r : F) : F := r ^ 2 - h ^ 3 - 2 * u₁ * h ^ 2

def addY (u₁ s₁ h r : F) : F :=
  r * (u₁ * h ^ 2 - addX u₁ h r) - s₁ * h ^ 3

def addZ (h z₁ z₂ : F) : F := h * z₁ * z₂

/-- The Jacobian addition numerators scale homogeneously when two affine
    points are represented at a common scale `t = z₁*z₂`. -/
theorem addX_scaled (x₁ y₁ x₂ y₂ t : F) :
    addX (x₁ * t ^ 2) ((x₂ - x₁) * t ^ 2) ((y₂ - y₁) * t ^ 3) =
      ((y₂ - y₁) ^ 2 - (x₂ - x₁) ^ 3 -
        2 * x₁ * (x₂ - x₁) ^ 2) * t ^ 6 := by
  unfold addX
  ring

theorem addY_scaled (x₁ y₁ x₂ y₂ t : F) :
    addY (x₁ * t ^ 2) (y₁ * t ^ 3)
      ((x₂ - x₁) * t ^ 2) ((y₂ - y₁) * t ^ 3) =
      ((y₂ - y₁) *
        (x₁ * (x₂ - x₁) ^ 2 -
          ((y₂ - y₁) ^ 2 - (x₂ - x₁) ^ 3 -
            2 * x₁ * (x₂ - x₁) ^ 2)) -
        y₁ * (x₂ - x₁) ^ 3) * t ^ 9 := by
  unfold addY addX
  ring

theorem addZ_scaled (x₁ x₂ z₁ z₂ : F) :
    addZ ((x₂ - x₁) * (z₁ * z₂) ^ 2) z₁ z₂ =
      (x₂ - x₁) * (z₁ * z₂) ^ 3 := by
  unfold addZ
  ring

/-- Normalizing the distinct-x Jacobian sum gives the affine secant x. -/
theorem addX_affine (x₁ y₁ x₂ y₂ t : F)
    (hdx : x₂ - x₁ ≠ 0) (ht : t ≠ 0) :
    addX (x₁ * t ^ 2) ((x₂ - x₁) * t ^ 2) ((y₂ - y₁) * t ^ 3) /
      ((x₂ - x₁) * t ^ 3) ^ 2 =
      ((y₂ - y₁) / (x₂ - x₁)) ^ 2 - x₁ - x₂ := by
  rw [addX_scaled]
  field_simp
  ring

/-- Normalizing the distinct-x Jacobian sum gives the affine secant y. -/
theorem addY_affine (x₁ y₁ x₂ y₂ t : F)
    (hdx : x₂ - x₁ ≠ 0) (ht : t ≠ 0) :
    addY (x₁ * t ^ 2) (y₁ * t ^ 3)
      ((x₂ - x₁) * t ^ 2) ((y₂ - y₁) * t ^ 3) /
      ((x₂ - x₁) * t ^ 3) ^ 3 =
      ((y₂ - y₁) / (x₂ - x₁)) *
        (x₁ - (((y₂ - y₁) / (x₂ - x₁)) ^ 2 - x₁ - x₂)) - y₁ := by
  rw [addY_scaled]
  field_simp
  ring

end Field

end EcdsaRef.Jacobian
