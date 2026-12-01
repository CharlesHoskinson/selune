-- Pure Lean 4 kernel proof of split-limb 64-bit add-with-carry (`adc_u64`)
-- matching the 32-bit split carry formula in `libs/crypto_core/limbs.mbt`.
-- Audited via `#print axioms`: zero `sorryAx`, zero native `bv_decide` axioms.

private theorem nat_shl_or_eq_add (x y k : Nat) (hy : y < 2 ^ k) :
    (x <<< k) ||| y = (x <<< k) + y := by
  induction k generalizing y with
  | zero =>
    have hy0 : y = 0 := by omega
    simp [hy0]
  | succ k ih =>
    have hy' : y / 2 < 2 ^ k := by omega
    have hstep := ih (y / 2) hy'
    have hdiv : ((x <<< (k + 1)) ||| y) / 2 = (x <<< k) ||| (y / 2) := by
      apply Nat.eq_of_testBit_eq
      intro i
      simp only [Nat.testBit_div_two, Nat.testBit_or, Nat.testBit_shiftLeft]
      by_cases h : k ≤ i
      · have h1 : k + 1 ≤ i + 1 := by omega
        have h2 : i + 1 - (k + 1) = i - k := by omega
        simp [h, h1, h2]
      · have h1 : ¬ (k + 1 ≤ i + 1) := by omega
        simp [h, h1]
    have hmod : ((x <<< (k + 1)) ||| y) % 2 = y % 2 := by
      have h0 : ((x <<< (k + 1)) ||| y).testBit 0 = y.testBit 0 := by simp
      simp only [Nat.testBit_zero, decide_eq_decide] at h0
      omega
    have hsh : x <<< (k + 1) = 2 * (x <<< k) := by
      rw [Nat.shiftLeft_eq, Nat.shiftLeft_eq, Nat.pow_succ]
      rw [Nat.mul_comm (2 ^ k) 2, ← Nat.mul_assoc, Nat.mul_comm x 2, Nat.mul_assoc]
    omega

theorem silverfire_adc_u64_exact
    (a b carry_in : BitVec 64) :
    let cin : BitVec 64 := carry_in &&& 1#64
    let mask32 : BitVec 64 := 0xFFFFFFFF#64
    let lo_sum : BitVec 64 := (a &&& mask32) + (b &&& mask32) + cin
    let hi_sum : BitVec 64 := (a >>> 32) + (b >>> 32) + (lo_sum >>> 32)
    let value : BitVec 64 := ((hi_sum &&& mask32) <<< 32) ||| (lo_sum &&& mask32)
    let carry : BitVec 64 := hi_sum >>> 32
    ((0#64 ++ a) + (0#64 ++ b) + (0#64 ++ cin) =
      (0#64 ++ value) + ((0#64 ++ carry) <<< 64)) ∧
    (carry = 0#64 ∨ carry = 1#64) := by
  intro cin mask32 lo_sum hi_sum value carry
  have ha := a.isLt
  have hb := b.isLt
  have hc := carry_in.isLt
  have hcin : cin.toNat = carry_in.toNat % 2 := by
    simp [cin, BitVec.toNat_and]
  have ham : (a &&& mask32).toNat = a.toNat % 2^32 := by
    simpa [mask32, BitVec.toNat_and] using Nat.and_two_pow_sub_one_eq_mod a.toNat 32
  have hbm : (b &&& mask32).toNat = b.toNat % 2^32 := by
    simpa [mask32, BitVec.toNat_and] using Nat.and_two_pow_sub_one_eq_mod b.toNat 32
  have hlo : lo_sum.toNat = a.toNat % 2^32 + b.toNat % 2^32 + carry_in.toNat % 2 := by
    have h1 : lo_sum.toNat = ((a &&& mask32).toNat + (b &&& mask32).toNat + cin.toNat) % 2^64 := by
      simp [lo_sum, BitVec.toNat_add]
    rw [h1, ham, hbm, hcin]; omega
  have hlom : (lo_sum &&& mask32).toNat = lo_sum.toNat % 2^32 := by
    simpa [mask32, BitVec.toNat_and] using Nat.and_two_pow_sub_one_eq_mod lo_sum.toNat 32
  have hhi : hi_sum.toNat = a.toNat / 2^32 + b.toNat / 2^32 + lo_sum.toNat / 2^32 := by
    have h1 : hi_sum.toNat = ((a >>> 32).toNat + (b >>> 32).toNat + (lo_sum >>> 32).toNat) % 2^64 := by
      simp [hi_sum, BitVec.toNat_add]
    simp only [BitVec.toNat_ushiftRight, Nat.shiftRight_eq_div_pow] at h1
    rw [h1]; omega
  have hhim : (hi_sum &&& mask32).toNat = hi_sum.toNat % 2^32 := by
    simpa [mask32, BitVec.toNat_and] using Nat.and_two_pow_sub_one_eq_mod hi_sum.toNat 32
  have hval : value.toNat = (hi_sum.toNat % 2^32) * 2^32 + lo_sum.toNat % 2^32 := by
    have hsh : ((hi_sum &&& mask32) <<< 32).toNat = (hi_sum.toNat % 2^32) <<< 32 := by
      rw [BitVec.toNat_shiftLeft, hhim, Nat.shiftLeft_eq]
      have : (hi_sum.toNat % 2^32) * 2^32 < 2^64 := by omega
      exact Nat.mod_eq_of_lt this
    have hor : value.toNat = ((hi_sum &&& mask32) <<< 32).toNat ||| (lo_sum &&& mask32).toNat :=
      BitVec.toNat_or _ _
    rw [hor, hsh, hlom, nat_shl_or_eq_add _ _ 32 (Nat.mod_lt _ (by decide)), Nat.shiftLeft_eq]
  have hcar : carry.toNat = hi_sum.toNat / 2^32 := by
    simp [carry, BitVec.toNat_ushiftRight, Nat.shiftRight_eq_div_pow]
  have hz : ∀ x : BitVec 64, (0#64 ++ x).toNat = x.toNat := by
    intro x
    rw [BitVec.toNat_append]
    simp
  constructor
  · apply BitVec.eq_of_toNat_eq
    simp only [BitVec.toNat_add, BitVec.toNat_shiftLeft, hz, Nat.shiftLeft_eq]
    rw [hcin, hval, hcar]
    omega
  · by_cases h : carry.toNat = 0
    · left; exact BitVec.eq_of_toNat_eq (by simpa using h)
    · right; exact BitVec.eq_of_toNat_eq (by simp; omega)

#print axioms silverfire_adc_u64_exact
