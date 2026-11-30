/**
 * SelûneCraft v2 — Thin Browser Host Entry Point (`web/main.js`)
 * Keeps only rAF, Pointer Lock (unadjustedMovement), DOM events, localStorage,
 * Canvas2D sparkline stroke, microbench runner, and `window.__SELUNECRAFT__`;
 * delegates telemetry, query parsing, settings clamping, reset guard, and camera
 * smoothing/bob/FOV/dip to compiled pure MoonBit (`./selunecraft_mbt.mjs`).
 */

import * as mbt from "./selunecraft_mbt.mjs";
import { BLOCK_NAMES, HOTBAR_ITEMS } from "./atlas.js";
import { SoundMixer } from "./audio.js";
import { VoxelRenderer, LUNAR_PHASE_NAMES } from "./webgl.js";
import { GameUI } from "./ui.js";

const TOTAL_CHUNKS = 49, WORLD_CHUNKS_X = 7, RING_SIZE = 120, TIME_SPEED = 1.0 / 1200.0;
const SHRINE_X = 56.5, SHRINE_Y = 20.0, SHRINE_Z = 56.5;
const SETTINGS_STORAGE_KEY = "selunecraft-settings-v2";
const INPUT_SPRINT = 64, INPUT_SNEAK = 128;

const mbtHost = () => window.__SELUNECRAFT_MBT__ || null;
const isMenuModalOpen = () => mbtHost()?.isMenuModalOpen?.() === "true";
const isEditableElement = (el) => {
  if (!el) return false;
  const tag = (el.tagName || "").toUpperCase();
  return tag === "INPUT" || tag === "TEXTAREA" || tag === "SELECT" || Boolean(el.isContentEditable);
};

const safeJson = (raw, fb = null) => { if (!raw || typeof raw !== "string") return fb; try { return JSON.parse(raw); } catch { return fb; } };
const MAX_U64_SEED = 18446744073709551615n;
function normalizeSeedString(raw, fallback = "42") {
  try {
    if (typeof raw === "bigint") {
      const v = raw < 0n ? -raw + 1n : raw === 0n ? 42n : raw;
      return v <= MAX_U64_SEED ? v.toString() : fallback;
    }
    const s = String(raw ?? "").trim();
    if (/^\d+$/.test(s)) {
      const b = BigInt(s);
      if (b > 0n && b <= MAX_U64_SEED) return b.toString();
      return fallback;
    }
    if (/^-\d+$/.test(s)) {
      const b = -BigInt(s) + 1n;
      if (b > 0n && b <= MAX_U64_SEED) return b.toString();
      return fallback;
    }
    const n = Number(s);
    if (Number.isFinite(n)) {
      const i = Math.trunc(n);
      const b = BigInt(i < 1 ? Math.abs(i) + 1 : i);
      if (b > 0n && b <= MAX_U64_SEED) return b.toString();
    }
  } catch {}
  return fallback;
}
function splitSeedU64(seed) {
  const str = normalizeSeedString(seed, "42");
  const b = BigInt(str);
  return { str, hi: Number((b >> 32n) & 0xffffffffn) | 0, lo: Number(b & 0xffffffffn) | 0 };
}
function extractRawQuerySeed(search) {
  try {
    const raw = new URLSearchParams(search || "").get("seed");
    if (raw !== null && raw.trim() !== "") return normalizeSeedString(raw, "");
  } catch {}
  return "";
}
const loadSettings = () => { try { return JSON.parse(mbt.mc_clamp_settings(window.localStorage.getItem(SETTINGS_STORAGE_KEY) || "{}")); } catch { return JSON.parse(mbt.mc_clamp_settings("{}")); } };
const persistSettings = (cfg) => { Object.assign(cfg, JSON.parse(mbt.mc_clamp_settings(JSON.stringify(cfg)))); try { window.localStorage.setItem(SETTINGS_STORAGE_KEY, JSON.stringify(cfg)); } catch {} };

const EL_IDS = {
  canvas: "gl-canvas", underwater: "underwater-veil", hurtVeil: "hurt-veil", toast: "hud-toast",
  audioUnlockBanner: "audio-unlock-banner", lookHint: "look-hint", crosshair: "crosshair",
  overlay: "title-overlay", overlayHeading: "overlay-heading", worldCreatePanel: "world-create-panel",
  seedInput: "seed-input", statusBanner: "status-banner", errorRecovery: "play-error-recovery",
  btnPlay: "btn-play", btnResumeSave: "btn-resume-save", btnSaveWorld: "btn-save-world",
  btnExportSave: "btn-export-save", btnImportSave: "btn-import-save", importSaveFile: "import-save-file",
  btnQuitTitle: "btn-quit-title", btnInv: "btn-inv", btnBench: "btn-bench", btnTime: "btn-time",
  btnFly: "btn-fly", btnSeed: "btn-seed", btnEnableMusic: "btn-enable-music", btnEnableMusicLabel: "btn-enable-music-label",
  btnMute: "btn-mute", btnMuteLabel: "btn-mute-label",
  btnMicroBench: "btn-run-microbench", microBenchOut: "microbench-out", benchDrawer: "bench-drawer",
  sparkline: "bench-sparkline", sparkScale: "spark-scale",
  optSensitivity: "opt-sensitivity", optSensitivityVal: "opt-sensitivity-val", optFov: "opt-fov", optFovVal: "opt-fov-val",
  optRenderDist: "opt-render-dist", optRenderDistVal: "opt-render-dist-val", optInvertY: "opt-invert-y",
  optVolMaster: "opt-vol-master", optVolMasterVal: "opt-vol-master-val", optVolMusic: "opt-vol-music", optVolMusicVal: "opt-vol-music-val",
  optVolAmbience: "opt-vol-ambience", optVolAmbienceVal: "opt-vol-ambience-val", optVolSfx: "opt-vol-sfx", optVolSfxVal: "opt-vol-sfx-val",
  btnAudioDefaults: "btn-audio-defaults",
  ostEnableBtn: "ost-enable-btn", ostModeBtn: "ost-mode-btn", ostPrevBtn: "ost-prev-btn", ostNextBtn: "ost-next-btn", ostTrackSelect: "ost-track-select",
  ostNowPlaying: "ost-now-playing", ostStatusBadge: "ost-status-badge", ostChapterNote: "ost-chapter-note", ostCoverThumb: "ost-cover-thumb",
  journey: "journey", journeyTitle: "journey-title", journeyHint: "journey-hint", journeyDistance: "journey-distance",
  hudFps: "hud-fps", hudPos: "hud-pos", hudChunks: "hud-chunks", hudQuads: "hud-quads", hudMode: "hud-mode",
  hudSky: "hud-sky", hudSeed: "hud-seed", hudTarget: "hud-target", hudCounts: "hud-counts",
  bmRuntime: "bm-runtime", bmFps: "bm-fps", bmFrame: "bm-frame", bmStep: "bm-step", bmMesh: "bm-mesh",
  bmChunks: "bm-chunks", bmTris: "bm-tris", bmCull: "bm-cull", bmDraws: "bm-draws", bmAudio: "bm-audio", bmHeap: "bm-heap",
};
const els = Object.fromEntries(Object.entries(EL_IDS).map(([k, id]) => [k, document.getElementById(id)]));

const journeyInstructions = document.querySelectorAll("[data-journey-stage]");
const audio = new SoundMixer("./audio");
const settings = loadSettings();
const keys = new Set();

let renderer = null, ui = null, state = null, skyState = null, miningState = null, lastMicroBench = null, toastTimer = null;
let currentSeed = "42", currentGameMode = "survival", currentDifficulty = "moonmeadow", runtimeSummary = "MoonBit 1.0 RC1 · JS ESM", lastOstUiKey = "";
let pendingToggleFly = false, benchOpen = false, initialized = false, hasEnteredOnce = false, worldEnteredOrLoaded = false, loadedFromSave = false, playing = false;
let dragging = false, dragButton = -1, dragWasUnlocked = false, lastDragX = 0, lastDragY = 0, dragTotalDist = 0;
let breakHeld = false, lastBreakStage = 0, prevBrokenCount = 0, hurtFlashUntil = 0, prevHealth = 20, lastHudMessageSeq = 0;
let camMotion = new Float32Array([settings.fov, 0, 0, 0]), swingTimer = 0, slotPopTimer = 0;
let actionKind = "mine", hasSavedBrowserWorld = false;
let prevOnGround = true, prevInWater = false, prevX = SHRINE_X, prevY = SHRINE_Y, prevZ = SHRINE_Z, lastFrameTs = performance.now();
let lastRenderStats = { drawCalls: 0, loadedChunks: 0, renderedQuads: 0, renderedTris: 0, glassQuads: 0, cutoutQuads: 0, solidBlocks: 0, activeParticles: 0, renderedMobs: 0, renderedItems: 0, lunarPhase: 1, passCount: 9 };

