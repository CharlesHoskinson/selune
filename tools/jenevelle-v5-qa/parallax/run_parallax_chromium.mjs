#!/usr/bin/env node
// Live Chromium WebGL2 / WebGPU verification runner for Jenevelle 2D Parallax
// (`SWBP-040`, `SWBP-041`, `SWBP-042`, `SWBP-045`, `SWBP-046`, plus `P2D-R1-H01..H06`, `M05`).
// Exercises:
//   Phase A: Dedicated strict-CSP `/parallax/` harness (linear FBO + single post-composition sRGB
//            display pass, planner-driven atlas ScreenRow parity, real WebGPU WGSL pipeline +
//            queue.submit + mapAsync readback without upgrading software adapters).
//   Phase B: Real v5 production routes `/app_fast` and `/app_baseline` via `server.mjs`, verifying
//            ZERO parallax fetches on default 3D boot, feature-gated activation via `#btn-parallax-2d`,
//            and persistent `ParallaxPlanner` pan, reversal, zoom, resize, and stale-viewport refusal.
//   Phase C: Sealed receipt assembly with `renderer_generation`, `fixture_asset_hashes`, `pixel_sha256`,
//            and `screenshot_sha256`, verified byte-for-byte through MoonBit's
//            `parallax_session_admit_verified_receipt` positive + 7 negative controls.

import fs from "node:fs";
import http from "node:http";
import path from "node:path";
import { fileURLToPath } from "node:url";
import {
  INTEGRATION_ROOT,
  V5_INTEGRATION_DIR,
  V5_STRICT_CSP_POLICY,
  getGitTreeInfo,
  installPageTelemetry,
  launchBrowser,
  sha256File,
  sha256Text,
} from "../browser-harness.mjs";
import { startServer } from "../server.mjs";

const __filename = fileURLToPath(import.meta.url);
const PARALLAX_QA_DIR = path.dirname(__filename);
const MANIFESTS_DIR = path.join(V5_INTEGRATION_DIR, "manifests");
const DEFERRED_DIR = path.join(V5_INTEGRATION_DIR, "deferred");

const MIME = {
  ".html": "text/html; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".mjs": "application/javascript; charset=utf-8",
  ".js": "application/javascript; charset=utf-8",
  ".json": "application/json; charset=utf-8",
};

function parseArgs(argv) {
  const opts = { screenshot: null, receipt: null, json: false };
  for (let i = 0; i < argv.length; i += 1) {
    if (argv[i] === "--screenshot" && argv[i + 1]) opts.screenshot = argv[++i];
    else if (argv[i] === "--receipt" && argv[i + 1]) opts.receipt = argv[++i];
    else if (argv[i] === "--json") opts.json = true;
  }
  return opts;
}

function startParallaxServer() {
  const manifestFastPath = path.join(MANIFESTS_DIR, "manifest.app_fast.json");
  const manifestFast = JSON.parse(fs.readFileSync(manifestFastPath, "utf8"));
  const deferredByPath = new Map();
  for (const entry of manifestFast.entries || []) {
    const disk = path.join(DEFERRED_DIR, path.basename(entry.source_file));
    deferredByPath.set(entry.path, { disk, sha256: entry.sha256 });
  }

  const requestLog = [];
  const server = http.createServer((req, res) => {
    const urlPath = (req.url || "/").split("?")[0];
    requestLog.push({ url: urlPath, ts: Date.now() });
    res.setHeader("Content-Security-Policy", V5_STRICT_CSP_POLICY);
    res.setHeader("X-Content-Type-Options", "nosniff");
    res.setHeader("Cross-Origin-Opener-Policy", "same-origin");
    res.setHeader("Cross-Origin-Embedder-Policy", "require-corp");

    if (urlPath === "/parallax/" || urlPath === "/parallax/index.html") {
      res.writeHead(200, { "Content-Type": MIME[".html"] });
      res.end(fs.readFileSync(path.join(PARALLAX_QA_DIR, "parallax-harness.html")));
      return;
    }
    if (urlPath === "/parallax/parallax-harness.css") {
      res.writeHead(200, { "Content-Type": MIME[".css"] });
      res.end(fs.readFileSync(path.join(PARALLAX_QA_DIR, "parallax-harness.css")));
      return;
    }
    if (urlPath === "/parallax/parallax-client.mjs") {
      res.writeHead(200, { "Content-Type": MIME[".mjs"] });
      res.end(fs.readFileSync(path.join(PARALLAX_QA_DIR, "parallax-client.mjs")));
      return;
    }
    if (urlPath === "/parallax/manifest.app_fast.json") {
      res.writeHead(200, { "Content-Type": MIME[".json"] });
      res.end(fs.readFileSync(manifestFastPath));
      return;
    }
    if (deferredByPath.has(urlPath)) {
      const info = deferredByPath.get(urlPath);
      const actualSha = sha256File(info.disk);
      if (actualSha !== info.sha256) {
        res.writeHead(500);
        res.end("Deferred SHA-256 mismatch");
        return;
      }
      res.writeHead(200, { "Content-Type": MIME[".mjs"] });
      res.end(fs.readFileSync(info.disk));
      return;
    }
    res.writeHead(404);
    res.end("Not Found");
  });

  return new Promise((resolve, reject) => {
    server.on("error", reject);
    server.listen(0, "127.0.0.1", () => {
      const addr = server.address();
      resolve({
        server,
        baseUrl: `http://127.0.0.1:${addr.port}`,
        requestLog,
      });
    });
  });
}

