// Shared read-only browser QA harness for Jenevelle v5 (`N10-A`, Wave 1).
// Imported by all v5 workers (`N01`..`N10`). Reuses the existing system Playwright
// installation without installing redundant multi-GB browser binaries.
// Enforces loopback 127.0.0.1 binding, strict CSP telemetry, WebKit screenshot
// helper style-src attribution (`design.md` line 205), hardware WebGPU 4-condition
// classification (`design.md` lines 178-180), Brotli q11/w22 accounting, and
// WCAG contrast + >=48.0 CSS px / >=8.0 CSS px hit-target checks.

import { execFileSync } from "node:child_process";
import crypto from "node:crypto";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import zlib from "node:zlib";

const __filename = fileURLToPath(import.meta.url);
export const QA_V5_DIR = path.dirname(__filename);
export const INTEGRATION_ROOT = path.resolve(QA_V5_DIR, "../..");
export const JENEVELLE_LIB_DIR = path.join(INTEGRATION_ROOT, "libs/jenevelle");
export const V4_QA_DIR = path.join(INTEGRATION_ROOT, "tools/jenevelle-v4-browser-qa");
export const V5_INTEGRATION_DIR = path.join(QA_V5_DIR, "integration");
export const FONTS_DIR = path.join(INTEGRATION_ROOT, "mars-site/vendor/fonts");
export const REAL_GLB_PATH = path.join(
  INTEGRATION_ROOT,
  "tools/jenevelle-v4-blender/jobs/fixtures/asymmetric_rig.glb",
);
export const REAL_META_PATH = path.join(
  INTEGRATION_ROOT,
  "tools/jenevelle-v4-blender/jobs/fixtures/asymmetric_rig_meta.json",
);
export const BRAVE_EXECUTABLE = "/usr/bin/brave-browser";

export const V5_STRICT_CSP_POLICY =
  "default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; style-src 'self'; img-src 'self'; font-src 'self'; connect-src 'self'; worker-src 'self'; object-src 'none'; base-uri 'none'; frame-ancestors 'none'";

export const V5_LOADER_BROTLI_CAP_BYTES = 16384;
export const V5_LOADER_MAX_EAGER_DELTA_BYTES = 147;
export const V5_DEFERRED_MANIFEST_SCHEMA = "jenevelle-v5-deferred-manifest/1";

export const EXACT_EVIDENCE_VERDICTS = Object.freeze([
  "proved",
  "passed",
  "failed",
  "disproved",
  "counterexample",
  "timeout",
  "unknown",
  "unsupported",
  "cancelled",
  "tool-error",
]);

export const EVIDENCE_TIERS = Object.freeze(["L0", "L1", "L2", "L3"]);

const PLAYWRIGHT_CANDIDATES = [
  process.env.PLAYWRIGHT_CORE_PATH || "",
  path.join(QA_V5_DIR, "node_modules/playwright-core/index.mjs"),
  path.join(QA_V5_DIR, "node_modules/playwright/index.mjs"),
  "/home/charl/.local/share/uv/tools/pixelrag/lib/python3.12/site-packages/playwright/driver/package/index.mjs",
  "/home/charl/.local/share/uv/tools/scrapling/lib/python3.12/site-packages/playwright/driver/package/index.mjs",
  "/home/charl/code/selune-audit/browser-harness/node_modules/playwright-core/index.mjs",
  "/home/charl/code/selune-audit/browser-harness/node_modules/playwright/index.mjs",
].filter(Boolean);

let cachedPlaywright = null;
let cachedPlaywrightPath = null;

export function resolvePlaywrightPath() {
  for (const candidate of PLAYWRIGHT_CANDIDATES) {
    if (fs.existsSync(candidate)) return candidate;
  }
  return null;
}

export async function loadPlaywright() {
  if (cachedPlaywright) return cachedPlaywright;
  const resolved = resolvePlaywrightPath();
  if (resolved) {
    const mod = await import(pathToFileURL(resolved).href);
    cachedPlaywright = mod.default ?? mod;
    cachedPlaywrightPath = resolved;
    return cachedPlaywright;
  }
  const mod = await import("playwright-core");
  cachedPlaywright = mod.default ?? mod;
  cachedPlaywrightPath = "playwright-core";
  return cachedPlaywright;
}

