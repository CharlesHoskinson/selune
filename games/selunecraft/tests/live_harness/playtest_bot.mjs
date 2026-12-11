#!/usr/bin/env node
/**
 * SelûneCraft Tier 3 Layer 2 Endurance Bot & Physical Input Verification Tool.
 *
 * CLI:
 *   node playtest_bot.mjs --url <URL> --out <OUT.json>
 *     [--headless] [--ci] [--physical-check] [--duration-sec 60]
 *     [--cue-events <PATH>] [--root-dir <DIR>] [--chromium <BIN>]
 *     [--autoplay-policy <POLICY>] [--seed 42]
 *
 * Executes the 6-phase Layer 2 endurance itinerary on seed 42 (or the 15 s guided
 * physical input check with `--physical-check`), sampling 10 Hz debug state, rAF
 * pacing, LoAF, WebGL renderer, camera tracking error, and diagnostics, and emits
 * structured verdict-ready JSON plus `cueEvents.json`.
 */

import crypto from "node:crypto";
import fs from "node:fs";
import path from "node:path";
import { performance } from "node:perf_hooks";
import { fileURLToPath } from "node:url";
import { launchChromium, sleep } from "./lib/cdp_driver.mjs";
import { startFixtureServer } from "./lib/fixtures_server.mjs";
import { CueTimelineRecorder } from "./lib/sync_markers.mjs";

const BOT_SCHEMA = "selunecraft-live-playtest-bot/1";
const EXPECTED_CUES_DEFAULT = 26;
const MIN_CI_DURATION_SEC = 30;
const TWO_PI = Math.PI * 2;

function evaluateCiDurationGate({ ci, durationSec, thirtySecondChecksExecuted, physicalCheck = false }) {
  const numericDuration = Number(durationSec);
  const validDuration = Number.isFinite(numericDuration) && numericDuration >= MIN_CI_DURATION_SEC;
  if (!ci) {
    return {
      passed: true,
      minDurationSec: MIN_CI_DURATION_SEC,
      durationSec: Number.isFinite(numericDuration) ? numericDuration : 0,
      thirtySecondChecksExecuted: Boolean(thirtySecondChecksExecuted),
      reason: validDuration && thirtySecondChecksExecuted
        ? `Non-CI run executed 30s-gated checks (${numericDuration}s >= ${MIN_CI_DURATION_SEC}s).`
        : `Non-CI run (${Number.isFinite(numericDuration) ? numericDuration : 0}s); 30s-gated checks ${thirtySecondChecksExecuted ? "executed" : "not executed"}.`,
    };
  }
  if (physicalCheck) {
    return {
      passed: false,
      minDurationSec: MIN_CI_DURATION_SEC,
      durationSec: Number.isFinite(numericDuration) ? numericDuration : 0,
      thirtySecondChecksExecuted: false,
      reason: "CI mode cannot run --physical-check (15s live-host mode) in place of >=30s endurance checks.",
    };
  }
  if (!validDuration) {
    return {
      passed: false,
      minDurationSec: MIN_CI_DURATION_SEC,
      durationSec: Number.isFinite(numericDuration) ? numericDuration : 0,
      thirtySecondChecksExecuted: Boolean(thirtySecondChecksExecuted),
      reason: `CI mode requires --duration-sec >= ${MIN_CI_DURATION_SEC} so 30s-gated checks execute; received ${Number.isFinite(numericDuration) ? numericDuration : 0}s.`,
    };
  }
  if (!thirtySecondChecksExecuted) {
    return {
      passed: false,
      minDurationSec: MIN_CI_DURATION_SEC,
      durationSec: numericDuration,
      thirtySecondChecksExecuted: false,
      reason: `CI mode requires 30s-gated checks (autosave slice + adaptive OST switch/crossfade) to execute, but thirtySecondChecksExecuted is false.`,
    };
  }
  return {
    passed: true,
    minDurationSec: MIN_CI_DURATION_SEC,
    durationSec: numericDuration,
    thirtySecondChecksExecuted: true,
    reason: `CI duration gate satisfied (${numericDuration}s >= ${MIN_CI_DURATION_SEC}s, 30s-gated checks executed).`,
  };
}

function parseArgs(argv) {
  const opts = {
    url: null,
    out: null,
    cueEvents: null,
    rootDir: null,
    chromiumBin: null,
    headless: false,
    ci: false,
    physicalCheck: false,
    durationSec: 60,
    autoplayPolicy: "document-user-activation-required",
    seed: 42,
  };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === "--url") opts.url = argv[++i];
    else if (a === "--out") opts.out = argv[++i];
    else if (a === "--cue-events" || a === "--timeline" || a === "--timeline-out") opts.cueEvents = argv[++i];
    else if (a === "--root-dir" || a === "--site-root") opts.rootDir = argv[++i];
    else if (a === "--profile-dir" || a === "--quantum" || a === "--audio-mode") { ++i; }
    else if (a === "--chromium") opts.chromiumBin = argv[++i];
    else if (a === "--headless") opts.headless = true;
    else if (a === "--ci") { opts.ci = true; opts.headless = true; }
    else if (a === "--physical-check") opts.physicalCheck = true;
    else if (a === "--duration-sec") {
      const parsed = Number(argv[++i]);
      opts.durationSec = Number.isFinite(parsed) && parsed > 0 ? parsed : 0;
    } else if (a.startsWith("--duration-sec=")) {
      const parsed = Number(a.slice("--duration-sec=".length));
      opts.durationSec = Number.isFinite(parsed) && parsed > 0 ? parsed : 0;
    }
    else if (a === "--autoplay-policy") opts.autoplayPolicy = argv[++i] || "document-user-activation-required";
    else if (a === "--seed") opts.seed = Number.parseInt(argv[++i], 10) || 42;
    else if (a === "--help" || a === "-h") {
      console.log(
        "Usage: node playtest_bot.mjs --url <URL> --out <OUT.json> [--headless] [--ci] [--physical-check] [--duration-sec 60] [--cue-events <PATH>] [--root-dir <DIR>] [--chromium <BIN>] [--autoplay-policy <POLICY>] [--seed 42]",
      );
      process.exit(0);
    }
  }
  return opts;
}

function normalizeUrlWithSeed(rawUrl, seed) {
  const u = new URL(rawUrl);
  if (!u.searchParams.has("seed")) u.searchParams.set("seed", String(seed));
  if (!u.searchParams.has("mode")) u.searchParams.set("mode", "survival");
  if (!u.searchParams.has("difficulty")) u.searchParams.set("difficulty", "moonmeadow");
  if (!u.searchParams.has("tod")) u.searchParams.set("tod", "day");
  return u.toString();
}

function angularDiffRad(a, b) {
  if (!Number.isFinite(a) || !Number.isFinite(b)) return NaN;
  let d = (a - b) % TWO_PI;
  if (d > Math.PI) d -= TWO_PI;
  if (d < -Math.PI) d += TWO_PI;
  return Math.abs(d);
}

async function sampleDebugSnapshot(page) {
  return page.evalJs(`(() => {
    const gameNowMs = performance.now();
    const audio = typeof window.__selunecraftAudioDebug === "function" ? window.__selunecraftAudioDebug() : null;
    const input = typeof window.__selunecraftInputDebug === "function" ? window.__selunecraftInputDebug() : null;
    const sc = window.__SELUNECRAFT__ || null;
    const state = sc && typeof sc.getState === "function" ? sc.getState() : null;
    const cam = sc && typeof sc.getCamera === "function" ? sc.getCamera() : null;
    const sky = sc && typeof sc.getSky === "function" ? sc.getSky() : null;
    const hudSky = document.getElementById("hud-sky")?.textContent?.trim() || null;
    const enableBtn = document.getElementById("btn-enable-music");
    const unlockBanner = document.getElementById("audio-unlock-banner");
    const ostEnableBtn = document.getElementById("ost-enable-btn");
    const enableMusicAvailable = Boolean(
      (enableBtn && !enableBtn.disabled && !enableBtn.classList.contains("hidden")) ||
      (unlockBanner && !unlockBanner.classList.contains("hidden")) ||
      (ostEnableBtn && !ostEnableBtn.disabled)
    );
    const titleOverlay = document.getElementById("title-overlay");
    const pauseDialog = document.getElementById("sc-dialog-pause");
    const deathDialog = document.getElementById("screen-death") || document.getElementById("sc-dialog-death");
    const playingNow = sc && typeof sc.isPlaying === "function" ? Boolean(sc.isPlaying()) : null;
    const pauseOpen = Boolean(
      (pauseDialog && !pauseDialog.classList.contains("hidden")) ||
      (titleOverlay && !titleOverlay.classList.contains("hidden") && playingNow === false)
    );
    const deathOpen = Boolean(deathDialog && !deathDialog.classList.contains("hidden"));
    const rawEnts = sc && typeof sc.getEntities === "function" ? sc.getEntities() : null;
    const mobs = [];
    if (Array.isArray(rawEnts)) {
      for (let i = 0; i + 7 < rawEnts.length; i += 8) {
        const kind = rawEnts[i];
        if (kind >= 0 && kind < 10) {
          mobs.push({ kind, x: rawEnts[i + 1], y: rawEnts[i + 2], z: rawEnts[i + 3], hp: rawEnts[i + 6] });
        }
      }
    }
    return {
      gameNowMs,
      audio,
      input,
      fallbackPos: state ? { x: state.x, y: state.y, z: state.z, biome: state.biome, inWater: state.inWater, skyLight: state.skyLight ?? null, broken: state.broken ?? state.brokenCount ?? state.blocksBroken ?? null } : null,
      fallbackCam: cam,
      skyLabel: hudSky || (sky ? (sky.isNight ? "NIGHT" : "DAY") : null),
      isPlaying: playingNow,
      isContainerOpen: sc && typeof sc.isContainerOpen === "function" ? Boolean(sc.isContainerOpen()) : null,
      pauseOpen,
      deathOpen,
      mobs,
      activeElementId: document.activeElement?.id || null,
      activeElementTag: document.activeElement?.tagName || null,
      pointerLockElementId: document.pointerLockElement?.id || null,
      enableMusicAvailable,
    };
  })()`);
}

async function setVolumes(page, { music, ambience, sfx, master = 100 }) {
  return page.evalJs(`(() => {
    const hooks = window.__selunecraftFaultHooks;
    if (hooks && typeof hooks.setAudioVolumes === "function") {
      hooks.setAudioVolumes({ master: ${master}, music: ${music}, ambience: ${ambience}, sfx: ${sfx} });
      return { method: "fault_hook", ok: true };
    }
    const sc = window.__SELUNECRAFT__;
    if (sc && typeof sc.applyHostSettings === "function") {
      sc.applyHostSettings({ volMaster: ${master}, volMusic: ${music}, volAmbience: ${ambience}, volSfx: ${sfx} });
      return { method: "applyHostSettings", ok: true };
    }
    return { method: "none", ok: false };
  })()`);
}

function getPos(snap) {
  const x = snap?.input?.x ?? snap?.fallbackPos?.x ?? NaN;
  const y = snap?.input?.y ?? snap?.fallbackPos?.y ?? NaN;
  const z = snap?.input?.z ?? snap?.fallbackPos?.z ?? NaN;
  return { x, y, z };
}

function getYaw(snap) {
  return snap?.input?.unwrappedYaw ?? snap?.input?.yaw ?? snap?.fallbackCam?.yaw ?? NaN;
}

function wrapPi(rad) {
  let d = (rad + Math.PI) % TWO_PI;
  if (d < 0) d += TWO_PI;
  return d - Math.PI;
}

async function steerToYaw(page, desiredYaw, maxMs = 1500) {
  const deadline = performance.now() + maxMs;
  while (performance.now() < deadline) {
    const s = await sampleDebugSnapshot(page);
    const cur = s?.input?.yaw ?? s?.fallbackCam?.yaw;
    if (!Number.isFinite(cur)) break;
    const diff = wrapPi(desiredYaw - cur);
    if (Math.abs(diff) < 0.14) break;
    const key = diff > 0 ? "KeyJ" : "KeyL";
    const hold = Math.min(260, Math.max(35, Math.round((Math.abs(diff) / 1.8) * 1000)));
    await page.keyDown(key);
    await sleep(hold);
    await page.keyUp(key);
  }
}

async function setPitchTarget(page, desiredPitch, maxMs = 2000) {
  const deadline = performance.now() + maxMs;
  while (performance.now() < deadline) {
    const s = await sampleDebugSnapshot(page);
    const cur = s?.input?.pitch ?? s?.fallbackCam?.pitch;
    if (!Number.isFinite(cur)) break;
    const diff = desiredPitch - cur;
    if (Math.abs(diff) < 0.10) break;
    // KeyI pitches up (+pitch), KeyK pitches down (-pitch)
    const key = diff > 0 ? "KeyI" : "KeyK";
    const hold = Math.min(300, Math.max(40, Math.round((Math.abs(diff) / 1.1) * 1000)));
    await page.keyDown(key);
    await sleep(hold);
    await page.keyUp(key);
  }
}

async function dismissPauseOrDeath(page) {
  const s = await sampleDebugSnapshot(page);
  if (s?.pauseOpen) {
    const btn = (await page.getElementCenter("#btn-play")) || (await page.getElementCenter("#sc-pause-resume"));
    if (btn) await page.click(btn.x, btn.y, { holdMs: 40 });
    await sleep(250);
  }
  if (s?.deathOpen) {
    const btn = (await page.getElementCenter("#btn-respawn")) || (await page.getElementCenter("#sc-death-respawn"));
    if (btn) await page.click(btn.x, btn.y, { holdMs: 40 });
    await sleep(250);
  }
}

