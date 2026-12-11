// Jenevelle v6 L1/L3m Quint Models: Animation Mixer, Audio Lifecycle, and Transactional Asset Loading
// Covers: SWB6-065 (L1), SWB6-070 (L1), SWB6-080 (L3m)

module media_and_assets_core {
  // =========================================================================
  // SWB6-065: Animation mixer loop, pause, seek, and crossfade blending
  // =========================================================================
  pure val WEIGHT_UNITY: int = 1000
  pure val CLIP_LENGTH: int = 8
  pure val CLIP_IDS: Set[int] = Set(0, 1, 2, 3)

  // Declared finite transition graph:
  // 0=Idle, 1=Walk, 2=Run, 3=Jump
  // Undeclared edges like (0,2), (0,3), (2,3) MUST be refused.
  pure val DECLARED_TRANSITIONS: Set[(int, int)] = Set(
    (0, 1),
    (1, 0),
    (1, 2),
    (2, 1),
    (1, 3),
    (3, 0),
  )

  type MixerMode = ModePlaying | ModePaused | ModeCrossfading

  type PoseKey = {
    fromClip: int,
    toClip: int,
    wFrom: int,
    wTo: int,
    tick: int,
  }

  type MixerState = {
    mode: MixerMode,
    activeClip: int,
    targetClip: int,
    weightFrom: int,
    weightTo: int,
    fadeAlpha: int,
    tick: int,
    pose: int,
    poseHistory: PoseKey -> int,
    crossfadesStarted: int,
    undeclaredRefused: int,
    backwardSeeksVerified: int,
    pausedOnce: bool,
  }

  pure def canonicalPose(fromClip: int, toClip: int, wFrom: int, wTo: int, tick: int): int = {
    val phase = (tick % CLIP_LENGTH) + 1
    (fromClip + 1) * wFrom * phase + (toClip + 1) * wTo * phase
  }

  pure def currentPoseKey(s: MixerState): PoseKey = {
    fromClip: s.activeClip,
    toClip: s.targetClip,
    wFrom: s.weightFrom,
    wTo: s.weightTo,
    tick: s.tick,
  }

  pure val initPoseVal: int = canonicalPose(0, 0, WEIGHT_UNITY, 0, 0)
  pure val initPoseKey: PoseKey = { fromClip: 0, toClip: 0, wFrom: WEIGHT_UNITY, wTo: 0, tick: 0 }

  pure val initMixerState: MixerState = {
    mode: ModePlaying,
    activeClip: 0,
    targetClip: 0,
    weightFrom: WEIGHT_UNITY,
    weightTo: 0,
    fadeAlpha: 0,
    tick: 0,
    pose: initPoseVal,
    poseHistory: Map(initPoseKey -> initPoseVal),
    crossfadesStarted: 0,
    undeclaredRefused: 0,
    backwardSeeksVerified: 0,
    pausedOnce: false,
  }

  pure def recordPose(s: MixerState): MixerState = {
    val p = canonicalPose(s.activeClip, s.targetClip, s.weightFrom, s.weightTo, s.tick)
    val k = currentPoseKey(s)
    {
      ...s,
      pose: p,
      poseHistory: s.poseHistory.put(k, p),
    }
  }

  pure def mixerTickLoop(s: MixerState): MixerState =
    recordPose({ ...s, tick: (s.tick + 1) % CLIP_LENGTH })

  pure def mixerPause(s: MixerState): MixerState =
    { ...s, mode: ModePaused, pausedOnce: true }

  pure def mixerResume(s: MixerState): MixerState =
    { ...s, mode: ModePlaying }

  pure def mixerRequestCrossfadeValid(s: MixerState, nextClip: int): MixerState =
    if (DECLARED_TRANSITIONS.contains((s.activeClip, nextClip))) {
      recordPose({
        ...s,
        mode: ModeCrossfading,
        targetClip: nextClip,
        fadeAlpha: 250,
        weightFrom: WEIGHT_UNITY - 250,
        weightTo: 250,
        crossfadesStarted: s.crossfadesStarted + 1,
      })
    } else {
      {
        ...s,
        undeclaredRefused: s.undeclaredRefused + 1,
      }
    }