const syncLookHint = () => els.lookHint?.classList.toggle("hidden", !(playing && document.pointerLockElement !== els.canvas && !ui?.isModalOpen() && !isMenuModalOpen()));
const markUserSessionActive = () => { if (initialized && playing) worldEnteredOrLoaded = true; };
const clearHeldKeys = () => { setBreakHeld(false); dragging = dragWasUnlocked = false; dragButton = -1; keys.clear(); };
const unlockAudioForGesture = () => { audio.unlock(true); audio.playUiClick(); syncAudioButtonLabel(); };

function syncAudioButtonLabel() {
  const ost = audio.getOstInfo();
  const enabled = playing && !audio.muted && settings.volMaster > 0;
  const needs = enabled && !audio.isAudioRunning();
  const musicAudible = audio.isMusicAudible();
  const musicIdleOrRetry = enabled && settings.volMusic > 0 && (ost.playbackStatus === "retry" || ost.playbackStatus === "idle");
  if (els.audioUnlockBanner) {
    els.audioUnlockBanner.classList.toggle("hidden", !needs && !musicIdleOrRetry);
    const text = ost.playbackStatus === "retry" ? "Retry Music (U)" : "Enable Music";
    if (els.audioUnlockBanner.textContent !== text) els.audioUnlockBanner.textContent = text;
  }
  if (els.btnEnableMusic && els.btnEnableMusicLabel) {
    const label = musicAudible ? (audio.ostDirectMode ? "Music: Direct" : "Music: On") : "Enable Music";
    if (els.btnEnableMusicLabel.textContent !== label) els.btnEnableMusicLabel.textContent = label;
    els.btnEnableMusic.classList.toggle("active", musicAudible);
    els.btnEnableMusic.classList.toggle("needs-music", !musicAudible);
    els.btnEnableMusic.setAttribute("aria-pressed", musicAudible ? "true" : "false");
  }
  if (els.ostEnableBtn) {
    const olabel = musicAudible ? (audio.ostDirectMode ? "Music: Direct" : "Music On (Override)") : "Enable Music";
    if (els.ostEnableBtn.textContent !== olabel) els.ostEnableBtn.textContent = olabel;
  }
  if (!els.btnMuteLabel) return;
  if (audio.muted) els.btnMuteLabel.textContent = "Muted";
  else if (settings.volMaster <= 0) els.btnMuteLabel.textContent = "Master 0%";
  else if (settings.volMusic <= 0) els.btnMuteLabel.textContent = "Music 0%";
  else els.btnMuteLabel.textContent = needs ? "Audio · Click" : "Audio";
}

function forceEnableMusicAction({ preferDirect = false, lockPointer = false } = {}) {
  let volRestored = false;
  if (settings.volMaster <= 0) { settings.volMaster = 100; volRestored = true; }
  if (settings.volMusic <= 0) { settings.volMusic = 75; volRestored = true; }
  if (volRestored) {
    persistSettings(settings);
    syncSettingsControls();
    applySettingsToEngine();
    mbtHost()?.syncMenuSettings?.(JSON.stringify(settings));
  }
  const res = audio.forceEnableMusic(state?.tod ?? 0.25, typeof state?.ostTrack === "string" ? state.ostTrack : "", { preferDirect });
  if (res.mode !== "direct") audio.playUiClick();
  syncAudioButtonLabel();
  syncOstPanel();
  const ost = audio.getOstInfo();
  const trackLabel = ost.currentTrackTitle || "Soundtrack";
  showToast(res.mode === "direct" ? `Direct music override: ${trackLabel}` : `Music enabled: ${trackLabel}`, 1800);
  if (lockPointer && playing && !ui?.isModalOpen() && !isMenuModalOpen()) {
    try { els.canvas?.focus?.({ preventScroll: true }); } catch {}
    if (document.pointerLockElement !== els.canvas) requestCanvasPointerLock();
  }
  return res;
}

function toggleAudioMute() {
  if (!audio.muted && !audio.isAudioRunning()) {
    audio.unlock(true);
    audio.playUiClick();
    syncAudioButtonLabel();
    return audio.muted;
  }
  const muted = audio.toggleMute();
  if (!muted) {
    audio.unlock(true);
    audio.playUiClick();
  }
  syncAudioButtonLabel();
  return muted;
}

function restoreAudioDefaults() {
  settings.volMaster = 100;
  settings.volMusic = 75;
  settings.volAmbience = 80;
  settings.volSfx = 90;
  persistSettings(settings);
  syncSettingsControls();
  applySettingsToEngine();
  if (audio.muted) audio.toggleMute();
  audio.unlock(true);
  audio.playUiClick();
  syncAudioButtonLabel();
  showToast("Audio levels restored (100/75/80/90%)", 1800);
}

function syncOstPanel() {
  if (!els.ostNowPlaying && !els.ostTrackSelect) return;
  const info = audio.getOstInfo();
  const status = audio.muted ? "muted" : info.playbackStatus;
  const key = `${info.mode}|${info.currentTrackId}|${status}|${info.playingTrackId}`;
  if (key === lastOstUiKey) return;
  lastOstUiKey = key;
  const num = String(info.currentTrackNumber || 1).padStart(2, "0");
  if (els.ostCoverThumb) { els.ostCoverThumb.src = `./audio/ost/art/${num}.jpg`; els.ostCoverThumb.alt = `${info.currentTrackTitle} artwork`; }
  if (els.ostNowPlaying) els.ostNowPlaying.textContent = `${num} · ${info.currentTrackTitle}${info.currentKeyMode ? ` · ${info.currentKeyMode}` : ""}`;
  if (els.ostStatusBadge) {
    const labels = { soundtrack: "Soundtrack playing", fallback: "Ambience playing", loading: "Loading music", retry: "Music unavailable", muted: "Muted" };
    els.ostStatusBadge.textContent = labels[status] ?? "Ready";
  }
  if (els.ostModeBtn) els.ostModeBtn.textContent = info.mode === "album" ? "Mode: Album" : "Mode: Adaptive";
  if (els.ostTrackSelect && info.currentTrackId) els.ostTrackSelect.value = info.currentTrackId;
  if (els.ostChapterNote && info.currentChapter) els.ostChapterNote.textContent = info.currentChapter;
}

function showToast(msg, durationMs = 2000, level = "info", dedupeKey = "") {
  if (!msg) return;
  const host = mbtHost();
  if (host?.enqueueMenuToast) {
    host.enqueueMenuToast(JSON.stringify({
      message: String(msg),
      level,
      durationMs: durationMs | 0,
      dedupeKey: dedupeKey || "",
    }));
    return;
  }
  if (!els.toast) return;
  els.toast.textContent = msg; els.toast.classList.remove("hidden");
  if (toastTimer) clearTimeout(toastTimer);
  toastTimer = setTimeout(() => { els.toast.classList.add("hidden"); toastTimer = null; }, durationMs);
}

function syncResumeSaveButton(hasSaved = null) {
  if (hasSaved !== null) hasSavedBrowserWorld = Boolean(hasSaved);
  els.btnResumeSave?.classList.toggle("hidden", !hasSavedBrowserWorld);
}

const buildSavePayload = () => mbt.mc_save();

