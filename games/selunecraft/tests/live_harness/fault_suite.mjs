#!/usr/bin/env node
/**
 * SelûneCraft Tier 3 Layer 3 Deterministic CDP Fault Matrix (F1–F9).
 *
 * CLI:
 *   node fault_suite.mjs --base-url <URL> --out <OUT.json>
 *     [--headless] [--ci] [--only F1,F2,...] [--root-dir <DIR>] [--chromium <BIN>]
 *
 * Runs each selected scenario F1–F9 in a clean temporary Chromium profile using
 * CDP `Fetch.enable`, trusted CDP input, and narrowly scoped fault hooks from
 * `window.__selunecraftFaultHooks`. Enforces exact narrow allowlists for expected
 * injected errors and fails on any unintended console, page, HTTP, or CSP error.
 */

import crypto from "node:crypto";
import fs from "node:fs";
import path from "node:path";
import { performance } from "node:perf_hooks";
import { fileURLToPath } from "node:url";
import { launchChromium, sleep } from "./lib/cdp_driver.mjs";
import { startFixtureServer } from "./lib/fixtures_server.mjs";

const FAULT_SUITE_SCHEMA = "selunecraft-fault-suite/1";
const ALL_SCENARIO_IDS = ["F1", "F2", "F3", "F4", "F5", "F6", "F7", "F8", "F9"];

// Deadlines from SOL-NAV-AUDIO-MODELING-SPEC.md Section 2
const DEADLINES = Object.freeze({
  LOCK_RESPONSE_MS: 1000,
  STALL_HINT_MS: 1500,
  MANIFEST_LOAD_MS: 12000,
  READY_ROUTE_START_MS: 3000,
  BOUNDED_FALLBACK_MS: 5000,
  MANIFEST_ACTIVATION_EXPIRY_DELAY_MS: 6500,
  ESCAPE_COOLDOWN_MS: 1250,
});

// Aligned with Dreamscape KG workspace `ws-selunecraft-v021` FaultScenario nodes
const SCENARIO_META = Object.freeze({
  F1: {
    nodeId: "fault:F1",
    name: "F1 Strict Autoplay Negative Control",
    reqs: ["SC2-AUD-001"],
    evidenceClasses: ["in_page_audio_meter", "trusted_chromium_input"],
  },
  F2: {
    nodeId: "fault:F2",
    name: "F2 Manifest Delay 6500ms Activation Expiry",
    reqs: ["SC2-AUD-003"],
    evidenceClasses: ["in_page_audio_meter", "trusted_chromium_input"],
  },
  F3: {
    nodeId: "fault:F3",
    name: "F3 Manifest 404 vs Album Metadata Failure",
    reqs: ["SC2-AUD-003", "SC2-AUD-008"],
    evidenceClasses: ["in_page_audio_meter", "trusted_chromium_input"],
  },
  F4: {
    nodeId: "fault:F4",
    name: "F4 Deck NotAllowedError While SFX Running",
    reqs: ["SC2-AUD-002", "SC2-AUD-004"],
    evidenceClasses: ["in_page_audio_meter", "reducer_injection"],
  },
  F5: {
    nodeId: "fault:F5",
    name: "F5 Routed Zero-Signal Fixture & P0 Stall Recovery",
    reqs: ["SC2-AUD-006", "SC2-OST-006"],
    evidenceClasses: ["host_pipewire_pcm", "reducer_injection"],
  },
  F6: {
    nodeId: "fault:F6",
    name: "F6 Stale Attempt A After B & Single-Flight 100ms Ticks",
    reqs: ["SC2-AUD-005", "SC2-OST-005"],
    evidenceClasses: ["in_page_audio_meter", "reducer_injection"],
  },
  F7: {
    nodeId: "fault:F7",
    name: "F7 Raw NotSupported, Escape 1250ms, 16-Zero & Zombie Lock",
    reqs: ["SC2-NAV-010", "SC2-NAV-011", "SC2-NAV-012"],
    evidenceClasses: ["reducer_injection", "trusted_chromium_input"],
  },
  F8: {
    nodeId: "fault:F8",
    name: "F8 Ownership Loss Modal/Focusout/Blur/Iframe Exit",
    reqs: ["SC2-NAV-007", "SC2-NAV-013"],
    evidenceClasses: ["trusted_chromium_input"],
  },
  F9: {
    nodeId: "fault:F9",
    name: "F9 Pointer Stall 1.5s Hint & Explicit Mute",
    reqs: ["SC2-AUD-004", "SC2-NAV-006"],
    evidenceClasses: ["reducer_injection", "trusted_chromium_input"],
  },
});

function parseArgs(argv) {
  const opts = {
    baseUrl: null,
    out: null,
    rootDir: null,
    chromiumBin: null,
    headless: false,
    ci: false,
    only: null,
  };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === "--base-url" || a === "--url") opts.baseUrl = argv[++i];
    else if (a === "--out") opts.out = argv[++i];
    else if (a === "--root-dir" || a === "--site-root") opts.rootDir = argv[++i];
    else if (a === "--profile-dir") { ++i; }
    else if (a === "--chromium") opts.chromiumBin = argv[++i];
    else if (a === "--headless") opts.headless = true;
    else if (a === "--ci") { opts.ci = true; opts.headless = true; }
    else if (a === "--only") {
      opts.only = (argv[++i] || "")
        .split(",")
        .map((s) => s.trim().toUpperCase())
        .filter((s) => ALL_SCENARIO_IDS.includes(s));
    } else if (a === "--help" || a === "-h") {
      console.log(
        "Usage: node fault_suite.mjs --base-url <URL> --out <OUT.json> [--headless] [--ci] [--only F1,F2,...] [--root-dir <DIR>] [--chromium <BIN>]",
      );
      process.exit(0);
    }
  }
  return opts;
}

async function resolveUrls(baseUrl) {
  const u = new URL(baseUrl);
  const origin = u.origin;
  const pathname = u.pathname;

  if (pathname.endsWith("/play/index.html")) {
    return { origin, gameUrl: `${origin}/play/index.html`, launcherUrl: `${origin}/selunecraft-launcher.html` };
  }
  if (pathname.endsWith("/web/index.html")) {
    return { origin, gameUrl: `${origin}/web/index.html`, launcherUrl: `${origin}/index.html` };
  }
  if (pathname.endsWith("/selunecraft-launcher.html")) {
    return { origin, gameUrl: `${origin}/play/index.html`, launcherUrl: `${origin}/selunecraft-launcher.html` };
  }

  // Probe server layout cleanly
  const probe = async (p) => {
    try {
      const r = await fetch(`${origin}${p}`, { method: "HEAD" });
      return r.ok;
    } catch {
      return false;
    }
  };
  if (await probe("/play/index.html")) {
    const hasSiteLauncher = await probe("/selunecraft-launcher.html");
    return {
      origin,
      gameUrl: `${origin}/play/index.html`,
      launcherUrl: `${origin}${hasSiteLauncher ? "/selunecraft-launcher.html" : "/index.html"}`,
    };
  }
  if (await probe("/web/index.html")) {
    return {
      origin,
      gameUrl: `${origin}/web/index.html`,
      launcherUrl: `${origin}/index.html`,
    };
  }
  return {
    origin,
    gameUrl: baseUrl,
    launcherUrl: origin,
  };
}

function gameUrlWithParams(gameUrl, extra = {}) {
  const u = new URL(gameUrl);
  const defaults = { seed: "42", mode: "survival", difficulty: "moonmeadow", tod: "day" };
  for (const [k, v] of Object.entries({ ...defaults, ...extra })) {
    if (v === null || v === undefined) u.searchParams.delete(k);
    else u.searchParams.set(k, String(v));
  }
  return u.toString();
}

async function readPageState(page, { iframeSelector = null } = {}) {
  const expr = iframeSelector
    ? `(() => {
        const frame = document.querySelector(${JSON.stringify(iframeSelector)});
        const w = frame?.contentWindow;
        const d = frame?.contentDocument;
        if (!w || !d) return { frameReady: false };
        const audio = typeof w.__selunecraftAudioDebug === "function" ? w.__selunecraftAudioDebug() : null;
        const input = typeof w.__selunecraftInputDebug === "function" ? w.__selunecraftInputDebug() : null;
        const sc = w.__SELUNECRAFT__ || null;
        const enableBtn = d.getElementById("btn-enable-music");
        const unlockBanner = d.getElementById("audio-unlock-banner");
        const ostEnableBtn = d.getElementById("ost-enable-btn");
        const enableMusicAvailable = Boolean(
          (enableBtn && !enableBtn.disabled && !enableBtn.classList.contains("hidden")) ||
          (unlockBanner && !unlockBanner.classList.contains("hidden")) ||
          (ostEnableBtn && !ostEnableBtn.disabled)
        );
        return {
          frameReady: Boolean(sc && sc.ready),
          audio,
          input,
          hooks: w.__selunecraftFaultHooks ? Object.keys(w.__selunecraftFaultHooks) : [],
          worldEnteredOrLoaded: sc && typeof sc.getWorldEnteredOrLoaded === "function" ? Boolean(sc.getWorldEnteredOrLoaded()) : null,
          isPlaying: sc && typeof sc.isPlaying === "function" ? Boolean(sc.isPlaying()) : null,
          isContainerOpen: sc && typeof sc.isContainerOpen === "function" ? Boolean(sc.isContainerOpen()) : null,
          enableMusicAvailable,
          userActivationActive: Boolean(w.navigator?.userActivation?.isActive),
          hasBeenActive: Boolean(w.navigator?.userActivation?.hasBeenActive),
          activeElementId: d.activeElement?.id || null,
        };
      })()`
    : `(() => {
        const audio = typeof window.__selunecraftAudioDebug === "function" ? window.__selunecraftAudioDebug() : null;
        const input = typeof window.__selunecraftInputDebug === "function" ? window.__selunecraftInputDebug() : null;
        const sc = window.__SELUNECRAFT__ || null;
        const state = sc && typeof sc.getState === "function" ? sc.getState() : null;
        const enableBtn = document.getElementById("btn-enable-music");
        const unlockBanner = document.getElementById("audio-unlock-banner");
        const ostEnableBtn = document.getElementById("ost-enable-btn");
        const enableMusicAvailable = Boolean(
          (enableBtn && !enableBtn.disabled && !enableBtn.classList.contains("hidden")) ||
          (unlockBanner && !unlockBanner.classList.contains("hidden")) ||
          (ostEnableBtn && !ostEnableBtn.disabled)
        );
        return {
          ready: Boolean(sc && sc.ready),
          audio,
          input,
          state: state ? { x: state.x, y: state.y, z: state.z, broken: state.brokenCount ?? state.blocksBroken ?? 0 } : null,
          hooks: window.__selunecraftFaultHooks ? Object.keys(window.__selunecraftFaultHooks) : [],
          worldEnteredOrLoaded: sc && typeof sc.getWorldEnteredOrLoaded === "function" ? Boolean(sc.getWorldEnteredOrLoaded()) : null,
          isPlaying: sc && typeof sc.isPlaying === "function" ? Boolean(sc.isPlaying()) : null,
          isContainerOpen: sc && typeof sc.isContainerOpen === "function" ? Boolean(sc.isContainerOpen()) : null,
          enableMusicAvailable,
          userActivationActive: Boolean(navigator?.userActivation?.isActive),
          hasBeenActive: Boolean(navigator?.userActivation?.hasBeenActive),
          activeElementId: document.activeElement?.id || null,
          hidden: document.hidden,
          hasFocus: document.hasFocus(),
        };
      })()`;
  return page.evalJs(expr);
}

async function waitGameReady(page, timeoutMs = 20000) {
  await page.waitForCondition("Boolean(window.__SELUNECRAFT__ && window.__SELUNECRAFT__.ready)", { timeoutMs });
}

async function enterGameTrusted(page) {
  const playBox = await page.getElementCenter("#btn-play");
  if (playBox) {
    await page.click(playBox.x, playBox.y, { holdMs: 50 });
  } else {
    await page.clickSelector("#gl-canvas");
  }
  await sleep(600);
}

