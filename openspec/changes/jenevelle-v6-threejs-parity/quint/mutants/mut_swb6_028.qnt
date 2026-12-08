// Single-fault mutant for SWB6-028 (Atomic FrameEnvelope pre-GPU rejection)
// Fault: streams spans to the GPU one-by-one before validating trailing spans,
// so a corrupted final span still emits GPU calls for valid leading spans.
// Sibling subsystems (backend, loss) run unaltered to test cross-invariant isolation.

module mut_swb6_028 {
  import renderer_lifecycle_core.* from "../renderer_lifecycle"

  var envelope: EnvelopeState
  var backend: BackendState
  var loss: LossState

  type StreamAcc = { failed: bool, emittedCalls: int }

  // FAULT: emits a GPU call for every leading valid span before encountering an invalid span
  pure def submitEnvelopeStreaming(s: EnvelopeState, env: FrameEnvelope): EnvelopeState =
    if (env.rendererGen != s.rendererGen) {
      { ...s, lastFrameGpuCalls: 0, lastDecision: EnvRejectedGeneration }
    } else if (env.abiDigest != s.activeDigest) {
      { ...s, lastFrameGpuCalls: 0, lastDecision: EnvRejectedDigest }
    } else {
      val initAcc: StreamAcc = { failed: false, emittedCalls: 0 }
      val streamed = env.spans.foldl(initAcc, (acc, sp) =>
        if (acc.failed) acc
        else if (spanInBounds(sp, s.arenaSize)) { failed: false, emittedCalls: acc.emittedCalls + 1 }
        else { failed: true, emittedCalls: acc.emittedCalls }
      )
      if (streamed.failed) {
        {
          ...s,
          totalGpuCalls: s.totalGpuCalls + streamed.emittedCalls,
          lastFrameGpuCalls: streamed.emittedCalls,
          lastDecision: EnvRejectedBounds,
        }
      } else {
        {
          ...s,
          totalGpuCalls: s.totalGpuCalls + streamed.emittedCalls,
          lastFrameGpuCalls: streamed.emittedCalls,
          lastDecision: EnvSubmitted,
          submittedFrames: s.submittedFrames + 1,
        }
      }
    }

  action init: bool = all {
    envelope' = initEnvelopeState,
    backend' = initBackendState,
    loss' = initLossState,
  }

  action stepEnvelopeFaulty: bool = {
    nondet kind = 0.to(4).oneOf()
    all {
      envelope' = submitEnvelopeStreaming(envelope, makeEnvelope(kind, envelope.rendererGen)),
      backend' = backend,
      loss' = loss,
    }
  }

  action probeAndSelectBackend: bool = {
    nondet idx = hostProbeCatalog.keys().oneOf()
    all {
      envelope' = envelope,
      backend' = selectBackendValid(backend, hostProbeCatalog.get(idx)),
      loss' = loss,
    }
  }

  action commitSceneAsset: bool = {
    nondet aid = SCENE_ASSET_IDS.oneOf()
    all {
      envelope' = envelope,
      backend' = backend,
      loss' = commitAndQueueAsset(loss, aid),
    }
  }

  action loseDeviceContext: bool = all {
    not(loss.contextLost),
    envelope' = envelope,
    backend' = backend,
    loss' = triggerContextLoss(loss),
  }

  action restoreDeviceContext: bool = all {
    loss.contextLost,
    envelope' = envelope,
    backend' = backend,
    loss' = restoreContextValid(loss),
  }

  action deliverAsyncUpload: bool = all {
    loss.pendingUploads.size() > 0,
    {
      nondet t = loss.pendingUploads.oneOf()
      all {
        envelope' = envelope,
        backend' = backend,
        loss' = completeAsyncUploadValid(loss, t),
      }
    }
  }

  action submitRenderFrame: bool = {
    nondet offset = Set(0, 1).oneOf()
    val fGen = if (loss.gen - offset >= 1) loss.gen - offset else 1
    all {
      envelope' = envelope,
      backend' = backend,
      loss' = submitFrameWithGen(loss, fGen),
    }
  }

  action stepLoss: bool = any {
    commitSceneAsset,
    loseDeviceContext,
    restoreDeviceContext,
    deliverAsyncUpload,
    submitRenderFrame,
  }

  action step: bool = any {
    stepEnvelopeFaulty,
    probeAndSelectBackend,
    stepLoss,
  }

  val inv_swb6_028: bool = inv_swb6_028_ok(envelope)
  val inv_swb6_031: bool = inv_swb6_031_ok(backend)
  val inv_swb6_032: bool = inv_swb6_032_ok(loss)
}
