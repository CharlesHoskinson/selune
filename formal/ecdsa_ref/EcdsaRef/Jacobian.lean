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

def addX (u₁ h r : F) : F := r ^ 2 - h ^ 3 - 2 * u₁ * h ^ 2

def addY (u₁ s₁ h r : F) : F :=
  r * (u₁ * h ^ 2 - addX u₁ h r) - s₁ * h ^ 3

def addZ (h z₁ z₂ : F) : F := h * z₁ * z₂

/-- The chord polynomial maps two points on `y²=x³+B` to a point on the
    same curve, represented with projective scale `x₂-x₁`. -/
theorem chord_onProjectiveCurve (B x₁ y₁ x₂ y₂ : F)
    (h₁ : y₁ ^ 2 = x₁ ^ 3 + B)
    (h₂ : y₂ ^ 2 = x₂ ^ 3 + B) :
    (addY x₁ y₁ (x₂ - x₁) (y₂ - y₁)) ^ 2 =
      (addX x₁ (x₂ - x₁) (y₂ - y₁)) ^ 3 + B * (x₂ - x₁) ^ 6 := by
  simp only [addX, addY]
  linear_combination
    ((x₂ - x₁) ^ 3 *
      ((y₂ - y₁) ^ 2 - (x₂ - x₁) ^ 3 -
        2 * x₁ * (x₂ - x₁) ^ 2 - x₁ * (x₂ - x₁) ^ 2)) * h₂ +
    ((x₂ - x₁) ^ 6 -
      (x₂ - x₁) ^ 3 *
        ((y₂ - y₁) ^ 2 - (x₂ - x₁) ^ 3 -
          2 * x₁ * (x₂ - x₁) ^ 2 - x₁ * (x₂ - x₁) ^ 2)) * h₁

/-- Distinct-point Jacobian addition preserves the curve equation. The
    polynomial identity itself is valid even when the two x-coordinates
    coincide; the executable selects a different branch in that case. -/
theorem add_onProjectiveCurve (B X₁ Y₁ Z₁ X₂ Y₂ Z₂ : F)
    (h₁ : onProjectiveCurve B X₁ Y₁ Z₁)
    (h₂ : onProjectiveCurve B X₂ Y₂ Z₂) :
    let u₁ := X₁ * Z₂ ^ 2
    let u₂ := X₂ * Z₁ ^ 2
    let s₁ := Y₁ * Z₂ ^ 3
    let s₂ := Y₂ * Z₁ ^ 3
    onProjectiveCurve B
      (addX u₁ (u₂ - u₁) (s₂ - s₁))
      (addY u₁ s₁ (u₂ - u₁) (s₂ - s₁))
      (addZ (u₂ - u₁) Z₁ Z₂) := by
  let u₁ : F := X₁ * Z₂ ^ 2
  let u₂ : F := X₂ * Z₁ ^ 2
  let s₁ : F := Y₁ * Z₂ ^ 3
  let s₂ : F := Y₂ * Z₁ ^ 3
  change onProjectiveCurve B
    (addX u₁ (u₂ - u₁) (s₂ - s₁))
    (addY u₁ s₁ (u₂ - u₁) (s₂ - s₁))
    (addZ (u₂ - u₁) Z₁ Z₂)
  have hs₁ : s₁ ^ 2 = u₁ ^ 3 + B * (Z₁ * Z₂) ^ 6 := by
    dsimp [s₁, u₁]
    unfold onProjectiveCurve at h₁
    calc
      (Y₁ * Z₂ ^ 3) ^ 2 = Y₁ ^ 2 * Z₂ ^ 6 := by ring
      _ = (X₁ ^ 3 + B * Z₁ ^ 6) * Z₂ ^ 6 := by rw [h₁]
      _ = (X₁ * Z₂ ^ 2) ^ 3 + B * (Z₁ * Z₂) ^ 6 := by ring
  have hs₂ : s₂ ^ 2 = u₂ ^ 3 + B * (Z₁ * Z₂) ^ 6 := by
    dsimp [s₂, u₂]
    unfold onProjectiveCurve at h₂
    calc
      (Y₂ * Z₁ ^ 3) ^ 2 = Y₂ ^ 2 * Z₁ ^ 6 := by ring
      _ = (X₂ ^ 3 + B * Z₂ ^ 6) * Z₁ ^ 6 := by rw [h₂]
      _ = (X₂ * Z₁ ^ 2) ^ 3 + B * (Z₁ * Z₂) ^ 6 := by ring
  have hch := chord_onProjectiveCurve (B * (Z₁ * Z₂) ^ 6)
    u₁ s₁ u₂ s₂ hs₁ hs₂
  unfold onProjectiveCurve addZ
  calc
    (addY u₁ s₁ (u₂ - u₁) (s₂ - s₁)) ^ 2 =
      (addX u₁ (u₂ - u₁) (s₂ - s₁)) ^ 3 +
        (B * (Z₁ * Z₂) ^ 6) * (u₂ - u₁) ^ 6 := hch
    _ = (addX u₁ (u₂ - u₁) (s₂ - s₁)) ^ 3 +
      B * ((u₂ - u₁) * Z₁ * Z₂) ^ 6 := by ring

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

