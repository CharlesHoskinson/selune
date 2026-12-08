// Critically damped orbit camera controller with smooth pan, exponential dolly zoom,
// eased focus transitions, instant deterministic snap(), multi-touch pinch/pan with
// pointer-cancel recovery (SWB6-082), and focus-guarded keyboard + epoch-guarded
// pointer-lock controls (SWB6-083) for JenevelleRuntime.
// Zero DOM requirement for headless/test use; zero external imports (SWB6-089).

const TWO_PI = Math.PI * 2.0;

export const DEFAULT_KEY_BINDINGS = Object.freeze({
  ArrowLeft: "orbitLeft",
  ArrowRight: "orbitRight",
  ArrowUp: "orbitUp",
  ArrowDown: "orbitDown",
  KeyW: "panForward",
  KeyS: "panBackward",
  KeyA: "panLeft",
  KeyD: "panRight",
  KeyQ: "zoomIn",
  KeyE: "zoomOut",
});

const KEY_FALLBACK_TO_CODE = Object.freeze({
  w: "KeyW",
  W: "KeyW",
  s: "KeyS",
  S: "KeyS",
  a: "KeyA",
  A: "KeyA",
  d: "KeyD",
  D: "KeyD",
  q: "KeyQ",
  Q: "KeyQ",
  e: "KeyE",
  E: "KeyE",
  ArrowLeft: "ArrowLeft",
  ArrowRight: "ArrowRight",
  ArrowUp: "ArrowUp",
  ArrowDown: "ArrowDown",
});

const EDITABLE_TAGS = new Set(["INPUT", "TEXTAREA", "SELECT"]);
const EDITABLE_ROLES = new Set(["textbox", "searchbox", "combobox"]);

export function isEditableElement(el) {
  if (!el || typeof el !== "object") return false;
  if (el.isContentEditable === true) return true;
  if (typeof el.contentEditable === "string") {
    const ce = el.contentEditable.toLowerCase();
    if (ce === "true" || ce === "plaintext-only") return true;
  }
  const tag = typeof el.tagName === "string" ? el.tagName.toUpperCase() : "";
  if (EDITABLE_TAGS.has(tag)) return true;
  const role =
    typeof el.getAttribute === "function"
      ? (el.getAttribute("role") || "").toLowerCase()
      : typeof el.role === "string"
        ? el.role.toLowerCase()
        : "";
  if (EDITABLE_ROLES.has(role)) return true;
  return false;
}

function clamp(v, lo, hi) {
  return v < lo ? lo : v > hi ? hi : v;
}

function easeInOutCubic(t) {
  const x = clamp(t, 0.0, 1.0);
  return x < 0.5 ? 4.0 * x * x * x : 1.0 - Math.pow(-2.0 * x + 2.0, 3.0) * 0.5;
}

// Analytical critically damped spring step: x'' + 2*w*x' + w^2*(x - target) = 0.
// Unconditionally stable for any dt >= 0 with exact C1 smooth decay.
function stepCriticallyDamped(current, target, velocity, omega, dt) {
  const diff = current - target;
  const expTerm = Math.exp(-omega * dt);
  const b = velocity + omega * diff;
  const nextDiff = (diff + b * dt) * expTerm;
  const nextVel = (velocity - omega * b * dt) * expTerm;
  return [target + nextDiff, nextVel];
}

function sphericalFromPosition(position, target) {
  const dx = position[0] - target[0];
  const dy = position[1] - target[1];
  const dz = position[2] - target[2];
  const distance = Math.max(1e-4, Math.hypot(dx, dy, dz));
  const yaw = Math.atan2(dx, dz);
  const pitch = Math.asin(clamp(dy / distance, -1.0, 1.0));
  return { yaw, pitch, distance };
}

function positionFromSpherical(target, yaw, pitch, distance, out) {
  const cosP = Math.cos(pitch);
  const sinP = Math.sin(pitch);
  const sinY = Math.sin(yaw);
  const cosY = Math.cos(yaw);
  const dst = out || [0, 0, 0];
  dst[0] = target[0] + distance * cosP * sinY;
  dst[1] = target[1] + distance * sinP;
  dst[2] = target[2] + distance * cosP * cosY;
  return dst;
}

function shortestYawTarget(fromYaw, desiredYaw) {
  let delta = (desiredYaw - fromYaw) % TWO_PI;
  if (delta > Math.PI) delta -= TWO_PI;
  if (delta < -Math.PI) delta += TWO_PI;
  return fromYaw + delta;
}

function resolveKeyCode(event) {
  if (!event) return "";
  if (typeof event.code === "string" && event.code.length > 0) return event.code;
  if (typeof event.key === "string" && event.key.length > 0) {
    return KEY_FALLBACK_TO_CODE[event.key] || event.key;
  }
  return "";
}

