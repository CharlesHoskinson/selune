/**
 * SelûneCraft v2 — Browser Host Entry Point (`web/main.js`)
 *
 * Connects the MoonBit 1.0 RC1 engine (`./selunecraft_mbt.mjs`) with:
 * - 9-pass WebGL2 renderer (`./webgl.js`, stride-11 w/ stride-10 fallback)
 * - 23-cue ElevenLabs spatial Web Audio mixer (`./audio.js`, 3 buses + HRTF + 800 Hz underwater low-pass)
 * - Full Survival & Creative HUD & modal screens (`./ui.js`: inventory 2×2, crafting 3×3, furnace, chest, death)
 * - Hold-to-break mining, melee combat, right-click use/eat, Q/Ctrl+Q drops
 * - 60s + visibilitychange localStorage autosave, .selunecraft.json export/import, persisted settings
 * - URL launcher contract: ?seed=&mode=survival|creative|walk|fly&difficulty=moonmeadow|astral&tod=&bench=&autostart=
 */

import * as mbt from "./selunecraft_mbt.mjs";
import { BLOCK_NAMES, HOTBAR_ITEMS } from "./atlas.js";
import { SoundMixer } from "./audio.js";
import { VoxelRenderer, LUNAR_PHASE_NAMES } from "./webgl.js";
import { GameUI } from "./ui.js";

const TOTAL_CHUNKS = 49;
const WORLD_CHUNKS_X = 7;
const WORLD_VOXELS = 602112;
const RING_SIZE = 120;
const MAX_PITCH = 1.54;
const BASE_LOOK_SENSITIVITY = 0.0020;
const BASE_DRAG_SENSITIVITY = 0.0032;
const LOOK_SMOOTH_RATE = 48.0; // Exponential smoothing Hz (kills polling stutter w/ ~20ms settling)
const MAX_LOCKED_DELTA_PX = 450;
const TIME_SPEED = 1.0 / 1200.0; // 20 real minutes per full day-night cycle (SC2-013)
const SHRINE_X = 56.5;
const SHRINE_Y = 20.0;
const SHRINE_Z = 56.5;
const SPRINT_FOV_BOOST = 5.0;

const SAVE_STORAGE_KEY = "selunecraft-save-v2";
const SETTINGS_STORAGE_KEY = "selunecraft-settings-v2";
const AUTOSAVE_INTERVAL_MS = 60000;

const INPUT_SPRINT = 64;
const INPUT_SNEAK = 128;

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

function safeJsonParse(raw, fallback = null) {
  if (!raw || typeof raw !== "string") return fallback;
  try {
    return JSON.parse(raw);
  } catch {
    return fallback;
  }
}

/* -------------------------------------------------------------------------- */
/* URL Launcher Query Params                                                  */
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
  let gameMode = "survival";
  let startFlying = false;
  if (modeParam === "creative") {
    gameMode = "creative";
  } else if (modeParam === "fly") {
    gameMode = "creative";
    startFlying = true;
  } else if (modeParam === "survival" || modeParam === "walk") {
    gameMode = "survival";
  }

  const diffParam = (params.get("difficulty") || "").toLowerCase();
  const difficulty = diffParam === "astral" ? "astral" : "moonmeadow";

  const openBench = params.get("bench") === "1" || params.get("bench") === "true";
  const autostart = params.get("autostart") === "1" || params.get("autostart") === "true";
  return { seed, todOverride, gameMode, difficulty, startFlying, openBench, autostart };
}

/* -------------------------------------------------------------------------- */
/* Persisted User Settings                                                    */
/* -------------------------------------------------------------------------- */

const DEFAULT_SETTINGS = {
  sensitivity: 1.0,
  invertY: false,
  fov: 72,
  renderDistance: 96,
  volMaster: 100,
  volMusic: 75,
  volAmbience: 80,
  volSfx: 90,
};

function loadSettings() {
  try {
    const raw = window.localStorage.getItem(SETTINGS_STORAGE_KEY);
    if (!raw) return { ...DEFAULT_SETTINGS };
    return { ...DEFAULT_SETTINGS, ...JSON.parse(raw) };
  } catch {
    return { ...DEFAULT_SETTINGS };
  }
}

function persistSettings(cfg) {
  try {
    window.localStorage.setItem(SETTINGS_STORAGE_KEY, JSON.stringify(cfg));
  } catch {}
}

/* -------------------------------------------------------------------------- */
/* DOM References                                                             */
/* -------------------------------------------------------------------------- */

const els = {
  canvas: document.getElementById("gl-canvas"),
  underwater: document.getElementById("underwater-veil"),
  hurtVeil: document.getElementById("hurt-veil"),
  toast: document.getElementById("hud-toast"),
  lookHint: document.getElementById("look-hint"),
  crosshair: document.getElementById("crosshair"),
  overlay: document.getElementById("title-overlay"),
  overlayHeading: document.getElementById("overlay-heading"),
  worldCreatePanel: document.getElementById("world-create-panel"),
  seedInput: document.getElementById("seed-input"),
  statusBanner: document.getElementById("status-banner"),
  errorRecovery: document.getElementById("play-error-recovery"),
  btnPlay: document.getElementById("btn-play"),
  btnResumeSave: document.getElementById("btn-resume-save"),
  btnSaveWorld: document.getElementById("btn-save-world"),
  btnExportSave: document.getElementById("btn-export-save"),
  btnImportSave: document.getElementById("btn-import-save"),
  importSaveFile: document.getElementById("import-save-file"),
  btnQuitTitle: document.getElementById("btn-quit-title"),
  btnInv: document.getElementById("btn-inv"),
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
  optFov: document.getElementById("opt-fov"),
  optFovVal: document.getElementById("opt-fov-val"),
  optRenderDist: document.getElementById("opt-render-dist"),
  optRenderDistVal: document.getElementById("opt-render-dist-val"),
  optInvertY: document.getElementById("opt-invert-y"),
  optVolMaster: document.getElementById("opt-vol-master"),
  optVolMasterVal: document.getElementById("opt-vol-master-val"),
  optVolMusic: document.getElementById("opt-vol-music"),
  optVolMusicVal: document.getElementById("opt-vol-music-val"),
  optVolAmbience: document.getElementById("opt-vol-ambience"),
  optVolAmbienceVal: document.getElementById("opt-vol-ambience-val"),
  optVolSfx: document.getElementById("opt-vol-sfx"),
  optVolSfxVal: document.getElementById("opt-vol-sfx-val"),
  ostModeBtn: document.getElementById("ost-mode-btn"),
  ostPrevBtn: document.getElementById("ost-prev-btn"),
  ostNextBtn: document.getElementById("ost-next-btn"),
  ostTrackSelect: document.getElementById("ost-track-select"),
  ostNowPlaying: document.getElementById("ost-now-playing"),
  ostStatusBadge: document.getElementById("ost-status-badge"),
  ostChapterNote: document.getElementById("ost-chapter-note"),
  hudFps: document.getElementById("hud-fps"),
  hudPos: document.getElementById("hud-pos"),
  hudChunks: document.getElementById("hud-chunks"),
  hudQuads: document.getElementById("hud-quads"),
  hudMode: document.getElementById("hud-mode"),
  hudSky: document.getElementById("hud-sky"),
  hudSeed: document.getElementById("hud-seed"),
  hudTarget: document.getElementById("hud-target"),
  hudCounts: document.getElementById("hud-counts"),
  bmRuntime: document.getElementById("bm-runtime"),
  bmFps: document.getElementById("bm-fps"),
  bmFrame: document.getElementById("bm-frame"),
  bmStep: document.getElementById("bm-step"),
  bmMesh: document.getElementById("bm-mesh"),
  bmChunks: document.getElementById("bm-chunks"),
  bmTris: document.getElementById("bm-tris"),
  bmCull: document.getElementById("bm-cull"),
  bmDraws: document.getElementById("bm-draws"),
  bmAudio: document.getElementById("bm-audio"),
  bmHeap: document.getElementById("bm-heap"),
};

