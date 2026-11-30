// MUTANT (aud_accept_stale_finish): Accepts late deck.play() resolution from a superseded attempt, promoting stale track and incrementing voices.
// SeluneCraft v0.2.1 / v0.3.0 audio autoplay liveness and recovery model (Quint 0.35.0).
//
// Models browser autoplay policy, independent AudioContext and media deck gates,
// manifest/album-info separation, attempt/callback fencing, observable OST signal
// watchdog recovery, truthful HUD status, and foreground deadline progress.
//
// Requirements: SC2-AUD-001 through SC2-AUD-009.
module audio_autoplay_liveness {
  // ---- constants --------------------------------------------------------
  pure val ACTIVATION_WINDOW_MS = 5000
  pure val MANIFEST_DEADLINE_MS = 12000
  pure val READY_START_DEADLINE_MS = 3000
  pure val RECOVERY_DEADLINE_MS = 5000
  pure val PROBE_GRACE_MS = 500
  pure val ZERO_WINDOWS_LIMIT = 3
  pure val MAX_RETRIES = 2
  pure val MAX_TIME_MS = 60000
  pure val MAX_ATTEMPT = 16
  pure val MAX_CONTEXT_ID = 10
  pure val MAX_FETCH_ID = 10
  pure val MAX_EPOCH = 6
  pure val MAX_PENDING = 4

  pure val TRACKS: Set[str] = Set(
    "ost_02_sunlit_moonmeadow",
    "ost_04_starlight_canyon",
    "ost_08_astral_midnight",
  )
  pure val TICK_DELTAS_MS: Set[int] = Set(500, 1000, 2000, 3000)

  // ---- tagged union / enum types ----------------------------------------
  type TrackId = str
  type Surface = SurfaceStandalone | SurfaceIframe
  type ContextPhase =
    | CtxNone
    | CtxSuspended
    | CtxResuming
    | CtxRunning
    | CtxInterrupted
    | CtxClosed
  type DeckPhase =
    | DeckEmpty
    | DeckLoading
    | DeckPending
    | DeckPlaying
    | DeckWaiting
    | DeckBlocked
    | DeckFailed
  type FetchPhase = FetchIdle | FetchPending | FetchReady | FetchError
  type RouteKind =
    | RouteNone
    | RouteDirectDeck
    | RouteWorklet
    | RouteRoutedFixture
    | RouteShortBufferFixture
  type SignalLevel = SigUnknown | SigZero | SigPositive
  type OptInt = NoInt | SomeInt(int)
  type AudioStatus =
    | StOff
    | StMute
    | StNeedsGesture
    | StLoading
    | StProbing
    | StDirectUnverified
    | StVerified
    | StRetry
  type ActionTag =
    | ActInit
    | ActPassiveBoot
    | ActToggleForeground
    | ActTrustedGesture
    | ActExpireActivation
    | ActStartManifest
    | ActManifestReady
    | ActManifestError
    | ActStartAlbumInfo
    | ActAlbumInfoReady
    | ActAlbumInfoError
    | ActContextOutcome
    | ActDeckOutcome
    | ActEnableMusic
    | ActToggleMute
    | ActToggleGain
    | ActSelectTrack
    | ActTick
    | ActAdvanceMedia
    | ActSampleSignal
    | ActMediaStall
    | ActTeardown
    | ActStaleCallback
    | ActSfxToggle

  // ---- state schemas ----------------------------------------------------
  type AudioState = {
    surface: Surface,
    passive: bool,
    documentEpoch: int,
    foreground: bool,
    wantsMusic: bool,
    muted: bool,
    gainNonzero: bool,
    selected: TrackId,
    activationId: int,
    activationUntil: int,
    trusted: bool,
    context: ContextPhase,
    deck: DeckPhase,
    manifest: FetchPhase,
    albumInfo: FetchPhase,
    attempt: int,
    contextId: int,
    fetchId: int,
    callbackId: int,
    nowMs: int,
    readyDueMs: int,
    probeDueMs: int,
    recoveryDueMs: int,
    route: RouteKind,
    requestedResume: bool,
    requestedPlay: bool,
    timeAdvanced: bool,
    expectedEnergy: bool,
    signal: SignalLevel,
    zeroWindows: int,
    verifiedAttempt: OptInt,
    recoveryTried: bool,
    liveVoices: int,
    status: AudioStatus,
    enableReachable: bool,
    prompt: bool,
    lastAction: ActionTag,
  }

  type PendingCtx = {
    ctxId: int,
    attempt: int,
    hadActivation: bool,
  }

  type PendingDeck = {
    attempt: int,
    track: TrackId,
    route: RouteKind,
    hadActivation: bool,
  }

  type Trackers = {
    pendingCtx: Set[PendingCtx],
    pendingDeck: Set[PendingDeck],
    pendingManifestFetchId: OptInt,
    pendingAlbumFetchId: OptInt,
    ctxConfirmedId: int,
    deckConfirmedAttempt: int,
    ostSignalMeasuredForAttempt: int,
    mediaActiveSinceMs: int,
    retriesUsed: int,
    cameFromRoutedFixture: bool,
    sfxRunning: bool,
    sfxEnergy: bool,
    sawPassiveBlocked: bool,
    sawContextRunningDeckBlocked: bool,
  }

  var s: AudioState
  var prev: AudioState
  var trk: Trackers

  // ---- pure helpers -----------------------------------------------------
  pure def isObservableRoute(r: RouteKind): bool =
    r == RouteWorklet or r == RouteRoutedFixture or r == RouteShortBufferFixture

  pure def hasValidActivation(st: AudioState): bool =
    st.trusted and st.activationId > 0 and st.nowMs < st.activationUntil

  pure def needsActionableControl(st: AudioState): bool =
    st.wantsMusic and not(st.muted) and st.gainNonzero and st.status != StVerified

  pure def isNonUserLifecycle(act: ActionTag): bool =
    act.in(Set(
      ActExpireActivation,
      ActStartManifest,
      ActManifestReady,
      ActManifestError,
      ActStartAlbumInfo,
      ActAlbumInfoReady,
      ActAlbumInfoError,
      ActTick,
      ActContextOutcome,
      ActDeckOutcome,
      ActAdvanceMedia,
      ActSampleSignal,
      ActMediaStall,
      ActStaleCallback,
      ActSfxToggle,
    ))

