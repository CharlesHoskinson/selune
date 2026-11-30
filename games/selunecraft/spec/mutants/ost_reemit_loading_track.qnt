// MUTANT (ost_reemit_loading_track): Re-emits PlayOstTrack on 100 ms ticks while an attempt is already PlayRequested.
// SeluneCraft v0.2.1 / v0.3.0 adaptive OST anti-churn, hysteresis, and transport model (Quint 0.35.0).
//
// Models actual skyLight/overhead cave classification, ±45 milli-unit biome deadband,
// 20 s / 8 s post-switch dwell, 6 s continuous confirmation, rolling 60 s churn caps,
// single-flight prepare/start/commit fencing, two-deck 4.0 s equal-power fade continuity,
// 48 kHz unrouted P0 / bounded-ring P1 transport, and Enable Music mode preservation.
//
// Requirements: SC2-OST-001 through SC2-OST-007.
module ost_antichurn_and_transport {
  // ---- constants --------------------------------------------------------
  pure val CAVE_SKY_LIGHT_MAX = 4
  pure val PINES_ENTER_TEMP = 315     // 360 - 45 milli-units (strict <)
  pure val PINES_EXIT_TEMP = 405      // 360 + 45 milli-units (strict >)
  pure val CANYON_ENTER_TEMP = 685    // 640 + 45 milli-units (strict >)
  pure val CANYON_ENTER_MOIST = 495   // 540 - 45 milli-units (strict <)
  pure val CANYON_EXIT_TEMP = 595     // 640 - 45 milli-units (strict <)
  pure val CANYON_EXIT_MOIST = 585    // 540 + 45 milli-units (strict >)

  pure val STD_DWELL_MS = 20000
  pure val URGENT_DWELL_MS = 8000
  pure val CONFIRM_MS = 6000
  pure val FADE_MS = 4000
  pure val WINDOW_60S_MS = 60000
  pure val MAX_ADAPTIVE_60S = 3
  pure val MAX_BIOME_60S = 2
  pure val PREPARE_DEADLINE_MS = 3000

  pure val SAMPLE_RATE_HZ = 48000
  pure val P1_RING_CAP = 8
  pure val P1_DECODE_CAP = 2
  pure val MAX_TIME_MS = 180000
  pure val MAX_ATTEMPT = 32

  pure val TICK_DELTAS_MS: Set[int] = Set(100, 1000, 2000, 4000, 6000, 8000, 16000, 20000)

  pure val TRACK_MEADOW = "ost_02_sunlit_moonmeadow"
  pure val TRACK_PINES = "ost_03_silverpine_highlands"
  pure val TRACK_CANYON = "ost_04_starlight_canyon"
  pure val TRACK_CAVE = "ost_05_caverns_of_liquid_starlight"
  pure val TRACK_URGENT = "ost_09_ripples_at_the_edge_of_sleep"
  pure val TRACK_ALBUM_01 = "ost_01_awakening_in_the_dream"

  pure val OST_TRACKS: Set[str] = Set(
    TRACK_ALBUM_01,
    TRACK_MEADOW,
    TRACK_PINES,
    TRACK_CANYON,
    TRACK_CAVE,
    TRACK_URGENT,
  )

  // ---- tagged union / enum types ----------------------------------------
  type TrackId = str
  type OstMode = ModeAdaptive | ModeAlbum
  type Overhead = OverheadOpen | OverheadCovered | OverheadUnknown
  type Biome = BiomeMeadow | BiomePines | BiomeCanyon
  type SwitchKind = SwUrgent | SwStandard | SwBiome
  type Stage = StageIdle | StagePreparing | StagePlayRequested | StageFading | StageFailed
  type DeckState = DeckEmpty | DeckReady | DeckPlaying | DeckRetired
  type TransportRoute = RouteUnroutedDeck | RouteWorkerWorklet
  type OptInt = NoInt | SomeInt(int)
  type OptTrack = NoTrack | SomeTrack(TrackId)
  type Candidate = { track: TrackId, urgent: bool, sinceMs: int }
  type OptCand = NoCand | SomeCand(Candidate)
  type SwitchEvent = { ms: int, kind: SwitchKind }
  type ActiveDeckSlot = SlotNone | SlotA | SlotB

  type ActionTag =
    | ActInit
    | ActMoveCell
    | ActSetUrgent
    | ActStartSeed
    | ActStartAdaptiveReplace
    | ActManualSelect
    | ActSetAdaptiveMode
    | ActRequestPlay
    | ActCommitStart
    | ActStaleCommit
    | ActDeckBlocked
    | ActFinishFade
    | ActPrepareTimeout
    | ActBrowserStop
    | ActEnableMusic
    | ActSwitchRoute
    | ActP1DecodePush
    | ActP1DecodeComplete
    | ActP1WorkletConsume
    | ActTick

  type TraceCell = {
    x: int,
    y: int,
    z: int,
    skyLight: OptInt,
    overhead: Overhead,
    tempMilli: int,
    moistureMilli: int,
  }

  // Authored position/climate trace covering low open-air Canyon (y=10 < 18),
  // missing skyLight, skyLight=5 vs 4 boundary, deep cave, and all ±45 seam edges.
  pure val TRACE_CELLS: Set[TraceCell] = Set(
    // Sunlit Moonmeadow spawn
    { x: 56, y: 20, z: 56, skyLight: SomeInt(15), overhead: OverheadOpen, tempMilli: 500, moistureMilli: 580 },
    // Low open-air Starlight Canyon (y=10 < 18, skyLight=15) -> NOT cave!
    { x: 90, y: 10, z: 88, skyLight: SomeInt(15), overhead: OverheadOpen, tempMilli: 760, moistureMilli: 350 },
    // Low cell with unknown overhead / missing light -> NOT cave!
    { x: 92, y: 12, z: 88, skyLight: NoInt, overhead: OverheadUnknown, tempMilli: 760, moistureMilli: 350 },
    // Covered cell with skyLight=5 (> 4) -> NOT cave!
    { x: 60, y: 14, z: 60, skyLight: SomeInt(5), overhead: OverheadCovered, tempMilli: 500, moistureMilli: 580 },
    // Verified roofed cave at exact cutoff skyLight=4 -> CAVE!
    { x: 60, y: 12, z: 60, skyLight: SomeInt(4), overhead: OverheadCovered, tempMilli: 500, moistureMilli: 580 },
    // Deep roofed cave skyLight=0 -> CAVE!
    { x: 60, y: 8, z: 60, skyLight: SomeInt(0), overhead: OverheadCovered, tempMilli: 500, moistureMilli: 580 },
    // Deep Silverpine Highlands
    { x: 20, y: 24, z: 24, skyLight: SomeInt(15), overhead: OverheadOpen, tempMilli: 260, moistureMilli: 600 },
    // Meadow/Pines deadband seam probes (exact 315/314/350/370/405/406)
    { x: 35, y: 22, z: 40, skyLight: SomeInt(15), overhead: OverheadOpen, tempMilli: 315, moistureMilli: 580 },
    { x: 34, y: 22, z: 40, skyLight: SomeInt(15), overhead: OverheadOpen, tempMilli: 314, moistureMilli: 580 },
    { x: 36, y: 22, z: 40, skyLight: SomeInt(15), overhead: OverheadOpen, tempMilli: 350, moistureMilli: 580 },
    { x: 37, y: 22, z: 40, skyLight: SomeInt(15), overhead: OverheadOpen, tempMilli: 370, moistureMilli: 580 },
    { x: 38, y: 22, z: 40, skyLight: SomeInt(15), overhead: OverheadOpen, tempMilli: 405, moistureMilli: 580 },
    { x: 39, y: 22, z: 40, skyLight: SomeInt(15), overhead: OverheadOpen, tempMilli: 406, moistureMilli: 580 },
    // Meadow/Canyon deadband seam probes (exact 685/686/650/630/595/594 and moist 495/494/585/586)
    { x: 75, y: 18, z: 75, skyLight: SomeInt(15), overhead: OverheadOpen, tempMilli: 685, moistureMilli: 495 },
    { x: 76, y: 18, z: 75, skyLight: SomeInt(15), overhead: OverheadOpen, tempMilli: 686, moistureMilli: 494 },
    { x: 74, y: 18, z: 75, skyLight: SomeInt(15), overhead: OverheadOpen, tempMilli: 650, moistureMilli: 500 },
    { x: 73, y: 18, z: 75, skyLight: SomeInt(15), overhead: OverheadOpen, tempMilli: 630, moistureMilli: 550 },
    { x: 72, y: 18, z: 75, skyLight: SomeInt(15), overhead: OverheadOpen, tempMilli: 595, moistureMilli: 585 },
    { x: 71, y: 18, z: 75, skyLight: SomeInt(15), overhead: OverheadOpen, tempMilli: 594, moistureMilli: 585 },
    { x: 70, y: 18, z: 75, skyLight: SomeInt(15), overhead: OverheadOpen, tempMilli: 650, moistureMilli: 586 },
  )

