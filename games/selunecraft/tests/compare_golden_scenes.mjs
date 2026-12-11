#!/usr/bin/env node
/**
 * SeluneCraft Control C.1 / C.2 Golden Scene Before/After Visual Parity Harness
 *
 * Pure Node ESM (zero external image dependencies; pure-Node zlib PNG decoder,
 * encoder, resizer, and side-by-side before/after comparison sheet stitcher).
 *
 * Compares a same-seed/same-pose v3 candidate screenshot against the repo-pinned
 * approved v2 reference baseline (`games/selunecraft/tests/golden_scenes/baseline.json`
 * + `v2_ref_seed42_spawn.png`), verifying SHA-256 baseline integrity, color richness,
 * horizon coverage, 2D texture detail, and material diversity.
 *
 * Usage:
 *   node games/selunecraft/tests/compare_golden_scenes.mjs --verify-baseline
 *   node games/selunecraft/tests/compare_golden_scenes.mjs \
 *     --candidate <path/to/v3_spawn.png> \
 *     [--candidate-receipt <path/to/visual-qa-receipt.json>] \
 *     [--candidate-seed <int>] \
 *     [--candidate-x <num> --candidate-y <num> --candidate-z <num> --candidate-yaw <num> --candidate-pitch <num>] \
 *     [--pose-mode strict|documented-v3-spawn] \
 *     [--baseline <path/to/baseline.json>] \
 *     [--out <path/to/parity-receipt.json>] \
 *     [--diff-sheet <path/to/before-after.png>]
 */

import fs from "node:fs";
import path from "node:path";
import zlib from "node:zlib";
import crypto from "node:crypto";
import { fileURLToPath } from "node:url";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const REPO_ROOT = path.resolve(__dirname, "../../..");
const DEFAULT_BASELINE_PATH = path.join(__dirname, "golden_scenes", "baseline.json");

function sha256Buffer(buf) {
  return crypto.createHash("sha256").update(buf).digest("hex");
}

function sha256File(filePath) {
  return sha256Buffer(fs.readFileSync(filePath));
}

function parseFiniteNumber(flag, raw) {
  if (raw === undefined || raw === null || String(raw).trim() === "") {
    throw new Error(`Missing numeric value for ${flag}`);
  }
  const n = Number(raw);
  if (!Number.isFinite(n)) {
    throw new Error(`Invalid numeric value for ${flag}: ${raw}`);
  }
  return n;
}

function parseArgs(argv) {
  const opts = {
    candidate: null,
    candidateReceipt: null,
    candidateSeed: null,
    candidatePose: { x: null, y: null, z: null, yaw: null, pitch: null },
    poseMode: "strict",
    baseline: DEFAULT_BASELINE_PATH,
    out: null,
    diffSheet: null,
    verifyBaseline: false,
    writeBaseline: false,
  };
  for (let i = 2; i < argv.length; i++) {
    const a = argv[i];
    if (a === "--candidate") {
      if (!argv[i + 1] || argv[i + 1].startsWith("-")) throw new Error("Missing value for --candidate");
      opts.candidate = path.resolve(argv[++i]);
    } else if (a === "--candidate-receipt") {
      if (!argv[i + 1] || argv[i + 1].startsWith("-")) throw new Error("Missing value for --candidate-receipt");
      opts.candidateReceipt = path.resolve(argv[++i]);
    } else if (a === "--candidate-seed") {
      opts.candidateSeed = parseFiniteNumber(a, argv[++i]);
    } else if (a === "--candidate-x") {
      opts.candidatePose.x = parseFiniteNumber(a, argv[++i]);
    } else if (a === "--candidate-y") {
      opts.candidatePose.y = parseFiniteNumber(a, argv[++i]);
    } else if (a === "--candidate-z") {
      opts.candidatePose.z = parseFiniteNumber(a, argv[++i]);
    } else if (a === "--candidate-yaw") {
      opts.candidatePose.yaw = parseFiniteNumber(a, argv[++i]);
    } else if (a === "--candidate-pitch") {
      opts.candidatePose.pitch = parseFiniteNumber(a, argv[++i]);
    } else if (a === "--pose-mode") {
      const m = argv[++i];
      if (m !== "strict" && m !== "documented-v3-spawn") {
        throw new Error(`Invalid --pose-mode: ${m} (expected strict or documented-v3-spawn)`);
      }
      opts.poseMode = m;
    } else if (a === "--baseline") {
      if (!argv[i + 1] || argv[i + 1].startsWith("-")) throw new Error("Missing value for --baseline");
      opts.baseline = path.resolve(argv[++i]);
    } else if (a === "--out") {
      if (!argv[i + 1] || argv[i + 1].startsWith("-")) throw new Error("Missing value for --out");
      opts.out = path.resolve(argv[++i]);
    } else if (a === "--diff-sheet") {
      if (!argv[i + 1] || argv[i + 1].startsWith("-")) throw new Error("Missing value for --diff-sheet");
      opts.diffSheet = path.resolve(argv[++i]);
    } else if (a === "--verify-baseline") {
      opts.verifyBaseline = true;
    } else if (a === "--write-baseline") {
      opts.writeBaseline = true;
    } else if (a === "--help" || a === "-h") {
      console.log(
        "Usage: node compare_golden_scenes.mjs (--verify-baseline | --candidate <png>) [--candidate-receipt <visual-qa-receipt.json>] [--candidate-seed N] [--candidate-x N --candidate-y N --candidate-z N --candidate-yaw N --candidate-pitch N] [--pose-mode strict|documented-v3-spawn] [--baseline <json>] [--out <receipt.json>] [--diff-sheet <png>]"
      );
      process.exit(0);
    } else {
      throw new Error(`Unknown CLI flag: ${a}`);
    }
  }
  if (!opts.verifyBaseline && !opts.writeBaseline && !opts.candidate) {
    throw new Error("Specify either --verify-baseline or --candidate <path/to/v3.png>");
  }
  return opts;
}