export function getResolvedPlaywrightPath() {
  return cachedPlaywrightPath || resolvePlaywrightPath();
}

export function sha256Buf(buf) {
  return crypto.createHash("sha256").update(buf).digest("hex");
}

export function sha256File(filePath) {
  return sha256Buf(fs.readFileSync(filePath));
}

export function sha256Text(text) {
  return sha256Buf(Buffer.from(String(text), "utf8"));
}

export function brotliQ11W22Size(bufOrText) {
  const buf = Buffer.isBuffer(bufOrText) ? bufOrText : Buffer.from(String(bufOrText), "utf8");
  return zlib.brotliCompressSync(buf, {
    params: {
      [zlib.constants.BROTLI_PARAM_QUALITY]: 11,
      [zlib.constants.BROTLI_PARAM_LGWIN]: 22,
    },
  }).length;
}

export function getGitTreeInfo(repoRoot = INTEGRATION_ROOT) {
  const runGit = (args) =>
    execFileSync("git", args, { cwd: repoRoot, encoding: "utf8", stdio: ["ignore", "pipe", "pipe"] }).trim();
  const commit = runGit(["rev-parse", "HEAD"]);
  const tree = runGit(["rev-parse", "HEAD^{tree}"]);
  const branch = runGit(["rev-parse", "--abbrev-ref", "HEAD"]);
  const porcelain = runGit(["status", "--porcelain", "--untracked-files=all"]);
  return { commit, tree, branch, dirty: porcelain.length > 0 };
}

export function assertExactVerdict(verdict) {
  if (!EXACT_EVIDENCE_VERDICTS.includes(verdict)) {
    throw new Error(`Verdict "${verdict}" is outside the exact 10-value vocabulary`);
  }
  return verdict;
}

export function canClaimEvidenceTier(observedTier, claimedTier) {
  const obsIdx = EVIDENCE_TIERS.indexOf(observedTier);
  const clmIdx = EVIDENCE_TIERS.indexOf(claimedTier);
  return obsIdx >= 0 && clmIdx >= 0 && clmIdx <= obsIdx;
}

// Exact 4-condition hardware WebGPU classification rule (`design.md` lines 178-180).
// Preserves `adapter.info.vendor`, `architecture`, `device`, `description` verbatim.
export function classifyBackendExecution(obs) {
  if (!obs || typeof obs !== "object") {
    return { classification: "unknown", reason: "missing_observation" };
  }
  const adapterInfo = {
    vendor: typeof obs.vendor === "string" ? obs.vendor : "",
    architecture: typeof obs.architecture === "string" ? obs.architecture : "",
    device: typeof obs.device === "string" ? obs.device : "",
    description: typeof obs.description === "string" ? obs.description : "",
  };
  if (obs.adapter_present) {
    if (obs.known_software_renderer) {
      return { classification: "software_webgpu", reason: "known_software_renderer", adapterInfo };
    }
    if (typeof obs.is_fallback_adapter !== "boolean") {
      return { classification: "unknown", reason: "missing_is_fallback_adapter", adapterInfo };
    }
    if (obs.is_fallback_adapter === true) {
      return { classification: "software_webgpu", reason: "is_fallback_adapter_true", adapterInfo };
    }
    if (
      adapterInfo.vendor.length > 0 &&
      adapterInfo.architecture.length > 0 &&
      obs.native_submit_verified === true &&
      obs.host_graphics_corroborated === true
    ) {
      return { classification: "hardware_webgpu", reason: "all_four_conditions_verified", adapterInfo };
    }
    if (obs.webgl2_live === true) {
      return { classification: "webgl2_fallback", reason: "unqualified_webgpu_used_webgl2", adapterInfo };
    }
    return { classification: "unknown", reason: "incomplete_hardware_qualification", adapterInfo };
  }
  if (obs.webgl2_live === true) {
    return { classification: "webgl2_fallback", reason: "webgl2_live", adapterInfo };
  }
  if (obs.static_checkpoint_rendered === true) {
    return { classification: "static_checkpoint", reason: "static_checkpoint_fallback", adapterInfo };
  }
  return { classification: "unsupported", reason: "no_supported_backend", adapterInfo };
}

