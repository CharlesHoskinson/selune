#!/usr/bin/env node
// Live Strict-CSP Chromium + Offline `file://` Bundler Verification for `libs/jenevelle/runtime`.
// Verifies A1-A9 end-to-end:
// - Pure-JS FIPS 180-4 SHA-256 parity, math utilities, and JenevelleOrbitController (>300ms decay + snap)
// - A1: HiDPI devicePixelRatio=2 backing store + full multi-FBO dynamic resize
// - A2: GPU-prefiltered 256px / 8-mip (maxMip=7) Studio Room PMREM + setEnvironmentEquirect HDR input
// - A3: Depth+View-Normal prepass + Horizon-Based GTAO A/B (crevice darkening + open face <2% delta)
// - A4: Planar floor reflection visibility + obsidian floor median luminance <8% + zero horizon seam + fitted PCSS
// - A5: Screen-space mipped transmission + KHR_materials_volume Beer-Lambert displacement & tint behind 1.52-IOR slab
// - A6: Premultiplied luminance-capped flows (<0.5% white clipping even under stacked high emissive) + restrained bloom
// - A7: 3D atmospheric depth haze split A/B delta on symmetric far props
// - A8: Post-tonemap FXAA 3.11 enabled by default with verified A/B delta
// - Native MoonBit v5_parallax UBO interop + offline `file://` bundle_file_demo.mjs smoke test.

import crypto from "node:crypto";
import fs from "node:fs";
import http from "node:http";
import os from "node:os";
import path from "node:path";
import zlib from "node:zlib";
import { execFileSync } from "node:child_process";
import { fileURLToPath, pathToFileURL } from "node:url";

import {
  JenevelleOrbitController,
  float32ToFloat16,
  mat4Invert,
  mat4LookAt,
  mat4Multiply,
  mat4Perspective,
  projectLocalAabb,
  sha256Hex,
  sha256HexSync,
  toRationalStr,
} from "./index.mjs";

const __filename = fileURLToPath(import.meta.url);
const RUNTIME_DIR = path.dirname(__filename);
const BUNDLER_PATH =
  process.env.JENEVELLE_BUNDLER_PATH ||
  path.join(
    os.homedir(),
    "workflowskills/skills/animation-demo/scripts/bundle_file_demo.mjs",
  );
const STRICT_CSP =
  "default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; style-src 'self'; img-src 'self'";

const PLAYWRIGHT_CANDIDATES = [
  process.env.PLAYWRIGHT_CORE_PATH || "",
  "playwright",
  "playwright-core",
  path.join(os.homedir(), ".local/share/uv/tools/pixelrag/lib/python3.12/site-packages/playwright/driver/package/index.mjs"),
  path.join(os.homedir(), ".local/share/uv/tools/scrapling/lib/python3.12/site-packages/playwright/driver/package/index.mjs"),
  path.join(os.homedir(), ".local/share/playwright/node_modules/playwright/index.js"),
  "/usr/lib/node_modules/playwright/index.js",
  "/usr/local/lib/node_modules/playwright/index.js",
  path.join(os.homedir(), "node_modules/playwright/index.js"),
  path.join(os.homedir(), "code/selune/node_modules/playwright/index.js"),
].filter(Boolean);

function resolveChromiumExecutable(pw) {
  try {
    const p = pw.chromium.executablePath();
    if (p && fs.existsSync(p)) return p;
  } catch (_) {
    // Fall through to cache scan.
  }
  const cacheDir = path.join(os.homedir(), ".cache/ms-playwright");
  if (fs.existsSync(cacheDir)) {
    const entries = fs
      .readdirSync(cacheDir)
      .filter((d) => d.startsWith("chromium-"))
      .sort()
      .reverse();
    for (const dir of entries) {
      for (const rel of ["chrome-linux64/chrome", "chrome-linux/chrome"]) {
        const cand = path.join(cacheDir, dir, rel);
        if (fs.existsSync(cand)) return cand;
      }
    }
  }
  return undefined;
}

async function loadPlaywright() {
  const candidates = PLAYWRIGHT_CANDIDATES.slice();
  const uvToolsDir = path.join(os.homedir(), ".local/share/uv/tools");
  if (fs.existsSync(uvToolsDir)) {
    for (const tool of fs.readdirSync(uvToolsDir)) {
      const libDir = path.join(uvToolsDir, tool, "lib");
      if (!fs.existsSync(libDir)) continue;
      for (const pyVer of fs.readdirSync(libDir)) {
        const cand = path.join(libDir, pyVer, "site-packages/playwright/driver/package/index.mjs");
        if (fs.existsSync(cand)) candidates.push(cand);
      }
    }
  }
  for (const cand of candidates) {
    try {
      const spec = cand.startsWith("/") ? pathToFileURL(cand).href : cand;
      const mod = await import(spec);
      if (mod && mod.chromium) return mod;
      if (mod && mod.default && mod.default.chromium) return mod.default;
    } catch (_) {
      // Try next candidate
    }
  }
  throw new Error("Playwright not found in standard paths");
}

function assert(cond, msg) {
  if (!cond) throw new Error(`Assertion failed: ${msg}`);
}

// --- Minimal deterministic PNG & GLB fixture builders ---

const CRC_TABLE = new Uint32Array(256);
for (let n = 0; n < 256; n += 1) {
  let c = n;
  for (let k = 0; k < 8; k += 1) {
    c = (c & 1) !== 0 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
  }
  CRC_TABLE[n] = c >>> 0;
}

function crc32(buf) {
  let c = 0xffffffff;
  for (let i = 0; i < buf.length; i += 1) {
    c = CRC_TABLE[(c ^ buf[i]) & 0xff] ^ (c >>> 8);
  }
  return (c ^ 0xffffffff) >>> 0;
}

function pngChunk(typeStr, data) {
  const len = Buffer.alloc(4);
  len.writeUInt32BE(data.length, 0);
  const type = Buffer.from(typeStr, "ascii");
  const body = Buffer.concat([type, data]);
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(body), 0);
  return Buffer.concat([len, body, crc]);
}

function encodeRgbaPng(width, height, rgba) {
  const stride = width * 4;
  const raw = Buffer.alloc((stride + 1) * height);
  for (let y = 0; y < height; y += 1) {
    raw[y * (stride + 1)] = 0;
    raw.set(rgba.subarray(y * stride, (y + 1) * stride), y * (stride + 1) + 1);
  }
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(width, 0);
  ihdr.writeUInt32BE(height, 4);
  ihdr[8] = 8;
  ihdr[9] = 6;
  ihdr[10] = 0;
  ihdr[11] = 0;
  ihdr[12] = 0;
  const idat = zlib.deflateSync(raw);
  return Buffer.concat([
    Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]),
    pngChunk("IHDR", ihdr),
    pngChunk("IDAT", idat),
    pngChunk("IEND", Buffer.alloc(0)),
  ]);
}

function makeTestBaseColorPng(size = 32) {
  const rgba = new Uint8Array(size * size * 4);
  for (let y = 0; y < size; y += 1) {
    for (let x = 0; x < size; x += 1) {
      const i = (y * size + x) * 4;
      const checker = ((x >> 2) + (y >> 2)) & 1;
      rgba[i] = checker ? 64 : 210;
      rgba[i + 1] = checker ? 132 : 178;
      rgba[i + 2] = checker ? 228 : 96;
      rgba[i + 3] = 255;
    }
  }
  return encodeRgbaPng(size, size, rgba);
}

function makeTestNormalPng(size = 32) {
  const rgba = new Uint8Array(size * size * 4);
  for (let y = 0; y < size; y += 1) {
    for (let x = 0; x < size; x += 1) {
      const i = (y * size + x) * 4;
      const nx = Math.sin((x / size) * Math.PI * 4) * 0.25;
      const ny = Math.cos((y / size) * Math.PI * 4) * 0.25;
      const nz = Math.sqrt(Math.max(0.1, 1 - nx * nx - ny * ny));
      rgba[i] = Math.round((nx * 0.5 + 0.5) * 255);
      rgba[i + 1] = Math.round((ny * 0.5 + 0.5) * 255);
      rgba[i + 2] = Math.round((nz * 0.5 + 0.5) * 255);
      rgba[i + 3] = 255;
    }
  }
  return encodeRgbaPng(size, size, rgba);
}

function makeStripedCardPng(size = 64) {
  const rgba = new Uint8Array(size * size * 4);
  for (let y = 0; y < size; y += 1) {
    for (let x = 0; x < size; x += 1) {
      const i = (y * size + x) * 4;
      const stripe = ((x >> 3) & 1) === 0;
      rgba[i] = stripe ? 245 : 22;
      rgba[i + 1] = stripe ? 245 : 22;
      rgba[i + 2] = stripe ? 245 : 26;
      rgba[i + 3] = 255;
    }
  }
  return encodeRgbaPng(size, size, rgba);
}

