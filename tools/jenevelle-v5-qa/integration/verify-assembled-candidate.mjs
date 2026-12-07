#!/usr/bin/env node
// Integrated 10-Package Candidate Live Browser Verifier
// (`V5-R1-H01`, `V5-R1-H02`, `V5-R1-C01`, `V5-R2-C01`, `V5-R2-H01`, `V5-R2-H02`, `V5-R2-M01`).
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
//      change visibly, exercises BOTH active-play recovery (`V5-R2-M01`: Play -> frame>=3 ->
//      Recover Context -> replacement canvas + `aria-pressed="true"` + frames/pixels keep advancing)
//      AND paused recovery (Pause -> Recover Context -> replacement canvas + paused frame frozen).
//   4. Verifies `?forceStaticFallback=1` keeps `#static-checkpoint` visible with 0 `<canvas>` and
//      `hardwareEvidenceClass === "unknown"`.
//   5. Runs detached exact-tree compiled `v5_admit_evidence_json` / `v5_assemble_release_evidence_json`
//      controls (`V5-R2-H02`, `V5-R2-C01`) using `JENEVELLE_EXTERNAL_RECEIPTS_DIR` / `JENEVELLE_EXPECTED_TREE`
//      (or a freshly generated live exact-tree detached receipt in scratch when env is unset — NEVER
//      reading stale checked-in N06 receipts!), verifying each single-field negative mutation returns
//      its exact specific refusal reason.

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

function resolveDetachedBaselineReceipt(expectedTree, opts = {}) {
  const extDir = opts.receiptsDir || process.env.JENEVELLE_EXTERNAL_RECEIPTS_DIR || null;
  if (extDir && fs.existsSync(extDir)) {
    for (const candidateRel of ["pre-cut-bughunt-probes.json", "v5-acceptance-sweep-r2.json"]) {
      const abs = path.join(path.resolve(extDir), candidateRel);
      if (!fs.existsSync(abs)) continue;
      const parsed = JSON.parse(fs.readFileSync(abs, "utf8"));
      const rTree = String(parsed.candidate_tree || parsed.git_tree || parsed.tree || "");
      const records = Array.isArray(parsed.requirement_records)
        ? parsed.requirement_records
        : Array.isArray(parsed.results)
          ? parsed.results
          : [];
      const row127 = records.find((r) => r.requirement_id === "SWB5-127") || records[0];
      if (rTree === expectedTree && row127 && parsed.working_tree_dirty !== true) {
        return {
          source: "external_detached_dir",
          cleanupDir: null,
          receiptPath: candidateRel,
          receiptAbs: abs,
          receiptSha256: sha256File(abs),
          receiptTree: rTree,
          requirementId: String(row127.requirement_id),
          observedScope: String(row127.scope || "implementation"),
          observedVerdict: String(row127.verdict || "passed"),
          observedTier: String(row127.evidence_tier || row127.tier || "L0"),
        };
      }
    }
  }

  // Standalone fallback (when JENEVELLE_EXTERNAL_RECEIPTS_DIR is not set): synthesize a live exact-tree
  // detached receipt file in scratch bound to the live expectedTree so single-field negative mutations
  // ALWAYS exercise their exact refusal reason (never stale tree_mismatch_or_invalid).
  const tmpDir = `/home/charl/.cache/ai-scratch/v5-verify-detached-${process.pid}`;
  fs.mkdirSync(tmpDir, { recursive: true });
  const rel = "pre-cut-bughunt-probes.json";
  const abs = path.join(tmpDir, rel);
  const liveDoc = {
    schema: "jenevelle-v5-precut-bughunt-probes/2",
    candidate_tree: expectedTree,
    git_tree: expectedTree,
    working_tree_dirty: false,
    verdict: "passed",
    evidence_tier: "L0",
    requirement_records: [
      {
        requirement_id: "SWB5-127",
        capability: "render-contracts-and-release",
        scope: "implementation",
        verdict: "passed",
        evidence_tier: "L0",
      },
    ],
  };
  fs.writeFileSync(abs, JSON.stringify(liveDoc, null, 2) + "\n", "utf8");
  return {
    source: "live_detached_scratch",
    cleanupDir: tmpDir,
    receiptPath: rel,
    receiptAbs: abs,
    receiptSha256: sha256File(abs),
    receiptTree: expectedTree,
    requirementId: "SWB5-127",
    observedScope: "implementation",
    observedVerdict: "passed",
    observedTier: "L0",
  };
}