export class JenevelleOrbitController {
  constructor(options = {}) {
    const initTarget = Array.isArray(options.target)
      ? [options.target[0] ?? 0, options.target[1] ?? 0, options.target[2] ?? 0]
      : [0, 0.8, 0];

    let initYaw = options.yaw;
    let initPitch = options.pitch;
    let initDist = options.distance;

    if (
      Array.isArray(options.position) &&
      (initYaw === undefined || initPitch === undefined || initDist === undefined)
    ) {
      const sph = sphericalFromPosition(options.position, initTarget);
      if (initYaw === undefined) initYaw = sph.yaw;
      if (initPitch === undefined) initPitch = sph.pitch;
      if (initDist === undefined) initDist = sph.distance;
    }

    this.minPitch = options.minPitch ?? -Math.PI * 0.48;
    this.maxPitch = options.maxPitch ?? Math.PI * 0.48;
    this.minYaw = options.minYaw ?? -Infinity;
    this.maxYaw = options.maxYaw ?? Infinity;
    this.minDistance = Math.max(0.05, options.minDistance ?? 0.5);
    this.maxDistance = Math.max(this.minDistance, options.maxDistance ?? 80.0);

    // Critically damped angular frequency (rad/s). Default 7.2 rad/s decays smoothly past 300ms.
    const defaultOmega =
      typeof options.omega === "number" && options.omega > 0
        ? options.omega
        : typeof options.dampingOmega === "number" && options.dampingOmega > 0
          ? options.dampingOmega
          : typeof options.dampingFactor === "number" && options.dampingFactor > 0
            ? clamp(options.dampingFactor * 90.0, 2.5, 24.0)
            : 7.2;
    this.omega = defaultOmega;
    this.settleEpsilon = options.settleEpsilon ?? 1e-4;

    this.orbitSpeed = options.orbitSpeed ?? 0.0065;
    this.panSpeed = options.panSpeed ?? 0.0016;
    this.zoomSpeed = options.zoomSpeed ?? 0.0012;

    // SWB6-082 multi-touch pinch & two-finger pan speeds
    this.pinchZoomSpeed = options.pinchZoomSpeed ?? 1.0;
    this.touchPanSpeed = options.touchPanSpeed ?? this.panSpeed;

    // SWB6-083 keyboard navigation & guarded pointer lock options
    this.enableKeyboard = options.enableKeyboard ?? true;
    this.keyboardOrbitSpeed = options.keyboardOrbitSpeed ?? 1.6;
    this.keyboardPanSpeed = options.keyboardPanSpeed ?? 0.65;
    this.keyboardZoomSpeed = options.keyboardZoomSpeed ?? 1.2;
    this.keyBindings = { ...DEFAULT_KEY_BINDINGS, ...(options.keyBindings || {}) };
    this.enablePointerLock = options.enablePointerLock ?? false;
    this.pointerLockSpeed = options.pointerLockSpeed ?? this.orbitSpeed;
    this.requireFocus = options.requireFocus ?? true;

    this.up = Array.isArray(options.up)
      ? [options.up[0] ?? 0, options.up[1] ?? 1, options.up[2] ?? 0]
      : [0, 1, 0];
    this.near = options.near ?? 0.1;
    this.far = options.far ?? 120.0;

    // Smoothed live state
    this.yaw = clamp(initYaw ?? 0.55, this.minYaw, this.maxYaw);
    this.pitch = clamp(initPitch ?? 0.36, this.minPitch, this.maxPitch);
    this.distance = clamp(initDist ?? 6.2, this.minDistance, this.maxDistance);
    this.target = [initTarget[0], initTarget[1], initTarget[2]];
    this.fovY = options.fovY ?? (42 * Math.PI) / 180;

    // Desired target state
    this.targetYaw = this.yaw;
    this.targetPitch = this.pitch;
    this.targetDistance = this.distance;
    this.targetFocus = [initTarget[0], initTarget[1], initTarget[2]];
    this.targetFovY = this.fovY;

    // Spring velocities
    this.velYaw = 0;
    this.velPitch = 0;
    this.velDistance = 0;
    this.velTarget = [0, 0, 0];
    this.velFovY = 0;

    // Optional eased focus transition state
    this._focusTween = null;

    // Cached Cartesian position
    this.position = positionFromSpherical(
      this.target,
      this.yaw,
      this.pitch,
      this.distance,
      [0, 0, 0],
    );
    this.isSettled = true;

    // Optional DOM bindings
    this._attachedEl = null;
    this._attachedDoc = null;
    this._attachedWin = null;
    this._boundHandlers = null;
    this._dragState = null;

    // SWB6-082 multi-pointer tracking
    this._activePointers = new Map();
    this._capturedPointerIds = new Set();
    this._pinchState = null;

    // SWB6-083 keyboard + pointer-lock state
    this._heldKeys = new Set();
    this._hasFocus = false;
    this._pointerLockEpoch = 0;
    this._isPointerLocked = false;
    this._pointerLockStatus = {
      type: "pointerlockstatus",
      state: "unlocked",
      code: null,
      epoch: 0,
      locked: false,
      reason: null,
    };
    this._pointerLockListeners = new Set();
    if (typeof options.onPointerLockStatus === "function") {
      this._pointerLockListeners.add(options.onPointerLockStatus);
    }
  }

  _clampYaw(yaw) {
    if (Number.isFinite(this.minYaw) || Number.isFinite(this.maxYaw)) {
      return clamp(yaw, this.minYaw, this.maxYaw);
    }
    return yaw;
  }

  orbit(deltaYaw, deltaPitch) {
    this._focusTween = null;
    this.targetYaw = this._clampYaw(this.targetYaw + (deltaYaw || 0));
    this.targetPitch = clamp(
      this.targetPitch + (deltaPitch || 0),
      this.minPitch,
      this.maxPitch,
    );
    this.isSettled = false;
  }

