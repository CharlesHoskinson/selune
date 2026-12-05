import Std

/-!
  Standalone Lean 4.35.0 Kernel-Checked Proofs & Axiom Audit for SafeGCD30
  (`spec/SafeGcd30Proofs.lean`, `openspec/changes/selune-v040-silverfire-closure/`).

  Covers model-scope mathematical obligations for SafeGCD30 (`SFC-017`, `SFC-019`,
  `SFC-020`, `SFC-032`) and honest `OWED` supporting witnesses / negative controls for
  `SFC-018` per Owner Decision #9:
  - Pure Lean 4.35.0 kernel checking (`import Std` only; ZERO `sorry`, ZERO custom axioms,
    ZERO `native_decide`, ZERO `Lean.ofReduceBool`, ZERO `Lean.trustCompiler`).
  - Every theorem depends ONLY on Lean's standard logical axioms
    (`[propext, Classical.choice, Quot.sound]` or empty `[]`).

  Honesty & Evidence Lattice Boundary:
  - All theorems in this file are **L3 model-scope** (`promotes_to_impl: false`).
  - `SFC-018` (`SafeGcdConvergence600`, universal 600-step convergence over all `0 ≤ a < m`)
    remains **explicitly OWED** per Owner Decision #9 because the 590-step half-delta
    convex-hull bound is computer-assisted and is NOT assumed, mocked, or downgraded to L2.
    Section 7 supplies genuine kernel-checked supporting lemmas (zero-`g` stability, zero-input
    convergence, all-4-moduli 600-step witnesses, bounded-input drop `f = 1, g = 2^700`,
    zero-block failure on `a = 1`, and a real 256-bit `19 x 30 = 570`-step non-converging
    shorter-schedule witness).
  - Baseline source pin:
    `libs/crypto_field/safegcd30.mbt#sg30_invert_ct_core` (half-delta `zeta = -1`,
    20 blocks x 30 divsteps = 600 steps, 9x30-bit signed-top-limb storage).
-/

namespace SafeGcd30Proofs

/-! ==========================================================================
    Section 1: Constants, 9x30-Bit Limb Encoding, and Four Pinned Moduli
    ========================================================================== -/

/-- Radix `B = 2^30` (`1073741824`) for 9x30-bit SafeGCD30 representation. -/
def B30Nat : Nat := 1073741824

/-- Integer radix `B = 2^30`. -/
def B30 : Int := 1073741824

/-- Lower-limb mask `M30 = 2^30 - 1` (`0x3FFFFFFF`). -/
def M30 : Int := 1073741823

/-- Nine-limb representation matching `Signed30` in `libs/crypto_field/safegcd30.mbt:36-46`. -/
structure Signed30 where
  v0 : Int
  v1 : Int
  v2 : Int
  v3 : Int
  v4 : Int
  v5 : Int
  v6 : Int
  v7 : Int
  v8 : Int
  deriving DecidableEq, Repr

/-- Exact mathematical integer decoded from nine 30-bit limbs: `∑_{i=0..8} v_i · (2^30)^i`. -/
def decode9 (x : Signed30) : Int :=
  x.v0 +
  B30 * (x.v1 +
  B30 * (x.v2 +
  B30 * (x.v3 +
  B30 * (x.v4 +
  B30 * (x.v5 +
  B30 * (x.v6 +
  B30 * (x.v7 +
  B30 * x.v8)))))))

/-- Canonical 9x30-bit encoding with lower limbs in `[0, 2^30)` and signed top limb `v8`. -/
def encode9 (n : Int) : Signed30 :=
  let v0 := n % B30; let c1 := n / B30
  let v1 := c1 % B30; let c2 := c1 / B30
  let v2 := c2 % B30; let c3 := c2 / B30
  let v3 := c3 % B30; let c4 := c3 / B30
  let v4 := c4 % B30; let c5 := c4 / B30
  let v5 := c5 % B30; let c6 := c5 / B30
  let v6 := c6 % B30; let c7 := c6 / B30
  let v7 := c7 % B30; let v8 := c7 / B30
  { v0, v1, v2, v3, v4, v5, v6, v7, v8 }

/-- Precomputed 9x30-bit odd modulus plus `inv30 = M^{-1} mod 2^30`, matching `ModInfo30`. -/
structure ModInfo30 where
  m0 : Int
  m1 : Int
  m2 : Int
  m3 : Int
  m4 : Int
  m5 : Int
  m6 : Int
  m7 : Int
  m8 : Int
  inv30 : Nat
  deriving DecidableEq, Repr

def ModInfo30.toSigned30 (m : ModInfo30) : Signed30 :=
  { v0 := m.m0, v1 := m.m1, v2 := m.m2, v3 := m.m3, v4 := m.m4
    v5 := m.m5, v6 := m.m6, v7 := m.m7, v8 := m.m8 }

/-- Closed four-case cryptographic modulus domain (`design.md:144-152`). -/
inductive SafeGcdModulus where
  | secp256k1P
  | secp256k1N
  | p256P
  | p256N
  deriving DecidableEq, Repr

/-- Exact 9x30-bit modulus limbs and `inv30` constants copied verbatim from
    `libs/crypto_field/safegcd30.mbt:65-121`. -/
def modInfo : SafeGcdModulus → ModInfo30
  | .secp256k1P =>
    { m0 := 0x3FFFFC2F, m1 := 0x3FFFFFFB, m2 := 0x3FFFFFFF, m3 := 0x3FFFFFFF
      m4 := 0x3FFFFFFF, m5 := 0x3FFFFFFF, m6 := 0x3FFFFFFF, m7 := 0x3FFFFFFF
      m8 := 0x0000FFFF, inv30 := 0x2DDACACF }
  | .secp256k1N =>
    { m0 := 0x10364141, m1 := 0x3F497A33, m2 := 0x348A03BB, m3 := 0x2BB739AB
      m4 := 0x3FFFFEBA, m5 := 0x3FFFFFFF, m6 := 0x3FFFFFFF, m7 := 0x3FFFFFFF
      m8 := 0x0000FFFF, inv30 := 0x2A774EC1 }
  | .p256P =>
    { m0 := 0x3FFFFFFF, m1 := 0x3FFFFFFF, m2 := 0x3FFFFFFF, m3 := 0x0000003F
      m4 := 0x00000000, m5 := 0x00000000, m6 := 0x00001000, m7 := 0x3FFFC000
      m8 := 0x0000FFFF, inv30 := 0x3FFFFFFF }
  | .p256N =>
    { m0 := 0x3C632551, m1 := 0x0EE72B0B, m2 := 0x3179E84F, m3 := 0x39BEAB69
      m4 := 0x3FFFFFBC, m5 := 0x3FFFFFFF, m6 := 0x00000FFF, m7 := 0x3FFFC000
      m8 := 0x0000FFFF, inv30 := 0x11FF43B1 }

/-- Standard big-endian hexadecimal moduli (`design.md:148-151`). -/
def standardModulus : SafeGcdModulus → Nat
  | .secp256k1P => 0xFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEFFFFFC2F
  | .secp256k1N => 0xFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEBAAEDCE6AF48A03BBFD25E8CD0364141
  | .p256P      => 0xFFFFFFFF00000001000000000000000000000000FFFFFFFFFFFFFFFFFFFFFFFF
  | .p256N      => 0xFFFFFFFF00000000FFFFFFFFFFFFFFFFBCE6FAADA7179E84F3B9CAC2FC632551

/-- Signed integer value of each pinned modulus. -/
def modVal (c : SafeGcdModulus) : Int :=
  (standardModulus c : Int)

/-- Kernel proof: every `ModInfo30` 9x30-bit limb table decodes identically to its standard
    big-endian hexadecimal constant. -/
theorem modInfo_decode_eq_standard (c : SafeGcdModulus) :
    decode9 (modInfo c).toSigned30 = modVal c := by
  cases c <;> decide

/-- Kernel proof: every pinned modulus satisfies `1 < m < 2^256`. -/
theorem standardModulus_bounds (c : SafeGcdModulus) :
    1 < standardModulus c ∧ standardModulus c < 2 ^ 256 := by
  cases c <;> decide

/-- Kernel proof: every pinned modulus is odd (`m % 2 = 1`). -/
theorem standardModulus_odd (c : SafeGcdModulus) :
    standardModulus c % 2 = 1 := by
  cases c <;> decide

theorem modVal_pos (c : SafeGcdModulus) : 0 < modVal c := by
  cases c <;> decide

theorem modVal_gt_one (c : SafeGcdModulus) : 1 < modVal c := by
  cases c <;> decide

theorem modVal_lt_pow256 (c : SafeGcdModulus) : modVal c < 2 ^ 256 := by
  cases c <;> decide

theorem modVal_odd (c : SafeGcdModulus) : modVal c % 2 = 1 := by
  cases c <;> decide

/-- Kernel proof: every stored `inv30` constant satisfies `m · inv30 ≡ 1 (mod 2^30)`. -/
theorem modInfo_inv30_correct (c : SafeGcdModulus) :
    (standardModulus c * (modInfo c).inv30) % B30Nat = 1 := by
  cases c <;> decide

theorem modInfo_inv30_int_correct (c : SafeGcdModulus) :
    (modVal c * ((modInfo c).inv30 : Int)) % B30 = 1 := by
  cases c <;> decide

/-- Kernel proof: every `ModInfo30` has lower limbs in `[0, 2^30)` and top limb in `[0, 2^16)`. -/
theorem modInfo_limbs_in_range (c : SafeGcdModulus) :
    let m := modInfo c
    (0 ≤ m.m0 ∧ m.m0 < B30) ∧ (0 ≤ m.m1 ∧ m.m1 < B30) ∧
    (0 ≤ m.m2 ∧ m.m2 < B30) ∧ (0 ≤ m.m3 ∧ m.m3 < B30) ∧
    (0 ≤ m.m4 ∧ m.m4 < B30) ∧ (0 ≤ m.m5 ∧ m.m5 < B30) ∧
    (0 ≤ m.m6 ∧ m.m6 < B30) ∧ (0 ≤ m.m7 ∧ m.m7 < B30) ∧
    (0 ≤ m.m8 ∧ m.m8 < 65536) := by
  cases c <;> decide

/-- Encoding negative control (`design.md:173`): perturbing `inv30` by `+1` fails the
    `m · inv30 ≡ 1 (mod 2^30)` check. -/
theorem bad_inv30_rejected :
    (standardModulus .secp256k1P * ((modInfo .secp256k1P).inv30 + 1)) % B30Nat ≠ 1 := by
  decide

/-- Encoding negative control (`design.md:173`): perturbing limb `m0` by `+1` fails decoding
    equality to the standard `secp256k1` prime. -/
theorem bad_modulus_limb_rejected :
    let bad := { (modInfo .secp256k1P).toSigned30 with v0 := (modInfo .secp256k1P).m0 + 1 }
    decode9 bad ≠ modVal .secp256k1P := by
  decide

/-! ==========================================================================
    Section 2: Kernel-Checked Pocklington Primality Proofs for All Four Moduli
    ========================================================================== -/

/-- Elementary definition of primality on `Nat`. -/
def IsPrime (n : Nat) : Prop :=
  1 < n ∧ ∀ d : Nat, d ∣ n → d = 1 ∨ d = n

/-- Constructive least-witness search for any decidable predicate on `Nat` (zero axioms). -/
private theorem leastNatAux (P : Nat → Prop) [DecidablePred P] :
    ∀ k, (∀ j, j < k → ¬ P j) ∨ (∃ m, m < k ∧ P m ∧ ∀ j, j < m → ¬ P j)
  | 0 => Or.inl (fun _ h => by omega)
  | k + 1 =>
    match leastNatAux P k with
    | Or.inr ⟨m, hm, hp, hmin⟩ => Or.inr ⟨m, by omega, hp, hmin⟩
    | Or.inl hnone =>
      if hk : P k then
        Or.inr ⟨k, by omega, hk, hnone⟩
      else
        Or.inl (fun j hj =>
          if hjk : j < k then hnone j hjk
          else by
            have hjeq : j = k := by omega
            subst hjeq
            exact hk)

private theorem leastNat (P : Nat → Prop) [DecidablePred P] (k : Nat) (hk : P k) :
    ∃ m, P m ∧ ∀ j, j < m → ¬ P j :=
  match leastNatAux P (k + 1) with
  | Or.inl h => absurd hk (h k (by omega))
  | Or.inr ⟨m, _, hp, hmin⟩ => ⟨m, hp, hmin⟩

private theorem nat_dvd_sub_of_mod_eq {a b p : Nat} (hle : b ≤ a) (h : a % p = b % p) :
    p ∣ a - b := by
  by_cases hp0 : p = 0
  · subst hp0
    simp at h
    exact ⟨0, by omega⟩
  · have hp_pos : 0 < p := Nat.pos_of_ne_zero hp0
    have ha := Nat.div_add_mod a p
    have hb := Nat.div_add_mod b p
    have hq : b / p ≤ a / p := by
      by_cases hgt : a / p < b / p
      · have hle2 : p * (a / p) + p ≤ p * (b / p) := by
          have h1 : a / p + 1 ≤ b / p := hgt
          have h2 := Nat.mul_le_mul_left p h1
          rw [Nat.mul_add, Nat.mul_one] at h2
          exact h2
        omega
      · omega
    refine ⟨a / p - b / p, ?_⟩
    rw [Nat.mul_sub_left_distrib]
    omega

private theorem pow_pow_mod_one {a ord p : Nat} (hp1 : 1 < p) (h1 : a ^ ord % p = 1) :
    ∀ t : Nat, (a ^ ord) ^ t % p = 1
  | 0 => by simp [Nat.mod_eq_of_lt hp1]
  | t + 1 => by
    rw [Nat.pow_succ, Nat.mul_mod, pow_pow_mod_one hp1 h1 t, h1, Nat.one_mul, Nat.mod_eq_of_lt hp1]

/-- Structurally recursive binary modular exponentiation (fast kernel reduction, zero `Acc.rec`). -/
def powModAux : Nat → Nat → Nat → Nat → Nat → Nat
  | 0, _, _, _, acc => acc
  | fuel + 1, base, exp, m, acc =>
    if exp == 0 then acc
    else
      let acc' := if exp % 2 == 1 then (acc * base) % m else acc
      powModAux fuel ((base * base) % m) (exp / 2) m acc'

/-- Fast binary modular exponentiation `a^e % m` with 256-bit structural fuel. -/
def powMod (a e m : Nat) : Nat :=
  powModAux 256 (a % m) e m (1 % m)

private theorem powModAux_eq :
    ∀ (fuel base exp m acc : Nat),
      exp < 2 ^ fuel → acc < m → 0 < m →
      powModAux fuel base exp m acc = (acc * base ^ exp) % m
  | 0, base, exp, m, acc, hlt, hacc, _ => by
    have hexp : exp = 0 := by omega
    subst hexp
    simp [powModAux, Nat.mod_eq_of_lt hacc]
  | fuel + 1, base, exp, m, acc, hlt, hacc, hm => by
    simp only [powModAux]
    by_cases h0 : exp = 0
    · subst h0
      simp [Nat.mod_eq_of_lt hacc]
    · have h0b : (exp == 0) = false := by
        cases exp with
        | zero => contradiction
        | succ _ => rfl
      simp only [h0b, Bool.false_eq_true, ↓reduceIte]
      have hhalf : exp / 2 < 2 ^ fuel := by
        have : 2 ^ (fuel + 1) = 2 * 2 ^ fuel := by rw [Nat.pow_succ, Nat.mul_comm]
        omega
      have hbase_pow : ∀ t, ((base * base) % m) ^ t % m = (base * base) ^ t % m := by
        intro t
        induction t with
        | zero => simp
        | succ k ih =>
          rw [Nat.pow_succ, Nat.pow_succ, Nat.mul_mod, ih, ← Nat.mul_mod]
          rw [Nat.mul_mod ((base * base) ^ k), Nat.mod_mod, ← Nat.mul_mod]
      have hsq : (base * base) ^ (exp / 2) = base ^ (2 * (exp / 2)) := by
        rw [← Nat.pow_two, ← Nat.pow_mul]
      by_cases hodd : exp % 2 = 1
      · have hoddb : (exp % 2 == 1) = true := by simp [hodd]
        simp only [hoddb, ↓reduceIte]
        rw [powModAux_eq fuel ((base * base) % m) (exp / 2) m ((acc * base) % m) hhalf
          (Nat.mod_lt _ hm) hm]
        have hdecomp : exp = 2 * (exp / 2) + 1 := by omega
        calc
          ((acc * base) % m * ((base * base) % m) ^ (exp / 2)) % m
              = (((acc * base) % m) % m * (((base * base) % m) ^ (exp / 2) % m)) % m := by
                rw [Nat.mul_mod]
          _ = ((acc * base % m) * ((base * base) ^ (exp / 2) % m)) % m := by
                rw [Nat.mod_mod, hbase_pow]
          _ = (acc * base * (base * base) ^ (exp / 2)) % m := by
                rw [← Nat.mul_mod]
          _ = (acc * (base ^ (2 * (exp / 2)) * base)) % m := by
                rw [hsq]; congr 1; ac_rfl
          _ = (acc * base ^ exp) % m := by
                conv => rhs; rw [hdecomp, Nat.pow_succ]
      · have hoddb : (exp % 2 == 1) = false := by
          cases hmod : exp % 2 with
          | zero => rfl
          | succ r =>
            have : exp % 2 < 2 := Nat.mod_lt exp (by omega)
            omega
        simp only [hoddb, Bool.false_eq_true, ↓reduceIte]
        rw [powModAux_eq fuel ((base * base) % m) (exp / 2) m acc hhalf hacc hm]
        have hdecomp : exp = 2 * (exp / 2) := by omega
        calc
          (acc * ((base * base) % m) ^ (exp / 2)) % m
              = (acc % m * (((base * base) % m) ^ (exp / 2) % m)) % m := by
                rw [Nat.mul_mod]
          _ = (acc % m * ((base * base) ^ (exp / 2) % m)) % m := by
                rw [hbase_pow]
          _ = (acc * (base * base) ^ (exp / 2)) % m := by
                rw [← Nat.mul_mod]
          _ = (acc * base ^ exp) % m := by
                rw [hsq, ← hdecomp]

theorem powMod_eq (a e m : Nat) (hlt : e < 2 ^ 256) (hm : 0 < m) :
    powMod a e m = a ^ e % m := by
  unfold powMod
  rw [powModAux_eq 256 (a % m) e m (1 % m) hlt (Nat.mod_lt _ hm) hm]
  have ha : ∀ t, (a % m) ^ t % m = a ^ t % m := by
    intro t
    induction t with
    | zero => simp
    | succ k ih =>
      rw [Nat.pow_succ, Nat.pow_succ, Nat.mul_mod, ih, ← Nat.mul_mod]
      rw [Nat.mul_mod (a ^ k), Nat.mod_mod, ← Nat.mul_mod]
  calc
    (1 % m * (a % m) ^ e) % m = (1 % m % m * ((a % m) ^ e % m)) % m := by rw [Nat.mul_mod]
    _ = (1 % m * (a ^ e % m)) % m := by rw [Nat.mod_mod, ha]
    _ = (1 * a ^ e) % m := by rw [← Nat.mul_mod]
    _ = a ^ e % m := by simp