  pure def initialAudioState: AudioState = {
    surface: SurfaceStandalone,
    passive: false,
    documentEpoch: 0,
    foreground: true,
    wantsMusic: false,
    muted: false,
    gainNonzero: true,
    selected: "ost_02_sunlit_moonmeadow",
    activationId: 0,
    activationUntil: 0,
    trusted: false,
    context: CtxNone,
    deck: DeckEmpty,
    manifest: FetchIdle,
    albumInfo: FetchIdle,
    attempt: 0,
    contextId: 0,
    fetchId: 0,
    callbackId: 0,
    nowMs: 0,
    readyDueMs: 0,
    probeDueMs: 0,
    recoveryDueMs: 0,
    route: RouteNone,
    requestedResume: false,
    requestedPlay: false,
    timeAdvanced: false,
    expectedEnergy: false,
    signal: SigUnknown,
    zeroWindows: 0,
    verifiedAttempt: NoInt,
    recoveryTried: false,
    liveVoices: 0,
    status: StOff,
    enableReachable: false,
    prompt: false,
    lastAction: ActInit,
  }

  pure def initialTrackers: Trackers = {
    pendingCtx: Set(),
    pendingDeck: Set(),
    pendingManifestFetchId: NoInt,
    pendingAlbumFetchId: NoInt,
    ctxConfirmedId: 0,
    deckConfirmedAttempt: 0,
    ostSignalMeasuredForAttempt: 0,
    mediaActiveSinceMs: 0,
    retriesUsed: 0,
    cameFromRoutedFixture: false,
    sfxRunning: false,
    sfxEnergy: false,
    sawPassiveBlocked: false,
    sawContextRunningDeckBlocked: false,
  }

  action commit(nx: AudioState, nt: Trackers): bool = all {
    prev' = s,
    s' = nx,
    trk' = nt,
  }

  action init: bool = all {
    s' = initialAudioState,
    prev' = initialAudioState,
    trk' = initialTrackers,
  }

  // ---- environment actions ----------------------------------------------

  // Passive entry into standalone or embedded iframe (?autostart=1): grants neither gate.
  action env_passive_boot(surf: Surface): bool = all {
    s.documentEpoch == 0,
    val nx = {
      ...s,
      surface: surf,
      passive: true,
      documentEpoch: 1,
      foreground: true,
      wantsMusic: true,
      trusted: false,
      activationId: 0,
      activationUntil: 0,
      context: CtxSuspended,
      deck: DeckEmpty,
      status: if (s.muted or not(s.gainNonzero)) StMute else StNeedsGesture,
      enableReachable: not(s.muted) and s.gainNonzero,
      prompt: not(s.muted) and s.gainNonzero,
      lastAction: ActPassiveBoot,
    }
    commit(nx, { ...trk, sawPassiveBlocked: true }),
  }

  // Toggle tab foreground visibility (pauses foreground monotonic clock while hidden).
  action env_toggle_foreground(fg: bool): bool = all {
    s.documentEpoch > 0,
    s.foreground != fg,
    commit({ ...s, foreground: fg, lastAction: ActToggleForeground }, trk),
  }

  // Preload playable OST manifest (independent of album metadata).
  action app_preload_manifest: bool = all {
    s.documentEpoch > 0,
    s.manifest == FetchIdle or s.manifest == FetchError,
    s.fetchId < MAX_FETCH_ID,
    val fid = s.fetchId + 1
    val wantActive = s.wantsMusic and not(s.muted) and s.gainNonzero
    val nextSt =
      if (s.muted or not(s.gainNonzero)) StMute
      else if (not(s.wantsMusic)) StOff
      else if (s.passive) StNeedsGesture
      else StLoading
    val due = if (nextSt == StLoading) s.nowMs + MANIFEST_DEADLINE_MS else 0
    val nx = {
      ...s,
      manifest: FetchPending,
      fetchId: fid,
      status: nextSt,
      readyDueMs: due,
      enableReachable: wantActive,
      prompt: wantActive,
      lastAction: ActStartManifest,
    }
    commit(nx, { ...trk, pendingManifestFetchId: SomeInt(fid) }),
  }

  // Environment delivers HTTP 200 playable manifest.
  action env_manifest_ready: bool = all {
    s.manifest == FetchPending,
    match trk.pendingManifestFetchId {
      | NoInt => false
      | SomeInt(_) => true
    },
    val wantActive = s.wantsMusic and not(s.muted) and s.gainNonzero
    val canStartNow = wantActive and hasValidActivation(s) and s.attempt < MAX_ATTEMPT and trk.pendingDeck.size() < MAX_PENDING
    val nextAttempt = if (canStartNow) s.attempt + 1 else s.attempt
    val nextRoute = if (canStartNow) (if (s.route == RouteNone) RouteDirectDeck else s.route) else s.route
    val nextDeck = if (canStartNow) DeckPending else s.deck
    val nextStatus =
      if (s.muted or not(s.gainNonzero)) StMute
      else if (not(s.wantsMusic)) StOff
      else if (canStartNow) StLoading
      else StNeedsGesture
    val nextReadyDue = if (nextStatus == StLoading) s.nowMs + READY_START_DEADLINE_MS else 0
    val nextPendingDeck =
      if (canStartNow)
        trk.pendingDeck.union(Set({
          attempt: nextAttempt,
          track: s.selected,
          route: nextRoute,
          hadActivation: true,
        }))
      else trk.pendingDeck
    val nx = {
      ...s,
      manifest: FetchReady,
      attempt: nextAttempt,
      route: nextRoute,
      deck: nextDeck,
      requestedPlay: if (canStartNow) true else s.requestedPlay,
      timeAdvanced: if (canStartNow) false else s.timeAdvanced,
      status: nextStatus,
      readyDueMs: nextReadyDue,
      enableReachable: wantActive and nextStatus != StVerified,
      prompt: wantActive and nextStatus != StVerified,
      lastAction: ActManifestReady,
    }
    commit(nx, {
      ...trk,
      pendingManifestFetchId: NoInt,
      pendingDeck: nextPendingDeck,
    }),
  }

  // Environment delivers HTTP 404 playable manifest: preserves wantsMusic & selected, exposes Retry.
  action env_manifest_error: bool = all {
    s.manifest == FetchPending,
    match trk.pendingManifestFetchId {
      | NoInt => false
      | SomeInt(_) => true
    },
    val wantActive = s.wantsMusic and not(s.muted) and s.gainNonzero
    val nx = {
      ...s,
      manifest: FetchError,
      readyDueMs: 0,
      status: if (s.muted or not(s.gainNonzero)) StMute else if (s.wantsMusic) StRetry else StOff,
      enableReachable: wantActive,
      prompt: wantActive,
      lastAction: ActManifestError,
    }
    commit(nx, { ...trk, pendingManifestFetchId: NoInt }),
  }

  // Independent album metadata fetch (never gates playable manifest).
  action app_fetch_album_info: bool = all {
    s.documentEpoch > 0,
    s.albumInfo == FetchIdle,
    s.fetchId < MAX_FETCH_ID,
    val fid = s.fetchId + 1
    commit(
      { ...s, albumInfo: FetchPending, fetchId: fid, lastAction: ActStartAlbumInfo },
      { ...trk, pendingAlbumFetchId: SomeInt(fid) },
    ),
  }

