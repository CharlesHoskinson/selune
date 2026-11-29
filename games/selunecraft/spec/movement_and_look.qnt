// SeluneCraft v2 player movement, mouse/touchpad look, pointer-lock/focus lifecycle,
// sky Day/Night toggle (`KeyT` vs `#btn-time`), and audio unlock model (Quint 0.35.0).
//
// Contains two self-contained modules with identical `State` schema and invariant names:
//   1. `movement_and_look` — clean, Veil-ready FIXED specification (`init` / `step`)
//      proving all five safety invariants plus reachability witness `wit_move_turn_sky_audio`.
//   2. `movement_and_look_buggy` — BUGGY baseline reproducing shortest-path counterexamples
//      for every single one of the five invariants:
//        - `inv_zero_look_lag_while_moving`  (lagged exponential smoothing vs 1:1 raw look)
//        - `inv_look_survives_sky_toggle`    (`KeyT` / `#btn-time` lock & dropNextLockedMove stall)
//        - `inv_btn_time_no_focus_trap`      (`#btn-time` / `#btn-mute` focus trap stealing Space)
//        - `inv_pitch_clamped`               (unclamped vertical pitch beyond +/-1.54 rad)
//        - `inv_audible_after_gesture`       (pre-gesture suspended AudioContext + cancelled async OST)
//
// Angle scaling: centiradians (`100 = 1.00 rad`).
//   - `yaw`, `targetYaw` in `[0, 627]` (`YAW_PERIOD = 628 ~ 2*pi`)
//   - `pitch`, `targetPitch` in `[-154, 154]` (`+/- 1.54 rad = MAX_PITCH` in `camera.mbt`)
// Time-of-day scaling: hundredths of a day (`25 = 0.25 Day`, `75 = 0.75 Night`).

module movement_and_look {
  // ---- constants --------------------------------------------------------
  pure val YAW_PERIOD = 628             // [0, 627] centiradians (~2*pi)
  pure val MIN_PITCH = -154             // -1.54 rad (camera.mbt -MAX_PITCH)
  pure val MAX_PITCH = 154              // +1.54 rad (camera.mbt +MAX_PITCH)
  pure val DEFAULT_PITCH = -15          // -0.15 rad (camera.mbt DEFAULT_PITCH)
  pure val TOD_DAY = 25                 // 0.25 daytime (main.js toggleDayNight)
  pure val TOD_NIGHT = 75               // 0.75 nighttime (main.js toggleDayNight)
  pure val SHRINE_X = 56
  pure val SHRINE_Z = 56

  pure val CONTROLS = Set("canvas", "btn_time", "btn_mute", "modal")
  pure val AUDIO_STATES = Set("uninitialized", "suspended", "running")
  pure val MOVE_KEYS = Set("KeyW", "KeyS", "KeyA", "KeyD", "Space", "ShiftLeft", "ControlLeft")
  pure val LOOK_DELTAS_X = Set(-40, -20, 0, 20, 40)
  pure val LOOK_DELTAS_Y = Set(-80, -20, 0, 20, 80)

  type State = {
    // Movement keys & physics
    keyW: bool,
    keyS: bool,
    keyA: bool,
    keyD: bool,
    keySpace: bool,
    keyShift: bool,
    keyCtrl: bool,
    sprinting: bool,
    flying: bool,
    inWater: bool,
    onGround: bool,
    moving: bool,
    posX: int,
    posZ: int,
    // Mouse/touchpad look & pointer-lock/focus lifecycle
    pointerLocked: bool,
    dragging: bool,
    hoverLookActive: bool,
    focusedControl: str,
    modalOpen: bool,
    playing: bool,
    yaw: int,
    pitch: int,
    targetYaw: int,
    targetPitch: int,
    rawDeltaApplied: bool,
    pointerLockGraceActive: bool,
    dropNextLockedMove: bool,
    keyRepeatActive: bool,
    // Sky Day/Night toggle & continuity tracking
    tod: int,
    skyToggleCount: int,
    skyToggledSinceLook: bool,
    lookedAfterSecondSkyToggle: bool,
    lookBlockedAfterSkyToggle: bool,
    spaceTrappedByButton: bool,
    turnedWhileMoving: bool,
    // Audio unlock & OST continuity
    audioCtxState: str,
    ostPlaying: bool,
    muted: bool,
    userGestureSeen: bool,
    audible: bool,
    // Single-step transition ghost registers
    lastAction: str,
    prevPointerLocked: bool,
    prevKeyW: bool,
  }

  var s: State

  // ---- pure math helpers ------------------------------------------------
  pure def clampPitch(p: int): int =
    if (p < MIN_PITCH) MIN_PITCH
    else if (p > MAX_PITCH) MAX_PITCH
    else p

  // Bounded centiradian yaw wrap for `y` in `[-90, 717]`.
  pure def wrapYaw(y: int): int =
    if (y < 0) y + YAW_PERIOD
    else if (y >= YAW_PERIOD) y - YAW_PERIOD
    else y

  // Discrete 8-sector unit direction matching `physics.mbt::step_player`:
  //   fx = sin(yaw), fz = cos(yaw), rx = -cos(yaw) = -fz, rz = sin(yaw) = fx.
  // At yaw = 0, forward is (0, +1) facing the Moonstone Shrine.
  pure def forwardX(y: int): int =
    if (y >= 39 and y < 275) 1
    else if (y >= 353 and y < 589) -1
    else 0

  pure def forwardZ(y: int): int =
    if (y < 118 or y >= 510) 1
    else if (y >= 196 and y < 432) -1
    else 0

