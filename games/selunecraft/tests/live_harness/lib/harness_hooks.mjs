/**
 * Harness-only CDP init script (`games/selunecraft/tests/live_harness/lib/harness_hooks.mjs`).
 *
 * NEVER copied into `web/` or `site/` and NEVER loaded by production routes (`SOL-R1-07`, `Fable R-6`).
 * Injected solely via CDP `Page.addScriptToEvaluateOnNewDocument` when a harness test explicitly
 * passes `{ installHarnessHooks: true }` to `browser.openPage(...)`.
 *
 * Wraps only standard Web APIs (`AudioContext`, `HTMLMediaElement.prototype.play`,
 * `HTMLCanvasElement.prototype.requestPointerLock`, `document.pointerLockElement`,
 * `pointermove` listeners) so every fault scenario (`F4`, `F5`, `F6c`, `F7`, `F9`)
 * exercises the unmodified production code paths end-to-end.
 */

export const HARNESS_HOOKS_INIT_SCRIPT = `(() => {
  if (window.__SC_HARNESS_HOOKS_INSTALLED__) return;
  window.__SC_HARNESS_HOOKS_INSTALLED__ = true;

  const nowMs = () => (typeof performance !== "undefined" && performance.now ? performance.now() : Date.now());
  const clamp = (v, lo, hi) => (Number.isFinite(v) ? Math.max(lo, Math.min(hi, v)) : lo);

  // =========================================================================
  // 1. AudioContext & DynamicsCompressorNode capture (for sync pulses + F5 fixture)
  // =========================================================================
  let capturedCtx = null;
  let capturedCompressor = null;
  const syncPulseLog = [];
  let syncPulseSeq = 0;

  const OrigAudioCtx = window.AudioContext || window.webkitAudioContext;
  if (typeof OrigAudioCtx === "function") {
    const origCreateComp = OrigAudioCtx.prototype.createDynamicsCompressor;
    if (typeof origCreateComp === "function") {
      OrigAudioCtx.prototype.createDynamicsCompressor = function (...args) {
        const node = origCreateComp.apply(this, args);
        if (this === capturedCtx || !capturedCompressor) {
          capturedCtx = this;
          capturedCompressor = node;
        }
        return node;
      };
    }
    const WrappedAudioCtx = function (...args) {
      const ctx = new OrigAudioCtx(...args);
      capturedCtx = ctx;
      capturedCompressor = null;
      return ctx;
    };
    WrappedAudioCtx.prototype = OrigAudioCtx.prototype;
    Object.setPrototypeOf(WrappedAudioCtx, OrigAudioCtx);
    window.AudioContext = WrappedAudioCtx;
    if ("webkitAudioContext" in window) window.webkitAudioContext = WrappedAudioCtx;
  }

  // =========================================================================
  // 2. HTMLMediaElement.prototype.play wrapper (F4 NotAllowedError + F6c delayed play)
  // =========================================================================
  let faultDeckPlayErrorOnce = null;
  let holdNextDeckPlayState = null;
  let activeHeldDeckPlay = null;
  const origMediaPlay = HTMLMediaElement.prototype.play;
  if (typeof origMediaPlay === "function") {
    HTMLMediaElement.prototype.play = function (...args) {
      if (faultDeckPlayErrorOnce) {
        const err = faultDeckPlayErrorOnce;
        faultDeckPlayErrorOnce = null;
        return Promise.reject(err);
      }
      if (holdNextDeckPlayState && (!holdNextDeckPlayState.matchSrc || String(this.src || "").includes(holdNextDeckPlayState.matchSrc))) {
        const st = holdNextDeckPlayState;
        holdNextDeckPlayState = null;
        activeHeldDeckPlay = st;
        return new Promise((resolve, reject) => {
          st.el = this;
          st.release = () => {
            try {
              const p = origMediaPlay.apply(this, args);
              if (p && typeof p.then === "function") p.then(resolve, reject);
              else resolve();
            } catch (e) {
              reject(e);
            }
          };
          st.rejectWith = (e) => reject(e);
        });
      }
      return origMediaPlay.apply(this, args);
    };
  }

  // =========================================================================
  // 3. Pointer Lock Web API wrapper (F7a/b/c/d/e/f: real production handlers!)
  // =========================================================================
  const pointerLockFaultQueue = [];
  let mockPointerLockEl = null;
  let mockPointerLockActive = false;

  const docProto = Document.prototype;
  const origPlDesc =
    Object.getOwnPropertyDescriptor(docProto, "pointerLockElement") ||
    Object.getOwnPropertyDescriptor(document, "pointerLockElement");

  try {
    Object.defineProperty(document, "pointerLockElement", {
      configurable: true,
      get() {
        if (mockPointerLockActive) return mockPointerLockEl;
        return origPlDesc?.get ? origPlDesc.get.call(document) : null;
      },
    });
  } catch {}

  const origExitPointerLock = document.exitPointerLock?.bind(document);
  document.exitPointerLock = function () {
    if (mockPointerLockActive) {
      const wasLocked = mockPointerLockEl !== null;
      mockPointerLockEl = null;
      mockPointerLockActive = false;
      if (wasLocked) {
        queueMicrotask(() => document.dispatchEvent(new Event("pointerlockchange")));
      }
      return;
    }
    if (origExitPointerLock) return origExitPointerLock();
  };

  let mockHasFocusOverride = null;
  const origHasFocus = document.hasFocus?.bind(document);
  document.hasFocus = function () {
    if (typeof mockHasFocusOverride === "boolean") return mockHasFocusOverride;
    return origHasFocus ? origHasFocus() : true;
  };

  const origReqLock = Element.prototype.requestPointerLock;
  Element.prototype.requestPointerLock = function (...args) {
    if (pointerLockFaultQueue.length > 0) {
      const spec = pointerLockFaultQueue.shift();
      const canvas = this;
      if (spec.kind === "raw_not_supported") {
        return Promise.reject(new DOMException("unadjustedMovement not supported (harness)", "NotSupportedError"));
      }
      if (spec.kind === "denied") {
        return Promise.reject(new DOMException("Pointer lock denied (harness)", "SecurityError"));
      }
      if (spec.kind === "timeout") {
        if (Number.isFinite(spec.timeoutMs) && spec.timeoutMs > 0) {
          return new Promise((_, reject) => {
            setTimeout(() => {
              reject(new DOMException("Pointer lock timed out (harness)", "AbortError"));
            }, spec.timeoutMs);
          });
        }
        return new Promise(() => {}); // never settles -> exercises production LOCK_TIMEOUT_MS
      }
      if (spec.kind === "void_timeout") {
        // Non-Promise void-return API (Firefox/Safari legacy contract): returns undefined and never fires change until triggered!
        return undefined;
      }
      if (spec.kind === "acquire_and_grace") {
        // Acquire lock AND synchronously run 16 zeros -> 1st nonzero -> warp -> valid immediately
        // after pointerlockchange so no stray click pointermove can consume firstNonzeroGuardPending first!
        mockPointerLockActive = true;
        mockPointerLockEl = canvas;
        Promise.resolve().then(() => {
          document.dispatchEvent(new Event("pointerlockchange"));
          const snap0 = window.__selunecraftInputDebug?.();
          if (!snap0 || !snap0.effectiveLocked) {
            window.__SC_GRACE_RESULT__ = { supported: true, passed: false, reason: "lock_not_armed_before_grace_check" };
            return;
          }
          const yaw0 = snap0.targetYaw;
          const rect = document.getElementById("btn-lock-mouse")?.getBoundingClientRect() || canvas.getBoundingClientRect();
          const cx = Number.isFinite(spec.clientX) ? spec.clientX : Math.round(rect.left + rect.width / 2);
          const cy = Number.isFinite(spec.clientY) ? spec.clientY : Math.round(rect.top + rect.height / 2);
          let zerosNoYaw = true;
          for (let i = 0; i < 16; i++) {
            const ev = new PointerEvent("pointermove", { pointerId: 1, bubbles: true, clientX: cx, clientY: cy });
            Object.defineProperty(ev, "movementX", { value: 0 });
            Object.defineProperty(ev, "movementY", { value: 0 });
            window.dispatchEvent(ev);
            const cur = window.__selunecraftInputDebug();
            if (!cur.effectiveLocked || Math.abs(cur.targetYaw - yaw0) > 1e-6) zerosNoYaw = false;
          }
          const evFirst = new PointerEvent("pointermove", { pointerId: 1, bubbles: true, clientX: cx, clientY: cy });
          Object.defineProperty(evFirst, "movementX", { value: 40 });
          Object.defineProperty(evFirst, "movementY", { value: 10 });
          window.dispatchEvent(evFirst);
          const afterFirst = window.__selunecraftInputDebug();
          const firstNonzeroDropped = afterFirst.effectiveLocked && Math.abs(afterFirst.targetYaw - yaw0) < 1e-6;

          const evWarp = new PointerEvent("pointermove", { pointerId: 1, bubbles: true, clientX: cx, clientY: cy });
          Object.defineProperty(evWarp, "movementX", { value: 900 });
          Object.defineProperty(evWarp, "movementY", { value: 0 });
          window.dispatchEvent(evWarp);
          const afterWarp = window.__selunecraftInputDebug();
          const warpRejected = afterWarp.effectiveLocked && Math.abs(afterWarp.targetYaw - afterFirst.targetYaw) < 1e-6;

          const evValid = new PointerEvent("pointermove", { pointerId: 1, bubbles: true, clientX: cx, clientY: cy });
          Object.defineProperty(evValid, "movementX", { value: 48 });
          Object.defineProperty(evValid, "movementY", { value: -12 });
          window.dispatchEvent(evValid);
          const afterValid = window.__selunecraftInputDebug();
          const validAccepted = Math.abs(afterValid.targetYaw - afterWarp.targetYaw) > 1e-4;

          mockPointerLockEl = null;
          mockPointerLockActive = false;
          document.dispatchEvent(new Event("pointerlockchange"));
          window.__SC_GRACE_RESULT__ = {
            supported: true,
            passed: Boolean(zerosNoYaw && firstNonzeroDropped && warpRejected && validAccepted),
            zerosNoYaw,
            firstNonzeroDropped,
            warpRejected,
            validAccepted,
          };
        });
        return Promise.resolve();
      }
      if (spec.kind === "acquire") {
        mockPointerLockActive = true;
        mockPointerLockEl = canvas;
        Promise.resolve().then(() => {
          document.dispatchEvent(new Event("pointerlockchange"));
        });
        return Promise.resolve();
      }
      if (spec.kind === "confirmed_drop") {
        mockPointerLockActive = true;
        mockPointerLockEl = canvas;
        Promise.resolve().then(() => {
          document.dispatchEvent(new Event("pointerlockchange"));
          setTimeout(() => {
            mockPointerLockEl = null;
            mockPointerLockActive = false;
            document.dispatchEvent(new Event("pointerlockchange"));
          }, 40);
        });
        return Promise.resolve();
      }
    }
    return origReqLock ? origReqLock.apply(this, args) : undefined;
  };

  // Simulate native Escape pointer-lock exit when mocked lock is active (headless CI F7c)
  window.addEventListener("keydown", (ev) => {
    if (ev.code === "Escape" && mockPointerLockActive && mockPointerLockEl) {
      mockPointerLockEl = null;
      mockPointerLockActive = false;
      document.dispatchEvent(new Event("pointerlockchange"));
    }
  }, true);

  // =========================================================================
  // 4. pointermove delivery stall interceptor (F9a: exercises real updateStallMonitor!)
  // =========================================================================
  let pointerDeliveryStalled = false;
  const origAddEv = EventTarget.prototype.addEventListener;
  EventTarget.prototype.addEventListener = function (type, listener, options) {
    if (type === "pointermove" && typeof listener === "function") {
      const wrapped = function (ev) {
        if (pointerDeliveryStalled) return;
        return listener.call(this, ev);
      };
      return origAddEv.call(this, type, wrapped, options);
    }
    return origAddEv.call(this, type, listener, options);
  };

  // =========================================================================
  // 5. F5 Isolated Routed Zero-RMS Regression Fixture (harness-only; NEVER in production!)
  //    Uses real AudioContext.currentTime + real AnalyserNode + compiled mc_audio_probe_step!
  // =========================================================================
  let activeF5 = null;
  const teardownF5 = () => {
    if (!activeF5) return;
    if (activeF5.timer) { clearInterval(activeF5.timer); activeF5.timer = null; }
    try { activeF5.osc?.stop(); activeF5.osc?.disconnect(); } catch {}
    try { activeF5.gain?.disconnect(); activeF5.analyser?.disconnect(); } catch {}
    activeF5.active = false;
    activeF5 = null;
  };

  async function injectRoutedZeroFixture(opts = {}) {
    if (opts === false || opts?.stop) {
      teardownF5();
      return { active: false };
    }
    teardownF5();
    const ctx = capturedCtx || new (window.AudioContext || window.webkitAudioContext)();
    capturedCtx = ctx;
    if (ctx.state !== "running") {
      try { await ctx.resume(); } catch {}
    }

    // Invoke the LIVE mounted selunecraft_app_mbt.mjs formal kernel mc_audio_probe_step (Control A.3/C.3)
    const probeStep = window.__SELUNECRAFT__?.audioProbeStepDirect;
    if (typeof probeStep !== "function") {
      return { active: false, error: "window.__SELUNECRAFT__.audioProbeStepDirect missing" };
    }

    const graceMs = Number.isFinite(opts?.graceMs) ? opts.graceMs : 500;
    const windowMs = Number.isFinite(opts?.windowMs) ? opts.windowMs : 500;
    const rmsThreshold = Number.isFinite(opts?.rmsThreshold) ? opts.rmsThreshold : 0.0005;

    // Pause any active unrouted audio element so recovery is genuinely observed
    for (const el of document.querySelectorAll("audio")) {
      try { el.pause(); } catch {}
    }

    const analyser = ctx.createAnalyser();
    analyser.fftSize = 512;
    const meterBuf = new Float32Array(512);
    const osc = ctx.createOscillator();
    const gain = ctx.createGain();
    gain.gain.setValueAtTime(0.0, ctx.currentTime);
    osc.connect(gain);
    gain.connect(analyser);
    osc.start();

    const fx = {
      active: true,
      route: "RoutedFixture",
      ctxStartSec: ctx.currentTime,
      graceMs,
      windowMs,
      rmsThreshold,
      zeroWindows: 0,
      graceElapsed: false,
      ostOnlyRms: 0,
      timeSec: 0,
      recoveryTried: false,
      recoveredTo: "",
      osc,
      gain,
      analyser,
      timer: null,
    };
    activeF5 = fx;
    window.__SC_F5_FIXTURE_STATE__ = fx;

    const tickProbe = () => {
      if (activeF5 !== fx || !fx.active) {
        if (fx.timer) { clearInterval(fx.timer); fx.timer = null; }
        return;
      }
      const transportSec = ctx.state === "running" ? Math.max(0, ctx.currentTime - fx.ctxStartSec) : 0;
      fx.timeSec = +transportSec.toFixed(3);
      const graceElapsed = transportSec * 1000 >= fx.graceMs;
      fx.graceElapsed = graceElapsed;

      let rms = 0;
      if (ctx.state === "running") {
        analyser.getFloatTimeDomainData(meterBuf);
        let s = 0;
        for (let i = 0; i < meterBuf.length; i++) s += meterBuf[i] * meterBuf[i];
        rms = Math.sqrt(s / meterBuf.length);
      }
      fx.ostOnlyRms = +rms.toFixed(6);
      const ostPositive = rms > fx.rmsThreshold;

      // Proved MoonBit formal kernel @formal_kernels.audio_probe_step on live mounted v3 instance!
      const packed = Number(probeStep(fx.zeroWindows | 0, true, graceElapsed, ostPositive, fx.recoveryTried)) | 0;
      fx.zeroWindows = packed & 3;
      const triggerRecovery = Boolean(packed & 8);
      if (triggerRecovery && !fx.recoveryTried) {
        fx.recoveryTried = true;
        fx.recoveredTo = "unrouted_deck";
        teardownF5();
        // Trigger real production Enable Music control to recover unrouted OST deck!
        const btn = document.getElementById("btn-enable-music") || document.getElementById("ost-enable-btn");
        if (btn) btn.click();
      }
    };

    fx.timer = setInterval(tickProbe, Math.max(50, windowMs));
    return { active: true, route: fx.route, graceMs, windowMs, requiredZeroWindows: 3 };
  }

  // =========================================================================
  // 6. 3-pulse asymmetric 1 kHz sync train (Layer 1 WAV <-> game-clock alignment)
  // =========================================================================
  function emitSyncPulsePair(opts = {}) {
    const freqHz = Number.isFinite(opts?.freqHz) ? opts.freqHz : 1000;
    const durationMs = Number.isFinite(opts?.durationMs) ? opts.durationMs : 40;
    const spacingMs = Number.isFinite(opts?.spacingMs) ? opts.spacingMs : 500;
    const spacing2Ms = Number.isFinite(opts?.spacing2Ms) ? opts.spacing2Ms : 750;
    const amplitude = clamp(Number.isFinite(opts?.amplitude) ? opts.amplitude : 0.28, 0.05, 0.45);

    const ctx = capturedCtx;
    if (!ctx || ctx.state === "closed") {
      return { ok: false, error: "AudioContext unavailable" };
    }
    if (ctx.state !== "running") {
      try { ctx.resume?.(); } catch {}
    }
    const dest = capturedCompressor || ctx.destination;
    const pairId = ++syncPulseSeq;
    const leadSec = 0.02;
    const durSec = durationMs / 1000;
    const spacingSec = spacingMs / 1000;
    const spacing2Sec = spacing2Ms / 1000;
    const rampSec = Math.min(0.002, durSec * 0.15);
    const perfNow = nowMs();
    const epochNow = Date.now();
    const t0 = ctx.currentTime + leadSec;
    const t1 = t0 + spacingSec;
    const t2 = t1 + spacing2Sec;

    const schedulePulse = (startSec) => {
      const osc = ctx.createOscillator();
      const g = ctx.createGain();
      osc.type = "sine";
      osc.frequency.setValueAtTime(freqHz, startSec);
      g.gain.setValueAtTime(0.0001, startSec);
      g.gain.linearRampToValueAtTime(amplitude, startSec + rampSec);
      g.gain.setValueAtTime(amplitude, Math.max(startSec + rampSec, startSec + durSec - rampSec));
      g.gain.linearRampToValueAtTime(0.0001, startSec + durSec);
      osc.connect(g);
      g.connect(dest);
      osc.onended = () => { try { osc.disconnect(); g.disconnect(); } catch {} };
      osc.start(startSec);
      osc.stop(startSec + durSec + 0.005);
    };

    schedulePulse(t0);
    schedulePulse(t1);
    schedulePulse(t2);

    const record = {
      ok: true,
      pairId,
      freqHz,
      durationMs,
      spacingMs,
      spacing2Ms,
      amplitude,
      perfStartMs: +perfNow.toFixed(2),
      perfPulse1Ms: +(perfNow + leadSec * 1000).toFixed(2),
      perfPulse2Ms: +(perfNow + (leadSec + spacingSec) * 1000).toFixed(2),
      perfPulse3Ms: +(perfNow + (leadSec + spacingSec + spacing2Sec) * 1000).toFixed(2),
      epochStartMs: epochNow,
      ctxPulse1Sec: +t0.toFixed(6),
      ctxPulse2Sec: +t1.toFixed(6),
      ctxPulse3Sec: +t2.toFixed(6),
      contextState: ctx.state,
    };
    syncPulseLog.push(record);
    if (syncPulseLog.length > 32) syncPulseLog.shift();
    return record;
  }

  // =========================================================================
  // 7. Exposed harness-only API on window.__selunecraftFaultHooks
  // =========================================================================
  window.__selunecraftFaultHooks = {
    injectDeckPlayErrorOnce(errOrName = "NotAllowedError") {
      if (!errOrName) {
        faultDeckPlayErrorOnce = null;
        return { armed: false, errorName: "" };
      }
      const name = errOrName instanceof Error ? errOrName.name : String(errOrName);
      faultDeckPlayErrorOnce = errOrName instanceof Error
        ? errOrName
        : new DOMException(\`Injected deck play error (\${name})\`, name);
      return { armed: true, errorName: name };
    },
    holdNextDeckPlay(matchSrc = "") {
      activeHeldDeckPlay = null;
      holdNextDeckPlayState = { matchSrc: String(matchSrc || ""), el: null, release: null, rejectWith: null };
      return { armed: true, matchSrc: holdNextDeckPlayState.matchSrc };
    },
    releaseHeldDeckPlay() {
      const fn = activeHeldDeckPlay?.release;
      if (typeof fn === "function") {
        activeHeldDeckPlay = null;
        fn();
        return { released: true };
      }
      return { released: false };
    },
    injectRoutedZeroFixture,
    emitSyncPulsePair,
    getSyncPulseLog() {
      return syncPulseLog.map((e) => ({ ...e }));
    },
    injectPointerLockOutcome(outcome) {
      if (outcome === "clear" || outcome === null) {
        pointerLockFaultQueue.length = 0;
        mockHasFocusOverride = null;
        return { ok: true, queued: 0 };
      }
      const spec = typeof outcome === "string" ? { kind: outcome } : (outcome || {});
      if (spec.kind === "grace_16_zeros_then_nonzero") {
        // Exercise the REAL production handlePointerMove + applyLockedLookDelta path via mocked pointer lock!
        const canvas = document.getElementById("gl-canvas");
        if (!canvas || typeof window.__selunecraftInputDebug !== "function") {
          return { supported: false, passed: false };
        }
        let snap0 = window.__selunecraftInputDebug();
        if (!snap0.effectiveLocked) {
          mockPointerLockActive = true;
          mockPointerLockEl = canvas;
          document.dispatchEvent(new Event("pointerlockchange"));
          snap0 = window.__selunecraftInputDebug();
        }
        const yaw0 = snap0.targetYaw;
        if (!snap0.effectiveLocked) {
          mockPointerLockEl = null;
          mockPointerLockActive = false;
          document.dispatchEvent(new Event("pointerlockchange"));
          return { supported: true, passed: false, reason: "lock_not_armed_before_grace_check" };
        }
        let zerosNoYaw = true;
        const rect = document.getElementById("btn-lock-mouse")?.getBoundingClientRect() || canvas.getBoundingClientRect();
        const cx = Number.isFinite(spec.clientX) ? spec.clientX : Math.round(rect.left + rect.width / 2);
        const cy = Number.isFinite(spec.clientY) ? spec.clientY : Math.round(rect.top + rect.height / 2);
        for (let i = 0; i < 16; i++) {
          const ev = new PointerEvent("pointermove", { pointerId: 1, bubbles: true, clientX: cx, clientY: cy });
          Object.defineProperty(ev, "movementX", { value: 0 });
          Object.defineProperty(ev, "movementY", { value: 0 });
          window.dispatchEvent(ev);
          const cur = window.__selunecraftInputDebug();
          if (!cur.effectiveLocked || Math.abs(cur.targetYaw - yaw0) > 1e-6) zerosNoYaw = false;
        }
        const evFirst = new PointerEvent("pointermove", { pointerId: 1, bubbles: true, clientX: cx, clientY: cy });
        Object.defineProperty(evFirst, "movementX", { value: 40 });
        Object.defineProperty(evFirst, "movementY", { value: 10 });
        window.dispatchEvent(evFirst);
        const afterFirst = window.__selunecraftInputDebug();
        const firstNonzeroDropped = afterFirst.effectiveLocked && Math.abs(afterFirst.targetYaw - yaw0) < 1e-6;

        const evWarp = new PointerEvent("pointermove", { pointerId: 1, bubbles: true, clientX: cx, clientY: cy });
        Object.defineProperty(evWarp, "movementX", { value: 900 });
        Object.defineProperty(evWarp, "movementY", { value: 0 });
        window.dispatchEvent(evWarp);
        const afterWarp = window.__selunecraftInputDebug();
        const warpRejected = afterWarp.effectiveLocked && Math.abs(afterWarp.targetYaw - yaw0) < 1e-6;

        const evValid = new PointerEvent("pointermove", { pointerId: 1, bubbles: true, clientX: cx, clientY: cy });
        Object.defineProperty(evValid, "movementX", { value: 48 });
        Object.defineProperty(evValid, "movementY", { value: -12 });
        window.dispatchEvent(evValid);
        const afterValid = window.__selunecraftInputDebug();
        const validAccepted = Math.abs(afterValid.targetYaw - yaw0) > 1e-4;

        mockPointerLockEl = null;
        mockPointerLockActive = false;
        document.dispatchEvent(new Event("pointerlockchange"));
        return {
          supported: true,
          passed: Boolean(zerosNoYaw && firstNonzeroDropped && warpRejected && validAccepted),
          zerosNoYaw,
          firstNonzeroDropped,
          warpRejected,
          validAccepted,
          diag: {
            snap0Locked: snap0.effectiveLocked,
            snap0State: snap0.lockState,
            afterFirstLocked: afterFirst.effectiveLocked,
            afterFirstState: afterFirst.lockState,
            afterValidState: afterValid.lockState,
            yaw0,
            yawAfterValid: afterValid.targetYaw,
            cx,
            cy,
          },
        };
      }
      if (spec.kind === "fire_late_untagged_acquire") {
        const canvas = document.getElementById("gl-canvas");
        if (!canvas) return { ok: false };
        if (typeof spec.hasFocus === "boolean") mockHasFocusOverride = spec.hasFocus;
        mockPointerLockActive = true;
        mockPointerLockEl = canvas;
        document.dispatchEvent(new Event("pointerlockchange"));
        return {
          ok: true,
          domLockedImmediatelyAfter: document.pointerLockElement === canvas,
          input: window.__selunecraftInputDebug?.() || null,
        };
      }
      if (spec.kind === "fire_pointerlockerror") {
        mockHasFocusOverride = null;
        document.dispatchEvent(new Event("pointerlockerror"));
        return { ok: true, input: window.__selunecraftInputDebug?.() || null };
      }
      pointerLockFaultQueue.push(spec);
      return { ok: true, queued: pointerLockFaultQueue.length };
    },
    injectZombieLock() {
      // Simulate real Wayland zombie lock: DOM reports pointerLockElement === canvas,
      // then cursor escapes (movementX=0, clientX jumps +12 px) -> triggers real production demoteLockToSuspect!
      const canvas = document.getElementById("gl-canvas");
      if (!canvas) return null;
      mockPointerLockActive = true;
      mockPointerLockEl = canvas;
      const ev1 = new PointerEvent("pointermove", { pointerId: 1, bubbles: true, clientX: 640, clientY: 360 });
      Object.defineProperty(ev1, "movementX", { value: 0 });
      Object.defineProperty(ev1, "movementY", { value: 0 });
      window.dispatchEvent(ev1);
      const ev2 = new PointerEvent("pointermove", { pointerId: 1, bubbles: true, clientX: 654, clientY: 360 });
      Object.defineProperty(ev2, "movementX", { value: 0 });
      Object.defineProperty(ev2, "movementY", { value: 0 });
      window.dispatchEvent(ev2);
      // If lock wasn't already Confirmed when ev1/ev2 fired, window blur while DOM-locked triggers real demoteLockToSuspect!
      const dbg = window.__selunecraftInputDebug?.();
      if (dbg && dbg.lockState !== "Suspect") {
        window.dispatchEvent(new Event("blur"));
      }
      return window.__selunecraftInputDebug?.() || null;
    },
    injectPointerDeliveryStall(arg = true) {
      if (arg === false || arg?.clear === true || arg?.durationMs === 0 || arg?.active === false) {
        pointerDeliveryStalled = false;
        return { ok: true, stalled: false };
      }
      pointerDeliveryStalled = true;
      return { ok: true, stalled: true };
    },
    setAudioVolumes(vols = {}) {
      const sc = window.__SELUNECRAFT__;
      const norm = (v) => {
        if (typeof v !== "number" || !Number.isFinite(v)) return undefined;
        return v > 1 ? Math.round(clamp(v, 0, 100)) : Math.round(clamp(v * 100, 0, 100));
      };
      const payload = {};
      if (vols.master !== undefined) payload.volMaster = norm(vols.master);
      if (vols.music !== undefined) payload.volMusic = norm(vols.music);
      if (vols.ambience !== undefined) payload.volAmbience = norm(vols.ambience);
      if (vols.sfx !== undefined) payload.volSfx = norm(vols.sfx);
      if (sc && typeof sc.applyHostSettings === "function") {
        sc.applyHostSettings(payload);
        return payload;
      }
      return payload;
    },
    setMuted(flag) {
      const target = Boolean(flag);
      const cur = Boolean(window.__selunecraftAudioDebug?.()?.muted);
      if (cur !== target) {
        document.getElementById("btn-mute")?.click();
      }
      return { muted: Boolean(window.__selunecraftAudioDebug?.()?.muted) };
    },
    triggerEnableMusic() {
      const btn = document.getElementById("btn-enable-music") || document.getElementById("ost-enable-btn");
      if (btn) btn.click();
      return window.__selunecraftAudioDebug?.() || null;
    },
  };
})();`;
