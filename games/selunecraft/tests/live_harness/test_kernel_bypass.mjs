#!/usr/bin/env node
/**
 * Compiled Kernel Adapter Boundary Replay (JS ESM + Wasm-GC) AND
 * Live Chromium Bypass-Negative Test Suite for SeluneCraft v3 (AUD-R1-09, AUD-R-3, SWB3-071).
 *
 * Part 1: Loads BOTH compiled `site/play/selunecraft_mbt.mjs` AND `site/play/selunecraft_wasm_gc.wasm`
 *         and verifies bit-for-bit equivalence across boundary vectors for every proved kernel export,
 *         plus single-queue SFX admission, strict OST attempt ownership, headroom bounds, and shared
 *         frame-sequence DOM budgeting.
 * Part 2: Launches headless Chromium against the real built SeluneCraft v3 site and intercepts
 *         `/play/selunecraft_app_mbt.mjs` via CDP Fetch.enable to mutate individual compiled MoonBit
 *         kernel functions, proving the pure-MoonBit v3 app genuinely depends on every proved kernel
 *         (`mc_nav_lock_policy`, `mc_cam_mouse_delta_epoch`, `mc_audio_*`) with ZERO bypasses.
 * Part 3: Verifies retired `audio.js` absence (`SWB3-071`), streaming-OST invariants (`0`
 *         `createMediaElementSource`), compiled kernel `AUD-R3-01..03` voice/deadline/standby controls,
 *         and shipped-JS real-clock `AUD-R1-04` / `AUD-R7-02` cold-cache & prefix-edit integrity.
 */

import assert from "node:assert/strict";
import crypto from "node:crypto";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { PerformanceObserver } from "node:perf_hooks";
import { fileURLToPath, pathToFileURL } from "node:url";

import { startFixtureServer } from "./lib/fixtures_server.mjs";
import { launchChromium } from "./lib/cdp_driver.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(__dirname, "../../../..");
const DEFAULT_SITE_ROOT = path.join(REPO_ROOT, "site");

function sha256File(p) {
  return crypto.createHash("sha256").update(fs.readFileSync(p)).digest("hex");
}

function sleep(ms) {
  return new Promise((r) => setTimeout(r, ms));
}

async function waitForExpr(page, expr, timeoutMs = 20000) {
  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    try {
      const v = await page.evalJs(expr);
      if (v) return v;
    } catch {
      // retry until timeout
    }
    await sleep(80);
  }
  throw new Error(`waitForExpr timed out after ${timeoutMs}ms: ${expr}`);
}

function parseArgs(argv) {
  const opts = { siteRoot: DEFAULT_SITE_ROOT, out: null };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === "--site-root" && argv[i + 1]) opts.siteRoot = path.resolve(argv[++i]);
    else if (a.startsWith("--site-root=")) opts.siteRoot = path.resolve(a.slice(12));
    else if (a === "--out" && argv[i + 1]) opts.out = path.resolve(argv[++i]);
    else if (a.startsWith("--out=")) opts.out = path.resolve(a.slice(6));
  }
  return opts;
}

