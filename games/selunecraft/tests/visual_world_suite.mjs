#!/usr/bin/env node
/**
 * SeluneCraft v3 Visual & World Quality Regression Suite (SC3-VIS-001 .. SC3-VIS-010)
 *
 * Permanent, deterministic Node + Playwright visual, camera/input, flora-pass,
 * and Perf [F3] regression gate suite.
 * Zero external image dependencies (pure Node zlib PNG decoder).
 *
 * Usage:
 *   node games/selunecraft/tests/visual_world_suite.mjs [options]
 *     --url <URL>                Use an already-running server (forbidden with --strict-clean)
 *     --strict-clean             Fail if git working tree is dirty or provenance cannot be verified
 *     --out <path/to/receipt>    Write JSON gate receipt (file path; if directory, writes visual-qa-receipt.json inside)
 *     --contact-sheet <dir>      Directory for the 9-panel PNG capture bundle
 */

import http from "node:http";
import fs from "node:fs";
import path from "node:path";
import os from "node:os";
import zlib from "node:zlib";
import crypto from "node:crypto";
import { execFileSync } from "node:child_process";
import { fileURLToPath, pathToFileURL } from "node:url";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const REPO_ROOT = path.resolve(__dirname, "../../..");
const SITE_ROOT = path.join(REPO_ROOT, "site");
const PLAY_ROOT = path.join(SITE_ROOT, "play");
const ASSETS_ROOT = path.join(SITE_ROOT, "assets");
const SHADERS_MBT = path.join(REPO_ROOT, "games/selunecraft/src/web_v3/render/shaders.mbt");

const MIME = {
  ".html": "text/html; charset=utf-8",
  ".js": "application/javascript; charset=utf-8",
  ".mjs": "application/javascript; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".wasm": "application/wasm",
  ".json": "application/json; charset=utf-8",
  ".png": "image/png",
  ".jpg": "image/jpeg",
  ".jpeg": "image/jpeg",
  ".svg": "image/svg+xml",
  ".ogg": "audio/ogg",
  ".wav": "audio/wav",
  ".mp3": "audio/mpeg",
  ".glb": "model/gltf-binary",
};

export function parseArgs(argv) {
  const opts = {
    url: null,
    strictClean: false,
    out: null,
    contactSheet: null,
    help: false,
  };
  for (let i = 2; i < argv.length; i++) {
    const a = argv[i];
    if (a === "--url") {
      if (!argv[i + 1] || argv[i + 1].startsWith("--")) throw new Error("Missing value for --url");
      opts.url = argv[++i];
    } else if (a.startsWith("--url=")) {
      opts.url = a.slice("--url=".length);
    } else if (a === "--strict-clean") {
      opts.strictClean = true;
    } else if (a === "--out") {
      if (!argv[i + 1] || argv[i + 1].startsWith("--")) throw new Error("Missing value for --out");
      opts.out = path.resolve(argv[++i]);
    } else if (a.startsWith("--out=")) {
      opts.out = path.resolve(a.slice("--out=".length));
    } else if (a === "--contact-sheet") {
      if (!argv[i + 1] || argv[i + 1].startsWith("--")) throw new Error("Missing value for --contact-sheet");
      opts.contactSheet = path.resolve(argv[++i]);
    } else if (a.startsWith("--contact-sheet=")) {
      opts.contactSheet = path.resolve(a.slice("--contact-sheet=".length));
    } else if (a === "--help" || a === "-h") {
      opts.help = true;
    } else {
      throw new Error(`Unknown CLI flag: ${a}`);
    }
  }
  if (opts.strictClean && opts.url) {
    throw new Error("--url cannot be combined with --strict-clean (provenance requires serving local clean checkout)");
  }
  if (opts.out && !opts.out.endsWith(".json")) {
    // Allow --out <dir> shorthand (writes visual-qa-receipt.json and panels inside <dir>)
    const dir = opts.out;
    opts.out = path.join(dir, "visual-qa-receipt.json");
    if (!opts.contactSheet) opts.contactSheet = dir;
  }
  if (!opts.contactSheet) {
    opts.contactSheet = path.join(REPO_ROOT, "target", "visual-qa", "latest");
  }
  return opts;
}

export function sha256Buffer(buf) {
  return crypto.createHash("sha256").update(buf).digest("hex");
}

function sha256File(filePath) {
  return sha256Buffer(fs.readFileSync(filePath));
}

function getGitProvenanceStrict() {
  const runGit = (args) =>
    execFileSync("git", ["-C", REPO_ROOT, ...args], { encoding: "utf8" }).trim();
  const head_sha = runGit(["rev-parse", "HEAD"]);
  const tree_sha = runGit(["rev-parse", "HEAD^{tree}"]);
  const status = runGit(["status", "--porcelain"]);
  const isHex40 = (s) => /^[0-9a-f]{40}$/i.test(s);
  return {
    head_sha,
    tree_sha,
    gitDirty: status.length > 0,
    valid: isHex40(head_sha) && isHex40(tree_sha),
  };
}

export function evaluateProvenance(entryProv, exitProv, { strictClean, hasCustomUrl }) {
  const sameHead = Boolean(entryProv?.valid && exitProv?.valid && entryProv.head_sha === exitProv.head_sha);
  const sameTree = Boolean(entryProv?.valid && exitProv?.valid && entryProv.tree_sha === exitProv.tree_sha);
  const cleanEntryAndExit = Boolean(!entryProv?.gitDirty && !exitProv?.gitDirty);
  const urlAllowed = !(strictClean && hasCustomUrl);
  const ok = Boolean(sameHead && sameTree && urlAllowed && (!strictClean || cleanEntryAndExit));
  return {
    ok,
    sameHead,
    sameTree,
    cleanEntryAndExit,
    urlAllowed,
  };
}

export async function loadPlaywright() {
  const explicit = process.env.PLAYWRIGHT_MODULE_PATH;
  if (explicit && explicit.trim().length > 0) {
    const resolved = path.resolve(explicit.trim());
    if (!fs.existsSync(resolved)) {
      throw new Error(`PLAYWRIGHT_MODULE_PATH does not exist: ${resolved}`);
    }
    const entry = fs.statSync(resolved).isDirectory() ? path.join(resolved, "index.mjs") : resolved;
    return await import(pathToFileURL(entry).href);
  }
  try {
    return await import("playwright");
  } catch {
    const repoLocal = path.resolve(REPO_ROOT, "games/selunecraft/tests/live_harness/node_modules/playwright/index.mjs");
    if (fs.existsSync(repoLocal)) return await import(pathToFileURL(repoLocal).href);
    throw new Error(
      "Could not resolve playwright module. Install playwright in node_modules or set PLAYWRIGHT_MODULE_PATH."
    );
  }
}

export function resolveChromiumExecutable(chromium) {
  const envBin = process.env.CHROMIUM_BIN || process.env.PLAYWRIGHT_CHROMIUM_EXECUTABLE_PATH;
  if (envBin && fs.existsSync(envBin)) return envBin;
  return chromium.executablePath();
}

export function startStaticServer() {
  return new Promise((resolve, reject) => {
    const server = http.createServer((req, res) => {
      const urlPath = decodeURIComponent((req.url || "/").split("?")[0]);
      let target = null;
      if (urlPath === "/" || urlPath === "/play" || urlPath === "/play/") {
        target = path.join(PLAY_ROOT, "index.html");
      } else if (urlPath.startsWith("/play/")) {
        const rel = urlPath.slice("/play/".length).replace(/^\/+/, "");
        const cand = path.resolve(PLAY_ROOT, rel);
        if (cand.startsWith(PLAY_ROOT) && fs.existsSync(cand) && fs.statSync(cand).isFile()) {
          target = cand;
        }
      } else if (urlPath.startsWith("/assets/")) {
        const relPlay = urlPath.replace(/^\/+/, "");
        const candPlay = path.resolve(PLAY_ROOT, relPlay);
        const relSite = urlPath.slice("/assets/".length).replace(/^\/+/, "");
        const candSite = path.resolve(ASSETS_ROOT, relSite);
        if (candPlay.startsWith(PLAY_ROOT) && fs.existsSync(candPlay) && fs.statSync(candPlay).isFile()) {
          target = candPlay;
        } else if (candSite.startsWith(ASSETS_ROOT) && fs.existsSync(candSite) && fs.statSync(candSite).isFile()) {
          target = candSite;
        }
      } else {
        const relPlay = urlPath.replace(/^\/+/, "");
        const candPlay = path.resolve(PLAY_ROOT, relPlay);
        const candSite = path.resolve(SITE_ROOT, relPlay);
        if (candPlay.startsWith(PLAY_ROOT) && fs.existsSync(candPlay) && fs.statSync(candPlay).isFile()) {
          target = candPlay;
        } else if (candSite.startsWith(SITE_ROOT) && fs.existsSync(candSite) && fs.statSync(candSite).isFile()) {
          target = candSite;
        }
      }

      if (!target) {
        res.writeHead(404);
        res.end("Not Found");
        return;
      }
      const ext = path.extname(target).toLowerCase();
      res.writeHead(200, {
        "Content-Type": MIME[ext] || "application/octet-stream",
        "Cache-Control": "no-store",
      });
      if (req.method === "HEAD") {
        res.end();
        return;
      }
      fs.createReadStream(target).pipe(res);
    });
    server.on("error", reject);
    server.listen(0, "127.0.0.1", () => {
      const { port } = server.address();
      resolve({ server, playUrl: `http://127.0.0.1:${port}/play/index.html` });
    });
  });
}

// ============================================================================
// Pure-Node PNG Decoder (8-bit RGB/RGBA non-interlaced screenshots)
// ============================================================================
function paethPredictor(a, b, c) {
  const p = a + b - c;
  const pa = Math.abs(p - a);
  const pb = Math.abs(p - b);
  const pc = Math.abs(p - c);
  if (pa <= pb && pa <= pc) return a;
  if (pb <= pc) return b;
  return c;
}

export function decodePng(buf) {
  const sig = [137, 80, 78, 71, 13, 10, 26, 10];
  for (let i = 0; i < 8; i++) {
    if (buf[i] !== sig[i]) throw new Error("Invalid PNG signature");
  }
  let width = 0;
  let height = 0;
  let bitDepth = 0;
  let colorType = 0;
  const idatChunks = [];
  let off = 8;
  while (off + 8 <= buf.length) {
    const len = buf.readUInt32BE(off);
    const type = buf.toString("ascii", off + 4, off + 8);
    const dataStart = off + 8;
    const dataEnd = dataStart + len;
    if (type === "IHDR") {
      width = buf.readUInt32BE(dataStart);
      height = buf.readUInt32BE(dataStart + 4);
      bitDepth = buf[dataStart + 8];
      colorType = buf[dataStart + 9];
    } else if (type === "IDAT") {
      idatChunks.push(buf.subarray(dataStart, dataEnd));
    } else if (type === "IEND") {
      break;
    }
    off = dataEnd + 4;
  }
  if (bitDepth !== 8 || (colorType !== 2 && colorType !== 6)) {
    throw new Error(`Unsupported PNG format bitDepth=${bitDepth} colorType=${colorType}`);
  }
  const bpp = colorType === 6 ? 4 : 3;
  const stride = width * bpp;
  const raw = zlib.inflateSync(Buffer.concat(idatChunks));
  const recon = new Uint8Array(height * stride);
  for (let y = 0; y < height; y++) {
    const filter = raw[y * (stride + 1)];
    const rowIn = y * (stride + 1) + 1;
    const rowOut = y * stride;
    for (let x = 0; x < stride; x++) {
      const val = raw[rowIn + x];
      const a = x >= bpp ? recon[rowOut + x - bpp] : 0;
      const b = y > 0 ? recon[rowOut - stride + x] : 0;
      const c = x >= bpp && y > 0 ? recon[rowOut - stride + x - bpp] : 0;
      let out = val;
      if (filter === 1) out = (val + a) & 0xff;
      else if (filter === 2) out = (val + b) & 0xff;
      else if (filter === 3) out = (val + ((a + b) >> 1)) & 0xff;
      else if (filter === 4) out = (val + paethPredictor(a, b, c)) & 0xff;
      recon[rowOut + x] = out;
    }
  }
  const rgba = new Uint8Array(width * height * 4);
  if (bpp === 4) {
    rgba.set(recon);
  } else {
    for (let i = 0, j = 0; i < recon.length; i += 3, j += 4) {
      rgba[j] = recon[i];
      rgba[j + 1] = recon[i + 1];
      rgba[j + 2] = recon[i + 2];
      rgba[j + 3] = 255;
    }
  }
  return { width, height, data: rgba };
}

function pixelLuma(img, x, y) {
  const i = (y * img.width + x) * 4;
  return 0.299 * img.data[i] + 0.587 * img.data[i + 1] + 0.114 * img.data[i + 2];
}

function sampleUpperSkyColor(img) {
  const rs = [];
  const gs = [];
  const bs = [];
  const x0 = Math.floor(img.width * 0.28);
  const x1 = Math.floor(img.width * 0.54);
  const y0 = Math.floor(img.height * 0.03);
  const y1 = Math.floor(img.height * 0.13);
  for (let y = y0; y < y1; y += 2) {
    for (let x = x0; x < x1; x += 2) {
      const i = (y * img.width + x) * 4;
      rs.push(img.data[i]);
      gs.push(img.data[i + 1]);
      bs.push(img.data[i + 2]);
    }
  }
  const med = (arr) => {
    if (arr.length === 0) return 0;
    arr.sort((a, b) => a - b);
    return arr[arr.length >> 1];
  };
  return [med(rs), med(gs), med(bs)];
}

function colorDist(r1, g1, b1, r2, g2, b2) {
  const dr = r1 - r2;
  const dg = g1 - g2;
  const db = b1 - b2;
  return Math.sqrt(dr * dr + dg * dg + db * db);
}

// ============================================================================
// Pure Gate Evaluators (exported for visual_world_mutants.mjs!)
// ============================================================================

/**
 * SC3-VIS-001 helper: Inspect specifically the packed terrain fragment shader
 * (`#version 300 es` literal containing `in float v_tile` + `uniform sampler2D u_atlas`
 * + `u_atlasParams` + `textureGrad(u_atlas,` or `texture(u_atlas,`), never matching
 * across unrelated shaders in the bundle.
 */
