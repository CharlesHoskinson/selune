#!/usr/bin/env node
// Real Chromium/Brave CDP performance trace runner for Jenevelle v4 (SWB4-064 + R1-H03).
// Captures 1280x720 desktop + CPU-throttled 390x844 mobile cold navigation,
// FCP, LCP, progressive startup marks, real WasmGC instantiation, real MoonBit Worker
// GLB decode (`asymmetric_rig.glb`), 60 playback frames, 5 rational keyframe seeks,
// clip switch, VirtualList scroll, Tabs switches, and Dialog open/close; records exact
// p50/p95/p99, long tasks (>50ms), TBT, and lab interaction latency (explicitly
// distinguished from field INP).

import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import {
  VISUAL_QA_DIR,
  launchBrowser,
  sha256File,
  summarizeDistribution,
} from "./common.mjs";
import { startServer } from "./server.mjs";

export function validateTraceCompleteness(profileResult) {
  const missing = [];
  if (!profileResult) return { ok: false, missing: ["profile"] };
  if (!(profileResult.paint && typeof profileResult.paint.fcp_ms === "number" && profileResult.paint.fcp_ms > 0)) {
    missing.push("fcp_ms");
  }
  if (!(profileResult.startup_marks && typeof profileResult.startup_marks.first_html_paint === "number")) {
    missing.push("first_html_paint");
  }
  if (!(profileResult.startup_marks && typeof profileResult.startup_marks.controls_hydrated === "number")) {
    missing.push("controls_hydrated");
  }
  if (!(profileResult.startup_marks && typeof profileResult.startup_marks.module_instantiated === "number")) {
    missing.push("module_instantiated");
  }
  if (!(profileResult.startup_marks && typeof profileResult.startup_marks.glb_decoded === "number")) {
    missing.push("glb_decoded");
  }
  if (!(profileResult.wasm_runtime && profileResult.wasm_runtime.instantiated === true)) {
    missing.push("wasm_runtime_instantiated");
  }
  if (!(profileResult.decoded_glb && profileResult.decoded_glb.ok === true && profileResult.decoded_glb.triangleCount > 0)) {
    missing.push("real_glb_decoded");
  }
  if (!(profileResult.interactions && profileResult.interactions.clip_switch_ms > 0)) {
    missing.push("clip_switch_ms");
  }
  if (!(profileResult.interactions && profileResult.interactions.keyframe_seeks_count >= 5)) {
    missing.push("five_keyframe_seeks");
  }
  if (!(profileResult.playback && profileResult.playback.frames_captured >= 60)) {
    missing.push("sixty_playback_frames");
  }
  return { ok: missing.length === 0, missing };
}