export async function verifyCompiledCandidateInBrowser(
  bridgeJsPath = null,
  browserName = "chromium",
  opts = {},
) {
  const bridgeMeta = ensureBridgeMatchesCompiledOutput(bridgeJsPath);
  const git = getGitTreeInfo(INTEGRATION_ROOT);
  const expectedTree = opts.expectedTree || process.env.JENEVELLE_EXPECTED_TREE || git.tree;
  const expectedGlbSha = sha256File(REAL_GLB_PATH);

  // Unmodified shared server: ZERO extraRoutes!
  const srv = await startServer(0);
  const launched = await launchBrowser(browserName);
  let detachedCleanupDir = null;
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

      // 2. Normal unmodified route: live post-hydration activation of real 60-tri skinned GLB, Step Frame diff,
      //    active-play context-loss recovery (`V5-R2-M01`), AND paused context-loss recovery!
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

      // Active-play recovery test (`V5-R2-M01`): click Play, wait until frame >= 3, click Recover Context,
      // verify replacement canvas + aria-pressed="true" + playing=true + frames & pixels keep advancing 650 ms later!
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

      // Paused recovery test: pause playback, trigger recovery (gen 2 -> 3), verify paused frame stays frozen
      await page.click("#btn-play-toggle");
      await page.waitForFunction(() => window.__jenevelleV5State?.playing === false, { timeout: 5000 });
      await page.click("#btn-recover-context");
      await page.waitForFunction(
        () => window.__jenevelleV5State?.generation === 3 && window.__jenevelleV5State?.recoveryCount === 2,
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

      const pausedRecoveryOk =
        pausedRecImmediate.canvasInstance === "3" &&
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
        pausedRecoveryOk &&
        fallbackControlOk &&
        tel.applicationCspViolations.length === 0 &&
        tel.consoleErrors.length === 0 &&
        tel.pageErrors.length === 0;

      if (!ok) {
        violations.push(
          `${flavor} (${browserName}): cold=${coldDeferredOrGlb.length}/${coldCanvasCount} fetched=${fetchedBridge}/${fetchedShader}/${fetchedGlb} glb=${realGlbVerified} pureUnknown=${purePlansHonestUnknown} obsWebgl2=${liveObservedWebgl2Ok} liveStep=${liveCanvasAndStepOk} activeRec=${activePlayRecoveryOk} pausedRec=${pausedRecoveryOk} fb=${fallbackControlOk} errs=${tel.consoleErrors.length}/${tel.pageErrors.length}/${tel.applicationCspViolations.length}`,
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
        paused_recovery_control: {
          ok: pausedRecoveryOk,
          immediate: pausedRecImmediate,
          after_300ms: pausedRecLater,
        },
        static_fallback_control: fbSnap,
        csp_violations: tel.applicationCspViolations.length,
        console_errors: tel.consoleErrors.length,
        page_errors: tel.pageErrors.length,
      };
    }

    // 4. Detached exact-tree compiled receipt admission controls (`V5-R2-H02`, `V5-R2-C01`):
    //    Each negative mutates ONLY ONE field from the passing exact-tree baseline!
    const bridgeMod = await import(pathToFileURL(bridgeMeta.shippedPath).href);
    const baseline = resolveDetachedBaselineReceipt(expectedTree, opts);
    detachedCleanupDir = baseline.cleanupDir;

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
          expectedTree,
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
        expectedTree,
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
        expectedTree,
        JSON.stringify([baseItem.requirement_id]),
        JSON.stringify([baseItem, baseItem]),
      ),
    );
    const evMissing = JSON.parse(
      bridgeMod.v5_assemble_release_evidence_json(
        expectedTree,
        JSON.stringify(["SWB5-126", baseItem.requirement_id]),
        JSON.stringify([baseItem]),
      ),
    );
    const evUnexpected = JSON.parse(
      bridgeMod.v5_assemble_release_evidence_json(
        expectedTree,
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

    return {
      schema: "jenevelle-v5-compiled-candidate-browser-check/3",
      verdict: violations.length === 0 ? "passed" : "failed",
      evidence_tier: "L0",
      git,
      expected_tree: expectedTree,
      browser: launched.version,
      compiled_bridge_artifact: {
        shipped_path: path.relative(INTEGRATION_ROOT, bridgeMeta.shippedPath).replace(/\\/g, "/"),
        raw_bytes: bridgeMeta.rawBytes,
        brotli_q11_w22_bytes: bridgeMeta.brotliBytes,
        sha256: bridgeMeta.sha256,
        accounting_category: "compiled_moonbit_payload_deferred",
      },
      per_flavor: perFlavor,
      byte_verified_evidence_controls: {
        ok: evidenceControlsOk,
        detached_receipt_source: baseline.source,
        receipt_path: baseline.receiptPath,
        receipt_sha256: baseline.receiptSha256,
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
      },
      violations,
    };
  } finally {
    if (detachedCleanupDir) {
      fs.rmSync(detachedCleanupDir, { recursive: true, force: true });
    }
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
  for (let i = 0; i < args.length; i += 1) {
    if (args[i] === "--bridge" && args[i + 1]) bridgePath = args[++i];
    else if (args[i] === "--browser" && args[i + 1]) browser = args[++i];
    else if (args[i] === "--out" && args[i + 1]) outFile = args[++i];
    else if (args[i] === "--receipts-dir" && args[i + 1]) receiptsDir = args[++i];
    else if (args[i] === "--expected-tree" && args[i + 1]) expectedTree = args[++i];
  }
  const rep = await verifyCompiledCandidateInBrowser(bridgePath, browser, {
    receiptsDir,
    expectedTree,
  });
  if (outFile) {
    fs.mkdirSync(path.dirname(path.resolve(outFile)), { recursive: true });
    fs.writeFileSync(outFile, JSON.stringify(rep, null, 2) + "\n", "utf8");
  }
  console.log(
    `verdict=${rep.verdict} compiled_candidate_browser=${browser} bridge_raw=${rep.compiled_bridge_artifact.raw_bytes}B bridge_br=${rep.compiled_bridge_artifact.brotli_q11_w22_bytes}B sha256=${rep.compiled_bridge_artifact.sha256} glb_fast=${rep.per_flavor.app_fast?.real_glb_skinned_verified} glb_base=${rep.per_flavor.app_baseline?.real_glb_skinned_verified} play_rec_fast=${rep.per_flavor.app_fast?.active_play_recovery_control?.ok} play_rec_base=${rep.per_flavor.app_baseline?.active_play_recovery_control?.ok}`,
  );
  if (rep.violations.length > 0) {
    console.error(JSON.stringify(rep.violations, null, 2));
  }
  process.exit(rep.verdict === "passed" ? 0 : 1);
}
