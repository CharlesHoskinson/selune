// Single-fault mutant for SWB6-055 (Composable post-graph dependency admission)
// Fault: validator omits the same-pass read/write attachment alias check before allocation.
// Sibling subsystems (scene, lod) run unaltered to test cross-invariant isolation.

module mut_swb6_055 {
  import scene_and_postfx_core.* from "../scene_and_postfx"

  var scene: SceneState
  var lod: LodState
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

  action evaluateLodSelection: bool = {
    nondet dist = LOD_DISTANCES.oneOf()
    nondet mask = LOD_MASKS.oneOf()
    all {
      scene' = scene,
      lod' = stepLodEval(lod, dist, mask, selectLodTierValid(dist, mask)),
      postfx' = postfx,
    }
  }

  action submitPostGraphFaulty: bool = {
    nondet idx = postGraphCatalog.keys().oneOf()
    all {
      scene' = scene,
      lod' = lod,
      postfx' = admitPostGraphFaulty(postfx, postGraphCatalog.get(idx)),
    }
  }

  action step: bool = any {
    submitSceneBatch,
    evaluateLodSelection,
    submitPostGraphFaulty,
  }

  val inv_swb6_001: bool = inv_swb6_001_ok(scene)
  val inv_swb6_007: bool = inv_swb6_007_ok(lod)
  val inv_swb6_055: bool = inv_swb6_055_ok(postfx)
}
