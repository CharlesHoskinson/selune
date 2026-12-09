#!/usr/bin/env node
/**
 * Jenevelle v5 Wave 2B2 (`N08-B2`) End-to-End Local Protocol & WebKit CSP Controls
 *
 * Strictly host-agnostic (OR-05): reads BROWSERSTACK_USERNAME and
 * BROWSERSTACK_ACCESS_KEY exclusively from injected process environment.
 * Makes ZERO live BrowserStack calls (`live_sessions_started: 0`).
 *
 * Executes against:
 *   1. Read-only shared strict-CSP server (`tools/jenevelle-v5-qa/server.mjs`)
 *      wrapped with `/__jenevelle_diag_bootstrap.js`, `POST /csp-report`, and
 *      negative-control CSP fixture routes.
 *   2. Real local headless Playwright WebKit (via read-only `browser-harness.mjs`)
 *      for live strict-CSP, `tool_injected_style`, app-violation, weakened-CSP,
 *      and independent animated-pixel controls.
 *   3. Loopback 127.0.0.1 mock W3C WebDriver server verifying SPEC-R2-L02
 *      pre-screenshot Execute Script drain, `/csp-report`, guaranteed
 *      `DELETE /session/{id}` teardown on error & timeout, sequential
 *      `concurrency = 1`, redaction, and matrix completeness.
 */

import crypto from "node:crypto";
import fs from "node:fs";
import http from "node:http";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

import {
  V5_STRICT_CSP_POLICY,
  launchBrowser,
  resolvePlaywrightPath,
  sha256Buf,
} from "../jenevelle-v5-qa/browser-harness.mjs";
import { startServer } from "../jenevelle-v5-qa/server.mjs";
import {
  BOOTSTRAP_LISTENER_SOURCE,
  createRedactor,
  evaluateCspDiagnostics,
  loadCspCaptureContract,
  loadMatrixPlan,
  validateMatrixCompleteness,
} from "./launcher-seam.mjs";
import {
  REQUIRED_SEQUENTIAL_CONCURRENCY,
  loadFrozenUnitAllocationContract,
  runCloudMatrix,
  startCloudFixtureServer,
  startLoopbackMockWebDriverServer,
} from "./run-cloud-matrix.mjs";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

/**
 * Starts a local loopback strict-CSP fixture server extending `server.mjs`
 * with real browser-executable routes for local Playwright WebKit CSP positive
 * and negative controls.
 */
