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

      // 2. Cold reload with JS enabled: ordered runtime events + real 60-tri skinned GLB on live `<canvas>` + Step Frame pixel & joint pose diff (`V5-R1-H01`, `V5-R2-H01`)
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
      const frame0PoseSha = st.state.joint_pose_digest || "";
      await pageCold.click("#btn-step-next");
      await pageCold.waitForFunction(() => window.__jenevelleV5State?.lastRenderedFrame === 1, {
        timeout: 10000,
      });
      const stepSnap = await pageCold.evaluate(() => ({
        pixelSha: window.__jenevelleV5State?.lastPixelSha256 || "",
        poseSha: window.__jenevelleV5State?.joint_pose_digest || "",
        sampledTimeS: window.__jenevelleV5State?.sampled_time_s ?? 0,
      }));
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
        st.state.geometry_source === "verified_glb" &&
        st.state.glb_triangle_count === 60 &&
        st.state.glb_joint_count === 5 &&
        st.state.active_clip_name === "Act_WalkCycle01" &&
        frame0PixelSha.length === 64 &&
        stepSnap.pixelSha.length === 64 &&
        stepSnap.pixelSha !== frame0PixelSha &&
        frame0PoseSha.length === 64 &&
        stepSnap.poseSha.length === 64 &&
        stepSnap.poseSha !== frame0PoseSha &&
        stepSnap.sampledTimeS > st.state.sampled_time_s;
      if (!orderOk) violations.push(`${flavor}: startup order failed ${JSON.stringify(m)}`);
      if (!liveCanvasStepOk) {
        violations.push(`${flavor}: live skinned GLB canvas mount or Step Frame pixel/pose diff failed (src=${st.state.geometry_source}, tris=${st.state.glb_triangle_count}, f0=${frame0PixelSha}, f1=${stepSnap.pixelSha}, p0=${frame0PoseSha}, p1=${stepSnap.poseSha})`);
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
        geometry_source: st.state.geometry_source,
        glb_triangle_count: st.state.glb_triangle_count,
        glb_joint_count: st.state.glb_joint_count,
        active_clip_name: st.state.active_clip_name,
        frame0_pixel_sha256: frame0PixelSha,
        frame1_pixel_sha256: stepSnap.pixelSha,
        frame0_joint_pose_digest: frame0PoseSha,
        frame1_joint_pose_digest: stepSnap.poseSha,
        step_frame_pixel_diff_verified: stepSnap.pixelSha !== frame0PixelSha,
        step_frame_pose_diff_verified: stepSnap.poseSha !== frame0PoseSha,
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

    // Active-play button recovery (`V5-R2-M01`), real browser `WEBGL_lose_context.loseContext()`
    // event recovery (`V5-R3-H01`), AND static-fallback -> successful-retry recovery (`V5-R4-M01`)
    // across BOTH unmodified `/app_fast` and `/app_baseline`!
    const recoveryChecks = {};
    let activePlayRecoveryOk = true;
    let webglContextLostRecoveryOk = true;
    let fallbackRetryRecoveryOk = true;
    let midSetupLossFallbackOk = true;
    for (const flavor of ["app_fast", "app_baseline"]) {
      const route = flavor === "app_fast" ? "/app_fast" : "/app_baseline";
      const ctxPlayRec = await launched.browser.newContext({ viewport: { width: 1280, height: 720 } });
      const pagePlayRec = await ctxPlayRec.newPage();
      await pagePlayRec.goto(`${srv.baseUrl}${route}`, { waitUntil: "load" });
      await pagePlayRec.waitForFunction(
        () => Boolean(window.__jenevelleV5State?.markMap?.deferred_renderer_activated !== undefined),
        { timeout: 15000 },
      );
      await pagePlayRec.click("#btn-play-toggle");
      await pagePlayRec.waitForFunction(
        () => window.__jenevelleV5State?.playing === true && window.__jenevelleV5State?.frame >= 3,
        { timeout: 10000 },
      );
      await pagePlayRec.click("#btn-recover-context");
      await pagePlayRec.waitForFunction(
        () => window.__jenevelleV5State?.generation === 2 && window.__jenevelleV5State?.recoveryCount === 1,
        { timeout: 10000 },
      );
      const playRecBefore = await pagePlayRec.evaluate(() => ({
        canvasInstance: document.getElementById("scene-canvas")?.getAttribute("data-canvas-instance") || "",
        ariaPressed: document.getElementById("btn-play-toggle")?.getAttribute("aria-pressed") || "",
        playing: window.__jenevelleV5State.playing,
        frame: window.__jenevelleV5State.frame,
        renderedFrames: window.__jenevelleV5State.renderedFrames,
        pixelSha: window.__jenevelleV5State.lastPixelSha256,
      }));
      await pagePlayRec.waitForTimeout(650);
      const playRecAfter = await pagePlayRec.evaluate(() => ({
        ariaPressed: document.getElementById("btn-play-toggle")?.getAttribute("aria-pressed") || "",
        playing: window.__jenevelleV5State.playing,
        frame: window.__jenevelleV5State.frame,
        renderedFrames: window.__jenevelleV5State.renderedFrames,
        pixelSha: window.__jenevelleV5State.lastPixelSha256,
      }));

      // Real browser `WEBGL_lose_context.loseContext()` event recovery (`V5-R3-H01`)
      const glLossBefore = await pagePlayRec.evaluate(() => ({
        generation: window.__jenevelleV5State.generation,
        canvasInstance: document.getElementById("scene-canvas")?.getAttribute("data-canvas-instance") || "",
        contextLossHandledCount: window.__jenevelleV5State.contextLossHandledCount,
      }));
      const lossTriggered = await pagePlayRec.evaluate(() => {
        const c = document.getElementById("scene-canvas");
        const gl = c ? c.getContext("webgl2") : null;
        const ext = gl ? gl.getExtension("WEBGL_lose_context") : null;
        if (!ext) return false;
        ext.loseContext();
        return true;
      });
      await pagePlayRec.waitForFunction(
        (prevGen) =>
          window.__jenevelleV5State?.generation === prevGen + 1 &&
          window.__jenevelleV5State?.contextLossHandledCount >= 1 &&
          window.__jenevelleV5State?.contextLost === false &&
          window.__jenevelleV5State?.livePixelsVerified === true,
        glLossBefore.generation,
        { timeout: 10000 },
      );
      const glLossBeforeTick = await pagePlayRec.evaluate(() => {
        const c = document.getElementById("scene-canvas");
        const gl = c ? c.getContext("webgl2") : null;
        return {
          generation: window.__jenevelleV5State.generation,
          canvasInstance: c ? c.getAttribute("data-canvas-instance") : "",
          isContextLost: gl ? gl.isContextLost() : true,
          contextLossHandledCount: window.__jenevelleV5State.contextLossHandledCount,
          lastLossTrigger: window.__jenevelleV5State.lastLossTrigger,
          lostCanvasLiveFramesRecorded: window.__jenevelleV5State.lostCanvasLiveFramesRecorded,
          livePixelsVerified: window.__jenevelleV5State.livePixelsVerified,
          geometry_source: window.__jenevelleV5State.geometry_source,
          glb_triangle_count: window.__jenevelleV5State.glb_triangle_count,
          ariaPressed: document.getElementById("btn-play-toggle")?.getAttribute("aria-pressed") || "",
          playing: window.__jenevelleV5State.playing,
          frame: window.__jenevelleV5State.frame,
          renderedFrames: window.__jenevelleV5State.renderedFrames,
          pixelSha: window.__jenevelleV5State.lastPixelSha256,
        };
      });
      await pagePlayRec.waitForTimeout(650);
      const glLossAfterTick = await pagePlayRec.evaluate(() => {
        const c = document.getElementById("scene-canvas");
        const gl = c ? c.getContext("webgl2") : null;
        return {
          isContextLost: gl ? gl.isContextLost() : true,
          livePixelsVerified: window.__jenevelleV5State.livePixelsVerified,
          ariaPressed: document.getElementById("btn-play-toggle")?.getAttribute("aria-pressed") || "",
          playing: window.__jenevelleV5State.playing,
          frame: window.__jenevelleV5State.frame,
          renderedFrames: window.__jenevelleV5State.renderedFrames,
          pixelSha: window.__jenevelleV5State.lastPixelSha256,
        };
      });
      await ctxPlayRec.close();

      // Static-fallback -> successful-retry recovery (`V5-R4-M01`):
      // Force the first replacement WebGL2 `getContext('webgl2')` after real `WEBGL_lose_context`
      // to return `null` so gen 2 enters `static_checkpoint`, then remove the block and click
      // `#btn-recover-context` to prove gen 3 hides static fallback and restores live WebGL2 state!
      const ctxRetry = await launched.browser.newContext({ viewport: { width: 1280, height: 720 } });
      const pageRetry = await ctxRetry.newPage();
      await pageRetry.goto(`${srv.baseUrl}${route}`, { waitUntil: "load" });
      await pageRetry.waitForFunction(
        () =>
          Boolean(window.__jenevelleV5State?.markMap?.deferred_renderer_activated !== undefined) &&
          window.__jenevelleV5State?.generation === 1 &&
          window.__jenevelleV5State?.canvasMounted === true &&
          window.__jenevelleV5State?.backend === "webgl2_live" &&
          window.__jenevelleV5State?.livePixelsVerified === true,
        { timeout: 15000 },
      );
      const retryLossTriggered = await pageRetry.evaluate(() => {
        const origCanvas = document.getElementById("scene-canvas");
        const gl = origCanvas ? origCanvas.getContext("webgl2") : null;
        const ext = gl ? gl.getExtension("WEBGL_lose_context") : null;
        if (!ext) return false;
        const origGetContext = HTMLCanvasElement.prototype.getContext;
        let blockedOnce = false;
        window.__restoreWebgl2Hook = () => {
          HTMLCanvasElement.prototype.getContext = origGetContext;
        };
        HTMLCanvasElement.prototype.getContext = function (type, ...rest) {
          if (!blockedOnce && type === "webgl2" && this !== origCanvas) {
            blockedOnce = true;
            HTMLCanvasElement.prototype.getContext = origGetContext;
            return null;
          }
          return origGetContext.call(this, type, ...rest);
        };
        ext.loseContext();
        return true;
      });
      await pageRetry.waitForFunction(
        () =>
          window.__jenevelleV5State?.generation === 2 &&
          window.__jenevelleV5State?.backend === "static_checkpoint" &&
          window.__jenevelleV5State?.canvasMounted === false &&
          window.__jenevelleV5State?.livePixelsVerified === false,
        { timeout: 10000 },
      );
      const retryFallbackSnap = await pageRetry.evaluate(() => {
        const pic = document.getElementById("static-checkpoint")?.closest("picture");
        const badge = document.querySelector(".jv-badge");
        return {
          generation: window.__jenevelleV5State.generation,
          recoveryCount: window.__jenevelleV5State.recoveryCount,
          canvasCount: document.querySelectorAll("canvas").length,
          canvasMounted: window.__jenevelleV5State.canvasMounted,
          backend: window.__jenevelleV5State.backend,
          hardwareEvidenceClass: window.__jenevelleV5State.hardwareEvidenceClass,
          livePixelsVerified: window.__jenevelleV5State.livePixelsVerified,
          staticFallbackVisible: Boolean(pic && !pic.hidden),
          staticFallbackActive: window.__jenevelleV5State.staticFallbackActive,
          badgeVerdict: badge?.getAttribute("data-verdict") || "",
        };
      });
      await pageRetry.evaluate(() => {
        if (typeof window.__restoreWebgl2Hook === "function") window.__restoreWebgl2Hook();
      });
      await pageRetry.click("#btn-recover-context");
      await pageRetry.waitForFunction(
        () =>
          window.__jenevelleV5State?.generation === 3 &&
          window.__jenevelleV5State?.canvasMounted === true &&
          window.__jenevelleV5State?.backend === "webgl2_live" &&
          window.__jenevelleV5State?.livePixelsVerified === true,
        { timeout: 10000 },
      );
      const retryRecoveredSnap = await pageRetry.evaluate(() => {
        const pic = document.getElementById("static-checkpoint")?.closest("picture");
        const c = document.getElementById("scene-canvas");
        const gl = c ? c.getContext("webgl2") : null;
        const badge = document.querySelector(".jv-badge");
        return {
          generation: window.__jenevelleV5State.generation,
          recoveryCount: window.__jenevelleV5State.recoveryCount,
          canvasCount: document.querySelectorAll("canvas").length,
          canvasMounted: window.__jenevelleV5State.canvasMounted,
          staticFallbackVisible: Boolean(pic && !pic.hidden),
          staticFallbackActive: window.__jenevelleV5State.staticFallbackActive,
          backend: window.__jenevelleV5State.backend,
          hardwareEvidenceClass: window.__jenevelleV5State.hardwareEvidenceClass,
          observedClassificationOk: Boolean(window.__jenevelleV5State.observedClassification?.ok),
          contextLost: window.__jenevelleV5State.contextLost,
          isContextLost: gl ? gl.isContextLost() : true,
          livePixelsVerified: window.__jenevelleV5State.livePixelsVerified,
          nonBackgroundPixels: window.__jenevelleV5State.nonBackgroundPixels,
          pixelSha: window.__jenevelleV5State.lastPixelSha256,
          geometry_source: window.__jenevelleV5State.geometry_source,
          glb_triangle_count: window.__jenevelleV5State.glb_triangle_count,
          badgeVerdict: badge?.getAttribute("data-verdict") || "",
          badgeShape: badge?.getAttribute("data-shape") || "",
        };
      });
      await ctxRetry.close();

      // Mid-setup real WebGL2 context loss control (`V5-R5-M01`):
      // Trigger real `WEBGL_lose_context` on gen 1, allow gen 2 to allocate its REAL WebGL2 context
      // and lose it DURING setup (after allocation & listener attach, before first draw!), verify
      // gen 2 disposes the lost canvas (`canvasCount === 0`, ZERO visible layout box, ZERO stray
      // auto-recovery after 250ms), and verify `#btn-recover-context` restores gen 3 live cleanly!
      const ctxMidSetup = await launched.browser.newContext({ viewport: { width: 1280, height: 720 } });
      const pageMidSetup = await ctxMidSetup.newPage();
      await pageMidSetup.goto(`${srv.baseUrl}${route}`, { waitUntil: "load" });
      await pageMidSetup.waitForFunction(
        () =>
          Boolean(window.__jenevelleV5State?.markMap?.deferred_renderer_activated !== undefined) &&
          window.__jenevelleV5State?.generation === 1 &&
          window.__jenevelleV5State?.canvasMounted === true &&
          window.__jenevelleV5State?.backend === "webgl2_live" &&
          window.__jenevelleV5State?.livePixelsVerified === true,
        { timeout: 15000 },
      );
      const midSetupTriggered = await pageMidSetup.evaluate(() => {
        const origCanvas = document.getElementById("scene-canvas");
        const gl1 = origCanvas ? origCanvas.getContext("webgl2") : null;
        const ext1 = gl1 ? gl1.getExtension("WEBGL_lose_context") : null;
        if (!ext1) return false;
        const origGetContext = HTMLCanvasElement.prototype.getContext;
        let hookedSecondCanvas = false;
        window.__restoreMidSetupHook = () => {
          HTMLCanvasElement.prototype.getContext = origGetContext;
        };
        HTMLCanvasElement.prototype.getContext = function (type, ...rest) {
          const ctx = origGetContext.call(this, type, ...rest);
          if (!hookedSecondCanvas && type === "webgl2" && this !== origCanvas && ctx) {
            hookedSecondCanvas = true;
            HTMLCanvasElement.prototype.getContext = origGetContext;
            const origGetExt = ctx.getExtension.bind(ctx);
            let lostDuringSetup = false;
            ctx.getExtension = function (name) {
              if (!lostDuringSetup && name === "WEBGL_debug_renderer_info") {
                lostDuringSetup = true;
                ctx.getExtension = origGetExt;
                const loseExt = origGetExt("WEBGL_lose_context");
                if (loseExt) loseExt.loseContext();
                return null;
              }
              return origGetExt(name);
            };
          }
          return ctx;
        };
        ext1.loseContext();
        return true;
      });
      await pageMidSetup.waitForFunction(
        () =>
          window.__jenevelleV5State?.generation === 2 &&
          window.__jenevelleV5State?.backend === "static_checkpoint" &&
          window.__jenevelleV5State?.canvasMounted === false &&
          window.__jenevelleV5State?.livePixelsVerified === false,
        { timeout: 10000 },
      );
      await pageMidSetup.waitForTimeout(250);
      const midSetupFallbackSnap = await pageMidSetup.evaluate(() => {
        const pic = document.getElementById("static-checkpoint")?.closest("picture");
        const badge = document.querySelector(".jv-badge");
        const canvases = Array.from(document.querySelectorAll("canvas"));
        return {
          generation: window.__jenevelleV5State.generation,
          recoveryCount: window.__jenevelleV5State.recoveryCount,
          canvasCount: canvases.length,
          visibleCanvasBoxes: canvases.filter((c) => {
            const r = c.getBoundingClientRect();
            return r.width > 0 || r.height > 0;
          }).length,
          canvasMounted: window.__jenevelleV5State.canvasMounted,
          backend: window.__jenevelleV5State.backend,
          hardwareEvidenceClass: window.__jenevelleV5State.hardwareEvidenceClass,
          livePixelsVerified: window.__jenevelleV5State.livePixelsVerified,
          staticFallbackVisible: Boolean(pic && !pic.hidden),
          staticFallbackActive: window.__jenevelleV5State.staticFallbackActive,
          badgeVerdict: badge?.getAttribute("data-verdict") || "",
        };
      });
      await pageMidSetup.evaluate(() => {
        if (typeof window.__restoreMidSetupHook === "function") window.__restoreMidSetupHook();
      });
      await pageMidSetup.click("#btn-recover-context");
      await pageMidSetup.waitForFunction(
        () =>
          window.__jenevelleV5State?.generation === 3 &&
          window.__jenevelleV5State?.canvasMounted === true &&
          window.__jenevelleV5State?.backend === "webgl2_live" &&
          window.__jenevelleV5State?.livePixelsVerified === true,
        { timeout: 10000 },
      );
      const midSetupRecoveredSnap = await pageMidSetup.evaluate(() => {
        const pic = document.getElementById("static-checkpoint")?.closest("picture");
        const c = document.getElementById("scene-canvas");
        const gl = c ? c.getContext("webgl2") : null;
        const badge = document.querySelector(".jv-badge");
        return {
          generation: window.__jenevelleV5State.generation,
          recoveryCount: window.__jenevelleV5State.recoveryCount,
          canvasCount: document.querySelectorAll("canvas").length,
          canvasMounted: window.__jenevelleV5State.canvasMounted,
          staticFallbackVisible: Boolean(pic && !pic.hidden),
          staticFallbackActive: window.__jenevelleV5State.staticFallbackActive,
          backend: window.__jenevelleV5State.backend,
          hardwareEvidenceClass: window.__jenevelleV5State.hardwareEvidenceClass,
          observedClassificationOk: Boolean(window.__jenevelleV5State.observedClassification?.ok),
          contextLost: window.__jenevelleV5State.contextLost,
          isContextLost: gl ? gl.isContextLost() : true,
          livePixelsVerified: window.__jenevelleV5State.livePixelsVerified,
          nonBackgroundPixels: window.__jenevelleV5State.nonBackgroundPixels,
          pixelSha: window.__jenevelleV5State.lastPixelSha256,
          geometry_source: window.__jenevelleV5State.geometry_source,
          glb_triangle_count: window.__jenevelleV5State.glb_triangle_count,
          badgeVerdict: badge?.getAttribute("data-verdict") || "",
          badgeShape: badge?.getAttribute("data-shape") || "",
        };
      });
      await ctxMidSetup.close();

      const flavorMidSetupLossOk =
        midSetupTriggered === true &&
        midSetupFallbackSnap.generation === 2 &&
        midSetupFallbackSnap.canvasCount === 0 &&
        midSetupFallbackSnap.visibleCanvasBoxes === 0 &&
        midSetupFallbackSnap.canvasMounted === false &&
        midSetupFallbackSnap.backend === "static_checkpoint" &&
        midSetupFallbackSnap.hardwareEvidenceClass === "unknown" &&
        midSetupFallbackSnap.livePixelsVerified === false &&
        midSetupFallbackSnap.staticFallbackVisible === true &&
        midSetupFallbackSnap.staticFallbackActive === true &&
        midSetupFallbackSnap.badgeVerdict === "unknown" &&
        midSetupRecoveredSnap.generation === 3 &&
        midSetupRecoveredSnap.recoveryCount >= 1 &&
        midSetupRecoveredSnap.canvasCount === 1 &&
        midSetupRecoveredSnap.canvasMounted === true &&
        midSetupRecoveredSnap.staticFallbackVisible === false &&
        midSetupRecoveredSnap.staticFallbackActive === false &&
        midSetupRecoveredSnap.backend === "webgl2_live" &&
        midSetupRecoveredSnap.hardwareEvidenceClass !== "unknown" &&
        midSetupRecoveredSnap.observedClassificationOk === true &&
        midSetupRecoveredSnap.contextLost === false &&
        midSetupRecoveredSnap.isContextLost === false &&
        midSetupRecoveredSnap.livePixelsVerified === true &&
        midSetupRecoveredSnap.nonBackgroundPixels > 200 &&
        midSetupRecoveredSnap.pixelSha.length === 64 &&
        midSetupRecoveredSnap.geometry_source === "verified_glb" &&
        midSetupRecoveredSnap.glb_triangle_count === 60 &&
        midSetupRecoveredSnap.badgeVerdict === "passed" &&
        midSetupRecoveredSnap.badgeShape === "filled-circle";

      const flavorFallbackRetryOk =
        retryLossTriggered === true &&
        retryFallbackSnap.generation === 2 &&
        retryFallbackSnap.canvasCount === 0 &&
        retryFallbackSnap.canvasMounted === false &&
        retryFallbackSnap.backend === "static_checkpoint" &&
        retryFallbackSnap.hardwareEvidenceClass === "unknown" &&
        retryFallbackSnap.livePixelsVerified === false &&
        retryFallbackSnap.staticFallbackVisible === true &&
        retryFallbackSnap.staticFallbackActive === true &&
        retryFallbackSnap.badgeVerdict === "unknown" &&
        retryRecoveredSnap.generation === 3 &&
        retryRecoveredSnap.recoveryCount >= 1 &&
        retryRecoveredSnap.canvasCount === 1 &&
        retryRecoveredSnap.canvasMounted === true &&
        retryRecoveredSnap.staticFallbackVisible === false &&
        retryRecoveredSnap.staticFallbackActive === false &&
        retryRecoveredSnap.backend === "webgl2_live" &&
        retryRecoveredSnap.hardwareEvidenceClass !== "unknown" &&
        retryRecoveredSnap.observedClassificationOk === true &&
        retryRecoveredSnap.contextLost === false &&
        retryRecoveredSnap.isContextLost === false &&
        retryRecoveredSnap.livePixelsVerified === true &&
        retryRecoveredSnap.nonBackgroundPixels > 200 &&
        retryRecoveredSnap.pixelSha.length === 64 &&
        retryRecoveredSnap.geometry_source === "verified_glb" &&
        retryRecoveredSnap.glb_triangle_count === 60 &&
        retryRecoveredSnap.badgeVerdict === "passed" &&
        retryRecoveredSnap.badgeShape === "filled-circle";

      const flavorPlayOk =
        playRecBefore.canvasInstance === "2" &&
        playRecBefore.ariaPressed === "true" &&
        playRecBefore.playing === true &&
        playRecAfter.ariaPressed === "true" &&
        playRecAfter.playing === true &&
        playRecAfter.renderedFrames > playRecBefore.renderedFrames &&
        playRecAfter.frame !== playRecBefore.frame &&
        playRecAfter.pixelSha !== playRecBefore.pixelSha;
      const flavorLossOk =
        lossTriggered === true &&
        glLossBeforeTick.generation === glLossBefore.generation + 1 &&
        glLossBeforeTick.canvasInstance !== glLossBefore.canvasInstance &&
        glLossBeforeTick.isContextLost === false &&
        glLossBeforeTick.contextLossHandledCount >= glLossBefore.contextLossHandledCount + 1 &&
        glLossBeforeTick.lastLossTrigger === "webglcontextlost" &&
        glLossBeforeTick.lostCanvasLiveFramesRecorded === 0 &&
        glLossBeforeTick.livePixelsVerified === true &&
        glLossBeforeTick.geometry_source === "verified_glb" &&
        glLossBeforeTick.glb_triangle_count === 60 &&
        glLossBeforeTick.ariaPressed === "true" &&
        glLossBeforeTick.playing === true &&
        glLossAfterTick.isContextLost === false &&
        glLossAfterTick.livePixelsVerified === true &&
        glLossAfterTick.renderedFrames > glLossBeforeTick.renderedFrames &&
        glLossAfterTick.frame !== glLossBeforeTick.frame &&
        glLossAfterTick.pixelSha !== glLossBeforeTick.pixelSha;

      if (!flavorPlayOk) {
        activePlayRecoveryOk = false;
        violations.push(`${flavor} active-play recovery check failed: before=${JSON.stringify(playRecBefore)} after=${JSON.stringify(playRecAfter)}`);
      }
      if (!flavorLossOk) {
        webglContextLostRecoveryOk = false;
        violations.push(`${flavor} webglcontextlost recovery check failed: immediate=${JSON.stringify(glLossBeforeTick)} after=${JSON.stringify(glLossAfterTick)}`);
      }
      if (!flavorFallbackRetryOk) {
        fallbackRetryRecoveryOk = false;
        violations.push(`${flavor} static-fallback retry recovery check failed: fallback=${JSON.stringify(retryFallbackSnap)} recovered=${JSON.stringify(retryRecoveredSnap)}`);
      }
      if (!flavorMidSetupLossOk) {
        midSetupLossFallbackOk = false;
        violations.push(`${flavor} mid-setup context loss fallback check failed: fallback=${JSON.stringify(midSetupFallbackSnap)} recovered=${JSON.stringify(midSetupRecoveredSnap)}`);
      }
      recoveryChecks[flavor] = {
        active_play_recovery_ok: flavorPlayOk,
        webgl_context_lost_recovery_ok: flavorLossOk,
        fallback_retry_recovery_ok: flavorFallbackRetryOk,
        mid_setup_loss_fallback_ok: flavorMidSetupLossOk,
        webgl_loss_immediate: glLossBeforeTick,
        webgl_loss_after_650ms: glLossAfterTick,
        fallback_retry_fallback: retryFallbackSnap,
        fallback_retry_recovered: retryRecoveredSnap,
        mid_setup_loss_fallback: midSetupFallbackSnap,
        mid_setup_loss_recovered: midSetupRecoveredSnap,
      };
    }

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
      active_play_recovery: {
        ok: activePlayRecoveryOk,
        webgl_context_lost_recovery_ok: webglContextLostRecoveryOk,
        fallback_retry_recovery_ok: fallbackRetryRecoveryOk,
        mid_setup_loss_fallback_ok: midSetupLossFallbackOk,
        per_flavor: recoveryChecks,
      },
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

function loadRequirementsLedger(reqJsonPath) {
  const parsed = JSON.parse(fs.readFileSync(reqJsonPath, "utf8"));
  const requiredIds = [];
  const capabilityByReq = new Map();
  for (const r of parsed.requirements || []) {
    const id = String(r.id || "");
    const cap = Array.isArray(r.check) && r.check.length >= 3 ? String(r.check[2]) : "";
    if (id.length > 0) {
      requiredIds.push(id);
      capabilityByReq.set(id, cap);
    }
  }
  requiredIds.sort();
  return { requiredIds, capabilityByReq };
}

// Independent canonical ledger -> detached/repo receipt path mapping (`V5-R2-C01`).
// NEVER reads `expected_receipt_path` or `receipt_path` from the manifest to determine expectation!
function computeCanonicalExpectedReceiptPath(reqId, receiptsDir) {
  const isDetached =
    fs.existsSync(path.join(receiptsDir, "pre-cut-bughunt-probes.json")) ||
    fs.existsSync(path.join(receiptsDir, "release-evidence-manifest.json"));
  if (reqId === "SWB5-127") {
    return isDetached
      ? "pre-cut-bughunt-probes.json"
      : "receipts/jenevelle-v5/n10/pre-cut-bughunt-probes.json";
  }
  if (isDetached) {
    return fs.existsSync(path.join(receiptsDir, "v5-acceptance-sweep-r2.json"))
      ? "v5-acceptance-sweep-r2.json"
      : "v5-acceptance-sweep.json";
  }
  return "receipts/jenevelle-v5/n10/v5-acceptance-sweep.json";
}

function computeCanonicalBackingReceiptPath(reqId, capability, receiptsDir) {
  const isDetached =
    fs.existsSync(path.join(receiptsDir, "pre-cut-bughunt-probes.json")) ||
    fs.existsSync(path.join(receiptsDir, "release-evidence-manifest.json"));
  if (capability === "native-webgpu-hardware-pipeline") {
    return isDetached
      ? "win-brave-v5-webgpu-receipt.json"
      : "receipts/jenevelle-v5/n07/win-brave-v5-webgpu-receipt.json";
  }
  if (capability === "browserstack-cross-os-gpu-matrix") {
    return isDetached
      ? "browserstack-v5-matrix-receipt.json"
      : "receipts/jenevelle-v5/n08/browserstack-v5-matrix-receipt.json";
  }
  if (
    capability === "hdr-post-processing-and-lookdev" &&
    (reqId === "SWB5-068" || reqId === "SWB5-069" || reqId === "SWB5-070" || reqId === "SWB5-071")
  ) {
    return isDetached
      ? "lookdev-candidate-evaluation.json"
      : "tools/jenevelle-v5-lookdev/candidate-evaluation.json";
  }
  return null;
}

// Strictly extracts the matching individual requirement record from inside the parsed receipt bytes.
// NEVER falls back to top-level sweep `verdict` and NEVER trusts manifest-declared observed fields!
function extractRequirementRecordFromReceipt(receiptJson, reqId, expectedCapability, overrideRowIndex = null) {
  if (!receiptJson || typeof receiptJson !== "object") {
    return { ok: false, reason: "receipt_not_json_object" };
  }
  if (receiptJson.working_tree_dirty === true) {
    return { ok: false, reason: "dirty_receipt_forbidden" };
  }
  const rows = Array.isArray(receiptJson.requirement_records)
    ? receiptJson.requirement_records
    : Array.isArray(receiptJson.results)
      ? receiptJson.results
      : null;
  if (!rows) {
    return { ok: false, reason: "missing_requirement_records_array_in_receipt" };
  }
  let row = null;
  if (typeof overrideRowIndex === "number") {
    row = rows[overrideRowIndex] || null;
  } else {
    const matches = rows.filter((r) => r && r.requirement_id === reqId);
    if (matches.length === 0) {
      return { ok: false, reason: `missing_requirement_record_in_receipt:${reqId}` };
    }
    if (matches.length > 1) {
      return { ok: false, reason: `duplicate_requirement_record_in_receipt:${reqId}` };
    }
    row = matches[0];
  }
  if (!row || typeof row !== "object") {
    return { ok: false, reason: "requirement_record_not_object" };
  }
  const observedReqId = String(row.requirement_id || "");
  const observedCap = String(row.capability || "");
  const observedScope = String(row.scope || "");
  const observedVerdict = String(row.verdict || "");
  const observedTier = String(row.evidence_tier || row.tier || "");
  if (!observedReqId || !observedScope || !observedVerdict || !observedTier) {
    return {
      ok: false,
      reason: `incomplete_requirement_record_fields:${reqId}`,
    };
  }
  if (expectedCapability && observedReqId === reqId && observedCap !== expectedCapability) {
    return {
      ok: false,
      reason: `requirement_capability_mismatch:${reqId}:${observedCap}!=${expectedCapability}`,
    };
  }
  return {
    ok: true,
    row,
    observedRequirementId: observedReqId,
    observedCapability: observedCap,
    observedScope,
    observedVerdict,
    observedTier,
  };
}

export async function runSwb5127(opts = {}) {
  const renderTest = runMoonTest("hoskinson/jenevelle/v5_render", "js");
  const browserTest = runMoonTest("hoskinson/jenevelle/v5_browser", "js");
  const bridgeTest = runMoonTest("hoskinson/jenevelle/v5_browser/bridge", "js");

  // `V5-R3-H03`: Bind ALL release checks strictly to ONE clean live Git snapshot `(liveCommit, liveTree)`!
  const git = getGitTreeInfo(INTEGRATION_ROOT);
  const liveCommit = git.commit;
  const liveTree = git.tree;
  const liveDirty = Boolean(git.dirty);

  const receiptsDir = path.resolve(
    opts.receiptsDir ||
      process.env.JENEVELLE_EXTERNAL_RECEIPTS_DIR ||
      path.join(INTEGRATION_ROOT, "receipts/jenevelle-v5"),
  );
  const envExpectedTree = opts.expectedTree || process.env.JENEVELLE_EXPECTED_TREE || "";
  const envExpectedCommit = opts.expectedCommit || process.env.JENEVELLE_EXPECTED_COMMIT || "";
  const candidateTree = liveTree;

  const reqLedgerPath = path.join(INTEGRATION_ROOT, "openspec/changes/jenevelle-v5/requirements.json");
  const marsPath = path.join(INTEGRATION_ROOT, "openspec/changes/jenevelle-v5/obligations_v5.mars");
  const { requiredIds, capabilityByReq } = loadRequirementsLedger(reqLedgerPath);
  const ledgerScopes = parseObligationsMarsScopes(marsPath);

  const violations = [];
  if (opts && (opts.allowDirtyCheckout || opts.allowDirty)) {
    violations.push("dirty_checkout_override_forbidden");
  }
  if (liveDirty) {
    violations.push("live_git_working_tree_dirty_forbidden");
  }
  if (envExpectedTree && envExpectedTree !== liveTree) {
    violations.push(`expected_tree_differs_from_live_git:${envExpectedTree}!=${liveTree}`);
  }
  if (envExpectedCommit && envExpectedCommit !== liveCommit) {
    violations.push(`expected_commit_differs_from_live_git:${envExpectedCommit}!=${liveCommit}`);
  }
  if (requiredIds.length !== 62) {
    violations.push(`requirements.json parsed ${requiredIds.length} requirements (expected 62)`);
  }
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
    const allowedSchemas = new Set([
      "jenevelle-v5-release-evidence-manifest/1",
      "jenevelle-v5-release-evidence-manifest/2",
    ]);
    if (
      !allowedSchemas.has(parsedManifest.schema) ||
      !Array.isArray(parsedManifest.entries) ||
      parsedManifest.entries.length === 0
    ) {
      violations.push(`invalid or empty release evidence manifest at ${manifestPath}`);
    } else if (parsedManifest.working_tree_dirty !== false) {
      violations.push(`dirty manifest forbidden: ${manifestPath}`);
    } else if (String(parsedManifest.candidate_commit || "") !== liveCommit) {
      violations.push(
        `manifest_commit_mismatch:${String(parsedManifest.candidate_commit || "")}!=${liveCommit}`,
      );
    } else if (String(parsedManifest.candidate_tree || "") !== liveTree) {
      violations.push(
        `manifest_tree_mismatch:${String(parsedManifest.candidate_tree || "")}!=${liveTree}`,
      );
    } else {
      manifestEntries = parsedManifest.entries;
    }
  }

  // Cache rehashed bytes & parsed JSON per physical receipt file on disk
  const receiptCache = new Map();
  const loadAndRehashReceipt = (diskPath) => {
    if (receiptCache.has(diskPath)) return receiptCache.get(diskPath);
    const sha = sha256File(diskPath);
    const json = JSON.parse(fs.readFileSync(diskPath, "utf8"));
    const commit = String(json.candidate_commit || json.git_head || json.git?.commit || "");
    const tree = String(json.candidate_tree || json.git_tree || json.tree || json.git?.tree || "");
    const dirty = json.working_tree_dirty !== false;
    const rec = { diskPath, sha256: sha, json, commit, tree, dirty };
    receiptCache.set(diskPath, rec);
    return rec;
  };

  const verifiedItems = [];
  const receiptAuditRows = [];
  let firstRealReceiptAbs = null;
  let sweepReceiptCacheEntry = null;

  for (const entry of manifestEntries) {
    const reqId = String(entry.requirement_id || "");
    const ledgerExpectedScope = ledgerScopes.get(reqId);
    const expectedCap = capabilityByReq.get(reqId) || "";
    if (!ledgerExpectedScope || !expectedCap) {
      violations.push(`requirement ${reqId} not found in requirements.json / obligations_v5.mars`);
      continue;
    }
    // Independent canonical receipt path derived strictly from ledger (NEVER from manifest!)
    const canonicalExpectedPath = computeCanonicalExpectedReceiptPath(reqId, receiptsDir);
    const observedPath = String(entry.receipt_path || "");
    const diskPath = resolveReceiptFilePath(receiptsDir, observedPath);
    if (!diskPath || !fs.existsSync(diskPath)) {
      violations.push(`missing or unsafe receipt file for ${reqId}: ${observedPath}`);
      continue;
    }
    if (!firstRealReceiptAbs) firstRealReceiptAbs = diskPath;

    // Independently rehash raw receipt bytes on disk, bind commit/tree/clean to live Git, and parse individual row
    const cached = loadAndRehashReceipt(diskPath);
    if (cached.dirty) {
      violations.push(`dirty_receipt_forbidden:${reqId}:${observedPath}`);
      continue;
    }
    if (cached.commit !== liveCommit) {
      violations.push(`receipt_commit_mismatch:${reqId}:${observedPath}:${cached.commit}!=${liveCommit}`);
      continue;
    }
    if (cached.tree !== liveTree) {
      violations.push(`receipt_tree_mismatch:${reqId}:${observedPath}:${cached.tree}!=${liveTree}`);
      continue;
    }
    if (Array.isArray(cached.json.results) && !sweepReceiptCacheEntry) {
      sweepReceiptCacheEntry = cached;
    }
    const extracted = extractRequirementRecordFromReceipt(cached.json, reqId, expectedCap);
    if (!extracted.ok) {
      violations.push(`requirement-level extraction failed for ${reqId} in ${observedPath}: ${extracted.reason}`);
      continue;
    }

    // For SWB5-068..071 (lookdev), SWB5-081..088 (native), and SWB5-101..106 (cloud),
    // independently verify backing detached receipt bytes, commit, tree, clean flag, and bridge hash!
    const canonicalBackingPath = computeCanonicalBackingReceiptPath(reqId, expectedCap, receiptsDir);
    let backingVerified = true;
    let backingRehash = null;
    if (canonicalBackingPath) {
      const rowBackingPath = String(extracted.row.backing_receipt_path || "");
      const rowBackingSha = String(extracted.row.backing_receipt_sha256 || "");
      const backingDisk = resolveReceiptFilePath(receiptsDir, rowBackingPath);
      if (rowBackingPath !== canonicalBackingPath || !backingDisk || !fs.existsSync(backingDisk)) {
        backingVerified = false;
        violations.push(
          `backing receipt path mismatch or missing for ${reqId}: expected ${canonicalBackingPath}, got ${rowBackingPath}`,
        );
      } else {
        const bCached = loadAndRehashReceipt(backingDisk);
        backingRehash = bCached.sha256;
        const bDirty = bCached.dirty;
        const bCommitOk = bCached.commit === liveCommit;
        const bTreeOk = bCached.tree === liveTree;
        const bShaOk = rowBackingSha === bCached.sha256;
        const bBridgeSha = String(
          bCached.json.bridge_sha256 ||
            bCached.json.integrated_candidate_runtime?.compiled_bridge_artifact?.sha256 ||
            "",
        );
        const bBridgeOk =
          expectedCap !== "hdr-post-processing-and-lookdev" || bBridgeSha === bridgeMeta.sha256;
        const bVerdictOk =
          expectedCap === "browserstack-cross-os-gpu-matrix" || bCached.json.verdict === "passed";
        if (bDirty || !bCommitOk || !bTreeOk || !bShaOk || !bBridgeOk || !bVerdictOk) {
          backingVerified = false;
          violations.push(
            `backing receipt verification failed for ${reqId} (${rowBackingPath}): commitOk=${bCommitOk} treeOk=${bTreeOk} shaOk=${bShaOk} dirty=${bDirty} bridgeOk=${bBridgeOk} verdictOk=${bVerdictOk}`,
          );
        }
      }
    }

    const item = {
      requirement_id: reqId,
      observed_requirement_id: extracted.observedRequirementId,
      receipt_tree: cached.tree,
      expected_scope: ledgerExpectedScope,
      observed_scope: extracted.observedScope,
      observed_verdict: extracted.observedVerdict,
      claimed_verdict: String(entry.claimed_verdict || ""),
      observed_tier: extracted.observedTier,
      claimed_tier: String(entry.claimed_tier || ""),
      expected_receipt_path: canonicalExpectedPath,
      receipt_path: observedPath,
      declared_receipt_sha256: String(entry.declared_receipt_sha256 || ""),
      rehashed_receipt_sha256: cached.sha256,
    };
    verifiedItems.push(item);
    receiptAuditRows.push({
      requirement_id: reqId,
      observed_requirement_id: item.observed_requirement_id,
      expected_receipt_path_canonical: canonicalExpectedPath,
      receipt_path: observedPath,
      expected_scope_from_mars: ledgerExpectedScope,
      observed_scope_from_receipt_row: extracted.observedScope,
      observed_verdict_from_receipt_row: extracted.observedVerdict,
      receipt_tree: cached.tree,
      declared_receipt_sha256: item.declared_receipt_sha256,
      rehashed_receipt_sha256: cached.sha256,
      digest_matched: item.declared_receipt_sha256 === cached.sha256,
      backing_receipt_path: canonicalBackingPath,
      backing_receipt_sha256: backingRehash,
      backing_receipt_verified: backingVerified,
    });
  }

  // Execute the REAL compiled MoonBit `assemble_verified_release_evidence` over ALL 62 required ledger IDs!
  const assembledResult =
    verifiedItems.length > 0 && violations.length === 0
      ? JSON.parse(
          bridgeMod.v5_assemble_release_evidence_json(
            candidateTree,
            JSON.stringify(requiredIds),
            JSON.stringify(verifiedItems),
          ),
        )
      : { ok: false, reason: violations[0] || "no_verified_items" };

  if (
    assembledResult.ok !== true ||
    assembledResult.admitted_count !== requiredIds.length ||
    assembledResult.required_count !== requiredIds.length ||
    assembledResult.candidate_tree !== candidateTree
  ) {
    violations.push(
      `compiled assemble_verified_release_evidence rejected candidate manifest: ${JSON.stringify(assembledResult)}`,
    );
  }

  // Build exact-tree single-item and full-62 negative control baselines
  const ncBaseList =
    assembledResult.ok === true && verifiedItems.length === requiredIds.length
      ? verifiedItems
      : requiredIds.map((rid) => ({
          requirement_id: rid,
          observed_requirement_id: rid,
          receipt_tree: candidateTree,
          expected_scope: ledgerScopes.get(rid) || "implementation",
          observed_scope: "implementation",
          observed_verdict: "passed",
          claimed_verdict: "passed",
          observed_tier: "L0",
          claimed_tier: "L0",
          expected_receipt_path: computeCanonicalExpectedReceiptPath(rid, receiptsDir),
          receipt_path: computeCanonicalExpectedReceiptPath(rid, receiptsDir),
          declared_receipt_sha256: "a".repeat(64),
          rehashed_receipt_sha256: "a".repeat(64),
        }));
  const baseSingle = ncBaseList[0];
  const singleReqJson = JSON.stringify([baseSingle.requirement_id]);
  const allReqJson = JSON.stringify(requiredIds);

  // NC-1: Duplicate requirement_id (62 items with SWB5-001 duplicated) -> duplicate_requirement_id
  const dupBatch = [ncBaseList[0], ncBaseList[0], ...ncBaseList.slice(2)];
  const ncDupRes = JSON.parse(
    bridgeMod.v5_assemble_release_evidence_json(candidateTree, allReqJson, JSON.stringify(dupBatch)),
  );
  // NC-2: Missing ledger requirement (61 of 62 items) -> missing_ledger_requirement
  const missingBatch = ncBaseList.slice(0, ncBaseList.length - 1);
  const ncMissingRes = JSON.parse(
    bridgeMod.v5_assemble_release_evidence_json(candidateTree, allReqJson, JSON.stringify(missingBatch)),
  );
  // NC-3: Unexpected / extra requirement ID not in ledger -> unexpected_requirement_id
  const ncUnexpectedRes = JSON.parse(
    bridgeMod.v5_assemble_release_evidence_json(
      candidateTree,
      singleReqJson,
      JSON.stringify([baseSingle, { ...baseSingle, requirement_id: "SWB5-999", observed_requirement_id: "SWB5-999" }]),
    ),
  );
  // NC-4: Individual requirement row verdict flipped to `failed` INSIDE parsed sweep while top-level verdict stays `passed`!
  const fakeSweepDoc = sweepReceiptCacheEntry
    ? JSON.parse(JSON.stringify(sweepReceiptCacheEntry.json))
    : {
        verdict: "passed",
        working_tree_dirty: false,
        results: [
          {
            requirement_id: "SWB5-001",
            capability: "pbr-materials-and-extensions",
            scope: "implementation",
            verdict: "passed",
            evidence_tier: "L0",
          },
        ],
      };
  fakeSweepDoc.verdict = "passed";
  const row001 = fakeSweepDoc.results.find((r) => r.requirement_id === "SWB5-001");
  if (row001) row001.verdict = "failed";
  const ncFlipExtracted = extractRequirementRecordFromReceipt(
    fakeSweepDoc,
    "SWB5-001",
    "pbr-materials-and-extensions",
  );
  const item001 = ncBaseList.find((x) => x.requirement_id === "SWB5-001") || baseSingle;
  const ncRowFlipRes = ncFlipExtracted.ok
    ? JSON.parse(
        bridgeMod.v5_assemble_release_evidence_json(
          candidateTree,
          JSON.stringify(["SWB5-001"]),
          JSON.stringify([
            {
              ...item001,
              observed_requirement_id: ncFlipExtracted.observedRequirementId,
              observed_scope: ncFlipExtracted.observedScope,
              observed_verdict: ncFlipExtracted.observedVerdict,
              claimed_verdict: "passed",
            },
          ]),
        ),
      )
    : { ok: false, reason: "extraction_failed" };

  // NC-5: Substituted requirement row (`SWB5-001` row supplied under `SWB5-002`) -> requirement_id_mismatch
  const item002 = ncBaseList.find((x) => x.requirement_id === "SWB5-002") || baseSingle;
  const ncSubRowRes = JSON.parse(
    bridgeMod.v5_assemble_release_evidence_json(
      candidateTree,
      JSON.stringify(["SWB5-002"]),
      JSON.stringify([{ ...item002, observed_requirement_id: "SWB5-001" }]),
    ),
  );

  // NC-6: On-disk tampered receipt bytes rehashed -> receipt_digest_mismatch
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
      singleReqJson,
      JSON.stringify([{ ...baseSingle, rehashed_receipt_sha256: tamperedRehash }]),
    ),
  );
  // NC-7: Unmapped/wrong observed receipt path vs independent canonical path -> receipt_path_mismatch
  const ncPathRes = JSON.parse(
    bridgeMod.v5_assemble_release_evidence_json(
      candidateTree,
      singleReqJson,
      JSON.stringify([{ ...baseSingle, receipt_path: "unmapped-wrong-receipt.json" }]),
    ),
  );
  // NC-8: Model scope closing implementation requirement -> scope_mismatch
  const ncScopeRes = JSON.parse(
    bridgeMod.v5_assemble_release_evidence_json(
      candidateTree,
      singleReqJson,
      JSON.stringify([{ ...baseSingle, expected_scope: "implementation", observed_scope: "model" }]),
    ),
  );
  // NC-9: Tree mismatch -> tree_mismatch_or_invalid
  const ncTreeRes = JSON.parse(
    bridgeMod.v5_assemble_release_evidence_json(
      candidateTree,
      singleReqJson,
      JSON.stringify([{ ...baseSingle, receipt_tree: "0".repeat(40) }]),
    ),
  );
  // NC-10: Verdict inflation unknown -> passed -> verdict_inflation_or_mismatch
  const ncInflateRes = JSON.parse(
    bridgeMod.v5_assemble_release_evidence_json(
      candidateTree,
      singleReqJson,
      JSON.stringify([{ ...baseSingle, observed_verdict: "unknown", claimed_verdict: "passed" }]),
    ),
  );
  // NC-11: Bounded proved@L1 & tier upgrade L0->L2
  const ncBoundedProvedRes = JSON.parse(
    bridgeMod.v5_assemble_release_evidence_json(
      candidateTree,
      singleReqJson,
      JSON.stringify([
        {
          ...baseSingle,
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
      singleReqJson,
      JSON.stringify([{ ...baseSingle, observed_tier: "L0", claimed_tier: "L2" }]),
    ),
  );

  const negativeControls = {
    duplicate_requirement_id_rejected: ncDupRes.ok === false && ncDupRes.reason === "duplicate_requirement_id",
    missing_ledger_requirement_rejected: ncMissingRes.ok === false && ncMissingRes.reason === "missing_ledger_requirement",
    unexpected_requirement_id_rejected: ncUnexpectedRes.ok === false && ncUnexpectedRes.reason === "unexpected_requirement_id",
    individual_row_verdict_flip_rejected:
      ncRowFlipRes.ok === false && ncRowFlipRes.reason === "verdict_inflation_or_mismatch",
    substituted_requirement_row_rejected:
      ncSubRowRes.ok === false && ncSubRowRes.reason === "requirement_id_mismatch",
    tampered_receipt_bytes_rejected: ncTamperRes.ok === false && ncTamperRes.reason === "receipt_digest_mismatch",
    receipt_path_mismatch_rejected: ncPathRes.ok === false && ncPathRes.reason === "receipt_path_mismatch",
    model_scope_closing_implementation_rejected: ncScopeRes.ok === false && ncScopeRes.reason === "scope_mismatch",
    tree_mismatch_rejected: ncTreeRes.ok === false && ncTreeRes.reason === "tree_mismatch_or_invalid",
    hardware_unknown_promoted_to_passed_rejected:
      ncInflateRes.ok === false && ncInflateRes.reason === "verdict_inflation_or_mismatch",
    bounded_promoted_to_proved_rejected:
      ncBoundedProvedRes.ok === false && ncBoundedProvedRes.reason === "proved_below_l2_forbidden",
    tier_upgrade_rejected:
      ncTierUpgradeRes.ok === false && ncTierUpgradeRes.reason === "evidence_tier_upgrade_forbidden",
  };

  if (!Object.values(negativeControls).every(Boolean)) {
    violations.push(`one or more compiled-MoonBit negative controls failed: ${JSON.stringify(negativeControls)}`);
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
    requirements_ledger_count: requiredIds.length,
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
      ...negativeControls,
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
  let expectedCommit = null;
  let manifestPath = null;
  let bridgePath = null;
  for (let i = 0; i < args.length; i += 1) {
    const a = args[i];
    if ((a === "--check" || a === "--req") && args[i + 1]) req = args[++i];
    else if (a === "--browser" && args[i + 1]) browser = args[++i];
    else if (a === "--out" && args[i + 1]) outFile = args[++i];
    else if (a === "--receipts-dir" && args[i + 1]) receiptsDir = args[++i];
    else if (a === "--expected-tree" && args[i + 1]) expectedTree = args[++i];
    else if (a === "--expected-commit" && args[i + 1]) expectedCommit = args[++i];
    else if (a === "--manifest" && args[i + 1]) manifestPath = args[++i];
    else if (a === "--bridge" && args[i + 1]) bridgePath = args[++i];
    else if (a === "--json") jsonOut = true;
    else {
      console.error(`Unsupported or disallowed argument: ${a}`);
      process.exit(64);
    }
  }

  const swb127Opts = { receiptsDir, expectedTree, expectedCommit, manifestPath, bridgePath };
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