function syncLoadedWorld({ seed, mode, difficulty, yaw, pitch, worldHashHex } = {}) {
  if (seed) currentSeed = normalizeSeedString(seed, currentSeed);
  if (mode) currentGameMode = mode === "creative" ? "creative" : "survival";
  if (difficulty) currentDifficulty = difficulty === "astral" ? "astral" : "moonmeadow";
  if (typeof yaw === "number") mbt.mc_cam_set_angles(yaw, typeof pitch === "number" ? pitch : -0.15);
  loadedFromSave = true;
  worldEnteredOrLoaded = true;
  syncWorldCreationControls();
  renderer?.clearChunks();
  streamDirtyChunks(16);
  stepSimulation(0.001);
  if (state?.seed) { currentSeed = normalizeSeedString(state.seed, currentSeed); syncWorldCreationControls(); }
  ui?.fetchInventory();
  selectSlot(state?.slot || 0, true);
  if (worldHashHex) {
    lastHudMessageSeq = state?.hudMessageSeq ?? lastHudMessageSeq;
  }
}

function loadWorldFromJson(jsonText) {
  const parsed = safeJson(jsonText);
  if (!parsed || parsed.schema !== "selunecraft-save/2") { showToast("Invalid save file (expected schema selunecraft-save/2)", 2400); return false; }
  const hash = mbt.mc_load(jsonText);
  if (!hash) { showToast("Save file rejected by engine", 2400); return false; }
  syncLoadedWorld({
    seed: parsed.seed,
    mode: parsed.mode,
    difficulty: parsed.player?.difficulty,
    yaw: parsed.player?.yaw,
    pitch: parsed.player?.pitch,
    worldHashHex: (hash >>> 0).toString(16),
  });
  showToast(`Loaded world (seed ${currentSeed}, hash 0x${(hash >>> 0).toString(16)})`, 2200);
  return true;
}

function applySettingsToEngine() {
  renderer?.setRenderDistance(settings.renderDistance);
  audio.setVolumes({ master: settings.volMaster / 100, music: settings.volMusic / 100, ambience: settings.volAmbience / 100, sfx: settings.volSfx / 100 });
}

function syncSettingsControls() {
  for (const [el, vEl, v, fmt] of [
    [els.optSensitivity, els.optSensitivityVal, settings.sensitivity, `${settings.sensitivity.toFixed(1)}\u00d7`],
    [els.optFov, els.optFovVal, settings.fov, `${settings.fov}\u00b0`],
    [els.optRenderDist, els.optRenderDistVal, settings.renderDistance, `${settings.renderDistance}b`],
    [els.optVolMaster, els.optVolMasterVal, settings.volMaster, `${settings.volMaster}%`],
    [els.optVolMusic, els.optVolMusicVal, settings.volMusic, `${settings.volMusic}%`],
    [els.optVolAmbience, els.optVolAmbienceVal, settings.volAmbience, `${settings.volAmbience}%`],
    [els.optVolSfx, els.optVolSfxVal, settings.volSfx, `${settings.volSfx}%`],
  ]) { if (el) el.value = String(v); if (vEl) vEl.textContent = fmt; }
  if (els.optInvertY) els.optInvertY.checked = Boolean(settings.invertY);
}

function syncWorldCreationControls() {
  if (els.seedInput) els.seedInput.value = String(currentSeed);
  if (els.hudSeed) els.hudSeed.textContent = String(currentSeed);
  document.querySelectorAll("[data-seed-preset]").forEach((b) => b.classList.toggle("active", b.getAttribute("data-seed-preset") === String(currentSeed)));
  for (const [attr, cur] of [["data-game-mode", currentGameMode], ["data-difficulty", currentDifficulty]]) {
    document.querySelectorAll(`[${attr}]`).forEach((b) => { const on = b.getAttribute(attr) === cur; b.classList.toggle("active", on); b.setAttribute("aria-pressed", String(on)); });
  }
}

function selectSlot(slotIdx, silent = false) {
  const clamped = ((slotIdx % 9) + 9) % 9;
  mbt.mc_set_slot(clamped);
  if (!silent) { audio.playSlot(); slotPopTimer = 1.0; }
  if (state) state.slot = clamped;
  ui?.renderHotbar(null, clamped, currentGameMode);
}

function getSelectedBlockId() {
  const idx = state?.slot ?? 0, item = ui?.getSelectedSlotItem(idx);
  if (item) return typeof item.blockId === "number" ? item.blockId : 0;
  return ui?.hasV2Inventory() ? 0 : (HOTBAR_ITEMS[idx] || HOTBAR_ITEMS[0]).blockId;
}

function initWorld(seed, launchOpts = null) {
  const { str, hi, lo } = splitSeedU64(seed);
  currentSeed = str;
  loadedFromSave = false;
  if (launchOpts?.gameMode) currentGameMode = launchOpts.gameMode;
  if (launchOpts?.difficulty) currentDifficulty = launchOpts.difficulty;
  syncWorldCreationControls(); renderer?.clearChunks(); setBreakHeld(false);
  state = JSON.parse(mbt.mc_new_world_with_journey(hi, lo, currentGameMode === "creative" ? 1 : 0, currentDifficulty === "astral" ? 1 : 0));
  if (state?.seed) currentSeed = normalizeSeedString(state.seed, currentSeed);
  syncWorldCreationControls();
  mbt.mc_cam_set_angles(state.yaw ?? 0.0, state.pitch ?? -0.15);
  prevX = state.x; prevY = state.y; prevZ = state.z;
  prevOnGround = Boolean(state.onGround); prevInWater = Boolean(state.inWater);
  prevHealth = state.health ?? 20; prevBrokenCount = state.broken ?? 0;
  lastHudMessageSeq = state.hudMessageSeq ?? 0;
  if (launchOpts?.todOverride !== null && launchOpts?.todOverride !== undefined) {
    mbt.mc_set_time(launchOpts.todOverride);
    state.tod = launchOpts.todOverride;
    if (typeof mbt.mc_current_ost_track === "function") state.ostTrack = mbt.mc_current_ost_track();
  }
  if (launchOpts?.startFlying && !state.flying) pendingToggleFly = true;
  ui?.fetchInventory(); selectSlot(state.slot || 0, true); streamDirtyChunks(8);
}

function streamDirtyChunks(budget) {
  let popped = 0;
  while (popped < budget) {
    const t0 = performance.now(), idx = mbt.mc_pop_chunk_mesh_bin(), t1 = performance.now();
    if (idx < 0) break;
    mbt.mc_telemetry_push(3, t1 - t0);
    renderer?.uploadChunkMesh({ idx, cx: idx % WORLD_CHUNKS_X, cz: Math.floor(idx / WORLD_CHUNKS_X), stride: 11, solid: mbt.mc_mesh_buffer(0), water: mbt.mc_mesh_buffer(1), glass: mbt.mc_mesh_buffer(2), cutout: mbt.mc_mesh_buffer(3) });
    mbt.mc_telemetry_push(4, performance.now() - t1);
    popped++;
  }
  return popped;
}

function setBreakHeld(held) {
  const next = Boolean(held);
  if (next === breakHeld) return;
  breakHeld = next;
  mbt.mc_set_break_held(next);
  if (!next) lastBreakStage = 0;
}

function animateAction(kind) {
  actionKind = kind;
  swingTimer = 1;
}

function doLeftClickDown() {
  if (mbt.mc_attack() > 0) { animateAction("attack"); return; }
  const gear = mbt.mc_held_gear_id?.() ?? 0;
  if (gear > 0 && gear <= 16 && gear % 4 === 0) animateAction("attack");
  setBreakHeld(true);
  if (currentGameMode === "creative") doBreak();
}

function doBreak() {
  const hit = state?.hit ? [state.bx, state.by, state.bz] : null, id = mbt.mc_break();
  if (id > 0) {
    animateAction("mine");
    if (renderer && hit) renderer.spawnBreakParticles(hit[0], hit[1], hit[2], id);
    streamDirtyChunks(6); ui?.fetchInventory(); ui?.renderHotbar(null, state?.slot || 0, currentGameMode);
  }
  return id;
}

