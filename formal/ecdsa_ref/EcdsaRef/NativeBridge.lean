module

public import NativeSecpVerify
public import EcdsaRef.DoubleAndAdd
public import EcdsaRef.Jacobian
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

/-- Every coordinate is the canonical natural-number representative of its
    `ZMod p` value. This is a representation invariant, separate from the
    elliptic-curve equation. -/
def canonical (a : NativeSecpVerify.Jacobian) : Prop :=
  a.x < p ∧ a.y < p ∧ a.z < p

theorem canonical_zero : canonical jacobianZero := by
  simp [canonical, jacobianZero, p]

theorem canonical_ofAffine (point : NativeSecpVerify.Point)
    (hx : point.x < p) (hy : point.y < p) :
    canonical (jacobianOfAffine point) := by
  exact ⟨hx, hy, by simp [jacobianOfAffine, p]⟩

theorem canonical_double (a : NativeSecpVerify.Jacobian)
    (_ha : canonical a) : canonical (jacobianDouble a) := by
  unfold jacobianDouble
  split_ifs
  · exact canonical_zero
  · exact ⟨Nat.mod_lt _ (by decide), Nat.mod_lt _ (by decide),
      Nat.mod_lt _ (by decide)⟩

theorem canonical_add (a b : NativeSecpVerify.Jacobian)
    (ha : canonical a) (hb : canonical b) :
    canonical (jacobianAdd a b) := by
  by_cases hza : a.z = 0
  · simpa [jacobianAdd, hza] using hb
  by_cases hzb : b.z = 0
  · simpa [jacobianAdd, hza, hzb] using ha
  by_cases hu : a.x * (b.z * b.z) % p = b.x * (a.z * a.z) % p
  · by_cases hs : a.y * b.z * (b.z * b.z) % p =
        b.y * a.z * (a.z * a.z) % p
    · simpa [jacobianAdd, hza, hzb, hu, hs] using canonical_double a ha
    · simpa [jacobianAdd, hza, hzb, hu, hs] using canonical_zero
  · simp [jacobianAdd, hza, hzb, hu, canonical]
    exact ⟨subMod_lt _ _, subMod_lt _ _, Nat.mod_lt _ (by decide)⟩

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

theorem jacobianDouble_x_poly (a : NativeSecpVerify.Jacobian)
    (hz : a.z ≠ 0) (hy : a.y ≠ 0) :
    ((jacobianDouble a).x : ZMod p) =
      EcdsaRef.Jacobian.doubleX (a.x : ZMod p) (a.y : ZMod p) := by
  rw [jacobianDouble_x_cast a hz hy]
  unfold EcdsaRef.Jacobian.doubleX
  ring

theorem jacobianDouble_y_poly (a : NativeSecpVerify.Jacobian)
    (hz : a.z ≠ 0) (hy : a.y ≠ 0) :
    ((jacobianDouble a).y : ZMod p) =
      EcdsaRef.Jacobian.doubleY (a.x : ZMod p) (a.y : ZMod p) := by
  rw [jacobianDouble_y_cast a hz hy]
  simp only [EcdsaRef.Jacobian.doubleY, EcdsaRef.Jacobian.doubleX]
  ring

theorem jacobianDouble_z_poly (a : NativeSecpVerify.Jacobian)
    (hz : a.z ≠ 0) (hy : a.y ≠ 0) :
    ((jacobianDouble a).z : ZMod p) =
      EcdsaRef.Jacobian.doubleZ (a.y : ZMod p) (a.z : ZMod p) := by
  rw [jacobianDouble_z_cast a hz hy]
  rfl

theorem jacobianDouble_zero_of_z_zero (a : NativeSecpVerify.Jacobian)
    (hz : a.z = 0) :
    NativeSecpVerify.jacobianDouble a = jacobianZero := by
  simp [NativeSecpVerify.jacobianDouble, hz]

theorem jacobianDouble_zero_of_y_zero (a : NativeSecpVerify.Jacobian)
    (hy : a.y = 0) :
    NativeSecpVerify.jacobianDouble a = jacobianZero := by
  simp [NativeSecpVerify.jacobianDouble, hy]

/-- The native representation permits the conventional `z = 0` encoding of
    infinity; finite points must satisfy the secp256k1 projective equation. -/