// Phase B (`P2D-R1-H01`): Verify real production `/app_fast` and `/app_baseline` routes.
async function verifyProductionRoutes(browser, engineName, treeHex) {
  const srv = await startServer(0);
  const perRoute = {};
  try {
    for (const route of ["/app_fast", "/app_baseline"]) {
      const ctx = await browser.newContext({ viewport: { width: 1280, height: 720 } });
      const page = await ctx.newPage();
      const tel = await installPageTelemetry(page, { engine: engineName });

      await page.goto(`${srv.baseUrl}${route}`, { waitUntil: "load" });
      await page.waitForFunction(
        () => Boolean(window.__jenevelleV5State?.markMap?.deferred_bootstrap_admitted !== undefined),
        { timeout: 15000 },
      );
      await tel.drainCspEvents();

      const preRequests = tel.requests.map((r) => new URL(r.url).pathname);
      const preParallaxReqs = preRequests.filter((p) => p.includes("parallax-2d"));
      const preState = await page.evaluate(() => ({
        manifestVerified: window.__jenevelleV5State.manifestVerified,
        admittedCount: window.__jenevelleV5State.admittedDeferred.length,
        parallaxActive: window.__jenevelleV5State.parallaxActive,
      }));

      // Activate 2D parallax strictly AFTER default hydration via the real UI control
      await page.click("#btn-parallax-2d");
      await page.waitForFunction(() => Boolean(window.__jenevelleV5State?.parallaxActive === true), {
        timeout: 15000,
      });

      const postRequests = tel.requests.map((r) => new URL(r.url).pathname);
      const postBridgeReqs = postRequests.filter((p) => p.includes("parallax-2d-bridge"));
      const postRendererReqs = postRequests.filter((p) => p.includes("parallax-2d-renderer"));

      // Drive the persistent ParallaxPlanner across pan, reversal, zoom, resize, and stale-viewport refusal
      const seq = await page.evaluate(async (tHex) => {
        const ctrl = window.__jenevelleV5Parallax.getController();
        const stInit = ctrl.getState();
        const rPan1 = await ctrl.commitSnapshot({ cx: "260", cy: "90", zoom: "1", haze: 1.0, width: 320, height: 180, viewportSnapshotId: 1, ticket: 2, generation: stInit.generation, treeHex: tHex });
        const rPan2 = await ctrl.commitSnapshot({ cx: "520", cy: "90", zoom: "1", haze: 1.0, width: 320, height: 180, viewportSnapshotId: 1, ticket: 3, generation: stInit.generation, treeHex: tHex });
        const rRev1 = await ctrl.commitSnapshot({ cx: "260", cy: "90", zoom: "1", haze: 1.0, width: 320, height: 180, viewportSnapshotId: 1, ticket: 4, generation: stInit.generation, treeHex: tHex });
        const rRet0 = await ctrl.commitSnapshot({ cx: "160", cy: "90", zoom: "1", haze: 1.0, width: 320, height: 180, viewportSnapshotId: 1, ticket: 5, generation: stInit.generation, treeHex: tHex });
        const rZoomIn = await ctrl.commitSnapshot({ cx: "160", cy: "90", zoom: "1.75", haze: 1.0, width: 320, height: 180, viewportSnapshotId: 1, ticket: 6, generation: stInit.generation, treeHex: tHex });
        const rZoomOut = await ctrl.commitSnapshot({ cx: "160", cy: "90", zoom: "0.5", haze: 1.0, width: 320, height: 180, viewportSnapshotId: 1, ticket: 7, generation: stInit.generation, treeHex: tHex });
        const rResizeUp = await ctrl.commitSnapshot({ cx: "160", cy: "90", zoom: "1", haze: 1.0, width: 480, height: 270, viewportSnapshotId: 2, ticket: 8, generation: stInit.generation, treeHex: tHex });
        const rStaleVp = await ctrl.commitSnapshot({ cx: "160", cy: "90", zoom: "1", haze: 1.0, width: 320, height: 180, viewportSnapshotId: 1, ticket: 9, generation: stInit.generation, treeHex: tHex });
        const rResizeBack = await ctrl.commitSnapshot({ cx: "160", cy: "90", zoom: "1", haze: 1.0, width: 320, height: 180, viewportSnapshotId: 3, ticket: 10, generation: stInit.generation, treeHex: tHex });
        return {
          init: stInit,
          steps: [rPan1, rPan2, rRev1, rRet0, rZoomIn, rZoomOut, rResizeUp, rResizeBack].map((r) => ({
            ok: r.ok,
            pixel_sha256: r.pixel_sha256,
            width: r.width,
            height: r.height,
            pool: r.plan?.pool_near_forest || null,
            draw_count: r.plan?.draws?.length || 0,
          })),
          stale_vp: { ok: rStaleVp.ok, error: rStaleVp.error },
          finalState: window.__jenevelleV5State,
        };
      }, treeHex);

      await tel.drainCspEvents();
      const cspOk =
        tel.consoleErrors.length === 0 &&
        tel.pageErrors.length === 0 &&
        tel.applicationCspViolations.length === 0;
      const allStepsOk = seq.steps.every((s) => s.ok === true && s.draw_count > 0);
      const uniqueShas = new Set([seq.init.pixelSha256, ...seq.steps.map((s) => s.pixel_sha256)]).size;
      const poolBoundedOk = seq.steps.every(
        (s) => s.pool && s.pool.live_slots <= 15 && s.pool.retained_map_entries <= 60,
      );
      const staleRefusedOk = seq.stale_vp.ok === false && seq.stale_vp.error === "STALE_VIEWPORT_SNAPSHOT";

      const routeOk =
        preState.manifestVerified === true &&
        preState.admittedCount === 8 &&
        preState.parallaxActive === false &&
        preParallaxReqs.length === 0 &&
        postBridgeReqs.length >= 1 &&
        postRendererReqs.length >= 1 &&
        allStepsOk &&
        uniqueShas >= 4 &&
        poolBoundedOk &&
        staleRefusedOk &&
        cspOk;

      perRoute[route] = {
        ok: routeOk,
        pre_activation_admitted_deferred_count: preState.admittedCount,
        pre_activation_parallax_requests: preParallaxReqs.length,
        post_activation_bridge_fetched: postBridgeReqs.length >= 1,
        post_activation_renderer_fetched: postRendererReqs.length >= 1,
        linear_fbo_format: seq.init.linearFboFormat,
        persistent_session_id: seq.init.sessionId,
        frame_count: seq.finalState.parallaxFrameCount,
        unique_rendered_pixel_sha256_count: uniqueShas,
        final_pixel_sha256: seq.finalState.parallaxPixelSha256,
        final_pool_near_forest: seq.finalState.parallaxPoolNearForest,
        pool_bounded_ok: poolBoundedOk,
        stale_viewport_refused_ok: staleRefusedOk,
        csp_ok: cspOk,
        console_errors: tel.consoleErrors,
        page_errors: tel.pageErrors,
      };
      await ctx.close();
    }
  } finally {
    await srv.close();
  }
  return {
    ok: Object.values(perRoute).every((r) => r.ok === true),
    routes: perRoute,
  };
}