function normalizeAngleRad(a) {
  let v = a;
  while (v > Math.PI) v -= Math.PI * 2;
  while (v < -Math.PI) v += Math.PI * 2;
  return v;
}

function extractCandidateTelemetryFromReceipt(receipt) {
  const out = {
    seed: null,
    pose: { x: null, y: null, z: null, yaw: null, pitch: null },
    spawnSha256: null,
    spawnPath: null,
    headSha: typeof receipt?.head_sha === "string" ? receipt.head_sha : null,
    treeSha: typeof receipt?.tree_sha === "string" ? receipt.tree_sha : null,
  };
  const topSeed = receipt?.seed ?? receipt?.worldSeed ?? receipt?.spawnPose?.seed ?? receipt?.candidatePose?.seed;
  if (typeof topSeed === "number" && Number.isFinite(topSeed)) {
    out.seed = topSeed;
  }
  const srcPose =
    receipt?.spawnPose ??
    receipt?.candidatePose ??
    receipt?.gates?.["SC3-VIS-002"]?.spawnPose ??
    receipt?.gates?.["SC3-VIS-008"]?.spawnPose ??
    null;
  if (srcPose && typeof srcPose === "object") {
    for (const k of ["x", "y", "z", "yaw", "pitch"]) {
      if (typeof srcPose[k] === "number" && Number.isFinite(srcPose[k])) {
        out.pose[k] = srcPose[k];
      }
    }
  }
  const yaw0 = Array.isArray(receipt?.gates?.["SC3-VIS-002"]?.yawChecks)
    ? receipt.gates["SC3-VIS-002"].yawChecks.find((y) => y && Number(y.deg) === 0)
    : null;
  if (yaw0) {
    if (out.pose.yaw === null && typeof yaw0.actualYaw === "number" && Number.isFinite(yaw0.actualYaw)) {
      out.pose.yaw = yaw0.actualYaw;
    }
    if (out.pose.pitch === null && typeof yaw0.actualPitch === "number" && Number.isFinite(yaw0.actualPitch)) {
      out.pose.pitch = yaw0.actualPitch;
    }
    if (out.pose.x === null && typeof yaw0.x === "number" && Number.isFinite(yaw0.x)) out.pose.x = yaw0.x;
    if (out.pose.y === null && typeof yaw0.y === "number" && Number.isFinite(yaw0.y)) out.pose.y = yaw0.y;
    if (out.pose.z === null && typeof yaw0.z === "number" && Number.isFinite(yaw0.z)) out.pose.z = yaw0.z;
  }
  const spawnCap =
    receipt?.gates?.["SC3-VIS-008"]?.captures?.spawn0 ??
    receipt?.gates?.["SC3-VIS-008"]?.captures?.["spawn-0deg.png"] ??
    null;
  if (spawnCap && typeof spawnCap === "object") {
    if (typeof spawnCap.sha256 === "string" && /^[0-9a-f]{64}$/i.test(spawnCap.sha256)) {
      out.spawnSha256 = spawnCap.sha256.toLowerCase();
    }
    if (typeof spawnCap.path === "string") {
      out.spawnPath = spawnCap.path;
    }
  }
  return out;
}

// ---------- Pure-Node PNG Codec ----------

