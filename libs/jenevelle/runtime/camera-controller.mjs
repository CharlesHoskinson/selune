// Critically damped orbit camera controller with smooth pan, exponential dolly zoom,
// eased focus transitions, and instant deterministic snap() for JenevelleRuntime.
// Zero DOM requirement for headless/test use; optional attach(element)/detach() pointer bindings.

const TWO_PI = Math.PI * 2.0;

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

    this.up = Array.isArray(options.up)
      ? [options.up[0] ?? 0, options.up[1] ?? 1, options.up[2] ?? 0]
      : [0, 1, 0];
    this.near = options.near ?? 0.1;
    this.far = options.far ?? 120.0;

    // Smoothed live state
    this.yaw = initYaw ?? 0.55;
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
    this._boundHandlers = null;
    this._dragState = null;
  }

  orbit(deltaYaw, deltaPitch) {
    this._focusTween = null;
    this.targetYaw += deltaYaw || 0;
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

    const goalYaw =
      nextYaw !== undefined ? shortestYawTarget(this.yaw, nextYaw) : this.targetYaw;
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
      this.targetYaw = this._focusTween.toYaw;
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
    this.yaw = this.targetYaw;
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

  update(dt = 1 / 60) {
    const rawDt = Number.isFinite(dt) && dt > 0 ? dt : 0;
    const clampedDt = Math.min(rawDt, 0.25);

    if (clampedDt > 0) {
      if (this._focusTween) {
        const tw = this._focusTween;
        tw.elapsed += clampedDt;
        const u = easeInOutCubic(tw.elapsed / tw.duration);
        this.targetYaw = tw.fromYaw + (tw.toYaw - tw.fromYaw) * u;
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
    this.isSettled = !this._focusTween && err < eps && speed < eps;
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

  attach(element) {
    this.detach();
    if (!element || typeof element.addEventListener !== "function") return;
    const onPointerDown = (e) => {
      if (e.button !== 0 && e.button !== 1 && e.button !== 2) return;
      this._dragState = {
        pointerId: e.pointerId,
        mode: e.button === 2 || e.button === 1 || e.shiftKey ? "pan" : "orbit",
        lastX: e.clientX,
        lastY: e.clientY,
      };
      if (typeof element.setPointerCapture === "function") {
        try {
          element.setPointerCapture(e.pointerId);
        } catch (_) {
          // Ignore if capture is rejected.
        }
      }
    };
    const onPointerMove = (e) => {
      if (!this._dragState || e.pointerId !== this._dragState.pointerId) return;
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
    const onPointerUp = (e) => {
      if (!this._dragState || e.pointerId !== this._dragState.pointerId) return;
      this._dragState = null;
    };
    const onWheel = (e) => {
      if (typeof e.preventDefault === "function") e.preventDefault();
      this.dolly(e.deltaY * this.zoomSpeed);
    };
    const onContextMenu = (e) => {
      if (typeof e.preventDefault === "function") e.preventDefault();
    };

    element.addEventListener("pointerdown", onPointerDown);
    element.addEventListener("pointermove", onPointerMove);
    element.addEventListener("pointerup", onPointerUp);
    element.addEventListener("pointercancel", onPointerUp);
    element.addEventListener("wheel", onWheel, { passive: false });
    element.addEventListener("contextmenu", onContextMenu);

    this._attachedEl = element;
    this._boundHandlers = {
      onPointerDown,
      onPointerMove,
      onPointerUp,
      onWheel,
      onContextMenu,
    };
  }

  detach() {
    if (!this._attachedEl || !this._boundHandlers) return;
    const el = this._attachedEl;
    const h = this._boundHandlers;
    el.removeEventListener("pointerdown", h.onPointerDown);
    el.removeEventListener("pointermove", h.onPointerMove);
    el.removeEventListener("pointerup", h.onPointerUp);
    el.removeEventListener("pointercancel", h.onPointerUp);
    el.removeEventListener("wheel", h.onWheel);
    el.removeEventListener("contextmenu", h.onContextMenu);
    this._attachedEl = null;
    this._boundHandlers = null;
    this._dragState = null;
  }
}
