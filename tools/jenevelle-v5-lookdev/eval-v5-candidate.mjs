#!/usr/bin/env node
/**
 * Jenevelle v5 Candidate Lookdev & Held RC4 Round-Trip Evaluator (`N06-C`, Wave 3).
 *
 * Evaluates the REAL integrated Jenevelle v5 candidate (compiled 10-package MoonBit
 * `v5_browser/bridge` + pure WebGL2 GLSL ES 3.00 candidate `v5-candidate-gl.mjs`,
 * served under strict CSP via `tools/jenevelle-v5-qa/server.mjs` on ephemeral port 0)
 * against the IMMUTABLE frozen reference envelope (`frozen-envelope.json`,
 * sha256 `088b2afdc158ee81b4a3e34f48399003f46bd36cfe3cd91c481124e41ce0c876`).
 *
 * Covers:
 * - `SWB5-068`: Live candidate-to-Blender identity gating through compiled MoonBit
 *   `v5_lookdev` calling proved kernel `v5_proofs::capture_identity_equal` (positive
 *   5 fixtures + live single-field identity mismatch refusal before pixel analysis).
 * - `SWB5-069`: All 72 candidate-vs-Blender B0 checks (36 Cycles + 36 EEVEE across
 *   5 fixtures and 12 ROIs) evaluated against immutable frozen midpoint thresholds,
 *   plus 5 live degraded Jenevelle v5 candidate negative controls that MUST fail!
 * - `SWB5-071`: Held v4 RC4 animated asymmetric rig round-trip preservation
 *   (`SWB4-244`) across all 4 pinned rational samples (`0/24`, `6/24`, `12/24`, `18/24`)
 *   through Blender 5.3.0 + live browser capture + compiled MoonBit `v4_publish` &
 *   `v5_lookdev::js_verify_rc4_round_trip_json` (+ 4 negative controls).
 *
 * Keeps ZERO `.py` files committed in the repository (`WD-PY-001`): the temporary
 * Blender B0 reference script is written strictly inside `--scratch-dir`.
 */

import { execFileSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import zlib from "node:zlib";
import {
  INTEGRATION_ROOT,
  JENEVELLE_LIB_DIR,
  REAL_GLB_PATH,
  brotliQ11W22Size,
  getGitTreeInfo,
  installPageTelemetry,
  launchBrowser,
  sha256Buf,
  sha256File,
} from "../jenevelle-v5-qa/browser-harness.mjs";
import { startServer } from "../jenevelle-v5-qa/server.mjs";
import { comparePairedCaptures } from "../jenevelle-v4-blender/export/compare_paired_captures.mjs";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

const BLENDER_BIN = "/home/charl/.local/bin/blender";
const DETERMINISTIC_BLENDER_ENV = {
  ...process.env,
  OMP_NUM_THREADS: "1",
  TBB_NUM_THREADS: "1",
  OPENBLAS_NUM_THREADS: "1",
  MKL_NUM_THREADS: "1",
};
const WIDTH = 960;
const HEIGHT = 540;
const YFOV_DEG = 38.0;
const NEAR_M = 0.1;
const FAR_M = 50.0;
const EXPECTED_FROZEN_ENVELOPE_SHA256 =
  "088b2afdc158ee81b4a3e34f48399003f46bd36cfe3cd91c481124e41ce0c876";
const FROZEN_ENVELOPE_PATH = path.join(__dirname, "frozen-envelope.json");
const CANDIDATE_GL_PATH = path.join(__dirname, "v5-candidate-gl.mjs");
const DEFAULT_OUTPUT_EVAL_PATH = path.join(__dirname, "candidate-evaluation.json");
const SHIPPED_BRIDGE_PATH = path.join(
  INTEGRATION_ROOT,
  "tools/jenevelle-v5-qa/integration/deferred/v5-browser-bridge.mjs",
);
const DEFAULT_SCRATCH_ROOT =
  process.env.V5_LOOKDEV_W3_SCRATCH || "/home/charl/.cache/ai-scratch/v5-r4a-n06/eval";

function parseCliArgs(argv) {
  let outPath = DEFAULT_OUTPUT_EVAL_PATH;
  let scratchRoot = DEFAULT_SCRATCH_ROOT;
  for (let i = 0; i < argv.length; i += 1) {
    const a = argv[i];
    if (a === "--out") {
      if (i + 1 >= argv.length) {
        console.error("Missing value for --out");
        process.exit(64);
      }
      outPath = path.resolve(argv[++i]);
    } else if (a.startsWith("--out=")) {
      outPath = path.resolve(a.slice("--out=".length));
    } else if (a === "--scratch-dir") {
      if (i + 1 >= argv.length) {
        console.error("Missing value for --scratch-dir");
        process.exit(64);
      }
      scratchRoot = path.resolve(argv[++i]);
    } else if (a.startsWith("--scratch-dir=")) {
      scratchRoot = path.resolve(a.slice("--scratch-dir=".length));
    } else {
      console.error(`Unknown or disallowed CLI argument: ${a}`);
      process.exit(64);
    }
  }
  return { outPath, scratchRoot };
}

const V4_BLENDER_CAPTURE_SCRIPT = path.join(
  INTEGRATION_ROOT,
  "tools/jenevelle-v4-blender/export/capture_blender_reference.py",
);
const V4_BROWSER_CAPTURE_SCRIPT = path.join(
  INTEGRATION_ROOT,
  "tools/jenevelle-v4-browser-qa/capture-roundtrip.mjs",
);

// 24 classic Macbeth ColorChecker linear Rec.709 albedos (6 cols x 4 rows, top-to-bottom).
const MACBETH_LINEAR_RGB = [
  [0.171, 0.082, 0.056], [0.578, 0.305, 0.219], [0.114, 0.198, 0.337], [0.105, 0.147, 0.054], [0.223, 0.216, 0.445], [0.133, 0.509, 0.397],
  [0.723, 0.205, 0.028], [0.068, 0.105, 0.397], [0.546, 0.095, 0.125], [0.112, 0.044, 0.144], [0.337, 0.503, 0.051], [0.768, 0.371, 0.025],
  [0.024, 0.054, 0.328], [0.068, 0.314, 0.070], [0.434, 0.037, 0.045], [0.831, 0.578, 0.014], [0.497, 0.091, 0.305], [0.005, 0.242, 0.386],
  [0.900, 0.900, 0.900], [0.591, 0.591, 0.591], [0.362, 0.362, 0.362], [0.198, 0.198, 0.198], [0.090, 0.090, 0.090], [0.031, 0.031, 0.031],
];

// Exact pinned ROI boxes matching Wave 2 frozen-envelope.json
const FIXTURE_ROI_SPECS = {
  macbeth_chart: {
    clip_id: "static",
    sample_num: 0,
    sample_den: 1,
    rois: [
      { roi_id: "macbeth_neutral_patches", box: { x: 255, y: 315, w: 450, h: 95 } },
      { roi_id: "macbeth_color_midtones", box: { x: 255, y: 120, w: 450, h: 290 } },
    ],
  },
  grayball: {
    clip_id: "static",
    sample_num: 0,
    sample_den: 1,
    rois: [
      { roi_id: "grayball_diffuse_patch", box: { x: 355, y: 185, w: 125, h: 125 } },
      { roi_id: "grayball_midtones", box: { x: 345, y: 195, w: 145, h: 145 } },
      { roi_id: "grayball_contact_shadow_mask", box: { x: 565, y: 338, w: 108, h: 56 } },
    ],
  },
  chrome_sphere: {
    clip_id: "static",
    sample_num: 0,
    sample_den: 1,
    rois: [
      { roi_id: "chrome_sphere_reflection_peak", box: { x: 296, y: 221, w: 26, h: 40 } },
      { roi_id: "chrome_sphere_highlight_width", box: { x: 510, y: 155, w: 230, h: 230 } },
    ],
  },
  material_ball: {
    clip_id: "static",
    sample_num: 0,
    sample_den: 1,
    rois: [
      { roi_id: "material_ball_texture_lobe", box: { x: 225, y: 160, w: 220, h: 220 } },
      { roi_id: "material_ball_grazing_sheen", box: { x: 540, y: 185, w: 170, h: 170 } },
    ],
  },
  animated_asymmetric_rig: {
    clip_id: "walk_cycle_01",
    sample_num: 6,
    sample_den: 24,
    rois: [
      { roi_id: "rig_shade_roi", box: { x: 435, y: 145, w: 70, h: 70 } },
      { roi_id: "rig_caster_roi", box: { x: 515, y: 422, w: 190, h: 24 } },
      { roi_id: "rig_post_roi", box: { x: 350, y: 125, w: 280, h: 285 } },
    ],
  },
};

// Live degraded Jenevelle v5 candidate negative controls that MUST fail frozen thresholds
const LIVE_DEGRADED_CONTROLS = [
  {
    control_id: "candidate_degraded_exposure_plus_third_stop",
    fixture_id: "macbeth_chart",
    degrade_mode: "exposure_plus_third_stop",
    roi_id: "macbeth_neutral_patches",
    metric: "mean_linear_rgb_err",
  },
  {
    control_id: "candidate_degraded_double_srgb_transfer",
    fixture_id: "macbeth_chart",
    degrade_mode: "double_srgb_transfer",
    roi_id: "macbeth_color_midtones",
    metric: "ciede2000_d65_lab",
  },
  {
    control_id: "candidate_degraded_sheen_lobe_removal",
    fixture_id: "material_ball",
    degrade_mode: "sheen_lobe_removal",
    roi_id: "material_ball_grazing_sheen",
    metric: "ciede2000_d65_lab",
  },
  {
    control_id: "candidate_degraded_rig_key_light_minus_30pct",
    fixture_id: "animated_asymmetric_rig",
    degrade_mode: "rig_key_light_minus_30pct",
    roi_id: "rig_shade_roi",
    metric: "mean_linear_rgb_err",
  },
  {
    control_id: "candidate_degraded_rig_primary_caster_disabled",
    fixture_id: "animated_asymmetric_rig",
    degrade_mode: "rig_primary_caster_disabled",
    roi_id: "rig_caster_roi",
    metric: "mean_linear_rgb_err",
  },
];

// --- Minimal deterministic PNG encoder / decoder ---
const CRC_TABLE = (() => {
  const t = new Uint32Array(256);
  for (let n = 0; n < 256; n++) {
    let c = n;
    for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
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
  const len = Buffer.alloc(4);
  len.writeUInt32BE(data.length, 0);
  const tbuf = Buffer.from(type, "ascii");
  const crcBuf = Buffer.alloc(4);
  crcBuf.writeUInt32BE(crc32(Buffer.concat([tbuf, data])), 0);
  return Buffer.concat([len, tbuf, data, crcBuf]);
}

function encodeRgbPng(rgbU8, width, height) {
  const sig = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]);
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(width, 0);
  ihdr.writeUInt32BE(height, 4);
  ihdr[8] = 8;
  ihdr[9] = 2;
  const stride = width * 3;
  const raw = Buffer.alloc((stride + 1) * height);
  for (let y = 0; y < height; y++) {
    const dstRow = y * (stride + 1);
    raw[dstRow] = 0;
    const srcRow = y * stride;
    for (let x = 0; x < stride; x++) raw[dstRow + 1 + x] = rgbU8[srcRow + x];
  }
  const idat = zlib.deflateSync(raw, { level: 6 });
  return Buffer.concat([sig, pngChunk("IHDR", ihdr), pngChunk("IDAT", idat), pngChunk("IEND", Buffer.alloc(0))]);
}

function decodePngRgbU8(pngBuf) {
  let pos = 8;
  let width = 0, height = 0, bitDepth = 0, colorType = 0;
  const idats = [];
  while (pos < pngBuf.length) {
    const len = pngBuf.readUInt32BE(pos);
    const type = pngBuf.toString("ascii", pos + 4, pos + 8);
    const data = pngBuf.subarray(pos + 8, pos + 8 + len);
    if (type === "IHDR") {
      width = data.readUInt32BE(0);
      height = data.readUInt32BE(4);
      bitDepth = data[8];
      colorType = data[9];
    } else if (type === "IDAT") {
      idats.push(data);
    } else if (type === "IEND") {
      break;
    }
    pos += 12 + len;
  }
  if (bitDepth !== 8 || (colorType !== 2 && colorType !== 6)) {
    throw new Error(`Unsupported PNG format bitDepth=${bitDepth} colorType=${colorType}`);
  }
  const bpp = colorType === 6 ? 4 : 3;
  const stride = width * bpp;
  const raw = zlib.inflateSync(Buffer.concat(idats));
  const recon = new Uint8Array(height * stride);
  for (let y = 0; y < height; y++) {
    const filter = raw[y * (stride + 1)];
    const srcOff = y * (stride + 1) + 1;
    const dstOff = y * stride;
    for (let i = 0; i < stride; i++) {
      const x = raw[srcOff + i];
      const a = i >= bpp ? recon[dstOff + i - bpp] : 0;
      const b = y > 0 ? recon[dstOff - stride + i] : 0;
      const c = y > 0 && i >= bpp ? recon[dstOff - stride + i - bpp] : 0;
      let val = x;
      if (filter === 1) val = (x + a) & 0xff;
      else if (filter === 2) val = (x + b) & 0xff;
      else if (filter === 3) val = (x + ((a + b) >> 1)) & 0xff;
      else if (filter === 4) {
        const p = a + b - c;
        const pa = Math.abs(p - a), pb = Math.abs(p - b), pc = Math.abs(p - c);
        const pr = pa <= pb && pa <= pc ? a : pb <= pc ? b : c;
        val = (x + pr) & 0xff;
      }
      recon[dstOff + i] = val;
    }
  }
  const rgb = new Uint8Array(width * height * 3);
  for (let i = 0, j = 0; i < width * height; i++, j += bpp) {
    rgb[i * 3] = recon[j];
    rgb[i * 3 + 1] = recon[j + 1];
    rgb[i * 3 + 2] = recon[j + 2];
  }
  return { width, height, rgb };
}

function loadF32(filePath) {
  const buf = fs.readFileSync(filePath);
  const ab = new ArrayBuffer(buf.byteLength);
  new Uint8Array(ab).set(buf);
  return new Float32Array(ab);
}

// --- Shared deterministic HDR environment & material_ball texture (identical to Wave 2) ---
function buildSharedHdrEnvironment(envW = 256, envH = 128) {
  const sx = 0.28, sy = 0.42, sz = 0.863;
  const sLen = Math.hypot(sx, sy, sz);
  const sunDir = [sx / sLen, sy / sLen, sz / sLen];
  const rgbeBytes = new Uint8Array(envW * envH * 4);
  for (let y = 0; y < envH; y++) {
    const theta = ((y + 0.5) / envH) * Math.PI;
    const sinT = Math.sin(theta), cosT = Math.cos(theta);
    for (let x = 0; x < envW; x++) {
      const u = (x + 0.5) / envW;
      const phi = (u - 0.5) * 2.0 * Math.PI;
      const dx = Math.cos(phi) * sinT;
      const dy = cosT;
      const dz = Math.sin(phi) * sinT;
      const skyMix = 0.5 * (dy + 1.0);
      let r = 0.08 + 0.24 * skyMix;
      let g = 0.09 + 0.27 * skyMix;
      let b = 0.11 + 0.34 * skyMix;
      const dotSun = Math.max(0.0, dx * sunDir[0] + dy * sunDir[1] + dz * sunDir[2]);
      const sunLobe = 24.0 * Math.pow(dotSun, 96.0) + 1.8 * Math.pow(dotSun, 12.0);
      r += sunLobe * 1.05; g += sunLobe * 0.98; b += sunLobe * 0.88;
      const maxC = Math.max(r, g, b);
      const o4 = (y * envW + x) * 4;
      if (maxC < 1e-32) {
        rgbeBytes[o4] = 0; rgbeBytes[o4 + 1] = 0; rgbeBytes[o4 + 2] = 0; rgbeBytes[o4 + 3] = 0;
      } else {
        const exp = Math.floor(Math.log2(maxC)) + 1;
        const scale = Math.pow(2.0, -exp) * 256.0;
        rgbeBytes[o4] = Math.min(255, Math.floor(r * scale));
        rgbeBytes[o4 + 1] = Math.min(255, Math.floor(g * scale));
        rgbeBytes[o4 + 2] = Math.min(255, Math.floor(b * scale));
        rgbeBytes[o4 + 3] = Math.max(0, Math.min(255, exp + 128));
      }
    }
  }
  const rleChunks = [];
  for (let y = 0; y < envH; y++) {
    rleChunks.push(Buffer.from([2, 2, (envW >> 8) & 0xff, envW & 0xff]));
    for (let ch = 0; ch < 4; ch++) {
      let x = 0;
      while (x < envW) {
        const chunkLen = Math.min(128, envW - x);
        const raw = Buffer.alloc(1 + chunkLen);
        raw[0] = chunkLen;
        for (let k = 0; k < chunkLen; k++) raw[1 + k] = rgbeBytes[(y * envW + x + k) * 4 + ch];
        rleChunks.push(raw);
        x += chunkLen;
      }
    }
  }
  const header = Buffer.from(`#?RADIANCE\nFORMAT=32-bit_rle_rgbe\n\n-Y ${envH} +X ${envW}\n`, "ascii");
  const hdrBuf = Buffer.concat([header, ...rleChunks]);
  return { hdrBuf, digest: sha256Buf(hdrBuf) };
}

function buildMaterialBallTexture(size = 256) {
  const rgb = new Uint8Array(size * size * 3);
  for (let y = 0; y < size; y++) {
    for (let x = 0; x < size; x++) {
      const cx = (x >> 5) & 1;
      const cy = (y >> 5) & 1;
      const idx = (y * size + x) * 3;
      if ((cx ^ cy) === 0) {
        rgb[idx] = 165; rgb[idx + 1] = 92; rgb[idx + 2] = 68;
      } else {
        rgb[idx] = 64; rgb[idx + 1] = 132; rgb[idx + 2] = 148;
      }
    }
  }
  const pngBuf = encodeRgbPng(rgb, size, size);
  return { pngBuf, digest: sha256Buf(pngBuf) };
}

// --- Compile both MoonBit JS targets into scratch ---
function buildMoonBitArtifacts(scratchDir) {
  const targetDir = path.join(scratchDir, "moon-build");
  fs.mkdirSync(targetDir, { recursive: true });
  const lookdevJs = path.join(targetDir, "js/debug/build/v5_lookdev/js_export/js_export.js");
  if (!fs.existsSync(lookdevJs)) {
    execFileSync(
      "moon",
      ["build", "--frozen", "--deny-warn", "--target-dir", targetDir, "--target", "js", "v5_lookdev/js_export"],
      { cwd: JENEVELLE_LIB_DIR, stdio: "inherit" },
    );
  }
  const bridgeJs = path.join(targetDir, "js/release/build/v5_browser/bridge/bridge.js");
  if (!fs.existsSync(bridgeJs)) {
    execFileSync(
      "moon",
      ["build", "--frozen", "--deny-warn", "--release", "--target-dir", targetDir, "--target", "js", "v5_browser/bridge"],
      { cwd: JENEVELLE_LIB_DIR, stdio: "inherit" },
    );
  }
  if (!fs.existsSync(lookdevJs) || !fs.existsSync(bridgeJs)) {
    throw new Error(`Missing compiled MoonBit JS artifacts: ${lookdevJs}, ${bridgeJs}`);
  }
  return { lookdevJs, bridgeJs };
}

// --- Regenerate deterministic Blender 5.3.0 B0 references strictly inside scratch ---
function ensureBlenderB0References(scratchDir, hdrPath, texPath) {
  const outDir = path.join(scratchDir, "blender-b0");
  fs.mkdirSync(outDir, { recursive: true });
  const fixtures = Object.keys(FIXTURE_ROI_SPECS);
  const allPresent = fixtures.every((fid) =>
    ["cycles", "eevee"].every(
      (eng) =>
        fs.existsSync(path.join(outDir, `${fid}_${eng}_B0.png`)) &&
        fs.existsSync(path.join(outDir, `${fid}_${eng}_B0.f32`)) &&
        fs.existsSync(path.join(outDir, `${fid}_${eng}_B0.meta.json`)),
    ),
  );
  if (allPresent) return outDir;

  const scriptPath = path.join(scratchDir, "blender_b0_ref.py");
  const scriptSource = `import bpy, hashlib, json, math, os, struct
from mathutils import Vector

OUT_DIR = ${JSON.stringify(outDir)}
HDR_PATH = ${JSON.stringify(hdrPath)}
TEX_PATH = ${JSON.stringify(texPath)}
GLB_PATH = ${JSON.stringify(REAL_GLB_PATH)}
WIDTH = ${WIDTH}
HEIGHT = ${HEIGHT}
YFOV_DEG = ${YFOV_DEG}
MACBETH = ${JSON.stringify(MACBETH_LINEAR_RGB)}

def g2b(v):
    return Vector((v[0], -v[2], v[1]))

def b2g(v):
    return (v.x, v.z, -v.y)

def fmt3(x):
    return f"{0.0 if abs(x) < 5e-4 else x:.3f}"

def sha256_file_hex(p):
    h = hashlib.sha256()
    with open(p, "rb") as fh:
        h.update(fh.read())
    return h.hexdigest()

def sha256_text_hex(s):
    return hashlib.sha256(s.encode("utf-8")).hexdigest()

def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.resolution_x = WIDTH
    scene.render.resolution_y = HEIGHT
    scene.render.resolution_percentage = 100
    scene.render.pixel_aspect_x = 1.0
    scene.render.pixel_aspect_y = 1.0
    scene.view_settings.view_transform = "Khronos PBR Neutral"
    scene.view_settings.look = "None"
    scene.view_settings.exposure = 0.0
    scene.view_settings.gamma = 1.0
    scene.render.dither_intensity = 0.0
    return scene

def add_camera(scene, eye_g, target_g):
    cam_data = bpy.data.cameras.new("LookdevCam")
    cam_data.lens_unit = "FOV"
    cam_data.sensor_fit = "VERTICAL"
    cam_data.angle = math.radians(YFOV_DEG)
    cam_data.clip_start = ${NEAR_M}
    cam_data.clip_end = ${FAR_M}
    cam_obj = bpy.data.objects.new("LookdevCam", cam_data)
    scene.collection.objects.link(cam_obj)
    e = g2b(eye_g)
    t = g2b(target_g)
    cam_obj.location = e
    cam_obj.rotation_euler = (t - e).to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam_obj
    return cam_obj

def set_world_solid(scene, rgb, strength=1.0):
    world = bpy.data.worlds.new("LookdevWorld")
    scene.world = world
    world.use_nodes = True
    nt = world.node_tree
    nt.nodes.clear()
    bg = nt.nodes.new("ShaderNodeBackground")
    bg.inputs["Color"].default_value = (rgb[0], rgb[1], rgb[2], 1.0)
    bg.inputs["Strength"].default_value = strength
    out = nt.nodes.new("ShaderNodeOutputWorld")
    nt.links.new(bg.outputs["Background"], out.inputs["Surface"])

def set_world_hdr(scene, hdr_path):
    world = bpy.data.worlds.new("LookdevHdrWorld")
    scene.world = world
    world.use_nodes = True
    nt = world.node_tree
    nt.nodes.clear()
    tc = nt.nodes.new("ShaderNodeTexCoord")
    mp = nt.nodes.new("ShaderNodeMapping")
    mp.inputs["Rotation"].default_value = (0.0, 0.0, 0.0)
    env = nt.nodes.new("ShaderNodeTexEnvironment")
    img = bpy.data.images.load(hdr_path, check_existing=True)
    img.colorspace_settings.name = "Linear Rec.709"
    env.image = img
    bg = nt.nodes.new("ShaderNodeBackground")
    bg.inputs["Strength"].default_value = 1.0
    out = nt.nodes.new("ShaderNodeOutputWorld")
    nt.links.new(tc.outputs["Generated"], mp.inputs["Vector"])
    nt.links.new(mp.outputs["Vector"], env.inputs["Vector"])
    nt.links.new(env.outputs["Color"], bg.inputs["Color"])
    nt.links.new(bg.outputs["Background"], out.inputs["Surface"])

def add_sun(scene, dir_to_light_g, energy, color=(1.0, 1.0, 1.0), cast_shadow=True):
    ld = bpy.data.lights.new("KeySun", type="SUN")
    ld.energy = energy
    ld.color = color
    ld.angle = 0.0
    ld.use_shadow = cast_shadow
    lo = bpy.data.objects.new("KeySun", ld)
    scene.collection.objects.link(lo)
    d = g2b(dir_to_light_g).normalized()
    lo.location = d * 6.0
    lo.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    return lo

def make_bsdf_mat(name, base_rgb, metallic=0.0, roughness=1.0, spec=0.0, sheen=0.0, sheen_rough=0.35, sheen_tint=(1.0, 1.0, 1.0), tex_path=None):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (base_rgb[0], base_rgb[1], base_rgb[2], 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Specular IOR Level"].default_value = spec
    bsdf.inputs["Sheen Weight"].default_value = sheen
    bsdf.inputs["Sheen Roughness"].default_value = sheen_rough
    bsdf.inputs["Sheen Tint"].default_value = (sheen_tint[0], sheen_tint[1], sheen_tint[2], 1.0)
    if tex_path is not None:
        tex = nt.nodes.new("ShaderNodeTexImage")
        img = bpy.data.images.load(tex_path, check_existing=True)
        img.colorspace_settings.name = "sRGB"
        tex.image = img
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    return mat

def add_plane(scene, name, pos_g, size_x, size_y, rot_x_deg, mat):
    # Pure deterministic mesh.from_pydata (avoids Blender 5.3 BMesh pointer-order variance)
    mesh = bpy.data.meshes.new(name + "Mesh")
    verts = [(-0.5, -0.5, 0.0), (0.5, -0.5, 0.0), (0.5, 0.5, 0.0), (-0.5, 0.5, 0.0)]
    faces = [(0, 1, 2, 3)]
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    uv_layer = mesh.uv_layers.new(name="UVMap")
    for li, uv in zip(mesh.polygons[0].loop_indices, [(0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0)]):
        uv_layer.data[li].uv = uv
    mesh.materials.append(mat)
    obj = bpy.data.objects.new(name, mesh)
    obj.location = g2b(pos_g)
    obj.scale = (size_x, size_y, 1.0)
    obj.rotation_euler = (math.radians(rot_x_deg), 0.0, 0.0)
    scene.collection.objects.link(obj)
    return obj

def add_sphere(scene, name, pos_g, radius, mat, segs=64, rings=32):
    # Pure deterministic UV sphere via mesh.from_pydata: avoids Blender 5.3.0
    # primitive_uv_sphere_add BMesh randomized polygon/loop order under ASLR (V5-R3-C01).
    verts = [(0.0, 0.0, radius)]
    for r in range(1, rings):
        theta = math.pi * r / rings
        sin_t = math.sin(theta)
        cos_t = math.cos(theta)
        for s in range(segs):
            phi = 2.0 * math.pi * s / segs
            verts.append((radius * sin_t * math.cos(phi), radius * sin_t * math.sin(phi), radius * cos_t))
    bot_idx = len(verts)
    verts.append((0.0, 0.0, -radius))

    faces = []
    face_uvs = []
    v_r1 = 1.0 - 1.0 / rings
    for s in range(segs):
        s_next = (s + 1) % segs
        faces.append((0, 1 + s, 1 + s_next))
        face_uvs.append([((s + 0.5) / segs, 1.0), (s / segs, v_r1), ((s + 1) / segs, v_r1)])
    for r in range(1, rings - 1):
        row0 = 1 + (r - 1) * segs
        row1 = 1 + r * segs
        v0 = 1.0 - r / rings
        v1 = 1.0 - (r + 1) / rings
        for s in range(segs):
            s_next = (s + 1) % segs
            u0 = s / segs
            u1 = (s + 1) / segs
            faces.append((row0 + s, row1 + s, row1 + s_next, row0 + s_next))
            face_uvs.append([(u0, v0), (u0, v1), (u1, v1), (u1, v0)])
    last_row = 1 + (rings - 2) * segs
    v_last = 1.0 / rings
    for s in range(segs):
        s_next = (s + 1) % segs
        faces.append((last_row + s, bot_idx, last_row + s_next))
        face_uvs.append([(s / segs, v_last), ((s + 0.5) / segs, 0.0), ((s + 1) / segs, v_last)])

    mesh = bpy.data.meshes.new(name + "Mesh")
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    for p in mesh.polygons:
        p.use_smooth = True
    uv_layer = mesh.uv_layers.new(name="UVMap")
    for poly, uvs in zip(mesh.polygons, face_uvs):
        for li, uv in zip(poly.loop_indices, uvs):
            uv_layer.data[li].uv = uv
    mesh.materials.append(mat)
    obj = bpy.data.objects.new(name, mesh)
    obj.location = g2b(pos_g)
    scene.collection.objects.link(obj)
    return obj

def build_fixture(fixture_id):
    scene = clear_scene()
    if fixture_id == "macbeth_chart":
        add_camera(scene, [0.0, 0.0, 3.2], [0.0, 0.0, 0.0])
        set_world_solid(scene, (0.04, 0.04, 0.04), 1.0)
        add_sun(scene, [0.0, 0.0, 1.0], 2.6, cast_shadow=False)
        board_mat = make_bsdf_mat("BoardMat", (0.03, 0.03, 0.03), roughness=1.0, spec=0.0)
        add_plane(scene, "Board", [0.0, 0.0, -0.02], 2.2, 1.5, 90.0, board_mat)
        pw, ph, gap = 0.28, 0.28, 0.04
        for row in range(4):
            for col in range(6):
                idx = row * 6 + col
                cx = (col - 2.5) * (pw + gap)
                cy = (1.5 - row) * (ph + gap)
                m = make_bsdf_mat(f"Patch_{idx}", MACBETH[idx], roughness=1.0, spec=0.0)
                add_plane(scene, f"Patch_{idx}", [cx, cy, 0.0], pw, ph, 90.0, m)
    elif fixture_id == "grayball":
        add_camera(scene, [0.0, 1.35, 3.45], [0.22, 0.50, 0.0])
        set_world_solid(scene, (0.06, 0.06, 0.06), 1.0)
        add_sun(scene, [-0.65, 0.72, 0.25], 2.8, cast_shadow=True)
        ground_mat = make_bsdf_mat("GroundMat", (0.42, 0.42, 0.42), roughness=1.0, spec=0.0)
        add_plane(scene, "Ground", [0.0, 0.0, 0.0], 10.0, 10.0, 0.0, ground_mat)
        ball_mat = make_bsdf_mat("GrayballMat", (0.18, 0.18, 0.18), roughness=1.0, spec=0.0)
        add_sphere(scene, "Grayball", [-0.15, 0.65, 0.0], 0.65, ball_mat)
    elif fixture_id == "chrome_sphere":
        add_camera(scene, [0.0, 0.15, 3.6], [0.0, 0.0, 0.0])
        set_world_hdr(scene, HDR_PATH)
        chrome_mat = make_bsdf_mat("ChromeMat", (0.95, 0.95, 0.95), metallic=1.0, roughness=0.08, spec=0.5)
        rough_mat = make_bsdf_mat("RoughMetalMat", (0.95, 0.95, 0.95), metallic=1.0, roughness=0.25, spec=0.5)
        add_sphere(scene, "ChromePeakSphere", [-0.82, 0.0, 0.0], 0.62, chrome_mat)
        add_sphere(scene, "ChromeRoughSphere", [0.82, 0.0, 0.0], 0.62, rough_mat)
    elif fixture_id == "material_ball":
        add_camera(scene, [0.0, 0.15, 3.6], [0.0, 0.0, 0.0])
        set_world_solid(scene, (0.07, 0.08, 0.10), 1.0)
        add_sun(scene, [0.45, 0.55, 0.70], 2.6, cast_shadow=False)
        tex_mat = make_bsdf_mat("TexLobeMat", (1.0, 1.0, 1.0), metallic=0.0, roughness=0.75, spec=0.25, tex_path=TEX_PATH)
        sheen_mat = make_bsdf_mat("SheenMat", (0.05, 0.07, 0.14), metallic=0.0, roughness=0.92, spec=0.0, sheen=1.0, sheen_rough=0.65, sheen_tint=(0.95, 0.80, 0.62))
        s1 = add_sphere(scene, "TexSphere", [-0.82, 0.0, 0.0], 0.62, tex_mat)
        s1.rotation_euler = (0.0, 0.0, math.radians(90.0))
        add_sphere(scene, "SheenSphere", [0.82, 0.0, 0.0], 0.62, sheen_mat)
    elif fixture_id == "animated_asymmetric_rig":
        bpy.ops.import_scene.gltf(filepath=GLB_PATH)
        scene = bpy.context.scene
        scene.render.resolution_x = WIDTH
        scene.render.resolution_y = HEIGHT
        scene.render.resolution_percentage = 100
        scene.view_settings.view_transform = "Khronos PBR Neutral"
        scene.view_settings.look = "None"
        scene.view_settings.exposure = 0.0
        scene.view_settings.gamma = 1.0
        scene.render.dither_intensity = 0.0
        scene.render.fps = 24
        scene.frame_set(7)
        add_camera(scene, [1.9, 1.45, 3.15], [-0.12, 0.72, -0.05])
        set_world_solid(scene, (0.025, 0.028, 0.032), 1.0)
        add_sun(scene, [-0.55, 0.80, 0.30], 3.2, cast_shadow=True)
        ground_mat = make_bsdf_mat("RigGroundMat", (0.38, 0.39, 0.41), roughness=1.0, spec=0.0)
        add_plane(scene, "RigGround", [0.0, 0.0, 0.0], 12.0, 12.0, 0.0, ground_mat)
        rig_mat = make_bsdf_mat("RigShadeMat", (0.48, 0.36, 0.28), metallic=0.0, roughness=0.90, spec=0.0)
        for obj in scene.objects:
            if obj.type == "MESH" and obj.name != "RigGround":
                obj.data.materials.clear()
                obj.data.materials.append(rig_mat)
    return scene

def render_b0(scene, fixture_id, engine_key, tag):
    if engine_key == "cycles":
        scene.render.engine = "CYCLES"
        scene.render.threads_mode = "FIXED"
        scene.render.threads = 1
        if hasattr(scene.render, "use_persistent_data"):
            scene.render.use_persistent_data = False
        scene.cycles.device = "CPU"
        # Lock Cycles CPU to 100% deterministic single-threaded execution (V5-R3-C01)
        scene.cycles.use_light_tree = False
        scene.cycles.samples = 64 if fixture_id == "chrome_sphere" else 24
        scene.cycles.use_adaptive_sampling = False
        scene.cycles.use_denoising = False
        scene.cycles.use_animated_seed = False
        scene.cycles.seed = 42
        scene.cycles.use_auto_tile = False
        scene.cycles.debug_use_spatial_splits = False
        if hasattr(scene.cycles, "use_guiding"):
            scene.cycles.use_guiding = False
        if hasattr(scene.cycles, "use_persistent_data"):
            scene.cycles.use_persistent_data = False
        scene.cycles.max_bounces = 1
        scene.cycles.diffuse_bounces = 0
        scene.cycles.glossy_bounces = 1
        scene.cycles.caustics_reflective = False
        scene.cycles.caustics_refractive = False
    else:
        scene.render.engine = "BLENDER_EEVEE"
        if hasattr(scene.eevee, "use_raytracing"):
            scene.eevee.use_raytracing = False
        if hasattr(scene.eevee, "use_shadows"):
            scene.eevee.use_shadows = True
        if hasattr(scene.eevee, "clamp_surface_direct"):
            scene.eevee.clamp_surface_direct = 30.0
        if hasattr(scene.eevee, "clamp_surface_indirect"):
            scene.eevee.clamp_surface_indirect = 30.0
        scene.eevee.taa_render_samples = 16

    exr_path = os.path.join(OUT_DIR, f"{tag}.exr")
    png_path = os.path.join(OUT_DIR, f"{tag}.png")
    f32_path = os.path.join(OUT_DIR, f"{tag}.f32")

    scene.render.image_settings.file_format = "OPEN_EXR"
    scene.render.image_settings.color_mode = "RGB"
    scene.render.image_settings.color_depth = "32"
    scene.render.image_settings.exr_codec = "NONE"
    scene.render.filepath = exr_path
    bpy.ops.render.render(write_still=True)

    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGB"
    scene.render.image_settings.color_depth = "8"
    scene.render.image_settings.compression = 15
    bpy.data.images["Render Result"].save_render(png_path, scene=scene)

    img = bpy.data.images.load(exr_path)
    px = list(img.pixels[:])
    w, h = img.size[0], img.size[1]
    out_floats = bytearray(w * h * 3 * 4)
    pos = 0
    for y_top in range(h):
        y_bot = h - 1 - y_top
        row_off = y_bot * w * 4
        for x in range(w):
            i = row_off + x * 4
            struct.pack_into("<fff", out_floats, pos, px[i], px[i + 1], px[i + 2])
            pos += 12
    with open(f32_path, "wb") as fh:
        fh.write(out_floats)
    bpy.data.images.remove(img)
    os.remove(exr_path)

    # Emit independently observed Blender scene identity sidecar directly from bpy.context.scene
    depsgraph = bpy.context.evaluated_depsgraph_get()
    cam_obj = scene.camera
    cam_eval = cam_obj.evaluated_get(depsgraph)
    eye_g = b2g(cam_eval.matrix_world.to_translation())
    fwd_b = (cam_eval.matrix_world.to_quaternion() @ Vector((0.0, 0.0, -1.0))).normalized()
    fwd_g = b2g(fwd_b)
    yfov_deg = math.degrees(cam_obj.data.angle)
    cam_str = (
        f"eye={fmt3(eye_g[0])},{fmt3(eye_g[1])},{fmt3(eye_g[2])}"
        f"|fwd={fmt3(fwd_g[0])},{fmt3(fwd_g[1])},{fmt3(fwd_g[2])}"
        f"|yfov={fmt3(yfov_deg)}|near={fmt3(cam_obj.data.clip_start)}|far={fmt3(cam_obj.data.clip_end)}"
    )
    mesh_count = sum(
        1 for o in scene.objects
        if o.type == "MESH" and not o.hide_render and not any(c.hide_render for c in o.users_collection)
    )
    res_w = int(scene.render.resolution_x)
    res_h = int(scene.render.resolution_y)
    fixture_digest = sha256_text_hex(f"fixture:{fixture_id}|meshes={mesh_count}|res={res_w}x{res_h}")

    env_nodes = [n for n in scene.world.node_tree.nodes if n.type == "TEX_ENVIRONMENT"] if scene.world and scene.world.use_nodes else []
    bg_nodes = [n for n in scene.world.node_tree.nodes if n.type == "BACKGROUND"] if scene.world and scene.world.use_nodes else []
    is_hdr_world = len(env_nodes) > 0 and env_nodes[0].image is not None
    if is_hdr_world:
        hdr_path_loaded = bpy.path.abspath(env_nodes[0].image.filepath)
        hdr_digest = sha256_file_hex(hdr_path_loaded)
    else:
        bg_c = bg_nodes[0].inputs["Color"].default_value
        hdr_digest = sha256_text_hex(f"solid_world:{fmt3(bg_c[0])},{fmt3(bg_c[1])},{fmt3(bg_c[2])}")

    if fixture_id == "animated_asymmetric_rig":
        scene_asset_digest = sha256_file_hex(GLB_PATH)
    elif fixture_id == "material_ball":
        tex_imgs = [i for i in bpy.data.images if i.filepath and os.path.basename(i.filepath) == os.path.basename(TEX_PATH)]
        scene_asset_digest = sha256_file_hex(bpy.path.abspath(tex_imgs[0].filepath) if tex_imgs else TEX_PATH)
    elif fixture_id == "chrome_sphere":
        scene_asset_digest = hdr_digest
    else:
        scene_asset_digest = sha256_text_hex(f"procedural:{fixture_id}:meshes={mesh_count}")

    sun_objs = [o for o in scene.objects if o.type == "LIGHT" and o.data.type == "SUN"]
    if is_hdr_world:
        lighting_digest = sha256_text_hex(f"env=hdr|sun=none|hdr={hdr_digest}")
    else:
        sun_eval = sun_objs[0].evaluated_get(depsgraph)
        # Local +Z of Blender SUN object points toward the light source (opposite -Z emission direction)
        sdir_b = (sun_eval.matrix_world.to_quaternion() @ Vector((0.0, 0.0, 1.0))).normalized()
        sdir_g = b2g(sdir_b)
        s_energy = float(sun_objs[0].data.energy)
        s_shadow = 1 if sun_objs[0].data.use_shadow else 0
        bg_c = bg_nodes[0].inputs["Color"].default_value
        lighting_digest = sha256_text_hex(
            f"sun_dir={fmt3(sdir_g[0])},{fmt3(sdir_g[1])},{fmt3(sdir_g[2])}"
            f"|sun_energy={fmt3(s_energy)}|shadow={s_shadow}"
            f"|ambient={fmt3(bg_c[0])},{fmt3(bg_c[1])},{fmt3(bg_c[2])}"
        )

    is_rig = fixture_id == "animated_asymmetric_rig"
    vt = scene.view_settings.view_transform
    tm_label = "Neutral" if vt == "Khronos PBR Neutral" else vt
    disp_dev = scene.display_settings.display_device
    meta = {
        "source_renderer": f"blender_5_3_0_{engine_key}_bpy_scene",
        "scene_asset_digest": scene_asset_digest,
        "fixture_digest": fixture_digest,
        "clip_id": "walk_cycle_01" if is_rig else "static",
        "sample_num": int(scene.frame_current - 1) if is_rig else 0,
        "sample_den": int(scene.render.fps) if is_rig else 1,
        "camera_transform": cam_str,
        "width": res_w,
        "height": res_h,
        "hdr_env_digest": hdr_digest,
        "lighting_setup_digest": lighting_digest,
        "exposure_ev": round(float(scene.view_settings.exposure), 6),
        "output_primaries": "srgb_rec709" if disp_dev == "sRGB" else disp_dev,
        "transfer_function": "srgb_oetf" if disp_dev == "sRGB" else "unknown",
        "tonemapper": tm_label,
    }
    meta_path = os.path.join(OUT_DIR, f"{tag}.meta.json")
    with open(meta_path, "w", encoding="utf-8") as mf:
        json.dump(meta, mf, indent=2)

for fid in ["macbeth_chart", "grayball", "chrome_sphere", "material_ball", "animated_asymmetric_rig"]:
    sc = build_fixture(fid)
    render_b0(sc, fid, "cycles", f"{fid}_cycles_B0")
    render_b0(sc, fid, "eevee", f"{fid}_eevee_B0")
print("BLENDER_B0_REF_DONE")
`;
  fs.writeFileSync(scriptPath, scriptSource, "utf8");
  execFileSync(
    BLENDER_BIN,
    ["--background", "--factory-startup", "--threads", "1", "--python-exit-code", "1", "--python", scriptPath],
    { stdio: "inherit", env: DETERMINISTIC_BLENDER_ENV },
  );
  return outDir;
}

// --- ROI cropping & metric extraction helpers ---
function extractRoiCrop(linA, linB, dispA, dispB, box) {
  const pad = 6;
  const x0 = Math.max(0, box.x - pad);
  const y0 = Math.max(0, box.y - pad);
  const x1 = Math.min(WIDTH, box.x + box.w + pad);
  const y1 = Math.min(HEIGHT, box.y + box.h + pad);
  const cw = x1 - x0;
  const ch = y1 - y0;
  const total = cw * ch;
  const rLin = new Array(total * 3);
  const cLin = new Array(total * 3);
  const rSrgb = new Array(total * 3);
  const cSrgb = new Array(total * 3);
  const mask = new Array(total);
  for (let y = 0; y < ch; y++) {
    const sy = y0 + y;
    const inY = sy >= box.y && sy < box.y + box.h;
    for (let x = 0; x < cw; x++) {
      const sx = x0 + x;
      const inX = sx >= box.x && sx < box.x + box.w;
      const dst = y * cw + x;
      const src = sy * WIDTH + sx;
      mask[dst] = inX && inY ? 1 : 0;
      const d3 = dst * 3;
      const s3 = src * 3;
      rLin[d3] = linA[s3];
      rLin[d3 + 1] = linA[s3 + 1];
      rLin[d3 + 2] = linA[s3 + 2];
      cLin[d3] = linB[s3];
      cLin[d3 + 1] = linB[s3 + 1];
      cLin[d3 + 2] = linB[s3 + 2];
      rSrgb[d3] = dispA[s3] / 255.0;
      rSrgb[d3 + 1] = dispA[s3 + 1] / 255.0;
      rSrgb[d3 + 2] = dispA[s3 + 2] / 255.0;
      cSrgb[d3] = dispB[s3] / 255.0;
      cSrgb[d3 + 1] = dispB[s3 + 1] / 255.0;
      cSrgb[d3 + 2] = dispB[s3 + 2] / 255.0;
    }
  }
  return { cw, ch, rLin, cLin, rSrgb, cSrgb, mask };
}

function getMetricValue(mRes, metricKind) {
  const mr = mRes.metric_record;
  switch (metricKind) {
    case "mean_linear_rgb_err": return mr.mean_linear_rgb_err;
    case "max_linear_rgb_err": return mr.max_linear_rgb_err;
    case "ciede2000_d65_lab": return mr.ciede2000_d65_lab;
    case "one_minus_ssim_luma": return mr.one_minus_ssim_luma;
    case "hdr_peak_location_err_px": return mr.hdr_peak_location_err_px;
    case "roi_energy_rel_err": return mr.roi_energy_rel_err;
    case "highlight_width_rel_err": return mr.highlight_width_rel_err;
    default: throw new Error(`Unknown metricKind: ${metricKind}`);
  }
}

function parseSampleWire(wire) {
  const [n, d] = String(wire).split("/").map((v) => Number(v));
  return { num: n, den: d };
}

// --- Capture live Jenevelle v5 candidate inside strict-CSP server.mjs (port: 0) ---
async function captureLiveV5Candidate(bridgeJsPath, hdrBuf, texBuf, glbBuf, frozenSha, git) {
  const bridgeBuf = fs.readFileSync(bridgeJsPath);
  const bridgeSha = sha256Buf(bridgeBuf);
  const candGlBuf = fs.readFileSync(CANDIDATE_GL_PATH);
  const candGlSha = sha256Buf(candGlBuf);

  const bridgeUrlPath = `/assets/v5/compiled/v5_browser_bridge.${bridgeSha}.mjs`;
  const candGlUrlPath = `/assets/v5/lookdev/v5-candidate-gl.${candGlSha}.mjs`;

  const extraRoutes = (_req, res, url, sendHeaders) => {
    if (url.pathname === bridgeUrlPath) {
      sendHeaders(200, "application/javascript; charset=utf-8", {
        "Content-Length": String(bridgeBuf.length),
        "Cache-Control": "public, max-age=31536000, immutable",
      });
      res.end(bridgeBuf);
      return true;
    }
    if (url.pathname === candGlUrlPath) {
      sendHeaders(200, "application/javascript; charset=utf-8", {
        "Content-Length": String(candGlBuf.length),
        "Cache-Control": "public, max-age=31536000, immutable",
      });
      res.end(candGlBuf);
      return true;
    }
    if (url.pathname === "/assets/v5/lookdev/shared_env.hdr") {
      sendHeaders(200, "application/octet-stream", { "Content-Length": String(hdrBuf.length) });
      res.end(hdrBuf);
      return true;
    }
    if (url.pathname === "/assets/v5/lookdev/material_ball_tex.png") {
      sendHeaders(200, "image/png", { "Content-Length": String(texBuf.length) });
      res.end(texBuf);
      return true;
    }
    if (url.pathname === "/assets/v5/lookdev/asymmetric_rig.glb") {
      sendHeaders(200, "model/gltf-binary", { "Content-Length": String(glbBuf.length) });
      res.end(glbBuf);
      return true;
    }
    return false;
  };

  // Ephemeral port: 0 so parallel Wave 3 workers never collide
  const srv = await startServer(0, { extraRoutes });
  const launched = await launchBrowser("chromium");
  try {
    const ctx = await launched.browser.newContext({ viewport: { width: 1280, height: 720 } });
    const page = await ctx.newPage();
    const tel = await installPageTelemetry(page, { engine: launched.engine });

    await page.goto(`${srv.baseUrl}/app_fast`, { waitUntil: "load" });
    await page.waitForFunction(
      () => Boolean(window.__jenevelleV5State?.markMap?.deferred_bootstrap_admitted !== undefined),
      { timeout: 15000 },
    );

    const preImportCompiledReqs = tel.requests
      .map((r) => new URL(r.url).pathname)
      .filter((p) => p.includes("/compiled/") || p.includes("/lookdev/"));

    // Dynamically import compiled 10-package MoonBit candidate bridge + pure WebGL2 candidate renderer
    const bootMeta = await page.evaluate(
      async ({ bridgeUrl, candUrl, treeSha, envPinSha, w, h }) => {
        const bridgeMod = await import(bridgeUrl);
        const rev = "a3878669dc6f2048804109181d93856f770c4f7710c748e217486369bc332f22";
        const prof = "3478f4643c87ae2f9eba3875a125a5ab0baf5de8e0557df98bba283381054146";
        const wgpu = JSON.parse(bridgeMod.v5_assemble_candidate_json("webgpu", treeSha, rev, rev, prof, 1));
        const gl = JSON.parse(bridgeMod.v5_assemble_candidate_json("webgl2", treeSha, rev, rev, prof, 1));
        const envPath = "tools/jenevelle-v5-lookdev/frozen-envelope.json";
        // Exact 14-arg compiled ABI (`libs/jenevelle/v5_browser/bridge/exports.mbt:189`, V5-R3-C01)
        const evOk = JSON.parse(
          bridgeMod.v5_admit_evidence_json(
            "SWB5-069",
            "SWB5-069",
            treeSha,
            treeSha,
            "empirical",
            "empirical",
            "passed",
            "passed",
            "L0",
            "L0",
            envPath,
            envPath,
            envPinSha,
            envPinSha,
          ),
        );
        // Negative control on 14-arg ABI: mismatched observed_requirement_id MUST be refused
        const evNegReq = JSON.parse(
          bridgeMod.v5_admit_evidence_json(
            "SWB5-069",
            "SWB5-068",
            treeSha,
            treeSha,
            "empirical",
            "empirical",
            "passed",
            "passed",
            "L0",
            "L0",
            envPath,
            envPath,
            envPinSha,
            envPinSha,
          ),
        );
        const candMod = await import(candUrl);
        window.__v5CandRenderer = await candMod.createJenevelleV5CandidateRenderer(w, h);
        return {
          csp_policy: bridgeMod.v5_strict_csp_policy(),
          webgpu_assembly: wgpu,
          webgl2_assembly: gl,
          evidence_gate_ok: Boolean(evOk?.ok) && evNegReq?.ok === false,
          evidence_gate_positive_ok: Boolean(evOk?.ok),
          evidence_gate_neg_req_rejected: evNegReq?.ok === false,
          evidence_gate_neg_req_reason: evNegReq?.reason ?? null,
        };
      },
      {
        bridgeUrl: bridgeUrlPath,
        candUrl: candGlUrlPath,
        treeSha: git.tree,
        envPinSha: frozenSha,
        w: WIDTH,
        h: HEIGHT,
      },
    );

    const captureOne = async (fixtureId, degradeMode = "none") => {
      const raw = await page.evaluate(
        async ([fid, dm]) => window.__v5CandRenderer.renderFixture(fid, dm),
        [fixtureId, degradeMode],
      );
      const linBuf = Buffer.from(raw.linB64, "base64");
      const linF32 = new Float32Array(linBuf.buffer, linBuf.byteOffset, linBuf.byteLength / 4);
      const dispU8 = new Uint8Array(Buffer.from(raw.dispB64, "base64"));
      const pngBuf = encodeRgbPng(dispU8, WIDTH, HEIGHT);
      return {
        linF32,
        dispU8,
        linSha: sha256Buf(linBuf),
        dispRgbSha: sha256Buf(dispU8),
        pngSha: sha256Buf(pngBuf),
        pngBytes: pngBuf.length,
        glRenderer: raw.glRenderer,
        glVersion: raw.glVersion,
        maxTextureImageUnits: raw.maxTextureImageUnits,
        captureIdentity: raw.captureIdentity,
      };
    };

    const cleanCaptures = {};
    for (const fixtureId of Object.keys(FIXTURE_ROI_SPECS)) {
      console.log(`[N06-C] Capturing live Jenevelle v5 candidate: ${fixtureId}...`);
      cleanCaptures[fixtureId] = await captureOne(fixtureId, "none");
    }

    const degradedCaptures = {};
    for (const ctrl of LIVE_DEGRADED_CONTROLS) {
      console.log(`[N06-C] Capturing degraded negative control: ${ctrl.control_id}...`);
      degradedCaptures[ctrl.control_id] = await captureOne(ctrl.fixture_id, ctrl.degrade_mode);
    }

    await tel.drainCspEvents();
    await ctx.close();

    return {
      browser_version: launched.version,
      server_port: srv.port,
      compiled_bridge_artifact: {
        url_path: bridgeUrlPath,
        raw_bytes: bridgeBuf.byteLength,
        brotli_q11_w22_bytes: brotliQ11W22Size(bridgeBuf),
        sha256: bridgeSha,
      },
      candidate_gl_sha256: candGlSha,
      pre_import_deferred_requests: preImportCompiledReqs.length,
      csp_violations: tel.applicationCspViolations.length,
      console_errors: tel.consoleErrors.length,
      page_errors: tel.pageErrors.length,
      boot_meta: bootMeta,
      cleanCaptures,
      degradedCaptures,
    };
  } finally {
    await launched.browser.close();
    await srv.close();
  }
}

// --- Live held v4 RC4 animated asymmetric rig round-trip preservation (`SWB5-071`) ---
async function runHeldRc4RoundTrip(scratchDir, lookdevBridge, rigSha) {
  const rc4Dir = path.join(scratchDir, "rc4-roundtrip");
  fs.mkdirSync(rc4Dir, { recursive: true });
  const blenderJson = path.join(rc4Dir, "rc4-blender.json");
  const browserJson = path.join(rc4Dir, "rc4-browser.json");
  const v4TargetDir = path.join(rc4Dir, "v4-bridge");

  console.log("[N06-C] Running held v4 RC4 Blender 5.3.0 reference (0,6,12,18 / 24)...");
  execFileSync(
    BLENDER_BIN,
    [
      "--background",
      "--factory-startup",
      "--threads",
      "1",
      "--python-exit-code",
      "1",
      "--python",
      V4_BLENDER_CAPTURE_SCRIPT,
      "--",
      "--glb",
      REAL_GLB_PATH,
      "--clip",
      "walk_cycle_01",
      "--frames",
      "0,6,12,18",
      "--rate",
      "24",
      "--projection",
      "runtime-cam",
      "--out",
      blenderJson,
    ],
    { stdio: "inherit", env: DETERMINISTIC_BLENDER_ENV },
  );

  console.log("[N06-C] Running held v4 RC4 live browser round-trip capture (0,6,12,18 / 24)...");
  execFileSync(
    "node",
    [
      V4_BROWSER_CAPTURE_SCRIPT,
      "--browser",
      "brave",
      "--glb",
      REAL_GLB_PATH,
      "--clip",
      "walk_cycle_01",
      "--frames",
      "0,6,12,18",
      "--rate",
      "24",
      "--out",
      browserJson,
    ],
    { cwd: INTEGRATION_ROOT, stdio: "inherit" },
  );

  console.log("[N06-C] Comparing RC4 paired captures via compiled MoonBit v4_publish...");
  const v4Report = await comparePairedCaptures({
    blenderJsonPath: blenderJson,
    browserJsonPath: browserJson,
    targetDir: v4TargetDir,
  });

  // Feed EVERY measured rational frame through compiled MoonBit v5_lookdev::js_verify_rc4_round_trip_json
  const v5FrameChecks = [];
  let maxJointPosErrM = 0.0;
  let maxJointRotErrRad = 0.0;
  let minSilhouetteIou = 1.0;
  let maxSilhouetteChamferPx = 0.0;
  let maxBboxDeltaPx = 0.0;
  let allFramesPassed = v4Report.verdict === "passed" && v4Report.frame_results.length === 4;

  for (const fr of v4Report.frame_results) {
    const sample = parseSampleWire(fr.frame);
    const jPos = Number(fr.max_joint_pos_err_m ?? 0.0);
    const jRot = Number(fr.max_joint_rot_err_rad ?? 0.0);
    const iou = Number(fr.silhouette_iou ?? 0.0);
    const chamfer = Number(fr.silhouette_chamfer_px ?? 0.0);
    const bbox = Number(fr.silhouette_bbox_delta_px ?? 0.0);
    maxJointPosErrM = Math.max(maxJointPosErrM, jPos);
    maxJointRotErrRad = Math.max(maxJointRotErrRad, jRot);
    minSilhouetteIou = Math.min(minSilhouetteIou, iou);
    maxSilhouetteChamferPx = Math.max(maxSilhouetteChamferPx, chamfer);
    maxBboxDeltaPx = Math.max(maxBboxDeltaPx, bbox);

    const v5Check = JSON.parse(
      lookdevBridge.js_verify_rc4_round_trip_json(
        v4Report.scene_revision,
        v4Report.scene_revision,
        v4Report.clip_id,
        v4Report.clip_id,
        rigSha,
        v4Report.glb_sha256,
        sample.num,
        sample.den,
        jPos,
        jRot,
        iou,
        chamfer,
        bbox,
        true,
      ),
    );
    if (!v5Check.ok || v5Check.verdict !== "passed") allFramesPassed = false;
    v5FrameChecks.push({
      rational_sample: fr.frame,
      blender_area_px: fr.blender_area_px,
      browser_area_px: fr.browser_area_px,
      max_joint_pos_err_m: jPos,
      max_joint_rot_err_rad: jRot,
      silhouette_iou: iou,
      silhouette_chamfer_px: chamfer,
      silhouette_bbox_delta_px: bbox,
      v4_publish_ok: Boolean(fr.ok),
      v5_lookdev_verdict: v5Check.verdict,
      v5_lookdev_ok: Boolean(v5Check.ok),
    });
  }

  // Verify all 4 RC4 negative controls directly in v5_lookdev::js_verify_rc4_round_trip_json
  const f0 = v5FrameChecks[0];
  const negRev = JSON.parse(
    lookdevBridge.js_verify_rc4_round_trip_json(
      2, 1, "walk_cycle_01", "walk_cycle_01", rigSha, rigSha,
      0, 24, f0.max_joint_pos_err_m, f0.max_joint_rot_err_rad, f0.silhouette_iou, f0.silhouette_chamfer_px, f0.silhouette_bbox_delta_px, true,
    ),
  );
  const negClip = JSON.parse(
    lookdevBridge.js_verify_rc4_round_trip_json(
      1, 1, "wrong_clip", "walk_cycle_01", rigSha, rigSha,
      0, 24, f0.max_joint_pos_err_m, f0.max_joint_rot_err_rad, f0.silhouette_iou, f0.silhouette_chamfer_px, f0.silhouette_bbox_delta_px, true,
    ),
  );
  const negDigest = JSON.parse(
    lookdevBridge.js_verify_rc4_round_trip_json(
      1, 1, "walk_cycle_01", "walk_cycle_01", "0".repeat(64), rigSha,
      0, 24, f0.max_joint_pos_err_m, f0.max_joint_rot_err_rad, f0.silhouette_iou, f0.silhouette_chamfer_px, f0.silhouette_bbox_delta_px, true,
    ),
  );
  const negDrift = JSON.parse(
    lookdevBridge.js_verify_rc4_round_trip_json(
      1, 1, "walk_cycle_01", "walk_cycle_01", rigSha, rigSha,
      0, 24, 0.08, f0.max_joint_rot_err_rad, f0.silhouette_iou, f0.silhouette_chamfer_px, f0.silhouette_bbox_delta_px, true,
    ),
  );
  const v5NegOk =
    !negRev.ok && negRev.field === "scene_revision" &&
    !negClip.ok && negClip.field === "clip_id" &&
    !negDigest.ok && negDigest.field === "artifact_digest" &&
    negDrift.ok && negDrift.verdict === "failed";

  const v4NegOk =
    Boolean(v4Report.negative_controls?.wrong_scene_revision_rejected) &&
    Boolean(v4Report.negative_controls?.wrong_clip_id_rejected) &&
    Boolean(v4Report.negative_controls?.wrong_glb_sha256_rejected) &&
    Boolean(v4Report.negative_controls?.perturbed_joint_pose_rejected);

  return {
    verdict: allFramesPassed && v5NegOk && v4NegOk ? "passed" : "failed",
    evidence_tier: "L0",
    blender_version: v4Report.blender_version,
    browser: v4Report.browser,
    browser_backend: v4Report.browser_backend,
    glb_sha256: v4Report.glb_sha256,
    clip_id: v4Report.clip_id,
    scene_revision: v4Report.scene_revision,
    frames_verified: v5FrameChecks.length,
    summary: {
      max_joint_pos_err_m: maxJointPosErrM,
      joint_pos_tolerance_m: 0.005,
      rc4_baseline_joint_pos_err_m: 5.81e-7,
      max_joint_rot_err_rad: maxJointRotErrRad,
      min_silhouette_iou: minSilhouetteIou,
      silhouette_iou_tolerance: 0.90,
      rc4_baseline_silhouette_iou: 0.98,
      max_silhouette_chamfer_px: maxSilhouetteChamferPx,
      max_bbox_delta_px: maxBboxDeltaPx,
    },
    frame_results: v5FrameChecks,
    v4_publish_negative_controls_ok: v4NegOk,
    v5_lookdev_negative_controls_ok: v5NegOk,
  };
}

async function main() {
  const { outPath: outputEvalPath, scratchRoot } = parseCliArgs(process.argv.slice(2));
  fs.mkdirSync(scratchRoot, { recursive: true });
  console.log("[N06-C] Scratch:", scratchRoot);
  console.log("[N06-C] Output:", outputEvalPath);

  if (!fs.existsSync(SHIPPED_BRIDGE_PATH)) {
    throw new Error(`Missing shipped compiled bridge at ${SHIPPED_BRIDGE_PATH}`);
  }
  const shippedBridgeSha = sha256File(SHIPPED_BRIDGE_PATH);

  // 1. Assert frozen-envelope.json is untouched before starting
  const frozenShaBefore = sha256File(FROZEN_ENVELOPE_PATH);
  if (frozenShaBefore !== EXPECTED_FROZEN_ENVELOPE_SHA256) {
    throw new Error(
      `IMMUTABLE frozen-envelope.json digest mismatch BEFORE run: expected ${EXPECTED_FROZEN_ENVELOPE_SHA256}, got ${frozenShaBefore}`,
    );
  }
  const frozenDoc = JSON.parse(fs.readFileSync(FROZEN_ENVELOPE_PATH, "utf8"));
  if (frozenDoc.candidate_contamination !== false || frozenDoc.frozen_before_candidate_comparison !== true) {
    throw new Error("frozen-envelope.json failed immutability/no-contamination check");
  }
  if (
    frozenDoc.reference_toolchains?.blender_cycles_threads !== 1 ||
    frozenDoc.reference_toolchains?.blender_cycles_use_light_tree !== false ||
    frozenDoc.reference_toolchains?.blender_procedural_meshes_deterministic !== true
  ) {
    throw new Error(
      "frozen-envelope.json missing deterministic single-threaded Cycles + mesh.from_pydata toolchain pins",
    );
  }

  // 2. Compile MoonBit lookdev comparator & 10-package v5_browser/bridge
  const { lookdevJs, bridgeJs } = buildMoonBitArtifacts(scratchRoot);
  const lookdevBridge = await import(pathToFileURL(lookdevJs).href);

  // 3. Build shared assets in scratch & assert exact digest match with frozen-envelope.json
  const env = buildSharedHdrEnvironment(256, 128);
  const hdrPath = path.join(scratchRoot, "shared_env.hdr");
  fs.writeFileSync(hdrPath, env.hdrBuf);
  const matTex = buildMaterialBallTexture(256);
  const texPath = path.join(scratchRoot, "material_ball_tex.png");
  fs.writeFileSync(texPath, matTex.pngBuf);
  const glbBuf = fs.readFileSync(REAL_GLB_PATH);
  const rigSha = sha256Buf(glbBuf);

  if (env.digest !== frozenDoc.shared_assets.hdr_environment_sha256) {
    throw new Error(`Shared HDR digest drift: ${env.digest}`);
  }
  if (matTex.digest !== frozenDoc.shared_assets.material_ball_srgb_texture_sha256) {
    throw new Error(`Shared material_ball texture digest drift: ${matTex.digest}`);
  }
  if (rigSha !== frozenDoc.shared_assets.asymmetric_rig_glb_sha256) {
    throw new Error(`Shared asymmetric_rig.glb digest drift: ${rigSha}`);
  }

// Hard B0 reference pin verifier (`V5-R1-H04`): refuses BEFORE scoring on any linear,
// canonical decoded RGB8 display pixel, or deterministic canonical PNG digest mismatch.
function verifyObservedReferencePin(fixtureId, eng, observedB0, pinnedB0) {
  const mismatchFields = [];
  if (observedB0.linSha !== pinnedB0.linear_sha256) mismatchFields.push("linear_sha256");
  if (!pinnedB0.display_rgb8_sha256 || observedB0.dispRgbSha !== pinnedB0.display_rgb8_sha256) {
    mismatchFields.push("display_rgb8_sha256");
  }
  if (observedB0.pngSha !== pinnedB0.display_png_sha256) mismatchFields.push("display_png_sha256");
  if (mismatchFields.length > 0) {
    return {
      ok: false,
      verdict: "failed",
      error_kind: "ReferenceDigestMismatch",
      fixture: fixtureId,
      engine: eng,
      mismatch_fields: mismatchFields,
    };
  }
  return { ok: true, verdict: "passed", fixture: fixtureId, engine: eng, mismatch_fields: [] };
}

  // 4. Regenerate deterministic Blender 5.3.0 B0 references in scratch & enforce 10/10 linear + 10/10 display pin gate
  console.log("[N06-C] Preparing Blender 5.3.0 Cycles + EEVEE B0 references...");
  const blenderB0Dir = ensureBlenderB0References(scratchRoot, hdrPath, texPath);
  const blenderB0 = {};
  const b0DigestAudit = {};
  const b0PinMismatches = [];
  for (const fixtureId of Object.keys(FIXTURE_ROI_SPECS)) {
    for (const eng of ["cycles", "eevee"]) {
      const base = path.join(blenderB0Dir, `${fixtureId}_${eng}_B0`);
      const rawBlenderPngBuf = fs.readFileSync(`${base}.png`);
      const f32Buf = fs.readFileSync(`${base}.f32`);
      const meta = JSON.parse(fs.readFileSync(`${base}.meta.json`, "utf8"));
      const decoded = decodePngRgbU8(rawBlenderPngBuf);
      const canonicalPngBuf = encodeRgbPng(decoded.rgb, decoded.width, decoded.height);
      const linSha = sha256Buf(f32Buf);
      const dispRgbSha = sha256Buf(decoded.rgb);
      const pngSha = sha256Buf(canonicalPngBuf);
      const pinnedB0 = frozenDoc.engine_profiles[eng].fixture_reference_pins[fixtureId].B0;
      const obsRec = {
        linF32: loadF32(`${base}.f32`),
        dispU8: decoded.rgb,
        linSha,
        dispRgbSha,
        pngSha,
        captureIdentity: meta,
      };
      const pinCheck = verifyObservedReferencePin(fixtureId, eng, obsRec, pinnedB0);
      if (!pinCheck.ok) b0PinMismatches.push(pinCheck);
      b0DigestAudit[`${fixtureId}_${eng}`] = {
        regenerated_linear_sha256: linSha,
        pinned_linear_sha256: pinnedB0.linear_sha256,
        linear_exact_match: linSha === pinnedB0.linear_sha256,
        regenerated_display_rgb8_sha256: dispRgbSha,
        pinned_display_rgb8_sha256: pinnedB0.display_rgb8_sha256,
        display_rgb8_exact_match: dispRgbSha === pinnedB0.display_rgb8_sha256,
        regenerated_png_sha256: pngSha,
        pinned_png_sha256: pinnedB0.display_png_sha256,
        png_exact_match: pngSha === pinnedB0.display_png_sha256,
        pin_gate_verdict: pinCheck.verdict,
      };
      blenderB0[`${fixtureId}_${eng}`] = obsRec;
    }
  }

  // HARD REFUSAL BEFORE ANY ROI SCORING (`V5-R1-H04`)!
  if (b0PinMismatches.length > 0) {
    throw new Error(
      `V5-R1-H04 HARD REFUSAL: observed B0 reference digests differ from frozen-envelope.json BEFORE scoring: ${JSON.stringify(b0PinMismatches)}`,
    );
  }

  // Explicit negative control (`V5-R1-H04`): flip 1 bit of 1 display pixel and verify refusal BEFORE scoring!
  const negRefSrc = blenderB0["macbeth_chart_cycles"];
  const negRefPinned = frozenDoc.engine_profiles.cycles.fixture_reference_pins.macbeth_chart.B0;
  const mutDisp = new Uint8Array(negRefSrc.dispU8);
  mutDisp[0] ^= 1;
  const mutPngBuf = encodeRgbPng(mutDisp, WIDTH, HEIGHT);
  const displayMismatchNegControl = verifyObservedReferencePin(
    "macbeth_chart",
    "cycles",
    {
      linSha: negRefSrc.linSha,
      dispRgbSha: sha256Buf(mutDisp),
      pngSha: sha256Buf(mutPngBuf),
    },
    negRefPinned,
  );
  if (
    displayMismatchNegControl.ok !== false ||
    displayMismatchNegControl.error_kind !== "ReferenceDigestMismatch" ||
    !displayMismatchNegControl.mismatch_fields.includes("display_rgb8_sha256") ||
    !displayMismatchNegControl.mismatch_fields.includes("display_png_sha256")
  ) {
    throw new Error(
      `V5-R1-H04 1-pixel display mismatch negative control FAILED to refuse: ${JSON.stringify(displayMismatchNegControl)}`,
    );
  }

  // 5. Capture live Jenevelle v5 candidate inside strict-CSP server.mjs (port: 0)
  const git = getGitTreeInfo(INTEGRATION_ROOT);
  const liveRun = await captureLiveV5Candidate(bridgeJs, env.hdrBuf, matTex.pngBuf, glbBuf, frozenShaBefore, git);
  const browserRuntimeClean =
    liveRun.pre_import_deferred_requests === 0 &&
    liveRun.csp_violations === 0 &&
    liveRun.console_errors === 0 &&
    liveRun.page_errors === 0 &&
    Boolean(liveRun.boot_meta?.webgl2_assembly?.ok) &&
    Boolean(liveRun.boot_meta?.webgpu_assembly?.ok) &&
    Boolean(liveRun.boot_meta?.evidence_gate_ok);

  // Helper to evaluate one ROI crop through compiled MoonBit v5_lookdev
  const evalRoiCrop = (fixtureId, roi, capRef, capCand, maskDigest) => {
    const crop = extractRoiCrop(capRef.linF32, capCand.linF32, capRef.dispU8, capCand.dispU8, roi.box);
    const rawJson = lookdevBridge.js_compute_roi_metrics_json(
      fixtureId,
      roi.roi_id,
      maskDigest,
      crop.cw,
      crop.ch,
      crop.rLin,
      crop.cLin,
      crop.rSrgb,
      crop.cSrgb,
      crop.mask,
    );
    const parsed = JSON.parse(rawJson);
    if (!parsed.ok) throw new Error(`MoonBit metric error (${fixtureId}/${roi.roi_id}): ${rawJson}`);
    return parsed;
  };

  // Helper calling compiled MoonBit v5_lookdev -> v5_proofs::capture_identity_equal with
  // INDEPENDENTLY OBSERVED Blender reference metadata and WebGL2 candidate metadata!
  const validateObservedIdentityPair = (eng, profileId, maskDigest, refMeta, candMeta) =>
    JSON.parse(
      lookdevBridge.js_validate_identity_pair_json(
        eng,
        refMeta.scene_asset_digest,
        profileId,
        refMeta.fixture_digest,
        maskDigest,
        refMeta.clip_id,
        refMeta.sample_num,
        refMeta.sample_den,
        refMeta.camera_transform,
        refMeta.width,
        refMeta.height,
        refMeta.hdr_env_digest,
        refMeta.lighting_setup_digest,
        refMeta.exposure_ev,
        refMeta.output_primaries,
        refMeta.transfer_function,
        refMeta.tonemapper,
        candMeta.scene_asset_digest,
        profileId,
        candMeta.fixture_digest,
        maskDigest,
        candMeta.clip_id,
        candMeta.sample_num,
        candMeta.sample_den,
        candMeta.camera_transform,
        candMeta.width,
        candMeta.height,
        candMeta.hdr_env_digest,
        candMeta.lighting_setup_digest,
        candMeta.exposure_ev,
        candMeta.output_primaries,
        candMeta.transfer_function,
        candMeta.tonemapper,
      ),
    );

  // 6. Evaluate ALL 72 (Jenevelle v5 candidate vs Blender B0) checks against immutable frozen thresholds
  const engineEvaluations = {};
  let totalCandidateChecks = 0;
  let totalCandidatePassed = 0;
  let totalCandidateFailed = 0;
  let liveIdentityAdmitted = 0;
  let liveIdentityMismatchRefused = 0;
  let liveDegradedIdentityRefused = 0;
  const liveIdentityObservations = [];

  for (const eng of ["cycles", "eevee"]) {
    const frozenProf = frozenDoc.engine_profiles[eng];
    const roiCache = new Map();
    const results = [];
    let engPass = 0;
    let engFail = 0;

    // First verify live independent identity gating across all 5 fixtures (Blender bpy.scene vs WebGL2 candidate)
    for (const [fixtureId, fSpec] of Object.entries(FIXTURE_ROI_SPECS)) {
      const refMeta = blenderB0[`${fixtureId}_${eng}`].captureIdentity;
      const candMeta = liveRun.cleanCaptures[fixtureId].captureIdentity;
      const maskDigest = sha256Buf(
        Buffer.from(`${fixtureId}:all_rois:${JSON.stringify(fSpec.rois.map((r) => r.box))}`, "utf8"),
      );
      const idPos = validateObservedIdentityPair(eng, frozenProf.profile_id, maskDigest, refMeta, candMeta);
      if (!idPos.ok || idPos.verdict !== "passed") {
        throw new Error(
          `Live independent identity gate failed for ${eng}/${fixtureId}: res=${JSON.stringify(idPos)} ref=${JSON.stringify(refMeta)} cand=${JSON.stringify(candMeta)}`,
        );
      }
      liveIdentityAdmitted++;
      liveIdentityObservations.push({
        engine: eng,
        fixture: fixtureId,
        ref_source: refMeta.source_renderer,
        cand_source: candMeta.source_renderer,
        scene_asset_digest: candMeta.scene_asset_digest,
        camera_transform: candMeta.camera_transform,
        verdict: idPos.verdict,
      });

      // Negative control: mutate tonemapper on observed candidate metadata -> MUST refuse before pixel analysis
      const idNeg = validateObservedIdentityPair(eng, frozenProf.profile_id, maskDigest, refMeta, {
        ...candMeta,
        tonemapper: "AgX",
      });
      if (idNeg.ok || idNeg.error_kind !== "IdentityMismatch" || idNeg.field !== "tonemapper") {
        throw new Error(`Live identity mismatch negative control failed for ${eng}/${fixtureId}`);
      }
      liveIdentityMismatchRefused++;
    }

    // Live degraded WebGL2 captures carry their OWN drifted identity fields -> prove real refusal via v5_lookdev & v5_proofs::capture_identity_equal!
    const liveDegradedIdentityChecks = [
      ["candidate_degraded_exposure_plus_third_stop", "macbeth_chart", "exposure_ev", "IdentityMismatch"],
      ["candidate_degraded_double_srgb_transfer", "macbeth_chart", "transfer_function", "InvalidIdentityField"],
      ["candidate_degraded_rig_key_light_minus_30pct", "animated_asymmetric_rig", "lighting_setup_digest", "IdentityMismatch"],
    ];
    for (const [ctrlId, fid, expectedField, expectedErrorKind] of liveDegradedIdentityChecks) {
      const refMeta = blenderB0[`${fid}_${eng}`].captureIdentity;
      const degMeta = liveRun.degradedCaptures[ctrlId].captureIdentity;
      const fSpec = FIXTURE_ROI_SPECS[fid];
      const maskDigest = sha256Buf(
        Buffer.from(`${fid}:all_rois:${JSON.stringify(fSpec.rois.map((r) => r.box))}`, "utf8"),
      );
      const res = validateObservedIdentityPair(eng, frozenProf.profile_id, maskDigest, refMeta, degMeta);
      if (res.ok || res.error_kind !== expectedErrorKind || res.field !== expectedField) {
        throw new Error(
          `Live degraded identity control failed for ${eng}/${ctrlId}: expected ${expectedErrorKind}/${expectedField}, got ${JSON.stringify(res)}`,
        );
      }
      liveDegradedIdentityRefused++;
    }

    for (const envRec of frozenProf.envelopes) {
      const fSpec = FIXTURE_ROI_SPECS[envRec.fixture];
      const roi = fSpec.rois.find((r) => r.roi_id === envRec.roi_id);
      const obsB0 = blenderB0[`${envRec.fixture}_${eng}`];
      const cacheKey = `${envRec.fixture}::${envRec.roi_id}`;
      let mRes = roiCache.get(cacheKey);
      if (!mRes) {
        mRes = evalRoiCrop(
          envRec.fixture,
          roi,
          obsB0,
          liveRun.cleanCaptures[envRec.fixture],
          envRec.mask_digest,
        );
        roiCache.set(cacheKey, mRes);
      }

      const candidateScore = getMetricValue(mRes, envRec.metric);
      const fpin = frozenProf.fixture_reference_pins[envRec.fixture];
      const sample = parseSampleWire(envRec.rational_sample);
      const isLinear = envRec.domain === "pre_tonemap_scene_linear_rgb";
      const fid = envRec.mapped_fault_ids[0];
      const fMeta = fpin.faults[fid];
      const fDigest = isLinear ? fMeta.fault_linear_sha256 : fMeta.fault_display_png_sha256;
      const sixScores = [
        envRec.six_pair_scores["T0/T1"],
        envRec.six_pair_scores["B0/B1"],
        envRec.six_pair_scores["T0/B0"],
        envRec.six_pair_scores["T0/B1"],
        envRec.six_pair_scores["T1/B0"],
        envRec.six_pair_scores["T1/B1"],
      ];

      // Pass ACTUALLY OBSERVED B0 linear & canonical display PNG hashes (NEVER substitute frozen hashes!)
      const scored = JSON.parse(
        lookdevBridge.js_evaluate_envelope_score_json(
          frozenProf.profile_id,
          eng,
          frozenProf.backend,
          envRec.fixture,
          envRec.roi_id,
          envRec.mask_digest,
          sample.num,
          sample.den,
          envRec.metric,
          fpin.T0.linear_sha256,
          fpin.T0.display_png_sha256,
          fpin.T1.linear_sha256,
          fpin.T1.display_png_sha256,
          obsB0.linSha,
          obsB0.pngSha,
          fpin.B1.linear_sha256,
          fpin.B1.display_png_sha256,
          sixScores,
          fid,
          fMeta.magnitude_spec,
          fDigest,
          envRec.negative_n,
          envRec.negative_n,
          candidateScore,
        ),
      );
      if (!scored.ok) {
        throw new Error(`Envelope scoring error on ${eng}/${envRec.fixture}/${envRec.roi_id}/${envRec.metric}: ${JSON.stringify(scored)}`);
      }
      const ev = scored.evaluation;
      totalCandidateChecks++;
      if (ev.verdict === "passed") {
        engPass++;
        totalCandidatePassed++;
      } else {
        engFail++;
        totalCandidateFailed++;
      }
      results.push({
        fixture: envRec.fixture,
        roi_id: envRec.roi_id,
        metric: envRec.metric,
        domain: envRec.domain,
        candidate_score: candidateScore,
        positive_p: envRec.positive_p,
        frozen_threshold: envRec.threshold,
        negative_n: envRec.negative_n,
        margin_below_threshold: envRec.threshold - candidateScore,
        psnr_db: mRes.psnr_db,
        ssim_luma: mRes.ssim_luma,
        observed_b0_linear_sha256: obsB0.linSha,
        observed_b0_display_rgb8_sha256: obsB0.dispRgbSha,
        observed_b0_display_png_sha256: obsB0.pngSha,
        verdict: ev.verdict,
      });
    }

    // Score the 5 live degraded Jenevelle v5 candidate negative controls against immutable frozen thresholds
    const degradedResults = [];
    for (const ctrl of LIVE_DEGRADED_CONTROLS) {
      const envRec = frozenProf.envelopes.find(
        (e) => e.fixture === ctrl.fixture_id && e.roi_id === ctrl.roi_id && e.metric === ctrl.metric,
      );
      const fSpec = FIXTURE_ROI_SPECS[ctrl.fixture_id];
      const roi = fSpec.rois.find((r) => r.roi_id === ctrl.roi_id);
      const obsB0 = blenderB0[`${ctrl.fixture_id}_${eng}`];
      const mDeg = evalRoiCrop(
        ctrl.fixture_id,
        roi,
        obsB0,
        liveRun.degradedCaptures[ctrl.control_id],
        envRec.mask_digest,
      );
      const degScore = getMetricValue(mDeg, ctrl.metric);
      const fpin = frozenProf.fixture_reference_pins[ctrl.fixture_id];
      const sample = parseSampleWire(envRec.rational_sample);
      const isLinear = envRec.domain === "pre_tonemap_scene_linear_rgb";
      const fid = envRec.mapped_fault_ids[0];
      const fMeta = fpin.faults[fid];
      const fDigest = isLinear ? fMeta.fault_linear_sha256 : fMeta.fault_display_png_sha256;
      const sixScores = [
        envRec.six_pair_scores["T0/T1"],
        envRec.six_pair_scores["B0/B1"],
        envRec.six_pair_scores["T0/B0"],
        envRec.six_pair_scores["T0/B1"],
        envRec.six_pair_scores["T1/B0"],
        envRec.six_pair_scores["T1/B1"],
      ];
      const scoredDeg = JSON.parse(
        lookdevBridge.js_evaluate_envelope_score_json(
          frozenProf.profile_id,
          eng,
          frozenProf.backend,
          envRec.fixture,
          envRec.roi_id,
          envRec.mask_digest,
          sample.num,
          sample.den,
          envRec.metric,
          fpin.T0.linear_sha256,
          fpin.T0.display_png_sha256,
          fpin.T1.linear_sha256,
          fpin.T1.display_png_sha256,
          obsB0.linSha,
          obsB0.pngSha,
          fpin.B1.linear_sha256,
          fpin.B1.display_png_sha256,
          sixScores,
          fid,
          fMeta.magnitude_spec,
          fDigest,
          envRec.negative_n,
          envRec.negative_n,
          degScore,
        ),
      );
      degradedResults.push({
        control_id: ctrl.control_id,
        fixture: ctrl.fixture_id,
        roi_id: ctrl.roi_id,
        metric: ctrl.metric,
        degraded_score: degScore,
        frozen_threshold: envRec.threshold,
        verdict: scoredDeg.evaluation?.verdict ?? "tool-error",
        rejected_as_expected: scoredDeg.ok && scoredDeg.evaluation?.verdict === "failed",
      });
    }

    const allDegradedRejected = degradedResults.every((d) => d.rejected_as_expected);
    engineEvaluations[eng] = {
      profile_id: frozenProf.profile_id,
      total_checks: results.length,
      passed_count: engPass,
      failed_count: engFail,
      degraded_controls_total: degradedResults.length,
      degraded_controls_rejected: degradedResults.filter((d) => d.rejected_as_expected).length,
      verdict: engFail === 0 && allDegradedRejected ? "passed" : "failed",
      evaluations: results,
      degraded_negative_controls: degradedResults,
    };
  }

  // 7. Execute live held v4 RC4 animated asymmetric rig round-trip preservation (`SWB5-071`)
  const rc4RoundTrip = await runHeldRc4RoundTrip(scratchRoot, lookdevBridge, rigSha);

  // 8. Re-verify frozen-envelope.json SHA-256 is untouched AFTER run!
  const frozenShaAfter = sha256File(FROZEN_ENVELOPE_PATH);
  if (frozenShaAfter !== EXPECTED_FROZEN_ENVELOPE_SHA256) {
    throw new Error(
      `IMMUTABLE frozen-envelope.json digest changed AFTER run: expected ${EXPECTED_FROZEN_ENVELOPE_SHA256}, got ${frozenShaAfter}`,
    );
  }

  const candidateFixturePins = Object.fromEntries(
    Object.entries(liveRun.cleanCaptures).map(([fid, cap]) => [
      fid,
      {
        candidate_linear_sha256: cap.linSha,
        candidate_display_rgb8_sha256: cap.dispRgbSha,
        candidate_display_png_sha256: cap.pngSha,
        png_bytes: cap.pngBytes,
        gl_renderer: cap.glRenderer,
        gl_version: cap.glVersion,
        max_texture_image_units: cap.maxTextureImageUnits,
      },
    ]),
  );

  const b0AuditValues = Object.values(b0DigestAudit);
  const b0LinearExactCount = b0AuditValues.filter((x) => x.linear_exact_match).length;
  const b0DisplayRgb8ExactCount = b0AuditValues.filter((x) => x.display_rgb8_exact_match).length;
  const b0DisplayPngExactCount = b0AuditValues.filter((x) => x.png_exact_match).length;
  const compiledBridgeMatchesShipped = liveRun.compiled_bridge_artifact.sha256 === shippedBridgeSha;

  const allLookdevPassed =
    browserRuntimeClean &&
    compiledBridgeMatchesShipped &&
    b0LinearExactCount === 10 &&
    b0DisplayRgb8ExactCount === 10 &&
    b0DisplayPngExactCount === 10 &&
    displayMismatchNegControl.ok === false &&
    engineEvaluations.cycles.verdict === "passed" &&
    engineEvaluations.eevee.verdict === "passed" &&
    liveIdentityAdmitted === 10 &&
    liveIdentityMismatchRefused === 10 &&
    liveDegradedIdentityRefused === 6;

  const evalDoc = {
    schema: "jenevelle-v5-lookdev-candidate-evaluation/1",
    run_id: "jenevelle-v5-impl-20261206",
    wave: 3,
    task_id: "N06-C",
    owner_cell: "worker-06",
    candidate_commit: git.commit,
    candidate_tree: git.tree,
    git_head: git.commit,
    git_tree: git.tree,
    working_tree_dirty: git.dirty,
    bridge_sha256: shippedBridgeSha,
    shipped_bridge_path: "tools/jenevelle-v5-qa/integration/deferred/v5-browser-bridge.mjs",
    compiled_bridge_matches_shipped: compiledBridgeMatchesShipped,
    evidence_gate_ok: liveRun.boot_meta.evidence_gate_ok,
    runtime_clean: browserRuntimeClean,
    verdict: allLookdevPassed && rc4RoundTrip.verdict === "passed" ? "passed" : "failed",
    evidence_tier: "L0",
    frozen_envelope_ref: {
      path: "tools/jenevelle-v5-lookdev/frozen-envelope.json",
      sha256_before: frozenShaBefore,
      sha256_after: frozenShaAfter,
      immutable_verified: frozenShaBefore === EXPECTED_FROZEN_ENVELOPE_SHA256 && frozenShaAfter === EXPECTED_FROZEN_ENVELOPE_SHA256,
    },
    integrated_candidate_runtime: {
      browser_version: liveRun.browser_version,
      server_ephemeral_port: liveRun.server_port,
      strict_csp_policy: liveRun.boot_meta.csp_policy,
      compiled_bridge_artifact: liveRun.compiled_bridge_artifact,
      shipped_bridge_sha256: shippedBridgeSha,
      compiled_bridge_matches_shipped: compiledBridgeMatchesShipped,
      candidate_gl_sha256: liveRun.candidate_gl_sha256,
      pre_import_deferred_requests: liveRun.pre_import_deferred_requests,
      csp_violations: liveRun.csp_violations,
      console_errors: liveRun.console_errors,
      page_errors: liveRun.page_errors,
      webgl2_assembly: liveRun.boot_meta.webgl2_assembly,
      webgpu_assembly: liveRun.boot_meta.webgpu_assembly,
      evidence_gate_ok: liveRun.boot_meta.evidence_gate_ok,
      evidence_gate_positive_ok: liveRun.boot_meta.evidence_gate_positive_ok,
      evidence_gate_neg_req_rejected: liveRun.boot_meta.evidence_gate_neg_req_rejected,
      evidence_gate_neg_req_reason: liveRun.boot_meta.evidence_gate_neg_req_reason,
      runtime_clean: browserRuntimeClean,
    },
    live_identity_gating: {
      kernel: "hoskinson/jenevelle/v5_proofs::capture_identity_equal",
      production_call_site: "libs/jenevelle/v5_lookdev/calibration_schema.mbt:615",
      independent_observation_verified: true,
      reference_metadata_source: "blender_5_3_0_bpy_scene_sidecar",
      candidate_metadata_source: "jenevelle_v5_webgl2_live_state",
      positive_pairs_admitted: liveIdentityAdmitted,
      negative_tonemapper_mismatches_refused: liveIdentityMismatchRefused,
      live_degraded_identity_refusals: liveDegradedIdentityRefused,
      observations: liveIdentityObservations,
    },
    blender_b0_pin_summary: {
      linear_exact_matches: `${b0LinearExactCount}/10`,
      display_rgb8_exact_matches: `${b0DisplayRgb8ExactCount}/10`,
      display_png_exact_matches: `${b0DisplayPngExactCount}/10`,
      all_10_references_verified_before_scoring: b0LinearExactCount === 10 && b0DisplayRgb8ExactCount === 10 && b0DisplayPngExactCount === 10,
      observed_hashes_passed_to_scorer: true,
      display_reference_mismatch_negative_control: {
        mutation: "flip_1bit_byte0_macbeth_chart_cycles_B0_dispU8",
        refused_as_expected: displayMismatchNegControl.ok === false && displayMismatchNegControl.error_kind === "ReferenceDigestMismatch",
        error_kind: displayMismatchNegControl.error_kind,
        mismatch_fields: displayMismatchNegControl.mismatch_fields,
      },
    },
    blender_b0_digest_audit: b0DigestAudit,
    candidate_fixture_pins: candidateFixturePins,
    lookdev_summary: {
      total_checks: totalCandidateChecks,
      passed_count: totalCandidatePassed,
      failed_count: totalCandidateFailed,
      cycles_passed: `${engineEvaluations.cycles.passed_count}/${engineEvaluations.cycles.total_checks}`,
      eevee_passed: `${engineEvaluations.eevee.passed_count}/${engineEvaluations.eevee.total_checks}`,
      degraded_controls_rejected: `${engineEvaluations.cycles.degraded_controls_rejected + engineEvaluations.eevee.degraded_controls_rejected}/${engineEvaluations.cycles.degraded_controls_total + engineEvaluations.eevee.degraded_controls_total}`,
      verdict: allLookdevPassed ? "passed" : "failed",
    },
    engine_evaluations: engineEvaluations,
    rc4_round_trip_swb5_071: rc4RoundTrip,
  };

  fs.mkdirSync(path.dirname(outputEvalPath), { recursive: true });
  fs.writeFileSync(outputEvalPath, JSON.stringify(evalDoc, null, 2) + "\n", "utf8");
  console.log("[N06-C] Wrote", outputEvalPath);
  console.log("[N06-C] Lookdev summary:", evalDoc.lookdev_summary);
  console.log("[N06-C] RC4 SWB5-071 summary:", rc4RoundTrip.summary, "verdict=", rc4RoundTrip.verdict);

  for (const eng of ["cycles", "eevee"]) {
    const failed = engineEvaluations[eng].evaluations.filter((r) => r.verdict !== "passed");
    if (failed.length > 0) {
      console.log(`[N06-C] ${eng} FAILED candidate metrics (${failed.length}):`);
      for (const r of failed) {
        console.log(
          `  ${r.fixture}/${r.roi_id}/${r.metric}: cand=${r.candidate_score.toFixed(6)} thresh=${r.frozen_threshold.toFixed(6)} P=${r.positive_p.toFixed(6)} N=${r.negative_n.toFixed(6)}`,
        );
      }
    }
    const missedDeg = engineEvaluations[eng].degraded_negative_controls.filter((d) => !d.rejected_as_expected);
    if (missedDeg.length > 0) {
      console.log(`[N06-C] ${eng} MISSED degraded controls (${missedDeg.length}):`, missedDeg);
    }
  }

  if (evalDoc.verdict !== "passed") {
    process.exit(1);
  }
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
