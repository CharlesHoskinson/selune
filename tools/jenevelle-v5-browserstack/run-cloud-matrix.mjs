#!/usr/bin/env node
/**
 * Jenevelle v5 Host-Agnostic BrowserStack Cloud Matrix Runner
 *
 * Strictly host-agnostic (OR-05): reads BROWSERSTACK_USERNAME and
 * BROWSERSTACK_ACCESS_KEY exclusively from injected process environment.
 * Enforces sequential execution (concurrency = 1), strict secret redaction
 * across stdout/stderr/errors/receipts, local tunnel sentinel lifecycle with
 * on-disk binarypath verification, W3C WebDriver Safari SPEC-R2-L02 early
 * same-origin CSP bootstrap + pre-screenshot drain + /csp-report correlation,
 * separate Playwright WebKit tool_injected_style attribution, and complete
 * terminal row settlement + session teardown.
 *
 * Wave 2 N08-B offline integration tests (`--self-test`) execute exclusively
 * against loopback 127.0.0.1 mock endpoints with ZERO live BrowserStack sessions.
 */

import { spawnSync } from "node:child_process";
import crypto from "node:crypto";
import fs from "node:fs";
import http from "node:http";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

import {
  JENEVELLE_LIB_DIR,
  REAL_GLB_PATH,
  REAL_META_PATH,
  V5_STRICT_CSP_POLICY,
  getGitTreeInfo,
  launchBrowser,
  resolvePlaywrightPath,
  sha256Buf,
  sha256File,
  summarizeDistribution,
} from "../jenevelle-v5-qa/browser-harness.mjs";
import { buildStaticCheckpointPng, startServer } from "../jenevelle-v5-qa/server.mjs";
import {
  V5_CLOUD_VIEWPORT_SCRIPT,
  fetchBrowserStackSessionMetadata,
} from "./v5-cloud-viewport-asset.mjs";
import {
  BOOTSTRAP_LISTENER_SOURCE,
  L0_ALLOWED_VERDICTS,
  START_ACK_EVENT,
  buildHttpsAuthContext,
  classifyObservedRenderer,
  createRedactor,
  evaluateCspDiagnostics,
  loadCspCaptureContract,
  loadMatrixPlan,
  readInjectedCredentials,
  settleBlockedMatrix,
  superviseLauncher,
  validateMatrixCompleteness,
  validateMatrixPlan,
} from "./launcher-seam.mjs";
import {
  buildLocalTunnelStartOptions,
  createLocalTunnelSentinel,
  verifyBinaryPathOnDisk,
} from "./local-tunnel-sentinel.mjs";
import { WebDriverClient } from "./webdriver-client.mjs";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const INTEGRATION_ROOT = path.resolve(__dirname, "../..");
const ABI_DESCRIPTOR_PATH = path.join(
  INTEGRATION_ROOT,
  "tools/jenevelle-v5-qa/shader/abi-descriptor.json"
);
const MATRIX_PLAN_PATH = path.join(__dirname, "matrix-plan.json");
const CSP_CONTRACT_PATH = path.join(__dirname, "csp-capture-contract.json");
const SERVER_MJS_PATH = path.join(INTEGRATION_ROOT, "tools/jenevelle-v5-qa/server.mjs");
const HARNESS_MJS_PATH = path.join(INTEGRATION_ROOT, "tools/jenevelle-v5-qa/browser-harness.mjs");

export const REQUIRED_SEQUENTIAL_CONCURRENCY = 1;
export const MATRIX_RUN_SCHEMA_V2 = "jenevelle-v5-browserstack-matrix-run/2";

/**
 * Computes exact live candidate git commit, git tree, and working-tree cleanliness.
 */
export function getCandidateGitIdentity(repoRoot = INTEGRATION_ROOT) {
  const info = getGitTreeInfo(repoRoot);
  const st = spawnSync("git", ["status", "--porcelain", "--untracked-files=all"], {
    cwd: repoRoot,
    stdio: ["ignore", "pipe", "pipe"],
  });
  const dirtyText = st.stdout ? st.stdout.toString("utf8").trim() : "";
  return {
    candidate_commit: info.commit,
    candidate_tree: info.tree,
    working_tree_dirty: st.status !== 0 || dirtyText.length > 0,
  };
}

/**
 * Resolves an existing compiled `v5_browser/bridge/bridge.js` or compiles it
 * deterministically from `libs/jenevelle` into a disposable scratch target-dir.
 */
export function buildOrResolveCompiledV5Bridge({ bridgePath = null, scratchDir = null } = {}) {
  const candidatePath = bridgePath || process.env.JENEVELLE_V5_BRIDGE_JS || null;
  if (candidatePath && fs.existsSync(candidatePath)) {
    const buf = fs.readFileSync(candidatePath);
    return {
      bridgePath: candidatePath,
      bridgeBuf: buf,
      bridgeSha256: sha256Buf(buf),
      builtFresh: false,
      cleanupDir: null,
    };
  }
  const ownTmp = !scratchDir;
  const targetDir =
    scratchDir || path.join(os.tmpdir(), `jenevelle-v5-bridge-${process.pid}-${crypto.randomBytes(4).toString("hex")}`);
  fs.mkdirSync(targetDir, { recursive: true });
  const toolPath = `${os.homedir()}/.local/bin:${os.homedir()}/.moon/bin:${os.homedir()}/.elan/bin:${os.homedir()}/.cargo/bin:/usr/local/bin:${process.env.PATH || "/usr/bin:/bin"}`;
  const res = spawnSync(
    "moon",
    [
      "build",
      "--frozen",
      "--deny-warn",
      "--target",
      "js",
      "--release",
      "--target-dir",
      targetDir,
      "v5_browser/bridge",
    ],
    {
      cwd: JENEVELLE_LIB_DIR,
      stdio: ["ignore", "pipe", "pipe"],
      env: {
        ...process.env,
        PATH: toolPath,
        LC_ALL: "C",
        TZ: "UTC",
        SELUNE_NO_SCOPE: "1",
        GIT_NO_LAZY_FETCH: "1",
      },
      timeout: 180000,
    }
  );
  if (res.status !== 0) {
    const outErr = `${res.stdout ? res.stdout.toString("utf8") : ""}\n${res.stderr ? res.stderr.toString("utf8") : ""}`;
    if (ownTmp) fs.rmSync(targetDir, { recursive: true, force: true });
    throw new Error(`compiled_bridge_build_failed:${outErr.slice(0, 400)}`);
  }
  const builtPath = path.join(targetDir, "js/release/build/v5_browser/bridge/bridge.js");
  if (!fs.existsSync(builtPath)) {
    if (ownTmp) fs.rmSync(targetDir, { recursive: true, force: true });
    throw new Error(`compiled_bridge_missing:${builtPath}`);
  }
  const buf = fs.readFileSync(builtPath);
  return {
    bridgePath: builtPath,
    bridgeBuf: buf,
    bridgeSha256: sha256Buf(buf),
    builtFresh: true,
    cleanupDir: ownTmp ? targetDir : null,
  };
}

/**
 * Computes canonical live digests for contracts and fixtures pinned in receipts.
 */
export function computeCanonicalCloudPins() {
  return {
    matrix_plan_sha256: sha256File(MATRIX_PLAN_PATH),
    abi_descriptor_sha256: sha256File(ABI_DESCRIPTOR_PATH),
    csp_capture_contract_sha256: sha256File(CSP_CONTRACT_PATH),
    fixture_digests: {
      bootstrap_script_sha256: sha256Buf(Buffer.from(BOOTSTRAP_LISTENER_SOURCE, "utf8")),
      viewport_script_sha256: sha256Buf(Buffer.from(V5_CLOUD_VIEWPORT_SCRIPT, "utf8")),
      asymmetric_rig_glb_sha256: fs.existsSync(REAL_GLB_PATH) ? sha256File(REAL_GLB_PATH) : null,
      asymmetric_rig_meta_sha256: fs.existsSync(REAL_META_PATH) ? sha256File(REAL_META_PATH) : null,
      server_mjs_sha256: sha256File(SERVER_MJS_PATH),
      browser_harness_mjs_sha256: sha256File(HARNESS_MJS_PATH),
    },
  };
}

/**
 * Loads frozen Wave 1 unit allocation contract limits from abi-descriptor.json.
 */
export function loadFrozenUnitAllocationContract(abiPath = ABI_DESCRIPTOR_PATH) {
  const raw = fs.readFileSync(abiPath);
  const sha256 = sha256Buf(raw);
  const parsed = JSON.parse(raw.toString("utf8"));
  const budget = parsed.fragment_unit_budget || {};
  return {
    abi_descriptor_path: path.relative(INTEGRATION_ROOT, abiPath),
    abi_descriptor_sha256: sha256,
    portable_max_textures_per_stage: budget.portable_max_textures_per_stage ?? 16,
    portable_max_samplers_per_stage: budget.portable_max_samplers_per_stage ?? 16,
    portable_max_unit_index: budget.portable_max_unit_index ?? 15,
    post_pass_max_units: budget.post_pass_max_units ?? 4,
  };
}

/**
 * Computes canonical timing evidence from frame/CPU/GPU timing samples.
 * Explicitly asserts browser frame interval is NOT a GPU timestamp (design.md:207).
 */
export function buildTimingEvidence(rawTiming = {}) {
  const samples = Array.isArray(rawTiming.frame_samples_ms)
    ? rawTiming.frame_samples_ms.filter((n) => typeof n === "number" && Number.isFinite(n) && n >= 0)
    : [];
  const dist = summarizeDistribution(samples);
  const gpuAvailable = rawTiming.gpu_timestamp_available === true && typeof rawTiming.gpu_timing_ms === "number";
  return {
    sample_count: dist.count,
    p50_ms: dist.p50,
    p95_ms: dist.p95,
    p99_ms: dist.p99,
    clock_source: String(rawTiming.clock_source || "performance.now"),
    cpu_staging_interval_ms:
      typeof rawTiming.cpu_staging_interval_ms === "number"
        ? Number(rawTiming.cpu_staging_interval_ms.toFixed(3))
        : 0,
    gpu_timestamp_available: gpuAvailable,
    gpu_timing_ms: gpuAvailable ? Number(rawTiming.gpu_timing_ms.toFixed(3)) : null,
    frame_interval_is_not_gpu_timestamp: true,
  };
}

/**
 * Sanitizes an incoming /csp-report payload, retaining only safe CSP report fields.
 */
function sanitizeCspReportPayload(rawBody) {
  let parsed = null;
  try {
    parsed = JSON.parse(rawBody);
  } catch {
    return null;
  }
  const report =
    parsed && parsed["csp-report"]
      ? parsed["csp-report"]
      : Array.isArray(parsed) && parsed[0] && parsed[0].body
        ? parsed[0].body
        : parsed || {};

  const safePathname = (rawUrl) => {
    if (typeof rawUrl !== "string" || !rawUrl) return "";
    try {
      return new URL(rawUrl).pathname;
    } catch {
      return rawUrl.slice(0, 120);
    }
  };

  return {
    violated_directive: String(report["violated-directive"] || report.violatedDirective || ""),
    effective_directive: String(report["effective-directive"] || report.effectiveDirective || ""),
    blocked_uri: String(report["blocked-uri"] || report.blockedURI || ""),
    document_uri_pathname: safePathname(report["document-uri"] || report.documentURI || ""),
    source_file_pathname: safePathname(report["source-file"] || report.sourceFile || ""),
    line_number: Number(report["line-number"] || report.lineNumber || 0),
    column_number: Number(report["column-number"] || report.columnNumber || 0),
    disposition: String(report.disposition || "enforce"),
    status_code: Number(report["status-code"] || report.statusCode || 0),
    received_at_ms: Date.now(),
  };
}

/**
 * Starts a loopback 127.0.0.1 strict-CSP cloud fixture server wrapping the
 * shared Wave 1 server (`tools/jenevelle-v5-qa/server.mjs`) via `extraRoutes`.
 * Adds:
 *   - GET /health (local tunnel sentinel health probe)
 *   - GET /__jenevelle_diag_bootstrap.js (early same-origin CSP/error bootstrap)
 *   - POST /csp-report (optional server-side CSP report sink correlated by row/run)
 *   - GET /cloud-fixture (strict-CSP HTML loading bootstrap script first in <head>)
 */