  pan(deltaRight, deltaUp) {
    this._focusTween = null;
    const dx = deltaRight || 0;
    const dy = deltaUp || 0;
    if (dx === 0 && dy === 0) return;

    // Camera basis in world space derived from current smoothed orientation
    const cosY = Math.cos(this.yaw);
    const sinY = Math.sin(this.yaw);
    const cosP = Math.cos(this.pitch);
    const sinP = Math.sin(this.pitch);

    // Right vector = normalize(cross(forward, up)) -> (cosY, 0, -sinY)
    const rx = cosY;
    const ry = 0.0;
    const rz = -sinY;

    // Camera local up vector = cross(right, forward)
    const ux = -sinP * sinY;
    const uy = cosP;
    const uz = -sinP * cosY;

    const scale = this.targetDistance;
    this.targetFocus[0] += (rx * dx + ux * dy) * scale;
    this.targetFocus[1] += (ry * dx + uy * dy) * scale;
    this.targetFocus[2] += (rz * dx + uz * dy) * scale;
    this.isSettled = false;
  }

  panHorizontal(deltaForward) {
    this._focusTween = null;
    const df = deltaForward || 0;
    if (df === 0) return;
    const sinY = Math.sin(this.yaw);
    const cosY = Math.cos(this.yaw);
    const scale = this.targetDistance;
    // Horizontal forward direction from camera toward target: (-sinY, 0, -cosY)
    this.targetFocus[0] += -sinY * df * scale;
    this.targetFocus[2] += -cosY * df * scale;
    this.isSettled = false;
  }

  // Exponential zoom: deltaLogZoom > 0 zooms out, < 0 zooms in.
  dolly(deltaLogZoom) {
    this._focusTween = null;
    if (!deltaLogZoom) return;
    this.targetDistance = clamp(
      this.targetDistance * Math.exp(deltaLogZoom),
      this.minDistance,
      this.maxDistance,
    );
    this.isSettled = false;
  }

  zoomByFactor(factor) {
    if (!(factor > 0)) return;
    this.dolly(Math.log(factor));
  }

  setTarget(targetOrPose, options = {}) {
    if (Array.isArray(targetOrPose)) {
      this.setTargetPose({ ...options, target: targetOrPose });
    } else if (typeof targetOrPose === "number") {
      const y = typeof options === "number" ? options : 0;
      const z = arguments.length >= 3 && typeof arguments[2] === "number" ? arguments[2] : 0;
      this.setTargetPose({ target: [targetOrPose, y, z] });
    } else if (targetOrPose && typeof targetOrPose === "object") {
      this.setTargetPose(targetOrPose);
    }
  }

  setTargetPose(pose = {}) {
    if (!pose) return;
    const nextFocus = Array.isArray(pose.target)
      ? [
          pose.target[0] ?? this.targetFocus[0],
          pose.target[1] ?? this.targetFocus[1],
          pose.target[2] ?? this.targetFocus[2],
        ]
      : [this.targetFocus[0], this.targetFocus[1], this.targetFocus[2]];

    let nextYaw = pose.yaw;
    let nextPitch = pose.pitch;
    let nextDist = pose.distance;

    if (
      Array.isArray(pose.position) &&
      (nextYaw === undefined || nextPitch === undefined || nextDist === undefined)
    ) {
      const sph = sphericalFromPosition(pose.position, nextFocus);
      if (nextYaw === undefined) nextYaw = sph.yaw;
      if (nextPitch === undefined) nextPitch = sph.pitch;
      if (nextDist === undefined) nextDist = sph.distance;
    }

    const yawBounded = Number.isFinite(this.minYaw) || Number.isFinite(this.maxYaw);
    const goalYaw =
      nextYaw !== undefined
        ? yawBounded
          ? this._clampYaw(nextYaw)
          : shortestYawTarget(this.yaw, nextYaw)
        : this.targetYaw;
    const goalPitch =
      nextPitch !== undefined
        ? clamp(nextPitch, this.minPitch, this.maxPitch)
        : this.targetPitch;
    const goalDist =
      nextDist !== undefined
        ? clamp(nextDist, this.minDistance, this.maxDistance)
        : this.targetDistance;
    const goalFovY = pose.fovY !== undefined ? pose.fovY : this.targetFovY;

    if (pose.immediate) {
      this._focusTween = null;
      this.targetYaw = goalYaw;
      this.targetPitch = goalPitch;
      this.targetDistance = goalDist;
      this.targetFocus = nextFocus;
      this.targetFovY = goalFovY;
      this.snap();
      return;
    }

    const duration = typeof pose.duration === "number" && pose.duration > 0 ? pose.duration : 0;
    if (duration > 0) {
      this._focusTween = {
        elapsed: 0,
        duration,
        fromYaw: this.targetYaw,
        fromPitch: this.targetPitch,
        fromDistance: this.targetDistance,
        fromFocus: [this.targetFocus[0], this.targetFocus[1], this.targetFocus[2]],
        fromFovY: this.targetFovY,
        toYaw: goalYaw,
        toPitch: goalPitch,
        toDistance: goalDist,
        toFocus: nextFocus,
        toFovY: goalFovY,
      };
    } else {
      this._focusTween = null;
      this.targetYaw = goalYaw;
      this.targetPitch = goalPitch;
      this.targetDistance = goalDist;
      this.targetFocus = nextFocus;
      this.targetFovY = goalFovY;
    }
    this.isSettled = false;
  }