async function startWebKitCspTestServer() {
  const bootstrapBuf = Buffer.from(BOOTSTRAP_LISTENER_SOURCE, "utf8");
  const strictCsp = `${V5_STRICT_CSP_POLICY}; report-uri /csp-report`;
  const weakenedCsp =
    "default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self'; object-src 'none'; base-uri 'none'; frame-ancestors 'none'";

  const animScript = Buffer.from(
    `(function () {
  "use strict";
  var c = document.getElementById("jenevelle-canvas");
  var ctx = c.getContext("2d");
  ctx.fillStyle = "#101a30";
  ctx.fillRect(0, 0, c.width, c.height);
  ctx.fillStyle = "#4e84d6";
  ctx.fillRect(20, 20, 80, 80);
  var frame0 = Array.from(ctx.getImageData(40, 40, 8, 8).data);
  ctx.fillStyle = "#101a30";
  ctx.fillRect(0, 0, c.width, c.height);
  ctx.fillStyle = "#e0a030";
  ctx.fillRect(24, 24, 80, 80);
  var frame1 = Array.from(ctx.getImageData(40, 40, 8, 8).data);
  var diff = 0;
  for (var i = 0; i < frame0.length; i += 1) {
    if (frame0[i] !== frame1[i]) diff += 1;
  }
  window.__JENEVELLE_PIXEL_CHECK__ = {
    non_bg: 6400,
    frame_diff_bytes: diff,
    animation_or_skinned_change: diff > 0
  };
})();
`,
    "utf8"
  );

  const staticScript = Buffer.from(
    `(function () {
  "use strict";
  var c = document.getElementById("jenevelle-canvas");
  var ctx = c.getContext("2d");
  ctx.fillStyle = "#101a30";
  ctx.fillRect(0, 0, c.width, c.height);
  ctx.fillStyle = "#4e84d6";
  ctx.fillRect(20, 20, 80, 80);
  var frame0 = Array.from(ctx.getImageData(40, 40, 8, 8).data);
  var frame1 = Array.from(ctx.getImageData(40, 40, 8, 8).data);
  var diff = 0;
  for (var i = 0; i < frame0.length; i += 1) {
    if (frame0[i] !== frame1[i]) diff += 1;
  }
  window.__JENEVELLE_PIXEL_CHECK__ = {
    non_bg: 6400,
    frame_diff_bytes: diff,
    animation_or_skinned_change: diff > 0
  };
})();
`,
    "utf8"
  );

  const appInlineStyleScript = Buffer.from(
    `(function () {
  "use strict";
  var st = document.createElement("style");
  st.textContent = "body { background: red !important; }";
  document.head.appendChild(st);
})();
`,
    "utf8"
  );

  const makePage = (scriptUrl) =>
    Buffer.from(
      `<!DOCTYPE html>
<html lang="en" data-theme="midnight">
<head>
  <meta charset="utf-8">
  <title>Jenevelle v5 Local WebKit CSP Control</title>
  <script src="/__jenevelle_diag_bootstrap.js"></script>
  <link rel="stylesheet" href="/assets/v5/selune-v5.css">
</head>
<body>
  <canvas id="jenevelle-canvas" width="320" height="180"></canvas>
  <script src="${scriptUrl}"></script>
</body>
</html>
`,
      "utf8"
    );

  const reports = [];
  const handle = await startServer(0, {
    cspHeader: strictCsp,
    async extraRoutes(req, res, url, sendHeaders) {
      if (req.method === "GET" && url.pathname === "/__jenevelle_diag_bootstrap.js") {
        sendHeaders(200, "application/javascript; charset=utf-8", {
          "Content-Length": String(bootstrapBuf.length),
        });
        res.end(bootstrapBuf);
        return true;
      }
      if (req.method === "GET" && url.pathname === "/wk/anim.js") {
        sendHeaders(200, "application/javascript; charset=utf-8", {
          "Content-Length": String(animScript.length),
        });
        res.end(animScript);
        return true;
      }
      if (req.method === "GET" && url.pathname === "/wk/static.js") {
        sendHeaders(200, "application/javascript; charset=utf-8", {
          "Content-Length": String(staticScript.length),
        });
        res.end(staticScript);
        return true;
      }
      if (req.method === "GET" && url.pathname === "/neg/app-inline-style.js") {
        sendHeaders(200, "application/javascript; charset=utf-8", {
          "Content-Length": String(appInlineStyleScript.length),
        });
        res.end(appInlineStyleScript);
        return true;
      }
      if (req.method === "GET" && url.pathname === "/wk/clean-animated") {
        const html = makePage("/wk/anim.js");
        sendHeaders(200, "text/html; charset=utf-8", { "Content-Length": String(html.length) });
        res.end(html);
        return true;
      }
      if (req.method === "GET" && url.pathname === "/wk/clean-static") {
        const html = makePage("/wk/static.js");
        sendHeaders(200, "text/html; charset=utf-8", { "Content-Length": String(html.length) });
        res.end(html);
        return true;
      }
      if (req.method === "GET" && url.pathname === "/neg/app-inline-style") {
        const html = makePage("/neg/app-inline-style.js");
        sendHeaders(200, "text/html; charset=utf-8", { "Content-Length": String(html.length) });
        res.end(html);
        return true;
      }
      if (req.method === "GET" && url.pathname === "/neg/weakened-csp") {
        const html = makePage("/wk/anim.js");
        res.writeHead(200, {
          "Content-Type": "text/html; charset=utf-8",
          "Content-Security-Policy": weakenedCsp,
          "Content-Length": String(html.length),
        });
        res.end(html);
        return true;
      }
      if (req.method === "POST" && url.pathname === "/csp-report") {
        const chunks = [];
        for await (const c of req) chunks.push(c);
        reports.push(Buffer.concat(chunks).toString("utf8").slice(0, 512));
        sendHeaders(204, "application/json; charset=utf-8");
        res.end();
        return true;
      }
      return false;
    },
  });

  return {
    baseUrl: handle.baseUrl,
    strictCsp,
    getReportsCount: () => reports.length,
    close: handle.close,
  };
}

