// Single-fault mutant for SWB6-032 (Device and context loss recovery)
// Fault: omits the renderer generation fence on async upload completion, allowing
// a pre-loss upload ticket to mutate GPU state after context loss and recreation.
// Sibling subsystems (envelope, backend) run unaltered to test cross-invariant isolation.

module mut_swb6_032 {
  import renderer_lifecycle_core.* from "../renderer_lifecycle"

  var envelope: EnvelopeState
  var backend: BackendState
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

  action init: bool = all {
    envelope' = initEnvelopeState,
    backend' = initBackendState,
    loss' = initLossState,
  }

  action submitFrameEnvelope: bool = {
    nondet kind = 0.to(4).oneOf()
    val env = makeEnvelope(kind, envelope.rendererGen)
    all {
      envelope' = submitEnvelopeAtomic(envelope, env, kind == 1),
      backend' = backend,
      loss' = loss,
    }
  }

  action advanceEnvelopeGen: bool = all {
    envelope' = { ...envelope, rendererGen: envelope.rendererGen + 1 },
    backend' = backend,
    loss' = loss,
  }

  action stepEnvelope: bool = any {
    submitFrameEnvelope,
    advanceEnvelopeGen,
  }

  action probeAndSelectBackend: bool = {
    nondet idx = hostProbeCatalog.keys().oneOf()
    all {
      envelope' = envelope,
      backend' = selectBackendValid(backend, hostProbeCatalog.get(idx)),
      loss' = loss,
    }
  }

  action commitAsset: bool = {
    nondet aid = SCENE_ASSET_IDS.oneOf()
    all {
      envelope' = envelope,
      backend' = backend,
      loss' = commitAndQueueAsset(loss, aid),
    }
  }

  action loseCtx: bool = all {
    not(loss.contextLost),
    envelope' = envelope,
    backend' = backend,
    loss' = triggerContextLoss(loss),
  }

  action restoreCtx: bool = all {
    loss.contextLost,
    envelope' = envelope,
    backend' = backend,
    loss' = restoreContextValid(loss),
  }

  action deliverUploadFaulty: bool = all {
    loss.pendingUploads.size() > 0,
    {
      nondet t = loss.pendingUploads.oneOf()
      all {
        envelope' = envelope,
        backend' = backend,
        loss' = completeAsyncUploadUnfenced(loss, t),
      }
    }
  }

  action stepLossFaulty: bool = any {
    commitAsset,
    loseCtx,
    restoreCtx,
    deliverUploadFaulty,
  }

  action step: bool = any {
    stepEnvelope,
    probeAndSelectBackend,
    stepLossFaulty,
  }

  val inv_swb6_028: bool = inv_swb6_028_ok(envelope)
  val inv_swb6_031: bool = inv_swb6_031_ok(backend)
  val inv_swb6_032: bool = inv_swb6_032_ok(loss)
}