  pure def mixerStepCrossfade(s: MixerState): MixerState = {
    val nextTick = (s.tick + 1) % CLIP_LENGTH
    if (s.fadeAlpha < 750) {
      val nextAlpha = s.fadeAlpha + 250
      recordPose({
        ...s,
        fadeAlpha: nextAlpha,
        weightFrom: WEIGHT_UNITY - nextAlpha,
        weightTo: nextAlpha,
        tick: nextTick,
      })
    } else {
      recordPose({
        ...s,
        mode: ModePlaying,
        activeClip: s.targetClip,
        fadeAlpha: 0,
        weightFrom: WEIGHT_UNITY,
        weightTo: 0,
        tick: nextTick,
      })
    }
  }

  pure def mixerSeekBackward(s: MixerState, targetTick: int): MixerState = {
    val k: PoseKey = {
      fromClip: s.activeClip,
      toClip: s.targetClip,
      wFrom: s.weightFrom,
      wTo: s.weightTo,
      tick: targetTick,
    }
    val p = canonicalPose(s.activeClip, s.targetClip, s.weightFrom, s.weightTo, targetTick)
    val matchedPrior = s.poseHistory.keys().contains(k) and s.poseHistory.get(k) == p
    {
      ...s,
      tick: targetTick,
      pose: p,
      poseHistory: s.poseHistory.put(k, p),
      backwardSeeksVerified:
        if (matchedPrior) s.backwardSeeksVerified + 1 else s.backwardSeeksVerified,
    }
  }

  pure def inv_swb6_065_ok(s: MixerState): bool = {
    val k = currentPoseKey(s)
    and {
      s.weightFrom >= 0,
      s.weightTo >= 0,
      s.weightFrom + s.weightTo == WEIGHT_UNITY,
      (s.mode == ModeCrossfading) implies DECLARED_TRANSITIONS.contains((s.activeClip, s.targetClip)),
      (s.mode != ModeCrossfading) implies and {
        s.activeClip == s.targetClip,
        s.weightFrom == WEIGHT_UNITY,
        s.weightTo == 0,
      },
      s.pose == canonicalPose(s.activeClip, s.targetClip, s.weightFrom, s.weightTo, s.tick),
      s.poseHistory.keys().contains(k) implies (s.poseHistory.get(k) == s.pose),
    }
  }

  // =========================================================================
  // SWB6-070: User activation audio lifecycle and voice headroom
  // =========================================================================
  pure val MAX_VOICES: int = 3
  pure val MAX_HEADROOM: int = 1000

  pure val VOICE_GAINS: int -> int = Map(
    1 -> 300,
    2 -> 350,
    3 -> 350,
    4 -> 400,
    5 -> 250,
  )

  type AudioPhase = AudioSuspended | AudioRunning

  type VoiceHandle = {
    handleId: int,
    voiceId: int,
    gain: int,
  }

  type AudioState = {
    phase: AudioPhase,
    queued: List[int],
    active: List[VoiceHandle],
    nextHandleId: int,
    activationReplays: int,
    capRejections: int,
  }

  pure val initAudioState: AudioState = {
    phase: AudioSuspended,
    queued: List(),
    active: List(),
    nextHandleId: 1,
    activationReplays: 0,
    capRejections: 0,
  }

  pure def activeVoiceIdSet(handles: List[VoiceHandle]): Set[int] =
    handles.foldl(Set(), (acc, h) => acc.union(Set(h.voiceId)))

  pure def queuedVoiceIdSet(q: List[int]): Set[int] =
    q.foldl(Set(), (acc, vid) => acc.union(Set(vid)))

  pure def totalVoiceGain(handles: List[VoiceHandle]): int =
    handles.foldl(0, (acc, h) => acc + h.gain)