/-- A finite Jacobian triple satisfying the weighted curve equation
    normalizes to an affine point on the same curve. -/
theorem normalize_onAffineCurve (B X Y Z : F)
    (hz : Z ≠ 0) (hcurve : onProjectiveCurve B X Y Z) :
    onAffineCurve B (X / Z ^ 2) (Y / Z ^ 3) := by
  unfold onAffineCurve onProjectiveCurve at *
  field_simp [hz]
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

theorem doubleX_normalized (X Y Z : F)
    (hy : Y ≠ 0) (hz : Z ≠ 0) (h2 : (2 : F) ≠ 0) :
    doubleX X Y / (doubleZ Y Z) ^ 2 =
      affineDoubleX (X / Z ^ 2) (Y / Z ^ 3) := by
  have hxrep : (X / Z ^ 2) * Z ^ 2 = X := by
    field_simp
  have hyrep : (Y / Z ^ 3) * Z ^ 3 = Y := by
    field_simp
  have hyNorm : Y / Z ^ 3 ≠ 0 :=
    div_ne_zero hy (pow_ne_zero _ hz)
  have h := doubleX_affine (X / Z ^ 2) (Y / Z ^ 3) Z hyNorm hz h2
  rw [hxrep, hyrep] at h
  simpa only [affineDoubleX] using h

theorem doubleY_normalized (X Y Z : F)
    (hy : Y ≠ 0) (hz : Z ≠ 0) (h2 : (2 : F) ≠ 0) :
    doubleY X Y / (doubleZ Y Z) ^ 3 =
      affineDoubleY (X / Z ^ 2) (Y / Z ^ 3) := by
  have hxrep : (X / Z ^ 2) * Z ^ 2 = X := by
    field_simp
  have hyrep : (Y / Z ^ 3) * Z ^ 3 = Y := by
    field_simp
  have hyNorm : Y / Z ^ 3 ≠ 0 :=
    div_ne_zero hy (pow_ne_zero _ hz)
  have h := doubleY_affine (X / Z ^ 2) (Y / Z ^ 3) Z hyNorm hz h2
  rw [hxrep, hyrep] at h
  simpa only [affineDoubleY, affineDoubleX] using h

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

/-- Normalize the general Jacobian addition formula to the affine secant
    x-coordinate, allowing independent nonzero input scales. -/
theorem addX_normalized (X₁ Y₁ Z₁ X₂ Y₂ Z₂ : F)
    (hz₁ : Z₁ ≠ 0) (hz₂ : Z₂ ≠ 0)
    (hdx : X₂ / Z₂ ^ 2 - X₁ / Z₁ ^ 2 ≠ 0) :
    let u₁ := X₁ * Z₂ ^ 2
    let u₂ := X₂ * Z₁ ^ 2
    let s₁ := Y₁ * Z₂ ^ 3
    let s₂ := Y₂ * Z₁ ^ 3
    addX u₁ (u₂ - u₁) (s₂ - s₁) /
      (addZ (u₂ - u₁) Z₁ Z₂) ^ 2 =
      ((Y₂ / Z₂ ^ 3 - Y₁ / Z₁ ^ 3) /
        (X₂ / Z₂ ^ 2 - X₁ / Z₁ ^ 2)) ^ 2 -
        X₁ / Z₁ ^ 2 - X₂ / Z₂ ^ 2 := by
  let x₁ := X₁ / Z₁ ^ 2
  let y₁ := Y₁ / Z₁ ^ 3
  let x₂ := X₂ / Z₂ ^ 2
  let y₂ := Y₂ / Z₂ ^ 3
  let t := Z₁ * Z₂
  have ht : t ≠ 0 := mul_ne_zero hz₁ hz₂
  have hu₁ : X₁ * Z₂ ^ 2 = x₁ * t ^ 2 := by
    dsimp [x₁, t]
    field_simp
  have hu₂ : X₂ * Z₁ ^ 2 = x₂ * t ^ 2 := by
    dsimp [x₂, t]
    field_simp
  have hs₁ : Y₁ * Z₂ ^ 3 = y₁ * t ^ 3 := by
    dsimp [y₁, t]
    field_simp
  have hs₂ : Y₂ * Z₁ ^ 3 = y₂ * t ^ 3 := by
    dsimp [y₂, t]
    field_simp
  change addX (X₁ * Z₂ ^ 2)
    (X₂ * Z₁ ^ 2 - X₁ * Z₂ ^ 2)
    (Y₂ * Z₁ ^ 3 - Y₁ * Z₂ ^ 3) /
    (addZ (X₂ * Z₁ ^ 2 - X₁ * Z₂ ^ 2) Z₁ Z₂) ^ 2 =
    ((y₂ - y₁) / (x₂ - x₁)) ^ 2 - x₁ - x₂
  rw [hu₁, hu₂, hs₁, hs₂]
  rw [show x₂ * t ^ 2 - x₁ * t ^ 2 = (x₂ - x₁) * t ^ 2 by ring,
    show y₂ * t ^ 3 - y₁ * t ^ 3 = (y₂ - y₁) * t ^ 3 by ring]
  rw [show addZ ((x₂ - x₁) * t ^ 2) Z₁ Z₂ =
    (x₂ - x₁) * t ^ 3 by dsimp [addZ, t]; ring]
  exact addX_affine x₁ y₁ x₂ y₂ t hdx ht