function paethPredictor(a, b, c) {
  const p = a + b - c;
  const pa = Math.abs(p - a);
  const pb = Math.abs(p - b);
  const pc = Math.abs(p - c);
  if (pa <= pb && pa <= pc) return a;
  if (pb <= pc) return b;
  return c;
}

function decodePng(buf) {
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

const CRC_TABLE = (() => {
  const t = new Uint32Array(256);
  for (let n = 0; n < 256; n++) {
    let c = n;
    for (let k = 0; k < 8; k++) c = (c & 1) ? (0xedb88320 ^ (c >>> 1)) : (c >>> 1);
    t[n] = c >>> 0;
  }
  return t;
})();

function crc32(buf) {
  let c = 0xffffffff;
  for (let i = 0; i < buf.length; i++) c = CRC_TABLE[(c ^ buf[i]) & 0xff] ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
}

function pngChunk(type, data) {
  const typeBuf = Buffer.from(type, "ascii");
  const lenBuf = Buffer.alloc(4);
  lenBuf.writeUInt32BE(data.length, 0);
  const crcBuf = Buffer.alloc(4);
  crcBuf.writeUInt32BE(crc32(Buffer.concat([typeBuf, data])), 0);
  return Buffer.concat([lenBuf, typeBuf, data, crcBuf]);
}

function encodePng(img) {
  const { width, height, data } = img;
  const sig = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]);
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(width, 0);
  ihdr.writeUInt32BE(height, 4);
  ihdr[8] = 8;
  ihdr[9] = 6;
  const stride = width * 4;
  const raw = Buffer.alloc(height * (stride + 1));
  for (let y = 0; y < height; y++) {
    const outOff = y * (stride + 1);
    raw[outOff] = 0;
    const inOff = y * stride;
    raw.set(data.subarray(inOff, inOff + stride), outOff + 1);
  }
  const compressed = zlib.deflateSync(raw, { level: 6 });
  return Buffer.concat([
    sig,
    pngChunk("IHDR", ihdr),
    pngChunk("IDAT", compressed),
    pngChunk("IEND", Buffer.alloc(0)),
  ]);
}

function resizeImg(img, dstW, dstH) {
  const out = new Uint8Array(dstW * dstH * 4);
  for (let dy = 0; dy < dstH; dy++) {
    const y0 = Math.min(img.height - 1, Math.floor((dy * img.height) / dstH));
    const y1 = Math.max(y0 + 1, Math.min(img.height, Math.ceil(((dy + 1) * img.height) / dstH)));
    for (let dx = 0; dx < dstW; dx++) {
      const x0 = Math.min(img.width - 1, Math.floor((dx * img.width) / dstW));
      const x1 = Math.max(x0 + 1, Math.min(img.width, Math.ceil(((dx + 1) * img.width) / dstW)));
      let r = 0, g = 0, b = 0, cnt = 0;
      for (let yy = y0; yy < y1; yy++) {
        for (let xx = x0; xx < x1; xx++) {
          const i = (yy * img.width + xx) * 4;
          r += img.data[i];
          g += img.data[i + 1];
          b += img.data[i + 2];
          cnt++;
        }
      }
      const di = (dy * dstW + dx) * 4;
      out[di] = Math.round(r / cnt);
      out[di + 1] = Math.round(g / cnt);
      out[di + 2] = Math.round(b / cnt);
      out[di + 3] = 255;
    }
  }
  return { width: dstW, height: dstH, data: out };
}

