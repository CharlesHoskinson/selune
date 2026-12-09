#!/usr/bin/env node
/**
 * Jenevelle v5 Lookdev Reference Capture & Six-Pair Envelope Freezer (`N06-B`, Wave 2).
 *
 * Captures REAL headless Blender 5.3.0 (Cycles B0/B1 and EEVEE B0/B1) and pinned
 * Three.js (`mrdoob/three.js@fd2bd09ef8`, T0/T1 + all 9 pinned T0 single faults)
 * across all 5 lookdev fixtures and 12 ROIs (`SPEC-R2-M01`), evaluates every pair
 * through compiled MoonBit `hoskinson/jenevelle/v5_lookdev` (calling proved kernel
 * `v5_proofs::capture_identity_equal` for `SWB5-068`), and writes the sealed
 * reference-derived tolerance envelope to `tools/jenevelle-v5-lookdev/frozen-envelope.json`.
 *
 * Keeps ZERO `.py` files in the repository (`WD-PY-001`): the temporary Blender
 * script is written exclusively under `--scratch-dir` (`/home/charl/.cache/ai-scratch/v5-w2b-n06`).
 */

import { execFileSync } from "node:child_process";
import crypto from "node:crypto";
import fs from "node:fs";
import http from "node:http";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import zlib from "node:zlib";
import {
  INTEGRATION_ROOT,
  JENEVELLE_LIB_DIR,
  REAL_GLB_PATH,
  getGitTreeInfo,
  launchBrowser,
  sha256Buf,
  sha256File,
} from "../jenevelle-v5-qa/browser-harness.mjs";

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
const THREEJS_ROOT = "/home/charl/code/jenevelle-threejs/repos/threejs-core/three.js";
const WIDTH = 960;
const HEIGHT = 540;
const YFOV_DEG = 38.0;
const NEAR_M = 0.1;
const FAR_M = 50.0;
const SCRATCH_ROOT = process.env.V5_LOOKDEV_SCRATCH || "/home/charl/.cache/ai-scratch/v5-w2b-n06";
const OUTPUT_ENVELOPE = path.join(__dirname, "frozen-envelope.json");

// 24 classic Macbeth ColorChecker linear Rec.709 albedos (6 cols x 4 rows, top-to-bottom).
const MACBETH_LINEAR_RGB = [
  [0.171, 0.082, 0.056], [0.578, 0.305, 0.219], [0.114, 0.198, 0.337], [0.105, 0.147, 0.054], [0.223, 0.216, 0.445], [0.133, 0.509, 0.397],
  [0.723, 0.205, 0.028], [0.068, 0.105, 0.397], [0.546, 0.095, 0.125], [0.112, 0.044, 0.144], [0.337, 0.503, 0.051], [0.768, 0.371, 0.025],
  [0.024, 0.054, 0.328], [0.068, 0.314, 0.070], [0.434, 0.037, 0.045], [0.831, 0.578, 0.014], [0.497, 0.091, 0.305], [0.005, 0.242, 0.386],
  [0.900, 0.900, 0.900], [0.591, 0.591, 0.591], [0.362, 0.362, 0.362], [0.198, 0.198, 0.198], [0.090, 0.090, 0.090], [0.031, 0.031, 0.031],
];

// Deterministic ROI bounding boxes (x, y, w, h) in canonical top-left 960x540 pixels.
const FIXTURE_ROI_SPECS = {
  macbeth_chart: {
    clip_id: "static",
    sample_num: 0,
    sample_den: 1,
    camera: { eye: [0.0, 0.0, 3.2], target: [0.0, 0.0, 0.0] },
    rois: [
      {
        roi_id: "macbeth_neutral_patches",
        box: { x: 255, y: 315, w: 450, h: 95 },
        metrics: ["mean_linear_rgb_err", "max_linear_rgb_err", "ciede2000_d65_lab"],
        fault_ids: ["exposure_plus_third_stop"],
      },
      {
        roi_id: "macbeth_color_midtones",
        box: { x: 255, y: 120, w: 450, h: 290 },
        metrics: ["ciede2000_d65_lab", "one_minus_ssim_luma"],
        fault_ids: ["double_srgb_transfer"],
      },
    ],
  },
  grayball: {
    clip_id: "static",
    sample_num: 0,
    sample_den: 1,
    camera: { eye: [0.0, 1.35, 3.45], target: [0.22, 0.50, 0.0] },
    rois: [
      {
        roi_id: "grayball_diffuse_patch",
        box: { x: 355, y: 185, w: 125, h: 125 },
        metrics: ["mean_linear_rgb_err", "max_linear_rgb_err"],
        fault_ids: ["exposure_plus_third_stop"],
      },
      {
        roi_id: "grayball_midtones",
        box: { x: 345, y: 195, w: 145, h: 145 },
        metrics: ["ciede2000_d65_lab", "one_minus_ssim_luma"],
        fault_ids: ["double_srgb_transfer"],
      },
      {
        roi_id: "grayball_contact_shadow_mask",
        box: { x: 565, y: 338, w: 108, h: 56 },
        metrics: ["mean_linear_rgb_err", "max_linear_rgb_err", "one_minus_ssim_luma"],
        fault_ids: ["shadow_displacement_plus_2u"],
      },
    ],
  },
  chrome_sphere: {
    clip_id: "static",
    sample_num: 0,
    sample_den: 1,
    camera: { eye: [0.0, 0.15, 3.6], target: [0.0, 0.0, 0.0] },
    rois: [
      {
        roi_id: "chrome_sphere_reflection_peak",
        box: { x: 296, y: 221, w: 26, h: 40 },
        metrics: ["mean_linear_rgb_err", "max_linear_rgb_err", "hdr_peak_location_err_px", "roi_energy_rel_err"],
        fault_ids: ["chrome_env_yaw_plus_15deg"],
      },
      {
        roi_id: "chrome_sphere_highlight_width",
        box: { x: 510, y: 155, w: 230, h: 230 },
        metrics: ["highlight_width_rel_err", "one_minus_ssim_luma"],
        fault_ids: ["chrome_specular_mip_bias_plus_1"],
      },
    ],
  },
  material_ball: {
    clip_id: "static",
    sample_num: 0,
    sample_den: 1,
    camera: { eye: [0.0, 0.15, 3.6], target: [0.0, 0.0, 0.0] },
    rois: [
      {
        roi_id: "material_ball_texture_lobe",
        box: { x: 225, y: 160, w: 220, h: 220 },
        metrics: ["mean_linear_rgb_err", "max_linear_rgb_err", "ciede2000_d65_lab", "one_minus_ssim_luma"],
        fault_ids: ["material_ball_base_color_transfer_swap"],
      },
      {
        roi_id: "material_ball_grazing_sheen",
        box: { x: 540, y: 185, w: 170, h: 170 },
        metrics: ["mean_linear_rgb_err", "max_linear_rgb_err", "ciede2000_d65_lab", "one_minus_ssim_luma"],
        fault_ids: ["sheen_lobe_removal"],
      },
    ],
  },
  animated_asymmetric_rig: {
    clip_id: "walk_cycle_01",
    sample_num: 6,
    sample_den: 24,
    camera: { eye: [1.9, 1.45, 3.15], target: [-0.12, 0.72, -0.05] },
    rois: [
      {
        roi_id: "rig_shade_roi",
        box: { x: 435, y: 145, w: 70, h: 70 },
        metrics: ["mean_linear_rgb_err", "max_linear_rgb_err", "ciede2000_d65_lab", "one_minus_ssim_luma"],
        fault_ids: ["rig_key_light_minus_30pct"],
      },
      {
        roi_id: "rig_caster_roi",
        box: { x: 515, y: 422, w: 190, h: 24 },
        metrics: ["mean_linear_rgb_err", "max_linear_rgb_err", "one_minus_ssim_luma"],
        fault_ids: ["rig_primary_caster_disabled"],
      },
      {
        roi_id: "rig_post_roi",
        box: { x: 350, y: 125, w: 280, h: 285 },
        metrics: ["mean_linear_rgb_err", "ciede2000_d65_lab", "one_minus_ssim_luma"],
        fault_ids: ["exposure_plus_third_stop", "double_srgb_transfer"],
      },
    ],
  },
};

