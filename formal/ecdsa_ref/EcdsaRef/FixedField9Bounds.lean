import FixedField9
import silverfire_field_bv_proofs
import Std
import Mathlib.Tactic.Ring

/-! Representation bounds for the experimental native Fe9 field. -/

namespace EcdsaRef.FixedField9Bounds

open FixedField9

def limbsNat (a : Elem) : Nat × Nat × Nat × Nat × Nat × Nat × Nat × Nat × Nat :=
  (a.l0.toNat, a.l1.toNat, a.l2.toNat, a.l3.toNat, a.l4.toNat,
    a.l5.toNat, a.l6.toNat, a.l7.toNat, a.l8.toNat)

theorem modulus_eq_model : modulus = SilverfireFieldBV.p_k1 := by decide

/-- The two Solinas identities used by the secp256k1 reducer. -/
theorem radix256_modulus : (2 : Nat) ^ 256 % modulus = 2 ^ 32 + 977 := by decide

theorem radix261_modulus : (2 : Nat) ^ (29 * 9) % modulus =
    31264 + 256 * 2 ^ 29 := by decide

theorem foldRadix256 (lo hi : Nat) :
    (lo + 2 ^ 256 * hi) % modulus =
      (lo + (2 ^ 32 + 977) * hi) % modulus := by
  have hradix : (2 : Nat) ^ 256 = modulus + (2 ^ 32 + 977) := by decide
  rw [hradix]
  have hring : lo + (modulus + (2 ^ 32 + 977)) * hi =
      (lo + (2 ^ 32 + 977) * hi) + modulus * hi := by ring
  rw [hring, Nat.add_mul_mod_self_left]

theorem foldRadix261 (lo hi : Nat) :
    (lo + 2 ^ (29 * 9) * hi) % modulus =
      (lo + (31264 + 256 * 2 ^ 29) * hi) % modulus := by
  have hradix : (2 : Nat) ^ (29 * 9) =
      32 * modulus + (31264 + 256 * 2 ^ 29) := by decide
  rw [hradix]
  have hring : lo + (32 * modulus + (31264 + 256 * 2 ^ 29)) * hi =
      (lo + (31264 + 256 * 2 ^ 29) * hi) + modulus * (32 * hi) := by ring
  rw [hring, Nat.add_mul_mod_self_left]

/-- The final conditional subtraction is determined by the carry above bit 256. -/
theorem canonDecisionSound (input candidate ge : Nat)
    (hinput : input < 2 * modulus)
    (hcandidate : candidate < 2 ^ 256)
    (hvalue : candidate + ge * 2 ^ 256 = input + (2 ^ 32 + 977)) :
    (if ge ≠ 0 then candidate else input) = input % modulus ∧
      (if ge ≠ 0 then candidate else input) < modulus := by
  have hp : modulus + (2 ^ 32 + 977) = 2 ^ 256 := by decide
  have hp_pos : 0 < modulus := by decide
  by_cases hge : ge = 0
  · subst ge
    have hlt : input < modulus := by omega
    simp [hlt, Nat.mod_eq_of_lt hlt]
  · have hge1 : ge = 1 := by
      have hlt : ge * 2 ^ 256 < 2 * 2 ^ 256 := by omega
      have hge2 : ge < 2 := Nat.lt_of_mul_lt_mul_right hlt
      omega
    subst ge
    have hcandidateEq : candidate = input - modulus := by omega
    have hlt : candidate < modulus := by omega
    have hgeInput : modulus ≤ input := by omega
    have hmod : input % modulus = input - modulus := by
      have hsplit : input = (input - modulus) + 1 * modulus := by omega
      conv => lhs; rw [hsplit]
      rw [Nat.add_mul_mod_self_right, Nat.mod_eq_of_lt (by omega)]
    simp only [show (1 : Nat) ≠ 0 by decide, ite_true, hmod]
    exact ⟨hcandidateEq, hlt⟩

theorem toNat_eq_model (a : Elem) :
    FixedField9.toNat a = SilverfireFieldBV.fe9TupleVal (limbsNat a) := by
  simp [FixedField9.toNat, SilverfireFieldBV.fe9TupleVal,
    SilverfireFieldBV.B29, limbsNat]

def LimbBounds (a : Elem) : Prop :=
  a.l0.toNat < 2 ^ 29 ∧ a.l1.toNat < 2 ^ 29 ∧
  a.l2.toNat < 2 ^ 29 ∧ a.l3.toNat < 2 ^ 29 ∧
  a.l4.toNat < 2 ^ 29 ∧ a.l5.toNat < 2 ^ 29 ∧
  a.l6.toNat < 2 ^ 29 ∧ a.l7.toNat < 2 ^ 29 ∧
  a.l8.toNat < 2 ^ 24

theorem limbBounds_iff_model (a : Elem) :
    LimbBounds a ↔ SilverfireFieldBV.fe9CanonLimbs (limbsNat a) := by
  simp [LimbBounds, SilverfireFieldBV.fe9CanonLimbs,
    SilverfireFieldBV.B29, SilverfireFieldBV.B24, limbsNat]

theorem mask29_toNat (x : UInt64) :
    (x &&& mask29).toNat = x.toNat % 2 ^ 29 := by
  simp only [mask29, UInt64.toNat_and]
  change x.toNat &&& 2 ^ 29 - 1 = x.toNat % 2 ^ 29
  exact Nat.and_two_pow_sub_one_eq_mod x.toNat 29

theorem mask24_toNat (x : UInt64) :
    (x &&& mask24).toNat = x.toNat % 2 ^ 24 := by
  simp only [mask24, UInt64.toNat_and]
  change x.toNat &&& 2 ^ 24 - 1 = x.toNat % 2 ^ 24
  exact Nat.and_two_pow_sub_one_eq_mod x.toNat 24

theorem shift29_toNat (x : UInt64) :
    (x >>> (29 : UInt64)).toNat = x.toNat / 2 ^ 29 := by
  simp [UInt64.toNat_shiftRight, Nat.shiftRight_eq_div_pow]

theorem shift24_toNat (x : UInt64) :
    (x >>> (24 : UInt64)).toNat = x.toNat / 2 ^ 24 := by
  simp [UInt64.toNat_shiftRight, Nat.shiftRight_eq_div_pow]