/**
 * Executes real local headless Playwright WebKit strict-CSP positive & negative
 * controls (clean animated, tool_injected_style post-screenshot attribution,
 * genuine app inline-style CSP violation, weakened unsafe-inline CSP, static frame).
 */
async function runLocalWebKitCspControls(cspContract) {
  const pwPath = resolvePlaywrightPath();
  if (!pwPath) {
    return {
      executed: false,
      verdict: "unknown",
      reason: "local_playwright_not_installed",
      subcontrols: {},
    };
  }

  const srv = await startWebKitCspTestServer();
  let launched = null;
  try {
    launched = await launchBrowser("webkit");
    const browser = launched.browser;

    const runPageCase = async (urlPath, { expectPostToolStyleSynthesis = false } = {}) => {
      const ctx = await browser.newContext({ viewport: { width: 640, height: 360 } });
      const page = await ctx.newPage();
      const consoleErrors = [];
      const pageErrors = [];
      let mainDocCsp = "";

      // Install listeners strictly BEFORE navigation.
      page.on("console", (msg) => {
        if (msg.type() === "error") consoleErrors.push(msg.text());
      });
      page.on("pageerror", (err) => {
        pageErrors.push(String((err && err.message) || err));
      });
      page.on("response", (resp) => {
        if (resp.url().endsWith(urlPath) && !mainDocCsp) {
          mainDocCsp = resp.headers()["content-security-policy"] || "";
        }
      });

      try {
        await page.goto(`${srv.baseUrl}${urlPath}`, { waitUntil: "load", timeout: 15000 });
        await page.waitForTimeout(80);

        // Drain pre-screenshot diagnostic buffer strictly BEFORE screenshot.
        const preDrain = await page.evaluate(() =>
          window.__JENEVELLE_DIAG_BUFFER__.drainPreScreenshot()
        );
        const pxCheck = await page.evaluate(
          () => window.__JENEVELLE_PIXEL_CHECK__ || { non_bg: 0, frame_diff_bytes: 0, animation_or_skinned_change: false }
        );

        // Measure screenshot window on the same page performance.now() clock.
        const shotStartMs = await page.evaluate(() => performance.now());
        const pngBuf = await page.screenshot({ type: "png" });
        const shotEndMs = await page.evaluate(() => performance.now());
        await page.waitForTimeout(30);
        const postDrain = await page.evaluate(() =>
          window.__JENEVELLE_DIAG_BUFFER__.drainPostScreenshot()
        );

        const rawPostEvents = (postDrain.events || []).map((ev) => ({
          ...ev,
          source_attribution:
            ev.event_type === "securitypolicyviolation" &&
            (ev.effective_directive === "style-src" || ev.effective_directive === "style-src-elem") &&
            (ev.blocked_uri === "inline" || ev.blocked_uri === "") &&
            !ev.source_file
              ? "playwright_webkit_screenshot_helper"
              : "unattributed",
        }));

        const evalRes = evaluateCspDiagnostics(cspContract, {
          profile_id: "playwright_webkit_csp_comparison",
          client: "playwright",
          browser_engine: "webkit",
          strict_csp_header: mainDocCsp,
          console_text: consoleErrors.join("\n"),
          pre_screenshot_drain_ms: preDrain.drained_at_ms,
          screenshot_start_ms: Math.max(shotStartMs, preDrain.drained_at_ms),
          screenshot_end_ms: Math.max(shotEndMs, shotStartMs),
          pre_screenshot_events: preDrain.events || [],
          server_csp_reports_pre_screenshot: [],
          post_screenshot_events: rawPostEvents,
          pixel_evidence: {
            screenshot_sha256: sha256Buf(pngBuf),
            sampled_regions: [{ name: "canvas", non_bg: pxCheck.non_bg }],
            animation_or_skinned_change: pxCheck.animation_or_skinned_change === true,
          },
        });

        let syntheticToolStyleCheck = null;
        if (expectPostToolStyleSynthesis) {
          const midMs = Math.max(shotStartMs, preDrain.drained_at_ms);
          syntheticToolStyleCheck = evaluateCspDiagnostics(cspContract, {
            profile_id: "playwright_webkit_csp_comparison",
            client: "playwright",
            browser_engine: "webkit",
            strict_csp_header: mainDocCsp,
            console_text: "",
            pre_screenshot_drain_ms: preDrain.drained_at_ms,
            screenshot_start_ms: midMs,
            screenshot_end_ms: Math.max(shotEndMs, midMs + 5),
            pre_screenshot_events: preDrain.events || [],
            server_csp_reports_pre_screenshot: [],
            post_screenshot_events: [
              {
                event_type: "securitypolicyviolation",
                phase: "post_screenshot",
                perf_now_ms: midMs + 1,
                effective_directive: "style-src",
                blocked_uri: "inline",
                source_file: "",
                source_attribution: "playwright_webkit_screenshot_helper",
              },
            ],
            pixel_evidence: {
              screenshot_sha256: sha256Buf(pngBuf),
              sampled_regions: [{ name: "canvas", non_bg: pxCheck.non_bg }],
              animation_or_skinned_change: pxCheck.animation_or_skinned_change === true,
            },
          });
        }

        return {
          url_path: urlPath,
          main_csp_has_unsafe_inline: mainDocCsp.includes("'unsafe-inline'"),
          pre_event_count: (preDrain.events || []).length,
          post_event_count: rawPostEvents.length,
          console_error_count: consoleErrors.length,
          page_error_count: pageErrors.length,
          screenshot_sha256: sha256Buf(pngBuf),
          pixel_diff_bytes: pxCheck.frame_diff_bytes,
          eval_verdict: evalRes.verdict,
          application_verdict: evalRes.application_verdict,
          pixel_verdict: evalRes.pixel_verdict,
          tool_style_count: evalRes.post_screenshot_tool_diagnostics.length,
          failures: evalRes.failures,
          synthetic_tool_style_verdict: syntheticToolStyleCheck ? syntheticToolStyleCheck.verdict : null,
          synthetic_tool_style_count: syntheticToolStyleCheck
            ? syntheticToolStyleCheck.post_screenshot_tool_diagnostics.length
            : null,
        };
      } finally {
        await ctx.close();
      }
    };

    const cleanAnim = await runPageCase("/wk/clean-animated", { expectPostToolStyleSynthesis: true });
    const appViolation = await runPageCase("/neg/app-inline-style");
    const weakened = await runPageCase("/neg/weakened-csp");
    const cleanStatic = await runPageCase("/wk/clean-static");

    const allOk =
      cleanAnim.eval_verdict === "passed" &&
      cleanAnim.application_verdict === "passed" &&
      cleanAnim.pixel_verdict === "passed" &&
      cleanAnim.pre_event_count === 0 &&
      cleanAnim.pixel_diff_bytes > 0 &&
      cleanAnim.synthetic_tool_style_verdict === "passed" &&
      cleanAnim.synthetic_tool_style_count === 1 &&
      appViolation.pre_event_count >= 1 &&
      appViolation.application_verdict === "failed" &&
      appViolation.eval_verdict === "failed" &&
      weakened.main_csp_has_unsafe_inline === true &&
      weakened.eval_verdict === "failed" &&
      cleanStatic.application_verdict === "passed" &&
      cleanStatic.pixel_verdict === "failed" &&
      cleanStatic.eval_verdict === "failed";

    return {
      executed: true,
      browser_version: launched.version,
      verdict: allOk ? "passed" : "failed",
      subcontrols: {
        clean_animated: cleanAnim,
        app_inline_style_violation: appViolation,
        weakened_unsafe_inline_csp: weakened,
        static_frame_independent_pixel_fail: cleanStatic,
      },
    };
  } finally {
    if (launched && launched.browser) {
      await launched.browser.close();
    }
    await srv.close();
  }
}