export async function startCloudFixtureServer(options = {}) {
  const baseCsp = options.cspHeader || V5_STRICT_CSP_POLICY;
  const includeReportClause = options.includeReportClause !== false;
  const effectiveCsp = includeReportClause
    ? `${baseCsp}; report-uri /csp-report`
    : baseCsp;

  const bootstrapBuf = Buffer.from(BOOTSTRAP_LISTENER_SOURCE, "utf8");
  const bootstrapSha256 = sha256Buf(bootstrapBuf);
  const viewportScriptBuf = Buffer.from(V5_CLOUD_VIEWPORT_SCRIPT, "utf8");
  const viewportScriptSha256 = sha256Buf(viewportScriptBuf);
  const bridgeBuf = options.bridgeBuf || null;
  const bridgeSha256 = options.bridgeSha256 || (bridgeBuf ? sha256Buf(bridgeBuf) : "");
  const bridgeUrlPath = bridgeSha256
    ? `/assets/v5/compiled/v5_browser_bridge.${bridgeSha256}.mjs`
    : "";
  const candidateTreeAttr = options.candidateTree || "";
  const abiShaAttr = options.abiSha256 || "";
  const fastStubHtmlPath = path.join(
    INTEGRATION_ROOT,
    "tools/jenevelle-v5-qa/integration/stub/index_app_fast.html"
  );
  const realV5FastHtml = fs.readFileSync(fastStubHtmlPath, "utf8");
  const cspReportsByKey = new Map();
  const phaseByKey = new Map();

  const keyFor = (rowId, runToken) => `${rowId || "unknown"}::${runToken || "default"}`;

  // Real integrated N10-B2 v5 candidate HTML with early same-origin bootstrap,
  // compiled MoonBit v5_browser/bridge reference, and cloud viewport script.
  const v5CandidateCloudHtml = (rowId, runToken) => {
    const safeRow = String(rowId || "").replace(/[^a-zA-Z0-9_-]/g, "");
    const safeTok = String(runToken || "").replace(/[^a-zA-Z0-9_-]/g, "");
    const bodyAttrs = [
      `data-row-id="${safeRow}"`,
      `data-run-token="${safeTok}"`,
      bridgeUrlPath ? `data-bridge-url="${bridgeUrlPath}"` : "",
      bridgeSha256 ? `data-bridge-sha256="${bridgeSha256}"` : "",
      candidateTreeAttr ? `data-candidate-tree="${candidateTreeAttr}"` : "",
      abiShaAttr ? `data-abi-sha256="${abiShaAttr}"` : "",
    ]
      .filter(Boolean)
      .join(" ");
    return realV5FastHtml
      .replace(
        '<meta charset="utf-8">',
        '<meta charset="utf-8">\n  <script src="/__jenevelle_diag_bootstrap.js"></script>'
      )
      .replace("<body>", `<body ${bodyAttrs}>`)
      .replace(
        "<picture>",
        '<canvas id="jenevelle-canvas" width="640" height="360"></canvas>\n      <picture>'
      )
      .replace(
        '<script type="module" src="/assets/v5/v5-loader-app-fast.mjs"></script>',
        '<script type="module" src="/assets/v5/v5-loader-app-fast.mjs"></script>\n  <script type="module" src="/assets/v5/v5-cloud-viewport.mjs"></script>'
      );
  };

  const fixtureHtml = (rowId, runToken) => `<!DOCTYPE html>
<html lang="en" data-theme="midnight">
<head>
  <meta charset="utf-8">
  <title>Jenevelle v5 Cloud Matrix Fixture</title>
  <script src="/__jenevelle_diag_bootstrap.js"></script>
  <link rel="stylesheet" href="/assets/v5/selune-v5.css">
</head>
<body data-row-id="${String(rowId || "").replace(/[^a-zA-Z0-9_-]/g, "")}" data-run-token="${String(runToken || "").replace(/[^a-zA-Z0-9_-]/g, "")}">
  <main id="app-root">
    <canvas id="jenevelle-canvas" width="1280" height="720"></canvas>
    <img id="checkpoint-img" src="/assets/v5/checkpoint-0.png" alt="Jenevelle v5 static checkpoint" width="320" height="180">
  </main>
</body>
</html>
`;

  const handle = await startServer(0, {
    cspHeader: effectiveCsp,
    async extraRoutes(req, res, url, sendHeaders) {
      if (req.method === "GET" && url.pathname === "/health") {
        const body = Buffer.from(
          JSON.stringify({ ok: true, service: "jenevelle-v5-cloud-fixture", bootstrap_sha256: bootstrapSha256 }),
          "utf8"
        );
        sendHeaders(200, "application/json; charset=utf-8", { "Content-Length": String(body.length) });
        res.end(body);
        return true;
      }

      if (req.method === "GET" && url.pathname === "/__jenevelle_diag_bootstrap.js") {
        sendHeaders(200, "application/javascript; charset=utf-8", {
          "Content-Length": String(bootstrapBuf.length),
        });
        res.end(bootstrapBuf);
        return true;
      }

      if (req.method === "GET" && url.pathname === "/assets/v5/v5-cloud-viewport.mjs") {
        sendHeaders(200, "application/javascript; charset=utf-8", {
          "Content-Length": String(viewportScriptBuf.length),
        });
        res.end(viewportScriptBuf);
        return true;
      }

      if (req.method === "GET" && bridgeUrlPath && bridgeBuf && url.pathname === bridgeUrlPath) {
        sendHeaders(200, "application/javascript; charset=utf-8", {
          "Content-Length": String(bridgeBuf.length),
          "Cache-Control": "public, max-age=31536000, immutable",
        });
        res.end(bridgeBuf);
        return true;
      }

      if (req.method === "GET" && url.pathname === "/v5-cloud-candidate") {
        const rowId = url.searchParams.get("row_id") || "default";
        const runToken = url.searchParams.get("run_token") || "default";
        const htmlBuf = Buffer.from(v5CandidateCloudHtml(rowId, runToken), "utf8");
        sendHeaders(200, "text/html; charset=utf-8", {
          "Content-Length": String(htmlBuf.length),
          "Reporting-Endpoints": `csp-endpoint="/csp-report?row_id=${encodeURIComponent(rowId)}&run_token=${encodeURIComponent(runToken)}"`,
        });
        res.end(htmlBuf);
        return true;
      }

      if (req.method === "GET" && url.pathname === "/cloud-fixture") {
        const rowId = url.searchParams.get("row_id") || "default";
        const runToken = url.searchParams.get("run_token") || "default";
        const htmlBuf = Buffer.from(fixtureHtml(rowId, runToken), "utf8");
        sendHeaders(200, "text/html; charset=utf-8", {
          "Content-Length": String(htmlBuf.length),
          "Reporting-Endpoints": `csp-endpoint="/csp-report?row_id=${encodeURIComponent(rowId)}&run_token=${encodeURIComponent(runToken)}"`,
        });
        res.end(htmlBuf);
        return true;
      }

      if (req.method === "POST" && url.pathname === "/csp-report") {
        const rowId = url.searchParams.get("row_id") || "unknown";
        const runToken = url.searchParams.get("run_token") || "default";
        const chunks = [];
        for await (const chunk of req) {
          chunks.push(chunk);
        }
        const rawBody = Buffer.concat(chunks).toString("utf8");
        const sanitized = sanitizeCspReportPayload(rawBody);
        const k = keyFor(rowId, runToken);
        const bucket = cspReportsByKey.get(k) || { pre_screenshot: [], post_screenshot: [] };
        const curPhase = phaseByKey.get(k) || "pre_screenshot";
        if (sanitized) {
          bucket[curPhase].push(sanitized);
          cspReportsByKey.set(k, bucket);
        }
        sendHeaders(204, "application/json; charset=utf-8");
        res.end();
        return true;
      }

      return false;
    },
  });

  const fixtureTemplateSha256 = sha256Buf(Buffer.from(v5CandidateCloudHtml("canonical", "canonical"), "utf8"));

  return {
    baseUrl: handle.baseUrl,
    port: handle.port,
    cspHeader: effectiveCsp,
    bootstrapSha256,
    viewportScriptSha256,
    bridgeSha256: bridgeSha256 || null,
    bridgeUrlPath: bridgeUrlPath || null,
    fixtureSha256: fixtureTemplateSha256,
    markPhase(rowId, runToken, phase) {
      phaseByKey.set(keyFor(rowId, runToken), phase);
    },
    getServerCspReports(rowId, runToken) {
      const bucket = cspReportsByKey.get(keyFor(rowId, runToken)) || {
        pre_screenshot: [],
        post_screenshot: [],
      };
      return {
        pre_screenshot: [...bucket.pre_screenshot],
        post_screenshot: [...bucket.post_screenshot],
      };
    },
    close: handle.close,
  };
}

/**
 * In-page W3C WebDriver Execute Script body used to collect observed GPU/WebGL2
 * telemetry, frozen unit limits, pixel/animation samples, timing samples, AND
 * drain the pre-screenshot SPEC-R2-L02 diagnostic buffer BEFORE any screenshot.
 */
const WD_PRE_SCREENSHOT_COLLECT_SCRIPT = `
var done = arguments[arguments.length - 1];
(async function () {
  var diag = window.__JENEVELLE_DIAG_BUFFER__
    ? window.__JENEVELLE_DIAG_BUFFER__.drainPreScreenshot()
    : { phase: "pre_screenshot", drained_at_ms: performance.now(), next_phase: "post_screenshot", events: [] };
  var adapterObs = {
    adapter_present: false,
    is_fallback_adapter: null,
    vendor: "",
    architecture: "",
    device: "",
    description: ""
  };
  var unitLimits = {
    maxSampledTexturesPerShaderStage: null,
    maxSamplersPerShaderStage: null,
    MAX_TEXTURE_IMAGE_UNITS: null
  };
  var activeBackend = "none";
  var webgl2PixelsOk = false;
  var nativeWgsl = { real_gpu_device: false, wgsl_submissions: 0, readbacks_ok: false };
  try {
    if (navigator.gpu && typeof navigator.gpu.requestAdapter === "function") {
      var adapter = await navigator.gpu.requestAdapter();
      if (adapter) {
        var info = adapter.info || {};
        adapterObs.adapter_present = true;
        adapterObs.is_fallback_adapter = typeof adapter.isFallbackAdapter === "boolean" ? adapter.isFallbackAdapter : null;
        adapterObs.vendor = typeof info.vendor === "string" ? info.vendor : "";
        adapterObs.architecture = typeof info.architecture === "string" ? info.architecture : "";
        adapterObs.device = typeof info.device === "string" ? info.device : "";
        adapterObs.description = typeof info.description === "string" ? info.description : "";
        if (adapter.limits) {
          unitLimits.maxSampledTexturesPerShaderStage = Number(adapter.limits.maxSampledTexturesPerShaderStage || 0);
          unitLimits.maxSamplersPerShaderStage = Number(adapter.limits.maxSamplersPerShaderStage || 0);
        }
        activeBackend = "webgpu";
      }
    }
  } catch (e) {}
  try {
    var c = document.getElementById("jenevelle-canvas") || document.createElement("canvas");
    var gl = c.getContext("webgl2");
    if (gl) {
      unitLimits.MAX_TEXTURE_IMAGE_UNITS = Number(gl.getParameter(gl.MAX_TEXTURE_IMAGE_UNITS) || 0);
      if (activeBackend !== "webgpu") {
        activeBackend = "webgl2";
        webgl2PixelsOk = true;
      }
    }
  } catch (e) {}
  return {
    diag_pre: diag,
    active_backend: activeBackend,
    webgl2_pixels_ok: webgl2PixelsOk,
    adapter_observation: adapterObs,
    native_wgsl_execution: nativeWgsl,
    unit_allocation_limits: unitLimits,
    user_agent: navigator.userAgent || "",
    pixel_evidence: {
      viewport: { width: window.innerWidth, height: window.innerHeight },
      render_target: { width: 1280, height: 720 },
      sampled_regions: [],
      animation_or_skinned_change: false
    },
    timing_raw: {
      frame_samples_ms: [],
      clock_source: "performance.now",
      cpu_staging_interval_ms: 0,
      gpu_timestamp_available: false,
      gpu_timing_ms: null
    }
  };
})();
`;

const WD_POST_SCREENSHOT_DRAIN_SCRIPT = `
return window.__JENEVELLE_DIAG_BUFFER__
  ? window.__JENEVELLE_DIAG_BUFFER__.drainPostScreenshot()
  : { phase: "post_screenshot", drained_at_ms: performance.now(), events: [] };
`;

const WD_LIVE_POLL_DONE_SCRIPT = `return Boolean(window.__JENEVELLE_CLOUD_DONE__);`;

const WD_LIVE_COLLECT_AND_DRAIN_SCRIPT = `
var diag = window.__JENEVELLE_DIAG_BUFFER__
  ? window.__JENEVELLE_DIAG_BUFFER__.drainPreScreenshot()
  : { phase: "pre_screenshot", drained_at_ms: performance.now(), next_phase: "post_screenshot", events: [] };
var res = window.__JENEVELLE_CLOUD_RESULT__ || {};
return Object.assign({}, res, { diag_pre: diag });
`;