function filterDiagnostics(diag, allowlist = {}) {
  const consoleAllow = allowlist.console || [];
  const httpAllow = allowlist.http || [];
  const failedAllow = allowlist.failed || [];

  const matchesAny = (str, patterns) => patterns.some((re) => re.test(str));
  const allowed = [];

  const unexpectedConsole = [];
  for (const e of [...(diag.consoleErrors || []), ...(diag.logErrors || [])]) {
    const msg = String(e.text || "");
    if (matchesAny(msg, consoleAllow)) allowed.push({ kind: "console", text: msg });
    else unexpectedConsole.push(e);
  }

  const unexpectedHttp = [];
  for (const e of diag.httpErrors || []) {
    const sig = `${e.status} ${e.url}`;
    if (matchesAny(sig, httpAllow)) allowed.push({ kind: "http", text: sig });
    else unexpectedHttp.push(e);
  }

  const unexpectedFailed = [];
  for (const e of diag.failedRequests || []) {
    if (e.canceled || /ERR_ABORTED/i.test(e.errorText)) {
      if (matchesAny(e.errorText, failedAllow)) {
        allowed.push({ kind: "failed", text: e.errorText });
      }
      continue;
    }
    if (matchesAny(e.errorText, failedAllow)) allowed.push({ kind: "failed", text: e.errorText });
    else unexpectedFailed.push(e);
  }

  const fetchedModuleUrls = Array.isArray(diag.fetchedModuleUrls) ? diag.fetchedModuleUrls : [];
  const expectedAppBundleFetched = fetchedModuleUrls.some((u) => /(?:^|\/)selunecraft_app_mbt\.mjs(?:$|\?)/.test(String(u)));

  const unexpectedPage = (diag.pageErrors || []).slice();
  if (!allowlist.skipAppBundleCheck && !expectedAppBundleFetched) {
    unexpectedPage.push({
      ts: Date.now(),
      text: `C3_FETCHED_MODULE_MISSING: expected selunecraft_app_mbt.mjs was not fetched by page (fetched=${JSON.stringify(fetchedModuleUrls)})`,
      url: "",
      lineNumber: 0,
    });
  }
  const unexpectedCsp = diag.cspViolations || [];

  const unexpectedCount =
    unexpectedConsole.length +
    unexpectedPage.length +
    unexpectedHttp.length +
    unexpectedFailed.length +
    unexpectedCsp.length;

  return {
    allowedErrors: allowed,
    fetchedModuleUrls,
    expectedAppBundleFetched,
    unexpectedErrors: {
      console: unexpectedConsole,
      page: unexpectedPage,
      http: unexpectedHttp,
      failed: unexpectedFailed,
      csp: unexpectedCsp,
    },
    unexpectedCount,
  };
}

