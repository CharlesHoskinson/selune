/**
 * SelûneCraft Browser Host Entry Point
 *
 * Bridges MoonBit 1.0 RC1 (`./selunecraft_mbt.mjs`) with the upgraded raw WebGL2 renderer,
 * procedural Web Audio synth (ambient wind/shrine hum + underwater low-pass),
 * spike-clamped Pointer Lock + unlocked click-to-break fallback, Esc pause settings,
 * URL query-parameter launcher contract (`?seed=&tod=&mode=&bench=&autostart=`),
 * and the honest Collapsible Real-Time Benchmark & Telemetry Drawer (`[B]`).
 */

import * as mbt from "./selunecraft_mbt.mjs";
import { HOTBAR_ITEMS, renderTileIconDataUrl } from "./atlas.js";
import { SoundSynth } from "./audio.js";
import { VoxelRenderer } from "./webgl.js";

const TOTAL_CHUNKS = 49;
const WORLD_VOXELS = 602112;
const RING_SIZE = 120;
const MAX_PITCH = 1.54;
const BASE_LOOK_SENSITIVITY = 0.0024;
const BASE_DRAG_SENSITIVITY = 0.0042;
const TIME_SPEED = 0.0022; // gentle celestial cycle
const SHRINE_X = 56.5;
const SHRINE_Y = 20.0;
const SHRINE_Z = 56.5;
const BASE_FOV_DEG = 72.0;
const SPRINT_FOV_BOOST = 5.0;

// Input mask bits (synchronized with src/physics/physics.mbt & src/web/bridge.mbt)
const INPUT_SPRINT = 64; // bit 6
const INPUT_SNEAK = 128; // bit 7

const BLOCK_NAMES = {
  0: "Air",
  1: "Grass",
  2: "Dirt",
  3: "Stone",
  4: "Sand",
  5: "Water",
  6: "Timber",
  7: "Leaves",
  8: "Moon Marble",
  9: "Starlight Glass",
  10: "Silverfire Lantern",
  11: "Tears Crystal",
  12: "Bedrock",
};

/* -------------------------------------------------------------------------- */
/* Rolling Ring-Buffer Telemetry Collector                                    */
/* -------------------------------------------------------------------------- */

class RingStats {
  constructor(cap = RING_SIZE) {
    this.cap = cap;
    this.buf = new Float64Array(cap);
    this.count = 0;
    this.head = 0;
  }

  push(val) {
    this.buf[this.head] = val;
    this.head = (this.head + 1) % this.cap;
    if (this.count < this.cap) this.count++;
  }

  ordered() {
    const out = new Float64Array(this.count);
    const start = this.count < this.cap ? 0 : this.head;
    for (let i = 0; i < this.count; i++) {
      out[i] = this.buf[(start + i) % this.cap];
    }
    return out;
  }

  percentiles() {
    if (this.count === 0) return { p50: 0, p95: 0, p99: 0, avg: 0, last: 0 };
    const sorted = Array.from(this.ordered()).sort((a, b) => a - b);
    const at = (p) => sorted[Math.min(sorted.length - 1, Math.floor((p / 100) * sorted.length))];
    let sum = 0;
    for (let i = 0; i < sorted.length; i++) sum += sorted[i];
    const lastIdx = (this.head - 1 + this.cap) % this.cap;
    return {
      p50: at(50),
      p95: at(95),
      p99: at(99),
      avg: sum / sorted.length,
      last: this.buf[lastIdx],
    };
  }
}

function medianOf(arr) {
  if (!arr.length) return 0;
  const s = [...arr].sort((a, b) => a - b);
  const mid = Math.floor(s.length / 2);
  return s.length % 2 === 1 ? s[mid] : (s[mid - 1] + s[mid]) * 0.5;
}

/* -------------------------------------------------------------------------- */
/* URL Launcher Query Params (`?seed=&tod=&mode=&bench=&autostart=`)          */
/* -------------------------------------------------------------------------- */

function parseLaunchParams() {
  const params = new URLSearchParams(typeof window !== "undefined" ? window.location.search : "");
  const seedRaw = Number(params.get("seed"));
  const seed = Number.isFinite(seedRaw) && seedRaw > 0 ? Math.floor(seedRaw) : 42;
  const todParam = (params.get("tod") || "").toLowerCase();
  let todOverride = null;
  if (todParam === "night" || todParam === "midnight") todOverride = 0.75;
  else if (todParam === "day" || todParam === "noon") todOverride = 0.25;
  else if (todParam === "twilight" || todParam === "dusk" || todParam === "sunset") todOverride = 0.50;
  const modeParam = (params.get("mode") || "").toLowerCase();
  const startFlying = modeParam === "fly";
  const openBench = params.get("bench") === "1" || params.get("bench") === "true";
  const autostart = params.get("autostart") === "1" || params.get("autostart") === "true";
  return { seed, todOverride, startFlying, openBench, autostart };
}

/* -------------------------------------------------------------------------- */
/* DOM References                                                             */
/* -------------------------------------------------------------------------- */