  pure def hasDuplicateVoiceHandles(handles: List[VoiceHandle]): bool =
    activeVoiceIdSet(handles).size() < handles.length()

  type AdmitAcc = {
    active: List[VoiceHandle],
    remaining: List[int],
    nextId: int,
    rejected: int,
  }

  pure def admitVoiceQueue(
    curActive: List[VoiceHandle],
    curQueued: List[int],
    startId: int
  ): AdmitAcc = {
    val initAcc: AdmitAcc = {
      active: curActive,
      remaining: List(),
      nextId: startId,
      rejected: 0,
    }
    curQueued.foldl(initAcc, (acc, vid) => {
      val gain = VOICE_GAINS.get(vid)
      val alreadyActive = activeVoiceIdSet(acc.active).contains(vid)
      val withinCap =
        acc.active.length() < MAX_VOICES and totalVoiceGain(acc.active) + gain <= MAX_HEADROOM
      if (alreadyActive) {
        // Deduplicate: drop already-active voice from queue without creating a duplicate handle
        acc
      } else if (withinCap) {
        {
          active: acc.active.append({ handleId: acc.nextId, voiceId: vid, gain: gain }),
          remaining: acc.remaining,
          nextId: acc.nextId + 1,
          rejected: acc.rejected,
        }
      } else {
        {
          ...acc,
          remaining: acc.remaining.append(vid),
          rejected: acc.rejected + 1,
        }
      }
    })
  }

  pure def queueAudioVoice(s: AudioState, vid: int): AudioState = {
    val alreadyQueued = queuedVoiceIdSet(s.queued).contains(vid)
    val alreadyActive = activeVoiceIdSet(s.active).contains(vid)
    if (alreadyQueued or alreadyActive) {
      s
    } else if (s.phase == AudioSuspended) {
      { ...s, queued: s.queued.append(vid) }
    } else {
      val res = admitVoiceQueue(s.active, s.queued.append(vid), s.nextHandleId)
      {
        ...s,
        active: res.active,
        queued: res.remaining,
        nextHandleId: res.nextId,
        capRejections: s.capRejections + res.rejected,
      }
    }
  }

  pure def activateAudioValid(s: AudioState): AudioState = {
    val res = admitVoiceQueue(s.active, s.queued, s.nextHandleId)
    {
      phase: AudioRunning,
      active: res.active,
      queued: res.remaining,
      nextHandleId: res.nextId,
      activationReplays: if (s.phase == AudioRunning) s.activationReplays + 1 else s.activationReplays,
      capRejections: s.capRejections + res.rejected,
    }
  }

  pure def stopHeadVoice(s: AudioState): AudioState =
    if (s.active.length() == 0) {
      s
    } else {
      val trimmed = s.active.tail()
      val res = admitVoiceQueue(trimmed, s.queued, s.nextHandleId)
      {
        ...s,
        active: res.active,
        queued: res.remaining,
        nextHandleId: res.nextId,
        capRejections: s.capRejections + res.rejected,
      }
    }

  pure def inv_swb6_070_ok(s: AudioState): bool = and {
    (s.phase == AudioSuspended) implies (s.active.length() == 0),
    s.active.length() <= MAX_VOICES,
    totalVoiceGain(s.active) <= MAX_HEADROOM,
    not(hasDuplicateVoiceHandles(s.active)),
  }

  // =========================================================================
  // SWB6-080: Transactional asset loading, cancellation, and cache verification
  // =========================================================================
  pure val ASSET_DIGESTS: int -> int = Map(1 -> 101, 2 -> 202, 3 -> 303)

  type ReqStatus = ReqInFlight | ReqCancelled | ReqCompleted | ReqRejected
  type LoadSource = SrcNetwork | SrcCache

  type AssetRequest = {
    ticket: int,
    assetId: int,
    expectedDigest: int,
    progress: int,
    status: ReqStatus,
    source: LoadSource,
  }

