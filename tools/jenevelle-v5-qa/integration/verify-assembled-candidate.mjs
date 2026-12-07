#!/usr/bin/env node
// Integrated 10-Package Candidate Live Browser Verifier (`V5-R1-H01`, `V5-R1-H02`, `V5-R1-C01`).
// Exercises BOTH unmodified `/app_fast` and `/app_baseline` routes directly through the shared
// strict-CSP server (`server.mjs`, ZERO `extraRoutes`, ZERO `page.evaluate(() => import(...))`
// bypasses!):
//   1. Confirms the deferred compiled bridge on disk matches a freshly built `v5_browser/bridge`
//      byte-for-byte (SHA-256 parity).
//   2. Verifies `?deferTrigger=0` cold pre-hydration fetches ZERO deferred/manifest/GLB assets and
//      mounts 0 `<canvas>` elements while displaying `#static-checkpoint`.
//   3. Loads normal unmodified `/app_fast` and `/app_baseline`, verifies post-hydration manifest &
//      all 8 deferred modules (including compiled `v5-browser-bridge.<sha256>.mjs`) + GLB fetch,
//      confirms pure unobserved planning stayed `"unknown"` (`V5-R1-H02`), confirms a real live
//      `<canvas id="scene-canvas">` replaces `#static-checkpoint`, verifies real WebGL2 shaded
//      pixels (`livePixelsVerified === true`), confirms observed runtime classification is
//      `"webgl2_fallback"`, clicks `#btn-step-next` and verifies Frame 0 -> Frame 1 pixel SHA-256
//      changes visibly on screen, and clicks `#btn-recover-context` to verify generation 1 -> 2,
//      replacement `<canvas>` instance, focus preservation, and 0 stale submissions after cleanup.
//   4. Verifies `?forceStaticFallback=1` keeps `#static-checkpoint` visible with 0 `<canvas>` and
//      `hardwareEvidenceClass === "unknown"`.
//   5. Runs compiled `v5_admit_evidence_json` / `v5_assemble_release_evidence_json` over actual
//      rehashed receipt bytes (NEVER passing the compiled bridge hash as a receipt hash) plus
//      negative controls for digest mismatch, path mismatch, scope mismatch, and verdict inflation.

import { execFileSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import {
  INTEGRATION_ROOT,
  JENEVELLE_LIB_DIR,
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

export async function verifyCompiledCandidateInBrowser(bridgeJsPath = null, browserName = "chromium") {
  const bridgeMeta = ensureBridgeMatchesCompiledOutput(bridgeJsPath);
  const git = getGitTreeInfo(INTEGRATION_ROOT);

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

      // 2. Normal unmodified route: live post-hydration activation, `<canvas>` mount, Step Frame pixel diff, recovery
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
          staticPictureHidden: Boolean(pic && pic.hidden),
        };
      });

      // Real DOM click on `#btn-step-next`: Frame 0 -> Frame 1 with live pixel diff
      await page.click("#btn-step-next");
      await page.waitForFunction(() => window.__jenevelleV5State?.lastRenderedFrame === 1, {
        timeout: 10000,
      });
      const frame1Snap = await page.evaluate(() => ({
        frame: window.__jenevelleV5State.frame,
        lastRenderedFrame: window.__jenevelleV5State.lastRenderedFrame,
        pixelSha256: window.__jenevelleV5State.lastPixelSha256,
        nonBackgroundPixels: window.__jenevelleV5State.nonBackgroundPixels,
        livePixelsVerified: window.__jenevelleV5State.livePixelsVerified,
      }));

      // Real DOM click on `#btn-recover-context`: gen 1 -> 2, fresh replacement canvas, focus preserved, 0 stale leaks
      await page.click("#btn-recover-context");
      await page.waitForFunction(
        () => window.__jenevelleV5State?.generation === 2 && window.__jenevelleV5State?.recoveryCount === 1,
        { timeout: 10000 },
      );
      const recoverySnap = await page.evaluate(() => {
        const canvas = document.getElementById("scene-canvas");
        return {
          generation: window.__jenevelleV5State.generation,
          recoveryCount: window.__jenevelleV5State.recoveryCount,
          canvasCount: document.querySelectorAll("canvas").length,
          canvasInstance: canvas ? canvas.getAttribute("data-canvas-instance") : null,
          activeElementId: document.activeElement?.id || "",
          alertText: (document.getElementById("v5-alert-text")?.textContent || "").trim(),
          lastRecovery: window.__jenevelleV5State.lastRecovery,
          livePixelsVerified: window.__jenevelleV5State.livePixelsVerified,
          frame: window.__jenevelleV5State.frame,
        };
      });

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

      const recoveryOk =
        recoverySnap.generation === 2 &&
        recoverySnap.recoveryCount === 1 &&
        recoverySnap.canvasCount === 1 &&
        recoverySnap.canvasInstance === "2" &&
        recoverySnap.canvasInstance !== frame0Snap.canvasInstance &&
        recoverySnap.frame === 1 &&
        recoverySnap.livePixelsVerified === true &&
        recoverySnap.activeElementId === "btn-recover-context" &&
        recoverySnap.lastRecovery?.oldGenSubmissionsAfterCleanup === 0 &&
        recoverySnap.lastRecovery?.staleSubmissionsRejected >= 1 &&
        recoverySnap.alertText.includes("gen 1 -> 2");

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
        purePlansHonestUnknown &&
        liveObservedWebgl2Ok &&
        liveCanvasAndStepOk &&
        recoveryOk &&
        fallbackControlOk &&
        tel.applicationCspViolations.length === 0 &&
        tel.consoleErrors.length === 0 &&
        tel.pageErrors.length === 0;

      if (!ok) {
        violations.push(
          `${flavor} (${browserName}): cold=${coldDeferredOrGlb.length}/${coldCanvasCount} fetched=${fetchedBridge}/${fetchedShader}/${fetchedGlb} pureUnknown=${purePlansHonestUnknown} obsWebgl2=${liveObservedWebgl2Ok} liveStep=${liveCanvasAndStepOk} rec=${recoveryOk} fb=${fallbackControlOk} errs=${tel.consoleErrors.length}/${tel.pageErrors.length}/${tel.applicationCspViolations.length}`,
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
        pure_plans_unobserved_unknown: purePlansHonestUnknown,
        observed_runtime_classification: st0.observedClassification,
        observed_webgl2_renderer: st0.observedWebgl2Renderer,
        frame0_pixel_sha256: frame0Sha,
        frame1_pixel_sha256: frame1Sha,
        step_frame_pixel_diff_verified: frame1Sha !== frame0Sha,
        non_background_pixels: st0.nonBackgroundPixels,
        recovery_control: recoverySnap,
        static_fallback_control: fbSnap,
        csp_violations: tel.applicationCspViolations.length,
        console_errors: tel.consoleErrors.length,
        page_errors: tel.pageErrors.length,
      };
    }

    // 4. Compiled bridge byte-verified receipt admission control using a real rehashed receipt file on disk
    //    (NEVER passing bridgeMeta.sha256 as a receipt hash — `V5-R1-C01`!)
    const bridgeMod = await import(pathToFileURL(bridgeMeta.shippedPath).href);
    const sampleReceiptRel = "receipts/jenevelle-v5/n06/wave3-receipt.json";
    const sampleReceiptAbs = path.join(INTEGRATION_ROOT, sampleReceiptRel);
    const sampleReceiptSha = fs.existsSync(sampleReceiptAbs) ? sha256File(sampleReceiptAbs) : null;
    const sampleReceiptTree = fs.existsSync(sampleReceiptAbs)
      ? JSON.parse(fs.readFileSync(sampleReceiptAbs, "utf8")).git_tree || git.tree
      : git.tree;

    const evPositive = sampleReceiptSha
      ? JSON.parse(
          bridgeMod.v5_admit_evidence_json(
            "SWB5-068",
            git.tree,
            sampleReceiptTree,
            "implementation",
            "implementation",
            "passed",
            "passed",
            "L0",
            "L0",
            sampleReceiptRel,
            sampleReceiptRel,
            sampleReceiptSha,
            sampleReceiptSha,
          ),
        )
      : { ok: false, reason: "sample_receipt_missing" };
    const evDigestMismatch = sampleReceiptSha
      ? JSON.parse(
          bridgeMod.v5_admit_evidence_json(
            "SWB5-068",
            git.tree,
            sampleReceiptTree,
            "implementation",
            "implementation",
            "passed",
            "passed",
            "L0",
            "L0",
            sampleReceiptRel,
            sampleReceiptRel,
            sampleReceiptSha,
            bridgeMeta.sha256,
          ),
        )
      : { ok: true };
    const evPathMismatch = sampleReceiptSha
      ? JSON.parse(
          bridgeMod.v5_admit_evidence_json(
            "SWB5-068",
            git.tree,
            sampleReceiptTree,
            "implementation",
            "implementation",
            "passed",
            "passed",
            "L0",
            "L0",
            sampleReceiptRel,
            "receipts/jenevelle-v5/n10/wave2b2-receipt.json",
            sampleReceiptSha,
            sampleReceiptSha,
          ),
        )
      : { ok: true };
    const evScopeMismatch = sampleReceiptSha
      ? JSON.parse(
          bridgeMod.v5_admit_evidence_json(
            "SWB5-068",
            git.tree,
            sampleReceiptTree,
            "implementation",
            "model",
            "passed",
            "passed",
            "L0",
            "L0",
            sampleReceiptRel,
            sampleReceiptRel,
            sampleReceiptSha,
            sampleReceiptSha,
          ),
        )
      : { ok: true };
    const evVerdictInflated = sampleReceiptSha
      ? JSON.parse(
          bridgeMod.v5_admit_evidence_json(
            "SWB5-081",
            git.tree,
            sampleReceiptTree,
            "implementation",
            "implementation",
            "unknown",
            "passed",
            "L0",
            "L0",
            sampleReceiptRel,
            sampleReceiptRel,
            sampleReceiptSha,
            sampleReceiptSha,
          ),
        )
      : { ok: true };

    const evidenceControlsOk =
      evPositive.ok === true &&
      evDigestMismatch.ok === false &&
      evDigestMismatch.reason === "receipt_digest_mismatch" &&
      evPathMismatch.ok === false &&
      evPathMismatch.reason === "receipt_path_mismatch" &&
      evScopeMismatch.ok === false &&
      evScopeMismatch.reason === "scope_mismatch" &&
      evVerdictInflated.ok === false &&
      evVerdictInflated.reason === "verdict_inflation_or_mismatch";
    if (!evidenceControlsOk) {
      violations.push(`compiled receipt admission controls failed: ${JSON.stringify({ evPositive, evDigestMismatch, evPathMismatch, evScopeMismatch, evVerdictInflated })}`);
    }

    return {
      schema: "jenevelle-v5-compiled-candidate-browser-check/2",
      verdict: violations.length === 0 ? "passed" : "failed",
      evidence_tier: "L0",
      git,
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
        sample_receipt_path: sampleReceiptRel,
        sample_receipt_sha256: sampleReceiptSha,
        positive_admitted: evPositive.ok === true,
        bridge_hash_as_receipt_rejected: evDigestMismatch.reason === "receipt_digest_mismatch",
        path_mismatch_rejected: evPathMismatch.reason === "receipt_path_mismatch",
        scope_mismatch_rejected: evScopeMismatch.reason === "scope_mismatch",
        verdict_inflation_rejected: evVerdictInflated.reason === "verdict_inflation_or_mismatch",
      },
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
  for (let i = 0; i < args.length; i += 1) {
    if (args[i] === "--bridge" && args[i + 1]) bridgePath = args[++i];
    else if (args[i] === "--browser" && args[i + 1]) browser = args[++i];
    else if (args[i] === "--out" && args[i + 1]) outFile = args[++i];
  }
  const rep = await verifyCompiledCandidateInBrowser(bridgePath, browser);
  if (outFile) {
    fs.mkdirSync(path.dirname(path.resolve(outFile)), { recursive: true });
    fs.writeFileSync(outFile, JSON.stringify(rep, null, 2) + "\n", "utf8");
  }
  console.log(
    `verdict=${rep.verdict} compiled_candidate_browser=${browser} bridge_raw=${rep.compiled_bridge_artifact.raw_bytes}B bridge_br=${rep.compiled_bridge_artifact.brotli_q11_w22_bytes}B sha256=${rep.compiled_bridge_artifact.sha256} app_fast_diff=${rep.per_flavor.app_fast?.step_frame_pixel_diff_verified} app_baseline_diff=${rep.per_flavor.app_baseline?.step_frame_pixel_diff_verified}`,
  );
  if (rep.violations.length > 0) {
    console.error(JSON.stringify(rep.violations, null, 2));
  }
  process.exit(rep.verdict === "passed" ? 0 : 1);
}
