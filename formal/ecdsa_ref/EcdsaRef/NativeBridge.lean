module

public import NativeSecpVerify
public import Mathlib.Data.ZMod.Basic
import Mathlib.Tactic

@[expose] public section

namespace EcdsaRef.NativeBridge

open NativeSecpVerify

/-- The native subtraction helper denotes field subtraction on canonical
    inputs. This is the first bridge from executable `Nat` arithmetic to
    the algebraic Jacobian specification. -/
theorem subMod_cast (a b : Nat) (hb : b < p) :
    ((subMod a b p : Nat) : ZMod p) = (a : ZMod p) - (b : ZMod p) := by
  have hle : b ≤ a + p := by omega
  simp [subMod, Nat.cast_sub hle]

theorem subMod_lt (a b : Nat) : subMod a b p < p :=
  Nat.mod_lt _ (by decide)

/-- The executable Jacobian doubling x-coordinate denotes the polynomial
    field formula used by the algebraic refinement proof. -/
theorem jacobianDouble_x_cast (a : NativeSecpVerify.Jacobian)
    (hz : a.z ≠ 0) (hy : a.y ≠ 0) :
    ((NativeSecpVerify.jacobianDouble a).x : ZMod p) =
      (3 * (a.x : ZMod p) ^ 2) ^ 2 -
        2 * (4 * (a.x : ZMod p) * (a.y : ZMod p) ^ 2) := by
  have hp : 0 < p := by decide
  simp [NativeSecpVerify.jacobianDouble, hz, hy,
    subMod_cast, Nat.mod_lt, hp]
  ring

theorem jacobianDouble_y_cast (a : NativeSecpVerify.Jacobian)
    (hz : a.z ≠ 0) (hy : a.y ≠ 0) :
    ((NativeSecpVerify.jacobianDouble a).y : ZMod p) =
      (3 * (a.x : ZMod p) ^ 2) *
        (4 * (a.x : ZMod p) * (a.y : ZMod p) ^ 2 -
          ((3 * (a.x : ZMod p) ^ 2) ^ 2 -
            2 * (4 * (a.x : ZMod p) * (a.y : ZMod p) ^ 2))) -
        8 * (a.y : ZMod p) ^ 4 := by
  have hp : 0 < p := by decide
  simp [NativeSecpVerify.jacobianDouble, hz, hy,
    subMod_cast, subMod_lt, Nat.mod_lt, hp]
  ring

theorem jacobianDouble_z_cast (a : NativeSecpVerify.Jacobian)
    (hz : a.z ≠ 0) (hy : a.y ≠ 0) :
    ((NativeSecpVerify.jacobianDouble a).z : ZMod p) =
      2 * (a.y : ZMod p) * (a.z : ZMod p) := by
  simp [NativeSecpVerify.jacobianDouble, hz, hy]

theorem jacobianDouble_zero_of_z_zero (a : NativeSecpVerify.Jacobian)
    (hz : a.z = 0) :
    NativeSecpVerify.jacobianDouble a = jacobianZero := by
  simp [NativeSecpVerify.jacobianDouble, hz]

theorem jacobianDouble_zero_of_y_zero (a : NativeSecpVerify.Jacobian)
    (hy : a.y = 0) :
    NativeSecpVerify.jacobianDouble a = jacobianZero := by
  simp [NativeSecpVerify.jacobianDouble, hy]