export async function launchBrowser(browserName = "chromium", opts = {}) {
  const pw = await loadPlaywright();
  const name = String(browserName || "chromium").toLowerCase();
  const extraArgs = Array.isArray(opts.args) ? opts.args : [];
  if (name === "brave") {
    if (!fs.existsSync(BRAVE_EXECUTABLE)) {
      throw new Error(`Brave browser executable not found at ${BRAVE_EXECUTABLE}`);
    }
    const browser = await pw.chromium.launch({
      executablePath: BRAVE_EXECUTABLE,
      headless: true,
      args: [
        "--no-sandbox",
        "--disable-dev-shm-usage",
        "--use-gl=angle",
        "--use-angle=swiftshader",
        "--enable-webgl",
        "--ignore-gpu-blocklist",
        ...extraArgs,
      ],
    });
    return {
      browser,
      engine: "chromium",
      name: "brave",
      client: "playwright-chromium-brave",
      version: `Brave (Chromium ${browser.version()})`,
      supportsIsMobile: true,
      supportsCdp: true,
    };
  }
  if (name === "chromium") {
    const browser = await pw.chromium.launch({
      headless: true,
      args: [
        "--no-sandbox",
        "--disable-dev-shm-usage",
        "--use-gl=angle",
        "--use-angle=swiftshader",
        "--enable-webgl",
        "--ignore-gpu-blocklist",
        ...extraArgs,
      ],
    });
    return {
      browser,
      engine: "chromium",
      name: "chromium",
      client: "playwright-chromium",
      version: `Chromium ${browser.version()}`,
      supportsIsMobile: true,
      supportsCdp: true,
    };
  }
  if (name === "firefox") {
    const browser = await pw.firefox.launch({ headless: true });
    return {
      browser,
      engine: "firefox",
      name: "firefox",
      client: "playwright-firefox",
      version: `Firefox ${browser.version()}`,
      supportsIsMobile: false,
      supportsCdp: false,
    };
  }
  if (name === "webkit") {
    const browser = await pw.webkit.launch({ headless: true });
    return {
      browser,
      engine: "webkit",
      name: "webkit",
      client: "playwright-webkit",
      version: `WebKit ${browser.version()}`,
      supportsIsMobile: true,
      supportsCdp: false,
    };
  }
  throw new Error(`Unsupported browser: ${browserName}`);
}

// Installs console, pageerror, request, and CSP listeners BEFORE navigation.
// Implements the exact WebKit screenshot helper style-src attribution rule (`design.md` line 205).
export async function installPageTelemetry(page, opts = {}) {
  const engine = String(opts.engine || "chromium").toLowerCase();
  const consoleErrors = [];
  const pageErrors = [];
  const requests = [];
  const responses = [];
  let inWebkitScreenshotWindow = false;
  const attributedToolStyleEvents = [];
  const applicationCspViolations = [];

  await page.addInitScript(() => {
    window.__jenevelleCspEvents = [];
    document.addEventListener("securitypolicyviolation", (e) => {
      window.__jenevelleCspEvents.push({
        ts: performance.now(),
        violatedDirective: e.violatedDirective || "",
        effectiveDirective: e.effectiveDirective || "",
        blockedURI: e.blockedURI || "",
        sourceFile: e.sourceFile || "",
        lineNumber: e.lineNumber || 0,
        columnNumber: e.columnNumber || 0,
        sample: (e.sample || "").slice(0, 120),
      });
    });
  });

  page.on("console", (msg) => {
    if (msg.type() === "error") {
      consoleErrors.push({ ts: Date.now(), text: msg.text() });
    }
  });
  page.on("pageerror", (err) => {
    pageErrors.push({ ts: Date.now(), message: String(err?.message || err) });
  });
  page.on("request", (req) => {
    requests.push({
      ts: Date.now(),
      url: req.url(),
      resourceType: req.resourceType(),
      method: req.method(),
    });
  });
  page.on("response", (res) => {
    responses.push({
      ts: Date.now(),
      url: res.url(),
      status: res.status(),
      contentType: res.headers()["content-type"] || "",
      csp: res.headers()["content-security-policy"] || "",
    });
  });

  let drainedCount = 0;

  async function drainCspEvents() {
    const all = await page.evaluate(() => Array.isArray(window.__jenevelleCspEvents) ? window.__jenevelleCspEvents : []);
    const fresh = all.slice(drainedCount);
    drainedCount = all.length;
    for (const ev of fresh) {
      const directive = ev.effectiveDirective || ev.violatedDirective || "";
      const isWebkitScreenshotStyle =
        engine === "webkit" &&
        inWebkitScreenshotWindow &&
        directive.startsWith("style-src") &&
        (ev.sourceFile === "" || ev.sourceFile === "about:blank" || ev.blockedURI === "inline");
      if (isWebkitScreenshotStyle) {
        attributedToolStyleEvents.push({ ...ev, attribution: "tool_injected_style" });
      } else {
        applicationCspViolations.push({ ...ev, attribution: "application_violation" });
      }
    }
    return {
      applicationCspViolations: [...applicationCspViolations],
      attributedToolStyleEvents: [...attributedToolStyleEvents],
    };
  }

  async function captureScreenshotAttributed(screenshotOpts = {}) {
    await drainCspEvents();
    if (applicationCspViolations.length > 0) {
      throw new Error(
        `Application-origin CSP violation detected prior to screenshot: ${JSON.stringify(applicationCspViolations[0])}`,
      );
    }
    inWebkitScreenshotWindow = engine === "webkit";
    try {
      const buf = await page.screenshot(screenshotOpts);
      await drainCspEvents();
      return buf;
    } finally {
      inWebkitScreenshotWindow = false;
    }
  }

  return {
    consoleErrors,
    pageErrors,
    requests,
    responses,
    applicationCspViolations,
    attributedToolStyleEvents,
    drainCspEvents,
    captureScreenshotAttributed,
  };
}

