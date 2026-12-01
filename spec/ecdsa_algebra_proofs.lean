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
    Complete homogeneous projective elliptic curve addition and doubling for
    Renes–Costello–Batina Algorithms 7, 8, 9 (`a = 0`, `secp256k1` / `toy_f79_b7`)
    and Algorithms 4, 5, 6 (`a = -3`, `P-256`): curve closure, identity laws,
    inverse law (via unified 4-torsion → 2-torsion contradiction), doubling
    consistency, affine chord-and-tangent agreement, projective scaling
    invariance, explicit finite-`Q` (`Z₂ = 1`) mixed-add precondition (+ failure
    witness at `Q = 𝒪`), and inhabited witnesses over `ZMod 79` with the odd-order
    no-2-torsion `y ≠ 0` lemma.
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

/-- Build `Lean.Grind.Field (ZMod p)` given kernel-verified inverse cancellation. -/
@[instance_reducible]
def mkField (p : Nat) (hp2 : 2 ≤ p)
    (hInv : ∀ a : ZMod p, a ≠ ⟨0, by omega⟩ →
      ((a.val * (invFermat (by omega : 0 < p) a).val) % p) = 1) :
    Lean.Grind.Field (ZMod p) :=
  have hp : 0 < p := by omega
  let instCR := mkCommRing p hp2
  let instInv : Inv (ZMod p) := ⟨invFermat hp⟩
  let instDiv : Div (ZMod p) := ⟨fun a b => mul hp a (invFermat hp b)⟩
  let instZPow : HPow (ZMod p) Int (ZMod p) := ⟨zpow hp (invFermat hp)⟩
  have hInvZero : invFermat hp (ofNat' p hp 0) = ofNat' p hp 0 := by
    apply ext
    change (invFermat hp ⟨0 % p, Nat.mod_lt 0 hp⟩).val = 0 % p
    simp [invFermat, Nat.zero_mod]
  have hMulInv : ∀ {a : ZMod p}, a ≠ ofNat' p hp 0 → mul hp a (invFermat hp a) = ofNat' p hp 1 := by
    intro a ha
    have ha0 : a ≠ ⟨0, hp⟩ := by
      intro h; apply ha; apply ext
      have : a.val = 0 := congrArg ZMod.val h
      change a.val = 0 % p; rw [this, Nat.zero_mod]
    apply ext
    change (a.val * (invFermat hp a).val) % p = 1 % p
    rw [hInv a ha0, Nat.mod_eq_of_lt (by omega)]
  have hInvOne : invFermat hp (ofNat' p hp 1) = ofNat' p hp 1 := by
    have h1ne : ofNat' p hp 1 ≠ ofNat' p hp 0 := by
      intro h
      have hv := congrArg ZMod.val h
      change 1 % p = 0 % p at hv
      rw [Nat.mod_eq_of_lt (by omega), Nat.zero_mod] at hv
      omega
    have hm := hMulInv h1ne
    have hl := instCR.toRing.toSemiring.one_mul (invFermat hp (ofNat' p hp 1))
    exact hl.symm.trans hm
  have hInvInv : ∀ a : ZMod p, invFermat hp (invFermat hp a) = a := by
    intro a
    by_cases ha : a = ofNat' p hp 0
    · rw [ha, hInvZero, hInvZero]
    · have hia_ne : invFermat hp a ≠ ofNat' p hp 0 := by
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
      -- `a⁻¹⁻¹ = a⁻¹⁻¹ * 1 = a⁻¹⁻¹ * (a * a⁻¹) = (a⁻¹ * a⁻¹⁻¹) * a = 1 * a = a`
      have hMulComm : ∀ x y : ZMod p, mul hp x y = mul hp y x := instCR.mul_comm
      have hMulAssoc : ∀ x y z : ZMod p, mul hp (mul hp x y) z = mul hp x (mul hp y z) :=
        instCR.toRing.toSemiring.mul_assoc
      have hMulOne : ∀ x : ZMod p, mul hp x (ofNat' p hp 1) = x := instCR.toRing.toSemiring.mul_one
      have hOneMul : ∀ x : ZMod p, mul hp (ofNat' p hp 1) x = x := instCR.toRing.toSemiring.one_mul
      have h3 : mul hp (invFermat hp (invFermat hp a)) (mul hp (invFermat hp a) a) =
          mul hp (mul hp (invFermat hp (invFermat hp a)) (invFermat hp a)) a :=
        (hMulAssoc _ _ _).symm
      have hComm1 : mul hp (invFermat hp a) a = ofNat' p hp 1 := by
        rw [hMulComm]; exact h1
      have hComm2 : mul hp (invFermat hp (invFermat hp a)) (invFermat hp a) = ofNat' p hp 1 := by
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
          change ofNat' p hp 1 = invFermat hp (ofNat' p hp 1)
          exact hInvOne.symm
        | succ k => rfl
      | negSucc k =>
        change npow hp a (k + 1) = invFermat hp (invFermat hp (npow hp a (k + 1)))
        exact (hInvInv (npow hp a (k + 1))).symm
  }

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

/-- Valid projective curve point: non-zero triple satisfying the curve equation. -/
def ValidPt {F : Type u} [Lean.Grind.CommRing F] (a b : F) (P : ProjPt F) : Prop :=
  NonZeroPt P ∧ onCurve a b P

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
    Complete algebraic soundness bundle for `rcbAlg7Add` on `Y²Z = X³ + bZ³`:
    (a) curve closure, (b) identity laws (`P + 𝒪 ~ P`, `𝒪 + P ~ P`, `𝒪 + 𝒪 ~ 𝒪`),
    (c) inverse law (`P + (-P) ~ 𝒪`), (d) doubling consistency (`add P P ~ double P`),
    (e) affine chord-and-tangent agreement, (f) projective scaling invariance. -/
theorem rcb_a0_complete_add
    {F : Type u} [Lean.Grind.Field F] (h2 : (2 : F) ≠ 0) (b : F)
    (hNo2 : NoTwoTorsion 0 b) :
    -- (a) Curve closure
    (∀ P Q : ProjPt F, onCurve 0 b P → onCurve 0 b Q → onCurve 0 b (rcbAlg7Add b P Q)) ∧
    -- (b) Identity laws
    (∀ P : ProjPt F, ValidPt 0 b P → projEquiv P (rcbAlg7Add b P infPt)) ∧
    (∀ P : ProjPt F, ValidPt 0 b P → projEquiv P (rcbAlg7Add b infPt P)) ∧
    projEquiv (infPt : ProjPt F) (rcbAlg7Add b infPt infPt) ∧
    -- (c) Inverse law
    (∀ P : ProjPt F, ValidPt 0 b P → projEquiv infPt (rcbAlg7Add b P (negPt P))) ∧
    -- (d) Doubling consistency
    (∀ P : ProjPt F, onCurve 0 b P → projEquiv (rcbAlg7Add b P P) (rcbAlg9Double b P)) ∧
    -- (e1) Affine chord agreement (P ≠ ±Q)
    (∀ P Q : ProjPt F, onCurve 0 b P → onCurve 0 b Q →
      P.Z ≠ 0 → Q.Z ≠ 0 → (rcbAlg7Add b P Q).Z ≠ 0 →
      Q.X * Q.Z⁻¹ ≠ P.X * P.Z⁻¹ →
      let x1 := P.X * P.Z⁻¹
      let y1 := P.Y * P.Z⁻¹
      let x2 := Q.X * Q.Z⁻¹
      let y2 := Q.Y * Q.Z⁻¹
      let m := (y2 - y1) * (x2 - x1)⁻¹
      let x3 := m ^ 2 - x1 - x2
      let y3 := m * (x1 - x3) - y1
      let R := rcbAlg7Add b P Q
      R.X * R.Z⁻¹ = x3 ∧ R.Y * R.Z⁻¹ = y3) ∧
    -- (e2) Affine tangent agreement (P = Q)
    (∀ P : ProjPt F, onCurve 0 b P →
      P.Z ≠ 0 → (rcbAlg7Add b P P).Z ≠ 0 →
      let x1 := P.X * P.Z⁻¹
      let y1 := P.Y * P.Z⁻¹
      let m := (3 * x1 ^ 2) * (2 * y1)⁻¹
      let x3 := m ^ 2 - 2 * x1
      let y3 := m * (x1 - x3) - y1
      let R := rcbAlg7Add b P P
      R.X * R.Z⁻¹ = x3 ∧ R.Y * R.Z⁻¹ = y3) ∧
    -- (f) Projective scaling invariance
    (∀ (lam mu : F) (P Q : ProjPt F), lam ≠ 0 → mu ≠ 0 →
      projEquiv (rcbAlg7Add b P Q) (rcbAlg7Add b (scalePt lam P) (scalePt mu Q))) := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro P Q hP hQ
    rw [rcbAlg7Add_eq_gen]; exact rcbGenAdd_onCurve h2 hP hQ
  · intro P hP
    rw [rcbAlg7Add_eq_gen]; exact rcbGenAdd_add_inf hNo2 hP
  · intro P hP
    rw [rcbAlg7Add_eq_gen]; exact rcbGenAdd_inf_add hNo2 hP
  · rw [rcbAlg7Add_eq_gen, rcbGenAdd_inf_inf]; exact projEquiv_refl infPt
  · intro P hP
    rw [rcbAlg7Add_eq_gen]; exact rcbGenAdd_add_neg h2 hNo2 hP
  · intro P hP
    rw [rcbAlg9Double_eq_add b P hP]; exact projEquiv_refl _
  · intro P Q hP hQ hPZ hQZ hRZ hne
    rw [rcbAlg7Add_eq_gen] at hRZ ⊢
    exact rcbGenAdd_affine_chord hP hQ hPZ hQZ hRZ hne
  · intro P hP hPZ hRZ
    have hPY : P.Y ≠ 0 := finite_pt_y_ne_zero hNo2 hP hPZ
    rw [rcbAlg7Add_eq_gen] at hRZ ⊢
    have ht := rcbGenAdd_affine_tangent h2 hP hPZ hPY hRZ
    have h0 : 3 * (P.X * P.Z⁻¹) ^ 2 + (0 : F) = 3 * (P.X * P.Z⁻¹) ^ 2 := by grind
    dsimp only at ht ⊢
    rw [h0] at ht
    exact ht
  · intro lam mu P Q hlam hmu
    rw [rcbAlg7Add_eq_gen, rcbAlg7Add_eq_gen]
    exact rcbGenAdd_projEquiv 0 b ⟨lam, hlam, rfl⟩ ⟨mu, hmu, rfl⟩

/-- **L3 (`rcb_a0_double` — Renes–Costello–Batina Algorithm 9, `a = 0`):**
    Complete algebraic soundness bundle for `rcbAlg9Double` on `Y²Z = X³ + bZ³`:
    curve closure, `2·𝒪 ~ 𝒪`, exact doubling consistency `add P P = double P`,
    affine tangent agreement, and projective scaling invariance. -/
theorem rcb_a0_double
    {F : Type u} [Lean.Grind.Field F] (h2 : (2 : F) ≠ 0) (b : F)
    (hNo2 : NoTwoTorsion 0 b) :
    (∀ P : ProjPt F, onCurve 0 b P → onCurve 0 b (rcbAlg9Double b P)) ∧
    projEquiv (infPt : ProjPt F) (rcbAlg9Double b infPt) ∧
    (∀ P : ProjPt F, onCurve 0 b P → rcbAlg7Add b P P = rcbAlg9Double b P) ∧
    (∀ P : ProjPt F, onCurve 0 b P →
      P.Z ≠ 0 → (rcbAlg9Double b P).Z ≠ 0 →
      let x1 := P.X * P.Z⁻¹
      let y1 := P.Y * P.Z⁻¹
      let m := (3 * x1 ^ 2) * (2 * y1)⁻¹
      let x3 := m ^ 2 - 2 * x1
      let y3 := m * (x1 - x3) - y1
      let R := rcbAlg9Double b P
      R.X * R.Z⁻¹ = x3 ∧ R.Y * R.Z⁻¹ = y3) ∧
    (∀ (lam : F) (P : ProjPt F), lam ≠ 0 →
      projEquiv (rcbAlg9Double b P) (rcbAlg9Double b (scalePt lam P))) := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · intro P hP
    rw [← rcbAlg9Double_eq_add b P hP, rcbAlg7Add_eq_gen]
    exact rcbGenAdd_onCurve h2 hP hP
  · have hinf : rcbAlg9Double b (infPt : ProjPt F) = infPt := by
      unfold rcbAlg9Double infPt; dsimp only; congr 1 <;> grind
    rw [hinf]; exact projEquiv_refl infPt
  · intro P hP; exact rcbAlg9Double_eq_add b P hP
  · intro P hP hPZ hRZ
    have hPY : P.Y ≠ 0 := finite_pt_y_ne_zero hNo2 hP hPZ
    rw [← rcbAlg9Double_eq_add b P hP, rcbAlg7Add_eq_gen] at hRZ ⊢
    have ht := rcbGenAdd_affine_tangent h2 hP hPZ hPY hRZ
    have h0 : 3 * (P.X * P.Z⁻¹) ^ 2 + (0 : F) = 3 * (P.X * P.Z⁻¹) ^ 2 := by grind
    dsimp only at ht ⊢
    rw [h0] at ht
    exact ht
  · intro lam P hlam
    refine ⟨lam ^ 4, field_pow_ne_zero hlam 4, ?_⟩
    unfold rcbAlg9Double scalePt; dsimp only; congr 1 <;> grind

/-- **L3 (`rcb_am3_complete_add` — Renes–Costello–Batina Algorithm 4, `a = -3`, P-256):**
    Complete algebraic soundness bundle for `rcbAlg4Add` on `Y²Z = X³ - 3XZ² + bZ³`:
    (a) curve closure, (b) identity laws, (c) inverse law, (d) doubling consistency,
    (e) affine chord-and-tangent agreement, (f) projective scaling invariance. -/
theorem rcb_am3_complete_add
    {F : Type u} [Lean.Grind.Field F] (h2 : (2 : F) ≠ 0) (b : F)
    (hNo2 : NoTwoTorsion (-3) b) :
    -- (a) Curve closure
    (∀ P Q : ProjPt F, onCurve (-3) b P → onCurve (-3) b Q → onCurve (-3) b (rcbAlg4Add b P Q)) ∧
    -- (b) Identity laws
    (∀ P : ProjPt F, ValidPt (-3) b P → projEquiv P (rcbAlg4Add b P infPt)) ∧
    (∀ P : ProjPt F, ValidPt (-3) b P → projEquiv P (rcbAlg4Add b infPt P)) ∧
    projEquiv (infPt : ProjPt F) (rcbAlg4Add b infPt infPt) ∧
    -- (c) Inverse law
    (∀ P : ProjPt F, ValidPt (-3) b P → projEquiv infPt (rcbAlg4Add b P (negPt P))) ∧
    -- (d) Doubling consistency
    (∀ P : ProjPt F, onCurve (-3) b P → projEquiv (rcbAlg4Add b P P) (rcbAlg6Double b P)) ∧
    -- (e1) Affine chord agreement (P ≠ ±Q)
    (∀ P Q : ProjPt F, onCurve (-3) b P → onCurve (-3) b Q →
      P.Z ≠ 0 → Q.Z ≠ 0 → (rcbAlg4Add b P Q).Z ≠ 0 →
      Q.X * Q.Z⁻¹ ≠ P.X * P.Z⁻¹ →
      let x1 := P.X * P.Z⁻¹
      let y1 := P.Y * P.Z⁻¹
      let x2 := Q.X * Q.Z⁻¹
      let y2 := Q.Y * Q.Z⁻¹
      let m := (y2 - y1) * (x2 - x1)⁻¹
      let x3 := m ^ 2 - x1 - x2
      let y3 := m * (x1 - x3) - y1
      let R := rcbAlg4Add b P Q
      R.X * R.Z⁻¹ = x3 ∧ R.Y * R.Z⁻¹ = y3) ∧
    -- (e2) Affine tangent agreement (P = Q)
    (∀ P : ProjPt F, onCurve (-3) b P →
      P.Z ≠ 0 → (rcbAlg4Add b P P).Z ≠ 0 →
      let x1 := P.X * P.Z⁻¹
      let y1 := P.Y * P.Z⁻¹
      let m := (3 * x1 ^ 2 + (-3 : F)) * (2 * y1)⁻¹
      let x3 := m ^ 2 - 2 * x1
      let y3 := m * (x1 - x3) - y1
      let R := rcbAlg4Add b P P
      R.X * R.Z⁻¹ = x3 ∧ R.Y * R.Z⁻¹ = y3) ∧
    -- (f) Projective scaling invariance
    (∀ (lam mu : F) (P Q : ProjPt F), lam ≠ 0 → mu ≠ 0 →
      projEquiv (rcbAlg4Add b P Q) (rcbAlg4Add b (scalePt lam P) (scalePt mu Q))) := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro P Q hP hQ
    rw [rcbAlg4Add_eq_gen]; exact rcbGenAdd_onCurve h2 hP hQ
  · intro P hP
    rw [rcbAlg4Add_eq_gen]; exact rcbGenAdd_add_inf hNo2 hP
  · intro P hP
    rw [rcbAlg4Add_eq_gen]; exact rcbGenAdd_inf_add hNo2 hP
  · rw [rcbAlg4Add_eq_gen, rcbGenAdd_inf_inf]; exact projEquiv_refl infPt
  · intro P hP
    rw [rcbAlg4Add_eq_gen]; exact rcbGenAdd_add_neg h2 hNo2 hP
  · intro P hP
    rw [rcbAlg6Double_eq_add b P hP]; exact projEquiv_refl _
  · intro P Q hP hQ hPZ hQZ hRZ hne
    rw [rcbAlg4Add_eq_gen] at hRZ ⊢
    exact rcbGenAdd_affine_chord hP hQ hPZ hQZ hRZ hne
  · intro P hP hPZ hRZ
    have hPY : P.Y ≠ 0 := finite_pt_y_ne_zero hNo2 hP hPZ
    rw [rcbAlg4Add_eq_gen] at hRZ ⊢
    exact rcbGenAdd_affine_tangent h2 hP hPZ hPY hRZ
  · intro lam mu P Q hlam hmu
    rw [rcbAlg4Add_eq_gen, rcbAlg4Add_eq_gen]
    exact rcbGenAdd_projEquiv (-3) b ⟨lam, hlam, rfl⟩ ⟨mu, hmu, rfl⟩

/-- **L3 (`rcb_am3_double` — Renes–Costello–Batina Algorithm 6, `a = -3`, P-256):**
    Complete algebraic soundness bundle for `rcbAlg6Double` on `Y²Z = X³ - 3XZ² + bZ³`. -/
theorem rcb_am3_double
    {F : Type u} [Lean.Grind.Field F] (h2 : (2 : F) ≠ 0) (b : F)
    (hNo2 : NoTwoTorsion (-3) b) :
    (∀ P : ProjPt F, onCurve (-3) b P → onCurve (-3) b (rcbAlg6Double b P)) ∧
    projEquiv (infPt : ProjPt F) (rcbAlg6Double b infPt) ∧
    (∀ P : ProjPt F, onCurve (-3) b P → rcbAlg4Add b P P = rcbAlg6Double b P) ∧
    (∀ P : ProjPt F, onCurve (-3) b P →
      P.Z ≠ 0 → (rcbAlg6Double b P).Z ≠ 0 →
      let x1 := P.X * P.Z⁻¹
      let y1 := P.Y * P.Z⁻¹
      let m := (3 * x1 ^ 2 + (-3 : F)) * (2 * y1)⁻¹
      let x3 := m ^ 2 - 2 * x1
      let y3 := m * (x1 - x3) - y1
      let R := rcbAlg6Double b P
      R.X * R.Z⁻¹ = x3 ∧ R.Y * R.Z⁻¹ = y3) ∧
    (∀ (lam : F) (P : ProjPt F), lam ≠ 0 →
      projEquiv (rcbAlg6Double b P) (rcbAlg6Double b (scalePt lam P))) := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · intro P hP
    rw [← rcbAlg6Double_eq_add b P hP, rcbAlg4Add_eq_gen]
    exact rcbGenAdd_onCurve h2 hP hP
  · have hinf : rcbAlg6Double b (infPt : ProjPt F) = infPt := by
      unfold rcbAlg6Double infPt; dsimp only; congr 1 <;> grind
    rw [hinf]; exact projEquiv_refl infPt
  · intro P hP; exact rcbAlg6Double_eq_add b P hP
  · intro P hP hPZ hRZ
    have hPY : P.Y ≠ 0 := finite_pt_y_ne_zero hNo2 hP hPZ
    rw [← rcbAlg6Double_eq_add b P hP, rcbAlg4Add_eq_gen] at hRZ ⊢
    exact rcbGenAdd_affine_tangent h2 hP hPZ hPY hRZ
  · intro lam P hlam
    refine ⟨lam ^ 4, field_pow_ne_zero hlam 4, ?_⟩
    unfold rcbAlg6Double scalePt; dsimp only; congr 1 <;> grind

/-- **L3 (`rcb_mixed_add_finite_q` — RCB Algorithm 8 (`a = 0`) and Algorithm 5 (`a = -3`)):**
    Under the explicit finite-`Q` precondition `Q.Z = 1`, mixed addition agrees
    identically with full complete addition (both `a = 0` and `a = -3`), preserving
    curve closure and `P`-scaling invariance. -/
theorem rcb_mixed_add_finite_q
    {F : Type u} [Lean.Grind.Field F] (h2 : (2 : F) ≠ 0) (b : F) :
    (∀ P Q : ProjPt F, Q.Z = 1 →
      rcbAlg8MixedAdd b P Q.X Q.Y = rcbAlg7Add b P Q) ∧
    (∀ P Q : ProjPt F, Q.Z = 1 →
      rcbAlg5MixedAdd b P Q.X Q.Y = rcbAlg4Add b P Q) ∧
    (∀ P Q : ProjPt F, Q.Z = 1 → onCurve 0 b P → onCurve 0 b Q →
      onCurve 0 b (rcbAlg8MixedAdd b P Q.X Q.Y)) ∧
    (∀ P Q : ProjPt F, Q.Z = 1 → onCurve (-3) b P → onCurve (-3) b Q →
      onCurve (-3) b (rcbAlg5MixedAdd b P Q.X Q.Y)) ∧
    (∀ (lam : F) (P : ProjPt F) (Qx Qy : F), lam ≠ 0 →
      projEquiv (rcbAlg8MixedAdd b P Qx Qy) (rcbAlg8MixedAdd b (scalePt lam P) Qx Qy) ∧
      projEquiv (rcbAlg5MixedAdd b P Qx Qy) (rcbAlg5MixedAdd b (scalePt lam P) Qx Qy)) := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · intro P Q hZ; exact rcbAlg8MixedAdd_eq_add b P Q hZ
  · intro P Q hZ; exact rcbAlg5MixedAdd_eq_add b P Q hZ
  · intro P Q hZ hP hQ
    rw [rcbAlg8MixedAdd_eq_add b P Q hZ, rcbAlg7Add_eq_gen]
    exact rcbGenAdd_onCurve h2 hP hQ
  · intro P Q hZ hP hQ
    rw [rcbAlg5MixedAdd_eq_add b P Q hZ, rcbAlg4Add_eq_gen]
    exact rcbGenAdd_onCurve h2 hP hQ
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

end EcdsaAlgebra