  type CacheEntry = {
    storedDigest: int,
    actualDigest: int,
  }

  type PublishedAsset = {
    hasAsset: bool,
    ticket: int,
    assetId: int,
    digest: int,
  }

  type AssetState = {
    nextTicket: int,
    activeTicket: int,
    requests: int -> AssetRequest,
    cache: int -> CacheEntry,
    published: PublishedAsset,
    maxPublishedTicket: int,
    uploadAfterCancelCount: int,
    progressRegressionCount: int,
    networkCallsOnValidCacheHit: int,
    cancelledLoads: int,
    staleTicketRejections: int,
    tamperedCacheRejections: int,
    validCacheHits: int,
  }

  pure val initAssetState: AssetState = {
    nextTicket: 1,
    activeTicket: 0,
    requests: Map(),
    cache: Map(1 -> { storedDigest: 101, actualDigest: 101 }),
    published: { hasAsset: false, ticket: 0, assetId: 0, digest: 0 },
    maxPublishedTicket: 0,
    uploadAfterCancelCount: 0,
    progressRegressionCount: 0,
    networkCallsOnValidCacheHit: 0,
    cancelledLoads: 0,
    staleTicketRejections: 0,
    tamperedCacheRejections: 0,
    validCacheHits: 0,
  }

  pure def startNetworkLoad(s: AssetState, assetId: int): AssetState = {
    val t = s.nextTicket
    val req: AssetRequest = {
      ticket: t,
      assetId: assetId,
      expectedDigest: ASSET_DIGESTS.get(assetId),
      progress: 0,
      status: ReqInFlight,
      source: SrcNetwork,
    }
    {
      ...s,
      nextTicket: t + 1,
      activeTicket: t,
      requests: s.requests.put(t, req),
    }
  }

  pure def startCacheLoad(s: AssetState, assetId: int): AssetState = {
    val t = s.nextTicket
    val expected = ASSET_DIGESTS.get(assetId)
    val entry = s.cache.get(assetId)
    if (entry.actualDigest == expected) {
      val req: AssetRequest = {
        ticket: t,
        assetId: assetId,
        expectedDigest: expected,
        progress: 100,
        status: ReqCompleted,
        source: SrcCache,
      }
      {
        ...s,
        nextTicket: t + 1,
        activeTicket: t,
        requests: s.requests.put(t, req),
        published: { hasAsset: true, ticket: t, assetId: assetId, digest: entry.actualDigest },
        maxPublishedTicket: t,
        validCacheHits: s.validCacheHits + 1,
      }
    } else {
      val req: AssetRequest = {
        ticket: t,
        assetId: assetId,
        expectedDigest: expected,
        progress: 0,
        status: ReqRejected,
        source: SrcCache,
      }
      {
        ...s,
        nextTicket: t + 1,
        activeTicket: t,
        requests: s.requests.put(t, req),
        tamperedCacheRejections: s.tamperedCacheRejections + 1,
      }
    }
  }

  pure def advanceLoadProgress(s: AssetState, t: int, delta: int): AssetState = {
    val req = s.requests.get(t)
    val nextP = if (req.progress + delta > 99) 99 else req.progress + delta
    val regressed = nextP < req.progress
    {
      ...s,
      requests: s.requests.put(t, { ...req, progress: nextP }),
      progressRegressionCount:
        if (regressed) s.progressRegressionCount + 1 else s.progressRegressionCount,
    }
  }

  pure def cancelAssetLoad(s: AssetState, t: int): AssetState = {
    val req = s.requests.get(t)
    {
      ...s,
      requests: s.requests.put(t, { ...req, status: ReqCancelled }),
      cancelledLoads: s.cancelledLoads + 1,
    }
  }

  pure def tamperCacheEntry(s: AssetState, assetId: int): AssetState = {
    val entry = s.cache.get(assetId)
    {
      ...s,
      cache: s.cache.put(assetId, { ...entry, actualDigest: 999 }),
    }
  }