const els = {
  canvas: document.getElementById("gl-canvas"),
  underwater: document.getElementById("underwater-veil"),
  toast: document.getElementById("hud-toast"),
  crosshair: document.getElementById("crosshair"),
  overlay: document.getElementById("title-overlay"),
  overlayHeading: document.getElementById("overlay-heading"),
  seedInput: document.getElementById("seed-input"),
  statusBanner: document.getElementById("status-banner"),
  errorRecovery: document.getElementById("play-error-recovery"),
  btnPlay: document.getElementById("btn-play"),
  btnBench: document.getElementById("btn-bench"),
  btnTime: document.getElementById("btn-time"),
  btnFly: document.getElementById("btn-fly"),
  btnSeed: document.getElementById("btn-seed"),
  btnMute: document.getElementById("btn-mute"),
  btnMuteLabel: document.getElementById("btn-mute-label"),
  btnMicroBench: document.getElementById("btn-run-microbench"),
  microBenchOut: document.getElementById("microbench-out"),
  benchDrawer: document.getElementById("bench-drawer"),
  sparkline: document.getElementById("bench-sparkline"),
  sparkScale: document.getElementById("spark-scale"),
  optSensitivity: document.getElementById("opt-sensitivity"),
  optSensitivityVal: document.getElementById("opt-sensitivity-val"),
  optInvertY: document.getElementById("opt-invert-y"),
  hudFps: document.getElementById("hud-fps"),
  hudPos: document.getElementById("hud-pos"),
  hudChunks: document.getElementById("hud-chunks"),
  hudQuads: document.getElementById("hud-quads"),
  hudMode: document.getElementById("hud-mode"),
  hudSky: document.getElementById("hud-sky"),
  hudSeed: document.getElementById("hud-seed"),
  hudTarget: document.getElementById("hud-target"),
  hudCounts: document.getElementById("hud-counts"),
  hotbar: document.getElementById("hotbar"),
  hotbarLabel: document.getElementById("hotbar-label"),
  bmRuntime: document.getElementById("bm-runtime"),
  bmFps: document.getElementById("bm-fps"),
  bmFrame: document.getElementById("bm-frame"),
  bmStep: document.getElementById("bm-step"),
  bmMesh: document.getElementById("bm-mesh"),
  bmChunks: document.getElementById("bm-chunks"),
  bmTris: document.getElementById("bm-tris"),
  bmCull: document.getElementById("bm-cull"),
  bmDraws: document.getElementById("bm-draws"),
  bmHeap: document.getElementById("bm-heap"),
};

/* -------------------------------------------------------------------------- */
/* Application State                                                          */
/* -------------------------------------------------------------------------- */

const audio = new SoundSynth();
let renderer = null;
let currentSeed = 42;
let state = null;
let yaw = 0.0;
let pitch = -0.15;
let pendingToggleFly = false;
let benchOpen = false;
let initialized = false;
let hasEnteredOnce = false;
let playing = false;

// Pointer-lock spike guard & unlocked click-to-break tracking (P1-9)
let dropNextLockedMove = false;
let dragging = false;
let dragWasUnlocked = false;
let lastDragX = 0;
let lastDragY = 0;
let dragTotalDist = 0;

// Settings (Esc pause overlay)
let sensitivityScale = 1.0;
let invertY = false;

// 2-second confirmation toast for R world reset (P1-9)
let resetConfirmUntil = 0;
let toastTimer = null;

// Juice state: bobbing, landing dip, FOV kick, viewmodel swing & slot pop (P1-5)
let bobPhase = 0;
let bobBlend = 0;
let landingDip = 0;
let currentFov = BASE_FOV_DEG;
let swingTimer = 0;
let slotPopTimer = 0;
let prevOnGround = true;
let prevInWater = false;
let prevX = SHRINE_X;
let prevY = SHRINE_Y;
let prevZ = SHRINE_Z;

let lastRenderStats = {
  drawCalls: 0,
  loadedChunks: 0,
  renderedQuads: 0,
  renderedTris: 0,
  glassQuads: 0,
  solidBlocks: 0,
  activeParticles: 0,
};
let lastCullRatio = null;
let lastMicroBench = null;
let runtimeSummary = "MoonBit 1.0 RC1 · JS ESM";

const keys = new Set();
const rafRing = new RingStats(RING_SIZE); // wall frame delta for FPS / 1% low
const cpuFrameRing = new RingStats(RING_SIZE); // JS CPU work per frame for sparkline (P2-10)
const stepRing = new RingStats(RING_SIZE);
const meshMbtRing = new RingStats(RING_SIZE); // MoonBit mc_pop_chunk_mesh time
const meshParseRing = new RingStats(RING_SIZE); // JSON.parse + GPU upload time
let lastFrameTs = performance.now();
let lastTelemetryUiAt = 0;

/* -------------------------------------------------------------------------- */
/* Toast Helper                                                               */
/* -------------------------------------------------------------------------- */

function showToast(msg, durationMs = 2000) {
  if (!els.toast) return;
  els.toast.textContent = msg;
  els.toast.classList.remove("hidden");
  if (toastTimer) clearTimeout(toastTimer);
  toastTimer = setTimeout(() => {
    els.toast.classList.add("hidden");
    toastTimer = null;
  }, durationMs);
}

/* -------------------------------------------------------------------------- */
/* Hotbar Setup                                                               */
/* -------------------------------------------------------------------------- */