function doUseOrPlace() {
  const u = mbt.mc_use();
  if (u === 18) { setBreakHeld(false); ui?.openScreen("crafting", state ? { x: state.bx, y: state.by, z: state.bz } : null); return u; }
  if ((u === 19 || u === 20) && state?.hit) { setBreakHeld(false); ui?.openScreen(u === 19 ? "furnace" : "chest", { x: state.bx, y: state.by, z: state.bz }); return u; }
  if (u === 22) { animateAction("use"); audio.playPlace(22, state?.hit ? { x: state.bx + 0.5, y: state.by + 0.5, z: state.bz + 0.5 } : null); streamDirtyChunks(4); return u; }
  if (u === 100) { animateAction("use"); audio.playEat(); ui?.fetchInventory(); ui?.renderHotbar(null, state?.slot || 0, currentGameMode); return u; }
  return doPlace();
}

function doPlace() {
  const id = mbt.mc_place();
  if (id > 0) { animateAction("use"); streamDirtyChunks(6); ui?.fetchInventory(); ui?.renderHotbar(null, state?.slot || 0, currentGameMode); }
  return id;
}

function toggleDayNight() {
  markUserSessionActive();
  const isDay = (state?.tod ?? 0.25) < 0.5, nextTod = isDay ? 0.75 : 0.25;
  mbt.mc_set_time(nextTod);
  if (state) {
    state.tod = nextTod;
    if (typeof mbt.mc_current_ost_track === "function") state.ostTrack = mbt.mc_current_ost_track();
  }
  const isNight = nextTod >= 0.5;
  if (els.hudSky) {
    els.hudSky.textContent = isNight ? "ASTRAL MIDNIGHT" : "DAY";
    els.hudSky.className = "val " + (isNight ? "val-amethyst" : "");
  }
  audio.playToggleTime(isDay);
}

function requestWorldRegenerate(fromKey = false) {
  const { lo } = splitSeedU64(currentSeed);
  const res = JSON.parse(mbt.mc_reset_guard(performance.now(), Boolean(fromKey), lo, Math.random()));
  if (!res.confirmed) { showToast("Press R again within 2s to regenerate world", 2000); return false; }
  initWorld(res.nextSeed);
  if (playing || hasEnteredOnce) worldEnteredOrLoaded = true;
  showToast(`World regenerated (Seed ${currentSeed})`, 1600); return true;
}

function toggleBenchDrawer(force = null) {
  benchOpen = force !== null ? Boolean(force) : !benchOpen;
  els.benchDrawer.classList.toggle("collapsed", !benchOpen);
  els.btnBench.classList.toggle("active", benchOpen);
  if (benchOpen) { try { if (document.pointerLockElement === els.canvas) document.exitPointerLock?.(); } catch {} updateTelemetryPanel(true); }
}

function runMoonBitMicroBench(iterations = 12000, runs = 5) {
  const ray = [], step = [], mesh = []; let quads = 0;
  mbt.mc_bench_raycast(500); mbt.mc_bench_step(500); mbt.mc_bench_mesh(3, 3);
  for (let r = 0; r < runs; r++) {
    let t0 = performance.now(); mbt.mc_bench_raycast(iterations); ray.push(Math.max(0.01, performance.now() - t0));
    t0 = performance.now(); mbt.mc_bench_step(iterations); step.push(Math.max(0.01, performance.now() - t0));
    t0 = performance.now(); for (let k = 0; k < 3; k++) quads = mbt.mc_bench_mesh(3, 3); mesh.push(Math.max(0.01, (performance.now() - t0) / 3));
  }
  lastMicroBench = JSON.parse(mbt.mc_telemetry_microbench(iterations, JSON.stringify(ray), JSON.stringify(step), JSON.stringify(mesh), quads | 0, 0));
  els.microBenchOut.dataset.json = JSON.stringify(lastMicroBench);
  els.microBenchOut.replaceChildren();
  const appendLine = (prefix, bold, suffix, br = true) => {
    if (prefix) els.microBenchOut.appendChild(document.createTextNode(prefix));
    if (bold) { const stEl = document.createElement("strong"); stEl.textContent = bold; els.microBenchOut.appendChild(stEl); }
    if (suffix) els.microBenchOut.appendChild(document.createTextNode(suffix));
    if (br) els.microBenchOut.appendChild(document.createElement("br"));
  };
  appendLine(`Median of ${runs}\u00d7 (${iterations} iters):`, "", "");
  appendLine("Raycast: ", `${lastMicroBench.raycasts_per_sec.toLocaleString()}/s`, ` (${lastMicroBench.rayMs.toFixed(2)} ms)`);
  appendLine("Physics: ", `${lastMicroBench.steps_per_sec.toLocaleString()}/s`, ` (${lastMicroBench.stepMs.toFixed(2)} ms)`);
  appendLine("Mesh(3,3): ", `${lastMicroBench.chunks_per_sec} ch/s`, ` (${lastMicroBench.meshMs.toFixed(2)} ms · ${lastMicroBench.quads} quads)`, false);
  return lastMicroBench;
}

async function probeShippedWasmGcArtifact() {
  try {
    const r = await fetch("./selunecraft_wasm_gc.wasm", { method: "HEAD" });
    if (r.ok) {
      const len = Number(r.headers.get("content-length") || 0);
      runtimeSummary = len > 0 ? `JS ESM (Wasm-GC ${(len / 1024).toFixed(0)} KB)` : "JS ESM (+ Wasm-GC shipped)";
      if (els.bmRuntime) els.bmRuntime.textContent = runtimeSummary;
    }
  } catch {}
}

function drawSparkline(spark) {
  const c = els.sparkline;
  if (!c || !spark?.ready) return;
  const ctx = c.getContext("2d"), { width: w, height: h } = c;
  ctx.clearRect(0, 0, w, h);
  if (els.sparkScale) els.sparkScale.textContent = `scale: ${spark.scaleMs.toFixed(1)}ms`;
  ctx.strokeStyle = "rgba(102, 125, 158, 0.35)"; ctx.lineWidth = 1; ctx.setLineDash([4, 4]);
  ctx.beginPath(); ctx.moveTo(0, h * 0.5); ctx.lineTo(w, h * 0.5); ctx.stroke(); ctx.setLineDash([]);
  for (const [arr, col, lw] of [[spark.primary, "#38E8C6", 1.6], [spark.secondary, "#38BDF8", 1.25]]) {
    if (!arr || arr.length < 2) continue;
    ctx.strokeStyle = col; ctx.lineWidth = lw; ctx.beginPath();
    for (let i = 0; i < arr.length; i++) { const x = (i / (RING_SIZE - 1)) * w, y = h - arr[i] * (h - 6) - 3; if (i === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y); }
    ctx.stroke();
  }
}