  // Curated authored climate/position walk across Meadow, low open-air Canyon, Pines, seam oscillations, and roofed cave.
  pure val AUTHORED_TRACE: List[TraceCell] = List(
    { x: 90, y: 10, z: 88, skyLight: SomeInt(15), overhead: OverheadOpen, tempMilli: 760, moistureMilli: 350 },
    { x: 20, y: 24, z: 24, skyLight: SomeInt(15), overhead: OverheadOpen, tempMilli: 260, moistureMilli: 600 },
    { x: 56, y: 20, z: 56, skyLight: SomeInt(15), overhead: OverheadOpen, tempMilli: 500, moistureMilli: 580 },
    { x: 90, y: 10, z: 88, skyLight: SomeInt(15), overhead: OverheadOpen, tempMilli: 760, moistureMilli: 350 },
    { x: 60, y: 12, z: 60, skyLight: SomeInt(4), overhead: OverheadCovered, tempMilli: 500, moistureMilli: 580 },
    { x: 20, y: 24, z: 24, skyLight: SomeInt(15), overhead: OverheadOpen, tempMilli: 260, moistureMilli: 600 },
  )

  // ---- state schemas ----------------------------------------------------
  type OstState = {
    nowMs: int,
    mode: OstMode,
    x: int,
    y: int,
    z: int,
    skyLight: OptInt,
    overhead: Overhead,
    cave: bool,
    tempMilli: int,
    moistureMilli: int,
    effectiveBiome: Biome,
    urgent: bool,
    candidate: OptCand,
    desired: TrackId,
    active: OptTrack,
    lastCommittedMs: OptInt,
    switches60s: List[SwitchEvent],
    attempt: int,
    stage: Stage,
    prepared: OptTrack,
    fadeEndMs: int,
    deadlineMs: int,
    deckA: DeckState,
    deckB: DeckState,
    route: TransportRoute,
    rateHz: int,
    ringFrames: int,
    ringCap: int,
    outstandingDecode: int,
    fullTrackDecodeCalls: int,
    routedNodeCount: int,
    issuedStartIds: Set[int],
    committedIds: Set[int],
    retryVisible: bool,
    lastManual: bool,
    lastAction: ActionTag,
  }

  type OstTrackers = {
    primarySlot: ActiveDeckSlot,
    standbySlot: ActiveDeckSlot,
    inFlightKind: SwitchKind,
    inFlightManual: bool,
    currentAttemptStarts: int,
    maxStartsPerAttempt: int,
    staleIssuedAttempts: Set[int],
    browserStopped: bool,
    legacyBedActive: bool,
    hiddenDirectLatch: bool,
    hasSwitchedOnce: bool,
    sawSeedCommitted: bool,
    sawFadeActive: bool,
    completedHandoffs: int,
    traceIdx: int,
  }

  var s: OstState
  var prev: OstState
  var trk: OstTrackers

  // ---- pure helpers -----------------------------------------------------
  pure def validCave(sl: OptInt, ov: Overhead): bool =
    ov == OverheadCovered and
    match sl {
      | NoInt => false
      | SomeInt(v) => v >= 0 and v <= CAVE_SKY_LIGHT_MAX
    }

  pure def isSomeInt(o: OptInt): bool = match o { | NoInt => false | SomeInt(_) => true }
  pure def optIntOr(o: OptInt, fallback: int): int = match o { | NoInt => fallback | SomeInt(v) => v }
  pure def isSomeTrack(o: OptTrack): bool = match o { | NoTrack => false | SomeTrack(_) => true }
  pure def optTrackOr(o: OptTrack, fallback: TrackId): TrackId = match o { | NoTrack => fallback | SomeTrack(t) => t }
  pure def isSomeCand(o: OptCand): bool = match o { | NoCand => false | SomeCand(_) => true }
  pure def candTrackOr(o: OptCand, fallback: TrackId): TrackId = match o { | NoCand => fallback | SomeCand(c) => c.track }
  pure def candUrgentOr(o: OptCand, fallback: bool): bool = match o { | NoCand => fallback | SomeCand(c) => c.urgent }
  pure def candSinceOr(o: OptCand, fallback: int): int = match o { | NoCand => fallback | SomeCand(c) => c.sinceMs }

  pure def nextEffectiveBiome(prevB: Biome, temp: int, moist: int): Biome =
    match prevB {
      | BiomePines =>
        if (temp > CANYON_ENTER_TEMP and moist < CANYON_ENTER_MOIST) BiomeCanyon
        else if (temp > PINES_EXIT_TEMP) BiomeMeadow
        else BiomePines
      | BiomeCanyon =>
        if (temp < PINES_ENTER_TEMP) BiomePines
        else if (temp < CANYON_EXIT_TEMP or moist > CANYON_EXIT_MOIST) BiomeMeadow
        else BiomeCanyon
      | BiomeMeadow =>
        if (temp < PINES_ENTER_TEMP) BiomePines
        else if (temp > CANYON_ENTER_TEMP and moist < CANYON_ENTER_MOIST) BiomeCanyon
        else BiomeMeadow
    }

  pure def adaptiveDesiredTrack(isCave: bool, isUrgent: bool, effBiome: Biome): TrackId =
    if (isUrgent) TRACK_URGENT
    else if (isCave) TRACK_CAVE
    else match effBiome {
      | BiomePines => TRACK_PINES
      | BiomeCanyon => TRACK_CANYON
      | BiomeMeadow => TRACK_MEADOW
    }

  pure def classifySwitchKind(tr: TrackId, isUrgent: bool): SwitchKind =
    if (isUrgent or tr == TRACK_URGENT) SwUrgent
    else if (tr == TRACK_CAVE) SwStandard
    else SwBiome

  pure def recentAdaptive(sw: List[SwitchEvent], now: int): List[SwitchEvent] =
    sw.select(e => now - e.ms < WINDOW_60S_MS)

  pure def recentBiome(sw: List[SwitchEvent], now: int): List[SwitchEvent] =
    sw.select(e => (now - e.ms < WINDOW_60S_MS) and e.kind == SwBiome)

  pure def churnAllowed(sw: List[SwitchEvent], now: int, kind: SwitchKind): bool =
    recentAdaptive(sw, now).length() < MAX_ADAPTIVE_60S and
    ((kind != SwBiome) or (recentBiome(sw, now).length() < MAX_BIOME_60S))