  pure def rightX(y: int): int = 0 - forwardZ(y)
  pure def rightZ(y: int): int = forwardX(y)

  pure def fwdAxis(st: State): int =
    (if (st.keyW) 1 else 0) - (if (st.keyS) 1 else 0)

  pure def strafeAxis(st: State): int =
    (if (st.keyD) 1 else 0) - (if (st.keyA) 1 else 0)

  pure def moveSpeed(flying: bool, inWater: bool, sneaking: bool, sprinting: bool, ctrl: bool): int =
    if (flying) (if (ctrl) 3 else 2)
    else if (inWater) 1
    else if (sneaking) 1
    else if (sprinting) 2
    else 1

  action commit(nx: State, act: str): bool = s' = {
    ...nx,
    lastAction: act,
    prevPointerLocked: s.pointerLocked,
    prevKeyW: s.keyW,
  }

  // ---- initial state ----------------------------------------------------
  action init = s' = {
    keyW: false,
    keyS: false,
    keyA: false,
    keyD: false,
    keySpace: false,
    keyShift: false,
    keyCtrl: false,
    sprinting: false,
    flying: false,
    inWater: false,
    onGround: true,
    moving: false,
    posX: SHRINE_X,
    posZ: SHRINE_Z,
    pointerLocked: false,
    dragging: false,
    hoverLookActive: false,
    focusedControl: "canvas",
    modalOpen: false,
    playing: false,
    yaw: 0,
    pitch: DEFAULT_PITCH,
    targetYaw: 0,
    targetPitch: DEFAULT_PITCH,
    rawDeltaApplied: true,
    pointerLockGraceActive: false,
    dropNextLockedMove: false,
    keyRepeatActive: false,
    tod: TOD_DAY,
    skyToggleCount: 0,
    skyToggledSinceLook: false,
    lookedAfterSecondSkyToggle: false,
    lookBlockedAfterSkyToggle: false,
    spaceTrappedByButton: false,
    turnedWhileMoving: false,
    audioCtxState: "uninitialized",
    ostPlaying: false,
    muted: false,
    userGestureSeen: false,
    audible: false,
    lastAction: "init",
    prevPointerLocked: false,
    prevKeyW: false,
  }

  action init_fixed = init

  // ---- lifecycle & audio unlock -----------------------------------------
  // Clicking "Enter World" is a user gesture: creates/resumes AudioContext
  // strictly on gesture, starts native streaming OST immediately, focuses canvas.
  action enter_world: bool = all {
    not(s.playing),
    val soundOn = not(s.muted)
    commit({ ...s,
      playing: true,
      modalOpen: false,
      focusedControl: "canvas",
      pointerLocked: true,
      dragging: false,
      hoverLookActive: true,
      pointerLockGraceActive: false,
      dropNextLockedMove: false,
      spaceTrappedByButton: false,
      userGestureSeen: true,
      audioCtxState: "running",
      ostPlaying: soundOn,
      audible: soundOn,
    }, "enter_world"),
  }

  action pause_game: bool = all {
    s.playing,
    commit({ ...s,
      playing: false,
      modalOpen: false,
      pointerLocked: false,
      dragging: false,
      hoverLookActive: false,
      pointerLockGraceActive: false,
      dropNextLockedMove: false,
      keyW: false,
      keyS: false,
      keyA: false,
      keyD: false,
      keySpace: false,
      keyShift: false,
      keyCtrl: false,
      sprinting: false,
      moving: false,
    }, "pause_game"),
  }

  action open_modal: bool = all {
    s.playing,
    not(s.modalOpen),
    commit({ ...s,
      modalOpen: true,
      focusedControl: "modal",
      pointerLocked: false,
      dragging: false,
      pointerLockGraceActive: false,
      dropNextLockedMove: false,
      moving: false,
      sprinting: false,
    }, "open_modal"),
  }

  action close_modal: bool = all {
    s.playing,
    s.modalOpen,
    commit({ ...s,
      modalOpen: false,
      focusedControl: "canvas",
      hoverLookActive: true,
      spaceTrappedByButton: false,
    }, "close_modal"),
  }

  action user_gesture_unlock: bool = all {
    not(s.userGestureSeen) or s.audioCtxState != "running",
    val soundOn = s.playing and not(s.muted)
    commit({ ...s,
      userGestureSeen: true,
      audioCtxState: "running",
      ostPlaying: soundOn,
      audible: soundOn,
    }, "audio_gesture"),
  }

  // ---- pointer-lock & drag lifecycle ------------------------------------
  action acquire_pointer_lock: bool = all {
    s.playing,
    not(s.modalOpen),
    not(s.pointerLocked),
    commit({ ...s,
      pointerLocked: true,
      dragging: false,
      hoverLookActive: true,
      focusedControl: "canvas",
      pointerLockGraceActive: true,
      dropNextLockedMove: true,
    }, "acquire_lock"),
  }

  action release_pointer_lock: bool = all {
    s.playing,
    s.pointerLocked,
    commit({ ...s,
      pointerLocked: false,
      pointerLockGraceActive: false,
      dropNextLockedMove: false,
      hoverLookActive: not(s.modalOpen),
    }, "release_lock"),
  }

  action expire_lock_grace: bool = all {
    s.pointerLockGraceActive or s.dropNextLockedMove,
    commit({ ...s,
      pointerLockGraceActive: false,
      dropNextLockedMove: false,
    }, "expire_grace"),
  }

  action drag_start: bool = all {
    s.playing,
    not(s.modalOpen),
    not(s.pointerLocked),
    not(s.dragging),
    val soundOn = not(s.muted)
    commit({ ...s,
      dragging: true,
      hoverLookActive: true,
      focusedControl: "canvas",
      userGestureSeen: true,
      audioCtxState: "running",
      ostPlaying: soundOn,
      audible: soundOn,
    }, "drag_start"),
  }

  action drag_end: bool = all {
    s.dragging,
    commit({ ...s, dragging: false }, "drag_end"),
  }

  // ---- movement keys & physics ------------------------------------------
  action key_down(k: str): bool = all {
    s.playing,
    not(s.modalOpen),
    k.in(MOVE_KEYS),
    val soundOn = not(s.muted)
    commit({ ...s,
      keyW: if (k == "KeyW") true else s.keyW,
      keyS: if (k == "KeyS") true else s.keyS,
      keyA: if (k == "KeyA") true else s.keyA,
      keyD: if (k == "KeyD") true else s.keyD,
      keySpace: if (k == "Space") true else s.keySpace,
      keyShift: if (k == "ShiftLeft") true else s.keyShift,
      keyCtrl: if (k == "ControlLeft") true else s.keyCtrl,
      onGround: if (k == "Space") false else s.onGround,
      focusedControl: "canvas",
      spaceTrappedByButton: false,
      userGestureSeen: true,
      audioCtxState: "running",
      ostPlaying: soundOn,
      audible: soundOn,
    }, "key_down"),
  }

  action key_up(k: str): bool = all {
    s.playing,
    k.in(MOVE_KEYS),
    commit({ ...s,
      keyW: if (k == "KeyW") false else s.keyW,
      keyS: if (k == "KeyS") false else s.keyS,
      keyA: if (k == "KeyA") false else s.keyA,
      keyD: if (k == "KeyD") false else s.keyD,
      keySpace: if (k == "Space") false else s.keySpace,
      keyShift: if (k == "ShiftLeft") false else s.keyShift,
      keyCtrl: if (k == "ControlLeft") false else s.keyCtrl,
    }, "key_up"),
  }

  action toggle_fly: bool = all {
    s.playing,
    not(s.modalOpen),
    val nextFly = not(s.flying)
    commit({ ...s,
      flying: nextFly,
      onGround: if (nextFly) false else s.onGround,
      sprinting: if (nextFly) false else s.sprinting,
    }, "toggle_fly"),
  }

  action set_water(w: bool): bool = all {
    s.playing,
    not(s.modalOpen),
    commit({ ...s,
      inWater: w,
      onGround: if (w) false else s.onGround,
    }, "set_water"),
  }

  action step_physics: bool = all {
    s.playing,
    not(s.modalOpen),
    val fwd = fwdAxis(s)
    val strf = strafeAxis(s)
    val hasHoriz = fwd != 0 or strf != 0
    val sneaking = s.keyShift and not(s.flying)
    val nextSprint = not(sneaking) and s.keyCtrl and hasHoriz
    val spd = moveSpeed(s.flying, s.inWater, sneaking, nextSprint, s.keyCtrl)
    val dx = (forwardX(s.yaw) * fwd + rightX(s.yaw) * strf) * spd
    val dz = (forwardZ(s.yaw) * fwd + rightZ(s.yaw) * strf) * spd
    val nextMoving = dx != 0 or dz != 0
    val nextGround = not(s.flying) and not(s.inWater) and not(s.keySpace)
    commit({ ...s,
      sprinting: nextSprint,
      moving: nextMoving,
      posX: s.posX + dx,
      posZ: s.posZ + dz,
      onGround: nextGround,
    }, "step_physics"),
  }

  // ---- mouse/touchpad look (immediate 1:1 raw delta) --------------------
  // Applies raw look delta immediately to both `(yaw, pitch)` and `(targetYaw, targetPitch)`,
  // clamping pitch strictly to `[-154, 154]`. Works seamlessly under pointer lock, drag, or
  // unlocked hover-look fallback; never drops normal user moves (`|dx|, |dy| <= 180`).
  action mouse_look_delta(dx: int, dy: int): bool = all {
    s.playing,
    not(s.modalOpen),
    dx.in(LOOK_DELTAS_X),
    dy.in(LOOK_DELTAS_Y),
    dx != 0 or dy != 0,
    val ny = wrapYaw(s.yaw - dx)
    val np = clampPitch(s.pitch - dy)
    val rotated = ny != s.yaw or np != s.pitch
    val activeMove = s.moving or s.keyW or s.keyS or s.keyA or s.keyD
    commit({ ...s,
      yaw: ny,
      targetYaw: ny,
      pitch: np,
      targetPitch: np,
      rawDeltaApplied: true,
      dropNextLockedMove: false,
      skyToggledSinceLook: false,
      turnedWhileMoving: s.turnedWhileMoving or (activeMove and ny != s.yaw),
      lookedAfterSecondSkyToggle: s.lookedAfterSecondSkyToggle or (s.skyToggleCount >= 2 and rotated),
    }, "look_delta"),
  }

  // Simultaneous movement + turning in a single frame: applies 1:1 look first,
  // then steps `(posX, posZ)` immediately along the updated `yaw` (zero look lag).
  action move_and_look(dx: int, dy: int): bool = all {
    s.playing,
    not(s.modalOpen),
    dx.in(LOOK_DELTAS_X),
    dy.in(LOOK_DELTAS_Y),
    dx != 0 or dy != 0,
    s.keyW or s.keyS or s.keyA or s.keyD,
    val ny = wrapYaw(s.yaw - dx)
    val np = clampPitch(s.pitch - dy)
    val rotated = ny != s.yaw or np != s.pitch
    val fwd = fwdAxis(s)
    val strf = strafeAxis(s)
    val hasHoriz = fwd != 0 or strf != 0
    val sneaking = s.keyShift and not(s.flying)
    val nextSprint = not(sneaking) and s.keyCtrl and hasHoriz
    val spd = moveSpeed(s.flying, s.inWater, sneaking, nextSprint, s.keyCtrl)
    val mvX = (forwardX(ny) * fwd + rightX(ny) * strf) * spd
    val mvZ = (forwardZ(ny) * fwd + rightZ(ny) * strf) * spd
    val nextMoving = mvX != 0 or mvZ != 0
    val nextGround = not(s.flying) and not(s.inWater) and not(s.keySpace)
    commit({ ...s,
      yaw: ny,
      targetYaw: ny,
      pitch: np,
      targetPitch: np,
      rawDeltaApplied: true,
      dropNextLockedMove: false,
      sprinting: nextSprint,
      moving: nextMoving,
      posX: s.posX + mvX,
      posZ: s.posZ + mvZ,
      onGround: nextGround,
      skyToggledSinceLook: false,
      turnedWhileMoving: s.turnedWhileMoving or (ny != s.yaw),
      lookedAfterSecondSkyToggle: s.lookedAfterSecondSkyToggle or (s.skyToggleCount >= 2 and rotated),
    }, "move_and_look"),
  }

  // OS cursor-warp glitch spike (`|raw| > 180px`) during pointer-lock grace:
  // safely discarded without corrupting yaw/pitch or marking user look broken.
  action os_warp_spike: bool = all {
    s.playing,
    not(s.modalOpen),
    s.pointerLocked,
    s.pointerLockGraceActive or s.dropNextLockedMove,
    commit({ ...s, dropNextLockedMove: false }, "os_warp_spike"),
  }

  // ---- Sky Day <-> Night toggles & HUD buttons --------------------------
  // `KeyT`: ignores OS key-repeat, NEVER drops `pointerLocked`, NEVER steals focus,
  // NEVER clears held keys, NEVER arms `dropNextLockedMove`, NEVER interrupts OST.
  action toggle_sky_key_t(isRepeat: bool): bool = all {
    s.playing,
    not(s.modalOpen),
    val nextTod = if (isRepeat) s.tod else (if (s.tod == TOD_DAY) TOD_NIGHT else TOD_DAY)
    val nextCount = if (isRepeat) s.skyToggleCount else s.skyToggleCount + 1
    val soundOn = not(s.muted)
    commit({ ...s,
      tod: nextTod,
      skyToggleCount: nextCount,
      skyToggledSinceLook: if (isRepeat) s.skyToggledSinceLook else true,
      keyRepeatActive: isRepeat,
      focusedControl: "canvas",
      hoverLookActive: true,
      dropNextLockedMove: false,
      spaceTrappedByButton: false,
      userGestureSeen: true,
      audioCtxState: "running",
      ostPlaying: soundOn,
      audible: soundOn,
    }, "toggle_sky_key_t"),
  }

  // `#btn-time` click: immediately calls `blur()` (canvas retains focus), preserves all
  // movement keys, re-acquires pointer lock (if granted by OS) OR keeps hover-look active,
  // and keeps native streaming OST uninterrupted.
  action toggle_sky_button_click(lockGranted: bool): bool = all {
    s.playing,
    not(s.modalOpen),
    val nextTod = if (s.tod == TOD_DAY) TOD_NIGHT else TOD_DAY
    val soundOn = not(s.muted)
    commit({ ...s,
      tod: nextTod,
      skyToggleCount: s.skyToggleCount + 1,
      skyToggledSinceLook: true,
      focusedControl: "canvas",
      pointerLocked: lockGranted,
      dragging: false,
      hoverLookActive: true,
      pointerLockGraceActive: lockGranted,
      dropNextLockedMove: false,
      spaceTrappedByButton: false,
      userGestureSeen: true,
      audioCtxState: "running",
      ostPlaying: soundOn,
      audible: soundOn,
    }, "toggle_sky_btn"),
  }

  // `#btn-mute` click: blurs button so focus stays on canvas; unmute resumes audible OST.
  action toggle_mute_button_click: bool = all {
    s.playing,
    not(s.modalOpen),
    val nextMuted = not(s.muted)
    val soundOn = not(nextMuted)
    commit({ ...s,
      muted: nextMuted,
      focusedControl: "canvas",
      hoverLookActive: true,
      spaceTrappedByButton: false,
      userGestureSeen: true,
      audioCtxState: "running",
      ostPlaying: soundOn,
      audible: soundOn,
    }, "toggle_mute"),
  }

  // ---- nondeterministic step --------------------------------------------
  action step = {
    nondet k = MOVE_KEYS.oneOf()
    nondet dx = LOOK_DELTAS_X.oneOf()
    nondet dy = LOOK_DELTAS_Y.oneOf()
    nondet isRep = Set(false, true).oneOf()
    nondet lockOk = Set(false, true).oneOf()
    nondet w = Set(false, true).oneOf()
    any {
      enter_world,
      pause_game,
      open_modal,
      close_modal,
      user_gesture_unlock,
      acquire_pointer_lock,
      release_pointer_lock,
      expire_lock_grace,
      drag_start,
      drag_end,
      key_down(k),
      key_up(k),
      toggle_fly,
      set_water(w),
      step_physics,
      mouse_look_delta(dx, dy),
      move_and_look(dx, dy),
      os_warp_spike,
      toggle_sky_key_t(isRep),
      toggle_sky_button_click(lockOk),
      toggle_mute_button_click,
    }
  }

  // ---- safety invariants ------------------------------------------------
  // 1. Zero look lag while moving: immediate 1:1 raw look (`yaw == targetYaw`,
  //    `pitch == targetPitch`, `rawDeltaApplied == true`) whenever moving in-game.
  val inv_zero_look_lag_while_moving =
    (s.playing and not(s.modalOpen) and s.moving) implies (
      s.yaw == s.targetYaw and
      s.pitch == s.targetPitch and
      s.rawDeltaApplied
    )

  // 2. Look survives sky Day <-> Night toggle (`KeyT` and `#btn-time`):
  //    - No subsequent look event is ever blocked after a sky toggle;
  //    - `KeyT` never drops pointer lock, never steals focus, never clears `keyW`,
  //      and never arms `dropNextLockedMove`;
  //    - `#btn-time` preserves held `keyW` and keeps pointer-lock, drag, or hover-look active.
  val inv_look_survives_sky_toggle =
    not(s.lookBlockedAfterSkyToggle) and
    ((s.playing and not(s.modalOpen) and s.lastAction == "toggle_sky_key_t") implies (
      (s.prevPointerLocked implies s.pointerLocked) and
      s.focusedControl == "canvas" and
      (s.prevKeyW implies s.keyW) and
      not(s.dropNextLockedMove)
    )) and
    ((s.playing and not(s.modalOpen) and s.lastAction == "toggle_sky_btn") implies (
      (s.prevKeyW implies s.keyW) and
      (s.pointerLocked or s.dragging or s.hoverLookActive)
    ))

  // 3. `#btn-time` / `#btn-mute` focus trap impossible while playing without modal:
  //    canvas holds focus and `Space` is never hijacked by a HUD button.
  val inv_btn_time_no_focus_trap =
    s.focusedControl.in(CONTROLS) and
    ((s.playing and not(s.modalOpen)) implies (
      s.focusedControl == "canvas" and
      s.focusedControl != "btn_time" and
      s.focusedControl != "btn_mute" and
      not(s.spaceTrappedByButton)
    ))

  // 4. Pitch strictly clamped to `[-154, 154]` (`+/- 1.54 rad`).
  val inv_pitch_clamped =
    MIN_PITCH <= s.pitch and s.pitch <= MAX_PITCH and
    MIN_PITCH <= s.targetPitch and s.targetPitch <= MAX_PITCH

  // 5. Audio unlock & playback continuity: once playing after a user gesture and
  //    unmuted, `AudioContext` is `"running"`, OST is playing, and `audible` holds
  //    across spawn and Day <-> Night toggles.
  val inv_audible_after_gesture =
    s.audioCtxState.in(AUDIO_STATES) and
    ((s.playing and s.userGestureSeen and not(s.muted)) implies (
      s.audioCtxState == "running" and s.ostPlaying and s.audible
    ))

  val inv_movement_and_look_all =
    inv_zero_look_lag_while_moving and
    inv_look_survives_sky_toggle and
    inv_btn_time_no_focus_trap and
    inv_pitch_clamped and
    inv_audible_after_gesture

  // ---- reachability witness ---------------------------------------------
  val toggled_sky_twice_and_still_looked =
    s.skyToggleCount >= 2 and s.lookedAfterSecondSkyToggle

  val wit_move_turn_sky_audio =
    s.moving and
    s.turnedWhileMoving and
    toggled_sky_twice_and_still_looked and
    s.audible

  // ---- deterministic runs -----------------------------------------------
  run fullMovementLookSkyAudioTest =
    init
      .then(enter_world)
      .expect(inv_movement_and_look_all and s.audible and s.pointerLocked)
      .then(key_down("KeyW"))
      .then(step_physics)
      .expect(inv_movement_and_look_all and s.moving and s.posZ == 57)
      .then(move_and_look(-40, 20))
      .expect(inv_movement_and_look_all and s.turnedWhileMoving and s.yaw == 40 and s.targetYaw == 40)
      .then(toggle_sky_key_t(false))
      .expect(inv_movement_and_look_all and s.tod == TOD_NIGHT and s.pointerLocked and s.keyW and s.audible)
      .then(toggle_sky_button_click(false))
      .expect(inv_movement_and_look_all and s.tod == TOD_DAY and s.focusedControl == "canvas" and s.hoverLookActive and s.keyW and s.audible)
      .then(mouse_look_delta(20, -20))
      .then(step_physics)
      .expect(inv_movement_and_look_all and wit_move_turn_sky_audio)

  run pitchClampBoundaryTest =
    init
      .then(enter_world)
      .then(mouse_look_delta(0, 80))
      .then(mouse_look_delta(0, 80))
      .expect(inv_pitch_clamped and s.pitch == MIN_PITCH and s.targetPitch == MIN_PITCH)
      .then(mouse_look_delta(0, -80))
      .then(mouse_look_delta(0, -80))
      .then(mouse_look_delta(0, -80))
      .then(mouse_look_delta(0, -80))
      .expect(inv_pitch_clamped and s.pitch == MAX_PITCH and s.targetPitch == MAX_PITCH)
}

