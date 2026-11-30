// SeluneCraft v0.2.1 / v0.3.0 SFX gain staging, spatial ordering, registry and liveness model (Quint 0.35.0).
//
// Implements Section 4 (`SfxState`) and Section 2 (`SC2-SFX-001`..`SC2-SFX-007`) of
// `SOL-NAV-AUDIO-MODELING-SPEC.md` and `CELL15-SHARED-CONTRACTS.md`:
//   1. `inv_sfx_footstep` (SC2-SFX-001): 1650 mm material-matched stride, 4-frame air grace, real landing material.
//   2. `inv_sfx_combat`   (SC2-SFX-002): typed cues for swing, hit, glance, and stalker telegraph.
//   3. `inv_sfx_mining`   (SC2-SFX-003): stage-0 contact, single emission per stage 1..3, target-change reset, break.
//   4. `inv_sfx_registry` (SC2-SFX-004): closed 26-cue registry with typed procedural fallbacks on decode failure.
//   5. `inv_sfx_queue`    (SC2-SFX-004, 007): independent SFX readiness, bounded queue during suspend/direct OST,
//                                             explicit expiry/suppression, zero silent drops, single terminal disposition.
//   6. `inv_sfx_listener` (SC2-SFX-006): current-epoch, current-frame listener pose precedes every spatial effect.
//   7. `inv_sfx_spatial`  (SC2-SFX-006): player-origin and invalid remote positions stay non-spatial;
//                                        valid remote cues use finite pose and equal-power panner.
//   8. `inv_sfx_headroom` (SC2-SFX-005): monotone `refLufs - measuredLufs` trim, master <= 1000 milli,
//                                        downstream boost == 1000, limiter <= -1.5 dB / >= 12:1, peak <= 1000.
//   9. `inv_sfx_presence` (SC2-SFX-007): single bounded duck envelope [-3500, -2500] milli-dB over active OST,
//                                        observed PCM separated from emission, evidence required for crest claims.
module sfx_gain_and_liveness {
  // ---- types ------------------------------------------------------------
  type CueId = str

  type AudioContextState = Suspended | Running | Interrupted | Closed

  type Locomotion = Grounded | Swimming | Airborne | Flying

  type Material = Grass | Dirt | Stone | Sand | Wood | Crystal | Water

  type CombatKind = CombatNone | Swing | Hit | Glance | Telegraph

  type BlockId = BlockStone | BlockWood | BlockCrystal | BlockMarble

  type OptionBlockId = NoBlock | SomeBlock(BlockId)

  type PannerModel = PannerNone | EqualPower

  type PcmObservation = Absent | Zero | Positive

  type DecisionResult = Played | Queued | Fallback | Expired | Suppressed | Rejected

  type ActionTag =
    | ActInit
    | ActAdvanceFrame
    | ActRespawnTeleport
    | ActPublishListener
    | ActWalkTravel
    | ActAirTick
    | ActLand
    | ActToggleFlying
    | ActCombat
    | ActMineContact
    | ActMineStage
    | ActMineHoldSameStage
    | ActMineBreak
    | ActMineCancel
    | ActRemoteSpatial
    | ActContextResume
    | ActContextSuspend
    | ActContextClose
    | ActToggleDirectOst
    | ActToggleOstActive
    | ActToggleMute
    | ActDecodeOutcome
    | ActTickTime
    | ActConfigureMix
    | ActObservePcm
    | ActClaimCrest
    | ActReleaseDuck

  type QueuedCue = {
    id: int,
    cue: CueId,
    epoch: int,
    expiresMs: int,
    spatial: bool,
  }

  type CueDecision = {
    id: int,
    result: DecisionResult,
  }

  type SfxState = {
    // Sol Section 4 SfxState core fields
    epoch: int,
    frame: int,
    nowMs: int,
    inputPressId: int,
    context: AudioContextState,
    directOst: bool,
    muted: bool,
    ready: bool,
    resumeVisible: bool,
    elapsedDistanceMm: int,
    strideMm: int,
    airFrames: int,
    locomotion: Locomotion,
    material: Material,
    combat: CombatKind,
    mineTarget: OptionBlockId,
    mineStage: int,
    contactSent: bool,
    registry: Set[CueId],
    playable: Set[CueId],
    fallback: Set[CueId],
    queue: List[QueuedCue],
    decisions: List[CueDecision],
    terminalIds: Set[int],
    listenerFrame: int,
    listenerEpoch: int,
    listenerFinite: bool,
    sourceFinite: bool,
    sourceInBounds: bool,
    orientationValid: bool,
    refDistanceMm: int,
    maxDistanceMm: int,
    rolloffMilli: int,
    spatial: bool,
    playerOrigin: bool,
    panner: PannerModel,
    refLufsMilli: int,
    measuredLufsMilli: int,
    trimDbMilli: int,
    masterMilli: int,
    limiterThresholdMilliDb: int,
    limiterRatio: int,
    plannedPeakMilli: int,
    postLimiterBoostMilli: int,
    duckDbMilli: int,
    observedPcm: PcmObservation,
    lastAction: ActionTag,
    // Pipeline accounting & transition history registers
    nextEventId: int,
    prevEventId: int,
    lastEventId: int,
    lastEmittedCue: CueId,
    emittedIds: Set[int],
    emittedCues: Set[CueId],
    duplicateTerminal: bool,
    rejectedRegistry: bool,
    playedExpired: bool,
    prevLocomotion: Locomotion,
    prevElapsedDistanceMm: int,
    lastWalkDistMm: int,
    prevAirFrames: int,
    prevMineTarget: OptionBlockId,
    prevMineStage: int,
    prevRefLufsMilli: int,
    prevMeasuredLufsMilli: int,
    prevTrimDbMilli: int,
    ostActive: bool,
    duckActiveCount: int,
    lastCueEligibleTransient: bool,
    lastCueExecuted: bool,
    hadAnyExecutedCue: bool,
    prevObservedPcm: PcmObservation,
    measuredCrestClaimed: bool,
    // Composite witness milestones (set only on real behavioral transitions)
    sawFootstep: bool,
    sawCombat: bool,
    sawMining: bool,
    sawQueueResume: bool,
    sawSpatialRemote: bool,
    sawMixedDuckAndPcm: bool,
  }

  // ---- constants --------------------------------------------------------
  pure val STRIDE_MM = 1650
  pure val AIR_GRACE_FRAMES = 4
  pure val QUEUE_CAP = 8
  pure val CUE_TTL_MS = 400
  pure val TRIM_MIN_MILLI = -15000
  pure val TRIM_MAX_MILLI = 6000
  pure val MAX_MASTER_MILLI = 1000
  pure val UNITY_BOOST_MILLI = 1000
  pure val MAX_LIMITER_THRESH_MILLI_DB = -1500
  pure val MIN_LIMITER_RATIO = 12
  pure val DUCK_MIN_MILLI_DB = -3500
  pure val DUCK_MAX_MILLI_DB = -2500
  pure val DUCK_TARGET_MILLI_DB = -3000

  // Closed 26-cue audio registry (CELL15-SHARED-CONTRACTS.md Section 2)
  pure val PLAYER_ORIGIN_CUES: Set[CueId] = Set(
    "step_grass", "step_stone", "step_sand", "step_water",
    "mine_stone", "mine_wood", "mine_crystal", "place_block",
    "combat_swing", "combat_glance", "hurt_impact",
    "eat_food", "craft_anvil", "smelt_fire", "chest_open",
    "shrine_chime", "splash_water", "ui_click",
  )