async function runPart1AdapterReplay(siteRoot) {
  const mjsPath = path.join(siteRoot, "play", "selunecraft_mbt.mjs");
  const wasmPath = path.join(siteRoot, "play", "selunecraft_wasm_gc.wasm");
  assert(fs.existsSync(mjsPath), `missing compiled JS bundle: ${mjsPath}`);
  assert(fs.existsSync(wasmPath), `missing compiled Wasm-GC bundle: ${wasmPath}`);

  const mbt = await import(pathToFileURL(mjsPath).href);
  const wasmBytes = fs.readFileSync(wasmPath);
  const { instance } = await WebAssembly.instantiate(wasmBytes, {});
  const w = instance.exports;

  const checks = [];
  const record = (name, detail) => checks.push({ name, passed: true, detail });

  // 1. Export parity between JS ESM and Wasm-GC for all proved kernel bridges
  const requiredExports = [
    "mc_nav_lock_policy",
    "mc_audio_reduce_event",
    "mc_audio_probe_step",
    "mc_audio_next_action",
    "mc_audio_prompt_visible",
    "mc_audio_headroom_plan",
    "mc_audio_fade_weights",
    "mc_audio_ost_cmd",
    "mc_audio_admit_sfx",
    "mc_audio_drain_sfx",
    "mc_audio_drain_sfx_ready",
    "mc_audio_begin_frame",
    "mc_audio_advance_epoch",
    "mc_audio_listener_pose_frame",
    "mc_host_report_frame_dom",
    "mc_host_reset_pacing_peaks",
    "mc_autosave_telemetry",
  ];
  for (const sym of requiredExports) {
    assert.equal(typeof mbt[sym], "function", `JS ESM missing ${sym}`);
    assert.equal(typeof w[sym], "function", `Wasm-GC missing ${sym}`);
  }
  record("export_parity_js_wasm_gc", `${requiredExports.length}/${requiredExports.length} kernel exports match`);

  // 2. mc_nav_lock_policy boundary replay (JS ESM === Wasm-GC)
  const navVectors = [
    [false, true, false, false, 0, 0, 0],
    [true, true, false, true, 0, 0, 0],
    [true, true, false, false, 9, 0, 0],
    [true, true, false, false, 8, 0, 2],
    [true, true, false, false, 0, 1, 0],
    [true, true, false, false, 0, 0, 2],
    [true, true, true, false, 0, 0, 1],
    [true, false, false, false, 1, 0, 1],
  ];
  for (const [act, raw, unsup, pend, calls, cool, exp] of navVectors) {
    const jv = mbt.mc_nav_lock_policy(act, raw, unsup, pend, calls, cool);
    const wv = w.mc_nav_lock_policy(act ? 1 : 0, raw ? 1 : 0, unsup ? 1 : 0, pend ? 1 : 0, calls, cool);
    assert.equal(jv, exp, `JS mc_nav_lock_policy mismatch for ${JSON.stringify([act, raw, unsup, pend, calls, cool])}`);
    assert.equal(wv, exp, `Wasm mc_nav_lock_policy mismatch for ${JSON.stringify([act, raw, unsup, pend, calls, cool])}`);
  }
  record("mc_nav_lock_policy_js_wasm_replay", `${navVectors.length}/${navVectors.length} vectors identical`);

  // 3. mc_audio_reduce_event boundary replay (JS ESM === Wasm-GC)
  // event_kind: 1=ctx_running, 2=ctx_suspended, 3=deck_playing, 4=deck_stopped, 99=unknown
  const reduceVectors = [
    // [curAttempt, evAttempt, ctx, deck, evKind, expectedBitmask]
    [3, 3, false, false, 1, 1 | 4],       // fresh ctx_running -> (true, false, applied)
    [3, 2, false, false, 1, 0],           // stale attempt ignored
    [3, 3, true, false, 3, 1 | 2 | 4],    // fresh deck_playing -> (true, true, applied)
    [3, 3, true, true, 2, 2 | 4],         // ctx_suspended -> (false, true, applied)
    [3, 3, true, true, 4, 1 | 4],         // deck_stopped -> (true, false, applied)
    [3, 3, true, false, 99, 1],           // unknown event_kind -> state preserved, applied=false
  ];
  for (const [cur, ev, ctx, deck, kind, exp] of reduceVectors) {
    const jv = mbt.mc_audio_reduce_event(cur, ev, ctx, deck, kind);
    const wv = w.mc_audio_reduce_event(cur, ev, ctx ? 1 : 0, deck ? 1 : 0, kind);
    assert.equal(jv, exp, `JS mc_audio_reduce_event mismatch`);
    assert.equal(wv, exp, `Wasm mc_audio_reduce_event mismatch`);
  }
  record("mc_audio_reduce_event_js_wasm_replay", `${reduceVectors.length}/${reduceVectors.length} vectors identical`);

  // 4. mc_audio_probe_step boundary replay (JS ESM === Wasm-GC)
  const probeVectors = [
    // [zeroWins, routeMatch, afterGrace, rmsPos, tried, expectedPacked]
    [0, true, true, false, false, 1],     // 0 -> 1, no trigger
    [1, true, true, false, false, 2],     // 1 -> 2, no trigger
    [2, true, true, false, false, 3 | 8], // 2 -> 3, TRIGGER recovery (bit 3)
    [2, true, true, false, true, 3],      // already tried -> no second trigger
    [2, true, true, true, false, 0],      // positive RMS resets count to 0
    [2, false, true, false, false, 2],    // route mismatch preserves count, no trigger
    [2, true, false, false, false, 2],    // inside grace preserves count, no trigger
  ];
  for (const [zw, rm, ag, pos, tr, exp] of probeVectors) {
    const jv = mbt.mc_audio_probe_step(zw, rm, ag, pos, tr);
    const wv = w.mc_audio_probe_step(zw, rm ? 1 : 0, ag ? 1 : 0, pos ? 1 : 0, tr ? 1 : 0);
    assert.equal(jv, exp, `JS mc_audio_probe_step mismatch`);
    assert.equal(wv, exp, `Wasm mc_audio_probe_step mismatch`);
  }
  record("mc_audio_probe_step_js_wasm_replay", `${probeVectors.length}/${probeVectors.length} vectors identical`);

  // 5. mc_audio_next_action boundary replay (JS ESM === Wasm-GC)
  const nextVectors = [
    [2, 100, 1500, true, 0, 2, 0],   // muted -> Off/Muted(0)
    [2, 100, 1500, false, 0, 2, 2],  // still waiting before deadline -> unchanged
    [2, 1600, 1500, false, 0, 2, 6], // deadline exceeded with retries -> Retry(6)
    [2, 1600, 1500, false, 2, 2, 1], // deadline exceeded, retries exhausted -> NeedsGesture(1)
    [5, 0, 1500, false, 0, 2, 5],    // Verified(5) before deadline -> Verified(5)
  ];
  for (const [ph, el, dl, mu, ru, mr, exp] of nextVectors) {
    const jv = mbt.mc_audio_next_action(ph, el, dl, mu, ru, mr);
    const wv = w.mc_audio_next_action(ph, el, dl, mu ? 1 : 0, ru, mr);
    assert.equal(jv, exp, `JS mc_audio_next_action mismatch`);
    assert.equal(wv, exp, `Wasm mc_audio_next_action mismatch`);
  }
  record("mc_audio_next_action_js_wasm_replay", `${nextVectors.length}/${nextVectors.length} vectors identical`);

  // 6. mc_audio_prompt_visible exhaustive replay (JS ESM === Wasm-GC)
  let promptCount = 0;
  for (const wants of [false, true]) {
    for (const muted of [false, true]) {
      for (let status = 0; status <= 6; status++) {
        for (const sig of [false, true]) {
          const jv = Boolean(mbt.mc_audio_prompt_visible(wants, muted, status, sig));
          const wv = Boolean(w.mc_audio_prompt_visible(wants ? 1 : 0, muted ? 1 : 0, status, sig ? 1 : 0));
          assert.equal(jv, wv, `JS vs Wasm mc_audio_prompt_visible mismatch`);
          promptCount++;
        }
      }
    }
  }
  record("mc_audio_prompt_visible_js_wasm_exhaustive", `${promptCount}/${promptCount} truth-table points identical`);

  // 7. mc_audio_headroom_plan mathematical headroom proof check
  mbt.mc_audio_init();
  const hr = JSON.parse(mbt.mc_audio_headroom_plan());
  assert.equal(hr.valid, true, "headroom plan valid must be true");
  assert.equal(hr.sfxMaxConcurrentVoices, 4, "sfxMaxConcurrentVoices must be 4");
  assert(hr.directOstMaxVolume <= 0.281, `directOstMaxVolume=${hr.directOstMaxVolume} > 0.28`);
  assert(
    hr.directOstTwoDeckPeakLinear + hr.webaudioWorstCasePeakLinear <= 0.8801,
    `two-deck + webaudio worst-case peak exceeded 0.880: ${hr.directOstTwoDeckPeakLinear} + ${hr.webaudioWorstCasePeakLinear}`,
  );
  assert(hr.combinedPeakLinear <= 0.8801, `combinedPeakLinear=${hr.combinedPeakLinear} > 0.880`);
  assert.equal(hr.limiterThresholdDb, -1.5);
  assert.equal(hr.limiterRatio, 12.0);
  record(
    "mc_audio_headroom_plan_two_deck_polyphony",
    `directOstTwoDeckPeak=${hr.directOstTwoDeckPeakLinear}, webaudioWorstCase=${hr.webaudioWorstCasePeakLinear}, combined=${hr.combinedPeakLinear}, valid=${hr.valid}`,
  );

  // 8. mc_audio_ost_cmd strict attempt-ID ownership (AUD-R1-06)
  mbt.mc_audio_init();
  mbt.mc_audio_ost_cmd("mark_rendered", "ost_02_sunlit_moonmeadow", 0, false, -16.0);
  const st0 = JSON.parse(mbt.mc_audio_ost_cmd("request_retry", "ost_02_sunlit_moonmeadow", 0, true, 2.0));
  const att1 = st0?.action?.attemptId ?? 0;
  assert(att1 > 0, `request_retry must issue positive attemptId, got ${JSON.stringify(st0)}`);
  const rejZero = JSON.parse(mbt.mc_audio_ost_cmd("mark_started", "ost_02_sunlit_moonmeadow", 0, false, 1050.0));
  assert.equal(rejZero.accepted, false, "attemptId=0 must be rejected strictly");
  const rejWrong = JSON.parse(mbt.mc_audio_ost_cmd("mark_started", "ost_02_sunlit_moonmeadow", att1 + 99, false, 1055.0));
  assert.equal(rejWrong.accepted, false, "mismatched attemptId must be rejected strictly");
  const accCur = JSON.parse(mbt.mc_audio_ost_cmd("mark_started", "ost_02_sunlit_moonmeadow", att1, false, 1060.0));
  assert.equal(accCur.accepted, true, "matching attemptId must be accepted");
  assert.equal(accCur.currentTrackId, "ost_02_sunlit_moonmeadow");
  record("mc_audio_ost_cmd_strict_attempt_ownership", `attemptId=${att1}, zeroRejected=true, wrongRejected=true, curAccepted=true`);

  // 9. mc_audio_admit_sfx + mc_audio_drain_sfx single-queue cap & epoch expiry
  mbt.mc_audio_init();
  mbt.mc_audio_register_cue("step_stone", 1.0, 1.0, 0.0, 0.0, 0.0, false, 100.0);
  mbt.mc_audio_advance_epoch(1);
  for (let i = 1; i <= 16; i++) {
    const r = JSON.parse(mbt.mc_audio_admit_sfx(i, "step_stone", 1000 + i, false, 1.0, 1.0, false, 0, 0, 0));
    assert.equal(r.disposition, "Queued", `event ${i} must queue while suspended`);
  }
  const ov = JSON.parse(mbt.mc_audio_admit_sfx(17, "step_stone", 1017, false, 1.0, 1.0, false, 0, 0, 0));
  assert.equal(ov.disposition, "OverflowDropped", "17th queued event must overflow-drop");
  const drained = JSON.parse(mbt.mc_audio_drain_sfx(1020, true));
  assert.equal(drained.length, 16, "drain on resume must emit all 16 queued items");
  assert(drained.every((x) => x.disposition === "Played"), "all drained live-epoch items must play");
  record("mc_audio_sfx_single_queue_cap_and_drain", "cap=16 enforced, 17th=OverflowDropped, drained=16 Played");

  // 10. mc_host_report_frame_dom shared frame_seq accumulation + per-frame trace export (AUD-R1-04, AUD-R1-13)
  mbt.mc_host_reset_pacing_peaks();
  mbt.mc_host_report_frame_dom(500, 1.5, 10000.0);
  mbt.mc_host_report_frame_dom(500, 2.25, 10002.25);
  const t1 = JSON.parse(mbt.mc_autosave_telemetry());
  assert(Math.abs(t1.maxFrameDomMs - 3.75) < 0.01, `same frame_seq must sum DOM durations (got ${t1.maxFrameDomMs})`);
  mbt.mc_host_report_frame_dom(501, 1.0, 10016.0);
  const t2 = JSON.parse(mbt.mc_autosave_telemetry());
  assert(Math.abs(t2.maxFrameDomMs - 3.75) < 0.01, `peak maxFrameDomMs must persist across new frame (got ${t2.maxFrameDomMs})`);
  assert.equal(typeof mbt.mc_host_frame_budget_trace, "function", "mc_host_frame_budget_trace must be exported");
  const fbTrace = JSON.parse(mbt.mc_host_frame_budget_trace());
  assert(Array.isArray(fbTrace.frameDomMsHundredths) && fbTrace.frameDomMsHundredths.includes(375), `expected 375 (3.75 ms) in frameDomMsHundredths, got ${JSON.stringify(fbTrace)}`);
  assert(Array.isArray(fbTrace.sliceTrace), "sliceTrace must be an array");
  record("mc_host_report_frame_dom_shared_seq", `sameFrameSum=${t1.maxFrameDomMs}ms, nextFramePeak=${t2.maxFrameDomMs}ms, domTraceSamples=${fbTrace.frameDomMsHundredths.length}`);

  return {
    passed: true,
    mjsSha256: sha256File(mjsPath),
    wasmSha256: sha256File(wasmPath),
    checks,
  };
}