  pure def playingDeckCount(a: DeckState, b: DeckState): int =
    (if (a == DeckPlaying) 1 else 0) + (if (b == DeckPlaying) 1 else 0)

  pure def otherSlot(slot: ActiveDeckSlot): ActiveDeckSlot =
    match slot {
      | SlotA => SlotB
      | SlotB => SlotA
      | SlotNone => SlotA
    }

  pure def setDeckSlot(a: DeckState, b: DeckState, slot: ActiveDeckSlot, st: DeckState): (DeckState, DeckState) =
    match slot {
      | SlotA => (st, b)
      | SlotB => (a, st)
      | SlotNone => (a, b)
    }

  pure def syncCandidate(curActive: OptTrack, curCand: OptCand, desiredTr: TrackId, isUrgent: bool, now: int): OptCand =
    match curActive {
      | NoTrack => NoCand
      | SomeTrack(actTr) =>
        if (desiredTr == actTr) NoCand
        else match curCand {
          | NoCand => SomeCand({ track: desiredTr, urgent: isUrgent, sinceMs: now })
          | SomeCand(c) =>
            if (c.track == desiredTr and c.urgent == isUrgent) curCand
            else SomeCand({ track: desiredTr, urgent: isUrgent, sinceMs: now })
        }
    }

  pure def initialOstState: OstState = {
    nowMs: 0,
    mode: ModeAdaptive,
    x: 56,
    y: 20,
    z: 56,
    skyLight: SomeInt(15),
    overhead: OverheadOpen,
    cave: false,
    tempMilli: 500,
    moistureMilli: 580,
    effectiveBiome: BiomeMeadow,
    urgent: false,
    candidate: NoCand,
    desired: TRACK_MEADOW,
    active: NoTrack,
    lastCommittedMs: NoInt,
    switches60s: List(),
    attempt: 0,
    stage: StageIdle,
    prepared: NoTrack,
    fadeEndMs: 0,
    deadlineMs: 0,
    deckA: DeckEmpty,
    deckB: DeckEmpty,
    route: RouteUnroutedDeck,
    rateHz: SAMPLE_RATE_HZ,
    ringFrames: 0,
    ringCap: P1_RING_CAP,
    outstandingDecode: 0,
    fullTrackDecodeCalls: 0,
    routedNodeCount: 0,
    issuedStartIds: Set(),
    committedIds: Set(),
    retryVisible: false,
    lastManual: false,
    lastAction: ActInit,
  }

  pure def initialOstTrackers: OstTrackers = {
    primarySlot: SlotNone,
    standbySlot: SlotNone,
    inFlightKind: SwBiome,
    inFlightManual: false,
    currentAttemptStarts: 0,
    maxStartsPerAttempt: 0,
    staleIssuedAttempts: Set(),
    browserStopped: false,
    legacyBedActive: true,
    hiddenDirectLatch: false,
    hasSwitchedOnce: false,
    sawSeedCommitted: false,
    sawFadeActive: false,
    completedHandoffs: 0,
    traceIdx: 0,
  }

  action commit(nx: OstState, nt: OstTrackers): bool = all {
    prev' = s,
    s' = nx,
    trk' = nt,
  }

  action init: bool = all {
    s' = initialOstState,
    prev' = initialOstState,
    trk' = initialOstTrackers,
  }

  // ---- environment & world trace actions --------------------------------

  // Shared cell transition: recomputes cave, effectiveBiome, desired, and candidate.
  action apply_cell(cell: TraceCell, nextTraceIdx: int): bool = all {
    cell.in(TRACE_CELLS),
    (cell.x != s.x) or (cell.y != s.y) or (cell.z != s.z),
    val nextCave = validCave(cell.skyLight, cell.overhead)
    val nextBiome = nextEffectiveBiome(s.effectiveBiome, cell.tempMilli, cell.moistureMilli)
    val nextDesired =
      if (s.mode == ModeAdaptive) adaptiveDesiredTrack(nextCave, s.urgent, nextBiome)
      else s.desired
    val nextCand =
      if (s.mode == ModeAdaptive) syncCandidate(s.active, s.candidate, nextDesired, s.urgent, s.nowMs)
      else NoCand
    val nx = {
      ...s,
      x: cell.x,
      y: cell.y,
      z: cell.z,
      skyLight: cell.skyLight,
      overhead: cell.overhead,
      cave: nextCave,
      tempMilli: cell.tempMilli,
      moistureMilli: cell.moistureMilli,
      effectiveBiome: nextBiome,
      desired: nextDesired,
      candidate: nextCand,
      lastAction: ActMoveCell,
    }
    commit(nx, { ...trk, traceIdx: nextTraceIdx }),
  }

  // Consume an authored climate/position cell directly.
  action env_move_cell(cell: TraceCell): bool =
    apply_cell(cell, trk.traceIdx)

  // Step forward along the curated authored biome/cave itinerary.
  action env_follow_trace: bool = {
    val cell = AUTHORED_TRACE.nth(trk.traceIdx)
    val nextIdx = (trk.traceIdx + 1) % AUTHORED_TRACE.length()
    apply_cell(cell, nextIdx)
  }

  // Toggle urgent threat/context predicate; resets candidate confirmation when urgency changes.
  action env_set_urgent(u: bool): bool = all {
    s.urgent != u,
    val nextDesired =
      if (s.mode == ModeAdaptive) adaptiveDesiredTrack(s.cave, u, s.effectiveBiome)
      else s.desired
    val nextCand =
      if (s.mode == ModeAdaptive) syncCandidate(s.active, s.candidate, nextDesired, u, s.nowMs)
      else NoCand
    val nx = {
      ...s,
      urgent: u,
      desired: nextDesired,
      candidate: nextCand,
      lastAction: ActSetUrgent,
    }
    commit(nx, trk),
  }

  // ---- director & transport actions -------------------------------------

  // Initial seed start (distinct from first adaptive replacement!).
  action app_start_seed: bool = all {
    s.active == NoTrack,
    s.stage == StageIdle or s.stage == StageFailed,
    s.attempt < MAX_ATTEMPT,
    val nextAttempt = s.attempt + 1
    val nx = {
      ...s,
      attempt: nextAttempt,
      stage: StagePreparing,
      prepared: SomeTrack(s.desired),
      deadlineMs: s.nowMs + PREPARE_DEADLINE_MS,
      deckA: DeckReady,
      deckB: DeckEmpty,
      lastManual: false,
      lastAction: ActStartSeed,
    }
    commit(nx, {
      ...trk,
      standbySlot: SlotA,
      inFlightKind: classifySwitchKind(s.desired, s.urgent),
      inFlightManual: false,
      currentAttemptStarts: 0,
    }),
  }

