import Std
import ecdsa_algebra_proofs

/-!
  Selûne Linear-Memory Wasm Signing Blinding Algebra Proofs
  (`spec/wasm_signing_algebra_proofs.lean`).

  Discharges the four Lean 4.35.0 algebraic blinding obligations for Selûne v0.3.1
  (`WASM-SIGN-031`, `WASM-SIGN-032`, `WASM-SIGN-033`, `WASM-SIGN-050`) plus
  BIP-340 reduced-nonce parity invariance, unconditional `secp256k1_n` primality,
  exact 384-bit widened-scalar range bounds, concrete witnesses, and premise-drop
  negative controls using ONLY Lean 4.35.0 core/Std and `ecdsa_algebra_proofs`
  (ZERO `Quint`, ZERO `Veil`, ZERO `sorry`, ONLY `[propext, Classical.choice, Quot.sound]`):

  - **`WASM-SIGN-031` (`scalar_blind_equality`):**
    In any `Lean.Grind.AddCommGroup G`, from `n • P = 0`, proves `(k + r * n) • P = k • P`,
    with concrete witnesses on `CurvePtF79` (`n = 67`) and `ZMod secp256k1_n`, exact 384-bit
    range bounds `n + 1 ≤ k + r1 * n ≤ 2^128 * n - 1 < 2^384`, and premise-drop control.
  - **`WASM-SIGN-032` (`projective_scale_equality`):**
    Over any `Lean.Grind.Field F`, for `lambda ≠ 0` and `validProjective P`, proves
    `projectivize P ≠ none ∧ projectivize (scaleHomogeneous lambda P) = projectivize P`
    covering BOTH finite points (`Z ≠ 0`) and the valid infinity class `(0 : Y : 0)` with `Y ≠ 0`,
    with real `secp256k1` witnesses and premise-drop controls (`lambda = 0`, degenerate origin).
  - **`WASM-SIGN-033` (`inverse_blind_equality`):**
    Over prime-order `ZMod n` with `b ≠ 0`, `k ≠ 0`, proves `b * k ≠ 0 ∧ b * (b * k)⁻¹ = k⁻¹`,
    with concrete witnesses on `ZMod 67` and real 256-bit `ZMod secp256k1_n`, plus premise-drop
    controls (`b = 0`, `k = 0`).
  - **`WASM-SIGN-050` (`masked_ecdsa_equation`):**
    Over prime-order `ZMod n` with `b ≠ 0`, `k ≠ 0`, `d0 + d1 = d`, proves
    `b * k ≠ 0 ∧ b * ((b * k)⁻¹ * (z + r * d0) + ((b * k)⁻¹ * r) * d1) = k⁻¹ * (z + r * d)`,
    with concrete witnesses explicitly including `d0 = 0` on `ZMod 67` and `ZMod secp256k1_n`,
    plus premise-drop and missing-unblind negative controls.
  - **BIP-340 (`bip340_reduced_nonce_parity_invariance`):**
    Proves `[k + r * n]G = [k]G` preserves canonical affine Y parity and `[n - k]G = -([k]G)`
    preserves x-coordinate while flipping Y parity over any odd prime field `ZMod p`, with a
    concrete `CurvePtF79` witness.
-/

namespace WasmSigningAlgebra

open EcdsaAlgebra

universe u

/-! ==========================================================================
    Section 0: Unconditional `secp256k1_n` Primality & 384-Bit Range Bounds
    ========================================================================== -/

set_option exponentiation.threshold 512 in
set_option maxRecDepth 8192 in
/-- Kernel-verified unconditional primality proof for the pinned `secp256k1` subgroup
    order `secp256k1_n = 0xFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEBAAEDCE6AF48A03BBFD25E8CD0364141`
    (6-node Pocklington/Morrison certificate chain down to `321779`, ZERO `sorry`, ZERO axioms). -/
theorem secp256k1_n_prime : IsPrime secp256k1_n := by
  have hp321779 : IsPrime 321779 := isPrime_of_small (fuel := 570) (by decide) (by rfl)
  have hp3861349 : IsPrime 3861349 :=
    isPrime_of_pocklington (a := 2) (fuel := 23) (L := [321779])
      (by decide) (by decide)
      (by intro r hr; rcases List.mem_singleton.mp hr; exact hp321779)
      (by simp [listPairwiseDistinct])
      ⟨12, by decide⟩ (by decide) (by rfl)
      (by intro r hr; rcases List.mem_singleton.mp hr; decide)
  have hpQ3 : IsPrime 161906363569 :=
    isPrime_of_morrison (D := 7) (a := 53968787855) (b := 53968787856) (fuel := 39)
      (L := [3861349])
      (by decide) (by decide) (by decide)
      (by intro r hr; rcases List.mem_singleton.mp hr; exact hp3861349)
      (by simp [listPairwiseDistinct])
      ⟨41930, by decide⟩ (by decide) (by decide) (by decide) (by rfl)
      (by intro r hr; rcases List.mem_singleton.mp hr; decide)
  have hpQ2 : IsPrime 73062112045632292019 :=
    isPrime_of_pocklington (a := 2) (fuel := 67) (L := [161906363569])
      (by decide) (by decide)
      (by intro r hr; rcases List.mem_singleton.mp hr; exact hpQ3)
      (by simp [listPairwiseDistinct])
      ⟨451261522, by decide⟩ (by decide) (by rfl)
      (by intro r hr; rcases List.mem_singleton.mp hr; decide)
  have hpQ1 : IsPrime 12341932984887198129155268497677752943 :=
    isPrime_of_pocklington (a := 2) (fuel := 125) (L := [73062112045632292019])
      (by decide) (by decide)
      (by intro r hr; rcases List.mem_singleton.mp hr; exact hpQ2)
      (by simp [listPairwiseDistinct])
      ⟨168923846290931418, by decide⟩ (by decide) (by rfl)
      (by intro r hr; rcases List.mem_singleton.mp hr; decide)
  have hpQ0 : IsPrime 2300168931843757888934889794142140465088020300168077349902139959 :=
    isPrime_of_pocklington (a := 2) (fuel := 212)
      (L := [12341932984887198129155268497677752943])
      (by decide) (by decide)
      (by intro r hr; rcases List.mem_singleton.mp hr; exact hpQ1)
      (by simp [listPairwiseDistinct])
      ⟨186370233468317669684696106, by decide⟩ (by decide) (by rfl)
      (by intro r hr; rcases List.mem_singleton.mp hr; decide)
  exact isPrime_of_morrison (D := 5)
    (a := 57896044618658097711785492504343953926418782139537452191302581570759080747167)
    (b := 57896044618658097711785492504343953926418782139537452191302581570759080747168)
    (fuel := 257)
    (L := [2300168931843757888934889794142140465088020300168077349902139959])
    (by decide) (by decide) (by decide)
    (by intro r hr; rcases List.mem_singleton.mp hr; exact hpQ0)
    (by simp [listPairwiseDistinct])
    ⟨50340689170382, by decide⟩ (by decide) (by decide) (by decide) (by rfl)
    (by intro r hr; rcases List.mem_singleton.mp hr; decide)

/-- Unconditional real scalar field `F_{n_secp256k1}`. -/
instance instFieldSecp256k1N : Lean.Grind.Field (ZMod secp256k1_n) :=
  ZMod.mkFieldOfPrime secp256k1_n secp256k1_n_prime

