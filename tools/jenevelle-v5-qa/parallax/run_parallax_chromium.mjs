#!/usr/bin/env node
// Live Chromium WebGL2 / WebGPU verification runner for Jenevelle 2D Parallax
// (`SWBP-040`, `SWBP-041`, `SWBP-042`, `SWBP-045`, `SWBP-046`).
// Enforces strict CSP, verifies deferred post-hydration activation against the
// content-addressed v5 manifest, compiles & runs the real MoonBit-emitted GLSL
// ES 3.00 shaders in WebGL2 with GPU readback, probes WebGPU honestly without
// upgrading software/unavailable adapters, and saves a visual showcase screenshot.

import fs from "node:fs";
import http from "node:http";
import path from "node:path";
import { fileURLToPath } from "node:url";
import {
  INTEGRATION_ROOT,
  V5_INTEGRATION_DIR,
  V5_STRICT_CSP_POLICY,
  getGitTreeInfo,
  launchBrowser,
  sha256File,
  sha256Text,
} from "../browser-harness.mjs";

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
      const html = fs.readFileSync(path.join(PARALLAX_QA_DIR, "parallax-harness.html"));
      res.writeHead(200, { "Content-Type": MIME[".html"] });
      res.end(html);
      return;
    }
    if (urlPath === "/parallax/parallax-harness.css") {
      const css = fs.readFileSync(path.join(PARALLAX_QA_DIR, "parallax-harness.css"));
      res.writeHead(200, { "Content-Type": MIME[".css"] });
      res.end(css);
      return;
    }
    if (urlPath === "/parallax/parallax-client.mjs") {
      const js = fs.readFileSync(path.join(PARALLAX_QA_DIR, "parallax-client.mjs"));
      res.writeHead(200, { "Content-Type": MIME[".mjs"] });
      res.end(js);
      return;
    }
    if (urlPath === "/parallax/manifest.app_fast.json") {
      const m = fs.readFileSync(manifestFastPath);
      res.writeHead(200, { "Content-Type": MIME[".json"] });
      res.end(m);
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
      const body = fs.readFileSync(info.disk);
      res.writeHead(200, { "Content-Type": MIME[".mjs"] });
      res.end(body);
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

async function main() {
  const opts = parseArgs(process.argv.slice(2));
  const git = getGitTreeInfo(INTEGRATION_ROOT);
  const { server, baseUrl, requestLog } = await startParallaxServer();
  let browser = null;
  try {
    const launched = await launchBrowser("chromium");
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
    const fetchedParallaxBeforeActivation = preActivationRequests.some((u) =>
      u.includes("parallax-2d-bridge"),
    );

    // Activate strictly AFTER hydration via the deferred manifest, binding live candidate tree SHA
    const result = await page.evaluate(
      (treeHex) => window.__RUN_PARALLAX__("/parallax/manifest.app_fast.json", treeHex),
      git.tree,
    );
    const postActivationRequests = requestLog.map((r) => r.url);
    const fetchedParallaxAfterActivation = postActivationRequests.some((u) =>
      u.includes("parallax-2d-bridge"),
    );

    const domCsp = await page.evaluate(() => window.__CSP_VIOLATIONS__ || []);
    cspViolations.push(...domCsp);

    if (opts.screenshot) {
      fs.mkdirSync(path.dirname(opts.screenshot), { recursive: true });
      await page.locator("#showcase").screenshot({ path: opts.screenshot });
    }

    const strictCspOk =
      cspViolations.length === 0 && consoleErrors.length === 0 && pageErrors.length === 0;
    const deferredOk =
      hydrated === "true" && !fetchedParallaxBeforeActivation && fetchedParallaxAfterActivation;
    const webgl2Ok = result?.webgl2?.verdict === "passed";

    const receipt = {
      schema: "jenevelle-v5-parallax-chromium/1",
      generated_at: new Date().toISOString(),
      git,
      browser: { client: launched.client, version: launched.version },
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
      },
      webgl2: result?.webgl2 || { verdict: "failed" },
      webgpu: result?.webgpu || { classification: "unsupported", verdict: "unknown" },
      overall_webgl2_verdict: strictCspOk && deferredOk && webgl2Ok ? "passed" : "failed",
      overall_hardware_webgpu_verdict:
        result?.webgpu?.classification === "hardware_webgpu" ? "passed" : "unknown",
    };

    const receiptJson = JSON.stringify(receipt, null, 2);
    receipt.receipt_sha256 = sha256Text(receiptJson);
    if (opts.receipt) {
      fs.mkdirSync(path.dirname(opts.receipt), { recursive: true });
      fs.writeFileSync(opts.receipt, JSON.stringify(receipt, null, 2) + "\n");
    }
    if (opts.json) {
      console.log(JSON.stringify(receipt, null, 2));
    } else {
      console.log(
        `PARALLAX_CHROMIUM: webgl2=${receipt.overall_webgl2_verdict} hardware_webgpu=${receipt.overall_hardware_webgpu_verdict} csp=${strictCspOk} deferred=${deferredOk} renderer="${receipt.webgl2.renderer}"`,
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