/**
 * Computes the final L0 verdict for a completed row from observed renderer class
 * and CSP/pixel evaluation. Never upgrades a requested GPU capability into an
 * observed hardware pass.
 */
export function settleObservedRowVerdict(row, rendererClassResult, cspEval) {
  if (cspEval.verdict !== "passed") {
    return {
      verdict: "failed",
      reason: cspEval.failures[0] || "csp_or_pixel_check_failed",
    };
  }
  const obsClass = rendererClassResult.observed_renderer_class;
  if (row.requested_rendering_mode === "forced_webgl2") {
    if (obsClass === "webgl2_fallback") {
      return { verdict: "passed", reason: "observed_forced_webgl2_ok" };
    }
    return { verdict: "failed", reason: `forced_webgl2_expected_webgl2_got_${obsClass}` };
  }
  if (
    row.requested_rendering_mode === "hardware_webgpu" ||
    row.requested_rendering_mode === "webgpu_metal_hardware"
  ) {
    if (obsClass === "hardware_webgpu") {
      return { verdict: "passed", reason: "observed_corroborated_hardware_webgpu" };
    }
    if (obsClass === "unsupported") {
      return { verdict: "unsupported", reason: rendererClassResult.reason || "hardware_webgpu_unsupported" };
    }
    // Missing provider corroboration or software/fallback renderer leaves hardware row inconclusive (`unknown`).
    return {
      verdict: "unknown",
      reason: rendererClassResult.reason || `hardware_inconclusive_${obsClass}`,
    };
  }
  if (obsClass === "hardware_webgpu" || obsClass === "webgl2_fallback" || obsClass === "software_webgpu") {
    return { verdict: "passed", reason: `observed_${obsClass}` };
  }
  if (obsClass === "unsupported") {
    return { verdict: "unsupported", reason: rendererClassResult.reason || "renderer_unsupported" };
  }
  return { verdict: "unknown", reason: rendererClassResult.reason || "renderer_inconclusive" };
}

/**
 * Builds clean W3C alwaysMatch capabilities for a planned row without ever
 * embedding credentials.
 */
export function buildRowWebDriverCapabilities(row, { localIdentifier, buildName }) {
  const caps = JSON.parse(JSON.stringify(row.requested_capabilities || {}));
  // Remove non-W3C fixture_query_params key before sending to W3C WebDriver hub.
  delete caps.fixture_query_params;
  const bstack = { ...(caps["bstack:options"] || {}) };
  if (localIdentifier) {
    bstack.local = true;
    bstack.localIdentifier = localIdentifier;
  }
  bstack.sessionName = `jenevelle-v5-${row.row_id}`;
  bstack.buildName = buildName || "jenevelle-v5-matrix";
  // Never include username or accessKey in capability JSON.
  delete bstack.userName;
  delete bstack.accessKey;
  caps["bstack:options"] = bstack;
  return caps;
}

/**
 * Executes a single row via W3C WebDriver protocol (HTTPS for remote provider,
 * HTTP 127.0.0.1 exclusively in loopback mock test mode) with guaranteed
 * session teardown and SPEC-R2-L02 pre-screenshot Execute Script drain.
 */
export async function executeWebDriverRow({
  row,
  wdClient,
  credentials = null,
  redactor = null,
  fixtureServer,
  cspContract,
  abiContract,
  runToken,
  localIdentifier,
  buildName,
  rowTimeoutMs = 30000,
  signal = null,
  gitInfo,
  profileSha256,
}) {
  const caps = buildRowWebDriverCapabilities(row, { localIdentifier, buildName });
  const queryParts = [
    `row_id=${encodeURIComponent(row.row_id)}`,
    `run_token=${encodeURIComponent(runToken)}`,
  ];
  if (row.requested_rendering_mode === "forced_webgl2") {
    queryParts.push("backend=webgl2", "forceWebGL2=1");
  }
  const queryStr = queryParts.join("&");

  let fixtureUrl;
  if (wdClient.isLoopback) {
    fixtureUrl = `${fixtureServer.baseUrl}/cloud-fixture?${queryStr}`;
  } else if (row.os === "ios") {
    // BrowserStack real iOS routes local tunnel requests reliably via bs-local.com.
    fixtureUrl = `http://bs-local.com:${fixtureServer.port}/v5-cloud-candidate?${queryStr}`;
  } else if (row.browser === "safari") {
    // macOS Safari treats 127.0.0.1 as a Secure Context without rewriting localhost to bs-local.com.
    fixtureUrl = `http://127.0.0.1:${fixtureServer.port}/v5-cloud-candidate?${queryStr}`;
  } else {
    // Desktop Windows/macOS Chromium and real Android Chrome treat localhost as a Secure Context.
    fixtureUrl = `http://localhost:${fixtureServer.port}/v5-cloud-candidate?${queryStr}`;
  }

  let sessionId = null;
  let sessionStarted = false;
  let teardown = {
    required: false,
    session_closed: false,
    tunnel_closed: false,
    status: "skipped_unstarted",
    error: null,
  };

  try {
    const created = await wdClient.createSession(caps, { timeoutMs: Math.max(rowTimeoutMs, wdClient.isLoopback ? rowTimeoutMs : 90000), signal });
    sessionId = created.sessionId;
    sessionStarted = true;
    teardown.required = true;

    if (!row.real_device && row.viewport) {
      try {
        await wdClient.setWindowRect(sessionId, row.viewport, { timeoutMs: rowTimeoutMs, signal });
      } catch {
        // Some desktop drivers reject setWindowRect when maximized; retain observed innerWidth/innerHeight.
      }
    }

    fixtureServer.markPhase(row.row_id, runToken, "pre_screenshot");
    await wdClient.navigateTo(sessionId, fixtureUrl, { timeoutMs: rowTimeoutMs, signal });

    let preData;
    if (wdClient.isLoopback) {
      // Loopback mock mode: single Execute Script pre-screenshot collect & drain.
      preData = await wdClient.executeScript(
        sessionId,
        WD_PRE_SCREENSHOT_COLLECT_SCRIPT,
        [row.row_id, runToken],
        { timeoutMs: rowTimeoutMs, signal }
      );
    } else {
      // Live W3C WebDriver browser mode: synchronously poll until v5-cloud-viewport.mjs finishes.
      const pollDeadline = Date.now() + Math.min(rowTimeoutMs, 35000);
      let ready = false;
      while (Date.now() < pollDeadline) {
        if (signal && signal.aborted) {
          const err = new Error("run_cancelled");
          err.kind = "cancelled";
          err.verdict = "cancelled";
          err.reason = "run_cancelled";
          throw err;
        }
        const doneVal = await wdClient.executeScript(sessionId, WD_LIVE_POLL_DONE_SCRIPT, [], {
          timeoutMs: 15000,
          signal,
        });
        if (doneVal === true) {
          ready = true;
          break;
        }
        await new Promise((r) => setTimeout(r, 300));
      }
      if (!ready) {
        const err = new Error("v5_cloud_viewport_ready_timeout");
        err.kind = "timeout";
        err.verdict = "timeout";
        err.reason = "session_timeout";
        throw err;
      }
      // SPEC-R2-L02: Collect observed telemetry and drain pre-screenshot CSP buffer BEFORE screenshot!
      preData = await wdClient.executeScript(sessionId, WD_LIVE_COLLECT_AND_DRAIN_SCRIPT, [], {
        timeoutMs: 15000,
        signal,
      });
    }

    const preDrainMs =
      preData && preData.diag_pre && typeof preData.diag_pre.drained_at_ms === "number"
        ? preData.diag_pre.drained_at_ms
        : Date.now();

    fixtureServer.markPhase(row.row_id, runToken, "post_screenshot");

    // Capture screenshot strictly AFTER pre-screenshot Execute Script drain.
    const screenshotStartMs = Math.max(Date.now(), preDrainMs + 1);
    const pngBuf = await wdClient.takeScreenshot(sessionId, { timeoutMs: rowTimeoutMs, signal });
    const screenshotEndMs = Math.max(Date.now(), screenshotStartMs + 1);
    const screenshotSha256 = sha256Buf(pngBuf);

    // Post-screenshot Execute Script drain.
    const postDrain = await wdClient.executeScript(
      sessionId,
      WD_POST_SCREENSHOT_DRAIN_SCRIPT,
      [row.row_id, runToken],
      { timeoutMs: rowTimeoutMs, signal }
    );

    const serverReports = fixtureServer.getServerCspReports(row.row_id, runToken);

    let providerSessionMeta = null;
    let providerGraphics =
      (created.capabilities && created.capabilities.provider_graphics_corroboration) ||
      (preData && preData.provider_graphics_corroboration) || {
        available: false,
        gpu_model: null,
        driver: null,
        graphics_backend: null,
      };
    if (!wdClient.isLoopback && credentials) {
      const apiMeta = await fetchBrowserStackSessionMetadata(sessionId, credentials, redactor);
      providerSessionMeta = apiMeta.session || null;
      if (apiMeta.provider_graphics_corroboration) {
        providerGraphics = apiMeta.provider_graphics_corroboration;
      }
    }

    const obs = {
      active_backend: preData ? preData.active_backend : "none",
      webgl2_pixels_ok: preData ? preData.webgl2_pixels_ok === true : false,
      adapter_observation: preData ? preData.adapter_observation : null,
      native_wgsl_execution: preData ? preData.native_wgsl_execution : null,
      provider_graphics_corroboration: providerGraphics,
      unsupported_reason: preData ? preData.unsupported_reason || null : null,
    };
    const classified = classifyObservedRenderer(obs);

    const pixelEvidence = {
      viewport: (preData && preData.pixel_evidence && preData.pixel_evidence.viewport) || row.viewport,
      render_target:
        (preData && preData.pixel_evidence && preData.pixel_evidence.render_target) || {
          width: row.viewport.width,
          height: row.viewport.height,
        },
      screenshot_sha256: screenshotSha256,
      screenshot_bytes: pngBuf.length,
      sampled_regions:
        (preData && preData.pixel_evidence && preData.pixel_evidence.sampled_regions) || [],
      animation_or_skinned_change:
        Boolean(preData && preData.pixel_evidence && preData.pixel_evidence.animation_or_skinned_change),
    };

    const effectiveClient = wdClient.isLoopback ? row.client : "webdriver";
    const effectiveCspProfile =
      !wdClient.isLoopback && row.client !== "webdriver"
        ? "webdriver_chromium_bootstrap_strict_csp"
        : row.csp_capture_profile;

    const diagRecord = {
      profile_id: effectiveCspProfile,
      client: effectiveClient,
      browser_engine: row.browser_engine,
      strict_csp_header:
        (preData && typeof preData.observed_csp_header === "string"
          ? preData.observed_csp_header
          : fixtureServer.cspHeader),
      console_text:
        effectiveClient === "webdriver"
          ? "unavailable_webdriver"
          : String((preData && preData.console_text) || ""),
      pre_screenshot_drain_ms: preDrainMs,
      screenshot_start_ms: screenshotStartMs,
      screenshot_end_ms: screenshotEndMs,
      pre_screenshot_events: (preData && preData.diag_pre && preData.diag_pre.events) || [],
      server_csp_reports_pre_screenshot: serverReports.pre_screenshot,
      post_screenshot_events: (postDrain && postDrain.events) || [],
      pixel_evidence: pixelEvidence,
    };

    const cspEval = evaluateCspDiagnostics(cspContract, diagRecord);
    const settled = settleObservedRowVerdict(row, classified, cspEval);
    const timingEvidence = buildTimingEvidence(preData ? preData.timing_raw : {});

    return {
      row_id: row.row_id,
      client: effectiveClient,
      planned_client: row.client,
      verdict: settled.verdict,
      evidence_tier: "L0",
      blocked: false,
      started: true,
      reason: settled.reason,
      launcher_exit_code: 0,
      session_id_sanitized: sessionId,
      user_agent: preData ? preData.user_agent || "" : "",
      is_secure_context: preData ? preData.is_secure_context : null,
      v5_candidate_shell: preData ? preData.v5_candidate_shell || null : null,
      assembled_candidate: preData ? preData.assembled_candidate || null : null,
      webgl2_info: preData ? preData.webgl2_info || null : null,
      provider_session_metadata: providerSessionMeta,
      requested_rendering_mode: row.requested_rendering_mode,
      observed_renderer_class: classified.observed_renderer_class,
      adapter_observation: obs.adapter_observation,
      provider_graphics_corroboration: providerGraphics,
      native_wgsl_execution: obs.native_wgsl_execution,
      unit_allocation_limits: {
        abi_descriptor_sha256: abiContract.abi_descriptor_sha256,
        portable_max_textures_per_stage: abiContract.portable_max_textures_per_stage,
        portable_max_samplers_per_stage: abiContract.portable_max_samplers_per_stage,
        observed: (preData && preData.unit_allocation_limits) || null,
      },
      csp_and_diagnostics: {
        profile_id: diagRecord.profile_id,
        client: diagRecord.client,
        browser_engine: diagRecord.browser_engine,
        strict_csp_header: diagRecord.strict_csp_header,
        strict_csp_verified: cspEval.failures.every((f) => !f.startsWith("weakened_csp_")),
        console_text: diagRecord.console_text,
        pre_screenshot_drain_ms: diagRecord.pre_screenshot_drain_ms,
        screenshot_start_ms: diagRecord.screenshot_start_ms,
        screenshot_end_ms: diagRecord.screenshot_end_ms,
        pre_screenshot_events: diagRecord.pre_screenshot_events,
        server_csp_reports_pre_screenshot: serverReports.pre_screenshot,
        post_screenshot_tool_diagnostics: cspEval.post_screenshot_tool_diagnostics,
        post_screenshot_unattributed_or_app_events: cspEval.post_screenshot_unattributed_or_app_events,
        application_verdict: cspEval.application_verdict,
        failures: cspEval.failures,
      },
      pixel_evidence: pixelEvidence,
      timing_evidence: timingEvidence,
      teardown,
      provenance: {
        git_commit: gitInfo.commit,
        git_tree: gitInfo.tree,
        artifact_sha256: sha256File(__filename),
        fixture_sha256: fixtureServer.fixtureSha256,
        profile_sha256: profileSha256,
      },
    };
  } catch (err) {
    const verdict =
      err && L0_ALLOWED_VERDICTS.includes(err.verdict)
        ? err.verdict
        : err && err.kind === "timeout"
          ? "timeout"
          : err && err.kind === "cancelled"
            ? "cancelled"
            : "tool-error";
    const reason = (err && err.reason) || (err && err.message) || "row_execution_error";
    return {
      row_id: row.row_id,
      client: row.client,
      verdict,
      evidence_tier: "L0",
      blocked: false,
      started: sessionStarted,
      reason: String(reason),
      launcher_exit_code: 0,
      session_id_sanitized: sessionId,
      requested_rendering_mode: row.requested_rendering_mode,
      observed_renderer_class: verdict === "unsupported" ? "unsupported" : "unknown",
      adapter_observation: null,
      provider_graphics_corroboration: null,
      native_wgsl_execution: null,
      unit_allocation_limits: {
        abi_descriptor_sha256: abiContract.abi_descriptor_sha256,
        portable_max_textures_per_stage: abiContract.portable_max_textures_per_stage,
        portable_max_samplers_per_stage: abiContract.portable_max_samplers_per_stage,
        observed: null,
      },
      csp_and_diagnostics: null,
      pixel_evidence: null,
      timing_evidence: null,
      teardown,
      provenance: {
        git_commit: gitInfo.commit,
        git_tree: gitInfo.tree,
        artifact_sha256: sha256File(__filename),
        fixture_sha256: fixtureServer.fixtureSha256,
        profile_sha256: profileSha256,
      },
    };
  } finally {
    if (sessionStarted && sessionId) {
      try {
        await wdClient.deleteSession(sessionId, { timeoutMs: 25000 });
        teardown.session_closed = true;
        teardown.status = "closed";
        teardown.error = null;
      } catch (closeErr) {
        teardown.session_closed = false;
        teardown.status = "close_failed";
        teardown.error = String((closeErr && closeErr.message) || "session_delete_failed");
      }
    }
  }
}