const FONT_5X7 = {
  " ": [0, 0, 0, 0, 0, 0, 0],
  "-": [0, 0, 0, 31, 0, 0, 0],
  "/": [1, 2, 4, 4, 8, 16, 0],
  ":": [0, 4, 0, 0, 4, 0, 0],
  "(": [2, 4, 8, 8, 8, 4, 2],
  ")": [8, 4, 2, 2, 2, 4, 8],
  "0": [14, 17, 19, 21, 25, 17, 14],
  "1": [4, 12, 4, 4, 4, 4, 14],
  "2": [14, 17, 1, 2, 4, 8, 31],
  "3": [30, 1, 1, 14, 1, 1, 30],
  "4": [2, 6, 10, 18, 31, 2, 2],
  "5": [31, 16, 30, 1, 1, 17, 14],
  "6": [14, 16, 30, 17, 17, 17, 14],
  "7": [31, 1, 2, 4, 8, 8, 8],
  "8": [14, 17, 17, 14, 17, 17, 14],
  "9": [14, 17, 17, 15, 1, 2, 12],
  "A": [14, 17, 17, 31, 17, 17, 17],
  "B": [30, 17, 17, 30, 17, 17, 30],
  "C": [14, 17, 16, 16, 16, 17, 14],
  "D": [30, 17, 17, 17, 17, 17, 30],
  "E": [31, 16, 16, 30, 16, 16, 31],
  "F": [31, 16, 16, 30, 16, 16, 16],
  "G": [14, 17, 16, 23, 17, 17, 14],
  "H": [17, 17, 17, 31, 17, 17, 17],
  "I": [14, 4, 4, 4, 4, 4, 14],
  "L": [16, 16, 16, 16, 16, 16, 31],
  "M": [17, 27, 21, 17, 17, 17, 17],
  "N": [17, 25, 21, 19, 17, 17, 17],
  "O": [14, 17, 17, 17, 17, 17, 14],
  "P": [30, 17, 17, 30, 16, 16, 16],
  "R": [30, 17, 17, 30, 20, 18, 17],
  "S": [15, 16, 16, 14, 1, 1, 30],
  "T": [31, 4, 4, 4, 4, 4, 4],
  "U": [17, 17, 17, 17, 17, 17, 14],
  "V": [17, 17, 17, 17, 17, 10, 4],
  "W": [17, 17, 17, 17, 21, 27, 17],
};

function drawText(canvas, text, x0, y0, r, g, b, scale = 2) {
  const up = String(text || "").toUpperCase();
  let cx = x0;
  for (let i = 0; i < up.length; i++) {
    const glyph = FONT_5X7[up[i]] || FONT_5X7[" "];
    for (let row = 0; row < 7; row++) {
      const bits = glyph[row];
      for (let col = 0; col < 5; col++) {
        if ((bits >> (4 - col)) & 1) {
          for (let sy = 0; sy < scale; sy++) {
            for (let sx = 0; sx < scale; sx++) {
              const px = cx + col * scale + sx;
              const py = y0 + row * scale + sy;
              if (px >= 0 && px < canvas.width && py >= 0 && py < canvas.height) {
                const idx = (py * canvas.width + px) * 4;
                canvas.data[idx] = r;
                canvas.data[idx + 1] = g;
                canvas.data[idx + 2] = b;
                canvas.data[idx + 3] = 255;
              }
            }
          }
        }
      }
    }
    cx += 6 * scale;
  }
}

function stitchBeforeAfter(refImg, candImg, passed) {
  const panelW = 640;
  const panelH = 360;
  const headerH = 32;
  const pad = 8;
  const totalW = panelW * 2 + pad * 3;
  const totalH = panelH + headerH + pad * 2;
  const data = new Uint8Array(totalW * totalH * 4);
  for (let i = 0; i < data.length; i += 4) {
    data[i] = 16;
    data[i + 1] = 20;
    data[i + 2] = 28;
    data[i + 3] = 255;
  }
  const sheet = { width: totalW, height: totalH, data };
  const panels = [
    { label: "BEFORE: V2 REFERENCE (SEED 42)", img: resizeImg(refImg, panelW, panelH), ok: true },
    { label: passed ? "AFTER: V3 CANDIDATE (PASS)" : "AFTER: V3 CANDIDATE (FAIL)", img: resizeImg(candImg, panelW, panelH), ok: passed },
  ];
  for (let p = 0; p < 2; p++) {
    const ox = pad + p * (panelW + pad);
    const oy = pad;
    const hr = panels[p].ok ? 20 : 128;
    const hg = panels[p].ok ? 56 : 24;
    const hb = panels[p].ok ? 40 : 28;
    for (let y = oy; y < oy + headerH; y++) {
      for (let x = ox; x < ox + panelW; x++) {
        const i = (y * totalW + x) * 4;
        data[i] = hr;
        data[i + 1] = hg;
        data[i + 2] = hb;
        data[i + 3] = 255;
      }
    }
    drawText(sheet, panels[p].label, ox + 10, oy + 9, 240, 246, 255, 2);
    for (let y = 0; y < panelH; y++) {
      const dstRow = ((oy + headerH + y) * totalW + ox) * 4;
      const srcRow = (y * panelW) * 4;
      data.set(panels[p].img.data.subarray(srcRow, srcRow + panelW * 4), dstRow);
    }
  }
  return sheet;
}

// ---------- Scene Visual Metrics ----------

function pixelLuma(img, x, y) {
  const i = (y * img.width + x) * 4;
  return 0.299 * img.data[i] + 0.587 * img.data[i + 1] + 0.114 * img.data[i + 2];
}

function isSkyBlue(r, g, b) {
  return b > 165 && b > r + 30 && b > g + 6;
}