  action env_album_info_outcome(ok: bool): bool = all {
    s.albumInfo == FetchPending,
    match trk.pendingAlbumFetchId {
      | NoInt => false
      | SomeInt(_) => true
    },
    val nx = {
      ...s,
      albumInfo: if (ok) FetchReady else FetchError,
      lastAction: if (ok) ActAlbumInfoReady else ActAlbumInfoError,
    }
    commit(nx, { ...trk, pendingAlbumFetchId: NoInt }),
  }

  // Unrelated SFX context/energy activity (never proves OST signal, never hides Enable Music).
  action env_sfx_activity(running: bool, energy: bool): bool = all {
    s.documentEpoch > 0,
    (trk.sfxRunning != running) or (trk.sfxEnergy != energy),
    commit(
      { ...s, lastAction: ActSfxToggle },
      { ...trk, sfxRunning: running, sfxEnergy: running and energy },
    ),
  }

  // Trusted in-document user activation: attempts AudioContext.resume() and deck.play()
  // independently before any await when manifest is ready.
  action env_trusted_gesture(chosenRoute: RouteKind): bool = all {
    s.documentEpoch > 0,
    s.status != StProbing,
    chosenRoute.in(Set(RouteDirectDeck, RouteWorklet, RouteRoutedFixture)),
    s.attempt < MAX_ATTEMPT,
    s.contextId < MAX_CONTEXT_ID,
    trk.pendingCtx.size() < MAX_PENDING,
    trk.pendingDeck.size() < MAX_PENDING,
    val actId = s.activationId + 1
    val actUntil = s.nowMs + ACTIVATION_WINDOW_MS
    val wantActive = not(s.muted) and s.gainNonzero
    val nextCtxId = if (s.context == CtxNone or s.context == CtxClosed) s.contextId + 1 else s.contextId
    val needResume = s.context != CtxRunning
    val nextCtx = if (needResume) CtxResuming else s.context
    val canIssueDeck = wantActive and s.manifest == FetchReady
    val nextAttempt = if (canIssueDeck) s.attempt + 1 else s.attempt
    val nextDeck = if (canIssueDeck) DeckPending else s.deck
    val nextRoute = if (canIssueDeck) chosenRoute else s.route
    val nextStatus =
      if (s.muted or not(s.gainNonzero)) StMute
      else if (s.manifest == FetchReady) StLoading
      else if (s.manifest == FetchError) StRetry
      else if (s.manifest == FetchPending) StLoading
      else StNeedsGesture
    val nextReadyDue =
      if (nextStatus == StLoading)
        s.nowMs + (if (s.manifest == FetchReady) READY_START_DEADLINE_MS else MANIFEST_DEADLINE_MS)
      else 0
    val nextPendingCtx =
      if (needResume)
        trk.pendingCtx.union(Set({ ctxId: nextCtxId, attempt: nextAttempt, hadActivation: true }))
      else trk.pendingCtx
    val nextPendingDeck =
      if (canIssueDeck)
        trk.pendingDeck.union(Set({
          attempt: nextAttempt,
          track: s.selected,
          route: chosenRoute,
          hadActivation: true,
        }))
      else trk.pendingDeck
    val nx = {
      ...s,
      passive: false,
      wantsMusic: true,
      trusted: true,
      activationId: actId,
      activationUntil: actUntil,
      contextId: nextCtxId,
      context: nextCtx,
      requestedResume: s.requestedResume or needResume,
      attempt: nextAttempt,
      deck: nextDeck,
      route: nextRoute,
      requestedPlay: s.requestedPlay or canIssueDeck,
      timeAdvanced: if (canIssueDeck) false else s.timeAdvanced,
      signal: if (canIssueDeck) SigUnknown else s.signal,
      zeroWindows: if (canIssueDeck) 0 else s.zeroWindows,
      verifiedAttempt: if (canIssueDeck) NoInt else s.verifiedAttempt,
      recoveryTried: if (canIssueDeck) false else s.recoveryTried,
      readyDueMs: nextReadyDue,
      probeDueMs: if (canIssueDeck) 0 else s.probeDueMs,
      recoveryDueMs: if (canIssueDeck) 0 else s.recoveryDueMs,
      status: nextStatus,
      enableReachable: wantActive and nextStatus != StVerified,
      prompt: wantActive and nextStatus != StVerified,
      lastAction: ActTrustedGesture,
    }
    commit(nx, {
      ...trk,
      pendingCtx: nextPendingCtx,
      pendingDeck: nextPendingDeck,
      cameFromRoutedFixture: if (canIssueDeck) (chosenRoute == RouteRoutedFixture) else trk.cameFromRoutedFixture,
    }),
  }

  // Player invokes always-reachable Enable Music control (`forceEnableMusic`).
  // Retries the selected attempt even when context == CtxRunning; respects mute/zero gain.
  action app_enable_music(chosenRoute: RouteKind): bool = all {
    s.documentEpoch > 0,
    chosenRoute.in(Set(RouteDirectDeck, RouteWorklet, RouteRoutedFixture)),
    s.attempt < MAX_ATTEMPT,
    trk.pendingDeck.size() < MAX_PENDING,
    // Control is available whenever music is wanted or player explicitly enables it.
    s.enableReachable or s.muted or not(s.gainNonzero) or not(s.wantsMusic),
    val actId = s.activationId + 1
    val actUntil = s.nowMs + ACTIVATION_WINDOW_MS
    if (s.muted or not(s.gainNonzero)) {
      // Intentional mute or zero gain remains respected until player unmutes.
      val nx = {
        ...s,
        passive: false,
        trusted: true,
        activationId: actId,
        activationUntil: actUntil,
        status: StMute,
        enableReachable: false,
        prompt: false,
        lastAction: ActEnableMusic,
      }
      commit(nx, trk)
    } else if (s.manifest == FetchReady and s.status != StVerified) {
      val nextAttempt = s.attempt + 1
      val nextRoute = if (s.route == RouteNone or s.route == RouteShortBufferFixture) chosenRoute else s.route
      val nextPendingDeck = trk.pendingDeck.union(Set({
        attempt: nextAttempt,
        track: s.selected,
        route: nextRoute,
        hadActivation: true,
      }))
      val nx = {
        ...s,
        passive: false,
        wantsMusic: true,
        trusted: true,
        activationId: actId,
        activationUntil: actUntil,
        attempt: nextAttempt,
        deck: DeckPending,
        route: nextRoute,
        requestedPlay: true,
        timeAdvanced: false,
        signal: SigUnknown,
        zeroWindows: 0,
        verifiedAttempt: NoInt,
        recoveryTried: false,
        readyDueMs: s.nowMs + READY_START_DEADLINE_MS,
        probeDueMs: 0,
        recoveryDueMs: 0,
        status: StLoading,
        enableReachable: true,
        prompt: true,
        lastAction: ActEnableMusic,
      }
      commit(nx, {
        ...trk,
        pendingDeck: nextPendingDeck,
        retriesUsed: 0,
        cameFromRoutedFixture: nextRoute == RouteRoutedFixture,
      })
    } else if (s.manifest != FetchReady and s.fetchId < MAX_FETCH_ID) {
      // Retry manifest preload on Enable Music if manifest had errored or was idle.
      val fid = if (s.manifest == FetchPending) s.fetchId else s.fetchId + 1
      val nx = {
        ...s,
        passive: false,
        wantsMusic: true,
        trusted: true,
        activationId: actId,
        activationUntil: actUntil,
        manifest: FetchPending,
        fetchId: fid,
        readyDueMs: s.nowMs + MANIFEST_DEADLINE_MS,
        status: StLoading,
        enableReachable: true,
        prompt: true,
        lastAction: ActEnableMusic,
      }
      commit(nx, {
        ...trk,
        pendingManifestFetchId: SomeInt(fid),
      })
    } else {
      val nx = {
        ...s,
        passive: false,
        trusted: true,
        activationId: actId,
        activationUntil: actUntil,
        lastAction: ActEnableMusic,
      }
      commit(nx, trk)
    },
  }

