-- Silverfire v1.0.0 negative control (Q04-03 broken evidence-level clamp):
-- computes `pluginMax ||| coreCap` instead of `min pluginMax coreCap`.
-- Must be REFUTED by Lean 4 `bv_decide` with a concrete counterexample.

import Std.Tactic.BVDecide

theorem sfv1_q04_broken_cap_clamp_neg
    (pluginMax coreCap : BitVec 8)
    (hp : pluginMax ≤ 3#8)
    (hc : coreCap ≤ 3#8) :
    let eff : BitVec 8 := pluginMax ||| coreCap
    eff ≤ pluginMax ∧ eff ≤ coreCap := by
  bv_decide

#print axioms sfv1_q04_broken_cap_clamp_neg