  snap() {
    if (this._focusTween) {
      this.targetYaw = this._clampYaw(this._focusTween.toYaw);
      this.targetPitch = this._focusTween.toPitch;
      this.targetDistance = this._focusTween.toDistance;
      this.targetFocus = [
        this._focusTween.toFocus[0],
        this._focusTween.toFocus[1],
        this._focusTween.toFocus[2],
      ];
      this.targetFovY = this._focusTween.toFovY;
      this._focusTween = null;
    }
    this.yaw = this._clampYaw(this.targetYaw);
    this.pitch = clamp(this.targetPitch, this.minPitch, this.maxPitch);
    this.distance = clamp(this.targetDistance, this.minDistance, this.maxDistance);
    this.target[0] = this.targetFocus[0];
    this.target[1] = this.targetFocus[1];
    this.target[2] = this.targetFocus[2];
    this.fovY = this.targetFovY;

    this.velYaw = 0;
    this.velPitch = 0;
    this.velDistance = 0;
    this.velTarget[0] = 0;
    this.velTarget[1] = 0;
    this.velTarget[2] = 0;
    this.velFovY = 0;

    positionFromSpherical(this.target, this.yaw, this.pitch, this.distance, this.position);
    this.isSettled = true;
    return this.getState();
  }

  _applyKeyboardStep(dt) {
    if (!this.enableKeyboard || this._heldKeys.size === 0) return;

    let orbitYaw = 0;
    let orbitPitch = 0;
    let panRight = 0;
    let panUp = 0;
    let panForward = 0;
    let dollyDelta = 0;

    for (const code of this._heldKeys) {
      const action = this.keyBindings[code];
      if (!action) continue;
      switch (action) {
        case "orbitLeft":
          orbitYaw += this.keyboardOrbitSpeed * dt;
          break;
        case "orbitRight":
          orbitYaw -= this.keyboardOrbitSpeed * dt;
          break;
        case "orbitUp":
          orbitPitch += this.keyboardOrbitSpeed * dt;
          break;
        case "orbitDown":
          orbitPitch -= this.keyboardOrbitSpeed * dt;
          break;
        case "panLeft":
          panRight -= this.keyboardPanSpeed * dt;
          break;
        case "panRight":
          panRight += this.keyboardPanSpeed * dt;
          break;
        case "panUp":
          panUp += this.keyboardPanSpeed * dt;
          break;
        case "panDown":
          panUp -= this.keyboardPanSpeed * dt;
          break;
        case "panForward":
          panForward += this.keyboardPanSpeed * dt;
          break;
        case "panBackward":
          panForward -= this.keyboardPanSpeed * dt;
          break;
        case "zoomIn":
          dollyDelta -= this.keyboardZoomSpeed * dt;
          break;
        case "zoomOut":
          dollyDelta += this.keyboardZoomSpeed * dt;
          break;
        default:
          break;
      }
    }

    if (orbitYaw !== 0 || orbitPitch !== 0) this.orbit(orbitYaw, orbitPitch);
    if (panRight !== 0 || panUp !== 0) this.pan(panRight, panUp);
    if (panForward !== 0) this.panHorizontal(panForward);
    if (dollyDelta !== 0) this.dolly(dollyDelta);
  }

  update(dt = 1 / 60) {
    const rawDt = Number.isFinite(dt) && dt > 0 ? dt : 0;
    const clampedDt = Math.min(rawDt, 0.25);

    if (clampedDt > 0) {
      if (this._heldKeys.size > 0) {
        this._applyKeyboardStep(clampedDt);
      }

      if (this._focusTween) {
        const tw = this._focusTween;
        tw.elapsed += clampedDt;
        const u = easeInOutCubic(tw.elapsed / tw.duration);
        this.targetYaw = this._clampYaw(tw.fromYaw + (tw.toYaw - tw.fromYaw) * u);
        this.targetPitch = tw.fromPitch + (tw.toPitch - tw.fromPitch) * u;
        this.targetDistance = tw.fromDistance + (tw.toDistance - tw.fromDistance) * u;
        this.targetFocus[0] = tw.fromFocus[0] + (tw.toFocus[0] - tw.fromFocus[0]) * u;
        this.targetFocus[1] = tw.fromFocus[1] + (tw.toFocus[1] - tw.fromFocus[1]) * u;
        this.targetFocus[2] = tw.fromFocus[2] + (tw.toFocus[2] - tw.fromFocus[2]) * u;
        this.targetFovY = tw.fromFovY + (tw.toFovY - tw.fromFovY) * u;
        if (tw.elapsed >= tw.duration) {
          this._focusTween = null;
        }
      }

      const w = this.omega;
      [this.yaw, this.velYaw] = stepCriticallyDamped(
        this.yaw,
        this.targetYaw,
        this.velYaw,
        w,
        clampedDt,
      );
      this.yaw = this._clampYaw(this.yaw);

      [this.pitch, this.velPitch] = stepCriticallyDamped(
        this.pitch,
        this.targetPitch,
        this.velPitch,
        w,
        clampedDt,
      );
      this.pitch = clamp(this.pitch, this.minPitch, this.maxPitch);

      // Damp log-distance so dolly zoom stays perceptually uniform across scales.
      const logCur = Math.log(Math.max(this.distance, 1e-4));
      const logTgt = Math.log(Math.max(this.targetDistance, 1e-4));
      const [nextLogD, nextLogV] = stepCriticallyDamped(
        logCur,
        logTgt,
        this.velDistance,
        w,
        clampedDt,
      );
      this.distance = clamp(Math.exp(nextLogD), this.minDistance, this.maxDistance);
      this.velDistance = nextLogV;

      for (let i = 0; i < 3; i += 1) {
        [this.target[i], this.velTarget[i]] = stepCriticallyDamped(
          this.target[i],
          this.targetFocus[i],
          this.velTarget[i],
          w,
          clampedDt,
        );
      }

      [this.fovY, this.velFovY] = stepCriticallyDamped(
        this.fovY,
        this.targetFovY,
        this.velFovY,
        w,
        clampedDt,
      );
    }

    positionFromSpherical(this.target, this.yaw, this.pitch, this.distance, this.position);

    const eps = this.settleEpsilon;
    const err = Math.max(
      Math.abs(this.yaw - this.targetYaw),
      Math.abs(this.pitch - this.targetPitch),
      Math.abs(this.distance - this.targetDistance),
      Math.abs(this.target[0] - this.targetFocus[0]),
      Math.abs(this.target[1] - this.targetFocus[1]),
      Math.abs(this.target[2] - this.targetFocus[2]),
      Math.abs(this.fovY - this.targetFovY),
    );
    const speed = Math.hypot(
      this.velYaw,
      this.velPitch,
      this.velDistance,
      this.velTarget[0],
      this.velTarget[1],
      this.velTarget[2],
    );
    this.isSettled =
      !this._focusTween && this._heldKeys.size === 0 && err < eps && speed < eps;
    return this.getState();
  }