function buildBoxMeshData(hx, hy, hz) {
  const faces = [
    { n: [0, 0, 1], p: [[-hx, -hy, hz], [hx, -hy, hz], [hx, hy, hz], [-hx, hy, hz]] },
    { n: [0, 0, -1], p: [[hx, -hy, -hz], [-hx, -hy, -hz], [-hx, hy, -hz], [hx, hy, -hz]] },
    { n: [0, 1, 0], p: [[-hx, hy, hz], [hx, hy, hz], [hx, hy, -hz], [-hx, hy, -hz]] },
    { n: [0, -1, 0], p: [[-hx, -hy, -hz], [hx, -hy, -hz], [hx, -hy, hz], [-hx, -hy, hz]] },
    { n: [1, 0, 0], p: [[hx, -hy, hz], [hx, -hy, -hz], [hx, hy, -hz], [hx, hy, hz]] },
    { n: [-1, 0, 0], p: [[-hx, -hy, -hz], [-hx, -hy, hz], [-hx, hy, hz], [-hx, hy, -hz]] },
  ];
  const pos = [];
  const norm = [];
  const uv = [];
  const idx = [];
  let v = 0;
  for (const f of faces) {
    for (let k = 0; k < 4; k += 1) {
      pos.push(f.p[k][0], f.p[k][1], f.p[k][2]);
      norm.push(f.n[0], f.n[1], f.n[2]);
    }
    uv.push(0, 1, 1, 1, 1, 0, 0, 0);
    idx.push(v, v + 1, v + 2, v, v + 2, v + 3);
    v += 4;
  }
  return {
    positions: new Float32Array(pos),
    normals: new Float32Array(norm),
    uvs: new Float32Array(uv),
    indices: new Uint16Array(idx),
    min: [-hx, -hy, -hz],
    max: [hx, hy, hz],
  };
}

function packGlb(gltf, binBuf) {
  let jsonBuf = Buffer.from(JSON.stringify(gltf), "utf8");
  const jsonPad = (4 - (jsonBuf.length % 4)) % 4;
  if (jsonPad > 0) jsonBuf = Buffer.concat([jsonBuf, Buffer.alloc(jsonPad, 0x20)]);

  const totalLength = 12 + 8 + jsonBuf.length + 8 + binBuf.length;
  const header = Buffer.alloc(12);
  header.writeUInt32LE(0x46546c67, 0);
  header.writeUInt32LE(2, 4);
  header.writeUInt32LE(totalLength, 8);

  const jsonHdr = Buffer.alloc(8);
  jsonHdr.writeUInt32LE(jsonBuf.length, 0);
  jsonHdr.writeUInt32LE(0x4e4f534a, 4);

  const binHdr = Buffer.alloc(8);
  binHdr.writeUInt32LE(binBuf.length, 0);
  binHdr.writeUInt32LE(0x004e4942, 4);

  return Buffer.concat([header, jsonHdr, jsonBuf, binHdr, binBuf]);
}

function buildFixtureGlb() {
  const basePng = makeTestBaseColorPng(32);
  const normPng = makeTestNormalPng(32);
  const cube = buildBoxMeshData(0.72, 0.72, 0.72);
  const beacon = buildBoxMeshData(0.32, 0.32, 0.32);

  const chunks = [];
  const bufferViews = [];
  let byteOffset = 0;

  function appendView(buf, target) {
    const pad = (4 - (byteOffset % 4)) % 4;
    if (pad > 0) {
      chunks.push(Buffer.alloc(pad));
      byteOffset += pad;
    }
    const raw = Buffer.isBuffer(buf)
      ? buf
      : Buffer.from(buf.buffer, buf.byteOffset, buf.byteLength);
    const bvIndex = bufferViews.length;
    const view = { buffer: 0, byteOffset, byteLength: raw.length };
    if (target) view.target = target;
    bufferViews.push(view);
    chunks.push(raw);
    byteOffset += raw.length;
    return bvIndex;
  }

  const bvCubePos = appendView(cube.positions, 34962);
  const bvCubeNorm = appendView(cube.normals, 34962);
  const bvCubeUv = appendView(cube.uvs, 34962);
  const bvCubeIdx = appendView(cube.indices, 34963);

  const bvBeaconPos = appendView(beacon.positions, 34962);
  const bvBeaconNorm = appendView(beacon.normals, 34962);
  const bvBeaconIdx = appendView(beacon.indices, 34963);

  const bvBasePng = appendView(basePng, null);
  const bvNormPng = appendView(normPng, null);

  const padEnd = (4 - (byteOffset % 4)) % 4;
  if (padEnd > 0) chunks.push(Buffer.alloc(padEnd));
  const binBuf = Buffer.concat(chunks);

  const gltf = {
    asset: { version: "2.0", generator: "jenevelle-runtime-test" },
    extensionsUsed: [
      "KHR_materials_emissive_strength",
      "KHR_materials_clearcoat",
      "KHR_materials_transmission",
      "KHR_materials_volume",
      "KHR_materials_ior",
    ],
    scene: 0,
    scenes: [{ nodes: [0] }],
    nodes: [
      { name: "pedestal", mesh: 0, translation: [0, 0.72, 0], children: [1, 2] },
      { name: "hdr_beacon", mesh: 1, translation: [0, 1.15, 0] },
      { name: "glass_cap", mesh: 1, translation: [1.35, 0.1, 0.25] },
    ],
    meshes: [
      {
        name: "pedestal_mesh",
        primitives: [{ attributes: { POSITION: 0, NORMAL: 1, TEXCOORD_0: 2 }, indices: 3, material: 0 }],
      },
      {
        name: "beacon_mesh",
        primitives: [{ attributes: { POSITION: 4, NORMAL: 5 }, indices: 6, material: 1 }],
      },
    ],
    materials: [
      {
        name: "textured_clearcoat_metal",
        pbrMetallicRoughness: {
          baseColorFactor: [1, 1, 1, 1],
          baseColorTexture: { index: 0 },
          metallicFactor: 0.45,
          roughnessFactor: 0.32,
        },
        normalTexture: { index: 1, scale: 1.0 },
        extensions: {
          KHR_materials_clearcoat: { clearcoatFactor: 0.72, clearcoatRoughnessFactor: 0.12 },
        },
      },
      {
        name: "hdr_emissive_beacon",
        pbrMetallicRoughness: {
          baseColorFactor: [0.35, 0.85, 1.0, 1.0],
          metallicFactor: 0.1,
          roughnessFactor: 0.2,
        },
        emissiveFactor: [0.45, 0.88, 1.0],
        extensions: {
          KHR_materials_emissive_strength: { emissiveStrength: 5.5 },
          KHR_materials_transmission: { transmissionFactor: 0.25 },
          KHR_materials_volume: {
            thicknessFactor: 0.45,
            attenuationColor: [0.55, 0.88, 1.0],
            attenuationDistance: 1.2,
          },
          KHR_materials_ior: { ior: 1.5 },
        },
      },
    ],
    textures: [{ sampler: 0, source: 0 }, { sampler: 0, source: 1 }],
    samplers: [{ magFilter: 9729, minFilter: 9987, wrapS: 10497, wrapT: 10497 }],
    images: [
      { bufferView: bvBasePng, mimeType: "image/png" },
      { bufferView: bvNormPng, mimeType: "image/png" },
    ],
    accessors: [
      { bufferView: bvCubePos, componentType: 5126, count: 24, type: "VEC3", min: cube.min, max: cube.max },
      { bufferView: bvCubeNorm, componentType: 5126, count: 24, type: "VEC3" },
      { bufferView: bvCubeUv, componentType: 5126, count: 24, type: "VEC2" },
      { bufferView: bvCubeIdx, componentType: 5123, count: 36, type: "SCALAR" },
      { bufferView: bvBeaconPos, componentType: 5126, count: 24, type: "VEC3", min: beacon.min, max: beacon.max },
      { bufferView: bvBeaconNorm, componentType: 5126, count: 24, type: "VEC3" },
      { bufferView: bvBeaconIdx, componentType: 5123, count: 36, type: "SCALAR" },
    ],
    bufferViews,
    buffers: [{ byteLength: binBuf.length }],
  };
  return packGlb(gltf, binBuf);
}