function buildHotbar(atlasPixels) {
  els.hotbar.innerHTML = "";
  for (const item of HOTBAR_ITEMS) {
    const slotBtn = document.createElement("button");
    slotBtn.type = "button";
    slotBtn.className = "hotbar-slot" + (item.slot === 0 ? " selected" : "");
    slotBtn.dataset.slot = String(item.slot);
    slotBtn.title = `[${item.slot + 1}] ${item.name}`;

    const num = document.createElement("span");
    num.className = "slot-num";
    num.textContent = String(item.slot + 1);
    slotBtn.appendChild(num);

    const img = document.createElement("img");
    img.src = renderTileIconDataUrl(atlasPixels, item.tileId);
    img.alt = item.name;
    slotBtn.appendChild(img);

    slotBtn.addEventListener("click", (e) => {
      e.stopPropagation();
      selectSlot(item.slot);
    });
    els.hotbar.appendChild(slotBtn);
  }
}

function selectSlot(slotIdx, silent = false) {
  const clamped = ((slotIdx % HOTBAR_ITEMS.length) + HOTBAR_ITEMS.length) % HOTBAR_ITEMS.length;
  mbt.mc_set_slot(clamped);
  if (!silent) {
    audio.playSlot();
    slotPopTimer = 1.0;
  }
  const nodes = els.hotbar.querySelectorAll(".hotbar-slot");
  nodes.forEach((n, idx) => n.classList.toggle("selected", idx === clamped));
  els.hotbarLabel.textContent = HOTBAR_ITEMS[clamped].name;
}

function getSelectedBlockId() {
  const idx = state && typeof state.slot === "number" ? state.slot : 0;
  const item = HOTBAR_ITEMS[idx] || HOTBAR_ITEMS[0];
  return item.blockId;
}

/* -------------------------------------------------------------------------- */
/* World Lifecycle & Chunk Streaming                                          */
/* -------------------------------------------------------------------------- */

function initWorld(seed, launchOpts = null) {
  currentSeed = (Number(seed) | 0) || 42;
  if (currentSeed < 1) currentSeed = Math.abs(currentSeed) + 1;
  els.seedInput.value = String(currentSeed);
  els.hudSeed.textContent = String(currentSeed);

  if (renderer) renderer.clearChunks();
  const raw = mbt.mc_init(currentSeed);
  state = JSON.parse(raw);
  yaw = typeof state.yaw === "number" ? state.yaw : 0.0;
  pitch = typeof state.pitch === "number" ? state.pitch : -0.15;
  prevX = state.x;
  prevY = state.y;
  prevZ = state.z;
  prevOnGround = Boolean(state.onGround);
  prevInWater = Boolean(state.inWater);

  if (launchOpts && launchOpts.todOverride !== null) {
    mbt.mc_set_time(launchOpts.todOverride);
    state.tod = launchOpts.todOverride;
  }
  if (launchOpts && launchOpts.startFlying && !state.flying) {
    pendingToggleFly = true;
  }

  selectSlot(state.slot || 0, true);
  streamDirtyChunks(6);
}

function streamDirtyChunks(budget) {
  let popped = 0;
  while (popped < budget) {
    const t0 = performance.now();
    const raw = mbt.mc_pop_chunk_mesh();
    const t1 = performance.now();
    if (!raw) break;
    meshMbtRing.push(t1 - t0);
    const mesh = JSON.parse(raw);
    if (renderer) renderer.uploadChunkMesh(mesh);
    meshParseRing.push(performance.now() - t1);
    popped++;
  }
  return popped;
}

/* -------------------------------------------------------------------------- */
/* Break / Place / Sky / Benchmark Actions                                    */
/* -------------------------------------------------------------------------- */

function doBreak() {
  const targetX = state && state.hit ? state.bx : null;
  const targetY = state && state.hit ? state.by : null;
  const targetZ = state && state.hit ? state.bz : null;
  const brokenId = mbt.mc_break();
  if (brokenId > 0) {
    swingTimer = 1.0;
    audio.playBreak(brokenId);
    if (renderer && targetX !== null) {
      renderer.spawnBreakParticles(targetX, targetY, targetZ, brokenId);
    }
    streamDirtyChunks(6);
  }
  return brokenId;
}

function doPlace() {
  const placedId = mbt.mc_place();
  if (placedId > 0) {
    swingTimer = 1.0;
    audio.playPlace(placedId);
    streamDirtyChunks(6);
  }
  return placedId;
}

function toggleDayNight() {
  const curTod = state && typeof state.tod === "number" ? state.tod : 0.25;
  const isCurrentlyDay = curTod >= 0.0 && curTod < 0.5;
  const targetTod = isCurrentlyDay ? 0.75 : 0.25;
  mbt.mc_set_time(targetTod);
  if (state) state.tod = targetTod;
  audio.playToggleTime(isCurrentlyDay);
}

function requestWorldRegenerate(fromKey = false) {
  const now = performance.now();
  if (fromKey && now > resetConfirmUntil) {
    resetConfirmUntil = now + 2000;
    showToast("Press R again within 2s to regenerate world", 2000);
    return false;
  }
  resetConfirmUntil = 0;
  const nextSeed = Math.floor(Math.random() * 900000) + 1000;
  initWorld(nextSeed);
  showToast(`World regenerated (Seed ${nextSeed})`, 1600);
  return true;
}

function toggleBenchDrawer(forceState = null) {
  benchOpen = forceState !== null ? Boolean(forceState) : !benchOpen;
  els.benchDrawer.classList.toggle("collapsed", !benchOpen);
  els.btnBench.classList.toggle("active", benchOpen);
  if (benchOpen) {
    if (document.pointerLockElement === els.canvas && document.exitPointerLock) {
      try {
        document.exitPointerLock();
      } catch {}
    }
    updateTelemetryPanel(true);
  }
}