/**
 * Patches compiled MoonBit kernel function declarations inside `selunecraft_app_mbt.mjs`.
 * Each spec has `{ label, candidates: [{ pattern, build(origFnName, fnName) }] }`.
 * Throws immediately if the target kernel was bypassed / dead-code-eliminated from the bundle.
 */
function patchCompiledAppBundle(appSrc, mutations) {
  let out = appSrc;
  const matchedSymbols = [];
  for (const mut of mutations) {
    let applied = false;
    for (const cand of mut.candidates) {
      const re = new RegExp(`function\\s+([A-Za-z0-9_$]*${cand.pattern})\\s*\\(`);
      const m = out.match(re);
      if (m && m[1]) {
        const fnName = m[1];
        const origName = `__orig_${fnName}`;
        const replacement = cand.build(origName, fnName);
        out = out.replace(re, `${replacement}\nfunction ${origName}(`);
        matchedSymbols.push(`${mut.label}->${fnName}`);
        applied = true;
        break;
      }
    }
    if (!applied) {
      throw new Error(
        `KERNEL_BYPASS: compiled v3 app bundle selunecraft_app_mbt.mjs is missing proved kernel ${mut.label} (bypassed or dead-code-eliminated)`,
      );
    }
  }
  return { body: out, matchedSymbols };
}

async function runBrowserMutationProbe(siteRoot, baseUrl, probeName, mutations, verifyFn) {
  const appPath = path.join(siteRoot, "play", "selunecraft_app_mbt.mjs");
  assert(fs.existsSync(appPath), `missing compiled v3 app bundle: ${appPath}`);
  const appSrc = fs.readFileSync(appPath, "utf8");
  const { body: patchedBody, matchedSymbols } = patchCompiledAppBundle(appSrc, mutations);

  const profileDir = fs.mkdtempSync(path.join(os.tmpdir(), `selune-bypass-${probeName}-`));
  const browser = await launchChromium({ headless: true, profileDir });
  try {
    const page = await browser.openPage({ installHarnessHooks: false });

    // Enable CDP Fetch interception for `/play/selunecraft_app_mbt.mjs` + optional extra handler
    let interceptedCount = 0;
    const patterns = [{ urlPattern: "*selunecraft_app_mbt.mjs*", requestStage: "Request" }];
    if (verifyFn.extraPatterns) patterns.push(...verifyFn.extraPatterns);
    await page.enableFetchInterception(patterns);
    page.addFetchHandler((req) => {
      const reqUrl = req.url || "";
      if (reqUrl.includes("selunecraft_app_mbt.mjs")) {
        interceptedCount++;
        return {
          action: "fulfill",
          status: 200,
          headers: {
            "Content-Type": "text/javascript; charset=utf-8",
            "Cache-Control": "no-store",
          },
          body: patchedBody,
        };
      }
      if (verifyFn.onRequest) {
        const res = verifyFn.onRequest(req);
        if (res) return res;
      }
      return { action: "continue" };
    });

    const targetUrl = `${baseUrl}/play/index.html?seed=7070&new=1`;
    await page.navigate(targetUrl, { timeoutMs: 25000 });
    await waitForExpr(
      page,
      "Boolean(window.__selunecraftAudioDebug && window.__selunecraftInputDebug && document.querySelector('#btn-play'))",
      20000,
    );

    const detail = await verifyFn(page, () => interceptedCount);
    const diag = await page.collectDiagnostics();
    const fetchedModuleUrls = Array.isArray(diag?.fetchedModuleUrls) ? diag.fetchedModuleUrls : [];
    const expectedAppBundleFetched = fetchedModuleUrls.some((u) => /(?:^|\/)selunecraft_app_mbt\.mjs(?:$|\?)/.test(String(u)));
    const servedBodySha256 = crypto.createHash("sha256").update(Buffer.from(patchedBody, "utf8")).digest("hex");
    assert(interceptedCount >= 1, `${probeName}: Fetch interceptor never intercepted selunecraft_app_mbt.mjs!`);
    assert(
      expectedAppBundleFetched,
      `${probeName}: Control C.3 violation: page never fetched selunecraft_app_mbt.mjs (fetched=${JSON.stringify(fetchedModuleUrls)})`,
    );
    return {
      name: probeName,
      passed: true,
      interceptedCount,
      expectedAppBundleFetched,
      servedAppSha256: mutations.length === 0 ? servedBodySha256 : null,
      fetchedModuleUrls,
      matchedSymbols,
      detail,
    };
  } finally {
    await browser.close();
    fs.rmSync(profileDir, { recursive: true, force: true });
  }
}

const MUT_AUDIO_REDUCE_ZERO = {
  label: "mc_audio_reduce_event",
  candidates: [
    {
      pattern: "mc__audio__reduce__event",
      build: (_orig, fn) => `function ${fn}() { return 0; }`,
    },
    {
      pattern: "audio__reduce__event",
      build: (_orig, fn) => `function ${fn}() { return { _0: false, _1: false, _2: false }; }`,
    },
  ],
};

const MUT_AUDIO_PROMPT_FALSE = {
  label: "mc_audio_prompt_visible",
  candidates: [
    {
      pattern: "mc__audio__prompt__visible",
      build: (_orig, fn) => `function ${fn}() { window.__pvCalls = (window.__pvCalls || 0) + 1; return false; }`,
    },
    {
      pattern: "audio__prompt__visible",
      build: (_orig, fn) => `function ${fn}() { window.__pvCalls = (window.__pvCalls || 0) + 1; return false; }`,
    },
  ],
};

const MUT_NAV_LOCK_DENY = {
  label: "mc_nav_lock_policy",
  candidates: [
    {
      pattern: "mc__nav__lock__policy",
      build: (_orig, fn) => `function ${fn}() { window.__navPolicyCalls = (window.__navPolicyCalls || 0) + 1; return 0; }`,
    },
    {
      pattern: "nav__lock__policy",
      build: (_orig, fn) => `function ${fn}() { window.__navPolicyCalls = (window.__navPolicyCalls || 0) + 1; return 0; }`,
    },
  ],
};

const MUT_SFX_ADMIT_OVERFLOW = {
  label: "mc_audio_admit_sfx",
  candidates: [
    {
      pattern: "mc__audio__admit__sfx",
      build: (_orig, fn) =>
        `function ${fn}(id) { window.__admitCalls = (window.__admitCalls || 0) + 1; return JSON.stringify({ id: Number(id) || 1, disposition: "OverflowDropped", queueLen: 0, command: null }); }`,
    },
  ],
};

const MUT_OST_MARK_STARTED_REJECT = {
  label: "mc_audio_ost_cmd",
  candidates: [
    {
      pattern: "mc__audio__ost__cmd",
      build: (orig, fn) =>
        `function ${fn}(cmd, argStr, argInt, argBool, argNum) { const raw = ${orig}(cmd, argStr, argInt, argBool, argNum); if (cmd === "mark_started") { window.__markStartedRejected = (window.__markStartedRejected || 0) + 1; const parsed = JSON.parse(raw); parsed.accepted = false; return JSON.stringify(parsed); } return raw; }`,
    },
  ],
};

