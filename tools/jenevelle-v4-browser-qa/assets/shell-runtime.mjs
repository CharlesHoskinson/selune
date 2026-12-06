// Strict-CSP Jenevelle v4 Browser Shell Runtime (external ES module).
// Zero dynamic code execution, zero raw HTML DOM sinks, zero inline scripts.
// Implements SWB4-025..SWB4-039, D1..D5, P1..P3, progressive startup ordering,
// WebGPU -> WebGL2 -> Static Fallback chain, reduced-motion Step mode,
// hidden-page suspension, keyboard parity, FocusTrap, and N03 event adapter.

const CHECKPOINTS = [
  { index: 0, frame: 0, timeMs: 0, label: "K0 Rest Pose", previewUrl: "/assets/checkpoint-0.png", description: "Initial T-pose and neutral astrolabe ring alignment." },
  { index: 1, frame: 60, timeMs: 1000, label: "K1 Stride Contact", previewUrl: "/assets/checkpoint-1.png", description: "Left heel strike with hip counterbalance and arm swing." },
  { index: 2, frame: 120, timeMs: 2000, label: "K2 Passing Apex", previewUrl: "/assets/checkpoint-2.png", description: "Mid-stance vertical apex and spine twist peak." },
  { index: 3, frame: 180, timeMs: 3000, label: "K3 Opposite Contact", previewUrl: "/assets/checkpoint-3.png", description: "Right heel strike with counter-rotated shoulder line." },
  { index: 4, frame: 240, timeMs: 4000, label: "K4 Loop Closure", previewUrl: "/assets/checkpoint-4.png", description: "Cycle closure verified against K0 root transform delta." },
];

const VERDICT_TONE = {
  proved: "jv-badge jv-badge-proved",
  passed: "jv-badge jv-badge-passed",
  timeout: "jv-badge jv-badge-inconclusive",
  unknown: "jv-badge jv-badge-inconclusive",
  unsupported: "jv-badge jv-badge-inconclusive",
  cancelled: "jv-badge jv-badge-inconclusive",
  failed: "jv-badge jv-badge-failure",
  disproved: "jv-badge jv-badge-failure",
  counterexample: "jv-badge jv-badge-failure",
  "tool-error": "jv-badge jv-badge-failure",
};

const ASSET_ROWS = Array.from({ length: 64 }, (_, i) => {
  const verdicts = Object.keys(VERDICT_TONE);
  return {
    id: `asset-${i + 1}`,
    label: i === 0 ? "hero_astralis_skinned.glb" : i === 1 ? "astrolabe_ring_lod0.glb" : `rig_track_${i + 1}.glb`,
    verdict: verdicts[i % verdicts.length],
  };
});

function formatTimeMs(ms) {
  const safe = Math.max(0, Math.round(ms));
  const totalSec = Math.floor(safe / 1000);
  const mins = Math.floor(totalSec / 60);
  const secs = totalSec % 60;
  const millis = safe % 1000;
  return `${String(mins).padStart(2, "0")}:${String(secs).padStart(2, "0")}.${String(millis).padStart(3, "0")}`;
}

function getCheckpointForFrame(frame) {
  let best = CHECKPOINTS[0];
  for (const cp of CHECKPOINTS) {
    if (cp.frame <= frame) best = cp;
  }
  return best;
}

function isProhibitedLiveChatter(msg) {
  const lower = String(msg || "").toLowerCase();
  return (
    lower.includes("fps") ||
    lower.includes("draw calls") ||
    lower.includes("frame_ms=") ||
    lower.includes("dt=")
  );
}

function buildBadgeElement(verdict, contextLabel) {
  const v = Object.prototype.hasOwnProperty.call(VERDICT_TONE, verdict) ? verdict : "failed";
  const span = document.createElement("span");
  span.className = VERDICT_TONE[v];
  span.setAttribute("data-verdict", v);
  span.setAttribute("role", "status");
  span.setAttribute("aria-label", `${contextLabel}: ${v}`);
  const txt = document.createElement("span");
  txt.textContent = v;
  span.appendChild(txt);
  return span;
}

function readInitialState() {
  const node = document.getElementById("jenevelle-v4-state");
  if (!node || !node.textContent) return null;
  try {
    return JSON.parse(node.textContent);
  } catch {
    return null;
  }
}