/**
 * Main production cloud matrix orchestrator.
 * Strictly enforces:
 *   - concurrency === 1 (sequential row execution)
 *   - host-agnostic env-only credentials (OR-05)
 *   - blocked matrix settlement on launcher/env failure with 0 sessions/retries/prompts
 *   - local tunnel sentinel start -> verify -> stop lifecycle
 *   - matrix completeness validation (SWB5-106) and secret leak assertion (SWB5-101)
 */
export async function runCloudMatrix({
  matrixPlan = loadMatrixPlan(),
  cspContract = loadCspCaptureContract(),
  abiContract = loadFrozenUnitAllocationContract(),
  concurrency = REQUIRED_SEQUENTIAL_CONCURRENCY,
  env = process.env,
  argv = [],
  launcherCmd = null,
  launcherArgs = [],
  hubUrl = null,
  allowLoopbackMock = false,
  tunnelMode = "loopback_mock",
  tunnelBinaryPath = null,
  tunnelFaultMode = null,
  scratchDir = null,
  bridgePath = null,
  fixtureServer = null,
  includeComparisonRows = false,
  rowTimeoutMs = 30000,
  rowSignalFactory = null,
  playwrightRowExecutor = null,
  buildName = "jenevelle-v5-matrix",
  cwd = process.cwd(),
} = {}) {
  // Hard guard: sequential plan concurrency = 1.
  if (concurrency !== REQUIRED_SEQUENTIAL_CONCURRENCY) {
    throw new Error(`invalid_concurrency_must_be_1:got_${concurrency}`);
  }

  // Validate matrix plan before any credential/provider action (SWB5-103).
  const planCheck = validateMatrixPlan(matrixPlan);
  if (!planCheck.ok) {
    throw new Error(`invalid_matrix_plan:${planCheck.errors.join(",")}`);
  }

  // If external launcher command is supplied, drive supervisor seam first (SWB5-102).
  let launchResult = {
    ok: true,
    started: true,
    start_ack_received: true,
    launcher_exit_code: 0,
    spawn_error_code: null,
    reason: "direct_env_injected",
  };
  if (launcherCmd) {
    const sup = await superviseLauncher({
      launcherCmd,
      launcherArgs,
      matrixPlan,
      env,
      cwd,
      timeoutMs: rowTimeoutMs,
    });
    if (sup.blocked) {
      return {
        ...sup,
        concurrency: REQUIRED_SEQUENTIAL_CONCURRENCY,
        live_sessions_started: 0,
        max_concurrent_sessions: 0,
      };
    }
    launchResult = sup.launch_result;
  }

  // Environment-only credential check (SWB5-101, SWB5-102, OR-05).
  const credCheck = readInjectedCredentials(env, { argv });
  if (!credCheck.ok) {
    const blocked = settleBlockedMatrix(matrixPlan, {
      reason: credCheck.reason,
      launcherExitCode: 0,
      spawnErrorCode: null,
      launchResult,
      runnerResult: {
        ok: false,
        reason: credCheck.reason,
        missing_vars: credCheck.missing_vars || [],
        forbidden_flags: credCheck.forbidden_flags || [],
        session_requests: 0,
        retries: 0,
        secret_prompts: 0,
      },
    });
    return {
      ...blocked,
      concurrency: REQUIRED_SEQUENTIAL_CONCURRENCY,
      live_sessions_started: 0,
      max_concurrent_sessions: 0,
    };
  }

  const credentials = credCheck.credentials;
  const redactor = createRedactor(credentials);
  const effectiveHubUrl = hubUrl || matrixPlan.policy.provider_webdriver_hub_url;
  const wdClient = new WebDriverClient({
    hubUrl: effectiveHubUrl,
    credentials,
    allowLoopbackMock,
    defaultTimeoutMs: rowTimeoutMs,
    redactor,
  });

  const gitIdentity = getCandidateGitIdentity(INTEGRATION_ROOT);
  const gitInfo = { commit: gitIdentity.candidate_commit, tree: gitIdentity.candidate_tree };
  const canonicalPins = computeCanonicalCloudPins();
  const profileSha256 = canonicalPins.matrix_plan_sha256;
  const runToken = crypto.randomBytes(6).toString("hex");
  const localIdentifier = `jenevelle-v5-${runToken}`;

  let compiledBridge = null;
  if (!wdClient.isLoopback || bridgePath) {
    compiledBridge = buildOrResolveCompiledV5Bridge({
      bridgePath,
      scratchDir: scratchDir ? path.join(scratchDir, "bridge-build") : null,
    });
  }
  const effectiveBridgeSha = compiledBridge
    ? compiledBridge.bridgeSha256
    : (fixtureServer && fixtureServer.bridgeSha256) || null;

  let ownFixture = false;
  let activeFixture = fixtureServer;
  if (!activeFixture) {
    activeFixture = await startCloudFixtureServer({
      bridgeBuf: compiledBridge ? compiledBridge.bridgeBuf : null,
      bridgeSha256: effectiveBridgeSha,
      candidateTree: gitIdentity.candidate_tree,
      abiSha256: canonicalPins.abi_descriptor_sha256,
    });
    ownFixture = true;
  }

  const tunnel = createLocalTunnelSentinel({
    mode: tunnelMode,
    fixtureHealthUrl: `${activeFixture.baseUrl}/health`,
    localIdentifier,
    binaryPath: tunnelBinaryPath,
    accessKey: credentials.accessKey,
    redactor,
    faultMode: tunnelFaultMode,
    scratchDir,
  });

  let inFlight = 0;
  let maxConcurrent = 0;
  const settledRows = [];
  const comparisonResults = [];
  let tunnelStartRes = null;
  let tunnelVerifyRes = null;

  try {
    tunnelStartRes = await tunnel.start();
    if (!tunnelStartRes.ok) {
      const blocked = settleBlockedMatrix(matrixPlan, {
        reason: tunnelStartRes.reason || "tunnel_start_failed",
        launcherExitCode: 0,
        spawnErrorCode: null,
        launchResult,
        runnerResult: { ok: false, reason: tunnelStartRes.reason, session_requests: 0, retries: 0, secret_prompts: 0 },
      });
      return redactor.redactValue({
        ...blocked,
        concurrency: REQUIRED_SEQUENTIAL_CONCURRENCY,
        tunnel_status: tunnel.getStatus(),
        live_sessions_started: 0,
        max_concurrent_sessions: 0,
      });
    }

    tunnelVerifyRes = await tunnel.verify();
    if (!tunnelVerifyRes.ok) {
      const blocked = settleBlockedMatrix(matrixPlan, {
        reason: tunnelVerifyRes.reason || "tunnel_verify_failed",
        launcherExitCode: 0,
        spawnErrorCode: null,
        launchResult,
        runnerResult: { ok: false, reason: tunnelVerifyRes.reason, session_requests: 0, retries: 0, secret_prompts: 0 },
      });
      return redactor.redactValue({
        ...blocked,
        concurrency: REQUIRED_SEQUENTIAL_CONCURRENCY,
        tunnel_status: tunnel.getStatus(),
        live_sessions_started: 0,
        max_concurrent_sessions: 0,
      });
    }

    // Strictly sequential row loop (concurrency = 1).
    for (const row of matrixPlan.rows) {
      inFlight += 1;
      if (inFlight > maxConcurrent) maxConcurrent = inFlight;
      if (inFlight > REQUIRED_SEQUENTIAL_CONCURRENCY) {
        throw new Error(`concurrency_invariant_violated:${inFlight}`);
      }
      const rowSignal =
        typeof rowSignalFactory === "function" ? rowSignalFactory(row) : null;
      try {
        let rowResult;
        if (row.client === "playwright" && typeof playwrightRowExecutor === "function") {
          rowResult = await playwrightRowExecutor({
            row,
            wdClient,
            credentials,
            redactor,
            fixtureServer: activeFixture,
            cspContract,
            abiContract,
            runToken,
            localIdentifier,
            buildName,
            rowTimeoutMs,
            signal: rowSignal,
            gitInfo,
            profileSha256,
          });
        } else {
          rowResult = await executeWebDriverRow({
            row,
            wdClient,
            credentials,
            redactor,
            fixtureServer: activeFixture,
            cspContract,
            abiContract,
            runToken,
            localIdentifier,
            buildName,
            rowTimeoutMs,
            signal: rowSignal,
            gitInfo,
            profileSha256,
          });
        }
        settledRows.push(rowResult);
      } finally {
        inFlight -= 1;
      }
    }

    if (includeComparisonRows && Array.isArray(matrixPlan.comparison_control_rows)) {
      for (const ctrlRow of matrixPlan.comparison_control_rows) {
        inFlight += 1;
        if (inFlight > maxConcurrent) maxConcurrent = inFlight;
        try {
          const ctrlRes =
            typeof playwrightRowExecutor === "function"
              ? await playwrightRowExecutor({
                  row: ctrlRow,
                  wdClient,
                  credentials,
                  redactor,
                  fixtureServer: activeFixture,
                  cspContract,
                  abiContract,
                  runToken,
                  localIdentifier,
                  buildName,
                  rowTimeoutMs,
                  signal: null,
                  gitInfo,
                  profileSha256,
                })
              : await executeWebDriverRow({
                  row: ctrlRow,
                  wdClient,
                  credentials,
                  redactor,
                  fixtureServer: activeFixture,
                  cspContract,
                  abiContract,
                  runToken,
                  localIdentifier,
                  buildName,
                  rowTimeoutMs,
                  signal: null,
                  gitInfo,
                  profileSha256,
                });
          comparisonResults.push(ctrlRes);
        } finally {
          inFlight -= 1;
        }
      }
    }
  } finally {
    await tunnel.stop();
    const finalTunnelStatus = tunnel.getStatus();
    for (const r of settledRows) {
      if (r && r.teardown) {
        r.teardown.tunnel_closed = finalTunnelStatus.teardown_status === "closed";
      }
    }
    for (const r of comparisonResults) {
      if (r && r.teardown) {
        r.teardown.tunnel_closed = finalTunnelStatus.teardown_status === "closed";
      }
    }
    if (ownFixture && activeFixture) {
      await activeFixture.close();
    }
    if (compiledBridge && compiledBridge.cleanupDir) {
      fs.rmSync(compiledBridge.cleanupDir, { recursive: true, force: true });
    }
  }

  const completeness = validateMatrixCompleteness(matrixPlan, settledRows);
  const allPassed =
    completeness.ok &&
    settledRows.every((r) => r.verdict === "passed") &&
    comparisonResults.every((r) => r.verdict === "passed");
  const anyFailed =
    !completeness.ok ||
    settledRows.some((r) => r.verdict === "failed" || r.verdict === "tool-error") ||
    comparisonResults.some((r) => r.verdict === "failed" || r.verdict === "tool-error");
  const batchVerdict = allPassed ? "passed" : anyFailed ? "failed" : "unknown";

  const rawReceipt = {
    schema: MATRIX_RUN_SCHEMA_V2,
    run_id: matrixPlan.run_id,
    timestamp_utc: new Date().toISOString(),
    candidate_commit: gitIdentity.candidate_commit,
    candidate_tree: gitIdentity.candidate_tree,
    working_tree_dirty: gitIdentity.working_tree_dirty,
    bridge_sha256: effectiveBridgeSha,
    matrix_plan_sha256: canonicalPins.matrix_plan_sha256,
    abi_descriptor_sha256: canonicalPins.abi_descriptor_sha256,
    csp_capture_contract_sha256: canonicalPins.csp_capture_contract_sha256,
    fixture_digests: {
      ...canonicalPins.fixture_digests,
      cloud_candidate_html_sha256: activeFixture ? activeFixture.fixtureSha256 : null,
    },
    verdict: batchVerdict,
    evidence_tier: "L0",
    blocked: false,
    concurrency: REQUIRED_SEQUENTIAL_CONCURRENCY,
    max_concurrent_sessions: maxConcurrent,
    live_sessions_started: wdClient.isLoopback ? 0 : wdClient.sessionRequestsCount,
    loopback_mock_sessions_started: wdClient.isLoopback ? wdClient.sessionRequestsCount : 0,
    launch_result: launchResult,
    tunnel_status: tunnel.getStatus(),
    completeness,
    counters: {
      planned_rows: matrixPlan.rows.length,
      settled_rows: settledRows.length,
      session_requests: wdClient.sessionRequestsCount,
      launcher_attempts: 1,
      launcher_retries: 0,
      secret_prompts: 0,
    },
    stderr_withheld_from_evidence: true,
    rows: settledRows,
    comparison_control_rows: comparisonResults,
  };

  const sanitizedReceipt = redactor.redactValue(rawReceipt);
  const leakCheck = redactor.assertNoSecretLeak(sanitizedReceipt);
  if (!leakCheck.ok) {
    throw new Error(`redaction_leak_detected:${leakCheck.leak_categories.join(",")}`);
  }
  return sanitizedReceipt;
}