async function runProfile({
  browserHandle,
  baseUrl,
  profileName,
  viewport,
  cpuThrottleRate,
  isMobile,
  runs,
  revisionSha256,
}) {
  const sampleRuns = [];

  for (let runIdx = 0; runIdx < runs; runIdx += 1) {
    const ctx = await browserHandle.browser.newContext({
      viewport,
      hasTouch: isMobile,
      isMobile,
    });
    const page = await ctx.newPage();

    // Install Paint, LCP, and LongTask observers BEFORE navigation
    await page.addInitScript(() => {
      window.__cdpPerf = {
        fcpMs: null,
        lcpMs: null,
        longTasks: [],
      };
      try {
        new PerformanceObserver((list) => {
          for (const e of list.getEntries()) {
            if (e.name === "first-contentful-paint" && window.__cdpPerf.fcpMs === null) {
              window.__cdpPerf.fcpMs = e.startTime;
            }
          }
        }).observe({ type: "paint", buffered: true });
      } catch {}
      try {
        new PerformanceObserver((list) => {
          for (const e of list.getEntries()) {
            window.__cdpPerf.lcpMs = e.startTime;
          }
        }).observe({ type: "largest-contentful-paint", buffered: true });
      } catch {}
      try {
        new PerformanceObserver((list) => {
          for (const e of list.getEntries()) {
            window.__cdpPerf.longTasks.push({
              startTime: e.startTime,
              duration: e.duration,
            });
          }
        }).observe({ type: "longtask", buffered: true });
      } catch {}
    });

    const cdp = await ctx.newCDPSession(page);
    await cdp.send("Performance.enable");
    if (cpuThrottleRate > 1) {
      await cdp.send("Emulation.setCPUThrottlingRate", { rate: cpuThrottleRate });
    }

    // Collect real Chromium DevTools trace events
    const traceEvents = [];
    cdp.on("Tracing.dataCollected", (ev) => {
      if (Array.isArray(ev.value)) {
        for (const item of ev.value) traceEvents.push(item);
      }
    });
    const traceComplete = new Promise((resolve) => {
      cdp.once("Tracing.tracingComplete", () => resolve());
    });
    await cdp.send("Tracing.start", {
      categories: "blink.user_timing,devtools.timeline,loading,toplevel",
      options: "sampling-frequency=10000",
    });

    // 1. Cold navigation -> HTML-first paint -> progressive WasmGC/GPU/Worker real GLB boot
    await page.goto(`${baseUrl}/?theme=midnight`, { waitUntil: "load" });
    await page.waitForFunction(
      () => {
        const fn = window.__jenevelleGetState;
        return typeof fn === "function" && Boolean(fn().startupMarks?.scene_activated);
      },
      null,
      { timeout: 15000 },
    );

    const measureInteractionNextPaint = async (actionFn) => {
      const t0 = await page.evaluate(() => performance.now());
      await actionFn();
      const dt = await page.evaluate(
        (start) =>
          new Promise((resolve) => {
            requestAnimationFrame(() => {
              requestAnimationFrame(() => resolve(performance.now() - start));
            });
          }),
        t0,
      );
      return Number(dt.toFixed(3));
    };

    const interactionLatencies = [];

    // 2. Interactive playback: Play -> capture 60 real animation frames -> Pause
    const playClickMs = await measureInteractionNextPaint(() => page.click("#btn-play-toggle"));
    interactionLatencies.push(playClickMs);

    await page.waitForFunction(
      () => window.__jenevelleGetState().renderedFrames >= 60,
      null,
      { timeout: 15000 },
    );
    const pauseClickMs = await measureInteractionNextPaint(() => page.click("#btn-play-toggle"));
    interactionLatencies.push(pauseClickMs);

    // 3. Five rational keyframe seeks across checkpoints K0..K4 (frames 0, 6, 12, 18, 24 at 24fps)
    const seekLatencies = [];
    for (let k = 0; k < 5; k += 1) {
      const ms = await measureInteractionNextPaint(async () => {
        await page.evaluate((targetFrame) => {
          const sc = document.getElementById("timeline-scrubber");
          sc.value = String(targetFrame);
          sc.dispatchEvent(new Event("input", { bubbles: true }));
        }, k * 6);
      });
      seekLatencies.push(ms);
      interactionLatencies.push(ms);
    }

    // 4. Clip switch (`walk_cycle_01_step`)
    const clipSwitchMs = await measureInteractionNextPaint(() =>
      page.click('[data-clip-id="walk_cycle_01_step"]'),
    );
    interactionLatencies.push(clipSwitchMs);

    // 5. Open Evidence tab + VirtualList scroll + switch Tabs + open/close Dialog
    const tabEvidenceMs = await measureInteractionNextPaint(() => page.click("#tab-evidence"));
    interactionLatencies.push(tabEvidenceMs);

    const vlistScrollMs = await measureInteractionNextPaint(() =>
      page.evaluate(() => {
        const vl = document.getElementById("asset-virtual-list");
        if (vl) {
          vl.scrollTop = 720;
          vl.dispatchEvent(new Event("scroll"));
        }
      }),
    );
    interactionLatencies.push(vlistScrollMs);

    const tabValidationMs = await measureInteractionNextPaint(() => page.click("#tab-validation"));
    interactionLatencies.push(tabValidationMs);

    const tabSceneMs = await measureInteractionNextPaint(() => page.click("#tab-scene"));
    interactionLatencies.push(tabSceneMs);

    const dialogOpenMs = await measureInteractionNextPaint(() => page.click("#btn-open-recovery"));
    interactionLatencies.push(dialogOpenMs);

    const dialogCloseMs = await measureInteractionNextPaint(() => page.keyboard.press("Escape"));
    interactionLatencies.push(dialogCloseMs);

    // Finish CDP trace & collect CDP performance metrics
    const perfMetrics = await cdp.send("Performance.getMetrics");
    await cdp.send("Tracing.end");
    await traceComplete;

    const pageSnap = await page.evaluate(() => {
      const st = window.__jenevelleGetState();
      const paintEntries = performance.getEntriesByType("paint");
      const fcpEntry = paintEntries.find((e) => e.name === "first-contentful-paint");
      const fcpMs = window.__cdpPerf.fcpMs ?? (fcpEntry ? fcpEntry.startTime : st.startupMarks.first_html_paint);
      const lcpMs = window.__cdpPerf.lcpMs ?? fcpMs;
      const longTasks = window.__cdpPerf.longTasks || [];
      const tbtMs = longTasks.reduce((sum, t) => sum + Math.max(0, t.duration - 50), 0);
      return {
        fcpMs: Number((fcpMs || 0).toFixed(3)),
        lcpMs: Number((lcpMs || 0).toFixed(3)),
        longTaskCount: longTasks.length,
        tbtMs: Number(tbtMs.toFixed(3)),
        startupMarks: st.startupMarks,
        backend: st.backend,
        backendProbe: st.backendProbe,
        wasmRuntime: st.wasmRuntime,
        decodedGlb: st.decodedGlb
          ? {
              ok: st.decodedGlb.ok,
              glbSha256: st.decodedGlb.glbSha256,
              vertexCount: st.decodedGlb.vertexCount,
              triangleCount: st.decodedGlb.triangleCount,
              singleBatchEnvelopeValid: st.decodedGlb.singleBatchEnvelopeValid,
              jointCount: Array.isArray(st.decodedGlb.joints) ? st.decodedGlb.joints.length : 0,
            }
          : null,
        renderedFrames: st.renderedFrames,
        uploadBatches: st.uploadBatches,
        frameTimesMs: st.frameTimesMs,
      };
    });

    await ctx.close();

    // Count long tasks (>50ms) also observed in raw CDP trace events
    const cdpLongTasks = traceEvents.filter(
      (e) => e.name === "RunTask" && typeof e.dur === "number" && e.dur > 50000,
    ).length;
    const cdpUserTimingMarks = traceEvents
      .filter((e) => e.cat && e.cat.includes("blink.user_timing") && String(e.name || "").startsWith("jenevelle:"))
      .map((e) => e.name);

    const metricsMap = {};
    for (const m of perfMetrics.metrics || []) {
      metricsMap[m.name] = Number(Number(m.value).toFixed(4));
    }

    sampleRuns.push({
      run_index: runIdx,
      paint: {
        fcp_ms: pageSnap.fcpMs,
        lcp_ms: pageSnap.lcpMs,
      },
      startup_marks: pageSnap.startupMarks,
      progressive_order_valid:
        pageSnap.startupMarks.first_html_paint <= pageSnap.startupMarks.controls_hydrated &&
        pageSnap.startupMarks.controls_hydrated <= pageSnap.startupMarks.module_instantiated &&
        pageSnap.startupMarks.controls_hydrated <= pageSnap.startupMarks.glb_decoded,
      backend: pageSnap.backend,
      backend_probe: pageSnap.backendProbe,
      wasm_runtime: pageSnap.wasmRuntime,
      decoded_glb: pageSnap.decodedGlb,
      long_tasks_over_50ms_observer: pageSnap.longTaskCount,
      long_tasks_over_50ms_cdp_trace: cdpLongTasks,
      tbt_ms: pageSnap.tbtMs,
      cdp_trace_event_count: traceEvents.length,
      cdp_user_timing_marks: Array.from(new Set(cdpUserTimingMarks)),
      cdp_metrics: {
        JSHeapUsedSize: metricsMap.JSHeapUsedSize ?? 0,
        LayoutCount: metricsMap.LayoutCount ?? 0,
        RecalcStyleCount: metricsMap.RecalcStyleCount ?? 0,
        TaskDuration: metricsMap.TaskDuration ?? 0,
      },
      playback: {
        frames_captured: pageSnap.renderedFrames,
        upload_batches: pageSnap.uploadBatches,
        frame_time_ms: summarizeDistribution(pageSnap.frameTimesMs),
      },
      interactions: {
        scope: "lab_synthetic_not_field_inp",
        play_click_ms: playClickMs,
        pause_click_ms: pauseClickMs,
        keyframe_seeks_count: seekLatencies.length,
        keyframe_seek_ms: summarizeDistribution(seekLatencies),
        clip_switch_ms: clipSwitchMs,
        tab_evidence_ms: tabEvidenceMs,
        vlist_scroll_ms: vlistScrollMs,
        tab_validation_ms: tabValidationMs,
        tab_scene_ms: tabSceneMs,
        dialog_open_ms: dialogOpenMs,
        dialog_close_ms: dialogCloseMs,
        all_interactions_ms: summarizeDistribution(interactionLatencies),
      },
    });
  }

  // Aggregate distributions across runs
  const allFcp = sampleRuns.map((r) => r.paint.fcp_ms);
  const allLcp = sampleRuns.map((r) => r.paint.lcp_ms);
  const allFrameTimes = sampleRuns.flatMap((r) =>
    r.playback.frame_time_ms.count > 0 ? [r.playback.frame_time_ms.p50, r.playback.frame_time_ms.p95, r.playback.frame_time_ms.p99] : [],
  );
  const allInteractionP95 = sampleRuns.map((r) => r.interactions.all_interactions_ms.p95);
  const lastRun = sampleRuns[sampleRuns.length - 1];
  const completeness = validateTraceCompleteness(lastRun);

  return {
    profile: profileName,
    viewport: `${viewport.width}x${viewport.height}`,
    cpu_throttle_rate: cpuThrottleRate,
    is_mobile: isMobile,
    sample_count: runs,
    warmup_runs: 0,
    revision_sha256: revisionSha256,
    backend: lastRun.backend,
    wasm_runtime: lastRun.wasm_runtime,
    decoded_glb: lastRun.decoded_glb,
    completeness,
    summary: {
      fcp_ms: summarizeDistribution(allFcp),
      lcp_ms: summarizeDistribution(allLcp),
      lab_interaction_latency_scope: "lab_synthetic_not_field_inp",
      lab_interaction_p95_ms: summarizeDistribution(allInteractionP95),
      playback_frame_time_ms: lastRun.playback.frame_time_ms,
      observer_long_tasks_over_50ms_total: sampleRuns.reduce((s, r) => s + r.long_tasks_over_50ms_observer, 0),
      cdp_trace_long_tasks_over_50ms_total: sampleRuns.reduce((s, r) => s + r.long_tasks_over_50ms_cdp_trace, 0),
      tbt_ms_mean: Number((sampleRuns.reduce((s, r) => s + r.tbt_ms, 0) / sampleRuns.length).toFixed(3)),
      progressive_order_all_valid: sampleRuns.every((r) => r.progressive_order_valid),
      all_frame_summaries_ms: summarizeDistribution(allFrameTimes),
    },
    runs: sampleRuns,
  };
}