def curveValid (a : NativeSecpVerify.Jacobian) : Prop :=
  canonical a ∧ (a.z = 0 ∨
    EcdsaRef.Jacobian.onProjectiveCurve (7 : ZMod p)
      (a.x : ZMod p) (a.y : ZMod p) (a.z : ZMod p))

theorem curveValid_zero : curveValid jacobianZero :=
  ⟨canonical_zero, Or.inl rfl⟩

theorem curveValid_ofAffine (point : NativeSecpVerify.Point)
    (hx : point.x < p) (hy : point.y < p)
    (hcurve : (point.y : ZMod p) ^ 2 =
      (point.x : ZMod p) ^ 3 + 7) :
    curveValid (jacobianOfAffine point) := by
  refine ⟨canonical_ofAffine point hx hy, Or.inr ?_⟩
  simpa [EcdsaRef.Jacobian.onProjectiveCurve, jacobianOfAffine] using hcurve

theorem generator_curveValid : curveValid (jacobianOfAffine generator) := by
  apply curveValid_ofAffine
  · decide
  · decide
  · decide

theorem curveValid_double (a : NativeSecpVerify.Jacobian)
    (ha : curveValid a) : curveValid (jacobianDouble a) := by
  refine ⟨canonical_double a ha.1, ?_⟩
  by_cases hz : a.z = 0
  · left
    rw [jacobianDouble_zero_of_z_zero a hz]
    rfl
  by_cases hy : a.y = 0
  · left
    rw [jacobianDouble_zero_of_y_zero a hy]
    rfl
  right
  have hcurve := ha.2.resolve_left hz
  have hspec := EcdsaRef.Jacobian.double_onProjectiveCurve
    (7 : ZMod p) (a.x : ZMod p) (a.y : ZMod p) (a.z : ZMod p) hcurve
  have hx : ((jacobianDouble a).x : ZMod p) =
      EcdsaRef.Jacobian.doubleX (a.x : ZMod p) (a.y : ZMod p) :=
    jacobianDouble_x_poly a hz hy
  have hy' : ((jacobianDouble a).y : ZMod p) =
      EcdsaRef.Jacobian.doubleY (a.x : ZMod p) (a.y : ZMod p) :=
    jacobianDouble_y_poly a hz hy
  have hz' : ((jacobianDouble a).z : ZMod p) =
      EcdsaRef.Jacobian.doubleZ (a.y : ZMod p) (a.z : ZMod p) :=
    jacobianDouble_z_poly a hz hy
  simpa only [curveValid, hx, hy', hz'] using hspec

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

theorem curveValid_add_left_zero (b : NativeSecpVerify.Jacobian)
    (hb : curveValid b) : curveValid (jacobianAdd jacobianZero b) := by
  simpa [jacobianAdd_left_zero] using hb

theorem curveValid_add_right_zero (a : NativeSecpVerify.Jacobian)
    (ha : curveValid a) : curveValid (jacobianAdd a jacobianZero) := by
  by_cases hz : a.z = 0
  · simpa [jacobianAdd_right_zero_of_left_zero a hz] using curveValid_zero
  · simpa [jacobianAdd_right_zero a hz] using ha

theorem curveValid_add_same_u_same_s (a b : NativeSecpVerify.Jacobian)
    (ha : curveValid a) (hza : a.z ≠ 0) (hzb : b.z ≠ 0)
    (hu : a.x * b.z ^ 2 % p = b.x * a.z ^ 2 % p)
    (hs : a.y * b.z ^ 3 % p = b.y * a.z ^ 3 % p) :
    curveValid (jacobianAdd a b) := by
  rw [jacobianAdd_same_u_same_s a b hza hzb hu hs]
  exact curveValid_double a ha

theorem curveValid_add_same_u_opposite_s (a b : NativeSecpVerify.Jacobian)
    (hza : a.z ≠ 0) (hzb : b.z ≠ 0)
    (hu : a.x * b.z ^ 2 % p = b.x * a.z ^ 2 % p)
    (hs : a.y * b.z ^ 3 % p ≠ b.y * a.z ^ 3 % p) :
    curveValid (jacobianAdd a b) := by
  rw [jacobianAdd_same_u_opposite_s a b hza hzb hu hs]
  exact curveValid_zero