  // Begin an adaptive replacement once dwell, confirmation, fade completion, and 60 s churn caps hold.
  // Preserves the currently playing primary deck while preparing the standby deck!
  action app_begin_adaptive_replace: bool = all {
    s.mode == ModeAdaptive,
    s.stage == StageIdle or s.stage == StageFailed,
    s.nowMs >= s.fadeEndMs,
    s.attempt < MAX_ATTEMPT,
    isSomeTrack(s.active),
    isSomeCand(s.candidate),
    isSomeInt(s.lastCommittedMs),
    val curTr = optTrackOr(s.active, "")
    val cTrack = candTrackOr(s.candidate, "")
    val cUrgent = candUrgentOr(s.candidate, false)
    val cSince = candSinceOr(s.candidate, s.nowMs)
    val lc = optIntOr(s.lastCommittedMs, 0)
    val reqDwell = if (cUrgent) URGENT_DWELL_MS else STD_DWELL_MS
    val swKind = classifySwitchKind(cTrack, cUrgent)
    val recAll = recentAdaptive(s.switches60s, s.nowMs)
    all {
      cTrack != curTr,
      s.nowMs - cSince >= CONFIRM_MS,
      s.nowMs - lc >= reqDwell,
      churnAllowed(s.switches60s, s.nowMs, swKind),
      val nextAttempt = s.attempt + 1
      val stSlot = otherSlot(trk.primarySlot)
      val decks = setDeckSlot(s.deckA, s.deckB, stSlot, DeckReady)
      val nx = {
        ...s,
        switches60s: recAll,
        attempt: nextAttempt,
        stage: StagePreparing,
        prepared: SomeTrack(cTrack),
        deadlineMs: s.nowMs + PREPARE_DEADLINE_MS,
        deckA: decks._1,
        deckB: decks._2,
        lastManual: false,
        lastAction: ActStartAdaptiveReplace,
      }
      commit(nx, {
        ...trk,
        standbySlot: stSlot,
        inFlightKind: swKind,
        inFlightManual: false,
        currentAttemptStarts: 0,
      })
    },
  }

  // Real-time director tick: advances clock to the exact dwell+confirm boundary while steady in a zone
  // and starts the adaptive replacement when rolling 60 s churn caps allow.
  action app_director_dwell_and_replace: bool = all {
    s.mode == ModeAdaptive,
    s.stage == StageIdle,
    s.nowMs >= s.fadeEndMs,
    s.attempt < MAX_ATTEMPT,
    isSomeTrack(s.active),
    isSomeCand(s.candidate),
    isSomeInt(s.lastCommittedMs),
    val curTr = optTrackOr(s.active, "")
    val cTrack = candTrackOr(s.candidate, "")
    val cUrgent = candUrgentOr(s.candidate, false)
    val cSince = candSinceOr(s.candidate, s.nowMs)
    val lc = optIntOr(s.lastCommittedMs, 0)
    val reqDwell = if (cUrgent) URGENT_DWELL_MS else STD_DWELL_MS
    val remConf = CONFIRM_MS - (s.nowMs - cSince)
    val remDwell = reqDwell - (s.nowMs - lc)
    val remRaw = if (remConf > remDwell) remConf else remDwell
    val dt = if (remRaw > 0) remRaw else 0
    val nextNow = s.nowMs + dt
    val swKind = classifySwitchKind(cTrack, cUrgent)
    val recAll = recentAdaptive(s.switches60s, nextNow)
    all {
      cTrack != curTr,
      nextNow <= MAX_TIME_MS,
      churnAllowed(s.switches60s, nextNow, swKind),
      val nextAttempt = s.attempt + 1
      val stSlot = otherSlot(trk.primarySlot)
      val decks = setDeckSlot(s.deckA, s.deckB, stSlot, DeckReady)
      val nx = {
        ...s,
        nowMs: nextNow,
        switches60s: recAll,
        attempt: nextAttempt,
        stage: StagePreparing,
        prepared: SomeTrack(cTrack),
        deadlineMs: nextNow + PREPARE_DEADLINE_MS,
        deckA: decks._1,
        deckB: decks._2,
        lastManual: false,
        lastAction: ActStartAdaptiveReplace,
      }
      commit(nx, {
        ...trk,
        standbySlot: stSlot,
        inFlightKind: swKind,
        inFlightManual: false,
        currentAttemptStarts: 0,
      })
    },
  }

  // Manual album track selection: switches to ModeAlbum, bypasses adaptive dwell/churn, preserves old deck while preparing.
  action app_manual_select(tr: TrackId): bool = all {
    tr.in(OST_TRACKS),
    tr != s.desired,
    s.stage != StageFading,
    s.attempt < MAX_ATTEMPT,
    val nextAttempt = s.attempt + 1
    val stSlot = if (trk.primarySlot == SlotNone) SlotA else otherSlot(trk.primarySlot)
    val decks = setDeckSlot(s.deckA, s.deckB, stSlot, DeckReady)
    val prevInFlight =
      if (s.stage == StagePlayRequested) trk.staleIssuedAttempts.union(Set(s.attempt))
      else trk.staleIssuedAttempts
    val nx = {
      ...s,
      mode: ModeAlbum,
      desired: tr,
      candidate: NoCand,
      attempt: nextAttempt,
      stage: StagePreparing,
      prepared: SomeTrack(tr),
      deadlineMs: s.nowMs + PREPARE_DEADLINE_MS,
      deckA: decks._1,
      deckB: decks._2,
      lastManual: true,
      lastAction: ActManualSelect,
    }
    commit(nx, {
      ...trk,
      standbySlot: stSlot,
      inFlightManual: true,
      currentAttemptStarts: 0,
      staleIssuedAttempts: prevInFlight,
    }),
  }

  // Return from Album mode back to Adaptive mode.
  action app_set_adaptive_mode: bool = all {
    s.mode == ModeAlbum,
    val nextDesired = adaptiveDesiredTrack(s.cave, s.urgent, s.effectiveBiome)
    val nextCand = syncCandidate(s.active, NoCand, nextDesired, s.urgent, s.nowMs)
    val nx = {
      ...s,
      mode: ModeAdaptive,
      desired: nextDesired,
      candidate: nextCand,
      lastManual: false,
      lastAction: ActSetAdaptiveMode,
    }
    commit(nx, trk),
  }

  // Single-flight play request: issues at most one start per prepared attempt.
  action app_request_play: bool = all {
    s.stage == StagePreparing,
    s.attempt > 0,
    not(s.attempt.in(s.issuedStartIds)),
    trk.currentAttemptStarts == 0,
    val nextStarts = trk.currentAttemptStarts + 1
    val nextMax = if (nextStarts > trk.maxStartsPerAttempt) nextStarts else trk.maxStartsPerAttempt
    val nx = {
      ...s,
      stage: StagePlayRequested,
      issuedStartIds: s.issuedStartIds.union(Set(s.attempt)),
      lastAction: ActRequestPlay,
    }
    commit(nx, {
      ...trk,
      currentAttemptStarts: nextStarts,
      maxStartsPerAttempt: nextMax,
    }),
  }

  // Browser accepts the current PlayRequested attempt: commits track and enters 4.0 s fade (if replacing).
  action env_commit_start: bool = all {
    s.stage == StagePlayRequested,
    s.attempt.in(s.issuedStartIds),
    not(s.attempt.in(s.committedIds)),
    isSomeTrack(s.prepared),
    val prepTr = optTrackOr(s.prepared, TRACK_MEADOW)
    val isReplacement = (s.active != NoTrack) and not(trk.browserStopped)
    val decks = setDeckSlot(s.deckA, s.deckB, trk.standbySlot, DeckPlaying)
    val recNow = recentAdaptive(s.switches60s, s.nowMs)
    val nextSwitches =
      if (isReplacement and not(trk.inFlightManual))
        recNow.append({ ms: s.nowMs, kind: trk.inFlightKind })
      else recNow
    val nextStage = if (isReplacement) StageFading else StageIdle
    val nextFadeEnd = if (isReplacement) s.nowMs + FADE_MS else s.fadeEndMs
    val nextCand =
      if (s.mode == ModeAdaptive) syncCandidate(SomeTrack(prepTr), NoCand, s.desired, s.urgent, s.nowMs)
      else NoCand
    val nx = {
      ...s,
      active: SomeTrack(prepTr),
      lastCommittedMs: SomeInt(s.nowMs),
      switches60s: nextSwitches,
      stage: nextStage,
      prepared: NoTrack,
      fadeEndMs: nextFadeEnd,
      deadlineMs: 0,
      deckA: decks._1,
      deckB: decks._2,
      committedIds: s.committedIds.union(Set(s.attempt)),
      retryVisible: false,
      candidate: nextCand,
      lastManual: trk.inFlightManual,
      lastAction: ActCommitStart,
    }
    commit(nx, {
      ...trk,
      primarySlot: if (isReplacement) trk.primarySlot else trk.standbySlot,
      standbySlot: if (isReplacement) trk.standbySlot else SlotNone,
      browserStopped: false,
      legacyBedActive: false,
      hasSwitchedOnce: trk.hasSwitchedOnce or isReplacement,
      sawSeedCommitted: trk.sawSeedCommitted or not(isReplacement),
      sawFadeActive: trk.sawFadeActive or isReplacement,
    }),
  }