instance instAddCommGroupSecp256k1N : Lean.Grind.AddCommGroup (ZMod secp256k1_n) :=
  ZMod.mkAddCommGroup secp256k1_n secp256k1_n_prime.1

set_option exponentiation.threshold 512 in
/-- Exact 384-bit widened scalar range bounds for `secp256k1`:
    for `1 ≤ k < n` and `1 ≤ r1 < 2^128`, proves
    `n + 1 ≤ k + r1 * n ≤ 2^128 * n - 1 < 2^384` and `(k + r1 * n) % n = k`. -/
theorem widened_384_scalar_bounds_secp256k1 (k r1 : Nat)
    (hk_lo : 1 ≤ k) (hk_hi : k < secp256k1_n)
    (hr_lo : 1 ≤ r1) (hr_hi : r1 < 2 ^ 128) :
    secp256k1_n + 1 ≤ k + r1 * secp256k1_n ∧
    k + r1 * secp256k1_n ≤ 2 ^ 128 * secp256k1_n - 1 ∧
    k + r1 * secp256k1_n < 2 ^ 384 ∧
    (k + r1 * secp256k1_n) % secp256k1_n = k := by
  have hn_lt : secp256k1_n < 2 ^ 256 := by decide
  have h1 : secp256k1_n + 1 ≤ k + r1 * secp256k1_n := by
    have hmul : 1 * secp256k1_n ≤ r1 * secp256k1_n := Nat.mul_le_mul_right secp256k1_n hr_lo
    omega
  have h2 : k + r1 * secp256k1_n ≤ 2 ^ 128 * secp256k1_n - 1 := by
    have hr_le : r1 ≤ 2 ^ 128 - 1 := Nat.le_sub_one_of_lt hr_hi
    have hmul : r1 * secp256k1_n ≤ (2 ^ 128 - 1) * secp256k1_n :=
      Nat.mul_le_mul_right secp256k1_n hr_le
    have hsub : (2 ^ 128 - 1) * secp256k1_n + secp256k1_n = 2 ^ 128 * secp256k1_n := by decide
    omega
  have h3 : k + r1 * secp256k1_n < 2 ^ 384 := by
    have hpow : 2 ^ 128 * secp256k1_n < 2 ^ 128 * 2 ^ 256 :=
      Nat.mul_lt_mul_of_pos_left hn_lt (by decide)
    have h384 : 2 ^ 128 * 2 ^ 256 = 2 ^ 384 := by decide
    omega
  have h4 : (k + r1 * secp256k1_n) % secp256k1_n = k := by
    rw [Nat.add_mul_mod_self_right, Nat.mod_eq_of_lt hk_hi]
  exact ⟨h1, h2, h3, h4⟩

/-! ==========================================================================
    Section 1: `WASM-SIGN-031` — Scalar Blinding Equality (`(k + r * n) • G = k • G`)
    ========================================================================== -/

/-- Natural scalar multiplication `k • P` in any `Lean.Grind.AddCommGroup G`. -/
def natSmul {G : Type u} [Lean.Grind.AddCommGroup G] : Nat → G → G
  | 0, _ => 0
  | k + 1, P => natSmul k P + P

/-- Canonical `SMul Nat G` instance on any `Lean.Grind.AddCommGroup G`. -/
scoped instance instNatSmulAddCommGroup {G : Type u} [Lean.Grind.AddCommGroup G] : SMul Nat G where
  smul := natSmul

theorem natSmul_zero_pt {G : Type u} [Lean.Grind.AddCommGroup G] (k : Nat) :
    natSmul k (0 : G) = 0 := by
  induction k with
  | zero => rfl
  | succ k ih =>
    unfold natSmul
    rw [ih, Lean.Grind.AddCommMonoid.add_zero]

theorem natSmul_add {G : Type u} [Lean.Grind.AddCommGroup G] (a b : Nat) (P : G) :
    natSmul (a + b) P = natSmul a P + natSmul b P := by
  induction b with
  | zero =>
    change natSmul a P = natSmul a P + 0
    rw [Lean.Grind.AddCommMonoid.add_zero]
  | succ b ih =>
    have hsucc : a + (b + 1) = (a + b) + 1 := Nat.add_assoc a b 1
    rw [hsucc]
    change natSmul (a + b) P + P = natSmul a P + (natSmul b P + P)
    rw [ih, Lean.Grind.AddCommMonoid.add_assoc]

theorem natSmul_mul {G : Type u} [Lean.Grind.AddCommGroup G] (a b : Nat) (P : G) :
    natSmul (a * b) P = natSmul a (natSmul b P) := by
  induction a with
  | zero =>
    rw [Nat.zero_mul]; rfl
  | succ a ih =>
    rw [Nat.succ_mul, natSmul_add, ih]
    rfl

theorem natSmul_neg_sub {G : Type u} [Lean.Grind.AddCommGroup G]
    (P : G) (n k : Nat) (hAnn : natSmul n P = 0) (hk : k ≤ n) :
    natSmul (n - k) P = -(natSmul k P) := by
  have hsum : natSmul (n - k) P + natSmul k P = 0 := by
    rw [← natSmul_add, Nat.sub_add_cancel hk, hAnn]
  have hneg : -(natSmul k P) + natSmul k P = 0 := Lean.Grind.AddCommGroup.neg_add_cancel _
  have h1 : (natSmul (n - k) P + natSmul k P) + -(natSmul k P) =
            (-(natSmul k P) + natSmul k P) + -(natSmul k P) := by
    rw [hsum, hneg]
  have hcancel : ∀ x : G, (x + natSmul k P) + -(natSmul k P) = x := by
    intro x
    rw [Lean.Grind.AddCommMonoid.add_assoc,
        Lean.Grind.AddCommMonoid.add_comm (natSmul k P),
        Lean.Grind.AddCommGroup.neg_add_cancel,
        Lean.Grind.AddCommMonoid.add_zero]
  rw [hcancel, hcancel] at h1
  exact h1

/-- **`WASM-SIGN-031` (`scalar_blind_equality`):**
    In any `Lean.Grind.AddCommGroup G`, from `n • P = 0`, proves `(k + r * n) • P = k • P`. -/
theorem scalar_blind_equality {G : Type u} [Lean.Grind.AddCommGroup G]
    (P : G) (n k r : Nat) (hAnn : n • P = 0) :
    (k + r * n) • P = k • P := by
  change natSmul (k + r * n) P = natSmul k P
  change natSmul n P = 0 at hAnn
  rw [natSmul_add, natSmul_mul, hAnn, natSmul_zero_pt, Lean.Grind.AddCommMonoid.add_zero]

private theorem curvePtF79_natSmul_eq_iterAdd (k : Nat) (P : CurvePtF79) :
    natSmul k P = CurvePtF79.iterAdd k P := by
  induction k with
  | zero => rfl
  | succ k ih =>
    unfold natSmul CurvePtF79.iterAdd
    rw [ih]
    rfl

