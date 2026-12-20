/-
  Silverfire v1.0.0 Q14-08 Non-Crypto Bounded Adler-16 Checksum Pack Proof
  (`docs/evidence/silverfire-v1-formal/lean/silverfire_v1_adler16_bv.lean`).

  Pure Lean 4.36.0 kernel proof (L3, zero `sorryAx`, zero `native_decide`,
  zero `Lean.ofReduceBool`) mirroring `examples/silverfire-noncrypto/checksum.mbt::adler16_pack`
  and `examples/silverfire-noncrypto/checksum_spec.mbtp`.
-/

theorem silverfire_v1_adler16_pack_bounds
    (s1 s2 : BitVec 32)
    (hs1 : s1.toNat < 251)
    (hs2 : s2.toNat < 251) :
    let packed : BitVec 32 := (s2 <<< 8) + s1
    packed.toNat = s2.toNat * 256 + s1.toNat ∧
    packed.toNat < 65536 ∧
    (packed &&& 0xFF#32) = s1 ∧
    ((packed >>> 8) &&& 0xFF#32) = s2 := by
  have hshift : (s2 <<< 8).toNat = s2.toNat * 256 := by
    simp only [BitVec.toNat_shiftLeft, Nat.shiftLeft_eq]
    have hlt : s2.toNat * 2 ^ 8 < 2 ^ 32 := by omega
    rw [Nat.mod_eq_of_lt hlt]
  have hpack_nat : ((s2 <<< 8) + s1).toNat = s2.toNat * 256 + s1.toNat := by
    rw [BitVec.toNat_add, hshift]
    have hlt : s2.toNat * 256 + s1.toNat < 2 ^ 32 := by omega
    rw [Nat.mod_eq_of_lt hlt]
  have hlt65536 : ((s2 <<< 8) + s1).toNat < 65536 := by omega
  have hlo : (((s2 <<< 8) + s1) &&& 0xFF#32) = s1 := by
    apply BitVec.eq_of_toNat_eq
    rw [BitVec.toNat_and, hpack_nat]
    have h255 : (0xFF#32).toNat = 2 ^ 8 - 1 := by decide
    rw [h255, Nat.and_two_pow_sub_one_eq_mod]
    omega
  have hhi : ((((s2 <<< 8) + s1) >>> 8) &&& 0xFF#32) = s2 := by
    apply BitVec.eq_of_toNat_eq
    rw [BitVec.toNat_and, BitVec.toNat_ushiftRight, hpack_nat]
    have h255 : (0xFF#32).toNat = 2 ^ 8 - 1 := by decide
    rw [h255, Nat.and_two_pow_sub_one_eq_mod, Nat.shiftRight_eq_div_pow]
    omega
  exact ⟨hpack_nat, hlt65536, hlo, hhi⟩

#print axioms silverfire_v1_adler16_pack_bounds
