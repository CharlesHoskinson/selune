/**
 * SelûneCraft v2 — Thin Browser Host Entry Point (`web/main.js`)
 * Coordinates rAF, Wayland-safe Pointer Lock & zombie recovery, coalesced pointer
 * look & unlocked drag/tap/hold input, I/J/K/L keyboard look, listener-before-effects
 * audio ordering, dirty-guarded HUD writes, parent launcher exit handshake,
 * `window.__SELUNECRAFT__`, and `window.__selunecraftInputDebug`.
 */

import * as mbt from "./selunecraft_mbt.mjs";
import { BLOCK_NAMES, HOTBAR_ITEMS } from "./atlas.js";
import { SoundMixer } from "./audio.js";
import { VoxelRenderer, LUNAR_PHASE_NAMES } from "./webgl.js";
import { GameUI } from "./ui.js";
import { OpfsRegionStore, isOpfsAvailable, createMemoryRegionRoot } from "./opfs_regions.js";
import { GenWorkerClient } from "./gen_worker.js";

const TOTAL_CHUNKS = 49, WORLD_CHUNKS_X = 7, RING_SIZE = 120, TIME_SPEED = 1.0 / 1200.0;
const SHRINE_X = 56.5, SHRINE_Y = 20.0, SHRINE_Z = 56.5;

// Live v3 streaming / OPFS / Worker / instancing host state (graceful fallback in headless hosts)
let v3RegionStore = null;
let v3GenClient = null;
let v3WorldEpoch = 0;
let v3ActiveWorldId = "default";
let v3AdapterReadyPromise = Promise.resolve(null);
const v3InFlightGenKeys = new Set();
const v3CompletedQueue = [];
const v3OpfsEditRevs = new Map();
const v3PendingOpfsSaves = new Set();
const v3OpfsHydratedKeys = new Set();
const v3OpfsRetryTimers = new Map();
const v3OpfsRetryCounts = new Map();
let v3InstancedBatches = [];
const _renderOpts = {
  yaw: 0,
  pitch: 0,
  fovDeg: 70,
  bobX: 0,
  bobY: 0,
  landingDip: 0,
  heldBlockId: 0,
  actionKind: "mine",
  swingProgress: 0,
  slotPop: 0,
  sky: null,
  mining: null,
  instancedBatches: v3InstancedBatches,
};

function initV3StreamingAdapters(worldId, seedStr = null) {
  const wid = String(worldId || "default");
  const myEpoch = ++v3WorldEpoch;
  v3ActiveWorldId = wid;
  // Synchronously fence off previous world's store & worker before async rebind (RC4-H1)
  v3RegionStore = null;
  v3InFlightGenKeys.clear();
  v3CompletedQueue.length = 0;
  v3OpfsEditRevs.clear();
  v3PendingOpfsSaves.clear();
  v3OpfsHydratedKeys.clear();
  for (const tid of v3OpfsRetryTimers.values()) clearTimeout(tid);
  v3OpfsRetryTimers.clear();
  v3OpfsRetryCounts.clear();
  if (v3GenClient && typeof v3GenClient.terminate === "function") {
    try { v3GenClient.terminate(); } catch { /* ignore */ }
  }
  v3GenClient = null;
  renderer?.clearPackedSubchunks?.();

  try {
    if (typeof Worker === "function") {
      const seedParts = splitSeedU64(seedStr ?? state?.seed ?? currentSeed ?? "42");
      v3GenClient = new GenWorkerClient({
        workerUrl: new URL("./gen_worker.js?v=20261205rc10b", import.meta.url),
        worldId: wid,
        seedLo: seedParts.lo,
        seedHi: seedParts.hi,
      });
    }
  } catch {
    v3GenClient = null;
  }

  const readyP = (async () => {
    let opened = null;
    try {
      const root = isOpfsAvailable() ? await navigator.storage.getDirectory() : createMemoryRegionRoot();
      if (myEpoch !== v3WorldEpoch) return null;
      opened = await OpfsRegionStore.open(wid, { rootHandle: root });
    } catch {
      if (myEpoch !== v3WorldEpoch) return null;
      try {
        opened = await OpfsRegionStore.open(wid, { rootHandle: createMemoryRegionRoot() });
      } catch {
        opened = null;
      }
    }
    if (myEpoch !== v3WorldEpoch) return null;
    v3RegionStore = opened;
    if (opened && v3PendingOpfsSaves.size > 0) {
      flushPendingV3OpfsSaves();
    }
    return opened;
  })();
  v3AdapterReadyPromise = readyP;
  return readyP;
}

function drainV3EvictedVaos() {
  if (!renderer || typeof mbt.mc_v3_drain_evicted_coords !== "function") return 0;
  const evicted = safeJson(mbt.mc_v3_drain_evicted_coords(), []);
  if (!Array.isArray(evicted) || evicted.length === 0) return 0;
  let removed = 0;
  for (let i = 0; i < evicted.length; i++) {
    const pair = evicted[i];
    if (Array.isArray(pair) && pair.length >= 2) {
      removed += renderer.removePackedSubchunk(pair[0] | 0, pair[1] | 0);
    }
  }
  return removed;
}

function reuploadAllV3ResidentChunks() {
  if (!renderer?.usePackedVertices || typeof mbt.mc_v3_resident_chunk_coords !== "function") return 0;
  const coords = safeJson(mbt.mc_v3_resident_chunk_coords(), []);
  if (!Array.isArray(coords) || coords.length === 0) return 0;
  let totalBytes = 0;
  for (let i = 0; i < coords.length; i++) {
    const pair = coords[i];
    if (Array.isArray(pair) && pair.length >= 2) {
      totalBytes += uploadV3PackedChunk(pair[0] | 0, pair[1] | 0);
    }
  }
  return totalBytes;
}

function flushPendingV3OpfsSaves() {
  if (!v3RegionStore || v3RegionStore.worldId !== v3ActiveWorldId) return;
  const keys = Array.from(v3PendingOpfsSaves);
  for (let i = 0; i < keys.length; i++) {
    const parts = keys[i].split(",");
    if (parts.length === 2) {
      persistEditedV3ChunkToOpfs(Number(parts[0]) | 0, Number(parts[1]) | 0);
    }
  }
}

function scheduleV3OpfsRetry(cx, cz, key, myEpoch, myWorldId) {
  const prevCount = v3OpfsRetryCounts.get(key) ?? 0;
  if (prevCount >= 3) {
    v3OpfsRetryCounts.delete(key);
    showToast("Warning: failed to persist v3 chunk edits to storage", 3200, "warn", "v3-opfs-write-fail");
    return;
  }
  const nextCount = prevCount + 1;
  v3OpfsRetryCounts.set(key, nextCount);
  if (v3OpfsRetryTimers.has(key)) return;
  const delayMs = nextCount === 1 ? 500 : (nextCount === 2 ? 1500 : 3000);
  const tid = setTimeout(() => {
    v3OpfsRetryTimers.delete(key);
    if (myEpoch !== v3WorldEpoch || myWorldId !== v3ActiveWorldId) return;
    if (v3PendingOpfsSaves.has(key)) {
      persistEditedV3ChunkToOpfs(cx, cz);
    }
  }, delayMs);
  v3OpfsRetryTimers.set(key, tid);
}

function persistEditedV3ChunkToOpfs(cx, cz) {
  const icx = cx | 0, icz = cz | 0;
  if (typeof mbt.mc_v3_chunk_canonical_bytes !== "function") return;
  const key = `${icx},${icz}`;
  v3PendingOpfsSaves.add(key);
  if (!v3RegionStore || v3RegionStore.worldId !== v3ActiveWorldId) return;
  const myEpoch = v3WorldEpoch;
  const myWorldId = v3ActiveWorldId;
  const store = v3RegionStore;
  void (async () => {
    for (let attempt = 0; attempt < 4; attempt++) {
      if (myEpoch !== v3WorldEpoch || myWorldId !== v3ActiveWorldId) return;
      const nextRev = (v3OpfsEditRevs.get(key) ?? 0n) + 1n;
      v3OpfsEditRevs.set(key, nextRev);
      const raw = mbt.mc_v3_chunk_canonical_bytes(icx, icz);
      const bytes = raw instanceof Uint8Array ? raw : new Uint8Array(raw);
      if (bytes.byteLength === 0) return;
      let res = null;
      try {
        res = await store.writeChunk(icx, icz, nextRev, bytes);
      } catch {
        if (myEpoch !== v3WorldEpoch || myWorldId !== v3ActiveWorldId) return;
        scheduleV3OpfsRetry(icx, icz, key, myEpoch, myWorldId);
        return;
      }
      if (myEpoch !== v3WorldEpoch || myWorldId !== v3ActiveWorldId) return;
      if (res && res.status === "durable") {
        v3PendingOpfsSaves.delete(key);
        v3OpfsRetryCounts.delete(key);
        if (v3OpfsRetryTimers.has(key)) {
          clearTimeout(v3OpfsRetryTimers.get(key));
          v3OpfsRetryTimers.delete(key);
        }
        return;
      }
      if (res && (res.status === "rejected_stale" || res.status === "rejected_conflict")) {
        if (!v3OpfsHydratedKeys.has(key)) {
          // Un-hydrated chunk: inspect disk state and warn rather than blindly overwriting!
          try {
            const disk = await store.readChunk(icx, icz);
            if (myEpoch !== v3WorldEpoch || myWorldId !== v3ActiveWorldId) return;
            if (disk && disk.ok && disk.found) {
              v3OpfsEditRevs.set(key, BigInt(disk.revision || 0));
            }
          } catch { /* ignore */ }
          v3PendingOpfsSaves.delete(key);
          showToast("Warning: v3 chunk save conflict on un-hydrated chunk (disk preserved)", 3200, "warn", "v3-opfs-conflict");
          return;
        }
        const durableRev = BigInt(res.durableRevision ?? 0);
        v3OpfsEditRevs.set(key, durableRev);
        continue;
      }
      scheduleV3OpfsRetry(icx, icz, key, myEpoch, myWorldId);
      return;
    }
    if (myEpoch === v3WorldEpoch && myWorldId === v3ActiveWorldId && v3PendingOpfsSaves.has(key)) {
      scheduleV3OpfsRetry(icx, icz, key, myEpoch, myWorldId);
    }
  })();
}

function drainV3DirtyVaos() {
  if (typeof mbt.mc_v3_drain_dirty_coords !== "function") return 0;
  const dirty = safeJson(mbt.mc_v3_drain_dirty_coords(), []);
  if (!Array.isArray(dirty) || dirty.length === 0) return 0;
  let uploaded = 0;
  for (let i = 0; i < dirty.length; i++) {
    const pair = dirty[i];
    if (Array.isArray(pair) && pair.length >= 2) {
      const cx = pair[0] | 0, cz = pair[1] | 0;
      if (renderer?.usePackedVertices) {
        uploadV3PackedChunk(cx, cz);
      }
      persistEditedV3ChunkToOpfs(cx, cz);
      uploaded++;
    }
  }
  return uploaded;
}

function drainV3CompletedQueue(maxPerFrame = 2) {
  if (typeof mbt.mc_v3_apply_worker_chunk !== "function") return 0;
  let appliedCount = 0;
  while (appliedCount < maxPerFrame && v3CompletedQueue.length > 0) {
    const item = v3CompletedQueue.shift();
    if (!item || item.epoch !== v3WorldEpoch || item.wid !== v3ActiveWorldId) continue;
    // Decode-error requeue is handled directly inside mc_v3_apply_worker_chunk (RC7)
    const applied = safeJson(mbt.mc_v3_apply_worker_chunk(item.cx, item.cz, item.resStr, item.bytes), null);
    if (applied?.applied && renderer?.usePackedVertices) {
      uploadV3PackedChunk(item.cx, item.cz);
    }
    appliedCount++;
  }
  return appliedCount;
}

function dispatchV3WorkerLoads(maxCount = 4) {
  drainV3EvictedVaos();
  drainV3DirtyVaos();
  drainV3CompletedQueue(2);
  const workerDead = !v3GenClient || typeof v3GenClient.requestChunk !== "function" || v3GenClient.isAvailable === false;
  // Drain per-chunk fallback queue (or pending_loads when worker is unavailable/dead)
  if (typeof mbt.mc_v3_sync_fallback_step === "function") {
    const done = safeJson(mbt.mc_v3_sync_fallback_step(1, workerDead), []);
    if (Array.isArray(done) && done.length > 0 && renderer?.usePackedVertices) {
      for (let i = 0; i < done.length; i++) {
        const pair = done[i];
        if (Array.isArray(pair) && pair.length >= 2) uploadV3PackedChunk(pair[0] | 0, pair[1] | 0);
      }
    }
    if (workerDead) return Array.isArray(done) ? done.length : 0;
  } else if (workerDead) {
    return 0;
  }
  // Cap concurrent in-flight worker requests to MAX_IN_FLIGHT = 4 so a single worker is never flooded past its timeout (RC7-H1)
  const MAX_IN_FLIGHT = 4;
  const avail = Math.max(0, MAX_IN_FLIGHT - v3InFlightGenKeys.size);
  if (avail === 0) return 0;
  const pollLimit = Math.min(avail, Math.max(1, maxCount | 0));
  if (typeof mbt.mc_v3_poll_gen_requests !== "function" || typeof mbt.mc_v3_apply_worker_chunk !== "function") return 0;
  const reqs = safeJson(mbt.mc_v3_poll_gen_requests(pollLimit), []);
  if (!Array.isArray(reqs) || reqs.length === 0) return 0;
  const myEpoch = v3WorldEpoch;
  const wid = v3ActiveWorldId;
  const client = v3GenClient;
  let dispatched = 0;
  const handleFailure = (cx, cz, resStr) => {
    if (myEpoch !== v3WorldEpoch || wid !== v3ActiveWorldId) return;
    if (typeof mbt.mc_v3_requeue_gen_request === "function") {
      // Moves exhausted key into per-chunk fallback_sync_queue without flipping the whole world sticky
      mbt.mc_v3_requeue_gen_request(cx, cz, resStr);
    }
  };
  for (let i = 0; i < reqs.length; i++) {
    const req = reqs[i];
    if (!req || typeof req.cx !== "number" || typeof req.cz !== "number") continue;
    const cx = req.cx | 0, cz = req.cz | 0;
    const resStr = String(req.residency ?? "1");
    const flightKey = `${myEpoch}:${cx}:${cz}:${resStr}`;
    if (v3InFlightGenKeys.has(flightKey)) continue;
    v3InFlightGenKeys.add(flightKey);
    dispatched++;
    let resBig = 1n;
    try { resBig = BigInt(resStr); } catch { resBig = 1n; }
    const coordKey = `${cx},${cz}`;
    void (async () => {
      try {
        let store = v3RegionStore;
        if (!store) {
          store = await v3AdapterReadyPromise;
        }
        if (myEpoch !== v3WorldEpoch || wid !== v3ActiveWorldId) {
          v3InFlightGenKeys.delete(flightKey);
          return;
        }
        if (store && store.worldId === wid && typeof store.readChunk === "function") {
          try {
            const entry = await store.readChunk(cx, cz);
            if (myEpoch !== v3WorldEpoch || wid !== v3ActiveWorldId) {
              v3InFlightGenKeys.delete(flightKey);
              return;
            }
            if (entry && entry.ok) {
              v3OpfsHydratedKeys.add(coordKey);
              if (entry.found && entry.bytes && entry.bytes.length > 0) {
                const diskRev = BigInt(entry.revision || 0);
                const curRev = v3OpfsEditRevs.get(coordKey) ?? 0n;
                if (diskRev > curRev) v3OpfsEditRevs.set(coordKey, diskRev);
                const bytes = entry.bytes instanceof Uint8Array ? entry.bytes : new Uint8Array(entry.bytes);
                v3InFlightGenKeys.delete(flightKey);
                v3CompletedQueue.push({ epoch: myEpoch, wid, cx, cz, resStr, bytes });
                return;
              }
            }
          } catch {
            // Fall back to worker seed generation if OPFS read fails
          }
        }
        const reply = await client.requestChunk(wid, cx, cz, resBig);
        v3InFlightGenKeys.delete(flightKey);
        if (myEpoch !== v3WorldEpoch || wid !== v3ActiveWorldId) return;
        if (!reply || !reply.ok || !reply.bytes) {
          handleFailure(cx, cz, resStr);
          return;
        }
        const bytes = reply.bytes instanceof Uint8Array ? reply.bytes : new Uint8Array(reply.bytes);
        v3CompletedQueue.push({ epoch: myEpoch, wid, cx, cz, resStr, bytes });
      } catch {
        v3InFlightGenKeys.delete(flightKey);
        handleFailure(cx, cz, resStr);
      }
    })();
  }
  return dispatched;
}

