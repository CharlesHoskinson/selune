// Jenevelle v6 L1/L3m Quint Models: FrameEnvelope Rejection, Backend Fallback, and Loss Recovery
// Covers: SWB6-028 (L3m), SWB6-031 (L1), SWB6-032 (L1)

module renderer_lifecycle_core {
  // =========================================================================
  // SWB6-028: Atomic FrameEnvelope pre-GPU rejection
  // =========================================================================
  pure val ARENA_SIZE: int = 1024
  pure val ACTIVE_ABI_DIGEST: int = 4242

  type CmdSpan = { offset: int, length: int }

  type FrameEnvelope = {
    spans: List[CmdSpan],
    abiDigest: int,
    rendererGen: int,
  }

  type EnvelopeDecision =
    | EnvIdle
    | EnvSubmitted
    | EnvRejectedBounds
    | EnvRejectedDigest
    | EnvRejectedGeneration

  type EnvelopeState = {
    arenaSize: int,
    activeDigest: int,
    rendererGen: int,
    totalGpuCalls: int,
    lastFrameGpuCalls: int,
    lastDecision: EnvelopeDecision,
    submittedFrames: int,
    rejectedCorruptFinalSpanFrames: int,
    rejectedDigestFrames: int,
    rejectedStaleGenFrames: int,
  }

  pure val initEnvelopeState: EnvelopeState = {
    arenaSize: ARENA_SIZE,
    activeDigest: ACTIVE_ABI_DIGEST,
    rendererGen: 1,
    totalGpuCalls: 0,
    lastFrameGpuCalls: 0,
    lastDecision: EnvIdle,
    submittedFrames: 0,
    rejectedCorruptFinalSpanFrames: 0,
    rejectedDigestFrames: 0,
    rejectedStaleGenFrames: 0,
  }

  pure def spanInBounds(sp: CmdSpan, arenaSize: int): bool = and {
    sp.offset >= 0,
    sp.length >= 0,
    sp.offset <= arenaSize,
    sp.length <= arenaSize - sp.offset,
  }

  pure def allSpansInBounds(spans: List[CmdSpan], arenaSize: int): bool =
    spans.foldl(true, (ok, sp) => ok and spanInBounds(sp, arenaSize))

  pure def makeEnvelope(kind: int, curGen: int): FrameEnvelope =
    if (kind == 0) {
      // Valid 3-span envelope
      {
        spans: List(
          { offset: 0, length: 256 },
          { offset: 256, length: 256 },
          { offset: 512, length: 128 },
        ),
        abiDigest: ACTIVE_ABI_DIGEST,
        rendererGen: curGen,
      }
    } else if (kind == 1) {
      // Negative control: 2 valid leading spans + corrupted final span exceeding arenaSize
      {
        spans: List(
          { offset: 0, length: 256 },
          { offset: 256, length: 256 },
          { offset: 900, length: 256 },
        ),
        abiDigest: ACTIVE_ABI_DIGEST,
        rendererGen: curGen,
      }
    } else if (kind == 2) {
      // Negative offset in trailing span
      {
        spans: List(
          { offset: 0, length: 64 },
          { offset: -8, length: 64 },
        ),
        abiDigest: ACTIVE_ABI_DIGEST,
        rendererGen: curGen,
      }
    } else if (kind == 3) {
      // ABI digest mismatch
      {
        spans: List(
          { offset: 0, length: 128 },
          { offset: 128, length: 128 },
        ),
        abiDigest: 9999,
        rendererGen: curGen,
      }
    } else {
      // Stale renderer generation
      {
        spans: List(
          { offset: 0, length: 128 },
          { offset: 128, length: 128 },
        ),
        abiDigest: ACTIVE_ABI_DIGEST,
        rendererGen: curGen - 1,
      }
    }

