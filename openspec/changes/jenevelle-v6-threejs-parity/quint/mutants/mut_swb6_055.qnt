// Single-fault mutant for SWB6-055 (Composable post-graph dependency admission)
// Fault: validator omits the same-pass read/write attachment alias check before allocation.

module mut_swb6_055 {
  import scene_and_postfx_core.* from "../scene_and_postfx"

  var postfx: PostFxState

  // FAULT: omits hasSamePassAlias(g) hazard check
  pure def classifyHazardAllowAlias(g: PostGraph): PostDecision =
    if (hasGraphCycle(g)) PostRefusedCycle
    else if (hasReadBeforeWrite(g)) PostRefusedRbw
    else if (hasBloomOnRgba8(g)) PostRefusedBloomLdr
    else PostAdmitted

  pure def admitPostGraphFaulty(s: PostFxState, g: PostGraph): PostFxState = {
    val dec = classifyHazardAllowAlias(g)
    if (dec == PostAdmitted) {
      {
        admitted: true,
        activeGraph: g,
        allocatedTargets: graphWriteTargets(g),
        lastDecision: PostAdmitted,
        allocationsOnRefusal: 0,
        admittedCount: s.admittedCount + 1,
        refusedHazards: s.refusedHazards,
      }
    } else {
      {
        admitted: false,
        activeGraph: g,
        allocatedTargets: Set(),
        lastDecision: dec,
        allocationsOnRefusal: 0,
        admittedCount: s.admittedCount,
        refusedHazards: s.refusedHazards.union(Set(dec)),
      }
    }
  }

  action init: bool = postfx' = initPostFxState

  action step: bool = {
    nondet idx = postGraphCatalog.keys().oneOf()
    postfx' = admitPostGraphFaulty(postfx, postGraphCatalog.get(idx))
  }

  val inv_swb6_055: bool = inv_swb6_055_ok(postfx)
}
