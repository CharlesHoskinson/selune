import ecdsa_algebra_proofs
import wasm_signing_algebra_proofs
import silverfire_field_bv_proofs

/-!
  Statement-Binding Regression Pins for Selûne Silverfire ECDSA, Wasm Signing Blinding
  & Field Proofs (`B7`, `selune-wasm-signing`).

  Imports ONLY `ecdsa_algebra_proofs`, `wasm_signing_algebra_proofs`, and
  `silverfire_field_bv_proofs` (ZERO `Quint`, ZERO `Veil`). Every audited theorem across
  `EcdsaAlgebra` (73 theorems), `SilverfireFieldBV` (44 theorems), and
  `WasmSigningAlgebra` (28 theorems) — 145 theorems in total — is pinned here via an
  explicit `example : <exact_expected_type> := <theorem_name>` declaration.

  Purpose: `ProofAudit.lean` and `EcdsaProofAudit.lean` verify theorem existence and
  axiom cleanliness (`[propext, Classical.choice, Quot.sound]`, zero `sorryAx`), while
  this module closes the statement-drift / `True := trivial` attack vector: replacing
  ANY audited theorem statement or proof target with `True := trivial` or a weakened
  proposition causes an immediate Lean 4 kernel type mismatch error during `lake build`.
-/

namespace SilverfireFieldBVStatements

universe u v w

/-! ==========================================================================
    Part 1: `EcdsaAlgebra` Statement Pins (73 Audited Theorems)
    ========================================================================== -/

section EcdsaAlgebraPins

open EcdsaAlgebra

-- 1. ecdsa_sign_verify_correct (L1 minimal hypotheses)
example
    {F : Type u} {G : Type v}
    [Lean.Grind.Field F] [Lean.Grind.AddCommGroup G] [ScalarModule F G]
    (basePt Q R : G) (d k z r s : F)
    (hk : k ≠ 0) (hs : s ≠ 0)
    (hQ : Q = d • basePt) (hR : R = k • basePt)
    (hs_eq : s = k⁻¹ * (z + r * d)) :
    (z * s⁻¹) • basePt + (r * s⁻¹) • Q = R :=
  ecdsa_sign_verify_correct basePt Q R d k z r s hk hs hQ hR hs_eq

-- 2. ecdsa_key_binding_r_ne_zero
example
    {F : Type u} {G : Type v}
    [Lean.Grind.Field F] [Lean.Grind.AddCommGroup G] [ScalarModule F G]
    (basePt Q1 Q2 : G) (z r s : F)
    (hr : r ≠ 0) (hs : s ≠ 0)
    (hEq : verifyPoint basePt Q1 z r s = verifyPoint basePt Q2 z r s) :
    Q1 = Q2 :=
  ecdsa_key_binding_r_ne_zero basePt Q1 Q2 z r s hr hs hEq

-- 3. ecdsa_sign_verify_witness_n67
example :
    ∃ (basePt Q R : ZMod 67) (d k z r s : ZMod 67),
      d ≠ 0 ∧ k ≠ 0 ∧ r ≠ 0 ∧ s ≠ 0 ∧
      Q = d • basePt ∧ R = k • basePt ∧
      s = k⁻¹ * (z + r * d) ∧
      (z * s⁻¹) • basePt + (r * s⁻¹) • Q = R :=
  ecdsa_sign_verify_witness_n67

-- 4. ecdsa_sign_verify_drop_s_ne_zero
example :
    ∃ (basePt Q R : ZMod 67) (d k z r s : ZMod 67),
      d ≠ 0 ∧ k ≠ 0 ∧ r ≠ 0 ∧ s = 0 ∧
      Q = d • basePt ∧ R = k • basePt ∧
      s = k⁻¹ * (z + r * d) ∧
      (z * s⁻¹) • basePt + (r * s⁻¹) • Q ≠ R :=
  ecdsa_sign_verify_drop_s_ne_zero

-- 5. ecdsa_sign_verify_drop_hQ
example :
    ∃ (basePt Q R : ZMod 67) (d k z r s : ZMod 67),
      k ≠ 0 ∧ s ≠ 0 ∧ Q ≠ d • basePt ∧ R = k • basePt ∧
      s = k⁻¹ * (z + r * d) ∧
      (z * s⁻¹) • basePt + (r * s⁻¹) • Q ≠ R :=
  ecdsa_sign_verify_drop_hQ

-- 6. ecdsa_sign_verify_drop_hs_eq
example :
    ∃ (basePt Q R : ZMod 67) (d k z r s : ZMod 67),
      k ≠ 0 ∧ s ≠ 0 ∧ Q = d • basePt ∧ R = k • basePt ∧
      s ≠ k⁻¹ * (z + r * d) ∧
      (z * s⁻¹) • basePt + (r * s⁻¹) • Q ≠ R :=
  ecdsa_sign_verify_drop_hs_eq

-- 7. ecdsa_sign_verify_drop_r_key_independence
example :
    ∃ (basePt Q1 Q2 R : ZMod 67) (k z s : ZMod 67),
      k ≠ 0 ∧ s ≠ 0 ∧ Q1 ≠ Q2 ∧ R = k • basePt ∧
      verifyPoint basePt Q1 z (0 : ZMod 67) s = R ∧
      verifyPoint basePt Q2 z (0 : ZMod 67) s = R :=
  ecdsa_sign_verify_drop_r_key_independence

-- 8. ecdsa_sign_verify_drop_k_ne_zero
example
    {F : Type u} {G : Type v} {X : Type w}
    [Lean.Grind.Field F] [Lean.Grind.AddCommGroup G] [ScalarModule F G]
    (xCoord : G → X) (redX : X → F)
    (basePt Q : G) (d z r : F) :
    let R : G := (0 : F) • basePt
    let s : F := (0 : F)⁻¹ * (z + r * d)
    R = 0 ∧ s = 0 ∧ ¬ ecdsaVerifyEq xCoord redX basePt Q z r s :=
  ecdsa_sign_verify_drop_k_ne_zero xCoord redX basePt Q d z r

-- 9. nonce_reuse_extracts_key
example
    {F : Type u} [Lean.Grind.Field F]
    (d k z1 z2 r s1 s2 : F)
    (hk : k ≠ 0) (hr : r ≠ 0) (hs_ne : s1 ≠ s2)
    (hs1 : s1 = k⁻¹ * (z1 + r * d))
    (hs2 : s2 = k⁻¹ * (z2 + r * d)) :
    z1 ≠ z2 ∧
    k = (z1 - z2) * (s1 - s2)⁻¹ ∧
    d = (s1 * ((z1 - z2) * (s1 - s2)⁻¹) - z1) * r⁻¹ ∧
    d = (s2 * z1 - s1 * z2) * (r * (s1 - s2))⁻¹ :=
  nonce_reuse_extracts_key d k z1 z2 r s1 s2 hk hr hs_ne hs1 hs2

-- 10. nonce_reuse_extracts_key_witness_n67
example :
    ∃ (d k z1 z2 r s1 s2 : ZMod 67),
      k ≠ 0 ∧ r ≠ 0 ∧ s1 ≠ s2 ∧
      s1 = k⁻¹ * (z1 + r * d) ∧ s2 = k⁻¹ * (z2 + r * d) ∧
      k = (z1 - z2) * (s1 - s2)⁻¹ ∧
      d = (s1 * k - z1) * r⁻¹ ∧
      d = (s2 * z1 - s1 * z2) * (r * (s1 - s2))⁻¹ :=
  nonce_reuse_extracts_key_witness_n67

-- 11. nonce_reuse_drop_r_ne_zero
example :
    ∃ (d1 d2 k z1 z2 s1 s2 : ZMod 67),
      d1 ≠ d2 ∧ k ≠ 0 ∧ s1 ≠ s2 ∧
      s1 = k⁻¹ * (z1 + 0 * d1) ∧ s2 = k⁻¹ * (z2 + 0 * d1) ∧
      s1 = k⁻¹ * (z1 + 0 * d2) ∧ s2 = k⁻¹ * (z2 + 0 * d2) :=
  nonce_reuse_drop_r_ne_zero

-- 12. ecdsa_malleability_equiv
example
    {F : Type u} {G : Type v} {X : Type w}
    [Lean.Grind.Field F] [Lean.Grind.AddCommGroup G] [ScalarModule F G]
    (xCoord : G → X) (hx_neg : ∀ P : G, xCoord (-P) = xCoord P)
    (redX : X → F) (basePt Q : G) (z r s : F) (hs : s ≠ 0) :
    ecdsaVerifyEq xCoord redX basePt Q z r s ↔
    ecdsaVerifyEq xCoord redX basePt Q z r (-s) :=
  ecdsa_malleability_equiv xCoord hx_neg redX basePt Q z r s hs

-- 13. strict_low_s_exclusive
example (n s : Nat)
    (hn_ge : 3 ≤ n) (hn_odd : n % 2 = 1) (hs_lo : 1 ≤ s) (hs_hi : s < n) :
    (StrictLowS n s ∧ ¬ StrictLowS n (n - s)) ∨
    (¬ StrictLowS n s ∧ StrictLowS n (n - s)) :=
  strict_low_s_exclusive n s hn_ge hn_odd hs_lo hs_hi

-- 14. strict_low_s_iff_not_neg
example (n s : Nat)
    (hn_ge : 3 ≤ n) (hn_odd : n % 2 = 1) (hs_lo : 1 ≤ s) (hs_hi : s < n) :
    StrictLowS n s ↔ ¬ StrictLowS n (n - s) :=
  strict_low_s_iff_not_neg n s hn_ge hn_odd hs_lo hs_hi

-- 15. normalizeLowS_satisfies_strict_low_s
example (n s : Nat)
    (hn_ge : 3 ≤ n) (hn_odd : n % 2 = 1) (hs_lo : 1 ≤ s) (hs_hi : s < n) :
    StrictLowS n (normalizeLowS n s) :=
  normalizeLowS_satisfies_strict_low_s n s hn_ge hn_odd hs_lo hs_hi

-- 16. strict_low_s_witness_n67
example :
    ¬ StrictLowS 67 47 ∧ StrictLowS 67 (67 - 47) ∧ normalizeLowS 67 47 = 20 :=
  strict_low_s_witness_n67

-- 17. ecdsa_sign_then_verify_curve_group
example
    {F : Type u} {G : Type v} {X : Type w}
    [Lean.Grind.Field F] [Lean.Grind.AddCommGroup G] [ScalarModule F G]
    (xCoord : G → X) (hx_neg : ∀ P : G, xCoord (-P) = xCoord P)
    (redX : X → F) (basePt Q R : G) (d k z r s : F)
    (hk : k ≠ 0) (hr : r ≠ 0) (hs : s ≠ 0)
    (hQ : Q = d • basePt) (hR : R = k • basePt)
    (hR_nz : R ≠ 0) (hr_eq : r = redX (xCoord R))
    (hs_eq : s = k⁻¹ * (z + r * d)) :
    ecdsaVerifyEq xCoord redX basePt Q z r s ∧
    ecdsaVerifyEq xCoord redX basePt Q z r (-s) :=
  ecdsa_sign_then_verify_curve_group xCoord hx_neg redX basePt Q R d k z r s
    hk hr hs hQ hR hR_nz hr_eq hs_eq

-- 18. ecdsa_malleability_drop_hx_neg
example :
    ∃ (basePt Q : ZMod 67) (z r s : ZMod 67),
      s ≠ 0 ∧
      ¬ (∀ P : ZMod 67, (id : ZMod 67 → ZMod 67) (-P) = id P) ∧
      ecdsaVerifyEq (id : ZMod 67 → ZMod 67) id basePt Q z r s ∧
      ¬ ecdsaVerifyEq (id : ZMod 67 → ZMod 67) id basePt Q z r (-s) :=
  ecdsa_malleability_drop_hx_neg

-- 19. ecdsa_verify_eq_drop_s_ne_zero
example
    {F : Type u} {G : Type v} {X : Type w}
    [Lean.Grind.Field F] [Lean.Grind.AddCommGroup G] [ScalarModule F G]
    (xCoord : G → X) (redX : X → F) (basePt Q : G) (z r : F) :
    ¬ ecdsaVerifyEq xCoord redX basePt Q z r 0 :=
  ecdsa_verify_eq_drop_s_ne_zero xCoord redX basePt Q z r

