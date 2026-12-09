#!/usr/bin/env node
// Integrated 10-Package Candidate Live Browser Verifier
// (`V5-R1-H01`, `V5-R1-H02`, `V5-R1-C01`, `V5-R2-C01`, `V5-R2-H01`, `V5-R2-H02`, `V5-R2-M01`,
//  `V5-R3-H01`, `V5-R3-H02`).
// Exercises BOTH unmodified `/app_fast` and `/app_baseline` routes directly through the shared
// strict-CSP server (`server.mjs`, ZERO `extraRoutes`, ZERO `page.evaluate(() => import(...))`
// bypasses!):
//   1. Confirms the deferred compiled bridge on disk matches a freshly built `v5_browser/bridge`
//      byte-for-byte (SHA-256 parity).
//   2. Verifies `?deferTrigger=0` cold pre-hydration fetches ZERO deferred/manifest/GLB assets and
//      mounts 0 `<canvas>` elements while displaying `#static-checkpoint`.
//   3. Loads normal unmodified `/app_fast` and `/app_baseline`, verifies post-hydration manifest &
//      all 8 deferred modules (including compiled `v5-browser-bridge.<sha256>.mjs`) + GLB fetch,
//      confirms pure unobserved planning stayed `"unknown"` (`V5-R1-H02`), confirms real decoded
//      60-triangle skinned GLB geometry (`geometry_source === "verified_glb"`, 120 verts, 5 joints,
//      `Act_WalkCycle01` — `V5-R2-H01`), confirms `<canvas id="scene-canvas">` replaces
//      `#static-checkpoint`, verifies real WebGL2 shaded pixels + observed `"webgl2_fallback"`,
//      clicks `#btn-step-next` verifying Frame 0 -> Frame 1 pixel SHA-256 AND `joint_pose_digest`
//      change visibly, exercises:
//        (a) active-play button recovery (`V5-R2-M01`),
//        (b) real browser `WEBGL_lose_context.loseContext()` event recovery (`V5-R3-H01`: caught
//            `webglcontextlost`, 0 live frames on lost canvas, fresh non-lost replacement canvas,
//            real 60-tri GLB pixels & playback advancing!), and
//        (c) paused button recovery (paused frame stays frozen).
//   4. Verifies `?forceStaticFallback=1` keeps `#static-checkpoint` visible with 0 `<canvas>` and
//      `hardwareEvidenceClass === "unknown"`.
//   5. Runs detached exact-tree compiled `v5_admit_evidence_json` / `v5_assemble_release_evidence_json`
//      controls (`V5-R2-H02`, `V5-R3-H02`) strictly FAIL-CLOSED when `JENEVELLE_EXTERNAL_RECEIPTS_DIR`
//      is absent, nonexistent, dirty, or mismatched against live Git `(liveCommit, liveTree)`.
//      NEVER synthesizes a passing positive receipt on the fly!

import { execFileSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import {
  INTEGRATION_ROOT,
  JENEVELLE_LIB_DIR,
  REAL_GLB_PATH,
  brotliQ11W22Size,
  getGitTreeInfo,
  installPageTelemetry,
  launchBrowser,
  sha256Buf,
  sha256File,
} from "../browser-harness.mjs";
import { startServer } from "../server.mjs";

const SHIPPED_DEFERRED_BRIDGE = path.join(
  INTEGRATION_ROOT,
  "tools/jenevelle-v5-qa/integration/deferred/v5-browser-bridge.mjs",
);

export function ensureBridgeMatchesCompiledOutput(bridgeJsPath) {
  let compiledPath = bridgeJsPath;
  let scratchToClean = null;
  if (!compiledPath || !fs.existsSync(compiledPath)) {
    scratchToClean = `/home/charl/.cache/ai-scratch/v5-verify-bridge-${process.pid}`;
    fs.mkdirSync(scratchToClean, { recursive: true });
    execFileSync(
      "moon",
      ["build", "--frozen", "--release", "--target", "js", "--target-dir", scratchToClean, "v5_browser/bridge"],
      { cwd: JENEVELLE_LIB_DIR, stdio: ["ignore", "pipe", "pipe"] },
    );
    compiledPath = path.join(scratchToClean, "js/release/build/v5_browser/bridge/bridge.js");
  }
  try {
    if (!fs.existsSync(SHIPPED_DEFERRED_BRIDGE)) {
      throw new Error(`Missing shipped deferred compiled bridge: ${SHIPPED_DEFERRED_BRIDGE}`);
    }
    const compiledBuf = fs.readFileSync(compiledPath);
    const shippedBuf = fs.readFileSync(SHIPPED_DEFERRED_BRIDGE);
    const compiledSha = sha256Buf(compiledBuf);
    const shippedSha = sha256Buf(shippedBuf);
    if (compiledSha !== shippedSha) {
      throw new Error(
        `Shipped deferred bridge SHA-256 drift: shipped=${shippedSha} != compiled=${compiledSha}`,
      );
    }
    return {
      shippedPath: SHIPPED_DEFERRED_BRIDGE,
      rawBytes: shippedBuf.byteLength,
      brotliBytes: brotliQ11W22Size(shippedBuf),
      sha256: shippedSha,
    };
  } finally {
    if (scratchToClean) {
      fs.rmSync(scratchToClean, { recursive: true, force: true });
    }
  }
}

// Strict fail-closed detached receipt resolver (`V5-R3-H02`, `V5-R5-H01`):
// NEVER synthesizes a passing positive receipt when detached input is absent or invalid,
// and UNCONDITIONALLY refuses dirty live checkouts even when detached receipts are intact!
function resolveDetachedBaselineReceiptFailClosed(liveCommit, liveTree, liveDirty, opts = {}) {
  if (liveDirty) {
    return { ok: false, reason: "live_git_working_tree_dirty_forbidden" };
  }
  const envTree = opts.expectedTree || process.env.JENEVELLE_EXPECTED_TREE || "";
  if (envTree && envTree !== liveTree) {
    return { ok: false, reason: `expected_tree_differs_from_live_git:${envTree}!=${liveTree}` };
  }
  const envCommit = opts.expectedCommit || process.env.JENEVELLE_EXPECTED_COMMIT || "";
  if (envCommit && envCommit !== liveCommit) {
    return { ok: false, reason: `expected_commit_differs_from_live_git:${envCommit}!=${liveCommit}` };
  }

  const extDir = opts.receiptsDir || process.env.JENEVELLE_EXTERNAL_RECEIPTS_DIR || "";
  if (!extDir || !fs.existsSync(extDir) || !fs.statSync(extDir).isDirectory()) {
    return { ok: false, reason: "detached_receipt_dir_missing" };
  }

  const resolvedExtDir = path.resolve(extDir);
  const manifestAbs = path.join(resolvedExtDir, "release-evidence-manifest.json");
  if (!fs.existsSync(manifestAbs)) {
    return { ok: false, reason: "detached_manifest_missing" };
  }
  const manifestJson = JSON.parse(fs.readFileSync(manifestAbs, "utf8"));
  if (manifestJson.working_tree_dirty !== false) {
    return { ok: false, reason: "detached_manifest_dirty" };
  }
  if (String(manifestJson.candidate_commit || "") !== liveCommit) {
    return { ok: false, reason: "detached_manifest_commit_mismatch" };
  }
  if (String(manifestJson.candidate_tree || "") !== liveTree) {
    return { ok: false, reason: "detached_manifest_tree_mismatch" };
  }

  const receiptRel = "pre-cut-bughunt-probes.json";
  const receiptAbs = path.join(resolvedExtDir, receiptRel);
  if (!fs.existsSync(receiptAbs)) {
    return { ok: false, reason: "detached_receipt_missing" };
  }
  const parsed = JSON.parse(fs.readFileSync(receiptAbs, "utf8"));
  const rCommit = String(parsed.candidate_commit || parsed.git_head || "");
  const rTree = String(parsed.candidate_tree || parsed.git_tree || parsed.tree || "");
  if (parsed.working_tree_dirty !== false) {
    return { ok: false, reason: "detached_receipt_dirty" };
  }
  if (rCommit !== liveCommit) {
    return { ok: false, reason: "detached_receipt_commit_mismatch" };
  }
  if (rTree !== liveTree) {
    return { ok: false, reason: "detached_receipt_tree_mismatch" };
  }
  const records = Array.isArray(parsed.requirement_records) ? parsed.requirement_records : [];
  const row127 = records.find((r) => r && r.requirement_id === "SWB5-127");
  if (!row127) {
    return { ok: false, reason: "detached_receipt_missing_swb5_127_record" };
  }
  return {
    ok: true,
    source: "external_detached_dir",
    receiptPath: receiptRel,
    receiptAbs,
    receiptSha256: sha256File(receiptAbs),
    receiptCommit: rCommit,
    receiptTree: rTree,
    requirementId: String(row127.requirement_id),
    observedScope: String(row127.scope || ""),
    observedVerdict: String(row127.verdict || ""),
    observedTier: String(row127.evidence_tier || row127.tier || ""),
  };
}

export async function verifyCompiledCandidateInBrowser(
  bridgeJsPath = null,
  browserName = "chromium",
  opts = {},
) {
  const bridgeMeta = ensureBridgeMatchesCompiledOutput(bridgeJsPath);
  const git = getGitTreeInfo(INTEGRATION_ROOT);
  const liveCommit = git.commit;
  const liveTree = git.tree;
  const liveDirty = Boolean(git.dirty);
  const expectedGlbSha = sha256File(REAL_GLB_PATH);

  // Unmodified shared server: ZERO extraRoutes!
  const srv = await startServer(0);
  const launched = await launchBrowser(browserName);
  try {
    const perFlavor = {};
    const violations = [];

    for (const flavor of ["app_fast", "app_baseline"]) {
      const route = flavor === "app_fast" ? "/app_fast" : "/app_baseline";

      // 1. Pre-hydration cold check (`?deferTrigger=0`): zero deferred/manifest/GLB requests, 0 canvas
      const ctxCold = await launched.browser.newContext({ viewport: { width: 1280, height: 720 } });
      const pageCold = await ctxCold.newPage();
      const telCold = await installPageTelemetry(pageCold, { engine: launched.engine });
      await pageCold.goto(`${srv.baseUrl}${route}?deferTrigger=0`, { waitUntil: "load" });
      await pageCold.waitForFunction(
        () => Boolean(window.__jenevelleV5State?.markMap?.controls_hydrated !== undefined),
        { timeout: 10000 },
      );
      await telCold.drainCspEvents();
      const coldReqs = telCold.requests.map((r) => new URL(r.url).pathname);
      const coldDeferredOrGlb = coldReqs.filter(
        (p) => p.includes("/deferred/") || p.includes("/manifest-") || p.endsWith(".glb"),
      );
      const coldCanvasCount = await pageCold.locator("canvas").count();
      await ctxCold.close();

      // 2. Normal unmodified route: live post-hydration activation of real 60-tri skinned GLB,
      //    Step Frame diff, active-play button recovery (`V5-R2-M01`), real browser `WEBGL_lose_context`
      //    event recovery (`V5-R3-H01`), AND paused button recovery!
      const ctx = await launched.browser.newContext({ viewport: { width: 1280, height: 720 } });
      const page = await ctx.newPage();
      const tel = await installPageTelemetry(page, { engine: launched.engine });

      await page.goto(`${srv.baseUrl}${route}`, { waitUntil: "load" });
      await page.waitForFunction(
        () =>
          Boolean(window.__jenevelleV5State?.markMap?.deferred_bootstrap_admitted !== undefined) &&
          Boolean(window.__jenevelleV5State?.markMap?.deferred_renderer_activated !== undefined) &&
          Boolean(window.__jenevelleV5State?.workerReady),
        { timeout: 15000 },
      );

      const frame0Snap = await page.evaluate(() => {
        const s = window.__jenevelleV5State;
        const canvas = document.getElementById("scene-canvas");
        const pic = document.getElementById("static-checkpoint")?.closest("picture");
        return {
          state: s,
          canvasCount: document.querySelectorAll("canvas").length,
          canvasWidth: canvas ? canvas.width : 0,
          canvasHeight: canvas ? canvas.height : 0,
          canvasInstance: canvas ? canvas.getAttribute("data-canvas-instance") : null,
          canvasGeomSource: canvas ? canvas.getAttribute("data-geometry-source") : null,
          staticPictureHidden: Boolean(pic && pic.hidden),
        };
      });

      // Real DOM click on `#btn-step-next`: Frame 0 -> Frame 1 with live pixel + joint pose diff
      await page.click("#btn-step-next");
      await page.waitForFunction(() => window.__jenevelleV5State?.lastRenderedFrame === 1, {
        timeout: 10000,
      });
      const frame1Snap = await page.evaluate(() => ({
        frame: window.__jenevelleV5State.frame,
        lastRenderedFrame: window.__jenevelleV5State.lastRenderedFrame,
        pixelSha256: window.__jenevelleV5State.lastPixelSha256,
        jointPoseDigest: window.__jenevelleV5State.joint_pose_digest,
        sampledTimeS: window.__jenevelleV5State.sampled_time_s,
        nonBackgroundPixels: window.__jenevelleV5State.nonBackgroundPixels,
        livePixelsVerified: window.__jenevelleV5State.livePixelsVerified,
      }));

      // (a) Active-play button recovery (`V5-R2-M01`): Play -> frame >= 3 -> Recover Context
      await page.click("#btn-play-toggle");
      await page.waitForFunction(
        () => window.__jenevelleV5State?.playing === true && window.__jenevelleV5State?.frame >= 3,
        { timeout: 10000 },
      );
      await page.click("#btn-recover-context");
      await page.waitForFunction(
        () => window.__jenevelleV5State?.generation === 2 && window.__jenevelleV5State?.recoveryCount === 1,
        { timeout: 10000 },
      );
      const activeRecImmediate = await page.evaluate(() => {
        const canvas = document.getElementById("scene-canvas");
        return {
          generation: window.__jenevelleV5State.generation,
          recoveryCount: window.__jenevelleV5State.recoveryCount,
          canvasCount: document.querySelectorAll("canvas").length,
          canvasInstance: canvas ? canvas.getAttribute("data-canvas-instance") : null,
          activeElementId: document.activeElement?.id || "",
          playAriaPressed: document.getElementById("btn-play-toggle")?.getAttribute("aria-pressed") || "",
          playing: window.__jenevelleV5State.playing,
          frame: window.__jenevelleV5State.frame,
          renderedFrames: window.__jenevelleV5State.renderedFrames,
          pixelSha256: window.__jenevelleV5State.lastPixelSha256,
          jointPoseDigest: window.__jenevelleV5State.joint_pose_digest,
          alertText: (document.getElementById("v5-alert-text")?.textContent || "").trim(),
          lastRecovery: window.__jenevelleV5State.lastRecovery,
          livePixelsVerified: window.__jenevelleV5State.livePixelsVerified,
        };
      });

      await page.waitForTimeout(650);
      const activeRecLater = await page.evaluate(() => ({
        playAriaPressed: document.getElementById("btn-play-toggle")?.getAttribute("aria-pressed") || "",
        playing: window.__jenevelleV5State.playing,
        frame: window.__jenevelleV5State.frame,
        renderedFrames: window.__jenevelleV5State.renderedFrames,
        pixelSha256: window.__jenevelleV5State.lastPixelSha256,
        jointPoseDigest: window.__jenevelleV5State.joint_pose_digest,
      }));

      // (b) Real browser `WEBGL_lose_context.loseContext()` event test (`V5-R3-H01`) while actively playing!
      const glLossBefore = await page.evaluate(() => ({
        generation: window.__jenevelleV5State.generation,
        canvasInstance: document.getElementById("scene-canvas")?.getAttribute("data-canvas-instance") || "",
        contextLossHandledCount: window.__jenevelleV5State.contextLossHandledCount,
      }));
      const lossTriggered = await page.evaluate(() => {
        const c = document.getElementById("scene-canvas");
        const gl = c ? c.getContext("webgl2") : null;
        const ext = gl ? gl.getExtension("WEBGL_lose_context") : null;
        if (!ext) return false;
        ext.loseContext();
        return true;
      });
      await page.waitForFunction(
        (prevGen) =>
          window.__jenevelleV5State?.generation === prevGen + 1 &&
          window.__jenevelleV5State?.contextLossHandledCount >= 1 &&
          window.__jenevelleV5State?.contextLost === false &&
          window.__jenevelleV5State?.livePixelsVerified === true,
        glLossBefore.generation,
        { timeout: 10000 },
      );
      const glLossImmediate = await page.evaluate(() => {
        const c = document.getElementById("scene-canvas");
        const gl = c ? c.getContext("webgl2") : null;
        return {
          generation: window.__jenevelleV5State.generation,
          recoveryCount: window.__jenevelleV5State.recoveryCount,
          canvasInstance: c ? c.getAttribute("data-canvas-instance") : "",
          isContextLost: gl ? gl.isContextLost() : true,
          contextLossHandledCount: window.__jenevelleV5State.contextLossHandledCount,
          lastLossTrigger: window.__jenevelleV5State.lastLossTrigger,
          lostCanvasLiveFramesRecorded: window.__jenevelleV5State.lostCanvasLiveFramesRecorded,
          livePixelsVerified: window.__jenevelleV5State.livePixelsVerified,
          geometry_source: window.__jenevelleV5State.geometry_source,
          glb_triangle_count: window.__jenevelleV5State.glb_triangle_count,
          playAriaPressed: document.getElementById("btn-play-toggle")?.getAttribute("aria-pressed") || "",
          playing: window.__jenevelleV5State.playing,
          frame: window.__jenevelleV5State.frame,
          renderedFrames: window.__jenevelleV5State.renderedFrames,
          pixelSha256: window.__jenevelleV5State.lastPixelSha256,
          jointPoseDigest: window.__jenevelleV5State.joint_pose_digest,
        };
      });
      await page.waitForTimeout(650);
      const glLossLater = await page.evaluate(() => {
        const c = document.getElementById("scene-canvas");
        const gl = c ? c.getContext("webgl2") : null;
        return {
          isContextLost: gl ? gl.isContextLost() : true,
          livePixelsVerified: window.__jenevelleV5State.livePixelsVerified,
          playAriaPressed: document.getElementById("btn-play-toggle")?.getAttribute("aria-pressed") || "",
          playing: window.__jenevelleV5State.playing,
          frame: window.__jenevelleV5State.frame,
          renderedFrames: window.__jenevelleV5State.renderedFrames,
          pixelSha256: window.__jenevelleV5State.lastPixelSha256,
          jointPoseDigest: window.__jenevelleV5State.joint_pose_digest,
        };
      });

      // (c) Paused button recovery: pause playback, trigger recovery (gen 3 -> 4), verify paused frame stays frozen
      await page.click("#btn-play-toggle");
      await page.waitForFunction(() => window.__jenevelleV5State?.playing === false, { timeout: 5000 });
      const genBeforePausedRec = await page.evaluate(() => window.__jenevelleV5State.generation);
      await page.click("#btn-recover-context");
      await page.waitForFunction(
        (prevGen) => window.__jenevelleV5State?.generation === prevGen + 1,
        genBeforePausedRec,
        { timeout: 10000 },
      );
      const pausedRecImmediate = await page.evaluate(() => ({
        playAriaPressed: document.getElementById("btn-play-toggle")?.getAttribute("aria-pressed") || "",
        playing: window.__jenevelleV5State.playing,
        frame: window.__jenevelleV5State.frame,
        renderedFrames: window.__jenevelleV5State.renderedFrames,
        canvasInstance: document.getElementById("scene-canvas")?.getAttribute("data-canvas-instance") || null,
      }));
      await page.waitForTimeout(300);
      const pausedRecLater = await page.evaluate(() => ({
        playAriaPressed: document.getElementById("btn-play-toggle")?.getAttribute("aria-pressed") || "",
        playing: window.__jenevelleV5State.playing,
        frame: window.__jenevelleV5State.frame,
        renderedFrames: window.__jenevelleV5State.renderedFrames,
      }));

      await tel.drainCspEvents();
      const fetchedPaths = Array.from(new Set(tel.requests.map((r) => new URL(r.url).pathname))).sort();
      await ctx.close();

      // 3. Static fallback control (`?forceStaticFallback=1`)
      const ctxFb = await launched.browser.newContext({ viewport: { width: 1280, height: 720 } });
      const pageFb = await ctxFb.newPage();
      const telFb = await installPageTelemetry(pageFb, { engine: launched.engine });
      await pageFb.goto(`${srv.baseUrl}${route}?forceStaticFallback=1`, { waitUntil: "load" });
      await pageFb.waitForFunction(
        () => Boolean(window.__jenevelleV5State?.markMap?.deferred_renderer_activated !== undefined),
        { timeout: 10000 },
      );
      await telFb.drainCspEvents();
      const fbSnap = await pageFb.evaluate(() => {
        const pic = document.getElementById("static-checkpoint")?.closest("picture");
        return {
          backend: window.__jenevelleV5State.backend,
          hardwareEvidenceClass: window.__jenevelleV5State.hardwareEvidenceClass,
          canvasCount: document.querySelectorAll("canvas").length,
          staticPictureVisible: Boolean(pic && !pic.hidden),
          alertText: (document.getElementById("v5-alert-text")?.textContent || "").trim(),
        };
      });
      await ctxFb.close();

      // 3b. Static-fallback -> successful-retry recovery control (`V5-R4-M01`):
      // Force first replacement `getContext("webgl2")` after real `WEBGL_lose_context` to return `null`
      // (gen 2 enters `static_checkpoint`), then unblock and click `#btn-recover-context` -> gen 3
      // MUST hide static fallback and restore `canvasMounted`, `backend="webgl2_live"`, and live classification!
      const ctxRetry = await launched.browser.newContext({ viewport: { width: 1280, height: 720 } });
      const pageRetry = await ctxRetry.newPage();
      const telRetry = await installPageTelemetry(pageRetry, { engine: launched.engine });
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
      await telRetry.drainCspEvents();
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
          pixelSha256: window.__jenevelleV5State.lastPixelSha256,
          geometry_source: window.__jenevelleV5State.geometry_source,
          glb_triangle_count: window.__jenevelleV5State.glb_triangle_count,
          badgeVerdict: badge?.getAttribute("data-verdict") || "",
          badgeShape: badge?.getAttribute("data-shape") || "",
        };
      });
      await ctxRetry.close();

      // 3c. Mid-setup real WebGL2 context loss control (`V5-R5-M01`):
      // Trigger real `WEBGL_lose_context` on gen 1, then allow gen 2 to allocate its REAL WebGL2
      // context and lose it DURING pipeline setup (after allocation & listener attach, before first draw!).
      // Verify gen 2 disposes the lost canvas (`canvasCount === 0`, ZERO orphaned layout box and ZERO
      // stray auto-recovery to gen 3 after 250ms), and `#btn-recover-context` restores gen 3 live cleanly!
      const ctxMidSetup = await launched.browser.newContext({ viewport: { width: 1280, height: 720 } });
      const pageMidSetup = await ctxMidSetup.newPage();
      const telMidSetup = await installPageTelemetry(pageMidSetup, { engine: launched.engine });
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
      // Wait 250ms to confirm no stale `webglcontextlost` listener fires and spuriously advances gen 2 -> gen 3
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
      await telMidSetup.drainCspEvents();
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
          pixelSha256: window.__jenevelleV5State.lastPixelSha256,
          geometry_source: window.__jenevelleV5State.geometry_source,
          glb_triangle_count: window.__jenevelleV5State.glb_triangle_count,
          badgeVerdict: badge?.getAttribute("data-verdict") || "",
          badgeShape: badge?.getAttribute("data-shape") || "",
        };
      });
      await ctxMidSetup.close();

      // 3d. Initial WebGL2 unavailable -> `#btn-recover-context` live recovery + failed-retry stays wired (`V5-R6-M02`):
      // Mock ONLY the first viewport `#scene-canvas` `getContext("webgl2")` call to return `null` so initial
      // activation enters `static_checkpoint` on gen 1, then verify:
      //  (i) clicking `#btn-recover-context` recovers gen 1 -> 2 with live 60-tri GLB canvas, hidden fallback,
      //      and working `#btn-step-next` controls (Frame 0 -> 1 pixel & joint-pose diff);
      //  (ii) blocking the next `#scene-canvas` `getContext("webgl2")` and clicking `#btn-recover-context`
      //      transitions gen 2 -> 3 cleanly into `static_checkpoint` (`canvasCount===0`, `visibleCanvasBoxes===0`)
      //      with `#btn-recover-context` still wired to recover gen 3 -> 4!
      const ctxInitNull = await launched.browser.newContext({ viewport: { width: 1280, height: 720 } });
      const pageInitNull = await ctxInitNull.newPage();
      const telInitNull = await installPageTelemetry(pageInitNull, { engine: launched.engine });
      await pageInitNull.addInitScript(() => {
        const origGetContext = HTMLCanvasElement.prototype.getContext;
        let blockedInitial = false;
        window.__blockNextViewportWebgl2Once = () => {
          let blockedOnce = false;
          HTMLCanvasElement.prototype.getContext = function (type, ...rest) {
            if (!blockedOnce && type === "webgl2" && this && this.id === "scene-canvas") {
              blockedOnce = true;
              HTMLCanvasElement.prototype.getContext = origGetContext;
              return null;
            }
            return origGetContext.call(this, type, ...rest);
          };
        };
        window.__restoreInitialWebgl2Hook = () => {
          HTMLCanvasElement.prototype.getContext = origGetContext;
        };
        HTMLCanvasElement.prototype.getContext = function (type, ...rest) {
          if (!blockedInitial && type === "webgl2" && this && this.id === "scene-canvas") {
            blockedInitial = true;
            HTMLCanvasElement.prototype.getContext = origGetContext;
            return null;
          }
          return origGetContext.call(this, type, ...rest);
        };
      });
      await pageInitNull.goto(`${srv.baseUrl}${route}`, { waitUntil: "load" });
      await pageInitNull.waitForFunction(
        () => Boolean(window.__jenevelleV5State?.markMap?.deferred_renderer_activated !== undefined),
        { timeout: 15000 },
      );
      const initNullGen1Snap = await pageInitNull.evaluate(() => {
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
      await pageInitNull.evaluate(() => {
        if (typeof window.__restoreInitialWebgl2Hook === "function") window.__restoreInitialWebgl2Hook();
      });
      await pageInitNull.click("#btn-recover-context");
      await pageInitNull.waitForFunction(
        () =>
          window.__jenevelleV5State?.generation === 2 &&
          window.__jenevelleV5State?.canvasMounted === true &&
          window.__jenevelleV5State?.backend === "webgl2_live" &&
          window.__jenevelleV5State?.livePixelsVerified === true,
        { timeout: 10000 },
      );
      const initNullGen2Snap = await pageInitNull.evaluate(() => {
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
          pixelSha256: window.__jenevelleV5State.lastPixelSha256,
          jointPoseDigest: window.__jenevelleV5State.joint_pose_digest,
          geometry_source: window.__jenevelleV5State.geometry_source,
          glb_triangle_count: window.__jenevelleV5State.glb_triangle_count,
          badgeVerdict: badge?.getAttribute("data-verdict") || "",
          badgeShape: badge?.getAttribute("data-shape") || "",
        };
      });
      // Confirm restored controls work on gen 2 (`#btn-step-next`: Frame 0 -> 1 pixel & joint-pose diff)
      await pageInitNull.click("#btn-step-next");
      await pageInitNull.waitForFunction(() => window.__jenevelleV5State?.lastRenderedFrame === 1, {
        timeout: 10000,
      });
      const initNullGen2StepSnap = await pageInitNull.evaluate(() => ({
        lastRenderedFrame: window.__jenevelleV5State.lastRenderedFrame,
        pixelSha256: window.__jenevelleV5State.lastPixelSha256,
        jointPoseDigest: window.__jenevelleV5State.joint_pose_digest,
        livePixelsVerified: window.__jenevelleV5State.livePixelsVerified,
      }));
      // Confirm failed retry stays cleanly in static_checkpoint (`canvasCount===0`, `visibleCanvasBoxes===0`) with button still wired
      await pageInitNull.evaluate(() => {
        window.__blockNextViewportWebgl2Once();
      });
      await pageInitNull.click("#btn-recover-context");
      await pageInitNull.waitForFunction(
        () =>
          window.__jenevelleV5State?.generation === 3 &&
          window.__jenevelleV5State?.backend === "static_checkpoint" &&
          window.__jenevelleV5State?.canvasMounted === false &&
          window.__jenevelleV5State?.livePixelsVerified === false,
        { timeout: 10000 },
      );
      const initNullGen3FailedRetrySnap = await pageInitNull.evaluate(() => {
        const pic = document.getElementById("static-checkpoint")?.closest("picture");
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
          staticFallbackVisible: Boolean(pic && !pic.hidden),
          livePixelsVerified: window.__jenevelleV5State.livePixelsVerified,
        };
      });
      await pageInitNull.click("#btn-recover-context");
      await pageInitNull.waitForFunction(
        () =>
          window.__jenevelleV5State?.generation === 4 &&
          window.__jenevelleV5State?.canvasMounted === true &&
          window.__jenevelleV5State?.backend === "webgl2_live" &&
          window.__jenevelleV5State?.livePixelsVerified === true,
        { timeout: 10000 },
      );
      await telInitNull.drainCspEvents();
      const initNullGen4Snap = await pageInitNull.evaluate(() => {
        const pic = document.getElementById("static-checkpoint")?.closest("picture");
        return {
          generation: window.__jenevelleV5State.generation,
          recoveryCount: window.__jenevelleV5State.recoveryCount,
          canvasCount: document.querySelectorAll("canvas").length,
          canvasMounted: window.__jenevelleV5State.canvasMounted,
          staticFallbackVisible: Boolean(pic && !pic.hidden),
          backend: window.__jenevelleV5State.backend,
          hardwareEvidenceClass: window.__jenevelleV5State.hardwareEvidenceClass,
          livePixelsVerified: window.__jenevelleV5State.livePixelsVerified,
        };
      });
      await ctxInitNull.close();

      // 3e. Initial pixel-readback `crypto.subtle.digest` `OperationError` control (`V5-R6-M02`):
      // Inject a one-shot `DOMException("injected_digest_error", "OperationError")` on the first
      // viewport pixel-readback digest (320*180*4 = 230400 B), verify gen 1 disposes its canvas cleanly
      // into `static_checkpoint` (`canvasCount===0`, `visibleCanvasBoxes===0`), `#btn-recover-context`
      // recovers gen 1 -> 2 live 60-tri GLB canvas, and `#btn-step-next` advances Frame 0 -> 1!
      const ctxDigestErr = await launched.browser.newContext({ viewport: { width: 1280, height: 720 } });
      const pageDigestErr = await ctxDigestErr.newPage();
      const telDigestErr = await installPageTelemetry(pageDigestErr, { engine: launched.engine });
      await pageDigestErr.addInitScript(() => {
        const origDigest = crypto.subtle.digest.bind(crypto.subtle);
        let injectedOnce = false;
        window.__restoreDigestHook = () => {
          crypto.subtle.digest = origDigest;
        };
        crypto.subtle.digest = function (alg, data) {
          const byteLen = data && typeof data.byteLength === "number" ? data.byteLength : 0;
          if (!injectedOnce && byteLen === 320 * 180 * 4 && document.getElementById("scene-canvas")) {
            injectedOnce = true;
            crypto.subtle.digest = origDigest;
            return Promise.reject(new DOMException("injected_digest_error", "OperationError"));
          }
          return origDigest(alg, data);
        };
      });
      await pageDigestErr.goto(`${srv.baseUrl}${route}`, { waitUntil: "load" });
      await pageDigestErr.waitForFunction(
        () => Boolean(window.__jenevelleV5State?.markMap?.deferred_renderer_activated !== undefined),
        { timeout: 15000 },
      );
      const digestErrGen1Snap = await pageDigestErr.evaluate(() => {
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
      await pageDigestErr.evaluate(() => {
        if (typeof window.__restoreDigestHook === "function") window.__restoreDigestHook();
        const el = document.getElementById("v5-status-text");
        const hist = [el ? (el.textContent || "").trim() : ""];
        window.__digestErrStatusHistory = hist;
        if (el) {
          const obs = new MutationObserver(() => {
            hist.push((el.textContent || "").trim());
          });
          obs.observe(el, { childList: true, characterData: true, subtree: true });
          window.__digestErrStatusObserver = obs;
        }
      });
      // `V5-R9-M01`: Clicking Play during static fallback MUST NOT announce "Playing" or start playback.
      await pageDigestErr.click("#btn-play-toggle");
      await pageDigestErr.waitForTimeout(150);
      const digestErrGen1PlayClickSnap = await pageDigestErr.evaluate(() => {
        if (window.__digestErrStatusObserver) window.__digestErrStatusObserver.disconnect();
        const pic = document.getElementById("static-checkpoint")?.closest("picture");
        const canvases = Array.from(document.querySelectorAll("canvas"));
        const statusText = (document.getElementById("v5-status-text")?.textContent || "").trim();
        const hist = Array.isArray(window.__digestErrStatusHistory) ? [...window.__digestErrStatusHistory, statusText] : [statusText];
        return {
          playing: window.__jenevelleV5State.playing,
          playAriaPressed: document.getElementById("btn-play-toggle")?.getAttribute("aria-pressed") || "",
          canvasCount: canvases.length,
          visibleCanvasBoxes: canvases.filter((c) => {
            const r = c.getBoundingClientRect();
            return r.width > 0 || r.height > 0;
          }).length,
          canvasMounted: window.__jenevelleV5State.canvasMounted,
          backend: window.__jenevelleV5State.backend,
          staticFallbackVisible: Boolean(pic && !pic.hidden),
          staticFallbackActive: window.__jenevelleV5State.staticFallbackActive,
          statusText,
          everAnnouncedPlaying: hist.some((t) => t === "Playing" || /^Playing\b/i.test(t)),
        };
      });
      await pageDigestErr.click("#btn-recover-context");
      await pageDigestErr.waitForFunction(
        () =>
          window.__jenevelleV5State?.generation === 2 &&
          window.__jenevelleV5State?.canvasMounted === true &&
          window.__jenevelleV5State?.backend === "webgl2_live" &&
          window.__jenevelleV5State?.livePixelsVerified === true,
        { timeout: 10000 },
      );
      const digestErrGen2Snap = await pageDigestErr.evaluate(() => {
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
          pixelSha256: window.__jenevelleV5State.lastPixelSha256,
          jointPoseDigest: window.__jenevelleV5State.joint_pose_digest,
          geometry_source: window.__jenevelleV5State.geometry_source,
          glb_triangle_count: window.__jenevelleV5State.glb_triangle_count,
          badgeVerdict: badge?.getAttribute("data-verdict") || "",
          badgeShape: badge?.getAttribute("data-shape") || "",
        };
      });
      await pageDigestErr.click("#btn-step-next");
      await pageDigestErr.waitForFunction(() => window.__jenevelleV5State?.lastRenderedFrame === 1, {
        timeout: 10000,
      });
      await telDigestErr.drainCspEvents();
      const digestErrGen2StepSnap = await pageDigestErr.evaluate(() => ({
        lastRenderedFrame: window.__jenevelleV5State.lastRenderedFrame,
        pixelSha256: window.__jenevelleV5State.lastPixelSha256,
        jointPoseDigest: window.__jenevelleV5State.joint_pose_digest,
        livePixelsVerified: window.__jenevelleV5State.livePixelsVerified,
      }));
      await ctxDigestErr.close();

      // 3f. In-playback viewport `crypto.subtle.digest` `OperationError` control (`V5-R8-M01`):
      // Activate live route, start playback (`#btn-play-toggle`), inject one-shot `OperationError` on the
      // next 230400-byte viewport readback digest, verify playback stops cleanly (`playing===false`,
      // `aria-pressed==="false"`, `canvasCount===0`, `visibleCanvasBoxes===0`, `canvasMounted===false`,
      // `livePixelsVerified===false`, static fallback visible), then `#btn-recover-context` restores gen 2
      // live canvas and `#btn-play-toggle` resumes live playback!
      const ctxPlayDigestErr = await launched.browser.newContext({ viewport: { width: 1280, height: 720 } });
      const pagePlayDigestErr = await ctxPlayDigestErr.newPage();
      const telPlayDigestErr = await installPageTelemetry(pagePlayDigestErr, { engine: launched.engine });
      await pagePlayDigestErr.goto(`${srv.baseUrl}${route}`, { waitUntil: "load" });
      await pagePlayDigestErr.waitForFunction(
        () =>
          Boolean(window.__jenevelleV5State?.markMap?.deferred_renderer_activated !== undefined) &&
          window.__jenevelleV5State?.generation === 1 &&
          window.__jenevelleV5State?.canvasMounted === true &&
          window.__jenevelleV5State?.backend === "webgl2_live" &&
          window.__jenevelleV5State?.livePixelsVerified === true,
        { timeout: 15000 },
      );
      await pagePlayDigestErr.click("#btn-play-toggle");
      await pagePlayDigestErr.waitForFunction(
        () =>
          window.__jenevelleV5State?.playing === true &&
          document.getElementById("btn-play-toggle")?.getAttribute("aria-pressed") === "true" &&
          window.__jenevelleV5State?.frame >= 2,
        { timeout: 10000 },
      );
      await pagePlayDigestErr.evaluate(() => {
        const origDigest = crypto.subtle.digest.bind(crypto.subtle);
        let injectedOnce = false;
        window.__restorePlayDigestHook = () => {
          crypto.subtle.digest = origDigest;
        };
        crypto.subtle.digest = function (alg, data) {
          const byteLen = data && typeof data.byteLength === "number" ? data.byteLength : 0;
          if (!injectedOnce && byteLen === 320 * 180 * 4 && document.getElementById("scene-canvas")) {
            injectedOnce = true;
            crypto.subtle.digest = origDigest;
            return Promise.reject(new DOMException("injected_playback_digest_error", "OperationError"));
          }
          return origDigest(alg, data);
        };
      });
      await pagePlayDigestErr.waitForFunction(
        () =>
          window.__jenevelleV5State?.playing === false &&
          document.getElementById("btn-play-toggle")?.getAttribute("aria-pressed") === "false" &&
          window.__jenevelleV5State?.canvasMounted === false &&
          window.__jenevelleV5State?.backend === "static_checkpoint" &&
          window.__jenevelleV5State?.livePixelsVerified === false,
        { timeout: 10000 },
      );
      const playDigestFallbackSnap = await pagePlayDigestErr.evaluate(() => {
        const pic = document.getElementById("static-checkpoint")?.closest("picture");
        const canvases = Array.from(document.querySelectorAll("canvas"));
        return {
          generation: window.__jenevelleV5State.generation,
          playing: window.__jenevelleV5State.playing,
          playAriaPressed: document.getElementById("btn-play-toggle")?.getAttribute("aria-pressed") || "",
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
          renderedFrames: window.__jenevelleV5State.renderedFrames,
          statusText: (document.getElementById("v5-status-text")?.textContent || "").trim(),
        };
      });
      await pagePlayDigestErr.evaluate(() => {
        if (typeof window.__restorePlayDigestHook === "function") window.__restorePlayDigestHook();
        const el = document.getElementById("v5-status-text");
        const hist = [el ? (el.textContent || "").trim() : ""];
        window.__playDigestStatusHistory = hist;
        if (el) {
          const obs = new MutationObserver(() => {
            hist.push((el.textContent || "").trim());
          });
          obs.observe(el, { childList: true, characterData: true, subtree: true });
          window.__playDigestStatusObserver = obs;
        }
      });
      // `V5-R9-M01`: Clicking Play after in-playback digest rejection enters static fallback MUST NOT
      // set the live-region status to "Playing", MUST keep playing===false and aria-pressed==="false",
      // and MUST keep canvasCount===0 with static fallback visible.
      await pagePlayDigestErr.click("#btn-play-toggle");
      await pagePlayDigestErr.waitForTimeout(150);
      const playDigestFallbackPlayClickSnap = await pagePlayDigestErr.evaluate(() => {
        if (window.__playDigestStatusObserver) window.__playDigestStatusObserver.disconnect();
        const pic = document.getElementById("static-checkpoint")?.closest("picture");
        const canvases = Array.from(document.querySelectorAll("canvas"));
        const statusText = (document.getElementById("v5-status-text")?.textContent || "").trim();
        const hist = Array.isArray(window.__playDigestStatusHistory) ? [...window.__playDigestStatusHistory, statusText] : [statusText];
        return {
          generation: window.__jenevelleV5State.generation,
          playing: window.__jenevelleV5State.playing,
          playAriaPressed: document.getElementById("btn-play-toggle")?.getAttribute("aria-pressed") || "",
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
          renderedFrames: window.__jenevelleV5State.renderedFrames,
          statusText,
          everAnnouncedPlaying: hist.some((t) => t === "Playing" || /^Playing\b/i.test(t)),
        };
      });
      await pagePlayDigestErr.click("#btn-recover-context");
      await pagePlayDigestErr.waitForFunction(
        () =>
          window.__jenevelleV5State?.generation === 2 &&
          window.__jenevelleV5State?.canvasMounted === true &&
          window.__jenevelleV5State?.backend === "webgl2_live" &&
          window.__jenevelleV5State?.livePixelsVerified === true,
        { timeout: 10000 },
      );
      const playDigestRecoveredSnap = await pagePlayDigestErr.evaluate(() => {
        const pic = document.getElementById("static-checkpoint")?.closest("picture");
        return {
          generation: window.__jenevelleV5State.generation,
          recoveryCount: window.__jenevelleV5State.recoveryCount,
          canvasCount: document.querySelectorAll("canvas").length,
          canvasMounted: window.__jenevelleV5State.canvasMounted,
          staticFallbackVisible: Boolean(pic && !pic.hidden),
          backend: window.__jenevelleV5State.backend,
          hardwareEvidenceClass: window.__jenevelleV5State.hardwareEvidenceClass,
          livePixelsVerified: window.__jenevelleV5State.livePixelsVerified,
          glb_triangle_count: window.__jenevelleV5State.glb_triangle_count,
          frame: window.__jenevelleV5State.frame,
          renderedFrames: window.__jenevelleV5State.renderedFrames,
        };
      });
      await pagePlayDigestErr.click("#btn-play-toggle");
      await pagePlayDigestErr.waitForFunction(
        (prevRendered) =>
          window.__jenevelleV5State?.playing === true &&
          document.getElementById("btn-play-toggle")?.getAttribute("aria-pressed") === "true" &&
          window.__jenevelleV5State?.renderedFrames > prevRendered + 1,
        playDigestRecoveredSnap.renderedFrames,
        { timeout: 10000 },
      );
      await telPlayDigestErr.drainCspEvents();
      const playDigestResumedSnap = await pagePlayDigestErr.evaluate(() => ({
        playing: window.__jenevelleV5State.playing,
        playAriaPressed: document.getElementById("btn-play-toggle")?.getAttribute("aria-pressed") || "",
        frame: window.__jenevelleV5State.frame,
        renderedFrames: window.__jenevelleV5State.renderedFrames,
        livePixelsVerified: window.__jenevelleV5State.livePixelsVerified,
      }));
      await ctxPlayDigestErr.close();

      const st0 = frame0Snap.state;
      const fetchedBridge = fetchedPaths.some((p) => p.includes(`/assets/v5/deferred/v5-browser-bridge.${bridgeMeta.sha256}.mjs`));
      const fetchedShader = fetchedPaths.some((p) => p.includes("/assets/v5/deferred/shader-wgsl-glsl."));
      const fetchedGlb = fetchedPaths.includes("/assets/v5/asymmetric_rig.glb");
      const frame0Sha = st0.lastPixelSha256;
      const frame1Sha = frame1Snap.pixelSha256;

      const realGlbVerified =
        st0.geometry_source === "verified_glb" &&
        frame0Snap.canvasGeomSource === "verified_glb" &&
        st0.glb_sha256 === expectedGlbSha &&
        st0.glb_triangle_count === 60 &&
        st0.glb_vertex_count === 120 &&
        st0.glb_joint_count === 5 &&
        st0.active_clip_name === "Act_WalkCycle01" &&
        typeof st0.joint_pose_digest === "string" &&
        st0.joint_pose_digest.length === 64 &&
        frame1Snap.jointPoseDigest.length === 64 &&
        frame1Snap.jointPoseDigest !== st0.joint_pose_digest &&
        frame1Snap.sampledTimeS > st0.sampled_time_s;

      const purePlansHonestUnknown =
        st0.purePlans?.webgpu?.ok === true &&
        st0.purePlans?.webgpu?.hardware_evidence_class === "unknown" &&
        st0.purePlans?.webgl2?.ok === true &&
        st0.purePlans?.webgl2?.hardware_evidence_class === "unknown";

      const liveObservedWebgl2Ok =
        st0.observedClassification?.ok === true &&
        st0.observedClassification?.hardware_evidence_class === "webgl2_fallback" &&
        st0.hardwareEvidenceClass === "webgl2_fallback";

      const liveCanvasAndStepOk =
        frame0Snap.canvasCount === 1 &&
        frame0Snap.canvasWidth === 320 &&
        frame0Snap.canvasHeight === 180 &&
        frame0Snap.staticPictureHidden === true &&
        st0.canvasMounted === true &&
        st0.backend === "webgl2_live" &&
        st0.livePixelsVerified === true &&
        st0.nonBackgroundPixels > 200 &&
        frame0Sha.length === 64 &&
        frame1Snap.lastRenderedFrame === 1 &&
        frame1Snap.livePixelsVerified === true &&
        frame1Sha.length === 64 &&
        frame1Sha !== frame0Sha;

      const activePlayRecoveryOk =
        activeRecImmediate.generation === 2 &&
        activeRecImmediate.recoveryCount === 1 &&
        activeRecImmediate.canvasCount === 1 &&
        activeRecImmediate.canvasInstance === "2" &&
        activeRecImmediate.canvasInstance !== frame0Snap.canvasInstance &&
        activeRecImmediate.playAriaPressed === "true" &&
        activeRecImmediate.playing === true &&
        activeRecImmediate.livePixelsVerified === true &&
        activeRecImmediate.activeElementId === "btn-recover-context" &&
        activeRecImmediate.lastRecovery?.preservedPlaying === true &&
        activeRecImmediate.lastRecovery?.oldGenSubmissionsAfterCleanup === 0 &&
        activeRecImmediate.lastRecovery?.staleSubmissionsRejected >= 1 &&
        activeRecImmediate.alertText.includes("gen 1 -> 2") &&
        activeRecLater.playAriaPressed === "true" &&
        activeRecLater.playing === true &&
        activeRecLater.renderedFrames > activeRecImmediate.renderedFrames &&
        activeRecLater.frame !== activeRecImmediate.frame &&
        activeRecLater.pixelSha256 !== activeRecImmediate.pixelSha256 &&
        activeRecLater.jointPoseDigest !== activeRecImmediate.jointPoseDigest;

      const webglContextLostEventRecoveryOk =
        lossTriggered === true &&
        glLossImmediate.generation === glLossBefore.generation + 1 &&
        glLossImmediate.canvasInstance !== glLossBefore.canvasInstance &&
        glLossImmediate.isContextLost === false &&
        glLossImmediate.contextLossHandledCount >= glLossBefore.contextLossHandledCount + 1 &&
        glLossImmediate.lastLossTrigger === "webglcontextlost" &&
        glLossImmediate.lostCanvasLiveFramesRecorded === 0 &&
        glLossImmediate.livePixelsVerified === true &&
        glLossImmediate.geometry_source === "verified_glb" &&
        glLossImmediate.glb_triangle_count === 60 &&
        glLossImmediate.playAriaPressed === "true" &&
        glLossImmediate.playing === true &&
        glLossLater.isContextLost === false &&
        glLossLater.livePixelsVerified === true &&
        glLossLater.playAriaPressed === "true" &&
        glLossLater.playing === true &&
        glLossLater.renderedFrames > glLossImmediate.renderedFrames &&
        glLossLater.frame !== glLossImmediate.frame &&
        glLossLater.pixelSha256 !== glLossImmediate.pixelSha256 &&
        glLossLater.jointPoseDigest !== glLossImmediate.jointPoseDigest;

      const pausedRecoveryOk =
        pausedRecImmediate.canvasInstance !== glLossImmediate.canvasInstance &&
        pausedRecImmediate.playAriaPressed === "false" &&
        pausedRecImmediate.playing === false &&
        pausedRecLater.playAriaPressed === "false" &&
        pausedRecLater.playing === false &&
        pausedRecLater.frame === pausedRecImmediate.frame &&
        pausedRecLater.renderedFrames === pausedRecImmediate.renderedFrames;

      const fallbackControlOk =
        fbSnap.backend === "static_checkpoint" &&
        fbSnap.hardwareEvidenceClass === "unknown" &&
        fbSnap.canvasCount === 0 &&
        fbSnap.staticPictureVisible === true &&
        fbSnap.alertText.length > 0 &&
        telFb.applicationCspViolations.length === 0 &&
        telFb.pageErrors.length === 0;

      const fallbackRetryRecoveryOk =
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
        retryRecoveredSnap.pixelSha256.length === 64 &&
        retryRecoveredSnap.geometry_source === "verified_glb" &&
        retryRecoveredSnap.glb_triangle_count === 60 &&
        retryRecoveredSnap.badgeVerdict === "passed" &&
        retryRecoveredSnap.badgeShape === "filled-circle" &&
        telRetry.applicationCspViolations.length === 0 &&
        telRetry.consoleErrors.length === 0 &&
        telRetry.pageErrors.length === 0;

      const midSetupLossFallbackOk =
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
        midSetupRecoveredSnap.pixelSha256.length === 64 &&
        midSetupRecoveredSnap.geometry_source === "verified_glb" &&
        midSetupRecoveredSnap.glb_triangle_count === 60 &&
        midSetupRecoveredSnap.badgeVerdict === "passed" &&
        midSetupRecoveredSnap.badgeShape === "filled-circle" &&
        telMidSetup.applicationCspViolations.length === 0 &&
        telMidSetup.consoleErrors.length === 0 &&
        telMidSetup.pageErrors.length === 0;

      const initialNullRecoveryOk =
        initNullGen1Snap.generation === 1 &&
        initNullGen1Snap.recoveryCount === 0 &&
        initNullGen1Snap.canvasCount === 0 &&
        initNullGen1Snap.visibleCanvasBoxes === 0 &&
        initNullGen1Snap.canvasMounted === false &&
        initNullGen1Snap.backend === "static_checkpoint" &&
        initNullGen1Snap.hardwareEvidenceClass === "unknown" &&
        initNullGen1Snap.livePixelsVerified === false &&
        initNullGen1Snap.staticFallbackVisible === true &&
        initNullGen1Snap.staticFallbackActive === true &&
        initNullGen1Snap.badgeVerdict === "unknown" &&
        initNullGen2Snap.generation === 2 &&
        initNullGen2Snap.recoveryCount === 1 &&
        initNullGen2Snap.canvasCount === 1 &&
        initNullGen2Snap.canvasMounted === true &&
        initNullGen2Snap.staticFallbackVisible === false &&
        initNullGen2Snap.staticFallbackActive === false &&
        initNullGen2Snap.backend === "webgl2_live" &&
        initNullGen2Snap.hardwareEvidenceClass !== "unknown" &&
        initNullGen2Snap.observedClassificationOk === true &&
        initNullGen2Snap.contextLost === false &&
        initNullGen2Snap.isContextLost === false &&
        initNullGen2Snap.livePixelsVerified === true &&
        initNullGen2Snap.nonBackgroundPixels > 200 &&
        initNullGen2Snap.pixelSha256.length === 64 &&
        initNullGen2Snap.geometry_source === "verified_glb" &&
        initNullGen2Snap.glb_triangle_count === 60 &&
        initNullGen2Snap.badgeVerdict === "passed" &&
        initNullGen2Snap.badgeShape === "filled-circle" &&
        initNullGen2StepSnap.lastRenderedFrame === 1 &&
        initNullGen2StepSnap.livePixelsVerified === true &&
        initNullGen2StepSnap.pixelSha256 !== initNullGen2Snap.pixelSha256 &&
        initNullGen2StepSnap.jointPoseDigest !== initNullGen2Snap.jointPoseDigest &&
        initNullGen3FailedRetrySnap.generation === 3 &&
        initNullGen3FailedRetrySnap.recoveryCount === 1 &&
        initNullGen3FailedRetrySnap.canvasCount === 0 &&
        initNullGen3FailedRetrySnap.visibleCanvasBoxes === 0 &&
        initNullGen3FailedRetrySnap.canvasMounted === false &&
        initNullGen3FailedRetrySnap.backend === "static_checkpoint" &&
        initNullGen3FailedRetrySnap.staticFallbackVisible === true &&
        initNullGen3FailedRetrySnap.livePixelsVerified === false &&
        initNullGen4Snap.generation === 4 &&
        initNullGen4Snap.recoveryCount === 2 &&
        initNullGen4Snap.canvasCount === 1 &&
        initNullGen4Snap.canvasMounted === true &&
        initNullGen4Snap.staticFallbackVisible === false &&
        initNullGen4Snap.backend === "webgl2_live" &&
        initNullGen4Snap.hardwareEvidenceClass !== "unknown" &&
        initNullGen4Snap.livePixelsVerified === true &&
        telInitNull.applicationCspViolations.length === 0 &&
        telInitNull.consoleErrors.length === 0 &&
        telInitNull.pageErrors.length === 0;

      const initialDigestErrorRecoveryOk =
        digestErrGen1Snap.generation === 1 &&
        digestErrGen1Snap.recoveryCount === 0 &&
        digestErrGen1Snap.canvasCount === 0 &&
        digestErrGen1Snap.visibleCanvasBoxes === 0 &&
        digestErrGen1Snap.canvasMounted === false &&
        digestErrGen1Snap.backend === "static_checkpoint" &&
        digestErrGen1Snap.hardwareEvidenceClass === "unknown" &&
        digestErrGen1Snap.livePixelsVerified === false &&
        digestErrGen1Snap.staticFallbackVisible === true &&
        digestErrGen1Snap.staticFallbackActive === true &&
        digestErrGen1Snap.badgeVerdict === "unknown" &&
        digestErrGen1PlayClickSnap.playing === false &&
        digestErrGen1PlayClickSnap.playAriaPressed === "false" &&
        digestErrGen1PlayClickSnap.canvasCount === 0 &&
        digestErrGen1PlayClickSnap.visibleCanvasBoxes === 0 &&
        digestErrGen1PlayClickSnap.canvasMounted === false &&
        digestErrGen1PlayClickSnap.backend === "static_checkpoint" &&
        digestErrGen1PlayClickSnap.staticFallbackVisible === true &&
        digestErrGen1PlayClickSnap.staticFallbackActive === true &&
        digestErrGen1PlayClickSnap.statusText !== "Playing" &&
        digestErrGen1PlayClickSnap.statusText.includes("Static checkpoint") &&
        digestErrGen1PlayClickSnap.everAnnouncedPlaying === false &&
        digestErrGen2Snap.generation === 2 &&
        digestErrGen2Snap.recoveryCount === 1 &&
        digestErrGen2Snap.canvasCount === 1 &&
        digestErrGen2Snap.canvasMounted === true &&
        digestErrGen2Snap.staticFallbackVisible === false &&
        digestErrGen2Snap.staticFallbackActive === false &&
        digestErrGen2Snap.backend === "webgl2_live" &&
        digestErrGen2Snap.hardwareEvidenceClass !== "unknown" &&
        digestErrGen2Snap.observedClassificationOk === true &&
        digestErrGen2Snap.contextLost === false &&
        digestErrGen2Snap.isContextLost === false &&
        digestErrGen2Snap.livePixelsVerified === true &&
        digestErrGen2Snap.nonBackgroundPixels > 200 &&
        digestErrGen2Snap.pixelSha256.length === 64 &&
        digestErrGen2Snap.geometry_source === "verified_glb" &&
        digestErrGen2Snap.glb_triangle_count === 60 &&
        digestErrGen2Snap.badgeVerdict === "passed" &&
        digestErrGen2Snap.badgeShape === "filled-circle" &&
        digestErrGen2StepSnap.lastRenderedFrame === 1 &&
        digestErrGen2StepSnap.livePixelsVerified === true &&
        digestErrGen2StepSnap.pixelSha256 !== digestErrGen2Snap.pixelSha256 &&
        digestErrGen2StepSnap.jointPoseDigest !== digestErrGen2Snap.jointPoseDigest &&
        telDigestErr.applicationCspViolations.length === 0 &&
        telDigestErr.consoleErrors.length === 0 &&
        telDigestErr.pageErrors.length === 0;

      const playbackDigestErrorOk =
        playDigestFallbackSnap.generation === 1 &&
        playDigestFallbackSnap.playing === false &&
        playDigestFallbackSnap.playAriaPressed === "false" &&
        playDigestFallbackSnap.canvasCount === 0 &&
        playDigestFallbackSnap.visibleCanvasBoxes === 0 &&
        playDigestFallbackSnap.canvasMounted === false &&
        playDigestFallbackSnap.backend === "static_checkpoint" &&
        playDigestFallbackSnap.hardwareEvidenceClass === "unknown" &&
        playDigestFallbackSnap.livePixelsVerified === false &&
        playDigestFallbackSnap.staticFallbackVisible === true &&
        playDigestFallbackSnap.staticFallbackActive === true &&
        playDigestFallbackSnap.statusText !== "Playing" &&
        playDigestFallbackPlayClickSnap.generation === 1 &&
        playDigestFallbackPlayClickSnap.playing === false &&
        playDigestFallbackPlayClickSnap.playAriaPressed === "false" &&
        playDigestFallbackPlayClickSnap.canvasCount === 0 &&
        playDigestFallbackPlayClickSnap.visibleCanvasBoxes === 0 &&
        playDigestFallbackPlayClickSnap.canvasMounted === false &&
        playDigestFallbackPlayClickSnap.backend === "static_checkpoint" &&
        playDigestFallbackPlayClickSnap.hardwareEvidenceClass === "unknown" &&
        playDigestFallbackPlayClickSnap.livePixelsVerified === false &&
        playDigestFallbackPlayClickSnap.staticFallbackVisible === true &&
        playDigestFallbackPlayClickSnap.staticFallbackActive === true &&
        playDigestFallbackPlayClickSnap.renderedFrames === playDigestFallbackSnap.renderedFrames &&
        playDigestFallbackPlayClickSnap.statusText !== "Playing" &&
        playDigestFallbackPlayClickSnap.statusText.includes("Static checkpoint") &&
        playDigestFallbackPlayClickSnap.everAnnouncedPlaying === false &&
        playDigestRecoveredSnap.generation === 2 &&
        playDigestRecoveredSnap.recoveryCount === 1 &&
        playDigestRecoveredSnap.canvasCount === 1 &&
        playDigestRecoveredSnap.canvasMounted === true &&
        playDigestRecoveredSnap.staticFallbackVisible === false &&
        playDigestRecoveredSnap.backend === "webgl2_live" &&
        playDigestRecoveredSnap.hardwareEvidenceClass !== "unknown" &&
        playDigestRecoveredSnap.livePixelsVerified === true &&
        playDigestRecoveredSnap.glb_triangle_count === 60 &&
        playDigestResumedSnap.playing === true &&
        playDigestResumedSnap.playAriaPressed === "true" &&
        playDigestResumedSnap.livePixelsVerified === true &&
        playDigestResumedSnap.renderedFrames > playDigestRecoveredSnap.renderedFrames &&
        playDigestResumedSnap.frame !== playDigestRecoveredSnap.frame &&
        telPlayDigestErr.applicationCspViolations.length === 0 &&
        telPlayDigestErr.consoleErrors.length === 0 &&
        telPlayDigestErr.pageErrors.length === 0;

      const ok =
        coldDeferredOrGlb.length === 0 &&
        coldCanvasCount === 0 &&
        telCold.applicationCspViolations.length === 0 &&
        fetchedBridge &&
        fetchedShader &&
        fetchedGlb &&
        st0.admittedDeferred.length === 8 &&
        realGlbVerified &&
        purePlansHonestUnknown &&
        liveObservedWebgl2Ok &&
        liveCanvasAndStepOk &&
        activePlayRecoveryOk &&
        webglContextLostEventRecoveryOk &&
        pausedRecoveryOk &&
        fallbackControlOk &&
        fallbackRetryRecoveryOk &&
        midSetupLossFallbackOk &&
        initialNullRecoveryOk &&
        initialDigestErrorRecoveryOk &&
        playbackDigestErrorOk &&
        tel.applicationCspViolations.length === 0 &&
        tel.consoleErrors.length === 0 &&
        tel.pageErrors.length === 0;

      if (!ok) {
        violations.push(
          `${flavor} (${browserName}): cold=${coldDeferredOrGlb.length}/${coldCanvasCount} fetched=${fetchedBridge}/${fetchedShader}/${fetchedGlb} glb=${realGlbVerified} pureUnknown=${purePlansHonestUnknown} obsWebgl2=${liveObservedWebgl2Ok} liveStep=${liveCanvasAndStepOk} activeRec=${activePlayRecoveryOk} glLossRec=${webglContextLostEventRecoveryOk} pausedRec=${pausedRecoveryOk} fb=${fallbackControlOk} fbRetry=${fallbackRetryRecoveryOk} midSetup=${midSetupLossFallbackOk} initNull=${initialNullRecoveryOk} digestErr=${initialDigestErrorRecoveryOk} playDigestErr=${playbackDigestErrorOk} errs=${tel.consoleErrors.length}/${tel.pageErrors.length}/${tel.applicationCspViolations.length}`,
        );
      }

      perFlavor[flavor] = {
        ok,
        unmodified_route: route,
        cold_pre_hydration_deferred_requests: coldDeferredOrGlb.length,
        cold_canvas_count: coldCanvasCount,
        admitted_deferred_count: st0.admittedDeferred.length,
        fetched_compiled_bridge: fetchedBridge,
        fetched_shader_payload: fetchedShader,
        fetched_glb: fetchedGlb,
        geometry_source: st0.geometry_source,
        glb_sha256: st0.glb_sha256,
        glb_triangle_count: st0.glb_triangle_count,
        glb_vertex_count: st0.glb_vertex_count,
        glb_joint_count: st0.glb_joint_count,
        active_clip_name: st0.active_clip_name,
        frame0_sampled_time_s: st0.sampled_time_s,
        frame0_joint_pose_digest: st0.joint_pose_digest,
        frame1_sampled_time_s: frame1Snap.sampledTimeS,
        frame1_joint_pose_digest: frame1Snap.jointPoseDigest,
        real_glb_skinned_verified: realGlbVerified,
        pure_plans_unobserved_unknown: purePlansHonestUnknown,
        observed_runtime_classification: st0.observedClassification,
        observed_webgl2_renderer: st0.observedWebgl2Renderer,
        frame0_pixel_sha256: frame0Sha,
        frame1_pixel_sha256: frame1Sha,
        step_frame_pixel_diff_verified: frame1Sha !== frame0Sha,
        non_background_pixels: st0.nonBackgroundPixels,
        active_play_recovery_control: {
          ok: activePlayRecoveryOk,
          immediate: activeRecImmediate,
          after_650ms: activeRecLater,
        },
        webgl_context_lost_event_recovery_control: {
          ok: webglContextLostEventRecoveryOk,
          loss_triggered: lossTriggered,
          immediate: glLossImmediate,
          after_650ms: glLossLater,
        },
        paused_recovery_control: {
          ok: pausedRecoveryOk,
          immediate: pausedRecImmediate,
          after_300ms: pausedRecLater,
        },
        static_fallback_control: fbSnap,
        fallback_retry_recovery_control: {
          ok: fallbackRetryRecoveryOk,
          loss_triggered: retryLossTriggered,
          fallback_gen2: retryFallbackSnap,
          recovered_gen3: retryRecoveredSnap,
        },
        mid_setup_loss_fallback_control: {
          ok: midSetupLossFallbackOk,
          loss_triggered: midSetupTriggered,
          fallback_gen2: midSetupFallbackSnap,
          recovered_gen3: midSetupRecoveredSnap,
        },
        initial_null_recovery_control: {
          ok: initialNullRecoveryOk,
          initial_gen1: initNullGen1Snap,
          recovered_gen2: initNullGen2Snap,
          gen2_step: initNullGen2StepSnap,
          failed_retry_gen3: initNullGen3FailedRetrySnap,
          recovered_gen4: initNullGen4Snap,
        },
        initial_digest_error_recovery_control: {
          ok: initialDigestErrorRecoveryOk,
          initial_gen1: digestErrGen1Snap,
          fallback_play_click_gen1: digestErrGen1PlayClickSnap,
          recovered_gen2: digestErrGen2Snap,
          gen2_step: digestErrGen2StepSnap,
        },
        playback_digest_error_control: {
          ok: playbackDigestErrorOk,
          fallback_gen1: playDigestFallbackSnap,
          fallback_play_click_gen1: playDigestFallbackPlayClickSnap,
          recovered_gen2: playDigestRecoveredSnap,
          resumed_gen2: playDigestResumedSnap,
        },
        csp_violations: tel.applicationCspViolations.length,
        console_errors: tel.consoleErrors.length,
        page_errors: tel.pageErrors.length,
      };
    }

    // 4. Fail-closed detached exact-tree compiled receipt admission controls (`V5-R2-H02`, `V5-R3-H02`, `V5-R5-H01`):
    //    NEVER synthesizes a passing positive receipt when detached input is absent or invalid,
    //    and UNCONDITIONALLY refuses dirty live checkouts!
    const bridgeMod = await import(pathToFileURL(bridgeMeta.shippedPath).href);
    const baseline = resolveDetachedBaselineReceiptFailClosed(liveCommit, liveTree, liveDirty, opts);
    let evidenceControls;

    if (!baseline.ok) {
      violations.push(`detached candidate evidence unavailable (fail-closed): ${baseline.reason}`);
      evidenceControls = {
        ok: false,
        detached_receipt_source: "absent_or_invalid",
        refusal_reason: baseline.reason,
        positive_admitted: false,
      };
    } else {
      const baseItem = {
        requirement_id: baseline.requirementId,
        observed_requirement_id: baseline.requirementId,
        receipt_tree: baseline.receiptTree,
        expected_scope: "implementation",
        observed_scope: baseline.observedScope,
        observed_verdict: baseline.observedVerdict,
        claimed_verdict: baseline.observedVerdict,
        observed_tier: baseline.observedTier,
        claimed_tier: baseline.observedTier,
        expected_receipt_path: baseline.receiptPath,
        receipt_path: baseline.receiptPath,
        declared_receipt_sha256: baseline.receiptSha256,
        rehashed_receipt_sha256: baseline.receiptSha256,
      };

      const callAdmit = (ov = {}) => {
        const x = { ...baseItem, ...ov };
        return JSON.parse(
          bridgeMod.v5_admit_evidence_json(
            x.requirement_id,
            x.observed_requirement_id,
            liveTree,
            x.receipt_tree,
            x.expected_scope,
            x.observed_scope,
            x.observed_verdict,
            x.claimed_verdict,
            x.observed_tier,
            x.claimed_tier,
            x.expected_receipt_path,
            x.receipt_path,
            x.declared_receipt_sha256,
            x.rehashed_receipt_sha256,
          ),
        );
      };

      const evPositive = callAdmit();
      const evBatchPositive = JSON.parse(
        bridgeMod.v5_assemble_release_evidence_json(
          liveTree,
          JSON.stringify([baseItem.requirement_id]),
          JSON.stringify([baseItem]),
        ),
      );
      const evDigestMismatch = callAdmit({ rehashed_receipt_sha256: bridgeMeta.sha256 });
      const evPathMismatch = callAdmit({ receipt_path: "wrong-receipt.json" });
      const evScopeMismatch = callAdmit({ observed_scope: "model" });
      const evVerdictInflated = callAdmit({ observed_verdict: "unknown", claimed_verdict: "passed" });
      const evReqSubstituted = callAdmit({ observed_requirement_id: "SWB5-001" });
      const evTreeMismatch = callAdmit({ receipt_tree: "0".repeat(40) });
      const evDuplicate = JSON.parse(
        bridgeMod.v5_assemble_release_evidence_json(
          liveTree,
          JSON.stringify([baseItem.requirement_id]),
          JSON.stringify([baseItem, baseItem]),
        ),
      );
      const evMissing = JSON.parse(
        bridgeMod.v5_assemble_release_evidence_json(
          liveTree,
          JSON.stringify(["SWB5-126", baseItem.requirement_id]),
          JSON.stringify([baseItem]),
        ),
      );
      const evUnexpected = JSON.parse(
        bridgeMod.v5_assemble_release_evidence_json(
          liveTree,
          JSON.stringify(["SWB5-126"]),
          JSON.stringify([baseItem]),
        ),
      );

      const evidenceControlsOk =
        evPositive.ok === true &&
        evBatchPositive.ok === true &&
        evBatchPositive.admitted_count === 1 &&
        evDigestMismatch.ok === false &&
        evDigestMismatch.reason === "receipt_digest_mismatch" &&
        evPathMismatch.ok === false &&
        evPathMismatch.reason === "receipt_path_mismatch" &&
        evScopeMismatch.ok === false &&
        evScopeMismatch.reason === "scope_mismatch" &&
        evVerdictInflated.ok === false &&
        evVerdictInflated.reason === "verdict_inflation_or_mismatch" &&
        evReqSubstituted.ok === false &&
        evReqSubstituted.reason === "requirement_id_mismatch" &&
        evTreeMismatch.ok === false &&
        evTreeMismatch.reason === "tree_mismatch_or_invalid" &&
        evDuplicate.ok === false &&
        evDuplicate.reason === "duplicate_requirement_id" &&
        evMissing.ok === false &&
        evMissing.reason === "missing_ledger_requirement" &&
        evUnexpected.ok === false &&
        evUnexpected.reason === "unexpected_requirement_id";

      if (!evidenceControlsOk) {
        violations.push(
          `detached exact-tree receipt admission controls failed: ${JSON.stringify({
            evPositive,
            evBatchPositive,
            evDigestMismatch,
            evPathMismatch,
            evScopeMismatch,
            evVerdictInflated,
            evReqSubstituted,
            evTreeMismatch,
            evDuplicate,
            evMissing,
            evUnexpected,
          })}`,
        );
      }

      evidenceControls = {
        ok: evidenceControlsOk,
        detached_receipt_source: baseline.source,
        receipt_path: baseline.receiptPath,
        receipt_sha256: baseline.receiptSha256,
        receipt_commit: baseline.receiptCommit,
        receipt_tree: baseline.receiptTree,
        positive_admitted: evPositive.ok === true && evBatchPositive.ok === true,
        bridge_hash_as_receipt_rejected: evDigestMismatch.reason === "receipt_digest_mismatch",
        path_mismatch_rejected: evPathMismatch.reason === "receipt_path_mismatch",
        scope_mismatch_rejected: evScopeMismatch.reason === "scope_mismatch",
        verdict_inflation_rejected: evVerdictInflated.reason === "verdict_inflation_or_mismatch",
        requirement_id_substitution_rejected: evReqSubstituted.reason === "requirement_id_mismatch",
        tree_mismatch_rejected: evTreeMismatch.reason === "tree_mismatch_or_invalid",
        duplicate_requirement_rejected: evDuplicate.reason === "duplicate_requirement_id",
        missing_ledger_requirement_rejected: evMissing.reason === "missing_ledger_requirement",
        unexpected_requirement_rejected: evUnexpected.reason === "unexpected_requirement_id",
      };
    }

    return {
      schema: "jenevelle-v5-compiled-candidate-browser-check/4",
      verdict: violations.length === 0 ? "passed" : "failed",
      evidence_tier: "L0",
      git,
      live_commit: liveCommit,
      live_tree: liveTree,
      browser: launched.version,
      compiled_bridge_artifact: {
        shipped_path: path.relative(INTEGRATION_ROOT, bridgeMeta.shippedPath).replace(/\\/g, "/"),
        raw_bytes: bridgeMeta.rawBytes,
        brotli_q11_w22_bytes: bridgeMeta.brotliBytes,
        sha256: bridgeMeta.sha256,
        accounting_category: "compiled_moonbit_payload_deferred",
      },
      per_flavor: perFlavor,
      byte_verified_evidence_controls: evidenceControls,
      violations,
    };
  } finally {
    await launched.browser.close();
    await srv.close();
  }
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const args = process.argv.slice(2);
  let bridgePath = null;
  let browser = "chromium";
  let outFile = null;
  let receiptsDir = null;
  let expectedTree = null;
  let expectedCommit = null;
  for (let i = 0; i < args.length; i += 1) {
    if (args[i] === "--bridge" && args[i + 1]) bridgePath = args[++i];
    else if (args[i] === "--browser" && args[i + 1]) browser = args[++i];
    else if (args[i] === "--out" && args[i + 1]) outFile = args[++i];
    else if (args[i] === "--receipts-dir" && args[i + 1]) receiptsDir = args[++i];
    else if (args[i] === "--expected-tree" && args[i + 1]) expectedTree = args[++i];
    else if (args[i] === "--expected-commit" && args[i + 1]) expectedCommit = args[++i];
    else {
      console.error(`Unsupported or disallowed argument: ${args[i]}`);
      process.exit(64);
    }
  }
  const rep = await verifyCompiledCandidateInBrowser(bridgePath, browser, {
    receiptsDir,
    expectedTree,
    expectedCommit,
  });
  if (outFile) {
    fs.mkdirSync(path.dirname(path.resolve(outFile)), { recursive: true });
    fs.writeFileSync(outFile, JSON.stringify(rep, null, 2) + "\n", "utf8");
  }
  console.log(
    `verdict=${rep.verdict} compiled_candidate_browser=${browser} bridge_raw=${rep.compiled_bridge_artifact.raw_bytes}B bridge_br=${rep.compiled_bridge_artifact.brotli_q11_w22_bytes}B sha256=${rep.compiled_bridge_artifact.sha256} glb_fast=${rep.per_flavor.app_fast?.real_glb_skinned_verified} glb_base=${rep.per_flavor.app_baseline?.real_glb_skinned_verified} gl_loss_fast=${rep.per_flavor.app_fast?.webgl_context_lost_event_recovery_control?.ok} gl_loss_base=${rep.per_flavor.app_baseline?.webgl_context_lost_event_recovery_control?.ok} fb_retry_fast=${rep.per_flavor.app_fast?.fallback_retry_recovery_control?.ok} fb_retry_base=${rep.per_flavor.app_baseline?.fallback_retry_recovery_control?.ok} mid_setup_fast=${rep.per_flavor.app_fast?.mid_setup_loss_fallback_control?.ok} mid_setup_base=${rep.per_flavor.app_baseline?.mid_setup_loss_fallback_control?.ok} init_null_fast=${rep.per_flavor.app_fast?.initial_null_recovery_control?.ok} init_null_base=${rep.per_flavor.app_baseline?.initial_null_recovery_control?.ok} digest_err_fast=${rep.per_flavor.app_fast?.initial_digest_error_recovery_control?.ok} digest_err_base=${rep.per_flavor.app_baseline?.initial_digest_error_recovery_control?.ok} play_digest_fast=${rep.per_flavor.app_fast?.playback_digest_error_control?.ok} play_digest_base=${rep.per_flavor.app_baseline?.playback_digest_error_control?.ok} positive_admitted=${rep.byte_verified_evidence_controls?.positive_admitted}`,
  );
  if (rep.violations.length > 0) {
    console.error(JSON.stringify(rep.violations, null, 2));
  }
  process.exit(rep.verdict === "passed" ? 0 : 1);
}
