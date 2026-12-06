// Shared helpers for Jenevelle v4 Browser QA:
// - Loads real compiled MoonBit `v4_browser/bridge/bridge.js` (auto-rebuilding on staleness)
// - Ensures real compiled MoonBit WasmGC `v4_bench.wasm` artifact is fresh
// - Loads Playwright without downloading redundant multi-GB browsers
// - Launches Brave 158.1.100.62, Chromium, Firefox, WebKit
// - Computes WCAG 2.1 contrast ratios and EXACT >=48.0px / >=8.0px hit-target bounds
// - Builds real binary malformed-extension GLB fixture from Khronos-validated asymmetric_rig.glb

import { execFileSync } from "node:child_process";
import crypto from "node:crypto";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const __filename = fileURLToPath(import.meta.url);
export const QA_TOOL_DIR = path.dirname(__filename);
export const INTEGRATION_ROOT = path.resolve(QA_TOOL_DIR, "../..");
export const JENEVELLE_LIB_DIR = path.join(INTEGRATION_ROOT, "libs/jenevelle");
export const VISUAL_QA_DIR = path.join(INTEGRATION_ROOT, "target/visual-qa");
export const FONTS_DIR = path.join(INTEGRATION_ROOT, "mars-site/vendor/fonts");
export const REAL_GLB_PATH = path.join(
  INTEGRATION_ROOT,
  "tools/jenevelle-v4-blender/jobs/fixtures/asymmetric_rig.glb",
);
export const REAL_META_PATH = path.join(
  INTEGRATION_ROOT,
  "tools/jenevelle-v4-blender/jobs/fixtures/asymmetric_rig_meta.json",
);
export const DEFAULT_BUILD_DIR =
  process.env.V4_BROWSER_TARGET_DIR ||
  "/home/charl/.cache/ai-scratch/v4-build-worker-10";
export const BRAVE_EXECUTABLE = "/usr/bin/brave-browser";

const PLAYWRIGHT_CANDIDATES = [
  path.join(QA_TOOL_DIR, "node_modules/playwright-core/index.mjs"),
  path.join(QA_TOOL_DIR, "node_modules/playwright/index.mjs"),
  "/home/charl/.local/share/uv/tools/pixelrag/lib/python3.12/site-packages/playwright/driver/package/index.mjs",
  "/home/charl/.local/share/uv/tools/scrapling/lib/python3.12/site-packages/playwright/driver/package/index.mjs",
];

let cachedPlaywright = null;
export async function loadPlaywright() {
  if (cachedPlaywright) return cachedPlaywright;
  for (const candidate of PLAYWRIGHT_CANDIDATES) {
    if (fs.existsSync(candidate)) {
      const mod = await import(pathToFileURL(candidate).href);
      cachedPlaywright = mod.default ?? mod;
      return cachedPlaywright;
    }
  }
  const mod = await import("playwright-core");
  cachedPlaywright = mod.default ?? mod;
  return cachedPlaywright;
}

function getMoonBin() {
  const candidate = path.join(process.env.HOME || "/home/charl", ".moon/bin/moon");
  return fs.existsSync(candidate) ? candidate : "moon";
}

function newestSourceMtimeMs(dirs) {
  let maxMtime = 0;
  const walk = (dir) => {
    if (!fs.existsSync(dir)) return;
    for (const ent of fs.readdirSync(dir, { withFileTypes: true })) {
      const full = path.join(dir, ent.name);
      if (ent.isDirectory()) {
        walk(full);
      } else if (ent.name.endsWith(".mbt") || ent.name === "moon.pkg") {
        const mt = fs.statSync(full).mtimeMs;
        if (mt > maxMtime) maxMtime = mt;
      }
    }
  };
  for (const d of dirs) walk(d);
  return maxMtime;
}