// Multi-purpose verification GLB with separate toggleable nodes for:
// - striped_card (opaque striped background card)
// - glass_slab (1.52-IOR KHR_materials_transmission + KHR_materials_volume slab)
// - matte_box (unit matte plaster cube for GTAO corner/open face, haze split, & PCSS rod)
// - gold_box (polished gold cube for 256px PMREM & equirect HDR test)
// - bright_pillar (tall bright emissive-lit pillar for planar floor reflection)
function buildVerificationPackGlb() {
  const stripePng = makeStripedCardPng(64);
  const card = buildBoxMeshData(1.6, 1.1, 0.05);
  const slab = buildBoxMeshData(0.95, 0.85, 0.14);
  const unit = buildBoxMeshData(0.5, 0.5, 0.5);

  const chunks = [];
  const bufferViews = [];
  let byteOffset = 0;

  function appendView(buf, target) {
    const pad = (4 - (byteOffset % 4)) % 4;
    if (pad > 0) {
      chunks.push(Buffer.alloc(pad));
      byteOffset += pad;
    }
    const raw = Buffer.isBuffer(buf)
      ? buf
      : Buffer.from(buf.buffer, buf.byteOffset, buf.byteLength);
    const bvIndex = bufferViews.length;
    const view = { buffer: 0, byteOffset, byteLength: raw.length };
    if (target) view.target = target;
    bufferViews.push(view);
    chunks.push(raw);
    byteOffset += raw.length;
    return bvIndex;
  }

  const bvCardPos = appendView(card.positions, 34962);
  const bvCardNorm = appendView(card.normals, 34962);
  const bvCardUv = appendView(card.uvs, 34962);
  const bvCardIdx = appendView(card.indices, 34963);

  const bvSlabPos = appendView(slab.positions, 34962);
  const bvSlabNorm = appendView(slab.normals, 34962);
  const bvSlabIdx = appendView(slab.indices, 34963);

  const bvUnitPos = appendView(unit.positions, 34962);
  const bvUnitNorm = appendView(unit.normals, 34962);
  const bvUnitIdx = appendView(unit.indices, 34963);

  const bvStripePng = appendView(stripePng, null);

  const padEnd = (4 - (byteOffset % 4)) % 4;
  if (padEnd > 0) chunks.push(Buffer.alloc(padEnd));
  const binBuf = Buffer.concat(chunks);

  const gltf = {
    asset: { version: "2.0", generator: "jenevelle-runtime-verif" },
    extensionsUsed: [
      "KHR_materials_transmission",
      "KHR_materials_volume",
      "KHR_materials_ior",
      "KHR_materials_emissive_strength",
    ],
    scene: 0,
    scenes: [{ nodes: [0, 1, 2, 3, 4] }],
    nodes: [
      { name: "striped_card", mesh: 0 },
      { name: "glass_slab", mesh: 1 },
      { name: "matte_box", mesh: 2 },
      { name: "gold_box", mesh: 3 },
      { name: "bright_pillar", mesh: 4 },
    ],
    meshes: [
      {
        name: "card_mesh",
        primitives: [{ attributes: { POSITION: 0, NORMAL: 1, TEXCOORD_0: 2 }, indices: 3, material: 0 }],
      },
      {
        name: "slab_mesh",
        primitives: [{ attributes: { POSITION: 4, NORMAL: 5 }, indices: 6, material: 1 }],
      },
      {
        name: "matte_mesh",
        primitives: [{ attributes: { POSITION: 7, NORMAL: 8 }, indices: 9, material: 2 }],
      },
      {
        name: "gold_mesh",
        primitives: [{ attributes: { POSITION: 7, NORMAL: 8 }, indices: 9, material: 3 }],
      },
      {
        name: "pillar_mesh",
        primitives: [{ attributes: { POSITION: 7, NORMAL: 8 }, indices: 9, material: 4 }],
      },
    ],
    materials: [
      {
        name: "striped_emissive_card",
        pbrMetallicRoughness: {
          baseColorFactor: [1, 1, 1, 1],
          baseColorTexture: { index: 0 },
          metallicFactor: 0.0,
          roughnessFactor: 0.9,
        },
        emissiveFactor: [0.65, 0.65, 0.65],
        emissiveTexture: { index: 0 },
      },
      {
        name: "refractive_glass_slab",
        pbrMetallicRoughness: {
          baseColorFactor: [0.96, 0.98, 1.0, 1.0],
          metallicFactor: 0.0,
          roughnessFactor: 0.14,
        },
        extensions: {
          KHR_materials_transmission: { transmissionFactor: 1.0 },
          KHR_materials_volume: {
            thicknessFactor: 0.90,
            attenuationColor: [0.16, 0.78, 1.0],
            attenuationDistance: 0.70,
          },
          KHR_materials_ior: { ior: 1.52 },
        },
      },
      {
        name: "matte_plaster",
        pbrMetallicRoughness: {
          baseColorFactor: [0.82, 0.84, 0.88, 1.0],
          metallicFactor: 0.0,
          roughnessFactor: 0.88,
        },
      },
      {
        name: "polished_gold",
        pbrMetallicRoughness: {
          baseColorFactor: [0.98, 0.78, 0.34, 1.0],
          metallicFactor: 1.0,
          roughnessFactor: 0.12,
        },
      },
      {
        name: "bright_beacon_pillar",
        pbrMetallicRoughness: {
          baseColorFactor: [0.95, 0.82, 0.45, 1.0],
          metallicFactor: 0.2,
          roughnessFactor: 0.3,
        },
        emissiveFactor: [0.95, 0.72, 0.28],
        extensions: {
          KHR_materials_emissive_strength: { emissiveStrength: 1.8 },
        },
      },
    ],
    textures: [{ sampler: 0, source: 0 }],
    samplers: [{ magFilter: 9729, minFilter: 9987, wrapS: 10497, wrapT: 10497 }],
    images: [{ bufferView: bvStripePng, mimeType: "image/png" }],
    accessors: [
      { bufferView: bvCardPos, componentType: 5126, count: 24, type: "VEC3", min: card.min, max: card.max },
      { bufferView: bvCardNorm, componentType: 5126, count: 24, type: "VEC3" },
      { bufferView: bvCardUv, componentType: 5126, count: 24, type: "VEC2" },
      { bufferView: bvCardIdx, componentType: 5123, count: 36, type: "SCALAR" },
      { bufferView: bvSlabPos, componentType: 5126, count: 24, type: "VEC3", min: slab.min, max: slab.max },
      { bufferView: bvSlabNorm, componentType: 5126, count: 24, type: "VEC3" },
      { bufferView: bvSlabIdx, componentType: 5123, count: 36, type: "SCALAR" },
      { bufferView: bvUnitPos, componentType: 5126, count: 24, type: "VEC3", min: unit.min, max: unit.max },
      { bufferView: bvUnitNorm, componentType: 5126, count: 24, type: "VEC3" },
      { bufferView: bvUnitIdx, componentType: 5123, count: 36, type: "SCALAR" },
    ],
    bufferViews,
    buffers: [{ byteLength: binBuf.length }],
  };
  return packGlb(gltf, binBuf);
}

function runUnitChecks() {
  // 1. Pure-JS FIPS 180-4 SHA-256 parity against Node crypto.
  const samples = [
    "",
    "abc",
    "jenevelle-v5-turnkey-runtime-sha256",
    new Uint8Array(1024).map((_, i) => (i * 37) & 0xff),
  ];
  for (const s of samples) {
    const expected = crypto.createHash("sha256").update(s).digest("hex");
    const got = sha256HexSync(s);
    assert(got === expected, `sha256HexSync mismatch: expected ${expected}, got ${got}`);
  }

  // 2. IEEE-754 binary16 checks.
  assert(float32ToFloat16(0) === 0x0000, "f16(0)");
  assert(float32ToFloat16(1.0) === 0x3c00, "f16(1.0)");
  assert(float32ToFloat16(-2.0) === 0xc000, "f16(-2.0)");
  assert(float32ToFloat16(0.5) === 0x3800, "f16(0.5)");

  // 3. Matrix inversion & AABB screen projection checks.
  const view = mat4LookAt([0, 2, 5], [0, 0, 0], [0, 1, 0]);
  const proj = mat4Perspective(Math.PI / 4, 16 / 9, 0.1, 100);
  const invProj = mat4Invert(proj);
  assert(invProj !== null, "mat4Invert(proj) failed");
  const idCheck = mat4Multiply(proj, invProj);
  assert(Math.abs(idCheck[0] - 1) < 1e-5 && Math.abs(idCheck[15] - 1) < 1e-5, "proj * invProj != I");

  const vp = mat4Multiply(proj, view);
  const bbox = projectLocalAabb([-1, -1, -1], [1, 1, 1], vp, 1280, 720);
  assert(bbox.visible && bbox.width > 100 && bbox.height > 100, "projectLocalAabb failed");
  assert(toRationalStr(1.25, 4) === "1.25", `toRationalStr(1.25) = ${toRationalStr(1.25, 4)}`);

  // 4. A9: JenevelleOrbitController critically damped velocity decay > 300ms + snap()
  const ctrl = new JenevelleOrbitController({
    position: [0, 2.2, 6.0],
    target: [0, 0.8, 0],
    omega: 7.2,
  });
  assert(ctrl.isSettled === true, "Controller should start settled");
  ctrl.orbit(0.65, 0.18);
  ctrl.dolly(-0.25);
  ctrl.pan(0.12, 0.05);
  assert(ctrl.isSettled === false, "Controller should be active after drag");

  const dt = 1 / 60;
  let peakSpeed = 0;
  let speedAt320ms = 0;
  let decayDurationMs = 0;
  for (let frame = 1; frame <= 180; frame += 1) {
    const st = ctrl.update(dt);
    const tMs = frame * dt * 1000;
    if (st.velocity.speed > peakSpeed) peakSpeed = st.velocity.speed;
    if (Math.abs(tMs - 320) < 10) speedAt320ms = st.velocity.speed;
    if (st.velocity.speed > peakSpeed * 0.05) decayDurationMs = tMs;
  }
  assert(peakSpeed > 0.5, `Expected peak orbit speed > 0.5, got ${peakSpeed}`);
  assert(
    speedAt320ms > 0.02 && speedAt320ms < peakSpeed * 0.85,
    `Expected smooth velocity decay at 320ms, peak=${peakSpeed.toFixed(4)}, at320ms=${speedAt320ms.toFixed(4)}`,
  );
  assert(
    decayDurationMs > 300,
    `Expected velocity decay > 300ms after drag release, got ${decayDurationMs.toFixed(1)}ms`,
  );
  assert(ctrl.isSettled === true, "Expected controller to settle within 3s");

  // Eased focus move + instant snap()
  ctrl.setTargetPose({ yaw: -0.9, pitch: 0.42, distance: 4.5, target: [1, 1, 0], duration: 0.5 });
  const mid = ctrl.update(0.15);
  assert(!mid.isSettled, "Expected eased focus transition active at 150ms");
  const snapped = ctrl.snap();
  assert(snapped.isSettled === true, "Expected snap() to settle immediately");
  assert(snapped.velocity.speed === 0, "Expected snap() zero velocity");
  assert(Math.abs(snapped.distance - 4.5) < 1e-5, "Expected snap() exact target distance");

  return {
    orbitPeakSpeed: Number(peakSpeed.toFixed(3)),
    orbitSpeedAt320ms: Number(speedAt320ms.toFixed(3)),
    orbitDecayDurationMs: Number(decayDurationMs.toFixed(1)),
  };
}