// =========================================================================
// Buggy baseline module: reproduces all 5 pre-fix defects with shortest-path
// counterexamples under both `quint run` and Apalache `quint verify`.
// =========================================================================
module movement_and_look_buggy {
  pure val YAW_PERIOD = 628
  pure val MIN_PITCH = -154
  pure val MAX_PITCH = 154
  pure val DEFAULT_PITCH = -15
  pure val TOD_DAY = 25
  pure val TOD_NIGHT = 75
  pure val SHRINE_X = 56
  pure val SHRINE_Z = 56

  pure val CONTROLS = Set("canvas", "btn_time", "btn_mute", "modal")
  pure val AUDIO_STATES = Set("uninitialized", "suspended", "running")
  pure val MOVE_KEYS = Set("KeyW", "KeyS", "KeyA", "KeyD", "Space", "ShiftLeft", "ControlLeft")
  pure val LOOK_DELTAS_X = Set(-40, -20, 0, 20, 40)
  pure val LOOK_DELTAS_Y = Set(-80, -20, 0, 20, 80)

  type State = {
    keyW: bool,
    keyS: bool,
    keyA: bool,
    keyD: bool,
    keySpace: bool,
    keyShift: bool,
    keyCtrl: bool,
    sprinting: bool,
    flying: bool,
    inWater: bool,
    onGround: bool,
    moving: bool,
    posX: int,
    posZ: int,
    pointerLocked: bool,
    dragging: bool,
    hoverLookActive: bool,
    focusedControl: str,
    modalOpen: bool,
    playing: bool,
    yaw: int,
    pitch: int,
    targetYaw: int,
    targetPitch: int,
    rawDeltaApplied: bool,
    pointerLockGraceActive: bool,
    dropNextLockedMove: bool,
    keyRepeatActive: bool,
    tod: int,
    skyToggleCount: int,
    skyToggledSinceLook: bool,
    lookedAfterSecondSkyToggle: bool,
    lookBlockedAfterSkyToggle: bool,
    spaceTrappedByButton: bool,
    turnedWhileMoving: bool,
    audioCtxState: str,
    ostPlaying: bool,
    muted: bool,
    userGestureSeen: bool,
    audible: bool,
    lastAction: str,
    prevPointerLocked: bool,
    prevKeyW: bool,
  }