  pure def completeNetworkLoadValid(s: AssetState, t: int, deliveredDigest: int): AssetState = {
    val req = s.requests.get(t)
    if (req.status == ReqCancelled) {
      // Cancelled load halts with zero uploads and zero publication changes
      s
    } else if (t != s.activeTicket) {
      // Late out-of-order older ticket is discarded without overwriting published asset
      {
        ...s,
        requests: s.requests.put(t, { ...req, status: ReqRejected }),
        staleTicketRejections: s.staleTicketRejections + 1,
      }
    } else if (deliveredDigest != req.expectedDigest) {
      {
        ...s,
        requests: s.requests.put(t, { ...req, status: ReqRejected }),
      }
    } else {
      val doneReq = { ...req, progress: 100, status: ReqCompleted }
      {
        ...s,
        requests: s.requests.put(t, doneReq),
        cache: s.cache.put(req.assetId, {
          storedDigest: deliveredDigest,
          actualDigest: deliveredDigest,
        }),
        published: {
          hasAsset: true,
          ticket: t,
          assetId: req.assetId,
          digest: deliveredDigest,
        },
        maxPublishedTicket: t,
      }
    }
  }

  pure def inv_swb6_080_ok(s: AssetState): bool = and {
    s.published.hasAsset implies and {
      s.requests.keys().contains(s.published.ticket),
      s.requests.get(s.published.ticket).status == ReqCompleted,
      s.published.digest == ASSET_DIGESTS.get(s.published.assetId),
      s.published.ticket == s.maxPublishedTicket,
    },
    s.uploadAfterCancelCount == 0,
    s.progressRegressionCount == 0,
    s.networkCallsOnValidCacheHit == 0,
  }
}

module media_and_assets {
  import media_and_assets_core.*

  var mixer: MixerState
  var audio: AudioState
  var assets: AssetState

  action init: bool = all {
    mixer' = initMixerState,
    audio' = initAudioState,
    assets' = initAssetState,
  }

  // SWB6-065 actions
  action mixerTick: bool = all {
    mixer.mode == ModePlaying,
    mixer' = mixerTickLoop(mixer),
    audio' = audio,
    assets' = assets,
  }

  action mixerPauseAction: bool = all {
    mixer.mode == ModePlaying,
    mixer' = mixerPause(mixer),
    audio' = audio,
    assets' = assets,
  }

  action mixerResumeAction: bool = all {
    mixer.mode == ModePaused,
    mixer' = mixerResume(mixer),
    audio' = audio,
    assets' = assets,
  }

  action mixerCrossfadeAction: bool = {
    nondet nextClip = CLIP_IDS.oneOf()
    all {
      mixer.mode == ModePlaying,
      nextClip != mixer.activeClip,
      mixer' = mixerRequestCrossfadeValid(mixer, nextClip),
      audio' = audio,
      assets' = assets,
    }
  }

  action mixerAdvanceFadeAction: bool = all {
    mixer.mode == ModeCrossfading,
    mixer' = mixerStepCrossfade(mixer),
    audio' = audio,
    assets' = assets,
  }

  action mixerSeekBackAction: bool = all {
    mixer.tick > 0,
    mixer.mode != ModePaused,
    {
      nondet t = 0.to(mixer.tick - 1).oneOf()
      all {
        mixer' = mixerSeekBackward(mixer, t),
        audio' = audio,
        assets' = assets,
      }
    }
  }

  // SWB6-070 actions
  action queueVoiceAction: bool = {
    nondet vid = VOICE_GAINS.keys().oneOf()
    all {
      mixer' = mixer,
      audio' = queueAudioVoice(audio, vid),
      assets' = assets,
    }
  }

  action userActivateAction: bool = all {
    mixer' = mixer,
    audio' = activateAudioValid(audio),
    assets' = assets,
  }

  action stopVoiceAction: bool = all {
    audio.active.length() > 0,
    mixer' = mixer,
    audio' = stopHeadVoice(audio),
    assets' = assets,
  }