function isMagentaError(r, g, b) {
  return r > 230 && g < 35 && b > 230;
}

function isHudMasked(x, y, w, h) {
  // Exclude standard HUD overlays (top-left telemetry, top-right controls, bottom hotbar)
  if (x < w * 0.24 && y < h * 0.36) return true;
  if (x > w * 0.54 && y < h * 0.19) return true;
  if (y > h * 0.84) return true;
  return false;
}

function computeSceneMetrics(img) {
  const { width: w, height: h, data } = img;
  const colors4 = new Set();
  const colors5 = new Set();

  let worldPx = 0;
  let chromaRichPx = 0;
  let magentaPx = 0;
  let greens = 0;
  let browns = 0;
  let lightsMarbleStone = 0;
  let waterOrEmissive = 0;
  let lumaSum = 0;
  let lumaSqSum = 0;

  // 1. Color richness, luminance spread, and material palette across non-HUD world viewport
  for (let y = Math.floor(h * 0.08); y < Math.floor(h * 0.84); y += 2) {
    for (let x = Math.floor(w * 0.02); x < Math.floor(w * 0.98); x += 2) {
      if (isHudMasked(x, y, w, h)) continue;
      const idx = (y * w + x) * 4;
      const r = data[idx];
      const g = data[idx + 1];
      const b = data[idx + 2];
      if (isMagentaError(r, g, b)) magentaPx++;
      if (y < h * 0.54 && isSkyBlue(r, g, b)) continue;

      worldPx++;
      const luma = 0.299 * r + 0.587 * g + 0.114 * b;
      lumaSum += luma;
      lumaSqSum += luma * luma;

      const q4 = ((r >> 4) << 8) | ((g >> 4) << 4) | (b >> 4);
      const q5 = ((r >> 3) << 10) | ((g >> 3) << 5) | (b >> 3);
      colors4.add(q4);
      colors5.add(q5);

      const maxC = Math.max(r, g, b);
      const minC = Math.min(r, g, b);
      if (maxC - minC >= 32) chromaRichPx++;

      if (g > r + 10 && g > b + 12 && g > 45) {
        greens++;
      } else if (r > b + 15 && r >= g && g > b + 6 && r > 45 && r < 210) {
        browns++;
      } else if (
        r > 130 && g > 130 && b > 125 &&
        Math.abs(r - g) < 35 && Math.abs(g - b) < 42 &&
        !isSkyBlue(r, g, b)
      ) {
        lightsMarbleStone++;
      } else if (
        (b > r + 18 && g > r + 4 && b > 90 && !isSkyBlue(r, g, b)) ||
        (r > 190 && g > 160 && b < 180) ||
        (b > 175 && g > 170 && r < 155)
      ) {
        waterOrEmissive++;
      }
    }
  }

  // 2. Horizon coverage (lower horizon sky-void ratio)
  let horizonTotal = 0;
  let horizonSky = 0;
  for (let y = Math.floor(h * 0.52); y < Math.floor(h * 0.84); y += 2) {
    for (let x = Math.floor(w * 0.05); x < Math.floor(w * 0.95); x += 2) {
      if (x >= w * 0.60 && y >= h * 0.58) continue;
      const idx = (y * w + x) * 4;
      horizonTotal++;
      if (isSkyBlue(data[idx], data[idx + 1], data[idx + 2])) horizonSky++;
    }
  }

  // 3. 2D texture detail (both horizontal & vertical micro-gradients on interior ground/world band)
  let texChecked = 0;
  let microTexHits = 0;
  let minAxisGradSum = 0;
  for (let y = Math.floor(h * 0.36); y < Math.floor(h * 0.82) - 2; y += 2) {
    for (let x = Math.floor(w * 0.08); x < Math.floor(w * 0.92) - 2; x += 2) {
      if (isHudMasked(x, y, w, h)) continue;
      const idx = (y * w + x) * 4;
      if (isSkyBlue(data[idx], data[idx + 1], data[idx + 2])) continue;
      const l0 = pixelLuma(img, x, y);
      const gx = Math.abs(l0 - pixelLuma(img, x + 2, y));
      const gy = Math.abs(l0 - pixelLuma(img, x, y + 2));
      const minG = Math.min(gx, gy);
      const sumG = gx + gy;
      texChecked++;
      minAxisGradSum += minG;
      if (sumG >= 4.0 && sumG <= 55.0) microTexHits++;
    }
  }

  const meanLuma = worldPx > 0 ? lumaSum / worldPx : 0;
  const variance = worldPx > 0 ? Math.max(0, lumaSqSum / worldPx - meanLuma * meanLuma) : 0;
  const lumaStdDev = Math.sqrt(variance);
  const nonGrassDirt = Math.max(0, worldPx - greens - browns);

  return {
    width: w,
    height: h,
    worldPx,
    distinctQuantizedColors4bit: colors4.size,
    distinctQuantizedColors5bit: colors5.size,
    chromaRichRatio: worldPx > 0 ? Number((chromaRichPx / worldPx).toFixed(4)) : 0,
    lowerHorizonSkyRatio: horizonTotal > 0 ? Number((horizonSky / horizonTotal).toFixed(4)) : 1,
    interiorMeanMinAxisGrad: texChecked > 0 ? Number((minAxisGradSum / texChecked).toFixed(3)) : 0,
    interiorMicroTexRatio: texChecked > 0 ? Number((microTexHits / texChecked).toFixed(4)) : 0,
    meanLuma: Number(meanLuma.toFixed(2)),
    lumaStdDev: Number(lumaStdDev.toFixed(2)),
    magentaErrorPixels: magentaPx,
    materialPalette: {
      greensRatio: worldPx > 0 ? Number((greens / worldPx).toFixed(4)) : 0,
      brownsRatio: worldPx > 0 ? Number((browns / worldPx).toFixed(4)) : 0,
      lightsMarbleStoneRatio: worldPx > 0 ? Number((lightsMarbleStone / worldPx).toFixed(4)) : 0,
      waterOrEmissiveRatio: worldPx > 0 ? Number((waterOrEmissive / worldPx).toFixed(4)) : 0,
      nonGrassDirtRatio: worldPx > 0 ? Number((nonGrassDirt / worldPx).toFixed(4)) : 0,
    },
  };
}