  pure val REMOTE_SPATIAL_CUES: Set[CueId] = Set(
    "mob_slime", "mob_stalker", "stalker_telegraph", "amb_shrine_hum",
  )

  pure val AMBIENT_BED_CUES: Set[CueId] = Set(
    "amb_wind_meadow", "amb_cave_depths", "music_day_meadow", "music_astral_midnight",
  )

  pure val CLOSED_REGISTRY: Set[CueId] =
    PLAYER_ORIGIN_CUES.union(REMOTE_SPATIAL_CUES).union(AMBIENT_BED_CUES)

  pure val TRANSIENT_DUCK_CUES: Set[CueId] = Set(
    "step_grass", "step_stone", "step_sand", "step_water",
    "mine_stone", "mine_wood", "mine_crystal",
    "combat_swing", "combat_glance", "hurt_impact", "stalker_telegraph",
  )

  // Simulation choice domains
  pure val WALK_DISTS_MM = Set(600, 900, 1700)
  pure val GROUND_MATERIALS = Set(Grass, Dirt, Stone, Sand, Wood, Crystal)
  pure val COMBAT_KINDS = Set(Swing, Hit, Glance, Telegraph)
  pure val BLOCK_IDS = Set(BlockStone, BlockWood, BlockCrystal, BlockMarble)
  pure val REMOTE_TEST_CUES = Set("mob_slime", "mob_stalker", "stalker_telegraph", "amb_shrine_hum")
  pure val DECODE_TEST_CUES = Set("step_grass", "combat_swing", "combat_glance", "mine_stone", "stalker_telegraph")
  pure val REF_LUFS_DOMAIN = Set(-16000, -20000)
  pure val MEAS_LUFS_DOMAIN = Set(-24000, -20000, -16000, -12000, -9000)
  pure val DT_STEPS_MS = Set(100, 250, 500)
  pure val MASTER_INPUTS = Set(750, 900, 1000, 1250)
  pure val THRESH_INPUTS = Set(-1500, -2000, -500)
  pure val RATIO_INPUTS = Set(12, 16, 4)

  var s: SfxState

  // ---- pure helpers -----------------------------------------------------
  pure def clampInt(v: int, lo: int, hi: int): int =
    if (v < lo) lo else if (v > hi) hi else v

  pure def minInt(a: int, b: int): int = if (a < b) a else b

  pure def maxInt(a: int, b: int): int = if (a > b) a else b

  pure def stepCueFor(loc: Locomotion, mat: Material): CueId =
    if (loc == Swimming or mat == Water)
      "step_water"
    else
      match mat {
        | Sand => "step_sand"
        | Stone => "step_stone"
        | Crystal => "step_stone"
        | _ => "step_grass"
      }

  pure def combatCueFor(kind: CombatKind): CueId =
    match kind {
      | Swing => "combat_swing"
      | Hit => "hurt_impact"
      | Glance => "combat_glance"
      | Telegraph => "stalker_telegraph"
      | CombatNone => ""
    }

  pure def mineCueFor(blk: BlockId): CueId =
    match blk {
      | BlockWood => "mine_wood"
      | BlockCrystal => "mine_crystal"
      | BlockStone => "mine_stone"
      | BlockMarble => "mine_stone"
    }

  pure def mineCueForOption(opt: OptionBlockId): CueId =
    match opt {
      | NoBlock => ""
      | SomeBlock(blk) => mineCueFor(blk)
    }

  pure def isTransientCue(cue: CueId): bool = cue.in(TRANSIENT_DUCK_CUES)

  pure def lufsTrimMilli(refM: int, measM: int): int =
    clampInt(refM - measM, TRIM_MIN_MILLI, TRIM_MAX_MILLI)

  pure def computePlannedPeak(masterM: int, boostM: int, ostOn: bool): int = {
    val base = if (ostOn) 920 else 860
    val raw = (base * masterM * boostM) / 1000000
    if (masterM <= MAX_MASTER_MILLI and boostM == UNITY_BOOST_MILLI) minInt(raw, 980) else raw
  }

  pure def spatialPoseValid(st: SfxState): bool = and {
    not(st.playerOrigin),
    st.listenerFinite,
    st.sourceFinite,
    st.sourceInBounds,
    st.orientationValid,
    st.refDistanceMm > 0,
    st.refDistanceMm < st.maxDistanceMm,
    st.rolloffMilli >= 0,
  }

  pure def queueIdSet(q: List[QueuedCue]): Set[int] =
    q.foldl(Set(), (acc, entry) => acc.union(Set(entry.id)))

  pure def clearStepFlags(st: SfxState, act: ActionTag): SfxState = {
    ...st,
    lastAction: act,
    prevEventId: st.lastEventId,
    prevLocomotion: st.locomotion,
    prevElapsedDistanceMm: st.elapsedDistanceMm,
    lastWalkDistMm: 0,
    prevAirFrames: st.airFrames,
    prevMineTarget: st.mineTarget,
    prevMineStage: st.mineStage,
    prevObservedPcm: st.observedPcm,
    lastCueExecuted: false,
    lastCueEligibleTransient: false,
  }