  getState() {
    const speed = Math.hypot(
      this.velYaw,
      this.velPitch,
      this.velDistance,
      this.velTarget[0],
      this.velTarget[1],
      this.velTarget[2],
    );
    return {
      position: [this.position[0], this.position[1], this.position[2]],
      target: [this.target[0], this.target[1], this.target[2]],
      up: [this.up[0], this.up[1], this.up[2]],
      yaw: this.yaw,
      pitch: this.pitch,
      distance: this.distance,
      fovY: this.fovY,
      near: this.near,
      far: this.far,
      velocity: {
        yaw: this.velYaw,
        pitch: this.velPitch,
        distance: this.velDistance,
        target: [this.velTarget[0], this.velTarget[1], this.velTarget[2]],
        speed,
      },
      isSettled: this.isSettled,
    };
  }

  getCamera() {
    return {
      position: [this.position[0], this.position[1], this.position[2]],
      target: [this.target[0], this.target[1], this.target[2]],
      up: [this.up[0], this.up[1], this.up[2]],
      fovY: this.fovY,
      near: this.near,
      far: this.far,
    };
  }

  getInputState() {
    return {
      activePointerIds: Array.from(this._activePointers.keys()),
      capturedPointerIds: Array.from(this._capturedPointerIds.values()),
      isPinching: this._pinchState !== null,
      heldKeys: Array.from(this._heldKeys.values()),
      hasFocus: this._hasFocus,
      isPointerLocked: this._isPointerLocked,
      pointerLockEpoch: this._pointerLockEpoch,
      pointerLockStatus: { ...this._pointerLockStatus },
    };
  }

  getActivePointerIds() {
    return Array.from(this._activePointers.keys());
  }

  getCapturedPointerIds() {
    return Array.from(this._capturedPointerIds.values());
  }

  getHeldKeys() {
    return Array.from(this._heldKeys.values());
  }

  clearHeldKeys() {
    this._heldKeys.clear();
  }

  onPointerLockStatus(listener) {
    if (typeof listener !== "function") return () => {};
    this._pointerLockListeners.add(listener);
    return () => {
      this._pointerLockListeners.delete(listener);
    };
  }

  _emitPointerLockStatus(state, details = {}) {
    const evt = {
      type: "pointerlockstatus",
      state,
      code: details.code || null,
      epoch: details.epoch ?? this._pointerLockEpoch,
      locked: Boolean(details.locked),
      reason: details.reason || null,
    };
    this._pointerLockStatus = evt;
    for (const fn of this._pointerLockListeners) {
      try {
        fn(evt);
      } catch (_) {
        // Isolate user listener errors from controller state transitions.
      }
    }
    return evt;
  }

  applyPointerLockDelta(movementX, movementY) {
    const dx = Number.isFinite(movementX) ? movementX : 0;
    const dy = Number.isFinite(movementY) ? movementY : 0;
    if (dx === 0 && dy === 0) return;
    this.orbit(-dx * this.pointerLockSpeed, dy * this.pointerLockSpeed);
  }