function buildBaselineObject(refRelPath, refAbsPath) {
  const buf = fs.readFileSync(refAbsPath);
  const img = decodePng(buf);
  const metrics = computeSceneMetrics(img);
  return {
    schemaVersion: 1,
    control: "C.1/C.2",
    description: "Approved SeluneCraft v2 reference spawn baseline (seed 42) for v3 visual parity checks.",
    seed: 42,
    pose: { x: 56.5, y: 18.0, z: 56.5, yaw: 0.0, pitch: -0.25 },
    reference: {
      repoRelativePath: refRelPath,
      bytes: buf.length,
      width: img.width,
      height: img.height,
      sha256: sha256Buffer(buf),
      metrics,
    },
    thresholds: {
      minDistinctQuantizedColors4bit: 45,
      minColorRichnessRatioVsRef: 0.35,
      maxLowerHorizonSkyRatio: 0.12,
      minInteriorMinAxisGrad: 1.8,
      minInteriorMicroTexRatio: 0.12,
      minNonGrassDirtRatio: 0.04,
      minLumaStdDev: 28.0,
      maxMagentaErrorPixels: 0,
    },
  };
}

function main() {
  let opts;
  try {
    opts = parseArgs(process.argv);
  } catch (err) {
    console.error(`[compare_golden_scenes] CLI error: ${err.message}`);
    process.exit(2);
  }

  if (opts.writeBaseline) {
    const refRel = "games/selunecraft/tests/golden_scenes/v2_ref_seed42_spawn.png";
    const refAbs = path.join(REPO_ROOT, refRel);
    const baseline = buildBaselineObject(refRel, refAbs);
    fs.mkdirSync(path.dirname(opts.baseline), { recursive: true });
    fs.writeFileSync(opts.baseline, JSON.stringify(baseline, null, 2) + "\n");
    console.log(JSON.stringify({ ok: true, wrote: opts.baseline, sha256: baseline.reference.sha256, metrics: baseline.reference.metrics }, null, 2));
    process.exit(0);
  }

  if (!fs.existsSync(opts.baseline)) {
    console.error(`[compare_golden_scenes] Missing baseline file: ${opts.baseline}`);
    process.exit(1);
  }

  const baselineBuf = fs.readFileSync(opts.baseline);
  const baselineSha256 = sha256Buffer(baselineBuf);
  const baseline = JSON.parse(baselineBuf.toString("utf8"));

  const refAbs = path.resolve(REPO_ROOT, baseline.reference.repoRelativePath);
  if (!fs.existsSync(refAbs)) {
    console.error(`[compare_golden_scenes] Missing pinned reference PNG: ${refAbs}`);
    process.exit(1);
  }

  const refBuf = fs.readFileSync(refAbs);
  const refActualSha256 = sha256Buffer(refBuf);
  const refShaMatches = refActualSha256 === baseline.reference.sha256;
  const refImg = decodePng(refBuf);
  const refRecomputed = computeSceneMetrics(refImg);
  const refMetricsMatch =
    JSON.stringify(refRecomputed) === JSON.stringify(baseline.reference.metrics);

  if (opts.verifyBaseline) {
    const ok = refShaMatches && refMetricsMatch;
    const outObj = {
      ok,
      mode: "verify-baseline",
      baselineSha256,
      referencePath: baseline.reference.repoRelativePath,
      referenceSha256: refActualSha256,
      refShaMatches,
      refMetricsMatch,
      referenceMetrics: refRecomputed,
    };
    if (opts.out) {
      fs.mkdirSync(path.dirname(opts.out), { recursive: true });
      fs.writeFileSync(opts.out, JSON.stringify(outObj, null, 2) + "\n");
    }
    console.log(JSON.stringify(outObj, null, 2));
    process.exit(ok ? 0 : 1);
  }

  if (!fs.existsSync(opts.candidate)) {
    console.error(`[compare_golden_scenes] Candidate PNG not found: ${opts.candidate}`);
    process.exit(1);
  }

  const candBuf = fs.readFileSync(opts.candidate);
  const candSha256 = sha256Buffer(candBuf);
  const candImg = decodePng(candBuf);
  const candMetrics = computeSceneMetrics(candImg);
  const t = baseline.thresholds;
  const refM = baseline.reference.metrics;

  // Candidate seed, pose, and receipt binding (NEVER copy seed/pose from baseline!)
  let candReceiptSha256 = null;
  let receiptInfo = null;
  if (opts.candidateReceipt) {
    if (!fs.existsSync(opts.candidateReceipt)) {
      console.error(`[compare_golden_scenes] Candidate receipt not found: ${opts.candidateReceipt}`);
      process.exit(1);
    }
    const rBuf = fs.readFileSync(opts.candidateReceipt);
    candReceiptSha256 = sha256Buffer(rBuf);
    const rJson = JSON.parse(rBuf.toString("utf8"));
    receiptInfo = extractCandidateTelemetryFromReceipt(rJson);
  }

  const candidateSeed =
    opts.candidateSeed !== null ? opts.candidateSeed : (receiptInfo ? receiptInfo.seed : null);
  const candidatePose = {
    x: opts.candidatePose.x !== null ? opts.candidatePose.x : (receiptInfo ? receiptInfo.pose.x : null),
    y: opts.candidatePose.y !== null ? opts.candidatePose.y : (receiptInfo ? receiptInfo.pose.y : null),
    z: opts.candidatePose.z !== null ? opts.candidatePose.z : (receiptInfo ? receiptInfo.pose.z : null),
    yaw: opts.candidatePose.yaw !== null ? opts.candidatePose.yaw : (receiptInfo ? receiptInfo.pose.yaw : null),
    pitch: opts.candidatePose.pitch !== null ? opts.candidatePose.pitch : (receiptInfo ? receiptInfo.pose.pitch : null),
  };

  const refPose = baseline.pose || { x: null, y: null, z: null, yaw: null, pitch: null };
  const candidateSeedPresentOk = typeof candidateSeed === "number" && Number.isFinite(candidateSeed);
  const candidatePosePresentOk = ["x", "y", "z", "yaw", "pitch"].every(
    (k) => typeof candidatePose[k] === "number" && Number.isFinite(candidatePose[k])
  );
  const seedMatchesOk = candidateSeedPresentOk && candidateSeed === baseline.seed;

  const poseDelta = candidatePosePresentOk
    ? {
        dx: Number((candidatePose.x - refPose.x).toFixed(4)),
        dy: Number((candidatePose.y - refPose.y).toFixed(4)),
        dz: Number((candidatePose.z - refPose.z).toFixed(4)),
        dyaw: Number(Math.abs(normalizeAngleRad(candidatePose.yaw - refPose.yaw)).toFixed(4)),
        dpitch: Number(Math.abs(candidatePose.pitch - refPose.pitch).toFixed(4)),
      }
    : null;

  // In strict mode, enforce exact pose parity within small tolerances.
  // In documented-v3-spawn mode, still enforce seed + horizontal (x,z) + yaw parity while explicitly
  // recording the documented v2 (y=18, pitch=-0.25) vs v3 terrain spawn elevation/pitch delta.
  const poseTolerances =
    opts.poseMode === "documented-v3-spawn"
      ? { maxAbsDx: 1.0, maxAbsDy: 10.0, maxAbsDz: 1.0, maxAbsDyaw: 0.08, maxAbsDpitch: 0.35 }
      : { maxAbsDx: 1.0, maxAbsDy: 1.5, maxAbsDz: 1.0, maxAbsDyaw: 0.08, maxAbsDpitch: 0.08 };

  const poseMatchesOk = Boolean(
    candidatePosePresentOk &&
      poseDelta &&
      Math.abs(poseDelta.dx) <= poseTolerances.maxAbsDx &&
      Math.abs(poseDelta.dy) <= poseTolerances.maxAbsDy &&
      Math.abs(poseDelta.dz) <= poseTolerances.maxAbsDz &&
      poseDelta.dyaw <= poseTolerances.maxAbsDyaw &&
      poseDelta.dpitch <= poseTolerances.maxAbsDpitch
  );

  const candidateReceiptShaMatchesOk = receiptInfo
    ? Boolean(receiptInfo.spawnSha256 && receiptInfo.spawnSha256 === candSha256)
    : true;

  const colorRichnessRatioVsRef =
    refM.distinctQuantizedColors4bit > 0
      ? Number((candMetrics.distinctQuantizedColors4bit / refM.distinctQuantizedColors4bit).toFixed(4))
      : 0;

  const checks = {
    refShaMatches,
    refMetricsMatch,
    candidateSeedPresentOk,
    candidatePosePresentOk,
    seedMatchesOk,
    poseMatchesOk,
    candidateReceiptShaMatchesOk,
    colorRichnessMinOk: candMetrics.distinctQuantizedColors4bit >= t.minDistinctQuantizedColors4bit,
    colorRichnessRatioOk: colorRichnessRatioVsRef >= t.minColorRichnessRatioVsRef,
    horizonCoverageOk: candMetrics.lowerHorizonSkyRatio <= t.maxLowerHorizonSkyRatio,
    textureMinAxisGradOk: candMetrics.interiorMeanMinAxisGrad >= t.minInteriorMinAxisGrad,
    textureMicroRatioOk: candMetrics.interiorMicroTexRatio >= t.minInteriorMicroTexRatio,
    materialDiversityOk: candMetrics.materialPalette.nonGrassDirtRatio >= t.minNonGrassDirtRatio,
    lumaSpreadOk: candMetrics.lumaStdDev >= t.minLumaStdDev,
    zeroMagentaOk: candMetrics.magentaErrorPixels <= t.maxMagentaErrorPixels,
  };

  const ok = Object.values(checks).every(Boolean);

  let diffSheetSha256 = null;
  if (opts.diffSheet) {
    fs.mkdirSync(path.dirname(opts.diffSheet), { recursive: true });
    const sheet = stitchBeforeAfter(refImg, candImg, ok);
    const png = encodePng(sheet);
    fs.writeFileSync(opts.diffSheet, png);
    diffSheetSha256 = sha256Buffer(png);
  }

  const report = {
    ok,
    mode: "compare",
    control: "C.1/C.2",
    poseMode: opts.poseMode,
    poseTolerances,
    poseDelta,
    baselinePath: path.relative(REPO_ROOT, opts.baseline),
    baselineSha256,
    reference: {
      seed: baseline.seed,
      pose: refPose,
      path: baseline.reference.repoRelativePath,
      sha256: refActualSha256,
      metrics: refM,
    },
    candidate: {
      seed: candidateSeed,
      pose: candidatePose,
      path: opts.candidate,
      sha256: candSha256,
      receiptPath: opts.candidateReceipt,
      receiptSha256: candReceiptSha256,
      receiptSpawnSha256: receiptInfo ? receiptInfo.spawnSha256 : null,
      receiptHeadSha: receiptInfo ? receiptInfo.headSha : null,
      receiptTreeSha: receiptInfo ? receiptInfo.treeSha : null,
      metrics: candMetrics,
    },
    ratios: {
      colorRichnessRatioVsRef,
      textureGradRatioVsRef:
        refM.interiorMeanMinAxisGrad > 0
          ? Number((candMetrics.interiorMeanMinAxisGrad / refM.interiorMeanMinAxisGrad).toFixed(4))
          : 0,
      lumaStdDevRatioVsRef:
        refM.lumaStdDev > 0
          ? Number((candMetrics.lumaStdDev / refM.lumaStdDev).toFixed(4))
          : 0,
    },
    thresholds: t,
    checks,
    diffSheetPath: opts.diffSheet,
    diffSheetSha256,
  };

  if (opts.out) {
    fs.mkdirSync(path.dirname(opts.out), { recursive: true });
    fs.writeFileSync(opts.out, JSON.stringify(report, null, 2) + "\n");
  }
  console.log(JSON.stringify(report, null, 2));
  process.exit(ok ? 0 : 1);
}

main();
