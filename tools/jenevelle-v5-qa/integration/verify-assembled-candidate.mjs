#!/usr/bin/env node
// Wave 2B2 (`N10-B2`) Assembled 10-Package Candidate Live Browser Verifier.
// Serves the compiled MoonBit `v5_browser/bridge/bridge.js` strictly as a
// content-addressed post-hydration compiled payload (NEVER in the <=16,384 B
// eager loader closure), executes `v5_assemble_candidate_json` and
// `v5_admit_evidence_json` LIVE inside strict-CSP Chromium & Brave for both
// `app_fast` and `app_baseline`, and verifies zero CSP/console/page errors.

import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import {
  INTEGRATION_ROOT,
  brotliQ11W22Size,
  getGitTreeInfo,
  installPageTelemetry,
  launchBrowser,
  sha256Buf,
} from "../browser-harness.mjs";
import { startServer } from "../server.mjs";

export async function verifyCompiledCandidateInBrowser(bridgeJsPath, browserName = "chromium") {
  if (!fs.existsSync(bridgeJsPath)) {
    throw new Error(`Missing compiled MoonBit bridge JS artifact: ${bridgeJsPath}`);
  }
  const bridgeBuf = fs.readFileSync(bridgeJsPath);
  const bridgeSha = sha256Buf(bridgeBuf);
  const bridgeUrlPath = `/assets/v5/compiled/v5_browser_bridge.${bridgeSha}.mjs`;
  const git = getGitTreeInfo(INTEGRATION_ROOT);

  const extraRoutes = (_req, res, url, sendHeaders) => {
    if (url.pathname === bridgeUrlPath) {
      sendHeaders(200, "application/javascript; charset=utf-8", {
        "Content-Length": String(bridgeBuf.length),
        "Cache-Control": "public, max-age=31536000, immutable",
      });
      res.end(bridgeBuf);
      return true;
    }
    return false;
  };

  const srv = await startServer(0, { extraRoutes });
  const launched = await launchBrowser(browserName);
  try {
    const perFlavor = {};
    const violations = [];

    for (const flavor of ["app_fast", "app_baseline"]) {
      const route = flavor === "app_fast" ? "/app_fast" : "/app_baseline";
      const ctx = await launched.browser.newContext({ viewport: { width: 1280, height: 720 } });
      const page = await ctx.newPage();
      const tel = await installPageTelemetry(page, { engine: launched.engine });

      await page.goto(`${srv.baseUrl}${route}`, { waitUntil: "load" });
      await page.waitForFunction(
        () => Boolean(window.__jenevelleV5State?.markMap?.deferred_bootstrap_admitted !== undefined),
        { timeout: 10000 },
      );

      // Confirm compiled MoonBit bridge was NOT fetched eagerly prior to dynamic post-hydration load
      const preImportCompiledReqs = tel.requests
        .map((r) => new URL(r.url).pathname)
        .filter((p) => p.includes("/compiled/"));

      // Dynamically import the content-addressed compiled 10-package MoonBit candidate inside strict CSP
      const bridgeResult = await page.evaluate(
        async ({ modUrl, treeSha, bridgeHash }) => {
          const mod = await import(modUrl);
          const rev = "a3878669dc6f2048804109181d93856f770c4f7710c748e217486369bc332f22";
          const prof = "3478f4643c87ae2f9eba3875a125a5ab0baf5de8e0557df98bba283381054146";
          const wgpu = JSON.parse(mod.v5_assemble_candidate_json("webgpu", treeSha, rev, rev, prof, 1));
          const gl = JSON.parse(mod.v5_assemble_candidate_json("webgl2", treeSha, rev, rev, prof, 1));
          const evOk = JSON.parse(
            mod.v5_admit_evidence_json("SWB5-124", treeSha, treeSha, "empirical", "passed", "passed", "L0", "L0", bridgeHash),
          );
          const evInflated = JSON.parse(
            mod.v5_admit_evidence_json("SWB5-081", treeSha, treeSha, "empirical", "unknown", "passed", "L0", "L0", bridgeHash),
          );
          return {
            cspPolicy: mod.v5_strict_csp_policy(),
            wgpu,
            gl,
            evOk,
            evInflated,
          };
        },
        { modUrl: bridgeUrlPath, treeSha: git.tree, bridgeHash: bridgeSha },
      );

      await tel.drainCspEvents();
      await ctx.close();

      const ok =
        preImportCompiledReqs.length === 0 &&
        Boolean(bridgeResult.wgpu?.ok) &&
        Boolean(bridgeResult.gl?.ok) &&
        bridgeResult.wgpu.material_ubo_bytes === 256 &&
        bridgeResult.wgpu.fragment_unit_count <= 16 &&
        bridgeResult.wgpu.opaque_draw_count === 2 &&
        bridgeResult.wgpu.blend_draw_count === 1 &&
        bridgeResult.gl.hardware_evidence_class === "webgl2_fallback" &&
        Boolean(bridgeResult.evOk?.ok) &&
        bridgeResult.evInflated?.ok === false &&
        tel.applicationCspViolations.length === 0 &&
        tel.consoleErrors.length === 0 &&
        tel.pageErrors.length === 0;

      if (!ok) {
        violations.push(`${flavor} (${browserName}): compiled candidate verification failed`);
      }

      perFlavor[flavor] = {
        ok,
        pre_import_compiled_requests: preImportCompiledReqs.length,
        csp_violations: tel.applicationCspViolations.length,
        console_errors: tel.consoleErrors.length,
        page_errors: tel.pageErrors.length,
        webgpu_assembly: bridgeResult.wgpu,
        webgl2_assembly: bridgeResult.gl,
        evidence_kernel_positive_ok: Boolean(bridgeResult.evOk?.ok),
        evidence_kernel_negative_rejected: bridgeResult.evInflated?.ok === false,
      };
    }

    return {
      schema: "jenevelle-v5-compiled-candidate-browser-check/1",
      verdict: violations.length === 0 ? "passed" : "failed",
      evidence_tier: "L0",
      browser: launched.version,
      compiled_bridge_artifact: {
        url_path: bridgeUrlPath,
        raw_bytes: bridgeBuf.byteLength,
        brotli_q11_w22_bytes: brotliQ11W22Size(bridgeBuf),
        sha256: bridgeSha,
        accounting_category: "compiled_moonbit_payload_deferred",
      },
      per_flavor: perFlavor,
      violations,
    };
  } finally {
    await launched.browser.close();
    await srv.close();
  }
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const args = process.argv.slice(2);
  let bridgePath = "/home/charl/.cache/ai-scratch/v5-w2b2-n10/js/release/build/v5_browser/bridge/bridge.js";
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
    `verdict=${rep.verdict} compiled_candidate_browser=${browser} bridge_raw=${rep.compiled_bridge_artifact.raw_bytes}B bridge_br=${rep.compiled_bridge_artifact.brotli_q11_w22_bytes}B sha256=${rep.compiled_bridge_artifact.sha256}`,
  );
  process.exit(rep.verdict === "passed" ? 0 : 1);
}