  async requestPointerLock() {
    const epoch = ++this._pointerLockEpoch;
    const el = this._attachedEl;
    if (!el || typeof el.requestPointerLock !== "function") {
      this._isPointerLocked = false;
      const status = this._emitPointerLockStatus("denied", {
        code: "POINTER_LOCK_UNSUPPORTED",
        epoch,
        locked: false,
        reason: "Attached element does not support requestPointerLock",
      });
      return { ok: false, ...status };
    }

    this._emitPointerLockStatus("requested", {
      code: "POINTER_LOCK_REQUESTED",
      epoch,
      locked: false,
    });

    try {
      const maybePromise = el.requestPointerLock();
      if (maybePromise && typeof maybePromise.then === "function") {
        await maybePromise;
      }
      if (epoch !== this._pointerLockEpoch) {
        return {
          ok: false,
          type: "pointerlockstatus",
          state: "stale",
          code: "POINTER_LOCK_EPOCH_STALE",
          epoch,
          locked: this._isPointerLocked,
          reason: "Superseded by newer pointer lock epoch",
        };
      }
      const doc = this._attachedDoc;
      if (doc && doc.pointerLockElement === el) {
        const alreadyEmitted =
          this._isPointerLocked &&
          this._pointerLockStatus.state === "locked" &&
          this._pointerLockStatus.epoch === epoch;
        this._isPointerLocked = true;
        const status = alreadyEmitted
          ? this._pointerLockStatus
          : this._emitPointerLockStatus("locked", {
              code: "POINTER_LOCK_GRANTED",
              epoch,
              locked: true,
            });
        return { ok: true, ...status };
      }
      return { ok: true, ...this._pointerLockStatus };
    } catch (err) {
      if (epoch !== this._pointerLockEpoch) {
        return {
          ok: false,
          type: "pointerlockstatus",
          state: "stale",
          code: "POINTER_LOCK_EPOCH_STALE",
          epoch,
          locked: this._isPointerLocked,
          reason: "Superseded by newer pointer lock epoch",
        };
      }
      this._isPointerLocked = false;
      const status = this._emitPointerLockStatus("denied", {
        code: "POINTER_LOCK_DENIED",
        epoch,
        locked: false,
        reason: err && err.message ? err.message : "Pointer lock request denied",
      });
      return { ok: false, ...status };
    }
  }

  exitPointerLock() {
    const epoch = ++this._pointerLockEpoch;
    const wasLocked = this._isPointerLocked;
    this._isPointerLocked = false;
    const doc = this._attachedDoc;
    if (
      doc &&
      typeof doc.exitPointerLock === "function" &&
      (!this._attachedEl || doc.pointerLockElement === this._attachedEl)
    ) {
      try {
        doc.exitPointerLock();
      } catch (_) {
        // Ignore if document is not currently pointer-locked.
      }
    }
    return this._emitPointerLockStatus("unlocked", {
      code: wasLocked ? "POINTER_LOCK_EXITED" : "POINTER_LOCK_UNLOCKED",
      epoch,
      locked: false,
    });
  }

  _capturePointer(element, pointerId) {
    if (!element || typeof element.setPointerCapture !== "function") return;
    try {
      element.setPointerCapture(pointerId);
      this._capturedPointerIds.add(pointerId);
    } catch (_) {
      // Ignore if synthetic or browser rejects pointer capture.
    }
  }

  _releasePointerCapture(element, pointerId) {
    const hadCapture = this._capturedPointerIds.delete(pointerId);
    if (!element || typeof element.releasePointerCapture !== "function") return;
    try {
      if (
        typeof element.hasPointerCapture !== "function" ||
        element.hasPointerCapture(pointerId) ||
        hadCapture
      ) {
        element.releasePointerCapture(pointerId);
      }
    } catch (_) {
      // Ignore if pointer was already implicitly released.
    }
  }

  _releaseAllPointerCaptures(element) {
    const ids = Array.from(this._capturedPointerIds.values());
    for (let i = 0; i < ids.length; i += 1) {
      this._releasePointerCapture(element, ids[i]);
    }
    this._capturedPointerIds.clear();
  }

  _computePinchMetrics() {
    const iter = this._activePointers.values();
    const p0 = iter.next().value;
    const p1 = iter.next().value;
    if (!p0 || !p1) return null;
    const midX = (p0.clientX + p1.clientX) * 0.5;
    const midY = (p0.clientY + p1.clientY) * 0.5;
    const dist = Math.hypot(p1.clientX - p0.clientX, p1.clientY - p0.clientY);
    return { prevDist: dist, prevMidX: midX, prevMidY: midY };
  }

  _canvasOwnsFocus() {
    if (this._isPointerLocked) return true;
    const el = this._attachedEl;
    const doc = this._attachedDoc;
    const activeEl = doc ? doc.activeElement : null;
    if (isEditableElement(activeEl)) return false;
    if (!this.requireFocus) return true;
    if (this._hasFocus) {
      // Ensure activeElement hasn't moved elsewhere in a real/mock document
      if (!activeEl || activeEl === el) return true;
      if (el && typeof el.contains === "function" && el.contains(activeEl)) return true;
      return false;
    }
    if (el && activeEl === el) return true;
    if (el && activeEl && typeof el.contains === "function" && el.contains(activeEl)) {
      return true;
    }
    return false;
  }