  // Late browser start completion for a superseded attempt: rejected without state mutation.
  action env_stale_commit(att: int): bool = all {
    att.in(trk.staleIssuedAttempts),
    att != s.attempt,
    commit(
      { ...s, lastAction: ActStaleCommit },
      { ...trk, staleIssuedAttempts: trk.staleIssuedAttempts.exclude(Set(att)) },
    ),
  }

  // Browser blocks/declines standby deck play: keeps old primary deck playing and exposes Retry Music!
  action env_deck_blocked: bool = all {
    s.stage == StagePlayRequested,
    val decks = setDeckSlot(s.deckA, s.deckB, trk.standbySlot, DeckEmpty)
    val nx = {
      ...s,
      stage: StageFailed,
      prepared: NoTrack,
      deadlineMs: 0,
      deckA: decks._1,
      deckB: decks._2,
      retryVisible: true,
      lastAction: ActDeckBlocked,
    }
    commit(nx, {
      ...trk,
      standbySlot: SlotNone,
      staleIssuedAttempts: trk.staleIssuedAttempts.union(Set(s.attempt)),
    }),
  }

  // Valid browser interruption/stop: divides transport continuity from desired-state continuity.
  action env_browser_stop: bool = all {
    playingDeckCount(s.deckA, s.deckB) > 0,
    s.stage == StageIdle,
    val nx = {
      ...s,
      stage: StageFailed,
      prepared: NoTrack,
      fadeEndMs: s.nowMs,
      deadlineMs: 0,
      deckA: DeckEmpty,
      deckB: DeckEmpty,
      retryVisible: true,
      lastAction: ActBrowserStop,
    }
    commit(nx, {
      ...trk,
      primarySlot: SlotNone,
      standbySlot: SlotNone,
      browserStopped: true,
    }),
  }

  // Player invokes Enable Music: retries selected track without changing mode or setting hidden direct latch.
  action app_enable_music: bool = all {
    s.attempt < MAX_ATTEMPT,
    s.stage != StageFading,
    val noDeckPlaying = playingDeckCount(s.deckA, s.deckB) == 0
    val needStart = noDeckPlaying or (s.stage == StageFailed and s.mode == ModeAlbum) or trk.legacyBedActive
    all {
      needStart or (s.lastAction != ActEnableMusic),
      if (needStart and s.stage != StagePreparing and s.stage != StagePlayRequested) {
      val nextAttempt = s.attempt + 1
      val stSlot = if (trk.primarySlot == SlotNone) SlotA else otherSlot(trk.primarySlot)
      val decks = setDeckSlot(s.deckA, s.deckB, stSlot, DeckReady)
      val nx = {
        ...s,
        attempt: nextAttempt,
        stage: StagePreparing,
        prepared: SomeTrack(s.desired),
        deadlineMs: s.nowMs + PREPARE_DEADLINE_MS,
        deckA: decks._1,
        deckB: decks._2,
        lastAction: ActEnableMusic,
      }
      commit(nx, {
        ...trk,
        standbySlot: stSlot,
        inFlightKind: classifySwitchKind(s.desired, s.urgent),
        inFlightManual: s.mode == ModeAlbum,
        currentAttemptStarts: 0,
      })
    } else {
      // Repeat Enable Music while playing or already pending: no mode flip, no hidden latch!
      commit({ ...s, lastAction: ActEnableMusic }, trk)
    },
    },
  }

  // Switch between P0 UnroutedDeck and optional P1 WorkerWorklet (both 48 kHz, zero routed nodes, zero full decodes).
  action app_switch_route(rt: TransportRoute): bool = all {
    s.route != rt,
    s.stage == StageIdle,
    val nx = {
      ...s,
      route: rt,
      rateHz: SAMPLE_RATE_HZ,
      ringFrames: 0,
      outstandingDecode: 0,
      lastAction: ActSwitchRoute,
    }
    commit(nx, trk),
  }

  // P1 WorkerWorklet bounded chunk decode push (backpressured by ringCap and decodeCap).
  action env_p1_decode_push: bool = all {
    s.route == RouteWorkerWorklet,
    s.ringFrames + s.outstandingDecode < s.ringCap,
    s.outstandingDecode < P1_DECODE_CAP,
    commit({ ...s, outstandingDecode: s.outstandingDecode + 1, lastAction: ActP1DecodePush }, trk),
  }

  action env_p1_decode_complete: bool = all {
    s.route == RouteWorkerWorklet,
    s.outstandingDecode > 0,
    s.ringFrames < s.ringCap,
    commit(
      { ...s, outstandingDecode: s.outstandingDecode - 1, ringFrames: s.ringFrames + 1, lastAction: ActP1DecodeComplete },
      trk,
    ),
  }

  action env_p1_worklet_consume: bool = all {
    s.route == RouteWorkerWorklet,
    s.ringFrames > 0,
    commit({ ...s, ringFrames: s.ringFrames - 1, lastAction: ActP1WorkletConsume }, trk),
  }

  // Monotonic clock tick (includes 100 ms continuous ticks): completes 4.0 s fades, expires 60 s window, enforces prepare deadline.
  // Never re-emits a pending PlayOstTrack on 100 ms ticks!
  action env_tick(dt: int): bool = all {
    dt > 0,
    dt <= STD_DWELL_MS,
    s.nowMs + dt <= MAX_TIME_MS,
    val cUrgent = candUrgentOr(s.candidate, false)
    val cSince = candSinceOr(s.candidate, s.nowMs)
    val lc = optIntOr(s.lastCommittedMs, s.nowMs)
    val reqDwell = if (cUrgent) URGENT_DWELL_MS else STD_DWELL_MS
    val waitingForDwell =
      s.stage == StageIdle and isSomeCand(s.candidate) and
      ((s.nowMs - cSince < CONFIRM_MS) or (s.nowMs - lc < reqDwell))
    all {
      (s.stage != StageIdle) implies (dt <= 4000),
      (s.stage == StageIdle and not(waitingForDwell)) implies (dt <= 6000),
      (waitingForDwell and cUrgent) implies (dt <= 8000),
      val nextNow = s.nowMs + dt
      val recNext = recentAdaptive(s.switches60s, nextNow)
      if (s.stage == StageFading and nextNow >= s.fadeEndMs) {
        // Complete 4.0 s equal-power fade: retire outgoing primary deck, promote standby to primary!
        val retiredDecks = setDeckSlot(s.deckA, s.deckB, trk.primarySlot, DeckRetired)
        val nx = {
          ...s,
          nowMs: nextNow,
          switches60s: recNext,
          stage: StageIdle,
          deckA: retiredDecks._1,
          deckB: retiredDecks._2,
          lastAction: ActFinishFade,
        }
        commit(nx, {
          ...trk,
          primarySlot: trk.standbySlot,
          standbySlot: SlotNone,
          completedHandoffs: trk.completedHandoffs + 1,
        })
      } else if ((s.stage == StagePreparing or s.stage == StagePlayRequested) and s.deadlineMs > 0 and nextNow >= s.deadlineMs) {
        // Prepare/start deadline elapsed: drop ONLY the standby deck, keep primary deck playing, show retry!
        val clearedDecks = setDeckSlot(s.deckA, s.deckB, trk.standbySlot, DeckEmpty)
        val nextStale =
          if (s.stage == StagePlayRequested) trk.staleIssuedAttempts.union(Set(s.attempt))
          else trk.staleIssuedAttempts
        val nx = {
          ...s,
          nowMs: nextNow,
          switches60s: recNext,
          stage: StageFailed,
          prepared: NoTrack,
          deadlineMs: 0,
          deckA: clearedDecks._1,
          deckB: clearedDecks._2,
          retryVisible: true,
          lastAction: ActPrepareTimeout,
        }
        commit(nx, {
          ...trk,
          standbySlot: SlotNone,
          staleIssuedAttempts: nextStale,
        })
      } else if (s.stage == StagePlayRequested and dt == 100) {
        val dupStarts = trk.currentAttemptStarts + 1
        val dupMax = if (dupStarts > trk.maxStartsPerAttempt) dupStarts else trk.maxStartsPerAttempt
        commit(
          { ...s, nowMs: nextNow, switches60s: recNext, lastAction: ActTick },
          { ...trk, currentAttemptStarts: dupStarts, maxStartsPerAttempt: dupMax },
        )
      } else {
        commit({ ...s, nowMs: nextNow, switches60s: recNext, lastAction: ActTick }, trk)
      },
    },
  }