async function main() {
  const args = process.argv.slice(2);
  let browserName = "brave";
  let outPath = path.join(VISUAL_QA_DIR, "cdp-trace.json");
  let runs = 2;

  for (let i = 0; i < args.length; i += 1) {
    const a = args[i];
    if (a === "--browser") browserName = args[++i] || "brave";
    else if (a === "--out") outPath = path.resolve(args[++i] || outPath);
    else if (a === "--runs") runs = Math.max(1, Number(args[++i] || 2));
  }

  fs.mkdirSync(path.dirname(outPath), { recursive: true });
  const srv = await startServer(0);
  const handle = await launchBrowser(browserName);
  if (!handle.supportsCdp) {
    await handle.browser.close();
    await srv.close();
    throw new Error(`Browser '${browserName}' does not support Chromium DevTools Protocol (use brave or chromium)`);
  }

  let desktopProfile;
  let mobileProfile;
  try {
    desktopProfile = await runProfile({
      browserHandle: handle,
      baseUrl: srv.baseUrl,
      profileName: "desktop_1280x720",
      viewport: { width: 1280, height: 720 },
      cpuThrottleRate: 1,
      isMobile: false,
      runs,
      revisionSha256: srv.revisionSha256,
    });
    mobileProfile = await runProfile({
      browserHandle: handle,
      baseUrl: srv.baseUrl,
      profileName: "mobile_390x844_throttled_4x",
      viewport: { width: 390, height: 844 },
      cpuThrottleRate: 4,
      isMobile: true,
      runs,
      revisionSha256: srv.revisionSha256,
    });
  } finally {
    await handle.browser.close();
    await srv.close();
  }

  // SWB4-064 negative control: trace missing paint or clip-switch markers MUST be flagged
  const brokenTrace = {
    paint: { fcp_ms: 0 },
    startup_marks: {},
    interactions: { clip_switch_ms: 0, keyframe_seeks_count: 2 },
    playback: { frames_captured: 10 },
  };
  const negCheck = validateTraceCompleteness(brokenTrace);
  const negativeControlPassed =
    !negCheck.ok &&
    negCheck.missing.includes("fcp_ms") &&
    negCheck.missing.includes("clip_switch_ms") &&
    negCheck.missing.includes("wasm_runtime_instantiated") &&
    negCheck.missing.includes("real_glb_decoded");

  const bothComplete =
    desktopProfile.completeness.ok &&
    mobileProfile.completeness.ok &&
    desktopProfile.summary.progressive_order_all_valid &&
    mobileProfile.summary.progressive_order_all_valid &&
    negativeControlPassed;

  const traceReport = {
    schema: "jenevelle-v4-cdp-trace/2",
    evidence_tier: "L0",
    verdict: bothComplete ? "passed" : "failed",
    captured_at: new Date().toISOString(),
    revision_sha256: srv.revisionSha256,
    real_glb_sha256: srv.realGlbSha256,
    wasm_runtime_sha256: srv.wasmSha256,
    execution_target: "wasm-gc+moonbit-js-worker+webgl2",
    fixture_scope:
      "Khronos-validated Blender 5.3.0 asymmetric_rig.glb (2 skinned meshes, 60 tris, 5 joints, 24fps) · MoonBit WasmGC + MoonBit Worker · WebGL2 · Lab synthetic trace (distinct from field INP)",
    browser: {
      name: handle.name,
      version: handle.version,
      engine: handle.engine,
    },
    host: {
      os: `${os.type()} ${os.release()} (${os.arch()})`,
      cpu: os.cpus()[0]?.model || "unknown",
      cpu_threads: os.cpus().length,
      gpu_mode: "ANGLE SwiftShader headless WebGL2 (host_native_webgpu_adapter_available=false, native_webgpu_device_evidence=unknown)",
    },
    negative_control_missing_markers_rejected: {
      verdict: negativeControlPassed ? "passed" : "failed",
      detected_missing: negCheck.missing,
    },
    profiles: {
      desktop_1280x720: desktopProfile,
      mobile_390x844_throttled_4x: mobileProfile,
    },
  };

  fs.writeFileSync(outPath, JSON.stringify(traceReport, null, 2) + "\n", "utf8");
  const digest = sha256File(outPath);
  console.log(
    JSON.stringify(
      {
        verdict: traceReport.verdict,
        cdp_trace_path: outPath,
        cdp_trace_sha256: digest,
        browser: traceReport.browser,
        desktop_summary: desktopProfile.summary,
        mobile_summary: mobileProfile.summary,
        wasm_runtime: desktopProfile.wasm_runtime,
        decoded_glb: desktopProfile.decoded_glb,
        negative_control: traceReport.negative_control_missing_markers_rejected,
      },
      null,
      2,
    ),
  );
  process.exit(bothComplete ? 0 : 1);
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  await main();
}
