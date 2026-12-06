#!/usr/bin/env node
// Full multi-browser visual QA matrix runner for Jenevelle v4 (SWB4-068 + R1-H03/H04/M03).
// Executes D1..D5 at 1280x720 & 1920x1080, P1..P3 at 390x844 & 844x390 (touch),
// WEBGPU adapter/device-loss probe, plus Operate/Read/Persuade surfaces across
// Astral Midnight & Celestial Vellum on Brave 158.1.100.62, Chromium, Firefox, and WebKit.

import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { VISUAL_QA_DIR, launchBrowser, sha256File } from "./common.mjs";
import { runSingleCase } from "./run-case.mjs";
import { startServer } from "./server.mjs";

const DESKTOP_CASES = ["D1", "D2", "D3", "D4", "D5"];
const PHONE_CASES = ["P1", "P2", "P3"];
const SURFACE_CASES = ["OPERATE", "READ", "PERSUADE"];

const DESKTOP_VIEWPORTS = [
  { width: 1280, height: 720 },
  { width: 1920, height: 1080 },
];
const PHONE_VIEWPORTS = [
  { width: 390, height: 844 },
  { width: 844, height: 390 },
];

function shouldSaveScreenshot(browserName, caseId, vp, theme) {
  if (browserName === "brave") {
    if (vp.width === 1280 || vp.width === 390 || vp.width === 844) return true;
    if (vp.width === 1920 && caseId === "D2") return true;
    return false;
  }
  if (theme === "midnight" && (caseId === "D2" || caseId === "P1")) {
    if (vp.width === 1280 || vp.width === 390) return true;
  }
  if (theme === "vellum" && caseId === "D2" && vp.width === 1280) {
    return true;
  }
  return false;
}