theorem curveValid_add_distinct (a b : NativeSecpVerify.Jacobian)
    (ha : curveValid a) (hb : curveValid b)
    (hza : a.z ≠ 0) (hzb : b.z ≠ 0)
    (hu : a.x * b.z ^ 2 % p ≠ b.x * a.z ^ 2 % p) :
    curveValid (jacobianAdd a b) := by
  refine ⟨canonical_add a b ha.1 hb.1, Or.inr ?_⟩
  let u₁ : ZMod p := (a.x : ZMod p) * (b.z : ZMod p) ^ 2
  let u₂ : ZMod p := (b.x : ZMod p) * (a.z : ZMod p) ^ 2
  let s₁ : ZMod p := (a.y : ZMod p) * (b.z : ZMod p) ^ 3
  let s₂ : ZMod p := (b.y : ZMod p) * (a.z : ZMod p) ^ 3
  have hspec := EcdsaRef.Jacobian.add_onProjectiveCurve
    (7 : ZMod p) (a.x : ZMod p) (a.y : ZMod p) (a.z : ZMod p)
    (b.x : ZMod p) (b.y : ZMod p) (b.z : ZMod p)
    (ha.2.resolve_left hza) (hb.2.resolve_left hzb)
  have hx : ((jacobianAdd a b).x : ZMod p) =
      EcdsaRef.Jacobian.addX u₁ (u₂ - u₁) (s₂ - s₁) := by
    rw [jacobianAdd_x_cast a b hza hzb hu]
    unfold EcdsaRef.Jacobian.addX
    rfl
  have hy : ((jacobianAdd a b).y : ZMod p) =
      EcdsaRef.Jacobian.addY u₁ s₁ (u₂ - u₁) (s₂ - s₁) := by
    rw [jacobianAdd_y_cast a b hza hzb hu]
    simp only [EcdsaRef.Jacobian.addY, EcdsaRef.Jacobian.addX]
    rfl
  have hz : ((jacobianAdd a b).z : ZMod p) =
      EcdsaRef.Jacobian.addZ (u₂ - u₁) (a.z : ZMod p) (b.z : ZMod p) := by
    rw [jacobianAdd_z_cast a b hza hzb hu]
    rfl
  change EcdsaRef.Jacobian.onProjectiveCurve (7 : ZMod p)
    ((jacobianAdd a b).x : ZMod p)
    ((jacobianAdd a b).y : ZMod p)
    ((jacobianAdd a b).z : ZMod p)
  rw [hx, hy, hz]
  exact hspec

theorem curveValid_add (a b : NativeSecpVerify.Jacobian)
    (ha : curveValid a) (hb : curveValid b) :
    curveValid (jacobianAdd a b) := by
  by_cases hza : a.z = 0
  · simpa [jacobianAdd, hza] using hb
  by_cases hzb : b.z = 0
  · simpa [jacobianAdd, hza, hzb] using ha
  by_cases hu : a.x * b.z ^ 2 % p = b.x * a.z ^ 2 % p
  · by_cases hs : a.y * b.z ^ 3 % p = b.y * a.z ^ 3 % p
    · exact curveValid_add_same_u_same_s a b ha hza hzb hu hs
    · exact curveValid_add_same_u_opposite_s a b hza hzb hu hs
  · exact curveValid_add_distinct a b ha hb hza hzb hu

/-- The executable recursive scalar loop refines ordinary scalar
    multiplication under an abstraction map that respects point addition
    and doubling. The operation premises are separate proof obligations. -/