const PARALLAX_VS_SRC = `#version 300 es
precision highp float;
layout(std140) uniform ParallaxFrameUniforms {
  vec4 u_frame_size_inv;
  vec4 u_sky_clip_pad;
};
layout(std140) uniform ParallaxLayerUniforms {
  vec4 u_rect_px;
  vec4 u_uv_xform;
  vec4 u_haze_params;
  vec4 u_art_bounds_repeat;
};
out vec2 v_uv;
out float v_screen_y;
void main() {
  vec2 corners[6] = vec2[6](
    vec2(0.0, 0.0), vec2(1.0, 0.0), vec2(0.0, 1.0),
    vec2(0.0, 1.0), vec2(1.0, 0.0), vec2(1.0, 1.0)
  );
  vec2 c = corners[gl_VertexID];
  vec2 px = u_rect_px.xy + c * u_rect_px.zw;
  vec2 ndc = vec2((px.x * u_frame_size_inv.z) * 2.0 - 1.0, 1.0 - (px.y * u_frame_size_inv.w) * 2.0);
  gl_Position = vec4(ndc, u_sky_clip_pad.w, 1.0);
  v_uv = u_uv_xform.xy + c * u_uv_xform.zw;
  v_screen_y = px.y;
}`;

const PARALLAX_FS_SRC = `#version 300 es
precision highp float;
layout(std140) uniform ParallaxFrameUniforms {
  vec4 u_frame_size_inv;
  vec4 u_sky_clip_pad;
};
layout(std140) uniform ParallaxLayerUniforms {
  vec4 u_rect_px;
  vec4 u_uv_xform;
  vec4 u_haze_params;
  vec4 u_art_bounds_repeat;
};
uniform sampler2D u_layer_tex;
uniform sampler2D u_sky_lut_tex;
in vec2 v_uv;
in float v_screen_y;
out vec4 fragColor;
void main() {
  vec4 src = texture(u_layer_tex, clamp(v_uv, 0.0, 1.0));
  if (src.a <= 0.0) { fragColor = vec4(0.0); return; }
  float sky_h = max(u_sky_clip_pad.x, 1.0);
  float sky_v = clamp((floor(v_screen_y) + 0.5) / sky_h, 0.0, 1.0);
  vec3 sky = texture(u_sky_lut_tex, vec2(0.5, sky_v)).rgb;
  vec3 rgb = mix(src.rgb / max(src.a, 1e-5), sky, clamp(u_haze_params.x * u_haze_params.z, 0.0, 1.0));
  fragColor = vec4(rgb * src.a, src.a);
}`;

