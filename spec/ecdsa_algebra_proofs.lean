import Std

/-!
  Selûne ECDSA Algebraic Soundness Proofs (`spec/ecdsa_algebra_proofs.lean`).

  Discharges the three Lean 4 algebraic proof obligations for Selûne ECDSA
  (`ECDSA-023`, `FM-Q4`, `ALG-Q2`, `ALG-F1`, `ALG-F4`) using Lean 4.35.0 core/Std
  (`Lean.Grind.Field`, `Lean.Grind.CommRing`, `Lean.Grind.AddCommGroup`, `grind`,
  `omega`, kernel `decide`) with ZERO `sorry` and ZERO custom axioms:

  - **L1 (`ecdsa_sign_verify_correct`):**
    Group-level ECDSA signing-verification correctness over an abstract
    commutative scalar field and prime-order group module, instantiated with a
    concrete inhabited witness over `ZMod 67` (toy curve `E(F_79)` order `n = 67`)
    and premise-drop refutation witnesses for `s ≠ 0` and `r ≠ 0`.
  - **L2 (`ecdsa_malleability_equiv`, `strict_low_s_exclusive`):**
    Algebraic malleability equivalence `(r, s) ↔ (r, -s)` of the verification
    equation (kept strictly separate from profile admission per `FM-Q4`), plus
    mutual exclusivity of `StrictLowS` (`1 ≤ s ≤ (n - 1) / 2`) for any odd `n ≥ 3`.
  - **L3 (`rcb_a0_complete_add`, `rcb_a0_double`, `rcb_am3_complete_add`,
    `rcb_am3_double`, `rcb_mixed_add_finite_q`):**
    Unconditional complete homogeneous projective elliptic curve addition and
    doubling for Renes–Costello–Batina Algorithms 7, 8, 9 (`a = 0`) and
    Algorithms 4, 5, 6 (`a = -3`): projective curve closure `onCurveProj`
    strictly excluding the degenerate origin `(0, 0, 0)`, identity laws,
    inverse law (via unified 4-torsion → 2-torsion contradiction), doubling
    consistency, unconditional affine chord-and-tangent agreement proving
    `R.Z ≠ 0` directly (zero circular output-`Z` hypothesis), projective scaling
    invariance, explicit finite-`Q` (`Z₂ = 1`) mixed-add precondition (+ failure
    witness at `Q = 𝒪`), inhabited witnesses over `ZMod 79`, and unconditional
    real-curve instantiations over `secp256k1` (`p = 2^256 - 2^32 - 977`,
    `a = 0, b = 7`) and `NIST P-256` (`p = 2^256 - 2^224 + 2^192 + 2^96 - 1`,
    `a = -3, b = p256_b`) with kernel-verified Pocklington/Morrison primality
    certificates, `NoTwoTorsion` certificates, and production generator witnesses.
-/

namespace EcdsaAlgebra

/-! ==========================================================================
    Section 0: Basic Field Helpers
    ========================================================================== -/

theorem field_mul_ne_zero {F : Type u} [Lean.Grind.Field F] {u v : F}
    (hu : u ≠ 0) (hv : v ≠ 0) : u * v ≠ 0 := by
  intro h
  have h1 : u⁻¹ * (u * v) = 0 := by rw [h]; grind
  grind

theorem field_pow_ne_zero {F : Type u} [Lean.Grind.Field F] {u : F}
    (hu : u ≠ 0) : ∀ n : Nat, u ^ n ≠ 0
  | 0 => by
    have h0 : u ^ 0 = 1 := Lean.Grind.Semiring.pow_zero u
    rw [h0]
    exact Ne.symm Lean.Grind.Field.zero_ne_one
  | n + 1 => by
    have hs : u ^ (n + 1) = u ^ n * u := Lean.Grind.Semiring.pow_succ u n
    rw [hs]
    exact field_mul_ne_zero (field_pow_ne_zero hu n) hu

theorem field_eq_zero_of_pow_three_eq_zero {F : Type u} [Lean.Grind.Field F]
    {u : F} (h : u ^ 3 = 0) : u = 0 := by
  by_cases hu : u = 0
  · exact hu
  · exfalso
    exact field_pow_ne_zero hu 3 h

theorem field_inv_neg {F : Type u} [Lean.Grind.Field F] {s : F} (hs : s ≠ 0) :
    (-s)⁻¹ = -(s⁻¹) := by
  have hns : -s ≠ 0 := by
    intro h
    have : s = 0 := by grind
    exact hs this
  have h1 : (-s) * (-s)⁻¹ = 1 := Lean.Grind.Field.mul_inv_cancel hns
  have h2 : s * s⁻¹ = 1 := Lean.Grind.Field.mul_inv_cancel hs
  have h3 : (-s) * (-(s⁻¹)) = 1 := by grind
  have h4 : (-s)⁻¹ * ((-s) * (-s)⁻¹) = (-s)⁻¹ * ((-s) * (-(s⁻¹))) := by rw [h1, h3]
  grind

theorem field_scale_ratio {F : Type u} [Lean.Grind.Field F] {c X Z : F}
    (hc : c ≠ 0) (hZ : Z ≠ 0) : (c * X) * (c * Z)⁻¹ = X * Z⁻¹ := by
  have hcZ : c * Z ≠ 0 := field_mul_ne_zero hc hZ
  have h1 : (c * Z) * (c * Z)⁻¹ = 1 := Lean.Grind.Field.mul_inv_cancel hcZ
  have h2 : c * c⁻¹ = 1 := Lean.Grind.Field.mul_inv_cancel hc
  have h3 : Z * Z⁻¹ = 1 := Lean.Grind.Field.mul_inv_cancel hZ
  have hinv : (c * Z)⁻¹ = c⁻¹ * Z⁻¹ := by
    have ha : (c * Z) * (c⁻¹ * Z⁻¹) = 1 := by grind
    have hb : (c * Z)⁻¹ * ((c * Z) * (c * Z)⁻¹) = (c * Z)⁻¹ * ((c * Z) * (c⁻¹ * Z⁻¹)) := by
      rw [h1, ha]
    grind
  rw [hinv]
  grind

/-! ==========================================================================
    Section 1: Concrete Prime Fields `ZMod p` (for `n = 67` and `p = 79`)
    ========================================================================== -/

/-- Canonical residues modulo `p`, represented as `val < p`. -/
structure ZMod (p : Nat) where
  val : Nat
  isLt : val < p
  deriving DecidableEq, Repr

namespace ZMod

theorem ext {p : Nat} {a b : ZMod p} (h : a.val = b.val) : a = b := by
  cases a; cases b; cases h; rfl

/-- Universal quantification over `ZMod p` is decidable (kernel `decide`, zero custom axioms). -/
instance instDecidableForall (p : Nat) (P : ZMod p → Prop) [∀ x, Decidable (P x)] :
    Decidable (∀ x : ZMod p, P x) :=
  match Nat.decidableBallLT p (fun n hn => P ⟨n, hn⟩) with
  | isTrue h => isTrue (fun ⟨n, hn⟩ => h n hn)
  | isFalse h => isFalse (fun hAll => h (fun n hn => hAll ⟨n, hn⟩))

def ofNat' (p : Nat) (hp : 0 < p) (n : Nat) : ZMod p :=
  ⟨n % p, Nat.mod_lt n hp⟩

def add {p : Nat} (hp : 0 < p) (a b : ZMod p) : ZMod p :=
  ⟨(a.val + b.val) % p, Nat.mod_lt _ hp⟩

def mul {p : Nat} (hp : 0 < p) (a b : ZMod p) : ZMod p :=
  ⟨(a.val * b.val) % p, Nat.mod_lt _ hp⟩

def neg {p : Nat} (hp : 0 < p) (a : ZMod p) : ZMod p :=
  ⟨(p - a.val % p) % p, Nat.mod_lt _ hp⟩

def sub {p : Nat} (hp : 0 < p) (a b : ZMod p) : ZMod p :=
  add hp a (neg hp b)

def npow {p : Nat} (hp : 0 < p) (a : ZMod p) : Nat → ZMod p
  | 0 => ofNat' p hp 1
  | n + 1 => mul hp (npow hp a n) a