/* -------------------------------------------------------------------------- */
/* Application State                                                          */
/* -------------------------------------------------------------------------- */

const audio = new SoundMixer("./audio");
const settings = loadSettings();

let renderer = null;
let ui = null;
let currentSeed = 42;
let currentGameMode = "survival"; // "survival" | "creative"
let currentDifficulty = "moonmeadow"; // "moonmeadow" | "astral"
let state = null;
let skyState = null;
let miningState = null;
let lastEntitiesRaw = null;
let yaw = 0.0;
let pitch = -0.15;
let targetYaw = 0.0;
let targetPitch = -0.15;
let pendingToggleFly = false;
let benchOpen = false;
let initialized = false;
let hasEnteredOnce = false;
let playing = false;

// Pointer-lock spike guard + drag-look + hold-to-break state
let dropNextLockedMove = false;
let pointerLockGraceUntil = 0;
let dragging = false;
let dragButton = -1;
let dragWasUnlocked = false;
let lastDragX = 0;
let lastDragY = 0;
let dragTotalDist = 0;
let breakHeld = false;
let lastBreakStage = 0;
let prevBrokenCount = 0;

function setCameraAngles(nextYaw, nextPitch) {
  const ny = typeof nextYaw === "number" && Number.isFinite(nextYaw) ? nextYaw : 0.0;
  const np =
    typeof nextPitch === "number" && Number.isFinite(nextPitch)
      ? Math.max(-MAX_PITCH, Math.min(MAX_PITCH, nextPitch))
      : -0.15;
  yaw = ny;
  pitch = np;
  targetYaw = ny;
  targetPitch = np;
}

function syncLookHint() {
  if (!els.lookHint) return;
  const show = playing && document.pointerLockElement !== els.canvas && !ui?.isModalOpen();
  els.lookHint.classList.toggle("hidden", !show);
}

function syncAudioButtonLabel() {
  if (!els.btnMuteLabel) return;
  if (audio.muted) {
    els.btnMuteLabel.textContent = "Muted";
  } else if (playing && (!audio.ctx || audio.ctx.state !== "running")) {
    els.btnMuteLabel.textContent = "Audio · Click";
  } else {
    els.btnMuteLabel.textContent = "Audio";
  }
}

let lastOstUiKey = "";
function syncOstPanel() {
  if (!els.ostNowPlaying && !els.ostTrackSelect) return;
  const info = audio.getOstInfo();
  const key = `${info.mode}|${info.currentTrackId}|${info.renderedCount}|${info.usingAlbumAudio}`;
  if (key === lastOstUiKey) return;
  lastOstUiKey = key;

  const numStr = String(info.currentTrackNumber || 1).padStart(2, "0");
  if (els.ostNowPlaying) {
    const modeTag = info.currentKeyMode ? ` · ${info.currentKeyMode}` : "";
    els.ostNowPlaying.textContent = `${numStr} · ${info.currentTrackTitle}${modeTag}`;
  }
  if (els.ostStatusBadge) {
    els.ostStatusBadge.textContent =
      info.renderedCount >= 10
        ? "10/10 ElevenLabs OST Active"
        : info.renderedCount > 0
        ? `${info.renderedCount}/10 OST Rendered`
        : "2/2 Core Beds · 10-Track Spec";
  }
  if (els.ostModeBtn) {
    els.ostModeBtn.textContent = info.mode === "album" ? "Mode: Album" : "Mode: Adaptive";
  }
  if (els.ostTrackSelect && info.currentTrackId) {
    els.ostTrackSelect.value = info.currentTrackId;
  }
  if (els.ostChapterNote && info.currentChapter) {
    els.ostChapterNote.textContent = info.currentChapter;
  }
}

// 2-second R confirmation toast & hurt pulse
let resetConfirmUntil = 0;
let toastTimer = null;
let hurtFlashUntil = 0;
let prevHealth = 20;

// Movement juice & viewmodel state
let bobPhase = 0;
let bobBlend = 0;
let landingDip = 0;
let currentFov = settings.fov;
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
  cutoutQuads: 0,
  solidBlocks: 0,
  activeParticles: 0,
  renderedMobs: 0,
  renderedItems: 0,
  lunarPhase: 1,
  passCount: 9,
};
let lastCullRatio = null;
let lastMicroBench = null;
let runtimeSummary = "MoonBit 1.0 RC1 · JS ESM";

const keys = new Set();
const rafRing = new RingStats(RING_SIZE);
const cpuFrameRing = new RingStats(RING_SIZE);
const stepRing = new RingStats(RING_SIZE);
const meshMbtRing = new RingStats(RING_SIZE);
const meshParseRing = new RingStats(RING_SIZE);
let lastFrameTs = performance.now();
let lastTelemetryUiAt = 0;

/* -------------------------------------------------------------------------- */
/* Toast & Persistence Helpers                                                */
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

function hasStoredSave() {
  try {
    const raw = window.localStorage.getItem(SAVE_STORAGE_KEY);
    return Boolean(raw && raw.includes("selunecraft-save/2"));
  } catch {
    return false;
  }
}

function buildSavePayload() {
  if (typeof mbt.mc_save === "function") {
    return mbt.mc_save();
  }
  // Minimal v2 schema fallback when running against v1 bundle
  return JSON.stringify({
    schema: "selunecraft-save/2",
    seed: String(currentSeed),
    mode: currentGameMode,
    tod: state ? state.tod : 0.25,
    lunar_phase: state && typeof state.lunarPhase === "number" ? state.lunarPhase : 1,
    player: {
      x: state ? state.x : SHRINE_X,
      y: state ? state.y : SHRINE_Y,
      z: state ? state.z : SHRINE_Z,
      yaw,
      pitch,
      health: state && typeof state.health === "number" ? state.health : 20,
      hunger: state && typeof state.hunger === "number" ? state.hunger : 20,
      oxygen: state && typeof state.oxygen === "number" ? state.oxygen : 10,
      difficulty: currentDifficulty,
    },
    inventory: [],
    containers: [],
    furnaces: [],
    entities: [],
    voxel_delta: [],
  });
}

function saveWorldToLocalStorage(silent = false) {
  if (!initialized) return false;
  try {
    const json = buildSavePayload();
    window.localStorage.setItem(SAVE_STORAGE_KEY, json);
    syncResumeSaveButton();
    if (!silent) showToast(`World saved (${(json.length / 1024).toFixed(1)} KiB)`, 1800);
    return true;
  } catch {
    if (!silent) showToast("Save failed (storage full)", 2000);
    return false;
  }
}

