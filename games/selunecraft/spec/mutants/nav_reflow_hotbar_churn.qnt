// SeluneCraft v0.2.1 / v0.3.0 Navigation, Pointer Lock, Focus, Save & Frame-Work Model (Quint 0.35.0).
//
// Authoritative spec: `games/selunecraft/spec/SOL-NAV-AUDIO-MODELING-SPEC.md` (Sections 2-5).
// Separates adverse browser/OS environment actions (`env_*`), foreground scheduler clock ticks
// (`step_clock`), and application controller actions (`app_*`).
//
// Requirements: SC2-NAV-001 through SC2-NAV-013, plus SFX-002/003 combat/mining press routing.
// Angle units: milli-radians (`YAW_PERIOD = 6283` ~ 2*pi, pitch in `[-1540, 1540]`).
// Time units: integer monotonic foreground milliseconds.
// Cost units: integer microseconds (`FRAME_BUDGET_US = 8000`, `MESH_PLAY_BUDGET_US = 3500`).
// Vertical distance units: integer millimeters (`bankHeight` in `{14, 15}` -> `14000`/`15000` mm).

module navigation_and_input {
  // ---- constants --------------------------------------------------------
  pure val YAW_PERIOD = 6283            // ~2*pi in milli-radians
  pure val YAW_HALF = 3141              // wrapped yaw in [-3141, 3141] (within [-3142, 3142])
  pure val MIN_PITCH = -1540            // -1.54 rad in milli-radians
  pure val MAX_PITCH = 1540             // +1.54 rad in milli-radians
  pure val DEFAULT_PITCH = -150         // -0.15 rad initial pitch
  pure val SENS_MRAD_PER_PX = 3         // 3 mrad/px sensitivity
  pure val KEY_LOOK_STEP_MRAD = 120     // held I/J/K/L angular step per frame

  pure val LOCK_TIMEOUT_MS = 1000       // 1 s pointer-lock response limit
  pure val STALL_HINT_MS = 1500         // 1.5 s qualifying suppression stall hint deadline
  pure val ESCAPE_COOLDOWN_MS = 1250    // 1250 ms browser Escape reacquisition cooldown
  pure val GRACE_MS = 180               // 180 ms first-lock grace window
  pure val LOCK_WINDOW_MS = 2000        // rolling 2 s pointer-lock rate-limit window
  pure val MAX_LOCK_CALLS_2S = 9        // strictly below Blink's 10 calls / 2 s cap

  pure val WARP_REJECT_PX = 600         // impossible warp rejection threshold (> 600 px)
  pure val GRACE_CLAMP_PX = 120         // per-sample clamp during first-lock grace
  pure val NORMAL_CLAMP_PX = 450        // per-sample clamp outside grace

  pure val FRAME_BUDGET_US = 8000       // 8 ms max admitted save + DOM work per frame
  pure val MESH_PLAY_BUDGET_US = 3500   // 3.5 ms established-play dirty-chunk mesh slice
  pure val HOTBAR_PARSE_BYTES = 3700    // ~3.7 KB hotbar payload when dirty
  pure val WATER_CLIMB_MM = 600         // upward climb step when bank exit is clear

  pure val MAX_SAMPLES = 4              // bounded coalesced sample queue capacity
  pure val CHUNKS = Set(0, 1, 2)
  pure val BANK_HEIGHTS = Set(14, 15)
  pure val MOVE_KEY_SET = Set("W", "A", "S", "D", "Space", "Shift", "Ctrl")
  pure val LOOK_KEY_SET = Set("I", "J", "K", "L")
  pure val MODAL_SET = Set("Menu", "Inventory", "Death")
  pure val SETTINGS_CTRLS = Set("RangeSlider", "Checkbox", "TextInput")
  pure val SAMPLE_DELTAS = Set(-750, -550, -40, 0, 40, 550, 750)
  pure val CLOCK_STEPS_MS = Set(100, 200, 500, 1500)
  pure val SAVE_COSTS_US = Set(1200, 2500, 4000, 9000)
  pure val MESH_COSTS_US = Set(1000, 2000, 3500, 5000)

  // ---- types ------------------------------------------------------------
  type LookSample = {
    id: int,
    epoch: int,
    source: str,                        // "Locked" | "Drag"
    dx: int,
    dy: int,
    finite: bool,
  }

  type NavState = {
    // Sol Section 4 canonical NavState fields
    entry: str,                         // "Title" | "PassiveTab" | "PassiveFrame" | "Active"
    visible: bool,
    windowFocus: bool,
    inputOwner: str,                    // "Canvas" | "Modal" | "Editable" | "Hud" | "None"
    settingsFocus: str,                 // "" | "RangeSlider" | "Checkbox" | "TextInput"
    modal: str,                         // "None" | "Menu" | "Inventory" | "Death"
    inputEpoch: int,
    frameId: int,
    nowMs: int,
    moveKeys: Set[str],
    lookKeys: Set[str],
    press: str,                         // "None" | "Drag" | "Mine" | "Attack"
    pressEpoch: int,
    captured: bool,
    buttons: int,
    dragTravelPx: int,
    domLocked: bool,
    compositorRelative: str,            // "Deliver" | "Suppressed" | "Dead"
    lock: str,                          // "None" | "RawPending" | "StdPending" | "Confirmed" | "Suspect" | "Releasing"
    raw: str,                           // "Unknown" | "Supported" | "Unsupported"
    lockId: int,
    lockDueMs: int,
    calls2s: List[int],
    release: str,                       // "None" | "Escape" | "Programmatic" | "Unexpected"
    escapeUntilMs: int,
    lastEligibleLookMs: int,
    stallHint: bool,
    firstNonzero: bool,
    graceUntilMs: int,
    samples: List[LookSample],
    usedSamples: Set[int],
    yaw: int,
    unwrappedYaw: int,
    pitch: int,
    targetYaw: int,
    targetPitch: int,
    physicsYaw: int,
    physicsPitch: int,
    worldRev: int,
    dirtyRev: int -> int,
    snapshotDirtyRev: int -> int,
    metadataRev: int,
    snapshotMetaRev: int,
    savePhase: str,                     // "Idle" | "Snapshot" | "Preparing" | "Commit" | "Failed"
    savedRev: int,
    iframeExit: str,                    // "None" | "Requested" | "Saved" | "UserDiscard" | "Failed" | "Closed"
    ownedWorkUs: int,
    meshWorkUs: int,
    frameReadPhase: bool,
    hotbarDirty: bool,
    toggleCount: int,
    uiConsumers: int,
    gameConsumers: int,
    combatLatch: bool,
    water: str,                         // "Dry" | "Swimming" | "Exiting"
    bankHeight: int,
    clearance: bool,
    playerYmm: int,
    exitRequested: bool,
    frameCostWitness: int,
    // Controller tracking & verification registers
    nextSampleId: int,
    confirmedLockId: int,
    lastLockReqMs: int,
    stallArmed: bool,
    stallStartMs: int,
    anglesFinite: bool,
    invertY: bool,
    lastActionTag: str,
    lastLookSource: str,                // "None" | "Locked" | "Drag" | "Key"
    lastAppliedAbsDx: int,
    lastAppliedAbsDy: int,
    lastAppliedSampleEpoch: int,
    prevFirstNonzero: bool,
    prevUnwrappedYaw: int,
    prevPitch: int,
    prevPlayerYmm: int,
    prevHotbarDirty: bool,
    lastSampleInGrace: bool,
    lastProcessedSampleZeroOrInvalid: bool,
    lastProcessedSampleWarp: bool,
    chunkLastEditRev: int -> int,
    snapshotWorldRev: int,
    savedMetaRev: int,
    iframeCloseBasis: str,              // "None" | "Saved" | "UserDiscard" | "Clean" | "Unsafe"
    lastFrameReadAfterWriteCount: int,
    lastHotbarParseBytes: int,
    zombieDetected: bool,
    zombieRecovered: bool,
    postRecoveryLookApplied: bool,
    combatPressCount: int,
    zeroBurstCount: int,
  }

  var s: NavState

  // ---- pure helpers -----------------------------------------------------
  pure def absInt(x: int): int = if (x < 0) -x else x

  pure def clampInt(x: int, lo: int, hi: int): int =
    if (x < lo) lo else if (x > hi) hi else x

  pure def wrapYaw(y: int): int = {
    val r = y % YAW_PERIOD
    val p = if (r < 0) r + YAW_PERIOD else r
    if (p > YAW_HALF) p - YAW_PERIOD else p
  }

  pure def recentCalls(calls: List[int], now: int): List[int] =
    calls.select(t => t > now - LOCK_WINDOW_MS and t <= now)

