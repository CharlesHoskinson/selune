-- Deliberate negative control mutated from `fixtures/lean/silverfire_ct_select_u64.lean`:
-- `mask := c` (missing two's-complement negation `0#64 - c`).
-- Must be REFUTED by Lean 4 `bv_decide` with a concrete counterexample.

import Std.Tactic.BVDecide

theorem silverfire_ct_select_broken_mask_neg
    (c if_true if_false : BitVec 64)
    (hc : c = 0#64 ∨ c = 1#64) :
    let mask : BitVec 64 := c
    let res : BitVec 64 := if_false ^^^ (mask &&& (if_true ^^^ if_false))
    res = (if c = 1#64 then if_true else if_false) := by
  bv_decide

#print axioms silverfire_ct_select_broken_mask_neg