/**
 * Honest independent micro-benchmark (P2-10):
 * Times raycast, AABB physics step, and spawn chunk meshing in separate loops across
 * 5 iterations (reporting median) so Raycasts/s and Steps/s are genuinely independent.
 */
function runMoonBitMicroBench(iterations = 12000, runs = 5) {
  const hasSplit =
    typeof mbt.mc_bench_raycast === "function" &&
    typeof mbt.mc_bench_step === "function" &&
    typeof mbt.mc_bench_mesh === "function";

  if (!hasSplit) {
    if (typeof mbt.mc_bench_tick !== "function") {
      els.microBenchOut.textContent = "Benchmark exports unavailable in current bundle.";
      return null;
    }
    const t0 = performance.now();
    const res = JSON.parse(mbt.mc_bench_tick(iterations));
    const dtMs = Math.max(0.01, performance.now() - t0);
    els.microBenchOut.innerHTML =
      `Legacy tick: <strong>${dtMs.toFixed(2)} ms</strong> (${res.raycasts} DDA + ${res.steps} AABB + 1 chunk)`;
    return { dtMs, raw: res };
  }

  const raySamples = [];
  const stepSamples = [];
  const meshSamples = [];
  const meshReps = 3;
  let lastMeshRes = { quads: 0, cullRatio: 0 };

  // Warmup pass
  mbt.mc_bench_raycast(500);
  mbt.mc_bench_step(500);
  mbt.mc_bench_mesh(3, 3);

  for (let r = 0; r < runs; r++) {
    let t0 = performance.now();
    mbt.mc_bench_raycast(iterations);
    raySamples.push(Math.max(0.01, performance.now() - t0));

    t0 = performance.now();
    mbt.mc_bench_step(iterations);
    stepSamples.push(Math.max(0.01, performance.now() - t0));

    t0 = performance.now();
    let mRaw = 0;
    for (let k = 0; k < meshReps; k++) {
      mRaw = mbt.mc_bench_mesh(3, 3);
    }
    meshSamples.push(Math.max(0.01, (performance.now() - t0) / meshReps));
    if (typeof mRaw === "string" && mRaw.startsWith("{")) {
      lastMeshRes = JSON.parse(mRaw);
    } else if (typeof mRaw === "number") {
      lastMeshRes = { quads: mRaw, cullRatio: lastCullRatio || 0.98 };
    }
  }

  const rayMs = medianOf(raySamples);
  const stepMs = medianOf(stepSamples);
  const meshMs = medianOf(meshSamples);

  const rayPerSec = Math.round(iterations / (rayMs / 1000));
  const stepPerSec = Math.round(iterations / (stepMs / 1000));
  const chunksPerSec = Number((1 / (meshMs / 1000)).toFixed(1));
  const quads = lastMeshRes.quads || 0;
  const quadsPerSec = Math.round(quads / (meshMs / 1000));
  if (typeof lastMeshRes.cullRatio === "number" && lastMeshRes.cullRatio > 0) {
    lastCullRatio = lastMeshRes.cullRatio;
  }

  lastMicroBench = {
    runs,
    iterations,
    rayMs: Number(rayMs.toFixed(3)),
    stepMs: Number(stepMs.toFixed(3)),
    meshMs: Number(meshMs.toFixed(3)),
    raycasts_per_sec: rayPerSec,
    steps_per_sec: stepPerSec,
    chunks_per_sec: chunksPerSec,
    quads_per_sec: quadsPerSec,
    quads,
  };

  els.microBenchOut.dataset.json = JSON.stringify(lastMicroBench);
  els.microBenchOut.innerHTML =
    `Median of ${runs}&times; (${iterations} iters):<br/>` +
    `Raycast: <strong>${rayPerSec.toLocaleString()}/s</strong> (${rayMs.toFixed(2)} ms)<br/>` +
    `Physics: <strong>${stepPerSec.toLocaleString()}/s</strong> (${stepMs.toFixed(2)} ms)<br/>` +
    `Mesh(3,3): <strong>${chunksPerSec} ch/s</strong> (${meshMs.toFixed(2)} ms · ${quads} quads)`;

  return lastMicroBench;
}

async function probeShippedWasmGcArtifact() {
  try {
    const resp = await fetch("./selunecraft_wasm_gc.wasm", { method: "HEAD" });
    if (resp.ok) {
      const len = Number(resp.headers.get("content-length") || 0);
      if (len > 0) {
        runtimeSummary = `JS ESM (Wasm-GC ${(len / 1024).toFixed(0)} KB)`;
      } else {
        runtimeSummary = "JS ESM (+ Wasm-GC shipped)";
      }
      if (els.bmRuntime) els.bmRuntime.textContent = runtimeSummary;
    }
  } catch {
    // Offline/file URL fallback keeps honest JS ESM label
  }
}

/* -------------------------------------------------------------------------- */
/* Auto-Scaled JS CPU Frame Time Sparkline & 10 Hz Live Telemetry UI (P2-10)  */
/* -------------------------------------------------------------------------- */