export function hasPackedTerrainAtlasShader(bundleSrc) {
  if (typeof bundleSrc !== "string" || bundleSrc.length === 0) return false;
  let pos = 0;
  while ((pos = bundleSrc.indexOf("in float v_tile", pos)) >= 0) {
    const start = Math.max(0, pos - 400);
    const end = Math.min(bundleSrc.length, pos + 2600);
    const slice = bundleSrc.slice(start, end);
    // Ensure we stay inside one single shader block (stop before any second #version header)
    const verIdx = slice.indexOf("#version 300 es");
    const nextVerIdx = verIdx >= 0 ? slice.indexOf("#version 300 es", verIdx + 15) : -1;
    const block = nextVerIdx >= 0 ? slice.slice(Math.max(0, verIdx), nextVerIdx) : slice;
    if (
      /uniform\s+sampler2D\s+u_atlas\b/.test(block) &&
      /uniform\s+vec4\s+u_atlasParams\b/.test(block) &&
      /(?:texture|textureGrad)\s*\(\s*u_atlas\s*,/.test(block)
    ) {
      return true;
    }
    pos += 15;
  }
  return false;
}

/**
 * SC3-VIS-001: 2D Interior Terrain Texel-Diversity & Non-Periodic Multi-Scale Evaluator.
 * Rejects flat-RGB renders, 1D alternating stripes, AND periodic 4-color 2D dithers
 * (requires 2D X+Y variance, >= 4 distinct colors per patch, global color diversity >= 32,
 * inter-patch luminance variation >= 10, and low lag-2 / lag-4 periodic self-similarity).
 */
export function analyzeInteriorTerrainTexture(images) {
  let validPatches = 0;
  let qualifiedPatches = 0;
  let distinctSum = 0;
  let minAxisVarSum = 0;
  let lag2Sum = 0;
  let lag4Sum = 0;
  const globalColors = new Set();
  const patchMeans = [];
  const perFrame = [];

  for (let fi = 0; fi < images.length; fi++) {
    const img = images[fi];
    const [sr, sg, sb] = sampleUpperSkyColor(img);
    const x0 = Math.floor(img.width * 0.14);
    const x1 = Math.floor(img.width * 0.58);
    const y0 = Math.floor(img.height * 0.56);
    const y1 = Math.floor(img.height * 0.84);

    let fValid = 0;
    let fQual = 0;
    let fDistSum = 0;
    let fMinAxisSum = 0;

    for (let py = y0; py + 8 <= y1; py += 8) {
      for (let px = x0; px + 8 <= x1; px += 8) {
        let minL = 255;
        let maxL = 0;
        let lSum = 0;
        let skyHits = 0;
        const colors = new Set();
        let diffXSum = 0;
        let diffYSum = 0;
        let diffCnt = 0;
        let lag2Match = 0;
        let lag2Cnt = 0;
        let lag4Match = 0;
        let lag4Cnt = 0;

        for (let dy = 0; dy < 8; dy++) {
          for (let dx = 0; dx < 8; dx++) {
            const idx = ((py + dy) * img.width + (px + dx)) * 4;
            const r = img.data[idx];
            const g = img.data[idx + 1];
            const b = img.data[idx + 2];
            if (colorDist(r, g, b, sr, sg, sb) < 35) skyHits++;
            const l = 0.299 * r + 0.587 * g + 0.114 * b;
            lSum += l;
            if (l < minL) minL = l;
            if (l > maxL) maxL = l;
            colors.add(((r >> 3) << 10) | ((g >> 3) << 5) | (b >> 3));
            if (dx + 1 < 8 && dy + 1 < 8) {
              const lx = pixelLuma(img, px + dx + 1, py + dy);
              const ly = pixelLuma(img, px + dx, py + dy + 1);
              diffXSum += Math.abs(l - lx);
              diffYSum += Math.abs(l - ly);
              diffCnt++;
            }
            if (dx + 2 < 8 && dy + 2 < 8) {
              const i2x = ((py + dy) * img.width + (px + dx + 2)) * 4;
              const i2y = ((py + dy + 2) * img.width + (px + dx)) * 4;
              if (
                Math.abs(r - img.data[i2x]) + Math.abs(g - img.data[i2x + 1]) + Math.abs(b - img.data[i2x + 2]) <= 6 &&
                Math.abs(r - img.data[i2y]) + Math.abs(g - img.data[i2y + 1]) + Math.abs(b - img.data[i2y + 2]) <= 6
              ) {
                lag2Match++;
              }
              lag2Cnt++;
            }
            if (dx + 4 < 8 && dy + 4 < 8) {
              const i4x = ((py + dy) * img.width + (px + dx + 4)) * 4;
              const i4y = ((py + dy + 4) * img.width + (px + dx)) * 4;
              if (
                Math.abs(r - img.data[i4x]) + Math.abs(g - img.data[i4x + 1]) + Math.abs(b - img.data[i4x + 2]) <= 6 &&
                Math.abs(r - img.data[i4y]) + Math.abs(g - img.data[i4y + 1]) + Math.abs(b - img.data[i4y + 2]) <= 6
              ) {
                lag4Match++;
              }
              lag4Cnt++;
            }
          }
        }
        // Skip sky patches or huge high-contrast silhouette boundaries
        if (skyHits > 4 || maxL - minL > 95) continue;
        validPatches++;
        fValid++;
        for (const q of colors) globalColors.add(q);
        patchMeans.push(lSum / 64);
        const meanDx = diffCnt > 0 ? diffXSum / diffCnt : 0;
        const meanDy = diffCnt > 0 ? diffYSum / diffCnt : 0;
        const minAxis = Math.min(meanDx, meanDy);
        distinctSum += colors.size;
        minAxisVarSum += minAxis;
        fDistSum += colors.size;
        fMinAxisSum += minAxis;
        lag2Sum += lag2Cnt > 0 ? lag2Match / lag2Cnt : 1;
        lag4Sum += lag4Cnt > 0 ? lag4Match / lag4Cnt : 1;
        if (colors.size >= 4 && minAxis >= 2.2) {
          qualifiedPatches++;
          fQual++;
        }
      }
    }
    perFrame.push({
      frameIndex: fi,
      validPatches: fValid,
      qualifiedRatio: fValid > 0 ? Number((fQual / fValid).toFixed(4)) : 0,
      meanDistinctColors: fValid > 0 ? Number((fDistSum / fValid).toFixed(3)) : 0,
      meanMinAxisGrad: fValid > 0 ? Number((fMinAxisSum / fValid).toFixed(3)) : 0,
    });
  }

  const qualifiedInteriorPatchRatio = validPatches > 0 ? Number((qualifiedPatches / validPatches).toFixed(4)) : 0;
  const meanDistinctColorsPerPatch = validPatches > 0 ? Number((distinctSum / validPatches).toFixed(3)) : 0;
  const meanMinAxisGrad = validPatches > 0 ? Number((minAxisVarSum / validPatches).toFixed(3)) : 0;
  const lag2PeriodicRatio = validPatches > 0 ? Number((lag2Sum / validPatches).toFixed(4)) : 1;
  const lag4PeriodicRatio = validPatches > 0 ? Number((lag4Sum / validPatches).toFixed(4)) : 1;
  const meanPatchLuma = patchMeans.length > 0 ? patchMeans.reduce((a, b) => a + b, 0) / patchMeans.length : 0;
  const patchMeanLumaStdDev =
    patchMeans.length > 0
      ? Number(
          Math.sqrt(
            patchMeans.reduce((a, b) => a + (b - meanPatchLuma) * (b - meanPatchLuma), 0) / patchMeans.length
          ).toFixed(3)
        )
      : 0;
  const globalDistinctColors = globalColors.size;
  const nonPeriodicMultiScaleOk = Boolean(
    globalDistinctColors >= 32 &&
    patchMeanLumaStdDev >= 10.0 &&
    lag2PeriodicRatio <= 0.72 &&
    lag4PeriodicRatio <= 0.65
  );
  const pixelOk = Boolean(
    validPatches >= 20 &&
    qualifiedInteriorPatchRatio >= 0.22 &&
    meanDistinctColorsPerPatch >= 3.6 &&
    meanMinAxisGrad >= 1.8 &&
    nonPeriodicMultiScaleOk
  );
  return {
    ok: pixelOk,
    validPatches,
    qualifiedPatches,
    qualifiedInteriorPatchRatio,
    meanDistinctColorsPerPatch,
    meanMinAxisGrad,
    globalDistinctColors,
    patchMeanLumaStdDev,
    lag2PeriodicRatio,
    lag4PeriodicRatio,
    nonPeriodicMultiScaleOk,
    perFrame,
  };
}

/**
 * SC3-VIS-002: Color-Agnostic Horizon & Hue-Agnostic Flat Clear/Void Detector.
 * Detects:
 *   1. Below-horizon sky/haze drop (y = 46%..84% H matching upper sky or haze)
 *   2. Empty mid-horizon strip (y = 32%..48% H flat low-variance blocks, catching 3x3 island cliffs!)
 *   3. Hue-agnostic dominant flat clear/void band in lower half (y = 52%..84% H, catching purple/any-hue voids!)
 *   4. Continuous textured terrain silhouette across 16 horizontal columns (y = 45%..88% H)
 */
export function analyzeHorizonMetrics(img) {
  const [sr, sg, sb] = sampleUpperSkyColor(img);
  const hr = [];
  const hg = [];
  const hb = [];
  for (let y = Math.floor(img.height * 0.24); y < Math.floor(img.height * 0.34); y += 3) {
    for (let x = Math.floor(img.width * 0.28); x < Math.floor(img.width * 0.54); x += 3) {
      const i = (y * img.width + x) * 4;
      hr.push(img.data[i]);
      hg.push(img.data[i + 1]);
      hb.push(img.data[i + 2]);
    }
  }
  const med = (a) => (a.length ? a.sort((x, y) => x - y)[a.length >> 1] : 0);
  const [hzR, hzG, hzB] = [med(hr), med(hg), med(hb)];

  // 1. Below-horizon sky/haze drop
  const x0 = Math.floor(img.width * 0.05);
  const x1 = Math.floor(img.width * 0.95);
  const y0 = Math.floor(img.height * 0.46);
  const y1 = Math.floor(img.height * 0.84);
  let skyVoidPx = 0;
  let totalPx = 0;
  for (let y = y0; y < y1 - 2; y += 2) {
    for (let x = x0; x < x1 - 2; x += 2) {
      if (x >= img.width * 0.60 && y >= img.height * 0.58) continue;
      const idx = (y * img.width + x) * 4;
      const r = img.data[idx];
      const g = img.data[idx + 1];
      const b = img.data[idx + 2];
      const dSky = colorDist(r, g, b, sr, sg, sb);
      const dHaze = colorDist(r, g, b, hzR, hzG, hzB);
      const localGrad =
        Math.abs(pixelLuma(img, x, y) - pixelLuma(img, x + 2, y)) +
        Math.abs(pixelLuma(img, x, y) - pixelLuma(img, x, y + 2));
      totalPx++;
      if (dSky < 38 || (dHaze < 26 && localGrad < 2.0)) {
        skyVoidPx++;
      }
    }
  }
  const belowHorizonSkyRatio = totalPx > 0 ? Number((skyVoidPx / totalPx).toFixed(4)) : 1;

  // 2. Mid-horizon empty-flat strip (y = 32%..48% H) catching bare island horizons
  let midTotal = 0;
  let midFlat = 0;
  for (let y = Math.floor(img.height * 0.32); y + 8 <= Math.floor(img.height * 0.48); y += 8) {
    for (let x = Math.floor(img.width * 0.04); x + 8 <= Math.floor(img.width * 0.96); x += 8) {
      if (x < 305 && y < 275) continue;
      if (x > 680 && y < 145) continue;
      let minR = 255, maxR = 0, minG = 255, maxG = 0, minB = 255, maxB = 0;
      for (let dy = 0; dy < 8; dy++) {
        for (let dx = 0; dx < 8; dx++) {
          const i = ((y + dy) * img.width + (x + dx)) * 4;
          const r = img.data[i], g = img.data[i + 1], b = img.data[i + 2];
          if (r < minR) minR = r; if (r > maxR) maxR = r;
          if (g < minG) minG = g; if (g > maxG) maxG = g;
          if (b < minB) minB = b; if (b > maxB) maxB = b;
        }
      }
      midTotal++;
      if (Math.max(maxR - minR, maxG - minG, maxB - minB) <= 14) midFlat++;
    }
  }
  const midHorizonFlatRatio = midTotal > 0 ? Number((midFlat / midTotal).toFixed(4)) : 1;

  // 3. Hue-agnostic dominant flat clear/void band in lower half (y = 52%..84% H)
  let lowTotal = 0;
  const flatBuckets = new Map();
  for (let y = Math.floor(img.height * 0.52); y + 8 <= Math.floor(img.height * 0.84); y += 8) {
    for (let x = Math.floor(img.width * 0.05); x + 8 <= Math.floor(img.width * 0.95); x += 8) {
      if (x >= img.width * 0.58 && y >= img.height * 0.56) continue; // held viewmodel
      if (x < 305 && y >= img.height * 0.62) continue; // journey panel
      let minR = 255, maxR = 0, minG = 255, maxG = 0, minB = 255, maxB = 0;
      let sumR = 0, sumG = 0, sumB = 0;
      for (let dy = 0; dy < 8; dy++) {
        for (let dx = 0; dx < 8; dx++) {
          const i = ((y + dy) * img.width + (x + dx)) * 4;
          const r = img.data[i], g = img.data[i + 1], b = img.data[i + 2];
          sumR += r; sumG += g; sumB += b;
          if (r < minR) minR = r; if (r > maxR) maxR = r;
          if (g < minG) minG = g; if (g > maxG) maxG = g;
          if (b < minB) minB = b; if (b > maxB) maxB = b;
        }
      }
      lowTotal++;
      if (Math.max(maxR - minR, maxG - minG, maxB - minB) <= 10) {
        const key = `${sumR >> 9}_${sumG >> 9}_${sumB >> 9}`;
        flatBuckets.set(key, (flatBuckets.get(key) || 0) + 1);
      }
    }
  }
  const maxFlatBucket = flatBuckets.size > 0 ? Math.max(...flatBuckets.values()) : 0;
  const dominantFlatLowerRatio = lowTotal > 0 ? Number((maxFlatBucket / lowTotal).toFixed(4)) : 1;

  // 4. Continuous terrain silhouette across 16 horizontal columns (y = 45%..88% H)
  const totalSilhouetteCols = 16;
  let texturedSilhouetteCols = 0;
  const sx0 = Math.floor(img.width * 0.04);
  const sx1 = Math.floor(img.width * 0.96);
  const colW = Math.max(1, Math.floor((sx1 - sx0) / totalSilhouetteCols));
  const sy0 = Math.floor(img.height * 0.45);
  const sy1 = Math.floor(img.height * 0.88);
  for (let c = 0; c < totalSilhouetteCols; c++) {
    const cx0 = sx0 + c * colW;
    const cx1 = Math.min(sx1 - 2, cx0 + colW);
    let cTot = 0;
    let cTex = 0;
    for (let y = sy0; y < sy1 - 2; y += 3) {
      for (let x = cx0; x < cx1; x += 3) {
        if (x >= img.width * 0.60 && y >= img.height * 0.58) continue;
        const i = (y * img.width + x) * 4;
        const r = img.data[i], g = img.data[i + 1], b = img.data[i + 2];
        const l0 = 0.299 * r + 0.587 * g + 0.114 * b;
        const grad =
          Math.abs(l0 - pixelLuma(img, x + 2, y)) +
          Math.abs(l0 - pixelLuma(img, x, y + 2));
        cTot++;
        if (grad >= 5.0 && colorDist(r, g, b, sr, sg, sb) >= 34) cTex++;
      }
    }
    if (cTot > 0 && cTex / cTot >= 0.18) texturedSilhouetteCols++;
  }

  const ok = Boolean(
    belowHorizonSkyRatio <= 0.14 &&
    midHorizonFlatRatio <= 0.48 &&
    dominantFlatLowerRatio <= 0.12 &&
    texturedSilhouetteCols >= 13
  );
  return {
    ok,
    belowHorizonSkyRatio,
    midHorizonFlatRatio,
    dominantFlatLowerRatio,
    texturedSilhouetteCols,
    totalSilhouetteCols,
  };
}

export function analyzeHorizonSkyDrop(img) {
  return analyzeHorizonMetrics(img).belowHorizonSkyRatio;
}

/**
 * SC3-VIS-003: World Richness Evaluator (Resident World Blocks + Separated Water/Emissive + Dedicated Pond Shoreline).
 */
export function analyzeMaterialDiversity(images) {
  let worldPx = 0;
  let greens = 0;
  let browns = 0;
  let lightsMarbleStone = 0;
  let waterBlue = 0;
  let emissiveCyan = 0;

  for (const img of images) {
    const [sr, sg, sb] = sampleUpperSkyColor(img);
    for (let y = 140; y < img.height - 115; y += 2) {
      for (let x = 20; x < img.width - 20; x += 2) {
        if (x < 305 && y < 275) continue;
        if (x > 680 && y < 145) continue;
        if (x > 740 && y > 410) continue;
        const idx = (y * img.width + x) * 4;
        const r = img.data[idx];
        const g = img.data[idx + 1];
        const b = img.data[idx + 2];
        const luma = 0.299 * r + 0.587 * g + 0.114 * b;
        const dSky = colorDist(r, g, b, sr, sg, sb);
        if (y < img.height * 0.56 && dSky < 42) continue;
        worldPx++;
        if (g > r + 10 && g > b + 12 && g > 45) {
          greens++;
        } else if (r > b + 15 && r >= g && g > b + 6 && r > 45 && r < 205) {
          browns++;
        } else if (
          y > img.height * 0.40 &&
          b > r + 18 &&
          b > g + 4 &&
          b > 80 &&
          luma < 215 &&
          dSky >= 34
        ) {
          waterBlue++;
        } else if (
          (b > 170 && g > 165 && luma >= 190 && y > img.height * 0.26) ||
          (r > 195 && g > 165 && b < 175)
        ) {
          emissiveCyan++;
        } else if (
          r > 130 && g > 130 && b > 125 &&
          Math.abs(r - g) < 35 && Math.abs(g - b) < 42 &&
          dSky >= 42
        ) {
          lightsMarbleStone++;
        }
      }
    }
  }
  const ratio = (n) => (worldPx > 0 ? Number((n / worldPx).toFixed(4)) : 0);
  const ratios = {
    greens: ratio(greens),
    browns: ratio(browns),
    lightsMarbleStone: ratio(lightsMarbleStone),
    waterBlue: ratio(waterBlue),
    emissiveCyan: ratio(emissiveCyan),
    waterOrEmissive: ratio(waterBlue + emissiveCyan),
  };
  const activeBands = [ratios.greens, ratios.browns, ratios.lightsMarbleStone, ratios.waterBlue, ratios.emissiveCyan].filter(
    (v) => v >= 0.0025
  ).length;
  const nonGrassDirtRatio = Number(Math.max(0, 1 - ratios.greens - ratios.browns).toFixed(4));
  return { worldPx, ratios, activeBands, nonGrassDirtRatio };
}

/**
 * SC3-VIS-003 dedicated pond-and-bank shoreline evaluator (independent of Shrine emissives!).
 */
export function analyzePondShoreline(pondImg) {
  const [sr, sg, sb] = sampleUpperSkyColor(pondImg);
  let total = 0;
  let waterBlue = 0;
  let sandOrGrassBank = 0;
  let emissive = 0;
  for (let y = Math.floor(pondImg.height * 0.34); y < pondImg.height - 115; y += 2) {
    for (let x = 24; x < pondImg.width - 24; x += 2) {
      if (x < 305 && y < 275) continue;
      if (x > 680 && y < 145) continue;
      if (x >= Math.floor(pondImg.width * 0.56) && y >= Math.floor(pondImg.height * 0.40)) continue; // mask held sword/block viewmodel
      const idx = (y * pondImg.width + x) * 4;
      const r = pondImg.data[idx], g = pondImg.data[idx + 1], b = pondImg.data[idx + 2];
      const luma = 0.299 * r + 0.587 * g + 0.114 * b;
      const dSky = colorDist(r, g, b, sr, sg, sb);
      if (y < pondImg.height * 0.52 && dSky < 38) continue;
      total++;
      // Real blue water (non-emissive, clearly blue-dominant)
      if (b > r + 18 && b > g + 4 && b > 75 && luma < 215 && dSky >= 30) {
        waterBlue++;
      } else if (
        // Sand (warm tan/cream), grass (green), dirt bank (warm brown), or natural shoreline stone
        (r > 155 && g > 140 && b > 85 && r > b + 20 && Math.abs(r - g) < 35) ||
        (g > r + 10 && g > b + 12 && g > 45) ||
        (r > b + 15 && r >= g && g > b + 6 && r > 45 && r < 205) ||
        (Math.abs(r - g) < 16 && Math.abs(g - b) < 16 && luma >= 50 && luma <= 175 && dSky >= 36)
      ) {
        sandOrGrassBank++;
      } else if (b > 175 && g > 175 && luma >= 195) {
        emissive++;
      }
    }
  }
  const waterBlueRatio = total > 0 ? Number((waterBlue / total).toFixed(4)) : 0;
  const bankMaterialRatio = total > 0 ? Number((sandOrGrassBank / total).toFixed(4)) : 0;
  const emissiveRatio = total > 0 ? Number((emissive / total).toFixed(4)) : 0;
  const ok = Boolean(waterBlueRatio >= 0.03 && bankMaterialRatio >= 0.05 && emissiveRatio <= 0.08);
  return { ok, totalPx: total, waterBlueRatio, bankMaterialRatio, emissiveRatio };
}

export function evaluateWorldRichness(worldAudit, pixelMetrics, pondMetrics) {
  const residentOk = Boolean(
    worldAudit &&
    worldAudit.shrineMarble >= 20 &&
    worldAudit.shrineLantern >= 2 &&
    worldAudit.shrineCrystal >= 1 &&
    worldAudit.shrineWater >= 4 &&
    worldAudit.treeColumns >= 8 &&
    worldAudit.waterBlocks >= 10 &&
    worldAudit.sandBlocks >= 8 &&
    worldAudit.distinctBlockIds >= 6
  );
  const pixelOk = Boolean(
    pixelMetrics &&
    pixelMetrics.activeBands >= 3 &&
    pixelMetrics.ratios.greens >= 0.05 &&
    pixelMetrics.nonGrassDirtRatio >= 0.025 &&
    pixelMetrics.ratios.lightsMarbleStone >= 0.008 &&
    (pixelMetrics.ratios.waterBlue >= 0.0015 || pixelMetrics.ratios.emissiveCyan >= 0.002)
  );
  const pondOk = Boolean(pondMetrics && pondMetrics.ok === true);
  return { ok: Boolean(residentOk && pixelOk && pondOk), residentOk, pixelOk, pondOk };
}

/**
 * SC3-VIS-004: Upright 3-Face Held-Block Face-Segmented Evaluator.
 * Rejects flat 2-color rectangles, flat 4-shade-per-band rectangles, AND 90-degree rotated side UVs:
 *   - Requires non-rectangular 3D cube silhouette (sloped top edge span >= 10px & mask fill <= 0.92)
 *   - Segments top face vs left/right side faces and checks face shading contrast
 *   - Checks upright textured green top face, textured brown lower dirt, asymmetric grass-overhang seam
 */
export function analyzeHeldBlock3Face(grassImg, stoneImg) {
  const x0 = Math.floor(grassImg.width * 0.60);
  const x1 = Math.floor(grassImg.width * 0.86);
  const y0 = Math.floor(grassImg.height * 0.62);
  const y1 = Math.floor(grassImg.height * 0.96);

  const maskPts = [];
  let minY = y1;
  let maxY = y0;
  let minX = x1;
  let maxX = x0;
  const colTopY = new Map();
  const colBotY = new Map();

  for (let y = y0; y < y1; y++) {
    for (let x = x0; x < x1; x++) {
      if (x < Math.floor(grassImg.width * 0.70) && y >= Math.floor(grassImg.height * 0.85)) continue;
      const i = (y * grassImg.width + x) * 4;
      const dr = Math.abs(grassImg.data[i] - stoneImg.data[i]);
      const dg = Math.abs(grassImg.data[i + 1] - stoneImg.data[i + 1]);
      const db = Math.abs(grassImg.data[i + 2] - stoneImg.data[i + 2]);
      if (dr + dg + db > 36) {
        maskPts.push([x, y, grassImg.data[i], grassImg.data[i + 1], grassImg.data[i + 2]]);
        if (y < minY) minY = y;
        if (y > maxY) maxY = y;
        if (x < minX) minX = x;
        if (x > maxX) maxX = x;
        if (!colTopY.has(x) || y < colTopY.get(x)) colTopY.set(x, y);
        if (!colBotY.has(x) || y > colBotY.get(x)) colBotY.set(x, y);
      }
    }
  }
  const h = Math.max(1, maxY - minY + 1);
  const w = Math.max(1, maxX - minX + 1);
  const maskFillRatio = Number((maskPts.length / (w * h)).toFixed(4));

  // Measure top-edge slope span across inner 80% columns (3D cube has angled diamond top; flat rect has span ~0!)
  const innerMinX = minX + Math.floor(w * 0.10);
  const innerMaxX = maxX - Math.floor(w * 0.10);
  let innerTopMin = y1;
  let innerTopMax = y0;
  for (let x = innerMinX; x <= innerMaxX; x++) {
    const ty = colTopY.get(x);
    if (ty !== undefined) {
      if (ty < innerTopMin) innerTopMin = ty;
      if (ty > innerTopMax) innerTopMax = ty;
    }
  }
  const topEdgeSpanPx = innerTopMax >= innerTopMin ? innerTopMax - innerTopMin : 0;

  let topTotal = 0, topGreen = 0, topLumaSum = 0;
  let sideTotal = 0, sideLumaSum = 0;
  let lowerTotal = 0, lowerDirt = 0, lowerGreen = 0;
  let leftBandTotal = 0, leftBandGreen = 0, leftSideLumaSum = 0, leftSideCnt = 0;
  let rightBandTotal = 0, rightBandGreen = 0, rightSideLumaSum = 0, rightSideCnt = 0;
  const topColors = new Set();
  const lowerColors = new Set();
  // Track per-column lowest green pixel Y to detect textured grass-overhang seam (vs flat horizontal line)
  const colMaxGreenY = new Map();

  for (const [x, y, r, g, b] of maskPts) {
    const cTop = colTopY.get(x) ?? minY;
    const cBot = colBotY.get(x) ?? maxY;
    const colH = Math.max(1, cBot - cTop + 1);
    const localFy = (y - cTop) / colH;
    const fy = (y - minY) / h;
    const fx = (x - minX) / w;
    const luma = 0.299 * r + 0.587 * g + 0.114 * b;
    const q = ((r >> 3) << 10) | ((g >> 3) << 5) | (b >> 3);
    const isGreen = g > r + 12 && g > b + 8;
    const isDirt = r > g + 4 && r > b + 10;

    if (isGreen && (!colMaxGreenY.has(x) || y > colMaxGreenY.get(x))) {
      colMaxGreenY.set(x, y);
    }

    if (localFy <= 0.30) {
      topTotal++;
      topLumaSum += luma;
      if (isGreen) topGreen++;
      topColors.add(q);
    } else {
      sideTotal++;
      sideLumaSum += luma;
      if (fx <= 0.45) {
        leftSideLumaSum += luma;
        leftSideCnt++;
      } else if (fx >= 0.55) {
        rightSideLumaSum += luma;
        rightSideCnt++;
      }
      if (fy >= 0.55) {
        lowerTotal++;
        if (isDirt) lowerDirt++;
        if (isGreen) lowerGreen++;
        lowerColors.add(q);
        if (fx <= 0.45) {
          leftBandTotal++;
          if (isGreen) leftBandGreen++;
        } else if (fx >= 0.55) {
          rightBandTotal++;
          if (isGreen) rightBandGreen++;
        }
      }
    }
  }

  // Compute grass-to-dirt overhang seam variation across inner columns
  const seamRelYs = [];
  for (let x = innerMinX; x <= innerMaxX; x++) {
    const gy = colMaxGreenY.get(x);
    const ty = colTopY.get(x);
    if (gy !== undefined && ty !== undefined) seamRelYs.push(gy - ty);
  }
  const seamMean = seamRelYs.length > 0 ? seamRelYs.reduce((a, b) => a + b, 0) / seamRelYs.length : 0;
  const seamStdDev =
    seamRelYs.length > 4
      ? Number(
          Math.sqrt(
            seamRelYs.reduce((a, b) => a + (b - seamMean) * (b - seamMean), 0) / seamRelYs.length
          ).toFixed(3)
        )
      : 0;

  const topGreenRatio = topTotal > 0 ? Number((topGreen / topTotal).toFixed(4)) : 0;
  const lowerDirtRatio = lowerTotal > 0 ? Number((lowerDirt / lowerTotal).toFixed(4)) : 0;
  const lowerGreenRatio = lowerTotal > 0 ? Number((lowerGreen / lowerTotal).toFixed(4)) : 0;
  const leftGreenRatio = leftBandTotal > 0 ? leftBandGreen / leftBandTotal : 0;
  const rightGreenRatio = rightBandTotal > 0 ? rightBandGreen / rightBandTotal : 0;
  const verticalGreenDrop = Number((topGreenRatio - lowerGreenRatio).toFixed(4));
  const horizontalGreenAsymmetry = Number(Math.abs(leftGreenRatio - rightGreenRatio).toFixed(4));
  const topMeanLuma = topTotal > 0 ? topLumaSum / topTotal : 0;
  const sideMeanLuma = sideTotal > 0 ? sideLumaSum / sideTotal : 0;
  const leftSideMeanLuma = leftSideCnt > 0 ? leftSideLumaSum / leftSideCnt : 0;
  const rightSideMeanLuma = rightSideCnt > 0 ? rightSideLumaSum / rightSideCnt : 0;
  const faceShadeContrast = Number(
    Math.max(Math.abs(topMeanLuma - sideMeanLuma), Math.abs(leftSideMeanLuma - rightSideMeanLuma)).toFixed(2)
  );
  const cube3dGeometryOk = Boolean(maskFillRatio <= 0.92 && topEdgeSpanPx >= 10 && faceShadeContrast >= 4.0 && seamStdDev >= 1.2);

  const ok = Boolean(
    maskPts.length >= 2500 &&
    cube3dGeometryOk &&
    topGreenRatio >= 0.50 &&
    lowerDirtRatio >= 0.45 &&
    lowerGreenRatio <= 0.25 &&
    topColors.size >= 4 &&
    lowerColors.size >= 4 &&
    verticalGreenDrop >= 0.35 &&
    horizontalGreenAsymmetry <= 0.25
  );
  return {
    ok,
    cube3dGeometryOk,
    heldBlockPixelCount: maskPts.length,
    bbox: [minX, minY, maxX, maxY],
    maskFillRatio,
    topEdgeSpanPx,
    faceShadeContrast,
    seamStdDev,
    topGreenRatio,
    lowerDirtRatio,
    lowerGreenRatio,
    topDistinctColors: topColors.size,
    lowerDistinctColors: lowerColors.size,
    verticalGreenDrop,
    horizontalGreenAsymmetry,
  };
}

/**
 * SC3-VIS-005 pixel corroboration helper: checks that a projected visible companion
 * orb actually renders distinct/luminous pixels inside [minX..maxX, minY..maxY]
 * compared against its surrounding background ring.
 */
export function corroborateOrbPixels(img, orb) {
  if (!img || !orb || !orb.visible) return { corroborated: false, brightOrDistinctPx: 0 };
  const bx0 = Math.max(0, Math.floor(orb.minX));
  const by0 = Math.max(0, Math.floor(orb.minY));
  const bx1 = Math.min(img.width - 1, Math.ceil(orb.maxX));
  const by1 = Math.min(img.height - 1, Math.ceil(orb.maxY));
  if (bx1 <= bx0 + 2 || by1 <= by0 + 2) return { corroborated: false, brightOrDistinctPx: 0 };

  // Estimate surrounding background ring mean RGB
  const pad = 10;
  let bgR = 0, bgG = 0, bgB = 0, bgN = 0;
  const rx0 = Math.max(0, bx0 - pad);
  const ry0 = Math.max(0, by0 - pad);
  const rx1 = Math.min(img.width - 1, bx1 + pad);
  const ry1 = Math.min(img.height - 1, by1 + pad);
  for (let y = ry0; y <= ry1; y += 2) {
    for (let x = rx0; x <= rx1; x += 2) {
      if (x >= bx0 && x <= bx1 && y >= by0 && y <= by1) continue;
      const i = (y * img.width + x) * 4;
      bgR += img.data[i]; bgG += img.data[i + 1]; bgB += img.data[i + 2];
      bgN++;
    }
  }
  const mR = bgN > 0 ? bgR / bgN : 120;
  const mG = bgN > 0 ? bgG / bgN : 150;
  const mB = bgN > 0 ? bgB / bgN : 180;

  let brightOrDistinctPx = 0;
  for (let y = by0; y <= by1; y++) {
    for (let x = bx0; x <= bx1; x++) {
      const i = (y * img.width + x) * 4;
      const r = img.data[i], g = img.data[i + 1], b = img.data[i + 2];
      const luma = 0.299 * r + 0.587 * g + 0.114 * b;
      const distBg = colorDist(r, g, b, mR, mG, mB);
      if ((luma >= 185 && distBg >= 24) || distBg >= 55) {
        brightOrDistinctPx++;
      }
    }
  }
  return {
    corroborated: brightOrDistinctPx >= 12,
    brightOrDistinctPx,
  };
}

export const VALID_COMPANION_HUD_IDS = new Set([
  "hud-left",
  "hud-right",
  "journey",
  "survival-vitals",
  "hotbar-label",
  "hotbar",
  "look-hint",
]);

export const REQUIRED_COMPANION_HUD_IDS = [
  "hud-left",
  "hud-right",
  "journey",
  "survival-vitals",
  "hotbar",
];

function validateCompanionHudRects(rects, minHudRects) {
  if (!Array.isArray(rects)) {
    return {
      ok: false,
      unknownHudIds: [],
      missingRequiredHudIds: [...REQUIRED_COMPANION_HUD_IDS],
      validCount: 0,
    };
  }
  const unknownHudIds = [];
  const seenValid = new Set();
  for (const hr of rects) {
    const id = hr && typeof hr.id === "string" ? hr.id : "";
    if (!VALID_COMPANION_HUD_IDS.has(id)) {
      unknownHudIds.push(id || "<missing-id>");
    } else {
      seenValid.add(id);
    }
  }
  const missingRequiredHudIds = REQUIRED_COMPANION_HUD_IDS.filter((id) => !seenValid.has(id));
  return {
    ok:
      unknownHudIds.length === 0 &&
      missingRequiredHudIds.length === 0 &&
      seenValid.size >= minHudRects,
    unknownHudIds,
    missingRequiredHudIds,
    validCount: seenValid.size,
  };
}

/**
 * SC3-VIS-005: Color-Agnostic Projected Companion Visibility + HUD Overlap + Pixel Corroboration Evaluator.
 * Enforces an explicit allowlist of valid gameplay HUD IDs, requires all 5 always-visible core surfaces
 * (`hud-left`, `hud-right`, `journey`, `survival-vitals`, `hotbar`), checks live per-angle HUD rects
 * whenever supplied on each sample, and requires pixel corroboration for both Twin Moonglow orbs.
 */
export function evaluateCompanionHudOverlap(
  orbSamples,
  hudRects,
  { minRadiusPx = 12, maxRadiusPx = 105, minHudRects = 5, requireCorroboration = true } = {}
) {
  const topHudCheck = validateCompanionHudRects(hudRects, minHudRects);
  let hudSurfacesOk = topHudCheck.ok;
  const unknownHudIds = new Set(topHudCheck.unknownHudIds);
  const missingRequiredHudIds = new Set(topHudCheck.missingRequiredHudIds);
  let minAngleHudRects = topHudCheck.validCount;
  let perAngleHudRectsVerified = 0;

  let hudOverlapCount = 0;
  let maxObservedRadiusPx = 0;
  let minObservedRadiusPx = Infinity;
  const visibleOrbIndices = new Set();
  const corroboratedOrbIndices = new Set();
  const overlaps = [];
  for (const sample of orbSamples) {
    const sampleRects = Array.isArray(sample.hudRects) ? sample.hudRects : hudRects;
    if (Array.isArray(sample.hudRects)) {
      perAngleHudRectsVerified++;
      const sc = validateCompanionHudRects(sampleRects, minHudRects);
      if (!sc.ok) hudSurfacesOk = false;
      for (const u of sc.unknownHudIds) unknownHudIds.add(u);
      for (const m of sc.missingRequiredHudIds) missingRequiredHudIds.add(m);
      if (sc.validCount < minAngleHudRects) minAngleHudRects = sc.validCount;
    }
    const orbs = sample.orbs || [];
    for (let oi = 0; oi < orbs.length; oi++) {
      const orb = orbs[oi];
      if (!orb || !orb.visible) continue;
      visibleOrbIndices.add(oi);
      if (orb.pixelCorroborated === true) corroboratedOrbIndices.add(oi);
      if (orb.radiusPx > maxObservedRadiusPx) maxObservedRadiusPx = Number(orb.radiusPx.toFixed(2));
      if (orb.radiusPx < minObservedRadiusPx) minObservedRadiusPx = Number(orb.radiusPx.toFixed(2));
      for (const hr of (sampleRects || [])) {
        const ix0 = Math.max(orb.minX, hr.left);
        const iy0 = Math.max(orb.minY, hr.top);
        const ix1 = Math.min(orb.maxX, hr.right);
        const iy1 = Math.min(orb.maxY, hr.bottom);
        if (ix1 > ix0 && iy1 > iy0) {
          hudOverlapCount++;
          overlaps.push({
            yawDeg: sample.yawDeg,
            orbIndex: oi,
            hudId: hr.id,
            areaPx: Math.round((ix1 - ix0) * (iy1 - iy0)),
          });
        }
      }
    }
  }
  const visibleOrbCountAcrossSweep = visibleOrbIndices.size;
  const corroboratedOrbCount = corroboratedOrbIndices.size;
  const resolvedMinRadius = Number.isFinite(minObservedRadiusPx) ? minObservedRadiusPx : 0;
  const corroborationOk = !requireCorroboration || corroboratedOrbCount >= 2;
  return {
    ok: Boolean(
      hudSurfacesOk &&
      visibleOrbCountAcrossSweep >= 2 &&
      corroborationOk &&
      resolvedMinRadius >= minRadiusPx &&
      maxObservedRadiusPx <= maxRadiusPx &&
      hudOverlapCount === 0
    ),
    hudSurfacesOk,
    hudRectsChecked: Array.isArray(hudRects) ? hudRects.length : 0,
    minAngleHudRects,
    perAngleHudRectsVerified,
    unknownHudIds: [...unknownHudIds],
    missingRequiredHudIds: [...missingRequiredHudIds],
    visibleOrbCountAcrossSweep,
    corroboratedOrbCount,
    corroborationOk,
    minObservedRadiusPx: resolvedMinRadius,
    maxObservedRadiusPx,
    minRadiusPxLimit: minRadiusPx,
    maxRadiusPxLimit: maxRadiusPx,
    hudOverlapCount,
    overlaps: overlaps.slice(0, 10),
  };
}

export function evaluateTitleLayout(metrics) {
  const missingCount = Array.isArray(metrics?.missingControlIds)
    ? metrics.missingControlIds.length
    : (typeof metrics?.missingControls === "number" ? metrics.missingControls : 0);
  const overflowOk = Boolean(
    metrics &&
    (metrics.cardOverflowPx <= 8 || metrics.scrollableReachableOk === true)
  );
  return Boolean(
    metrics &&
    metrics.cardFitsViewport === true &&
    overflowOk &&
    missingCount === 0 &&
    metrics.halfClippedControls === 0 &&
    metrics.requiredControlsChecked >= 11 &&
    metrics.invisibleControls === 0 &&
    metrics.occludedControls === 0 &&
    metrics.unfocusableControls === 0 &&
    metrics.btnVisibleInViewport === true &&
    metrics.presetsReachable === true
  );
}

/**
 * Project a 3D world point to 2D screen coordinates using SeluneCraft right-handed camera convention:
 * forward = (-sin(yaw)*cos(pitch), sin(pitch), cos(yaw)*cos(pitch))
 */
export function projectWorldPointToScreen(wx, wy, wz, cam, vw = 1280, vh = 720, fovDeg = 72) {
  const dx = wx - cam.x;
  const dy = wy - cam.y;
  const dz = wz - cam.z;
  const cy = Math.cos(cam.yaw);
  const sy = Math.sin(cam.yaw);
  const cp = Math.cos(cam.pitch);
  const sp = Math.sin(cam.pitch);
  const fx = -sy * cp;
  const fy = sp;
  const fz = cy * cp;
  // right = normalize(cross(forward, (0,1,0))) = (-cos(yaw), 0, -sin(yaw))
  const rx = -cy;
  const ry = 0;
  const rz = -sy;
  // up = cross(right, forward)
  const ux = ry * fz - rz * fy;
  const uy = rz * fx - rx * fz;
  const uz = rx * fy - ry * fx;

  const vz = dx * fx + dy * fy + dz * fz;
  if (vz <= 0.1) return { visible: false, sx: -1, sy: -1, depth: vz };
  const vx = dx * rx + dy * ry + dz * rz;
  const vy = dx * ux + dy * uy + dz * uz;
  const f = 1 / Math.tan((fovDeg * Math.PI) / 360);
  const aspect = vw / vh;
  const ndcX = (vx * (f / aspect)) / vz;
  const ndcY = (vy * f) / vz;
  const sx = (ndcX * 0.5 + 0.5) * vw;
  const syPx = (0.5 - ndcY * 0.5) * vh;
  return {
    visible: sx >= 0 && sx < vw && syPx >= 0 && syPx < vh,
    sx: Number(sx.toFixed(1)),
    sy: Number(syPx.toFixed(1)),
    depth: Number(vz.toFixed(3)),
  };
}

export function countBoxPixelDelta(imgA, imgB, box) {
  if (!imgA || !imgB || !box) return 0;
  const x0 = Math.max(0, Math.floor(box.minX));
  const y0 = Math.max(0, Math.floor(box.minY));
  const x1 = Math.min(imgA.width - 1, Math.ceil(box.maxX));
  const y1 = Math.min(imgA.height - 1, Math.ceil(box.maxY));
  let changed = 0;
  for (let y = y0; y <= y1; y++) {
    for (let x = x0; x <= x1; x++) {
      const i = (y * imgA.width + x) * 4;
      const diff =
        Math.abs(imgA.data[i] - imgB.data[i]) +
        Math.abs(imgA.data[i + 1] - imgB.data[i + 1]) +
        Math.abs(imgA.data[i + 2] - imgB.data[i + 2]);
      if (diff > 28) changed++;
    }
  }
  return changed;
}

export function computeCreatureDisplacementById(beforeCreatures, afterCreatures) {
  const beforeById = new Map();
  let idPresentBefore = 0;
  for (const c of (beforeCreatures || [])) {
    if (typeof c?.id === "number" && Number.isFinite(c.id)) {
      beforeById.set(c.id, c);
      idPresentBefore++;
    }
  }
  let trackedCount = 0;
  let maxDisplacement = 0;
  for (const c1 of (afterCreatures || [])) {
    if (typeof c1?.id !== "number" || !Number.isFinite(c1.id)) continue;
    const c0 = beforeById.get(c1.id);
    if (!c0) continue;
    trackedCount++;
    const d = Math.hypot((c1.x ?? 0) - (c0.x ?? 0), (c1.y ?? 0) - (c0.y ?? 0), (c1.z ?? 0) - (c0.z ?? 0));
    if (d > maxDisplacement) maxDisplacement = d;
  }
  return {
    idPresentBefore,
    trackedCount,
    maxDisplacement: Number(maxDisplacement.toFixed(4)),
  };
}

export function evaluateGameplayAndNight(data) {
  const groundCreatures = (data.creatures || []).filter(
    (c) => !c.flying && c.species !== "moon_wisp" && c.species !== "moonwisp" && c.species !== 0
  );
  const maxFeetGap = groundCreatures.reduce((m, c) => Math.max(m, Math.abs(c.feetGap ?? 99)), 0);
  const creaturesGroundedOk = groundCreatures.length >= 1 && maxFeetGap <= 0.35;
  const creatureIdTrackedOk =
    typeof data.creatureIdTrackedCount === "number" && data.creatureIdTrackedCount >= 1;
  const creaturesMovingOk =
    creatureIdTrackedOk &&
    typeof data.maxCreatureDisplacement === "number" &&
    data.maxCreatureDisplacement >= 0.05;
  const worldAudioWalkOk = typeof data.footstepsDelta === "number" && data.footstepsDelta >= 1;
  const glErrorOk = typeof data.mainGlError === "number" && data.mainGlError === 0;
  const dropIdTrackedOk = typeof data.newDropId === "number" && Number.isFinite(data.newDropId);
  const dropRenderedOk = typeof data.dropBoxChangedPx === "number" && data.dropBoxChangedPx >= 12;
  const dropOk = Boolean(
    data.brokenAfter > data.brokenBefore &&
    data.dropCountAfter > data.dropCountBefore &&
    dropIdTrackedOk &&
    dropRenderedOk &&
    data.centerChangedPx >= 200
  );
  const nightOk = Boolean(
    /midnight|night/i.test(data.skyLabel || "") &&
    data.nightSkyLuma < data.daySkyLuma - 25 &&
    data.shrineBeaconPx >= 40
  );
  const hudArtOk = Boolean(
    data.hudArt &&
    data.hudArt.heartSvgCount >= 10 &&
    data.hudArt.hungerSvgCount >= 10 &&
    data.hudArt.lunarSvgCount >= 1 &&
    data.hudArt.hotbarPixelIconCount >= 1 &&
    data.hudArt.hasPlainUnicodeVitals === false
  );
  const hud12SurfacesOk = Boolean(
    typeof data.hudSurfacesPresentCount === "number" &&
    data.hudSurfacesPresentCount >= 12 &&
    (data.missingHudSurfaces?.length ?? 0) === 0
  );
  const hygieneOk = Boolean(
    data.glbParsedCount >= 59 &&
    data.glbErrorCount === 0 &&
    (data.pageErrors?.length ?? 0) === 0 &&
    (data.consoleErrors?.length ?? 0) === 0 &&
    (data.httpErrors?.length ?? 0) === 0 &&
    (data.requestFailed?.length ?? 0) === 0
  );
  return {
    ok: Boolean(
      creaturesGroundedOk &&
      creaturesMovingOk &&
      worldAudioWalkOk &&
      glErrorOk &&
      dropOk &&
      nightOk &&
      hudArtOk &&
      hud12SurfacesOk &&
      hygieneOk
    ),
    creaturesGroundedOk,
    creatureIdTrackedOk,
    creaturesMovingOk,
    maxCreatureDisplacement: Number((data.maxCreatureDisplacement ?? 0).toFixed(4)),
    worldAudioWalkOk,
    footstepsDelta: data.footstepsDelta ?? 0,
    groundCreatureCount: groundCreatures.length,
    maxFeetGap: Number(maxFeetGap.toFixed(3)),
    glErrorOk,
    dropIdTrackedOk,
    dropRenderedOk,
    dropOk,
    nightOk,
    hudArtOk,
    hud12SurfacesOk,
    hygieneOk,
  };
}

export function evaluatePerfGate(perf) {
  const hasBenchAvgFps =
    typeof perf?.benchAvgFps === "number" &&
    Number.isFinite(perf.benchAvgFps) &&
    perf.benchAvgFps > 0;
  const hasBenchP95 =
    typeof perf?.benchP95Ms === "number" &&
    Number.isFinite(perf.benchP95Ms) &&
    perf.benchP95Ms > 0;
  const hasBenchP99 =
    typeof perf?.benchP99Ms === "number" &&
    Number.isFinite(perf.benchP99Ms) &&
    perf.benchP99Ms >= (hasBenchP95 ? perf.benchP95Ms : Infinity);
  const hasBenchMaxAllocs =
    typeof perf?.benchMaxFrameAllocs === "number" &&
    Number.isFinite(perf.benchMaxFrameAllocs) &&
    perf.benchMaxFrameAllocs === 0;
  const panelParityOk = Boolean(
    hasBenchAvgFps &&
    typeof perf?.parsedPanelAvgFps === "number" &&
    Number.isFinite(perf.parsedPanelAvgFps) &&
    Math.abs(perf.parsedPanelAvgFps - perf.benchAvgFps) <= 0.25
  );
  const ok = Boolean(
    perf &&
    perf.panelVisible720 === true &&
    perf.panelVisible1080 === true &&
    perf.benchBoxFits720 !== false &&
    perf.benchBoxFits1080 !== false &&
    typeof perf.benchSamples === "number" &&
    Number.isFinite(perf.benchSamples) &&
    perf.benchSamples >= 300 &&
    hasBenchAvgFps &&
    panelParityOk &&
    typeof perf.p50Ms === "number" && Number.isFinite(perf.p50Ms) && perf.p50Ms > 0 &&
    hasBenchP95 &&
    hasBenchP99 &&
    hasBenchMaxAllocs &&
    typeof perf.mainGlError === "number" && perf.mainGlError === 0
  );
  return { ok, panelParityOk };
}

/**
 * SC3-VIS-010 prop close-up evaluator (Moonflower, Starroot, Torch vs paired empty pedestal).
 * Verifies:
 *   1. Prop renders visibly above the empty pedestal (`propChangedPx >= 80`)
 *   2. Thin cross-quad / torch silhouette (NOT a solid 1x1x1 cube: `propFillRatio <= 0.65`)
 *   3. Support block directly underneath remains solid textured terrain (NOT sky/black X-ray void!)
 */
export function analyzePropCloseup(emptyImg, propImg, { propBox, supportBox }) {
  const px0 = Math.max(0, Math.floor(propBox.minX));
  const py0 = Math.max(0, Math.floor(propBox.minY));
  const px1 = Math.min(propImg.width - 1, Math.ceil(propBox.maxX));
  const py1 = Math.min(propImg.height - 1, Math.ceil(propBox.maxY));
  const propArea = Math.max(1, (px1 - px0 + 1) * (py1 - py0 + 1));
  const propChangedPx = countBoxPixelDelta(emptyImg, propImg, propBox);
  const propFillRatio = Number((propChangedPx / propArea).toFixed(4));

  const [sr, sg, sb] = sampleUpperSkyColor(propImg);
  const sx0 = Math.max(0, Math.floor(supportBox.minX));
  const sy0 = Math.max(0, Math.floor(supportBox.minY));
  const sx1 = Math.min(propImg.width - 1, Math.ceil(supportBox.maxX));
  const sy1 = Math.min(propImg.height - 1, Math.ceil(supportBox.maxY));
  let supTotal = 0;
  let supVoid = 0;
  let supChanged = 0;
  for (let y = sy0; y <= sy1; y++) {
    for (let x = sx0; x <= sx1; x++) {
      const i = (y * propImg.width + x) * 4;
      const r = propImg.data[i], g = propImg.data[i + 1], b = propImg.data[i + 2];
      const luma = 0.299 * r + 0.587 * g + 0.114 * b;
      const dSky = colorDist(r, g, b, sr, sg, sb);
      supTotal++;
      if (dSky < 32 || luma < 12) supVoid++;
      const diff =
        Math.abs(r - emptyImg.data[i]) +
        Math.abs(g - emptyImg.data[i + 1]) +
        Math.abs(b - emptyImg.data[i + 2]);
      if (diff > 32) supChanged++;
    }
  }
  const supportVoidRatio = supTotal > 0 ? Number((supVoid / supTotal).toFixed(4)) : 1;
  const supportChangeRatio = supTotal > 0 ? Number((supChanged / supTotal).toFixed(4)) : 1;
  const thinSilhouetteOk = Boolean(propChangedPx >= 80 && propFillRatio <= 0.65);
  const supportIntactOk = Boolean(supTotal >= 50 && supportVoidRatio <= 0.15 && supportChangeRatio <= 0.16);
  return {
    ok: Boolean(thinSilhouetteOk && supportIntactOk),
    propChangedPx,
    propArea,
    propFillRatio,
    thinSilhouetteOk,
    supportVoidRatio,
    supportChangeRatio,
    supportIntactOk,
  };
}

export function evaluateInputAndFlora(data) {
  const mouseOk = Boolean(
    data &&
    data.dragRightYawDelta < -0.05 &&
    data.dragUpPitchDelta > 0.02 &&
    data.dragBrokenDelta === 0 &&
    data.rightClickContextPrevented === true
  );
  const renderedPropsOk = Boolean(
    data &&
    data.propCloseups &&
    data.propCloseups.moonflower?.ok === true &&
    data.propCloseups.starroot?.ok === true &&
    data.propCloseups.torch?.ok === true
  );
  const floraOk = Boolean(
    data &&
    data.floraBlocks >= 1 &&
    data.floraMissingGround === 0 &&
    data.floraWithSolidGround === data.floraBlocks &&
    data.floraSubchunks >= 1 &&
    renderedPropsOk
  );
  const pitchDownAudioOk = Boolean(
    data &&
    data.pitchDownPitchRad <= -1.45 &&
    data.pitchDownContextRunning === true &&
    data.pitchDownOstPlaying === true &&
    data.pitchDownEventsDelta >= 1 &&
    (data.pitchDownListenerViolations ?? 0) === 0
  );
  return { ok: Boolean(mouseOk && floraOk && pitchDownAudioOk), mouseOk, floraOk, renderedPropsOk, pitchDownAudioOk };
}

function averageUpperSkyLuma(img) {
  let sum = 0;
  let n = 0;
  for (let y = 30; y < 180; y += 3) {
    for (let x = 320; x < 680; x += 3) {
      sum += pixelLuma(img, x, y);
      n++;
    }
  }
  return n > 0 ? Number((sum / n).toFixed(2)) : 0;
}

export function countNightBeaconPixels(img, roiBox = null) {
  const x0 = roiBox ? Math.max(0, Math.floor(roiBox.minX)) : 280;
  const x1 = roiBox ? Math.min(img.width - 1, Math.ceil(roiBox.maxX)) : img.width - 280;
  const y0 = roiBox ? Math.max(0, Math.floor(roiBox.minY)) : 140;
  const y1 = roiBox ? Math.min(img.height - 1, Math.ceil(roiBox.maxY)) : img.height - 120;
  let count = 0;
  for (let y = y0; y <= y1; y++) {
    for (let x = x0; x <= x1; x++) {
      const i = (y * img.width + x) * 4;
      const r = img.data[i];
      const g = img.data[i + 1];
      const b = img.data[i + 2];
      const luma = 0.299 * r + 0.587 * g + 0.114 * b;
      // Emissive glowing lantern (bright amber/gold) OR emissive astral crystal (high-luma cyan/white core)
      const warmGlow = r >= 220 && g >= 170 && b < 160 && (r - b) >= 70;
      const astralGlow = luma >= 218 && b >= 220 && g >= 215;
      if (warmGlow || astralGlow) count++;
    }
  }
  return count;
}

function countCenterPixelDelta(imgA, imgB) {
  let changed = 0;
  const x0 = Math.floor(imgA.width * 0.42);
  const x1 = Math.floor(imgA.width * 0.58);
  const y0 = Math.floor(imgA.height * 0.38);
  const y1 = Math.floor(imgA.height * 0.62);
  for (let y = y0; y < y1; y++) {
    for (let x = x0; x < x1; x++) {
      const i = (y * imgA.width + x) * 4;
      const diff =
        Math.abs(imgA.data[i] - imgB.data[i]) +
        Math.abs(imgA.data[i + 1] - imgB.data[i + 1]) +
        Math.abs(imgA.data[i + 2] - imgB.data[i + 2]);
      if (diff > 28) changed++;
    }
  }
  return changed;
}

async function waitFrames(page, n = 10) {
  await page.evaluate(async (c) => {
    for (let i = 0; i < c; i++) await new Promise((r) => requestAnimationFrame(r));
  }, n);
}

function angleDiffRad(a, b) {
  let d = (a - b) % (Math.PI * 2);
  if (d > Math.PI) d -= Math.PI * 2;
  if (d < -Math.PI) d += Math.PI * 2;
  return Math.abs(d);
}

async function setExactCamera(page, yaw, pitch) {
  const res = await page.evaluate(({ y, p }) => {
    const sc = window.__SELUNECRAFT__;
    sc.dispatch("setCamera", JSON.stringify([y, p]));
    return { yaw: sc.getYaw?.(), pitch: sc.getPitch?.() };
  }, { y: yaw, p: pitch });
  await waitFrames(page, 8);
  return res;
}

// ============================================================================
// Main Runner
// ============================================================================
async function main() {
  const opts = parseArgs(process.argv);
  if (opts.help) {
    console.log("Usage: node visual_world_suite.mjs [--url URL] [--strict-clean] [--out receipt.json|dir] [--contact-sheet dir]");
    process.exit(0);
  }

  fs.mkdirSync(opts.contactSheet, { recursive: true });
  const entryProv = getGitProvenanceStrict();
  const suiteSha256 = sha256File(__filename);

  let serverHandle = null;
  let playUrl = opts.url;
  if (!playUrl) {
    serverHandle = await startStaticServer();
    playUrl = serverHandle.playUrl;
  }

  const { chromium } = await loadPlaywright();
  const browser = await chromium.launch({
    headless: true,
    executablePath: resolveChromiumExecutable(chromium),
    args: [
      "--use-gl=angle",
      "--use-angle=swiftshader",
      "--enable-unsafe-swiftshader",
      "--enable-webgl",
      "--ignore-gpu-blocklist",
      "--autoplay-policy=no-user-gesture-required",
    ],
  });

  const gates = {};
  const servedModules = {};
  const servedModuleSources = {};
  const allHttpErrors = [];
  const allRequestFailed = [];
  const allPageErrors = [];
  const allConsoleErrors = [];

  const captures = {
    title720p: { path: path.join(opts.contactSheet, "title-720p.png"), w: 1280, h: 720 },
    title1080p: { path: path.join(opts.contactSheet, "title-1080p.png"), w: 1920, h: 1080 },
    spawn0: { path: path.join(opts.contactSheet, "spawn-0deg.png"), w: 1280, h: 720 },
    spawn90: { path: path.join(opts.contactSheet, "spawn-90deg.png"), w: 1280, h: 720 },
    spawn180: { path: path.join(opts.contactSheet, "spawn-180deg.png"), w: 1280, h: 720 },
    spawn270: { path: path.join(opts.contactSheet, "spawn-270deg.png"), w: 1280, h: 720 },
    pondShoreline: { path: path.join(opts.contactSheet, "pond-shoreline.png"), w: 1280, h: 720 },
    nightShrine: { path: path.join(opts.contactSheet, "night-shrine.png"), w: 1280, h: 720 },
    perfF3: { path: path.join(opts.contactSheet, "perf-f3.png"), w: 1280, h: 720 },
    floraCloseup: { path: path.join(opts.contactSheet, "flora-closeup.png"), w: 1280, h: 720 },
    starrootCloseup: { path: path.join(opts.contactSheet, "starroot-closeup.png"), w: 1280, h: 720 },
    torchCloseup: { path: path.join(opts.contactSheet, "torch-closeup.png"), w: 1280, h: 720 },
  };
  let spawnPose = null;

  function attachTelemetry(page, tag) {
    page.on("pageerror", (e) => allPageErrors.push(`${tag}: ${String(e)}`));
    page.on("console", (msg) => {
      if (msg.type() === "error") allConsoleErrors.push(`${tag}: ${msg.text()}`);
    });
    page.on("requestfailed", (req) => {
      const url = req.url();
      const errText = req.failure()?.errorText || "failed";
      // Adaptive Day->Night OST crossfade legitimately aborts the prior <audio>
      // range stream on /audio/ost/*.mp3 with net::ERR_ABORTED. Still record
      // every non-ERR_ABORTED failure and every failure on non-OST assets
      // (.html/.mjs/.js/.wasm/.glb/.json/.css/.png).
      if (errText === "net::ERR_ABORTED" && /\/audio\/ost\/[^/?#]+\.mp3(\?|$)/i.test(url)) {
        return;
      }
      allRequestFailed.push(`${tag}: ${url} (${errText})`);
    });
    page.on("response", async (res) => {
      const url = res.url();
      const status = res.status();
      if (status >= 400) allHttpErrors.push(`${tag}: ${status} ${url}`);
      if (status === 200 && /\.(mjs|js|wasm|html)(\?|$)/i.test(url)) {
        try {
          const body = await res.body();
          const pathname = new URL(url).pathname;
          servedModules[pathname] = { sha256: sha256Buffer(body), bytes: body.length, status };
          if (/\.(mjs|js)(\?|$)/i.test(url)) {
            servedModuleSources[pathname] = body.toString("utf8");
          }
        } catch {
          // Response body unavailable after page close
        }
      }
    });
  }

  try {
    // -----------------------------------------------------------------------
    // SC3-VIS-006: Title Screen Zero-Clipping, Visibility, Occlusion & Reachability
    //              at BOTH 1280x720 AND 1920x1080 (+ save BOTH PNGs!)
    // -----------------------------------------------------------------------
    const titleResults = {};
    for (const vp of [
      { label: "1280x720", width: 1280, height: 720, shot: captures.title720p.path },
      { label: "1920x1080", width: 1920, height: 1080, shot: captures.title1080p.path },
    ]) {
      const ctx = await browser.newContext({ viewport: { width: vp.width, height: vp.height } });
      const page = await ctx.newPage();
      attachTelemetry(page, `title-${vp.label}`);

      await page.goto(playUrl, { waitUntil: "domcontentloaded", timeout: 30000 });
      await page.waitForFunction(() => {
        const sc = window.__SELUNECRAFT__;
        const btn = document.getElementById("btn-play");
        return Boolean(sc?.ready === true && btn && !btn.disabled);
      }, null, { timeout: 30000 });
      await waitFrames(page, 10);
      await page.screenshot({ path: vp.shot });

      const metrics = await page.evaluate(() => {
        const vh = window.innerHeight;
        const vw = window.innerWidth;
        const card = document.querySelector(".title-card");
        const btnPlay = document.getElementById("btn-play");
        const presets = Array.from(document.querySelectorAll(".preset-pill"));
        const requiredSettingIds = [
          "opt-sensitivity",
          "opt-fov",
          "opt-render-dist",
          "opt-vol-master",
          "opt-vol-music",
          "opt-vol-ambience",
          "opt-vol-sfx",
        ];
        const missingControlIds = [];
        if (!btnPlay) missingControlIds.push("btn-play");
        if (presets.length < 4) {
          for (let pi = presets.length; pi < 4; pi++) missingControlIds.push(`.preset-pill[${pi}]`);
        }
        const requiredSettings = [];
        for (const id of requiredSettingIds) {
          const el = document.getElementById(id);
          if (!el) missingControlIds.push(id);
          else requiredSettings.push(el);
        }

        const cardRect = card ? card.getBoundingClientRect() : null;
        const cardOverflowPx = card ? Math.max(0, Math.round(card.scrollHeight - card.clientHeight)) : 9999;
        const cardFitsViewport = Boolean(cardRect && cardRect.top >= -1 && cardRect.bottom <= vh + 1);
        const btnRect = btnPlay ? btnPlay.getBoundingClientRect() : null;
        const btnVisibleInViewport = Boolean(btnRect && btnRect.top >= 0 && btnRect.bottom <= vh && btnRect.left >= 0 && btnRect.right <= vw);
        const presetsReachable =
          presets.length >= 4 &&
          presets.every((el) => {
            const r = el.getBoundingClientRect();
            return r.width > 8 && r.height > 8 && r.top >= 0 && r.bottom <= vh;
          });

        const requiredControls = [
          ...(btnPlay ? [btnPlay] : []),
          ...presets,
          ...requiredSettings,
        ];
        let invisibleControls = 0;
        let occludedControls = 0;
        let unfocusableControls = 0;
        let halfClippedControls = 0;
        let scrollableReachableOk = cardOverflowPx <= 8;

        for (const el of requiredControls) {
          if (cardOverflowPx > 8) {
            el.scrollIntoView?.({ block: "center", inline: "nearest" });
          }
          const st = getComputedStyle(el);
          const r = el.getBoundingClientRect();
          if (st.visibility === "hidden" || st.display === "none" || parseFloat(st.opacity || "1") < 0.1 || r.width < 8 || r.height < 8) {
            invisibleControls++;
            continue;
          }
          if (cardRect && r.top < cardRect.bottom - 2 && r.bottom > cardRect.bottom + 2) {
            halfClippedControls++;
          }
          const cx = Math.min(vw - 1, Math.max(1, r.left + r.width / 2));
          const cy = Math.min(vh - 1, Math.max(1, r.top + r.height / 2));
          const hit = document.elementFromPoint(cx, cy);
          if (!hit || (hit !== el && !el.contains(hit) && !hit.contains(el))) {
            occludedControls++;
          }
          el.focus?.();
          if (document.activeElement !== el) {
            unfocusableControls++;
          }
        }
        if (cardOverflowPx > 8) {
          const csCard = card ? getComputedStyle(card) : null;
          const cardScrollable = Boolean(csCard && /(auto|scroll)/.test(csCard.overflowY || ""));
          scrollableReachableOk = Boolean(
            cardScrollable &&
            invisibleControls === 0 &&
            occludedControls === 0 &&
            unfocusableControls === 0 &&
            halfClippedControls === 0
          );
          if (card) card.scrollTop = 0;
        }
        return {
          vw,
          vh,
          cardOverflowPx,
          scrollableReachableOk,
          cardFitsViewport,
          btnVisibleInViewport,
          allPresetsCount: presets.length,
          presetsReachable,
          missingControlIds,
          missingControls: missingControlIds.length,
          requiredControlsChecked: requiredControls.length,
          invisibleControls,
          occludedControls,
          unfocusableControls,
          halfClippedControls,
        };
      });
      titleResults[vp.label] = {
        ok: evaluateTitleLayout(metrics),
        ...metrics,
      };
      await ctx.close();
    }

    gates["SC3-VIS-006"] = {
      ok: Boolean(titleResults["1280x720"].ok && titleResults["1920x1080"].ok),
      viewports: titleResults,
    };

    // -----------------------------------------------------------------------
    // Live Gameplay Visual, Input, Flora & Perf Session (1280x720 Survival seed=42)
    // Covers SC3-VIS-001..005, 007, 009, 010
    // -----------------------------------------------------------------------
    {
      const ctx = await browser.newContext({ viewport: { width: 1280, height: 720 } });
      const page = await ctx.newPage();
      attachTelemetry(page, "gameplay-720p");

      const sep = playUrl.includes("?") ? "&" : "?";
      await page.goto(`${playUrl}${sep}seed=42&mode=survival&autostart=1`, { waitUntil: "domcontentloaded", timeout: 30000 });
      await page.waitForFunction(
        () => Boolean(window.__SELUNECRAFT__?.ready === true && window.__SELUNECRAFT__?.isPlaying?.()),
        null,
        { timeout: 30000 }
      );

      // Wait up to 16s for 7x7 horizon streaming ring to settle cleanly
      await page.evaluate(async () => {
        const sc = window.__SELUNECRAFT__;
        const t0 = performance.now();
        let lastSub = -1;
        let stableMs = 0;
        while (performance.now() - t0 < 16000) {
          const st = sc.getState();
          const cx0 = Math.floor((st.x || 0) / 16);
          const cz0 = Math.floor((st.z || 0) / 16);
          let loaded7x7 = 0;
          for (let dz = -3; dz <= 3; dz++) {
            for (let dx = -3; dx <= 3; dx++) {
              if (sc.isChunkPending(cx0 + dx, cz0 + dz) === false) loaded7x7++;
            }
          }
          const sub = sc.getRenderStats?.()?.packedSubchunkCount ?? 0;
          const ws = sc.getWorldStatus?.();
          if (loaded7x7 >= 49 && sub >= 60 && (ws?.workerActive ?? 0) === 0) break;
          if (sub === lastSub && sub > 0 && (ws?.workerActive ?? 0) === 0) {
            stableMs += 200;
            if (stableMs >= 1600) break;
          } else {
            stableMs = 0;
          }
          lastSub = sub;
          await new Promise((r) => setTimeout(r, 200));
        }
      });
      await waitFrames(page, 20);

      // Freeze daytime sun during 360deg + held-block captures so frames are deterministic!
      await page.evaluate(() => {
        const sc = window.__SELUNECRAFT__;
        sc.dispatch("setDayLength", "100000000");
        sc.dispatch("setTime", "0.25");
      });
      await waitFrames(page, 6);

      // Snapshot resident audit state + ALL explicit visible HUD surface rects
      const baseAudit = await page.evaluate(() => {
        const sc = window.__SELUNECRAFT__;
        const st = sc.getState();
        const cx0 = Math.floor((st.x || 0) / 16);
        const cz0 = Math.floor((st.z || 0) / 16);
        let loaded7x7 = 0;
        for (let dz = -3; dz <= 3; dz++) {
          for (let dx = -3; dx <= 3; dx++) {
            if (sc.isChunkPending(cx0 + dx, cz0 + dz) === false) loaded7x7++;
          }
        }
        const rs = sc.getRenderStats?.() || {};
        const ws = sc.getWorldStatus?.() || {};
        const audit = sc.dispatch("getVisualAuditState", "");
        const hudIds = [
          "hud-left",
          "hud-right",
          "journey",
          "survival-vitals",
          "hotbar-label",
          "hotbar",
          "look-hint",
        ];
        const hudRects = [];
        for (const id of hudIds) {
          const el = document.getElementById(id);
          if (!el) continue;
          const cs = getComputedStyle(el);
          const r = el.getBoundingClientRect();
          if (cs.display === "none" || cs.visibility === "hidden" || parseFloat(cs.opacity || "1") < 0.05 || r.width < 10 || r.height < 10) {
            continue;
          }
          hudRects.push({
            id,
            left: Math.round(r.left),
            top: Math.round(r.top),
            right: Math.round(r.right),
            bottom: Math.round(r.bottom),
          });
        }
        return {
          st,
          loaded7x7,
          packedSubchunkCount: rs.packedSubchunkCount ?? ws.subchunks ?? 0,
          glbParsedCount: ws.glbParsedCount ?? 0,
          glbErrorCount: ws.glbErrorCount ?? 0,
          audit: typeof audit === "string" ? JSON.parse(audit) : audit,
          hudRects,
        };
      });

      // Capture exact 8-angle sweep (0..315 deg step 45 deg): save 4 cardinal PNGs + analyze ALL 8 angles
      // and corroborate every visible projected companion orb against actual rendered frame pixels!
      const yawTargets = [
        { deg: 0, rad: 0.0, shot: captures.spawn0.path },
        { deg: 45, rad: Math.PI / 4, shot: null },
        { deg: 90, rad: Math.PI / 2, shot: captures.spawn90.path },
        { deg: 135, rad: (3 * Math.PI) / 4, shot: null },
        { deg: 180, rad: Math.PI, shot: captures.spawn180.path },
        { deg: 225, rad: (5 * Math.PI) / 4, shot: null },
        { deg: 270, rad: (3 * Math.PI) / 2, shot: captures.spawn270.path },
        { deg: 315, rad: (7 * Math.PI) / 4, shot: null },
      ];
      const yawChecks = [];
      const orbSamples = [];
      const angleImgs = {};

      for (const yt of yawTargets) {
        const actual = await setExactCamera(page, yt.rad, 0.0);
        const poseSt = await page.evaluate(() => window.__SELUNECRAFT__.getState());
        if (yt.deg === 0) {
          spawnPose = {
            seed: 42,
            x: Number((poseSt.x ?? 56).toFixed(4)),
            y: Number((poseSt.y ?? 24).toFixed(4)),
            z: Number((poseSt.z ?? 56).toFixed(4)),
            yaw: Number((actual.yaw ?? 0).toFixed(4)),
            pitch: Number((actual.pitch ?? 0).toFixed(4)),
          };
        }
        yawChecks.push({
          deg: yt.deg,
          targetYaw: yt.rad,
          actualYaw: actual.yaw,
          actualPitch: actual.pitch,
          x: Number((poseSt.x ?? 56).toFixed(4)),
          y: Number((poseSt.y ?? 24).toFixed(4)),
          z: Number((poseSt.z ?? 56).toFixed(4)),
          ok: angleDiffRad(actual.yaw ?? 99, yt.rad) < 0.08 && Math.abs(actual.pitch ?? 99) < 0.08,
        });
        const buf = yt.shot ? await page.screenshot({ path: yt.shot }) : await page.screenshot();
        const decoded = decodePng(buf);
        angleImgs[yt.deg] = decoded;
        const angleSnapshot = await page.evaluate(() => {
          const a = window.__SELUNECRAFT__.dispatch("getVisualAuditState", "");
          const orbsRaw = (typeof a === "string" ? JSON.parse(a) : a)?.moonglowOrbs || [];
          const hudIds = [
            "hud-left",
            "hud-right",
            "journey",
            "survival-vitals",
            "hotbar-label",
            "hotbar",
            "look-hint",
          ];
          const hudRects = [];
          for (const id of hudIds) {
            const el = document.getElementById(id);
            if (!el) continue;
            const cs = getComputedStyle(el);
            const r = el.getBoundingClientRect();
            if (cs.display === "none" || cs.visibility === "hidden" || parseFloat(cs.opacity || "1") < 0.05 || r.width < 10 || r.height < 10) {
              continue;
            }
            hudRects.push({
              id,
              left: Math.round(r.left),
              top: Math.round(r.top),
              right: Math.round(r.right),
              bottom: Math.round(r.bottom),
            });
          }
          return { orbsRaw, hudRects };
        });
        const orbsWithCorr = angleSnapshot.orbsRaw.map((orb) => {
          if (!orb || !orb.visible) return { ...orb, pixelCorroborated: false, brightOrDistinctPx: 0 };
          const corr = corroborateOrbPixels(decoded, orb);
          return {
            ...orb,
            pixelCorroborated: corr.corroborated,
            brightOrDistinctPx: corr.brightOrDistinctPx,
          };
        });
        orbSamples.push({ yawDeg: yt.deg, orbs: orbsWithCorr, hudRects: angleSnapshot.hudRects });
      }

      const img0 = angleImgs[0];
      const img90 = angleImgs[90];
      const img180 = angleImgs[180];
      const img270 = angleImgs[270];
      const panoImages = [img0, img90, img180, img270];
      const pano8Images = yawTargets.map((yt) => angleImgs[yt.deg]);

      // ---------------------------------------------------------------------
      // SC3-VIS-001: Served App Bundle Packed-Terrain Shader + Live Linked Atlas Binding + Non-Periodic 2D Detail
      // ---------------------------------------------------------------------
      const fetchedAppSources = Object.entries(servedModuleSources)
        .filter(([p]) => /selunecraft_app_mbt\.mjs$/i.test(p))
        .map(([p, src]) => ({
          path: p,
          hasPackedUAtlas: hasPackedTerrainAtlasShader(src),
        }));
      const fetchedAppBundleOk = fetchedAppSources.length >= 1;
      const servedBundleSamplesAtlas = fetchedAppSources.some((f) => f.hasPackedUAtlas);
      const packedShaderUsesAtlas = baseAudit.audit?.packedShaderUsesAtlas === true;
      const packedShaderBoundAtlas = baseAudit.audit?.packedShaderBoundAtlas === true;
      const texMetrics = analyzeInteriorTerrainTexture(panoImages);
      gates["SC3-VIS-001"] = {
        ok: Boolean(
          fetchedAppBundleOk &&
          servedBundleSamplesAtlas &&
          packedShaderUsesAtlas &&
          packedShaderBoundAtlas &&
          texMetrics.ok
        ),
        fetchedAppBundleOk,
        fetchedAppSources,
        servedBundleSamplesAtlas,
        packedShaderUsesAtlas,
        packedShaderBoundAtlas,
        ...texMetrics,
      };

      // ---------------------------------------------------------------------
      // SC3-VIS-002: 8-Angle Full Horizon + Hue-Agnostic Clear/Void + Continuous Silhouette
      // ---------------------------------------------------------------------
      const horizonByAngle = {};
      const voidRatios = {};
      let maxBelowHorizonSkyRatio = 0;
      let maxMidHorizonFlatRatio = 0;
      let maxDominantFlatLowerRatio = 0;
      let minTexturedSilhouetteCols = 16;
      let allAnglesHorizonOk = true;
      for (const yt of yawTargets) {
        const hm = analyzeHorizonMetrics(angleImgs[yt.deg]);
        const key = `${yt.deg}deg`;
        horizonByAngle[key] = hm;
        voidRatios[key] = hm.belowHorizonSkyRatio;
        if (hm.belowHorizonSkyRatio > maxBelowHorizonSkyRatio) maxBelowHorizonSkyRatio = hm.belowHorizonSkyRatio;
        if (hm.midHorizonFlatRatio > maxMidHorizonFlatRatio) maxMidHorizonFlatRatio = hm.midHorizonFlatRatio;
        if (hm.dominantFlatLowerRatio > maxDominantFlatLowerRatio) maxDominantFlatLowerRatio = hm.dominantFlatLowerRatio;
        if (hm.texturedSilhouetteCols < minTexturedSilhouetteCols) minTexturedSilhouetteCols = hm.texturedSilhouetteCols;
        if (!hm.ok) allAnglesHorizonOk = false;
      }
      const allYawAnglesExact = yawChecks.length === 8 && yawChecks.every((c) => c.ok);
      const residentChunks = baseAudit.audit?.world?.residentChunks ?? baseAudit.loaded7x7;
      gates["SC3-VIS-002"] = {
        ok: Boolean(
          allYawAnglesExact &&
          baseAudit.loaded7x7 >= 49 &&
          residentChunks >= 49 &&
          baseAudit.packedSubchunkCount >= 60 &&
          allAnglesHorizonOk
        ),
        allYawAnglesExact,
        anglesTested: yawChecks.length,
        yawChecks,
        spawnPose,
        loaded7x7: baseAudit.loaded7x7,
        residentChunks,
        packedSubchunkCount: baseAudit.packedSubchunkCount,
        voidRatios,
        horizonByAngle,
        maxBelowHorizonSkyRatio,
        maxMidHorizonFlatRatio,
        maxDominantFlatLowerRatio,
        minTexturedSilhouetteCols,
      };

      // ---------------------------------------------------------------------
      // SC3-VIS-003: Real Resident World Features + Separated Water/Emissive + Dedicated Natural Pond Shoreline
      // ---------------------------------------------------------------------
      const matMetrics = analyzeMaterialDiversity(panoImages);
      // Locate a real natural open-sky resident water-and-bank shoreline >= 16m away from Shrine (56, *, 56)
      const pondProbe = await page.evaluate(() => {
        const sc = window.__SELUNECRAFT__;
        const orig = sc.getState();
        const getBlock = (x, y, z) => {
          const raw = sc.dispatch("getBlockForQa", JSON.stringify([x, y, z]));
          const n = Number(typeof raw === "string" ? raw : JSON.stringify(raw));
          return Number.isFinite(n) ? n : -1;
        };
        const isAirOrWater = (b) => b === 0 || b === 5;
        const hasClearSightline = (x0, y0, z0, x1, y1, z1) => {
          for (let s = 1; s <= 5; s++) {
            const t = s / 6;
            const bx = Math.floor(x0 + (x1 - x0) * t);
            const by = Math.floor(y0 + (y1 - y0) * t);
            const bz = Math.floor(z0 + (z1 - z0) * t);
            if (!isAirOrWater(getBlock(bx, by, bz))) return false;
          }
          return true;
        };
        const dirs = [
          [1, 0], [-1, 0], [0, 1], [0, -1],
          [1, 1], [1, -1], [-1, 1], [-1, -1],
        ];
        let best = null;
        for (let wx = 16; wx <= 96; wx += 2) {
          for (let wz = 16; wz <= 96; wz += 2) {
            const shrineDist = Math.hypot(wx - 56, wz - 56);
            if (shrineDist < 16) continue;
            // Scan top-down for first non-air block: must be open-sky Water (5)
            let wy = -1;
            for (let y = 38; y >= 10; y--) {
              const b = getBlock(wx, y, wz);
              if (b === 0) continue;
              if (b === 5) wy = y;
              break;
            }
            if (wy < 0) continue;
            // Count open-sky surface water cluster around (wx, wy, wz)
            let waterCluster = 0;
            for (let ox = -2; ox <= 2; ox++) {
              for (let oz = -2; oz <= 2; oz++) {
                if (getBlock(wx + ox, wy, wz + oz) === 5 && getBlock(wx + ox, wy + 1, wz + oz) === 0) {
                  waterCluster++;
                }
              }
            }
            if (waterCluster < 4) continue;
            for (const [dx, dz] of dirs) {
              for (const dist of [2, 3]) {
                const bx = wx + dx * dist;
                const bz = wz + dz * dist;
                // Find open-sky dry bank surface (Grass=1, Dirt=2, Stone=3, Sand=4) within +0..+4 of water level
                let bankY = -1;
                for (let sy = wy + 4; sy >= wy; sy--) {
                  const bb = getBlock(bx, sy, bz);
                  if (bb === 1 || bb === 2 || bb === 3 || bb === 4) {
                    if (getBlock(bx, sy + 1, bz) === 0 && getBlock(bx, sy + 2, bz) === 0 && getBlock(bx, sy + 3, bz) === 0) {
                      bankY = sy + 1;
                      break;
                    }
                  }
                }
                if (bankY < 0) continue;
                const eyeX = bx + 0.5;
                const eyeY = bankY + 1.62;
                const eyeZ = bz + 0.5;
                if (!hasClearSightline(eyeX, eyeY, eyeZ, wx + 0.5, wy + 0.5, wz + 0.5)) continue;
                const horizDist = Math.hypot(wx - bx, wz - bz);
                const lookYaw = Math.atan2(wx - bx, wz - bz);
                const lookPitch = Math.max(-0.55, Math.min(-0.28, Math.atan2(wy + 0.4 - eyeY, horizDist)));
                const dotShrine = (wx - bx) * (56 - bx) + (wz - bz) * (56 - bz);
                const bankBonus = getBlock(bx, bankY - 1, bz) === 1 || getBlock(bx, bankY - 1, bz) === 4 ? 25 : 0;
                const score = waterCluster * 3 + bankBonus + (dotShrine <= 0 ? 40 : 0) - Math.abs(bankY - (wy + 1)) * 4;
                if (!best || score > best.score) {
                  best = {
                    score,
                    waterPos: [wx, wy, wz],
                    bankPos: [eyeX, bankY + 0.05, eyeZ],
                    lookYaw: Number(lookYaw.toFixed(4)),
                    lookPitch: Number(lookPitch.toFixed(4)),
                    waterCluster,
                    shrineDist: Number(shrineDist.toFixed(1)),
                    facingAwayFromShrine: dotShrine <= 0,
                  };
                }
              }
            }
          }
        }
        return {
          origPose: [orig.x ?? 56, orig.y ?? 24, orig.z ?? 56, sc.getYaw?.() ?? 0, sc.getPitch?.() ?? 0],
          found: best,
        };
      });
      let pondMetrics = { ok: false, foundNaturalPond: false, waterBlueRatio: 0, bankMaterialRatio: 0, emissiveRatio: 0 };
      if (pondProbe.found) {
        await page.evaluate((f) => {
          window.__SELUNECRAFT__.dispatch(
            "teleportForQa",
            JSON.stringify([f.bankPos[0], f.bankPos[1], f.bankPos[2], f.lookYaw, f.lookPitch])
          );
        }, pondProbe.found);
        await waitFrames(page, 18);
        const pondBuf = await page.screenshot({ path: captures.pondShoreline.path });
        const pondImg = decodePng(pondBuf);
        pondMetrics = {
          foundNaturalPond: true,
          ...pondProbe.found,
          ...analyzePondShoreline(pondImg),
        };
        // Restore exact spawn pose before continuing
        await page.evaluate((op) => {
          window.__SELUNECRAFT__.dispatch("teleportForQa", JSON.stringify(op));
        }, pondProbe.origPose);
        await waitFrames(page, 14);
      } else {
        // Still save diagnostic frame so SC3-VIS-008 records exact failure cleanly
        await page.screenshot({ path: captures.pondShoreline.path });
      }
      const richEval = evaluateWorldRichness(baseAudit.audit?.world, matMetrics, pondMetrics);
      gates["SC3-VIS-003"] = {
        ok: richEval.ok,
        residentOk: richEval.residentOk,
        pixelOk: richEval.pixelOk,
        pondOk: richEval.pondOk,
        pondShoreline: pondMetrics,
        world: baseAudit.audit?.world || null,
        ...matMetrics,
      };

      // ---------------------------------------------------------------------
      // SC3-VIS-004: Upright 3-Face Held-Block Texture & Orientation (Creative Slot 1 Grass vs Slot 2 Stone)
      // ---------------------------------------------------------------------
      {
        const heldCtx = await browser.newContext({ viewport: { width: 1280, height: 720 } });
        const heldPage = await heldCtx.newPage();
        attachTelemetry(heldPage, "held-block-creative");
        const sepH = playUrl.includes("?") ? "&" : "?";
        await heldPage.goto(`${playUrl}${sepH}seed=42&mode=creative&autostart=1`, { waitUntil: "domcontentloaded", timeout: 30000 });
        await heldPage.waitForFunction(
          () => {
            const sc = window.__SELUNECRAFT__;
            const ws = sc?.getWorldStatus?.();
            return Boolean(sc?.ready === true && (ws?.subchunks ?? 0) >= 60 && (ws?.workerActive ?? 1) === 0);
          },
          null,
          { timeout: 25000 }
        );
        await waitFrames(heldPage, 10);
        await heldPage.evaluate(() => {
          const sc = window.__SELUNECRAFT__;
          sc.dispatch("setDayLength", "100000000");
          sc.dispatch("setTime", "0.25");
        });
        await setExactCamera(heldPage, 0.0, 0.0);
        await heldPage.keyboard.press("Digit1");
        await waitFrames(heldPage, 6);
        const slot1Snap = await heldPage.evaluate(() => {
          const sc = window.__SELUNECRAFT__;
          const raw = sc.dispatch("getVisualAuditState", "");
          const audit = typeof raw === "string" ? JSON.parse(raw) : raw;
          return {
            state: sc.getState(),
            hudLabel: (document.getElementById("hotbar-label")?.textContent || "").trim(),
            heldBlockId: audit?.heldBlockId,
            heldGearId: audit?.heldGearId,
            heldItemLabel: audit?.heldItemLabel,
          };
        });
        const slot1State = slot1Snap.state;
        const heldGrassImg = decodePng(await heldPage.screenshot());
        // Contrast against Digit3 (Stone, or Digit6 Marble if Digit2 is Dirt — Dirt shares brown side pixels with Grass!)
        await heldPage.keyboard.press("Digit3");
        await waitFrames(heldPage, 6);
        const slot2Snap = await heldPage.evaluate(() => {
          const sc = window.__SELUNECRAFT__;
          const raw = sc.dispatch("getVisualAuditState", "");
          const audit = typeof raw === "string" ? JSON.parse(raw) : raw;
          return {
            state: sc.getState(),
            hudLabel: (document.getElementById("hotbar-label")?.textContent || "").trim(),
            heldBlockId: audit?.heldBlockId,
            heldGearId: audit?.heldGearId,
            heldItemLabel: audit?.heldItemLabel,
          };
        });
        const slot2State = slot2Snap.state;
        const heldStoneImg = decodePng(await heldPage.screenshot());
        await heldCtx.close();

        const slotSelectionVerified = Boolean(
          slot1State.selectedSlot !== slot2State.selectedSlot ||
          slot1State.hotbarSlot !== slot2State.hotbarSlot ||
          slot1State.heldBlock !== slot2State.heldBlock ||
          slot1State.slot !== slot2State.slot
        );
        const heldViewmodelTelemetryOk = Boolean(
          typeof slot1Snap.heldBlockId === "number" &&
          typeof slot2Snap.heldBlockId === "number" &&
          slot1Snap.heldBlockId > 0 &&
          slot2Snap.heldBlockId > 0 &&
          slot1Snap.heldBlockId !== slot2Snap.heldBlockId
        );
        const heldMetrics = analyzeHeldBlock3Face(heldGrassImg, heldStoneImg);
        gates["SC3-VIS-004"] = {
          ok: Boolean(slotSelectionVerified && heldViewmodelTelemetryOk && heldMetrics.ok),
          slotSelectionVerified,
          heldViewmodelTelemetryOk,
          slot1Held: {
            hudLabel: slot1Snap.hudLabel,
            heldBlockId: slot1Snap.heldBlockId ?? null,
            heldGearId: slot1Snap.heldGearId ?? null,
            heldItemLabel: slot1Snap.heldItemLabel ?? null,
          },
          slot2Held: {
            hudLabel: slot2Snap.hudLabel,
            heldBlockId: slot2Snap.heldBlockId ?? null,
            heldGearId: slot2Snap.heldGearId ?? null,
            heldItemLabel: slot2Snap.heldItemLabel ?? null,
          },
          ...heldMetrics,
        };
      }

      // ---------------------------------------------------------------------
      // SC3-VIS-005: Color-Agnostic Projected Companion Visibility + Live Per-Angle HUD Overlap + Pixel Corroboration
      // ---------------------------------------------------------------------
      const compEval = evaluateCompanionHudOverlap(orbSamples, baseAudit.hudRects, {
        minRadiusPx: 12,
        maxRadiusPx: 105,
        minHudRects: 5,
        requireCorroboration: true,
      });
      gates["SC3-VIS-005"] = {
        ...compEval,
        hudRectsCount: baseAudit.hudRects.length,
        hudRectIds: baseAudit.hudRects.map((h) => h.id),
        perAngleHudRectCounts: orbSamples.map((s) => ({ yawDeg: s.yawDeg, count: (s.hudRects || []).length })),
        orbSamplesCount: orbSamples.length,
      };

      // ---------------------------------------------------------------------
      // SC3-VIS-010 (Part A — Mouse / Camera Orientation & Right-Click Suppression)
      // ---------------------------------------------------------------------
      await setExactCamera(page, 0.0, 0.0);
      const inputCheck = await page.evaluate(() => {
        const st = window.__SELUNECRAFT__.getState();
        let contextPrevented = false;
        const canvas = document.getElementById("gl-canvas");
        const ev = new MouseEvent("contextmenu", { bubbles: true, cancelable: true, button: 2 });
        if (canvas) {
          canvas.dispatchEvent(ev);
          contextPrevented = ev.defaultPrevented;
        }
        return {
          yaw0: window.__SELUNECRAFT__.getYaw(),
          pitch0: window.__SELUNECRAFT__.getPitch(),
          broken0: st.broken ?? 0,
          contextPrevented,
        };
      });
      // Drag RIGHT (+90px) and UP (-60px) using real Playwright mouse events!
      await page.mouse.move(640, 360);
      await page.mouse.down({ button: "left" });
      await page.mouse.move(730, 300, { steps: 6 });
      await page.mouse.up({ button: "left" });
      await waitFrames(page, 8);
      const afterDrag = await page.evaluate(() => {
        const sc = window.__SELUNECRAFT__;
        const st = sc.getState();
        return { yaw1: sc.getYaw(), pitch1: sc.getPitch(), broken1: st.broken ?? 0 };
      });
      const dragRightYawDelta = Number((afterDrag.yaw1 - inputCheck.yaw0).toFixed(4));
      const dragUpPitchDelta = Number((afterDrag.pitch1 - inputCheck.pitch0).toFixed(4));
      const dragBrokenDelta = afterDrag.broken1 - inputCheck.broken0;

      // ---------------------------------------------------------------------
      // SC3-VIS-007: Stable-ID Grounded Creatures, Real Hold-to-Mine Drop Projection, Tight Shrine Beacon ROI, 12 HUD Surfaces
      // ---------------------------------------------------------------------
      const daySkyLuma = averageUpperSkyLuma(img0);
      // Aim down at the Grass block directly in front of spawn (0, -0.45 rad)
      await setExactCamera(page, 0.0, -0.45);
      await waitFrames(page, 6);
      const preMineAudit = await page.evaluate(() => {
        const sc = window.__SELUNECRAFT__;
        const st = sc.getState();
        const a = sc.dispatch("getVisualAuditState", "");
        const parsed = typeof a === "string" ? JSON.parse(a) : a;
        return {
          broken: st.broken ?? 0,
          hit: st.hit,
          hitBlock: st.hitBlock,
          cam: {
            x: st.x ?? 56,
            y: (st.y ?? 24) + 1.62,
            z: st.z ?? 56,
            yaw: sc.getYaw?.() ?? 0,
            pitch: sc.getPitch?.() ?? -0.45,
          },
          dropCount: parsed?.world?.dropCount ?? 0,
          drops: Array.isArray(parsed?.world?.drops) ? parsed.world.drops : [],
        };
      });
      const preMineImg = decodePng(await page.screenshot());

      // Real interactive left-mouse hold-to-mine (NO breakBlock() shortcut!) — hold up to 2.8s until block breaks
      await page.mouse.move(640, 360);
      await page.mouse.down({ button: "left" });
      const mineT0 = Date.now();
      while (Date.now() - mineT0 < 2800) {
        await page.waitForTimeout(100);
        const curBroken = await page.evaluate(() => window.__SELUNECRAFT__.getState().broken ?? 0);
        if (curBroken > preMineAudit.broken) break;
      }
      await page.mouse.up({ button: "left" });
      await waitFrames(page, 12);

      const postMineImg = decodePng(await page.screenshot());
      const centerChangedPx = countCenterPixelDelta(preMineImg, postMineImg);
      const postMineAudit = await page.evaluate(() => {
        const sc = window.__SELUNECRAFT__;
        const st = sc.getState();
        const a = sc.dispatch("getVisualAuditState", "");
        const parsed = typeof a === "string" ? JSON.parse(a) : a;
        return {
          broken: st.broken ?? 0,
          cam: {
            x: st.x ?? 56,
            y: (st.y ?? 24) + 1.62,
            z: st.z ?? 56,
            yaw: sc.getYaw?.() ?? 0,
            pitch: sc.getPitch?.() ?? -0.45,
          },
          dropCount: parsed?.world?.dropCount ?? 0,
          drops: Array.isArray(parsed?.world?.drops) ? parsed.world.drops : [],
        };
      });
      const preDropIds = new Set(
        (preMineAudit.drops || []).filter((d) => typeof d?.id === "number").map((d) => d.id)
      );
      const newDrops = (postMineAudit.drops || []).filter(
        (d) => typeof d?.id === "number" && !preDropIds.has(d.id)
      );
      const trackedDrop = newDrops.length > 0 ? newDrops[0] : null;
      let dropBox = null;
      let dropBoxChangedPx = 0;
      if (trackedDrop && typeof trackedDrop.x === "number") {
        const proj = projectWorldPointToScreen(
          trackedDrop.x,
          trackedDrop.y + 0.18,
          trackedDrop.z,
          postMineAudit.cam,
          postMineImg.width,
          postMineImg.height
        );
        if (proj.visible) {
          dropBox = {
            minX: Math.max(0, Math.round(proj.sx - 32)),
            minY: Math.max(0, Math.round(proj.sy - 32)),
            maxX: Math.min(postMineImg.width - 1, Math.round(proj.sx + 32)),
            maxY: Math.min(postMineImg.height - 1, Math.round(proj.sy + 32)),
          };
          dropBoxChangedPx = countBoxPixelDelta(preMineImg, postMineImg, dropBox);
        }
      }

      // Aim directly at Moonstone Shrine altar (56, 26.5, 61..70) from player position & switch to NIGHT
      const shrineYaw = await page.evaluate(() => {
        const st = window.__SELUNECRAFT__.getState();
        const dx = 56 - (st.x || 56);
        const dz = 70 - (st.z || 56);
        return Math.atan2(-dx, dz);
      });
      await setExactCamera(page, shrineYaw, -0.04);
      await page.evaluate(() => { window.__SELUNECRAFT__.dispatch("setTime", "0.92"); });
      await waitFrames(page, 18);

      const nightMeta = await page.evaluate(() => {
        const sc = window.__SELUNECRAFT__;
        const st = sc.getState();
        const ws = sc.getWorldStatus?.() || {};
        const a = sc.dispatch("getVisualAuditState", "");
        const audit = typeof a === "string" ? JSON.parse(a) : a;
        const heartsEl = document.getElementById("vitals-hearts");
        const hungerEl = document.getElementById("vitals-hunger");
        const lunarEl = document.getElementById("hud-lunar-icon");
        const heartSvgCount = heartsEl
          ? heartsEl.querySelectorAll('svg, img[src^="data:image/svg+xml"]').length
          : 0;
        const hungerSvgCount = hungerEl
          ? hungerEl.querySelectorAll('svg, img[src^="data:image/svg+xml"]').length
          : 0;
        const lunarSvgCount = lunarEl
          ? lunarEl.querySelectorAll('svg, img[src^="data:image/svg+xml"]').length
          : 0;
        const hotbarPixelIconCount = document.querySelectorAll("#hotbar canvas, #hotbar img").length;
        const vitalsText = `${heartsEl?.textContent || ""}${hungerEl?.textContent || ""}`;
        const hasPlainUnicodeVitals = /[♥◆]/.test(vitalsText);
        const required12Surfaces = [
          "hud-left",
          "hud-right",
          "journey",
          "survival-vitals",
          "hotbar",
          "look-hint",
          "screen-inventory",
          "screen-crafting",
          "screen-furnace",
          "screen-chest",
          "screen-perf",
          "screen-conflict",
        ];
        const missingHudSurfaces = required12Surfaces.filter((id) => !document.getElementById(id));
        return {
          skyLabel: document.getElementById("hud-sky")?.textContent?.trim() || "",
          cam: {
            x: st.x ?? 56,
            y: (st.y ?? 24) + 1.62,
            z: st.z ?? 56,
            yaw: sc.getYaw?.() ?? 0,
            pitch: sc.getPitch?.() ?? -0.04,
          },
          mainGlError: audit?.mainGlError,
          glbParsedCount: ws.glbParsedCount ?? 0,
          glbErrorCount: ws.glbErrorCount ?? 0,
          creatures: audit?.world?.creatures || [],
          world: audit?.world || null,
          floraSubchunks: audit?.floraSubchunks ?? 0,
          hudSurfacesPresentCount: required12Surfaces.length - missingHudSurfaces.length,
          missingHudSurfaces,
          hudArt: {
            heartSvgCount,
            hungerSvgCount,
            lunarSvgCount,
            hotbarPixelIconCount,
            hasPlainUnicodeVitals,
          },
        };
      });
      const nightPngBuf = await page.screenshot({ path: captures.nightShrine.path });
      const nightImg = decodePng(nightPngBuf);
      const nightSkyLuma = averageUpperSkyLuma(nightImg);
      // Project tight central Shrine altar crystal/lantern column (x: 55..57, y: 25..29, z: 61..65)
      const shrineCorners = [
        [55, 25, 61], [57, 25, 61], [55, 29, 61], [57, 29, 61],
        [55, 25, 65], [57, 25, 65], [55, 29, 65], [57, 29, 65],
      ];
      let sbMinX = nightImg.width, sbMinY = nightImg.height, sbMaxX = 0, sbMaxY = 0;
      for (const [cx, cy, cz] of shrineCorners) {
        const p = projectWorldPointToScreen(cx, cy, cz, nightMeta.cam, nightImg.width, nightImg.height);
        if (p.depth > 0.2) {
          if (p.sx < sbMinX) sbMinX = p.sx;
          if (p.sx > sbMaxX) sbMaxX = p.sx;
          if (p.sy < sbMinY) sbMinY = p.sy;
          if (p.sy > sbMaxY) sbMaxY = p.sy;
        }
      }
      const shrineBeaconBox = {
        minX: Math.max(0, Math.floor(sbMinX)),
        minY: Math.max(0, Math.floor(sbMinY)),
        maxX: Math.min(nightImg.width - 1, Math.ceil(sbMaxX)),
        maxY: Math.min(nightImg.height - 1, Math.ceil(sbMaxY)),
      };
      const shrineBeaconPx =
        shrineBeaconBox.maxX > shrineBeaconBox.minX + 10 && shrineBeaconBox.maxY > shrineBeaconBox.minY + 10
          ? countNightBeaconPixels(nightImg, shrineBeaconBox)
          : 0;

      // Measure real walking footsteps SFX on open flat meadow (turn 90deg clear of Shrine steps, poll up to 2400ms)
      await setExactCamera(page, Math.PI / 2, 0.0);
      const footstepsBefore = await page.evaluate(() => {
        const a = typeof window.__selunecraftAudioDebug === "function" ? window.__selunecraftAudioDebug() : {};
        return a?.footstepsRecorded ?? 0;
      });
      await page.keyboard.down("KeyW");
      const walkT0 = Date.now();
      while (Date.now() - walkT0 < 2400) {
        await page.waitForTimeout(150);
        const curSteps = await page.evaluate(() => (typeof window.__selunecraftAudioDebug === "function" ? window.__selunecraftAudioDebug()?.footstepsRecorded ?? 0 : 0));
        if (curSteps > footstepsBefore) break;
      }
      await page.keyboard.up("KeyW");
      await page.keyboard.down("KeyS");
      await page.waitForTimeout(600);
      await page.keyboard.up("KeyS");
      await waitFrames(page, 10);
      // Restore spawn position for subsequent flora/perf captures
      await page.evaluate((op) => {
        if (op) window.__SELUNECRAFT__.dispatch("teleportForQa", JSON.stringify(op));
      }, pondProbe.origPose);
      await waitFrames(page, 8);
      const footstepsAfter = await page.evaluate(() => {
        const a = typeof window.__selunecraftAudioDebug === "function" ? window.__selunecraftAudioDebug() : {};
        return a?.footstepsRecorded ?? 0;
      });
      const footstepsDelta = footstepsAfter - footstepsBefore;

      // Measure real creature movement strictly by STABLE NUMERIC ID (NEVER array index!)
      const initialCreatures = baseAudit.audit?.world?.creatures || [];
      const creatureMove = computeCreatureDisplacementById(initialCreatures, nightMeta.creatures);

      const g7Eval = evaluateGameplayAndNight({
        creatures: nightMeta.creatures,
        creatureIdTrackedCount: creatureMove.trackedCount,
        maxCreatureDisplacement: creatureMove.maxDisplacement,
        footstepsDelta,
        mainGlError: nightMeta.mainGlError,
        brokenBefore: preMineAudit.broken,
        brokenAfter: postMineAudit.broken,
        dropCountBefore: preMineAudit.dropCount,
        dropCountAfter: postMineAudit.dropCount,
        newDropId: trackedDrop?.id ?? null,
        dropBoxChangedPx,
        centerChangedPx,
        skyLabel: nightMeta.skyLabel,
        daySkyLuma,
        nightSkyLuma,
        shrineBeaconPx,
        hudArt: nightMeta.hudArt,
        hudSurfacesPresentCount: nightMeta.hudSurfacesPresentCount,
        missingHudSurfaces: nightMeta.missingHudSurfaces,
        glbParsedCount: nightMeta.glbParsedCount,
        glbErrorCount: nightMeta.glbErrorCount,
        pageErrors: allPageErrors,
        consoleErrors: allConsoleErrors,
        httpErrors: allHttpErrors,
        requestFailed: allRequestFailed,
      });
      gates["SC3-VIS-007"] = {
        ...g7Eval,
        creatureIdTrackedCount: creatureMove.trackedCount,
        brokenBefore: preMineAudit.broken,
        brokenAfter: postMineAudit.broken,
        dropCountBefore: preMineAudit.dropCount,
        dropCountAfter: postMineAudit.dropCount,
        newDropId: trackedDrop?.id ?? null,
        dropBox,
        dropBoxChangedPx,
        centerChangedPx,
        daySkyLuma,
        nightSkyLuma,
        skyLabel: nightMeta.skyLabel,
        shrineBeaconBox,
        shrineBeaconPx,
        hudSurfacesPresentCount: nightMeta.hudSurfacesPresentCount,
        missingHudSurfaces: nightMeta.missingHudSurfaces,
        hudArt: nightMeta.hudArt,
        mainGlError: nightMeta.mainGlError,
        glbParsedCount: nightMeta.glbParsedCount,
        glbErrorCount: nightMeta.glbErrorCount,
      };

      // ---------------------------------------------------------------------
      // SC3-VIS-010 (Part B — Rendered Close-Ups of Moonflower, Starroot, AND Torch vs Paired Empty Pedestal!)
      // ---------------------------------------------------------------------
      const propPedestal = await page.evaluate(() => {
        const sc = window.__SELUNECRAFT__;
        sc.dispatch("setTime", "0.25");
        const st = sc.getState();
        const fx = Math.floor(st.x || 56);
        const fz = Math.floor((st.z || 56) + 2);
        const fy = Math.floor(st.y || 24);
        // Clean solid Grass pedestal + clear empty air cell above for paired baseline
        sc.dispatch("setBlockForQa", JSON.stringify([fx, fy - 1, fz, 1]));
        sc.dispatch("setBlockForQa", JSON.stringify([fx, fy, fz, 0]));
        return { fx, fy, fz };
      });
      // Release any pointer lock acquired by the left-click swing before opening Perf [F3]
      await page.evaluate(() => {
        if (document.pointerLockElement) document.exitPointerLock?.();
      });
      await setExactCamera(page, 0.0, -0.32);
      await waitFrames(page, 12);
      const propCam = await page.evaluate(() => {
        const sc = window.__SELUNECRAFT__;
        const st = sc.getState();
        return {
          x: st.x ?? 56,
          y: (st.y ?? 24) + 1.62,
          z: st.z ?? 56,
          yaw: sc.getYaw?.() ?? 0,
          pitch: sc.getPitch?.() ?? -0.32,
        };
      });
      const emptyPedestalImg = decodePng(await page.screenshot());

      // Project exact 1x1x1 prop cell and support block cell directly beneath it
      const projectBlockBox = (bx, by, bz) => {
        let minX = 1280, minY = 720, maxX = 0, maxY = 0;
        for (const dx of [0.05, 0.95]) {
          for (const dy of [0.05, 0.95]) {
            for (const dz of [0.05, 0.95]) {
              const p = projectWorldPointToScreen(bx + dx, by + dy, bz + dz, propCam, 1280, 720);
              if (p.depth > 0.2) {
                if (p.sx < minX) minX = p.sx;
                if (p.sx > maxX) maxX = p.sx;
                if (p.sy < minY) minY = p.sy;
                if (p.sy > maxY) maxY = p.sy;
              }
            }
          }
        }
        return {
          minX: Math.max(0, Math.floor(minX)),
          minY: Math.max(0, Math.floor(minY)),
          maxX: Math.min(1279, Math.ceil(maxX)),
          maxY: Math.min(719, Math.ceil(maxY)),
        };
      };
      const propBox = projectBlockBox(propPedestal.fx, propPedestal.fy, propPedestal.fz);
      const supportBox = projectBlockBox(propPedestal.fx, propPedestal.fy - 1, propPedestal.fz);

      const propSpecs = [
        { key: "torch", id: 21, shot: captures.torchCloseup.path },
        { key: "starroot", id: 30, shot: captures.starrootCloseup.path },
        { key: "moonflower", id: 29, shot: captures.floraCloseup.path },
      ];
      const propCloseups = {};
      for (const ps of propSpecs) {
        const readback = await page.evaluate(({ fx, fy, fz, id }) => {
          const sc = window.__SELUNECRAFT__;
          const setOk = sc.dispatch("setBlockForQa", JSON.stringify([fx, fy, fz, id]));
          const rb = sc.dispatch("getBlockForQa", JSON.stringify([fx, fy, fz]));
          return { setOk, readbackId: Number(rb) };
        }, { ...propPedestal, id: ps.id });
        await waitFrames(page, 12);
        const propImg = decodePng(await page.screenshot({ path: ps.shot }));
        const evalRes = analyzePropCloseup(emptyPedestalImg, propImg, { propBox, supportBox });
        propCloseups[ps.key] = {
          blockId: ps.id,
          readbackId: Number.isFinite(readback.readbackId) ? readback.readbackId : null,
          propBox,
          supportBox,
          ...evalRes,
        };
      }
      const floraAudit = await page.evaluate(() => {
        const a = window.__SELUNECRAFT__.dispatch("getVisualAuditState", "");
        const parsed = typeof a === "string" ? JSON.parse(a) : a;
        return {
          floraSubchunks: parsed?.floraSubchunks ?? 0,
          floraBlocks: parsed?.world?.floraBlocks ?? 0,
          floraWithSolidGround: parsed?.world?.floraWithSolidGround ?? 0,
          floraMissingGround: parsed?.world?.floraMissingGround ?? 0,
        };
      });
      // ---------------------------------------------------------------------
      // SC3-VIS-010 (Part C — Pitch-Down -1.54 rad Audio / Listener Non-Collapse Regression)
      // ---------------------------------------------------------------------
      await setExactCamera(page, 0.0, -1.54);
      await waitFrames(page, 10);
      const pitchDownPre = await page.evaluate(() => {
        const sc = window.__SELUNECRAFT__;
        const a = typeof window.__selunecraftAudioDebug === "function" ? window.__selunecraftAudioDebug() : {};
        return {
          pitch: sc.getPitch?.() ?? 0,
          eventsBefore: a?.eventsPlayed ?? 0,
          ostPlayingBefore: a?.ostDeckPlaying === true,
        };
      });
      await page.mouse.move(640, 360);
      await page.mouse.click(640, 360, { button: "left" });
      await page.keyboard.down("KeyW");
      await page.waitForTimeout(350);
      await page.keyboard.up("KeyW");
      await waitFrames(page, 12);
      const pitchDownPost = await page.evaluate(() => {
        const sc = window.__SELUNECRAFT__;
        const a = typeof window.__selunecraftAudioDebug === "function" ? window.__selunecraftAudioDebug() : {};
        return {
          pitch: sc.getPitch?.() ?? 0,
          contextRunning: a?.contextState === "running",
          ostPlaying: a?.ostDeckPlaying === true,
          eventsAfter: a?.eventsPlayed ?? 0,
          listenerViolations: a?.listenerOrderViolations ?? 0,
        };
      });
      const pitchDownAudioData = {
        pitchDownPitchRad: Number(pitchDownPost.pitch.toFixed(3)),
        pitchDownContextRunning: pitchDownPost.contextRunning,
        pitchDownOstPlaying: pitchDownPost.ostPlaying,
        pitchDownEventsDelta: pitchDownPost.eventsAfter - pitchDownPre.eventsBefore,
        pitchDownListenerViolations: pitchDownPost.listenerViolations,
      };
      // Release any pointer lock acquired by the left-click swing before opening Perf [F3]
      await page.evaluate(() => {
        if (document.pointerLockElement) document.exitPointerLock?.();
      });
      await setExactCamera(page, 0.0, -0.32);

      const g10Eval = evaluateInputAndFlora({
        dragRightYawDelta,
        dragUpPitchDelta,
        dragBrokenDelta,
        rightClickContextPrevented: inputCheck.contextPrevented,
        propCloseups,
        ...floraAudit,
        ...pitchDownAudioData,
      });
      gates["SC3-VIS-010"] = {
        ...g10Eval,
        dragRightYawDelta,
        dragUpPitchDelta,
        dragBrokenDelta,
        rightClickContextPrevented: inputCheck.contextPrevented,
        propCloseups,
        ...floraAudit,
        ...pitchDownAudioData,
      };

      // ---------------------------------------------------------------------
      // SC3-VIS-009: Perf [F3] Live Stats Panel & 300-Frame Benchmark (ZERO text fallback, ZERO ?? 0!)
      // ---------------------------------------------------------------------
      await page.keyboard.press("F3");
      await waitFrames(page, 8);
      const checkPerfPanelBounds = async () =>
        page.evaluate(() => {
          const p = document.getElementById("screen-perf");
          const b = document.getElementById("perf-bench-result");
          if (!p || p.classList.contains("hidden")) {
            return { visible: false, benchFits: false, panelBottom: 0, benchBottom: 0, vh: window.innerHeight };
          }
          const pr = p.getBoundingClientRect();
          const br = b ? b.getBoundingClientRect() : null;
          const visible = pr.width > 120 && pr.height > 120 && pr.top >= 0 && pr.bottom <= window.innerHeight + 2 && pr.right <= window.innerWidth + 2;
          const benchFits = Boolean(br && br.height > 20 && br.bottom <= pr.bottom + 2 && br.bottom <= window.innerHeight + 2);
          return {
            visible,
            benchFits,
            panelBottom: Math.round(pr.bottom),
            benchBottom: br ? Math.round(br.bottom) : 0,
            vh: window.innerHeight,
          };
        });

      const panelBounds720Pre = await checkPerfPanelBounds();
      await page.click("#btn-perf-run-bench", { timeout: 5000 });
      await page.waitForFunction(() => {
        const sc = window.__SELUNECRAFT__;
        const snap = sc.dispatch("getPerfSnapshot", "");
        const obj = typeof snap === "string" ? JSON.parse(snap) : snap;
        const samples = typeof obj?.benchSamples === "number" ? obj.benchSamples : obj?.benchCount;
        return Boolean(obj && obj.benchRunning === false && typeof samples === "number" && samples >= 300);
      }, null, { timeout: 120000 });
      await waitFrames(page, 6);
      const panelBounds720Post = await checkPerfPanelBounds();
      await page.screenshot({ path: captures.perfF3.path });

      const perfData = await page.evaluate(() => {
        const sc = window.__SELUNECRAFT__;
        const raw = sc.dispatch("getPerfSnapshot", "");
        const snap = typeof raw === "string" ? JSON.parse(raw) : raw;
        const rawAudit = sc.dispatch("getVisualAuditState", "");
        const audit = typeof rawAudit === "string" ? JSON.parse(rawAudit) : rawAudit;
        const st = sc.getState?.() || {};
        const rs = sc.getRenderStats?.() || {};
        const benchText = document.getElementById("perf-bench-result")?.textContent?.trim() || "";
        const pickNum = (...vals) => {
          for (const v of vals) {
            if (typeof v === "number" && Number.isFinite(v)) return v;
          }
          return undefined;
        };
        const benchMaxFrameAllocs = pickNum(
          audit?.benchMaxFrameAllocs,
          snap?.benchMaxFrameAllocs
        );
        const benchSamples = pickNum(audit?.benchSamples, snap?.benchSamples);
        const benchAvgFps = pickNum(audit?.benchAvgFps, snap?.benchAvgFps);
        const benchOnePctLowFps = pickNum(audit?.benchOnePctLowFps, snap?.benchOnePctLowFps);
        const benchP95Ms = pickNum(audit?.benchP95Ms, snap?.benchP95Ms);
        const benchP99Ms = pickNum(audit?.benchP99Ms, snap?.benchP99Ms);
        const mAvg = benchText.match(/Avg\s+FPS:\s*([0-9]+(?:\.[0-9]+)?)/i);
        const parsedPanelAvgFps = mAvg ? Number(mAvg[1]) : null;
        return {
          snap,
          benchText,
          benchSamples,
          benchAvgFps,
          benchOnePctLowFps,
          benchP95Ms,
          benchP99Ms,
          benchMaxFrameAllocs,
          v3MaxFrameAllocs: benchMaxFrameAllocs,
          parsedPanelAvgFps,
        };
      });

      // Verify Perf [F3] also fits cleanly at 1920x1080
      await page.setViewportSize({ width: 1920, height: 1080 });
      await waitFrames(page, 6);
      const panelBounds1080 = await checkPerfPanelBounds();

      const panelAvgFpsDelta =
        typeof perfData.parsedPanelAvgFps === "number" && typeof perfData.benchAvgFps === "number"
          ? Number(Math.abs(perfData.parsedPanelAvgFps - perfData.benchAvgFps).toFixed(3))
          : null;

      const perfMetrics = {
        panelVisible720: Boolean(panelBounds720Pre.visible && panelBounds720Post.visible),
        panelVisible1080: panelBounds1080.visible,
        benchBoxFits720: panelBounds720Post.benchFits,
        benchBoxFits1080: panelBounds1080.benchFits,
        panelBounds720: panelBounds720Post,
        panelBounds1080,
        benchSamples: perfData.benchSamples,
        benchAvgFps: perfData.benchAvgFps ?? null,
        benchOnePctLowFps: perfData.benchOnePctLowFps ?? null,
        benchP95Ms: perfData.benchP95Ms ?? null,
        benchP99Ms: perfData.benchP99Ms ?? null,
        benchMaxFrameAllocs: perfData.benchMaxFrameAllocs,
        parsedPanelAvgFps: perfData.parsedPanelAvgFps,
        panelAvgFpsDelta,
        avgFps: perfData.benchAvgFps ?? null,
        low1PctFps: perfData.benchOnePctLowFps ?? null,
        p50Ms: perfData.snap?.p50Ms,
        p95Ms: perfData.benchP95Ms ?? null,
        p99Ms: perfData.benchP99Ms ?? null,
        avgSimMs: perfData.snap?.avgSimMs,
        avgRenderMs: perfData.snap?.avgRenderMs,
        v3MaxFrameAllocs: perfData.v3MaxFrameAllocs,
        mainGlError: perfData.snap?.mainGlError,
        benchText: perfData.benchText,
      };
      gates["SC3-VIS-009"] = {
        ...evaluatePerfGate(perfMetrics),
        ...perfMetrics,
      };

      await ctx.close();
    }

    // -----------------------------------------------------------------------
    // SC3-VIS-008: 12-Panel Visual Capture Bundle + Decoded Dimensions + Hashes + Exit Provenance
    // -----------------------------------------------------------------------
    const exitProv = getGitProvenanceStrict();
    const provEval = evaluateProvenance(entryProv, exitProv, {
      strictClean: opts.strictClean,
      hasCustomUrl: Boolean(opts.url),
    });

    const captureReport = {};
    let allCapturesOk = true;
    for (const [k, spec] of Object.entries(captures)) {
      const exists = fs.existsSync(spec.path);
      let bytes = 0;
      let sha256 = "";
      let width = 0;
      let height = 0;
      let dimsOk = false;
      if (exists) {
        const buf = fs.readFileSync(spec.path);
        bytes = buf.length;
        sha256 = sha256Buffer(buf);
        try {
          const decoded = decodePng(buf);
          width = decoded.width;
          height = decoded.height;
          dimsOk = width === spec.w && height === spec.h;
        } catch {
          dimsOk = false;
        }
      }
      const ok = Boolean(exists && bytes > 10000 && dimsOk);
      if (!ok) allCapturesOk = false;
      captureReport[k] = { path: spec.path, bytes, sha256, width, height, expected: [spec.w, spec.h], ok };
    }

    const fetchedAppEntry = Object.entries(servedModules).find(([p]) => /selunecraft_app_mbt\.mjs$/i.test(p));
    const fetchedExpectedAppModule = Boolean(fetchedAppEntry);
    const servedAppSha256 = fetchedAppEntry?.[1]?.sha256 ?? null;
    gates["SC3-VIS-008"] = {
      ok: Boolean(
        allCapturesOk &&
        provEval.ok &&
        fetchedExpectedAppModule &&
        allPageErrors.length === 0 &&
        allConsoleErrors.length === 0 &&
        allHttpErrors.length === 0 &&
        allRequestFailed.length === 0
      ),
      contactSheetDir: opts.contactSheet,
      provenance: provEval,
      fetchedExpectedAppModule,
      servedAppSha256,
      suiteSha256,
      servedModulesCount: Object.keys(servedModules).length,
      servedModules,
      captures: captureReport,
      pageErrors: allPageErrors,
      consoleErrors: allConsoleErrors,
      httpErrors: allHttpErrors,
      requestFailed: allRequestFailed,
    };

    const allGatesOk = Object.values(gates).every((g) => g.ok === true);
    const receipt = {
      ok: Boolean(provEval.ok && allGatesOk),
      strictClean: opts.strictClean,
      timestamp: new Date().toISOString(),
      playUrl,
      seed: 42,
      spawnPose,
      head_sha: exitProv.head_sha,
      tree_sha: exitProv.tree_sha,
      gitDirty: exitProv.gitDirty,
      entryProvenance: entryProv,
      exitProvenance: exitProv,
      suiteSha256,
      servedAppSha256,
      summary: Object.fromEntries(Object.entries(gates).map(([k, v]) => [k, v.ok])),
      failedGates: Object.entries(gates).filter(([, v]) => !v.ok).map(([k]) => k),
      gates,
    };

    if (opts.out) {
      fs.mkdirSync(path.dirname(opts.out), { recursive: true });
      fs.writeFileSync(opts.out, JSON.stringify(receipt, null, 2) + "\n", "utf8");
    }

    console.log(
      JSON.stringify(
        {
          ok: receipt.ok,
          head_sha: receipt.head_sha,
          tree_sha: receipt.tree_sha,
          gitDirty: receipt.gitDirty,
          suiteSha256: receipt.suiteSha256,
          summary: receipt.summary,
          failedGates: receipt.failedGates,
          out: opts.out,
          contactSheetDir: opts.contactSheet,
        },
        null,
        2
      )
    );
    if (!receipt.ok) process.exitCode = 1;
  } finally {
    await browser.close();
    if (serverHandle) serverHandle.server.close();
  }
}

if (process.argv[1] && path.resolve(process.argv[1]) === __filename) {
  main().catch((err) => {
    console.error(err);
    process.exit(1);
  });
}