// =============================================================================
// F1: Strict autoplay negative control (direct, embedded, production no-hooks, default profile)
// =============================================================================
async function runF1(browser, urls, opts = {}) {
  const allowlist = {
    console: [/NotAllowedError|play\(\) failed because the user didn't interact/i],
  };

  // F1a: Direct ?autostart=1 passive entry
  const pageA = await browser.openPage();
  await pageA.navigate(gameUrlWithParams(urls.gameUrl, { autostart: "1" }));
  await waitGameReady(pageA);
  await sleep(800);

  const preA = await readPageState(pageA);
  const preABlocked = preA.audio?.contextState !== "running" && preA.audio?.ostDeckPlaying !== true && preA.audio?.musicActive !== true && preA.audio?.meters?.audible !== true;
  const preASaveProtected = preA.worldEnteredOrLoaded === false;
  const preAEnableVisible = Boolean(preA.enableMusicAvailable);

  // Trusted user click on canvas + Enable Music if needed
  await pageA.clickSelector("#gl-canvas");
  await sleep(700);
  let postA = await readPageState(pageA);
  if (postA.audio?.ostDeckPlaying !== true && postA.audio?.musicActive !== true) {
    const eb = (await pageA.getElementCenter("#btn-enable-music")) || (await pageA.getElementCenter("#audio-unlock-banner"));
    if (eb) {
      await pageA.click(eb.x, eb.y, { holdMs: 50 });
      await sleep(900);
      postA = await readPageState(pageA);
    }
  }
  const postAStarted = postA.audio?.contextState === "running" && (postA.audio?.ostDeckPlaying === true || postA.audio?.musicActive === true);
  const diagA = await pageA.collectDiagnostics();
  await pageA.close();

  // F1b: Embedded launcher -> #game-iframe with ?autostart=1
  const pageB = await browser.openPage();
  await pageB.navigate(urls.launcherUrl);
  await pageB.waitForCondition("Boolean(document.getElementById('btn-launch-embed') && !document.getElementById('btn-launch-embed').disabled)", { timeoutMs: 15000 });
  await pageB.clickSelector("#btn-launch-embed");
  await pageB.waitForCondition("Boolean(document.getElementById('game-iframe')?.contentWindow?.__SELUNECRAFT__?.ready)", { timeoutMs: 20000 });
  await sleep(900);

  const preB = await readPageState(pageB, { iframeSelector: "#game-iframe" });
  const preBBlocked = preB.audio?.contextState !== "running" && preB.audio?.ostDeckPlaying !== true && preB.audio?.musicActive !== true;
  const preBEnableVisible = Boolean(preB.enableMusicAvailable);
  const preBSaveProtected = preB.worldEnteredOrLoaded === false;

  // Trusted child click inside iframe
  const childCanvas = await pageB.getElementCenter("#gl-canvas", { iframeSelector: "#game-iframe" });
  if (childCanvas) await pageB.click(childCanvas.x, childCanvas.y, { holdMs: 50 });
  await sleep(700);
  let postB = await readPageState(pageB, { iframeSelector: "#game-iframe" });
  if (postB.audio?.ostDeckPlaying !== true && postB.audio?.musicActive !== true) {
    const childEnable =
      (await pageB.getElementCenter("#btn-enable-music", { iframeSelector: "#game-iframe" })) ||
      (await pageB.getElementCenter("#audio-unlock-banner", { iframeSelector: "#game-iframe" }));
    if (childEnable) {
      await pageB.click(childEnable.x, childEnable.y, { holdMs: 50 });
      await sleep(900);
      postB = await readPageState(pageB, { iframeSelector: "#game-iframe" });
    }
  }
  const postBStarted = postB.audio?.contextState === "running" && (postB.audio?.ostDeckPlaying === true || postB.audio?.musicActive === true);
  const diagB = await pageB.collectDiagnostics();
  await pageB.close();

  // F1c: Production route MUST NEVER expose fault hooks — test BOTH default launch AND ?selune_harness=1! (AUD-R1-07 / AUD-R-6)
  const pageC = await browser.openPage({ installHarnessHooks: false });
  await pageC.navigate(gameUrlWithParams(urls.gameUrl));
  await waitGameReady(pageC);
  await sleep(250);
  const prodDefaultCheck = await pageC.evalJs(`(() => {
    const inp = typeof window.__selunecraftInputDebug === "function" ? window.__selunecraftInputDebug() : null;
    return {
      faultHooksUndefined: typeof window.__selunecraftFaultHooks === "undefined",
      harnessMode: Boolean(inp?.harnessMode),
    };
  })()`);
  await pageC.navigate(gameUrlWithParams(urls.gameUrl, { selune_harness: "1" }));
  await waitGameReady(pageC);
  await sleep(250);
  const prodQueryCheck = await pageC.evalJs(`(() => {
    const inp = typeof window.__selunecraftInputDebug === "function" ? window.__selunecraftInputDebug() : null;
    return {
      faultHooksUndefined: typeof window.__selunecraftFaultHooks === "undefined",
      harnessMode: Boolean(inp?.harnessMode),
    };
  })()`);
  const prodCheck = {
    faultHooksUndefined: Boolean(prodDefaultCheck?.faultHooksUndefined && prodQueryCheck?.faultHooksUndefined),
    faultHooksUndefinedDefault: Boolean(prodDefaultCheck?.faultHooksUndefined),
    faultHooksUndefinedWithQueryFlag: Boolean(prodQueryCheck?.faultHooksUndefined),
    harnessMode: Boolean(prodDefaultCheck?.harnessMode || prodQueryCheck?.harnessMode),
  };
  const diagC = await pageC.collectDiagnostics();
  await pageC.close();

  // F1d: Clean browser with Chromium's DEFAULT autoplay policy (AUD-R1-07)
  let f1dRes = { passed: false, preHonest: false, postStarted: false, preContextState: null, postContextState: null };
  let diagD = { consoleErrors: [], consoleWarnings: [], logErrors: [], pageErrors: [], httpErrors: [], failedRequests: [], cspViolations: [] };
  const defaultBrowser = await launchChromium({
    headless: Boolean(opts.headless),
    ci: Boolean(opts.ci),
    autoplayPolicy: "default",
    chromiumBin: opts.chromiumBin || null,
  });
  try {
    const pageD = await defaultBrowser.openPage();
    await pageD.navigate(gameUrlWithParams(urls.gameUrl, { autostart: "1", selune_harness: null }));
    await waitGameReady(pageD);
    await sleep(700);
    const preD = await readPageState(pageD);
    // Under Chromium's default policy, either audio is blocked with visible Enable control, or genuinely running
    const preHonest = Boolean(
      (preD.audio?.contextState !== "running" && preD.enableMusicAvailable) ||
      (preD.audio?.contextState === "running" && (preD.audio?.ostDeckPlaying === true || preD.audio?.musicActive === true)),
    );
    await pageD.clickSelector("#gl-canvas");
    await sleep(700);
    let postD = await readPageState(pageD);
    if (postD.audio?.ostDeckPlaying !== true && postD.audio?.musicActive !== true) {
      const eb = (await pageD.getElementCenter("#btn-enable-music")) || (await pageD.getElementCenter("#audio-unlock-banner"));
      if (eb) {
        await pageD.click(eb.x, eb.y, { holdMs: 50 });
        await sleep(900);
        postD = await readPageState(pageD);
      }
    }
    const postDStarted = postD.audio?.contextState === "running" && (postD.audio?.ostDeckPlaying === true || postD.audio?.musicActive === true);
    diagD = await pageD.collectDiagnostics();
    await pageD.close();
    f1dRes = {
      passed: Boolean(preHonest && postDStarted),
      preHonest,
      postStarted: postDStarted,
      preContextState: preD.audio?.contextState ?? null,
      postContextState: postD.audio?.contextState ?? null,
      postOstDeckPlaying: postD.audio?.ostDeckPlaying ?? null,
    };
  } finally {
    await defaultBrowser.close();
  }

  const mergedDiag = mergeDiagnostics(mergeDiagnostics(diagA, diagB), mergeDiagnostics(diagC, diagD));
  const filtered = filterDiagnostics(mergedDiag, allowlist);
  const subcases = {
    F1a_direct_passive: {
      passed: Boolean(preABlocked && preAEnableVisible && preASaveProtected && postAStarted),
      preABlocked,
      preAEnableVisible,
      preASaveProtected,
      postAStarted,
      preContextState: preA.audio?.contextState ?? null,
      postContextState: postA.audio?.contextState ?? null,
      postOstDeckPlaying: postA.audio?.ostDeckPlaying ?? null,
    },
    F1b_embedded_launcher_autostart: {
      passed: Boolean(preBBlocked && preBEnableVisible && preBSaveProtected && postBStarted),
      preBBlocked,
      preBEnableVisible,
      preBSaveProtected,
      postBStarted,
      preContextState: preB.audio?.contextState ?? null,
      postContextState: postB.audio?.contextState ?? null,
      postOstDeckPlaying: postB.audio?.ostDeckPlaying ?? null,
    },
    F1c_production_no_fault_hooks: {
      passed: Boolean(prodCheck?.faultHooksUndefined && !prodCheck?.harnessMode),
      ...prodCheck,
    },
    F1d_default_autoplay_profile: f1dRes,
  };
  const passed =
    subcases.F1a_direct_passive.passed &&
    subcases.F1b_embedded_launcher_autostart.passed &&
    subcases.F1c_production_no_fault_hooks.passed &&
    subcases.F1d_default_autoplay_profile.passed &&
    filtered.unexpectedCount === 0;
  return {
    passed,
    subcases,
    checks: {
      ...subcases.F1a_direct_passive,
      ...subcases.F1b_embedded_launcher_autostart,
      faultHooksAbsentInProd: subcases.F1c_production_no_fault_hooks.passed,
      defaultAutoplayProfilePassed: subcases.F1d_default_autoplay_profile.passed,
    },
    ...filtered,
  };
}

// =============================================================================
// F2: Delay ost/manifest.json 6500 ms -> activation expires -> release 200 -> fresh action < 3 s
// =============================================================================
async function runF2(browser, urls) {
  const allowlist = {
    console: [/NotAllowedError|play\(\) failed because the user didn't interact/i],
  };

  const page = await browser.openPage();
  await page.enableFetchInterception([{ urlPattern: "*ost/manifest.json*", requestStage: "Request" }]);

  let manifestIntercepted = false;
  let releaseManifest = null;
  const manifestReleasedPromise = new Promise((resolve) => { releaseManifest = resolve; });

  page.addFetchHandler(async (req, controls) => {
    if (req.url.includes("ost/manifest.json") && !manifestIntercepted) {
      manifestIntercepted = true;
      await manifestReleasedPromise;
      await controls.continueRequest();
      return { action: "handled" };
    }
    return { action: "continue" };
  });

  await page.navigate(gameUrlWithParams(urls.gameUrl));
  await waitGameReady(page);

  // Perform trusted entry while ost/manifest.json is delayed
  await enterGameTrusted(page);
  const enterDoneMs = performance.now();
  const duringDelay = await readPageState(page);

  // Wait full 6500 ms AFTER the entry gesture completes so Chromium's ~5 s transient user activation expires
  const remaining = Math.max(0, DEADLINES.MANIFEST_ACTIVATION_EXPIRY_DELAY_MS - (performance.now() - enterDoneMs));
  await sleep(remaining);

  const beforeRelease = await readPageState(page);
  const activationExpired = beforeRelease.userActivationActive === false;

  // Release ost/manifest.json HTTP 200
  releaseManifest();
  await sleep(800);

  const afterRelease = await readPageState(page);
  const intentSurvived = Boolean(
    afterRelease.audio?.ostDesiredId ||
    afterRelease.enableMusicAvailable ||
    afterRelease.audio?.ostDeckPlaying,
  );

  // Fresh trusted action -> must start ready deck within 3 s!
  const retryStartMs = performance.now();
  const enableBox =
    (await page.getElementCenter("#btn-enable-music")) ||
    (await page.getElementCenter("#audio-unlock-banner"));
  if (enableBox) {
    await page.click(enableBox.x, enableBox.y, { holdMs: 50 });
  } else {
    await page.keyPress("KeyU", { holdMs: 50 });
  }

  let startedWithin3s = false;
  let startElapsedMs = null;
  while (performance.now() - retryStartMs <= DEADLINES.READY_ROUTE_START_MS) {
    const s = await readPageState(page);
    if (s.audio?.ostDeckPlaying === true || s.audio?.musicActive === true) {
      startedWithin3s = true;
      startElapsedMs = Math.round(performance.now() - retryStartMs);
      break;
    }
    await sleep(100);
  }

  const diag = await page.collectDiagnostics();
  await page.close();
  const filtered = filterDiagnostics(diag, allowlist);

  const checks = {
    manifestIntercepted,
    activationExpired,
    intentSurvived,
    startedWithin3s,
    startElapsedMs,
    statusDuringDelay: duringDelay.audio?.ostRouteStatus ?? null,
    statusAfterRelease: afterRelease.audio?.ostRouteStatus ?? null,
    ostDesiredId: afterRelease.audio?.ostDesiredId ?? null,
  };
  const passed = Boolean(
    manifestIntercepted &&
    activationExpired &&
    intentSurvived &&
    startedWithin3s &&
    filtered.unexpectedCount === 0,
  );
  return { passed, checks, subcases: { F2_manifest_delay_6500ms: { passed, ...checks } }, ...filtered };
}

// =============================================================================
// F3: 404 playable ost/manifest.json -> retry within 12 s; fail ost/album.json -> playback works
// =============================================================================
async function runF3(browser, urls) {
  const allowlistA = {
    http: [/^404 .*ost\/manifest\.json/i],
    console: [/404|ost\/manifest\.json|Failed to load resource/i],
  };
  const allowlistB = {
    http: [/^404 .*ost\/album\.json/i],
    console: [/404|ost\/album\.json|Failed to load resource/i],
  };

  // F3a: 404 on ost/manifest.json -> explicit retry within 12 s
  const pageA = await browser.openPage();
  await pageA.enableFetchInterception([{ urlPattern: "*ost/manifest.json*", requestStage: "Request" }]);
  let f3aIntercepted = false;
  pageA.addFetchHandler(async (req) => {
    if (req.url.includes("ost/manifest.json")) {
      f3aIntercepted = true;
      return {
        action: "fulfill",
        status: 404,
        headers: { "Content-Type": "text/plain; charset=utf-8", "Cache-Control": "no-store" },
        body: "Not Found (F3a injected 404)",
      };
    }
    return { action: "continue" };
  });

  await pageA.navigate(gameUrlWithParams(urls.gameUrl));
  await waitGameReady(pageA);
  const f3aStartMs = performance.now();
  await enterGameTrusted(pageA);

  let retryExposedWithin12s = false;
  let retryElapsedMs = null;
  let lastStatusA = null;
  let falselyVerifiedA = false;
  while (performance.now() - f3aStartMs <= DEADLINES.MANIFEST_LOAD_MS) {
    const s = await readPageState(pageA);
    lastStatusA = s.audio?.ostRouteStatus ?? null;
    if (lastStatusA === "verified" || lastStatusA === "Verified") {
      falselyVerifiedA = true;
    }
    const statusIndicatesRetry =
      typeof lastStatusA === "string" &&
      /retry|error|failed|unavailable|needs_gesture|blocked/i.test(lastStatusA);
    if (s.enableMusicAvailable && (statusIndicatesRetry || s.audio?.ostDeckPlaying !== true)) {
      retryExposedWithin12s = true;
      retryElapsedMs = Math.round(performance.now() - f3aStartMs);
      break;
    }
    await sleep(200);
  }
  const diagA = await pageA.collectDiagnostics();
  await pageA.close();
  const filtA = filterDiagnostics(diagA, allowlistA);

  // F3b: 404 on ost/album.json only -> playable OST still works!
  const pageB = await browser.openPage();
  await pageB.enableFetchInterception([{ urlPattern: "*ost/album.json*", requestStage: "Request" }]);
  let f3bIntercepted = false;
  pageB.addFetchHandler(async (req) => {
    if (req.url.includes("ost/album.json")) {
      f3bIntercepted = true;
      return {
        action: "fulfill",
        status: 404,
        headers: { "Content-Type": "text/plain; charset=utf-8", "Cache-Control": "no-store" },
        body: "Not Found (F3b injected album.json 404)",
      };
    }
    return { action: "continue" };
  });

  await pageB.navigate(gameUrlWithParams(urls.gameUrl));
  await waitGameReady(pageB);
  await enterGameTrusted(pageB);
  await sleep(1000);
  let postB = await readPageState(pageB);
  if (postB.audio?.ostDeckPlaying !== true && postB.audio?.musicActive !== true) {
    const eb = (await pageB.getElementCenter("#btn-enable-music")) || (await pageB.getElementCenter("#audio-unlock-banner"));
    if (eb) {
      await pageB.click(eb.x, eb.y, { holdMs: 50 });
      await sleep(1000);
      postB = await readPageState(pageB);
    }
  }
  const playbackWorksWithoutAlbum = Boolean(
    (postB.audio?.ostDeckPlaying === true || postB.audio?.musicActive === true) &&
    Boolean(postB.audio?.ostActiveId),
  );
  const diagB = await pageB.collectDiagnostics();
  await pageB.close();
  const filtB = filterDiagnostics(diagB, allowlistB);

  const subcases = {
    F3a_manifest_404: {
      passed: Boolean(f3aIntercepted && retryExposedWithin12s && !falselyVerifiedA && filtA.unexpectedCount === 0),
      f3aIntercepted,
      retryExposedWithin12s,
      retryElapsedMs,
      lastStatusA,
      falselyVerifiedA,
    },
    F3b_album_json_failed: {
      passed: Boolean(f3bIntercepted && playbackWorksWithoutAlbum && filtB.unexpectedCount === 0),
      f3bIntercepted,
      playbackWorksWithoutAlbum,
      ostActiveId: postB.audio?.ostActiveId ?? null,
      ostDeckPlaying: postB.audio?.ostDeckPlaying ?? null,
    },
  };
  const combined = combineFiltered(filtA, filtB);
  const passed = subcases.F3a_manifest_404.passed && subcases.F3b_album_json_failed.passed && combined.unexpectedCount === 0;
  return { passed, subcases, checks: { f3aPassed: subcases.F3a_manifest_404.passed, f3bPassed: subcases.F3b_album_json_failed.passed }, ...combined };
}

// =============================================================================
// F4: Inject one deck NotAllowedError during context success & SFX; independent SFX resume
// =============================================================================
async function runF4(browser, urls) {
  const allowlist = {
    console: [/NotAllowedError|injected/i],
  };

  const page = await browser.openPage({ installHarnessHooks: true });
  await page.navigate(gameUrlWithParams(urls.gameUrl));
  await waitGameReady(page);

  const hookInjected = await page.evalJs(`(() => {
    const h = window.__selunecraftFaultHooks;
    if (!h || typeof h.injectDeckPlayErrorOnce !== "function") return { ok: false, reason: "injectDeckPlayErrorOnce missing" };
    h.injectDeckPlayErrorOnce("NotAllowedError");
    return { ok: true };
  })()`);

  await enterGameTrusted(page);
  await sleep(800);

  const afterBlockedDeck = await readPageState(page);
  const contextRunning = afterBlockedDeck.audio?.contextState === "running";
  const sfxWorksDuringBlock = afterBlockedDeck.audio?.sfxReady === true;
  const deckBlockedNotVerified =
    afterBlockedDeck.audio?.ostDeckPlaying !== true &&
    afterBlockedDeck.audio?.ostRouteStatus !== "verified" &&
    afterBlockedDeck.audio?.ostRouteStatus !== "Verified";
  const enableAvailable = Boolean(afterBlockedDeck.enableMusicAvailable);
  const desiredBeforeRetry = afterBlockedDeck.audio?.ostDesiredId ?? null;

  // Fresh trusted gesture (KeyU or Enable Music button) retries same intent!
  const eb = await page.getElementCenter("#btn-enable-music");
  if (eb) await page.click(eb.x, eb.y, { holdMs: 50 });
  else await page.keyPress("KeyU", { holdMs: 50 });
  await sleep(1000);

  const afterRetry = await readPageState(page);
  const retriedStarted = afterRetry.audio?.ostDeckPlaying === true || afterRetry.audio?.musicActive === true;
  const sameIntentPreserved =
    !desiredBeforeRetry ||
    afterRetry.audio?.ostDesiredId === desiredBeforeRetry ||
    afterRetry.audio?.ostActiveId === desiredBeforeRetry;

  // F4b: Independent SFX resume during active direct OST
  const eventsBeforeSfx = afterRetry.audio?.eventsPlayed ?? 0;
  await page.clickSelector("#gl-canvas");
  await sleep(250);
  await page.keyDown("KeyW");
  await sleep(550);
  await page.keyUp("KeyW");
  const afterSfx = await readPageState(page);
  const sfxIndependentDuringOst =
    afterSfx.audio?.sfxReady === true &&
    (afterSfx.audio?.ostDeckPlaying === true || afterSfx.audio?.musicActive === true) &&
    (afterSfx.audio?.eventsPlayed ?? 0) >= eventsBeforeSfx;

  const diag = await page.collectDiagnostics();
  await page.close();
  const filtered = filterDiagnostics(diag, allowlist);

  const subcases = {
    F4a_deck_not_allowed_with_running_sfx: {
      passed: Boolean(
        hookInjected.ok &&
        contextRunning &&
        sfxWorksDuringBlock &&
        deckBlockedNotVerified &&
        enableAvailable &&
        retriedStarted &&
        sameIntentPreserved,
      ),
      hookAvailable: hookInjected.ok,
      contextRunning,
      sfxWorksDuringBlock,
      deckBlockedNotVerified,
      enableAvailable,
      retriedStarted,
      sameIntentPreserved,
      desiredBeforeRetry,
      activeAfterRetry: afterRetry.audio?.ostActiveId ?? null,
    },
    F4b_sfx_resume_during_direct_ost: {
      passed: Boolean(sfxIndependentDuringOst),
      sfxReady: afterSfx.audio?.sfxReady ?? null,
      ostDeckPlaying: afterSfx.audio?.ostDeckPlaying ?? null,
      eventsDelta: (afterSfx.audio?.eventsPlayed ?? 0) - eventsBeforeSfx,
    },
  };
  const passed =
    subcases.F4a_deck_not_allowed_with_running_sfx.passed &&
    subcases.F4b_sfx_resume_during_direct_ost.passed &&
    filtered.unexpectedCount === 0;
  return { passed, subcases, checks: { ...subcases.F4a_deck_not_allowed_with_running_sfx, sfxIndependentDuringOst }, ...filtered };
}

// =============================================================================
// F5: Routed zero-RMS legacy fixture (< 5 s recovery) & P0 transport stall/rejection
// =============================================================================
async function runF5(browser, urls) {
  const allowlist = {
    failed: [/Failed|TimedOut|ERR_FAILED|ERR_ABORTED/i],
    console: [/Failed to load resource|MEDIA_ERR|stall|injected|play\(\) failed/i],
  };

  // F5a: Isolated legacy routed zero-RMS fixture recovery within 5 s (harness-only; zero production code!)
  const pageA = await browser.openPage({ installHarnessHooks: true });
  await pageA.navigate(gameUrlWithParams(urls.gameUrl));
  await waitGameReady(pageA);
  await enterGameTrusted(pageA);
  await sleep(800);

  const f5aStartMs = performance.now();
  const fixtureRes = await pageA.evalJs(`(async () => {
    const h = window.__selunecraftFaultHooks;
    if (!h || typeof h.injectRoutedZeroFixture !== "function") {
      return { ok: false, reason: "injectRoutedZeroFixture missing" };
    }
    const r = await h.injectRoutedZeroFixture({ graceMs: 500, windowMs: 400 });
    return { ok: Boolean(r?.active), result: r ?? null };
  })()`);

  let recoveredWithin5s = false;
  let recoveryElapsedMs = null;
  let lastA = null;
  let f5State = null;
  if (fixtureRes.ok) {
    while (performance.now() - f5aStartMs <= DEADLINES.BOUNDED_FALLBACK_MS) {
      f5State = await pageA.evalJs(`(() => {
        const fx = window.__SC_F5_FIXTURE_STATE__;
        return fx ? { recoveryTried: Boolean(fx.recoveryTried), recoveredTo: fx.recoveredTo, zeroWindows: fx.zeroWindows, ostOnlyRms: fx.ostOnlyRms } : null;
      })()`);
      lastA = await readPageState(pageA);
      const a = lastA.audio || {};
      if (
        f5State?.recoveryTried === true &&
        (a.ostDeckPlaying === true || a.musicActive === true) &&
        a.ostRoutedNodes === 0 &&
        a.ostFullTrackDecodes === 0
      ) {
        recoveredWithin5s = true;
        recoveryElapsedMs = Math.round(performance.now() - f5aStartMs);
        break;
      }
      await sleep(150);
    }
  } else {
    lastA = await readPageState(pageA);
  }
  const zeroRoutedA = lastA?.audio?.ostRoutedNodes === 0;
  const zeroFullDecodeA = lastA?.audio?.ostFullTrackDecodes === 0;
  const diagA = await pageA.collectDiagnostics();
  await pageA.close();

  // F5b: P0 transport stall/rejection via Fetch.enable failing first OST mp3 request
  // Disable HTTP/memory cache on pageB so pageA's cached ost_*.mp3 never bypasses Fetch.requestPaused!
  const pageB = await browser.openPage();
  await pageB.send("Network.setCacheDisabled", { cacheDisabled: true });
  await pageB.enableFetchInterception([{ urlPattern: "*ost_*.mp3*", requestStage: "Request" }]);
  let failedOnce = false;
  let failedUrl = null;
  pageB.addFetchHandler(async (req) => {
    if (/ost_\d+.*\.mp3/i.test(req.url) && !failedOnce) {
      failedOnce = true;
      failedUrl = req.url;
      return { action: "fail", errorReason: "Failed" };
    }
    return { action: "continue" };
  });

  await pageB.navigate(gameUrlWithParams(urls.gameUrl));
  await waitGameReady(pageB);
  await enterGameTrusted(pageB);

  // Poll up to 4000ms for the first OST .mp3 fetch to hit our Fetch.enable fault injector
  const waitFailStart = performance.now();
  while (!failedOnce && performance.now() - waitFailStart < 4000) {
    await sleep(150);
  }
  await sleep(600);

  // Trigger retry if needed via Enable Music
  let postB = await readPageState(pageB);
  if (postB.audio?.ostDeckPlaying !== true) {
    const eb = await pageB.getElementCenter("#btn-enable-music");
    if (eb) await pageB.click(eb.x, eb.y, { holdMs: 50 });
    else await pageB.keyPress("KeyU", { holdMs: 50 });
    const retryStart = performance.now();
    while (performance.now() - retryStart < 2500) {
      await sleep(200);
      postB = await readPageState(pageB);
      if (postB.audio?.ostDeckPlaying === true) break;
    }
  }
  const p0CleanArchitecture =
    postB.audio?.ostTransport === "unrouted_dual_deck" &&
    postB.audio?.ostRoutedNodes === 0 &&
    postB.audio?.ostFullTrackDecodes === 0;
  const p0TruthfulOrRecovered =
    postB.audio?.ostDeckPlaying === true ||
    postB.enableMusicAvailable === true;

  const diagB = await pageB.collectDiagnostics();
  await pageB.close();

  const mergedDiag = mergeDiagnostics(diagA, diagB);
  const filtered = filterDiagnostics(mergedDiag, allowlist);

  const subcases = {
    F5a_routed_zero_fixture: {
      passed: Boolean(fixtureRes.ok && recoveredWithin5s && zeroRoutedA && zeroFullDecodeA),
      hookAvailable: fixtureRes.ok,
      recoveredWithin5s,
      recoveryElapsedMs,
      zeroRoutedNodes: zeroRoutedA,
      zeroFullTrackDecodes: zeroFullDecodeA,
      fixtureResult: fixtureRes.result ?? null,
    },
    F5b_p0_transport_stall: {
      passed: Boolean(failedOnce && p0CleanArchitecture && p0TruthfulOrRecovered),
      injectedFailure: failedOnce,
      failedUrl,
      p0CleanArchitecture,
      p0TruthfulOrRecovered,
      ostRouteStatus: postB.audio?.ostRouteStatus ?? null,
      ostDeckPlaying: postB.audio?.ostDeckPlaying ?? null,
    },
  };
  const passed =
    subcases.F5a_routed_zero_fixture.passed &&
    subcases.F5b_p0_transport_stall.passed &&
    filtered.unexpectedCount === 0;
  return { passed, subcases, checks: { f5aPassed: subcases.F5a_routed_zero_fixture.passed, f5bPassed: subcases.F5b_p0_transport_stall.passed }, ...filtered };
}

// =============================================================================
// F6: Delay attempt A, select B, release A last + A->B->A + single-flight 100ms ticks + <= 2 voices
// =============================================================================
async function runF6(browser, urls) {
  const allowlist = {
    failed: [/ERR_ABORTED/i],
  };

  const trackA = "ost_03_silverpine_highlands";
  const trackB = "ost_04_starlight_canyon";

  const page = await browser.openPage({ installHarnessHooks: true });
  await page.enableFetchInterception([{ urlPattern: `*${trackA}.mp3*`, requestStage: "Request" }]);

  let trackARequestCount = 0;
  let releaseTrackA = null;
  let trackAHoldPromise = new Promise((resolve) => { releaseTrackA = resolve; });
  let holdingA = true;

  page.addFetchHandler(async (req, controls) => {
    if (req.url.includes(`${trackA}.mp3`)) {
      trackARequestCount++;
      if (holdingA) {
        await trackAHoldPromise;
      }
      await controls.continueRequest();
      return { action: "handled" };
    }
    return { action: "continue" };
  });

  await page.navigate(gameUrlWithParams(urls.gameUrl));
  await waitGameReady(page);
  await enterGameTrusted(page);
  await sleep(900);

  // Switch OST mode to manual so explicit track switches aren't blocked by adaptive dwell
  await page.evalJs(`(() => {
    const sc = window.__SELUNECRAFT__;
    sc?.setOstMode?.("manual");
  })()`);
  await sleep(150);

  // Request Track A (held by Fetch interceptor)
  await page.evalJs(`window.__SELUNECRAFT__?.selectOstTrack?.(${JSON.stringify(trackA)})`);

  // Pump 100 ms ticks during Track A delay to verify single-flight (no duplicate fetches)
  for (let i = 0; i < 6; i++) {
    await sleep(100);
    await page.evalJs(`window.__SELUNECRAFT__?.getOstInfo?.()`);
  }
  const reqCountDuringDelay = trackARequestCount;

  // Select Track B (not delayed -> should become owner)
  await page.evalJs(`window.__SELUNECRAFT__?.selectOstTrack?.(${JSON.stringify(trackB)})`);
  await sleep(1100);
  const beforeReleaseA = await readPageState(page);

  // Release delayed Track A LAST
  holdingA = false;
  releaseTrackA();
  await sleep(1200);
  const afterReleaseA = await readPageState(page);

  const staleADidNotWin =
    afterReleaseA.audio?.ostActiveId !== trackA &&
    (afterReleaseA.audio?.ostActiveId === trackB || afterReleaseA.audio?.ostDesiredId === trackB);

  // F6b: A -> B -> A sequence & voice cap <= 2
  await page.evalJs(`window.__SELUNECRAFT__?.selectOstTrack?.(${JSON.stringify(trackA)})`);
  await sleep(450);
  await page.evalJs(`window.__SELUNECRAFT__?.selectOstTrack?.(${JSON.stringify(trackB)})`);
  await sleep(450);
  await page.evalJs(`window.__SELUNECRAFT__?.selectOstTrack?.(${JSON.stringify(trackA)})`);
  await sleep(900);
  const afterABA = await readPageState(page);

  const finalIsA = afterABA.audio?.ostActiveId === trackA || afterABA.audio?.ostDesiredId === trackA;
  const zeroFullDecodes = afterABA.audio?.ostFullTrackDecodes === 0;
  const zeroRoutedNodes = afterABA.audio?.ostRoutedNodes === 0;

  // F6c: Strict attempt-ID ownership & stale same-track completion rejection (`AUD-R1-06`)
  // Runs directly against the LIVE mounted selunecraft_app_mbt.mjs kernel instance (Control A.3/C.3).
  const f6cDirect = await page.evalJs(`(() => {
    const api = window.__SELUNECRAFT__;
    if (!api || typeof api.audioOstCmdDirect !== "function") {
      return { rejectedZeroStart: false, rejectedStaleStart: false, rejectedZeroFail: false, rejectedStaleStop: false, error: "audioOstCmdDirect missing" };
    }
    const call = (cmd, track, att, flag, ts) => {
      const r = api.audioOstCmdDirect(cmd, track, att, flag, ts);
      return typeof r === "string" ? JSON.parse(r) : r;
    };
    const rZero = call("mark_started", ${JSON.stringify(trackA)}, 0, false, performance.now());
    const rStale = call("mark_started", ${JSON.stringify(trackA)}, 999999, false, performance.now());
    const rBadFail = call("mark_failed", ${JSON.stringify(trackA)}, 0, false, performance.now());
    const rBadStop = call("mark_stopped", ${JSON.stringify(trackA)}, 999999, false, performance.now());
    return {
      rejectedZeroStart: rZero?.accepted === false,
      rejectedStaleStart: rStale?.accepted === false,
      rejectedZeroFail: rBadFail?.accepted === false,
      rejectedStaleStop: rBadStop?.accepted === false,
    };
  })()`);

  // Hold attempt A's HTMLAudioElement.play(), supersede with B, then release A's stale play() -> B MUST stay owner and liveVoices <= 2!
  await page.evalJs(`window.__selunecraftFaultHooks.holdNextDeckPlay(${JSON.stringify(trackB)})`);
  await page.evalJs(`window.__SELUNECRAFT__?.selectOstTrack?.(${JSON.stringify(trackB)})`);
  await sleep(300);
  await page.evalJs(`window.__SELUNECRAFT__?.selectOstTrack?.(${JSON.stringify(trackA)})`);
  await sleep(700);
  await page.evalJs(`window.__selunecraftFaultHooks.releaseHeldDeckPlay()`);
  await sleep(500);
  const afterStalePlay = await readPageState(page);
  const f6cStalePlayRejected =
    afterStalePlay.audio?.ostActiveId === trackA &&
    (afterStalePlay.audio?.liveVoices ?? 0) <= 2;

  const diag = await page.collectDiagnostics();
  await page.close();
  const filtered = filterDiagnostics(diag, allowlist);

  const subcases = {
    F6a_stale_A_after_B: {
      passed: Boolean(reqCountDuringDelay <= 1 && staleADidNotWin),
      reqCountDuringDelay,
      activeBeforeReleaseA: beforeReleaseA.audio?.ostActiveId ?? null,
      activeAfterReleaseA: afterReleaseA.audio?.ostActiveId ?? null,
      desiredAfterReleaseA: afterReleaseA.audio?.ostDesiredId ?? null,
      staleADidNotWin,
    },
    F6b_A_B_A_and_voice_cap: {
      passed: Boolean(finalIsA && zeroFullDecodes && zeroRoutedNodes),
      finalActiveId: afterABA.audio?.ostActiveId ?? null,
      finalDesiredId: afterABA.audio?.ostDesiredId ?? null,
      zeroFullDecodes,
      zeroRoutedNodes,
    },
    F6c_strict_attempt_ownership: {
      passed: Boolean(
        f6cDirect?.rejectedZeroStart &&
        f6cDirect?.rejectedStaleStart &&
        f6cDirect?.rejectedZeroFail &&
        f6cDirect?.rejectedStaleStop &&
        f6cStalePlayRejected,
      ),
      ...f6cDirect,
      f6cStalePlayRejected,
      activeAfterStalePlay: afterStalePlay.audio?.ostActiveId ?? null,
      liveVoicesAfterStalePlay: afterStalePlay.audio?.liveVoices ?? null,
    },
  };
  const passed =
    subcases.F6a_stale_A_after_B.passed &&
    subcases.F6b_A_B_A_and_voice_cap.passed &&
    subcases.F6c_strict_attempt_ownership.passed &&
    filtered.unexpectedCount === 0;
  return { passed, subcases, checks: { ...subcases.F6a_stale_A_after_B, ...subcases.F6b_A_B_A_and_voice_cap, f6cPassed: subcases.F6c_strict_attempt_ownership.passed }, ...filtered };
}

// =============================================================================
// F7: Raw NotSupported latch, standard denial, timeout, 1250 ms Escape, <10/2s, 16-zero, zombie lock
// =============================================================================
async function runF7(browser, urls) {
  const allowlist = {
    console: [/NotSupportedError|SecurityError|Pointer lock|injected/i],
  };

  const page = await browser.openPage({ installHarnessHooks: true });
  await page.navigate(gameUrlWithParams(urls.gameUrl));
  await waitGameReady(page);
  await enterGameTrusted(page);
  await sleep(400);

  const canvasCenter = (await page.getElementCenter("#gl-canvas")) || { x: 640, y: 360 };
  const hasHooks = await page.evalJs(`(() => {
    const h = window.__selunecraftFaultHooks;
    return {
      injectPointerLockOutcome: Boolean(h && typeof h.injectPointerLockOutcome === "function"),
      injectZombieLock: Boolean(h && typeof h.injectZombieLock === "function"),
    };
  })()`);

  // Ensure pointer lock is released & cooldown cleared so the explicit #btn-lock-mouse affordance is visible
  await page.evalJs(`if (document.pointerLockElement) document.exitPointerLock();`);
  await sleep(1350);
  const lockBtnCenter = (await page.getElementCenter("#btn-lock-mouse")) || canvasCenter;

  // F7a: Raw NotSupportedError latch
  if (hasHooks.injectPointerLockOutcome) {
    await page.evalJs(`window.__selunecraftFaultHooks.injectPointerLockOutcome({ kind: "raw_not_supported" })`);
    await page.click(lockBtnCenter.x, lockBtnCenter.y, { holdMs: 40 });
    await sleep(350);
  }
  const s7a = await readPageState(page);
  const rawLatched = s7a.input?.rawUnsupportedLatched === true;

  // F7b: Standard denial & timeout -> unlocked drag + IJKL fallbacks work
  if (hasHooks.injectPointerLockOutcome) {
    await page.evalJs(`window.__selunecraftFaultHooks.injectPointerLockOutcome({ kind: "denied" })`);
    await page.click(lockBtnCenter.x, lockBtnCenter.y, { holdMs: 40 });
    await sleep(300);
    await page.evalJs(`window.__selunecraftFaultHooks.injectPointerLockOutcome({ kind: "timeout", timeoutMs: 1100 })`);
    await page.click(lockBtnCenter.x, lockBtnCenter.y, { holdMs: 40 });
    await sleep(1250);
  }
  const yawBeforeFallback = (await readPageState(page)).input?.unwrappedYaw ?? 0;
  await page.keyDown("KeyL");
  await sleep(300);
  await page.keyUp("KeyL");
  const yawAfterKbFallback = (await readPageState(page)).input?.unwrappedYaw ?? yawBeforeFallback;
  const fallbackUsable = Math.abs(yawAfterKbFallback - yawBeforeFallback) > 0.05;

  // Helper to ensure Pause overlay is dismissed before interacting with HUD/world
  const ensureUnpaused = async () => {
    const isPaused = await page.evalJs(`Boolean(document.getElementById("title-overlay") && !document.getElementById("title-overlay").classList.contains("hidden"))`);
    if (isPaused) {
      const resumeBtn = (await page.getElementCenter("#btn-play")) || (await page.getElementCenter("#btn-resume-save"));
      if (resumeBtn) {
        await page.click(resumeBtn.x, resumeBtn.y, { holdMs: 40 });
        await sleep(220);
      }
    }
  };

  // F7c: Acquire lock (mocked acquire in headless CI, real in headed), then release via Escape -> verify 1250 ms cooldown & < 10 calls per 2 s
  await ensureUnpaused();
  if (hasHooks.injectPointerLockOutcome) {
    await page.evalJs(`window.__selunecraftFaultHooks.injectPointerLockOutcome("clear")`);
    await page.evalJs(`window.__selunecraftFaultHooks.injectPointerLockOutcome({ kind: "acquire" })`);
  }
  const lockBtnForEsc = (await page.getElementCenter("#btn-lock-mouse")) || lockBtnCenter;
  await page.click(lockBtnForEsc.x, lockBtnForEsc.y, { holdMs: 40 });
  await sleep(160);
  await page.keyPress("Escape", { holdMs: 50 });
  await sleep(150);
  const sEsc = await readPageState(page);
  const escapeCooldownActive = (sEsc.input?.escapeCooldownMs ?? 0) > 0;
  await ensureUnpaused();

  // Burst 12 trusted lock-request clicks inside 1 s -> callsIn2s MUST remain strictly < 10!
  let maxCallsIn2s = sEsc.input?.callsIn2s ?? 0;
  const burstTarget = (await page.getElementCenter("#btn-lock-mouse")) || canvasCenter;
  for (let i = 0; i < 12; i++) {
    await page.click(burstTarget.x, burstTarget.y, { holdMs: 25 });
    await sleep(40);
    const curCalls = (await readPageState(page)).input?.callsIn2s ?? 0;
    if (curCalls > maxCallsIn2s) maxCallsIn2s = curCalls;
  }
  const callsUnder10 = maxCallsIn2s < 10;

  // F7d: 16-zero first-nonzero guard check through REAL production pointerlockchange + handlePointerMove!
  // Release any native or mocked lock acquired during F7c's burst and dismiss Pause BEFORE requesting grace lock.
  await page.evalJs(`window.__selunecraftFaultHooks.injectPointerLockOutcome("clear"); if (document.pointerLockElement) document.exitPointerLock();`);
  await sleep(160);
  await ensureUnpaused();
  await sleep(1350);
  const lockBtnForGrace = (await page.getElementCenter("#btn-lock-mouse")) || lockBtnCenter;
  await page.evalJs(`window.__SC_GRACE_RESULT__ = null; window.__selunecraftFaultHooks.injectPointerLockOutcome({ kind: "acquire_and_grace", clientX: ${Math.round(lockBtnForGrace.x)}, clientY: ${Math.round(lockBtnForGrace.y)} })`);
  await page.click(lockBtnForGrace.x, lockBtnForGrace.y, { holdMs: 40 });
  await sleep(120);
  const zeroGuardRes = await page.evalJs(`window.__SC_GRACE_RESULT__ || { supported: false }`);
  const sixteenZeroPassed = zeroGuardRes?.passed === true;

  // F7e: Silent stale DOM ownership (zombie lock) -> demote + one-action recovery that NEVER mines
  await ensureUnpaused();
  await sleep(1350);
  const beforeZombie = await readPageState(page);
  const brokenBeforeRecovery = beforeZombie.state?.broken ?? 0;
  const zombiesBefore = beforeZombie.input?.zombieDetections ?? 0;
  if (hasHooks.injectZombieLock) {
    await page.evalJs(`window.__selunecraftFaultHooks.injectZombieLock()`);
    await sleep(400);
  }
  const duringZombie = await readPageState(page);
  const zombieDemoted =
    duringZombie.input?.effectiveLocked === false &&
    ((duringZombie.input?.zombieDetections ?? 0) > zombiesBefore ||
      /suspect|unlocked|recover/i.test(String(duringZombie.input?.lockState || "")));

  // One-action recovery click -> MUST NOT mine, AND look must work immediately afterward (AUD-R1-10)!
  await page.click(canvasCenter.x, canvasCenter.y, { holdMs: 60 });
  await sleep(250);
  const afterRecovery = await readPageState(page);
  const noRecoveryMining =
    afterRecovery.input?.combatPressLocked !== true &&
    (afterRecovery.state?.broken ?? 0) === brokenBeforeRecovery;

  const yawBeforeRecLook = afterRecovery.input?.unwrappedYaw ?? 0;
  await page.drag(canvasCenter.x - 100, canvasCenter.y, canvasCenter.x + 100, canvasCenter.y, { steps: 6, durationMs: 180 });
  await sleep(80);
  await page.keyDown("KeyL");
  await sleep(240);
  await page.keyUp("KeyL");
  const afterRecLook = await readPageState(page);
  const recoveryLookDeltaRad = Math.abs((afterRecLook.input?.unwrappedYaw ?? yawBeforeRecLook) - yawBeforeRecLook);
  const recoveryLookWorks = recoveryLookDeltaRad > 0.05;

  // F7f: Void-return requestPointerLock abandoned-request guard + late acquire after timeout & after focus loss (AUD-R1-03)
  // Clear any lock from F7e FIRST, then dismiss Pause overlay triggered by exitPointerLock before clicking #btn-lock-mouse.
  await page.evalJs(`window.__selunecraftFaultHooks.injectPointerLockOutcome("clear"); if (document.pointerLockElement) document.exitPointerLock();`);
  await sleep(160);
  await ensureUnpaused();
  await sleep(1350);
  const lockBtnF7f = (await page.getElementCenter("#btn-lock-mouse")) || lockBtnCenter;
  await page.evalJs(`window.__selunecraftFaultHooks.injectPointerLockOutcome({ kind: "void_timeout" })`);
  await page.click(lockBtnF7f.x, lockBtnF7f.y, { holdMs: 40 });
  await sleep(1250); // wait past LOCK_TIMEOUT_MS (1000 ms) -> voidLockAbandonedUntilSettled MUST latch!
  const afterVoidTimeout = await readPageState(page);
  const voidAbandonedLatched = afterVoidTimeout.input?.voidLockAbandonedUntilSettled === true;
  // Replacement request B while abandoned void request A is unsettled MUST be rejected (not collide with late A!)
  await page.click(lockBtnF7f.x, lockBtnF7f.y, { holdMs: 40 });
  await sleep(120);
  const afterBlockedB = await readPageState(page);
  const replacementBlockedWhileUnsettled =
    afterBlockedB.input?.lockState === "None" &&
    afterBlockedB.input?.voidLockAbandonedUntilSettled === true;
  // Late untagged pointerlockchange from abandoned A MUST be immediately released (never stays locked!)
  await page.evalJs(`window.__selunecraftFaultHooks.injectPointerLockOutcome({ kind: "fire_late_untagged_acquire", hasFocus: true })`);
  await sleep(150);
  const afterLateA = await readPageState(page);
  const lateAReleased = afterLateA.input?.domLocked === false && afterLateA.input?.effectiveLocked === false;
  // Late untagged pointerlockchange arriving after focus loss (!document.hasFocus()) MUST also be immediately released!
  await page.evalJs(`window.__selunecraftFaultHooks.injectPointerLockOutcome({ kind: "void_timeout" })`);
  await page.click(lockBtnF7f.x, lockBtnF7f.y, { holdMs: 40 });
  await sleep(80);
  await page.evalJs(`window.__selunecraftFaultHooks.injectPointerLockOutcome({ kind: "fire_late_untagged_acquire", hasFocus: false })`);
  await sleep(150);
  const afterFocusLossAcquire = await readPageState(page);
  await page.evalJs(`window.__selunecraftFaultHooks.injectPointerLockOutcome("clear")`);
  const focusLossAcquireReleased =
    afterFocusLossAcquire.input?.domLocked === false &&
    afterFocusLossAcquire.input?.effectiveLocked === false;
  await page.evalJs(`window.__selunecraftFaultHooks.injectPointerLockOutcome("clear")`);

  const diag = await page.collectDiagnostics();
  await page.close();
  const filtered = filterDiagnostics(diag, allowlist);

  const subcases = {
    F7a_raw_not_supported_latch: {
      passed: Boolean(hasHooks.injectPointerLockOutcome && rawLatched),
      hookAvailable: hasHooks.injectPointerLockOutcome,
      rawUnsupportedLatched: s7a.input?.rawUnsupportedLatched ?? null,
    },
    F7b_standard_denial_and_timeout: {
      passed: Boolean(hasHooks.injectPointerLockOutcome && fallbackUsable),
      fallbackUsable,
      yawDeltaRad: Number((yawAfterKbFallback - yawBeforeFallback).toFixed(4)),
    },
    F7c_escape_cooldown_and_rate_cap: {
      passed: Boolean(escapeCooldownActive && callsUnder10),
      escapeCooldownMs: sEsc.input?.escapeCooldownMs ?? null,
      maxCallsIn2s,
      callsUnder10,
    },
    F7d_16_zero_first_guard: {
      passed: Boolean(sixteenZeroPassed),
      detail: zeroGuardRes,
    },
    F7e_zombie_lock_recovery_no_mine: {
      passed: Boolean(hasHooks.injectZombieLock && zombieDemoted && noRecoveryMining && recoveryLookWorks),
      hookAvailable: hasHooks.injectZombieLock,
      zombieDemoted,
      noRecoveryMining,
      recoveryLookWorks,
      recoveryLookDeltaRad: Number(recoveryLookDeltaRad.toFixed(4)),
      lockStateDuringZombie: duringZombie.input?.lockState ?? null,
      recoveryCount: afterRecovery.input?.recoveryCount ?? null,
    },
    F7f_void_api_abandoned_and_focus_loss: {
      passed: Boolean(voidAbandonedLatched && replacementBlockedWhileUnsettled && lateAReleased && focusLossAcquireReleased),
      voidAbandonedLatched,
      replacementBlockedWhileUnsettled,
      lateAReleased,
      focusLossAcquireReleased,
    },
  };
  const passed =
    Object.values(subcases).every((s) => s.passed) &&
    filtered.unexpectedCount === 0;
  return { passed, subcases, checks: { rawLatched, fallbackUsable, escapeCooldownActive, callsUnder10, sixteenZeroPassed, zombieDemoted, noRecoveryMining, recoveryLookWorks, f7fPassed: subcases.F7f_void_api_abandoned_and_focus_loss.passed }, ...filtered };
}

// =============================================================================
// F8: Ownership loss (modal, focusout, browser blur, hidden, iframe exit) + stale motion
// =============================================================================
async function runF8(browser, urls) {
  const pageA = await browser.openPage();
  await pageA.navigate(gameUrlWithParams(urls.gameUrl));
  await waitGameReady(pageA);
  await enterGameTrusted(pageA);
  await sleep(400);

  const canvasCenter = (await pageA.getElementCenter("#gl-canvas")) || { x: 640, y: 360 };
  const s0 = await readPageState(pageA);
  const epoch0 = s0.input?.inputEpoch ?? 0;

  // F8a: Hold W + mine during modal open (Inventory via KeyE) + stale motion/release + focusout
  await pageA.keyDown("KeyW");
  await pageA.mouseDown(canvasCenter.x, canvasCenter.y, { button: "left", buttons: 1 });
  await sleep(180);
  await pageA.keyPress("KeyE", { holdMs: 50 });
  await sleep(250);

  const sModal = await readPageState(pageA);
  const epochAfterModal = sModal.input?.inputEpoch ?? epoch0;
  const modalClearedLatch = sModal.isContainerOpen === true && sModal.input?.combatPressLocked === false;
  const modalAdvancedEpoch = epochAfterModal > epoch0;

  // Deliver late stale mouse motion + release while Inventory modal is open
  const yawAtModal = sModal.input?.unwrappedYaw ?? 0;
  await pageA.mouseMove(canvasCenter.x + 120, canvasCenter.y, { buttons: 1 });
  await pageA.mouseUp(canvasCenter.x + 120, canvasCenter.y, { button: "left", buttons: 0 });
  await pageA.keyUp("KeyW");
  await sleep(200);
  const sAfterStaleModal = await readPageState(pageA);
  const staleMotionIgnoredInModal = Math.abs((sAfterStaleModal.input?.unwrappedYaw ?? yawAtModal) - yawAtModal) < 1e-4;

  // Close Inventory and verify fresh W press moves player
  await pageA.keyPress("Escape", { holdMs: 50 });
  await sleep(250);

  // Settings focusout check: open Pause overlay -> focus #opt-sensitivity -> blur -> verify focusedSettingsInput clears
  await pageA.keyPress("Escape", { holdMs: 50 });
  await sleep(250);
  await pageA.evalJs(`(() => {
    const el = document.getElementById("opt-sensitivity");
    if (el) { el.focus(); el.blur(); }
  })()`);
  await sleep(150);
  const sFocusout = await readPageState(pageA);
  const focusoutCleared = sFocusout.input?.focusedSettingsInput !== true;
  // Return to gameplay (close accessible Jenevelle Pause dialog or title overlay)
  const resumeBox = (await pageA.getElementCenter("#sc-pause-resume")) || (await pageA.getElementCenter("#btn-play"));
  if (resumeBox) await pageA.click(resumeBox.x, resumeBox.y, { holdMs: 50 });
  else await pageA.keyPress("Escape", { holdMs: 50 });
  await sleep(250);

  const posBeforeFreshW = (await readPageState(pageA)).state;
  await pageA.keyDown("KeyW");
  await sleep(450);
  await pageA.keyUp("KeyW");
  const posAfterFreshW = (await readPageState(pageA)).state;
  const freshPressWorksAfterModal = Boolean(
    posBeforeFreshW &&
    posAfterFreshW &&
    Math.hypot((posAfterFreshW.x || 0) - (posBeforeFreshW.x || 0), (posAfterFreshW.z || 0) - (posBeforeFreshW.z || 0)) > 0.1,
  );

  // F8b: Genuine browser blur + document.hidden via second CDP tab
  const epochBeforeBlur = (await readPageState(pageA)).input?.inputEpoch ?? 0;
  await pageA.keyDown("KeyW");
  await pageA.mouseDown(canvasCenter.x, canvasCenter.y, { button: "left", buttons: 1 });
  await sleep(150);
  const blurHandle = await pageA.triggerRealBlurAndHidden({ durationMs: 450 });
  const sHidden = await readPageState(pageA);
  const blurClearedLatch = sHidden.input?.combatPressLocked === false;
  const blurAdvancedEpoch = (sHidden.input?.inputEpoch ?? 0) > epochBeforeBlur;
  await pageA.mouseUp(canvasCenter.x, canvasCenter.y, { button: "left", buttons: 0 });
  await pageA.keyUp("KeyW");
  await blurHandle.restore();
  await sleep(250);

  const diagA = await pageA.collectDiagnostics();
  await pageA.close();

  // F8c: Embedded launcher iframe exit with dirty edit, bogus-ACK rejection, single validated ACK & IDB persistence (AUD-R1-05)
  const pageB = await browser.openPage();
  await pageB.navigate(urls.launcherUrl);
  await pageB.waitForCondition("Boolean(document.getElementById('btn-launch-embed') && !document.getElementById('btn-launch-embed').disabled)", { timeoutMs: 15000 });
  await pageB.clickSelector("#btn-launch-embed");
  await pageB.waitForCondition("Boolean(document.getElementById('game-iframe')?.contentWindow?.__SELUNECRAFT__?.ready)", { timeoutMs: 20000 });
  await sleep(500);

  // Record every selunecraft:exit-ready message received by the parent launcher
  await pageB.evalJs(`(() => {
    window.__SC_F8C_ACKS__ = [];
    window.addEventListener("message", (ev) => {
      if (ev.data && ev.data.type === "selunecraft:exit-ready") {
        window.__SC_F8C_ACKS__.push({
          requestId: ev.data.requestId ?? null,
          outcome: ev.data.outcome ?? null,
          saved: ev.data.saved ?? null,
          saveRev: ev.data.saveRev ?? null,
          error: ev.data.error ?? null,
        });
      }
    });
  })()`);

  const iframeCanvas = await pageB.getElementCenter("#gl-canvas", { iframeSelector: "#game-iframe" });
  if (iframeCanvas) await pageB.click(iframeCanvas.x, iframeCanvas.y, { holdMs: 50 });
  await sleep(250);
  // Perform a real world edit inside the embedded iframe (select pickaxe, pitch down, break >= 1 real voxel!)
  // Capture exact pre-break voxel_delta map + worldId BEFORE breaking via child __SELUNECRAFT__.buildSavePayload()
  // (zero eval, strict CSP!) so we assert exact voxel index persistence after reload (`AUD-R1-05`).
  const preBreak = await pageB.evalJs(`(() => {
    const cw = document.getElementById("game-iframe")?.contentWindow;
    const sc = cw?.__SELUNECRAFT__;
    const st = sc?.getState?.() || {};
    let deltas = [];
    let snapWorldId = "";
    try {
      const raw = typeof sc?.buildSavePayload === "function" ? sc.buildSavePayload() : null;
      const snap = raw ? (typeof raw === "string" ? JSON.parse(raw) : raw) : null;
      deltas = Array.isArray(snap?.voxel_delta) ? snap.voxel_delta : [];
      snapWorldId = String(snap?.world_id || "");
    } catch {}
    const airIndices = deltas.filter((d) => Array.isArray(d) && d.length >= 2 && d[1] === 0).map((d) => d[0]);
    return {
      broken: st.broken ?? 0,
      worldId: st.worldId || st.world_id || snapWorldId || "",
      airIndices,
      deltaCount: deltas.length,
    };
  })()`);
  await pageB.keyPress("Digit2", { holdMs: 40 });
  await pageB.keyDown("KeyK");
  await sleep(1100);
  await pageB.keyUp("KeyK");
  let postBreak = preBreak;
  for (let attempt = 0; attempt < 3; attempt++) {
    if (iframeCanvas) {
      await pageB.mouseDown(iframeCanvas.x, iframeCanvas.y, { button: "left", buttons: 1 });
      const holdDeadline = performance.now() + 7000;
      while (performance.now() < holdDeadline) {
        await sleep(250);
        postBreak = await pageB.evalJs(`(() => {
          const cw = document.getElementById("game-iframe")?.contentWindow;
          const sc = cw?.__SELUNECRAFT__;
          const st = sc?.getState?.() || {};
          return {
            broken: st.broken ?? 0,
            worldId: st.worldId || st.world_id || "",
            hitBx: st.bx ?? null,
            hitBy: st.by ?? null,
            hitBz: st.bz ?? null,
          };
        })()`);
        if (postBreak.broken > preBreak.broken) break;
      }
      await pageB.mouseUp(iframeCanvas.x, iframeCanvas.y, { button: "left", buttons: 0 });
    }
    await sleep(200);
    if (postBreak.broken > preBreak.broken) break;
    await pageB.keyDown("KeyK");
    await sleep(300);
    await pageB.keyUp("KeyK");
  }
  // Snapshot exact newly-broken Air voxel index directly from live child iframe state BEFORE exit!
  const postBreakDetails = await pageB.evalJs(`(() => {
    const cw = document.getElementById("game-iframe")?.contentWindow;
    const sc = cw?.__SELUNECRAFT__;
    if (!sc) return { worldId: "", newlyBrokenAirIndices: [], deltaCount: 0 };
    const st = sc.getState?.() || {};
    let snap = null;
    try {
      const raw = typeof sc.buildSavePayload === "function" ? sc.buildSavePayload() : null;
      if (raw) snap = typeof raw === "string" ? JSON.parse(raw) : raw;
    } catch {}
    const deltas = Array.isArray(snap?.voxel_delta) ? snap.voxel_delta : [];
    const preSet = new Set(${JSON.stringify(preBreak.airIndices || [])});
    const newlyBrokenAirIndices = deltas
      .filter((d) => Array.isArray(d) && d.length >= 2 && d[1] === 0 && !preSet.has(d[0]))
      .map((d) => d[0]);
    return {
      worldId: String(snap?.world_id || st.worldId || st.world_id || ""),
      newlyBrokenAirIndices,
      deltaCount: deltas.length,
    };
  })()`);
  const dirtyEditVerified = postBreak.broken > preBreak.broken && (postBreakDetails.newlyBrokenAirIndices?.length ?? 0) >= 1;
  const preExitWorldId = postBreakDetails.worldId || postBreak.worldId || preBreak.worldId || "";

  // Release iframe pointer lock (engaged by click-canvas re-lock on #gl-canvas) before clicking parent #btn-stage-exit.
  await pageB.keyPress("Escape", { holdMs: 40 });
  await pageB.evalJs(`(() => {
    try { document.exitPointerLock?.(); } catch {}
    try { document.getElementById("game-iframe")?.contentDocument?.exitPointerLock?.(); } catch {}
  })()`);
  await sleep(150);

  // Negative controls against an ACTIVE pending exit request on the launcher (AUD-R1-05):
  // Intercept parent -> child `selunecraft:request-exit` delivery temporarily via childWin.postMessage
  // so the launcher stays in `stageExitState = "requested"` while we test:
  //   (1) stale requestId ACK while request is pending,
  //   (2) failed outcome ACK with matching requestId,
  //   (3) missing ACK (2 s timeout) — stage MUST stay open for ALL THREE!
  await pageB.evalJs(`(() => {
    const childWin = document.getElementById("game-iframe")?.contentWindow;
    if (!childWin) return;
    const origChildPost = childWin.postMessage.bind(childWin);
    childWin.__SC_ORIG_POST__ = origChildPost;
    childWin.__SC_LAST_EXIT_REQ_ID__ = null;
    childWin.__SC_SWALLOW_EXIT_REQ__ = true;
    childWin.postMessage = function(msg, ...rest) {
      if (msg && msg.type === "selunecraft:request-exit") {
        childWin.__SC_LAST_EXIT_REQ_ID__ = msg.requestId;
        if (childWin.__SC_SWALLOW_EXIT_REQ__) return;
      }
      return origChildPost(msg, ...rest);
    };
  })()`);

  // Trigger real pending exit request #1 -> test STALE requestId ACK, then FAILED outcome ACK
  await pageB.clickSelector("#btn-stage-exit");
  await sleep(250);
  const reqId1 = await pageB.evalJs(`document.getElementById("game-iframe")?.contentWindow?.__SC_LAST_EXIT_REQ_ID__ ?? null`);
  // (1) Stale requestId ACK with ev.source === stageIframe.contentWindow (zero eval, strict CSP!) while reqId1 is pending
  await pageB.evalJs(`(() => {
    const cw = document.getElementById("game-iframe")?.contentWindow;
    if (cw) {
      window.dispatchEvent(new MessageEvent("message", {
        data: { type: "selunecraft:exit-ready", requestId: 999999, outcome: "saved", saved: true, saveRev: 999 },
        origin: window.location.origin,
        source: cw,
      }));
    }
  })()`);
  await sleep(200);
  const stayedOpenAfterStaleAck = await pageB.evalJs(`Boolean(document.getElementById("stage-shell") && !document.getElementById("stage-shell").hidden)`);

  // (2) Failed outcome ACK with ev.source === stageIframe.contentWindow and MATCHING reqId1
  await pageB.evalJs(`(() => {
    const cw = document.getElementById("game-iframe")?.contentWindow;
    if (cw) {
      window.dispatchEvent(new MessageEvent("message", {
        data: { type: "selunecraft:exit-ready", requestId: ${JSON.stringify(reqId1)}, outcome: "failed", saved: false, error: "simulated_idb_error" },
        origin: window.location.origin,
        source: cw,
      }));
    }
  })()`);
  await sleep(200);
  const stayedOpenAfterFailedAck = await pageB.evalJs(`Boolean(document.getElementById("stage-shell") && !document.getElementById("stage-shell").hidden)`);

  // (3) Missing ACK (2 s timeout) against a fresh pending request -> stage stays open & failure prompt appears!
  const retryBtn1 = (await pageB.getElementCenter("#btn-stage-exit-retry")) || (await pageB.getElementCenter("#btn-stage-exit"));
  if (retryBtn1) await pageB.click(retryBtn1.x, retryBtn1.y, { holdMs: 40 });
  await sleep(2300);
  const stayedOpenAfterMissingAck = await pageB.evalJs(`Boolean(document.getElementById("stage-shell") && !document.getElementById("stage-shell").hidden)`);

  // Re-enable real child request-exit delivery, clear ACK log, hold W, and trigger real save+exit!
  await pageB.evalJs(`(() => {
    const cw = document.getElementById("game-iframe")?.contentWindow;
    if (cw) {
      cw.__SC_SWALLOW_EXIT_REQ__ = false;
      if (cw.__SC_ORIG_POST__) cw.postMessage = cw.__SC_ORIG_POST__;
    }
    window.__SC_F8C_ACKS__ = [];
  })()`);
  await pageB.keyDown("KeyW");
  await sleep(200);
  const finalExitBtn = (await pageB.getElementCenter("#btn-stage-exit-retry")) || (await pageB.getElementCenter("#btn-stage-exit"));
  if (finalExitBtn) await pageB.click(finalExitBtn.x, finalExitBtn.y, { holdMs: 40 });
  await pageB.keyUp("KeyW");
  await sleep(1600);

  const stageExitState = await pageB.evalJs(`(async () => {
    const shell = document.getElementById("stage-shell");
    const iframe = document.getElementById("game-iframe");
    const discardPrompt = document.querySelector("[data-stage-discard-confirm], #btn-stage-exit-discard");
    const acks = Array.isArray(window.__SC_F8C_ACKS__) ? window.__SC_F8C_ACKS__.slice() : [];
    const primaryAck = acks[0] || null;
    let activeWorldId = "";
    try {
      const dbs = typeof indexedDB.databases === "function" ? await indexedDB.databases() : [];
      for (const info of dbs) {
        if (!info.name) continue;
        await new Promise((resolve) => {
          const req = indexedDB.open(info.name);
          req.onerror = () => resolve();
          req.onsuccess = () => {
            const db = req.result;
            const stores = Array.from(db.objectStoreNames || []);
            if (!stores.includes("world_meta")) { db.close(); resolve(); return; }
            try {
              const tx = db.transaction("world_meta", "readonly");
              const getAll = tx.objectStore("world_meta").getAll();
              getAll.onsuccess = () => {
                let bestUpdated = -1;
                let bestRev = 0;
                let bestVoxelEdits = 0;
                let bestWorldHash = "";
                for (const rec of getAll.result || []) {
                  const u = Number(rec?.updated_ms ?? rec?.updatedMs ?? 0);
                  if (rec?.id && u >= bestUpdated) {
                    bestUpdated = u;
                    activeWorldId = String(rec.id);
                    bestRev = Number(rec?.rev ?? rec?.save_rev ?? rec?.saveRev ?? 0);
                    bestVoxelEdits = Number(rec?.voxel_edits ?? 0);
                    bestWorldHash = String(rec?.world_hash || "");
                  }
                }
                window.__SC_F8C_IDB_META__ = { rev: bestRev, voxelEdits: bestVoxelEdits, worldHash: bestWorldHash };
                db.close(); resolve();
              };
              getAll.onerror = () => { db.close(); resolve(); };
            } catch { db.close(); resolve(); }
          };
        });
      }
    } catch {}
    return {
      shellHidden: Boolean(shell && shell.hidden),
      iframeCleared: Boolean(iframe && (iframe.src === "about:blank" || iframe.getAttribute("src") === "about:blank")),
      discardPromptVisible: Boolean(discardPrompt && !discardPrompt.hidden),
      ackCount: acks.length,
      primaryAck,
      activeWorldId,
      idbSaveRev: Number(window.__SC_F8C_IDB_META__?.rev || 0),
      idbVoxelEdits: Number(window.__SC_F8C_IDB_META__?.voxelEdits || 0),
      idbWorldHash: String(window.__SC_F8C_IDB_META__?.worldHash || ""),
    };
  })()`);

  // Strictly require outcome === "saved" (NEVER accept "clean" after dirty edit!) + saveRev > 0 + ackCount === 1
  const validSavedAck = Boolean(
    dirtyEditVerified &&
    stageExitState.ackCount === 1 &&
    stageExitState.primaryAck &&
    stageExitState.primaryAck.outcome === "saved" &&
    stageExitState.primaryAck.saved === true &&
    Number(stageExitState.primaryAck.saveRev || 0) > 0,
  );

  // Reopen the EXACT saved world slot captured BEFORE exit via production host.loadWorldAsync and strictly
  // assert loadRes.ok === true, reloaded rev === primaryAck.saveRev, AND exact newly-broken Air voxel index (`AUD-R1-05`).
  let reloadedWorld = {
    ok: false,
    worldId: "",
    expectedWorldId: preExitWorldId,
    saveRev: 0,
    expectedSaveRev: Number(stageExitState.primaryAck?.saveRev || 0),
    voxelDeltaCount: 0,
    expectedBrokenVoxelIndices: postBreakDetails.newlyBrokenAirIndices || [],
    exactBrokenVoxelPersisted: false,
    loadOk: null,
  };
  const targetWorldId = preExitWorldId || stageExitState.activeWorldId || "";
  if (validSavedAck && targetWorldId && (postBreakDetails.newlyBrokenAirIndices?.length ?? 0) >= 1) {
    const reloadUrl = gameUrlWithParams(urls.gameUrl, {});
    await pageB.navigate(reloadUrl);
    await waitGameReady(pageB);
    await sleep(300);
    reloadedWorld = await pageB.evalJs(`(async () => {
      const host = window.__SELUNECRAFT_MBT__;
      let loadRes = null;
      if (host && typeof host.loadWorldAsync === "function") {
        const raw = await host.loadWorldAsync(JSON.stringify({ worldId: ${JSON.stringify(targetWorldId)}, enter: true }));
        try { loadRes = JSON.parse(raw); } catch { loadRes = { ok: false, raw }; }
      }
      await new Promise((r) => setTimeout(r, 350));
      const sc = window.__SELUNECRAFT__;
      const rawSnap = typeof sc?.buildSavePayload === "function" ? sc.buildSavePayload() : null;
      const savedSnap = rawSnap ? (typeof rawSnap === "string" ? JSON.parse(rawSnap) : rawSnap) : {};
      const deltas = Array.isArray(savedSnap.voxel_delta) ? savedSnap.voxel_delta : [];
      const deltaMap = new Map();
      for (const d of deltas) {
        if (Array.isArray(d) && d.length >= 2) deltaMap.set(d[0], d[1]);
      }
      const expectedBroken = ${JSON.stringify(postBreakDetails.newlyBrokenAirIndices || [])};
      const exactBrokenVoxelPersisted =
        expectedBroken.length >= 1 &&
        expectedBroken.every((idx) => deltaMap.has(idx) && deltaMap.get(idx) === 0);
      const st = sc?.getState?.() || {};
      const wid = String(loadRes?.worldId || savedSnap.world_id || st.worldId || "");
      const reloadedRev = Number(loadRes?.rev ?? 0);
      const expectedRev = ${Number(stageExitState.primaryAck.saveRev || 0)};
      const loadOk = loadRes?.ok === true;
      return {
        ok: Boolean(
          loadOk &&
          wid === ${JSON.stringify(targetWorldId)} &&
          reloadedRev === expectedRev &&
          expectedRev > 0 &&
          exactBrokenVoxelPersisted
        ),
        worldId: wid,
        expectedWorldId: ${JSON.stringify(targetWorldId)},
        saveRev: reloadedRev,
        expectedSaveRev: expectedRev,
        voxelDeltaCount: deltas.length,
        expectedBrokenVoxelIndices: expectedBroken,
        exactBrokenVoxelPersisted,
        loadOk,
      };
    })()`);
  }

  const stayedOpenAfterBogusAck = Boolean(
    stayedOpenAfterStaleAck && stayedOpenAfterFailedAck && stayedOpenAfterMissingAck,
  );
  const iframeExitClean = Boolean(
    dirtyEditVerified &&
    stayedOpenAfterBogusAck &&
    stageExitState.shellHidden &&
    stageExitState.iframeCleared &&
    validSavedAck &&
    reloadedWorld.ok,
  );
  const diagB = await pageB.collectDiagnostics();
  await pageB.close();

  const mergedDiag = mergeDiagnostics(diagA, diagB);
  const filtered = filterDiagnostics(mergedDiag, {});

  const subcases = {
    F8a_modal_and_focusout: {
      passed: Boolean(modalClearedLatch && modalAdvancedEpoch && staleMotionIgnoredInModal && focusoutCleared && freshPressWorksAfterModal),
      modalClearedLatch,
      modalAdvancedEpoch,
      staleMotionIgnoredInModal,
      focusoutCleared,
      freshPressWorksAfterModal,
    },
    F8b_browser_blur_and_hidden: {
      passed: Boolean(blurClearedLatch && blurAdvancedEpoch),
      blurClearedLatch,
      blurAdvancedEpoch,
      hiddenObserved: sHidden.hidden,
    },
    F8c_iframe_exit_save_ack: {
      passed: Boolean(iframeExitClean),
      dirtyEditVerified,
      brokenBefore: preBreak.broken,
      brokenAfter: postBreak.broken,
      stayedOpenAfterStaleAck,
      stayedOpenAfterFailedAck,
      stayedOpenAfterMissingAck,
      stayedOpenAfterBogusAck,
      validSavedAck,
      reloadedWorld,
      ...stageExitState,
    },
  };
  const passed =
    subcases.F8a_modal_and_focusout.passed &&
    subcases.F8b_browser_blur_and_hidden.passed &&
    subcases.F8c_iframe_exit_save_ack.passed &&
    filtered.unexpectedCount === 0;
  return { passed, subcases, checks: { f8a: subcases.F8a_modal_and_focusout.passed, f8b: subcases.F8b_browser_blur_and_hidden.passed, f8c: subcases.F8c_iframe_exit_save_ack.passed }, ...filtered };
}

// =============================================================================
// F9: Pointer delivery stall (>1.5 s) -> hint + W/IJKL fallback + reset; Mute stays explicit
// =============================================================================
async function runF9(browser, urls) {
  const page = await browser.openPage({ installHarnessHooks: true });
  await page.navigate(gameUrlWithParams(urls.gameUrl));
  await waitGameReady(page);
  await enterGameTrusted(page);
  await sleep(450);

  const canvasCenter = (await page.getElementCenter("#gl-canvas")) || { x: 640, y: 360 };

  // Establish active look episode via trusted drag/move
  await page.drag(canvasCenter.x - 60, canvasCenter.y, canvasCenter.x + 60, canvasCenter.y, { steps: 6, durationMs: 180 });
  await sleep(150);

  // F9a: Suppress pointermove delivery while holding KeyW -> real production updateStallMonitor fires after 1.5 s!
  const stallHook = await page.evalJs(`(() => {
    const h = window.__selunecraftFaultHooks;
    if (!h || typeof h.injectPointerDeliveryStall !== "function") return { ok: false, reason: "injectPointerDeliveryStall missing" };
    h.injectPointerDeliveryStall(true);
    return { ok: true };
  })()`);

  let stallHintAppeared = false;
  const stallStartMs = performance.now();
  await page.keyDown("KeyW");
  while (performance.now() - stallStartMs <= DEADLINES.STALL_HINT_MS + 1400) {
    const s = await readPageState(page);
    if (s.input?.stallHintVisible === true) {
      stallHintAppeared = true;
      break;
    }
    await sleep(150);
  }
  await page.keyUp("KeyW");

  // Verify W + KeyL keyboard fallback works while pointer is stalled
  const beforeKb = await readPageState(page);
  const yaw0 = beforeKb.input?.unwrappedYaw ?? 0;
  await page.keyDown("KeyW");
  await page.keyDown("KeyL");
  await sleep(450);
  await page.keyUp("KeyL");
  await page.keyUp("KeyW");
  const afterKb = await readPageState(page);
  const kbFallbackWorked = Math.abs((afterKb.input?.unwrappedYaw ?? yaw0) - yaw0) > 0.08;

  // Clear stall & deliver fresh trusted pointer motion -> verify hint resets
  await page.evalJs(`window.__selunecraftFaultHooks?.injectPointerDeliveryStall?.({ durationMs: 0, clear: true })`);
  await sleep(150);
  await page.drag(canvasCenter.x - 50, canvasCenter.y, canvasCenter.x + 50, canvasCenter.y, { steps: 5, durationMs: 150 });
  await sleep(250);
  const afterReset = await readPageState(page);
  const stallHintReset = afterReset.input?.stallHintVisible === false;

  // F9b: Independently mute, then activate Enable Music -> mute MUST remain true!
  await page.keyPress("KeyM", { holdMs: 50 });
  await sleep(200);
  let sMuted = await readPageState(page);
  if (sMuted.audio?.muted !== true) {
    await page.evalJs(`window.__selunecraftFaultHooks?.setMuted?.(true)`);
    await sleep(150);
    sMuted = await readPageState(page);
  }
  const mutedBeforeEnable = sMuted.audio?.muted === true;

  // Activate Enable Music via trusted click / KeyU
  const eb = await page.getElementCenter("#btn-enable-music");
  if (eb) await page.click(eb.x, eb.y, { holdMs: 50 });
  else await page.keyPress("KeyU", { holdMs: 50 });
  await sleep(400);
  const sAfterEnable = await readPageState(page);
  const muteRemainedExplicit = sAfterEnable.audio?.muted === true;

  const diag = await page.collectDiagnostics();
  await page.close();
  const filtered = filterDiagnostics(diag, {});

  const subcases = {
    F9a_pointer_delivery_stall: {
      passed: Boolean(stallHook.ok && stallHintAppeared && kbFallbackWorked && stallHintReset),
      hookAvailable: stallHook.ok,
      stallHintAppeared,
      kbFallbackWorked,
      stallHintReset,
    },
    F9b_mute_preserved_on_enable_music: {
      passed: Boolean(mutedBeforeEnable && muteRemainedExplicit),
      mutedBeforeEnable,
      muteRemainedExplicit,
    },
  };
  const passed =
    subcases.F9a_pointer_delivery_stall.passed &&
    subcases.F9b_mute_preserved_on_enable_music.passed &&
    filtered.unexpectedCount === 0;
  return { passed, subcases, checks: { stallHintAppeared, kbFallbackWorked, stallHintReset, muteRemainedExplicit }, ...filtered };
}

function mergeDiagnostics(a, b) {
  const mods = [];
  for (const u of [...(a.fetchedModuleUrls || []), ...(b.fetchedModuleUrls || [])]) {
    if (!mods.includes(u)) mods.push(u);
  }
  return {
    consoleErrors: [...(a.consoleErrors || []), ...(b.consoleErrors || [])],
    consoleWarnings: [...(a.consoleWarnings || []), ...(b.consoleWarnings || [])],
    logErrors: [...(a.logErrors || []), ...(b.logErrors || [])],
    pageErrors: [...(a.pageErrors || []), ...(b.pageErrors || [])],
    httpErrors: [...(a.httpErrors || []), ...(b.httpErrors || [])],
    failedRequests: [...(a.failedRequests || []), ...(b.failedRequests || [])],
    fetchedModuleUrls: mods,
    cspViolations: [...(a.cspViolations || []), ...(b.cspViolations || [])],
  };
}

function combineFiltered(a, b) {
  const unexpectedErrors = {
    console: [...a.unexpectedErrors.console, ...b.unexpectedErrors.console],
    page: [...a.unexpectedErrors.page, ...b.unexpectedErrors.page],
    http: [...a.unexpectedErrors.http, ...b.unexpectedErrors.http],
    failed: [...a.unexpectedErrors.failed, ...b.unexpectedErrors.failed],
    csp: [...a.unexpectedErrors.csp, ...b.unexpectedErrors.csp],
  };
  return {
    allowedErrors: [...a.allowedErrors, ...b.allowedErrors],
    unexpectedErrors,
    unexpectedCount: a.unexpectedCount + b.unexpectedCount,
  };
}

const SCENARIO_RUNNERS = {
  F1: runF1,
  F2: runF2,
  F3: runF3,
  F4: runF4,
  F5: runF5,
  F6: runF6,
  F7: runF7,
  F8: runF8,
  F9: runF9,
};

async function attachAppShaTracker(page, onSha, onUrl) {
  try {
    await page.send("Network.enable", {
      maxTotalBufferSize: 64 * 1024 * 1024,
      maxResourceBufferSize: 32 * 1024 * 1024,
    });
  } catch {}
  const pendingReqIds = new Map();
  const inFlight = [];
  const unsubResp = page.cdp.on("Network.responseReceived", (p, sid) => {
    if (sid !== page.sessionId || !p?.response) return;
    const url = String(p.response.url || "");
    if (p.response.status >= 200 && p.response.status < 400 && /(?:^|\/)selunecraft_app_mbt\.mjs(?:[?#]|$)/.test(url)) {
      pendingReqIds.set(p.requestId, url);
      if (onUrl) onUrl(url);
    }
  });
  const unsubFin = page.cdp.on("Network.loadingFinished", (p, sid) => {
    if (sid !== page.sessionId || !pendingReqIds.has(p?.requestId)) return;
    pendingReqIds.delete(p.requestId);
    const reqId = p.requestId;
    const job = page.send("Network.getResponseBody", { requestId: reqId }, 15000)
      .then((res) => {
        if (!res || typeof res.body !== "string") return;
        const buf = res.base64Encoded ? Buffer.from(res.body, "base64") : Buffer.from(res.body, "utf8");
        if (buf.length > 0) {
          onSha(crypto.createHash("sha256").update(buf).digest("hex"));
        }
      })
      .catch(() => {});
    inFlight.push(job);
  });
  return async () => {
    await Promise.allSettled(inFlight);
    unsubResp();
    unsubFin();
  };
}

async function runFaultSuite(opts) {
  let ownServer = null;
  let baseUrl = opts.baseUrl;
  if (!baseUrl) {
    const defaultRoot = opts.rootDir
      ? path.resolve(opts.rootDir)
      : path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../..");
    ownServer = await startFixtureServer({ rootDir: defaultRoot });
    baseUrl = ownServer.baseUrl;
  }

  const urls = await resolveUrls(baseUrl);
  const selected = opts.only && opts.only.length > 0 ? opts.only : ALL_SCENARIO_IDS;
  const scenarios = {};
  const allConsoleErrors = [];
  const allPageErrors = [];
  const allHttpErrors = [];
  const allCspViolations = [];
  const browserServedAppShas = new Set();
  const fallbackServedAppShas = new Set();
  const fetchedAppUrls = new Set();
  let envInfo = null;

  try {
    for (const id of selected) {
      const meta = SCENARIO_META[id];
      const runner = SCENARIO_RUNNERS[id];
      const t0 = performance.now();

      // Launch a clean isolated temp profile per scenario
      const browser = await launchChromium({
        headless: opts.headless,
        ci: opts.ci,
        autoplayPolicy: "document-user-activation-required",
        chromiumBin: opts.chromiumBin,
      });
      if (!envInfo) envInfo = browser.getEnvironmentInfo();
      const origOpenPage = browser.openPage.bind(browser);
      const shaFlushers = [];
      browser.openPage = async (...openArgs) => {
        const page = await origOpenPage(...openArgs);
        shaFlushers.push(
          await attachAppShaTracker(
            page,
            (sha) => browserServedAppShas.add(sha),
            (u) => fetchedAppUrls.add(u),
          ),
        );
        return page;
      };

      try {
        const res = await runner(browser, urls, opts);
        const durationMs = Math.round(performance.now() - t0);
        scenarios[id] = {
          id,
          nodeId: meta.nodeId,
          name: meta.name,
          requirements: meta.reqs,
          evidenceClasses: meta.evidenceClasses,
          status: res.passed ? "PASS" : "FAIL",
          durationMs,
          checks: res.checks || {},
          subcases: res.subcases || {},
          allowedErrors: res.allowedErrors || [],
          unexpectedErrors: res.unexpectedErrors || { console: [], page: [], http: [], failed: [], csp: [] },
        };
        allConsoleErrors.push(...(res.unexpectedErrors?.console || []));
        allPageErrors.push(...(res.unexpectedErrors?.page || []));
        allHttpErrors.push(...(res.unexpectedErrors?.http || []));
        allCspViolations.push(...(res.unexpectedErrors?.csp || []));
      } catch (err) {
        const durationMs = Math.round(performance.now() - t0);
        scenarios[id] = {
          id,
          nodeId: meta.nodeId,
          name: meta.name,
          requirements: meta.reqs,
          evidenceClasses: meta.evidenceClasses,
          status: "FAIL",
          durationMs,
          error: String(err?.message || err),
          checks: {},
          subcases: {},
          allowedErrors: [],
          unexpectedErrors: { console: [], page: [{ text: String(err?.message || err) }], http: [], failed: [], csp: [] },
        };
        allPageErrors.push({ scenario: id, text: String(err?.message || err) });
      } finally {
        for (const flush of shaFlushers) {
          await flush().catch(() => {});
        }
        await browser.close();
      }
    }

    if (browserServedAppShas.size === 0 && fetchedAppUrls.size > 0) {
      for (const appUrl of fetchedAppUrls) {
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
    const passedCount = Object.values(scenarios).filter((s) => s.status === "PASS").length;
    const failedCount = Object.values(scenarios).filter((s) => s.status === "FAIL").length;
    const overallPassed = failedCount === 0 && passedCount === selected.length && Boolean(servedAppSha256);

    const aggregateEvidence = (evClass) => {
      const matching = Object.values(scenarios).filter((s) => s.evidenceClasses.includes(evClass));
      if (matching.length === 0) {
        return {
          status: evClass === "physical_host_input" ? "OPEN_HOST_REQUIRED" : "UNSUPPORTED_ENV",
          scenarios: [],
          reason: `No selected fault scenarios emit ${evClass}.`,
        };
      }
      if (evClass === "host_pipewire_pcm" && opts.headless) {
        return {
          status: "UNSUPPORTED_ENV",
          scenarios: matching.map((s) => s.id),
          reason: "Headless CDP cannot establish live PipeWire PCM output; run Layer 1 capture on host.",
        };
      }
      const ok = matching.every((s) => s.status === "PASS");
      return {
        status: ok ? "PASS" : "FAIL",
        scenarios: matching.map((s) => s.id),
        reason: ok ? `All ${matching.length} scenarios passed.` : "One or more scenarios failed.",
      };
    };

    const report = {
      schema: FAULT_SUITE_SCHEMA,
      timestamp: new Date().toISOString(),
      servedAppSha256,
      servedAppSha256Source,
      baseUrl: urls.origin,
      gameUrl: urls.gameUrl,
      launcherUrl: urls.launcherUrl,
      headless: opts.headless,
      deadlinesMs: DEADLINES,
      environment: envInfo,
      selectedScenarios: selected,
      evidence: {
        reducer_injection: aggregateEvidence("reducer_injection"),
        trusted_chromium_input: aggregateEvidence("trusted_chromium_input"),
        in_page_audio_meter: aggregateEvidence("in_page_audio_meter"),
        host_pipewire_pcm: aggregateEvidence("host_pipewire_pcm"),
        physical_host_input: {
          status: "OPEN_HOST_REQUIRED",
          scenarios: [],
          reason: "Physical touchpad/mouse checks run via playtest_bot.mjs --physical-check.",
        },
      },
      scenarios,
      summary: {
        total: selected.length,
        passed: passedCount,
        failed: failedCount,
      },
      overallPassed,
      consoleErrors: allConsoleErrors,
      pageErrors: allPageErrors,
      httpErrors: allHttpErrors,
      cspViolations: allCspViolations,
    };

    const serialized = JSON.stringify(report, null, 2) + "\n";
    if (opts.out) {
      const resolved = path.resolve(opts.out);
      fs.mkdirSync(path.dirname(resolved), { recursive: true });
      fs.writeFileSync(resolved, serialized, "utf8");
    } else {
      process.stdout.write(serialized);
    }
    return report;
  } finally {
    if (ownServer) await ownServer.close();
  }
}

const isMain = process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url);
if (isMain) {
  const opts = parseArgs(process.argv.slice(2));
  try {
    const report = await runFaultSuite(opts);
    if (opts.out) {
      console.log(JSON.stringify({
        out: path.resolve(opts.out),
        overallPassed: report.overallPassed,
        summary: report.summary,
      }));
    }
    process.exit(report.overallPassed ? 0 : 1);
  } catch (err) {
    console.error(`[fault_suite] fatal error: ${err?.stack || err}`);
    process.exit(2);
  }
}

export { runFaultSuite, SCENARIO_META, DEADLINES };