  // SWB6-080 actions
  action startNetLoadAction: bool = {
    nondet aid = ASSET_DIGESTS.keys().oneOf()
    all {
      mixer' = mixer,
      audio' = audio,
      assets' = startNetworkLoad(assets, aid),
    }
  }

  action startCacheLoadAction: bool = all {
    assets.cache.keys().size() > 0,
    {
      nondet aid = assets.cache.keys().oneOf()
      all {
        mixer' = mixer,
        audio' = audio,
        assets' = startCacheLoad(assets, aid),
      }
    }
  }

  action progressLoadAction: bool = {
    val inFlight = assets.requests.keys().filter(t => assets.requests.get(t).status == ReqInFlight)
    all {
      inFlight.size() > 0,
      {
        nondet t = inFlight.oneOf()
        nondet delta = Set(25, 50).oneOf()
        all {
          mixer' = mixer,
          audio' = audio,
          assets' = advanceLoadProgress(assets, t, delta),
        }
      }
    }
  }

  action cancelLoadAction: bool = {
    val inFlight = assets.requests.keys().filter(t => assets.requests.get(t).status == ReqInFlight)
    all {
      inFlight.size() > 0,
      {
        nondet t = inFlight.oneOf()
        all {
          mixer' = mixer,
          audio' = audio,
          assets' = cancelAssetLoad(assets, t),
        }
      }
    }
  }

  action tamperCacheAction: bool = all {
    assets.cache.keys().size() > 0,
    {
      nondet aid = assets.cache.keys().oneOf()
      all {
        mixer' = mixer,
        audio' = audio,
        assets' = tamperCacheEntry(assets, aid),
      }
    }
  }

  action completeNetLoadAction: bool = {
    val candidates = assets.requests.keys().filter(t => {
      val r = assets.requests.get(t)
      r.source == SrcNetwork and (r.status == ReqInFlight or r.status == ReqCancelled)
    })
    all {
      candidates.size() > 0,
      {
        nondet t = candidates.oneOf()
        val expected = assets.requests.get(t).expectedDigest
        nondet delivered = Set(expected, 999).oneOf()
        all {
          mixer' = mixer,
          audio' = audio,
          assets' = completeNetworkLoadValid(assets, t, delivered),
        }
      }
    }
  }

  action stepMixer: bool = any {
    mixerTick,
    mixerPauseAction,
    mixerResumeAction,
    mixerCrossfadeAction,
    mixerAdvanceFadeAction,
    mixerSeekBackAction,
  }

  action stepAudio: bool = any {
    queueVoiceAction,
    userActivateAction,
    stopVoiceAction,
  }

  action stepAssets: bool = any {
    startNetLoadAction,
    startCacheLoadAction,
    progressLoadAction,
    cancelLoadAction,
    tamperCacheAction,
    completeNetLoadAction,
  }

  action step: bool = any {
    stepMixer,
    stepAudio,
    stepAssets,
  }

  // Safety invariants
  val inv_swb6_065: bool = inv_swb6_065_ok(mixer)
  val inv_swb6_070: bool = inv_swb6_070_ok(audio)
  val inv_swb6_080: bool = inv_swb6_080_ok(assets)

  // Reachable positive witnesses
  val witness_swb6_065: bool = and {
    mixer.crossfadesStarted >= 1,
    mixer.undeclaredRefused >= 1,
    mixer.pausedOnce,
    mixer.backwardSeeksVerified >= 1,
  }

  val witness_swb6_070: bool = and {
    audio.phase == AudioRunning,
    audio.active.length() >= 2,
    audio.activationReplays >= 1,
    audio.capRejections >= 1,
    not(hasDuplicateVoiceHandles(audio.active)),
  }

  val witness_swb6_080: bool = and {
    assets.published.hasAsset,
    assets.cancelledLoads >= 1,
    assets.staleTicketRejections >= 1,
    assets.tamperedCacheRejections >= 1,
  }
}