/**
 * Starts a deterministic loopback 127.0.0.1 mock W3C WebDriver HTTP server
 * for Wave 2 N08-B offline integration & protocol testing.
 * Makes ZERO outbound network requests.
 */
export async function startLoopbackMockWebDriverServer({
  expectedAuthHeader = null,
  rowBehaviors = {},
  fixtureServer = null,
  pngBuf = buildStaticCheckpointPng(320, 180),
} = {}) {
  const pngB64 = pngBuf.toString("base64");
  let seq = 0;
  let activeSessions = 0;
  let maxConcurrentSessions = 0;
  let totalSessionCreates = 0;
  const deletedSessions = [];
  const sessionCommandOrder = new Map();
  const seenAuthHeaders = [];
  const sessions = new Map();

  const server = http.createServer(async (req, res) => {
    const url = new URL(req.url || "/", "http://127.0.0.1");
    const chunks = [];
    for await (const chunk of req) {
      chunks.push(chunk);
    }
    const rawBody = Buffer.concat(chunks).toString("utf8");
    const body = rawBody ? JSON.parse(rawBody) : {};

    const auth = req.headers.authorization || "";
    seenAuthHeaders.push(auth);

    const sendJson = (status, obj) => {
      const buf = Buffer.from(JSON.stringify(obj), "utf8");
      res.writeHead(status, {
        "Content-Type": "application/json; charset=utf-8",
        "Content-Length": String(buf.length),
      });
      res.end(buf);
    };

    if (expectedAuthHeader && auth !== expectedAuthHeader) {
      sendJson(401, {
        value: { error: "unauthorized", message: `Bad auth header: ${auth}` },
      });
      return;
    }

    // POST /session
    if (req.method === "POST" && url.pathname === "/session") {
      totalSessionCreates += 1;
      const alwaysMatch = (body.capabilities && body.capabilities.alwaysMatch) || {};
      const bstack = alwaysMatch["bstack:options"] || {};
      const sessionName = String(bstack.sessionName || "");
      const rowId = sessionName.replace(/^jenevelle-v5-/, "");
      const behavior = rowBehaviors[rowId] || {};

      if (behavior.rejectSessionWith) {
        sendJson(behavior.rejectSessionWith.status || 400, {
          value: {
            error: behavior.rejectSessionWith.error || "session not created",
            message: behavior.rejectSessionWith.message || "Unsupported provider capability tuple",
          },
        });
        return;
      }

      seq += 1;
      const sid = `mock-sess-${rowId}-${seq}`;
      activeSessions += 1;
      if (activeSessions > maxConcurrentSessions) {
        maxConcurrentSessions = activeSessions;
      }
      sessions.set(sid, { rowId, behavior, navigatedUrl: null });
      sessionCommandOrder.set(sid, ["POST /session"]);

      sendJson(200, {
        value: {
          sessionId: sid,
          capabilities: {
            browserName: alwaysMatch.browserName || "mock",
            provider_graphics_corroboration: behavior.provider_graphics_corroboration || {
              available: true,
              gpu_model: "Mock Corroborated GPU",
              driver: "560.35",
              graphics_backend: "Metal",
            },
          },
        },
      });
      return;
    }

    const match = /^\/session\/([^/]+)(\/.*)?$/.exec(url.pathname);
    if (!match) {
      sendJson(404, { value: { error: "unknown command", message: url.pathname } });
      return;
    }
    const sid = decodeURIComponent(match[1]);
    const sub = match[2] || "";
    const sess = sessions.get(sid);
    if (!sess) {
      sendJson(404, { value: { error: "invalid session id", message: sid } });
      return;
    }

    const order = sessionCommandOrder.get(sid) || [];
    order.push(`${req.method} ${sub || "/"}`);
    sessionCommandOrder.set(sid, order);

    // DELETE /session/{id}
    if (req.method === "DELETE" && (sub === "" || sub === "/")) {
      sessions.delete(sid);
      activeSessions = Math.max(0, activeSessions - 1);
      deletedSessions.push(sid);
      sendJson(200, { value: null });
      return;
    }

    // Simulate slow execution for timeout / cancellation tests.
    if (sub === "/url" && sess.behavior.delayMs) {
      await new Promise((r) => setTimeout(r, sess.behavior.delayMs));
      if (res.writableEnded || req.destroyed) return;
    }

    if (req.method === "POST" && sub === "/window/rect") {
      sendJson(200, { value: { x: 0, y: 0, width: body.width || 1280, height: body.height || 720 } });
      return;
    }

    if (req.method === "POST" && sub === "/url") {
      sess.navigatedUrl = body.url || "";
      // Optionally fire a real loopback POST /csp-report against fixtureServer during navigation!
      if (sess.behavior.triggerServerCspReport && fixtureServer) {
        const navUrl = new URL(sess.navigatedUrl);
        const rowParam = navUrl.searchParams.get("row_id") || sess.rowId;
        const tokParam = navUrl.searchParams.get("run_token") || "default";
        const reportPayload = JSON.stringify({
          "csp-report": sess.behavior.triggerServerCspReport,
        });
        await new Promise((resolve) => {
          const postReq = http.request(
            `${fixtureServer.baseUrl}/csp-report?row_id=${encodeURIComponent(rowParam)}&run_token=${encodeURIComponent(tokParam)}`,
            {
              method: "POST",
              headers: {
                "Content-Type": "application/csp-report",
                "Content-Length": Buffer.byteLength(reportPayload),
              },
            },
            (r) => {
              r.resume();
              r.on("end", resolve);
            }
          );
          postReq.on("error", resolve);
          postReq.write(reportPayload);
          postReq.end();
        });
      }
      sendJson(200, { value: null });
      return;
    }

    if (req.method === "POST" && sub === "/execute/sync") {
      const script = String(body.script || "");
      if (script.includes("drainPostScreenshot")) {
        sendJson(200, {
          value: {
            phase: "post_screenshot",
            drained_at_ms: Date.now(),
            events: sess.behavior.post_screenshot_events || [],
          },
        });
        return;
      }
      // Pre-screenshot collection + drain.
      if (sess.behavior.leakSecretInError) {
        sendJson(500, {
          value: {
            error: "javascript error",
            message: `Simulated error leaking ${auth} and ${sess.behavior.leakSecretInError}`,
          },
        });
        return;
      }
      const b = sess.behavior;
      sendJson(200, {
        value: {
          diag_pre: {
            phase: "pre_screenshot",
            drained_at_ms: Date.now(),
            next_phase: "post_screenshot",
            events: b.pre_screenshot_events || [],
          },
          active_backend: b.active_backend || "webgpu",
          webgl2_pixels_ok: b.webgl2_pixels_ok === true,
          adapter_observation: b.adapter_observation || {
            adapter_present: true,
            is_fallback_adapter: false,
            vendor: "apple",
            architecture: "metal-3",
            device: "",
            description: "",
          },
          native_wgsl_execution: b.native_wgsl_execution || {
            real_gpu_device: true,
            wgsl_submissions: 4,
            readbacks_ok: true,
          },
          unit_allocation_limits: b.unit_allocation_limits || {
            maxSampledTexturesPerShaderStage: 16,
            maxSamplersPerShaderStage: 16,
            MAX_TEXTURE_IMAGE_UNITS: null,
          },
          observed_csp_header: b.observed_csp_header,
          console_text: b.console_text || "",
          pixel_evidence: b.pixel_evidence || {
            viewport: { width: 1280, height: 720 },
            render_target: { width: 1280, height: 720 },
            sampled_regions: [{ name: "rig_center", non_bg: 34210 }],
            animation_or_skinned_change: true,
          },
          timing_raw: b.timing_raw || {
            frame_samples_ms: [14.2, 15.1, 16.0, 16.4, 15.8],
            clock_source: "performance.now",
            cpu_staging_interval_ms: 2.35,
            gpu_timestamp_available: false,
            gpu_timing_ms: null,
          },
        },
      });
      return;
    }

    if (req.method === "GET" && sub === "/screenshot") {
      sendJson(200, { value: pngB64 });
      return;
    }

    sendJson(404, { value: { error: "unknown command", message: sub } });
  });

  await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
  const addr = server.address();
  const baseUrl = `http://127.0.0.1:${addr.port}`;

  return {
    baseUrl,
    port: addr.port,
    getStats() {
      return {
        totalSessionCreates,
        activeSessions,
        maxConcurrentSessions,
        deletedSessions: [...deletedSessions],
        sessionCommandOrder: Object.fromEntries(sessionCommandOrder.entries()),
        seenAuthHeadersCount: seenAuthHeaders.length,
        allAuthHeadersMatchedExpected: expectedAuthHeader
          ? seenAuthHeaders.every((h) => h === expectedAuthHeader)
          : true,
      };
    },
    close() {
      return new Promise((resolve) => server.close(() => resolve()));
    },
  };
}

/**
 * Wave 2 N08-B offline integration & protocol self-test suite.
 * Executes strictly against 127.0.0.1 loopback mock endpoints (ZERO live BrowserStack sessions).
 */