  attach(element, attachOptions = {}) {
    this.detach();
    if (!element || typeof element.addEventListener !== "function") return;

    const doc =
      attachOptions.document ||
      element.ownerDocument ||
      (typeof globalThis !== "undefined" ? globalThis.document : null) ||
      null;
    const win =
      attachOptions.window ||
      (doc && doc.defaultView) ||
      (typeof globalThis !== "undefined" ? globalThis.window : null) ||
      null;

    if (typeof attachOptions.requireFocus === "boolean") {
      this.requireFocus = attachOptions.requireFocus;
    }
    if (typeof attachOptions.onPointerLockStatus === "function") {
      this._pointerLockListeners.add(attachOptions.onPointerLockStatus);
    }

    const onPointerDown = (e) => {
      const isTouchOrPen = e.pointerType === "touch" || e.pointerType === "pen";
      if (!isTouchOrPen && e.button !== 0 && e.button !== 1 && e.button !== 2) return;

      const pid = e.pointerId ?? 0;
      const mode =
        !isTouchOrPen && (e.button === 2 || e.button === 1 || e.shiftKey)
          ? "pan"
          : "orbit";

      if (typeof element.focus === "function") {
        try {
          element.focus({ preventScroll: true });
        } catch (_) {
          // Ignore focus errors in mock/headless environments.
        }
      }
      this._hasFocus = true;

      this._activePointers.set(pid, {
        pointerId: pid,
        pointerType: e.pointerType || "mouse",
        clientX: e.clientX,
        clientY: e.clientY,
        button: e.button ?? 0,
        mode,
      });
      this._capturePointer(element, pid);

      if (this._activePointers.size === 1) {
        this._pinchState = null;
        this._dragState = {
          pointerId: pid,
          mode,
          lastX: e.clientX,
          lastY: e.clientY,
        };
      } else {
        this._dragState = null;
        this._pinchState = this._computePinchMetrics();
      }
    };

    let lastHandledLockEvent = null;
    const onPointerMove = (e) => {
      if (this._isPointerLocked) {
        if (e === lastHandledLockEvent) return;
        lastHandledLockEvent = e;
        this.applyPointerLockDelta(e.movementX || 0, e.movementY || 0);
        return;
      }

      const pid = e.pointerId ?? 0;
      const activePtr = this._activePointers.get(pid);
      if (activePtr) {
        activePtr.clientX = e.clientX;
        activePtr.clientY = e.clientY;
      }

      if (this._activePointers.size >= 2 && activePtr) {
        const nextMetrics = this._computePinchMetrics();
        if (nextMetrics && this._pinchState) {
          const dMidX = nextMetrics.prevMidX - this._pinchState.prevMidX;
          const dMidY = nextMetrics.prevMidY - this._pinchState.prevMidY;
          if (dMidX !== 0 || dMidY !== 0) {
            this.pan(-dMidX * this.touchPanSpeed, dMidY * this.touchPanSpeed);
          }
          if (nextMetrics.prevDist > 1e-4 && this._pinchState.prevDist > 1e-4) {
            const scaleRatio = this._pinchState.prevDist / nextMetrics.prevDist;
            if (Math.abs(scaleRatio - 1.0) > 1e-7) {
              this.dolly(Math.log(scaleRatio) * this.pinchZoomSpeed);
            }
          }
        }
        this._pinchState = nextMetrics;
        return;
      }

      if (!this._dragState || pid !== this._dragState.pointerId) return;
      const dx = e.clientX - this._dragState.lastX;
      const dy = e.clientY - this._dragState.lastY;
      this._dragState.lastX = e.clientX;
      this._dragState.lastY = e.clientY;
      if (this._dragState.mode === "pan") {
        this.pan(-dx * this.panSpeed, dy * this.panSpeed);
      } else {
        this.orbit(-dx * this.orbitSpeed, dy * this.orbitSpeed);
      }
    };

    const onPointerEnd = (e) => {
      const pid = e.pointerId ?? 0;
      this._releasePointerCapture(element, pid);
      const existed = this._activePointers.delete(pid);

      if (!existed && (!this._dragState || pid !== this._dragState.pointerId)) {
        return;
      }

      if (this._activePointers.size >= 2) {
        // Re-anchor multi-touch pinch cleanly to remaining active pointers.
        this._pinchState = this._computePinchMetrics();
        this._dragState = null;
      } else if (this._activePointers.size === 1) {
        // Re-anchor remaining single pointer at its CURRENT coordinates (zero camera jump).
        this._pinchState = null;
        const remaining = this._activePointers.values().next().value;
        this._dragState = {
          pointerId: remaining.pointerId,
          mode: remaining.mode,
          lastX: remaining.clientX,
          lastY: remaining.clientY,
        };
      } else {
        this._pinchState = null;
        this._dragState = null;
      }
    };

    const onWheel = (e) => {
      if (typeof e.preventDefault === "function") e.preventDefault();
      this.dolly(e.deltaY * this.zoomSpeed);
    };

    const onContextMenu = (e) => {
      if (typeof e.preventDefault === "function") e.preventDefault();
    };

    const onFocus = () => {
      this._hasFocus = true;
    };

    const onElementBlur = () => {
      this._hasFocus = false;
      this.clearHeldKeys();
    };

    const onWindowBlur = () => {
      this._hasFocus = false;
      this.clearHeldKeys();
      this._releaseAllPointerCaptures(element);
      this._activePointers.clear();
      this._pinchState = null;
      this._dragState = null;
    };

    const onVisibilityChange = () => {
      if (doc && doc.hidden) {
        this.clearHeldKeys();
      }
    };

    const onKeyDown = (e) => {
      if (!this.enableKeyboard) return;
      const activeEl = doc ? doc.activeElement : null;
      // SWB6-083: Never capture keystrokes when focus/target is an editable text field.
      if (isEditableElement(activeEl) || isEditableElement(e.target)) {
        return;
      }
      if (!this._canvasOwnsFocus()) return;

      const code = resolveKeyCode(e);
      if (!code || !this.keyBindings[code]) return;
      if (typeof e.preventDefault === "function") e.preventDefault();
      this._heldKeys.add(code);
      this.isSettled = false;
    };

    const onKeyUp = (e) => {
      const code = resolveKeyCode(e);
      if (code) {
        this._heldKeys.delete(code);
      }
    };

    const onPointerLockChange = () => {
      const locked = Boolean(doc && doc.pointerLockElement === element);
      if (locked) {
        this._isPointerLocked = true;
        this._hasFocus = true;
        this._emitPointerLockStatus("locked", {
          code: "POINTER_LOCK_GRANTED",
          epoch: this._pointerLockEpoch,
          locked: true,
        });
      } else if (this._isPointerLocked || this._pointerLockStatus.state === "requested") {
        this._isPointerLocked = false;
        this._emitPointerLockStatus("unlocked", {
          code: "POINTER_LOCK_EXITED",
          epoch: this._pointerLockEpoch,
          locked: false,
        });
      }
    };

    const onPointerLockError = () => {
      this._isPointerLocked = false;
      this._emitPointerLockStatus("denied", {
        code: "POINTER_LOCK_DENIED",
        epoch: this._pointerLockEpoch,
        locked: false,
        reason: "pointerlockerror event dispatched",
      });
    };

    const onDocPointerMove = (e) => {
      if (!this._isPointerLocked) return;
      onPointerMove(e);
    };

    element.addEventListener("pointerdown", onPointerDown);
    element.addEventListener("pointermove", onPointerMove);
    element.addEventListener("pointerup", onPointerEnd);
    element.addEventListener("pointercancel", onPointerEnd);
    element.addEventListener("lostpointercapture", onPointerEnd);
    element.addEventListener("wheel", onWheel, { passive: false });
    element.addEventListener("contextmenu", onContextMenu);
    element.addEventListener("focus", onFocus);
    element.addEventListener("blur", onElementBlur);
    element.addEventListener("keydown", onKeyDown);
    element.addEventListener("keyup", onKeyUp);

    if (win && typeof win.addEventListener === "function") {
      win.addEventListener("blur", onWindowBlur);
      win.addEventListener("keydown", onKeyDown);
      win.addEventListener("keyup", onKeyUp);
    }
    if (doc && typeof doc.addEventListener === "function") {
      doc.addEventListener("pointerlockchange", onPointerLockChange);
      doc.addEventListener("pointerlockerror", onPointerLockError);
      doc.addEventListener("pointermove", onDocPointerMove);
      doc.addEventListener("visibilitychange", onVisibilityChange);
    }

    this._attachedEl = element;
    this._attachedDoc = doc;
    this._attachedWin = win;
    this._boundHandlers = {
      onPointerDown,
      onPointerMove,
      onPointerEnd,
      onWheel,
      onContextMenu,
      onFocus,
      onElementBlur,
      onWindowBlur,
      onVisibilityChange,
      onKeyDown,
      onKeyUp,
      onPointerLockChange,
      onPointerLockError,
      onDocPointerMove,
    };
  }