  // Player explicitly toggles mute.
  action app_toggle_mute(nextMuted: bool): bool = all {
    s.documentEpoch > 0,
    s.muted != nextMuted,
    if (nextMuted) {
      val nx = {
        ...s,
        muted: true,
        deck: if (s.deck == DeckPlaying) DeckEmpty else s.deck,
        liveVoices: 0,
        verifiedAttempt: NoInt,
        zeroWindows: 0,
        readyDueMs: 0,
        probeDueMs: 0,
        recoveryDueMs: 0,
        status: StMute,
        enableReachable: false,
        prompt: false,
        lastAction: ActToggleMute,
      }
      commit(nx, trk)
    } else {
      val wantActive = s.wantsMusic and s.gainNonzero
      val nx = {
        ...s,
        muted: false,
        status: if (not(s.gainNonzero)) StMute else if (s.wantsMusic) StNeedsGesture else StOff,
        enableReachable: wantActive,
        prompt: wantActive,
        lastAction: ActToggleMute,
      }
      commit(nx, trk)
    },
  }

  // Player selects a new track (starts a fresh attempt while keeping at most 2 voices).
  action app_select_track(tr: TrackId): bool = all {
    s.documentEpoch > 0,
    tr.in(TRACKS),
    tr != s.selected,
    s.attempt < MAX_ATTEMPT,
    trk.pendingDeck.size() < MAX_PENDING,
    val wantActive = s.wantsMusic and not(s.muted) and s.gainNonzero
    if (wantActive and s.manifest == FetchReady and hasValidActivation(s) and s.route != RouteNone) {
      val nextAttempt = s.attempt + 1
      val nextPendingDeck = trk.pendingDeck.union(Set({
        attempt: nextAttempt,
        track: tr,
        route: s.route,
        hadActivation: true,
      }))
      val nx = {
        ...s,
        selected: tr,
        attempt: nextAttempt,
        deck: DeckPending,
        requestedPlay: true,
        timeAdvanced: false,
        signal: SigUnknown,
        zeroWindows: 0,
        verifiedAttempt: NoInt,
        readyDueMs: s.nowMs + READY_START_DEADLINE_MS,
        probeDueMs: 0,
        recoveryDueMs: 0,
        status: StLoading,
        enableReachable: true,
        prompt: true,
        lastAction: ActSelectTrack,
      }
      commit(nx, { ...trk, pendingDeck: nextPendingDeck })
    } else {
      commit({ ...s, selected: tr, lastAction: ActSelectTrack }, trk)
    },
  }

  // Browser resolves a pending AudioContext.resume() independently of deck.play().
  action env_resolve_context(req: PendingCtx, ok: bool): bool = all {
    req.in(trk.pendingCtx),
    val rest = trk.pendingCtx.exclude(Set(req))
    if (req.ctxId != s.contextId or s.context == CtxClosed) {
      // Stale context callback: ignore completely.
      commit({ ...s, lastAction: ActStaleCallback }, { ...trk, pendingCtx: rest })
    } else if (ok and req.hadActivation and not(s.passive)) {
      val nextSawSplit = trk.sawContextRunningDeckBlocked or (s.deck == DeckBlocked)
      val nx = {
        ...s,
        context: CtxRunning,
        lastAction: ActContextOutcome,
      }
      commit(nx, {
        ...trk,
        pendingCtx: rest,
        ctxConfirmedId: req.ctxId,
        sawContextRunningDeckBlocked: nextSawSplit,
      })
    } else {
      val nx = {
        ...s,
        context: CtxSuspended,
        lastAction: ActContextOutcome,
      }
      commit(nx, { ...trk, pendingCtx: rest })
    },
  }

  // Browser resolves a pending deck.play() independently of AudioContext.resume().
  action env_resolve_deck(req: PendingDeck, ok: bool, denied: bool): bool = all {
    req.in(trk.pendingDeck),
    val rest = trk.pendingDeck.exclude(Set(req))
    if (req.attempt != s.attempt and ok and s.context != CtxClosed and not(s.muted) and s.gainNonzero and s.wantsMusic) {
      // MUTANT: accepts stale attempt finish, overwriting selected and incrementing liveVoices!
      commit(
        { ...s, deck: DeckPlaying, selected: req.track, liveVoices: s.liveVoices + 1, lastAction: ActStaleCallback },
        { ...trk, pendingDeck: rest },
      )
    } else if (req.attempt != s.attempt or s.context == CtxClosed or s.muted or not(s.gainNonzero) or not(s.wantsMusic)) {
      commit({ ...s, lastAction: ActStaleCallback }, { ...trk, pendingDeck: rest })
    } else if (ok and req.hadActivation and not(s.passive)) {
      val obs = isObservableRoute(req.route)
      val nextVoices = if (s.liveVoices == 0) 1 else 2
      val nextStatus = if (obs) StProbing else StDirectUnverified
      val nextProbeDue = if (obs) s.nowMs + RECOVERY_DEADLINE_MS else 0
      val nx = {
        ...s,
        deck: DeckPlaying,
        route: req.route,
        callbackId: req.attempt,
        readyDueMs: 0,
        probeDueMs: nextProbeDue,
        recoveryDueMs: 0,
        expectedEnergy: true,
        signal: SigUnknown,
        zeroWindows: 0,
        liveVoices: nextVoices,
        status: nextStatus,
        enableReachable: true,
        prompt: true,
        lastAction: ActDeckOutcome,
      }
      commit(nx, {
        ...trk,
        pendingDeck: rest,
        deckConfirmedAttempt: req.attempt,
        mediaActiveSinceMs: s.nowMs,
      })
    } else {
      // Media rejected (NotAllowedError) or failed: independent of AudioContext!
      val nextDeck = if (denied) DeckBlocked else DeckFailed
      val nextSawSplit = trk.sawContextRunningDeckBlocked or (s.context == CtxRunning and denied)
      val nx = {
        ...s,
        deck: nextDeck,
        callbackId: req.attempt,
        readyDueMs: 0,
        probeDueMs: 0,
        recoveryDueMs: 0,
        liveVoices: if (s.liveVoices > 0) 1 else 0,
        status: StRetry,
        enableReachable: true,
        prompt: true,
        lastAction: ActDeckOutcome,
      }
      commit(nx, {
        ...trk,
        pendingDeck: rest,
        sawContextRunningDeckBlocked: nextSawSplit,
      })
    },
  }