function updateTelemetryPanel(force = false) {
  const now = performance.now();
  const raw = mbt.mc_telemetry_snapshot(now, Boolean(force), lastRenderStats.loadedChunks | 0, lastRenderStats.renderedQuads | 0, lastRenderStats.solidBlocks | 0);
  if (!raw) return;
  const snap = JSON.parse(raw);
  els.hudFps.textContent = snap.raf.fps > 0 ? String(snap.raf.fps) : "--";
  if (state) {
    const eyeSub = Boolean(state.eye_in_water ?? state.eyeInWater), isNight = state.tod >= 0.5;
    els.hudPos.textContent = `${state.x.toFixed(1)}, ${state.y.toFixed(1)}, ${state.z.toFixed(1)}`;
    els.hudChunks.textContent = `${lastRenderStats.loadedChunks} / ${TOTAL_CHUNKS}`;
    els.hudQuads.textContent = lastRenderStats.renderedQuads.toLocaleString();
    const modeName = state.mode === 1 || String(state.mode).toLowerCase() === "creative" ? "CREATIVE" : state.mode === 0 || String(state.mode).toLowerCase() === "survival" ? "SURVIVAL" : currentGameMode.toUpperCase();
    const moveTag = state.flying ? "FLY" : eyeSub ? "DIVE" : state.inWater ? "SWIM" : state.sprinting ? "SPRINT" : state.sneaking ? "SNEAK" : "WALK";
    els.hudMode.textContent = `${modeName} · ${moveTag}`;
    els.hudSky.textContent = isNight ? "ASTRAL MIDNIGHT" : "DAY";
    els.hudSky.className = "val " + (isNight ? "val-amethyst" : "");

    const phaseIdx = skyState?.lunar_phase ?? state.lunarPhase ?? 1;
    if (ui) {
      ui.renderLunarPhase(phaseIdx, skyState?.phase_name || LUNAR_PHASE_NAMES[((phaseIdx % 8) + 8) % 8]);
      ui.renderVitals({ health: state.health ?? 20, hunger: state.hunger ?? 20, oxygen: state.oxygen ?? 10, eyeInWater: eyeSub, mode: state.mode ?? currentGameMode });
      ui.updateMiningBar(miningState, state.breakStage || 0);
      ui.updateDeathScreen(Boolean(state.dead), state.deathCause || "");
      ui.renderHotbar(null, state.slot || 0, state.mode ?? currentGameMode);
      if (ui.activeScreen === "furnace") ui.refreshActiveScreen(true);
    }
    els.underwater.classList.toggle("hidden", !eyeSub);
    els.hurtVeil?.classList.toggle("hidden", now > hurtFlashUntil);
    els.crosshair.classList.toggle("targeting", Boolean(state.hit));
    Object.assign(els.canvas.dataset, {
      glassQuads: String(lastRenderStats.glassQuads || 0), cutoutQuads: String(lastRenderStats.cutoutQuads || 0),
      eyeInWater: String(eyeSub), eyeInWaterExported: String("eye_in_water" in state || "eyeInWater" in state),
      passCount: String(lastRenderStats.passCount || 9),
    });
    els.hudTarget.textContent = state.hit ? `Target: ${BLOCK_NAMES[state.hitBlock] || `Block#${state.hitBlock}`} (${state.bx}, ${state.by}, ${state.bz})` : "Target: Sky";
    els.hudCounts.textContent = `B:${state.broken} P:${state.placed}`;
    audio.updateAmbient({
      distToShrine: Math.hypot(state.x - SHRINE_X, state.y - SHRINE_Y, state.z - SHRINE_Z), isNight, tod: state.tod,
      eyeInWater: eyeSub, playerY: state.y, skyLight: state.y < 18 ? 4 : 15, biome: state.biome || "Moonmeadow",
      openScreen: ui?.activeScreen || state.openScreen || "", nearWorldEdge: state.x < 10 || state.x > 102 || state.z < 10 || state.z > 102,
      moonbitOstTrack: typeof state.ostTrack === "string" ? state.ostTrack : null, active: playing,
    });
    syncAudioButtonLabel(); syncOstPanel(); syncLookHint();
  }
  if (!benchOpen) return;
  if (els.bmRuntime) els.bmRuntime.textContent = runtimeSummary;
  els.bmFps.textContent = `${snap.raf.fps} / ${snap.raf.fps1Low}`;
  els.bmFrame.textContent = `${snap.cpu.p50.toFixed(2)} / ${snap.cpu.p95.toFixed(2)} / ${snap.cpu.p99.toFixed(2)} ms`;
  els.bmStep.textContent = `${snap.step.p50.toFixed(2)} / ${snap.step.p95.toFixed(2)} ms`;
  els.bmMesh.textContent = `${snap.meshMbt.avg.toFixed(2)} / ${snap.meshParse.avg.toFixed(2)} ms`;
  els.bmChunks.textContent = `${lastRenderStats.loadedChunks} / ${TOTAL_CHUNKS}`;
  els.bmTris.textContent = `${lastRenderStats.renderedTris.toLocaleString()} / ${lastRenderStats.renderedQuads.toLocaleString()}`;
  els.bmCull.textContent = `${snap.cullPct.toFixed(2)}%`;
  els.bmDraws.textContent = String(lastRenderStats.drawCalls);
  if (els.bmAudio) { const ad = audio.getDebugInfo(); els.bmAudio.textContent = `${ad.loadedCues} / ${ad.totalCues} (${ad.contextState})`; }
  els.bmHeap.textContent = performance?.memory?.usedJSHeapSize ? `${(performance.memory.usedJSHeapSize / (1024 * 1024)).toFixed(1)} MB` : "N/A";
  drawSparkline(snap.spark);
}

function requestCanvasPointerLock() {
  if (!els.canvas?.requestPointerLock) return;
  const fallback = () => {
    try {
      const p2 = els.canvas.requestPointerLock();
      if (p2 && typeof p2.catch === "function") p2.catch(() => syncLookHint());
    } catch { syncLookHint(); }
  };
  try {
    const p = els.canvas.requestPointerLock({ unadjustedMovement: true });
    if (p && typeof p.catch === "function") {
      p.catch((err) => {
        if (err?.name === "NotSupportedError" || err?.name === "TypeError") fallback();
        else syncLookHint();
      });
    }
  } catch {
    fallback();
  }
}

function enterWorld(shouldRequestLock = true, opts = null) {
  if (!initialized) return;
  const passiveAutostart = Boolean(opts?.passiveAutostart);
  const skipSeedRegen = Boolean(opts?.skipSeedRegen) || loadedFromSave;
  if (!hasEnteredOnce && !skipSeedRegen && els.seedInput) {
    const reqStr = normalizeSeedString(els.seedInput.value, "");
    if (reqStr && reqStr !== currentSeed) initWorld(reqStr);
  }
  playing = hasEnteredOnce = true;
  if (!passiveAutostart) worldEnteredOrLoaded = true;
  els.overlay.classList.add("hidden");
  audio.startPlaying(state?.tod ?? 0.25, !passiveAutostart, typeof state?.ostTrack === "string" ? state.ostTrack : "");
  syncAudioButtonLabel(); syncOstPanel(); syncLookHint();
  if (shouldRequestLock) {
    try { els.canvas?.focus?.({ preventScroll: true }); } catch {}
    if (document.pointerLockElement !== els.canvas) requestCanvasPointerLock();
  }
}

function showPauseOverlay(asTitle = false) {
  playing = false; setBreakHeld(false); keys.clear();
  if (asTitle) { hasEnteredOnce = false; worldEnteredOrLoaded = false; loadedFromSave = false; }
  if (els.overlayHeading) els.overlayHeading.textContent = hasEnteredOnce ? "PAUSED" : "SELÛNECRAFT v2";
  if (els.btnPlay && initialized) els.btnPlay.textContent = hasEnteredOnce ? "Resume World" : "Enter World";
  els.worldCreatePanel?.classList.toggle("hidden", hasEnteredOnce);
  els.btnQuitTitle?.classList.toggle("hidden", !hasEnteredOnce);
  syncResumeSaveButton(); els.overlay.classList.remove("hidden"); syncLookHint();
}

