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

import fs from "node:fs";
import path from "node:path";
import { performance } from "node:perf_hooks";
import { fileURLToPath } from "node:url";
import { launchChromium, sleep } from "./lib/cdp_driver.mjs";
import { startFixtureServer } from "./lib/fixtures_server.mjs";
import { CueTimelineRecorder } from "./lib/sync_markers.mjs";

const BOT_SCHEMA = "selunecraft-live-playtest-bot/1";
const EXPECTED_CUES_DEFAULT = 26;
const TWO_PI = Math.PI * 2;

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
    else if (a === "--cue-events") opts.cueEvents = argv[++i];
    else if (a === "--root-dir") opts.rootDir = argv[++i];
    else if (a === "--chromium") opts.chromiumBin = argv[++i];
    else if (a === "--headless") opts.headless = true;
    else if (a === "--ci") { opts.ci = true; opts.headless = true; }
    else if (a === "--physical-check") opts.physicalCheck = true;
    else if (a === "--duration-sec") opts.durationSec = Math.max(6, Number(argv[++i]) || 60);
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
    return {
      gameNowMs,
      audio,
      input,
      fallbackPos: state ? { x: state.x, y: state.y, z: state.z, biome: state.biome, inWater: state.inWater, broken: state.brokenCount ?? state.blocksBroken ?? null } : null,
      fallbackCam: cam,
      skyLabel: hudSky || (sky ? (sky.isNight ? "NIGHT" : "DAY") : null),
      isPlaying: sc && typeof sc.isPlaying === "function" ? Boolean(sc.isPlaying()) : null,
      isContainerOpen: sc && typeof sc.isContainerOpen === "function" ? Boolean(sc.isContainerOpen()) : null,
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
  const scale = opts.durationSec / 60;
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
    const page = await browser.openPage({ width: 1280, height: 720, installObservers: true });
    const webgl = await page.getWebGLInfo();

    // =========================================================================
    // PHASE 1 (0–4 s): Strict autoplay negative control + trusted entry + 26-cue check
    // =========================================================================
    const p1Rec = timeline.startPhase("phase1_entry", null, { targetWindowSec: [0, 4] });
    timeline.beginExcluded("pre_gesture_negative_control");
    await page.navigate(normalizedUrl);
    await page.waitForCondition("Boolean(window.__SELUNECRAFT__ && window.__SELUNECRAFT__.ready)", { timeoutMs: 20000 });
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

    timeline.endExcluded();
    timeline.beginActiveMusic({ trackId: regAudio.ostActiveId ?? null, phase: "phase1_entry" });
    timeline.endPhase(p1Rec, registrySnap?.gameNowMs ?? null, {
      contextState: regAudio.contextState ?? null,
      ostActiveId: regAudio.ostActiveId ?? null,
      ostRouteStatus: regAudio.ostRouteStatus ?? null,
    });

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
            reason: "PCM verification is produced by pw_sink_capture.sh + analyze_pcm.py.",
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
        if (Number.isFinite(pos.y) && Number.isFinite(inp.skyLight)) {
          if (pos.y < 18 && inp.skyLight > 4) {
            sawLowOpenAir = true;
            if (a.ostActiveId === "ost_05_caverns_of_liquid_starlight") {
              lowOpenAirSelectedCaveOst = true;
            }
          }
          if (inp.skyLight <= 4) {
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
          skyLight: inp.skyLight ?? null,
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
    // PHASE 2 (4–14 s): Sync pulses + isolated SFX (walk >= 8 blocks, swing/hit, mine)
    // =========================================================================
    const p2StartSnap = await sampleDebugSnapshot(page);
    const p2Rec = timeline.startPhase("phase2_isolated_sfx", p2StartSnap?.gameNowMs ?? null, { targetWindowSec: [4, 14] });
    const eventsBeforeP2 = p2StartSnap?.audio?.eventsPlayed ?? 0;

    // 2a. Emit sync pulse pair (500 ms spacing)
    const syncPair = await timeline.emitSyncPair(page, { spacingMs: 500, label: "endurance_start", phase: "phase2_isolated_sfx" });

    // 2b. Isolate SFX: music=0, ambience=0, sfx=100
    timeline.endActiveMusic({ reason: "entering_isolated_sfx" });
    timeline.beginExcluded("isolated_sfx_music_zero");
    await setVolumes(page, { master: 100, music: 0, ambience: 0, sfx: 100 });
    await sleep(scaledMs(0.6));

    // 2c. Walk >= 8 blocks using trusted KeyW
    const walkStartPos = getPos(await sampleDebugSnapshot(page));
    let walkDist = 0;
    let lastPos = walkStartPos;
    await page.keyDown("KeyW");
    const walkBudgetMs = scaledMs(3.4);
    const walkStartMs = performance.now();
    let stepLogTick = 0;
    while (performance.now() - walkStartMs < walkBudgetMs && walkDist < 10.0) {
      await sleep(220);
      stepLogTick++;
      const s = await sampleDebugSnapshot(page);
      const cur = getPos(s);
      if (Number.isFinite(cur.x) && Number.isFinite(lastPos.x)) {
        const seg = Math.hypot(cur.x - lastPos.x, cur.z - lastPos.z);
        walkDist += seg;
        if (seg < 0.08 && stepLogTick % 2 === 0) {
          await page.keyPress("Space", { holdMs: 80 });
        }
        lastPos = cur;
      }
      if (stepLogTick <= 6) {
        timeline.recordCueEvent({
          kind: "footstep",
          cueId: s?.audio?.lastCue || "step_grass",
          category: "isolated_sfx",
          phase: "phase2_isolated_sfx",
          gameMonoMs: s?.gameNowMs ?? null,
          audioSnapshot: s?.audio ?? null,
        });
      }
    }
    await page.keyUp("KeyW");
    await sleep(180);

    // 2d. Air sword swing + combat hit check
    const preSwingSnap = await sampleDebugSnapshot(page);
    await page.click(canvasCenter.x, canvasCenter.y, { button: "left", holdMs: 70 });
    await sleep(250);
    const postSwingSnap = await sampleDebugSnapshot(page);
    timeline.recordCueEvent({
      kind: "air_swing",
      cueId: postSwingSnap?.audio?.lastCue || "combat_swing",
      category: "isolated_sfx",
      phase: "phase2_isolated_sfx",
      gameMonoMs: postSwingSnap?.gameNowMs ?? null,
      audioSnapshot: postSwingSnap?.audio ?? null,
    });

    // Second strike for potential mob hit / glance coverage
    await sleep(300);
    await page.click(canvasCenter.x, canvasCenter.y, { button: "left", holdMs: 70 });
    await sleep(220);
    const postHitSnap = await sampleDebugSnapshot(page);
    timeline.recordCueEvent({
      kind: "combat_strike",
      cueId: postHitSnap?.audio?.lastCue || "hurt_impact",
      category: "isolated_sfx",
      phase: "phase2_isolated_sfx",
      gameMonoMs: postHitSnap?.gameNowMs ?? null,
      audioSnapshot: postHitSnap?.audio ?? null,
    });

    // 2e. Pitch down toward ground block and hold left-click for mining contact + stage + break
    await page.keyDown("KeyK");
    await sleep(450);
    await page.keyUp("KeyK");
    await sleep(120);

    await page.mouseDown(canvasCenter.x, canvasCenter.y, { button: "left", buttons: 1 });
    await sleep(120);
    const mineContactSnap = await sampleDebugSnapshot(page);
    timeline.recordCueEvent({
      kind: "mine_contact",
      cueId: mineContactSnap?.audio?.lastCue || "mine_stone",
      category: "isolated_sfx",
      phase: "phase2_isolated_sfx",
      gameMonoMs: mineContactSnap?.gameNowMs ?? null,
      audioSnapshot: mineContactSnap?.audio ?? null,
    });

    await sleep(scaledMs(0.7));
    const mineStageSnap = await sampleDebugSnapshot(page);
    timeline.recordCueEvent({
      kind: "mine_stage",
      cueId: mineStageSnap?.audio?.lastCue || "mine_stone",
      category: "isolated_sfx",
      phase: "phase2_isolated_sfx",
      gameMonoMs: mineStageSnap?.gameNowMs ?? null,
      audioSnapshot: mineStageSnap?.audio ?? null,
    });

    await sleep(scaledMs(0.9));
    await page.mouseUp(canvasCenter.x, canvasCenter.y, { button: "left", buttons: 0 });
    const mineBreakSnap = await sampleDebugSnapshot(page);
    timeline.recordCueEvent({
      kind: "mine_break",
      cueId: mineBreakSnap?.audio?.lastCue || "mine_stone",
      category: "isolated_sfx",
      phase: "phase2_isolated_sfx",
      gameMonoMs: mineBreakSnap?.gameNowMs ?? null,
      audioSnapshot: mineBreakSnap?.audio ?? null,
    });

    // Level pitch back up
    await page.keyDown("KeyI");
    await sleep(420);
    await page.keyUp("KeyI");

    // Restore default audio mix
    await setVolumes(page, { master: 100, music: 75, ambience: 80, sfx: 90 });
    timeline.endExcluded();
    timeline.beginActiveMusic({ trackId: mineBreakSnap?.audio?.ostActiveId ?? null, phase: "phase3_biomes_seam" });
    await sleep(300);

    const p2EndSnap = await sampleDebugSnapshot(page);
    const phase2_isolated_sfx = {
      syncPairOk: syncPair.ok,
      syncPairSpacingMs: syncPair.measuredSpacingMs,
      walkDistanceBlocks: Number(walkDist.toFixed(2)),
      walkedAtLeast8Blocks: walkDist >= 8.0,
      eventsPlayedDelta: (p2EndSnap?.audio?.eventsPlayed ?? 0) - eventsBeforeP2,
      preSwingEvents: preSwingSnap?.audio?.eventsPlayed ?? null,
      postSwingEvents: postSwingSnap?.audio?.eventsPlayed ?? null,
      postMineEvents: mineBreakSnap?.audio?.eventsPlayed ?? null,
    };
    timeline.endPhase(p2Rec, p2EndSnap?.gameNowMs ?? null, phase2_isolated_sfx);

    // =========================================================================
    // PHASE 3 (14–38 s): Multi-biome traversal + 6 s seam oscillation (1.5 s reversals)
    // =========================================================================
    const p3StartSnap = await sampleDebugSnapshot(page);
    const p3Rec = timeline.startPhase("phase3_biomes_seam", p3StartSnap?.gameNowMs ?? null, { targetWindowSec: [14, 38] });
    const p3BudgetMs = scaledMs(24);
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

    // Traverse across quadrants using trusted sprint + jump + keyboard yaw turns
    const waypoints = [
      { label: "NW", turnKey: "KeyJ", turnMs: 350, runMs: scaledMs(5.0) },
      { label: "NE", turnKey: "KeyL", turnMs: 900, runMs: scaledMs(5.5) },
      { label: "SW", turnKey: "KeyL", turnMs: 1100, runMs: scaledMs(5.5) },
      { label: "SE", turnKey: "KeyJ", turnMs: 700, runMs: scaledMs(4.5) },
    ];

    for (const wp of waypoints) {
      if (performance.now() - p3StartMs >= p3BudgetMs) break;
      await page.keyDown(wp.turnKey);
      await sleep(wp.turnMs);
      await page.keyUp(wp.turnKey);

      await page.keyDown("ControlLeft");
      await page.keyDown("KeyW");
      const legStart = performance.now();
      let prevLegPos = getPos(await sampleDebugSnapshot(page));

      while (performance.now() - legStart < wp.runMs && performance.now() - p3StartMs < p3BudgetMs) {
        await sleep(280);
        const s = await sampleDebugSnapshot(page);
        const curPos = getPos(s);
        const b = getBiome(s);
        if (b.raw && prevBiomeName && b.raw !== prevBiomeName && !seamOscillationDone) {
          await page.keyUp("KeyW");
          await page.keyUp("ControlLeft");
          await runSeamOscillation();
          await page.keyDown("ControlLeft");
          await page.keyDown("KeyW");
        }
        if (b.raw) prevBiomeName = b.raw;

        if (Number.isFinite(curPos.x) && Number.isFinite(prevLegPos.x)) {
          const moved = Math.hypot(curPos.x - prevLegPos.x, curPos.z - prevLegPos.z);
          if (moved < 0.12) {
            await page.keyPress("Space", { holdMs: 85 });
          }
          prevLegPos = curPos;
        }
        // Bounce away from world boundary [4, 108]
        if (curPos.x < 8 || curPos.x > 104 || curPos.z < 8 || curPos.z > 104) {
          await page.keyDown("KeyL");
          await sleep(450);
          await page.keyUp("KeyL");
        }
      }
      await page.keyUp("KeyW");
      await page.keyUp("ControlLeft");
    }

    // If no seam was encountered naturally within traversal, still perform the 6 s oscillation test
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
    // PHASE 4 (38–46 s): Low open canyon vs cave + water swim/exit + underwater cutoff
    // =========================================================================
    const p4StartSnap = await sampleDebugSnapshot(page);
    const p4Rec = timeline.startPhase("phase4_cave_water", p4StartSnap?.gameNowMs ?? null, { targetWindowSec: [38, 46] });
    const p4BudgetMs = scaledMs(8);
    const p4StartMs = performance.now();

    let waterEntered = false;
    let waterExited = false;
    let ostContinuousInWater = true;

    // Explore downhill / across shoreline to observe low open air, water entry & bank exit
    await page.keyDown("KeyW");
    while (performance.now() - p4StartMs < p4BudgetMs) {
      await sleep(250);
      const s = await sampleDebugSnapshot(page);
      const pos = getPos(s);
      const inWater = Boolean(s?.audio?.eyeUnderwater || s?.fallbackPos?.inWater || (Number.isFinite(pos.y) && pos.y <= 15.2));
      if (inWater && !waterEntered) {
        waterEntered = true;
        timeline.recordCueEvent({
          kind: "splash_water",
          cueId: "splash_water",
          category: "mixed_sfx",
          phase: "phase4_cave_water",
          gameMonoMs: s?.gameNowMs ?? null,
          audioSnapshot: s?.audio ?? null,
        });
        // Wait up to 1.5 s submerged to observe underwater lowpass cutoff <= 1200 Hz
        await sleep(Math.min(1400, Math.max(400, p4BudgetMs - (performance.now() - p4StartMs) - 1800)));
        const subSnap = await sampleDebugSnapshot(page);
        if (subSnap?.audio?.ostDeckPlaying === false && subSnap?.audio?.musicActive === false) {
          ostContinuousInWater = false;
        }
        // Hold Space + KeyW to climb out of h=14/15 bank
        await page.keyDown("Space");
        await sleep(Math.min(1800, Math.max(400, p4BudgetMs - (performance.now() - p4StartMs))));
        await page.keyUp("Space");
      } else if (waterEntered && !inWater) {
        waterExited = true;
      } else if (!waterEntered && Number.isFinite(pos.y) && pos.y > 22) {
        // Turn gently to seek lower elevation / water
        await page.keyDown("KeyL");
        await sleep(260);
        await page.keyUp("KeyL");
      }
    }
    await page.keyUp("KeyW");
    await page.keyUp("Space");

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
    // PHASE 5 (46–52 s): Trusted KeyT with repeat + Inventory open/craft/close + mixed SFX
    // =========================================================================
    const p5StartSnap = await sampleDebugSnapshot(page);
    const p5Rec = timeline.startPhase("phase5_toggles_mixed", p5StartSnap?.gameNowMs ?? null, { targetWindowSec: [46, 52] });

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
    // Attempt a craft click if a craft result or craft recipe button is clickable
    const craftAttempted = await page.evalJs(`(() => {
      const btn = document.querySelector("#inv-craft-output, .craft-recipe-btn:not([disabled]), [data-craft-recipe]:not([disabled])");
      return Boolean(btn);
    })()`);
    if (craftAttempted) {
      try {
        await page.clickSelector("#inv-craft-output, .craft-recipe-btn:not([disabled]), [data-craft-recipe]:not([disabled])");
        await sleep(180);
      } catch {
        // non-fatal if recipe had no ingredients
      }
    }
    await page.keyPress("Escape", { holdMs: 50 });
    await sleep(300);
    const invClosedSnap = await sampleDebugSnapshot(page);
    const inventoryClosedCleanly = !invClosedSnap?.isContainerOpen;

    // 5c. Mixed SFX over active OST (footsteps, combat, mining)
    await page.click(canvasCenter.x, canvasCenter.y, { holdMs: 40 });
    await sleep(150);

    // Mixed footsteps
    await page.keyDown("KeyW");
    await sleep(scaledMs(1.2));
    const mixStepSnap = await sampleDebugSnapshot(page);
    timeline.recordCueEvent({
      kind: "mixed_footstep",
      cueId: mixStepSnap?.audio?.lastCue || "step_grass",
      category: "mixed_sfx",
      phase: "phase5_toggles_mixed",
      gameMonoMs: mixStepSnap?.gameNowMs ?? null,
      audioSnapshot: mixStepSnap?.audio ?? null,
    });
    await page.keyUp("KeyW");

    // Mixed combat swing
    await page.click(canvasCenter.x, canvasCenter.y, { button: "left", holdMs: 70 });
    await sleep(220);
    const mixCombatSnap = await sampleDebugSnapshot(page);
    timeline.recordCueEvent({
      kind: "mixed_combat",
      cueId: mixCombatSnap?.audio?.lastCue || "combat_swing",
      category: "mixed_sfx",
      phase: "phase5_toggles_mixed",
      gameMonoMs: mixCombatSnap?.gameNowMs ?? null,
      audioSnapshot: mixCombatSnap?.audio ?? null,
    });

    // Mixed mining
    await page.keyDown("KeyK");
    await sleep(380);
    await page.keyUp("KeyK");
    await page.mouseDown(canvasCenter.x, canvasCenter.y, { button: "left", buttons: 1 });
    await sleep(scaledMs(1.0));
    await page.mouseUp(canvasCenter.x, canvasCenter.y, { button: "left", buttons: 0 });
    const mixMineSnap = await sampleDebugSnapshot(page);
    timeline.recordCueEvent({
      kind: "mixed_mining",
      cueId: mixMineSnap?.audio?.lastCue || "mine_stone",
      category: "mixed_sfx",
      phase: "phase5_toggles_mixed",
      gameMonoMs: mixMineSnap?.gameNowMs ?? null,
      audioSnapshot: mixMineSnap?.audio ?? null,
    });
    await page.keyDown("KeyI");
    await sleep(350);
    await page.keyUp("KeyI");

    const p5EndSnap = await sampleDebugSnapshot(page);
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
      duckGainDbObserved: mixCombatSnap?.audio?.duckGainDb ?? mixMineSnap?.audio?.duckGainDb ?? null,
    };
    timeline.endPhase(p5Rec, p5EndSnap?.gameNowMs ?? null, phase5_toggles_mixed);

    // =========================================================================
    // PHASE 6 (52–60 s): Hold W during 360° unwrapped yaw sweeps (locked / drag / IJKL)
    // =========================================================================
    const p6StartSnap = await sampleDebugSnapshot(page);
    const p6Rec = timeline.startPhase("phase6_yaw_sweeps", p6StartSnap?.gameNowMs ?? null, { targetWindowSec: [52, 60] });

    // 6a. Locked pointer path (W + mouse sweep)
    await page.click(canvasCenter.x, canvasCenter.y, { holdMs: 40 });
    await sleep(250);
    const lockBefore = await sampleDebugSnapshot(page);
    const lockYaw0 = getYaw(lockBefore);
    await page.keyDown("KeyW");
    const lockedSteps = 20;
    for (let i = 0; i < lockedSteps; i++) {
      await page.mouseMove(canvasCenter.x + ((i + 1) * 28) % 360, canvasCenter.y, { buttons: 0 });
      await sleep(Math.max(25, Math.round(scaledMs(2.0) / lockedSteps)));
    }
    await page.keyUp("KeyW");
    const lockAfter = await sampleDebugSnapshot(page);
    const lockedSweep = {
      domLockedSeen: Boolean(lockBefore?.input?.domLocked || lockAfter?.input?.domLocked || lockBefore?.pointerLockElementId || lockAfter?.pointerLockElementId),
      effectiveLockedSeen: Boolean(lockBefore?.input?.effectiveLocked || lockAfter?.input?.effectiveLocked),
      yawDeltaRad: Number.isFinite(lockYaw0) && Number.isFinite(getYaw(lockAfter))
        ? Number((getYaw(lockAfter) - lockYaw0).toFixed(4))
        : null,
    };

    // 6b. Unlocked drag path (Escape to unlock, verify idle mouse has 0 yaw change, then W + drags)
    intentionalUnlockWindowUntil = performance.now() + 2500;
    await page.keyPress("Escape", { holdMs: 50 });
    await sleep(300);
    // Ensure modal isn't open (if Escape opened pause, close pause without re-locking or continue unlocked)
    const afterEsc = await sampleDebugSnapshot(page);
    if (afterEsc?.isPlaying === false) {
      const resumeBox = await page.getElementCenter("#btn-play");
      if (resumeBox) await page.click(resumeBox.x, resumeBox.y, { holdMs: 40 });
      await sleep(200);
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
    for (let d = 0; d < 3; d++) {
      await page.drag(canvasCenter.x - 180, canvasCenter.y, canvasCenter.x + 180, canvasCenter.y, {
        steps: 10,
        durationMs: Math.max(180, Math.round(scaledMs(0.65))),
      });
      await sleep(60);
    }
    await page.keyUp("KeyW");
    const dragYaw1 = getYaw(await sampleDebugSnapshot(page));
    const unlockedDragSweep = {
      idleYawDeltaRad: Number(idleUnlockedYawDelta.toFixed(5)),
      idleMouseZeroYaw: idleUnlockedYawDelta < 1e-4,
      yawDeltaRad: Number.isFinite(dragYaw0) && Number.isFinite(dragYaw1)
        ? Number((dragYaw1 - dragYaw0).toFixed(4))
        : null,
    };

    // 6c. I/J/K/L keyboard look sweep (hold W + KeyL for full 360° turn, verify pitch bounds)
    const kbYaw0 = getYaw(await sampleDebugSnapshot(page));
    await page.keyDown("KeyW");
    await page.keyDown("KeyL");
    const kbDeadline = performance.now() + scaledMs(3.4);
    let kbYawDelta = 0;
    while (performance.now() - kbDeadline < 0) {
      await sleep(100);
      const s = await sampleDebugSnapshot(page);
      const curY = getYaw(s);
      if (Number.isFinite(kbYaw0) && Number.isFinite(curY)) {
        kbYawDelta = Math.abs(curY - kbYaw0);
        if (kbYawDelta >= TWO_PI) break;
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
      reachedFullTurn: kbYawDelta >= TWO_PI * 0.9,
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

    // Stop samplers and gather rAF, LoAF, and diagnostics
    clearInterval(samplerTimer);
    samplerTimer = null;
    const rafData = await page.stopRafRecording();
    const loaf = await page.getLoafMetrics();
    const diagnostics = await page.collectDiagnostics();
    const finalSnap = await sampleDebugSnapshot(page);
    timeline.finalize();

    const cueEventsPath = opts.cueEvents
      ? path.resolve(opts.cueEvents)
      : (opts.out ? path.join(path.dirname(path.resolve(opts.out)), "cueEvents.json") : null);
    if (cueEventsPath) {
      timeline.writeCueEvents(cueEventsPath);
    }

    const rafStats = rafData?.stats || {
      count: 0, p50Ms: 0, p95Ms: 0, p99Ms: 0, maxMs: 0,
      over33_3MsCount: 0, over33_3MsPct: 0, over50MsCount: 0, over80MsCount: 0, maxSaveDomMs: 0,
    };
    const isSoftwareWebGL = Boolean(opts.headless || webgl.isSoftware);
    const gpuPacingThresholds = {
      p95MaxMs: 20.0,
      p99MaxMs: 33.3,
      maxMs: 80.0,
      over33_3PctMax: 1.0,
      saveDomMaxMs: 8.0,
    };
    const gpuPacingPassed =
      rafStats.count > 0 &&
      rafStats.p95Ms <= gpuPacingThresholds.p95MaxMs &&
      rafStats.p99Ms <= gpuPacingThresholds.p99MaxMs &&
      rafStats.maxMs <= gpuPacingThresholds.maxMs &&
      rafStats.over33_3MsPct < gpuPacingThresholds.over33_3PctMax &&
      rafStats.maxSaveDomMs <= gpuPacingThresholds.saveDomMaxMs;

    const framePacing = {
      ...rafStats,
      thresholds: gpuPacingThresholds,
      status: isSoftwareWebGL ? "UNSUPPORTED_ENV" : (gpuPacingPassed ? "PASS" : "FAIL"),
      passed: isSoftwareWebGL ? null : gpuPacingPassed,
      reason: isSoftwareWebGL
        ? "Headless/software WebGL cannot establish real GPU frame pacing."
        : (gpuPacingPassed ? "Within real-GPU p95/p99/max/save-slice budgets." : "Exceeded real-GPU frame pacing or save-slice budget."),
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

    const trustedInputPassed =
      unintendedErrorCount === 0 &&
      phase5_toggles_mixed.skyFlippedOnce &&
      phase5_toggles_mixed.noStickyFocusAfterKeyT &&
      phase5_toggles_mixed.inventoryOpened &&
      phase5_toggles_mixed.inventoryClosedCleanly &&
      unlockedDragSweep.idleMouseZeroYaw &&
      (cameraStats.pitchWithinBounds !== false) &&
      (cameraStats.yawWithin1e4 !== false);

    const inPageAudioPassed =
      preGestureNegativeControl.passed &&
      cueRegistry.passed &&
      phase3_biomes_seam.zeroSpuriousSeamSwitches &&
      phase4_cave_water.lowOpenAirPass &&
      phase5_toggles_mixed.noLegacyBedBleed &&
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
        reason: "Host PipeWire PCM evidence is evaluated by analyze_pcm.py from pw_sink_capture.sh WAV + cueEvents.json.",
      },
      physical_host_input: {
        status: "OPEN_HOST_REQUIRED",
        scope: "requires_physical_check_flag",
        reason: "Run with --physical-check on the live headed device for physical touchpad/mouse evidence.",
      },
    };

    const subgates = {
      gpuPacing: { status: framePacing.status, reason: framePacing.reason },
      actualPointerLock: {
        status: actualPointerLockStatus,
        reason: opts.headless
          ? "Headless Chromium does not exercise real Wayland pointer lock."
          : (actualPointerLockStatus === "PASS" ? "Observed DOM + effective Wayland pointer lock." : "Failed to confirm Wayland pointer lock."),
      },
    };

    const overallPassed =
      trustedInputPassed &&
      inPageAudioPassed &&
      unintendedErrorCount === 0 &&
      (isSoftwareWebGL || gpuPacingPassed) &&
      (opts.headless || actualPointerLockStatus === "PASS");

    const report = {
      schema: BOT_SCHEMA,
      timestamp: new Date().toISOString(),
      url: normalizedUrl,
      seed: opts.seed,
      durationSec: opts.durationSec,
      mode: opts.headless ? "ci_headless" : "headed_wayland_gpu",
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
      },
      audioSummary: {
        ostActiveIdsSeen: Array.from(ostActiveIdsSeen),
        ostSwitchCount: finalSnap?.audio?.ostSwitchCount ?? null,
        ostSwitches60s: finalSnap?.audio?.ostSwitches60s ?? null,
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

export { runEnduranceBot };