theorem shiftLeftExact (x : UInt64) (n : Nat)
    (hn : n < 64) (hbound : x.toNat * 2 ^ n < 2 ^ 64) :
    (x <<< UInt64.ofNat n).toNat = x.toNat * 2 ^ n := by
  simp only [UInt64.toNat_shiftLeft, Nat.shiftLeft_eq]
  have hcast : (UInt64.ofNat n).toNat = n := by
    rw [UInt64.toNat_ofNat']
    exact Nat.mod_eq_of_lt (by omega)
  rw [hcast]
  rw [Nat.mod_eq_of_lt hn, Nat.mod_eq_of_lt hbound]

theorem carry29_exact (x : UInt64) :
    (x &&& mask29).toNat + 2 ^ 29 * (x >>> (29 : UInt64)).toNat = x.toNat := by
  rw [mask29_toNat, shift29_toNat]
  omega

theorem carry24_exact (x : UInt64) :
    (x &&& mask24).toNat + 2 ^ 24 * (x >>> (24 : UInt64)).toNat = x.toNat := by
  rw [mask24_toNat, shift24_toNat]
  omega

/-- A machine-word 29-bit carry is the carry used by the existing Nat model. -/
theorem carry29_eq_model (x : UInt64) :
    SilverfireFieldBV.carry29 x.toNat =
      ((x &&& mask29).toNat, (x >>> (29 : UInt64)).toNat) := by
  rw [mask29_toNat, shift29_toNat]
  rfl

/-- The same bridge for the 24-bit top limb. -/
theorem carry24_eq_model (x : UInt64) :
    SilverfireFieldBV.carry24 x.toNat =
      ((x &&& mask24).toNat, (x >>> (24 : UInt64)).toNat) := by
  rw [mask24_toNat, shift24_toNat]
  rfl

/-- Addition of two words agrees with Nat addition when the sum fits. -/
theorem wordAddExact (x y : UInt64)
    (h : x.toNat + y.toNat < 2 ^ 64) :
    (x + y).toNat = x.toNat + y.toNat := by
  rw [UInt64.toNat_add]
  exact Nat.mod_eq_of_lt h

/-- One carry-propagation step agrees with the Nat model, provided no word wraps. -/
theorem carry29_add_eq_model (x y : UInt64)
    (h : x.toNat + y.toNat < 2 ^ 64) :
    SilverfireFieldBV.carry29 (x.toNat + y.toNat) =
      (((x + y) &&& mask29).toNat, ((x + y) >>> (29 : UInt64)).toNat) := by
  rw [← wordAddExact x y h]
  exact carry29_eq_model (x + y)

/-- Every first-stage column plus its incoming carry fits in a word. -/
theorem firstStageAddFits (column carry : UInt64)
    (hc : column.toNat < 2 ^ 62) (hcarry : carry.toNat < 2 ^ 34) :
    column.toNat + carry.toNat < 2 ^ 64 := by
  have hcap : (2 : Nat) ^ 62 + 2 ^ 34 < 2 ^ 64 := by decide
  omega

/-- A first-stage carry remains small enough for the next column. -/
theorem firstStageCarryBound (column carry : UInt64)
    (hc : column.toNat < 2 ^ 62) (hcarry : carry.toNat < 2 ^ 34) :
    ((column + carry) >>> (29 : UInt64)).toNat < 2 ^ 34 := by
  rw [shift29_toNat, wordAddExact column carry (firstStageAddFits column carry hc hcarry)]
  have hcap : (2 : Nat) ^ 62 + 2 ^ 34 < 2 ^ 63 := by decide
  have hsum : column.toNat + carry.toNat < 2 ^ 63 := by omega
  norm_num at hsum ⊢
  omega

/-- After the large first two fold columns, small columns leave at most one carry bit. -/
theorem smallColumnCarryBound (column carry : UInt64)
    (hc : column.toNat < 2 ^ 29 + 2 ^ 23)
    (hcarry : carry.toNat < 2 ^ 26) :
    ((column + carry) >>> (29 : UInt64)).toNat < 2 := by
  have hsum : column.toNat + carry.toNat < 2 ^ 64 := by
    have hcap : (2 : Nat) ^ 29 + 2 ^ 23 + 2 ^ 26 < 2 ^ 64 := by decide
    omega
  rw [shift29_toNat, wordAddExact column carry hsum]
  norm_num at hc hcarry ⊢
  omega

/-- A proof-only description of the first 29-bit carry chain. -/
def carryChain : List UInt64 → UInt64 → List UInt64 × UInt64
  | [], carry => ([], carry)
  | d :: ds, carry =>
    let x := d + carry
    let (rest, finalCarry) := carryChain ds (x >>> (29 : UInt64))
    ((x &&& mask29) :: rest, finalCarry)

theorem carryChain_append_carry (xs ys : List UInt64) (incoming : UInt64) :
    (carryChain (xs ++ ys) incoming).2 =
      (carryChain ys (carryChain xs incoming).2).2 := by
  induction xs generalizing incoming with
  | nil => rfl
  | cons x xs ih =>
    simp only [List.cons_append, carryChain]
    exact ih ((x + incoming) >>> (29 : UInt64))

theorem carryChain_two_carry (d0 d1 incoming : UInt64) :
    (carryChain [d0, d1] incoming).2 =
      (d1 + ((d0 + incoming) >>> (29 : UInt64))) >>> (29 : UInt64) := by
  simp [carryChain]

theorem carryChainSmallTail (d : UInt64) (ds : List UInt64) (incoming : UInt64)
    (hds : ∀ x ∈ d :: ds, x.toNat < 2 ^ 29 + 2 ^ 23)
    (hinc : incoming.toNat < 2 ^ 26) :
    (carryChain (d :: ds) incoming).2.toNat < 2 := by
  induction ds generalizing d incoming with
  | nil =>
    simpa [carryChain] using
      smallColumnCarryBound d incoming (hds d (by simp)) hinc
  | cons e es ih =>
    have hd := hds d (by simp)
    have htail : ∀ x ∈ e :: es, x.toNat < 2 ^ 29 + 2 ^ 23 := by
      intro x hx
      exact hds x (by simp [hx])
    have hnext := smallColumnCarryBound d incoming hd hinc
    change (carryChain (e :: es) ((d + incoming) >>> (29 : UInt64))).2.toNat < 2
    exact ih e ((d + incoming) >>> (29 : UInt64)) htail (by omega)

def weightedWords : List UInt64 → Nat
  | [] => 0
  | d :: ds => d.toNat + 2 ^ 29 * weightedWords ds

theorem weightedWords_lt_radix_pow (ds : List UInt64)
    (hds : ∀ d ∈ ds, d.toNat < 2 ^ 29) :
    weightedWords ds < 2 ^ (29 * ds.length) := by
  induction ds with
  | nil => simp [weightedWords]
  | cons d ds ih =>
    have hd := hds d (by simp)
    have htail : ∀ x ∈ ds, x.toNat < 2 ^ 29 := by
      intro x hx
      exact hds x (by simp [hx])
    have ht := ih htail
    simp only [weightedWords, List.length_cons]
    have hpow : 2 ^ (29 * (ds.length + 1)) =
        2 ^ 29 * 2 ^ (29 * ds.length) := by
      rw [mul_add, pow_add]
      ring
    rw [hpow]
    omega

theorem weightedWords_append (xs ys : List UInt64) :
    weightedWords (xs ++ ys) =
      weightedWords xs + 2 ^ (29 * xs.length) * weightedWords ys := by
  induction xs with
  | nil => simp [weightedWords]
  | cons x xs ih =>
    simp only [List.cons_append, weightedWords, List.length_cons]
    rw [ih]
    have hpow : 2 ^ (29 * (xs.length + 1)) =
        2 ^ 29 * 2 ^ (29 * xs.length) := by
      rw [mul_add, pow_add]
      ring
    rw [hpow]
    ring

theorem weightedWords17_eq_d17Val
    (d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16 : UInt64) :
    weightedWords [d0, d1, d2, d3, d4, d5, d6, d7, d8,
      d9, d10, d11, d12, d13, d14, d15, d16] =
      SilverfireFieldBV.d17Val d0.toNat d1.toNat d2.toNat d3.toNat
        d4.toNat d5.toNat d6.toNat d7.toNat d8.toNat d9.toNat
        d10.toNat d11.toNat d12.toNat d13.toNat d14.toNat
        d15.toNat d16.toNat := by
  simp only [weightedWords, SilverfireFieldBV.d17Val, SilverfireFieldBV.B29]
  ring

theorem carryChain_length (ds : List UInt64) (carry : UInt64) :
    (carryChain ds carry).1.length = ds.length := by
  induction ds generalizing carry with
  | nil => rfl
  | cons d ds ih =>
    simp only [carryChain, List.length_cons]
    simp [ih]

/-- Carry propagation preserves the represented value of a word list. -/
theorem carryChain_value (ds : List UInt64) (carry : UInt64)
    (hds : ∀ d ∈ ds, d.toNat < 2 ^ 62)
    (hcarry : carry.toNat < 2 ^ 34) :
    weightedWords (carryChain ds carry).1 +
      2 ^ (29 * ds.length) * (carryChain ds carry).2.toNat =
      weightedWords ds + carry.toNat := by
  induction ds generalizing carry with
  | nil => simp [carryChain, weightedWords]
  | cons d ds ih =>
    have hd : d.toNat < 2 ^ 62 := hds d (by simp)
    have hds' : ∀ x ∈ ds, x.toNat < 2 ^ 62 := by
      intro x hx
      exact hds x (by simp [hx])
    let x := d + carry
    have hadd : x.toNat = d.toNat + carry.toNat :=
      wordAddExact d carry (firstStageAddFits d carry hd hcarry)
    have hc' : (x >>> (29 : UInt64)).toNat < 2 ^ 34 :=
      firstStageCarryBound d carry hd hcarry
    have hsplit := carry29_exact x
    have hrec := ih (x >>> (29 : UInt64)) hds' hc'
    rcases hchain : carryChain ds (x >>> (29 : UInt64)) with ⟨rest, finalCarry⟩
    have htail : weightedWords rest +
        2 ^ (29 * ds.length) * finalCarry.toNat =
        weightedWords ds + (x >>> (29 : UInt64)).toNat := by
      simpa [hchain] using hrec
    simp only [carryChain, List.length_cons, weightedWords]
    rw [hchain]
    have hpow : 2 ^ (29 * (ds.length + 1)) =
        2 ^ 29 * 2 ^ (29 * ds.length) := by
      rw [mul_add, pow_add]
      ring
    rw [hpow]
    calc
      (x &&& mask29).toNat + 2 ^ 29 * weightedWords rest +
          2 ^ 29 * 2 ^ (29 * ds.length) * finalCarry.toNat =
          (x &&& mask29).toNat +
            2 ^ 29 * (weightedWords rest +
              2 ^ (29 * ds.length) * finalCarry.toNat) := by ring
      _ = (x &&& mask29).toNat +
            2 ^ 29 * (weightedWords ds + (x >>> (29 : UInt64)).toNat) := by
              rw [htail]
      _ = d.toNat + 2 ^ 29 * weightedWords ds + carry.toNat := by omega

theorem carryChain_final_bound (ds : List UInt64) (carry : UInt64)
    (hds : ∀ d ∈ ds, d.toNat < 2 ^ 62)
    (hcarry : carry.toNat < 2 ^ 34) :
    (carryChain ds carry).2.toNat < 2 ^ 34 := by
  induction ds generalizing carry with
  | nil => simpa [carryChain] using hcarry
  | cons d ds ih =>
    have hd : d.toNat < 2 ^ 62 := hds d (by simp)
    have hds' : ∀ x ∈ ds, x.toNat < 2 ^ 62 := by
      intro x hx
      exact hds x (by simp [hx])
    simpa only [carryChain] using
      ih ((d + carry) >>> (29 : UInt64)) hds'
        (firstStageCarryBound d carry hd hcarry)

theorem carryChain_limb_bounds (ds : List UInt64) (carry : UInt64) :
    ∀ d ∈ (carryChain ds carry).1, d.toNat < 2 ^ 29 := by
  induction ds generalizing carry with
  | nil => simp [carryChain]
  | cons d ds ih =>
    simp only [carryChain]
    intro x hx
    rcases List.mem_cons.mp hx with h | h
    · subst x
      rw [mask29_toNat]
      exact Nat.mod_lt _ (by decide)
    · exact ih _ x h

/-- The low nine columns in the optimized reducer preserve their weighted value. -/
theorem firstStageLowExact
    (d0 d1 d2 d3 d4 d5 d6 d7 d8 : UInt64)
    (h0 : d0.toNat < 2 ^ 62) (h1 : d1.toNat < 2 ^ 62)
    (h2 : d2.toNat < 2 ^ 62) (h3 : d3.toNat < 2 ^ 62)
    (h4 : d4.toNat < 2 ^ 62) (h5 : d5.toNat < 2 ^ 62)
    (h6 : d6.toNat < 2 ^ 62) (h7 : d7.toNat < 2 ^ 62)
    (h8 : d8.toNat < 2 ^ 62) :
    let s0 := d0 &&& mask29
    let x1 := d1 + (d0 >>> (29 : UInt64))
    let s1 := x1 &&& mask29
    let x2 := d2 + (x1 >>> (29 : UInt64))
    let s2 := x2 &&& mask29
    let x3 := d3 + (x2 >>> (29 : UInt64))
    let s3 := x3 &&& mask29
    let x4 := d4 + (x3 >>> (29 : UInt64))
    let s4 := x4 &&& mask29
    let x5 := d5 + (x4 >>> (29 : UInt64))
    let s5 := x5 &&& mask29
    let x6 := d6 + (x5 >>> (29 : UInt64))
    let s6 := x6 &&& mask29
    let x7 := d7 + (x6 >>> (29 : UInt64))
    let s7 := x7 &&& mask29
    let x8 := d8 + (x7 >>> (29 : UInt64))
    let s8 := x8 &&& mask29
    let cMid := x8 >>> (29 : UInt64)
    weightedWords [s0, s1, s2, s3, s4, s5, s6, s7, s8] +
      2 ^ (29 * 9) * cMid.toNat =
      weightedWords [d0, d1, d2, d3, d4, d5, d6, d7, d8] := by
  have hds : ∀ d ∈ [d0, d1, d2, d3, d4, d5, d6, d7, d8],
      d.toNat < 2 ^ 62 := by
    intro d hd
    simp at hd
    rcases hd with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl
    all_goals assumption
  simpa [carryChain] using
    carryChain_value [d0, d1, d2, d3, d4, d5, d6, d7, d8] 0 hds (by decide)

/-- Adding the low chain's carry to the first normalized high limb preserves value. -/
theorem highChainPlusMidExact (d : UInt64) (ds : List UInt64) (mid : UInt64)
    (hds : ∀ x ∈ d :: ds, x.toNat < 2 ^ 62)
    (hmid : mid.toNat < 2 ^ 34) :
    weightedWords (((d &&& mask29) + mid) ::
      (carryChain ds (d >>> (29 : UInt64))).1) +
        2 ^ (29 * (ds.length + 1)) *
          (carryChain ds (d >>> (29 : UInt64))).2.toNat =
      weightedWords (d :: ds) + mid.toNat := by
  have hvalue := carryChain_value (d :: ds) 0 hds (by decide)
  have hfirst : (d &&& mask29).toNat + mid.toNat < 2 ^ 64 := by
    rw [mask29_toNat]
    have hsmall : d.toNat % 2 ^ 29 < 2 ^ 29 := Nat.mod_lt _ (by decide)
    have hcap : (2 : Nat) ^ 29 + 2 ^ 34 < 2 ^ 64 := by decide
    omega
  have hadd := wordAddExact (d &&& mask29) mid hfirst
  simp only [carryChain, UInt64.add_zero, weightedWords, List.length_cons,
    UInt64.toNat_zero, Nat.add_zero] at hvalue ⊢
  rw [hadd]
  omega

/-- The two carry chains preserve all 17 columns when joined at the middle. -/
theorem firstStageCombined (low : List UInt64) (d : UInt64) (high : List UInt64)
    (hlen : low.length = 9)
    (hlow : ∀ x ∈ low, x.toNat < 2 ^ 62)
    (hhigh : ∀ x ∈ d :: high, x.toNat < 2 ^ 62) :
    weightedWords (carryChain low 0).1 +
      2 ^ (29 * 9) *
        (weightedWords (((d &&& mask29) + (carryChain low 0).2) ::
          (carryChain high (d >>> (29 : UInt64))).1) +
          2 ^ (29 * (high.length + 1)) *
            (carryChain high (d >>> (29 : UInt64))).2.toNat) =
      weightedWords (low ++ d :: high) := by
  have hmid := carryChain_final_bound low 0 hlow (by decide)
  have hlo := carryChain_value low 0 hlow (by decide)
  have hhi := highChainPlusMidExact d high (carryChain low 0).2 hhigh hmid
  rw [weightedWords_append, hlen]
  rw [hlen] at hlo
  rw [hhi]
  simp only [UInt64.toNat_zero, Nat.add_zero] at hlo
  omega

theorem firstStageFoldMod (low : List UInt64) (d : UInt64) (high : List UInt64)
    (hlen : low.length = 9)
    (hlow : ∀ x ∈ low, x.toNat < 2 ^ 62)
    (hhigh : ∀ x ∈ d :: high, x.toNat < 2 ^ 62) :
    (weightedWords (carryChain low 0).1 +
      (31264 + 256 * 2 ^ 29) *
        (weightedWords (((d &&& mask29) + (carryChain low 0).2) ::
          (carryChain high (d >>> (29 : UInt64))).1) +
          2 ^ (29 * (high.length + 1)) *
            (carryChain high (d >>> (29 : UInt64))).2.toNat)) % modulus =
      weightedWords (low ++ d :: high) % modulus := by
  have h := firstStageCombined low d high hlen hlow hhigh
  let loVal := weightedWords (carryChain low 0).1
  let hiVal := weightedWords (((d &&& mask29) + (carryChain low 0).2) ::
      (carryChain high (d >>> (29 : UInt64))).1) +
        2 ^ (29 * (high.length + 1)) *
          (carryChain high (d >>> (29 : UInt64))).2.toNat
  change loVal + 2 ^ (29 * 9) * hiVal = weightedWords (low ++ d :: high) at h
  change (loVal + (31264 + 256 * 2 ^ 29) * hiVal) % modulus =
    weightedWords (low ++ d :: high) % modulus
  exact (foldRadix261 loVal hiVal).symm.trans (congrArg (· % modulus) h)

/-- One Solinas fold term fits in a machine word under the reducer's bounds. -/
theorem stage2TermFits (s h prev : UInt64)
    (hs : s.toNat < 2 ^ 29)
    (hh : h.toNat < 2 ^ 35)
    (hp : prev.toNat < 2 ^ 35) :
    s.toNat + h.toNat * 31264 + prev.toNat * 256 < 2 ^ 64 := by
  have hcap : (2 : Nat) ^ 29 + 2 ^ 35 * 31264 + 2 ^ 35 * 256 < 2 ^ 64 := by
    decide
  omega

theorem stage2TermExact (s h prev : UInt64)
    (hs : s.toNat < 2 ^ 29)
    (hh : h.toNat < 2 ^ 35)
    (hp : prev.toNat < 2 ^ 35) :
    (s + h * (31264 : UInt64) + (prev <<< (8 : UInt64))).toNat =
      s.toNat + h.toNat * 31264 + prev.toNat * 256 := by
  have hmulBound : h.toNat * 31264 < 2 ^ 64 := by
    have hcap : (2 : Nat) ^ 35 * 31264 < 2 ^ 64 := by decide
    exact lt_trans (Nat.mul_lt_mul_of_pos_right hh (by decide)) hcap
  have hmul : (h * (31264 : UInt64)).toNat = h.toNat * 31264 := by
    rw [UInt64.toNat_mul]
    exact Nat.mod_eq_of_lt hmulBound
  have hshiftBound : prev.toNat * 2 ^ 8 < 2 ^ 64 := by
    have hcap : (2 : Nat) ^ 35 * 2 ^ 8 < 2 ^ 64 := by decide
    exact lt_trans (Nat.mul_lt_mul_of_pos_right hp (by decide)) hcap
  have hshift : (prev <<< (8 : UInt64)).toNat = prev.toNat * 256 := by
    simpa using shiftLeftExact prev 8 (by decide) hshiftBound
  have hadd1Bound : s.toNat + (h * (31264 : UInt64)).toNat < 2 ^ 64 := by
    rw [hmul]
    have hfit := stage2TermFits s h prev hs hh hp
    omega
  have hadd1 := wordAddExact s (h * (31264 : UInt64)) hadd1Bound
  have hadd2Bound : (s + h * (31264 : UInt64)).toNat +
      (prev <<< (8 : UInt64)).toNat < 2 ^ 64 := by
    rw [hadd1, hmul, hshift]
    exact stage2TermFits s h prev hs hh hp
  rw [wordAddExact _ _ hadd2Bound, hadd1, hmul, hshift]

theorem stage2TermBound (s h prev : UInt64)
    (hs : s.toNat < 2 ^ 29)
    (hh : h.toNat < 2 ^ 35)
    (hp : prev.toNat < 2 ^ 35) :
    (s + h * (31264 : UInt64) + (prev <<< (8 : UInt64))).toNat < 2 ^ 52 := by
  rw [stage2TermExact s h prev hs hh hp]
  have hcap : (2 : Nat) ^ 29 + 2 ^ 35 * 31264 + 2 ^ 35 * 256 < 2 ^ 52 := by
    decide
  omega

/-- Proof-level shape of the reducer's parallel Solinas fold. -/
def stage2Chain : List (UInt64 × UInt64) → UInt64 → List UInt64 × UInt64
  | [], prev => ([], prev)
  | (s, h) :: ps, prev =>
    let term := s + h * (31264 : UInt64) + (prev <<< (8 : UInt64))
    let (terms, last) := stage2Chain ps h
    (term :: terms, last)

theorem stage2Chain_length (ps : List (UInt64 × UInt64)) (prev : UInt64) :
    (stage2Chain ps prev).1.length = ps.length := by
  induction ps generalizing prev with
  | nil => rfl
  | cons p ps ih =>
    rcases p with ⟨s, h⟩
    simp only [stage2Chain, List.length_cons]
    simp [ih]

theorem stage2Chain_final_bound (ps : List (UInt64 × UInt64))
    (prev : UInt64)
    (hps : ∀ p ∈ ps, p.2.toNat < 2 ^ 35)
    (hprev : prev.toNat < 2 ^ 35) :
    (stage2Chain ps prev).2.toNat < 2 ^ 35 := by
  induction ps generalizing prev with
  | nil => simpa [stage2Chain] using hprev
  | cons p ps ih =>
    have hp := hps p (by simp)
    have htail : ∀ q ∈ ps, q.2.toNat < 2 ^ 35 := by
      intro q hq
      exact hps q (by simp [hq])
    simpa only [stage2Chain] using ih p.2 htail hp

def weightedPairFirst : List (UInt64 × UInt64) → Nat
  | [] => 0
  | (s, _) :: ps => s.toNat + 2 ^ 29 * weightedPairFirst ps

def weightedPairSecond : List (UInt64 × UInt64) → Nat
  | [] => 0
  | (_, h) :: ps => h.toNat + 2 ^ 29 * weightedPairSecond ps

theorem weightedPairFirst_zip (xs ys : List UInt64)
    (hlen : xs.length = ys.length) :
    weightedPairFirst (List.zip xs ys) = weightedWords xs := by
  induction xs generalizing ys with
  | nil =>
    cases ys with
    | nil => rfl
    | cons y ys => simp at hlen
  | cons x xs ih =>
    cases ys with
    | nil => simp at hlen
    | cons y ys =>
      have hlen' : xs.length = ys.length := by simpa using hlen
      simp [weightedPairFirst, weightedWords, ih ys hlen']

theorem weightedPairSecond_zip (xs ys : List UInt64)
    (hlen : xs.length = ys.length) :
    weightedPairSecond (List.zip xs ys) = weightedWords ys := by
  induction xs generalizing ys with
  | nil =>
    cases ys with
    | nil => rfl
    | cons y ys => simp at hlen
  | cons x xs ih =>
    cases ys with
    | nil => simp at hlen
    | cons y ys =>
      have hlen' : xs.length = ys.length := by simpa using hlen
      simp [weightedPairSecond, weightedWords, ih ys hlen']

/-- Zip the two normalized carry chains into the exact input consumed by the
parallel Solinas fold. -/
theorem firstStagePairsMod (low : List UInt64) (d : UInt64)
    (high : List UInt64)
    (hlenLow : low.length = 9) (hlenHigh : high.length = 7)
    (hlow : ∀ x ∈ low, x.toNat < 2 ^ 62)
    (hhigh : ∀ x ∈ d :: high, x.toNat < 2 ^ 62) :
    let lo := carryChain low 0
    let hi := carryChain high (d >>> (29 : UInt64))
    let hs := (((d &&& mask29) + lo.2) :: hi.1) ++ [hi.2]
    let ps := List.zip lo.1 hs
    (weightedPairFirst ps +
      (31264 + 256 * 2 ^ 29) * weightedPairSecond ps) % modulus =
      weightedWords (low ++ d :: high) % modulus := by
  let lo := carryChain low 0
  let hi := carryChain high (d >>> (29 : UInt64))
  let hs := (((d &&& mask29) + lo.2) :: hi.1) ++ [hi.2]
  let ps := List.zip lo.1 hs
  have hloLen : lo.1.length = 9 := by
    simpa [lo] using (carryChain_length low 0).trans hlenLow
  have hhiLen : hi.1.length = 7 := by
    simpa [hi] using (carryChain_length high (d >>> (29 : UInt64))).trans hlenHigh
  have hhsLen : hs.length = 9 := by simp [hs, hhiLen]
  have hfirst := weightedPairFirst_zip lo.1 hs (by omega)
  have hsecond := weightedPairSecond_zip lo.1 hs (by omega)
  have hhighValue : weightedWords hs =
      weightedWords (((d &&& mask29) + lo.2) :: hi.1) +
        2 ^ (29 * (high.length + 1)) * hi.2.toNat := by
    have hlist : hs = (((d &&& mask29) + lo.2) :: hi.1) ++ [hi.2] := by
      simp [hs]
    rw [hlist]
    rw [weightedWords_append]
    simp only [weightedWords, List.length_cons, List.length_nil,
      Nat.mul_zero, pow_zero, Nat.mul_one, Nat.add_zero]
    rw [hhiLen, hlenHigh]
  have hfold := firstStageFoldMod low d high hlenLow hlow hhigh
  change (weightedWords lo.1 +
    (31264 + 256 * 2 ^ 29) *
      (weightedWords (((d &&& mask29) + lo.2) :: hi.1) +
        2 ^ (29 * (high.length + 1)) * hi.2.toNat)) % modulus =
      weightedWords (low ++ d :: high) % modulus at hfold
  change (weightedPairFirst ps +
    (31264 + 256 * 2 ^ 29) * weightedPairSecond ps) % modulus =
      weightedWords (low ++ d :: high) % modulus
  rw [hfirst, hsecond, hhighValue]
  exact hfold

theorem zipWordBounds (xs ys : List UInt64)
    (hx : ∀ x ∈ xs, x.toNat < 2 ^ 29)
    (hy : ∀ y ∈ ys, y.toNat < 2 ^ 35) :
    ∀ pair ∈ List.zip xs ys,
      pair.1.toNat < 2 ^ 29 ∧ pair.2.toNat < 2 ^ 35 := by
  induction xs generalizing ys with
  | nil => simp
  | cons x xs ih =>
    cases ys with
    | nil => simp
    | cons y ys =>
      have hx' : ∀ a ∈ xs, a.toNat < 2 ^ 29 := by
        intro a ha
        exact hx a (by simp [ha])
      have hy' : ∀ b ∈ ys, b.toNat < 2 ^ 35 := by
        intro b hb
        exact hy b (by simp [hb])
      simp only [List.zip_cons_cons]
      intro pair hp
      rcases List.mem_cons.mp hp with heq | htail
      · subst pair
        exact ⟨hx x (by simp), hy y (by simp)⟩
      · exact ih ys hx' hy' pair htail

theorem firstStagePairsBound (low : List UInt64) (d : UInt64)
    (high : List UInt64)
    (hlow : ∀ x ∈ low, x.toNat < 2 ^ 62)
    (hhigh : ∀ x ∈ d :: high, x.toNat < 2 ^ 62) :
    let lo := carryChain low 0
    let hi := carryChain high (d >>> (29 : UInt64))
    let hs := (((d &&& mask29) + lo.2) :: hi.1) ++ [hi.2]
    ∀ pair ∈ List.zip lo.1 hs,
      pair.1.toNat < 2 ^ 29 ∧ pair.2.toNat < 2 ^ 35 := by
  let lo := carryChain low 0
  let hi := carryChain high (d >>> (29 : UInt64))
  let hs := (((d &&& mask29) + lo.2) :: hi.1) ++ [hi.2]
  have hmid := carryChain_final_bound low 0 hlow (by decide)
  change lo.2.toNat < 2 ^ 34 at hmid
  have hd := hhigh d (by simp)
  have hshift : (d >>> (29 : UInt64)).toNat < 2 ^ 34 := by
    rw [shift29_toNat]
    norm_num at hd ⊢
    omega
  have htail : ∀ x ∈ high, x.toNat < 2 ^ 62 := by
    intro x hx
    exact hhigh x (by simp [hx])
  have hhi := carryChain_final_bound high (d >>> (29 : UInt64)) htail hshift
  change hi.2.toNat < 2 ^ 34 at hhi
  have hmask : (d &&& mask29).toNat < 2 ^ 29 := by
    rw [mask29_toNat]
    exact Nat.mod_lt _ (by decide)
  have hsum : (d &&& mask29).toNat + lo.2.toNat < 2 ^ 64 := by
    have hcap : (2 : Nat) ^ 29 + 2 ^ 34 < 2 ^ 64 := by decide
    omega
  have hhead : ((d &&& mask29) + lo.2).toNat < 2 ^ 35 := by
    rw [wordAddExact _ _ hsum]
    have hcap : (2 : Nat) ^ 29 + 2 ^ 34 < 2 ^ 35 := by decide
    omega
  have hhibits := carryChain_limb_bounds high (d >>> (29 : UInt64))
  have hhs : ∀ y ∈ hs, y.toNat < 2 ^ 35 := by
    intro y hy
    change y ∈ (((d &&& mask29) + lo.2) :: hi.1) ++ [hi.2] at hy
    rcases List.mem_append.mp hy with hfront | hlast
    · rcases List.mem_cons.mp hfront with heq | hrest
      · subst y
        exact hhead
      · exact lt_trans (hhibits y hrest) (by decide)
    · have heq : y = hi.2 := by simpa using hlast
      subst y
      exact lt_trans hhi (by decide)
  exact zipWordBounds lo.1 hs (carryChain_limb_bounds low 0) hhs

theorem stage2Chain_bound (ps : List (UInt64 × UInt64)) (prev : UInt64)
    (hps : ∀ p ∈ ps, p.1.toNat < 2 ^ 29 ∧ p.2.toNat < 2 ^ 35)
    (hprev : prev.toNat < 2 ^ 35) :
    ∀ x ∈ (stage2Chain ps prev).1, x.toNat < 2 ^ 52 := by
  induction ps generalizing prev with
  | nil => simp [stage2Chain]
  | cons p ps ih =>
    rcases p with ⟨s, h⟩
    have hhead := hps (s, h) (by simp)
    have htail : ∀ p ∈ ps, p.1.toNat < 2 ^ 29 ∧ p.2.toNat < 2 ^ 35 := by
      intro p hp
      exact hps p (by simp [hp])
    simp only [stage2Chain]
    intro x hx
    rcases List.mem_cons.mp hx with heq | hmem
    · subst x
      exact stage2TermBound s h prev hhead.1 hhead.2 hprev
    · exact ih h htail hhead.2 x hmem

/-- The parallel fold implements multiplication by `31264 + 256 * 2^29`.
The final high limb is carried explicitly for the next reduction stage. -/
theorem stage2Chain_value (ps : List (UInt64 × UInt64)) (prev : UInt64)
    (hps : ∀ p ∈ ps, p.1.toNat < 2 ^ 29 ∧ p.2.toNat < 2 ^ 35)
    (hprev : prev.toNat < 2 ^ 35) :
    weightedWords (stage2Chain ps prev).1 +
      256 * 2 ^ (29 * ps.length) * (stage2Chain ps prev).2.toNat =
      weightedPairFirst ps +
        (31264 + 256 * 2 ^ 29) * weightedPairSecond ps +
        256 * prev.toNat := by
  induction ps generalizing prev with
  | nil => simp [stage2Chain, weightedWords, weightedPairFirst, weightedPairSecond]
  | cons p ps ih =>
    rcases p with ⟨s, h⟩
    have hhead := hps (s, h) (by simp)
    have htailBound : ∀ p ∈ ps, p.1.toNat < 2 ^ 29 ∧ p.2.toNat < 2 ^ 35 := by
      intro p hp
      exact hps p (by simp [hp])
    have hterm := stage2TermExact s h prev hhead.1 hhead.2 hprev
    have hrec := ih h htailBound hhead.2
    rcases hchain : stage2Chain ps h with ⟨terms, last⟩
    have htail : weightedWords terms +
        256 * 2 ^ (29 * ps.length) * last.toNat =
        weightedPairFirst ps +
          (31264 + 256 * 2 ^ 29) * weightedPairSecond ps +
          256 * h.toNat := by
      simpa [hchain] using hrec
    simp only [stage2Chain, weightedWords, weightedPairFirst,
      weightedPairSecond, List.length_cons] at *
    rw [hchain] at *
    have hpow : 2 ^ (29 * (ps.length + 1)) =
        2 ^ 29 * 2 ^ (29 * ps.length) := by
      rw [mul_add, pow_add]
      ring
    rw [hpow, hterm]
    calc
      (s.toNat + h.toNat * 31264 + prev.toNat * 256) +
          2 ^ 29 * weightedWords terms +
          256 * (2 ^ 29 * 2 ^ (29 * ps.length)) * last.toNat =
          s.toNat + h.toNat * 31264 + prev.toNat * 256 +
            2 ^ 29 * (weightedWords terms +
              256 * 2 ^ (29 * ps.length) * last.toNat) := by ring
      _ = s.toNat + h.toNat * 31264 + prev.toNat * 256 +
            2 ^ 29 * (weightedPairFirst ps +
              (31264 + 256 * 2 ^ 29) * weightedPairSecond ps +
              256 * h.toNat) := by rw [htail]
      _ = s.toNat + 2 ^ 29 * weightedPairFirst ps +
            (31264 + 256 * 2 ^ 29) *
              (h.toNat + 2 ^ 29 * weightedPairSecond ps) +
            256 * prev.toNat := by ring

/-- Parallel carry propagation used after the Solinas fold. The last word stays
unmasked because its top bits are folded in the next stage. -/
def parallelCarry : List UInt64 → UInt64 → List UInt64
  | [], _ => []
  | [t], incoming => [t + incoming]
  | t :: u :: ts, incoming =>
    ((t &&& mask29) + incoming) :: parallelCarry (u :: ts) (t >>> (29 : UInt64))

theorem parallelCarry_length (ts : List UInt64) (incoming : UInt64) :
    (parallelCarry ts incoming).length = ts.length := by
  cases ts with
  | nil => rfl
  | cons t ts =>
    induction ts generalizing t incoming with
    | nil => rfl
    | cons u us ih =>
      simp only [parallelCarry, List.length_cons]
      rw [ih]
      simp

theorem parallelCarry_value (t : UInt64) (ts : List UInt64) (incoming : UInt64)
    (hwords : ∀ x ∈ t :: ts, x.toNat < 2 ^ 52)
    (hinc : incoming.toNat < 2 ^ 23) :
    weightedWords (parallelCarry (t :: ts) incoming) =
      weightedWords (t :: ts) + incoming.toNat := by
  induction ts generalizing t incoming with
  | nil =>
    have ht : t.toNat < 2 ^ 52 := hwords t (by simp)
    have hcap : (2 : Nat) ^ 52 + 2 ^ 23 < 2 ^ 64 := by decide
    have hsum : t.toNat + incoming.toNat < 2 ^ 64 := by omega
    simp [parallelCarry, weightedWords, wordAddExact t incoming hsum]
  | cons u us ih =>
    have ht : t.toNat < 2 ^ 52 := hwords t (by simp)
    have htail : ∀ x ∈ u :: us, x.toNat < 2 ^ 52 := by
      intro x hx
      exact hwords x (by simp [hx])
    have hcarry : (t >>> (29 : UInt64)).toNat < 2 ^ 23 := by
      rw [shift29_toNat]
      norm_num at ht ⊢
      omega
    have hfirst : (t &&& mask29).toNat + incoming.toNat < 2 ^ 64 := by
      rw [mask29_toNat]
      have hsmall := Nat.mod_lt t.toNat (show 0 < (2 : Nat) ^ 29 by decide)
      have hcap : (2 : Nat) ^ 29 + 2 ^ 23 < 2 ^ 64 := by decide
      omega
    have hadd := wordAddExact (t &&& mask29) incoming hfirst
    have hsplit := carry29_exact t
    have hrest := ih u (t >>> (29 : UInt64)) htail hcarry
    simp only [parallelCarry, weightedWords]
    rw [hadd, hrest]
    change (t &&& mask29).toNat + incoming.toNat +
        2 ^ 29 * (weightedWords (u :: us) + (t >>> (29 : UInt64)).toNat) =
      t.toNat + 2 ^ 29 * weightedWords (u :: us) + incoming.toNat
    omega

theorem parallelCarry_bound (t : UInt64) (ts : List UInt64) (incoming : UInt64)
    (hwords : ∀ x ∈ t :: ts, x.toNat < 2 ^ 52)
    (hinc : incoming.toNat < 2 ^ 23) :
    ∀ x ∈ parallelCarry (t :: ts) incoming, x.toNat < 2 ^ 53 := by
  induction ts generalizing t incoming with
  | nil =>
    have ht : t.toNat < 2 ^ 52 := hwords t (by simp)
    have hcap : (2 : Nat) ^ 52 + 2 ^ 23 < 2 ^ 53 := by decide
    have hsum : t.toNat + incoming.toNat < 2 ^ 53 := by omega
    have hexact : (t + incoming).toNat = t.toNat + incoming.toNat :=
      wordAddExact t incoming (lt_trans hsum (by decide))
    simpa [parallelCarry, hexact] using hsum
  | cons u us ih =>
    have ht : t.toNat < 2 ^ 52 := hwords t (by simp)
    have htail : ∀ x ∈ u :: us, x.toNat < 2 ^ 52 := by
      intro x hx
      exact hwords x (by simp [hx])
    have hcarry : (t >>> (29 : UInt64)).toNat < 2 ^ 23 := by
      rw [shift29_toNat]
      norm_num at ht ⊢
      omega
    have hfirst : ((t &&& mask29) + incoming).toNat < 2 ^ 53 := by
      have hmask : (t &&& mask29).toNat < 2 ^ 29 := by
        rw [mask29_toNat]
        exact Nat.mod_lt _ (by decide)
      have hcap : (2 : Nat) ^ 29 + 2 ^ 23 < 2 ^ 53 := by decide
      have hsum : (t &&& mask29).toNat + incoming.toNat < 2 ^ 53 := by omega
      rw [wordAddExact _ _ (lt_trans hsum (by decide))]
      exact hsum
    simp only [parallelCarry]
    intro x hx
    rcases List.mem_cons.mp hx with heq | hmem
    · subst x
      exact hfirst
    · exact ih u (t >>> (29 : UInt64)) htail hcarry x hmem

theorem parallelCarryTermSmall (t prev : UInt64)
    (ht : t.toNat < 2 ^ 52) (hp : prev.toNat < 2 ^ 52) :
    ((t &&& mask29) + (prev >>> (29 : UInt64))).toNat < 2 ^ 29 + 2 ^ 23 := by
  have hmask : (t &&& mask29).toNat < 2 ^ 29 := by
    rw [mask29_toNat]
    exact Nat.mod_lt _ (by decide)
  have hshift : (prev >>> (29 : UInt64)).toNat < 2 ^ 23 := by
    rw [shift29_toNat]
    norm_num at hp ⊢
    omega
  have hcap : (2 : Nat) ^ 29 + 2 ^ 23 < 2 ^ 64 := by decide
  have hsum : (t &&& mask29).toNat + (prev >>> (29 : UInt64)).toNat < 2 ^ 64 := by
    omega
  rw [wordAddExact _ _ hsum]
  omega

theorem maskedPlusSmallBound (t incoming : UInt64)
    (hinc : incoming.toNat < 2 ^ 23) :
    ((t &&& mask29) + incoming).toNat < 2 ^ 29 + 2 ^ 23 := by
  have hmask : (t &&& mask29).toNat < 2 ^ 29 := by
    rw [mask29_toNat]
    exact Nat.mod_lt _ (by decide)
  have hsum : (t &&& mask29).toNat + incoming.toNat < 2 ^ 64 := by
    have hcap : (2 : Nat) ^ 29 + 2 ^ 23 < 2 ^ 64 := by decide
    omega
  rw [wordAddExact _ _ hsum]
  omega

theorem parallelCarry_dropLast_small (t u : UInt64) (ts : List UInt64)
    (incoming : UInt64)
    (hwords : ∀ x ∈ t :: u :: ts, x.toNat < 2 ^ 52)
    (hinc : incoming.toNat < 2 ^ 23) :
    ∀ x ∈ (parallelCarry (t :: u :: ts) incoming).dropLast,
      x.toNat < 2 ^ 29 + 2 ^ 23 := by
  induction ts generalizing t u incoming with
  | nil =>
    simpa [parallelCarry, List.dropLast] using
      maskedPlusSmallBound t incoming hinc
  | cons v vs ih =>
    have ht : t.toNat < 2 ^ 52 := hwords t (by simp)
    have htail : ∀ x ∈ u :: v :: vs, x.toNat < 2 ^ 52 := by
      intro x hx
      exact hwords x (by simp [hx])
    have hcarry : (t >>> (29 : UInt64)).toNat < 2 ^ 23 := by
      rw [shift29_toNat]
      norm_num at ht ⊢
      omega
    simp only [parallelCarry, List.dropLast_cons_cons]
    intro x hx
    rcases List.mem_cons.mp hx with heq | hmem
    · subst x
      exact maskedPlusSmallBound t incoming hinc
    · exact ih u v (t >>> (29 : UInt64)) htail hcarry x hmem

theorem stage2ParallelCombined (p : UInt64 × UInt64)
    (ps : List (UInt64 × UInt64))
    (hps : ∀ x ∈ p :: ps, x.1.toNat < 2 ^ 29 ∧ x.2.toNat < 2 ^ 35) :
    weightedWords (parallelCarry (stage2Chain (p :: ps) 0).1 0) +
      256 * 2 ^ (29 * (p :: ps).length) *
        (stage2Chain (p :: ps) 0).2.toNat =
      weightedPairFirst (p :: ps) +
        (31264 + 256 * 2 ^ 29) * weightedPairSecond (p :: ps) := by
  rcases p with ⟨s, h⟩
  let term := s + h * (31264 : UInt64) + ((0 : UInt64) <<< (8 : UInt64))
  let rest := (stage2Chain ps h).1
  have hword := stage2Chain_bound ((s, h) :: ps) 0 hps (by decide)
  have hparallel : weightedWords (parallelCarry (term :: rest) 0) =
      weightedWords (term :: rest) := by
    apply parallelCarry_value term rest 0
    · simpa [stage2Chain, term, rest] using hword
    · decide
  have hvalue := stage2Chain_value ((s, h) :: ps) 0 hps (by decide)
  change weightedWords (parallelCarry (term :: rest) 0) +
      256 * 2 ^ (29 * ((s, h) :: ps).length) *
        (stage2Chain ((s, h) :: ps) 0).2.toNat =
      weightedPairFirst ((s, h) :: ps) +
        (31264 + 256 * 2 ^ 29) * weightedPairSecond ((s, h) :: ps)
  rw [hparallel]
  simpa [stage2Chain, term, rest] using hvalue

theorem stage2FoldMod (p : UInt64 × UInt64)
    (ps : List (UInt64 × UInt64)) (target : Nat)
    (hlen : (p :: ps).length = 9)
    (hps : ∀ x ∈ p :: ps, x.1.toNat < 2 ^ 29 ∧ x.2.toNat < 2 ^ 35)
    (hfirst : (weightedPairFirst (p :: ps) +
      (31264 + 256 * 2 ^ 29) * weightedPairSecond (p :: ps)) % modulus =
      target % modulus) :
    (weightedWords (parallelCarry (stage2Chain (p :: ps) 0).1 0) +
      256 * 2 ^ (29 * 9) * (stage2Chain (p :: ps) 0).2.toNat) % modulus =
      target % modulus := by
  have h := stage2ParallelCombined p ps hps
  rw [hlen] at h
  exact (congrArg (· % modulus) h).trans hfirst

theorem firstTwoStagesMod (low : List UInt64) (d : UInt64)
    (high : List UInt64)
    (hlenLow : low.length = 9) (hlenHigh : high.length = 7)
    (hlow : ∀ x ∈ low, x.toNat < 2 ^ 62)
    (hhigh : ∀ x ∈ d :: high, x.toNat < 2 ^ 62) :
    let lo := carryChain low 0
    let hi := carryChain high (d >>> (29 : UInt64))
    let hs := (((d &&& mask29) + lo.2) :: hi.1) ++ [hi.2]
    let ps := List.zip lo.1 hs
    let stage := stage2Chain ps 0
    (weightedWords (parallelCarry stage.1 0) +
      256 * 2 ^ (29 * 9) * stage.2.toNat) % modulus =
      weightedWords (low ++ d :: high) % modulus := by
  let lo := carryChain low 0
  let hi := carryChain high (d >>> (29 : UInt64))
  let hs := (((d &&& mask29) + lo.2) :: hi.1) ++ [hi.2]
  let ps := List.zip lo.1 hs
  let stage := stage2Chain ps 0
  have hloLen : lo.1.length = 9 := by
    simpa [lo] using (carryChain_length low 0).trans hlenLow
  have hhiLen : hi.1.length = 7 := by
    simpa [hi] using (carryChain_length high (d >>> (29 : UInt64))).trans hlenHigh
  have hhsLen : hs.length = 9 := by simp [hs, hhiLen]
  have hpsLen : ps.length = 9 := by simp [ps, hloLen, hhsLen]
  have hp := firstStagePairsBound low d high hlow hhigh
  change ∀ pair ∈ ps,
    pair.1.toNat < 2 ^ 29 ∧ pair.2.toNat < 2 ^ 35 at hp
  have hfirst := firstStagePairsMod low d high hlenLow hlenHigh hlow hhigh
  change (weightedPairFirst ps +
    (31264 + 256 * 2 ^ 29) * weightedPairSecond ps) % modulus =
      weightedWords (low ++ d :: high) % modulus at hfirst
  cases hps : ps with
  | nil => simp [hps] at hpsLen
  | cons p rest =>
    change (weightedWords (parallelCarry stage.1 0) +
      256 * 2 ^ (29 * 9) * stage.2.toNat) % modulus =
      weightedWords (low ++ d :: high) % modulus
    dsimp [stage]
    rw [hps] at hp hfirst hpsLen ⊢
    exact stage2FoldMod p rest _ hpsLen hp hfirst

/-- Bounds on the exact nine words passed from the parallel Solinas fold to
the final fold. Keeping the first eight separate from the top word gives the
stronger bounds required by `finalStageSound`. -/
theorem stage2OutputBounds (ps : List (UInt64 × UInt64))
    (hlen : ps.length = 9)
    (hps : ∀ p ∈ ps, p.1.toNat < 2 ^ 29 ∧ p.2.toNat < 2 ^ 35) :
    let stage := stage2Chain ps 0
    let us := parallelCarry stage.1 0
    (∀ x ∈ us, x.toNat < 2 ^ 53) ∧
      (∀ x ∈ us.dropLast, x.toNat < 2 ^ 29 + 2 ^ 23) ∧
      stage.2.toNat < 2 ^ 35 := by
  let stage := stage2Chain ps 0
  have hwords : ∀ x ∈ stage.1, x.toNat < 2 ^ 52 :=
    stage2Chain_bound ps 0 hps (by decide)
  have hlast : stage.2.toNat < 2 ^ 35 :=
    stage2Chain_final_bound ps 0 (by
      intro p hp
      exact (hps p hp).2) (by decide)
  have hlength : stage.1.length = 9 := by
    simpa [stage] using (stage2Chain_length ps 0).trans hlen
  cases hstage : stage.1 with
  | nil => simp [hstage] at hlength
  | cons t ts =>
    cases ts with
    | nil => simp [hstage] at hlength
    | cons u us =>
      have hb : ∀ x ∈ parallelCarry (t :: u :: us) 0,
          x.toNat < 2 ^ 53 :=
        parallelCarry_bound t (u :: us) 0 (by simpa [hstage] using hwords)
          (by decide)
      have hs : ∀ x ∈ (parallelCarry (t :: u :: us) 0).dropLast,
          x.toNat < 2 ^ 29 + 2 ^ 23 :=
        parallelCarry_dropLast_small t u us 0
          (by simpa [hstage] using hwords) (by decide)
      change (∀ x ∈ parallelCarry stage.1 0, x.toNat < 2 ^ 53) ∧
        (∀ x ∈ (parallelCarry stage.1 0).dropLast,
          x.toNat < 2 ^ 29 + 2 ^ 23) ∧ stage.2.toNat < 2 ^ 35
      rw [hstage]
      exact ⟨hb, hs, hlast⟩

/-- The first two reducer stages deliver a nine-word modular representative
with precisely the bounds expected by the final fold. -/
theorem firstTwoStagesReady (low : List UInt64) (d : UInt64)
    (high : List UInt64)
    (hlenLow : low.length = 9) (hlenHigh : high.length = 7)
    (hlow : ∀ x ∈ low, x.toNat < 2 ^ 62)
    (hhigh : ∀ x ∈ d :: high, x.toNat < 2 ^ 62) :
    let lo := carryChain low 0
    let hi := carryChain high (d >>> 29)
    let hs := (((d &&& mask29) + lo.2) :: hi.1) ++ [hi.2]
    let ps := List.zip lo.1 hs
    let stage := stage2Chain ps 0
    let us := parallelCarry stage.1 0
    (weightedWords us + 256 * 2 ^ (29 * 9) * stage.2.toNat) % modulus =
      weightedWords (low ++ d :: high) % modulus ∧
    (∀ x ∈ us, x.toNat < 2 ^ 53) ∧
    (∀ x ∈ us.dropLast, x.toNat < 2 ^ 29 + 2 ^ 23) ∧
    stage.2.toNat < 2 ^ 35 := by
  let lo := carryChain low 0
  let hi := carryChain high (d >>> 29)
  let hs := (((d &&& mask29) + lo.2) :: hi.1) ++ [hi.2]
  let ps := List.zip lo.1 hs
  let stage := stage2Chain ps 0
  let us := parallelCarry stage.1 0
  have hloLen : lo.1.length = 9 := by
    simpa [lo] using (carryChain_length low 0).trans hlenLow
  have hhiLen : hi.1.length = 7 := by
    simpa [hi] using (carryChain_length high (d >>> 29)).trans hlenHigh
  have hhsLen : hs.length = 9 := by simp [hs, hhiLen]
  have hpsLen : ps.length = 9 := by simp [ps, hloLen, hhsLen]
  have hp := firstStagePairsBound low d high hlow hhigh
  change ∀ p ∈ ps, p.1.toNat < 2 ^ 29 ∧ p.2.toNat < 2 ^ 35 at hp
  have hb := stage2OutputBounds ps hpsLen hp
  change (∀ x ∈ us, x.toNat < 2 ^ 53) ∧
    (∀ x ∈ us.dropLast, x.toNat < 2 ^ 29 + 2 ^ 23) ∧
    stage.2.toNat < 2 ^ 35 at hb
  have hm := firstTwoStagesMod low d high hlenLow hlenHigh hlow hhigh
  change (weightedWords us + 256 * 2 ^ (29 * 9) * stage.2.toNat) % modulus =
    weightedWords (low ++ d :: high) % modulus at hm
  exact ⟨hm, hb.1, hb.2.1, hb.2.2⟩

/-- The combined carry above bit 256 is exact in a `UInt64`. -/
theorem highFoldCarryExact (h8 u8 : UInt64)
    (hh : h8.toNat < 2 ^ 35) (hu : u8.toNat < 2 ^ 53) :
    ((h8 <<< (13 : UInt64)) + (u8 >>> (24 : UInt64))).toNat =
      h8.toNat * 2 ^ 13 + u8.toNat / 2 ^ 24 := by
  have hshiftBound : h8.toNat * 2 ^ 13 < 2 ^ 64 := by
    have hcap : (2 : Nat) ^ 35 * 2 ^ 13 < 2 ^ 64 := by decide
    exact lt_trans (Nat.mul_lt_mul_of_pos_right hh (by decide)) hcap
  have hshift := shiftLeftExact h8 13 (by decide) hshiftBound
  have hshift' : (h8 <<< (13 : UInt64)).toNat = h8.toNat * 2 ^ 13 := by
    simpa using hshift
  have hright := shift24_toNat u8
  have hsum : (h8 <<< (13 : UInt64)).toNat +
      (u8 >>> (24 : UInt64)).toNat < 2 ^ 64 := by
    rw [hshift', hright]
    have hdiv : u8.toNat / 2 ^ 24 < 2 ^ 29 := by
      norm_num at hu ⊢
      omega
    have hcap : (2 : Nat) ^ 35 * 2 ^ 13 + 2 ^ 29 < 2 ^ 64 := by decide
    have hmulSmall : h8.toNat * 2 ^ 13 < 2 ^ 35 * 2 ^ 13 :=
      Nat.mul_lt_mul_of_pos_right hh (by decide)
    exact lt_trans (Nat.add_lt_add hmulSmall hdiv) hcap
  rw [wordAddExact _ _ hsum, hshift', hright]

theorem highFoldCarryBound (h8 u8 : UInt64)
    (hh : h8.toNat < 2 ^ 35) (hu : u8.toNat < 2 ^ 53) :
    ((h8 <<< (13 : UInt64)) + (u8 >>> (24 : UInt64))).toNat < 2 ^ 49 := by
  rw [highFoldCarryExact h8 u8 hh hu]
  have hmul : h8.toNat * 2 ^ 13 < 2 ^ 48 := by
    have hcap : (2 : Nat) ^ 35 * 2 ^ 13 = 2 ^ 48 := by decide
    rw [← hcap]
    exact Nat.mul_lt_mul_of_pos_right hh (by decide)
  have hdiv : u8.toNat / 2 ^ 24 < 2 ^ 29 := by
    norm_num at hu ⊢
    omega
  have hcap : (2 : Nat) ^ 48 + 2 ^ 29 < 2 ^ 49 := by decide
  exact lt_trans (Nat.add_lt_add hmul hdiv) hcap

theorem stage3Adjust0Exact (u0 carry : UInt64)
    (hu : u0.toNat < 2 ^ 53) (hc : carry.toNat < 2 ^ 49) :
    (u0 + carry * (977 : UInt64)).toNat = u0.toNat + carry.toNat * 977 := by
  have hmulBound : carry.toNat * 977 < 2 ^ 64 := by
    have hcap : (2 : Nat) ^ 49 * 977 < 2 ^ 64 := by decide
    exact lt_trans (Nat.mul_lt_mul_of_pos_right hc (by decide)) hcap
  have hmul : (carry * (977 : UInt64)).toNat = carry.toNat * 977 := by
    rw [UInt64.toNat_mul]
    exact Nat.mod_eq_of_lt hmulBound
  have hsum : u0.toNat + (carry * (977 : UInt64)).toNat < 2 ^ 64 := by
    rw [hmul]
    have hcap : (2 : Nat) ^ 53 + 2 ^ 49 * 977 < 2 ^ 64 := by decide
    have hmulSmall := Nat.mul_lt_mul_of_pos_right hc (by decide : 0 < 977)
    exact lt_trans (Nat.add_lt_add hu hmulSmall) hcap
  rw [wordAddExact _ _ hsum, hmul]

theorem stage3Adjust1Exact (u1 carry : UInt64)
    (hu : u1.toNat < 2 ^ 53) (hc : carry.toNat < 2 ^ 49) :
    (u1 + (carry <<< (3 : UInt64))).toNat = u1.toNat + carry.toNat * 8 := by
  have hshiftBound : carry.toNat * 2 ^ 3 < 2 ^ 64 := by
    have hcap : (2 : Nat) ^ 49 * 2 ^ 3 < 2 ^ 64 := by decide
    exact lt_trans (Nat.mul_lt_mul_of_pos_right hc (by decide)) hcap
  have hshift : (carry <<< (3 : UInt64)).toNat = carry.toNat * 8 := by
    simpa using shiftLeftExact carry 3 (by decide) hshiftBound
  have hsum : u1.toNat + (carry <<< (3 : UInt64)).toNat < 2 ^ 64 := by
    rw [hshift]
    have hcap : (2 : Nat) ^ 53 + 2 ^ 49 * 8 < 2 ^ 64 := by decide
    have hmulSmall := Nat.mul_lt_mul_of_pos_right hc (by decide : 0 < 8)
    exact lt_trans (Nat.add_lt_add hu hmulSmall) hcap
  rw [wordAddExact _ _ hsum, hshift]

theorem finalCarryChainValue
    (u0 u1 u2 u3 u4 u5 u6 u7 u8 carry : UInt64)
    (h0 : u0.toNat < 2 ^ 53) (h1 : u1.toNat < 2 ^ 53)
    (h2 : u2.toNat < 2 ^ 53) (h3 : u3.toNat < 2 ^ 53)
    (h4 : u4.toNat < 2 ^ 53) (h5 : u5.toNat < 2 ^ 53)
    (h6 : u6.toNat < 2 ^ 53) (h7 : u7.toNat < 2 ^ 53)
    (hc : carry.toNat < 2 ^ 49) :
    let adjusted := [u0 + carry * (977 : UInt64), u1 + (carry <<< (3 : UInt64)),
      u2, u3, u4, u5, u6, u7]
    let chain := carryChain adjusted 0
    let top := (u8 &&& mask24) + chain.2
    weightedWords (chain.1 ++ [top]) =
      weightedWords [u0, u1, u2, u3, u4, u5, u6, u7] +
        2 ^ (29 * 8) * (u8 &&& mask24).toNat +
        (2 ^ 32 + 977) * carry.toNat := by
  let adjusted := [u0 + carry * (977 : UInt64), u1 + (carry <<< (3 : UInt64)),
    u2, u3, u4, u5, u6, u7]
  let chain := carryChain adjusted 0
  let top := (u8 &&& mask24) + chain.2
  have hfirst := stage3Adjust0Exact u0 carry h0 hc
  have hsecond := stage3Adjust1Exact u1 carry h1 hc
  have hfirstBound : (u0 + carry * (977 : UInt64)).toNat < 2 ^ 62 := by
    rw [hfirst]
    have hcap : (2 : Nat) ^ 53 + 2 ^ 49 * 977 < 2 ^ 62 := by decide
    have hmul := Nat.mul_lt_mul_of_pos_right hc (by decide : 0 < 977)
    exact lt_trans (Nat.add_lt_add h0 hmul) hcap
  have hsecondBound : (u1 + (carry <<< (3 : UInt64))).toNat < 2 ^ 62 := by
    rw [hsecond]
    have hcap : (2 : Nat) ^ 53 + 2 ^ 49 * 8 < 2 ^ 62 := by decide
    have hmul := Nat.mul_lt_mul_of_pos_right hc (by decide : 0 < 8)
    exact lt_trans (Nat.add_lt_add h1 hmul) hcap
  have hds : ∀ x ∈ adjusted, x.toNat < 2 ^ 62 := by
    intro x hx
    dsimp [adjusted] at hx
    simp at hx
    rcases hx with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl
    · exact hfirstBound
    · exact hsecondBound
    all_goals omega
  have hchain := carryChain_value adjusted 0 hds (by decide)
  have hchainBound := carryChain_final_bound adjusted 0 hds (by decide)
  change weightedWords chain.1 + 2 ^ (29 * 8) * chain.2.toNat =
    weightedWords adjusted at hchain
  change chain.2.toNat < 2 ^ 34 at hchainBound
  have htopSum : (u8 &&& mask24).toNat + chain.2.toNat < 2 ^ 64 := by
    have hsmall : (u8 &&& mask24).toNat < 2 ^ 24 := by
      rw [mask24_toNat]
      exact Nat.mod_lt _ (by decide)
    have hcap : (2 : Nat) ^ 24 + 2 ^ 34 < 2 ^ 64 := by decide
    omega
  have htop : top.toNat = (u8 &&& mask24).toNat + chain.2.toNat :=
    wordAddExact (u8 &&& mask24) chain.2 htopSum
  have hlen : chain.1.length = 8 := by
    simpa [chain, adjusted] using carryChain_length adjusted 0
  have hadjusted : weightedWords adjusted =
      weightedWords [u0, u1, u2, u3, u4, u5, u6, u7] +
        (2 ^ 32 + 977) * carry.toNat := by
    dsimp [adjusted]
    simp only [weightedWords]
    rw [hfirst, hsecond]
    ring
  change weightedWords (chain.1 ++ [top]) =
    weightedWords [u0, u1, u2, u3, u4, u5, u6, u7] +
      2 ^ (29 * 8) * (u8 &&& mask24).toNat +
      (2 ^ 32 + 977) * carry.toNat
  rw [weightedWords_append, hlen]
  have hsingle : weightedWords [top] = top.toNat := by rfl
  rw [hsingle, htop]
  calc
    weightedWords chain.1 +
        2 ^ (29 * 8) * ((u8 &&& mask24).toNat + chain.2.toNat) =
      (weightedWords chain.1 + 2 ^ (29 * 8) * chain.2.toNat) +
        2 ^ (29 * 8) * (u8 &&& mask24).toNat := by ring
    _ = weightedWords adjusted + 2 ^ (29 * 8) * (u8 &&& mask24).toNat := by
      rw [hchain]
    _ = weightedWords [u0, u1, u2, u3, u4, u5, u6, u7] +
        2 ^ (29 * 8) * (u8 &&& mask24).toNat +
        (2 ^ 32 + 977) * carry.toNat := by rw [hadjusted]; ring

theorem carryChain_prefix_two (d0 d1 u2 u3 u4 u5 u6 u7 : UInt64) :
    (carryChain [d0, d1, u2, u3, u4, u5, u6, u7] 0).2 =
      (carryChain [u2, u3, u4, u5, u6, u7]
        ((d1 + (d0 >>> (29 : UInt64))) >>> (29 : UInt64))).2 := by
  have hlist : [d0, d1, u2, u3, u4, u5, u6, u7] =
      [d0, d1] ++ [u2, u3, u4, u5, u6, u7] := by rfl
  rw [hlist, carryChain_append_carry, carryChain_two_carry]
  simp only [UInt64.add_zero]

theorem finalCarryChainSmallCore
    (d0 d1 u2 u3 u4 u5 u6 u7 : UInt64)
    (hd0 : d0.toNat < 2 ^ 60) (hd1 : d1.toNat < 2 ^ 54)
    (h2 : u2.toNat < 2 ^ 29 + 2 ^ 23)
    (h3 : u3.toNat < 2 ^ 29 + 2 ^ 23)
    (h4 : u4.toNat < 2 ^ 29 + 2 ^ 23)
    (h5 : u5.toNat < 2 ^ 29 + 2 ^ 23)
    (h6 : u6.toNat < 2 ^ 29 + 2 ^ 23)
    (h7 : u7.toNat < 2 ^ 29 + 2 ^ 23) :
    (carryChain [d0, d1, u2, u3, u4, u5, u6, u7] 0).2.toNat < 2 := by
  let c0 := d0 >>> (29 : UInt64)
  let c1 := (d1 + c0) >>> (29 : UInt64)
  have hc0 : c0.toNat < 2 ^ 31 := by
    rw [shift29_toNat]
    norm_num at hd0 ⊢
    omega
  have hc1 : c1.toNat < 2 ^ 26 := by
    have hsum : d1.toNat + c0.toNat < 2 ^ 64 := by
      have hcap : (2 : Nat) ^ 54 + 2 ^ 31 < 2 ^ 64 := by decide
      omega
    rw [shift29_toNat, wordAddExact d1 c0 hsum]
    norm_num at hd1 hc0 ⊢
    omega
  have htail : ∀ x ∈ [u2, u3, u4, u5, u6, u7],
      x.toNat < 2 ^ 29 + 2 ^ 23 := by
    intro x hx
    simp at hx
    rcases hx with rfl | rfl | rfl | rfl | rfl | rfl
    all_goals assumption
  rw [carryChain_prefix_two]
  exact carryChainSmallTail u2 [u3, u4, u5, u6, u7] c1 htail hc1

theorem finalCarryChainSmall
    (u0 u1 u2 u3 u4 u5 u6 u7 carry : UInt64)
    (h0 : u0.toNat < 2 ^ 53) (h1 : u1.toNat < 2 ^ 53)
    (h2 : u2.toNat < 2 ^ 29 + 2 ^ 23)
    (h3 : u3.toNat < 2 ^ 29 + 2 ^ 23)
    (h4 : u4.toNat < 2 ^ 29 + 2 ^ 23)
    (h5 : u5.toNat < 2 ^ 29 + 2 ^ 23)
    (h6 : u6.toNat < 2 ^ 29 + 2 ^ 23)
    (h7 : u7.toNat < 2 ^ 29 + 2 ^ 23)
    (hc : carry.toNat < 2 ^ 49) :
    (carryChain [u0 + carry * (977 : UInt64),
      u1 + (carry <<< (3 : UInt64)), u2, u3, u4, u5, u6, u7] 0).2.toNat < 2 := by
  have hd0 : (u0 + carry * (977 : UInt64)).toNat < 2 ^ 60 := by
    rw [stage3Adjust0Exact u0 carry h0 hc]
    have hmul := Nat.mul_lt_mul_of_pos_right hc (by decide : 0 < 977)
    have hcap : (2 : Nat) ^ 53 + 2 ^ 49 * 977 < 2 ^ 60 := by decide
    exact lt_trans (Nat.add_lt_add h0 hmul) hcap
  have hd1 : (u1 + (carry <<< (3 : UInt64))).toNat < 2 ^ 54 := by
    rw [stage3Adjust1Exact u1 carry h1 hc]
    have hmul := Nat.mul_lt_mul_of_pos_right hc (by decide : 0 < 8)
    have hcap : (2 : Nat) ^ 53 + 2 ^ 49 * 8 < 2 ^ 54 := by decide
    exact lt_trans (Nat.add_lt_add h1 hmul) hcap
  exact finalCarryChainSmallCore _ _ u2 u3 u4 u5 u6 u7
    hd0 hd1 h2 h3 h4 h5 h6 h7

theorem finalFoldMod
    (u0 u1 u2 u3 u4 u5 u6 u7 u8 h8 : UInt64)
    (h0 : u0.toNat < 2 ^ 53) (h1 : u1.toNat < 2 ^ 53)
    (h2 : u2.toNat < 2 ^ 53) (h3 : u3.toNat < 2 ^ 53)
    (h4 : u4.toNat < 2 ^ 53) (h5 : u5.toNat < 2 ^ 53)
    (h6 : u6.toNat < 2 ^ 53) (h7 : u7.toNat < 2 ^ 53)
    (h8word : u8.toNat < 2 ^ 53) (hh8 : h8.toNat < 2 ^ 35) :
    let carry := (h8 <<< (13 : UInt64)) + (u8 >>> (24 : UInt64))
    let adjusted := [u0 + carry * (977 : UInt64), u1 + (carry <<< (3 : UInt64)),
      u2, u3, u4, u5, u6, u7]
    let chain := carryChain adjusted 0
    let raw := weightedWords (chain.1 ++ [(u8 &&& mask24) + chain.2])
    raw % modulus =
      (weightedWords [u0, u1, u2, u3, u4, u5, u6, u7, u8] +
        256 * 2 ^ (29 * 9) * h8.toNat) % modulus := by
  let carry := (h8 <<< (13 : UInt64)) + (u8 >>> (24 : UInt64))
  let adjusted := [u0 + carry * (977 : UInt64), u1 + (carry <<< (3 : UInt64)),
    u2, u3, u4, u5, u6, u7]
  let chain := carryChain adjusted 0
  let raw := weightedWords (chain.1 ++ [(u8 &&& mask24) + chain.2])
  let base := weightedWords [u0, u1, u2, u3, u4, u5, u6, u7] +
    2 ^ (29 * 8) * (u8 &&& mask24).toNat
  have hcarryBound := highFoldCarryBound h8 u8 hh8 h8word
  have hcarryValue := highFoldCarryExact h8 u8 hh8 h8word
  change carry.toNat < 2 ^ 49 at hcarryBound
  change carry.toNat = h8.toNat * 2 ^ 13 + u8.toNat / 2 ^ 24 at hcarryValue
  rw [← shift24_toNat u8] at hcarryValue
  have hraw := finalCarryChainValue u0 u1 u2 u3 u4 u5 u6 u7 u8 carry
    h0 h1 h2 h3 h4 h5 h6 h7 hcarryBound
  change raw = base + (2 ^ 32 + 977) * carry.toNat at hraw
  have hsplit := carry24_exact u8
  have hpow : (2 : Nat) ^ (29 * 8) * 2 ^ 24 = 2 ^ 256 := by decide
  have hpow2 : 256 * (2 : Nat) ^ (29 * 9) = 2 ^ 256 * 2 ^ 13 := by decide
  have hlist : [u0, u1, u2, u3, u4, u5, u6, u7, u8] =
      [u0, u1, u2, u3, u4, u5, u6, u7] ++ [u8] := by rfl
  have htarget : weightedWords [u0, u1, u2, u3, u4, u5, u6, u7, u8] +
      256 * 2 ^ (29 * 9) * h8.toNat = base + 2 ^ 256 * carry.toNat := by
    rw [hlist, weightedWords_append]
    have hsingle : weightedWords [u8] = u8.toNat := by rfl
    rw [hsingle]
    change weightedWords [u0, u1, u2, u3, u4, u5, u6, u7] +
      2 ^ (29 * 8) * u8.toNat +
      256 * 2 ^ (29 * 9) * h8.toNat = base + 2 ^ 256 * carry.toNat
    rw [hpow2, hcarryValue]
    dsimp [base]
    have hsplit' : u8.toNat = (u8 &&& mask24).toNat +
        2 ^ 24 * (u8 >>> (24 : UInt64)).toNat := by omega
    rw [hsplit']
    ring
  change raw % modulus =
    (weightedWords [u0, u1, u2, u3, u4, u5, u6, u7, u8] +
      256 * 2 ^ (29 * 9) * h8.toNat) % modulus
  calc
    raw % modulus = (base + (2 ^ 32 + 977) * carry.toNat) % modulus := by
      rw [hraw]
    _ = (base + 2 ^ 256 * carry.toNat) % modulus :=
      (foldRadix256 base carry.toNat).symm
    _ = (weightedWords [u0, u1, u2, u3, u4, u5, u6, u7, u8] +
          256 * 2 ^ (29 * 9) * h8.toNat) % modulus := by rw [htarget]

theorem finalRawLtTwoModulus
    (u0 u1 u2 u3 u4 u5 u6 u7 u8 carry : UInt64)
    (h0 : u0.toNat < 2 ^ 53) (h1 : u1.toNat < 2 ^ 53)
    (h2 : u2.toNat < 2 ^ 29 + 2 ^ 23)
    (h3 : u3.toNat < 2 ^ 29 + 2 ^ 23)
    (h4 : u4.toNat < 2 ^ 29 + 2 ^ 23)
    (h5 : u5.toNat < 2 ^ 29 + 2 ^ 23)
    (h6 : u6.toNat < 2 ^ 29 + 2 ^ 23)
    (h7 : u7.toNat < 2 ^ 29 + 2 ^ 23)
    (hc : carry.toNat < 2 ^ 49) :
    let adjusted := [u0 + carry * (977 : UInt64),
      u1 + (carry <<< (3 : UInt64)), u2, u3, u4, u5, u6, u7]
    let chain := carryChain adjusted 0
    weightedWords (chain.1 ++ [(u8 &&& mask24) + chain.2]) < 2 * modulus := by
  let adjusted := [u0 + carry * (977 : UInt64),
    u1 + (carry <<< (3 : UInt64)), u2, u3, u4, u5, u6, u7]
  let chain := carryChain adjusted 0
  have hcarry := finalCarryChainSmall u0 u1 u2 u3 u4 u5 u6 u7 carry
    h0 h1 h2 h3 h4 h5 h6 h7 hc
  change chain.2.toNat < 2 at hcarry
  have hlen : chain.1.length = 8 := by
    simpa [chain, adjusted] using carryChain_length adjusted 0
  have hlow := weightedWords_lt_radix_pow chain.1
    (carryChain_limb_bounds adjusted 0)
  rw [hlen] at hlow
  have hmask : (u8 &&& mask24).toNat < 2 ^ 24 := by
    rw [mask24_toNat]
    exact Nat.mod_lt _ (by decide)
  have hsum : (u8 &&& mask24).toNat + chain.2.toNat < 2 ^ 64 := by
    omega
  have htop := wordAddExact (u8 &&& mask24) chain.2 hsum
  change weightedWords (chain.1 ++ [(u8 &&& mask24) + chain.2]) <
    2 * modulus
  rw [weightedWords_append, hlen]
  change weightedWords chain.1 +
    2 ^ (29 * 8) * ((u8 &&& mask24) + chain.2).toNat < 2 * modulus
  rw [htop]
  have hcap : 2 ^ (29 * 8) + 2 ^ (29 * 8) * (2 ^ 24 + 2) <
      2 * modulus := by decide
  omega

set_option maxRecDepth 2048 in
theorem finalCarryChainTrace
    (u0 u1 u2 u3 u4 u5 u6 u7 carry : UInt64) :
    let v0 := u0 + carry * 977
    let v1 := u1 + (carry <<< (3 : UInt64)) + (v0 >>> 29)
    let v2 := u2 + (v1 >>> 29)
    let v3 := u3 + (v2 >>> 29)
    let v4 := u4 + (v3 >>> 29)
    let v5 := u5 + (v4 >>> 29)
    let v6 := u6 + (v5 >>> 29)
    let v7 := u7 + (v6 >>> 29)
    carryChain [u0 + carry * 977, u1 + (carry <<< (3 : UInt64)),
      u2, u3, u4, u5, u6, u7] 0 =
      ([v0 &&& mask29, v1 &&& mask29, v2 &&& mask29, v3 &&& mask29,
        v4 &&& mask29, v5 &&& mask29, v6 &&& mask29, v7 &&& mask29],
        v7 >>> 29) := by
  simp [carryChain]

set_option maxRecDepth 2048 in
theorem firstLowTrace (d0 d1 d2 d3 d4 d5 d6 d7 d8 : UInt64) :
    let s0 := d0 &&& mask29
    let x1 := d1 + (d0 >>> 29)
    let s1 := x1 &&& mask29
    let x2 := d2 + (x1 >>> 29)
    let s2 := x2 &&& mask29
    let x3 := d3 + (x2 >>> 29)
    let s3 := x3 &&& mask29
    let x4 := d4 + (x3 >>> 29)
    let s4 := x4 &&& mask29
    let x5 := d5 + (x4 >>> 29)
    let s5 := x5 &&& mask29
    let x6 := d6 + (x5 >>> 29)
    let s6 := x6 &&& mask29
    let x7 := d7 + (x6 >>> 29)
    let s7 := x7 &&& mask29
    let x8 := d8 + (x7 >>> 29)
    let s8 := x8 &&& mask29
    carryChain [d0, d1, d2, d3, d4, d5, d6, d7, d8] 0 =
      ([s0, s1, s2, s3, s4, s5, s6, s7, s8], x8 >>> 29) := by
  simp [carryChain]

set_option maxRecDepth 2048 in
theorem firstHighTrace (d9 d10 d11 d12 d13 d14 d15 d16 : UInt64) :
    let h0 := d9 &&& mask29
    let y10 := d10 + (d9 >>> 29)
    let h1 := y10 &&& mask29
    let y11 := d11 + (y10 >>> 29)
    let h2 := y11 &&& mask29
    let y12 := d12 + (y11 >>> 29)
    let h3 := y12 &&& mask29
    let y13 := d13 + (y12 >>> 29)
    let h4 := y13 &&& mask29
    let y14 := d14 + (y13 >>> 29)
    let h5 := y14 &&& mask29
    let y15 := d15 + (y14 >>> 29)
    let h6 := y15 &&& mask29
    let y16 := d16 + (y15 >>> 29)
    let h7 := y16 &&& mask29
    carryChain [d9, d10, d11, d12, d13, d14, d15, d16] 0 =
      ([h0, h1, h2, h3, h4, h5, h6, h7], y16 >>> 29) := by
  simp [carryChain]

set_option maxRecDepth 2048 in
theorem stage2Trace
    (s0 s1 s2 s3 s4 s5 s6 s7 s8 h0 h1 h2 h3 h4 h5 h6 h7 h8 : UInt64) :
    stage2Chain [(s0, h0), (s1, h1), (s2, h2), (s3, h3),
      (s4, h4), (s5, h5), (s6, h6), (s7, h7), (s8, h8)] 0 =
      ([s0 + h0 * (31264 : UInt64),
        s1 + h1 * (31264 : UInt64) + (h0 <<< (8 : UInt64)),
        s2 + h2 * (31264 : UInt64) + (h1 <<< (8 : UInt64)),
        s3 + h3 * (31264 : UInt64) + (h2 <<< (8 : UInt64)),
        s4 + h4 * (31264 : UInt64) + (h3 <<< (8 : UInt64)),
        s5 + h5 * (31264 : UInt64) + (h4 <<< (8 : UInt64)),
        s6 + h6 * (31264 : UInt64) + (h5 <<< (8 : UInt64)),
        s7 + h7 * (31264 : UInt64) + (h6 <<< (8 : UInt64)),
        s8 + h8 * (31264 : UInt64) + (h7 <<< (8 : UInt64))], h8) := by
  simp [stage2Chain]

set_option maxRecDepth 2048 in
theorem parallelCarryTrace (t0 t1 t2 t3 t4 t5 t6 t7 t8 : UInt64) :
    parallelCarry [t0, t1, t2, t3, t4, t5, t6, t7, t8] 0 =
      [t0 &&& mask29,
        (t1 &&& mask29) + (t0 >>> 29),
        (t2 &&& mask29) + (t1 >>> 29),
        (t3 &&& mask29) + (t2 >>> 29),
        (t4 &&& mask29) + (t3 >>> 29),
        (t5 &&& mask29) + (t4 >>> 29),
        (t6 &&& mask29) + (t5 >>> 29),
        (t7 &&& mask29) + (t6 >>> 29),
        t8 + (t7 >>> 29)] := by
  simp [parallelCarry]

set_option maxRecDepth 2048 in
/-- The canonicalizer's first eight unrolled carries are the generic carry chain. -/
theorem canonFirstEightTrace
    (r0 r1 r2 r3 r4 r5 r6 r7 : UInt64) :
    let u0 := r0 + 977
    let s0 := u0 &&& mask29
    let u1 := r1 + (8 : UInt64) + (u0 >>> (29 : UInt64))
    let s1 := u1 &&& mask29
    let u2 := r2 + (u1 >>> (29 : UInt64))
    let s2 := u2 &&& mask29
    let u3 := r3 + (u2 >>> (29 : UInt64))
    let s3 := u3 &&& mask29
    let u4 := r4 + (u3 >>> (29 : UInt64))
    let s4 := u4 &&& mask29
    let u5 := r5 + (u4 >>> (29 : UInt64))
    let s5 := u5 &&& mask29
    let u6 := r6 + (u5 >>> (29 : UInt64))
    let s6 := u6 &&& mask29
    let u7 := r7 + (u6 >>> (29 : UInt64))
    let s7 := u7 &&& mask29
    carryChain [r0 + 977, r1 + (8 : UInt64), r2, r3, r4, r5, r6, r7] 0 =
      ([s0, s1, s2, s3, s4, s5, s6, s7], u7 >>> (29 : UInt64)) := by
  simp [carryChain]

theorem canonFirstEightValue
    (r0 r1 r2 r3 r4 r5 r6 r7 : UInt64)
    (h0 : r0.toNat < 2 ^ 29) (h1 : r1.toNat < 2 ^ 29)
    (h2 : r2.toNat < 2 ^ 29) (h3 : r3.toNat < 2 ^ 29)
    (h4 : r4.toNat < 2 ^ 29) (h5 : r5.toNat < 2 ^ 29)
    (h6 : r6.toNat < 2 ^ 29) (h7 : r7.toNat < 2 ^ 29) :
    let adjusted := [r0 + 977, r1 + (8 : UInt64), r2, r3, r4, r5, r6, r7]
    weightedWords (carryChain adjusted 0).1 +
      2 ^ (29 * 8) * (carryChain adjusted 0).2.toNat =
      weightedWords [r0, r1, r2, r3, r4, r5, r6, r7] +
        977 + 8 * 2 ^ 29 := by
  have h0sum : r0.toNat + 977 < 2 ^ 64 := by
    have hcap : (2 : Nat) ^ 29 + 977 < 2 ^ 64 := by decide
    omega
  have h1sum : r1.toNat + 8 < 2 ^ 64 := by
    have hcap : (2 : Nat) ^ 29 + 8 < 2 ^ 64 := by decide
    omega
  have h0eq := wordAddExact r0 977 h0sum
  have h1eq := wordAddExact r1 8 h1sum
  simp only [show (977 : UInt64).toNat = 977 by decide] at h0eq
  simp only [show (8 : UInt64).toNat = 8 by decide] at h1eq
  have hds : ∀ x ∈ [r0 + 977, r1 + (8 : UInt64), r2, r3, r4, r5, r6, r7],
      x.toNat < 2 ^ 62 := by
    intro x hx
    simp at hx
    rcases hx with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl
    · rw [h0eq]
      omega
    · rw [h1eq]
      omega
    all_goals omega
  have hvalue := carryChain_value
    [r0 + 977, r1 + (8 : UInt64), r2, r3, r4, r5, r6, r7]
    0 hds (by decide)
  have hvalue' : weightedWords (carryChain
      [r0 + 977, r1 + (8 : UInt64), r2, r3, r4, r5, r6, r7] 0).1 +
      2 ^ (29 * 8) * (carryChain
        [r0 + 977, r1 + (8 : UInt64), r2, r3, r4, r5, r6, r7] 0).2.toNat =
      weightedWords [r0 + 977, r1 + (8 : UInt64), r2, r3, r4, r5, r6, r7] := by
    simpa using hvalue
  change weightedWords (carryChain
      [r0 + 977, r1 + (8 : UInt64), r2, r3, r4, r5, r6, r7] 0).1 +
      2 ^ (29 * 8) * (carryChain
        [r0 + 977, r1 + (8 : UInt64), r2, r3, r4, r5, r6, r7] 0).2.toNat =
      weightedWords [r0, r1, r2, r3, r4, r5, r6, r7] + 977 + 8 * 2 ^ 29
  rw [hvalue']
  simp only [weightedWords]
  rw [h0eq, h1eq]
  ring

theorem canonAdjustedCarryBound
    (r0 r1 r2 r3 r4 r5 r6 r7 : UInt64)
    (h0 : r0.toNat < 2 ^ 29) (h1 : r1.toNat < 2 ^ 29)
    (h2 : r2.toNat < 2 ^ 29) (h3 : r3.toNat < 2 ^ 29)
    (h4 : r4.toNat < 2 ^ 29) (h5 : r5.toNat < 2 ^ 29)
    (h6 : r6.toNat < 2 ^ 29) (h7 : r7.toNat < 2 ^ 29) :
    (carryChain [r0 + 977, r1 + (8 : UInt64), r2, r3, r4, r5, r6, r7] 0).2.toNat <
      2 ^ 34 := by
  have h0sum : r0.toNat + 977 < 2 ^ 64 := by
    have hcap : (2 : Nat) ^ 29 + 977 < 2 ^ 64 := by decide
    omega
  have h1sum : r1.toNat + 8 < 2 ^ 64 := by
    have hcap : (2 : Nat) ^ 29 + 8 < 2 ^ 64 := by decide
    omega
  have h0eq := wordAddExact r0 977 h0sum
  have h1eq := wordAddExact r1 8 h1sum
  simp only [show (977 : UInt64).toNat = 977 by decide] at h0eq
  simp only [show (8 : UInt64).toNat = 8 by decide] at h1eq
  have hds : ∀ x ∈ [r0 + 977, r1 + (8 : UInt64), r2, r3, r4, r5, r6, r7],
      x.toNat < 2 ^ 62 := by
    intro x hx
    simp at hx
    rcases hx with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl
    · rw [h0eq]
      omega
    · rw [h1eq]
      omega
    all_goals omega
  exact carryChain_final_bound _ 0 hds (by decide)

theorem canonTopValue
    (r0 r1 r2 r3 r4 r5 r6 r7 r8 : UInt64)
    (h0 : r0.toNat < 2 ^ 29) (h1 : r1.toNat < 2 ^ 29)
    (h2 : r2.toNat < 2 ^ 29) (h3 : r3.toNat < 2 ^ 29)
    (h4 : r4.toNat < 2 ^ 29) (h5 : r5.toNat < 2 ^ 29)
    (h6 : r6.toNat < 2 ^ 29) (h7 : r7.toNat < 2 ^ 29)
    (h8 : r8.toNat < 2 ^ 25)
    (hcarry : (carryChain
      [r0 + 977, r1 + (8 : UInt64), r2, r3, r4, r5, r6, r7] 0).2.toNat < 2 ^ 34) :
    let chain := carryChain
      [r0 + 977, r1 + (8 : UInt64), r2, r3, r4, r5, r6, r7] 0
    let top := r8 + chain.2
    weightedWords (chain.1 ++ [top &&& mask24]) +
      2 ^ 256 * (top >>> (24 : UInt64)).toNat =
      weightedWords [r0, r1, r2, r3, r4, r5, r6, r7, r8] +
        2 ^ 32 + 977 := by
  let chain := carryChain
    [r0 + 977, r1 + (8 : UInt64), r2, r3, r4, r5, r6, r7] 0
  let top := r8 + chain.2
  change chain.2.toNat < 2 ^ 34 at hcarry
  have hlo := canonFirstEightValue r0 r1 r2 r3 r4 r5 r6 r7
    h0 h1 h2 h3 h4 h5 h6 h7
  change weightedWords chain.1 + 2 ^ (29 * 8) * chain.2.toNat =
    weightedWords [r0, r1, r2, r3, r4, r5, r6, r7] + 977 + 8 * 2 ^ 29 at hlo
  have htopSum : r8.toNat + chain.2.toNat < 2 ^ 64 := by
    have hcap : (2 : Nat) ^ 25 + 2 ^ 34 < 2 ^ 64 := by decide
    omega
  have htop : top.toNat = r8.toNat + chain.2.toNat :=
    wordAddExact r8 chain.2 htopSum
  have hsplit := carry24_exact top
  have hlength : chain.1.length = 8 := by
    simpa [chain] using carryChain_length
      [r0 + 977, r1 + (8 : UInt64), r2, r3, r4, r5, r6, r7] 0
  have hpow : (2 : Nat) ^ 256 = 2 ^ (29 * 8) * 2 ^ 24 := by decide
  change weightedWords (chain.1 ++ [top &&& mask24]) +
      2 ^ 256 * (top >>> (24 : UInt64)).toNat =
      weightedWords [r0, r1, r2, r3, r4, r5, r6, r7, r8] + 2 ^ 32 + 977
  rw [weightedWords_append chain.1, hlength]
  have horig : [r0, r1, r2, r3, r4, r5, r6, r7, r8] =
      [r0, r1, r2, r3, r4, r5, r6, r7] ++ [r8] := by rfl
  rw [horig, weightedWords_append]
  have hsingle : weightedWords [r8] = r8.toNat := by rfl
  rw [hsingle]
  have hlenOrig : [r0, r1, r2, r3, r4, r5, r6, r7].length = 8 := by rfl
  rw [hlenOrig]
  rw [htop] at hsplit
  rw [hpow]
  have hconst : 8 * (2 : Nat) ^ 29 = 2 ^ 32 := by decide
  calc
    weightedWords chain.1 + 2 ^ (29 * 8) * weightedWords [top &&& mask24] +
        (2 ^ (29 * 8) * 2 ^ 24) * (top >>> (24 : UInt64)).toNat =
        weightedWords chain.1 + 2 ^ (29 * 8) *
          ((top &&& mask24).toNat + 2 ^ 24 * (top >>> (24 : UInt64)).toNat) := by
            simp only [weightedWords, Nat.mul_zero, Nat.add_zero]
            ring
    _ = weightedWords chain.1 + 2 ^ (29 * 8) *
          (r8.toNat + chain.2.toNat) := by rw [hsplit]
    _ = (weightedWords chain.1 + 2 ^ (29 * 8) * chain.2.toNat) +
          2 ^ (29 * 8) * r8.toNat := by ring
    _ = (weightedWords [r0, r1, r2, r3, r4, r5, r6, r7] +
          977 + 8 * 2 ^ 29) + 2 ^ (29 * 8) * r8.toNat := by rw [hlo]
    _ = weightedWords [r0, r1, r2, r3, r4, r5, r6, r7] +
          2 ^ (29 * 8) * r8.toNat + 2 ^ 32 + 977 := by
            rw [hconst]
            ring

set_option maxRecDepth 2048 in
theorem canonCandidateValue
    (r0 r1 r2 r3 r4 r5 r6 r7 r8 : UInt64)
    (h0 : r0.toNat < 2 ^ 29) (h1 : r1.toNat < 2 ^ 29)
    (h2 : r2.toNat < 2 ^ 29) (h3 : r3.toNat < 2 ^ 29)
    (h4 : r4.toNat < 2 ^ 29) (h5 : r5.toNat < 2 ^ 29)
    (h6 : r6.toNat < 2 ^ 29) (h7 : r7.toNat < 2 ^ 29)
    (h8 : r8.toNat < 2 ^ 25) :
    let u0 := r0 + 977
    let s0 := u0 &&& mask29
    let u1 := r1 + (8 : UInt64) + (u0 >>> (29 : UInt64))
    let s1 := u1 &&& mask29
    let u2 := r2 + (u1 >>> (29 : UInt64))
    let s2 := u2 &&& mask29
    let u3 := r3 + (u2 >>> (29 : UInt64))
    let s3 := u3 &&& mask29
    let u4 := r4 + (u3 >>> (29 : UInt64))
    let s4 := u4 &&& mask29
    let u5 := r5 + (u4 >>> (29 : UInt64))
    let s5 := u5 &&& mask29
    let u6 := r6 + (u5 >>> (29 : UInt64))
    let s6 := u6 &&& mask29
    let u7 := r7 + (u6 >>> (29 : UInt64))
    let s7 := u7 &&& mask29
    let u8 := r8 + (u7 >>> (29 : UInt64))
    let s8 := u8 &&& mask24
    weightedWords [s0, s1, s2, s3, s4, s5, s6, s7, s8] +
      2 ^ 256 * (u8 >>> (24 : UInt64)).toNat =
      weightedWords [r0, r1, r2, r3, r4, r5, r6, r7, r8] + 2 ^ 32 + 977 := by
  have hcarry := canonAdjustedCarryBound r0 r1 r2 r3 r4 r5 r6 r7
    h0 h1 h2 h3 h4 h5 h6 h7
  have htop := canonTopValue r0 r1 r2 r3 r4 r5 r6 r7 r8
    h0 h1 h2 h3 h4 h5 h6 h7 h8 hcarry
  rw [canonFirstEightTrace] at htop
  simpa only [List.cons_append, List.nil_append] using htop

theorem toNat_eq_weightedWords9
    (l0 l1 l2 l3 l4 l5 l6 l7 l8 : UInt64) :
    FixedField9.toNat ⟨l0, l1, l2, l3, l4, l5, l6, l7, l8⟩ =
      weightedWords [l0, l1, l2, l3, l4, l5, l6, l7, l8] := by
  simp [FixedField9.toNat, weightedWords]
  ring

theorem topLimb_lt_pow25_of_value_lt_two_modulus
    (r0 r1 r2 r3 r4 r5 r6 r7 r8 : UInt64)
    (hval : FixedField9.toNat ⟨r0, r1, r2, r3, r4, r5, r6, r7, r8⟩ <
      2 * modulus) : r8.toNat < 2 ^ 25 := by
  have htop : r8.toNat * 2 ^ 232 ≤
      FixedField9.toNat ⟨r0, r1, r2, r3, r4, r5, r6, r7, r8⟩ := by
    simp only [FixedField9.toNat]
    omega
  have hcap : 2 * modulus < 2 ^ 257 := by decide
  have hpow : (2 : Nat) ^ 25 * 2 ^ 232 = 2 ^ 257 := by decide
  omega

theorem topLimb_lt_pow24_of_value_lt_modulus
    (r0 r1 r2 r3 r4 r5 r6 r7 r8 : UInt64)
    (hval : FixedField9.toNat ⟨r0, r1, r2, r3, r4, r5, r6, r7, r8⟩ <
      modulus) : r8.toNat < 2 ^ 24 := by
  have htop : r8.toNat * 2 ^ 232 ≤
      FixedField9.toNat ⟨r0, r1, r2, r3, r4, r5, r6, r7, r8⟩ := by
    simp only [FixedField9.toNat]
    omega
  have hcap : modulus < 2 ^ 256 := by decide
  have hpow : (2 : Nat) ^ 24 * 2 ^ 232 = 2 ^ 256 := by decide
  omega

/-- Proof-level view of the candidate subtraction and its carry. -/
def canonTrace (r0 r1 r2 r3 r4 r5 r6 r7 r8 : UInt64) : Elem × UInt64 := Id.run do
  let u0 := r0 + 977
  let s0 := u0 &&& mask29
  let u1 := r1 + (8 : UInt64) + (u0 >>> (29 : UInt64))
  let s1 := u1 &&& mask29
  let u2 := r2 + (u1 >>> (29 : UInt64))
  let s2 := u2 &&& mask29
  let u3 := r3 + (u2 >>> (29 : UInt64))
  let s3 := u3 &&& mask29
  let u4 := r4 + (u3 >>> (29 : UInt64))
  let s4 := u4 &&& mask29
  let u5 := r5 + (u4 >>> (29 : UInt64))
  let s5 := u5 &&& mask29
  let u6 := r6 + (u5 >>> (29 : UInt64))
  let s6 := u6 &&& mask29
  let u7 := r7 + (u6 >>> (29 : UInt64))
  let s7 := u7 &&& mask29
  let u8 := r8 + (u7 >>> (29 : UInt64))
  let s8 := u8 &&& mask24
  return (⟨s0, s1, s2, s3, s4, s5, s6, s7, s8⟩, u8 >>> (24 : UInt64))

set_option maxRecDepth 2048 in
theorem canon_eq_trace (r0 r1 r2 r3 r4 r5 r6 r7 r8 : UInt64) :
    FixedField9.canon r0 r1 r2 r3 r4 r5 r6 r7 r8 =
      if (canonTrace r0 r1 r2 r3 r4 r5 r6 r7 r8).2 != 0 then
        (canonTrace r0 r1 r2 r3 r4 r5 r6 r7 r8).1
      else ⟨r0, r1, r2, r3, r4, r5, r6, r7, r8⟩ := by
  rfl

set_option maxRecDepth 2048 in
theorem canonTrace_value
    (r0 r1 r2 r3 r4 r5 r6 r7 r8 : UInt64)
    (h0 : r0.toNat < 2 ^ 29) (h1 : r1.toNat < 2 ^ 29)
    (h2 : r2.toNat < 2 ^ 29) (h3 : r3.toNat < 2 ^ 29)
    (h4 : r4.toNat < 2 ^ 29) (h5 : r5.toNat < 2 ^ 29)
    (h6 : r6.toNat < 2 ^ 29) (h7 : r7.toNat < 2 ^ 29)
    (h8 : r8.toNat < 2 ^ 25) :
    FixedField9.toNat (canonTrace r0 r1 r2 r3 r4 r5 r6 r7 r8).1 +
      2 ^ 256 * (canonTrace r0 r1 r2 r3 r4 r5 r6 r7 r8).2.toNat =
      FixedField9.toNat ⟨r0, r1, r2, r3, r4, r5, r6, r7, r8⟩ +
        2 ^ 32 + 977 := by
  have h := canonCandidateValue r0 r1 r2 r3 r4 r5 r6 r7 r8
    h0 h1 h2 h3 h4 h5 h6 h7 h8
  let u0 := r0 + 977
  let s0 := u0 &&& mask29
  let u1 := r1 + (8 : UInt64) + (u0 >>> (29 : UInt64))
  let s1 := u1 &&& mask29
  let u2 := r2 + (u1 >>> (29 : UInt64))
  let s2 := u2 &&& mask29
  let u3 := r3 + (u2 >>> (29 : UInt64))
  let s3 := u3 &&& mask29
  let u4 := r4 + (u3 >>> (29 : UInt64))
  let s4 := u4 &&& mask29
  let u5 := r5 + (u4 >>> (29 : UInt64))
  let s5 := u5 &&& mask29
  let u6 := r6 + (u5 >>> (29 : UInt64))
  let s6 := u6 &&& mask29
  let u7 := r7 + (u6 >>> (29 : UInt64))
  let s7 := u7 &&& mask29
  let u8 := r8 + (u7 >>> (29 : UInt64))
  let s8 := u8 &&& mask24
  change weightedWords [s0, s1, s2, s3, s4, s5, s6, s7, s8] +
      2 ^ 256 * (u8 >>> (24 : UInt64)).toNat =
      weightedWords [r0, r1, r2, r3, r4, r5, r6, r7, r8] + 2 ^ 32 + 977 at h
  change FixedField9.toNat ⟨s0, s1, s2, s3, s4, s5, s6, s7, s8⟩ +
      2 ^ 256 * (u8 >>> (24 : UInt64)).toNat =
      FixedField9.toNat ⟨r0, r1, r2, r3, r4, r5, r6, r7, r8⟩ + 2 ^ 32 + 977
  rw [toNat_eq_weightedWords9, toNat_eq_weightedWords9]
  exact h

theorem mask29_bound (x : UInt64) : (x &&& mask29).toNat < 2 ^ 29 := by
  rw [mask29_toNat]
  exact Nat.mod_lt _ (by decide)

theorem mask24_bound (x : UInt64) : (x &&& mask24).toNat < 2 ^ 24 := by
  rw [mask24_toNat]
  exact Nat.mod_lt _ (by decide)

theorem maskedElem_limbBounds (u0 u1 u2 u3 u4 u5 u6 u7 u8 : UInt64) :
    LimbBounds ⟨u0 &&& mask29, u1 &&& mask29, u2 &&& mask29,
      u3 &&& mask29, u4 &&& mask29, u5 &&& mask29,
      u6 &&& mask29, u7 &&& mask29, u8 &&& mask24⟩ :=
  ⟨mask29_bound u0, mask29_bound u1, mask29_bound u2,
    mask29_bound u3, mask29_bound u4, mask29_bound u5,
    mask29_bound u6, mask29_bound u7, mask24_bound u8⟩

set_option maxRecDepth 2048 in
theorem canonTrace_limbBounds
    (r0 r1 r2 r3 r4 r5 r6 r7 r8 : UInt64) :
    LimbBounds (canonTrace r0 r1 r2 r3 r4 r5 r6 r7 r8).1 := by
  exact maskedElem_limbBounds _ _ _ _ _ _ _ _ _

def Canonical (a : Elem) : Prop :=
  LimbBounds a ∧ FixedField9.toNat a < modulus

theorem toNat_lt_pow256 (a : Elem) (h : LimbBounds a) :
    FixedField9.toNat a < 2 ^ 256 := by
  rcases h with ⟨h0, h1, h2, h3, h4, h5, h6, h7, h8⟩
  have p29 : (2 : Nat) ^ 29 = 536870912 := by decide
  have p24 : (2 : Nat) ^ 24 = 16777216 := by decide
  rw [p29] at h0 h1 h2 h3 h4 h5 h6 h7
  rw [p24] at h8
  change
      a.l0.toNat * 1
      + a.l1.toNat * 536870912
      + a.l2.toNat * 288230376151711744
      + a.l3.toNat * 154742504910672534362390528
      + a.l4.toNat * 83076749736557242056487941267521536
      + a.l5.toNat * 44601490397061246283071436545296723011960832
      + a.l6.toNat * 23945242826029513411849172299223580994042798784118784
      + a.l7.toNat * 12855504354071922204335696738729300820177623950262342682411008
      + a.l8.toNat * 6901746346790563787434755862277025452451108972170386555162524223799296
      < 115792089237316195423570985008687907853269984665640564039457584007913129639936
  omega

theorem canon_sound
    (r0 r1 r2 r3 r4 r5 r6 r7 r8 : UInt64)
    (h0 : r0.toNat < 2 ^ 29) (h1 : r1.toNat < 2 ^ 29)
    (h2 : r2.toNat < 2 ^ 29) (h3 : r3.toNat < 2 ^ 29)
    (h4 : r4.toNat < 2 ^ 29) (h5 : r5.toNat < 2 ^ 29)
    (h6 : r6.toNat < 2 ^ 29) (h7 : r7.toNat < 2 ^ 29)
    (hinput : FixedField9.toNat ⟨r0, r1, r2, r3, r4, r5, r6, r7, r8⟩ <
      2 * modulus) :
    Canonical (FixedField9.canon r0 r1 r2 r3 r4 r5 r6 r7 r8) ∧
      FixedField9.toNat (FixedField9.canon r0 r1 r2 r3 r4 r5 r6 r7 r8) =
        FixedField9.toNat ⟨r0, r1, r2, r3, r4, r5, r6, r7, r8⟩ % modulus := by
  let raw : Elem := ⟨r0, r1, r2, r3, r4, r5, r6, r7, r8⟩
  let trace := canonTrace r0 r1 r2 r3 r4 r5 r6 r7 r8
  have h8 := topLimb_lt_pow25_of_value_lt_two_modulus
    r0 r1 r2 r3 r4 r5 r6 r7 r8 hinput
  have hvalue := canonTrace_value r0 r1 r2 r3 r4 r5 r6 r7 r8
    h0 h1 h2 h3 h4 h5 h6 h7 h8
  change FixedField9.toNat trace.1 + 2 ^ 256 * trace.2.toNat =
    FixedField9.toNat raw + 2 ^ 32 + 977 at hvalue
  have hl : LimbBounds trace.1 := canonTrace_limbBounds r0 r1 r2 r3 r4 r5 r6 r7 r8
  have hcandlt := toNat_lt_pow256 trace.1 hl
  have hdecision := canonDecisionSound (FixedField9.toNat raw)
    (FixedField9.toNat trace.1) trace.2.toNat hinput hcandlt (by omega)
  rw [canon_eq_trace]
  change Canonical (if trace.2 != 0 then trace.1 else raw) ∧
    FixedField9.toNat (if trace.2 != 0 then trace.1 else raw) =
      FixedField9.toNat raw % modulus
  by_cases hz : trace.2 = 0
  · have hnat : trace.2.toNat = 0 := by simp [hz]
    simp only [hnat, ne_eq, not_true_eq_false, ite_false] at hdecision
    have hr8 := topLimb_lt_pow24_of_value_lt_modulus
      r0 r1 r2 r3 r4 r5 r6 r7 r8 hdecision.2
    have hrbounds : LimbBounds raw :=
      ⟨h0, h1, h2, h3, h4, h5, h6, h7, hr8⟩
    simp [hz]
    exact ⟨⟨hrbounds, hdecision.2⟩, hdecision.1⟩
  · have hnat : trace.2.toNat ≠ 0 := by
      intro hzero
      apply hz
      apply UInt64.toNat_inj.mp
      simpa using hzero
    simp only [hnat, ne_eq, not_false_eq_true, ite_true] at hdecision
    simp [hz]
    exact ⟨⟨hl, hdecision.2⟩, hdecision.1⟩

set_option maxRecDepth 2048 in
/-- The last Solinas fold and the actual canonicalizer preserve any modular
value established for the preceding parallel-carry words. -/
theorem finalStageSound
    (u0 u1 u2 u3 u4 u5 u6 u7 u8 h8 : UInt64) (target : Nat)
    (hu0 : u0.toNat < 2 ^ 53) (hu1 : u1.toNat < 2 ^ 53)
    (hu2 : u2.toNat < 2 ^ 29 + 2 ^ 23)
    (hu3 : u3.toNat < 2 ^ 29 + 2 ^ 23)
    (hu4 : u4.toNat < 2 ^ 29 + 2 ^ 23)
    (hu5 : u5.toNat < 2 ^ 29 + 2 ^ 23)
    (hu6 : u6.toNat < 2 ^ 29 + 2 ^ 23)
    (hu7 : u7.toNat < 2 ^ 29 + 2 ^ 23)
    (hu8 : u8.toNat < 2 ^ 53) (hh8 : h8.toNat < 2 ^ 35)
    (hprev : (weightedWords [u0, u1, u2, u3, u4, u5, u6, u7, u8] +
      256 * 2 ^ (29 * 9) * h8.toNat) % modulus = target % modulus) :
    let carry := (h8 <<< (13 : UInt64)) + (u8 >>> (24 : UInt64))
    let v0 := u0 + carry * 977
    let v1 := u1 + (carry <<< (3 : UInt64)) + (v0 >>> 29)
    let v2 := u2 + (v1 >>> 29)
    let v3 := u3 + (v2 >>> 29)
    let v4 := u4 + (v3 >>> 29)
    let v5 := u5 + (v4 >>> 29)
    let v6 := u6 + (v5 >>> 29)
    let v7 := u7 + (v6 >>> 29)
    let v8 := (u8 &&& mask24) + (v7 >>> 29)
    Canonical (FixedField9.canon (v0 &&& mask29) (v1 &&& mask29)
      (v2 &&& mask29) (v3 &&& mask29) (v4 &&& mask29)
      (v5 &&& mask29) (v6 &&& mask29) (v7 &&& mask29) v8) ∧
    FixedField9.toNat (FixedField9.canon (v0 &&& mask29) (v1 &&& mask29)
      (v2 &&& mask29) (v3 &&& mask29) (v4 &&& mask29)
      (v5 &&& mask29) (v6 &&& mask29) (v7 &&& mask29) v8) =
      target % modulus := by
  let carry := (h8 <<< (13 : UInt64)) + (u8 >>> (24 : UInt64))
  let adjusted := [u0 + carry * (977 : UInt64),
    u1 + (carry <<< (3 : UInt64)), u2, u3, u4, u5, u6, u7]
  let chain := carryChain adjusted 0
  let v0 := u0 + carry * 977
  let v1 := u1 + (carry <<< (3 : UInt64)) + (v0 >>> 29)
  let v2 := u2 + (v1 >>> 29)
  let v3 := u3 + (v2 >>> 29)
  let v4 := u4 + (v3 >>> 29)
  let v5 := u5 + (v4 >>> 29)
  let v6 := u6 + (v5 >>> 29)
  let v7 := u7 + (v6 >>> 29)
  let v8 := (u8 &&& mask24) + (v7 >>> 29)
  have htrace := finalCarryChainTrace u0 u1 u2 u3 u4 u5 u6 u7 carry
  change chain = ([v0 &&& mask29, v1 &&& mask29, v2 &&& mask29,
    v3 &&& mask29, v4 &&& mask29, v5 &&& mask29,
    v6 &&& mask29, v7 &&& mask29], v7 >>> 29) at htrace
  have hcarry := highFoldCarryBound h8 u8 hh8 hu8
  change carry.toNat < 2 ^ 49 at hcarry
  have hbound := finalRawLtTwoModulus u0 u1 u2 u3 u4 u5 u6 u7 u8 carry
    hu0 hu1 hu2 hu3 hu4 hu5 hu6 hu7 hcarry
  change weightedWords (chain.1 ++ [(u8 &&& mask24) + chain.2]) <
    2 * modulus at hbound
  have hfold := finalFoldMod u0 u1 u2 u3 u4 u5 u6 u7 u8 h8
    hu0 hu1 (by omega) (by omega) (by omega) (by omega) (by omega)
    (by omega) hu8 hh8
  change weightedWords (chain.1 ++ [(u8 &&& mask24) + chain.2]) % modulus =
    (weightedWords [u0, u1, u2, u3, u4, u5, u6, u7, u8] +
      256 * 2 ^ (29 * 9) * h8.toNat) % modulus at hfold
  rw [htrace] at hbound hfold
  simp only [Prod.fst, Prod.snd] at hbound hfold
  change weightedWords [v0 &&& mask29, v1 &&& mask29,
    v2 &&& mask29, v3 &&& mask29, v4 &&& mask29,
    v5 &&& mask29, v6 &&& mask29, v7 &&& mask29, v8] <
    2 * modulus at hbound
  change weightedWords [v0 &&& mask29, v1 &&& mask29,
    v2 &&& mask29, v3 &&& mask29, v4 &&& mask29,
    v5 &&& mask29, v6 &&& mask29, v7 &&& mask29, v8] % modulus =
    (weightedWords [u0, u1, u2, u3, u4, u5, u6, u7, u8] +
      256 * 2 ^ (29 * 9) * h8.toNat) % modulus at hfold
  rw [← toNat_eq_weightedWords9] at hbound hfold
  have hc := canon_sound (v0 &&& mask29) (v1 &&& mask29)
    (v2 &&& mask29) (v3 &&& mask29) (v4 &&& mask29)
    (v5 &&& mask29) (v6 &&& mask29) (v7 &&& mask29) v8
    (mask29_bound v0) (mask29_bound v1) (mask29_bound v2)
    (mask29_bound v3) (mask29_bound v4) (mask29_bound v5)
    (mask29_bound v6) (mask29_bound v7) hbound
  simpa only [hfold, hprev] using hc

theorem limbBounds_ofNat (x : Nat) : LimbBounds (ofNat x) := by
  have hx : x % modulus < 2 ^ 256 :=
    Nat.lt_trans (Nat.mod_lt x (by decide)) (by decide)
  simp [LimbBounds, FixedField9.ofNat]
  omega

theorem toNat_ofNat (x : Nat) :
    FixedField9.toNat (ofNat x) = x % modulus := by
  have hx : x % modulus < 2 ^ 256 :=
    Nat.lt_trans (Nat.mod_lt x (by decide)) (by decide)
  simp [FixedField9.toNat, FixedField9.ofNat]
  omega

theorem canonical_ofNat (x : Nat) : Canonical (ofNat x) := by
  refine ⟨limbBounds_ofNat x, ?_⟩
  rw [toNat_ofNat]
  exact Nat.mod_lt x (by decide)

theorem model_reduce_value_bridge (d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16 : Nat)
    (hval_lt : SilverfireFieldBV.d17Val d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16 < 2 ^ 512) :
    let value := SilverfireFieldBV.d17Val d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16
    let out := SilverfireFieldBV.fe9SecpReduceD17 d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16
    FixedField9.toNat (ofNat value) = SilverfireFieldBV.fe9TupleVal out := by
  dsimp
  rw [toNat_ofNat, modulus_eq_model]
  exact (SilverfireFieldBV.fe9_secp_reduce_d17_sound d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16 hval_lt).2.2.symm

theorem toNat_injective_of_limbBounds (a b : Elem)
    (ha : LimbBounds a) (hb : LimbBounds b)
    (heq : FixedField9.toNat a = FixedField9.toNat b) : a = b := by
  cases a with
  | mk a0 a1 a2 a3 a4 a5 a6 a7 a8 =>
    cases b with
    | mk b0 b1 b2 b3 b4 b5 b6 b7 b8 =>
      simp only [LimbBounds] at ha hb
      rcases ha with ⟨ha0, ha1, ha2, ha3, ha4, ha5, ha6, ha7, ha8⟩
      rcases hb with ⟨hb0, hb1, hb2, hb3, hb4, hb5, hb6, hb7, hb8⟩
      simp only [FixedField9.toNat] at heq
      have h0 : a0.toNat = b0.toNat := by omega
      have h1 : a1.toNat = b1.toNat := by omega
      have h2 : a2.toNat = b2.toNat := by omega
      have h3 : a3.toNat = b3.toNat := by omega
      have h4 : a4.toNat = b4.toNat := by omega
      have h5 : a5.toNat = b5.toNat := by omega
      have h6 : a6.toNat = b6.toNat := by omega
      have h7 : a7.toNat = b7.toNat := by omega
      have h8 : a8.toNat = b8.toNat := by omega
      congr
      · exact UInt64.toNat_inj.mp h0
      · exact UInt64.toNat_inj.mp h1
      · exact UInt64.toNat_inj.mp h2
      · exact UInt64.toNat_inj.mp h3
      · exact UInt64.toNat_inj.mp h4
      · exact UInt64.toNat_inj.mp h5
      · exact UInt64.toNat_inj.mp h6
      · exact UInt64.toNat_inj.mp h7
      · exact UInt64.toNat_inj.mp h8

theorem ofNat_toNat (a : Elem) (ha : Canonical a) :
    ofNat (FixedField9.toNat a) = a := by
  apply toNat_injective_of_limbBounds
    (ofNat (FixedField9.toNat a)) a
    (limbBounds_ofNat (FixedField9.toNat a)) ha.1
  rw [toNat_ofNat, Nat.mod_eq_of_lt ha.2]

theorem elem_beq_iff_eq (a b : Elem) :
    (a == b) = true ↔ a = b := by
  simp

theorem beq_iff_toNat_eq (a b : Elem)
    (ha : LimbBounds a) (hb : LimbBounds b) :
    (a == b) = true ↔ FixedField9.toNat a = FixedField9.toNat b := by
  rw [elem_beq_iff_eq]
  constructor
  · intro hab
    rw [hab]
  · exact toNat_injective_of_limbBounds a b ha hb

theorem sub_limb0_exact (a b : UInt64)
    (ha : a.toNat < 2 ^ 29) (hb : b.toNat < 2 ^ 29) :
    (a + (0x40000000 : UInt64) - 1954 - b).toNat =
      a.toNat + 0x40000000 - 1954 - b.toNat := by
  simp [UInt64.toNat_sub, UInt64.toNat_add]
  omega

theorem sub_limb_exact (a b : UInt64) (radix correction : Nat)
    (ha : a.toNat < radix) (hb : b.toNat < radix)
    (hradix : radix ≤ 2 ^ 29) (hc : correction ≤ radix) :
    (a + UInt64.ofNat (2 * radix) - UInt64.ofNat correction - b).toNat =
      a.toNat + 2 * radix - correction - b.toNat := by
  simp [UInt64.toNat_sub, UInt64.toNat_add]
  omega

def subInputValue (a b : Elem) : Nat :=
  (a.l0 + (0x40000000 : UInt64) - 1954 - b.l0).toNat * 2 ^ 0 +
  (a.l1 + (0x40000000 : UInt64) - 18 - b.l1).toNat * 2 ^ 29 +
  (a.l2 + (0x40000000 : UInt64) - 2 - b.l2).toNat * 2 ^ 58 +
  (a.l3 + (0x40000000 : UInt64) - 2 - b.l3).toNat * 2 ^ 87 +
  (a.l4 + (0x40000000 : UInt64) - 2 - b.l4).toNat * 2 ^ 116 +
  (a.l5 + (0x40000000 : UInt64) - 2 - b.l5).toNat * 2 ^ 145 +
  (a.l6 + (0x40000000 : UInt64) - 2 - b.l6).toNat * 2 ^ 174 +
  (a.l7 + (0x40000000 : UInt64) - 2 - b.l7).toNat * 2 ^ 203 +
  (a.l8 + (0x2000000 : UInt64) - 2 - b.l8).toNat * 2 ^ 232

theorem subInputValue_exact (a b : Elem)
    (ha : LimbBounds a) (hb : LimbBounds b) :
    subInputValue a b = FixedField9.toNat a + 2 * modulus - FixedField9.toNat b := by
  rcases ha with ⟨ha0, ha1, ha2, ha3, ha4, ha5, ha6, ha7, ha8⟩
  rcases hb with ⟨hb0, hb1, hb2, hb3, hb4, hb5, hb6, hb7, hb8⟩
  have h0 : (a.l0 + (0x40000000 : UInt64) - 1954 - b.l0).toNat =
      a.l0.toNat + 0x40000000 - 1954 - b.l0.toNat := by
    exact sub_limb_exact a.l0 b.l0 0x20000000 1954 ha0 hb0
      (by decide) (by decide)
  have h1 : (a.l1 + (0x40000000 : UInt64) - 18 - b.l1).toNat =
      a.l1.toNat + 0x40000000 - 18 - b.l1.toNat := by
    exact sub_limb_exact a.l1 b.l1 0x20000000 18 ha1 hb1
      (by decide) (by decide)
  have h2 : (a.l2 + (0x40000000 : UInt64) - 2 - b.l2).toNat =
      a.l2.toNat + 0x40000000 - 2 - b.l2.toNat := by
    exact sub_limb_exact a.l2 b.l2 0x20000000 2 ha2 hb2
      (by decide) (by decide)
  have h3 : (a.l3 + (0x40000000 : UInt64) - 2 - b.l3).toNat =
      a.l3.toNat + 0x40000000 - 2 - b.l3.toNat := by
    exact sub_limb_exact a.l3 b.l3 0x20000000 2 ha3 hb3
      (by decide) (by decide)
  have h4 : (a.l4 + (0x40000000 : UInt64) - 2 - b.l4).toNat =
      a.l4.toNat + 0x40000000 - 2 - b.l4.toNat := by
    exact sub_limb_exact a.l4 b.l4 0x20000000 2 ha4 hb4
      (by decide) (by decide)
  have h5 : (a.l5 + (0x40000000 : UInt64) - 2 - b.l5).toNat =
      a.l5.toNat + 0x40000000 - 2 - b.l5.toNat := by
    exact sub_limb_exact a.l5 b.l5 0x20000000 2 ha5 hb5
      (by decide) (by decide)
  have h6 : (a.l6 + (0x40000000 : UInt64) - 2 - b.l6).toNat =
      a.l6.toNat + 0x40000000 - 2 - b.l6.toNat := by
    exact sub_limb_exact a.l6 b.l6 0x20000000 2 ha6 hb6
      (by decide) (by decide)
  have h7 : (a.l7 + (0x40000000 : UInt64) - 2 - b.l7).toNat =
      a.l7.toNat + 0x40000000 - 2 - b.l7.toNat := by
    exact sub_limb_exact a.l7 b.l7 0x20000000 2 ha7 hb7
      (by decide) (by decide)
  have h8 : (a.l8 + (0x2000000 : UInt64) - 2 - b.l8).toNat =
      a.l8.toNat + 0x2000000 - 2 - b.l8.toNat := by
    exact sub_limb_exact a.l8 b.l8 0x1000000 2 ha8 hb8
      (by decide) (by decide)
  simp only [subInputValue, FixedField9.toNat]
  rw [h0, h1, h2, h3, h4, h5, h6, h7, h8]
  unfold modulus
  omega

theorem subInputValue_lt_pow512 (a b : Elem)
    (ha : Canonical a) (hb : Canonical b) :
    subInputValue a b < 2 ^ 512 := by
  rw [subInputValue_exact a b ha.1 hb.1]
  have hp : modulus < 2 ^ 256 := by decide
  have hA : FixedField9.toNat a < modulus := ha.2
  have hB : FixedField9.toNat b < modulus := hb.2
  omega

def addInputValue (a b : Elem) : Nat :=
  (a.l0 + b.l0).toNat * 2 ^ 0 +
  (a.l1 + b.l1).toNat * 2 ^ 29 +
  (a.l2 + b.l2).toNat * 2 ^ 58 +
  (a.l3 + b.l3).toNat * 2 ^ 87 +
  (a.l4 + b.l4).toNat * 2 ^ 116 +
  (a.l5 + b.l5).toNat * 2 ^ 145 +
  (a.l6 + b.l6).toNat * 2 ^ 174 +
  (a.l7 + b.l7).toNat * 2 ^ 203 +
  (a.l8 + b.l8).toNat * 2 ^ 232

theorem addInputValue_exact (a b : Elem)
    (ha : LimbBounds a) (hb : LimbBounds b) :
    addInputValue a b = FixedField9.toNat a + FixedField9.toNat b := by
  rcases ha with ⟨ha0, ha1, ha2, ha3, ha4, ha5, ha6, ha7, ha8⟩
  rcases hb with ⟨hb0, hb1, hb2, hb3, hb4, hb5, hb6, hb7, hb8⟩
  have h0 : (a.l0 + b.l0).toNat =
      a.l0.toNat + b.l0.toNat := by
    rw [UInt64.toNat_add]
    exact Nat.mod_eq_of_lt (by omega)
  have h1 : (a.l1 + b.l1).toNat =
      a.l1.toNat + b.l1.toNat := by
    rw [UInt64.toNat_add]
    exact Nat.mod_eq_of_lt (by omega)
  have h2 : (a.l2 + b.l2).toNat =
      a.l2.toNat + b.l2.toNat := by
    rw [UInt64.toNat_add]
    exact Nat.mod_eq_of_lt (by omega)
  have h3 : (a.l3 + b.l3).toNat =
      a.l3.toNat + b.l3.toNat := by
    rw [UInt64.toNat_add]
    exact Nat.mod_eq_of_lt (by omega)
  have h4 : (a.l4 + b.l4).toNat =
      a.l4.toNat + b.l4.toNat := by
    rw [UInt64.toNat_add]
    exact Nat.mod_eq_of_lt (by omega)
  have h5 : (a.l5 + b.l5).toNat =
      a.l5.toNat + b.l5.toNat := by
    rw [UInt64.toNat_add]
    exact Nat.mod_eq_of_lt (by omega)
  have h6 : (a.l6 + b.l6).toNat =
      a.l6.toNat + b.l6.toNat := by
    rw [UInt64.toNat_add]
    exact Nat.mod_eq_of_lt (by omega)
  have h7 : (a.l7 + b.l7).toNat =
      a.l7.toNat + b.l7.toNat := by
    rw [UInt64.toNat_add]
    exact Nat.mod_eq_of_lt (by omega)
  have h8 : (a.l8 + b.l8).toNat =
      a.l8.toNat + b.l8.toNat := by
    rw [UInt64.toNat_add]
    exact Nat.mod_eq_of_lt (by omega)
  simp only [addInputValue, FixedField9.toNat]
  rw [h0, h1, h2, h3, h4, h5, h6, h7, h8]
  omega

theorem addInputValue_lt_pow512 (a b : Elem)
    (ha : Canonical a) (hb : Canonical b) :
    addInputValue a b < 2 ^ 512 := by
  rw [addInputValue_exact a b ha.1 hb.1]
  have hp : modulus < 2 ^ 256 := by decide
  have hA : FixedField9.toNat a < modulus := ha.2
  have hB : FixedField9.toNat b < modulus := hb.2
  omega

def subD17Val (a b : Elem) : Nat :=
  SilverfireFieldBV.d17Val
    (a.l0 + (0x40000000 : UInt64) - 1954 - b.l0).toNat (a.l1 + (0x40000000 : UInt64) - 18 - b.l1).toNat (a.l2 + (0x40000000 : UInt64) - 2 - b.l2).toNat
    (a.l3 + (0x40000000 : UInt64) - 2 - b.l3).toNat (a.l4 + (0x40000000 : UInt64) - 2 - b.l4).toNat (a.l5 + (0x40000000 : UInt64) - 2 - b.l5).toNat
    (a.l6 + (0x40000000 : UInt64) - 2 - b.l6).toNat (a.l7 + (0x40000000 : UInt64) - 2 - b.l7).toNat (a.l8 + (0x2000000 : UInt64) - 2 - b.l8).toNat
    0 0 0 0 0 0 0 0

theorem subD17Val_eq (a b : Elem) :
    subD17Val a b = subInputValue a b := by
  unfold subD17Val subInputValue SilverfireFieldBV.d17Val SilverfireFieldBV.B29
  omega

theorem subModelReductionSound (a b : Elem)
    (ha : Canonical a) (hb : Canonical b) :
    let out := SilverfireFieldBV.fe9SecpReduceD17
      (a.l0 + (0x40000000 : UInt64) - 1954 - b.l0).toNat (a.l1 + (0x40000000 : UInt64) - 18 - b.l1).toNat (a.l2 + (0x40000000 : UInt64) - 2 - b.l2).toNat
      (a.l3 + (0x40000000 : UInt64) - 2 - b.l3).toNat (a.l4 + (0x40000000 : UInt64) - 2 - b.l4).toNat (a.l5 + (0x40000000 : UInt64) - 2 - b.l5).toNat
      (a.l6 + (0x40000000 : UInt64) - 2 - b.l6).toNat (a.l7 + (0x40000000 : UInt64) - 2 - b.l7).toNat (a.l8 + (0x2000000 : UInt64) - 2 - b.l8).toNat
      0 0 0 0 0 0 0 0
    SilverfireFieldBV.fe9TupleVal out =
      (FixedField9.toNat a + modulus - FixedField9.toNat b) % modulus := by
  have hval : SilverfireFieldBV.d17Val (a.l0 + (0x40000000 : UInt64) - 1954 - b.l0).toNat (a.l1 + (0x40000000 : UInt64) - 18 - b.l1).toNat (a.l2 + (0x40000000 : UInt64) - 2 - b.l2).toNat (a.l3 + (0x40000000 : UInt64) - 2 - b.l3).toNat (a.l4 + (0x40000000 : UInt64) - 2 - b.l4).toNat (a.l5 + (0x40000000 : UInt64) - 2 - b.l5).toNat (a.l6 + (0x40000000 : UInt64) - 2 - b.l6).toNat (a.l7 + (0x40000000 : UInt64) - 2 - b.l7).toNat (a.l8 + (0x2000000 : UInt64) - 2 - b.l8).toNat 0 0 0 0 0 0 0 0 < 2 ^ 512 := by
    change subD17Val a b < 2 ^ 512
    rw [subD17Val_eq]
    exact subInputValue_lt_pow512 a b ha hb
  have hs := SilverfireFieldBV.fe9_secp_reduce_d17_sound
    (a.l0 + (0x40000000 : UInt64) - 1954 - b.l0).toNat (a.l1 + (0x40000000 : UInt64) - 18 - b.l1).toNat (a.l2 + (0x40000000 : UInt64) - 2 - b.l2).toNat
    (a.l3 + (0x40000000 : UInt64) - 2 - b.l3).toNat (a.l4 + (0x40000000 : UInt64) - 2 - b.l4).toNat (a.l5 + (0x40000000 : UInt64) - 2 - b.l5).toNat
    (a.l6 + (0x40000000 : UInt64) - 2 - b.l6).toNat (a.l7 + (0x40000000 : UInt64) - 2 - b.l7).toNat (a.l8 + (0x2000000 : UInt64) - 2 - b.l8).toNat
    0 0 0 0 0 0 0 0 hval
  dsimp at hs ⊢
  rw [hs.2.2]
  change subD17Val a b % SilverfireFieldBV.p_k1 =
    (FixedField9.toNat a + modulus - FixedField9.toNat b) % modulus
  rw [subD17Val_eq, subInputValue_exact a b ha.1 hb.1,
    ← modulus_eq_model]
  have hrewrite : FixedField9.toNat a + 2 * modulus - FixedField9.toNat b =
      (FixedField9.toNat a + modulus - FixedField9.toNat b) + modulus := by
    have hbnd : FixedField9.toNat b < modulus := hb.2
    omega
  rw [hrewrite]
  simp

def addD17Val (a b : Elem) : Nat :=
  SilverfireFieldBV.d17Val
    (a.l0 + b.l0).toNat (a.l1 + b.l1).toNat (a.l2 + b.l2).toNat
    (a.l3 + b.l3).toNat (a.l4 + b.l4).toNat (a.l5 + b.l5).toNat
    (a.l6 + b.l6).toNat (a.l7 + b.l7).toNat (a.l8 + b.l8).toNat
    0 0 0 0 0 0 0 0

theorem addD17Val_eq (a b : Elem) :
    addD17Val a b = addInputValue a b := by
  unfold addD17Val addInputValue SilverfireFieldBV.d17Val SilverfireFieldBV.B29
  omega

theorem addModelReductionSound (a b : Elem)
    (ha : Canonical a) (hb : Canonical b) :
    let out := SilverfireFieldBV.fe9SecpReduceD17
      (a.l0 + b.l0).toNat (a.l1 + b.l1).toNat (a.l2 + b.l2).toNat
      (a.l3 + b.l3).toNat (a.l4 + b.l4).toNat (a.l5 + b.l5).toNat
      (a.l6 + b.l6).toNat (a.l7 + b.l7).toNat (a.l8 + b.l8).toNat
      0 0 0 0 0 0 0 0
    SilverfireFieldBV.fe9TupleVal out =
      (FixedField9.toNat a + FixedField9.toNat b) % modulus := by
  have hval : SilverfireFieldBV.d17Val (a.l0 + b.l0).toNat (a.l1 + b.l1).toNat (a.l2 + b.l2).toNat (a.l3 + b.l3).toNat (a.l4 + b.l4).toNat (a.l5 + b.l5).toNat (a.l6 + b.l6).toNat (a.l7 + b.l7).toNat (a.l8 + b.l8).toNat 0 0 0 0 0 0 0 0 < 2 ^ 512 := by
    change addD17Val a b < 2 ^ 512
    rw [addD17Val_eq]
    exact addInputValue_lt_pow512 a b ha hb
  have hs := SilverfireFieldBV.fe9_secp_reduce_d17_sound
    (a.l0 + b.l0).toNat (a.l1 + b.l1).toNat (a.l2 + b.l2).toNat
    (a.l3 + b.l3).toNat (a.l4 + b.l4).toNat (a.l5 + b.l5).toNat
    (a.l6 + b.l6).toNat (a.l7 + b.l7).toNat (a.l8 + b.l8).toNat
    0 0 0 0 0 0 0 0 hval
  dsimp at hs ⊢
  rw [hs.2.2]
  change addD17Val a b % SilverfireFieldBV.p_k1 =
    (FixedField9.toNat a + FixedField9.toNat b) % modulus
  rw [addD17Val_eq, addInputValue_exact a b ha.1 hb.1, ← modulus_eq_model]

theorem nineProducts_lt_u64 (a0 a1 a2 a3 a4 a5 a6 a7 a8 b0 b1 b2 b3 b4 b5 b6 b7 b8 : Nat)
    (ha0 : a0 < 2 ^ 29)
    (ha1 : a1 < 2 ^ 29)
    (ha2 : a2 < 2 ^ 29)
    (ha3 : a3 < 2 ^ 29)
    (ha4 : a4 < 2 ^ 29)
    (ha5 : a5 < 2 ^ 29)
    (ha6 : a6 < 2 ^ 29)
    (ha7 : a7 < 2 ^ 29)
    (ha8 : a8 < 2 ^ 29)
    (hb0 : b0 < 2 ^ 29)
    (hb1 : b1 < 2 ^ 29)
    (hb2 : b2 < 2 ^ 29)
    (hb3 : b3 < 2 ^ 29)
    (hb4 : b4 < 2 ^ 29)
    (hb5 : b5 < 2 ^ 29)
    (hb6 : b6 < 2 ^ 29)
    (hb7 : b7 < 2 ^ 29)
    (hb8 : b8 < 2 ^ 29) :
    a0 * b0 +
      a1 * b1 +
      a2 * b2 +
      a3 * b3 +
      a4 * b4 +
      a5 * b5 +
      a6 * b6 +
      a7 * b7 +
      a8 * b8 < 2 ^ 64 := by
  have h := SilverfireFieldBV.secp256k1_fe9_mul_no_u64_overflow
    a0 a1 a2 a3 a4 a5 a6 a7 a8 b8 b7 b6 b5 b4 b3 b2 b1 b0
    (by omega) (by omega) (by omega) (by omega) (by omega) (by omega)
    (by omega) (by omega) (by omega) (by omega) (by omega) (by omega)
    (by omega) (by omega) (by omega) (by omega) (by omega) (by omega)
  exact h.2.2

/-- The peak schoolbook column of the actual `UInt64` multiplication has
exactly the value of its mathematical nine-product sum: no intermediate
addition or multiplication wraps. -/
theorem mul_d8_exact (a b : Elem)
    (ha : LimbBounds a) (hb : LimbBounds b) :
    (a.l0 * b.l8 + a.l1 * b.l7 + a.l2 * b.l6 + a.l3 * b.l5 +
      a.l4 * b.l4 + a.l5 * b.l3 + a.l6 * b.l2 + a.l7 * b.l1 +
      a.l8 * b.l0).toNat =
    a.l0.toNat * b.l8.toNat + a.l1.toNat * b.l7.toNat +
      a.l2.toNat * b.l6.toNat + a.l3.toNat * b.l5.toNat +
      a.l4.toNat * b.l4.toNat + a.l5.toNat * b.l3.toNat +
      a.l6.toNat * b.l2.toNat + a.l7.toNat * b.l1.toNat +
      a.l8.toNat * b.l0.toNat := by
  rcases ha with ⟨ha0, ha1, ha2, ha3, ha4, ha5, ha6, ha7, ha8⟩
  rcases hb with ⟨hb0, hb1, hb2, hb3, hb4, hb5, hb6, hb7, hb8⟩
  have hfull := nineProducts_lt_u64
    a.l0.toNat a.l1.toNat a.l2.toNat a.l3.toNat a.l4.toNat
    a.l5.toNat a.l6.toNat a.l7.toNat a.l8.toNat
    b.l8.toNat b.l7.toNat b.l6.toNat b.l5.toNat b.l4.toNat
    b.l3.toNat b.l2.toNat b.l1.toNat b.l0.toNat
    ha0 ha1 ha2 ha3 ha4 ha5 ha6 ha7 (by omega)
    (by omega) hb7 hb6 hb5 hb4 hb3 hb2 hb1 hb0
  simp only [UInt64.toNat_add, UInt64.toNat_mul]
  omega

/-- A reusable no-wrap lemma for any sequence of `UInt64` product additions.
The full mathematical sum bounds every intermediate prefix. -/
def productsNat (xs : List (UInt64 × UInt64)) : Nat :=
  (xs.map fun p => p.1.toNat * p.2.toNat).sum

def productsWord (xs : List (UInt64 × UInt64)) : UInt64 :=
  xs.foldl (fun acc p => acc + p.1 * p.2) 0

private theorem productsWord_exact_aux
    (xs : List (UInt64 × UInt64)) (acc : UInt64)
    (h : acc.toNat + productsNat xs < 2 ^ 64) :
    (xs.foldl (fun sum p => sum + p.1 * p.2) acc).toNat =
      acc.toNat + productsNat xs := by
  induction xs generalizing acc with
  | nil => simp [productsNat]
  | cons p ps ih =>
      have hsum : acc.toNat +
          p.1.toNat * p.2.toNat + productsNat ps < 2 ^ 64 := by
        simpa [productsNat, Nat.add_assoc] using h
      have hmul : (p.1 * p.2).toNat = p.1.toNat * p.2.toNat := by
        rw [UInt64.toNat_mul]
        exact Nat.mod_eq_of_lt (by omega)
      have hadd : (acc + p.1 * p.2).toNat =
          acc.toNat + p.1.toNat * p.2.toNat := by
        rw [UInt64.toNat_add, hmul]
        exact Nat.mod_eq_of_lt (by omega)
      have htail : (acc + p.1 * p.2).toNat + productsNat ps < 2 ^ 64 := by
        rw [hadd]
        exact hsum
      calc
        ((p :: ps).foldl (fun sum pair => sum + pair.1 * pair.2) acc).toNat =
            (ps.foldl (fun sum pair => sum + pair.1 * pair.2)
              (acc + p.1 * p.2)).toNat := rfl
        _ = (acc + p.1 * p.2).toNat + productsNat ps := ih _ htail
        _ = acc.toNat + productsNat (p :: ps) := by
          rw [hadd]
          simp [productsNat]
          omega

theorem productsWord_exact (xs : List (UInt64 × UInt64))
    (h : productsNat xs < 2 ^ 64) :
    (productsWord xs).toNat = productsNat xs := by
  have h0 : (0 : UInt64).toNat + productsNat xs < 2 ^ 64 := by simpa using h
  simpa [productsWord] using productsWord_exact_aux xs 0 h0

/-- Every schoolbook column has at most nine bounded limb products, so the
generic no-wrap lemma applies uniformly to all 17 columns. -/
theorem productsNat_lt_pow62_of_length
    (xs : List (UInt64 × UInt64))
    (hlen : xs.length ≤ 9)
    (hlimbs : ∀ p ∈ xs, p.1.toNat < 2 ^ 29 ∧ p.2.toNat < 2 ^ 29) :
    productsNat xs < 2 ^ 62 := by
  let C : Nat := (2 ^ 29 - 1) * (2 ^ 29 - 1)
  have hsum : ∀ ys : List (UInt64 × UInt64),
      (∀ p ∈ ys, p.1.toNat < 2 ^ 29 ∧ p.2.toNat < 2 ^ 29) →
      productsNat ys ≤ ys.length * C := by
    intro ys
    induction ys with
    | nil => simp [productsNat]
    | cons p ps ih =>
        intro hb
        have hp : p.1.toNat < 2 ^ 29 ∧ p.2.toNat < 2 ^ 29 :=
          hb p (List.mem_cons_self ..)
        have htail : productsNat ps ≤ ps.length * C :=
          ih (by intro q hq; exact hb q (List.mem_cons_of_mem p hq))
        have hp1 : p.1.toNat ≤ 2 ^ 29 - 1 := by omega
        have hp2 : p.2.toNat ≤ 2 ^ 29 - 1 := by omega
        have hmul : p.1.toNat * p.2.toNat ≤ C :=
          Nat.mul_le_mul hp1 hp2
        simp only [productsNat, List.map_cons, List.sum_cons,
          List.length_cons] at *
        omega
  have hbound := hsum xs hlimbs
  have hconst : 9 * C < 2 ^ 62 := by decide
  omega


/-- The 17 schoolbook columns, listed in the same operand order as
`FixedField9.mul`. -/
def mulPairs (a b : Elem) : Nat → List (UInt64 × UInt64)
  | 0 => [(a.l0, b.l0)]
  | 1 => [(a.l0, b.l1), (a.l1, b.l0)]
  | 2 => [(a.l0, b.l2), (a.l1, b.l1), (a.l2, b.l0)]
  | 3 => [(a.l0, b.l3), (a.l1, b.l2), (a.l2, b.l1), (a.l3, b.l0)]
  | 4 => [(a.l0, b.l4), (a.l1, b.l3), (a.l2, b.l2), (a.l3, b.l1), (a.l4, b.l0)]
  | 5 => [(a.l0, b.l5), (a.l1, b.l4), (a.l2, b.l3), (a.l3, b.l2), (a.l4, b.l1), (a.l5, b.l0)]
  | 6 => [(a.l0, b.l6), (a.l1, b.l5), (a.l2, b.l4), (a.l3, b.l3), (a.l4, b.l2), (a.l5, b.l1), (a.l6, b.l0)]
  | 7 => [(a.l0, b.l7), (a.l1, b.l6), (a.l2, b.l5), (a.l3, b.l4), (a.l4, b.l3), (a.l5, b.l2), (a.l6, b.l1), (a.l7, b.l0)]
  | 8 => [(a.l0, b.l8), (a.l1, b.l7), (a.l2, b.l6), (a.l3, b.l5), (a.l4, b.l4), (a.l5, b.l3), (a.l6, b.l2), (a.l7, b.l1), (a.l8, b.l0)]
  | 9 => [(a.l1, b.l8), (a.l2, b.l7), (a.l3, b.l6), (a.l4, b.l5), (a.l5, b.l4), (a.l6, b.l3), (a.l7, b.l2), (a.l8, b.l1)]
  | 10 => [(a.l2, b.l8), (a.l3, b.l7), (a.l4, b.l6), (a.l5, b.l5), (a.l6, b.l4), (a.l7, b.l3), (a.l8, b.l2)]
  | 11 => [(a.l3, b.l8), (a.l4, b.l7), (a.l5, b.l6), (a.l6, b.l5), (a.l7, b.l4), (a.l8, b.l3)]
  | 12 => [(a.l4, b.l8), (a.l5, b.l7), (a.l6, b.l6), (a.l7, b.l5), (a.l8, b.l4)]
  | 13 => [(a.l5, b.l8), (a.l6, b.l7), (a.l7, b.l6), (a.l8, b.l5)]
  | 14 => [(a.l6, b.l8), (a.l7, b.l7), (a.l8, b.l6)]
  | 15 => [(a.l7, b.l8), (a.l8, b.l7)]
  | 16 => [(a.l8, b.l8)]
  | _ => []

theorem mul_d8_eq_productsWord (a b : Elem) :
    a.l0 * b.l8 + a.l1 * b.l7 + a.l2 * b.l6 + a.l3 * b.l5 +
      a.l4 * b.l4 + a.l5 * b.l3 + a.l6 * b.l2 + a.l7 * b.l1 +
      a.l8 * b.l0 = productsWord (mulPairs a b 8) := by
  simp [mulPairs, productsWord]


theorem mulPairs_bounded (a b : Elem)
    (ha : LimbBounds a) (hb : LimbBounds b)
    (i : Nat) (hi : i ≤ 16) :
    (mulPairs a b i).length ≤ 9 ∧
      (∀ pair ∈ mulPairs a b i,
        pair.1.toNat < 2 ^ 29 ∧ pair.2.toNat < 2 ^ 29) := by
  rcases ha with ⟨ha0, ha1, ha2, ha3, ha4, ha5, ha6, ha7, ha8⟩
  rcases hb with ⟨hb0, hb1, hb2, hb3, hb4, hb5, hb6, hb7, hb8⟩
  have ha8' : a.l8.toNat < 2 ^ 29 := by omega
  have hb8' : b.l8.toNat < 2 ^ 29 := by omega
  have hcases : i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 ∨ i = 4 ∨ i = 5 ∨ i = 6 ∨ i = 7 ∨ i = 8 ∨ i = 9 ∨ i = 10 ∨ i = 11 ∨ i = 12 ∨ i = 13 ∨ i = 14 ∨ i = 15 ∨ i = 16 := by omega
  rcases hcases with h0 | h1 | h2 | h3 | h4 | h5 | h6 | h7 | h8 | h9 | h10 | h11 | h12 | h13 | h14 | h15 | h16
  all_goals subst i
  all_goals simp [mulPairs] <;> omega

theorem mulColumn_exact (a b : Elem)
    (ha : LimbBounds a) (hb : LimbBounds b)
    (i : Nat) (hi : i ≤ 16) :
    (productsWord (mulPairs a b i)).toNat = productsNat (mulPairs a b i) := by
  obtain ⟨hlen, hlimbs⟩ := mulPairs_bounded a b ha hb i hi
  apply productsWord_exact
  have := productsNat_lt_pow62_of_length _ hlen hlimbs
  omega

theorem mulColumn_lt_pow62 (a b : Elem)
    (ha : LimbBounds a) (hb : LimbBounds b)
    (i : Nat) (hi : i ≤ 16) :
    (productsWord (mulPairs a b i)).toNat < 2 ^ 62 := by
  rw [mulColumn_exact a b ha hb i hi]
  obtain ⟨hlen, hlimbs⟩ := mulPairs_bounded a b ha hb i hi
  exact productsNat_lt_pow62_of_length _ hlen hlimbs


/-- The executable multiplication feeds exactly these 17 bounded word columns
into the existing reduction routine. -/
theorem mul_eq_reduce_columns (a b : Elem) :
    FixedField9.mul a b = FixedField9.reduce
      (productsWord (mulPairs a b 0))
      (productsWord (mulPairs a b 1))
      (productsWord (mulPairs a b 2))
      (productsWord (mulPairs a b 3))
      (productsWord (mulPairs a b 4))
      (productsWord (mulPairs a b 5))
      (productsWord (mulPairs a b 6))
      (productsWord (mulPairs a b 7))
      (productsWord (mulPairs a b 8))
      (productsWord (mulPairs a b 9))
      (productsWord (mulPairs a b 10))
      (productsWord (mulPairs a b 11))
      (productsWord (mulPairs a b 12))
      (productsWord (mulPairs a b 13))
      (productsWord (mulPairs a b 14))
      (productsWord (mulPairs a b 15))
      (productsWord (mulPairs a b 16)) := by
  simp [FixedField9.mul, mulPairs, productsWord]


/-- Weighted value of the 17 mathematical schoolbook columns. -/
def mulInputValue (a b : Elem) : Nat :=
  SilverfireFieldBV.d17Val
    (productsNat (mulPairs a b 0))
    (productsNat (mulPairs a b 1))
    (productsNat (mulPairs a b 2))
    (productsNat (mulPairs a b 3))
    (productsNat (mulPairs a b 4))
    (productsNat (mulPairs a b 5))
    (productsNat (mulPairs a b 6))
    (productsNat (mulPairs a b 7))
    (productsNat (mulPairs a b 8))
    (productsNat (mulPairs a b 9))
    (productsNat (mulPairs a b 10))
    (productsNat (mulPairs a b 11))
    (productsNat (mulPairs a b 12))
    (productsNat (mulPairs a b 13))
    (productsNat (mulPairs a b 14))
    (productsNat (mulPairs a b 15))
    (productsNat (mulPairs a b 16))

/-- The complete nine-by-nine convolution denotes ordinary integer
multiplication before reduction. -/
theorem mulInputValue_exact (a b : Elem) :
    mulInputValue a b = FixedField9.toNat a * FixedField9.toNat b := by
  simp only [mulInputValue, productsNat, mulPairs,
    List.map_cons, List.map_nil, List.sum_cons, List.sum_nil,
    SilverfireFieldBV.d17Val, SilverfireFieldBV.B29,
    FixedField9.toNat]
  ring


/-- Weighted value of the 17 actual `UInt64` schoolbook columns. -/
def mulWordInputValue (a b : Elem) : Nat :=
  SilverfireFieldBV.d17Val
    (productsWord (mulPairs a b 0)).toNat
    (productsWord (mulPairs a b 1)).toNat
    (productsWord (mulPairs a b 2)).toNat
    (productsWord (mulPairs a b 3)).toNat
    (productsWord (mulPairs a b 4)).toNat
    (productsWord (mulPairs a b 5)).toNat
    (productsWord (mulPairs a b 6)).toNat
    (productsWord (mulPairs a b 7)).toNat
    (productsWord (mulPairs a b 8)).toNat
    (productsWord (mulPairs a b 9)).toNat
    (productsWord (mulPairs a b 10)).toNat
    (productsWord (mulPairs a b 11)).toNat
    (productsWord (mulPairs a b 12)).toNat
    (productsWord (mulPairs a b 13)).toNat
    (productsWord (mulPairs a b 14)).toNat
    (productsWord (mulPairs a b 15)).toNat
    (productsWord (mulPairs a b 16)).toNat

theorem mulWordInputValue_exact (a b : Elem)
    (ha : LimbBounds a) (hb : LimbBounds b) :
    mulWordInputValue a b = FixedField9.toNat a * FixedField9.toNat b := by
  have hcolumns : mulWordInputValue a b = mulInputValue a b := by
    unfold mulWordInputValue mulInputValue
    rw [mulColumn_exact a b ha hb 0 (by decide)]
    rw [mulColumn_exact a b ha hb 1 (by decide)]
    rw [mulColumn_exact a b ha hb 2 (by decide)]
    rw [mulColumn_exact a b ha hb 3 (by decide)]
    rw [mulColumn_exact a b ha hb 4 (by decide)]
    rw [mulColumn_exact a b ha hb 5 (by decide)]
    rw [mulColumn_exact a b ha hb 6 (by decide)]
    rw [mulColumn_exact a b ha hb 7 (by decide)]
    rw [mulColumn_exact a b ha hb 8 (by decide)]
    rw [mulColumn_exact a b ha hb 9 (by decide)]
    rw [mulColumn_exact a b ha hb 10 (by decide)]
    rw [mulColumn_exact a b ha hb 11 (by decide)]
    rw [mulColumn_exact a b ha hb 12 (by decide)]
    rw [mulColumn_exact a b ha hb 13 (by decide)]
    rw [mulColumn_exact a b ha hb 14 (by decide)]
    rw [mulColumn_exact a b ha hb 15 (by decide)]
    rw [mulColumn_exact a b ha hb 16 (by decide)]
  rw [hcolumns, mulInputValue_exact]

theorem mulWordInputValue_lt_pow512 (a b : Elem)
    (ha : LimbBounds a) (hb : LimbBounds b) :
    mulWordInputValue a b < 2 ^ 512 := by
  rw [mulWordInputValue_exact a b ha hb]
  have hA : FixedField9.toNat a ≤ 2 ^ 256 - 1 := by
    have := toNat_lt_pow256 a ha
    omega
  have hB : FixedField9.toNat b ≤ 2 ^ 256 - 1 := by
    have := toNat_lt_pow256 b hb
    omega
  have hmul := Nat.mul_le_mul hA hB
  have hmax : (2 ^ 256 - 1) * (2 ^ 256 - 1) < 2 ^ 512 := by
    have hM : 0 < (2 : Nat) ^ 256 := by decide
    have hM1 : 0 < (2 : Nat) ^ 256 - 1 := by decide
    have hlt : (2 : Nat) ^ 256 - 1 < 2 ^ 256 := by omega
    have hleft := Nat.mul_lt_mul_of_pos_right hlt hM1
    have hright := Nat.mul_lt_mul_of_pos_left hlt hM
    have hpow : (2 : Nat) ^ 256 * 2 ^ 256 = 2 ^ 512 := by
      rw [← pow_add]
    rw [← hpow]
    exact lt_trans hleft hright
  omega


/-- The existing mathematical reduction model yields the correct product for
the exact 17 word columns computed by `FixedField9.mul`. The remaining
refinement obligation is to connect the actual `FixedField9.reduce` output
to this model. -/
theorem mulModelReductionSound (a b : Elem)
    (ha : LimbBounds a) (hb : LimbBounds b) :
    let out := SilverfireFieldBV.fe9SecpReduceD17
      (productsWord (mulPairs a b 0)).toNat
      (productsWord (mulPairs a b 1)).toNat
      (productsWord (mulPairs a b 2)).toNat
      (productsWord (mulPairs a b 3)).toNat
      (productsWord (mulPairs a b 4)).toNat
      (productsWord (mulPairs a b 5)).toNat
      (productsWord (mulPairs a b 6)).toNat
      (productsWord (mulPairs a b 7)).toNat
      (productsWord (mulPairs a b 8)).toNat
      (productsWord (mulPairs a b 9)).toNat
      (productsWord (mulPairs a b 10)).toNat
      (productsWord (mulPairs a b 11)).toNat
      (productsWord (mulPairs a b 12)).toNat
      (productsWord (mulPairs a b 13)).toNat
      (productsWord (mulPairs a b 14)).toNat
      (productsWord (mulPairs a b 15)).toNat
      (productsWord (mulPairs a b 16)).toNat
    SilverfireFieldBV.fe9TupleVal out =
      (FixedField9.toNat a * FixedField9.toNat b) % modulus := by
  have hval : SilverfireFieldBV.d17Val
    (productsWord (mulPairs a b 0)).toNat
    (productsWord (mulPairs a b 1)).toNat
    (productsWord (mulPairs a b 2)).toNat
    (productsWord (mulPairs a b 3)).toNat
    (productsWord (mulPairs a b 4)).toNat
    (productsWord (mulPairs a b 5)).toNat
    (productsWord (mulPairs a b 6)).toNat
    (productsWord (mulPairs a b 7)).toNat
    (productsWord (mulPairs a b 8)).toNat
    (productsWord (mulPairs a b 9)).toNat
    (productsWord (mulPairs a b 10)).toNat
    (productsWord (mulPairs a b 11)).toNat
    (productsWord (mulPairs a b 12)).toNat
    (productsWord (mulPairs a b 13)).toNat
    (productsWord (mulPairs a b 14)).toNat
    (productsWord (mulPairs a b 15)).toNat
    (productsWord (mulPairs a b 16)).toNat < 2 ^ 512 := by
    change mulWordInputValue a b < 2 ^ 512
    exact mulWordInputValue_lt_pow512 a b ha hb
  have hs := SilverfireFieldBV.fe9_secp_reduce_d17_sound
    (productsWord (mulPairs a b 0)).toNat
    (productsWord (mulPairs a b 1)).toNat
    (productsWord (mulPairs a b 2)).toNat
    (productsWord (mulPairs a b 3)).toNat
    (productsWord (mulPairs a b 4)).toNat
    (productsWord (mulPairs a b 5)).toNat
    (productsWord (mulPairs a b 6)).toNat
    (productsWord (mulPairs a b 7)).toNat
    (productsWord (mulPairs a b 8)).toNat
    (productsWord (mulPairs a b 9)).toNat
    (productsWord (mulPairs a b 10)).toNat
    (productsWord (mulPairs a b 11)).toNat
    (productsWord (mulPairs a b 12)).toNat
    (productsWord (mulPairs a b 13)).toNat
    (productsWord (mulPairs a b 14)).toNat
    (productsWord (mulPairs a b 15)).toNat
    (productsWord (mulPairs a b 16)).toNat hval
  dsimp at hs ⊢
  rw [hs.2.2]
  change mulWordInputValue a b % SilverfireFieldBV.p_k1 =
    (FixedField9.toNat a * FixedField9.toNat b) % modulus
  rw [mulWordInputValue_exact a b ha hb, ← modulus_eq_model]


/-- The final fold and canonicalizer, on the nine words produced upstream. -/
def finalFromWords (us : List UInt64) (h8 : UInt64) : Elem :=
  match us with
  | [u0, u1, u2, u3, u4, u5, u6, u7, u8] =>
    let carry := (h8 <<< 13) + (u8 >>> 24)
    let v0 := u0 + carry * 977
    let v1 := u1 + (carry <<< 3) + (v0 >>> 29)
    let v2 := u2 + (v1 >>> 29)
    let v3 := u3 + (v2 >>> 29)
    let v4 := u4 + (v3 >>> 29)
    let v5 := u5 + (v4 >>> 29)
    let v6 := u6 + (v5 >>> 29)
    let v7 := u7 + (v6 >>> 29)
    let v8 := (u8 &&& mask24) + (v7 >>> 29)
    FixedField9.canon (v0 &&& mask29) (v1 &&& mask29) (v2 &&& mask29)
      (v3 &&& mask29) (v4 &&& mask29) (v5 &&& mask29)
      (v6 &&& mask29) (v7 &&& mask29) v8
  | _ => ofNat 0

/-- The unrolled reducer expressed through the proved carry and fold stages. -/
def stagedReduce
    (d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16 : UInt64) : Elem :=
  let lo := carryChain [d0, d1, d2, d3, d4, d5, d6, d7, d8] 0
  let hi := carryChain [d10, d11, d12, d13, d14, d15, d16] (d9 >>> 29)
  let hs := (((d9 &&& mask29) + lo.2) :: hi.1) ++ [hi.2]
  let ps := List.zip lo.1 hs
  let stage := stage2Chain ps 0
  let us := parallelCarry stage.1 0
  finalFromWords us stage.2

set_option maxRecDepth 2048 in
theorem reduce_eq_staged
    (d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16 : UInt64) :
    FixedField9.reduce d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16 =
      stagedReduce d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16 := by
  simp [stagedReduce, finalFromWords, FixedField9.reduce, carryChain,
    stage2Chain, parallelCarry]

private theorem nineWordsOfLength (xs : List UInt64) (hlen : xs.length = 9) :
    ∃ a b c d e f g h i : UInt64, xs = [a, b, c, d, e, f, g, h, i] := by
  cases xs with
  | nil => simp at hlen
  | cons a xs =>
    cases xs with
    | nil => simp at hlen
    | cons b xs =>
      cases xs with
      | nil => simp at hlen
      | cons c xs =>
        cases xs with
        | nil => simp at hlen
        | cons d xs =>
          cases xs with
          | nil => simp at hlen
          | cons e xs =>
            cases xs with
            | nil => simp at hlen
            | cons f xs =>
              cases xs with
              | nil => simp at hlen
              | cons g xs =>
                cases xs with
                | nil => simp at hlen
                | cons h xs =>
                  cases xs with
                  | nil => simp at hlen
                  | cons i xs =>
                    cases xs with
                    | nil => exact ⟨a, b, c, d, e, f, g, h, i, rfl⟩
                    | cons j xs => simp at hlen

set_option maxRecDepth 2048 in
theorem stagedReduce_sound
    (d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16 : UInt64)
    (h0 : d0.toNat < 2 ^ 62) (h1 : d1.toNat < 2 ^ 62)
    (h2 : d2.toNat < 2 ^ 62) (h3 : d3.toNat < 2 ^ 62)
    (h4 : d4.toNat < 2 ^ 62) (h5 : d5.toNat < 2 ^ 62)
    (h6 : d6.toNat < 2 ^ 62) (h7 : d7.toNat < 2 ^ 62)
    (h8 : d8.toNat < 2 ^ 62) (h9 : d9.toNat < 2 ^ 62)
    (h10 : d10.toNat < 2 ^ 62) (h11 : d11.toNat < 2 ^ 62)
    (h12 : d12.toNat < 2 ^ 62) (h13 : d13.toNat < 2 ^ 62)
    (h14 : d14.toNat < 2 ^ 62) (h15 : d15.toNat < 2 ^ 62)
    (h16 : d16.toNat < 2 ^ 62) :
    Canonical (stagedReduce d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16) ∧
      FixedField9.toNat (stagedReduce d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16) =
        weightedWords [d0, d1, d2, d3, d4, d5, d6, d7, d8,
          d9, d10, d11, d12, d13, d14, d15, d16] % modulus := by
  let low := [d0, d1, d2, d3, d4, d5, d6, d7, d8]
  let high := [d10, d11, d12, d13, d14, d15, d16]
  let lo := carryChain low 0
  let hi := carryChain high (d9 >>> 29)
  let hs := (((d9 &&& mask29) + lo.2) :: hi.1) ++ [hi.2]
  let ps := List.zip lo.1 hs
  let stage := stage2Chain ps 0
  let us := parallelCarry stage.1 0
  have hlow : ∀ x ∈ low, x.toNat < 2 ^ 62 := by
    intro x hx
    simp [low] at hx
    rcases hx with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl
    all_goals assumption
  have hhigh : ∀ x ∈ d9 :: high, x.toNat < 2 ^ 62 := by
    intro x hx
    simp [high] at hx
    rcases hx with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl
    all_goals assumption
  have hlenLow : low.length = 9 := rfl
  have hlenHigh : high.length = 7 := rfl
  have hready := firstTwoStagesReady low d9 high hlenLow hlenHigh hlow hhigh
  change (weightedWords us + 256 * 2 ^ (29 * 9) * stage.2.toNat) % modulus =
      weightedWords (low ++ d9 :: high) % modulus ∧
    (∀ x ∈ us, x.toNat < 2 ^ 53) ∧
    (∀ x ∈ us.dropLast, x.toNat < 2 ^ 29 + 2 ^ 23) ∧
    stage.2.toNat < 2 ^ 35 at hready
  have hloLen : lo.1.length = 9 := by
    simpa [lo] using (carryChain_length low 0).trans hlenLow
  have hhiLen : hi.1.length = 7 := by
    simpa [hi] using (carryChain_length high (d9 >>> 29)).trans hlenHigh
  have hhsLen : hs.length = 9 := by simp [hs, hhiLen]
  have hpsLen : ps.length = 9 := by simp [ps, hloLen, hhsLen]
  have husLen : us.length = 9 := by
    change (parallelCarry (stage2Chain ps 0).1 0).length = 9
    rw [parallelCarry_length, stage2Chain_length]
    exact hpsLen
  obtain ⟨u0, u1, u2, u3, u4, u5, u6, u7, u8, hshape⟩ :=
    nineWordsOfLength us husLen
  have hu0 : u0.toNat < 2 ^ 53 := hready.2.1 u0 (by simp [hshape])
  have hu1 : u1.toNat < 2 ^ 53 := hready.2.1 u1 (by simp [hshape])
  have hu2 : u2.toNat < 2 ^ 29 + 2 ^ 23 := hready.2.2.1 u2 (by simp [hshape])
  have hu3 : u3.toNat < 2 ^ 29 + 2 ^ 23 := hready.2.2.1 u3 (by simp [hshape])
  have hu4 : u4.toNat < 2 ^ 29 + 2 ^ 23 := hready.2.2.1 u4 (by simp [hshape])
  have hu5 : u5.toNat < 2 ^ 29 + 2 ^ 23 := hready.2.2.1 u5 (by simp [hshape])
  have hu6 : u6.toNat < 2 ^ 29 + 2 ^ 23 := hready.2.2.1 u6 (by simp [hshape])
  have hu7 : u7.toNat < 2 ^ 29 + 2 ^ 23 := hready.2.2.1 u7 (by simp [hshape])
  have hu8 : u8.toNat < 2 ^ 53 := hready.2.1 u8 (by simp [hshape])
  have hprev : (weightedWords [u0, u1, u2, u3, u4, u5, u6, u7, u8] +
      256 * 2 ^ (29 * 9) * stage.2.toNat) % modulus =
      weightedWords (low ++ d9 :: high) % modulus := by
    simpa only [hshape] using hready.1
  have hfinal := finalStageSound u0 u1 u2 u3 u4 u5 u6 u7 u8 stage.2
    (weightedWords (low ++ d9 :: high)) hu0 hu1 hu2 hu3 hu4 hu5 hu6 hu7
    hu8 hready.2.2.2 hprev
  have hstaged : stagedReduce d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16 =
      finalFromWords us stage.2 := rfl
  rw [hstaged, hshape]
  change Canonical (finalFromWords [u0, u1, u2, u3, u4, u5, u6, u7, u8] stage.2) ∧
    FixedField9.toNat (finalFromWords [u0, u1, u2, u3, u4, u5, u6, u7, u8] stage.2) =
      weightedWords (low ++ d9 :: high) % modulus at hfinal
  have hflat : low ++ d9 :: high =
      [d0, d1, d2, d3, d4, d5, d6, d7, d8,
        d9, d10, d11, d12, d13, d14, d15, d16] := rfl
  rw [hflat] at hfinal
  exact hfinal

/-- Exact remaining field obligation for the optimized reducer on bounded
schoolbook inputs. This is a proposition, not an established theorem. -/
def ReduceSound : Prop :=
  ∀ (d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16 : UInt64),
    (d0.toNat < 2 ^ 62 ∧
      d1.toNat < 2 ^ 62 ∧
      d2.toNat < 2 ^ 62 ∧
      d3.toNat < 2 ^ 62 ∧
      d4.toNat < 2 ^ 62 ∧
      d5.toNat < 2 ^ 62 ∧
      d6.toNat < 2 ^ 62 ∧
      d7.toNat < 2 ^ 62 ∧
      d8.toNat < 2 ^ 62 ∧
      d9.toNat < 2 ^ 62 ∧
      d10.toNat < 2 ^ 62 ∧
      d11.toNat < 2 ^ 62 ∧
      d12.toNat < 2 ^ 62 ∧
      d13.toNat < 2 ^ 62 ∧
      d14.toNat < 2 ^ 62 ∧
      d15.toNat < 2 ^ 62 ∧
      d16.toNat < 2 ^ 62) →
    SilverfireFieldBV.d17Val
      d0.toNat
      d1.toNat
      d2.toNat
      d3.toNat
      d4.toNat
      d5.toNat
      d6.toNat
      d7.toNat
      d8.toNat
      d9.toNat
      d10.toNat
      d11.toNat
      d12.toNat
      d13.toNat
      d14.toNat
      d15.toNat
      d16.toNat < 2 ^ 512 →
    let out := FixedField9.reduce d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16
    Canonical out ∧
      FixedField9.toNat out = SilverfireFieldBV.d17Val
        d0.toNat
      d1.toNat
      d2.toNat
      d3.toNat
      d4.toNat
      d5.toNat
      d6.toNat
      d7.toNat
      d8.toNat
      d9.toNat
      d10.toNat
      d11.toNat
      d12.toNat
      d13.toNat
      d14.toNat
      d15.toNat
      d16.toNat % modulus

/-- The concrete `UInt64` reducer refines the 17-column Nat value. -/
theorem reduceSound : ReduceSound := by
  intro d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16
    hbounds _hval
  rcases hbounds with
    ⟨h0, h1, h2, h3, h4, h5, h6, h7, h8,
      h9, h10, h11, h12, h13, h14, h15, h16⟩
  dsimp only
  rw [reduce_eq_staged]
  simpa only [weightedWords17_eq_d17Val] using
    stagedReduce_sound d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16
      h0 h1 h2 h3 h4 h5 h6 h7 h8 h9 h10 h11 h12 h13 h14 h15 h16

/-- Direct reducer theorem; the 512-bit model bound is unnecessary once the
actual carry implementation has been proved. -/
theorem reduce_correct
    (d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16 : UInt64)
    (h0 : d0.toNat < 2 ^ 62) (h1 : d1.toNat < 2 ^ 62)
    (h2 : d2.toNat < 2 ^ 62) (h3 : d3.toNat < 2 ^ 62)
    (h4 : d4.toNat < 2 ^ 62) (h5 : d5.toNat < 2 ^ 62)
    (h6 : d6.toNat < 2 ^ 62) (h7 : d7.toNat < 2 ^ 62)
    (h8 : d8.toNat < 2 ^ 62) (h9 : d9.toNat < 2 ^ 62)
    (h10 : d10.toNat < 2 ^ 62) (h11 : d11.toNat < 2 ^ 62)
    (h12 : d12.toNat < 2 ^ 62) (h13 : d13.toNat < 2 ^ 62)
    (h14 : d14.toNat < 2 ^ 62) (h15 : d15.toNat < 2 ^ 62)
    (h16 : d16.toNat < 2 ^ 62) :
    Canonical (FixedField9.reduce d0 d1 d2 d3 d4 d5 d6 d7 d8
      d9 d10 d11 d12 d13 d14 d15 d16) ∧
    FixedField9.toNat (FixedField9.reduce d0 d1 d2 d3 d4 d5 d6 d7 d8
      d9 d10 d11 d12 d13 d14 d15 d16) =
      SilverfireFieldBV.d17Val d0.toNat d1.toNat d2.toNat d3.toNat
        d4.toNat d5.toNat d6.toNat d7.toNat d8.toNat d9.toNat
        d10.toNat d11.toNat d12.toNat d13.toNat d14.toNat
        d15.toNat d16.toNat % modulus := by
  rw [reduce_eq_staged]
  simpa only [weightedWords17_eq_d17Val] using
    stagedReduce_sound d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16
      h0 h1 h2 h3 h4 h5 h6 h7 h8 h9 h10 h11 h12 h13 h14 h15 h16

/-- Once the actual reducer discharges `ReduceSound`, the verified
schoolbook columns and source bridge give full multiplication correctness. -/
theorem mul_correct_of_reduce_sound (hreduce : ReduceSound)
    (a b : Elem) (ha : LimbBounds a) (hb : LimbBounds b) :
    Canonical (FixedField9.mul a b) ∧
      FixedField9.toNat (FixedField9.mul a b) =
        (FixedField9.toNat a * FixedField9.toNat b) % modulus := by
  rw [mul_eq_reduce_columns]
  have hval : SilverfireFieldBV.d17Val
      (productsWord (mulPairs a b 0)).toNat
      (productsWord (mulPairs a b 1)).toNat
      (productsWord (mulPairs a b 2)).toNat
      (productsWord (mulPairs a b 3)).toNat
      (productsWord (mulPairs a b 4)).toNat
      (productsWord (mulPairs a b 5)).toNat
      (productsWord (mulPairs a b 6)).toNat
      (productsWord (mulPairs a b 7)).toNat
      (productsWord (mulPairs a b 8)).toNat
      (productsWord (mulPairs a b 9)).toNat
      (productsWord (mulPairs a b 10)).toNat
      (productsWord (mulPairs a b 11)).toNat
      (productsWord (mulPairs a b 12)).toNat
      (productsWord (mulPairs a b 13)).toNat
      (productsWord (mulPairs a b 14)).toNat
      (productsWord (mulPairs a b 15)).toNat
      (productsWord (mulPairs a b 16)).toNat < 2 ^ 512 := by
    change mulWordInputValue a b < 2 ^ 512
    exact mulWordInputValue_lt_pow512 a b ha hb
  obtain ⟨hc, hv⟩ := hreduce (productsWord (mulPairs a b 0))
    (productsWord (mulPairs a b 1))
    (productsWord (mulPairs a b 2))
    (productsWord (mulPairs a b 3))
    (productsWord (mulPairs a b 4))
    (productsWord (mulPairs a b 5))
    (productsWord (mulPairs a b 6))
    (productsWord (mulPairs a b 7))
    (productsWord (mulPairs a b 8))
    (productsWord (mulPairs a b 9))
    (productsWord (mulPairs a b 10))
    (productsWord (mulPairs a b 11))
    (productsWord (mulPairs a b 12))
    (productsWord (mulPairs a b 13))
    (productsWord (mulPairs a b 14))
    (productsWord (mulPairs a b 15))
    (productsWord (mulPairs a b 16)) (by
      exact ⟨
        mulColumn_lt_pow62 a b ha hb 0 (by decide),
        mulColumn_lt_pow62 a b ha hb 1 (by decide),
        mulColumn_lt_pow62 a b ha hb 2 (by decide),
        mulColumn_lt_pow62 a b ha hb 3 (by decide),
        mulColumn_lt_pow62 a b ha hb 4 (by decide),
        mulColumn_lt_pow62 a b ha hb 5 (by decide),
        mulColumn_lt_pow62 a b ha hb 6 (by decide),
        mulColumn_lt_pow62 a b ha hb 7 (by decide),
        mulColumn_lt_pow62 a b ha hb 8 (by decide),
        mulColumn_lt_pow62 a b ha hb 9 (by decide),
        mulColumn_lt_pow62 a b ha hb 10 (by decide),
        mulColumn_lt_pow62 a b ha hb 11 (by decide),
        mulColumn_lt_pow62 a b ha hb 12 (by decide),
        mulColumn_lt_pow62 a b ha hb 13 (by decide),
        mulColumn_lt_pow62 a b ha hb 14 (by decide),
        mulColumn_lt_pow62 a b ha hb 15 (by decide),
        mulColumn_lt_pow62 a b ha hb 16 (by decide)⟩) hval
  refine ⟨hc, ?_⟩
  change FixedField9.toNat (FixedField9.reduce (productsWord (mulPairs a b 0)) (productsWord (mulPairs a b 1)) (productsWord (mulPairs a b 2)) (productsWord (mulPairs a b 3)) (productsWord (mulPairs a b 4)) (productsWord (mulPairs a b 5)) (productsWord (mulPairs a b 6)) (productsWord (mulPairs a b 7)) (productsWord (mulPairs a b 8)) (productsWord (mulPairs a b 9)) (productsWord (mulPairs a b 10)) (productsWord (mulPairs a b 11)) (productsWord (mulPairs a b 12)) (productsWord (mulPairs a b 13)) (productsWord (mulPairs a b 14)) (productsWord (mulPairs a b 15)) (productsWord (mulPairs a b 16))) =
    mulWordInputValue a b % modulus at hv
  rw [mulWordInputValue_exact a b ha hb] at hv
  exact hv

/-- Multiplication of canonical-width Fe9 inputs is closed and agrees with
ordinary multiplication modulo the secp256k1 field prime. -/
theorem mul_correct (a b : Elem) (ha : LimbBounds a) (hb : LimbBounds b) :
    Canonical (FixedField9.mul a b) ∧
      FixedField9.toNat (FixedField9.mul a b) =
        (FixedField9.toNat a * FixedField9.toNat b) % modulus :=
  mul_correct_of_reduce_sound reduceSound a b ha hb

private theorem add_limb_bound (a b : UInt64)
    (ha : a.toNat < 2 ^ 29) (hb : b.toNat < 2 ^ 29) :
    (a + b).toNat < 2 ^ 62 := by
  have hcap : (2 : Nat) ^ 29 + 2 ^ 29 < 2 ^ 62 := by decide
  have hsum : a.toNat + b.toNat < 2 ^ 64 := by omega
  rw [UInt64.toNat_add, Nat.mod_eq_of_lt hsum]
  omega

private theorem sub_limb_bound (a b : UInt64) (radix correction : Nat)
    (ha : a.toNat < radix) (hb : b.toNat < radix)
    (hradix : radix ≤ 2 ^ 29) (hc : correction ≤ radix) :
    (a + UInt64.ofNat (2 * radix) - UInt64.ofNat correction - b).toNat <
      2 ^ 62 := by
  rw [sub_limb_exact a b radix correction ha hb hradix hc]
  have hcap : 3 * (2 : Nat) ^ 29 < 2 ^ 62 := by decide
  omega

/-- The nine-word addition path is canonical and agrees with field addition. -/
theorem add_correct (a b : Elem) (ha : Canonical a) (hb : Canonical b) :
    Canonical (FixedField9.add a b) ∧
      FixedField9.toNat (FixedField9.add a b) =
        (FixedField9.toNat a + FixedField9.toNat b) % modulus := by
  rcases ha.1 with ⟨ha0, ha1, ha2, ha3, ha4, ha5, ha6, ha7, ha8⟩
  rcases hb.1 with ⟨hb0, hb1, hb2, hb3, hb4, hb5, hb6, hb7, hb8⟩
  have ha8' : a.l8.toNat < 2 ^ 29 := by omega
  have hb8' : b.l8.toNat < 2 ^ 29 := by omega
  have hc := reduce_correct
    (a.l0 + b.l0) (a.l1 + b.l1) (a.l2 + b.l2)
    (a.l3 + b.l3) (a.l4 + b.l4) (a.l5 + b.l5)
    (a.l6 + b.l6) (a.l7 + b.l7) (a.l8 + b.l8)
    0 0 0 0 0 0 0 0
    (add_limb_bound a.l0 b.l0 ha0 hb0)
    (add_limb_bound a.l1 b.l1 ha1 hb1)
    (add_limb_bound a.l2 b.l2 ha2 hb2)
    (add_limb_bound a.l3 b.l3 ha3 hb3)
    (add_limb_bound a.l4 b.l4 ha4 hb4)
    (add_limb_bound a.l5 b.l5 ha5 hb5)
    (add_limb_bound a.l6 b.l6 ha6 hb6)
    (add_limb_bound a.l7 b.l7 ha7 hb7)
    (add_limb_bound a.l8 b.l8 ha8' hb8')
    (by decide) (by decide) (by decide) (by decide)
    (by decide) (by decide) (by decide) (by decide)
  change Canonical (FixedField9.add a b) ∧
    FixedField9.toNat (FixedField9.add a b) = addD17Val a b % modulus at hc
  refine ⟨hc.1, ?_⟩
  rw [hc.2, addD17Val_eq, addInputValue_exact a b ha.1 hb.1]

/-- The biased nine-word subtraction path is canonical and agrees with field
subtraction. -/
theorem sub_correct (a b : Elem) (ha : Canonical a) (hb : Canonical b) :
    Canonical (FixedField9.sub a b) ∧
      FixedField9.toNat (FixedField9.sub a b) =
        (FixedField9.toNat a + modulus - FixedField9.toNat b) % modulus := by
  rcases ha.1 with ⟨ha0, ha1, ha2, ha3, ha4, ha5, ha6, ha7, ha8⟩
  rcases hb.1 with ⟨hb0, hb1, hb2, hb3, hb4, hb5, hb6, hb7, hb8⟩
  have hc := reduce_correct
    (a.l0 + (0x40000000 : UInt64) - 1954 - b.l0)
    (a.l1 + (0x40000000 : UInt64) - 18 - b.l1)
    (a.l2 + (0x40000000 : UInt64) - 2 - b.l2)
    (a.l3 + (0x40000000 : UInt64) - 2 - b.l3)
    (a.l4 + (0x40000000 : UInt64) - 2 - b.l4)
    (a.l5 + (0x40000000 : UInt64) - 2 - b.l5)
    (a.l6 + (0x40000000 : UInt64) - 2 - b.l6)
    (a.l7 + (0x40000000 : UInt64) - 2 - b.l7)
    (a.l8 + (0x2000000 : UInt64) - 2 - b.l8)
    0 0 0 0 0 0 0 0
    (sub_limb_bound a.l0 b.l0 0x20000000 1954 ha0 hb0 (by decide) (by decide))
    (sub_limb_bound a.l1 b.l1 0x20000000 18 ha1 hb1 (by decide) (by decide))
    (sub_limb_bound a.l2 b.l2 0x20000000 2 ha2 hb2 (by decide) (by decide))
    (sub_limb_bound a.l3 b.l3 0x20000000 2 ha3 hb3 (by decide) (by decide))
    (sub_limb_bound a.l4 b.l4 0x20000000 2 ha4 hb4 (by decide) (by decide))
    (sub_limb_bound a.l5 b.l5 0x20000000 2 ha5 hb5 (by decide) (by decide))
    (sub_limb_bound a.l6 b.l6 0x20000000 2 ha6 hb6 (by decide) (by decide))
    (sub_limb_bound a.l7 b.l7 0x20000000 2 ha7 hb7 (by decide) (by decide))
    (sub_limb_bound a.l8 b.l8 0x1000000 2 ha8 hb8 (by decide) (by decide))
    (by decide) (by decide) (by decide) (by decide)
    (by decide) (by decide) (by decide) (by decide)
  change Canonical (FixedField9.sub a b) ∧
    FixedField9.toNat (FixedField9.sub a b) = subD17Val a b % modulus at hc
  refine ⟨hc.1, ?_⟩
  rw [hc.2, subD17Val_eq, subInputValue_exact a b ha.1 hb.1]
  have hbnd : FixedField9.toNat b < modulus := hb.2
  have hrewrite : FixedField9.toNat a + 2 * modulus - FixedField9.toNat b =
      (FixedField9.toNat a + modulus - FixedField9.toNat b) + modulus := by omega
  rw [hrewrite]
  simp

end EcdsaRef.FixedField9Bounds