const HARNESS_MJS = `import { JenevelleRuntime, JenevelleOrbitController, sha256Hex } from "/runtime/index.mjs";

const cspViolations = [];
document.addEventListener("securitypolicyviolation", (e) => {
  cspViolations.push({
    violatedDirective: e.violatedDirective,
    blockedURI: e.blockedURI,
    effectiveDirective: e.effectiveDirective,
  });
});

function readPixels(gl, w, h) {
  const px = new Uint8Array(w * h * 4);
  gl.bindFramebuffer(gl.FRAMEBUFFER, null);
  gl.readPixels(0, 0, w, h, gl.RGBA, gl.UNSIGNED_BYTE, px);
  return px;
}

function summarizePixels(px, w, h) {
  let nonZero = 0;
  let lumSum = 0;
  let whiteClip = 0;
  for (let i = 0; i < px.length; i += 4) {
    const r = px[i], g = px[i + 1], b = px[i + 2];
    if (r > 0 || g > 0 || b > 0) nonZero += 1;
    if (r >= 250 && g >= 250 && b >= 250) whiteClip += 1;
    lumSum += 0.2126 * r + 0.7152 * g + 0.0722 * b;
  }
  const n = w * h;
  return { nonZero, avgLum: lumSum / n, whiteClipPct: (whiteClip / n) * 100.0 };
}

// Note: gl.readPixels row y=0 is BOTTOM of screen; helper takes top-down normalized ROI [x0,y0,x1,y1].
function roiStats(px, w, h, x0f, y0f, x1f, y1f) {
  const x0 = Math.max(0, Math.floor(x0f * w));
  const x1 = Math.min(w, Math.ceil(x1f * w));
  const topY0 = Math.max(0, Math.floor(y0f * h));
  const topY1 = Math.min(h, Math.ceil(y1f * h));
  const lums = [];
  let rSum = 0, gSum = 0, bSum = 0, lumSum = 0, count = 0;
  for (let ty = topY0; ty < topY1; ty += 1) {
    const by = h - 1 - ty;
    for (let x = x0; x < x1; x += 1) {
      const i = (by * w + x) * 4;
      const r = px[i], g = px[i + 1], b = px[i + 2];
      const l = 0.2126 * r + 0.7152 * g + 0.0722 * b;
      lums.push(l);
      rSum += r; gSum += g; bSum += b; lumSum += l;
      count += 1;
    }
  }
  lums.sort((a, b) => a - b);
  const median = count > 0 ? lums[(count >> 1)] : 0;
  return {
    count,
    meanLum: count > 0 ? lumSum / count : 0,
    medianLum: median,
    meanRgb: count > 0 ? [rSum / count, gSum / count, bSum / count] : [0, 0, 0],
  };
}

function roiMad(pxA, pxB, w, h, x0f, y0f, x1f, y1f) {
  const x0 = Math.max(0, Math.floor(x0f * w));
  const x1 = Math.min(w, Math.ceil(x1f * w));
  const topY0 = Math.max(0, Math.floor(y0f * h));
  const topY1 = Math.min(h, Math.ceil(y1f * h));
  let diffSum = 0, count = 0;
  for (let ty = topY0; ty < topY1; ty += 1) {
    const by = h - 1 - ty;
    for (let x = x0; x < x1; x += 1) {
      const i = (by * w + x) * 4;
      diffSum +=
        Math.abs(pxA[i] - pxB[i]) +
        Math.abs(pxA[i + 1] - pxB[i + 1]) +
        Math.abs(pxA[i + 2] - pxB[i + 2]);
      count += 3;
    }
  }
  return count > 0 ? diffSum / count : 0;
}

window.__RUN_TEST__ = async (parallaxVs, parallaxFs) => {
  const canvas = document.getElementById("c");
  const rt = JenevelleRuntime.create(canvas, {
    width: 640,
    height: 360,
    pixelRatio: 1,
    msaaSamples: 4,
    tonemap: "AgX",
    exposure: 1.08,
    shadows: { enabled: true, size: 2048 },
    floor: { enabled: true },
  });

  const fixtureBytes = new Uint8Array(await (await fetch("/fixture.glb")).arrayBuffer());
  const verifBytes = new Uint8Array(await (await fetch("/verif.glb")).arrayBuffer());
  const model = await rt.uploadGlb("fixture", fixtureBytes);
  await rt.uploadGlb("verif", verifBytes);

  // Set up MoonBit v5_parallax interop layer + 1px linear sky LUT.
  rt.setParallaxProgram(parallaxVs, parallaxFs);
  const skyData = new Uint8Array(4 * 32);
  for (let y = 0; y < 32; y += 1) {
    const t = y / 31;
    skyData[y * 4] = Math.round(4 + t * 10);
    skyData[y * 4 + 1] = Math.round(8 + t * 16);
    skyData[y * 4 + 2] = Math.round(18 + t * 32);
    skyData[y * 4 + 3] = 255;
  }
  const skyTex = rt.createLinearTexture(1, 32, skyData);
  const bgLayerTex = rt.createLinearTexture(2, 2, new Uint8Array([
    6, 10, 22, 255, 8, 13, 28, 255,
    10, 16, 34, 255, 7, 12, 26, 255,
  ]));
  const texMap = new Map([["sky", bgLayerTex]]);
  const parallaxDraws = [{
    layer_id: "sky",
    ubo_floats: [
      0, 0, 640, 360,
      0, 0, 1, 1,
      0.5, 0.0, 1.0, 1,
      0, 360, 360, 0,
    ],
  }];

  const baseScene = {
    camera: { position: [3.2, 2.5, 4.4], target: [0.0, 0.9, 0.0], fovY: 0.72 },
    meshes: [
      {
        model: "fixture",
        nodeOverrides: { hdr_beacon: { rotateEuler: [0.2, 0.65, 0.0] } },
      },
    ],
    flows: {
      conduits: [
        {
          id: "c0",
          points: [[-2.4, 0.4, 0.6], [-0.8, 1.9, -0.4], [0.9, 2.2, 0.2], [2.4, 0.5, -0.3]],
          color: "#38bdf8",
          emissiveIntensity: 3.8,
          radius: 0.032,
        },
        {
          id: "c1",
          points: [[-2.4, 0.42, 0.6], [-0.8, 1.92, -0.4], [0.9, 2.22, 0.2], [2.4, 0.52, -0.3]],
          color: "#f59e0b",
          emissiveIntensity: 4.5,
          radius: 0.032,
        },
      ],
      packets: [
        {
          conduitId: "c0",
          progress: 0.62,
          color: "#7dd3fc",
          emissiveIntensity: 4.8,
          radius: 0.075,
          trailLength: 0.22,
        },
      ],
      rings: [
        {
          center: [0, 0.08, 0],
          radius: 1.85,
          thickness: 0.09,
          color: "#60a5fa",
          emissiveIntensity: 3.2,
        },
      ],
      motes: { count: 64, color: "#93c5fd", emissiveIntensity: 2.2 },
    },
    parallaxBack: { draws: parallaxDraws, texMap, skyTex },
    time: 1.25,
  };

  // --- Core + A6 + A8 checks ---
  rt.renderFrame({ ...baseScene, bloom: { enabled: true, intensity: 0.45 }, tonemap: "AgX" });
  const diagOn = rt.getDiagnostics();
  const pxBloomOn = readPixels(rt.gl, 640, 360);
  const stOn = summarizePixels(pxBloomOn, 640, 360);
  const hashBloomOn = await sha256Hex(pxBloomOn);

  rt.renderFrame({ ...baseScene, bloom: { enabled: false, intensity: 0.0 }, tonemap: "AgX" });
  const pxBloomOff = readPixels(rt.gl, 640, 360);
  const stOff = summarizePixels(pxBloomOff, 640, 360);
  const hashBloomOff = await sha256Hex(pxBloomOff);

  rt.renderFrame({ ...baseScene, bloom: { enabled: true, intensity: 0.45 }, tonemap: "ACESFilmic" });
  const hashAces = await sha256Hex(readPixels(rt.gl, 640, 360));

  // A8: FXAA 3.11 A/B delta (default ON vs explicit OFF)
  rt.renderFrame({ ...baseScene, fxaa: false, bloom: { enabled: true, intensity: 0.45 }, tonemap: "AgX" });
  const hashFxaaOff = await sha256Hex(readPixels(rt.gl, 640, 360));

  // --- A3: GTAO Crevice Darkening vs Open Flat Face (<2% delta) ---
  // Scene: open flat left matte wall + right concave 90-degree interior corner opening directly toward camera.
  const gtaoMeshes = [
    // Open flat wall on left side (x = -1.45, facing +Z)
    {
      model: "verif",
      nodeOverrides: {
        striped_card: { visible: false },
        glass_slab: { visible: false },
        gold_box: { visible: false },
        bright_pillar: { visible: false },
        matte_box: { translation: [-1.45, 1.1, 0.0], scale: [1.8, 2.2, 0.25] },
      },
    },
    // Concave 3-way corner on right side: back wall + RIGHT side wall + ceiling overhang + base plinth
    {
      model: "verif",
      nodeOverrides: {
        striped_card: { visible: false },
        glass_slab: { visible: false },
        gold_box: { visible: false },
        bright_pillar: { visible: false },
        matte_box: { translation: [0.75, 1.1, -0.35], scale: [1.5, 2.2, 0.25] },
      },
    },
    {
      model: "verif",
      nodeOverrides: {
        striped_card: { visible: false },
        glass_slab: { visible: false },
        gold_box: { visible: false },
        bright_pillar: { visible: false },
        matte_box: { translation: [1.38, 1.1, 0.55], scale: [0.25, 2.2, 1.8] },
      },
    },
    {
      model: "verif",
      nodeOverrides: {
        striped_card: { visible: false },
        glass_slab: { visible: false },
        gold_box: { visible: false },
        bright_pillar: { visible: false },
        matte_box: { translation: [0.75, 2.02, 0.45], scale: [1.5, 0.25, 1.8] },
      },
    },
  ];
  const gtaoCommon = {
    camera: { position: [0.0, 1.05, 4.4], target: [0.0, 1.05, 0.0], fovY: 0.72 },
    meshes: gtaoMeshes,
    // Low direct fill so indirect IBL dominates and GTAO effect is measured cleanly on indirect light
    lights: [{ type: "directional", direction: [0.1, 0.9, 0.4], color: [1, 1, 1], intensity: 0.22, castShadow: false }],
    floorConfig: { enabled: true, planarReflection: false },
    bloom: { enabled: false },
  };
  rt.renderFrame({ ...gtaoCommon, gtao: { enabled: true, radius: 0.95, intensity: 1.45, bias: 0.02 } });
  const diagGtaoOn = rt.getDiagnostics();
  const pxGtaoOn = readPixels(rt.gl, 640, 360);

  rt.renderFrame({ ...gtaoCommon, gtao: { enabled: false } });
  const pxGtaoOff = readPixels(rt.gl, 640, 360);

  // Open wall center [0.22..0.33, 0.42..0.56]; inner 90-degree concave corner at x~1.05..1.25 -> [0.66..0.72, 0.44..0.58]
  const openOn = roiStats(pxGtaoOn, 640, 360, 0.22, 0.42, 0.33, 0.56).meanLum;
  const openOff = roiStats(pxGtaoOff, 640, 360, 0.22, 0.42, 0.33, 0.56).meanLum;
  const creviceOn = roiStats(pxGtaoOn, 640, 360, 0.66, 0.44, 0.72, 0.58).meanLum;
  const creviceOff = roiStats(pxGtaoOff, 640, 360, 0.66, 0.44, 0.72, 0.58).meanLum;
  const openDeltaPct = (Math.abs(openOn - openOff) / Math.max(openOff, 1.0)) * 100.0;
  const creviceDropPct = ((creviceOff - creviceOn) / Math.max(creviceOff, 1.0)) * 100.0;

  // --- A4: Deep Jet-Obsidian Zero-Edge Ground + Planar Floor Reflection ---
  // 4a. Empty floor luminance & horizon continuity profile
  rt.renderFrame({
    camera: { position: [0.0, 2.2, 6.0], target: [0.0, 0.4, 0.0], fovY: 0.72 },
    meshes: [],
    floorConfig: { enabled: true },
    bloom: { enabled: false },
    clearColor: [0.004, 0.007, 0.016, 1.0],
  });
  const pxEmptyFloor = readPixels(rt.gl, 640, 360);
  const floorMedianLum = roiStats(pxEmptyFloor, 640, 360, 0.20, 0.62, 0.80, 0.92).medianLum;
  const floorMedianSrgbPct = (floorMedianLum / 255.0) * 100.0;
  // Scan center vertical profile across horizon (rows 30%..75% top-down) for step discontinuities
  let maxHorizonRowJump = 0;
  let prevRowLum = -1;
  for (let ty = Math.floor(0.30 * 360); ty < Math.floor(0.75 * 360); ty += 1) {
    const by = 360 - 1 - ty;
    let sum = 0;
    for (let x = 280; x < 360; x += 1) {
      const idx = (by * 640 + x) * 4;
      sum += 0.2126 * pxEmptyFloor[idx] + 0.7152 * pxEmptyFloor[idx + 1] + 0.0722 * pxEmptyFloor[idx + 2];
    }
    const rowLum = sum / 80;
    if (prevRowLum >= 0) {
      maxHorizonRowJump = Math.max(maxHorizonRowJump, Math.abs(rowLum - prevRowLum));
    }
    prevRowLum = rowLum;
  }

  // 4b. Planar floor reflection A/B with bright pillar standing above floor
  const reflMeshes = [
    {
      model: "verif",
      nodeOverrides: {
        striped_card: { visible: false },
        glass_slab: { visible: false },
        matte_box: { visible: false },
        gold_box: { visible: false },
        bright_pillar: { translation: [0.0, 1.15, 0.0], scale: [1.1, 2.2, 1.1] },
      },
    },
  ];
  const reflCommon = {
    camera: { position: [0.0, 1.8, 5.2], target: [0.0, 0.45, 0.0], fovY: 0.72 },
    meshes: reflMeshes,
    bloom: { enabled: false },
    clearColor: [0.004, 0.007, 0.016, 1.0],
  };
  rt.renderFrame({ ...reflCommon, floorConfig: { enabled: true, planarReflection: true, reflectionStrength: 0.65, roughness: 0.12 } });
  const diagPlanarOn = rt.getDiagnostics();
  const pxReflOn = readPixels(rt.gl, 640, 360);
  rt.renderFrame({ ...reflCommon, floorConfig: { enabled: true, planarReflection: false } });
  const pxReflOff = readPixels(rt.gl, 640, 360);

  // Mirror reflection sits directly below pillar on the floor [0.43..0.57, 0.66..0.88]
  const floorReflOn = roiStats(pxReflOn, 640, 360, 0.43, 0.66, 0.57, 0.88).meanLum;
  const floorReflOff = roiStats(pxReflOff, 640, 360, 0.43, 0.66, 0.57, 0.88).meanLum;
  const planarReflDelta = floorReflOn - floorReflOff;

  // --- A5: Screen-Space Transmission + KHR_materials_volume behind 1.52-IOR Slab ---
  const cardOnlyMeshes = [
    {
      model: "verif",
      nodeOverrides: {
        striped_card: { translation: [0.0, 1.1, -0.65] },
        glass_slab: { visible: false },
        matte_box: { visible: false },
        gold_box: { visible: false },
        bright_pillar: { visible: false },
      },
    },
  ];
  const cardPlusGlassMeshes = [
    {
      model: "verif",
      nodeOverrides: {
        striped_card: { translation: [0.0, 1.1, -0.65] },
        glass_slab: { translation: [0.0, 1.1, 0.65], rotateEuler: [0.0, 0.36, 0.0] },
        matte_box: { visible: false },
        gold_box: { visible: false },
        bright_pillar: { visible: false },
      },
    },
  ];
  const transCommon = {
    camera: { position: [0.0, 1.1, 3.6], target: [0.0, 1.1, 0.0], fovY: 0.72 },
    lights: [{ type: "directional", direction: [0.0, 0.3, 1.0], color: [1, 1, 1], intensity: 0.35, castShadow: false }],
    floorConfig: { enabled: false },
    bloom: { enabled: false },
    gtao: { enabled: false },
  };
  rt.renderFrame({ ...transCommon, meshes: cardOnlyMeshes });
  const pxCardOnly = readPixels(rt.gl, 640, 360);
  rt.renderFrame({ ...transCommon, meshes: cardPlusGlassMeshes });
  const diagTrans = rt.getDiagnostics();
  const pxCardGlass = readPixels(rt.gl, 640, 360);

  const transRoiMad = roiMad(pxCardOnly, pxCardGlass, 640, 360, 0.38, 0.34, 0.62, 0.66);
  const cardRgb = roiStats(pxCardOnly, 640, 360, 0.38, 0.34, 0.62, 0.66).meanRgb;
  const glassRgb = roiStats(pxCardGlass, 640, 360, 0.38, 0.34, 0.62, 0.66).meanRgb;
  // Volume attenuationColor=[0.16, 0.78, 1.0] absorbs Red strongly relative to Blue
  const cardRedToBlue = cardRgb[0] / Math.max(cardRgb[2], 1.0);
  const glassRedToBlue = glassRgb[0] / Math.max(glassRgb[2], 1.0);

  // --- A7: 3D Atmospheric Depth Haze Split A/B Delta on Far Symmetric Props ---
  const hazeMeshes = [
    {
      model: "verif",
      nodeOverrides: {
        striped_card: { visible: false },
        glass_slab: { visible: false },
        matte_box: { visible: false },
        gold_box: { visible: false },
        bright_pillar: { translation: [-3.2, 1.5, -14.0], scale: [2.6, 3.2, 1.2] },
      },
    },
    {
      model: "verif",
      nodeOverrides: {
        striped_card: { visible: false },
        glass_slab: { visible: false },
        matte_box: { visible: false },
        gold_box: { visible: false },
        bright_pillar: { translation: [3.2, 1.5, -14.0], scale: [2.6, 3.2, 1.2] },
      },
    },
  ];
  rt.renderFrame({
    camera: { position: [0.0, 1.5, 4.0], target: [0.0, 1.5, -14.0], fovY: 0.72 },
    meshes: hazeMeshes,
    floorConfig: { enabled: true, planarReflection: false },
    bloom: { enabled: false },
    gtao: { enabled: false },
    haze: { enabled: true, strength: 0.92, splitX: 0.5, near: 4.0, far: 16.0, color: [0.015, 0.028, 0.075] },
  });
  const diagHaze = rt.getDiagnostics();
  const pxHazeSplit = readPixels(rt.gl, 640, 360);
  const hazeLeftLum = roiStats(pxHazeSplit, 640, 360, 0.26, 0.35, 0.42, 0.65).meanLum;
  const hazeRightLum = roiStats(pxHazeSplit, 640, 360, 0.58, 0.35, 0.74, 0.65).meanLum;
  const hazeSplitDelta = hazeLeftLum - hazeRightLum;

  // --- A2: setEnvironmentEquirect HDR Input (256px / 8-mip GPU PMREM) ---
  const goldScene = {
    camera: { position: [0.0, 1.2, 3.2], target: [0.0, 1.0, 0.0], fovY: 0.72 },
    meshes: [
      {
        model: "verif",
        nodeOverrides: {
          striped_card: { visible: false },
          glass_slab: { visible: false },
          matte_box: { visible: false },
          bright_pillar: { visible: false },
          gold_box: { translation: [0.0, 1.0, 0.0], scale: [1.6, 1.6, 1.6], rotateEuler: [0.28, 0.55, 0.0] },
        },
      },
    ],
    lights: [{ type: "directional", direction: [0, 1, 0], color: [1, 1, 1], intensity: 0.1, castShadow: false }],
    floorConfig: { enabled: false },
    bloom: { enabled: false },
    gtao: { enabled: false },
  };
  rt.renderFrame(goldScene);
  const hashStudioGold = await sha256Hex(readPixels(rt.gl, 640, 360));

  const eqW = 64, eqH = 32;
  const equirectHdr = new Float32Array(eqW * eqH * 4);
  for (let y = 0; y < eqH; y += 1) {
    for (let x = 0; x < eqW; x += 1) {
      const idx = (y * eqW + x) * 4;
      const hot = x > 18 && x < 34 && y > 4 && y < 14;
      equirectHdr[idx] = hot ? 10.0 : 0.04;
      equirectHdr[idx + 1] = hot ? 2.5 : 0.22;
      equirectHdr[idx + 2] = hot ? 0.5 : 0.65;
      equirectHdr[idx + 3] = 1.0;
    }
  }
  rt.setEnvironmentEquirect(equirectHdr, eqW, eqH);
  rt.renderFrame(goldScene);
  const diagEquirect = rt.getDiagnostics();
  const hashEquirectGold = await sha256Hex(readPixels(rt.gl, 640, 360));

  // --- A1: HiDPI pixelRatio: 2 + Dynamic Resize ---
  rt.resize(640, 360, 2);
  rt.renderFrame({ ...baseScene, parallaxBack: null, bloom: { enabled: true } });
  const diagHidpi = rt.getDiagnostics();

  // Resize back down cleanly
  rt.resize(320, 180, 1);
  rt.renderFrame({ ...baseScene, parallaxBack: null, bloom: { enabled: true } });
  const diagResized = rt.getDiagnostics();

  const webgpuProbe = await JenevelleRuntime.probeWebGpu();
  rt.gl.deleteTexture(skyTex);
  rt.gl.deleteTexture(bgLayerTex);
  rt.dispose();

  return {
    cspViolations,
    modelTextures: model.textureCount,
    diagOn,
    diagGtaoOn,
    diagPlanarOn,
    diagTrans,
    diagHaze,
    diagEquirect,
    diagHidpi,
    diagResized,
    stOn,
    stOff,
    hashBloomOn,
    hashBloomOff,
    hashAces,
    hashFxaaOff,
    gtao: { openOn, openOff, openDeltaPct, creviceOn, creviceOff, creviceDropPct },
    floor: { floorMedianSrgbPct, maxHorizonRowJump, floorReflOn, floorReflOff, planarReflDelta },
    transmission: { transRoiMad, cardRedToBlue, glassRedToBlue },
    haze: { hazeLeftLum, hazeRightLum, hazeSplitDelta },
    equirectDeltaVerified: hashStudioGold !== hashEquirectGold,
    webgpuProbe,
  };
};
`;