-- 20. strict_low_s_drop_odd_n
example :
    3 ≤ 4 ∧ 4 % 2 ≠ 1 ∧ 1 ≤ 2 ∧ 2 < 4 ∧
    ¬ ((StrictLowS 4 2 ∧ ¬ StrictLowS 4 (4 - 2)) ∨
       (¬ StrictLowS 4 2 ∧ StrictLowS 4 (4 - 2))) :=
  strict_low_s_drop_odd_n

-- 21. strict_low_s_drop_s_lo
example :
    3 ≤ 67 ∧ 67 % 2 = 1 ∧ ¬ (1 ≤ 0) ∧ 0 < 67 ∧
    ¬ ((StrictLowS 67 0 ∧ ¬ StrictLowS 67 (67 - 0)) ∨
       (¬ StrictLowS 67 0 ∧ StrictLowS 67 (67 - 0))) :=
  strict_low_s_drop_s_lo

-- 22. strict_low_s_drop_s_hi
example :
    3 ≤ 67 ∧ 67 % 2 = 1 ∧ 1 ≤ 67 ∧ ¬ (67 < 67) ∧
    ¬ ((StrictLowS 67 67 ∧ ¬ StrictLowS 67 (67 - 67)) ∨
       (¬ StrictLowS 67 67 ∧ StrictLowS 67 (67 - 67))) :=
  strict_low_s_drop_s_hi

-- 23. normalizeLowS_eq_div2
example (n s : Nat) (hn_odd : n % 2 = 1) :
    normalizeLowS n s = if s ≤ n / 2 then s else n - s :=
  normalizeLowS_eq_div2 n s hn_odd

-- 24. normalizeLowS_idempotent
example (n s : Nat)
    (hn_ge : 3 ≤ n) (hn_odd : n % 2 = 1) (hs_lo : 1 ≤ s) (hs_hi : s < n) :
    normalizeLowS n (normalizeLowS n s) = normalizeLowS n s :=
  normalizeLowS_idempotent n s hn_ge hn_odd hs_lo hs_hi

-- 25. normalizeLowS_orbit_inv
example (n s : Nat)
    (hn_ge : 3 ≤ n) (hn_odd : n % 2 = 1) (hs_lo : 1 ≤ s) (hs_hi : s < n) :
    normalizeLowS n (n - s) = normalizeLowS n s :=
  normalizeLowS_orbit_inv n s hn_ge hn_odd hs_lo hs_hi

-- 26. normalizeLowS_section_retraction
example (n s : Nat) (hlow : StrictLowS n s) :
    normalizeLowS n s = s :=
  normalizeLowS_section_retraction n s hlow

-- 27. zmod_nat_sub_eq_neg
example (n s : Nat) (hn2 : 2 ≤ n) (hs_hi : s < n) :
    letI : Lean.Grind.CommRing (ZMod n) := ZMod.mkCommRing n hn2
    ZMod.ofNat' n (by omega) (n - s) = -(ZMod.ofNat' n (by omega) s) :=
  zmod_nat_sub_eq_neg n s hn2 hs_hi

-- 28. lowSZMod_algebraic_laws
example (n : Nat) (hn_ge : 3 ≤ n) (hn_odd : n % 2 = 1) (s : ZMod n) (hs_nz : s.val ≠ 0) :
    let hn2 : 2 ≤ n := by omega
    let hn : 0 < n := by omega
    letI : Lean.Grind.CommRing (ZMod n) := ZMod.mkCommRing n hn2
    lowSZMod n hn (lowSZMod n hn s) = lowSZMod n hn s ∧
    lowSZMod n hn (-s) = lowSZMod n hn s ∧
    (lowSZMod n hn s = s ∨ lowSZMod n hn s = -s) ∧
    StrictLowS n (lowSZMod n hn s).val :=
  lowSZMod_algebraic_laws n hn_ge hn_odd s hs_nz

-- 29. ecdsa_verify_lowSZMod_equiv
example
    {n : Nat} {G : Type v} {X : Type w}
    (hn_ge : 3 ≤ n) (hn_odd : n % 2 = 1)
    [instF : Lean.Grind.Field (ZMod n)]
    (hRing : instF.toCommRing = ZMod.mkCommRing n (by omega))
    [Lean.Grind.AddCommGroup G] [ScalarModule (ZMod n) G]
    (xCoord : G → X) (hx_neg : ∀ P : G, xCoord (-P) = xCoord P)
    (redX : X → ZMod n) (basePt Q : G) (z r s : ZMod n) (hs : s ≠ 0) :
    ecdsaVerifyEq xCoord redX basePt Q z r s ↔
    ecdsaVerifyEq xCoord redX basePt Q z r (lowSZMod n (by omega) s) :=
  ecdsa_verify_lowSZMod_equiv hn_ge hn_odd hRing xCoord hx_neg redX basePt Q z r s hs

-- 30. origin_not_onCurveProj
example {F : Type u} [Lean.Grind.CommRing F] (a b : F) :
    ¬ onCurveProj a b ⟨0, 0, 0⟩ :=
  origin_not_onCurveProj a b

-- 31. rcbGenAdd_onCurveProj
example {F : Type u} [Lean.Grind.Field F] (h2 : (2 : F) ≠ 0) {a b : F}
    (hNo2 : NoTwoTorsion a b) {P Q : ProjPt F}
    (hP : onCurveProj a b P) (hQ : onCurveProj a b Q) :
    onCurveProj a b (rcbGenAdd a b P Q) :=
  rcbGenAdd_onCurveProj h2 hNo2 hP hQ

-- 32. rcbGenAdd_z_ne_zero_chord
example {F : Type u} [Lean.Grind.Field F] {a b : F}
    (hNo2 : NoTwoTorsion a b) {P Q : ProjPt F}
    (hP : onCurve a b P) (hQ : onCurve a b Q)
    (hPZ : P.Z ≠ 0) (hQZ : Q.Z ≠ 0)
    (hne : Q.X * Q.Z⁻¹ ≠ P.X * P.Z⁻¹) :
    (rcbGenAdd a b P Q).Z ≠ 0 :=
  rcbGenAdd_z_ne_zero_chord hNo2 hP hQ hPZ hQZ hne

-- 33. rcbGenAdd_z_ne_zero_tangent
example {F : Type u} [Lean.Grind.Field F] (h2 : (2 : F) ≠ 0)
    {a b : F} (hNo2 : NoTwoTorsion a b) {P : ProjPt F}
    (hP : onCurve a b P) (hPZ : P.Z ≠ 0) :
    (rcbGenAdd a b P P).Z ≠ 0 :=
  rcbGenAdd_z_ne_zero_tangent h2 hNo2 hP hPZ

-- 34. rcb_a0_complete_add
example {F : Type u} [Lean.Grind.Field F] (h2 : (2 : F) ≠ 0) (b : F) (hNo2 : NoTwoTorsion 0 b) :
    (∀ P Q : ProjPt F, onCurveProj 0 b P → onCurveProj 0 b Q → onCurveProj 0 b (rcbAlg7Add b P Q)) ∧
    (∀ P : ProjPt F, onCurveProj 0 b P → projEquiv P (rcbAlg7Add b P infPt)) ∧
    (∀ P : ProjPt F, onCurveProj 0 b P → projEquiv P (rcbAlg7Add b infPt P)) ∧
    projEquiv (infPt : ProjPt F) (rcbAlg7Add b infPt infPt) ∧
    (∀ P : ProjPt F, onCurveProj 0 b P → projEquiv infPt (rcbAlg7Add b P (negPt P))) ∧
    (∀ P : ProjPt F, onCurveProj 0 b P → projEquiv (rcbAlg7Add b P P) (rcbAlg9Double b P)) ∧
    (∀ P Q : ProjPt F, onCurveProj 0 b P → onCurveProj 0 b Q →
      P.Z ≠ 0 → Q.Z ≠ 0 → Q.X * Q.Z⁻¹ ≠ P.X * P.Z⁻¹ →
      let x1 := P.X * P.Z⁻¹
      let y1 := P.Y * P.Z⁻¹
      let x2 := Q.X * Q.Z⁻¹
      let y2 := Q.Y * Q.Z⁻¹
      let m := (y2 - y1) * (x2 - x1)⁻¹
      let x3 := m ^ 2 - x1 - x2
      let y3 := m * (x1 - x3) - y1
      let R := rcbAlg7Add b P Q
      R.Z ≠ 0 ∧ R.X * R.Z⁻¹ = x3 ∧ R.Y * R.Z⁻¹ = y3) ∧
    (∀ P : ProjPt F, onCurveProj 0 b P → P.Z ≠ 0 →
      let x1 := P.X * P.Z⁻¹
      let y1 := P.Y * P.Z⁻¹
      let m := (3 * x1 ^ 2) * (2 * y1)⁻¹
      let x3 := m ^ 2 - 2 * x1
      let y3 := m * (x1 - x3) - y1
      let R := rcbAlg7Add b P P
      R.Z ≠ 0 ∧ R.X * R.Z⁻¹ = x3 ∧ R.Y * R.Z⁻¹ = y3) ∧
    (∀ (lam mu : F) (P Q : ProjPt F), lam ≠ 0 → mu ≠ 0 →
      projEquiv (rcbAlg7Add b P Q) (rcbAlg7Add b (scalePt lam P) (scalePt mu Q))) :=
  rcb_a0_complete_add h2 b hNo2

-- 35. rcb_a0_double
example {F : Type u} [Lean.Grind.Field F] (h2 : (2 : F) ≠ 0) (b : F) (hNo2 : NoTwoTorsion 0 b) :
    (∀ P : ProjPt F, onCurveProj 0 b P → onCurveProj 0 b (rcbAlg9Double b P)) ∧
    projEquiv (infPt : ProjPt F) (rcbAlg9Double b infPt) ∧
    (∀ P : ProjPt F, onCurveProj 0 b P → rcbAlg7Add b P P = rcbAlg9Double b P) ∧
    (∀ P : ProjPt F, onCurveProj 0 b P → P.Z ≠ 0 →
      let x1 := P.X * P.Z⁻¹
      let y1 := P.Y * P.Z⁻¹
      let m := (3 * x1 ^ 2) * (2 * y1)⁻¹
      let x3 := m ^ 2 - 2 * x1
      let y3 := m * (x1 - x3) - y1
      let R := rcbAlg9Double b P
      R.Z ≠ 0 ∧ R.X * R.Z⁻¹ = x3 ∧ R.Y * R.Z⁻¹ = y3) ∧
    (∀ (lam : F) (P : ProjPt F), lam ≠ 0 →
      projEquiv (rcbAlg9Double b P) (rcbAlg9Double b (scalePt lam P))) :=
  rcb_a0_double h2 b hNo2

-- 36. rcb_am3_complete_add
example {F : Type u} [Lean.Grind.Field F] (h2 : (2 : F) ≠ 0) (b : F) (hNo2 : NoTwoTorsion (-3) b) :
    (∀ P Q : ProjPt F, onCurveProj (-3) b P → onCurveProj (-3) b Q → onCurveProj (-3) b (rcbAlg4Add b P Q)) ∧
    (∀ P : ProjPt F, onCurveProj (-3) b P → projEquiv P (rcbAlg4Add b P infPt)) ∧
    (∀ P : ProjPt F, onCurveProj (-3) b P → projEquiv P (rcbAlg4Add b infPt P)) ∧
    projEquiv (infPt : ProjPt F) (rcbAlg4Add b infPt infPt) ∧
    (∀ P : ProjPt F, onCurveProj (-3) b P → projEquiv infPt (rcbAlg4Add b P (negPt P))) ∧
    (∀ P : ProjPt F, onCurveProj (-3) b P → projEquiv (rcbAlg4Add b P P) (rcbAlg6Double b P)) ∧
    (∀ P Q : ProjPt F, onCurveProj (-3) b P → onCurveProj (-3) b Q →
      P.Z ≠ 0 → Q.Z ≠ 0 → Q.X * Q.Z⁻¹ ≠ P.X * P.Z⁻¹ →
      let x1 := P.X * P.Z⁻¹
      let y1 := P.Y * P.Z⁻¹
      let x2 := Q.X * Q.Z⁻¹
      let y2 := Q.Y * Q.Z⁻¹
      let m := (y2 - y1) * (x2 - x1)⁻¹
      let x3 := m ^ 2 - x1 - x2
      let y3 := m * (x1 - x3) - y1
      let R := rcbAlg4Add b P Q
      R.Z ≠ 0 ∧ R.X * R.Z⁻¹ = x3 ∧ R.Y * R.Z⁻¹ = y3) ∧
    (∀ P : ProjPt F, onCurveProj (-3) b P → P.Z ≠ 0 →
      let x1 := P.X * P.Z⁻¹
      let y1 := P.Y * P.Z⁻¹
      let m := (3 * x1 ^ 2 + (-3 : F)) * (2 * y1)⁻¹
      let x3 := m ^ 2 - 2 * x1
      let y3 := m * (x1 - x3) - y1
      let R := rcbAlg4Add b P P
      R.Z ≠ 0 ∧ R.X * R.Z⁻¹ = x3 ∧ R.Y * R.Z⁻¹ = y3) ∧
    (∀ (lam mu : F) (P Q : ProjPt F), lam ≠ 0 → mu ≠ 0 →
      projEquiv (rcbAlg4Add b P Q) (rcbAlg4Add b (scalePt lam P) (scalePt mu Q))) :=
  rcb_am3_complete_add h2 b hNo2