async function pollForAudioEvent(page, prevEvents, { timeoutMs = 450, cuePrefix = null } = {}) {
  const deadline = performance.now() + timeoutMs;
  let lastSnap = null;
  while (performance.now() < deadline) {
    const s = await sampleDebugSnapshot(page);
    lastSnap = s;
    const ev = s?.audio?.eventsPlayed ?? 0;
    const cue = String(s?.audio?.lastCue || "");
    if (ev > prevEvents && (!cuePrefix || cue.startsWith(cuePrefix))) {
      return { matched: true, snap: s };
    }
    await sleep(30);
  }
  return { matched: false, snap: lastSnap };
}

function getSkyLight(snap) {
  const sl = snap?.input?.skyLight ?? snap?.fallbackPos?.skyLight ?? null;
  return Number.isFinite(sl) ? sl : null;
}

function getBiome(snap) {
  const raw = snap?.input?.biome ?? snap?.fallbackPos?.biome ?? null;
  const eff = snap?.input?.effectiveBiome ?? raw;
  return {
    raw: raw === null || raw === undefined ? null : String(raw),
    effective: eff === null || eff === undefined ? null : String(eff),
  };
}

function computeCameraStats(cameraSamples) {
  let maxYawTargetErrorRad = 0;
  let maxAbsPitchRad = 0;
  let eligibleYawSamples = 0;
  let pitchViolations = 0;
  let yawViolations = 0;

  for (const s of cameraSamples || []) {
    if (Number.isFinite(s.pitch)) {
      const ap = Math.abs(s.pitch);
      if (ap > maxAbsPitchRad) maxAbsPitchRad = ap;
      if (ap > 1.5401) pitchViolations++;
    }
    if (Number.isFinite(s.yaw) && Number.isFinite(s.targetYaw)) {
      eligibleYawSamples++;
      const err = angularDiffRad(s.yaw, s.targetYaw);
      if (err > maxYawTargetErrorRad) maxYawTargetErrorRad = err;
      if (err > 1e-4) yawViolations++;
    }
  }

  return {
    totalSamples: (cameraSamples || []).length,
    eligibleYawSamples,
    maxYawTargetErrorRad: Number(maxYawTargetErrorRad.toExponential(4)),
    maxAbsPitchRad: Number(maxAbsPitchRad.toFixed(5)),
    yawWithin1e4: eligibleYawSamples > 0 ? yawViolations === 0 : null,
    yawViolations,
    pitchWithinBounds: (cameraSamples || []).length > 0 ? pitchViolations === 0 : null,
    pitchViolations,
  };
}

/**
 * Guided 15 s physical input check (--physical-check).
 * Records ONLY browser-received motion counts, lock state, and yaw.
 * Never captures microphone input or arbitrary typed text.
 */
async function runPhysicalCheck(page, opts) {
  if (opts.headless) {
    return {
      ran: false,
      status: "UNSUPPORTED_ENV",
      reason: "--physical-check requires headed live host execution (cannot run under --headless)",
      segments: {},
    };
  }

  // Install a lightweight motion counter that records ONLY event counts (zero key content)
  await page.evalJs(`(() => {
    window.__SC_PHYS_COUNTER__ = { pointerMoveCount: 0, mouseMoveCount: 0, nonzeroDeltaCount: 0 };
    window.addEventListener("pointermove", (e) => {
      window.__SC_PHYS_COUNTER__.pointerMoveCount++;
      if ((e.movementX || 0) !== 0 || (e.movementY || 0) !== 0) {
        window.__SC_PHYS_COUNTER__.nonzeroDeltaCount++;
      }
    }, { passive: true });
    window.addEventListener("mousemove", () => {
      window.__SC_PHYS_COUNTER__.mouseMoveCount++;
    }, { passive: true });
  })()`);

  const measureSegment = async (name, promptText, durationMs) => {
    process.stderr.write(`\n[PHYSICAL-CHECK] ${name} (${(durationMs / 1000).toFixed(1)}s): ${promptText}\n`);
    await page.evalJs("window.__SC_PHYS_COUNTER__ = { pointerMoveCount: 0, mouseMoveCount: 0, nonzeroDeltaCount: 0 };");
    const startSnap = await sampleDebugSnapshot(page);
    const lockTransitions = [];
    let prevLock = `${startSnap?.input?.domLocked}/${startSnap?.input?.effectiveLocked}`;
    const startMs = performance.now();
    while (performance.now() - startMs < durationMs) {
      await sleep(150);
      const s = await sampleDebugSnapshot(page);
      const curLock = `${s?.input?.domLocked}/${s?.input?.effectiveLocked}`;
      if (curLock !== prevLock) {
        lockTransitions.push({
          tMs: Math.round(performance.now() - startMs),
          domLocked: s?.input?.domLocked ?? null,
          effectiveLocked: s?.input?.effectiveLocked ?? null,
          lockState: s?.input?.lockState ?? null,
        });
        prevLock = curLock;
      }
    }
    const endSnap = await sampleDebugSnapshot(page);
    const counts = await page.evalJs("window.__SC_PHYS_COUNTER__");
    const startYaw = getYaw(startSnap);
    const endYaw = getYaw(endSnap);
    return {
      durationMs,
      pointerMoveCount: counts?.pointerMoveCount ?? 0,
      mouseMoveCount: counts?.mouseMoveCount ?? 0,
      nonzeroDeltaCount: counts?.nonzeroDeltaCount ?? 0,
      startDomLocked: startSnap?.input?.domLocked ?? Boolean(startSnap?.pointerLockElementId),
      endDomLocked: endSnap?.input?.domLocked ?? Boolean(endSnap?.pointerLockElementId),
      startEffectiveLocked: startSnap?.input?.effectiveLocked ?? null,
      endEffectiveLocked: endSnap?.input?.effectiveLocked ?? null,
      lockStateEnd: endSnap?.input?.lockState ?? null,
      lockTransitions,
      yawStartRad: Number.isFinite(startYaw) ? Number(startYaw.toFixed(4)) : null,
      yawEndRad: Number.isFinite(endYaw) ? Number(endYaw.toFixed(4)) : null,
      yawDeltaRad: Number.isFinite(startYaw) && Number.isFinite(endYaw) ? Number((endYaw - startYaw).toFixed(4)) : null,
    };
  };

  // Focus the game canvas via trusted click before guided comparison
  try {
    await page.clickSelector("#gl-canvas");
  } catch {
    // ignore if overlay active
  }
  await sleep(300);

  const touchpadAlone = await measureSegment(
    "1/4 Touchpad Alone",
    "Move the laptop touchpad smoothly with NO keyboard keys held.",
    4000,
  );
  const wPlusTouchpad = await measureSegment(
    "2/4 Physical W + Touchpad",
    "Hold physical W while moving the laptop touchpad.",
    4000,
  );
  const wPlusMouse = await measureSegment(
    "3/4 Physical W + External Mouse",
    "Hold physical W while moving the external mouse.",
    4000,
  );
  const focusRecovery = await measureSegment(
    "4/4 Compositor Focus Interruption + Recovery",
    "Briefly switch focus away and back (or trigger compositor focus blip), then perform one recovery click/look.",
    3000,
  );

  const touchpadSuppressedUnderW =
    touchpadAlone.nonzeroDeltaCount > 0 && wPlusTouchpad.nonzeroDeltaCount === 0;
  const externalMouseWorked = wPlusMouse.nonzeroDeltaCount > 0 || Math.abs(wPlusMouse.yawDeltaRad || 0) > 0.05;
  const recoveryWorked = focusRecovery.nonzeroDeltaCount > 0 || Math.abs(focusRecovery.yawDeltaRad || 0) > 0.02;

  const passed =
    (touchpadAlone.nonzeroDeltaCount > 0 || externalMouseWorked) &&
    (wPlusTouchpad.nonzeroDeltaCount > 0 || externalMouseWorked) &&
    recoveryWorked;

  return {
    ran: true,
    status: passed ? "PASS" : "FAIL",
    reason: touchpadSuppressedUnderW
      ? "Touchpad suppressed while holding physical W (host DWT limit observed); external mouse fallback recorded."
      : (passed ? "Physical input comparison and compositor focus recovery observed." : "Insufficient browser-received physical motion or recovery yaw."),
    touchpadSuppressedUnderW,
    externalMouseWorked,
    recoveryWorked,
    segments: {
      touchpadAlone,
      wPlusTouchpad,
      wPlusMouse,
      focusRecovery,
    },
  };
}

/**
 * Run the 6-phase Layer 2 endurance itinerary.
 */