private theorem prime_coprime_of_not_dvd {p a : Nat} (hp : IsPrime p) (hnd : ¬ (p ∣ a)) :
    Nat.Coprime p a := by
  unfold Nat.Coprime
  rcases hp.2 (Nat.gcd p a) (Nat.gcd_dvd_left p a) with h1 | hp'
  · exact h1
  · exfalso
    apply hnd
    rw [← hp']
    exact Nat.gcd_dvd_right p a

private theorem prime_dvd_mul {p a b : Nat} (hp : IsPrime p) (h : p ∣ a * b) :
    p ∣ a ∨ p ∣ b := by
  by_cases ha : p ∣ a
  · exact Or.inl ha
  · exact Or.inr ((prime_coprime_of_not_dvd hp ha).dvd_of_dvd_mul_left h)

private theorem coprime_mul_left {a b w : Nat} (ha : Nat.Coprime a w) (hb : Nat.Coprime b w) :
    Nat.Coprime (a * b) w :=
  Nat.Coprime.mul_left ha hb

private theorem coprime_pow_left {a e w : Nat} (ha : Nat.Coprime a w) :
    Nat.Coprime (a ^ e) w := by
  induction e with
  | zero => exact Nat.coprime_one_left w
  | succ k ih =>
    rw [Nat.pow_succ]
    exact coprime_mul_left ih ha

/-- Small-prime trial-division checker (structural recursion on fuel). -/
def noDivisorFrom : Nat → Nat → Nat → Bool
  | 0, _, _ => false
  | fuel + 1, n, d =>
    if d * d > n then true
    else if n % d == 0 then false
    else noDivisorFrom fuel n (d + 1)

private theorem noDivisorFrom_sound :
    ∀ (fuel n d : Nat), 2 ≤ d →
      noDivisorFrom fuel n d = true →
      ∀ k : Nat, d ≤ k → k * k ≤ n → ¬ (k ∣ n)
  | 0, _, _, _, h => by simp [noDivisorFrom] at h
  | fuel + 1, n, d, hd, h => by
    simp only [noDivisorFrom] at h
    by_cases hgt : d * d > n
    · intro k hdk hk2
      have : d * d ≤ k * k := Nat.mul_le_mul hdk hdk
      omega
    · simp only [hgt, ↓reduceIte] at h
      by_cases hdiv : n % d = 0
      · have hdivb : (n % d == 0) = true := by simp [hdiv]
        simp [hdivb] at h
      · have hdivb : (n % d == 0) = false := by
          cases hmod : n % d with
          | zero => contradiction
          | succ _ => rfl
        simp only [hdivb, Bool.false_eq_true, ↓reduceIte] at h
        intro k hdk hk2 hk_dvd
        by_cases hkeq : k = d
        · subst hkeq
          exact hdiv (Nat.mod_eq_zero_of_dvd hk_dvd)
        · exact noDivisorFrom_sound fuel n (d + 1) (by omega) h k (by omega) hk2 hk_dvd

theorem small_prime_of_check (n fuel : Nat) (hgt : 1 < n)
    (hchk : noDivisorFrom fuel n 2 = true) : IsPrime n := by
  refine ⟨hgt, fun d hdvd => ?_⟩
  by_cases h1 : d = 1
  · exact Or.inl h1
  · by_cases hn : d = n
    · exact Or.inr hn
    · exfalso
      have hd_pos : 0 < d := Nat.pos_of_dvd_of_pos hdvd (by omega)
      have hd_ge2 : 2 ≤ d := by omega
      have hq_dvd : (n / d) ∣ n := Nat.div_dvd_of_dvd hdvd
      have hmul : d * (n / d) = n := Nat.mul_div_cancel' hdvd
      have hq_ge2 : 2 ≤ n / d := by
        cases hq : n / d with
        | zero => rw [hq, Nat.mul_zero] at hmul; omega
        | succ r =>
          cases r with
          | zero => rw [hq, Nat.mul_one] at hmul; exact absurd hmul hn
          | succ _ => omega
      by_cases hle : d ≤ n / d
      · have hd2 : d * d ≤ n := by
          calc d * d ≤ d * (n / d) := Nat.mul_le_mul_left d hle
          _ = n := hmul
        exact noDivisorFrom_sound fuel n 2 (by omega) hchk d hd_ge2 hd2 hdvd
      · have hq2 : (n / d) * (n / d) ≤ n := by
          calc (n / d) * (n / d) ≤ d * (n / d) := Nat.mul_le_mul_right (n / d) (by omega)
          _ = n := hmul
        exact noDivisorFrom_sound fuel n 2 (by omega) hchk (n / d) hq_ge2 hq2 hq_dvd

/-- Binomial coefficients for Fermat's Little Theorem. -/
private def binom : Nat → Nat → Nat
  | _, 0 => 1
  | 0, _ + 1 => 0
  | n + 1, k + 1 => binom n k + binom n (k + 1)

private def fact : Nat → Nat
  | 0 => 1
  | n + 1 => (n + 1) * fact n

private theorem binom_gt_zero : ∀ m k, m < k → binom m k = 0
  | 0, k, hk => by
    cases k with
    | zero => omega
    | succ _ => rfl
  | m + 1, k, hk => by
    cases k with
    | zero => omega
    | succ k' => simp [binom, binom_gt_zero m k' (by omega), binom_gt_zero m (k' + 1) (by omega)]

private theorem binom_self : ∀ n, binom n n = 1
  | 0 => rfl
  | n + 1 => by
    simp [binom, binom_self n, binom_gt_zero n (n + 1) (by omega)]

private theorem fact_binom_identity :
    ∀ n k, k ≤ n → fact k * fact (n - k) * binom n k = fact n
  | 0, 0, _ => rfl
  | 0, _ + 1, h => by omega
  | n + 1, 0, _ => by simp [binom, fact]
  | n + 1, k + 1, hle => by
    by_cases htop : k = n
    · subst htop
      rw [binom_self, Nat.sub_self, fact, Nat.mul_one, Nat.mul_one]
    · have hkn : k ≤ n := by omega
      have hkn1 : k + 1 ≤ n := by omega
      have hsub1 : n + 1 - (k + 1) = n - k := by omega
      have hsub2 : n - k = (n - (k + 1)) + 1 := by omega
      have ih1 := fact_binom_identity n k hkn
      have ih2 := fact_binom_identity n (k + 1) hkn1
      simp only [binom]
      rw [hsub1, Nat.mul_add]
      have t1 : fact (k + 1) * fact (n - k) * binom n k = (k + 1) * fact n := by
        calc
          fact (k + 1) * fact (n - k) * binom n k
              = (k + 1) * (fact k * fact (n - k) * binom n k) := by
                simp only [fact]; ac_rfl
          _ = (k + 1) * fact n := by rw [ih1]
      have hfact_sub : fact (n - k) = (n - k) * fact (n - (k + 1)) := by
        conv => lhs; rw [hsub2]
        rw [fact, ← hsub2]
      have t2 : fact (k + 1) * fact (n - k) * binom n (k + 1) = (n - k) * fact n := by
        calc
          fact (k + 1) * fact (n - k) * binom n (k + 1)
              = (n - k) * (fact (k + 1) * fact (n - (k + 1)) * binom n (k + 1)) := by
                rw [hfact_sub]; ac_rfl
          _ = (n - k) * fact n := by rw [ih2]
      rw [t1, t2, ← Nat.add_mul]
      have hsum : k + 1 + (n - k) = n + 1 := by omega
      rw [hsum, fact]

private theorem prime_not_dvd_fact {p : Nat} (hp : IsPrime p) :
    ∀ m, m < p → ¬ (p ∣ fact m)
  | 0, _, h => by
    have : p ≤ 1 := Nat.le_of_dvd (by omega) h
    have := hp.1; omega
  | m + 1, hlt, h => by
    simp only [fact] at h
    rcases prime_dvd_mul hp h with hd | hf
    · have : p ≤ m + 1 := Nat.le_of_dvd (by omega) hd
      omega
    · exact prime_not_dvd_fact hp m (by omega) hf

private theorem prime_dvd_binom {p k : Nat} (hp : IsPrime p) (hk0 : 0 < k) (hkp : k < p) :
    p ∣ binom p k := by
  have hid := fact_binom_identity p k (by omega)
  have hp_dvd_fact : p ∣ fact p := by
    cases p with
    | zero => have := hp.1; omega
    | succ p' => exact ⟨fact p', rfl⟩
  rw [← hid] at hp_dvd_fact
  rcases prime_dvd_mul hp hp_dvd_fact with h12 | hbin
  · rcases prime_dvd_mul hp h12 with h1 | h2
    · exact absurd h1 (prime_not_dvd_fact hp k hkp)
    · exact absurd h2 (prime_not_dvd_fact hp (p - k) (by omega))
  · exact hbin

/-- Sum `∑_{k=0..m} f k`. -/
private def natSum : Nat → (Nat → Nat) → Nat
  | 0, f => f 0
  | m + 1, f => natSum m f + f (m + 1)

private theorem natSum_mul_left (c m : Nat) (f : Nat → Nat) :
    c * natSum m f = natSum m (fun k => c * f k) := by
  induction m with
  | zero => rfl
  | succ k ih => simp only [natSum, Nat.mul_add, ih]

private theorem natSum_dvd {p m : Nat} {f : Nat → Nat}
    (h : ∀ k, k ≤ m → p ∣ f k) : p ∣ natSum m f := by
  induction m with
  | zero => exact h 0 (by omega)
  | succ k ih =>
    simp only [natSum]
    exact Nat.dvd_add (ih (fun j hj => h j (by omega))) (h (k + 1) (by omega))

private theorem binom_expansion (a : Nat) :
    ∀ n, (a + 1) ^ n = natSum n (fun k => binom n k * a ^ k)
  | 0 => rfl
  | n + 1 => by
    rw [Nat.pow_succ, binom_expansion a n, Nat.mul_add, Nat.mul_one, Nat.mul_comm _ a]
    rw [natSum_mul_left a n]
    have hshift :
        ∀ m, m ≤ n →
          natSum (m + 1) (fun k => binom (n + 1) k * a ^ k) =
            natSum m (fun k => a * (binom n k * a ^ k)) +
            natSum m (fun k => binom n k * a ^ k) +
            binom n (m + 1) * a ^ (m + 1) := by
      intro m
      induction m with
      | zero =>
        intro _
        simp only [natSum, binom, Nat.pow_zero, Nat.mul_one]
        have h1 : a ^ 1 = a := Nat.pow_one a
        rw [h1, Nat.add_mul, Nat.one_mul]
        omega
      | succ j ih =>
        intro hjn
        have ihj := ih (by omega)
        change natSum (j + 1) (fun k => binom (n + 1) k * a ^ k) +
            binom (n + 1) (j + 2) * a ^ (j + 2) = _
        rw [ihj]
        change _ = (natSum j (fun k => a * (binom n k * a ^ k)) +
              a * (binom n (j + 1) * a ^ (j + 1))) +
            (natSum j (fun k => binom n k * a ^ k) + binom n (j + 1) * a ^ (j + 1)) +
            binom n (j + 2) * a ^ (j + 2)
        have hstep : binom (n + 1) (j + 2) * a ^ (j + 2) =
            a * (binom n (j + 1) * a ^ (j + 1)) + binom n (j + 2) * a ^ (j + 2) := by
          simp only [binom]
          rw [Nat.add_mul, Nat.pow_succ]
          have : binom n (j + 1) * (a ^ (j + 1) * a) = a * (binom n (j + 1) * a ^ (j + 1)) := by
            ac_rfl
          rw [this]
        rw [hstep]
        omega
    have hmain := hshift n (by omega)
    rw [binom_gt_zero n (n + 1) (by omega), Nat.zero_mul, Nat.add_zero] at hmain
    exact hmain.symm

private theorem frobenius_step {p : Nat} (hp : IsPrime p) (a : Nat) :
    (a + 1) ^ p % p = (a ^ p + 1) % p := by
  have hp2 : 2 ≤ p := hp.1
  obtain ⟨m, hm⟩ : ∃ m, p = m + 2 := ⟨p - 2, by omega⟩
  rw [binom_expansion a p]
  have haux : ∀ t, natSum (t + 1) (fun k => binom p k * a ^ k) =
      1 + natSum t (fun j => binom p (j + 1) * a ^ (j + 1)) := by
    intro t
    induction t with
    | zero => simp [natSum, binom]
    | succ t' ih =>
      change natSum (t' + 1) (fun k => binom p k * a ^ k) + binom p (t' + 2) * a ^ (t' + 2) =
        1 + (natSum t' (fun j => binom p (j + 1) * a ^ (j + 1)) + binom p (t' + 2) * a ^ (t' + 2))
      rw [ih]
      omega
  have hsplit :
      natSum p (fun k => binom p k * a ^ k) =
        1 + natSum m (fun j => binom p (j + 1) * a ^ (j + 1)) + a ^ p := by
    conv => lhs; arg 1; rw [hm]
    change natSum (m + 1) (fun k => binom p k * a ^ k) + binom p (m + 2) * a ^ (m + 2) = _
    rw [haux m, ← hm, binom_self, Nat.one_mul]
  rw [hsplit]
  have hdvd_mid : p ∣ natSum m (fun j => binom p (j + 1) * a ^ (j + 1)) := by
    apply natSum_dvd
    intro j hj
    exact Nat.dvd_trans (prime_dvd_binom hp (by omega) (by omega)) (Nat.dvd_mul_right _ _)
  rcases hdvd_mid with ⟨q, hq⟩
  rw [hq]
  have hrearr : 1 + p * q + a ^ p = (a ^ p + 1) + p * q := by omega
  rw [hrearr, Nat.add_mul_mod_self_left]

/-- Fermat's Little Theorem (additive form): `a ^ p % p = a % p` for every prime `p`. -/
theorem fermat_little_add {p : Nat} (hp : IsPrime p) (a : Nat) :
    a ^ p % p = a % p := by
  induction a with
  | zero =>
    have hp1 : 0 < p := by have := hp.1; omega
    rw [Nat.zero_pow hp1]
  | succ k ih =>
    rw [frobenius_step hp k, Nat.add_mod, ih, ← Nat.add_mod]

/-- Fermat's Little Theorem (multiplicative form): `p ∤ a → a ^ (p - 1) % p = 1`. -/
theorem fermat_little {p a : Nat} (hp : IsPrime p) (hnd : ¬ (p ∣ a)) :
    a ^ (p - 1) % p = 1 := by
  have hp1 : 1 < p := hp.1
  have ha_pos : 0 < a := by
    cases a with
    | zero => exact absurd (Nat.dvd_zero p) hnd
    | succ _ => omega
  have hpow : a ^ p = a * a ^ (p - 1) := by
    have : p = (p - 1) + 1 := by omega
    conv => lhs; rw [this, Nat.pow_succ, Nat.mul_comm]
  have hfl := fermat_little_add hp a
  rw [hpow] at hfl
  have hpow_pos : 1 ≤ a ^ (p - 1) := Nat.pow_pos ha_pos
  have hge : a ≤ a * a ^ (p - 1) := Nat.le_mul_of_pos_right a hpow_pos
  have hdvd_diff : p ∣ a * a ^ (p - 1) - a := nat_dvd_sub_of_mod_eq hge hfl
  have hfac : a * a ^ (p - 1) - a = a * (a ^ (p - 1) - 1) := by
    rw [Nat.mul_sub_left_distrib, Nat.mul_one]
  rw [hfac] at hdvd_diff
  rcases prime_dvd_mul hp hdvd_diff with ha | hsub
  · exact absurd ha hnd
  · rcases hsub with ⟨k, hk⟩
    have hEq : a ^ (p - 1) = 1 + p * k := by omega
    rw [hEq, Nat.add_mul_mod_self_left, Nat.mod_eq_of_lt hp1]

private theorem exists_prime_dvd_le_sq {n : Nat} (hgt : 1 < n) (hnp : ¬ IsPrime n) :
    ∃ p, IsPrime p ∧ p ∣ n ∧ p * p ≤ n := by
  obtain ⟨p, ⟨hp1, hp_dvd⟩, hp_min⟩ :=
    leastNat (fun d => 1 < d ∧ d ∣ n) n ⟨hgt, Nat.dvd_refl n⟩
  have hp_prime : IsPrime p := by
    refine ⟨hp1, fun d hdvd => ?_⟩
    by_cases h1 : d = 1
    · exact Or.inl h1
    · right
      have hd_pos : 0 < d := Nat.pos_of_dvd_of_pos hdvd (by omega)
      have hle1 : d ≤ p := Nat.le_of_dvd (by omega) hdvd
      by_cases hlt : d < p
      · exact absurd ⟨by omega, Nat.dvd_trans hdvd hp_dvd⟩ (hp_min d hlt)
      · omega
  have hp_ne : p ≠ n := by
    intro hEq
    apply hnp
    refine ⟨hgt, fun d hdvd => ?_⟩
    by_cases h1 : d = 1
    · exact Or.inl h1
    · right
      have hd_pos : 0 < d := Nat.pos_of_dvd_of_pos hdvd (by omega)
      have hle1 : d ≤ n := Nat.le_of_dvd (by omega) hdvd
      by_cases hlt : d < n
      · rw [← hEq] at hlt
        exact absurd ⟨by omega, hdvd⟩ (hp_min d hlt)
      · omega
  have hmul : p * (n / p) = n := Nat.mul_div_cancel' hp_dvd
  have hq_gt1 : 1 < n / p := by
    cases hq : n / p with
    | zero => rw [hq, Nat.mul_zero] at hmul; omega
    | succ r =>
      cases r with
      | zero => rw [hq, Nat.mul_one] at hmul; exact absurd hmul hp_ne
      | succ _ => omega
  have hp_le_q : p ≤ n / p := by
    by_cases hlt : n / p < p
    · exact absurd ⟨hq_gt1, Nat.div_dvd_of_dvd hp_dvd⟩ (hp_min (n / p) hlt)
    · omega
  refine ⟨p, hp_prime, hp_dvd, ?_⟩
  calc p * p ≤ p * (n / p) := Nat.mul_le_mul_left p hp_le_q
  _ = n := hmul

/-- Product `∏ (q ^ e)` of a Pocklington prime-power factor list. -/
def prodPow : List (Nat × Nat) → Nat
  | [] => 1
  | (q, e) :: rest => q ^ e * prodPow rest

private theorem coprime_prodPow {w : Nat} :
    ∀ facs : List (Nat × Nat),
      (∀ q e, (q, e) ∈ facs → Nat.Coprime q w) →
      Nat.Coprime (prodPow facs) w
  | [], _ => Nat.coprime_one_left w
  | (q, e) :: rest, h => by
    simp only [prodPow]
    apply coprime_mul_left
    · exact coprime_pow_left (h q e (by simp))
    · exact coprime_prodPow rest (fun q' e' hm => h q' e' (by simp [hm]))

private theorem mod_eq_of_dvd_mod {x p n r : Nat} (hdvd : p ∣ n) (hmod : x % n = r) :
    x % p = r % p := by
  have h1 : x = n * (x / n) + r := by rw [← hmod]; exact (Nat.div_add_mod x n).symm
  rcases hdvd with ⟨t, rfl⟩
  rw [h1, Nat.mul_assoc, Nat.mul_add_mod]

/-- **Pocklington's Primality Theorem** (kernel-proved, zero Mathlib, zero `native_decide`):
    If `N > 1`, `N - 1 < 2^256`, `F * R = N - 1`, `N < F * F`, `F = prodPow facs`,
    `powMod a (N - 1) N = 1`, and for every `(q, e) ∈ facs`, `q` is prime and
    `gcd(powMod a ((N - 1) / q) N - 1, N) = 1` with `1 ≤ powMod a ((N - 1) / q) N`,
    then `N` is prime. -/
theorem pocklington_prime (N a F R : Nat) (facs : List (Nat × Nat))
    (hN1 : 1 < N)
    (hN_bound : N - 1 < 2 ^ 256)
    (hFR : F * R = N - 1)
    (hSq : N < F * F)
    (hFProd : prodPow facs = F)
    (hFermat : powMod a (N - 1) N = 1)
    (hFacs : ∀ q e, (q, e) ∈ facs →
      IsPrime q ∧
      1 ≤ powMod a ((N - 1) / q) N ∧
      Nat.gcd (powMod a ((N - 1) / q) N - 1) N = 1) :
    IsPrime N := by
  by_cases hPrime : IsPrime N
  · exact hPrime
  · exfalso
    obtain ⟨p, hp, hp_dvd, hp2_le⟩ := exists_prime_dvd_le_sq hN1 hPrime
    have hp1 : 1 < p := hp.1
    have hN0 : 0 < N := by omega
    have ha_pow_N : a ^ (N - 1) % N = 1 := by
      rw [← powMod_eq a (N - 1) N hN_bound hN0]; exact hFermat
    have ha_pow_p : a ^ (N - 1) % p = 1 := by
      have := mod_eq_of_dvd_mod hp_dvd ha_pow_N
      rw [Nat.mod_eq_of_lt hp1] at this
      exact this
    have hnd_a : ¬ (p ∣ a) := by
      intro hpa
      have h0 : a ^ (N - 1) % p = 0 := by
        have hpow_dvd : p ∣ a ^ (N - 1) := by
          have hsub : N - 1 = (N - 2) + 1 := by omega
          rw [hsub, Nat.pow_succ]
          exact Nat.dvd_trans hpa (Nat.dvd_mul_left a _)
        exact Nat.mod_eq_zero_of_dvd hpow_dvd
      omega
    obtain ⟨ord, ⟨hord_pos, hord_eq1⟩, hord_min⟩ :=
      leastNat (fun k => 0 < k ∧ a ^ k % p = 1) (p - 1) ⟨by omega, fermat_little hp hnd_a⟩
    have hord_dvd : ∀ m, a ^ m % p = 1 → ord ∣ m := by
      intro m hm
      have hdiv := Nat.div_add_mod m ord
      have hrem1 : a ^ (m % ord) % p = 1 := by
        have hpow_split : a ^ m = (a ^ ord) ^ (m / ord) * a ^ (m % ord) := by
          rw [← Nat.pow_mul, ← Nat.pow_add, hdiv]
        have hpow_q := pow_pow_mod_one hp1 hord_eq1 (m / ord)
        rw [hpow_split, Nat.mul_mod, hpow_q, Nat.one_mul, Nat.mod_mod] at hm
        exact hm
      have hmod0 : m % ord = 0 := by
        by_cases hne : m % ord = 0
        · exact hne
        · exfalso
          exact hord_min (m % ord) (Nat.mod_lt m hord_pos) ⟨by omega, hrem1⟩
      exact Nat.dvd_of_mod_eq_zero hmod0
    have hord_dvd_pm1 : ord ∣ p - 1 := hord_dvd (p - 1) (fermat_little hp hnd_a)
    have hord_dvd_Nm1 : ord ∣ N - 1 := hord_dvd (N - 1) ha_pow_p
    rcases hord_dvd_Nm1 with ⟨w, hw⟩
    have hcop_Fw : Nat.Coprime F w := by
      rw [← hFProd]
      apply coprime_prodPow
      intro q e hmem
      obtain ⟨hq_prime, hpm_ge1, hgcd1⟩ := hFacs q e hmem
      apply prime_coprime_of_not_dvd hq_prime
      intro hqw
      rcases hqw with ⟨w', rfl⟩
      have hq_pos : 0 < q := by have := hq_prime.1; omega
      have hdiv_q : (N - 1) / q = ord * w' := by
        have hrearr : N - 1 = (ord * w') * q := by rw [hw]; ac_rfl
        rw [hrearr, Nat.mul_div_cancel _ hq_pos]
      have hpow_q1 : a ^ ((N - 1) / q) % p = 1 := by
        rw [hdiv_q, Nat.pow_mul]
        exact pow_pow_mod_one hp1 hord_eq1 w'
      have hlt_q : (N - 1) / q < 2 ^ 256 := Nat.lt_of_le_of_lt (Nat.div_le_self _ _) hN_bound
      have hpm_eq : powMod a ((N - 1) / q) N = a ^ ((N - 1) / q) % N :=
        powMod_eq a ((N - 1) / q) N hlt_q hN0
      have hpm_mod_p : powMod a ((N - 1) / q) N % p = 1 := by
        rw [hpm_eq]
        have h1 := mod_eq_of_dvd_mod hp_dvd (rfl : a ^ ((N - 1) / q) % N = a ^ ((N - 1) / q) % N)
        rw [← h1, hpow_q1]
      have hp_dvd_sub : p ∣ powMod a ((N - 1) / q) N - 1 := by
        have h1 : 1 % p = 1 := Nat.mod_eq_of_lt hp1
        exact nat_dvd_sub_of_mod_eq hpm_ge1 (by rw [hpm_mod_p, h1])
      have hp_dvd_gcd : p ∣ Nat.gcd (powMod a ((N - 1) / q) N - 1) N :=
        Nat.dvd_gcd hp_dvd_sub hp_dvd
      rw [hgcd1] at hp_dvd_gcd
      have : p ≤ 1 := Nat.le_of_dvd (by omega) hp_dvd_gcd
      omega
    have hF_dvd_Nm1 : F ∣ N - 1 := ⟨R, hFR.symm⟩
    rw [hw] at hF_dvd_Nm1
    have hF_dvd_ord : F ∣ ord := hcop_Fw.dvd_of_dvd_mul_right hF_dvd_Nm1
    have hF_dvd_pm1 : F ∣ p - 1 := Nat.dvd_trans hF_dvd_ord hord_dvd_pm1
    have hF_le_pm1 : F ≤ p - 1 := Nat.le_of_dvd (by omega) hF_dvd_pm1
    have hF_lt_p : F < p := by omega
    have hF2_lt_p2 : F * F < p * p := Nat.mul_lt_mul_of_lt_of_lt hF_lt_p hF_lt_p
    omega

/-- Decidable Pocklington check helper so each certificate node closes cleanly. -/
private def pockCheckList (N a : Nat) : List (Nat × Nat) → Bool
  | [] => true
  | (q, _) :: rest =>
    let r := powMod a ((N - 1) / q) N
    decide (1 ≤ r) && decide (Nat.gcd (r - 1) N = 1) && pockCheckList N a rest

private theorem pockCheckList_sound {N a : Nat} :
    ∀ facs : List (Nat × Nat),
      pockCheckList N a facs = true →
      ∀ q e, (q, e) ∈ facs →
        1 ≤ powMod a ((N - 1) / q) N ∧ Nat.gcd (powMod a ((N - 1) / q) N - 1) N = 1
  | [], _, _, _, h => by simp at h
  | (q0, e0) :: rest, hchk, q, e, hmem => by
    simp only [pockCheckList, Bool.and_eq_true, decide_eq_true_eq] at hchk
    simp only [List.mem_cons, Prod.mk.injEq] at hmem
    rcases hmem with ⟨rfl, rfl⟩ | hrest
    · exact hchk.1
    · exact pockCheckList_sound rest hchk.2 q e hrest

private theorem prime_by_pock1 (N a q e R : Nat)
    (hq : IsPrime q)
    (hchk : decide (1 < N) && decide (N - 1 < 2 ^ 256) &&
            decide (q ^ e * R = N - 1) && decide (N < q ^ e * q ^ e) &&
            decide (powMod a (N - 1) N = 1) &&
            pockCheckList N a [(q, e)] = true) :
    IsPrime N := by
  simp only [Bool.and_eq_true, decide_eq_true_eq] at hchk
  rcases hchk with ⟨⟨⟨⟨⟨h1, h2⟩, h3⟩, h4⟩, h5⟩, h6⟩
  apply pocklington_prime N a (q ^ e) R [(q, e)] h1 h2 h3 h4 (by simp [prodPow]) h5
  intro q' e' hm
  have hpair := pockCheckList_sound [(q, e)] h6 q' e' hm
  simp only [List.mem_cons, List.not_mem_nil, or_false, Prod.mk.injEq] at hm
  rcases hm with ⟨rfl, rfl⟩
  exact ⟨hq, hpair.1, hpair.2⟩

private theorem prime_by_pock2 (N a q1 e1 q2 e2 R : Nat)
    (hq1 : IsPrime q1) (hq2 : IsPrime q2)
    (hchk : decide (1 < N) && decide (N - 1 < 2 ^ 256) &&
            decide ((q1 ^ e1 * q2 ^ e2) * R = N - 1) &&
            decide (N < (q1 ^ e1 * q2 ^ e2) * (q1 ^ e1 * q2 ^ e2)) &&
            decide (powMod a (N - 1) N = 1) &&
            pockCheckList N a [(q1, e1), (q2, e2)] = true) :
    IsPrime N := by
  simp only [Bool.and_eq_true, decide_eq_true_eq] at hchk
  rcases hchk with ⟨⟨⟨⟨⟨h1, h2⟩, h3⟩, h4⟩, h5⟩, h6⟩
  apply pocklington_prime N a (q1 ^ e1 * q2 ^ e2) R [(q1, e1), (q2, e2)] h1 h2 h3 h4
    (by simp [prodPow]) h5
  intro q' e' hm
  have hpair := pockCheckList_sound [(q1, e1), (q2, e2)] h6 q' e' hm
  simp only [List.mem_cons, List.not_mem_nil, or_false, Prod.mk.injEq] at hm
  rcases hm with ⟨rfl, rfl⟩ | ⟨rfl, rfl⟩
  · exact ⟨hq1, hpair.1, hpair.2⟩
  · exact ⟨hq2, hpair.1, hpair.2⟩

private theorem prime_by_pock3 (N a q1 e1 q2 e2 q3 e3 R : Nat)
    (hq1 : IsPrime q1) (hq2 : IsPrime q2) (hq3 : IsPrime q3)
    (hchk : decide (1 < N) && decide (N - 1 < 2 ^ 256) &&
            decide ((q1 ^ e1 * (q2 ^ e2 * q3 ^ e3)) * R = N - 1) &&
            decide (N < (q1 ^ e1 * (q2 ^ e2 * q3 ^ e3)) * (q1 ^ e1 * (q2 ^ e2 * q3 ^ e3))) &&
            decide (powMod a (N - 1) N = 1) &&
            pockCheckList N a [(q1, e1), (q2, e2), (q3, e3)] = true) :
    IsPrime N := by
  simp only [Bool.and_eq_true, decide_eq_true_eq] at hchk
  rcases hchk with ⟨⟨⟨⟨⟨h1, h2⟩, h3⟩, h4⟩, h5⟩, h6⟩
  apply pocklington_prime N a (q1 ^ e1 * (q2 ^ e2 * q3 ^ e3)) R
    [(q1, e1), (q2, e2), (q3, e3)] h1 h2 h3 h4 (by simp [prodPow]) h5
  intro q' e' hm
  have hpair := pockCheckList_sound [(q1, e1), (q2, e2), (q3, e3)] h6 q' e' hm
  simp only [List.mem_cons, List.not_mem_nil, or_false, Prod.mk.injEq] at hm
  rcases hm with ⟨rfl, rfl⟩ | ⟨rfl, rfl⟩ | ⟨rfl, rfl⟩
  · exact ⟨hq1, hpair.1, hpair.2⟩
  · exact ⟨hq2, hpair.1, hpair.2⟩
  · exact ⟨hq3, hpair.1, hpair.2⟩

section PocklingtonCertificates
set_option maxRecDepth 4096

-- Small leaf primes (< 5000), checked directly by trial division in the kernel.
private theorem p_5    : IsPrime 5    := small_prime_of_check 5    5  (by decide) rfl
private theorem p_7    : IsPrime 7    := small_prime_of_check 7    5  (by decide) rfl
private theorem p_19   : IsPrime 19   := small_prime_of_check 19   6  (by decide) rfl
private theorem p_29   : IsPrime 29   := small_prime_of_check 29   8  (by decide) rfl
private theorem p_41   : IsPrime 41   := small_prime_of_check 41   9  (by decide) rfl
private theorem p_43   : IsPrime 43   := small_prime_of_check 43   9  (by decide) rfl
private theorem p_53   : IsPrime 53   := small_prime_of_check 53   10 (by decide) rfl
private theorem p_101  : IsPrime 101  := small_prime_of_check 101  12 (by decide) rfl
private theorem p_113  : IsPrime 113  := small_prime_of_check 113  13 (by decide) rfl
private theorem p_197  : IsPrime 197  := small_prime_of_check 197  17 (by decide) rfl
private theorem p_239  : IsPrime 239  := small_prime_of_check 239  18 (by decide) rfl
private theorem p_313  : IsPrime 313  := small_prime_of_check 313  20 (by decide) rfl
private theorem p_337  : IsPrime 337  := small_prime_of_check 337  21 (by decide) rfl
private theorem p_419  : IsPrime 419  := small_prime_of_check 419  23 (by decide) rfl
private theorem p_1409 : IsPrime 1409 := small_prime_of_check 1409 40 (by decide) rfl
private theorem p_1871 : IsPrime 1871 := small_prime_of_check 1871 46 (by decide) rfl
private theorem p_3023 : IsPrime 3023 := small_prime_of_check 3023 58 (by decide) rfl
private theorem p_3677 : IsPrime 3677 := small_prime_of_check 3677 64 (by decide) rfl
private theorem p_4349 : IsPrime 4349 := small_prime_of_check 4349 70 (by decide) rfl

-- Certificate chain 1: `secp256k1` field prime `p`.
private theorem p_secpP_1 : IsPrime 107590001 :=
  prime_by_pock3 107590001 2 53 1 29 1 7 1 10000 p_53 p_29 p_7 rfl
private theorem p_secpP_2 : IsPrime 20113 :=
  prime_by_pock1 20113 2 419 1 48 p_419 rfl
private theorem p_secpP_3 : IsPrime 1206781 :=
  prime_by_pock1 1206781 2 20113 1 60 p_secpP_2 rfl
private theorem p_secpP_4 : IsPrime 7240687 :=
  prime_by_pock1 7240687 2 1206781 1 6 p_secpP_3 rfl
private theorem p_secpP_5 : IsPrime 96557 :=
  prime_by_pock2 96557 2 239 1 101 1 4 p_239 p_101 rfl
private theorem p_secpP_6 : IsPrime 255515944373312847190720520512484175977 :=
  prime_by_pock3 255515944373312847190720520512484175977 2
    107590001 1 7240687 1 96557 1 3396898387916374264 p_secpP_1 p_secpP_4 p_secpP_5 rfl
private theorem p_secpP_7 :
    IsPrime 205115282021455665897114700593932402728804164701536103180137503955397371 :=
  prime_by_pock1 205115282021455665897114700593932402728804164701536103180137503955397371 2
    255515944373312847190720520512484175977 1 802749442992798076634733441528810 p_secpP_6 rfl

/-- Kernel-checked primality of `secp256k1` base prime `p`. -/
theorem secp256k1P_prime : IsPrime (standardModulus .secp256k1P) :=
  prime_by_pock1 (standardModulus .secp256k1P) 2
    205115282021455665897114700593932402728804164701536103180137503955397371 1 564522
    p_secpP_7 rfl

-- Certificate chain 2: `secp256k1` scalar order `n`.
private theorem p_secpN_1 : IsPrime 1627771 :=
  prime_by_pock1 1627771 2 1871 1 870 p_1871 rfl
private theorem p_secpN_2 : IsPrime 297159362677 :=
  prime_by_pock1 297159362677 2 1627771 1 182556 p_secpN_1 rfl
private theorem p_secpN_3 : IsPrime 28181 :=
  prime_by_pock1 28181 2 1409 1 20 p_1409 rfl
private theorem p_secpN_4 : IsPrime 545358713 :=
  prime_by_pock1 545358713 2 28181 1 19352 p_secpN_3 rfl
private theorem p_secpN_5 : IsPrime 29047611873442575647497758179 :=
  prime_by_pock2 29047611873442575647497758179 2
    297159362677 1 545358713 1 179241578 p_secpN_2 p_secpN_4 rfl
private theorem p_secpN_6 : IsPrime 341948486974166000522343609283189 :=
  prime_by_pock1 341948486974166000522343609283189 2
    29047611873442575647497758179 1 11772 p_secpN_5 rfl
private theorem p_secpN_7 : IsPrime 9349 :=
  prime_by_pock2 9349 2 41 1 19 1 12 p_41 p_19 rfl
private theorem p_secpN_8 : IsPrime 44706919 :=
  prime_by_pock1 44706919 2 9349 1 4782 p_secpN_7 rfl
private theorem p_secpN_9 : IsPrime 120233 :=
  prime_by_pock2 120233 2 113 1 19 1 56 p_113 p_19 rfl
private theorem p_secpN_10 : IsPrime 174723607534414371449 :=
  prime_by_pock2 174723607534414371449 2
    44706919 1 120233 1 32505224 p_secpN_8 p_secpN_9 rfl

/-- Kernel-checked primality of `secp256k1` scalar order `n`. -/
theorem secp256k1N_prime : IsPrime (standardModulus .secp256k1N) :=
  prime_by_pock2 (standardModulus .secp256k1N) 2
    341948486974166000522343609283189 1 174723607534414371449 1 1938057310625759192294976
    p_secpN_6 p_secpN_10 rfl

-- Certificate chain 3: `P-256` field prime `p`.
private theorem p_p256P_1 : IsPrime 704251 :=
  prime_by_pock2 704251 2 313 1 5 3 18 p_313 p_5 rfl
private theorem p_p256P_2 : IsPrime 78283 :=
  prime_by_pock1 78283 2 4349 1 18 p_4349 rfl
private theorem p_p256P_3 : IsPrime 46076956964474543 :=
  prime_by_pock2 46076956964474543 2 704251 1 78283 1 835774 p_p256P_1 p_p256P_2 rfl
private theorem p_p256P_4 : IsPrime 66417393611 :=
  prime_by_pock2 66417393611 2 3677 1 197 1 91690 p_3677 p_197 rfl
private theorem p_p256P_5 : IsPrime 11290956913871 :=
  prime_by_pock1 11290956913871 2 66417393611 1 170 p_p256P_4 rfl
private theorem p_p256P_6 : IsPrime 774023187263532362759620327192479577272145303 :=
  prime_by_pock2 774023187263532362759620327192479577272145303 2
    46076956964474543 1 11290956913871 1 1487782449629334 p_p256P_3 p_p256P_5 rfl
private theorem p_p256P_7 : IsPrime 835945042244614951780389953367877943453916927241 :=
  prime_by_pock1 835945042244614951780389953367877943453916927241 2
    774023187263532362759620327192479577272145303 1 1080 p_p256P_6 rfl

/-- Kernel-checked primality of `P-256` base prime `p`. -/
theorem p256P_prime : IsPrime (standardModulus .p256P) :=
  prime_by_pock1 (standardModulus .p256P) 2
    835945042244614951780389953367877943453916927241 1 138516389665330497628477975950
    p_p256P_7 rfl

-- Certificate chain 4: `P-256` scalar order `n`.
private theorem p_p256N_1 : IsPrime 155317 :=
  prime_by_pock1 155317 2 43 2 84 p_43 rfl
private theorem p_p256N_2 : IsPrime 191039911 :=
  prime_by_pock1 191039911 2 155317 1 1230 p_p256N_1 rfl
private theorem p_p256N_3 : IsPrime 208150935158385979 :=
  prime_by_pock2 208150935158385979 2 191039911 1 3023 1 360426 p_p256N_2 p_3023 rfl
private theorem p_p256N_4 : IsPrime 2624747550333869278416773953 :=
  prime_by_pock1 2624747550333869278416773953 2 208150935158385979 1 12609828288 p_p256N_3 rfl
private theorem p_p256N_5 : IsPrime 104471 :=
  prime_by_pock1 104471 2 337 1 310 p_337 rfl
private theorem p_p256N_6 : IsPrime 3969899 :=
  prime_by_pock1 3969899 2 104471 1 38 p_p256N_5 rfl
private theorem p_p256N_7 : IsPrime 1002328039319 :=
  prime_by_pock1 1002328039319 2 3969899 1 252482 p_p256N_6 rfl

/-- Kernel-checked primality of `P-256` scalar order `n`. -/
theorem p256N_prime : IsPrime (standardModulus .p256N) :=
  prime_by_pock2 (standardModulus .p256N) 2
    2624747550333869278416773953 1 1002328039319 1 44013050614219118277426053354358264624
    p_p256N_4 p_p256N_7 rfl

end PocklingtonCertificates

/-- Unified kernel-checked primality across all four pinned SafeGCD30 moduli. -/
theorem standardModulus_prime (c : SafeGcdModulus) : IsPrime (standardModulus c) := by
  cases c with
  | secp256k1P => exact secp256k1P_prime
  | secp256k1N => exact secp256k1N_prime
  | p256P      => exact p256P_prime
  | p256N      => exact p256N_prime

/-- Every canonical nonzero `0 < a < m` is coprime to `m` for all four pinned moduli. -/
theorem standardModulus_coprime (c : SafeGcdModulus) (a : Nat)
    (hPos : 0 < a) (hLt : a < standardModulus c) :
    Nat.gcd (standardModulus c) a = 1 := by
  have hp := standardModulus_prime c
  apply prime_coprime_of_not_dvd hp
  intro hdvd
  have hle := Nat.le_of_dvd hPos hdvd
  omega

/-! ==========================================================================
    Section 3: Half-Delta 30-Step Recurrence & `SFC-017` (`SafeGcdBlockRefinement`)
    ========================================================================== -/

/-- Helper: integer divisibility from equal Euclidean remainders (`a % m = b % m → m ∣ a - b`). -/
private theorem int_dvd_sub_of_emod_eq {a b m : Int} (h : a % m = b % m) : m ∣ a - b := by
  have ha := Int.mul_ediv_add_emod a m
  have hb := Int.mul_ediv_add_emod b m
  refine ⟨a / m - b / m, ?_⟩
  rw [Int.mul_sub]
  omega

/-- 2x2 integer transition matrix `T = [[u, v], [q, r]]`. -/
structure Mat2 where
  u : Int
  v : Int
  q : Int
  r : Int
  deriving DecidableEq, Repr

def Mat2.id : Mat2 := { u := 1, v := 0, q := 0, r := 1 }

def Mat2.det (T : Mat2) : Int := T.u * T.r - T.v * T.q

def Mat2.row1Norm (T : Mat2) : Int := (T.u.natAbs : Int) + (T.v.natAbs : Int)

def Mat2.row2Norm (T : Mat2) : Int := (T.q.natAbs : Int) + (T.r.natAbs : Int)

/-- Single integer half-delta divstep matching `safegcd30.mbt:664-679` and `design.md:155`. -/
def divstepFG (zeta f g : Int) : Int × Int × Int :=
  if g % 2 = 1 then
    if zeta < 0 then
      (-zeta - 2, g, (g - f) / 2)
    else
      (zeta - 1, f, (g + f) / 2)
  else
    (zeta - 1, f, g / 2)

/-- Exact single step transition-matrix update matching `safegcd30.mbt:664-679`. -/
def divstepMatExact (zeta g : Int) (T : Mat2) : Mat2 :=
  if g % 2 = 1 then
    if zeta < 0 then
      { u := 2 * T.q, v := 2 * T.r, q := T.q - T.u, r := T.r - T.v }
    else
      { u := 2 * T.u, v := 2 * T.v, q := T.q + T.u, r := T.r + T.v }
  else
    { u := 2 * T.u, v := 2 * T.v, q := T.q, r := T.r }

/-- Source-ordered inner step operating on low-word projections `(fl, gl)` matching
    `safegcd30.mbt:664-679` line-by-line. -/
def innerStepExact (zeta fl gl : Int) (T : Mat2) : (Int × Int × Int) × Mat2 :=
  let b := gl % 2
  let x := if zeta < 0 then -fl else fl
  let y := if zeta < 0 then -T.u else T.u
  let z := if zeta < 0 then -T.v else T.v
  let gl1 := if b = 1 then gl + x else gl
  let q1 := if b = 1 then T.q + y else T.q
  let r1 := if b = 1 then T.r + z else T.r
  let cm := zeta < 0 ∧ b = 1
  let zeta' := if cm then -zeta - 2 else zeta - 1
  let fl' := if cm then fl + gl1 else fl
  let u1 := if cm then T.u + q1 else T.u
  let v1 := if cm then T.v + r1 else T.v
  let gl' := gl1 / 2
  let u' := 2 * u1
  let v' := 2 * v1
  ((zeta', fl', gl'), { u := u', v := v', q := q1, r := r1 })

/-- Equivalence between source-ordered `innerStepExact` (`safegcd30.mbt:664-679`) and
    `(divstepFG, divstepMatExact)`. -/
theorem innerStepExact_eq (zeta f g : Int) (T : Mat2) :
    innerStepExact zeta f g T = (divstepFG zeta f g, divstepMatExact zeta g T) := by
  unfold innerStepExact divstepFG divstepMatExact
  have hmod : g % 2 = 0 ∨ g % 2 = 1 := by omega
  rcases hmod with h0 | h1
  · simp [h0]
  · by_cases hz : zeta < 0
    · simp only [h1, hz, ↓reduceIte, and_self]
      have hgl : g + -f = g - f := by omega
      have hfl : f + (g + -f) = g := by omega
      have hq : T.q + -T.u = T.q - T.u := by omega
      have hr : T.r + -T.v = T.r - T.v := by omega
      have hu : T.u + (T.q + -T.u) = T.q := by omega
      have hv : T.v + (T.r + -T.v) = T.r := by omega
      rw [hfl, hgl, hu, hv, hq, hr]
    · simp [h1, hz]

/-- Tail-recursive `j`-step joint iteration with flat scalar arguments so Lean's kernel
    evaluates each 30-step block with zero tuple/call-by-name duplication. -/
def divstepIterAux : Nat → Int → Int → Int → Int → Int → Int → Int → (Int × Int × Int) × Mat2
  | 0, zeta, f, g, u, v, q, r => ((zeta, f, g), { u, v, q, r })
  | j + 1, zeta, f, g, u, v, q, r =>
    if g % 2 = 1 then
      if zeta < 0 then
        divstepIterAux j (-zeta - 2) g ((g - f) / 2) (2 * q) (2 * r) (q - u) (r - v)
      else
        divstepIterAux j (zeta - 1) f ((g + f) / 2) (2 * u) (2 * v) (q + u) (r + v)
    else
      divstepIterAux j (zeta - 1) f (g / 2) (2 * u) (2 * v) q r

def divstepIter (j : Nat) (zeta f g : Int) : (Int × Int × Int) × Mat2 :=
  divstepIterAux j zeta f g 1 0 0 1

/-- Low-limb congruence preservation: running `divstepFG` on `fl ≡ f (mod 2^(k+1))` and
    `gl ≡ g (mod 2^(k+1))` preserves `fl' ≡ f' (mod 2^k)`, `gl' ≡ g' (mod 2^k)`, identical
    `zeta'`, and identical transition matrix `T'`. -/
theorem divstep_lowbit_congruence (k : Nat) (zeta f g fl gl : Int) (T : Mat2)
    (hf : fl % (2 ^ (k + 1)) = f % (2 ^ (k + 1)))
    (hg : gl % (2 ^ (k + 1)) = g % (2 ^ (k + 1))) :
    let r1 := divstepFG zeta f g
    let r2 := divstepFG zeta fl gl
    r2.1 = r1.1 ∧
    r2.2.1 % (2 ^ k) = r1.2.1 % (2 ^ k) ∧
    r2.2.2 % (2 ^ k) = r1.2.2 % (2 ^ k) ∧
    divstepMatExact zeta gl T = divstepMatExact zeta g T := by
  have h2pow : (2 : Int) ^ (k + 1) = 2 * (2 : Int) ^ k := by
    rw [Int.pow_succ, Int.mul_comm]
  have hdvd_f : (2 : Int) ^ (k + 1) ∣ fl - f := int_dvd_sub_of_emod_eq hf
  have hdvd_g : (2 : Int) ^ (k + 1) ∣ gl - g := int_dvd_sub_of_emod_eq hg
  have h2dvd_g : (2 : Int) ∣ gl - g := Int.dvd_trans ⟨(2 : Int) ^ k, h2pow⟩ hdvd_g
  have hg_par : gl % 2 = g % 2 :=
    Int.emod_eq_emod_iff_emod_sub_eq_zero.mpr (Int.emod_eq_zero_of_dvd h2dvd_g)
  have hdvd_fk : (2 : Int) ^ k ∣ fl - f :=
    Int.dvd_trans ⟨2, by rw [h2pow, Int.mul_comm]⟩ hdvd_f
  have hdvd_gk : (2 : Int) ^ k ∣ gl - g :=
    Int.dvd_trans ⟨2, by rw [h2pow, Int.mul_comm]⟩ hdvd_g
  have hdiv2_cong : ∀ x y : Int, (2 : Int) ^ (k + 1) ∣ x - y →
      (x / 2) % (2 ^ k) = (y / 2) % (2 ^ k) := by
    intro x y ⟨q, hq⟩
    have hx : x = y + 2 * ((2 : Int) ^ k * q) := by
      have : x - y = 2 * ((2 : Int) ^ k * q) := by rw [hq, h2pow]; ac_rfl
      omega
    have hdiv : x / 2 = y / 2 + (2 : Int) ^ k * q := by
      rw [hx, Int.add_mul_ediv_left _ _ (by omega)]
    rw [hdiv, Int.add_mul_emod_self_left]
  unfold divstepFG divstepMatExact
  rw [hg_par]
  by_cases hg1 : g % 2 = 1
  · simp only [hg1, ↓reduceIte]
    by_cases hz : zeta < 0
    · simp only [hz, ↓reduceIte]
      refine ⟨trivial, Int.emod_eq_emod_iff_emod_sub_eq_zero.mpr (Int.emod_eq_zero_of_dvd hdvd_gk),
        ?_, trivial⟩
      apply hdiv2_cong
      have hsub : (gl - fl) - (g - f) = (gl - g) - (fl - f) := by omega
      rw [hsub]
      exact Int.dvd_sub hdvd_g hdvd_f
    · simp only [hz, ↓reduceIte]
      refine ⟨trivial, Int.emod_eq_emod_iff_emod_sub_eq_zero.mpr (Int.emod_eq_zero_of_dvd hdvd_fk),
        ?_, trivial⟩
      apply hdiv2_cong
      have hadd : (gl + fl) - (g + f) = (gl - g) + (fl - f) := by omega
      rw [hadd]
      exact Int.dvd_add hdvd_g hdvd_f
  · simp only [hg1, ↓reduceIte]
    exact ⟨trivial, Int.emod_eq_emod_iff_emod_sub_eq_zero.mpr (Int.emod_eq_zero_of_dvd hdvd_fk),
      hdiv2_cong gl g hdvd_g, trivial⟩

/-- Helper lemma: dividing an even natural by 2 preserves `gcd` with any odd natural. -/
private theorem nat_gcd_div2_of_odd {f g : Nat} (hf : f % 2 = 1) (hg : g % 2 = 0) :
    Nat.gcd f (g / 2) = Nat.gcd f g := by
  have hg2 : g = 2 * (g / 2) := by omega
  have hcop : Nat.Coprime 2 f := by
    unfold Nat.Coprime
    have hle : Nat.gcd 2 f ≤ 2 := Nat.le_of_dvd (by omega) (Nat.gcd_dvd_left 2 f)
    have hne0 : Nat.gcd 2 f ≠ 0 := by
      intro h0
      have : 2 = 0 := (Nat.gcd_eq_zero_iff.mp h0).1
      omega
    have hne2 : Nat.gcd 2 f ≠ 2 := by
      intro h2
      have h2f : 2 ∣ f := h2 ▸ Nat.gcd_dvd_right 2 f
      omega
    omega
  rw [Nat.gcd_comm f (g / 2), Nat.gcd_comm f g]
  conv => rhs; rw [hg2]
  exact (hcop.gcd_mul_left_cancel (g / 2)).symm

private theorem int_ediv_two_natAbs {x : Int} (heven : x % 2 = 0) :
    (x / 2).natAbs = x.natAbs / 2 := by
  omega

/-- Exact integer `gcd(|f|, |g|)` preservation across one half-delta divstep when `f` is odd. -/
private theorem divstepFG_gcd_preserved (zeta f g : Int) (hf : f % 2 = 1) :
    let r := divstepFG zeta f g
    Nat.gcd r.2.1.natAbs r.2.2.natAbs = Nat.gcd f.natAbs g.natAbs := by
  have hf_nat : f.natAbs % 2 = 1 := by omega
  unfold divstepFG
  by_cases hg1 : g % 2 = 1
  · simp only [hg1, ↓reduceIte]
    by_cases hz : zeta < 0
    · simp only [hz, ↓reduceIte]
      have hg_nat : g.natAbs % 2 = 1 := by omega
      have hdiff_even_int : (g - f) % 2 = 0 := by omega
      have hdiff_even : (g - f).natAbs % 2 = 0 := by omega
      rw [int_ediv_two_natAbs hdiff_even_int, nat_gcd_div2_of_odd hg_nat hdiff_even]
      apply Nat.dvd_antisymm
      · apply Nat.dvd_gcd
        · have hd1 : (Nat.gcd g.natAbs (g - f).natAbs : Int) ∣ g :=
            Int.ofNat_dvd_left.mpr (Nat.gcd_dvd_left _ _)
          have hd2 : (Nat.gcd g.natAbs (g - f).natAbs : Int) ∣ g - f :=
            Int.ofNat_dvd_left.mpr (Nat.gcd_dvd_right _ _)
          have hsub := Int.dvd_sub hd1 hd2
          have hfeq : g - (g - f) = f := by omega
          rw [hfeq] at hsub
          exact Int.ofNat_dvd_left.mp hsub
        · exact Nat.gcd_dvd_left _ _
      · apply Nat.dvd_gcd
        · exact Nat.gcd_dvd_right _ _
        · have hd1 : (Nat.gcd f.natAbs g.natAbs : Int) ∣ f :=
            Int.ofNat_dvd_left.mpr (Nat.gcd_dvd_left _ _)
          have hd2 : (Nat.gcd f.natAbs g.natAbs : Int) ∣ g :=
            Int.ofNat_dvd_left.mpr (Nat.gcd_dvd_right _ _)
          exact Int.ofNat_dvd_left.mp (Int.dvd_sub hd2 hd1)
    · simp only [hz, ↓reduceIte]
      have hsum_even_int : (g + f) % 2 = 0 := by omega
      have hsum_even : (g + f).natAbs % 2 = 0 := by omega
      rw [int_ediv_two_natAbs hsum_even_int, nat_gcd_div2_of_odd hf_nat hsum_even]
      apply Nat.dvd_antisymm
      · apply Nat.dvd_gcd
        · exact Nat.gcd_dvd_left _ _
        · have hd1 : (Nat.gcd f.natAbs (g + f).natAbs : Int) ∣ f :=
            Int.ofNat_dvd_left.mpr (Nat.gcd_dvd_left _ _)
          have hd2 : (Nat.gcd f.natAbs (g + f).natAbs : Int) ∣ g + f :=
            Int.ofNat_dvd_left.mpr (Nat.gcd_dvd_right _ _)
          have hsub := Int.dvd_sub hd2 hd1
          have hgeq : (g + f) - f = g := by omega
          rw [hgeq] at hsub
          exact Int.ofNat_dvd_left.mp hsub
      · apply Nat.dvd_gcd
        · exact Nat.gcd_dvd_left _ _
        · have hd1 : (Nat.gcd f.natAbs g.natAbs : Int) ∣ f :=
            Int.ofNat_dvd_left.mpr (Nat.gcd_dvd_left _ _)
          have hd2 : (Nat.gcd f.natAbs g.natAbs : Int) ∣ g :=
            Int.ofNat_dvd_left.mpr (Nat.gcd_dvd_right _ _)
          exact Int.ofNat_dvd_left.mp (Int.dvd_add hd2 hd1)
  · simp only [hg1, ↓reduceIte]
    have hg_even_int : g % 2 = 0 := by omega
    have hg_even : g.natAbs % 2 = 0 := by omega
    rw [int_ediv_two_natAbs hg_even_int, nat_gcd_div2_of_odd hf_nat hg_even]

-- Tiny isolated ring identities so `divstepIterAux_invariants` checks in < 0.05s!
private theorem det_swap_id (u v q r : Int) :
    (2 * q) * (r - v) - (2 * r) * (q - u) = 2 * (u * r - v * q) := by grind

private theorem det_add_id (u v q r : Int) :
    (2 * u) * (r + v) - (2 * v) * (q + u) = 2 * (u * r - v * q) := by grind

private theorem det_even_id (u v q r : Int) :
    (2 * u) * r - (2 * v) * q = 2 * (u * r - v * q) := by grind

private theorem lin_sub_id (u v q r f0 g0 : Int) :
    (q - u) * f0 + (r - v) * g0 = (q * f0 + r * g0) - (u * f0 + v * g0) := by grind

private theorem lin_add_id (u v q r f0 g0 : Int) :
    (q + u) * f0 + (r + v) * g0 = (q * f0 + r * g0) + (u * f0 + v * g0) := by grind

private theorem mul2_lin_id (a b f0 g0 : Int) :
    (2 * a) * f0 + (2 * b) * g0 = 2 * (a * f0 + b * g0) := by grind

private theorem abs_avg_sub_le (f g M : Int)
    (hf : (f.natAbs : Int) ≤ M) (hg : (g.natAbs : Int) ≤ M) :
    (((g - f) / 2).natAbs : Int) ≤ M := by omega

private theorem abs_avg_add_le (f g M : Int)
    (hf : (f.natAbs : Int) ≤ M) (hg : (g.natAbs : Int) ≤ M) :
    (((g + f) / 2).natAbs : Int) ≤ M := by omega

private theorem abs_half_le (g M : Int) (hg : (g.natAbs : Int) ≤ M) :
    ((g / 2).natAbs : Int) ≤ M := by omega

private theorem row_dbl_le (a b p : Int) (h : (a.natAbs : Int) + (b.natAbs : Int) ≤ p) :
    ((2 * a).natAbs : Int) + ((2 * b).natAbs : Int) ≤ 2 * p := by omega

private theorem row_sub_le (a b c d p : Int)
    (h1 : (a.natAbs : Int) + (b.natAbs : Int) ≤ p)
    (h2 : (c.natAbs : Int) + (d.natAbs : Int) ≤ p) :
    ((c - a).natAbs : Int) + ((d - b).natAbs : Int) ≤ 2 * p := by omega

private theorem row_add_le (a b c d p : Int)
    (h1 : (a.natAbs : Int) + (b.natAbs : Int) ≤ p)
    (h2 : (c.natAbs : Int) + (d.natAbs : Int) ≤ p) :
    ((c + a).natAbs : Int) + ((d + b).natAbs : Int) ≤ 2 * p := by omega

private theorem row_keep_le (c d p : Int) (hp : 0 ≤ p)
    (h2 : (c.natAbs : Int) + (d.natAbs : Int) ≤ p) :
    (c.natAbs : Int) + (d.natAbs : Int) ≤ 2 * p := by omega

private theorem zeta_swap_le (zeta zeta0 : Int) (k : Nat)
    (hz : zeta < 0) (h : (zeta.natAbs : Int) ≤ (zeta0.natAbs : Int) + (k : Int)) :
    ((-zeta - 2).natAbs : Int) ≤ (zeta0.natAbs : Int) + ((k + 1 : Nat) : Int) := by omega

private theorem zeta_dec_le (zeta zeta0 : Int) (k : Nat)
    (h : (zeta.natAbs : Int) ≤ (zeta0.natAbs : Int) + (k : Int)) :
    ((zeta - 1).natAbs : Int) ≤ (zeta0.natAbs : Int) + ((k + 1 : Nat) : Int) := by omega

/-- Master `j`-step refinement invariant for `divstepIterAux` (`SFC-017` + `SFC-019` matrix norms). -/
theorem divstepIterAux_invariants
    (j k : Nat) (zeta0 f0 g0 zeta f g u v q r M : Int)
    (hfOdd : f % 2 = 1)
    (hDet : u * r - v * q = (2 : Int) ^ k)
    (hEqF : u * f0 + v * g0 = (2 : Int) ^ k * f)
    (hEqG : q * f0 + r * g0 = (2 : Int) ^ k * g)
    (hGcd : Nat.gcd f.natAbs g.natAbs = Nat.gcd f0.natAbs g0.natAbs)
    (hRow1 : (u.natAbs : Int) + (v.natAbs : Int) ≤ (2 : Int) ^ k)
    (hRow2 : (q.natAbs : Int) + (r.natAbs : Int) ≤ (2 : Int) ^ k)
    (hZeta : (zeta.natAbs : Int) ≤ (zeta0.natAbs : Int) + (k : Int))
    (hBoundF : (f.natAbs : Int) ≤ M)
    (hBoundG : (g.natAbs : Int) ≤ M) :
    let res := divstepIterAux j zeta f g u v q r
    let (zeta', f', g') := res.1
    let T' := res.2
    f' % 2 = 1 ∧
    T'.det = (2 : Int) ^ (k + j) ∧
    T'.u * f0 + T'.v * g0 = (2 : Int) ^ (k + j) * f' ∧
    T'.q * f0 + T'.r * g0 = (2 : Int) ^ (k + j) * g' ∧
    Nat.gcd f'.natAbs g'.natAbs = Nat.gcd f0.natAbs g0.natAbs ∧
    T'.row1Norm ≤ (2 : Int) ^ (k + j) ∧
    T'.row2Norm ≤ (2 : Int) ^ (k + j) ∧
    (zeta'.natAbs : Int) ≤ (zeta0.natAbs : Int) + ((k + j : Nat) : Int) ∧
    (f'.natAbs : Int) ≤ M ∧
    (g'.natAbs : Int) ≤ M := by
  induction j generalizing k zeta f g u v q r with
  | zero =>
    exact ⟨hfOdd, hDet, hEqF, hEqG, hGcd, hRow1, hRow2, hZeta, hBoundF, hBoundG⟩
  | succ j' ih =>
    simp only [divstepIterAux]
    have hpow : (2 : Int) ^ (k + 1) = 2 * (2 : Int) ^ k := by
      rw [Int.pow_succ, Int.mul_comm]
    have hk_add : k + (j' + 1) = (k + 1) + j' := by omega
    rw [hk_add]
    have hgcd_step := divstepFG_gcd_preserved zeta f g hfOdd
    by_cases hg1 : g % 2 = 1
    · simp only [hg1, ↓reduceIte]
      by_cases hz : zeta < 0
      · simp only [hz, ↓reduceIte]
        have hgcd' : Nat.gcd g.natAbs ((g - f) / 2).natAbs = Nat.gcd f0.natAbs g0.natAbs := by
          unfold divstepFG at hgcd_step
          simp only [hg1, hz, ↓reduceIte] at hgcd_step
          exact hgcd_step.trans hGcd
        have hdet' : (2 * q) * (r - v) - (2 * r) * (q - u) = (2 : Int) ^ (k + 1) := by
          rw [det_swap_id, hDet, hpow]
        have heqF' : (2 * q) * f0 + (2 * r) * g0 = (2 : Int) ^ (k + 1) * g := by
          rw [mul2_lin_id, hEqG, hpow, Int.mul_assoc]
        have heqG' : (q - u) * f0 + (r - v) * g0 = (2 : Int) ^ (k + 1) * ((g - f) / 2) := by
          have heven : 2 * ((g - f) / 2) = g - f := by omega
          rw [lin_sub_id, hEqG, hEqF, ← Int.mul_sub]
          conv => lhs; rw [← heven]
          rw [hpow, Int.mul_comm 2 ((2 : Int) ^ k), Int.mul_assoc]
        exact ih (k + 1) (-zeta - 2) g ((g - f) / 2) (2 * q) (2 * r) (q - u) (r - v)
          hg1 hdet' heqF' heqG' hgcd'
          (hpow ▸ row_dbl_le q r _ hRow2)
          (hpow ▸ row_sub_le u v q r _ hRow1 hRow2)
          (zeta_swap_le zeta zeta0 k hz hZeta)
          hBoundG
          (abs_avg_sub_le f g M hBoundF hBoundG)
      · simp only [hz, ↓reduceIte]
        have hgcd' : Nat.gcd f.natAbs ((g + f) / 2).natAbs = Nat.gcd f0.natAbs g0.natAbs := by
          unfold divstepFG at hgcd_step
          simp only [hg1, hz, ↓reduceIte] at hgcd_step
          exact hgcd_step.trans hGcd
        have hdet' : (2 * u) * (r + v) - (2 * v) * (q + u) = (2 : Int) ^ (k + 1) := by
          rw [det_add_id, hDet, hpow]
        have heqF' : (2 * u) * f0 + (2 * v) * g0 = (2 : Int) ^ (k + 1) * f := by
          rw [mul2_lin_id, hEqF, hpow, Int.mul_assoc]
        have heqG' : (q + u) * f0 + (r + v) * g0 = (2 : Int) ^ (k + 1) * ((g + f) / 2) := by
          have heven : 2 * ((g + f) / 2) = g + f := by omega
          rw [lin_add_id, hEqG, hEqF, ← Int.mul_add]
          conv => lhs; rw [← heven]
          rw [hpow, Int.mul_comm 2 ((2 : Int) ^ k), Int.mul_assoc]
        exact ih (k + 1) (zeta - 1) f ((g + f) / 2) (2 * u) (2 * v) (q + u) (r + v)
          hfOdd hdet' heqF' heqG' hgcd'
          (hpow ▸ row_dbl_le u v _ hRow1)
          (hpow ▸ row_add_le u v q r _ hRow1 hRow2)
          (zeta_dec_le zeta zeta0 k hZeta)
          hBoundF
          (abs_avg_add_le f g M hBoundF hBoundG)
    · simp only [hg1, ↓reduceIte]
      have hgcd' : Nat.gcd f.natAbs (g / 2).natAbs = Nat.gcd f0.natAbs g0.natAbs := by
        unfold divstepFG at hgcd_step
        simp only [hg1, ↓reduceIte] at hgcd_step
        exact hgcd_step.trans hGcd
      have hdet' : (2 * u) * r - (2 * v) * q = (2 : Int) ^ (k + 1) := by
        rw [det_even_id, hDet, hpow]
      have heqF' : (2 * u) * f0 + (2 * v) * g0 = (2 : Int) ^ (k + 1) * f := by
        rw [mul2_lin_id, hEqF, hpow, Int.mul_assoc]
      have heqG' : q * f0 + r * g0 = (2 : Int) ^ (k + 1) * (g / 2) := by
        have heven : 2 * (g / 2) = g := by omega
        rw [hEqG, hpow]
        conv => lhs; rw [← heven]
        rw [Int.mul_comm 2 ((2 : Int) ^ k), Int.mul_assoc]
      have hpow_pos : (0 : Int) ≤ (2 : Int) ^ k := Int.pow_nonneg (by omega)
      exact ih (k + 1) (zeta - 1) f (g / 2) (2 * u) (2 * v) q r
        hfOdd hdet' heqF' heqG' hgcd'
        (hpow ▸ row_dbl_le u v _ hRow1)
        (hpow ▸ row_keep_le q r _ hpow_pos hRow2)
        (zeta_dec_le zeta zeta0 k hZeta)
        hBoundF
        (abs_half_le g M hBoundG)

/-- Corollary at `k = 0`: every `j`-step block starting from `Mat2.id` satisfies all
    `SFC-017` algebraic, determinant, norm, and `zeta` invariants. -/
theorem divstepIter_invariants (j : Nat) (zeta0 f0 g0 M : Int)
    (hfOdd : f0 % 2 = 1)
    (hBF : (f0.natAbs : Int) ≤ M) (hBG : (g0.natAbs : Int) ≤ M) :
    let res := divstepIter j zeta0 f0 g0
    let (zeta', f', g') := res.1
    let T' := res.2
    f' % 2 = 1 ∧
    T'.det = (2 : Int) ^ j ∧
    T'.u * f0 + T'.v * g0 = (2 : Int) ^ j * f' ∧
    T'.q * f0 + T'.r * g0 = (2 : Int) ^ j * g' ∧
    Nat.gcd f'.natAbs g'.natAbs = Nat.gcd f0.natAbs g0.natAbs ∧
    T'.row1Norm ≤ (2 : Int) ^ j ∧
    T'.row2Norm ≤ (2 : Int) ^ j ∧
    (zeta'.natAbs : Int) ≤ (zeta0.natAbs : Int) + (j : Int) ∧
    (f'.natAbs : Int) ≤ M ∧
    (g'.natAbs : Int) ≤ M := by
  have h := divstepIterAux_invariants j 0 zeta0 f0 g0 zeta0 f0 g0 1 0 0 1 M
    hfOdd (by decide) (by omega) (by omega) rfl
    (by decide) (by decide) (by omega) hBF hBG
  simpa [divstepIter] using h

/-- Exact integer model of `sg30_update_de_30` (`safegcd30.mbt:302-411`) returning
    `(d', e', md, me)` where `md, me` are the exact modulus correction multiples. -/
def updateDEFull (d e : Int) (T : Mat2) (m inv30 : Int) : Int × Int × Int × Int :=
  let mdInit := (if d < 0 then T.u else 0) + (if e < 0 then T.v else 0)
  let meInit := (if d < 0 then T.q else 0) + (if e < 0 then T.r else 0)
  let cd0 := T.u * d + T.v * e
  let ce0 := T.q * d + T.r * e
  let mdAdj := (inv30 * cd0 + mdInit) % B30
  let meAdj := (inv30 * ce0 + meInit) % B30
  let md := mdInit - mdAdj
  let me := meInit - meAdj
  let d' := (cd0 + m * md) / B30
  let e' := (ce0 + m * me) / B30
  (d', e', md, me)

private theorem updateDE_row_decomp (c0 m inv30 mInit mAdj : Int) :
    c0 + m * (mInit - mAdj) =
      m * ((inv30 * c0 + mInit) - mAdj) - c0 * (m * inv30 - 1) := by grind

private theorem updateDE_one_row (d e m inv30 a b : Int)
    (hmPos : 0 < m)
    (hInv30 : (m * inv30) % B30 = 1)
    (hNorm : (a.natAbs : Int) + (b.natAbs : Int) ≤ B30)
    (hdLo : -(2 * m) < d) (hdHi : d < m)
    (heLo : -(2 * m) < e) (heHi : e < m) :
    let mInit := (if d < 0 then a else 0) + (if e < 0 then b else 0)
    let c0 := a * d + b * e
    let mAdj := (inv30 * c0 + mInit) % B30
    let mf := mInit - mAdj
    let v' := (c0 + m * mf) / B30
    B30 * v' = c0 + m * mf ∧
    (mf.natAbs : Int) < 2 * B30 ∧
    -(2 * m) < v' ∧ v' < m := by
  dsimp only
  let mInit := (if d < 0 then a else 0) + (if e < 0 then b else 0)
  let c0 := a * d + b * e
  let mAdj := (inv30 * c0 + mInit) % B30
  let mf := mInit - mAdj
  have hB_pos : (0 : Int) < B30 := by decide
  have hdiv : B30 ∣ c0 + m * mf := by
    have hd1 : B30 ∣ m * inv30 - 1 := int_dvd_sub_of_emod_eq (by rw [hInv30]; rfl)
    have hd2 : B30 ∣ (inv30 * c0 + mInit) - mAdj := by
      have := Int.mul_ediv_add_emod (inv30 * c0 + mInit) B30
      exact ⟨(inv30 * c0 + mInit) / B30, by omega⟩
    rw [show mf = mInit - mAdj from rfl, updateDE_row_decomp c0 m inv30 mInit mAdj]
    exact Int.dvd_sub (Int.dvd_mul_of_dvd_right hd2) (Int.dvd_mul_of_dvd_right hd1)
  have hExact : B30 * ((c0 + m * mf) / B30) = c0 + m * mf :=
    Int.mul_ediv_cancel' hdiv
  have hmAdj_lo : 0 ≤ mAdj := Int.emod_nonneg _ (by omega)
  have hmAdj_hi : mAdj < B30 := Int.emod_lt_of_pos _ hB_pos
  have hmInit_bound : (mInit.natAbs : Int) ≤ B30 := by
    change (((if d < 0 then a else 0) + (if e < 0 then b else 0)).natAbs : Int) ≤ B30
    by_cases hd0 : d < 0 <;> by_cases he0 : e < 0 <;> simp only [hd0, he0, ↓reduceIte] <;> omega
  have hmf_bound : (mf.natAbs : Int) < 2 * B30 := by
    change ((mInit - mAdj).natAbs : Int) < 2 * B30
    omega
  let d1 := if d < 0 then d + m else d
  let e1 := if e < 0 then e + m else e
  have hd1_abs : (d1.natAbs : Int) ≤ m - 1 := by
    change ((if d < 0 then d + m else d).natAbs : Int) ≤ m - 1
    by_cases hd0 : d < 0 <;> simp only [hd0, ↓reduceIte] <;> omega
  have he1_abs : (e1.natAbs : Int) ≤ m - 1 := by
    change ((if e < 0 then e + m else e).natAbs : Int) ≤ m - 1
    by_cases he0 : e < 0 <;> simp only [he0, ↓reduceIte] <;> omega
  have hshift_eq : c0 + m * mInit = a * d1 + b * e1 := by
    change a * d + b * e + m * ((if d < 0 then a else 0) + (if e < 0 then b else 0)) =
      a * (if d < 0 then d + m else d) + b * (if e < 0 then e + m else e)
    by_cases hd0 : d < 0 <;> by_cases he0 : e < 0 <;> simp only [hd0, he0, ↓reduceIte] <;> grind
  have hprod_bound : ((a * d1 + b * e1).natAbs : Int) ≤ B30 * (m - 1) := by
    have ha1 : ((a * d1).natAbs : Int) ≤ (a.natAbs : Int) * (m - 1) := by
      rw [Int.natAbs_mul, Int.natCast_mul]
      exact Int.mul_le_mul_of_nonneg_left hd1_abs (Int.natCast_nonneg _)
    have hb1 : ((b * e1).natAbs : Int) ≤ (b.natAbs : Int) * (m - 1) := by
      rw [Int.natAbs_mul, Int.natCast_mul]
      exact Int.mul_le_mul_of_nonneg_left he1_abs (Int.natCast_nonneg _)
    have htri : ((a * d1 + b * e1).natAbs : Int) ≤
        ((a * d1).natAbs : Int) + ((b * e1).natAbs : Int) := by omega
    have hsum_le : ((a.natAbs : Int) + (b.natAbs : Int)) * (m - 1) ≤ B30 * (m - 1) :=
      Int.mul_le_mul_of_nonneg_right hNorm (by omega)
    calc ((a * d1 + b * e1).natAbs : Int)
        ≤ ((a * d1).natAbs : Int) + ((b * e1).natAbs : Int) := htri
      _ ≤ (a.natAbs : Int) * (m - 1) + (b.natAbs : Int) * (m - 1) := Int.add_le_add ha1 hb1
      _ = ((a.natAbs : Int) + (b.natAbs : Int)) * (m - 1) := by rw [Int.add_mul]
      _ ≤ B30 * (m - 1) := hsum_le
  have hnum_eq : c0 + m * mf = (a * d1 + b * e1) - m * mAdj := by
    change c0 + m * (mInit - mAdj) = _
    rw [Int.mul_sub, ← Int.add_sub_assoc, hshift_eq]
  have hnum_hi : c0 + m * mf < B30 * m := by
    have h1 : a * d1 + b * e1 ≤ B30 * (m - 1) := by omega
    have h2 : 0 ≤ m * mAdj := Int.mul_nonneg (by omega) hmAdj_lo
    have h3 : B30 * (m - 1) < B30 * m := by rw [Int.mul_sub, Int.mul_one]; omega
    omega
  have hnum_lo : -(2 * B30 * m) < c0 + m * mf := by
    have h1 : -(B30 * (m - 1)) ≤ a * d1 + b * e1 := by omega
    have h2 : m * mAdj ≤ m * (B30 - 1) :=
      Int.mul_le_mul_of_nonneg_left (by omega) (by omega)
    have h3 : -(B30 * (m - 1)) - m * (B30 - 1) = -(2 * B30 * m) + (B30 + m) := by
      clear h1 h2 hExact hdiv hshift_eq hprod_bound hnum_eq hnum_hi hd1_abs he1_abs hmInit_bound hmf_bound
      grind
    omega
  have hv_hi : (c0 + m * mf) / B30 < m := by
    by_cases hlt : (c0 + m * mf) / B30 < m
    · exact hlt
    · exfalso
      have hge' : m ≤ (c0 + m * mf) / B30 := by omega
      have : B30 * m ≤ B30 * ((c0 + m * mf) / B30) :=
        Int.mul_le_mul_of_nonneg_left hge' (by omega)
      omega
  have hv_lo : -(2 * m) < (c0 + m * mf) / B30 := by
    by_cases hlt : -(2 * m) < (c0 + m * mf) / B30
    · exact hlt
    · exfalso
      have hle' : (c0 + m * mf) / B30 ≤ -(2 * m) := by omega
      have hmul_le : B30 * ((c0 + m * mf) / B30) ≤ B30 * (-(2 * m)) :=
        Int.mul_le_mul_of_nonneg_left hle' (by omega)
      have hmul_eq : B30 * (-(2 * m)) = -(2 * B30 * m) := by
        clear hle' hmul_le hExact hdiv hshift_eq hprod_bound hnum_eq hnum_hi hnum_lo
        grind
      omega
  exact ⟨hExact, hmf_bound, hv_lo, hv_hi⟩

/-- Exact divisibility, correction-factor bound `|md| < 2·B30`, and inductive bound preservation
    `-2m < d', e' < m` for `sg30_update_de_30` (`SFC-017` + `SFC-019`). -/
theorem updateDE_exact_and_bounds (d e m inv30 : Int) (T : Mat2)
    (hmPos : 0 < m)
    (hInv30 : (m * inv30) % B30 = 1)
    (hRow1 : T.row1Norm ≤ B30)
    (hRow2 : T.row2Norm ≤ B30)
    (hdLo : -(2 * m) < d) (hdHi : d < m)
    (heLo : -(2 * m) < e) (heHi : e < m) :
    let (d', e', md, me) := updateDEFull d e T m inv30
    B30 * d' = T.u * d + T.v * e + m * md ∧
    B30 * e' = T.q * d + T.r * e + m * me ∧
    (md.natAbs : Int) < 2 * B30 ∧
    (me.natAbs : Int) < 2 * B30 ∧
    -(2 * m) < d' ∧ d' < m ∧
    -(2 * m) < e' ∧ e' < m := by
  have h1 := updateDE_one_row d e m inv30 T.u T.v hmPos hInv30 hRow1 hdLo hdHi heLo heHi
  have h2 := updateDE_one_row d e m inv30 T.q T.r hmPos hInv30 hRow2 hdLo hdHi heLo heHi
  unfold updateDEFull
  exact ⟨h1.1, h2.1, h1.2.1, h2.2.1, h1.2.2.1, h1.2.2.2, h2.2.2.1, h2.2.2.2⟩

/-- Full SafeGCD30 block-boundary mathematical state `(zeta, f, g, d, e)`. -/
structure SafeGcdState where
  zeta : Int
  f : Int
  g : Int
  d : Int
  e : Int
  deriving DecidableEq, Repr

/-- Initial SafeGCD30 state `(zeta = -1, f = m, g = a, d = 0, e = 1)` matching
    `safegcd30.mbt:653, 699-731` and `design.md:155`. -/
def initState (m a : Int) : SafeGcdState :=
  { zeta := -1, f := m, g := a, d := 0, e := 1 }

/-- One 30-step block transition `(zeta, f, g, d, e) ↦ (zeta', f', g', d', e')`.
    Pattern-matches `s` and `divstepIter 30` so Lean's kernel evaluates each block strictly once. -/
def blockStep30 (s : SafeGcdState) (m inv30 : Int) : SafeGcdState :=
  match s with
  | { zeta, f, g, d, e } =>
    match divstepIter 30 zeta f g with
    | ((zeta', f', g'), T) =>
      match updateDEFull d e T m inv30 with
      | (d', e', _, _) => { zeta := zeta', f := f', g := g', d := d', e := e' }

/-- Exact `k`-block SafeGCD30 schedule on odd modulus `m`, `inv30`, and input `a`. -/
def runBlocksGeneric : Nat → Int → Int → Int → SafeGcdState
  | 0, m, _, a => initState m a
  | k + 1, m, inv30, a => blockStep30 (runBlocksGeneric k m inv30 a) m inv30

/-- Exact `k`-block SafeGCD30 schedule on one of the four pinned moduli (`k = 20` = 600 steps). -/
def runBlocks (k : Nat) (c : SafeGcdModulus) (a : Int) : SafeGcdState :=
  runBlocksGeneric k (modVal c) ((modInfo c).inv30 : Int) a

/-- Certified block-by-block trace checker eliminating thunk buildup across 20-block witnesses. -/
def checkTrace (m inv30 : Int) : SafeGcdState → List SafeGcdState → SafeGcdState → Bool
  | cur, [], target => decide (cur = target)
  | cur, nxt :: rest, target =>
    decide (blockStep30 cur m inv30 = nxt) && checkTrace m inv30 nxt rest target

theorem runBlocksGeneric_of_checkTrace (m inv30 a : Int) :
    ∀ (k : Nat) (cur : SafeGcdState) (tr : List SafeGcdState) (target : SafeGcdState),
      runBlocksGeneric k m inv30 a = cur →
      checkTrace m inv30 cur tr target = true →
      runBlocksGeneric (k + tr.length) m inv30 a = target
  | k, cur, [], target, hcur, hchk => by
    simp only [checkTrace, decide_eq_true_eq] at hchk
    simpa [List.length, hcur] using hchk
  | k, cur, nxt :: rest, target, hcur, hchk => by
    simp only [checkTrace, Bool.and_eq_true, decide_eq_true_eq] at hchk
    have hstep : runBlocksGeneric (k + 1) m inv30 a = nxt := by
      simp [runBlocksGeneric, hcur, hchk.1]
    have hrec := runBlocksGeneric_of_checkTrace m inv30 a (k + 1) nxt rest target hstep hchk.2
    have hlen : k + (nxt :: rest).length = (k + 1) + rest.length := by
      simp [List.length]; omega
    rw [hlen]
    exact hrec

/-- Helper: cancelling `B30 = 2^30` modulo any odd `m`. -/
private theorem cancel_B30_mod_odd {m x y : Int} (hmOdd : m % 2 = 1)
    (h : (B30 * x) % m = (B30 * y) % m) :
    x % m = y % m := by
  have hdvd : m ∣ B30 * (x - y) := by
    have : B30 * (x - y) = B30 * x - B30 * y := Int.mul_sub _ _ _
    rw [this]
    exact int_dvd_sub_of_emod_eq h
  have hdvd_nat : m.natAbs ∣ B30Nat * (x - y).natAbs := by
    have h1 : m.natAbs ∣ (B30 * (x - y)).natAbs := Int.natAbs_dvd_natAbs.mpr hdvd
    simpa [Int.natAbs_mul, B30, B30Nat] using h1
  have hcop2 : Nat.Coprime m.natAbs 2 := by
    unfold Nat.Coprime
    have hm_odd_nat : m.natAbs % 2 = 1 := by omega
    have hle : Nat.gcd m.natAbs 2 ≤ 2 := Nat.le_of_dvd (by omega) (Nat.gcd_dvd_right _ _)
    have hne0 : Nat.gcd m.natAbs 2 ≠ 0 := by
      intro h0; have := (Nat.gcd_eq_zero_iff.mp h0).2; omega
    have hne2 : Nat.gcd m.natAbs 2 ≠ 2 := by
      intro h2; have : 2 ∣ m.natAbs := h2 ▸ Nat.gcd_dvd_left _ _; omega
    omega
  have hcopB : Nat.Coprime m.natAbs B30Nat := by
    have hEq : B30Nat = 2 ^ 30 := by decide
    rw [hEq]
    exact (coprime_pow_left hcop2.symm).symm
  have hdvd_xy_nat : m.natAbs ∣ (x - y).natAbs := hcopB.dvd_of_dvd_mul_left hdvd_nat
  have hdvd_xy : m ∣ x - y := Int.natAbs_dvd_natAbs.mp hdvd_xy_nat
  exact Int.emod_eq_emod_iff_emod_sub_eq_zero.mpr (Int.emod_eq_zero_of_dvd hdvd_xy)

private theorem bezout_step_rearr (u v d e a m md : Int) :
    (u * d + v * e + m * md) * a = (u * (d * a) + v * (e * a)) + m * (md * a) := by grind

/-- Master inductive invariant across EVERY block boundary `k : Nat` (including `k = 20`)
    for any odd modulus `m > 1` with valid `inv30` and any input `0 ≤ a ≤ m`. -/
theorem runBlocksGeneric_invariants (k : Nat) (m inv30 a : Int)
    (hmGt1 : 1 < m) (hmOdd : m % 2 = 1)
    (hInv30 : (m * inv30) % B30 = 1)
    (haLo : 0 ≤ a) (haHi : a ≤ m) :
    let s := runBlocksGeneric k m inv30 a
    s.f % 2 = 1 ∧
    Nat.gcd s.f.natAbs s.g.natAbs = Nat.gcd m.natAbs a.natAbs ∧
    (s.d * a) % m = s.f % m ∧
    (s.e * a) % m = s.g % m ∧
    (s.f.natAbs : Int) ≤ m ∧
    (s.g.natAbs : Int) ≤ m ∧
    -(2 * m) < s.d ∧ s.d < m ∧
    -(2 * m) < s.e ∧ s.e < m ∧
    (s.zeta.natAbs : Int) ≤ 1 + 30 * (k : Int) := by
  induction k with
  | zero =>
    dsimp only [runBlocksGeneric, initState]
    refine ⟨hmOdd, rfl, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
    · simp [Int.zero_mul, Int.emod_self]
    · simp
    · omega
    · omega
    · omega
    · omega
    · omega
    · omega
    · omega
  | succ k' ih =>
    rcases ih with ⟨hfOdd, hGcd, hBezD, hBezE, hBF, hBG, hdLo, hdHi, heLo, heHi, hZeta⟩
    have h30 := divstepIter_invariants 30
      (runBlocksGeneric k' m inv30 a).zeta
      (runBlocksGeneric k' m inv30 a).f
      (runBlocksGeneric k' m inv30 a).g m hfOdd hBF hBG
    cases hres : divstepIter 30
      (runBlocksGeneric k' m inv30 a).zeta
      (runBlocksGeneric k' m inv30 a).f
      (runBlocksGeneric k' m inv30 a).g with
    | mk sfg T =>
      rcases sfg with ⟨zeta', f', g'⟩
      simp only [hres] at h30
      rcases h30 with ⟨hfOdd', _, hEqF, hEqG, hGcd', hRow1, hRow2, hZeta', hBF', hBG'⟩
      have hB_pow : (2 : Int) ^ 30 = B30 := by decide
      rw [hB_pow] at hEqF hEqG hRow1 hRow2
      have hDE := updateDE_exact_and_bounds
        (runBlocksGeneric k' m inv30 a).d (runBlocksGeneric k' m inv30 a).e m inv30 T
        (by omega) hInv30 hRow1 hRow2 hdLo hdHi heLo heHi
      cases hde : updateDEFull (runBlocksGeneric k' m inv30 a).d
          (runBlocksGeneric k' m inv30 a).e T m inv30 with
      | mk d' rest =>
        rcases rest with ⟨e', md', me'⟩
        simp only [hde] at hDE
        rcases hDE with ⟨hExactD, hExactE, _, _, hdLo', hdHi', heLo', heHi'⟩
        have hStepEq : runBlocksGeneric (k' + 1) m inv30 a =
            { zeta := zeta', f := f', g := g', d := d', e := e' } := by
          unfold runBlocksGeneric blockStep30
          cases hs : runBlocksGeneric k' m inv30 a
          simp only [hs] at hres hde
          dsimp only
          rw [hres, hde]
        rw [hStepEq]
        dsimp only
        have hBezD' : (d' * a) % m = f' % m := by
          apply cancel_B30_mod_odd hmOdd
          have hL : B30 * (d' * a) =
              (T.u * ((runBlocksGeneric k' m inv30 a).d * a) +
               T.v * ((runBlocksGeneric k' m inv30 a).e * a)) + m * (md' * a) := by
            rw [← Int.mul_assoc, hExactD, bezout_step_rearr]
          have hR : B30 * f' =
              T.u * (runBlocksGeneric k' m inv30 a).f +
              T.v * (runBlocksGeneric k' m inv30 a).g := hEqF.symm
          rw [hL, Int.add_mul_emod_self_left, hR]
          rw [Int.add_emod, Int.mul_emod T.u, hBezD, ← Int.mul_emod]
          rw [Int.mul_emod T.v, hBezE, ← Int.mul_emod, ← Int.add_emod]
        have hBezE' : (e' * a) % m = g' % m := by
          apply cancel_B30_mod_odd hmOdd
          have hL : B30 * (e' * a) =
              (T.q * ((runBlocksGeneric k' m inv30 a).d * a) +
               T.r * ((runBlocksGeneric k' m inv30 a).e * a)) + m * (me' * a) := by
            rw [← Int.mul_assoc, hExactE, bezout_step_rearr]
          have hR : B30 * g' =
              T.q * (runBlocksGeneric k' m inv30 a).f +
              T.r * (runBlocksGeneric k' m inv30 a).g := hEqG.symm
          rw [hL, Int.add_mul_emod_self_left, hR]
          rw [Int.add_emod, Int.mul_emod T.q, hBezD, ← Int.mul_emod]
          rw [Int.mul_emod T.r, hBezE, ← Int.mul_emod, ← Int.add_emod]
        refine ⟨hfOdd', hGcd'.trans hGcd, hBezD', hBezE', hBF', hBG', hdLo', hdHi', heLo', heHi', ?_⟩
        omega

/-- Specialized `runBlocks` invariant across all four pinned moduli (`SFC-017` + `SFC-019`). -/
theorem runBlocks_invariants (k : Nat) (c : SafeGcdModulus) (a : Int)
    (haLo : 0 ≤ a) (haHi : a ≤ modVal c) :
    let s := runBlocks k c a
    s.f % 2 = 1 ∧
    Nat.gcd s.f.natAbs s.g.natAbs = Nat.gcd (modVal c).natAbs a.natAbs ∧
    (s.d * a) % modVal c = s.f % modVal c ∧
    (s.e * a) % modVal c = s.g % modVal c ∧
    (s.f.natAbs : Int) ≤ modVal c ∧
    (s.g.natAbs : Int) ≤ modVal c ∧
    -(2 * modVal c) < s.d ∧ s.d < modVal c ∧
    -(2 * modVal c) < s.e ∧ s.e < modVal c ∧
    (s.zeta.natAbs : Int) ≤ 1 + 30 * (k : Int) :=
  runBlocksGeneric_invariants k (modVal c) ((modInfo c).inv30 : Int) a
    (modVal_gt_one c) (modVal_odd c) (modInfo_inv30_int_correct c) haLo haHi

/-- MARS `SFC-017` predicate: `n`-step transition matrix `T` (`n = 30` in SafeGCD30) satisfies
    exact block refinement `T · (f, g) = 2^n · (f', g')`, `det(T) = 2^n`, odd `f'`, `gcd`
    preservation, and initialized half-delta `|zeta'| ≤ 1 + n`. -/
def blockRefinementHolds (n : Nat) (zeta f g : Int) : Prop :=
  let ((zeta', f', g'), T) := divstepIter n zeta f g
  f' % 2 = 1 ∧
  T.det = (2 : Int) ^ n ∧
  T.u * f + T.v * g = (2 : Int) ^ n * f' ∧
  T.q * f + T.r * g = (2 : Int) ^ n * g' ∧
  Nat.gcd f'.natAbs g'.natAbs = Nat.gcd f.natAbs g.natAbs ∧
  (zeta'.natAbs : Int) ≤ 1 + (n : Int)

/-- **MARS `SFC-017` (`SafeGcdBlockRefinement`) main theorem:**
    Starting from initialized `zeta = -1` and odd `f`, the `n`-step half-delta transition
    matrix `T` (including the pinned 30-step block `n = 30`) satisfies
    `T · (f, g) = 2^n · (f', g')`, `det(T) = 2^n`, preserves odd `f` and `gcd(|f|, |g|)`,
    and keeps `|zeta'| ≤ 1 + n`. -/
theorem mars_sfc017_block_refinement (n : Nat) (zeta f g : Int)
    (hOddF : f % 2 = 1)
    (hInitZeta : zeta = -1) :
    blockRefinementHolds n zeta f g := by
  subst hInitZeta
  unfold blockRefinementHolds
  have h := divstepIter_invariants n (-1) f g
    (max (f.natAbs : Int) (g.natAbs : Int)) hOddF (by omega) (by omega)
  cases hres : divstepIter n (-1) f g with
  | mk sfg T =>
    rcases sfg with ⟨zeta', f', g'⟩
    simp only [hres] at h ⊢
    rcases h with ⟨h1, h2, h3, h4, h5, _, _, hZ, _, _⟩
    refine ⟨h1, h2, h3, h4, h5, ?_⟩
    have hZ1 : ((-1 : Int).natAbs : Int) = 1 := rfl
    rw [hZ1] at hZ
    omega

/-- Positive non-vacuity witness for `mars_sfc017_block_refinement` on `n = 30`, `secp256k1` prime `p`, `a = 1`. -/
theorem mars_sfc017_block_refinement_witness :
    ∃ (_n : Nat) (zeta f _g : Int), f % 2 = 1 ∧ zeta = -1 :=
  ⟨30, -1, modVal .secp256k1P, 1, modVal_odd .secp256k1P, rfl⟩

set_option maxRecDepth 4096 in
/-- Premise-drop negative control (`odd_f`): dropping `f % 2 = 1` (`n = 30, f = 2, g = 1, zeta = -1`)
    violates exact divisibility `T · (f, g) = 2^30 · (f', g')`. -/
theorem mars_sfc017_block_refinement_drop_odd_f :
    ∃ (n : Nat) (zeta f g : Int),
      zeta = -1 ∧
      ¬ (f % 2 = 1) ∧
      ¬ blockRefinementHolds n zeta f g := by
  refine ⟨30, -1, 2, 1, rfl, by decide, ?_⟩
  intro h
  rcases h with ⟨_, _, hEqF, _, _, _⟩
  have hne : (divstepIter 30 (-1) 2 1).2.u * 2 + (divstepIter 30 (-1) 2 1).2.v * 1 ≠
      (2 : Int) ^ 30 * (divstepIter 30 (-1) 2 1).1.2.1 := by decide
  exact hne hEqF

set_option maxRecDepth 4096 in
/-- Premise-drop negative control (`init_zeta`): dropping `zeta = -1` (`n = 30, zeta = 100, f = 3, g = 0`)
    violates the initialized `|zeta'| ≤ 31` bound (`zeta' = 70`). -/
theorem mars_sfc017_block_refinement_drop_init_zeta :
    ∃ (n : Nat) (zeta f g : Int),
      f % 2 = 1 ∧
      ¬ (zeta = -1) ∧
      ¬ blockRefinementHolds n zeta f g := by
  refine ⟨30, 100, 3, 0, by decide, by decide, ?_⟩
  intro h
  rcases h with ⟨_, _, _, _, _, hZ⟩
  have hgt : ¬ (((divstepIter 30 100 3 0).1.1.natAbs : Int) ≤ 1 + (30 : Nat)) := by decide
  exact hgt hZ

/-- Source-fidelity mutant negative control (`spec.md:21`): replacing shift `2^30` by `2^29`
    falsifies the refinement equation on `secp256k1P, a = 1` (proved algebraically from odd `f'`). -/
theorem sfc017_mutant_wrong_shift_falsified :
    let ((_, f', _), T) := divstepIter 30 (-1) (modVal .secp256k1P) 1
    T.u * modVal .secp256k1P + T.v * 1 ≠ (2 ^ 29 : Int) * f' := by
  have h := mars_sfc017_block_refinement 30 (-1) (modVal .secp256k1P) 1 (modVal_odd .secp256k1P) rfl
  unfold blockRefinementHolds at h
  cases hres : divstepIter 30 (-1) (modVal .secp256k1P) 1 with
  | mk sfg T =>
    rcases sfg with ⟨zeta', f', g'⟩
    simp only [hres] at h ⊢
    rcases h with ⟨hfOdd, _, hEqF, _, _, _⟩
    rw [hEqF]
    intro hbad
    have h30 : (2 : Int) ^ 30 = 1073741824 := rfl
    have h29 : (2 ^ 29 : Int) = 536870912 := rfl
    rw [h30, h29] at hbad
    omega

/-! ==========================================================================
    Section 4: `SFC-019` (`SafeGcdLimbBounds`) — Limbs, Matrix Norms, and
    Int32 / Int64 Accumulator Non-Overflow
    ========================================================================== -/

/-- Canonical lower-limb interval `[0, 2^30)` (`v0..v7` in `Signed30`). -/
def lowerLimbInRange (v : Int) : Prop :=
  0 ≤ v ∧ v < B30

/-- Signed top-limb interval `[-2^17, 2^16)` (`v8` in `Signed30`, `design.md:163`). -/
def topLimbInRange (v : Int) : Prop :=
  -(131072 : Int) ≤ v ∧ v < 65536

/-- Signed 32-bit `Int32` interval `[-2^31, 2^31)`. -/
def int32InRange (v : Int) : Prop :=
  -(2147483648 : Int) ≤ v ∧ v < 2147483648

/-- Signed 64-bit `Int64` interval `[-2^63, 2^63)`. -/
def int64InRange (v : Int) : Prop :=
  -(9223372036854775808 : Int) ≤ v ∧ v < 9223372036854775808

/-- Well-formed 9x30-bit `Signed30` representation (`design.md:163`). -/
def signed30Valid (x : Signed30) : Prop :=
  lowerLimbInRange x.v0 ∧ lowerLimbInRange x.v1 ∧ lowerLimbInRange x.v2 ∧
  lowerLimbInRange x.v3 ∧ lowerLimbInRange x.v4 ∧ lowerLimbInRange x.v5 ∧
  lowerLimbInRange x.v6 ∧ lowerLimbInRange x.v7 ∧ topLimbInRange x.v8

/-- Exact round-trip: `decode9 (encode9 n) = n` for EVERY integer `n`. -/
theorem decode9_encode9 (n : Int) : decode9 (encode9 n) = n := by
  unfold decode9 encode9
  have step : ∀ x : Int, x % B30 + B30 * (x / B30) = x := fun x => Int.emod_add_mul_ediv x B30
  simp only [step]

/-- Exact sign-bit projection: for any `Signed30` with lower limbs in `[0, 2^30)`,
    `x.v8 < 0 ↔ decode9 x < 0` (justifies `d.v8 >> 31`, `r8 >> 31`, `f.v8` sign checks). -/
theorem signed30_sign_bit_exact (x : Signed30)
    (h0 : lowerLimbInRange x.v0) (h1 : lowerLimbInRange x.v1)
    (h2 : lowerLimbInRange x.v2) (h3 : lowerLimbInRange x.v3)
    (h4 : lowerLimbInRange x.v4) (h5 : lowerLimbInRange x.v5)
    (h6 : lowerLimbInRange x.v6) (h7 : lowerLimbInRange x.v7) :
    x.v8 < 0 ↔ decode9 x < 0 := by
  unfold decode9 lowerLimbInRange B30 at *
  omega

private theorem ediv_B30_range (x lo hi : Int)
    (h1 : lo * B30 ≤ x) (h2 : x < hi * B30) :
    lo ≤ x / B30 ∧ x / B30 < hi := by
  have hB_pos : (0 : Int) < B30 := by decide
  have hB_ne : B30 ≠ 0 := by decide
  have he := Int.mul_ediv_add_emod x B30
  have hr0 : 0 ≤ x % B30 := Int.emod_nonneg x hB_ne
  have hr1 : x % B30 < B30 := Int.emod_lt_of_pos x hB_pos
  have hlo : lo ≤ x / B30 := by
    by_cases h : lo ≤ x / B30
    · exact h
    · exfalso
      have : x / B30 ≤ lo - 1 := by omega
      have hmul := Int.mul_le_mul_of_nonneg_left this (by omega : (0 : Int) ≤ B30)
      have hrew : B30 * (lo - 1) = lo * B30 - B30 := by
        rw [Int.mul_sub, Int.mul_one, Int.mul_comm]
      omega
  have hhi : x / B30 < hi := by
    by_cases h : x / B30 < hi
    · exact h
    · exfalso
      have : hi ≤ x / B30 := by omega
      have hmul := Int.mul_le_mul_of_nonneg_left this (by omega : (0 : Int) ≤ B30)
      have hrew : B30 * hi = hi * B30 := Int.mul_comm _ _
      omega
  exact ⟨hlo, hhi⟩

/-- Range theorem: every block-boundary integer `n ∈ (-2·2^256, 2^256)` encodes into a valid
    9x30-bit `Signed30` with lower limbs in `[0, 2^30)` and signed top limb in `[-2^17, 2^16)`. -/
theorem encode9_valid_of_bounds (n : Int)
    (hLo : -(2 * (2 ^ 256 : Int)) < n) (hHi : n < (2 ^ 256 : Int)) :
    signed30Valid (encode9 n) := by
  have hB_pos : (0 : Int) < B30 := by decide
  have hB_ne : B30 ≠ 0 := by decide
  have hmod : ∀ x : Int, lowerLimbInRange (x % B30) := fun x =>
    ⟨Int.emod_nonneg x hB_ne, Int.emod_lt_of_pos x hB_pos⟩
  have hpowStep : ∀ (k : Nat) (x : Int),
      (-(131072 : Int) * B30 ^ (k + 1) ≤ x ∧ x < (65536 : Int) * B30 ^ (k + 1)) →
      (-(131072 : Int) * B30 ^ k ≤ x / B30 ∧ x / B30 < (65536 : Int) * B30 ^ k) := by
    intro k x ⟨hx1, hx2⟩
    apply ediv_B30_range
    · rw [Int.mul_assoc, ← Int.pow_succ]; exact hx1
    · rw [Int.mul_assoc, ← Int.pow_succ]; exact hx2
  unfold signed30Valid encode9
  refine ⟨hmod _, hmod _, hmod _, hmod _, hmod _, hmod _, hmod _, hmod _, ?_⟩
  unfold topLimbInRange
  have h0 : -(131072 : Int) * B30 ^ 8 ≤ n ∧ n < (65536 : Int) * B30 ^ 8 := by
    have hp1 : -(131072 : Int) * B30 ^ 8 = -(2 * (2 ^ 256 : Int)) := by decide
    have hp2 : (65536 : Int) * B30 ^ 8 = (2 ^ 256 : Int) := by decide
    omega
  have h1 := hpowStep 7 _ h0
  have h2 := hpowStep 6 _ h1
  have h3 := hpowStep 5 _ h2
  have h4 := hpowStep 4 _ h3
  have h5 := hpowStep 3 _ h4
  have h6 := hpowStep 2 _ h5
  have h7 := hpowStep 1 _ h6
  have h8 := hpowStep 0 _ h7
  simpa using h8

/-- Every reachable block boundary `k : Nat` on all four moduli has valid 9x30-bit encodings for
    `f, g, d, e`, `|zeta| ≤ 1 + 30*k`, and matrix entries in signed `Int32`. -/
theorem reachable_block_limb_bounds (k : Nat) (c : SafeGcdModulus) (a : Int)
    (haLo : 0 ≤ a) (haHi : a ≤ modVal c) :
    let s := runBlocks k c a
    signed30Valid (encode9 s.f) ∧
    signed30Valid (encode9 s.g) ∧
    signed30Valid (encode9 s.d) ∧
    signed30Valid (encode9 s.e) := by
  have hInv := runBlocks_invariants k c a haLo haHi
  have hmLt : modVal c < 2 ^ 256 := modVal_lt_pow256 c
  rcases hInv with ⟨_, _, _, _, hBF, hBG, hdLo, hdHi, heLo, heHi, _⟩
  refine ⟨?_, ?_, ?_, ?_⟩
  · exact encode9_valid_of_bounds _ (by omega) (by omega)
  · exact encode9_valid_of_bounds _ (by omega) (by omega)
  · exact encode9_valid_of_bounds _ (by omega) (by omega)
  · exact encode9_valid_of_bounds _ (by omega) (by omega)

/-- Exact site-by-site `Int64` non-overflow check for the inner limb loop of `sg30_update_de_30`
    (`safegcd30.mbt:342-409`) in the exact left-to-right operation order:
    `s1 = carry + u * di`, `s2 = s1 + v * ei`, `s3 = s2 + mi * md`, `nextCarry = s3 / B30`. -/
def updateDeLimbStepSafe (carry u v di ei mi md : Int) : Prop :=
  let p1 := u * di
  let p2 := v * ei
  let p3 := mi * md
  let s1 := carry + p1
  let s2 := s1 + p2
  let s3 := s2 + p3
  let nextCarry := s3 / B30
  int64InRange p1 ∧ int64InRange p2 ∧ int64InRange p3 ∧
  int64InRange s1 ∧ int64InRange s2 ∧ int64InRange s3 ∧
  (nextCarry.natAbs : Int) ≤ 4 * B30 ∧
  lowerLimbInRange (s3 % B30)

/-- Exact site-by-site `Int32` non-overflow check for Pass-1 carry propagation of
    `sg30_normalize_30` (`safegcd30.mbt:560-598`). -/
def normalizePass1StepSafe (ri mi carryIn : Int) (add1 neg : Bool) : Prop :=
  let r1 := ri + (if add1 then mi else 0)
  let r2 := if neg then -r1 else r1
  let r3 := r2 + carryIn
  let carryOut := r3 / B30
  int32InRange r1 ∧ int32InRange r2 ∧ int32InRange r3 ∧
  (-2 ≤ carryOut ∧ carryOut ≤ 1) ∧
  lowerLimbInRange (r3 % B30)

/-- Proof that Pass-1 normalization hits the exact `Int32` boundary `[-2^31, 2^31 - 1]` with
    ZERO overflow on every limb `i = 0..7`. -/
theorem normalize_pass1_step_safe (ri mi carryIn : Int) (add1 neg : Bool)
    (hr : lowerLimbInRange ri) (hm : lowerLimbInRange mi)
    (hc : -2 ≤ carryIn ∧ carryIn ≤ 1) :
    normalizePass1StepSafe ri mi carryIn add1 neg := by
  unfold normalizePass1StepSafe lowerLimbInRange int32InRange B30 at *
  cases add1 <;> cases neg <;> simp only [↓reduceIte, Bool.false_eq_true] <;> omega

/-- Proof that Pass-2 normalization (`safegcd30.mbt:599-626`) stays strictly in `Int32`
    with output carry in `[0, 1]` and output limb in `[0, B30)`. -/
theorem normalize_pass2_step_safe (ri mi carryIn : Int) (add2 : Bool)
    (hr : lowerLimbInRange ri) (hm : lowerLimbInRange mi)
    (hc : 0 ≤ carryIn ∧ carryIn ≤ 1) :
    let r1 := ri + (if add2 then mi else 0)
    let r2 := r1 + carryIn
    let carryOut := r2 / B30
    int32InRange r1 ∧ int32InRange r2 ∧
    (0 ≤ carryOut ∧ carryOut ≤ 1) ∧
    lowerLimbInRange (r2 % B30) := by
  unfold lowerLimbInRange int32InRange B30 at *
  cases add2 <;> simp only [↓reduceIte, Bool.false_eq_true] <;> omega

/-- Exact `Int64` non-overflow proof for `sg30_update_de_30` limb step in actual operation order. -/
theorem update_de_limb_step_safe (carry u v di ei mi md : Int)
    (hCarry : (carry.natAbs : Int) ≤ 4 * B30)
    (hMat : (u.natAbs : Int) + (v.natAbs : Int) ≤ B30)
    (hdi : lowerLimbInRange di)
    (hei : lowerLimbInRange ei)
    (hmi : lowerLimbInRange mi)
    (hmd : (md.natAbs : Int) < 2 * B30) :
    updateDeLimbStepSafe carry u v di ei mi md := by
  unfold updateDeLimbStepSafe int64InRange lowerLimbInRange at *
  have hB : B30 = 1073741824 := rfl
  have hu : (u.natAbs : Int) ≤ B30 := by omega
  have hv : (v.natAbs : Int) ≤ B30 := by omega
  have hp1 : ((u * di).natAbs : Int) ≤ B30 * (B30 - 1) := by
    rw [Int.natAbs_mul, Int.natCast_mul]
    exact Int.mul_le_mul hu (by omega) (Int.natCast_nonneg _) (by omega)
  have hp2 : ((v * ei).natAbs : Int) ≤ B30 * (B30 - 1) := by
    rw [Int.natAbs_mul, Int.natCast_mul]
    exact Int.mul_le_mul hv (by omega) (Int.natCast_nonneg _) (by omega)
  have hp12 : ((u * di + v * ei).natAbs : Int) ≤ B30 * (B30 - 1) := by
    have ha : ((u * di).natAbs : Int) ≤ (u.natAbs : Int) * (B30 - 1) := by
      rw [Int.natAbs_mul, Int.natCast_mul]
      exact Int.mul_le_mul_of_nonneg_left (by omega) (Int.natCast_nonneg _)
    have hb : ((v * ei).natAbs : Int) ≤ (v.natAbs : Int) * (B30 - 1) := by
      rw [Int.natAbs_mul, Int.natCast_mul]
      exact Int.mul_le_mul_of_nonneg_left (by omega) (Int.natCast_nonneg _)
    have htri : ((u * di + v * ei).natAbs : Int) ≤
        ((u * di).natAbs : Int) + ((v * ei).natAbs : Int) := by omega
    have hsum : ((u.natAbs : Int) + (v.natAbs : Int)) * (B30 - 1) ≤ B30 * (B30 - 1) :=
      Int.mul_le_mul_of_nonneg_right hMat (by omega)
    calc ((u * di + v * ei).natAbs : Int)
        ≤ ((u * di).natAbs : Int) + ((v * ei).natAbs : Int) := htri
      _ ≤ (u.natAbs : Int) * (B30 - 1) + (v.natAbs : Int) * (B30 - 1) := Int.add_le_add ha hb
      _ = ((u.natAbs : Int) + (v.natAbs : Int)) * (B30 - 1) := by rw [Int.add_mul]
      _ ≤ B30 * (B30 - 1) := hsum
  have hp3 : ((mi * md).natAbs : Int) ≤ (B30 - 1) * (2 * B30 - 1) := by
    rw [Int.natAbs_mul, Int.natCast_mul]
    exact Int.mul_le_mul (by omega) (by omega) (Int.natCast_nonneg _) (by omega)
  have hs3_abs : ((carry + u * di + v * ei + mi * md).natAbs : Int) ≤
      4 * B30 + B30 * (B30 - 1) + (B30 - 1) * (2 * B30 - 1) := by
    have hrearr : carry + u * di + v * ei + mi * md = carry + (u * di + v * ei) + mi * md := by
      omega
    rw [hrearr]
    omega
  rw [hB] at *
  refine ⟨by omega, by omega, by omega, by omega, by omega, by omega, by omega, by omega⟩

/-- Unsigned 32-bit wrap & low-bit projection lemma (`design.md:163`, `safegcd30.mbt:326-331, 681-684`):
    1. Every matrix entry `x ∈ [-2^30, 2^30]` fits strictly inside `Int32` (`[-2^31, 2^31)`).
    2. `((inv30 * (cd mod 2^32) + md) mod 2^32) mod 2^30 = (inv30 * cd + md) mod 2^30`. -/
theorem unsigned32_wrap_and_mask_exact (x inv30 cd md : Int)
    (hx : (x.natAbs : Int) ≤ B30) :
    int32InRange x ∧
    ((inv30 * (cd % (2 ^ 32)) + md) % (2 ^ 32)) % B30 =
      (inv30 * cd + md) % B30 := by
  refine ⟨by unfold int32InRange B30 at *; omega, ?_⟩
  have hB32 : (2 : Int) ^ 32 = B30 * 4 := by decide
  have h1 : ((inv30 * (cd % (2 ^ 32)) + md) % (2 ^ 32)) % B30 =
      (inv30 * (cd % (2 ^ 32)) + md) % B30 := by
    rw [hB32]
    exact Int.emod_emod_of_dvd _ ⟨4, rfl⟩
  rw [h1]
  have hdvd : B30 ∣ (inv30 * (cd % (2 ^ 32)) + md) - (inv30 * cd + md) := by
    have hsub : (inv30 * (cd % (2 ^ 32)) + md) - (inv30 * cd + md) =
        inv30 * (cd % (2 ^ 32) - cd) := by grind
    rw [hsub]
    have h2 : (2 : Int) ^ 32 ∣ cd % (2 ^ 32) - cd := by
      have := Int.mul_ediv_add_emod cd (2 ^ 32)
      exact ⟨-(cd / (2 ^ 32)), by rw [Int.mul_neg]; omega⟩
    exact Int.dvd_mul_of_dvd_right (Int.dvd_trans ⟨4, hB32⟩ h2)
  exact Int.emod_eq_emod_iff_emod_sub_eq_zero.mpr (Int.emod_eq_zero_of_dvd hdvd)

/-- **MARS `SFC-019` (`SafeGcdLimbBounds`) main conclusion:**
    Combines `sg30_update_de_30` Int64 non-overflow and `sg30_normalize_30` Pass-1 Int32
    non-overflow in actual operation order. -/
def sfc019BoundsConclusion (carry u v di ei mi md : Int) : Prop :=
  updateDeLimbStepSafe carry u v di ei mi md ∧
  normalizePass1StepSafe di mi (-2) true true

theorem mars_sfc019_limb_bounds (carry u v di ei mi md : Int)
    (hMat : (u.natAbs : Int) + (v.natAbs : Int) ≤ B30)
    (hLimbNorm : lowerLimbInRange di ∧ lowerLimbInRange ei ∧ lowerLimbInRange mi)
    (hCarry : (carry.natAbs : Int) ≤ 4 * B30)
    (hMd : (md.natAbs : Int) ≤ 2 * B30 - 1) :
    sfc019BoundsConclusion carry u v di ei mi md :=
  ⟨update_de_limb_step_safe carry u v di ei mi md hCarry hMat
      hLimbNorm.1 hLimbNorm.2.1 hLimbNorm.2.2 (by omega),
   normalize_pass1_step_safe di mi (-2) true true hLimbNorm.1 hLimbNorm.2.2 (by omega)⟩

/-- Positive non-vacuity witness for `mars_sfc019_limb_bounds` (tight maximal limbs `2^30 - 1`). -/
theorem mars_sfc019_limb_bounds_witness :
    ∃ (carry u v di ei mi md : Int),
      (u.natAbs : Int) + (v.natAbs : Int) ≤ B30 ∧
      (lowerLimbInRange di ∧ lowerLimbInRange ei ∧ lowerLimbInRange mi) ∧
      (carry.natAbs : Int) ≤ 4 * B30 ∧
      (md.natAbs : Int) ≤ 2 * B30 - 1 :=
  ⟨4 * B30, B30, 0, M30, M30, M30, 2 * B30 - 1,
   by decide, ⟨⟨by decide, by decide⟩, ⟨by decide, by decide⟩, ⟨by decide, by decide⟩⟩,
   by decide, by decide⟩

/-- Premise-drop negative control (`matrix_bound`): dropping `|u| + |v| ≤ 2^30` (`u = 2^36`)
    causes signed `Int64` overflow in `u * di`. -/
theorem mars_sfc019_limb_bounds_drop_matrix_bound :
    ∃ (carry u v di ei mi md : Int),
      (lowerLimbInRange di ∧ lowerLimbInRange ei ∧ lowerLimbInRange mi) ∧
      (carry.natAbs : Int) ≤ 4 * B30 ∧
      (md.natAbs : Int) ≤ 2 * B30 - 1 ∧
      ¬ ((u.natAbs : Int) + (v.natAbs : Int) ≤ B30) ∧
      ¬ sfc019BoundsConclusion carry u v di ei mi md := by
  refine ⟨0, 68719476736, 0, M30, 0, 0, 0,
    ⟨⟨by decide, by decide⟩, ⟨by decide, by decide⟩, ⟨by decide, by decide⟩⟩,
    by decide, by decide, by decide, ?_⟩
  intro h
  have hp1 := h.1.1
  unfold int64InRange M30 at hp1
  omega

/-- Premise-drop negative control (`limb_norm`): dropping lower-limb normalization (`di = 2^30`,
    as happens when a carry is omitted!) causes signed `Int32` underflow `-2^31 - 1 < -2^31`
    in Pass-1 normalization. -/
theorem mars_sfc019_limb_bounds_drop_limb_norm :
    ∃ (carry u v di ei mi md : Int),
      (u.natAbs : Int) + (v.natAbs : Int) ≤ B30 ∧
      (carry.natAbs : Int) ≤ 4 * B30 ∧
      (md.natAbs : Int) ≤ 2 * B30 - 1 ∧
      ¬ (lowerLimbInRange di ∧ lowerLimbInRange ei ∧ lowerLimbInRange mi) ∧
      ¬ sfc019BoundsConclusion carry u v di ei mi md := by
  refine ⟨0, 1, 0, B30, 0, M30, 0, by decide, by decide, by decide, ?_, ?_⟩
  · intro h; exact absurd h.1.2 (by decide)
  · intro h
    have hr3 := h.2.2.2.1
    simp only [↓reduceIte] at hr3
    unfold int32InRange B30 M30 at hr3
    omega

/-- Premise-drop negative control (`carry_bound`): dropping `|carry| ≤ 4·2^30` (`carry = 2^63 - 1`)
    causes signed `Int64` overflow in `carry + u * di`. -/
theorem mars_sfc019_limb_bounds_drop_carry :
    ∃ (carry u v di ei mi md : Int),
      (u.natAbs : Int) + (v.natAbs : Int) ≤ B30 ∧
      (lowerLimbInRange di ∧ lowerLimbInRange ei ∧ lowerLimbInRange mi) ∧
      (md.natAbs : Int) ≤ 2 * B30 - 1 ∧
      ¬ ((carry.natAbs : Int) ≤ 4 * B30) ∧
      ¬ sfc019BoundsConclusion carry u v di ei mi md := by
  refine ⟨9223372036854775807, 1, 0, 1, 0, 0, 0,
    by decide, ⟨⟨by decide, by decide⟩, ⟨by decide, by decide⟩, ⟨by decide, by decide⟩⟩,
    by decide, by decide, ?_⟩
  intro h
  have hs1 := h.1.2.2.2.1
  unfold int64InRange at hs1
  omega

/-- Premise-drop negative control (`md_bound`): dropping `|md| ≤ 2·2^30 - 1` (`md = 2^36`)
    causes signed `Int64` overflow in `mi * md`. -/
theorem mars_sfc019_limb_bounds_drop_md :
    ∃ (carry u v di ei mi md : Int),
      (u.natAbs : Int) + (v.natAbs : Int) ≤ B30 ∧
      (lowerLimbInRange di ∧ lowerLimbInRange ei ∧ lowerLimbInRange mi) ∧
      (carry.natAbs : Int) ≤ 4 * B30 ∧
      ¬ ((md.natAbs : Int) ≤ 2 * B30 - 1) ∧
      ¬ sfc019BoundsConclusion carry u v di ei mi md := by
  refine ⟨0, 1, 0, 0, 0, M30, 68719476736,
    by decide, ⟨⟨by decide, by decide⟩, ⟨by decide, by decide⟩, ⟨by decide, by decide⟩⟩,
    by decide, by decide, ?_⟩
  intro h
  have hp3 := h.1.2.2.1
  unfold int64InRange M30 at hp3
  omega

/-! ==========================================================================
    Section 5: `SFC-020` (`SafeGcdInverse`) — Canonical Modular Inverse
    ========================================================================== -/

/-- Mathematical specification of two-pass `sg30_normalize_30(d, fSign, m)`
    (`safegcd30.mbt:549-636`). -/
def normalizeValue (d fSign m : Int) : Int :=
  let r1 := if d < 0 then d + m else d
  let r2 := if fSign < 0 then -r1 else r1
  if r2 < 0 then r2 + m else r2

/-- Correctness of `normalizeValue`: maps any `d ∈ (-2m, m)` into canonical `[0, m)` while
    preserving `normalizeValue d fSign m ≡ (if fSign < 0 then -d else d) (mod m)`. -/
theorem normalizeValue_range_and_mod (d fSign m : Int)
    (_hmPos : 0 < m) (hdLo : -(2 * m) < d) (hdHi : d < m) :
    0 ≤ normalizeValue d fSign m ∧
    normalizeValue d fSign m < m ∧
    normalizeValue d fSign m % m = (if fSign < 0 then -d else d) % m := by
  unfold normalizeValue
  by_cases hd0 : d < 0 <;> by_cases hf0 : fSign < 0
  · simp only [hd0, hf0, ↓reduceIte]
    by_cases hneg : -(d + m) < 0
    · simp only [hneg, ↓reduceIte]
      refine ⟨by omega, by omega, ?_⟩
      have : -(d + m) + m = -d := by omega
      rw [this]
    · simp only [hneg, ↓reduceIte]
      refine ⟨by omega, by omega, ?_⟩
      have : -(d + m) = -d + m * (-1) := by omega
      rw [this, Int.add_mul_emod_self_left]
  · simp only [hd0, hf0, ↓reduceIte]
    by_cases hneg : d + m < 0
    · simp only [hneg, ↓reduceIte]
      refine ⟨by omega, by omega, ?_⟩
      have : d + m + m = d + m * 2 := by omega
      rw [this, Int.add_mul_emod_self_left]
    · simp only [hneg, ↓reduceIte]
      refine ⟨by omega, by omega, ?_⟩
      have : d + m = d + m * 1 := by omega
      rw [this, Int.add_mul_emod_self_left]
  · simp only [hd0, hf0, ↓reduceIte]
    by_cases hneg : -d < 0
    · simp only [hneg, ↓reduceIte]
      refine ⟨by omega, by omega, ?_⟩
      have : -d + m = -d + m * 1 := by omega
      rw [this, Int.add_mul_emod_self_left]
    · simp only [hneg, ↓reduceIte]
      exact ⟨by omega, by omega, trivial⟩
  · simp only [hd0, hf0, ↓reduceIte]
    exact ⟨by omega, by omega, trivial⟩

/-! ==========================================================================
    Section 4b: `SFC-019` (`SafeGcdLimbBounds`) Full 9-Limb Reachable-Block
    Operational Trace Composition (`SFC-019`)
    ========================================================================== -/

private theorem emod_add_mul_B30 (v q : Int) (hv : lowerLimbInRange v) :
    (v + B30 * q) % B30 = v := by
  rw [Int.add_mul_emod_self_left]
  exact Int.emod_eq_of_lt hv.1 hv.2

private theorem ediv_add_mul_B30 (v q : Int) (hv : lowerLimbInRange v) :
    (v + B30 * q) / B30 = q := by
  have hB : (0 : Int) < B30 := by decide
  rw [Int.add_mul_ediv_left v q (by omega)]
  have h0 : v / B30 = 0 := Int.ediv_eq_zero_of_lt hv.1 hv.2
  omega

/-- Round-trip inverse: any `Signed30` with canonical lower limbs `[0, 2^30)` satisfies
    `encode9 (decode9 x) = x`. -/
theorem encode9_decode9_of_lower (x : Signed30)
    (h0 : lowerLimbInRange x.v0) (h1 : lowerLimbInRange x.v1)
    (h2 : lowerLimbInRange x.v2) (h3 : lowerLimbInRange x.v3)
    (h4 : lowerLimbInRange x.v4) (h5 : lowerLimbInRange x.v5)
    (h6 : lowerLimbInRange x.v6) (h7 : lowerLimbInRange x.v7) :
    encode9 (decode9 x) = x := by
  cases x with
  | mk v0 v1 v2 v3 v4 v5 v6 v7 v8 =>
    unfold encode9 decode9
    dsimp only
    simp only [emod_add_mul_B30 _ _ h0, ediv_add_mul_B30 _ _ h0,
               emod_add_mul_B30 _ _ h1, ediv_add_mul_B30 _ _ h1,
               emod_add_mul_B30 _ _ h2, ediv_add_mul_B30 _ _ h2,
               emod_add_mul_B30 _ _ h3, ediv_add_mul_B30 _ _ h3,
               emod_add_mul_B30 _ _ h4, ediv_add_mul_B30 _ _ h4,
               emod_add_mul_B30 _ _ h5, ediv_add_mul_B30 _ _ h5,
               emod_add_mul_B30 _ _ h6, ediv_add_mul_B30 _ _ h6,
               emod_add_mul_B30 _ _ h7, ediv_add_mul_B30 _ _ h7]

private theorem telescope9_shift_exact
    (s0 s1 s2 s3 s4 s5 s6 s7 s8 a0 a1 a2 a3 a4 a5 a6 a7 a8 : Int)
    (hs0 : s0 = a0) (hs0m : s0 % B30 = 0)
    (hs1 : s1 = s0 / B30 + a1)
    (hs2 : s2 = s1 / B30 + a2)
    (hs3 : s3 = s2 / B30 + a3)
    (hs4 : s4 = s3 / B30 + a4)
    (hs5 : s5 = s4 / B30 + a5)
    (hs6 : s6 = s5 / B30 + a6)
    (hs7 : s7 = s6 / B30 + a7)
    (hs8 : s8 = s7 / B30 + a8) :
    B30 * decode9 {
      v0 := s1 % B30, v1 := s2 % B30, v2 := s3 % B30, v3 := s4 % B30,
      v4 := s5 % B30, v5 := s6 % B30, v6 := s7 % B30, v7 := s8 % B30,
      v8 := s8 / B30 } =
    a0 + B30 * (a1 + B30 * (a2 + B30 * (a3 + B30 * (a4 + B30 * (a5 + B30 * (a6 + B30 * (a7 + B30 * a8))))))) := by
  have hstep : ∀ (x r : Int), x % B30 + B30 * (x / B30 + r) = x + B30 * r := by
    intro x r
    have he := Int.emod_add_mul_ediv x B30
    rw [Int.mul_add, ← Int.add_assoc, he]
  have h0 : B30 * (s0 / B30) = a0 := by
    have he := Int.emod_add_mul_ediv s0 B30
    omega
  unfold decode9
  dsimp only
  rw [Int.emod_add_mul_ediv s8 B30, hs8]
  rw [hstep s7 a8, hs7, Int.add_assoc]
  rw [hstep s6 (a7 + B30 * a8), hs6, Int.add_assoc]
  rw [hstep s5 (a6 + B30 * (a7 + B30 * a8)), hs5, Int.add_assoc]
  rw [hstep s4 (a5 + B30 * (a6 + B30 * (a7 + B30 * a8))), hs4, Int.add_assoc]
  rw [hstep s3 (a4 + B30 * (a5 + B30 * (a6 + B30 * (a7 + B30 * a8)))), hs3, Int.add_assoc]
  rw [hstep s2 (a3 + B30 * (a4 + B30 * (a5 + B30 * (a6 + B30 * (a7 + B30 * a8))))), hs2, Int.add_assoc]
  rw [hstep s1 (a2 + B30 * (a3 + B30 * (a4 + B30 * (a5 + B30 * (a6 + B30 * (a7 + B30 * a8)))))), hs1, Int.add_assoc]
  rw [Int.mul_add, h0]

private theorem telescope9_pass_exact
    (p0 p1 p2 p3 p4 p5 p6 p7 a0 a1 a2 a3 a4 a5 a6 a7 a8 : Int)
    (hp0 : p0 = a0)
    (hp1 : p1 = a1 + p0 / B30)
    (hp2 : p2 = a2 + p1 / B30)
    (hp3 : p3 = a3 + p2 / B30)
    (hp4 : p4 = a4 + p3 / B30)
    (hp5 : p5 = a5 + p4 / B30)
    (hp6 : p6 = a6 + p5 / B30)
    (hp7 : p7 = a7 + p6 / B30) :
    decode9 {
      v0 := p0 % B30, v1 := p1 % B30, v2 := p2 % B30, v3 := p3 % B30,
      v4 := p4 % B30, v5 := p5 % B30, v6 := p6 % B30, v7 := p7 % B30,
      v8 := a8 + p7 / B30 } =
    a0 + B30 * (a1 + B30 * (a2 + B30 * (a3 + B30 * (a4 + B30 * (a5 + B30 * (a6 + B30 * (a7 + B30 * a8))))))) := by
  have hstep : ∀ (x r : Int), x % B30 + B30 * (r + x / B30) = x + B30 * r := by
    intro x r
    have he := Int.emod_add_mul_ediv x B30
    rw [Int.mul_add, Int.add_comm (B30 * r), ← Int.add_assoc, he]
  unfold decode9
  dsimp only
  rw [hstep p7 a8, hp7, Int.add_right_comm]
  rw [hstep p6 (a7 + B30 * a8), hp6, Int.add_right_comm]
  rw [hstep p5 (a6 + B30 * (a7 + B30 * a8)), hp5, Int.add_right_comm]
  rw [hstep p4 (a5 + B30 * (a6 + B30 * (a7 + B30 * a8))), hp4, Int.add_right_comm]
  rw [hstep p3 (a4 + B30 * (a5 + B30 * (a6 + B30 * (a7 + B30 * a8)))), hp3, Int.add_right_comm]
  rw [hstep p2 (a3 + B30 * (a4 + B30 * (a5 + B30 * (a6 + B30 * (a7 + B30 * a8))))), hp2, Int.add_right_comm]
  rw [hstep p1 (a2 + B30 * (a3 + B30 * (a4 + B30 * (a5 + B30 * (a6 + B30 * (a7 + B30 * a8)))))), hp1, Int.add_right_comm]
  rw [hstep p0 (a1 + B30 * (a2 + B30 * (a3 + B30 * (a4 + B30 * (a5 + B30 * (a6 + B30 * (a7 + B30 * a8))))))), hp0]

private theorem decode9_lincomb3 (u v md : Int) (d e m : Signed30) :
    u * decode9 d + v * decode9 e + md * decode9 m =
      (u * d.v0 + v * e.v0 + m.v0 * md) +
      B30 * ((u * d.v1 + v * e.v1 + m.v1 * md) +
      B30 * ((u * d.v2 + v * e.v2 + m.v2 * md) +
      B30 * ((u * d.v3 + v * e.v3 + m.v3 * md) +
      B30 * ((u * d.v4 + v * e.v4 + m.v4 * md) +
      B30 * ((u * d.v5 + v * e.v5 + m.v5 * md) +
      B30 * ((u * d.v6 + v * e.v6 + m.v6 * md) +
      B30 * ((u * d.v7 + v * e.v7 + m.v7 * md) +
      B30 * (u * d.v8 + v * e.v8 + m.v8 * md)))))))) := by
  unfold decode9
  grind

private theorem decode9_lincomb2 (u v : Int) (f g : Signed30) :
    u * decode9 f + v * decode9 g =
      (u * f.v0 + v * g.v0) +
      B30 * ((u * f.v1 + v * g.v1) +
      B30 * ((u * f.v2 + v * g.v2) +
      B30 * ((u * f.v3 + v * g.v3) +
      B30 * ((u * f.v4 + v * g.v4) +
      B30 * ((u * f.v5 + v * g.v5) +
      B30 * ((u * f.v6 + v * g.v6) +
      B30 * ((u * f.v7 + v * g.v7) +
      B30 * (u * f.v8 + v * g.v8)))))))) := by
  unfold decode9
  grind

private theorem decode9_add_signed (r m : Signed30) (add : Bool) (neg : Bool) :
    (if neg then -(decode9 r + (if add then decode9 m else 0))
            else (decode9 r + (if add then decode9 m else 0))) =
      (let f := fun a b => if neg then -(a + (if add then b else 0)) else (a + (if add then b else 0))
       f r.v0 m.v0 +
       B30 * (f r.v1 m.v1 +
       B30 * (f r.v2 m.v2 +
       B30 * (f r.v3 m.v3 +
       B30 * (f r.v4 m.v4 +
       B30 * (f r.v5 m.v5 +
       B30 * (f r.v6 m.v6 +
       B30 * (f r.v7 m.v7 +
       B30 * f r.v8 m.v8)))))))) := by
  cases add <;> cases neg <;> unfold decode9 <;> dsimp only <;> grind

/-- Top-limb (`i = 8`) exact `Int64`/`Int32` non-overflow check for `sg30_update_de_30`
    (`safegcd30.mbt:405-412`). -/
def updateDeTopLimbStepSafe (carry u v d8 e8 m8 md : Int) : Prop :=
  let p1 := u * d8
  let p2 := v * e8
  let p3 := m8 * md
  let s1 := carry + p1
  let s2 := s1 + p2
  let s3 := s2 + p3
  let out7 := s3 % B30
  let out8 := s3 / B30
  int64InRange p1 ∧ int64InRange p2 ∧ int64InRange p3 ∧
  int64InRange s1 ∧ int64InRange s2 ∧ int64InRange s3 ∧
  lowerLimbInRange out7 ∧ int32InRange out8

theorem update_de_top_limb_step_safe (carry u v d8 e8 m8 md : Int)
    (hCarry : (carry.natAbs : Int) ≤ 4 * B30)
    (hMat : (u.natAbs : Int) + (v.natAbs : Int) ≤ B30)
    (hd8 : topLimbInRange d8)
    (he8 : topLimbInRange e8)
    (hm8 : 0 ≤ m8 ∧ m8 < 65536)
    (hmd : (md.natAbs : Int) < 2 * B30) :
    updateDeTopLimbStepSafe carry u v d8 e8 m8 md := by
  unfold updateDeTopLimbStepSafe int64InRange int32InRange lowerLimbInRange topLimbInRange at *
  dsimp only
  have hu : (u.natAbs : Int) ≤ B30 := by omega
  have hv : (v.natAbs : Int) ≤ B30 := by omega
  have hp1 : ((u * d8).natAbs : Int) ≤ B30 * 131072 := by
    rw [Int.natAbs_mul, Int.natCast_mul]
    exact Int.mul_le_mul hu (by omega) (Int.natCast_nonneg _) (by omega)
  have hp2 : ((v * e8).natAbs : Int) ≤ B30 * 131072 := by
    rw [Int.natAbs_mul, Int.natCast_mul]
    exact Int.mul_le_mul hv (by omega) (Int.natCast_nonneg _) (by omega)
  have hp3 : ((m8 * md).natAbs : Int) ≤ 65535 * (2 * B30 - 1) := by
    rw [Int.natAbs_mul, Int.natCast_mul]
    exact Int.mul_le_mul (by omega) (by omega) (Int.natCast_nonneg _) (by omega)
  have hout8 : -(2147483648 : Int) ≤ (carry + u * d8 + v * e8 + m8 * md) / B30 ∧
      (carry + u * d8 + v * e8 + m8 * md) / B30 < 2147483648 :=
    ediv_B30_range (carry + u * d8 + v * e8 + m8 * md) (-2147483648) 2147483648
      (by unfold B30 at *; omega) (by unfold B30 at *; omega)
  unfold B30 at *
  refine ⟨by omega, by omega, by omega, by omega, by omega, by omega, by omega, hout8⟩

/-- Full 9-limb operational trace safety for one row (`d` or `e`) of `sg30_update_de_30`
    (`safegcd30.mbt:318-413`), chaining DERIVED carries from limb `0` through top limb `8`
    and proving exact equality with `outExpected`. -/
def updateDeRow9Safe (d e : Signed30) (u v : Int) (m : ModInfo30) (outExpected : Signed30) : Prop :=
  ∃ (mdInit mdAdj md c1 c2 c3 c4 c5 c6 c7 c8 : Int),
    let cd0Raw := u * d.v0 + v * e.v0
    let s0 := 0 + u * d.v0 + v * e.v0 + m.m0 * md
    let s1 := c1 + u * d.v1 + v * e.v1 + m.m1 * md
    let s2 := c2 + u * d.v2 + v * e.v2 + m.m2 * md
    let s3 := c3 + u * d.v3 + v * e.v3 + m.m3 * md
    let s4 := c4 + u * d.v4 + v * e.v4 + m.m4 * md
    let s5 := c5 + u * d.v5 + v * e.v5 + m.m5 * md
    let s6 := c6 + u * d.v6 + v * e.v6 + m.m6 * md
    let s7 := c7 + u * d.v7 + v * e.v7 + m.m7 * md
    let s8 := c8 + u * d.v8 + v * e.v8 + m.m8 * md
    mdInit = (if d.v8 < 0 then u else 0) + (if e.v8 < 0 then v else 0) ∧
    mdAdj = (((m.inv30 : Int) * (cd0Raw % (2 ^ 32)) + mdInit) % (2 ^ 32)) % B30 ∧
    md = mdInit - mdAdj ∧
    c1 = s0 / B30 ∧ c2 = s1 / B30 ∧ c3 = s2 / B30 ∧ c4 = s3 / B30 ∧
    c5 = s4 / B30 ∧ c6 = s5 / B30 ∧ c7 = s6 / B30 ∧ c8 = s7 / B30 ∧
    int32InRange u ∧ int32InRange v ∧
    int32InRange mdInit ∧ int32InRange mdAdj ∧ int32InRange md ∧
    (md.natAbs : Int) ≤ 2 * B30 - 1 ∧
    mdAdj = ((m.inv30 : Int) * cd0Raw + mdInit) % B30 ∧
    s0 % B30 = 0 ∧
    updateDeLimbStepSafe 0 u v d.v0 e.v0 m.m0 md ∧
    updateDeLimbStepSafe c1 u v d.v1 e.v1 m.m1 md ∧
    updateDeLimbStepSafe c2 u v d.v2 e.v2 m.m2 md ∧
    updateDeLimbStepSafe c3 u v d.v3 e.v3 m.m3 md ∧
    updateDeLimbStepSafe c4 u v d.v4 e.v4 m.m4 md ∧
    updateDeLimbStepSafe c5 u v d.v5 e.v5 m.m5 md ∧
    updateDeLimbStepSafe c6 u v d.v6 e.v6 m.m6 md ∧
    updateDeLimbStepSafe c7 u v d.v7 e.v7 m.m7 md ∧
    updateDeTopLimbStepSafe c8 u v d.v8 e.v8 m.m8 md ∧
    ({ v0 := s1 % B30, v1 := s2 % B30, v2 := s3 % B30, v3 := s4 % B30
       v4 := s5 % B30, v5 := s6 % B30, v6 := s7 % B30, v7 := s8 % B30, v8 := s8 / B30 } : Signed30)
      = outExpected ∧
    signed30Valid outExpected

/-- Full 9-limb operational trace safety for both rows (`d`, `e`) of `sg30_update_de_30`. -/
def updateDe9Safe (d e : Signed30) (T : Mat2) (m : ModInfo30)
    (dOutExpected eOutExpected : Signed30) : Prop :=
  updateDeRow9Safe d e T.u T.v m dOutExpected ∧
  updateDeRow9Safe d e T.q T.r m eOutExpected

private theorem update_de_row9_safe (c : SafeGcdModulus) (dVal eVal u v : Int)
    (hMat : (u.natAbs : Int) + (v.natAbs : Int) ≤ B30)
    (hdLo : -(2 * modVal c) < dVal) (hdHi : dVal < modVal c)
    (heLo : -(2 * modVal c) < eVal) (heHi : eVal < modVal c) :
    let m := modInfo c
    let mInit := (if dVal < 0 then u else 0) + (if eVal < 0 then v else 0)
    let c0 := u * dVal + v * eVal
    let mAdj := ((m.inv30 : Int) * c0 + mInit) % B30
    let mf := mInit - mAdj
    let v' := (c0 + modVal c * mf) / B30
    updateDeRow9Safe (encode9 dVal) (encode9 eVal) u v m (encode9 v') := by
  have hmPos : 0 < modVal c := modVal_pos c
  have hmLt : modVal c < 2 ^ 256 := modVal_lt_pow256 c
  have hInv30 : (modVal c * ((modInfo c).inv30 : Int)) % B30 = 1 := modInfo_inv30_int_correct c
  have hmDec : decode9 (modInfo c).toSigned30 = modVal c := modInfo_decode_eq_standard c
  have hmLimbs := modInfo_limbs_in_range c
  have hdValid : signed30Valid (encode9 dVal) :=
    encode9_valid_of_bounds dVal (by omega) (by omega)
  have heValid : signed30Valid (encode9 eVal) :=
    encode9_valid_of_bounds eVal (by omega) (by omega)
  have hdDec : decode9 (encode9 dVal) = dVal := decode9_encode9 dVal
  have heDec : decode9 (encode9 eVal) = eVal := decode9_encode9 eVal
  have hdSign : (encode9 dVal).v8 < 0 ↔ dVal < 0 := by
    simpa [hdDec] using signed30_sign_bit_exact (encode9 dVal)
      hdValid.1 hdValid.2.1 hdValid.2.2.1 hdValid.2.2.2.1
      hdValid.2.2.2.2.1 hdValid.2.2.2.2.2.1 hdValid.2.2.2.2.2.2.1 hdValid.2.2.2.2.2.2.2.1
  have heSign : (encode9 eVal).v8 < 0 ↔ eVal < 0 := by
    simpa [heDec] using signed30_sign_bit_exact (encode9 eVal)
      heValid.1 heValid.2.1 heValid.2.2.1 heValid.2.2.2.1
      heValid.2.2.2.2.1 heValid.2.2.2.2.2.1 heValid.2.2.2.2.2.2.1 heValid.2.2.2.2.2.2.2.1
  have hOneRow := updateDE_one_row dVal eVal (modVal c) ((modInfo c).inv30 : Int) u v
    hmPos hInv30 hMat hdLo hdHi heLo heHi
  rcases hOneRow with ⟨hExactV, hMfBound, hvLo, hvHi⟩
  have hWrap := unsigned32_wrap_and_mask_exact u ((modInfo c).inv30 : Int)
    (u * (encode9 dVal).v0 + v * (encode9 eVal).v0)
    ((if (encode9 dVal).v8 < 0 then u else 0) + (if (encode9 eVal).v8 < 0 then v else 0))
    (by omega)
  have hVRange := unsigned32_wrap_and_mask_exact v ((modInfo c).inv30 : Int) 0 0 (by omega)
  have hd0Eq : (encode9 dVal).v0 = dVal % B30 := rfl
  have he0Eq : (encode9 eVal).v0 = eVal % B30 := rfl
  have hModInitEq :
      (if (encode9 dVal).v8 < 0 then u else 0) + (if (encode9 eVal).v8 < 0 then v else 0) =
      (if dVal < 0 then u else 0) + (if eVal < 0 then v else 0) := by
    simp only [hdSign, heSign]
  have hCd0Mod : (u * (encode9 dVal).v0 + v * (encode9 eVal).v0) % B30 =
      (u * dVal + v * eVal) % B30 := by
    rw [hd0Eq, he0Eq, Int.add_emod, Int.mul_emod u (dVal % B30), Int.emod_emod, ← Int.mul_emod,
        Int.mul_emod v (eVal % B30), Int.emod_emod, ← Int.mul_emod, ← Int.add_emod]
  have hMdAdjEq :
      (((modInfo c).inv30 : Int) * (u * (encode9 dVal).v0 + v * (encode9 eVal).v0) +
       ((if (encode9 dVal).v8 < 0 then u else 0) + (if (encode9 eVal).v8 < 0 then v else 0))) % B30 =
      (((modInfo c).inv30 : Int) * (u * dVal + v * eVal) +
       ((if dVal < 0 then u else 0) + (if eVal < 0 then v else 0))) % B30 := by
    rw [hModInitEq, Int.add_emod, Int.mul_emod ((modInfo c).inv30 : Int), hCd0Mod,
        ← Int.mul_emod, ← Int.add_emod]
  unfold updateDeRow9Safe
  dsimp only
  let m := modInfo c
  let d := encode9 dVal
  let e := encode9 eVal
  let mdInit := (if d.v8 < 0 then u else 0) + (if e.v8 < 0 then v else 0)
  let cd0Raw := u * d.v0 + v * e.v0
  let mdAdj := (((m.inv30 : Int) * (cd0Raw % (2 ^ 32)) + mdInit) % (2 ^ 32)) % B30
  let md := mdInit - mdAdj
  have hWrapEq : mdAdj = ((m.inv30 : Int) * cd0Raw + mdInit) % B30 := hWrap.2
  have hMdEqMf : md =
      ((if dVal < 0 then u else 0) + (if eVal < 0 then v else 0)) -
      (((m.inv30 : Int) * (u * dVal + v * eVal) +
        ((if dVal < 0 then u else 0) + (if eVal < 0 then v else 0))) % B30) := by
    show mdInit - mdAdj = _
    rw [hWrapEq, hMdAdjEq]
    dsimp only [mdInit, d, e]
    rw [hModInitEq]
  have hMdBound : (md.natAbs : Int) < 2 * B30 := by rw [hMdEqMf]; exact hMfBound
  have hMdInitRange : int32InRange mdInit := by
    unfold int32InRange B30 at *
    show -(2147483648 : Int) ≤ (if d.v8 < 0 then u else 0) + (if e.v8 < 0 then v else 0) ∧
         (if d.v8 < 0 then u else 0) + (if e.v8 < 0 then v else 0) < 2147483648
    by_cases h1 : d.v8 < 0 <;> by_cases h2 : e.v8 < 0 <;> simp only [h1, h2, ↓reduceIte] <;> omega
  have hMdAdjRange : int32InRange mdAdj := by
    have hB_pos : (0 : Int) < B30 := by decide
    have hlo : 0 ≤ mdAdj := Int.emod_nonneg _ (by omega)
    have hhi : mdAdj < B30 := Int.emod_lt_of_pos _ hB_pos
    unfold int32InRange B30 at *; omega
  have hMdRange : int32InRange md := by
    unfold int32InRange B30 at *; omega
  -- Limb 0 divisibility by B30: s0 ≡ u*dVal + v*eVal + modVal c * md = B30 * v' ≡ 0 (mod B30).
  let s0 := 0 + u * d.v0 + v * e.v0 + m.m0 * md
  have hs0Div : s0 % B30 = 0 := by
    have hm0Mod : m.m0 % B30 = (modVal c) % B30 := by
      rw [← hmDec]
      unfold ModInfo30.toSigned30 decode9
      dsimp only
      rw [Int.add_mul_emod_self_left]
    have hEqMod : s0 % B30 = (u * dVal + v * eVal + modVal c * md) % B30 := by
      have h1 : s0 = (u * d.v0 + v * e.v0) + md * m.m0 := by
        show 0 + u * d.v0 + v * e.v0 + m.m0 * md = (u * d.v0 + v * e.v0) + md * m.m0
        rw [Int.zero_add, Int.mul_comm m.m0 md]
      have h2 : u * dVal + v * eVal + modVal c * md = (u * dVal + v * eVal) + md * modVal c := by
        rw [Int.mul_comm (modVal c) md]
      rw [h1, h2, Int.add_emod, hCd0Mod, Int.mul_emod md m.m0, hm0Mod, ← Int.mul_emod, ← Int.add_emod]
    rw [hEqMod, hMdEqMf, ← hExactV, Int.mul_emod_right]
  -- Chain derived carries from limb 0 through limb 8!
  have hStep0 := update_de_limb_step_safe 0 u v d.v0 e.v0 m.m0 md
    (by decide) hMat hdValid.1 heValid.1 hmLimbs.1 hMdBound
  let c1 := s0 / B30
  have hStep1 := update_de_limb_step_safe c1 u v d.v1 e.v1 m.m1 md
    hStep0.2.2.2.2.2.2.1 hMat hdValid.2.1 heValid.2.1 hmLimbs.2.1 hMdBound
  let s1 := c1 + u * d.v1 + v * e.v1 + m.m1 * md; let c2 := s1 / B30
  have hStep2 := update_de_limb_step_safe c2 u v d.v2 e.v2 m.m2 md
    hStep1.2.2.2.2.2.2.1 hMat hdValid.2.2.1 heValid.2.2.1 hmLimbs.2.2.1 hMdBound
  let s2 := c2 + u * d.v2 + v * e.v2 + m.m2 * md; let c3 := s2 / B30
  have hStep3 := update_de_limb_step_safe c3 u v d.v3 e.v3 m.m3 md
    hStep2.2.2.2.2.2.2.1 hMat hdValid.2.2.2.1 heValid.2.2.2.1 hmLimbs.2.2.2.1 hMdBound
  let s3 := c3 + u * d.v3 + v * e.v3 + m.m3 * md; let c4 := s3 / B30
  have hStep4 := update_de_limb_step_safe c4 u v d.v4 e.v4 m.m4 md
    hStep3.2.2.2.2.2.2.1 hMat hdValid.2.2.2.2.1 heValid.2.2.2.2.1 hmLimbs.2.2.2.2.1 hMdBound
  let s4 := c4 + u * d.v4 + v * e.v4 + m.m4 * md; let c5 := s4 / B30
  have hStep5 := update_de_limb_step_safe c5 u v d.v5 e.v5 m.m5 md
    hStep4.2.2.2.2.2.2.1 hMat hdValid.2.2.2.2.2.1 heValid.2.2.2.2.2.1 hmLimbs.2.2.2.2.2.1 hMdBound
  let s5 := c5 + u * d.v5 + v * e.v5 + m.m5 * md; let c6 := s5 / B30
  have hStep6 := update_de_limb_step_safe c6 u v d.v6 e.v6 m.m6 md
    hStep5.2.2.2.2.2.2.1 hMat hdValid.2.2.2.2.2.2.1 heValid.2.2.2.2.2.2.1 hmLimbs.2.2.2.2.2.2.1 hMdBound
  let s6 := c6 + u * d.v6 + v * e.v6 + m.m6 * md; let c7 := s6 / B30
  have hStep7 := update_de_limb_step_safe c7 u v d.v7 e.v7 m.m7 md
    hStep6.2.2.2.2.2.2.1 hMat hdValid.2.2.2.2.2.2.2.1 heValid.2.2.2.2.2.2.2.1 hmLimbs.2.2.2.2.2.2.2.1 hMdBound
  let s7 := c7 + u * d.v7 + v * e.v7 + m.m7 * md; let c8 := s7 / B30
  have hStep8 := update_de_top_limb_step_safe c8 u v d.v8 e.v8 m.m8 md
    hStep7.2.2.2.2.2.2.1 hMat hdValid.2.2.2.2.2.2.2.2 heValid.2.2.2.2.2.2.2.2 hmLimbs.2.2.2.2.2.2.2.2 hMdBound
  let s8 := c8 + u * d.v8 + v * e.v8 + m.m8 * md
  let out : Signed30 :=
    { v0 := s1 % B30, v1 := s2 % B30, v2 := s3 % B30, v3 := s4 % B30
      v4 := s5 % B30, v5 := s6 % B30, v6 := s7 % B30, v7 := s8 % B30, v8 := s8 / B30 }
  -- Telescope 9 limbs back to exact integer value v'.
  have hTele : B30 * decode9 out = u * dVal + v * eVal + modVal c * md := by
    have ht := telescope9_shift_exact s0 s1 s2 s3 s4 s5 s6 s7 s8
      (u * d.v0 + v * e.v0 + m.m0 * md) (u * d.v1 + v * e.v1 + m.m1 * md)
      (u * d.v2 + v * e.v2 + m.m2 * md) (u * d.v3 + v * e.v3 + m.m3 * md)
      (u * d.v4 + v * e.v4 + m.m4 * md) (u * d.v5 + v * e.v5 + m.m5 * md)
      (u * d.v6 + v * e.v6 + m.m6 * md) (u * d.v7 + v * e.v7 + m.m7 * md)
      (u * d.v8 + v * e.v8 + m.m8 * md)
      (by omega) hs0Div (by omega) (by omega) (by omega) (by omega)
      (by omega) (by omega) (by omega) (by omega)
    have hlc : u * decode9 d + v * decode9 e + md * decode9 m.toSigned30 =
        (u * d.v0 + v * e.v0 + m.m0 * md) +
        B30 * ((u * d.v1 + v * e.v1 + m.m1 * md) +
        B30 * ((u * d.v2 + v * e.v2 + m.m2 * md) +
        B30 * ((u * d.v3 + v * e.v3 + m.m3 * md) +
        B30 * ((u * d.v4 + v * e.v4 + m.m4 * md) +
        B30 * ((u * d.v5 + v * e.v5 + m.m5 * md) +
        B30 * ((u * d.v6 + v * e.v6 + m.m6 * md) +
        B30 * ((u * d.v7 + v * e.v7 + m.m7 * md) +
        B30 * (u * d.v8 + v * e.v8 + m.m8 * md)))))))) :=
      decode9_lincomb3 u v md d e m.toSigned30
    rw [ht, ← hlc, hdDec, heDec, hmDec, Int.mul_comm md (modVal c)]
  have hDecOut : decode9 out =
      (u * dVal + v * eVal + modVal c *
        (((if dVal < 0 then u else 0) + (if eVal < 0 then v else 0)) -
         (((m.inv30 : Int) * (u * dVal + v * eVal) +
           ((if dVal < 0 then u else 0) + (if eVal < 0 then v else 0))) % B30))) / B30 := by
    have hB_ne : B30 ≠ 0 := by decide
    have hEqMul : B30 * decode9 out = B30 *
        ((u * dVal + v * eVal + modVal c *
          (((if dVal < 0 then u else 0) + (if eVal < 0 then v else 0)) -
           (((m.inv30 : Int) * (u * dVal + v * eVal) +
             ((if dVal < 0 then u else 0) + (if eVal < 0 then v else 0))) % B30))) / B30) := by
      rw [hTele, hMdEqMf, hExactV]
    exact Int.eq_of_mul_eq_mul_left hB_ne hEqMul
  have hOutEq : out = encode9 ((u * dVal + v * eVal + modVal c *
      (((if dVal < 0 then u else 0) + (if eVal < 0 then v else 0)) -
       (((m.inv30 : Int) * (u * dVal + v * eVal) +
         ((if dVal < 0 then u else 0) + (if eVal < 0 then v else 0))) % B30))) / B30) := by
    rw [← hDecOut]
    exact (encode9_decode9_of_lower out
      hStep1.2.2.2.2.2.2.2 hStep2.2.2.2.2.2.2.2 hStep3.2.2.2.2.2.2.2 hStep4.2.2.2.2.2.2.2
      hStep5.2.2.2.2.2.2.2 hStep6.2.2.2.2.2.2.2 hStep7.2.2.2.2.2.2.2 hStep8.2.2.2.2.2.2.1).symm
  have hOutValid : signed30Valid (encode9 (((u * dVal + v * eVal) + modVal c *
      (((if dVal < 0 then u else 0) + (if eVal < 0 then v else 0)) -
       (((m.inv30 : Int) * (u * dVal + v * eVal) +
         ((if dVal < 0 then u else 0) + (if eVal < 0 then v else 0))) % B30))) / B30)) :=
    encode9_valid_of_bounds _ (Int.lt_trans (by omega) hvLo) (Int.lt_trans hvHi hmLt)
  exact ⟨mdInit, mdAdj, md, c1, c2, c3, c4, c5, c6, c7, c8,
    rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl,
    hWrap.1, hVRange.1, hMdInitRange, hMdAdjRange, hMdRange, by omega,
    hWrapEq, hs0Div, hStep0, hStep1, hStep2, hStep3, hStep4, hStep5, hStep6, hStep7, hStep8,
    hOutEq, hOutValid⟩

/-- Exact site-by-site `Int64` non-overflow check for lower limbs `0..7` of
    `sg30_update_fg_30_ct` (`safegcd30.mbt:433-499`). -/
def updateFgLimbStepSafe (carry u v fi gi : Int) : Prop :=
  let p1 := u * fi
  let p2 := v * gi
  let s1 := carry + p1
  let s2 := s1 + p2
  let nextCarry := s2 / B30
  int64InRange p1 ∧ int64InRange p2 ∧
  int64InRange s1 ∧ int64InRange s2 ∧
  (nextCarry.natAbs : Int) ≤ 2 * B30 ∧
  lowerLimbInRange (s2 % B30)

/-- Top-limb (`i = 8`) exact `Int64`/`Int32` non-overflow check for `sg30_update_fg_30_ct`
    (`safegcd30.mbt:501-508`). -/
def updateFgTopLimbStepSafe (carry u v f8 g8 : Int) : Prop :=
  let p1 := u * f8
  let p2 := v * g8
  let s1 := carry + p1
  let s2 := s1 + p2
  int64InRange p1 ∧ int64InRange p2 ∧
  int64InRange s1 ∧ int64InRange s2 ∧
  lowerLimbInRange (s2 % B30) ∧ int32InRange (s2 / B30)

theorem update_fg_limb_step_safe (carry u v fi gi : Int)
    (hCarry : (carry.natAbs : Int) ≤ 2 * B30)
    (hMat : (u.natAbs : Int) + (v.natAbs : Int) ≤ B30)
    (hfi : lowerLimbInRange fi)
    (hgi : lowerLimbInRange gi) :
    updateFgLimbStepSafe carry u v fi gi := by
  unfold updateFgLimbStepSafe int64InRange lowerLimbInRange at *
  have hB : B30 = 1073741824 := rfl
  have hu : (u.natAbs : Int) ≤ B30 := by omega
  have hv : (v.natAbs : Int) ≤ B30 := by omega
  have hp1 : ((u * fi).natAbs : Int) ≤ B30 * (B30 - 1) := by
    rw [Int.natAbs_mul, Int.natCast_mul]
    exact Int.mul_le_mul hu (by omega) (Int.natCast_nonneg _) (by omega)
  have hp2 : ((v * gi).natAbs : Int) ≤ B30 * (B30 - 1) := by
    rw [Int.natAbs_mul, Int.natCast_mul]
    exact Int.mul_le_mul hv (by omega) (Int.natCast_nonneg _) (by omega)
  have hp12 : ((u * fi + v * gi).natAbs : Int) ≤ B30 * (B30 - 1) := by
    have ha : ((u * fi).natAbs : Int) ≤ (u.natAbs : Int) * (B30 - 1) := by
      rw [Int.natAbs_mul, Int.natCast_mul]
      exact Int.mul_le_mul_of_nonneg_left (by omega) (Int.natCast_nonneg _)
    have hb : ((v * gi).natAbs : Int) ≤ (v.natAbs : Int) * (B30 - 1) := by
      rw [Int.natAbs_mul, Int.natCast_mul]
      exact Int.mul_le_mul_of_nonneg_left (by omega) (Int.natCast_nonneg _)
    have htri : ((u * fi + v * gi).natAbs : Int) ≤
        ((u * fi).natAbs : Int) + ((v * gi).natAbs : Int) := by omega
    have hsum : ((u.natAbs : Int) + (v.natAbs : Int)) * (B30 - 1) ≤ B30 * (B30 - 1) :=
      Int.mul_le_mul_of_nonneg_right hMat (by omega)
    calc ((u * fi + v * gi).natAbs : Int)
        ≤ ((u * fi).natAbs : Int) + ((v * gi).natAbs : Int) := htri
      _ ≤ (u.natAbs : Int) * (B30 - 1) + (v.natAbs : Int) * (B30 - 1) := Int.add_le_add ha hb
      _ = ((u.natAbs : Int) + (v.natAbs : Int)) * (B30 - 1) := by rw [Int.add_mul]
      _ ≤ B30 * (B30 - 1) := hsum
  have hs2_abs : ((carry + u * fi + v * gi).natAbs : Int) ≤ 2 * B30 + B30 * (B30 - 1) := by
    have hrearr : carry + u * fi + v * gi = carry + (u * fi + v * gi) := by omega
    rw [hrearr]; omega
  rw [hB] at *
  refine ⟨by omega, by omega, by omega, by omega, by omega, by omega⟩

theorem update_fg_top_limb_step_safe (carry u v f8 g8 : Int)
    (hCarry : (carry.natAbs : Int) ≤ 2 * B30)
    (hMat : (u.natAbs : Int) + (v.natAbs : Int) ≤ B30)
    (hf8 : topLimbInRange f8)
    (hg8 : topLimbInRange g8) :
    updateFgTopLimbStepSafe carry u v f8 g8 := by
  unfold updateFgTopLimbStepSafe int64InRange int32InRange lowerLimbInRange topLimbInRange at *
  dsimp only
  have hu : (u.natAbs : Int) ≤ B30 := by omega
  have hv : (v.natAbs : Int) ≤ B30 := by omega
  have hp1 : ((u * f8).natAbs : Int) ≤ B30 * 131072 := by
    rw [Int.natAbs_mul, Int.natCast_mul]
    exact Int.mul_le_mul hu (by omega) (Int.natCast_nonneg _) (by omega)
  have hp2 : ((v * g8).natAbs : Int) ≤ B30 * 131072 := by
    rw [Int.natAbs_mul, Int.natCast_mul]
    exact Int.mul_le_mul hv (by omega) (Int.natCast_nonneg _) (by omega)
  have hout8 : -(2147483648 : Int) ≤ (carry + u * f8 + v * g8) / B30 ∧
      (carry + u * f8 + v * g8) / B30 < 2147483648 :=
    ediv_B30_range (carry + u * f8 + v * g8) (-2147483648) 2147483648
      (by unfold B30 at *; omega) (by unfold B30 at *; omega)
  unfold B30 at *
  refine ⟨by omega, by omega, by omega, by omega, by omega, hout8⟩

/-- Full 9-limb operational trace safety for one row (`f` or `g`) of `sg30_update_fg_30_ct`
    (`safegcd30.mbt:420-509`), chaining DERIVED carries from limb `0` through top limb `8`. -/
def updateFgRow9Safe (f g : Signed30) (u v : Int) (outExpected : Signed30) : Prop :=
  ∃ (c1 c2 c3 c4 c5 c6 c7 c8 : Int),
    let s0 := 0 + u * f.v0 + v * g.v0
    let s1 := c1 + u * f.v1 + v * g.v1
    let s2 := c2 + u * f.v2 + v * g.v2
    let s3 := c3 + u * f.v3 + v * g.v3
    let s4 := c4 + u * f.v4 + v * g.v4
    let s5 := c5 + u * f.v5 + v * g.v5
    let s6 := c6 + u * f.v6 + v * g.v6
    let s7 := c7 + u * f.v7 + v * g.v7
    let s8 := c8 + u * f.v8 + v * g.v8
    c1 = s0 / B30 ∧ c2 = s1 / B30 ∧ c3 = s2 / B30 ∧ c4 = s3 / B30 ∧
    c5 = s4 / B30 ∧ c6 = s5 / B30 ∧ c7 = s6 / B30 ∧ c8 = s7 / B30 ∧
    s0 % B30 = 0 ∧
    updateFgLimbStepSafe 0 u v f.v0 g.v0 ∧
    updateFgLimbStepSafe c1 u v f.v1 g.v1 ∧
    updateFgLimbStepSafe c2 u v f.v2 g.v2 ∧
    updateFgLimbStepSafe c3 u v f.v3 g.v3 ∧
    updateFgLimbStepSafe c4 u v f.v4 g.v4 ∧
    updateFgLimbStepSafe c5 u v f.v5 g.v5 ∧
    updateFgLimbStepSafe c6 u v f.v6 g.v6 ∧
    updateFgLimbStepSafe c7 u v f.v7 g.v7 ∧
    updateFgTopLimbStepSafe c8 u v f.v8 g.v8 ∧
    ({ v0 := s1 % B30, v1 := s2 % B30, v2 := s3 % B30, v3 := s4 % B30
       v4 := s5 % B30, v5 := s6 % B30, v6 := s7 % B30, v7 := s8 % B30, v8 := s8 / B30 } : Signed30)
      = outExpected ∧
    signed30Valid outExpected

/-- Full 9-limb operational trace safety for both rows (`f`, `g`) of `sg30_update_fg_30_ct`. -/
def updateFg9Safe (f g : Signed30) (T : Mat2) (fOutExpected gOutExpected : Signed30) : Prop :=
  updateFgRow9Safe f g T.u T.v fOutExpected ∧
  updateFgRow9Safe f g T.q T.r gOutExpected

private theorem update_fg_row9_safe (fVal gVal u v outVal : Int)
    (hMat : (u.natAbs : Int) + (v.natAbs : Int) ≤ B30)
    (hfLo : -(2 * (2 ^ 256 : Int)) < fVal) (hfHi : fVal < (2 ^ 256 : Int))
    (hgLo : -(2 * (2 ^ 256 : Int)) < gVal) (hgHi : gVal < (2 ^ 256 : Int))
    (hoLo : -(2 * (2 ^ 256 : Int)) < outVal) (hoHi : outVal < (2 ^ 256 : Int))
    (hExact : u * fVal + v * gVal = B30 * outVal) :
    updateFgRow9Safe (encode9 fVal) (encode9 gVal) u v (encode9 outVal) := by
  have hfValid : signed30Valid (encode9 fVal) := encode9_valid_of_bounds fVal hfLo hfHi
  have hgValid : signed30Valid (encode9 gVal) := encode9_valid_of_bounds gVal hgLo hgHi
  have hfDec : decode9 (encode9 fVal) = fVal := decode9_encode9 fVal
  have hgDec : decode9 (encode9 gVal) = gVal := decode9_encode9 gVal
  unfold updateFgRow9Safe
  dsimp only
  let f := encode9 fVal
  let g := encode9 gVal
  let s0 := 0 + u * f.v0 + v * g.v0
  have hs0Div : s0 % B30 = 0 := by
    have hf0 : f.v0 = fVal % B30 := rfl
    have hg0 : g.v0 = gVal % B30 := rfl
    have h1 : s0 = u * f.v0 + v * g.v0 := by omega
    rw [h1, hf0, hg0, Int.add_emod, Int.mul_emod u (fVal % B30), Int.emod_emod, ← Int.mul_emod,
        Int.mul_emod v (gVal % B30), Int.emod_emod, ← Int.mul_emod, ← Int.add_emod,
        hExact, Int.mul_emod_right]
  have hStep0 := update_fg_limb_step_safe 0 u v f.v0 g.v0 (by decide) hMat hfValid.1 hgValid.1
  let c1 := s0 / B30
  have hStep1 := update_fg_limb_step_safe c1 u v f.v1 g.v1 hStep0.2.2.2.2.1 hMat hfValid.2.1 hgValid.2.1
  let s1 := c1 + u * f.v1 + v * g.v1; let c2 := s1 / B30
  have hStep2 := update_fg_limb_step_safe c2 u v f.v2 g.v2 hStep1.2.2.2.2.1 hMat hfValid.2.2.1 hgValid.2.2.1
  let s2 := c2 + u * f.v2 + v * g.v2; let c3 := s2 / B30
  have hStep3 := update_fg_limb_step_safe c3 u v f.v3 g.v3 hStep2.2.2.2.2.1 hMat hfValid.2.2.2.1 hgValid.2.2.2.1
  let s3 := c3 + u * f.v3 + v * g.v3; let c4 := s3 / B30
  have hStep4 := update_fg_limb_step_safe c4 u v f.v4 g.v4 hStep3.2.2.2.2.1 hMat hfValid.2.2.2.2.1 hgValid.2.2.2.2.1
  let s4 := c4 + u * f.v4 + v * g.v4; let c5 := s4 / B30
  have hStep5 := update_fg_limb_step_safe c5 u v f.v5 g.v5 hStep4.2.2.2.2.1 hMat hfValid.2.2.2.2.2.1 hgValid.2.2.2.2.2.1
  let s5 := c5 + u * f.v5 + v * g.v5; let c6 := s5 / B30
  have hStep6 := update_fg_limb_step_safe c6 u v f.v6 g.v6 hStep5.2.2.2.2.1 hMat hfValid.2.2.2.2.2.2.1 hgValid.2.2.2.2.2.2.1
  let s6 := c6 + u * f.v6 + v * g.v6; let c7 := s6 / B30
  have hStep7 := update_fg_limb_step_safe c7 u v f.v7 g.v7 hStep6.2.2.2.2.1 hMat hfValid.2.2.2.2.2.2.2.1 hgValid.2.2.2.2.2.2.2.1
  let s7 := c7 + u * f.v7 + v * g.v7; let c8 := s7 / B30
  have hStep8 := update_fg_top_limb_step_safe c8 u v f.v8 g.v8 hStep7.2.2.2.2.1 hMat hfValid.2.2.2.2.2.2.2.2 hgValid.2.2.2.2.2.2.2.2
  let s8 := c8 + u * f.v8 + v * g.v8
  let out : Signed30 :=
    { v0 := s1 % B30, v1 := s2 % B30, v2 := s3 % B30, v3 := s4 % B30
      v4 := s5 % B30, v5 := s6 % B30, v6 := s7 % B30, v7 := s8 % B30, v8 := s8 / B30 }
  have hTele : B30 * decode9 out = B30 * outVal := by
    have ht := telescope9_shift_exact s0 s1 s2 s3 s4 s5 s6 s7 s8
      (u * f.v0 + v * g.v0) (u * f.v1 + v * g.v1) (u * f.v2 + v * g.v2)
      (u * f.v3 + v * g.v3) (u * f.v4 + v * g.v4) (u * f.v5 + v * g.v5)
      (u * f.v6 + v * g.v6) (u * f.v7 + v * g.v7) (u * f.v8 + v * g.v8)
      (by omega) hs0Div (by omega) (by omega) (by omega) (by omega)
      (by omega) (by omega) (by omega) (by omega)
    have hlc := decode9_lincomb2 u v f g
    rw [ht, ← hlc, hfDec, hgDec, hExact]
  have hDecOut : decode9 out = outVal := Int.eq_of_mul_eq_mul_left (by decide : B30 ≠ 0) hTele
  have hOutEq : out = encode9 outVal := by
    rw [← hDecOut]
    exact (encode9_decode9_of_lower out
      hStep1.2.2.2.2.2 hStep2.2.2.2.2.2 hStep3.2.2.2.2.2 hStep4.2.2.2.2.2
      hStep5.2.2.2.2.2 hStep6.2.2.2.2.2 hStep7.2.2.2.2.2 hStep8.2.2.2.2.1).symm
  have hOutValid : signed30Valid (encode9 outVal) := encode9_valid_of_bounds outVal hoLo hoHi
  exact ⟨c1, c2, c3, c4, c5, c6, c7, c8,
    rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl,
    hs0Div, hStep0, hStep1, hStep2, hStep3, hStep4, hStep5, hStep6, hStep7, hStep8,
    hOutEq, hOutValid⟩

/-- Exact site-by-site `Int32` non-overflow check for Pass-2 carry propagation of
    `sg30_normalize_30` (`safegcd30.mbt:601-627`). -/
def normalizePass2StepSafe (ri mi carryIn : Int) (add2 : Bool) : Prop :=
  let r1 := ri + (if add2 then mi else 0)
  let r2 := r1 + carryIn
  let carryOut := r2 / B30
  int32InRange r1 ∧ int32InRange r2 ∧
  (0 ≤ carryOut ∧ carryOut ≤ 1) ∧
  lowerLimbInRange (r2 % B30)

/-- Full 9-limb Pass-1 + Pass-2 operational trace safety for `sg30_normalize_30`
    (`safegcd30.mbt:551-638`), chaining DERIVED carries from limb `0` through top limb `8`
    on BOTH passes and proving exact equality with `outExpected`. -/
def normalize30NineLimbSafe (r : Signed30) (fSign : Int) (m : ModInfo30)
    (outExpected : Signed30) : Prop :=
  ∃ (add1 neg add2 : Bool)
    (c1 c2 c3 c4 c5 c6 c7 c8 : Int)
    (q0 q1 q2 q3 q4 q5 q6 q7 q8 : Int)
    (k1 k2 k3 k4 k5 k6 k7 k8 : Int),
    let a0 := r.v0 + (if add1 then m.m0 else 0); let b0 := if neg then -a0 else a0
    let a1 := r.v1 + (if add1 then m.m1 else 0); let b1 := if neg then -a1 else a1
    let a2 := r.v2 + (if add1 then m.m2 else 0); let b2 := if neg then -a2 else a2
    let a3 := r.v3 + (if add1 then m.m3 else 0); let b3 := if neg then -a3 else a3
    let a4 := r.v4 + (if add1 then m.m4 else 0); let b4 := if neg then -a4 else a4
    let a5 := r.v5 + (if add1 then m.m5 else 0); let b5 := if neg then -a5 else a5
    let a6 := r.v6 + (if add1 then m.m6 else 0); let b6 := if neg then -a6 else a6
    let a7 := r.v7 + (if add1 then m.m7 else 0); let b7 := if neg then -a7 else a7
    let a8 := r.v8 + (if add1 then m.m8 else 0); let b8 := if neg then -a8 else a8
    let p0 := b0 + 0;  let p1 := b1 + c1; let p2 := b2 + c2; let p3 := b3 + c3
    let p4 := b4 + c4; let p5 := b5 + c5; let p6 := b6 + c6; let p7 := b7 + c7
    let u0 := q0 + (if add2 then m.m0 else 0)
    let u1 := q1 + (if add2 then m.m1 else 0)
    let u2 := q2 + (if add2 then m.m2 else 0)
    let u3 := q3 + (if add2 then m.m3 else 0)
    let u4 := q4 + (if add2 then m.m4 else 0)
    let u5 := q5 + (if add2 then m.m5 else 0)
    let u6 := q6 + (if add2 then m.m6 else 0)
    let u7 := q7 + (if add2 then m.m7 else 0)
    let u8 := q8 + (if add2 then m.m8 else 0)
    let w0 := u0 + 0;  let w1 := u1 + k1; let w2 := u2 + k2; let w3 := u3 + k3
    let w4 := u4 + k4; let w5 := u5 + k5; let w6 := u6 + k6; let w7 := u7 + k7
    add1 = decide (r.v8 < 0) ∧
    neg = decide (fSign < 0) ∧
    q0 = p0 % B30 ∧ c1 = p0 / B30 ∧
    q1 = p1 % B30 ∧ c2 = p1 / B30 ∧
    q2 = p2 % B30 ∧ c3 = p2 / B30 ∧
    q3 = p3 % B30 ∧ c4 = p3 / B30 ∧
    q4 = p4 % B30 ∧ c5 = p4 / B30 ∧
    q5 = p5 % B30 ∧ c6 = p5 / B30 ∧
    q6 = p6 % B30 ∧ c7 = p6 / B30 ∧
    q7 = p7 % B30 ∧ c8 = p7 / B30 ∧
    q8 = b8 + c8 ∧
    add2 = decide (q8 < 0) ∧
    k1 = w0 / B30 ∧ k2 = w1 / B30 ∧ k3 = w2 / B30 ∧ k4 = w3 / B30 ∧
    k5 = w4 / B30 ∧ k6 = w5 / B30 ∧ k7 = w6 / B30 ∧ k8 = w7 / B30 ∧
    normalizePass1StepSafe r.v0 m.m0 0  add1 neg ∧
    normalizePass1StepSafe r.v1 m.m1 c1 add1 neg ∧
    normalizePass1StepSafe r.v2 m.m2 c2 add1 neg ∧
    normalizePass1StepSafe r.v3 m.m3 c3 add1 neg ∧
    normalizePass1StepSafe r.v4 m.m4 c4 add1 neg ∧
    normalizePass1StepSafe r.v5 m.m5 c5 add1 neg ∧
    normalizePass1StepSafe r.v6 m.m6 c6 add1 neg ∧
    normalizePass1StepSafe r.v7 m.m7 c7 add1 neg ∧
    int32InRange a8 ∧ int32InRange b8 ∧ int32InRange q8 ∧
    normalizePass2StepSafe q0 m.m0 0  add2 ∧
    normalizePass2StepSafe q1 m.m1 k1 add2 ∧
    normalizePass2StepSafe q2 m.m2 k2 add2 ∧
    normalizePass2StepSafe q3 m.m3 k3 add2 ∧
    normalizePass2StepSafe q4 m.m4 k4 add2 ∧
    normalizePass2StepSafe q5 m.m5 k5 add2 ∧
    normalizePass2StepSafe q6 m.m6 k6 add2 ∧
    normalizePass2StepSafe q7 m.m7 k7 add2 ∧
    int32InRange u8 ∧ int32InRange (u8 + k8) ∧
    ({ v0 := w0 % B30, v1 := w1 % B30, v2 := w2 % B30, v3 := w3 % B30
       v4 := w4 % B30, v5 := w5 % B30, v6 := w6 % B30, v7 := w7 % B30, v8 := u8 + k8 } : Signed30)
      = outExpected ∧
    signed30Valid outExpected

private theorem norm_pass1_top_bounds (r8 m8 c8 : Int) (add1 neg : Bool)
    (hr8 : topLimbInRange r8) (hm8 : 0 ≤ m8 ∧ m8 < 65536) (hc8 : -2 ≤ c8 ∧ c8 ≤ 1) :
    let a8 := r8 + (if add1 then m8 else 0)
    let b8 := if neg then -a8 else a8
    let q8 := b8 + c8
    int32InRange a8 ∧ int32InRange b8 ∧ int32InRange q8 ∧
    (-(262144 : Int) ≤ q8 ∧ q8 < 262144) := by
  unfold topLimbInRange int32InRange at *
  dsimp only
  cases add1 <;> cases neg <;> simp only [↓reduceIte, Bool.false_eq_true] <;> omega

private theorem norm_pass2_top_bounds (q8 m8 k8 : Int) (add2 : Bool)
    (hq8 : -(262144 : Int) ≤ q8 ∧ q8 < 262144) (hm8 : 0 ≤ m8 ∧ m8 < 65536)
    (hk8 : 0 ≤ k8 ∧ k8 ≤ 1) :
    let u8 := q8 + (if add2 then m8 else 0)
    let z8 := u8 + k8
    int32InRange u8 ∧ int32InRange z8 := by
  unfold int32InRange at *
  dsimp only
  cases add2 <;> simp only [↓reduceIte, Bool.false_eq_true] <;> omega

private theorem normalize30_nine_limb_safe (c : SafeGcdModulus) (dVal fVal : Int)
    (hdLo : -(2 * modVal c) < dVal) (hdHi : dVal < modVal c)
    (hfLo : -(2 * (2 ^ 256 : Int)) < fVal) (hfHi : fVal < (2 ^ 256 : Int)) :
    normalize30NineLimbSafe (encode9 dVal) (encode9 fVal).v8 (modInfo c)
      (encode9 (normalizeValue dVal fVal (modVal c))) := by
  have hmPos : 0 < modVal c := modVal_pos c
  have hmLt : modVal c < 2 ^ 256 := modVal_lt_pow256 c
  have hmDec : decode9 (modInfo c).toSigned30 = modVal c := modInfo_decode_eq_standard c
  have hmLimbs := modInfo_limbs_in_range c
  have hdValid : signed30Valid (encode9 dVal) := encode9_valid_of_bounds dVal (by omega) (by omega)
  have hfValid : signed30Valid (encode9 fVal) := encode9_valid_of_bounds fVal hfLo hfHi
  have hdDec : decode9 (encode9 dVal) = dVal := decode9_encode9 dVal
  have hfDec : decode9 (encode9 fVal) = fVal := decode9_encode9 fVal
  have hdSign : (encode9 dVal).v8 < 0 ↔ dVal < 0 := by
    simpa [hdDec] using signed30_sign_bit_exact (encode9 dVal)
      hdValid.1 hdValid.2.1 hdValid.2.2.1 hdValid.2.2.2.1
      hdValid.2.2.2.2.1 hdValid.2.2.2.2.2.1 hdValid.2.2.2.2.2.2.1 hdValid.2.2.2.2.2.2.2.1
  have hfSign : (encode9 fVal).v8 < 0 ↔ fVal < 0 := by
    simpa [hfDec] using signed30_sign_bit_exact (encode9 fVal)
      hfValid.1 hfValid.2.1 hfValid.2.2.1 hfValid.2.2.2.1
      hfValid.2.2.2.2.1 hfValid.2.2.2.2.2.1 hfValid.2.2.2.2.2.2.1 hfValid.2.2.2.2.2.2.2.1
  unfold normalize30NineLimbSafe
  dsimp only
  let r := encode9 dVal
  let m := modInfo c
  let add1 := decide (r.v8 < 0)
  let neg := decide ((encode9 fVal).v8 < 0)
  have hP0 := normalize_pass1_step_safe r.v0 m.m0 0 add1 neg hdValid.1 hmLimbs.1 (by omega)
  let b0 := if neg then -(r.v0 + if add1 then m.m0 else 0) else (r.v0 + if add1 then m.m0 else 0)
  let p0 := b0 + 0; let q0 := p0 % B30; let c1 := p0 / B30
  have hP1 := normalize_pass1_step_safe r.v1 m.m1 c1 add1 neg hdValid.2.1 hmLimbs.2.1 hP0.2.2.2.1
  let b1 := if neg then -(r.v1 + if add1 then m.m1 else 0) else (r.v1 + if add1 then m.m1 else 0)
  let p1 := b1 + c1; let q1 := p1 % B30; let c2 := p1 / B30
  have hP2 := normalize_pass1_step_safe r.v2 m.m2 c2 add1 neg hdValid.2.2.1 hmLimbs.2.2.1 hP1.2.2.2.1
  let b2 := if neg then -(r.v2 + if add1 then m.m2 else 0) else (r.v2 + if add1 then m.m2 else 0)
  let p2 := b2 + c2; let q2 := p2 % B30; let c3 := p2 / B30
  have hP3 := normalize_pass1_step_safe r.v3 m.m3 c3 add1 neg hdValid.2.2.2.1 hmLimbs.2.2.2.1 hP2.2.2.2.1
  let b3 := if neg then -(r.v3 + if add1 then m.m3 else 0) else (r.v3 + if add1 then m.m3 else 0)
  let p3 := b3 + c3; let q3 := p3 % B30; let c4 := p3 / B30
  have hP4 := normalize_pass1_step_safe r.v4 m.m4 c4 add1 neg hdValid.2.2.2.2.1 hmLimbs.2.2.2.2.1 hP3.2.2.2.1
  let b4 := if neg then -(r.v4 + if add1 then m.m4 else 0) else (r.v4 + if add1 then m.m4 else 0)
  let p4 := b4 + c4; let q4 := p4 % B30; let c5 := p4 / B30
  have hP5 := normalize_pass1_step_safe r.v5 m.m5 c5 add1 neg hdValid.2.2.2.2.2.1 hmLimbs.2.2.2.2.2.1 hP4.2.2.2.1
  let b5 := if neg then -(r.v5 + if add1 then m.m5 else 0) else (r.v5 + if add1 then m.m5 else 0)
  let p5 := b5 + c5; let q5 := p5 % B30; let c6 := p5 / B30
  have hP6 := normalize_pass1_step_safe r.v6 m.m6 c6 add1 neg hdValid.2.2.2.2.2.2.1 hmLimbs.2.2.2.2.2.2.1 hP5.2.2.2.1
  let b6 := if neg then -(r.v6 + if add1 then m.m6 else 0) else (r.v6 + if add1 then m.m6 else 0)
  let p6 := b6 + c6; let q6 := p6 % B30; let c7 := p6 / B30
  have hP7 := normalize_pass1_step_safe r.v7 m.m7 c7 add1 neg hdValid.2.2.2.2.2.2.2.1 hmLimbs.2.2.2.2.2.2.2.1 hP6.2.2.2.1
  let b7 := if neg then -(r.v7 + if add1 then m.m7 else 0) else (r.v7 + if add1 then m.m7 else 0)
  let p7 := b7 + c7; let q7 := p7 % B30; let c8 := p7 / B30
  let a8 := r.v8 + (if add1 then m.m8 else 0)
  let b8 := if neg then -a8 else a8
  let q8 := b8 + c8
  have hTop1 := norm_pass1_top_bounds r.v8 m.m8 c8 add1 neg
    hdValid.2.2.2.2.2.2.2.2 hmLimbs.2.2.2.2.2.2.2.2 hP7.2.2.2.1
  -- Telescope Pass 1:
  let mid : Signed30 :=
    { v0 := q0, v1 := q1, v2 := q2, v3 := q3, v4 := q4, v5 := q5, v6 := q6, v7 := q7, v8 := q8 }
  have hMidDec : decode9 mid =
      (if fVal < 0 then -(if dVal < 0 then dVal + modVal c else dVal)
                   else (if dVal < 0 then dVal + modVal c else dVal)) := by
    have ht1 := telescope9_pass_exact p0 p1 p2 p3 p4 p5 p6 p7 b0 b1 b2 b3 b4 b5 b6 b7 b8
      (by omega) rfl rfl rfl rfl rfl rfl rfl
    have hadd : (if neg then -(decode9 r + (if add1 then decode9 m.toSigned30 else 0))
                        else (decode9 r + (if add1 then decode9 m.toSigned30 else 0))) =
        b0 + B30 * (b1 + B30 * (b2 + B30 * (b3 + B30 * (b4 + B30 * (b5 + B30 * (b6 + B30 * (b7 + B30 * b8))))))) :=
      decode9_add_signed r m.toSigned30 add1 neg
    have hmidEq : decode9 mid =
        (if neg then -(decode9 r + (if add1 then decode9 m.toSigned30 else 0))
                else (decode9 r + (if add1 then decode9 m.toSigned30 else 0))) := by
      rw [hadd]
      exact ht1
    rw [hmidEq, hdDec, hmDec]
    have hadd1_eq : (add1 = true) ↔ dVal < 0 := by
      show decide (r.v8 < 0) = true ↔ dVal < 0
      rw [decide_eq_true_eq, hdSign]
    have hneg_eq : (neg = true) ↔ fVal < 0 := by
      show decide ((encode9 fVal).v8 < 0) = true ↔ fVal < 0
      rw [decide_eq_true_eq, hfSign]
    by_cases hd0 : dVal < 0 <;> by_cases hf0 : fVal < 0
    · have ha : add1 = true := hadd1_eq.mpr hd0
      have hn : neg = true := hneg_eq.mpr hf0
      simp [ha, hn, hd0, hf0]
    · have ha : add1 = true := hadd1_eq.mpr hd0
      have hn : neg = false := Bool.eq_false_iff.mpr (fun h => hf0 (hneg_eq.mp h))
      simp [ha, hn, hd0, hf0]
    · have ha : add1 = false := Bool.eq_false_iff.mpr (fun h => hd0 (hadd1_eq.mp h))
      have hn : neg = true := hneg_eq.mpr hf0
      simp [ha, hn, hd0, hf0]
    · have ha : add1 = false := Bool.eq_false_iff.mpr (fun h => hd0 (hadd1_eq.mp h))
      have hn : neg = false := Bool.eq_false_iff.mpr (fun h => hf0 (hneg_eq.mp h))
      simp [ha, hn, hd0, hf0]
  -- Pass 2:
  let add2 := decide (q8 < 0)
  have hQ0 := normalize_pass2_step_safe q0 m.m0 0 add2 hP0.2.2.2.2 hmLimbs.1 (by omega)
  let u0 := q0 + (if add2 then m.m0 else 0); let w0 := u0 + 0; let k1 := w0 / B30
  have hQ1 := normalize_pass2_step_safe q1 m.m1 k1 add2 hP1.2.2.2.2 hmLimbs.2.1 hQ0.2.2.1
  let u1 := q1 + (if add2 then m.m1 else 0); let w1 := u1 + k1; let k2 := w1 / B30
  have hQ2 := normalize_pass2_step_safe q2 m.m2 k2 add2 hP2.2.2.2.2 hmLimbs.2.2.1 hQ1.2.2.1
  let u2 := q2 + (if add2 then m.m2 else 0); let w2 := u2 + k2; let k3 := w2 / B30
  have hQ3 := normalize_pass2_step_safe q3 m.m3 k3 add2 hP3.2.2.2.2 hmLimbs.2.2.2.1 hQ2.2.2.1
  let u3 := q3 + (if add2 then m.m3 else 0); let w3 := u3 + k3; let k4 := w3 / B30
  have hQ4 := normalize_pass2_step_safe q4 m.m4 k4 add2 hP4.2.2.2.2 hmLimbs.2.2.2.2.1 hQ3.2.2.1
  let u4 := q4 + (if add2 then m.m4 else 0); let w4 := u4 + k4; let k5 := w4 / B30
  have hQ5 := normalize_pass2_step_safe q5 m.m5 k5 add2 hP5.2.2.2.2 hmLimbs.2.2.2.2.2.1 hQ4.2.2.1
  let u5 := q5 + (if add2 then m.m5 else 0); let w5 := u5 + k5; let k6 := w5 / B30
  have hQ6 := normalize_pass2_step_safe q6 m.m6 k6 add2 hP6.2.2.2.2 hmLimbs.2.2.2.2.2.2.1 hQ5.2.2.1
  let u6 := q6 + (if add2 then m.m6 else 0); let w6 := u6 + k6; let k7 := w6 / B30
  have hQ7 := normalize_pass2_step_safe q7 m.m7 k7 add2 hP7.2.2.2.2 hmLimbs.2.2.2.2.2.2.2.1 hQ6.2.2.1
  let u7 := q7 + (if add2 then m.m7 else 0); let w7 := u7 + k7; let k8 := w7 / B30
  let u8 := q8 + (if add2 then m.m8 else 0)
  let z8 := u8 + k8
  have hTop2 := norm_pass2_top_bounds q8 m.m8 k8 add2
    hTop1.2.2.2 hmLimbs.2.2.2.2.2.2.2.2 hQ7.2.2.1
  let out : Signed30 :=
    { v0 := w0 % B30, v1 := w1 % B30, v2 := w2 % B30, v3 := w3 % B30
      v4 := w4 % B30, v5 := w5 % B30, v6 := w6 % B30, v7 := w7 % B30, v8 := z8 }
  have hMidSign : q8 < 0 ↔ decode9 mid < 0 :=
    signed30_sign_bit_exact mid
      hP0.2.2.2.2 hP1.2.2.2.2 hP2.2.2.2.2 hP3.2.2.2.2
      hP4.2.2.2.2 hP5.2.2.2.2 hP6.2.2.2.2 hP7.2.2.2.2
  have hOutDec : decode9 out = normalizeValue dVal fVal (modVal c) := by
    have ht2 := telescope9_pass_exact w0 w1 w2 w3 w4 w5 w6 w7 u0 u1 u2 u3 u4 u5 u6 u7 u8
      (by omega) rfl rfl rfl rfl rfl rfl rfl
    have hadd2 : decode9 mid + (if add2 then decode9 m.toSigned30 else 0) =
        u0 + B30 * (u1 + B30 * (u2 + B30 * (u3 + B30 * (u4 + B30 * (u5 + B30 * (u6 + B30 * (u7 + B30 * u8))))))) := by
      have hsub := decode9_add_signed mid m.toSigned30 add2 false
      simp only [Bool.false_eq_true, ↓reduceIte] at hsub
      exact hsub
    have houtEq : decode9 out = decode9 mid + (if add2 then decode9 m.toSigned30 else 0) := by
      rw [hadd2]
      exact ht2
    rw [houtEq, hmDec]
    unfold normalizeValue
    dsimp only
    have hadd2_eq : (add2 = true) ↔ decode9 mid < 0 := by
      show decide (q8 < 0) = true ↔ decode9 mid < 0
      rw [decide_eq_true_eq, hMidSign]
    by_cases hm0 : decode9 mid < 0
    · have h2t : add2 = true := hadd2_eq.mpr hm0
      rw [h2t]
      simp only [↓reduceIte]
      rw [hMidDec] at hm0 ⊢
      simp [hm0]
    · have h2f : add2 = false := Bool.eq_false_iff.mpr (fun h => hm0 (hadd2_eq.mp h))
      rw [h2f]
      simp only [Bool.false_eq_true, ↓reduceIte, Int.add_zero]
      rw [hMidDec] at hm0 ⊢
      simp [hm0]
  have hOutEq : out = encode9 (normalizeValue dVal fVal (modVal c)) := by
    rw [← hOutDec]
    exact (encode9_decode9_of_lower out
      hQ0.2.2.2 hQ1.2.2.2 hQ2.2.2.2 hQ3.2.2.2 hQ4.2.2.2 hQ5.2.2.2 hQ6.2.2.2 hQ7.2.2.2).symm
  have hNormRange := normalizeValue_range_and_mod dVal fVal (modVal c) hmPos hdLo hdHi
  have hOutValid : signed30Valid (encode9 (normalizeValue dVal fVal (modVal c))) :=
    encode9_valid_of_bounds _ (by omega) (by omega)
  exact ⟨add1, neg, add2,
    c1, c2, c3, c4, c5, c6, c7, c8,
    q0, q1, q2, q3, q4, q5, q6, q7, q8,
    k1, k2, k3, k4, k5, k6, k7, k8,
    rfl, rfl,
    rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl,
    rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl,
    rfl, rfl,
    rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl,
    hP0, hP1, hP2, hP3, hP4, hP5, hP6, hP7, hTop1.1, hTop1.2.1, hTop1.2.2.1,
    hQ0, hQ1, hQ2, hQ3, hQ4, hQ5, hQ6, hQ7, hTop2.1, hTop2.2, hOutEq, hOutValid⟩

/-- Parameterized `n`-divstep block transition matching `blockStep30` at `n = 30`. -/
def blockStepN (n : Nat) (s : SafeGcdState) (m inv30 : Int) : SafeGcdState :=
  match s with
  | { zeta, f, g, d, e } =>
    match divstepIter n zeta f g with
    | ((zeta', f', g'), T) =>
      match updateDEFull d e T m inv30 with
      | (d', e', _, _) => { zeta := zeta', f := f', g := g', d := d', e := e' }

theorem blockStepN_30_eq_blockStep30 (s : SafeGcdState) (m inv30 : Int) :
    blockStepN 30 s m inv30 = blockStep30 s m inv30 := by
  cases s with
  | mk zeta f g d e =>
    unfold blockStepN blockStep30
    cases divstepIter 30 zeta f g with
    | mk sfg T =>
      rcases sfg with ⟨zeta', f', g'⟩
      cases updateDEFull d e T m inv30 with
      | mk d' rest =>
        rcases rest with ⟨e', _, _⟩
        rfl

theorem blockStepN_30_eq_runBlocks_succ (k : Nat) (c : SafeGcdModulus) (a : Int) :
    blockStepN 30 (runBlocks k c a) (modVal c) ((modInfo c).inv30 : Int) =
      runBlocks (k + 1) c a :=
  blockStepN_30_eq_blockStep30 (runBlocks k c a) (modVal c) ((modInfo c).inv30 : Int)

/-- **MARS `SFC-019` (`SafeGcdLimbBounds`) Full Reachable-Block Operational Conclusion:**
    For EVERY reachable block `k : Nat`, modulus `c`, and canonical input `0 ≤ a ≤ modVal c`,
    DERIVES (with zero assumed carries, matrix norms, or `md` bounds):
    1. Valid 9x30-bit `Signed30` storage (`v0..v7 ∈ [0, 2^30)`, `v8 ∈ [-2^17, 2^16)`) for
       `f, g, d, e` at BOTH block `k` and the next 30-step block `blockStepN 30 = runBlocks (k + 1)`.
    2. Full 9-limb operational `sg30_normalize_30` Pass-1 + Pass-2 trace safety (`limb 0..8`,
       all `Int32` bounds, derived carry chains, exact output equality with `encode9 (normalizeValue ...)`).
    3. Derived transition matrix row norms `≤ 2^30` and signed `Int32` bounds on `(u, v, q, r)`.
    4. Full 9-limb operational `sg30_update_de_30` trace safety (`limb 0..8`, 32-bit wrap exactness,
       derived carry chain, exact output equality with `encode9 sNext.d / sNext.e`).
    5. Full 9-limb operational `sg30_update_fg_30_ct` trace safety (`limb 0..8`, derived carry
       chain, exact output equality with `encode9 sNext.f / sNext.g`). -/
def sfc019ReachableBlockBounds (k : Nat) (c : SafeGcdModulus) (a : Int) : Prop :=
  let s := runBlocks k c a
  let m := modInfo c
  signed30Valid (encode9 s.f) ∧ signed30Valid (encode9 s.g) ∧
  signed30Valid (encode9 s.d) ∧ signed30Valid (encode9 s.e) ∧
  normalize30NineLimbSafe (encode9 s.d) (encode9 s.f).v8 m
    (encode9 (normalizeValue s.d s.f (modVal c))) ∧
  ∀ (n : Nat), n = 30 →
    let sNext := blockStepN n s (modVal c) (m.inv30 : Int)
    let T := (divstepIter n s.zeta s.f s.g).2
    signed30Valid (encode9 sNext.f) ∧ signed30Valid (encode9 sNext.g) ∧
    signed30Valid (encode9 sNext.d) ∧ signed30Valid (encode9 sNext.e) ∧
    T.row1Norm ≤ B30 ∧ T.row2Norm ≤ B30 ∧
    int32InRange T.u ∧ int32InRange T.v ∧ int32InRange T.q ∧ int32InRange T.r ∧
    updateDe9Safe (encode9 s.d) (encode9 s.e) T m (encode9 sNext.d) (encode9 sNext.e) ∧
    updateFg9Safe (encode9 s.f) (encode9 s.g) T (encode9 sNext.f) (encode9 sNext.g)

/-- **MARS `SFC-019` (`SafeGcdLimbBounds`) Main Inductive Theorem:**
    Composes `runBlocks_invariants`, `divstepIter_invariants`, `reachable_block_limb_bounds`,
    `update_de_limb_step_safe`, `unsigned32_wrap_and_mask_exact`, `normalize_pass1_step_safe`,
    and `normalize_pass2_step_safe` across EVERY reachable block `k : Nat`. -/
theorem mars_sfc019_reachable_block_bounds (k : Nat) (c : SafeGcdModulus) (a : Int)
    (haLo : 0 ≤ a) (haHi : a ≤ modVal c) :
    sfc019ReachableBlockBounds k c a := by
  have hCurValid := reachable_block_limb_bounds k c a haLo haHi
  have hNextValid := reachable_block_limb_bounds (k + 1) c a haLo haHi
  have hInv := runBlocks_invariants k c a haLo haHi
  have hmLt : modVal c < 2 ^ 256 := modVal_lt_pow256 c
  rcases hInv with ⟨hfOdd, _, _, _, hBF, hBG, hdLo, hdHi, heLo, heHi, _⟩
  have hNorm := normalize30_nine_limb_safe c (runBlocks k c a).d (runBlocks k c a).f
    hdLo hdHi (by omega) (by omega)
  unfold sfc019ReachableBlockBounds
  dsimp only
  refine ⟨hCurValid.1, hCurValid.2.1, hCurValid.2.2.1, hCurValid.2.2.2, hNorm, ?_⟩
  intro n hn
  subst hn
  have h30 := divstepIter_invariants 30
    (runBlocks k c a).zeta (runBlocks k c a).f (runBlocks k c a).g (modVal c) hfOdd hBF hBG
  rw [blockStepN_30_eq_runBlocks_succ k c a]
  cases hres : divstepIter 30 (runBlocks k c a).zeta (runBlocks k c a).f (runBlocks k c a).g with
  | mk sfg T =>
    rcases sfg with ⟨zeta', f', g'⟩
    simp only [hres] at h30 ⊢
    rcases h30 with ⟨_, _, hEqF, hEqG, _, hRow1, hRow2, _, hBF', hBG'⟩
    have hB_pow : (2 : Int) ^ 30 = B30 := by decide
    rw [hB_pow] at hEqF hEqG hRow1 hRow2
    have hStepEq :
        runBlocks (k + 1) c a =
          match updateDEFull (runBlocks k c a).d (runBlocks k c a).e T
              (modVal c) ((modInfo c).inv30 : Int) with
          | (d', e', _, _) => { zeta := zeta', f := f', g := g', d := d', e := e' } := by
      have hblk : runBlocks (k + 1) c a =
          blockStep30 (runBlocks k c a) (modVal c) ((modInfo c).inv30 : Int) := rfl
      rw [hblk]
      unfold blockStep30
      cases hs : runBlocks k c a with
      | mk zeta f g d e =>
        have hres' : divstepIter 30 zeta f g = ((zeta', f', g'), T) := by
          simpa [hs] using hres
        dsimp only
        rw [hres']
    have hInt32U : int32InRange T.u := by unfold Mat2.row1Norm int32InRange B30 at *; omega
    have hInt32V : int32InRange T.v := by unfold Mat2.row1Norm int32InRange B30 at *; omega
    have hInt32Q : int32InRange T.q := by unfold Mat2.row2Norm int32InRange B30 at *; omega
    have hInt32R : int32InRange T.r := by unfold Mat2.row2Norm int32InRange B30 at *; omega
    have hDeD := update_de_row9_safe c (runBlocks k c a).d (runBlocks k c a).e T.u T.v
      hRow1 hdLo hdHi heLo heHi
    have hDeE := update_de_row9_safe c (runBlocks k c a).d (runBlocks k c a).e T.q T.r
      hRow2 hdLo hdHi heLo heHi
    have hFgF := update_fg_row9_safe (runBlocks k c a).f (runBlocks k c a).g T.u T.v f'
      hRow1 (by omega) (by omega) (by omega) (by omega) (by omega) (by omega) hEqF
    have hFgG := update_fg_row9_safe (runBlocks k c a).f (runBlocks k c a).g T.q T.r g'
      hRow2 (by omega) (by omega) (by omega) (by omega) (by omega) (by omega) hEqG
    have hNextF : (runBlocks (k + 1) c a).f = f' := by rw [hStepEq]
    have hNextG : (runBlocks (k + 1) c a).g = g' := by rw [hStepEq]
    have hNextD : (runBlocks (k + 1) c a).d =
        (let mInit := (if (runBlocks k c a).d < 0 then T.u else 0) +
                      (if (runBlocks k c a).e < 0 then T.v else 0)
         let c0 := T.u * (runBlocks k c a).d + T.v * (runBlocks k c a).e
         let mAdj := (((modInfo c).inv30 : Int) * c0 + mInit) % B30
         (c0 + modVal c * (mInit - mAdj)) / B30) := by
      rw [hStepEq]; rfl
    have hNextE : (runBlocks (k + 1) c a).e =
        (let mInit := (if (runBlocks k c a).d < 0 then T.q else 0) +
                      (if (runBlocks k c a).e < 0 then T.r else 0)
         let c0 := T.q * (runBlocks k c a).d + T.r * (runBlocks k c a).e
         let mAdj := (((modInfo c).inv30 : Int) * c0 + mInit) % B30
         (c0 + modVal c * (mInit - mAdj)) / B30) := by
      rw [hStepEq]; rfl
    refine ⟨hNextValid.1, hNextValid.2.1, hNextValid.2.2.1, hNextValid.2.2.2,
      hRow1, hRow2, hInt32U, hInt32V, hInt32Q, hInt32R,
      ⟨?_, ?_⟩, ⟨?_, ?_⟩⟩
    · rw [hNextD]; exact hDeD
    · rw [hNextE]; exact hDeE
    · rw [hNextF]; exact hFgF
    · rw [hNextG]; exact hFgG

/-- Positive non-vacuity witness for `mars_sfc019_reachable_block_bounds` (full 20-block
    600-step schedule on `secp256k1` prime modulus). -/
theorem mars_sfc019_reachable_block_bounds_witness :
    ∃ (_k : Nat) (c : SafeGcdModulus) (a : Int), 0 ≤ a ∧ a ≤ modVal c :=
  ⟨20, .secp256k1P, 1, by decide, by decide⟩

/-- Premise-drop negative control (`a_nonneg`): dropping `0 ≤ a` (`a = -3·2^256`) causes
    the initial 9-limb `Signed30` top limb `v8 = -196608 < -131072` to overflow `topLimbInRange`. -/
theorem mars_sfc019_reachable_block_bounds_drop_a_nonneg :
    ∃ (k : Nat) (c : SafeGcdModulus) (a : Int),
      a ≤ modVal c ∧ ¬ (0 ≤ a) ∧ ¬ sfc019ReachableBlockBounds k c a := by
  refine ⟨0, .secp256k1P, -(3 * (2 ^ 256 : Int)), by decide, by decide, ?_⟩
  intro h
  have hgTop := h.2.1.2.2.2.2.2.2.2.2
  have hFalse : ¬ topLimbInRange (encode9 (runBlocks 0 .secp256k1P (-(3 * (2 ^ 256 : Int)))).g).v8 := by
    unfold topLimbInRange
    decide
  exact hFalse hgTop

/-- Premise-drop negative control (`a_le_mod`): dropping `a ≤ modVal c` (`a = 2^256`) causes
    the initial 9-limb `Signed30` top limb `v8 = 65536` to overflow `topLimbInRange`. -/
theorem mars_sfc019_reachable_block_bounds_drop_a_le_mod :
    ∃ (k : Nat) (c : SafeGcdModulus) (a : Int),
      0 ≤ a ∧ ¬ (a ≤ modVal c) ∧ ¬ sfc019ReachableBlockBounds k c a := by
  refine ⟨0, .secp256k1P, (2 ^ 256 : Int), by decide, by decide, ?_⟩
  intro h
  have hgTop := h.2.1.2.2.2.2.2.2.2.2
  have hFalse : ¬ topLimbInRange (encode9 (runBlocks 0 .secp256k1P (2 ^ 256 : Int)).g).v8 := by
    unfold topLimbInRange
    decide
  exact hFalse hgTop

/-- Canonical uniqueness of modular inverse in `[0, m)` for any `m > 1`. -/
theorem mod_inverse_unique (a x y m : Int)
    (hxLo : 0 ≤ x) (hxHi : x < m)
    (hyLo : 0 ≤ y) (hyHi : y < m)
    (hx : (a * x) % m = 1)
    (hy : (a * y) % m = 1) :
    x = y := by
  have hxMod : x % m = x := Int.emod_eq_of_lt hxLo hxHi
  have hyMod : y % m = y := Int.emod_eq_of_lt hyLo hyHi
  have hstep : x % m = y % m := calc
    x % m = (1 * x) % m := by simp
    _ = ((a * y) % m * x) % m := by rw [hy]
    _ = ((a * y) * x) % m := by rw [Int.mul_emod, Int.emod_emod, ← Int.mul_emod]
    _ = (y * (a * x)) % m := by congr 1; ac_rfl
    _ = (y * ((a * x) % m)) % m := by
        rw [Int.mul_emod y (a * x) m, Int.mul_emod y ((a * x) % m) m, Int.emod_emod]
    _ = (y * 1) % m := by rw [hx]
    _ = y % m := by simp
  rw [hxMod, hyMod] at hstep
  exact hstep

/-- Conditional inverse postcondition for `SFC-020`. -/
def safeGcdInverseConclusion (m a : Int) (s : SafeGcdState) : Prop :=
  let inv := normalizeValue s.d s.f m
  (s.f = 1 ∨ s.f = -1) ∧
  0 ≤ inv ∧ inv < m ∧
  (a * inv) % m = 1 ∧
  (∀ y : Int, 0 ≤ y → y < m → (a * y) % m = 1 → y = inv)

/-- **Generic odd-modulus conditional inverse theorem (`SFC-020` generic form):**
    For any odd modulus `m > 1` with valid `inv30` and any `0 < a < m` with `gcd(m, a) = 1`,
    if `runBlocksGeneric k m inv30 a` reaches `g = 0`, then `|f| = 1` and `normalizeValue d f m`
    is the unique canonical modular inverse of `a` modulo `m`. -/
theorem mars_sfc020_generic_inverse (k : Nat) (m inv30 a : Int)
    (hmGt1 : 1 < m) (hmOdd : m % 2 = 1)
    (hInv30 : (m * inv30) % B30 = 1)
    (haPos : 0 < a) (haLt : a < m)
    (hCoprime : Nat.gcd m.natAbs a.natAbs = 1)
    (hConv : (runBlocksGeneric k m inv30 a).g = 0) :
    safeGcdInverseConclusion m a (runBlocksGeneric k m inv30 a) := by
  have hInv := runBlocksGeneric_invariants k m inv30 a hmGt1 hmOdd hInv30 (by omega) (by omega)
  rcases hInv with ⟨_, hGcd, hBezD, _, _, _, hdLo, hdHi, _, _, _⟩
  let s := runBlocksGeneric k m inv30 a
  have hf_abs1 : s.f.natAbs = 1 := by
    have h1 : Nat.gcd s.f.natAbs s.g.natAbs = s.f.natAbs := by
      rw [show s.g = 0 from hConv]; exact Nat.gcd_zero_right s.f.natAbs
    have h2 : Nat.gcd s.f.natAbs s.g.natAbs = Nat.gcd m.natAbs a.natAbs := hGcd
    rw [h1] at h2
    rw [h2, hCoprime]
  have hf_pm1 : s.f = 1 ∨ s.f = -1 := by omega
  have hNorm := normalizeValue_range_and_mod s.d s.f m (by omega) hdLo hdHi
  rcases hNorm with ⟨hInvLo, hInvHi, hInvMod⟩
  let inv := normalizeValue s.d s.f m
  have hMul1 : (a * inv) % m = 1 := by
    rcases hf_pm1 with hf1 | hfm1
    · have hsign : ¬ (s.f < 0) := by omega
      simp only [hsign, ↓reduceIte] at hInvMod
      have h1 : (a * inv) % m = (s.d * a) % m := by
        rw [Int.mul_emod, hInvMod, ← Int.mul_emod, Int.mul_comm]
      rw [h1, hBezD, hf1]
      exact Int.emod_eq_of_lt (by omega) hmGt1
    · have hsign : s.f < 0 := by omega
      simp only [hsign, ↓reduceIte] at hInvMod
      have h1 : (a * inv) % m = (-(s.d * a)) % m := by
        have hneg : a * (-s.d) = -(s.d * a) := by
          rw [Int.mul_neg, Int.mul_comm]
        rw [Int.mul_emod, hInvMod, ← Int.mul_emod, hneg]
      have h2 : (-(s.d * a)) % m = (-s.f) % m := by
        have hdvd : m ∣ s.d * a - s.f := int_dvd_sub_of_emod_eq hBezD
        have hdvd2 : m ∣ -(s.d * a) - (-s.f) := by
          have : -(s.d * a) - (-s.f) = -(s.d * a - s.f) := by omega
          rw [this]; exact Int.dvd_neg.mpr hdvd
        exact Int.emod_eq_emod_iff_emod_sub_eq_zero.mpr (Int.emod_eq_zero_of_dvd hdvd2)
      rw [h1, h2, hfm1]
      exact Int.emod_eq_of_lt (by omega) hmGt1
  refine ⟨hf_pm1, hInvLo, hInvHi, hMul1, ?_⟩
  intro y hyLo hyHi hyMul
  exact mod_inverse_unique a y inv m hyLo hyHi hInvLo hInvHi hyMul hMul1

set_option maxRecDepth 4096 in
/-- Generic `coprime` drop control (`design.md:183`): on composite odd modulus `m = 15`
    (`inv30 = 0x2EEEEEEF`, `15 * inv30 ≡ 1 mod 2^30`) and `a = 3` (`gcd(15, 3) = 3 ≠ 1`),
    the 1-block run converges (`g = 0`) with `|f| = 3 ≠ 1` and NO inverse exists. -/
theorem mars_sfc020_generic_drop_coprime :
    ∃ (k : Nat) (m inv30 a : Int),
      1 < m ∧ m % 2 = 1 ∧ (m * inv30) % B30 = 1 ∧
      0 < a ∧ a < m ∧
      (runBlocksGeneric k m inv30 a).g = 0 ∧
      ¬ (Nat.gcd m.natAbs a.natAbs = 1) ∧
      ¬ safeGcdInverseConclusion m a (runBlocksGeneric k m inv30 a) := by
  refine ⟨1, 15, 0x2EEEEEEF, 3, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, ?_⟩
  intro h
  rcases h with ⟨hfpm1, _, _, _, _⟩
  have hbad : ¬ ((runBlocksGeneric 1 15 0x2EEEEEEF 3).f = 1 ∨
      (runBlocksGeneric 1 15 0x2EEEEEEF 3).f = -1) := by decide
  exact hbad hfpm1

/-- **MARS `SFC-020` (`SafeGcdInverse`) main theorem on the closed four-modulus domain:**
    For EVERY `c ∈ {secp256k1P, secp256k1N, p256P, p256N}`, every canonical nonzero `0 < a < m`,
    and any `k` where `runBlocks k c a` reaches `g = 0`, we have `|f| = 1` and
    `normalizeValue d f m` is the unique canonical modular inverse modulo `m` (with primality
    discharged internally by Section 2). -/
theorem mars_sfc020_canonical_inverse (c : SafeGcdModulus) (a : Int) (k : Nat)
    (haPos : 0 < a)
    (haLt : a < modVal c)
    (hConv : (runBlocks k c a).g = 0) :
    safeGcdInverseConclusion (modVal c) a (runBlocks k c a) := by
  have hCop : Nat.gcd (modVal c).natAbs a.natAbs = 1 := by
    have hEqM : (modVal c).natAbs = standardModulus c := rfl
    rw [hEqM]
    exact standardModulus_coprime c a.natAbs (by omega) (by unfold modVal at haLt; omega)
  exact mars_sfc020_generic_inverse k (modVal c) ((modInfo c).inv30 : Int) a
    (modVal_gt_one c) (modVal_odd c) (modInfo_inv30_int_correct c) haPos haLt hCop hConv

/-! ==========================================================================
    Section 6: `SFC-032` (`SafeGcdZeroConvention`) — Zero-`g` Stability &
    Explicit Zero Inverse Convention
    ========================================================================== -/

/-- Canonical `k`-block (`30 * k` divsteps + two-pass normalization) SafeGCD30 mathematical output. -/
def safeGcdOutput (k : Nat) (c : SafeGcdModulus) (a : Int) : Int :=
  let s := runBlocks k c a
  normalizeValue s.d s.f (modVal c)

/-- Canonical 600-step SafeGCD30 mathematical output interface (`20 x 30 = 600` steps +
    two-pass normalization). -/
def safeGcd600Output (c : SafeGcdModulus) (a : Int) : Int :=
  safeGcdOutput 20 c a

/-- Zero-`g` stability across any number of divsteps: once `g = 0`, `g` stays `0`, `f` stays
    unchanged, and `T = [[2^j * u, 2^j * v], [q, r]]`. -/
theorem divstepIterAux_zero_g (j : Nat) (zeta f u v q r : Int) :
    let res := divstepIterAux j zeta f 0 u v q r
    res.1 = (zeta - (j : Int), f, 0) ∧
    res.2 = { u := (2 : Int) ^ j * u, v := (2 : Int) ^ j * v, q := q, r := r } := by
  induction j generalizing zeta u v with
  | zero =>
    simp [divstepIterAux]
  | succ j' ih =>
    simp only [divstepIterAux]
    have hne : ¬ ((0 : Int) % 2 = 1) := by decide
    have hdiv0 : (0 : Int) / 2 = 0 := rfl
    simp only [hne, hdiv0, ↓reduceIte]
    have hsub := ih (zeta - 1) (2 * u) (2 * v)
    rcases hsub with ⟨h1, h2⟩
    refine ⟨?_, ?_⟩
    · rw [h1]; congr 1; omega
    · rw [h2]
      have hpow : (2 : Int) ^ (j' + 1) = (2 : Int) ^ j' * 2 := Int.pow_succ 2 j'
      simp [hpow, Int.mul_assoc]

theorem divstepIter_zero_g (j : Nat) (zeta f : Int) :
    divstepIter j zeta f 0 =
      ((zeta - (j : Int), f, 0), { u := (2 : Int) ^ j, v := 0, q := 0, r := 1 }) := by
  have h := divstepIterAux_zero_g j zeta f 1 0 0 1
  rcases h with ⟨h1, h2⟩
  unfold divstepIter
  cases hpair : divstepIterAux j zeta f 0 1 0 0 1 with
  | mk s T =>
    simp only [hpair] at h1 h2
    simp [h1, h2]

/-- Zero-`g` block stability (`SFC-018` + `SFC-032`): when `s.g = 0` and `0 ≤ s.d < m`,
    `blockStep30` leaves `f`, `g = 0`, and `d` unchanged. -/
theorem blockStep30_zero_g_d_stable (s : SafeGcdState) (m inv30 : Int)
    (_hmPos : 0 < m) (_hInv30 : (m * inv30) % B30 = 1)
    (hg0 : s.g = 0) (_hdLo : -(2 * m) < s.d) (_hdHi : s.d < m) :
    let s' := blockStep30 s m inv30
    s'.zeta = s.zeta - 30 ∧ s'.f = s.f ∧ s'.g = 0 ∧
    (0 ≤ s.d → s'.d = s.d) := by
  cases s with
  | mk zeta f g d e =>
    simp only at hg0 ⊢
    subst hg0
    simp only [blockStep30, divstepIter_zero_g 30 zeta f]
    refine ⟨rfl, trivial, trivial, ?_⟩
    intro hdNonneg
    unfold updateDEFull
    have hnotneg : ¬ (d < 0) := by omega
    have hB : (2 : Int) ^ 30 = B30 := by decide
    simp only [hnotneg, hB, ↓reduceIte, ite_self, Int.zero_mul, Int.add_zero]
    have hmod0 : (inv30 * (B30 * d)) % B30 = 0 := by
      have : inv30 * (B30 * d) = B30 * (inv30 * d) := Int.mul_left_comm _ _ _
      rw [this, Int.mul_emod_right]
    rw [hmod0]
    have hnum : B30 * d + m * (0 - 0) = B30 * d := by omega
    rw [hnum]
    exact Int.mul_ediv_cancel_left d (by decide)

/-- Zero input (`a = 0`) leaves `(f = m, g = 0, d = 0)` after any `k` blocks on all four moduli. -/
theorem runBlocks_zero_input (k : Nat) (c : SafeGcdModulus) :
    let s := runBlocks k c 0
    s.zeta = -1 - 30 * (k : Int) ∧ s.f = modVal c ∧ s.g = 0 ∧ s.d = 0 := by
  induction k with
  | zero =>
    unfold runBlocks runBlocksGeneric initState
    exact ⟨rfl, rfl, rfl, rfl⟩
  | succ k' ih =>
    rcases ih with ⟨hz, hf, hg, hd⟩
    unfold runBlocks runBlocksGeneric
    have hst := blockStep30_zero_g_d_stable (runBlocks k' c 0) (modVal c)
      ((modInfo c).inv30 : Int) (modVal_pos c) (modInfo_inv30_int_correct c) hg
      (by rw [hd]; have := modVal_pos c; omega) (by rw [hd]; exact modVal_pos c)
    unfold runBlocks at hz hf hg hd hst
    refine ⟨?_, ?_, hst.2.2.1, ?_⟩
    · rw [hst.1, hz]; omega
    · rw [hst.2.1, hf]
    · rw [hst.2.2.2 (by omega), hd]

/-- Mathematical predicate for `SFC-032`: canonical `k`-block output equals `0` AND zero has NO
    modular multiplicative inverse modulo `m`. -/
def zeroConventionHolds (k : Nat) (c : SafeGcdModulus) (a : Int) : Prop :=
  safeGcdOutput k c a = 0 ∧ ¬ ∃ x : Int, (a * x) % modVal c = 1

/-- **MARS `SFC-032` (`SafeGcdZeroConvention`) main theorem:**
    For ALL four pinned moduli and EVERY block count `k` (including the pinned 600-step
    schedule `k = 20`), zero input `a = 0` deterministically maps to `0` and has NO modular
    inverse modulo `m`. -/
theorem mars_sfc032_zero_convention (k : Nat) (c : SafeGcdModulus) (a : Int)
    (hZero : a = 0) :
    zeroConventionHolds k c a := by
  subst hZero
  refine ⟨?_, ?_⟩
  · unfold safeGcdOutput
    dsimp only
    have h0 := runBlocks_zero_input k c
    dsimp only at h0
    rw [h0.2.1, h0.2.2.2]
    unfold normalizeValue
    have hmPos := modVal_pos c
    have hnot : ¬ (modVal c < 0) := by omega
    simp [hnot]
  · rintro ⟨x, hx⟩
    rw [Int.zero_mul] at hx
    simp at hx

/-- Positive non-vacuity witness for `mars_sfc032_zero_convention` (pinned 600-step `k = 20`). -/
theorem mars_sfc032_zero_convention_witness :
    ∃ (_k : Nat) (_c : SafeGcdModulus) (a : Int), a = 0 :=
  ⟨20, .secp256k1P, 0, rfl⟩

/-- Explicit all-four-moduli 600-step (`k = 20`) zero-convention corollary (`spec.md:95`). -/
theorem safeGcd600_zero_all_four :
    safeGcd600Output .secp256k1P 0 = 0 ∧
    safeGcd600Output .secp256k1N 0 = 0 ∧
    safeGcd600Output .p256P 0 = 0 ∧
    safeGcd600Output .p256N 0 = 0 :=
  ⟨(mars_sfc032_zero_convention 20 .secp256k1P 0 rfl).1,
   (mars_sfc032_zero_convention 20 .secp256k1N 0 rfl).1,
   (mars_sfc032_zero_convention 20 .p256P 0 rfl).1,
   (mars_sfc032_zero_convention 20 .p256N 0 rfl).1⟩

/-- Premise-drop negative control (`a_is_zero`): dropping `a = 0` (`a = 1` on `secp256k1P`)
    admits modular inverse `x = 1`, falsifying `zeroConventionHolds`. -/
theorem mars_sfc032_zero_convention_drop_zero :
    ∃ (k : Nat) (c : SafeGcdModulus) (a : Int),
      ¬ (a = 0) ∧
      ¬ zeroConventionHolds k c a := by
  refine ⟨20, .secp256k1P, 1, by decide, ?_⟩
  intro h
  apply h.2
  exact ⟨1, by decide⟩

/-- Mutant negative control (`spec.md:101`): an interface returning `1` on zero input violates
    the explicit zero convention `output = 0`. -/
theorem sfc032_mutant_return_one_rejected :
    let mutantOutput := fun (a : Int) => if a = 0 then (1 : Int) else 0
    mutantOutput 0 ≠ safeGcd600Output .secp256k1P 0 := by
  dsimp only [safeGcd600Output]
  rw [(mars_sfc032_zero_convention 20 .secp256k1P 0 rfl).1]
  decide

/-! ==========================================================================
    Section 7: Certified 600-Step Kernel Witnesses (`SFC-020` & `SFC-018`) and
    Honest `OWED` Controls for `SFC-018` (`SafeGcdConvergence600`, Owner Decision #9)
    ========================================================================== -/

/-!
  **Honest `OWED` Status Notice (`SFC-018` / `SafeGcdConvergence600`):**
  The universal 600-step convergence bound (`∀ c a, 0 ≤ a < modVal c → (runBlocks 20 c a).g = 0`)
  for the half-delta (`zeta = -1`) recurrence relies on the Bernstein-Yang 590-step computer-assisted
  2D convex-hull induction (the elementary Lyapunov bound gives 742 > 600 steps for 256-bit `m`).
  Per Owner Decision #9, `SafeGcdConvergence600` remains **explicitly OWED** with ZERO `sorry`,
  ZERO `native_decide`, ZERO `Lean.trustCompiler`, and NO L2 downgrade.

  Each 20-block witness below is verified step-by-step in the Lean 4.35.0 kernel via
  `runBlocksGeneric_of_checkTrace` (`blockStep30 s_k m inv30 = s_{k+1}` for every `k = 0..19`),
  avoiding call-by-name thunk blowup while keeping 100% pure kernel reduction.
-/

private def trace_secpP_1 : List SafeGcdState := [
  ⟨-11, -118599609223249048123278844737368405374919856577775922563912816261762703359, -107839786668602559178668060348078522694548577690162289924414440996860, -118599609223249048123278844737368405374919856577775922563912816261762703359, -107839786668602559178668060348078522694548577690162289924414440996860⟩,
  ⟨-3, -134799702803930358052519840137818398886096274190845980532454180519931, 26959940540699346057266589583289153622954722306641658684205925662719, -134799702803930358052519840137818398886096274190845980532454180519931, -115792089210356254882871638951421318269980831042685841732815925323702909008944⟩,
  ⟨-27, 26959940553253549528039951110960732469370055138846369573133994688511, 93536104789177786765035829293842113257979682750464, -115792089210356254870317435480647956742309252196270508900611214434774839983152, -115792089237316195423570984915151803064092197900604734745615470749929151921199⟩,
  ⟨-57, 26959940553253549528039951110960732469370055138846369573133994688511, 87112285931760246646623899502532662132736, 26959940553253549528039951110960732469370055138846369573133994688511, 87112285931760246646623899502532662132736⟩,
  ⟨-87, 26959940553253549528039951110960732469370055138846369573133994688511, 81129638414606681695789005144064, 26959940553253549528039951110960732469370055138846369573133994688511, 81129638414606681695789005144064⟩,
  ⟨-117, 26959940553253549528039951110960732469370055138846369573133994688511, 75557863725914323419136, 26959940553253549528039951110960732469370055138846369573133994688511, 75557863725914323419136⟩,
  ⟨-147, 26959940553253549528039951110960732469370055138846369573133994688511, 70368744177664, 26959940553253549528039951110960732469370055138846369573133994688511, 70368744177664⟩,
  ⟨-177, 26959940553253549528039951110960732469370055138846369573133994688511, 65536, 26959940553253549528039951110960732469370055138846369573133994688511, 65536⟩,
  ⟨178, 1, -1645504184158541841311032172299849393882449654470603611641479167, 1, -1645504184158541841311032172299849393882449654470603611641479167⟩,
  ⟨148, 1, -1532495193331075684457115989457675622666673412984799231, 1, -1532495193331075684457115989457675622666673412984799231⟩,
  ⟨118, 1, -1427247369038942907431270917372475958118842367, 1, -1427247369038942907431270917372475958118842367⟩,
  ⟨88, 1, -1329227694346516306913710122343596031, 1, -1329227694346516306913710122343596031⟩,
  ⟨58, 1, -1237939758548993903131885567, 1, -1237939758548993903131885567⟩,
  ⟨28, 1, -1152921243150712831, 1, -1152921243150712831⟩,
  ⟨-2, 1, -1073741580, 1, -1073741580⟩,
  ⟨-12, -4399103, -1, -4399103, -1⟩,
  ⟨0, 1, -2, -115792089237316195423570985008687907853269984665640564039457584007908834671662, -115792089237316195423570985008687907853269984665640564039457584007908834671665⟩,
  ⟨-28, -1, 0, -1, 0⟩,
  ⟨-58, -1, 0, 115792089237316195423570985008687907853269984665640564039457584007908834671662, 0⟩,
  ⟨-88, -1, 0, 115792089237316195423570985008687907853269984665640564039457584007908834671662, 0⟩
]

private def trace_secpP_m1 : List SafeGcdState := [
  ⟨-9, 118433967310926074592380410596673756764061029962443833286588915680391526399, -107839786668602559178668060348078522694548577690162289924414440996860, -118433967310926074592380410596673756764061029962443833286588915680391526399, -115792089129476408754968425830019847505191461971091986349295294083494393674803⟩,
  ⟨-2, 296559345847259178863745593194808059081179282715420558414840630083573, -26959940540699346057266589583289153622954722306641658684205925662719, -296559345847259178863745593194808059081179282715420558414840630083573, -115792089210356254882871638951421318269980831042685841732815925323702909008944⟩,
  ⟨-25, 26959940531283693454186568437535469488143222682488125517509873893375, -93536104789177786765035829293842113257979682750464, -26959940531283693454186568437535469488143222682488125517509873893375, 93536104789177786765035829293842113257979682750464⟩,
  ⟨-55, 26959940531283693454186568437535469488143222682488125517509873893375, -87112285931760246646623899502532662132736, 115792089210356254892287291554501339415734515177497341356969458490398960778288, 87112285931760246646623899502532662132736⟩,
  ⟨-85, 26959940531283693454186568437535469488143222682488125517509873893375, -81129638414606681695789005144064, 115792089210356254892287291554501339415734515177497341356969458490398960778288, 81129638414606681695789005144064⟩,
  ⟨-115, 26959940531283693454186568437535469488143222682488125517509873893375, -75557863725914323419136, 115792089210356254892287291554501339415734515177497341356969458490398960778288, 75557863725914323419136⟩,
  ⟨-145, 26959940531283693454186568437535469488143222682488125517509873893375, -70368744177664, 115792089210356254892287291554501339415734515177497341356969458490398960778288, 70368744177664⟩,
  ⟨-175, 26959940531283693454186568437535469488143222682488125517509873893375, -65536, 115792089210356254892287291554501339415734515177497341356969458490398960778288, 65536⟩,
  ⟨176, -1, -1645504182817608243053379421236295745125929118804206879730827264, 1, -115792089237314549919388167400444854473848748369895438110338779801029103844399⟩,
  ⟨146, -1, -1532495192082233953339401093531675399398365168649895936, 1, 1532495192082233953339401093531675399398365168649895936⟩,
  ⟨116, -1, -1427247367875868411119469528581644780373540864, 1, 1427247367875868411119469528581644780373540864⟩,
  ⟨86, -1, -1329227693263318772539002381806862336, 1, 1329227693263318772539002381806862336⟩,
  ⟨56, -1, -1237939757540187586600894464, 1, 1237939757540187586600894464⟩,
  ⟨26, -1, -1152921242211188736, 1, 1152921242211188736⟩,
  ⟨0, -2147483159, 3221224739, 2147483159, -3221224739⟩,
  ⟨-11, -4392959, 1, -115792089237316195423570985008687907853269984665640564039457584007908830278704, -1⟩,
  ⟨-2, -9, -2, 9, 2⟩,
  ⟨-25, 1, 0, -1, 0⟩,
  ⟨-55, 1, 0, 115792089237316195423570985008687907853269984665640564039457584007908834671662, 0⟩,
  ⟨-85, 1, 0, 115792089237316195423570985008687907853269984665640564039457584007908834671662, 0⟩
]

private def trace_secpN_1 : List SafeGcdState := [
  ⟨0, 3614789649131557783668953382867592080707769053647844861173001181803353851, -919981220069848432353217222829457877103758287490148105926816022731635194, -115788474447667063865787316055305040260756856510021256537743990140336358140486, -919981220069848432353217222829457877103758287490148105926816022731635194⟩,
  ⟨-2, -120234534882447634295540316952542411217127951766219366728486576576257, -66987333834455314801691081873321145734491187869812504484940210937427, -120234534882447634295540316952542411217127951766219366728486576576257, -66987333834455314801691081873321145734491187869812504484940210937427⟩,
  ⟨0, -1238494788188937204562699453725693533163928668231798368220494699, 6049385574232990747707960116872090304811542547529583739985100772, -1238494788188937204562699453725693533163928668231798368220494699, -115792089237310146037996752017940199892720692188770092840057633557778176393565⟩,
  ⟨0, -49719572433243776861876779220446155035246172688080906430303, -167421658109614109057224821368298540095300441648622365478702, -115792089237316195473290557441931684714714343499521059417851335829599067924640, -167421658109614109057224821368298540095300441648622365478702⟩,
  ⟨-2, 5605468124106557307359672499789700001646305845807482973, 3691704320258011432954369445224343705339659119929543946, -115792089237316195423565379540563801295530204606575114682603516835672354011364, -115792089237316195423567293304367649841404609909629680038899823482398231950391⟩,
  ⟨-2, 267292487174263545113634060047529949884443057520887, -48955269650448912177168456148849168934246346183746, 267292487174263545113634060047529949884443057520887, -48955269650448912177168456148849168934246346183746⟩,
  ⟨-1, -7010032944902882020387249113505929231258913697, 2376418026202057712894082275748917742937871741, -115792089237316195423570985008694917885782467161095291631718669070749420408034, -115792089237316195423570985008685531434811362221362010300329414223775223622596⟩,
  ⟨-4, 104700676236308812273641040893079431675513, -55965323103295503235782551270213813862191, 104700676236308812273641040893079431675513, -55965323103295503235782551270213813862191⟩,
  ⟨-3, -8237270473954322816645252527903218155, 964283646752589377345376784020416411, -8237270473954322816645252527903218155, -115792089237316195423570985008687907852836599995428151793227817764734141077926⟩,
  ⟨-1, -214485227347941305786057990455323, -141860662091934775116276340980320, -214485227347941305786057990455323, -141860662091934775116276340980320⟩,
  ⟨-2, 2643590760225526684417558697, 3939425958214549922719480567, 2643590760225526684417558697, -115792089237316195423570985008687907852837564279070964956646948591595442013770⟩,
  ⟨2, -96029991690812026244659, -190385832108510199672007, -96029991690812026244659, -190385832108510199672007⟩,
  ⟨-2, -15922883475024347709, -6068631425536470007, -15922883475024347709, -6068631425536470007⟩,
  ⟨0, 164481837762799, 76385391628334, -115792089237316195423570985008687907852837564279074904382605162977036323731538, -115792089237316195423570985008687907852837564279074904382605163065132769866003⟩,
  ⟨-4, 10381022461, 1864135279, 10381022461, 1864135279⟩,
  ⟨1, 109695, -17062, 109695, -17062⟩,
  ⟨-2, -1, 5, -115792089237316195423570985008687907852837564279074904382605163141518161494338, 5⟩,
  ⟨-24, 1, 0, 1, 0⟩,
  ⟨-54, 1, 0, 1, 0⟩,
  ⟨-84, 1, 0, 1, 0⟩
]

private def trace_secpN_m1 : List SafeGcdState := [
  ⟨0, 3614789649131557783668953382867592080707769053647844861173001181803353851, 4534770869201406216022170605697049957811527341137992967099817204534989045, -3614789649131557783668953382867592080707769053647844861173001181803353851, -4534770869201406216022170605697049957811527341137992967099817204534989045⟩,
  ⟨-2, -415664135793194884117988338034026754658801551192280669151035110923159, -66987333834455314801691081873321145734491187869812504484940210937427, -115792088821652059630376100890699569818810809620273353190324493990483050571178, -115792089170328861589115670206996825979516418544583716512792658656577950556910⟩,
  ⟨-1, -10860276360277044290853220780018487076459156426827369111749706845, 6049385574232990747707960116872090304811542547529583739985100772, 10860276360277044290853220780018487076459156426827369111749706845, -6049385574232990747707960116872090304811542547529583739985100772⟩,
  ⟨-1, 49719572433243776861876779220446155035246172688080906430303, -217141230542857885919101600588744695130546614336703271909005, -115792089237316195473290557441931684714714343499521059417851335829599067924640, -115792089237316195206429754465830021933735963690330209252058548804814889585332⟩,
  ⟨0, -5605468124106557307359672499789700001646305845807482973, -7519231927955103181764975554355056297952952571685422000, 5605468124106557307359672499789700001646305845807482973, 7519231927955103181764975554355056297952952571685422000⟩,
  ⟨-4, 1050576801581446139948329358429116652832384596460823, 48955269650448912177168456148849168934246346183746, -1050576801581446139948329358429116652832384596460823, -48955269650448912177168456148849168934246346183746⟩,
  ⟨-3, 2495639159905348831189079989489741740492573267, -2376418026202057712894082275748917742937871741, -2495639159905348831189079989489741740492573267, 2376418026202057712894082275748917742937871741⟩,
  ⟨-2, 343021908590055213612619369268631079222015, -55965323103295503235782551270213813862191, -343021908590055213612619369268631079222015, 55965323103295503235782551270213813862191⟩,
  ⟨-4, 31380077996016467872934295344393212019, 964283646752589377345376784020416411, -31380077996016467872934295344393212019, -964283646752589377345376784020416411⟩,
  ⟨2, -214485227347941305786057990455323, 570831116787817386688392321890966, 214485227347941305786057990455323, -115792089237316195423570985008687907852837564849906021170422549829910483385303⟩,
  ⟨0, 10522442676654626529856519831, -3939425958214549922719480567, -10522442676654626529856519831, 3939425958214549922719480567⟩,
  ⟨1, -96029991690812026244659, -673884093108798036529924, -115792089237316195423570985008687907852837564279074904286575171450706135249678, -115792089237316195423570985008687907852837564279074903708721070032720124964413⟩,
  ⟨1, -3785620623951407695, 17425493297390693092, 3785620623951407695, -17425493297390693092⟩,
  ⟨0, 340674730031729, -252578283897264, -340674730031729, -115792089237316195423570985008687907852837564279074904382605162888939877597073⟩,
  ⟨-1, 14109293019, 12245157740, -14109293019, -12245157740⟩,
  ⟨-1, 582599, -346147, -582599, -115792089237316195423570985008687907852837564279074904382605163141518161148190⟩,
  ⟨1, -17, 13, -115792089237316195423570985008687907852837564279074904382605163141518161494320, -115792089237316195423570985008687907852837564279074904382605163141518161494350⟩,
  ⟨-20, 1, 0, -1, 0⟩,
  ⟨-50, 1, 0, 115792089237316195423570985008687907852837564279074904382605163141518161494336, 0⟩,
  ⟨-80, 1, 0, 115792089237316195423570985008687907852837564279074904382605163141518161494336, 0⟩
]

private def trace_secpN_m2 : List SafeGcdState := [
  ⟨-1, -3614789649131557783668953382867592080707769053647844861173001181803353851, -1839962440139696864706434445658915754207516574980296211853632045463270388, -57894237223833531932893658027652520130378428255010628268871995070168179070243, -115791169256096125575138631791465078394960460520787414234499236325495429859143⟩,
  ⟨-2, 92754269309521643679856623364342650713419103819408082245698885979063, -13740132786462995307841846794099880251854423973405642241393845298597, -57896044665035232366546314344272265608590107496247004101006622693608523736700, -57896044611788031318553994850423030529368842013610240204599760450062158097870⟩,
  ⟨-1, -3429307631143421063477024057664325877475584417436578902426738651, -2190812842954483858914324603938632344311655749204780534206243952, -57896044618656383057969920793812215414389949976598714399093863281307867377843, -115792089237315100017149507766758450690535594962902748554730560751251058372361⟩,
  ⟨-1, 112632835679965773642441370247418315126614670895483426915323, -49719572433243776861876779220446155035246172688080906430303, -57896044618658097768101910344326840747639467263246609754609917018500794204830, -57896044618658097686925706287722065495480392529314374673679495226718627532017⟩,
  ⟨1, -2049587091287626190261539718471725183580281057704273135, 5877114698984717939072145827602437776193574509460151189, -57896044618658097711784467710798310113323651369678216328710791430230228610601, -57896044618658097711788431061693446285388318212451253410190678358013810822763⟩,
  ⟨-1, 124349670029327752303713589143263401589527711949081, 26439130728429927949376676845565063721035019581589, -57896044618658097711785492566518788941082658291394246762934282365522936721709, -57896044618658097711785492517563519290633746114225790614085113431276590537963⟩,
  ⟨0, -2495639159905348831189079989489741740492573267, -238442267406582236589995427481647995109403052, -57896044618658097711785492504342706106838829465121857651307836699888834460535, -115792089237316195423570985008687788631703860987956609384891422317520606792811⟩,
  ⟨0, 119160616176873200669489164187775823773251, 7229969970282194197924061647348196048869, -57896044618658097711785492504343953985999090227974052526047163664646992633794, -57896044618658097711785492504343953930033767124678549290264612394433178771603⟩,
  ⟨-3, -523001299933607797882238255739886867, -1928567293505178754690753568040832822, -57896044618658097711785492504343953926418520638887485387403640451631210803735, -115792089237316195423570985008687907852836599995428151793227817764734141077926⟩,
  ⟨-3, 359734357859954367125621289405329, 145249130512013061339563298950006, -57896044618658097711785492504343953926418782319404631121279765133569725449833, -72624565256006530669781649475003⟩,
  ⟨2, -2643590760225526684417558697, 23740396477782259951944313316, -57896044618658097711785492504343953926418782139536130395922468807416871967820, -11870198238891129975972156658⟩,
  ⟨-1, 291438277618663784368599, -96029991690812026244659, -57896044618658097711785492504343953926418782139537452337021720380090972931468, -57896044618658097711785492504343953926418782139537452143287585725353067624839⟩,
  ⟨-2, -6790840268684098461, 3785620623951407695, -57896044618658097711785492504343953926418782139537452191299186150624738697938, -57896044618658097711785492504343953926418782139537452191304474381071056451016⟩,
  ⟨-1, 187903946775061, -176192892268930, -57896044618658097711785492504343953926418782139537452191302581664711054134699, -115792089237316195423570985008687907852837564279074904382605163053421715359872⟩,
  ⟨0, 2924481345, -9577233248, -57896044618658097711785492504343953926418782139537452191302581570760542987841, -115792089237316195423570985008687907852837564279074904382605163141513372877713⟩,
  ⟨1, 143819, 34124, -57896044618658097711785492504343953926418782139537452191302581570759080819078, -17062⟩,
  ⟨-1, -1, -6, -57896044618658097711785492504343953926418782139537452191302581570759080747168, -115792089237316195423570985008687907852837564279074904382605163141518161494334⟩,
  ⟨-25, -1, 0, -57896044618658097711785492504343953926418782139537452191302581570759080747168, -115792089237316195423570985008687907852837564279074904382605163141518161494337⟩,
  ⟨-55, -1, 0, 57896044618658097711785492504343953926418782139537452191302581570759080747169, 0⟩,
  ⟨-85, -1, 0, 57896044618658097711785492504343953926418782139537452191302581570759080747169, 0⟩
]

private def trace_p256P_1 : List SafeGcdState := [
  ⟨-29, -57896044605178124381348723474703786765043071707645157097766815654433548926975, -107839786643494152242967343842058976674532651356691787201476871323648, -57896044605178124381348723474703786765043071707645157097766815654433548926975, -107839786643494152242967343842058976674532651356691787201476871323648⟩,
  ⟨-59, -57896044605178124381348723474703786765043071707645157097766815654433548926975, -100433627742802866029522701950798720749591152515906642378752, 57896044605178124381348723474703786765043071707645157097766815654433548926976, -100433627742802866029522701950798720749591152515906642378752⟩,
  ⟨-89, -57896044605178124381348723474703786765043071707645157097766815654433548926975, -93536104767399715287166370033099055988333330038848, 57896044605178124381348723474703786765043071707645157097766815654433548926976, -93536104767399715287166370033099055988333330038848⟩,
  ⟨70, -1461501636990620551361974531767172749817708281857, 3450873172591812871773493501396008918945160705930064613258897230135295, -1461501636990620551361974531767172749817708281857, 3450873172591812871773493501396008918945160705930064613258897230135295⟩,
  ⟨40, -1461501636990620551361974531767172749817708281857, 3213876087768230211307735841955326727850866923527903318638591, 115792089210356248762697446947946071893095522863928339663766458559049389572094, 3213876087768230211307735841955326727850866923527903318638591⟩,
  ⟨10, -1461501636990620551361974531767172749817708281857, 2991693850919800268637961866602960482585170990340095, 115792089210356248762697446947946071893095522863928339663766458559049389572094, 2991693850919800268637961866602960482585170990340095⟩,
  ⟨-16, 365375409247655137840493632955628245506488008705, 5575186298334581571052454115862754843705344, 365375409247655137840493632955628245506488008705, -115792089210356248762697446949407567954899845080708743143079515446112254148607⟩,
  ⟨13, 340282366841710300967557013907638845441, -5575186293142284713726552306946887689191424, 340282366841710300967557013907638845441, -5575186293142284713726552306946887689191424⟩,
  ⟨-15, -340282366683253975975921826867970048001, -4835703277332616791982080, -340282366683253975975921826867970048001, -115792089210356248762697446949407573530086143415290319031236908641483889836031⟩,
  ⟨-45, -340282366683253975975921826867970048001, -4503599626321920, 115792089210356248762697446949407573529745861048607060219557709481999127805950, -4503599626321920⟩,
  ⟨54, -4294967295, 332306998714115210913986154759979009, -4294967295, -115792089210356248762697446949407573530085811108291600080322717322712337874942⟩,
  ⟨24, -4294967295, 309485009605172282366361601, 115792089210356248762697446949407573530086143415290314195533631308862802886656, 309485009605172282366361601⟩,
  ⟨-3, 4611686014132420609, 288230376151711744, 4611686014132420609, -115792089210356248762697446949407573530086143415290314195533343078490946142207⟩,
  ⟨-33, 4611686014132420609, 268435456, 4611686014132420609, 268435456⟩,
  ⟨58, 1, -1152921503533105152, 1, -1152921503533105152⟩,
  ⟨28, 1, -1073741823, 1, -1073741823⟩,
  ⟨-1, -1, -1, -1, -1⟩,
  ⟨-30, -1, 0, 115792089210356248762697446949407573530086143415290314195533631308867097853950, 0⟩,
  ⟨-60, -1, 0, 115792089210356248762697446949407573530086143415290314195533631308867097853950, 0⟩,
  ⟨-90, -1, 0, 115792089210356248762697446949407573530086143415290314195533631308867097853950, 0⟩
]

private def trace_p256P_m1 : List SafeGcdState := [
  ⟨-28, 57896044605178124381348723474703786765043071707645157097766815654433548926975, -107839786643494152242967343842058976674532651356691787201476871323648, -57896044605178124381348723474703786765043071707645157097766815654433548926975, -115792089102516462119203294706440229688027166740757662838841844107390226530303⟩,
  ⟨-58, 57896044605178124381348723474703786765043071707645157097766815654433548926975, -100433627742802866029522701950798720749591152515906642378752, 57896044605178124381348723474703786765043071707645157097766815654433548926976, 100433627742802866029522701950798720749591152515906642378752⟩,
  ⟨-88, 57896044605178124381348723474703786765043071707645157097766815654433548926975, -93536104767399715287166370033099055988333330038848, 57896044605178124381348723474703786765043071707645157097766815654433548926976, 93536104767399715287166370033099055988333330038848⟩,
  ⟨69, -1461501636990620551361974531767172749817708281857, -3450873172591812871774955003032999539496522680461831786008714938417152, 1461501636990620551361974531767172749817708281857, -115792085759483076170884575174452570497086603918767633733701845300152159436799⟩,
  ⟨39, -1461501636990620551361974531767172749817708281857, -3213876087769691712944726462506688702382634096277721026920448, 1461501636990620551361974531767172749817708281857, 3213876087769691712944726462506688702382634096277721026920448⟩,
  ⟨9, -1461501636990620551361974531767172749817708281857, -2993155352556790889189323841134727655334988698621952, 1461501636990620551361974531767172749817708281857, 2993155352556790889189323841134727655334988698621952⟩,
  ⟨-15, -365375409247655137840493632955628245506488008705, 5575186298334581571052454115862754843705344, 365375409247655137840493632955628245506488008705, -5575186298334581571052454115862754843705344⟩,
  ⟨12, 340282366841710300967557013907638845441, 5575526575509126424027519863960795328036865, -340282366841710300967557013907638845441, -5575526575509126424027519863960795328036865⟩,
  ⟨-14, -340282366604025813480104233348135649281, 4835703277332616791982080, -115792089210356248762697446949407573529745861048686288382053527075518962204670, -4835703277332616791982080⟩,
  ⟨-44, -340282366604025813480104233348135649281, 4503599626321920, 340282366604025813480104233348135649281, -4503599626321920⟩,
  ⟨53, 4294967295, 332306998636743958476664290383233024, -4294967295, -332306998636743958476664290383233024⟩,
  ⟨23, 4294967295, 309485009533114692640178176, 115792089210356248762697446949407573530086143415290314195533631308862802886656, -309485009533114692640178176⟩,
  ⟨-1, 4035225261828997121, -288230376151711744, -115792089210356248762697446949407573530086143415290314195537666534128926851072, -115792089210356248762697446949407573530086143415290314195533343078490946142207⟩,
  ⟨-31, 4035225261828997121, -268435456, -4035225261828997121, 268435456⟩,
  ⟨56, -1, -1008806315457249281, 1, -115792089210356248762697446949407573530086143415290314195532622502551640604670⟩,
  ⟨26, -1, -939524096, 1, 939524096⟩,
  ⟨-2, -3, 1, 3, -1⟩,
  ⟨-28, 1, 0, -1, -115792089210356248762697446949407573530086143415290314195533631308867097853951⟩,
  ⟨-58, 1, 0, 115792089210356248762697446949407573530086143415290314195533631308867097853950, 0⟩,
  ⟨-88, 1, 0, 115792089210356248762697446949407573530086143415290314195533631308867097853950, 0⟩
]

private def trace_p256N_1 : List SafeGcdState := [
  ⟨-1, -1744200709171874418377753819301461888732547642472360085489542799120510103, 1455729279900527561127816174523954126128394993553504933474918897324580554, -1744200709171874418377753819301461888732547642472360085489542799120510103, -115790633481076348235136319133233049575870826829142206837488784142171187463815⟩,
  ⟨-2, 4630204765172070750882835620423187932620106869078585332269585407451, -49689051528294326030643371988848331077409684228507424472113942667467, -115792089205726043997525376198524737909573767291515653473343673728798926636918, -49689051528294326030643371988848331077409684228507424472113942667467⟩,
  ⟨-1, -2711969759752367155013205775239740148285520298993321595600991703, 2010436810380625902766028808365496865418207081108243881919867145, -2711969759752367155013205775239740148285520298993321595600991703, -115792089210354238325887066323504807501188589727270342135341150817186592177224⟩,
  ⟨-1, -65857300283730527826587826205540787417494157767835015963513, -112281095386923263458437604263594694244708859895601160420496, -65857300283730527826587826205540787417494157767835015963513, -112281095386923263458437604263594694244708859895601160420496⟩,
  ⟨-2, -7159625686904771963861609194432465054616433942504414153, -2078871455962775091993527358197040335093538128344963742, -7159625686904771963861609194432465054616433942504414153, -2078871455962775091993527358197040335093538128344963742⟩,
  ⟨-1, -83086152739474297388187523224390183320696412702239, -24095527719353636746526565316855317756570760795345, -115792089210356248762697447032493726269471252612323283566812442381764924746608, -24095527719353636746526565316855317756570760795345⟩,
  ⟨-1, -3827611715134898196823185861774541741452106111, -2710061583981987843367660705822938046204847549, -115792089210356248762697446949411401141712090122332583528284033602809964150480, -2710061583981987843367660705822938046204847549⟩,
  ⟨6, -11219932092973913093592899308223403636649, 352172005972495669986684999152188038816046, -11219932092973913093592899308223403636649, 352172005972495669986684999152188038816046⟩,
  ⟨-6, 21118421962857676255456786735779227551, -68896523305974024938043337500577020, -115792089210356248762697446949407573529975836802172902666166802274332732816818, -115792089210356248762697446949407573529997024120659066316447197104406012621389⟩,
  ⟨0, 75497049840068761192467989861255, 46408776720519675265242068333724, 75497049840068761192467989861255, 46408776720519675265242068333724⟩,
  ⟨1, -1907208658857235535139460191, -1419627900662214307629583853, -1907208658857235535139460191, -1419627900662214307629583853⟩,
  ⟨-1, -68612146587687356539967, -44694781542641515750791, -68612146587687356539967, -44694781542641515750791⟩,
  ⟨-2, 4803831316821129177, 2725982647730003849, -115792089210356248762697446949407573529996955224135760342417455229751690915192, -115792089210356248762697446949407573529996955224135760342419533078420782040520⟩,
  ⟨0, 119468488558787, 47087158402388, 119468488558787, 47087158402388⟩,
  ⟨0, 1963830201, 2357887805, 1963830201, 2357887805⟩,
  ⟨0, 65291, 138280, 65291, 138280⟩,
  ⟨2, 1, 4, 1, 4⟩,
  ⟨-27, 1, 0, 1, 0⟩,
  ⟨-57, 1, 0, 1, 0⟩,
  ⟨-87, 1, 0, 1, 0⟩
]

private def trace_p256N_m1 : List SafeGcdState := [
  ⟨-2, -8144060687316678377388893806952293918454432914524090123418466192010691417, -3199929989072401979505569993825416014860942636025865018964461696445090657, -115783945149668932084320058055600621236078500791221236252298840594876501352952, -115788889280367176360717941379413748113982094281499734477403294599372066953712⟩,
  ⟨-3, 411403026521870820497795482772056212417137794435295151773720297562089, 153697359350055048842812951586968181164849159554600858748611413409852, -411403026521870820497795482772056212417137794435295151773720297562089, -153697359350055048842812951586968181164849159554600858748611413409852⟩,
  ⟨-1, 2711969759752367155013205775239740148285520298993321595600991703, 12858315849390094522818851909324457458560288277081530264323833957, -115792089210358960732457199316562586735772194964284045862721252382664113036072, -12858315849390094522818851909324457458560288277081530264323833957⟩,
  ⟨0, 383267081263962526007162590848837989561341281814569625718471, 112281095386923263458437604263594694244708859895601160420496, -383267081263962526007162590848837989561341281814569625718471, -112281095386923263458437604263594694244708859895601160420496⟩,
  ⟨1, -7159625686904771963861609194432465054616433942504414153, 2078871455962775091993527358197040335093538128344963742, 7159625686904771963861609194432465054616433942504414153, -115792089210356248762699525820863536305088948751493957382757352599196857008111⟩,
  ⟨-4, 1058520846450339091749222147369423923067085104496699, 190267833198302231522901611765635684397963586199823, -1058520846450339091749222147369423923067085104496699, -190267833198302231522901611765635684397963586199823⟩,
  ⟨0, 7012634620793053176647456961517210443367284085, 16735330825568094196662574628857358932939415719, -7012634620793053176647456961517210443367284085, -16735330825568094196662574628857358932939415719⟩,
  ⟨0, 11219932092973913093592899308223403636649, -623962086116234769155897240663248077572417, -115792089210356248762697446949407573541216887317109673436015158369291915681018, -115792089210356248762697446949407572906034869107900991186525018397820434471952⟩,
  ⟨0, 20153870636574039906324180010771149271, 68896523305974024938043337500577020, -20153870636574039906324180010771149271, -68896523305974024938043337500577020⟩,
  ⟨2, -75497049840068761192467989861255, -2746982067362024488856073556532711, 75497049840068761192467989861255, -115792089210356248762697446949407573529996952477153692980397770204994955511658⟩,
  ⟨-1, -50605701020601015743545762803, -8116415393623963368067717102, 50605701020601015743545762803, 8116415393623963368067717102⟩,
  ⟨3, -247391272758253419543131, 539477327059148354837053, 247391272758253419543131, -539477327059148354837053⟩,
  ⟨1, 14144600484114408001, -10770483857745525631, -115792089210356248762697446949407573529996955224135760342436403661552626452370, -115792089210356248762697446949407573529996955224135760342411488577210766518738⟩,
  ⟨-1, -1249560290216099, 47087158402388, 1249560290216099, -47087158402388⟩,
  ⟨-1, -7467721019, 27512996271, 7467721019, -115792089210356248762697446949407573529996955224135760342422259061096025040640⟩,
  ⟨-1, -856765, -622402, 856765, 622402⟩,
  ⟨-2, 15, -11, -15, 11⟩,
  ⟨-20, 1, 0, -1, 0⟩,
  ⟨-50, 1, 0, 115792089210356248762697446949407573529996955224135760342422259061068512044368, 0⟩,
  ⟨-80, 1, 0, 115792089210356248762697446949407573529996955224135760342422259061068512044368, 0⟩
]

private def trace_p256N_4 : List SafeGcdState := [
  ⟨0, -1167257850629180703877878529746446363524242344634649781460294995528651005, -2321143567714568132877629108856477413940852940310070389518790602712369201, -86844358722229843867199054681688116759088597478687978919262059369550266196028, -86844647193659115214056304619332894266851201631336897774414073993452062125577⟩,
  ⟨2, 4630204765172070750882835620423187932620106869078585332269585407451, -221907229939037657876987666057509263972739271259422624549803697707123, -86844066906609635380730067524334971242391919434946793539547047962733987681414, -28948022358065869675433776206598809896876554799218757900461220902718052437873⟩,
  ⟨-1, -94162037734597853975502092257232983183732572546989259123506529, 2711969759752367155013205775239740148285520298993321595600991703, -86844066907767210112532518861519174023020780726347616189959831043116164909909, -86844066907766508579583147120266926846053906483064748876741945965402483785351⟩,
  ⟨-1, -65857300283730527826587826205540787417494157767835015963513, -119837880129040414700811286026674839891364650743229561864419, -86844066907767186588487410282988312104144672969487017111190233737760138024155, -28948022302589062220633831769611997057702060312702650058446727451074518477197⟩,
  ⟨3, -1155860136946328404112500238355696285757718570875440815, 17562366919421727600874111339633731626435901080383381488, -28948022302589062190674650702386129964600266931093529009677004194909846871296, -115792089210356248762693056357677718098096736696300851909515650085798416198997⟩,
  ⟨-2, 516805651687839758825665698927785902938970107018449, 96382110877414546986106261267421271026283043181380, -28948022302589062190674361608150480460539299099617515353659089030524601256480, -115792089210356248762697446925312045810643318477609195025566941304497751249024⟩,
  ⟨-2, 8912479907497721722473898537196133066208605785, 5727457001839566742649627437453464364293427811, -28948022302589062190674361737349665262522364375603321610971265732000575859646, -86844066907767186572023085212054248283247256526416157849957330929710310676324⟩,
  ⟨-2, -271790080143739099169212241511060038756371, 22439864185947826187185798616446807273298, -28948022302589062190674361737351893450446758841968714877908625143032137700185, -57896044605178124381348723474703786759388511565580923624414679876422554203860⟩,
  ⟨-3, 12299666979693001063387239535705368991, -275586093223896099752173350002308080, -86844066907767186572023085212055680147494641501356897006550847485917457691029, -115792089210356248762697446949407573529997024120659066316447197104406012621389⟩,
  ⟨-1, -17320503600970589338016146806193, 185635106882078701060968273334896, -86844066907767186572023085212055680147497716422431946157059341630305420734825, 46408776720519675265242068333724⟩,
  ⟨-1, 10424976062830521380916963309, 5678511602648857230518335412, -28948022302589062190674361737351893382499238806031333841589857134921898770265, -115792089210356248762697446949407573529996955224134340714521596846760882460516⟩,
  ⟨-1, -503000167824301850737633, -261888792160948762849624, -86844066907767186572023085212055680147497716418101820382566736251876846717685, -115792089210356248762697446949407573529996955224135760407894457101305702756775⟩,
  ⟨-8, -87231193649899620805, 1296267957277757042, -86844066907767186572023085212055680147497716418101820256838502094213858938478, -57896044605178124381348723474703786764998477612067880171210805463544936582924⟩,
  ⟨-1, 250226408449049, 612918935245617, -28948022302589062190674361737351893382499238806033940085605564702710525898830, -28948022302589062190674361737351893382499238806033940085605564612037394199688⟩,
  ⟨-2, -54702970947, -5116291033, -28948022302589062190674361737351893382499238806033940085605564765280803753829, -86844066907767186572023085212055680147497716418101820256816694295802663106035⟩,
  ⟨0, -111479, -922624, -28948022302589062190674361737351893382499238806033940085605564765267128038962, -230656⟩,
  ⟨-2, 19, 14, -86844066907767186572023085212055680147497716418101820256816694295801384033272, -57896044605178124381348723474703786764998477612067880171211129530534256022181⟩,
  ⟨-22, -1, 0, -86844066907767186572023085212055680147497716418101820256816694295801384033277, -115792089210356248762697446949407573529996955224135760342422259061068512044369⟩,
  ⟨-52, -1, 0, 28948022302589062190674361737351893382499238806033940085605564765267128011092, 0⟩,
  ⟨-82, -1, 0, 28948022302589062190674361737351893382499238806033940085605564765267128011092, 0⟩
]

private def trace_hard256 : List SafeGcdState := [
  ⟨-1, 1708345376233602477087528556484839796437943591627498215137823752410676343, -1532233407654920685576704172648050452426878433061701206994754682576095420, -21992297043625318450828855324797081701840816480392209693645778451466183268360, -10382311752535960631181000507316859522697479111120637444346842147971147619556⟩,
  ⟨-1, -185596383754998786025824409793318682616570034211939117537991180971543, -236180529928090258713988757195653321631137305739971923204870990824120, -2370673678400219552573596332201142522001753991072678353438112678691900140782, -7738914130498942800904974544135201313991567674699691552949139694707218350679⟩,
  ⟨-2, 16794965623851325162478909588145718100919859987613203877515557107, 16895909420208592099356457716327471225862846386135674334364005620, -17006246440490341866622174436707380808355615488779699954492381422618826387128, -22083974600655020229727346044419634373586699607013120366705052776057378645498⟩,
  ⟨0, 1783163001807719611784528230731605797817278680002175821689687, 378348318190570229484751114551446207991546357116562786951049, -23136126483694781070256021229828863003006986932681980349621521887701937373748, -9275832693433730900717372360276039760972626315358248746489871682099421649651⟩,
  ⟨-3, 432520053833225372303331279431032539938489909708770191821, 57177083840285186616147834089610517187057309149074532285, -25264715353939485559624368976483893424185432178237416078120390197904921840540, -1032111303527693009723834202897529740484782410889072457987643534221253973522⟩,
  ⟨-4, -39267361093896942335694217331752580251585747995302123, -6749358229091167505963731673160158528027711928241675, -4596957279790981136726154384593216817884295878217467139157735716275472956587, -6488997353931415273341209675146123704607164860354334935855593824553355891003⟩,
  ⟨0, -1620611072797139300817508228251182136788302999397, 994942311603524463447536699894320992062268715844, -15038597927932882668619591651910354603543957156942570770442115381420290576639, -30007918535161606042816652854282703165989966209518283330755807320914040204446⟩,
  ⟨-1, 263265651883192210759120344684593226770508905, 141281927605858912364660941083777515567691336, -11835030568712610510707014115002449964529712522519952541174336523966729397007, -2391310283522888938271837592443383597990134059230745134249625462341860180972⟩,
  ⟨-2, -23502602808461251870039745507455897398079, -16576510385722263858463533952968168377512, -16564441091329782865063620942995631822359052423344930599495431802335147136334, -7701686774352746316896108379794106148715119255600597780497668984414516686514⟩,
  ⟨-3, -2736383657121826093313566754918708999, -1019204154517983266726310065779878542, -20521162158894719877154784260141114643185154107682075065324387213653320505483, -8499248144487464662422473702937254877149618229568753372350128488278088392630⟩,
  ⟨0, 78911785403942304449495740719823, 224455461620679897358179416427845, -17409113917042109476550702317879858088682632163844697963360253203225944109796, -15489012663355210292232665682814414916676615263312587193342427323125706849799⟩,
  ⟨1, 8682332987332053612433979909, 16061138202299079126473761949, -26716729929425007624742773392443178657235067876638500086932125899027978241549, -24841357525554182313835150119859697230523663126131455363415193310404012322609⟩,
  ⟨-3, -4089914252100898321379199, -764306304008069981481022, -6635152756616821336734508909638988692583674101590574447687206597957678789339, -21097780255165230165853069561828022649097190093241674003957049407606195767428⟩,
  ⟨-2, 208794733365581219007, 135505252011687741944, -18507384853715328124320280892337316053161461902347703308195161062298730520327, -9783240409125255121584890249691161840408469940179790807080763905843284259909⟩,
  ⟨-3, -9865873700417593, 6450809982134450, -3225269430810763616705424868747167538930559175069184871652130598850617924766, -826692354366538833394867317171095765296662621484004081631869248048477664004⟩,
  ⟨-1, 1315429135125, -1092144030356, -23469379150500750133098674294524569060444657749854503617244043888068830594902, -539954608878814646314672652146257798494167985813841368332192045131744437205⟩,
  ⟨1, -69752617, 265683728, -18058313071770346202587926520294983062084990192657086247416362482688042527529, -6812679714852351368548839689118641247199032249965437781033526572882505293800⟩,
  ⟨-1, 15713, 18500, -16686188123243349602662365654440118526091660907187094508030685553028062342772, -16955263552963495713932935951947444146128485107359298161774203107959602396752⟩,
  ⟨-2, 1, -1, -13822554530508097100423139327255813820489525215962708257298655603490891175667, -16203314839013607087237046748164642759467037490730897128077501566715018541036⟩,
  ⟨-28, -1, 0, -16203314839013607087237046748164642759467037490730897128077501566715018541036, -30025869369521704187660186075420456579956562706693605385376157170205909716703⟩
]

/-- Real 256-bit odd coprime pair (`0 < g < f < 2^256`) requiring `573` half-delta divsteps:
    fails to converge at `19 x 30 = 570` divsteps (`g ≠ 0`), converges at `20 x 30 = 600`
    divsteps (`g = 0, f = -1`). -/
def hardPair256Mod : Int :=
  0x42620a3173a09d2cce5d6ea5b9a40b26391ebc4cdf96d192c5c0c197e3060edf

def hardPair256Inv30 : Int :=
  0x1e392d1f

def hardPair256Arg : Int :=
  0x33bd01f5aa7f805b000fe5ec32d078da21a40d6c8f04f27abac71ba9bbb66a5c

section CertifiedKernelTraces
set_option maxRecDepth 4096

private theorem trace_secpP_1_eq :
    runBlocks 20 .secp256k1P 1 = trace_secpP_1.getLast (by decide) :=
  runBlocksGeneric_of_checkTrace (modVal .secp256k1P) ((modInfo .secp256k1P).inv30 : Int) 1
    0 (initState (modVal .secp256k1P) 1) trace_secpP_1
    (trace_secpP_1.getLast (by decide)) rfl rfl

private theorem trace_secpP_m1_eq :
    runBlocks 20 .secp256k1P (modVal .secp256k1P - 1) = trace_secpP_m1.getLast (by decide) :=
  runBlocksGeneric_of_checkTrace (modVal .secp256k1P) ((modInfo .secp256k1P).inv30 : Int)
    (modVal .secp256k1P - 1) 0 (initState (modVal .secp256k1P) (modVal .secp256k1P - 1))
    trace_secpP_m1 (trace_secpP_m1.getLast (by decide)) rfl rfl

private theorem trace_secpN_1_eq :
    runBlocks 20 .secp256k1N 1 = trace_secpN_1.getLast (by decide) :=
  runBlocksGeneric_of_checkTrace (modVal .secp256k1N) ((modInfo .secp256k1N).inv30 : Int) 1
    0 (initState (modVal .secp256k1N) 1) trace_secpN_1
    (trace_secpN_1.getLast (by decide)) rfl rfl

private theorem trace_secpN_m1_eq :
    runBlocks 20 .secp256k1N (modVal .secp256k1N - 1) = trace_secpN_m1.getLast (by decide) :=
  runBlocksGeneric_of_checkTrace (modVal .secp256k1N) ((modInfo .secp256k1N).inv30 : Int)
    (modVal .secp256k1N - 1) 0 (initState (modVal .secp256k1N) (modVal .secp256k1N - 1))
    trace_secpN_m1 (trace_secpN_m1.getLast (by decide)) rfl rfl

private theorem trace_secpN_m2_eq :
    runBlocks 20 .secp256k1N (modVal .secp256k1N - 2) = trace_secpN_m2.getLast (by decide) :=
  runBlocksGeneric_of_checkTrace (modVal .secp256k1N) ((modInfo .secp256k1N).inv30 : Int)
    (modVal .secp256k1N - 2) 0 (initState (modVal .secp256k1N) (modVal .secp256k1N - 2))
    trace_secpN_m2 (trace_secpN_m2.getLast (by decide)) rfl rfl

private theorem trace_p256P_1_eq :
    runBlocks 20 .p256P 1 = trace_p256P_1.getLast (by decide) :=
  runBlocksGeneric_of_checkTrace (modVal .p256P) ((modInfo .p256P).inv30 : Int) 1
    0 (initState (modVal .p256P) 1) trace_p256P_1
    (trace_p256P_1.getLast (by decide)) rfl rfl

private theorem trace_p256P_m1_eq :
    runBlocks 20 .p256P (modVal .p256P - 1) = trace_p256P_m1.getLast (by decide) :=
  runBlocksGeneric_of_checkTrace (modVal .p256P) ((modInfo .p256P).inv30 : Int)
    (modVal .p256P - 1) 0 (initState (modVal .p256P) (modVal .p256P - 1))
    trace_p256P_m1 (trace_p256P_m1.getLast (by decide)) rfl rfl

private theorem trace_p256N_1_eq :
    runBlocks 20 .p256N 1 = trace_p256N_1.getLast (by decide) :=
  runBlocksGeneric_of_checkTrace (modVal .p256N) ((modInfo .p256N).inv30 : Int) 1
    0 (initState (modVal .p256N) 1) trace_p256N_1
    (trace_p256N_1.getLast (by decide)) rfl rfl

private theorem trace_p256N_m1_eq :
    runBlocks 20 .p256N (modVal .p256N - 1) = trace_p256N_m1.getLast (by decide) :=
  runBlocksGeneric_of_checkTrace (modVal .p256N) ((modInfo .p256N).inv30 : Int)
    (modVal .p256N - 1) 0 (initState (modVal .p256N) (modVal .p256N - 1))
    trace_p256N_m1 (trace_p256N_m1.getLast (by decide)) rfl rfl

private theorem trace_p256N_4_eq :
    runBlocks 20 .p256N 4 = trace_p256N_4.getLast (by decide) :=
  runBlocksGeneric_of_checkTrace (modVal .p256N) ((modInfo .p256N).inv30 : Int) 4
    0 (initState (modVal .p256N) 4) trace_p256N_4
    (trace_p256N_4.getLast (by decide)) rfl rfl

private theorem trace_hard256_19_eq :
    runBlocksGeneric 19 hardPair256Mod hardPair256Inv30 hardPair256Arg =
      (trace_hard256.take 19).getLast (by decide) :=
  runBlocksGeneric_of_checkTrace hardPair256Mod hardPair256Inv30 hardPair256Arg
    0 (initState hardPair256Mod hardPair256Arg) (trace_hard256.take 19)
    ((trace_hard256.take 19).getLast (by decide)) rfl rfl

private theorem trace_hard256_20_eq :
    runBlocksGeneric 20 hardPair256Mod hardPair256Inv30 hardPair256Arg =
      trace_hard256.getLast (by decide) :=
  runBlocksGeneric_of_checkTrace hardPair256Mod hardPair256Inv30 hardPair256Arg
    0 (initState hardPair256Mod hardPair256Arg) trace_hard256
    (trace_hard256.getLast (by decide)) rfl rfl

end CertifiedKernelTraces

/-- Positive non-vacuity witness for `mars_sfc020_canonical_inverse` at `k = 20` (600 steps)
    on `secp256k1` prime `p` and `a = 1`. -/
theorem mars_sfc020_canonical_inverse_witness :
    ∃ (c : SafeGcdModulus) (a : Int) (k : Nat),
      0 < a ∧ a < modVal c ∧ (runBlocks k c a).g = 0 := by
  refine ⟨.secp256k1P, 1, 20, by decide, by decide, ?_⟩
  rw [trace_secpP_1_eq]
  decide

/-- Premise-drop negative control (`a_pos`): dropping `0 < a` admits `a = 0` (which converges
    at `k = 20` with `g = 0, f = m`) and falsifies `safeGcdInverseConclusion`. -/
theorem mars_sfc020_canonical_inverse_drop_a_pos :
    ∃ (c : SafeGcdModulus) (a : Int) (k : Nat),
      a < modVal c ∧ (runBlocks k c a).g = 0 ∧
      ¬ (0 < a) ∧
      ¬ safeGcdInverseConclusion (modVal c) a (runBlocks k c a) := by
  refine ⟨.secp256k1P, 0, 20, by decide, (runBlocks_zero_input 20 .secp256k1P).2.2.1,
    by decide, ?_⟩
  intro h
  rcases h with ⟨_, _, _, hMul, _⟩
  rw [Int.zero_mul] at hMul
  simp at hMul

/-- Algebraic lemma: input `a = m` reaches `g = 0, f = m` in 1 divstep (hence after 1 block). -/
private theorem runBlocks_self_g_zero (c : SafeGcdModulus) :
    (runBlocks 1 c (modVal c)).g = 0 := by
  unfold runBlocks
  simp only [runBlocksGeneric, blockStep30, initState]
  have hodd : modVal c % 2 = 1 := modVal_odd c
  have hstep1 : divstepIter 30 (-1) (modVal c) (modVal c) =
      divstepIterAux 29 (-1) (modVal c) 0 0 2 (-1) 1 := by
    unfold divstepIter
    conv => lhs; unfold divstepIterAux
    have hlt : (-1 : Int) < 0 := by decide
    have hsub : modVal c - modVal c = 0 := Int.sub_self _
    have hdiv0 : (0 : Int) / 2 = 0 := rfl
    rw [ite_eq_left_of_eq_true _ _ (eq_true hodd), ite_eq_left_of_eq_true _ _ (eq_true hlt), hsub, hdiv0]
    rfl
  rw [hstep1]
  have hz := divstepIterAux_zero_g 29 (-1) (modVal c) 0 2 (-1) 1
  cases hp : divstepIterAux 29 (-1) (modVal c) 0 0 2 (-1) 1 with
  | mk s T =>
    simp only [hp] at hz
    rcases hz with ⟨hs, _⟩
    simp [hs]

/-- Premise-drop negative control (`a_lt_m`): dropping `a < modVal c` admits `a = modVal c`
    (which converges at `k = 1` with `g = 0, |f| = m ≠ 1`) and falsifies `safeGcdInverseConclusion`. -/
theorem mars_sfc020_canonical_inverse_drop_a_lt_m :
    ∃ (c : SafeGcdModulus) (a : Int) (k : Nat),
      0 < a ∧ (runBlocks k c a).g = 0 ∧
      ¬ (a < modVal c) ∧
      ¬ safeGcdInverseConclusion (modVal c) a (runBlocks k c a) := by
  refine ⟨.secp256k1P, modVal .secp256k1P, 1, by decide,
    runBlocks_self_g_zero .secp256k1P, by decide, ?_⟩
  intro h
  rcases h with ⟨_, _, _, hMul, _⟩
  have h0 : (modVal .secp256k1P *
      normalizeValue (runBlocks 1 .secp256k1P (modVal .secp256k1P)).d
        (runBlocks 1 .secp256k1P (modVal .secp256k1P)).f (modVal .secp256k1P)) %
      modVal .secp256k1P = 0 :=
    Int.mul_emod_right _ _
  omega

/-- Premise-drop negative control (`converged`): dropping `g = 0` (`k = 0`, `a = 1`, `g = 1 ≠ 0`)
    has `f = m ≠ ±1`, falsifying `safeGcdInverseConclusion`. -/
theorem mars_sfc020_canonical_inverse_drop_converged :
    ∃ (c : SafeGcdModulus) (a : Int) (k : Nat),
      0 < a ∧ a < modVal c ∧
      ¬ ((runBlocks k c a).g = 0) ∧
      ¬ safeGcdInverseConclusion (modVal c) a (runBlocks k c a) := by
  refine ⟨.secp256k1P, 1, 0, by decide, by decide, by decide, ?_⟩
  intro h
  rcases h with ⟨hfpm1, _, _, _, _⟩
  have hbad : ¬ ((runBlocks 0 .secp256k1P 1).f = 1 ∨ (runBlocks 0 .secp256k1P 1).f = -1) := by
    decide
  exact hbad hfpm1

/-- Terminal sign-correction negative control (`design.md:173`, `spec.md:69`):
    On the realizable 600-step terminal state `s = runBlocks 20 .secp256k1P 1`, we have
    `s.g = 0` and **`s.f = -1`**. Omitting sign correction (`fSign := 1`) produces `m - 1`,
    which fails the inverse congruence `(1 * (m - 1)) % m = m - 1 ≠ 1`. -/
theorem sfc020_omitted_sign_correction_fails_on_neg_f :
    let s := runBlocks 20 .secp256k1P 1
    s.g = 0 ∧ s.f = -1 ∧
    (1 * normalizeValue s.d s.f (modVal .secp256k1P)) % modVal .secp256k1P = 1 ∧
    (1 * normalizeValue s.d 1 (modVal .secp256k1P)) % modVal .secp256k1P ≠ 1 := by
  dsimp only
  rw [trace_secpP_1_eq]
  decide

/-- Exact 600-step convergence + inverse witnesses across ALL FOUR moduli (`a = 1`, `a = m - 1`,
    and realized `f = -1` cases), checked purely in the Lean 4.35.0 kernel (ZERO `native_decide`). -/
theorem sfc018_witness_secp256k1P :
    let m := modVal .secp256k1P
    (runBlocks 20 .secp256k1P 1).g = 0 ∧ (runBlocks 20 .secp256k1P 1).f = -1 ∧
    safeGcd600Output .secp256k1P 1 = 1 ∧
    (runBlocks 20 .secp256k1P (m - 1)).g = 0 ∧ (runBlocks 20 .secp256k1P (m - 1)).f = 1 ∧
    safeGcd600Output .secp256k1P (m - 1) = m - 1 := by
  dsimp only [safeGcd600Output, safeGcdOutput]
  rw [trace_secpP_1_eq, trace_secpP_m1_eq]
  decide

theorem sfc018_witness_secp256k1N :
    let m := modVal .secp256k1N
    (runBlocks 20 .secp256k1N 1).g = 0 ∧ (runBlocks 20 .secp256k1N 1).f = 1 ∧
    safeGcd600Output .secp256k1N 1 = 1 ∧
    (runBlocks 20 .secp256k1N (m - 1)).g = 0 ∧ (runBlocks 20 .secp256k1N (m - 1)).f = 1 ∧
    safeGcd600Output .secp256k1N (m - 1) = m - 1 ∧
    (runBlocks 20 .secp256k1N (m - 2)).g = 0 ∧ (runBlocks 20 .secp256k1N (m - 2)).f = -1 := by
  dsimp only [safeGcd600Output, safeGcdOutput]
  rw [trace_secpN_1_eq, trace_secpN_m1_eq, trace_secpN_m2_eq]
  decide

theorem sfc018_witness_p256P :
    let m := modVal .p256P
    (runBlocks 20 .p256P 1).g = 0 ∧ (runBlocks 20 .p256P 1).f = -1 ∧
    safeGcd600Output .p256P 1 = 1 ∧
    (runBlocks 20 .p256P (m - 1)).g = 0 ∧ (runBlocks 20 .p256P (m - 1)).f = 1 ∧
    safeGcd600Output .p256P (m - 1) = m - 1 := by
  dsimp only [safeGcd600Output, safeGcdOutput]
  rw [trace_p256P_1_eq, trace_p256P_m1_eq]
  decide

theorem sfc018_witness_p256N :
    let m := modVal .p256N
    (runBlocks 20 .p256N 1).g = 0 ∧ (runBlocks 20 .p256N 1).f = 1 ∧
    safeGcd600Output .p256N 1 = 1 ∧
    (runBlocks 20 .p256N (m - 1)).g = 0 ∧ (runBlocks 20 .p256N (m - 1)).f = 1 ∧
    safeGcd600Output .p256N (m - 1) = m - 1 ∧
    (runBlocks 20 .p256N 4).g = 0 ∧ (runBlocks 20 .p256N 4).f = -1 := by
  dsimp only [safeGcd600Output, safeGcdOutput]
  rw [trace_p256N_1_eq, trace_p256N_m1_eq, trace_p256N_4_eq]
  decide

/-- Algebraic lemma for `sfc018_drop_bounded_input_pow700`: starting at `(zeta, f, 2^(j + r))`
    with `r ≥ 1`, `j` divsteps divide `g` by `2` on every step, yielding `(zeta - j, f, 2^r)`. -/
private theorem divstepIterAux_pow2 (j r : Nat) (zeta f u v q r' : Int) (_hr : 1 ≤ r) :
    (divstepIterAux j zeta f ((2 : Int) ^ (j + r)) u v q r').1 =
      (zeta - (j : Int), f, (2 : Int) ^ r) := by
  induction j generalizing zeta u v q r' with
  | zero =>
    simp [divstepIterAux]
  | succ j' ih =>
    simp only [divstepIterAux]
    have hpow : (2 : Int) ^ (j' + 1 + r) = 2 * (2 : Int) ^ (j' + r) := by
      have : j' + 1 + r = (j' + r) + 1 := by omega
      rw [this, Int.pow_succ, Int.mul_comm]
    have heven : ((2 : Int) ^ (j' + 1 + r)) % 2 = 0 := by
      rw [hpow, Int.mul_emod_right]
    have hnot1 : ¬ (((2 : Int) ^ (j' + 1 + r)) % 2 = 1) := by omega
    have hdiv : ((2 : Int) ^ (j' + 1 + r)) / 2 = (2 : Int) ^ (j' + r) := by
      rw [hpow, Int.mul_ediv_cancel_left _ (by omega)]
    simp only [hnot1, hdiv, ↓reduceIte]
    have hrec := ih (zeta - 1) (2 * u) (2 * v) q r'
    rw [hrec]
    congr 1; omega

/-- Concrete `SFC-018` bounded-input `drop` control: dropping the 256-bit domain bound
    (`f = 1, g = 2^700` initialized at `zeta = -1`) STILL has `g = 2^100 ≠ 0` after 600 divsteps
    (proved algebraically with ZERO big-integer `decide`!). -/
theorem sfc018_drop_bounded_input_pow700 :
    let res := (divstepIter 600 (-1) 1 ((2 : Int) ^ 700)).1
    res = (-601, 1, (2 : Int) ^ 100) ∧ res.2.2 ≠ 0 := by
  have h := divstepIterAux_pow2 600 100 (-1) 1 1 0 0 1 (by omega)
  have h700 : 600 + 100 = 700 := rfl
  rw [h700] at h
  have hres : (divstepIter 600 (-1) 1 ((2 : Int) ^ 700)).1 = (-601, 1, (2 : Int) ^ 100) := h
  refine ⟨hres, ?_⟩
  rw [show (divstepIter 600 (-1) 1 ((2 : Int) ^ 700)).1.2.2 = (2 : Int) ^ 100 from
    congrArg (fun t => t.2.2) hres]
  have hpos : (0 : Int) < (2 : Int) ^ 100 := Int.pow_pos (by omega)
  exact Int.ne_of_gt hpos

/-- Concrete `SFC-018` zero-block schedule negative control (`spec.md:37`):
    a `0`-block schedule leaves `g = 1 ≠ 0` on `a = 1` for all four moduli. -/
theorem sfc018_zero_block_fails_on_one (c : SafeGcdModulus) :
    (runBlocks 0 c 1).g ≠ 0 := by
  cases c <;> decide

/-- Concrete `SFC-018` shorter-schedule (`19 x 30 = 570` divsteps) non-converging witness:
    A real 256-bit odd coprime pair `(f, g)` (`0 < g < f < 2^256`) requiring `573` divsteps
    STILL has `g ≠ 0` after `19` blocks (`570` divsteps), while converging to `g = 0, f = -1`
    and producing the exact modular inverse after `20` blocks (`600` divsteps). -/
theorem sfc018_shorter_schedule_19blocks_fails :
    0 < hardPair256Arg ∧
    hardPair256Arg < hardPair256Mod ∧
    hardPair256Mod < 2 ^ 256 ∧
    hardPair256Mod % 2 = 1 ∧
    (hardPair256Mod * hardPair256Inv30) % B30 = 1 ∧
    (runBlocksGeneric 19 hardPair256Mod hardPair256Inv30 hardPair256Arg).g ≠ 0 ∧
    (runBlocksGeneric 20 hardPair256Mod hardPair256Inv30 hardPair256Arg).g = 0 ∧
    (runBlocksGeneric 20 hardPair256Mod hardPair256Inv30 hardPair256Arg).f = -1 := by
  rw [trace_hard256_19_eq, trace_hard256_20_eq]
  decide

/-! ==========================================================================
    Section 8: Kernel Axiom Audit (Zero `sorry`, Zero `ofReduceBool`, Zero `trustCompiler`)
    ========================================================================== -/

#print axioms modInfo_decode_eq_standard
#print axioms standardModulus_bounds
#print axioms standardModulus_odd
#print axioms modInfo_inv30_correct
#print axioms modInfo_limbs_in_range
#print axioms bad_inv30_rejected
#print axioms bad_modulus_limb_rejected
#print axioms secp256k1P_prime
#print axioms secp256k1N_prime
#print axioms p256P_prime
#print axioms p256N_prime
#print axioms standardModulus_prime
#print axioms standardModulus_coprime
#print axioms innerStepExact_eq
#print axioms divstep_lowbit_congruence
#print axioms divstepIter_invariants
#print axioms updateDE_exact_and_bounds
#print axioms runBlocks_invariants
#print axioms mars_sfc017_block_refinement
#print axioms mars_sfc017_block_refinement_witness
#print axioms mars_sfc017_block_refinement_drop_odd_f
#print axioms mars_sfc017_block_refinement_drop_init_zeta
#print axioms sfc017_mutant_wrong_shift_falsified
#print axioms decode9_encode9
#print axioms signed30_sign_bit_exact
#print axioms encode9_valid_of_bounds
#print axioms reachable_block_limb_bounds
#print axioms normalize_pass1_step_safe
#print axioms normalize_pass2_step_safe
#print axioms update_de_limb_step_safe
#print axioms unsigned32_wrap_and_mask_exact
#print axioms mars_sfc019_limb_bounds
#print axioms mars_sfc019_limb_bounds_witness
#print axioms mars_sfc019_limb_bounds_drop_matrix_bound
#print axioms mars_sfc019_limb_bounds_drop_limb_norm
#print axioms mars_sfc019_limb_bounds_drop_carry
#print axioms mars_sfc019_limb_bounds_drop_md
#print axioms encode9_decode9_of_lower
#print axioms update_de_top_limb_step_safe
#print axioms update_fg_limb_step_safe
#print axioms update_fg_top_limb_step_safe
#print axioms mars_sfc019_reachable_block_bounds
#print axioms mars_sfc019_reachable_block_bounds_witness
#print axioms mars_sfc019_reachable_block_bounds_drop_a_nonneg
#print axioms mars_sfc019_reachable_block_bounds_drop_a_le_mod
#print axioms normalizeValue_range_and_mod
#print axioms mod_inverse_unique
#print axioms mars_sfc020_generic_inverse
#print axioms mars_sfc020_generic_drop_coprime
#print axioms mars_sfc020_canonical_inverse
#print axioms mars_sfc020_canonical_inverse_witness
#print axioms mars_sfc020_canonical_inverse_drop_a_pos
#print axioms mars_sfc020_canonical_inverse_drop_a_lt_m
#print axioms mars_sfc020_canonical_inverse_drop_converged
#print axioms sfc020_omitted_sign_correction_fails_on_neg_f
#print axioms blockStep30_zero_g_d_stable
#print axioms runBlocks_zero_input
#print axioms mars_sfc032_zero_convention
#print axioms mars_sfc032_zero_convention_witness
#print axioms safeGcd600_zero_all_four
#print axioms mars_sfc032_zero_convention_drop_zero
#print axioms sfc032_mutant_return_one_rejected
#print axioms sfc018_witness_secp256k1P
#print axioms sfc018_witness_secp256k1N
#print axioms sfc018_witness_p256P
#print axioms sfc018_witness_p256N
#print axioms sfc018_drop_bounded_input_pow700
#print axioms sfc018_zero_block_fails_on_one
#print axioms sfc018_shorter_schedule_19blocks_fails

end SafeGcd30Proofs