-- 37. rcb_am3_double
example {F : Type u} [Lean.Grind.Field F] (h2 : (2 : F) ≠ 0) (b : F) (hNo2 : NoTwoTorsion (-3) b) :
    (∀ P : ProjPt F, onCurveProj (-3) b P → onCurveProj (-3) b (rcbAlg6Double b P)) ∧
    projEquiv (infPt : ProjPt F) (rcbAlg6Double b infPt) ∧
    (∀ P : ProjPt F, onCurveProj (-3) b P → rcbAlg4Add b P P = rcbAlg6Double b P) ∧
    (∀ P : ProjPt F, onCurveProj (-3) b P → P.Z ≠ 0 →
      let x1 := P.X * P.Z⁻¹
      let y1 := P.Y * P.Z⁻¹
      let m := (3 * x1 ^ 2 + (-3 : F)) * (2 * y1)⁻¹
      let x3 := m ^ 2 - 2 * x1
      let y3 := m * (x1 - x3) - y1
      let R := rcbAlg6Double b P
      R.Z ≠ 0 ∧ R.X * R.Z⁻¹ = x3 ∧ R.Y * R.Z⁻¹ = y3) ∧
    (∀ (lam : F) (P : ProjPt F), lam ≠ 0 →
      projEquiv (rcbAlg6Double b P) (rcbAlg6Double b (scalePt lam P))) :=
  rcb_am3_double h2 b hNo2

-- 38. rcb_mixed_add_finite_q
example {F : Type u} [Lean.Grind.Field F] (h2 : (2 : F) ≠ 0) (b : F) :
    (∀ P Q : ProjPt F, Q.Z = 1 → rcbAlg8MixedAdd b P Q.X Q.Y = rcbAlg7Add b P Q) ∧
    (∀ P Q : ProjPt F, Q.Z = 1 → rcbAlg5MixedAdd b P Q.X Q.Y = rcbAlg4Add b P Q) ∧
    (NoTwoTorsion 0 b → ∀ P Q : ProjPt F, Q.Z = 1 → onCurveProj 0 b P → onCurveProj 0 b Q →
      onCurveProj 0 b (rcbAlg8MixedAdd b P Q.X Q.Y)) ∧
    (NoTwoTorsion (-3) b → ∀ P Q : ProjPt F, Q.Z = 1 → onCurveProj (-3) b P → onCurveProj (-3) b Q →
      onCurveProj (-3) b (rcbAlg5MixedAdd b P Q.X Q.Y)) ∧
    (∀ (lam : F) (P : ProjPt F) (Qx Qy : F), lam ≠ 0 →
      projEquiv (rcbAlg8MixedAdd b P Qx Qy) (rcbAlg8MixedAdd b (scalePt lam P) Qx Qy) ∧
      projEquiv (rcbAlg5MixedAdd b P Qx Qy) (rcbAlg5MixedAdd b (scalePt lam P) Qx Qy)) :=
  rcb_mixed_add_finite_q h2 b

-- 39. f79_neg7_noncube
example : NoTwoTorsion (0 : ZMod 79) (7 : ZMod 79) := f79_neg7_noncube

-- 40. f79_curve_y_ne_zero
example (P : ProjPt (ZMod 79)) (hP : onCurve 0 7 P) (hZ : P.Z ≠ 0) : P.Y ≠ 0 :=
  f79_curve_y_ne_zero P hP hZ

-- 41. f79_a0_witness
example :
    ValidPt (0 : ZMod 79) 7 G_f79 ∧
    rcbAlg7Add (7 : ZMod 79) G_f79 G_f79 = rcbAlg9Double 7 G_f79 ∧
    projEquiv (infPt : ProjPt (ZMod 79)) (rcbAlg7Add 7 G_f79 (negPt G_f79)) ∧
    projEquiv G_f79 (rcbAlg7Add 7 G_f79 infPt) ∧
    rcbAlg8MixedAdd (7 : ZMod 79) G_f79 1 18 = rcbAlg7Add 7 G_f79 G_f79 ∧
    ¬ onCurve (0 : ZMod 79) 7 (rcbAlg8MixedAdd 7 G_f79 (infPt : ProjPt (ZMod 79)).X infPt.Y) :=
  f79_a0_witness

-- 42. f79_am3_b3_no_two_torsion
example : NoTwoTorsion (-3 : ZMod 79) (3 : ZMod 79) := f79_am3_b3_no_two_torsion

-- 43. f79_am3_witness
example :
    ValidPt (-3 : ZMod 79) 3 G_f79_am3 ∧
    rcbAlg4Add (3 : ZMod 79) G_f79_am3 G_f79_am3 = rcbAlg6Double 3 G_f79_am3 ∧
    projEquiv (infPt : ProjPt (ZMod 79)) (rcbAlg4Add 3 G_f79_am3 (negPt G_f79_am3)) ∧
    projEquiv G_f79_am3 (rcbAlg4Add 3 G_f79_am3 infPt) ∧
    rcbAlg5MixedAdd (3 : ZMod 79) G_f79_am3 1 1 = rcbAlg4Add 3 G_f79_am3 G_f79_am3 :=
  f79_am3_witness

-- 44. secp256k1_p_prime
example : IsPrime secp256k1_p := secp256k1_p_prime

-- 45. p256_p_prime
example : IsPrime p256_p := p256_p_prime

-- 46. secp256k1_no_two_torsion
example : NoTwoTorsion (0 : ZMod secp256k1_p) (7 : ZMod secp256k1_p) :=
  secp256k1_no_two_torsion

-- 47. p256_no_two_torsion
example : NoTwoTorsion (-3 : ZMod p256_p) p256_b := p256_no_two_torsion

-- 48. secp256k1_rcb_complete_add
example :
    (∀ P Q : ProjPt (ZMod secp256k1_p), onCurveProj 0 7 P → onCurveProj 0 7 Q →
      onCurveProj 0 7 (rcbAlg7Add 7 P Q)) ∧
    (∀ P : ProjPt (ZMod secp256k1_p), onCurveProj 0 7 P → projEquiv P (rcbAlg7Add 7 P infPt)) ∧
    (∀ P : ProjPt (ZMod secp256k1_p), onCurveProj 0 7 P → projEquiv P (rcbAlg7Add 7 infPt P)) ∧
    projEquiv (infPt : ProjPt (ZMod secp256k1_p)) (rcbAlg7Add 7 infPt infPt) ∧
    (∀ P : ProjPt (ZMod secp256k1_p), onCurveProj 0 7 P →
      projEquiv infPt (rcbAlg7Add 7 P (negPt P))) ∧
    (∀ P : ProjPt (ZMod secp256k1_p), onCurveProj 0 7 P →
      projEquiv (rcbAlg7Add 7 P P) (rcbAlg9Double 7 P)) ∧
    (∀ P Q : ProjPt (ZMod secp256k1_p), onCurveProj 0 7 P → onCurveProj 0 7 Q →
      P.Z ≠ 0 → Q.Z ≠ 0 → Q.X * Q.Z⁻¹ ≠ P.X * P.Z⁻¹ →
      let x1 := P.X * P.Z⁻¹
      let y1 := P.Y * P.Z⁻¹
      let x2 := Q.X * Q.Z⁻¹
      let y2 := Q.Y * Q.Z⁻¹
      let m := (y2 - y1) * (x2 - x1)⁻¹
      let x3 := m ^ 2 - x1 - x2
      let y3 := m * (x1 - x3) - y1
      let R := rcbAlg7Add 7 P Q
      R.Z ≠ 0 ∧ R.X * R.Z⁻¹ = x3 ∧ R.Y * R.Z⁻¹ = y3) ∧
    (∀ P : ProjPt (ZMod secp256k1_p), onCurveProj 0 7 P → P.Z ≠ 0 →
      let x1 := P.X * P.Z⁻¹
      let y1 := P.Y * P.Z⁻¹
      let m := (3 * x1 ^ 2) * (2 * y1)⁻¹
      let x3 := m ^ 2 - 2 * x1
      let y3 := m * (x1 - x3) - y1
      let R := rcbAlg7Add 7 P P
      R.Z ≠ 0 ∧ R.X * R.Z⁻¹ = x3 ∧ R.Y * R.Z⁻¹ = y3) ∧
    (∀ (lam mu : ZMod secp256k1_p) (P Q : ProjPt (ZMod secp256k1_p)), lam ≠ 0 → mu ≠ 0 →
      projEquiv (rcbAlg7Add 7 P Q) (rcbAlg7Add 7 (scalePt lam P) (scalePt mu Q))) :=
  secp256k1_rcb_complete_add

-- 49. secp256k1_rcb_double
example :
    (∀ P : ProjPt (ZMod secp256k1_p), onCurveProj 0 7 P → onCurveProj 0 7 (rcbAlg9Double 7 P)) ∧
    projEquiv (infPt : ProjPt (ZMod secp256k1_p)) (rcbAlg9Double 7 infPt) ∧
    (∀ P : ProjPt (ZMod secp256k1_p), onCurveProj 0 7 P → rcbAlg7Add 7 P P = rcbAlg9Double 7 P) ∧
    (∀ P : ProjPt (ZMod secp256k1_p), onCurveProj 0 7 P → P.Z ≠ 0 →
      let x1 := P.X * P.Z⁻¹
      let y1 := P.Y * P.Z⁻¹
      let m := (3 * x1 ^ 2) * (2 * y1)⁻¹
      let x3 := m ^ 2 - 2 * x1
      let y3 := m * (x1 - x3) - y1
      let R := rcbAlg9Double 7 P
      R.Z ≠ 0 ∧ R.X * R.Z⁻¹ = x3 ∧ R.Y * R.Z⁻¹ = y3) ∧
    (∀ (lam : ZMod secp256k1_p) (P : ProjPt (ZMod secp256k1_p)), lam ≠ 0 →
      projEquiv (rcbAlg9Double 7 P) (rcbAlg9Double 7 (scalePt lam P))) :=
  secp256k1_rcb_double

-- 50. secp256k1_generator_witness
example :
    onCurveProj (0 : ZMod secp256k1_p) 7 G_secp256k1 ∧
    ¬ onCurveProj (0 : ZMod secp256k1_p) 7 ⟨0, 0, 0⟩ ∧
    (rcbAlg7Add (7 : ZMod secp256k1_p) G_secp256k1 G_secp256k1).Z ≠ 0 ∧
    rcbAlg7Add (7 : ZMod secp256k1_p) G_secp256k1 G_secp256k1 = rcbAlg9Double 7 G_secp256k1 ∧
    projEquiv (infPt : ProjPt (ZMod secp256k1_p)) (rcbAlg7Add 7 G_secp256k1 (negPt G_secp256k1)) ∧
    projEquiv G_secp256k1 (rcbAlg7Add 7 G_secp256k1 infPt) ∧
    rcbAlg8MixedAdd (7 : ZMod secp256k1_p) G_secp256k1 G_secp256k1.X G_secp256k1.Y =
      rcbAlg7Add 7 G_secp256k1 G_secp256k1 :=
  secp256k1_generator_witness