private theorem zmod_natSmul_eq_ofNat {m : Nat} (hm2 : 2 ≤ m) (k : Nat) :
    letI : Lean.Grind.AddCommGroup (ZMod m) := ZMod.mkAddCommGroup m hm2
    natSmul k (ZMod.ofNat' m (by omega) 1) = ZMod.ofNat' m (by omega) k := by
  letI : Lean.Grind.AddCommGroup (ZMod m) := ZMod.mkAddCommGroup m hm2
  induction k with
  | zero =>
    apply ZMod.ext; change 0 = 0 % m; simp
  | succ k ih =>
    unfold natSmul
    rw [ih]
    apply ZMod.ext
    change (k % m + 1 % m) % m = (k + 1) % m
    rw [← Nat.add_mod]

private theorem curvePtF79_natSmul_G (k : Nat) :
    natSmul k G_curve_f79 = CurvePtF79.ofScalar (ZMod.ofNat' 67 (by omega) k) := by
  rw [curvePtF79_natSmul_eq_iterAdd, ← CurvePtF79.smul_eq_iterAdd]
  change CurvePtF79.ofScalar (ZMod.ofNat' 67 (by omega) k * (CurvePtF79.ofScalar 1).toScalar) = _
  have ht : (CurvePtF79.ofScalar 1).toScalar = (1 : ZMod 67) := by decide
  rw [ht]
  have h1 : ZMod.ofNat' 67 (by omega) k * (1 : ZMod 67) = ZMod.ofNat' 67 (by omega) k := by grind
  rw [h1]

/-- Concrete witness for `WASM-SIGN-031` on the real projective curve `CurvePtF79`
    (`E(F_79)` of prime order `n = 67`, `G = (1, 18, 1)`). -/
theorem scalar_blind_equality_witness_f79 :
    G_curve_f79 ≠ (0 : CurvePtF79) ∧
    (67 : Nat) • G_curve_f79 = 0 ∧
    (10 + 42 * 67 : Nat) • G_curve_f79 = (10 : Nat) • G_curve_f79 := by
  have hGne : G_curve_f79 ≠ (0 : CurvePtF79) := by
    intro h
    have hsc : G_curve_f79.toScalar = (0 : CurvePtF79).toScalar := congrArg CurvePtF79.toScalar h
    revert hsc; decide
  have hAnn : (67 : Nat) • G_curve_f79 = 0 := by
    change natSmul 67 G_curve_f79 = 0
    rw [curvePtF79_natSmul_G]
    have h0 : ZMod.ofNat' 67 (by omega) 67 = (0 : ZMod 67) := by decide
    rw [h0]
    exact CurvePtF79.ext rfl
  exact ⟨hGne, hAnn, scalar_blind_equality G_curve_f79 67 10 42 hAnn⟩

/-- Concrete witness for `WASM-SIGN-031` on the real 256-bit `secp256k1` order group
    `ZMod secp256k1_n` with a genuine 128-bit blind `r = 2^127 + 12345`. -/
theorem scalar_blind_equality_witness_secp256k1_n :
    let g : ZMod secp256k1_n := (1 : ZMod secp256k1_n)
    let k : Nat := 0x123456789ABCDEF
    let r : Nat := 2 ^ 127 + 12345
    g ≠ 0 ∧
    secp256k1_n • g = 0 ∧
    (k + r * secp256k1_n) • g = k • g := by
  intro g k r
  have hgne : g ≠ 0 := by decide
  have h1 : g = ZMod.ofNat' secp256k1_n (by have := secp256k1_n_prime.1; omega) 1 := rfl
  have hAnn : secp256k1_n • g = 0 := by
    change natSmul secp256k1_n g = 0
    rw [h1, zmod_natSmul_eq_ofNat secp256k1_n_prime.1 secp256k1_n]
    apply ZMod.ext
    change secp256k1_n % secp256k1_n = 0
    exact Nat.mod_self secp256k1_n
  exact ⟨hgne, hAnn, scalar_blind_equality g secp256k1_n k r hAnn⟩

/-- Premise-drop negative control for `WASM-SIGN-031`:
    dropping `n • P = 0` falsifies `(k + r * n) • P = k • P` on `CurvePtF79`. -/
theorem scalar_blind_equality_drop_annihilates :
    ∃ (P : CurvePtF79) (n k r : Nat),
      n • P ≠ 0 ∧ (k + r * n) • P ≠ k • P := by
  refine ⟨G_curve_f79, 5, 10, 1, ?_, ?_⟩
  · change natSmul 5 G_curve_f79 ≠ 0
    rw [curvePtF79_natSmul_G]
    intro h
    have hsc := congrArg CurvePtF79.toScalar h
    revert hsc; decide
  · change natSmul (10 + 1 * 5) G_curve_f79 ≠ natSmul 10 G_curve_f79
    rw [curvePtF79_natSmul_G, curvePtF79_natSmul_G]
    intro h
    have hsc := congrArg CurvePtF79.toScalar h
    revert hsc; decide

/-! ==========================================================================
    Section 2: `WASM-SIGN-032` — Homogeneous Projective Scaling Equality
    ========================================================================== -/

/-- Homogeneous projective point `(X : Y : Z)` over `F` (exact alias for `EcdsaAlgebra.ProjPt F`). -/
abbrev HomogeneousPoint (F : Type u) := ProjPt F

/-- Homogeneous coordinate scaling `(X, Y, Z) ↦ (λ·X, λ·Y, λ·Z)`. -/
def scaleHomogeneous {F : Type u} [Lean.Grind.CommRing F]
    (lam : F) (P : HomogeneousPoint F) : HomogeneousPoint F :=
  scalePt lam P

/-- Canonical projective equivalence class: either a finite affine point `(x, y)` or infinity `𝒪`. -/
inductive ProjectiveClass (F : Type u) where
  | finite (x y : F)
  | infinity
  deriving DecidableEq, Repr

/-- Valid homogeneous RCB projective triple:
    either finite (`Z ≠ 0`) or valid infinity `(0 : Y : 0)` with `Y ≠ 0`. -/
def validProjective {F : Type u} [Lean.Grind.CommRing F] (P : HomogeneousPoint F) : Prop :=
  P.Z ≠ 0 ∨ (P.Z = 0 ∧ P.X = 0 ∧ P.Y ≠ 0)

/-- Projective quotient map to `Option (ProjectiveClass F)`:
    maps finite triples `(X, Y, Z)` (`Z ≠ 0`) to `some (.finite (X * Z⁻¹) (Y * Z⁻¹))`,
    valid infinity `(0, Y, 0)` (`Y ≠ 0`) to `some .infinity`, and invalid triples to `none`. -/
noncomputable def projectivize {F : Type u} [Lean.Grind.Field F]
    (P : HomogeneousPoint F) : Option (ProjectiveClass F) := by
  classical
  exact if P.Z ≠ 0 then
    some (.finite (P.X * P.Z⁻¹) (P.Y * P.Z⁻¹))
  else if P.X = 0 ∧ P.Y ≠ 0 then
    some .infinity
  else
    none

/-- Every valid projective curve point (`onCurveProj a b P`) satisfies `validProjective P`,
    and homogeneous scaling by nonzero `lambda` preserves `onCurveProj a b`. -/
theorem onCurveProj_implies_validProjective {F : Type u} [Lean.Grind.Field F]
    (a b : F) (P : HomogeneousPoint F) (hP : onCurveProj a b P) :
    validProjective P := by
  by_cases hZ : P.Z = 0
  · right
    rcases hP with ⟨hNZ, hEq⟩
    have hX3 : P.X ^ 3 = 0 := by
      unfold onCurve at hEq
      rw [hZ] at hEq
      grind
    have hX : P.X = 0 := field_eq_zero_of_pow_three_eq_zero hX3
    have hY : P.Y ≠ 0 := by
      rcases hNZ with hx | hy | hz
      · exact False.elim (hx hX)
      · exact hy
      · exact False.elim (hz hZ)
    exact ⟨hZ, hX, hY⟩
  · exact Or.inl hZ

/-- **`WASM-SIGN-032` (`projective_scale_equality`):**
    Over any field `F`, for `lambda ≠ 0` and `validProjective P`, proves
    `projectivize P ≠ none ∧ projectivize (scaleHomogeneous lambda P) = projectivize P`,
    covering BOTH finite points and the valid infinity class `(0 : Y : 0)`. -/
theorem projective_scale_equality {F : Type u} [Lean.Grind.Field F]
    (P : HomogeneousPoint F) (lambda : F)
    (hLam : lambda ≠ 0) (hValid : validProjective P) :
    projectivize P ≠ none ∧ projectivize (scaleHomogeneous lambda P) = projectivize P := by
  rcases hValid with hZ | ⟨hZ, hX, hY⟩
  · -- Finite case: Z ≠ 0
    have hLamZ : lambda * P.Z ≠ 0 := field_mul_ne_zero hLam hZ
    have hP : projectivize P = some (.finite (P.X * P.Z⁻¹) (P.Y * P.Z⁻¹)) := by
      unfold projectivize
      simp [hZ]
    have hS : projectivize (scaleHomogeneous lambda P) =
        some (.finite ((lambda * P.X) * (lambda * P.Z)⁻¹) ((lambda * P.Y) * (lambda * P.Z)⁻¹)) := by
      unfold projectivize scaleHomogeneous scalePt
      simp [hLamZ]
    rw [hP, hS]
    refine ⟨by simp, ?_⟩
    rw [field_scale_ratio hLam hZ, field_scale_ratio hLam hZ]
  · -- Infinity case: Z = 0, X = 0, Y ≠ 0
    have hLamZ : lambda * P.Z = 0 := by rw [hZ]; grind
    have hLamX : lambda * P.X = 0 := by rw [hX]; grind
    have hLamY : lambda * P.Y ≠ 0 := field_mul_ne_zero hLam hY
    have hP : projectivize P = some .infinity := by
      unfold projectivize
      simp [hZ, hX, hY]
    have hS : projectivize (scaleHomogeneous lambda P) = some .infinity := by
      unfold projectivize scaleHomogeneous scalePt
      simp [hLamZ, hLamX, hLamY]
    rw [hP, hS]
    exact ⟨by simp, rfl⟩

/-- Concrete witness for `WASM-SIGN-032` over REAL `secp256k1` (`ZMod secp256k1_p`),
    covering BOTH the finite generator `G_secp256k1` AND the infinity point `infPt = (0, 1, 0)`. -/
theorem projective_scale_equality_witness_secp256k1 :
    let lam : ZMod secp256k1_p := (0x123456789ABCDEF : ZMod secp256k1_p)
    let infP : HomogeneousPoint (ZMod secp256k1_p) := infPt
    lam ≠ 0 ∧
    validProjective G_secp256k1 ∧
    projectivize G_secp256k1 ≠ none ∧
    projectivize (scaleHomogeneous lam G_secp256k1) = projectivize G_secp256k1 ∧
    validProjective infP ∧
    projectivize infP = some .infinity ∧
    projectivize (scaleHomogeneous lam infP) = projectivize infP := by
  intro lam infP
  have hLam : lam ≠ 0 := by decide
  have hGvalid : validProjective G_secp256k1 :=
    onCurveProj_implies_validProjective 0 7 G_secp256k1 secp256k1_generator_witness.1
  have hInfValid : validProjective infP := Or.inr ⟨rfl, rfl, by decide⟩
  have hG := projective_scale_equality G_secp256k1 lam hLam hGvalid
  have hInf := projective_scale_equality infP lam hLam hInfValid
  have hInfEq : projectivize infP = some .infinity := by
    unfold projectivize infP infPt
    simp [show (1 : ZMod secp256k1_p) ≠ 0 by decide]
  exact ⟨hLam, hGvalid, hG.1, hG.2, hInfValid, hInfEq, hInf.2⟩

/-- Premise-drop negative control 1 for `WASM-SIGN-032`:
    dropping `lambda ≠ 0` collapses `G_secp256k1` to degenerate `(0, 0, 0)` with `projectivize = none`. -/
theorem projective_scale_drop_lambda_ne_zero :
    validProjective G_secp256k1 ∧
    projectivize G_secp256k1 ≠ none ∧
    projectivize (scaleHomogeneous (0 : ZMod secp256k1_p) G_secp256k1) = none ∧
    projectivize (scaleHomogeneous (0 : ZMod secp256k1_p) G_secp256k1) ≠ projectivize G_secp256k1 := by
  have hGvalid : validProjective G_secp256k1 :=
    onCurveProj_implies_validProjective 0 7 G_secp256k1 secp256k1_generator_witness.1
  have hGne : projectivize G_secp256k1 ≠ none :=
    (projective_scale_equality G_secp256k1 (1 : ZMod secp256k1_p) (by decide) hGvalid).1
  have hZero : scaleHomogeneous (0 : ZMod secp256k1_p) G_secp256k1 = ⟨0, 0, 0⟩ := by
    unfold scaleHomogeneous scalePt
    congr 1 <;> grind
  have hNone : projectivize (scaleHomogeneous (0 : ZMod secp256k1_p) G_secp256k1) = none := by
    rw [hZero]
    unfold projectivize
    simp
  exact ⟨hGvalid, hGne, hNone, by rw [hNone]; exact hGne.symm⟩

/-- Premise-drop negative control 2 for `WASM-SIGN-032`:
    dropping `validProjective P` (degenerate origin `(0, 0, 0)`) violates `projectivize P ≠ none`. -/
theorem projective_scale_drop_valid_point :
    let P : HomogeneousPoint (ZMod secp256k1_p) := ⟨0, 0, 0⟩
    let lam : ZMod secp256k1_p := (7 : ZMod secp256k1_p)
    lam ≠ 0 ∧ ¬ validProjective P ∧ projectivize P = none := by
  intro P lam
  refine ⟨by decide, ?_, ?_⟩
  · rintro (h | ⟨_, _, h⟩) <;> exact h rfl
  · unfold projectivize P; simp

/-! ==========================================================================
    Section 3: `WASM-SIGN-033` — Multiplicative Inversion Blinding Equality
    ========================================================================== -/

/-- **`WASM-SIGN-033` (`inverse_blind_equality`):**
    Over prime-order `ZMod n`, for nonzero blind `b ≠ 0` and nonzero nonce `k ≠ 0`,
    proves `b * k ≠ 0 ∧ b * (b * k)⁻¹ = k⁻¹`. -/
theorem inverse_blind_equality {n : Nat} [Lean.Grind.Field (ZMod n)]
    (b k : ZMod n) (hb : b ≠ 0) (hk : k ≠ 0) :
    b * k ≠ 0 ∧ b * (b * k)⁻¹ = k⁻¹ := by
  have hbk : b * k ≠ 0 := field_mul_ne_zero hb hk
  refine ⟨hbk, ?_⟩
  have h1 : (b * k) * (b * k)⁻¹ = 1 := Lean.Grind.Field.mul_inv_cancel hbk
  have h2 : k * k⁻¹ = 1 := Lean.Grind.Field.mul_inv_cancel hk
  have h3 : k * (b * (b * k)⁻¹) = 1 := by grind
  have h4 : k⁻¹ * (k * (b * (b * k)⁻¹)) = k⁻¹ * 1 := by rw [h3]
  grind

/-- Concrete witnesses for `WASM-SIGN-033` on BOTH `ZMod 67` AND real 256-bit `ZMod secp256k1_n`. -/
theorem inverse_blind_equality_witness_n67_and_secp256k1 :
    (let b : ZMod 67 := 19
     let k : ZMod 67 := 10
     b ≠ 0 ∧ k ≠ 0 ∧ b * k ≠ 0 ∧ b * (b * k)⁻¹ = k⁻¹) ∧
    (let b : ZMod secp256k1_n := (0x9876543210FEDCBA : ZMod secp256k1_n)
     let k : ZMod secp256k1_n := (0x3C3CFEDCBA987654 : ZMod secp256k1_n)
     b ≠ 0 ∧ k ≠ 0 ∧ b * k ≠ 0 ∧ b * (b * k)⁻¹ = k⁻¹) := by
  constructor
  · have hb : (19 : ZMod 67) ≠ 0 := by decide
    have hk : (10 : ZMod 67) ≠ 0 := by decide
    have h := inverse_blind_equality (19 : ZMod 67) (10 : ZMod 67) hb hk
    exact ⟨hb, hk, h.1, h.2⟩
  · have hb : (0x9876543210FEDCBA : ZMod secp256k1_n) ≠ 0 := by decide
    have hk : (0x3C3CFEDCBA987654 : ZMod secp256k1_n) ≠ 0 := by decide
    have h := inverse_blind_equality
      (0x9876543210FEDCBA : ZMod secp256k1_n) (0x3C3CFEDCBA987654 : ZMod secp256k1_n) hb hk
    exact ⟨hb, hk, h.1, h.2⟩

/-- Premise-drop negative control 1 for `WASM-SIGN-033`: dropping `b ≠ 0` breaks both clauses. -/
theorem inverse_blind_drop_b_ne_zero :
    ∃ (b k : ZMod 67),
      b = 0 ∧ k ≠ 0 ∧ b * k = 0 ∧ b * (b * k)⁻¹ ≠ k⁻¹ := by
  refine ⟨0, 10, rfl, by decide, ?_, ?_⟩
  · decide
  · decide

/-- Premise-drop negative control 2 for `WASM-SIGN-033`: dropping `k ≠ 0` breaks `b * k ≠ 0`. -/
theorem inverse_blind_drop_k_ne_zero :
    ∃ (b k : ZMod 67),
      b ≠ 0 ∧ k = 0 ∧ b * k = 0 := by
  exact ⟨19, 0, by decide, rfl, by decide⟩

/-! ==========================================================================
    Section 4: `WASM-SIGN-050` — Masked ECDSA Signature Scalar Equation
    ========================================================================== -/

/-- **`WASM-SIGN-050` (`masked_ecdsa_equation`):**
    Over prime-order `ZMod n`, for nonzero inversion blind `b ≠ 0`, nonzero nonce `k ≠ 0`,
    and additive private-key sharing `d0 + d1 = d` (explicitly admitting `d0 = 0` or `d1 = 0`),
    proves:
    `b * k ≠ 0 ∧ b * ((b * k)⁻¹ * (z + r * d0) + ((b * k)⁻¹ * r) * d1) = k⁻¹ * (z + r * d)`. -/
theorem masked_ecdsa_equation {n : Nat} [Lean.Grind.Field (ZMod n)]
    (b k z r d d0 d1 : ZMod n)
    (hb : b ≠ 0) (hk : k ≠ 0) (hShare : d0 + d1 = d) :
    b * k ≠ 0 ∧
    b * ((b * k)⁻¹ * (z + r * d0) + ((b * k)⁻¹ * r) * d1) = k⁻¹ * (z + r * d) := by
  have hInv := inverse_blind_equality b k hb hk
  refine ⟨hInv.1, ?_⟩
  have hFactor :
      b * ((b * k)⁻¹ * (z + r * d0) + ((b * k)⁻¹ * r) * d1) =
      (b * (b * k)⁻¹) * (z + r * (d0 + d1)) := by
    grind
  rw [hFactor, hInv.2, hShare]

/-- Concrete witnesses for `WASM-SIGN-050` explicitly including `d0 = 0` (zero additive share)
    AND non-zero `d0` on BOTH `ZMod 67` AND real 256-bit `ZMod secp256k1_n`. -/
theorem masked_ecdsa_equation_witness_zero_share :
    (let b : ZMod 67 := 19
     let k : ZMod 67 := 10
     let z : ZMod 67 := 7
     let r : ZMod 67 := 26
     let d : ZMod 67 := 23
     let d0 : ZMod 67 := 0
     let d1 : ZMod 67 := 23
     b ≠ 0 ∧ k ≠ 0 ∧ d0 = 0 ∧ d0 + d1 = d ∧
     b * k ≠ 0 ∧
     b * ((b * k)⁻¹ * (z + r * d0) + ((b * k)⁻¹ * r) * d1) = k⁻¹ * (z + r * d)) ∧
    (let b : ZMod secp256k1_n := (0x9876543210FEDCBA : ZMod secp256k1_n)
     let k : ZMod secp256k1_n := (0x3C3CFEDCBA987654 : ZMod secp256k1_n)
     let z : ZMod secp256k1_n := (0x777788889999AAAA : ZMod secp256k1_n)
     let r : ZMod secp256k1_n := (0x1111222233334444 : ZMod secp256k1_n)
     let d : ZMod secp256k1_n := (0x5A5A123456789ABC : ZMod secp256k1_n)
     let d0 : ZMod secp256k1_n := 0
     let d1 : ZMod secp256k1_n := d
     b ≠ 0 ∧ k ≠ 0 ∧ d0 = 0 ∧ d0 + d1 = d ∧
     b * k ≠ 0 ∧
     b * ((b * k)⁻¹ * (z + r * d0) + ((b * k)⁻¹ * r) * d1) = k⁻¹ * (z + r * d)) := by
  constructor
  · have hb : (19 : ZMod 67) ≠ 0 := by decide
    have hk : (10 : ZMod 67) ≠ 0 := by decide
    have hsh : (0 : ZMod 67) + 23 = 23 := by decide
    have hm := masked_ecdsa_equation (19 : ZMod 67) 10 7 26 23 0 23 hb hk hsh
    exact ⟨hb, hk, rfl, hsh, hm.1, hm.2⟩
  · have hb : (0x9876543210FEDCBA : ZMod secp256k1_n) ≠ 0 := by decide
    have hk : (0x3C3CFEDCBA987654 : ZMod secp256k1_n) ≠ 0 := by decide
    have hsh : (0 : ZMod secp256k1_n) + (0x5A5A123456789ABC : ZMod secp256k1_n) =
        (0x5A5A123456789ABC : ZMod secp256k1_n) := by grind
    have hm := masked_ecdsa_equation
      (0x9876543210FEDCBA : ZMod secp256k1_n) (0x3C3CFEDCBA987654 : ZMod secp256k1_n)
      (0x777788889999AAAA : ZMod secp256k1_n) (0x1111222233334444 : ZMod secp256k1_n)
      (0x5A5A123456789ABC : ZMod secp256k1_n) 0 (0x5A5A123456789ABC : ZMod secp256k1_n)
      hb hk hsh
    exact ⟨hb, hk, rfl, hsh, hm.1, hm.2⟩

/-- Premise-drop negative control 1 for `WASM-SIGN-050`:
    dropping `d0 + d1 = d` falsifies the masked ECDSA equation. -/
theorem masked_ecdsa_drop_share_sum :
    ∃ (b k z r d d0 d1 : ZMod 67),
      b ≠ 0 ∧ k ≠ 0 ∧ d0 + d1 ≠ d ∧
      b * ((b * k)⁻¹ * (z + r * d0) + ((b * k)⁻¹ * r) * d1) ≠ k⁻¹ * (z + r * d) := by
  exact ⟨19, 10, 7, 26, 23, 5, 19, by decide, by decide, by decide, by decide⟩

/-- Premise-drop negative control 2 for `WASM-SIGN-050`:
    dropping `b ≠ 0` (`b = 0`) falsifies both `b * k ≠ 0` and the signature scalar equation. -/
theorem masked_ecdsa_drop_b_ne_zero :
    ∃ (b k z r d d0 d1 : ZMod 67),
      b = 0 ∧ k ≠ 0 ∧ d0 + d1 = d ∧
      b * k = 0 ∧
      b * ((b * k)⁻¹ * (z + r * d0) + ((b * k)⁻¹ * r) * d1) ≠ k⁻¹ * (z + r * d) := by
  exact ⟨0, 10, 7, 26, 23, 5, 18, rfl, by decide, by decide, by decide, by decide⟩

/-- Premise-drop negative control 3 for `WASM-SIGN-050`:
    dropping `k ≠ 0` (`k = 0`) falsifies `b * k ≠ 0` and collapses the masked scalar to `0`. -/
theorem masked_ecdsa_drop_k_ne_zero :
    ∃ (b k z r d d0 d1 : ZMod 67),
      b ≠ 0 ∧ k = 0 ∧ d0 + d1 = d ∧ b * k = 0 ∧
      b * ((b * k)⁻¹ * (z + r * d0) + ((b * k)⁻¹ * r) * d1) = 0 := by
  exact ⟨19, 0, 7, 26, 23, 5, 18, by decide, rfl, by decide, by decide, by decide⟩

/-- Mutant control for `WASM-SIGN-050`:
    omitting the final multiplicative unblinding factor `b` yields an incorrect signature scalar. -/
theorem masked_ecdsa_drop_unblind_mutant :
    ∃ (b k z r d d0 d1 : ZMod 67),
      b ≠ 0 ∧ k ≠ 0 ∧ d0 + d1 = d ∧
      ((b * k)⁻¹ * (z + r * d0) + ((b * k)⁻¹ * r) * d1) ≠ k⁻¹ * (z + r * d) := by
  exact ⟨19, 10, 7, 26, 23, 5, 18, by decide, by decide, by decide, by decide⟩

/-! ==========================================================================
    Section 5: BIP-340 Reduced-Nonce & Affine-Y Parity Invariance
    ========================================================================== -/

/-- Negating a nonzero residue in an odd prime field `ZMod p` strictly flips its parity (`val % 2`). -/
theorem zmod_neg_flips_parity_odd_prime {p : Nat} (hp_ge : 3 ≤ p) (hp_odd : p % 2 = 1)
    (y : ZMod p) (hy_nz : y.val ≠ 0) :
    letI : Lean.Grind.CommRing (ZMod p) := ZMod.mkCommRing p (by omega)
    (-y).val % 2 ≠ y.val % 2 := by
  letI : Lean.Grind.CommRing (ZMod p) := ZMod.mkCommRing p (by omega)
  have hlt : y.val < p := y.isLt
  have hnegVal : (-y).val = p - y.val := by
    change (p - y.val % p) % p = p - y.val
    rw [Nat.mod_eq_of_lt hlt]
    exact Nat.mod_eq_of_lt (by omega)
  rw [hnegVal]
  omega

/-- **BIP-340 Reduced-Nonce & Parity Invariance (`bip340_reduced_nonce_parity_invariance`):**
    1. Widened scalar multiplication `[(k + r * n)]G = [k]G` preserves both x-coordinate and
       canonical affine Y parity.
    2. For `k ≤ n`, `[(n - k)]G = -([k]G)` preserves the x-coordinate while strictly flipping
       canonical affine Y parity (when `yCoord ([k]G) ≠ 0` over an odd prime field `ZMod p`),
       ensuring that choosing `k` (if Y even) or `n - k` (if Y odd) always yields an even-Y point. -/
theorem bip340_reduced_nonce_parity_invariance
    {G : Type u} [Lean.Grind.AddCommGroup G]
    {p : Nat} (hp_ge : 3 ≤ p) (hp_odd : p % 2 = 1)
    (xCoord yCoord : G → ZMod p)
    (hx_neg : ∀ P : G, xCoord (-P) = xCoord P)
    (hy_neg : ∀ P : G,
      letI : Lean.Grind.CommRing (ZMod p) := ZMod.mkCommRing p (by omega)
      yCoord (-P) = -(yCoord P))
    (basePt : G) (n k r : Nat)
    (hAnn : n • basePt = 0) (hk_le : k ≤ n)
    (hy_nz : (yCoord (k • basePt)).val ≠ 0) :
    (k + r * n) • basePt = k • basePt ∧
    (yCoord ((k + r * n) • basePt)).val % 2 = (yCoord (k • basePt)).val % 2 ∧
    (n - k) • basePt = -(k • basePt) ∧
    xCoord ((n - k) • basePt) = xCoord (k • basePt) ∧
    (yCoord ((n - k) • basePt)).val % 2 ≠ (yCoord (k • basePt)).val % 2 := by
  letI : Lean.Grind.CommRing (ZMod p) := ZMod.mkCommRing p (by omega)
  have hWide : (k + r * n) • basePt = k • basePt :=
    scalar_blind_equality basePt n k r hAnn
  have hSub : (n - k) • basePt = -(k • basePt) :=
    natSmul_neg_sub basePt n k hAnn hk_le
  have hX : xCoord ((n - k) • basePt) = xCoord (k • basePt) := by
    rw [hSub, hx_neg]
  have hYflip : (yCoord ((n - k) • basePt)).val % 2 ≠ (yCoord (k • basePt)).val % 2 := by
    rw [hSub, hy_neg]
    exact zmod_neg_flips_parity_odd_prime hp_ge hp_odd (yCoord (k • basePt)) hy_nz
  exact ⟨hWide, by rw [hWide], hSub, hX, hYflip⟩

/-- Concrete witness for `bip340_reduced_nonce_parity_invariance` on `CurvePtF79`
    (`E(F_79)`, `n = 67`, `p = 79`): `k = 10` gives `R = (26, 19, 1)` (odd `Y = 19`),
    and `67 - 10 = 57` gives `[57]G = (26, 60, 1)` (same `x = 26`, even `Y = 60`). -/
theorem bip340_reduced_nonce_parity_witness_f79 :
    let yCoord : CurvePtF79 → ZMod 79 := fun P => P.pt.Y
    (10 + 42 * 67 : Nat) • G_curve_f79 = (10 : Nat) • G_curve_f79 ∧
    (yCoord ((10 : Nat) • G_curve_f79)).val % 2 = 1 ∧
    CurvePtF79.xCoord ((67 - 10 : Nat) • G_curve_f79) = CurvePtF79.xCoord ((10 : Nat) • G_curve_f79) ∧
    (yCoord ((67 - 10 : Nat) • G_curve_f79)).val % 2 = 0 := by
  intro yCoord
  have hAnn : (67 : Nat) • G_curve_f79 = 0 := scalar_blind_equality_witness_f79.2.1
  have hWide : (10 + 42 * 67 : Nat) • G_curve_f79 = (10 : Nat) • G_curve_f79 :=
    scalar_blind_equality G_curve_f79 67 10 42 hAnn
  have h10 : (10 : Nat) • G_curve_f79 = CurvePtF79.ofScalar (10 : ZMod 67) := by
    change natSmul 10 G_curve_f79 = CurvePtF79.ofScalar (10 : ZMod 67)
    rw [curvePtF79_natSmul_G]
    rfl
  have h57 : (67 - 10 : Nat) • G_curve_f79 = CurvePtF79.ofScalar (57 : ZMod 67) := by
    change natSmul 57 G_curve_f79 = CurvePtF79.ofScalar (57 : ZMod 67)
    rw [curvePtF79_natSmul_G]
    rfl
  refine ⟨hWide, ?_, ?_, ?_⟩
  · rw [h10]; decide
  · rw [h57, h10]; decide
  · rw [h57]; decide

/-! ==========================================================================
    Section 6: MARS 1.0 Existential Witness & Premise-Drop Controls (`secp256k1`)
    ========================================================================== -/

/-- Monomorphic `secp256k1` order-group instantiation of `scalar_blind_equality` (`WASM-SIGN-031`). -/
theorem mars_scalar_blind_secp256k1
    (G : ZMod secp256k1_n) (n k r : Nat) (hAnn : natSmul n G = 0) :
    natSmul (k + r * n) G = natSmul k G :=
  scalar_blind_equality G n k r hAnn

/-- Existential non-vacuity witness for `WASM-SIGN-031` on `ZMod secp256k1_n`. -/
theorem mars_scalar_blind_witness :
    ∃ (G : ZMod secp256k1_n) (n _k _r : Nat), natSmul n G = 0 :=
  ⟨(1 : ZMod secp256k1_n), secp256k1_n, 0x123456789ABCDEF, 2 ^ 127 + 12345,
    scalar_blind_equality_witness_secp256k1_n.2.1⟩

/-- Existential premise-drop control (`annihilates`) for `WASM-SIGN-031` on `ZMod secp256k1_n`. -/
theorem mars_scalar_blind_drop_annihilates :
    ∃ (G : ZMod secp256k1_n) (n k r : Nat),
      (¬ (natSmul n G = 0)) ∧ (¬ (natSmul (k + r * n) G = natSmul k G)) := by
  refine ⟨(1 : ZMod secp256k1_n), 5, 10, 1, ?_, ?_⟩
  · have h5 : natSmul 5 (1 : ZMod secp256k1_n) = ZMod.ofNat' secp256k1_n (by have := secp256k1_n_prime.1; omega) 5 :=
      zmod_natSmul_eq_ofNat secp256k1_n_prime.1 5
    rw [h5]; decide
  · have h15 : natSmul (10 + 1 * 5) (1 : ZMod secp256k1_n) =
        ZMod.ofNat' secp256k1_n (by have := secp256k1_n_prime.1; omega) 15 :=
      zmod_natSmul_eq_ofNat secp256k1_n_prime.1 15
    have h10 : natSmul 10 (1 : ZMod secp256k1_n) =
        ZMod.ofNat' secp256k1_n (by have := secp256k1_n_prime.1; omega) 10 :=
      zmod_natSmul_eq_ofNat secp256k1_n_prime.1 10
    rw [h15, h10]; decide

/-- Universal field instantiation of `projective_scale_equality` (`WASM-SIGN-032`). -/
theorem mars_projective_scale_all_fields
    (F : Type) (instF : Lean.Grind.Field F)
    (P : HomogeneousPoint F) (lambda : F)
    (hLam : letI := instF; lambda ≠ 0) (hValid : letI := instF; validProjective P) :
    letI := instF
    projectivize P ≠ none ∧ projectivize (scaleHomogeneous lambda P) = projectivize P := by
  letI := instF
  exact projective_scale_equality P lambda hLam hValid

/-- Existential non-vacuity witness for `WASM-SIGN-032` instantiated on real `secp256k1`. -/
theorem mars_projective_scale_witness :
    ∃ (F : Type) (instF : Lean.Grind.Field F) (P : HomogeneousPoint F) (lambda : F),
      (letI := instF; lambda ≠ 0) ∧ (letI := instF; validProjective P) :=
  ⟨ZMod secp256k1_p, inferInstance, G_secp256k1, (0x123456789ABCDEF : ZMod secp256k1_p),
    projective_scale_equality_witness_secp256k1.1,
    projective_scale_equality_witness_secp256k1.2.1⟩

/-- Existential premise-drop control (`nonzero_scale`) for `WASM-SIGN-032` on real `secp256k1`. -/
theorem mars_projective_scale_drop_nonzero_scale :
    ∃ (F : Type) (instF : Lean.Grind.Field F) (P : HomogeneousPoint F) (lambda : F),
      (letI := instF; validProjective P) ∧ (¬ (letI := instF; lambda ≠ 0)) ∧
      (¬ (letI := instF; projectivize P ≠ none ∧ projectivize (scaleHomogeneous lambda P) = projectivize P)) :=
  ⟨ZMod secp256k1_p, inferInstance, G_secp256k1, (0 : ZMod secp256k1_p),
    projective_scale_drop_lambda_ne_zero.1,
    fun h => h rfl,
    fun h => projective_scale_drop_lambda_ne_zero.2.2.2 h.2⟩

/-- Existential premise-drop control (`valid_point`) for `WASM-SIGN-032` on real `secp256k1`. -/
theorem mars_projective_scale_drop_valid_point :
    ∃ (F : Type) (instF : Lean.Grind.Field F) (P : HomogeneousPoint F) (lambda : F),
      (letI := instF; lambda ≠ 0) ∧ (¬ (letI := instF; validProjective P)) ∧
      (¬ (letI := instF; projectivize P ≠ none ∧ projectivize (scaleHomogeneous lambda P) = projectivize P)) :=
  ⟨ZMod secp256k1_p, inferInstance, ⟨0, 0, 0⟩, (7 : ZMod secp256k1_p),
    projective_scale_drop_valid_point.1,
    projective_scale_drop_valid_point.2.1,
    fun h => h.1 projective_scale_drop_valid_point.2.2⟩

/-- Universal prime-order `ZMod n` instantiation of `inverse_blind_equality` (`WASM-SIGN-033`). -/
theorem mars_inverse_blind_all_zmod
    (n : Nat) (instF : Lean.Grind.Field (ZMod n)) (b k : ZMod n)
    (hb : letI := instF; b ≠ 0) (hk : letI := instF; k ≠ 0) :
    letI := instF
    b * k ≠ 0 ∧ b * (b * k)⁻¹ = k⁻¹ := by
  letI := instF
  exact inverse_blind_equality b k hb hk

/-- Existential non-vacuity witness for `WASM-SIGN-033` on real `ZMod secp256k1_n`. -/
theorem mars_inverse_blind_witness :
    ∃ (n : Nat) (instF : Lean.Grind.Field (ZMod n)) (b k : ZMod n),
      (letI := instF; b ≠ 0) ∧ (letI := instF; k ≠ 0) :=
  ⟨secp256k1_n, instFieldSecp256k1N,
    (0x9876543210FEDCBA : ZMod secp256k1_n), (0x3C3CFEDCBA987654 : ZMod secp256k1_n),
    inverse_blind_equality_witness_n67_and_secp256k1.2.1,
    inverse_blind_equality_witness_n67_and_secp256k1.2.2.1⟩

/-- Existential premise-drop control (`blind_nonzero`) for `WASM-SIGN-033` on real `ZMod secp256k1_n`. -/
theorem mars_inverse_blind_drop_blind_nonzero :
    ∃ (n : Nat) (instF : Lean.Grind.Field (ZMod n)) (b k : ZMod n),
      (letI := instF; k ≠ 0) ∧ (¬ (letI := instF; b ≠ 0)) ∧
      (¬ (letI := instF; b * k ≠ 0 ∧ b * (b * k)⁻¹ = k⁻¹)) :=
  ⟨secp256k1_n, instFieldSecp256k1N,
    (0 : ZMod secp256k1_n), (10 : ZMod secp256k1_n),
    by decide, fun h => h rfl, fun h => h.1 (by grind)⟩

/-- Existential premise-drop control (`nonce_nonzero`) for `WASM-SIGN-033` on real `ZMod secp256k1_n`. -/
theorem mars_inverse_blind_drop_nonce_nonzero :
    ∃ (n : Nat) (instF : Lean.Grind.Field (ZMod n)) (b k : ZMod n),
      (letI := instF; b ≠ 0) ∧ (¬ (letI := instF; k ≠ 0)) ∧
      (¬ (letI := instF; b * k ≠ 0 ∧ b * (b * k)⁻¹ = k⁻¹)) :=
  ⟨secp256k1_n, instFieldSecp256k1N,
    (19 : ZMod secp256k1_n), (0 : ZMod secp256k1_n),
    by decide, fun h => h rfl, fun h => h.1 (by grind)⟩

/-- Universal prime-order `ZMod n` instantiation of `masked_ecdsa_equation` (`WASM-SIGN-050`). -/
theorem mars_masked_ecdsa_all_zmod
    (n : Nat) (instF : Lean.Grind.Field (ZMod n))
    (b k z r d d0 d1 : ZMod n)
    (hb : letI := instF; b ≠ 0) (hk : letI := instF; k ≠ 0) (hShare : letI := instF; d0 + d1 = d) :
    letI := instF
    b * k ≠ 0 ∧
    b * ((b * k)⁻¹ * (z + r * d0) + ((b * k)⁻¹ * r) * d1) = k⁻¹ * (z + r * d) := by
  letI := instF
  exact masked_ecdsa_equation b k z r d d0 d1 hb hk hShare

/-- Existential non-vacuity witness for `WASM-SIGN-050` on real `ZMod secp256k1_n` (with `d0 = 0`). -/
theorem mars_masked_ecdsa_witness :
    ∃ (n : Nat) (instF : Lean.Grind.Field (ZMod n)) (b k _z _r d d0 d1 : ZMod n),
      (letI := instF; b ≠ 0) ∧ (letI := instF; k ≠ 0) ∧ (letI := instF; d0 + d1 = d) :=
  ⟨secp256k1_n, instFieldSecp256k1N,
    (0x9876543210FEDCBA : ZMod secp256k1_n), (0x3C3CFEDCBA987654 : ZMod secp256k1_n),
    (0x777788889999AAAA : ZMod secp256k1_n), (0x1111222233334444 : ZMod secp256k1_n),
    (0x5A5A123456789ABC : ZMod secp256k1_n), (0 : ZMod secp256k1_n),
    (0x5A5A123456789ABC : ZMod secp256k1_n),
    masked_ecdsa_equation_witness_zero_share.2.1,
    masked_ecdsa_equation_witness_zero_share.2.2.1,
    masked_ecdsa_equation_witness_zero_share.2.2.2.2.1⟩

/-- Existential premise-drop control (`blind_nonzero`) for `WASM-SIGN-050` on real `ZMod secp256k1_n`. -/
theorem mars_masked_ecdsa_drop_blind_nonzero :
    ∃ (n : Nat) (instF : Lean.Grind.Field (ZMod n)) (b k z r d d0 d1 : ZMod n),
      (letI := instF; k ≠ 0) ∧ (letI := instF; d0 + d1 = d) ∧ (¬ (letI := instF; b ≠ 0)) ∧
      (¬ (letI := instF; b * k ≠ 0 ∧ b * ((b * k)⁻¹ * (z + r * d0) + ((b * k)⁻¹ * r) * d1) = k⁻¹ * (z + r * d))) :=
  ⟨secp256k1_n, instFieldSecp256k1N, 0, 10, 7, 26, 23, 0, 23,
    by decide, by grind, fun h => h rfl, fun h => h.1 (by grind)⟩

/-- Existential premise-drop control (`nonce_nonzero`) for `WASM-SIGN-050` on real `ZMod secp256k1_n`. -/
theorem mars_masked_ecdsa_drop_nonce_nonzero :
    ∃ (n : Nat) (instF : Lean.Grind.Field (ZMod n)) (b k z r d d0 d1 : ZMod n),
      (letI := instF; b ≠ 0) ∧ (letI := instF; d0 + d1 = d) ∧ (¬ (letI := instF; k ≠ 0)) ∧
      (¬ (letI := instF; b * k ≠ 0 ∧ b * ((b * k)⁻¹ * (z + r * d0) + ((b * k)⁻¹ * r) * d1) = k⁻¹ * (z + r * d))) :=
  ⟨secp256k1_n, instFieldSecp256k1N, 19, 0, 7, 26, 23, 0, 23,
    by decide, by grind, fun h => h rfl, fun h => h.1 (by grind)⟩

/-- Existential premise-drop control (`share_sum`) for `WASM-SIGN-050` on real `ZMod secp256k1_n`. -/
theorem mars_masked_ecdsa_drop_share_sum :
    ∃ (n : Nat) (instF : Lean.Grind.Field (ZMod n)) (b k z r d d0 d1 : ZMod n),
      (letI := instF; b ≠ 0) ∧ (letI := instF; k ≠ 0) ∧ (¬ (letI := instF; d0 + d1 = d)) ∧
      (¬ (letI := instF; b * k ≠ 0 ∧ b * ((b * k)⁻¹ * (z + r * d0) + ((b * k)⁻¹ * r) * d1) = k⁻¹ * (z + r * d))) := by
  refine ⟨secp256k1_n, instFieldSecp256k1N, 1, 1, 0, 1, 1, 0, 2, by decide, by decide, by decide, ?_⟩
  intro h
  have h1inv : (1 : ZMod secp256k1_n)⁻¹ = 1 := by
    have hmul := Lean.Grind.Field.mul_inv_cancel (show (1 : ZMod secp256k1_n) ≠ 0 by decide)
    grind
  have h2eq1 : (2 : ZMod secp256k1_n) = 1 := by
    have heq := h.2
    have h1mul : (1 : ZMod secp256k1_n) * 1 = 1 := by grind
    rw [h1mul, h1inv] at heq
    grind
  exact (show (2 : ZMod secp256k1_n) ≠ 1 by decide) h2eq1

end WasmSigningAlgebra