function loadWorldFromJson(jsonText) {
  if (!jsonText) return false;
  const parsed = safeJsonParse(jsonText);
  if (!parsed || parsed.schema !== "selunecraft-save/2") {
    showToast("Invalid save file (expected schema selunecraft-save/2)", 2400);
    return false;
  }
  if (typeof mbt.mc_load === "function") {
    const hash = mbt.mc_load(jsonText);
    if (!hash) {
      showToast("Save file rejected by engine", 2400);
      return false;
    }
    currentSeed = Number(parsed.seed) || currentSeed;
    currentGameMode = parsed.mode === "creative" ? "creative" : "survival";
    if (parsed.player && parsed.player.difficulty) {
      currentDifficulty = parsed.player.difficulty === "astral" ? "astral" : "moonmeadow";
    }
    if (parsed.player && typeof parsed.player.yaw === "number") {
      setCameraAngles(parsed.player.yaw, parsed.player.pitch);
    }
    syncWorldCreationControls();
    if (renderer) renderer.clearChunks();
    streamDirtyChunks(16);
    stepSimulation(0.001);
    showToast(`Loaded world (seed ${currentSeed}, hash 0x${(hash >>> 0).toString(16)})`, 2200);
    return true;
  }
  // Fallback on v1 bundle: re-init from saved seed & tod
  currentSeed = Number(parsed.seed) || 42;
  currentGameMode = parsed.mode === "creative" ? "creative" : "survival";
  syncWorldCreationControls();
  initWorld(currentSeed, {
    todOverride: typeof parsed.tod === "number" ? parsed.tod : null,
    gameMode: currentGameMode,
    difficulty: currentDifficulty,
  });
  showToast(`Restored seed ${currentSeed} (v1 compatibility mode)`, 2000);
  return true;
}

function exportSaveFile() {
  const json = buildSavePayload();
  const blob = new Blob([json], { type: "application/json" });
  const url = URL.createObjectURL(blob);
  const a = document.createElement("a");
  a.href = url;
  a.download = `selunecraft-seed-${currentSeed}.selunecraft.json`;
  document.body.appendChild(a);
  a.click();
  document.body.removeChild(a);
  setTimeout(() => URL.revokeObjectURL(url), 1000);
  showToast(`Exported selunecraft-seed-${currentSeed}.selunecraft.json`, 2000);
}

function syncResumeSaveButton() {
  if (!els.btnResumeSave) return;
  els.btnResumeSave.classList.toggle("hidden", !hasStoredSave() || hasEnteredOnce);
}

/* -------------------------------------------------------------------------- */
/* Settings & World Creation UI Sync                                          */
/* -------------------------------------------------------------------------- */

function applySettingsToEngine() {
  if (renderer) renderer.setRenderDistance(settings.renderDistance);
  audio.setVolumes({
    master: settings.volMaster / 100,
    music: settings.volMusic / 100,
    ambience: settings.volAmbience / 100,
    sfx: settings.volSfx / 100,
  });
}

function syncSettingsControls() {
  if (els.optSensitivity) els.optSensitivity.value = String(settings.sensitivity);
  if (els.optSensitivityVal) els.optSensitivityVal.textContent = `${settings.sensitivity.toFixed(1)}\u00d7`;
  if (els.optFov) els.optFov.value = String(settings.fov);
  if (els.optFovVal) els.optFovVal.textContent = `${settings.fov}\u00b0`;
  if (els.optRenderDist) els.optRenderDist.value = String(settings.renderDistance);
  if (els.optRenderDistVal) els.optRenderDistVal.textContent = `${settings.renderDistance}b`;
  if (els.optInvertY) els.optInvertY.checked = Boolean(settings.invertY);
  if (els.optVolMaster) els.optVolMaster.value = String(settings.volMaster);
  if (els.optVolMasterVal) els.optVolMasterVal.textContent = `${settings.volMaster}%`;
  if (els.optVolMusic) els.optVolMusic.value = String(settings.volMusic);
  if (els.optVolMusicVal) els.optVolMusicVal.textContent = `${settings.volMusic}%`;
  if (els.optVolAmbience) els.optVolAmbience.value = String(settings.volAmbience);
  if (els.optVolAmbienceVal) els.optVolAmbienceVal.textContent = `${settings.volAmbience}%`;
  if (els.optVolSfx) els.optVolSfx.value = String(settings.volSfx);
  if (els.optVolSfxVal) els.optVolSfxVal.textContent = `${settings.volSfx}%`;
}

function syncWorldCreationControls() {
  if (els.seedInput) els.seedInput.value = String(currentSeed);
  if (els.hudSeed) els.hudSeed.textContent = String(currentSeed);

  document.querySelectorAll("[data-seed-preset]").forEach((btn) => {
    const val = btn.getAttribute("data-seed-preset");
    btn.classList.toggle("active", val === String(currentSeed));
  });
  document.querySelectorAll("[data-game-mode]").forEach((btn) => {
    const active = btn.getAttribute("data-game-mode") === currentGameMode;
    btn.classList.toggle("active", active);
    btn.setAttribute("aria-pressed", String(active));
  });
  document.querySelectorAll("[data-difficulty]").forEach((btn) => {
    const active = btn.getAttribute("data-difficulty") === currentDifficulty;
    btn.classList.toggle("active", active);
    btn.setAttribute("aria-pressed", String(active));
  });
}

/* -------------------------------------------------------------------------- */
/* Hotbar & Selection Helpers                                                 */
/* -------------------------------------------------------------------------- */

function selectSlot(slotIdx, silent = false) {
  const clamped = ((slotIdx % 9) + 9) % 9;
  mbt.mc_set_slot(clamped);
  if (!silent) {
    audio.playSlot();
    slotPopTimer = 1.0;
  }
  if (state) state.slot = clamped;
  if (ui) {
    const inv = ui.fetchInventory();
    ui.renderHotbar(inv.slots, clamped, currentGameMode);
  }
}

function getSelectedBlockId() {
  const idx = state && typeof state.slot === "number" ? state.slot : 0;
  if (ui && ui.hasV2Inventory()) {
    const slotItem = ui.getSelectedSlotItem(idx);
    if (slotItem && typeof slotItem.blockId === "number") return slotItem.blockId;
    return 0;
  }
  const item = HOTBAR_ITEMS[idx] || HOTBAR_ITEMS[0];
  return item.blockId;
}

/* -------------------------------------------------------------------------- */
/* World Lifecycle & Chunk Streaming (Binary Float32Array + JSON fallback)    */
/* -------------------------------------------------------------------------- */

function initWorld(seed, launchOpts = null) {
  currentSeed = (Number(seed) | 0) || 42;
  if (currentSeed < 1) currentSeed = Math.abs(currentSeed) + 1;
  if (launchOpts && launchOpts.gameMode) currentGameMode = launchOpts.gameMode;
  if (launchOpts && launchOpts.difficulty) currentDifficulty = launchOpts.difficulty;
  syncWorldCreationControls();

  if (renderer) renderer.clearChunks();
  setBreakHeld(false);

  let raw;
  if (typeof mbt.mc_new_world === "function") {
    const modeInt = currentGameMode === "creative" ? 1 : 0;
    const diffInt = currentDifficulty === "astral" ? 1 : 0;
    const seedHi = Math.floor(currentSeed / 4294967296) | 0;
    const seedLo = currentSeed | 0;
    raw = mbt.mc_new_world(seedHi, seedLo, modeInt, diffInt);
  } else {
    raw = mbt.mc_init(currentSeed);
  }

  state = JSON.parse(raw);
  setCameraAngles(
    typeof state.yaw === "number" ? state.yaw : 0.0,
    typeof state.pitch === "number" ? state.pitch : -0.15
  );
  prevX = state.x;
  prevY = state.y;
  prevZ = state.z;
  prevOnGround = Boolean(state.onGround);
  prevInWater = Boolean(state.inWater);
  prevHealth = typeof state.health === "number" ? state.health : 20;
  prevBrokenCount = typeof state.broken === "number" ? state.broken : 0;

  if (launchOpts && launchOpts.todOverride !== null && launchOpts.todOverride !== undefined) {
    mbt.mc_set_time(launchOpts.todOverride);
    state.tod = launchOpts.todOverride;
  }
  if (launchOpts && launchOpts.startFlying && !state.flying) {
    pendingToggleFly = true;
  }

  selectSlot(state.slot || 0, true);
  streamDirtyChunks(8);
}

