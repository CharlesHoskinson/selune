-- Silverfire v1.0.0 negative control (Q14-08 Adler-16 pack shift bug):
-- shifts s2 by 7 bits instead of 8 bits, colliding with bit 7 of s1.
-- Must be REFUTED by Lean 4 `bv_decide` with a concrete counterexample.

import Std.Tactic.BVDecide

theorem sfv1_adler16_broken_pack_neg
    (s1 s2 : BitVec 32)
    (hs1 : s1 < 251#32)
    (hs2 : s2 < 251#32) :
    let packed : BitVec 32 := (s2 <<< 7) ||| s1
    (packed &&& 0xFF#32) = s1 := by
  bv_decide

#print axioms sfv1_adler16_broken_pack_neg