const MIME = {
  ".html": "text/html; charset=utf-8",
  ".mjs": "application/javascript; charset=utf-8",
  ".js": "application/javascript; charset=utf-8",
  ".glb": "model/gltf-binary",
};

function probeLoopbackHost() {
  return new Promise((resolve) => {
    const testSrv = http.createServer((_, res) => res.end("ok"));
    testSrv.on("error", () => resolve({ host: "127.0.0.1", urlHost: "127.0.0.1" }));
    testSrv.listen(0, "127.0.0.1", async () => {
      const port = testSrv.address().port;
      try {
        const r = await fetch(`http://127.0.0.1:${port}/`, {
          signal: AbortSignal.timeout(800),
        });
        testSrv.close();
        if (r.ok) {
          resolve({ host: "127.0.0.1", urlHost: "127.0.0.1" });
          return;
        }
      } catch (_) {
        testSrv.close();
      }
      resolve({ host: "::1", urlHost: "[::1]" });
    });
  });
}

async function startStrictCspServer(fixtureGlb, verifGlb) {
  const { host, urlHost } = await probeLoopbackHost();
  return new Promise((resolve) => {
    const server = http.createServer((req, res) => {
      const urlPath = (req.url || "/").split("?")[0];
      res.setHeader("Content-Security-Policy", STRICT_CSP);
      res.setHeader("X-Content-Type-Options", "nosniff");

      if (urlPath === "/" || urlPath === "/index.html") {
        res.writeHead(200, { "Content-Type": MIME[".html"] });
        res.end(
          '<!doctype html><html><head><meta charset="utf-8"><title>JenevelleRuntime Strict-CSP Test</title></head><body><canvas id="c" width="640" height="360"></canvas><script type="module" src="/harness.mjs"></script></body></html>',
        );
        return;
      }
      if (urlPath === "/harness.mjs") {
        res.writeHead(200, { "Content-Type": MIME[".mjs"] });
        res.end(HARNESS_MJS);
        return;
      }
      if (urlPath === "/fixture.glb") {
        res.writeHead(200, { "Content-Type": MIME[".glb"] });
        res.end(fixtureGlb);
        return;
      }
      if (urlPath === "/verif.glb") {
        res.writeHead(200, { "Content-Type": MIME[".glb"] });
        res.end(verifGlb);
        return;
      }
      if (urlPath.startsWith("/runtime/")) {
        const rel = urlPath.slice("/runtime/".length);
        const full = path.resolve(RUNTIME_DIR, rel);
        if (!full.startsWith(RUNTIME_DIR) || !fs.existsSync(full)) {
          res.writeHead(404);
          res.end("Not found");
          return;
        }
        const ext = path.extname(full);
        res.writeHead(200, { "Content-Type": MIME[ext] || "application/octet-stream" });
        res.end(fs.readFileSync(full));
        return;
      }
      if (urlPath === "/favicon.ico") {
        res.writeHead(204);
        res.end();
        return;
      }
      console.error(`Strict-CSP test server 404: ${urlPath}`);
      res.writeHead(404);
      res.end("Not found");
    });
    server.listen(0, host, () => {
      const addr = server.address();
      resolve({ server, url: `http://${urlHost}:${addr.port}/` });
    });
  });
}

