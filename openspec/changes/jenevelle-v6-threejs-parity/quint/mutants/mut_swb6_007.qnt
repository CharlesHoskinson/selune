// Single-fault mutant for SWB6-007 (Distance and mask LOD selection)
// Fault: selects LOD tier by distance thresholds alone, ignoring active view layer mask.

module mut_swb6_007 {
  import scene_and_postfx_core.* from "../scene_and_postfx"

  var lod: LodState

  // FAULT: omits maskHasLayer(viewMask, tier) visibility gate
  pure def selectLodTierIgnoreMask(dist: int): int =
    if (dist <= LOD_HIGH_MAX_DIST) 0
    else if (dist <= LOD_MED_MAX_DIST) 1
    else if (dist <= LOD_LOW_MAX_DIST) 2
    else -1

  action init: bool = lod' = initLodState

  action step: bool = {
    nondet dist = LOD_DISTANCES.oneOf()
    nondet mask = LOD_MASKS.oneOf()
    lod' = stepLodEval(lod, dist, mask, selectLodTierIgnoreMask(dist))
  }

  val inv_swb6_007: bool = inv_swb6_007_ok(lod)
}