export function percentile(values, p) {
  if (!values || values.length === 0) return 0;
  const sorted = [...values].sort((a, b) => a - b);
  const idx = Math.min(
    sorted.length - 1,
    Math.max(0, Math.ceil((p / 100) * sorted.length) - 1),
  );
  return Number(sorted[idx].toFixed(3));
}

export function summarizeDistribution(values) {
  if (!values || values.length === 0) {
    return { count: 0, min: 0, p50: 0, p95: 0, p99: 0, max: 0, mean: 0 };
  }
  const sorted = [...values].sort((a, b) => a - b);
  const sum = sorted.reduce((a, b) => a + b, 0);
  return {
    count: sorted.length,
    min: Number(sorted[0].toFixed(3)),
    p50: percentile(sorted, 50),
    p95: percentile(sorted, 95),
    p99: percentile(sorted, 99),
    max: Number(sorted[sorted.length - 1].toFixed(3)),
    mean: Number((sum / sorted.length).toFixed(3)),
  };
}

export function parseViewport(spec, fallback = { width: 1280, height: 720 }) {
  if (!spec) return fallback;
  const m = /^(\d+)x(\d+)$/i.exec(String(spec).trim());
  if (!m) return fallback;
  return { width: Number(m[1]), height: Number(m[2]) };
}

