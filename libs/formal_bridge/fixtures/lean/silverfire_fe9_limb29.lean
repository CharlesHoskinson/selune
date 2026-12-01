-- Pure Lean 4 kernel proof of 9x29-bit limb product and 9-term sum overflow
-- freedom matching the limb width invariant in `libs/crypto_field/fe9.mbt`.
-- Audited via `#print axioms`: zero `sorryAx`, zero native `bv_decide` axioms.

theorem silverfire_fe9_limb29_no_overflow
    (a b : BitVec 64)
    (ha : a < (1#64 <<< 29))
    (hb : b < (1#64 <<< 29)) :
    let prod : BitVec 64 := a * b
    let sum9 : BitVec 66 := 9#66 * (0#2 ++ prod)
    (prod.toNat = a.toNat * b.toNat) ∧
    (prod < (1#64 <<< 58)) ∧
    (sum9 < (1#66 <<< 64)) := by
  intro prod sum9
  have ha' : a.toNat < 2^29 := by simpa [BitVec.lt_def] using ha
  have hb' : b.toNat < 2^29 := by simpa [BitVec.lt_def] using hb
  have hmul : a.toNat * b.toNat < 2^58 := by
    have h1 := Nat.mul_lt_mul_of_lt_of_lt ha' hb'
    simpa using h1
  have hprod : prod.toNat = a.toNat * b.toNat := by
    rw [show prod = a * b from rfl, BitVec.toNat_mul]
    exact Nat.mod_eq_of_lt (by omega)
  have hz : (0#2 ++ prod).toNat = a.toNat * b.toNat := by
    rw [BitVec.toNat_append]
    simp [hprod]
  have hsum9 : sum9.toNat = 9 * (a.toNat * b.toNat) := by
    rw [show sum9 = 9#66 * (0#2 ++ prod) from rfl, BitVec.toNat_mul, hz]
    have hlt : 9 * (a.toNat * b.toNat) < 2^66 := by omega
    simpa using Nat.mod_eq_of_lt hlt
  refine ⟨hprod, ?_, ?_⟩
  · rw [BitVec.lt_def, hprod]; simp; omega
  · rw [BitVec.lt_def, hsum9]; simp; omega

#print axioms silverfire_fe9_limb29_no_overflow