function syncV3ModeUi(v3Active) {
  const brandEl = document.getElementById("hud-brand-tag");
  const expectedBrand = v3Active ? "v3 · MoonBit" : "v2 · MoonBit";
  if (brandEl && brandEl.textContent !== expectedBrand) brandEl.textContent = expectedBrand;
  if (els.btnToggleV3) {
    const lbl = v3Active ? "World: v3 Infinite" : "World: v2";
    const span = els.btnToggleV3.querySelector("span");
    if (span && span.textContent !== lbl) span.textContent = lbl;
    els.btnToggleV3.setAttribute("aria-pressed", v3Active ? "true" : "false");
  }
}

function toggleV3WorldMode(forceVal = null) {
  const next = forceVal === null ? !Boolean(state?.v3Mode) : Boolean(forceVal);
  if (typeof mbt.mc_v3_enable_mode !== "function") return null;
  const res = safeJson(mbt.mc_v3_enable_mode(next), { v3Mode: next });
  if (state) {
    state.v3Mode = Boolean(res?.v3Mode ?? next);
    if (typeof res?.x === "number") state.x = res.x;
    if (typeof res?.y === "number") state.y = res.y;
    if (typeof res?.z === "number") state.z = res.z;
  }
  renderer?.setUsePackedVertices?.(Boolean(state?.v3Mode));
  syncV3ModeUi(Boolean(state?.v3Mode));
  if (state?.v3Mode) {
    reuploadAllV3ResidentChunks();
    dispatchV3WorkerLoads(4);
    showToast("Infinite v3 world streaming active", 1800);
  } else {
    renderer?.clearPackedSubchunks?.();
    showToast("Classic v2 world mode active", 1400);
  }
  return res;
}

function uploadV3PackedChunk(cx, cz) {
  if (!renderer || typeof mbt.mc_v3_packed_mesh_bytes !== "function") return 0;
  const icx = cx | 0, icz = cz | 0;
  let totalBytes = 0;
  for (let sy = 0; sy < 3; sy++) {
    const bytes = mbt.mc_v3_packed_mesh_bytes(icx, icz, sy);
    const u8 = bytes && bytes.length > 0 ? (bytes instanceof Uint8Array ? bytes : new Uint8Array(bytes)) : null;
    renderer.uploadPackedSubchunk(icx, sy, icz, u8);
    if (u8) totalBytes += u8.byteLength;
  }
  if (totalBytes === 0 && typeof renderer.removePackedSubchunk === "function") {
    renderer.removePackedSubchunk(icx, icz);
  }
  return totalBytes;
}
const SETTINGS_STORAGE_KEY = "selunecraft-settings-v2";
const INPUT_SPRINT = 64, INPUT_SNEAK = 128;

// Navigation, lock rate-limit, cooldown, grace, and stall thresholds (`SC2-NAV-001..013`)
const LOCK_RATE_WINDOW_MS = 2000;
const MAX_LOCK_CALLS_2S = 9;
const LOCK_TIMEOUT_MS = 1000;
const ESCAPE_REACQUIRE_COOLDOWN_MS = 1250;
const ESCAPE_PAUSE_GUARD_MS = 220;
const LOCK_GRACE_MS = 180;
const LOCK_GRACE_CAP_PX = 120;
const LOCK_WARP_REJECT_PX = 600;
const LOCK_NORMAL_CLAMP_PX = 450;
const DRAG_THRESHOLD_PX = 6;
const UNLOCKED_HOLD_MINE_MS = 120;
const STALL_HINT_MS = 1500;
const DOUBLE_TAP_SPRINT_MS = 300;
const SYNTHETIC_MOUSE_POINTER_ID = -9001;

const IS_LINUX_PLATFORM = (() => {
  try {
    const ua = String(navigator?.userAgent || "");
    const plat = String(navigator?.userAgentData?.platform || navigator?.platform || "");
    return /linux/i.test(plat) || (/linux/i.test(ua) && !/android/i.test(ua));
  } catch {
    return false;
  }
})();

const mbtHost = () => window.__SELUNECRAFT_MBT__ || null;
const isMenuModalOpen = () => mbtHost()?.isMenuModalOpen?.() === "true";
const isOverlayVisible = () => Boolean(els.overlay && !els.overlay.classList.contains("hidden"));
const isAnyModalOpen = () => Boolean(ui?.isModalOpen() || isMenuModalOpen() || isOverlayVisible());
const safeFinite = (v, fb = 0) => (typeof v === "number" && Number.isFinite(v) ? v : fb);
const clampNum = (v, lo, hi) => (v < lo ? lo : v > hi ? hi : v);

const isEditableElement = (el) => {
  if (!el) return false;
  const tag = (el.tagName || "").toUpperCase();
  return tag === "INPUT" || tag === "TEXTAREA" || tag === "SELECT" || Boolean(el.isContentEditable);
};