  detach() {
    if (!this._attachedEl || !this._boundHandlers) return;
    const el = this._attachedEl;
    const doc = this._attachedDoc;
    const win = this._attachedWin;
    const h = this._boundHandlers;

    this._releaseAllPointerCaptures(el);
    if (this._isPointerLocked) {
      this.exitPointerLock();
    }
    this.clearHeldKeys();

    el.removeEventListener("pointerdown", h.onPointerDown);
    el.removeEventListener("pointermove", h.onPointerMove);
    el.removeEventListener("pointerup", h.onPointerEnd);
    el.removeEventListener("pointercancel", h.onPointerEnd);
    el.removeEventListener("lostpointercapture", h.onPointerEnd);
    el.removeEventListener("wheel", h.onWheel);
    el.removeEventListener("contextmenu", h.onContextMenu);
    el.removeEventListener("focus", h.onFocus);
    el.removeEventListener("blur", h.onElementBlur);
    el.removeEventListener("keydown", h.onKeyDown);
    el.removeEventListener("keyup", h.onKeyUp);

    if (win && typeof win.removeEventListener === "function") {
      win.removeEventListener("blur", h.onWindowBlur);
      win.removeEventListener("keydown", h.onKeyDown);
      win.removeEventListener("keyup", h.onKeyUp);
    }
    if (doc && typeof doc.removeEventListener === "function") {
      doc.removeEventListener("pointerlockchange", h.onPointerLockChange);
      doc.removeEventListener("pointerlockerror", h.onPointerLockError);
      doc.removeEventListener("pointermove", h.onDocPointerMove);
      doc.removeEventListener("visibilitychange", h.onVisibilityChange);
    }

    this._attachedEl = null;
    this._attachedDoc = null;
    this._attachedWin = null;
    this._boundHandlers = null;
    this._dragState = null;
    this._activePointers.clear();
    this._pinchState = null;
    this._hasFocus = false;
  }
}