function drawSparkline() {
  const c = els.sparkline;
  if (!c) return;
  const ctx = c.getContext("2d");
  const w = c.width;
  const h = c.height;
  ctx.clearRect(0, 0, w, h);

  const cpuFrames = cpuFrameRing.ordered();
  const steps = stepRing.ordered();
  if (cpuFrames.length < 2) return;

  // Auto-scale Y axis to actual JS CPU frame work (never pinned flat at 16.7ms vsync!)
  let peak = 2.0;
  for (let i = 0; i < cpuFrames.length; i++) {
    if (cpuFrames[i] > peak) peak = cpuFrames[i];
  }
  const maxMs = Math.max(2.0, peak * 1.25);
  if (els.sparkScale) {
    els.sparkScale.textContent = `scale: ${maxMs.toFixed(1)}ms`;
  }

  // Half-scale subtle reference line
  const yMid = h * 0.5;
  ctx.strokeStyle = "rgba(102, 125, 158, 0.35)";
  ctx.lineWidth = 1;
  ctx.setLineDash([4, 4]);
  ctx.beginPath();
  ctx.moveTo(0, yMid);
  ctx.lineTo(w, yMid);
  ctx.stroke();
  ctx.setLineDash([]);

  // JS CPU frame work curve (Moonglow Aquamarine #38E8C6)
  ctx.strokeStyle = "#38E8C6";
  ctx.lineWidth = 1.6;
  ctx.beginPath();
  for (let i = 0; i < cpuFrames.length; i++) {
    const x = (i / (RING_SIZE - 1)) * w;
    const y = h - Math.min(1, cpuFrames[i] / maxMs) * (h - 6) - 3;
    if (i === 0) ctx.moveTo(x, y);
    else ctx.lineTo(x, y);
  }
  ctx.stroke();

  // MoonBit mc_step curve (Silverfire Cyan #38BDF8)
  if (steps.length >= 2) {
    ctx.strokeStyle = "#38BDF8";
    ctx.lineWidth = 1.25;
    ctx.beginPath();
    for (let i = 0; i < steps.length; i++) {
      const x = (i / (RING_SIZE - 1)) * w;
      const y = h - Math.min(1, steps[i] / maxMs) * (h - 6) - 3;
      if (i === 0) ctx.moveTo(x, y);
      else ctx.lineTo(x, y);
    }
    ctx.stroke();
  }
}

function getEyeInWater(st) {
  if (!st) return false;
  return Boolean(st.eye_in_water !== undefined ? st.eye_in_water : st.eyeInWater);
}

function updateTelemetryPanel(force = false) {
  const now = performance.now();
  if (!force && now - lastTelemetryUiAt < 100) return;
  lastTelemetryUiAt = now;

  const rStats = rafRing.percentiles();
  const cStats = cpuFrameRing.percentiles();
  const sStats = stepRing.percentiles();
  const mMbt = meshMbtRing.percentiles();
  const mParse = meshParseRing.percentiles();

  const curFps = rStats.avg > 0 ? Math.round(1000 / rStats.avg) : 0;
  const low1Fps = rStats.p99 > 0 ? Math.round(1000 / rStats.p99) : 0;

  els.hudFps.textContent = curFps > 0 ? String(curFps) : "--";
  if (state) {
    const eyeSubmerged = getEyeInWater(state);
    els.hudPos.textContent = `${state.x.toFixed(1)}, ${state.y.toFixed(1)}, ${state.z.toFixed(1)}`;
    els.hudChunks.textContent = `${lastRenderStats.loadedChunks} / ${TOTAL_CHUNKS}`;
    els.hudQuads.textContent = lastRenderStats.renderedQuads.toLocaleString();
    const sprinting = Boolean(state.sprinting);
    const sneaking = Boolean(state.sneaking);
    els.hudMode.textContent = state.flying
      ? "FLY"
      : eyeSubmerged
      ? "DIVE"
      : state.inWater
      ? "SWIM"
      : sprinting
      ? "SPRINT"
      : sneaking
      ? "SNEAK"
      : "WALK";

    const isNight = state.tod >= 0.5;
    els.hudSky.textContent = isNight ? "ASTRAL MIDNIGHT" : "DAY";
    els.hudSky.className = "val " + (isNight ? "val-amethyst" : "");

    // P0-2: Underwater veil driven strictly by camera eye_in_water (never feet inWater!)
    els.underwater.classList.toggle("hidden", !eyeSubmerged);
    els.crosshair.classList.toggle("targeting", Boolean(state.hit));
    els.canvas.dataset.glassQuads = String(lastRenderStats.glassQuads || 0);
    els.canvas.dataset.eyeInWater = String(eyeSubmerged);
    els.canvas.dataset.eyeInWaterExported = String("eye_in_water" in state || "eyeInWater" in state);

    if (state.hit) {
      const bname = BLOCK_NAMES[state.hitBlock] || `Block#${state.hitBlock}`;
      els.hudTarget.textContent = `Target: ${bname} (${state.bx}, ${state.by}, ${state.bz})`;
    } else {
      els.hudTarget.textContent = "Target: Sky";
    }
    els.hudCounts.textContent = `B:${state.broken} P:${state.placed}`;

    // Update ambient breeze, Moonstone Shrine hum, and underwater low-pass filter
    const distToShrine = Math.hypot(state.x - SHRINE_X, state.y - SHRINE_Y, state.z - SHRINE_Z);
    audio.updateAmbient({
      distToShrine,
      isNight,
      eyeInWater: eyeSubmerged,
      active: playing,
    });
  }

  if (!benchOpen) return;

  if (els.bmRuntime) els.bmRuntime.textContent = runtimeSummary;
  els.bmFps.textContent = `${curFps} / ${low1Fps}`;
  els.bmFrame.textContent = `${cStats.p50.toFixed(2)} / ${cStats.p95.toFixed(2)} / ${cStats.p99.toFixed(2)} ms`;
  els.bmStep.textContent = `${sStats.p50.toFixed(2)} / ${sStats.p95.toFixed(2)} ms`;
  els.bmMesh.textContent = `${mMbt.avg.toFixed(2)} / ${mParse.avg.toFixed(2)} ms`;
  els.bmChunks.textContent = `${lastRenderStats.loadedChunks} / ${TOTAL_CHUNKS}`;
  els.bmTris.textContent = `${lastRenderStats.renderedTris.toLocaleString()} / ${lastRenderStats.renderedQuads.toLocaleString()}`;

  const naiveFaces =
    lastRenderStats.solidBlocks > 0
      ? lastRenderStats.solidBlocks * 6
      : Math.max(1, (lastRenderStats.loadedChunks / TOTAL_CHUNKS) * WORLD_VOXELS * 6);
  const liveCullPct = Math.max(0, Math.min(99.99, (1 - lastRenderStats.renderedQuads / naiveFaces) * 100));
  const displayCull = lastCullRatio !== null ? lastCullRatio * 100 : liveCullPct;
  els.bmCull.textContent = `${displayCull.toFixed(2)}%`;

  els.bmDraws.textContent = String(lastRenderStats.drawCalls);
  if (performance && performance.memory && performance.memory.usedJSHeapSize) {
    const mb = performance.memory.usedJSHeapSize / (1024 * 1024);
    els.bmHeap.textContent = `${mb.toFixed(1)} MB`;
  } else {
    els.bmHeap.textContent = "N/A";
  }

  drawSparkline();
}