theorem addY_normalized (X₁ Y₁ Z₁ X₂ Y₂ Z₂ : F)
    (hz₁ : Z₁ ≠ 0) (hz₂ : Z₂ ≠ 0)
    (hdx : X₂ / Z₂ ^ 2 - X₁ / Z₁ ^ 2 ≠ 0) :
    let u₁ := X₁ * Z₂ ^ 2
    let u₂ := X₂ * Z₁ ^ 2
    let s₁ := Y₁ * Z₂ ^ 3
    let s₂ := Y₂ * Z₁ ^ 3
    addY u₁ s₁ (u₂ - u₁) (s₂ - s₁) /
      (addZ (u₂ - u₁) Z₁ Z₂) ^ 3 =
      ((Y₂ / Z₂ ^ 3 - Y₁ / Z₁ ^ 3) /
        (X₂ / Z₂ ^ 2 - X₁ / Z₁ ^ 2)) *
        (X₁ / Z₁ ^ 2 -
          (((Y₂ / Z₂ ^ 3 - Y₁ / Z₁ ^ 3) /
            (X₂ / Z₂ ^ 2 - X₁ / Z₁ ^ 2)) ^ 2 -
            X₁ / Z₁ ^ 2 - X₂ / Z₂ ^ 2)) -
        Y₁ / Z₁ ^ 3 := by
  let x₁ := X₁ / Z₁ ^ 2
  let y₁ := Y₁ / Z₁ ^ 3
  let x₂ := X₂ / Z₂ ^ 2
  let y₂ := Y₂ / Z₂ ^ 3
  let t := Z₁ * Z₂
  have ht : t ≠ 0 := mul_ne_zero hz₁ hz₂
  have hu₁ : X₁ * Z₂ ^ 2 = x₁ * t ^ 2 := by
    dsimp [x₁, t]
    field_simp
  have hu₂ : X₂ * Z₁ ^ 2 = x₂ * t ^ 2 := by
    dsimp [x₂, t]
    field_simp
  have hs₁ : Y₁ * Z₂ ^ 3 = y₁ * t ^ 3 := by
    dsimp [y₁, t]
    field_simp
  have hs₂ : Y₂ * Z₁ ^ 3 = y₂ * t ^ 3 := by
    dsimp [y₂, t]
    field_simp
  change addY (X₁ * Z₂ ^ 2) (Y₁ * Z₂ ^ 3)
    (X₂ * Z₁ ^ 2 - X₁ * Z₂ ^ 2)
    (Y₂ * Z₁ ^ 3 - Y₁ * Z₂ ^ 3) /
    (addZ (X₂ * Z₁ ^ 2 - X₁ * Z₂ ^ 2) Z₁ Z₂) ^ 3 =
    ((y₂ - y₁) / (x₂ - x₁)) *
      (x₁ - (((y₂ - y₁) / (x₂ - x₁)) ^ 2 - x₁ - x₂)) - y₁
  rw [hu₁, hu₂, hs₁, hs₂]
  rw [show x₂ * t ^ 2 - x₁ * t ^ 2 = (x₂ - x₁) * t ^ 2 by ring,
    show y₂ * t ^ 3 - y₁ * t ^ 3 = (y₂ - y₁) * t ^ 3 by ring]
  rw [show addZ ((x₂ - x₁) * t ^ 2) Z₁ Z₂ =
    (x₂ - x₁) * t ^ 3 by dsimp [addZ, t]; ring]
  exact addY_affine x₁ y₁ x₂ y₂ t hdx ht

end Field

end EcdsaRef.Jacobian