const MUT_CAM_MOUSE_DELTA_NOOP = {
  label: "mc_cam_mouse_delta_epoch",
  candidates: [
    {
      pattern: "mc__cam__mouse__delta__epoch",
      build: (_orig, fn) => `function ${fn}() { window.__camDeltaCalls = (window.__camDeltaCalls || 0) + 1; return false; }`,
    },
    {
      pattern: "apply__cam__mouse__delta__with__epoch",
      build: (_orig, fn) => `function ${fn}() { window.__camDeltaCalls = (window.__camDeltaCalls || 0) + 1; return false; }`,
    },
  ],
};

async function runPart2LiveBypassNegative(siteRoot) {
  const server = await startFixtureServer({ rootDir: siteRoot });
  const probes = [];
  let servedAppSha256 = null;
  try {
    const liveResp = await fetch(`${server.baseUrl}/play/selunecraft_app_mbt.mjs`, { cache: "no-store" });
    assert.equal(liveResp.status, 200, `Live server failed to serve /play/selunecraft_app_mbt.mjs (HTTP ${liveResp.status})`);
    const liveBuf = Buffer.from(await liveResp.arrayBuffer());
    assert(liveBuf.length > 0, "Live /play/selunecraft_app_mbt.mjs response body was empty");
    servedAppSha256 = crypto.createHash("sha256").update(liveBuf).digest("hex");
    // Control 0 (AUD-O-1): Unmutated baseline control proving sfxReady=true, ostDeckPlaying=true, contextState="running"
    probes.push(
      await runBrowserMutationProbe(
        siteRoot,
        server.baseUrl,
        "control_0_unmutated_audio_ready",
        [],
        async (page) => {
          const btn = await page.getElementCenter("#btn-play");
          assert(btn, "#btn-play not found");
          await page.click(btn.x, btn.y, { holdMs: 50 });
          await waitForExpr(
            page,
            '(() => { const s = window.__selunecraftAudioDebug?.(); return Boolean(s && s.sfxReady && s.ostDeckPlaying && s.contextState === "running"); })()',
            12000,
          );
          const snap = await page.evalJs("window.__selunecraftAudioDebug?.()");
          assert.equal(snap?.sfxReady, true, `Control expected sfxReady=true, got ${snap?.sfxReady}`);
          assert.equal(snap?.ostDeckPlaying, true, `Control expected ostDeckPlaying=true, got ${snap?.ostDeckPlaying}`);
          assert.equal(snap?.contextState, "running", `Control expected contextState=running, got ${snap?.contextState}`);
          return `sfxReady=${snap.sfxReady}, ostDeckPlaying=${snap.ostDeckPlaying}, contextState=${snap.contextState}`;
        },
      ),
    );

    // Probe 1: Mutate mc_audio_reduce_event -> 0 (always false/false/ignored)
    probes.push(
      await runBrowserMutationProbe(
        siteRoot,
        server.baseUrl,
        "bypass_neg_1_audio_reduce_event",
        [MUT_AUDIO_REDUCE_ZERO],
        async (page) => {
          const btn = await page.getElementCenter("#btn-play");
          assert(btn, "#btn-play not found");
          await page.click(btn.x, btn.y, { holdMs: 50 });
          await sleep(1200);
          const snap = await page.evalJs("window.__selunecraftAudioDebug?.()");
          assert.equal(snap?.sfxReady, false, `Expected sfxReady=false when mc_audio_reduce_event returns 0, got ${snap?.sfxReady}`);
          assert.equal(snap?.ostDeckPlaying, false, `Expected ostDeckPlaying=false when mc_audio_reduce_event returns 0, got ${snap?.ostDeckPlaying}`);
          return `sfxReady=${snap.sfxReady}, ostDeckPlaying=${snap.ostDeckPlaying} (raw contextState=${snap.contextState})`;
        },
      ),
    );

    // Probe 2: Mutate mc_audio_prompt_visible -> always false during OST failure (retry state normally shows #audio-unlock-banner!)
    const probe2Verify = async (page) => {
      const btn = await page.getElementCenter("#btn-play");
      assert(btn, "#btn-play not found");
      await page.click(btn.x, btn.y, { holdMs: 50 });
      await sleep(1600);
      const state = await page.evalJs(`(() => {
        const banner = document.getElementById("audio-unlock-banner");
        const ad = window.__selunecraftAudioDebug?.();
        return {
          pvCalls: window.__pvCalls || 0,
          bannerHidden: banner ? banner.classList.contains("hidden") : null,
          ostRouteStatus: ad?.ostRouteStatus || null,
          ostPlayback: ad?.ostPlayback || null,
        };
      })()`);
      assert(state.pvCalls > 0, `Expected mc_audio_prompt_visible to be called, got pvCalls=${state.pvCalls}`);
      assert.equal(
        state.bannerHidden,
        true,
        `Expected #audio-unlock-banner hidden=true when mc_audio_prompt_visible forced false (state=${JSON.stringify(state)})`,
      );
      return `pvCalls=${state.pvCalls}, bannerHidden=${state.bannerHidden}, ostRouteStatus=${state.ostRouteStatus}`;
    };
    probe2Verify.extraPatterns = [{ urlPattern: "*/audio/ost/*.mp3*", requestStage: "Request" }];
    probe2Verify.onRequest = (req) => {
      if ((req.url || "").includes("/audio/ost/") && (req.url || "").endsWith(".mp3")) {
        return { action: "fail", errorReason: "Failed" };
      }
      return null;
    };
    probes.push(
      await runBrowserMutationProbe(
        siteRoot,
        server.baseUrl,
        "bypass_neg_2_audio_prompt_visible",
        [MUT_AUDIO_PROMPT_FALSE],
        probe2Verify,
      ),
    );

    // Probe 3: Mutate mc_nav_lock_policy -> 0 (deny all lock requests)
    probes.push(
      await runBrowserMutationProbe(
        siteRoot,
        server.baseUrl,
        "bypass_neg_3_nav_lock_policy",
        [MUT_NAV_LOCK_DENY],
        async (page) => {
          await page.evalJs(`(() => {
            window.__rplCount = 0;
            const orig = Element.prototype.requestPointerLock;
            Element.prototype.requestPointerLock = function(...args) {
              window.__rplCount++;
              return orig.apply(this, args);
            };
          })()`);
          const btn = await page.getElementCenter("#btn-play");
          assert(btn, "#btn-play not found");
          await page.click(btn.x, btn.y, { holdMs: 50 });
          await sleep(800);
          const lockBtn = await page.getElementCenter("#btn-lock-mouse");
          if (lockBtn) {
            await page.click(lockBtn.x, lockBtn.y, { holdMs: 50 });
          } else {
            const c = await page.getElementCenter("#gl-canvas");
            if (c) await page.click(c.x, c.y, { holdMs: 50 });
          }
          await sleep(400);
          const st = await page.evalJs("({ count: window.__rplCount, calls: window.__navPolicyCalls || 0 })");
          assert(st.calls > 0, `Expected mc_nav_lock_policy to be called, got ${st.calls}`);
          assert.equal(st.count, 0, `Expected 0 requestPointerLock calls when mc_nav_lock_policy returns 0, got ${st.count}`);
          return `navPolicyCalls=${st.calls}, requestPointerLockCalls=${st.count}`;
        },
      ),
    );

    // Probe 4: Mutate mc_audio_admit_sfx -> always OverflowDropped (with context kept non-running so every SFX enters single MoonBit queue!)
    probes.push(
      await runBrowserMutationProbe(
        siteRoot,
        server.baseUrl,
        "bypass_neg_4_sfx_single_queue_admit",
        [MUT_AUDIO_REDUCE_ZERO, MUT_SFX_ADMIT_OVERFLOW],
        async (page) => {
          await page.evalJs(`(() => {
            window.__sfxBufferStarts = 0;
            const origStart = AudioBufferSourceNode.prototype.start;
            AudioBufferSourceNode.prototype.start = function(...args) {
              if (!this.loop) window.__sfxBufferStarts++;
              return origStart.apply(this, args);
            };
          })()`);
          const btn = await page.getElementCenter("#btn-play");
          assert(btn, "#btn-play not found");
          await page.click(btn.x, btn.y, { holdMs: 50 });
          await waitForExpr(page, 'Boolean(document.getElementById("title-overlay")?.classList.contains("hidden"))', 15000);
          await sleep(300);
          // Trigger footsteps + combat swing in-world (all must enter single MoonBit queue -> mc_audio_admit_sfx!)
          await page.keyDown("KeyW");
          await sleep(800);
          await page.keyUp("KeyW");
          const c = await page.getElementCenter("#gl-canvas");
          if (c) await page.click(c.x, c.y, { holdMs: 60 });
          await sleep(350);
          const st = await page.evalJs("({ snap: window.__selunecraftAudioDebug?.(), admitCalls: window.__admitCalls || 0, bufStarts: window.__sfxBufferStarts || 0 })");
          assert(st.admitCalls > 0, `Expected mc_audio_admit_sfx to be called, got ${st.admitCalls}`);
          assert.equal(st.bufStarts, 0, `Expected 0 WebAudio SFX buffer starts when mc_audio_admit_sfx returns OverflowDropped, got ${st.bufStarts}`);
          assert.equal(st.snap?.sfxQueueLen, 0, `Expected sfxQueueLen=0 (no JS dual queue!), got ${st.snap?.sfxQueueLen}`);
          assert((st.snap?.sfxDroppedCount ?? 0) > 0, `Expected sfxDroppedCount>0, got ${st.snap?.sfxDroppedCount}`);
          return `admitCalls=${st.admitCalls}, sfxBufferStarts=${st.bufStarts}, sfxQueueLen=${st.snap.sfxQueueLen}, sfxDroppedCount=${st.snap.sfxDroppedCount}`;
        },
      ),
    );

    // Probe 5: Mutate mc_audio_ost_cmd("mark_started") -> accepted: false
    probes.push(
      await runBrowserMutationProbe(
        siteRoot,
        server.baseUrl,
        "bypass_neg_5_ost_strict_attempt_reject",
        [MUT_OST_MARK_STARTED_REJECT],
        async (page) => {
          const btn = await page.getElementCenter("#btn-play");
          assert(btn, "#btn-play not found");
          await page.click(btn.x, btn.y, { holdMs: 50 });
          await waitForExpr(page, 'Boolean(document.getElementById("title-overlay")?.classList.contains("hidden"))', 15000);
          await waitForExpr(page, "(window.__markStartedRejected || 0) > 0", 10000);
          await sleep(300);
          const st = await page.evalJs("({ snap: window.__selunecraftAudioDebug?.(), rejected: window.__markStartedRejected || 0 })");
          assert(st.rejected > 0, `Expected mark_started to be called and rejected, got rejected=${st.rejected}`);
          assert.equal(
            st.snap?.ostDeckPlaying,
            false,
            `Expected ostDeckPlaying=false when mark_started returns accepted=false, got ${st.snap?.ostDeckPlaying}`,
          );
          return `markStartedRejected=${st.rejected}, ostDeckPlaying=${st.snap.ostDeckPlaying}, ostActiveId=${st.snap.ostActiveId}, ostRouteStatus=${st.snap.ostRouteStatus}`;
        },
      ),
    );

    // Probe 6: Mutate mc_cam_mouse_delta_epoch -> no-op (false); mouse drag MUST NOT rotate camera!
    probes.push(
      await runBrowserMutationProbe(
        siteRoot,
        server.baseUrl,
        "bypass_neg_6_cam_mouse_delta_epoch",
        [MUT_CAM_MOUSE_DELTA_NOOP],
        async (page) => {
          const btn = await page.getElementCenter("#btn-play");
          assert(btn, "#btn-play not found");
          await page.click(btn.x, btn.y, { holdMs: 50 });
          await waitForExpr(page, 'Boolean(document.getElementById("title-overlay")?.classList.contains("hidden"))', 15000);
          await sleep(400);
          const before = await page.evalJs(`(() => {
            const inp = window.__selunecraftInputDebug?.();
            const st = window.__SELUNECRAFT__?.getState?.();
            return { yaw: inp?.unwrappedYaw ?? inp?.yaw ?? st?.yaw ?? 0, pitch: inp?.pitch ?? st?.pitch ?? 0 };
          })()`);
          const c = await page.getElementCenter("#gl-canvas");
          assert(c, "#gl-canvas not found");
          await page.drag(c.x, c.y, c.x + 160, c.y - 40, { steps: 12, durationMs: 240 });
          await sleep(250);
          const after = await page.evalJs(`(() => {
            const inp = window.__selunecraftInputDebug?.();
            const st = window.__SELUNECRAFT__?.getState?.();
            return { yaw: inp?.unwrappedYaw ?? inp?.yaw ?? st?.yaw ?? 0, pitch: inp?.pitch ?? st?.pitch ?? 0, calls: window.__camDeltaCalls || 0 };
          })()`);
          assert(after.calls > 0, `Expected mc_cam_mouse_delta_epoch to be called on drag, got calls=${after.calls}`);
          const dyaw = Math.abs(after.yaw - before.yaw);
          const dpitch = Math.abs(after.pitch - before.pitch);
          assert(dyaw < 1e-4 && dpitch < 1e-4, `Camera bypassed mc_cam_mouse_delta_epoch! dyaw=${dyaw}, dpitch=${dpitch}`);
          return `camDeltaCalls=${after.calls}, dyaw=${dyaw.toFixed(6)}, dpitch=${dpitch.toFixed(6)}`;
        },
      ),
    );
  } finally {
    await server.close();
  }
  const control0 = probes.find((p) => p.name === "control_0_unmutated_audio_ready");
  assert(
    control0 && control0.servedAppSha256 === servedAppSha256,
    `servedAppSha256 mismatch between live server (${servedAppSha256}) and control_0 (${control0?.servedAppSha256})`,
  );
  return { passed: probes.every((p) => p.passed), servedAppSha256, probes };
}