-- 51. p256_rcb_complete_add
example :
    (∀ P Q : ProjPt (ZMod p256_p), onCurveProj (-3) p256_b P → onCurveProj (-3) p256_b Q →
      onCurveProj (-3) p256_b (rcbAlg4Add p256_b P Q)) ∧
    (∀ P : ProjPt (ZMod p256_p), onCurveProj (-3) p256_b P →
      projEquiv P (rcbAlg4Add p256_b P infPt)) ∧
    (∀ P : ProjPt (ZMod p256_p), onCurveProj (-3) p256_b P →
      projEquiv P (rcbAlg4Add p256_b infPt P)) ∧
    projEquiv (infPt : ProjPt (ZMod p256_p)) (rcbAlg4Add p256_b infPt infPt) ∧
    (∀ P : ProjPt (ZMod p256_p), onCurveProj (-3) p256_b P →
      projEquiv infPt (rcbAlg4Add p256_b P (negPt P))) ∧
    (∀ P : ProjPt (ZMod p256_p), onCurveProj (-3) p256_b P →
      projEquiv (rcbAlg4Add p256_b P P) (rcbAlg6Double p256_b P)) ∧
    (∀ P Q : ProjPt (ZMod p256_p), onCurveProj (-3) p256_b P → onCurveProj (-3) p256_b Q →
      P.Z ≠ 0 → Q.Z ≠ 0 → Q.X * Q.Z⁻¹ ≠ P.X * P.Z⁻¹ →
      let x1 := P.X * P.Z⁻¹
      let y1 := P.Y * P.Z⁻¹
      let x2 := Q.X * Q.Z⁻¹
      let y2 := Q.Y * Q.Z⁻¹
      let m := (y2 - y1) * (x2 - x1)⁻¹
      let x3 := m ^ 2 - x1 - x2
      let y3 := m * (x1 - x3) - y1
      let R := rcbAlg4Add p256_b P Q
      R.Z ≠ 0 ∧ R.X * R.Z⁻¹ = x3 ∧ R.Y * R.Z⁻¹ = y3) ∧
    (∀ P : ProjPt (ZMod p256_p), onCurveProj (-3) p256_b P → P.Z ≠ 0 →
      let x1 := P.X * P.Z⁻¹
      let y1 := P.Y * P.Z⁻¹
      let m := (3 * x1 ^ 2 + (-3 : ZMod p256_p)) * (2 * y1)⁻¹
      let x3 := m ^ 2 - 2 * x1
      let y3 := m * (x1 - x3) - y1
      let R := rcbAlg4Add p256_b P P
      R.Z ≠ 0 ∧ R.X * R.Z⁻¹ = x3 ∧ R.Y * R.Z⁻¹ = y3) ∧
    (∀ (lam mu : ZMod p256_p) (P Q : ProjPt (ZMod p256_p)), lam ≠ 0 → mu ≠ 0 →
      projEquiv (rcbAlg4Add p256_b P Q) (rcbAlg4Add p256_b (scalePt lam P) (scalePt mu Q))) :=
  p256_rcb_complete_add

-- 52. p256_rcb_double
example :
    (∀ P : ProjPt (ZMod p256_p), onCurveProj (-3) p256_b P →
      onCurveProj (-3) p256_b (rcbAlg6Double p256_b P)) ∧
    projEquiv (infPt : ProjPt (ZMod p256_p)) (rcbAlg6Double p256_b infPt) ∧
    (∀ P : ProjPt (ZMod p256_p), onCurveProj (-3) p256_b P →
      rcbAlg4Add p256_b P P = rcbAlg6Double p256_b P) ∧
    (∀ P : ProjPt (ZMod p256_p), onCurveProj (-3) p256_b P → P.Z ≠ 0 →
      let x1 := P.X * P.Z⁻¹
      let y1 := P.Y * P.Z⁻¹
      let m := (3 * x1 ^ 2 + (-3 : ZMod p256_p)) * (2 * y1)⁻¹
      let x3 := m ^ 2 - 2 * x1
      let y3 := m * (x1 - x3) - y1
      let R := rcbAlg6Double p256_b P
      R.Z ≠ 0 ∧ R.X * R.Z⁻¹ = x3 ∧ R.Y * R.Z⁻¹ = y3) ∧
    (∀ (lam : ZMod p256_p) (P : ProjPt (ZMod p256_p)), lam ≠ 0 →
      projEquiv (rcbAlg6Double p256_b P) (rcbAlg6Double p256_b (scalePt lam P))) :=
  p256_rcb_double

-- 53. p256_generator_witness
example :
    onCurveProj (-3 : ZMod p256_p) p256_b G_p256 ∧
    ¬ onCurveProj (-3 : ZMod p256_p) p256_b ⟨0, 0, 0⟩ ∧
    (rcbAlg4Add p256_b G_p256 G_p256).Z ≠ 0 ∧
    rcbAlg4Add p256_b G_p256 G_p256 = rcbAlg6Double p256_b G_p256 ∧
    projEquiv (infPt : ProjPt (ZMod p256_p)) (rcbAlg4Add p256_b G_p256 (negPt G_p256)) ∧
    projEquiv G_p256 (rcbAlg4Add p256_b G_p256 infPt) ∧
    rcbAlg5MixedAdd p256_b G_p256 G_p256.X G_p256.Y = rcbAlg4Add p256_b G_p256 G_p256 :=
  p256_generator_witness

-- 54. mbt_p256_rcb_add_eq_alg4
example {F : Type u} [Lean.Grind.CommRing F] (b : F) (P Q : ProjPt F) :
    mbt_p256_rcb_add b P Q = rcbAlg4Add b P Q :=
  mbt_p256_rcb_add_eq_alg4 b P Q

-- 55. mbt_p256_rcb_add_mixed_eq_alg5
example {F : Type u} [Lean.Grind.CommRing F] (b : F) (P : ProjPt F) (x2 y2 : F) :
    mbt_p256_rcb_add_mixed b P x2 y2 = rcbAlg5MixedAdd b P x2 y2 :=
  mbt_p256_rcb_add_mixed_eq_alg5 b P x2 y2

-- 56. mbt_p256_rcb_double_eq_alg6
example {F : Type u} [Lean.Grind.CommRing F] (b : F) (P : ProjPt F) :
    mbt_p256_rcb_double b P = rcbAlg6Double b P :=
  mbt_p256_rcb_double_eq_alg6 b P

-- 57. mbt_secp_rcb_add_eq_alg7
example {F : Type u} [Lean.Grind.CommRing F] (P Q : ProjPt F) :
    mbt_secp_rcb_add P Q = rcbAlg7Add 7 P Q :=
  mbt_secp_rcb_add_eq_alg7 P Q

-- 58. mbt_secp_rcb_add_mixed_eq_alg8
example {F : Type u} [Lean.Grind.CommRing F] (P : ProjPt F) (x2 y2 : F) :
    mbt_secp_rcb_add_mixed P x2 y2 = rcbAlg8MixedAdd 7 P x2 y2 :=
  mbt_secp_rcb_add_mixed_eq_alg8 P x2 y2

-- 59. mbt_secp_rcb_double_eq_alg9
example {F : Type u} [Lean.Grind.CommRing F] (P : ProjPt F) :
    mbt_secp_rcb_double P = rcbAlg9Double 7 P :=
  mbt_secp_rcb_double_eq_alg9 P

-- 60. mutAdd_satisfies_weak_onCurve_closure
example {F : Type u} [Lean.Grind.Field F]
    (h2 : (2 : F) ≠ 0) {a b : F} (P Q : ProjPt F)
    (hP : onCurve a b P) (hQ : onCurve a b Q) : onCurve a b (mutAdd a b P Q) :=
  mutAdd_satisfies_weak_onCurve_closure h2 P Q hP hQ

-- 61. mutAdd_fails_onCurveProj_f79
example :
    ¬ (∀ P Q : ProjPt (ZMod 79), onCurveProj 0 7 P → onCurveProj 0 7 Q →
        onCurveProj 0 7 (mutAdd 0 7 P Q)) :=
  mutAdd_fails_onCurveProj_f79

-- 62. mutAdd_fails_onCurveProj_secp256k1
example :
    ¬ (∀ P Q : ProjPt (ZMod secp256k1_p), onCurveProj 0 7 P → onCurveProj 0 7 Q →
        onCurveProj 0 7 (mutAdd 0 7 P Q)) :=
  mutAdd_fails_onCurveProj_secp256k1

-- 63. audit_drop_no2_identity_fails
example :
    ¬ NoTwoTorsion (0 : ZMod 79) 78 ∧
    ValidPt (0 : ZMod 79) 78 ⟨1, 0, 1⟩ ∧
    ¬ onCurveProj (0 : ZMod 79) 78 (rcbAlg7Add 78 ⟨1, 0, 1⟩ infPt) ∧
    ¬ projEquiv (⟨1, 0, 1⟩ : ProjPt (ZMod 79)) (rcbAlg7Add 78 ⟨1, 0, 1⟩ infPt) :=
  audit_drop_no2_identity_fails

-- 64. rcb_a0_drop_no2_double_fails
example :
    ¬ NoTwoTorsion (0 : ZMod 79) 78 ∧
    ValidPt (0 : ZMod 79) 78 ⟨1, 0, 1⟩ ∧
    (⟨1, 0, 1⟩ : ProjPt (ZMod 79)).Z ≠ 0 ∧
    (rcbAlg9Double (78 : ZMod 79) ⟨1, 0, 1⟩).Z = 0 :=
  rcb_a0_drop_no2_double_fails

-- 65. rcb_am3_drop_no2_identity_fails
example :
    ¬ NoTwoTorsion (-3 : ZMod 79) 2 ∧
    ValidPt (-3 : ZMod 79) 2 ⟨1, 0, 1⟩ ∧
    ¬ onCurveProj (-3 : ZMod 79) 2 (rcbAlg4Add 2 ⟨1, 0, 1⟩ infPt) ∧
    ¬ onCurveProj (-3 : ZMod 79) 2 (rcbAlg6Double 2 ⟨1, 0, 1⟩) :=
  rcb_am3_drop_no2_identity_fails

-- 66. rcb_drop_char_ne_2
example :
    (2 : ZMod 2) = 0 ∧
    NoTwoTorsion (-3 : ZMod 2) 1 ∧
    ValidPt (-3 : ZMod 2) 1 ⟨0, 1, 1⟩ ∧
    (rcbAlg4Add (1 : ZMod 2) ⟨0, 1, 1⟩ ⟨0, 1, 1⟩).Z = 0 ∧
    (rcbAlg6Double (1 : ZMod 2) ⟨0, 1, 1⟩).Z = 0 ∧
    ValidPt (0 : ZMod 2) 1 ⟨0, 1, 1⟩ ∧
    ¬ onCurveProj (0 : ZMod 2) 1 (rcbAlg7Add (1 : ZMod 2) ⟨0, 1, 1⟩ ⟨0, 1, 1⟩) ∧
    ¬ onCurveProj (0 : ZMod 2) 1 (rcbAlg9Double (1 : ZMod 2) ⟨0, 1, 1⟩) :=
  rcb_drop_char_ne_2

-- 67. rcb_mixed_add_drop_qz_eq_1
example :
    (infPt : ProjPt (ZMod 79)).Z ≠ 1 ∧
    ¬ onCurveProj (0 : ZMod 79) 7 (rcbAlg8MixedAdd 7 G_f79 infPt.X infPt.Y) ∧
    rcbAlg8MixedAdd (7 : ZMod 79) G_f79 infPt.X infPt.Y ≠ rcbAlg7Add 7 G_f79 infPt ∧
    ¬ onCurveProj (-3 : ZMod 79) 3 (rcbAlg5MixedAdd 3 G_f79_am3 infPt.X infPt.Y) ∧
    rcbAlg5MixedAdd (3 : ZMod 79) G_f79_am3 infPt.X infPt.Y ≠ rcbAlg4Add 3 G_f79_am3 infPt :=
  rcb_mixed_add_drop_qz_eq_1

-- 68. CurvePtF79.xCoord_neg
example (P : CurvePtF79) :
    CurvePtF79.xCoord (CurvePtF79.neg P) = CurvePtF79.xCoord P :=
  CurvePtF79.xCoord_neg P

-- 69. CurvePtF79.add_ofScalar
example (a b : ZMod 67) :
    CurvePtF79.add (CurvePtF79.ofScalar a) (CurvePtF79.ofScalar b) = CurvePtF79.ofScalar (a + b) :=
  CurvePtF79.add_ofScalar a b

