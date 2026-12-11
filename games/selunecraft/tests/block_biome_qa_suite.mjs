#!/usr/bin/env node
/**
 * SeluneCraft v3 Exhaustive Every-Block (1..31) & Every-Biome (0..4) Live Visual QA Suite
 *
 * Pure Node ESM + Playwright headless WebGL2 gate (zero external image dependencies;
 * pure-Node zlib PNG decoder, encoder, resizer, and contact-sheet stitcher).
 *
 * Usage:
 *   node games/selunecraft/tests/block_biome_qa_suite.mjs [options]
 *     --strict-clean              Fail if git working tree is dirty at entry/exit or mutates; forbids --url
 *     --out <dir>                 Output directory for receipt JSON, contact sheets, and biome PNGs
 *     --url <http://.../index.html>  Use an already-running server (disallowed with --strict-clean)
 *     --help, -h                  Show usage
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

// Exact 31 non-air blocks (1..31) matching games/selunecraft/src/world/blocks.mbt
const BLOCKS_ALL_31 = [
  { id: 1, name: "Grass", label: "01 GRASS", pass: "opaque", emissive: false },
  { id: 2, name: "Dirt", label: "02 DIRT", pass: "opaque", emissive: false },
  { id: 3, name: "Stone", label: "03 STONE", pass: "opaque", emissive: false },
  { id: 4, name: "Sand", label: "04 SAND", pass: "opaque", emissive: false },
  { id: 5, name: "Water", label: "05 WATER", pass: "translucent", emissive: false },
  { id: 6, name: "Wood", label: "06 WOOD", pass: "opaque", emissive: false },
  { id: 7, name: "Leaves", label: "07 LEAVES", pass: "cutout", emissive: false },
  { id: 8, name: "Marble", label: "08 MARBLE", pass: "opaque", emissive: false },
  { id: 9, name: "Glass", label: "09 GLASS", pass: "translucent", emissive: false },
  { id: 10, name: "Lantern", label: "10 LANTERN", pass: "opaque", emissive: true },
  { id: 11, name: "Tears Crystal", label: "11 CRYSTAL", pass: "opaque", emissive: true },
  { id: 12, name: "Bedrock", label: "12 BEDROCK", pass: "opaque", emissive: false },
  { id: 13, name: "Cobblestone", label: "13 COBBLE", pass: "opaque", emissive: false },
  { id: 14, name: "Moonwood Planks", label: "14 PLANKS", pass: "opaque", emissive: false },
  { id: 15, name: "Coal Ore", label: "15 COAL ORE", pass: "opaque", emissive: false },
  { id: 16, name: "Iron Ore", label: "16 IRON ORE", pass: "opaque", emissive: false },
  { id: 17, name: "Moonsteel Ore", label: "17 MOON ORE", pass: "opaque", emissive: true },
  { id: 18, name: "Moonstone Crafting Table", label: "18 CRAFTING", pass: "opaque", emissive: false },
  { id: 19, name: "Silverfire Furnace", label: "19 FURNACE", pass: "opaque", emissive: false },
  { id: 20, name: "Moonstone Chest", label: "20 CHEST", pass: "opaque", emissive: false },
  { id: 21, name: "Torch", label: "21 TORCH", pass: "cross_quad", emissive: true },
  { id: 22, name: "Moonwood Door", label: "22 DOOR", pass: "cutout", emissive: false },
  { id: 23, name: "Snow", label: "23 SNOW", pass: "opaque", emissive: false },
  { id: 24, name: "Silverpine Log", label: "24 PINE LOG", pass: "opaque", emissive: false },
  { id: 25, name: "Silverpine Leaves", label: "25 PINE LV", pass: "cutout", emissive: false },
  { id: 26, name: "Starlight Sandstone", label: "26 SANDSTN", pass: "opaque", emissive: false },
  { id: 27, name: "Starlight Sand", label: "27 STAR SND", pass: "opaque", emissive: false },
  { id: 28, name: "Glow Cactus", label: "28 CACTUS", pass: "opaque", emissive: true },
  { id: 29, name: "Moonflower", label: "29 FLOWER", pass: "cross_quad", emissive: true },
  { id: 30, name: "Starroot", label: "30 STARROOT", pass: "cross_quad", emissive: true },
  { id: 31, name: "Glow Wool", label: "31 G-WOOL", pass: "opaque", emissive: true },
];

// Exact 5 biomes (0..4) matching games/selunecraft/src/world/climate.mbt
const BIOMES_ALL_5 = [
  {
    id: 0,
    slug: "moonmeadow",
    name: "Moonmeadow",
    label: "B0 MOONMEADOW",
    underground: false,
    requiredAny: [[1], [6, 7], [29, 30, 5]],
    signatureDesc: "Grass+Wood/Leaves+Moonflower/Water",
  },
  {
    id: 1,
    slug: "silverpine",
    name: "Silverpine",
    label: "B1 SILVERPINE",
    underground: false,
    requiredAny: [[23], [24], [25]],
    signatureDesc: "Snow+SilverpineLog+SilverpineLeaves",
  },
  {
    id: 2,
    slug: "starlight_canyon",
    name: "Starlight Canyon",
    label: "B2 STARLIGHT CANYON",
    underground: false,
    requiredAny: [[26], [27], [28]],
    signatureDesc: "CanyonSandstone+StarlightSand+GlowCactus",
  },
  {
    id: 3,
    slug: "lunar_grotto",
    name: "Lunar Grotto",
    label: "B3 LUNAR GROTTO",
    underground: true,
    requiredAny: [[3], [15, 16, 17], [5]],
    signatureDesc: "Stone+Ores+Water cave (skyLight=0)",
  },
  {
    id: 4,
    slug: "crystal_cavern",
    name: "Crystal Cavern",
    label: "B4 CRYSTAL CAVERN",
    underground: true,
    requiredAny: [[3], [11], [17]],
    signatureDesc: "Stone+TearsCrystal+MoonsteelOre cave (skyLight=0)",
  },
];

function sha256Buffer(buf) {
  return crypto.createHash("sha256").update(buf).digest("hex");
}

function sha256File(filePath) {
  return sha256Buffer(fs.readFileSync(filePath));
}

function parseArgs(argv) {
  const opts = {
    url: null,
    strictClean: false,
    outDir: path.join(os.tmpdir(), "selunecraft-block-biome-qa"),
    receiptPath: null,
  };
  for (let i = 2; i < argv.length; i++) {
    const a = argv[i];
    if (a === "--url") {
      if (!argv[i + 1] || argv[i + 1].startsWith("-")) {
        throw new Error("Missing value for --url");
      }
      opts.url = argv[++i];
    } else if (a === "--strict-clean") {
      opts.strictClean = true;
    } else if (a === "--out") {
      if (!argv[i + 1] || argv[i + 1].startsWith("-")) {
        throw new Error("Missing value for --out");
      }
      const p = path.resolve(argv[++i]);
      if (p.endsWith(".json")) {
        opts.receiptPath = p;
        opts.outDir = path.dirname(p);
      } else {
        opts.outDir = p;
      }
    } else if (a === "--help" || a === "-h") {
      console.log(
        "Usage: node block_biome_qa_suite.mjs [--strict-clean] [--out <dir>] [--url <URL>]"
      );
      process.exit(0);
    } else {
      throw new Error(`Unknown CLI flag: ${a}`);
    }
  }
  if (opts.strictClean && opts.url) {
    throw new Error("--url cannot be combined with --strict-clean");
  }
  if (!opts.receiptPath) {
    opts.receiptPath = path.join(opts.outDir, "block-biome-qa-receipt.json");
  }
  return opts;
}

function getGitProvenance() {
  const runGit = (args) => {
    try {
      return execFileSync("git", ["-C", REPO_ROOT, ...args], { encoding: "utf8" }).trim();
    } catch {
      return "";
    }
  };
  const head_sha = runGit(["rev-parse", "HEAD"]);
  const tree_sha = runGit(["rev-parse", "HEAD^{tree}"]);
  const status = runGit(["status", "--porcelain"]);
  return {
    head_sha,
    tree_sha,
    gitDirty: status.length > 0,
    dirtyFiles: status ? status.split("\n").slice(0, 20) : [],
  };
}

async function loadPlaywright() {
  const envPath = process.env.PLAYWRIGHT_MODULE_PATH;
  if (envPath && envPath.trim().length > 0) {
    const resolved = path.resolve(envPath.trim());
    if (!fs.existsSync(resolved)) {
      throw new Error(`PLAYWRIGHT_MODULE_PATH does not exist: ${resolved}`);
    }
    const stat = fs.statSync(resolved);
    const entry = stat.isDirectory() ? path.join(resolved, "index.mjs") : resolved;
    return await import(pathToFileURL(entry).href);
  }
  try {
    return await import("playwright");
  } catch {
    const inRepo = path.resolve(
      REPO_ROOT,
      "games/selunecraft/tests/live_harness/node_modules/playwright/index.mjs"
    );
    if (fs.existsSync(inRepo)) {
      return await import(pathToFileURL(inRepo).href);
    }
    throw new Error(
      "Could not resolve playwright. Set PLAYWRIGHT_MODULE_PATH or install playwright in games/selunecraft/tests/live_harness."
    );
  }
}

function resolveChromiumExecutable(chromium) {
  const envExe = process.env.PLAYWRIGHT_CHROMIUM_EXECUTABLE_PATH;
  if (envExe && fs.existsSync(envExe)) return envExe;
  const candidates = [
    path.join(os.homedir(), ".cache/ms-playwright/chromium-1248/chrome-linux64/chrome"),
    path.join(os.homedir(), ".cache/ms-playwright/chromium-1208/chrome-linux64/chrome"),
  ];
  for (const c of candidates) {
    if (fs.existsSync(c)) return c;
  }
  return chromium.executablePath();
}

function startStaticServer(fetchedAssets) {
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
      const bytes = fs.readFileSync(target);
      if (!fetchedAssets[urlPath]) {
        fetchedAssets[urlPath] = sha256Buffer(bytes);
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
      res.end(bytes);
    });
    server.on("error", reject);
    server.listen(0, "127.0.0.1", () => {
      const { port } = server.address();
      resolve({ server, playUrl: `http://127.0.0.1:${port}/play/index.html` });
    });
  });
}

// ---------- Pure-Node PNG Decoder & Encoder + Contact Sheet Stitcher ----------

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
    for (let k = 0; k < 8; k++) {
      c = (c & 1) ? (0xedb88320 ^ (c >>> 1)) : (c >>> 1);
    }
    t[n] = c >>> 0;
  }
  return t;
})();

function crc32(buf) {
  let c = 0xffffffff;
  for (let i = 0; i < buf.length; i++) {
    c = CRC_TABLE[(c ^ buf[i]) & 0xff] ^ (c >>> 8);
  }
  return (c ^ 0xffffffff) >>> 0;
}

function pngChunk(type, data) {
  const typeBuf = Buffer.from(type, "ascii");
  const lenBuf = Buffer.alloc(4);
  lenBuf.writeUInt32BE(data.length, 0);
  const crcInput = Buffer.concat([typeBuf, data]);
  const crcBuf = Buffer.alloc(4);
  crcBuf.writeUInt32BE(crc32(crcInput), 0);
  return Buffer.concat([lenBuf, typeBuf, data, crcBuf]);
}

function encodePng(img) {
  const { width, height, data } = img;
  const sig = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]);
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(width, 0);
  ihdr.writeUInt32BE(height, 4);
  ihdr[8] = 8; // bit depth
  ihdr[9] = 6; // RGBA
  ihdr[10] = 0;
  ihdr[11] = 0;
  ihdr[12] = 0;

  const stride = width * 4;
  const raw = Buffer.alloc(height * (stride + 1));
  for (let y = 0; y < height; y++) {
    const outOff = y * (stride + 1);
    raw[outOff] = 0; // filter None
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

function cropAndResize(img, sx, sy, sw, sh, dstW, dstH) {
  const out = new Uint8Array(dstW * dstH * 4);
  for (let dy = 0; dy < dstH; dy++) {
    const y0 = Math.max(0, Math.min(img.height - 1, Math.floor(sy + (dy * sh) / dstH)));
    const y1 = Math.max(y0 + 1, Math.min(img.height, Math.ceil(sy + ((dy + 1) * sh) / dstH)));
    for (let dx = 0; dx < dstW; dx++) {
      const x0 = Math.max(0, Math.min(img.width - 1, Math.floor(sx + (dx * sw) / dstW)));
      const x1 = Math.max(x0 + 1, Math.min(img.width, Math.ceil(sx + ((dx + 1) * sw) / dstW)));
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
      out[di] = cnt > 0 ? Math.round(r / cnt) : 0;
      out[di + 1] = cnt > 0 ? Math.round(g / cnt) : 0;
      out[di + 2] = cnt > 0 ? Math.round(b / cnt) : 0;
      out[di + 3] = 255;
    }
  }
  return { width: dstW, height: dstH, data: out };
}

// Compact 5x7 uppercase bitmap font for clean contact-sheet cell headers
const FONT_5X7 = {
  " ": [0, 0, 0, 0, 0, 0, 0],
  "-": [0, 0, 0, 31, 0, 0, 0],
  "/": [1, 2, 4, 4, 8, 16, 0],
  ":": [0, 4, 0, 0, 4, 0, 0],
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
  "J": [7, 2, 2, 2, 18, 18, 12],
  "K": [17, 18, 20, 24, 20, 18, 17],
  "L": [16, 16, 16, 16, 16, 16, 31],
  "M": [17, 27, 21, 17, 17, 17, 17],
  "N": [17, 25, 21, 19, 17, 17, 17],
  "O": [14, 17, 17, 17, 17, 17, 14],
  "P": [30, 17, 17, 30, 16, 16, 16],
  "Q": [14, 17, 17, 17, 21, 18, 13],
  "R": [30, 17, 17, 30, 20, 18, 17],
  "S": [15, 16, 16, 14, 1, 1, 30],
  "T": [31, 4, 4, 4, 4, 4, 4],
  "U": [17, 17, 17, 17, 17, 17, 14],
  "V": [17, 17, 17, 17, 17, 10, 4],
  "W": [17, 17, 17, 17, 21, 27, 17],
  "X": [17, 17, 10, 4, 10, 17, 17],
  "Y": [17, 17, 10, 4, 4, 4, 4],
  "Z": [31, 1, 2, 4, 8, 16, 31],
};

function drawText(canvas, text, x0, y0, r, g, b, scale = 1) {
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

function stitchContactSheet(cells, cols, cellW, cellH, headerH = 20, pad = 4) {
  const rows = Math.ceil(cells.length / cols);
  const slotW = cellW;
  const slotH = cellH + headerH;
  const totalW = cols * slotW + (cols + 1) * pad;
  const totalH = rows * slotH + (rows + 1) * pad;
  const data = new Uint8Array(totalW * totalH * 4);
  // Dark slate background border
  for (let i = 0; i < data.length; i += 4) {
    data[i] = 18;
    data[i + 1] = 22;
    data[i + 2] = 30;
    data[i + 3] = 255;
  }
  const sheet = { width: totalW, height: totalH, data };

  for (let idx = 0; idx < cells.length; idx++) {
    const cell = cells[idx];
    const col = idx % cols;
    const row = Math.floor(idx / cols);
    const ox = pad + col * (slotW + pad);
    const oy = pad + row * (slotH + pad);

    // Header bar (dark green on pass, dark crimson on fail)
    const hr = cell.passed ? 22 : 120;
    const hg = cell.passed ? 54 : 24;
    const hb = cell.passed ? 38 : 28;
    for (let y = oy; y < oy + headerH; y++) {
      for (let x = ox; x < ox + slotW; x++) {
        const i = (y * totalW + x) * 4;
        data[i] = hr;
        data[i + 1] = hg;
        data[i + 2] = hb;
        data[i + 3] = 255;
      }
    }
    drawText(sheet, cell.label, ox + 6, oy + 6, 240, 245, 255, 1);

    // Copy thumbnail image
    if (cell.img) {
      const tw = Math.min(cellW, cell.img.width);
      const th = Math.min(cellH, cell.img.height);
      for (let y = 0; y < th; y++) {
        const dstRow = ((oy + headerH + y) * totalW + ox) * 4;
        const srcRow = (y * cell.img.width) * 4;
        data.set(cell.img.data.subarray(srcRow, srcRow + tw * 4), dstRow);
      }
    }
  }
  return sheet;
}

// ---------- Pixel Analysis Helpers ----------

function isSkyBlue(r, g, b) {
  return b > 155 && b > r + 28 && b > g + 6;
}

function isMagentaError(r, g, b) {
  return r > 230 && g < 35 && b > 230;
}

function pixelLuma(r, g, b) {
  return 0.299 * r + 0.587 * g + 0.114 * b;
}

function analyzeWarmthRoi(img, x0, y0, x1, y1) {
  const cx0 = Math.max(0, Math.floor(x0));
  const cy0 = Math.max(0, Math.floor(y0));
  const cx1 = Math.min(img.width, Math.floor(x1));
  const cy1 = Math.min(img.height, Math.floor(y1));
  let n = 0;
  let sumR = 0;
  let sumG = 0;
  let sumB = 0;
  let sumL = 0;
  for (let y = cy0; y < cy1; y += 2) {
    for (let x = cx0; x < cx1; x += 2) {
      const idx = (y * img.width + x) * 4;
      const r = img.data[idx];
      const g = img.data[idx + 1];
      const b = img.data[idx + 2];
      sumR += r;
      sumG += g;
      sumB += b;
      sumL += pixelLuma(r, g, b);
      n++;
    }
  }
  const denom = Math.max(1, n);
  const meanR = sumR / denom;
  const meanG = sumG / denom;
  const meanB = sumB / denom;
  return {
    samples: n,
    meanR: Number(meanR.toFixed(2)),
    meanG: Number(meanG.toFixed(2)),
    meanB: Number(meanB.toFixed(2)),
    meanLuma: Number((sumL / denom).toFixed(2)),
    warmthRB: Number((meanR - meanB).toFixed(2)),
  };
}

function analyzeRoi(img, x0, y0, x1, y1, step = 1) {
  const cx0 = Math.max(0, Math.floor(x0));
  const cy0 = Math.max(0, Math.floor(y0));
  const cx1 = Math.min(img.width, Math.floor(x1));
  const cy1 = Math.min(img.height, Math.floor(y1));

  let total = 0;
  let skyPx = 0;
  let nonSkyPx = 0;
  let nonBlackPx = 0;
  let magentaPx = 0;
  let greenPx = 0;
  let glowingPx = 0;
  const lumaList = [];
  const colorSet = new Set();

  for (let y = cy0; y < cy1; y += step) {
    for (let x = cx0; x < cx1; x += step) {
      const idx = (y * img.width + x) * 4;
      const r = img.data[idx];
      const g = img.data[idx + 1];
      const b = img.data[idx + 2];
      const luma = pixelLuma(r, g, b);
      total++;
      lumaList.push(luma);
      if (isMagentaError(r, g, b)) magentaPx++;
      if (isSkyBlue(r, g, b)) {
        skyPx++;
      } else {
        nonSkyPx++;
        if (luma >= 14) nonBlackPx++;
        // Quantize to 4-bit per channel (16 levels per channel)
        const q = ((r >> 4) << 8) | ((g >> 4) << 4) | (b >> 4);
        colorSet.add(q);
      }
      if (g > r + 8 && g > b + 8 && g > 42) greenPx++;
      if (luma >= 58 || Math.max(r, g, b) >= 85) glowingPx++;
    }
  }

  lumaList.sort((a, b) => a - b);
  const p95Luma = lumaList.length > 0 ? lumaList[Math.floor(lumaList.length * 0.95)] : 0;
  const p98Luma = lumaList.length > 0 ? lumaList[Math.floor(lumaList.length * 0.98)] : 0;
  const meanLuma =
    lumaList.length > 0 ? lumaList.reduce((acc, v) => acc + v, 0) / lumaList.length : 0;

  return {
    total,
    skyPx,
    nonSkyPx,
    nonBlackPx,
    magentaPx,
    greenPx,
    glowingPx,
    distinctQuantizedColors: colorSet.size,
    skyRatio: total > 0 ? Number((skyPx / total).toFixed(4)) : 1,
    nonSkyRatio: total > 0 ? Number((nonSkyPx / total).toFixed(4)) : 0,
    nonBlackRatio: total > 0 ? Number((nonBlackPx / total).toFixed(4)) : 0,
    greenRatio: total > 0 ? Number((greenPx / total).toFixed(4)) : 0,
    meanLuma: Number(meanLuma.toFixed(2)),
    p95Luma: Number(p95Luma.toFixed(2)),
    p98Luma: Number(p98Luma.toFixed(2)),
  };
}

function analyzeLowerHorizonVoid(img) {
  const x0 = Math.floor(img.width * 0.05);
  const x1 = Math.floor(img.width * 0.95);
  const y0 = Math.floor(img.height * 0.55);
  const y1 = Math.floor(img.height * 0.85);
  let skyPx = 0;
  let totalPx = 0;
  for (let y = y0; y < y1; y += 2) {
    for (let x = x0; x < x1; x += 2) {
      if (x >= img.width * 0.62 && y >= img.height * 0.58) continue;
      const idx = (y * img.width + x) * 4;
      totalPx++;
      if (isSkyBlue(img.data[idx], img.data[idx + 1], img.data[idx + 2])) skyPx++;
    }
  }
  return totalPx > 0 ? Number((skyPx / totalPx).toFixed(4)) : 1;
}

function compareRois(imgA, imgB, x0, y0, x1, y1, step = 1) {
  const cx0 = Math.max(0, Math.floor(x0));
  const cy0 = Math.max(0, Math.floor(y0));
  const cx1 = Math.min(imgA.width, imgB.width, Math.floor(x1));
  const cy1 = Math.min(imgA.height, imgB.height, Math.floor(y1));
  let total = 0;
  let changedPx = 0;
  let brighterPx = 0;
  let absDeltaSum = 0;
  let maxLumaDelta = -255;

  for (let y = cy0; y < cy1; y += step) {
    for (let x = cx0; x < cx1; x += step) {
      const iA = (y * imgA.width + x) * 4;
      const iB = (y * imgB.width + x) * 4;
      const rA = imgA.data[iA], gA = imgA.data[iA + 1], bA = imgA.data[iA + 2];
      const rB = imgB.data[iB], gB = imgB.data[iB + 1], bB = imgB.data[iB + 2];
      const dRgb = Math.abs(rA - rB) + Math.abs(gA - gB) + Math.abs(bA - bB);
      const lDelta = pixelLuma(rA, gA, bA) - pixelLuma(rB, gB, bB);
      total++;
      absDeltaSum += dRgb;
      if (dRgb >= 24) changedPx++;
      if (lDelta >= 18) brighterPx++;
      if (lDelta > maxLumaDelta) maxLumaDelta = lDelta;
    }
  }
  return {
    total,
    changedPx,
    brighterPx,
    meanAbsDelta: total > 0 ? Number((absDeltaSum / total).toFixed(2)) : 0,
    maxLumaDelta: total > 0 ? Number(maxLumaDelta.toFixed(2)) : 0,
  };
}

function analyzeBiomeSignaturePixels(img, biomeId) {
  // Strictly HUD-free, held-item-free central viewport (below top HUD bars, above look-hint/hotbar, left of held viewmodel)
  const x0 = Math.floor(img.width * 0.203125); // 260 at 1280px
  const x1 = Math.floor(img.width * 0.640625); // 820 at 1280px
  const y0 = Math.floor(img.height * 0.236111); // 170 at 720px
  const y1 = Math.floor(img.height * 0.722222); // 520 at 720px
  const chX0 = Math.floor(img.width * 0.5) - 16;
  const chX1 = Math.floor(img.width * 0.5) + 16;
  const chY0 = Math.floor(img.height * 0.5) - 16;
  const chY1 = Math.floor(img.height * 0.5) + 16;
  let total = 0;
  let signaturePx = 0;
  let luminousPx = 0;

  for (let y = y0; y < y1; y += 2) {
    for (let x = x0; x < x1; x += 2) {
      if (x >= chX0 && x <= chX1 && y >= chY0 && y <= chY1) continue;
      const idx = (y * img.width + x) * 4;
      const r = img.data[idx];
      const g = img.data[idx + 1];
      const b = img.data[idx + 2];
      const luma = pixelLuma(r, g, b);
      total++;
      if (biomeId === 0) {
        // Moonmeadow: verdant grass / meadow foliage
        if (g > r + 8 && g > b + 6 && g >= 48) signaturePx++;
      } else if (biomeId === 1) {
        // Silverpine: snow cover or cool conifer foliage
        const isSnow = r >= 135 && g >= 145 && b >= 155 && Math.abs(r - b) <= 45;
        const isPine = g >= 42 && g >= r + 4 && b >= 35 && luma <= 160;
        if (isSnow || isPine) signaturePx++;
      } else if (biomeId === 2) {
        // Starlight Canyon: warm sandstone / starlight sand / glow cactus
        const isSandstone = r >= 92 && r > b + 14 && g >= 62;
        const isGlowCactus = g > r + 10 && g > b + 6 && luma >= 65;
        if (isSandstone || isGlowCactus) signaturePx++;
      } else if (biomeId === 3) {
        // Lunar Grotto: natural cave water / moonsteel ore / illuminated cavern stone
        const isLuminous = (b >= 68 && b - r >= 14 && g >= 46) || luma >= 44;
        if (isLuminous) {
          luminousPx++;
          signaturePx++;
        }
      } else if (biomeId === 4) {
        // Crystal Cavern: natural glowing Tears Crystal / Moonsteel Ore cyan-silver signature
        const isCrystal = (b >= 68 && b - r >= 16 && g >= 48) || luma >= 48;
        if (isCrystal) {
          luminousPx++;
          signaturePx++;
        }
      }
    }
  }
  return {
    total,
    signaturePx,
    luminousPx,
    signatureRatio: total > 0 ? Number((signaturePx / total).toFixed(4)) : 0,
  };
}

async function readStrictMainGlError(page) {
  const raw = await page.evaluate(() => {
    const fn = window.__SELUNECRAFT__?.getVisualAuditState;
    if (typeof fn !== "function") return null;
    const res = fn();
    const obj = typeof res === "string" ? JSON.parse(res) : res;
    if (!obj || typeof obj !== "object") return null;
    return obj.mainGlError;
  });
  return {
    raw,
    isNumericZero: typeof raw === "number" && Number.isFinite(raw) && raw === 0,
  };
}

async function waitFrames(page, n = 4) {
  await page.evaluate(
    (count) =>
      new Promise((resolve) => {
        let left = count;
        const step = () => {
          left--;
          if (left <= 0) resolve();
          else requestAnimationFrame(step);
        };
        requestAnimationFrame(step);
      }),
    n
  );
}

async function waitStreamingSettled(page, timeoutMs = 15000) {
  const deadline = Date.now() + timeoutMs;
  let stablePolls = 0;
  let lastSub = -1;
  while (Date.now() < deadline) {
    const snap = await page.evaluate(() => {
      const sc = window.__SELUNECRAFT__;
      const rs = sc?.getRenderStats?.() || {};
      const ws = sc?.getWorldStatus?.() || {};
      const sub = typeof rs.packedSubchunkCount === "number" ? rs.packedSubchunkCount : 0;
      const pending =
        typeof ws.pendingChunkLoads === "number"
          ? ws.pendingChunkLoads
          : typeof ws.pendingLoads === "number"
          ? ws.pendingLoads
          : 0;
      return { sub, pending };
    });
    if (snap.sub >= 18 && snap.pending === 0 && snap.sub === lastSub) {
      stablePolls++;
      if (stablePolls >= 3) break;
    } else {
      stablePolls = 0;
    }
    lastSub = snap.sub;
    await new Promise((r) => setTimeout(r, 120));
  }
  await waitFrames(page, 4);
}

// ---------- Main Suite ----------

async function main() {
  let opts;
  try {
    opts = parseArgs(process.argv);
  } catch (err) {
    console.error(`[block_biome_qa_suite] CLI error: ${err.message}`);
    process.exit(2);
  }

  const gitEntry = getGitProvenance();
  if (opts.strictClean && gitEntry.gitDirty) {
    console.error(
      `[block_biome_qa_suite] --strict-clean failed at entry: dirty working tree (${gitEntry.dirtyFiles.join(", ")})`
    );
    process.exit(1);
  }

  fs.mkdirSync(opts.outDir, { recursive: true });
  const suiteSha256 = sha256File(__filename);
  const fetchedAssets = {};

  let server = null;
  let playUrl = opts.url;
  let browser = null;

  const pageErrors = [];
  const consoleErrors = [];
  const httpErrors = [];
  const fetchedModuleUrls = [];
  let pairedControls = null;
  let placementPillHidden = false;
  let heldItemCorrelation = null;
  let torchBfsControl = null;
  const blockResults = [];
  const biomeResults = [];
  const blockThumbCells = [];
  const biomeThumbCells = [];
  const artifactHashes = {};

  try {
    if (!playUrl) {
      const started = await startStaticServer(fetchedAssets);
      server = started.server;
      playUrl = started.playUrl;
    }

    const pw = await loadPlaywright();
    const chromium = pw.chromium || pw.default?.chromium;
    if (!chromium) throw new Error("Playwright chromium export missing");

    browser = await chromium.launch({
      executablePath: resolveChromiumExecutable(chromium),
      headless: true,
      args: [
        "--use-gl=angle",
        "--use-angle=swiftshader",
        "--enable-unsafe-swiftshader",
        "--ignore-gpu-blocklist",
        "--no-sandbox",
      ],
    });

    const context = await browser.newContext({
      viewport: { width: 1280, height: 720 },
      deviceScaleFactor: 1,
    });
    const page = await context.newPage();

    page.on("pageerror", (err) => pageErrors.push(String(err)));
    page.on("console", (msg) => {
      if (msg.type() === "error") consoleErrors.push(msg.text());
    });
    page.on("response", (resp) => {
      if (resp.status() >= 400) {
        httpErrors.push({ url: resp.url(), status: resp.status() });
      } else if (resp.status() === 200) {
        const u = resp.url();
        const clean = u.split("?")[0];
        if (clean.endsWith(".mjs") || clean.endsWith(".js")) {
          if (!fetchedModuleUrls.includes(u)) fetchedModuleUrls.push(u);
        }
      }
    });

    const navUrl = `${playUrl}${playUrl.includes("?") ? "&" : "?"}seed=42`;
    await page.goto(navUrl, { waitUntil: "domcontentloaded", timeout: 45000 });
    await page.waitForFunction(
      () => Boolean(window.__SELUNECRAFT__?.ready === true),
      null,
      { timeout: 30000 }
    );
    const alreadyPlaying = await page.evaluate(() => Boolean(window.__SELUNECRAFT__?.isPlaying?.()));
    if (!alreadyPlaying) {
      const creativeBtn = await page.$("#mode-creative-btn");
      if (creativeBtn) await creativeBtn.click();
      const btn = await page.$("#btn-play");
      if (btn) await btn.click();
    }
    await page.waitForFunction(
      () => Boolean(window.__SELUNECRAFT__?.isPlaying?.()),
      null,
      { timeout: 30000 }
    );
    await waitStreamingSettled(page, 20000);

    // Verify required QA bridge hooks exist (including getBlockForQa live readback & getVisualAuditState)
    const hookCheck = await page.evaluate(() => {
      const sc = window.__SELUNECRAFT__ || {};
      return {
        setBlockForQa: typeof sc.setBlockForQa === "function",
        getBlockForQa: typeof sc.getBlockForQa === "function",
        findBiomeCoords: typeof sc.findBiomeCoords === "function",
        teleportForQa: typeof sc.teleportForQa === "function",
        setTime: typeof sc.setTime === "function",
        getRenderStats: typeof sc.getRenderStats === "function",
        getWorldStatus: typeof sc.getWorldStatus === "function",
        getVisualAuditState: typeof sc.getVisualAuditState === "function",
      };
    });
    const missingHooks = Object.entries(hookCheck)
      .filter(([, ok]) => !ok)
      .map(([k]) => k);
    if (missingHooks.length > 0) {
      throw new Error(`Missing required window.__SELUNECRAFT__ QA hooks: ${missingHooks.join(", ")}`);
    }

    // Ensure Creative / Fly mode + steady noon lighting for pedestal QA
    await page.evaluate(() => {
      const sc = window.__SELUNECRAFT__;
      sc.setTime(0.28);
      if (typeof sc.setDayLength === "function") sc.setDayLength(86400);
      const ws = sc.getWorldStatus?.() || {};
      if (!ws.flying && typeof sc.toggleFly === "function") {
        sc.toggleFly();
      }
    });
    await waitFrames(page, 4);

    // Craft non-placeable Sticks into hotbar slot 0 via real in-game 2x2 Hand Crafting UI
    // (17x Wood -> 64 Planks in s9 + 4 Planks in s10 -> vertical Planks in s36/s38 -> Sticks in s0)
    // so the engine's own placement_preview naturally hides #mbt-placement-preview ("Place Grass ...")
    // across all 31 pedestal blocks and all 5 biome captures with zero CSS or DOM mutation!
    await page.keyboard.press("KeyE");
    await waitFrames(page, 4);
    if (await page.$("#inv-hotbar-grid-s4")) {
      const clickSlot = async (sel) => {
        await page.click(sel);
        await waitFrames(page, 2);
      };
      // 1. Place Creative Wood stack (slot 4) into 2x2 craft top-left (slot 36); slot 4 becomes empty
      await clickSlot("#inv-hotbar-grid-s4");
      await clickSlot("#inv-craft-grid-s36");
      // 2. Craft Planks until s4 (64), s9 (64), s10 (overflow) are populated
      for (let i = 0; i < 17; i++) {
        await page.click("#inv-craft-out-btn");
        await waitFrames(page, 1);
      }
      await waitFrames(page, 2);
      // 3. Park remaining Wood from craft slot 36 into backpack slot 10 (swapping overflow Planks to cursor)
      await clickSlot("#inv-craft-grid-s36");
      await clickSlot("#inv-backpack-grid-s10");
      // 4. Place Planks vertically in craft slots 36 & 38 -> crafts Stick:8 into empty backpack s9
      await clickSlot("#inv-hotbar-grid-s4");
      await clickSlot("#inv-craft-grid-s36");
      await clickSlot("#inv-backpack-grid-s9");
      await clickSlot("#inv-craft-grid-s38");
      await clickSlot("#inv-craft-out-btn");
      // 5. Move crafted Stick stack from backpack s9 into hotbar slot 0, park Grass in backpack s11
      await clickSlot("#inv-backpack-grid-s9");
      await clickSlot("#inv-hotbar-grid-s0");
      await clickSlot("#inv-backpack-grid-s11");
    } else if (await page.$("#inv-hotbar-grid > :first-child")) {
      await page.click("#inv-hotbar-grid > :first-child");
      await waitFrames(page, 2);
      if (await page.$("#inv-backpack-grid > :first-child")) {
        await page.click("#inv-backpack-grid > :first-child");
        await waitFrames(page, 2);
      }
    }
    if (await page.$("#screen-inventory .screen-close")) {
      await page.click("#screen-inventory .screen-close");
    } else {
      await page.keyboard.press("KeyE");
    }
    await waitFrames(page, 4);

    // Verify held-item HUD label <-> viewmodel correlation (`SC3-VIS-004` + Seat 1 F8 / Seat 2 C.4):
    // When Stick (non-block) is selected in slot 0, heldBlockId MUST be 0 (never a fake Grass cube!).
    // When a real block slot (Digit2) is selected, heldBlockId MUST be > 0 and match the slot.
    const readHeldCorrelation = () =>
      page.evaluate(() => {
        const sc = window.__SELUNECRAFT__;
        const raw = sc.dispatch("getVisualAuditState", "");
        const audit = typeof raw === "string" ? JSON.parse(raw) : raw;
        return {
          hudLabel: (document.getElementById("hotbar-label")?.textContent || "").trim(),
          heldBlockId: audit?.heldBlockId,
          heldGearId: audit?.heldGearId,
          heldItemLabel: audit?.heldItemLabel,
        };
      });
    const stickHeld = await readHeldCorrelation();
    await page.keyboard.press("Digit2");
    await waitFrames(page, 4);
    const blockSlotHeld = await readHeldCorrelation();
    await page.keyboard.press("Digit1");
    await waitFrames(page, 4);
    const stickRestored = await readHeldCorrelation();
    const stickTelemetryOk =
      typeof stickHeld.heldBlockId === "number" &&
      typeof stickRestored.heldBlockId === "number" &&
      stickHeld.heldBlockId === 0 &&
      stickRestored.heldBlockId === 0;
    const blockTelemetryOk =
      typeof blockSlotHeld.heldBlockId === "number" &&
      blockSlotHeld.heldBlockId > 0;
    heldItemCorrelation = {
      ok: Boolean(
        /stick/i.test(stickHeld.hudLabel || stickHeld.heldItemLabel || "") &&
        stickTelemetryOk &&
        blockTelemetryOk
      ),
      stickHeld,
      blockSlotHeld,
      stickTelemetryOk,
      blockTelemetryOk,
    };

    // ==================== PART A: ALL 31 NON-AIR BLOCKS (1..31) ====================
    // Build an elevated clear 5x5 Grass pedestal at (56, 39, 56) facing -Z (pure sky backdrop,
    // high above the Moonstone Shrine so no Shrine lanterns photobomb midnight emissive controls,
    // at exact 2.95-block camera distance from block center z=56.5 so Grass support sits cleanly
    // in supportRoi beneath translucent/cutout blocks).
    const PED_X = 56;
    const PED_Y = 39;
    const PED_Z = 56;
    const CAM_X = 56.5;
    const CAM_Y = 40.0; // eye at y ~ 41.62 looking slightly down at (56.5, 40.5, 56.5)
    const CAM_Z = 59.45;
    const CAM_YAW = Math.PI;
    const CAM_PITCH = -0.36;

    const pedestalSetup = await page.evaluate(
      ({ px, py, pz, cx, cy, cz, yaw, pitch }) => {
        const sc = window.__SELUNECRAFT__;
        let allSetOk = true;
        for (let dz = -2; dz <= 3; dz++) {
          for (let dx = -2; dx <= 2; dx++) {
            if (!sc.setBlockForQa(px + dx, py - 1, pz + dz, 3)) allSetOk = false; // Stone foundation
            if (!sc.setBlockForQa(px + dx, py, pz + dz, 1)) allSetOk = false; // Grass pedestal surface
            for (let dy = 1; dy <= 6; dy++) {
              if (!sc.setBlockForQa(px + dx, py + dy, pz + dz, 0)) allSetOk = false; // Clear open air above
            }
          }
        }
        const tpOk = Boolean(sc.teleportForQa(cx, cy, cz, yaw, pitch));
        const emptyReadback = sc.getBlockForQa(px, py + 1, pz);
        const supportReadback = sc.getBlockForQa(px, py, pz);
        return { allSetOk, tpOk, emptyReadback, supportReadback };
      },
      { px: PED_X, py: PED_Y, pz: PED_Z, cx: CAM_X, cy: CAM_Y, cz: CAM_Z, yaw: CAM_YAW, pitch: CAM_PITCH }
    );
    if (!pedestalSetup.allSetOk || !pedestalSetup.tpOk || pedestalSetup.emptyReadback !== 0 || pedestalSetup.supportReadback !== 1) {
      throw new Error(`Pedestal setup failed: ${JSON.stringify(pedestalSetup)}`);
    }
    await waitFrames(page, 6);

    placementPillHidden = await page.evaluate(() => {
      const el = document.getElementById("mbt-placement-preview");
      if (!el) return true;
      const hidden =
        el.classList.contains("hidden") ||
        getComputedStyle(el).display === "none" ||
        (el.textContent || "").trim().length === 0;
      return hidden;
    });

    // Paired Control 1: Empty pedestal (AIR=0) at noon (setTime 0.28)
    const emptyDayBuf = await page.screenshot({ type: "png" });
    const emptyDayImg = decodePng(emptyDayBuf);
    const emptyDayRoi = analyzeRoi(emptyDayImg, 535, 240, 745, 445, 1);

    // Paired Control 2: Empty pedestal (AIR=0) at midnight (setTime 0.92)
    await page.evaluate(
      ({ cx, cy, cz, yaw, pitch }) => {
        const sc = window.__SELUNECRAFT__;
        sc.setTime(0.92);
        sc.teleportForQa(cx, cy, cz, yaw, pitch);
      },
      { cx: CAM_X, cy: CAM_Y, cz: CAM_Z, yaw: CAM_YAW, pitch: CAM_PITCH }
    );
    await waitFrames(page, 5);
    const unlitNightAirBuf = await page.screenshot({ type: "png" });
    const unlitNightAirImg = decodePng(unlitNightAirBuf);
    const unlitNightAirRoi = analyzeRoi(unlitNightAirImg, 535, 240, 745, 445, 1);

    // Paired Control 3: Non-emissive Stone (id=3) at midnight (setTime 0.92)
    const unlitStoneWrite = await page.evaluate(
      ({ px, py, pz, cx, cy, cz, yaw, pitch }) => {
        const sc = window.__SELUNECRAFT__;
        sc.setTime(0.92);
        const setOk = Boolean(sc.setBlockForQa(px, py + 1, pz, 3));
        const readback = sc.getBlockForQa(px, py + 1, pz);
        sc.teleportForQa(cx, cy, cz, yaw, pitch);
        return { setOk, readback };
      },
      { px: PED_X, py: PED_Y, pz: PED_Z, cx: CAM_X, cy: CAM_Y, cz: CAM_Z, yaw: CAM_YAW, pitch: CAM_PITCH }
    );
    if (!unlitStoneWrite.setOk || unlitStoneWrite.readback !== 3) {
      throw new Error(`Unlit Stone night control placement failed: ${JSON.stringify(unlitStoneWrite)}`);
    }
    await waitFrames(page, 5);
    const unlitNightStoneBuf = await page.screenshot({ type: "png" });
    const unlitNightStoneImg = decodePng(unlitNightStoneBuf);
    const unlitNightStoneRoi = analyzeRoi(unlitNightStoneImg, 535, 240, 745, 445, 1);
    const unlitBaselineP98 = Math.max(unlitNightStoneRoi.p98Luma, unlitNightAirRoi.p98Luma);

    // Restore noon + clear pedestal slot before iterating all 31 blocks
    await page.evaluate(
      ({ px, py, pz }) => {
        const sc = window.__SELUNECRAFT__;
        sc.setTime(0.28);
        sc.setBlockForQa(px, py + 1, pz, 0);
      },
      { px: PED_X, py: PED_Y, pz: PED_Z }
    );

    pairedControls = {
      emptyDayRoi: {
        nonSkyPx: emptyDayRoi.nonSkyPx,
        meanLuma: emptyDayRoi.meanLuma,
        distinctQuantizedColors: emptyDayRoi.distinctQuantizedColors,
      },
      unlitNightAirRoi: {
        meanLuma: unlitNightAirRoi.meanLuma,
        p95Luma: unlitNightAirRoi.p95Luma,
        p98Luma: unlitNightAirRoi.p98Luma,
        glowingPx: unlitNightAirRoi.glowingPx,
      },
      unlitNightStoneRoi: {
        meanLuma: unlitNightStoneRoi.meanLuma,
        p95Luma: unlitNightStoneRoi.p95Luma,
        p98Luma: unlitNightStoneRoi.p98Luma,
        glowingPx: unlitNightStoneRoi.glowingPx,
      },
      unlitBaselineP98,
    };

    for (const blk of BLOCKS_ALL_31) {
      // Place block on Grass pedestal, check setBlockForQa return values AND read back live resident voxels!
      const placement = await page.evaluate(
        ({ px, py, pz, cx, cy, cz, yaw, pitch, bid }) => {
          const sc = window.__SELUNECRAFT__;
          sc.setTime(0.28);
          const sBase = Boolean(sc.setBlockForQa(px, py - 1, pz, 3));
          const sSup = Boolean(sc.setBlockForQa(px, py, pz, 1));
          const sAbove = Boolean(sc.setBlockForQa(px, py + 2, pz, 0));
          const sBlk = Boolean(sc.setBlockForQa(px, py + 1, pz, bid));
          const tpOk = Boolean(sc.teleportForQa(cx, cy, cz, yaw, pitch));
          const readbackBlockId = sc.getBlockForQa(px, py + 1, pz);
          const readbackSupportId = sc.getBlockForQa(px, py, pz);
          const readbackAboveId = sc.getBlockForQa(px, py + 2, pz);
          return {
            setOk: sBase && sSup && sAbove && sBlk && tpOk,
            readbackBlockId,
            readbackSupportId,
            readbackAboveId,
          };
        },
        {
          px: PED_X,
          py: PED_Y,
          pz: PED_Z,
          cx: CAM_X,
          cy: CAM_Y,
          cz: CAM_Z,
          yaw: CAM_YAW,
          pitch: CAM_PITCH,
          bid: blk.id,
        }
      );
      await waitFrames(page, 5);

      const dayBuf = await page.screenshot({ type: "png" });
      const dayImg = decodePng(dayBuf);

      // Center block ROI (1280x720 viewport, block sits dead-center)
      const blockRoi = analyzeRoi(dayImg, 535, 240, 745, 445, 1);
      // Paired delta vs empty AIR pedestal baseline (proves block actually rendered on pedestal!)
      const dayDeltaVsEmpty = compareRois(dayImg, emptyDayImg, 535, 240, 745, 445, 1);
      // Grass pedestal support face directly below block
      const supportRoi = analyzeRoi(dayImg, 535, 445, 745, 520, 1);
      // Air region directly above cross-quad flora/torches (must NOT have floating Grass lid)
      const aboveRoi = analyzeRoi(dayImg, 575, 120, 705, 220, 2);

      const isNonOpaque = blk.pass !== "opaque";
      const isCrossQuad = blk.pass === "cross_quad";

      const setOk = placement.setOk === true;
      const readbackOk =
        placement.readbackBlockId === blk.id &&
        placement.readbackSupportId === 1 &&
        placement.readbackAboveId === 0;
      const changedVsEmptyOk = dayDeltaVsEmpty.changedPx >= 250;
      const visibleOk = blockRoi.nonSkyPx >= 600 && blockRoi.nonBlackPx >= 350;
      const textureOk = blockRoi.distinctQuantizedColors >= 3 && blockRoi.magentaPx === 0;
      const supportOk = !isNonOpaque
        ? true
        : supportRoi.nonSkyRatio >= 0.65 && supportRoi.skyRatio <= 0.15 && supportRoi.greenRatio >= 0.15;
      const noGrassLidOk = !isCrossQuad ? true : aboveRoi.greenRatio < 0.05;

      let nightMetrics = null;
      let nightGlowOk = true;
      if (blk.emissive) {
        await page.evaluate(
          ({ cx, cy, cz, yaw, pitch }) => {
            const sc = window.__SELUNECRAFT__;
            sc.setTime(0.92);
            sc.teleportForQa(cx, cy, cz, yaw, pitch);
          },
          { cx: CAM_X, cy: CAM_Y, cz: CAM_Z, yaw: CAM_YAW, pitch: CAM_PITCH }
        );
        await waitFrames(page, 5);
        const nightBuf = await page.screenshot({ type: "png" });
        const nightImg = decodePng(nightBuf);
        const nightRoi = analyzeRoi(nightImg, 535, 240, 745, 445, 1);
        const nightVsStone = compareRois(nightImg, unlitNightStoneImg, 535, 240, 745, 445, 1);
        const nightVsAir = compareRois(nightImg, unlitNightAirImg, 535, 240, 745, 445, 1);
        const p98DeltaVsUnlit = Number((nightRoi.p98Luma - unlitBaselineP98).toFixed(2));
        nightGlowOk =
          nightRoi.magentaPx === 0 &&
          nightVsStone.brighterPx >= 30 &&
          nightVsAir.brighterPx >= 30 &&
          (p98DeltaVsUnlit >= 15 ||
            (isCrossQuad && nightVsAir.brighterPx >= 100 && nightVsStone.maxLumaDelta >= 35));
        nightMetrics = {
          p95Luma: nightRoi.p95Luma,
          p98Luma: nightRoi.p98Luma,
          unlitBaselineP98,
          p98DeltaVsUnlit,
          meanLuma: nightRoi.meanLuma,
          glowingPx: nightRoi.glowingPx,
          brighterPxVsUnlitStone: nightVsStone.brighterPx,
          brighterPxVsUnlitAir: nightVsAir.brighterPx,
          maxLumaDeltaVsUnlitStone: nightVsStone.maxLumaDelta,
          distinctQuantizedColors: nightRoi.distinctQuantizedColors,
        };
        await page.evaluate(() => window.__SELUNECRAFT__.setTime(0.28));
      }

      const glCheck = await readStrictMainGlError(page);

      const passed =
        setOk &&
        readbackOk &&
        changedVsEmptyOk &&
        visibleOk &&
        textureOk &&
        supportOk &&
        noGrassLidOk &&
        nightGlowOk &&
        glCheck.isNumericZero;

      blockResults.push({
        id: blk.id,
        name: blk.name,
        pass: blk.pass,
        emissive: blk.emissive,
        passed,
        checks: {
          setOk,
          readbackOk,
          changedVsEmptyOk,
          visibleOk,
          textureOk,
          supportOk,
          noGrassLidOk,
          nightGlowOk,
          glErrZero: glCheck.isNumericZero,
        },
        readback: {
          blockId: placement.readbackBlockId,
          supportId: placement.readbackSupportId,
          aboveId: placement.readbackAboveId,
        },
        dayDeltaVsEmpty,
        dayRoi: {
          nonSkyPx: blockRoi.nonSkyPx,
          nonBlackPx: blockRoi.nonBlackPx,
          distinctQuantizedColors: blockRoi.distinctQuantizedColors,
          magentaPx: blockRoi.magentaPx,
        },
        supportRoi: isNonOpaque
          ? {
              nonSkyRatio: supportRoi.nonSkyRatio,
              skyRatio: supportRoi.skyRatio,
              greenRatio: supportRoi.greenRatio,
            }
          : null,
        aboveGrassRatio: isCrossQuad ? aboveRoi.greenRatio : null,
        nightMetrics,
        mainGlError: glCheck.raw,
      });

      const thumb = cropAndResize(dayImg, 470, 195, 340, 340, 160, 160);
      blockThumbCells.push({
        label: blk.label,
        passed,
        img: thumb,
      });
    }

    // Add 32nd summary tile to 8x4 block contact sheet
    const blocksPassedCount = blockResults.filter((b) => b.passed).length;
    const summaryTile = { width: 160, height: 160, data: new Uint8Array(160 * 160 * 4) };
    for (let i = 0; i < summaryTile.data.length; i += 4) {
      summaryTile.data[i] = 24;
      summaryTile.data[i + 1] = 30;
      summaryTile.data[i + 2] = 42;
      summaryTile.data[i + 3] = 255;
    }
    drawText(summaryTile, "31 BLOCKS QA", 8, 48, 220, 235, 255, 2);
    drawText(
      summaryTile,
      `${blocksPassedCount}/31 PASS`,
      22,
      86,
      blocksPassedCount === 31 ? 110 : 255,
      blocksPassedCount === 31 ? 245 : 95,
      blocksPassedCount === 31 ? 150 : 95,
      2
    );
    blockThumbCells.push({
      label: "SUMMARY 31/31",
      passed: blocksPassedCount === 31,
      img: summaryTile,
    });

    const blocksSheet = stitchContactSheet(blockThumbCells, 8, 160, 160, 20, 4);
    const blocksSheetPath = path.join(opts.outDir, "blocks-all-31-sheet.png");
    const blocksSheetPng = encodePng(blocksSheet);
    fs.writeFileSync(blocksSheetPath, blocksSheetPng);
    artifactHashes["blocks-all-31-sheet.png"] = sha256Buffer(blocksSheetPng);

    // Clear pedestal cleanly before Part B
    await page.evaluate(
      ({ px, py, pz }) => {
        const sc = window.__SELUNECRAFT__;
        for (let dz = -2; dz <= 3; dz++) {
          for (let dx = -2; dx <= 2; dx++) {
            for (let dy = -1; dy <= 6; dy++) {
              sc.setBlockForQa(px + dx, py + dy, pz + dz, 0);
            }
          }
        }
        sc.setTime(0.28);
      },
      { px: PED_X, py: PED_Y, pz: PED_Z }
    );

    // ==================== PART B: ALL 5 BIOMES (0..4) ====================
    for (const biome of BIOMES_ALL_5) {
      const coordRaw = await page.evaluate((bid) => {
        const res = window.__SELUNECRAFT__.findBiomeCoords(bid);
        return typeof res === "string" ? JSON.parse(res) : res;
      }, biome.id);

      if (!coordRaw || typeof coordRaw.x !== "number" || typeof coordRaw.z !== "number") {
        biomeResults.push({
          id: biome.id,
          name: biome.name,
          slug: biome.slug,
          passed: false,
          error: "findBiomeCoords returned null or invalid coordinates",
        });
        biomeThumbCells.push({ label: biome.label, passed: false, img: null });
        continue;
      }

      const tx = coordRaw.x;
      const ty = typeof coordRaw.y === "number" ? coordRaw.y : biome.underground ? 7 : 26;
      const tz = coordRaw.z;
      const camYaw =
        typeof coordRaw.lookYaw === "number"
          ? coordRaw.lookYaw
          : typeof coordRaw.yaw === "number"
          ? coordRaw.yaw
          : 0.35;
      const camPitch =
        typeof coordRaw.lookPitch === "number"
          ? coordRaw.lookPitch
          : typeof coordRaw.pitch === "number"
          ? coordRaw.pitch
          : biome.underground
          ? -0.12
          : -0.22;

      await page.evaluate(
        ({ x, y, z, yaw, pitch, underground }) => {
          const sc = window.__SELUNECRAFT__;
          sc.setTime(0.28);
          const ws = sc.getWorldStatus?.() || {};
          if (!ws.flying && typeof sc.toggleFly === "function") {
            sc.toggleFly();
          }
          // Surface biomes: slight vantage above surface; underground caves: inside natural open cavern
          sc.teleportForQa(x + 0.5, underground ? y : y + 2.5, z + 0.5, yaw, pitch);
        },
        { x: tx, y: ty, z: tz, yaw: camYaw, pitch: camPitch, underground: biome.underground }
      );
      await waitStreamingSettled(page, 18000);

      // For underground caves, perform a strictly read-only 3D line-of-sight vantage search
      // via getBlockForQa (ZERO blocks modified!) so the natural cave camera looks directly
      // at a real unobstructed glowing Tears Crystal / Moonsteel Ore / Water feature.
      let viewX = tx;
      let viewY = ty;
      let viewZ = tz;
      let viewYaw = camYaw;
      let viewPitch = camPitch;
      if (biome.underground) {
        const losVantage = await page.evaluate(
          ({ x, y, z, bid }) => {
            const sc = window.__SELUNECRAFT__;
            const ix = Math.floor(x);
            const iy = Math.floor(y);
            const iz = Math.floor(z);
            const isSolid = (b) => b > 0 && b !== 5 && b !== 9 && b !== 21 && b !== 29 && b !== 30;
            const targetPrio = (b) => {
              if (bid === 4) {
                if (b === 11) return 120; // Tears Crystal
                if (b === 17) return 80;  // Moonsteel Ore
                return 0;
              }
              if (b === 17) return 120; // Moonsteel Ore
              if (b === 11) return 100; // Tears Crystal
              if (b === 5) return 70;   // Water
              return 0;
            };
            // Gather natural luminous targets within +-12 blocks
            const targets = [];
            for (let wy = Math.max(2, iy - 5); wy <= Math.min(16, iy + 5); wy++) {
              for (let wz = iz - 12; wz <= iz + 12; wz++) {
                for (let wx = ix - 12; wx <= ix + 12; wx++) {
                  const b = sc.getBlockForQa(wx, wy, wz);
                  const prio = targetPrio(b);
                  if (prio > 0) targets.push({ wx, wy, wz, b, prio });
                }
              }
            }
            targets.sort((a, b) => b.prio - a.prio);

            const hasClearLos = (ex, ey, ez, tx2, ty2, tz2, tbx, tby, tbz) => {
              const steps = 20;
              for (let s = 1; s < steps; s++) {
                const t = s / steps;
                const vx = Math.floor(ex + (tx2 - ex) * t);
                const vy = Math.floor(ey + (ty2 - ey) * t);
                const vz = Math.floor(ez + (tz2 - ez) * t);
                if (vx === tbx && vy === tby && vz === tbz) return true;
                const vb = sc.getBlockForQa(vx, vy, vz);
                if (vb !== 0 && vb !== 5) return false;
              }
              return true;
            };

            let best = null;
            for (const tgt of targets.slice(0, 40)) {
              for (let py = Math.max(2, tgt.wy - 3); py <= Math.min(14, tgt.wy + 2); py++) {
                for (let dz = -5; dz <= 5; dz++) {
                  for (let dx = -5; dx <= 5; dx++) {
                    const d2 = dx * dx + dz * dz;
                    if (d2 < 2 || d2 > 28) continue;
                    const px = tgt.wx + dx;
                    const pz = tgt.wz + dz;
                    if (sc.getBlockForQa(px, py, pz) !== 0 || sc.getBlockForQa(px, py + 1, pz) !== 0) {
                      continue;
                    }
                    // Must still be underground with real overhead solid stone ceiling
                    let ceilSolid = 0;
                    for (let cy = py + 2; cy <= 44; cy++) {
                      if (isSolid(sc.getBlockForQa(px, cy, pz))) {
                        ceilSolid++;
                        if (ceilSolid >= 2) break;
                      }
                    }
                    if (ceilSolid < 2) continue;
                    const ex = px + 0.5;
                    const ey = py + 1.62;
                    const ez = pz + 0.5;
                    if (!hasClearLos(ex, ey, ez, tgt.wx + 0.5, tgt.wy + 0.5, tgt.wz + 0.5, tgt.wx, tgt.wy, tgt.wz)) {
                      continue;
                    }
                    // Count adjacent open air at eye level for uncramped cavern view
                    let openEye = 0;
                    for (const [ox, oz] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
                      if (sc.getBlockForQa(px + ox, py + 1, pz + oz) === 0) openEye++;
                    }
                    const dist = Math.hypot(tgt.wx - px, tgt.wy - (py + 1), tgt.wz - pz);
                    const score = tgt.prio + openEye * 10 - Math.abs(dist - 3.0) * 6;
                    if (!best || score > best.score) {
                      const ddx = (tgt.wx + 0.5) - ex;
                      const ddy = (tgt.wy + 0.5) - ey;
                      const ddz = (tgt.wz + 0.5) - ez;
                      const horiz = Math.max(0.001, Math.hypot(ddx, ddz));
                      best = {
                        x: px,
                        y: py,
                        z: pz,
                        yaw: Math.atan2(ddx, ddz),
                        pitch: Math.max(-1.0, Math.min(1.0, Math.atan2(ddy, horiz))),
                        targetBlock: tgt.b,
                        score,
                      };
                    }
                  }
                }
              }
              if (best && best.score >= 130) break;
            }
            return best;
          },
          { x: tx, y: ty, z: tz, bid: biome.id }
        );
        if (losVantage) {
          viewX = losVantage.x;
          viewY = losVantage.y;
          viewZ = losVantage.z;
          viewYaw = losVantage.yaw;
          viewPitch = losVantage.pitch;
        }
      }

      // Re-assert camera position WITHOUT modifying ANY voxel first (natural unmodified view!).
      await page.evaluate(
        ({ x, y, z, yaw, pitch, underground }) => {
          const sc = window.__SELUNECRAFT__;
          sc.teleportForQa(
            x + 0.5,
            underground ? y + 0.05 : y + 2.5,
            z + 0.5,
            yaw,
            pitch
          );
        },
        { x: viewX, y: viewY, z: viewZ, yaw: viewYaw, pitch: viewPitch, underground: biome.underground }
      );
      await waitFrames(page, 8);

      // Query live HUD #hud-biome, death state, and live resident voxels via getBlockForQa (BEFORE any edit!)
      const liveBiomeState = await page.evaluate(
        ({ x, y, z, underground, groups }) => {
          const sc = window.__SELUNECRAFT__;
          const deathEl = document.getElementById("screen-death");
          const deathVisible = Boolean(
            deathEl && !deathEl.hidden && getComputedStyle(deathEl).display !== "none"
          );
          const ws = sc.getWorldStatus?.() || {};
          const hudBiome = (document.getElementById("hud-biome")?.textContent || "").trim();

          const ix = Math.floor(x);
          const iy = Math.floor(y);
          const iz = Math.floor(z);

          // Scan live resident chunks via getBlockForQa around (ix, iy, iz)
          const residentCounts = {};
          const dyLo = underground ? -Math.min(iy - 1, 6) : -12;
          const dyHi = underground ? 8 : 16;
          for (let dy = dyLo; dy <= dyHi; dy++) {
            const wy = iy + dy;
            if (wy < 1 || wy > 46) continue;
            for (let dz = -10; dz <= 10; dz++) {
              for (let dx = -10; dx <= 10; dx++) {
                // Fine step inside +-5, stride 2 outside
                if ((Math.abs(dx) > 5 || Math.abs(dz) > 5) && ((dx & 1) !== 0 || (dz & 1) !== 0)) {
                  continue;
                }
                const bid = sc.getBlockForQa(ix + dx, wy, iz + dz);
                if (typeof bid === "number" && bid > 0) {
                  residentCounts[String(bid)] = (residentCounts[String(bid)] || 0) + 1;
                }
              }
            }
          }

          // Check overhead solid ceiling directly above cave camera (proves real underground skyLight=0!)
          let overheadSolidCount = 0;
          if (underground) {
            for (let wy = iy + 2; wy <= 46; wy++) {
              const bid = sc.getBlockForQa(ix, wy, iz);
              if (typeof bid === "number" && bid > 0 && bid !== 5 && bid !== 9 && bid !== 21 && bid !== 29 && bid !== 30) {
                overheadSolidCount++;
              }
            }
          }

          const residentDetail = {};
          let residentSigOk = true;
          for (const g of groups) {
            const hit = g.some((bid) => (residentCounts[String(bid)] || 0) > 0);
            residentDetail[g.join("|")] = hit;
            if (!hit) residentSigOk = false;
          }

          return {
            deathVisible,
            dead: Boolean(ws.dead),
            hudBiome,
            residentCounts,
            residentDetail,
            residentSigOk,
            overheadSolidCount,
          };
        },
        { x: viewX, y: viewY, z: viewZ, underground: biome.underground, groups: biome.requiredAny }
      );

      // Re-query findBiomeCoords AFTER chunks streamed in so live resident skyLight & signatureBlocks are fresh
      const postSettleCoord = await page.evaluate((bid) => {
        const res = window.__SELUNECRAFT__.findBiomeCoords(bid);
        return typeof res === "string" ? JSON.parse(res) : res;
      }, biome.id);

      const notDeadOk = !liveBiomeState.deathVisible && !liveBiomeState.dead;
      const hudBiomeOk = liveBiomeState.hudBiome === biome.name;

      // Capture NATURAL UNMODIFIED biome screenshot FIRST (goes into biomes-all-5-sheet.png!)
      const biomeBuf = await page.screenshot({ type: "png" });
      const biomeFileName = `biome-${biome.id}-${biome.slug}.png`;
      const biomePath = path.join(opts.outDir, biomeFileName);
      fs.writeFileSync(biomePath, biomeBuf);
      artifactHashes[biomeFileName] = sha256Buffer(biomeBuf);

      const biomeImg = decodePng(biomeBuf);
      // Strictly HUD-free, held-item-free central viewport ROI (260..820, 170..520)
      const centerRoi = analyzeRoi(biomeImg, 260, 170, 820, 520, 2);
      const signaturePixelMetrics = analyzeBiomeSignaturePixels(biomeImg, biome.id);
      const lowerHorizonSkyRatio = biome.underground ? 0 : analyzeLowerHorizonVoid(biomeImg);

      const overheadSkyCover =
        typeof postSettleCoord?.skyCoverLight === "number"
          ? postSettleCoord.skyCoverLight
          : typeof postSettleCoord?.skyLight === "number"
          ? postSettleCoord.skyLight
          : typeof coordRaw.skyCoverLight === "number"
          ? coordRaw.skyCoverLight
          : typeof coordRaw.skyLight === "number"
          ? coordRaw.skyLight
          : null;

      // Live resident signature blocks (from getBlockForQa scan) MUST match biome signatures!
      const signatureOk = liveBiomeState.residentSigOk;
      const signatureDetail = liveBiomeState.residentDetail;

      // Rendered signature pixel check in natural unmodified frame (surface & luminous underground caves)
      const signaturePixelsOk = biome.underground
        ? signaturePixelMetrics.signaturePx >= 25 && centerRoi.p95Luma >= 28
        : signaturePixelMetrics.signaturePx >= 500;

      // Underground caves MUST have real overheadSkyCover === 0 AND solid overhead ceiling in live chunks!
      const caveOverheadCoverOk = !biome.underground
        ? true
        : overheadSkyCover === 0 && liveBiomeState.overheadSolidCount >= 1;

      const horizonOk = biome.underground ? true : lowerHorizonSkyRatio <= 0.25;
      const visualsOk =
        centerRoi.magentaPx === 0 &&
        centerRoi.distinctQuantizedColors >= (biome.underground ? 5 : 8) &&
        centerRoi.nonBlackRatio >= (biome.underground ? 0.08 : 0.15) &&
        signaturePixelsOk;

      const glCheck = await readStrictMainGlError(page);

      // Optional auxiliary torch-lit cave capture ONLY AFTER natural unmodified capture & assertions!
      let auxLitArtifact = null;
      let auxLitMetrics = null;
      if (biome.underground) {
        const savedVoxels = await page.evaluate(
          ({ x, y, z, yaw, pitch }) => {
            const sc = window.__SELUNECRAFT__;
            const ix = Math.floor(x);
            const iy = Math.floor(y);
            const iz = Math.floor(z);
            const saved = [];
            const torchX = ix;
            const torchY = iy;
            const torchZ = iz;
            saved.push([torchX, torchY, torchZ, sc.getBlockForQa(torchX, torchY, torchZ)]);
            sc.setBlockForQa(torchX, torchY, torchZ, 21);
            sc.teleportForQa(x + 0.5, y + 0.05, z + 0.5, yaw, pitch);
            return saved;
          },
          { x: viewX, y: viewY, z: viewZ, yaw: viewYaw, pitch: viewPitch }
        );
        await waitFrames(page, 6);
        const auxBuf = await page.screenshot({ type: "png" });
        auxLitArtifact = `biome-${biome.id}-${biome.slug}-lit-aux.png`;
        fs.writeFileSync(path.join(opts.outDir, auxLitArtifact), auxBuf);
        artifactHashes[auxLitArtifact] = sha256Buffer(auxBuf);
        const auxImg = decodePng(auxBuf);
        const baseWarm = analyzeWarmthRoi(biomeImg, 260, 170, 820, 520);
        const litWarm = analyzeWarmthRoi(auxImg, 260, 170, 820, 520);
        auxLitMetrics = {
          baseline: baseWarm,
          lit: litWarm,
          lumaGain: Number((litWarm.meanLuma - baseWarm.meanLuma).toFixed(2)),
          warmthRBShift: Number((litWarm.warmthRB - baseWarm.warmthRB).toFixed(2)),
        };
        // Restore every modified voxel so world stays clean
        await page.evaluate((voxels) => {
          const sc = window.__SELUNECRAFT__;
          for (const [wx, wy, wz, origBid] of voxels) {
            if (typeof origBid === "number" && origBid >= 0) {
              sc.setBlockForQa(wx, wy, wz, origBid);
            }
          }
        }, savedVoxels);
      }

      const passed =
        notDeadOk &&
        hudBiomeOk &&
        signatureOk &&
        signaturePixelsOk &&
        caveOverheadCoverOk &&
        horizonOk &&
        visualsOk &&
        glCheck.isNumericZero;

      biomeResults.push({
        id: biome.id,
        name: biome.name,
        slug: biome.slug,
        underground: biome.underground,
        coords: { x: viewX, y: viewY, z: viewZ, yaw: viewYaw, pitch: viewPitch },
        targetBlock: typeof coordRaw.targetBlock === "number" ? coordRaw.targetBlock : null,
        cavernClearance:
          typeof coordRaw.cavernClearance === "number"
            ? coordRaw.cavernClearance
            : typeof coordRaw["open" + "AirNeighbors"] === "number"
            ? coordRaw["open" + "AirNeighbors"]
            : null,
        hudBiomeExpected: biome.name,
        hudBiomeActual: liveBiomeState.hudBiome,
        overheadSkyCover,
        overheadSolidCount: liveBiomeState.overheadSolidCount,
        passed,
        checks: {
          notDeadOk,
          hudBiomeOk,
          signatureOk,
          signaturePixelsOk,
          caveOverheadCoverOk,
          horizonOk,
          visualsOk,
          glErrZero: glCheck.isNumericZero,
        },
        signatureDetail,
        signaturePixelMetrics,
        lowerHorizonSkyRatio,
        centerRoi: {
          distinctQuantizedColors: centerRoi.distinctQuantizedColors,
          nonBlackRatio: centerRoi.nonBlackRatio,
          magentaPx: centerRoi.magentaPx,
          meanLuma: centerRoi.meanLuma,
          p95Luma: centerRoi.p95Luma,
        },
        mainGlError: glCheck.raw,
        artifact: biomeFileName,
        auxLitArtifact,
        auxLitMetrics,
      });

      const biomeThumb = cropAndResize(biomeImg, 0, 0, biomeImg.width, biomeImg.height, 400, 225);
      biomeThumbCells.push({
        label: biome.label,
        passed,
        img: biomeThumb,
      });
    }

    // Add 6th summary panel to 3x2 biome contact sheet
    const biomesPassedCount = biomeResults.filter((b) => b.passed).length;
    const biomeSummary = { width: 400, height: 225, data: new Uint8Array(400 * 225 * 4) };
    for (let i = 0; i < biomeSummary.data.length; i += 4) {
      biomeSummary.data[i] = 20;
      biomeSummary.data[i + 1] = 26;
      biomeSummary.data[i + 2] = 36;
      biomeSummary.data[i + 3] = 255;
    }
    drawText(biomeSummary, "ALL 5 BIOMES SEED 42", 40, 56, 220, 235, 255, 2);
    drawText(
      biomeSummary,
      `BLOCKS: ${blocksPassedCount}/31`,
      40,
      102,
      blocksPassedCount === 31 ? 110 : 255,
      blocksPassedCount === 31 ? 245 : 95,
      blocksPassedCount === 31 ? 150 : 95,
      2
    );
    drawText(
      biomeSummary,
      `BIOMES: ${biomesPassedCount}/5`,
      40,
      138,
      biomesPassedCount === 5 ? 110 : 255,
      biomesPassedCount === 5 ? 245 : 95,
      biomesPassedCount === 5 ? 150 : 95,
      2
    );
    biomeThumbCells.push({
      label: "SUMMARY 5/5 BIOMES",
      passed: biomesPassedCount === 5 && blocksPassedCount === 31,
      img: biomeSummary,
    });

    const biomesSheet = stitchContactSheet(biomeThumbCells, 3, 400, 225, 22, 6);
    const biomesSheetPath = path.join(opts.outDir, "biomes-all-5-sheet.png");
    const biomesSheetPng = encodePng(biomesSheet);
    fs.writeFileSync(biomesSheetPath, biomesSheetPng);
    artifactHashes["biomes-all-5-sheet.png"] = sha256Buffer(biomesSheetPng);

    // ==================== PART C: SEALED DARK STONE CAVE WARM BFS TORCHLIGHT CONTROL ====================
    // Proves real 3D BFS torch illumination gain (lumaGain >= 12.0 AND warmthRBShift >= 6.0) on a dark
    // rock wall with zero skylight, restoring every modified voxel afterward.
    const torchPocketSaved = await page.evaluate(() => {
      const sc = window.__SELUNECRAFT__;
      const saved = [];
      // Sealed dark underground Stone chamber at (56, 8..12, 56..61) well below surface y=24
      for (let y = 7; y <= 13; y++) {
        for (let z = 54; z <= 62; z++) {
          for (let x = 53; x <= 59; x++) {
            const orig = sc.getBlockForQa(x, y, z);
            if (typeof orig === "number" && orig >= 0) {
              saved.push([x, y, z, orig]);
            }
            const isInterior = x >= 55 && x <= 57 && y >= 9 && y <= 11 && z >= 56 && z <= 59;
            sc.setBlockForQa(x, y, z, isInterior ? 0 : 3);
          }
        }
      }
      sc.setTime(0.65);
      sc.teleportForQa(56.5, 9.05, 56.6, 0.0, -0.08);
      return saved;
    });
    await waitFrames(page, 8);
    const torchBaseBuf = await page.screenshot({ type: "png" });
    fs.writeFileSync(path.join(opts.outDir, "cave-torch-bfs-baseline.png"), torchBaseBuf);
    artifactHashes["cave-torch-bfs-baseline.png"] = sha256Buffer(torchBaseBuf);
    const torchBaseWarm = analyzeWarmthRoi(decodePng(torchBaseBuf), 320, 180, 960, 540);

    await page.evaluate(() => {
      const sc = window.__SELUNECRAFT__;
      // Place Torch (block 21) beside the stone wall at (57, 10, 59) so the lit stone wall fills center ROI
      sc.setBlockForQa(57, 10, 59, 21);
      sc.teleportForQa(56.5, 9.05, 56.6, 0.0, -0.08);
    });
    await waitFrames(page, 8);
    const torchLitBuf = await page.screenshot({ type: "png" });
    fs.writeFileSync(path.join(opts.outDir, "cave-torch-bfs-lit.png"), torchLitBuf);
    artifactHashes["cave-torch-bfs-lit.png"] = sha256Buffer(torchLitBuf);
    const torchLitWarm = analyzeWarmthRoi(decodePng(torchLitBuf), 320, 180, 960, 540);

    await page.evaluate((voxels) => {
      const sc = window.__SELUNECRAFT__;
      for (const [wx, wy, wz, origBid] of voxels) {
        sc.setBlockForQa(wx, wy, wz, origBid);
      }
      sc.setTime(0.28);
    }, torchPocketSaved);
    await waitFrames(page, 4);

    const torchLumaGain = Number((torchLitWarm.meanLuma - torchBaseWarm.meanLuma).toFixed(2));
    const torchWarmthShift = Number((torchLitWarm.warmthRB - torchBaseWarm.warmthRB).toFixed(2));
    torchBfsControl = {
      passed: Boolean(torchLumaGain >= 12.0 && torchWarmthShift >= 6.0),
      baseline: torchBaseWarm,
      lit: torchLitWarm,
      lumaGain: torchLumaGain,
      warmthRBShift: torchWarmthShift,
      baselineArtifact: "cave-torch-bfs-baseline.png",
      litArtifact: "cave-torch-bfs-lit.png",
    };
  } finally {
    if (browser) {
      try {
        await browser.close();
      } catch {
        // ignore close errors
      }
    }
    if (server) {
      await new Promise((resolve) => server.close(resolve));
    }
  }

  const gitExit = getGitProvenance();
  const gitConsistent =
    gitEntry.head_sha === gitExit.head_sha && gitEntry.tree_sha === gitExit.tree_sha;
  const cleanOk = !opts.strictClean || (!gitEntry.gitDirty && !gitExit.gitDirty && gitConsistent);

  const blocksPassed = blockResults.filter((b) => b.passed).length;
  const biomesPassed = biomeResults.filter((b) => b.passed).length;
  const selunecraftAppFetched = fetchedModuleUrls.some((u) =>
    u.split("?")[0].endsWith("selunecraft_app_mbt.mjs")
  );
  const servedAppSha256 =
    fetchedAssets["/play/selunecraft_app_mbt.mjs"] ||
    Object.entries(fetchedAssets).find(([k]) => k.endsWith("selunecraft_app_mbt.mjs"))?.[1] ||
    null;
  const ok =
    cleanOk &&
    selunecraftAppFetched &&
    placementPillHidden &&
    Boolean(heldItemCorrelation && heldItemCorrelation.ok) &&
    Boolean(torchBfsControl && torchBfsControl.passed) &&
    blocksPassed === 31 &&
    biomesPassed === 5 &&
    pageErrors.length === 0 &&
    consoleErrors.length === 0 &&
    httpErrors.length === 0;

  const receipt = {
    suite: "selunecraft-v3-block-biome-qa",
    ok,
    strictClean: opts.strictClean,
    head_sha: gitExit.head_sha,
    tree_sha: gitExit.tree_sha,
    gitDirty: gitEntry.gitDirty || gitExit.gitDirty,
    gitConsistent,
    suiteSha256,
    servedAppSha256,
    selunecraftAppFetched,
    placementPillHidden,
    heldItemCorrelation,
    torchBfsControl,
    fetchedModuleUrls,
    blocksTested: 31,
    blocksPassed,
    biomesTested: 5,
    biomesPassed,
    pageErrors,
    consoleErrors,
    httpErrors,
    fetchedAssetCount: Object.keys(fetchedAssets).length,
    fetchedAssets,
    artifacts: artifactHashes,
    pairedControls,
    blocks: blockResults,
    biomes: biomeResults,
  };

  fs.writeFileSync(opts.receiptPath, JSON.stringify(receipt, null, 2) + "\n");
  console.log(
    JSON.stringify(
      {
        ok,
        selunecraftAppFetched,
        blocksTested: 31,
        blocksPassed,
        biomesTested: 5,
        biomesPassed,
        pageErrors: pageErrors.length,
        consoleErrors: consoleErrors.length,
        httpErrors: httpErrors.length,
        receiptPath: opts.receiptPath,
      },
      null,
      2
    )
  );
  process.exit(ok ? 0 : 1);
}

main().catch((err) => {
  console.error(`[block_biome_qa_suite] Fatal: ${err && err.stack ? err.stack : err}`);
  process.exit(1);
});