function streamDirtyChunks(budget) {
  const useBinary =
    typeof mbt.mc_pop_chunk_mesh_bin === "function" && typeof mbt.mc_mesh_buffer === "function";

  let popped = 0;
  while (popped < budget) {
    if (useBinary) {
      const t0 = performance.now();
      const idx = mbt.mc_pop_chunk_mesh_bin();
      const t1 = performance.now();
      if (idx < 0) break;
      meshMbtRing.push(t1 - t0);
      const solid = mbt.mc_mesh_buffer(0);
      const water = mbt.mc_mesh_buffer(1);
      const glass = mbt.mc_mesh_buffer(2);
      const cutout = mbt.mc_mesh_buffer(3);
      if (renderer) {
        renderer.uploadChunkMesh({
          idx,
          cx: idx % WORLD_CHUNKS_X,
          cz: Math.floor(idx / WORLD_CHUNKS_X),
          stride: 11,
          solid,
          water,
          glass,
          cutout,
        });
      }
      meshParseRing.push(performance.now() - t1);
      popped++;
    } else {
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
  }
  return popped;
}

/* -------------------------------------------------------------------------- */
/* Break / Attack / Use / Place / Sky / Benchmark Actions                     */
/* -------------------------------------------------------------------------- */

function setBreakHeld(held) {
  const next = Boolean(held);
  if (next === breakHeld) return;
  breakHeld = next;
  if (typeof mbt.mc_set_break_held === "function") {
    const stage = mbt.mc_set_break_held(next);
    if (!next) lastBreakStage = 0;
    else if (stage > 0) swingTimer = 1.0;
  }
}

function doLeftClickDown() {
  // 1. Melee attack check against mobs (SC2-012)
  if (typeof mbt.mc_attack === "function") {
    const dmg = mbt.mc_attack();
    if (dmg > 0) {
      swingTimer = 1.0;
      audio.playCue("hurt_impact");
      return;
    }
  }

  // 2. v2 Hold-to-Break mining (SC2-009)
  if (typeof mbt.mc_set_break_held === "function") {
    swingTimer = 1.0;
    setBreakHeld(true);
    // In Creative mode, instant break happens immediately
    if (currentGameMode === "creative") {
      doBreak();
    }
    return;
  }

  // 3. v1 fallback instant break
  doBreak();
}

function doBreak() {
  const targetX = state && state.hit ? state.bx : null;
  const targetY = state && state.hit ? state.by : null;
  const targetZ = state && state.hit ? state.bz : null;
  const brokenId = mbt.mc_break();
  if (brokenId > 0) {
    swingTimer = 1.0;
    if (typeof mbt.mc_audio_events !== "function") {
      audio.playBreak(brokenId, targetX !== null ? { x: targetX + 0.5, y: targetY + 0.5, z: targetZ + 0.5 } : null);
    }
    if (renderer && targetX !== null) {
      renderer.spawnBreakParticles(targetX, targetY, targetZ, brokenId);
    }
    streamDirtyChunks(6);
    if (ui) {
      const inv = ui.fetchInventory();
      ui.renderHotbar(inv.slots, state ? state.slot || 0 : 0, currentGameMode);
    }
  }
  return brokenId;
}

function doUseOrPlace() {
  if (typeof mbt.mc_use === "function") {
    const used = mbt.mc_use();
    if (used === 18) {
      setBreakHeld(false);
      ui?.openScreen("crafting", state ? { x: state.bx, y: state.by, z: state.bz } : null);
      return used;
    }
    if (used === 19 && state && state.hit) {
      setBreakHeld(false);
      ui?.openScreen("furnace", { x: state.bx, y: state.by, z: state.bz });
      return used;
    }
    if (used === 20 && state && state.hit) {
      setBreakHeld(false);
      ui?.openScreen("chest", { x: state.bx, y: state.by, z: state.bz });
      return used;
    }
    if (used === 22) {
      swingTimer = 1.0;
      audio.playPlace(22, state && state.hit ? { x: state.bx + 0.5, y: state.by + 0.5, z: state.bz + 0.5 } : null);
      streamDirtyChunks(4);
      return used;
    }
    if (used === 100) {
      swingTimer = 1.0;
      audio.playEat();
      if (ui) {
        const inv = ui.fetchInventory();
        ui.renderHotbar(inv.slots, state ? state.slot || 0 : 0, currentGameMode);
      }
      return used;
    }
  }
  return doPlace();
}

function doPlace() {
  const pos = state && state.hit ? { x: state.px + 0.5, y: state.py + 0.5, z: state.pz + 0.5 } : null;
  const placedId = mbt.mc_place();
  if (placedId > 0) {
    swingTimer = 1.0;
    if (typeof mbt.mc_audio_events !== "function") {
      audio.playPlace(placedId, pos);
    }
    streamDirtyChunks(6);
    if (ui) {
      const inv = ui.fetchInventory();
      ui.renderHotbar(inv.slots, state ? state.slot || 0 : 0, currentGameMode);
    }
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
  updateTelemetryPanel(true);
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
    for (let k = 0; k < meshReps; k++) mRaw = mbt.mc_bench_mesh(3, 3);
    meshSamples.push(Math.max(0.01, (performance.now() - t0) / meshReps));
    if (typeof mRaw === "string" && mRaw.startsWith("{")) lastMeshRes = JSON.parse(mRaw);
    else if (typeof mRaw === "number") lastMeshRes = { quads: mRaw, cullRatio: lastCullRatio || 0.98 };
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
      runtimeSummary = len > 0 ? `JS ESM (Wasm-GC ${(len / 1024).toFixed(0)} KB)` : "JS ESM (+ Wasm-GC shipped)";
      if (els.bmRuntime) els.bmRuntime.textContent = runtimeSummary;
    }
  } catch {}
}