-- 70. CurvePtF79.smul_eq_iterAdd
example (n : Nat) (P : CurvePtF79) :
    (ZMod.ofNat' 67 (by omega) n) • P = CurvePtF79.iterAdd n P :=
  CurvePtF79.smul_eq_iterAdd n P

-- 71. ecdsa_sign_then_verify_f79_curve_group
example :
    let d : ZMod 67 := 23
    let k : ZMod 67 := 10
    let z : ZMod 67 := 7
    let r : ZMod 67 := 26
    let s : ZMod 67 := 27
    let Q : CurvePtF79 := d • G_curve_f79
    let R : CurvePtF79 := k • G_curve_f79
    G_curve_f79.pt = G_f79 ∧
    Q.pt = ⟨35, 71, 1⟩ ∧
    R.pt = ⟨26, 19, 1⟩ ∧
    ecdsaVerifyEq CurvePtF79.xCoord redX_f79_to_n67 G_curve_f79 Q z r s ∧
    ecdsaVerifyEq CurvePtF79.xCoord redX_f79_to_n67 G_curve_f79 Q z r (-s) :=
  ecdsa_sign_then_verify_f79_curve_group

-- 72. invFermat_two_real_primes
example :
    (2 : ZMod secp256k1_p) * ZMod.invFermat (by decide) (2 : ZMod secp256k1_p) = 1 ∧
    (2 : ZMod p256_p) * ZMod.invFermat (by decide) (2 : ZMod p256_p) = 1 ∧
    (2 * ZMod.fastPow secp256k1_p 2 (secp256k1_p - 2)) % secp256k1_p = 1 ∧
    (2 * ZMod.fastPow p256_p 2 (p256_p - 2)) % p256_p = 1 :=
  invFermat_two_real_primes

-- 73. domain_constants_limbs_verified
example :
    secp256k1_p = fromU256Limbs 0xFFFFFFFEFFFFFC2F 0xFFFFFFFFFFFFFFFF 0xFFFFFFFFFFFFFFFF 0xFFFFFFFFFFFFFFFF ∧
    secp256k1_p = fromFe9Limbs 0x1FFFFC2F 0x1FFFFFF7 0x1FFFFFFF 0x1FFFFFFF 0x1FFFFFFF 0x1FFFFFFF 0x1FFFFFFF 0x1FFFFFFF 0x00FFFFFF ∧
    secp256k1_n = fromU256Limbs 0xBFD25E8CD0364141 0xBAAEDCE6AF48A03B 0xFFFFFFFFFFFFFFFE 0xFFFFFFFFFFFFFFFF ∧
    secp256k1_n / 2 = fromU256Limbs 0xDFE92F46681B20A0 0x5D576E7357A4501D 0xFFFFFFFFFFFFFFFF 0x7FFFFFFFFFFFFFFF ∧
    (2 ^ 256) % secp256k1_n = fromU256Limbs 0x402DA1732FC9BEBF 0x4551231950B75FC4 0x0000000000000001 0x0000000000000000 ∧
    (2 ^ 256) % secp256k1_p = 0x1000003D1 ∧ 0x1000003D1 = 2 ^ 32 + 977 ∧
    31264 = 32 * 977 ∧ (2 ^ 261) % secp256k1_p = 256 * 2 ^ 29 + 31264 ∧
    p256_p = fromU256Limbs 0xFFFFFFFFFFFFFFFF 0x00000000FFFFFFFF 0x0000000000000000 0xFFFFFFFF00000001 ∧
    p256_p = fromFe9Limbs 0x1FFFFFFF 0x1FFFFFFF 0x1FFFFFFF 0x000001FF 0x00000000 0x00000000 0x00040000 0x1FE00000 0x00FFFFFF ∧
    (2 ^ 256) % p256_p = fromU256Limbs 0x0000000000000001 0xFFFFFFFF00000000 0xFFFFFFFFFFFFFFFF 0x00000000FFFFFFFE ∧
    (2 ^ 512) % p256_p = fromU256Limbs 0x0000000000000003 0xFFFFFFFBFFFFFFFF 0xFFFFFFFFFFFFFFFE 0x00000004FFFFFFFD ∧
    (0x0000000000000001 * p256_p + 1) % 2 ^ 64 = 0 ∧
    p256_n = fromU256Limbs 0xF3B9CAC2FC632551 0xBCE6FAADA7179E84 0xFFFFFFFFFFFFFFFF 0xFFFFFFFF00000000 ∧
    p256_n / 2 = fromU256Limbs 0x79DCE5617E3192A8 0xDE737D56D38BCF42 0x7FFFFFFFFFFFFFFF 0x7FFFFFFF80000000 ∧
    (2 ^ 256) % p256_n = fromU256Limbs 0x0C46353D039CDAAF 0x4319055258E8617B 0x0000000000000000 0x00000000FFFFFFFF ∧
    (2 ^ 512) % p256_n = fromU256Limbs 0x83244C95BE79EEA2 0x4699799C49BD6FA6 0x2845B2392B6BEC59 0x66E12D94F3D95620 ∧
    (0xCCD1C8AAEE00BC4F * p256_n + 1) % 2 ^ 64 = 0 ∧
    p256_b_nat = fromU256Limbs 0x3BCE3C3E27D2604B 0x651D06B0CC53B0F6 0xB3EBBD55769886BC 0x5AC635D8AA3A93E7 ∧
    p256_b3_nat = fromU256Limbs 0xB36AB4BA777720E2 0x2F57141164FB12E2 0x1BC3380063C99435 0x1052A18AFEAFBBB6 ∧
    (3 * p256_b_nat) % p256_p = p256_b3_nat ∧
    G_secp256k1.X.val = fromU256Limbs 0x59F2815B16F81798 0x029BFCDB2DCE28D9 0x55A06295CE870B07 0x79BE667EF9DCBBAC ∧
    G_secp256k1.Y.val = fromU256Limbs 0x9C47D08FFB10D4B8 0xFD17B448A6855419 0x5DA4FBFC0E1108A8 0x483ADA7726A3C465 ∧
    G_p256.X.val = fromU256Limbs 0xF4A13945D898C296 0x77037D812DEB33A0 0xF8BCE6E563A440F2 0x6B17D1F2E12C4247 ∧
    G_p256.Y.val = fromU256Limbs 0xCBB6406837BF51F5 0x2BCE33576B315ECE 0x8EE7EB4A7C0F9E16 0x4FE342E2FE1A7F9B ∧
    3 * 7 = 21 ∧ (0x4B0DFF665588B13F * secp256k1_n + 1) % 2 ^ 64 = 0 :=
  domain_constants_limbs_verified

end EcdsaAlgebraPins

/-! ==========================================================================
    Part 2: `SilverfireFieldBV` Statement Pins (44 Audited Theorems)
    ========================================================================== -/

section SilverfireFieldBVPins

open SilverfireFieldBV

-- 1. pinned_primes_limb_representations_match
example :
    p_k1 = 0xFFFFFFFEFFFFFC2F + 0xFFFFFFFFFFFFFFFF * 2 ^ 64 +
        0xFFFFFFFFFFFFFFFF * 2 ^ 128 + 0xFFFFFFFFFFFFFFFF * 2 ^ 192 ∧
    p_k1 = 0x1FFFFC2F + 0x1FFFFFF7 * 2 ^ 29 + 0x1FFFFFFF * 2 ^ 58 +
        0x1FFFFFFF * 2 ^ 87 + 0x1FFFFFFF * 2 ^ 116 + 0x1FFFFFFF * 2 ^ 145 +
        0x1FFFFFFF * 2 ^ 174 + 0x1FFFFFFF * 2 ^ 203 + 0x00FFFFFF * 2 ^ 232 ∧
    p_256 = 0xFFFFFFFFFFFFFFFF + 0x00000000FFFFFFFF * 2 ^ 64 +
        0x0000000000000000 * 2 ^ 128 + 0xFFFFFFFF00000001 * 2 ^ 192 ∧
    p_256 = 0x1FFFFFFF + 0x1FFFFFFF * 2 ^ 29 + 0x1FFFFFFF * 2 ^ 58 +
        0x000001FF * 2 ^ 87 + 0x00000000 * 2 ^ 116 + 0x00000000 * 2 ^ 145 +
        0x00040000 * 2 ^ 174 + 0x1FE00000 * 2 ^ 203 + 0x00FFFFFF * 2 ^ 232 :=
  pinned_primes_limb_representations_match

-- 2. secp256k1_2_261_mod_p
example :
    (2 ^ 261) % p_k1 = (256 * 2 ^ 29 + 31264) % p_k1 ∧
    256 * 2 ^ 29 + 31264 = 32 * (2 ^ 32 + 977) ∧
    (2 ^ 256) % p_k1 = 8 * 2 ^ 29 + 977 :=
  secp256k1_2_261_mod_p

-- 3. secp256k1_fold261_congruence
example (s h : Nat) :
    (s + h * 2 ^ 261) % p_k1 = (s + h * (256 * 2 ^ 29 + 31264)) % p_k1 :=
  secp256k1_fold261_congruence s h

-- 4. secp256k1_fe9_mul_no_u64_overflow
example
    (a0 a1 a2 a3 a4 a5 a6 a7 a8 b0 b1 b2 b3 b4 b5 b6 b7 b8 : Nat)
    (ha0 : a0 ≤ 2 ^ 30 - 1) (ha1 : a1 ≤ 2 ^ 30 - 1) (ha2 : a2 ≤ 2 ^ 30 - 1)
    (ha3 : a3 ≤ 2 ^ 30 - 1) (ha4 : a4 ≤ 2 ^ 30 - 1) (ha5 : a5 ≤ 2 ^ 30 - 1)
    (ha6 : a6 ≤ 2 ^ 30 - 1) (ha7 : a7 ≤ 2 ^ 30 - 1) (ha8 : a8 ≤ 2 ^ 30 - 1)
    (hb0 : b0 ≤ 2 ^ 30 - 1) (hb1 : b1 ≤ 2 ^ 30 - 1) (hb2 : b2 ≤ 2 ^ 30 - 1)
    (hb3 : b3 ≤ 2 ^ 30 - 1) (hb4 : b4 ≤ 2 ^ 30 - 1) (hb5 : b5 ≤ 2 ^ 30 - 1)
    (hb6 : b6 ≤ 2 ^ 30 - 1) (hb7 : b7 ≤ 2 ^ 30 - 1) (hb8 : b8 ≤ 2 ^ 30 - 1) :
    let d8 := a0 * b8 + a1 * b7 + a2 * b6 + a3 * b5 + a4 * b4 +
              a5 * b3 + a6 * b2 + a7 * b1 + a8 * b0
    d8 ≤ 9 * (2 ^ 30 - 1) ^ 2 ∧
    9 * (2 ^ 30 - 1) ^ 2 = 10376293522134269961 ∧
    d8 < 2 ^ 64 :=
  secp256k1_fe9_mul_no_u64_overflow a0 a1 a2 a3 a4 a5 a6 a7 a8 b0 b1 b2 b3 b4 b5 b6 b7 b8
    ha0 ha1 ha2 ha3 ha4 ha5 ha6 ha7 ha8 hb0 hb1 hb2 hb3 hb4 hb5 hb6 hb7 hb8

-- 5. secp256k1_fe9_mul_bound_tight
example :
    let m := 2 ^ 30 - 1
    m * m + m * m + m * m + m * m + m * m + m * m + m * m + m * m + m * m =
      9 * (2 ^ 30 - 1) ^ 2 :=
  secp256k1_fe9_mul_bound_tight

-- 6. secp256k1_fe9_mul_drop_30bit_overflow
example :
    let m := 2 ^ 31 - 1
    ¬ (9 * (m * m) < 2 ^ 64) :=
  secp256k1_fe9_mul_drop_30bit_overflow

-- 7. secp256k1_fe9_fold261_stage2_no_u64_overflow
example
    (s h h_prev carry_in : Nat)
    (hs : s < 2 ^ 29) (hh : h < 2 ^ 29) (hp : h_prev < 2 ^ 29) (hc : carry_in < 2 ^ 16) :
    s + h * 31264 + h_prev * 256 + carry_in ≤ 16922708051166 ∧
    s + h * 31264 + h_prev * 256 + carry_in < 2 ^ 64 :=
  secp256k1_fe9_fold261_stage2_no_u64_overflow s h h_prev carry_in hs hh hp hc

-- 8. p256_solinas_word_identity
example :
    let p : Int := p_256
    let W : Int := 2 ^ 32
    ((2 : Int) ^ 256) % p = (W ^ 7 - W ^ 6 - W ^ 3 + 1) % p ∧
    ((2 : Int) ^ 288) % p = (-W ^ 6 - W ^ 4 - W ^ 3 + W + 1) % p ∧
    ((2 : Int) ^ 320) % p = (-W ^ 7 - W ^ 5 - W ^ 4 + W ^ 2 + W) % p ∧
    ((2 : Int) ^ 352) % p = (-W ^ 7 - W ^ 5 + 2 * W ^ 3 + W ^ 2 - 1) % p ∧
    ((2 : Int) ^ 384) % p = (-W ^ 7 + 2 * W ^ 4 + 2 * W ^ 3 - W - 1) % p ∧
    ((2 : Int) ^ 416) % p = (-W ^ 7 + W ^ 6 + 2 * W ^ 5 + 2 * W ^ 4 + W ^ 3 - W ^ 2 - W - 1) % p ∧
    ((2 : Int) ^ 448) % p = (3 * W ^ 6 + 2 * W ^ 5 + W ^ 4 - W ^ 2 - W - 1) % p ∧
    ((2 : Int) ^ 480) % p = (3 * W ^ 7 + 2 * W ^ 6 + W ^ 5 - W ^ 3 - W ^ 2 - W) % p :=
  p256_solinas_word_identity

-- 9. p256_solinas_16word_matrix_sound
example (c0 c1 c2 c3 c4 c5 c6 c7 c8 c9 c10 c11 c12 c13 c14 c15 : Int) :
    let p : Int := p_256
    let W : Int := 2 ^ 32
    let raw := c0 + c1 * W + c2 * W ^ 2 + c3 * W ^ 3 + c4 * W ^ 4 + c5 * W ^ 5 +
               c6 * W ^ 6 + c7 * W ^ 7 + c8 * W ^ 8 + c9 * W ^ 9 + c10 * W ^ 10 +
               c11 * W ^ 11 + c12 * W ^ 12 + c13 * W ^ 13 + c14 * W ^ 14 + c15 * W ^ 15
    let col0 := c0 + c8 + c9 - c11 - c12 - c13 - c14
    let col1 := c1 + c9 + c10 - c12 - c13 - c14 - c15
    let col2 := c2 + c10 + c11 - c13 - c14 - c15
    let col3 := c3 + 2 * c11 + 2 * c12 + c13 - c15 - c8 - c9
    let col4 := c4 + 2 * c12 + 2 * c13 + c14 - c9 - c10
    let col5 := c5 + 2 * c13 + 2 * c14 + c15 - c10 - c11
    let col6 := c6 + c13 + 3 * c14 + 2 * c15 - c8 - c9
    let col7 := c7 + c8 + 3 * c15 - c10 - c11 - c12 - c13
    let reduced := col0 + col1 * W + col2 * W ^ 2 + col3 * W ^ 3 +
                   col4 * W ^ 4 + col5 * W ^ 5 + col6 * W ^ 6 + col7 * W ^ 7
    raw % p = reduced % p :=
  p256_solinas_16word_matrix_sound c0 c1 c2 c3 c4 c5 c6 c7 c8 c9 c10 c11 c12 c13 c14 c15

-- 10. p256_solinas_stage4_carry_fold
example (v k : Int) :
    let p : Int := p_256
    (v + k * (2 : Int) ^ 256) % p =
      (v + k * (2 ^ 224 - 2 ^ 192 - 2 ^ 96 + 1)) % p :=
  p256_solinas_stage4_carry_fold v k

-- 11. mont_p256_constants_valid
example :
    R % p_256 = P256_R ∧
    (R * R) % p_256 = P256_R2 ∧
    (P256_N0_INV * (p_256 % W64)) % W64 = W64 - 1 ∧
    ((P256_N0_INV % W32) * (p_256 % W32)) % W32 = W32 - 1 :=
  mont_p256_constants_valid

-- 12. mont_n256_constants_valid
example :
    R % n_256 = N256_R ∧
    (R * R) % n_256 = N256_R2 ∧
    (N256_N0_INV * (n_256 % W64)) % W64 = W64 - 1 ∧
    ((N256_N0_INV % W32) * (n_256 % W32)) % W32 = W32 - 1 :=
  mont_n256_constants_valid

-- 13. mont_nk1_constants_valid
example :
    R % n_k1 = n_k1_c ∧
    (R * R) % n_k1 = NK1_R2 ∧
    (n_k1_c * n_k1_c) % n_k1 = NK1_R2 ∧
    (NK1_N0_INV * (n_k1 % W64)) % W64 = W64 - 1 ∧
    (NK1_N0_INV32 * (n_k1 % W32)) % W32 = W32 - 1 ∧
    NK1_N0_INV % W32 = NK1_N0_INV32 :=
  mont_nk1_constants_valid

-- 14. mont_pk1_m0inv32_valid
example :
    PK1_N0_INV32 < W32 ∧ (PK1_N0_INV32 * p_k1 + 1) % W32 = 0 :=
  mont_pk1_m0inv32_valid

-- 15. mont_redc_sound
example (p R n0_inv t : Nat)
    (hp : p > 0) (hR : R > 0) (hinv : (n0_inv * p + 1) % R = 0) (ht : t < R * p) :
    let m := ((t % R) * n0_inv) % R
    let u := montRedc p R n0_inv t
    let c := montRedcCanon p R n0_inv t
    (t + m * p) % R = 0 ∧
    (u * R) % p = t % p ∧
    u < 2 * p ∧
    c < p ∧
    (c * R) % p = t % p :=
  mont_redc_sound p R n0_inv t hp hR hinv ht

-- 16. mont_redc_sound_p256_w64_witness
example :
    let t := p_256 + 1
    let c := montRedcCanon p_256 W64 P256_N0_INV t
    c < p_256 ∧ (c * W64) % p_256 = t % p_256 :=
  mont_redc_sound_p256_w64_witness

-- 17. mont_cios_mac32_tight_bound
example (t a b carry : Nat)
    (ht : t < W32) (ha : a < W32) (hb : b < W32) (hc : carry < W32) :
    t + a * b + carry ≤ W64 - 1 :=
  mont_cios_mac32_tight_bound t a b carry ht ha hb hc

-- 18. mont_reduce_u512_single_sub_exact
example (x m : Nat) (hx : x < R) (hm_lo : 2 ^ 255 < m) (hm_hi : m < R) :
    (if x ≥ m then x - m else x) = x % m ∧ (if x ≥ m then x - m else x) < m :=
  mont_reduce_u512_single_sub_exact x m hx hm_lo hm_hi

-- 19. low_s_range_and_negation
example (n s : Nat) (hn_odd : n % 2 = 1) (hn_ge : n ≥ 3) (hs_lo : 1 ≤ s) (hs_hi : s < n) :
    (s ≤ n / 2 ∨ (1 ≤ n - s ∧ n - s ≤ n / 2)) ∧
    ¬ (s ≤ n / 2 ∧ n - s ≤ n / 2) ∧
    (s + (n - s)) % n = 0 ∧
    1 ≤ lowSNorm n s ∧
    lowSNorm n s ≤ n / 2 ∧
    lowSNorm n (lowSNorm n s) = lowSNorm n s ∧
    lowSNorm n (n - s) = lowSNorm n s :=
  low_s_range_and_negation n s hn_odd hn_ge hs_lo hs_hi

-- 20. pinned_curve_orders_half_exact
example :
    n_k1 % 2 = 1 ∧ n_k1 ≥ 3 ∧ n_k1 / 2 = half_n_k1 ∧
    n_256 % 2 = 1 ∧ n_256 ≥ 3 ∧ n_256 / 2 = half_n_256 :=
  pinned_curve_orders_half_exact

-- 21. ct_select_u64_and_or
example (mask a b : BitVec 64) (hm : mask = 0#64 ∨ mask = 0xFFFFFFFFFFFFFFFF#64) :
    ((a &&& mask) ||| (b &&& ~~~mask)) = if mask = 0#64 then b else a :=
  ct_select_u64_and_or mask a b hm

-- 22. ct_select_u64_xor
example (mask a b : BitVec 64) (hm : mask = 0#64 ∨ mask = 0xFFFFFFFFFFFFFFFF#64) :
    (b ^^^ (mask &&& (a ^^^ b))) = if mask = 0#64 then b else a :=
  ct_select_u64_xor mask a b hm

-- 23. ct_select_u64_forms_equiv
example (mask a b : BitVec 64) (hm : mask = 0#64 ∨ mask = 0xFFFFFFFFFFFFFFFF#64) :
    (b ^^^ (mask &&& (a ^^^ b))) = ((a &&& mask) ||| (b &&& ~~~mask)) :=
  ct_select_u64_forms_equiv mask a b hm

-- 24. u64_add_carry_iff_ge_pow64
example (x y : BitVec 64) :
    (x + y < x) ↔ (x.toNat + y.toNat ≥ 2 ^ 64) :=
  u64_add_carry_iff_ge_pow64 x y

-- 25. u64_add_carry_bv
example (x y : BitVec 64) :
    (x + y < x) ↔ ((x.zeroExtend 65 + y.zeroExtend 65).getLsbD 64 = true) :=
  u64_add_carry_bv x y

-- 26. sbb_borrow_bit_u64_exact
example (a b : BitVec 64) :
    (((~~~a &&& b) ||| ((~~~a ||| b) &&& (a - b))) >>> 63) =
      if a < b then 1#64 else 0#64 :=
  sbb_borrow_bit_u64_exact a b

-- 27. adc_carry_bit_u64_exact
example (a b : BitVec 64) :
    (((a &&& b) ||| ((a ||| b) &&& ~~~(a + b))) >>> 63) =
      if (a + b) < a then 1#64 else 0#64 :=
  adc_carry_bit_u64_exact a b

-- 28. fe9_is_zero_mask_u64_exact
example (d : BitVec 64) :
    (0#64 - (1#64 ^^^ ((d ||| (0#64 - d)) >>> 63))) =
      if d = 0#64 then 0xFFFFFFFFFFFFFFFF#64 else 0#64 :=
  fe9_is_zero_mask_u64_exact d

-- 29. silverfire_adc_u64_exact
example (a b carry_in : BitVec 64) :
    let cin : BitVec 64 := carry_in &&& 1#64
    let mask32 : BitVec 64 := 0xFFFFFFFF#64
    let lo_sum : BitVec 64 := (a &&& mask32) + (b &&& mask32) + cin
    let hi_sum : BitVec 64 := (a >>> 32) + (b >>> 32) + (lo_sum >>> 32)
    let value : BitVec 64 := ((hi_sum &&& mask32) <<< 32) ||| (lo_sum &&& mask32)
    let carry : BitVec 64 := hi_sum >>> 32
    ((0#64 ++ a) + (0#64 ++ b) + (0#64 ++ cin) =
      (0#64 ++ value) + ((0#64 ++ carry) <<< 64)) ∧
    (carry = 0#64 ∨ carry = 1#64) :=
  silverfire_adc_u64_exact a b carry_in

-- 30. silverfire_fe9_limb29_no_overflow
example (a b : BitVec 64) (ha : a < (1#64 <<< 29)) (hb : b < (1#64 <<< 29)) :
    let prod : BitVec 64 := a * b
    let sum9 : BitVec 66 := 9#66 * (0#2 ++ prod)
    (prod.toNat = a.toNat * b.toNat) ∧
    (prod < (1#64 <<< 58)) ∧
    (sum9 < (1#66 <<< 64)) :=
  silverfire_fe9_limb29_no_overflow a b ha hb

-- 31. ciosPass_spec
example (ai b m m0inv32 : Nat) (st : CiosState)
    (hai : ai < W32) (hb : b < m) (hm_pos : 0 < m) (hm_lt : m < R)
    (hinv : (m0inv32 * m + 1) % W32 = 0)
    (hst_b : st.limbsBounded) (hst_v : st.val < 2 * m) :
    let st' := ciosPass ai b m m0inv32 st
    let u0 := (st.t0 + ai * word32 b 0) % W32
    let q := (u0 * m0inv32) % W32
    st'.val * W32 = st.val + ai * b + q * m ∧
    st'.val < 2 * m ∧
    st'.limbsBounded ∧
    ciosPassNoOverflow ai b m m0inv32 st :=
  ciosPass_spec ai b m m0inv32 st hai hb hm_pos hm_lt hinv hst_b hst_v

-- 32. ciosMul_sound
example (a b m m0inv32 : Nat)
    (ha : a < m) (hb : b < m) (hm_pos : 0 < m) (hm_lt : m < R)
    (hinv : (m0inv32 * m + 1) % W32 = 0) :
    let st := ciosLoop a b m m0inv32
    let borrow := if st.loVal < m then 1 else 0
    let mask : BitVec 64 := 0#64 - BitVec.ofNat 64 (st.t8 ||| (1 ^^^ borrow))
    st.val < 2 * m ∧
    st.t8 ≤ 1 ∧
    (mask = 0#64 ∨ mask = 0xFFFFFFFFFFFFFFFF#64) ∧
    ciosMul a b m m0inv32 < m ∧
    (ciosMul a b m m0inv32 * R) % m = (a * b) % m :=
  ciosMul_sound a b m m0inv32 ha hb hm_pos hm_lt hinv

-- 33. ciosMul_p_k1_sound
example (a b : Nat) (ha : a < p_k1) (hb : b < p_k1) :
    (ciosLoop a b p_k1 PK1_N0_INV32).val < 2 * p_k1 ∧
    (ciosLoop a b p_k1 PK1_N0_INV32).t8 ≤ 1 ∧
    ciosMul a b p_k1 PK1_N0_INV32 < p_k1 ∧
    (ciosMul a b p_k1 PK1_N0_INV32 * R) % p_k1 = (a * b) % p_k1 :=
  ciosMul_p_k1_sound a b ha hb

-- 34. ciosMul_n_k1_sound
example (a b : Nat) (ha : a < n_k1) (hb : b < n_k1) :
    (ciosLoop a b n_k1 NK1_N0_INV32).val < 2 * n_k1 ∧
    (ciosLoop a b n_k1 NK1_N0_INV32).t8 ≤ 1 ∧
    ciosMul a b n_k1 NK1_N0_INV32 < n_k1 ∧
    (ciosMul a b n_k1 NK1_N0_INV32 * R) % n_k1 = (a * b) % n_k1 :=
  ciosMul_n_k1_sound a b ha hb

-- 35. ciosMul_p_256_sound
example (a b : Nat) (ha : a < p_256) (hb : b < p_256) :
    (ciosLoop a b p_256 (P256_N0_INV % W32)).val < 2 * p_256 ∧
    (ciosLoop a b p_256 (P256_N0_INV % W32)).t8 ≤ 1 ∧
    ciosMul a b p_256 (P256_N0_INV % W32) < p_256 ∧
    (ciosMul a b p_256 (P256_N0_INV % W32) * R) % p_256 = (a * b) % p_256 :=
  ciosMul_p_256_sound a b ha hb

-- 36. ciosMul_n_256_sound
example (a b : Nat) (ha : a < n_256) (hb : b < n_256) :
    (ciosLoop a b n_256 (N256_N0_INV % W32)).val < 2 * n_256 ∧
    (ciosLoop a b n_256 (N256_N0_INV % W32)).t8 ≤ 1 ∧
    ciosMul a b n_256 (N256_N0_INV % W32) < n_256 ∧
    (ciosMul a b n_256 (N256_N0_INV % W32) * R) % n_256 = (a * b) % n_256 :=
  ciosMul_n_256_sound a b ha hb

-- 37. ciosMul_drop_t8_fails
example :
    let a := p_256 - 1
    let b := p_256 - 2
    let inv32 := P256_N0_INV % W32
    a < p_256 ∧ b < p_256 ∧
    (ciosLoop a b p_256 inv32).t8 = 1 ∧
    (ciosMul a b p_256 inv32 * R) % p_256 = (a * b) % p_256 ∧
    (ciosMulDropT8 a b p_256 inv32 * R) % p_256 ≠ (a * b) % p_256 :=
  ciosMul_drop_t8_fails

-- 38. fe9_secp_reduce_d17_sound
example
    (d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16 : Nat)
    (hval_lt : d17Val d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16 < 2 ^ 512) :
    let out := fe9SecpReduceD17 d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16
    fe9CanonLimbs out ∧
    fe9TupleVal out < p_k1 ∧
    fe9TupleVal out = d17Val d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16 % p_k1 :=
  fe9_secp_reduce_d17_sound d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16 hval_lt

-- 39. fe9_secp_reduce_d17_mutate_31264_fails
example :
    let v := d17Val 0 0 0 0 0 0 0 0 0 1 0 0 0 0 0 0 0
    fe9TupleVal (fe9SecpReduceD17 0 0 0 0 0 0 0 0 0 1 0 0 0 0 0 0 0) = v % p_k1 ∧
    fe9TupleVal (fe9SecpReduceD17WithC 31265 0 0 0 0 0 0 0 0 0 1 0 0 0 0 0 0 0) ≠ v % p_k1 :=
  fe9_secp_reduce_d17_mutate_31264_fails

-- 40. fe9_p256_unpack_18x29_to_16x32_exact
example
    (t0 t1 t2 t3 t4 t5 t6 t7 t8 t9 t10 t11 t12 t13 t14 t15 t16 t17 : Nat)
    (ht0 : t0 < B29) (ht1 : t1 < B29) (ht2 : t2 < B29) (ht3 : t3 < B29)
    (ht4 : t4 < B29) (ht5 : t5 < B29) (ht6 : t6 < B29) (ht7 : t7 < B29)
    (ht8 : t8 < B29) (ht9 : t9 < B29) (ht10 : t10 < B29) (ht11 : t11 < B29)
    (ht12 : t12 < B29) (ht13 : t13 < B29) (ht14 : t14 < B29) (ht15 : t15 < B29)
    (ht16 : t16 < B29) (ht17 : t17 < 2 ^ 19) :
    let (c0, c1, c2, c3, c4, c5, c6, c7, c8, c9, c10, c11, c12, c13, c14, c15) :=
      fe9P256Unpack18x29To16x32 t0 t1 t2 t3 t4 t5 t6 t7 t8 t9 t10 t11 t12 t13 t14 t15 t16 t17
    (c0 < W32 ∧ c1 < W32 ∧ c2 < W32 ∧ c3 < W32 ∧ c4 < W32 ∧ c5 < W32 ∧ c6 < W32 ∧ c7 < W32 ∧
     c8 < W32 ∧ c9 < W32 ∧ c10 < W32 ∧ c11 < W32 ∧ c12 < W32 ∧ c13 < W32 ∧ c14 < W32 ∧ c15 < W32) ∧
    (c0 + c1 * W32 + c2 * W32 ^ 2 + c3 * W32 ^ 3 + c4 * W32 ^ 4 + c5 * W32 ^ 5 +
     c6 * W32 ^ 6 + c7 * W32 ^ 7 + c8 * W32 ^ 8 + c9 * W32 ^ 9 + c10 * W32 ^ 10 +
     c11 * W32 ^ 11 + c12 * W32 ^ 12 + c13 * W32 ^ 13 + c14 * W32 ^ 14 + c15 * W32 ^ 15 =
     t0 + t1 * B29 + t2 * B29 ^ 2 + t3 * B29 ^ 3 + t4 * B29 ^ 4 + t5 * B29 ^ 5 +
     t6 * B29 ^ 6 + t7 * B29 ^ 7 + t8 * B29 ^ 8 + t9 * B29 ^ 9 + t10 * B29 ^ 10 +
     t11 * B29 ^ 11 + t12 * B29 ^ 12 + t13 * B29 ^ 13 + t14 * B29 ^ 14 + t15 * B29 ^ 15 +
     t16 * B29 ^ 16 + t17 * B29 ^ 17) :=
  fe9_p256_unpack_18x29_to_16x32_exact t0 t1 t2 t3 t4 t5 t6 t7 t8 t9 t10 t11 t12 t13 t14 t15 t16 t17
    ht0 ht1 ht2 ht3 ht4 ht5 ht6 ht7 ht8 ht9 ht10 ht11 ht12 ht13 ht14 ht15 ht16 ht17

-- 41. fe9_p256_repack_8x32_to_9x29_exact
example (u0 u1 u2 u3 u4 u5 u6 u7 : Nat)
    (hu0 : u0 < W32) (hu1 : u1 < W32) (hu2 : u2 < W32) (hu3 : u3 < W32)
    (hu4 : u4 < W32) (hu5 : u5 < W32) (hu6 : u6 < W32) (hu7 : u7 < W32) :
    let out := fe9P256Repack8x32To9x29 u0 u1 u2 u3 u4 u5 u6 u7
    fe9CanonLimbs out ∧
    fe9TupleVal out = u0 + u1 * W32 + u2 * W32 ^ 2 + u3 * W32 ^ 3 +
      u4 * W32 ^ 4 + u5 * W32 ^ 5 + u6 * W32 ^ 6 + u7 * W32 ^ 7 :=
  fe9_p256_repack_8x32_to_9x29_exact u0 u1 u2 u3 u4 u5 u6 u7 hu0 hu1 hu2 hu3 hu4 hu5 hu6 hu7

-- 42. fe9_p256_solinas_stages345_sound
example
    (c0 c1 c2 c3 c4 c5 c6 c7 c8 c9 c10 c11 c12 c13 c14 c15 : Int)
    (hc0 : 0 ≤ c0 ∧ c0 < W32) (hc1 : 0 ≤ c1 ∧ c1 < W32)
    (hc2 : 0 ≤ c2 ∧ c2 < W32) (hc3 : 0 ≤ c3 ∧ c3 < W32)
    (hc4 : 0 ≤ c4 ∧ c4 < W32) (hc5 : 0 ≤ c5 ∧ c5 < W32)
    (hc6 : 0 ≤ c6 ∧ c6 < W32) (hc7 : 0 ≤ c7 ∧ c7 < W32)
    (hc8 : 0 ≤ c8 ∧ c8 < W32) (hc9 : 0 ≤ c9 ∧ c9 < W32)
    (hc10 : 0 ≤ c10 ∧ c10 < W32) (hc11 : 0 ≤ c11 ∧ c11 < W32)
    (hc12 : 0 ≤ c12 ∧ c12 < W32) (hc13 : 0 ≤ c13 ∧ c13 < W32)
    (hc14 : 0 ≤ c14 ∧ c14 < W32) (hc15 : 0 ≤ c15 ∧ c15 < W32) :
    let W : Int := W32
    let p : Int := p_256
    let raw := c0 + c1 * W + c2 * W ^ 2 + c3 * W ^ 3 + c4 * W ^ 4 + c5 * W ^ 5 +
               c6 * W ^ 6 + c7 * W ^ 7 + c8 * W ^ 8 + c9 * W ^ 9 + c10 * W ^ 10 +
               c11 * W ^ 11 + c12 * W ^ 12 + c13 * W ^ 13 + c14 * W ^ 14 + c15 * W ^ 15
    let (u0, u1, u2, u3, u4, u5, u6, u7, k, k2) :=
      fe9P256SolinasStages345WithCarries true
        c0 c1 c2 c3 c4 c5 c6 c7 c8 c9 c10 c11 c12 c13 c14 c15
    let uVal := u0 + u1 * W + u2 * W ^ 2 + u3 * W ^ 3 + u4 * W ^ 4 + u5 * W ^ 5 + u6 * W ^ 6 + u7 * W ^ 7
    (-4 ≤ k ∧ k ≤ 4) ∧
    (-1 ≤ k2 ∧ k2 ≤ 1) ∧
    (0 ≤ u0 ∧ u0 < W ∧ 0 ≤ u1 ∧ u1 < W ∧ 0 ≤ u2 ∧ u2 < W ∧ 0 ≤ u3 ∧ u3 < W ∧
     0 ≤ u4 ∧ u4 < W ∧ 0 ≤ u5 ∧ u5 < W ∧ 0 ≤ u6 ∧ u6 < W ∧ 0 ≤ u7 ∧ u7 < W) ∧
    (0 ≤ uVal ∧ uVal < p ∧ uVal = raw % p) :=
  fe9_p256_solinas_stages345_sound c0 c1 c2 c3 c4 c5 c6 c7 c8 c9 c10 c11 c12 c13 c14 c15
    hc0 hc1 hc2 hc3 hc4 hc5 hc6 hc7 hc8 hc9 hc10 hc11 hc12 hc13 hc14 hc15

-- 43. fe9_p256_reduce_d17_sound
example
    (d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16 : Nat)
    (hval_lt : d17Val d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16 < 2 ^ 512) :
    let out := fe9P256ReduceD17 d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16
    fe9CanonLimbs out ∧
    fe9TupleVal out < p_256 ∧
    fe9TupleVal out = d17Val d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16 % p_256 :=
  fe9_p256_reduce_d17_sound d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16 hval_lt

-- 44. fe9_p256_reduce_d17_mutate_add1_fails
example :
    let v := d17Val 0 0 0 0 0 0 536608768 2097151 0 0 0 536870910 31 0 0 0 0
    fe9TupleVal (fe9P256ReduceD17 0 0 0 0 0 0 536608768 2097151 0 0 0 536870910 31 0 0 0 0) =
      v % p_256 ∧
    fe9TupleVal (fe9P256ReduceD17WithAdd1 false 0 0 0 0 0 0 536608768 2097151 0 0 0 536870910 31 0 0 0 0) ≠
      v % p_256 :=
  fe9_p256_reduce_d17_mutate_add1_fails

end SilverfireFieldBVPins

/-! ==========================================================================
    Part 3: `WasmSigningAlgebra` Statement Pins (28 Audited Theorems)
    ========================================================================== -/

section WasmSigningAlgebraPins

open EcdsaAlgebra
open WasmSigningAlgebra

-- 1. secp256k1_n_prime
example : IsPrime secp256k1_n :=
  secp256k1_n_prime

-- 2. widened_384_scalar_bounds_secp256k1
example (k r1 : Nat)
    (hk_lo : 1 ≤ k) (hk_hi : k < secp256k1_n)
    (hr_lo : 1 ≤ r1) (hr_hi : r1 < 2 ^ 128) :
    secp256k1_n + 1 ≤ k + r1 * secp256k1_n ∧
    k + r1 * secp256k1_n ≤ 2 ^ 128 * secp256k1_n - 1 ∧
    k + r1 * secp256k1_n < 2 ^ 384 ∧
    (k + r1 * secp256k1_n) % secp256k1_n = k :=
  widened_384_scalar_bounds_secp256k1 k r1 hk_lo hk_hi hr_lo hr_hi

-- 3. natSmul_zero_pt
example {G : Type u} [Lean.Grind.AddCommGroup G] (k : Nat) :
    natSmul k (0 : G) = 0 :=
  natSmul_zero_pt k

-- 4. natSmul_add
example {G : Type u} [Lean.Grind.AddCommGroup G] (a b : Nat) (P : G) :
    natSmul (a + b) P = natSmul a P + natSmul b P :=
  natSmul_add a b P

-- 5. natSmul_mul
example {G : Type u} [Lean.Grind.AddCommGroup G] (a b : Nat) (P : G) :
    natSmul (a * b) P = natSmul a (natSmul b P) :=
  natSmul_mul a b P

-- 6. natSmul_neg_sub
example {G : Type u} [Lean.Grind.AddCommGroup G]
    (P : G) (n k : Nat) (hAnn : natSmul n P = 0) (hk : k ≤ n) :
    natSmul (n - k) P = -(natSmul k P) :=
  natSmul_neg_sub P n k hAnn hk

-- 7. scalar_blind_equality (WASM-SIGN-031)
example {G : Type u} [Lean.Grind.AddCommGroup G]
    (P : G) (n k r : Nat) (hAnn : n • P = 0) :
    (k + r * n) • P = k • P :=
  scalar_blind_equality P n k r hAnn

-- 8. scalar_blind_equality_witness_f79
example :
    G_curve_f79 ≠ (0 : CurvePtF79) ∧
    (67 : Nat) • G_curve_f79 = 0 ∧
    (10 + 42 * 67 : Nat) • G_curve_f79 = (10 : Nat) • G_curve_f79 :=
  scalar_blind_equality_witness_f79

-- 9. scalar_blind_equality_witness_secp256k1_n
example :
    let g : ZMod secp256k1_n := (1 : ZMod secp256k1_n)
    let k : Nat := 0x123456789ABCDEF
    let r : Nat := 2 ^ 127 + 12345
    g ≠ 0 ∧
    secp256k1_n • g = 0 ∧
    (k + r * secp256k1_n) • g = k • g :=
  scalar_blind_equality_witness_secp256k1_n

-- 10. scalar_blind_equality_drop_annihilates
example :
    ∃ (P : CurvePtF79) (n k r : Nat),
      n • P ≠ 0 ∧ (k + r * n) • P ≠ k • P :=
  scalar_blind_equality_drop_annihilates

-- 11. onCurveProj_implies_validProjective
example {F : Type u} [Lean.Grind.Field F]
    (a b : F) (P : HomogeneousPoint F) (hP : onCurveProj a b P) :
    validProjective P :=
  onCurveProj_implies_validProjective a b P hP

-- 12. projective_scale_equality (WASM-SIGN-032)
example {F : Type u} [Lean.Grind.Field F]
    (P : HomogeneousPoint F) (lambda : F)
    (hLam : lambda ≠ 0) (hValid : validProjective P) :
    projectivize P ≠ none ∧ projectivize (scaleHomogeneous lambda P) = projectivize P :=
  projective_scale_equality P lambda hLam hValid

-- 13. projective_scale_equality_witness_secp256k1
example :
    let lam : ZMod secp256k1_p := (0x123456789ABCDEF : ZMod secp256k1_p)
    let infP : HomogeneousPoint (ZMod secp256k1_p) := infPt
    lam ≠ 0 ∧
    validProjective G_secp256k1 ∧
    projectivize G_secp256k1 ≠ none ∧
    projectivize (scaleHomogeneous lam G_secp256k1) = projectivize G_secp256k1 ∧
    validProjective infP ∧
    projectivize infP = some .infinity ∧
    projectivize (scaleHomogeneous lam infP) = projectivize infP :=
  projective_scale_equality_witness_secp256k1

-- 14. projective_scale_drop_lambda_ne_zero
example :
    validProjective G_secp256k1 ∧
    projectivize G_secp256k1 ≠ none ∧
    projectivize (scaleHomogeneous (0 : ZMod secp256k1_p) G_secp256k1) = none ∧
    projectivize (scaleHomogeneous (0 : ZMod secp256k1_p) G_secp256k1) ≠ projectivize G_secp256k1 :=
  projective_scale_drop_lambda_ne_zero

-- 15. projective_scale_drop_valid_point
example :
    let P : HomogeneousPoint (ZMod secp256k1_p) := ⟨0, 0, 0⟩
    let lam : ZMod secp256k1_p := (7 : ZMod secp256k1_p)
    lam ≠ 0 ∧ ¬ validProjective P ∧ projectivize P = none :=
  projective_scale_drop_valid_point

-- 16. inverse_blind_equality (WASM-SIGN-033)
example {n : Nat} [Lean.Grind.Field (ZMod n)]
    (b k : ZMod n) (hb : b ≠ 0) (hk : k ≠ 0) :
    b * k ≠ 0 ∧ b * (b * k)⁻¹ = k⁻¹ :=
  inverse_blind_equality b k hb hk

-- 17. inverse_blind_equality_witness_n67_and_secp256k1
example :
    (let b : ZMod 67 := 19
     let k : ZMod 67 := 10
     b ≠ 0 ∧ k ≠ 0 ∧ b * k ≠ 0 ∧ b * (b * k)⁻¹ = k⁻¹) ∧
    (let b : ZMod secp256k1_n := (0x9876543210FEDCBA : ZMod secp256k1_n)
     let k : ZMod secp256k1_n := (0x3C3CFEDCBA987654 : ZMod secp256k1_n)
     b ≠ 0 ∧ k ≠ 0 ∧ b * k ≠ 0 ∧ b * (b * k)⁻¹ = k⁻¹) :=
  inverse_blind_equality_witness_n67_and_secp256k1

-- 18. inverse_blind_drop_b_ne_zero
example :
    ∃ (b k : ZMod 67),
      b = 0 ∧ k ≠ 0 ∧ b * k = 0 ∧ b * (b * k)⁻¹ ≠ k⁻¹ :=
  inverse_blind_drop_b_ne_zero

-- 19. inverse_blind_drop_k_ne_zero
example :
    ∃ (b k : ZMod 67),
      b ≠ 0 ∧ k = 0 ∧ b * k = 0 :=
  inverse_blind_drop_k_ne_zero

-- 20. masked_ecdsa_equation (WASM-SIGN-050)
example {n : Nat} [Lean.Grind.Field (ZMod n)]
    (b k z r d d0 d1 : ZMod n)
    (hb : b ≠ 0) (hk : k ≠ 0) (hShare : d0 + d1 = d) :
    b * k ≠ 0 ∧
    b * ((b * k)⁻¹ * (z + r * d0) + ((b * k)⁻¹ * r) * d1) = k⁻¹ * (z + r * d) :=
  masked_ecdsa_equation b k z r d d0 d1 hb hk hShare

-- 21. masked_ecdsa_equation_witness_zero_share
example :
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
     b * ((b * k)⁻¹ * (z + r * d0) + ((b * k)⁻¹ * r) * d1) = k⁻¹ * (z + r * d)) :=
  masked_ecdsa_equation_witness_zero_share

-- 22. masked_ecdsa_drop_share_sum
example :
    ∃ (b k z r d d0 d1 : ZMod 67),
      b ≠ 0 ∧ k ≠ 0 ∧ d0 + d1 ≠ d ∧
      b * ((b * k)⁻¹ * (z + r * d0) + ((b * k)⁻¹ * r) * d1) ≠ k⁻¹ * (z + r * d) :=
  masked_ecdsa_drop_share_sum

-- 23. masked_ecdsa_drop_b_ne_zero
example :
    ∃ (b k z r d d0 d1 : ZMod 67),
      b = 0 ∧ k ≠ 0 ∧ d0 + d1 = d ∧
      b * k = 0 ∧
      b * ((b * k)⁻¹ * (z + r * d0) + ((b * k)⁻¹ * r) * d1) ≠ k⁻¹ * (z + r * d) :=
  masked_ecdsa_drop_b_ne_zero

-- 24. masked_ecdsa_drop_k_ne_zero
example :
    ∃ (b k z r d d0 d1 : ZMod 67),
      b ≠ 0 ∧ k = 0 ∧ d0 + d1 = d ∧ b * k = 0 ∧
      b * ((b * k)⁻¹ * (z + r * d0) + ((b * k)⁻¹ * r) * d1) = 0 :=
  masked_ecdsa_drop_k_ne_zero

-- 25. masked_ecdsa_drop_unblind_mutant
example :
    ∃ (b k z r d d0 d1 : ZMod 67),
      b ≠ 0 ∧ k ≠ 0 ∧ d0 + d1 = d ∧
      ((b * k)⁻¹ * (z + r * d0) + ((b * k)⁻¹ * r) * d1) ≠ k⁻¹ * (z + r * d) :=
  masked_ecdsa_drop_unblind_mutant

-- 26. zmod_neg_flips_parity_odd_prime
example {p : Nat} (hp_ge : 3 ≤ p) (hp_odd : p % 2 = 1)
    (y : ZMod p) (hy_nz : y.val ≠ 0) :
    letI : Lean.Grind.CommRing (ZMod p) := ZMod.mkCommRing p (by omega)
    (-y).val % 2 ≠ y.val % 2 :=
  zmod_neg_flips_parity_odd_prime hp_ge hp_odd y hy_nz

-- 27. bip340_reduced_nonce_parity_invariance
example {G : Type u} [Lean.Grind.AddCommGroup G]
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
    (yCoord ((n - k) • basePt)).val % 2 ≠ (yCoord (k • basePt)).val % 2 :=
  bip340_reduced_nonce_parity_invariance hp_ge hp_odd xCoord yCoord hx_neg hy_neg
    basePt n k r hAnn hk_le hy_nz

-- 28. bip340_reduced_nonce_parity_witness_f79
example :
    let yCoord : CurvePtF79 → ZMod 79 := fun P => P.pt.Y
    (10 + 42 * 67 : Nat) • G_curve_f79 = (10 : Nat) • G_curve_f79 ∧
    (yCoord ((10 : Nat) • G_curve_f79)).val % 2 = 1 ∧
    CurvePtF79.xCoord ((67 - 10 : Nat) • G_curve_f79) = CurvePtF79.xCoord ((10 : Nat) • G_curve_f79) ∧
    (yCoord ((67 - 10 : Nat) • G_curve_f79)).val % 2 = 0 :=
  bip340_reduced_nonce_parity_witness_f79

end WasmSigningAlgebraPins

end SilverfireFieldBVStatements