def ofInt' (p : Nat) (hp : 0 < p) : Int → ZMod p
  | Int.ofNat n => ofNat' p hp n
  | Int.negSucc n => neg hp (ofNat' p hp (n + 1))

def powModAux (p : Nat) (base : Nat) : Nat → Nat → Nat
  | 0, acc => acc % p
  | e + 1, acc => powModAux p base e ((acc * base) % p)

/-- Modular exponentiation by repeated squaring (bounded by bit-length fuel). -/
def fastPow (p : Nat) (base : Nat) (exp : Nat) : Nat :=
  let rec loop (fuel : Nat) (b e acc : Nat) : Nat :=
    match fuel with
    | 0 => acc % p
    | f + 1 =>
      if e == 0 then acc % p
      else
        let acc' := if e % 2 == 1 then (acc * b) % p else acc
        loop f ((b * b) % p) (e / 2) acc'
  loop 64 (base % p) exp (1 % p)

def invFermat {p : Nat} (hp : 0 < p) (a : ZMod p) : ZMod p :=
  if a.val == 0 then ⟨0, hp⟩
  else ⟨fastPow p a.val (p - 2) % p, Nat.mod_lt _ hp⟩

def zpow {p : Nat} (hp : 0 < p) (invFn : ZMod p → ZMod p) (a : ZMod p) : Int → ZMod p
  | Int.ofNat n => npow hp a n
  | Int.negSucc n => invFn (npow hp a (n + 1))

/-- Build `Lean.Grind.CommRing (ZMod p)` for any modulus `p ≥ 2`. -/
@[instance_reducible]
def mkCommRing (p : Nat) (hp2 : 2 ≤ p) : Lean.Grind.CommRing (ZMod p) :=
  have hp : 0 < p := by omega
  let instAdd : Add (ZMod p) := ⟨add hp⟩
  let instMul : Mul (ZMod p) := ⟨mul hp⟩
  let instNatCast : NatCast (ZMod p) := ⟨ofNat' p hp⟩
  let instOfNat : ∀ n : Nat, OfNat (ZMod p) n := fun n => ⟨ofNat' p hp n⟩
  let instNSMul : SMul Nat (ZMod p) := ⟨fun n a => mul hp (ofNat' p hp n) a⟩
  let instNPow : HPow (ZMod p) Nat (ZMod p) := ⟨npow hp⟩
  let instNeg : Neg (ZMod p) := ⟨neg hp⟩
  let instSub : Sub (ZMod p) := ⟨sub hp⟩
  let instIntCast : IntCast (ZMod p) := ⟨ofInt' p hp⟩
  let instZSMul : SMul Int (ZMod p) := ⟨fun i a => mul hp (ofInt' p hp i) a⟩
  have hModLt : ∀ a : ZMod p, a.val % p = a.val := fun a => Nat.mod_eq_of_lt a.isLt
  let instSemiring : Lean.Grind.Semiring (ZMod p) := {
    toAdd := instAdd
    toMul := instMul
    natCast := instNatCast
    ofNat := instOfNat
    nsmul := instNSMul
    npow := instNPow
    add_zero := fun a => by
      apply ext; change (a.val + 0 % p) % p = a.val
      simp [Nat.zero_mod, hModLt]
    add_comm := fun a b => by
      apply ext; change (a.val + b.val) % p = (b.val + a.val) % p
      rw [Nat.add_comm]
    add_assoc := fun a b c => by
      apply ext
      change ((a.val + b.val) % p + c.val) % p = (a.val + (b.val + c.val) % p) % p
      rw [Nat.mod_add_mod, Nat.add_mod_mod, Nat.add_assoc]
    mul_assoc := fun a b c => by
      apply ext
      change ((a.val * b.val) % p * c.val) % p = (a.val * ((b.val * c.val) % p)) % p
      rw [Nat.mod_mul_mod, Nat.mul_mod_mod, Nat.mul_assoc]
    mul_one := fun a => by
      apply ext; change (a.val * (1 % p)) % p = a.val
      have h1 : 1 % p = 1 := Nat.mod_eq_of_lt (by omega)
      rw [h1, Nat.mul_one, hModLt]
    one_mul := fun a => by
      apply ext; change ((1 % p) * a.val) % p = a.val
      have h1 : 1 % p = 1 := Nat.mod_eq_of_lt (by omega)
      rw [h1, Nat.one_mul, hModLt]
    left_distrib := fun a b c => by
      apply ext
      change (a.val * ((b.val + c.val) % p)) % p = ((a.val * b.val) % p + (a.val * c.val) % p) % p
      rw [Nat.mul_mod_mod, Nat.add_mod, Nat.mod_mod, Nat.mod_mod, ← Nat.add_mod, Nat.mul_add]
    right_distrib := fun a b c => by
      apply ext
      change (((a.val + b.val) % p) * c.val) % p = ((a.val * c.val) % p + (b.val * c.val) % p) % p
      rw [Nat.mod_mul_mod, Nat.add_mod, Nat.mod_mod, Nat.mod_mod, ← Nat.add_mod, Nat.add_mul]
    zero_mul := fun a => by
      apply ext; change ((0 % p) * a.val) % p = 0 % p
      simp [Nat.zero_mod]
    mul_zero := fun a => by
      apply ext; change (a.val * (0 % p)) % p = 0 % p
      simp [Nat.zero_mod]
    pow_zero := fun _ => rfl
    pow_succ := fun _ _ => rfl
    ofNat_succ := fun n => by
      apply ext
      change (n + 1) % p = (n % p + 1 % p) % p
      rw [Nat.add_mod]
    ofNat_eq_natCast := fun _ => rfl
    nsmul_eq_natCast_mul := fun _ _ => rfl
  }
  have hNegAdd : ∀ a : ZMod p, neg hp a + a = ofNat' p hp 0 := fun a => by
    apply ext
    change ((p - a.val % p) % p + a.val) % p = 0 % p
    rw [hModLt a, Nat.mod_add_mod]
    have hle : a.val ≤ p := Nat.le_of_lt a.isLt
    rw [Nat.sub_add_cancel hle, Nat.mod_self, Nat.zero_mod]
  have hNegZero : neg hp (ofNat' p hp 0) = ofNat' p hp 0 := by
    apply ext
    change (p - (0 % p) % p) % p = 0 % p
    simp [Nat.zero_mod, Nat.mod_self]
  have hNegNeg : ∀ a : ZMod p, neg hp (neg hp a) = a := fun a => by
    apply ext
    change (p - ((p - a.val % p) % p) % p) % p = a.val
    rw [hModLt a]
    have hlt_a : a.val < p := a.isLt
    by_cases h0 : a.val = 0
    · simp [h0, Nat.mod_self, Nat.zero_mod]
    · have hlt : p - a.val < p := by omega
      rw [Nat.mod_eq_of_lt hlt, Nat.mod_eq_of_lt hlt]
      have hsub : p - (p - a.val) = a.val := by omega
      rw [hsub, hModLt a]
  have hAddComm : ∀ x y : ZMod p, add hp x y = add hp y x := instSemiring.add_comm
  have hAddAssoc : ∀ x y z : ZMod p, add hp (add hp x y) z = add hp x (add hp y z) := instSemiring.add_assoc
  have hAddZero : ∀ x : ZMod p, add hp x (ofNat' p hp 0) = x := instSemiring.add_zero
  have hRightDistrib : ∀ x y z : ZMod p, mul hp (add hp x y) z = add hp (mul hp x z) (mul hp y z) :=
    instSemiring.right_distrib
  have hZeroMul : ∀ x : ZMod p, mul hp (ofNat' p hp 0) x = ofNat' p hp 0 := instSemiring.zero_mul
  have hNegMul : ∀ a b : ZMod p, mul hp (neg hp a) b = neg hp (mul hp a b) := fun a b => by
    have hL : add hp (mul hp (neg hp a) b) (mul hp a b) = ofNat' p hp 0 := by
      rw [← hRightDistrib (neg hp a) a b]
      have hna : add hp (neg hp a) a = ofNat' p hp 0 := hNegAdd a
      rw [hna]
      exact hZeroMul b
    have hR : add hp (neg hp (mul hp a b)) (mul hp a b) = ofNat' p hp 0 := hNegAdd (mul hp a b)
    have hCancel : ∀ x y z : ZMod p, add hp x z = ofNat' p hp 0 → add hp y z = ofNat' p hp 0 → x = y := by
      intro x y z hx hy
      have h1 : add hp (add hp x z) (neg hp z) = add hp (add hp y z) (neg hp z) := by rw [hx, hy]
      have h2 : add hp x (add hp z (neg hp z)) = add hp y (add hp z (neg hp z)) := by
        rw [← hAddAssoc, ← hAddAssoc]; exact h1
      have hz : add hp z (neg hp z) = ofNat' p hp 0 := by
        rw [hAddComm]; exact hNegAdd z
      rw [hz, hAddZero, hAddZero] at h2
      exact h2
    exact hCancel _ _ _ hL hR
  have hIntNeg : ∀ i : Int, ofInt' p hp (-i) = neg hp (ofInt' p hp i) := fun i => by
    cases i with
    | ofNat n =>
      cases n with
      | zero => exact hNegZero.symm
      | succ k => rfl
    | negSucc k =>
      change ofInt' p hp (Int.ofNat (k + 1)) = neg hp (neg hp (ofNat' p hp (k + 1)))
      exact (hNegNeg (ofNat' p hp (k + 1))).symm
  let instRing : Lean.Grind.Ring (ZMod p) := {
    toSemiring := instSemiring
    toNeg := instNeg
    toSub := instSub
    intCast := instIntCast
    zsmul := instZSMul
    neg_add_cancel := hNegAdd
    sub_eq_add_neg := fun _ _ => rfl
    neg_zsmul := fun i a => by
      change mul hp (ofInt' p hp (-i)) a = neg hp (mul hp (ofInt' p hp i) a)
      rw [hIntNeg i, hNegMul]
    zsmul_natCast_eq_nsmul := fun _ _ => rfl
    intCast_ofNat := fun _ => rfl
    intCast_neg := hIntNeg
  }
  {
    toRing := instRing
    mul_comm := fun a b => by
      apply ext; change (a.val * b.val) % p = (b.val * a.val) % p
      rw [Nat.mul_comm]
  }

/-- Build `Lean.Grind.Field (ZMod p)` given any inverse function satisfying `inv 0 = 0` and
    `a * inv a = 1` for `a ≠ 0`. -/
@[instance_reducible]
def mkFieldWithInv (p : Nat) (hp2 : 2 ≤ p)
    (invFn : ZMod p → ZMod p)
    (hInvZero0 : invFn ⟨0, by omega⟩ = ⟨0, by omega⟩)
    (hInv : ∀ a : ZMod p, a ≠ ⟨0, by omega⟩ →
      ((a.val * (invFn a).val) % p) = 1) :
    Lean.Grind.Field (ZMod p) :=
  have hp : 0 < p := by omega
  let instCR := mkCommRing p hp2
  let instInv : Inv (ZMod p) := ⟨invFn⟩
  let instDiv : Div (ZMod p) := ⟨fun a b => mul hp a (invFn b)⟩
  let instZPow : HPow (ZMod p) Int (ZMod p) := ⟨zpow hp invFn⟩
  have hInvZero : invFn (ofNat' p hp 0) = ofNat' p hp 0 := by
    have h0 : ofNat' p hp 0 = ⟨0, hp⟩ := by apply ext; change 0 % p = 0; simp [Nat.zero_mod]
    rw [h0]; exact hInvZero0
  have hMulInv : ∀ {a : ZMod p}, a ≠ ofNat' p hp 0 → mul hp a (invFn a) = ofNat' p hp 1 := by
    intro a ha
    have ha0 : a ≠ ⟨0, hp⟩ := by
      intro h; apply ha; apply ext
      have : a.val = 0 := congrArg ZMod.val h
      change a.val = 0 % p; rw [this, Nat.zero_mod]
    apply ext
    change (a.val * (invFn a).val) % p = 1 % p
    rw [hInv a ha0, Nat.mod_eq_of_lt (by omega)]
  have hInvOne : invFn (ofNat' p hp 1) = ofNat' p hp 1 := by
    have h1ne : ofNat' p hp 1 ≠ ofNat' p hp 0 := by
      intro h
      have hv := congrArg ZMod.val h
      change 1 % p = 0 % p at hv
      rw [Nat.mod_eq_of_lt (by omega), Nat.zero_mod] at hv
      omega
    have hm := hMulInv h1ne
    have hl := instCR.toRing.toSemiring.one_mul (invFn (ofNat' p hp 1))
    exact hl.symm.trans hm
  have hInvInv : ∀ a : ZMod p, invFn (invFn a) = a := by
    intro a
    by_cases ha : a = ofNat' p hp 0
    · rw [ha, hInvZero, hInvZero]
    · have hia_ne : invFn a ≠ ofNat' p hp 0 := by
        intro h
        have h1 := hMulInv ha
        rw [h] at h1
        have h0 := instCR.toRing.toSemiring.mul_zero a
        have hEq : ofNat' p hp 0 = ofNat' p hp 1 := h0.symm.trans h1
        have hv := congrArg ZMod.val hEq
        change 0 % p = 1 % p at hv
        rw [Nat.zero_mod, Nat.mod_eq_of_lt (by omega)] at hv
        omega
      have h1 := hMulInv ha
      have h2 := hMulInv hia_ne
      have hMulComm : ∀ x y : ZMod p, mul hp x y = mul hp y x := instCR.mul_comm
      have hMulAssoc : ∀ x y z : ZMod p, mul hp (mul hp x y) z = mul hp x (mul hp y z) :=
        instCR.toRing.toSemiring.mul_assoc
      have hMulOne : ∀ x : ZMod p, mul hp x (ofNat' p hp 1) = x := instCR.toRing.toSemiring.mul_one
      have hOneMul : ∀ x : ZMod p, mul hp (ofNat' p hp 1) x = x := instCR.toRing.toSemiring.one_mul
      have h3 : mul hp (invFn (invFn a)) (mul hp (invFn a) a) =
          mul hp (mul hp (invFn (invFn a)) (invFn a)) a :=
        (hMulAssoc _ _ _).symm
      have hComm1 : mul hp (invFn a) a = ofNat' p hp 1 := by
        rw [hMulComm]; exact h1
      have hComm2 : mul hp (invFn (invFn a)) (invFn a) = ofNat' p hp 1 := by
        rw [hMulComm]; exact h2
      rw [hComm1, hComm2, hMulOne, hOneMul] at h3
      exact h3
  {
    toCommRing := instCR
    toInv := instInv
    toDiv := instDiv
    zpow := instZPow
    div_eq_mul_inv := fun _ _ => rfl
    zero_ne_one := by
      intro h
      have hv := congrArg ZMod.val h
      change 0 % p = 1 % p at hv
      rw [Nat.zero_mod, Nat.mod_eq_of_lt (by omega)] at hv
      omega
    inv_zero := hInvZero
    mul_inv_cancel := hMulInv
    zpow_zero := fun _ => rfl
    zpow_succ := fun _ _ => rfl
    zpow_neg := fun a i => by
      cases i with
      | ofNat n =>
        cases n with
        | zero =>
          change ofNat' p hp 1 = invFn (ofNat' p hp 1)
          exact hInvOne.symm
        | succ k => rfl
      | negSucc k =>
        change npow hp a (k + 1) = invFn (invFn (npow hp a (k + 1)))
        exact (hInvInv (npow hp a (k + 1))).symm
  }

/-- Build `Lean.Grind.Field (ZMod p)` given kernel-verified Fermat inverse cancellation. -/
@[instance_reducible]
def mkField (p : Nat) (hp2 : 2 ≤ p)
    (hInv : ∀ a : ZMod p, a ≠ ⟨0, by omega⟩ →
      ((a.val * (invFermat (by omega : 0 < p) a).val) % p) = 1) :
    Lean.Grind.Field (ZMod p) :=
  mkFieldWithInv p hp2 (invFermat (by omega : 0 < p)) (by simp [invFermat]) hInv

/-- Build `Lean.Grind.AddCommGroup (ZMod p)` from `CommRing (ZMod p)`. -/
@[instance_reducible]
def mkAddCommGroup (p : Nat) (hp2 : 2 ≤ p) : Lean.Grind.AddCommGroup (ZMod p) :=
  let cr := mkCommRing p hp2
  {
    zero := (0 : ZMod p)
    add := cr.toRing.toSemiring.toAdd.add
    add_zero := cr.toRing.toSemiring.add_zero
    add_comm := cr.toRing.toSemiring.add_comm
    add_assoc := cr.toRing.toSemiring.add_assoc
    neg := cr.toRing.toNeg.neg
    sub := cr.toRing.toSub.sub
    neg_add_cancel := cr.toRing.neg_add_cancel
    sub_eq_add_neg := cr.toRing.sub_eq_add_neg
  }

end ZMod

/-- Toy curve scalar field `F_67` (`n = 67`, order of `E(F_79): y^2 = x^3 + 7`). -/
instance instFieldZMod67 : Lean.Grind.Field (ZMod 67) :=
  ZMod.mkField 67 (by omega) (by decide)

instance instAddCommGroupZMod67 : Lean.Grind.AddCommGroup (ZMod 67) :=
  ZMod.mkAddCommGroup 67 (by omega)

/-- Toy curve base field `F_79` (`p = 79`). -/
instance instFieldZMod79 : Lean.Grind.Field (ZMod 79) :=
  ZMod.mkField 79 (by omega) (by decide)

instance instAddCommGroupZMod79 : Lean.Grind.AddCommGroup (ZMod 79) :=
  ZMod.mkAddCommGroup 79 (by omega)

/-! ==========================================================================
    Section 2: L1 — ECDSA Signing-Verification Correctness
    ========================================================================== -/

/-- Prime-order elliptic curve group modeled as a 1-D vector space over its scalar field `F`. -/
class ScalarModule (F : Type u) (G : Type v)
    [Lean.Grind.Field F] [Lean.Grind.AddCommGroup G] extends SMul F G where
  one_smul : ∀ P : G, (1 : F) • P = P
  add_smul : ∀ (a b : F) (P : G), (a + b) • P = a • P + b • P
  mul_smul : ∀ (a b : F) (P : G), (a * b) • P = a • (b • P)

namespace ScalarModule

theorem zero_smul {F : Type u} {G : Type v}
    [Lean.Grind.Field F] [Lean.Grind.AddCommGroup G] [ScalarModule F G]
    (P : G) : (0 : F) • P = 0 := by
  have h : (0 : F) • P = (0 : F) • P + (0 : F) • P := by
    have h0 : (0 : F) + 0 = 0 := by grind
    calc (0 : F) • P = ((0 : F) + 0) • P := by rw [h0]
      _ = (0 : F) • P + (0 : F) • P := add_smul 0 0 P
  have hneg : -((0 : F) • P) + (0 : F) • P = 0 := Lean.Grind.AddCommGroup.neg_add_cancel _
  have h1 : -((0 : F) • P) + (0 : F) • P = -((0 : F) • P) + ((0 : F) • P + (0 : F) • P) := by
    rw [← h]
  rw [hneg, ← Lean.Grind.AddCommMonoid.add_assoc, hneg,
      Lean.Grind.AddCommMonoid.add_comm 0, Lean.Grind.AddCommMonoid.add_zero] at h1
  exact h1.symm

theorem neg_smul {F : Type u} {G : Type v}
    [Lean.Grind.Field F] [Lean.Grind.AddCommGroup G] [ScalarModule F G]
    (a : F) (P : G) : (-a) • P = -(a • P) := by
  have hsum : (-a) • P + a • P = 0 := by
    rw [← add_smul]
    have : -a + a = (0 : F) := by grind
    rw [this, zero_smul]
  have hneg : -(a • P) + a • P = 0 := Lean.Grind.AddCommGroup.neg_add_cancel _
  have h1 : ((-a) • P + a • P) + -(a • P) = (-(a • P) + a • P) + -(a • P) := by
    rw [hsum, hneg]
  have hcancel : ∀ x : G, (x + a • P) + -(a • P) = x := by
    intro x
    rw [Lean.Grind.AddCommMonoid.add_assoc,
        Lean.Grind.AddCommMonoid.add_comm (a • P),
        Lean.Grind.AddCommGroup.neg_add_cancel,
        Lean.Grind.AddCommMonoid.add_zero]
  rw [hcancel, hcancel] at h1
  exact h1

theorem add_cancel_right {G : Type v} [Lean.Grind.AddCommGroup G] {a b c : G}
    (h : a + c = b + c) : a = b := by
  have h1 : (a + c) + -c = (b + c) + -c := by rw [h]
  rw [Lean.Grind.AddCommMonoid.add_assoc, Lean.Grind.AddCommMonoid.add_assoc,
      Lean.Grind.AddCommMonoid.add_comm c (-c), Lean.Grind.AddCommGroup.neg_add_cancel,
      Lean.Grind.AddCommMonoid.add_zero, Lean.Grind.AddCommMonoid.add_zero] at h1
  exact h1

theorem neg_zero_eq {G : Type v} [Lean.Grind.AddCommGroup G] : -(0 : G) = 0 := by
  apply add_cancel_right (c := (0 : G))
  rw [Lean.Grind.AddCommGroup.neg_add_cancel, Lean.Grind.AddCommMonoid.add_zero]

theorem neg_neg_eq {G : Type v} [Lean.Grind.AddCommGroup G] (P : G) : -(-P) = P := by
  apply add_cancel_right (c := -P)
  rw [Lean.Grind.AddCommGroup.neg_add_cancel,
      Lean.Grind.AddCommMonoid.add_comm P (-P),
      Lean.Grind.AddCommGroup.neg_add_cancel]

theorem neg_add_distrib {G : Type v} [Lean.Grind.AddCommGroup G] (P Q : G) :
    -(P + Q) = -P + -Q := by
  apply add_cancel_right (c := P + Q)
  rw [Lean.Grind.AddCommGroup.neg_add_cancel]
  apply Eq.symm
  calc (-P + -Q) + (P + Q)
      = -P + (-Q + (P + Q)) := Lean.Grind.AddCommMonoid.add_assoc _ _ _
    _ = -P + (-Q + (Q + P)) := by rw [Lean.Grind.AddCommMonoid.add_comm P Q]
    _ = -P + ((-Q + Q) + P) := by rw [← Lean.Grind.AddCommMonoid.add_assoc (-Q) Q P]
    _ = -P + (0 + P) := by rw [Lean.Grind.AddCommGroup.neg_add_cancel]
    _ = -P + P := by rw [Lean.Grind.AddCommMonoid.add_comm 0 P, Lean.Grind.AddCommMonoid.add_zero]
    _ = 0 := Lean.Grind.AddCommGroup.neg_add_cancel P

end ScalarModule

/-- Every field acts on its own additive group as a 1-D `ScalarModule` (prime-order cyclic group). -/
instance instScalarModuleZMod67 : ScalarModule (ZMod 67) (ZMod 67) where
  smul a b := a * b
  one_smul P := Lean.Grind.Semiring.one_mul P
  add_smul a b P := Lean.Grind.Semiring.right_distrib a b P
  mul_smul a b P := Lean.Grind.Semiring.mul_assoc a b P

/-- ECDSA verification point expression `[z · s⁻¹]G + [r · s⁻¹]Q`. -/
def verifyPoint {F : Type u} {G : Type v}
    [Lean.Grind.Field F] [Lean.Grind.AddCommGroup G] [ScalarModule F G]
    (basePt Q : G) (z r s : F) : G :=
  (z * s⁻¹) • basePt + (r * s⁻¹) • Q

/-- **L1 (`ecdsa_sign_verify_correct`):**
    Over any commutative field `F` and `ScalarModule F G`, if `d, k, r, s ≠ 0`,
    `Q = d • G`, `R = k • G`, and `s = k⁻¹ * (z + r * d)`, then
    `(z * s⁻¹) • G + (r * s⁻¹) • Q = R`. -/
theorem ecdsa_sign_verify_correct
    {F : Type u} {G : Type v}
    [Lean.Grind.Field F] [Lean.Grind.AddCommGroup G] [ScalarModule F G]
    (basePt Q R : G) (d k z r s : F)
    (_hd : d ≠ 0) (hk : k ≠ 0) (_hr : r ≠ 0) (hs : s ≠ 0)
    (hQ : Q = d • basePt)
    (hR : R = k • basePt)
    (hs_eq : s = k⁻¹ * (z + r * d)) :
    (z * s⁻¹) • basePt + (r * s⁻¹) • Q = R := by
  have hscalar : z * s⁻¹ + (r * s⁻¹) * d = k := by
    have hk_inv : k * k⁻¹ = 1 := Lean.Grind.Field.mul_inv_cancel hk
    have hs_inv : s * s⁻¹ = 1 := Lean.Grind.Field.mul_inv_cancel hs
    grind
  rw [hQ, hR, ← ScalarModule.mul_smul, ← ScalarModule.add_smul, hscalar]

/-- **L1 Inhabited Concrete Witness (`n = 67`):**
    Uses the pinned `toy_f79_b7` vector (`d = 23, k = 10, z = 7, r = 26, s = 27` in `ZMod 67`). -/
theorem ecdsa_sign_verify_witness_n67 :
    ∃ (basePt Q R : ZMod 67) (d k z r s : ZMod 67),
      d ≠ 0 ∧ k ≠ 0 ∧ r ≠ 0 ∧ s ≠ 0 ∧
      Q = d • basePt ∧ R = k • basePt ∧
      s = k⁻¹ * (z + r * d) ∧
      (z * s⁻¹) • basePt + (r * s⁻¹) • Q = R := by
  refine ⟨(1 : ZMod 67), (23 : ZMod 67), (10 : ZMod 67),
          (23 : ZMod 67), (10 : ZMod 67), (7 : ZMod 67), (26 : ZMod 67), (27 : ZMod 67),
          ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · decide
  · decide
  · decide
  · decide
  · decide
  · decide
  · decide
  · exact ecdsa_sign_verify_correct (1 : ZMod 67) 23 10 23 10 7 26 27
      (by decide) (by decide) (by decide) (by decide)
      (by decide) (by decide) (by decide)

/-- **L1 Premise-Drop Refutation Witness (dropping `s ≠ 0`):**
    Uses the pinned `toy_f79_b7` `reachable_s_zero` vector (`d = 23, k = 10, z = 5, r = 26, s = 0`
    in `ZMod 67`): every other L1 hypothesis holds, `s = 0`, and the verification equation FAILS. -/
theorem ecdsa_sign_verify_drop_s_ne_zero :
    ∃ (basePt Q R : ZMod 67) (d k z r s : ZMod 67),
      d ≠ 0 ∧ k ≠ 0 ∧ r ≠ 0 ∧ s = 0 ∧
      Q = d • basePt ∧ R = k • basePt ∧
      s = k⁻¹ * (z + r * d) ∧
      (z * s⁻¹) • basePt + (r * s⁻¹) • Q ≠ R := by
  refine ⟨(1 : ZMod 67), (23 : ZMod 67), (10 : ZMod 67),
          (23 : ZMod 67), (10 : ZMod 67), (5 : ZMod 67), (26 : ZMod 67), (0 : ZMod 67),
          by decide, by decide, by decide, by decide,
          by decide, by decide, by decide, by decide⟩

/-- **L1 Premise-Drop Refutation Witness (dropping `r ≠ 0` breaks key binding):**
    When `r = 0`, the verification point ignores `Q` completely, so two distinct
    public keys `Q₁ ≠ Q₂` satisfy the exact same verification point equation. -/
theorem ecdsa_sign_verify_drop_r_key_independence :
    ∃ (basePt Q1 Q2 R : ZMod 67) (k z s : ZMod 67),
      k ≠ 0 ∧ s ≠ 0 ∧ Q1 ≠ Q2 ∧ R = k • basePt ∧
      verifyPoint basePt Q1 z (0 : ZMod 67) s = R ∧
      verifyPoint basePt Q2 z (0 : ZMod 67) s = R := by
  -- k = 10, z = 7, r = 0, s = 10⁻¹ * 7 = 47 * 7 = 329 ≡ 61 (mod 67)
  refine ⟨(1 : ZMod 67), (23 : ZMod 67), (42 : ZMod 67), (10 : ZMod 67),
          (10 : ZMod 67), (7 : ZMod 67), (61 : ZMod 67),
          by decide, by decide, by decide, by decide, by decide, by decide⟩

/-! ==========================================================================
    Section 3: L2 — ECDSA Algebraic Malleability & Strict Low-S Exclusivity
    ========================================================================== -/

/-- Algebraic ECDSA verification equation (distinct from profile admission policy per `FM-Q4`). -/
def ecdsaVerifyEq
    {F : Type u} {G : Type v} {X : Type w}
    [Lean.Grind.Field F] [Lean.Grind.AddCommGroup G] [ScalarModule F G]
    (xCoord : G → X) (redX : X → F) (basePt Q : G) (z r s : F) : Prop :=
  r ≠ 0 ∧ s ≠ 0 ∧
  let R := verifyPoint basePt Q z r s
  R ≠ 0 ∧ redX (xCoord R) = r

/-- Negating `s` negates the verification point: `verifyPoint(r, -s) = -verifyPoint(r, s)`. -/
theorem verifyPoint_neg_s
    {F : Type u} {G : Type v}
    [Lean.Grind.Field F] [Lean.Grind.AddCommGroup G] [ScalarModule F G]
    (basePt Q : G) (z r s : F) (hs : s ≠ 0) :
    verifyPoint basePt Q z r (-s) = -(verifyPoint basePt Q z r s) := by
  unfold verifyPoint
  rw [field_inv_neg hs]
  have hz : z * -(s⁻¹) = -(z * s⁻¹) := by grind
  have hr : r * -(s⁻¹) = -(r * s⁻¹) := by grind
  rw [hz, hr, ScalarModule.neg_smul, ScalarModule.neg_smul, ← ScalarModule.neg_add_distrib]

/-- **L2a (`ecdsa_malleability_equiv`):**
    For any `s ≠ 0` and any x-coordinate map invariant under point negation
    (`x(-R) = x(R)`), the verification equation holds for `(r, s)` if and only if
    it holds for `(r, -s)`. -/
theorem ecdsa_malleability_equiv
    {F : Type u} {G : Type v} {X : Type w}
    [Lean.Grind.Field F] [Lean.Grind.AddCommGroup G] [ScalarModule F G]
    (xCoord : G → X) (hx_neg : ∀ P : G, xCoord (-P) = xCoord P)
    (redX : X → F) (basePt Q : G) (z r s : F) (hs : s ≠ 0) :
    ecdsaVerifyEq xCoord redX basePt Q z r s ↔
    ecdsaVerifyEq xCoord redX basePt Q z r (-s) := by
  have hns : -s ≠ 0 := by
    intro h; exact hs (by grind)
  have hpt := verifyPoint_neg_s basePt Q z r s hs
  have hneg_nz : ∀ P : G, (-P ≠ 0) ↔ (P ≠ 0) := by
    intro P
    constructor
    · intro h hp; apply h; rw [hp]; exact ScalarModule.neg_zero_eq
    · intro h hnp; apply h
      have := congrArg Neg.neg hnp
      rw [ScalarModule.neg_neg_eq, ScalarModule.neg_zero_eq] at this
      exact this
  unfold ecdsaVerifyEq
  dsimp only
  rw [hpt, hx_neg, hneg_nz]
  constructor
  · rintro ⟨hr, _, hR, hx⟩; exact ⟨hr, hns, hR, hx⟩
  · rintro ⟨hr, _, hR, hx⟩; exact ⟨hr, hs, hR, hx⟩

/-- Profile admission predicate for BIP-146 / Cardano CIP-49 strict low-S (`1 ≤ s ≤ ⌊n/2⌋`). -/
def StrictLowS (n s : Nat) : Prop :=
  1 ≤ s ∧ s ≤ (n - 1) / 2

/-- Low-S normalization map used during signing under `StrictLowS` profiles. -/
def normalizeLowS (n s : Nat) : Nat :=
  if s ≤ (n - 1) / 2 then s else n - s

/-- **L2b (`strict_low_s_exclusive`):**
    For any odd group order `n ≥ 3` and any `1 ≤ s < n`, EXACTLY ONE of `s` and
    `n - s` satisfies `StrictLowS n`. Kept strictly separate from `ecdsaVerifyEq`
    per `FM-Q4`. -/
theorem strict_low_s_exclusive (n s : Nat)
    (hn_ge : 3 ≤ n) (hn_odd : n % 2 = 1)
    (hs_lo : 1 ≤ s) (hs_hi : s < n) :
    (StrictLowS n s ∧ ¬ StrictLowS n (n - s)) ∨
    (¬ StrictLowS n s ∧ StrictLowS n (n - s)) := by
  unfold StrictLowS
  omega

/-- Equivalent XOR characterization: `StrictLowS n s ↔ ¬ StrictLowS n (n - s)`. -/
theorem strict_low_s_iff_not_neg (n s : Nat)
    (hn_ge : 3 ≤ n) (hn_odd : n % 2 = 1)
    (hs_lo : 1 ≤ s) (hs_hi : s < n) :
    StrictLowS n s ↔ ¬ StrictLowS n (n - s) := by
  unfold StrictLowS
  omega

/-- Normalization always lands in `StrictLowS n` for odd `n ≥ 3` and `1 ≤ s < n`. -/
theorem normalizeLowS_satisfies_strict_low_s (n s : Nat)
    (hn_ge : 3 ≤ n) (hn_odd : n % 2 = 1)
    (hs_lo : 1 ≤ s) (hs_hi : s < n) :
    StrictLowS n (normalizeLowS n s) := by
  unfold StrictLowS normalizeLowS
  split <;> omega

/-- Concrete L2 witness (`curve-params.json` `low_s_recovery_trap` on `n = 67`):
    `s = 47` is high-S and `67 - 47 = 20` is low-S, while both satisfy the group equation. -/
theorem strict_low_s_witness_n67 :
    ¬ StrictLowS 67 47 ∧ StrictLowS 67 (67 - 47) ∧ normalizeLowS 67 47 = 20 := by
  unfold StrictLowS normalizeLowS
  decide

/-! ==========================================================================
    Section 4: L3 — Complete Homogeneous Projective Elliptic Curve Formulas
    (Renes–Costello–Batina ePrint 2015/1060, Algorithms 4–9)
    ========================================================================== -/

/-- Homogeneous projective coordinates `(X : Y : Z)` on `Y²Z = X³ + aXZ² + bZ³`. -/
structure ProjPt (F : Type u) where
  X : F
  Y : F
  Z : F
  deriving DecidableEq, Repr

/-- Homogeneous short-Weierstrass curve equation `Y²·Z = X³ + a·X·Z² + b·Z³`. -/
def onCurve {F : Type u} [Lean.Grind.CommRing F] (a b : F) (P : ProjPt F) : Prop :=
  P.Y ^ 2 * P.Z = P.X ^ 3 + a * P.X * P.Z ^ 2 + b * P.Z ^ 3

/-- Valid projective triple condition `(X, Y, Z) ≠ (0, 0, 0)`. -/
def NonZeroPt {F : Type u} [Lean.Grind.CommRing F] (P : ProjPt F) : Prop :=
  P.X ≠ 0 ∨ P.Y ≠ 0 ∨ P.Z ≠ 0

/-- Projective curve membership in `ℙ²(F)`, strictly excluding the degenerate origin `(0, 0, 0)`. -/
def onCurveProj {F : Type u} [Lean.Grind.CommRing F] (a b : F) (P : ProjPt F) : Prop :=
  NonZeroPt P ∧ onCurve a b P

/-- Valid projective curve point (alias for `onCurveProj`: non-zero triple on `E_{a,b}`). -/
abbrev ValidPt {F : Type u} [Lean.Grind.CommRing F] (a b : F) (P : ProjPt F) : Prop :=
  onCurveProj a b P

/-- The degenerate triple `(0, 0, 0)` is strictly excluded from `onCurveProj`. -/
theorem origin_not_onCurveProj {F : Type u} [Lean.Grind.CommRing F] (a b : F) :
    ¬ onCurveProj a b ⟨0, 0, 0⟩ := by
  rintro ⟨hNZ, _⟩
  rcases hNZ with h | h | h <;> exact h rfl

/-- Canonical projective identity point `𝒪 = (0 : 1 : 0)`. -/
def infPt {F : Type u} [Lean.Grind.CommRing F] : ProjPt F :=
  ⟨0, 1, 0⟩

/-- Projective point negation `-(X : Y : Z) = (X : -Y : Z)`. -/
def negPt {F : Type u} [Lean.Grind.CommRing F] (P : ProjPt F) : ProjPt F :=
  ⟨P.X, -P.Y, P.Z⟩

/-- Homogeneous coordinate scaling `λ · (X, Y, Z) = (λX, λY, λZ)`. -/
def scalePt {F : Type u} [Lean.Grind.CommRing F] (lam : F) (P : ProjPt F) : ProjPt F :=
  ⟨lam * P.X, lam * P.Y, lam * P.Z⟩

/-- Projective equivalence `(X₁, Y₁, Z₁) ~ (X₂, Y₂, Z₂)` iff `∃ λ ≠ 0, Q = λ · P`. -/
def projEquiv {F : Type u} [Lean.Grind.Field F] (P Q : ProjPt F) : Prop :=
  ∃ lam : F, lam ≠ 0 ∧ Q = scalePt lam P

theorem projEquiv_refl {F : Type u} [Lean.Grind.Field F] (P : ProjPt F) :
    projEquiv P P := by
  refine ⟨1, Ne.symm Lean.Grind.Field.zero_ne_one, ?_⟩
  cases P; unfold scalePt; congr 1 <;> grind

theorem projEquiv_symm {F : Type u} [Lean.Grind.Field F] {P Q : ProjPt F}
    (h : projEquiv P Q) : projEquiv Q P := by
  rcases h with ⟨lam, hlam, rfl⟩
  have hinv : lam⁻¹ ≠ 0 := by
    intro h0
    have := Lean.Grind.Field.mul_inv_cancel hlam
    rw [h0] at this
    exact (@Lean.Grind.Field.zero_ne_one F _) (by grind)
  refine ⟨lam⁻¹, hinv, ?_⟩
  cases P; unfold scalePt
  have hc := Lean.Grind.Field.mul_inv_cancel hlam
  congr 1 <;> grind

theorem projEquiv_trans {F : Type u} [Lean.Grind.Field F] {P Q R : ProjPt F}
    (h1 : projEquiv P Q) (h2 : projEquiv Q R) : projEquiv P R := by
  rcases h1 with ⟨l1, hl1, rfl⟩
  rcases h2 with ⟨l2, hl2, rfl⟩
  refine ⟨l2 * l1, field_mul_ne_zero hl2 hl1, ?_⟩
  cases P; unfold scalePt; congr 1 <;> grind

theorem infPt_valid {F : Type u} [Lean.Grind.Field F] (a b : F) :
    ValidPt a b (infPt : ProjPt F) := by
  constructor
  · right; left; exact Ne.symm (@Lean.Grind.Field.zero_ne_one F _)
  · unfold onCurve infPt; grind

/-- Characterization of infinity: a valid curve point has `Z = 0` iff it is `~ (0, 1, 0)`
    (equivalently `Z = 0 ∧ X = 0 ∧ Y ≠ 0`). -/
theorem inf_characterization {F : Type u} [Lean.Grind.Field F] {a b : F}
    {P : ProjPt F} (hP : ValidPt a b P) :
    P.Z = 0 ↔ (P.Z = 0 ∧ P.X = 0 ∧ P.Y ≠ 0) := by
  constructor
  · intro hZ
    have hX3 : P.X ^ 3 = 0 := by
      have hc := hP.2
      unfold onCurve at hc
      rw [hZ] at hc
      grind
    have hX : P.X = 0 := field_eq_zero_of_pow_three_eq_zero hX3
    have hY : P.Y ≠ 0 := by
      rcases hP.1 with hx | hy | hz
      · exact absurd hX hx
      · exact hy
      · exact absurd hZ hz
    exact ⟨hZ, hX, hY⟩
  · exact fun h => h.1

theorem inf_equiv_iff_z_zero {F : Type u} [Lean.Grind.Field F] {a b : F}
    {P : ProjPt F} (hP : ValidPt a b P) :
    P.Z = 0 ↔ projEquiv (infPt : ProjPt F) P := by
  constructor
  · intro hZ
    rcases (inf_characterization hP).mp hZ with ⟨hZ', hX, hY⟩
    refine ⟨P.Y, hY, ?_⟩
    cases P; unfold scalePt infPt
    dsimp only at hZ' hX
    congr 1 <;> grind
  · rintro ⟨lam, _, hEq⟩
    rw [hEq]; unfold scalePt infPt; grind

theorem onCurve_scale {F : Type u} [Lean.Grind.CommRing F] {a b : F}
    (lam : F) {P : ProjPt F} (hP : onCurve a b P) :
    onCurve a b (scalePt lam P) := by
  unfold onCurve scalePt at *
  dsimp only
  have h : (lam * P.Y) ^ 2 * (lam * P.Z) -
      ((lam * P.X) ^ 3 + a * (lam * P.X) * (lam * P.Z) ^ 2 + b * (lam * P.Z) ^ 3) =
      lam ^ 3 * (P.Y ^ 2 * P.Z - (P.X ^ 3 + a * P.X * P.Z ^ 2 + b * P.Z ^ 3)) := by
    grind
  grind

theorem onCurveProj_scale {F : Type u} [Lean.Grind.Field F] {a b : F}
    {lam : F} (hlam : lam ≠ 0) {P : ProjPt F} (hP : onCurveProj a b P) :
    onCurveProj a b (scalePt lam P) := by
  refine ⟨?_, onCurve_scale lam hP.2⟩
  rcases hP.1 with hx | hy | hz
  · exact Or.inl (field_mul_ne_zero hlam hx)
  · exact Or.inr (Or.inl (field_mul_ne_zero hlam hy))
  · exact Or.inr (Or.inr (field_mul_ne_zero hlam hz))

theorem onCurve_neg {F : Type u} [Lean.Grind.CommRing F] {a b : F}
    {P : ProjPt F} (hP : onCurve a b P) : onCurve a b (negPt P) := by
  unfold onCurve negPt at *; dsimp only; grind

theorem validPt_neg {F : Type u} [Lean.Grind.Field F] {a b : F}
    {P : ProjPt F} (hP : ValidPt a b P) : ValidPt a b (negPt P) := by
  refine ⟨?_, onCurve_neg hP.2⟩
  rcases hP.1 with hx | hy | hz
  · left; exact hx
  · right; left; intro h; dsimp only [negPt] at h; exact hy (by grind)
  · right; right; exact hz

theorem negPt_same_affine_x {F : Type u} [Lean.Grind.Field F] (P : ProjPt F) :
    (negPt P).X * (negPt P).Z⁻¹ = P.X * P.Z⁻¹ := rfl

/-! ### Odd-Order / No-2-Torsion Lemmas -/

/-- No rational 2-torsion condition: `x³ + a·x + b = 0` has no root in `F`
    (holds for every prime-order / odd-order elliptic curve over `F`). -/
def NoTwoTorsion {F : Type u} [Lean.Grind.CommRing F] (a b : F) : Prop :=
  ∀ x : F, x ^ 3 + a * x + b ≠ 0

theorem cubic_scale_inv {F : Type u} [Lean.Grind.Field F] (a b N D : F) (hD : D ≠ 0) :
    (N * D⁻¹) ^ 3 + a * (N * D⁻¹) + b = (N ^ 3 + a * N * D ^ 2 + b * D ^ 3) * (D⁻¹) ^ 3 := by
  have hDinv : D * D⁻¹ = 1 := Lean.Grind.Field.mul_inv_cancel hD
  grind

/-- **Odd-order `y ≠ 0` lemma:** On any curve with `NoTwoTorsion a b`, every finite point
    (`Z ≠ 0`) has `Y ≠ 0`. -/
theorem finite_pt_y_ne_zero {F : Type u} [Lean.Grind.Field F] {a b : F}
    (hNo2 : NoTwoTorsion a b) {P : ProjPt F} (hP : onCurve a b P) (hZ : P.Z ≠ 0) :
    P.Y ≠ 0 := by
  intro hY
  unfold onCurve at hP
  rw [hY] at hP
  have hnum : P.X ^ 3 + a * P.X * P.Z ^ 2 + b * P.Z ^ 3 = 0 := by grind
  have hroot : (P.X * P.Z⁻¹) ^ 3 + a * (P.X * P.Z⁻¹) + b = 0 := by
    rw [cubic_scale_inv a b P.X P.Z hZ, hnum]; grind
  exact hNo2 (P.X * P.Z⁻¹) hroot

/-- Every valid projective point (finite OR infinite) on a no-2-torsion curve has `Y ≠ 0`. -/
theorem valid_pt_y_ne_zero {F : Type u} [Lean.Grind.Field F] {a b : F}
    (hNo2 : NoTwoTorsion a b) {P : ProjPt F} (hP : ValidPt a b P) : P.Y ≠ 0 := by
  by_cases hZ : P.Z = 0
  · exact ((inf_characterization hP).mp hZ).2.2
  · exact finite_pt_y_ne_zero hNo2 hP.2 hZ

/-- **Unified 4-torsion → 2-torsion lemma:**
    If the `Y₃` numerator of `P + (-P)` vanishes at `x` (over any field with `2 ≠ 0`),
    then either `x` itself or `x(2P)` is a root of `t³ + a·t + b = 0`. -/
theorem y3_zero_gives_two_torsion
    {F : Type u} [Lean.Grind.Field F] (h2 : (2 : F) ≠ 0) (a b x : F)
    (hY3 : x ^ 6 + 5 * a * x ^ 4 + 20 * b * x ^ 3 - 5 * a ^ 2 * x ^ 2 - 4 * a * b * x - 8 * b ^ 2 - a ^ 3 = 0) :
    ∃ x0 : F, x0 ^ 3 + a * x0 + b = 0 := by
  by_cases hf : x ^ 3 + a * x + b = 0
  · exact ⟨x, hf⟩
  · let N : F := x ^ 4 - 2 * a * x ^ 2 - 8 * b * x + a ^ 2
    let D : F := 4 * (x ^ 3 + a * x + b)
    have h4 : (4 : F) ≠ 0 := by
      have : (4 : F) = 2 * 2 := by grind
      rw [this]; exact field_mul_ne_zero h2 h2
    have hD : D ≠ 0 := field_mul_ne_zero h4 hf
    have hpoly : N ^ 3 + a * N * D ^ 2 + b * D ^ 3 =
        (x ^ 6 + 5 * a * x ^ 4 + 20 * b * x ^ 3 - 5 * a ^ 2 * x ^ 2 - 4 * a * b * x - 8 * b ^ 2 - a ^ 3) ^ 2 := by
      dsimp only [N, D]
      grind
    refine ⟨N * D⁻¹, ?_⟩
    rw [cubic_scale_inv a b N D hD, hpoly, hY3]
    grind

/-! ### Exact Renes–Costello–Batina Algorithm Definitions (Alg 4, 5, 6, 7, 8, 9) -/

/-- General Bosma–Lenstra / RCB Theorem 1 complete homogeneous addition for `Y²Z = X³ + aXZ² + bZ³`. -/
def rcbGenAdd {F : Type u} [Lean.Grind.CommRing F] (a b : F) (P Q : ProjPt F) : ProjPt F :=
  let sXY := P.X * Q.Y + Q.X * P.Y
  let sYZ := P.Y * Q.Z + Q.Y * P.Z
  let sXZ := P.X * Q.Z + Q.X * P.Z
  let tXX := P.X * Q.X
  let tYY := P.Y * Q.Y
  let tZZ := P.Z * Q.Z
  let u1 := tYY - a * sXZ - 3 * b * tZZ
  let u2 := tYY + a * sXZ + 3 * b * tZZ
  let v1 := a * tXX + 3 * b * sXZ - a ^ 2 * tZZ
  let v2 := 3 * tXX + a * tZZ
  ⟨sXY * u1 - sYZ * v1, v2 * v1 + u2 * u1, sYZ * u2 + sXY * v2⟩

/-- Exact Renes–Costello–Batina **Algorithm 7** (`a = 0`, `b3 = 3·b`, full complete addition). -/
def rcbAlg7Add {F : Type u} [Lean.Grind.CommRing F] (b : F) (P Q : ProjPt F) : ProjPt F :=
  let b3 := 3 * b
  let t0 := P.X * Q.X
  let t1 := P.Y * Q.Y
  let t2 := P.Z * Q.Z
  let t3 := P.X + P.Y
  let t4 := Q.X + Q.Y
  let t3 := t3 * t4
  let t4 := t0 + t1
  let t3 := t3 - t4
  let t4 := P.Y + P.Z
  let x3 := Q.Y + Q.Z
  let t4 := t4 * x3
  let x3 := t1 + t2
  let t4 := t4 - x3
  let x3 := P.X + P.Z
  let y3 := Q.X + Q.Z
  let x3 := x3 * y3
  let y3 := t0 + t2
  let y3 := x3 - y3
  let x3 := t0 + t0
  let t0 := x3 + t0
  let t2 := b3 * t2
  let z3 := t1 + t2
  let t1 := t1 - t2
  let y3 := b3 * y3
  let x3 := t4 * y3
  let t2 := t3 * t1
  let x3 := t2 - x3
  let y3 := y3 * t0
  let t1 := t1 * z3
  let y3 := t1 + y3
  let t0 := t0 * t3
  let z3 := z3 * t4
  let z3 := z3 + t0
  ⟨x3, y3, z3⟩

/-- Exact Renes–Costello–Batina **Algorithm 8** (`a = 0`, mixed addition for finite `Q` with `Z₂ = 1`). -/
def rcbAlg8MixedAdd {F : Type u} [Lean.Grind.CommRing F] (b : F) (P : ProjPt F) (Qx Qy : F) : ProjPt F :=
  let b3 := 3 * b
  let t0 := P.X * Qx
  let t1 := P.Y * Qy
  let t3 := Qx + Qy
  let t4 := P.X + P.Y
  let t3 := t3 * t4
  let t4 := t0 + t1
  let t3 := t3 - t4
  let t4 := Qy * P.Z
  let t4 := t4 + P.Y
  let y3 := Qx * P.Z
  let y3 := y3 + P.X
  let x3 := t0 + t0
  let t0 := x3 + t0
  let t2 := b3 * P.Z
  let z3 := t1 + t2
  let t1 := t1 - t2
  let y3 := b3 * y3
  let x3 := t4 * y3
  let t2 := t3 * t1
  let x3 := t2 - x3
  let y3 := y3 * t0
  let t1 := t1 * z3
  let y3 := t1 + y3
  let t0 := t0 * t3
  let z3 := z3 * t4
  let z3 := z3 + t0
  ⟨x3, y3, z3⟩

/-- Exact Renes–Costello–Batina **Algorithm 9** (`a = 0`, `b3 = 3·b`, complete doubling). -/
def rcbAlg9Double {F : Type u} [Lean.Grind.CommRing F] (b : F) (P : ProjPt F) : ProjPt F :=
  let b3 := 3 * b
  let t0 := P.Y * P.Y
  let z3 := t0 + t0
  let z3 := z3 + z3
  let z3 := z3 + z3
  let t1 := P.Y * P.Z
  let t2 := P.Z * P.Z
  let t2 := b3 * t2
  let x3 := t2 * z3
  let y3 := t0 + t2
  let z3 := t1 * z3
  let t1 := t2 + t2
  let t2 := t1 + t2
  let t0 := t0 - t2
  let y3 := t0 * y3
  let y3 := x3 + y3
  let t1 := P.X * P.Y
  let x3 := t0 * t1
  let x3 := x3 + x3
  ⟨x3, y3, z3⟩

/-- Exact Renes–Costello–Batina **Algorithm 4** (`a = -3`, full complete addition for P-256). -/
def rcbAlg4Add {F : Type u} [Lean.Grind.CommRing F] (b : F) (P Q : ProjPt F) : ProjPt F :=
  let t0 := P.X * Q.X
  let t1 := P.Y * Q.Y
  let t2 := P.Z * Q.Z
  let t3 := P.X + P.Y
  let t4 := Q.X + Q.Y
  let t3 := t3 * t4
  let t4 := t0 + t1
  let t3 := t3 - t4
  let t4 := P.Y + P.Z
  let x3 := Q.Y + Q.Z
  let t4 := t4 * x3
  let x3 := t1 + t2
  let t4 := t4 - x3
  let x3 := P.X + P.Z
  let y3 := Q.X + Q.Z
  let x3 := x3 * y3
  let y3 := t0 + t2
  let y3 := x3 - y3
  let z3 := b * t2
  let x3 := y3 - z3
  let z3 := x3 + x3
  let x3 := x3 + z3
  let z3 := t1 - x3
  let x3 := t1 + x3
  let y3 := b * y3
  let t1 := t2 + t2
  let t2 := t1 + t2
  let y3 := y3 - t2
  let y3 := y3 - t0
  let t1 := y3 + y3
  let y3 := t1 + y3
  let t1 := t0 + t0
  let t0 := t1 + t0
  let t0 := t0 - t2
  let t1 := t4 * y3
  let t2 := t0 * y3
  let y3 := x3 * z3
  let y3 := y3 + t2
  let x3 := t3 * x3
  let x3 := x3 - t1
  let z3 := t4 * z3
  let t1 := t3 * t0
  let z3 := z3 + t1
  ⟨x3, y3, z3⟩

/-- Exact Renes–Costello–Batina **Algorithm 5** (`a = -3`, mixed addition for finite `Q` with `Z₂ = 1`). -/
def rcbAlg5MixedAdd {F : Type u} [Lean.Grind.CommRing F] (b : F) (P : ProjPt F) (Qx Qy : F) : ProjPt F :=
  let t0 := P.X * Qx
  let t1 := P.Y * Qy
  let t3 := Qx + Qy
  let t4 := P.X + P.Y
  let t3 := t3 * t4
  let t4 := t0 + t1
  let t3 := t3 - t4
  let t4 := Qy * P.Z
  let t4 := t4 + P.Y
  let y3 := Qx * P.Z
  let y3 := y3 + P.X
  let z3 := b * P.Z
  let x3 := y3 - z3
  let z3 := x3 + x3
  let x3 := x3 + z3
  let z3 := t1 - x3
  let x3 := t1 + x3
  let y3 := b * y3
  let t1 := P.Z + P.Z
  let t2 := t1 + P.Z
  let y3 := y3 - t2
  let y3 := y3 - t0
  let t1 := y3 + y3
  let y3 := t1 + y3
  let t1 := t0 + t0
  let t0 := t1 + t0
  let t0 := t0 - t2
  let t1 := t4 * y3
  let t2 := t0 * y3
  let y3 := x3 * z3
  let y3 := y3 + t2
  let x3 := t3 * x3
  let x3 := x3 - t1
  let z3 := t4 * z3
  let t1 := t3 * t0
  let z3 := z3 + t1
  ⟨x3, y3, z3⟩

/-- Exact Renes–Costello–Batina **Algorithm 6** (`a = -3`, complete doubling for P-256). -/
def rcbAlg6Double {F : Type u} [Lean.Grind.CommRing F] (b : F) (P : ProjPt F) : ProjPt F :=
  let t0 := P.X * P.X
  let t1 := P.Y * P.Y
  let t2 := P.Z * P.Z
  let t3 := P.X * P.Y
  let t3 := t3 + t3
  let z3 := P.X * P.Z
  let z3 := z3 + z3
  let y3 := b * t2
  let y3 := y3 - z3
  let x3 := y3 + y3
  let y3 := x3 + y3
  let x3 := t1 - y3
  let y3 := t1 + y3
  let y3 := x3 * y3
  let x3 := x3 * t3
  let t3 := t2 + t2
  let t2 := t2 + t3
  let z3 := b * z3
  let z3 := z3 - t2
  let z3 := z3 - t0
  let t3 := z3 + z3
  let z3 := z3 + t3
  let t3 := t0 + t0
  let t0 := t3 + t0
  let t0 := t0 - t2
  let t0 := t0 * z3
  let y3 := y3 + t0
  let t0 := P.Y * P.Z
  let t0 := t0 + t0
  let z3 := t0 * z3
  let x3 := x3 - z3
  let z3 := t0 * t1
  let z3 := z3 + z3
  let z3 := z3 + z3
  ⟨x3, y3, z3⟩

/-! ### Exact Triple-Equality Bridge Lemmas (Algorithms 4–9 ↔ General RCB Form) -/

theorem rcbAlg7Add_eq_gen {F : Type u} [Lean.Grind.CommRing F] (b : F) (P Q : ProjPt F) :
    rcbAlg7Add b P Q = rcbGenAdd 0 b P Q := by
  unfold rcbAlg7Add rcbGenAdd
  dsimp only; congr 1 <;> grind

theorem rcbAlg4Add_eq_gen {F : Type u} [Lean.Grind.CommRing F] (b : F) (P Q : ProjPt F) :
    rcbAlg4Add b P Q = rcbGenAdd (-3) b P Q := by
  unfold rcbAlg4Add rcbGenAdd
  dsimp only; congr 1 <;> grind

theorem rcbAlg8MixedAdd_eq_add {F : Type u} [Lean.Grind.CommRing F] (b : F)
    (P Q : ProjPt F) (hZ : Q.Z = 1) :
    rcbAlg8MixedAdd b P Q.X Q.Y = rcbAlg7Add b P Q := by
  unfold rcbAlg8MixedAdd rcbAlg7Add
  rw [hZ]
  dsimp only; congr 1 <;> grind

theorem rcbAlg5MixedAdd_eq_add {F : Type u} [Lean.Grind.CommRing F] (b : F)
    (P Q : ProjPt F) (hZ : Q.Z = 1) :
    rcbAlg5MixedAdd b P Q.X Q.Y = rcbAlg4Add b P Q := by
  unfold rcbAlg5MixedAdd rcbAlg4Add
  rw [hZ]
  dsimp only; congr 1 <;> grind

theorem rcbAlg9Double_eq_add {F : Type u} [Lean.Grind.CommRing F] (b : F)
    (P : ProjPt F) (hP : onCurve 0 b P) :
    rcbAlg7Add b P P = rcbAlg9Double b P := by
  unfold onCurve at hP
  unfold rcbAlg7Add rcbAlg9Double
  dsimp only; congr 1 <;> grind

theorem rcbAlg6Double_eq_add {F : Type u} [Lean.Grind.CommRing F] (b : F)
    (P : ProjPt F) (hP : onCurve (-3) b P) :
    rcbAlg4Add b P P = rcbAlg6Double b P := by
  unfold onCurve at hP
  unfold rcbAlg4Add rcbAlg6Double
  dsimp only; congr 1 <;> grind

/-! ### Unified Algebraic Completeness Proofs for `rcbGenAdd` -/

/-- Exact homogeneous scaling law (degree 2 in each input). -/
theorem rcbGenAdd_scale {F : Type u} [Lean.Grind.CommRing F] (a b lam mu : F) (P Q : ProjPt F) :
    rcbGenAdd a b (scalePt lam P) (scalePt mu Q) =
    scalePt (lam ^ 2 * mu ^ 2) (rcbGenAdd a b P Q) := by
  unfold rcbGenAdd scalePt
  dsimp only; congr 1 <;> grind

/-- Projective equivalence congruence for `rcbGenAdd`. -/
theorem rcbGenAdd_projEquiv {F : Type u} [Lean.Grind.Field F] (a b : F)
    {P P' Q Q' : ProjPt F} (hP : projEquiv P P') (hQ : projEquiv Q Q') :
    projEquiv (rcbGenAdd a b P Q) (rcbGenAdd a b P' Q') := by
  rcases hP with ⟨lam, hlam, rfl⟩
  rcases hQ with ⟨mu, hmu, rfl⟩
  refine ⟨lam ^ 2 * mu ^ 2, field_mul_ne_zero (field_pow_ne_zero hlam 2) (field_pow_ne_zero hmu 2), ?_⟩
  exact rcbGenAdd_scale a b lam mu P Q

theorem rcbGenAdd_comm {F : Type u} [Lean.Grind.CommRing F] (a b : F) (P Q : ProjPt F) :
    rcbGenAdd a b P Q = rcbGenAdd a b Q P := by
  unfold rcbGenAdd
  dsimp only; congr 1 <;> grind

theorem rcbGenAdd_inf_right_eq {F : Type u} [Lean.Grind.CommRing F] (a b : F) (P : ProjPt F) :
    rcbGenAdd a b P infPt = scalePt P.Y P := by
  unfold rcbGenAdd infPt scalePt
  dsimp only; congr 1 <;> grind

theorem rcbGenAdd_inf_left_eq {F : Type u} [Lean.Grind.CommRing F] (a b : F) (P : ProjPt F) :
    rcbGenAdd a b infPt P = scalePt P.Y P := by
  rw [rcbGenAdd_comm, rcbGenAdd_inf_right_eq]

theorem rcbGenAdd_inf_inf {F : Type u} [Lean.Grind.CommRing F] (a b : F) :
    rcbGenAdd a b (infPt : ProjPt F) infPt = infPt := by
  unfold rcbGenAdd infPt
  dsimp only; congr 1 <;> grind

theorem rcbGenAdd_add_inf {F : Type u} [Lean.Grind.Field F] {a b : F}
    (hNo2 : NoTwoTorsion a b) {P : ProjPt F} (hP : ValidPt a b P) :
    projEquiv P (rcbGenAdd a b P infPt) :=
  ⟨P.Y, valid_pt_y_ne_zero hNo2 hP, rcbGenAdd_inf_right_eq a b P⟩

theorem rcbGenAdd_inf_add {F : Type u} [Lean.Grind.Field F] {a b : F}
    (hNo2 : NoTwoTorsion a b) {P : ProjPt F} (hP : ValidPt a b P) :
    projEquiv P (rcbGenAdd a b infPt P) :=
  ⟨P.Y, valid_pt_y_ne_zero hNo2 hP, rcbGenAdd_inf_left_eq a b P⟩

/-- Pure `CommRing` polynomial identity for `P + (-P)` on normalized `(x, y, 1)`. -/
theorem rcbGenAdd_neg_affine_eq {F : Type u} [Lean.Grind.CommRing F] (a b x y : F)
    (hxy : y ^ 2 = x ^ 3 + a * x + b) :
    rcbGenAdd a b ⟨x, y, 1⟩ (negPt ⟨x, y, 1⟩) =
    ⟨0, x ^ 6 + 5 * a * x ^ 4 + 20 * b * x ^ 3 - 5 * a ^ 2 * x ^ 2 - 4 * a * b * x - 8 * b ^ 2 - a ^ 3, 0⟩ := by
  unfold rcbGenAdd negPt
  dsimp only; congr 1 <;> grind

/-- **Inverse law (c):** For every valid point `P` on a curve with `2 ≠ 0` and `NoTwoTorsion a b`,
    `P + (-P) ~ 𝒪`. -/
theorem rcbGenAdd_add_neg {F : Type u} [Lean.Grind.Field F] (h2 : (2 : F) ≠ 0) {a b : F}
    (hNo2 : NoTwoTorsion a b) {P : ProjPt F} (hP : ValidPt a b P) :
    projEquiv (infPt : ProjPt F) (rcbGenAdd a b P (negPt P)) := by
  by_cases hZ : P.Z = 0
  · rcases (inf_characterization hP).mp hZ with ⟨hZ', hX, hY⟩
    refine ⟨P.Y ^ 4, field_pow_ne_zero hY 4, ?_⟩
    cases P with | mk X Y Z =>
    dsimp only at hZ' hX hY
    subst hZ'; subst hX
    unfold rcbGenAdd negPt scalePt infPt
    dsimp only; congr 1 <;> grind
  · let x : F := P.X * P.Z⁻¹
    let y : F := P.Y * P.Z⁻¹
    have hZinv : P.Z * P.Z⁻¹ = 1 := Lean.Grind.Field.mul_inv_cancel hZ
    have hPscale : P = scalePt P.Z ⟨x, y, 1⟩ := by
      cases P; unfold scalePt; dsimp only [x, y]; congr 1 <;> grind
    have hNegScale : negPt P = scalePt P.Z (negPt ⟨x, y, 1⟩) := by
      rw [hPscale]; unfold negPt scalePt; congr 1 <;> grind
    have hxy : y ^ 2 = x ^ 3 + a * x + b := by
      have hc := hP.2
      unfold onCurve at hc
      have hsc : y ^ 2 - (x ^ 3 + a * x + b) =
          (P.Y ^ 2 * P.Z - (P.X ^ 3 + a * P.X * P.Z ^ 2 + b * P.Z ^ 3)) * (P.Z⁻¹) ^ 3 := by
        dsimp only [x, y]; grind
      grind
    let y3 : F := x ^ 6 + 5 * a * x ^ 4 + 20 * b * x ^ 3 - 5 * a ^ 2 * x ^ 2 - 4 * a * b * x - 8 * b ^ 2 - a ^ 3
    have hy3_ne : y3 ≠ 0 := by
      intro h0
      rcases y3_zero_gives_two_torsion h2 a b x h0 with ⟨x0, hx0⟩
      exact hNo2 x0 hx0
    have hR : rcbGenAdd a b P (negPt P) = scalePt (P.Z ^ 4 * y3) infPt := by
      calc rcbGenAdd a b P (negPt P)
          = rcbGenAdd a b (scalePt P.Z ⟨x, y, 1⟩) (scalePt P.Z (negPt ⟨x, y, 1⟩)) :=
              congr (congrArg (rcbGenAdd a b) hPscale) hNegScale
        _ = scalePt (P.Z ^ 2 * P.Z ^ 2) (rcbGenAdd a b ⟨x, y, 1⟩ (negPt ⟨x, y, 1⟩)) :=
              rcbGenAdd_scale a b P.Z P.Z ⟨x, y, 1⟩ (negPt ⟨x, y, 1⟩)
        _ = scalePt (P.Z ^ 2 * P.Z ^ 2) ⟨0, y3, 0⟩ := by
              rw [rcbGenAdd_neg_affine_eq a b x y hxy]
        _ = scalePt (P.Z ^ 4 * y3) infPt := by
              unfold scalePt infPt; dsimp only; congr 1 <;> grind
    exact ⟨P.Z ^ 4 * y3, field_mul_ne_zero (field_pow_ne_zero hZ 4) hy3_ne, hR⟩

/-! ### Pure `CommRing` Affine Chord & Tangent Identities -/

theorem affine_chord_onCurve_poly {F : Type u} [Lean.Grind.CommRing F]
    (a b x1 y1 x2 y2 : F)
    (h1 : y1 ^ 2 = x1 ^ 3 + a * x1 + b)
    (h2 : y2 ^ 2 = x2 ^ 3 + a * x2 + b) :
    let dx := x2 - x1
    let dy := y2 - y1
    let numX := dy ^ 2 - (x1 + x2) * dx ^ 2
    let numY := dy * (x1 * dx ^ 2 - numX) - y1 * dx ^ 3
    numY ^ 2 = numX ^ 3 + a * numX * dx ^ 4 + b * dx ^ 6 := by
  grind

theorem affine_tangent_onCurve_poly {F : Type u} [Lean.Grind.CommRing F]
    (a b x y : F) (h1 : y ^ 2 = x ^ 3 + a * x + b) :
    let d := 2 * y
    let t := 3 * x ^ 2 + a
    let numX := t ^ 2 - 2 * x * d ^ 2
    let numY := t * (x * d ^ 2 - numX) - y * d ^ 3
    numY ^ 2 = numX ^ 3 + a * numX * d ^ 4 + b * d ^ 6 := by
  grind

theorem rcb_chord_clear_x {F : Type u} [Lean.Grind.CommRing F]
    (a b x1 y1 x2 y2 : F)
    (h1 : y1 ^ 2 = x1 ^ 3 + a * x1 + b)
    (h2 : y2 ^ 2 = x2 ^ 3 + a * x2 + b) :
    let R := rcbGenAdd a b ⟨x1, y1, 1⟩ ⟨x2, y2, 1⟩
    R.X * (x2 - x1) ^ 2 = R.Z * ((y2 - y1) ^ 2 - (x1 + x2) * (x2 - x1) ^ 2) := by
  unfold rcbGenAdd; dsimp only; grind

theorem rcb_chord_clear_y {F : Type u} [Lean.Grind.CommRing F]
    (a b x1 y1 x2 y2 : F)
    (h1 : y1 ^ 2 = x1 ^ 3 + a * x1 + b)
    (h2 : y2 ^ 2 = x2 ^ 3 + a * x2 + b) :
    let R := rcbGenAdd a b ⟨x1, y1, 1⟩ ⟨x2, y2, 1⟩
    R.Y * (x2 - x1) ^ 3 =
      R.Z * ((y2 - y1) * (x1 * (x2 - x1) ^ 2 - ((y2 - y1) ^ 2 - (x1 + x2) * (x2 - x1) ^ 2)) -
             y1 * (x2 - x1) ^ 3) := by
  unfold rcbGenAdd; dsimp only; grind

theorem rcb_tangent_clear_x {F : Type u} [Lean.Grind.CommRing F]
    (a b x y : F) (h1 : y ^ 2 = x ^ 3 + a * x + b) :
    let R := rcbGenAdd a b ⟨x, y, 1⟩ ⟨x, y, 1⟩
    R.X * (2 * y) ^ 2 = R.Z * ((3 * x ^ 2 + a) ^ 2 - 2 * x * (2 * y) ^ 2) := by
  unfold rcbGenAdd; dsimp only; grind

theorem rcb_tangent_clear_y {F : Type u} [Lean.Grind.CommRing F]
    (a b x y : F) (h1 : y ^ 2 = x ^ 3 + a * x + b) :
    let R := rcbGenAdd a b ⟨x, y, 1⟩ ⟨x, y, 1⟩
    R.Y * (2 * y) ^ 3 =
      R.Z * ((3 * x ^ 2 + a) * (x * (2 * y) ^ 2 - ((3 * x ^ 2 + a) ^ 2 - 2 * x * (2 * y) ^ 2)) -
             y * (2 * y) ^ 3) := by
  unfold rcbGenAdd; dsimp only; grind

/-- **Exact `Z₃` completeness identity for distinct finite points:**
    For `P = (x₁, y₁, 1)` and `Q = (x₂, y₂, 1)` on `E_{a,b}`, the output `Z`-coordinate
    of `rcbGenAdd` equals the cleared `y`-numerator of `P - Q = P + (-Q)`.
    Consequently `Z₃ = 0` with `x₁ ≠ x₂` forces `P - Q` to be a 2-torsion point,
    contradicting `NoTwoTorsion a b`. -/
theorem rcb_chord_z_eq_diff_numY {F : Type u} [Lean.Grind.CommRing F]
    (a b x1 y1 x2 y2 : F)
    (h1 : y1 ^ 2 = x1 ^ 3 + a * x1 + b)
    (h2 : y2 ^ 2 = x2 ^ 3 + a * x2 + b) :
    let dx := x2 - x1
    let dy := (-y2) - y1
    let numX := dy ^ 2 - (x1 + x2) * dx ^ 2
    let numY := dy * (x1 * dx ^ 2 - numX) - y1 * dx ^ 3
    (rcbGenAdd a b ⟨x1, y1, 1⟩ ⟨x2, y2, 1⟩).Z = numY := by
  unfold rcbGenAdd; dsimp only; grind

/-- **Exact `Z₃` completeness identity for doubling:**
    For `P = (x, y, 1)` on `E_{a,b}`, `(rcbGenAdd a b P P).Z = 8 · y³`. -/
theorem rcb_double_z_eq {F : Type u} [Lean.Grind.CommRing F]
    (a b x y : F) (h1 : y ^ 2 = x ^ 3 + a * x + b) :
    (rcbGenAdd a b ⟨x, y, 1⟩ ⟨x, y, 1⟩).Z = 8 * y ^ 3 := by
  unfold rcbGenAdd; dsimp only; grind

/-- **Unconditional RCB completeness (`Z₃ ≠ 0`) for distinct-x finite points:**
    Under `NoTwoTorsion a b`, the output `Z`-coordinate of `rcbGenAdd a b P Q` is
    strictly non-zero whenever `P, Q` are finite (`Z ≠ 0`) with `x₁ ≠ x₂`.
    This discharges the completeness condition rather than assuming it. -/
theorem rcbGenAdd_z_ne_zero_chord {F : Type u} [Lean.Grind.Field F] {a b : F}
    (hNo2 : NoTwoTorsion a b) {P Q : ProjPt F}
    (hP : onCurve a b P) (hQ : onCurve a b Q)
    (hPZ : P.Z ≠ 0) (hQZ : Q.Z ≠ 0)
    (hne : Q.X * Q.Z⁻¹ ≠ P.X * P.Z⁻¹) :
    (rcbGenAdd a b P Q).Z ≠ 0 := by
  let x1 : F := P.X * P.Z⁻¹
  let y1 : F := P.Y * P.Z⁻¹
  let x2 : F := Q.X * Q.Z⁻¹
  let y2 : F := Q.Y * Q.Z⁻¹
  have hPZinv : P.Z * P.Z⁻¹ = 1 := Lean.Grind.Field.mul_inv_cancel hPZ
  have hQZinv : Q.Z * Q.Z⁻¹ = 1 := Lean.Grind.Field.mul_inv_cancel hQZ
  have hPeq : P = scalePt P.Z ⟨x1, y1, 1⟩ := by
    cases P; unfold scalePt; dsimp only [x1, y1]; congr 1 <;> grind
  have hQeq : Q = scalePt Q.Z ⟨x2, y2, 1⟩ := by
    cases Q; unfold scalePt; dsimp only [x2, y2]; congr 1 <;> grind
  have h1 : y1 ^ 2 = x1 ^ 3 + a * x1 + b := by
    unfold onCurve at hP
    have hsc : y1 ^ 2 - (x1 ^ 3 + a * x1 + b) =
        (P.Y ^ 2 * P.Z - (P.X ^ 3 + a * P.X * P.Z ^ 2 + b * P.Z ^ 3)) * (P.Z⁻¹) ^ 3 := by
      dsimp only [x1, y1]; grind
    grind
  have h2eq : y2 ^ 2 = x2 ^ 3 + a * x2 + b := by
    unfold onCurve at hQ
    have hsc : y2 ^ 2 - (x2 ^ 3 + a * x2 + b) =
        (Q.Y ^ 2 * Q.Z - (Q.X ^ 3 + a * Q.X * Q.Z ^ 2 + b * Q.Z ^ 3)) * (Q.Z⁻¹) ^ 3 := by
      dsimp only [x2, y2]; grind
    grind
  have h2neg : (-y2) ^ 2 = x2 ^ 3 + a * x2 + b := by grind
  let R0 := rcbGenAdd a b ⟨x1, y1, 1⟩ ⟨x2, y2, 1⟩
  let c : F := P.Z ^ 2 * Q.Z ^ 2
  have hc : c ≠ 0 := field_mul_ne_zero (field_pow_ne_zero hPZ 2) (field_pow_ne_zero hQZ 2)
  have hR_sc : rcbGenAdd a b P Q = scalePt c R0 :=
    (congr (congrArg (rcbGenAdd a b) hPeq) hQeq).trans
      (rcbGenAdd_scale a b P.Z Q.Z ⟨x1, y1, 1⟩ ⟨x2, y2, 1⟩)
  intro hRZ
  have hR0Z : R0.Z = 0 := by
    have hprod : c * R0.Z = 0 := by
      have : (rcbGenAdd a b P Q).Z = c * R0.Z := by rw [hR_sc]; rfl
      rw [← this]; exact hRZ
    by_cases h0 : R0.Z = 0
    · exact h0
    · exact absurd hprod (field_mul_ne_zero hc h0)
  have hZeq := rcb_chord_z_eq_diff_numY a b x1 y1 x2 y2 h1 h2eq
  have hPoly := affine_chord_onCurve_poly a b x1 y1 x2 (-y2) h1 h2neg
  dsimp only at hZeq hPoly
  let dx : F := x2 - x1
  let dy : F := (-y2) - y1
  let numX : F := dy ^ 2 - (x1 + x2) * dx ^ 2
  have hdx : dx ≠ 0 := by intro h; exact hne (by grind)
  have hdx2 : dx ^ 2 ≠ 0 := field_pow_ne_zero hdx 2
  have hnumY0 : dy * (x1 * dx ^ 2 - numX) - y1 * dx ^ 3 = 0 := by
    rw [← hZeq]; exact hR0Z
  have hCubic0 : numX ^ 3 + a * numX * (dx ^ 2) ^ 2 + b * (dx ^ 2) ^ 3 = 0 := by
    have hD4 : (dx ^ 2) ^ 2 = dx ^ 4 := by grind
    have hD6 : (dx ^ 2) ^ 3 = dx ^ 6 := by grind
    rw [hD4, hD6]
    have h0sq : (dy * (x1 * dx ^ 2 - numX) - y1 * dx ^ 3) ^ 2 = 0 := by rw [hnumY0]; grind
    grind
  have hRoot : (numX * (dx ^ 2)⁻¹) ^ 3 + a * (numX * (dx ^ 2)⁻¹) + b = 0 := by
    rw [cubic_scale_inv a b numX (dx ^ 2) hdx2, hCubic0]; grind
  exact hNo2 (numX * (dx ^ 2)⁻¹) hRoot

/-- **Unconditional RCB completeness (`Z₃ ≠ 0`) for finite point doubling:**
    Under `2 ≠ 0` and `NoTwoTorsion a b`, doubling any finite curve point produces `Z₃ ≠ 0`. -/
theorem rcbGenAdd_z_ne_zero_tangent {F : Type u} [Lean.Grind.Field F] (h2 : (2 : F) ≠ 0)
    {a b : F} (hNo2 : NoTwoTorsion a b) {P : ProjPt F}
    (hP : onCurve a b P) (hPZ : P.Z ≠ 0) :
    (rcbGenAdd a b P P).Z ≠ 0 := by
  let x1 : F := P.X * P.Z⁻¹
  let y1 : F := P.Y * P.Z⁻¹
  have hPZinv : P.Z * P.Z⁻¹ = 1 := Lean.Grind.Field.mul_inv_cancel hPZ
  have hPeq : P = scalePt P.Z ⟨x1, y1, 1⟩ := by
    cases P; unfold scalePt; dsimp only [x1, y1]; congr 1 <;> grind
  have h1 : y1 ^ 2 = x1 ^ 3 + a * x1 + b := by
    unfold onCurve at hP
    have hsc : y1 ^ 2 - (x1 ^ 3 + a * x1 + b) =
        (P.Y ^ 2 * P.Z - (P.X ^ 3 + a * P.X * P.Z ^ 2 + b * P.Z ^ 3)) * (P.Z⁻¹) ^ 3 := by
      dsimp only [x1, y1]; grind
    grind
  have hPY : P.Y ≠ 0 := finite_pt_y_ne_zero hNo2 hP hPZ
  have hPZinv_ne : P.Z⁻¹ ≠ 0 := by
    intro h; rw [h] at hPZinv; exact (@Lean.Grind.Field.zero_ne_one F _) (by grind)
  have hy1 : y1 ≠ 0 := field_mul_ne_zero hPY hPZinv_ne
  have h8 : (8 : F) ≠ 0 := by
    have : (8 : F) = 2 * (2 * 2) := by grind
    rw [this]; exact field_mul_ne_zero h2 (field_mul_ne_zero h2 h2)
  have hc : P.Z ^ 2 * P.Z ^ 2 ≠ 0 :=
    field_mul_ne_zero (field_pow_ne_zero hPZ 2) (field_pow_ne_zero hPZ 2)
  have hR_sc : rcbGenAdd a b P P = scalePt (P.Z ^ 2 * P.Z ^ 2) (rcbGenAdd a b ⟨x1, y1, 1⟩ ⟨x1, y1, 1⟩) :=
    (congr (congrArg (rcbGenAdd a b) hPeq) hPeq).trans
      (rcbGenAdd_scale a b P.Z P.Z ⟨x1, y1, 1⟩ ⟨x1, y1, 1⟩)
  have hZ : (rcbGenAdd a b P P).Z = (P.Z ^ 2 * P.Z ^ 2) * (8 * y1 ^ 3) := by
    rw [hR_sc]; unfold scalePt; dsimp only; rw [rcb_double_z_eq a b x1 y1 h1]
  rw [hZ]
  exact field_mul_ne_zero hc (field_mul_ne_zero h8 (field_pow_ne_zero hy1 3))

/-- Helper: given cleared-denominator identities `X·D² = Z·numX`, `Y·D³ = Z·numY`,
    and `numY² = numX³ + a·numX·D⁴ + b·D⁶` with `D ≠ 0`, `(X, Y, Z)` lies on `E_{a,b}`. -/
theorem onCurve_of_cleared_affine {F : Type u} [Lean.Grind.Field F]
    (a b X Y Z D numX numY : F) (hD : D ≠ 0)
    (hX : X * D ^ 2 = Z * numX)
    (hY : Y * D ^ 3 = Z * numY)
    (hC : numY ^ 2 = numX ^ 3 + a * numX * D ^ 4 + b * D ^ 6) :
    onCurve a b ⟨X, Y, Z⟩ := by
  unfold onCurve; dsimp only
  have hD6 : D ^ 6 ≠ 0 := field_pow_ne_zero hD 6
  have hMul : (Y ^ 2 * Z - (X ^ 3 + a * X * Z ^ 2 + b * Z ^ 3)) * D ^ 6 = 0 := by
    have hLHS : Y ^ 2 * Z * D ^ 6 = Z ^ 3 * numY ^ 2 := by
      have : Y ^ 2 * D ^ 6 = (Y * D ^ 3) ^ 2 := by grind
      calc Y ^ 2 * Z * D ^ 6 = Z * (Y ^ 2 * D ^ 6) := by grind
        _ = Z * (Y * D ^ 3) ^ 2 := by rw [this]
        _ = Z * (Z * numY) ^ 2 := by rw [hY]
        _ = Z ^ 3 * numY ^ 2 := by grind
    have hX3 : X ^ 3 * D ^ 6 = Z ^ 3 * numX ^ 3 := by
      have : X ^ 3 * D ^ 6 = (X * D ^ 2) ^ 3 := by grind
      rw [this, hX]; grind
    have hXZ2 : a * X * Z ^ 2 * D ^ 6 = Z ^ 3 * (a * numX * D ^ 4) := by
      calc a * X * Z ^ 2 * D ^ 6 = a * (X * D ^ 2) * Z ^ 2 * D ^ 4 := by grind
        _ = a * (Z * numX) * Z ^ 2 * D ^ 4 := by rw [hX]
        _ = Z ^ 3 * (a * numX * D ^ 4) := by grind
    calc (Y ^ 2 * Z - (X ^ 3 + a * X * Z ^ 2 + b * Z ^ 3)) * D ^ 6
        = Y ^ 2 * Z * D ^ 6 - (X ^ 3 * D ^ 6 + a * X * Z ^ 2 * D ^ 6 + b * Z ^ 3 * D ^ 6) := by grind
      _ = Z ^ 3 * numY ^ 2 - (Z ^ 3 * numX ^ 3 + Z ^ 3 * (a * numX * D ^ 4) + b * Z ^ 3 * D ^ 6) := by
            rw [hLHS, hX3, hXZ2]
      _ = Z ^ 3 * (numY ^ 2 - (numX ^ 3 + a * numX * D ^ 4 + b * D ^ 6)) := by grind
      _ = 0 := by rw [hC]; grind
  have hinv := Lean.Grind.Field.mul_inv_cancel hD6
  have : (Y ^ 2 * Z - (X ^ 3 + a * X * Z ^ 2 + b * Z ^ 3)) * D ^ 6 * (D ^ 6)⁻¹ = 0 := by
    rw [hMul]; grind
  grind

/-- **Closure on the projective curve (a):**
    For ALL points `P, Q` on `E_{a,b}` (over any field with `2 ≠ 0`),
    `rcbGenAdd a b P Q` lies on `E_{a,b}`. -/
theorem rcbGenAdd_onCurve {F : Type u} [Lean.Grind.Field F] (h2 : (2 : F) ≠ 0) {a b : F}
    {P Q : ProjPt F} (hP : onCurve a b P) (hQ : onCurve a b Q) :
    onCurve a b (rcbGenAdd a b P Q) := by
  by_cases hPZ : P.Z = 0
  · have hPX : P.X = 0 := by
      unfold onCurve at hP; rw [hPZ] at hP
      exact field_eq_zero_of_pow_three_eq_zero (by grind)
    have hPeq : P = scalePt P.Y infPt := by
      cases P; unfold scalePt infPt; dsimp only at hPZ hPX; congr 1 <;> grind
    rw [hPeq, rcbGenAdd_comm]
    have hsc := rcbGenAdd_scale a b 1 P.Y Q infPt
    have h1Q : scalePt 1 Q = Q := by cases Q; unfold scalePt; congr 1 <;> grind
    rw [h1Q, rcbGenAdd_inf_right_eq] at hsc
    rw [hsc]
    exact onCurve_scale _ (onCurve_scale _ hQ)
  · by_cases hQZ : Q.Z = 0
    · have hQX : Q.X = 0 := by
        unfold onCurve at hQ; rw [hQZ] at hQ
        exact field_eq_zero_of_pow_three_eq_zero (by grind)
      have hQeq : Q = scalePt Q.Y infPt := by
        cases Q; unfold scalePt infPt; dsimp only at hQZ hQX; congr 1 <;> grind
      rw [hQeq]
      have hsc := rcbGenAdd_scale a b 1 Q.Y P infPt
      have h1P : scalePt 1 P = P := by cases P; unfold scalePt; congr 1 <;> grind
      rw [h1P, rcbGenAdd_inf_right_eq] at hsc
      rw [hsc]
      exact onCurve_scale _ (onCurve_scale _ hP)
    · -- Both P.Z ≠ 0 and Q.Z ≠ 0: scale to normalized affine representatives (x1, y1, 1) and (x2, y2, 1)
      let x1 : F := P.X * P.Z⁻¹
      let y1 : F := P.Y * P.Z⁻¹
      let x2 : F := Q.X * Q.Z⁻¹
      let y2 : F := Q.Y * Q.Z⁻¹
      have hPZinv : P.Z * P.Z⁻¹ = 1 := Lean.Grind.Field.mul_inv_cancel hPZ
      have hQZinv : Q.Z * Q.Z⁻¹ = 1 := Lean.Grind.Field.mul_inv_cancel hQZ
      have hPeq : P = scalePt P.Z ⟨x1, y1, 1⟩ := by
        cases P; unfold scalePt; dsimp only [x1, y1]; congr 1 <;> grind
      have hQeq : Q = scalePt Q.Z ⟨x2, y2, 1⟩ := by
        cases Q; unfold scalePt; dsimp only [x2, y2]; congr 1 <;> grind
      have h1 : y1 ^ 2 = x1 ^ 3 + a * x1 + b := by
        unfold onCurve at hP
        have hsc : y1 ^ 2 - (x1 ^ 3 + a * x1 + b) =
            (P.Y ^ 2 * P.Z - (P.X ^ 3 + a * P.X * P.Z ^ 2 + b * P.Z ^ 3)) * (P.Z⁻¹) ^ 3 := by
          dsimp only [x1, y1]; grind
        grind
      have h2eq : y2 ^ 2 = x2 ^ 3 + a * x2 + b := by
        unfold onCurve at hQ
        have hsc : y2 ^ 2 - (x2 ^ 3 + a * x2 + b) =
            (Q.Y ^ 2 * Q.Z - (Q.X ^ 3 + a * Q.X * Q.Z ^ 2 + b * Q.Z ^ 3)) * (Q.Z⁻¹) ^ 3 := by
          dsimp only [x2, y2]; grind
        grind
      rw [hPeq, hQeq, rcbGenAdd_scale]
      apply onCurve_scale
      by_cases hdx : x2 - x1 = 0
      · have hx : x2 = x1 := by grind
        rw [hx] at h2eq ⊢
        have hy2 : (y2 - y1) * (y2 + y1) = 0 := by grind
        by_cases hyeq : y2 = y1
        · rw [hyeq]
          by_cases hy0 : y1 = 0
          · -- 2-torsion doubling: X3 = 0, Z3 = 0, trivially on curve
            rw [hy0]; unfold onCurve rcbGenAdd; dsimp only; grind
          · have h2y : 2 * y1 ≠ 0 := field_mul_ne_zero h2 hy0
            exact onCurve_of_cleared_affine a b
              (rcbGenAdd a b ⟨x1, y1, 1⟩ ⟨x1, y1, 1⟩).X
              (rcbGenAdd a b ⟨x1, y1, 1⟩ ⟨x1, y1, 1⟩).Y
              (rcbGenAdd a b ⟨x1, y1, 1⟩ ⟨x1, y1, 1⟩).Z
              (2 * y1)
              ((3 * x1 ^ 2 + a) ^ 2 - 2 * x1 * (2 * y1) ^ 2)
              ((3 * x1 ^ 2 + a) * (x1 * (2 * y1) ^ 2 - ((3 * x1 ^ 2 + a) ^ 2 - 2 * x1 * (2 * y1) ^ 2)) - y1 * (2 * y1) ^ 3)
              h2y
              (rcb_tangent_clear_x a b x1 y1 h1)
              (rcb_tangent_clear_y a b x1 y1 h1)
              (affine_tangent_onCurve_poly a b x1 y1 h1)
        · -- Inverse case: y2 = -y1
          have hyn : y2 = -y1 := by
            have hsub : y2 - y1 ≠ 0 := by intro h; exact hyeq (by grind)
            have hinv := Lean.Grind.Field.mul_inv_cancel hsub
            have : (y2 - y1)⁻¹ * ((y2 - y1) * (y2 + y1)) = 0 := by rw [hy2]; grind
            grind
          rw [hyn]
          have hNeg : (⟨x1, -y1, 1⟩ : ProjPt F) = negPt ⟨x1, y1, 1⟩ := rfl
          rw [hNeg, rcbGenAdd_neg_affine_eq a b x1 y1 h1]
          unfold onCurve; dsimp only; grind
      · exact onCurve_of_cleared_affine a b
          (rcbGenAdd a b ⟨x1, y1, 1⟩ ⟨x2, y2, 1⟩).X
          (rcbGenAdd a b ⟨x1, y1, 1⟩ ⟨x2, y2, 1⟩).Y
          (rcbGenAdd a b ⟨x1, y1, 1⟩ ⟨x2, y2, 1⟩).Z
          (x2 - x1)
          ((y2 - y1) ^ 2 - (x1 + x2) * (x2 - x1) ^ 2)
          ((y2 - y1) * (x1 * (x2 - x1) ^ 2 - ((y2 - y1) ^ 2 - (x1 + x2) * (x2 - x1) ^ 2)) - y1 * (x2 - x1) ^ 3)
          hdx
          (rcb_chord_clear_x a b x1 y1 x2 y2 h1 h2eq)
          (rcb_chord_clear_y a b x1 y1 x2 y2 h1 h2eq)
          (affine_chord_onCurve_poly a b x1 y1 x2 y2 h1 h2eq)

/-- **Projective closure excluding `(0, 0, 0)` (`onCurveProj`):**
    Under `2 ≠ 0` and `NoTwoTorsion a b`, `rcbGenAdd a b P Q` is ALWAYS a valid non-zero
    projective point on `E_{a,b}` (never produces the degenerate triple `(0, 0, 0)`). -/
theorem rcbGenAdd_onCurveProj {F : Type u} [Lean.Grind.Field F] (h2 : (2 : F) ≠ 0) {a b : F}
    (hNo2 : NoTwoTorsion a b) {P Q : ProjPt F}
    (hP : onCurveProj a b P) (hQ : onCurveProj a b Q) :
    onCurveProj a b (rcbGenAdd a b P Q) := by
  refine ⟨?_, rcbGenAdd_onCurve h2 hP.2 hQ.2⟩
  by_cases hPZ : P.Z = 0
  · rcases (inf_characterization hP).mp hPZ with ⟨hPZ', hPX, hPY⟩
    have hPeq : P = scalePt P.Y infPt := by
      cases P; unfold scalePt infPt; dsimp only at hPZ' hPX; congr 1 <;> grind
    have hQY : Q.Y ≠ 0 := valid_pt_y_ne_zero hNo2 hQ
    have h1Q : scalePt 1 Q = Q := by cases Q; unfold scalePt; congr 1 <;> grind
    have hR : rcbGenAdd a b P Q = scalePt (P.Y ^ 2 * Q.Y) Q := by
      have hsc := rcbGenAdd_scale a b 1 P.Y Q infPt
      rw [h1Q, rcbGenAdd_inf_right_eq] at hsc
      calc rcbGenAdd a b P Q
          = rcbGenAdd a b (scalePt P.Y infPt) Q := by rw [← hPeq]
        _ = rcbGenAdd a b Q (scalePt P.Y infPt) := rcbGenAdd_comm a b _ _
        _ = scalePt (1 ^ 2 * P.Y ^ 2) (scalePt Q.Y Q) := hsc
        _ = scalePt (P.Y ^ 2 * Q.Y) Q := by
            cases Q; unfold scalePt; dsimp only; congr 1 <;> grind
    rw [hR]
    exact (onCurveProj_scale (field_mul_ne_zero (field_pow_ne_zero hPY 2) hQY) hQ).1
  · by_cases hQZ : Q.Z = 0
    · rcases (inf_characterization hQ).mp hQZ with ⟨hQZ', hQX, hQY⟩
      have hQeq : Q = scalePt Q.Y infPt := by
        cases Q; unfold scalePt infPt; dsimp only at hQZ' hQX; congr 1 <;> grind
      have hPY : P.Y ≠ 0 := valid_pt_y_ne_zero hNo2 hP
      have h1P : scalePt 1 P = P := by cases P; unfold scalePt; congr 1 <;> grind
      have hR : rcbGenAdd a b P Q = scalePt (Q.Y ^ 2 * P.Y) P := by
        have hsc := rcbGenAdd_scale a b 1 Q.Y P infPt
        rw [h1P, rcbGenAdd_inf_right_eq] at hsc
        calc rcbGenAdd a b P Q
            = rcbGenAdd a b P (scalePt Q.Y infPt) := by rw [← hQeq]
          _ = scalePt (1 ^ 2 * Q.Y ^ 2) (scalePt P.Y P) := hsc
          _ = scalePt (Q.Y ^ 2 * P.Y) P := by
              cases P; unfold scalePt; dsimp only; congr 1 <;> grind
      rw [hR]
      exact (onCurveProj_scale (field_mul_ne_zero (field_pow_ne_zero hQY 2) hPY) hP).1
    · by_cases hne : Q.X * Q.Z⁻¹ ≠ P.X * P.Z⁻¹
      · exact Or.inr (Or.inr (rcbGenAdd_z_ne_zero_chord hNo2 hP.2 hQ.2 hPZ hQZ hne))
      · have hx_eq : Q.X * Q.Z⁻¹ = P.X * P.Z⁻¹ := Classical.byContradiction (fun h => hne h)
        let x1 : F := P.X * P.Z⁻¹
        let y1 : F := P.Y * P.Z⁻¹
        let y2 : F := Q.Y * Q.Z⁻¹
        have hPZinv : P.Z * P.Z⁻¹ = 1 := Lean.Grind.Field.mul_inv_cancel hPZ
        have hQZinv : Q.Z * Q.Z⁻¹ = 1 := Lean.Grind.Field.mul_inv_cancel hQZ
        have h1 : y1 ^ 2 = x1 ^ 3 + a * x1 + b := by
          have hc := hP.2; unfold onCurve at hc
          have hsc : y1 ^ 2 - (x1 ^ 3 + a * x1 + b) =
              (P.Y ^ 2 * P.Z - (P.X ^ 3 + a * P.X * P.Z ^ 2 + b * P.Z ^ 3)) * (P.Z⁻¹) ^ 3 := by
            dsimp only [x1, y1]; grind
          grind
        have h2eq : y2 ^ 2 = x1 ^ 3 + a * x1 + b := by
          have hc := hQ.2; unfold onCurve at hc
          have hsc : y2 ^ 2 - ((Q.X * Q.Z⁻¹) ^ 3 + a * (Q.X * Q.Z⁻¹) + b) =
              (Q.Y ^ 2 * Q.Z - (Q.X ^ 3 + a * Q.X * Q.Z ^ 2 + b * Q.Z ^ 3)) * (Q.Z⁻¹) ^ 3 := by
            dsimp only [y2]; grind
          rw [hx_eq] at hsc; grind
        have hPZinv_ne : P.Z⁻¹ ≠ 0 := by
          intro h; rw [h] at hPZinv; exact (@Lean.Grind.Field.zero_ne_one F _) (by grind)
        let lam : F := Q.Z * P.Z⁻¹
        have hlam : lam ≠ 0 := field_mul_ne_zero hQZ hPZinv_ne
        by_cases hyeq : y2 = y1
        · have hQx : Q.X = lam * P.X := by
            calc Q.X = (Q.X * Q.Z⁻¹) * Q.Z := by grind
              _ = (P.X * P.Z⁻¹) * Q.Z := by rw [hx_eq]
              _ = lam * P.X := by dsimp only [lam]; grind
          have hQy : Q.Y = lam * P.Y := by
            calc Q.Y = (Q.Y * Q.Z⁻¹) * Q.Z := by grind
              _ = (P.Y * P.Z⁻¹) * Q.Z := by exact congrArg (· * Q.Z) hyeq
              _ = lam * P.Y := by dsimp only [lam]; grind
          have hQz : Q.Z = lam * P.Z := by dsimp only [lam]; grind
          have hQ_eq : Q = scalePt lam P := by
            cases P; cases Q; unfold scalePt; dsimp only at hQx hQy hQz
            exact congr (congr (congrArg ProjPt.mk hQx) hQy) hQz
          have h1P : scalePt 1 P = P := by cases P; unfold scalePt; congr 1 <;> grind
          have hsc := rcbGenAdd_scale a b 1 lam P P
          rw [h1P, ← hQ_eq] at hsc
          have hZPP := rcbGenAdd_z_ne_zero_tangent h2 hNo2 hP.2 hPZ
          have hZ : (rcbGenAdd a b P Q).Z = (1 ^ 2 * lam ^ 2) * (rcbGenAdd a b P P).Z := by
            rw [hsc]; rfl
          refine Or.inr (Or.inr ?_)
          rw [hZ]
          exact field_mul_ne_zero
            (field_mul_ne_zero (field_pow_ne_zero (Ne.symm Lean.Grind.Field.zero_ne_one) 2)
              (field_pow_ne_zero hlam 2)) hZPP
        · have hyn : y2 = -y1 := by
            have hy2 : (y2 - y1) * (y2 + y1) = 0 := by grind
            have hsub : y2 - y1 ≠ 0 := by intro h; exact hyeq (by grind)
            have hinv := Lean.Grind.Field.mul_inv_cancel hsub
            have : (y2 - y1)⁻¹ * ((y2 - y1) * (y2 + y1)) = 0 := by rw [hy2]; grind
            grind
          have hQx : Q.X = lam * P.X := by
            calc Q.X = (Q.X * Q.Z⁻¹) * Q.Z := by grind
              _ = (P.X * P.Z⁻¹) * Q.Z := by rw [hx_eq]
              _ = lam * P.X := by dsimp only [lam]; grind
          have hQy : Q.Y = lam * (-P.Y) := by
            calc Q.Y = (Q.Y * Q.Z⁻¹) * Q.Z := by grind
              _ = (-(P.Y * P.Z⁻¹)) * Q.Z := by exact congrArg (· * Q.Z) hyn
              _ = lam * (-P.Y) := by dsimp only [lam]; grind
          have hQz : Q.Z = lam * P.Z := by dsimp only [lam]; grind
          have hQ_eq : Q = scalePt lam (negPt P) := by
            cases P; cases Q; unfold scalePt negPt; dsimp only at hQx hQy hQz
            exact congr (congr (congrArg ProjPt.mk hQx) hQy) hQz
          have h1P : scalePt 1 P = P := by cases P; unfold scalePt; congr 1 <;> grind
          have hsc := rcbGenAdd_scale a b 1 lam P (negPt P)
          rw [h1P, ← hQ_eq] at hsc
          rcases rcbGenAdd_add_neg h2 hNo2 hP with ⟨mu, hmu, hEq⟩
          have hY : (rcbGenAdd a b P Q).Y = (1 ^ 2 * lam ^ 2) * mu := by
            rw [hsc, hEq]; unfold scalePt infPt; dsimp only; grind
          refine Or.inr (Or.inl ?_)
          rw [hY]
          exact field_mul_ne_zero
            (field_mul_ne_zero (field_pow_ne_zero (Ne.symm Lean.Grind.Field.zero_ne_one) 2)
              (field_pow_ne_zero hlam 2)) hmu

/-- Helper converting cleared-denominator `X·D² = Z·numX`, `Y·D³ = Z·numY` to affine ratio equalities. -/
theorem affine_coords_of_cleared {F : Type u} [Lean.Grind.Field F]
    (X Y Z D x1 x2 y1 dy : F) (hZ : Z ≠ 0) (hD : D ≠ 0)
    (hX : X * D ^ 2 = Z * (dy ^ 2 - (x1 + x2) * D ^ 2))
    (hY : Y * D ^ 3 = Z * (dy * (x1 * D ^ 2 - (dy ^ 2 - (x1 + x2) * D ^ 2)) - y1 * D ^ 3)) :
    let m := dy * D⁻¹
    let x3 := m ^ 2 - x1 - x2
    let y3 := m * (x1 - x3) - y1
    X * Z⁻¹ = x3 ∧ Y * Z⁻¹ = y3 := by
  intro m x3 y3
  have hZinv : Z * Z⁻¹ = 1 := Lean.Grind.Field.mul_inv_cancel hZ
  have hDinv : D * D⁻¹ = 1 := Lean.Grind.Field.mul_inv_cancel hD
  have hD2 : D ^ 2 ≠ 0 := field_pow_ne_zero hD 2
  have hD3 : D ^ 3 ≠ 0 := field_pow_ne_zero hD 3
  have hD2inv : D ^ 2 * (D ^ 2)⁻¹ = 1 := Lean.Grind.Field.mul_inv_cancel hD2
  have hD3inv : D ^ 3 * (D ^ 3)⁻¹ = 1 := Lean.Grind.Field.mul_inv_cancel hD3
  constructor
  · have h1 : (X * Z⁻¹ - x3) * D ^ 2 = 0 := by
      dsimp only [x3, m]
      have hm2 : (dy * D⁻¹) ^ 2 * D ^ 2 = dy ^ 2 := by grind
      have hXZ : X * Z⁻¹ * D ^ 2 = dy ^ 2 - (x1 + x2) * D ^ 2 := by
        calc X * Z⁻¹ * D ^ 2 = (X * D ^ 2) * Z⁻¹ := by grind
          _ = (Z * (dy ^ 2 - (x1 + x2) * D ^ 2)) * Z⁻¹ := by rw [hX]
          _ = dy ^ 2 - (x1 + x2) * D ^ 2 := by grind
      grind
    have : (X * Z⁻¹ - x3) * D ^ 2 * (D ^ 2)⁻¹ = 0 := by rw [h1]; grind
    grind
  · have h2 : (Y * Z⁻¹ - y3) * D ^ 3 = 0 := by
      dsimp only [y3, x3, m]
      have hm1 : (dy * D⁻¹) * D = dy := by grind
      have hm3 : (dy * D⁻¹) ^ 3 * D ^ 3 = dy ^ 3 := by grind
      have hYZ : Y * Z⁻¹ * D ^ 3 =
          dy * (x1 * D ^ 2 - (dy ^ 2 - (x1 + x2) * D ^ 2)) - y1 * D ^ 3 := by
        calc Y * Z⁻¹ * D ^ 3 = (Y * D ^ 3) * Z⁻¹ := by grind
          _ = (Z * (dy * (x1 * D ^ 2 - (dy ^ 2 - (x1 + x2) * D ^ 2)) - y1 * D ^ 3)) * Z⁻¹ := by rw [hY]
          _ = dy * (x1 * D ^ 2 - (dy ^ 2 - (x1 + x2) * D ^ 2)) - y1 * D ^ 3 := by grind
      grind
    have : (Y * Z⁻¹ - y3) * D ^ 3 * (D ^ 3)⁻¹ = 0 := by rw [h2]; grind
    grind

/-- **Affine chord agreement (e, `P ≠ ±Q`):**
    When `Z₁, Z₂, Z₃ ≠ 0` and `x₁ ≠ x₂`, the affine coordinates of `rcbGenAdd a b P Q`
    equal the exact chord formula `m = (y₂ - y₁)/(x₂ - x₁)`, `x₃ = m² - x₁ - x₂`,
    `y₃ = m(x₁ - x₃) - y₁`. -/
theorem rcbGenAdd_affine_chord {F : Type u} [Lean.Grind.Field F] {a b : F}
    {P Q : ProjPt F} (hP : onCurve a b P) (hQ : onCurve a b Q)
    (hPZ : P.Z ≠ 0) (hQZ : Q.Z ≠ 0)
    (hRZ : (rcbGenAdd a b P Q).Z ≠ 0)
    (hne : Q.X * Q.Z⁻¹ ≠ P.X * P.Z⁻¹) :
    let x1 := P.X * P.Z⁻¹
    let y1 := P.Y * P.Z⁻¹
    let x2 := Q.X * Q.Z⁻¹
    let y2 := Q.Y * Q.Z⁻¹
    let m := (y2 - y1) * (x2 - x1)⁻¹
    let x3 := m ^ 2 - x1 - x2
    let y3 := m * (x1 - x3) - y1
    let R := rcbGenAdd a b P Q
    R.X * R.Z⁻¹ = x3 ∧ R.Y * R.Z⁻¹ = y3 := by
  intro x1 y1 x2 y2 m x3 y3 R
  have hPZinv : P.Z * P.Z⁻¹ = 1 := Lean.Grind.Field.mul_inv_cancel hPZ
  have hQZinv : Q.Z * Q.Z⁻¹ = 1 := Lean.Grind.Field.mul_inv_cancel hQZ
  have hPeq : P = scalePt P.Z ⟨x1, y1, 1⟩ := by
    cases P; unfold scalePt; dsimp only [x1, y1]; congr 1 <;> grind
  have hQeq : Q = scalePt Q.Z ⟨x2, y2, 1⟩ := by
    cases Q; unfold scalePt; dsimp only [x2, y2]; congr 1 <;> grind
  have h1 : y1 ^ 2 = x1 ^ 3 + a * x1 + b := by
    unfold onCurve at hP
    have hsc : y1 ^ 2 - (x1 ^ 3 + a * x1 + b) =
        (P.Y ^ 2 * P.Z - (P.X ^ 3 + a * P.X * P.Z ^ 2 + b * P.Z ^ 3)) * (P.Z⁻¹) ^ 3 := by
      dsimp only [x1, y1]; grind
    grind
  have h2eq : y2 ^ 2 = x2 ^ 3 + a * x2 + b := by
    unfold onCurve at hQ
    have hsc : y2 ^ 2 - (x2 ^ 3 + a * x2 + b) =
        (Q.Y ^ 2 * Q.Z - (Q.X ^ 3 + a * Q.X * Q.Z ^ 2 + b * Q.Z ^ 3)) * (Q.Z⁻¹) ^ 3 := by
      dsimp only [x2, y2]; grind
    grind
  let R0 := rcbGenAdd a b ⟨x1, y1, 1⟩ ⟨x2, y2, 1⟩
  let c : F := P.Z ^ 2 * Q.Z ^ 2
  have hc : c ≠ 0 := field_mul_ne_zero (field_pow_ne_zero hPZ 2) (field_pow_ne_zero hQZ 2)
  have hR_sc : R = scalePt c R0 :=
    (congr (congrArg (rcbGenAdd a b) hPeq) hQeq).trans
      (rcbGenAdd_scale a b P.Z Q.Z ⟨x1, y1, 1⟩ ⟨x2, y2, 1⟩)
  have hR0Z : R0.Z ≠ 0 := by
    intro h0; apply hRZ; change R.Z = 0; rw [hR_sc]; unfold scalePt; dsimp only; rw [h0]; grind
  have hdx : x2 - x1 ≠ 0 := by intro h; exact hne (by grind)
  have hAff0 := affine_coords_of_cleared R0.X R0.Y R0.Z (x2 - x1) x1 x2 y1 (y2 - y1)
    hR0Z hdx (rcb_chord_clear_x a b x1 y1 x2 y2 h1 h2eq) (rcb_chord_clear_y a b x1 y1 x2 y2 h1 h2eq)
  have hRatioX : R.X * R.Z⁻¹ = R0.X * R0.Z⁻¹ := by
    rw [hR_sc]; unfold scalePt; dsimp only
    exact field_scale_ratio hc hR0Z
  have hRatioY : R.Y * R.Z⁻¹ = R0.Y * R0.Z⁻¹ := by
    rw [hR_sc]; unfold scalePt; dsimp only
    exact field_scale_ratio hc hR0Z
  rw [hRatioX, hRatioY]
  exact hAff0

/-- **Affine tangent agreement (e, `P = Q`):**
    When `Z₁, Z₃ ≠ 0`, `2 ≠ 0`, and `y₁ ≠ 0`, the affine coordinates of `rcbGenAdd a b P P`
    equal the exact tangent formula `m = (3·x₁² + a)/(2·y₁)`, `x₃ = m² - 2·x₁`,
    `y₃ = m(x₁ - x₃) - y₁`. -/
theorem rcbGenAdd_affine_tangent {F : Type u} [Lean.Grind.Field F] (h2 : (2 : F) ≠ 0) {a b : F}
    {P : ProjPt F} (hP : onCurve a b P) (hPZ : P.Z ≠ 0) (hPY : P.Y ≠ 0)
    (hRZ : (rcbGenAdd a b P P).Z ≠ 0) :
    let x1 := P.X * P.Z⁻¹
    let y1 := P.Y * P.Z⁻¹
    let m := (3 * x1 ^ 2 + a) * (2 * y1)⁻¹
    let x3 := m ^ 2 - 2 * x1
    let y3 := m * (x1 - x3) - y1
    let R := rcbGenAdd a b P P
    R.X * R.Z⁻¹ = x3 ∧ R.Y * R.Z⁻¹ = y3 := by
  intro x1 y1 m x3 y3 R
  have hPZinv : P.Z * P.Z⁻¹ = 1 := Lean.Grind.Field.mul_inv_cancel hPZ
  have hPeq : P = scalePt P.Z ⟨x1, y1, 1⟩ := by
    cases P; unfold scalePt; dsimp only [x1, y1]; congr 1 <;> grind
  have h1 : y1 ^ 2 = x1 ^ 3 + a * x1 + b := by
    unfold onCurve at hP
    have hsc : y1 ^ 2 - (x1 ^ 3 + a * x1 + b) =
        (P.Y ^ 2 * P.Z - (P.X ^ 3 + a * P.X * P.Z ^ 2 + b * P.Z ^ 3)) * (P.Z⁻¹) ^ 3 := by
      dsimp only [x1, y1]; grind
    grind
  let R0 := rcbGenAdd a b ⟨x1, y1, 1⟩ ⟨x1, y1, 1⟩
  let c : F := P.Z ^ 2 * P.Z ^ 2
  have hc : c ≠ 0 := field_mul_ne_zero (field_pow_ne_zero hPZ 2) (field_pow_ne_zero hPZ 2)
  have hR_sc : R = scalePt c R0 :=
    (congr (congrArg (rcbGenAdd a b) hPeq) hPeq).trans
      (rcbGenAdd_scale a b P.Z P.Z ⟨x1, y1, 1⟩ ⟨x1, y1, 1⟩)
  have hR0Z : R0.Z ≠ 0 := by
    intro h0; apply hRZ; change R.Z = 0; rw [hR_sc]; unfold scalePt; dsimp only; rw [h0]; grind
  have hy1 : y1 ≠ 0 := by
    dsimp only [y1]
    have hinv_ne : P.Z⁻¹ ≠ 0 := by
      intro h; rw [h] at hPZinv; exact (@Lean.Grind.Field.zero_ne_one F _) (by grind)
    exact field_mul_ne_zero hPY hinv_ne
  have h2y : 2 * y1 ≠ 0 := field_mul_ne_zero h2 hy1
  have hClearX : R0.X * (2 * y1) ^ 2 = R0.Z * ((3 * x1 ^ 2 + a) ^ 2 - (x1 + x1) * (2 * y1) ^ 2) := by
    have ht := rcb_tangent_clear_x a b x1 y1 h1
    have h2x : x1 + x1 = 2 * x1 := by grind
    rw [h2x]; exact ht
  have hClearY : R0.Y * (2 * y1) ^ 3 =
      R0.Z * ((3 * x1 ^ 2 + a) * (x1 * (2 * y1) ^ 2 - ((3 * x1 ^ 2 + a) ^ 2 - (x1 + x1) * (2 * y1) ^ 2)) -
              y1 * (2 * y1) ^ 3) := by
    have ht := rcb_tangent_clear_y a b x1 y1 h1
    have h2x : x1 + x1 = 2 * x1 := by grind
    rw [h2x]; exact ht
  have hAff0 := affine_coords_of_cleared R0.X R0.Y R0.Z (2 * y1) x1 x1 y1 (3 * x1 ^ 2 + a)
    hR0Z h2y hClearX hClearY
  have hRatioX : R.X * R.Z⁻¹ = R0.X * R0.Z⁻¹ := by
    rw [hR_sc]; unfold scalePt; dsimp only
    exact field_scale_ratio hc hR0Z
  have hRatioY : R.Y * R.Z⁻¹ = R0.Y * R0.Z⁻¹ := by
    rw [hR_sc]; unfold scalePt; dsimp only
    exact field_scale_ratio hc hR0Z
  rw [hRatioX, hRatioY]
  have hx3_eq : m ^ 2 - x1 - x1 = x3 := by dsimp only [x3]; grind
  have hy3_eq : m * (x1 - (m ^ 2 - x1 - x1)) - y1 = y3 := by rw [hx3_eq]
  exact ⟨hAff0.1.trans hx3_eq, hAff0.2.trans hy3_eq⟩

/-! ### Top-Level L3 Completeness Theorems (Alg 7, Alg 9, Alg 4, Alg 6, Alg 8/5) -/

/-- **L3 (`rcb_a0_complete_add` — Renes–Costello–Batina Algorithm 7, `a = 0`):**
    Unconditional complete algebraic soundness bundle for `rcbAlg7Add` on `Y²Z = X³ + bZ³`
    excluding the projective origin `(0, 0, 0)`:
    (a) projective curve closure (`onCurveProj`, never outputs `(0, 0, 0)`),
    (b) identity laws (`P + 𝒪 ~ P`, `𝒪 + P ~ P`, `𝒪 + 𝒪 ~ 𝒪`),
    (c) inverse law (`P + (-P) ~ 𝒪`), (d) doubling consistency (`add P P ~ double P`),
    (e1) unconditional affine chord agreement (PROVES `R.Z ≠ 0` + affine coordinates),
    (e2) unconditional affine tangent agreement (PROVES `R.Z ≠ 0` + affine coordinates),
    (f) projective scaling invariance. -/
theorem rcb_a0_complete_add
    {F : Type u} [Lean.Grind.Field F] (h2 : (2 : F) ≠ 0) (b : F)
    (hNo2 : NoTwoTorsion 0 b) :
    -- (a) Projective curve closure excluding (0, 0, 0)
    (∀ P Q : ProjPt F, onCurveProj 0 b P → onCurveProj 0 b Q → onCurveProj 0 b (rcbAlg7Add b P Q)) ∧
    -- (b) Identity laws
    (∀ P : ProjPt F, onCurveProj 0 b P → projEquiv P (rcbAlg7Add b P infPt)) ∧
    (∀ P : ProjPt F, onCurveProj 0 b P → projEquiv P (rcbAlg7Add b infPt P)) ∧
    projEquiv (infPt : ProjPt F) (rcbAlg7Add b infPt infPt) ∧
    -- (c) Inverse law
    (∀ P : ProjPt F, onCurveProj 0 b P → projEquiv infPt (rcbAlg7Add b P (negPt P))) ∧
    -- (d) Doubling consistency
    (∀ P : ProjPt F, onCurveProj 0 b P → projEquiv (rcbAlg7Add b P P) (rcbAlg9Double b P)) ∧
    -- (e1) Unconditional affine chord agreement (P ≠ ±Q; PROVES R.Z ≠ 0)
    (∀ P Q : ProjPt F, onCurveProj 0 b P → onCurveProj 0 b Q →
      P.Z ≠ 0 → Q.Z ≠ 0 →
      Q.X * Q.Z⁻¹ ≠ P.X * P.Z⁻¹ →
      let x1 := P.X * P.Z⁻¹
      let y1 := P.Y * P.Z⁻¹
      let x2 := Q.X * Q.Z⁻¹
      let y2 := Q.Y * Q.Z⁻¹
      let m := (y2 - y1) * (x2 - x1)⁻¹
      let x3 := m ^ 2 - x1 - x2
      let y3 := m * (x1 - x3) - y1
      let R := rcbAlg7Add b P Q
      R.Z ≠ 0 ∧ R.X * R.Z⁻¹ = x3 ∧ R.Y * R.Z⁻¹ = y3) ∧
    -- (e2) Unconditional affine tangent agreement (P = Q; PROVES R.Z ≠ 0)
    (∀ P : ProjPt F, onCurveProj 0 b P →
      P.Z ≠ 0 →
      let x1 := P.X * P.Z⁻¹
      let y1 := P.Y * P.Z⁻¹
      let m := (3 * x1 ^ 2) * (2 * y1)⁻¹
      let x3 := m ^ 2 - 2 * x1
      let y3 := m * (x1 - x3) - y1
      let R := rcbAlg7Add b P P
      R.Z ≠ 0 ∧ R.X * R.Z⁻¹ = x3 ∧ R.Y * R.Z⁻¹ = y3) ∧
    -- (f) Projective scaling invariance
    (∀ (lam mu : F) (P Q : ProjPt F), lam ≠ 0 → mu ≠ 0 →
      projEquiv (rcbAlg7Add b P Q) (rcbAlg7Add b (scalePt lam P) (scalePt mu Q))) := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro P Q hP hQ
    rw [rcbAlg7Add_eq_gen]; exact rcbGenAdd_onCurveProj h2 hNo2 hP hQ
  · intro P hP
    rw [rcbAlg7Add_eq_gen]; exact rcbGenAdd_add_inf hNo2 hP
  · intro P hP
    rw [rcbAlg7Add_eq_gen]; exact rcbGenAdd_inf_add hNo2 hP
  · rw [rcbAlg7Add_eq_gen, rcbGenAdd_inf_inf]; exact projEquiv_refl infPt
  · intro P hP
    rw [rcbAlg7Add_eq_gen]; exact rcbGenAdd_add_neg h2 hNo2 hP
  · intro P hP
    rw [rcbAlg9Double_eq_add b P hP.2]; exact projEquiv_refl _
  · intro P Q hP hQ hPZ hQZ hne
    rw [rcbAlg7Add_eq_gen]
    have hRZ : (rcbGenAdd 0 b P Q).Z ≠ 0 :=
      rcbGenAdd_z_ne_zero_chord hNo2 hP.2 hQ.2 hPZ hQZ hne
    exact ⟨hRZ, rcbGenAdd_affine_chord hP.2 hQ.2 hPZ hQZ hRZ hne⟩
  · intro P hP hPZ
    have hPY : P.Y ≠ 0 := finite_pt_y_ne_zero hNo2 hP.2 hPZ
    rw [rcbAlg7Add_eq_gen]
    have hRZ : (rcbGenAdd 0 b P P).Z ≠ 0 :=
      rcbGenAdd_z_ne_zero_tangent h2 hNo2 hP.2 hPZ
    have ht := rcbGenAdd_affine_tangent h2 hP.2 hPZ hPY hRZ
    have h0 : 3 * (P.X * P.Z⁻¹) ^ 2 + (0 : F) = 3 * (P.X * P.Z⁻¹) ^ 2 := by grind
    dsimp only at ht ⊢
    rw [h0] at ht
    exact ⟨hRZ, ht⟩
  · intro lam mu P Q hlam hmu
    rw [rcbAlg7Add_eq_gen, rcbAlg7Add_eq_gen]
    exact rcbGenAdd_projEquiv 0 b ⟨lam, hlam, rfl⟩ ⟨mu, hmu, rfl⟩

/-- **L3 (`rcb_a0_double` — Renes–Costello–Batina Algorithm 9, `a = 0`):**
    Unconditional complete algebraic soundness bundle for `rcbAlg9Double` on `Y²Z = X³ + bZ³`:
    `onCurveProj` closure (excluding `(0, 0, 0)`), `2·𝒪 ~ 𝒪`, exact doubling consistency
    `add P P = double P`, unconditional affine tangent agreement (proving `R.Z ≠ 0`),
    and projective scaling invariance. -/
theorem rcb_a0_double
    {F : Type u} [Lean.Grind.Field F] (h2 : (2 : F) ≠ 0) (b : F)
    (hNo2 : NoTwoTorsion 0 b) :
    (∀ P : ProjPt F, onCurveProj 0 b P → onCurveProj 0 b (rcbAlg9Double b P)) ∧
    projEquiv (infPt : ProjPt F) (rcbAlg9Double b infPt) ∧
    (∀ P : ProjPt F, onCurveProj 0 b P → rcbAlg7Add b P P = rcbAlg9Double b P) ∧
    (∀ P : ProjPt F, onCurveProj 0 b P →
      P.Z ≠ 0 →
      let x1 := P.X * P.Z⁻¹
      let y1 := P.Y * P.Z⁻¹
      let m := (3 * x1 ^ 2) * (2 * y1)⁻¹
      let x3 := m ^ 2 - 2 * x1
      let y3 := m * (x1 - x3) - y1
      let R := rcbAlg9Double b P
      R.Z ≠ 0 ∧ R.X * R.Z⁻¹ = x3 ∧ R.Y * R.Z⁻¹ = y3) ∧
    (∀ (lam : F) (P : ProjPt F), lam ≠ 0 →
      projEquiv (rcbAlg9Double b P) (rcbAlg9Double b (scalePt lam P))) := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · intro P hP
    rw [← rcbAlg9Double_eq_add b P hP.2, rcbAlg7Add_eq_gen]
    exact rcbGenAdd_onCurveProj h2 hNo2 hP hP
  · have hinf : rcbAlg9Double b (infPt : ProjPt F) = infPt := by
      unfold rcbAlg9Double infPt; dsimp only; congr 1 <;> grind
    rw [hinf]; exact projEquiv_refl infPt
  · intro P hP; exact rcbAlg9Double_eq_add b P hP.2
  · intro P hP hPZ
    have hPY : P.Y ≠ 0 := finite_pt_y_ne_zero hNo2 hP.2 hPZ
    rw [← rcbAlg9Double_eq_add b P hP.2, rcbAlg7Add_eq_gen]
    have hRZ : (rcbGenAdd 0 b P P).Z ≠ 0 :=
      rcbGenAdd_z_ne_zero_tangent h2 hNo2 hP.2 hPZ
    have ht := rcbGenAdd_affine_tangent h2 hP.2 hPZ hPY hRZ
    have h0 : 3 * (P.X * P.Z⁻¹) ^ 2 + (0 : F) = 3 * (P.X * P.Z⁻¹) ^ 2 := by grind
    dsimp only at ht ⊢
    rw [h0] at ht
    exact ⟨hRZ, ht⟩
  · intro lam P hlam
    refine ⟨lam ^ 4, field_pow_ne_zero hlam 4, ?_⟩
    unfold rcbAlg9Double scalePt; dsimp only; congr 1 <;> grind

/-- **L3 (`rcb_am3_complete_add` — Renes–Costello–Batina Algorithm 4, `a = -3`, P-256):**
    Unconditional complete algebraic soundness bundle for `rcbAlg4Add` on `Y²Z = X³ - 3XZ² + bZ³`
    excluding the projective origin `(0, 0, 0)`:
    (a) `onCurveProj` closure, (b) identity laws, (c) inverse law, (d) doubling consistency,
    (e1)/(e2) unconditional affine chord-and-tangent agreement (proving `R.Z ≠ 0`),
    (f) projective scaling invariance. -/
theorem rcb_am3_complete_add
    {F : Type u} [Lean.Grind.Field F] (h2 : (2 : F) ≠ 0) (b : F)
    (hNo2 : NoTwoTorsion (-3) b) :
    -- (a) Projective curve closure excluding (0, 0, 0)
    (∀ P Q : ProjPt F, onCurveProj (-3) b P → onCurveProj (-3) b Q → onCurveProj (-3) b (rcbAlg4Add b P Q)) ∧
    -- (b) Identity laws
    (∀ P : ProjPt F, onCurveProj (-3) b P → projEquiv P (rcbAlg4Add b P infPt)) ∧
    (∀ P : ProjPt F, onCurveProj (-3) b P → projEquiv P (rcbAlg4Add b infPt P)) ∧
    projEquiv (infPt : ProjPt F) (rcbAlg4Add b infPt infPt) ∧
    -- (c) Inverse law
    (∀ P : ProjPt F, onCurveProj (-3) b P → projEquiv infPt (rcbAlg4Add b P (negPt P))) ∧
    -- (d) Doubling consistency
    (∀ P : ProjPt F, onCurveProj (-3) b P → projEquiv (rcbAlg4Add b P P) (rcbAlg6Double b P)) ∧
    -- (e1) Unconditional affine chord agreement (P ≠ ±Q; PROVES R.Z ≠ 0)
    (∀ P Q : ProjPt F, onCurveProj (-3) b P → onCurveProj (-3) b Q →
      P.Z ≠ 0 → Q.Z ≠ 0 →
      Q.X * Q.Z⁻¹ ≠ P.X * P.Z⁻¹ →
      let x1 := P.X * P.Z⁻¹
      let y1 := P.Y * P.Z⁻¹
      let x2 := Q.X * Q.Z⁻¹
      let y2 := Q.Y * Q.Z⁻¹
      let m := (y2 - y1) * (x2 - x1)⁻¹
      let x3 := m ^ 2 - x1 - x2
      let y3 := m * (x1 - x3) - y1
      let R := rcbAlg4Add b P Q
      R.Z ≠ 0 ∧ R.X * R.Z⁻¹ = x3 ∧ R.Y * R.Z⁻¹ = y3) ∧
    -- (e2) Unconditional affine tangent agreement (P = Q; PROVES R.Z ≠ 0)
    (∀ P : ProjPt F, onCurveProj (-3) b P →
      P.Z ≠ 0 →
      let x1 := P.X * P.Z⁻¹
      let y1 := P.Y * P.Z⁻¹
      let m := (3 * x1 ^ 2 + (-3 : F)) * (2 * y1)⁻¹
      let x3 := m ^ 2 - 2 * x1
      let y3 := m * (x1 - x3) - y1
      let R := rcbAlg4Add b P P
      R.Z ≠ 0 ∧ R.X * R.Z⁻¹ = x3 ∧ R.Y * R.Z⁻¹ = y3) ∧
    -- (f) Projective scaling invariance
    (∀ (lam mu : F) (P Q : ProjPt F), lam ≠ 0 → mu ≠ 0 →
      projEquiv (rcbAlg4Add b P Q) (rcbAlg4Add b (scalePt lam P) (scalePt mu Q))) := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro P Q hP hQ
    rw [rcbAlg4Add_eq_gen]; exact rcbGenAdd_onCurveProj h2 hNo2 hP hQ
  · intro P hP
    rw [rcbAlg4Add_eq_gen]; exact rcbGenAdd_add_inf hNo2 hP
  · intro P hP
    rw [rcbAlg4Add_eq_gen]; exact rcbGenAdd_inf_add hNo2 hP
  · rw [rcbAlg4Add_eq_gen, rcbGenAdd_inf_inf]; exact projEquiv_refl infPt
  · intro P hP
    rw [rcbAlg4Add_eq_gen]; exact rcbGenAdd_add_neg h2 hNo2 hP
  · intro P hP
    rw [rcbAlg6Double_eq_add b P hP.2]; exact projEquiv_refl _
  · intro P Q hP hQ hPZ hQZ hne
    rw [rcbAlg4Add_eq_gen]
    have hRZ : (rcbGenAdd (-3) b P Q).Z ≠ 0 :=
      rcbGenAdd_z_ne_zero_chord hNo2 hP.2 hQ.2 hPZ hQZ hne
    exact ⟨hRZ, rcbGenAdd_affine_chord hP.2 hQ.2 hPZ hQZ hRZ hne⟩
  · intro P hP hPZ
    have hPY : P.Y ≠ 0 := finite_pt_y_ne_zero hNo2 hP.2 hPZ
    rw [rcbAlg4Add_eq_gen]
    have hRZ : (rcbGenAdd (-3) b P P).Z ≠ 0 :=
      rcbGenAdd_z_ne_zero_tangent h2 hNo2 hP.2 hPZ
    exact ⟨hRZ, rcbGenAdd_affine_tangent h2 hP.2 hPZ hPY hRZ⟩
  · intro lam mu P Q hlam hmu
    rw [rcbAlg4Add_eq_gen, rcbAlg4Add_eq_gen]
    exact rcbGenAdd_projEquiv (-3) b ⟨lam, hlam, rfl⟩ ⟨mu, hmu, rfl⟩

/-- **L3 (`rcb_am3_double` — Renes–Costello–Batina Algorithm 6, `a = -3`, P-256):**
    Unconditional complete algebraic soundness bundle for `rcbAlg6Double` on `Y²Z = X³ - 3XZ² + bZ³`,
    with `onCurveProj` closure (excluding `(0, 0, 0)`) and proved `R.Z ≠ 0`. -/
theorem rcb_am3_double
    {F : Type u} [Lean.Grind.Field F] (h2 : (2 : F) ≠ 0) (b : F)
    (hNo2 : NoTwoTorsion (-3) b) :
    (∀ P : ProjPt F, onCurveProj (-3) b P → onCurveProj (-3) b (rcbAlg6Double b P)) ∧
    projEquiv (infPt : ProjPt F) (rcbAlg6Double b infPt) ∧
    (∀ P : ProjPt F, onCurveProj (-3) b P → rcbAlg4Add b P P = rcbAlg6Double b P) ∧
    (∀ P : ProjPt F, onCurveProj (-3) b P →
      P.Z ≠ 0 →
      let x1 := P.X * P.Z⁻¹
      let y1 := P.Y * P.Z⁻¹
      let m := (3 * x1 ^ 2 + (-3 : F)) * (2 * y1)⁻¹
      let x3 := m ^ 2 - 2 * x1
      let y3 := m * (x1 - x3) - y1
      let R := rcbAlg6Double b P
      R.Z ≠ 0 ∧ R.X * R.Z⁻¹ = x3 ∧ R.Y * R.Z⁻¹ = y3) ∧
    (∀ (lam : F) (P : ProjPt F), lam ≠ 0 →
      projEquiv (rcbAlg6Double b P) (rcbAlg6Double b (scalePt lam P))) := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · intro P hP
    rw [← rcbAlg6Double_eq_add b P hP.2, rcbAlg4Add_eq_gen]
    exact rcbGenAdd_onCurveProj h2 hNo2 hP hP
  · have hinf : rcbAlg6Double b (infPt : ProjPt F) = infPt := by
      unfold rcbAlg6Double infPt; dsimp only; congr 1 <;> grind
    rw [hinf]; exact projEquiv_refl infPt
  · intro P hP; exact rcbAlg6Double_eq_add b P hP.2
  · intro P hP hPZ
    have hPY : P.Y ≠ 0 := finite_pt_y_ne_zero hNo2 hP.2 hPZ
    rw [← rcbAlg6Double_eq_add b P hP.2, rcbAlg4Add_eq_gen]
    have hRZ : (rcbGenAdd (-3) b P P).Z ≠ 0 :=
      rcbGenAdd_z_ne_zero_tangent h2 hNo2 hP.2 hPZ
    exact ⟨hRZ, rcbGenAdd_affine_tangent h2 hP.2 hPZ hPY hRZ⟩
  · intro lam P hlam
    refine ⟨lam ^ 4, field_pow_ne_zero hlam 4, ?_⟩
    unfold rcbAlg6Double scalePt; dsimp only; congr 1 <;> grind

/-- **L3 (`rcb_mixed_add_finite_q` — RCB Algorithm 8 (`a = 0`) and Algorithm 5 (`a = -3`)):**
    Under the explicit finite-`Q` precondition `Q.Z = 1`, mixed addition agrees
    identically with full complete addition (both `a = 0` and `a = -3`), preserving
    `onCurveProj` closure (excluding `(0, 0, 0)`) whenever `NoTwoTorsion` holds and
    preserving `P`-scaling invariance. -/
theorem rcb_mixed_add_finite_q
    {F : Type u} [Lean.Grind.Field F] (h2 : (2 : F) ≠ 0) (b : F) :
    (∀ P Q : ProjPt F, Q.Z = 1 →
      rcbAlg8MixedAdd b P Q.X Q.Y = rcbAlg7Add b P Q) ∧
    (∀ P Q : ProjPt F, Q.Z = 1 →
      rcbAlg5MixedAdd b P Q.X Q.Y = rcbAlg4Add b P Q) ∧
    (NoTwoTorsion 0 b → ∀ P Q : ProjPt F, Q.Z = 1 → onCurveProj 0 b P → onCurveProj 0 b Q →
      onCurveProj 0 b (rcbAlg8MixedAdd b P Q.X Q.Y)) ∧
    (NoTwoTorsion (-3) b → ∀ P Q : ProjPt F, Q.Z = 1 → onCurveProj (-3) b P → onCurveProj (-3) b Q →
      onCurveProj (-3) b (rcbAlg5MixedAdd b P Q.X Q.Y)) ∧
    (∀ (lam : F) (P : ProjPt F) (Qx Qy : F), lam ≠ 0 →
      projEquiv (rcbAlg8MixedAdd b P Qx Qy) (rcbAlg8MixedAdd b (scalePt lam P) Qx Qy) ∧
      projEquiv (rcbAlg5MixedAdd b P Qx Qy) (rcbAlg5MixedAdd b (scalePt lam P) Qx Qy)) := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · intro P Q hZ; exact rcbAlg8MixedAdd_eq_add b P Q hZ
  · intro P Q hZ; exact rcbAlg5MixedAdd_eq_add b P Q hZ
  · intro hNo2 P Q hZ hP hQ
    rw [rcbAlg8MixedAdd_eq_add b P Q hZ, rcbAlg7Add_eq_gen]
    exact rcbGenAdd_onCurveProj h2 hNo2 hP hQ
  · intro hNo2 P Q hZ hP hQ
    rw [rcbAlg5MixedAdd_eq_add b P Q hZ, rcbAlg4Add_eq_gen]
    exact rcbGenAdd_onCurveProj h2 hNo2 hP hQ
  · intro lam P Qx Qy hlam
    have h8 : rcbAlg8MixedAdd b (scalePt lam P) Qx Qy =
        scalePt (lam ^ 2) (rcbAlg8MixedAdd b P Qx Qy) := by
      unfold rcbAlg8MixedAdd scalePt; dsimp only; congr 1 <;> grind
    have h5 : rcbAlg5MixedAdd b (scalePt lam P) Qx Qy =
        scalePt (lam ^ 2) (rcbAlg5MixedAdd b P Qx Qy) := by
      unfold rcbAlg5MixedAdd scalePt; dsimp only; congr 1 <;> grind
    exact ⟨⟨lam ^ 2, field_pow_ne_zero hlam 2, h8⟩, ⟨lam ^ 2, field_pow_ne_zero hlam 2, h5⟩⟩

/-! ==========================================================================
    Section 5: Concrete Inhabited Witnesses over `F_79` & Odd-Order Lemma (g)
    ========================================================================== -/

/-- In `F_79`, `-7` is a non-cube (`∀ x : ZMod 79, x³ + 7 ≠ 0`), verified by kernel `decide`. -/
theorem f79_neg7_noncube : NoTwoTorsion (0 : ZMod 79) (7 : ZMod 79) := by
  intro x
  have h : ∀ t : ZMod 79, t ^ 3 + (0 : ZMod 79) * t + (7 : ZMod 79) ≠ 0 := by decide
  exact h x

/-- **Odd-order `y ≠ 0` witness on `E(F_79): y² = x³ + 7`:**
    Every finite curve point over `F_79` has `Y ≠ 0`. -/
theorem f79_curve_y_ne_zero (P : ProjPt (ZMod 79))
    (hP : onCurve 0 7 P) (hZ : P.Z ≠ 0) : P.Y ≠ 0 :=
  finite_pt_y_ne_zero f79_neg7_noncube hP hZ

/-- Canonical generator `G = (1, 18, 1)` on `E(F_79): y² = x³ + 7` (order `n = 67`). -/
def G_f79 : ProjPt (ZMod 79) := ⟨1, 18, 1⟩

/-- **Inhabited concrete witness over `F_79` (`a = 0, b = 7`, `G = (1, 18)`):**
    Instantiates `rcb_a0_complete_add`, `rcb_a0_double`, and `rcb_mixed_add_finite_q`
    on `G_f79`, plus proves that dropping `Q.Z = 1` at `Q = 𝒪` produces an off-curve point. -/
theorem f79_a0_witness :
    ValidPt (0 : ZMod 79) 7 G_f79 ∧
    rcbAlg7Add (7 : ZMod 79) G_f79 G_f79 = rcbAlg9Double 7 G_f79 ∧
    projEquiv (infPt : ProjPt (ZMod 79)) (rcbAlg7Add 7 G_f79 (negPt G_f79)) ∧
    projEquiv G_f79 (rcbAlg7Add 7 G_f79 infPt) ∧
    rcbAlg8MixedAdd (7 : ZMod 79) G_f79 1 18 = rcbAlg7Add 7 G_f79 G_f79 ∧
    ¬ onCurve (0 : ZMod 79) 7 (rcbAlg8MixedAdd 7 G_f79 (infPt : ProjPt (ZMod 79)).X infPt.Y) := by
  have h2 : (2 : ZMod 79) ≠ 0 := by decide
  have hG : ValidPt (0 : ZMod 79) 7 G_f79 := by
    refine ⟨Or.inl (by decide), ?_⟩
    unfold onCurve G_f79; decide
  have hBundle := rcb_a0_complete_add h2 (7 : ZMod 79) f79_neg7_noncube
  refine ⟨hG, rcbAlg9Double_eq_add 7 G_f79 hG.2,
          hBundle.2.2.2.2.1 G_f79 hG,
          hBundle.2.1 G_f79 hG,
          rcbAlg8MixedAdd_eq_add 7 G_f79 G_f79 rfl,
          ?_⟩
  unfold onCurve rcbAlg8MixedAdd G_f79 infPt
  decide

/-- In `F_79`, `x³ - 3x + 3` has no root (order 83, prime), verified by kernel `decide`. -/
theorem f79_am3_b3_no_two_torsion : NoTwoTorsion (-3 : ZMod 79) (3 : ZMod 79) := by
  intro x
  have h : ∀ t : ZMod 79, t ^ 3 + (-3 : ZMod 79) * t + (3 : ZMod 79) ≠ 0 := by decide
  exact h x

/-- Concrete base point `G = (1, 1, 1)` on `y² = x³ - 3x + 3` over `F_79` (order 83, prime). -/
def G_f79_am3 : ProjPt (ZMod 79) := ⟨1, 1, 1⟩

/-- **Inhabited concrete witness over `F_79` (`a = -3, b = 3`, `G = (1, 1)`):**
    Instantiates `rcb_am3_complete_add`, `rcb_am3_double`, and `rcb_mixed_add_finite_q` (Alg 5). -/
theorem f79_am3_witness :
    ValidPt (-3 : ZMod 79) 3 G_f79_am3 ∧
    rcbAlg4Add (3 : ZMod 79) G_f79_am3 G_f79_am3 = rcbAlg6Double 3 G_f79_am3 ∧
    projEquiv (infPt : ProjPt (ZMod 79)) (rcbAlg4Add 3 G_f79_am3 (negPt G_f79_am3)) ∧
    projEquiv G_f79_am3 (rcbAlg4Add 3 G_f79_am3 infPt) ∧
    rcbAlg5MixedAdd (3 : ZMod 79) G_f79_am3 1 1 = rcbAlg4Add 3 G_f79_am3 G_f79_am3 := by
  have h2 : (2 : ZMod 79) ≠ 0 := by decide
  have hG : ValidPt (-3 : ZMod 79) 3 G_f79_am3 := by
    refine ⟨Or.inl (by decide), ?_⟩
    unfold onCurve G_f79_am3; decide
  have hBundle := rcb_am3_complete_add h2 (3 : ZMod 79) f79_am3_b3_no_two_torsion
  exact ⟨hG, rcbAlg6Double_eq_add 3 G_f79_am3 hG.2,
         hBundle.2.2.2.2.1 G_f79_am3 hG,
         hBundle.2.1 G_f79_am3 hG,
         rcbAlg5MixedAdd_eq_add 3 G_f79_am3 G_f79_am3 rfl⟩

/-! ==========================================================================
    Section 6: General Prime Fields & Unconditional `secp256k1` / `P-256`
    Real-Curve Instantiations (Kernel-Checked Certificates, Zero Axioms)
    ========================================================================== -/

/-- Expose `NatCast R` from `Lean.Grind.CommRing R` for Section 6 number-theory lemmas. -/
local instance instNatCastOfGrindCommRing {R : Type u} [inst : Lean.Grind.CommRing R] :
    NatCast R :=
  inst.toRing.toSemiring.natCast

/-- Primality predicate on `Nat`. -/
def IsPrime (p : Nat) : Prop :=
  2 ≤ p ∧ ∀ d : Nat, d ∣ p → d = 1 ∨ d = p

/-- Extended Euclidean algorithm returning Bézout coefficients `(s, t)` with
    `a * s + b * t = gcd a b`. -/
def extGcd (a b : Nat) : Int × Int :=
  if b = 0 then (1, 0)
  else
    let res := extGcd b (a % b)
    (res.2, res.1 - (a / b : Int) * res.2)
termination_by b
decreasing_by exact Nat.mod_lt a (Nat.pos_of_ne_zero ‹b ≠ 0›)

theorem extGcd_spec (a b : Nat) :
    (a : Int) * (extGcd a b).1 + (b : Int) * (extGcd a b).2 = (Nat.gcd a b : Int) := by
  unfold extGcd
  split
  · next h => subst h; simp
  · next _h =>
    have ih := extGcd_spec b (a % b)
    have hgcd : Nat.gcd a b = Nat.gcd b (a % b) := by
      rw [Nat.gcd_comm, Nat.gcd_rec]; exact Nat.gcd_comm _ _
    have hdiv : (a : Int) = (b : Int) * (a / b : Int) + (a % b : Int) := by
      have hnat : b * (a / b) + a % b = a := Nat.div_add_mod a b
      have hint : ((b * (a / b) + a % b : Nat) : Int) = (a : Int) := congrArg Int.ofNat hnat
      simp only [Int.natCast_add, Int.natCast_mul] at hint
      exact hint.symm
    rw [hgcd, ← ih]
    dsimp only
    grind
termination_by b
decreasing_by exact Nat.mod_lt a (Nat.pos_of_ne_zero ‹b ≠ 0›)

/-- General Euclid's lemma from Bézout: if `gcd a b = 1` and `a ∣ b * c`, then `a ∣ c`. -/
theorem dvd_of_dvd_mul_coprime {a b c : Nat} (hcop : Nat.gcd a b = 1) (hdvd : a ∣ b * c) :
    a ∣ c := by
  rcases hdvd with ⟨k, hk⟩
  have hbez := extGcd_spec a b
  rw [hcop] at hbez
  let s := (extGcd a b).1
  let t := (extGcd a b).2
  have hci : (c : Int) = (a : Int) * (s * (c : Int) + (k : Int) * t) := by
    have hki : (b : Int) * (c : Int) = (a : Int) * (k : Int) := by
      have : ((b * c : Nat) : Int) = ((a * k : Nat) : Int) := congrArg Int.ofNat hk
      simpa [Int.natCast_mul] using this
    have hbez1 : (a : Int) * s + (b : Int) * t = 1 := hbez
    have h1 : (a : Int) * s * (c : Int) + (b : Int) * (c : Int) * t = (c : Int) := by
      calc (a : Int) * s * (c : Int) + (b : Int) * (c : Int) * t
          = ((a : Int) * s + (b : Int) * t) * (c : Int) := by grind
        _ = 1 * (c : Int) := by rw [hbez1]
        _ = (c : Int) := by grind
    rw [hki] at h1
    grind
  have hdiv_int : (a : Int) ∣ (c : Int) := ⟨s * (c : Int) + (k : Int) * t, hci⟩
  exact Int.ofNat_dvd.mp hdiv_int

theorem IsPrime.coprime_of_not_dvd {p a : Nat} (hp : IsPrime p) (hnd : ¬ p ∣ a) :
    Nat.gcd a p = 1 := by
  have hdiv : Nat.gcd a p ∣ p := Nat.gcd_dvd_right a p
  rcases hp.2 _ hdiv with h1 | hp'
  · exact h1
  · exfalso; apply hnd
    have hleft : Nat.gcd a p ∣ a := Nat.gcd_dvd_left a p
    rw [hp'] at hleft; exact hleft

theorem IsPrime.coprime_of_lt {p a : Nat} (hp : IsPrime p) (ha0 : 0 < a) (hap : a < p) :
    Nat.gcd a p = 1 := by
  apply hp.coprime_of_not_dvd
  intro ⟨k, hk⟩
  cases k with
  | zero => omega
  | succ k' =>
    have : p ≤ p * (k' + 1) := Nat.le_mul_of_pos_right p (Nat.succ_pos k')
    omega

theorem IsPrime.dvd_mul {p a b : Nat} (hp : IsPrime p) (h : p ∣ a * b) : p ∣ a ∨ p ∣ b := by
  by_cases ha : p ∣ a
  · exact Or.inl ha
  · right
    have hcop : Nat.gcd p a = 1 := by
      rw [Nat.gcd_comm]; exact hp.coprime_of_not_dvd ha
    exact dvd_of_dvd_mul_coprime hcop h

theorem dvd_mul_of_coprime {a b c : Nat} (hcop : Nat.gcd a b = 1) (ha : a ∣ c) (hb : b ∣ c) :
    a * b ∣ c := by
  rcases ha with ⟨k, rfl⟩
  have hbk : b ∣ k := dvd_of_dvd_mul_coprime (by rw [Nat.gcd_comm]; exact hcop) hb
  rcases hbk with ⟨m, rfl⟩
  exact ⟨m, by rw [Nat.mul_assoc]⟩

/-- Every composite `n ≥ 2` has a prime divisor `q` with `q * q ≤ n`. -/
theorem exists_prime_dvd_le_sqrt {n : Nat} (hn : 2 ≤ n) (hnp : ¬ IsPrime n) :
    ∃ q : Nat, IsPrime q ∧ q ∣ n ∧ q * q ≤ n := by
  have hEx : ∃ d : Nat, 2 ≤ d ∧ d < n ∧ d ∣ n := by
    apply Classical.byContradiction
    intro hNo
    apply hnp
    refine ⟨hn, fun d hd => ?_⟩
    by_cases h0 : d = 0
    · subst h0; rcases hd with ⟨k, hk⟩; simp at hk; omega
    · by_cases h1 : d = 1
      · exact Or.inl h1
      · have hdle : d ≤ n := Nat.le_of_dvd (by omega) hd
        by_cases hdn : d = n
        · exact Or.inr hdn
        · exfalso; exact hNo ⟨d, by omega, by omega, hd⟩
  -- Pick minimal proper divisor `q ≥ 2` of `n`
  let P : Nat → Prop := fun d => 2 ≤ d ∧ d < n ∧ d ∣ n
  have hMin : ∃ q : Nat, P q ∧ ∀ m : Nat, m < q → ¬ P m := by
    rcases hEx with ⟨d0, hd0⟩
    suffices ∀ k : Nat, (∃ d ≤ k, P d) → ∃ q, P q ∧ ∀ m < q, ¬ P m from this d0 ⟨d0, Nat.le_refl _, hd0⟩
    intro k
    induction k with
    | zero =>
      rintro ⟨d, hle, hd⟩; have : d = 0 := by omega
      subst this; exact absurd hd.1 (by omega)
    | succ k ih =>
      intro h
      by_cases hk : ∃ d ≤ k, P d
      · exact ih hk
      · rcases h with ⟨d, hle, hd⟩
        have hd_eq : d = k + 1 := by
          by_cases hlt : d ≤ k
          · exact absurd ⟨d, hlt, hd⟩ hk
          · omega
        subst hd_eq
        refine ⟨k + 1, hd, fun m hm hPm => hk ⟨m, by omega, hPm⟩⟩
  rcases hMin with ⟨q, ⟨hq2, hqlt, hqdvd⟩, hqmin⟩
  have hqPrime : IsPrime q := by
    refine ⟨hq2, fun d hd => ?_⟩
    by_cases hd0 : d = 0
    · subst hd0; rcases hd with ⟨k, hk⟩; simp at hk; omega
    · by_cases hd1 : d = 1
      · exact Or.inl hd1
      · have hdle : d ≤ q := Nat.le_of_dvd (by omega) hd
        by_cases hdq : d = q
        · exact Or.inr hdq
        · exfalso
          exact hqmin d (by omega) ⟨by omega, by omega, Nat.dvd_trans hd hqdvd⟩
  rcases hqdvd with ⟨m, hm⟩
  have hm_ge2 : 2 ≤ m := by
    cases m with
    | zero => simp at hm; omega
    | succ m' =>
      cases m' with
      | zero => simp at hm; omega
      | succ _ => omega
  have hq_le_m : q ≤ m := by
    by_cases hlt : m < q
    · exfalso
      have hmdvd : m ∣ n := ⟨q, by rw [Nat.mul_comm, ← hm]⟩
      exact hqmin m hlt ⟨hm_ge2, by omega, hmdvd⟩
    · omega
  refine ⟨q, hqPrime, ⟨m, hm⟩, ?_⟩
  calc q * q ≤ q * m := Nat.mul_le_mul_left q hq_le_m
    _ = n := hm.symm

/-- Bézout modular inverse for any prime modulus `p` (works for arbitrary bit widths,
    including 256-bit `secp256k1` and `P-256`). -/
def ZMod.invBezout {p : Nat} (hp : 0 < p) (a : ZMod p) : ZMod p :=
  if a.val == 0 then ⟨0, hp⟩
  else
    let s := (extGcd a.val p).1
    let r := (s % (p : Int) + (p : Int)) % (p : Int)
    ⟨r.toNat % p, Nat.mod_lt _ hp⟩

/-- Build `Lean.Grind.Field (ZMod p)` for ANY prime `p` (`IsPrime p`), with zero
    bit-width limitation. -/
@[instance_reducible]
def ZMod.mkFieldOfPrime (p : Nat) (hp : IsPrime p) : Lean.Grind.Field (ZMod p) :=
  have hp2 : 2 ≤ p := hp.1
  have hp0 : 0 < p := by omega
  ZMod.mkFieldWithInv p hp2 (ZMod.invBezout hp0) (by simp [ZMod.invBezout]) (by
    intro a ha
    have ha0 : a.val ≠ 0 := by
      intro hv; apply ha; exact ZMod.ext hv
    have hcop : Nat.gcd a.val p = 1 := hp.coprime_of_lt (by omega) a.isLt
    have hbez := extGcd_spec a.val p
    rw [hcop] at hbez
    have hval : (ZMod.invBezout hp0 a).val =
        (((extGcd a.val p).1 % (p : Int) + (p : Int)) % (p : Int)).toNat % p := by
      unfold ZMod.invBezout
      have hbeq : (a.val == 0) = false := beq_false_of_ne ha0
      simp [hbeq]
    rw [hval]
    let s := (extGcd a.val p).1
    let t := (extGcd a.val p).2
    have hbez1 : (a.val : Int) * s + (p : Int) * t = 1 := hbez
    have hr_nonneg : 0 ≤ (s % (p : Int) + (p : Int)) % (p : Int) :=
      Int.emod_nonneg _ (by omega)
    have hr_lt : (s % (p : Int) + (p : Int)) % (p : Int) < (p : Int) :=
      Int.emod_lt_of_pos _ (by omega)
    have htoNat : (((s % (p : Int) + (p : Int)) % (p : Int)).toNat : Int) =
        (s % (p : Int) + (p : Int)) % (p : Int) := Int.toNat_of_nonneg hr_nonneg
    have hmod_nat : (((s % (p : Int) + (p : Int)) % (p : Int)).toNat % p) =
        ((s % (p : Int) + (p : Int)) % (p : Int)).toNat :=
      Nat.mod_eq_of_lt (by omega)
    change (a.val * (((s % (p : Int) + (p : Int)) % (p : Int)).toNat % p)) % p = 1
    rw [hmod_nat]
    have hint_mod : (((a.val * ((s % (p : Int) + (p : Int)) % (p : Int)).toNat) % p : Nat) : Int) =
        (1 : Int) := by
      rw [Int.natCast_emod, Int.natCast_mul, htoNat]
      have hsp : (s % (p : Int) + (p : Int)) % (p : Int) = s % (p : Int) := by
        rw [Int.add_emod, Int.emod_self, Int.add_zero, Int.emod_emod, Int.emod_emod]
      have h1 : (a.val : Int) * ((s % (p : Int) + (p : Int)) % (p : Int)) % (p : Int) =
          ((a.val : Int) * s) % (p : Int) := by
        rw [hsp, Int.mul_emod, Int.emod_emod, ← Int.mul_emod]
      rw [h1]
      have h2 : (a.val : Int) * s = 1 + (p : Int) * (-t) := by grind
      rw [h2, Int.add_mul_emod_self_left]
      exact Int.emod_eq_of_lt (by omega) (by omega)
    exact Int.ofNat.inj hint_mod)

/-! ### Binomial Theorem, Freshman's Dream & Fermat's Little Theorem -/

def nChoose : Nat → Nat → Nat
  | _, 0 => 1
  | 0, _ + 1 => 0
  | n + 1, k + 1 => nChoose n k + nChoose n (k + 1)

theorem nChoose_self : ∀ n : Nat, nChoose n n = 1
  | 0 => rfl
  | n + 1 => by
    have hgt : ∀ m k, m < k → nChoose m k = 0 := by
      intro m
      induction m with
      | zero => intro k hk; cases k with | zero => omega | succ _ => rfl
      | succ m ih =>
        intro k hk; cases k with
        | zero => omega
        | succ k' => simp [nChoose, ih k' (by omega), ih (k' + 1) (by omega)]
    simp [nChoose, nChoose_self n, hgt n (n + 1) (by omega)]

theorem nChoose_eq_zero_of_lt : ∀ {n k : Nat}, n < k → nChoose n k = 0
  | 0, k + 1, _ => rfl
  | n + 1, k + 1, h => by
    simp [nChoose, nChoose_eq_zero_of_lt (n := n) (k := k) (by omega),
          nChoose_eq_zero_of_lt (n := n) (k := k + 1) (by omega)]

theorem nChoose_one : ∀ n : Nat, nChoose n 1 = n
  | 0 => rfl
  | n + 1 => by simp [nChoose, nChoose_one n]; omega

theorem mul_nChoose_succ : ∀ n k : Nat, (k + 1) * nChoose (n + 1) (k + 1) = (n + 1) * nChoose n k
  | 0, 0 => rfl
  | 0, k + 1 => by simp [nChoose]
  | n + 1, 0 => by simp [nChoose, nChoose_one]; omega
  | n + 1, k + 1 => by
    have ih1 := mul_nChoose_succ n k
    have ih2 := mul_nChoose_succ n (k + 1)
    have hrec : nChoose (n + 2) (k + 2) = nChoose (n + 1) (k + 1) + nChoose (n + 1) (k + 2) := rfl
    have hrec2 : nChoose (n + 1) (k + 1) = nChoose n k + nChoose n (k + 1) := rfl
    calc (k + 2) * nChoose (n + 2) (k + 2)
        = (k + 2) * (nChoose (n + 1) (k + 1) + nChoose (n + 1) (k + 2)) := by rw [hrec]
      _ = nChoose (n + 1) (k + 1) + (k + 1) * nChoose (n + 1) (k + 1) +
          (k + 2) * nChoose (n + 1) (k + 2) := by grind
      _ = nChoose (n + 1) (k + 1) + (n + 1) * nChoose n k + (n + 1) * nChoose n (k + 1) := by
          rw [ih1, ih2]
      _ = nChoose (n + 1) (k + 1) + (n + 1) * (nChoose n k + nChoose n (k + 1)) := by grind
      _ = (n + 2) * nChoose (n + 1) (k + 1) := by rw [← hrec2]; grind

theorem IsPrime.dvd_nChoose {q k : Nat} (hq : IsPrime q) (hk0 : 0 < k) (hkq : k < q) :
    q ∣ nChoose q k := by
  cases q with
  | zero => have := hq.1; omega
  | succ q' =>
    cases k with
    | zero => omega
    | succ k' =>
      have habs := mul_nChoose_succ q' k'
      have hdvd : (q' + 1) ∣ (k' + 1) * nChoose (q' + 1) (k' + 1) :=
        ⟨nChoose q' k', habs⟩
      rcases hq.dvd_mul hdvd with hk | hres
      · exfalso
        have hle : q' + 1 ≤ k' + 1 := Nat.le_of_dvd (by omega) hk
        omega
      · exact hres

def ringSum {R : Type u} [Lean.Grind.CommRing R] (f : Nat → R) : Nat → R
  | 0 => 0
  | n + 1 => ringSum f n + f n

theorem ringSum_congr {R : Type u} [Lean.Grind.CommRing R] {f g : Nat → R} {n : Nat}
    (h : ∀ k, k < n → f k = g k) : ringSum f n = ringSum g n := by
  induction n with
  | zero => rfl
  | succ n ih =>
    simp only [ringSum]
    rw [ih (fun k hk => h k (by omega)), h n (by omega)]

theorem ringSum_add {R : Type u} [Lean.Grind.CommRing R] (f g : Nat → R) (n : Nat) :
    ringSum (fun k => f k + g k) n = ringSum f n + ringSum g n := by
  induction n with
  | zero => simp only [ringSum]; grind
  | succ n ih => simp only [ringSum]; rw [ih]; grind

theorem ringSum_mul_left {R : Type u} [Lean.Grind.CommRing R] (c : R) (f : Nat → R) (n : Nat) :
    c * ringSum f n = ringSum (fun k => c * f k) n := by
  induction n with
  | zero => simp only [ringSum]; grind
  | succ n ih => simp only [ringSum]; grind

theorem ringSum_zero {R : Type u} [Lean.Grind.CommRing R] {f : Nat → R} {n : Nat}
    (h : ∀ k, k < n → f k = 0) : ringSum f n = 0 := by
  induction n with
  | zero => rfl
  | succ n ih =>
    simp only [ringSum]
    rw [ih (fun k hk => h k (by omega)), h n (by omega)]
    grind

theorem ringSum_succ_shift {R : Type u} [Lean.Grind.CommRing R] (f : Nat → R) (n : Nat) :
    ringSum f (n + 1) = f 0 + ringSum (fun k => f (k + 1)) n := by
  induction n with
  | zero => simp only [ringSum]; grind
  | succ n ih => simp only [ringSum] at ih ⊢; rw [ih]; grind

theorem natCast_succ_ring {R : Type u} [Lean.Grind.CommRing R] (n : Nat) :
    ((n + 1 : Nat) : R) = (n : R) + 1 := by
  have h1 : ((n + 1 : Nat) : R) = OfNat.ofNat (n + 1) := (Lean.Grind.Semiring.ofNat_eq_natCast (n + 1)).symm
  have h2 : (n : R) = OfNat.ofNat n := (Lean.Grind.Semiring.ofNat_eq_natCast n).symm
  rw [h1, h2]
  exact Lean.Grind.Semiring.ofNat_succ n

theorem natCast_add_ring {R : Type u} [Lean.Grind.CommRing R] (a b : Nat) :
    ((a + b : Nat) : R) = (a : R) + (b : R) := by
  induction b with
  | zero => simp; grind
  | succ b ih =>
    rw [← Nat.add_assoc, natCast_succ_ring, ih, natCast_succ_ring]; grind

theorem natCast_mul_ring {R : Type u} [Lean.Grind.CommRing R] (a b : Nat) :
    ((a * b : Nat) : R) = (a : R) * (b : R) := by
  induction b with
  | zero => simp; grind
  | succ b ih =>
    rw [Nat.mul_succ, natCast_add_ring, ih, natCast_succ_ring]; grind

theorem binomial_add_pow {R : Type u} [Lean.Grind.CommRing R] (x y : R) :
    ∀ n : Nat, (x + y) ^ n = ringSum (fun k => (nChoose n k : R) * x ^ k * y ^ (n - k)) (n + 1)
  | 0 => by simp only [ringSum, nChoose]; grind
  | n + 1 => by
    have ih := binomial_add_pow x y n
    have hpow : (x + y) ^ (n + 1) = x * (x + y) ^ n + y * (x + y) ^ n := by grind
    rw [hpow, ih, ringSum_mul_left, ringSum_mul_left]
    have hRHS : ringSum (fun k => (nChoose (n + 1) k : R) * x ^ k * y ^ (n + 1 - k)) (n + 2) =
        (y ^ (n + 1) + ringSum (fun k => (nChoose (n + 1) (k + 1) : R) * x ^ (k + 1) * y ^ (n - k)) n) +
        x ^ (n + 1) := by
      have hStep : ringSum (fun k => (nChoose (n + 1) k : R) * x ^ k * y ^ (n + 1 - k)) (n + 2) =
          ringSum (fun k => (nChoose (n + 1) k : R) * x ^ k * y ^ (n + 1 - k)) (n + 1) +
          (nChoose (n + 1) (n + 1) : R) * x ^ (n + 1) * y ^ (n + 1 - (n + 1)) := rfl
      rw [hStep, ringSum_succ_shift]
      have h0 : (nChoose (n + 1) 0 : R) * x ^ 0 * y ^ (n + 1 - 0) = y ^ (n + 1) := by
        simp only [nChoose]; grind
      have hlast : (nChoose (n + 1) (n + 1) : R) * x ^ (n + 1) * y ^ (n + 1 - (n + 1)) = x ^ (n + 1) := by
        rw [nChoose_self, Nat.sub_self]; grind
      rw [h0, hlast]
      congr 1; congr 1
      apply ringSum_congr
      intro k _; simp only [Nat.succ_sub_succ_eq_sub]
    rw [hRHS]
    have hX : ringSum (fun k => x * ((nChoose n k : R) * x ^ k * y ^ (n - k))) (n + 1) =
        ringSum (fun k => (nChoose n k : R) * x ^ (k + 1) * y ^ (n - k)) n + x ^ (n + 1) := by
      have hStep : ringSum (fun k => x * ((nChoose n k : R) * x ^ k * y ^ (n - k))) (n + 1) =
          ringSum (fun k => x * ((nChoose n k : R) * x ^ k * y ^ (n - k))) n +
          x * ((nChoose n n : R) * x ^ n * y ^ (n - n)) := rfl
      rw [hStep]
      have hlast : x * ((nChoose n n : R) * x ^ n * y ^ (n - n)) = x ^ (n + 1) := by
        rw [nChoose_self, Nat.sub_self]; grind
      rw [hlast]
      congr 1
      apply ringSum_congr; intro k _; grind
    have hY : ringSum (fun k => y * ((nChoose n k : R) * x ^ k * y ^ (n - k))) (n + 1) =
        y ^ (n + 1) + ringSum (fun k => (nChoose n (k + 1) : R) * x ^ (k + 1) * y ^ (n - k)) n := by
      rw [ringSum_succ_shift]
      have h0 : y * ((nChoose n 0 : R) * x ^ 0 * y ^ (n - 0)) = y ^ (n + 1) := by
        simp only [nChoose, Nat.sub_zero]; grind
      rw [h0]
      congr 1
      apply ringSum_congr
      intro k hk
      have hsub : n - k = (n - (k + 1)) + 1 := by omega
      rw [hsub]; grind
    have hMid : ringSum (fun k => (nChoose (n + 1) (k + 1) : R) * x ^ (k + 1) * y ^ (n - k)) n =
        ringSum (fun k => (nChoose n k : R) * x ^ (k + 1) * y ^ (n - k)) n +
        ringSum (fun k => (nChoose n (k + 1) : R) * x ^ (k + 1) * y ^ (n - k)) n := by
      rw [← ringSum_add]
      apply ringSum_congr
      intro k _
      simp only [nChoose]
      rw [natCast_add_ring]; grind
    rw [hX, hY, hMid]; grind

/-- **Freshman's Dream in any commutative ring of prime characteristic `q`:**
    `(x + y)^q = x^q + y^q` whenever `IsPrime q` and `(q : R) = 0`. -/
theorem freshman_dream {R : Type u} [Lean.Grind.CommRing R] {q : Nat}
    (hq : IsPrime q) (hChar : (q : R) = 0) (x y : R) :
    (x + y) ^ q = x ^ q + y ^ q := by
  have hq2 := hq.1
  cases hq_eq : q with
  | zero => omega
  | succ q' =>
    rw [← hq_eq, binomial_add_pow]
    have hsplit : ringSum (fun k => (nChoose q k : R) * x ^ k * y ^ (q - k)) (q + 1) =
        ringSum (fun k => (nChoose q k : R) * x ^ k * y ^ (q - k)) q +
        (nChoose q q : R) * x ^ q * y ^ (q - q) := rfl
    rw [hsplit, hq_eq, ringSum_succ_shift]
    have h0 : (nChoose (q' + 1) 0 : R) * x ^ 0 * y ^ (q' + 1 - 0) = y ^ (q' + 1) := by
      simp only [nChoose, Nat.sub_zero]; grind
    have hlast : (nChoose (q' + 1) (q' + 1) : R) * x ^ (q' + 1) * y ^ (q' + 1 - (q' + 1)) = x ^ (q' + 1) := by
      rw [nChoose_self, Nat.sub_self]; grind
    have hmid : ringSum (fun k => (nChoose (q' + 1) (k + 1) : R) * x ^ (k + 1) * y ^ (q' + 1 - (k + 1))) q' = 0 := by
      apply ringSum_zero
      intro k hk
      have hdvd : q ∣ nChoose q (k + 1) := hq.dvd_nChoose (by omega) (by omega)
      rw [hq_eq] at hdvd
      rcases hdvd with ⟨m, hm⟩
      have hcast : (nChoose (q' + 1) (k + 1) : R) = 0 := by
        rw [hm, natCast_mul_ring, ← hq_eq, hChar]; grind
      rw [hcast]; grind
    rw [h0, hmid, hlast]; grind

theorem ring_zero_pow {R : Type u} [Lean.Grind.CommRing R] {n : Nat} (hn : 0 < n) :
    (0 : R) ^ n = 0 := by
  cases n with
  | zero => omega
  | succ m => grind

/-- **Fermat's Little Theorem (`x^q = x` in `ZMod q` for any prime `q`).** -/
theorem zmod_pow_prime_eq_self (q : Nat) (hq : IsPrime q) :
    letI : Lean.Grind.Field (ZMod q) := ZMod.mkFieldOfPrime q hq
    ∀ x : ZMod q, x ^ q = x := by
  letI : Lean.Grind.Field (ZMod q) := ZMod.mkFieldOfPrime q hq
  have hChar : ((q : Nat) : ZMod q) = 0 := by
    apply ZMod.ext; change q % q = 0 % q; simp [Nat.mod_self, Nat.zero_mod]
  have h1pow : (1 : ZMod q) ^ q = 1 := by
    have h : ∀ k : Nat, (1 : ZMod q) ^ k = 1 := by
      intro k; induction k with | zero => grind | succ m ihm => grind
    exact h q
  have hNat : ∀ n : Nat, (n : ZMod q) ^ q = (n : ZMod q) := by
    intro n
    induction n with
    | zero =>
      have h0 : ((0 : Nat) : ZMod q) = 0 := rfl
      rw [h0]
      exact ring_zero_pow (by have := hq.1; omega)
    | succ n ih =>
      have h1 : ((n + 1 : Nat) : ZMod q) = (n : ZMod q) + 1 := Lean.Grind.Semiring.ofNat_succ n
      rw [h1, freshman_dream hq hChar, ih, h1pow]
  intro x
  have hx : x = (x.val : ZMod q) := by
    apply ZMod.ext; change x.val = x.val % q; exact (Nat.mod_eq_of_lt x.isLt).symm
  rw [hx, hNat x.val]

/-- **Fermat's Little Theorem (`x^(q-1) = 1` for nonzero `x : ZMod q`, `q` prime).** -/
theorem zmod_fermat_little (q : Nat) (hq : IsPrime q) :
    letI : Lean.Grind.Field (ZMod q) := ZMod.mkFieldOfPrime q hq
    ∀ x : ZMod q, x ≠ 0 → x ^ (q - 1) = 1 := by
  letI : Lean.Grind.Field (ZMod q) := ZMod.mkFieldOfPrime q hq
  intro x hx
  have hq1 : q = (q - 1) + 1 := by have := hq.1; omega
  have hpow : x * x ^ (q - 1) = x := by
    have h1 := zmod_pow_prime_eq_self q hq x
    have h2 : x ^ q = x ^ ((q - 1) + 1) := congrArg (x ^ ·) hq1
    rw [h2] at h1
    grind
  have hinv := Lean.Grind.Field.mul_inv_cancel hx
  grind

/-! ### Multiplicative Order GCD Lemma & Pocklington / Morrison Theorems -/

theorem ring_pow_add {R : Type u} [Lean.Grind.CommRing R] (u : R) (a b : Nat) :
    u ^ (a + b) = u ^ a * u ^ b := by
  induction b with
  | zero => simp; grind
  | succ b ih => rw [← Nat.add_assoc]; grind

theorem ring_pow_mul {R : Type u} [Lean.Grind.CommRing R] (u : R) (a b : Nat) :
    u ^ (a * b) = (u ^ a) ^ b := by
  induction b with
  | zero => simp; grind
  | succ b ih => rw [Nat.mul_succ, ring_pow_add, ih]; grind

theorem ring_one_pow {R : Type u} [Lean.Grind.CommRing R] (n : Nat) : (1 : R) ^ n = 1 := by
  induction n with
  | zero => grind
  | succ n ih => grind

theorem ring_mul_pow {R : Type u} [Lean.Grind.CommRing R] (u v : R) (n : Nat) :
    (u * v) ^ n = u ^ n * v ^ n := by
  induction n with
  | zero => grind
  | succ n ih => grind

theorem ring_pow_gcd_eq_one {R : Type u} [Lean.Grind.CommRing R] {u v : R} (huv : u * v = 1)
    {m n : Nat} (hm : u ^ m = 1) (hn : u ^ n = 1) :
    u ^ (Nat.gcd m n) = 1 := by
  if h0 : n = 0 then
    subst h0; simpa using hm
  else
    have hmod : u ^ (m % n) = 1 := by
      have hdiv : n * (m / n) + m % n = m := Nat.div_add_mod m n
      have h1 : u ^ (n * (m / n)) * u ^ (m % n) = 1 := by
        rw [← ring_pow_add, hdiv]; exact hm
      rw [ring_pow_mul, hn, ring_one_pow] at h1
      grind
    have hgcd : Nat.gcd m n = Nat.gcd n (m % n) := by
      rw [Nat.gcd_comm, Nat.gcd_rec]; exact Nat.gcd_comm _ _
    rw [hgcd]
    exact ring_pow_gcd_eq_one huv hn hmod
termination_by n
decreasing_by exact Nat.mod_lt m (Nat.pos_of_ne_zero h0)

theorem prime_dvd_of_pow_ne_one {R : Type u} [Lean.Grind.CommRing R] {u v : R} (huv : u * v = 1)
    {N M r : Nat} (hr : IsPrime r) (hrN : r ∣ N)
    (hN : u ^ N = 1) (hM : u ^ M = 1) (hne : u ^ (N / r) ≠ 1) :
    r ∣ M := by
  let g := Nat.gcd N M
  have hg : u ^ g = 1 := ring_pow_gcd_eq_one huv hN hM
  have hrg : r ∣ g := by
    apply Classical.byContradiction
    intro hnd
    have hcop : Nat.gcd g r = 1 := hr.coprime_of_not_dvd hnd
    have hgN : g ∣ N := Nat.gcd_dvd_left N M
    have hN_eq : N = r * (N / r) := (Nat.mul_div_cancel' hrN).symm
    rw [hN_eq] at hgN
    have hgdvd : g ∣ (N / r) := dvd_of_dvd_mul_coprime hcop hgN
    rcases hgdvd with ⟨k, hk⟩
    apply hne
    rw [hk, ring_pow_mul, hg, ring_one_pow]
  exact Nat.dvd_trans hrg (Nat.gcd_dvd_right N M)

def listProd : List Nat → Nat
  | [] => 1
  | x :: xs => x * listProd xs

def listPairwiseDistinct : List Nat → Prop
  | [] => True
  | x :: xs => (∀ y ∈ xs, x ≠ y) ∧ listPairwiseDistinct xs

theorem prime_coprime_listProd {r : Nat} (hr : IsPrime r) :
    ∀ L : List Nat, (∀ y ∈ L, IsPrime y ∧ r ≠ y) → Nat.gcd r (listProd L) = 1
  | [], _ => by simp [listProd]
  | y :: ys, h => by
    have hy := h y (List.mem_cons_self ..)
    have hcop_y : Nat.gcd r y = 1 := by
      have hnd : ¬ y ∣ r := by
        intro hd
        rcases hr.2 y hd with h1 | heq
        · have := hy.1.1; omega
        · exact hy.2 heq.symm
      exact hy.1.coprime_of_not_dvd hnd
    have hcop_ys : Nat.gcd r (listProd ys) = 1 :=
      prime_coprime_listProd hr ys (fun z hz => h z (List.mem_cons_of_mem y hz))
    -- If `d ∣ r` and `d ∣ y * listProd ys` then `d = 1`
    have hdiv : Nat.gcd r (y * listProd ys) ∣ r := Nat.gcd_dvd_left _ _
    rcases hr.2 _ hdiv with h1 | hreq
    · exact h1
    · exfalso
      have hdvd : r ∣ y * listProd ys := by rw [← hreq]; exact Nat.gcd_dvd_right _ _
      rcases hr.dvd_mul hdvd with hry | hrys
      · have h1 : r ∣ Nat.gcd r y := Nat.dvd_gcd (Nat.dvd_refl r) hry
        rw [hcop_y] at h1; have := Nat.le_of_dvd (by omega) h1; have := hr.1; omega
      · have h1 : r ∣ Nat.gcd r (listProd ys) := Nat.dvd_gcd (Nat.dvd_refl r) hrys
        rw [hcop_ys] at h1; have := Nat.le_of_dvd (by omega) h1; have := hr.1; omega

theorem listProd_dvd_of_primes :
    ∀ L : List Nat, (∀ r ∈ L, IsPrime r) → listPairwiseDistinct L →
      ∀ M : Nat, (∀ r ∈ L, r ∣ M) → listProd L ∣ M
  | [], _, _, _, _ => Nat.one_dvd _
  | r :: rs, hPr, hDist, M, hDvd => by
    have hr := hPr r (List.mem_cons_self ..)
    have hrM := hDvd r (List.mem_cons_self ..)
    have hrsM := listProd_dvd_of_primes rs
      (fun y hy => hPr y (List.mem_cons_of_mem r hy))
      hDist.2 M
      (fun y hy => hDvd y (List.mem_cons_of_mem r hy))
    have hcop : Nat.gcd r (listProd rs) = 1 :=
      prime_coprime_listProd hr rs (fun y hy =>
        ⟨hPr y (List.mem_cons_of_mem r hy), hDist.1 y hy⟩)
    exact dvd_mul_of_coprime hcop hrM hrsM

/-! ### Fast Structurally-Recursive Modular Exponentiation (Kernel-Friendly) -/

def powModLoop (n : Nat) : Nat → Nat → Nat → Nat → Nat
  | 0, _, _, acc => acc % n
  | f + 1, b, e, acc =>
    if e == 0 then acc % n
    else
      let acc' := if e % 2 == 1 then (acc * b) % n else acc
      powModLoop n f ((b * b) % n) (e / 2) acc'

theorem powModLoop_mod_dvd {n q : Nat} (hq2 : 2 ≤ q) (hqn : q ∣ n) :
    letI : Lean.Grind.CommRing (ZMod q) := ZMod.mkCommRing q hq2
    ∀ (f b e acc : Nat), e < 2 ^ f →
      ((powModLoop n f b e acc : Nat) : ZMod q) = (acc : ZMod q) * (b : ZMod q) ^ e := by
  letI : Lean.Grind.CommRing (ZMod q) := ZMod.mkCommRing q hq2
  have hMod : ∀ x : Nat, ((x % n : Nat) : ZMod q) = (x : ZMod q) := by
    intro x; apply ZMod.ext
    change (x % n) % q = x % q
    exact Nat.mod_mod_of_dvd x hqn
  intro f
  induction f with
  | zero =>
    intro b e acc he
    have he0 : e = 0 := by omega
    subst he0; simp only [powModLoop]; rw [hMod]; grind
  | succ f ih =>
    intro b e acc he
    simp only [powModLoop]
    by_cases he0 : e = 0
    · subst he0; simp [hMod]; grind
    · have hbeq : (e == 0) = false := beq_false_of_ne he0
      simp only [hbeq, Bool.false_eq_true, ↓reduceIte]
      have hhalf : e / 2 < 2 ^ f := by
        have : 2 ^ (f + 1) = 2 * 2 ^ f := by rw [Nat.pow_succ, Nat.mul_comm]
        omega
      by_cases hodd : e % 2 = 1
      · have hodd_b : (e % 2 == 1) = true := beq_iff_eq.mpr hodd
        simp only [hodd_b, ↓reduceIte]
        rw [ih _ _ _ hhalf, hMod, hMod, natCast_mul_ring, natCast_mul_ring]
        have he_eq : e = 2 * (e / 2) + 1 := by omega
        have hsq : ((b : ZMod q) * (b : ZMod q)) ^ (e / 2) = (b : ZMod q) ^ (2 * (e / 2)) := by
          have : (b : ZMod q) * (b : ZMod q) = (b : ZMod q) ^ 2 := by grind
          rw [this, ← ring_pow_mul]
        rw [hsq]
        have hpow_e : (b : ZMod q) ^ e = (b : ZMod q) ^ (2 * (e / 2)) * (b : ZMod q) := by
          calc (b : ZMod q) ^ e = (b : ZMod q) ^ (2 * (e / 2) + 1) := congrArg ((b : ZMod q) ^ ·) he_eq
            _ = (b : ZMod q) ^ (2 * (e / 2)) * (b : ZMod q) ^ 1 := ring_pow_add _ _ _
            _ = (b : ZMod q) ^ (2 * (e / 2)) * (b : ZMod q) := by grind
        rw [hpow_e]; grind
      · have hodd_b : (e % 2 == 1) = false := beq_false_of_ne hodd
        simp only [hodd_b, Bool.false_eq_true, ↓reduceIte]
        rw [ih _ _ _ hhalf, hMod, natCast_mul_ring]
        have he_eq : e = 2 * (e / 2) := by omega
        have hsq : ((b : ZMod q) * (b : ZMod q)) ^ (e / 2) = (b : ZMod q) ^ (2 * (e / 2)) := by
          have : (b : ZMod q) * (b : ZMod q) = (b : ZMod q) ^ 2 := by grind
          rw [this, ← ring_pow_mul]
        rw [hsq, ← he_eq]

/-- **Pocklington Primality Theorem (`p - 1` certificate):**
    Proves `IsPrime n` from a square-free list `L` of distinct prime divisors of `n - 1`
    whose product `F = listProd L` satisfies `F * F > n`. -/
theorem isPrime_of_pocklington {n a fuel : Nat} {L : List Nat}
    (hn2 : 2 ≤ n)
    (hfuel : n - 1 < 2 ^ fuel)
    (hLPr : ∀ r ∈ L, IsPrime r)
    (hLDist : listPairwiseDistinct L)
    (hFdvd : listProd L ∣ (n - 1))
    (hFsq : listProd L * listProd L > n)
    (hFermat : powModLoop n fuel a (n - 1) 1 = 1)
    (hWitness : ∀ r ∈ L, Nat.gcd ((powModLoop n fuel a ((n - 1) / r) 1 + n - 1) % n) n = 1) :
    IsPrime n := by
  apply Classical.byContradiction
  intro hnp
  rcases exists_prime_dvd_le_sqrt hn2 hnp with ⟨q, hq, hqn, hqsq⟩
  letI : Lean.Grind.Field (ZMod q) := ZMod.mkFieldOfPrime q hq
  have ha_powN : (a : ZMod q) ^ (n - 1) = 1 := by
    have h := powModLoop_mod_dvd hq.1 hqn fuel a (n - 1) 1 hfuel
    rw [hFermat] at h
    have : ((1 : Nat) : ZMod q) = (1 : ZMod q) := rfl
    grind
  have ha_ne : (a : ZMod q) ≠ 0 := by
    intro h0
    have hn1 : n - 1 ≠ 0 := by omega
    cases hm : n - 1 with
    | zero => exact absurd hm hn1
    | succ m =>
      rw [hm, h0] at ha_powN
      exact (@Lean.Grind.Field.zero_ne_one (ZMod q) _) (by grind)
  have ha_inv : (a : ZMod q) * (a : ZMod q)⁻¹ = 1 := Lean.Grind.Field.mul_inv_cancel ha_ne
  have ha_powQ : (a : ZMod q) ^ (q - 1) = 1 := zmod_fermat_little q hq (a : ZMod q) ha_ne
  have hRdvd : ∀ r ∈ L, r ∣ (q - 1) := by
    intro r hr
    have hrPr := hLPr r hr
    have hrF : r ∣ listProd L := by
      clear hWitness hFermat hFsq hFdvd hLDist hLPr
      induction L with
      | nil => cases hr
      | cons x xs ih =>
        rcases List.mem_cons.mp hr with rfl | hmem
        · exact ⟨listProd xs, rfl⟩
        · exact Nat.dvd_trans (ih hmem) ⟨x, Nat.mul_comm _ _⟩
    have hrN : r ∣ (n - 1) := Nat.dvd_trans hrF hFdvd
    have hne : (a : ZMod q) ^ ((n - 1) / r) ≠ 1 := by
      intro heq
      have hlt : (n - 1) / r < 2 ^ fuel := Nat.lt_of_le_of_lt (Nat.div_le_self _ _) hfuel
      have hp := powModLoop_mod_dvd hq.1 hqn fuel a ((n - 1) / r) 1 hlt
      rw [heq] at hp
      have hval1 : powModLoop n fuel a ((n - 1) / r) 1 % q = 1 := by
        have hv := congrArg ZMod.val hp
        change powModLoop n fuel a ((n - 1) / r) 1 % q = ((1 % q) * (1 % q)) % q at hv
        have h1q : 1 % q = 1 := Nat.mod_eq_of_lt (by have := hq.1; omega)
        rw [h1q] at hv; simpa [h1q] using hv
      let w := powModLoop n fuel a ((n - 1) / r) 1
      have hq_dvd_w : q ∣ (w + n - 1) % n := by
        have hmod : ((w + n - 1) % n) % q = (w + n - 1) % q := Nat.mod_mod_of_dvd _ hqn
        have hq0 : ((w + n - 1) % n) % q = 0 := by
          rw [hmod]
          rcases hqn with ⟨k, hk⟩
          have hw1 : 1 ≤ w := by
            by_cases hw0 : w = 0
            · have : w % q = 1 := hval1
              rw [hw0, Nat.zero_mod] at this; omega
            · omega
          have hwn : w + n - 1 = (w - 1) + n := by omega
          rw [hwn, hk, Nat.add_mul_mod_self_left]
          have hw_eq : w = q * (w / q) + 1 := by
            have hdm := Nat.div_add_mod w q
            have hvalw : w % q = 1 := hval1
            omega
          have hw1_eq : w - 1 = q * (w / q) := by omega
          rw [hw1_eq, Nat.mul_mod_right]
        exact Nat.dvd_of_mod_eq_zero hq0
      have hgcd_dvd : q ∣ Nat.gcd ((w + n - 1) % n) n := Nat.dvd_gcd hq_dvd_w hqn
      have hwit := hWitness r hr
      change Nat.gcd ((w + n - 1) % n) n = 1 at hwit
      rw [hwit] at hgcd_dvd
      have := Nat.le_of_dvd (by omega) hgcd_dvd
      have := hq.1; omega
    exact prime_dvd_of_pow_ne_one ha_inv hrPr hrN ha_powN ha_powQ hne
  have hFdvdQ : listProd L ∣ (q - 1) := listProd_dvd_of_primes L hLPr hLDist (q - 1) hRdvd
  have hqpos : 0 < q - 1 := by have := hq.1; omega
  have hFle : listProd L ≤ q - 1 := Nat.le_of_dvd hqpos hFdvdQ
  have hFlt : listProd L < q := by omega
  have hsq_lt : listProd L * listProd L ≤ q * q := Nat.mul_le_mul (by omega) (by omega)
  omega

/-! ### Quadratic Extension `Quad q D = ZMod q [√D]` & Morrison (`p + 1`) Primality -/

/-- Elements `re + im·√D` in the quadratic extension ring `ZMod q [t] / (t² - D)`. -/
structure Quad (q D : Nat) where
  re : ZMod q
  im : ZMod q
  deriving DecidableEq

namespace Quad

def add {q D : Nat} (hq : 0 < q) (x y : Quad q D) : Quad q D :=
  ⟨ZMod.add hq x.re y.re, ZMod.add hq x.im y.im⟩

def neg {q D : Nat} (hq : 0 < q) (x : Quad q D) : Quad q D :=
  ⟨ZMod.neg hq x.re, ZMod.neg hq x.im⟩

def mul {q D : Nat} (hq : 0 < q) (x y : Quad q D) : Quad q D :=
  let d : ZMod q := ZMod.ofNat' q hq D
  ⟨ZMod.add hq (ZMod.mul hq x.re y.re) (ZMod.mul hq d (ZMod.mul hq x.im y.im)),
   ZMod.add hq (ZMod.mul hq x.re y.im) (ZMod.mul hq x.im y.re)⟩

def ofNat' (q D : Nat) (hq : 0 < q) (n : Nat) : Quad q D :=
  ⟨ZMod.ofNat' q hq n, ZMod.ofNat' q hq 0⟩

def ofInt' (q D : Nat) (hq : 0 < q) (i : Int) : Quad q D :=
  ⟨ZMod.ofInt' q hq i, ZMod.ofNat' q hq 0⟩

def npow {q D : Nat} (hq : 0 < q) (x : Quad q D) : Nat → Quad q D
  | 0 => ofNat' q D hq 1
  | n + 1 => mul hq (npow hq x n) x

theorem ext {q D : Nat} {x y : Quad q D} (h1 : x.re = y.re) (h2 : x.im = y.im) : x = y := by
  cases x; cases y; cases h1; cases h2; rfl

@[instance_reducible]
def mkCommRing (q D : Nat) (hq2 : 2 ≤ q) : Lean.Grind.CommRing (Quad q D) :=
  have hq : 0 < q := by omega
  letI : Lean.Grind.CommRing (ZMod q) := ZMod.mkCommRing q hq2
  have hAdd : ∀ x y : ZMod q, ZMod.add hq x y = x + y := fun _ _ => rfl
  have hMul : ∀ x y : ZMod q, ZMod.mul hq x y = x * y := fun _ _ => rfl
  have hNeg : ∀ x : ZMod q, ZMod.neg hq x = -x := fun _ => rfl
  have h0 : ZMod.ofNat' q hq 0 = (0 : ZMod q) := rfl
  have h1 : ZMod.ofNat' q hq 1 = (1 : ZMod q) := rfl
  let instAdd : Add (Quad q D) := ⟨add hq⟩
  let instMul : Mul (Quad q D) := ⟨mul hq⟩
  let instNatCast : NatCast (Quad q D) := ⟨ofNat' q D hq⟩
  let instOfNat : ∀ n : Nat, OfNat (Quad q D) n := fun n => ⟨ofNat' q D hq n⟩
  let instNSMul : SMul Nat (Quad q D) := ⟨fun n a => mul hq (ofNat' q D hq n) a⟩
  let instNPow : HPow (Quad q D) Nat (Quad q D) := ⟨npow hq⟩
  let instNeg : Neg (Quad q D) := ⟨neg hq⟩
  let instSub : Sub (Quad q D) := ⟨fun a b => add hq a (neg hq b)⟩
  let instIntCast : IntCast (Quad q D) := ⟨ofInt' q D hq⟩
  let instZSMul : SMul Int (Quad q D) := ⟨fun i a => mul hq (ofInt' q D hq i) a⟩
  let instSemiring : Lean.Grind.Semiring (Quad q D) := {
    toAdd := instAdd
    toMul := instMul
    natCast := instNatCast
    ofNat := instOfNat
    nsmul := instNSMul
    npow := instNPow
    add_zero := fun a => by
      apply ext
      · change ZMod.add hq a.re (ZMod.ofNat' q hq 0) = a.re; rw [hAdd, h0]; grind
      · change ZMod.add hq a.im (ZMod.ofNat' q hq 0) = a.im; rw [hAdd, h0]; grind
    add_comm := fun a b => by
      apply ext
      · change ZMod.add hq a.re b.re = ZMod.add hq b.re a.re; simp only [hAdd]; grind
      · change ZMod.add hq a.im b.im = ZMod.add hq b.im a.im; simp only [hAdd]; grind
    add_assoc := fun a b c => by
      apply ext
      · change ZMod.add hq (ZMod.add hq a.re b.re) c.re = ZMod.add hq a.re (ZMod.add hq b.re c.re)
        simp only [hAdd]; grind
      · change ZMod.add hq (ZMod.add hq a.im b.im) c.im = ZMod.add hq a.im (ZMod.add hq b.im c.im)
        simp only [hAdd]; grind
    mul_assoc := fun a b c => by
      apply ext
      · change (mul hq (mul hq a b) c).re = (mul hq a (mul hq b c)).re
        dsimp only [mul]; simp only [hAdd, hMul]; grind
      · change (mul hq (mul hq a b) c).im = (mul hq a (mul hq b c)).im
        dsimp only [mul]; simp only [hAdd, hMul]; grind
    mul_one := fun a => by
      apply ext
      · change (mul hq a (ofNat' q D hq 1)).re = a.re
        dsimp only [mul, ofNat']; simp only [hAdd, hMul, h0, h1]; grind
      · change (mul hq a (ofNat' q D hq 1)).im = a.im
        dsimp only [mul, ofNat']; simp only [hAdd, hMul, h0, h1]; grind
    one_mul := fun a => by
      apply ext
      · change (mul hq (ofNat' q D hq 1) a).re = a.re
        dsimp only [mul, ofNat']; simp only [hAdd, hMul, h0, h1]; grind
      · change (mul hq (ofNat' q D hq 1) a).im = a.im
        dsimp only [mul, ofNat']; simp only [hAdd, hMul, h0, h1]; grind
    left_distrib := fun a b c => by
      apply ext
      · change (mul hq a (add hq b c)).re = (add hq (mul hq a b) (mul hq a c)).re
        dsimp only [add, mul]; simp only [hAdd, hMul]; grind
      · change (mul hq a (add hq b c)).im = (add hq (mul hq a b) (mul hq a c)).im
        dsimp only [add, mul]; simp only [hAdd, hMul]; grind
    right_distrib := fun a b c => by
      apply ext
      · change (mul hq (add hq a b) c).re = (add hq (mul hq a c) (mul hq b c)).re
        dsimp only [add, mul]; simp only [hAdd, hMul]; grind
      · change (mul hq (add hq a b) c).im = (add hq (mul hq a c) (mul hq b c)).im
        dsimp only [add, mul]; simp only [hAdd, hMul]; grind
    zero_mul := fun a => by
      apply ext
      · change (mul hq (ofNat' q D hq 0) a).re = (ofNat' q D hq 0).re
        dsimp only [mul, ofNat']; simp only [hAdd, hMul, h0]; grind
      · change (mul hq (ofNat' q D hq 0) a).im = (ofNat' q D hq 0).im
        dsimp only [mul, ofNat']; simp only [hAdd, hMul, h0]; grind
    mul_zero := fun a => by
      apply ext
      · change (mul hq a (ofNat' q D hq 0)).re = (ofNat' q D hq 0).re
        dsimp only [mul, ofNat']; simp only [hAdd, hMul, h0]; grind
      · change (mul hq a (ofNat' q D hq 0)).im = (ofNat' q D hq 0).im
        dsimp only [mul, ofNat']; simp only [hAdd, hMul, h0]; grind
    pow_zero := fun _ => rfl
    pow_succ := fun _ _ => rfl
    ofNat_succ := fun n => by
      apply ext
      · change ZMod.ofNat' q hq (n + 1) = ZMod.add hq (ZMod.ofNat' q hq n) (ZMod.ofNat' q hq 1)
        rw [hAdd]; exact Lean.Grind.Semiring.ofNat_succ n
      · change ZMod.ofNat' q hq 0 = ZMod.add hq (ZMod.ofNat' q hq 0) (ZMod.ofNat' q hq 0)
        rw [hAdd, h0]; grind
    ofNat_eq_natCast := fun _ => rfl
    nsmul_eq_natCast_mul := fun _ _ => rfl
  }
  let instRing : Lean.Grind.Ring (Quad q D) := {
    toSemiring := instSemiring
    toNeg := instNeg
    toSub := instSub
    intCast := instIntCast
    zsmul := instZSMul
    neg_add_cancel := fun a => by
      apply ext
      · change ZMod.add hq (ZMod.neg hq a.re) a.re = ZMod.ofNat' q hq 0
        rw [hAdd, hNeg, h0]; grind
      · change ZMod.add hq (ZMod.neg hq a.im) a.im = ZMod.ofNat' q hq 0
        rw [hAdd, hNeg, h0]; grind
    sub_eq_add_neg := fun _ _ => rfl
    neg_zsmul := fun i a => by
      have hi : ZMod.ofInt' q hq (-i) = -ZMod.ofInt' q hq i :=
        Lean.Grind.Ring.intCast_neg i
      apply ext
      · change (mul hq (ofInt' q D hq (-i)) a).re = (neg hq (mul hq (ofInt' q D hq i) a)).re
        dsimp only [mul, neg, ofInt']; simp only [hAdd, hMul, hNeg, h0, hi]; grind
      · change (mul hq (ofInt' q D hq (-i)) a).im = (neg hq (mul hq (ofInt' q D hq i) a)).im
        dsimp only [mul, neg, ofInt']; simp only [hAdd, hMul, hNeg, h0, hi]; grind
    zsmul_natCast_eq_nsmul := fun _ _ => rfl
    intCast_ofNat := fun _ => rfl
    intCast_neg := fun i => by
      have hi : ZMod.ofInt' q hq (-i) = -ZMod.ofInt' q hq i :=
        Lean.Grind.Ring.intCast_neg i
      apply ext
      · change ZMod.ofInt' q hq (-i) = ZMod.neg hq (ZMod.ofInt' q hq i); rw [hNeg, hi]
      · change ZMod.ofNat' q hq 0 = ZMod.neg hq (ZMod.ofNat' q hq 0); rw [hNeg, h0]; grind
  }
  {
    toRing := instRing
    mul_comm := fun a b => by
      apply ext
      · change (mul hq a b).re = (mul hq b a).re; dsimp only [mul]; simp only [hAdd, hMul]; grind
      · change (mul hq a b).im = (mul hq b a).im; dsimp only [mul]; simp only [hAdd, hMul]; grind
  }

end Quad

def quadMulNat (n D : Nat) (x y : Nat × Nat) : Nat × Nat :=
  ((x.1 * y.1 + D * ((x.2 * y.2) % n)) % n, (x.1 * y.2 + x.2 * y.1) % n)

def quadPowLoop (n D : Nat) : Nat → Nat × Nat → Nat → Nat × Nat → Nat × Nat
  | 0, _, _, acc => (acc.1 % n, acc.2 % n)
  | f + 1, b, e, acc =>
    if e == 0 then (acc.1 % n, acc.2 % n)
    else
      let acc' := if e % 2 == 1 then quadMulNat n D acc b else acc
      quadPowLoop n D f (quadMulNat n D b b) (e / 2) acc'

theorem quadPowLoop_mod_dvd {n q D : Nat} (hq2 : 2 ≤ q) (hqn : q ∣ n) :
    letI : Lean.Grind.CommRing (ZMod q) := ZMod.mkCommRing q hq2
    letI : Lean.Grind.CommRing (Quad q D) := Quad.mkCommRing q D hq2
    ∀ (f : Nat) (b : Nat × Nat) (e : Nat) (acc : Nat × Nat), e < 2 ^ f →
      (⟨((quadPowLoop n D f b e acc).1 : ZMod q), ((quadPowLoop n D f b e acc).2 : ZMod q)⟩ : Quad q D) =
      (⟨(acc.1 : ZMod q), (acc.2 : ZMod q)⟩ : Quad q D) *
        (⟨(b.1 : ZMod q), (b.2 : ZMod q)⟩ : Quad q D) ^ e := by
  letI : Lean.Grind.CommRing (ZMod q) := ZMod.mkCommRing q hq2
  letI : Lean.Grind.CommRing (Quad q D) := Quad.mkCommRing q D hq2
  have hMod : ∀ x : Nat, ((x % n : Nat) : ZMod q) = (x : ZMod q) := by
    intro x; apply ZMod.ext
    change (x % n) % q = x % q; exact Nat.mod_mod_of_dvd x hqn
  have hAddCast : ∀ x y : Nat, ((x + y : Nat) : ZMod q) = (x : ZMod q) + (y : ZMod q) := by
    intro x y; apply ZMod.ext
    change (x + y) % q = (x % q + y % q) % q; exact Nat.add_mod x y q
  have hQMul : ∀ x y : Nat × Nat,
      (⟨((quadMulNat n D x y).1 : ZMod q), ((quadMulNat n D x y).2 : ZMod q)⟩ : Quad q D) =
      (⟨(x.1 : ZMod q), (x.2 : ZMod q)⟩ : Quad q D) * (⟨(y.1 : ZMod q), (y.2 : ZMod q)⟩ : Quad q D) := by
    intro x y
    apply Quad.ext
    · dsimp only [quadMulNat]
      rw [hMod, hAddCast, natCast_mul_ring, natCast_mul_ring, hMod, natCast_mul_ring]
      rfl
    · dsimp only [quadMulNat]
      rw [hMod, hAddCast, natCast_mul_ring, natCast_mul_ring]
      rfl
  intro f
  induction f with
  | zero =>
    intro b e acc he
    have he0 : e = 0 := by omega
    subst he0; simp only [quadPowLoop]
    have h1 : (⟨((acc.1 % n : Nat) : ZMod q), ((acc.2 % n : Nat) : ZMod q)⟩ : Quad q D) =
        ⟨(acc.1 : ZMod q), (acc.2 : ZMod q)⟩ := by
      apply Quad.ext <;> exact hMod _
    rw [h1]; grind
  | succ f ih =>
    intro b e acc he
    simp only [quadPowLoop]
    by_cases he0 : e = 0
    · subst he0
      simp only [beq_self_eq_true, ↓reduceIte]
      have h1 : (⟨((acc.1 % n : Nat) : ZMod q), ((acc.2 % n : Nat) : ZMod q)⟩ : Quad q D) =
          ⟨(acc.1 : ZMod q), (acc.2 : ZMod q)⟩ := by
        apply Quad.ext <;> exact hMod _
      rw [h1]; grind
    · have hbeq : (e == 0) = false := beq_false_of_ne he0
      simp only [hbeq, Bool.false_eq_true, ↓reduceIte]
      have hhalf : e / 2 < 2 ^ f := by
        have : 2 ^ (f + 1) = 2 * 2 ^ f := by rw [Nat.pow_succ, Nat.mul_comm]
        omega
      let bq : Quad q D := ⟨(b.1 : ZMod q), (b.2 : ZMod q)⟩
      let accq : Quad q D := ⟨(acc.1 : ZMod q), (acc.2 : ZMod q)⟩
      by_cases hodd : e % 2 = 1
      · have hodd_b : (e % 2 == 1) = true := beq_iff_eq.mpr hodd
        simp only [hodd_b, ↓reduceIte]
        rw [ih _ _ _ hhalf, hQMul, hQMul]
        have he_eq : e = 2 * (e / 2) + 1 := by omega
        have hsq : (bq * bq) ^ (e / 2) = bq ^ (2 * (e / 2)) := by
          have : bq * bq = bq ^ 2 := by grind
          rw [this, ← ring_pow_mul]
        rw [hsq]
        have hpow_e : bq ^ e = bq ^ (2 * (e / 2)) * bq := by
          calc bq ^ e = bq ^ (2 * (e / 2) + 1) := congrArg (bq ^ ·) he_eq
            _ = bq ^ (2 * (e / 2)) * bq ^ 1 := ring_pow_add _ _ _
            _ = bq ^ (2 * (e / 2)) * bq := by grind
        rw [hpow_e]; grind
      · have hodd_b : (e % 2 == 1) = false := beq_false_of_ne hodd
        simp only [hodd_b, Bool.false_eq_true, ↓reduceIte]
        rw [ih _ _ _ hhalf, hQMul]
        have he_eq : e = 2 * (e / 2) := by omega
        have hsq : (bq * bq) ^ (e / 2) = bq ^ (2 * (e / 2)) := by
          have : bq * bq = bq ^ 2 := by grind
          rw [this, ← ring_pow_mul]
        rw [hsq, ← he_eq]

/-- **Quadratic Frobenius in `Quad q D` (for any odd prime `q` and `D % q ≠ 0`):**
    Every norm-1 element `α = (a, b)` satisfies EITHER `α^(q - 1) = 1` OR `α^(q + 1) = 1`.
    Requires ZERO quadratic reciprocity! -/
theorem quad_norm1_order_dichotomy {q D : Nat} (hq : IsPrime q) (hqOdd : q % 2 = 1)
    (hDqNat : D % q ≠ 0) :
    letI : Lean.Grind.Field (ZMod q) := ZMod.mkFieldOfPrime q hq
    letI : Lean.Grind.CommRing (Quad q D) := Quad.mkCommRing q D hq.1
    ∀ (a b : ZMod q), a ^ 2 - (D : ZMod q) * b ^ 2 = 1 →
      (⟨a, b⟩ : Quad q D) ^ (q - 1) = 1 ∨ (⟨a, b⟩ : Quad q D) ^ (q + 1) = 1 := by
  letI : Lean.Grind.Field (ZMod q) := ZMod.mkFieldOfPrime q hq
  letI : Lean.Grind.CommRing (Quad q D) := Quad.mkCommRing q D hq.1
  have hDq : (D : ZMod q) ≠ 0 := by
    intro h0
    have hv := congrArg ZMod.val h0
    change D % q = 0 % q at hv
    rw [Nat.zero_mod] at hv; exact hDqNat hv
  intro a b hnorm
  have hChar : ((q : Nat) : Quad q D) = 0 := by
    apply Quad.ext
    · apply ZMod.ext; change q % q = 0 % q; simp [Nat.mod_self, Nat.zero_mod]
    · rfl
  have hm_eq : q = 2 * (q / 2) + 1 := by omega
  let m := q / 2
  have hDm_sq : ((D : ZMod q) ^ m) ^ 2 = 1 := by
    have h1 : ((D : ZMod q) ^ m) ^ 2 = (D : ZMod q) ^ (q - 1) := by
      rw [← ring_pow_mul]
      have : m * 2 = q - 1 := by omega
      rw [this]
    rw [h1]
    exact zmod_fermat_little q hq (D : ZMod q) hDq
  have hDm_pm : (D : ZMod q) ^ m = 1 ∨ (D : ZMod q) ^ m = -1 := by
    have hfac : ((D : ZMod q) ^ m - 1) * ((D : ZMod q) ^ m + 1) = 0 := by grind
    by_cases h1 : (D : ZMod q) ^ m - 1 = 0
    · exact Or.inl (by grind)
    · right
      have hinv := Lean.Grind.Field.mul_inv_cancel h1
      have : ((D : ZMod q) ^ m - 1)⁻¹ * (((D : ZMod q) ^ m - 1) * ((D : ZMod q) ^ m + 1)) = 0 := by
        rw [hfac]; grind
      grind
  -- Compute `(a, b)^q = (a, 0)^q + (0, b)^q = (a^q, 0) + (0, b^q * D^m)`
  have hPowRe : ∀ (x : ZMod q) (k : Nat), (⟨x, 0⟩ : Quad q D) ^ k = ⟨x ^ k, 0⟩ := by
    intro x k; induction k with
    | zero => apply Quad.ext <;> rfl
    | succ k ih =>
      have : (⟨x, 0⟩ : Quad q D) ^ (k + 1) = (⟨x, 0⟩ : Quad q D) ^ k * ⟨x, 0⟩ := rfl
      rw [this, ih]; apply Quad.ext
      · change x ^ k * x + (D : ZMod q) * (0 * 0) = x ^ (k + 1); grind
      · change x ^ k * 0 + 0 * x = 0; grind
  have hPowImEven : ∀ (y : ZMod q) (k : Nat),
      (⟨0, y⟩ : Quad q D) ^ (2 * k) = ⟨(D : ZMod q) ^ k * y ^ (2 * k), 0⟩ := by
    intro y k; induction k with
    | zero =>
      apply Quad.ext
      · change (1 : ZMod q) = (D : ZMod q) ^ 0 * y ^ (2 * 0); grind
      · change (0 : ZMod q) = 0; rfl
    | succ k ih =>
      have h2k : 2 * (k + 1) = 2 * k + 2 := by omega
      rw [h2k, ring_pow_add, ih]
      have hsq : (⟨0, y⟩ : Quad q D) ^ 2 = ⟨(D : ZMod q) * y ^ 2, 0⟩ := by
        apply Quad.ext
        · change (1 * 0 + (D : ZMod q) * (0 * y)) * 0 +
            (D : ZMod q) * ((1 * y + 0 * 0) * y) = (D : ZMod q) * y ^ 2; grind
        · change (1 * 0 + (D : ZMod q) * (0 * y)) * y + (1 * y + 0 * 0) * 0 = 0; grind
      rw [hsq]
      apply Quad.ext
      · change (D : ZMod q) ^ k * y ^ (2 * k) * ((D : ZMod q) * y ^ 2) +
          (D : ZMod q) * (0 * 0) = (D : ZMod q) ^ (k + 1) * y ^ (2 * k + 2)
        rw [ring_pow_add]; grind
      · change (D : ZMod q) ^ k * y ^ (2 * k) * 0 + 0 * ((D : ZMod q) * y ^ 2) = 0; grind
  have hFrob : (⟨a, b⟩ : Quad q D) ^ q = ⟨a, b * (D : ZMod q) ^ m⟩ := by
    have hsplit : (⟨a, b⟩ : Quad q D) = ⟨a, 0⟩ + ⟨0, b⟩ := by
      apply Quad.ext
      · change a = a + 0; grind
      · change b = 0 + b; grind
    rw [hsplit, freshman_dream hq hChar, hPowRe]
    have hImQ : (⟨0, b⟩ : Quad q D) ^ q = ⟨0, b ^ q * (D : ZMod q) ^ m⟩ := by
      have h1 : (⟨0, b⟩ : Quad q D) ^ 1 = ⟨0, b⟩ := by grind
      have hqPow : (⟨0, b⟩ : Quad q D) ^ q = (⟨0, b⟩ : Quad q D) ^ (2 * m + 1) :=
        congrArg ((⟨0, b⟩ : Quad q D) ^ ·) hm_eq
      have hbqPow : b ^ q = b ^ (2 * m + 1) := congrArg (b ^ ·) hm_eq
      rw [hqPow, hbqPow, ring_pow_add, hPowImEven, h1]
      apply Quad.ext
      · change (D : ZMod q) ^ m * b ^ (2 * m) * 0 + (D : ZMod q) * (0 * b) = 0; grind
      · change (D : ZMod q) ^ m * b ^ (2 * m) * b + 0 * 0 = b ^ (2 * m + 1) * (D : ZMod q) ^ m
        rw [ring_pow_add]; grind
    rw [hImQ, zmod_pow_prime_eq_self q hq a, zmod_pow_prime_eq_self q hq b]
    apply Quad.ext
    · change a + 0 = a; grind
    · change 0 + b * (D : ZMod q) ^ m = b * (D : ZMod q) ^ m; grind
  have hConj : (⟨a, b⟩ : Quad q D) * ⟨a, -b⟩ = 1 := by
    apply Quad.ext
    · change a * a + (D : ZMod q) * (b * (-b)) = 1; grind
    · change a * (-b) + b * a = 0; grind
  rcases hDm_pm with h1 | hm1
  · left
    have hq1 : q = (q - 1) + 1 := by have := hq.1; omega
    have hEq : (⟨a, b⟩ : Quad q D) ^ (q - 1) * ⟨a, b⟩ = ⟨a, b⟩ := by
      have : (⟨a, b⟩ : Quad q D) ^ (q - 1) * ⟨a, b⟩ = (⟨a, b⟩ : Quad q D) ^ q := by
        exact (congrArg ((⟨a, b⟩ : Quad q D) ^ ·) hq1).symm
      rw [this, hFrob, h1]; apply Quad.ext <;> grind
    calc (⟨a, b⟩ : Quad q D) ^ (q - 1)
        = (⟨a, b⟩ : Quad q D) ^ (q - 1) * (⟨a, b⟩ * ⟨a, -b⟩) := by rw [hConj]; grind
      _ = ((⟨a, b⟩ : Quad q D) ^ (q - 1) * ⟨a, b⟩) * ⟨a, -b⟩ := by grind
      _ = ⟨a, b⟩ * ⟨a, -b⟩ := by rw [hEq]
      _ = 1 := hConj
  · right
    have hEq : (⟨a, b⟩ : Quad q D) ^ q = ⟨a, -b⟩ := by
      rw [hFrob, hm1]; apply Quad.ext <;> grind
    have : (⟨a, b⟩ : Quad q D) ^ (q + 1) = (⟨a, b⟩ : Quad q D) ^ q * ⟨a, b⟩ := rfl
    rw [this, hEq]
    calc (⟨a, -b⟩ : Quad q D) * ⟨a, b⟩ = ⟨a, b⟩ * ⟨a, -b⟩ := by grind
      _ = 1 := hConj

/-- **Morrison (`p + 1`) Primality Theorem (Norm-1 Quadratic Frobenius, zero quadratic reciprocity):**
    Proves `IsPrime n` from odd `n ≥ 3`, a square-free list `L` of distinct prime divisors of `n + 1`
    whose product `F = listProd L` satisfies `(F - 1)^2 > n`, and a norm-1 witness `(a, b)` in
    `ZMod n [√D]`. -/
theorem isPrime_of_morrison {n D a b fuel : Nat} {L : List Nat}
    (hn3 : 3 ≤ n)
    (hnOdd : n % 2 = 1)
    (hfuel : n + 1 < 2 ^ fuel)
    (hLPr : ∀ r ∈ L, IsPrime r)
    (hLDist : listPairwiseDistinct L)
    (hFdvd : listProd L ∣ (n + 1))
    (hFsq : (listProd L - 1) * (listProd L - 1) > n)
    (hDcop : Nat.gcd D n = 1)
    (hNorm : (a * a + n - (D * ((b * b) % n)) % n) % n = 1)
    (hOrder : quadPowLoop n D fuel (a % n, b % n) (n + 1) (1 % n, 0) = (1 % n, 0))
    (hWitness : ∀ r ∈ L,
      let res := quadPowLoop n D fuel (a % n, b % n) ((n + 1) / r) (1 % n, 0)
      Nat.gcd ((res.1 + n - 1) % n) n = 1 ∨ Nat.gcd res.2 n = 1) :
    IsPrime n := by
  apply Classical.byContradiction
  intro hnp
  rcases exists_prime_dvd_le_sqrt (by omega) hnp with ⟨q, hq, hqn, hqsq⟩
  have hqOdd : q % 2 = 1 := by
    rcases hqn with ⟨k, hk⟩
    have h1 : (q * k) % 2 = 1 := by rw [← hk]; exact hnOdd
    rw [Nat.mul_mod] at h1
    by_cases h0 : q % 2 = 0
    · rw [h0] at h1; simp at h1
    · omega
  letI : Lean.Grind.Field (ZMod q) := ZMod.mkFieldOfPrime q hq
  letI : Lean.Grind.CommRing (Quad q D) := Quad.mkCommRing q D hq.1
  have hDqNat : D % q ≠ 0 := by
    intro h0
    have hqD : q ∣ D := Nat.dvd_of_mod_eq_zero h0
    have h1 : q ∣ Nat.gcd D n := Nat.dvd_gcd hqD hqn
    rw [hDcop] at h1
    have := Nat.le_of_dvd (by omega) h1; have := hq.1; omega
  have hMod : ∀ x : Nat, ((x % n : Nat) : ZMod q) = (x : ZMod q) := by
    intro x; apply ZMod.ext; change (x % n) % q = x % q; exact Nat.mod_mod_of_dvd x hqn
  have hNormQ : (a : ZMod q) ^ 2 - (D : ZMod q) * (b : ZMod q) ^ 2 = 1 := by
    have h1q : 1 % q = 1 := Nat.mod_eq_of_lt (by have := hq.1; omega)
    have hsub_mod : ((a * a + n - (D * ((b * b) % n)) % n) % n : ZMod q) = (1 : ZMod q) := by
      rw [hNorm]; rfl
    rw [hMod] at hsub_mod
    have hle : (D * ((b * b) % n)) % n ≤ a * a + n := by
      have : (D * ((b * b) % n)) % n < n := Nat.mod_lt _ (by omega)
      omega
    have hadd_nat : (a * a + n - (D * ((b * b) % n)) % n) + (D * ((b * b) % n)) % n = a * a + n :=
      Nat.sub_add_cancel hle
    have hAddCast : ∀ x y : Nat, ((x + y : Nat) : ZMod q) = (x : ZMod q) + (y : ZMod q) := by
      intro x y; apply ZMod.ext; change (x + y) % q = (x % q + y % q) % q; exact Nat.add_mod x y q
    have hEq := congrArg (fun x : Nat => (x : ZMod q)) hadd_nat
    rw [hAddCast, hAddCast, hsub_mod, hMod, natCast_mul_ring, hMod, natCast_mul_ring,
        natCast_mul_ring] at hEq
    have hn0 : (n : ZMod q) = 0 := by
      apply ZMod.ext; change n % q = 0 % q; rw [Nat.mod_eq_zero_of_dvd hqn, Nat.zero_mod]
    rw [hn0] at hEq
    grind
  let α : Quad q D := ⟨(a : ZMod q), (b : ZMod q)⟩
  let αConj : Quad q D := ⟨(a : ZMod q), -(b : ZMod q)⟩
  have hInv : α * αConj = 1 := by
    apply Quad.ext
    · change (a : ZMod q) * (a : ZMod q) + (D : ZMod q) * ((b : ZMod q) * -(b : ZMod q)) = 1
      grind
    · change (a : ZMod q) * -(b : ZMod q) + (b : ZMod q) * (a : ZMod q) = 0; grind
  have hPowN : α ^ (n + 1) = 1 := by
    have h := quadPowLoop_mod_dvd (D := D) hq.1 hqn fuel (a % n, b % n) (n + 1) (1 % n, 0) hfuel
    rw [hOrder] at h
    have h1 : (⟨((1 % n : Nat) : ZMod q), ((0 : Nat) : ZMod q)⟩ : Quad q D) = 1 := by
      apply Quad.ext
      · rw [hMod]; rfl
      · rfl
    have hbase : (⟨((a % n : Nat) : ZMod q), ((b % n : Nat) : ZMod q)⟩ : Quad q D) = α := by
      apply Quad.ext <;> exact hMod _
    rw [h1, hbase] at h
    grind
  have hDich := quad_norm1_order_dichotomy (D := D) hq hqOdd hDqNat (a : ZMod q) (b : ZMod q) hNormQ
  have hExM : ∃ M : Nat, 0 < M ∧ M ≤ q + 1 ∧ α ^ M = 1 := by
    rcases hDich with hm | hp
    · exact ⟨q - 1, by have := hq.1; omega, by omega, hm⟩
    · exact ⟨q + 1, by omega, Nat.le_refl _, hp⟩
  rcases hExM with ⟨M, hMpos, hMle, hPowM⟩
  have hRdvd : ∀ r ∈ L, r ∣ M := by
    intro r hr
    have hrPr := hLPr r hr
    have hrF : r ∣ listProd L := by
      clear hWitness hOrder hNorm hDcop hFsq hFdvd hLDist hLPr
      induction L with
      | nil => cases hr
      | cons x xs ih =>
        rcases List.mem_cons.mp hr with rfl | hmem
        · exact ⟨listProd xs, rfl⟩
        · exact Nat.dvd_trans (ih hmem) ⟨x, Nat.mul_comm _ _⟩
    have hrN : r ∣ (n + 1) := Nat.dvd_trans hrF hFdvd
    have hne : α ^ ((n + 1) / r) ≠ 1 := by
      intro heq
      have hlt : (n + 1) / r < 2 ^ fuel := Nat.lt_of_le_of_lt (Nat.div_le_self _ _) hfuel
      have hp := quadPowLoop_mod_dvd (D := D) hq.1 hqn fuel (a % n, b % n) ((n + 1) / r) (1 % n, 0) hlt
      have h1 : (⟨((1 % n : Nat) : ZMod q), ((0 : Nat) : ZMod q)⟩ : Quad q D) = 1 := by
        apply Quad.ext
        · rw [hMod]; rfl
        · rfl
      have hbase : (⟨((a % n : Nat) : ZMod q), ((b % n : Nat) : ZMod q)⟩ : Quad q D) = α := by
        apply Quad.ext <;> exact hMod _
      rw [h1, hbase, heq] at hp
      have hOne : (1 : Quad q D) * (1 : Quad q D) = 1 := by grind
      rw [hOne] at hp
      let res := quadPowLoop n D fuel (a % n, b % n) ((n + 1) / r) (1 % n, 0)
      have hre1 : res.1 % q = 1 := by
        have hv := congrArg (fun z : Quad q D => z.re.val) hp
        change res.1 % q = 1 % q at hv
        have h1q : 1 % q = 1 := Nat.mod_eq_of_lt (by have := hq.1; omega)
        rw [h1q] at hv; exact hv
      have him0 : res.2 % q = 0 := by
        have hv := congrArg (fun z : Quad q D => z.im.val) hp
        change res.2 % q = 0 % q at hv
        rw [Nat.zero_mod] at hv; exact hv
      rcases hWitness r hr with hcop1 | hcop2
      · have hq_dvd_re : q ∣ (res.1 + n - 1) % n := by
          have hmod_r : ((res.1 + n - 1) % n) % q = (res.1 + n - 1) % q :=
            Nat.mod_mod_of_dvd _ hqn
          have hq0 : ((res.1 + n - 1) % n) % q = 0 := by
            rw [hmod_r]
            rcases hqn with ⟨k, hk⟩
            have hr1_ge : 1 ≤ res.1 := by
              by_cases h0 : res.1 = 0
              · rw [h0, Nat.zero_mod] at hre1; omega
              · omega
            have hwn : res.1 + n - 1 = (res.1 - 1) + n := by omega
            rw [hwn, hk, Nat.add_mul_mod_self_left]
            have hr_eq : res.1 = q * (res.1 / q) + 1 := by
              have := Nat.div_add_mod res.1 q; rw [hre1] at this; omega
            have hr1_eq : res.1 - 1 = q * (res.1 / q) := by omega
            rw [hr1_eq, Nat.mul_mod_right]
          exact Nat.dvd_of_mod_eq_zero hq0
        have hgcd_dvd : q ∣ Nat.gcd ((res.1 + n - 1) % n) n := Nat.dvd_gcd hq_dvd_re hqn
        change Nat.gcd ((res.1 + n - 1) % n) n = 1 at hcop1
        rw [hcop1] at hgcd_dvd
        have := Nat.le_of_dvd (by omega) hgcd_dvd; have := hq.1; omega
      · have hq_dvd_im : q ∣ res.2 := Nat.dvd_of_mod_eq_zero him0
        have hgcd_dvd : q ∣ Nat.gcd res.2 n := Nat.dvd_gcd hq_dvd_im hqn
        change Nat.gcd res.2 n = 1 at hcop2
        rw [hcop2] at hgcd_dvd
        have := Nat.le_of_dvd (by omega) hgcd_dvd; have := hq.1; omega
    exact prime_dvd_of_pow_ne_one hInv hrPr hrN hPowN hPowM hne
  have hFdvdM : listProd L ∣ M := listProd_dvd_of_primes L hLPr hLDist M hRdvd
  have hFle : listProd L ≤ M := Nat.le_of_dvd hMpos hFdvdM
  have hFm1 : listProd L - 1 ≤ q := by omega
  have hsq_le : (listProd L - 1) * (listProd L - 1) ≤ q * q := Nat.mul_le_mul hFm1 hFm1
  omega

/-- Small trial-division checker for base primes `< 14400`. -/
def noDivisorFrom (n d : Nat) : Nat → Bool
  | 0 => false
  | f + 1 =>
    if d * d > n then true
    else if n % d == 0 then false
    else noDivisorFrom n (d + 1) f

theorem noDivisorFrom_sound (n : Nat) :
    ∀ f d : Nat, noDivisorFrom n d f = true → ∀ q : Nat, d ≤ q → q * q ≤ n → n % q ≠ 0 := by
  intro f
  induction f with
  | zero => intro d h; cases h
  | succ f ih =>
    intro d h q hdq hqsq
    simp only [noDivisorFrom] at h
    by_cases hgt : d * d > n
    · have : d * d ≤ q * q := Nat.mul_le_mul hdq hdq
      omega
    · simp only [hgt, ↓reduceIte] at h
      by_cases hd0 : n % d = 0
      · have hbeq : (n % d == 0) = true := beq_iff_eq.mpr hd0
        simp [hbeq] at h
      · have hbeq : (n % d == 0) = false := beq_false_of_ne hd0
        simp only [hbeq, Bool.false_eq_true, ↓reduceIte] at h
        by_cases hqd : q = d
        · subst hqd; exact hd0
        · exact ih (d + 1) h q (by omega) hqsq

theorem isPrime_of_small {n fuel : Nat} (hn2 : 2 ≤ n) (hchk : noDivisorFrom n 2 fuel = true) :
    IsPrime n := by
  apply Classical.byContradiction
  intro hnp
  rcases exists_prime_dvd_le_sqrt hn2 hnp with ⟨q, hq, hqn, hqsq⟩
  exact noDivisorFrom_sound n fuel 2 hchk q hq.1 hqsq (Nat.mod_eq_zero_of_dvd hqn)

/-! ### `NoTwoTorsion` Certificates (Euler Non-Cube for `a = 0`, Rabin Irreducibility for `P-256`) -/

/-- **Euler cubic non-residue certificate (`a = 0`, `p ≡ 1 (mod 3)`):**
    If `(-b)^((p-1)/3) ≢ 1 (mod p)` in a prime field `ZMod p`, then `x³ + b = 0` has no root. -/
theorem noTwoTorsion_a0_of_noncube {p b fuel : Nat} (hp : IsPrime p)
    (h3 : 3 ∣ (p - 1)) (hfuel : (p - 1) / 3 < 2 ^ fuel)
    (hb : b % p ≠ 0)
    (hnoncube : powModLoop p fuel ((p - b % p) % p) ((p - 1) / 3) 1 ≠ 1) :
    letI : Lean.Grind.Field (ZMod p) := ZMod.mkFieldOfPrime p hp
    NoTwoTorsion (0 : ZMod p) (b : ZMod p) := by
  letI : Lean.Grind.Field (ZMod p) := ZMod.mkFieldOfPrime p hp
  intro x hx
  have hx3 : x ^ 3 = -(b : ZMod p) := by grind
  have hx_ne : x ≠ 0 := by
    intro h0
    rw [h0] at hx3
    have hb0 : (b : ZMod p) = 0 := by grind
    have hv := congrArg ZMod.val hb0
    change b % p = 0 % p at hv
    rw [Nat.zero_mod] at hv; exact hb hv
  have hNegB : ((((p - b % p) % p : Nat) : ZMod p)) = -(b : ZMod p) := by
    apply ZMod.ext
    change ((p - b % p) % p) % p = (p - (b % p) % p) % p
    rw [Nat.mod_mod, Nat.mod_mod]
  have hPow1 : (-(b : ZMod p)) ^ ((p - 1) / 3) = 1 := by
    rw [← hx3, ← ring_pow_mul, Nat.mul_div_cancel' h3]
    exact zmod_fermat_little p hp x hx_ne
  have hLoop := powModLoop_mod_dvd hp.1 (Nat.dvd_refl p) fuel ((p - b % p) % p) ((p - 1) / 3) 1 hfuel
  rw [hNegB, hPow1] at hLoop
  have hval : powModLoop p fuel ((p - b % p) % p) ((p - 1) / 3) 1 % p = 1 := by
    have hv := congrArg ZMod.val hLoop
    change powModLoop p fuel ((p - b % p) % p) ((p - 1) / 3) 1 % p = ((1 % p) * (1 % p)) % p at hv
    have h1p : 1 % p = 1 := Nat.mod_eq_of_lt (by have := hp.1; omega)
    rw [h1p] at hv; simpa [h1p] using hv
  have hlt : powModLoop p fuel ((p - b % p) % p) ((p - 1) / 3) 1 < p := by
    have hloop_lt : ∀ f base e acc, powModLoop p f base e acc < p := by
      intro f; induction f with
      | zero => intro _ _ _; exact Nat.mod_lt _ (by have := hp.1; omega)
      | succ f ih =>
        intro base e acc; simp only [powModLoop]
        split
        · exact Nat.mod_lt _ (by have := hp.1; omega)
        · exact ih _ _ _
    exact hloop_lt _ _ _ _
  rw [Nat.mod_eq_of_lt hlt] at hval
  exact hnoncube hval

/-- Multiplication in `(ZMod p)[x] / (x³ + a·x + b)` represented as `(c0, c1, c2)`. -/
def cubicMul (p a b : Nat) (u v : Nat × Nat × Nat) : Nat × Nat × Nat :=
  let c0 := (u.1 * v.1) % p
  let c1 := (u.1 * v.2.1 + u.2.1 * v.1) % p
  let c2 := (u.1 * v.2.2 + u.2.1 * v.2.1 + u.2.2 * v.1) % p
  let c3 := (u.2.1 * v.2.2 + u.2.2 * v.2.1) % p
  let c4 := (u.2.2 * v.2.2) % p
  let negA := (p - a % p) % p
  let negB := (p - b % p) % p
  let r0 := (c0 + negB * c3) % p
  let r1 := (c1 + negA * c3 + negB * c4) % p
  let r2 := (c2 + negA * c4) % p
  (r0, r1, r2)

def cubicPowLoop (p a b : Nat) :
    Nat → Nat × Nat × Nat → Nat → Nat × Nat × Nat → Nat × Nat × Nat
  | 0, _, _, acc => acc
  | f + 1, base, e, acc =>
    if e == 0 then acc
    else
      let acc' := if e % 2 == 1 then cubicMul p a b acc base else acc
      cubicPowLoop p a b f (cubicMul p a b base base) (e / 2) acc'

def cubicEval {p : Nat} (hp2 : 2 ≤ p) (u : Nat × Nat × Nat) (r : ZMod p) : ZMod p :=
  letI : Lean.Grind.CommRing (ZMod p) := ZMod.mkCommRing p hp2
  (u.1 : ZMod p) + (u.2.1 : ZMod p) * r + (u.2.2 : ZMod p) * r ^ 2

theorem cubicEval_mul {p a b : Nat} (hp2 : 2 ≤ p) :
    letI : Lean.Grind.CommRing (ZMod p) := ZMod.mkCommRing p hp2
    ∀ (r : ZMod p), r ^ 3 + (a : ZMod p) * r + (b : ZMod p) = 0 →
      ∀ (u v : Nat × Nat × Nat),
        cubicEval hp2 (cubicMul p a b u v) r = cubicEval hp2 u r * cubicEval hp2 v r := by
  letI : Lean.Grind.CommRing (ZMod p) := ZMod.mkCommRing p hp2
  have hMod : ∀ x : Nat, ((x % p : Nat) : ZMod p) = (x : ZMod p) := by
    intro x; apply ZMod.ext; change (x % p) % p = x % p; exact Nat.mod_mod x p
  have hAddCast : ∀ x y : Nat, ((x + y : Nat) : ZMod p) = (x : ZMod p) + (y : ZMod p) := by
    intro x y; apply ZMod.ext; change (x + y) % p = (x % p + y % p) % p; exact Nat.add_mod x y p
  have hNegCast : ∀ x : Nat, (((p - x % p) % p : Nat) : ZMod p) = -(x : ZMod p) := by
    intro x; apply ZMod.ext
    change ((p - x % p) % p) % p = (p - (x % p) % p) % p
    rw [Nat.mod_mod, Nat.mod_mod]
  intro r hr u v
  unfold cubicEval cubicMul
  dsimp only
  simp only [hMod, hAddCast, natCast_mul_ring]
  have hr3 : r ^ 3 = -((a : ZMod p) * r + (b : ZMod p)) := by grind
  have hr4 : r ^ 4 = -((a : ZMod p) * r ^ 2 + (b : ZMod p) * r) := by
    have : r ^ 4 = r ^ 3 * r := rfl
    rw [this, hr3]; grind
  have hPow3 : r * r ^ 2 = r ^ 3 := by grind
  have hPow4 : r ^ 2 * r ^ 2 = r ^ 4 := by grind
  have hNegA : ((((p - a % p) % p : Nat) : ZMod p)) = -(a : ZMod p) := hNegCast a
  have hNegB : ((((p - b % p) % p : Nat) : ZMod p)) = -(b : ZMod p) := hNegCast b
  grind

theorem cubicEval_powLoop {p a b : Nat} (hp2 : 2 ≤ p) :
    letI : Lean.Grind.CommRing (ZMod p) := ZMod.mkCommRing p hp2
    ∀ (r : ZMod p), r ^ 3 + (a : ZMod p) * r + (b : ZMod p) = 0 →
      ∀ (f : Nat) (base : Nat × Nat × Nat) (e : Nat) (acc : Nat × Nat × Nat), e < 2 ^ f →
        cubicEval hp2 (cubicPowLoop p a b f base e acc) r =
        cubicEval hp2 acc r * (cubicEval hp2 base r) ^ e := by
  letI : Lean.Grind.CommRing (ZMod p) := ZMod.mkCommRing p hp2
  intro r hr f
  induction f with
  | zero =>
    intro base e acc he
    have he0 : e = 0 := by omega
    subst he0; simp only [cubicPowLoop]; grind
  | succ f ih =>
    intro base e acc he
    simp only [cubicPowLoop]
    by_cases he0 : e = 0
    · subst he0; simp; grind
    · have hbeq : (e == 0) = false := beq_false_of_ne he0
      simp only [hbeq, Bool.false_eq_true, ↓reduceIte]
      have hhalf : e / 2 < 2 ^ f := by
        have : 2 ^ (f + 1) = 2 * 2 ^ f := by rw [Nat.pow_succ, Nat.mul_comm]
        omega
      by_cases hodd : e % 2 = 1
      · have hodd_b : (e % 2 == 1) = true := beq_iff_eq.mpr hodd
        simp only [hodd_b, ↓reduceIte]
        rw [ih _ _ _ hhalf, cubicEval_mul hp2 r hr, cubicEval_mul hp2 r hr]
        have he_eq : e = 2 * (e / 2) + 1 := by omega
        have hsq : (cubicEval hp2 base r * cubicEval hp2 base r) ^ (e / 2) =
            (cubicEval hp2 base r) ^ (2 * (e / 2)) := by
          have : cubicEval hp2 base r * cubicEval hp2 base r = (cubicEval hp2 base r) ^ 2 := by grind
          rw [this, ← ring_pow_mul]
        rw [hsq]
        have hpow_e : (cubicEval hp2 base r) ^ e =
            (cubicEval hp2 base r) ^ (2 * (e / 2)) * cubicEval hp2 base r := by
          calc (cubicEval hp2 base r) ^ e
              = (cubicEval hp2 base r) ^ (2 * (e / 2) + 1) :=
                  congrArg ((cubicEval hp2 base r) ^ ·) he_eq
            _ = (cubicEval hp2 base r) ^ (2 * (e / 2)) * (cubicEval hp2 base r) ^ 1 :=
                  ring_pow_add _ _ _
            _ = (cubicEval hp2 base r) ^ (2 * (e / 2)) * cubicEval hp2 base r := by grind
        rw [hpow_e]; grind
      · have hodd_b : (e % 2 == 1) = false := beq_false_of_ne hodd
        simp only [hodd_b, Bool.false_eq_true, ↓reduceIte]
        rw [ih _ _ _ hhalf, cubicEval_mul hp2 r hr]
        have he_eq : e = 2 * (e / 2) := by omega
        have hsq : (cubicEval hp2 base r * cubicEval hp2 base r) ^ (e / 2) =
            (cubicEval hp2 base r) ^ (2 * (e / 2)) := by
          have : cubicEval hp2 base r * cubicEval hp2 base r = (cubicEval hp2 base r) ^ 2 := by grind
          rw [this, ← ring_pow_mul]
        rw [hsq, ← he_eq]

/-- **Rabin Cubic Irreducibility Certificate:**
    If `(x^p - x) * h(x) ≡ 1 (mod x³ + a·x + b)` in `F_p[x]`, then `x³ + a·x + b` has NO root
    in `ZMod p` (proves `NoTwoTorsion` unconditionally for arbitrary 256-bit curves such as `P-256`). -/
theorem noTwoTorsion_of_rabin_witness {p a b fuel : Nat} (hp : IsPrime p)
    (hfuel : p < 2 ^ fuel) (h : Nat × Nat × Nat)
    (hInv :
      let g := cubicPowLoop p a b fuel (0, 1, 0) p (1, 0, 0)
      let gx := (g.1, (g.2.1 + p - 1) % p, g.2.2)
      cubicMul p a b gx h = (1, 0, 0)) :
    letI : Lean.Grind.Field (ZMod p) := ZMod.mkFieldOfPrime p hp
    NoTwoTorsion (a : ZMod p) (b : ZMod p) := by
  letI : Lean.Grind.Field (ZMod p) := ZMod.mkFieldOfPrime p hp
  intro r hr
  let g := cubicPowLoop p a b fuel (0, 1, 0) p (1, 0, 0)
  let gx := (g.1, (g.2.1 + p - 1) % p, g.2.2)
  have hgEval : cubicEval hp.1 g r = r ^ p := by
    have h1 := cubicEval_powLoop hp.1 r hr fuel (0, 1, 0) p (1, 0, 0) hfuel
    have hAcc : cubicEval hp.1 (1, 0, 0) r = 1 := by unfold cubicEval; grind
    have hBase : cubicEval hp.1 (0, 1, 0) r = r := by unfold cubicEval; grind
    rw [hAcc, hBase] at h1
    grind
  have hgxEval : cubicEval hp.1 gx r = 0 := by
    have hsub : (((g.2.1 + p - 1) % p : Nat) : ZMod p) = (g.2.1 : ZMod p) - 1 := by
      have hp1 : 1 ≤ g.2.1 + p := by have := hp.1; omega
      have hnat : (g.2.1 + p - 1) + 1 = g.2.1 + p := Nat.sub_add_cancel hp1
      have hAddCast : ∀ x y : Nat, ((x + y : Nat) : ZMod p) = (x : ZMod p) + (y : ZMod p) := by
        intro x y; apply ZMod.ext; change (x + y) % p = (x % p + y % p) % p; exact Nat.add_mod x y p
      have hMod : ∀ x : Nat, ((x % p : Nat) : ZMod p) = (x : ZMod p) := by
        intro x; apply ZMod.ext; change (x % p) % p = x % p; exact Nat.mod_mod x p
      have hp0 : (p : ZMod p) = 0 := by
        apply ZMod.ext; change p % p = 0 % p; simp [Nat.mod_self, Nat.zero_mod]
      have hEq := congrArg (fun x : Nat => (x : ZMod p)) hnat
      rw [hAddCast, hAddCast, hp0] at hEq
      rw [hMod]; grind
    have hEvalGx : cubicEval hp.1 gx r = cubicEval hp.1 g r - r := by
      unfold cubicEval gx; dsimp only; rw [hsub]; grind
    rw [hEvalGx, hgEval, zmod_pow_prime_eq_self p hp r]
    grind
  have hProd := cubicEval_mul hp.1 r hr gx h
  rw [hInv, hgxEval] at hProd
  have hOne : cubicEval hp.1 (1, 0, 0) r = 1 := by unfold cubicEval; grind
  rw [hOne] at hProd
  exact (@Lean.Grind.Field.zero_ne_one (ZMod p) _) (by grind)

/-! ### Unconditional Real-Curve Primality Proofs & Field Instances (`secp256k1` & `NIST P-256`) -/

/-- Exact `secp256k1` base-field prime `p = 2^256 - 2^32 - 977` (`SEC 2 v2.0 §2.4.1`). -/
def secp256k1_p : Nat := 2 ^ 256 - 2 ^ 32 - 977

/-- Exact `NIST P-256` base-field prime `p = 2^256 - 2^224 + 2^192 + 2^96 - 1` (`FIPS 186-5`). -/
def p256_p : Nat := 2 ^ 256 - 2 ^ 224 + 2 ^ 192 + 2 ^ 96 - 1

/-- Exact `NIST P-256` curve parameter `b` (`SEC 2 v2.0 §2.4.2`, matching `libs/crypto_curve/p256.mbt`). -/
def p256_b_nat : Nat :=
  0x5AC635D8AA3A93E7B3EBBD55769886BC651D06B0CC53B0F63BCE3C3E27D2604B

set_option maxRecDepth 8192 in
/-- Kernel-verified unconditional primality proof for `secp256k1_p = 2^256 - 2^32 - 977`
    (14-node Pocklington/Morrison certificate tree, ZERO `sorry`, ZERO custom axioms). -/
theorem secp256k1_p_prime : IsPrime secp256k1_p := by
  have hp73 : IsPrime 73 := isPrime_of_small (fuel := 16) (by decide) (by rfl)
  have hp107 : IsPrime 107 := isPrime_of_small (fuel := 16) (by decide) (by rfl)
  have hp173 : IsPrime 173 := isPrime_of_small (fuel := 16) (by decide) (by rfl)
  have hp11863 : IsPrime 11863 := isPrime_of_small (fuel := 120) (by decide) (by rfl)
  have hp166081 : IsPrime 166081 :=
    isPrime_of_morrison (D := 21) (a := 83043) (b := 83041) (fuel := 20) (L := [11863])
      (by decide) (by decide) (by decide)
      (by intro r hr; rcases List.mem_singleton.mp hr; exact hp11863)
      (by simp [listPairwiseDistinct])
      ⟨14, by decide⟩ (by decide) (by decide) (by decide) (by rfl)
      (by intro r hr; rcases List.mem_singleton.mp hr; decide)
  have hp996487 : IsPrime 996487 :=
    isPrime_of_pocklington (a := 2) (fuel := 24) (L := [166081])
      (by decide) (by decide)
      (by intro r hr; rcases List.mem_singleton.mp hr; exact hp166081)
      (by simp [listPairwiseDistinct])
      ⟨6, by decide⟩ (by decide) (by rfl)
      (by intro r hr; rcases List.mem_singleton.mp hr; decide)
  have hp2262081223 : IsPrime 2262081223 :=
    isPrime_of_pocklington (a := 2) (fuel := 36) (L := [173, 107, 73])
      (by decide) (by decide)
      (by
        intro r hr
        rcases List.mem_cons.mp hr with rfl | hr
        · exact hp173
        · rcases List.mem_cons.mp hr with rfl | hr
          · exact hp107
          · rcases List.mem_singleton.mp hr; exact hp73)
      (by simp [listPairwiseDistinct])
      ⟨1674, by decide⟩ (by decide) (by rfl)
      (by
        intro r hr
        rcases List.mem_cons.mp hr with rfl | hr
        · decide
        · rcases List.mem_cons.mp hr with rfl | hr
          · decide
          · rcases List.mem_singleton.mp hr; decide)
  have hp221289868091 : IsPrime 221289868091 :=
    isPrime_of_pocklington (a := 2) (fuel := 40) (L := [996487])
      (by decide) (by decide)
      (by intro r hr; rcases List.mem_singleton.mp hr; exact hp996487)
      (by simp [listPairwiseDistinct])
      ⟨222070, by decide⟩ (by decide) (by rfl)
      (by intro r hr; rcases List.mem_singleton.mp hr; decide)
  have hp5008247827721 : IsPrime 5008247827721 :=
    isPrime_of_morrison (D := 12) (a := 2) (b := 2504123913861) (fuel := 48) (L := [2262081223])
      (by decide) (by decide) (by decide)
      (by intro r hr; rcases List.mem_singleton.mp hr; exact hp2262081223)
      (by simp [listPairwiseDistinct])
      ⟨2214, by decide⟩ (by decide) (by decide) (by decide) (by rfl)
      (by intro r hr; rcases List.mem_singleton.mp hr; decide)
  have hp17260609711099 : IsPrime 17260609711099 :=
    isPrime_of_pocklington (a := 2) (fuel := 48) (L := [221289868091])
      (by decide) (by decide)
      (by intro r hr; rcases List.mem_singleton.mp hr; exact hp221289868091)
      (by simp [listPairwiseDistinct])
      ⟨78, by decide⟩ (by decide) (by rfl)
      (by intro r hr; rcases List.mem_singleton.mp hr; decide)
  have hp6628074129062017 : IsPrime 6628074129062017 :=
    isPrime_of_pocklington (a := 2) (fuel := 56) (L := [17260609711099])
      (by decide) (by decide)
      (by intro r hr; rcases List.mem_singleton.mp hr; exact hp17260609711099)
      (by simp [listPairwiseDistinct])
      ⟨384, by decide⟩ (by decide) (by rfl)
      (by intro r hr; rcases List.mem_singleton.mp hr; decide)
  have hp11232852661711426615171 : IsPrime 11232852661711426615171 :=
    isPrime_of_pocklington (a := 2) (fuel := 76) (L := [5008247827721])
      (by decide) (by decide)
      (by intro r hr; rcases List.mem_singleton.mp hr; exact hp5008247827721)
      (by simp [listPairwiseDistinct])
      ⟨2242870770, by decide⟩ (by decide) (by rfl)
      (by intro r hr; rcases List.mem_singleton.mp hr; decide)
  have hpQ0 : IsPrime 21759506893163426790183529804034058295931507131047955271 :=
    isPrime_of_morrison (D := 21)
      (a := 10879753446581713395091764902017029147965753565523977638)
      (b := 10879753446581713395091764902017029147965753565523977636)
      (fuel := 188) (L := [11232852661711426615171, 6628074129062017])
      (by decide) (by decide) (by decide)
      (by
        intro r hr
        rcases List.mem_cons.mp hr with rfl | hr
        · exact hp11232852661711426615171
        · rcases List.mem_singleton.mp hr; exact hp6628074129062017)
      (by simp [listPairwiseDistinct])
      ⟨292261514133180696, by decide⟩ (by decide) (by decide) (by decide) (by rfl)
      (by
        intro r hr
        rcases List.mem_cons.mp hr with rfl | hr
        · decide
        · rcases List.mem_singleton.mp hr; decide)
  exact isPrime_of_morrison (D := 5)
    (a := 57896044618658097711785492504343953926634992332820282019728792003954417335833)
    (b := 57896044618658097711785492504343953926634992332820282019728792003954417335832)
    (fuel := 256) (L := [21759506893163426790183529804034058295931507131047955271])
    (by decide) (by decide) (by decide)
    (by intro r hr; rcases List.mem_singleton.mp hr; exact hpQ0)
    (by simp [listPairwiseDistinct])
    ⟨5321448220579698235984, by decide⟩ (by decide) (by decide) (by decide) (by rfl)
    (by intro r hr; rcases List.mem_singleton.mp hr; decide)

set_option maxRecDepth 8192 in
/-- Kernel-verified unconditional primality proof for `p256_p = 2^256 - 2^224 + 2^192 + 2^96 - 1`
    (13-node Pocklington/Morrison certificate tree, ZERO `sorry`, ZERO custom axioms). -/
theorem p256_p_prime : IsPrime p256_p := by
  have hp197 : IsPrime 197 := isPrime_of_small (fuel := 20) (by decide) (by rfl)
  have hp2531 : IsPrime 2531 := isPrime_of_small (fuel := 60) (by decide) (by rfl)
  have hp3677 : IsPrime 3677 := isPrime_of_small (fuel := 70) (by decide) (by rfl)
  have hp992153 : IsPrime 992153 :=
    isPrime_of_pocklington (a := 2) (fuel := 24) (L := [2531])
      (by decide) (by decide)
      (by intro r hr; rcases List.mem_singleton.mp hr; exact hp2531)
      (by simp [listPairwiseDistinct])
      ⟨392, by decide⟩ (by decide) (by rfl)
      (by intro r hr; rcases List.mem_singleton.mp hr; decide)
  have hp500045113 : IsPrime 500045113 :=
    isPrime_of_pocklington (a := 2) (fuel := 32) (L := [992153])
      (by decide) (by decide)
      (by intro r hr; rcases List.mem_singleton.mp hr; exact hp992153)
      (by simp [listPairwiseDistinct])
      ⟨504, by decide⟩ (by decide) (by rfl)
      (by intro r hr; rcases List.mem_singleton.mp hr; decide)
  have hp66417393611 : IsPrime 66417393611 :=
    isPrime_of_pocklington (a := 2) (fuel := 40) (L := [3677, 197])
      (by decide) (by decide)
      (by
        intro r hr
        rcases List.mem_cons.mp hr with rfl | hr
        · exact hp3677
        · rcases List.mem_singleton.mp hr; exact hp197)
      (by simp [listPairwiseDistinct])
      ⟨91690, by decide⟩ (by decide) (by rfl)
      (by
        intro r hr
        rcases List.mem_cons.mp hr with rfl | hr
        · decide
        · rcases List.mem_singleton.mp hr; decide)
  have hp2133192452059 : IsPrime 2133192452059 :=
    isPrime_of_pocklington (a := 2) (fuel := 44) (L := [500045113])
      (by decide) (by decide)
      (by intro r hr; rcases List.mem_singleton.mp hr; exact hp500045113)
      (by simp [listPairwiseDistinct])
      ⟨4266, by decide⟩ (by decide) (by rfl)
      (by intro r hr; rcases List.mem_singleton.mp hr; decide)
  have hp11290956913871 : IsPrime 11290956913871 :=
    isPrime_of_pocklington (a := 2) (fuel := 48) (L := [66417393611])
      (by decide) (by decide)
      (by intro r hr; rcases List.mem_singleton.mp hr; exact hp66417393611)
      (by simp [listPairwiseDistinct])
      ⟨170, by decide⟩ (by decide) (by rfl)
      (by intro r hr; rcases List.mem_singleton.mp hr; decide)
  have hp319978867808851 : IsPrime 319978867808851 :=
    isPrime_of_pocklington (a := 2) (fuel := 52) (L := [2133192452059])
      (by decide) (by decide)
      (by intro r hr; rcases List.mem_singleton.mp hr; exact hp2133192452059)
      (by simp [listPairwiseDistinct])
      ⟨150, by decide⟩ (by decide) (by rfl)
      (by intro r hr; rcases List.mem_singleton.mp hr; decide)
  have hp46076956964474543 : IsPrime 46076956964474543 :=
    isPrime_of_morrison (D := 5)
      (a := 23038478482237273) (b := 23038478482237272)
      (fuel := 60) (L := [319978867808851])
      (by decide) (by decide) (by decide)
      (by intro r hr; rcases List.mem_singleton.mp hr; exact hp319978867808851)
      (by simp [listPairwiseDistinct])
      ⟨144, by decide⟩ (by decide) (by decide) (by decide) (by rfl)
      (by intro r hr; rcases List.mem_singleton.mp hr; decide)
  have hpQ1 : IsPrime 774023187263532362759620327192479577272145303 :=
    isPrime_of_pocklington (a := 2) (fuel := 156) (L := [46076956964474543, 11290956913871])
      (by decide) (by decide)
      (by
        intro r hr
        rcases List.mem_cons.mp hr with rfl | hr
        · exact hp46076956964474543
        · rcases List.mem_singleton.mp hr; exact hp11290956913871)
      (by simp [listPairwiseDistinct])
      ⟨1487782449629334, by decide⟩ (by decide) (by rfl)
      (by
        intro r hr
        rcases List.mem_cons.mp hr with rfl | hr
        · decide
        · rcases List.mem_singleton.mp hr; decide)
  have hpQ0 : IsPrime 835945042244614951780389953367877943453916927241 :=
    isPrime_of_pocklington (a := 2) (fuel := 164)
      (L := [774023187263532362759620327192479577272145303])
      (by decide) (by decide)
      (by intro r hr; rcases List.mem_singleton.mp hr; exact hpQ1)
      (by simp [listPairwiseDistinct])
      ⟨1080, by decide⟩ (by decide) (by rfl)
      (by intro r hr; rcases List.mem_singleton.mp hr; decide)
  exact isPrime_of_pocklington (a := 2) (fuel := 256)
    (L := [835945042244614951780389953367877943453916927241])
    (by decide) (by decide)
    (by intro r hr; rcases List.mem_singleton.mp hr; exact hpQ0)
    (by simp [listPairwiseDistinct])
    ⟨138516389665330497628477975950, by decide⟩ (by decide) (by rfl)
    (by intro r hr; rcases List.mem_singleton.mp hr; decide)

/-- Unconditional real base field `F_{p_secp256k1}` (`p = 2^256 - 2^32 - 977`). -/
instance instFieldSecp256k1 : Lean.Grind.Field (ZMod secp256k1_p) :=
  ZMod.mkFieldOfPrime secp256k1_p secp256k1_p_prime

instance instAddCommGroupSecp256k1 : Lean.Grind.AddCommGroup (ZMod secp256k1_p) :=
  ZMod.mkAddCommGroup secp256k1_p secp256k1_p_prime.1

/-- Unconditional real base field `F_{p_P256}` (`p = 2^256 - 2^224 + 2^192 + 2^96 - 1`). -/
instance instFieldP256 : Lean.Grind.Field (ZMod p256_p) :=
  ZMod.mkFieldOfPrime p256_p p256_p_prime

instance instAddCommGroupP256 : Lean.Grind.AddCommGroup (ZMod p256_p) :=
  ZMod.mkAddCommGroup p256_p p256_p_prime.1

/-- `P-256` curve parameter `b ∈ F_{p_P256}`. -/
def p256_b : ZMod p256_p := (p256_b_nat : ZMod p256_p)

set_option maxRecDepth 8192 in
/-- **Unconditional `NoTwoTorsion` on real `secp256k1` (`y² = x³ + 7` over `F_{2^256 - 2^32 - 977}`):**
    Verified by Euler's criterion `(-7)^((p-1)/3) ≢ 1 (mod p)`. -/
theorem secp256k1_no_two_torsion :
    NoTwoTorsion (0 : ZMod secp256k1_p) (7 : ZMod secp256k1_p) :=
  noTwoTorsion_a0_of_noncube (p := secp256k1_p) (b := 7) (fuel := 256)
    secp256k1_p_prime
    ⟨(secp256k1_p - 1) / 3, by decide⟩
    (by decide)
    (by decide)
    (by decide)

set_option maxRecDepth 8192 in
/-- **Unconditional `NoTwoTorsion` on real `NIST P-256` (`y² = x³ - 3x + b` over `F_{p_256}`):**
    Verified by Rabin cubic irreducibility `(x^p - x) · h(x) ≡ 1 (mod x³ - 3x + b)`. -/
theorem p256_no_two_torsion :
    NoTwoTorsion (-3 : ZMod p256_p) p256_b := by
  have h := noTwoTorsion_of_rabin_witness (p := p256_p) (a := p256_p - 3) (b := p256_b_nat)
    (fuel := 256) p256_p_prime (by decide)
    (0xa969487079f1744798bf0de6fded091b66e9d328eb0645fe5d979d1339b7f47f,
     0xa4a08891884100c13323460107a8d28eede4387fa3e6e9bfebec9f6d72d0b5cc,
     0x4cde11cf86cb876cd59cf0115813c55af0ecd3cda667d98bb9a347a56aa74a6d)
    (by rfl)
  have ha : ((p256_p - 3 : Nat) : ZMod p256_p) = (-3 : ZMod p256_p) := by
    apply ZMod.ext; decide
  rw [ha] at h
  exact h

/-- Pinned production `secp256k1` generator `G` (`SEC 2 v2.0 §2.4.1`, `libs/crypto_curve/secp256k1.mbt`). -/
def G_secp256k1 : ProjPt (ZMod secp256k1_p) :=
  ⟨(0x79BE667EF9DCBBAC55A06295CE870B07029BFCDB2DCE28D959F2815B16F81798 : ZMod secp256k1_p),
   (0x483ADA7726A3C4655DA4FBFC0E1108A8FD17B448A68554199C47D08FFB10D4B8 : ZMod secp256k1_p),
   1⟩

/-- Pinned production `NIST P-256` generator `G` (`FIPS 186-5`, `libs/crypto_curve/p256.mbt`). -/
def G_p256 : ProjPt (ZMod p256_p) :=
  ⟨(0x6B17D1F2E12C4247F8BCE6E563A440F277037D812DEB33A0F4A13945D898C296 : ZMod p256_p),
   (0x4FE342E2FE1A7F9B8EE7EB4A7C0F9E162BCE33576B315ECECBB6406837BF51F5 : ZMod p256_p),
   1⟩

theorem secp256k1_two_ne_zero : (2 : ZMod secp256k1_p) ≠ 0 := by
  intro h; have hv := congrArg ZMod.val h; revert hv; decide

theorem p256_two_ne_zero : (2 : ZMod p256_p) ≠ 0 := by
  intro h; have hv := congrArg ZMod.val h; revert hv; decide

/-- **Unconditional Real-Curve RCB Completeness on `secp256k1` (`p = 2^256 - 2^32 - 977`, `a = 0, b = 7`):**
    Full `rcb_a0_complete_add` instantiated over the real 256-bit prime field `ZMod secp256k1_p`
    with zero unproved `Fact`/`IsPrime`/`NoTwoTorsion` assumptions. -/
theorem secp256k1_rcb_complete_add :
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
  rcb_a0_complete_add secp256k1_two_ne_zero (7 : ZMod secp256k1_p) secp256k1_no_two_torsion

/-- **Unconditional Real-Curve RCB Doubling on `secp256k1` (`Alg 9`).** -/
theorem secp256k1_rcb_double :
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
  rcb_a0_double secp256k1_two_ne_zero (7 : ZMod secp256k1_p) secp256k1_no_two_torsion

/-- **Concrete Real-Curve Generator Witness on `secp256k1`:**
    Proves `G_secp256k1 ∈ onCurveProj`, `(0, 0, 0) ∉ onCurveProj`, `2G` has `Z ≠ 0`,
    `Alg7(G, G) = Alg9(G)`, `G + (-G) ~ 𝒪`, `G + 𝒪 ~ G`, and `Alg8(G, G) = Alg7(G, G)`. -/
theorem secp256k1_generator_witness :
    onCurveProj (0 : ZMod secp256k1_p) 7 G_secp256k1 ∧
    ¬ onCurveProj (0 : ZMod secp256k1_p) 7 ⟨0, 0, 0⟩ ∧
    (rcbAlg7Add (7 : ZMod secp256k1_p) G_secp256k1 G_secp256k1).Z ≠ 0 ∧
    rcbAlg7Add (7 : ZMod secp256k1_p) G_secp256k1 G_secp256k1 = rcbAlg9Double 7 G_secp256k1 ∧
    projEquiv (infPt : ProjPt (ZMod secp256k1_p)) (rcbAlg7Add 7 G_secp256k1 (negPt G_secp256k1)) ∧
    projEquiv G_secp256k1 (rcbAlg7Add 7 G_secp256k1 infPt) ∧
    rcbAlg8MixedAdd (7 : ZMod secp256k1_p) G_secp256k1 G_secp256k1.X G_secp256k1.Y =
      rcbAlg7Add 7 G_secp256k1 G_secp256k1 := by
  have hZ1 : G_secp256k1.Z ≠ 0 := by
    intro h; have hv := congrArg ZMod.val h; revert hv; decide
  have hG : onCurveProj (0 : ZMod secp256k1_p) 7 G_secp256k1 := by
    refine ⟨Or.inr (Or.inr hZ1), ?_⟩
    unfold onCurve G_secp256k1; apply ZMod.ext; decide
  have hBundle := secp256k1_rcb_complete_add
  exact ⟨hG, origin_not_onCurveProj 0 7,
         (hBundle.2.2.2.2.2.2.2.1 G_secp256k1 hG hZ1).1,
         rcbAlg9Double_eq_add 7 G_secp256k1 hG.2,
         hBundle.2.2.2.2.1 G_secp256k1 hG,
         hBundle.2.1 G_secp256k1 hG,
         rcbAlg8MixedAdd_eq_add 7 G_secp256k1 G_secp256k1 rfl⟩

/-- **Unconditional Real-Curve RCB Completeness on `NIST P-256` (`a = -3`, `b = p256_b`):**
    Full `rcb_am3_complete_add` instantiated over the real 256-bit prime field `ZMod p256_p`
    with zero unproved `Fact`/`IsPrime`/`NoTwoTorsion` assumptions. -/
theorem p256_rcb_complete_add :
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
  rcb_am3_complete_add p256_two_ne_zero p256_b p256_no_two_torsion

/-- **Unconditional Real-Curve RCB Doubling on `NIST P-256` (`Alg 6`).** -/
theorem p256_rcb_double :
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
  rcb_am3_double p256_two_ne_zero p256_b p256_no_two_torsion

/-- **Concrete Real-Curve Generator Witness on `NIST P-256`:**
    Proves `G_p256 ∈ onCurveProj`, `(0, 0, 0) ∉ onCurveProj`, `2G` has `Z ≠ 0`,
    `Alg4(G, G) = Alg6(G)`, `G + (-G) ~ 𝒪`, `G + 𝒪 ~ G`, and `Alg5(G, G) = Alg4(G, G)`. -/
theorem p256_generator_witness :
    onCurveProj (-3 : ZMod p256_p) p256_b G_p256 ∧
    ¬ onCurveProj (-3 : ZMod p256_p) p256_b ⟨0, 0, 0⟩ ∧
    (rcbAlg4Add p256_b G_p256 G_p256).Z ≠ 0 ∧
    rcbAlg4Add p256_b G_p256 G_p256 = rcbAlg6Double p256_b G_p256 ∧
    projEquiv (infPt : ProjPt (ZMod p256_p)) (rcbAlg4Add p256_b G_p256 (negPt G_p256)) ∧
    projEquiv G_p256 (rcbAlg4Add p256_b G_p256 infPt) ∧
    rcbAlg5MixedAdd p256_b G_p256 G_p256.X G_p256.Y = rcbAlg4Add p256_b G_p256 G_p256 := by
  have hZ1 : G_p256.Z ≠ 0 := by
    intro h; have hv := congrArg ZMod.val h; revert hv; decide
  have hG : onCurveProj (-3 : ZMod p256_p) p256_b G_p256 := by
    refine ⟨Or.inr (Or.inr hZ1), ?_⟩
    unfold onCurve G_p256 p256_b; apply ZMod.ext; decide
  have hBundle := p256_rcb_complete_add
  exact ⟨hG, origin_not_onCurveProj (-3) p256_b,
         (hBundle.2.2.2.2.2.2.2.1 G_p256 hG hZ1).1,
         rcbAlg6Double_eq_add p256_b G_p256 hG.2,
         hBundle.2.2.2.2.1 G_p256 hG,
         hBundle.2.1 G_p256 hG,
         rcbAlg5MixedAdd_eq_add p256_b G_p256 G_p256 rfl⟩

end EcdsaAlgebra