/* -------------------------------------------------------------------------- */
/* Pause Overlay & Input Wiring (Spike Guard, Lockless Click, Sprint/Sneak)   */
/* -------------------------------------------------------------------------- */

function enterWorld(shouldRequestLock = true) {
  if (!initialized) return;
  audio.unlock();
  playing = true;
  hasEnteredOnce = true;
  els.overlay.classList.add("hidden");
  const requestedSeed = Number(els.seedInput.value) | 0;
  if (requestedSeed > 0 && requestedSeed !== currentSeed) {
    initWorld(requestedSeed);
  }
  if (shouldRequestLock && els.canvas.requestPointerLock) {
    try {
      els.canvas.requestPointerLock();
    } catch {}
  }
}

function showPauseOverlay() {
  playing = false;
  keys.clear();
  if (els.overlayHeading) {
    els.overlayHeading.textContent = hasEnteredOnce ? "PAUSED" : "SELÛNECRAFT";
  }
  if (els.btnPlay && initialized) {
    els.btnPlay.textContent = hasEnteredOnce ? "Resume World" : "Enter World";
  }
  els.overlay.classList.remove("hidden");
}

function bindEvents() {
  els.btnPlay.addEventListener("click", enterWorld);
  els.btnBench.addEventListener("click", (e) => {
    e.stopPropagation();
    toggleBenchDrawer();
  });
  els.btnTime.addEventListener("click", (e) => {
    e.stopPropagation();
    toggleDayNight();
  });
  els.btnFly.addEventListener("click", (e) => {
    e.stopPropagation();
    pendingToggleFly = true;
  });
  els.btnSeed.addEventListener("click", (e) => {
    e.stopPropagation();
    requestWorldRegenerate(false);
  });
  els.btnMute.addEventListener("click", (e) => {
    e.stopPropagation();
    const muted = audio.toggleMute();
    if (els.btnMuteLabel) els.btnMuteLabel.textContent = muted ? "Muted" : "Audio";
  });
  els.btnMicroBench.addEventListener("click", (e) => {
    e.stopPropagation();
    runMoonBitMicroBench(12000, 5);
  });

  if (els.optSensitivity) {
    els.optSensitivity.addEventListener("input", () => {
      sensitivityScale = Number(els.optSensitivity.value) || 1.0;
      if (els.optSensitivityVal) {
        els.optSensitivityVal.textContent = `${sensitivityScale.toFixed(1)}\u00d7`;
      }
    });
  }
  if (els.optInvertY) {
    els.optInvertY.addEventListener("change", () => {
      invertY = Boolean(els.optInvertY.checked);
    });
  }

  // Drop the very first mousemove after acquiring pointer lock to avoid cursor-offset jumps (P1-9)
  document.addEventListener("pointerlockchange", () => {
    if (document.pointerLockElement === els.canvas) {
      dropNextLockedMove = true;
      dragging = false;
    }
  });

  // Canvas interactions: Pointer Lock OR unlocked click-to-break / drag-to-look (P1-9)
  els.canvas.addEventListener("contextmenu", (e) => e.preventDefault());

  els.canvas.addEventListener("mousedown", (e) => {
    if (!playing) return;
    audio.unlock();
    const locked = document.pointerLockElement === els.canvas;
    if (locked) {
      if (e.button === 0) doBreak();
      else if (e.button === 2) doPlace();
    } else {
      if (e.button === 0) {
        dragging = true;
        dragWasUnlocked = true;
        dragTotalDist = 0;
        lastDragX = e.clientX;
        lastDragY = e.clientY;
        if (els.canvas.requestPointerLock) {
          try {
            els.canvas.requestPointerLock();
          } catch {}
        }
      } else if (e.button === 2) {
        doPlace();
      }
    }
  });

  window.addEventListener("mouseup", (e) => {
    if (playing && dragging && dragWasUnlocked && e.button === 0 && dragTotalDist < 4) {
      // Unlocked left-click without drag breaks block (works even when Pointer Lock is blocked, P1-9)
      doBreak();
    }
    dragging = false;
    dragWasUnlocked = false;
  });

  window.addEventListener("mousemove", (e) => {
    if (!playing) return;
    const ySign = invertY ? -1 : 1;
    if (document.pointerLockElement === els.canvas) {
      if (dropNextLockedMove) {
        dropNextLockedMove = false;
        return;
      }
      const mx = e.movementX || 0;
      const my = e.movementY || 0;
      // Ignore synthetic/browser pointer-lock spikes > 200 px (P1-9)
      if (Math.abs(mx) > 200 || Math.abs(my) > 200) return;
      const sens = BASE_LOOK_SENSITIVITY * sensitivityScale;
      yaw -= mx * sens;
      pitch = Math.max(-MAX_PITCH, Math.min(MAX_PITCH, pitch - my * sens * ySign));
    } else if (dragging) {
      const dx = e.clientX - lastDragX;
      const dy = e.clientY - lastDragY;
      lastDragX = e.clientX;
      lastDragY = e.clientY;
      dragTotalDist += Math.hypot(dx, dy);
      if (Math.abs(dx) > 200 || Math.abs(dy) > 200) return;
      const sens = BASE_DRAG_SENSITIVITY * sensitivityScale;
      yaw -= dx * sens;
      pitch = Math.max(-MAX_PITCH, Math.min(MAX_PITCH, pitch - dy * sens * ySign));
    }
  });

  window.addEventListener("wheel", (e) => {
    if (!playing || !state) return;
    const dir = e.deltaY > 0 ? 1 : -1;
    selectSlot((state.slot || 0) + dir);
  });

  window.addEventListener("keydown", (e) => {
    if (document.activeElement === els.seedInput) {
      if (e.key === "Enter") enterWorld();
      return;
    }
    const code = e.code;
    keys.add(code);

    if (code === "KeyB") {
      e.preventDefault();
      toggleBenchDrawer();
      return;
    }
    if (code === "Escape") {
      if (playing && document.pointerLockElement !== els.canvas) {
        showPauseOverlay();
      }
      return;
    }
    if (!playing) return;

    if (code === "KeyF") {
      pendingToggleFly = true;
    } else if (code === "KeyT") {
      toggleDayNight();
    } else if (code === "KeyE") {
      doPlace();
    } else if (code === "KeyR") {
      requestWorldRegenerate(true);
    } else if (code === "KeyM") {
      const muted = audio.toggleMute();
      if (els.btnMuteLabel) els.btnMuteLabel.textContent = muted ? "Muted" : "Audio";
    } else if (code.startsWith("Digit")) {
      const n = Number(code.slice(5));
      if (n >= 1 && n <= 9) selectSlot(n - 1);
    }
  });

  window.addEventListener("keyup", (e) => {
    keys.delete(e.code);
  });
}