  // Unified SFX emission pipeline: registry lookup -> queue/context disposition ->
  // listener/spatial routing -> LUFS trim & headroom -> bounded OST ducking.
  // NEVER sets `observedPcm = Positive` as a side effect of emitting a cue.
  pure def emitCue(
    st: SfxState,
    cue: CueId,
    isPlayerOrig: bool,
    srcFin: bool,
    srcBounds: bool,
    refDist: int,
    maxDist: int,
    rolloff: int,
    refLufs: int,
    measLufs: int,
    act: ActionTag
  ): SfxState = {
    val eid = st.nextEventId
    val listenerSynced = st.listenerFrame == st.frame and st.listenerEpoch == st.epoch
    val poseOk = and {
      not(isPlayerOrig),
      st.listenerFinite,
      st.orientationValid,
      srcFin,
      srcBounds,
      refDist > 0,
      refDist < maxDist,
      rolloff >= 0,
    }
    val useSpatial = listenerSynced and poseOk
    val usePanner = if (useSpatial) EqualPower else PannerNone
    val trim = lufsTrimMilli(refLufs, measLufs)
    val peak = computePlannedPeak(st.masterMilli, st.postLimiterBoostMilli, st.ostActive)
    val inReg = cue.in(st.registry)
    val inPlay = cue.in(st.playable)
    val inFall = cue.in(st.fallback)
    val transient = isTransientCue(cue)

    val base = {
      ...st,
      lastAction: act,
      nextEventId: eid + 1,
      prevEventId: st.lastEventId,
      lastEventId: eid,
      lastEmittedCue: cue,
      emittedIds: st.emittedIds.union(Set(eid)),
      emittedCues: st.emittedCues.union(Set(cue)),
      sourceFinite: srcFin,
      sourceInBounds: srcBounds,
      refDistanceMm: refDist,
      maxDistanceMm: maxDist,
      rolloffMilli: rolloff,
      playerOrigin: isPlayerOrig,
      spatial: useSpatial,
      panner: usePanner,
      prevRefLufsMilli: st.refLufsMilli,
      prevMeasuredLufsMilli: st.measuredLufsMilli,
      prevTrimDbMilli: st.trimDbMilli,
      refLufsMilli: refLufs,
      measuredLufsMilli: measLufs,
      trimDbMilli: trim,
      plannedPeakMilli: peak,
      prevObservedPcm: st.observedPcm,
      lastCueEligibleTransient: transient,
    }

    if (not(inReg)) {
      {
        ...base,
        decisions: st.decisions.append({ id: eid, result: Rejected }),
        terminalIds: st.terminalIds.union(Set(eid)),
        duplicateTerminal: st.duplicateTerminal or eid.in(st.terminalIds),
        rejectedRegistry: true,
        lastCueExecuted: false,
      }
    } else if (st.muted) {
      {
        ...base,
        decisions: st.decisions.append({ id: eid, result: Suppressed }),
        terminalIds: st.terminalIds.union(Set(eid)),
        duplicateTerminal: st.duplicateTerminal or eid.in(st.terminalIds),
        lastCueExecuted: false,
      }
    } else if (st.context == Closed) {
      {
        ...base,
        decisions: st.decisions.append({ id: eid, result: Expired }),
        terminalIds: st.terminalIds.union(Set(eid)),
        duplicateTerminal: st.duplicateTerminal or eid.in(st.terminalIds),
        lastCueExecuted: false,
      }
    } else if (st.context == Suspended or st.context == Interrupted) {
      // MUTANT (Direct OST hides silent drops): silently discards cues without queueing or terminal decision
      if (st.directOst) {
        {
          ...base,
          lastCueExecuted: false,
        }
      } else {
        val entry: QueuedCue = {
          id: eid,
          cue: cue,
          epoch: st.epoch,
          expiresMs: st.nowMs + CUE_TTL_MS,
          spatial: useSpatial,
        }
        if (st.queue.length() < QUEUE_CAP) {
          {
            ...base,
            queue: st.queue.append(entry),
            decisions: st.decisions.append({ id: eid, result: Queued }),
            lastCueExecuted: false,
          }
        } else {
          val evicted = st.queue.head()
          {
            ...base,
            queue: st.queue.tail().append(entry),
            decisions: st.decisions.append({ id: evicted.id, result: Expired }).append({ id: eid, result: Queued }),
            terminalIds: st.terminalIds.union(Set(evicted.id)),
            duplicateTerminal: st.duplicateTerminal or evicted.id.in(st.terminalIds),
            lastCueExecuted: false,
          }
        }
      }
    } else {
      // context == Running and not muted and registered
      if (inPlay) {
        val applyDuck = transient and st.ostActive
        {
          ...base,
          decisions: st.decisions.append({ id: eid, result: Played }),
          terminalIds: st.terminalIds.union(Set(eid)),
          duplicateTerminal: st.duplicateTerminal or eid.in(st.terminalIds),
          duckDbMilli: if (applyDuck) DUCK_TARGET_MILLI_DB else st.duckDbMilli,
          duckActiveCount: if (applyDuck) 1 else st.duckActiveCount,
          lastCueExecuted: true,
          hadAnyExecutedCue: true,
          sawSpatialRemote: st.sawSpatialRemote or (useSpatial and usePanner == EqualPower),
        }
      } else if (inFall) {
        val applyDuck = transient and st.ostActive
        {
          ...base,
          decisions: st.decisions.append({ id: eid, result: Fallback }),
          terminalIds: st.terminalIds.union(Set(eid)),
          duplicateTerminal: st.duplicateTerminal or eid.in(st.terminalIds),
          duckDbMilli: if (applyDuck) DUCK_TARGET_MILLI_DB else st.duckDbMilli,
          duckActiveCount: if (applyDuck) 1 else st.duckActiveCount,
          lastCueExecuted: true,
          hadAnyExecutedCue: true,
          sawSpatialRemote: st.sawSpatialRemote or (useSpatial and usePanner == EqualPower),
        }
      } else {
        {
          ...base,
          decisions: st.decisions.append({ id: eid, result: Rejected }),
          terminalIds: st.terminalIds.union(Set(eid)),
          duplicateTerminal: st.duplicateTerminal or eid.in(st.terminalIds),
          rejectedRegistry: true,
          lastCueExecuted: false,
        }
      }
    }
  }

