// Single-fault mutant for SWB6-007 (Distance and mask LOD selection)
// Fault: selects LOD tier by distance thresholds alone, ignoring active view layer mask.
// Sibling subsystems (scene, postfx) run unaltered to test cross-invariant isolation.

module mut_swb6_007 {
  import scene_and_postfx_core.* from "../scene_and_postfx"

  var scene: SceneState
  var lod: LodState
  var postfx: PostFxState

  // FAULT: omits maskHasLayer(viewMask, tier) visibility gate
  pure def selectLodTierIgnoreMask(dist: int): int =
    if (dist <= LOD_HIGH_MAX_DIST) 0
    else if (dist <= LOD_MED_MAX_DIST) 1
    else if (dist <= LOD_LOW_MAX_DIST) 2
    else -1

  action init: bool = all {
    scene' = initSceneState,
    lod' = initLodState,
    postfx' = initPostFxState,
  }

  action submitSceneBatch: bool = {
    nondet idx = sceneBatchCatalog.keys().oneOf()
    all {
      scene' = applyBatchAtomic(scene, sceneBatchCatalog.get(idx)),
      lod' = lod,
      postfx' = postfx,
    }
  }

  action evaluateLodSelectionFaulty: bool = {
    nondet dist = LOD_DISTANCES.oneOf()
    nondet mask = LOD_MASKS.oneOf()
    all {
      scene' = scene,
      lod' = stepLodEval(lod, dist, mask, selectLodTierIgnoreMask(dist)),
      postfx' = postfx,
    }
  }

  action submitPostGraph: bool = {
    nondet idx = postGraphCatalog.keys().oneOf()
    all {
      scene' = scene,
      lod' = lod,
      postfx' = admitPostGraphValid(postfx, postGraphCatalog.get(idx)),
    }
  }

  action step: bool = any {
    submitSceneBatch,
    evaluateLodSelectionFaulty,
    submitPostGraph,
  }

  val inv_swb6_001: bool = inv_swb6_001_ok(scene)
  val inv_swb6_007: bool = inv_swb6_007_ok(lod)
  val inv_swb6_055: bool = inv_swb6_055_ok(postfx)
}