export function ensureMoonBitBridgeJsPath() {
  const srcDirs = [
    path.join(JENEVELLE_LIB_DIR, "v4_browser"),
    path.join(JENEVELLE_LIB_DIR, "v4_gltf"),
    path.join(JENEVELLE_LIB_DIR, "v4_scene"),
    path.join(JENEVELLE_LIB_DIR, "v4_render"),
  ];
  const newestSource = newestSourceMtimeMs(srcDirs);
  const bridgeJs = path.join(
    DEFAULT_BUILD_DIR,
    "js/release/build/v4_browser/bridge/bridge.js",
  );
  const needsBuild =
    !fs.existsSync(bridgeJs) || fs.statSync(bridgeJs).mtimeMs < newestSource;
  if (needsBuild) {
    execFileSync(
      getMoonBin(),
      [
        "build",
        "--frozen",
        "--deny-warn",
        "--target",
        "js",
        "--release",
        "--target-dir",
        DEFAULT_BUILD_DIR,
        "v4_browser/bridge",
      ],
      { cwd: JENEVELLE_LIB_DIR, stdio: "pipe" },
    );
  }
  return bridgeJs;
}

let cachedBridge = null;
let cachedBridgeMtime = 0;
export async function loadMoonBitBridge() {
  const bridgeJs = ensureMoonBitBridgeJsPath();
  const currentBridgeMtime = fs.statSync(bridgeJs).mtimeMs;
  if (cachedBridge && cachedBridgeMtime === currentBridgeMtime) {
    return cachedBridge;
  }
  cachedBridge = await import(`${pathToFileURL(bridgeJs).href}?mtime=${currentBridgeMtime}`);
  cachedBridgeMtime = currentBridgeMtime;
  return cachedBridge;
}

export function ensureWasmGcRuntimePath() {
  const newestSource = newestSourceMtimeMs([path.join(JENEVELLE_LIB_DIR, "v4_bench")]);
  const wasmPath = path.join(
    DEFAULT_BUILD_DIR,
    "wasm-gc/release/build/v4_bench/v4_bench.wasm",
  );
  const needsBuild =
    !fs.existsSync(wasmPath) || fs.statSync(wasmPath).mtimeMs < newestSource;
  if (needsBuild) {
    execFileSync(
      getMoonBin(),
      [
        "build",
        "--frozen",
        "--deny-warn",
        "--target",
        "wasm-gc",
        "--release",
        "--target-dir",
        DEFAULT_BUILD_DIR,
        "v4_bench",
      ],
      { cwd: JENEVELLE_LIB_DIR, stdio: "pipe" },
    );
  }
  return wasmPath;
}

// Constructs a real binary GLB 2.0 derived from `asymmetric_rig.glb` whose JSON chunk
// declares an unsupported required extension (`KHR_invalid_v4`) with valid chunk alignment.
export function buildMalformedRequiredExtGlb(sourceGlbBuf) {
  const jsonLen = sourceGlbBuf.readUInt32LE(12);
  const gltf = JSON.parse(sourceGlbBuf.subarray(20, 20 + jsonLen).toString("utf8"));
  gltf.extensionsUsed = ["KHR_invalid_v4"];
  gltf.extensionsRequired = ["KHR_invalid_v4"];
  let jsonBuf = Buffer.from(JSON.stringify(gltf), "utf8");
  const pad = (4 - (jsonBuf.length % 4)) % 4;
  if (pad > 0) jsonBuf = Buffer.concat([jsonBuf, Buffer.alloc(pad, 0x20)]);
  const binPart = sourceGlbBuf.subarray(20 + jsonLen);
  const hdr = Buffer.alloc(20);
  hdr.writeUInt32LE(0x46546c67, 0);
  hdr.writeUInt32LE(2, 4);
  hdr.writeUInt32LE(20 + jsonBuf.length + binPart.length, 8);
  hdr.writeUInt32LE(jsonBuf.length, 12);
  hdr.writeUInt32LE(0x4e4f534a, 16);
  return Buffer.concat([hdr, jsonBuf, binPart]);
}

export async function launchBrowser(browserName) {
  const pw = await loadPlaywright();
  const name = String(browserName || "brave").toLowerCase();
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
      ],
    });
    return {
      browser,
      engine: "chromium",
      name: "brave",
      version: `Brave 158.1.100.62 (Chromium ${browser.version()})`,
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
      ],
    });
    return {
      browser,
      engine: "chromium",
      name: "chromium",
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
      version: `WebKit ${browser.version()}`,
      supportsIsMobile: true,
      supportsCdp: false,
    };
  }
  throw new Error(`Unsupported browser: ${browserName}`);
}