async function runBundlerFileDemoSmokeTest(browser, fixtureGlb) {
  if (!fs.existsSync(BUNDLER_PATH)) {
    throw new Error(
      `Offline file:// delivery gate failed (SWB6-090): required bundler missing at ${BUNDLER_PATH}`,
    );
  }
  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "jenevelle-rt-bundle-"));
  try {
    const htmlIn = path.join(tmpDir, "index.html");
    const entryIn = path.join(tmpDir, "entry.mjs");
    const assetsDir = path.join(tmpDir, "assets");
    const outHtml = path.join(tmpDir, "demo.html");
    fs.mkdirSync(assetsDir, { recursive: true });
    fs.writeFileSync(path.join(assetsDir, "fixture.glb"), fixtureGlb);
    fs.writeFileSync(
      htmlIn,
      '<!doctype html><html><head><meta charset="utf-8"><title>File Demo</title></head><body><canvas id="c" width="320" height="180"></canvas><script type="module" src="./entry.mjs"></script></body></html>',
    );
    fs.writeFileSync(
      entryIn,
      `import { JenevelleRuntime, JenevelleOrbitController, sha256Hex } from "/runtime/index.mjs";
window.__FILE_DEMO_RESULT__ = (async () => {
  const cspViolations = [];
  window.addEventListener("securitypolicyviolation", (ev) => {
    cspViolations.push(\`\${ev.violatedDirective}:\${ev.blockedURI}\`);
  });
  const assets = JSON.parse(document.getElementById("embedded-assets").textContent);
  const binStr = atob(assets["fixture.glb"]);
  const bytes = new Uint8Array(binStr.length);
  for (let i = 0; i < binStr.length; i += 1) bytes[i] = binStr.charCodeAt(i);
  const rt = JenevelleRuntime.create(document.getElementById("c"), { width: 320, height: 180, pixelRatio: 1 });
  const ctrl = new JenevelleOrbitController({ position: [3, 2.2, 4], target: [0, 0.8, 0] });
  const m = await rt.uploadGlb("fixture", bytes);
  rt.renderFrame({
    camera: ctrl.getCamera(),
    meshes: [{ model: "fixture" }],
    time: 0.5,
  });
  const px = new Uint8Array(320 * 180 * 4);
  rt.gl.bindFramebuffer(rt.gl.FRAMEBUFFER, null);
  rt.gl.readPixels(0, 0, 320, 180, rt.gl.RGBA, rt.gl.UNSIGNED_BYTE, px);
  const hash = await sha256Hex(px);
  const pixelCount = 320 * 180;
  let sumLuma = 0;
  let sumSqLuma = 0;
  let minLuma = 255;
  let maxLuma = 0;
  let nonZeroAlphaPixels = 0;
  let isSolidColor = true;
  const r0 = px[0], g0 = px[1], b0 = px[2], a0 = px[3];
  const uniqueRgb = new Set();
  for (let i = 0; i < pixelCount; i += 1) {
    const o = i * 4;
    const r = px[o];
    const g = px[o + 1];
    const b = px[o + 2];
    const a = px[o + 3];
    if (a > 0) nonZeroAlphaPixels += 1;
    if (isSolidColor && (r !== r0 || g !== g0 || b !== b0 || a !== a0)) {
      isSolidColor = false;
    }
    if (uniqueRgb.size < 4096) {
      uniqueRgb.add((r << 16) | (g << 8) | b);
    }
    const luma = 0.2126 * r + 0.7152 * g + 0.0722 * b;
    sumLuma += luma;
    sumSqLuma += luma * luma;
    if (luma < minLuma) minLuma = luma;
    if (luma > maxLuma) maxLuma = luma;
  }
  const meanLuma = sumLuma / pixelCount;
  const lumaVariance = Math.max(0, sumSqLuma / pixelCount - meanLuma * meanLuma);
  const lumaStdDev = Math.sqrt(lumaVariance);
  const lumaRange = maxLuma - minLuma;
  const diag = rt.getDiagnostics();
  rt.dispose();
  return {
    hash,
    textures: m.textureCount,
    glErrors: diag.glErrors,
    msaaSamples: diag.msaaSamples,
    iblCubemapSize: diag.iblCubemapSize,
    iblMaxMip: diag.iblMaxMip,
    cspViolations,
    isSolidColor,
    nonZeroAlphaPixels,
    meanLuma,
    lumaVariance,
    lumaStdDev,
    lumaRange,
    uniqueRgbCount: uniqueRgb.size,
  };
})();
`,
    );

    execFileSync(
      process.execPath,
      [
        BUNDLER_PATH,
        "--html", htmlIn,
        "--entry", entryIn,
        "--map", `/runtime/=${RUNTIME_DIR}`,
        "--assets", assetsDir,
        "--out", outHtml,
        "--json",
      ],
      { encoding: "utf8" },
    );

    const page = await browser.newPage();
    const errs = [];
    page.on("pageerror", (e) => errs.push(`pageerror:${e.message}`));
    page.on("console", (m) => {
      if (m.type() === "error") errs.push(`console:${m.text()}`);
    });
    page.on("request", (req) => {
      const u = req.url();
      if (!u.startsWith("file://")) {
        errs.push(`offline-network-request:${u}`);
      }
    });
    await page.goto(pathToFileURL(outHtml).href, { waitUntil: "load" });
    const res = await page.evaluate(() => window.__FILE_DEMO_RESULT__);
    await page.close();
    assert(errs.length === 0, `file:// demo errors: ${errs.join("; ")}`);
    assert(
      Array.isArray(res.cspViolations) && res.cspViolations.length === 0,
      `file:// CSP violations: ${(res.cspViolations || []).join("; ")}`,
    );
    assert(res.glErrors.length === 0, `file:// GL errors: ${res.glErrors.join(",")}`);
    assert(res.textures === 2, `file:// expected 2 decoded textures, got ${res.textures}`);
    assert(res.iblCubemapSize === 256 && res.iblMaxMip === 7, "file:// expected 256px / 8-mip PMREM");
    assert(res.hash && res.hash.length === 64, "file:// invalid SHA-256 pixel hash");
    assert(!res.isSolidColor, "file:// rendered solid-color/blank frame (SWB6-090)");
    assert(
      res.nonZeroAlphaPixels === 320 * 180,
      `file:// expected opaque calibrated frame (57600 pixels), got ${res.nonZeroAlphaPixels}`,
    );
    assert(
      Number.isFinite(res.lumaStdDev) && res.lumaStdDev >= 2.0,
      `file:// calibrated frame failed non-blank luma variance check (lumaStdDev=${res.lumaStdDev})`,
    );
    assert(
      Number.isFinite(res.lumaRange) && res.lumaRange >= 12.0,
      `file:// calibrated frame failed dynamic range check (lumaRange=${res.lumaRange})`,
    );
    assert(
      Number.isInteger(res.uniqueRgbCount) && res.uniqueRgbCount >= 16,
      `file:// calibrated frame failed color diversity check (uniqueRgbCount=${res.uniqueRgbCount})`,
    );
    return { skipped: false, ...res };
  } finally {
    fs.rmSync(tmpDir, { recursive: true, force: true });
  }
}