function bindEvents() {
  const onClick = (el, fn, stop = false) => el?.addEventListener("click", (e) => { if (stop) e.stopPropagation(); fn(e); });
  onClick(els.btnPlay, () => enterWorld(true));
  // Preserve trusted user gesture for AudioContext unlock AND pointer lock BEFORE awaiting IndexedDB (`SCJ-010`)
  onClick(els.btnResumeSave, () => {
    unlockAudioForGesture();
    try { els.canvas?.focus?.({ preventScroll: true }); } catch {}
    window.__SC_RESUME_GESTURE_LOCK_REQUESTED__ = true;
    requestCanvasPointerLock();
    mbtHost()?.resumeActiveWorldAsync?.();
  });
  onClick(els.btnSaveWorld, () => { unlockAudioForGesture(); mbtHost()?.saveWorldAsync?.("manual"); });
  onClick(els.btnExportSave, () => { audio.playUiClick(); mbtHost()?.exportWorldAsync?.("in_memory"); });
  onClick(els.btnImportSave, () => {
    audio.playUiClick();
    if (els.importSaveFile) els.importSaveFile.accept = ".slnbk,.json,.selunecraft.json";
    els.importSaveFile?.click();
  });
  onClick(els.btnQuitTitle, () => { audio.playUiClick(); mbtHost()?.requestQuitAsync?.(); });
  onClick(els.btnInv, () => { if (ui?.activeScreen) ui.closeScreen(); else if (!isMenuModalOpen()) { setBreakHeld(false); ui?.openScreen("inventory"); } }, true);
  onClick(els.btnBench, () => toggleBenchDrawer(), true);
  const focusCanvasAndLock = (btn) => {
    btn?.blur?.();
    if (playing && !ui?.isModalOpen()) {
      try { els.canvas?.focus?.({ preventScroll: true }); } catch {}
      if (document.pointerLockElement !== els.canvas) requestCanvasPointerLock();
    }
  };
  onClick(els.btnTime, (e) => { toggleDayNight(); focusCanvasAndLock(e.currentTarget); }, true);
  onClick(els.btnFly, (e) => {
    markUserSessionActive();
    if (currentGameMode === "survival") showToast("Flight is Creative-only (SC2-001)", 1600);
    else pendingToggleFly = true;
    focusCanvasAndLock(e.currentTarget);
  }, true);
  onClick(els.btnSeed, (e) => { requestWorldRegenerate(false); e.currentTarget?.blur?.(); }, true);
  onClick(els.btnMicroBench, () => runMoonBitMicroBench(12000, 5), true);
  onClick(els.btnEnableMusic, (e) => {
    const alreadyAudible = audio.isMusicAudible();
    e.currentTarget?.blur?.();
    forceEnableMusicAction({ preferDirect: alreadyAudible && !audio.ostDirectMode, lockPointer: true });
  }, true);
  onClick(els.btnMute, (e) => { toggleAudioMute(); focusCanvasAndLock(e.currentTarget); }, true);
  onClick(els.btnAudioDefaults, () => restoreAudioDefaults(), true);
  onClick(els.ostEnableBtn, () => {
    const alreadyAudible = audio.isMusicAudible();
    forceEnableMusicAction({ preferDirect: alreadyAudible && !audio.ostDirectMode, lockPointer: false });
  });
  onClick(els.ostModeBtn, () => { audio.unlock(true); audio.playUiClick(); audio.setOstMode(audio.getOstInfo().mode === "adaptive" ? "album" : "adaptive"); syncOstPanel(); });
  onClick(els.ostPrevBtn, () => { audio.unlock(true); audio.playUiClick(); audio.stepOstTrack(-1, { preview: !playing }); syncOstPanel(); });
  onClick(els.ostNextBtn, () => { audio.unlock(true); audio.playUiClick(); audio.stepOstTrack(1, { preview: !playing }); syncOstPanel(); });
  els.ostTrackSelect?.addEventListener("change", () => { audio.unlock(true); audio.playUiClick(); audio.selectOstTrack(els.ostTrackSelect.value, { preview: !playing }); syncOstPanel(); });
  els.importSaveFile?.addEventListener("change", async (e) => {
    const file = e.target.files?.[0]; if (!file) return;
    try {
      const buf = new Uint8Array(await file.arrayBuffer());
      const raw = await mbtHost()?.importWorldBackupAsync?.(buf, JSON.stringify({ loadAfter: true }));
      const res = safeJson(raw, null);
      if (res?.ok) enterWorld(false, { skipSeedRegen: true });
      else if (!res) showToast("Failed to import save file", 2600, "error");
    } catch { showToast("Failed to read save file", 2200, "error"); } finally { e.target.value = ""; }
  });

  document.querySelectorAll("[data-seed-preset]").forEach((b) => b.addEventListener("click", () => { audio.playUiClick(); const v = b.getAttribute("data-seed-preset"); initWorld(v === "random" ? String(Math.floor(Math.random() * 900000) + 1000) : v || "42"); }));
  document.querySelectorAll("[data-game-mode]").forEach((b) => b.addEventListener("click", () => { audio.playUiClick(); const n = b.getAttribute("data-game-mode") === "creative" ? "creative" : "survival"; if (n !== currentGameMode) { currentGameMode = n; initWorld(currentSeed); } }));
  document.querySelectorAll("[data-difficulty]").forEach((b) => b.addEventListener("click", () => { audio.playUiClick(); const n = b.getAttribute("data-difficulty") === "astral" ? "astral" : "moonmeadow"; if (n !== currentDifficulty) { currentDifficulty = n; initWorld(currentSeed); } }));

  for (const [el, key] of [[els.optSensitivity, "sensitivity"], [els.optFov, "fov"], [els.optRenderDist, "renderDistance"], [els.optVolMaster, "volMaster"], [els.optVolMusic, "volMusic"], [els.optVolAmbience, "volAmbience"], [els.optVolSfx, "volSfx"]]) {
    el?.addEventListener("input", () => { settings[key] = Number(el.value); persistSettings(settings); syncSettingsControls(); applySettingsToEngine(); syncAudioButtonLabel(); mbtHost()?.syncMenuSettings?.(JSON.stringify(settings)); });
  }
  els.optInvertY?.addEventListener("change", () => { settings.invertY = Boolean(els.optInvertY.checked); persistSettings(settings); mbtHost()?.syncMenuSettings?.(JSON.stringify(settings)); });

  const unlockGesture = (e) => {
    if (e.repeat || e.target?.closest?.("#audio-unlock-banner, #btn-enable-music, #ost-enable-btn")) return;
    if (!audio.muted && !audio.isAudioRunning()) {
      if (playing) audio.startPlaying(state?.tod ?? 0.25, true, typeof state?.ostTrack === "string" ? state.ostTrack : "");
      else audio.unlock(true);
      syncAudioButtonLabel();
    }
  };
  onClick(els.audioUnlockBanner, (e) => {
    e.currentTarget?.blur?.();
    forceEnableMusicAction({ preferDirect: false, lockPointer: true });
  }, true);
  for (const ev of ["pointerdown", "pointerup", "keydown", "touchend"]) window.addEventListener(ev, unlockGesture, { capture: true, passive: true });

  document.addEventListener("pointerlockchange", () => {
    const locked = document.pointerLockElement === els.canvas;
    mbt.mc_cam_pointer_lock(locked, performance.now());
    if (locked) { dragging = dragWasUnlocked = false; dragButton = -1; } else setBreakHeld(false);
    syncLookHint();
  });
  document.addEventListener("pointerlockerror", () => syncLookHint());
  document.addEventListener("visibilitychange", () => { if (document.visibilityState === "hidden") clearHeldKeys(); });
  window.addEventListener("pagehide", () => { clearHeldKeys(); });
  window.addEventListener("blur", () => { clearHeldKeys(); });

  els.canvas.addEventListener("contextmenu", (e) => e.preventDefault());
  els.canvas.addEventListener("mousedown", (e) => {
    if (!playing || ui?.isModalOpen()) return;
    markUserSessionActive();
    audio.unlock(true);
    try { els.canvas.focus({ preventScroll: true }); } catch {}
    if (document.pointerLockElement === els.canvas) { if (e.button === 0) doLeftClickDown(); else if (e.button === 2) doUseOrPlace(); }
    else if (e.button === 0 || e.button === 2) { dragging = dragWasUnlocked = true; dragButton = e.button; dragTotalDist = 0; lastDragX = e.clientX; lastDragY = e.clientY; if (e.button === 0) requestCanvasPointerLock(); }
  });
  window.addEventListener("mouseup", (e) => {
    if (e.button === 0) setBreakHeld(false);
    else if (e.button === 2 && playing && dragging && dragButton === 2 && dragWasUnlocked && dragTotalDist < 6 && document.pointerLockElement !== els.canvas && !ui?.isModalOpen()) doUseOrPlace();
    if (e.button === dragButton || e.button === 0) { dragging = dragWasUnlocked = false; dragButton = -1; }
  });
  window.addEventListener("mousemove", (e) => {
    if (!playing || ui?.isModalOpen()) return;
    if (document.pointerLockElement === els.canvas) mbt.mc_cam_mouse_delta(e.movementX || 0, e.movementY || 0, true, performance.now(), settings.sensitivity, Boolean(settings.invertY));
    else if (dragging) {
      const dx = e.clientX - lastDragX, dy = e.clientY - lastDragY;
      lastDragX = e.clientX; lastDragY = e.clientY; dragTotalDist += Math.hypot(dx, dy);
      if (dragTotalDist >= 4) mbt.mc_cam_mouse_delta(dx, dy, false, performance.now(), settings.sensitivity, Boolean(settings.invertY));
    }
  });
  window.addEventListener("wheel", (e) => { if (playing && state && !ui?.isModalOpen()) selectSlot((state.slot || 0) + (e.deltaY > 0 ? 1 : -1)); });
  const GAMEPLAY_SAVE_KEYS = new Set([
    "KeyW", "KeyA", "KeyS", "KeyD", "ArrowUp", "ArrowDown", "ArrowLeft", "ArrowRight",
    "Space", "KeyP", "KeyI", "KeyJ", "KeyK", "KeyL", "KeyT", "KeyF", "KeyQ", "KeyR",
    "Digit1", "Digit2", "Digit3", "Digit4", "Digit5", "Digit6", "Digit7", "Digit8", "Digit9",
  ]);
  window.addEventListener("keydown", (e) => {
    if (isMenuModalOpen()) return;
    if (document.activeElement === els.seedInput) { if (e.key === "Enter") enterWorld(true); return; }
    if (isEditableElement(document.activeElement)) return;
    const code = e.code;
    if (code === "KeyB" && !ui?.isModalOpen()) { e.preventDefault(); if (!e.repeat) toggleBenchDrawer(); return; }
    if (code === "Escape") { if (e.repeat) return; if (ui?.activeScreen) ui.closeScreen(); return; }
    if (code === "KeyE" && (playing || ui?.activeScreen)) { e.preventDefault(); if (e.repeat) return; if (ui?.activeScreen) ui.closeScreen(); else if (!ui?.deathShown) { setBreakHeld(false); ui?.openScreen("inventory"); } return; }
    if (!playing || ui?.isModalOpen()) return;
    const hasBrowserMod = Boolean(e.ctrlKey || e.metaKey || e.altKey);
    if (e.metaKey || e.altKey) return;
    if (e.ctrlKey && (code === "KeyR" || code === "KeyT" || code === "KeyF" || code === "KeyM" || code.startsWith("Digit"))) return;
    if (!hasBrowserMod && GAMEPLAY_SAVE_KEYS.has(code)) {
      markUserSessionActive();
      if (document.activeElement && document.activeElement !== els.canvas && document.activeElement.tagName === "BUTTON") {
        try { document.activeElement.blur(); } catch {}
      }
    }
    if (code === "KeyT") { e.preventDefault(); if (!e.repeat) toggleDayNight(); return; }
    keys.add(code);
    if (e.repeat) return;
    if (code === "KeyF") { if (currentGameMode === "survival") showToast("Flight is disabled in Survival mode", 1500); else pendingToggleFly = true; }
    else if (code === "KeyP" && !hasBrowserMod) { e.preventDefault(); doUseOrPlace(); }
    else if (code === "KeyQ") { e.preventDefault(); if (mbt.mc_drop_selected(Boolean(e.ctrlKey)) > 0) { markUserSessionActive(); audio.playUiClick(); ui?.fetchInventory(); ui?.renderHotbar(null, state?.slot || 0, currentGameMode); } }
    else if (code === "KeyR") requestWorldRegenerate(true);
    else if (code === "KeyU" && !hasBrowserMod) {
      e.preventDefault();
      forceEnableMusicAction({ preferDirect: audio.isMusicAudible() && !audio.ostDirectMode, lockPointer: false });
    }
    else if (code === "KeyM") { e.preventDefault(); toggleAudioMute(); }
    else if (code.startsWith("Digit")) { const n = Number(code.slice(5)); if (n >= 1 && n <= 9) selectSlot(n - 1); }
  });
  window.addEventListener("keyup", (e) => keys.delete(e.code));
}

