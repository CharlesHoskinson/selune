// Single-fault mutant for SWB6-032 (Device and context loss recovery)
// Fault: omits the renderer generation fence on async upload completion, allowing
// a pre-loss upload ticket to mutate GPU state after context loss and recreation.

module mut_swb6_032 {
  import renderer_lifecycle_core.* from "../renderer_lifecycle"

  var loss: LossState

  // FAULT: ignores t.ticketGen != s.gen when context is active
  pure def completeAsyncUploadUnfenced(s: LossState, t: UploadTicket): LossState = {
    val rem = s.pendingUploads.exclude(Set(t))
    if (not(s.contextLost)) {
      val stale = t.ticketGen != s.gen
      {
        ...s,
        gpuAssets: s.gpuAssets.union(Set(t.assetId)),
        gpuAssetsGen: t.ticketGen,
        pendingUploads: rem,
        staleMutationCount: if (stale) s.staleMutationCount + 1 else s.staleMutationCount,
      }
    } else {
      {
        ...s,
        pendingUploads: rem,
        staleUploadsRejected: s.staleUploadsRejected + 1,
      }
    }
  }

  action init: bool = loss' = initLossState

  action commitAsset: bool = {
    nondet aid = SCENE_ASSET_IDS.oneOf()
    loss' = commitAndQueueAsset(loss, aid)
  }

  action loseCtx: bool = all {
    not(loss.contextLost),
    loss' = triggerContextLoss(loss),
  }

  action restoreCtx: bool = all {
    loss.contextLost,
    loss' = restoreContextValid(loss),
  }

  action deliverUploadFaulty: bool = all {
    loss.pendingUploads.size() > 0,
    {
      nondet t = loss.pendingUploads.oneOf()
      loss' = completeAsyncUploadUnfenced(loss, t)
    }
  }

  action step: bool = any {
    commitAsset,
    loseCtx,
    restoreCtx,
    deliverUploadFaulty,
  }

  val inv_swb6_032: bool = inv_swb6_032_ok(loss)
}