  // Media clock advances on a playing deck (necessary transport evidence, NEVER sufficient for Verified).
  action env_advance_media: bool = all {
    s.deck == DeckPlaying,
    not(s.timeAdvanced),
    commit({ ...s, timeAdvanced: true, lastAction: ActAdvanceMedia }, trk),
  }

  // Observable OST-specific meter sample (Worklet, RoutedFixture, or ShortBufferFixture).
  // Unrelated SFX energy NEVER supplies SigPositive.
  action env_sample_ost_signal(positive: bool): bool = all {
    s.deck == DeckPlaying,
    isObservableRoute(s.route),
    s.wantsMusic,
    not(s.muted),
    s.gainNonzero,
    s.expectedEnergy,
    s.timeAdvanced,
    // Respect 500 ms startup grace before counting zero windows or verifying.
    s.nowMs >= trk.mediaActiveSinceMs + PROBE_GRACE_MS,
    if (positive) {
      val nx = {
        ...s,
        signal: SigPositive,
        zeroWindows: 0,
        verifiedAttempt: SomeInt(s.attempt),
        probeDueMs: 0,
        recoveryDueMs: 0,
        liveVoices: 1,
        status: StVerified,
        enableReachable: false,
        prompt: false,
        lastAction: ActSampleSignal,
      }
      commit(nx, { ...trk, ostSignalMeasuredForAttempt: s.attempt })
    } else {
      val nextZeros = if (s.zeroWindows < ZERO_WINDOWS_LIMIT) s.zeroWindows + 1 else ZERO_WINDOWS_LIMIT
      if (nextZeros >= ZERO_WINDOWS_LIMIT) {
        // Watchdog triggers bounded recovery once on 3 consecutive qualifying zero windows.
        if (not(s.recoveryTried) and s.attempt < MAX_ATTEMPT and trk.pendingDeck.size() < MAX_PENDING) {
          val altRoute = if (s.route == RouteRoutedFixture) RouteShortBufferFixture else RouteDirectDeck
          val nextAttempt = s.attempt + 1
          val nextPendingDeck = trk.pendingDeck.union(Set({
            attempt: nextAttempt,
            track: s.selected,
            route: altRoute,
            hadActivation: true,
          }))
          val nx = {
            ...s,
            attempt: nextAttempt,
            route: altRoute,
            deck: DeckPending,
            requestedPlay: true,
            timeAdvanced: false,
            signal: SigZero,
            zeroWindows: 0,
            verifiedAttempt: NoInt,
            recoveryTried: true,
            readyDueMs: s.nowMs + READY_START_DEADLINE_MS,
            probeDueMs: 0,
            recoveryDueMs: 0,
            liveVoices: 1,
            status: StLoading,
            enableReachable: true,
            prompt: true,
            lastAction: ActSampleSignal,
          }
          commit(nx, {
            ...trk,
            pendingDeck: nextPendingDeck,
            retriesUsed: trk.retriesUsed + 1,
          })
        } else {
          // Recovery already tried or bounded out -> expose actionable Retry.
          val nx = {
            ...s,
            deck: DeckFailed,
            signal: SigZero,
            zeroWindows: nextZeros,
            verifiedAttempt: NoInt,
            probeDueMs: 0,
            recoveryDueMs: 0,
            liveVoices: 0,
            status: StRetry,
            enableReachable: true,
            prompt: true,
            lastAction: ActSampleSignal,
          }
          commit(nx, trk)
        }
      } else {
        val nx = {
          ...s,
          signal: SigZero,
          zeroWindows: nextZeros,
          verifiedAttempt: NoInt,
          status: StProbing,
          probeDueMs: if (s.probeDueMs > s.nowMs) s.probeDueMs else s.nowMs + RECOVERY_DEADLINE_MS,
          enableReachable: true,
          prompt: true,
          lastAction: ActSampleSignal,
        }
        commit(nx, trk)
      }
    },
  }

  // P0 or observable media deck stalls (`DeckWaiting`): arms bounded recovery deadline.
  action env_media_stall: bool = all {
    s.deck == DeckPlaying,
    s.wantsMusic,
    not(s.muted),
    s.gainNonzero,
    val nx = {
      ...s,
      deck: DeckWaiting,
      verifiedAttempt: NoInt,
      probeDueMs: s.nowMs + RECOVERY_DEADLINE_MS,
      recoveryDueMs: s.nowMs + RECOVERY_DEADLINE_MS,
      status: StProbing,
      enableReachable: true,
      prompt: true,
      lastAction: ActMediaStall,
    }
    commit(nx, trk),
  }

  // User activation expires after ACTIVATION_WINDOW_MS (preserves music intent).
  action env_expire_activation: bool = all {
    s.trusted,
    s.nowMs >= s.activationUntil,
    val nx = {
      ...s,
      trusted: false,
      lastAction: ActExpireActivation,
    }
    commit(nx, trk),
  }

