// Single-fault mutant for SWB6-031 (Qualified backend fallback selection)
// Fault: omits software-adapter exclusion in WebGPU qualification, accepting a
// software rasterizer WebGPU adapter instead of falling back to WebGL2.
// Sibling subsystems (envelope, loss) run unaltered to test cross-invariant isolation.

module mut_swb6_031 {
  import renderer_lifecycle_core.* from "../renderer_lifecycle"

  var envelope: EnvelopeState
  var backend: BackendState
  var loss: LossState

  // FAULT: omits not(p.webgpuSoftwareAdapter) check
  pure def selectBackendAllowSoftware(s: BackendState, p: HostProbe): BackendState =
    if (p.webgpuAvailable and p.webgpuDeviceOk) {
      {
        ...s,
        probed: true,
        probe: p,
        selected: BackendWebGPU,
        reason: ReasonNone,
        qualifiedHardwareEvidence: true,
      }
    } else {
      selectBackendValid(s, p)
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

  action stepBackendFaulty: bool = {
    nondet idx = hostProbeCatalog.keys().oneOf()
    all {
      envelope' = envelope,
      backend' = selectBackendAllowSoftware(backend, hostProbeCatalog.get(idx)),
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
    stepEnvelope,
    stepBackendFaulty,
    stepLoss,
  }

  val inv_swb6_028: bool = inv_swb6_028_ok(envelope)
  val inv_swb6_031: bool = inv_swb6_031_ok(backend)
  val inv_swb6_032: bool = inv_swb6_032_ok(loss)
}