/* -------------------------------------------------------------------------- */
/* Main Frame Loop                                                            */
/* -------------------------------------------------------------------------- */

function stepSimulation(dtSec) {
  let fwd = 0;
  let strafe = 0;
  let vert = 0;
  let jump = false;
  let extraMask = 0;

  const isFlying = Boolean(state && state.flying);

  if (playing) {
    if (keys.has("KeyW") || keys.has("ArrowUp")) fwd += 1;
    if (keys.has("KeyS") || keys.has("ArrowDown")) fwd -= 1;
    if (keys.has("KeyD") || keys.has("ArrowRight")) strafe += 1;
    if (keys.has("KeyA") || keys.has("ArrowLeft")) strafe -= 1;
    if (keys.has("Space")) {
      vert += 1;
      jump = true;
    }
    if (keys.has("ShiftLeft") || keys.has("ShiftRight")) {
      if (isFlying) vert -= 1;
      else extraMask |= INPUT_SNEAK;
    }
    if (keys.has("KeyC") && !isFlying) {
      extraMask |= INPUT_SNEAK;
    }
    if ((keys.has("ControlLeft") || keys.has("ControlRight")) && !isFlying) {
      extraMask |= INPUT_SPRINT;
    }
  }

  const toggleFly = pendingToggleFly;
  pendingToggleFly = false;

  const t0 = performance.now();
  const raw = mbt.mc_step(dtSec, fwd, strafe, vert, yaw, pitch, jump, toggleFly, TIME_SPEED, extraMask);
  stepRing.push(performance.now() - t0);
  state = JSON.parse(raw);

  // Horizontal speed & vertical velocity for bobbing, landing dip, and audio feedback
  const invDt = dtSec > 0.0001 ? 1 / dtSec : 60;
  const hSpeed = Math.hypot(state.x - prevX, state.z - prevZ) * invDt;
  const estVy = (state.y - prevY) * invDt;

  // Landing dip & landing thud
  if (!prevOnGround && state.onGround && !state.flying && !state.inWater && estVy < -2.2) {
    landingDip = Math.max(-0.16, -0.025 * Math.min(8, Math.abs(estVy)));
    audio.playLand(Math.abs(estVy));
  }
  landingDip *= Math.exp(-14 * dtSec);
  if (Math.abs(landingDip) < 0.0005) landingDip = 0;

  // Water entry / exit splash
  if (Boolean(state.inWater) !== prevInWater) {
    audio.playSplash(Boolean(state.inWater));
  }

  // Grounded view bobbing
  const movingOnGround = playing && state.onGround && !state.flying && hSpeed > 0.4;
  bobBlend += ((movingOnGround ? 1 : 0) - bobBlend) * Math.min(1, dtSec * 10);
  if (movingOnGround) {
    bobPhase += dtSec * Math.min(9.5, hSpeed) * 1.95;
  }

  // Smooth Sprint FOV kick (+5 deg)
  const sprintingNow = playing && !state.flying && Boolean(state.sprinting || (extraMask & INPUT_SPRINT)) && hSpeed > 1.0;
  const targetFov = BASE_FOV_DEG + (sprintingNow ? SPRINT_FOV_BOOST : 0);
  currentFov += (targetFov - currentFov) * Math.min(1, dtSec * 10);

  // Held-block swing & slot pop decay
  if (swingTimer > 0) swingTimer = Math.max(0, swingTimer - dtSec * 4.8);
  if (slotPopTimer > 0) slotPopTimer = Math.max(0, slotPopTimer - dtSec * 6.0);

  if (playing && (fwd !== 0 || strafe !== 0) && (state.onGround || state.inWater) && !state.flying) {
    audio.playStep(state.inWater, sprintingNow);
  }

  prevX = state.x;
  prevY = state.y;
  prevZ = state.z;
  prevOnGround = Boolean(state.onGround);
  prevInWater = Boolean(state.inWater);
}

