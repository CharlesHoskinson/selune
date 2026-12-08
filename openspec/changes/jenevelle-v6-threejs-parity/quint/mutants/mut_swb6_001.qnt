// Single-fault mutant for SWB6-001 (Atomic scene graph edit rejection)
// Fault: applies valid MoveNode transforms directly into committed state before
// checking subsequent cyclic or invalid-reference ReparentNode edits.
// Sibling subsystems (lod, postfx) run unaltered to test cross-invariant isolation.

module mut_swb6_001 {
  import scene_and_postfx_core.* from "../scene_and_postfx"

  var scene: SceneState
  var lod: LodState
  var postfx: PostFxState

  pure def applyBatchNonAtomic(s: SceneState, batch: List[GraphEdit]): SceneState = {
    val staged0: StagedBatch = {
      refsValid: true,
      hasValidMove: false,
      parent: s.parent,
      localPos: s.localPos,
    }
    val staged = batch.foldl(staged0, (acc, e) => stageEdit(acc, e))
    if (not(staged.refsValid)) {
      // FAULT: leaks staged.localPos / worldPos partial mutation on rejection
      {
        ...s,
        localPos: staged.localPos,
        worldPos: computeAllWorlds(s.parent, staged.localPos),
        snapshotRevision: s.revision,
        snapshotParent: s.parent,
        snapshotLocal: s.localPos,
        snapshotWorld: s.worldPos,
        lastBatchStatus: BatchRejectedInvalidRef,
      }
    } else if (not(isAcyclicGraph(staged.parent))) {
      // FAULT: leaks staged.localPos / worldPos partial mutation on cycle rejection
      {
        ...s,
        localPos: staged.localPos,
        worldPos: computeAllWorlds(s.parent, staged.localPos),
        snapshotRevision: s.revision,
        snapshotParent: s.parent,
        snapshotLocal: s.localPos,
        snapshotWorld: s.worldPos,
        lastBatchStatus: BatchRejectedCycle,
      }
    } else {
      applyBatchAtomic(s, batch)
    }
  }

  action init: bool = all {
    scene' = initSceneState,
    lod' = initLodState,
    postfx' = initPostFxState,
  }

  action submitSceneBatchFaulty: bool = {
    nondet idx = sceneBatchCatalog.keys().oneOf()
    all {
      scene' = applyBatchNonAtomic(scene, sceneBatchCatalog.get(idx)),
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

  action submitPostGraph: bool = {
    nondet idx = postGraphCatalog.keys().oneOf()
    all {
      scene' = scene,
      lod' = lod,
      postfx' = admitPostGraphValid(postfx, postGraphCatalog.get(idx)),
    }
  }

  action step: bool = any {
    submitSceneBatchFaulty,
    evaluateLodSelection,
    submitPostGraph,
  }

  val inv_swb6_001: bool = inv_swb6_001_ok(scene)
  val inv_swb6_007: bool = inv_swb6_007_ok(lod)
  val inv_swb6_055: bool = inv_swb6_055_ok(postfx)
}