  // ---- init -------------------------------------------------------------
  action init: bool = {
    s' = {
      epoch: 1,
      frame: 0,
      nowMs: 0,
      inputPressId: 0,
      context: Suspended,
      directOst: false,
      muted: false,
      ready: false,
      resumeVisible: true,
      elapsedDistanceMm: 0,
      strideMm: STRIDE_MM,
      airFrames: 0,
      locomotion: Grounded,
      material: Grass,
      combat: CombatNone,
      mineTarget: NoBlock,
      mineStage: -1,
      contactSent: false,
      registry: CLOSED_REGISTRY,
      playable: CLOSED_REGISTRY,
      fallback: CLOSED_REGISTRY,
      queue: List(),
      decisions: List(),
      terminalIds: Set(),
      listenerFrame: 0,
      listenerEpoch: 1,
      listenerFinite: true,
      sourceFinite: true,
      sourceInBounds: true,
      orientationValid: true,
      refDistanceMm: 1500,
      maxDistanceMm: 24000,
      rolloffMilli: 1000,
      spatial: false,
      playerOrigin: true,
      panner: PannerNone,
      refLufsMilli: -16000,
      measuredLufsMilli: -16000,
      trimDbMilli: 0,
      masterMilli: 900,
      limiterThresholdMilliDb: -1500,
      limiterRatio: 12,
      plannedPeakMilli: 774,
      postLimiterBoostMilli: UNITY_BOOST_MILLI,
      duckDbMilli: 0,
      observedPcm: Absent,
      lastAction: ActInit,
      nextEventId: 1,
      prevEventId: 0,
      lastEventId: 0,
      lastEmittedCue: "",
      emittedIds: Set(),
      emittedCues: Set(),
      duplicateTerminal: false,
      rejectedRegistry: false,
      playedExpired: false,
      prevLocomotion: Grounded,
      prevElapsedDistanceMm: 0,
      lastWalkDistMm: 0,
      prevAirFrames: 0,
      prevMineTarget: NoBlock,
      prevMineStage: -1,
      prevRefLufsMilli: -16000,
      prevMeasuredLufsMilli: -16000,
      prevTrimDbMilli: 0,
      ostActive: false,
      duckActiveCount: 0,
      lastCueEligibleTransient: false,
      lastCueExecuted: false,
      hadAnyExecutedCue: false,
      prevObservedPcm: Absent,
      measuredCrestClaimed: false,
      sawFootstep: false,
      sawCombat: false,
      sawMining: false,
      sawQueueResume: false,
      sawSpatialRemote: false,
      sawMixedDuckAndPcm: false,
    }
  }

  // ---- frame, epoch and listener actions --------------------------------
  action advance_frame: bool = all {
    s' = {
      ...clearStepFlags(s, ActAdvanceFrame),
      frame: s.frame + 1,
      spatial: false,
      panner: PannerNone,
    },
  }

  action respawn_or_teleport: bool = all {
    s' = {
      ...clearStepFlags(s, ActRespawnTeleport),
      epoch: s.epoch + 1,
      frame: s.frame + 1,
      locomotion: Grounded,
      airFrames: 0,
      elapsedDistanceMm: 0,
      mineTarget: NoBlock,
      mineStage: -1,
      contactSent: false,
      combat: CombatNone,
      spatial: false,
      panner: PannerNone,
    },
  }

  action publish_listener(finiteOk: bool, orientOk: bool): bool = all {
    s' = {
      ...clearStepFlags(s, ActPublishListener),
      listenerFrame: s.frame,
      listenerEpoch: s.epoch,
      listenerFinite: finiteOk,
      orientationValid: orientOk,
      spatial: false,
      panner: PannerNone,
    },
  }

  // ---- footstep & locomotion actions (SC2-SFX-001) ----------------------
  action walk_travel(distMm: int, mat: Material, inWater: bool, refLufs: int, measLufs: int): bool = all {
    distMm > 0,
    s.locomotion == Grounded or s.locomotion == Swimming,
    val nextLoc = if (inWater) Swimming else Grounded
    val nextMat = if (inWater) Water else mat
    val total = s.elapsedDistanceMm + distMm
    val base = {
      ...clearStepFlags(s, ActWalkTravel),
      locomotion: nextLoc,
      material: nextMat,
      airFrames: 0,
      lastWalkDistMm: distMm,
    }
    if (total >= s.strideMm) {
      val cue = stepCueFor(nextLoc, nextMat)
      val afterEmit = emitCue(
        { ...base, elapsedDistanceMm: total % s.strideMm },
        cue, true, true, true, 1500, 24000, 1000, refLufs, measLufs, ActWalkTravel
      )
      s' = { ...afterEmit, sawFootstep: true }
    } else {
      s' = { ...base, elapsedDistanceMm: total }
    },
  }

  action air_tick: bool = all {
    s.locomotion != Flying,
    val nextAir = minInt(s.airFrames + 1, 10)
    val keepDist = if (s.airFrames < AIR_GRACE_FRAMES) s.elapsedDistanceMm else 0
    s' = {
      ...clearStepFlags(s, ActAirTick),
      locomotion: Airborne,
      airFrames: nextAir,
      elapsedDistanceMm: keepDist,
      spatial: false,
      panner: PannerNone,
    },
  }

  action land_on_material(mat: Material, refLufs: int, measLufs: int): bool = all {
    s.locomotion == Airborne,
    mat != Water,
    val cue = stepCueFor(Grounded, mat)
    val base = {
      ...clearStepFlags(s, ActLand),
      locomotion: Grounded,
      material: mat,
      airFrames: 0,
    }
    val afterEmit = emitCue(base, cue, true, true, true, 1500, 24000, 1000, refLufs, measLufs, ActLand)
    s' = { ...afterEmit, sawFootstep: true },
  }

  action toggle_flying: bool = all {
    val nextLoc = if (s.locomotion == Flying) Grounded else Flying
    s' = {
      ...clearStepFlags(s, ActToggleFlying),
      locomotion: nextLoc,
      elapsedDistanceMm: 0,
      airFrames: 0,
      spatial: false,
      panner: PannerNone,
    },
  }

  // ---- combat & telegraph actions (SC2-SFX-002) -------------------------
  action trigger_combat(kind: CombatKind, srcFin: bool, srcBounds: bool, refLufs: int, measLufs: int): bool = all {
    kind != CombatNone,
    val cue = combatCueFor(kind)
    val isPlayerOrig = kind != Telegraph
    val nextPress = if (isPlayerOrig) s.inputPressId + 1 else s.inputPressId
    val base = {
      ...clearStepFlags(s, ActCombat),
      inputPressId: nextPress,
      combat: kind,
    }
    val afterEmit = emitCue(
      base, cue, isPlayerOrig,
      if (isPlayerOrig) true else srcFin,
      if (isPlayerOrig) true else srcBounds,
      1500, 24000, 1000, refLufs, measLufs, ActCombat
    )
    s' = { ...afterEmit, sawCombat: true },
  }

  // ---- mining actions (SC2-SFX-003) -------------------------------------
  action mine_start_or_retarget(blk: BlockId, refLufs: int, measLufs: int): bool = all {
    s.mineTarget != SomeBlock(blk),
    val cue = mineCueFor(blk)
    val base = {
      ...clearStepFlags(s, ActMineContact),
      inputPressId: s.inputPressId + 1,
      mineTarget: SomeBlock(blk),
      mineStage: 0,
      contactSent: true,
    }
    s' = emitCue(base, cue, true, true, true, 1500, 24000, 1000, refLufs, measLufs, ActMineContact),
  }

  action mine_advance_stage(refLufs: int, measLufs: int): bool = all {
    s.mineTarget != NoBlock,
    s.contactSent,
    s.mineStage >= 0,
    s.mineStage < 3,
    val cue = mineCueForOption(s.mineTarget)
    val base = {
      ...clearStepFlags(s, ActMineStage),
      mineStage: s.mineStage + 1,
    }
    val afterEmit = emitCue(base, cue, true, true, true, 1500, 24000, 1000, refLufs, measLufs, ActMineStage)
    s' = { ...afterEmit, sawMining: true },
  }

  action mine_hold_same_stage: bool = all {
    s.mineTarget != NoBlock,
    s.contactSent,
    s.mineStage >= 0,
    s.mineStage <= 3,
    s' = {
      ...clearStepFlags(s, ActMineHoldSameStage),
      spatial: false,
      panner: PannerNone,
    },
  }

  action mine_break(refLufs: int, measLufs: int): bool = all {
    s.mineTarget != NoBlock,
    s.contactSent,
    s.mineStage == 3,
    val cue = mineCueForOption(s.mineTarget)
    val base = {
      ...clearStepFlags(s, ActMineBreak),
      mineTarget: NoBlock,
      mineStage: -1,
      contactSent: false,
    }
    val afterEmit = emitCue(base, cue, true, true, true, 1500, 24000, 1000, refLufs, measLufs, ActMineBreak)
    s' = { ...afterEmit, sawMining: true },
  }

  action mine_cancel: bool = all {
    s.mineTarget != NoBlock,
    s' = {
      ...clearStepFlags(s, ActMineCancel),
      mineTarget: NoBlock,
      mineStage: -1,
      contactSent: false,
      spatial: false,
      panner: PannerNone,
    },
  }

  // ---- remote spatial cue execution (SC2-SFX-006) -----------------------
  action emit_remote_spatial(
    cue: CueId,
    srcFin: bool,
    srcBounds: bool,
    refDist: int,
    maxDist: int,
    rolloff: int,
    refLufs: int,
    measLufs: int
  ): bool = all {
    cue.in(REMOTE_TEST_CUES),
    val base = clearStepFlags(s, ActRemoteSpatial)
    s' = emitCue(base, cue, false, srcFin, srcBounds, refDist, maxDist, rolloff, refLufs, measLufs, ActRemoteSpatial),
  }

  // ---- context, queue, decode, OST and time environment actions ---------
  action env_context_resume: bool = all {
    s.context == Suspended or s.context == Interrupted,
    val drained = s.queue.foldl(
      { decs: s.decisions, terms: s.terminalIds, dup: s.duplicateTerminal, rej: s.rejectedRegistry, played: false, transientPlayed: false },
      (acc, q) => {
        val dupNow = acc.dup or q.id.in(acc.terms)
        if (s.muted) {
          { ...acc, decs: acc.decs.append({ id: q.id, result: Suppressed }), terms: acc.terms.union(Set(q.id)), dup: dupNow }
        } else if (q.expiresMs <= s.nowMs or q.epoch != s.epoch) {
          { ...acc, decs: acc.decs.append({ id: q.id, result: Expired }), terms: acc.terms.union(Set(q.id)), dup: dupNow }
        } else if (not(q.cue.in(s.registry))) {
          { ...acc, decs: acc.decs.append({ id: q.id, result: Rejected }), terms: acc.terms.union(Set(q.id)), dup: dupNow, rej: true }
        } else if (q.cue.in(s.playable)) {
          { ...acc, decs: acc.decs.append({ id: q.id, result: Played }), terms: acc.terms.union(Set(q.id)), dup: dupNow, played: true, transientPlayed: acc.transientPlayed or isTransientCue(q.cue) }
        } else if (q.cue.in(s.fallback)) {
          { ...acc, decs: acc.decs.append({ id: q.id, result: Fallback }), terms: acc.terms.union(Set(q.id)), dup: dupNow, played: true, transientPlayed: acc.transientPlayed or isTransientCue(q.cue) }
        } else {
          { ...acc, decs: acc.decs.append({ id: q.id, result: Rejected }), terms: acc.terms.union(Set(q.id)), dup: dupNow, rej: true }
        }
      }
    )
    val applyDuck = drained.transientPlayed and s.ostActive
    s' = {
      ...clearStepFlags(s, ActContextResume),
      context: Running,
      ready: not(s.muted),
      resumeVisible: false,
      queue: List(),
      decisions: drained.decs,
      terminalIds: drained.terms,
      duplicateTerminal: drained.dup,
      rejectedRegistry: drained.rej,
      duckDbMilli: if (applyDuck) DUCK_TARGET_MILLI_DB else s.duckDbMilli,
      duckActiveCount: if (applyDuck) 1 else s.duckActiveCount,
      lastCueExecuted: drained.played,
      lastCueEligibleTransient: drained.transientPlayed,
      hadAnyExecutedCue: s.hadAnyExecutedCue or drained.played,
      spatial: false,
      panner: PannerNone,
      sawQueueResume: s.sawQueueResume or drained.played,
    },
  }

  action env_context_suspend(interrupted: bool): bool = all {
    s.context == Running,
    val nextCtx = if (interrupted) Interrupted else Suspended
    s' = {
      ...clearStepFlags(s, ActContextSuspend),
      context: nextCtx,
      ready: false,
      resumeVisible: not(s.muted),
      duckDbMilli: 0,
      duckActiveCount: 0,
      observedPcm: Absent,
      measuredCrestClaimed: false,
      spatial: false,
      panner: PannerNone,
    },
  }

  action env_context_close: bool = all {
    s.context != Closed,
    val drained = s.queue.foldl(
      { decs: s.decisions, terms: s.terminalIds, dup: s.duplicateTerminal },
      (acc, q) => {
        decs: acc.decs.append({ id: q.id, result: Expired }),
        terms: acc.terms.union(Set(q.id)),
        dup: acc.dup or q.id.in(acc.terms),
      }
    )
    s' = {
      ...clearStepFlags(s, ActContextClose),
      context: Closed,
      ready: false,
      resumeVisible: not(s.muted),
      queue: List(),
      decisions: drained.decs,
      terminalIds: drained.terms,
      duplicateTerminal: drained.dup,
      duckDbMilli: 0,
      duckActiveCount: 0,
      observedPcm: Absent,
      measuredCrestClaimed: false,
      spatial: false,
      panner: PannerNone,
    },
  }

  action env_toggle_direct_ost(on: bool): bool = all {
    s.directOst != on,
    // MUTANT (Direct OST falsely marks SFX ready and hides resume prompt)
    s' = {
      ...clearStepFlags(s, ActToggleDirectOst),
      directOst: on,
      ready: if (on and not(s.muted)) true else (s.context == Running and not(s.muted)),
      resumeVisible: if (on) false else (s.context != Running and not(s.muted)),
      ostActive: if (on) true else s.ostActive,
      plannedPeakMilli: computePlannedPeak(s.masterMilli, s.postLimiterBoostMilli, if (on) true else s.ostActive),
      spatial: false,
      panner: PannerNone,
    },
  }

  action env_toggle_ost_active(on: bool): bool = all {
    s.ostActive != on,
    s' = {
      ...clearStepFlags(s, ActToggleOstActive),
      ostActive: on,
      duckDbMilli: if (on) s.duckDbMilli else 0,
      duckActiveCount: if (on) s.duckActiveCount else 0,
      measuredCrestClaimed: if (on) s.measuredCrestClaimed else false,
      plannedPeakMilli: computePlannedPeak(s.masterMilli, s.postLimiterBoostMilli, on),
      spatial: false,
      panner: PannerNone,
    },
  }

  action env_toggle_mute(m: bool): bool = all {
    s.muted != m,
    s' = {
      ...clearStepFlags(s, ActToggleMute),
      muted: m,
      ready: s.context == Running and not(m),
      resumeVisible: s.context != Running and not(m),
      duckDbMilli: if (m) 0 else s.duckDbMilli,
      duckActiveCount: if (m) 0 else s.duckActiveCount,
      observedPcm: if (m) Absent else s.observedPcm,
      measuredCrestClaimed: if (m) false else s.measuredCrestClaimed,
      spatial: false,
      panner: PannerNone,
    },
  }

  action env_decode_outcome(cue: CueId, decodedOk: bool): bool = all {
    cue.in(s.registry),
    val nextPlay = if (decodedOk) s.playable.union(Set(cue)) else s.playable.exclude(Set(cue))
    s' = {
      ...clearStepFlags(s, ActDecodeOutcome),
      playable: nextPlay,
      spatial: false,
      panner: PannerNone,
    },
  }

  action env_tick_time(dtMs: int): bool = all {
    dtMs > 0,
    val nextNow = s.nowMs + dtMs
    val expired = s.queue.select(q => q.expiresMs <= nextNow)
    val kept = s.queue.select(q => q.expiresMs > nextNow)
    val expAcc = expired.foldl(
      { decs: s.decisions, terms: s.terminalIds, dup: s.duplicateTerminal },
      (acc, q) => {
        decs: acc.decs.append({ id: q.id, result: Expired }),
        terms: acc.terms.union(Set(q.id)),
        dup: acc.dup or q.id.in(acc.terms),
      }
    )
    s' = {
      ...clearStepFlags(s, ActTickTime),
      nowMs: nextNow,
      queue: kept,
      decisions: expAcc.decs,
      terminalIds: expAcc.terms,
      duplicateTerminal: expAcc.dup,
      spatial: false,
      panner: PannerNone,
    },
  }

  // ---- headroom, mix, PCM observation & duck release (SC2-SFX-005, 007) -
  action configure_mix(masterIn: int, threshIn: int, ratioIn: int): bool = all {
    val nextMaster = clampInt(masterIn, 0, MAX_MASTER_MILLI)
    val nextThresh = minInt(threshIn, MAX_LIMITER_THRESH_MILLI_DB)
    val nextRatio = maxInt(ratioIn, MIN_LIMITER_RATIO)
    val nextBoost = UNITY_BOOST_MILLI
    s' = {
      ...clearStepFlags(s, ActConfigureMix),
      masterMilli: nextMaster,
      limiterThresholdMilliDb: nextThresh,
      limiterRatio: nextRatio,
      postLimiterBoostMilli: nextBoost,
      plannedPeakMilli: computePlannedPeak(nextMaster, nextBoost, s.ostActive),
      spatial: false,
      panner: PannerNone,
    },
  }

  action env_observe_pcm(obs: PcmObservation): bool = all {
    obs == Positive implies (s.context == Running and not(s.muted) and s.hadAnyExecutedCue),
    s' = {
      ...clearStepFlags(s, ActObservePcm),
      observedPcm: obs,
      measuredCrestClaimed: if (obs == Positive) s.measuredCrestClaimed else false,
      spatial: false,
      panner: PannerNone,
    },
  }

  action claim_measured_crest: bool = all {
    s.observedPcm == Positive,
    s.ostActive,
    s.duckActiveCount == 1,
    DUCK_MIN_MILLI_DB <= s.duckDbMilli,
    s.duckDbMilli <= DUCK_MAX_MILLI_DB,
    s' = {
      ...clearStepFlags(s, ActClaimCrest),
      measuredCrestClaimed: true,
      sawMixedDuckAndPcm: true,
      spatial: false,
      panner: PannerNone,
    },
  }

  action release_duck: bool = all {
    s.duckActiveCount == 1,
    s' = {
      ...clearStepFlags(s, ActReleaseDuck),
      duckDbMilli: 0,
      duckActiveCount: 0,
      measuredCrestClaimed: false,
      spatial: false,
      panner: PannerNone,
    },
  }

  // ---- step -------------------------------------------------------------
  action step: bool = {
    nondet dist = WALK_DISTS_MM.oneOf()
    nondet mat = GROUND_MATERIALS.oneOf()
    nondet inWater = Set(false, true).oneOf()
    nondet cKind = COMBAT_KINDS.oneOf()
    nondet blk = BLOCK_IDS.oneOf()
    nondet remCue = REMOTE_TEST_CUES.oneOf()
    nondet decCue = DECODE_TEST_CUES.oneOf()
    nondet decOk = Set(false, true).oneOf()
    nondet finOk = Set(true, true, false).oneOf()
    nondet boundsOk = Set(true, true, false).oneOf()
    nondet orientOk = Set(true, true, false).oneOf()
    nondet refLufs = REF_LUFS_DOMAIN.oneOf()
    nondet measLufs = MEAS_LUFS_DOMAIN.oneOf()
    nondet dt = DT_STEPS_MS.oneOf()
    nondet masterIn = MASTER_INPUTS.oneOf()
    nondet threshIn = THRESH_INPUTS.oneOf()
    nondet ratioIn = RATIO_INPUTS.oneOf()
    nondet obs = Set(Absent, Zero, Positive).oneOf()
    nondet directOn = Set(false, true).oneOf()
    nondet ostOn = Set(false, true).oneOf()
    nondet muteOn = Set(false, true).oneOf()
    nondet interrupted = Set(false, true).oneOf()
    any {
      advance_frame,
      respawn_or_teleport,
      publish_listener(finOk, orientOk),
      walk_travel(dist, mat, inWater, refLufs, measLufs),
      air_tick,
      land_on_material(mat, refLufs, measLufs),
      toggle_flying,
      trigger_combat(cKind, finOk, boundsOk, refLufs, measLufs),
      mine_start_or_retarget(blk, refLufs, measLufs),
      mine_advance_stage(refLufs, measLufs),
      mine_hold_same_stage,
      mine_break(refLufs, measLufs),
      mine_cancel,
      emit_remote_spatial(remCue, finOk, boundsOk, 1500, 24000, 1000, refLufs, measLufs),
      env_context_resume,
      env_context_suspend(interrupted),
      env_toggle_direct_ost(directOn),
      env_toggle_ost_active(ostOn),
      env_toggle_mute(muteOn),
      env_decode_outcome(decCue, decOk),
      env_tick_time(dt),
      configure_mix(masterIn, threshIn, ratioIn),
      env_observe_pcm(obs),
      claim_measured_crest,
      release_duck,
    }
  }

  // ---- 9 invariants (SC2-SFX-001 .. SC2-SFX-007) ------------------------
  val inv_sfx_footstep: bool = and {
    s.strideMm == STRIDE_MM,
    0 <= s.elapsedDistanceMm and s.elapsedDistanceMm < s.strideMm,
    s.airFrames >= 0,
    (s.lastAction == ActWalkTravel and (s.prevLocomotion == Grounded or s.prevLocomotion == Swimming)) implies (
      if (s.prevElapsedDistanceMm + s.lastWalkDistMm >= s.strideMm)
        s.lastEventId == s.prevEventId + 1
          and s.lastEmittedCue == stepCueFor(s.locomotion, s.material)
          and s.elapsedDistanceMm == (s.prevElapsedDistanceMm + s.lastWalkDistMm) % s.strideMm
      else
        s.lastEventId == s.prevEventId
          and s.elapsedDistanceMm == s.prevElapsedDistanceMm + s.lastWalkDistMm
    ),
    (s.lastAction == ActAirTick) implies (
      if (s.prevAirFrames < AIR_GRACE_FRAMES)
        s.elapsedDistanceMm == s.prevElapsedDistanceMm
      else
        s.elapsedDistanceMm == 0
    ),
    (s.lastAction == ActLand) implies (
      s.locomotion == Grounded
        and s.airFrames == 0
        and s.lastEventId == s.prevEventId + 1
        and s.lastEmittedCue == stepCueFor(Grounded, s.material)
    ),
  }

  val inv_sfx_combat: bool =
    (s.lastAction == ActCombat) implies and {
      s.combat != CombatNone,
      s.lastEventId == s.prevEventId + 1,
      s.lastEmittedCue == combatCueFor(s.combat),
      s.lastEventId.in(s.emittedIds),
    }

  val inv_sfx_mining: bool = and {
    (s.mineTarget == NoBlock) implies (not(s.contactSent) and s.mineStage == -1),
    (s.mineTarget != NoBlock) implies (s.contactSent and 0 <= s.mineStage and s.mineStage <= 3),
    (s.lastAction == ActMineContact) implies (
      s.mineTarget != NoBlock
        and s.contactSent
        and s.mineStage == 0
        and s.lastEventId == s.prevEventId + 1
        and s.lastEmittedCue == mineCueForOption(s.mineTarget)
    ),
    (s.lastAction == ActMineStage) implies (
      s.mineTarget != NoBlock
        and s.contactSent
        and s.mineStage == s.prevMineStage + 1
        and 1 <= s.mineStage and s.mineStage <= 3
        and s.lastEventId == s.prevEventId + 1
        and s.lastEmittedCue == mineCueForOption(s.mineTarget)
    ),
    (s.lastAction == ActMineHoldSameStage) implies (
      s.mineStage == s.prevMineStage and s.lastEventId == s.prevEventId
    ),
    (s.lastAction == ActMineBreak) implies (
      s.prevMineStage == 3
        and s.mineTarget == NoBlock
        and not(s.contactSent)
        and s.mineStage == -1
        and s.lastEventId == s.prevEventId + 1
        and s.lastEmittedCue == mineCueForOption(s.prevMineTarget)
    ),
  }

  val inv_sfx_registry: bool = and {
    s.playable.subseteq(s.registry),
    s.registry.subseteq(s.fallback),
    not(s.rejectedRegistry),
    s.emittedCues.forall(c => c.in(s.registry) and c.in(s.fallback)),
    s.queue.indices().forall(i => s.queue[i].cue.in(s.registry) and s.queue[i].cue.in(s.fallback)),
  }

  val inv_sfx_queue: bool = {
    val qIds = queueIdSet(s.queue)
    and {
      s.queue.length() <= QUEUE_CAP,
      not(s.duplicateTerminal),
      not(s.playedExpired),
      qIds.intersect(s.terminalIds) == Set(),
      s.emittedIds.forall(id => qIds.contains(id) or s.terminalIds.contains(id)),
      s.ready == (s.context == Running and not(s.muted)),
      (s.context != Running and not(s.muted)) implies s.resumeVisible,
    }
  }

  val inv_sfx_listener: bool = and {
    s.listenerFrame <= s.frame,
    s.listenerEpoch <= s.epoch,
    s.spatial implies (s.listenerEpoch == s.epoch and s.listenerFrame == s.frame),
  }

  val inv_sfx_spatial: bool = and {
    s.spatial == (s.panner == EqualPower),
    s.playerOrigin implies (not(s.spatial) and s.panner == PannerNone),
    s.spatial implies spatialPoseValid(s),
  }

  val inv_sfx_headroom: bool = and {
    s.trimDbMilli == lufsTrimMilli(s.refLufsMilli, s.measuredLufsMilli),
    (s.measuredLufsMilli < s.refLufsMilli) implies (s.trimDbMilli > 0),
    (s.measuredLufsMilli > s.refLufsMilli) implies (s.trimDbMilli < 0),
    (s.measuredLufsMilli == s.refLufsMilli) implies (s.trimDbMilli == 0),
    (s.prevRefLufsMilli == s.refLufsMilli and s.measuredLufsMilli < s.prevMeasuredLufsMilli) implies (s.trimDbMilli >= s.prevTrimDbMilli),
    0 <= s.masterMilli and s.masterMilli <= MAX_MASTER_MILLI,
    s.postLimiterBoostMilli == UNITY_BOOST_MILLI,
    s.limiterThresholdMilliDb <= MAX_LIMITER_THRESH_MILLI_DB,
    s.limiterRatio >= MIN_LIMITER_RATIO,
    0 <= s.plannedPeakMilli and s.plannedPeakMilli <= 1000,
  }

  val inv_sfx_presence: bool = and {
    0 <= s.duckActiveCount and s.duckActiveCount <= 1,
    (s.duckActiveCount == 0) implies (s.duckDbMilli == 0),
    (s.duckActiveCount == 1) implies (DUCK_MIN_MILLI_DB <= s.duckDbMilli and s.duckDbMilli <= DUCK_MAX_MILLI_DB and s.ostActive),
    (s.lastCueExecuted and s.lastCueEligibleTransient and s.ostActive) implies (
      s.duckActiveCount == 1 and DUCK_MIN_MILLI_DB <= s.duckDbMilli and s.duckDbMilli <= DUCK_MAX_MILLI_DB
    ),
    s.measuredCrestClaimed implies (
      s.observedPcm == Positive and s.ostActive and DUCK_MIN_MILLI_DB <= s.duckDbMilli and s.duckDbMilli <= DUCK_MAX_MILLI_DB
    ),
    (s.lastAction != ActObservePcm and s.prevObservedPcm != Positive) implies (s.observedPcm != Positive),
  }

  val inv_sfx_all: bool = and {
    inv_sfx_footstep,
    inv_sfx_combat,
    inv_sfx_mining,
    inv_sfx_registry,
    inv_sfx_queue,
    inv_sfx_listener,
    inv_sfx_spatial,
    inv_sfx_headroom,
    inv_sfx_presence,
  }

  // ---- composite post-init witness --------------------------------------
  val wit_sfx_mixed_interaction: bool = and {
    s.sawFootstep,
    s.sawCombat,
    s.sawMining,
    s.sawQueueResume,
    s.sawSpatialRemote,
    s.sawMixedDuckAndPcm,
  }

  // ---- deterministic matrix witness runs --------------------------------
  // Matrix 1 (SC2-SFX-001): stair 4-frame air grace + 5th-frame reset + dirt landing + swim.
  run witFootstepStairAndDirtLandingTest =
    init
      .then(env_context_resume)
      .then(walk_travel(1200, Grass, false, -20000, -20000))
      .expect(inv_sfx_all and s.elapsedDistanceMm == 1200 and s.lastEventId == 0)
      .then(air_tick) // frame 1 airborne: grace preserves 1200 mm
      .then(air_tick) // frame 2 airborne
      .then(air_tick) // frame 3 airborne
      .then(air_tick) // frame 4 airborne: still preserves 1200 mm
      .expect(inv_sfx_all and s.airFrames == 4 and s.elapsedDistanceMm == 1200)
      .then(land_on_material(Dirt, -20000, -20000))
      .expect(inv_sfx_all and s.lastEmittedCue == "step_grass" and s.elapsedDistanceMm == 1200)
      .then(walk_travel(600, Dirt, false, -20000, -20000)) // 1200 + 600 = 1800 >= 1650
      .expect(inv_sfx_all and s.lastEmittedCue == "step_grass" and s.elapsedDistanceMm == 150)
      .then(air_tick).then(air_tick).then(air_tick).then(air_tick).then(air_tick) // 5th frame resets stride
      .expect(inv_sfx_all and s.elapsedDistanceMm == 0)
      .then(land_on_material(Stone, -20000, -20000))
      .expect(inv_sfx_all and s.lastEmittedCue == "step_stone")
      .then(walk_travel(1700, Water, true, -20000, -20000))
      .expect(inv_sfx_all and s.lastEmittedCue == "step_water")

  // Matrix 2 (SC2-SFX-002): all four typed combat / telegraph cues.
  run witCombatAllFourCuesTest =
    init
      .then(env_context_resume)
      .then(trigger_combat(Swing, true, true, -16000, -16000))
      .expect(inv_sfx_all and s.lastEmittedCue == "combat_swing" and not(s.spatial))
      .then(trigger_combat(Hit, true, true, -16000, -16000))
      .expect(inv_sfx_all and s.lastEmittedCue == "hurt_impact" and not(s.spatial))
      .then(trigger_combat(Glance, true, true, -16000, -16000))
      .expect(inv_sfx_all and s.lastEmittedCue == "combat_glance" and not(s.spatial))
      .then(trigger_combat(Telegraph, true, true, -16000, -16000))
      .expect(inv_sfx_all and s.lastEmittedCue == "stalker_telegraph" and s.spatial and s.panner == EqualPower)

  // Matrix 3 (SC2-SFX-003): short tap, target-change reset, stages 0..3 with single-emit hold, break.
  run witMiningTapRetargetStagesBreakTest =
    init
      .then(env_context_resume)
      .then(mine_start_or_retarget(BlockMarble, -16000, -16000))
      .expect(inv_sfx_all and s.contactSent and s.mineStage == 0 and s.lastEmittedCue == "mine_stone")
      .then(mine_cancel) // short tap ends cleanly
      .expect(inv_sfx_all and s.mineTarget == NoBlock and s.mineStage == -1)
      .then(mine_start_or_retarget(BlockMarble, -16000, -16000))
      .then(mine_advance_stage(-16000, -16000))
      .expect(inv_sfx_all and s.mineStage == 1)
      // Retarget resets stage to 0 with wood contact
      .then(mine_start_or_retarget(BlockWood, -16000, -16000))
      .expect(inv_sfx_all and s.mineStage == 0 and s.lastEmittedCue == "mine_wood")
      .then(mine_hold_same_stage) // no duplicate emission
      .then(mine_advance_stage(-16000, -16000))
      .then(mine_advance_stage(-16000, -16000))
      .then(mine_advance_stage(-16000, -16000))
      .expect(inv_sfx_all and s.mineStage == 3)
      .then(mine_break(-16000, -16000))
      .expect(inv_sfx_all and s.mineTarget == NoBlock and s.lastEmittedCue == "mine_wood")

  // Matrix 4 (SC2-SFX-004): 26-cue closed registry, healthy Played vs decode-failure Fallback.
  run witRegistryHealthyAndDecodeFailureTest =
    init
      .expect(inv_sfx_all and CLOSED_REGISTRY.size() == 26 and s.registry.size() == 26)
      .then(env_context_resume)
      .then(trigger_combat(Glance, true, true, -16000, -16000))
      .expect(inv_sfx_all and s.decisions[s.decisions.length() - 1].result == Played)
      .then(env_decode_outcome("combat_glance", false))
      .then(trigger_combat(Glance, true, true, -16000, -16000))
      .expect(inv_sfx_all and s.decisions[s.decisions.length() - 1].result == Fallback)
      .then(env_decode_outcome("combat_glance", true))
      .then(trigger_combat(Glance, true, true, -16000, -16000))
      .expect(inv_sfx_all and s.decisions[s.decisions.length() - 1].result == Played)

  // Matrix 5 (SC2-SFX-004, 007): direct OST with suspended SFX, queue, expiry, fresh resume, mute, close.
  run witQueueDirectOstResumeAndExpiryTest =
    init
      .then(env_toggle_direct_ost(true))
      .expect(inv_sfx_all and s.directOst and not(s.ready) and s.resumeVisible)
      .then(trigger_combat(Swing, true, true, -16000, -16000)) // id=1 queued at t=0, expires at 400
      .then(env_tick_time(250))
      .then(trigger_combat(Hit, true, true, -16000, -16000))   // id=2 queued at t=250, expires at 650
      .then(env_tick_time(250))                                // t=500 -> id=1 expires explicitly, id=2 stays queued
      .expect(inv_sfx_all and s.queue.length() == 1 and s.terminalIds.contains(1))
      .then(env_context_resume)                                // id=2 drains to Played
      .expect(inv_sfx_all and s.ready and not(s.resumeVisible) and s.queue.length() == 0 and s.sawQueueResume)
      .then(env_toggle_mute(true))
      .then(trigger_combat(Glance, true, true, -16000, -16000)) // Suppressed
      .expect(inv_sfx_all and s.decisions[s.decisions.length() - 1].result == Suppressed)
      .then(env_context_close)
      .expect(inv_sfx_all and s.context == Closed)

  // Matrix 6 (SC2-SFX-006): world-start listener synced, respawn advances epoch, listener precedes remote effect.
  run witListenerPostSpawnAndRespawnTest =
    init
      .then(env_context_resume)
      .expect(inv_sfx_all and s.listenerFrame == 0 and s.listenerEpoch == 1)
      .then(emit_remote_spatial("mob_stalker", true, true, 1500, 24000, 1000, -16000, -16000))
      .expect(inv_sfx_all and s.spatial and s.panner == EqualPower)
      .then(respawn_or_teleport)
      .expect(inv_sfx_all and s.epoch == 2 and s.listenerEpoch == 1)
      .then(publish_listener(true, true))
      .expect(inv_sfx_all and s.listenerEpoch == 2 and s.listenerFrame == s.frame)
      .then(emit_remote_spatial("amb_shrine_hum", true, true, 1500, 24000, 1000, -16000, -16000))
      .expect(inv_sfx_all and s.spatial and s.panner == EqualPower)

  // Matrix 7 (SC2-SFX-006): player-origin non-spatial, valid remote equal-power, NaN/OOB degrades non-spatial.
  run witSpatialValidAndInvalidDegradeTest =
    init
      .then(env_context_resume)
      .then(walk_travel(1700, Grass, false, -20000, -20000))
      .expect(inv_sfx_all and s.playerOrigin and not(s.spatial) and s.panner == PannerNone)
      .then(emit_remote_spatial("mob_slime", true, true, 1500, 24000, 1000, -16000, -16000))
      .expect(inv_sfx_all and s.spatial and s.panner == EqualPower)
      .then(emit_remote_spatial("mob_slime", false, true, 1500, 24000, 1000, -16000, -16000)) // NaN degrades
      .expect(inv_sfx_all and not(s.sourceFinite) and not(s.spatial) and s.panner == PannerNone)
      .then(emit_remote_spatial("mob_slime", true, false, 1500, 24000, 1000, -16000, -16000)) // OOB degrades
      .expect(inv_sfx_all and not(s.sourceInBounds) and not(s.spatial) and s.panner == PannerNone)

  // Matrix 8 (SC2-SFX-005): monotone LUFS trim for quiet & loud cues + headroom overlap.
  run witHeadroomQuietLoudAndOverlapTest =
    init
      .then(env_context_resume)
      .then(env_toggle_ost_active(true))
      .then(configure_mix(1250, -500, 4)) // clamped to master<=1000, thresh<=-1500, ratio>=12, boost==1000
      .expect(inv_sfx_all and s.masterMilli == 1000 and s.postLimiterBoostMilli == 1000 and s.limiterThresholdMilliDb == -1500 and s.limiterRatio == 12)
      .then(trigger_combat(Swing, true, true, -16000, -24000)) // quiet -> +6000 clamped positive trim
      .expect(inv_sfx_all and s.trimDbMilli == 6000 and s.plannedPeakMilli <= 1000)
      .then(trigger_combat(Hit, true, true, -16000, -9000))    // loud -> -7000 negative trim
      .expect(inv_sfx_all and s.trimDbMilli == -7000 and s.plannedPeakMilli <= 1000)

  // Matrix 9 (SC2-SFX-007): single bounded duck over OST, no stacking, separate PCM observation -> crest claim.
  run witPresenceDuckOverOstAndPcmTest =
    init
      .then(env_context_resume)
      .then(env_toggle_ost_active(true))
      .then(trigger_combat(Swing, true, true, -16000, -16000))
      .expect(inv_sfx_all and s.duckDbMilli == -3000 and s.duckActiveCount == 1 and s.observedPcm == Absent)
      .then(walk_travel(1700, Stone, false, -20000, -20000)) // overlapping cue does NOT stack duck
      .expect(inv_sfx_all and s.duckDbMilli == -3000 and s.duckActiveCount == 1)
      .then(env_observe_pcm(Positive))
      .then(claim_measured_crest)
      .expect(inv_sfx_all and s.measuredCrestClaimed and s.sawMixedDuckAndPcm)
      .then(release_duck)
      .expect(inv_sfx_all and s.duckDbMilli == 0 and s.duckActiveCount == 0 and not(s.measuredCrestClaimed))
}
