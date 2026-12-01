-- Deliberate negative control mutated from `fixtures/lean/silverfire_fe9_limb29.lean`:
-- widens limbs from 29 bits to 31 bits (`9 * (2^31 - 1)^2 > 2^64`).
-- Must be REFUTED by Lean 4 `bv_decide` with counterexample `2147483647#31`.

import Std.Tactic.BVDecide

theorem silverfire_fe9_limb31_overflow_neg
    (a b : BitVec 31) :
    let prod : BitVec 64 := (0#33 ++ a) * (0#33 ++ b)
    let sum9 : BitVec 66 := 9#66 * (0#2 ++ prod)
    sum9 < (1#66 <<< 64) := by
  bv_decide

#print axioms silverfire_fe9_limb31_overflow_neg