  pure def submitEnvelopeAtomic(s: EnvelopeState, env: FrameEnvelope, isCorruptFinal: bool): EnvelopeState =
    if (env.rendererGen != s.rendererGen) {
      {
        ...s,
        lastFrameGpuCalls: 0,
        lastDecision: EnvRejectedGeneration,
        rejectedStaleGenFrames: s.rejectedStaleGenFrames + 1,
      }
    } else if (env.abiDigest != s.activeDigest) {
      {
        ...s,
        lastFrameGpuCalls: 0,
        lastDecision: EnvRejectedDigest,
        rejectedDigestFrames: s.rejectedDigestFrames + 1,
      }
    } else if (not(allSpansInBounds(env.spans, s.arenaSize))) {
      {
        ...s,
        lastFrameGpuCalls: 0,
        lastDecision: EnvRejectedBounds,
        rejectedCorruptFinalSpanFrames:
          if (isCorruptFinal) s.rejectedCorruptFinalSpanFrames + 1
          else s.rejectedCorruptFinalSpanFrames,
      }
    } else {
      val calls = env.spans.length()
      {
        ...s,
        totalGpuCalls: s.totalGpuCalls + calls,
        lastFrameGpuCalls: calls,
        lastDecision: EnvSubmitted,
        submittedFrames: s.submittedFrames + 1,
      }
    }

  pure def inv_swb6_028_ok(s: EnvelopeState): bool = {
    val rejected =
      s.lastDecision == EnvRejectedBounds or
      s.lastDecision == EnvRejectedDigest or
      s.lastDecision == EnvRejectedGeneration
    and {
      rejected implies s.lastFrameGpuCalls == 0,
      (s.lastDecision == EnvSubmitted) implies s.lastFrameGpuCalls > 0,
      s.totalGpuCalls >= 0,
    }
  }

  // =========================================================================
  // SWB6-031: Qualified backend fallback selection
  // =========================================================================
  type HostProbe = {
    webgpuAvailable: bool,
    webgpuSoftwareAdapter: bool,
    webgpuDeviceOk: bool,
    webgl2Available: bool,
    webgl2ContextOk: bool,
  }

  type BackendKind =
    | BackendUnselected
    | BackendWebGPU
    | BackendWebGL2
    | BackendStaticCheckpoint

  type FallbackReason =
    | ReasonNone
    | ReasonWebGpuUnavailable
    | ReasonWebGpuSoftwareAdapter
    | ReasonWebGpuDeviceFailed
    | ReasonAllGpuBackendsUnavailable

  type BackendState = {
    probed: bool,
    probe: HostProbe,
    selected: BackendKind,
    reason: FallbackReason,
    qualifiedHardwareEvidence: bool,
    seenWebGpuHardware: bool,
    seenSoftwareFallback: bool,
    seenDeviceFailFallback: bool,
    seenStaticFallback: bool,
  }

  pure val defaultProbe: HostProbe = {
    webgpuAvailable: false,
    webgpuSoftwareAdapter: false,
    webgpuDeviceOk: false,
    webgl2Available: false,
    webgl2ContextOk: false,
  }

  pure val initBackendState: BackendState = {
    probed: false,
    probe: defaultProbe,
    selected: BackendUnselected,
    reason: ReasonNone,
    qualifiedHardwareEvidence: false,
    seenWebGpuHardware: false,
    seenSoftwareFallback: false,
    seenDeviceFailFallback: false,
    seenStaticFallback: false,
  }

  pure def webgpuQualified(p: HostProbe): bool =
    p.webgpuAvailable and not(p.webgpuSoftwareAdapter) and p.webgpuDeviceOk

  pure def webgl2Qualified(p: HostProbe): bool =
    p.webgl2Available and p.webgl2ContextOk

  pure val hostProbeCatalog: int -> HostProbe = Map(
    // 0: Qualified hardware WebGPU
    0 -> {
      webgpuAvailable: true, webgpuSoftwareAdapter: false, webgpuDeviceOk: true,
      webgl2Available: true, webgl2ContextOk: true,
    },
    // 1: Software WebGPU adapter (e.g. SwiftShader) + qualified WebGL2
    1 -> {
      webgpuAvailable: true, webgpuSoftwareAdapter: true, webgpuDeviceOk: true,
      webgl2Available: true, webgl2ContextOk: true,
    },
    // 2: Hardware WebGPU adapter present, but requestDevice fails + qualified WebGL2
    2 -> {
      webgpuAvailable: true, webgpuSoftwareAdapter: false, webgpuDeviceOk: false,
      webgl2Available: true, webgl2ContextOk: true,
    },
    // 3: WebGPU unavailable + qualified WebGL2
    3 -> {
      webgpuAvailable: false, webgpuSoftwareAdapter: false, webgpuDeviceOk: false,
      webgl2Available: true, webgl2ContextOk: true,
    },
    // 4: Software WebGPU and WebGL2 unavailable -> static checkpoint
    4 -> {
      webgpuAvailable: true, webgpuSoftwareAdapter: true, webgpuDeviceOk: true,
      webgl2Available: false, webgl2ContextOk: false,
    },
    // 5: Neither WebGPU nor WebGL2 context available -> static checkpoint
    5 -> {
      webgpuAvailable: false, webgpuSoftwareAdapter: false, webgpuDeviceOk: false,
      webgl2Available: true, webgl2ContextOk: false,
    },
  )

