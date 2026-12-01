-- Pure Lean 4 kernel proof of generic 256-bit branchless constant-time select.
-- Audited via `#print axioms`: zero `sorryAx`, zero native `bv_decide` axioms.

theorem ct_select_bv256_sound
    (c if_true if_false : BitVec 256)
    (hc : c = 0#256 ∨ c = 1#256) :
    let mask : BitVec 256 := 0#256 - c
    let res : BitVec 256 := if_false ^^^ (mask &&& (if_true ^^^ if_false))
    res = (if c = 1#256 then if_true else if_false) := by
  rcases hc with rfl | rfl
  · simp
  · change if_false ^^^ ((0#256 - 1#256) &&& (if_true ^^^ if_false)) =
      (if 1#256 = 1#256 then if_true else if_false)
    have hmask : (0#256 - 1#256) = BitVec.allOnes 256 := by decide
    rw [hmask, BitVec.allOnes_and, BitVec.xor_comm if_true if_false, ← BitVec.xor_assoc,
      BitVec.xor_self, BitVec.zero_xor]
    simp

#print axioms ct_select_bv256_sound