  pure def keyYawDelta(lk: Set[str]): int =
    (if ("L".in(lk)) KEY_LOOK_STEP_MRAD else 0) -
    (if ("J".in(lk)) KEY_LOOK_STEP_MRAD else 0)

  pure def keyPitchDelta(lk: Set[str]): int =
    (if ("I".in(lk)) KEY_LOOK_STEP_MRAD else 0) -
    (if ("K".in(lk)) KEY_LOOK_STEP_MRAD else 0)

  pure def hasDirtyWork(st: NavState): bool =
    CHUNKS.exists(c => st.dirtyRev.get(c) > 0) or st.metadataRev > st.savedMetaRev

  pure def baseNext(st: NavState, tag: str): NavState = {
    ...st,
    lastActionTag: tag,
    lastLookSource: "None",
    uiConsumers: 0,
    gameConsumers: 0,
    lastAppliedSampleEpoch: 0,
    prevFirstNonzero: st.firstNonzero,
    prevUnwrappedYaw: st.unwrappedYaw,
    prevPitch: st.pitch,
    prevPlayerYmm: st.playerYmm,
    prevHotbarDirty: st.hotbarDirty,
    lastSampleInGrace: false,
    lastProcessedSampleZeroOrInvalid: false,
    lastProcessedSampleWarp: false,
    lastHotbarParseBytes: 0,
  }

  pure def clearInputOwnership(st: NavState, newOwner: str, dropLock: bool): NavState = {
    ...st,
    inputOwner: newOwner,
    inputEpoch: st.inputEpoch + 1,
    moveKeys: Set(),
    lookKeys: Set(),
    press: "None",
    pressEpoch: 0,
    captured: false,
    buttons: 0,
    dragTravelPx: 0,
    combatLatch: false,
    samples: List(),
    stallArmed: false,
    stallHint: false,
    water: if (st.water == "Exiting") "Swimming" else st.water,
    exitRequested: false,
    lock: if (dropLock and st.lock != "None") "None" else st.lock,
    domLocked: if (dropLock) false else st.domLocked,
    confirmedLockId: if (dropLock) 0 else st.confirmedLockId,
    firstNonzero: if (dropLock) false else st.firstNonzero,
    graceUntilMs: if (dropLock) 0 else st.graceUntilMs,
    release: if (dropLock and st.lock == "Confirmed") "Programmatic" else st.release,
  }