export function sha256File(filePath) {
  const hash = crypto.createHash("sha256");
  hash.update(fs.readFileSync(filePath));
  return hash.digest("hex");
}

export function sha256Text(text) {
  return crypto.createHash("sha256").update(text).digest("hex");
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

// Browser-side DOM contrast, overflow, and EXACT >=48.0px / >=8.0px touch target audit (R1-M03).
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
  const candidates = document.querySelectorAll("h1, h2, h3, p, a, button, label, dt, dd, output, th, td, figcaption, [role='status']");
  for (const el of candidates) {
    if (!isVisible(el)) continue;
    if (el.classList.contains("jv-sr-only")) continue;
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
      textChecks.push({
        tag: el.tagName.toLowerCase(),
        id: el.id || "",
        cls: el.className || "",
        text: txt.slice(0, 40),
        ratio: Number(ratio.toFixed(2)),
        floor,
      });
    }
  }

  const uiChecks = [];
  for (const el of document.querySelectorAll("button, [role='tab'], input[type='text']")) {
    if (!isVisible(el)) continue;
    const cs = getComputedStyle(el);
    const bw = parseFloat(cs.borderTopWidth || "0");
    if (bw >= 1) {
      const bc = parseCssColor(cs.borderTopColor);
      const bg = effectiveBg(el.parentElement || el);
      if (bc && bc.a > 0.1 && bg) {
        const ratio = contrast(bc, bg);
        if (ratio < 3.0) {
          uiChecks.push({
            id: el.id || el.textContent.trim().slice(0, 24),
            ratio: Number(ratio.toFixed(2)),
          });
        }
      }
    }
  }

  // Include ALL visible interactive controls including input[type='text'] & open modal controls
  const interactive = Array.from(
    document.querySelectorAll("button, a[href], input[type='range'], input[type='text'], [role='tab'], [role='menuitem']"),
  ).filter((el) => isVisible(el) && !el.classList.contains("jv-skip-link"));

  const boxes = interactive.map((el) => {
    const r = el.getBoundingClientRect();
    return {
      id: el.id || el.getAttribute("data-clip-id") || el.getAttribute("data-checkpoint-index") || el.getAttribute("data-bone") || el.getAttribute("data-surface-link") || el.textContent.trim().slice(0, 24),
      tag: el.tagName.toLowerCase(),
      type: el.getAttribute("type") || "",
      x: r.left,
      y: r.top,
      width: r.width,
      height: r.height,
    };
  });

  // EXACT 48.0 CSS px floor (no 47.5px fudge!)
  const smallTargets = boxes.filter((b) => b.width < 48.0 || b.height < 48.0);
  // EXACT 8.0 CSS px minimum separation (no 7.5px fudge!)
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

  // Check CSS thumb dimensions from stylesheet rules (verify >= 48x48 effective thumb)
  let sliderThumbWidthPx = 0;
  let sliderThumbHeightPx = 0;
  for (const sheet of Array.from(document.styleSheets || [])) {
    let rules = [];
    try {
      rules = Array.from(sheet.cssRules || []);
    } catch {
      continue;
    }
    for (const rule of rules) {
      const sel = String(rule.selectorText || "");
      if (sel.includes("-webkit-slider-thumb") || sel.includes("-moz-range-thumb")) {
        const w = parseFloat(rule.style?.width || "0");
        const h = parseFloat(rule.style?.height || "0");
        if (w > sliderThumbWidthPx) sliderThumbWidthPx = w;
        if (h > sliderThumbHeightPx) sliderThumbHeightPx = h;
      }
    }
  }

  return {
    overflowPx,
    interactiveCount: boxes.length,
    smallTargets,
    gapViolations,
    sliderThumbCssPx: { width: sliderThumbWidthPx, height: sliderThumbHeightPx },
    textContrastFailures: textChecks,
    uiContrastFailures: uiChecks,
  };
}
