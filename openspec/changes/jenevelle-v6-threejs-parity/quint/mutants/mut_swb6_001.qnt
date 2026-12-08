// Single-fault mutant for SWB6-001 (Atomic scene graph edit rejection)
// Fault: applies valid MoveNode transforms directly into committed state before
// checking subsequent cyclic or invalid-reference ReparentNode edits.

module mut_swb6_001 {
  import scene_and_postfx_core.* from "../scene_and_postfx"

  var scene: SceneState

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

  action init: bool = scene' = initSceneState

  action step: bool = {
    nondet idx = sceneBatchCatalog.keys().oneOf()
    scene' = applyBatchNonAtomic(scene, sceneBatchCatalog.get(idx))
  }

  val inv_swb6_001: bool = inv_swb6_001_ok(scene)
}