const FAULT_MAGNITUDE_SPECS = {
  exposure_plus_third_stop: "+1/3 stop (multiply scene-linear RGB by 2^(1/3) = 1.2599210498948732)",
  double_srgb_transfer: "apply forward sRGB OETF one additional time to encoded display RGB before final quantization",
  sheen_lobe_removal: "set direct and environment sheen lobe contribution to 0.0",
  shadow_displacement_plus_2u: "offset receiver shadow-map lookup in +U by +2.0 shadow-map texels",
  chrome_env_yaw_plus_15deg: "rotate HDR environment yaw around +Y by +15.0 deg (+0.2617993877991494 rad)",
  chrome_specular_mip_bias_plus_1: "add +1.0 mip-level bias to PMREM specular prefilter lookup",
  material_ball_base_color_transfer_swap: "swap baseColorTexture sRGB/linear transfer (decode sRGB baseColorTexture as raw linear without EOTF)",
  rig_key_light_minus_30pct: "scale primary directional key-light scene-linear intensity by 0.70 (-30%)",
  rig_primary_caster_disabled: "disable shadow casting on primary skinned mesh RigPrimaryMesh during shadow depth pass",
};

// --- Minimal deterministic PNG encoder (RGB 8-bit) and decoder (RGB/RGBA 8-bit) ---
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
  ihdr[8] = 8; // bit depth
  ihdr[9] = 2; // RGB
  ihdr[10] = 0;
  ihdr[11] = 0;
  ihdr[12] = 0;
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
      const c = (y > 0 && i >= bpp) ? recon[dstOff - stride + i - bpp] : 0;
      let val = x;
      if (filter === 1) val = (x + a) & 0xff;
      else if (filter === 2) val = (x + b) & 0xff;
      else if (filter === 3) val = (x + ((a + b) >> 1)) & 0xff;
      else if (filter === 4) {
        const p = a + b - c;
        const pa = Math.abs(p - a), pb = Math.abs(p - b), pc = Math.abs(p - c);
        const pr = (pa <= pb && pa <= pc) ? a : (pb <= pc ? b : c);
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

// --- Exact Khronos PBR Neutral + IEC sRGB OETF (for exposure/double-sRGB faults) ---
function linearToSrgbChannel(c) {
  const v = Math.max(0.0, Math.min(1.0, c));
  return v <= 0.0031308 ? 12.92 * v : 1.055 * Math.pow(v, 1.0 / 2.4) - 0.055;
}

function khronosPbrNeutralRgb(r, g, b) {
  let cr = Math.max(0.0, r), cg = Math.max(0.0, g), cb = Math.max(0.0, b);
  const startCompression = 0.8 - 0.04;
  const desaturation = 0.15;
  const x = Math.min(cr, cg, cb);
  const offset = x < 0.08 ? x - 6.25 * x * x : 0.04;
  cr -= offset; cg -= offset; cb -= offset;
  const peak = Math.max(cr, cg, cb);
  if (peak < startCompression) return [cr, cg, cb];
  const d = 1.0 - startCompression;
  const newPeak = 1.0 - (d * d) / (peak + d - startCompression);
  const scale = newPeak / peak;
  cr *= scale; cg *= scale; cb *= scale;
  const gDesat = 1.0 - 1.0 / (desaturation * (peak - newPeak) + 1.0);
  return [
    cr + (newPeak - cr) * gDesat,
    cg + (newPeak - cg) * gDesat,
    cb + (newPeak - cb) * gDesat,
  ];
}

// --- Shared deterministic equirectangular HDR environment (256x128 RGBE .hdr + Float32) ---
function buildSharedHdrEnvironment(envW = 256, envH = 128) {
  // Bright compact sun impulse at glTF unit dir pointing toward front-upper-right so
  // both chrome_sphere spheres see a crisp specular reflection peak centered in view.
  const sx = 0.28, sy = 0.42, sz = 0.863;
  const sLen = Math.hypot(sx, sy, sz);
  const sunDir = [sx / sLen, sy / sLen, sz / sLen];
  const floatRgb = new Float32Array(envW * envH * 3);
  const rgbeBytes = new Uint8Array(envW * envH * 4);
  for (let y = 0; y < envH; y++) {
    // Top row y=0 -> +Y pole (theta = 0); bottom row y=envH-1 -> -Y pole (theta = PI)
    const theta = ((y + 0.5) / envH) * Math.PI;
    const sinT = Math.sin(theta);
    const cosT = Math.cos(theta);
    for (let x = 0; x < envW; x++) {
      // Standard equirectangular u in [0, 1] -> phi = (u - 0.5) * 2 * PI
      // Matches both Blender Environment Texture and Three.js EquirectangularReflectionMapping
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
      // Crisp bright HDR sun lobe + secondary warm rim lobe
      const sunLobe = 24.0 * Math.pow(dotSun, 96.0) + 1.8 * Math.pow(dotSun, 12.0);
      r += sunLobe * 1.05;
      g += sunLobe * 0.98;
      b += sunLobe * 0.88;
      const idx = (y * envW + x) * 3;
      floatRgb[idx] = r;
      floatRgb[idx + 1] = g;
      floatRgb[idx + 2] = b;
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
  // Encode valid standard Radiance new-style RLE scanlines (0x02, 0x02, hi(W), lo(W))
  const rleChunks = [];
  for (let y = 0; y < envH; y++) {
    rleChunks.push(Buffer.from([2, 2, (envW >> 8) & 0xff, envW & 0xff]));
    for (let ch = 0; ch < 4; ch++) {
      let x = 0;
      while (x < envW) {
        const chunkLen = Math.min(128, envW - x);
        const raw = Buffer.alloc(1 + chunkLen);
        raw[0] = chunkLen;
        for (let k = 0; k < chunkLen; k++) {
          raw[1 + k] = rgbeBytes[(y * envW + x + k) * 4 + ch];
        }
        rleChunks.push(raw);
        x += chunkLen;
      }
    }
  }
  const header = Buffer.from(`#?RADIANCE\nFORMAT=32-bit_rle_rgbe\n\n-Y ${envH} +X ${envW}\n`, "ascii");
  const hdrBuf = Buffer.concat([header, ...rleChunks]);
  return { envW, envH, floatRgb, hdrBuf, digest: sha256Buf(hdrBuf) };
}

// --- Shared deterministic sRGB texture for material_ball (256x256 PNG) ---
function buildMaterialBallTexture(size = 256) {
  const rgb = new Uint8Array(size * size * 3);
  for (let y = 0; y < size; y++) {
    for (let x = 0; x < size; x++) {
      const cx = (x >> 5) & 1;
      const cy = (y >> 5) & 1;
      const idx = (y * size + x) * 3;
      if ((cx ^ cy) === 0) {
        // Midtone terracotta sRGB (strongly sensitive to sRGB/linear transfer swap!)
        rgb[idx] = 165; rgb[idx + 1] = 92; rgb[idx + 2] = 68;
      } else {
        // Midtone slate teal sRGB
        rgb[idx] = 64; rgb[idx + 1] = 132; rgb[idx + 2] = 148;
      }
    }
  }
  const pngBuf = encodeRgbPng(rgb, size, size);
  return { size, pngBuf, digest: sha256Buf(pngBuf) };
}

// --- Build compiled MoonBit v5_lookdev/js_export ESM module ---
function ensureMoonBitLookdevBridge(scratchDir) {
  const targetDir = path.join(scratchDir, "moon-build");
  fs.mkdirSync(targetDir, { recursive: true });
  execFileSync(
    "moon",
    ["build", "--frozen", "--deny-warn", "--target-dir", targetDir, "--target", "js", "v5_lookdev/js_export"],
    { cwd: JENEVELLE_LIB_DIR, stdio: "inherit" },
  );
  const outJs = path.join(targetDir, "js/debug/build/v5_lookdev/js_export/js_export.js");
  if (!fs.existsSync(outJs)) {
    throw new Error(`Compiled MoonBit js_export missing at ${outJs}`);
  }
  return outJs;
}

// --- Write temporary Blender 5.3.0 capture script ONLY in scratch and run it ---
function runBlenderCaptures(scratchDir, hdrPath, texPath) {
  const outDir = path.join(scratchDir, "blender-out");
  fs.mkdirSync(outDir, { recursive: true });
  const scriptPath = path.join(scratchDir, "blender_lookdev_capture.py");
  const scriptSource = `import bpy, math, os, json, struct
from mathutils import Vector, Euler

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

def set_world_hdr(scene, hdr_path, yaw_deg=0.0):
    world = bpy.data.worlds.new("LookdevHdrWorld")
    scene.world = world
    world.use_nodes = True
    nt = world.node_tree
    nt.nodes.clear()
    tc = nt.nodes.new("ShaderNodeTexCoord")
    mp = nt.nodes.new("ShaderNodeMapping")
    # Match Three.js EquirectangularReflectionMapping azimuth phase (+90 deg Z offset)
    mp.inputs["Rotation"].default_value = (0.0, 0.0, math.radians(yaw_deg))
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
        # Backing board
        board_mat = make_bsdf_mat("BoardMat", (0.03, 0.03, 0.03), roughness=1.0, spec=0.0)
        add_plane(scene, "Board", [0.0, 0.0, -0.02], 2.2, 1.5, 90.0, board_mat)
        pw = 0.28
        ph = 0.28
        gap = 0.04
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
        set_world_hdr(scene, HDR_PATH, yaw_deg=0.0)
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
        scene.frame_set(7) # 6/24 s (frame 1 = 0/24, frame 7 = 6/24)
        add_camera(scene, [1.9, 1.45, 3.15], [-0.12, 0.72, -0.05])
        set_world_solid(scene, (0.025, 0.028, 0.032), 1.0)
        add_sun(scene, [-0.55, 0.80, 0.30], 3.2, cast_shadow=True)
        ground_mat = make_bsdf_mat("RigGroundMat", (0.38, 0.39, 0.41), roughness=1.0, spec=0.0)
        add_plane(scene, "RigGround", [0.0, 0.0, 0.0], 12.0, 12.0, 0.0, ground_mat)
        # Assign matched diffuse PBR material to imported rig meshes for direct parity
        rig_mat = make_bsdf_mat("RigShadeMat", (0.48, 0.36, 0.28), metallic=0.0, roughness=0.90, spec=0.0)
        for obj in scene.objects:
            if obj.type == "MESH" and obj.name != "RigGround":
                obj.data.materials.clear()
                obj.data.materials.append(rig_mat)
    return scene

def render_pair(scene, fixture_id, engine_key, tag, seed):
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
        scene.cycles.seed = seed
        scene.cycles.use_auto_tile = False
        scene.cycles.debug_use_spatial_splits = False
        if hasattr(scene.cycles, "use_guiding"):
            scene.cycles.use_guiding = False
        if hasattr(scene.cycles, "use_persistent_data"):
            scene.cycles.use_persistent_data = False
        # Disable Blender-only multi-bounce GI for matched real-time PBR profile parity (design.md:136)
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
        scene.eevee.taa_render_samples = 16 if seed == 42 else 20

    exr_path = os.path.join(OUT_DIR, f"{tag}.exr")
    png_path = os.path.join(OUT_DIR, f"{tag}.png")
    f32_path = os.path.join(OUT_DIR, f"{tag}.f32")

    # 1. Render scene-linear float32 EXR
    scene.render.image_settings.file_format = "OPEN_EXR"
    scene.render.image_settings.color_mode = "RGB"
    scene.render.image_settings.color_depth = "32"
    scene.render.image_settings.exr_codec = "NONE"
    scene.render.filepath = exr_path
    bpy.ops.render.render(write_still=True)

    # 2. Save display-encoded sRGB PNG from the EXACT SAME Render Result
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGB"
    scene.render.image_settings.color_depth = "8"
    scene.render.image_settings.compression = 15
    bpy.data.images["Render Result"].save_render(png_path, scene=scene)

    # 3. Extract canonical top-left Float32 RGB array from EXR into .f32
    img = bpy.data.images.load(exr_path)
    px = list(img.pixels[:]) # RGBA bottom-to-top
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

fixtures = ["macbeth_chart", "grayball", "chrome_sphere", "material_ball", "animated_asymmetric_rig"]
for fid in fixtures:
    scene = build_fixture(fid)
    for eng in ["cycles", "eevee"]:
        render_pair(scene, fid, eng, f"{fid}_{eng}_B0", 42)
        render_pair(scene, fid, eng, f"{fid}_{eng}_B1", 202)
print("BLENDER_ALL_CAPTURES_DONE")
`;
  fs.writeFileSync(scriptPath, scriptSource, "utf8");
  execFileSync(
    BLENDER_BIN,
    ["--background", "--factory-startup", "--threads", "1", "--python-exit-code", "1", "--python", scriptPath],
    { stdio: "inherit", env: DETERMINISTIC_BLENDER_ENV },
  );
  return outDir;
}

// --- Start temporary loopback 127.0.0.1 HTTP server serving Three.js + shared assets ---
async function startLocalThreeServer(hdrPath, texPath) {
  const mime = {
    ".js": "application/javascript; charset=utf-8",
    ".mjs": "application/javascript; charset=utf-8",
    ".html": "text/html; charset=utf-8",
    ".png": "image/png",
    ".glb": "model/gltf-binary",
    ".hdr": "application/octet-stream",
    ".json": "application/json",
  };
  const htmlPage = `<!doctype html>
<html><head><meta charset="utf-8"><title>Three.js Lookdev Reference</title>
<script type="importmap">
{
  "imports": {
    "three": "/three/build/three.module.js",
    "three/addons/": "/three/examples/jsm/"
  }
}
</script></head>
<body style="margin:0;background:#000">
<canvas id="c" width="${WIDTH}" height="${HEIGHT}"></canvas>
<script type="module">
import * as THREE from "three";
import { GLTFLoader } from "three/addons/loaders/GLTFLoader.js";

const WIDTH = ${WIDTH};
const HEIGHT = ${HEIGHT};
const YFOV_DEG = ${YFOV_DEG};
const NEAR_M = ${NEAR_M};
const FAR_M = ${FAR_M};
const MACBETH = ${JSON.stringify(MACBETH_LINEAR_RGB)};

const canvas = document.getElementById("c");
const renderer = new THREE.WebGLRenderer({ canvas, antialias: false, preserveDrawingBuffer: true });
renderer.setSize(WIDTH, HEIGHT, false);
renderer.setPixelRatio(1);
renderer.outputColorSpace = THREE.SRGBColorSpace;
renderer.toneMapping = THREE.NeutralToneMapping;
renderer.toneMappingExposure = 1.0;
renderer.shadowMap.enabled = true;
renderer.shadowMap.type = THREE.PCFShadowMap;

const hdrTarget = new THREE.WebGLRenderTarget(WIDTH, HEIGHT, {
  type: THREE.FloatType,
  format: THREE.RGBAFormat,
  minFilter: THREE.NearestFilter,
  magFilter: THREE.NearestFilter,
  depthBuffer: true,
});
hdrTarget.texture.colorSpace = THREE.LinearSRGBColorSpace;

const pmremGen = new THREE.PMREMGenerator(renderer);
pmremGen.compileEquirectangularShader();

function buildEnvTexture(yawDeg = 0.0) {
  const envW = 256, envH = 128;
  const sx = 0.28, sy = 0.42, sz = 0.863;
  const sLen = Math.hypot(sx, sy, sz);
  const sunDir = [sx / sLen, sy / sLen, sz / sLen];
  const data = new Float32Array(envW * envH * 4);
  const yawRad = yawDeg * Math.PI / 180.0;
  for (let y = 0; y < envH; y++) {
    // Three.js DataTexture row 0 is bottom (-Y pole)
    const yTop = envH - 1 - y;
    const theta = ((yTop + 0.5) / envH) * Math.PI;
    const sinT = Math.sin(theta);
    const cosT = Math.cos(theta);
    for (let x = 0; x < envW; x++) {
      const u = (x + 0.5) / envW;
      const phi = (u - 0.5) * 2.0 * Math.PI + yawRad;
      const dx = Math.cos(phi) * sinT;
      const dy = cosT;
      const dz = Math.sin(phi) * sinT;
      const skyMix = 0.5 * (dy + 1.0);
      let r = 0.08 + 0.24 * skyMix;
      let g = 0.09 + 0.27 * skyMix;
      let b = 0.11 + 0.34 * skyMix;
      const dotSun = Math.max(0.0, dx * sunDir[0] + dy * sunDir[1] + dz * sunDir[2]);
      const sunLobe = 24.0 * Math.pow(dotSun, 96.0) + 1.8 * Math.pow(dotSun, 12.0);
      r += sunLobe * 1.05;
      g += sunLobe * 0.98;
      b += sunLobe * 0.88;
      const o = (y * envW + x) * 4;
      data[o] = r; data[o + 1] = g; data[o + 2] = b; data[o + 3] = 1.0;
    }
  }
  const tex = new THREE.DataTexture(data, envW, envH, THREE.RGBAFormat, THREE.FloatType);
  tex.mapping = THREE.EquirectangularReflectionMapping;
  tex.colorSpace = THREE.LinearSRGBColorSpace;
  tex.needsUpdate = true;
  const rt = pmremGen.fromEquirectangular(tex);
  tex.dispose();
  return rt;
}

const loader = new THREE.TextureLoader();
const gltfLoader = new GLTFLoader();

async function loadTexture(url, colorSpace) {
  return new Promise((resolve, reject) => {
    loader.load(url, (t) => {
      t.colorSpace = colorSpace;
      t.needsUpdate = true;
      resolve(t);
    }, undefined, reject);
  });
}

async function loadGlb(url) {
  return new Promise((resolve, reject) => {
    gltfLoader.load(url, resolve, undefined, reject);
  });
}

function makeLinearColor(rgb) {
  return new THREE.Color().setRGB(rgb[0], rgb[1], rgb[2], THREE.LinearSRGBColorSpace);
}

function readSceneLinearAndDisplay(scene, camera) {
  // 1. Pre-tonemap scene-linear Float32 capture
  const prevTm = renderer.toneMapping;
  renderer.toneMapping = THREE.NoToneMapping;
  renderer.setRenderTarget(hdrTarget);
  renderer.clear();
  renderer.render(scene, camera);
  const linRgba = new Float32Array(WIDTH * HEIGHT * 4);
  renderer.readRenderTargetPixels(hdrTarget, 0, 0, WIDTH, HEIGHT, linRgba);
  renderer.setRenderTarget(null);
  renderer.toneMapping = prevTm;

  // 2. Display-encoded Khronos PBR Neutral + sRGB capture
  renderer.clear();
  renderer.render(scene, camera);
  const gl = renderer.getContext();
  const dispRgba = new Uint8Array(WIDTH * HEIGHT * 4);
  gl.readPixels(0, 0, WIDTH, HEIGHT, gl.RGBA, gl.UNSIGNED_BYTE, dispRgba);

  // Flip once from GL bottom-left to canonical top-left RGB
  const linRgbTop = new Float32Array(WIDTH * HEIGHT * 3);
  const dispRgbTop = new Uint8Array(WIDTH * HEIGHT * 3);
  for (let yTop = 0; yTop < HEIGHT; yTop++) {
    const yBot = HEIGHT - 1 - yTop;
    for (let x = 0; x < WIDTH; x++) {
      const s4 = (yBot * WIDTH + x) * 4;
      const d3 = (yTop * WIDTH + x) * 3;
      linRgbTop[d3] = linRgba[s4];
      linRgbTop[d3 + 1] = linRgba[s4 + 1];
      linRgbTop[d3 + 2] = linRgba[s4 + 2];
      dispRgbTop[d3] = dispRgba[s4];
      dispRgbTop[d3 + 1] = dispRgba[s4 + 1];
      dispRgbTop[d3 + 2] = dispRgba[s4 + 2];
    }
  }
  return { linRgbTop, dispRgbTop };
}

function bytesToBase64(u8) {
  let out = "";
  const chunk = 0x8000;
  for (let i = 0; i < u8.length; i += chunk) {
    out += String.fromCharCode(...u8.subarray(i, i + chunk));
  }
  return btoa(out);
}

window.renderFixtureCase = async (fixtureId, variant) => {
  const scene = new THREE.Scene();
  const camSpec = (${JSON.stringify(FIXTURE_ROI_SPECS)})[fixtureId].camera;
  const camera = new THREE.PerspectiveCamera(YFOV_DEG, WIDTH / HEIGHT, NEAR_M, FAR_M);
  camera.position.set(camSpec.eye[0], camSpec.eye[1], camSpec.eye[2]);
  camera.lookAt(camSpec.target[0], camSpec.target[1], camSpec.target[2]);
  camera.updateMatrixWorld();

  // Secondary clean capture T1 uses an imperceptible 1e-4 sub-pixel jitter or identical clean state
  if (variant === "T1") {
    camera.position.x += 1.0e-5;
    camera.updateMatrixWorld();
  }

  let envRt = null;

  if (fixtureId === "macbeth_chart") {
    scene.background = makeLinearColor([0.04, 0.04, 0.04]);
    scene.add(new THREE.AmbientLight(makeLinearColor([0.04, 0.04, 0.04]), Math.PI));
    const sun = new THREE.DirectionalLight(0xffffff, 2.6);
    sun.position.set(0.0, 0.0, 6.0);
    scene.add(sun);
    const board = new THREE.Mesh(
      new THREE.PlaneGeometry(2.2, 1.5),
      new THREE.MeshPhysicalMaterial({ color: makeLinearColor([0.03, 0.03, 0.03]), roughness: 1.0, metalness: 0.0, specularIntensity: 0.0 }),
    );
    board.position.set(0.0, 0.0, -0.02);
    scene.add(board);
    const pw = 0.28, ph = 0.28, gap = 0.04;
    for (let row = 0; row < 4; row++) {
      for (let col = 0; col < 6; col++) {
        const idx = row * 6 + col;
        const m = new THREE.MeshPhysicalMaterial({
          color: makeLinearColor(MACBETH[idx]),
          roughness: 1.0,
          metalness: 0.0,
          specularIntensity: 0.0,
        });
        const p = new THREE.Mesh(new THREE.PlaneGeometry(pw, ph), m);
        p.position.set((col - 2.5) * (pw + gap), (1.5 - row) * (ph + gap), 0.0);
        scene.add(p);
      }
    }
  } else if (fixtureId === "grayball") {
    scene.background = makeLinearColor([0.06, 0.06, 0.06]);
    scene.add(new THREE.AmbientLight(makeLinearColor([0.06, 0.06, 0.06]), Math.PI));
    const sun = new THREE.DirectionalLight(0xffffff, 2.8);
    sun.position.set(-0.65 * 6.0, 0.72 * 6.0, 0.25 * 6.0);
    sun.castShadow = true;
    const shadowSize = 256;
    sun.shadow.mapSize.set(shadowSize, shadowSize);
    sun.shadow.camera.near = 0.5;
    sun.shadow.camera.far = 16.0;
    const halfFrustum = 2.6;
    sun.shadow.camera.left = -halfFrustum;
    sun.shadow.camera.right = halfFrustum;
    sun.shadow.camera.top = halfFrustum;
    sun.shadow.camera.bottom = -halfFrustum;
    sun.shadow.bias = -0.0005;
    sun.shadow.normalBias = 0.02;
    scene.add(sun);

    const groundMat = new THREE.MeshPhysicalMaterial({ color: makeLinearColor([0.42, 0.42, 0.42]), roughness: 1.0, metalness: 0.0, specularIntensity: 0.0 });
    if (variant === "shadow_displacement_plus_2u") {
      // Exact design.md:159 fault: offset receiver shadow lookup in +U by +2.0 shadow-map texels
      groundMat.onBeforeCompile = (shader) => {
        const patched = THREE.ShaderChunk.shadowmap_pars_fragment.replace(
          "shadowCoord.xyz /= shadowCoord.w;",
          "shadowCoord.xyz /= shadowCoord.w; shadowCoord.x += 2.0 / 256.0;",
        );
        shader.fragmentShader = shader.fragmentShader.replace(
          "#include <shadowmap_pars_fragment>",
          patched,
        );
      };
      groundMat.customProgramCacheKey = () => "shadow-offset-plus-2u";
    }
    const ground = new THREE.Mesh(
      new THREE.PlaneGeometry(10.0, 10.0),
      groundMat,
    );
    ground.rotation.x = -Math.PI / 2;
    ground.receiveShadow = true;
    scene.add(ground);

    const ball = new THREE.Mesh(
      new THREE.SphereGeometry(0.65, 64, 32),
      new THREE.MeshPhysicalMaterial({ color: makeLinearColor([0.18, 0.18, 0.18]), roughness: 1.0, metalness: 0.0, specularIntensity: 0.0 }),
    );
    ball.position.set(-0.15, 0.65, 0.0);
    ball.castShadow = true;
    ball.receiveShadow = true;
    scene.add(ball);
  } else if (fixtureId === "chrome_sphere") {
    const yawDeg = variant === "chrome_env_yaw_plus_15deg" ? 15.0 : 0.0;
    envRt = buildEnvTexture(yawDeg);
    scene.environment = envRt.texture;
    scene.background = envRt.texture;
    const chromeMat = new THREE.MeshPhysicalMaterial({
      color: makeLinearColor([0.95, 0.95, 0.95]),
      metalness: 1.0,
      roughness: 0.08,
      envMapIntensity: 1.0,
    });
    const roughMat = new THREE.MeshPhysicalMaterial({
      color: makeLinearColor([0.95, 0.95, 0.95]),
      metalness: 1.0,
      roughness: 0.25,
      envMapIntensity: 1.0,
    });
    if (variant === "chrome_specular_mip_bias_plus_1") {
      roughMat.onBeforeCompile = (shader) => {
        const patched = THREE.ShaderChunk.envmap_physical_pars_fragment.replace(
          "roughnessToMip( roughness )",
          "min( roughnessToMip( roughness ) + 1.0, ENVMAP_MAX_LOD )",
        );
        shader.fragmentShader = shader.fragmentShader.replace(
          "#include <envmap_physical_pars_fragment>",
          patched,
        );
      };
      roughMat.customProgramCacheKey = () => "pmrem-mip-bias-plus-1";
    }
    const s1 = new THREE.Mesh(new THREE.SphereGeometry(0.62, 64, 32), chromeMat);
    s1.position.set(-0.82, 0.0, 0.0);
    scene.add(s1);
    const s2 = new THREE.Mesh(new THREE.SphereGeometry(0.62, 64, 32), roughMat);
    s2.position.set(0.82, 0.0, 0.0);
    scene.add(s2);
  } else if (fixtureId === "material_ball") {
    scene.background = makeLinearColor([0.07, 0.08, 0.10]);
    scene.add(new THREE.AmbientLight(makeLinearColor([0.07, 0.08, 0.10]), Math.PI));
    const sun = new THREE.DirectionalLight(0xffffff, 2.6);
    sun.position.set(0.45 * 6.0, 0.55 * 6.0, 0.70 * 6.0);
    scene.add(sun);

    const texColorSpace = variant === "material_ball_base_color_transfer_swap"
      ? THREE.NoColorSpace
      : THREE.SRGBColorSpace;
    const mapTex = await loadTexture("/assets/material_ball_tex.png", texColorSpace);
    const texMat = new THREE.MeshPhysicalMaterial({
      map: mapTex,
      roughness: 0.75,
      metalness: 0.0,
      specularIntensity: 0.5,
    });
    const sheenMat = new THREE.MeshPhysicalMaterial({
      color: makeLinearColor([0.05, 0.07, 0.14]),
      roughness: 0.92,
      metalness: 0.0,
      specularIntensity: 0.0,
      sheen: variant === "sheen_lobe_removal" ? 0.0 : 1.0,
      sheenRoughness: 0.65,
      sheenColor: makeLinearColor([0.95, 0.80, 0.62]),
    });
    const s1 = new THREE.Mesh(new THREE.SphereGeometry(0.62, 64, 32), texMat);
    s1.position.set(-0.82, 0.0, 0.0);
    scene.add(s1);
    const s2 = new THREE.Mesh(new THREE.SphereGeometry(0.62, 64, 32), sheenMat);
    s2.position.set(0.82, 0.0, 0.0);
    scene.add(s2);
  } else if (fixtureId === "animated_asymmetric_rig") {
    scene.background = makeLinearColor([0.025, 0.028, 0.032]);
    scene.add(new THREE.AmbientLight(makeLinearColor([0.025, 0.028, 0.032]), Math.PI));
    const keyIntensity = variant === "rig_key_light_minus_30pct" ? (3.2 * 0.70) : 3.2;
    const sun = new THREE.DirectionalLight(0xffffff, keyIntensity);
    sun.position.set(-0.55 * 6.0, 0.80 * 6.0, 0.30 * 6.0);
    sun.castShadow = true;
    sun.shadow.mapSize.set(1024, 1024);
    sun.shadow.camera.near = 0.5;
    sun.shadow.camera.far = 16.0;
    sun.shadow.camera.left = -3.0;
    sun.shadow.camera.right = 3.0;
    sun.shadow.camera.top = 3.0;
    sun.shadow.camera.bottom = -3.0;
    sun.shadow.bias = -0.0005;
    sun.shadow.normalBias = 0.02;
    scene.add(sun);

    const ground = new THREE.Mesh(
      new THREE.PlaneGeometry(12.0, 12.0),
      new THREE.MeshPhysicalMaterial({ color: makeLinearColor([0.38, 0.39, 0.41]), roughness: 1.0, metalness: 0.0, specularIntensity: 0.0 }),
    );
    ground.rotation.x = -Math.PI / 2;
    ground.receiveShadow = true;
    scene.add(ground);

    const gltf = await loadGlb("/assets/asymmetric_rig.glb");
    const rigMat = new THREE.MeshPhysicalMaterial({
      color: makeLinearColor([0.48, 0.36, 0.28]),
      roughness: 0.90,
      metalness: 0.0,
      specularIntensity: 0.0,
    });
    gltf.scene.traverse((obj) => {
      if (obj.isMesh) {
        obj.material = rigMat;
        const isPrimary = obj.name.includes("RigPrimary") || !obj.name.includes("Secondary");
        obj.castShadow = (variant === "rig_primary_caster_disabled" && isPrimary) ? false : true;
        obj.receiveShadow = true;
      }
    });
    scene.add(gltf.scene);
    if (gltf.animations && gltf.animations.length > 0) {
      const mixer = new THREE.AnimationMixer(gltf.scene);
      const clip = gltf.animations.find((c) => c.name.includes("Walk")) || gltf.animations[0];
      const action = mixer.clipAction(clip);
      action.play();
      mixer.setTime(6.0 / 24.0);
      gltf.scene.updateMatrixWorld(true);
    }
  }

  const { linRgbTop, dispRgbTop } = readSceneLinearAndDisplay(scene, camera);
  if (envRt) envRt.dispose();
  return {
    linB64: bytesToBase64(new Uint8Array(linRgbTop.buffer)),
    dispB64: bytesToBase64(dispRgbTop),
  };
};
window.__READY__ = true;
</script></body></html>`;

  const server = http.createServer((req, res) => {
    const urlPath = (req.url || "/").split("?")[0];
    if (urlPath === "/" || urlPath === "/index.html") {
      res.writeHead(200, { "Content-Type": mime[".html"] });
      res.end(htmlPage);
      return;
    }
    if (urlPath === "/assets/material_ball_tex.png") {
      res.writeHead(200, { "Content-Type": mime[".png"] });
      res.end(fs.readFileSync(texPath));
      return;
    }
    if (urlPath === "/assets/asymmetric_rig.glb") {
      res.writeHead(200, { "Content-Type": mime[".glb"] });
      res.end(fs.readFileSync(REAL_GLB_PATH));
      return;
    }
    if (urlPath === "/assets/env.hdr") {
      res.writeHead(200, { "Content-Type": mime[".hdr"] });
      res.end(fs.readFileSync(hdrPath));
      return;
    }
    if (urlPath.startsWith("/three/")) {
      const rel = urlPath.slice("/three/".length);
      const full = path.resolve(THREEJS_ROOT, rel);
      if (!full.startsWith(THREEJS_ROOT) || !fs.existsSync(full)) {
        res.writeHead(404);
        res.end("Not Found");
        return;
      }
      const ext = path.extname(full);
      res.writeHead(200, { "Content-Type": mime[ext] || "application/octet-stream" });
      res.end(fs.readFileSync(full));
      return;
    }
    res.writeHead(404);
    res.end("Not Found");
  });

  await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
  const { port } = server.address();
  return { server, baseUrl: `http://127.0.0.1:${port}` };
}

function deriveExposureFault(t0LinF32) {
  const factor = Math.pow(2.0, 1.0 / 3.0);
  const outLin = new Float32Array(t0LinF32.length);
  const outDisp = new Uint8Array(t0LinF32.length);
  for (let i = 0; i < t0LinF32.length; i += 3) {
    const r = t0LinF32[i] * factor;
    const g = t0LinF32[i + 1] * factor;
    const b = t0LinF32[i + 2] * factor;
    outLin[i] = r; outLin[i + 1] = g; outLin[i + 2] = b;
    const [tr, tg, tb] = khronosPbrNeutralRgb(r, g, b);
    outDisp[i] = Math.round(linearToSrgbChannel(tr) * 255.0);
    outDisp[i + 1] = Math.round(linearToSrgbChannel(tg) * 255.0);
    outDisp[i + 2] = Math.round(linearToSrgbChannel(tb) * 255.0);
  }
  return { linF32: outLin, dispU8: outDisp };
}

function deriveDoubleSrgbFault(t0LinF32, t0DispU8) {
  const outDisp = new Uint8Array(t0DispU8.length);
  for (let i = 0; i < t0DispU8.length; i++) {
    const s = t0DispU8[i] / 255.0;
    // Apply forward IEC 61966-2-1 sRGB OETF one additional time to already-encoded display RGB
    outDisp[i] = Math.round(linearToSrgbChannel(s) * 255.0);
  }
  return { linF32: new Float32Array(t0LinF32), dispU8: outDisp };
}

function loadF32(filePath) {
  const buf = fs.readFileSync(filePath);
  const ab = buf.buffer.slice(buf.byteOffset, buf.byteOffset + buf.byteLength);
  return new Float32Array(ab);
}

function extractRoiCrop(linA, linB, dispA, dispB, box) {
  const pad = 6; // >= half of 11x11 SSIM window for accurate local boundary context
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
      mask[dst] = (inX && inY) ? 1 : 0;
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

async function main() {
  fs.mkdirSync(SCRATCH_ROOT, { recursive: true });
  console.log("[N06-B] Scratch:", SCRATCH_ROOT);

  // 1. Compile MoonBit v5_lookdev/js_export ESM module
  const bridgePath = ensureMoonBitLookdevBridge(SCRATCH_ROOT);
  const bridge = await import(pathToFileURL(bridgePath).href);

  // 2. Build shared deterministic HDR environment & material_ball texture in scratch
  const env = buildSharedHdrEnvironment(256, 128);
  const hdrPath = path.join(SCRATCH_ROOT, "shared_env.hdr");
  fs.writeFileSync(hdrPath, env.hdrBuf);
  const matTex = buildMaterialBallTexture(256);
  const texPath = path.join(SCRATCH_ROOT, "material_ball_tex.png");
  fs.writeFileSync(texPath, matTex.pngBuf);

  // 3. Run real headless Blender 5.3.0 captures (Cycles B0/B1 & EEVEE B0/B1)
  console.log("[N06-B] Running Blender 5.3.0 Cycles + EEVEE captures across 5 fixtures...");
  const blenderOutDir = runBlenderCaptures(SCRATCH_ROOT, hdrPath, texPath);

  // 4. Run real pinned Three.js (fd2bd09ef8) captures via Playwright Chromium
  console.log("[N06-B] Launching Playwright Chromium for pinned Three.js fd2bd09ef8 captures...");
  const { server, baseUrl } = await startLocalThreeServer(hdrPath, texPath);
  const browserInfo = await launchBrowser("chromium");
  const threeCaptures = {}; // fixtureId -> { T0, T1, faults: { faultId: { linF32, dispU8, linSha, pngSha } } }
  const browserRuntimeMeta = {
    client: browserInfo.client,
    version: browserInfo.version,
    backend: "webgl2",
    renderer_hint: "swiftshader_webgl2_reference_oracle",
  };
  try {
    const context = await browserInfo.browser.newContext({ viewport: { width: WIDTH, height: HEIGHT } });
    const page = await context.newPage();
    page.on("pageerror", (e) => console.error("[ThreeJS pageerror]", e));
    await page.goto(baseUrl, { waitUntil: "networkidle" });
    await page.waitForFunction(() => window.__READY__ === true, { timeout: 30000 });

    const captureThreeVariant = async (fixtureId, variant) => {
      const raw = await page.evaluate(async ([fid, v]) => window.renderFixtureCase(fid, v), [fixtureId, variant]);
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
      };
    };

    for (const fixtureId of Object.keys(FIXTURE_ROI_SPECS)) {
      console.log(`[N06-B] Three.js rendering ${fixtureId} (T0, T1, mapped faults)...`);
      const t0 = await captureThreeVariant(fixtureId, "T0");
      const t1 = await captureThreeVariant(fixtureId, "T1");
      const neededFaults = new Set();
      for (const roi of FIXTURE_ROI_SPECS[fixtureId].rois) {
        for (const fid of roi.fault_ids) neededFaults.add(fid);
      }
      const faults = {};
      for (const faultId of neededFaults) {
        if (faultId === "exposure_plus_third_stop") {
          const d = deriveExposureFault(t0.linF32);
          const pngBuf = encodeRgbPng(d.dispU8, WIDTH, HEIGHT);
          faults[faultId] = {
            linF32: d.linF32,
            dispU8: d.dispU8,
            linSha: sha256Buf(Buffer.from(d.linF32.buffer)),
            dispRgbSha: sha256Buf(d.dispU8),
            pngSha: sha256Buf(pngBuf),
            pngBytes: pngBuf.length,
          };
        } else if (faultId === "double_srgb_transfer") {
          const d = deriveDoubleSrgbFault(t0.linF32, t0.dispU8);
          const pngBuf = encodeRgbPng(d.dispU8, WIDTH, HEIGHT);
          faults[faultId] = {
            linF32: d.linF32,
            dispU8: d.dispU8,
            linSha: sha256Buf(Buffer.from(d.linF32.buffer)),
            dispRgbSha: sha256Buf(d.dispU8),
            pngSha: sha256Buf(pngBuf),
            pngBytes: pngBuf.length,
          };
        } else {
          faults[faultId] = await captureThreeVariant(fixtureId, faultId);
        }
      }
      threeCaptures[fixtureId] = { T0: t0, T1: t1, faults };
    }
    await context.close();
  } finally {
    await browserInfo.browser.close();
    server.close();
  }

  // 5. Load Blender captures and compute exact 6-pair + 9-fault envelopes via compiled MoonBit!
  const blenderCaptures = {}; // `${fixtureId}_${engine}` -> { B0, B1 }
  for (const fixtureId of Object.keys(FIXTURE_ROI_SPECS)) {
    for (const eng of ["cycles", "eevee"]) {
      const loadB = (slot) => {
        const base = path.join(blenderOutDir, `${fixtureId}_${eng}_${slot}`);
        const rawBlenderPngBuf = fs.readFileSync(`${base}.png`);
        const f32Buf = fs.readFileSync(`${base}.f32`);
        const decoded = decodePngRgbU8(rawBlenderPngBuf);
        // Canonicalize display pixels into deterministic metadata-free RGB8 PNG
        // (eliminates Blender tEXt RenderTime/timestamp variance while binding exact pixels)
        const canonicalPngBuf = encodeRgbPng(decoded.rgb, decoded.width, decoded.height);
        return {
          linF32: loadF32(`${base}.f32`),
          dispU8: decoded.rgb,
          linSha: sha256Buf(f32Buf),
          dispRgbSha: sha256Buf(decoded.rgb),
          pngSha: sha256Buf(canonicalPngBuf),
          pngBytes: canonicalPngBuf.length,
        };
      };
      blenderCaptures[`${fixtureId}_${eng}`] = { B0: loadB("B0"), B1: loadB("B1") };
    }
  }

  const evalPairRoi = (fixtureId, roi, capA, capB, maskDigest) => {
    const crop = extractRoiCrop(capA.linF32, capB.linF32, capA.dispU8, capB.dispU8, roi.box);
    const rawJson = bridge.js_compute_roi_metrics_json(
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

  const engineProfiles = {};
  for (const eng of ["cycles", "eevee"]) {
    const profileId = `blender-5.3.0-${eng}-webgl2-v5`;
    const envelopes = [];
    const fixturePins = {};
    let separatingCount = 0;
    let unknownCount = 0;

    for (const [fixtureId, fSpec] of Object.entries(FIXTURE_ROI_SPECS)) {
      const tc = threeCaptures[fixtureId];
      const bc = blenderCaptures[`${fixtureId}_${eng}`];
      fixturePins[fixtureId] = {
        clip_id: fSpec.clip_id,
        rational_sample: `${fSpec.sample_num}/${fSpec.sample_den}`,
        T0: {
          linear_sha256: tc.T0.linSha,
          display_rgb8_sha256: tc.T0.dispRgbSha,
          display_png_sha256: tc.T0.pngSha,
          png_bytes: tc.T0.pngBytes,
        },
        T1: {
          linear_sha256: tc.T1.linSha,
          display_rgb8_sha256: tc.T1.dispRgbSha,
          display_png_sha256: tc.T1.pngSha,
          png_bytes: tc.T1.pngBytes,
        },
        B0: {
          linear_sha256: bc.B0.linSha,
          display_rgb8_sha256: bc.B0.dispRgbSha,
          display_png_sha256: bc.B0.pngSha,
          png_bytes: bc.B0.pngBytes,
        },
        B1: {
          linear_sha256: bc.B1.linSha,
          display_rgb8_sha256: bc.B1.dispRgbSha,
          display_png_sha256: bc.B1.pngSha,
          png_bytes: bc.B1.pngBytes,
        },
        faults: Object.fromEntries(
          Object.entries(tc.faults).map(([fid, fc]) => [
            fid,
            {
              derived_from_t0_linear_sha256: tc.T0.linSha,
              derived_from_t0_display_rgb8_sha256: tc.T0.dispRgbSha,
              derived_from_t0_display_sha256: tc.T0.pngSha,
              fault_linear_sha256: fc.linSha,
              fault_display_rgb8_sha256: fc.dispRgbSha,
              fault_display_png_sha256: fc.pngSha,
              png_bytes: fc.pngBytes,
              magnitude_spec: FAULT_MAGNITUDE_SPECS[fid],
            },
          ]),
        ),
      };

      for (const roi of fSpec.rois) {
        const maskDigest = sha256Buf(Buffer.from(`${fixtureId}:${roi.roi_id}:${JSON.stringify(roi.box)}`, "utf8"));
        // Compute all 6 positive reference pairs once for this ROI
        const mT0T1 = evalPairRoi(fixtureId, roi, tc.T0, tc.T1, maskDigest);
        const mB0B1 = evalPairRoi(fixtureId, roi, bc.B0, bc.B1, maskDigest);
        const mT0B0 = evalPairRoi(fixtureId, roi, tc.T0, bc.B0, maskDigest);
        const mT0B1 = evalPairRoi(fixtureId, roi, tc.T0, bc.B1, maskDigest);
        const mT1B0 = evalPairRoi(fixtureId, roi, tc.T1, bc.B0, maskDigest);
        const mT1B1 = evalPairRoi(fixtureId, roi, tc.T1, bc.B1, maskDigest);
        const sixMetricRes = [mT0T1, mB0B1, mT0B0, mT0B1, mT1B0, mT1B1];

        // Compute mapped single faults against B0 and B1
        const faultEvalMap = {};
        for (const fid of roi.fault_ids) {
          const fc = tc.faults[fid];
          faultEvalMap[fid] = {
            vsB0: evalPairRoi(fixtureId, roi, fc, bc.B0, maskDigest),
            vsB1: evalPairRoi(fixtureId, roi, fc, bc.B1, maskDigest),
            fc,
          };
        }

        for (const metricKind of roi.metrics) {
          const isLinear = (
            metricKind === "mean_linear_rgb_err" ||
            metricKind === "max_linear_rgb_err" ||
            metricKind === "hdr_peak_location_err_px" ||
            metricKind === "roi_energy_rel_err" ||
            metricKind === "highlight_width_rel_err"
          );
          const sixScores = sixMetricRes.map((r) => getMetricValue(r, metricKind));
          // Match each fault strictly to its declared domain/metric mapping
          const activeFaultIds = roi.fault_ids.filter((fid) => {
            if (isLinear && fid === "double_srgb_transfer") return false;
            if (!isLinear && roi.roi_id === "rig_post_roi" && fid === "exposure_plus_third_stop") return false;
            return true;
          });
          const fMags = activeFaultIds.map((fid) => FAULT_MAGNITUDE_SPECS[fid]);
          const fDigests = activeFaultIds.map((fid) => (
            isLinear ? faultEvalMap[fid].fc.linSha : faultEvalMap[fid].fc.pngSha
          ));
          const fB0 = activeFaultIds.map((fid) => getMetricValue(faultEvalMap[fid].vsB0, metricKind));
          const fB1 = activeFaultIds.map((fid) => getMetricValue(faultEvalMap[fid].vsB1, metricKind));

          const sealedRaw = bridge.js_seal_envelope_json(
            profileId,
            eng,
            "webgl2",
            fixtureId,
            roi.roi_id,
            maskDigest,
            fSpec.sample_num,
            fSpec.sample_den,
            metricKind,
            tc.T0.linSha,
            tc.T0.pngSha,
            tc.T1.linSha,
            tc.T1.pngSha,
            bc.B0.linSha,
            bc.B0.pngSha,
            bc.B1.linSha,
            bc.B1.pngSha,
            sixScores,
            activeFaultIds,
            fMags,
            fDigests,
            fB0,
            fB1,
          );
          const sealed = JSON.parse(sealedRaw);
          if (!sealed.ok) throw new Error(`MoonBit seal error (${profileId}/${fixtureId}/${roi.roi_id}/${metricKind}): ${sealedRaw}`);
          const envRec = sealed.envelope;
          if (envRec.verdict === "passed" && !envRec.blocks_qualification) separatingCount++;
          else unknownCount++;
          envelopes.push({
            ...envRec,
            six_pair_scores: {
              "T0/T1": sixScores[0],
              "B0/B1": sixScores[1],
              "T0/B0": sixScores[2],
              "T0/B1": sixScores[3],
              "T1/B0": sixScores[4],
              "T1/B1": sixScores[5],
            },
            psnr_db_t0_b0: mT0B0.psnr_db,
            ssim_luma_t0_b0: mT0B0.ssim_luma,
          });
        }
      }
    }

    engineProfiles[eng] = {
      profile_id: profileId,
      engine: eng,
      backend: "webgl2",
      total_envelopes: envelopes.length,
      separating_count: separatingCount,
      unknown_count: unknownCount,
      verdict: (envelopes.length === 36 && unknownCount === 0) ? "passed" : "unknown",
      fixture_reference_pins: fixturePins,
      envelopes,
    };
  }

  // 6. Execute compiled MoonBit bridge self-tests (SWB5-068 kernel + SWB5-071 RC4 carry-forward)
  const idPos = JSON.parse(bridge.js_validate_identity_pair_json(
    "cycles",
    "a3878669dc6f2048804109181d93856f770c4f7710c748e217486369bc332f22",
    "profile-v5-cycles",
    "fixture-rig-v5",
    "mask-rig-v5",
    "walk_cycle_01",
    6, 24,
    "cam-runtime-v5", 960, 540, env.digest, "lights-v5", 0.0, "srgb_rec709", "srgb_oetf", "Neutral",
    "a3878669dc6f2048804109181d93856f770c4f7710c748e217486369bc332f22",
    "profile-v5-cycles",
    "fixture-rig-v5",
    "mask-rig-v5",
    "walk_cycle_01",
    1, 4,
    "cam-runtime-v5", 960, 540, env.digest, "lights-v5", 0.0, "srgb_rec709", "srgb_oetf", "Neutral",
  ));
  const idNeg = JSON.parse(bridge.js_validate_identity_pair_json(
    "cycles",
    "a3878669dc6f2048804109181d93856f770c4f7710c748e217486369bc332f22",
    "profile-v5-cycles",
    "fixture-rig-v5",
    "mask-rig-v5",
    "walk_cycle_01",
    6, 24,
    "cam-runtime-v5", 960, 540, env.digest, "lights-v5", 0.0, "srgb_rec709", "srgb_oetf", "Neutral",
    "a3878669dc6f2048804109181d93856f770c4f7710c748e217486369bc332f22",
    "profile-v5-cycles",
    "fixture-rig-v5",
    "mask-rig-v5",
    "walk_cycle_01",
    6, 24,
    "cam-runtime-v5", 960, 540, env.digest, "lights-v5", 0.0, "srgb_rec709", "srgb_oetf", "AgX",
  ));
  if (!idPos.ok || idNeg.ok || idNeg.error_kind !== "IdentityMismatch" || idNeg.field !== "tonemapper") {
    throw new Error(`SWB5-068 bridge self-test failed: pos=${JSON.stringify(idPos)} neg=${JSON.stringify(idNeg)}`);
  }

  const rc4Pos = JSON.parse(bridge.js_verify_rc4_round_trip_json(
    1, 1, "walk_cycle_01", "walk_cycle_01",
    "a3878669dc6f2048804109181d93856f770c4f7710c748e217486369bc332f22",
    "a3878669dc6f2048804109181d93856f770c4f7710c748e217486369bc332f22",
    6, 24, 5.81e-7, 0.0002, 0.985, 0.45, 1.0, true,
  ));
  const rc4NegDrift = JSON.parse(bridge.js_verify_rc4_round_trip_json(
    1, 1, "walk_cycle_01", "walk_cycle_01",
    "a3878669dc6f2048804109181d93856f770c4f7710c748e217486369bc332f22",
    "a3878669dc6f2048804109181d93856f770c4f7710c748e217486369bc332f22",
    6, 24, 0.08, 0.0002, 0.985, 0.45, 1.0, true,
  ));
  if (!rc4Pos.ok || rc4Pos.verdict !== "passed" || !rc4NegDrift.ok || rc4NegDrift.verdict !== "failed") {
    throw new Error(`SWB5-071 bridge self-test failed: pos=${JSON.stringify(rc4Pos)} neg=${JSON.stringify(rc4NegDrift)}`);
  }

  const gitInfo = getGitTreeInfo(INTEGRATION_ROOT);
  const frozenDoc = {
    schema: "jenevelle-v5-lookdev-frozen-envelope/1",
    run_id: "jenevelle-v5-impl-20261206",
    wave: 2,
    task_id: "N06-B",
    owner_cell: "worker-06",
    git_head: gitInfo.commit,
    git_tree: gitInfo.tree,
    working_tree_dirty: gitInfo.dirty,
    candidate_contamination: false,
    frozen_before_candidate_comparison: true,
    resolution: { width: WIDTH, height: HEIGHT },
    display_canonicalization: {
      pixel_layout: "top_left_rgb8_960x540_1555200_bytes",
      display_rgb8_sha256_definition: "SHA-256 of canonical decoded top-left RGB8 display bytes (width*height*3)",
      display_png_sha256_definition: "SHA-256 of deterministic metadata-free RGB8 PNG encoded from canonical dispU8 (zero tEXt/timestamp chunks)",
    },
    color_pipeline: {
      working_primaries: "srgb_rec709",
      transfer_function: "srgb_oetf",
      tonemapper: "Neutral",
      blender_view_transform: "Khronos PBR Neutral",
      threejs_tone_mapping: "THREE.NeutralToneMapping",
      exposure_ev: 0.0,
    },
    shared_assets: {
      hdr_environment_sha256: env.digest,
      material_ball_srgb_texture_sha256: matTex.digest,
      asymmetric_rig_glb_sha256: sha256File(REAL_GLB_PATH),
    },
    reference_toolchains: {
      blender_version: "5.3.0",
      blender_build_hash: "02f0899d78e3",
      blender_binary_sha256: sha256File(BLENDER_BIN),
      blender_cycles_threads: 1,
      blender_cycles_use_light_tree: false,
      blender_cycles_b0_seed: 42,
      blender_procedural_meshes_deterministic: true,
      threejs_commit: "fd2bd09ef84abb6c80d825066d193812aed1e1e4",
      threejs_browser_runtime: browserRuntimeMeta,
    },
    bridge_self_tests: {
      swb5_068_kernel_positive: idPos,
      swb5_068_kernel_negative_tonemapper: idNeg,
      swb5_071_rc4_positive: rc4Pos,
      swb5_071_rc4_negative_joint_drift: rc4NegDrift,
    },
    engine_profiles: engineProfiles,
  };

  fs.writeFileSync(OUTPUT_ENVELOPE, JSON.stringify(frozenDoc, null, 2) + "\n", "utf8");
  console.log("[N06-B] Wrote", OUTPUT_ENVELOPE);
  console.log("[N06-B] Cycles summary:", {
    total: engineProfiles.cycles.total_envelopes,
    separating: engineProfiles.cycles.separating_count,
    unknown: engineProfiles.cycles.unknown_count,
    verdict: engineProfiles.cycles.verdict,
  });
  console.log("[N06-B] EEVEE summary:", {
    total: engineProfiles.eevee.total_envelopes,
    separating: engineProfiles.eevee.separating_count,
    unknown: engineProfiles.eevee.unknown_count,
    verdict: engineProfiles.eevee.verdict,
  });
  for (const eng of ["cycles", "eevee"]) {
    const unk = engineProfiles[eng].envelopes.filter((e) => e.verdict !== "passed");
    if (unk.length > 0) {
      console.log(`[N06-B] ${eng} non-separating (${unk.length}):`);
      for (const e of unk) {
        console.log(`  ${e.fixture}/${e.roi_id}/${e.metric}: P=${e.positive_p.toFixed(5)} N=${e.negative_n.toFixed(5)} T0B0=${e.six_pair_scores["T0/B0"].toFixed(5)}`);
      }
    }
  }
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