function stepSimulation(dtSec) {
  let fwd = 0, strafe = 0, vert = 0, jump = false, extra = 0;
  const simActive = playing && !isMenuModalOpen();
  const isFlying = Boolean(state?.flying), canMove = simActive && !ui?.isModalOpen();
  if (canMove) {
    if (keys.has("KeyW") || keys.has("ArrowUp")) fwd += 1;
    if (keys.has("KeyS") || keys.has("ArrowDown")) fwd -= 1;
    if (keys.has("KeyD") || keys.has("ArrowRight")) strafe += 1;
    if (keys.has("KeyA") || keys.has("ArrowLeft")) strafe -= 1;
    if (keys.has("Space")) { vert += 1; jump = true; }
    if (keys.has("ShiftLeft") || keys.has("ShiftRight")) { if (isFlying) vert -= 1; else extra |= INPUT_SNEAK; }
    if (keys.has("KeyC") && !isFlying) extra |= INPUT_SNEAK;
    if ((keys.has("ControlLeft") || keys.has("ControlRight")) && !isFlying) extra |= INPUT_SPRINT;
    // Smooth held keyboard-look fallback (I/J/K/L) so players can look while holding W
    // even on laptops where OS palm rejection suppresses touchpad motion while typing.
    const keyYaw = (keys.has("KeyL") ? 1 : 0) - (keys.has("KeyJ") ? 1 : 0);
    const keyPitch = (keys.has("KeyK") ? 1 : 0) - (keys.has("KeyI") ? 1 : 0);
    if (keyYaw !== 0 || keyPitch !== 0) {
      mbt.mc_cam_mouse_delta(keyYaw * dtSec * 840.0, keyPitch * dtSec * 660.0, false, performance.now(), settings.sensitivity, Boolean(settings.invertY));
    }
  }
  const invDt = dtSec > 0.0001 ? 1 / dtSec : 60, prevHoriz = state ? Math.hypot(state.x - prevX, state.z - prevZ) : 0, prevVy = state ? (state.y - prevY) * invDt : 0;
  const sprintingNow = canMove && !isFlying && Boolean(state?.sprinting || (extra & INPUT_SPRINT)) && prevHoriz * invDt > 1.0;
  camMotion = mbt.mc_cam_step(dtSec, canMove, Boolean(state?.onGround ?? true), isFlying, Boolean(state?.inWater), sprintingNow, prevHoriz * invDt, prevVy, settings.fov);
  const yaw = mbt.mc_cam_yaw(), pitch = mbt.mc_cam_pitch(), toggleFly = pendingToggleFly;
  pendingToggleFly = false;

  const t0 = performance.now();
  const raw = mbt.mc_step(simActive ? dtSec : 0.0, fwd, strafe, vert, yaw, pitch, jump, toggleFly, simActive ? TIME_SPEED : -1.0, extra);
  mbt.mc_telemetry_push(2, performance.now() - t0);
  state = JSON.parse(raw);

  skyState = safeJson(mbt.mc_sky(), skyState);
  miningState = safeJson(mbt.mc_mining_progress(), null);
  if (miningState?.active && miningState.stage > lastBreakStage) {
    lastBreakStage = miningState.stage; animateAction("mine");
    audio.playBreak(state?.hitBlock || 3, state?.hit ? { x: state.bx + 0.5, y: state.by + 0.5, z: state.bz + 0.5 } : null, { gain: 0.42, playbackRate: 0.88 + miningState.stage * 0.09 });
  } else if (!miningState?.active) lastBreakStage = 0;

  audio.consumeEvents(mbt.mc_audio_events());
  if (typeof state.broken === "number" && state.broken > prevBrokenCount) {
    prevBrokenCount = state.broken; animateAction("mine");
    if (renderer && state.hit) renderer.spawnBreakParticles(state.bx, state.by, state.bz, state.hitBlock || 3);
  }
  if (typeof state.health === "number") { if (state.health < prevHealth) hurtFlashUntil = performance.now() + 260; prevHealth = state.health; }
  if (typeof state.hudMessageSeq === "number" && state.hudMessageSeq > lastHudMessageSeq) {
    lastHudMessageSeq = state.hudMessageSeq;
    if (state.hudMessage) showToast(state.hudMessage, 2400, "info", `hud-msg-${state.hudMessageSeq}`);
  }

  audio.updateListener(state.x, state.eyeY, state.z, yaw, pitch);
  const horizStep = Math.hypot(state.x - prevX, state.z - prevZ), estVy = (state.y - prevY) * invDt;
  if (!prevOnGround && state.onGround && !state.flying && !state.inWater && estVy < -2.2) audio.playLand(Math.abs(estVy));
  if (swingTimer > 0) swingTimer = Math.max(0, swingTimer - dtSec * 4.8);
  if (slotPopTimer > 0) slotPopTimer = Math.max(0, slotPopTimer - dtSec * 6.0);
  audio.updateFootsteps(horizStep, { inWater: Boolean(state.inWater), onGround: Boolean(state.onGround), flying: Boolean(state.flying), groundBlockId: typeof state.groundBlock === "number" && state.groundBlock > 0 ? state.groundBlock : 1, active: canMove });

  prevX = state.x; prevY = state.y; prevZ = state.z; prevOnGround = Boolean(state.onGround); prevInWater = Boolean(state.inWater);
}

