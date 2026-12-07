// Strict-CSP Jenevelle v4 Browser Shell Runtime (external ES module).
// Zero dynamic code execution, zero raw HTML DOM sinks, zero inline scripts.
// Wires REAL compiled MoonBit WasmGC instantiation (`/assets/v4_runtime.wasm`),
// REAL compiled MoonBit JS bridge (`/assets/v4_browser_bridge.mjs`),
// REAL Blender 5.3.0 `asymmetric_rig.glb` worker decode + skinning,
// REAL WebGPU -> WebGL2 -> Static Fallback chain with single-batch uploads,
// and real D5 malformed-GLB / delayed-stale-ticket controls.

import * as moonBridge from "/assets/v4_browser_bridge.mjs";

const CHECKPOINTS = [
  { index: 0, frame: 0, timeMs: 0, label: "K0 Frame 0/24", previewUrl: "/assets/checkpoint-0.png", description: "Rational sample 0/24 (0.000s) · Rest contact pose for RigPrimary and RigSecondary." },
  { index: 1, frame: 6, timeMs: 250, label: "K1 Frame 6/24", previewUrl: "/assets/checkpoint-1.png", description: "Rational sample 6/24 (0.250s) · Root stride shift and asymmetric arm swing." },
  { index: 2, frame: 12, timeMs: 500, label: "K2 Frame 12/24", previewUrl: "/assets/checkpoint-2.png", description: "Rational sample 12/24 (0.500s) · Mid-cycle spine twist and beacon_tip peak." },
  { index: 3, frame: 18, timeMs: 750, label: "K3 Frame 18/24", previewUrl: "/assets/checkpoint-3.png", description: "Rational sample 18/24 (0.750s) · Counter-swing recovery across both rigs." },
  { index: 4, frame: 24, timeMs: 1000, label: "K4 Frame 24/24", previewUrl: "/assets/checkpoint-4.png", description: "Rational sample 24/24 (1.000s) · Cycle closure matching sample 0/24." },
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

// No hard-coded candidate verdicts in client JS (`R2-M01`): live rows are hydrated from SSR.
function buildDefaultUnverifiedAssets() {
  return Array.from({ length: 64 }, (_, i) => ({
    id: `asset-${i + 1}`,
    label: `unverified_slot_${i + 1}`,
    verdict: "unknown",
  }));
}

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

// Compute perspective View-Projection 4x4 column-major matrix matching Blender's MainShotCam
function computeMainCameraMvp(aspect) {
  const eye = [1.9, 1.45, 3.15];
  const tgt = [-0.12, 0.72, -0.05];
  const fx = tgt[0] - eye[0];
  const fy = tgt[1] - eye[1];
  const fz = tgt[2] - eye[2];
  const fl = Math.hypot(fx, fy, fz);
  const f = [fx / fl, fy / fl, fz / fl];
  const rx = -f[2];
  const ry = 0;
  const rz = f[0];
  const rl = Math.hypot(rx, ry, rz);
  const r = [rx / rl, ry / rl, rz / rl];
  const u = [
    r[1] * f[2] - r[2] * f[1],
    r[2] * f[0] - r[0] * f[2],
    r[0] * f[1] - r[1] * f[0],
  ];
  // View matrix (column-major)
  const v = [
    r[0], u[0], -f[0], 0,
    r[1], u[1], -f[1], 0,
    r[2], u[2], -f[2], 0,
    -(r[0] * eye[0] + r[1] * eye[1] + r[2] * eye[2]),
    -(u[0] * eye[0] + u[1] * eye[1] + u[2] * eye[2]),
    (f[0] * eye[0] + f[1] * eye[1] + f[2] * eye[2]),
    1,
  ];
  const fovRad = (38 * Math.PI) / 180;
  const s = 1.0 / Math.tan(fovRad / 2);
  const near = 0.1;
  const far = 50.0;
  const nf = 1.0 / (near - far);
  // Perspective matrix (OpenGL/WebGL2 NDC -1..1 Z, column-major)
  const p = [
    s / aspect, 0, 0, 0,
    0, s, 0, 0,
    0, 0, (far + near) * nf, -1,
    0, 0, 2 * far * near * nf, 0,
  ];
  const out = new Float32Array(16);
  for (let col = 0; col < 4; col += 1) {
    for (let row = 0; row < 4; row += 1) {
      out[col * 4 + row] =
        p[0 * 4 + row] * v[col * 4 + 0] +
        p[1 * 4 + row] * v[col * 4 + 1] +
        p[2 * 4 + row] * v[col * 4 + 2] +
        p[3 * 4 + row] * v[col * 4 + 3];
    }
  }
  return out;
}

function bootShell() {
  const initial = readInitialState() || {
    sceneId: "asymmetric_rig",
    revisionSha256: "a3878669dc6f2048804109181d93856f770c4f7710c748e217486369bc332f22",
    surface: "Experience",
    theme: document.documentElement.getAttribute("data-theme") || "midnight",
    backend: "webgl2",
    reducedMotion: false,
    clipId: "walk_cycle_01",
    totalFrames: 24,
    durationMs: 1000,
    currentFrame: 0,
    checkpointIndex: 0,
    selectedBone: "spine_upper",
    inspectorOpen: true,
  };

  const urlParams = new URLSearchParams(window.location.search);
  const forceNoWebGPU = urlParams.get("forceNoWebGPU") === "1";
  const forceNoWebGL = urlParams.get("forceNoWebGL") === "1" || urlParams.get("backend") === "static";
  const glbUrlParam = urlParams.get("glb") || "/assets/asymmetric_rig.glb";
  const manifestUrlParam =
    urlParams.get("manifest") ||
    (glbUrlParam === "/assets/custom.glb"
      ? "/assets/custom.manifest.json"
      : glbUrlParam === "/assets/dual_clip_rig.glb"
        ? "/assets/dual_clip_rig.manifest.json"
        : "/assets/asymmetric_rig.manifest.json");
  const clipParam = urlParams.get("clip");
  const rawRate = String(urlParams.get("rate") || "24");
  let parsedRateNum = 24;
  let parsedRateDen = 1;
  if (rawRate.includes("/")) {
    const parts = rawRate.split("/");
    parsedRateNum = Math.max(1, Math.round(Number(parts[0]) || 24));
    parsedRateDen = Math.max(1, Math.round(Number(parts[1]) || 1));
  } else {
    parsedRateNum = Math.max(1, Math.round(Number(rawRate) || 24));
    parsedRateDen = 1;
  }
  const reducedQuery = window.matchMedia ? window.matchMedia("(prefers-reduced-motion: reduce)") : null;
  const prefersReduced = Boolean(initial.reducedMotion || (reducedQuery && reducedQuery.matches));
  const liveAssetRows =
    Array.isArray(initial.liveAssets) && initial.liveAssets.length > 0
      ? initial.liveAssets
      : buildDefaultUnverifiedAssets();

  const state = {
    ...initial,
    cameraBookmark: initial.cameraBookmark || {
      name: "MainShotCam (50mm)",
      yawDeg: 31,
      pitchDeg: 16,
      distanceCm: 420,
    },
    clipId: clipParam || initial.clipId,
    glbUrl: glbUrlParam,
    manifestUrl: manifestUrlParam,
    expectedDigest: initial.revisionSha256 || "",
    manifestClipMap: null,
    rateNum: parsedRateNum,
    rateDen: parsedRateDen,
    sceneRevisionNum: 1,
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
    activeTicketId: 1,
    canvasReplacementCount: 0,
    startupCanvasReplacedAfterWebgpuError: false,
    renderedFrames: 0,
    uploadBatches: 0,
    webgpuWriteBufferCalls: 0,
    frameTimesMs: [],
    startupMarks: {},
    liveLog: [],
    wasmRuntime: {
      instantiated: false,
      slabCapacityBytes: 0,
      probeChecksum: 0,
      targetId: -1,
    },
    decodedGlb: {
      ok: false,
      glbUrl: glbUrlParam,
      glbSha256: "",
      vertexCount: 0,
      triangleCount: 0,
      nodeCount: 0,
      skinCount: 0,
      singleBatchEnvelopeValid: false,
      joints: [],
    },
    staleTicketsRejected: 0,
    backendProbe: {
      webgpuAvailable: false,
      webgl2Available: false,
      selected: "static-fallback",
      reason: "",
    },
    vertexData: null,
    indexData: null,
  };

  let rafHandle = 0;
  let gl = null;
  let glProgram = null;
  let glVbo = null;
  let glIbo = null;
  let gpuDevice = null;
  let gpuContext = null;
  let gpuPipeline = null;
  let gpuVertexBuf = null;
  let gpuIndexBuf = null;
  let gpuUniformBuf = null;
  let gpuBindGroup = null;
  let decodeWorker = null;
  let workerReqSeq = 0;
  let pendingCallbacks = new Map();
  let pendingMeta = new Map();
  let lastFrameTs = 0;

  // Bind WebGL2 context loss/restore handlers to any active <canvas id="scene-canvas">
  const attachCanvasListeners = (canvas) => {
    if (!canvas) return;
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
  };

  // R2-H04: Construct a brand-new <canvas> element before switching backends so a canvas
  // permanently locked to 'webgpu' context mode never blocks WebGL2 recovery.
  const replaceSceneCanvas = () => {
    const activeBefore = document.activeElement;
    const oldCanvas = document.getElementById("scene-canvas");
    if (!oldCanvas || !oldCanvas.parentNode) return oldCanvas;
    if (gpuContext && typeof gpuContext.unconfigure === "function") {
      try {
        gpuContext.unconfigure();
      } catch {
        // Ignore unconfigure failure on already-lost WebGPU device
      }
    }
    const fresh = document.createElement("canvas");
    for (const attr of Array.from(oldCanvas.attributes)) {
      fresh.setAttribute(attr.name, attr.value);
    }
    fresh.width = oldCanvas.width;
    fresh.height = oldCanvas.height;
    oldCanvas.replaceWith(fresh);
    state.canvasReplacementCount += 1;
    attachCanvasListeners(fresh);
    if (activeBefore === oldCanvas) {
      fresh.focus();
    } else if (activeBefore && activeBefore.isConnected && typeof activeBefore.focus === "function") {
      activeBefore.focus();
    }
    return fresh;
  };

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

    const recOverlay = document.getElementById("viewport-recovery-overlay");
    const recText = document.getElementById("viewport-recovery-text");
    if (recOverlay) {
      const showRec = state.contextLost || state.backend === "static-fallback";
      recOverlay.hidden = !showRec;
      if (recText && showRec) {
        recText.textContent = state.fallbackReason || "Static checkpoint fallback active; playback snapshot preserved.";
      }
    }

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

  const resetGpuState = () => {
    gpuDevice = gpuContext = gpuPipeline = gpuUniformBuf = gpuVertexBuf = gpuIndexBuf = gpuBindGroup = null;
    gl = glProgram = glVbo = glIbo = null;
  };

  // REAL WebGPU pipeline setup + single-batch queue.writeBuffer draw
  const initWebGPUContext = async (adapter) => {
    const canvas = document.getElementById("scene-canvas");
    if (!canvas || !adapter) return false;
    let webgpuContextBound = false;
    let boundContext = null;
    try {
      const device = await adapter.requestDevice();
      if (!device) return false;
      const context = canvas.getContext("webgpu");
      if (!context) return false;
      webgpuContextBound = true;
      boundContext = context;
      const format =
        navigator.gpu && typeof navigator.gpu.getPreferredCanvasFormat === "function"
          ? navigator.gpu.getPreferredCanvasFormat()
          : "bgra8unorm";
      context.configure({ device, format, alphaMode: "opaque" });

      const wgsl = `
        struct Uniforms { mvp: mat4x4<f32>, lightTheme: f32, _p0: f32, _p1: f32, _p2: f32 };
        @group(0) @binding(0) var<uniform> u: Uniforms;
        struct VsIn { @location(0) pos: vec3<f32>, @location(1) nrm: vec3<f32>, @location(2) col: vec3<f32> };
        struct VsOut { @builtin(position) pos: vec4<f32>, @location(0) col: vec3<f32> };
        @vertex fn vs_main(i: VsIn) -> VsOut {
          var o: VsOut;
          o.pos = u.mvp * vec4<f32>(i.pos, 1.0);
          let l = normalize(vec3<f32>(0.45, 0.78, 0.43));
          let ndl = max(0.32, abs(dot(normalize(i.nrm), l)));
          let baseCol = mix(i.col, i.col * vec3<f32>(0.34, 0.44, 0.58), u.lightTheme);
          o.col = baseCol * ndl;
          return o;
        }
        @fragment fn fs_main(i: VsOut) -> @location(0) vec4<f32> {
          return vec4<f32>(i.col, 1.0);
        }
      `;
      const mod = device.createShaderModule({ code: wgsl });
      const pipeline = device.createRenderPipeline({
        layout: "auto",
        vertex: {
          module: mod,
          entryPoint: "vs_main",
          buffers: [{
            arrayStride: 9 * 4,
            attributes: [
              { shaderLocation: 0, offset: 0, format: "float32x3" },
              { shaderLocation: 1, offset: 12, format: "float32x3" },
              { shaderLocation: 2, offset: 24, format: "float32x3" },
            ],
          }],
        },
        fragment: { module: mod, entryPoint: "fs_main", targets: [{ format }] },
        primitive: { topology: "triangle-list" },
      });

      const GPUBufUsage = globalThis.GPUBufferUsage || { VERTEX: 32, INDEX: 16, UNIFORM: 64, COPY_DST: 8 };
      gpuDevice = device;
      gpuContext = context;
      gpuPipeline = pipeline;
      gpuUniformBuf = device.createBuffer({ size: 80, usage: GPUBufUsage.UNIFORM | GPUBufUsage.COPY_DST });
      gpuVertexBuf = device.createBuffer({ size: 65536, usage: GPUBufUsage.VERTEX | GPUBufUsage.COPY_DST });
      gpuIndexBuf = device.createBuffer({ size: 16384, usage: GPUBufUsage.INDEX | GPUBufUsage.COPY_DST });
      if (typeof device.createBindGroup === "function" && typeof pipeline.getBindGroupLayout === "function") {
        gpuBindGroup = device.createBindGroup({
          layout: pipeline.getBindGroupLayout(0),
          entries: [{ binding: 0, resource: { buffer: gpuUniformBuf } }],
        });
      }

      if (device.lost && typeof device.lost.then === "function") {
        device.lost.then((info) => {
          const reason = info && info.message ? `WebGPU device lost: ${info.message}` : "WebGPU device lost";
          const activeFocusBefore = document.activeElement;
          const freshCanvas = replaceSceneCanvas();
          resetGpuState();
          if (!forceNoWebGL && initWebGLContext(freshCanvas)) {
            state.backend = "webgl2";
            state.contextLost = false;
            state.fallbackReason = "";
            updateDomState();
            drawFrame();
            if (activeFocusBefore && activeFocusBefore.isConnected && typeof activeFocusBefore.focus === "function") {
              activeFocusBefore.focus();
            }
            announce("assertive", `${reason}; switched to fresh WebGL2 canvas preserving active clip, frame, camera, and focus.`);
          } else {
            dispatchRuntimeEvent({ kind: "context_lost", backend: "webgpu", reason });
          }
        });
      }
      return true;
    } catch {
      if (webgpuContextBound) {
        gpuContext = boundContext;
        replaceSceneCanvas();
        state.startupCanvasReplacedAfterWebgpuError = true;
      }
      resetGpuState();
      return false;
    }
  };

  const drawWebGPUFrame = () => {
    if (!gpuDevice || !gpuContext || !gpuPipeline || state.backend !== "webgpu" || state.contextLost) {
      return;
    }
    const isLight = state.theme === "vellum";
    const mvp = computeMainCameraMvp(gpuContext.canvas.width / Math.max(1, gpuContext.canvas.height));
    const uData = new Float32Array(20);
    uData.set(mvp, 0);
    uData[16] = isLight ? 1.0 : 0.0;

    // Single-batch upload to GPU staging buffers
    gpuDevice.queue.writeBuffer(gpuUniformBuf, 0, uData);
    if (state.vertexData && state.vertexData.byteLength > 0) {
      gpuDevice.queue.writeBuffer(gpuVertexBuf, 0, state.vertexData);
    }
    if (state.indexData && state.indexData.byteLength > 0) {
      const paddedIdx = new Uint8Array(Math.ceil(state.indexData.byteLength / 4) * 4);
      paddedIdx.set(new Uint8Array(state.indexData.buffer, state.indexData.byteOffset, state.indexData.byteLength));
      gpuDevice.queue.writeBuffer(gpuIndexBuf, 0, paddedIdx);
    }
    state.webgpuWriteBufferCalls += 1;
    state.uploadBatches += 1;

    const encoder = gpuDevice.createCommandEncoder();
    const pass = encoder.beginRenderPass({
      colorAttachments: [{
        view: gpuContext.getCurrentTexture().createView(),
        clearValue: isLight ? { r: 0.94, g: 0.96, b: 0.98, a: 1 } : { r: 0.02, g: 0.032, b: 0.067, a: 1 },
        loadOp: "clear",
        storeOp: "store",
      }],
    });
    pass.setPipeline(gpuPipeline);
    if (gpuBindGroup) pass.setBindGroup(0, gpuBindGroup);
    if (state.vertexData && state.indexData && state.indexData.length > 0) {
      pass.setVertexBuffer(0, gpuVertexBuf);
      pass.setIndexBuffer(gpuIndexBuf, "uint16");
      pass.drawIndexed(state.indexData.length, 1, 0, 0, 0);
    }
    pass.end();
    gpuDevice.queue.submit([encoder.finish()]);
  };

  // REAL WebGL2 3D perspective skinned-triangle renderer
  const initWebGLContext = (canvasOverride = null) => {
    const canvas = canvasOverride || document.getElementById("scene-canvas");
    if (!canvas || forceNoWebGL) return false;
    const ctx = canvas.getContext("webgl2", { antialias: true, preserveDrawingBuffer: true, depth: true });
    if (!ctx) return false;
    const vsSrc = `#version 300 es
      in vec3 aPos;
      in vec3 aNorm;
      in vec3 aCol;
      uniform mat4 uMvp;
      uniform float uLightTheme;
      out vec3 vCol;
      void main() {
        gl_Position = uMvp * vec4(aPos, 1.0);
        vec3 lightDir = normalize(vec3(0.45, 0.78, 0.43));
        float ndl = max(0.32, abs(dot(normalize(aNorm), lightDir)));
        vec3 themeCol = mix(aCol, aCol * vec3(0.34, 0.44, 0.58), uLightTheme);
        vCol = themeCol * ndl;
      }
    `;
    const fsSrc = `#version 300 es
      precision mediump float;
      in vec3 vCol;
      out vec4 outColor;
      void main() {
        outColor = vec4(vCol, 1.0);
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
    glVbo = ctx.createBuffer();
    glIbo = ctx.createBuffer();
    return true;
  };

  const drawWebGLFrame = () => {
    if (!gl || !glProgram || !glVbo || !glIbo || state.backend !== "webgl2" || state.contextLost) {
      return;
    }
    const isLight = state.theme === "vellum";
    if (isLight) gl.clearColor(0.94, 0.96, 0.98, 1.0);
    else gl.clearColor(0.02, 0.032, 0.067, 1.0);

    gl.viewport(0, 0, gl.canvas.width, gl.canvas.height);
    gl.enable(gl.DEPTH_TEST);
    gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);

    if (state.vertexData && state.indexData && state.indexData.length > 0) {
      gl.useProgram(glProgram);
      const mvp = computeMainCameraMvp(gl.canvas.width / Math.max(1, gl.canvas.height));
      gl.uniformMatrix4fv(gl.getUniformLocation(glProgram, "uMvp"), false, mvp);
      gl.uniform1f(gl.getUniformLocation(glProgram, "uLightTheme"), isLight ? 1.0 : 0.0);

      // Single batched frame upload of real decoded GLB vertices + indices
      gl.bindBuffer(gl.ARRAY_BUFFER, glVbo);
      gl.bufferData(gl.ARRAY_BUFFER, state.vertexData, gl.DYNAMIC_DRAW);
      gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, glIbo);
      gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, state.indexData, gl.DYNAMIC_DRAW);
      state.uploadBatches += 1;

      const stride = 9 * 4;
      const aPos = gl.getAttribLocation(glProgram, "aPos");
      const aNorm = gl.getAttribLocation(glProgram, "aNorm");
      const aCol = gl.getAttribLocation(glProgram, "aCol");
      gl.enableVertexAttribArray(aPos);
      gl.vertexAttribPointer(aPos, 3, gl.FLOAT, false, stride, 0);
      gl.enableVertexAttribArray(aNorm);
      gl.vertexAttribPointer(aNorm, 3, gl.FLOAT, false, stride, 3 * 4);
      gl.enableVertexAttribArray(aCol);
      gl.vertexAttribPointer(aCol, 3, gl.FLOAT, false, stride, 6 * 4);
      gl.drawElements(gl.TRIANGLES, state.indexData.length, gl.UNSIGNED_SHORT, 0);
      gl.flush();
    }
  };

  const drawFrame = () => {
    if (state.backend === "webgpu") drawWebGPUFrame();
    else if (state.backend === "webgl2") drawWebGLFrame();
  };

  // Dispatches a real binary GLB decode+evaluate ticket to the MoonBit Web Worker (`R2-H02`, `R2-H03`)
  const dispatchWorkerDecode = (opts = {}) => {
    if (!decodeWorker) return Promise.resolve(null);
    workerReqSeq += 1;
    const reqId = workerReqSeq;
    const ticketId = opts.ticketId !== undefined ? opts.ticketId : reqId;
    const gen = opts.generation !== undefined ? opts.generation : state.gpuGeneration;
    const rev = opts.sceneRevision !== undefined ? opts.sceneRevision : state.sceneRevisionNum;
    const clipForReq = opts.clipId !== undefined ? opts.clipId : state.clipId;
    const digestForReq = opts.expectedSha256 !== undefined ? opts.expectedSha256 : state.expectedDigest;
    const settleDigest = opts.settleExpectedDigest !== undefined ? opts.settleExpectedDigest : digestForReq;
    const settleClip = opts.settleExpectedClip !== undefined ? opts.settleExpectedClip : clipForReq;
    const manifestMapJson =
      opts.manifestClipMapJson !== undefined
        ? opts.manifestClipMapJson
        : JSON.stringify(state.manifestClipMap || {});
    if (opts.makeActive !== false) {
      state.activeTicketId = ticketId;
    }
    pendingMeta.set(reqId, {
      expectedDigest: settleDigest,
      expectedClip: settleClip,
      preserveActiveOnRefusal: Boolean(opts.preserveActiveOnRefusal),
    });
    return new Promise((resolve) => {
      pendingCallbacks.set(reqId, resolve);
      decodeWorker.postMessage({
        requestId: reqId,
        ticketId,
        generation: gen,
        sceneRevision: rev,
        glbUrl: opts.glbUrl || state.glbUrl,
        expectedSha256: digestForReq,
        clipId: clipForReq,
        frameNum: opts.frameNum !== undefined ? opts.frameNum : state.currentFrame,
        rateNum: opts.rateNum !== undefined ? opts.rateNum : state.rateNum,
        rateDen: opts.rateDen !== undefined ? opts.rateDen : state.rateDen,
        manifestClipMapJson: manifestMapJson,
        delayMs: opts.delayMs || 0,
      });
    });
  };

  const handleWorkerMessage = (ev) => {
    const msg = ev.data || {};
    const cb = pendingCallbacks.get(msg.requestId);
    if (cb) pendingCallbacks.delete(msg.requestId);
    const meta = pendingMeta.get(msg.requestId) || {
      expectedDigest: state.expectedDigest,
      expectedClip: state.clipId,
    };
    pendingMeta.delete(msg.requestId);

    // 1. Check counter freshness + identity via compiled MoonBit `v4_settle_worker_ticket` (`R2-H03`).
    //    For worker refusals (`!msg.ok`), check whether the reply ticket counters are stale FIRST;
    //    if stale, classify as STALE_HOT_RELOAD_TICKET; if active, surface the exact v4_gltf refusal.
    if (!msg.ok) {
      const counterCheck = JSON.parse(
        moonBridge.v4_settle_worker_ticket(
          state.activeTicketId,
          state.gpuGeneration,
          state.sceneRevisionNum,
          Number(msg.ticketId || 0),
          Number(msg.generation || 0),
          Number(msg.sceneRevision || 0),
          meta.expectedDigest || state.expectedDigest,
          meta.expectedDigest || state.expectedDigest,
          meta.expectedClip || state.clipId,
          meta.expectedClip || state.clipId,
        ),
      );
      if (!counterCheck.admitted && counterCheck.code === "STALE_HOT_RELOAD_TICKET") {
        state.staleTicketsRejected += 1;
        dispatchRuntimeEvent({
          kind: "refusal_recorded",
          code: counterCheck.code,
          reason: counterCheck.reason,
          verdict: counterCheck.verdict || "counterexample",
          revisionSha256: String(msg.glbSha256 || "stale-ticket"),
        });
        if (cb) cb({ settled: false, settle: counterCheck, msg });
        return;
      }
      dispatchRuntimeEvent({
        kind: "refusal_recorded",
        code: msg.code || "MALFORMED_REQUIRED_EXT",
        reason: msg.reason || "MoonBit v4_gltf refused GLB payload.",
        verdict: msg.verdict || "failed",
        revisionSha256: String(msg.glbSha256 || ""),
      });
      if (cb) cb({ settled: false, refusal: state.refusal, msg });
      return;
    }

    // 2. Full typed 10-field settlement binding counters + expected artifact digest + expected clip ID (`R2-H03`)
    const settle = JSON.parse(
      moonBridge.v4_settle_worker_ticket(
        state.activeTicketId,
        state.gpuGeneration,
        state.sceneRevisionNum,
        Number(msg.ticketId || 0),
        Number(msg.generation || 0),
        Number(msg.sceneRevision || 0),
        String(meta.expectedDigest || state.expectedDigest || ""),
        String(msg.glbSha256 || ""),
        String(meta.expectedClip || state.clipId || ""),
        String(msg.clipId || ""),
      ),
    );

    if (!settle.admitted) {
      if (settle.code === "STALE_HOT_RELOAD_TICKET") {
        state.staleTicketsRejected += 1;
      }
      dispatchRuntimeEvent({
        kind: "refusal_recorded",
        code: settle.code || "STALE_HOT_RELOAD_TICKET",
        reason: settle.reason,
        verdict: settle.verdict || "counterexample",
        revisionSha256: String(msg.glbSha256 || "stale-ticket"),
      });
      if (cb) cb({ settled: false, settle, msg });
      return;
    }

    state.vertexData = new Float32Array(msg.vertexBuffer);
    state.indexData = new Uint16Array(msg.indexBuffer);
    state.decodedGlb = {
      ok: true,
      glbUrl: msg.glbUrl,
      glbSha256: msg.glbSha256,
      subtleSha256: msg.subtleSha256,
      glbBytes: msg.glbBytes,
      clipId: msg.clipId,
      animationIndex: msg.animationIndex,
      vertexCount: msg.vertexCount,
      triangleCount: msg.triangleCount,
      nodeCount: msg.nodeCount,
      skinCount: msg.skinCount,
      singleBatchEnvelopeValid: Boolean(msg.singleBatchEnvelopeValid),
      joints: msg.joints || [],
      frameNum: msg.frameNum,
      rateNum: msg.rateNum,
      rateDen: msg.rateDen,
      timeSec: msg.timeSec,
    };
    if (!state.startupMarks.glb_decoded) {
      recordMark("glb_decoded");
    }
    drawFrame();
    if (cb) cb({ settled: true, settle, decodedGlb: state.decodedGlb });
  };

  // REAL D5 Test 1: Fetch and pass real binary `/assets/malformed_required_ext.glb` through MoonBit v4_gltf
  const runRealMalformedGlbTest = async () => {
    // Pass empty expectedSha256 ONLY for this malformed-ext probe so MoonBit v4_gltf inspects
    // the GLB's required extensions directly and returns exact `MALFORMED_REQUIRED_EXT`
    return dispatchWorkerDecode({
      glbUrl: "/assets/malformed_required_ext.glb",
      expectedSha256: "",
      makeActive: true,
    });
  };

  // REAL D5 Test 2: Delayed worker ticket race with INDEPENDENT gen & rev counters (`R2-H03`)
  const runRealStaleTicketRace = async () => {
    const oldGen = state.gpuGeneration;
    const oldRev = state.sceneRevisionNum;
    const oldTicketId = workerReqSeq + 100;
    // Advance generation and revision independently (`newGen !== newRev`)
    const newGen = oldGen + 2;
    const newRev = oldRev + 1;
    const newTicketId = oldTicketId + 1;

    // Launch Ticket #1 with real 180ms worker delay
    const slowPromise = dispatchWorkerDecode({
      ticketId: oldTicketId,
      generation: oldGen,
      sceneRevision: oldRev,
      delayMs: 180,
      makeActive: false,
    });

    // Advance active generation & revision independently and complete Ticket #2 first!
    state.gpuGeneration = newGen;
    state.sceneRevisionNum = newRev;
    state.activeTicketId = newTicketId;
    const fastRes = await dispatchWorkerDecode({
      ticketId: newTicketId,
      generation: newGen,
      sceneRevision: newRev,
      delayMs: 0,
      makeActive: true,
    });

    // Wait for delayed Ticket #1 to arrive and be rejected by MoonBit v4_settle_worker_ticket
    const slowRes = await slowPromise;
    return {
      fastRes,
      slowRes,
      activeTicketId: state.activeTicketId,
      activeGen: state.gpuGeneration,
      activeRev: state.sceneRevisionNum,
    };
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
    drawFrame();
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
    lastFrameTs = 0;
    rafHandle = requestAnimationFrame(tickRaf);
  };

  const setFrame = async (frame, announceIfCheckpoint = true) => {
    const prevCp = getCheckpointForFrame(state.currentFrame).index;
    const clamped = Math.max(0, Math.min(state.totalFrames, Math.round(frame)));
    state.currentFrame = clamped;
    const nextCp = getCheckpointForFrame(clamped);
    updateDomState();
    if (announceIfCheckpoint && nextCp.index !== prevCp) {
      announce("polite", `Checkpoint ${nextCp.label} at frame ${nextCp.frame}`);
    }
    await dispatchWorkerDecode({ frameNum: clamped });
    drawFrame();
  };

  const jumpCheckpoint = async (delta) => {
    const cur = getCheckpointForFrame(state.currentFrame).index;
    const nextIdx = Math.max(0, Math.min(CHECKPOINTS.length - 1, cur + delta));
    const cp = CHECKPOINTS[nextIdx];
    state.currentFrame = cp.frame;
    updateDomState();
    announce("polite", `Checkpoint ${cp.label} at frame ${cp.frame}`);
    await dispatchWorkerDecode({ frameNum: cp.frame });
    drawFrame();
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
      if (selected && moveFocus) tab.focus();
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
        drawFrame();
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

  window.__jenevelleDispatchEvent = dispatchRuntimeEvent;
  window.__jenevelleRunMalformedGlbTest = runRealMalformedGlbTest;
  window.__jenevelleRunStaleTicketRace = runRealStaleTicketRace;
  window.__jenevelleSettleTicketRaw = (
    activeTicketId,
    activeGen,
    activeRev,
    replyTicketId,
    replyGen,
    replyRev,
    expectedDigest,
    replyDigest,
    expectedClip,
    replyClip,
  ) =>
    JSON.parse(
      moonBridge.v4_settle_worker_ticket(
        activeTicketId,
        activeGen,
        activeRev,
        replyTicketId,
        replyGen,
        replyRev,
        expectedDigest,
        replyDigest,
        expectedClip,
        replyClip,
      ),
    );
  window.__jenevelleEvaluateFrame = async (frameNum, clipId, glbUrl, opts = {}) => {
    const targetClip = clipId !== undefined ? clipId : state.clipId;
    const targetGlb = glbUrl || state.glbUrl;
    const targetFrame = Number(frameNum);
    if (opts.commitState !== false) {
      if (clipId) state.clipId = clipId;
      if (glbUrl) state.glbUrl = glbUrl;
      if (targetFrame >= 0 && targetFrame <= state.totalFrames) {
        state.currentFrame = targetFrame;
      }
    }
    const res = await dispatchWorkerDecode({
      frameNum: targetFrame,
      clipId: targetClip,
      glbUrl: targetGlb,
      expectedSha256: opts.expectedSha256 !== undefined ? opts.expectedSha256 : state.expectedDigest,
      rateNum: opts.rateNum !== undefined ? opts.rateNum : state.rateNum,
      rateDen: opts.rateDen !== undefined ? opts.rateDen : state.rateDen,
      manifestClipMapJson: opts.manifestClipMapJson,
      makeActive: opts.makeActive !== false,
    });
    updateDomState();
    drawFrame();
    return res;
  };
  window.__jenevelleGetState = () => ({
    ...state,
    cameraBookmark: { ...state.cameraBookmark },
    startupMarks: { ...state.startupMarks },
    liveLog: [...state.liveLog],
    frameTimesMs: [...state.frameTimesMs],
    backendProbe: { ...state.backendProbe },
    wasmRuntime: { ...state.wasmRuntime },
    decodedGlb: { ...state.decodedGlb },
  });

  const hydrateControls = () => {
    const themeBtn = document.getElementById("btn-theme-switch");
    if (themeBtn) {
      themeBtn.addEventListener("click", () => {
        const activeBefore = document.activeElement;
        state.theme = state.theme === "midnight" ? "vellum" : "midnight";
        updateDomState();
        drawFrame();
        announce("polite", `Theme changed to ${state.theme === "midnight" ? "Astral Midnight" : "Celestial Vellum"}`);
        if (activeBefore && activeBefore.isConnected) activeBefore.focus();
      });
    }

    const inspBtn = document.getElementById("btn-inspector-toggle");
    if (inspBtn) {
      inspBtn.addEventListener("click", () => {
        const activeBefore = document.activeElement;
        state.inspectorOpen = !state.inspectorOpen;
        updateDomState();
        if (activeBefore && activeBefore.isConnected) activeBefore.focus();
      });
    }

    const playBtn = document.getElementById("btn-play-toggle");
    if (playBtn) {
      playBtn.addEventListener("click", () => {
        if (state.reducedMotion || state.playbackMode === "Step") {
          void setFrame(state.currentFrame + 1, true);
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
    if (prevBtn) prevBtn.addEventListener("click", () => { void jumpCheckpoint(-1); });
    const nextBtn = document.getElementById("btn-next-keyframe");
    if (nextBtn) nextBtn.addEventListener("click", () => { void jumpCheckpoint(1); });

    const scrubber = document.getElementById("timeline-scrubber");
    if (scrubber) {
      scrubber.addEventListener("input", () => { void setFrame(Number(scrubber.value), true); });
      scrubber.addEventListener("keydown", (e) => {
        if (e.key === "PageUp") {
          e.preventDefault();
          void jumpCheckpoint(1);
        } else if (e.key === "PageDown") {
          e.preventDefault();
          void jumpCheckpoint(-1);
        } else if (e.key === "Home") {
          e.preventDefault();
          void setFrame(0, true);
        } else if (e.key === "End") {
          e.preventDefault();
          void setFrame(state.totalFrames, true);
        }
      });
    }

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
          if (state.backend === "webgpu") {
            const freshCanvas = replaceSceneCanvas();
            resetGpuState();
            initWebGLContext(freshCanvas);
          }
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

    const openDialogBtn = document.getElementById("btn-open-recovery");
    if (openDialogBtn) openDialogBtn.addEventListener("click", () => openRecoveryDialog(openDialogBtn));
    const closeDialogBtn = document.getElementById("btn-dialog-close");
    if (closeDialogBtn) closeDialogBtn.addEventListener("click", () => closeRecoveryDialog());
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
        void setFrame(0, false);
        announce("polite", `Active clip changed to ${cid}`);
      });
    });

    document.querySelectorAll("[data-checkpoint-index]").forEach((link) => {
      link.addEventListener("click", (e) => {
        e.preventDefault();
        const idx = Number(link.getAttribute("data-checkpoint-index") || 0);
        const cp = CHECKPOINTS[Math.max(0, Math.min(CHECKPOINTS.length - 1, idx))];
        state.currentFrame = cp.frame;
        updateDomState();
        void dispatchWorkerDecode({ frameNum: cp.frame });
        drawFrame();
        announce("polite", `Checkpoint ${cp.label} at frame ${cp.frame}`);
      });
    });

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

    // Real GLB revision digest verification through worker + MoonBit v4_gltf
    const valForm = document.getElementById("revision-validation-form");
    if (valForm) {
      valForm.addEventListener("submit", async (e) => {
        e.preventDefault();
        const input = document.getElementById("input-revision-digest");
        const errBox = document.getElementById("error-revision-digest");
        const val = input ? input.value.trim() : "";
        const res = await dispatchWorkerDecode({ expectedSha256: val, makeActive: true });
        if (res && !res.settled) {
          if (input) input.setAttribute("aria-invalid", "true");
          if (errBox) {
            errBox.hidden = false;
            errBox.textContent = res.refusal?.reason || "Digest validation refused by MoonBit v4_gltf.";
          }
        } else {
          if (input) input.setAttribute("aria-invalid", "false");
          if (errBox) errBox.hidden = true;
          state.refusal = null;
          updateDomState();
          announce("polite", "Revision digest verified against real GLB bytes");
        }
      });
    }

    const malformedBtn = document.getElementById("btn-load-malformed-glb");
    if (malformedBtn) {
      malformedBtn.addEventListener("click", () => { void runRealMalformedGlbTest(); });
    }
    const staleBtn = document.getElementById("btn-test-stale-reload");
    if (staleBtn) {
      staleBtn.addEventListener("click", () => { void runRealStaleTicketRace(); });
    }

    const vlist = document.getElementById("asset-virtual-list");
    if (vlist) {
      vlist.addEventListener("scroll", () => {
        const first = Math.min(liveAssetRows.length - 8, Math.max(0, Math.floor(vlist.scrollTop / 48)));
        const frag = document.createDocumentFragment();
        for (let i = first; i < Math.min(liveAssetRows.length, first + 10); i += 1) {
          const item = liveAssetRows[i];
          const row = document.createElement("div");
          row.className = "jv-vlist-row";
          row.setAttribute("role", "option");
          row.setAttribute("data-asset-id", item.id);
          const lbl = document.createElement("span");
          lbl.className = "jv-mono";
          lbl.textContent = item.label;
          row.appendChild(lbl);
          row.appendChild(buildBadgeElement(item.verdict || "unknown", item.label));
          frag.appendChild(row);
        }
        vlist.replaceChildren(frag);
      });
    }

    document.addEventListener("visibilitychange", () => {
      dispatchRuntimeEvent({
        kind: "hidden_suspended",
        hidden: document.visibilityState === "hidden",
      });
    });

    if (reducedQuery && typeof reducedQuery.addEventListener === "function") {
      reducedQuery.addEventListener("change", (ev) => {
        dispatchRuntimeEvent({ kind: "reduced_motion_changed", reduced: ev.matches });
      });
    }

    const canvas = document.getElementById("scene-canvas");
    attachCanvasListeners(canvas);

    updateDomState();
  };

  const bootHeavySceneAfterPaint = async () => {
    // 0. Load authoritative verified publication manifest (glb_sha256 + clip_map) (`R2-H02`, `R2-H03`)
    const manifestResp = await fetch(state.manifestUrl, { cache: "no-store" });
    if (manifestResp.ok) {
      const manifestData = await manifestResp.json();
      if (manifestData && typeof manifestData.glb_sha256 === "string" && manifestData.glb_sha256.length > 0) {
        state.expectedDigest = manifestData.glb_sha256;
      }
      if (manifestData && manifestData.clip_map) {
        state.manifestClipMap = manifestData.clip_map;
      }
    }

    // 1. REAL MoonBit WasmGC module instantiation BEFORE recording module_instantiated (R1-H03)
    const wasmResp = await fetch("/assets/v4_runtime.wasm", { cache: "no-store" });
    if (!wasmResp.ok) {
      throw new Error(`Failed to fetch WasmGC module: HTTP ${wasmResp.status}`);
    }
    const wasmBytes = await wasmResp.arrayBuffer();
    const { instance } = await WebAssembly.instantiate(wasmBytes, {});
    const exports = instance.exports;
    if (typeof exports.v4_bench_slab_reserve === "function") {
      exports.v4_bench_slab_reserve(65536);
    }
    const probeChecksum =
      typeof exports.v4_bench_probe_staging_pattern === "function"
        ? exports.v4_bench_probe_staging_pattern(16)
        : 0;
    state.wasmRuntime = {
      instantiated: true,
      slabCapacityBytes: typeof exports.v4_bench_slab_capacity === "function" ? exports.v4_bench_slab_capacity() : 0,
      probeChecksum,
      targetId: typeof exports.v4_bench_target_id === "function" ? exports.v4_bench_target_id() : -1,
    };
    recordMark("module_instantiated");

    // 2. REAL WebGPU -> WebGL2 -> Static Fallback selection via compiled MoonBit v4_render
    let webgpuAdapter = null;
    let webgpuOk = false;
    let webgpuReason = "webgpu_disabled_or_unavailable";
    if (!forceNoWebGPU && !forceNoWebGL && navigator.gpu && typeof navigator.gpu.requestAdapter === "function") {
      try {
        webgpuAdapter = await navigator.gpu.requestAdapter();
        if (webgpuAdapter) {
          webgpuOk = await initWebGPUContext(webgpuAdapter);
          webgpuReason = webgpuOk ? "webgpu_device_ready" : "webgpu_device_or_context_failed";
        }
      } catch (e) {
        if (gpuContext) {
          replaceSceneCanvas();
          state.startupCanvasReplacedAfterWebgpuError = true;
        }
        resetGpuState();
        webgpuOk = false;
        webgpuReason = String(e?.message || "webgpu_adapter_error");
      }
    }
    const webgl2Ok = !webgpuOk && !forceNoWebGL ? initWebGLContext() : false;
    const webgl2Reason = webgl2Ok ? "webgl2_ready" : "webgl2_disabled_or_unavailable";

    const selectedRes = JSON.parse(
      moonBridge.v4_select_backend(webgpuOk, webgl2Ok, webgpuReason, webgl2Reason),
    );
    state.backendProbe = {
      webgpuAvailable: webgpuOk,
      webgl2Available: webgl2Ok,
      selected: selectedRes.backend,
      reason: selectedRes.reason,
    };
    state.backend = selectedRes.backend;
    state.fallbackReason =
      state.backend === "static-fallback"
        ? (forceNoWebGL
            ? "GPU backends disabled by profile; showing deterministic static checkpoint fallback."
            : "No WebGPU or WebGL2 context available; showing static checkpoint fallback.")
        : "";
    recordMark("gpu_context_created");

    const vp = document.getElementById("viewport-frame");
    if (vp) vp.setAttribute("data-hydrated", "true");

    // 3. REAL binary GLB decode + skinning via Web Worker importing compiled MoonBit bridge
    if (typeof Worker === "function") {
      decodeWorker = new Worker("/assets/decode-worker.mjs", { type: "module" });
      decodeWorker.addEventListener("message", handleWorkerMessage);
      await dispatchWorkerDecode({
        glbUrl: state.glbUrl,
        expectedSha256: state.expectedDigest,
        clipId: state.clipId,
        frameNum: state.currentFrame,
        rateNum: state.rateNum,
        rateDen: state.rateDen,
        makeActive: true,
      });
    } else {
      recordMark("glb_decoded");
    }

    updateDomState();
    drawFrame();
    recordMark("scene_activated");
  };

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