const isTextEditableElement = (el) => {
  if (!el) return false;
  if (el.isContentEditable) return true;
  const tag = (el.tagName || "").toUpperCase();
  if (tag === "TEXTAREA" || tag === "SELECT") return true;
  if (tag !== "INPUT") return false;
  const t = String(el.type || "text").toLowerCase();
  return t !== "range" && t !== "checkbox" && t !== "radio" && t !== "button" && t !== "submit" && t !== "reset" && t !== "file";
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
  audioUnlockBanner: "audio-unlock-banner", lookHint: "look-hint", lookHintText: "look-hint-text",
  btnLockMouse: "btn-lock-mouse", inputRecoveryHint: "input-recovery-hint",
  inputRecoveryText: "input-recovery-text", btnRecoverInput: "btn-recover-input", crosshair: "crosshair",
  overlay: "title-overlay", overlayHeading: "overlay-heading", worldCreatePanel: "world-create-panel",
  seedInput: "seed-input", statusBanner: "status-banner", errorRecovery: "play-error-recovery",
  btnPlay: "btn-play", btnResumeSave: "btn-resume-save", btnSaveWorld: "btn-save-world",
  btnExportSave: "btn-export-save", btnImportSave: "btn-import-save", importSaveFile: "import-save-file",
  btnQuitTitle: "btn-quit-title", btnInv: "btn-inv", btnBench: "btn-bench", btnTime: "btn-time",
  btnFly: "btn-fly", btnSeed: "btn-seed", btnToggleV3: "btn-toggle-v3", btnEnableMusic: "btn-enable-music", btnEnableMusicLabel: "btn-enable-music-label",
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
let breakHeld = false, lastBreakStage = -1, lastMiningTargetKey = "", prevBrokenCount = 0, hurtFlashUntil = 0, prevHealth = 20, lastHudMessageSeq = 0;
let camMotion = new Float32Array([settings.fov, 0, 0, 0]), swingTimer = 0, slotPopTimer = 0;
let actionKind = "mine", hasSavedBrowserWorld = false;
let prevOnGround = true, prevInWater = false, prevX = SHRINE_X, prevY = SHRINE_Y, prevZ = SHRINE_Z, lastFrameTs = performance.now();
let lastHorizStep = 0, lastEstVy = 0, lastStepDtSec = 1 / 60;
let lastRenderStats = { drawCalls: 0, loadedChunks: 0, renderedQuads: 0, renderedTris: 0, glassQuads: 0, cutoutQuads: 0, solidBlocks: 0, activeParticles: 0, renderedMobs: 0, renderedItems: 0, lunarPhase: 1, passCount: 9 };

// Pointer lock, zombie detection, epoch & unlocked drag/tap/hold controller state
let lockState = "None"; // "None" | "RawPending" | "StdPending" | "Confirmed" | "Suspect" | "Releasing"
let rawUnsupportedLatched = IS_LINUX_PLATFORM;
let lockAttemptId = 0;
let activeLockRequestId = 0;
let activeLockEpoch = 0;
let pendingBrowserLockPromise = null;
let pendingVoidLock = false;
let voidLockAbandonedUntilSettled = false;
let lockTimeoutId = null;
let lockCallTimestamps = [];
let escapeCooldownUntilMs = 0;
let escapePauseGuardUntilMs = 0;
let programmaticExitInFlight = false;
let timedOutLockExitPending = false;
let wasDomLocked = false;
let lastReleaseReason = "None";
let zombieSuspected = false;
let needsRecoveryGesture = false;
let zombieDetections = 0;
let recoveryCount = 0;
let suppressPointerUpAction = false;
let lastAmbientAudioMs = 0;
let frameSeq = 0;
let frameDomAccumMs = 0;
let pacingWindowStartPerfMs = 0;

function reportFrameDomDelta(domMs, tsMs = performance.now()) {
  if (!(domMs >= 0)) return;
  frameDomAccumMs += domMs;
  if (typeof mbt.mc_host_report_frame_dom === "function") {
    mbt.mc_host_report_frame_dom(frameSeq | 0, domMs, tsMs);
  } else if (typeof mbt.mc_host_report_frame_dom_ms === "function") {
    mbt.mc_host_report_frame_dom_ms(frameDomAccumMs);
  }
}

let lockConfirmedAtMs = 0;
let lockGraceUntilMs = 0;
let firstNonzeroGuardPending = false;
let lastLockedClientX = null;
let lastLockedClientY = null;
let zeroRelStreamStartMs = 0;

let inputEpoch = 0;
let focusedSettingsInput = "";
let prevModalOpen = false;
let inSyncUserGesture = false;
let lastWPressMs = 0;
let doubleTapSprintActive = false;

// Unlocked drag/tap/hold pointer capture state
let activePointerId = null;
let activePointerButton = -1;
let activePointerEpoch = -1;
let activePointerHadButtons = false;
let pointerCaptured = false;
let dragEngaged = false;
let lastDragX = 0, lastDragY = 0, dragTotalDist = 0;
let unlockedMineTimer = null;
let unlockedMineStarted = false;
let activePressKind = "None";
let lastPointerEventTimeStamp = -1;

// Look telemetry & stall detection state
let unwrappedYaw = 0;
let lastWrappedYaw = NaN;
let lastSampleMs = 0;
let lastEligibleLookMs = 0;
let lastPointerLookMs = 0;
let stallTimerStartMs = 0;
let stallHintVisible = false;

// Frame timing & save telemetry
const frameWallRing = new Float64Array(RING_SIZE);
let frameWallIdx = 0, frameWallCount = 0;
let lastSaveMs = 0;
let lastJourneyBearingStr = "";
const hudCache = { fps: "", pos: "", chunks: "", quads: "", mode: "", sky: "", skyCls: "", target: "", counts: "", canvasData: "" };

const isDomPointerLocked = () => document.pointerLockElement === els.canvas;
const isEffectivePointerLocked = () => lockState === "Confirmed" && isDomPointerLocked() && !zombieSuspected;
const isLockPending = () => lockState === "RawPending" || lockState === "StdPending";

function pruneLockCalls(now = performance.now()) {
  let w = 0;
  for (let i = 0; i < lockCallTimestamps.length; i++) {
    if (now - lockCallTimestamps[i] < LOCK_RATE_WINDOW_MS) {
      lockCallTimestamps[w++] = lockCallTimestamps[i];
    }
  }
  lockCallTimestamps.length = w;
  return w;
}

function getEscapeCooldownRemainingMs(now = performance.now()) {
  return Math.max(0, Math.ceil(escapeCooldownUntilMs - now));
}

function hasCurrentUserActivation(explicitFlag = null) {
  if (typeof explicitFlag === "boolean") return explicitFlag;
  if (inSyncUserGesture) return true;
  if (typeof navigator !== "undefined" && navigator.userActivation && typeof navigator.userActivation.isActive === "boolean") {
    return navigator.userActivation.isActive;
  }
  return false;
}

function hasAsyncUserActivation() {
  if (typeof navigator !== "undefined" && navigator.userActivation && typeof navigator.userActivation.isActive === "boolean") {
    return navigator.userActivation.isActive;
  }
  return false;
}

function runInUserGesture(fn) {
  const prev = inSyncUserGesture;
  inSyncUserGesture = true;
  try {
    return fn();
  } finally {
    inSyncUserGesture = prev;
  }
}

function getFrameP95Ms() {
  if (frameWallCount <= 0) return 0;
  const copy = new Float64Array(frameWallCount);
  for (let i = 0; i < frameWallCount; i++) copy[i] = frameWallRing[i];
  copy.sort();
  const idx = Math.min(frameWallCount - 1, Math.floor((frameWallCount - 1) * 0.95));
  return Number(copy[idx].toFixed(2));
}

function updateUnwrappedYaw(curYaw) {
  if (!Number.isFinite(curYaw)) return;
  if (!Number.isFinite(lastWrappedYaw)) {
    lastWrappedYaw = curYaw;
    unwrappedYaw = curYaw;
    return;
  }
  let d = curYaw - lastWrappedYaw;
  while (d > Math.PI) d -= Math.PI * 2;
  while (d < -Math.PI) d += Math.PI * 2;
  unwrappedYaw += d;
  lastWrappedYaw = curYaw;
}

function resetUnwrappedYaw(yaw) {
  const finite = safeFinite(yaw, 0);
  lastWrappedYaw = finite;
  unwrappedYaw = finite;
}

function computeInputOwner() {
  if (!playing || isOverlayVisible() || ui?.isModalOpen() || isMenuModalOpen()) return "Modal";
  const active = document.activeElement;
  if (isTextEditableElement(active) || Boolean(focusedSettingsInput)) return "Editable";
  if (document.visibilityState === "hidden" || !document.hasFocus()) return "None";
  if (active && active !== els.canvas && active !== document.body && active.closest?.("#hud-right, #hud-left, #hotbar-wrap, #audio-unlock-banner, #input-recovery-hint, #look-hint")) {
    return "Hud";
  }
  return "Canvas";
}

function reconcileActiveFocus() {
  const active = document.activeElement;
  if (isTextEditableElement(active)) {
    const nextId = active.id || (active.tagName || "input").toLowerCase();
    if (focusedSettingsInput !== nextId) {
      focusedSettingsInput = nextId;
      resetInputOwnership("editable_focus");
    }
    return;
  }
  if (focusedSettingsInput) {
    focusedSettingsInput = "";
  }
}

function clearLockTimer() {
  if (lockTimeoutId !== null) {
    clearTimeout(lockTimeoutId);
    lockTimeoutId = null;
  }
}

function cancelUnlockedMineTimer() {
  if (unlockedMineTimer !== null) {
    clearTimeout(unlockedMineTimer);
    unlockedMineTimer = null;
  }
}

function releaseUnlockedPointer(reason = "release", { clearCombat = true } = {}) {
  cancelUnlockedMineTimer();
  if (pointerCaptured && activePointerId !== null && activePointerId !== SYNTHETIC_MOUSE_POINTER_ID) {
    try {
      if (els.canvas?.hasPointerCapture?.(activePointerId)) {
        els.canvas.releasePointerCapture(activePointerId);
      }
    } catch {}
  }
  activePointerId = null;
  activePointerButton = -1;
  activePointerEpoch = -1;
  activePointerHadButtons = false;
  pointerCaptured = false;
  dragEngaged = false;
  unlockedMineStarted = false;
  dragTotalDist = 0;
  activePressKind = "None";
  if (clearCombat) {
    setBreakHeld(false, true);
  }
  return reason;
}

function syncLookHint() {
  if (!els.lookHint) return;
  const show = Boolean(playing && !isEffectivePointerLocked() && !isAnyModalOpen() && !zombieSuspected);
  els.lookHint.classList.toggle("hidden", !show);
}

function syncInputRecoveryHint() {
  if (!els.inputRecoveryHint) return;
  const inPlay = playing && !isAnyModalOpen();
  const showZombie = inPlay && (lockState === "Suspect" || needsRecoveryGesture);
  const showStall = inPlay && !showZombie && stallHintVisible;
  els.inputRecoveryHint.classList.toggle("hidden", !showZombie && !showStall);
  els.inputRecoveryHint.classList.toggle("is-zombie", showZombie);
  if (els.inputRecoveryText) {
    const nextText = showZombie
      ? "Pointer lock lost sync. Click viewport, press `, or use drag / I J K L to restore look."
      : showStall
        ? "Pointer stalled? Use I/J/K/L to look (touchpad disable-while-typing may block motion while moving)."
        : "";
    if (els.inputRecoveryText.textContent !== nextText) els.inputRecoveryText.textContent = nextText;
  }
  if (els.btnRecoverInput) {
    const btnText = showZombie ? "Recover (`)" : "Use I/J/K/L";
    if (els.btnRecoverInput.textContent !== btnText) els.btnRecoverInput.textContent = btnText;
  }
}

const markUserSessionActive = () => { if (initialized && playing) worldEnteredOrLoaded = true; };

function clearHeldKeys() {
  inputEpoch += 1;
  keys.clear();
  doubleTapSprintActive = false;
  releaseUnlockedPointer("clear_held_keys", { clearCombat: true });
  if (typeof mbt.mc_cancel_held_input === "function") mbt.mc_cancel_held_input();
  stallTimerStartMs = 0;
  zeroRelStreamStartMs = 0;
  if (stallHintVisible) {
    stallHintVisible = false;
    syncInputRecoveryHint();
  }
}

function resetInputOwnership(reason = "ownership_loss", { clearZombie = false, exitLock = false } = {}) {
  clearHeldKeys();
  if (pendingVoidLock && isLockPending()) {
    voidLockAbandonedUntilSettled = true;
  }
  activeLockRequestId = 0;
  if (typeof audio?.advanceSfxEpoch === "function") {
    audio.advanceSfxEpoch(inputEpoch);
  }
  if (clearZombie) {
    zombieSuspected = false;
    needsRecoveryGesture = false;
    if (lockState === "Suspect") lockState = "None";
  }
  if (exitLock && document.pointerLockElement === els.canvas) {
    exitCanvasPointerLock("Programmatic");
  }
  syncLookHint();
  syncInputRecoveryHint();
  return reason;
}

function exitCanvasPointerLock(reason = "Programmatic") {
  clearLockTimer();
  lockAttemptId += 1;
  activeLockRequestId = 0;
  lastReleaseReason = reason;
  firstNonzeroGuardPending = false;
  lockGraceUntilMs = 0;
  lastLockedClientX = null;
  lastLockedClientY = null;
  zeroRelStreamStartMs = 0;
  mbt.mc_cam_pointer_lock(false, performance.now());
  if (document.pointerLockElement === els.canvas && typeof document.exitPointerLock === "function") {
    programmaticExitInFlight = true;
    if (!zombieSuspected) lockState = "Releasing";
    try { document.exitPointerLock(); } catch { programmaticExitInFlight = false; }
  } else if (!zombieSuspected) {
    lockState = "None";
  }
  syncLookHint();
  syncInputRecoveryHint();
}

function demoteLockToSuspect(reason = "wayland_zombie") {
  const now = performance.now();
  const alreadySuspect = lockState === "Suspect" && zombieSuspected;
  clearLockTimer();
  lockAttemptId += 1;
  activeLockRequestId = 0;
  lockState = "Suspect";
  zombieSuspected = true;
  needsRecoveryGesture = true;
  firstNonzeroGuardPending = false;
  lockGraceUntilMs = 0;
  lastLockedClientX = null;
  lastLockedClientY = null;
  zeroRelStreamStartMs = 0;
  if (!alreadySuspect) zombieDetections += 1;
  mbt.mc_cam_pointer_lock(false, now);
  clearHeldKeys();
  if (document.pointerLockElement === els.canvas && typeof document.exitPointerLock === "function") {
    programmaticExitInFlight = true;
    try { document.exitPointerLock(); } catch { programmaticExitInFlight = false; }
  }
  syncLookHint();
  syncInputRecoveryHint();
  return reason;
}

function performZombieRecovery(trigger = "recovery", hasActivation = true) {
  const now = performance.now();
  zombieSuspected = false;
  needsRecoveryGesture = false;
  stallHintVisible = false;
  stallTimerStartMs = 0;
  zeroRelStreamStartMs = 0;
  recoveryCount += 1;
  suppressPointerUpAction = trigger === "canvas_pointerdown";
  clearHeldKeys();
  if (document.pointerLockElement === els.canvas) {
    // DOM lock has not released yet: request release and activate usable unlocked drag/IJKL immediately.
    exitCanvasPointerLock("Programmatic");
    lockState = "None";
    syncLookHint();
    syncInputRecoveryHint();
    return { recovered: true, mode: "unlocked" };
  }
  lockState = "None";
  const canReacquire = Boolean(
    hasActivation &&
    playing &&
    !isAnyModalOpen() &&
    getEscapeCooldownRemainingMs(now) <= 0 &&
    pruneLockCalls(now) < MAX_LOCK_CALLS_2S
  );
  if (canReacquire) {
    try { els.canvas?.focus?.({ preventScroll: true }); } catch {}
    const req = requestCanvasPointerLock({ fromRecovery: true, hasActivation: true });
    syncLookHint();
    syncInputRecoveryHint();
    return { recovered: true, mode: req ? "reacquiring" : "unlocked" };
  }
  syncLookHint();
  syncInputRecoveryHint();
  return { recovered: true, mode: "unlocked" };
}

function syncAudioListener(st, yaw, pitch) {
  if (!st || typeof audio?.updateListener !== "function") return;
  const eyeY = typeof st.eyeY === "number" ? st.eyeY : (typeof st.y === "number" ? st.y + 1.62 : NaN);
  audio.updateListener(st.x, eyeY, st.z, yaw, pitch, { frameSeq, epoch: inputEpoch });
}

const unlockAudioForGesture = () => { audio.unlock(true); audio.playUiClick(); syncAudioButtonLabel(); };

function getAudioTransportStatus() {
  const ost = audio.getOstInfo();
  const ad = typeof audio.getDebugInfo === "function" ? audio.getDebugInfo() : null;
  const muted = Boolean(audio.muted || settings.volMaster <= 0 || settings.volMusic <= 0);
  if (muted) {
    return { kind: "muted", label: audio.muted ? "Music: Muted" : (settings.volMaster <= 0 ? "Master 0%" : "Music 0%"), banner: "", showBanner: false, ost, ad };
  }
  const routeStatus = String(ost?.routeStatus || ad?.ostRouteStatus || "").toLowerCase();
  const pb = String(ost?.playbackStatus || "idle").toLowerCase();
  const sfxRunning = Boolean(audio.isAudioRunning());
  const deckPlaying = Boolean(ost?.deckPlaying || ad?.ostDeckPlaying);
  const verified = routeStatus === "verified";
  const directUnverified = routeStatus === "directunverified" || routeStatus === "direct_unverified" || pb === "direct_unverified" ||
    (deckPlaying && !verified && (ad?.ostTransport === "unrouted_dual_deck" || ost?.deckRouted === false));
  const statusCode = routeStatus === "retry" ? 6
    : verified ? 5
    : directUnverified ? 4
    : routeStatus === "probing" ? 3
    : routeStatus === "loading" ? 2
    : 1;
  const hasQualifiedSignal = Boolean(verified && (ad?.meters?.musicRms ?? 0) > 0.0005);
  // Proved prompt-visibility decision routed directly through @formal_kernels.audio_prompt_visible (no JS fallback; R-3)
  const promptVisible = Boolean(mbt.mc_audio_prompt_visible(true, muted, statusCode | 0, hasQualifiedSignal));

  if (routeStatus === "retry" || pb === "retry" || pb === "blocked" || pb === "failed") {
    return { kind: "retry", label: "Retry Music", banner: "Retry Music (U)", showBanner: promptVisible, promptVisible, ost, ad };
  }
  if (verified) {
    return { kind: "verified", label: "Music: On", banner: sfxRunning ? "" : "Enable SFX (U)", showBanner: promptVisible || !sfxRunning, promptVisible, ost, ad };
  }
  if (directUnverified) {
    return { kind: "direct_unverified", label: "Music: Direct", banner: sfxRunning ? "Music: Direct · Retry (U)" : "Enable SFX / Music (U)", showBanner: promptVisible && !sfxRunning, promptVisible, ost, ad };
  }
  if (routeStatus === "loading" || routeStatus === "probing" || pb === "loading") {
    return { kind: "loading", label: "Music: Loading…", banner: sfxRunning ? "" : "Enable Music (U)", showBanner: promptVisible && !sfxRunning, promptVisible, ost, ad };
  }
  if (pb === "fallback" && sfxRunning) {
    return { kind: "fallback", label: "Music: Ambience", banner: "Retry Music (U)", showBanner: promptVisible, promptVisible, ost, ad };
  }
  return { kind: "needs_gesture", label: "Enable Music", banner: "Enable Music (U)", showBanner: promptVisible, promptVisible, ost, ad };
}

function syncAudioButtonLabel() {
  const st = getAudioTransportStatus();
  const enabled = playing && !audio.muted && settings.volMaster > 0;
  const activeMusic = st.kind === "verified" || st.kind === "direct_unverified";
  if (els.audioUnlockBanner) {
    // Avoid duplicate Enable Music button when top-right #btn-enable-music is already visible (VLM P3-6)
    const hasTopPill = Boolean(els.btnEnableMusic && !els.btnEnableMusic.classList.contains("hidden"));
    const show = Boolean(!hasTopPill && enabled && st.showBanner && st.banner);
    els.audioUnlockBanner.classList.toggle("hidden", !show);
    if (show && els.audioUnlockBanner.textContent !== st.banner) {
      els.audioUnlockBanner.textContent = st.banner;
    }
  }
  if (els.btnEnableMusic && els.btnEnableMusicLabel) {
    if (els.btnEnableMusicLabel.textContent !== st.label) els.btnEnableMusicLabel.textContent = st.label;
    els.btnEnableMusic.classList.toggle("active", activeMusic);
    els.btnEnableMusic.classList.toggle("needs-music", !activeMusic && st.kind !== "muted");
    els.btnEnableMusic.setAttribute("aria-pressed", activeMusic ? "true" : "false");
  }
  if (els.ostEnableBtn) {
    const olabel = st.kind === "muted" ? "Muted" : st.kind === "retry" ? "Retry Music" : st.kind === "direct_unverified" ? "Retry Music" : st.kind === "verified" ? "Music: On" : "Enable Music";
    if (els.ostEnableBtn.textContent !== olabel) els.ostEnableBtn.textContent = olabel;
  }
  if (!els.btnMuteLabel) return;
  let muteTxt = "Audio";
  if (audio.muted) muteTxt = "Muted";
  else if (settings.volMaster <= 0) muteTxt = "Master 0%";
  else if (settings.volMusic <= 0) muteTxt = "Music 0%";
  else if (enabled && !audio.isAudioRunning()) muteTxt = "Audio · Click";
  if (els.btnMuteLabel.textContent !== muteTxt) els.btnMuteLabel.textContent = muteTxt;
}

function forceEnableMusicAction({ lockPointer = false } = {}) {
  // SC2-AUD-004 / F9: Intentional mute or zero-volume slider stays in effect until changed by the player.
  if (audio.muted) {
    syncAudioButtonLabel();
    syncOstPanel();
    showToast("Audio is muted — press M or unmute in Settings", 1800, "info", "audio-muted-explicit");
    return { mode: "muted", muted: true };
  }
  if (settings.volMaster <= 0 || settings.volMusic <= 0) {
    syncAudioButtonLabel();
    syncOstPanel();
    showToast(settings.volMaster <= 0 ? "Master volume is 0% — adjust in Settings" : "Music volume is 0% — adjust in Settings", 1800, "info", "audio-zero-vol-explicit");
    return { mode: "zero_volume", muted: false };
  }
  // SC2-OST-007: Retry selected track without toggling a hidden direct-mode latch.
  const res = audio.forceEnableMusic(state?.tod ?? 0.25, typeof state?.ostTrack === "string" ? state.ostTrack : "") || { mode: "p0" };
  audio.playUiClick();
  syncAudioButtonLabel();
  syncOstPanel();
  const ost = audio.getOstInfo();
  const trackLabel = ost.currentTrackTitle || "Soundtrack";
  showToast(`Music enabled: ${trackLabel}`, 1800, "info", "music-enabled");
  if (lockPointer && playing && !isAnyModalOpen()) {
    try { els.canvas?.focus?.({ preventScroll: true }); } catch {}
    if (!isDomPointerLocked()) requestCanvasPointerLock();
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
  syncOstPanel();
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
  syncOstPanel();
  showToast("Audio levels restored (100/75/80/90%)", 1800);
}

function syncOstPanel() {
  if (!els.ostNowPlaying && !els.ostTrackSelect) return;
  const st = getAudioTransportStatus();
  const info = st.ost;
  const key = `${info.mode}|${info.currentTrackId}|${st.kind}|${info.playingTrackId}`;
  if (key === lastOstUiKey) return;
  lastOstUiKey = key;
  const num = String(info.currentTrackNumber || 1).padStart(2, "0");
  if (els.ostCoverThumb) { els.ostCoverThumb.src = `./audio/ost/art/${num}.jpg`; els.ostCoverThumb.alt = `${info.currentTrackTitle} artwork`; }
  if (els.ostNowPlaying) els.ostNowPlaying.textContent = `${num} · ${info.currentTrackTitle}${info.currentKeyMode ? ` · ${info.currentKeyMode}` : ""}`;
  if (els.ostStatusBadge) {
    const labels = {
      verified: "Soundtrack playing",
      direct_unverified: "Direct (unverified)",
      fallback: "Ambience playing",
      loading: "Loading music",
      retry: "Retry music",
      muted: "Muted",
      needs_gesture: "Click Enable Music",
    };
    els.ostStatusBadge.textContent = labels[st.kind] ?? "Ready";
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
  const targetYaw = typeof yaw === "number" ? yaw : 0.0;
  const targetPitch = typeof pitch === "number" ? pitch : -0.15;
  if (typeof yaw === "number") {
    mbt.mc_cam_set_angles(targetYaw, targetPitch);
    resetUnwrappedYaw(targetYaw);
  }
  loadedFromSave = true;
  worldEnteredOrLoaded = true;
  lastHorizStep = 0;
  lastEstVy = 0;
  resetInputOwnership("load_world", { clearZombie: true });
  syncWorldCreationControls();
  renderer?.clearChunks();
  streamDirtyChunks(6, 6.0);
  stepSimulation(0.001);
  if (state) {
    prevX = state.x; prevY = state.y; prevZ = state.z;
    syncAudioListener(state, mbt.mc_cam_yaw(), mbt.mc_cam_pitch());
  }
  if (state?.seed) { currentSeed = normalizeSeedString(state.seed, currentSeed); syncWorldCreationControls(); }
  void initV3StreamingAdapters(state?.worldId || currentSeed, state?.seed || currentSeed);
  const v3Active = Boolean(state?.v3Mode);
  syncV3ModeUi(v3Active);
  renderer?.setUsePackedVertices?.(v3Active);
  if (v3Active) {
    reuploadAllV3ResidentChunks();
    dispatchV3WorkerLoads(4);
  }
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
  syncWorldCreationControls(); renderer?.clearChunks();
  resetInputOwnership("init_world", { clearZombie: true });
  state = JSON.parse(mbt.mc_new_world_with_journey(hi, lo, currentGameMode === "creative" ? 1 : 0, currentDifficulty === "astral" ? 1 : 0));
  if (state?.seed) currentSeed = normalizeSeedString(state.seed, currentSeed);
  void initV3StreamingAdapters(state?.worldId || currentSeed, state?.seed || currentSeed);
  syncWorldCreationControls();
  const initYaw = state.yaw ?? 0.0, initPitch = state.pitch ?? -0.15;
  mbt.mc_cam_set_angles(initYaw, initPitch);
  resetUnwrappedYaw(initYaw);
  prevX = state.x; prevY = state.y; prevZ = state.z;
  lastHorizStep = 0; lastEstVy = 0; lastStepDtSec = 1 / 60;
  prevOnGround = Boolean(state.onGround); prevInWater = Boolean(state.inWater);
  prevHealth = state.health ?? 20; prevBrokenCount = state.broken ?? 0;
  lastHudMessageSeq = state.hudMessageSeq ?? 0;
  syncAudioListener(state, initYaw, initPitch);
  if (launchOpts?.todOverride !== null && launchOpts?.todOverride !== undefined) {
    mbt.mc_set_time(launchOpts.todOverride);
    state.tod = launchOpts.todOverride;
    if (typeof mbt.mc_current_ost_track === "function") state.ostTrack = mbt.mc_current_ost_track();
  }
  if (launchOpts?.startFlying && !state.flying) pendingToggleFly = true;
  ui?.fetchInventory(); selectSlot(state.slot || 0, true); streamDirtyChunks(6, 6.0);
}

function streamDirtyChunks(budget, maxMs = Infinity) {
  let popped = 0;
  const sliceStart = performance.now();
  while (popped < budget) {
    if (popped > 0 && (performance.now() - sliceStart) >= maxMs) break;
    const t0 = performance.now(), idx = mbt.mc_pop_chunk_mesh_bin(), t1 = performance.now();
    if (idx < 0) break;
    mbt.mc_telemetry_push(3, t1 - t0);
    renderer?.uploadChunkMesh({ idx, cx: idx % WORLD_CHUNKS_X, cz: Math.floor(idx / WORLD_CHUNKS_X), stride: 11, solid: mbt.mc_mesh_buffer(0), water: mbt.mc_mesh_buffer(1), glass: mbt.mc_mesh_buffer(2), cutout: mbt.mc_mesh_buffer(3) });
    mbt.mc_telemetry_push(4, performance.now() - t1);
    popped++;
  }
  return popped;
}

function setBreakHeld(held, force = false) {
  const next = Boolean(held);
  if (!force && next === breakHeld) return;
  breakHeld = next;
  mbt.mc_set_break_held(next);
  if (!next) {
    lastBreakStage = -1;
    lastMiningTargetKey = "";
  }
}

function animateAction(kind) {
  actionKind = kind;
  swingTimer = 1;
}

function emitImmediateMiningContactIfActive() {
  if (!state?.hit || currentGameMode === "creative") return;
  const m = safeJson(mbt.mc_mining_progress(), null);
  const targetKey = Array.isArray(m?.pos) ? m.pos.join(",") : `${state.bx},${state.by},${state.bz}`;
  if (m?.active || breakHeld) {
    const stage = typeof m?.stage === "number" ? m.stage : 0;
    if (targetKey !== lastMiningTargetKey || stage > lastBreakStage) {
      lastMiningTargetKey = targetKey;
      lastBreakStage = stage;
      if (!(actionKind === "attack" && swingTimer > 0.5)) animateAction("mine");
      syncAudioListener(state, mbt.mc_cam_yaw(), mbt.mc_cam_pitch());
      audio.playBreak(
        state.hitBlock || 3,
        { x: state.bx + 0.5, y: state.by + 0.5, z: state.bz + 0.5 },
        { gain: stage === 0 ? 0.55 : 0.62, playbackRate: 0.86 + stage * 0.09, stage },
      );
    }
  }
}

function doLeftClickDown({ holdMine = true } = {}) {
  if (state) syncAudioListener(state, mbt.mc_cam_yaw(), mbt.mc_cam_pitch());
  const dealt = mbt.mc_attack();
  if (dealt > 0) {
    animateAction("attack");
    audio.consumeEvents(mbt.mc_audio_events());
    return;
  }
  const gear = mbt.mc_held_gear_id?.() ?? 0;
  if (gear > 0 && gear <= 16 && gear % 4 === 0) animateAction("attack");
  audio.consumeEvents(mbt.mc_audio_events());
  if (holdMine) {
    setBreakHeld(true, true);
    if (currentGameMode === "creative") doBreak();
    else emitImmediateMiningContactIfActive();
  } else {
    if (currentGameMode === "creative" && state?.hit) doBreak();
    else if (state?.hit) {
      setBreakHeld(true, true);
      emitImmediateMiningContactIfActive();
    }
    setBreakHeld(false, true);
  }
}

function doBreak() {
  if (state) syncAudioListener(state, mbt.mc_cam_yaw(), mbt.mc_cam_pitch());
  const hit = state?.hit ? [state.bx, state.by, state.bz] : null, id = mbt.mc_break();
  if (id > 0) {
    animateAction("mine");
    if (renderer && hit) renderer.spawnBreakParticles(hit[0], hit[1], hit[2], id);
    audio.consumeEvents(mbt.mc_audio_events());
    streamDirtyChunks(2, 2.5); ui?.fetchInventory(); ui?.renderHotbar(null, state?.slot || 0, currentGameMode);
  }
  return id;
}

function doUseOrPlace() {
  if (state) syncAudioListener(state, mbt.mc_cam_yaw(), mbt.mc_cam_pitch());
  const u = mbt.mc_use();
  if (u === 18) { resetInputOwnership("open_crafting", { exitLock: true }); ui?.openScreen("crafting", state ? { x: state.bx, y: state.by, z: state.bz } : null); return u; }
  if ((u === 19 || u === 20) && state?.hit) { resetInputOwnership("open_container", { exitLock: true }); ui?.openScreen(u === 19 ? "furnace" : "chest", { x: state.bx, y: state.by, z: state.bz }); return u; }
  if (u === 22) { animateAction("use"); audio.playPlace(22, state?.hit ? { x: state.bx + 0.5, y: state.by + 0.5, z: state.bz + 0.5 } : null); streamDirtyChunks(2, 2.5); return u; }
  if (u === 100) { animateAction("use"); audio.playEat(); ui?.fetchInventory(); ui?.renderHotbar(null, state?.slot || 0, currentGameMode); return u; }
  return doPlace();
}

function doPlace() {
  if (state) syncAudioListener(state, mbt.mc_cam_yaw(), mbt.mc_cam_pitch());
  const id = mbt.mc_place();
  if (id > 0) { animateAction("use"); audio.consumeEvents(mbt.mc_audio_events()); streamDirtyChunks(2, 2.5); ui?.fetchInventory(); ui?.renderHotbar(null, state?.slot || 0, currentGameMode); }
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
    const nextSky = isNight ? "ASTRAL MIDNIGHT" : "DAY";
    const nextCls = "val " + (isNight ? "val-amethyst" : "");
    if (hudCache.sky !== nextSky) { els.hudSky.textContent = nextSky; hudCache.sky = nextSky; }
    if (hudCache.skyCls !== nextCls) { els.hudSky.className = nextCls; hudCache.skyCls = nextCls; }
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
  if (benchOpen) {
    if (document.pointerLockElement === els.canvas) exitCanvasPointerLock("Programmatic");
    updateTelemetryPanel(true);
  }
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

function getRealSkyLight(st) {
  if (typeof st?.skyLight === "number" && Number.isFinite(st.skyLight)) return st.skyLight | 0;
  if (typeof st?.sky_light === "number" && Number.isFinite(st.sky_light)) return st.sky_light | 0;
  // SC2-OST-001: Missing light data MUST NOT select cave; never infer from y.
  return 15;
}

function getEffectiveBiome(st) {
  if (typeof st?.effectiveBiome === "string" && st.effectiveBiome) return st.effectiveBiome;
  if (typeof st?.effective_biome === "string" && st.effective_biome) return st.effective_biome;
  return typeof st?.biome === "string" && st.biome ? st.biome : "Moonmeadow";
}

function updateAmbientAudio(now, force = false) {
  if (!state) return;
  if (!force && now - lastAmbientAudioMs < 95) return;
  lastAmbientAudioMs = now;
  const eyeSub = Boolean(state.eye_in_water ?? state.eyeInWater);
  const isNight = state.tod >= 0.5;
  // SC2-OST-001 / SC2-OST-002: Pass real MoonBit skyLight & effectiveBiome (never infer cave from state.y).
  const rawBiome = typeof state.biome === "string" && state.biome ? state.biome : "Moonmeadow";
  const effectiveBiome = getEffectiveBiome(state);
  const realSkyLight = getRealSkyLight(state);
  const ambientPayload = {
    distToShrine: Math.hypot(state.x - SHRINE_X, state.y - SHRINE_Y, state.z - SHRINE_Z),
    isNight,
    tod: state.tod,
    eyeInWater: eyeSub,
    playerY: state.y,
    skyLight: realSkyLight,
    overheadCovered: typeof state.overheadCovered === "boolean" ? state.overheadCovered : (typeof state.overhead_covered === "boolean" ? state.overhead_covered : undefined),
    biome: rawBiome,
    effectiveBiome,
    openScreen: ui?.activeScreen || state.openScreen || "",
    nearbyHostile: Boolean(state.nearbyHostile ?? state.nearby_hostile ?? false),
    nearWorldEdge: state.x < 10 || state.x > 102 || state.z < 10 || state.z > 102,
    moonbitOstTrack: typeof state.ostTrack === "string" ? state.ostTrack : null,
    active: playing,
  };
  if (typeof audio.updateAmbientAndOst === "function") {
    audio.updateAmbientAndOst(ambientPayload);
  } else {
    audio.updateAmbient(ambientPayload);
  }
}

function updateTelemetryPanel(force = false) {
  const now = performance.now();
  const raw = mbt.mc_telemetry_snapshot(now, Boolean(force), lastRenderStats.loadedChunks | 0, lastRenderStats.renderedQuads | 0, lastRenderStats.solidBlocks | 0);
  if (!raw) return;
  const snap = JSON.parse(raw);
  const fpsStr = snap.raf.fps > 0 ? String(snap.raf.fps) : "--";
  if (hudCache.fps !== fpsStr && els.hudFps) { els.hudFps.textContent = fpsStr; hudCache.fps = fpsStr; }
  if (state) {
    const eyeSub = Boolean(state.eye_in_water ?? state.eyeInWater), isNight = state.tod >= 0.5;
    const posStr = `${state.x.toFixed(1)}, ${state.y.toFixed(1)}, ${state.z.toFixed(1)}`;
    const chunksStr = `${lastRenderStats.loadedChunks} / ${TOTAL_CHUNKS}`;
    const quadsStr = lastRenderStats.renderedQuads.toLocaleString();
    const modeName = state.mode === 1 || String(state.mode).toLowerCase() === "creative" ? "CREATIVE" : state.mode === 0 || String(state.mode).toLowerCase() === "survival" ? "SURVIVAL" : currentGameMode.toUpperCase();
    const moveTag = state.flying ? "FLY" : eyeSub ? "DIVE" : state.inWater ? "SWIM" : state.sprinting ? "SPRINT" : state.sneaking ? "SNEAK" : "WALK";
    const modeStr = `${modeName} · ${moveTag}`;
    const skyStr = isNight ? "ASTRAL MIDNIGHT" : "DAY";
    const skyCls = "val " + (isNight ? "val-amethyst" : "");
    const targetStr = state.hit ? `Target: ${BLOCK_NAMES[state.hitBlock] || `Block#${state.hitBlock}`} (${state.bx}, ${state.by}, ${state.bz})` : "Target: Sky";
    const countsStr = `B:${state.broken} P:${state.placed}`;

    if (hudCache.pos !== posStr && els.hudPos) { els.hudPos.textContent = posStr; hudCache.pos = posStr; }
    if (hudCache.chunks !== chunksStr && els.hudChunks) { els.hudChunks.textContent = chunksStr; hudCache.chunks = chunksStr; }
    if (hudCache.quads !== quadsStr && els.hudQuads) { els.hudQuads.textContent = quadsStr; hudCache.quads = quadsStr; }
    if (hudCache.mode !== modeStr && els.hudMode) { els.hudMode.textContent = modeStr; hudCache.mode = modeStr; }
    if (hudCache.sky !== skyStr && els.hudSky) { els.hudSky.textContent = skyStr; hudCache.sky = skyStr; }
    if (hudCache.skyCls !== skyCls && els.hudSky) { els.hudSky.className = skyCls; hudCache.skyCls = skyCls; }
    if (hudCache.target !== targetStr && els.hudTarget) { els.hudTarget.textContent = targetStr; hudCache.target = targetStr; }
    if (hudCache.counts !== countsStr && els.hudCounts) { els.hudCounts.textContent = countsStr; hudCache.counts = countsStr; }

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
    const canvasDataSig = `${lastRenderStats.glassQuads || 0}|${lastRenderStats.cutoutQuads || 0}|${eyeSub ? 1 : 0}|${lastRenderStats.passCount || 9}`;
    if (hudCache.canvasData !== canvasDataSig) {
      hudCache.canvasData = canvasDataSig;
      Object.assign(els.canvas.dataset, {
        glassQuads: String(lastRenderStats.glassQuads || 0), cutoutQuads: String(lastRenderStats.cutoutQuads || 0),
        eyeInWater: String(eyeSub), eyeInWaterExported: String("eye_in_water" in state || "eyeInWater" in state),
        passCount: String(lastRenderStats.passCount || 9),
      });
    }
    syncAudioButtonLabel(); syncOstPanel(); syncLookHint(); syncInputRecoveryHint();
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

function armLockTimeout(attemptId) {
  clearLockTimer();
  lockTimeoutId = setTimeout(() => {
    lockTimeoutId = null;
    if (attemptId !== lockAttemptId || !isLockPending()) return;
    lockAttemptId += 1;
    activeLockRequestId = 0;
    lockState = "None";
    timedOutLockExitPending = true;
    // R1-03: For non-Promise void-return requestPointerLock APIs, hold the abandoned
    // request latched until DOM pointerlockchange/pointerlockerror settles so a late acquire
    // from A can NEVER be mistaken for a replacement request B (drag/IJKL stays usable).
    if (pendingVoidLock) {
      voidLockAbandonedUntilSettled = true;
    }
    mbt.mc_cam_pointer_lock(false, performance.now());
    syncLookHint();
    syncInputRecoveryHint();
  }, LOCK_TIMEOUT_MS);
}

function requestCanvasPointerLock(opts = {}) {
  const now = performance.now();
  if (!opts.allowWhileEntering && (!playing || isAnyModalOpen())) return false;

  const hasAct = hasCurrentUserActivation(opts.hasActivation ?? null);
  const callsIn2s = pruneLockCalls(now);
  const escCooldownMs = Math.max(0, Math.round(getEscapeCooldownRemainingMs(now)));
  const pendingNow = isLockPending() || Boolean(pendingBrowserLockPromise) || voidLockAbandonedUntilSettled;
  const wantRawRequested = Boolean(!IS_LINUX_PLATFORM && Boolean(opts.wantRaw));

  // Proved pointer-lock admission policy routed directly through @formal_kernels.nav_lock_policy (R1-01 / H-1)
  const policy = mbt.mc_nav_lock_policy(
    hasAct,
    wantRawRequested,
    Boolean(rawUnsupportedLatched),
    pendingNow,
    callsIn2s | 0,
    escCooldownMs | 0,
  );
  if (policy === 0) return false;

  if (!els.canvas?.requestPointerLock) {
    lockState = "None";
    activeLockRequestId = 0;
    syncLookHint();
    syncInputRecoveryHint();
    return false;
  }

  const wantRaw = policy === 2;
  const attemptId = ++lockAttemptId;
  const reqEpoch = inputEpoch;
  activeLockRequestId = attemptId;
  activeLockEpoch = reqEpoch;
  timedOutLockExitPending = false;
  lockCallTimestamps.push(now);
  lockState = wantRaw ? "RawPending" : "StdPending";
  armLockTimeout(attemptId);

  try {
    const p = wantRaw
      ? els.canvas.requestPointerLock({ unadjustedMovement: true })
      : els.canvas.requestPointerLock();
    if (p && typeof p.then === "function") {
      pendingVoidLock = false;
      pendingBrowserLockPromise = p;
      p.then(() => {
        if (pendingBrowserLockPromise === p) pendingBrowserLockPromise = null;
        if (attemptId !== activeLockRequestId || reqEpoch !== inputEpoch || lockState === "Releasing" || !document.hasFocus()) {
          // Stale completion A after timeout/cancellation: NEVER exit a newer replacement lock B! (R1-03)
          const ownedByNewer = activeLockRequestId > attemptId && activeLockEpoch === inputEpoch && document.hasFocus();
          if (!ownedByNewer && document.pointerLockElement === els.canvas) {
            exitCanvasPointerLock("Programmatic");
          }
          return;
        }
        clearLockTimer();
        if (document.pointerLockElement === els.canvas && !zombieSuspected) {
          lockState = "Confirmed";
        }
        syncLookHint();
        syncInputRecoveryHint();
      }).catch((err) => {
        if (pendingBrowserLockPromise === p) pendingBrowserLockPromise = null;
        if (attemptId !== activeLockRequestId || reqEpoch !== inputEpoch) return;
        clearLockTimer();
        const isRawErr = err?.name === "NotSupportedError" || err?.name === "TypeError";
        if (wantRaw && isRawErr) {
          rawUnsupportedLatched = true;
        }
        activeLockRequestId = 0;
        lockState = "None";
        // SC2-NAV-011: NEVER retry asynchronously in .catch() after losing user activation!
        if (wantRaw && isRawErr && hasAsyncUserActivation() && playing && !isAnyModalOpen()) {
          requestCanvasPointerLock({ hasActivation: true, wantRaw: false });
          return;
        }
        syncLookHint();
        syncInputRecoveryHint();
      });
    } else {
      pendingVoidLock = true;
    }
    return true;
  } catch (err) {
    pendingBrowserLockPromise = null;
    pendingVoidLock = false;
    clearLockTimer();
    const isRawErr = err?.name === "NotSupportedError" || err?.name === "TypeError";
    if (wantRaw && isRawErr) {
      rawUnsupportedLatched = true;
      activeLockRequestId = 0;
      lockState = "None";
      if (hasCurrentUserActivation(opts.hasActivation ?? null)) {
        return requestCanvasPointerLock({ ...opts, wantRaw: false });
      }
      syncLookHint();
      syncInputRecoveryHint();
      return false;
    }
    activeLockRequestId = 0;
    lockState = "None";
    syncLookHint();
    syncInputRecoveryHint();
    return false;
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
  focusedSettingsInput = "";
  els.overlay.classList.add("hidden");
  if (typeof mbt.mc_host_reset_pacing_peaks === "function") {
    mbt.mc_host_reset_pacing_peaks();
  }
  pacingWindowStartPerfMs = performance.now();
  if (state) syncAudioListener(state, mbt.mc_cam_yaw(), mbt.mc_cam_pitch());
  audio.startPlaying(state?.tod ?? 0.25, !passiveAutostart, typeof state?.ostTrack === "string" ? state.ostTrack : "");
  syncAudioButtonLabel(); syncOstPanel(); syncLookHint(); syncInputRecoveryHint();
  if (shouldRequestLock && !passiveAutostart) {
    try { els.canvas?.focus?.({ preventScroll: true }); } catch {}
    if (!isDomPointerLocked()) requestCanvasPointerLock();
  }
}

function showPauseOverlay(asTitle = false) {
  playing = false;
  resetInputOwnership("pause_overlay", { clearZombie: true, exitLock: true });
  if (asTitle) { hasEnteredOnce = false; worldEnteredOrLoaded = false; loadedFromSave = false; }
  if (els.overlayHeading) els.overlayHeading.textContent = hasEnteredOnce ? "PAUSED" : "SELÛNECRAFT v2";
  if (els.btnPlay && initialized) els.btnPlay.textContent = hasEnteredOnce ? "Resume World" : "Enter World";
  els.worldCreatePanel?.classList.toggle("hidden", hasEnteredOnce);
  els.btnQuitTitle?.classList.toggle("hidden", !hasEnteredOnce);
  syncResumeSaveButton(); els.overlay.classList.remove("hidden"); syncLookHint(); syncInputRecoveryHint();
}

function onAcceptedPointerLook(now) {
  lastSampleMs = now;
  lastEligibleLookMs = now;
  lastPointerLookMs = now;
  zeroRelStreamStartMs = 0;
  stallTimerStartMs = 0;
  if (stallHintVisible) {
    stallHintVisible = false;
    syncInputRecoveryHint();
  }
  updateUnwrappedYaw(mbt.mc_cam_target_yaw());
}

function applyLockedLookDelta(rawDx, rawDy, now) {
  // SC2-NAV-012: Ignore non-finite and (0,0) BEFORE first-nonzero guard.
  if (!Number.isFinite(rawDx) || !Number.isFinite(rawDy)) return false;
  if (rawDx === 0 && rawDy === 0) return false;
  // Reject extreme warps (> 600 px on either axis) before any angle effect, including after grace.
  if (Math.abs(rawDx) > LOCK_WARP_REJECT_PX || Math.abs(rawDy) > LOCK_WARP_REJECT_PX) return false;

  const inGrace = now < lockGraceUntilMs;
  if (inGrace) {
    const dx = clampNum(rawDx, -LOCK_GRACE_CAP_PX, LOCK_GRACE_CAP_PX);
    const dy = clampNum(rawDy, -LOCK_GRACE_CAP_PX, LOCK_GRACE_CAP_PX);
    if (firstNonzeroGuardPending) {
      firstNonzeroGuardPending = false;
      zeroRelStreamStartMs = 0;
      // Consume underlying camera first-nonzero guard in sync (returns false in grace).
      mbt.mc_cam_mouse_delta(dx, dy, true, now, settings.sensitivity, Boolean(settings.invertY));
      return false;
    }
    const ok = mbt.mc_cam_mouse_delta(dx, dy, true, now, settings.sensitivity, Boolean(settings.invertY));
    if (ok) onAcceptedPointerLook(now);
    return ok;
  }

  const dx = clampNum(rawDx, -LOCK_NORMAL_CLAMP_PX, LOCK_NORMAL_CLAMP_PX);
  const dy = clampNum(rawDy, -LOCK_NORMAL_CLAMP_PX, LOCK_NORMAL_CLAMP_PX);
  const wasGuardPending = firstNonzeroGuardPending;
  firstNonzeroGuardPending = false;
  let ok = mbt.mc_cam_mouse_delta(dx, dy, true, now, settings.sensitivity, Boolean(settings.invertY));
  // Expire first-nonzero guard after 180 ms grace even when no motion arrived during grace.
  if (!ok && wasGuardPending) {
    ok = mbt.mc_cam_mouse_delta(dx, dy, true, now, settings.sensitivity, Boolean(settings.invertY));
  }
  if (ok) onAcceptedPointerLook(now);
  return ok;
}

function applyUnlockedDragDelta(dx, dy, now) {
  if (!Number.isFinite(dx) || !Number.isFinite(dy)) return false;
  if (dx === 0 && dy === 0) return false;
  if (Math.abs(dx) > LOCK_WARP_REJECT_PX || Math.abs(dy) > LOCK_WARP_REJECT_PX) return false;
  const cdx = clampNum(dx, -LOCK_NORMAL_CLAMP_PX, LOCK_NORMAL_CLAMP_PX);
  const cdy = clampNum(dy, -LOCK_NORMAL_CLAMP_PX, LOCK_NORMAL_CLAMP_PX);
  const ok = mbt.mc_cam_mouse_delta(cdx, cdy, false, now, settings.sensitivity, Boolean(settings.invertY));
  if (ok) onAcceptedPointerLook(now);
  return ok;
}

function handleCanvasPointerDown(e, isSyntheticMouse = false) {
  if (!playing || isAnyModalOpen()) return;
  if (e.button !== 0 && e.button !== 2) return;
  const pid = isSyntheticMouse ? SYNTHETIC_MOUSE_POINTER_ID : e.pointerId;
  if (activePointerId !== null && activePointerId !== pid) return;

  runInUserGesture(() => {
    markUserSessionActive();
    focusedSettingsInput = "";
    audio.unlock(true);
    try { els.canvas.focus({ preventScroll: true }); } catch {}

    // SC2-NAV-010: Recovery click restores control WITHOUT triggering mining or attack.
    if (lockState === "Suspect" || needsRecoveryGesture) {
      e.preventDefault();
      performZombieRecovery("canvas_pointerdown", true);
      return;
    }

    if (isEffectivePointerLocked()) {
      releaseUnlockedPointer("locked_click", { clearCombat: false });
      if (e.button === 0) {
        activePressKind = "Mine";
        doLeftClickDown({ holdMine: true });
      } else if (e.button === 2 && !e.shiftKey) {
        doUseOrPlace();
      }
      return;
    }

    // Unlocked game-initiated drag / tap / hold with pointer capture (SC2-NAV-004, SC2-NAV-013)
    activePointerId = pid;
    activePointerButton = e.button;
    activePointerEpoch = inputEpoch;
    const expectedMask = e.button === 0 ? 1 : 2;
    activePointerHadButtons = typeof e.buttons === "number" && (e.buttons & expectedMask) !== 0;
    lastDragX = e.clientX;
    lastDragY = e.clientY;
    dragTotalDist = 0;
    dragEngaged = false;
    unlockedMineStarted = false;
    activePressKind = "None";
    if (!isSyntheticMouse && typeof els.canvas.setPointerCapture === "function") {
      try { els.canvas.setPointerCapture(pid); pointerCaptured = true; } catch { pointerCaptured = false; }
    } else {
      pointerCaptured = false;
    }

    if (e.button === 0) {
      const startEpoch = inputEpoch;
      cancelUnlockedMineTimer();
      unlockedMineTimer = setTimeout(() => {
        unlockedMineTimer = null;
        if (!playing || isAnyModalOpen()) return;
        if (activePointerId !== pid || activePointerEpoch !== startEpoch || dragEngaged || dragTotalDist >= DRAG_THRESHOLD_PX) return;
        unlockedMineStarted = true;
        activePressKind = "Mine";
        doLeftClickDown({ holdMine: true });
      }, UNLOCKED_HOLD_MINE_MS);
    }
  });
}

function handlePointerMove(e, isSyntheticMouse = false) {
  if (!playing || isAnyModalOpen()) return;
  const now = performance.now();
  const samples = (!isSyntheticMouse && typeof e.getCoalescedEvents === "function") ? e.getCoalescedEvents() : null;
  const list = samples && samples.length > 0 ? samples : [e];

  if (isDomPointerLocked()) {
    if (!isEffectivePointerLocked()) {
      // Stale/Suspect DOM lock MUST NOT deliver locked deltas.
      return;
    }
    for (let i = 0; i < list.length; i++) {
      const ev = list[i];
      const rawDx = ev.movementX ?? 0;
      const rawDy = ev.movementY ?? 0;
      const cx = ev.clientX, cy = ev.clientY;
      if (Number.isFinite(cx) && Number.isFinite(cy)) {
        if (lastLockedClientX === null) {
          lastLockedClientX = cx;
          lastLockedClientY = cy;
        } else if ((!Number.isFinite(rawDx) || rawDx === 0) && (!Number.isFinite(rawDy) || rawDy === 0)) {
          if (Math.hypot(cx - lastLockedClientX, cy - lastLockedClientY) >= 4) {
            demoteLockToSuspect("cursor_escaped");
            return;
          }
        }
      }
      if (Number.isFinite(rawDx) && Number.isFinite(rawDy) && rawDx === 0 && rawDy === 0) {
        if (zeroRelStreamStartMs === 0) zeroRelStreamStartMs = now;
        else if (now - zeroRelStreamStartMs > STALL_HINT_MS && now - lastEligibleLookMs > STALL_HINT_MS) {
          demoteLockToSuspect("zero_relative_stall");
          return;
        }
        continue;
      }
      applyLockedLookDelta(rawDx, rawDy, now);
    }
    return;
  }

  // Unlocked path: idle hover strictly yields 0 yaw/pitch change (SC2-NAV-004).
  if (activePointerId === null || activePointerEpoch !== inputEpoch) return;
  const pid = isSyntheticMouse ? SYNTHETIC_MOUSE_POINTER_ID : e.pointerId;
  if (pid !== activePointerId) return;

  const expectedMask = activePointerButton === 0 ? 1 : activePointerButton === 2 ? 2 : 0;
  if (expectedMask && (activePointerHadButtons || e.isTrusted) && typeof e.buttons === "number" && (e.buttons & expectedMask) === 0) {
    releaseUnlockedPointer("buttons_mismatch", { clearCombat: true });
    return;
  }
  if (unlockedMineStarted) {
    // Recover left-drag look when a slow frame caused unlockedMineTimer to fire before queued pointermove arrived (VLM P1-3)
    for (let i = 0; i < list.length; i++) {
      const ev = list[i];
      const cx = ev.clientX, cy = ev.clientY;
      if (!Number.isFinite(cx) || !Number.isFinite(cy)) continue;
      const dx = cx - lastDragX, dy = cy - lastDragY;
      lastDragX = cx;
      lastDragY = cy;
      dragTotalDist += Math.hypot(dx, dy);
      if (dragTotalDist >= DRAG_THRESHOLD_PX) {
        unlockedMineStarted = false;
        dragEngaged = true;
        activePressKind = "Drag";
        cancelUnlockedMineTimer();
        try { mbt.mc_break_end?.(); } catch {}
        applyUnlockedDragDelta(dx, dy, now);
      }
    }
    return;
  }

  for (let i = 0; i < list.length; i++) {
    const ev = list[i];
    const cx = ev.clientX, cy = ev.clientY;
    if (!Number.isFinite(cx) || !Number.isFinite(cy)) continue;
    const dx = cx - lastDragX, dy = cy - lastDragY;
    lastDragX = cx;
    lastDragY = cy;
    if (dx === 0 && dy === 0) continue;
    dragTotalDist += Math.hypot(dx, dy);
    if (!dragEngaged && dragTotalDist >= DRAG_THRESHOLD_PX) {
      dragEngaged = true;
      activePressKind = "Drag";
      cancelUnlockedMineTimer();
    }
    if (dragEngaged) {
      applyUnlockedDragDelta(dx, dy, now);
    }
  }
}

function handlePointerUp(e, isSyntheticMouse = false) {
  if (suppressPointerUpAction) {
    suppressPointerUpAction = false;
    releaseUnlockedPointer("recovery_pointerup", { clearCombat: true });
    return;
  }
  const pid = isSyntheticMouse ? SYNTHETIC_MOUSE_POINTER_ID : e.pointerId;
  if (isEffectivePointerLocked()) {
    if (e.button === 0) {
      setBreakHeld(false, true);
      activePressKind = "None";
    }
    return;
  }
  if (activePointerId === null || pid !== activePointerId) {
    if (e.button === 0) setBreakHeld(false, true);
    return;
  }
  const sameEpoch = activePointerEpoch === inputEpoch;
  const wasDrag = dragEngaged;
  const wasHoldMine = unlockedMineStarted;
  const btn = activePointerButton;
  const dist = dragTotalDist;
  releaseUnlockedPointer("pointerup", { clearCombat: true });

  if (!sameEpoch || !playing || isAnyModalOpen() || wasDrag || dist >= DRAG_THRESHOLD_PX) return;
  if (btn === 0 && !wasHoldMine) {
    // Unlocked primary tap (< 6 px travel): attack / swing / creative break, then immediately release combat latch.
    runInUserGesture(() => doLeftClickDown({ holdMine: false }));
  } else if (btn === 2 && !e.shiftKey) {
    runInUserGesture(() => doUseOrPlace());
  }
}

function updateStallMonitor(nowMs, movingHoriz) {
  const recentLookEpisode = lastPointerLookMs > 0 && (nowMs - lastPointerLookMs) <= 6000;
  if (movingHoriz && (recentLookEpisode || stallTimerStartMs > 0)) {
    if (stallTimerStartMs <= 0) stallTimerStartMs = nowMs;
    if (nowMs - stallTimerStartMs >= STALL_HINT_MS && nowMs - lastPointerLookMs >= STALL_HINT_MS) {
      if (!stallHintVisible) {
        const hintT0 = performance.now();
        stallHintVisible = true;
        syncInputRecoveryHint();
        const hintT1 = performance.now();
        reportFrameDomDelta(hintT1 - hintT0, hintT1);
      }
    }
  } else if (!movingHoriz) {
    stallTimerStartMs = 0;
  }
}

function bindEvents() {
  const onClick = (el, fn, stop = false) => el?.addEventListener("click", (e) => {
    if (stop) e.stopPropagation();
    runInUserGesture(() => fn(e));
  });

  onClick(els.btnPlay, () => enterWorld(true));
  // Preserve trusted user gesture for AudioContext unlock AND pointer lock BEFORE awaiting IndexedDB (`SCJ-010`)
  onClick(els.btnResumeSave, () => {
    unlockAudioForGesture();
    try { els.canvas?.focus?.({ preventScroll: true }); } catch {}
    window.__SC_RESUME_GESTURE_LOCK_REQUESTED__ = true;
    requestCanvasPointerLock({ allowWhileEntering: true });
    mbtHost()?.resumeActiveWorldAsync?.();
  });
  onClick(els.btnSaveWorld, async () => {
    unlockAudioForGesture();
    const t0 = performance.now();
    try { await mbtHost()?.saveWorldAsync?.("manual"); } finally { lastSaveMs = Number((performance.now() - t0).toFixed(2)); }
  });
  onClick(els.btnExportSave, () => { audio.playUiClick(); mbtHost()?.exportWorldAsync?.("in_memory"); });
  onClick(els.btnImportSave, () => {
    audio.playUiClick();
    if (els.importSaveFile) els.importSaveFile.accept = ".slnbk,.json,.selunecraft.json";
    els.importSaveFile?.click();
  });
  onClick(els.btnQuitTitle, () => { audio.playUiClick(); mbtHost()?.requestQuitAsync?.(); });
  onClick(els.btnInv, () => { if (ui?.activeScreen) ui.closeScreen(); else if (!isMenuModalOpen()) { resetInputOwnership("open_inv", { exitLock: true }); ui?.openScreen("inventory"); } }, true);
  onClick(els.btnBench, () => toggleBenchDrawer(), true);

  const returnFocusToCanvas = (btn, shouldLock = false) => {
    btn?.blur?.();
    focusedSettingsInput = "";
    if (playing && !isAnyModalOpen()) {
      try { els.canvas?.focus?.({ preventScroll: true }); } catch {}
      if (shouldLock && !isDomPointerLocked()) requestCanvasPointerLock();
    }
  };
  onClick(els.btnTime, (e) => { toggleDayNight(); returnFocusToCanvas(e.currentTarget, false); }, true);
  onClick(els.btnFly, (e) => {
    markUserSessionActive();
    if (currentGameMode === "survival") showToast("Flight is Creative-only (SC2-001)", 1600);
    else pendingToggleFly = true;
    returnFocusToCanvas(e.currentTarget, false);
  }, true);
  onClick(els.btnSeed, (e) => { requestWorldRegenerate(false); e.currentTarget?.blur?.(); }, true);
  onClick(els.btnToggleV3, (e) => { toggleV3WorldMode(); returnFocusToCanvas(e.currentTarget, false); }, true);
  onClick(els.btnMicroBench, () => runMoonBitMicroBench(12000, 5), true);
  onClick(els.btnEnableMusic, (e) => {
    e.currentTarget?.blur?.();
    forceEnableMusicAction({ lockPointer: false });
  }, true);
  onClick(els.btnMute, (e) => { toggleAudioMute(); returnFocusToCanvas(e.currentTarget, false); }, true);
  onClick(els.btnAudioDefaults, () => restoreAudioDefaults(), true);
  onClick(els.ostEnableBtn, () => { forceEnableMusicAction({ lockPointer: false }); });
  onClick(els.ostModeBtn, () => { audio.unlock(true); audio.playUiClick(); audio.setOstMode(audio.getOstInfo().mode === "adaptive" ? "album" : "adaptive"); syncOstPanel(); });
  onClick(els.ostPrevBtn, () => { audio.unlock(true); audio.playUiClick(); audio.stepOstTrack(-1, { preview: !playing }); syncOstPanel(); });
  onClick(els.ostNextBtn, () => { audio.unlock(true); audio.playUiClick(); audio.stepOstTrack(1, { preview: !playing }); syncOstPanel(); });
  onClick(els.btnLockMouse, (e) => {
    e.currentTarget?.blur?.();
    if (lockState === "Suspect" || needsRecoveryGesture) {
      performZombieRecovery("lock_btn", true);
    } else {
      returnFocusToCanvas(e.currentTarget, true);
    }
  }, true);
  onClick(els.btnRecoverInput, (e) => {
    e.currentTarget?.blur?.();
    performZombieRecovery("recovery_btn", true);
  }, true);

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
    if (!audio.muted && settings.volMaster > 0 && !audio.isAudioRunning()) {
      if (playing) audio.startPlaying(state?.tod ?? 0.25, true, typeof state?.ostTrack === "string" ? state.ostTrack : "");
      else audio.unlock(true);
      syncAudioButtonLabel();
    }
  };
  onClick(els.audioUnlockBanner, (e) => {
    try { els.canvas?.focus?.({ preventScroll: true }); } catch {}
    if (document.activeElement === e.currentTarget) e.currentTarget?.blur?.();
    forceEnableMusicAction({ lockPointer: true });
  }, true);
  for (const ev of ["pointerdown", "pointerup", "keydown", "touchend"]) window.addEventListener(ev, unlockGesture, { capture: true, passive: true });

  // Focus & focusout tracking (`SC2-NAV-007`, `SC2-NAV-013`)
  document.addEventListener("focusin", () => reconcileActiveFocus());
  document.addEventListener("focusout", (e) => {
    if (!isTextEditableElement(e.relatedTarget)) {
      focusedSettingsInput = "";
    }
    queueMicrotask(() => {
      reconcileActiveFocus();
      if (playing && !isAnyModalOpen() && (!document.hasFocus() || isTextEditableElement(document.activeElement))) {
        resetInputOwnership("focusout");
      }
    });
  });

  document.addEventListener("pointerlockchange", () => {
    const now = performance.now();
    const realDomLocked = document.pointerLockElement === els.canvas;
    if (realDomLocked) {
      // R1-03: Untagged DOM acquire MUST correspond to an active current-epoch authorized request
      // with document focus and no unsettled abandoned void-return request; late/orphan acquires are released!
      const hasAuthorizedRequest = (isLockPending() || lockState === "Confirmed") &&
        activeLockRequestId > 0 &&
        activeLockRequestId === lockAttemptId &&
        activeLockEpoch === inputEpoch &&
        !timedOutLockExitPending &&
        !voidLockAbandonedUntilSettled &&
        document.hasFocus() &&
        !isAnyModalOpen() &&
        !zombieSuspected;
      if (lockState === "Releasing" || timedOutLockExitPending || voidLockAbandonedUntilSettled || !hasAuthorizedRequest) {
        timedOutLockExitPending = false;
        pendingVoidLock = false;
        voidLockAbandonedUntilSettled = false;
        if (lockState !== "Suspect") {
          exitCanvasPointerLock("Programmatic");
        }
        return;
      }
      pendingVoidLock = false;
      clearLockTimer();
      lockState = "Confirmed";
      zombieSuspected = false;
      needsRecoveryGesture = false;
      lockConfirmedAtMs = now;
      lockGraceUntilMs = now + LOCK_GRACE_MS;
      firstNonzeroGuardPending = true;
      lastLockedClientX = null;
      lastLockedClientY = null;
      zeroRelStreamStartMs = 0;
      lastEligibleLookMs = now;
      wasDomLocked = true;
      releaseUnlockedPointer("lock_confirmed", { clearCombat: false });
      mbt.mc_cam_pointer_lock(true, now);
    } else {
      pendingVoidLock = false;
      voidLockAbandonedUntilSettled = false;
      clearLockTimer();
      const hadLock = wasDomLocked || lockState === "Confirmed" || lockState === "Suspect" || lockState === "Releasing";
      wasDomLocked = false;
      lockAttemptId += 1;
      activeLockRequestId = 0;
      firstNonzeroGuardPending = false;
      lockGraceUntilMs = 0;
      lastLockedClientX = null;
      lastLockedClientY = null;
      zeroRelStreamStartMs = 0;
      mbt.mc_cam_pointer_lock(false, now);
      if (programmaticExitInFlight || isAnyModalOpen() || !playing) {
        programmaticExitInFlight = false;
        lastReleaseReason = "Programmatic";
        if (!zombieSuspected) lockState = "None";
      } else if (hadLock) {
        resetInputOwnership("pointerlock_drop");
        if (!document.hasFocus() || document.visibilityState === "hidden") {
          lastReleaseReason = "Unexpected";
          if (!zombieSuspected) lockState = "None";
        } else {
          // Observed Escape / browser unlock: enforce 1250 ms reacquisition cooldown and 220 ms pause guard.
          lastReleaseReason = "Escape";
          escapeCooldownUntilMs = Math.max(escapeCooldownUntilMs, now + ESCAPE_REACQUIRE_COOLDOWN_MS);
          escapePauseGuardUntilMs = Math.max(escapePauseGuardUntilMs, now + ESCAPE_PAUSE_GUARD_MS);
          lockState = "None";
        }
      } else if (!zombieSuspected) {
        lockState = "None";
      }
    }
    syncLookHint();
    syncInputRecoveryHint();
  });

  document.addEventListener("pointerlockerror", () => {
    pendingVoidLock = false;
    voidLockAbandonedUntilSettled = false;
    clearLockTimer();
    if (!zombieSuspected) lockState = "None";
    syncLookHint();
    syncInputRecoveryHint();
  });

  document.addEventListener("visibilitychange", () => {
    if (document.visibilityState === "hidden") {
      if (isDomPointerLocked()) demoteLockToSuspect("visibility_hidden");
      else resetInputOwnership("visibility_hidden");
    } else if (isDomPointerLocked() && zombieSuspected) {
      syncInputRecoveryHint();
    }
  });
  window.addEventListener("pagehide", () => { resetInputOwnership("pagehide"); });
  window.addEventListener("blur", () => {
    if (isDomPointerLocked()) demoteLockToSuspect("window_blur");
    else resetInputOwnership("window_blur");
  });

  // Parent launcher acknowledged save & exit handshake (`SC2-NAV-013`, `R1-05`)
  window.addEventListener("message", async (e) => {
    const selfOrigin = window.location.origin && window.location.origin !== "null" ? window.location.origin : "";
    if (!selfOrigin || e.origin !== selfOrigin) return;
    if (!window.parent || window.parent === window || e.source !== window.parent) return;
    const msg = e.data;
    if (!msg || typeof msg !== "object" || msg.type !== "selunecraft:request-exit") return;
    const hasValidReqId = (typeof msg.requestId === "number" && Number.isFinite(msg.requestId)) ||
      (typeof msg.requestId === "string" && msg.requestId.length > 0);
    if (!hasValidReqId) return;
    const requestId = msg.requestId;
    resetInputOwnership("iframe_exit_request", { exitLock: true });
    let outcome = "failed";
    let saveRev = 0;
    let error = "";
    const t0 = performance.now();
    try {
      const host = mbtHost();
      if (host && typeof host.requestLauncherExitAsync === "function") {
        const raw = await host.requestLauncherExitAsync(JSON.stringify({
          requestId,
          discard: Boolean(msg.discard),
        }));
        const parsed = safeJson(raw, null);
        if (!parsed || typeof parsed !== "object") {
          outcome = "failed";
          error = "malformed_exit_response";
        } else if (parsed.saved === true && (parsed.outcome === "saved" || parsed.outcome === "clean")) {
          outcome = parsed.outcome;
          saveRev = typeof parsed.saveRev === "number" ? parsed.saveRev : (typeof parsed.rev === "number" ? parsed.rev : 0);
          if (outcome === "saved" && !(saveRev > 0)) {
            outcome = "failed";
            error = "missing_committed_rev";
          }
        } else {
          outcome = "failed";
          saveRev = typeof parsed.rev === "number" ? parsed.rev : 0;
          error = parsed.error || "save_failed";
        }
      } else if (!worldEnteredOrLoaded) {
        outcome = "clean";
        saveRev = 0;
      } else {
        outcome = "failed";
        error = "host_save_bridge_unavailable";
      }
    } catch (err) {
      outcome = "failed";
      error = err?.message || String(err);
    } finally {
      lastSaveMs = Number((performance.now() - t0).toFixed(2));
    }
    const saved = outcome === "saved" || outcome === "clean";
    try {
      window.parent.postMessage({
        type: "selunecraft:exit-ready",
        requestId,
        outcome,
        saved,
        saveRev,
        rev: saveRev,
        ...(error ? { error } : {}),
      }, selfOrigin);
    } catch {}
  });

  // Primary PointerEvent input pipeline (`pointerdown` / `pointermove` + `getCoalescedEvents` / `pointerup` / `pointercancel` / `lostpointercapture`)
  els.canvas.addEventListener("contextmenu", (e) => e.preventDefault());
  els.canvas.addEventListener("pointerdown", (e) => {
    lastPointerEventTimeStamp = e.timeStamp;
    handleCanvasPointerDown(e, false);
  });
  window.addEventListener("pointermove", (e) => {
    lastPointerEventTimeStamp = e.timeStamp;
    handlePointerMove(e, false);
  });
  window.addEventListener("pointerup", (e) => {
    lastPointerEventTimeStamp = e.timeStamp;
    handlePointerUp(e, false);
  });
  window.addEventListener("pointercancel", (e) => {
    if (activePointerId !== null && (e.pointerId === undefined || e.pointerId === activePointerId)) {
      releaseUnlockedPointer("pointercancel", { clearCombat: true });
    } else {
      setBreakHeld(false, true);
    }
  });
  els.canvas.addEventListener("lostpointercapture", (e) => {
    if (activePointerId !== null && (e.pointerId === undefined || e.pointerId === activePointerId)) {
      releaseUnlockedPointer("lostpointercapture", { clearCombat: true });
    }
  });

  window.addEventListener("wheel", (e) => { if (playing && state && !isAnyModalOpen()) selectSlot((state.slot || 0) + (e.deltaY > 0 ? 1 : -1)); });

  // Capture-phase Escape 220 ms pause-routing guard & Zombie Recovery hotkey (`SC2-NAV-010`, `SC2-NAV-011`)
  window.addEventListener("keydown", (e) => {
    const now = performance.now();
    if (e.code === "Escape" && playing && !isAnyModalOpen()) {
      if (isDomPointerLocked() || isEffectivePointerLocked()) {
        escapePauseGuardUntilMs = Math.max(escapePauseGuardUntilMs, now + ESCAPE_PAUSE_GUARD_MS);
        escapeCooldownUntilMs = Math.max(escapeCooldownUntilMs, now + ESCAPE_REACQUIRE_COOLDOWN_MS);
        e.preventDefault();
        e.stopImmediatePropagation();
        return;
      }
      if (now < escapePauseGuardUntilMs) {
        e.preventDefault();
        e.stopImmediatePropagation();
        return;
      }
    }
    if (e.code === "Backquote" && !e.repeat && !e.ctrlKey && !e.metaKey && !e.altKey && playing && !isAnyModalOpen() && !isTextEditableElement(document.activeElement)) {
      e.preventDefault();
      e.stopImmediatePropagation();
      runInUserGesture(() => {
        if (lockState === "Suspect" || needsRecoveryGesture) {
          performZombieRecovery("hotkey_backquote", true);
        } else if (!isDomPointerLocked()) {
          try { els.canvas?.focus?.({ preventScroll: true }); } catch {}
          requestCanvasPointerLock();
        }
      });
    }
  }, true);

  const GAMEPLAY_SAVE_KEYS = new Set([
    "KeyW", "KeyA", "KeyS", "KeyD", "ArrowUp", "ArrowDown", "ArrowLeft", "ArrowRight",
    "Space", "KeyP", "KeyI", "KeyJ", "KeyK", "KeyL", "KeyT", "KeyF", "KeyQ", "KeyR",
    "Digit1", "Digit2", "Digit3", "Digit4", "Digit5", "Digit6", "Digit7", "Digit8", "Digit9",
  ]);
  window.addEventListener("keydown", (e) => {
    if (isMenuModalOpen()) return;
    if (document.activeElement === els.seedInput) { if (e.key === "Enter") runInUserGesture(() => enterWorld(true)); return; }
    if (isTextEditableElement(document.activeElement)) return;
    const code = e.code;
    if (code === "KeyB" && !ui?.isModalOpen() && !isOverlayVisible()) { e.preventDefault(); if (!e.repeat) toggleBenchDrawer(); return; }
    if (code === "Escape") {
      if (e.repeat) return;
      if (performance.now() < escapePauseGuardUntilMs && !ui?.activeScreen) return;
      if (ui?.activeScreen) runInUserGesture(() => ui.closeScreen());
      return;
    }
    if (code === "KeyE" && !e.metaKey && !e.altKey && (playing || ui?.activeScreen)) {
      e.preventDefault();
      if (e.repeat) return;
      if (ui?.activeScreen) runInUserGesture(() => ui.closeScreen());
      else if (!ui?.deathShown && !isOverlayVisible()) { resetInputOwnership("open_inv_key", { exitLock: true }); ui?.openScreen("inventory"); }
      return;
    }
    if (!playing || isAnyModalOpen()) return;
    const hasBrowserMod = Boolean(e.ctrlKey || e.metaKey || e.altKey);
    if (e.metaKey || e.altKey) return;
    if (e.ctrlKey && (code === "KeyR" || code === "KeyT" || code === "KeyF" || code === "KeyM" || code.startsWith("Digit"))) return;
    if (!hasBrowserMod && GAMEPLAY_SAVE_KEYS.has(code)) {
      markUserSessionActive();
      if (document.activeElement && document.activeElement !== els.canvas && document.activeElement.tagName === "BUTTON") {
        try { document.activeElement.blur(); } catch {}
      }
    }
    if (code === "Space" && !hasBrowserMod) e.preventDefault();
    if (code === "KeyT") { e.preventDefault(); if (!e.repeat) toggleDayNight(); return; }
    if (code === "KeyW" && !e.repeat && !hasBrowserMod) {
      const now = performance.now();
      if (now - lastWPressMs <= DOUBLE_TAP_SPRINT_MS) doubleTapSprintActive = true;
      lastWPressMs = now;
    }
    keys.add(code);
    if (e.repeat) return;
    if (code === "KeyF") { if (currentGameMode === "survival") showToast("Flight is disabled in Survival mode", 1500); else pendingToggleFly = true; }
    else if (code === "KeyP" && !hasBrowserMod) { e.preventDefault(); runInUserGesture(() => doUseOrPlace()); }
    else if (code === "KeyQ") { e.preventDefault(); if (mbt.mc_drop_selected(Boolean(e.ctrlKey)) > 0) { markUserSessionActive(); audio.playUiClick(); ui?.fetchInventory(); ui?.renderHotbar(null, state?.slot || 0, currentGameMode); } }
    else if (code === "KeyR") requestWorldRegenerate(true);
    else if (code === "KeyU" && !hasBrowserMod) {
      e.preventDefault();
      runInUserGesture(() => forceEnableMusicAction({ lockPointer: false }));
    }
    else if (code === "KeyM") { e.preventDefault(); runInUserGesture(() => toggleAudioMute()); }
    else if (code.startsWith("Digit")) { const n = Number(code.slice(5)); if (n >= 1 && n <= 9) selectSlot(n - 1); }
  });
  window.addEventListener("keyup", (e) => {
    keys.delete(e.code);
    if (e.code === "KeyW") doubleTapSprintActive = false;
  });
}

function stepSimulation(dtSec) {
  const nowMs = performance.now();
  let fwd = 0, strafe = 0, vert = 0, jump = false, extra = 0;
  const modalOpen = isAnyModalOpen();
  const simActive = playing && !isMenuModalOpen();
  const isFlying = Boolean(state?.flying), canMove = simActive && !modalOpen;

  if (modalOpen && !prevModalOpen) {
    resetInputOwnership("modal_open");
  }
  prevModalOpen = modalOpen;

  if (playing && !modalOpen && isDomPointerLocked() && (!document.hasFocus() || document.visibilityState === "hidden")) {
    if (lockState !== "Suspect") demoteLockToSuspect("focus_lost_while_locked");
  }

  let movingHoriz = false;
  if (canMove) {
    if (keys.has("KeyW") || keys.has("ArrowUp")) { fwd += 1; movingHoriz = true; }
    if (keys.has("KeyS") || keys.has("ArrowDown")) { fwd -= 1; movingHoriz = true; }
    if (keys.has("KeyD") || keys.has("ArrowRight")) { strafe += 1; movingHoriz = true; }
    if (keys.has("KeyA") || keys.has("ArrowLeft")) { strafe -= 1; movingHoriz = true; }
    if (keys.has("Space")) { vert += 1; jump = true; }
    if (keys.has("ShiftLeft") || keys.has("ShiftRight")) { if (isFlying) vert -= 1; else extra |= INPUT_SNEAK; }
    if (keys.has("KeyC") && !isFlying) extra |= INPUT_SNEAK;
    if (((keys.has("ControlLeft") || keys.has("ControlRight")) || (doubleTapSprintActive && keys.has("KeyW"))) && !isFlying) {
      extra |= INPUT_SPRINT;
    }
    // Held keyboard-look fallback (I/J/K/L) works independently of pointer delivery (`SC2-NAV-005`).
    const keyYaw = (keys.has("KeyL") ? 1 : 0) - (keys.has("KeyJ") ? 1 : 0);
    const keyPitch = (keys.has("KeyK") ? 1 : 0) - (keys.has("KeyI") ? 1 : 0);
    if (keyYaw !== 0 || keyPitch !== 0) {
      const accepted = mbt.mc_cam_mouse_delta(keyYaw * dtSec * 840.0, keyPitch * dtSec * 660.0, false, nowMs, settings.sensitivity, Boolean(settings.invertY));
      if (accepted) {
        lastSampleMs = nowMs;
        lastEligibleLookMs = nowMs;
      }
    }
    updateStallMonitor(nowMs, movingHoriz);
  } else {
    stallTimerStartMs = 0;
  }

  // Head-bob & sprint FOV use actual prior-frame displacement (`SC2-SFX-001`).
  const invDt = dtSec > 0.0001 ? 1 / dtSec : 60;
  const prevHoriz = lastHorizStep;
  const prevHorizSpeed = lastStepDtSec > 0.0001 ? prevHoriz / lastStepDtSec : 0;
  const prevVy = lastEstVy;
  const sprintingNow = canMove && !isFlying && Boolean(state?.sprinting || (extra & INPUT_SPRINT)) && prevHorizSpeed > 1.0;
  camMotion = mbt.mc_cam_step(dtSec, canMove, Boolean(state?.onGround ?? true), isFlying, Boolean(state?.inWater), sprintingNow, prevHorizSpeed, prevVy, settings.fov);
  const yaw = safeFinite(mbt.mc_cam_yaw(), 0);
  const pitch = safeFinite(mbt.mc_cam_pitch(), 0);
  updateUnwrappedYaw(yaw);
  const toggleFly = pendingToggleFly;
  pendingToggleFly = false;

  if (typeof audio?.beginFrame === "function") {
    audio.beginFrame(frameSeq, inputEpoch);
  }
  const t0 = performance.now();
  const raw = mbt.mc_step(simActive ? dtSec : 0.0, fwd, strafe, vert, yaw, pitch, jump, toggleFly, simActive ? TIME_SPEED : -1.0, extra);
  mbt.mc_telemetry_push(2, performance.now() - t0);
  state = JSON.parse(raw);

  // SC2-SFX-006 / R1-08: Publish current-frame listener pose with actual frameSeq & epoch
  // BEFORE all audio effects and WITHOUT pre-sanitizing invalid coordinates!
  const rawEyeY = typeof state.eyeY === "number" ? state.eyeY : (typeof state.y === "number" ? state.y + 1.62 : NaN);
  audio.updateListener(state.x, rawEyeY, state.z, yaw, pitch, { frameSeq, epoch: inputEpoch });

  skyState = safeJson(mbt.mc_sky(), skyState);
  miningState = safeJson(mbt.mc_mining_progress(), null);
  const rawAudioEvents = mbt.mc_audio_events();
  const parsedAudioEvents = safeJson(rawAudioEvents, null);
  const engineEmittedMineCue = Array.isArray(parsedAudioEvents) && parsedAudioEvents.some((ev) => typeof ev?.cue === "string" && ev.cue.startsWith("mine_"));

  if (miningState?.active) {
    const targetKey = Array.isArray(miningState.pos)
      ? miningState.pos.join(",")
      : (state?.hit ? `${state.bx},${state.by},${state.bz}` : "");
    if (targetKey !== lastMiningTargetKey) {
      lastMiningTargetKey = targetKey;
      lastBreakStage = -1;
    }
    if (miningState.stage > lastBreakStage) {
      lastBreakStage = miningState.stage;
      animateAction("mine");
      if (!engineEmittedMineCue) {
        audio.playBreak(
          state?.hitBlock || 3,
          state?.hit ? { x: state.bx + 0.5, y: state.by + 0.5, z: state.bz + 0.5 } : null,
          { gain: miningState.stage === 0 ? 0.55 : 0.62, playbackRate: 0.86 + miningState.stage * 0.09, stage: miningState.stage },
        );
      }
    }
  } else {
    lastBreakStage = -1;
    lastMiningTargetKey = "";
  }

  audio.consumeEvents(parsedAudioEvents ?? rawAudioEvents);
  if (typeof state.broken === "number" && state.broken > prevBrokenCount) {
    prevBrokenCount = state.broken; animateAction("mine");
    if (renderer && state.hit) renderer.spawnBreakParticles(state.bx, state.by, state.bz, state.hitBlock || 3);
  }
  if (typeof state.health === "number") { if (state.health < prevHealth) hurtFlashUntil = performance.now() + 260; prevHealth = state.health; }
  if (typeof state.hudMessageSeq === "number" && state.hudMessageSeq > lastHudMessageSeq) {
    lastHudMessageSeq = state.hudMessageSeq;
    if (state.hudMessage) {
      const toastT0 = performance.now();
      showToast(state.hudMessage, 2400, "info", `hud-msg-${state.hudMessageSeq}`);
      const toastT1 = performance.now();
      reportFrameDomDelta(toastT1 - toastT0, toastT1);
    }
  }

  const horizStep = Math.hypot(state.x - prevX, state.z - prevZ), estVy = (state.y - prevY) * invDt;
  const groundBlockId = typeof state.groundBlock === "number" && state.groundBlock > 0 ? state.groundBlock : 1;
  if (!prevOnGround && state.onGround && !state.flying && !state.inWater && estVy < -2.2) audio.playLand(Math.abs(estVy), groundBlockId);
  if (swingTimer > 0) swingTimer = Math.max(0, swingTimer - dtSec * 4.8);
  if (slotPopTimer > 0) slotPopTimer = Math.max(0, slotPopTimer - dtSec * 6.0);
  audio.updateFootsteps(horizStep, { inWater: Boolean(state.inWater), onGround: Boolean(state.onGround), flying: Boolean(state.flying), groundBlockId, active: canMove });

  lastHorizStep = horizStep;
  lastEstVy = estVy;
  lastStepDtSec = dtSec;
  prevX = state.x; prevY = state.y; prevZ = state.z;
  prevOnGround = Boolean(state.onGround); prevInWater = Boolean(state.inWater);
}

function syncJourney() {
  if (!els.journey) return;
  const quest = state?.progression;
  for (const instruction of journeyInstructions) {
    const relevant = quest?.stage === instruction.dataset.journeyStage;
    instruction.classList.toggle("hidden", !relevant);
    if (relevant && instruction.textContent !== quest.hint) instruction.textContent = quest.hint;
  }
  const visible = Boolean(playing && quest && !isAnyModalOpen());
  els.journey.classList.toggle("hidden", !visible);
  if (!visible) return;

  if (els.journeyTitle.textContent !== quest.title) els.journeyTitle.textContent = quest.title;
  if (els.journeyHint.textContent !== quest.hint) els.journeyHint.textContent = quest.hint;
  const hasTarget = Number.isFinite(quest.x) && Number.isFinite(quest.z) && Number.isFinite(quest.distance);
  const distance = hasTarget ? `${Math.round(quest.distance)} m` : "";
  if (els.journeyDistance.textContent !== distance) els.journeyDistance.textContent = distance;
  const bearing = hasTarget ? Math.atan2(state.x - quest.x, quest.z - state.z) + mbt.mc_cam_yaw() : 0;
  els.journey.classList.toggle("has-destination", hasTarget);
  const bearingStr = `${bearing.toFixed(3)}rad`;
  if (bearingStr !== lastJourneyBearingStr) {
    lastJourneyBearingStr = bearingStr;
    els.journey.style.setProperty("--destination-bearing", bearingStr);
  }
}

function tick(now) {
  frameSeq += 1;
  frameDomAccumMs = 0;
  const cpuStart = performance.now(), wallMs = Math.max(0.1, now - lastFrameTs);
  lastFrameTs = now;
  frameWallRing[frameWallIdx] = wallMs;
  frameWallIdx = (frameWallIdx + 1) % RING_SIZE;
  if (frameWallCount < RING_SIZE) frameWallCount += 1;
  mbt.mc_telemetry_push(0, wallMs);
  const dtSec = Math.min(0.05, wallMs / 1000);
  stepSimulation(dtSec);
  const startup = lastRenderStats.loadedChunks < TOTAL_CHUNKS;
  streamDirtyChunks(startup ? 6 : 3, startup ? 6.0 : 3.5);
  if (renderer && state) {
    renderer.stepParticles(dtSec);
    if (state.v3Mode) {
      syncV3ModeUi(true);
      dispatchV3WorkerLoads(4);
    } else {
      syncV3ModeUi(false);
    }
    _renderOpts.yaw = mbt.mc_cam_yaw();
    _renderOpts.pitch = mbt.mc_cam_pitch();
    _renderOpts.fovDeg = camMotion[0];
    _renderOpts.bobX = camMotion[1];
    _renderOpts.bobY = camMotion[2];
    _renderOpts.landingDip = camMotion[3];
    _renderOpts.heldBlockId = getSelectedBlockId();
    _renderOpts.actionKind = actionKind;
    _renderOpts.swingProgress = swingTimer > 0 ? 1 - swingTimer : 0;
    _renderOpts.slotPop = slotPopTimer;
    _renderOpts.sky = skyState;
    _renderOpts.mining = miningState;
    _renderOpts.instancedBatches = v3InstancedBatches;
    lastRenderStats = renderer.render(state, now * 0.001, _renderOpts);
  }
  mbt.mc_telemetry_push(1, Math.max(0.05, performance.now() - cpuStart));
  // Non-DOM ambient/OST audio scheduling runs outside DOM timing (`R1-04` / `N-3`)
  updateAmbientAudio(now);
  const domStart = performance.now();
  syncJourney();
  updateTelemetryPanel(false);
  const domEnd = performance.now();
  reportFrameDomDelta(domEnd - domStart, domEnd);
  requestAnimationFrame(tick);
}

function getInputDebugInfo() {
  const now = performance.now();
  const autosaveTel = typeof mbt.mc_autosave_telemetry === "function"
    ? safeJson(mbt.mc_autosave_telemetry(), null)
    : null;
  return {
    lockState,
    domLocked: isDomPointerLocked(),
    effectiveLocked: isEffectivePointerLocked(),
    rawUnsupportedLatched: Boolean(rawUnsupportedLatched),
    voidLockAbandonedUntilSettled: Boolean(voidLockAbandonedUntilSettled),
    callsIn2s: pruneLockCalls(now),
    escapeCooldownMs: getEscapeCooldownRemainingMs(now),
    inputEpoch,
    frameSeq,
    activeLockRequestId,
    inputOwner: computeInputOwner(),
    focusedSettingsInput: focusedSettingsInput || "",
    zombieDetections,
    recoveryCount,
    stallHintVisible: Boolean(stallHintVisible),
    syntheticDomFallbackUsed: false,
    harnessMode: false,
    yaw: safeFinite(mbt.mc_cam_yaw(), 0),
    unwrappedYaw: safeFinite(unwrappedYaw, 0),
    pitch: safeFinite(mbt.mc_cam_pitch(), 0),
    targetYaw: safeFinite(mbt.mc_cam_target_yaw(), 0),
    targetPitch: safeFinite(mbt.mc_cam_target_pitch(), 0),
    lastSampleMs,
    frameP95Ms: getFrameP95Ms(),
    lastSaveMs,
    autosaveSliceCount: autosaveTel?.sliceCount ?? 0,
    autosaveCommitCount: autosaveTel?.commitCount ?? 0,
    lastAutosaveWorkMs: autosaveTel?.lastWorkMs ?? 0,
    lastAutosaveSliceMs: autosaveTel?.lastSliceMs ?? 0,
    maxAutosaveSliceMs: autosaveTel?.maxSliceMs ?? 0,
    maxAutosaveSlicePerfMs: autosaveTel?.maxSlicePerfMs ?? 0,
    maxFrameDomMs: autosaveTel?.maxFrameDomMs ?? 0,
    maxFrameDomPerfMs: autosaveTel?.maxFrameDomPerfMs ?? 0,
    maxCombinedSaveDomMs: autosaveTel?.maxCombinedSaveDomMs ?? 0,
    maxCombinedSaveDomPerfMs: autosaveTel?.maxCombinedSaveDomPerfMs ?? 0,
    pacingWindowStartPerfMs,
    currentFrameSeq: autosaveTel?.currentFrameSeq ?? frameSeq,
    lastAutosaveDirtyChunks: autosaveTel?.lastDirtyChunks ?? 0,
    lastAutosaveChangedChunks: autosaveTel?.lastChangedChunks ?? 0,
    lastAutosaveCleanChunksSkipped: autosaveTel?.lastCleanChunksSkipped ?? 0,
    lastAutosaveEditedDuringPrep: Boolean(autosaveTel?.lastEditedDuringPrep),
    dirtyChunkCount: typeof mbt.mc_dirty_count === "function" ? mbt.mc_dirty_count() : (state?.dirty ?? 0),
    combatPressLocked: Boolean(state?.combatPressLocked ?? state?.combat_press_locked ?? false),
    biome: typeof state?.biome === "string" && state.biome ? state.biome : "Moonmeadow",
    effectiveBiome: getEffectiveBiome(state),
    skyLight: getRealSkyLight(state),
    x: safeFinite(state?.x, SHRINE_X),
    y: safeFinite(state?.y, SHRINE_Y),
    z: safeFinite(state?.z, SHRINE_Z),
  };
}

function getFrameBudgetTrace() {
  if (typeof mbt.mc_host_frame_budget_trace === "function") {
    try {
      return JSON.parse(mbt.mc_host_frame_budget_trace());
    } catch {
      return { frameDomMsHundredths: [], sliceTrace: [] };
    }
  }
  return { frameDomMsHundredths: [], sliceTrace: [] };
}

function registerDebugReadonly() {
  // Pure read-only telemetry snapshot; zero production fault/mutation hooks exist (`R1-07`).
  window.__selunecraftInputDebug = getInputDebugInfo;
  window.__selunecraftFrameBudgetTrace = getFrameBudgetTrace;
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
      onCloseScreen: () => {
        focusedSettingsInput = "";
        if (playing && !isAnyModalOpen()) {
          try { els.canvas?.focus?.({ preventScroll: true }); } catch {}
          if (!isDomPointerLocked()) requestCanvasPointerLock();
        }
      },
      onRespawn: () => {
        resetInputOwnership("respawn", { clearZombie: true });
        state = JSON.parse(mbt.mc_respawn());
        const rYaw = state.yaw ?? 0.0, rPitch = state.pitch ?? -0.15;
        mbt.mc_cam_set_angles(rYaw, rPitch);
        resetUnwrappedYaw(rYaw);
        prevX = state.x; prevY = state.y; prevZ = state.z;
        lastHorizStep = 0; lastEstVy = 0;
        prevHealth = state.health ?? 20; ui.updateDeathScreen(false);
        syncAudioListener(state, rYaw, rPitch);
        showToast("Respawned at the Moonstone Shrine", 1800);
      },
      onToast: showToast,
    });
    bindEvents(); initWorld(initialSeed, launch); probeShippedWasmGcArtifact(); syncResumeSaveButton();
    registerDebugReadonly();
    initialized = true;
    if (els.btnPlay) { els.btnPlay.disabled = false; els.btnPlay.removeAttribute("aria-disabled"); els.btnPlay.textContent = "Enter World"; }
    els.errorRecovery?.classList.add("hidden");
    els.statusBanner.textContent = "Ready · 602,112 voxels · 9-Pass WebGL2 · 26-Cue Studio Audio";
    if (launch.openBench) toggleBenchDrawer(true);
    if (launch.autostart) enterWorld(false, { passiveAutostart: true });

    window.__SELUNECRAFT__ = {
      ready: true, version: "2.0",
      getState: () => state, getSky: () => skyState, getRenderStats: () => lastRenderStats, getLastMicroBench: () => lastMicroBench,
      getEntities: () => (typeof mbt.mc_entities === "function" ? Array.from(mbt.mc_entities()) : []),
      getCamera: () => ({ yaw: mbt.mc_cam_yaw(), pitch: mbt.mc_cam_pitch(), targetYaw: mbt.mc_cam_target_yaw(), targetPitch: mbt.mc_cam_target_pitch() }),
      getAudioDebug: () => audio.getDebugInfo(), getOstInfo: () => audio.getOstInfo(),
      getInputDebug: getInputDebugInfo,
      setOstMode: (mode) => { const r = audio.setOstMode(mode); syncOstPanel(); return r; },
      selectOstTrack: (idOrIdx, opts) => { const r = audio.selectOstTrack(idOrIdx, opts); syncOstPanel(); return r; },
      initAudioGraph: () => audio.initGraph(), toggleBench: toggleBenchDrawer, toggleTime: toggleDayNight,
      runMicroBench: runMoonBitMicroBench, breakBlock: doBreak, placeBlock: doPlace,
      openScreen: (name, pos) => { resetInputOwnership("open_screen", { exitLock: true }); return ui.openScreen(name, pos); },
      closeScreen: () => ui.closeScreen(),
      saveWorld: async () => {
        const t0 = performance.now();
        try { return await mbtHost()?.saveWorldAsync?.("force"); }
        finally { lastSaveMs = Number((performance.now() - t0).toFixed(2)); }
      },
      buildSavePayload, loadWorldFromJson, syncLoadedWorld, unlockAudioForGesture, forceEnableMusic: forceEnableMusicAction, clearHeldKeys,
      syncResumeButton: syncResumeSaveButton,
      isPlaying: () => playing && !isMenuModalOpen(),
      isContainerOpen: () => Boolean(ui?.activeScreen),
      requestPointerLock: requestCanvasPointerLock,
      recoverInput: () => runInUserGesture(() => performZombieRecovery("api", true)),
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
      setUsePackedVertices: (v) => renderer?.setUsePackedVertices?.(Boolean(v)),
      setDayLength: (sec) => (typeof mbt.mc_set_day_length === "function" ? safeJson(mbt.mc_set_day_length(sec | 0), null) : null),
      enableV3Mode: (on = true) => {
        const enabled = Boolean(on);
        renderer?.setUsePackedVertices?.(enabled);
        const res = typeof mbt.mc_v3_enable_mode === "function" ? safeJson(mbt.mc_v3_enable_mode(enabled), null) : { v3Mode: enabled };
        if (state) state.v3Mode = Boolean(res?.v3Mode ?? enabled);
        syncV3ModeUi(Boolean(state?.v3Mode));
        let packedBytes = 0;
        let dispatched = 0;
        if (enabled && state) {
          packedBytes = reuploadAllV3ResidentChunks();
          dispatched = dispatchV3WorkerLoads(4);
        } else {
          renderer?.clearPackedSubchunks?.();
        }
        return { ...(res || {}), packedBytes, dispatched, usePackedVertices: Boolean(renderer?.usePackedVertices) };
      },
      pollAndDispatchV3Worker: (maxCount = 4) => dispatchV3WorkerLoads(maxCount),
      streamStep: (x, z) => {
        const px = Number.isFinite(x) ? Number(x) : (state?.x ?? 0);
        const pz = Number.isFinite(z) ? Number(z) : (state?.z ?? 0);
        const res = typeof mbt.mc_v3_stream_step === "function" ? safeJson(mbt.mc_v3_stream_step(px, pz), null) : null;
        let packedBytes = 0;
        if (renderer?.usePackedVertices) {
          packedBytes = uploadV3PackedChunk(Math.floor(px / 16), Math.floor(pz / 16));
        }
        return res ? { ...res, packedBytes } : null;
      },
      v3StreamStep: (x, z) => (typeof mbt.mc_v3_stream_step === "function" ? safeJson(mbt.mc_v3_stream_step(Number(x) || 0, Number(z) || 0), null) : null),
      moveToChunk: (cx, cz) => {
        const icx = cx | 0, icz = cz | 0;
        const moved = typeof mbt.mc_v3_move_to_chunk === "function" ? safeJson(mbt.mc_v3_move_to_chunk(icx, icz), null) : null;
        const packedBytes = uploadV3PackedChunk(icx, icz);
        const vis = typeof mbt.mc_v3_visible_subchunks === "function" ? safeJson(mbt.mc_v3_visible_subchunks(icx, 4, icz), null) : null;
        return { ...(moved || { cx: icx, cz: icz }), packedBytes, visibleSubchunks: vis };
      },
      isChunkPending: (cx, cz) => (typeof mbt.mc_v3_is_pending === "function" ? Boolean(mbt.mc_v3_is_pending(cx | 0, cz | 0)) : false),
      saveChunkToOpfs: async (cx, cz, rev = 1n) => {
        const myEpoch = v3WorldEpoch;
        const myWorldId = v3ActiveWorldId;
        await v3AdapterReadyPromise;
        if (myEpoch !== v3WorldEpoch || myWorldId !== v3ActiveWorldId) return { status: "failed", reason: "stale_world_epoch", worldId: myWorldId };
        if (!v3RegionStore || v3RegionStore.worldId !== myWorldId) return { status: "unavailable", worldId: myWorldId };
        try {
          const raw = typeof mbt.mc_v3_chunk_canonical_bytes === "function" ? mbt.mc_v3_chunk_canonical_bytes(cx | 0, cz | 0) : new Uint8Array(0);
          const bytes = raw instanceof Uint8Array ? raw : new Uint8Array(raw);
          const res = await v3RegionStore.writeChunk(cx | 0, cz | 0, BigInt(rev), bytes);
          if (myEpoch !== v3WorldEpoch || myWorldId !== v3ActiveWorldId) return { status: "failed", reason: "stale_world_epoch", worldId: myWorldId };
          return { ...res, worldId: myWorldId };
        } catch (err) {
          return { status: "failed", reason: "error", error: String(err?.message || err), worldId: myWorldId };
        }
      },
      loadChunkFromOpfs: async (cx, cz) => {
        const myEpoch = v3WorldEpoch;
        const myWorldId = v3ActiveWorldId;
        await v3AdapterReadyPromise;
        if (myEpoch !== v3WorldEpoch || myWorldId !== v3ActiveWorldId) return { found: false, ok: false, reason: "stale_world_epoch", worldId: myWorldId };
        if (!v3RegionStore || v3RegionStore.worldId !== myWorldId) return { found: false, ok: false, reason: "unavailable", worldId: myWorldId };
        try {
          const entry = await v3RegionStore.readChunk(cx | 0, cz | 0);
          if (myEpoch !== v3WorldEpoch || myWorldId !== v3ActiveWorldId) {
            return { found: false, ok: false, reason: "stale_world_epoch", worldId: myWorldId };
          }
          if (!entry || entry.ok === false || entry.found === false) {
            return { found: false, ok: entry?.ok !== false, reason: entry?.reason || "not_found", error: entry?.error || null, worldId: myWorldId };
          }
          return { found: Boolean(entry.found ?? true), ok: true, worldId: myWorldId, revision: entry.revision, byteLength: entry.bytes?.byteLength ?? 0, bytes: entry.bytes };
        } catch (err) {
          return { found: false, ok: false, reason: "error", error: String(err?.message || err), worldId: myWorldId };
        }
      },
      getV3Adapters: () => ({ opfsAvailable: isOpfsAvailable(), regionStoreReady: Boolean(v3RegionStore), worldId: v3ActiveWorldId, worldEpoch: v3WorldEpoch, genWorkerReady: Boolean(v3GenClient?.isAvailable), genSeedLo: v3GenClient?.seedLo ?? 0, genSeedHi: v3GenClient?.seedHi ?? 0 }),
      forgePlaceAndStep: (bx, by, bz, dtMs = 250) => (typeof mbt.mc_v3_forge_place_and_step === "function" ? safeJson(mbt.mc_v3_forge_place_and_step(bx | 0, by | 0, bz | 0, dtMs | 0), null) : null),
      conduitToggle: (bx, by, bz) => (typeof mbt.mc_v3_conduit_toggle === "function" ? safeJson(mbt.mc_v3_conduit_toggle(bx | 0, by | 0, bz | 0), null) : null),
      setInstancedBatches: (batches) => { v3InstancedBatches = Array.isArray(batches) ? batches : []; },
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