async function main() {
  const args = process.argv.slice(2);
  let outDir = VISUAL_QA_DIR;
  let browsers = ["brave", "chromium", "firefox", "webkit"];
  let themes = ["midnight", "vellum"];

  for (let i = 0; i < args.length; i += 1) {
    const a = args[i];
    if (a === "--out") outDir = path.resolve(args[++i] || VISUAL_QA_DIR);
    else if (a === "--browsers") browsers = (args[++i] || "").split(",").filter(Boolean);
    else if (a === "--themes") themes = (args[++i] || "").split(",").filter(Boolean);
  }

  const panelsDir = path.join(outDir, "panels");
  fs.mkdirSync(panelsDir, { recursive: true });

  const srv = await startServer(0);
  const startedAt = new Date().toISOString();
  const browserSummaries = [];
  const allResults = [];
  const screenshots = [];
  let passedCount = 0;
  let failedCount = 0;
  let hostNativeWebgpuAny = false;
  let webgpuProbeVerifiedAny = false;

  try {
    for (const bName of browsers) {
      let handle = null;
      try {
        handle = await launchBrowser(bName);
      } catch (err) {
        browserSummaries.push({
          browser: bName,
          available: false,
          verdict: "tool-error",
          error: String(err.message || err),
        });
        failedCount += 1;
        continue;
      }

      let bPassed = 0;
      let bFailed = 0;
      const bBackends = new Set();
      let bNativeWebgpu = false;
      let bWebgpuProbeVerified = false;

      try {
        for (const theme of themes) {
          // Desktop D1..D5 across 1280x720 and 1920x1080
          for (const vp of DESKTOP_VIEWPORTS) {
            for (const cid of DESKTOP_CASES) {
              const savePng = shouldSaveScreenshot(bName, cid, vp, theme);
              const pngPath = savePng
                ? path.join(panelsDir, `${bName}_${cid}_${theme}_${vp.width}x${vp.height}.png`)
                : null;
              const res = await runSingleCase({
                browserHandle: handle,
                baseUrl: srv.baseUrl,
                caseId: cid,
                theme,
                viewport: vp,
                screenshotPath: pngPath,
                revisionSha256: srv.revisionSha256,
              });
              allResults.push(res);
              if (res.observations?.boot?.backend) bBackends.add(res.observations.boot.backend);
              if (res.verdict === "passed") {
                bPassed += 1;
                passedCount += 1;
              } else {
                bFailed += 1;
                failedCount += 1;
              }
              if (res.screenshot) {
                screenshots.push({
                  path: res.screenshot,
                  sha256: res.screenshot_sha256,
                  browser: bName,
                  case_id: cid,
                  theme,
                  viewport: `${vp.width}x${vp.height}`,
                });
              }
            }
          }

          // Phone P1..P3 across 390x844 and 844x390 with touch emulation
          for (const vp of PHONE_VIEWPORTS) {
            for (const cid of PHONE_CASES) {
              const savePng = shouldSaveScreenshot(bName, cid, vp, theme);
              const pngPath = savePng
                ? path.join(panelsDir, `${bName}_${cid}_${theme}_${vp.width}x${vp.height}.png`)
                : null;
              const res = await runSingleCase({
                browserHandle: handle,
                baseUrl: srv.baseUrl,
                caseId: cid,
                theme,
                viewport: vp,
                screenshotPath: pngPath,
                revisionSha256: srv.revisionSha256,
              });
              allResults.push(res);
              if (res.verdict === "passed") {
                bPassed += 1;
                passedCount += 1;
              } else {
                bFailed += 1;
                failedCount += 1;
              }
              if (res.screenshot) {
                screenshots.push({
                  path: res.screenshot,
                  sha256: res.screenshot_sha256,
                  browser: bName,
                  case_id: cid,
                  theme,
                  viewport: `${vp.width}x${vp.height}`,
                });
              }
            }
          }

          // Operate, Read, Persuade surface mode checks (1280x720)
          for (const cid of SURFACE_CASES) {
            const vp = { width: 1280, height: 720 };
            const savePng = shouldSaveScreenshot(bName, cid, vp, theme);
            const pngPath = savePng
              ? path.join(panelsDir, `${bName}_${cid}_${theme}_${vp.width}x${vp.height}.png`)
              : null;
            const res = await runSingleCase({
              browserHandle: handle,
              baseUrl: srv.baseUrl,
              caseId: cid,
              theme,
              viewport: vp,
              screenshotPath: pngPath,
              revisionSha256: srv.revisionSha256,
            });
            allResults.push(res);
            if (res.verdict === "passed") {
              bPassed += 1;
              passedCount += 1;
            } else {
              bFailed += 1;
              failedCount += 1;
            }
            if (res.screenshot) {
              screenshots.push({
                path: res.screenshot,
                sha256: res.screenshot_sha256,
                browser: bName,
                case_id: cid,
                theme,
                viewport: `${vp.width}x${vp.height}`,
              });
            }
          }
        }

        // R1-H03: Dedicated WebGPU selection + single-batch writeBuffer + device.lost -> WebGL2 fallback probe
        const webgpuRes = await runSingleCase({
          browserHandle: handle,
          baseUrl: srv.baseUrl,
          caseId: "WEBGPU",
          theme: themes[0] || "midnight",
          viewport: { width: 1280, height: 720 },
          screenshotPath: null,
          revisionSha256: srv.revisionSha256,
        });
        allResults.push(webgpuRes);
        if (webgpuRes.verdict === "passed") {
          bPassed += 1;
          passedCount += 1;
          bBackends.add("webgpu(context-lock-probe)");
          bNativeWebgpu = Boolean(webgpuRes.observations?.host_native_webgpu_adapter_available);
          bWebgpuProbeVerified = Boolean(webgpuRes.observations?.webgpu_recovery_verified_via_context_locking_probe);
          if (bNativeWebgpu) hostNativeWebgpuAny = true;
          if (bWebgpuProbeVerified) webgpuProbeVerifiedAny = true;
        } else {
          bFailed += 1;
          failedCount += 1;
        }
      } finally {
        await handle.browser.close();
      }

      browserSummaries.push({
        browser: bName,
        version: handle.version,
        engine: handle.engine,
        available: true,
        observed_backends: Array.from(bBackends),
        host_native_webgpu_adapter_available: bNativeWebgpu,
        native_webgpu_device_evidence: bNativeWebgpu ? "passed" : "unknown",
        webgpu_recovery_verified_via_context_locking_probe: bWebgpuProbeVerified,
        passed: bPassed,
        failed: bFailed,
        verdict: bFailed === 0 ? "passed" : "failed",
      });
    }
  } finally {
    await srv.close();
  }

  // SWB4-068 negative control: verify matrix audit catches an omitted phone case
  const verifyCaseCoverage = (rows) => {
    const executed = new Set(rows.map((r) => r.case_id));
    const required = [...DESKTOP_CASES, ...PHONE_CASES, "WEBGPU"];
    const missing = required.filter((c) => !executed.has(c));
    return { ok: missing.length === 0, missing };
  };
  const coveragePositive = verifyCaseCoverage(allResults);
  const coverageNegative = verifyCaseCoverage(allResults.filter((r) => r.case_id !== "P2"));
  const negativeControlOk = !coverageNegative.ok && coverageNegative.missing.includes("P2");

  const overallPassed = failedCount === 0 && coveragePositive.ok && negativeControlOk;
  const report = {
    schema: "jenevelle-v4-browser-matrix/2",
    evidence_tier: "L0",
    verdict: overallPassed ? "passed" : "failed",
    started_at: startedAt,
    completed_at: new Date().toISOString(),
    revision_sha256: srv.revisionSha256,
    real_glb_sha256: srv.realGlbSha256,
    wasm_runtime_sha256: srv.wasmSha256,
    host_native_webgpu_adapter_available: hostNativeWebgpuAny,
    native_webgpu_device_evidence: hostNativeWebgpuAny ? "passed" : "unknown",
    webgpu_recovery_verified_via_context_locking_probe: webgpuProbeVerifiedAny,
    host: {
      os: `${os.type()} ${os.release()} (${os.arch()})`,
      cpu: os.cpus()[0]?.model || "unknown",
      cpu_threads: os.cpus().length,
    },
    totals: {
      executed: allResults.length,
      passed: passedCount,
      failed: failedCount,
      screenshots_saved: screenshots.length,
    },
    coverage_audit: {
      positive_all_d1_d5_p1_p3_webgpu: coveragePositive,
      negative_omitted_p2_detected: {
        verdict: negativeControlOk ? "passed" : "failed",
        detected_missing: coverageNegative.missing,
      },
    },
    browsers: browserSummaries,
    screenshots,
    failures: allResults.filter((r) => r.verdict !== "passed"),
    cases: allResults,
  };

  const outJson = path.join(outDir, "matrix-results.json");
  fs.writeFileSync(outJson, JSON.stringify(report, null, 2) + "\n", "utf8");
  const summary = {
    verdict: report.verdict,
    matrix_results_path: outJson,
    matrix_results_sha256: sha256File(outJson),
    host_native_webgpu_adapter_available: report.host_native_webgpu_adapter_available,
    native_webgpu_device_evidence: report.native_webgpu_device_evidence,
    webgpu_recovery_verified_via_context_locking_probe: report.webgpu_recovery_verified_via_context_locking_probe,
    totals: report.totals,
    browsers: browserSummaries,
    failures: report.failures.map((f) => ({
      browser: f.browser,
      case_id: f.case_id,
      theme: f.theme,
      viewport: f.viewport,
      errors: f.errors,
    })),
  };
  console.log(JSON.stringify(summary, null, 2));
  process.exit(overallPassed ? 0 : 1);
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  await main();
}