async function main() {
  const unitMetrics = runUnitChecks();
  const fixtureGlb = buildFixtureGlb();
  const verifGlb = buildVerificationPackGlb();
  const { server, url } = await startStrictCspServer(fixtureGlb, verifGlb);
  const pw = await loadPlaywright();
  const executablePath = resolveChromiumExecutable(pw);
  const browser = await pw.chromium.launch({
    ...(executablePath ? { executablePath } : {}),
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

  try {
    const page = await browser.newPage();
    const consoleErrors = [];
    const pageErrors = [];
    const failedReqs = [];
    page.on("console", (msg) => {
      if (msg.type() === "error") consoleErrors.push(msg.text());
    });
    page.on("pageerror", (err) => pageErrors.push(err.message));
    page.on("requestfailed", (req) => failedReqs.push(`${req.url()}: ${req.failure()?.errorText}`));

    await page.goto(url, { waitUntil: "load" });
    await page.waitForFunction(() => typeof window.__RUN_TEST__ === "function", { timeout: 15000 });
    const res = await page.evaluate(
      ([vs, fsSrc]) => window.__RUN_TEST__(vs, fsSrc),
      [PARALLAX_VS_SRC, PARALLAX_FS_SRC],
    );
    await page.close();

    // Strict CSP & Zero-Error Checks
    assert(consoleErrors.length === 0, `Console errors: ${consoleErrors.join(" | ")}`);
    assert(pageErrors.length === 0, `Page errors: ${pageErrors.join(" | ")}`);
    assert(failedReqs.length === 0, `Failed requests: ${failedReqs.join(" | ")}`);
    assert(res.cspViolations.length === 0, `CSP violations: ${JSON.stringify(res.cspViolations)}`);
    assert(res.modelTextures === 2, `Expected 2 embedded GLB textures, got ${res.modelTextures}`);
    assert(res.diagOn.glErrors.length === 0, `GL errors: ${res.diagOn.glErrors.join(",")}`);
    assert(res.diagHidpi.glErrors.length === 0, `GL errors at HiDPI: ${res.diagHidpi.glErrors.join(",")}`);
    assert(res.diagResized.glErrors.length === 0, `GL errors after resize: ${res.diagResized.glErrors.join(",")}`);

    // A1: HiDPI devicePixelRatio=2 + resize
    assert(res.diagHidpi.pixelRatio === 2, `Expected pixelRatio=2, got ${res.diagHidpi.pixelRatio}`);
    assert(
      res.diagHidpi.drawingBufferWidth === 1280 && res.diagHidpi.drawingBufferHeight === 720,
      `Expected 1280x720 HiDPI backing buffer, got ${res.diagHidpi.drawingBufferWidth}x${res.diagHidpi.drawingBufferHeight}`,
    );

    // A2: 256px / 8-mip GPU PMREM + Equirect HDR input
    assert(res.diagOn.iblCubemapSize === 256, `Expected 256px PMREM, got ${res.diagOn.iblCubemapSize}`);
    assert(res.diagOn.iblMaxMip === 7, `Expected maxMip=7 (8 mips), got ${res.diagOn.iblMaxMip}`);
    assert(res.diagEquirect.iblSource === "equirect", `Expected equirect IBL source, got ${res.diagEquirect.iblSource}`);
    assert(res.diagEquirect.iblMaxMip === 7, `Expected equirect maxMip=7, got ${res.diagEquirect.iblMaxMip}`);
    assert(res.equirectDeltaVerified, "Expected setEnvironmentEquirect to visibly change gold reflections");

    // A3: GTAO Crevice Darkening + Open Face < 2% Delta
    assert(res.diagGtaoOn.gtaoEnabled === true, "Expected GTAO pass active");
    assert(
      res.gtao.creviceDropPct > 8.0,
      `Expected GTAO crevice darkening > 8%, got ${res.gtao.creviceDropPct.toFixed(2)}% (on=${res.gtao.creviceOn.toFixed(2)}, off=${res.gtao.creviceOff.toFixed(2)})`,
    );
    assert(
      res.gtao.openDeltaPct < 2.0,
      `Expected GTAO open-face change < 2%, got ${res.gtao.openDeltaPct.toFixed(2)}% (on=${res.gtao.openOn.toFixed(2)}, off=${res.gtao.openOff.toFixed(2)})`,
    );

    // A4: Planar floor reflection + dark obsidian median < 8% + zero horizon edge + PCSS
    assert(res.diagOn.shadowMapSize === 2048, `Expected shadowMapSize 2048, got ${res.diagOn.shadowMapSize}`);
    assert(res.diagOn.shadowPassActive === true && res.diagOn.pcssEnabled === true, "Expected PCSS shadow pass active");
    assert(
      res.floor.floorMedianSrgbPct < 8.0,
      `Expected obsidian floor median luminance < 8% sRGB, got ${res.floor.floorMedianSrgbPct.toFixed(2)}%`,
    );
    assert(
      res.floor.maxHorizonRowJump < 3.0,
      `Expected seamless floor horizon fade (jump < 3.0), got ${res.floor.maxHorizonRowJump.toFixed(2)}`,
    );
    assert(res.diagPlanarOn.planarReflectionActive === true, "Expected planar floor reflection active");
    assert(
      res.floor.planarReflDelta > 5.0,
      `Expected visible planar reflection delta > 5.0, got ${res.floor.planarReflDelta.toFixed(2)} (on=${res.floor.floorReflOn.toFixed(2)}, off=${res.floor.floorReflOff.toFixed(2)})`,
    );

    // A5: Screen-space mipped transmission + KHR_materials_volume attenuation
    assert(res.diagTrans.transmissionPassActive === true, "Expected screen-space transmission pass active");
    assert(
      res.transmission.transRoiMad > 10.0,
      `Expected striped card displacement/tint MAD > 10 behind 1.52-IOR slab, got ${res.transmission.transRoiMad.toFixed(2)}`,
    );
    assert(
      res.transmission.glassRedToBlue < res.transmission.cardRedToBlue * 0.72,
      `Expected Beer-Lambert cyan volume absorption to drop R/B ratio (card=${res.transmission.cardRedToBlue.toFixed(2)}, glass=${res.transmission.glassRedToBlue.toFixed(2)})`,
    );

    // A6: Premultiplied flows luminance cap + selective bloom
    assert(res.diagOn.bloomLevels === 4, `Expected 4 bloom levels, got ${res.diagOn.bloomLevels}`);
    assert(res.hashBloomOn !== res.hashBloomOff, "Expected bloom ON vs OFF pixel delta");
    assert(res.stOn.avgLum > res.stOff.avgLum, "Expected bloom ON avgLum > OFF");
    assert(
      res.stOn.whiteClipPct < 0.5,
      `Expected premultiplied flow white-clip < 0.5%, got ${res.stOn.whiteClipPct.toFixed(3)}%`,
    );
    assert(res.hashAces !== res.hashBloomOn, "Expected ACESFilmic vs AgX pixel delta");

    // A7: 3D atmospheric depth haze split A/B delta
    assert(res.diagHaze.hazeActive === true, "Expected 3D haze pass active");
    assert(
      res.haze.hazeSplitDelta > 15.0,
      `Expected haze split delta > 15 between un-hazed left (${res.haze.hazeLeftLum.toFixed(1)}) and hazed right (${res.haze.hazeRightLum.toFixed(1)})`,
    );

    // A8: Post-tonemap FXAA 3.11 enabled by default + A/B verified
    assert(res.diagOn.fxaaEnabled === true, "Expected FXAA 3.11 enabled by default");
    assert(res.hashFxaaOff !== res.hashBloomOn, "Expected post-tonemap FXAA ON vs OFF pixel delta");

    assert(
      ["hardware_webgpu", "software_webgpu", "unavailable"].includes(res.webgpuProbe.classification),
      `Invalid WebGPU probe classification: ${res.webgpuProbe.classification}`,
    );

    const fileDemoRes = await runBundlerFileDemoSmokeTest(browser, fixtureGlb);

    console.log(
      JSON.stringify(
        {
          ok: true,
          strictCsp: STRICT_CSP,
          cspViolations: res.cspViolations.length,
          consoleErrors: consoleErrors.length,
          glErrors: res.diagOn.glErrors.length,
          msaaSamples: res.diagOn.msaaSamples,
          fboFormat: res.diagOn.fboFormat,
          a1_hidpiBuffer: `${res.diagHidpi.drawingBufferWidth}x${res.diagHidpi.drawingBufferHeight}@${res.diagHidpi.pixelRatio}x`,
          a2_pmrem: `${res.diagOn.iblCubemapSize}px/maxMip=${res.diagOn.iblMaxMip}`,
          a2_equirectDeltaVerified: res.equirectDeltaVerified,
          a3_gtaoCreviceDropPct: Number(res.gtao.creviceDropPct.toFixed(2)),
          a3_gtaoOpenFaceDeltaPct: Number(res.gtao.openDeltaPct.toFixed(2)),
          a4_obsidianFloorMedianSrgbPct: Number(res.floor.floorMedianSrgbPct.toFixed(2)),
          a4_horizonMaxRowJump: Number(res.floor.maxHorizonRowJump.toFixed(2)),
          a4_planarReflDelta: Number(res.floor.planarReflDelta.toFixed(2)),
          a4_pcssShadowMapSize: res.diagOn.shadowMapSize,
          a5_transmissionRoiMad: Number(res.transmission.transRoiMad.toFixed(2)),
          a5_volumeRedBlueRatioShift: `${res.transmission.cardRedToBlue.toFixed(2)}->${res.transmission.glassRedToBlue.toFixed(2)}`,
          a6_flowWhiteClipPct: Number(res.stOn.whiteClipPct.toFixed(3)),
          a6_bloomDeltaVerified: res.hashBloomOn !== res.hashBloomOff,
          a7_hazeSplitDelta: Number(res.haze.hazeSplitDelta.toFixed(2)),
          a8_fxaaDefaultOn: res.diagOn.fxaaEnabled,
          a8_fxaaDeltaVerified: res.hashFxaaOff !== res.hashBloomOn,
          a9_orbitDecayDurationMs: unitMetrics.orbitDecayDurationMs,
          fileDemoBundled: !fileDemoRes.skipped,
          fileDemoHash: fileDemoRes.hash ? fileDemoRes.hash.slice(0, 16) : null,
        },
        null,
        2,
      ),
    );
  } finally {
    await browser.close();
    server.close();
  }
}

main().catch((err) => {
  console.error(err && err.stack ? err.stack : String(err));
  process.exit(1);
});
