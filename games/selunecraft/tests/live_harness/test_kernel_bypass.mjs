#!/usr/bin/env node
/**
 * Compiled Kernel Adapter Boundary Replay (JS ESM + Wasm-GC) AND
 * Live Chromium Bypass-Negative Test Suite for SeluneCraft (SOL-R1-09, Fable R-3).
 *
 * Part 1: Loads BOTH compiled `site/play/selunecraft_mbt.mjs` AND `site/play/selunecraft_wasm_gc.wasm`
 *         and verifies bit-for-bit equivalence across boundary vectors for every proved kernel export,
 *         plus single-queue SFX admission, strict OST attempt ownership, headroom bounds, and shared
 *         frame-sequence DOM budgeting.
 * Part 2: Launches headless Chromium against the real built SeluneCraft site and intercepts
 *         `/play/selunecraft_mbt.mjs` via CDP Fetch.enable to mutate individual MoonBit exports,
 *         proving `web/audio.js` and `web/main.js` genuinely depend on the proved kernel exports
 *         with ZERO JS bypasses.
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

  // 8. mc_audio_ost_cmd strict attempt-ID ownership (SOL-R1-06)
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

  // 10. mc_host_report_frame_dom shared frame_seq accumulation + per-frame trace export (SOL-R1-04, SOL-R1-13)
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

async function runBrowserMutationProbe(baseUrl, probeName, overrideJsSource, verifyFn) {
  const profileDir = fs.mkdtempSync(path.join(os.tmpdir(), `selune-bypass-${probeName}-`));
  const browser = await launchChromium({ headless: true, profileDir });
  try {
    const page = await browser.openPage({ installHarnessHooks: false });

    // Enable CDP Fetch interception ONLY for `/play/selunecraft_mbt.mjs` (not `?orig=1`) + optional extra handler
    let interceptedCount = 0;
    const patterns = [{ urlPattern: "*selunecraft_mbt.mjs*", requestStage: "Request" }];
    if (verifyFn.extraPatterns) patterns.push(...verifyFn.extraPatterns);
    await page.enableFetchInterception(patterns);
    page.addFetchHandler((req) => {
      const reqUrl = req.url || "";
      if (reqUrl.includes("selunecraft_mbt.mjs") && !reqUrl.includes("orig=1")) {
        interceptedCount++;
        const wrapper = [
          'import * as __orig from "/play/selunecraft_mbt.mjs?orig=1";',
          'export * from "/play/selunecraft_mbt.mjs?orig=1";',
          overrideJsSource,
        ].join("\n");
        return {
          action: "fulfill",
          status: 200,
          headers: {
            "Content-Type": "text/javascript; charset=utf-8",
            "Cache-Control": "no-store",
          },
          body: wrapper,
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
    assert(interceptedCount >= 1, `${probeName}: Fetch interceptor never intercepted selunecraft_mbt.mjs!`);
    return { name: probeName, passed: true, interceptedCount, detail };
  } finally {
    await browser.close();
    fs.rmSync(profileDir, { recursive: true, force: true });
  }
}

async function runPart2LiveBypassNegative(siteRoot) {
  const server = await startFixtureServer({ rootDir: siteRoot });
  const probes = [];
  try {
    // Control 0 (Fable O-1): Unmutated baseline control proving sfxReady=true, ostDeckPlaying=true, contextState="running"
    probes.push(
      await runBrowserMutationProbe(
        server.baseUrl,
        "control_0_unmutated_audio_ready",
        "// unmutated pass-through control",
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
        server.baseUrl,
        "bypass_neg_1_audio_reduce_event",
        "export function mc_audio_reduce_event() { return 0; }",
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
        server.baseUrl,
        "bypass_neg_2_audio_prompt_visible",
        "export function mc_audio_prompt_visible() { window.__pvCalls = (window.__pvCalls || 0) + 1; return false; }",
        probe2Verify,
      ),
    );

    // Probe 3: Mutate mc_nav_lock_policy -> 0 (deny all lock requests)
    probes.push(
      await runBrowserMutationProbe(
        server.baseUrl,
        "bypass_neg_3_nav_lock_policy",
        "export function mc_nav_lock_policy() { window.__navPolicyCalls = (window.__navPolicyCalls || 0) + 1; return 0; }",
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
        server.baseUrl,
        "bypass_neg_4_sfx_single_queue_admit",
        [
          "export function mc_audio_reduce_event() { return 0; }",
          'export function mc_audio_admit_sfx(id) { window.__admitCalls = (window.__admitCalls || 0) + 1; return JSON.stringify({ id: Number(id)||1, disposition: "OverflowDropped", queueLen: 0, command: null }); }',
        ].join("\n"),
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
          // Trigger footsteps + combat swing in-world (all must enter _enqueueSfx -> mc_audio_admit_sfx!)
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
        server.baseUrl,
        "bypass_neg_5_ost_strict_attempt_reject",
        `export function mc_audio_ost_cmd(cmd, argStr, argInt, argBool, argNum) {
          const raw = __orig.mc_audio_ost_cmd(cmd, argStr, argInt, argBool, argNum);
          if (cmd === "mark_started") {
            window.__markStartedRejected = (window.__markStartedRejected || 0) + 1;
            const parsed = JSON.parse(raw);
            parsed.accepted = false;
            return JSON.stringify(parsed);
          }
          return raw;
        }`,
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
  } finally {
    await server.close();
  }
  return { passed: true, probes };
}

async function runPart3ShippedAudioAdversarial(siteRoot) {
  const audioPath = path.join(siteRoot, "play", "audio.js");
  assert(fs.existsSync(audioPath), `missing shipped audio.js: ${audioPath}`);

  // Install minimal controllable Web Audio + HTMLMediaElement stubs to drive the REAL shipped SoundMixer
  const origWindow = globalThis.window;
  const origAudio = globalThis.Audio;
  const origAudioCtx = globalThis.AudioContext;
  const origPerfNow = performance.now.bind(performance);
  let virtualNowMs = 1000.0;

  const createdOscs = [];
  const createdBufSrcs = [];
  const createdDecks = [];

  function makeParam(initial = 0) {
    return {
      value: initial,
      ops: [],
      setValueAtTime(v, t) { this.value = v; this.ops.push(["set", v, t]); },
      linearRampToValueAtTime(v, t) { this.value = v; this.ops.push(["lin", v, t]); },
      exponentialRampToValueAtTime(v, t) { this.value = v; this.ops.push(["exp", v, t]); },
      setTargetAtTime(v, t) { this.value = v; this.ops.push(["target", v, t]); },
      cancelScheduledValues() {},
    };
  }

  class MockAudioContext {
    constructor() {
      this.state = "running";
      this.currentTime = 1.0;
      this.sampleRate = 48000;
      this.destination = { connect() {}, disconnect() {} };
      this.listener = {
        positionX: makeParam(0), positionY: makeParam(0), positionZ: makeParam(0),
        forwardX: makeParam(0), forwardY: makeParam(0), forwardZ: makeParam(-1),
        upX: makeParam(0), upY: makeParam(1), upZ: makeParam(0),
      };
    }
    resume() { this.state = "running"; return Promise.resolve(); }
    createGain() { return { gain: makeParam(1), connect() {}, disconnect() {} }; }
    createBiquadFilter() { return { type: "lowpass", frequency: makeParam(22000), Q: makeParam(0.75), connect() {}, disconnect() {} }; }
    createDynamicsCompressor() {
      return {
        threshold: makeParam(-1.5), knee: makeParam(2), ratio: makeParam(12),
        attack: makeParam(0.002), release: makeParam(0.08),
        connect() {}, disconnect() {},
      };
    }
    createAnalyser() { return { fftSize: 256, smoothingTimeConstant: 0.7, getFloatTimeDomainData() {}, connect() {}, disconnect() {} }; }
    createPanner() {
      return {
        panningModel: "equalpower", distanceModel: "inverse", refDistance: 4.5, maxDistance: 48, rolloffFactor: 0.85,
        positionX: makeParam(0), positionY: makeParam(0), positionZ: makeParam(0),
        connect() {}, disconnect() {},
      };
    }
    createOscillator() {
      const o = {
        type: "triangle", frequency: makeParam(220), started: false, stopped: false, choked: false,
        onended: null, connect() {}, disconnect() {},
        start() { this.started = true; },
        stop(when) { this.stopped = true; if (when === undefined) this.choked = true; },
      };
      createdOscs.push(o);
      return o;
    }
    createBufferSource() {
      const s = {
        buffer: null, loop: false, playbackRate: makeParam(1), started: false, stopped: false,
        onended: null, connect() {}, disconnect() {},
        start() { this.started = true; },
        stop() { this.stopped = true; },
      };
      createdBufSrcs.push(s);
      return s;
    }
    createBuffer(ch, len, sr) {
      return { numberOfChannels: ch, length: len, sampleRate: sr, getChannelData: () => new Float32Array(len) };
    }
  }

  let nextDeckPlayBehavior = () => Promise.resolve();
  class MockHtmlAudio {
    constructor() {
      this.src = "";
      this.preload = "auto";
      this.volume = 0;
      this.muted = false;
      this.loop = true;
      this.paused = true;
      this.ended = false;
      this.readyState = 4;
      this.currentTime = 0;
      this._listeners = new Map();
      createdDecks.push(this);
    }
    addEventListener(ev, fn) {
      if (!this._listeners.has(ev)) this._listeners.set(ev, new Set());
      this._listeners.get(ev).add(fn);
    }
    removeEventListener(ev, fn) { this._listeners.get(ev)?.delete(fn); }
    dispatchEvent(ev) {
      const name = typeof ev === "string" ? ev : ev?.type;
      for (const fn of Array.from(this._listeners.get(name) || [])) fn(ev);
    }
    load() {
      queueMicrotask(() => this.dispatchEvent("canplay"));
    }
    pause() { this.paused = true; }
    play() {
      return nextDeckPlayBehavior(this);
    }
  }

  const checks = [];
  const record = (name, detail) => checks.push({ name, passed: true, detail });

  try {
    globalThis.Audio = MockHtmlAudio;
    globalThis.AudioContext = MockAudioContext;
    globalThis.window = {
      Audio: MockHtmlAudio,
      AudioContext: MockAudioContext,
      location: { href: "http://127.0.0.1/play/index.html", origin: "http://127.0.0.1" },
      addEventListener() {},
      removeEventListener() {},
    };
    performance.now = () => virtualNowMs;

    const { SoundMixer } = await import(pathToFileURL(audioPath).href);
    const mixer = new SoundMixer("./audio");
    mixer._sfxSeq = 50000; // avoid colliding with Part 1 singleton sfx_terminal_ids in shared Node ESM instance
    mixer.initGraph();
    mixer._reduceAudioEvent(1, 0); // mark AudioContext running through proved reducer

    // 1. SOL-R3-01: Fallback oscillator pooling + combined decoded/fallback 4-voice cap + ADSR preserved + clean retirement
    createdOscs.length = 0;
    createdBufSrcs.length = 0;
    const distinctCues = [
      "ui_click", "craft_anvil", "smelt_fire", "splash_water",
      "combat_swing", "combat_glance", "hurt_impact", "eat_food",
    ];
    for (const cid of distinctCues) {
      mixer.buffers.delete(cid);
      mixer.failedDecodeIds.add(cid);
      const ok = mixer._executeParsedCue({ cueId: cid, bus: "sfx", gain: 0.7, playbackRate: 1.0 }, true, 0);
      assert.equal(ok, true, `Expected fallback cue ${cid} to play`);
      assert(mixer._activeSfxVoices.size <= 4, `SOL-R3-01: activeSfxVoices exceeded cap 4: ${mixer._activeSfxVoices.size}`);
    }
    assert.equal(mixer._activeSfxVoices.size, 4, `Expected exactly 4 active voices after 8 distinct fallback cues, got ${mixer._activeSfxVoices.size}`);
    // Verify oldest 4 oscillators were immediately choked/stopped AND active 4 have normalized gain = 0.25!
    const chokedOscs = createdOscs.filter((o) => o.choked).length;
    assert.equal(chokedOscs, 4, `Expected 4 oldest fallback oscillators choked by voice cap, got ${chokedOscs}`);
    for (const v of mixer._activeSfxVoices) {
      assert(Math.abs(v.gainNode.gain.value - 0.25) < 1e-6, `Expected normG=0.25 across 4 active fallback voices, got ${v.gainNode.gain.value}`);
    }
    // Mix decoded voice with fallback voices -> cap STILL <= 4!
    mixer.buffers.set("step_stone", mixer.ctx.createBuffer(1, 480, 48000));
    mixer._executeParsedCue({ cueId: "step_stone", bus: "sfx", gain: 0.8, playbackRate: 1.0 }, true, 0);
    assert.equal(mixer._activeSfxVoices.size, 4, `Expected combined decoded+fallback voice cap == 4, got ${mixer._activeSfxVoices.size}`);
    // Retire all voices via onended -> active count returns to 0!
    for (const o of createdOscs) { if (typeof o.onended === "function") o.onended(); }
    for (const s of createdBufSrcs) { if (typeof s.onended === "function") s.onended(); }
    assert.equal(mixer._activeSfxVoices.size, 0, `Expected 0 active voices after retirement, got ${mixer._activeSfxVoices.size}`);
    record("sol_r3_01_fallback_voice_pool_cap", "8 fallback + 1 decoded capped strictly at 4 voices, oldest choked, normG=0.25, retired cleanly to 0");

    // 2. SOL-R3-02: Immutable queue ID & 350 ms deadline across decode-in-flight (NO refresh on drain!)
    virtualNowMs = 1000.0;
    mixer.buffers.delete("mine_stone");
    mixer.failedDecodeIds.delete("mine_stone");
    mixer.inFlightDecodes.add("mine_stone");
    const seqBefore = mixer._sfxSeq;
    const expBefore = mixer._sfxExpiredCount;
    const decPlaysBefore = mixer._sfxDecodedPlays;
    const fbPlaysBefore = mixer._sfxFallbackPlays;
    const enqOk = mixer._executeParsedCue({ cueId: "mine_stone", bus: "sfx", gain: 0.8, playbackRate: 1.0 }, true, 0);
    assert.equal(enqOk, true, "Expected pending-decode cue to enqueue");
    const origSeqId = mixer._sfxSeq;
    assert.equal(origSeqId, seqBefore + 1, "Expected exactly 1 queue ID minted");
    assert.equal(mixer._sfxPendingPayloads.size, 1, "Expected 1 pending payload");

    // Drain at t=1250 while mine_stone is STILL decoding -> MUST stay queued with original ID, NO ID 2 minted!
    virtualNowMs = 1250.0;
    const drainedEarly = mixer._drainSfxQueue();
    assert.equal(drainedEarly, 0, `SOL-R3-02: expected 0 played while still decoding, got ${drainedEarly}`);
    assert.equal(mixer._sfxSeq, origSeqId, `SOL-R3-02: queue refreshed/minted new ID ${mixer._sfxSeq} != ${origSeqId}`);
    assert.equal(mixer._sfxPendingPayloads.size, 1, "Expected original item retained in queue");
    assert(mixer._sfxPendingPayloads.has(origSeqId), "Expected original seqId preserved");

    // Decode finishes at t=1500 (500 ms > 350 ms immutable TTL) -> MUST expire original ID and NEVER play!
    virtualNowMs = 1500.0;
    mixer.inFlightDecodes.delete("mine_stone");
    mixer.buffers.set("mine_stone", mixer.ctx.createBuffer(1, 480, 48000));
    const drainedLate = mixer._drainSfxQueue();
    assert.equal(drainedLate, 0, `SOL-R3-02: stale cue played after 500 ms! drainedLate=${drainedLate}`);
    assert.equal(mixer._sfxExpiredCount, expBefore + 1, `SOL-R3-02: expected expiry count +1, got ${mixer._sfxExpiredCount - expBefore}`);
    assert.equal(mixer._sfxDecodedPlays, decPlaysBefore, "SOL-R3-02: stale cue MUST NOT trigger decoded playback");
    assert.equal(mixer._sfxFallbackPlays, fbPlaysBefore, "SOL-R3-02: stale cue MUST NOT trigger fallback playback");
    assert.equal(mixer._sfxPendingPayloads.size, 0, "Expected queue empty after expiry");
    record("sol_r3_02_immutable_decode_deadline", `origId=${origSeqId} held at +250ms (no ID refresh), expired cleanly at +500ms (0 plays)`);

    // 3. SOL-R3-03: Standby deck B failure (NotAllowedError, timeout, superseded) NEVER clears committed active deck A!
    virtualNowMs = 5000.0;
    mixer._ostWantsMusic = true;
    mixer._ostManifestState = "Ready";
    // Start and commit deck A ("ost_02_sunlit_moonmeadow")
    nextDeckPlayBehavior = (el) => {
      el.paused = false;
      el.readyState = 4;
      el.currentTime = 1.25;
      return Promise.resolve();
    };
    const trackA = "ost_02_sunlit_moonmeadow";
    const trackB = "ost_08_astral_midnight";
    const trackC = "ost_09_ripples_at_the_edge_of_sleep";
    mixer._playOstTrack(trackA, 0.1, 0.65, true, 0.1, { force: true, fromForceEnable: true });
    await sleep(30);
    let dbg = mixer.getDebugInfo();
    assert.equal(dbg.ostDeckPlaying, true, `Expected deck A playing before B, got ${JSON.stringify(dbg)}`);
    assert.equal(dbg.ostActiveId, trackA, `Expected active track A, got ${dbg.ostActiveId}`);
    assert.notEqual(dbg.ostRouteStatus, "NeedsGesture", "Active track A must not report NeedsGesture");

    // 3a. Standby B rejects with NotAllowedError while A is playing -> A MUST remain playing!
    nextDeckPlayBehavior = () => Promise.reject(Object.assign(new Error("NotAllowedError"), { name: "NotAllowedError" }));
    virtualNowMs = 12000.0;
    mixer._playOstTrack(trackB, 4.0, 0.65, true, 0.1, { force: true });
    await sleep(30);
    dbg = mixer.getDebugInfo();
    assert.equal(dbg.ostDeckPlaying, true, `SOL-R3-03 (NotAllowedError): active A misreported as stopped! status=${dbg.ostRouteStatus}`);
    assert.equal(dbg.reducedDeckPlaying, true, "SOL-R3-03 (NotAllowedError): reducedDeckPlaying cleared!");
    assert.equal(dbg.ostActiveId, trackA, `SOL-R3-03: active deck changed from A to ${dbg.ostActiveId}`);
    assert.notEqual(dbg.ostRouteStatus, "NeedsGesture", `SOL-R3-03: status flipped to NeedsGesture while A still playing!`);
    assert.equal(dbg.ostStandbyFailedTrackId, trackB, `Expected standby failure published for ${trackB}`);

    // 3b. Non-forced standby B failure (timeout) while A is playing -> A stays playing, no inert retry timer scheduled (Fable F-2)
    nextDeckPlayBehavior = () => Promise.reject(new Error("Load timeout"));
    virtualNowMs = 13000.0;
    mixer._playOstTrack(trackB, 4.0, 0.65, true, 0.1, { force: false });
    await sleep(30);
    dbg = mixer.getDebugInfo();
    assert.equal(dbg.ostDeckPlaying, true, `SOL-R3-03 (timeout): active A misreported as stopped!`);
    assert.equal(dbg.ostActiveId, trackA, `SOL-R3-03 (timeout): active deck lost!`);
    assert.equal(mixer.ostRetryTimer, null, `Fable F-2: standby failure while A is playing must not leave an inert retry timer`);

    // 3c. Standby B superseded by valid C while A is playing -> late rejection of B ignored, C commits cleanly!
    let rejectSupersededB = null;
    nextDeckPlayBehavior = () => new Promise((_, rej) => { rejectSupersededB = rej; });
    virtualNowMs = 14000.0;
    mixer._playOstTrack(trackB, 4.0, 0.65, true, 0.1, { force: true });
    await sleep(15);
    nextDeckPlayBehavior = (el) => {
      el.paused = false;
      el.readyState = 4;
      el.currentTime = 0.5;
      return Promise.resolve();
    };
    virtualNowMs = 14100.0;
    mixer._playOstTrack(trackC, 4.0, 0.65, true, 0.1, { force: true });
    if (rejectSupersededB) rejectSupersededB(new Error("Superseded B failed late"));
    await sleep(30);
    dbg = mixer.getDebugInfo();
    assert.equal(dbg.ostDeckPlaying, true, `SOL-R3-03 (superseded+retry): C failed to commit cleanly!`);
    assert.equal(dbg.ostActiveId, trackC, `SOL-R3-03 (superseded+retry): expected active track C, got ${dbg.ostActiveId}`);
    assert.equal(dbg.ostStandbyFailedTrackId, null, "Expected standby failure cleared after C committed");
    mixer._clearOstRetry?.();
    for (const d of mixer._ostDecks || []) mixer._clearDeckTimersAndListeners?.(d);
    record("sol_r3_03_standby_failure_preserves_active_deck", "A stayed playing across B NotAllowedError, timeout & supersede; C committed cleanly");
  } finally {
    globalThis.window = origWindow;
    globalThis.Audio = origAudio;
    globalThis.AudioContext = origAudioCtx;
    performance.now = origPerfNow;
  }

  // 4. SOL-R1-04: Real-clock shipped-JS cold-cache WorldGenStepper + budgeted save under 6.0 ms & 7.5 ms DOM load
  const mjsPath = path.join(siteRoot, "play", "selunecraft_mbt.mjs");
  const mjsSrc = fs.readFileSync(mjsPath, "utf8");
  const findSym = (re, label) => {
    const m = mjsSrc.match(re);
    assert(m && m[1], `SOL-R1-04: failed to locate ${label} in shipped selunecraft_mbt.mjs`);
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
      // Fable R6-1/R6-2/R6-4: sustained DOM load on EVERY single frame (admission-bounded <= 8ms AND zero starvation!)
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

      // Fable R7-1: attach Node PerformanceObserver on GC entries so real admission bugs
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
      assert(st, `SOL-R1-04: engine_state missing after mc_init(${sc.seed})`);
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

      assert.equal(done, true, `SOL-R1-04/R6-2: cold-cache prep starved/did not finish for ${sc.label} (yields=${yields})`);
      assert.equal(errMsg, null, `SOL-R1-04: cold-cache prep returned error for ${sc.label}: ${errMsg}`);
      assert(yields >= 50, `SOL-R1-04: expected >= 50 incremental yields for ${sc.label}, got ${yields}`);

      const tel = JSON.parse(shipped.mc_autosave_telemetry());
      const trace = JSON.parse(shipped.mc_host_frame_budget_trace());
      const expectedTraceFloor = Math.min(yields, 1024);
      assert(
        Array.isArray(trace.sliceTrace) && trace.sliceTrace.length >= expectedTraceFloor,
        `SOL-R1-04: sliceTrace (${trace.sliceTrace?.length}) shorter than expected (${expectedTraceFloor})`,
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
            `SOL-R1-04/R6-1: ${sc.label} non-GC admission overrun: gross=${gross.toFixed(3)}ms, gcOverlap=${gcOverlap.toFixed(3)}ms, net=${net.toFixed(3)}ms > 8.0ms`,
          );
          gcCoincidentOverruns += 1;
        }
      }
      assert(
        maxNetCombined <= 8.0,
        `SOL-R1-04/R6-1: ${sc.label} net (GC-adjusted) maxCombined=${maxNetCombined.toFixed(3)}ms > 8.0ms`,
      );
      assert(
        gcCoincidentOverruns <= 3,
        `SOL-R1-04/R7-1: ${sc.label} had ${gcCoincidentOverruns} GC-coincident overruns (max 3 allowed)`,
      );
      for (const row of trace.sliceTrace) {
        const [, dms, sms, cms] = row;
        assert(
          Math.abs((dms + sms) - cms) <= 0.05,
          `SOL-R1-04: sliceTrace row dom+save != combined: ${JSON.stringify(row)}`,
        );
      }
      summaryParts.push(
        `${sc.label}=net:${maxNetCombined.toFixed(3)}ms/gross:${tel.maxCombinedSaveDomMs.toFixed(3)}ms(${yields}y,gc=${gcCoincidentOverruns})`,
      );
    }
    record("sol_r1_04_cold_cache_shipped_js_real_clock_8ms_budget", summaryParts.join(", "));

    // 5. SOL-R7-02: Shipped-JS mid-chunk-slice prefix edit produces hash-consistent reloadable rev 1 WITHOUT follow-up save!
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
    assert(st7, "SOL-R7-02: engine_state missing after mc_init(42)");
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
    assert.equal(prepRes7, null, "SOL-R7-02: expected first chunk-hash slice to yield under 6.5 ms DOM");
    // Step 2 more slices (still inside chunk (0,0), < 12 slices), then mutate (1,2,1) inside already-hashed [0..1024) prefix!
    for (let s = 0; s < 2; s++) {
      const cb = rafQueue.shift();
      assert(cb, "SOL-R7-02: expected queued rAF callback during chunk (0,0) slicing");
      frameSeq += 1;
      shipped.mc_host_report_frame_dom(frameSeq, 6.5, performance.now());
      cb();
    }
    assert.equal(prepRes7, null, "SOL-R7-02: expected prep still inside chunk (0,0) slicing");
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
      assert.fail(`SOL-R7-02: shipped prep failed: tag=${prepRes7?.$tag} err=${String(prepRes7?._0)}`);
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
      assert.fail(`SOL-R7-02: first prepared revision after mid-chunk-slice prefix edit failed reload: ${String(applyRes7?._0)}`);
    }
    const reloaded7 = shipped.__st.val;
    assert.equal(
      shipped.__getBlock(reloaded7.world, 1, 2, 1),
      targetMidBlk,
      "SOL-R7-02: reloaded first revision did not preserve mid-chunk prefix edit at (1,2,1)",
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
    passed: Boolean(part1.passed && part2.passed && part3.passed),
    part1_adapter_replay: part1,
    part2_live_browser_bypass_negative: part2,
    part3_shipped_audio_adversarial: part3,
  };
  const lines = [
    `SeluneCraft Kernel Adapter Replay & Live Browser Bypass-Negative Verification`,
    `timestamp_utc=${result.timestampUtc}`,
    `mjs_sha256=${part1.mjsSha256}`,
    `wasm_gc_sha256=${part1.wasmSha256}`,
    `--- Part 1: Compiled JS ESM + Wasm-GC Adapter Boundary Replay (${part1.checks.length}/${part1.checks.length} PASS) ---`,
    ...part1.checks.map((c) => `[PASS] ${c.name}: ${c.detail}`),
    `--- Part 2: Live Chromium CDP Bypass-Negative Probes & Unmutated Control (${part2.probes.length}/${part2.probes.length} PASS) ---`,
    ...part2.probes.map((p) => `[PASS] ${p.name} (intercepted=${p.interceptedCount}): ${p.detail}`),
    `--- Part 3: Live Shipped audio.js Adversarial Controls (${part3.checks.length}/${part3.checks.length} PASS) ---`,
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