theorem jacobianAdd_x_cast (a b : NativeSecpVerify.Jacobian)
    (hza : a.z ≠ 0) (hzb : b.z ≠ 0)
    (hu : a.x * b.z ^ 2 % p ≠ b.x * a.z ^ 2 % p) :
    let u₁ : ZMod p := (a.x : ZMod p) * (b.z : ZMod p) ^ 2
    let u₂ : ZMod p := (b.x : ZMod p) * (a.z : ZMod p) ^ 2
    let s₁ : ZMod p := (a.y : ZMod p) * (b.z : ZMod p) ^ 3
    let s₂ : ZMod p := (b.y : ZMod p) * (a.z : ZMod p) ^ 3
    ((NativeSecpVerify.jacobianAdd a b).x : ZMod p) =
      (s₂ - s₁) ^ 2 - (u₂ - u₁) ^ 3 - 2 * u₁ * (u₂ - u₁) ^ 2 := by
  have hp : 0 < p := by decide
  have hu' : a.x * (b.z * b.z) % p ≠ b.x * (a.z * a.z) % p := by
    simpa [pow_two] using hu
  simp [NativeSecpVerify.jacobianAdd, hza, hzb]
  simp [hu', subMod_cast, Nat.mod_lt, hp]
  ring

theorem jacobianAdd_z_cast (a b : NativeSecpVerify.Jacobian)
    (hza : a.z ≠ 0) (hzb : b.z ≠ 0)
    (hu : a.x * b.z ^ 2 % p ≠ b.x * a.z ^ 2 % p) :
    ((NativeSecpVerify.jacobianAdd a b).z : ZMod p) =
      ((b.x : ZMod p) * (a.z : ZMod p) ^ 2 -
        (a.x : ZMod p) * (b.z : ZMod p) ^ 2) *
        (a.z : ZMod p) * (b.z : ZMod p) := by
  have hp : 0 < p := by decide
  have hu' : a.x * (b.z * b.z) % p ≠ b.x * (a.z * a.z) % p := by
    simpa [pow_two] using hu
  simp [NativeSecpVerify.jacobianAdd, hza, hzb]
  simp [hu', subMod_cast, Nat.mod_lt, hp]
  ring

theorem jacobianAdd_y_cast (a b : NativeSecpVerify.Jacobian)
    (hza : a.z ≠ 0) (hzb : b.z ≠ 0)
    (hu : a.x * b.z ^ 2 % p ≠ b.x * a.z ^ 2 % p) :
    let u₁ : ZMod p := (a.x : ZMod p) * (b.z : ZMod p) ^ 2
    let u₂ : ZMod p := (b.x : ZMod p) * (a.z : ZMod p) ^ 2
    let s₁ : ZMod p := (a.y : ZMod p) * (b.z : ZMod p) ^ 3
    let s₂ : ZMod p := (b.y : ZMod p) * (a.z : ZMod p) ^ 3
    ((NativeSecpVerify.jacobianAdd a b).y : ZMod p) =
      (s₂ - s₁) *
        (u₁ * (u₂ - u₁) ^ 2 -
          ((s₂ - s₁) ^ 2 - (u₂ - u₁) ^ 3 -
            2 * u₁ * (u₂ - u₁) ^ 2)) -
        s₁ * (u₂ - u₁) ^ 3 := by
  have hp : 0 < p := by decide
  have hu' : a.x * (b.z * b.z) % p ≠ b.x * (a.z * a.z) % p := by
    simpa [pow_two] using hu
  simp [NativeSecpVerify.jacobianAdd, hza, hzb]
  simp [hu', subMod_cast, subMod_lt, Nat.mod_lt, hp]
  ring

theorem jacobianAdd_left_zero (b : NativeSecpVerify.Jacobian) :
    NativeSecpVerify.jacobianAdd jacobianZero b = b := by
  simp [NativeSecpVerify.jacobianAdd, jacobianZero]

theorem jacobianAdd_right_zero (a : NativeSecpVerify.Jacobian)
    (ha : a.z ≠ 0) :
    NativeSecpVerify.jacobianAdd a jacobianZero = a := by
  simp [NativeSecpVerify.jacobianAdd, jacobianZero, ha]

theorem jacobianAdd_right_zero_of_left_zero (a : NativeSecpVerify.Jacobian)
    (ha : a.z = 0) :
    NativeSecpVerify.jacobianAdd a jacobianZero = jacobianZero := by
  simp [NativeSecpVerify.jacobianAdd, jacobianZero, ha]

theorem jacobianAdd_same_u_same_s (a b : NativeSecpVerify.Jacobian)
    (hza : a.z ≠ 0) (hzb : b.z ≠ 0)
    (hu : a.x * b.z ^ 2 % p = b.x * a.z ^ 2 % p)
    (hs : a.y * b.z ^ 3 % p = b.y * a.z ^ 3 % p) :
    NativeSecpVerify.jacobianAdd a b = NativeSecpVerify.jacobianDouble a := by
  have hu' : a.x * (b.z * b.z) % p = b.x * (a.z * a.z) % p := by
    simpa [pow_two] using hu
  have hs' : a.y * b.z * (b.z * b.z) % p = b.y * a.z * (a.z * a.z) % p := by
    simpa [pow_succ, pow_two, Nat.mul_assoc, Nat.mul_comm, Nat.mul_left_comm] using hs
  simp [NativeSecpVerify.jacobianAdd, hza, hzb, hu', hs']

theorem jacobianAdd_same_u_opposite_s (a b : NativeSecpVerify.Jacobian)
    (hza : a.z ≠ 0) (hzb : b.z ≠ 0)
    (hu : a.x * b.z ^ 2 % p = b.x * a.z ^ 2 % p)
    (hs : a.y * b.z ^ 3 % p ≠ b.y * a.z ^ 3 % p) :
    NativeSecpVerify.jacobianAdd a b = jacobianZero := by
  have hu' : a.x * (b.z * b.z) % p = b.x * (a.z * a.z) % p := by
    simpa [pow_two] using hu
  have hs' : a.y * b.z * (b.z * b.z) % p ≠ b.y * a.z * (a.z * a.z) % p := by
    simpa [pow_succ, pow_two, Nat.mul_assoc, Nat.mul_comm, Nat.mul_left_comm] using hs
  simp [NativeSecpVerify.jacobianAdd, hza, hzb, hu', hs']

end EcdsaRef.NativeBridge