/**
 * Full Wave 2B2 (`N08-B2`) control runner.
 * Supports `--requirement SWB5-10N` filtering and `--scratch-dir DIR`.
 * Makes ZERO live BrowserStack sessions (`live_sessions_started: 0`).
 */
export async function runWave2B2Controls({ requirement = null, scratchDir = null } = {}) {
  const plan = loadMatrixPlan();
  const cspContract = loadCspCaptureContract();
  const abiContract = loadFrozenUnitAllocationContract();
  const shouldRun = (reqs) => !requirement || reqs.includes(requirement);

  const baseScratch =
    scratchDir || path.join(os.tmpdir(), `jenevelle-v5-n08b2-${process.pid}`);
  const runScratch = path.join(baseScratch, `run-${crypto.randomBytes(4).toString("hex")}`);
  fs.mkdirSync(runScratch, { recursive: true });

  const fixtureServer = await startCloudFixtureServer();
  const synthUser = "SYNTH_W2B2_USER_101";
  const synthKey = "SYNTH_W2B2_KEY_XYZ_5544";
  const expectedBasic = `Basic ${Buffer.from(`${synthUser}:${synthKey}`, "utf8").toString("base64")}`;
  const cleanEnv = { PATH: process.env.PATH || "/usr/bin:/bin" };

  const controls = [];
  const addControl = (id, reqs, kind, passed, detail) => {
    controls.push({
      id,
      requirements: reqs,
      kind,
      verdict: passed ? "passed" : "failed",
      detail,
    });
  };

  try {
    // --- W2B2-01: W3C WebDriver protocol + SPEC-R2-L02 bootstrap + /csp-report + error/timeout DELETE teardown ---
    if (shouldRun(["SWB5-105", "SWB5-106"])) {
      // Verify real N10-B wrapped fixture server routes (/cloud-fixture, /__jenevelle_diag_bootstrap.js, /health).
      const httpGet = (urlStr) =>
        new Promise((resolve, reject) => {
          http
            .get(urlStr, (res) => {
              const chunks = [];
              res.on("data", (c) => chunks.push(c));
              res.on("end", () =>
                resolve({
                  status: res.statusCode,
                  headers: res.headers,
                  body: Buffer.concat(chunks).toString("utf8"),
                })
              );
            })
            .on("error", reject);
        });

      const htmlRes = await httpGet(`${fixtureServer.baseUrl}/cloud-fixture?row_id=macos-safari-wgpu&run_token=w2b2`);
      const bootRes = await httpGet(`${fixtureServer.baseUrl}/__jenevelle_diag_bootstrap.js`);
      const healthRes = await httpGet(`${fixtureServer.baseUrl}/health`);

      const fixtureRoutesOk =
        htmlRes.status === 200 &&
        htmlRes.body.includes('<script src="/__jenevelle_diag_bootstrap.js"></script>') &&
        !String(htmlRes.headers["content-security-policy"] || "").includes("'unsafe-inline'") &&
        bootRes.status === 200 &&
        bootRes.body === BOOTSTRAP_LISTENER_SOURCE &&
        healthRes.status === 200;

      const mockWd = await startLoopbackMockWebDriverServer({
        expectedAuthHeader: expectedBasic,
        fixtureServer,
        rowBehaviors: {
          "win11-chrome-wgpu": { leakSecretInError: `${synthUser}:${synthKey}` }, // script error -> must STILL DELETE session!
          "win11-edge-wgpu": { delayMs: 250 }, // timeout -> must STILL DELETE session!
          "win11-chrome-gl": { active_backend: "webgl2", webgl2_pixels_ok: true },
          "win11-edge-gl": { active_backend: "webgl2", webgl2_pixels_ok: true },
          "ios-safari-real": {
            triggerServerCspReport: {
              "violated-directive": "style-src 'self'",
              "effective-directive": "style-src",
              "blocked-uri": "inline",
              "document-uri": `${fixtureServer.baseUrl}/cloud-fixture`,
              "source-file": `${fixtureServer.baseUrl}/assets/v5/bad.mjs`,
              "line-number": 9,
              "column-number": 2,
              disposition: "enforce",
              "status-code": 200,
            },
          },
        },
      });

      try {
        const res = await runCloudMatrix({
          matrixPlan: plan,
          cspContract,
          abiContract,
          concurrency: REQUIRED_SEQUENTIAL_CONCURRENCY,
          rowTimeoutMs: 80,
          env: {
            ...cleanEnv,
            BROWSERSTACK_USERNAME: synthUser,
            BROWSERSTACK_ACCESS_KEY: synthKey,
          },
          hubUrl: mockWd.baseUrl,
          allowLoopbackMock: true,
          fixtureServer,
        });

        const stats = mockWd.getStats();
        const byId = new Map(res.rows.map((r) => [r.row_id, r]));
        const errRow = byId.get("win11-chrome-wgpu");
        const timeoutRow = byId.get("win11-edge-wgpu");
        const safariRow = byId.get("macos-safari-wgpu");
        const iosRow = byId.get("ios-safari-real");

        const safariCmds = stats.sessionCommandOrder[safariRow.session_id_sanitized] || [];
        const drainBeforeShot =
          safariCmds.indexOf("POST /execute/sync") >= 0 &&
          safariCmds.indexOf("GET /screenshot") > safariCmds.indexOf("POST /execute/sync");

        const ok =
          fixtureRoutesOk &&
          stats.activeSessions === 0 &&
          stats.deletedSessions.length === 8 &&
          errRow.teardown.status === "closed" &&
          timeoutRow.verdict === "timeout" &&
          timeoutRow.teardown.status === "closed" &&
          safariRow.verdict === "passed" &&
          safariRow.csp_and_diagnostics.console_text === "unavailable_webdriver" &&
          drainBeforeShot &&
          iosRow.verdict === "failed" &&
          iosRow.csp_and_diagnostics.server_csp_reports_pre_screenshot.length === 1 &&
          res.live_sessions_started === 0;

        addControl(
          "W2B2-01-webdriver-spec-r2-l02-and-teardown",
          ["SWB5-105", "SWB5-106"],
          "positive_and_negative",
          ok,
          {
            fixture_routes_ok: fixtureRoutesOk,
            script_error_teardown: errRow.teardown.status,
            timeout_verdict_and_teardown: `${timeoutRow.verdict}/${timeoutRow.teardown.status}`,
            safari_drain_before_screenshot: drainBeforeShot,
            safari_console_text: safariRow.csp_and_diagnostics.console_text,
            ios_csp_report_caught: iosRow.verdict === "failed",
            active_sessions_after_run: stats.activeSessions,
            deleted_sessions_count: stats.deletedSessions.length,
          }
        );
      } finally {
        await mockWd.close();
      }
    }

    // --- W2B2-02: Real local headless Playwright WebKit strict-CSP positive & negative controls ---
    if (shouldRun(["SWB5-105"])) {
      const wkRes = await runLocalWebKitCspControls(cspContract);
      addControl(
        "W2B2-02-local-webkit-strict-csp-controls",
        ["SWB5-105"],
        "positive_and_negative",
        wkRes.executed === true && wkRes.verdict === "passed",
        wkRes
      );
    }

    // --- W2B2-03: Output & receipt secret redaction controls + leaking mutant catch ---
    if (shouldRun(["SWB5-101"])) {
      const specialUser = "SYNTH+USER/42@test";
      const specialKey = "SYNTH_KEY/99+secret==";
      const basicTok = Buffer.from(`${specialUser}:${specialKey}`, "utf8").toString("base64");
      const redactor = createRedactor({ username: specialUser, accessKey: specialKey });

      const mockWd = await startLoopbackMockWebDriverServer({
        expectedAuthHeader: `Basic ${basicTok}`,
        fixtureServer,
        rowBehaviors: {
          "win11-chrome-wgpu": {
            leakSecretInError: `${specialUser} ${specialKey} ${encodeURIComponent(specialKey)} Basic ${basicTok}`,
          },
          "win11-chrome-gl": { active_backend: "webgl2", webgl2_pixels_ok: true },
          "win11-edge-gl": { active_backend: "webgl2", webgl2_pixels_ok: true },
        },
      });
      try {
        const res = await runCloudMatrix({
          matrixPlan: plan,
          cspContract,
          abiContract,
          concurrency: 1,
          env: {
            ...cleanEnv,
            BROWSERSTACK_USERNAME: specialUser,
            BROWSERSTACK_ACCESS_KEY: specialKey,
          },
          hubUrl: mockWd.baseUrl,
          allowLoopbackMock: true,
          fixtureServer,
        });
        const receiptClean = redactor.assertNoSecretLeak(res);
        // Leaking mutant controls: raw user, raw key, URL-escaped, and base64 HTTP Basic token.
        const mutantRawUser = redactor.assertNoSecretLeak({ msg: `u=${specialUser}` });
        const mutantRawKey = redactor.assertNoSecretLeak({ msg: `k=${specialKey}` });
        const mutantUrlEscaped = redactor.assertNoSecretLeak({ msg: `e=${encodeURIComponent(specialKey)}` });
        const mutantBasic = redactor.assertNoSecretLeak({ header: `Basic ${basicTok}` });

        const ok =
          receiptClean.ok === true &&
          mutantRawUser.ok === false &&
          mutantRawKey.ok === false &&
          mutantUrlEscaped.ok === false &&
          mutantBasic.ok === false &&
          res.live_sessions_started === 0;

        addControl(
          "W2B2-03-secret-redaction-and-leaking-mutants",
          ["SWB5-101"],
          "positive_and_negative",
          ok,
          {
            receipt_leaks: receiptClean.leak_categories,
            mutant_raw_user_caught: !mutantRawUser.ok,
            mutant_raw_key_caught: !mutantRawKey.ok,
            mutant_url_escaped_caught: !mutantUrlEscaped.ok,
            mutant_basic_token_caught: !mutantBasic.ok,
          }
        );
      } finally {
        await mockWd.close();
      }
    }

    // --- W2B2-04: Matrix completeness (8 primary + 1 comparison), concurrency=1, blocked env/launcher, emulated-iOS refusal ---
    if (shouldRun(["SWB5-102", "SWB5-103", "SWB5-104", "SWB5-106"])) {
      const launcherLocked = path.join(runScratch, "w2b2-exit75.mjs");
      fs.writeFileSync(launcherLocked, 'process.stderr.write("STDERR_LOCKED_WITHHELD\\n"); process.exit(75);\n', "utf8");

      const mockWd = await startLoopbackMockWebDriverServer({
        expectedAuthHeader: expectedBasic,
        fixtureServer,
        rowBehaviors: {
          "win11-chrome-gl": { active_backend: "webgl2", webgl2_pixels_ok: true },
          "win11-edge-gl": { active_backend: "webgl2", webgl2_pixels_ok: true },
          "macos-webkit-csp-control": { active_backend: "webgl2", webgl2_pixels_ok: true },
        },
      });
      try {
        const blocked75 = await runCloudMatrix({
          matrixPlan: plan,
          cspContract,
          abiContract,
          launcherCmd: process.execPath,
          launcherArgs: [launcherLocked],
          env: cleanEnv,
          hubUrl: mockWd.baseUrl,
          allowLoopbackMock: true,
          fixtureServer,
        });
        const blockedEmpty = await runCloudMatrix({
          matrixPlan: plan,
          cspContract,
          abiContract,
          env: { ...cleanEnv, BROWSERSTACK_USERNAME: "", BROWSERSTACK_ACCESS_KEY: synthKey },
          hubUrl: mockWd.baseUrl,
          allowLoopbackMock: true,
          fixtureServer,
        });
        const preBlockedCreates = mockWd.getStats().totalSessionCreates;

        const fullRun = await runCloudMatrix({
          matrixPlan: plan,
          cspContract,
          abiContract,
          concurrency: 1,
          includeComparisonRows: true,
          env: {
            ...cleanEnv,
            BROWSERSTACK_USERNAME: synthUser,
            BROWSERSTACK_ACCESS_KEY: synthKey,
          },
          hubUrl: mockWd.baseUrl,
          allowLoopbackMock: true,
          fixtureServer,
        });

        const stats = mockWd.getStats();

        const emulatedPlan = JSON.parse(JSON.stringify(plan));
        const iosIdx = emulatedPlan.rows.findIndex((r) => r.row_id === "ios-safari-real");
        emulatedPlan.rows[iosIdx] = {
          ...emulatedPlan.rows[iosIdx],
          real_device: false,
          emulated_mobile: true,
          browser: "chrome",
          client: "playwright",
        };
        let emulatedRefused = false;
        try {
          await runCloudMatrix({
            matrixPlan: emulatedPlan,
            env: {
              ...cleanEnv,
              BROWSERSTACK_USERNAME: synthUser,
              BROWSERSTACK_ACCESS_KEY: synthKey,
            },
            hubUrl: mockWd.baseUrl,
            allowLoopbackMock: true,
            fixtureServer,
          });
        } catch (e) {
          emulatedRefused = String(e.message).includes("invalid_matrix_plan");
        }

        const droppedRowCheck = validateMatrixCompleteness(plan, fullRun.rows.slice(1));

        const ok =
          preBlockedCreates === 0 &&
          blocked75.blocked === true &&
          blocked75.reason === "credential_launcher_locked" &&
          blocked75.rows.length === 8 &&
          blockedEmpty.blocked === true &&
          blockedEmpty.reason === "credential_environment_missing" &&
          blockedEmpty.rows.length === 8 &&
          fullRun.rows.length === 8 &&
          fullRun.comparison_control_rows.length === 1 &&
          fullRun.comparison_control_rows[0].row_id === "macos-webkit-csp-control" &&
          fullRun.concurrency === 1 &&
          fullRun.max_concurrent_sessions === 1 &&
          stats.maxConcurrentSessions === 1 &&
          fullRun.completeness.ok === true &&
          emulatedRefused === true &&
          droppedRowCheck.ok === false &&
          fullRun.live_sessions_started === 0;

        addControl(
          "W2B2-04-completeness-concurrency-blocked-and-emulated-ios",
          ["SWB5-102", "SWB5-103", "SWB5-104", "SWB5-106"],
          "positive_and_negative",
          ok,
          {
            blocked_sessions_created: preBlockedCreates,
            primary_rows: fullRun.rows.length,
            comparison_rows: fullRun.comparison_control_rows.length,
            max_concurrent_sessions: stats.maxConcurrentSessions,
            emulated_ios_refused: emulatedRefused,
            dropped_row_rejected: !droppedRowCheck.ok,
            live_sessions_started: fullRun.live_sessions_started,
          }
        );
      } finally {
        await mockWd.close();
      }
    }
  } finally {
    await fixtureServer.close();
    fs.rmSync(runScratch, { recursive: true, force: true });
  }

  const passedCount = controls.filter((c) => c.verdict === "passed").length;
  const failedCount = controls.length - passedCount;
  return {
    schema: "jenevelle-v5-browserstack-wave2b2-controls/1",
    offline_only: true,
    live_sessions_started: 0,
    concurrency: REQUIRED_SEQUENTIAL_CONCURRENCY,
    requirement_filter: requirement,
    total_controls: controls.length,
    passed_controls: passedCount,
    failed_controls: failedCount,
    verdict: failedCount === 0 && controls.length > 0 ? "passed" : "failed",
    evidence_tier: "L0",
    controls,
  };
}

if (process.argv[1] && path.resolve(process.argv[1]) === path.resolve(__filename)) {
  const args = process.argv.slice(2);
  const reqIdx = args.indexOf("--check-requirement");
  const reqId = reqIdx >= 0 ? args[reqIdx + 1] : null;
  const scratchIdx = args.indexOf("--scratch-dir");
  const scratchDir = scratchIdx >= 0 ? args[scratchIdx + 1] : undefined;
  const summary = await runWave2B2Controls({ requirement: reqId, scratchDir });
  process.stdout.write(`${JSON.stringify(summary, null, 2)}\n`);
  process.exit(summary.verdict === "passed" ? 0 : 1);
}