  pure def selectBackendValid(s: BackendState, p: HostProbe): BackendState =
    if (webgpuQualified(p)) {
      {
        ...s,
        probed: true,
        probe: p,
        selected: BackendWebGPU,
        reason: ReasonNone,
        qualifiedHardwareEvidence: true,
        seenWebGpuHardware: true,
      }
    } else if (webgl2Qualified(p)) {
      val rsn =
        if (not(p.webgpuAvailable)) ReasonWebGpuUnavailable
        else if (p.webgpuSoftwareAdapter) ReasonWebGpuSoftwareAdapter
        else ReasonWebGpuDeviceFailed
      {
        ...s,
        probed: true,
        probe: p,
        selected: BackendWebGL2,
        reason: rsn,
        qualifiedHardwareEvidence: true,
        seenSoftwareFallback: s.seenSoftwareFallback or (rsn == ReasonWebGpuSoftwareAdapter),
        seenDeviceFailFallback: s.seenDeviceFailFallback or (rsn == ReasonWebGpuDeviceFailed),
      }
    } else {
      {
        ...s,
        probed: true,
        probe: p,
        selected: BackendStaticCheckpoint,
        reason: ReasonAllGpuBackendsUnavailable,
        qualifiedHardwareEvidence: false,
        seenStaticFallback: true,
      }
    }

  pure def inv_swb6_031_ok(s: BackendState): bool =
    s.probed implies and {
      s.selected != BackendUnselected,
      (s.selected == BackendWebGPU) implies
        (webgpuQualified(s.probe) and s.reason == ReasonNone),
      s.probe.webgpuSoftwareAdapter implies (s.selected != BackendWebGPU),
      (s.probe.webgpuAvailable and not(s.probe.webgpuDeviceOk)) implies
        (s.selected != BackendWebGPU),
      (s.selected == BackendWebGL2) implies and {
        webgl2Qualified(s.probe),
        not(webgpuQualified(s.probe)),
        s.reason != ReasonNone,
      },
      (s.selected == BackendStaticCheckpoint) implies and {
        not(webgpuQualified(s.probe)),
        not(webgl2Qualified(s.probe)),
        s.reason == ReasonAllGpuBackendsUnavailable,
        not(s.qualifiedHardwareEvidence),
      },
      s.qualifiedHardwareEvidence implies (
        (s.selected == BackendWebGPU and webgpuQualified(s.probe)) or
        (s.selected == BackendWebGL2 and webgl2Qualified(s.probe))
      ),
    }

  // =========================================================================
  // SWB6-032: Device and context loss recovery
  // =========================================================================
  pure val SCENE_ASSET_IDS: Set[int] = Set(1, 2, 3)

  type UploadTicket = { assetId: int, ticketGen: int }

  type LossState = {
    gen: int,
    prevGen: int,
    contextLost: bool,
    committedAssets: Set[int],
    gpuAssets: Set[int],
    gpuAssetsGen: int,
    pendingUploads: Set[UploadTicket],
    lossCount: int,
    restorationsCompleted: int,
    staleUploadsRejected: int,
    staleSubmissionsRejected: int,
    staleMutationCount: int,
  }

  pure val initLossState: LossState = {
    gen: 1,
    prevGen: 1,
    contextLost: false,
    committedAssets: Set(1),
    gpuAssets: Set(1),
    gpuAssetsGen: 1,
    pendingUploads: Set(),
    lossCount: 0,
    restorationsCompleted: 0,
    staleUploadsRejected: 0,
    staleSubmissionsRejected: 0,
    staleMutationCount: 0,
  }