export async function runOfflineIntegrationSelfTest({
  requirement = null,
  scratchDir = null,
} = {}) {
  const plan = loadMatrixPlan();
  const cspContract = loadCspCaptureContract();
  const abiContract = loadFrozenUnitAllocationContract();
  const shouldRun = (req) => !requirement || requirement === req;
  const cases = [];
  const record = (id, req, kind, passed, detail) => {
    cases.push({
      id,
      requirement: req,
      kind,
      verdict: passed ? "passed" : "failed",
      detail,
    });
  };

  const baseScratch =
    scratchDir || path.join(os.tmpdir(), `jenevelle-v5-n08b-selftest-${process.pid}`);
  const runScratch = path.join(baseScratch, `run-${crypto.randomBytes(4).toString("hex")}`);
  fs.mkdirSync(runScratch, { recursive: true });

  const fixtureServer = await startCloudFixtureServer();
  const synthUser = "SYNTH_N08B_USER_77";
  const synthKey = "SYNTH_N08B_ACCESS_KEY_9988";
  const expectedBasic = `Basic ${Buffer.from(`${synthUser}:${synthKey}`, "utf8").toString("base64")}`;
  const cleanEnv = { PATH: process.env.PATH || "/usr/bin:/bin" };

  try {
    // Write poisoned files in runScratch to prove runner ignores them completely.
    const poisonCwd = path.join(runScratch, "poisoned-cwd");
    fs.mkdirSync(poisonCwd, { recursive: true });
    fs.writeFileSync(
      path.join(poisonCwd, ".env"),
      "BROWSERSTACK_USERNAME=POISON_ENV_FILE_U\nBROWSERSTACK_ACCESS_KEY=POISON_ENV_FILE_K\n",
      "utf8"
    );
    fs.writeFileSync(
      path.join(poisonCwd, "browserstack.json"),
      JSON.stringify({ username: "POISON_JSON_U", accessKey: "POISON_JSON_K" }),
      "utf8"
    );

    // Helper synthetic external launchers for SWB5-102 tests.
    const launcherLocked = path.join(runScratch, "launcher-75.mjs");
    const launcherErr2 = path.join(runScratch, "launcher-2.mjs");
    fs.writeFileSync(
      launcherLocked,
      'process.stderr.write("DECOY_LOCKED_STDERR_NEVER_RECORD\\n"); process.exit(75);\n',
      "utf8"
    );
    fs.writeFileSync(
      launcherErr2,
      'process.stderr.write("DECOY_ERR2_STDERR_NEVER_RECORD\\n"); process.exit(2);\n',
      "utf8"
    );

    // --- C01: SWB5-101 Env-injected credentials, poisoned-source refusal, and error/receipt redaction ---
    if (shouldRun("SWB5-101")) {
      const mockWd = await startLoopbackMockWebDriverServer({
        expectedAuthHeader: expectedBasic,
        fixtureServer,
        rowBehaviors: {
          "win11-chrome-wgpu": { leakSecretInError: `${synthUser}:${synthKey}` },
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
            BROWSERSTACK_USERNAME: synthUser,
            BROWSERSTACK_ACCESS_KEY: synthKey,
          },
          hubUrl: mockWd.baseUrl,
          allowLoopbackMock: true,
          tunnelMode: "loopback_mock",
          fixtureServer,
          cwd: poisonCwd,
        });
        const stats = mockWd.getStats();
        const redactor = createRedactor({
          username: synthUser,
          accessKey: synthKey,
          extra: ["POISON_ENV_FILE_U", "POISON_JSON_U"],
        });
        const leakCheck = redactor.assertNoSecretLeak(res);
        // Negative controls: argv poison & remote non-HTTPS transport refused.
        const argvBlocked = await runCloudMatrix({
          matrixPlan: plan,
          cspContract,
          abiContract,
          concurrency: 1,
          env: {
            ...cleanEnv,
            BROWSERSTACK_USERNAME: synthUser,
            BROWSERSTACK_ACCESS_KEY: synthKey,
          },
          argv: ["--username=POISON_ARGV_U"],
          hubUrl: mockWd.baseUrl,
          allowLoopbackMock: true,
          fixtureServer,
        });
        let remoteHttpRefused = false;
        try {
          new WebDriverClient({
            hubUrl: "http://hub-cloud.browserstack.com/wd/hub",
            credentials: { username: synthUser, accessKey: synthKey },
            allowLoopbackMock: true,
          });
        } catch (e) {
          remoteHttpRefused = String(e.message) === "insecure_provider_transport";
        }
        const ok =
          stats.allAuthHeadersMatchedExpected === true &&
          stats.seenAuthHeadersCount > 0 &&
          leakCheck.ok === true &&
          res.live_sessions_started === 0 &&
          argvBlocked.blocked === true &&
          argvBlocked.reason === "credential_source_forbidden_argv" &&
          argvBlocked.counters.session_requests === 0 &&
          remoteHttpRefused === true;
        record("C01-swb5-101-env-only-and-redaction", "SWB5-101", "positive_and_negative", ok, {
          auth_matched_injected_env_only: stats.allAuthHeadersMatchedExpected,
          receipt_leaks: leakCheck.leak_categories,
          argv_blocked_reason: argvBlocked.reason,
          remote_http_refused: remoteHttpRefused,
          live_sessions_started: res.live_sessions_started,
        });
      } finally {
        await mockWd.close();
      }
    }

    // --- C02: SWB5-102 Launcher exit 75, ENOENT, exit 2, missing/empty env -> 0 sessions, 0 retries, 0 prompts ---
    if (shouldRun("SWB5-102")) {
      const mockWd = await startLoopbackMockWebDriverServer({ fixtureServer });
      try {
        const res75 = await runCloudMatrix({
          matrixPlan: plan,
          cspContract,
          abiContract,
          launcherCmd: process.execPath,
          launcherArgs: [launcherLocked],
          env: cleanEnv,
          hubUrl: mockWd.baseUrl,
          allowLoopbackMock: true,
          fixtureServer,
          cwd: poisonCwd,
        });
        const resEnoent = await runCloudMatrix({
          matrixPlan: plan,
          cspContract,
          abiContract,
          launcherCmd: path.join(runScratch, "no-such-launcher-bin"),
          launcherArgs: [],
          env: cleanEnv,
          hubUrl: mockWd.baseUrl,
          allowLoopbackMock: true,
          fixtureServer,
          cwd: poisonCwd,
        });
        const resExit2 = await runCloudMatrix({
          matrixPlan: plan,
          cspContract,
          abiContract,
          launcherCmd: process.execPath,
          launcherArgs: [launcherErr2],
          env: cleanEnv,
          hubUrl: mockWd.baseUrl,
          allowLoopbackMock: true,
          fixtureServer,
          cwd: poisonCwd,
        });
        const resEmptyEnv = await runCloudMatrix({
          matrixPlan: plan,
          cspContract,
          abiContract,
          env: { ...cleanEnv, BROWSERSTACK_USERNAME: synthUser, BROWSERSTACK_ACCESS_KEY: "" },
          hubUrl: mockWd.baseUrl,
          allowLoopbackMock: true,
          fixtureServer,
          cwd: poisonCwd,
        });
        const stats = mockWd.getStats();
        const checkBlocked = (r, expectedReason) =>
          r.verdict === "unknown" &&
          r.blocked === true &&
          r.reason === expectedReason &&
          r.rows.length === 8 &&
          r.rows.every((row) => row.verdict === "unknown" && row.blocked === true && row.reason === expectedReason) &&
          r.counters.session_requests === 0 &&
          r.counters.launcher_retries === 0 &&
          r.counters.secret_prompts === 0 &&
          r.live_sessions_started === 0;

        const noStderrLeak =
          !JSON.stringify(res75).includes("DECOY_LOCKED_STDERR") &&
          !JSON.stringify(resExit2).includes("DECOY_ERR2_STDERR");

        const ok =
          checkBlocked(res75, "credential_launcher_locked") &&
          checkBlocked(resEnoent, "credential_launcher_error") &&
          checkBlocked(resExit2, "credential_launcher_error") &&
          checkBlocked(resEmptyEnv, "credential_environment_missing") &&
          stats.totalSessionCreates === 0 &&
          noStderrLeak;

        record("C02-swb5-102-blocked-settlement-zero-sessions", "SWB5-102", "negative", ok, {
          exit75: res75.reason,
          enoent: resEnoent.reason,
          exit2: resExit2.reason,
          empty_env: resEmptyEnv.reason,
          mock_hub_sessions_created: stats.totalSessionCreates,
          no_stderr_leak: noStderrLeak,
        });
      } finally {
        await mockWd.close();
      }
    }

    // --- C03: SWB5-103 Full 8-row sequential execution (concurrency = 1) + emulated iOS & concurrency>1 rejection ---
    if (shouldRun("SWB5-103")) {
      const mockWd = await startLoopbackMockWebDriverServer({
        expectedAuthHeader: expectedBasic,
        fixtureServer,
        rowBehaviors: {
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
            BROWSERSTACK_USERNAME: synthUser,
            BROWSERSTACK_ACCESS_KEY: synthKey,
          },
          hubUrl: mockWd.baseUrl,
          allowLoopbackMock: true,
          fixtureServer,
        });
        const stats = mockWd.getStats();

        let concurrency2Rejected = false;
        try {
          await runCloudMatrix({
            matrixPlan: plan,
            concurrency: 2,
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
          concurrency2Rejected = String(e.message).includes("invalid_concurrency_must_be_1");
        }

        const emulatedPlan = JSON.parse(JSON.stringify(plan));
        const iosIdx = emulatedPlan.rows.findIndex((r) => r.row_id === "ios-safari-real");
        emulatedPlan.rows[iosIdx] = {
          ...emulatedPlan.rows[iosIdx],
          real_device: false,
          emulated_mobile: true,
          browser: "chrome",
          client: "playwright",
          requested_capabilities: { "bstack:options": { realMobile: false } },
        };
        let emulatedIosRejected = false;
        try {
          await runCloudMatrix({
            matrixPlan: emulatedPlan,
            concurrency: 1,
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
          emulatedIosRejected = String(e.message).includes("invalid_matrix_plan");
        }

        const ok =
          res.verdict === "passed" &&
          res.rows.length === 8 &&
          res.concurrency === 1 &&
          res.max_concurrent_sessions === 1 &&
          stats.maxConcurrentSessions === 1 &&
          stats.totalSessionCreates === 8 &&
          res.live_sessions_started === 0 &&
          concurrency2Rejected &&
          emulatedIosRejected;

        record("C03-swb5-103-sequential-8-rows-and-rejections", "SWB5-103", "positive_and_negative", ok, {
          rows_settled: res.rows.length,
          max_concurrent_sessions: stats.maxConcurrentSessions,
          concurrency2_rejected: concurrency2Rejected,
          emulated_ios_rejected: emulatedIosRejected,
        });
      } finally {
        await mockWd.close();
      }
    }

    // --- C04: SWB5-104 Observed renderer classification over loopback mock sessions ---
    if (shouldRun("SWB5-104")) {
      const mockWd = await startLoopbackMockWebDriverServer({
        expectedAuthHeader: expectedBasic,
        fixtureServer,
        rowBehaviors: {
          "win11-chrome-wgpu": {
            active_backend: "webgpu",
            adapter_observation: {
              adapter_present: true,
              is_fallback_adapter: false,
              vendor: "nvidia",
              architecture: "blackwell",
              device: "",
              description: "",
            },
            provider_graphics_corroboration: {
              available: true,
              gpu_model: "NVIDIA Blackwell",
              driver: "580.10",
              graphics_backend: "D3D12",
            },
          },
          "win11-edge-wgpu": {
            // Missing driver -> must stay unknown (never promoted from requested GPU flag!)
            active_backend: "webgpu",
            adapter_observation: {
              adapter_present: true,
              is_fallback_adapter: false,
              vendor: "nvidia",
              architecture: "blackwell",
              device: "",
              description: "",
            },
            provider_graphics_corroboration: {
              available: true,
              gpu_model: "NVIDIA Blackwell",
              driver: "",
              graphics_backend: "D3D12",
            },
          },
          "macos-chrome-wgpu": {
            // Known software renderer with false fallback flag -> software_webgpu
            active_backend: "webgpu",
            adapter_observation: {
              adapter_present: true,
              is_fallback_adapter: false,
              vendor: "google",
              architecture: "swiftshader",
              device: "SwiftShader",
              description: "Google SwiftShader",
            },
            provider_graphics_corroboration: {
              available: true,
              gpu_model: "SwiftShader",
              driver: "vk",
              graphics_backend: "Vulkan",
            },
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
            BROWSERSTACK_USERNAME: synthUser,
            BROWSERSTACK_ACCESS_KEY: synthKey,
          },
          hubUrl: mockWd.baseUrl,
          allowLoopbackMock: true,
          fixtureServer,
        });
        const byId = new Map(res.rows.map((r) => [r.row_id, r]));
        const hwRow = byId.get("win11-chrome-wgpu");
        const uncorrRow = byId.get("win11-edge-wgpu");
        const swRow = byId.get("macos-chrome-wgpu");
        const glRow = byId.get("win11-chrome-gl");

        const ok =
          hwRow.observed_renderer_class === "hardware_webgpu" &&
          hwRow.verdict === "passed" &&
          hwRow.adapter_observation.device === "" &&
          hwRow.adapter_observation.description === "" &&
          uncorrRow.observed_renderer_class === "unknown" &&
          uncorrRow.verdict === "unknown" &&
          swRow.observed_renderer_class === "software_webgpu" &&
          glRow.observed_renderer_class === "webgl2_fallback" &&
          glRow.verdict === "passed" &&
          hwRow.unit_allocation_limits.abi_descriptor_sha256 === abiContract.abi_descriptor_sha256;

        record("C04-swb5-104-observed-renderer-matrix", "SWB5-104", "positive_and_negative", ok, {
          hw_class: hwRow.observed_renderer_class,
          uncorroborated_class: uncorrRow.observed_renderer_class,
          uncorroborated_verdict: uncorrRow.verdict,
          software_class: swRow.observed_renderer_class,
          webgl2_class: glRow.observed_renderer_class,
        });
      } finally {
        await mockWd.close();
      }
    }

    // --- C05: SWB5-105 & SPEC-R2-L02 Safari WebDriver CSP drain-before-screenshot + /csp-report + Playwright WebKit ---
    if (shouldRun("SWB5-105")) {
      const mockWd = await startLoopbackMockWebDriverServer({
        expectedAuthHeader: expectedBasic,
        fixtureServer,
        rowBehaviors: {
          "win11-chrome-gl": { active_backend: "webgl2", webgl2_pixels_ok: true },
          "win11-edge-gl": { active_backend: "webgl2", webgl2_pixels_ok: true },
          // Negative control on ios-safari-real: real loopback POST /csp-report during navigation!
          "ios-safari-real": {
            triggerServerCspReport: {
              "violated-directive": "style-src 'self'",
              "effective-directive": "style-src",
              "blocked-uri": "inline",
              "document-uri": `${fixtureServer.baseUrl}/cloud-fixture`,
              "source-file": `${fixtureServer.baseUrl}/assets/v5/app-bad.mjs`,
              "line-number": 14,
              "column-number": 3,
              disposition: "enforce",
              "status-code": 200,
            },
          },
          // Negative control on android-chrome-real: static screenshot (zero animated delta)
          "android-chrome-real": {
            pixel_evidence: {
              viewport: { width: 360, height: 780 },
              render_target: { width: 360, height: 780 },
              sampled_regions: [{ name: "center", non_bg: 1000 }],
              animation_or_skinned_change: false,
            },
          },
        },
      });
      try {
        // Custom Playwright WebKit comparison executor proving tool_injected_style separation.
        const res = await runCloudMatrix({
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
          playwrightRowExecutor: async (ctx) => {
            if (ctx.row.row_id !== "macos-webkit-csp-control") {
              return executeWebDriverRow(ctx);
            }
            const preDrainMs = Date.now();
            const startMs = preDrainMs + 5;
            const endMs = startMs + 25;
            const shotSha = sha256Buf(buildStaticCheckpointPng(320, 180));
            const diagRecord = {
              profile_id: "playwright_webkit_csp_comparison",
              client: "playwright",
              browser_engine: "webkit",
              strict_csp_header: ctx.fixtureServer.cspHeader,
              console_text: "",
              pre_screenshot_drain_ms: preDrainMs,
              screenshot_start_ms: startMs,
              screenshot_end_ms: endMs,
              pre_screenshot_events: [],
              server_csp_reports_pre_screenshot: [],
              post_screenshot_events: [
                {
                  event_type: "securitypolicyviolation",
                  phase: "post_screenshot",
                  perf_now_ms: startMs + 10,
                  effective_directive: "style-src",
                  blocked_uri: "inline",
                  source_file: "",
                  source_attribution: "playwright_webkit_screenshot_helper",
                },
              ],
              pixel_evidence: {
                viewport: ctx.row.viewport,
                render_target: ctx.row.viewport,
                screenshot_sha256: shotSha,
                sampled_regions: [{ name: "center", non_bg: 32000 }],
                animation_or_skinned_change: true,
              },
            };
            const evalRes = evaluateCspDiagnostics(ctx.cspContract, diagRecord);
            return {
              row_id: ctx.row.row_id,
              client: ctx.row.client,
              verdict: evalRes.verdict,
              evidence_tier: "L0",
              blocked: false,
              started: true,
              reason: "playwright_webkit_csp_control_verified",
              launcher_exit_code: 0,
              session_id_sanitized: "mock-playwright-webkit-ctrl",
              requested_rendering_mode: ctx.row.requested_rendering_mode,
              observed_renderer_class: "webgl2_fallback",
              adapter_observation: null,
              provider_graphics_corroboration: null,
              native_wgsl_execution: null,
              unit_allocation_limits: { abi_descriptor_sha256: ctx.abiContract.abi_descriptor_sha256 },
              csp_and_diagnostics: {
                ...diagRecord,
                strict_csp_verified: true,
                post_screenshot_tool_diagnostics: evalRes.post_screenshot_tool_diagnostics,
                post_screenshot_unattributed_or_app_events: evalRes.post_screenshot_unattributed_or_app_events,
                application_verdict: evalRes.application_verdict,
              },
              pixel_evidence: diagRecord.pixel_evidence,
              timing_evidence: buildTimingEvidence({
                frame_samples_ms: [16.1, 16.3, 16.5],
                cpu_staging_interval_ms: 1.9,
              }),
              teardown: { required: true, session_closed: true, tunnel_closed: true, status: "closed", error: null },
              provenance: {
                git_commit: ctx.gitInfo.commit,
                git_tree: ctx.gitInfo.tree,
                artifact_sha256: sha256File(__filename),
                fixture_sha256: ctx.fixtureServer.fixtureSha256,
                profile_sha256: ctx.profileSha256,
              },
            };
          },
        });

        const stats = mockWd.getStats();
        const byId = new Map(res.rows.map((r) => [r.row_id, r]));
        const safariRow = byId.get("macos-safari-wgpu");
        const iosCspFailRow = byId.get("ios-safari-real");
        const androidStaticFailRow = byId.get("android-chrome-real");
        const webkitCtrl = res.comparison_control_rows.find(
          (r) => r.row_id === "macos-webkit-csp-control"
        );

        // Verify W3C WebDriver Execute Script drain preceded GET /screenshot on macos-safari-wgpu!
        const safariOrders = stats.sessionCommandOrder[safariRow.session_id_sanitized] || [];
        const firstExecIdx = safariOrders.indexOf("POST /execute/sync");
        const shotIdx = safariOrders.indexOf("GET /screenshot");
        const drainBeforeShotOrder = firstExecIdx >= 0 && shotIdx > firstExecIdx;

        // Verify weakened CSP negative control directly.
        const weakenedEval = evaluateCspDiagnostics(cspContract, {
          profile_id: "playwright_webkit_csp_comparison",
          client: "playwright",
          browser_engine: "webkit",
          strict_csp_header: "default-src 'self'; style-src 'self' 'unsafe-inline'",
          console_text: "",
          pre_screenshot_drain_ms: 100,
          screenshot_start_ms: 110,
          screenshot_end_ms: 140,
          pre_screenshot_events: [],
          server_csp_reports_pre_screenshot: [],
          post_screenshot_events: [],
          pixel_evidence: {
            screenshot_sha256: "a".repeat(64),
            sampled_regions: [{ name: "center", non_bg: 100 }],
            animation_or_skinned_change: true,
          },
        });

        const ok =
          safariRow.verdict === "passed" &&
          safariRow.csp_and_diagnostics.console_text === "unavailable_webdriver" &&
          drainBeforeShotOrder === true &&
          safariRow.timing_evidence.frame_interval_is_not_gpu_timestamp === true &&
          safariRow.timing_evidence.sample_count === 5 &&
          iosCspFailRow.verdict === "failed" &&
          iosCspFailRow.csp_and_diagnostics.server_csp_reports_pre_screenshot.length === 1 &&
          androidStaticFailRow.verdict === "failed" &&
          webkitCtrl &&
          webkitCtrl.verdict === "passed" &&
          webkitCtrl.csp_and_diagnostics.application_verdict === "passed" &&
          webkitCtrl.csp_and_diagnostics.post_screenshot_tool_diagnostics.length === 1 &&
          webkitCtrl.csp_and_diagnostics.post_screenshot_tool_diagnostics[0].classification ===
            "tool_injected_style" &&
          weakenedEval.verdict === "failed";

        record("C05-swb5-105-spec-r2-l02-csp-timing-pixels", "SWB5-105", "positive_and_negative", ok, {
          safari_verdict: safariRow.verdict,
          safari_console_text: safariRow.csp_and_diagnostics.console_text,
          drain_before_screenshot_order: drainBeforeShotOrder,
          ios_csp_report_failed_row: iosCspFailRow.verdict === "failed",
          android_static_failed_row: androidStaticFailRow.verdict === "failed",
          webkit_tool_style_preserved:
            webkitCtrl ? webkitCtrl.csp_and_diagnostics.post_screenshot_tool_diagnostics.length : 0,
          weakened_csp_rejected: weakenedEval.verdict === "failed",
        });
      } finally {
        await mockWd.close();
      }
    }

    // --- C06: SWB5-106 Terminal completeness, timeout/cancel/unsupported teardown, tunnel binarypath guard ---
    if (shouldRun("SWB5-106")) {
      const mockWd = await startLoopbackMockWebDriverServer({
        expectedAuthHeader: expectedBasic,
        fixtureServer,
        rowBehaviors: {
          "win11-chrome-wgpu": {
            rejectSessionWith: {
              status: 400,
              error: "session not created",
              message: "Unsupported OS/browser tuple",
            },
          },
          "win11-edge-wgpu": { delayMs: 250 },
          "macos-chrome-wgpu": { delayMs: 250 },
          "win11-chrome-gl": { active_backend: "webgl2", webgl2_pixels_ok: true },
          "win11-edge-gl": { active_backend: "webgl2", webgl2_pixels_ok: true },
        },
      });
      try {
        // Test binarypath guard: nonexistent path MUST NOT be passed; existing file IS passed.
        const missingBinOpts = buildLocalTunnelStartOptions({
          accessKey: synthKey,
          localIdentifier: "test-missing-bin",
          binaryPath: path.join(runScratch, "missing-browserstack-local-bin"),
        });
        const existingDummyBin = path.join(runScratch, "present-dummy-bin");
        fs.writeFileSync(existingDummyBin, "placeholder", "utf8");
        const presentBinOpts = buildLocalTunnelStartOptions({
          accessKey: synthKey,
          localIdentifier: "test-present-bin",
          binaryPath: existingDummyBin,
        });
        const binarypathGuardOk =
          !Object.prototype.hasOwnProperty.call(missingBinOpts, "binarypath") &&
          verifyBinaryPathOnDisk(existingDummyBin) === true &&
          presentBinOpts.binarypath === existingDummyBin;

        const res = await runCloudMatrix({
          matrixPlan: plan,
          cspContract,
          abiContract,
          concurrency: 1,
          rowTimeoutMs: 80,
          tunnelBinaryPath: path.join(runScratch, "missing-browserstack-local-bin"),
          env: {
            ...cleanEnv,
            BROWSERSTACK_USERNAME: synthUser,
            BROWSERSTACK_ACCESS_KEY: synthKey,
          },
          hubUrl: mockWd.baseUrl,
          allowLoopbackMock: true,
          fixtureServer,
          rowSignalFactory: (row) => {
            if (row.row_id === "macos-chrome-wgpu") {
              const ac = new AbortController();
              setTimeout(() => ac.abort(), 30);
              return ac.signal;
            }
            return null;
          },
        });

        const stats = mockWd.getStats();
        const byId = new Map(res.rows.map((r) => [r.row_id, r]));
        const unsupRow = byId.get("win11-chrome-wgpu");
        const timeoutRow = byId.get("win11-edge-wgpu");
        const cancelRow = byId.get("macos-chrome-wgpu");

        // Negative control: silently dropping one timed-out row fails completeness validation.
        const droppedCheck = validateMatrixCompleteness(
          plan,
          res.rows.filter((r) => r.row_id !== "win11-edge-wgpu")
        );

        const ok =
          res.rows.length === 8 &&
          res.completeness.ok === true &&
          unsupRow.verdict === "unsupported" &&
          unsupRow.teardown.status === "skipped_unstarted" &&
          timeoutRow.verdict === "timeout" &&
          timeoutRow.teardown.status === "closed" &&
          cancelRow.verdict === "cancelled" &&
          cancelRow.teardown.status === "closed" &&
          stats.activeSessions === 0 &&
          stats.deletedSessions.length === 7 &&
          res.tunnel_status.teardown_status === "closed" &&
          res.tunnel_status.binarypath_passed === false &&
          binarypathGuardOk === true &&
          droppedCheck.ok === false;

        record("C06-swb5-106-completeness-teardown-tunnel-guard", "SWB5-106", "positive_and_negative", ok, {
          rows_settled: res.rows.length,
          unsupported_row: unsupRow.verdict,
          timeout_row: `${timeoutRow.verdict}/${timeoutRow.teardown.status}`,
          cancelled_row: `${cancelRow.verdict}/${cancelRow.teardown.status}`,
          active_sessions_after_run: stats.activeSessions,
          deleted_sessions_count: stats.deletedSessions.length,
          tunnel_teardown: res.tunnel_status.teardown_status,
          binarypath_guard_ok: binarypathGuardOk,
          dropped_row_rejected: !droppedCheck.ok,
        });
      } finally {
        await mockWd.close();
      }
    }
  } finally {
    await fixtureServer.close();
    fs.rmSync(runScratch, { recursive: true, force: true });
  }

  const passedCount = cases.filter((c) => c.verdict === "passed").length;
  const failedCount = cases.length - passedCount;
  return {
    schema: "jenevelle-v5-browserstack-cloud-runner-selftest/1",
    offline_only: true,
    live_sessions_started: 0,
    concurrency: REQUIRED_SEQUENTIAL_CONCURRENCY,
    requirement_filter: requirement,
    total_tests: cases.length,
    passed_tests: passedCount,
    failed_tests: failedCount,
    verdict: failedCount === 0 && cases.length > 0 ? "passed" : "failed",
    evidence_tier: "L0",
    cases,
  };
}

// CLI entry point
if (process.argv[1] && path.resolve(process.argv[1]) === path.resolve(__filename)) {
  const args = process.argv.slice(2);
  if (args.includes("--emit-start-ack")) {
    process.stdout.write(
      `${JSON.stringify({
        event: START_ACK_EVENT,
        schema: "jenevelle-v5-browserstack-start-ack/1",
        pid: process.pid,
        host_agnostic: true,
      })}\n`
    );
  }

  if (args.includes("--self-test") || args.includes("--check-requirement")) {
    const reqIdx = args.indexOf("--check-requirement");
    const reqId = reqIdx >= 0 ? args[reqIdx + 1] : null;
    const scratchIdx = args.indexOf("--scratch-dir");
    const scratchDir = scratchIdx >= 0 ? args[scratchIdx + 1] : undefined;
    const summary = await runOfflineIntegrationSelfTest({ requirement: reqId, scratchDir });
    process.stdout.write(`${JSON.stringify(summary, null, 2)}\n`);
    process.exit(summary.verdict === "passed" ? 0 : 1);
  } else if (args.includes("--live-matrix")) {
    // Wave 3 N08-C live execution entry point (host-agnostic env-only credentials, concurrency = 1).
    const binIdx = args.indexOf("--tunnel-binary");
    const tunnelBinaryPath = binIdx >= 0 ? args[binIdx + 1] : null;
    const bridgeIdx = args.indexOf("--bridge");
    const bridgePath = bridgeIdx >= 0 ? args[bridgeIdx + 1] : null;
    const scratchIdx = args.indexOf("--scratch-dir");
    const scratchDir = scratchIdx >= 0 ? args[scratchIdx + 1] : undefined;
    const outIdx = args.indexOf("--out");
    const outPath = outIdx >= 0 ? args[outIdx + 1] : null;
    const includeWebKitControl = args.includes("--include-webkit-control");

    const localWebKitComparisonExecutor = async (ctx) => {
      if (ctx.row.row_id !== "macos-webkit-csp-control") {
        return executeWebDriverRow(ctx);
      }
      if (!resolvePlaywrightPath()) {
        return {
          row_id: ctx.row.row_id,
          client: "playwright",
          verdict: "unknown",
          evidence_tier: "L0",
          blocked: false,
          started: false,
          reason: "local_playwright_unavailable",
          teardown: { required: false, session_closed: false, tunnel_closed: false, status: "skipped_unstarted", error: null },
        };
      }
      const launched = await launchBrowser("webkit");
      try {
        const bctx = await launched.browser.newContext({ viewport: ctx.row.viewport });
        const page = await bctx.newPage();
        const consoleErrors = [];
        const pageErrors = [];
        let mainDocCsp = "";
        page.on("console", (msg) => {
          if (msg.type() === "error") consoleErrors.push(msg.text());
        });
        page.on("pageerror", (err) => pageErrors.push(String((err && err.message) || err)));
        page.on("response", (resp) => {
          if (resp.url().includes("/v5-cloud-candidate") && !mainDocCsp) {
            mainDocCsp = resp.headers()["content-security-policy"] || "";
          }
        });
        const targetUrl = `${ctx.fixtureServer.baseUrl}/v5-cloud-candidate?row_id=${encodeURIComponent(ctx.row.row_id)}&run_token=${encodeURIComponent(ctx.runToken)}&backend=webgl2&forceWebGL2=1`;
        ctx.fixtureServer.markPhase(ctx.row.row_id, ctx.runToken, "pre_screenshot");
        await page.goto(targetUrl, { waitUntil: "load", timeout: 25000 });
        await page.waitForFunction(() => Boolean(window.__JENEVELLE_CLOUD_DONE__), { timeout: 20000 });
        const preDrain = await page.evaluate(() => window.__JENEVELLE_DIAG_BUFFER__.drainPreScreenshot());
        const cloudRes = await page.evaluate(() => window.__JENEVELLE_CLOUD_RESULT__ || {});
        ctx.fixtureServer.markPhase(ctx.row.row_id, ctx.runToken, "post_screenshot");
        const shotStartMs = await page.evaluate(() => performance.now());
        const pngBuf = await page.screenshot({ type: "png" });
        const shotEndMs = await page.evaluate(() => performance.now());
        await page.waitForTimeout(40);
        const postDrain = await page.evaluate(() => window.__JENEVELLE_DIAG_BUFFER__.drainPostScreenshot());
        await bctx.close();

        const rawPost = (postDrain.events || []).map((ev) => ({
          ...ev,
          source_attribution:
            ev.event_type === "securitypolicyviolation" &&
            (ev.effective_directive === "style-src" || ev.effective_directive === "style-src-elem") &&
            (ev.blocked_uri === "inline" || ev.blocked_uri === "") &&
            !ev.source_file
              ? "playwright_webkit_screenshot_helper"
              : "unattributed",
        }));
        const pxEvidence = {
          viewport: (cloudRes.pixel_evidence && cloudRes.pixel_evidence.viewport) || ctx.row.viewport,
          render_target: (cloudRes.pixel_evidence && cloudRes.pixel_evidence.render_target) || ctx.row.viewport,
          screenshot_sha256: sha256Buf(pngBuf),
          screenshot_bytes: pngBuf.length,
          sampled_regions: (cloudRes.pixel_evidence && cloudRes.pixel_evidence.sampled_regions) || [],
          animation_or_skinned_change: Boolean(cloudRes.pixel_evidence && cloudRes.pixel_evidence.animation_or_skinned_change),
        };
        const evalRes = evaluateCspDiagnostics(ctx.cspContract, {
          profile_id: "playwright_webkit_csp_comparison",
          client: "playwright",
          browser_engine: "webkit",
          strict_csp_header: mainDocCsp || ctx.fixtureServer.cspHeader,
          console_text: consoleErrors.join("\n"),
          pre_screenshot_drain_ms: preDrain.drained_at_ms,
          screenshot_start_ms: Math.max(shotStartMs, preDrain.drained_at_ms),
          screenshot_end_ms: Math.max(shotEndMs, shotStartMs),
          pre_screenshot_events: preDrain.events || [],
          server_csp_reports_pre_screenshot: ctx.fixtureServer.getServerCspReports(ctx.row.row_id, ctx.runToken).pre_screenshot,
          post_screenshot_events: rawPost,
          pixel_evidence: pxEvidence,
        });
        const classified = classifyObservedRenderer({
          active_backend: cloudRes.active_backend || "none",
          webgl2_pixels_ok: cloudRes.webgl2_pixels_ok === true,
          adapter_observation: cloudRes.adapter_observation || null,
          native_wgsl_execution: cloudRes.native_wgsl_execution || null,
          provider_graphics_corroboration: { available: false, gpu_model: null, driver: null, graphics_backend: null },
        });
        return {
          row_id: ctx.row.row_id,
          client: "playwright",
          execution_scope: "local_playwright_webkit_csp_comparison_control",
          browser_version: launched.version,
          verdict: evalRes.verdict,
          evidence_tier: "L0",
          blocked: false,
          started: true,
          reason: evalRes.verdict === "passed" ? "playwright_webkit_csp_control_passed" : (evalRes.failures[0] || "csp_control_failed"),
          launcher_exit_code: 0,
          session_id_sanitized: `local-webkit-ctrl-${ctx.runToken}`,
          v5_candidate_shell: cloudRes.v5_candidate_shell || null,
          assembled_candidate: cloudRes.assembled_candidate || null,
          requested_rendering_mode: ctx.row.requested_rendering_mode,
          observed_renderer_class: classified.observed_renderer_class,
          adapter_observation: cloudRes.adapter_observation || null,
          provider_graphics_corroboration: { available: false, gpu_model: null, driver: null, graphics_backend: null },
          native_wgsl_execution: cloudRes.native_wgsl_execution || null,
          unit_allocation_limits: {
            abi_descriptor_sha256: ctx.abiContract.abi_descriptor_sha256,
            observed: cloudRes.unit_allocation_limits || null,
          },
          csp_and_diagnostics: {
            profile_id: "playwright_webkit_csp_comparison",
            client: "playwright",
            browser_engine: "webkit",
            strict_csp_header: mainDocCsp || ctx.fixtureServer.cspHeader,
            strict_csp_verified: evalRes.failures.every((f) => !f.startsWith("weakened_csp_")),
            console_text: consoleErrors.join("\n"),
            pre_screenshot_drain_ms: preDrain.drained_at_ms,
            screenshot_start_ms: Math.max(shotStartMs, preDrain.drained_at_ms),
            screenshot_end_ms: Math.max(shotEndMs, shotStartMs),
            pre_screenshot_events: preDrain.events || [],
            server_csp_reports_pre_screenshot: [],
            post_screenshot_tool_diagnostics: evalRes.post_screenshot_tool_diagnostics,
            post_screenshot_unattributed_or_app_events: evalRes.post_screenshot_unattributed_or_app_events,
            application_verdict: evalRes.application_verdict,
            failures: evalRes.failures,
          },
          pixel_evidence: pxEvidence,
          timing_evidence: buildTimingEvidence(cloudRes.timing_raw || {}),
          teardown: { required: true, session_closed: true, tunnel_closed: true, status: "closed", error: null },
          provenance: {
            git_commit: ctx.gitInfo.commit,
            git_tree: ctx.gitInfo.tree,
            artifact_sha256: sha256File(__filename),
            fixture_sha256: ctx.fixtureServer.fixtureSha256,
            profile_sha256: ctx.profileSha256,
          },
        };
      } finally {
        await launched.browser.close();
      }
    };

    const receipt = await runCloudMatrix({
      concurrency: REQUIRED_SEQUENTIAL_CONCURRENCY,
      env: process.env,
      argv: args,
      allowLoopbackMock: false,
      tunnelMode: "browserstack_local_binary",
      tunnelBinaryPath,
      bridgePath,
      scratchDir,
      includeComparisonRows: includeWebKitControl,
      rowTimeoutMs: 60000,
      playwrightRowExecutor: includeWebKitControl ? localWebKitComparisonExecutor : null,
      buildName: "jenevelle-v5-wave3-n08c",
    });
    const outText = `${JSON.stringify(receipt, null, 2)}\n`;
    if (outPath) {
      fs.mkdirSync(path.dirname(path.resolve(outPath)), { recursive: true });
      fs.writeFileSync(outPath, outText, "utf8");
    }
    process.stdout.write(outText);
    process.exit(receipt.completeness && receipt.completeness.ok ? 0 : 1);
  } else {
    process.stderr.write(
      "Usage: node tools/jenevelle-v5-browserstack/run-cloud-matrix.mjs [--self-test | --check-requirement SWB5-10N | --live-matrix] [--scratch-dir DIR]\n"
    );
    process.exit(64);
  }
}