theorem jacobianMulLoop_refines {E : Type*} [AddCommMonoid E]
    (valid : NativeSecpVerify.Jacobian → Prop)
    (abstract : NativeSecpVerify.Jacobian → E)
    (haddValid : ∀ a b, valid a → valid b → valid (jacobianAdd a b))
    (hdoubleValid : ∀ a, valid a → valid (jacobianDouble a))
    (hadd : ∀ a b, valid a → valid b →
      abstract (jacobianAdd a b) = abstract a + abstract b)
    (hdouble : ∀ a, valid a →
      abstract (jacobianDouble a) = abstract a + abstract a)
    (k : Nat) (acc base : NativeSecpVerify.Jacobian)
    (hacc : valid acc) (hbase : valid base) :
    abstract (jacobianMulLoop k acc base) =
      abstract acc + k • abstract base := by
  induction k using Nat.strong_induction_on generalizing acc base with
  | ind k ih =>
    by_cases hk : k = 0
    · subst k
      simp [jacobianMulLoop]
    · have hlt : k / 2 < k := Nat.div_lt_self (Nat.pos_of_ne_zero hk) (by decide)
      rw [jacobianMulLoop, dite_eq_right hk]
      have hnextAcc : valid (if k % 2 == 1 then jacobianAdd acc base else acc) := by
        by_cases hbit : k % 2 == 1
        · simpa [hbit] using haddValid acc base hacc hbase
        · simpa [hbit] using hacc
      have hnextBase : valid (jacobianDouble base) := hdoubleValid base hbase
      rw [ih (k / 2) hlt _ _ hnextAcc hnextBase]
      by_cases hbit : k % 2 == 1
      · simpa [hbit, hadd acc base hacc hbase, hdouble base hbase] using
          (EcdsaRef.DoubleAndAdd.step_preserves k (abstract acc) (abstract base)).symm
      · simpa [hbit, hdouble base hbase] using
          (EcdsaRef.DoubleAndAdd.step_preserves k (abstract acc) (abstract base)).symm

theorem jacobianMul_refines {E : Type*} [AddCommMonoid E]
    (valid : NativeSecpVerify.Jacobian → Prop)
    (abstract : NativeSecpVerify.Jacobian → E)
    (hzeroValid : valid jacobianZero)
    (hpointValid : ∀ point, valid (jacobianOfAffine point))
    (hzero : abstract jacobianZero = 0)
    (haddValid : ∀ a b, valid a → valid b → valid (jacobianAdd a b))
    (hdoubleValid : ∀ a, valid a → valid (jacobianDouble a))
    (hadd : ∀ a b, valid a → valid b →
      abstract (jacobianAdd a b) = abstract a + abstract b)
    (hdouble : ∀ a, valid a →
      abstract (jacobianDouble a) = abstract a + abstract a)
    (k : Nat) (point : NativeSecpVerify.Point) :
    abstract (jacobianMul k point) =
      k • abstract (jacobianOfAffine point) := by
  rw [jacobianMul, jacobianMulLoop_refines valid abstract haddValid hdoubleValid
    hadd hdouble k jacobianZero (jacobianOfAffine point) hzeroValid (hpointValid point)]
  simp [hzero]

/-- The concrete modular-coordinate bounds close the validity premises of the
    loop theorem. Only preservation of the group operation by the abstraction
    map remains as a hypothesis. -/
theorem jacobianMul_refines_canonical {E : Type*} [AddCommMonoid E]
    (abstract : NativeSecpVerify.Jacobian → E)
    (hzero : abstract jacobianZero = 0)
    (hadd : ∀ a b, canonical a → canonical b →
      abstract (jacobianAdd a b) = abstract a + abstract b)
    (hdouble : ∀ a, canonical a →
      abstract (jacobianDouble a) = abstract a + abstract a)
    (k : Nat) (point : NativeSecpVerify.Point)
    (hx : point.x < p) (hy : point.y < p) :
    abstract (jacobianMul k point) =
      k • abstract (jacobianOfAffine point) := by
  rw [jacobianMul, jacobianMulLoop_refines canonical abstract canonical_add
    canonical_double hadd hdouble k jacobianZero (jacobianOfAffine point)
    canonical_zero (canonical_ofAffine point hx hy)]
  simp [hzero]

theorem jacobianMulLoop_canonical (k : Nat)
    (acc base : NativeSecpVerify.Jacobian)
    (hacc : canonical acc) (hbase : canonical base) :
    canonical (jacobianMulLoop k acc base) := by
  induction k using Nat.strong_induction_on generalizing acc base with
  | ind k ih =>
    by_cases hk : k = 0
    · simpa [jacobianMulLoop, hk] using hacc
    · rw [jacobianMulLoop, dite_eq_right hk]
      apply ih (k / 2) (Nat.div_lt_self (Nat.pos_of_ne_zero hk) (by decide))
      · by_cases hbit : k % 2 == 1
        · simpa [hbit] using canonical_add acc base hacc hbase
        · simpa [hbit] using hacc
      · exact canonical_double base hbase