  // ---- initialization ---------------------------------------------------
  action init: bool = {
    val zeroChunks = CHUNKS.mapBy(_ => 0)
    s' = {
      entry: "Title",
      visible: true,
      windowFocus: true,
      inputOwner: "None",
      settingsFocus: "",
      modal: "None",
      inputEpoch: 1,
      frameId: 0,
      nowMs: 0,
      moveKeys: Set(),
      lookKeys: Set(),
      press: "None",
      pressEpoch: 0,
      captured: false,
      buttons: 0,
      dragTravelPx: 0,
      domLocked: false,
      compositorRelative: "Deliver",
      lock: "None",
      raw: "Unknown",
      lockId: 0,
      lockDueMs: 0,
      calls2s: List(),
      release: "None",
      escapeUntilMs: 0,
      lastEligibleLookMs: 0,
      stallHint: false,
      firstNonzero: false,
      graceUntilMs: 0,
      samples: List(),
      usedSamples: Set(),
      yaw: 0,
      unwrappedYaw: 0,
      pitch: DEFAULT_PITCH,
      targetYaw: 0,
      targetPitch: DEFAULT_PITCH,
      physicsYaw: 0,
      physicsPitch: DEFAULT_PITCH,
      worldRev: 0,
      dirtyRev: zeroChunks,
      snapshotDirtyRev: zeroChunks,
      metadataRev: 0,
      snapshotMetaRev: 0,
      savePhase: "Idle",
      savedRev: 0,
      iframeExit: "None",
      ownedWorkUs: 0,
      meshWorkUs: 0,
      frameReadPhase: true,
      hotbarDirty: false,
      toggleCount: 0,
      uiConsumers: 0,
      gameConsumers: 0,
      combatLatch: false,
      water: "Dry",
      bankHeight: 14,
      clearance: true,
      playerYmm: 16000,
      exitRequested: false,
      frameCostWitness: 0,
      nextSampleId: 1,
      confirmedLockId: 0,
      lastLockReqMs: -1,
      stallArmed: false,
      stallStartMs: 0,
      anglesFinite: true,
      invertY: false,
      lastActionTag: "Init",
      lastLookSource: "None",
      lastAppliedAbsDx: 0,
      lastAppliedAbsDy: 0,
      lastAppliedSampleEpoch: 0,
      prevFirstNonzero: false,
      prevUnwrappedYaw: 0,
      prevPitch: DEFAULT_PITCH,
      prevPlayerYmm: 16000,
      prevHotbarDirty: false,
      lastSampleInGrace: false,
      lastProcessedSampleZeroOrInvalid: false,
      lastProcessedSampleWarp: false,
      chunkLastEditRev: zeroChunks,
      snapshotWorldRev: 0,
      savedMetaRev: 0,
      iframeCloseBasis: "None",
      lastFrameReadAfterWriteCount: 0,
      lastHotbarParseBytes: 0,
      zombieDetected: false,
      zombieRecovered: false,
      postRecoveryLookApplied: false,
      combatPressCount: 0,
      zeroBurstCount: 0,
    }
  }

  // ---- foreground scheduler clock ---------------------------------------
  action step_clock(dt: int): bool = all {
    dt > 0,
    val nextNow = s.nowMs + dt
    val lockTimedOut =
      (s.lock == "RawPending" or s.lock == "StdPending") and nextNow >= s.lockDueMs
    val graceExpired = nextNow >= s.graceUntilMs
    val stallShouldShow =
      s.entry == "Active" and s.inputOwner == "Canvas" and s.stallArmed and
      (nextNow - s.stallStartMs >= STALL_HINT_MS)
    val b = baseNext(s, "ClockTick")
    s' = {
      ...b,
      nowMs: nextNow,
      calls2s: recentCalls(s.calls2s, nextNow),
      lock: if (lockTimedOut) "None" else s.lock,
      lockId: if (lockTimedOut) s.lockId + 1 else s.lockId,
      confirmedLockId: if (lockTimedOut) 0 else s.confirmedLockId,
      firstNonzero: if (graceExpired or lockTimedOut) false else s.firstNonzero,
      stallHint: if (s.stallArmed and s.inputOwner == "Canvas") (s.stallHint or stallShouldShow) else false,
    },
  }

  // ---- environment actions (browser / OS / Wayland / compositor) --------
  action env_passive_enter(kind: str): bool = all {
    s.entry == "Title",
    kind.in(Set("PassiveTab", "PassiveFrame")),
    val b = baseNext(s, "PassiveEnter")
    s' = { ...b, entry: kind, inputOwner: "None", lock: "None", domLocked: false, confirmedLockId: 0 },
  }

  action env_browser_lock_grant(reqId: int): bool = all {
    s.entry == "Active",
    s.visible,
    s.windowFocus,
    s.inputOwner == "Canvas",
    s.lock == "RawPending" or s.lock == "StdPending",
    val b = baseNext(s, "BrowserLockGrant")
    if (reqId == s.lockId and s.nowMs <= s.lockDueMs) {
      s' = {
        ...b,
        domLocked: true,
        lock: "Confirmed",
        confirmedLockId: reqId,
        raw: if (s.lock == "RawPending") "Supported" else s.raw,
        firstNonzero: true,
        graceUntilMs: s.nowMs + GRACE_MS,
        release: "None",
        compositorRelative: "Deliver",
        zeroBurstCount: 0,
      }
    } else {
      // Stale or expired browser grant is rejected cleanly.
      s' = b
    },
  }

  action env_browser_raw_not_supported: bool = all {
    s.lock == "RawPending",
    val b = baseNext(s, "BrowserRawUnsupported")
    s' = {
      ...b,
      raw: "Unsupported",
      lock: "None",
      lockId: s.lockId + 1,
      domLocked: false,
      confirmedLockId: 0,
      firstNonzero: false,
      graceUntilMs: 0,
    },
  }

  action env_browser_lock_deny: bool = all {
    s.lock == "RawPending" or s.lock == "StdPending",
    val b = baseNext(s, "BrowserLockDeny")
    s' = {
      ...b,
      lock: "None",
      lockId: s.lockId + 1,
      domLocked: false,
      confirmedLockId: 0,
      firstNonzero: false,
      graceUntilMs: 0,
    },
  }

  action env_browser_escape_unlock: bool = all {
    s.lock == "Confirmed",
    val b = baseNext(s, "BrowserEscapeUnlock")
    s' = {
      ...b,
      lock: "None",
      lockId: s.lockId + 1,
      domLocked: false,
      confirmedLockId: 0,
      release: "Escape",
      escapeUntilMs: s.nowMs + ESCAPE_COOLDOWN_MS,
      lastLockReqMs: -1,
      firstNonzero: false,
      graceUntilMs: 0,
      press: "None",
      pressEpoch: 0,
      combatLatch: false,
      samples: List(),
    },
  }

  action env_browser_lock_drop: bool = all {
    s.lock == "Confirmed" or s.lock == "Releasing",
    val b = baseNext(s, "BrowserLockDrop")
    s' = {
      ...b,
      lock: "None",
      lockId: s.lockId + 1,
      domLocked: false,
      confirmedLockId: 0,
      release: if (s.lock == "Releasing") "Programmatic" else "Unexpected",
      firstNonzero: false,
      graceUntilMs: 0,
      press: "None",
      pressEpoch: 0,
      combatLatch: false,
      samples: List(),
    },
  }

  // Wayland LIFETIME_ONESHOT constraint dies after focus blip / ANR dialog while Blink keeps domLocked = true.
  action env_wayland_anr_interrupt: bool = all {
    s.entry == "Active",
    s.lock == "Confirmed",
    s.domLocked,
    val b = baseNext(s, "WaylandZombieInterrupt")
    s' = {
      ...b,
      compositorRelative: "Dead",
      domLocked: true,
      lock: "Suspect",
      lockId: s.lockId + 1,
      confirmedLockId: 0,
      release: "Unexpected",
      firstNonzero: false,
      graceUntilMs: 0,
      press: "None",
      pressEpoch: 0,
      captured: false,
      buttons: 0,
      combatLatch: false,
      samples: List(),
      inputEpoch: s.inputEpoch + 1,
      zombieDetected: true,
    },
  }

  // Hyprland/libinput disable-while-typing suppresses touchpad motion during held W.
  action env_compositor_suppress: bool = all {
    s.entry == "Active",
    s.inputOwner == "Canvas",
    s.moveKeys.size() > 0,
    s.compositorRelative != "Dead",
    val b = baseNext(s, "CompositorSuppress")
    s' = {
      ...b,
      compositorRelative: "Suppressed",
      stallArmed: true,
      stallStartMs: if (s.stallArmed) s.stallStartMs else s.nowMs,
    },
  }

  action env_compositor_resume_delivery: bool = all {
    s.compositorRelative == "Suppressed",
    val b = baseNext(s, "CompositorDeliver")
    s' = { ...b, compositorRelative: "Deliver" },
  }

  action env_window_blur: bool = all {
    s.windowFocus,
    val b = baseNext(s, "WindowBlur")
    val cleared = clearInputOwnership(b, "None", true)
    s' = { ...cleared, windowFocus: false, settingsFocus: "" },
  }

  action env_page_hide: bool = all {
    s.visible,
    val b = baseNext(s, "PageHide")
    val cleared = clearInputOwnership(b, "None", true)
    s' = { ...cleared, visible: false, windowFocus: false, settingsFocus: "" },
  }

  action env_window_focus_restore: bool = all {
    not(s.visible) or not(s.windowFocus),
    val b = baseNext(s, "WindowRestore")
    val owner =
      if (s.entry != "Active") "None"
      else if (s.modal != "None") "Modal"
      else "Canvas"
    s' = { ...b, visible: true, windowFocus: true, inputOwner: owner, settingsFocus: "" },
  }

  action env_lost_capture: bool = all {
    s.captured,
    val b = baseNext(s, "LostCapture")
    s' = {
      ...b,
      captured: false,
      buttons: 0,
      press: "None",
      pressEpoch: 0,
      dragTravelPx: 0,
      combatLatch: false,
    },
  }

  action env_deliver_pointer_sample(
    src: str,
    dx: int,
    dy: int,
    finite: bool,
    staleEpoch: bool
  ): bool = all {
    s.entry == "Active",
    s.inputOwner == "Canvas",
    s.samples.length() < MAX_SAMPLES,
    src.in(Set("Locked", "Drag")),
    val ep = if (staleEpoch and s.inputEpoch > 1) s.inputEpoch - 1 else s.inputEpoch
    val sm = { id: s.nextSampleId, epoch: ep, source: src, dx: dx, dy: dy, finite: finite }
    val b = baseNext(s, "DeliverSample")
    s' = {
      ...b,
      samples: s.samples.append(sm),
      nextSampleId: s.nextSampleId + 1,
    },
  }

  // ---- application controller actions -----------------------------------
  action app_activate_gameplay: bool = all {
    s.entry != "Active",
    s.iframeExit != "Closed",
    val b = baseNext(s, "ActivateGameplay")
    s' = {
      ...b,
      entry: "Active",
      visible: true,
      windowFocus: true,
      inputOwner: "Canvas",
      modal: "None",
      settingsFocus: "",
      inputEpoch: s.inputEpoch + 1,
      compositorRelative: "Deliver",
    },
  }

  action app_request_pointer_lock(wantRaw: bool): bool = all {
    s.entry == "Active",
    s.visible,
    s.windowFocus,
    s.inputOwner == "Canvas",
    s.lock == "None",
    val recent = recentCalls(s.calls2s, s.nowMs)
    all {
      recent.length() < MAX_LOCK_CALLS_2S,
      s.nowMs >= s.escapeUntilMs,
      val useRaw = wantRaw and s.raw != "Unsupported"
      val b = baseNext(s, "RequestLock")
      s' = {
        ...b,
        lock: if (useRaw) "RawPending" else "StdPending",
        lockId: s.lockId + 1,
        lockDueMs: s.nowMs + LOCK_TIMEOUT_MS,
        calls2s: recent.append(s.nowMs),
        lastLockReqMs: s.nowMs,
        confirmedLockId: 0,
      },
    },
  }

  action app_programmatic_release_lock: bool = all {
    s.lock == "Confirmed",
    val b = baseNext(s, "ProgrammaticRelease")
    s' = {
      ...b,
      lock: "Releasing",
      lockId: s.lockId + 1,
      confirmedLockId: 0,
      release: "Programmatic",
      firstNonzero: false,
      graceUntilMs: 0,
    },
  }

  // One-action recovery from Suspect zombie lock: restores usable unlocked drag/keyboard path and never mines.
  action app_zombie_recover: bool = all {
    s.entry == "Active",
    s.visible,
    s.windowFocus,
    s.inputOwner == "Canvas",
    s.lock == "Suspect",
    val b = baseNext(s, "ZombieRecover")
    s' = {
      ...b,
      domLocked: false,
      lock: "None",
      lockId: s.lockId + 1,
      confirmedLockId: 0,
      compositorRelative: "Deliver",
      press: "None",
      pressEpoch: 0,
      combatLatch: false,
      samples: List(),
      zombieRecovered: true,
    },
  }

  action app_drag_start: bool = all {
    s.entry == "Active",
    s.visible,
    s.windowFocus,
    s.inputOwner == "Canvas",
    s.lock != "Confirmed",
    s.lock != "Suspect",
    s.press == "None",
    not(s.combatLatch),
    val b = baseNext(s, "DragStart")
    s' = {
      ...b,
      press: "Drag",
      pressEpoch: s.inputEpoch,
      captured: true,
      buttons: 1,
      dragTravelPx: 0,
      combatLatch: false,
    },
  }

  action app_primary_combat_or_mine(kind: str): bool = all {
    s.entry == "Active",
    s.visible,
    s.windowFocus,
    s.inputOwner == "Canvas",
    s.lock != "Suspect",
    s.press == "None",
    not(s.combatLatch),
    kind.in(Set("Attack", "Mine")),
    val b = baseNext(s, "CombatPress")
    s' = {
      ...b,
      press: kind,
      pressEpoch: s.inputEpoch,
      combatLatch: true,
      combatPressCount: s.combatPressCount + 1,
    },
  }

  action app_press_release: bool = all {
    s.press != "None",
    val b = baseNext(s, "PressRelease")
    s' = {
      ...b,
      press: "None",
      pressEpoch: 0,
      captured: false,
      buttons: 0,
      dragTravelPx: 0,
      combatLatch: false,
    },
  }

  action app_hold_move_key(k: str): bool = all {
    s.entry == "Active",
    s.visible,
    s.windowFocus,
    s.inputOwner == "Canvas",
    k.in(MOVE_KEY_SET),
    not(k.in(s.moveKeys)),
    val b = baseNext(s, "HoldMoveKey")
    s' = { ...b, moveKeys: s.moveKeys.union(Set(k)) },
  }

  action app_release_move_key(k: str): bool = all {
    k.in(s.moveKeys),
    val b = baseNext(s, "ReleaseMoveKey")
    s' = {
      ...b,
      moveKeys: s.moveKeys.exclude(Set(k)),
      water: if (k == "Space" and s.water == "Exiting") "Swimming" else s.water,
      exitRequested: if (k == "Space") false else s.exitRequested,
    },
  }

  action app_hold_look_key(k: str): bool = all {
    s.entry == "Active",
    s.visible,
    s.windowFocus,
    s.inputOwner == "Canvas",
    k.in(LOOK_KEY_SET),
    not(k.in(s.lookKeys)),
    val b = baseNext(s, "HoldLookKey")
    s' = { ...b, lookKeys: s.lookKeys.union(Set(k)) },
  }

  action app_release_look_key(k: str): bool = all {
    k.in(s.lookKeys),
    val b = baseNext(s, "ReleaseLookKey")
    s' = { ...b, lookKeys: s.lookKeys.exclude(Set(k)) },
  }

  // Processes the head delivered pointer sample in FIFO arrival order, applies guard/warp/clamp,
  // and publishes camera angles synchronously before the frame's physics step.
  action app_process_sample: bool = all {
    s.samples.length() > 0,
    val sm = s.samples.head()
    val rest = s.samples.tail()
    val b = baseNext(s, "SampleStep")
    if (sm.id.in(s.usedSamples) or sm.epoch != s.inputEpoch or s.inputOwner != "Canvas" or s.entry != "Active") {
      s' = { ...b, samples: rest, lastActionTag: "SampleDiscard" }
    } else if (sm.source == "Locked") {
      if (not(s.lock == "Confirmed" and s.domLocked and s.compositorRelative == "Deliver" and s.confirmedLockId == s.lockId and s.lockId > 0)) {
        s' = { ...b, samples: rest, lastActionTag: "SampleDiscard" }
      } else {
        val inGrace = s.nowMs < s.graceUntilMs
        val curFirst = if (inGrace) s.firstNonzero else false
        val isZeroOrInv = not(sm.finite) or (sm.dx == 0 and sm.dy == 0)
        val isWarp = sm.finite and (absInt(sm.dx) > WARP_REJECT_PX or absInt(sm.dy) > WARP_REJECT_PX)
        if (isZeroOrInv) {
          s' = {
            ...b,
            samples: rest,
            usedSamples: s.usedSamples.union(Set(sm.id)),
            firstNonzero: curFirst,
            prevFirstNonzero: curFirst,
            lastSampleInGrace: inGrace,
            lastProcessedSampleZeroOrInvalid: true,
            lastProcessedSampleWarp: false,
            zeroBurstCount: if (inGrace and sm.finite and sm.dx == 0 and sm.dy == 0) s.zeroBurstCount + 1 else s.zeroBurstCount,
          }
        } else if (isWarp) {
          s' = {
            ...b,
            samples: rest,
            usedSamples: s.usedSamples.union(Set(sm.id)),
            firstNonzero: curFirst,
            prevFirstNonzero: curFirst,
            lastSampleInGrace: inGrace,
            lastProcessedSampleZeroOrInvalid: false,
            lastProcessedSampleWarp: true,
          }
        } else if (inGrace and curFirst) {
          s' = {
            ...b,
            samples: rest,
            usedSamples: s.usedSamples.union(Set(sm.id)),
            firstNonzero: false,
            prevFirstNonzero: true,
            lastSampleInGrace: true,
            lastProcessedSampleZeroOrInvalid: false,
            lastProcessedSampleWarp: false,
          }
        } else {
          val lim = if (inGrace) GRACE_CLAMP_PX else NORMAL_CLAMP_PX
          val cdx = clampInt(sm.dx, -lim, lim)
          val cdy = clampInt(sm.dy, -lim, lim)
          val dySigned = if (s.invertY) -cdy else cdy
          val newUnwrapped = s.unwrappedYaw + cdx * SENS_MRAD_PER_PX
          val newYaw = wrapYaw(newUnwrapped)
          val newPitch = clampInt(s.pitch + dySigned * SENS_MRAD_PER_PX, MIN_PITCH, MAX_PITCH)
          s' = {
            ...b,
            samples: rest,
            usedSamples: s.usedSamples.union(Set(sm.id)),
            firstNonzero: false,
            prevFirstNonzero: curFirst,
            unwrappedYaw: newUnwrapped,
            targetYaw: newYaw,
            yaw: newYaw,
            physicsYaw: newYaw,
            targetPitch: newPitch,
            pitch: newPitch,
            physicsPitch: newPitch,
            frameId: s.frameId + 1,
            lastEligibleLookMs: s.nowMs,
            stallArmed: false,
            stallHint: false,
            lastLookSource: "Locked",
            lastAppliedAbsDx: absInt(cdx),
            lastAppliedAbsDy: absInt(cdy),
            lastAppliedSampleEpoch: sm.epoch,
            lastSampleInGrace: inGrace,
            postRecoveryLookApplied: if (s.zombieRecovered) true else s.postRecoveryLookApplied,
          }
        }
      }
    } else {
      // Unlocked drag pointer look requires current capture, button, and Drag press in current epoch.
      if (not(s.lock != "Confirmed" and s.press == "Drag" and s.captured and s.buttons > 0 and s.pressEpoch == s.inputEpoch)) {
        s' = { ...b, samples: rest, lastActionTag: "SampleDiscard" }
      } else if (not(sm.finite) or (sm.dx == 0 and sm.dy == 0) or absInt(sm.dx) > WARP_REJECT_PX or absInt(sm.dy) > WARP_REJECT_PX) {
        s' = {
          ...b,
          samples: rest,
          usedSamples: s.usedSamples.union(Set(sm.id)),
          lastProcessedSampleZeroOrInvalid: not(sm.finite) or (sm.dx == 0 and sm.dy == 0),
          lastProcessedSampleWarp: sm.finite and (absInt(sm.dx) > WARP_REJECT_PX or absInt(sm.dy) > WARP_REJECT_PX),
        }
      } else {
        val cdx = clampInt(sm.dx, -NORMAL_CLAMP_PX, NORMAL_CLAMP_PX)
        val cdy = clampInt(sm.dy, -NORMAL_CLAMP_PX, NORMAL_CLAMP_PX)
        val dySigned = if (s.invertY) -cdy else cdy
        val newUnwrapped = s.unwrappedYaw + cdx * SENS_MRAD_PER_PX
        val newYaw = wrapYaw(newUnwrapped)
        val newPitch = clampInt(s.pitch + dySigned * SENS_MRAD_PER_PX, MIN_PITCH, MAX_PITCH)
        s' = {
          ...b,
          samples: rest,
          usedSamples: s.usedSamples.union(Set(sm.id)),
          unwrappedYaw: newUnwrapped,
          targetYaw: newYaw,
          yaw: newYaw,
          physicsYaw: newYaw,
          targetPitch: newPitch,
          pitch: newPitch,
          physicsPitch: newPitch,
          dragTravelPx: s.dragTravelPx + absInt(cdx) + absInt(cdy),
          frameId: s.frameId + 1,
          lastEligibleLookMs: s.nowMs,
          stallArmed: false,
          stallHint: false,
          lastLookSource: "Drag",
          lastAppliedAbsDx: absInt(cdx),
          lastAppliedAbsDy: absInt(cdy),
          lastAppliedSampleEpoch: sm.epoch,
          postRecoveryLookApplied: if (s.zombieRecovered) true else s.postRecoveryLookApplied,
        }
      }
    },
  }

  // Held I/J/K/L look step operates independently of pointer lock, drag, or OS touchpad suppression.
  action app_keyboard_look_step: bool = all {
    s.entry == "Active",
    s.visible,
    s.windowFocus,
    s.inputOwner == "Canvas",
    s.lookKeys.size() > 0,
    val dyaw = keyYawDelta(s.lookKeys)
    val dpitch = keyPitchDelta(s.lookKeys)
    val newUnwrapped = s.unwrappedYaw + dyaw
    val newYaw = wrapYaw(newUnwrapped)
    val newPitch = clampInt(s.pitch + dpitch, MIN_PITCH, MAX_PITCH)
    val moved = dyaw != 0 or dpitch != 0
    val b = baseNext(s, "KeyLookStep")
    s' = {
      ...b,
      unwrappedYaw: newUnwrapped,
      targetYaw: newYaw,
      yaw: newYaw,
      physicsYaw: newYaw,
      targetPitch: newPitch,
      pitch: newPitch,
      physicsPitch: newPitch,
      frameId: s.frameId + 1,
      lastEligibleLookMs: if (moved) s.nowMs else s.lastEligibleLookMs,
      stallArmed: if (moved) false else s.stallArmed,
      stallHint: if (moved) false else s.stallHint,
      lastLookSource: if (moved) "Key" else "None",
      postRecoveryLookApplied: if (moved and s.zombieRecovered) true else s.postRecoveryLookApplied,
    },
  }

  // Day/Night or Mute HUD toggle: preserves active input owner and does not rearm first-sample drop.
  action app_hud_toggle: bool = all {
    s.entry == "Active",
    s.visible,
    s.windowFocus,
    s.inputOwner == "Canvas",
    val b = baseNext(s, "HudToggle")
    s' = {
      ...b,
      toggleCount: s.toggleCount + 1,
      uiConsumers: 1,
      gameConsumers: 0,
    },
  }

  // Single-consumer Space routing between UI and gameplay.
  action app_key_space: bool = all {
    s.entry == "Active",
    s.visible,
    s.windowFocus,
    s.inputOwner != "None",
    val b = baseNext(s, "KeySpace")
    if (s.inputOwner == "Canvas") {
      s' = { ...b, uiConsumers: 0, gameConsumers: 1 }
    } else {
      s' = { ...b, uiConsumers: 1, gameConsumers: 0 }
    },
  }

  action app_open_modal(m: str): bool = all {
    s.entry == "Active",
    s.visible,
    s.windowFocus,
    s.modal == "None",
    m.in(MODAL_SET),
    val b = baseNext(s, "OpenModal")
    val cleared = clearInputOwnership(b, "Modal", true)
    s' = { ...cleared, modal: m, settingsFocus: "" },
  }

  action app_close_modal: bool = all {
    s.entry == "Active",
    s.visible,
    s.windowFocus,
    s.modal == "Menu" or s.modal == "Inventory",
    val b = baseNext(s, "CloseModal")
    val cleared = clearInputOwnership(b, "Canvas", false)
    s' = { ...cleared, modal: "None", settingsFocus: "" },
  }

  action app_respawn: bool = all {
    s.entry == "Active",
    s.visible,
    s.windowFocus,
    s.modal == "Death",
    val b = baseNext(s, "Respawn")
    val cleared = clearInputOwnership(b, "Canvas", true)
    s' = {
      ...cleared,
      modal: "None",
      settingsFocus: "",
      water: "Dry",
      playerYmm: 16000,
      exitRequested: false,
    },
  }

  action app_focus_settings(ctrl: str): bool = all {
    s.entry == "Active",
    s.visible,
    s.windowFocus,
    s.modal != "Death",
    ctrl.in(SETTINGS_CTRLS),
    val b = baseNext(s, "FocusSettings")
    val cleared = clearInputOwnership(b, "Editable", true)
    s' = { ...cleared, settingsFocus: ctrl },
  }

  action app_settings_focusout: bool = all {
    s.settingsFocus != "",
    val b = baseNext(s, "SettingsFocusout")
    val nextOwner =
      if (s.entry != "Active" or not(s.visible) or not(s.windowFocus)) "None"
      else if (s.modal != "None") "Modal"
      else "Canvas"
    val cleared = clearInputOwnership(b, nextOwner, false)
    s' = { ...cleared, settingsFocus: "" },
  }

  // Reactive world-slot sync must preserve active modal focus (e.g. Inventory).
  action app_sync_world_slots: bool = all {
    s.entry == "Active",
    val b = baseNext(s, "SyncWorldSlots")
    s' = b,
  }

  // ---- dirty-chunk autosave & iframe exit -------------------------------
  action app_edit_chunk(cid: int): bool = all {
    s.entry == "Active",
    s.iframeExit != "Closed",
    cid.in(CHUNKS),
    val nextRev = s.worldRev + 1
    val b = baseNext(s, "EditChunk")
    s' = {
      ...b,
      worldRev: nextRev,
      dirtyRev: s.dirtyRev.put(cid, nextRev),
      chunkLastEditRev: s.chunkLastEditRev.put(cid, nextRev),
      iframeExit: if (s.iframeExit == "Saved") "Requested" else s.iframeExit,
    },
  }

  action app_edit_metadata: bool = all {
    s.entry == "Active",
    s.iframeExit != "Closed",
    val b = baseNext(s, "EditMetadata")
    s' = {
      ...b,
      metadataRev: s.metadataRev + 1,
      iframeExit: if (s.iframeExit == "Saved") "Requested" else s.iframeExit,
    },
  }

  action app_save_begin_snapshot: bool = all {
    s.entry == "Active",
    s.savePhase == "Idle",
    hasDirtyWork(s),
    s.ownedWorkUs + 1000 <= FRAME_BUDGET_US,
    val b = baseNext(s, "SaveSnapshot")
    s' = {
      ...b,
      savePhase: "Snapshot",
      snapshotDirtyRev: s.dirtyRev,
      snapshotMetaRev: s.metadataRev,
      snapshotWorldRev: s.worldRev,
      ownedWorkUs: s.ownedWorkUs + 1000,
      frameCostWitness: 1000,
    },
  }

  action app_save_prepare_slice(costUs: int): bool = all {
    s.savePhase == "Snapshot" or s.savePhase == "Preparing",
    costUs > 0,
    val b = baseNext(s, "SavePrepare")
    if (s.ownedWorkUs + costUs <= FRAME_BUDGET_US) {
      s' = {
        ...b,
        savePhase: "Preparing",
        ownedWorkUs: s.ownedWorkUs + costUs,
        frameCostWitness: costUs,
      }
    } else {
      // Over-budget slice deferred cleanly to a later frame.
      s' = { ...b, frameCostWitness: 0 }
    },
  }

  action app_save_commit: bool = all {
    s.savePhase == "Preparing",
    val nextDirty = CHUNKS.mapBy(c =>
      if (s.dirtyRev.get(c) <= s.snapshotDirtyRev.get(c)) 0 else s.dirtyRev.get(c)
    )
    val b = baseNext(s, "SaveCommit")
    s' = {
      ...b,
      dirtyRev: nextDirty,
      savedRev: s.snapshotWorldRev,
      savedMetaRev: s.snapshotMetaRev,
      savePhase: "Commit",
    },
  }

  action app_save_abort: bool = all {
    s.savePhase == "Snapshot" or s.savePhase == "Preparing",
    val b = baseNext(s, "SaveAbort")
    s' = { ...b, savePhase: "Failed" },
  }

  action app_save_finish: bool = all {
    s.savePhase == "Commit" or s.savePhase == "Failed",
    val b = baseNext(s, "SaveFinish")
    s' = { ...b, savePhase: "Idle" },
  }

  action app_iframe_request_exit: bool = all {
    s.entry == "Active" or s.entry == "PassiveFrame",
    s.iframeExit == "None" or s.iframeExit == "Failed",
    val b = baseNext(s, "IframeRequestExit")
    s' = { ...b, iframeExit: "Requested" },
  }

  action app_iframe_mark_saved: bool = all {
    s.iframeExit == "Requested",
    s.savedRev == s.worldRev,
    s.metadataRev == s.savedMetaRev,
    val b = baseNext(s, "IframeSaved")
    s' = { ...b, iframeExit: "Saved" },
  }

  action app_iframe_save_failed: bool = all {
    s.iframeExit == "Requested",
    val b = baseNext(s, "IframeSaveFailed")
    s' = { ...b, iframeExit: "Failed" },
  }

  action app_iframe_user_discard: bool = all {
    s.iframeExit == "Requested" or s.iframeExit == "Failed",
    val b = baseNext(s, "IframeUserDiscard")
    s' = { ...b, iframeExit: "UserDiscard" },
  }

  action app_iframe_close: bool = all {
    (s.iframeExit == "Saved" and s.savedRev == s.worldRev) or
    s.iframeExit == "UserDiscard" or
    (s.iframeExit == "Requested" and not(hasDirtyWork(s)) and s.savedRev == s.worldRev),
    val basis =
      if (s.iframeExit == "Saved") "Saved"
      else if (s.iframeExit == "UserDiscard") "UserDiscard"
      else "Clean"
    val b = baseNext(s, "IframeClose")
    val cleared = clearInputOwnership(b, "None", true)
    s' = {
      ...cleared,
      entry: "Title",
      modal: "None",
      settingsFocus: "",
      iframeExit: "Closed",
      iframeCloseBasis: basis,
    },
  }

  action app_iframe_reopen: bool = all {
    s.iframeExit == "Closed",
    val b = baseNext(s, "IframeReopen")
    s' = {
      ...b,
      entry: "Active",
      visible: true,
      windowFocus: true,
      inputOwner: "Canvas",
      modal: "None",
      settingsFocus: "",
      inputEpoch: s.inputEpoch + 1,
      iframeExit: "None",
      iframeCloseBasis: "None",
      compositorRelative: "Deliver",
    },
  }

  // ---- water bank exit --------------------------------------------------
  action app_enter_water(h: int, clear: bool): bool = all {
    s.entry == "Active",
    s.inputOwner == "Canvas",
    s.water == "Dry",
    h.in(BANK_HEIGHTS),
    val b = baseNext(s, "EnterWater")
    s' = {
      ...b,
      water: "Swimming",
      bankHeight: h,
      clearance: clear,
      playerYmm: h * 1000 - 800,
      exitRequested: false,
    },
  }

  action app_water_exit_step: bool = all {
    s.entry == "Active",
    s.visible,
    s.windowFocus,
    s.inputOwner == "Canvas",
    s.water == "Swimming" or s.water == "Exiting",
    val bankTop = s.bankHeight * 1000
    val b = baseNext(s, "WaterExitStep")
    if (s.clearance) {
      val nextY = s.playerYmm + WATER_CLIMB_MM
      if (nextY >= bankTop + 100) {
        s' = { ...b, playerYmm: bankTop + 200, water: "Dry", exitRequested: false }
      } else {
        s' = { ...b, playerYmm: nextY, water: "Exiting", exitRequested: true }
      }
    } else {
      // Obstructed bank preserves collision strictly below bankTop.
      val blockedY = clampInt(s.playerYmm, 0, bankTop - 200)
      s' = { ...b, playerYmm: blockedY, water: "Swimming", exitRequested: true }
    },
  }

  // ---- frame read/write phases, hotbar dirty guard & chunk mesh slices --
  action app_begin_frame: bool = all {
    s.entry == "Active",
    val b = baseNext(s, "BeginFrame")
    s' = {
      ...b,
      frameId: s.frameId + 1,
      ownedWorkUs: 0,
      meshWorkUs: 0,
      frameReadPhase: true,
      frameCostWitness: 0,
    },
  }

  // MUTANT (nav_reflow_hotbar_churn): allows canvas layout read after owned DOM writes (forced reflow).
  action app_frame_layout_read: bool = all {
    s.entry == "Active",
    val b = baseNext(s, "LayoutRead")
    s' = {
      ...b,
      lastFrameReadAfterWriteCount:
        if (not(s.frameReadPhase)) s.lastFrameReadAfterWriteCount + 1
        else s.lastFrameReadAfterWriteCount,
    },
  }

  action app_frame_dom_write(costUs: int): bool = all {
    s.entry == "Active",
    costUs > 0,
    s.ownedWorkUs + costUs <= FRAME_BUDGET_US,
    val b = baseNext(s, "DomWrite")
    s' = {
      ...b,
      frameReadPhase: false,
      ownedWorkUs: s.ownedWorkUs + costUs,
      frameCostWitness: costUs,
    },
  }

  action app_hotbar_mutate: bool = all {
    s.entry == "Active",
    not(s.hotbarDirty),
    val b = baseNext(s, "HotbarMutate")
    s' = { ...b, hotbarDirty: true },
  }

  action app_render_hotbar: bool = all {
    s.entry == "Active",
    val b = baseNext(s, "RenderHotbar")
    if (s.hotbarDirty and s.ownedWorkUs + 400 <= FRAME_BUDGET_US) {
      s' = {
        ...b,
        hotbarDirty: false,
        frameReadPhase: false,
        ownedWorkUs: s.ownedWorkUs + 400,
        frameCostWitness: 400,
        lastHotbarParseBytes: HOTBAR_PARSE_BYTES,
      }
    } else {
      // MUTANT (nav_reflow_hotbar_churn): reparses 3.7 KB hotbar payload even when hotbar is clean.
      s' = { ...b, lastHotbarParseBytes: HOTBAR_PARSE_BYTES }
    },
  }

  action app_mesh_chunk_slice(costUs: int): bool = all {
    s.entry == "Active",
    costUs > 0,
    val b = baseNext(s, "MeshSlice")
    if (s.meshWorkUs + costUs <= MESH_PLAY_BUDGET_US) {
      s' = { ...b, meshWorkUs: s.meshWorkUs + costUs }
    } else {
      s' = b
    },
  }

  // ---- interleaved step (environment, clock, and application lanes) -----
  action step_lock_and_zombie: bool = any {
    { nondet wr = Set(true, false).oneOf(); app_request_pointer_lock(wr) },
    { nondet stale = Set(false, true).oneOf(); env_browser_lock_grant(if (stale) s.lockId - 1 else s.lockId) },
    env_browser_raw_not_supported,
    env_browser_lock_deny,
    env_browser_escape_unlock,
    env_browser_lock_drop,
    app_programmatic_release_lock,
    env_wayland_anr_interrupt,
    app_zombie_recover,
  }

  action step_look_and_input: bool = any {
    env_compositor_suppress,
    env_compositor_resume_delivery,
    env_lost_capture,
    app_drag_start,
    { nondet ck = Set("Attack", "Mine").oneOf(); app_primary_combat_or_mine(ck) },
    app_press_release,
    { nondet mk = MOVE_KEY_SET.oneOf(); app_hold_move_key(mk) },
    { nondet mk = MOVE_KEY_SET.oneOf(); app_release_move_key(mk) },
    { nondet lk = LOOK_KEY_SET.oneOf(); app_hold_look_key(lk) },
    { nondet lk = LOOK_KEY_SET.oneOf(); app_release_look_key(lk) },
    {
      nondet src = Set("Locked", "Drag").oneOf()
      nondet dx = SAMPLE_DELTAS.oneOf()
      nondet dy = SAMPLE_DELTAS.oneOf()
      nondet fin = Set(true, false).oneOf()
      nondet stEp = Set(false, true).oneOf()
      env_deliver_pointer_sample(src, dx, dy, fin, stEp)
    },
    // Post-lock Blink zero-delta packet burst during first-lock grace
    env_deliver_pointer_sample("Locked", 0, 0, true, false),
    app_process_sample,
    app_keyboard_look_step,
  }

  action step_focus_modal_save: bool = any {
    { nondet k = Set("PassiveTab", "PassiveFrame").oneOf(); env_passive_enter(k) },
    app_activate_gameplay,
    env_window_blur,
    env_page_hide,
    env_window_focus_restore,
    app_hud_toggle,
    app_key_space,
    { nondet m = MODAL_SET.oneOf(); app_open_modal(m) },
    app_close_modal,
    app_respawn,
    { nondet c = SETTINGS_CTRLS.oneOf(); app_focus_settings(c) },
    app_settings_focusout,
    app_sync_world_slots,
    { nondet cid = CHUNKS.oneOf(); app_edit_chunk(cid) },
    app_edit_metadata,
    app_save_begin_snapshot,
    { nondet cost = SAVE_COSTS_US.oneOf(); app_save_prepare_slice(cost) },
    app_save_commit,
    app_save_abort,
    app_save_finish,
    app_iframe_request_exit,
    app_iframe_mark_saved,
    app_iframe_save_failed,
    app_iframe_user_discard,
    app_iframe_close,
    app_iframe_reopen,
  }

  action step_water_render_clock: bool = any {
    { nondet dt = CLOCK_STEPS_MS.oneOf(); step_clock(dt) },
    {
      nondet h = BANK_HEIGHTS.oneOf()
      nondet clr = Set(true, false).oneOf()
      app_enter_water(h, clr)
    },
    app_water_exit_step,
    app_begin_frame,
    app_frame_layout_read,
    { nondet cost = Set(500, 1500, 3000).oneOf(); app_frame_dom_write(cost) },
    app_hotbar_mutate,
    app_render_hotbar,
    { nondet cost = MESH_COSTS_US.oneOf(); app_mesh_chunk_slice(cost) },
  }

  action step: bool = any {
    step_lock_and_zombie,
    step_look_and_input,
    step_focus_modal_save,
    step_water_render_clock,
  }

  // ---- 15 invariants (Sol Section 4 & Section 5) ------------------------

  // SC2-NAV-001: Physics uses the camera published from this frame's accepted samples.
  val inv_nav_frame = all {
    s.yaw == s.targetYaw,
    s.pitch == s.targetPitch,
    s.physicsYaw == s.yaw,
    s.physicsPitch == s.pitch,
  }

  // SC2-NAV-002..003: Only a current browser-confirmed request enables lock input.
  val inv_nav_lock = all {
    (s.lock == "Confirmed") implies (
      s.domLocked and s.confirmedLockId == s.lockId and s.lockId > 0 and
      s.inputOwner == "Canvas" and s.visible and s.windowFocus
    ),
    (s.lock == "None" or s.lock == "RawPending" or s.lock == "StdPending" or s.lock == "Releasing") implies (
      s.confirmedLockId == 0
    ),
    (s.lastLookSource == "Locked") implies (
      s.lock == "Confirmed" and s.domLocked and s.confirmedLockId == s.lockId and s.lockId > 0
    ),
    (s.entry != "Active") implies (s.lock == "None" and not(s.domLocked)),
  }

  // SC2-NAV-004: Unlocked look requires current capture, button and game drag.
  val inv_nav_drag = all {
    (s.press == "Drag") implies (
      s.entry == "Active" and s.inputOwner == "Canvas" and
      s.captured and s.buttons > 0 and s.pressEpoch == s.inputEpoch
    ),
    (s.lastLookSource == "Drag") implies (
      s.entry == "Active" and s.inputOwner == "Canvas" and
      s.press == "Drag" and s.captured and s.buttons > 0 and s.pressEpoch == s.inputEpoch
    ),
  }

  // SC2-NAV-005: Held I/J/K/L look axes operate without pointer delivery.
  val inv_nav_keyboard =
    (s.lastActionTag == "KeyLookStep" and s.entry == "Active" and s.inputOwner == "Canvas") implies (
      s.unwrappedYaw - s.prevUnwrappedYaw == keyYawDelta(s.lookKeys) and
      s.pitch == clampInt(s.prevPitch + keyPitchDelta(s.lookKeys), MIN_PITCH, MAX_PITCH)
    )

  // SC2-NAV-006: Qualifying stall meets 1.5 s hint deadline and fresh motion/reset clears it.
  val inv_nav_stall = all {
    (s.entry == "Active" and s.inputOwner == "Canvas" and s.stallArmed and (s.nowMs - s.stallStartMs >= STALL_HINT_MS)) implies s.stallHint,
    (not(s.stallArmed) or s.inputOwner != "Canvas") implies not(s.stallHint),
  }

  // SC2-NAV-007..008: Old epoch has no held/pending actions; UI-consumed input never dispatches twice.
  val inv_nav_focus = all {
    (s.inputOwner != "Canvas") implies (
      s.moveKeys.size() == 0 and
      s.lookKeys.size() == 0 and
      s.press == "None" and
      not(s.captured) and
      s.buttons == 0 and
      not(s.combatLatch) and
      s.samples.length() == 0
    ),
    (s.press != "None") implies (s.pressEpoch == s.inputEpoch),
    (s.lastAppliedSampleEpoch > 0) implies (s.lastAppliedSampleEpoch == s.inputEpoch),
    s.uiConsumers + s.gameConsumers <= 1,
  }

  // SC2-NAV-009: Angles stay finite and bounded; HUD toggles cannot rearm first-sample drop.
  val inv_nav_camera = all {
    s.anglesFinite,
    s.yaw >= -3142 and s.yaw <= 3142,
    s.targetYaw >= -3142 and s.targetYaw <= 3142,
    s.pitch >= MIN_PITCH and s.pitch <= MAX_PITCH,
    s.targetPitch >= MIN_PITCH and s.targetPitch <= MAX_PITCH,
    s.lastAppliedAbsDx <= NORMAL_CLAMP_PX,
    s.lastAppliedAbsDy <= NORMAL_CLAMP_PX,
    (s.lastActionTag == "HudToggle") implies (s.firstNonzero == s.prevFirstNonzero),
  }

  // SC2-NAV-010: Stale DOM ownership after Wayland interruption cannot authorize mine or locked delta.
  val inv_nav_zombie = all {
    (s.compositorRelative == "Dead") implies (s.lock != "Confirmed"),
    (s.lock == "Suspect") implies (
      s.confirmedLockId == 0 and
      s.press != "Mine" and
      s.press != "Attack" and
      not(s.combatLatch) and
      s.lastLookSource != "Locked"
    ),
    (s.lastActionTag == "ZombieRecover") implies (
      s.press != "Mine" and s.press != "Attack" and not(s.combatLatch)
    ),
  }

  // SC2-NAV-011: Raw capability latch, rolling 9 calls/2 s cap, and 1250 ms Escape cooldown.
  val inv_nav_raw_budget = all {
    (s.raw == "Unsupported") implies (s.lock != "RawPending"),
    recentCalls(s.calls2s, s.nowMs).length() <= MAX_LOCK_CALLS_2S,
    (s.escapeUntilMs > 0 and s.lastLockReqMs >= 0) implies (s.lastLockReqMs >= s.escapeUntilMs),
  }

  // SC2-NAV-012: Zeros/invalid cannot spend first-nonzero guard; rejected warp preserves angles.
  val inv_nav_warp_zero = all {
    (s.nowMs >= s.graceUntilMs) implies not(s.firstNonzero),
    (s.lastActionTag == "SampleStep" and s.lastSampleInGrace and s.lastProcessedSampleZeroOrInvalid) implies (
      s.firstNonzero == s.prevFirstNonzero and
      s.unwrappedYaw == s.prevUnwrappedYaw and
      s.pitch == s.prevPitch
    ),
    (s.lastActionTag == "SampleStep" and s.lastProcessedSampleWarp) implies (
      s.unwrappedYaw == s.prevUnwrappedYaw and s.pitch == s.prevPitch
    ),
  }

  // SC2-NAV-013: Scoped dirty generation survives mid-save edits; admitted save/DOM cost <= 8000 us.
  val inv_nav_save_budget = all {
    s.ownedWorkUs >= 0 and s.ownedWorkUs <= FRAME_BUDGET_US,
    s.savedRev >= 0 and s.savedRev <= s.worldRev,
    CHUNKS.forall(c => (s.chunkLastEditRev.get(c) > s.savedRev) implies (s.dirtyRev.get(c) == s.chunkLastEditRev.get(c))),
    s.frameCostWitness <= FRAME_BUDGET_US,
  }

  // SC2-NAV-013: Slot refresh preserves modal focus, focusout clears settings, iframe exit safe.
  val inv_nav_modal_routing = all {
    (s.inputOwner == "Canvas") implies (s.settingsFocus == ""),
    (s.entry == "Active" and s.visible and s.windowFocus and s.modal != "None") implies (
      s.inputOwner == "Modal" or s.inputOwner == "Editable"
    ),
    (s.iframeExit == "Closed") implies (
      s.iframeCloseBasis == "Saved" or s.iframeCloseBasis == "UserDiscard" or s.iframeCloseBasis == "Clean"
    ),
    (s.iframeExit == "Closed" and s.iframeCloseBasis == "Saved") implies (s.savedRev == s.worldRev),
  }

  // SC2-NAV-013 / SFX-002..003: Unlocked attack/mine, drag never attacks, release/respawn clears latch.
  val inv_nav_combat_press = all {
    (s.press == "Drag") implies not(s.combatLatch),
    (s.press == "None") implies not(s.combatLatch),
    (s.press == "Attack" or s.press == "Mine") implies (
      s.combatLatch and s.pressEpoch == s.inputEpoch and s.inputOwner == "Canvas"
    ),
    (s.modal == "Death" or s.inputOwner != "Canvas") implies not(s.combatLatch),
  }

  // SC2-NAV-013: Clear-bank water exit progresses above h=14/15; obstructed bank preserves collision.
  val inv_nav_water_exit = all {
    (s.water != "Dry" and not(s.clearance)) implies (s.playerYmm <= s.bankHeight * 1000 - 100),
    (s.lastActionTag == "WaterExitStep" and s.clearance) implies (s.playerYmm > s.prevPlayerYmm),
    (s.water == "Exiting") implies (s.clearance and s.exitRequested),
  }

  // SC2-NAV-013: Reads precede owned writes; unchanged hotbar skips parse; mesh slice budgeted.
  val inv_nav_render_work = all {
    s.lastFrameReadAfterWriteCount == 0,
    (s.lastActionTag == "RenderHotbar" and not(s.prevHotbarDirty)) implies (s.lastHotbarParseBytes == 0),
    s.meshWorkUs >= 0 and s.meshWorkUs <= MESH_PLAY_BUDGET_US,
  }

  val inv_nav_all = all {
    inv_nav_frame,
    inv_nav_lock,
    inv_nav_drag,
    inv_nav_keyboard,
    inv_nav_stall,
    inv_nav_focus,
    inv_nav_camera,
    inv_nav_zombie,
    inv_nav_raw_budget,
    inv_nav_warp_zero,
    inv_nav_save_budget,
    inv_nav_modal_routing,
    inv_nav_combat_press,
    inv_nav_water_exit,
    inv_nav_render_work,
  }

  // ---- composite witness (Sol Section 5) --------------------------------
  // Reached when a confirmed lock suffers a Wayland zombie interruption (domLocked still true),
  // one-action recovery restores a usable path without mining, and look input subsequently succeeds.
  val wit_nav_zombie_recovery =
    s.zombieDetected and s.zombieRecovered and s.entry == "Active" and
    s.inputOwner == "Canvas" and s.lock != "Suspect" and s.postRecoveryLookApplied

  // ---- deterministic matrix witness runs --------------------------------

  // Matrix 1: Locked zero-lag look + OS touchpad suppression + W+J/I keyboard look + 1.5 s stall hint.
  run frameKeyboardStallTest =
    init
      .then(app_activate_gameplay)
      .then(app_hold_move_key("W"))
      .then(env_compositor_suppress)
      .then(step_clock(1500))
      .expect(inv_nav_all and s.stallHint)
      .then(app_hold_look_key("J"))
      .then(app_hold_look_key("I"))
      .then(app_keyboard_look_step)
      .expect(inv_nav_all and s.yaw == -120 and s.physicsYaw == -120 and s.pitch == -30 and not(s.stallHint))
      .then(app_release_look_key("J"))
      .then(app_release_look_key("I"))
      .expect(inv_nav_all and s.lookKeys.size() == 0)

  // Matrix 2: Raw NotSupported latch, standard fallback, 16 zeros in grace, first nonzero drop,
  // extreme warp rejection, grace-clamped and post-grace motion, Escape 1250 ms cooldown.
  run rawLatchZeroBurstEscapeTest =
    init
      .then(app_activate_gameplay)
      .then(app_request_pointer_lock(true))
      .then(env_browser_raw_not_supported)
      .expect(inv_nav_all and s.raw == "Unsupported" and s.lock == "None")
      .then(app_request_pointer_lock(true))
      .expect(inv_nav_all and s.lock == "StdPending")
      .then(env_browser_lock_grant(s.lockId))
      .expect(inv_nav_all and s.lock == "Confirmed" and s.firstNonzero)
      // 16 zero packets during grace must NOT spend firstNonzero
      .then(16.reps(_ => env_deliver_pointer_sample("Locked", 0, 0, true, false).then(app_process_sample)))
      .expect(inv_nav_all and s.firstNonzero and s.zeroBurstCount == 16 and s.yaw == 0)
      // Non-finite sample retains guard; impossible warp rejected
      .then(env_deliver_pointer_sample("Locked", 40, 0, false, false)).then(app_process_sample)
      .then(env_deliver_pointer_sample("Locked", 750, 0, true, false)).then(app_process_sample)
      .expect(inv_nav_all and s.firstNonzero and s.yaw == 0)
      // First finite nonzero spends guard and is dropped
      .then(env_deliver_pointer_sample("Locked", 40, 0, true, false)).then(app_process_sample)
      .expect(inv_nav_all and not(s.firstNonzero) and s.yaw == 0)
      // Second sample in grace clamped to 120 px -> +360 mrad
      .then(env_deliver_pointer_sample("Locked", 300, 0, true, false)).then(app_process_sample)
      .expect(inv_nav_all and s.yaw == 360 and s.physicsYaw == 360)
      // Post-grace normal sample clamped to 450 px; HUD toggle preserves firstNonzero == false
      .then(step_clock(200))
      .then(app_hud_toggle)
      .then(env_deliver_pointer_sample("Locked", 300, 0, true, false)).then(app_process_sample)
      .expect(inv_nav_all and s.yaw == 1260 and s.toggleCount == 1)
      // Escape unlock enforces 1250 ms cooldown before next standard request
      .then(env_browser_escape_unlock)
      .then(step_clock(1500))
      .then(app_request_pointer_lock(false))
      .expect(inv_nav_all and s.lock == "StdPending")

  // Matrix 3: Zombie lock detection, one-action recovery (never mines), captured drag look, witness reached.
  run zombieLockRecoveryTest =
    init
      .then(env_passive_enter("PassiveFrame"))
      .expect(inv_nav_all and s.lock == "None" and not(s.domLocked))
      .then(app_activate_gameplay)
      .then(app_request_pointer_lock(false))
      .then(env_browser_lock_grant(s.lockId))
      .then(env_wayland_anr_interrupt)
      .expect(inv_nav_all and s.domLocked and s.lock == "Suspect" and s.zombieDetected)
      .then(app_zombie_recover)
      .expect(inv_nav_all and not(s.domLocked) and s.lock == "None" and s.press == "None" and s.zombieRecovered)
      // Idle unlocked pointer sample without drag capture is discarded
      .then(env_deliver_pointer_sample("Drag", 40, 0, true, false)).then(app_process_sample)
      .expect(inv_nav_all and s.yaw == 0)
      // Captured drag turns camera and completes zombie recovery witness
      .then(app_drag_start)
      .then(env_deliver_pointer_sample("Drag", 40, 0, true, false)).then(app_process_sample)
      .expect(inv_nav_all and s.yaw == 120 and wit_nav_zombie_recovery)

  // Matrix 4: Unlocked combat/mining consecutive presses, Inventory slot sync, focusout, mid-save edit, safe iframe exit.
  run combatModalSaveIframeTest =
    init
      .then(app_activate_gameplay)
      .then(app_primary_combat_or_mine("Attack"))
      .expect(inv_nav_all and s.combatLatch and s.press == "Attack")
      .then(app_press_release)
      .expect(inv_nav_all and not(s.combatLatch) and s.press == "None")
      .then(app_primary_combat_or_mine("Mine"))
      .then(app_press_release)
      .expect(inv_nav_all and s.combatPressCount == 2)
      // Modal focus preserved across SyncWorldSlots; settings focusout clears
      .then(app_open_modal("Inventory"))
      .then(app_sync_world_slots)
      .expect(inv_nav_all and s.inputOwner == "Modal" and s.modal == "Inventory")
      .then(app_focus_settings("RangeSlider"))
      .then(app_settings_focusout)
      .expect(inv_nav_all and s.settingsFocus == "" and s.inputOwner == "Modal")
      .then(app_close_modal)
      // Mid-save concurrent edit survives commit
      .then(app_edit_chunk(0))
      .then(app_save_begin_snapshot)
      .then(app_save_prepare_slice(2500))
      .then(app_edit_chunk(0))
      .then(app_save_commit)
      .expect(inv_nav_all and s.savedRev == 1 and s.dirtyRev.get(0) == 2)
      .then(app_save_finish)
      // Save second edit and safely close iframe
      .then(app_begin_frame)
      .then(app_save_begin_snapshot)
      .then(app_save_prepare_slice(2500))
      .then(app_save_commit)
      .then(app_save_finish)
      .then(app_iframe_request_exit)
      .then(app_iframe_mark_saved)
      .then(app_iframe_close)
      .expect(inv_nav_all and s.iframeExit == "Closed" and s.iframeCloseBasis == "Saved")

  // Matrix 5: Water bank exit at h=14 and h=15 (clear vs obstructed) + frame read/write/hotbar/mesh budgets.
  run waterExitAndRenderWorkTest =
    init
      .then(app_activate_gameplay)
      .then(app_enter_water(14, true))
      .then(app_water_exit_step)
      .expect(inv_nav_all and s.water == "Exiting" and s.playerYmm == 13800)
      .then(app_water_exit_step)
      .expect(inv_nav_all and s.water == "Dry" and s.playerYmm == 14200)
      .then(app_enter_water(15, true))
      .then(app_water_exit_step)
      .then(app_water_exit_step)
      .expect(inv_nav_all and s.water == "Dry" and s.playerYmm == 15200)
      .then(app_enter_water(15, false))
      .then(app_water_exit_step)
      .expect(inv_nav_all and s.water == "Swimming" and s.playerYmm <= 14900)
      // Render work: read before write, clean hotbar skips parse, dirty hotbar parses once, mesh budgeted
      .then(app_begin_frame)
      .then(app_frame_layout_read)
      .then(app_render_hotbar)
      .expect(inv_nav_all and s.lastHotbarParseBytes == 0)
      .then(app_hotbar_mutate)
      .then(app_render_hotbar)
      .expect(inv_nav_all and s.lastHotbarParseBytes == HOTBAR_PARSE_BYTES and not(s.hotbarDirty))
      .then(app_mesh_chunk_slice(2000))
      .expect(inv_nav_all and s.meshWorkUs == 2000)
}