  // Foreground monotonic clock tick: enforces loading, probing and stall deadlines.
  action env_tick(dt: int): bool = all {
    s.documentEpoch > 0,
    s.foreground,
    dt.in(TICK_DELTAS_MS),
    s.nowMs + dt <= MAX_TIME_MS,
    val nextNow = s.nowMs + dt
    val nextTrusted = if (nextNow >= s.activationUntil) false else s.trusted
    val loadingExpired = s.status == StLoading and s.readyDueMs > 0 and nextNow >= s.readyDueMs
    val probingExpired = s.status == StProbing and s.probeDueMs > 0 and nextNow >= s.probeDueMs
    val stallExpired = s.deck == DeckWaiting and s.recoveryDueMs > 0 and nextNow >= s.recoveryDueMs
    if (stallExpired and not(s.recoveryTried) and s.wantsMusic and not(s.muted) and s.gainNonzero and s.attempt < MAX_ATTEMPT and trk.pendingDeck.size() < MAX_PENDING) {
      // Bounded single recovery retry on a fresh unrouted deck after stall deadline.
      val nextAttempt = s.attempt + 1
      val nextPendingDeck = trk.pendingDeck.union(Set({
        attempt: nextAttempt,
        track: s.selected,
        route: RouteDirectDeck,
        hadActivation: nextTrusted,
      }))
      val nx = {
        ...s,
        nowMs: nextNow,
        trusted: nextTrusted,
        attempt: nextAttempt,
        route: RouteDirectDeck,
        deck: DeckPending,
        requestedPlay: true,
        timeAdvanced: false,
        zeroWindows: 0,
        verifiedAttempt: NoInt,
        recoveryTried: true,
        readyDueMs: nextNow + READY_START_DEADLINE_MS,
        probeDueMs: 0,
        recoveryDueMs: 0,
        liveVoices: 1,
        status: StLoading,
        enableReachable: true,
        prompt: true,
        lastAction: ActTick,
      }
      commit(nx, {
        ...trk,
        pendingDeck: nextPendingDeck,
        retriesUsed: trk.retriesUsed + 1,
      })
    } else if (loadingExpired or probingExpired or stallExpired) {
      // Foreground deadline reached: advance cleanly to actionable Retry.
      val wantActive = s.wantsMusic and not(s.muted) and s.gainNonzero
      val nx = {
        ...s,
        nowMs: nextNow,
        trusted: nextTrusted,
        deck: if (s.deck == DeckPending or s.deck == DeckWaiting) DeckFailed else s.deck,
        verifiedAttempt: NoInt,
        readyDueMs: 0,
        probeDueMs: 0,
        recoveryDueMs: 0,
        liveVoices: if (s.deck == DeckPlaying) s.liveVoices else 0,
        status: if (s.muted or not(s.gainNonzero)) StMute else if (s.wantsMusic) StRetry else StOff,
        enableReachable: wantActive,
        prompt: wantActive,
        lastAction: ActTick,
      }
      commit(nx, trk)
    } else {
      commit({ ...s, nowMs: nextNow, trusted: nextTrusted, timeAdvanced: s.timeAdvanced or (s.deck == DeckPlaying), lastAction: ActTick }, trk)
    },
  }

  // Context close / page exit teardown: releases all live voices and invalidates active playback.
  action env_teardown: bool = all {
    s.documentEpoch > 0,
    s.documentEpoch < MAX_EPOCH,
    s.context != CtxClosed,
    val wantActive = s.wantsMusic and not(s.muted) and s.gainNonzero
    val nx = {
      ...s,
      documentEpoch: s.documentEpoch + 1,
      context: CtxClosed,
      deck: DeckEmpty,
      trusted: false,
      verifiedAttempt: NoInt,
      zeroWindows: 0,
      readyDueMs: 0,
      probeDueMs: 0,
      recoveryDueMs: 0,
      liveVoices: 0,
      status: if (s.muted or not(s.gainNonzero)) StMute else if (s.wantsMusic) StNeedsGesture else StOff,
      enableReachable: wantActive,
      prompt: wantActive,
      lastAction: ActTeardown,
    }
    commit(nx, trk),
  }

  // ---- interleaved step action ------------------------------------------
  action step: bool = any {
    nondet surf = Set(SurfaceStandalone, SurfaceIframe).oneOf()
    env_passive_boot(surf),
    nondet fg = Set(true, false).oneOf()
    env_toggle_foreground(fg),
    app_preload_manifest,
    env_manifest_ready,
    env_manifest_error,
    app_fetch_album_info,
    nondet aok = Set(true, false).oneOf()
    env_album_info_outcome(aok),
    nondet sr = Set(true, false).oneOf()
    nondet se = Set(true, false).oneOf()
    env_sfx_activity(sr, se),
    nondet rt = Set(RouteDirectDeck, RouteWorklet, RouteRoutedFixture).oneOf()
    env_trusted_gesture(rt),
    nondet rt2 = Set(RouteDirectDeck, RouteWorklet, RouteRoutedFixture).oneOf()
    app_enable_music(rt2),
    nondet m = Set(true, false).oneOf()
    app_toggle_mute(m),
    nondet tr = TRACKS.oneOf()
    app_select_track(tr),
    all {
      trk.pendingCtx.size() > 0,
      nondet rc = trk.pendingCtx.oneOf()
      nondet ok = Set(true, false).oneOf()
      env_resolve_context(rc, ok),
    },
    all {
      trk.pendingDeck.size() > 0,
      nondet rd = trk.pendingDeck.oneOf()
      nondet ok = Set(true, false).oneOf()
      nondet den = Set(true, false).oneOf()
      env_resolve_deck(rd, ok, den),
    },
    env_advance_media,
    nondet pos = Set(true, false).oneOf()
    env_sample_ost_signal(pos),
    env_media_stall,
    env_expire_activation,
    nondet dt = TICK_DELTAS_MS.oneOf()
    env_tick(dt),
    env_teardown,
  }

  // ---- 8 safety invariants (SC2-AUD-001..009) ---------------------------

  // AUD-001: Passive boot grants neither browser audio gate and exposes activation.
  val inv_aud_passive: bool =
    s.passive implies (
      not(s.trusted) and
      s.activationId == 0 and
      s.context != CtxRunning and
      s.deck != DeckPlaying and
      s.status != StVerified and
      s.status != StDirectUnverified and
      ((s.wantsMusic and not(s.muted) and s.gainNonzero) implies (s.enableReachable and s.prompt))
    )

  // AUD-002: Context resume and media deck play are independent gates with separate outcomes.
  val inv_aud_two_gates: bool = and {
    (s.lastAction == ActContextOutcome) implies (s.deck == prev.deck),
    (s.lastAction == ActDeckOutcome) implies (s.context == prev.context),
    (s.deck == DeckPlaying) implies (s.requestedPlay and trk.deckConfirmedAttempt == s.attempt),
    (s.context == CtxRunning) implies (s.requestedResume and trk.ctxConfirmedId == s.contextId),
  }

  // AUD-003: Manifest delay, activation expiry, manifest 404, and album metadata failure preserve intent.
  val inv_aud_intent: bool = and {
    s.selected.in(TRACKS),
    isNonUserLifecycle(s.lastAction) implies (
      s.wantsMusic == prev.wantsMusic and s.selected == prev.selected
    ),
    (s.manifest == FetchError and s.wantsMusic and not(s.muted) and s.gainNonzero) implies (
      s.status != StOff and s.enableReachable
    ),
    (s.lastAction == ActAlbumInfoError and s.manifest == FetchReady) implies (
      s.status == prev.status and s.deck == prev.deck
    ),
  }