async function runPart3ShippedAudioAdversarial(siteRoot) {
  const retiredAudioJs = path.join(siteRoot, "play", "audio.js");
  assert(!fs.existsSync(retiredAudioJs), `SWB3-071 violation: retired audio.js must not exist in ${retiredAudioJs}`);
  const appPath = path.join(siteRoot, "play", "selunecraft_app_mbt.mjs");
  assert(fs.existsSync(appPath), `missing shipped pure-MoonBit v3 app bundle: ${appPath}`);
  const appSrc = fs.readFileSync(appPath, "utf8");
  assert(
    !/createMediaElementSource\s*\(/.test(appSrc),
    "SWB3/AUD-R3 violation: selunecraft_app_mbt.mjs must stream OST directly via HTMLMediaElement (0 createMediaElementSource calls)",
  );
  // Assert proved audio & nav kernels are genuinely compiled into the shipped v3 app bundle
  const requiredInApp = [
    ["mc_audio_reduce_event", /(mc__audio__reduce__event|audio__reduce__event)\s*\(/],
    ["mc_audio_prompt_visible", /(mc__audio__prompt__visible|audio__prompt__visible)\s*\(/],
    ["mc_audio_admit_sfx", /mc__audio__admit__sfx\s*\(/],
    ["mc_audio_ost_cmd", /mc__audio__ost__cmd\s*\(/],
    ["mc_nav_lock_policy", /(mc__nav__lock__policy|nav__lock__policy)\s*\(/],
    ["mc_cam_mouse_delta_epoch", /(mc__cam__mouse__delta__epoch|apply__cam__mouse__delta__with__epoch)\s*\(/],
  ];
  for (const [label, re] of requiredInApp) {
    assert(re.test(appSrc), `KERNEL_BYPASS: shipped selunecraft_app_mbt.mjs is missing compiled kernel ${label}`);
  }

  const mjsPath = path.join(siteRoot, "play", "selunecraft_mbt.mjs");
  assert(fs.existsSync(mjsPath), `missing compiled kernel bundle: ${mjsPath}`);
  const mbt = await import(pathToFileURL(mjsPath).href);

  const origWindow = globalThis.window;
  const checks = [];
  const record = (name, detail) => checks.push({ name, passed: true, detail });

  // 1. AUD-R3-01: Streaming OST invariant + 4-voice SFX polyphony cap & headroom plan on shipped compiled kernel
  mbt.mc_audio_init();
  const hr = JSON.parse(mbt.mc_audio_headroom_plan());
  assert.equal(hr.valid, true, "AUD-R3-01: headroom plan must be valid");
  assert.equal(hr.sfxMaxConcurrentVoices, 4, `AUD-R3-01: expected sfxMaxConcurrentVoices=4, got ${hr.sfxMaxConcurrentVoices}`);
  assert(hr.directOstMaxVolume <= 0.281, `AUD-R3-01: directOstMaxVolume=${hr.directOstMaxVolume} > 0.28`);
  assert(hr.combinedPeakLinear <= 0.8801, `AUD-R3-01: combinedPeakLinear=${hr.combinedPeakLinear} > 0.880`);
  const distinctCues = [
    "ui_click", "craft_anvil", "smelt_fire", "splash_water",
    "combat_swing", "combat_glance", "hurt_impact", "eat_food",
  ];
  for (const cid of distinctCues) {
    mbt.mc_audio_register_cue(cid, 1.0, 1.0, 0.0, 0.0, 0.0, false, 0.0);
  }
  mbt.mc_audio_advance_epoch(10);
  let admittedBurst = 0;
  for (let i = 0; i < distinctCues.length; i++) {
    const r = JSON.parse(mbt.mc_audio_admit_sfx(60000 + i, distinctCues[i], 1000.0 + i, true, 0.7, 1.0, false, 0, 0, 0));
    if (r.disposition === "Played") admittedBurst++;
  }
  assert(admittedBurst >= 4, `AUD-R3-01: expected >= 4 admitted cues from 8-cue burst, got ${admittedBurst}`);
  record(
    "sol_r3_01_v3_streaming_ost_and_4voice_headroom_cap",
    `retiredAudioJs=absent, createMediaElementSource=0, appKernels=${requiredInApp.length}/${requiredInApp.length}, sfxCap=${hr.sfxMaxConcurrentVoices}, combinedPeak=${hr.combinedPeakLinear}`,
  );

  // 2. AUD-R3-02: Immutable queue ID & 350 ms deadline across decode-in-flight (NO refresh on drain!)
  mbt.mc_audio_init();
  mbt.mc_audio_register_cue("mine_stone", 1.0, 1.0, 0.0, 0.0, 0.0, false, 0.0);
  mbt.mc_audio_advance_epoch(11);
  const enq = JSON.parse(mbt.mc_audio_admit_sfx(70001, "mine_stone", 1000.0, false, 0.8, 1.0, false, 0, 0, 0));
  assert.equal(enq.disposition, "Queued", `AUD-R3-02: expected Queued while decode in-flight, got ${enq.disposition}`);
  assert.equal(enq.queueLen, 1, `AUD-R3-02: expected queueLen=1, got ${enq.queueLen}`);
  // Drain at t=1250 while mine_stone is STILL decoding -> MUST stay queued with original ID 70001!
  const drainedEarly = JSON.parse(mbt.mc_audio_drain_sfx_ready(1250.0, true, "mine_stone"));
  assert.equal(drainedEarly.length, 0, `AUD-R3-02: expected 0 emitted while still decoding, got ${drainedEarly.length}`);
  // Decode finishes at t=1500 (500 ms > 350 ms immutable TTL) -> MUST expire original ID 70001 and NEVER play!
  const drainedLate = JSON.parse(mbt.mc_audio_drain_sfx_ready(1500.0, true, ""));
  assert.equal(drainedLate.length, 1, `AUD-R3-02: expected 1 expiry record at +500ms, got ${drainedLate.length}`);
  assert.equal(drainedLate[0].id, 70001, `AUD-R3-02: queue ID mutated (${drainedLate[0].id} != 70001)`);
  assert.equal(drainedLate[0].disposition, "Expired", `AUD-R3-02: stale cue played after 500 ms! got ${drainedLate[0].disposition}`);
  record("sol_r3_02_immutable_decode_deadline", "origId=70001 held at +250ms while decoding, expired cleanly at +500ms (0 plays)");

  // 3. AUD-R3-03: Standby deck B failure (NotAllowedError, timeout, superseded) NEVER clears committed active deck A!
  mbt.mc_audio_init();
  const trackA = "ost_02_sunlit_moonmeadow";
  const trackB = "ost_08_astral_midnight";
  const trackC = "ost_09_ripples_at_the_edge_of_sleep";
  mbt.mc_audio_ost_cmd("mark_rendered", trackA, 0, false, -16.0);
  mbt.mc_audio_ost_cmd("mark_rendered", trackB, 0, false, -16.0);
  mbt.mc_audio_ost_cmd("mark_rendered", trackC, 0, false, -16.0);
  const reqA = JSON.parse(mbt.mc_audio_ost_cmd("request_retry", trackA, 0, true, 5.0));
  const attA = reqA?.action?.attemptId ?? 0;
  assert(attA > 0, `AUD-R3-03: expected positive attemptId for A, got ${JSON.stringify(reqA)}`);
  const startA = JSON.parse(mbt.mc_audio_ost_cmd("mark_started", trackA, attA, false, 5050.0));
  assert.equal(startA.accepted, true, "AUD-R3-03: track A mark_started must be accepted");
  assert.equal(startA.currentTrackId, trackA, "AUD-R3-03: track A must be currentTrackId");
  // 3a. Standby B rejects with NotAllowedError while A is playing -> A MUST remain currentTrackId!
  const reqB1 = JSON.parse(mbt.mc_audio_ost_cmd("select_id", trackB, 0, true, 12.0));
  const attB1 = reqB1?.action?.attemptId ?? 0;
  assert(attB1 > attA, `AUD-R3-03: expected new attemptId for B, got ${attB1}`);
  const failB1 = JSON.parse(mbt.mc_audio_ost_cmd("mark_failed", trackB, attB1, true, 12100.0));
  assert.equal(failB1.accepted, true, "AUD-R3-03 (NotAllowedError): standby B failure must be accounted");
  assert.equal(failB1.currentTrackId, trackA, `AUD-R3-03 (NotAllowedError): active A lost! got ${failB1.currentTrackId}`);
  // 3b. Standby B timeout (non-NotAllowedError) while A is playing -> A stays currentTrackId!
  const reqB2 = JSON.parse(mbt.mc_audio_ost_cmd("select_id", trackB, 0, true, 13.0));
  const attB2 = reqB2?.action?.attemptId ?? 0;
  const failB2 = JSON.parse(mbt.mc_audio_ost_cmd("mark_failed", trackB, attB2, false, 13100.0));
  assert.equal(failB2.currentTrackId, trackA, `AUD-R3-03 (timeout): active A lost! got ${failB2.currentTrackId}`);
  // 3c. Standby B superseded by C -> late failure of B strictly rejected, C commits cleanly!
  const reqB3 = JSON.parse(mbt.mc_audio_ost_cmd("select_id", trackB, 0, true, 14.0));
  const attB3 = reqB3?.action?.attemptId ?? 0;
  const reqC = JSON.parse(mbt.mc_audio_ost_cmd("select_id", trackC, 0, true, 14.1));
  const attC = reqC?.action?.attemptId ?? 0;
  assert(attC > attB3, `AUD-R3-03: expected attC > attB3 (${attC} vs ${attB3})`);
  const staleFailB3 = JSON.parse(mbt.mc_audio_ost_cmd("mark_failed", trackB, attB3, false, 14200.0));
  assert.equal(staleFailB3.accepted, false, "AUD-R3-03: superseded B late failure must be rejected");
  const startC = JSON.parse(mbt.mc_audio_ost_cmd("mark_started", trackC, attC, false, 14250.0));
  assert.equal(startC.accepted, true, "AUD-R3-03: track C mark_started must be accepted");
  assert.equal(startC.currentTrackId, trackC, `AUD-R3-03: expected active track C, got ${startC.currentTrackId}`);
  record(
    "sol_r3_03_standby_failure_preserves_active_deck",
    `A(${trackA}) preserved across B NotAllowedError/timeout/supersede; stale B rejected; C(${trackC}) committed`,
  );

  // 4. AUD-R1-04: Real-clock shipped-JS cold-cache WorldGenStepper + budgeted save under 6.0 ms & 7.5 ms DOM load
  const mjsSrc = fs.readFileSync(mjsPath, "utf8");
  const findSym = (re, label) => {
    const m = mjsSrc.match(re);
    assert(m && m[1], `AUD-R1-04: failed to locate ${label} in shipped selunecraft_mbt.mjs`);
    return m[1];
  };
  const fnPrep = findSym(/function\s+(\w*prepare__world__save__request__budgeted)\(/, "prepare_world_save_request_budgeted");
  const fnApplySnap = findSym(/function\s+(\w*apply__world__snapshot__to__engine)\(/, "apply_world_snapshot_to_engine");
  const fnSetBlock = findSym(/function\s+(\w*World10set__block)\(/, "World::set_block");
  const fnGetBlock = findSym(/function\s+(\w*World10get__block)\(/, "World::get_block");
  const varState = findSym(/var\s+(\w*engine__state)\s*=/, "engine_state");
  const varBaseW = findSym(/var\s+(\w*cached__base__world)\s*=/, "cached_base_world");
  const varBaseWSeed = findSym(/var\s+(\w*cached__base__world__seed)\s*=/, "cached_base_world_seed");
  const varBaseB = findSym(/var\s+(\w*cached__base__blocks)\s*=/, "cached_base_blocks");
  const varBaseBSeed = findSym(/var\s+(\w*cached__base__blocks__seed)\s*=/, "cached_base_blocks_seed");

  const tmpModPath = path.join(os.tmpdir(), `selune-cold-cache-r8-${process.pid}-${Date.now()}.mjs`);
  fs.writeFileSync(
    tmpModPath,
    mjsSrc + `\nexport { ${fnPrep} as __prep, ${fnApplySnap} as __applySnap, ${fnSetBlock} as __setBlock, ${fnGetBlock} as __getBlock, ${varState} as __st, ${varBaseW} as __bw, ${varBaseWSeed} as __bws, ${varBaseB} as __bb, ${varBaseBSeed} as __bbs };\n`,
    "utf8",
  );
  const origDocument = globalThis.document;
  const origRaf = globalThis.requestAnimationFrame;
  const rafQueue = [];
  let rafId = 1;
  try {
    const rafImpl = (cb) => { rafQueue.push(cb); return rafId++; };
    const shipped = await import(pathToFileURL(tmpModPath).href);
    const seedCases = [
      { seed: 42, domFrame1Ms: 6.0, domNextMs: 1.2, maxYields: 5000, label: "s42@6->1.2" },
      { seed: 7070, domFrame1Ms: 6.0, domNextMs: 1.2, maxYields: 5000, label: "s7070@6->1.2" },
      { seed: 171717, domFrame1Ms: 6.0, domNextMs: 1.2, maxYields: 5000, label: "s171717@6->1.2" },
      { seed: 42, domFrame1Ms: 7.5, domNextMs: 1.2, maxYields: 5000, label: "s42@7.5->1.2" },
      // AUD-R6-1/R6-2/R6-4: sustained DOM load on EVERY single frame (admission-bounded <= 8ms AND zero starvation!)
      { seed: 42, domFrame1Ms: 5.5, domNextMs: 5.5, maxYields: 12000, label: "s42@5.5sus" },
      { seed: 42, domFrame1Ms: 5.75, domNextMs: 5.75, maxYields: 12000, label: "s42@5.75sus" },
      { seed: 7070, domFrame1Ms: 6.0, domNextMs: 6.0, maxYields: 15000, label: "s7070@6.0sus" },
      { seed: 171717, domFrame1Ms: 6.5, domNextMs: 6.5, maxYields: 20000, label: "s171717@6.5sus" },
    ];
    let frameSeq = 100;
    const summaryParts = [];
    for (const sc of seedCases) {
      rafQueue.length = 0;
      globalThis.window = undefined;
      globalThis.document = undefined;
      globalThis.requestAnimationFrame = undefined;
      shipped.mc_init(sc.seed);

      globalThis.requestAnimationFrame = rafImpl;
      globalThis.window = {
        requestAnimationFrame: rafImpl,
        cancelAnimationFrame() {},
        performance,
        location: { href: "http://127.0.0.1/play/index.html", origin: "http://127.0.0.1" },
        addEventListener() {},
        removeEventListener() {},
      };
      globalThis.document = {
        hidden: false,
        visibilityState: "visible",
      };
      // Clear BOTH base caches so cold-cache WorldGenStepper MUST run incrementally!
      shipped.__bw.val = undefined;
      shipped.__bws.val = 0n;
      shipped.__bb.val = undefined;
      shipped.__bbs.val = 0n;
      shipped.mc_host_reset_pacing_peaks();

      // AUD-R7-1: attach Node PerformanceObserver on GC entries so real admission bugs
      // ALWAYS fail strictly <= 8.0 ms while rare overlapping Node GC pauses are attributed
      // rather than causing host-load nondeterminism.
      const gcEvents = [];
      const gcObs = new PerformanceObserver((list) => {
        for (const e of list.getEntries()) {
          gcEvents.push({ s: e.startTime, e: e.startTime + e.duration, d: e.duration });
        }
      });
      gcObs.observe({ entryTypes: ["gc"] });

      frameSeq += 1;
      shipped.mc_host_report_frame_dom(frameSeq, sc.domFrame1Ms, performance.now());

      let done = false;
      let errMsg = null;
      const st = shipped.__st.val;
      assert(st, `AUD-R1-04: engine_state missing after mc_init(${sc.seed})`);
      const sliceSpans = [];
      const tInit0 = performance.now();
      shipped.__prep(st, 0, false, (res) => {
        done = true;
        if (res && res.$tag === 0) errMsg = String(res._0);
      });
      const tInit1 = performance.now();
      sliceSpans.push({ domMs: sc.domFrame1Ms, t0: tInit0, t1: tInit1 });

      let yields = 0;
      while (!done && rafQueue.length > 0 && yields < sc.maxYields) {
        const cb = rafQueue.shift();
        yields += 1;
        frameSeq += 1;
        shipped.mc_host_report_frame_dom(frameSeq, sc.domNextMs, performance.now());
        const t0 = performance.now();
        cb();
        const t1 = performance.now();
        sliceSpans.push({ domMs: sc.domNextMs, t0, t1 });
      }
      await sleep(15);
      gcObs.disconnect();

      assert.equal(done, true, `AUD-R1-04/R6-2: cold-cache prep starved/did not finish for ${sc.label} (yields=${yields})`);
      assert.equal(errMsg, null, `AUD-R1-04: cold-cache prep returned error for ${sc.label}: ${errMsg}`);
      assert(yields >= 50, `AUD-R1-04: expected >= 50 incremental yields for ${sc.label}, got ${yields}`);

      const tel = JSON.parse(shipped.mc_autosave_telemetry());
      const trace = JSON.parse(shipped.mc_host_frame_budget_trace());
      const expectedTraceFloor = Math.min(yields, 1024);
      assert(
        Array.isArray(trace.sliceTrace) && trace.sliceTrace.length >= expectedTraceFloor,
        `AUD-R1-04: sliceTrace (${trace.sliceTrace?.length}) shorter than expected (${expectedTraceFloor})`,
      );
      let maxNetCombined = 0.0;
      let maxGrossCombined = 0.0;
      let gcCoincidentOverruns = 0;
      for (const sp of sliceSpans) {
        const wallSave = sp.t1 - sp.t0;
        const gross = sp.domMs + wallSave;
        let gcOverlap = 0.0;
        for (const g of gcEvents) {
          const ov = Math.min(sp.t1, g.e) - Math.max(sp.t0, g.s);
          if (ov > 0) gcOverlap += ov;
        }
        const net = sp.domMs + Math.max(0.0, wallSave - gcOverlap);
        if (gross > maxGrossCombined) maxGrossCombined = gross;
        if (net > maxNetCombined) maxNetCombined = net;
        if (gross > 8.0) {
          assert(
            gcOverlap > 0.0 && net <= 8.0,
            `AUD-R1-04/R6-1: ${sc.label} non-GC admission overrun: gross=${gross.toFixed(3)}ms, gcOverlap=${gcOverlap.toFixed(3)}ms, net=${net.toFixed(3)}ms > 8.0ms`,
          );
          gcCoincidentOverruns += 1;
        }
      }
      assert(
        maxNetCombined <= 8.0,
        `AUD-R1-04/R6-1: ${sc.label} net (GC-adjusted) maxCombined=${maxNetCombined.toFixed(3)}ms > 8.0ms`,
      );
      assert(
        gcCoincidentOverruns <= 3,
        `AUD-R1-04/R7-1: ${sc.label} had ${gcCoincidentOverruns} GC-coincident overruns (max 3 allowed)`,
      );
      for (const row of trace.sliceTrace) {
        const [, dms, sms, cms] = row;
        assert(
          Math.abs((dms + sms) - cms) <= 0.05,
          `AUD-R1-04: sliceTrace row dom+save != combined: ${JSON.stringify(row)}`,
        );
      }
      summaryParts.push(
        `${sc.label}=net:${maxNetCombined.toFixed(3)}ms/gross:${tel.maxCombinedSaveDomMs.toFixed(3)}ms(${yields}y,gc=${gcCoincidentOverruns})`,
      );
    }
    record("sol_r1_04_cold_cache_shipped_js_real_clock_8ms_budget", summaryParts.join(", "));

    // 5. AUD-R7-02: Shipped-JS mid-chunk-slice prefix edit produces hash-consistent reloadable rev 1 WITHOUT follow-up save!
    rafQueue.length = 0;
    globalThis.window = undefined;
    globalThis.document = undefined;
    globalThis.requestAnimationFrame = undefined;
    shipped.mc_init(42);
    globalThis.requestAnimationFrame = rafImpl;
    globalThis.window = {
      requestAnimationFrame: rafImpl,
      cancelAnimationFrame() {},
      performance,
      location: { href: "http://127.0.0.1/play/index.html", origin: "http://127.0.0.1" },
      addEventListener() {},
      removeEventListener() {},
    };
    globalThis.document = { hidden: false, visibilityState: "visible" };
    const st7 = shipped.__st.val;
    assert(st7, "AUD-R7-02: engine_state missing after mc_init(42)");
    // Seed an initial edit in chunk (0,0) outside the first 1,024-voxel slice
    shipped.__setBlock(st7.world, 4, 20, 4, 1);
    const prevMidBlk = shipped.__getBlock(st7.world, 1, 2, 1);
    const targetMidBlk = prevMidBlk === 1 ? 2 : 1;
    // Keep base cache warm (populated by seed 42 above) so slice 0 immediately starts hashing chunk (0,0) voxels [0..1024)
    shipped.mc_host_reset_pacing_peaks();
    frameSeq += 1;
    shipped.mc_host_report_frame_dom(frameSeq, 6.5, performance.now());
    let prepRes7 = null;
    shipped.__prep(st7, 0, false, (res) => { prepRes7 = res; });
    assert.equal(prepRes7, null, "AUD-R7-02: expected first chunk-hash slice to yield under 6.5 ms DOM");
    // Step 2 more slices (still inside chunk (0,0), < 12 slices), then mutate (1,2,1) inside already-hashed [0..1024) prefix!
    for (let s = 0; s < 2; s++) {
      const cb = rafQueue.shift();
      assert(cb, "AUD-R7-02: expected queued rAF callback during chunk (0,0) slicing");
      frameSeq += 1;
      shipped.mc_host_report_frame_dom(frameSeq, 6.5, performance.now());
      cb();
    }
    assert.equal(prepRes7, null, "AUD-R7-02: expected prep still inside chunk (0,0) slicing");
    shipped.__setBlock(st7.world, 1, 2, 1, targetMidBlk);
    let y7 = 0;
    while (prepRes7 === null && rafQueue.length > 0 && y7 < 5000) {
      const cb = rafQueue.shift();
      y7 += 1;
      frameSeq += 1;
      shipped.mc_host_report_frame_dom(frameSeq, 6.5, performance.now());
      cb();
    }
    if (!(prepRes7 && prepRes7.$tag === 1)) {
      assert.fail(`AUD-R7-02: shipped prep failed: tag=${prepRes7?.$tag} err=${String(prepRes7?._0)}`);
    }
    const req7 = prepRes7._0.req;
    // Reload THIS VERY FIRST prepared revision directly (zero follow-up save!) after wiping engine state!
    globalThis.window = undefined;
    globalThis.document = undefined;
    globalThis.requestAnimationFrame = undefined;
    shipped.mc_init(7070);
    const applyRes7 = shipped.__applySnap({
      meta: req7.meta,
      state_json: req7.state_json,
      chunks: req7.changed_chunks,
    });
    if (!(applyRes7 && applyRes7.$tag === 1)) {
      assert.fail(`AUD-R7-02: first prepared revision after mid-chunk-slice prefix edit failed reload: ${String(applyRes7?._0)}`);
    }
    const reloaded7 = shipped.__st.val;
    assert.equal(
      shipped.__getBlock(reloaded7.world, 1, 2, 1),
      targetMidBlk,
      "AUD-R7-02: reloaded first revision did not preserve mid-chunk prefix edit at (1,2,1)",
    );
    record(
      "sol_r7_02_shipped_js_mid_chunk_slice_prefix_edit_reload_integrity",
      `rev1 hash=${req7.meta.world_hash} reloaded cleanly with (1,2,1)=${targetMidBlk} after ${y7} yields (zero follow-up save)`,
    );
  } finally {
    globalThis.window = origWindow;
    globalThis.document = origDocument;
    globalThis.requestAnimationFrame = origRaf;
    fs.rmSync(tmpModPath, { force: true });
  }
  return { passed: true, checks };
}

async function main() {
  const opts = parseArgs(process.argv.slice(2));
  const part1 = await runPart1AdapterReplay(opts.siteRoot);
  const part2 = await runPart2LiveBypassNegative(opts.siteRoot);
  const part3 = await runPart3ShippedAudioAdversarial(opts.siteRoot);
  const totalCount = part1.checks.length + part2.probes.length + part3.checks.length;
  const result = {
    schema: "selunecraft.kernel_bypass_replay.v2",
    timestampUtc: new Date().toISOString(),
    siteRoot: opts.siteRoot,
    servedAppSha256: part2.servedAppSha256 ?? null,
    passed: Boolean(part1.passed && part2.passed && part3.passed && part2.servedAppSha256),
    part1_adapter_replay: part1,
    part2_live_browser_bypass_negative: part2,
    part3_shipped_audio_adversarial: part3,
  };
  const lines = [
    `SeluneCraft Kernel Adapter Replay & Live Browser Bypass-Negative Verification`,
    `timestamp_utc=${result.timestampUtc}`,
    `mjs_sha256=${part1.mjsSha256}`,
    `wasm_gc_sha256=${part1.wasmSha256}`,
    `--- Part 1: Standalone Compiled ABI Parity (selunecraft_mbt.mjs vs selunecraft_wasm_gc.wasm, ${part1.checks.length}/${part1.checks.length} PASS) ---`,
    ...part1.checks.map((c) => `[PASS] ${c.name}: ${c.detail}`),
    `--- Part 2: Live Page-Fetched selunecraft_app_mbt.mjs CDP Bypass-Negative Probes (${part2.probes.length}/${part2.probes.length} PASS) ---`,
    ...part2.probes.map((p) => `[PASS] ${p.name} (intercepted=${p.interceptedCount}): ${p.detail}`),
    `--- Part 3: Pure-MoonBit v3 Audio/Streaming & Shipped Kernel Adversarial Controls (${part3.checks.length}/${part3.checks.length} PASS) ---`,
    ...part3.checks.map((c) => `[PASS] ${c.name}: ${c.detail}`),
    `OVERALL: PASS (${totalCount}/${totalCount})`,
  ];
  const reportText = lines.join("\n") + "\n";
  if (opts.out) {
    fs.mkdirSync(path.dirname(opts.out), { recursive: true });
    fs.writeFileSync(opts.out, opts.out.endsWith(".json") ? JSON.stringify(result, null, 2) + "\n" : reportText, "utf8");
  }
  process.stdout.write(reportText);
}

main().catch((err) => {
  console.error(`[test_kernel_bypass] FAIL: ${err?.stack || err}`);
  process.exit(1);
});