  pure def commitAndQueueAsset(s: LossState, assetId: int): LossState =
    if (s.contextLost) {
      {
        ...s,
        committedAssets: s.committedAssets.union(Set(assetId)),
      }
    } else {
      {
        ...s,
        committedAssets: s.committedAssets.union(Set(assetId)),
        gpuAssets: s.gpuAssets.union(Set(assetId)),
        gpuAssetsGen: s.gen,
        pendingUploads: s.pendingUploads.union(Set({ assetId: assetId, ticketGen: s.gen })),
      }
    }

  pure def triggerContextLoss(s: LossState): LossState = {
    ...s,
    prevGen: s.gen,
    gen: s.gen + 1,
    contextLost: true,
    gpuAssets: Set(),
    gpuAssetsGen: s.gen + 1,
    lossCount: s.lossCount + 1,
  }

  pure def restoreContextValid(s: LossState): LossState = {
    ...s,
    contextLost: false,
    gpuAssets: s.committedAssets,
    gpuAssetsGen: s.gen,
    restorationsCompleted: s.restorationsCompleted + 1,
  }

  pure def completeAsyncUploadValid(s: LossState, t: UploadTicket): LossState = {
    val rem = s.pendingUploads.exclude(Set(t))
    if (not(s.contextLost) and t.ticketGen == s.gen) {
      {
        ...s,
        gpuAssets: s.gpuAssets.union(Set(t.assetId)),
        gpuAssetsGen: s.gen,
        pendingUploads: rem,
      }
    } else {
      {
        ...s,
        pendingUploads: rem,
        staleUploadsRejected: s.staleUploadsRejected + 1,
      }
    }
  }

  pure def submitFrameWithGen(s: LossState, frameGen: int): LossState =
    if (not(s.contextLost) and frameGen == s.gen) {
      s
    } else {
      {
        ...s,
        staleSubmissionsRejected: s.staleSubmissionsRejected + 1,
      }
    }

  pure def inv_swb6_032_ok(s: LossState): bool = and {
    s.gen >= 1,
    s.gen >= s.prevGen,
    s.gen == 1 + s.lossCount,
    s.contextLost implies s.gpuAssets.size() == 0,
    not(s.contextLost) implies (s.committedAssets.subseteq(s.gpuAssets) and s.gpuAssetsGen == s.gen),
    s.staleMutationCount == 0,
  }
}

module renderer_lifecycle {
  import renderer_lifecycle_core.*

  var envelope: EnvelopeState
  var backend: BackendState
  var loss: LossState

  action init: bool = all {
    envelope' = initEnvelopeState,
    backend' = initBackendState,
    loss' = initLossState,
  }

  // SWB6-028 actions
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

  // SWB6-031 actions
  action probeAndSelectBackend: bool = {
    nondet idx = hostProbeCatalog.keys().oneOf()
    all {
      envelope' = envelope,
      backend' = selectBackendValid(backend, hostProbeCatalog.get(idx)),
      loss' = loss,
    }
  }

  // SWB6-032 actions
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

  action stepEnvelope: bool = any {
    submitFrameEnvelope,
    advanceEnvelopeGen,
  }

  action stepBackend: bool = probeAndSelectBackend

  action stepLoss: bool = any {
    commitSceneAsset,
    loseDeviceContext,
    restoreDeviceContext,
    deliverAsyncUpload,
    submitRenderFrame,
  }

  action step: bool = any {
    stepEnvelope,
    stepBackend,
    stepLoss,
  }

  // Safety invariants
  val inv_swb6_028: bool = inv_swb6_028_ok(envelope)
  val inv_swb6_031: bool = inv_swb6_031_ok(backend)
  val inv_swb6_032: bool = inv_swb6_032_ok(loss)

  // Reachable positive witnesses
  val witness_swb6_028: bool = and {
    envelope.submittedFrames >= 1,
    envelope.rejectedCorruptFinalSpanFrames >= 1,
    envelope.lastDecision == EnvRejectedBounds,
    envelope.lastFrameGpuCalls == 0,
  }

  val witness_swb6_031: bool = and {
    backend.probed,
    backend.seenSoftwareFallback,
    backend.seenDeviceFailFallback,
    backend.seenStaticFallback,
  }

  val witness_swb6_032: bool = and {
    loss.lossCount >= 1,
    loss.restorationsCompleted >= 1,
    not(loss.contextLost),
    loss.committedAssets.size() >= 1,
    loss.gpuAssets == loss.committedAssets,
    loss.staleUploadsRejected >= 1,
  }
}