function syncJourney() {
  if (!els.journey) return;
  const quest = state?.progression;
  for (const instruction of journeyInstructions) {
    const relevant = quest?.stage === instruction.dataset.journeyStage;
    instruction.classList.toggle("hidden", !relevant);
    if (relevant && instruction.textContent !== quest.hint) instruction.textContent = quest.hint;
  }
  const visible = Boolean(playing && quest && !ui?.isModalOpen());
  els.journey.classList.toggle("hidden", !visible);
  if (!visible) return;

  if (els.journeyTitle.textContent !== quest.title) els.journeyTitle.textContent = quest.title;
  if (els.journeyHint.textContent !== quest.hint) els.journeyHint.textContent = quest.hint;
  const hasTarget = Number.isFinite(quest.x) && Number.isFinite(quest.z) && Number.isFinite(quest.distance);
  const distance = hasTarget ? `${Math.round(quest.distance)} m` : "";
  if (els.journeyDistance.textContent !== distance) els.journeyDistance.textContent = distance;
  const bearing = hasTarget ? Math.atan2(state.x - quest.x, quest.z - state.z) + mbt.mc_cam_yaw() : 0;
  els.journey.classList.toggle("has-destination", hasTarget);
  els.journey.style.setProperty("--destination-bearing", `${bearing}rad`);
}

function tick(now) {
  const cpuStart = performance.now(), wallMs = Math.max(0.1, now - lastFrameTs);
  lastFrameTs = now;
  mbt.mc_telemetry_push(0, wallMs);
  const dtSec = Math.min(0.05, wallMs / 1000);
  stepSimulation(dtSec);
  streamDirtyChunks(lastRenderStats.loadedChunks < TOTAL_CHUNKS ? 8 : 4);
  if (renderer && state) {
    renderer.stepParticles(dtSec);
    lastRenderStats = renderer.render(state, now * 0.001, {
      yaw: mbt.mc_cam_yaw(), pitch: mbt.mc_cam_pitch(), fovDeg: camMotion[0], bobX: camMotion[1], bobY: camMotion[2], landingDip: camMotion[3],
      heldBlockId: getSelectedBlockId(), actionKind, swingProgress: swingTimer > 0 ? 1 - swingTimer : 0, slotPop: slotPopTimer, sky: skyState, mining: miningState,
    });
  }
  mbt.mc_telemetry_push(1, Math.max(0.05, performance.now() - cpuStart));
  syncJourney();
  updateTelemetryPanel(false);
  requestAnimationFrame(tick);
}

function bootstrap() {
  if (els.btnPlay) { els.btnPlay.disabled = true; els.btnPlay.setAttribute("aria-disabled", "true"); els.btnPlay.textContent = "Loading…"; }
  try {
    const rawSearch = typeof window !== "undefined" ? window.location.search : "";
    const launch = JSON.parse(mbt.mc_parse_launch(rawSearch));
    const initialSeed = extractRawQuerySeed(rawSearch) || String(launch.seed ?? "42");
    currentGameMode = launch.gameMode; currentDifficulty = launch.difficulty;
    renderer = new VoxelRenderer(els.canvas, () => {
      if (!initialized) return;
      mbt.mc_mark_all_chunks_dirty();
      streamDirtyChunks(TOTAL_CHUNKS);
    });
    syncSettingsControls(); applySettingsToEngine();
    ui = new GameUI({
      mbt, audio, atlasPixels: renderer.atlasPixels,
      onSelectSlot: (slot) => selectSlot(slot),
      onCloseScreen: () => { if (playing) requestCanvasPointerLock(); },
      onRespawn: () => {
        state = JSON.parse(mbt.mc_respawn());
        mbt.mc_cam_set_angles(state.yaw ?? 0.0, state.pitch ?? -0.15);
        prevHealth = state.health ?? 20; ui.updateDeathScreen(false);
        showToast("Respawned at the Moonstone Shrine", 1800);
      },
      onToast: showToast,
    });
    bindEvents(); initWorld(initialSeed, launch); probeShippedWasmGcArtifact(); syncResumeSaveButton();
    initialized = true;
    if (els.btnPlay) { els.btnPlay.disabled = false; els.btnPlay.removeAttribute("aria-disabled"); els.btnPlay.textContent = "Enter World"; }
    els.errorRecovery?.classList.add("hidden");
    els.statusBanner.textContent = "Ready · 602,112 voxels · 9-Pass WebGL2 · 23-Cue Studio Audio";
    if (launch.openBench) toggleBenchDrawer(true);
    if (launch.autostart) enterWorld(false, { passiveAutostart: true });

    window.__SELUNECRAFT__ = {
      ready: true, version: "2.0",
      getState: () => state, getSky: () => skyState, getRenderStats: () => lastRenderStats, getLastMicroBench: () => lastMicroBench,
      getCamera: () => ({ yaw: mbt.mc_cam_yaw(), pitch: mbt.mc_cam_pitch(), targetYaw: mbt.mc_cam_target_yaw(), targetPitch: mbt.mc_cam_target_pitch() }),
      getAudioDebug: () => audio.getDebugInfo(), getOstInfo: () => audio.getOstInfo(),
      setOstMode: (mode) => { const r = audio.setOstMode(mode); syncOstPanel(); return r; },
      selectOstTrack: (idOrIdx, opts) => { const r = audio.selectOstTrack(idOrIdx, opts); syncOstPanel(); return r; },
      initAudioGraph: () => audio.initGraph(), toggleBench: toggleBenchDrawer, toggleTime: toggleDayNight,
      runMicroBench: runMoonBitMicroBench, breakBlock: doBreak, placeBlock: doPlace,
      openScreen: (name, pos) => ui.openScreen(name, pos), closeScreen: () => ui.closeScreen(),
      saveWorld: () => mbtHost()?.saveWorldAsync?.("force"),
      buildSavePayload, loadWorldFromJson, syncLoadedWorld, unlockAudioForGesture, forceEnableMusic: forceEnableMusicAction, clearHeldKeys,
      syncResumeButton: syncResumeSaveButton,
      isPlaying: () => playing && !isMenuModalOpen(),
      isContainerOpen: () => Boolean(ui?.activeScreen),
      requestPointerLock: requestCanvasPointerLock,
      getWorldEnteredOrLoaded: () => worldEnteredOrLoaded,
      setSessionActive: (v) => { worldEnteredOrLoaded = Boolean(v); },
      getSettings: () => ({ ...settings }),
      applyHostSettings: (rawJson) => {
        const clamped = safeJson(mbt.mc_clamp_settings(typeof rawJson === "string" ? rawJson : JSON.stringify(rawJson || {})), null);
        if (!clamped) return { ...settings };
        Object.assign(settings, clamped);
        try { window.localStorage.setItem(SETTINGS_STORAGE_KEY, JSON.stringify(settings)); } catch {}
        syncSettingsControls();
        applySettingsToEngine();
        syncAudioButtonLabel();
        return { ...settings };
      },
      streamAll: () => streamDirtyChunks(64), enterWorld, showPauseOverlay,
    };
    mbtHost()?.syncMenuSettings?.(JSON.stringify(settings));
    mbtHost()?.syncInitialHost?.();
    lastFrameTs = performance.now();
    requestAnimationFrame(tick);
  } catch (err) {
    initialized = false;
    if (els.btnPlay) { els.btnPlay.disabled = true; els.btnPlay.setAttribute("aria-disabled", "true"); els.btnPlay.textContent = "Unavailable"; }
    if (els.statusBanner) { els.statusBanner.setAttribute("role", "alert"); els.statusBanner.textContent = `Init error: ${err?.message || String(err)}`; }
    els.errorRecovery?.classList.remove("hidden");
    console.error("SelûneCraft bootstrap error:", err);
  }
}

bootstrap();
