#!/usr/bin/env node
// Wave 2 (`N10-B`) Integrated Positive & Negative Control Suite for N10-owned
// requirements: `SWB5-004`, `SWB5-123`, `SWB5-124`, `SWB5-125`, `SWB5-127`.
// Imports shared Wave 1 `browser-harness.mjs`, `server.mjs`, and `loader-budget.mjs`
// read-only (preserving their frozen Wave 1 SHA-256 digests) and mounts Wave 2
// fixtures via `server.mjs`'s `extraRoutes` hook.

import { execFileSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import {
  INTEGRATION_ROOT,
  JENEVELLE_LIB_DIR,
  domContrastAndLayoutAudit,
  getGitTreeInfo,
  installPageTelemetry,
  launchBrowser,
  sha256File,
} from "../browser-harness.mjs";
import { runLoaderBudgetGate } from "../loader-budget.mjs";
import { startServer } from "../server.mjs";
import { ensureBridgeMatchesCompiledOutput } from "./verify-assembled-candidate.mjs";

const INTEGRATION_DIR = path.dirname(fileURLToPath(import.meta.url));
const STUB_DIR = path.join(INTEGRATION_DIR, "stub");

// Isolated Wave 2 extra routes (never touching frozen Wave 1 `server.mjs`)
function wave2ExtraRoutes(_req, res, url, sendHeaders) {
  const p = url.pathname;
  if (p === "/neg/a11y-overlap.css") {
    sendHeaders(200, "text/css; charset=utf-8");
    res.end(
      ".neg-row{display:flex;gap:2px;padding:16px;}" +
        ".neg-btn{width:32px;height:32px;padding:0;border:1px solid #748eb5;background:#101a30;color:#f0f5fc;}\n",
    );
    return true;
  }
  if (p === "/neg/a11y-overlap") {
    sendHeaders(200, "text/html; charset=utf-8");
    res.end(
      '<!DOCTYPE html><html lang="en" data-theme="midnight"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>Overlap NC</title><link rel="stylesheet" href="/assets/v5/selune-v5.css"><link rel="stylesheet" href="/neg/a11y-overlap.css"></head><body><main><div class="neg-row"><button id="neg-a" type="button" class="neg-btn">A</button><button id="neg-b" type="button" class="neg-btn">B</button></div></main></body></html>',
    );
    return true;
  }
  if (p === "/neg/a11y-low-contrast.css") {
    sendHeaders(200, "text/css; charset=utf-8");
    res.end(".low-badge{display:inline-block;padding:8px;background:#101a30;color:#1b2945;}\n");
    return true;
  }
  if (p === "/neg/a11y-low-contrast") {
    sendHeaders(200, "text/html; charset=utf-8");
    res.end(
      '<!DOCTYPE html><html lang="en" data-theme="midnight"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>Low Contrast NC</title><link rel="stylesheet" href="/assets/v5/selune-v5.css"><link rel="stylesheet" href="/neg/a11y-low-contrast.css"></head><body><main><span id="bad-badge" class="low-badge" role="status">low contrast badge</span></main></body></html>',
    );
    return true;
  }
  if (p === "/fixtures/swb5-004-coverage.mjs") {
    sendHeaders(200, "application/javascript; charset=utf-8");
    res.end(COVERAGE_WEBGL2_FIXTURE_JS);
    return true;
  }
  if (p === "/fixtures/swb5-004-coverage") {
    sendHeaders(200, "text/html; charset=utf-8");
    res.end(
      '<!DOCTYPE html><html lang="en" data-theme="midnight"><head><meta charset="utf-8"><title>SWB5-004 Coverage & Sidedness WebGL2 Fixture</title></head><body><canvas id="cov-canvas" width="128" height="128"></canvas><script type="module" src="/fixtures/swb5-004-coverage.mjs"></script></body></html>',
    );
    return true;
  }
  return false;
}

// Real WebGL2 pixel-level fixture for `SWB5-004`:
// Renders layered OPAQUE, MASK (with exact cutoff=0.5), BLEND (back-to-front, depthTest=true,
// depthMask=false), and single-sided vs double-sided normal specimen on both viewing sides,
// PLUS negative controls (masked depth written below cutoff; BLEND written into opaque depth pass).
const COVERAGE_WEBGL2_FIXTURE_JS = `
const canvas = document.getElementById("cov-canvas");
const gl = canvas.getContext("webgl2", { preserveDrawingBuffer: true, depth: true, alpha: true });

function compile(type, src) {
  const s = gl.createShader(type);
  gl.shaderSource(s, src);
  gl.compileShader(s);
  if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(s));
  return s;
}

function makeProgram(vsSrc, fsSrc) {
  const p = gl.createProgram();
  gl.attachShader(p, compile(gl.VERTEX_SHADER, vsSrc));
  gl.attachShader(p, compile(gl.FRAGMENT_SHADER, fsSrc));
  gl.linkProgram(p);
  if (!gl.getProgramParameter(p, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(p));
  return p;
}

const VS = \`#version 300 es
in vec3 aPos;
uniform float uFlipWinding;
void main() {
  gl_Position = vec4(aPos.x * uFlipWinding, aPos.y, aPos.z, 1.0);
}\`;

const FS_CARD = \`#version 300 es
precision mediump float;
uniform vec4 uColor;
uniform int uMaskMode;
uniform float uCutoff;
out vec4 oColor;
void main() {
  if (uMaskMode == 1 && uColor.a < uCutoff) discard;
  oColor = uColor;
}\`;

const FS_SIDED = \`#version 300 es
precision mediump float;
uniform int uDoubleSided;
out vec4 oColor;
void main() {
  vec3 n = vec3(0.0, 0.0, 1.0);
  if (uDoubleSided == 1 && !gl_FrontFacing) {
    n = -n;
  }
  // Map viewer-facing +Z (front) or flipped -Z (back double-sided) into RGB diagnostic
  oColor = vec4(n.z > 0.0 ? 0.0 : 1.0, n.z > 0.0 ? 1.0 : 0.0, 0.25, 1.0);
}\`;

function readCenter() {
  const px = new Uint8Array(4);
  gl.readPixels(64, 64, 1, 1, gl.RGBA, gl.UNSIGNED_BYTE, px);
  return Array.from(px);
}

function runCoverageSuite() {
  if (!gl) return { ok: false, reason: "webgl2_unavailable" };
  const progCard = makeProgram(VS, FS_CARD);
  const progSided = makeProgram(VS, FS_SIDED);
  const buf = gl.createBuffer();
  gl.bindBuffer(gl.ARRAY_BUFFER, buf);

  const drawQuad = (prog, z, flipWinding = 1.0) => {
    const verts = new Float32Array([
      -0.6, -0.6, z,  0.6, -0.6, z,  0.6, 0.6, z,
      -0.6, -0.6, z,  0.6,  0.6, z, -0.6, 0.6, z,
    ]);
    gl.bufferData(gl.ARRAY_BUFFER, verts, gl.STATIC_DRAW);
    const loc = gl.getAttribLocation(prog, "aPos");
    gl.enableVertexAttribArray(loc);
    gl.vertexAttribPointer(loc, 3, gl.FLOAT, false, 0, 0);
    gl.uniform1f(gl.getUniformLocation(prog, "uFlipWinding"), flipWinding);
    gl.drawArrays(gl.TRIANGLES, 0, 6);
  };

  // Case 1 (Positive): OPAQUE (blue, z=0.5), MASK below cutoff (red, a=0.25 < 0.5, z=0.2 discarded),
  // then BLEND far (green, a=0.5, z=0.4) then BLEND near (red, a=0.5, z=0.1) back-to-front with depthMask(false).
  gl.viewport(0, 0, 128, 128);
  gl.enable(gl.DEPTH_TEST);
  gl.depthFunc(gl.LEQUAL);
  gl.disable(gl.CULL_FACE);
  gl.depthMask(true);
  gl.disable(gl.BLEND);
  gl.clearColor(0, 0, 0, 1);
  gl.clearDepth(1.0);
  gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
  gl.useProgram(progCard);
  // 1a. MASK card at z=0.2 with alpha=0.25 < cutoff 0.5 MUST discard and NOT write depth!
  gl.uniform4f(gl.getUniformLocation(progCard, "uColor"), 1.0, 0.0, 0.0, 0.25);
  gl.uniform1i(gl.getUniformLocation(progCard, "uMaskMode"), 1);
  gl.uniform1f(gl.getUniformLocation(progCard, "uCutoff"), 0.5);
  drawQuad(progCard, 0.2);
  // 1b. OPAQUE card behind it at z=0.5 (pure blue) MUST remain visible because masked fragment discarded!
  gl.uniform4f(gl.getUniformLocation(progCard, "uColor"), 0.0, 0.0, 1.0, 1.0);
  gl.uniform1i(gl.getUniformLocation(progCard, "uMaskMode"), 0);
  drawQuad(progCard, 0.5);
  const afterOpaqueMask = readCenter();
  // 1c. BLEND cards back-to-front (z=0.4 green, then z=0.1 red) with depthMask=false
  gl.enable(gl.BLEND);
  gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
  gl.depthMask(false);
  gl.uniform4f(gl.getUniformLocation(progCard, "uColor"), 0.0, 1.0, 0.0, 0.5);
  drawQuad(progCard, 0.4);
  gl.uniform4f(gl.getUniformLocation(progCard, "uColor"), 1.0, 0.0, 0.0, 0.5);
  drawQuad(progCard, 0.1);
  const positiveLayered = readCenter();

  // Case 2 (Negative Control A): Masked fragment below cutoff writes depth (uMaskMode=0 fault) -> occludes blue opaque!
  gl.disable(gl.BLEND);
  gl.depthMask(true);
  gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
  gl.uniform4f(gl.getUniformLocation(progCard, "uColor"), 0.2, 0.2, 0.2, 0.25);
  gl.uniform1i(gl.getUniformLocation(progCard, "uMaskMode"), 0); // FAULT: no discard below cutoff!
  drawQuad(progCard, 0.2);
  gl.uniform4f(gl.getUniformLocation(progCard, "uColor"), 0.0, 0.0, 1.0, 1.0);
  drawQuad(progCard, 0.5);
  const ncMaskOccluded = readCenter();

  // Case 3 (Negative Control B): Near BLEND card written into opaque depth pass with depthMask=true occludes far BLEND card!
  gl.enable(gl.BLEND);
  gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
  gl.depthMask(true); // FAULT: blend writes depth!
  gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
  gl.uniform4f(gl.getUniformLocation(progCard, "uColor"), 1.0, 0.0, 0.0, 0.5);
  drawQuad(progCard, 0.1); // near first with depth write
  gl.uniform4f(gl.getUniformLocation(progCard, "uColor"), 0.0, 1.0, 0.0, 0.5);
  drawQuad(progCard, 0.4); // far occluded wrongly!
  const ncBlendOccluded = readCenter();

  // Case 4 (Sidedness): single-sided back-face culled vs double-sided back-face flipped normal
  gl.disable(gl.BLEND);
  gl.depthMask(true);
  gl.useProgram(progSided);
  gl.enable(gl.CULL_FACE);
  gl.cullFace(gl.BACK);
  gl.clearColor(0, 0, 0, 1);
  gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
  gl.uniform1i(gl.getUniformLocation(progSided, "uDoubleSided"), 0);
  drawQuad(progSided, 0.3, -1.0); // back-facing winding -> culled
  const singleSidedBack = readCenter();

  gl.disable(gl.CULL_FACE);
  gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
  gl.uniform1i(gl.getUniformLocation(progSided, "uDoubleSided"), 1);
  drawQuad(progSided, 0.3, 1.0); // front face -> green (n.z > 0)
  const doubleSidedFront = readCenter();

  gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
  gl.uniform1i(gl.getUniformLocation(progSided, "uDoubleSided"), 1);
  drawQuad(progSided, 0.3, -1.0); // back face -> flipped normal -> red (n.z < 0)
  const doubleSidedBack = readCenter();

  const positiveOk =
    afterOpaqueMask[2] > 240 && afterOpaqueMask[0] < 10 &&
    positiveLayered[0] > 110 && positiveLayered[1] > 50 && positiveLayered[2] > 50 &&
    singleSidedBack[0] === 0 && singleSidedBack[1] === 0 && singleSidedBack[2] === 0 &&
    doubleSidedFront[1] > 240 && doubleSidedBack[0] > 240;

  const ncMaskDetected = ncMaskOccluded[2] < 100; // blue opaque occluded by faulty mask depth
  const ncBlendDetected = ncBlendOccluded[1] < 10; // green blend occluded by faulty blend depth write

  return {
    ok: positiveOk && ncMaskDetected && ncBlendDetected,
    positiveOk,
    ncMaskDetected,
    ncBlendDetected,
    pixels: {
      afterOpaqueMask,
      positiveLayered,
      ncMaskOccluded,
      ncBlendOccluded,
      singleSidedBack,
      doubleSidedFront,
      doubleSidedBack,
    },
  };
}

window.__swb5004Result = runCoverageSuite();
`;

function runMoonTest(pkg, target = "js") {
  const scratch = `/home/charl/.cache/ai-scratch/v5-w2b-check-${process.pid}-${pkg.split("/").pop()}`;
  fs.mkdirSync(scratch, { recursive: true });
  try {
    const out = execFileSync(
      "moon",
      ["test", "--frozen", "--deny-warn", "--target", target, "--target-dir", scratch, "-p", pkg],
      { cwd: JENEVELLE_LIB_DIR, encoding: "utf8", stdio: ["ignore", "pipe", "pipe"] },
    );
    return { ok: true, output: out.trim() };
  } finally {
    fs.rmSync(scratch, { recursive: true, force: true });
  }
}

export async function runSwb5004(browserName = "chromium") {
  const moonRes = runMoonTest("hoskinson/jenevelle/v5_render", "js");
  const srv = await startServer(0, { extraRoutes: wave2ExtraRoutes });
  const launched = await launchBrowser(browserName);
  try {
    const ctx = await launched.browser.newContext({ viewport: { width: 256, height: 256 } });
    const page = await ctx.newPage();
    const tel = await installPageTelemetry(page, { engine: launched.engine });
    await page.goto(`${srv.baseUrl}/fixtures/swb5-004-coverage`, { waitUntil: "load" });
    await page.waitForFunction(() => Boolean(window.__swb5004Result), { timeout: 10000 });
    await tel.drainCspEvents();
    const glRes = await page.evaluate(() => window.__swb5004Result);
    await ctx.close();
    const ok =
      moonRes.ok &&
      Boolean(glRes?.ok) &&
      tel.consoleErrors.length === 0 &&
      tel.pageErrors.length === 0 &&
      tel.applicationCspViolations.length === 0;
    return {
      requirement_id: "SWB5-004",
      verdict: ok ? "passed" : "failed",
      evidence_tier: "L0",
      browser: launched.version,
      moon_v5_render_test: moonRes.output,
      webgl2_coverage_sidedness: glRes,
      csp_violations: tel.applicationCspViolations.length,
    };
  } finally {
    await launched.browser.close();
    await srv.close();
  }
}

export async function runSwb5123(browserName = "chromium") {
  const moonRes = runMoonTest("hoskinson/jenevelle/v5_browser", "js");
  const srv = await startServer(0, { extraRoutes: wave2ExtraRoutes });
  const launched = await launchBrowser(browserName);
  try {
    const flavorChecks = {};
    const violations = [];

    for (const flavor of ["app_fast", "app_baseline"]) {
      const route = flavor === "app_fast" ? "/app_fast" : "/app_baseline";

      // 1. JavaScript DISABLED: first-response HTML MUST contain heading, controls, revision, evidence, static keyframe
      const ctxNoJs = await launched.browser.newContext({ javaScriptEnabled: false, viewport: { width: 1280, height: 720 } });
      const pageNoJs = await ctxNoJs.newPage();
      const resp = await pageNoJs.goto(`${srv.baseUrl}${route}`, { waitUntil: "load" });
      const csp = resp?.headers()["content-security-policy"] || "";
      const noJsSnap = await pageNoJs.evaluate(() => {
        const img = document.getElementById("static-checkpoint");
        return {
          heading: (document.querySelector("h1")?.textContent || "").trim(),
          revision: (document.getElementById("v5-revision")?.textContent || "").trim(),
          badgeVerdict: document.querySelector(".jv-badge")?.getAttribute("data-verdict") || "",
          badgeShape: document.querySelector(".jv-badge")?.getAttribute("data-shape") || "",
          controlsCount: document.querySelectorAll("button").length,
          checkpointComplete: Boolean(img && img.complete && img.naturalWidth > 0),
        };
      });
      await ctxNoJs.close();

      const noJsOk =
        noJsSnap.heading.length > 0 &&
        noJsSnap.revision.length === 64 &&
        noJsSnap.badgeVerdict.length > 0 &&
        noJsSnap.badgeShape.length > 0 &&
        noJsSnap.controlsCount >= 3 &&
        noJsSnap.checkpointComplete &&
        csp.includes("default-src 'self'") &&
        !csp.includes("unsafe-inline");
      if (!noJsOk) violations.push(`${flavor}: JS-disabled first-response semantic check failed`);

      // 2. Cold reload with JS enabled: ordered runtime events + live `<canvas>` mount + Step Frame pixel diff (`V5-R1-H01`)
      const ctxCold = await launched.browser.newContext({ viewport: { width: 1280, height: 720 } });
      const pageCold = await ctxCold.newPage();
      const tel = await installPageTelemetry(pageCold, { engine: launched.engine });
      await pageCold.goto(`${srv.baseUrl}${route}`, { waitUntil: "load" });
      await pageCold.waitForFunction(
        () =>
          Boolean(window.__jenevelleV5State?.markMap?.deferred_bootstrap_admitted !== undefined) &&
          Boolean(window.__jenevelleV5State?.markMap?.deferred_renderer_activated !== undefined) &&
          Boolean(window.__jenevelleV5State?.workerReady),
        { timeout: 15000 },
      );
      const st = await pageCold.evaluate(() => ({
        state: window.__jenevelleV5State,
        canvasCount: document.querySelectorAll("canvas").length,
      }));
      const frame0PixelSha = st.state.lastPixelSha256 || "";
      await pageCold.click("#btn-step-next");
      await pageCold.waitForFunction(() => window.__jenevelleV5State?.lastRenderedFrame === 1, {
        timeout: 10000,
      });
      const frame1PixelSha = await pageCold.evaluate(() => window.__jenevelleV5State?.lastPixelSha256 || "");
      await tel.drainCspEvents();
      await ctxCold.close();

      const m = st.state.markMap || {};
      const orderOk =
        typeof m.first_semantic_paint === "number" &&
        typeof m.controls_hydrated === "number" &&
        typeof m.deferred_manifest_trigger === "number" &&
        typeof m.deferred_manifest_verified === "number" &&
        typeof m.deferred_renderer_activated === "number" &&
        typeof m.deferred_bootstrap_admitted === "number" &&
        m.first_semantic_paint <= m.controls_hydrated &&
        m.controls_hydrated <= m.deferred_manifest_trigger &&
        m.deferred_manifest_trigger <= m.deferred_manifest_verified &&
        m.deferred_manifest_verified <= m.deferred_renderer_activated &&
        m.deferred_renderer_activated <= m.deferred_bootstrap_admitted;
      const liveCanvasStepOk =
        st.canvasCount === 1 &&
        st.state.canvasMounted === true &&
        st.state.livePixelsVerified === true &&
        frame0PixelSha.length === 64 &&
        frame1PixelSha.length === 64 &&
        frame1PixelSha !== frame0PixelSha;
      if (!orderOk) violations.push(`${flavor}: startup order failed ${JSON.stringify(m)}`);
      if (!liveCanvasStepOk) {
        violations.push(`${flavor}: live canvas mount or Step Frame pixel diff failed (canvasCount=${st.canvasCount}, f0=${frame0PixelSha}, f1=${frame1PixelSha})`);
      }
      if (tel.applicationCspViolations.length > 0 || tel.pageErrors.length > 0) {
        violations.push(`${flavor}: CSP/page errors during startup`);
      }

      flavorChecks[flavor] = {
        ok: noJsOk && orderOk && liveCanvasStepOk,
        no_js: noJsSnap,
        marks: st.state.marks,
        manifest_verified: st.state.manifestVerified,
        canvas_mounted: st.state.canvasMounted,
        frame0_pixel_sha256: frame0PixelSha,
        frame1_pixel_sha256: frame1PixelSha,
        step_frame_pixel_diff_verified: frame1PixelSha !== frame0PixelSha,
      };
    }

    // Negative Control 1: client-only route lacks heading, controls, static keyframe -> detected!
    const ctxNc1 = await launched.browser.newContext({ javaScriptEnabled: false });
    const pageNc1 = await ctxNc1.newPage();
    await pageNc1.goto(`${srv.baseUrl}/neg/client-only`, { waitUntil: "load" });
    const ncClientOnly = await pageNc1.evaluate(() => ({
      hasH1: Boolean(document.querySelector("h1")),
      hasCheckpoint: Boolean(document.getElementById("static-checkpoint")),
      hasControls: document.querySelectorAll("button").length > 0,
    }));
    await ctxNc1.close();
    const ncClientOnlyCaught = !ncClientOnly.hasH1 && !ncClientOnly.hasCheckpoint && !ncClientOnly.hasControls;

    // Negative Control 2: shader fetched before paint/hydration -> detected!
    const ctxNc2 = await launched.browser.newContext();
    const pageNc2 = await ctxNc2.newPage();
    const telNc2 = await installPageTelemetry(pageNc2, { engine: launched.engine });
    await pageNc2.goto(`${srv.baseUrl}/neg/early-shader-fetch`, { waitUntil: "load" });
    await pageNc2.waitForFunction(() => Boolean(window.__earlyFetchDone), { timeout: 10000 });
    const earlyReqs = telNc2.requests.map((r) => new URL(r.url).pathname).filter((p) => p.includes("/deferred/"));
    await ctxNc2.close();
    const ncEarlyFetchCaught = earlyReqs.length > 0;

    if (!ncClientOnlyCaught) violations.push("NC client-only failed");
    if (!ncEarlyFetchCaught) violations.push("NC early-shader-fetch failed");

    const ok = moonRes.ok && violations.length === 0;
    return {
      requirement_id: "SWB5-123",
      verdict: ok ? "passed" : "failed",
      evidence_tier: "L0",
      browser: launched.version,
      flavors: flavorChecks,
      negative_controls: {
        client_only_rejected: ncClientOnlyCaught,
        early_shader_fetch_detected: ncEarlyFetchCaught,
      },
      violations,
    };
  } finally {
    await launched.browser.close();
    await srv.close();
  }
}

export async function runSwb5125(browserName = "chromium") {
  const moonRes = runMoonTest("hoskinson/jenevelle/v5_browser", "js");
  const srv = await startServer(0, { extraRoutes: wave2ExtraRoutes });
  const launched = await launchBrowser(browserName);
  try {
    const matrix = [];
    const violations = [];
    const viewports = [
      { label: "phone_portrait", width: 390, height: 844 },
      { label: "phone_landscape", width: 844, height: 390 },
      { label: "desktop", width: 1280, height: 720 },
    ];

    for (const theme of ["midnight", "vellum"]) {
      for (const vp of viewports) {
        const ctx = await launched.browser.newContext({ viewport: { width: vp.width, height: vp.height } });
        const page = await ctx.newPage();
        const tel = await installPageTelemetry(page, { engine: launched.engine });
        await page.goto(`${srv.baseUrl}/app_fast?theme=${theme}`, { waitUntil: "load" });
        await page.waitForFunction(() => Boolean(window.__jenevelleV5State?.markMap?.controls_hydrated !== undefined), {
          timeout: 10000,
        });
        await tel.drainCspEvents();

        const audit = await page.evaluate(domContrastAndLayoutAudit);

        // Keyboard focus parity: Tab to first control (#btn-play-toggle), activate via Space, check focus retained
        await page.keyboard.press("Tab");
        const focusedBefore = await page.evaluate(() => document.activeElement?.id || "");
        await page.keyboard.press("Space");
        const focusedAfter = await page.evaluate(() => document.activeElement?.id || "");
        const statusText = await page.evaluate(() => document.getElementById("v5-status-text")?.textContent || "");

        const rowOk =
          audit.overflowPx === 0 &&
          audit.smallTargets.length === 0 &&
          audit.gapViolations.length === 0 &&
          audit.textContrastFailures.length === 0 &&
          audit.uiContrastFailures.length === 0 &&
          focusedBefore === "btn-play-toggle" &&
          focusedAfter === "btn-play-toggle" &&
          statusText.length > 0 &&
          tel.applicationCspViolations.length === 0;
        if (!rowOk) {
          violations.push(`${theme}/${vp.label}: audit=${JSON.stringify(audit)} focus=${focusedBefore}->${focusedAfter}`);
        }
        matrix.push({
          theme,
          viewport: vp.label,
          ok: rowOk,
          overflow_px: audit.overflowPx,
          interactive_count: audit.interactiveCount,
          small_targets: audit.smallTargets.length,
          gap_violations: audit.gapViolations.length,
          text_contrast_failures: audit.textContrastFailures.length,
          ui_contrast_failures: audit.uiContrastFailures.length,
          keyboard_focus_preserved: focusedBefore === "btn-play-toggle" && focusedAfter === "btn-play-toggle",
        });
        await ctx.close();
      }
    }

    // Reduced-motion Step mode check: clicking Play MUST NOT enter continuous playback
    const ctxRm = await launched.browser.newContext({ viewport: { width: 1280, height: 720 }, reducedMotion: "reduce" });
    const pageRm = await ctxRm.newPage();
    await pageRm.goto(`${srv.baseUrl}/app_fast?reducedMotion=1`, { waitUntil: "load" });
    await pageRm.waitForFunction(() => Boolean(window.__jenevelleV5State?.markMap?.controls_hydrated !== undefined), {
      timeout: 10000,
    });
    await pageRm.click("#btn-play-toggle");
    const rmState = await pageRm.evaluate(() => ({
      reducedMotion: window.__jenevelleV5State.reducedMotion,
      playbackMode: window.__jenevelleV5State.playbackMode,
      playing: window.__jenevelleV5State.playing,
      frame: window.__jenevelleV5State.frame,
    }));
    await ctxRm.close();
    const rmOk = rmState.reducedMotion === true && rmState.playbackMode === "Step" && rmState.playing === false && rmState.frame === 1;
    if (!rmOk) violations.push(`Reduced motion Step mode check failed: ${JSON.stringify(rmState)}`);

    // Negative Control 1: overlapping/undersized touch target MUST fail audit
    const ctxNc1 = await launched.browser.newContext({ viewport: { width: 390, height: 844 } });
    const pageNc1 = await ctxNc1.newPage();
    await pageNc1.goto(`${srv.baseUrl}/neg/a11y-overlap`, { waitUntil: "load" });
    const nc1Audit = await pageNc1.evaluate(domContrastAndLayoutAudit);
    await ctxNc1.close();
    const ncOverlapCaught = nc1Audit.smallTargets.length >= 2 && nc1Audit.gapViolations.length >= 1;

    // Negative Control 2: low-contrast badge MUST fail audit
    const ctxNc2 = await launched.browser.newContext({ viewport: { width: 390, height: 844 } });
    const pageNc2 = await ctxNc2.newPage();
    await pageNc2.goto(`${srv.baseUrl}/neg/a11y-low-contrast`, { waitUntil: "load" });
    const nc2Audit = await pageNc2.evaluate(domContrastAndLayoutAudit);
    await ctxNc2.close();
    const ncLowContrastCaught = nc2Audit.textContrastFailures.length >= 1;

    if (!ncOverlapCaught) violations.push("NC overlapping/undersized touch target not caught");
    if (!ncLowContrastCaught) violations.push("NC low-contrast badge not caught");

    const ok = moonRes.ok && violations.length === 0;
    return {
      requirement_id: "SWB5-125",
      verdict: ok ? "passed" : "failed",
      evidence_tier: "L0",
      browser: launched.version,
      matrix_rows: matrix,
      reduced_motion_step_mode: { ok: rmOk, state: rmState },
      negative_controls: {
        overlap_and_small_target_caught: ncOverlapCaught,
        low_contrast_badge_caught: ncLowContrastCaught,
        reduced_motion_autoplay_refused_in_moonbit: moonRes.ok,
      },
      violations,
    };
  } finally {
    await launched.browser.close();
    await srv.close();
  }
}

function parseObligationsMarsScopes(marsPath) {
  const text = fs.readFileSync(marsPath, "utf8");
  const scopes = new Map();
  let curReq = null;
  for (const line of text.split(/\r?\n/)) {
    const mReq = /^\s*requirement\s+([A-Za-z0-9_-]+)\b/.exec(line);
    if (mReq) {
      curReq = mReq[1].replace(/^SWB5_/, "SWB5-");
      continue;
    }
    const mScope = /^\s*scope\s+(implementation|model|empirical)\b/.exec(line);
    if (curReq && mScope) {
      scopes.set(curReq, mScope[1]);
      curReq = null;
    }
  }
  return scopes;
}

function resolveReceiptFilePath(receiptsDir, receiptPath) {
  if (typeof receiptPath !== "string" || receiptPath.length === 0 || receiptPath.includes("..") || path.isAbsolute(receiptPath)) {
    return null;
  }
  const normalized = receiptPath.replace(/\\/g, "/");
  const stripped = normalized.startsWith("receipts/jenevelle-v5/")
    ? normalized.slice("receipts/jenevelle-v5/".length)
    : normalized;
  const resolvedRoot = path.resolve(receiptsDir);
  const candidate = path.resolve(resolvedRoot, stripped);
  if (candidate !== resolvedRoot && !candidate.startsWith(resolvedRoot + path.sep)) {
    return null;
  }
  return candidate;
}

export async function runSwb5127(opts = {}) {
  const renderTest = runMoonTest("hoskinson/jenevelle/v5_render", "js");
  const browserTest = runMoonTest("hoskinson/jenevelle/v5_browser", "js");
  const bridgeTest = runMoonTest("hoskinson/jenevelle/v5_browser/bridge", "js");
  const git = getGitTreeInfo(INTEGRATION_ROOT);

  const receiptsDir = path.resolve(
    opts.receiptsDir ||
      process.env.JENEVELLE_EXTERNAL_RECEIPTS_DIR ||
      path.join(INTEGRATION_ROOT, "receipts/jenevelle-v5"),
  );
  const candidateTree = opts.expectedTree || process.env.JENEVELLE_EXPECTED_TREE || git.tree;
  const marsPath = path.join(INTEGRATION_ROOT, "openspec/changes/jenevelle-v5/obligations_v5.mars");
  const ledgerScopes = parseObligationsMarsScopes(marsPath);

  const violations = [];
  if (ledgerScopes.size < 94) {
    violations.push(`obligations_v5.mars parsed ${ledgerScopes.size} requirements (< 94 expected)`);
  }

  // Verify shipped deferred bridge matches compiled MoonBit output byte-for-byte, then import real compiled assembler
  const bridgeMeta = ensureBridgeMatchesCompiledOutput(opts.bridgePath || null);
  const bridgeMod = await import(pathToFileURL(bridgeMeta.shippedPath).href);

  // Locate candidate release evidence manifest inside receiptsDir (supports external detached receipts dir!)
  const manifestPath = opts.manifestPath
    ? path.resolve(opts.manifestPath)
    : fs.existsSync(path.join(receiptsDir, "release-evidence-manifest.json"))
      ? path.join(receiptsDir, "release-evidence-manifest.json")
      : path.join(receiptsDir, "n10/candidate-receipts-manifest.json");

  let manifestEntries = [];
  let manifestSha = "";
  if (!fs.existsSync(manifestPath)) {
    violations.push(`missing candidate release evidence manifest: ${manifestPath}`);
  } else {
    manifestSha = sha256File(manifestPath);
    const parsedManifest = JSON.parse(fs.readFileSync(manifestPath, "utf8"));
    if (
      parsedManifest.schema !== "jenevelle-v5-release-evidence-manifest/1" ||
      !Array.isArray(parsedManifest.entries) ||
      parsedManifest.entries.length === 0
    ) {
      violations.push(`invalid or empty release evidence manifest at ${manifestPath}`);
    } else {
      manifestEntries = parsedManifest.entries;
    }
  }

  const verifiedItems = [];
  const receiptAuditRows = [];
  let firstRealReceiptAbs = null;

  for (const entry of manifestEntries) {
    const reqId = String(entry.requirement_id || "");
    const ledgerExpectedScope = ledgerScopes.get(reqId);
    if (!ledgerExpectedScope) {
      violations.push(`requirement ${reqId} not found in obligations_v5.mars`);
      continue;
    }
    const diskPath = resolveReceiptFilePath(receiptsDir, entry.receipt_path);
    if (!diskPath || !fs.existsSync(diskPath)) {
      violations.push(`missing or unsafe receipt file for ${reqId}: ${entry.receipt_path}`);
      continue;
    }
    if (!firstRealReceiptAbs) firstRealReceiptAbs = diskPath;

    // Rehash actual candidate receipt file bytes directly on disk (`V5-R1-C01`)
    const rehashedSha = sha256File(diskPath);
    const receiptJson = JSON.parse(fs.readFileSync(diskPath, "utf8"));
    const actualReceiptTree = String(receiptJson.git_tree || receiptJson.tree || receiptJson.git?.tree || "");
    const actualObservedVerdict = String(
      receiptJson.verdict || receiptJson.overall_verdict || entry.observed_verdict || "",
    );
    const actualObservedTier = String(receiptJson.evidence_tier || entry.observed_tier || "");

    const item = {
      requirement_id: reqId,
      receipt_tree: actualReceiptTree,
      expected_scope: ledgerExpectedScope,
      observed_scope: String(entry.observed_scope || ""),
      observed_verdict: actualObservedVerdict,
      claimed_verdict: String(entry.claimed_verdict || ""),
      observed_tier: actualObservedTier,
      claimed_tier: String(entry.claimed_tier || ""),
      expected_receipt_path: String(entry.expected_receipt_path || ""),
      receipt_path: String(entry.receipt_path || ""),
      declared_receipt_sha256: String(entry.declared_receipt_sha256 || ""),
      rehashed_receipt_sha256: rehashedSha,
    };
    verifiedItems.push(item);
    receiptAuditRows.push({
      requirement_id: reqId,
      receipt_path: item.receipt_path,
      expected_scope_from_mars: ledgerExpectedScope,
      observed_scope: item.observed_scope,
      receipt_tree: actualReceiptTree,
      declared_receipt_sha256: item.declared_receipt_sha256,
      rehashed_receipt_sha256: rehashedSha,
      digest_matched: item.declared_receipt_sha256 === rehashedSha,
    });
  }

  // Execute the REAL compiled MoonBit `assemble_verified_release_evidence` over the rehashed candidate manifest!
  const assembledResult =
    verifiedItems.length > 0 && violations.length === 0
      ? JSON.parse(
          bridgeMod.v5_assemble_release_evidence_json(candidateTree, JSON.stringify(verifiedItems)),
        )
      : { ok: false, reason: violations[0] || "no_verified_items" };

  if (
    assembledResult.ok !== true ||
    assembledResult.admitted_count !== verifiedItems.length ||
    assembledResult.candidate_tree !== candidateTree
  ) {
    violations.push(`compiled assemble_verified_release_evidence rejected candidate manifest: ${JSON.stringify(assembledResult)}`);
  }

  // Real compiled-MoonBit negative controls (including real on-disk byte tamper rehashed in scratch!)
  const baseNcItem =
    verifiedItems[0] || {
      requirement_id: "SWB5-127",
      receipt_tree: candidateTree,
      expected_scope: ledgerScopes.get("SWB5-127") || "implementation",
      observed_scope: "implementation",
      observed_verdict: "passed",
      claimed_verdict: "passed",
      observed_tier: "L0",
      claimed_tier: "L0",
      expected_receipt_path: "receipts/jenevelle-v5/n10/wave3-receipt.json",
      receipt_path: "receipts/jenevelle-v5/n10/wave3-receipt.json",
      declared_receipt_sha256: "a".repeat(64),
      rehashed_receipt_sha256: "a".repeat(64),
    };

  let tamperedRehash = "b".repeat(64);
  if (firstRealReceiptAbs && fs.existsSync(firstRealReceiptAbs)) {
    const tamperDir = `/home/charl/.cache/ai-scratch/v5-swb5-127-nc-${process.pid}`;
    fs.mkdirSync(tamperDir, { recursive: true });
    try {
      const tamperFile = path.join(tamperDir, "tampered-receipt.json");
      const rawBytes = fs.readFileSync(firstRealReceiptAbs);
      fs.writeFileSync(tamperFile, Buffer.concat([rawBytes, Buffer.from(" ", "utf8")]));
      tamperedRehash = sha256File(tamperFile);
    } finally {
      fs.rmSync(tamperDir, { recursive: true, force: true });
    }
  }

  const ncTamperRes = JSON.parse(
    bridgeMod.v5_assemble_release_evidence_json(
      candidateTree,
      JSON.stringify([{ ...baseNcItem, rehashed_receipt_sha256: tamperedRehash }]),
    ),
  );
  const ncPathRes = JSON.parse(
    bridgeMod.v5_assemble_release_evidence_json(
      candidateTree,
      JSON.stringify([
        {
          ...baseNcItem,
          receipt_path: "receipts/jenevelle-v5/n10/wrong-receipt.json",
        },
      ]),
    ),
  );
  const ncScopeRes = JSON.parse(
    bridgeMod.v5_assemble_release_evidence_json(
      candidateTree,
      JSON.stringify([
        {
          ...baseNcItem,
          expected_scope: ledgerScopes.get("SWB5-127") || "implementation",
          observed_scope: "model",
        },
      ]),
    ),
  );
  const ncTreeRes = JSON.parse(
    bridgeMod.v5_assemble_release_evidence_json(
      candidateTree,
      JSON.stringify([
        {
          ...baseNcItem,
          receipt_tree: "0".repeat(40),
        },
      ]),
    ),
  );
  const ncInflateRes = JSON.parse(
    bridgeMod.v5_assemble_release_evidence_json(
      candidateTree,
      JSON.stringify([
        {
          ...baseNcItem,
          observed_verdict: "unknown",
          claimed_verdict: "passed",
        },
      ]),
    ),
  );
  const ncBoundedProvedRes = JSON.parse(
    bridgeMod.v5_assemble_release_evidence_json(
      candidateTree,
      JSON.stringify([
        {
          ...baseNcItem,
          observed_verdict: "proved",
          claimed_verdict: "proved",
          observed_tier: "L1",
          claimed_tier: "L1",
        },
      ]),
    ),
  );
  const ncTierUpgradeRes = JSON.parse(
    bridgeMod.v5_assemble_release_evidence_json(
      candidateTree,
      JSON.stringify([
        {
          ...baseNcItem,
          observed_tier: "L0",
          claimed_tier: "L2",
        },
      ]),
    ),
  );

  const ncTamperedReceiptRejected = ncTamperRes.ok === false && ncTamperRes.reason === "receipt_digest_mismatch";
  const ncPathMismatchRejected = ncPathRes.ok === false && ncPathRes.reason === "receipt_path_mismatch";
  const ncModelClosingImpl = ncScopeRes.ok === false && ncScopeRes.reason === "scope_mismatch";
  const ncTreeMismatchRejected = ncTreeRes.ok === false && ncTreeRes.reason === "tree_mismatch_or_invalid";
  const ncHardwareUnknownToPassed =
    ncInflateRes.ok === false && ncInflateRes.reason === "verdict_inflation_or_mismatch";
  const ncBoundedToProved =
    ncBoundedProvedRes.ok === false && ncBoundedProvedRes.reason === "proved_below_l2_forbidden";
  const ncTierUpgradeRejected =
    ncTierUpgradeRes.ok === false && ncTierUpgradeRes.reason === "evidence_tier_upgrade_forbidden";

  if (
    !(
      ncTamperedReceiptRejected &&
      ncPathMismatchRejected &&
      ncModelClosingImpl &&
      ncTreeMismatchRejected &&
      ncHardwareUnknownToPassed &&
      ncBoundedToProved &&
      ncTierUpgradeRejected
    )
  ) {
    violations.push("one or more compiled-MoonBit negative controls failed");
  }

  // Read live N09-C MARS status verbatim (NEVER hand-write computed status per WD-SF-015)
  const marsStatusPath = fs.existsSync(path.join(receiptsDir, "n09/mars-status-wave3.json"))
    ? path.join(receiptsDir, "n09/mars-status-wave3.json")
    : path.join(INTEGRATION_ROOT, "receipts/jenevelle-v5/n09/mars-status-wave3.json");
  let marsStatusSummary = { present: false };
  let marsStatusOk = true;
  if (fs.existsSync(marsStatusPath)) {
    const rawMars = JSON.parse(fs.readFileSync(marsStatusPath, "utf8"));
    marsStatusSummary = {
      present: true,
      path: path.relative(INTEGRATION_ROOT, marsStatusPath).replace(/\\/g, "/"),
      sha256: sha256File(marsStatusPath),
      check_ok: rawMars.check_ok,
      release_ready: rawMars.release_ready,
      total_rows: rawMars.total_rows,
      by_scope: rawMars.by_scope,
      uncovered_sources_count: Array.isArray(rawMars.uncovered_sources) ? rawMars.uncovered_sources.length : -1,
      stale_sources_count: Array.isArray(rawMars.stale_sources) ? rawMars.stale_sources.length : -1,
      blockers_count: Array.isArray(rawMars.blockers) ? rawMars.blockers.length : -1,
    };
    marsStatusOk =
      rawMars.check_ok === true &&
      marsStatusSummary.uncovered_sources_count === 0 &&
      marsStatusSummary.stale_sources_count === 0;
  }

  const ncReleaseReadyInflation =
    marsStatusSummary.present && marsStatusSummary.blockers_count > 0
      ? marsStatusSummary.release_ready === false
      : true;
  if (!marsStatusOk || !ncReleaseReadyInflation) {
    violations.push("mars status check_ok or release_ready honesty failed");
  }

  const ok =
    renderTest.ok &&
    browserTest.ok &&
    bridgeTest.ok &&
    violations.length === 0;

  return {
    requirement_id: "SWB5-127",
    verdict: ok ? "passed" : "failed",
    evidence_tier: "L0",
    git,
    candidate_tree: candidateTree,
    receipts_dir: receiptsDir,
    manifest_path: manifestPath,
    manifest_sha256: manifestSha,
    obligations_mars_parsed_count: ledgerScopes.size,
    compiled_bridge_sha256: bridgeMeta.sha256,
    compiled_assembler_result: assembledResult,
    rehashed_receipts: receiptAuditRows,
    moonbit_kernel_tests: {
      v5_render: renderTest.output,
      v5_browser: browserTest.output,
      v5_browser_bridge: bridgeTest.output,
    },
    mars_status_wave3_observed: marsStatusSummary,
    negative_controls: {
      tampered_receipt_bytes_rejected: ncTamperedReceiptRejected,
      receipt_path_mismatch_rejected: ncPathMismatchRejected,
      model_scope_closing_implementation_rejected: ncModelClosingImpl,
      tree_mismatch_rejected: ncTreeMismatchRejected,
      hardware_unknown_promoted_to_passed_rejected: ncHardwareUnknownToPassed,
      bounded_promoted_to_proved_rejected: ncBoundedToProved,
      tier_upgrade_rejected: ncTierUpgradeRejected,
      release_ready_honest_with_open_blockers: ncReleaseReadyInflation,
    },
    violations,
  };
}

// CLI execution
if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const args = process.argv.slice(2);
  let req = "ALL";
  let browser = "chromium";
  let outFile = null;
  let jsonOut = false;
  let receiptsDir = null;
  let expectedTree = null;
  let manifestPath = null;
  let bridgePath = null;
  for (let i = 0; i < args.length; i += 1) {
    if (args[i] === "--check" && args[i + 1]) req = args[++i];
    else if (args[i] === "--browser" && args[i + 1]) browser = args[++i];
    else if (args[i] === "--out" && args[i + 1]) outFile = args[++i];
    else if (args[i] === "--receipts-dir" && args[i + 1]) receiptsDir = args[++i];
    else if (args[i] === "--expected-tree" && args[i + 1]) expectedTree = args[++i];
    else if (args[i] === "--manifest" && args[i + 1]) manifestPath = args[++i];
    else if (args[i] === "--bridge" && args[i + 1]) bridgePath = args[++i];
    else if (args[i] === "--json") jsonOut = true;
  }

  const swb127Opts = { receiptsDir, expectedTree, manifestPath, bridgePath };
  let report;
  if (req === "SWB5-004") report = await runSwb5004(browser);
  else if (req === "SWB5-123") report = await runSwb5123(browser);
  else if (req === "SWB5-124") report = await runLoaderBudgetGate({ withBrowser: true, browser });
  else if (req === "SWB5-125") report = await runSwb5125(browser);
  else if (req === "SWB5-127") report = await runSwb5127(swb127Opts);
  else if (req === "ALL") {
    const r004 = await runSwb5004(browser);
    const r123 = await runSwb5123(browser);
    const r124 = await runLoaderBudgetGate({ withBrowser: true, browser });
    const r125 = await runSwb5125(browser);
    const r127 = await runSwb5127(swb127Opts);
    const allPassed = [r004, r123, r124, r125, r127].every((r) => r.verdict === "passed");
    report = {
      schema: "jenevelle-v5-n10-wave2-checks/2",
      verdict: allPassed ? "passed" : "failed",
      evidence_tier: "L0",
      browser,
      results: {
        "SWB5-004": r004,
        "SWB5-123": r123,
        "SWB5-124": r124,
        "SWB5-125": r125,
        "SWB5-127": r127,
      },
    };
  } else {
    console.error(`Unsupported N10 Wave 2 requirement: ${req}`);
    process.exit(64);
  }

  const serialized = JSON.stringify(report, null, 2) + "\n";
  if (outFile) {
    fs.mkdirSync(path.dirname(path.resolve(outFile)), { recursive: true });
    fs.writeFileSync(outFile, serialized, "utf8");
  }
  if (jsonOut) {
    process.stdout.write(serialized);
  } else {
    console.log(`verdict=${report.verdict} requirement=${req} tier=L0 browser=${browser}`);
    if (Array.isArray(report.violations) && report.violations.length > 0) {
      console.error(JSON.stringify(report.violations, null, 2));
    }
  }
  process.exit(report.verdict === "passed" ? 0 : 1);
}