async function runEnduranceBot(opts) {
  const rawDurationSec = Number(opts.durationSec);
  const effectiveDurationSec = Number.isFinite(rawDurationSec) && rawDurationSec > 0 ? rawDurationSec : 0;
  if (opts.ci && (opts.physicalCheck || effectiveDurationSec < MIN_CI_DURATION_SEC)) {
    const preflightGate = evaluateCiDurationGate({
      ci: true,
      durationSec: effectiveDurationSec,
      thirtySecondChecksExecuted: false,
      physicalCheck: Boolean(opts.physicalCheck),
    });
    const report = {
      schema: BOT_SCHEMA,
      timestamp: new Date().toISOString(),
      url: opts.url || null,
      seed: opts.seed,
      durationSec: effectiveDurationSec,
      minCiDurationSec: MIN_CI_DURATION_SEC,
      thirtySecondChecksExecuted: false,
      ciDurationGatePassed: false,
      thirtySecondChecks: {
        minDurationSec: MIN_CI_DURATION_SEC,
        executed: false,
        phase5AdaptiveOstCheckExecuted: false,
        autosaveRequired: false,
        autosaveObservedOk: false,
        adaptiveSwitchRequired: false,
        adaptiveSwitchOk: false,
      },
      mode: opts.physicalCheck ? "physical_check" : "ci_headless",
      subgates: {
        ciDurationMin: { status: "FAIL", reason: preflightGate.reason },
      },
      diagnostics: {
        consoleErrors: [],
        pageErrors: [],
        httpErrors: [],
        cspViolations: [],
        unintendedErrorCount: 0,
      },
      failureReason: preflightGate.reason,
      overallPassed: false,
    };
    writeJson(opts.out, report);
    return report;
  }

  let ownServer = null;
  let targetUrl = opts.url;
  if (!targetUrl) {
    const defaultRoot = opts.rootDir
      ? path.resolve(opts.rootDir)
      : path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../..");
    ownServer = await startFixtureServer({ rootDir: defaultRoot });
    targetUrl = ownServer.gameUrl;
  }
  const normalizedUrl = normalizeUrlWithSeed(targetUrl, opts.seed);
  const scale = Math.max(6, effectiveDurationSec) / 60;
  const scaledMs = (baseSec) => Math.max(400, Math.round(baseSec * 1000 * scale));

  const timeline = new CueTimelineRecorder({ seed: opts.seed, url: normalizedUrl });
  const browser = await launchChromium({
    headless: opts.headless,
    ci: opts.ci,
    autoplayPolicy: opts.autoplayPolicy,
    chromiumBin: opts.chromiumBin,
  });

  let samplerTimer = null;
  const samples10Hz = [];
  const rawBiomesSeen = new Set();
  const effectiveBiomesSeen = new Set();
  const ostActiveIdsSeen = new Set();
  let maxLegacyBedGainAfterOst = 0;
  let maxListenerOrderViolations = 0;
  let minUnderwaterCutoffHz = null;
  let sawUnderwater = false;
  let sawLowOpenAir = false;
  let lowOpenAirSelectedCaveOst = false;
  let sawActualCave = false;
  let unexplainedLockDrops = 0;
  let prevEffectiveLocked = false;
  let intentionalUnlockWindowUntil = 0;

  try {
    const page = await browser.openPage({ width: 1280, height: 720, installObservers: true, installHarnessHooks: true });
    try {
      await page.send("Network.enable", {
        maxTotalBufferSize: 64 * 1024 * 1024,
        maxResourceBufferSize: 32 * 1024 * 1024,
      });
    } catch {}
    const browserServedAppShas = new Set();
    const fallbackServedAppShas = new Set();
    const pendingAppReqIds = new Set();
    const pendingAppHashJobs = [];
    const unsubAppResp = page.cdp.on("Network.responseReceived", (p, sid) => {
      if (sid !== page.sessionId || !p?.response) return;
      const url = String(p.response.url || "");
      if (p.response.status >= 200 && p.response.status < 400 && /(?:^|\/)selunecraft_app_mbt\.mjs(?:[?#]|$)/.test(url)) {
        pendingAppReqIds.add(p.requestId);
      }
    });
    const unsubAppFin = page.cdp.on("Network.loadingFinished", (p, sid) => {
      if (sid !== page.sessionId || !pendingAppReqIds.has(p?.requestId)) return;
      pendingAppReqIds.delete(p.requestId);
      const reqId = p.requestId;
      pendingAppHashJobs.push(
        page.send("Network.getResponseBody", { requestId: reqId }, 15000)
          .then((res) => {
            if (!res || typeof res.body !== "string") return;
            const buf = res.base64Encoded ? Buffer.from(res.body, "base64") : Buffer.from(res.body, "utf8");
            if (buf.length > 0) {
              browserServedAppShas.add(crypto.createHash("sha256").update(buf).digest("hex"));
            }
          })
          .catch(() => {})
      );
    });
    const webgl = await page.getWebGLInfo();

    // =========================================================================
    // PHASE 1 (0–4 s): Strict autoplay negative control + trusted entry + 26-cue check
    // =========================================================================
    const p1Rec = timeline.startPhase("phase1_entry", null, { targetWindowSec: [0, 4] });
    timeline.beginExcluded("pre_gesture_negative_control");
    await page.navigate(normalizedUrl);
    await page.waitForCondition(
      "Boolean(window.__SELUNECRAFT__ && window.__SELUNECRAFT__.ready && (!document.getElementById('btn-play') || !document.getElementById('btn-play').disabled))",
      { timeoutMs: 20000 },
    );
    await sleep(600);

    const preGestureSnap = await sampleDebugSnapshot(page);
    const preAudio = preGestureSnap?.audio || {};
    const strictPolicy = opts.autoplayPolicy === "document-user-activation-required";
    const preContextBlocked = preAudio.contextState !== "running";
    const preDeckBlocked = preAudio.ostDeckPlaying !== true && preAudio.musicActive !== true;
    const preMetersQuiet = preAudio.meters?.audible !== true;
    const preGestureNegativeControl = {
      ran: strictPolicy,
      autoplayPolicy: opts.autoplayPolicy,
      passed: strictPolicy
        ? Boolean(preContextBlocked && preDeckBlocked && preMetersQuiet && preGestureSnap.enableMusicAvailable)
        : true,
      contextState: preAudio.contextState ?? null,
      ostDeckPlaying: preAudio.ostDeckPlaying ?? null,
      musicActive: preAudio.musicActive ?? null,
      metersAudible: preAudio.meters?.audible ?? null,
      enableMusicAvailable: preGestureSnap.enableMusicAvailable,
    };

    // Trusted entry click (#btn-play if visible, else canvas center)
    const playBtnBox = await page.getElementCenter("#btn-play");
    if (playBtnBox) {
      await page.click(playBtnBox.x, playBtnBox.y, { holdMs: 50 });
    } else {
      await page.clickSelector("#gl-canvas");
    }
    await sleep(900);

    // If audio still needs explicit Enable Music click, click it via trusted CDP input
    let postEntrySnap = await sampleDebugSnapshot(page);
    if (postEntrySnap?.audio?.ostDeckPlaying !== true && postEntrySnap?.audio?.musicActive !== true) {
      const enableBox =
        (await page.getElementCenter("#btn-enable-music")) ||
        (await page.getElementCenter("#audio-unlock-banner")) ||
        (await page.getElementCenter("#ost-enable-btn"));
      if (enableBox) {
        await page.click(enableBox.x, enableBox.y, { holdMs: 50 });
        await sleep(800);
      }
      postEntrySnap = await sampleDebugSnapshot(page);
    }

    // Re-focus canvas with trusted click
    const canvasCenter = (await page.getElementCenter("#gl-canvas")) || { x: 640, y: 360 };
    await page.click(canvasCenter.x, canvasCenter.y, { holdMs: 40 });
    await sleep(400);

    // Wait up to 2.5 s for cue registry to finish loading
    let registrySnap = await sampleDebugSnapshot(page);
    const regDeadline = Date.now() + 2500;
    while (Date.now() < regDeadline) {
      const a = registrySnap?.audio;
      if (a && a.manifestLoaded && (a.loadedCues >= (a.totalCues || EXPECTED_CUES_DEFAULT))) break;
      await sleep(200);
      registrySnap = await sampleDebugSnapshot(page);
    }

    const regAudio = registrySnap?.audio || {};
    const expectedCues = Number.isFinite(regAudio.totalCues) ? regAudio.totalCues : EXPECTED_CUES_DEFAULT;
    const cueRegistry = {
      manifestLoaded: Boolean(regAudio.manifestLoaded),
      expectedCues,
      totalCues: regAudio.totalCues ?? null,
      loadedCues: regAudio.loadedCues ?? null,
      missingCueIds: Array.isArray(regAudio.missingCueIds) ? regAudio.missingCueIds : [],
      failedDecodeIds: Array.isArray(regAudio.failedDecodeIds) ? regAudio.failedDecodeIds : [],
      fallbackCount: regAudio.fallbackCount ?? null,
      spatialPanningModel: regAudio.graph?.spatialPanningModel ?? null,
      ostTransport: regAudio.ostTransport ?? null,
      ostFullTrackDecodes: regAudio.ostFullTrackDecodes ?? null,
      ostRoutedNodes: regAudio.ostRoutedNodes ?? null,
      preLimiterMasterGain: regAudio.preLimiterMasterGain ?? null,
      downstreamBoost: regAudio.downstreamBoost ?? null,
      limiterThresholdDb: regAudio.limiterThresholdDb ?? null,
      limiterRatio: regAudio.limiterRatio ?? null,
      passed: Boolean(
        regAudio.manifestLoaded === true &&
        regAudio.totalCues === EXPECTED_CUES_DEFAULT &&
        regAudio.loadedCues === EXPECTED_CUES_DEFAULT &&
        (regAudio.missingCueIds?.length ?? 1) === 0 &&
        (regAudio.failedDecodeIds?.length ?? 1) === 0 &&
        (regAudio.fallbackCount ?? 1) === 0 &&
        regAudio.graph?.spatialPanningModel === "equalpower" &&
        regAudio.ostTransport === "unrouted_dual_deck" &&
        regAudio.ostFullTrackDecodes === 0 &&
        regAudio.ostRoutedNodes === 0,
      ),
    };

    timeline.endExcluded(registrySnap?.gameNowMs ?? null);
    timeline.beginActiveMusic({ trackId: regAudio.ostActiveId ?? null, phase: "phase1_entry", gameMonoMs: registrySnap?.gameNowMs ?? null });
    timeline.endPhase(p1Rec, registrySnap?.gameNowMs ?? null, {
      contextState: regAudio.contextState ?? null,
      ostActiveId: regAudio.ostActiveId ?? null,
      ostRouteStatus: regAudio.ostRouteStatus ?? null,
    });

    // Release pointer lock cleanly before keyboard-only Phases 2-5 so Wayland Zombie Lock
    // does not trigger during 40 s of keyboard-only bot traversal (Phase 6a re-acquires and verifies native lock).
    intentionalUnlockWindowUntil = performance.now() + 2000;
    await page.evalJs("document.exitPointerLock?.()");
    await sleep(160);
    await dismissPauseOrDeath(page);

    // If physical-check mode was requested, run the 15 s guided physical comparison right after entry!
    if (opts.physicalCheck) {
      const physicalCheck = await runPhysicalCheck(page, opts);
      const diagnostics = await page.collectDiagnostics();
      const envInfo = {
        ...browser.getEnvironmentInfo(),
        webglRenderer: webgl.renderer,
        webglVendor: webgl.vendor,
        isSoftwareWebGL: webgl.isSoftware,
      };
      const report = {
        schema: BOT_SCHEMA,
        timestamp: new Date().toISOString(),
        url: normalizedUrl,
        seed: opts.seed,
        durationSec: 15,
        minCiDurationSec: MIN_CI_DURATION_SEC,
        thirtySecondChecksExecuted: false,
        ciDurationGatePassed: !opts.ci,
        mode: "physical_check",
        environment: envInfo,
        evidence: {
          physical_host_input: {
            status: physicalCheck.status,
            scope: "guided_15s_live_host",
            reason: physicalCheck.reason,
          },
          trusted_chromium_input: {
            status: "PASS",
            scope: "entry_and_focus",
            reason: "Trusted CDP entry succeeded prior to physical check.",
          },
          in_page_audio_meter: {
            status: preGestureNegativeControl.passed ? "PASS" : "FAIL",
            scope: "pre_gesture_negative_control",
            reason: "Pre-gesture strict autoplay gate checked.",
          },
          reducer_injection: {
            status: "UNSUPPORTED_ENV",
            scope: "not_exercised_in_physical_check",
            reason: "Run fault_suite.mjs for reducer injection scenarios.",
          },
          host_pipewire_pcm: {
            status: "OPEN_HOST_REQUIRED",
            scope: "layer1_external_capture",
            reason: "PCM verification is produced by pw_sink_capture.sh + pure-MoonBit PCM analyzer.",
          },
        },
        preGestureNegativeControl,
        cueRegistry,
        physicalCheck,
        diagnostics,
        overallPassed: physicalCheck.status === "PASS" && diagnostics.pageErrors.length === 0 && diagnostics.cspViolations.length === 0,
      };
      writeJson(opts.out, report);
      return report;
    }

    // Start in-page rAF recording and 10 Hz state sampling
    await page.startRafRecording();
    let samplingBusy = false;
    const recordSample = async () => {
      if (samplingBusy) return;
      samplingBusy = true;
      try {
        const s = await sampleDebugSnapshot(page);
        if (!s) return;
        const pos = getPos(s);
        const b = getBiome(s);
        const a = s.audio || {};
        const inp = s.input || {};
        if (b.raw) rawBiomesSeen.add(b.raw);
        if (b.effective) effectiveBiomesSeen.add(b.effective);
        if (a.ostActiveId) ostActiveIdsSeen.add(a.ostActiveId);
        if (a.ostDeckPlaying && a.ostActiveId) {
          const legGain = Math.max(Number(a.musicDayGain || 0), Number(a.musicNightGain || 0));
          if (legGain > maxLegacyBedGainAfterOst) maxLegacyBedGainAfterOst = legGain;
        }
        if (Number(a.listenerOrderViolations || 0) > maxListenerOrderViolations) {
          maxListenerOrderViolations = Number(a.listenerOrderViolations || 0);
        }
        if (a.eyeUnderwater) {
          sawUnderwater = true;
          if (Number.isFinite(a.underwaterCutoffHz)) {
            if (minUnderwaterCutoffHz === null || a.underwaterCutoffHz < minUnderwaterCutoffHz) {
              minUnderwaterCutoffHz = a.underwaterCutoffHz;
            }
          }
        }
        const skyL = getSkyLight(snap);
        if (Number.isFinite(pos.y) && Number.isFinite(skyL)) {
          if (pos.y < 18 && skyL > 4) {
            sawLowOpenAir = true;
            if (a.ostActiveId === "ost_05_caverns_of_liquid_starlight") {
              lowOpenAirSelectedCaveOst = true;
            }
          }
          if (skyL <= 4) {
            sawActualCave = true;
          }
        }
        const curLocked = Boolean(inp.effectiveLocked);
        if (prevEffectiveLocked && !curLocked && performance.now() > intentionalUnlockWindowUntil) {
          unexplainedLockDrops++;
        }
        prevEffectiveLocked = curLocked;

        samples10Hz.push({
          tSec: timeline.hostOffsetSec(),
          gameNowMs: s.gameNowMs,
          x: Number.isFinite(pos.x) ? Number(pos.x.toFixed(2)) : null,
          y: Number.isFinite(pos.y) ? Number(pos.y.toFixed(2)) : null,
          z: Number.isFinite(pos.z) ? Number(pos.z.toFixed(2)) : null,
          biome: b.raw,
          effectiveBiome: b.effective,
          skyLight: getSkyLight(snap),
          yaw: Number.isFinite(inp.yaw) ? Number(inp.yaw.toFixed(4)) : null,
          unwrappedYaw: Number.isFinite(inp.unwrappedYaw) ? Number(inp.unwrappedYaw.toFixed(4)) : null,
          pitch: Number.isFinite(inp.pitch) ? Number(inp.pitch.toFixed(4)) : null,
          lockState: inp.lockState ?? null,
          domLocked: inp.domLocked ?? null,
          effectiveLocked: inp.effectiveLocked ?? null,
          inputOwner: inp.inputOwner ?? null,
          lastSaveMs: inp.lastSaveMs ?? null,
          ostRouteStatus: a.ostRouteStatus ?? null,
          ostActiveId: a.ostActiveId ?? null,
          ostDesiredId: a.ostDesiredId ?? null,
          ostDeckPlaying: a.ostDeckPlaying ?? null,
          ostDeckTimeSec: Number.isFinite(a.ostDeckTimeSec) ? Number(a.ostDeckTimeSec.toFixed(2)) : null,
          ostSwitchCount: a.ostSwitchCount ?? null,
          sfxReady: a.sfxReady ?? null,
          duckGainDb: a.duckGainDb ?? null,
          eyeUnderwater: a.eyeUnderwater ?? null,
          underwaterCutoffHz: a.underwaterCutoffHz ?? null,
          lastCue: a.lastCue ?? null,
          eventsPlayed: a.eventsPlayed ?? null,
          masterDb: a.meters?.masterDb ?? null,
          sfxDb: a.meters?.sfxDb ?? null,
        });
      } catch {
        // ignore transient sample errors during transitions
      } finally {
        samplingBusy = false;
      }
    };
    samplerTimer = setInterval(() => { void recordSample(); }, 100);

    // =========================================================================
    // PHASE 2 (4–16 s): Sync pulses + isolated SFX (walk >= 8 blocks, swing/hit, mine)
    // =========================================================================
    const p2StartSnap = await sampleDebugSnapshot(page);
    const p2Rec = timeline.startPhase("phase2_isolated_sfx", p2StartSnap?.gameNowMs ?? null, { targetWindowSec: [4, 16] });
    const eventsBeforeP2 = p2StartSnap?.audio?.eventsPlayed ?? 0;

    // 2a. Isolate SFX FIRST (music=0, ambience=0, sfx=100) so sync pulses & isolated baseline
    //     measure against pure silence (< -65 dBFS) without OST interference.
    timeline.endActiveMusic({ reason: "entering_isolated_sfx", gameMonoMs: p2StartSnap?.gameNowMs ?? null });
    timeline.beginExcluded("isolated_sfx_music_zero", p2StartSnap?.gameNowMs ?? null);
    await setVolumes(page, { master: 100, music: 0, ambience: 0, sfx: 100 });
    await sleep(550);
    const isoWindowStartSnap = await sampleDebugSnapshot(page);
    const isoWinStartMs = isoWindowStartSnap?.gameNowMs ?? timeline.estimateGameMonoMs();

    // 2b. Emit 500 ms 1 kHz sync pulse pair cleanly against silence
    const syncPair = await timeline.emitSyncPair(page, { spacingMs: 500, label: "endurance_start", phase: "phase2_isolated_sfx" });

    // 2c. Measure quiet isolated baseline (music=0, ambience=0, sfx=100, player stationary)
    await sleep(320);
    const baseStartSnap = await sampleDebugSnapshot(page);
    await sleep(480);
    const baseEndSnap = await sampleDebugSnapshot(page);
    if (Number.isFinite(baseStartSnap?.gameNowMs) && Number.isFinite(baseEndSnap?.gameNowMs)) {
      timeline.addIsolatedBaselineWindow(baseStartSnap.gameNowMs, baseEndSnap.gameNowMs);
    }

    // 2d. Walk >= 8 blocks using trusted KeyW, stamping exact footstep event times
    let curSnap = await sampleDebugSnapshot(page);
    const walkStartPos = getPos(curSnap);
    let walkDist = 0;
    let lastPos = walkStartPos;
    let lastStepEv = curSnap?.audio?.eventsPlayed ?? 0;
    let footstepsRecorded = 0;
    let walkTicks = 0;
    await page.keyDown("KeyW");
    const walkBudgetMs = scaledMs(4.2);
    const walkStartMs = performance.now();
    while (performance.now() - walkStartMs < walkBudgetMs && (walkDist < 9.0 || footstepsRecorded < 6)) {
      await sleep(45);
      walkTicks++;
      const s = await sampleDebugSnapshot(page);
      const cur = getPos(s);
      if (Number.isFinite(cur.x) && Number.isFinite(lastPos.x)) {
        const seg = Math.hypot(cur.x - lastPos.x, cur.z - lastPos.z);
        walkDist += seg;
        if (walkTicks % 6 === 0 && seg < 0.05) {
          await page.keyPress("Space", { holdMs: 80 });
        }
        lastPos = cur;
      }
      const evNow = s?.audio?.eventsPlayed ?? lastStepEv;
      const cueNow = String(s?.audio?.lastCue || "");
      if (evNow > lastStepEv && cueNow.startsWith("step_")) {
        lastStepEv = evNow;
        footstepsRecorded++;
        timeline.recordCueEvent({
          kind: "footstep",
          cueId: cueNow,
          category: "isolated_sfx",
          phase: "phase2_isolated_sfx",
          gameMonoMs: Number.isFinite(s?.gameNowMs) ? s.gameNowMs - 20 : null,
          audioSnapshot: s?.audio ?? null,
        });
      } else if (evNow > lastStepEv) {
        lastStepEv = evNow;
      }
    }
    await page.keyUp("KeyW");
    await sleep(220);

    // 2e. Air sword swing (`combat_swing`): pitch slightly up so crosshair aims at open sky
    await setPitchTarget(page, 0.45, 700);
    await sleep(100);
    const preSwingSnap = await sampleDebugSnapshot(page);
    const preSwingEv = preSwingSnap?.audio?.eventsPlayed ?? 0;
    await page.click(canvasCenter.x, canvasCenter.y, { button: "left", holdMs: 65 });
    const swingPoll = await pollForAudioEvent(page, preSwingEv, { timeoutMs: 400 });
    const postSwingSnap = swingPoll.snap || (await sampleDebugSnapshot(page));
    timeline.recordCueEvent({
      kind: "air_swing",
      cueId: postSwingSnap?.audio?.lastCue || "combat_swing",
      category: "isolated_sfx",
      phase: "phase2_isolated_sfx",
      gameMonoMs: Number.isFinite(postSwingSnap?.gameNowMs) ? postSwingSnap.gameNowMs - 15 : null,
      audioSnapshot: postSwingSnap?.audio ?? null,
    });
    await sleep(180);

    // 2f. Real mob hit (`hurt_impact`): spot nearest live mob around Moonmeadow, walk into melee range & strike
    await setPitchTarget(page, -0.08, 600);
    let mobHitSnap = null;
    let mobHitCue = null;
    const mobSearchDeadline = performance.now() + scaledMs(3.4);
    while (performance.now() < mobSearchDeadline && mobHitCue !== "hurt_impact") {
      const s = await sampleDebugSnapshot(page);
      const pos = getPos(s);
      const mobs = Array.isArray(s?.mobs) ? s.mobs : [];
      if (mobs.length === 0 || !Number.isFinite(pos.x)) break;
      let nearest = null;
      let bestDist = Infinity;
      for (const m of mobs) {
        const d = Math.hypot(m.x - pos.x, m.z - pos.z);
        if (d < bestDist) { bestDist = d; nearest = m; }
      }
      if (!nearest) break;
      const desiredYaw = Math.atan2(nearest.x - pos.x, nearest.z - pos.z);
      await steerToYaw(page, desiredYaw, 650);
      if (bestDist > 2.4) {
        await page.keyDown("ControlLeft");
        await page.keyDown("KeyW");
        await sleep(Math.min(550, Math.max(180, Math.round((bestDist - 2.0) * 160))));
        await page.keyUp("KeyW");
        await page.keyUp("ControlLeft");
      } else {
        const dy = (nearest.y + 0.6) - (pos.y + 1.62);
        const targetPitch = Math.max(-0.9, Math.min(0.9, Math.atan2(dy, Math.max(0.4, bestDist))));
        await setPitchTarget(page, targetPitch, 450);
        const beforeHit = await sampleDebugSnapshot(page);
        const evBeforeHit = beforeHit?.audio?.eventsPlayed ?? 0;
        await page.click(canvasCenter.x, canvasCenter.y, { button: "left", holdMs: 65 });
        const hitPoll = await pollForAudioEvent(page, evBeforeHit, { timeoutMs: 380 });
        mobHitSnap = hitPoll.snap || (await sampleDebugSnapshot(page));
        mobHitCue = mobHitSnap?.audio?.lastCue || null;
        if (mobHitCue === "hurt_impact") break;
        await sleep(140);
      }
    }
    if (!mobHitSnap) {
      const beforeFallback = await sampleDebugSnapshot(page);
      await page.click(canvasCenter.x, canvasCenter.y, { button: "left", holdMs: 65 });
      const fbPoll = await pollForAudioEvent(page, beforeFallback?.audio?.eventsPlayed ?? 0, { timeoutMs: 350 });
      mobHitSnap = fbPoll.snap || beforeFallback;
      mobHitCue = mobHitSnap?.audio?.lastCue || "combat_swing";
    }
    timeline.recordCueEvent({
      kind: "mob_hit",
      cueId: mobHitCue || "hurt_impact",
      category: "isolated_sfx",
      phase: "phase2_isolated_sfx",
      gameMonoMs: Number.isFinite(mobHitSnap?.gameNowMs) ? mobHitSnap.gameNowMs - 15 : null,
      audioSnapshot: mobHitSnap?.audio ?? null,
    });
    await sleep(180);

    // 2g. Isolated mining: select Stone Pickaxe (Digit2), pitch straight down onto block beneath boots,
    //     capturing contact + >= 2 stages + break reliably regardless of local terrain slope.
    await page.keyPress("Digit2", { holdMs: 40 });
    await setPitchTarget(page, -1.48, 1600);
    await sleep(120);
    const mineInitSnap = await sampleDebugSnapshot(page);
    let lastMineEv = mineInitSnap?.audio?.eventsPlayed ?? 0;
    let lastBroken = mineInitSnap?.fallbackPos?.broken ?? 0;
    let mineContactCount = 0;
    let mineStageCount = 0;
    let mineBreakCount = 0;
    let mineBreakSnap = mineInitSnap;

    await page.mouseDown(canvasCenter.x, canvasCenter.y, { button: "left", buttons: 1 });
    const mineDeadline = performance.now() + scaledMs(4.6);
    while (
      performance.now() < mineDeadline &&
      !(mineContactCount >= 1 && mineStageCount >= 2 && mineBreakCount >= 1)
    ) {
      await sleep(35);
      const s = await sampleDebugSnapshot(page);
      const evNow = s?.audio?.eventsPlayed ?? lastMineEv;
      const cueNow = String(s?.audio?.lastCue || "");
      const brokenNow = s?.fallbackPos?.broken ?? lastBroken;
      if (brokenNow > lastBroken) {
        lastBroken = brokenNow;
        mineBreakCount++;
        mineBreakSnap = s;
        if (evNow > lastMineEv) lastMineEv = evNow;
        timeline.recordCueEvent({
          kind: "mining_break",
          cueId: cueNow.startsWith("mine_") ? cueNow : "mine_stone",
          category: "isolated_sfx",
          phase: "phase2_isolated_sfx",
          gameMonoMs: Number.isFinite(s?.gameNowMs) ? s.gameNowMs - 15 : null,
          audioSnapshot: s?.audio ?? null,
        });
      } else if (evNow > lastMineEv && cueNow.startsWith("mine_")) {
        lastMineEv = evNow;
        const kind = mineContactCount === 0 ? "mining_contact" : "mining_stage";
        if (kind === "mining_contact") mineContactCount++;
        else mineStageCount++;
        timeline.recordCueEvent({
          kind,
          cueId: cueNow,
          category: "isolated_sfx",
          phase: "phase2_isolated_sfx",
          gameMonoMs: Number.isFinite(s?.gameNowMs) ? s.gameNowMs - 15 : null,
          audioSnapshot: s?.audio ?? null,
        });
      } else if (evNow > lastMineEv) {
        lastMineEv = evNow;
      }
    }
    await page.mouseUp(canvasCenter.x, canvasCenter.y, { button: "left", buttons: 0 });
    await page.keyPress("Digit1", { holdMs: 40 });
    await setPitchTarget(page, -0.1, 1200);
    await sleep(160);

    const isoWindowEndSnap = await sampleDebugSnapshot(page);
    timeline.setIsolatedWindow(isoWinStartMs, isoWindowEndSnap?.gameNowMs ?? timeline.estimateGameMonoMs());

    // Restore default audio mix and wait for OST to fade smoothly back in BEFORE opening active music window
    await setVolumes(page, { master: 100, music: 75, ambience: 80, sfx: 90 });
    await sleep(750);
    const p2EndSnap = await sampleDebugSnapshot(page);
    timeline.endExcluded(p2EndSnap?.gameNowMs ?? null);
    timeline.beginActiveMusic({
      trackId: p2EndSnap?.audio?.ostActiveId ?? null,
      phase: "phase3_biomes_seam",
      gameMonoMs: p2EndSnap?.gameNowMs ?? null,
    });

    const phase2_isolated_sfx = {
      syncPairOk: syncPair.ok,
      syncPairSpacingMs: syncPair.measuredSpacingMs,
      walkDistanceBlocks: Number(walkDist.toFixed(2)),
      walkedAtLeast8Blocks: walkDist >= 8.0,
      footstepsRecorded,
      mobHitCue,
      mineContactCount,
      mineStageCount,
      mineBreakCount,
      eventsPlayedDelta: (p2EndSnap?.audio?.eventsPlayed ?? 0) - eventsBeforeP2,
      preSwingEvents: preSwingSnap?.audio?.eventsPlayed ?? null,
      postSwingEvents: postSwingSnap?.audio?.eventsPlayed ?? null,
      postMineEvents: mineBreakSnap?.audio?.eventsPlayed ?? null,
    };
    timeline.endPhase(p2Rec, p2EndSnap?.gameNowMs ?? null, phase2_isolated_sfx);

    // =========================================================================
    // PHASE 3 (16–38 s): Multi-biome traversal (all 3 biomes) + 6 s seam oscillation
    // =========================================================================
    const p3StartSnap = await sampleDebugSnapshot(page);
    const p3Rec = timeline.startPhase("phase3_biomes_seam", p3StartSnap?.gameNowMs ?? null, { targetWindowSec: [16, 44] });
    const p3BudgetMs = scaledMs(30);
    const p3StartMs = performance.now();

    let seamOscillationDone = false;
    let seamOscillationSwitches = 0;
    let seamOscillationDurationSec = 0;
    let prevBiomeName = getBiome(p3StartSnap).raw;

    const runSeamOscillation = async () => {
      const oscStartSnap = await sampleDebugSnapshot(page);
      const swBefore = oscStartSnap?.audio?.ostSwitchCount ?? 0;
      const oscStartMs = performance.now();
      const halfPeriodMs = scaledMs(1.5);
      for (let leg = 0; leg < 4; leg++) {
        const key = leg % 2 === 0 ? "KeyS" : "KeyW";
        await page.keyDown(key);
        await sleep(halfPeriodMs);
        await page.keyUp(key);
      }
      const oscEndSnap = await sampleDebugSnapshot(page);
      const swAfter = oscEndSnap?.audio?.ostSwitchCount ?? swBefore;
      seamOscillationDurationSec = Number(((performance.now() - oscStartMs) / 1000).toFixed(2));
      seamOscillationSwitches = Math.max(0, swAfter - swBefore);
      seamOscillationDone = true;
    };

    // Compass-steered traversal hitting opposite climate bands cleanly (around shrine, with sprint jumping)
    const biomeTargets = [
      { label: "NE_highlands", x: 78, z: 14, maxMs: scaledMs(15.0) },
      { label: "SW_canyon", x: 34, z: 96, maxMs: scaledMs(14.0) },
      { label: "NW_fallback", x: 18, z: 20, maxMs: scaledMs(6.0) },
      { label: "SE_fallback", x: 92, z: 86, maxMs: scaledMs(6.0) },
    ];

    for (const target of biomeTargets) {
      if (performance.now() - p3StartMs >= p3BudgetMs) break;
      if (rawBiomesSeen.size >= 3 && seamOscillationDone) break;
      const initS = await sampleDebugSnapshot(page);
      const initP = getPos(initS);
      if (Number.isFinite(initP.x)) {
        await steerToYaw(page, Math.atan2(target.x - initP.x, target.z - initP.z), 1200);
      }
      await page.keyDown("ControlLeft");
      await page.keyDown("KeyW");
      const legStart = performance.now();
      let prevLegPos = initP;
      let tickIdx = 0;
      let hardStuck = 0;
      while (performance.now() - legStart < target.maxMs && performance.now() - p3StartMs < p3BudgetMs) {
        await sleep(200);
        tickIdx++;
        const s = await sampleDebugSnapshot(page);
        const curPos = getPos(s);
        const b = getBiome(s);
        if (b.raw && prevBiomeName && b.raw !== prevBiomeName && !seamOscillationDone) {
          await page.keyUp("KeyW");
          await page.keyUp("ControlLeft");
          await runSeamOscillation();
          if (rawBiomesSeen.size >= 3) break;
          // Break out of this leg once we already entered the target biome!
          if (b.raw !== "Moonmeadow") break;
          await steerToYaw(page, Math.atan2(target.x - curPos.x, target.z - curPos.z), 800);
          await page.keyDown("ControlLeft");
          await page.keyDown("KeyW");
        }
        if (b.raw) prevBiomeName = b.raw;
        if (rawBiomesSeen.size >= 3 && seamOscillationDone) break;

        if (Number.isFinite(curPos.x) && Number.isFinite(prevLegPos.x)) {
          const moved = Math.hypot(curPos.x - prevLegPos.x, curPos.z - prevLegPos.z);
          if (moved < 0.35) {
            await page.keyPress("Space", { holdMs: 90 });
          }
          if (moved < 0.08) {
            hardStuck++;
            if (hardStuck >= 2) {
              // Detour cleanly around tree trunks/canopies or 2-block cliffs (never oscillate L/R!)
              await page.keyUp("KeyW");
              await page.keyDown("KeyS");
              await sleep(260);
              await page.keyUp("KeyS");
              await page.keyDown("KeyD");
              await sleep(650);
              await page.keyUp("KeyD");
              await page.keyDown("KeyW");
              await sleep(550);
              hardStuck = 0;
            }
          } else {
            hardStuck = 0;
          }
          prevLegPos = curPos;
          const distToTarget = Math.hypot(target.x - curPos.x, target.z - curPos.z);
          if (distToTarget < 7.0) break;
          if (tickIdx % 6 === 0) {
            const desiredYaw = Math.atan2(target.x - curPos.x, target.z - curPos.z);
            const curYaw = s?.input?.yaw ?? s?.fallbackCam?.yaw;
            if (Number.isFinite(curYaw) && Math.abs(wrapPi(desiredYaw - curYaw)) > 0.32) {
              await page.keyUp("KeyW");
              await steerToYaw(page, desiredYaw, 500);
              await page.keyDown("KeyW");
            }
          }
        }
      }
      await page.keyUp("KeyW");
      await page.keyUp("ControlLeft");
    }

    if (!seamOscillationDone) {
      await runSeamOscillation();
    }

    const p3EndSnap = await sampleDebugSnapshot(page);
    const phase3_biomes_seam = {
      rawBiomesSeen: Array.from(rawBiomesSeen),
      effectiveBiomesSeen: Array.from(effectiveBiomesSeen),
      allThreeObserved: rawBiomesSeen.size >= 3,
      seamOscillationDone,
      seamOscillationDurationSec,
      seamOscillationSwitches,
      zeroSpuriousSeamSwitches: seamOscillationSwitches === 0,
    };
    timeline.endPhase(p3Rec, p3EndSnap?.gameNowMs ?? null, phase3_biomes_seam);

    // =========================================================================
    // PHASE 4 (38–50 s): Low open canyon vs covered cave (`skyLight<=4`) + water swim/exit
    // =========================================================================
    const p4StartSnap = await sampleDebugSnapshot(page);
    const p4Rec = timeline.startPhase("phase4_cave_water", p4StartSnap?.gameNowMs ?? null, { targetWindowSec: [38, 50] });
    const p4BudgetMs = scaledMs(12);
    const p4StartMs = performance.now();

    let waterEntered = false;
    let waterExited = false;
    let ostContinuousInWater = true;

    // 4a. Walk cleanly via north plaza waypoint into the scenic Moonmeadow lake basin (32, 72)
    //     or eastern flank (77, 61) to submerge (underwaterCutoffHz <= 1200) and climb onto bank.
    const lakeCandidates = [
      { x: 46, z: 54, isApproach: true, maxMs: 4200 },
      { x: 32, z: 72, isApproach: false, maxMs: 5200 },
      { x: 77, z: 61, isApproach: false, maxMs: 3200 },
    ];
    for (const lc of lakeCandidates) {
      if (waterExited || performance.now() - p4StartMs >= p4BudgetMs * 0.72) break;
      const s0 = await sampleDebugSnapshot(page);
      const p0 = getPos(s0);
      if (lc.isApproach && Number.isFinite(p0.x) && Math.hypot(32 - p0.x, 72 - p0.z) < 26) continue;
      if (Number.isFinite(p0.x)) {
        await steerToYaw(page, Math.atan2(lc.x - p0.x, lc.z - p0.z), 900);
      }
      await page.keyDown("ControlLeft");
      await page.keyDown("KeyW");
      const legEnd = Math.min(p4StartMs + p4BudgetMs * 0.72, performance.now() + lc.maxMs);
      let prevP = p0;
      let stuck = 0;
      let legTick = 0;
      while (performance.now() < legEnd && !waterExited) {
        await sleep(180);
        legTick++;
        const s = await sampleDebugSnapshot(page);
        const pos = getPos(s);
        const inWater = Boolean(s?.audio?.eyeUnderwater || s?.fallbackPos?.inWater);
        if (inWater && !waterEntered) {
          waterEntered = true;
          // Sink momentarily so eye submerges cleanly and underwater lowpass drops <= 1200 Hz
          await page.keyUp("ControlLeft");
          await page.keyUp("KeyW");
          await sleep(1050);
          const subSnap = await sampleDebugSnapshot(page);
          if (subSnap?.audio?.ostDeckPlaying === false && subSnap?.audio?.musicActive === false) {
            ostContinuousInWater = false;
          }
          // Steer toward dry shoreline toward spawn plaza (56, 56) and swim + jump onto bank
          const curP = getPos(subSnap);
          if (Number.isFinite(curP.x)) {
            await steerToYaw(page, Math.atan2(56 - curP.x, 56 - curP.z), 650);
          }
          await page.keyDown("KeyW");
          await page.keyDown("Space");
          const exitDeadline = Math.min(p4StartMs + p4BudgetMs * 0.85, performance.now() + 3000);
          while (performance.now() < exitDeadline) {
            await sleep(160);
            const exSnap = await sampleDebugSnapshot(page);
            if (!exSnap?.audio?.eyeUnderwater && !exSnap?.fallbackPos?.inWater) {
              waterExited = true;
              break;
            }
          }
          await page.keyUp("Space");
          await page.keyUp("KeyW");
          break;
        }
        if (Number.isFinite(pos.x) && Number.isFinite(prevP.x)) {
          if (Math.hypot(pos.x - prevP.x, pos.z - prevP.z) < 0.22) {
            stuck++;
            await page.keyPress("Space", { holdMs: 85 });
            if (stuck >= 2) {
              await page.keyUp("KeyW");
              await page.keyDown("KeyS");
              await sleep(220);
              await page.keyUp("KeyS");
              await page.keyDown("KeyD");
              await page.keyPress("Space", { holdMs: 85 });
              await sleep(380);
              await page.keyUp("KeyD");
              await page.keyDown("KeyW");
              stuck = 0;
            }
          } else {
            stuck = 0;
          }
          prevP = pos;
          if (Math.hypot(lc.x - pos.x, lc.z - pos.z) < 5.0) break;
          if (legTick % 5 === 0) {
            const dyaw = Math.atan2(lc.x - pos.x, lc.z - pos.z);
            const cyaw = s?.input?.yaw ?? s?.fallbackCam?.yaw;
            if (Number.isFinite(cyaw) && Math.abs(wrapPi(dyaw - cyaw)) > 0.35) {
              await page.keyUp("KeyW");
              await steerToYaw(page, dyaw, 450);
              await page.keyDown("KeyW");
            }
          }
        }
      }
      await page.keyUp("KeyW");
      await page.keyUp("ControlLeft");
      await page.keyUp("Space");
    }

    // 4b. Walk uphill onto dry Moonmeadow high ground (y >= 19.0, well above y=15 water table!) before
    //     verifying real covered cave (`skyLight <= 4`): dig 4 blocks down with Stone Pickaxe (Digit2),
    //     aim at upper burrow wall (+1.05), place mined dirt/stone overhead -> skyLight = 0,
    //     then break overhead cap and climb back onto dry open ground!
    await dismissPauseOrDeath(page);
    const preCavePos = getPos(await sampleDebugSnapshot(page));
    if (Number.isFinite(preCavePos.x) && (preCavePos.y < 19.0 || Math.hypot(preCavePos.x - 32, preCavePos.z - 72) < 18)) {
      await steerToYaw(page, Math.atan2(54 - preCavePos.x, 54 - preCavePos.z), 800);
      await page.keyDown("ControlLeft");
      await page.keyDown("KeyW");
      const uphillEnd = performance.now() + 5200;
      while (performance.now() < uphillEnd) {
        await sleep(160);
        const us = await sampleDebugSnapshot(page);
        const up = getPos(us);
        if (!us?.fallbackPos?.inWater && Number.isFinite(up.y) && up.y >= 19.0 && Math.hypot(up.x - 32, up.z - 72) >= 18) {
          break;
        }
        await page.keyPress("Space", { holdMs: 85 });
      }
      await page.keyUp("KeyW");
      await page.keyUp("ControlLeft");
    }
    if (!sawActualCave) {
      // Center boots inside current voxel BEFORE digging straight down so player drops cleanly on every block break
      const preP = getPos(await sampleDebugSnapshot(page));
      if (Number.isFinite(preP.x)) {
        const dcx = (Math.floor(preP.x) + 0.5) - preP.x;
        const dcz = (Math.floor(preP.z) + 0.5) - preP.z;
        if (Math.hypot(dcx, dcz) > 0.12) {
          await steerToYaw(page, Math.atan2(dcx, dcz), 700);
          await page.keyDown("KeyW");
          await sleep(110);
          await page.keyUp("KeyW");
        }
      }
      await page.keyPress("Digit2", { holdMs: 40 });
      await setPitchTarget(page, -1.48, 2200);
      const yStart = getPos(await sampleDebugSnapshot(page)).y;
      await page.mouseDown(canvasCenter.x, canvasCenter.y, { button: "left", buttons: 1 });
      const digDeadline = performance.now() + 7500;
      let lastDigY = yStart;
      let staleDigTicks = 0;
      while (performance.now() < digDeadline) {
        await sleep(100);
        const s = await sampleDebugSnapshot(page);
        const sl = getSkyLight(s);
        if (Number.isFinite(sl) && sl <= 4) {
          sawActualCave = true;
          break;
        }
        const curY = getPos(s).y;
        if (Number.isFinite(yStart) && Number.isFinite(curY) && yStart - curY >= 3.6) {
          break;
        }
        if (Number.isFinite(curY) && Number.isFinite(lastDigY) && curY < lastDigY - 0.3) {
          lastDigY = curY;
          staleDigTicks = 0;
        } else {
          staleDigTicks++;
          if (staleDigTicks === 14 || staleDigTicks === 28) {
            const p = getPos(s);
            const dcx = (Math.floor(p.x) + 0.5) - p.x;
            const dcz = (Math.floor(p.z) + 0.5) - p.z;
            if (Math.hypot(dcx, dcz) > 0.08) {
              await page.mouseUp(canvasCenter.x, canvasCenter.y, { button: "left", buttons: 0 });
              await steerToYaw(page, Math.atan2(dcx, dcz), 650);
              await page.keyDown("KeyW");
              await sleep(110);
              await page.keyUp("KeyW");
              await setPitchTarget(page, -1.48, 500);
              await page.mouseDown(canvasCenter.x, canvasCenter.y, { button: "left", buttons: 1 });
            }
          }
        }
      }
      await page.mouseUp(canvasCenter.x, canvasCenter.y, { button: "left", buttons: 0 });
      let placedCap = false;
      if (!sawActualCave) {
        // Place an opaque mined solid block from Digit6..Digit9 (NEVER Digit4 Torch / Digit5 Moonberry!)
        // against the upper burrow wall at pitch=1.05/0.88 -> overhead cap drops skyLight to 0.
        const capSlots = ["Digit6", "Digit7", "Digit8", "Digit9"];
        const capYaws = [0.0, Math.PI * 0.5, Math.PI, -Math.PI * 0.5];
        for (let yi = 0; yi < capYaws.length && !sawActualCave; yi++) {
          await steerToYaw(page, capYaws[yi], 750);
          for (const pAim of [1.05, 0.88]) {
            await setPitchTarget(page, pAim, 500);
            for (const slotKey of capSlots) {
              await page.keyPress(slotKey, { holdMs: 35 });
              await sleep(40);
              await page.click(canvasCenter.x, canvasCenter.y, { button: "right", holdMs: 50 });
              await sleep(120);
              const capSnap = await sampleDebugSnapshot(page);
              const capSl = getSkyLight(capSnap);
              if (Number.isFinite(capSl) && capSl <= 4) {
                sawActualCave = true;
                placedCap = true;
                break;
              }
            }
            if (sawActualCave) break;
          }
        }
      }
      // Break overhead cap COMPLETELY open (confirm skyLight >= 14!) before climbing out
      if (placedCap) {
        await page.keyPress("Digit2", { holdMs: 40 });
        await setPitchTarget(page, 1.48, 1200);
        await page.mouseDown(canvasCenter.x, canvasCenter.y, { button: "left", buttons: 1 });
        const uncapDeadline = performance.now() + 2600;
        while (performance.now() < uncapDeadline) {
          await sleep(100);
          const us = await sampleDebugSnapshot(page);
          const usl = getSkyLight(us);
          if (Number.isFinite(usl) && usl >= 14) break;
        }
        await page.mouseUp(canvasCenter.x, canvasCenter.y, { button: "left", buttons: 0 });
      }
      // Climb completely back out of burrow to yStart using solid mined blocks in Digit6..Digit9 only
      await setPitchTarget(page, -1.48, 2200);
      const climbSlots = ["Digit6", "Digit7", "Digit8", "Digit9"];
      let slotPtr = 0;
      await page.keyPress(climbSlots[slotPtr], { holdMs: 40 });
      for (let stepUp = 0; stepUp < 14; stepUp++) {
        const beforeClimbY = getPos(await sampleDebugSnapshot(page)).y;
        if (Number.isFinite(yStart) && Number.isFinite(beforeClimbY) && beforeClimbY >= yStart - 0.35) break;
        await page.keyDown("Space");
        await sleep(210);
        await page.click(canvasCenter.x, canvasCenter.y, { button: "right", holdMs: 45 });
        await sleep(180);
        await page.keyUp("Space");
        const afterClimbY = getPos(await sampleDebugSnapshot(page)).y;
        if (Number.isFinite(beforeClimbY) && Number.isFinite(afterClimbY) && afterClimbY < beforeClimbY + 0.3) {
          slotPtr = (slotPtr + 1) % climbSlots.length;
          await page.keyPress(climbSlots[slotPtr], { holdMs: 40 });
        }
      }
      // If still below surface, carve a 2-block-tall exit step forward so Phase 5 is never trapped in the shaft
      const postClimbY = getPos(await sampleDebugSnapshot(page)).y;
      if (Number.isFinite(yStart) && Number.isFinite(postClimbY) && postClimbY < yStart - 0.5) {
        await page.keyPress("Digit2", { holdMs: 40 });
        await setPitchTarget(page, 0.15, 700);
        await page.mouseDown(canvasCenter.x, canvasCenter.y, { button: "left", buttons: 1 });
        await sleep(1100);
        await page.mouseUp(canvasCenter.x, canvasCenter.y, { button: "left", buttons: 0 });
        await setPitchTarget(page, -0.35, 500);
        await page.mouseDown(canvasCenter.x, canvasCenter.y, { button: "left", buttons: 1 });
        await sleep(1100);
        await page.mouseUp(canvasCenter.x, canvasCenter.y, { button: "left", buttons: 0 });
      }
      await page.keyPress("Digit1", { holdMs: 40 });
      await setPitchTarget(page, -0.1, 1800);
      await page.keyDown("Space");
      await page.keyDown("KeyW");
      await sleep(950);
      await page.keyUp("KeyW");
      await page.keyUp("Space");
    }

    const p4EndSnap = await sampleDebugSnapshot(page);
    const underwaterCutoffPassed = sawUnderwater
      ? (minUnderwaterCutoffHz !== null && minUnderwaterCutoffHz <= 1200)
      : null;
    const phase4_cave_water = {
      sawLowOpenAir,
      lowOpenAirSelectedCaveOst,
      lowOpenAirPass: !lowOpenAirSelectedCaveOst,
      sawActualCave,
      waterEntered,
      waterExited,
      sawUnderwater,
      underwaterCutoffObservedHz: minUnderwaterCutoffHz,
      underwaterCutoffPassed,
      ostContinuousInWater,
    };
    timeline.endPhase(p4Rec, p4EndSnap?.gameNowMs ?? null, phase4_cave_water);

    // =========================================================================
    // PHASE 5 (50–56 s): Trusted KeyT with repeat + Inventory open/craft/close + mixed SFX
    // =========================================================================
    await dismissPauseOrDeath(page);
    const p5StartSnap = await sampleDebugSnapshot(page);
    const p5Rec = timeline.startPhase("phase5_toggles_mixed", p5StartSnap?.gameNowMs ?? null, { targetWindowSec: [50, 56] });

    // 5a. Trusted KeyT with key repeat -> verify exactly ONE sky flip!
    const skyBefore = p5StartSnap?.skyLabel || "DAY";
    await page.keyPressWithRepeat("KeyT", { repeatCount: 4, intervalMs: 65 });
    await sleep(250);
    const afterKeyTSnap = await sampleDebugSnapshot(page);
    const skyAfter = afterKeyTSnap?.skyLabel || skyBefore;
    const skyFlippedOnce = skyAfter !== skyBefore;
    const noStickyFocusAfterKeyT = !["INPUT", "SELECT", "TEXTAREA", "BUTTON"].includes(afterKeyTSnap?.activeElementTag || "");

    // 5b. Open Inventory via trusted KeyE, attempt craft if enabled, close via trusted Escape
    intentionalUnlockWindowUntil = performance.now() + 2500;
    await page.keyPress("KeyE", { holdMs: 50 });
    await sleep(300);
    const invOpenSnap = await sampleDebugSnapshot(page);
    const inventoryOpened = Boolean(invOpenSnap?.isContainerOpen);
    const craftAttempted = await page.evalJs(`(() => {
      const btn = document.querySelector("#inv-craft-out, #inv-craft-output, .craft-recipe-btn:not([disabled]), [data-craft-recipe]:not([disabled])");
      return Boolean(btn);
    })()`);
    if (craftAttempted) {
      try {
        await page.clickSelector("#inv-craft-out, #inv-craft-output, .craft-recipe-btn:not([disabled]), [data-craft-recipe]:not([disabled])");
        await sleep(180);
      } catch {
        // non-fatal if recipe had no ingredients
      }
    }
    await page.keyPress("Escape", { holdMs: 50 });
    await sleep(300);
    const invClosedSnap = await sampleDebugSnapshot(page);
    const inventoryClosedCleanly = !invClosedSnap?.isContainerOpen;

    // 5c. Mixed SFX over active OST: enforce clean 680 ms pre-cue stillness so the pure-MoonBit analyzer's
    //     500 ms pre-cue OST baseline window [t-520, t-20] is uncontaminated by prior SFX.
    await dismissPauseOrDeath(page);
    await page.keyPress("Digit1", { holdMs: 40 });
    await setPitchTarget(page, 0.55, 600);
    await sleep(700);

    // Mixed footstep: try all 4 cardinal directions (with a jump-clear retry if blocked on a ledge)
    // so a real step_* cue fires cleanly after a 700 ms quiet OST baseline.
    let mixStepSnap = null;
    for (let attempt = 0; attempt < 2 && !mixStepSnap; attempt++) {
      if (attempt === 1) {
        await page.keyDown("Space");
        await page.keyDown("KeyW");
        await sleep(480);
        await page.keyUp("KeyW");
        await page.keyUp("Space");
        await sleep(720);
      }
      for (const moveKey of ["KeyW", "KeyS", "KeyD", "KeyA"]) {
        const preMixStep = await sampleDebugSnapshot(page);
        const evPreMixStep = preMixStep?.audio?.eventsPlayed ?? 0;
        await page.keyDown(moveKey);
        const mixStepPoll = await pollForAudioEvent(page, evPreMixStep, { timeoutMs: 1100, cuePrefix: "step_" });
        await page.keyUp(moveKey);
        if (mixStepPoll.matched) {
          mixStepSnap = mixStepPoll.snap;
          break;
        }
        await sleep(720);
      }
    }
    if (!mixStepSnap) mixStepSnap = await sampleDebugSnapshot(page);
    await sleep(35);
    const mixStepDuckSnap = await sampleDebugSnapshot(page);
    timeline.recordCueEvent({
      kind: "mixed_footstep",
      cueId: mixStepSnap?.audio?.lastCue || "step_grass",
      category: "mixed_sfx",
      phase: "phase5_toggles_mixed",
      gameMonoMs: Number.isFinite(mixStepSnap?.audio?.lastCuePerfMs)
        ? mixStepSnap.audio.lastCuePerfMs
        : (Number.isFinite(mixStepSnap?.gameNowMs) ? mixStepSnap.gameNowMs - 15 : null),
      audioSnapshot: mixStepDuckSnap?.audio ?? mixStepSnap?.audio ?? null,
    });

    // Mixed combat swing (pitch +0.55 into open sky + pure 700 ms OST baseline before strike!)
    await setPitchTarget(page, 0.55, 500);
    await sleep(700);
    const preMixCombat = await sampleDebugSnapshot(page);
    const evPreMixCombat = preMixCombat?.audio?.eventsPlayed ?? 0;
    await page.click(canvasCenter.x, canvasCenter.y, { button: "left", holdMs: 65 });
    const mixCombatPoll = await pollForAudioEvent(page, evPreMixCombat, { timeoutMs: 450 });
    const mixCombatSnap = mixCombatPoll.snap || (await sampleDebugSnapshot(page));
    await sleep(35);
    const mixCombatDuckSnap = await sampleDebugSnapshot(page);
    timeline.recordCueEvent({
      kind: "mixed_combat",
      cueId: mixCombatSnap?.audio?.lastCue || "combat_swing",
      category: "mixed_sfx",
      phase: "phase5_toggles_mixed",
      gameMonoMs: Number.isFinite(mixCombatSnap?.audio?.lastCuePerfMs)
        ? mixCombatSnap.audio.lastCuePerfMs
        : (Number.isFinite(mixCombatSnap?.gameNowMs) ? mixCombatSnap.gameNowMs - 15 : null),
      audioSnapshot: mixCombatDuckSnap?.audio ?? mixCombatSnap?.audio ?? null,
    });

    // Mixed mining contact (Digit2 pickaxe, pitch down -1.15, then pure 700 ms OST baseline before mining!)
    await page.keyPress("Digit2", { holdMs: 40 });
    await setPitchTarget(page, -1.15, 700);
    await sleep(700);
    const preMixMine = await sampleDebugSnapshot(page);
    const evPreMixMine = preMixMine?.audio?.eventsPlayed ?? 0;
    await page.mouseDown(canvasCenter.x, canvasCenter.y, { button: "left", buttons: 1 });
    const mixMinePoll = await pollForAudioEvent(page, evPreMixMine, { timeoutMs: 550, cuePrefix: "mine_" });
    await sleep(35);
    const mixMineDuckSnap = await sampleDebugSnapshot(page);
    await sleep(145);
    await page.mouseUp(canvasCenter.x, canvasCenter.y, { button: "left", buttons: 0 });
    const mixMineSnap = mixMinePoll.snap || (await sampleDebugSnapshot(page));
    timeline.recordCueEvent({
      kind: "mixed_mining",
      cueId: mixMineSnap?.audio?.lastCue || "mine_stone",
      category: "mixed_sfx",
      phase: "phase5_toggles_mixed",
      gameMonoMs: Number.isFinite(mixMineSnap?.audio?.lastCuePerfMs)
        ? mixMineSnap.audio.lastCuePerfMs
        : (Number.isFinite(mixMineSnap?.gameNowMs) ? mixMineSnap.gameNowMs - 15 : null),
      audioSnapshot: mixMineDuckSnap?.audio ?? mixMineSnap?.audio ?? null,
    });
    await page.keyPress("Digit1", { holdMs: 40 });
    await setPitchTarget(page, -0.1, 600);

    // 5d. Verify adaptive Day->Night OST transition commits & completes its 4.0 s dual-deck crossfade
    //     (KeyT flipped Day->Night in 5a; holding Night past 6 s confirmation triggers ost_08_astral_midnight).
    let p5EndSnap = await sampleDebugSnapshot(page);
    const phase5AdaptiveOstCheckExecuted = effectiveDurationSec >= MIN_CI_DURATION_SEC;
    if (phase5AdaptiveOstCheckExecuted && ((p5EndSnap?.audio?.ostSwitchCount ?? 0) < 1 || (p5EndSnap?.audio?.ostCrossfadeHistory?.length ?? 0) < 1)) {
      const ostWaitDeadline = performance.now() + 8000;
      while (performance.now() < ostWaitDeadline) {
        await sleep(300);
        p5EndSnap = await sampleDebugSnapshot(page);
        if ((p5EndSnap?.audio?.ostSwitchCount ?? 0) >= 1 && (p5EndSnap?.audio?.ostCrossfadeHistory?.length ?? 0) >= 1) {
          // Allow the 4.0 s dual-deck equal-power crossfade to finish cleanly during active playback
          await sleep(4200);
          p5EndSnap = await sampleDebugSnapshot(page);
          break;
        }
      }
    }
    const phase5_toggles_mixed = {
      skyBefore,
      skyAfter,
      skyFlippedOnce,
      noStickyFocusAfterKeyT,
      inventoryOpened,
      craftAttempted,
      inventoryClosedCleanly,
      legacyBedGainMaxAfterOst: Number(maxLegacyBedGainAfterOst.toFixed(4)),
      noLegacyBedBleed: maxLegacyBedGainAfterOst <= 0.05,
      duckGainDbObserved: mixCombatDuckSnap?.audio?.duckHoldDb ?? mixCombatDuckSnap?.audio?.duckPeakDb ?? mixMineDuckSnap?.audio?.duckHoldDb ?? null,
      adaptiveOstSwitchCommitted: (p5EndSnap?.audio?.ostSwitchCount ?? 0) >= 1,
      adaptiveOstCrossfadeCount: Array.isArray(p5EndSnap?.audio?.ostCrossfadeHistory) ? p5EndSnap.audio.ostCrossfadeHistory.length : 0,
    };
    timeline.endPhase(p5Rec, p5EndSnap?.gameNowMs ?? null, phase5_toggles_mixed);

    // =========================================================================
    // PHASE 6 (54–62 s): Hold W during 360° unwrapped yaw sweeps (locked / drag / IJKL)
    // =========================================================================
    await dismissPauseOrDeath(page);
    const p6StartSnap = await sampleDebugSnapshot(page);
    const p6Rec = timeline.startPhase("phase6_yaw_sweeps", p6StartSnap?.gameNowMs ?? null, { targetWindowSec: [54, 62] });

    // 6a. Locked pointer path: wait out any residual Escape cooldown, click #btn-lock-mouse
    //     (or canvas if button hidden), then hold W + monotonic full >= 2*pi sweep while natively locked.
    //     Each pass sweeps x = 80 -> 1160 in +60 px steps (2.376 rad), followed by a single -1080 px
    //     cursor reset rejected cleanly by the |dx| > 600 px warp guard so unwrapped yaw accumulates >= 2*pi!
    const p6CooldownMs = p6StartSnap?.input?.lockCooldownMsRemaining ?? p6StartSnap?.input?.escapeCooldownMs ?? 0;
    if (p6CooldownMs > 0) {
      await sleep(Math.min(1400, p6CooldownMs + 80));
    }
    const lockBtnBox = await page.getElementCenter("#btn-lock-mouse");
    if (lockBtnBox) {
      await page.click(lockBtnBox.x, lockBtnBox.y, { holdMs: 45 });
    } else {
      await page.click(canvasCenter.x, canvasCenter.y, { holdMs: 45 });
    }
    await sleep(300);
    let lockBefore = await sampleDebugSnapshot(page);
    if (!lockBefore?.input?.domLocked && !opts.headless) {
      // One retry click on canvas center in case HUD button shifted focus first
      await page.click(canvasCenter.x, canvasCenter.y, { holdMs: 45 });
      await sleep(260);
      lockBefore = await sampleDebugSnapshot(page);
    }
    // Start cursor at left edge before recording lockYaw0 so first move is a clean +60 px step
    await page.mouseMove(80, canvasCenter.y, { buttons: 0 });
    await sleep(40);
    lockBefore = await sampleDebugSnapshot(page);
    const lockYaw0 = getYaw(lockBefore);
    let lockedYawDelta = 0;
    await page.keyDown("KeyW");
    for (let pass = 0; pass < 4 && lockedYawDelta < TWO_PI + 0.12; pass++) {
      if (pass > 0) {
        // Single -1080 px reset jump: rejected by |dx| > 600 px warp guard so yaw does not cancel!
        await page.mouseMove(80, canvasCenter.y, { buttons: 0 });
        await sleep(30);
      }
      for (let x = 140; x <= 1160; x += 60) {
        await page.mouseMove(x, canvasCenter.y, { buttons: 0 });
        await sleep(24);
        const s = await sampleDebugSnapshot(page);
        const curY = getYaw(s);
        if (Number.isFinite(lockYaw0) && Number.isFinite(curY)) {
          lockedYawDelta = Math.abs(curY - lockYaw0);
          if (lockedYawDelta >= TWO_PI + 0.12) break;
        }
      }
    }
    await page.keyUp("KeyW");
    const lockAfter = await sampleDebugSnapshot(page);
    const finalLockedDelta = Number.isFinite(lockYaw0) && Number.isFinite(getYaw(lockAfter))
      ? Number((getYaw(lockAfter) - lockYaw0).toFixed(4))
      : null;
    const lockedSweep = {
      domLockedSeen: Boolean(lockBefore?.input?.domLocked || lockAfter?.input?.domLocked || lockBefore?.pointerLockElementId || lockAfter?.pointerLockElementId),
      effectiveLockedSeen: Boolean(lockBefore?.input?.effectiveLocked || lockAfter?.input?.effectiveLocked),
      yawDeltaRad: finalLockedDelta,
      reachedFullTurn: finalLockedDelta !== null && Math.abs(finalLockedDelta) >= TWO_PI - 0.05,
    };

    // 6b. Unlocked drag path: Escape to unlock, dismiss Pause dialog if Escape opened it,
    //     verify idle mouse causes 0 yaw drift, then hold W + enough drags to achieve full >= 2*pi!
    intentionalUnlockWindowUntil = performance.now() + 2500;
    await page.keyPress("Escape", { holdMs: 50 });
    await sleep(320);
    await dismissPauseOrDeath(page);
    const afterEsc = await sampleDebugSnapshot(page);
    if (afterEsc?.input?.domLocked) {
      await page.evalJs("document.exitPointerLock?.()");
      await sleep(220);
      await dismissPauseOrDeath(page);
    }
    const idleYaw0 = getYaw(await sampleDebugSnapshot(page));
    await page.mouseMove(canvasCenter.x - 100, canvasCenter.y, { buttons: 0 });
    await sleep(120);
    await page.mouseMove(canvasCenter.x + 100, canvasCenter.y, { buttons: 0 });
    await sleep(120);
    const idleYaw1 = getYaw(await sampleDebugSnapshot(page));
    const idleUnlockedYawDelta = Number.isFinite(idleYaw0) && Number.isFinite(idleYaw1)
      ? Math.abs(idleYaw1 - idleYaw0)
      : 0;

    const dragYaw0 = getYaw(await sampleDebugSnapshot(page));
    await page.keyDown("KeyW");
    for (let d = 0; d < 12; d++) {
      await page.drag(canvasCenter.x - 190, canvasCenter.y, canvasCenter.x + 190, canvasCenter.y, {
        steps: 10,
        durationMs: Math.max(160, Math.round(scaledMs(0.45))),
      });
      await sleep(45);
      const curY = getYaw(await sampleDebugSnapshot(page));
      if (Number.isFinite(dragYaw0) && Number.isFinite(curY) && Math.abs(curY - dragYaw0) >= TWO_PI + 0.12) {
        break;
      }
    }
    await page.keyUp("KeyW");
    const dragYaw1 = getYaw(await sampleDebugSnapshot(page));
    const finalDragDelta = Number.isFinite(dragYaw0) && Number.isFinite(dragYaw1)
      ? Number((dragYaw1 - dragYaw0).toFixed(4))
      : null;
    const unlockedDragSweep = {
      idleYawDeltaRad: Number(idleUnlockedYawDelta.toFixed(5)),
      idleMouseZeroYaw: idleUnlockedYawDelta < 1e-4,
      yawDeltaRad: finalDragDelta,
      reachedFullTurn: finalDragDelta !== null && Math.abs(finalDragDelta) >= TWO_PI - 0.05,
    };

    // 6c. I/J/K/L keyboard look sweep (hold W + KeyL for full >= 2*pi 360° turn, verify pitch bounds)
    await dismissPauseOrDeath(page);
    const kbYaw0 = getYaw(await sampleDebugSnapshot(page));
    await page.keyDown("KeyW");
    await page.keyDown("KeyL");
    const kbDeadline = performance.now() + scaledMs(7.5);
    let kbYawDelta = 0;
    while (performance.now() < kbDeadline) {
      await sleep(90);
      const s = await sampleDebugSnapshot(page);
      const curY = getYaw(s);
      if (Number.isFinite(kbYaw0) && Number.isFinite(curY)) {
        kbYawDelta = Math.abs(curY - kbYaw0);
        if (kbYawDelta >= TWO_PI + 0.08) break;
      }
    }
    await page.keyUp("KeyL");
    // Brief pitch clamp check via KeyI
    await page.keyDown("KeyI");
    await sleep(300);
    await page.keyUp("KeyI");
    await page.keyUp("KeyW");
    await sleep(150);
    const kbAfter = await sampleDebugSnapshot(page);
    const keyboardSweep = {
      yawDeltaRad: Number(kbYawDelta.toFixed(4)),
      reachedFullTurn: kbYawDelta >= TWO_PI - 0.05,
      pitchRad: kbAfter?.input?.pitch ?? kbAfter?.fallbackCam?.pitch ?? null,
      pitchWithinBounds: Number.isFinite(kbAfter?.input?.pitch ?? kbAfter?.fallbackCam?.pitch)
        ? Math.abs(kbAfter?.input?.pitch ?? kbAfter?.fallbackCam?.pitch) <= 1.5401
        : null,
    };

    const phase6_yaw_sweeps = {
      lockedSweep,
      unlockedDragSweep,
      keyboardSweep,
      lockDropsUnexplained: unexplainedLockDrops,
    };
    timeline.endPhase(p6Rec, kbAfter?.gameNowMs ?? null, phase6_yaw_sweeps);

    // Close active music interval with a 250 ms margin before browser teardown silence
    // If a 4.0 s dual-deck OST crossfade is currently in flight, wait for it to finish cleanly
    // before ending the active music window & closing Chromium so the PipeWire WAV captures the full fade.
    const preEndSnap = await sampleDebugSnapshot(page);
    const xfHist = Array.isArray(preEndSnap?.audio?.ostCrossfadeHistory) ? preEndSnap.audio.ostCrossfadeHistory : [];
    const lastXf = xfHist.length > 0 ? xfHist[xfHist.length - 1] : null;
    if (lastXf && Number.isFinite(lastXf.endPerfMs) && Number.isFinite(preEndSnap?.gameNowMs)) {
      const remMs = (lastXf.endPerfMs + 450) - preEndSnap.gameNowMs;
      if (remMs > 0 && remMs < 5500) {
        await sleep(Math.ceil(remMs));
      }
    }
    const endActiveSnap = await sampleDebugSnapshot(page);
    if (Number.isFinite(endActiveSnap?.gameNowMs)) {
      timeline.endActiveMusic({ reason: "endurance_complete", gameMonoMs: endActiveSnap.gameNowMs - 250 });
    } else if (Number.isFinite(kbAfter?.gameNowMs)) {
      timeline.endActiveMusic({ reason: "endurance_complete", gameMonoMs: kbAfter.gameNowMs - 250 });
    }

    // Stop samplers and gather rAF, LoAF, and diagnostics
    clearInterval(samplerTimer);
    samplerTimer = null;
    const rafData = await page.stopRafRecording();
    const loaf = await page.getLoafMetrics();
    const diagnostics = await page.collectDiagnostics();
    const finalSnap = await sampleDebugSnapshot(page);
    if (Array.isArray(finalSnap?.audio?.ostActiveIdsSeen)) {
      for (const id of finalSnap.audio.ostActiveIdsSeen) {
        if (id) ostActiveIdsSeen.add(id);
      }
    }
    if (Array.isArray(finalSnap?.audio?.ostCrossfadeHistory)) {
      timeline.setOstCrossfadeWindows(finalSnap.audio.ostCrossfadeHistory);
    }
    timeline.maxLegacyBedGainAfterOst = Number(maxLegacyBedGainAfterOst.toFixed(4));
    timeline.noteGameClock(finalSnap?.gameNowMs ?? null);
    timeline.finalize();

    const cueEventsPath = opts.cueEvents
      ? path.resolve(opts.cueEvents)
      : (opts.out ? path.join(path.dirname(path.resolve(opts.out)), "cueEvents.json") : null);
    if (cueEventsPath) {
      timeline.writeCueEvents(cueEventsPath);
    }

    const rafStats = rafData?.stats || {
      count: 0, p50Ms: 0, p95Ms: 0, p99Ms: 0, maxMs: 0,
      over33_3MsCount: 0, over33_3MsPct: 0, over50MsCount: 0, over80MsCount: 0,
      maxSaveDomMs: 0, maxAutosaveSliceMs: 0, maxFrameDomMs: 0, maxCombinedSaveDomMs: 0,
      autosaveSliceCount: 0, autosaveCommitCount: 0, lastAutosaveDirtyChunks: 0,
      lastAutosaveCleanChunksSkipped: 0, syntheticDomFallbackUsed: false,
    };
    const finalInput = finalSnap?.input || {};
    const useAtomicRafWindow = Number(rafStats.count || 0) > 0;
    const autosaveSliceCount = useAtomicRafWindow
      ? Number(rafStats.autosaveSliceCount || 0)
      : Number(finalInput.autosaveSliceCount || 0);
    const autosaveCommitCount = Math.max(Number(rafStats.autosaveCommitCount || 0), Number(finalInput.autosaveCommitCount || 0));
    const maxAutosaveSliceMs = useAtomicRafWindow
      ? Number(rafStats.maxAutosaveSliceMs || 0)
      : Number(finalInput.maxAutosaveSliceMs || 0);
    const maxAutosaveSlicePerfMs = useAtomicRafWindow
      ? Number(rafStats.maxAutosaveSlicePerfMs || 0)
      : Number(finalInput.maxAutosaveSlicePerfMs || 0);
    const maxFrameDomMs = useAtomicRafWindow
      ? Number(rafStats.maxFrameDomMs || 0)
      : Number(finalInput.maxFrameDomMs || 0);
    const maxFrameDomPerfMs = useAtomicRafWindow
      ? Number(rafStats.maxFrameDomPerfMs || 0)
      : Number(finalInput.maxFrameDomPerfMs || 0);
    const maxCombinedSaveDomMs = useAtomicRafWindow
      ? Number(rafStats.maxCombinedSaveDomMs || 0)
      : Number(finalInput.maxCombinedSaveDomMs || 0);
    const maxCombinedSaveDomPerfMs = useAtomicRafWindow
      ? Number(rafStats.maxCombinedSaveDomPerfMs || 0)
      : Number(finalInput.maxCombinedSaveDomPerfMs || 0);
    const effectiveSaveDomMs = Math.max(Number(rafStats.maxSaveDomMs || 0), maxCombinedSaveDomMs, maxAutosaveSliceMs, maxFrameDomMs);
    const syntheticDomFallbackUsed = Boolean(rafStats.syntheticDomFallbackUsed || finalInput.syntheticDomFallbackUsed);

    const isSoftwareWebGL = Boolean(opts.headless || webgl.isSoftware);
    const gpuPacingThresholds = {
      p95MaxMs: 20.0,
      p99MaxMs: 33.3,
      maxMs: 80.0,
      over33_3PctMax: 1.0,
      saveDomMaxMs: 8.0,
    };
    const autosaveRequired = effectiveDurationSec >= MIN_CI_DURATION_SEC;
    const autosaveObservedOk = !autosaveRequired || (
      autosaveSliceCount >= 1 &&
      maxCombinedSaveDomMs > 0 &&
      maxCombinedSaveDomMs <= gpuPacingThresholds.saveDomMaxMs &&
      maxFrameDomMs > 0 &&
      maxFrameDomMs <= gpuPacingThresholds.saveDomMaxMs
    );
    const gpuPacingPassed =
      rafStats.count > 0 &&
      rafStats.p95Ms <= gpuPacingThresholds.p95MaxMs &&
      rafStats.p99Ms <= gpuPacingThresholds.p99MaxMs &&
      rafStats.maxMs <= gpuPacingThresholds.maxMs &&
      rafStats.over33_3MsPct < gpuPacingThresholds.over33_3PctMax &&
      effectiveSaveDomMs <= gpuPacingThresholds.saveDomMaxMs &&
      maxFrameDomMs <= gpuPacingThresholds.saveDomMaxMs &&
      maxCombinedSaveDomMs <= gpuPacingThresholds.saveDomMaxMs &&
      autosaveObservedOk;

    const framePacing = {
      ...rafStats,
      maxSaveDomMs: Number(effectiveSaveDomMs.toFixed(3)),
      maxAutosaveSliceMs: Number(maxAutosaveSliceMs.toFixed(3)),
      maxAutosaveSlicePerfMs: Number(maxAutosaveSlicePerfMs.toFixed(1)),
      maxFrameDomMs: Number(maxFrameDomMs.toFixed(3)),
      maxFrameDomPerfMs: Number(maxFrameDomPerfMs.toFixed(1)),
      maxCombinedSaveDomMs: Number(maxCombinedSaveDomMs.toFixed(3)),
      maxCombinedSaveDomPerfMs: Number(maxCombinedSaveDomPerfMs.toFixed(1)),
      pacingWindowStartPerfMs: Number(Number(finalInput.pacingWindowStartPerfMs || 0).toFixed(1)),
      autosaveSliceCount,
      autosaveCommitCount,
      frameWallMsTenths: Array.isArray(rafData?.frameWallMsTenths) ? rafData.frameWallMsTenths : [],
      frameDomMsHundredths: Array.isArray(rafData?.frameDomMsHundredths) ? rafData.frameDomMsHundredths : [],
      autosaveSliceTrace: Array.isArray(rafData?.autosaveSliceTrace) ? rafData.autosaveSliceTrace : [],
      lastAutosaveDirtyChunks: Math.max(Number(rafStats.lastAutosaveDirtyChunks || 0), Number(finalInput.lastAutosaveDirtyChunks || 0)),
      lastAutosaveCleanChunksSkipped: Math.max(Number(rafStats.lastAutosaveCleanChunksSkipped || 0), Number(finalInput.lastAutosaveCleanChunksSkipped || 0)),
      thresholds: gpuPacingThresholds,
      status: isSoftwareWebGL ? "UNSUPPORTED_ENV" : (gpuPacingPassed ? "PASS" : "FAIL"),
      passed: isSoftwareWebGL ? null : gpuPacingPassed,
      reason: isSoftwareWebGL
        ? "Headless/software WebGL cannot establish real GPU frame pacing."
        : (gpuPacingPassed ? "Within real-GPU p95/p99/max/save-slice budgets with live autosave telemetry." : "Exceeded real-GPU frame pacing or save-slice budget (or autosave never triggered)."),
    };

    const cameraStats = computeCameraStats(rafData?.cameraSamples || []);
    const actualPointerLockStatus = opts.headless
      ? "UNSUPPORTED_ENV"
      : (lockedSweep.domLockedSeen && lockedSweep.effectiveLockedSeen ? "PASS" : "FAIL");

    const unintendedErrors = {
      console: diagnostics.consoleErrors,
      page: diagnostics.pageErrors,
      http: diagnostics.httpErrors,
      csp: diagnostics.cspViolations,
    };
    const unintendedErrorCount =
      unintendedErrors.console.length +
      unintendedErrors.page.length +
      unintendedErrors.http.length +
      unintendedErrors.csp.length;

    const sweepsPassed =
      unlockedDragSweep.reachedFullTurn &&
      keyboardSweep.reachedFullTurn &&
      (opts.headless || lockedSweep.reachedFullTurn);

    const trustedInputPassed =
      unintendedErrorCount === 0 &&
      !syntheticDomFallbackUsed &&
      phase5_toggles_mixed.skyFlippedOnce &&
      phase5_toggles_mixed.noStickyFocusAfterKeyT &&
      phase5_toggles_mixed.inventoryOpened &&
      phase5_toggles_mixed.inventoryClosedCleanly &&
      unlockedDragSweep.idleMouseZeroYaw &&
      sweepsPassed &&
      (cameraStats.pitchWithinBounds !== false) &&
      (cameraStats.yawWithin1e4 !== false);

    const adaptiveSwitchRequired = effectiveDurationSec >= MIN_CI_DURATION_SEC;
    const ostSwitchCountFinal = Number(finalSnap?.audio?.ostSwitchCount ?? 0);
    const adaptiveSwitchOk = !adaptiveSwitchRequired || (ostSwitchCountFinal >= 1 && ostActiveIdsSeen.size >= 2);
    const thirtySecondChecksExecuted = Boolean(
      effectiveDurationSec >= MIN_CI_DURATION_SEC &&
      phase5AdaptiveOstCheckExecuted &&
      autosaveRequired &&
      adaptiveSwitchRequired,
    );
    const ciDurationGate = evaluateCiDurationGate({
      ci: Boolean(opts.ci),
      durationSec: effectiveDurationSec,
      thirtySecondChecksExecuted,
      physicalCheck: false,
    });

    const inPageAudioPassed =
      preGestureNegativeControl.passed &&
      cueRegistry.passed &&
      phase3_biomes_seam.zeroSpuriousSeamSwitches &&
      phase4_cave_water.lowOpenAirPass &&
      phase5_toggles_mixed.noLegacyBedBleed &&
      adaptiveSwitchOk &&
      maxListenerOrderViolations === 0;

    const evidence = {
      trusted_chromium_input: {
        status: trustedInputPassed ? "PASS" : "FAIL",
        scope: opts.headless ? "headless_cdp_endurance" : "headed_wayland_cdp_endurance",
        reason: trustedInputPassed
          ? "6-phase trusted CDP endurance itinerary passed input/toggle/camera checks."
          : "One or more trusted CDP input, toggle, camera, or diagnostic checks failed.",
      },
      in_page_audio_meter: {
        status: inPageAudioPassed ? "PASS" : "FAIL",
        scope: "26_cue_registry_and_10hz_debug",
        reason: inPageAudioPassed
          ? "Strict negative control, 26-cue registry, anti-churn, and listener ordering passed."
          : "One or more in-page audio registry, negative-control, or anti-churn checks failed.",
      },
      reducer_injection: {
        status: "UNSUPPORTED_ENV",
        scope: "delegated_to_fault_suite",
        reason: "Reducer injection scenarios are verified separately by fault_suite.mjs.",
      },
      host_pipewire_pcm: {
        status: opts.headless ? "UNSUPPORTED_ENV" : "OPEN_HOST_REQUIRED",
        scope: "layer1_external_capture",
        reason: "Host PipeWire PCM evidence is evaluated by the pure-MoonBit PCM analyzer from pw_sink_capture.sh WAV + cueEvents.json.",
      },
      physical_host_input: {
        status: "OPEN_HOST_REQUIRED",
        scope: "requires_physical_check_flag",
        reason: "Run with --physical-check on the live headed device for physical touchpad/mouse evidence.",
      },
    };

    const subgates = {
      ciDurationMin: {
        status: ciDurationGate.passed ? "PASS" : "FAIL",
        reason: ciDurationGate.reason,
      },
      gpuPacing: { status: framePacing.status, reason: framePacing.reason },
      actualPointerLock: {
        status: actualPointerLockStatus,
        reason: opts.headless
          ? "Headless Chromium does not exercise real Wayland pointer lock."
          : (actualPointerLockStatus === "PASS" ? "Observed DOM + effective Wayland pointer lock." : "Failed to confirm Wayland pointer lock."),
      },
    };

    await Promise.allSettled(pendingAppHashJobs);
    unsubAppResp();
    unsubAppFin();
    const fetchedModuleUrls = Array.isArray(diagnostics?.fetchedModuleUrls) ? diagnostics.fetchedModuleUrls : [];
    const expectedAppBundleFetched = fetchedModuleUrls.some((u) => /(?:^|\/)selunecraft_app_mbt\.mjs(?:$|\?)/.test(String(u)));
    if (browserServedAppShas.size === 0) {
      const appUrl = fetchedModuleUrls.find((u) => /(?:^|\/)selunecraft_app_mbt\.mjs(?:[?#]|$)/.test(String(u)));
      if (appUrl) {
        try {
          const resp = await fetch(appUrl, { cache: "no-store" });
          if (resp.ok) {
            const buf = Buffer.from(await resp.arrayBuffer());
            if (buf.length > 0) {
              fallbackServedAppShas.add(crypto.createHash("sha256").update(buf).digest("hex"));
            }
          }
        } catch {}
      }
    }
    const servedAppSha256Source =
      browserServedAppShas.size === 1
        ? "browser_response"
        : (browserServedAppShas.size === 0 && fallbackServedAppShas.size === 1 ? "http_fallback" : null);
    const servedAppSha256 =
      servedAppSha256Source === "browser_response"
        ? Array.from(browserServedAppShas)[0]
        : (servedAppSha256Source === "http_fallback" ? Array.from(fallbackServedAppShas)[0] : null);

    const overallPassed =
      ciDurationGate.passed &&
      expectedAppBundleFetched &&
      Boolean(servedAppSha256) &&
      trustedInputPassed &&
      inPageAudioPassed &&
      unintendedErrorCount === 0 &&
      (isSoftwareWebGL || gpuPacingPassed) &&
      (opts.headless || actualPointerLockStatus === "PASS");

    const report = {
      schema: BOT_SCHEMA,
      timestamp: new Date().toISOString(),
      servedAppSha256,
      servedAppSha256Source,
      url: normalizedUrl,
      seed: opts.seed,
      durationSec: effectiveDurationSec,
      minCiDurationSec: MIN_CI_DURATION_SEC,
      thirtySecondChecksExecuted,
      ciDurationGatePassed: ciDurationGate.passed,
      thirtySecondChecks: {
        minDurationSec: MIN_CI_DURATION_SEC,
        executed: thirtySecondChecksExecuted,
        phase5AdaptiveOstCheckExecuted,
        autosaveRequired,
        autosaveObservedOk,
        adaptiveSwitchRequired,
        adaptiveSwitchOk,
      },
      mode: opts.headless ? "ci_headless" : "headed_wayland_gpu",
      fetchedModules: {
        expected: "selunecraft_app_mbt.mjs",
        fetched: expectedAppBundleFetched,
        servedAppSha256,
        servedAppSha256Source,
        urls: fetchedModuleUrls,
      },
      environment: {
        ...browser.getEnvironmentInfo(),
        webglRenderer: webgl.renderer,
        webglVendor: webgl.vendor,
        isSoftwareWebGL: webgl.isSoftware,
      },
      evidence,
      subgates,
      preGestureNegativeControl,
      cueRegistry,
      phases: {
        phase1_entry: {
          preGesturePassed: preGestureNegativeControl.passed,
          cueRegistryPassed: cueRegistry.passed,
          ostRouteStatus: regAudio.ostRouteStatus ?? null,
          ostActiveId: regAudio.ostActiveId ?? null,
        },
        phase2_isolated_sfx,
        phase3_biomes_seam,
        phase4_cave_water,
        phase5_toggles_mixed,
        phase6_yaw_sweeps,
      },
      framePacing,
      loaf,
      cameraAndInput: {
        ...cameraStats,
        lockedSweep,
        unlockedDragSweep,
        keyboardSweep,
        lockDropsUnexplained: unexplainedLockDrops,
        actualPointerLockStatus,
        syntheticDomFallbackUsed,
      },
      audioSummary: {
        ostActiveIdsSeen: Array.from(ostActiveIdsSeen),
        ostSwitchCount: finalSnap?.audio?.ostSwitchCount ?? null,
        ostSwitches60s: finalSnap?.audio?.ostSwitches60s ?? null,
        ostCrossfadeHistory: Array.isArray(finalSnap?.audio?.ostCrossfadeHistory) ? finalSnap.audio.ostCrossfadeHistory : [],
        seamOscillationSwitches,
        maxLegacyBedGainAfterOst: Number(maxLegacyBedGainAfterOst.toFixed(4)),
        underwaterCutoffObservedHz: minUnderwaterCutoffHz,
        underwaterCutoffPassed,
        listenerOrderViolations: maxListenerOrderViolations,
        sfxDroppedCount: finalSnap?.audio?.sfxDroppedCount ?? null,
        sfxExpiredCount: finalSnap?.audio?.sfxExpiredCount ?? null,
        eventsPlayedTotal: finalSnap?.audio?.eventsPlayed ?? null,
        syncPairs: timeline.syncPairs,
      },
      biomes: {
        rawBiomesSeen: Array.from(rawBiomesSeen),
        effectiveBiomesSeen: Array.from(effectiveBiomesSeen),
        allThreeObserved: rawBiomesSeen.size >= 3,
        seamOscillationDurationSec,
        seamOscillationSwitches,
      },
      diagnostics: {
        ...diagnostics,
        unintendedErrorCount,
      },
      cueEventsPath,
      samples10HzCount: samples10Hz.length,
      samples10Hz,
      physicalCheck: null,
      overallPassed,
    };

    writeJson(opts.out, report);
    return report;
  } finally {
    if (samplerTimer) clearInterval(samplerTimer);
    await browser.close();
    if (ownServer) await ownServer.close();
  }
}

function writeJson(outPath, payload) {
  const serialized = JSON.stringify(payload, null, 2) + "\n";
  if (outPath) {
    const resolved = path.resolve(outPath);
    fs.mkdirSync(path.dirname(resolved), { recursive: true });
    fs.writeFileSync(resolved, serialized, "utf8");
  } else {
    process.stdout.write(serialized);
  }
}

const isMain = process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url);
if (isMain) {
  const opts = parseArgs(process.argv.slice(2));
  try {
    const report = await runEnduranceBot(opts);
    if (opts.out) {
      console.log(JSON.stringify({
        out: path.resolve(opts.out),
        mode: report.mode,
        overallPassed: report.overallPassed,
        unintendedErrorCount: report.diagnostics?.unintendedErrorCount ?? 0,
      }));
    }
    process.exit(report.overallPassed ? 0 : 1);
  } catch (err) {
    console.error(`[playtest_bot] fatal error: ${err?.stack || err}`);
    process.exit(2);
  }
}

export { runEnduranceBot, parseArgs, evaluateCiDurationGate, MIN_CI_DURATION_SEC };