/* -------------------------------------------------------------------------- */
/* Sparkline & 10 Hz Live Telemetry HUD                                       */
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

  let peak = 2.0;
  for (let i = 0; i < cpuFrames.length; i++) if (cpuFrames[i] > peak) peak = cpuFrames[i];
  const maxMs = Math.max(2.0, peak * 1.25);
  if (els.sparkScale) els.sparkScale.textContent = `scale: ${maxMs.toFixed(1)}ms`;

  ctx.strokeStyle = "rgba(102, 125, 158, 0.35)";
  ctx.lineWidth = 1;
  ctx.setLineDash([4, 4]);
  ctx.beginPath();
  ctx.moveTo(0, h * 0.5);
  ctx.lineTo(w, h * 0.5);
  ctx.stroke();
  ctx.setLineDash([]);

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

    const modeName =
      state.mode === 1 || String(state.mode).toLowerCase() === "creative"
        ? "CREATIVE"
        : state.mode === 0 || String(state.mode).toLowerCase() === "survival"
        ? "SURVIVAL"
        : currentGameMode.toUpperCase();
    const moveTag = state.flying
      ? "FLY"
      : eyeSubmerged
      ? "DIVE"
      : state.inWater
      ? "SWIM"
      : state.sprinting
      ? "SPRINT"
      : state.sneaking
      ? "SNEAK"
      : "WALK";
    els.hudMode.textContent = `${modeName} · ${moveTag}`;

    const isNight = state.tod >= 0.5;
    els.hudSky.textContent = isNight ? "ASTRAL MIDNIGHT" : "DAY";
    els.hudSky.className = "val " + (isNight ? "val-amethyst" : "");

    const phaseIdx =
      skyState && typeof skyState.lunar_phase === "number"
        ? skyState.lunar_phase
        : typeof state.lunarPhase === "number"
        ? state.lunarPhase
        : 1;
    const phaseName = (skyState && skyState.phase_name) || LUNAR_PHASE_NAMES[((phaseIdx % 8) + 8) % 8];
    if (ui) {
      ui.renderLunarPhase(phaseIdx, phaseName);
      ui.renderVitals({
        health: typeof state.health === "number" ? state.health : 20,
        hunger: typeof state.hunger === "number" ? state.hunger : 20,
        oxygen: typeof state.oxygen === "number" ? state.oxygen : 10,
        eyeInWater: eyeSubmerged,
        mode: state.mode !== undefined ? state.mode : currentGameMode,
      });
      ui.updateMiningBar(miningState, state.breakStage || 0);
      ui.updateDeathScreen(Boolean(state.dead), state.deathCause || "");
      const inv = ui.fetchInventory();
      ui.renderHotbar(inv.slots, state.slot || 0, state.mode !== undefined ? state.mode : currentGameMode);
      if (ui.activeScreen === "furnace") {
        ui.refreshActiveScreen();
      }
    }

    els.underwater.classList.toggle("hidden", !eyeSubmerged);
    els.hurtVeil?.classList.toggle("hidden", now > hurtFlashUntil);
    els.crosshair.classList.toggle("targeting", Boolean(state.hit));
    els.canvas.dataset.glassQuads = String(lastRenderStats.glassQuads || 0);
    els.canvas.dataset.cutoutQuads = String(lastRenderStats.cutoutQuads || 0);
    els.canvas.dataset.eyeInWater = String(eyeSubmerged);
    els.canvas.dataset.eyeInWaterExported = String("eye_in_water" in state || "eyeInWater" in state);
    els.canvas.dataset.passCount = String(lastRenderStats.passCount || 9);

    if (state.hit) {
      const bname = BLOCK_NAMES[state.hitBlock] || `Block#${state.hitBlock}`;
      els.hudTarget.textContent = `Target: ${bname} (${state.bx}, ${state.by}, ${state.bz})`;
    } else {
      els.hudTarget.textContent = "Target: Sky";
    }
    els.hudCounts.textContent = `B:${state.broken} P:${state.placed}`;

    const distToShrine = Math.hypot(state.x - SHRINE_X, state.y - SHRINE_Y, state.z - SHRINE_Z);
    const groundBid =
      typeof mbt.mc_block_at === "function"
        ? mbt.mc_block_at(Math.floor(state.x), Math.floor(state.y - 0.15), Math.floor(state.z))
        : state.hitBlock || 1;
    let inferredBiome = "Moonmeadow";
    if (groundBid === 26 || groundBid === 27) {
      inferredBiome = "Starlight Canyon";
    } else if (groundBid === 24 || groundBid === 25 || groundBid === 28 || state.y >= 28) {
      inferredBiome = "Silverpine Highlands";
    }
    let nearbyHostile = false;
    if (isNight && lastEntitiesRaw) {
      try {
        const parsedEnt = typeof lastEntitiesRaw === "string" ? JSON.parse(lastEntitiesRaw) : lastEntitiesRaw;
        const mobs = parsedEnt && Array.isArray(parsedEnt.mobs) ? parsedEnt.mobs : [];
        for (const m of mobs) {
          if (!m) continue;
          const kind = String(m.kind || m.type || "").toLowerCase();
          if (kind.includes("stalker") || kind.includes("slime")) {
            const d = Math.hypot((m.x || 0) - state.x, (m.y || 0) - state.y, (m.z || 0) - state.z);
            if (d < 18.0) {
              nearbyHostile = true;
              break;
            }
          }
        }
      } catch {}
    }
    const nearWorldEdge = state.x < 10 || state.x > 102 || state.z < 10 || state.z > 102;
    audio.updateAmbient({
      distToShrine,
      isNight,
      tod: state.tod,
      eyeInWater: eyeSubmerged,
      playerY: state.y,
      skyLight: state.y < 18 ? 4 : 15,
      biome: inferredBiome,
      openScreen: ui?.activeScreen || state.openScreen || "",
      nearbyHostile,
      nearWorldEdge,
      active: playing,
    });
    syncAudioButtonLabel();
    syncOstPanel();
    syncLookHint();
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
  if (els.bmAudio) {
    const ad = audio.getDebugInfo();
    els.bmAudio.textContent = `${ad.loadedCues} / ${ad.totalCues} (${ad.contextState})`;
  }
  if (performance && performance.memory && performance.memory.usedJSHeapSize) {
    els.bmHeap.textContent = `${(performance.memory.usedJSHeapSize / (1024 * 1024)).toFixed(1)} MB`;
  } else {
    els.bmHeap.textContent = "N/A";
  }

  drawSparkline();
}

/* -------------------------------------------------------------------------- */
/* Overlay, Pause & Input Wiring                                              */
/* -------------------------------------------------------------------------- */

function requestCanvasPointerLock() {
  if (!els.canvas || !els.canvas.requestPointerLock) return;
  try {
    // Request raw unaccelerated mouse deltas when supported (eliminates OS/Wayland jitter)
    const res = els.canvas.requestPointerLock({ unadjustedMovement: true });
    if (res && typeof res.catch === "function") {
      res.catch(() => {
        try {
          const fallback = els.canvas.requestPointerLock();
          if (fallback && typeof fallback.catch === "function") {
            fallback.catch(() => {});
          }
        } catch {}
      });
    }
  } catch {
    try {
      const fallback = els.canvas.requestPointerLock();
      if (fallback && typeof fallback.catch === "function") {
        fallback.catch(() => {});
      }
    } catch {}
  }
}

function enterWorld(shouldRequestLock = true) {
  if (!initialized) return;
  audio.unlock();
  const requestedSeed = Number(els.seedInput.value) | 0;
  const needInit =
    !hasEnteredOnce &&
    (requestedSeed > 0 && requestedSeed !== currentSeed);
  if (needInit) {
    initWorld(requestedSeed);
  }
  playing = true;
  hasEnteredOnce = true;
  els.overlay.classList.add("hidden");
  if (state) {
    audio.updateMusic(state.tod, true);
  }
  syncAudioButtonLabel();
  syncLookHint();
  if (shouldRequestLock) {
    requestCanvasPointerLock();
  }
}