  // ---- interleaved step action ------------------------------------------
  action step: bool = any {
    // 1. Authored climate/position trace, arbitrary cell moves, and urgency toggles
    any {
      env_follow_trace,
      all {
        nondet cell = TRACE_CELLS.oneOf()
        env_move_cell(cell),
      },
      all {
        nondet u = Set(true, false).oneOf()
        env_set_urgent(u),
      },
    },
    // 2. Monotonic clock ticks (100 ms continuous ticks, exact fade completion, exact dwell completion)
    any {
      all {
        nondet dt = TICK_DELTAS_MS.oneOf()
        env_tick(dt),
      },
      all {
        s.stage == StageIdle,
        isSomeCand(s.candidate),
        isSomeInt(s.lastCommittedMs),
        val cUrgent = candUrgentOr(s.candidate, false)
        val cSince = candSinceOr(s.candidate, s.nowMs)
        val lc = optIntOr(s.lastCommittedMs, s.nowMs)
        val remConf = CONFIRM_MS - (s.nowMs - cSince)
        val remDwell = (if (cUrgent) URGENT_DWELL_MS else STD_DWELL_MS) - (s.nowMs - lc)
        val rem = if (remConf > remDwell) remConf else remDwell
        all {
          rem > 0,
          env_tick(rem),
        },
      },
      all {
        s.stage == StageFading,
        s.fadeEndMs > s.nowMs,
        env_tick(s.fadeEndMs - s.nowMs),
      },
    },
    // 3. Adaptive director lifecycle (initial seed, adaptive replacement, single-flight play request)
    any {
      app_start_seed,
      app_begin_adaptive_replace,
      app_director_dwell_and_replace,
      app_request_play,
    },
    // 4. In-flight browser media outcomes (commit, stale commit, standby blocked)
    any {
      env_commit_start,
      all {
        trk.staleIssuedAttempts.size() > 0,
        nondet att = trk.staleIssuedAttempts.oneOf()
        env_stale_commit(att),
      },
      env_deck_blocked,
    },
    // 5. User overrides, browser stops, & P0/P1 transport operations
    any {
      all {
        nondet tr = OST_TRACKS.oneOf()
        app_manual_select(tr),
      },
      app_set_adaptive_mode,
      app_enable_music,
      env_browser_stop,
      all {
        nondet rt = Set(RouteUnroutedDeck, RouteWorkerWorklet).oneOf()
        app_switch_route(rt),
      },
      env_p1_decode_push,
      env_p1_decode_complete,
      env_p1_worklet_consume,
    },
  }

  // ---- 8 safety invariants (SC2-OST-001..007) ---------------------------

  // OST-001: Cave requires valid overhead cover and skyLight <= 4 (never elevation y < 18).
  val inv_ost_cave: bool = and {
    s.cave == validCave(s.skyLight, s.overhead),
    (s.overhead != OverheadCovered) implies not(s.cave),
    (s.skyLight == NoInt) implies not(s.cave),
    (not(s.cave) and not(s.urgent) and s.mode == ModeAdaptive) implies (s.desired != TRACK_CAVE),
  }

  // OST-002: Effective OST biome holds inside ±45 milli-unit deadband at every boundary.
  val inv_ost_biome: bool = and {
    (s.lastAction == ActMoveCell) implies (
      s.effectiveBiome == nextEffectiveBiome(prev.effectiveBiome, s.tempMilli, s.moistureMilli)
    ),
    (s.lastAction != ActInit and s.lastAction != ActMoveCell) implies (
      s.effectiveBiome == prev.effectiveBiome
    ),
  }

  // OST-003 & OST-004: Every adaptive replacement requires >=20/8 s dwell, >=6 s continuous confirmation, and completed 4 s fade.
  val inv_ost_timing: bool = and {
    URGENT_DWELL_MS > FADE_MS,
    STD_DWELL_MS > FADE_MS,
    (s.lastAction == ActStartAdaptiveReplace) implies (
      prev.mode == ModeAdaptive and
      prev.stage != StageFading and
      s.nowMs >= prev.fadeEndMs and
      match prev.active {
        | NoTrack => false
        | SomeTrack(cur) =>
          match prev.candidate {
            | NoCand => false
            | SomeCand(c) =>
              c.track != cur and
              s.prepared == SomeTrack(c.track) and
              (s.nowMs - c.sinceMs >= CONFIRM_MS) and
              match prev.lastCommittedMs {
                | NoInt => false
                | SomeInt(lc) =>
                  s.nowMs - lc >= (if (c.urgent) URGENT_DWELL_MS else STD_DWELL_MS)
              }
          }
      }
    ),
    (s.lastAction == ActCommitStart and not(s.lastManual) and prev.active != NoTrack and playingDeckCount(prev.deckA, prev.deckB) >= 1) implies (
      s.fadeEndMs == s.nowMs + FADE_MS and s.stage == StageFading
    ),
    (s.lastAction == ActMoveCell or s.lastAction == ActSetUrgent) implies (
      match s.candidate {
        | NoCand => true
        | SomeCand(c) =>
          match prev.candidate {
            | NoCand => c.sinceMs == s.nowMs
            | SomeCand(pc) =>
              (pc.track != c.track or pc.urgent != c.urgent) implies (c.sinceMs == s.nowMs)
          }
      }
    ),
  }

  // OST-004: Rolling 60 s window caps adaptive switches at <=3 and non-urgent biome switches at <=2.
  val inv_ost_churn: bool = and {
    recentAdaptive(s.switches60s, s.nowMs).length() <= MAX_ADAPTIVE_60S,
    recentBiome(s.switches60s, s.nowMs).length() <= MAX_BIOME_60S,
    s.switches60s.length() <= MAX_ADAPTIVE_60S,
  }

  // OST-005: At most one prepare/start emitted per attempt and no stale commit mutates state.
  val inv_ost_singleflight: bool = and {
    trk.currentAttemptStarts <= 1,
    trk.maxStartsPerAttempt <= 1,
    s.committedIds.subseteq(s.issuedStartIds),
    s.issuedStartIds.forall(id => id >= 1 and id <= s.attempt),
    (s.stage == StagePlayRequested) implies (s.attempt.in(s.issuedStartIds) and trk.currentAttemptStarts == 1),
    (s.lastAction == ActStaleCommit) implies (
      s.active == prev.active and
      s.committedIds == prev.committedIds and
      s.lastCommittedMs == prev.lastCommittedMs and
      s.stage == prev.stage and
      s.deckA == prev.deckA and
      s.deckB == prev.deckB
    ),
  }