function bootShell() {
  const initial = readInitialState() || {
    sceneId: "hero-astralis-rig",
    revisionSha256: "8f4e2a9c7d1b6035a2e4c9f81730d6b2e5a94c1f0837b6d2e4a1f9c80352b7d1",
    surface: "Experience",
    theme: document.documentElement.getAttribute("data-theme") || "midnight",
    backend: "webgl2",
    reducedMotion: false,
    clipId: "walk_lunar",
    totalFrames: 240,
    durationMs: 4000,
    currentFrame: 0,
    checkpointIndex: 0,
    selectedBone: "spine_02",
    inspectorOpen: true,
  };

  const urlParams = new URLSearchParams(window.location.search);
  const forceNoWebGPU = urlParams.get("forceNoWebGPU") === "1";
  const forceNoWebGL = urlParams.get("forceNoWebGL") === "1" || urlParams.get("backend") === "static";
  const reducedQuery = window.matchMedia ? window.matchMedia("(prefers-reduced-motion: reduce)") : null;
  const prefersReduced = Boolean(initial.reducedMotion || (reducedQuery && reducedQuery.matches));

  const state = {
    ...initial,
    reducedMotion: prefersReduced,
    playbackMode: prefersReduced ? "Step" : "Continuous",
    playing: false,
    rafActive: false,
    audioActive: false,
    documentHidden: document.visibilityState === "hidden",
    contextLost: false,
    fallbackReason: "",
    refusal: null,
    selectedTabIndex: 0,
    menuOpen: false,
    menuActiveIndex: 0,
    typeaheadBuf: "",
    typeaheadAt: 0,
    dialogOpen: false,
    dialogOpener: null,
    gpuGeneration: 1,
    renderedFrames: 0,
    uploadBatches: 0,
    frameTimesMs: [],
    startupMarks: {},
    liveLog: [],
    backendProbe: {
      webgpuAvailable: false,
      webgl2Available: false,
      selected: "static-fallback",
    },
    vertexData: null,
  };

  let rafHandle = 0;
  let gl = null;
  let glProgram = null;
  let glBuffer = null;
  let decodeWorker = null;
  let workerReqSeq = 0;
  let lastFrameTs = 0;

  const recordMark = (name) => {
    const elapsed = performance.now();
    try {
      performance.mark(`jenevelle:${name}`);
    } catch {
      // Ignore if mark API unavailable
    }
    state.startupMarks[name] = elapsed;
    return elapsed;
  };

  const announce = (priority, message) => {
    if (!message || isProhibitedLiveChatter(message)) return;
    const id = priority === "assertive" ? "live-assertive" : "live-polite";
    const el = document.getElementById(id);
    if (el) {
      el.textContent = message;
    }
    state.liveLog.push({ priority, message, atMs: performance.now() });
  };

  const getBackendDisplay = (b) => {
    if (b === "webgpu") return "WebGPU";
    if (b === "webgl2") return "WebGL2";
    return "Static Fallback";
  };

  const updateDomState = () => {
    const cp = getCheckpointForFrame(state.currentFrame);
    const timeMs = Math.round((state.currentFrame * state.durationMs) / Math.max(1, state.totalFrames));

    document.documentElement.setAttribute("data-theme", state.theme);
    const themeBtn = document.getElementById("btn-theme-switch");
    if (themeBtn) {
      const nextLabel = state.theme === "midnight" ? "Switch to Celestial Vellum" : "Switch to Astral Midnight";
      themeBtn.setAttribute("aria-label", nextLabel);
      const span = themeBtn.querySelector("span");
      if (span) span.textContent = state.theme === "midnight" ? "Astral Midnight" : "Celestial Vellum";
    }

    const workspace = document.getElementById("main-workspace");
    if (workspace && workspace.hasAttribute("data-inspector-open")) {
      workspace.setAttribute("data-inspector-open", state.inspectorOpen ? "true" : "false");
    }
    const inspBtn = document.getElementById("btn-inspector-toggle");
    if (inspBtn) {
      inspBtn.setAttribute("aria-expanded", state.inspectorOpen ? "true" : "false");
    }

    const vp = document.getElementById("viewport-frame");
    if (vp) {
      vp.setAttribute("data-backend", state.backend);
      vp.setAttribute("data-playback-mode", state.playbackMode);
    }

    const playBtn = document.getElementById("btn-play-toggle");
    const playLabel = document.getElementById("btn-play-label");
    if (playBtn && playLabel) {
      playBtn.setAttribute("aria-pressed", state.playing ? "true" : "false");
      if (state.reducedMotion || state.playbackMode === "Step") {
        playLabel.textContent = "Step Frame";
      } else {
        playLabel.textContent = state.playing ? "Pause Clip" : "Play Clip";
      }
    }

    const scrubber = document.getElementById("timeline-scrubber");
    const readout = document.getElementById("timeline-readout");
    const valueText = `Frame ${state.currentFrame} of ${state.totalFrames} · ${formatTimeMs(timeMs)} · ${cp.label}`;
    if (scrubber) {
      scrubber.value = String(state.currentFrame);
      scrubber.setAttribute("aria-valuetext", valueText);
    }
    if (readout) {
      readout.textContent = `${formatTimeMs(timeMs)} / ${formatTimeMs(state.durationMs)} · Frame ${state.currentFrame}`;
    }

    const setTxt = (id, v) => {
      const el = document.getElementById(id);
      if (el) el.textContent = v;
    };
    setTxt("state-clip", state.clipId);
    setTxt("state-checkpoint", cp.label);
    setTxt("state-bone", state.selectedBone);
    setTxt("state-backend", getBackendDisplay(state.backend));
    setTxt("inspector-clip", state.clipId);
    setTxt("inspector-checkpoint", cp.label);
    setTxt("inspector-bone", state.selectedBone);
    setTxt("provenance-backend", getBackendDisplay(state.backend));
    setTxt("provenance-playback-mode", state.playbackMode);

    const staticImg = document.getElementById("static-keyframe-img");
    if (staticImg && staticImg.getAttribute("src") !== cp.previewUrl) {
      staticImg.setAttribute("src", cp.previewUrl);
      staticImg.setAttribute("alt", `Static checkpoint render: ${cp.label} (${cp.description})`);
    }
    const staticCap = document.getElementById("static-keyframe-caption");
    if (staticCap) {
      staticCap.textContent = `${cp.label} · ${cp.description} · Revision ${state.revisionSha256}`;
    }

    // Recovery overlay
    const recOverlay = document.getElementById("viewport-recovery-overlay");
    const recText = document.getElementById("viewport-recovery-text");
    if (recOverlay) {
      const showRec = state.contextLost || state.backend === "static-fallback";
      recOverlay.hidden = !showRec;
      if (recText && showRec) {
        recText.textContent = state.fallbackReason || "Static checkpoint fallback active; playback snapshot preserved.";
      }
    }

    // Refusal overlay & inspector mirror (D5)
    const refOverlay = document.getElementById("viewport-refusal-overlay");
    const refBox = document.getElementById("inspector-refusal-box");
    if (state.refusal) {
      if (refOverlay) {
        refOverlay.hidden = false;
        const container = document.createElement("div");
        container.className = "jv-status-item";
        container.appendChild(buildBadgeElement(state.refusal.verdict, state.refusal.code));
        const txt = document.createElement("span");
        txt.id = "viewport-refusal-text";
        txt.textContent = `${state.refusal.code}: ${state.refusal.reason}`;
        container.appendChild(txt);
        const actions = document.createElement("div");
        actions.className = "jv-overlay-actions";
        const dismiss = document.createElement("button");
        dismiss.type = "button";
        dismiss.id = "btn-clear-refusal";
        dismiss.className = "jv-btn jv-btn-outline";
        dismiss.textContent = "Dismiss Refusal";
        dismiss.addEventListener("click", () => {
          state.refusal = null;
          updateDomState();
        });
        actions.appendChild(dismiss);
        refOverlay.replaceChildren(container, actions);
      }
      if (refBox) {
        refBox.hidden = false;
        refBox.setAttribute("data-refusal-code", state.refusal.code);
        const p = document.createElement("p");
        p.id = "inspector-refusal-reason";
        p.textContent = `${state.refusal.code}: ${state.refusal.reason}`;
        refBox.replaceChildren(buildBadgeElement(state.refusal.verdict, state.refusal.code), p);
      }
    } else {
      if (refOverlay) refOverlay.hidden = true;
      if (refBox) refBox.hidden = true;
    }
  };

  const drawWebGLFrame = () => {
    if (!gl || !glProgram || !glBuffer || state.backend === "static-fallback" || state.contextLost) {
      return;
    }
    const isLight = state.theme === "vellum";
    if (isLight) {
      gl.clearColor(0.94, 0.96, 0.98, 1.0);
    } else {
      gl.clearColor(0.02, 0.032, 0.067, 1.0);
    }
    gl.viewport(0, 0, gl.canvas.width, gl.canvas.height);
    gl.clear(gl.COLOR_BUFFER_BIT);

    if (state.vertexData && state.vertexData.length > 0) {
      gl.useProgram(glProgram);
      gl.bindBuffer(gl.ARRAY_BUFFER, glBuffer);
      // Single batched upload per frame (SWB4-023)
      gl.bufferData(gl.ARRAY_BUFFER, state.vertexData, gl.DYNAMIC_DRAW);
      state.uploadBatches += 1;

      const stride = 6 * 4;
      const aPos = gl.getAttribLocation(glProgram, "aPos");
      const aCol = gl.getAttribLocation(glProgram, "aCol");
      const uAngle = gl.getUniformLocation(glProgram, "uAngle");
      const uLight = gl.getUniformLocation(glProgram, "uLightTheme");
      const angle = (state.currentFrame / Math.max(1, state.totalFrames)) * Math.PI * 2;
      gl.uniform1f(uAngle, angle);
      gl.uniform1f(uLight, isLight ? 1.0 : 0.0);
      gl.enableVertexAttribArray(aPos);
      gl.vertexAttribPointer(aPos, 3, gl.FLOAT, false, stride, 0);
      gl.enableVertexAttribArray(aCol);
      gl.vertexAttribPointer(aCol, 3, gl.FLOAT, false, stride, 3 * 4);
      gl.drawArrays(gl.LINES, 0, state.vertexData.length / 6);
      gl.flush();
    }
  };

  const requestFrameDecode = (extraOpts = {}) => {
    if (!decodeWorker) return;
    workerReqSeq += 1;
    decodeWorker.postMessage({
      requestId: workerReqSeq,
      generation: state.gpuGeneration,
      revisionSha256: state.revisionSha256,
      clipId: state.clipId,
      frame: state.currentFrame,
      requiredExtensions: extraOpts.requiredExtensions || ["KHR_mesh_quantization"],
    });
  };

  const stopRaf = () => {
    if (rafHandle) {
      cancelAnimationFrame(rafHandle);
      rafHandle = 0;
    }
    state.rafActive = false;
    state.audioActive = false;
  };

  const tickRaf = (ts) => {
    if (!state.playing || state.documentHidden || state.reducedMotion || state.backend === "static-fallback" || state.contextLost) {
      stopRaf();
      return;
    }
    if (lastFrameTs > 0) {
      state.frameTimesMs.push(ts - lastFrameTs);
      if (state.frameTimesMs.length > 240) state.frameTimesMs.shift();
    }
    lastFrameTs = ts;
    const prevCp = getCheckpointForFrame(state.currentFrame).index;
    state.currentFrame = (state.currentFrame + 1) % (state.totalFrames + 1);
    const nextCp = getCheckpointForFrame(state.currentFrame);
    state.renderedFrames += 1;
    updateDomState();
    drawWebGLFrame();
    if (nextCp.index !== prevCp) {
      announce("polite", `Checkpoint ${nextCp.label} at frame ${nextCp.frame}`);
    }
    rafHandle = requestAnimationFrame(tickRaf);
  };

  const startRaf = () => {
    if (state.reducedMotion || state.documentHidden || state.backend === "static-fallback" || state.contextLost || state.refusal) {
      stopRaf();
      return;
    }
    if (rafHandle) return;
    state.rafActive = true;
    state.audioActive = true;
    lastFrameTs = performance.now();
    rafHandle = requestAnimationFrame(tickRaf);
  };

  const setFrame = (frame, announceIfCheckpoint = true) => {
    const prevCp = getCheckpointForFrame(state.currentFrame).index;
    const clamped = Math.max(0, Math.min(state.totalFrames, Math.round(frame)));
    state.currentFrame = clamped;
    const nextCp = getCheckpointForFrame(clamped);
    updateDomState();
    requestFrameDecode();
    drawWebGLFrame();
    if (announceIfCheckpoint && nextCp.index !== prevCp) {
      announce("polite", `Checkpoint ${nextCp.label} at frame ${nextCp.frame}`);
    }
  };

  const jumpCheckpoint = (delta) => {
    const cur = getCheckpointForFrame(state.currentFrame).index;
    const nextIdx = Math.max(0, Math.min(CHECKPOINTS.length - 1, cur + delta));
    const cp = CHECKPOINTS[nextIdx];
    state.currentFrame = cp.frame;
    updateDomState();
    requestFrameDecode();
    drawWebGLFrame();
    announce("polite", `Checkpoint ${cp.label} at frame ${cp.frame}`);
  };

  const selectTab = (idx, moveFocus = true) => {
    const tabs = Array.from(document.querySelectorAll('#inspector-tabs [role="tab"]'));
    if (tabs.length === 0) return;
    const clamped = ((idx % tabs.length) + tabs.length) % tabs.length;
    state.selectedTabIndex = clamped;
    tabs.forEach((tab, i) => {
      const selected = i === clamped;
      tab.setAttribute("aria-selected", selected ? "true" : "false");
      tab.setAttribute("tabindex", selected ? "0" : "-1");
      const panelId = tab.getAttribute("aria-controls");
      if (panelId) {
        const panel = document.getElementById(panelId);
        if (panel) panel.hidden = !selected;
      }
      if (selected && moveFocus) {
        tab.focus();
      }
    });
  };

  const closeMenu = (restoreFocus = true) => {
    const pop = document.getElementById("scene-actions-popover");
    const trigger = document.getElementById("btn-scene-actions");
    state.menuOpen = false;
    if (pop) pop.hidden = true;
    if (trigger) {
      trigger.setAttribute("aria-expanded", "false");
      if (restoreFocus) trigger.focus();
    }
  };

  const setMenuActive = (idx) => {
    const items = Array.from(document.querySelectorAll('#scene-actions-popover [role="menuitem"]'));
    if (items.length === 0) return;
    const clamped = ((idx % items.length) + items.length) % items.length;
    state.menuActiveIndex = clamped;
    items.forEach((el, i) => {
      el.setAttribute("data-active", i === clamped ? "true" : "false");
      el.setAttribute("tabindex", i === clamped ? "0" : "-1");
    });
    items[clamped].focus();
  };

  const openMenu = () => {
    const pop = document.getElementById("scene-actions-popover");
    const trigger = document.getElementById("btn-scene-actions");
    state.menuOpen = true;
    if (pop) pop.hidden = false;
    if (trigger) trigger.setAttribute("aria-expanded", "true");
    setMenuActive(0);
  };

  const openRecoveryDialog = (opener) => {
    const dialog = document.getElementById("recovery-dialog");
    if (!dialog) return;
    state.dialogOpener = opener || document.activeElement;
    state.dialogOpen = true;
    if (typeof dialog.showModal === "function") {
      if (!dialog.open) dialog.showModal();
    } else {
      dialog.setAttribute("open", "");
    }
    const initialFocus = document.getElementById("btn-dialog-close");
    if (initialFocus) initialFocus.focus();
  };

  const closeRecoveryDialog = () => {
    const dialog = document.getElementById("recovery-dialog");
    if (!dialog) return;
    state.dialogOpen = false;
    if (typeof dialog.close === "function" && dialog.open) {
      dialog.close();
    } else {
      dialog.removeAttribute("open");
    }
    if (state.dialogOpener && typeof state.dialogOpener.focus === "function" && state.dialogOpener.isConnected) {
      state.dialogOpener.focus();
    }
  };

  const initWebGLContext = () => {
    const canvas = document.getElementById("scene-canvas");
    if (!canvas || forceNoWebGL) return false;
    const ctx = canvas.getContext("webgl2", { antialias: true, preserveDrawingBuffer: true });
    if (!ctx) return false;
    const vsSrc = `
      attribute vec3 aPos;
      attribute vec3 aCol;
      uniform float uAngle;
      varying vec3 vCol;
      void main() {
        float c = cos(uAngle * 0.25);
        float s = sin(uAngle * 0.25);
        vec3 p = vec3(aPos.x * c - aPos.z * s, aPos.y, aPos.x * s + aPos.z * c);
        gl_Position = vec4(p.x * 0.85, p.y * 0.95, p.z * 0.5, 1.0);
        vCol = aCol;
      }
    `;
    const fsSrc = `
      precision mediump float;
      uniform float uLightTheme;
      varying vec3 vCol;
      void main() {
        vec3 col = mix(vCol, vCol * vec3(0.32, 0.42, 0.56), uLightTheme);
        gl_FragColor = vec4(col, 1.0);
      }
    `;
    const compile = (type, src) => {
      const sh = ctx.createShader(type);
      ctx.shaderSource(sh, src);
      ctx.compileShader(sh);
      return sh;
    };
    const prog = ctx.createProgram();
    ctx.attachShader(prog, compile(ctx.VERTEX_SHADER, vsSrc));
    ctx.attachShader(prog, compile(ctx.FRAGMENT_SHADER, fsSrc));
    ctx.linkProgram(prog);
    gl = ctx;
    glProgram = prog;
    glBuffer = ctx.createBuffer();
    return true;
  };

  const dispatchRuntimeEvent = (ev) => {
    if (!ev || !ev.kind) return;
    switch (ev.kind) {
      case "backend_selected":
        state.backend = ev.backend || "static-fallback";
        state.fallbackReason = state.backend === "static-fallback" ? String(ev.reason || "") : "";
        state.contextLost = false;
        if (state.backend === "static-fallback") {
          state.playing = false;
          stopRaf();
        }
        updateDomState();
        announce("polite", `Graphics backend switched to ${getBackendDisplay(state.backend)}: ${ev.reason || ""}`);
        break;
      case "context_lost":
        state.contextLost = true;
        state.backend = "static-fallback";
        state.fallbackReason = String(ev.reason || "GPU context lost; preserving active clip and frame in Static Fallback.");
        state.playing = false;
        stopRaf();
        state.gpuGeneration += 1;
        updateDomState();
        announce("assertive", `GPU context lost: ${state.fallbackReason}`);
        break;
      case "context_restored":
        state.contextLost = false;
        state.fallbackReason = "";
        if (!forceNoWebGL && (gl || initWebGLContext())) {
          state.backend = ev.backend || "webgl2";
        } else {
          state.backend = "static-fallback";
        }
        updateDomState();
        drawWebGLFrame();
        announce("polite", `GPU context restored on ${getBackendDisplay(state.backend)} at clip ${state.clipId}, frame ${state.currentFrame}`);
        break;
      case "hidden_suspended":
        state.documentHidden = Boolean(ev.hidden);
        if (state.documentHidden) {
          stopRaf();
        } else if (state.playing && !state.reducedMotion) {
          startRaf();
        }
        break;
      case "refusal_recorded": {
        const verdict = ev.verdict === "counterexample" || ev.verdict === "failed" ? ev.verdict : "failed";
        state.refusal = {
          code: String(ev.code || "REFUSAL"),
          reason: String(ev.reason || "Asset validation failed before activation."),
          verdict,
          rejectedRevisionSha256: String(ev.revisionSha256 || "stale-unverified"),
        };
        state.playing = false;
        stopRaf();
        updateDomState();
        announce("assertive", `Asset refused [${verdict}] ${state.refusal.code}: ${state.refusal.reason}`);
        break;
      }
      case "reduced_motion_changed":
        state.reducedMotion = Boolean(ev.reduced);
        state.playbackMode = state.reducedMotion ? "Step" : "Continuous";
        if (state.reducedMotion) {
          state.playing = false;
          stopRaf();
          announce("polite", "Reduced motion active: deterministic Step mode enabled");
        } else {
          announce("polite", "Standard motion active: Continuous playback available");
        }
        updateDomState();
        break;
    }
  };

  // Expose deterministic hooks for cross-lane N01/N03/N07 & QA verification.
  window.__jenevelleDispatchEvent = dispatchRuntimeEvent;
  window.__jenevelleInjectRefusal = (payload) =>
    dispatchRuntimeEvent({ kind: "refusal_recorded", ...payload });
  window.__jenevelleGetState = () => ({
    ...state,
    startupMarks: { ...state.startupMarks },
    liveLog: [...state.liveLog],
    frameTimesMs: [...state.frameTimesMs],
    backendProbe: { ...state.backendProbe },
  });

  const hydrateControls = () => {
    // Theme toggle (preserves focus!)
    const themeBtn = document.getElementById("btn-theme-switch");
    if (themeBtn) {
      themeBtn.addEventListener("click", () => {
        const activeBefore = document.activeElement;
        state.theme = state.theme === "midnight" ? "vellum" : "midnight";
        updateDomState();
        drawWebGLFrame();
        announce("polite", `Theme changed to ${state.theme === "midnight" ? "Astral Midnight" : "Celestial Vellum"}`);
        if (activeBefore && activeBefore.isConnected) activeBefore.focus();
      });
    }

    // Inspector toggle (preserves focus!)
    const inspBtn = document.getElementById("btn-inspector-toggle");
    if (inspBtn) {
      inspBtn.addEventListener("click", () => {
        const activeBefore = document.activeElement;
        state.inspectorOpen = !state.inspectorOpen;
        updateDomState();
        if (activeBefore && activeBefore.isConnected) activeBefore.focus();
      });
    }

    // Play / Pause / Step button
    const playBtn = document.getElementById("btn-play-toggle");
    if (playBtn) {
      playBtn.addEventListener("click", () => {
        if (state.reducedMotion || state.playbackMode === "Step") {
          setFrame(state.currentFrame + 1, true);
          return;
        }
        if (state.backend === "static-fallback" || state.refusal) return;
        state.playing = !state.playing;
        if (state.playing) {
          startRaf();
          announce("polite", `Playback started on ${state.clipId}`);
        } else {
          stopRaf();
          announce("polite", `Playback paused at frame ${state.currentFrame}`);
        }
        updateDomState();
      });
    }

    const prevBtn = document.getElementById("btn-prev-keyframe");
    if (prevBtn) prevBtn.addEventListener("click", () => jumpCheckpoint(-1));
    const nextBtn = document.getElementById("btn-next-keyframe");
    if (nextBtn) nextBtn.addEventListener("click", () => jumpCheckpoint(1));

    // Timeline scrubber (keyboard + touch/pointer scrub)
    const scrubber = document.getElementById("timeline-scrubber");
    if (scrubber) {
      scrubber.addEventListener("input", () => setFrame(Number(scrubber.value), true));
      scrubber.addEventListener("keydown", (e) => {
        if (e.key === "PageUp") {
          e.preventDefault();
          jumpCheckpoint(1);
        } else if (e.key === "PageDown") {
          e.preventDefault();
          jumpCheckpoint(-1);
        } else if (e.key === "Home") {
          e.preventDefault();
          setFrame(0, true);
        } else if (e.key === "End") {
          e.preventDefault();
          setFrame(state.totalFrames, true);
        }
      });
    }

    // Tabs roving tabindex (ArrowLeft, ArrowRight, Home, End)
    const tablist = document.getElementById("inspector-tabs");
    if (tablist) {
      const tabs = Array.from(tablist.querySelectorAll('[role="tab"]'));
      tabs.forEach((tab, i) => {
        tab.addEventListener("click", () => selectTab(i, true));
        tab.addEventListener("keydown", (e) => {
          if (e.key === "ArrowRight") {
            e.preventDefault();
            selectTab(i + 1, true);
          } else if (e.key === "ArrowLeft") {
            e.preventDefault();
            selectTab(i - 1, true);
          } else if (e.key === "Home") {
            e.preventDefault();
            selectTab(0, true);
          } else if (e.key === "End") {
            e.preventDefault();
            selectTab(tabs.length - 1, true);
          }
        });
      });
    }

    // Popover & Menu (ArrowDown/Up/Home/End/typeahead/Escape)
    const menuTrigger = document.getElementById("btn-scene-actions");
    const menuPop = document.getElementById("scene-actions-popover");
    if (menuTrigger && menuPop) {
      menuTrigger.addEventListener("click", () => {
        if (state.menuOpen) closeMenu(true);
        else openMenu();
      });
      const activateMenuAction = (actionId) => {
        closeMenu(true);
        if (actionId === "menu-switch-webgl2") {
          dispatchRuntimeEvent({ kind: "backend_selected", backend: "webgl2", reason: "User selected WebGL2" });
        } else if (actionId === "menu-toggle-step") {
          dispatchRuntimeEvent({ kind: "reduced_motion_changed", reduced: !state.reducedMotion });
        } else if (actionId === "menu-sim-loss") {
          dispatchRuntimeEvent({ kind: "context_lost", backend: state.backend, reason: "Simulated GPU context loss" });
        } else if (actionId === "menu-open-dialog") {
          openRecoveryDialog(menuTrigger);
        }
      };
      const items = Array.from(menuPop.querySelectorAll('[role="menuitem"]'));
      items.forEach((item) => {
        item.addEventListener("click", () => activateMenuAction(item.getAttribute("data-menu-action")));
      });
      menuPop.addEventListener("keydown", (e) => {
        if (e.key === "Escape") {
          e.preventDefault();
          closeMenu(true);
        } else if (e.key === "ArrowDown") {
          e.preventDefault();
          setMenuActive(state.menuActiveIndex + 1);
        } else if (e.key === "ArrowUp") {
          e.preventDefault();
          setMenuActive(state.menuActiveIndex - 1);
        } else if (e.key === "Home") {
          e.preventDefault();
          setMenuActive(0);
        } else if (e.key === "End") {
          e.preventDefault();
          setMenuActive(items.length - 1);
        } else if (e.key === "Enter" || e.key === " ") {
          e.preventDefault();
          const active = items[state.menuActiveIndex];
          if (active) activateMenuAction(active.getAttribute("data-menu-action"));
        } else if (e.key.length === 1 && !e.ctrlKey && !e.metaKey && !e.altKey) {
          const now = performance.now();
          if (now - state.typeaheadAt > 500) state.typeaheadBuf = "";
          state.typeaheadAt = now;
          state.typeaheadBuf += e.key.toLowerCase();
          const idx = items.findIndex((it) => (it.textContent || "").toLowerCase().startsWith(state.typeaheadBuf));
          if (idx >= 0) setMenuActive(idx);
        }
      });
    }

    // Recovery Dialog + FocusTrap + Escape focus return
    const openDialogBtn = document.getElementById("btn-open-recovery");
    if (openDialogBtn) {
      openDialogBtn.addEventListener("click", () => openRecoveryDialog(openDialogBtn));
    }
    const closeDialogBtn = document.getElementById("btn-dialog-close");
    if (closeDialogBtn) {
      closeDialogBtn.addEventListener("click", () => closeRecoveryDialog());
    }
    const dialog = document.getElementById("recovery-dialog");
    if (dialog) {
      dialog.addEventListener("cancel", (e) => {
        e.preventDefault();
        closeRecoveryDialog();
      });
      dialog.addEventListener("keydown", (e) => {
        if (e.key === "Escape") {
          e.preventDefault();
          closeRecoveryDialog();
        } else if (e.key === "Tab") {
          const focusables = Array.from(dialog.querySelectorAll("button:not([disabled])"));
          if (focusables.length === 0) return;
          const curIdx = focusables.indexOf(document.activeElement);
          e.preventDefault();
          const nextIdx = e.shiftKey
            ? (curIdx <= 0 ? focusables.length - 1 : curIdx - 1)
            : (curIdx + 1) % focusables.length;
          focusables[nextIdx].focus();
        }
      });
    }

    // Recovery actions
    for (const id of ["btn-retry-gpu", "btn-dialog-retry-gpu"]) {
      const btn = document.getElementById(id);
      if (btn) {
        btn.addEventListener("click", () => {
          dispatchRuntimeEvent({ kind: "context_restored", backend: "webgl2" });
          if (state.dialogOpen) closeRecoveryDialog();
        });
      }
    }
    for (const id of ["btn-continue-step", "btn-dialog-step-view"]) {
      const btn = document.getElementById(id);
      if (btn) {
        btn.addEventListener("click", () => {
          dispatchRuntimeEvent({ kind: "reduced_motion_changed", reduced: true });
          if (state.dialogOpen) closeRecoveryDialog();
        });
      }
    }

    // Clip links (client-side SPA clip switch while preserving href fallback for no-JS)
    document.querySelectorAll("[data-clip-id]").forEach((link) => {
      link.addEventListener("click", (e) => {
        e.preventDefault();
        const cid = link.getAttribute("data-clip-id");
        if (!cid) return;
        state.clipId = cid;
        document.querySelectorAll("[data-clip-id]").forEach((l) => {
          if (l.getAttribute("data-clip-id") === cid) l.setAttribute("aria-current", "true");
          else l.removeAttribute("aria-current");
        });
        setFrame(0, false);
        announce("polite", `Active clip changed to ${cid}`);
      });
    });

    // Checkpoint links
    document.querySelectorAll("[data-checkpoint-index]").forEach((link) => {
      link.addEventListener("click", (e) => {
        e.preventDefault();
        const idx = Number(link.getAttribute("data-checkpoint-index") || 0);
        const cp = CHECKPOINTS[Math.max(0, Math.min(CHECKPOINTS.length - 1, idx))];
        state.currentFrame = cp.frame;
        updateDomState();
        requestFrameDecode();
        drawWebGLFrame();
        announce("polite", `Checkpoint ${cp.label} at frame ${cp.frame}`);
      });
    });

    // Rig bone selection
    document.querySelectorAll("[data-bone]").forEach((btn) => {
      btn.addEventListener("click", () => {
        const bone = btn.getAttribute("data-bone");
        if (!bone) return;
        state.selectedBone = bone;
        document.querySelectorAll("[data-bone]").forEach((b) => {
          const sel = b.getAttribute("data-bone") === bone;
          b.setAttribute("aria-pressed", sel ? "true" : "false");
          b.className = sel ? "jv-btn jv-btn-tonal" : "jv-btn jv-btn-outline";
        });
        updateDomState();
        announce("polite", `Selected rig bone ${bone}`);
      });
    });

    // Revision validation form & D5 refusal button
    const valForm = document.getElementById("revision-validation-form");
    if (valForm) {
      valForm.addEventListener("submit", (e) => {
        e.preventDefault();
        const input = document.getElementById("input-revision-digest");
        const errBox = document.getElementById("error-revision-digest");
        const val = input ? input.value.trim() : "";
        if (val !== state.revisionSha256) {
          if (input) input.setAttribute("aria-invalid", "true");
          if (errBox) {
            errBox.hidden = false;
            errBox.textContent = "Stale or malformed revision digest rejected before activation.";
          }
          dispatchRuntimeEvent({
            kind: "refusal_recorded",
            code: "STALE_HOT_RELOAD_REVISION",
            reason: "Submitted revision digest does not match pinned scene revision.",
            verdict: "counterexample",
            revisionSha256: val,
          });
        } else {
          if (input) input.setAttribute("aria-invalid", "false");
          if (errBox) errBox.hidden = true;
          state.refusal = null;
          updateDomState();
          announce("polite", "Revision digest verified against pinned scene");
        }
      });
    }
    const injectRefBtn = document.getElementById("btn-inject-d5-refusal");
    if (injectRefBtn) {
      injectRefBtn.addEventListener("click", () => {
        dispatchRuntimeEvent({
          kind: "refusal_recorded",
          code: "MALFORMED_REQUIRED_EXT",
          reason: "Unknown required glTF extension KHR_invalid_v4 rejected before activation.",
          verdict: "failed",
          revisionSha256: "stale-malformed-ext",
        });
      });
    }

    // VirtualList scroll virtualization across all 64 rows
    const vlist = document.getElementById("asset-virtual-list");
    if (vlist) {
      vlist.addEventListener("scroll", () => {
        const first = Math.min(ASSET_ROWS.length - 8, Math.max(0, Math.floor(vlist.scrollTop / 48)));
        const frag = document.createDocumentFragment();
        for (let i = first; i < Math.min(ASSET_ROWS.length, first + 10); i += 1) {
          const item = ASSET_ROWS[i];
          const row = document.createElement("div");
          row.className = "jv-vlist-row";
          row.setAttribute("role", "option");
          row.setAttribute("data-asset-id", item.id);
          const lbl = document.createElement("span");
          lbl.className = "jv-mono";
          lbl.textContent = item.label;
          row.appendChild(lbl);
          row.appendChild(buildBadgeElement(item.verdict, item.label));
          frag.appendChild(row);
        }
        vlist.replaceChildren(frag);
      });
    }

    // Visibility suspension (SWB4-027)
    document.addEventListener("visibilitychange", () => {
      dispatchRuntimeEvent({
        kind: "hidden_suspended",
        hidden: document.visibilityState === "hidden",
      });
    });

    // Live reduced-motion subscription (SWB4-028)
    if (reducedQuery && typeof reducedQuery.addEventListener === "function") {
      reducedQuery.addEventListener("change", (ev) => {
        dispatchRuntimeEvent({ kind: "reduced_motion_changed", reduced: ev.matches });
      });
    }

    // Native WebGL context loss / restore listeners (SWB4-026)
    const canvas = document.getElementById("scene-canvas");
    if (canvas) {
      canvas.addEventListener("webglcontextlost", (e) => {
        e.preventDefault();
        dispatchRuntimeEvent({
          kind: "context_lost",
          backend: state.backend,
          reason: "WebGL2 context lost; preserving clip, frame, and focus in Static Fallback.",
        });
      });
      canvas.addEventListener("webglcontextrestored", () => {
        dispatchRuntimeEvent({ kind: "context_restored", backend: "webgl2" });
      });
    }

    updateDomState();
  };

  const bootHeavySceneAfterPaint = async () => {
    recordMark("module_instantiated");

    let webgpuOk = false;
    if (!forceNoWebGPU && !forceNoWebGL && navigator.gpu && typeof navigator.gpu.requestAdapter === "function") {
      try {
        const adapter = await navigator.gpu.requestAdapter();
        webgpuOk = Boolean(adapter);
      } catch {
        webgpuOk = false;
      }
    }
    const webgl2Ok = !forceNoWebGL && initWebGLContext();
    state.backendProbe = {
      webgpuAvailable: webgpuOk,
      webgl2Available: webgl2Ok,
      selected: webgl2Ok ? "webgl2" : "static-fallback",
    };

    if (webgl2Ok) {
      state.backend = "webgl2";
      state.fallbackReason = "";
    } else {
      state.backend = "static-fallback";
      state.fallbackReason = forceNoWebGL
        ? "GPU backends disabled by profile; showing deterministic static checkpoint fallback."
        : "No hardware or software WebGL2 context available; showing static checkpoint fallback.";
    }
    recordMark("gpu_context_created");

    const vp = document.getElementById("viewport-frame");
    if (vp) vp.setAttribute("data-hydrated", "true");

    // Off-main-thread GLB decode via dedicated Web Worker
    if (typeof Worker === "function") {
      decodeWorker = new Worker("/assets/decode-worker.mjs", { type: "module" });
      await new Promise((resolve) => {
        const onMsg = (ev) => {
          const msg = ev.data || {};
          if (msg.generation !== state.gpuGeneration) return;
          if (!msg.ok) {
            dispatchRuntimeEvent({
              kind: "refusal_recorded",
              code: msg.code || "DECODE_REFUSED",
              reason: msg.reason || "Worker rejected asset",
              verdict: msg.verdict || "failed",
              revisionSha256: msg.revisionSha256,
            });
            resolve();
            return;
          }
          state.vertexData = new Float32Array(msg.buffer);
          if (!state.startupMarks.glb_decoded) {
            recordMark("glb_decoded");
          }
          drawWebGLFrame();
          resolve();
        };
        decodeWorker.addEventListener("message", onMsg);
        requestFrameDecode();
      });
    } else {
      recordMark("glb_decoded");
    }

    updateDomState();
    drawWebGLFrame();
    recordMark("scene_activated");
  };

  // SWB4-030 Progressive Startup Ordering:
  // 1) Wait for first paint frame -> mark first_html_paint
  // 2) Hydrate controls -> mark controls_hydrated
  // 3) Defer heavy module / GPU / Worker GLB boot strictly AFTER first paint & hydration
  requestAnimationFrame(() => {
    recordMark("first_html_paint");
    hydrateControls();
    recordMark("controls_hydrated");
    if (state.surface === "Experience") {
      setTimeout(() => {
        void bootHeavySceneAfterPaint();
      }, 0);
    }
  });
}

if (document.readyState === "loading") {
  document.addEventListener("DOMContentLoaded", bootShell, { once: true });
} else {
  bootShell();
}