theorem jacobianMul_canonical (k : Nat) (point : NativeSecpVerify.Point)
    (hx : point.x < p) (hy : point.y < p) :
    canonical (jacobianMul k point) := by
  exact jacobianMulLoop_canonical k jacobianZero (jacobianOfAffine point)
    canonical_zero (canonical_ofAffine point hx hy)

theorem jacobianMulLoop_curveValid (k : Nat)
    (acc base : NativeSecpVerify.Jacobian)
    (hacc : curveValid acc) (hbase : curveValid base) :
    curveValid (jacobianMulLoop k acc base) := by
  induction k using Nat.strong_induction_on generalizing acc base with
  | ind k ih =>
    by_cases hk : k = 0
    · simpa [jacobianMulLoop, hk] using hacc
    · rw [jacobianMulLoop, dite_eq_right hk]
      apply ih (k / 2) (Nat.div_lt_self (Nat.pos_of_ne_zero hk) (by decide))
      · by_cases hbit : k % 2 == 1
        · simpa [hbit] using curveValid_add acc base hacc hbase
        · simpa [hbit] using hacc
      · exact curveValid_double base hbase

theorem jacobianMul_curveValid (k : Nat) (point : NativeSecpVerify.Point)
    (hx : point.x < p) (hy : point.y < p)
    (hcurve : (point.y : ZMod p) ^ 2 =
      (point.x : ZMod p) ^ 3 + 7) :
    curveValid (jacobianMul k point) := by
  exact jacobianMulLoop_curveValid k jacobianZero (jacobianOfAffine point)
    curveValid_zero (curveValid_ofAffine point hx hy hcurve)

theorem jacobianJointDigit_curveValid (a b : Nat)
    (g q gq : NativeSecpVerify.Jacobian)
    (hg : curveValid g) (hq : curveValid q) (hgq : curveValid gq) :
    curveValid (jacobianJointDigit a b g q gq) := by
  unfold jacobianJointDigit
  split_ifs <;> first | assumption | exact curveValid_zero

theorem jacobianJointLoop_curveValid (a b : Nat)
    (g q gq : NativeSecpVerify.Jacobian)
    (hg : curveValid g) (hq : curveValid q) (hgq : curveValid gq) :
    curveValid (jacobianJointLoop a b g q gq) := by
  induction hsum : a + b using Nat.strong_induction_on generalizing a b with
  | ind k ih =>
    by_cases hz : a + b = 0
    · simp [jacobianJointLoop, hz, curveValid_zero]
    · have hlt : a / 2 + b / 2 < k := by omega
      rw [jacobianJointLoop, dite_eq_right hz]
      exact curveValid_add _ _
        (curveValid_double _
          (ih (a / 2 + b / 2) hlt (a / 2) (b / 2) rfl))
        (jacobianJointDigit_curveValid a b g q gq hg hq hgq)

theorem generator_mul_curveValid (k : Nat) :
    curveValid (jacobianMul k generator) := by
  exact jacobianMulLoop_curveValid k jacobianZero (jacobianOfAffine generator)
    curveValid_zero generator_curveValid

/-- Curve validity, including all native point-operation branches, is now
    discharged. The two abstraction-map premises are the remaining group-law
    obligations for this scalar-multiplication refinement. -/
theorem jacobianMul_refines_curveValid {E : Type*} [AddCommMonoid E]
    (abstract : NativeSecpVerify.Jacobian → E)
    (hzero : abstract jacobianZero = 0)
    (hadd : ∀ a b, curveValid a → curveValid b →
      abstract (jacobianAdd a b) = abstract a + abstract b)
    (hdouble : ∀ a, curveValid a →
      abstract (jacobianDouble a) = abstract a + abstract a)
    (k : Nat) (point : NativeSecpVerify.Point)
    (hx : point.x < p) (hy : point.y < p)
    (hcurve : (point.y : ZMod p) ^ 2 =
      (point.x : ZMod p) ^ 3 + 7) :
    abstract (jacobianMul k point) =
      k • abstract (jacobianOfAffine point) := by
  rw [jacobianMul, jacobianMulLoop_refines curveValid abstract curveValid_add
    curveValid_double hadd hdouble k jacobianZero (jacobianOfAffine point)
    curveValid_zero (curveValid_ofAffine point hx hy hcurve)]
  simp [hzero]

end EcdsaRef.NativeBridge