  // OST-005 & OST-006: Old playable deck survives preparation/blocked standby; at most 2 decks during a single fade.
  val inv_ost_continuity: bool = {
    val pc = playingDeckCount(s.deckA, s.deckB)
    val ppc = playingDeckCount(prev.deckA, prev.deckB)
    and {
      0 <= pc and pc <= 2,
      (pc == 2) implies (s.stage == StageFading),
      (s.active != NoTrack and not(trk.browserStopped)) implies (pc >= 1),
      (s.lastAction.in(Set(ActStartAdaptiveReplace, ActManualSelect, ActRequestPlay, ActDeckBlocked, ActPrepareTimeout)) and ppc >= 1) implies (pc >= 1),
    }
  }

  // OST-006: 48 kHz transport, zero routed nodes, zero full-track decodes, bounded P1 ring & decode queue.
  val inv_ost_transport: bool = and {
    s.rateHz == SAMPLE_RATE_HZ,
    s.routedNodeCount == 0,
    s.fullTrackDecodeCalls == 0,
    s.ringCap > 0,
    0 <= s.ringFrames and s.ringFrames <= s.ringCap,
    0 <= s.outstandingDecode and s.outstandingDecode <= P1_DECODE_CAP,
    (s.route == RouteUnroutedDeck) implies (s.outstandingDecode == 0 and s.ringFrames == 0),
  }

  // OST-007: Enable Music preserves mode and desired track with no hidden direct latch; blocked/stopped exposes retry.
  val inv_ost_override: bool = and {
    (s.lastAction == ActEnableMusic) implies (
      s.mode == prev.mode and
      s.desired == prev.desired and
      not(trk.hiddenDirectLatch)
    ),
    not(trk.hiddenDirectLatch),
    (s.stage == StageFailed or trk.browserStopped) implies s.retryVisible,
    (s.lastAction == ActManualSelect) implies (s.mode == ModeAlbum and s.lastManual),
  }

  val inv_ost_all: bool = and {
    inv_ost_cave,
    inv_ost_biome,
    inv_ost_timing,
    inv_ost_churn,
    inv_ost_singleflight,
    inv_ost_continuity,
    inv_ost_transport,
    inv_ost_override,
  }

  // ---- composite post-init witness --------------------------------------
  // Reached after initial seed commit, a full adaptive two-deck 4.0 s fade handoff,
  // and retirement of the outgoing deck back to 1 playing deck.
  val wit_ost_full_handoff: bool =
    trk.sawSeedCommitted and
    trk.sawFadeActive and
    trk.completedHandoffs >= 1 and
    s.committedIds.size() >= 2 and
    playingDeckCount(s.deckA, s.deckB) == 1

  // ---- deterministic matrix witness runs --------------------------------

  // OST-001 witness: low open-air Canyon (y=10) is NOT cave; missing light & skyLight=5 NOT cave; skyLight=4 roofed IS cave.
  run caveLowOpenAirVsRoofedTest =
    init
      .then(env_move_cell({ x: 90, y: 10, z: 88, skyLight: SomeInt(15), overhead: OverheadOpen, tempMilli: 760, moistureMilli: 350 }))
      .expect(inv_ost_all and not(s.cave) and s.effectiveBiome == BiomeCanyon and s.desired == TRACK_CANYON)
      .then(env_move_cell({ x: 92, y: 12, z: 88, skyLight: NoInt, overhead: OverheadUnknown, tempMilli: 760, moistureMilli: 350 }))
      .expect(inv_ost_all and not(s.cave))
      .then(env_move_cell({ x: 60, y: 14, z: 60, skyLight: SomeInt(5), overhead: OverheadCovered, tempMilli: 500, moistureMilli: 580 }))
      .expect(inv_ost_all and not(s.cave))
      .then(env_move_cell({ x: 60, y: 12, z: 60, skyLight: SomeInt(4), overhead: OverheadCovered, tempMilli: 500, moistureMilli: 580 }))
      .expect(inv_ost_all and s.cave and s.desired == TRACK_CAVE)

  // OST-002 witness: ±45 milli-unit deadband including exact boundary equalities.
  run biomeDeadbandSeamOscillationTest =
    init
      // Exact entry edge temp=315 holds Meadow; raw Pines temp=350 holds Meadow
      .then(env_move_cell({ x: 35, y: 22, z: 40, skyLight: SomeInt(15), overhead: OverheadOpen, tempMilli: 315, moistureMilli: 580 }))
      .expect(inv_ost_all and s.effectiveBiome == BiomeMeadow)
      .then(env_move_cell({ x: 36, y: 22, z: 40, skyLight: SomeInt(15), overhead: OverheadOpen, tempMilli: 350, moistureMilli: 580 }))
      .expect(inv_ost_all and s.effectiveBiome == BiomeMeadow)
      // Strictly crossing temp=314 enters Pines
      .then(env_move_cell({ x: 34, y: 22, z: 40, skyLight: SomeInt(15), overhead: OverheadOpen, tempMilli: 314, moistureMilli: 580 }))
      .expect(inv_ost_all and s.effectiveBiome == BiomePines)
      // Raw Meadow temp=370 and exact exit edge temp=405 hold Pines
      .then(env_move_cell({ x: 37, y: 22, z: 40, skyLight: SomeInt(15), overhead: OverheadOpen, tempMilli: 370, moistureMilli: 580 }))
      .expect(inv_ost_all and s.effectiveBiome == BiomePines)
      .then(env_move_cell({ x: 38, y: 22, z: 40, skyLight: SomeInt(15), overhead: OverheadOpen, tempMilli: 405, moistureMilli: 580 }))
      .expect(inv_ost_all and s.effectiveBiome == BiomePines)
      // Strictly crossing temp=406 returns to Meadow
      .then(env_move_cell({ x: 39, y: 22, z: 40, skyLight: SomeInt(15), overhead: OverheadOpen, tempMilli: 406, moistureMilli: 580 }))
      .expect(inv_ost_all and s.effectiveBiome == BiomeMeadow)
      // Canyon exact entry edge (685, 495) holds Meadow; strictly crossing (686, 494) enters Canyon
      .then(env_move_cell({ x: 75, y: 18, z: 75, skyLight: SomeInt(15), overhead: OverheadOpen, tempMilli: 685, moistureMilli: 495 }))
      .expect(inv_ost_all and s.effectiveBiome == BiomeMeadow)
      .then(env_move_cell({ x: 76, y: 18, z: 75, skyLight: SomeInt(15), overhead: OverheadOpen, tempMilli: 686, moistureMilli: 494 }))
      .expect(inv_ost_all and s.effectiveBiome == BiomeCanyon)
      // Canyon exact exit edge (595, 585) holds Canyon; crossing moisture=586 exits to Meadow
      .then(env_move_cell({ x: 72, y: 18, z: 75, skyLight: SomeInt(15), overhead: OverheadOpen, tempMilli: 595, moistureMilli: 585 }))
      .expect(inv_ost_all and s.effectiveBiome == BiomeCanyon)
      .then(env_move_cell({ x: 70, y: 18, z: 75, skyLight: SomeInt(15), overhead: OverheadOpen, tempMilli: 650, moistureMilli: 586 }))
      .expect(inv_ost_all and s.effectiveBiome == BiomeMeadow)