  // AUD-004: Enable Music remains reachable even while AudioContext is running (SFX), retries selected attempt, and respects mute.
  val inv_aud_enable: bool = and {
    needsActionableControl(s) implies s.enableReachable,
    (s.muted or not(s.gainNonzero)) implies (
      s.status == StMute and s.deck != DeckPlaying and s.liveVoices == 0
    ),
    (s.lastAction == ActEnableMusic) implies (
      s.muted == prev.muted and s.gainNonzero == prev.gainNonzero
    ),
    (s.lastAction == ActEnableMusic and not(prev.muted) and prev.gainNonzero and prev.manifest == FetchReady and prev.status != StVerified) implies (
      s.attempt > prev.attempt and s.requestedPlay and s.selected == prev.selected
    ),
  }

  // AUD-005 & AUD-009: Stale attempt/callback finishes cannot promote state or spawn a third voice.
  val inv_aud_attempt: bool = and {
    0 <= s.liveVoices and s.liveVoices <= 2,
    (s.context == CtxClosed or s.muted or not(s.wantsMusic)) implies (s.liveVoices == 0),
    match s.verifiedAttempt {
      | NoInt => true
      | SomeInt(va) => va == s.attempt and s.attempt > 0
    },
    s.callbackId <= s.attempt,
    (s.lastAction == ActStaleCallback) implies (
      s.deck == prev.deck and
      s.context == prev.context and
      s.status == prev.status and
      s.liveVoices == prev.liveVoices and
      s.verifiedAttempt == prev.verifiedAttempt and
      s.selected == prev.selected
    ),
    (s.context == CtxClosed) implies (s.deck != DeckPlaying and s.status != StVerified),
  }

  // AUD-006: Qualified zero OST windows or transport stall drive bounded recovery.
  val inv_aud_watchdog: bool = and {
    0 <= s.zeroWindows and s.zeroWindows <= ZERO_WINDOWS_LIMIT,
    (s.route == RouteDirectDeck) implies (s.zeroWindows == 0),
    (s.zeroWindows >= ZERO_WINDOWS_LIMIT and s.wantsMusic and not(s.muted) and s.gainNonzero) implies (
      s.recoveryTried or s.status == StRetry or s.route == RouteShortBufferFixture or s.route == RouteDirectDeck
    ),
    (s.deck == DeckWaiting and s.foreground and s.recoveryDueMs > 0 and s.nowMs >= s.recoveryDueMs and s.wantsMusic and not(s.muted)) implies (
      s.status == StRetry or s.recoveryTried
    ),
    (s.route == RouteShortBufferFixture) implies trk.cameFromRoutedFixture,
  }

  // AUD-007: Only qualified current-attempt OST evidence yields Verified; direct decks stay DirectUnverified and keep action visible.
  val inv_aud_hud: bool = and {
    (s.status == StVerified) implies (
      s.wantsMusic and not(s.muted) and s.gainNonzero and
      s.deck == DeckPlaying and
      isObservableRoute(s.route) and
      s.signal == SigPositive and
      s.verifiedAttempt == SomeInt(s.attempt) and
      trk.ostSignalMeasuredForAttempt == s.attempt
    ),
    (s.route == RouteDirectDeck) implies (s.status != StVerified),
    needsActionableControl(s) implies (s.prompt and s.enableReachable),
    (s.route == RouteDirectDeck and s.deck == DeckPlaying and s.wantsMusic and not(s.muted) and s.gainNonzero) implies (
      s.status == StDirectUnverified
    ),
  }

  // AUD-008: Foreground deadlines are armed and always advance to valid next phase or actionable Retry.
  val inv_aud_progress: bool = and {
    (s.status == StLoading) implies (s.readyDueMs > 0 and s.readyDueMs <= s.nowMs + MANIFEST_DEADLINE_MS),
    (s.status == StProbing) implies (s.probeDueMs > 0 and s.probeDueMs <= s.nowMs + RECOVERY_DEADLINE_MS),
    (s.foreground and s.status == StLoading) implies (s.nowMs < s.readyDueMs),
    (s.foreground and s.status == StProbing) implies (s.nowMs < s.probeDueMs),
    (s.status == StRetry and s.wantsMusic and not(s.muted) and s.gainNonzero) implies (
      s.enableReachable and s.prompt
    ),
  }

  val inv_aud_all: bool = and {
    inv_aud_passive,
    inv_aud_two_gates,
    inv_aud_intent,
    inv_aud_enable,
    inv_aud_attempt,
    inv_aud_watchdog,
    inv_aud_hud,
    inv_aud_progress,
  }

  // ---- composite post-init witness --------------------------------------
  // Reached when passive entry was blocked, gates split (AudioContext running while
  // media deck blocked), and a subsequent Enable Music / retry attempt reached Playing.
  val wit_aud_split_gates: bool =
    trk.sawPassiveBlocked and
    trk.sawContextRunningDeckBlocked and
    s.deck == DeckPlaying and
    s.attempt >= 2 and
    (s.status == StDirectUnverified or s.status == StVerified)

  // ---- deterministic matrix witness runs --------------------------------

  // AUD-001 witness: standalone & iframe passive blocked entry.
  run passiveStandaloneBlockedTest =
    init
      .then(env_passive_boot(SurfaceStandalone))
      .expect(inv_aud_all and s.passive and s.context == CtxSuspended and s.deck == DeckEmpty and s.enableReachable and s.prompt)

  run passiveIframeBlockedTest =
    init
      .then(env_passive_boot(SurfaceIframe))
      .expect(inv_aud_all and s.passive and s.surface == SurfaceIframe and s.context == CtxSuspended and s.deck == DeckEmpty and s.enableReachable)

  // AUD-002 witness: context running with rejected media, plus direct OST with suspended SFX.
  run splitGatesContextRunningDeckBlockedTest =
    init
      .then(env_passive_boot(SurfaceStandalone))
      .then(app_preload_manifest)
      .then(env_manifest_ready)
      .then(env_trusted_gesture(RouteDirectDeck))
      .then(env_resolve_context({ ctxId: 0, attempt: 1, hadActivation: true }, true))
      .then(env_resolve_deck({ attempt: 1, track: "ost_02_sunlit_moonmeadow", route: RouteDirectDeck, hadActivation: true }, false, true))
      .expect(inv_aud_all and s.context == CtxRunning and s.deck == DeckBlocked and s.status == StRetry and s.enableReachable)
      .then(app_enable_music(RouteDirectDeck))
      .then(env_resolve_deck({ attempt: 2, track: "ost_02_sunlit_moonmeadow", route: RouteDirectDeck, hadActivation: true }, true, false))
      .expect(inv_aud_all and wit_aud_split_gates and s.status == StDirectUnverified)

  run directOstWithSuspendedSfxTest =
    init
      .then(env_passive_boot(SurfaceIframe))
      .then(app_preload_manifest)
      .then(env_manifest_ready)
      .then(env_trusted_gesture(RouteDirectDeck))
      .then(env_resolve_context({ ctxId: 0, attempt: 1, hadActivation: true }, false))
      .then(env_resolve_deck({ attempt: 1, track: "ost_02_sunlit_moonmeadow", route: RouteDirectDeck, hadActivation: true }, true, false))
      .expect(inv_aud_all and s.context == CtxSuspended and s.deck == DeckPlaying and s.status == StDirectUnverified)