async function main() {
  const opts = parseArgs(process.argv.slice(2));
  const git = getGitTreeInfo(INTEGRATION_ROOT);
  const { server, baseUrl, requestLog } = await startParallaxServer();
  let browser = null;
  try {
    // Pass --enable-unsafe-webgpu so Chromium exposes Dawn/SwiftShader when available, letting us
    // exercise the REAL WGSL GPURenderPipeline + queue.submit + mapAsync path while STILL classifying
    // software/fallback adapters honestly as `software_webgpu` (zero hardware WebGPU credit).
    const launched = await launchBrowser("chromium", {
      args: ["--enable-unsafe-webgpu"],
    });
    browser = launched.browser;
    const context = await browser.newContext({ viewport: { width: 980, height: 640 } });
    const page = await context.newPage();

    const consoleErrors = [];
    const pageErrors = [];
    const cspViolations = [];
    await page.addInitScript(() => {
      window.__CSP_VIOLATIONS__ = [];
      document.addEventListener("securitypolicyviolation", (ev) => {
        window.__CSP_VIOLATIONS__.push({
          violatedDirective: ev.violatedDirective,
          blockedURI: ev.blockedURI,
        });
      });
    });
    page.on("console", (msg) => {
      if (msg.type() === "error") consoleErrors.push(msg.text());
    });
    page.on("pageerror", (err) => pageErrors.push(String(err)));

    await page.goto(`${baseUrl}/parallax/index.html`, { waitUntil: "networkidle" });
    const hydrated = await page.locator("main.shell").getAttribute("data-hydrated");
    const preActivationRequests = requestLog.map((r) => r.url);
    const fetchedParallaxBeforeActivation = preActivationRequests.some(
      (u) => u.includes("parallax-2d-bridge") || u.includes("parallax-2d-renderer"),
    );

    const result = await page.evaluate(
      (treeHex) => window.__RUN_PARALLAX__("/parallax/manifest.app_fast.json", treeHex),
      git.tree,
    );
    const postActivationRequests = requestLog.map((r) => r.url);
    const fetchedBridgeAfterActivation = postActivationRequests.some((u) =>
      u.includes("parallax-2d-bridge"),
    );
    const fetchedRendererAfterActivation = postActivationRequests.some((u) =>
      u.includes("parallax-2d-renderer"),
    );
    const fetchedParallaxAfterActivation =
      fetchedBridgeAfterActivation && fetchedRendererAfterActivation;

    const domCsp = await page.evaluate(() => window.__CSP_VIOLATIONS__ || []);
    cspViolations.push(...domCsp);

    // Always capture showcase PNG bytes to compute `screenshot_sha256` (`P2D-R1-H03`)
    const screenshotBuf = await page.locator("#showcase").screenshot();
    const screenshotSha256 = sha256Text(screenshotBuf.toString("base64"));
    const screenshotBytesSha256 = (await import("node:crypto"))
      .createHash("sha256")
      .update(screenshotBuf)
      .digest("hex");
    if (opts.screenshot) {
      fs.mkdirSync(path.dirname(opts.screenshot), { recursive: true });
      fs.writeFileSync(opts.screenshot, screenshotBuf);
    }

    // Phase B: Verify real production routes `/app_fast` and `/app_baseline` (`P2D-R1-H01`)
    const productionRoutes = await verifyProductionRoutes(browser, launched.engine, git.tree);

    const strictCspOk =
      cspViolations.length === 0 &&
      consoleErrors.length === 0 &&
      pageErrors.length === 0 &&
      Object.values(productionRoutes.routes).every((r) => r.csp_ok === true);
    const deferredOk =
      hydrated === "true" &&
      !fetchedParallaxBeforeActivation &&
      fetchedParallaxAfterActivation &&
      productionRoutes.ok;
    const webgl2Ok = result?.webgl2?.verdict === "passed" && productionRoutes.ok;

    // Phase C (`P2D-R1-H03`): Assemble canonical sealed receipt body with all required provenance fields
    const receiptBodyObj = {
      schema: "jenevelle-v5-parallax-chromium/2",
      generated_at: new Date().toISOString(),
      git,
      browser: { client: launched.client, version: launched.version },
      renderer_generation: result?.renderer_generation ?? 3,
      fixture_asset_hashes: result?.fixture_asset_hashes || {},
      pixel_sha256: result?.pixel_sha256 || null,
      screenshot_sha256: screenshotBytesSha256,
      strict_csp: {
        ok: strictCspOk,
        policy: V5_STRICT_CSP_POLICY,
        csp_violations: cspViolations,
        console_errors: consoleErrors,
        page_errors: pageErrors,
      },
      deferred_activation: {
        ok: deferredOk,
        hydrated: hydrated === "true",
        fetched_before_activation: fetchedParallaxBeforeActivation,
        fetched_after_activation: fetchedParallaxAfterActivation,
        pre_activation_requests: preActivationRequests,
        deferred_chunk_path: result?.deferred_chunk_path || null,
        deferred_chunk_sha256: result?.deferred_chunk_sha256 || null,
        deferred_renderer_path: result?.deferred_renderer_path || null,
        deferred_renderer_sha256: result?.deferred_renderer_sha256 || null,
      },
      production_routes: productionRoutes,
      webgl2: result?.webgl2 || { verdict: "failed" },
      webgpu: result?.webgpu || { classification: "unsupported", verdict: "unknown" },
      overall_webgl2_verdict: strictCspOk && deferredOk && webgl2Ok ? "passed" : "failed",
      overall_hardware_webgpu_verdict:
        result?.webgpu?.classification === "hardware_webgpu" ? "passed" : "unknown",
    };

    const canonicalBodyUtf8 = JSON.stringify(receiptBodyObj, null, 2);
    const bodySha256 = sha256Text(canonicalBodyUtf8);
    const receiptPathLabel = opts.receipt || "parallax-chromium-receipt.json";

    // Run MoonBit's byte-bound receipt evidence gate directly against the exact serialized receipt bytes!
    const sealedReceiptGate = await page.evaluate(
      ({ rPath, rBody, rSha, tHex, gen }) =>
        window.__ADMIT_SEALED_RECEIPT__(rPath, rBody, rSha, tHex, gen),
      {
        rPath: receiptPathLabel,
        rBody: canonicalBodyUtf8,
        rSha: bodySha256,
        tHex: git.tree,
        gen: receiptBodyObj.renderer_generation,
      },
    );

    const receipt = {
      ...receiptBodyObj,
      sealed_receipt_gate: sealedReceiptGate,
      overall_webgl2_verdict:
        strictCspOk && deferredOk && webgl2Ok && sealedReceiptGate.ok ? "passed" : "failed",
      receipt_body_sha256: bodySha256,
      receipt_sha256: bodySha256,
      screenshot_b64_sha256: screenshotSha256,
    };

    if (opts.receipt) {
      fs.mkdirSync(path.dirname(opts.receipt), { recursive: true });
      fs.writeFileSync(opts.receipt, JSON.stringify(receipt, null, 2) + "\n");
    }
    if (opts.json) {
      console.log(JSON.stringify(receipt, null, 2));
    } else {
      console.log(
        `PARALLAX_CHROMIUM: webgl2=${receipt.overall_webgl2_verdict} hardware_webgpu=${receipt.overall_hardware_webgpu_verdict} webgpu_class=${receipt.webgpu.classification} webgpu_submit=${receipt.webgpu.native_submit_verified} csp=${strictCspOk} deferred=${deferredOk} prod_routes=${productionRoutes.ok} sealed_gate=${sealedReceiptGate.ok} fbo=${receipt.webgl2.linear_fbo_format} renderer="${receipt.webgl2.renderer}"`,
      );
    }
    if (receipt.overall_webgl2_verdict !== "passed") {
      process.exitCode = 1;
    }
  } finally {
    if (browser) await browser.close();
    server.close();
  }
}

main().catch((err) => {
  console.error("PARALLAX_CHROMIUM_ERROR:", err);
  process.exit(1);
});