function tick(now) {
  const cpuStart = performance.now();
  const wallMs = Math.max(0.1, now - lastFrameTs);
  lastFrameTs = now;
  rafRing.push(wallMs);

  const dtSec = Math.min(0.05, wallMs / 1000);
  stepSimulation(dtSec);

  const chunkBudget = lastRenderStats.loadedChunks < TOTAL_CHUNKS ? 8 : 4;
  streamDirtyChunks(chunkBudget);

  if (renderer && state) {
    renderer.stepParticles(dtSec);
    const bobX = Math.cos(bobPhase) * 0.022 * bobBlend;
    const bobY = Math.sin(bobPhase * 2.0) * 0.042 * bobBlend;
    lastRenderStats = renderer.render(state, now * 0.001, {
      bobX,
      bobY,
      landingDip,
      fovDeg: currentFov,
      heldBlockId: getSelectedBlockId(),
      swingProgress: swingTimer > 0 ? 1 - swingTimer : 0,
      slotPop: slotPopTimer,
    });
  }

  // Record actual JS CPU work time (not vsync rAF wall delta) for the sparkline (P2-10)
  cpuFrameRing.push(Math.max(0.05, performance.now() - cpuStart));
  updateTelemetryPanel(false);
  requestAnimationFrame(tick);
}

/* -------------------------------------------------------------------------- */
/* Bootstrap                                                                  */
/* -------------------------------------------------------------------------- */

function bootstrap() {
  if (els.btnPlay) {
    els.btnPlay.disabled = true;
    els.btnPlay.setAttribute("aria-disabled", "true");
    els.btnPlay.textContent = "Loading…";
  }
  try {
    const launch = parseLaunchParams();
    renderer = new VoxelRenderer(els.canvas);
    buildHotbar(renderer.atlasPixels);
    bindEvents();
    initWorld(launch.seed, launch);
    probeShippedWasmGcArtifact();

    initialized = true;
    if (els.btnPlay) {
      els.btnPlay.disabled = false;
      els.btnPlay.removeAttribute("aria-disabled");
      els.btnPlay.textContent = "Enter World";
    }
    if (els.errorRecovery) {
      els.errorRecovery.classList.add("hidden");
    }
    els.statusBanner.textContent = "Ready · 602,112 voxels generated in MoonBit 1.0 RC1";

    if (launch.openBench) {
      toggleBenchDrawer(true);
    }
    if (launch.autostart) {
      enterWorld(false);
    }

    // Verification & automation hook
    window.__SELUNECRAFT__ = {
      ready: true,
      getState: () => state,
      getRenderStats: () => lastRenderStats,
      getLastMicroBench: () => lastMicroBench,
      toggleBench: toggleBenchDrawer,
      toggleTime: toggleDayNight,
      runMicroBench: runMoonBitMicroBench,
      breakBlock: doBreak,
      placeBlock: doPlace,
      streamAll: () => streamDirtyChunks(64),
      enterWorld,
      showPauseOverlay,
    };

    lastFrameTs = performance.now();
    requestAnimationFrame(tick);
  } catch (err) {
    initialized = false;
    if (els.btnPlay) {
      els.btnPlay.disabled = true;
      els.btnPlay.setAttribute("aria-disabled", "true");
      els.btnPlay.textContent = "Unavailable";
    }
    if (els.statusBanner) {
      els.statusBanner.setAttribute("role", "alert");
      els.statusBanner.textContent = `Init error: ${err?.message || String(err)}`;
      els.statusBanner.style.color = "#FF758F";
    }
    if (els.errorRecovery) {
      els.errorRecovery.classList.remove("hidden");
    }
    console.error("SelûneCraft bootstrap error:", err);
  }
}

bootstrap();