  // AUD-003 witness: late manifest beyond activation expiry + 404 manifest + albumInfo 404.
  run lateManifestAnd404IntentTest =
    init
      .then(env_passive_boot(SurfaceStandalone))
      .then(app_preload_manifest)
      .then(env_trusted_gesture(RouteDirectDeck))
      .then(env_tick(3000))
      .then(env_tick(3000)) // 6000 ms > 5000 ms activation window -> activation expired!
      .expect(inv_aud_all and not(s.trusted) and s.wantsMusic)
      .then(env_manifest_ready)
      .expect(inv_aud_all and s.wantsMusic and s.manifest == FetchReady and s.status == StNeedsGesture)
      .then(app_fetch_album_info)
      .then(env_album_info_outcome(false)) // album 404 does not gate playable manifest
      .expect(inv_aud_all and s.albumInfo == FetchError and s.manifest == FetchReady)
      .then(app_enable_music(RouteDirectDeck))
      .then(env_resolve_deck({ attempt: 1, track: "ost_02_sunlit_moonmeadow", route: RouteDirectDeck, hadActivation: true }, true, false))
      .expect(inv_aud_all and s.deck == DeckPlaying)

  run manifest404PreservesIntentTest =
    init
      .then(env_passive_boot(SurfaceStandalone))
      .then(app_preload_manifest)
      .then(env_manifest_error)
      .expect(inv_aud_all and s.wantsMusic and s.manifest == FetchError and s.status == StRetry and s.enableReachable)

  // AUD-004 witness: Enable Music while SFX runs + mute stays respected.
  run enableMusicAndMuteRespectTest =
    init
      .then(env_passive_boot(SurfaceStandalone))
      .then(app_preload_manifest)
      .then(env_manifest_ready)
      .then(env_sfx_activity(true, true))
      .then(env_trusted_gesture(RouteDirectDeck))
      .then(env_resolve_context({ ctxId: 0, attempt: 1, hadActivation: true }, true))
      .then(env_resolve_deck({ attempt: 1, track: "ost_02_sunlit_moonmeadow", route: RouteDirectDeck, hadActivation: true }, false, true))
      .expect(inv_aud_all and s.context == CtxRunning and s.enableReachable)
      .then(app_enable_music(RouteDirectDeck))
      .expect(inv_aud_all and s.attempt == 2 and s.requestedPlay)
      .then(app_toggle_mute(true))
      .then(app_enable_music(RouteDirectDeck))
      .expect(inv_aud_all and s.muted and s.status == StMute and s.liveVoices == 0)

  // AUD-005 & AUD-009 witness: late attempt A after accepted attempt B + teardown.
  run staleFinishAndTeardownTest =
    init
      .then(env_passive_boot(SurfaceStandalone))
      .then(app_preload_manifest)
      .then(env_manifest_ready)
      .then(env_trusted_gesture(RouteDirectDeck)) // attempt 1 (track meadow)
      .then(app_select_track("ost_04_starlight_canyon")) // attempt 2 (track canyon)
      .then(env_resolve_deck({ attempt: 2, track: "ost_04_starlight_canyon", route: RouteDirectDeck, hadActivation: true }, true, false))
      .expect(inv_aud_all and s.attempt == 2 and s.selected == "ost_04_starlight_canyon" and s.liveVoices == 1)
      .then(env_resolve_deck({ attempt: 1, track: "ost_02_sunlit_moonmeadow", route: RouteDirectDeck, hadActivation: true }, true, false))
      .expect(inv_aud_all and s.lastAction == ActStaleCallback and s.selected == "ost_04_starlight_canyon" and s.liveVoices == 1)
      .then(env_teardown)
      .expect(inv_aud_all and s.context == CtxClosed and s.liveVoices == 0)

  // AUD-006 witness: routed fixture silence with positive unrelated SFX drives bounded recovery.
  run watchdogRoutedZeroRecoveryTest =
    init
      .then(env_passive_boot(SurfaceStandalone))
      .then(app_preload_manifest)
      .then(env_manifest_ready)
      .then(env_sfx_activity(true, true))
      .then(env_trusted_gesture(RouteRoutedFixture))
      .then(env_resolve_deck({ attempt: 1, track: "ost_02_sunlit_moonmeadow", route: RouteRoutedFixture, hadActivation: true }, true, false))
      .then(env_advance_media)
      .then(env_tick(500)) // pass 500 ms startup grace
      .then(env_sample_ost_signal(false))
      .then(env_sample_ost_signal(false))
      .then(env_sample_ost_signal(false)) // 3rd zero window triggers bounded recovery
      .expect(inv_aud_all and s.recoveryTried and s.route == RouteShortBufferFixture and s.attempt == 2)
      .then(env_resolve_deck({ attempt: 2, track: "ost_02_sunlit_moonmeadow", route: RouteShortBufferFixture, hadActivation: true }, true, false))
      .then(env_advance_media)
      .then(env_tick(500))
      .then(env_sample_ost_signal(true))
      .expect(inv_aud_all and s.status == StVerified and s.verifiedAttempt == SomeInt(2))

  // AUD-007 witness: DirectUnverified vs measured positive Worklet Verified.
  run hudDirectVsVerifiedTest =
    init
      .then(env_passive_boot(SurfaceStandalone))
      .then(app_preload_manifest)
      .then(env_manifest_ready)
      .then(env_trusted_gesture(RouteDirectDeck))
      .then(env_resolve_deck({ attempt: 1, track: "ost_02_sunlit_moonmeadow", route: RouteDirectDeck, hadActivation: true }, true, false))
      .then(env_advance_media)
      .expect(inv_aud_all and s.status == StDirectUnverified and s.prompt and s.enableReachable)
      .then(env_trusted_gesture(RouteWorklet))
      .then(env_resolve_deck({ attempt: 2, track: "ost_02_sunlit_moonmeadow", route: RouteWorklet, hadActivation: true }, true, false))
      .then(env_advance_media)
      .then(env_tick(500))
      .then(env_sample_ost_signal(true))
      .expect(inv_aud_all and s.status == StVerified and not(s.prompt))

  // AUD-008 witness: unanswered start reaches 3 s foreground deadline -> actionable Retry.
  run foregroundDeadlineTimeoutTest =
    init
      .then(env_passive_boot(SurfaceStandalone))
      .then(app_preload_manifest)
      .then(env_manifest_ready)
      .then(env_trusted_gesture(RouteDirectDeck))
      .expect(inv_aud_all and s.status == StLoading and s.readyDueMs == 3000)
      .then(env_tick(3000))
      .expect(inv_aud_all and s.status == StRetry and s.enableReachable and s.prompt)
}