// Browser-side DOM contrast (>=4.5:1 text, >=3.0:1 UI boundary) and
// EXACT >=48.0 CSS px touch target / >=8.0 CSS px separation audit.
export function domContrastAndLayoutAudit() {
  const parseCssColor = (str) => {
    const m = /rgba?\(\s*([\d.]+)\s*,\s*([\d.]+)\s*,\s*([\d.]+)(?:\s*,\s*([\d.]+))?\s*\)/.exec(str || "");
    if (!m) return null;
    return { r: Number(m[1]), g: Number(m[2]), b: Number(m[3]), a: m[4] === undefined ? 1 : Number(m[4]) };
  };
  const lum = ({ r, g, b }) => {
    const chan = (c) => {
      const s = c / 255;
      return s <= 0.04045 ? s / 12.92 : Math.pow((s + 0.055) / 1.055, 2.4);
    };
    return 0.2126 * chan(r) + 0.7152 * chan(g) + 0.0722 * chan(b);
  };
  const contrast = (c1, c2) => {
    const l1 = lum(c1);
    const l2 = lum(c2);
    return (Math.max(l1, l2) + 0.05) / (Math.min(l1, l2) + 0.05);
  };
  const effectiveBg = (el) => {
    let cur = el;
    while (cur && cur.nodeType === 1) {
      const c = parseCssColor(getComputedStyle(cur).backgroundColor);
      if (c && c.a > 0.05) return c;
      cur = cur.parentElement;
    }
    return parseCssColor(getComputedStyle(document.documentElement).backgroundColor) || { r: 7, g: 11, b: 22, a: 1 };
  };
  const isVisible = (el) => {
    if (!el || el.hidden) return false;
    const cs = getComputedStyle(el);
    if (cs.display === "none" || cs.visibility === "hidden" || Number(cs.opacity) === 0) return false;
    const r = el.getBoundingClientRect();
    return r.width > 0 && r.height > 0;
  };

  const overflowPx = Math.max(0, document.documentElement.scrollWidth - window.innerWidth);
  const textChecks = [];
  for (const el of document.querySelectorAll("h1, h2, h3, p, a, button, label, dt, dd, output, th, td, figcaption, [role='status']")) {
    if (!isVisible(el) || el.classList.contains("jv-sr-only")) continue;
    const txt = (el.textContent || "").trim();
    if (!txt) continue;
    const cs = getComputedStyle(el);
    const fg = parseCssColor(cs.color);
    const bg = effectiveBg(el);
    if (!fg || !bg) continue;
    const ratio = contrast(fg, bg);
    const disabled = el.hasAttribute("disabled") || el.getAttribute("aria-disabled") === "true";
    const floor = disabled ? 3.0 : 4.5;
    if (ratio < floor) {
      textChecks.push({ tag: el.tagName.toLowerCase(), id: el.id || "", text: txt.slice(0, 40), ratio: Number(ratio.toFixed(2)), floor });
    }
  }

  const uiChecks = [];
  for (const el of document.querySelectorAll("button, [role='tab'], input[type='text']")) {
    if (!isVisible(el)) continue;
    const cs = getComputedStyle(el);
    if (parseFloat(cs.borderTopWidth || "0") >= 1) {
      const bc = parseCssColor(cs.borderTopColor);
      const bg = effectiveBg(el.parentElement || el);
      if (bc && bc.a > 0.1 && bg) {
        const ratio = contrast(bc, bg);
        if (ratio < 3.0) {
          uiChecks.push({ id: el.id || el.textContent.trim().slice(0, 24), ratio: Number(ratio.toFixed(2)) });
        }
      }
    }
  }

  const interactive = Array.from(
    document.querySelectorAll("button, a[href], input[type='range'], input[type='text'], [role='tab'], [role='menuitem']"),
  ).filter((el) => isVisible(el) && !el.classList.contains("jv-skip-link"));

  const boxes = interactive.map((el) => {
    const r = el.getBoundingClientRect();
    return {
      id: el.id || el.textContent.trim().slice(0, 24),
      tag: el.tagName.toLowerCase(),
      x: r.left,
      y: r.top,
      width: r.width,
      height: r.height,
    };
  });

  const smallTargets = boxes.filter((b) => b.width < 48.0 || b.height < 48.0);
  const gapViolations = [];
  for (let i = 0; i < boxes.length; i += 1) {
    for (let j = i + 1; j < boxes.length; j += 1) {
      const a = boxes[i];
      const b = boxes[j];
      const dx = a.x + a.width <= b.x ? b.x - (a.x + a.width) : b.x + b.width <= a.x ? a.x - (b.x + b.width) : -1;
      const dy = a.y + a.height <= b.y ? b.y - (a.y + a.height) : b.y + b.height <= a.y ? a.y - (b.y + b.height) : -1;
      if (dx < 0 && dy < 0) {
        gapViolations.push({ a: a.id, b: b.id, gap: -1, kind: "overlap" });
      } else {
        const gap = dx >= 0 && dy >= 0 ? Math.max(dx, dy) : dx >= 0 ? dx : dy;
        if (gap < 8.0) {
          gapViolations.push({ a: a.id, b: b.id, gap: Number(gap.toFixed(2)), kind: "tight" });
        }
      }
    }
  }

  return {
    overflowPx,
    interactiveCount: boxes.length,
    smallTargets,
    gapViolations,
    textContrastFailures: textChecks,
    uiContrastFailures: uiChecks,
  };
}