  var s: State

  pure def wrapYaw(y: int): int =
    if (y < 0) y + YAW_PERIOD
    else if (y >= YAW_PERIOD) y - YAW_PERIOD
    else y

  pure def forwardX(y: int): int =
    if (y >= 39 and y < 275) 1
    else if (y >= 353 and y < 589) -1
    else 0

  pure def forwardZ(y: int): int =
    if (y < 118 or y >= 510) 1
    else if (y >= 196 and y < 432) -1
    else 0

  pure def rightX(y: int): int = 0 - forwardZ(y)
  pure def rightZ(y: int): int = forwardX(y)

  pure def fwdAxis(st: State): int =
    (if (st.keyW) 1 else 0) - (if (st.keyS) 1 else 0)

  pure def strafeAxis(st: State): int =
    (if (st.keyD) 1 else 0) - (if (st.keyA) 1 else 0)

  pure def moveSpeed(flying: bool, inWater: bool, sneaking: bool, sprinting: bool, ctrl: bool): int =
    if (flying) (if (ctrl) 3 else 2)
    else if (inWater) 1
    else if (sneaking) 1
    else if (sprinting) 2
    else 1

  action commit(nx: State, act: str): bool = s' = {
    ...nx,
    lastAction: act,
    prevPointerLocked: s.pointerLocked,
    prevKeyW: s.keyW,
  }

  // Buggy init: AudioContext created pre-gesture in `"suspended"` state.
  action init = s' = {
    keyW: false,
    keyS: false,
    keyA: false,
    keyD: false,
    keySpace: false,
    keyShift: false,
    keyCtrl: false,
    sprinting: false,
    flying: false,
    inWater: false,
    onGround: true,
    moving: false,
    posX: SHRINE_X,
    posZ: SHRINE_Z,
    pointerLocked: false,
    dragging: false,
    hoverLookActive: false,
    focusedControl: "canvas",
    modalOpen: false,
    playing: false,
    yaw: 0,
    pitch: DEFAULT_PITCH,
    targetYaw: 0,
    targetPitch: DEFAULT_PITCH,
    rawDeltaApplied: true,
    pointerLockGraceActive: false,
    dropNextLockedMove: false,
    keyRepeatActive: false,
    tod: TOD_DAY,
    skyToggleCount: 0,
    skyToggledSinceLook: false,
    lookedAfterSecondSkyToggle: false,
    lookBlockedAfterSkyToggle: false,
    spaceTrappedByButton: false,
    turnedWhileMoving: false,
    audioCtxState: "suspended",
    ostPlaying: false,
    muted: false,
    userGestureSeen: false,
    audible: false,
    lastAction: "init",
    prevPointerLocked: false,
    prevKeyW: false,
  }

  action init_buggy = init

  // Bug 5a: pre-gesture AudioContext remains suspended / async OST fetch cancelled on spawn.
  action enter_world: bool = all {
    not(s.playing),
    commit({ ...s,
      playing: true,
      modalOpen: false,
      focusedControl: "canvas",
      pointerLocked: true,
      dragging: false,
      hoverLookActive: false,
      pointerLockGraceActive: false,
      dropNextLockedMove: false,
      spaceTrappedByButton: false,
      userGestureSeen: true,
      audioCtxState: "suspended",
      ostPlaying: false,
      audible: false,
    }, "enter_world"),
  }

  action pause_game: bool = all {
    s.playing,
    commit({ ...s,
      playing: false,
      modalOpen: false,
      pointerLocked: false,
      dragging: false,
      hoverLookActive: false,
      keyW: false,
      keyS: false,
      keyA: false,
      keyD: false,
      keySpace: false,
      keyShift: false,
      keyCtrl: false,
      sprinting: false,
      moving: false,
    }, "pause_game"),
  }

  action open_modal: bool = all {
    s.playing,
    not(s.modalOpen),
    commit({ ...s,
      modalOpen: true,
      focusedControl: "modal",
      pointerLocked: false,
      dragging: false,
      moving: false,
      sprinting: false,
    }, "open_modal"),
  }

  action close_modal: bool = all {
    s.playing,
    s.modalOpen,
    commit({ ...s,
      modalOpen: false,
      focusedControl: "canvas",
    }, "close_modal"),
  }

  // Late async resume when user clicks a second time (still vulnerable to sky-toggle cancel).
  action user_gesture_unlock: bool = all {
    s.playing,
    s.audioCtxState != "running" or not(s.ostPlaying),
    val soundOn = not(s.muted)
    commit({ ...s,
      userGestureSeen: true,
      audioCtxState: "running",
      ostPlaying: soundOn,
      audible: soundOn,
    }, "audio_gesture"),
  }

  action acquire_pointer_lock: bool = all {
    s.playing,
    not(s.modalOpen),
    not(s.pointerLocked),
    commit({ ...s,
      pointerLocked: true,
      dragging: false,
      focusedControl: "canvas",
      pointerLockGraceActive: true,
      dropNextLockedMove: true,
    }, "acquire_lock"),
  }

  action release_pointer_lock: bool = all {
    s.playing,
    s.pointerLocked,
    commit({ ...s,
      pointerLocked: false,
      pointerLockGraceActive: false,
      dropNextLockedMove: false,
      hoverLookActive: false,
    }, "release_lock"),
  }

  action drag_start: bool = all {
    s.playing,
    not(s.modalOpen),
    not(s.pointerLocked),
    not(s.dragging),
    commit({ ...s, dragging: true }, "drag_start"),
  }

  action drag_end: bool = all {
    s.dragging,
    commit({ ...s, dragging: false }, "drag_end"),
  }

  // Bug 3b: Space while `#btn-time` holds focus re-fires the button instead of jumping.
  action key_down(k: str): bool = all {
    s.playing,
    not(s.modalOpen),
    k.in(MOVE_KEYS),
    if (k == "Space" and s.focusedControl == "btn_time")
      commit({ ...s,
        tod: if (s.tod == TOD_DAY) TOD_NIGHT else TOD_DAY,
        skyToggleCount: s.skyToggleCount + 1,
        skyToggledSinceLook: true,
        spaceTrappedByButton: true,
        ostPlaying: false,
        audible: false,
      }, "key_down")
    else
      commit({ ...s,
        keyW: if (k == "KeyW") true else s.keyW,
        keyS: if (k == "KeyS") true else s.keyS,
        keyA: if (k == "KeyA") true else s.keyA,
        keyD: if (k == "KeyD") true else s.keyD,
        keySpace: if (k == "Space") true else s.keySpace,
        keyShift: if (k == "ShiftLeft") true else s.keyShift,
        keyCtrl: if (k == "ControlLeft") true else s.keyCtrl,
        onGround: if (k == "Space") false else s.onGround,
      }, "key_down"),
  }

  action key_up(k: str): bool = all {
    s.playing,
    k.in(MOVE_KEYS),
    commit({ ...s,
      keyW: if (k == "KeyW") false else s.keyW,
      keyS: if (k == "KeyS") false else s.keyS,
      keyA: if (k == "KeyA") false else s.keyA,
      keyD: if (k == "KeyD") false else s.keyD,
      keySpace: if (k == "Space") false else s.keySpace,
      keyShift: if (k == "ShiftLeft") false else s.keyShift,
      keyCtrl: if (k == "ControlLeft") false else s.keyCtrl,
    }, "key_up"),
  }

  action toggle_fly: bool = all {
    s.playing,
    not(s.modalOpen),
    val nextFly = not(s.flying)
    commit({ ...s, flying: nextFly, onGround: if (nextFly) false else s.onGround }, "toggle_fly"),
  }

  action set_water(w: bool): bool = all {
    s.playing,
    not(s.modalOpen),
    commit({ ...s, inWater: w, onGround: if (w) false else s.onGround }, "set_water"),
  }

  // Bug 1b: exponential smoothing moves `yaw`/`pitch` only halfway toward target,
  // leaving residual look lag (`rawDeltaApplied = false`) while walking.
  action step_physics: bool = all {
    s.playing,
    not(s.modalOpen),
    val nextYaw = s.yaw + (s.targetYaw - s.yaw) / 2
    val nextPitch = s.pitch + (s.targetPitch - s.pitch) / 2
    val fwd = fwdAxis(s)
    val strf = strafeAxis(s)
    val hasHoriz = fwd != 0 or strf != 0
    val sneaking = s.keyShift and not(s.flying)
    val nextSprint = not(sneaking) and s.keyCtrl and hasHoriz
    val spd = moveSpeed(s.flying, s.inWater, sneaking, nextSprint, s.keyCtrl)
    val dx = (forwardX(nextYaw) * fwd + rightX(nextYaw) * strf) * spd
    val dz = (forwardZ(nextYaw) * fwd + rightZ(nextYaw) * strf) * spd
    val nextMoving = dx != 0 or dz != 0
    val nextGround = not(s.flying) and not(s.inWater) and not(s.keySpace)
    commit({ ...s,
      yaw: nextYaw,
      pitch: nextPitch,
      rawDeltaApplied: nextYaw == s.targetYaw and nextPitch == s.targetPitch,
      sprinting: nextSprint,
      moving: nextMoving,
      posX: s.posX + dx,
      posZ: s.posZ + dz,
      onGround: nextGround,
    }, "step_physics"),
  }

  // Bug 1a + Bug 2b + Bug 4:
  // - If pointer lock dropped (e.g. after `#btn-time` click) and not dragging, OR
  //   `dropNextLockedMove` was armed, mouse/touchpad look is dropped (`lookBlockedAfterSkyToggle`);
  // - Otherwise writes ONLY `targetYaw`/`targetPitch` (lagged!) and omits pitch clamping!
  action mouse_look_delta(dx: int, dy: int): bool = all {
    s.playing,
    not(s.modalOpen),
    dx.in(LOOK_DELTAS_X),
    dy.in(LOOK_DELTAS_Y),
    dx != 0 or dy != 0,
    val blocked = (not(s.pointerLocked) and not(s.dragging)) or s.dropNextLockedMove or s.focusedControl == "btn_time"
    if (blocked)
      commit({ ...s,
        dropNextLockedMove: false,
        lookBlockedAfterSkyToggle: s.lookBlockedAfterSkyToggle or s.skyToggledSinceLook,
      }, "look_delta")
    else
      commit({ ...s,
        targetYaw: wrapYaw(s.targetYaw - dx),
        targetPitch: s.targetPitch - dy,
        rawDeltaApplied: false,
        skyToggledSinceLook: false,
      }, "look_delta"),
  }

  // Bug 2a + Bug 5b: `KeyT` drops pointer lock / arms `dropNextLockedMove` and cancels
  // in-flight async OST track fetch on sky transition.
  action toggle_sky_key_t(isRepeat: bool): bool = all {
    s.playing,
    not(s.modalOpen),
    commit({ ...s,
      tod: if (s.tod == TOD_DAY) TOD_NIGHT else TOD_DAY,
      skyToggleCount: s.skyToggleCount + 1,
      skyToggledSinceLook: true,
      keyRepeatActive: isRepeat,
      dropNextLockedMove: true,
      keyW: if (isRepeat) false else s.keyW,
      ostPlaying: false,
      audible: false,
    }, "toggle_sky_key_t"),
  }

  // Bug 2a + Bug 3a + Bug 5b: `#btn-time` click traps focus on `"btn_time"`, drops pointer
  // lock without hover/drag look fallback, and cancels async OST track fetch.
  action toggle_sky_button_click: bool = all {
    s.playing,
    not(s.modalOpen),
    commit({ ...s,
      tod: if (s.tod == TOD_DAY) TOD_NIGHT else TOD_DAY,
      skyToggleCount: s.skyToggleCount + 1,
      skyToggledSinceLook: true,
      focusedControl: "btn_time",
      pointerLocked: false,
      dragging: false,
      hoverLookActive: false,
      ostPlaying: false,
      audible: false,
    }, "toggle_sky_btn"),
  }

  // Bug 3c: `#btn-mute` click traps focus on `"btn_mute"` and drops pointer lock.
  action toggle_mute_button_click: bool = all {
    s.playing,
    not(s.modalOpen),
    commit({ ...s,
      muted: not(s.muted),
      focusedControl: "btn_mute",
      pointerLocked: false,
      dragging: false,
      audible: false,
    }, "toggle_mute"),
  }

  action step = {
    nondet k = MOVE_KEYS.oneOf()
    nondet dx = LOOK_DELTAS_X.oneOf()
    nondet dy = LOOK_DELTAS_Y.oneOf()
    nondet isRep = Set(false, true).oneOf()
    nondet w = Set(false, true).oneOf()
    any {
      enter_world,
      pause_game,
      open_modal,
      close_modal,
      user_gesture_unlock,
      acquire_pointer_lock,
      release_pointer_lock,
      drag_start,
      drag_end,
      key_down(k),
      key_up(k),
      toggle_fly,
      set_water(w),
      step_physics,
      mouse_look_delta(dx, dy),
      toggle_sky_key_t(isRep),
      toggle_sky_button_click,
      toggle_mute_button_click,
    }
  }

  // ---- identical 5 invariants as `movement_and_look` --------------------
  val inv_zero_look_lag_while_moving =
    (s.playing and not(s.modalOpen) and s.moving) implies (
      s.yaw == s.targetYaw and
      s.pitch == s.targetPitch and
      s.rawDeltaApplied
    )

  val inv_look_survives_sky_toggle =
    not(s.lookBlockedAfterSkyToggle) and
    ((s.playing and not(s.modalOpen) and s.lastAction == "toggle_sky_key_t") implies (
      (s.prevPointerLocked implies s.pointerLocked) and
      s.focusedControl == "canvas" and
      (s.prevKeyW implies s.keyW) and
      not(s.dropNextLockedMove)
    )) and
    ((s.playing and not(s.modalOpen) and s.lastAction == "toggle_sky_btn") implies (
      (s.prevKeyW implies s.keyW) and
      (s.pointerLocked or s.dragging or s.hoverLookActive)
    ))

  val inv_btn_time_no_focus_trap =
    s.focusedControl.in(CONTROLS) and
    ((s.playing and not(s.modalOpen)) implies (
      s.focusedControl == "canvas" and
      s.focusedControl != "btn_time" and
      s.focusedControl != "btn_mute" and
      not(s.spaceTrappedByButton)
    ))

  val inv_pitch_clamped =
    MIN_PITCH <= s.pitch and s.pitch <= MAX_PITCH and
    MIN_PITCH <= s.targetPitch and s.targetPitch <= MAX_PITCH

  val inv_audible_after_gesture =
    s.audioCtxState.in(AUDIO_STATES) and
    ((s.playing and s.userGestureSeen and not(s.muted)) implies (
      s.audioCtxState == "running" and s.ostPlaying and s.audible
    ))

  val inv_movement_and_look_all =
    inv_zero_look_lag_while_moving and
    inv_look_survives_sky_toggle and
    inv_btn_time_no_focus_trap and
    inv_pitch_clamped and
    inv_audible_after_gesture
}
