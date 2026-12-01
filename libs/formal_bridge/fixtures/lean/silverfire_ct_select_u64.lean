-- Pure Lean 4 kernel proof of branchless 64-bit constant-time select
-- matching the XOR-mask formula in `libs/crypto_core/ct.mbt`.
-- Audited via `#print axioms`: zero `sorryAx`, zero native `bv_decide` axioms.

theorem silverfire_ct_select_u64_sound
    (c if_true if_false : BitVec 64)
    (hc : c = 0#64 ∨ c = 1#64) :
    let mask : BitVec 64 := 0#64 - c
    let res : BitVec 64 := if_false ^^^ (mask &&& (if_true ^^^ if_false))
    res = (if c = 1#64 then if_true else if_false) := by
  rcases hc with rfl | rfl
  · simp
  · change if_false ^^^ ((0#64 - 1#64) &&& (if_true ^^^ if_false)) =
      (if 1#64 = 1#64 then if_true else if_false)
    have hmask : (0#64 - 1#64) = BitVec.allOnes 64 := by decide
    rw [hmask, BitVec.allOnes_and, BitVec.xor_comm if_true if_false, ← BitVec.xor_assoc,
      BitVec.xor_self, BitVec.zero_xor]
    simp

#print axioms silverfire_ct_select_u64_sound