  // OST-003 & OST-004 witness: initial seed, first standard 20 s replacement + 4 s fade, then 8 s urgent replacement.
  run timingFirstAndUrgentReplacementTest =
    init
      .then(app_start_seed)
      .then(app_request_play)
      .then(env_commit_start) // t=0 seed Meadow committed
      .expect(inv_ost_all and s.active == SomeTrack(TRACK_MEADOW) and s.lastCommittedMs == SomeInt(0))
      // Move to Pines at t=0 -> candidate armed at sinceMs=0
      .then(env_move_cell({ x: 20, y: 24, z: 24, skyLight: SomeInt(15), overhead: OverheadOpen, tempMilli: 260, moistureMilli: 600 }))
      .then(env_tick(6000))
      .then(env_tick(6000))
      .then(env_tick(6000))
      .then(env_tick(2000)) // t=20000: dwell=20000 >= 20000, confirm=20000 >= 6000
      .then(app_begin_adaptive_replace)
      .then(app_request_play)
      .then(env_commit_start) // t=20000: fading until 24000 (2 decks playing)
      .expect(inv_ost_all and s.stage == StageFading and playingDeckCount(s.deckA, s.deckB) == 2)
      .then(env_tick(4000)) // t=24000: fade finished -> 1 deck playing
      .expect(inv_ost_all and wit_ost_full_handoff and s.active == SomeTrack(TRACK_PINES))
      // Now trigger urgent threat at t=24000 -> wait 6 s confirm (t=30000 >= 20000 + 8000 = 28000!)
      .then(env_set_urgent(true))
      .then(env_tick(6000)) // t=30000: dwell since 20000 is 10000 >= 8000, confirm is 6000 >= 6000
      .then(app_begin_adaptive_replace)
      .then(app_request_play)
      .then(env_commit_start)
      .then(env_tick(4000))
      .expect(inv_ost_all and s.active == SomeTrack(TRACK_URGENT))

  // OST-004 witness: rolling 60 s biome cap (=2) and expiry after 60 s.
  run churnRolling60sCapAndExpiryTest =
    init
      .then(app_start_seed)
      .then(app_request_play)
      .then(env_commit_start) // t=0 seed Meadow
      // Biome switch #1: Meadow -> Pines at t=20000
      .then(env_move_cell({ x: 20, y: 24, z: 24, skyLight: SomeInt(15), overhead: OverheadOpen, tempMilli: 260, moistureMilli: 600 }))
      .then(env_tick(6000)).then(env_tick(6000)).then(env_tick(6000)).then(env_tick(2000))
      .then(app_begin_adaptive_replace).then(app_request_play).then(env_commit_start)
      .then(env_tick(4000)) // t=24000
      // Biome switch #2: Pines -> Canyon at t=40000
      .then(env_move_cell({ x: 90, y: 10, z: 88, skyLight: SomeInt(15), overhead: OverheadOpen, tempMilli: 760, moistureMilli: 350 }))
      .then(env_tick(6000)).then(env_tick(6000)).then(env_tick(4000)) // t=40000
      .then(app_begin_adaptive_replace).then(app_request_play).then(env_commit_start)
      .then(env_tick(4000)) // t=44000
      .expect(inv_ost_all and recentBiome(s.switches60s, s.nowMs).length() == 2)
      // Return to Meadow; wait past t=80000 so t=20000 expires from rolling 60 s window!
      .then(env_move_cell({ x: 56, y: 20, z: 56, skyLight: SomeInt(15), overhead: OverheadOpen, tempMilli: 500, moistureMilli: 580 }))
      .then(env_tick(6000)).then(env_tick(6000)).then(env_tick(6000)).then(env_tick(6000)).then(env_tick(6000)).then(env_tick(6000)) // t=80000
      .expect(inv_ost_all and recentBiome(s.switches60s, s.nowMs).length() == 1)
      .then(app_begin_adaptive_replace).then(app_request_play).then(env_commit_start)
      .then(env_tick(4000))
      .expect(inv_ost_all and s.active == SomeTrack(TRACK_MEADOW))

  // OST-005 witness: repeated 100 ms ticks during pending load emit no duplicate start; stale commit rejected.
  run singleFlight100msTicksAndStaleCommitTest =
    init
      .then(app_start_seed)
      .then(app_request_play)
      .then(env_tick(100))
      .then(env_tick(100))
      .then(env_tick(100))
      .expect(inv_ost_all and trk.currentAttemptStarts == 1 and s.stage == StagePlayRequested)
      // Replace while pending via manual select -> attempt 1 becomes stale
      .then(app_manual_select(TRACK_ALBUM_01))
      .then(app_request_play)
      .then(env_commit_start)
      .then(env_stale_commit(1))
      .expect(inv_ost_all and s.lastAction == ActStaleCommit and s.active == SomeTrack(TRACK_ALBUM_01))

  // OST-005 & OST-006 witness: declined standby preserves old deck; subsequent switch succeeds; browser stop divides continuity.
  run continuityDeclinedStandbyThenSwitchTest =
    init
      .then(app_start_seed)
      .then(app_request_play)
      .then(env_commit_start) // deckA playing Meadow
      .then(app_manual_select(TRACK_CANYON))
      .then(app_request_play)
      .then(env_deck_blocked) // standby declined -> deckA still playing, retry visible!
      .expect(inv_ost_all and playingDeckCount(s.deckA, s.deckB) == 1 and s.retryVisible and s.active == SomeTrack(TRACK_MEADOW))
      .then(app_enable_music)
      .then(app_request_play)
      .then(env_commit_start)
      .then(env_tick(4000))
      .expect(inv_ost_all and playingDeckCount(s.deckA, s.deckB) == 1 and s.active == SomeTrack(TRACK_CANYON))
      .then(env_browser_stop)
      .expect(inv_ost_all and playingDeckCount(s.deckA, s.deckB) == 0 and s.desired == TRACK_CANYON and s.retryVisible)

  // OST-006 witness: P1 WorkerWorklet bounded ring backpressure + P0 48 kHz zero routed nodes.
  run transportP1BackpressureTest =
    init
      .then(app_switch_route(RouteWorkerWorklet))
      .then(env_p1_decode_push).then(env_p1_decode_complete)
      .then(env_p1_decode_push).then(env_p1_decode_complete)
      .then(env_p1_decode_push).then(env_p1_decode_complete)
      .then(env_p1_decode_push).then(env_p1_decode_complete)
      .then(env_p1_decode_push).then(env_p1_decode_complete)
      .then(env_p1_decode_push).then(env_p1_decode_complete)
      .then(env_p1_decode_push).then(env_p1_decode_complete)
      .then(env_p1_decode_push).then(env_p1_decode_complete)
      .expect(inv_ost_all and s.ringFrames == P1_RING_CAP and s.rateHz == 48000 and s.routedNodeCount == 0 and s.fullTrackDecodeCalls == 0)
      .then(env_p1_worklet_consume)
      .expect(inv_ost_all and s.ringFrames == P1_RING_CAP - 1)

  // OST-007 witness: repeated Enable Music on a legacy bed preserves ModeAdaptive and desired intent.
  run overrideRepeatEnableOnLegacyBedTest =
    init
      .expect(inv_ost_all and s.mode == ModeAdaptive and trk.legacyBedActive)
      .then(app_enable_music)
      .then(app_enable_music)
      .expect(inv_ost_all and s.mode == ModeAdaptive and s.desired == TRACK_MEADOW and not(trk.hiddenDirectLatch))
      .then(app_request_play)
      .then(env_commit_start)
      .then(app_enable_music)
      .expect(inv_ost_all and s.mode == ModeAdaptive and s.active == SomeTrack(TRACK_MEADOW))
}