function showPauseOverlay(asTitle = false) {
  playing = false;
  setBreakHeld(false);
  keys.clear();
  if (asTitle) {
    hasEnteredOnce = false;
  }
  if (els.overlayHeading) {
    els.overlayHeading.textContent = hasEnteredOnce ? "PAUSED" : "SELÛNECRAFT v2";
  }
  if (els.btnPlay && initialized) {
    els.btnPlay.textContent = hasEnteredOnce ? "Resume World" : "Enter World";
  }
  els.worldCreatePanel?.classList.toggle("hidden", hasEnteredOnce);
  els.btnQuitTitle?.classList.toggle("hidden", !hasEnteredOnce);
  syncResumeSaveButton();
  els.overlay.classList.remove("hidden");
  syncLookHint();
}

function bindEvents() {
  els.btnPlay.addEventListener("click", () => enterWorld(true));

  els.btnResumeSave?.addEventListener("click", () => {
    try {
      const raw = window.localStorage.getItem(SAVE_STORAGE_KEY);
      if (raw && loadWorldFromJson(raw)) {
        enterWorld(true);
      }
    } catch {}
  });

  els.btnSaveWorld?.addEventListener("click", () => {
    audio.playUiClick();
    saveWorldToLocalStorage(false);
  });

  els.btnExportSave?.addEventListener("click", () => {
    audio.playUiClick();
    exportSaveFile();
  });

  els.btnImportSave?.addEventListener("click", () => {
    audio.playUiClick();
    els.importSaveFile?.click();
  });

  els.importSaveFile?.addEventListener("change", async (e) => {
    const file = e.target.files && e.target.files[0];
    if (!file) return;
    try {
      const text = await file.text();
      if (loadWorldFromJson(text)) {
        saveWorldToLocalStorage(true);
        enterWorld(false);
      }
    } catch {
      showToast("Failed to read save file", 2200);
    } finally {
      e.target.value = "";
    }
  });

  els.btnQuitTitle?.addEventListener("click", () => {
    audio.playUiClick();
    saveWorldToLocalStorage(true);
    showPauseOverlay(true);
  });

  // World-Creation Presets, Game Mode & Difficulty
  document.querySelectorAll("[data-seed-preset]").forEach((btn) => {
    btn.addEventListener("click", () => {
      audio.playUiClick();
      const val = btn.getAttribute("data-seed-preset");
      const nextSeed = val === "random" ? Math.floor(Math.random() * 900000) + 1000 : Number(val) || 42;
      initWorld(nextSeed);
    });
  });

  document.querySelectorAll("[data-game-mode]").forEach((btn) => {
    btn.addEventListener("click", () => {
      audio.playUiClick();
      const nextMode = btn.getAttribute("data-game-mode") === "creative" ? "creative" : "survival";
      if (nextMode !== currentGameMode) {
        currentGameMode = nextMode;
        initWorld(currentSeed);
      }
    });
  });

  document.querySelectorAll("[data-difficulty]").forEach((btn) => {
    btn.addEventListener("click", () => {
      audio.playUiClick();
      const nextDiff = btn.getAttribute("data-difficulty") === "astral" ? "astral" : "moonmeadow";
      if (nextDiff !== currentDifficulty) {
        currentDifficulty = nextDiff;
        initWorld(currentSeed);
      }
    });
  });

  // Top-right HUD quick buttons
  els.btnInv?.addEventListener("click", (e) => {
    e.stopPropagation();
    if (ui?.activeScreen) ui.closeScreen();
    else {
      setBreakHeld(false);
      ui?.openScreen("inventory");
    }
  });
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
    if (currentGameMode === "survival" && typeof mbt.mc_new_world === "function") {
      showToast("Flight is Creative-only (SC2-001)", 1600);
      return;
    }
    pendingToggleFly = true;
  });
  els.btnSeed.addEventListener("click", (e) => {
    e.stopPropagation();
    requestWorldRegenerate(false);
  });
  els.btnMute.addEventListener("click", (e) => {
    e.stopPropagation();
    if (!audio.muted && (!audio.ctx || audio.ctx.state !== "running")) {
      audio.unlock();
      audio.playUiClick();
      syncAudioButtonLabel();
      return;
    }
    audio.toggleMute();
    if (!audio.muted) {
      audio.unlock();
      audio.playUiClick();
    }
    syncAudioButtonLabel();
  });
  els.btnMicroBench.addEventListener("click", (e) => {
    e.stopPropagation();
    runMoonBitMicroBench(12000, 5);
  });

  // 10-Track OST Album Bar controls ("The Silk of Seven Stars")
  els.ostModeBtn?.addEventListener("click", () => {
    audio.unlock();
    audio.playUiClick();
    const cur = audio.getOstInfo().mode;
    audio.setOstMode(cur === "adaptive" ? "album" : "adaptive");
    syncOstPanel();
  });
  els.ostPrevBtn?.addEventListener("click", () => {
    audio.unlock();
    audio.playUiClick();
    audio.stepOstTrack(-1, { preview: !playing });
    syncOstPanel();
  });
  els.ostNextBtn?.addEventListener("click", () => {
    audio.unlock();
    audio.playUiClick();
    audio.stepOstTrack(1, { preview: !playing });
    syncOstPanel();
  });
  els.ostTrackSelect?.addEventListener("change", () => {
    audio.unlock();
    audio.playUiClick();
    audio.selectOstTrack(els.ostTrackSelect.value, { preview: !playing });
    syncOstPanel();
  });

  // Settings sliders & checkboxes
  const bindSlider = (el, key, onUpdate) => {
    if (!el) return;
    el.addEventListener("input", () => {
      settings[key] = Number(el.value);
      syncSettingsControls();
      applySettingsToEngine();
      persistSettings(settings);
      if (onUpdate) onUpdate(settings[key]);
    });
  };
  bindSlider(els.optSensitivity, "sensitivity");
  bindSlider(els.optFov, "fov", (v) => {
    currentFov = v;
  });
  bindSlider(els.optRenderDist, "renderDistance");
  bindSlider(els.optVolMaster, "volMaster");
  bindSlider(els.optVolMusic, "volMusic");
  bindSlider(els.optVolAmbience, "volAmbience");
  bindSlider(els.optVolSfx, "volSfx");

  els.optInvertY?.addEventListener("change", () => {
    settings.invertY = Boolean(els.optInvertY.checked);
    persistSettings(settings);
  });

  // Global capture-phase audio unlock on the very first user gesture anywhere
  // (critical when launched via ?autostart=1 from the launcher iframe).
  const unlockAudioOnGesture = () => {
    if (!audio.muted && (!audio.ctx || audio.ctx.state !== "running")) {
      audio.unlock();
      if (playing && state) {
        audio.updateMusic(state.tod, true);
      }
      syncAudioButtonLabel();
    }
  };
  window.addEventListener("pointerdown", unlockAudioOnGesture, { capture: true, passive: true });
  window.addEventListener("keydown", unlockAudioOnGesture, { capture: true, passive: true });
  window.addEventListener("touchstart", unlockAudioOnGesture, { capture: true, passive: true });
  window.addEventListener("wheel", unlockAudioOnGesture, { capture: true, passive: true });

  document.addEventListener("pointerlockchange", () => {
    if (document.pointerLockElement === els.canvas) {
      dropNextLockedMove = true;
      pointerLockGraceUntil = performance.now() + 80;
      dragging = false;
      dragButton = -1;
      dragWasUnlocked = false;
    } else {
      setBreakHeld(false);
    }
    syncLookHint();
  });

  // Autosave on tab hide / background (SC2-014)
  document.addEventListener("visibilitychange", () => {
    if (document.visibilityState === "hidden") {
      setBreakHeld(false);
      saveWorldToLocalStorage(true);
    }
  });
  window.addEventListener("blur", () => {
    setBreakHeld(false);
    dragging = false;
    dragButton = -1;
    dragWasUnlocked = false;
    keys.clear();
  });

  // Canvas interactions
  els.canvas.addEventListener("contextmenu", (e) => e.preventDefault());

  els.canvas.addEventListener("mousedown", (e) => {
    if (!playing || ui?.isModalOpen()) return;
    audio.unlock();
    const locked = document.pointerLockElement === els.canvas;
    if (locked) {
      if (e.button === 0) doLeftClickDown();
      else if (e.button === 2) doUseOrPlace();
    } else {
      // Unlocked canvas click: cleanly acquire pointer lock without accidental
      // block-mining or sensitivity lurch; falls back to smooth drag-look if
      // pointer lock is unavailable or declined.
      if (e.button === 0 || e.button === 2) {
        dragging = true;
        dragButton = e.button;
        dragWasUnlocked = true;
        dragTotalDist = 0;
        lastDragX = e.clientX;
        lastDragY = e.clientY;
        if (e.button === 0) {
          requestCanvasPointerLock();
        }
      }
    }
  });

  window.addEventListener("mouseup", (e) => {
    if (e.button === 0) {
      setBreakHeld(false);
    } else if (e.button === 2) {
      const wasShortRightClick = playing && dragging && dragButton === 2 && dragWasUnlocked && dragTotalDist < 6;
      if (wasShortRightClick && document.pointerLockElement !== els.canvas && !ui?.isModalOpen()) {
        doUseOrPlace();
      }
    }
    if (e.button === dragButton || e.button === 0) {
      dragging = false;
      dragButton = -1;
      dragWasUnlocked = false;
    }
  });

  window.addEventListener("mousemove", (e) => {
    if (!playing || ui?.isModalOpen()) return;
    const ySign = settings.invertY ? -1 : 1;
    if (document.pointerLockElement === els.canvas) {
      if (dropNextLockedMove) {
        dropNextLockedMove = false;
        return;
      }
      const rawX = e.movementX || 0;
      const rawY = e.movementY || 0;
      if (rawX === 0 && rawY === 0) return;
      // Ignore only OS cursor-warp spikes immediately after lock acquisition
      if (performance.now() < pointerLockGraceUntil && (Math.abs(rawX) > 180 || Math.abs(rawY) > 180)) {
        return;
      }
      // Clamp extreme hardware glitches cleanly rather than dropping fast flick turns
      const mx = Math.max(-MAX_LOCKED_DELTA_PX, Math.min(MAX_LOCKED_DELTA_PX, rawX));
      const my = Math.max(-MAX_LOCKED_DELTA_PX, Math.min(MAX_LOCKED_DELTA_PX, rawY));
      const sens = BASE_LOOK_SENSITIVITY * settings.sensitivity;
      targetYaw -= mx * sens;
      targetPitch = Math.max(-MAX_PITCH, Math.min(MAX_PITCH, targetPitch - my * sens * ySign));
    } else if (dragging) {
      const dx = e.clientX - lastDragX;
      const dy = e.clientY - lastDragY;
      lastDragX = e.clientX;
      lastDragY = e.clientY;
      dragTotalDist += Math.hypot(dx, dy);
      if (dragTotalDist < 4) return;
      const cx = Math.max(-MAX_LOCKED_DELTA_PX, Math.min(MAX_LOCKED_DELTA_PX, dx));
      const cy = Math.max(-MAX_LOCKED_DELTA_PX, Math.min(MAX_LOCKED_DELTA_PX, dy));
      const sens = BASE_DRAG_SENSITIVITY * settings.sensitivity;
      targetYaw -= cx * sens;
      targetPitch = Math.max(-MAX_PITCH, Math.min(MAX_PITCH, targetPitch - cy * sens * ySign));
    }
  });

  window.addEventListener("wheel", (e) => {
    if (!playing || !state || ui?.isModalOpen()) return;
    const dir = e.deltaY > 0 ? 1 : -1;
    selectSlot((state.slot || 0) + dir);
  });

  window.addEventListener("keydown", (e) => {
    if (document.activeElement === els.seedInput) {
      if (e.key === "Enter") enterWorld(true);
      return;
    }
    const code = e.code;

    if (code === "KeyB" && !ui?.isModalOpen()) {
      e.preventDefault();
      toggleBenchDrawer();
      return;
    }
    if (code === "Escape") {
      if (ui?.activeScreen) {
        ui.closeScreen();
        return;
      }
      if (playing && document.pointerLockElement !== els.canvas) {
        showPauseOverlay(false);
      }
      return;
    }
    if (code === "KeyE" && (playing || ui?.activeScreen)) {
      e.preventDefault();
      if (ui?.activeScreen) {
        ui.closeScreen();
      } else if (!ui?.deathShown) {
        setBreakHeld(false);
        ui?.openScreen("inventory");
      }
      return;
    }

    if (!playing || ui?.isModalOpen()) return;
    keys.add(code);

    if (code === "KeyF") {
      if (currentGameMode === "survival" && typeof mbt.mc_new_world === "function") {
        showToast("Flight is disabled in Survival mode", 1500);
      } else {
        pendingToggleFly = true;
      }
    } else if (code === "KeyT") {
      toggleDayNight();
    } else if (code === "KeyQ") {
      e.preventDefault();
      if (typeof mbt.mc_drop_selected === "function") {
        const dropped = mbt.mc_drop_selected(Boolean(e.ctrlKey));
        if (dropped > 0) {
          audio.playUiClick();
          const inv = ui?.fetchInventory();
          if (inv) ui.renderHotbar(inv.slots, state ? state.slot || 0 : 0, currentGameMode);
        }
      }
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
  const canMove = playing && !ui?.isModalOpen();

  if (canMove) {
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
    if (keys.has("KeyC") && !isFlying) extraMask |= INPUT_SNEAK;
    if ((keys.has("ControlLeft") || keys.has("ControlRight")) && !isFlying) extraMask |= INPUT_SPRINT;
  }

  // Frame-rate-independent ultra-responsive camera look smoothing (64-bit IEEE float,
  // zero 3-decimal JSON quantization, kills Wayland/polling-rate micro-stutter).
  const lookAlpha = 1 - Math.exp(-LOOK_SMOOTH_RATE * dtSec);
  const dyaw = targetYaw - yaw;
  const dpitch = targetPitch - pitch;
  yaw = Math.abs(dyaw) < 1e-5 ? targetYaw : yaw + dyaw * lookAlpha;
  pitch = Math.abs(dpitch) < 1e-5 ? targetPitch : pitch + dpitch * lookAlpha;

  const toggleFly = pendingToggleFly;
  pendingToggleFly = false;

  const t0 = performance.now();
  const raw = mbt.mc_step(dtSec, fwd, strafe, vert, yaw, pitch, jump, toggleFly, TIME_SPEED, extraMask);
  stepRing.push(performance.now() - t0);
  state = JSON.parse(raw);

  // Pull v2 sky, mining progress, and spatial audio events every frame
  if (typeof mbt.mc_sky === "function") {
    skyState = safeJsonParse(mbt.mc_sky(), skyState);
  }
  if (typeof mbt.mc_mining_progress === "function") {
    miningState = safeJsonParse(mbt.mc_mining_progress(), null);
    if (miningState && miningState.active && miningState.stage > lastBreakStage) {
      lastBreakStage = miningState.stage;
      swingTimer = 1.0;
      const hitPos = state && state.hit ? { x: state.bx + 0.5, y: state.by + 0.5, z: state.bz + 0.5 } : null;
      audio.playBreak(state?.hitBlock || 3, hitPos, {
        gain: 0.42,
        playbackRate: 0.88 + miningState.stage * 0.09,
      });
    } else if (!miningState || !miningState.active) {
      lastBreakStage = 0;
    }
  }
  if (typeof mbt.mc_audio_events === "function") {
    audio.consumeEvents(mbt.mc_audio_events());
  }

  // Spawn break particles when survival hold-to-break finishes breaking a block
  if (typeof state.broken === "number" && state.broken > prevBrokenCount) {
    prevBrokenCount = state.broken;
    swingTimer = 1.0;
    if (renderer && state.hit) {
      renderer.spawnBreakParticles(state.bx, state.by, state.bz, state.hitBlock || 3);
    }
  }

  // Hurt vignette & impact cue when player health drops
  if (typeof state.health === "number" && state.health < prevHealth) {
    hurtFlashUntil = performance.now() + 260;
    if (typeof mbt.mc_audio_events !== "function") {
      audio.playHurt();
    }
  }
  if (typeof state.health === "number") prevHealth = state.health;

  // Listener tracking (unquantized 64-bit camera yaw/pitch) + movement feedback
  audio.updateListener(state.x, state.eyeY, state.z, yaw, pitch);

  const invDt = dtSec > 0.0001 ? 1 / dtSec : 60;
  const horizStep = Math.hypot(state.x - prevX, state.z - prevZ);
  const hSpeed = horizStep * invDt;
  const estVy = (state.y - prevY) * invDt;

  if (!prevOnGround && state.onGround && !state.flying && !state.inWater && estVy < -2.2) {
    landingDip = Math.max(-0.16, -0.025 * Math.min(8, Math.abs(estVy)));
    audio.playLand(Math.abs(estVy));
  }
  landingDip *= Math.exp(-14 * dtSec);
  if (Math.abs(landingDip) < 0.0005) landingDip = 0;

  if (Boolean(state.inWater) !== prevInWater) {
    if (typeof mbt.mc_audio_events !== "function") {
      audio.playSplash(Boolean(state.inWater), { x: state.x, y: state.y, z: state.z });
    }
  }

  const movingOnGround = canMove && state.onGround && !state.flying && hSpeed > 0.4;
  bobBlend += ((movingOnGround ? 1 : 0) - bobBlend) * Math.min(1, dtSec * 10);
  if (movingOnGround) bobPhase += dtSec * Math.min(9.5, hSpeed) * 1.95;

  const sprintingNow = canMove && !state.flying && Boolean(state.sprinting || (extraMask & INPUT_SPRINT)) && hSpeed > 1.0;
  const targetFov = settings.fov + (sprintingNow ? SPRINT_FOV_BOOST : 0);
  currentFov += (targetFov - currentFov) * Math.min(1, dtSec * 10);

  if (swingTimer > 0) swingTimer = Math.max(0, swingTimer - dtSec * 4.8);
  if (slotPopTimer > 0) slotPopTimer = Math.max(0, slotPopTimer - dtSec * 6.0);

  // Footsteps strictly every 0.45 blocks walked (SC2-015)
  audio.updateFootsteps(horizStep, {
    inWater: Boolean(state.inWater),
    onGround: Boolean(state.onGround),
    flying: Boolean(state.flying),
    groundBlockId: state.groundBlock || 1,
    active: canMove,
  });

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
    const entities = typeof mbt.mc_entities === "function" ? mbt.mc_entities() : null;
    lastEntitiesRaw = entities;
    const bobX = Math.cos(bobPhase) * 0.022 * bobBlend;
    const bobY = Math.sin(bobPhase * 2.0) * 0.042 * bobBlend;
    lastRenderStats = renderer.render(state, now * 0.001, {
      yaw,
      pitch,
      bobX,
      bobY,
      landingDip,
      fovDeg: currentFov,
      heldBlockId: getSelectedBlockId(),
      swingProgress: swingTimer > 0 ? 1 - swingTimer : 0,
      slotPop: slotPopTimer,
      entities,
      sky: skyState,
      mining: miningState,
    });
  }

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
    currentGameMode = launch.gameMode;
    currentDifficulty = launch.difficulty;

    renderer = new VoxelRenderer(els.canvas);
    syncSettingsControls();
    applySettingsToEngine();

    ui = new GameUI({
      mbt,
      audio,
      atlasPixels: renderer.atlasPixels,
      onSelectSlot: (slot) => selectSlot(slot),
      onCloseScreen: () => {
        if (playing) {
          requestCanvasPointerLock();
        }
      },
      onRespawn: () => {
        if (typeof mbt.mc_respawn === "function") {
          state = JSON.parse(mbt.mc_respawn());
          setCameraAngles(
            typeof state.yaw === "number" ? state.yaw : 0.0,
            typeof state.pitch === "number" ? state.pitch : -0.15
          );
          prevHealth = typeof state.health === "number" ? state.health : 20;
          ui.updateDeathScreen(false);
          showToast("Respawned at the Moonstone Shrine", 1800);
        }
      },
      onToast: showToast,
    });

    bindEvents();
    initWorld(launch.seed, launch);
    probeShippedWasmGcArtifact();
    syncResumeSaveButton();

    // 60-second autosave loop (SC2-014)
    setInterval(() => {
      if (playing && hasEnteredOnce) {
        saveWorldToLocalStorage(true);
      }
    }, AUTOSAVE_INTERVAL_MS);

    initialized = true;
    if (els.btnPlay) {
      els.btnPlay.disabled = false;
      els.btnPlay.removeAttribute("aria-disabled");
      els.btnPlay.textContent = "Enter World";
    }
    els.errorRecovery?.classList.add("hidden");
    els.statusBanner.textContent = "Ready · 602,112 voxels · 9-Pass WebGL2 · 23-Cue ElevenLabs Studio Audio";

    if (launch.openBench) toggleBenchDrawer(true);
    if (launch.autostart) enterWorld(false);

    // Verification & automation hooks
    window.__SELUNECRAFT__ = {
      ready: true,
      version: "2.0",
      getState: () => state,
      getCamera: () => ({ yaw, pitch, targetYaw, targetPitch }),
      getSky: () => skyState,
      getRenderStats: () => lastRenderStats,
      getLastMicroBench: () => lastMicroBench,
      getAudioDebug: () => audio.getDebugInfo(),
      getOstInfo: () => audio.getOstInfo(),
      setOstMode: (mode) => {
        const res = audio.setOstMode(mode);
        syncOstPanel();
        return res;
      },
      selectOstTrack: (idOrIndex, opts) => {
        const res = audio.selectOstTrack(idOrIndex, opts);
        syncOstPanel();
        return res;
      },
      initAudioGraph: () => audio.initGraph(),
      toggleBench: toggleBenchDrawer,
      toggleTime: toggleDayNight,
      runMicroBench: runMoonBitMicroBench,
      breakBlock: doBreak,
      placeBlock: doPlace,
      openScreen: (name, pos) => ui.openScreen(name, pos),
      closeScreen: () => ui.closeScreen(),
      saveWorld: () => saveWorldToLocalStorage(true),
      buildSavePayload,
      loadWorldFromJson,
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
    els.errorRecovery?.classList.remove("hidden");
    console.error("SelûneCraft bootstrap error:", err);
  }
}

bootstrap();
