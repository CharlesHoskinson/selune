#!/usr/bin/env node
/**
 * Jenevelle v4 Phase 0 Benchmark Harness, Canonical Output Comparator,
 * GPU Staging Feasibility Probe, and Release Loader Closure Auditor.
 *
 * Covers SWB4-061, SWB4-062, SWB4-063, SWB4-065, SWB4-066, SWB4-067
 * (with real positive and negative controls per requirement).
 *
 * Usage:
 *   node bench_runner.mjs --mode all --build-dir <DIR> [--samples 30] [--warmup 5]
 *   node bench_runner.mjs --check SWB4-061 --build-dir <DIR>
 *   node bench_runner.mjs --check SWB4-062 --build-dir <DIR>
 *   node bench_runner.mjs --check SWB4-063 --build-dir <DIR>
 *   node bench_runner.mjs --check SWB4-065
 *   node bench_runner.mjs --check SWB4-066 --build-dir <DIR>
 *   node bench_runner.mjs --check SWB4-067 --build-dir <DIR>
 */

import fs from "node:fs";
import path from "node:path";
import os from "node:os";
import crypto from "node:crypto";
import zlib from "node:zlib";
import { performance } from "node:perf_hooks";
import { execFileSync } from "node:child_process";
import { fileURLToPath } from "node:url";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const REPO_ROOT = path.resolve(__dirname, "../../..");

const W1_NODE_COUNT = 10000;
const W1_OUT_FLOATS = 160000;
const W1_OUT_BYTES = 640000;
const W1_SEED = 0x57314a56 >>> 0;
const W1_CANONICAL_FRAME = 17;

const W2_RIG_COUNT = 100;
const W2_JOINTS_PER_RIG = 64;
const W2_KEYFRAME_COUNT = 8;
const W2_OUT_FLOATS = 102400;
const W2_OUT_BYTES = 409600;
const W2_SEED = 0x57324a56 >>> 0;
const W2_CANONICAL_FRAME = 23;

const W3_DIM = 64;
const W3_VOLUME = 262144;
const W3_MAX_QUADS = 65536;
const W3_SEED = 0x57334a56 >>> 0;
const W3_CANONICAL_VARIANT = 0;

const W4_PARTICLE_COUNT = 100000;
const W4_OUT_FLOATS = 400000;
const W4_OUT_BYTES = 1600000;
const W4_SEED = 0x57344a56 >>> 0;
const W4_CANONICAL_STEPS = 5;

const REQUIRED_TARGETS = ["plain_js", "moonbit_js", "moonbit_wasm_gc", "moonbit_wasm"];
const BROTLI_BUDGET_BYTES = 16384;
const COMPILED_WORKER_FILE = "selunecraft_worker_mbt.mjs";
const COMPILED_WORKER_CAP_BYTES = 24576;

const FLOAT_TOLERANCES = {
  w1_hierarchy_10k: { kind: "f32", abs_tol: 1e-4, max_ulp_advisory: 64 },
  w2_skinning_100rigs: { kind: "f32", abs_tol: 1e-4, max_ulp_advisory: 64 },
  w3_voxel_mesh_64: { kind: "u32_exact", abs_tol: 0, max_ulp_advisory: 0 },
  w4_particles_100k: { kind: "f32", abs_tol: 1e-4, max_ulp_advisory: 64 },
};

// ============================================================================
// Utilities: hashing, Brotli q11/w22, percentiles, provenance
// ============================================================================

function sha256Buf(buf) {
  return crypto.createHash("sha256").update(buf).digest("hex");
}

function sha256File(filePath) {
  return sha256Buf(fs.readFileSync(filePath));
}

function brotliQ11W22Size(buf) {
  if (buf.byteLength === 0) return 0;
  return zlib.brotliCompressSync(buf, {
    params: {
      [zlib.constants.BROTLI_PARAM_QUALITY]: 11,
      [zlib.constants.BROTLI_PARAM_LGWIN]: 22,
    },
  }).byteLength;
}

function fnv1a32(u8) {
  let h = 2166136261 >>> 0;
  for (let i = 0; i < u8.byteLength; i++) {
    h ^= u8[i];
    h = Math.imul(h, 16777619) >>> 0;
  }
  return h >>> 0;
}

function computeStats(samples) {
  const sorted = [...samples].sort((a, b) => a - b);
  const n = sorted.length;
  if (n === 0) {
    return { n: 0, min: null, p50: null, p95: null, p99: null, max: null, mean: null };
  }
  const pct = (p) => {
    const idx = Math.min(n - 1, Math.max(0, Math.ceil((p / 100) * n) - 1));
    return Number(sorted[idx].toFixed(4));
  };
  const sum = sorted.reduce((acc, v) => acc + v, 0);
  return {
    n,
    min: Number(sorted[0].toFixed(4)),
    p50: pct(50),
    p95: pct(95),
    p99: pct(99),
    max: Number(sorted[n - 1].toFixed(4)),
    mean: Number((sum / n).toFixed(4)),
  };
}

function safeExec(cmd, args, cwd = REPO_ROOT) {
  try {
    return execFileSync(cmd, args, { cwd, encoding: "utf8", stdio: ["ignore", "pipe", "pipe"] }).trim();
  } catch {
    return "unavailable";
  }
}

function computeSourceDigest() {
  const files = [
    "moon.pkg",
    "math.mbt",
    "workloads.mbt",
    "exports.mbt",
    "slab_js.mbt",
    "slab_wasm_gc.mbt",
    "slab_wasm.mbt",
    "slab_native.mbt",
    "bench_runner.mjs",
  ];
  const h = crypto.createHash("sha256");
  for (const rel of files) {
    const full = path.join(__dirname, rel);
    h.update(rel + "\n");
    h.update(fs.readFileSync(full));
    h.update("\n");
  }
  return h.digest("hex");
}

function computeFixtureDigests() {
  const mk = (obj) => sha256Buf(Buffer.from(JSON.stringify(obj)));
  return {
    w1_hierarchy_10k: mk({
      id: "w1_hierarchy_10k",
      nodes: W1_NODE_COUNT,
      out_bytes: W1_OUT_BYTES,
      seed: W1_SEED,
      canonical_frame: W1_CANONICAL_FRAME,
    }),
    w2_skinning_100rigs: mk({
      id: "w2_skinning_100rigs",
      rigs: W2_RIG_COUNT,
      joints_per_rig: W2_JOINTS_PER_RIG,
      keyframes: W2_KEYFRAME_COUNT,
      out_bytes: W2_OUT_BYTES,
      seed: W2_SEED,
      canonical_frame: W2_CANONICAL_FRAME,
    }),
    w3_voxel_mesh_64: mk({
      id: "w3_voxel_mesh_64",
      dim: W3_DIM,
      volume: W3_VOLUME,
      max_quads: W3_MAX_QUADS,
      seed: W3_SEED,
      canonical_variant: W3_CANONICAL_VARIANT,
    }),
    w4_particles_100k: mk({
      id: "w4_particles_100k",
      particles: W4_PARTICLE_COUNT,
      out_bytes: W4_OUT_BYTES,
      seed: W4_SEED,
      canonical_steps: W4_CANONICAL_STEPS,
    }),
  };
}

// ============================================================================
// Plain JS Reference Oracles (idiomatic typed-array SoA, Three.js baseline)
// ============================================================================

function xorshift32(state) {
  let x = (state >>> 0) === 0 ? 0x9e3779b9 : state >>> 0;
  x = (x ^ (x << 13)) >>> 0;
  x = (x ^ (x >>> 17)) >>> 0;
  x = (x ^ (x << 5)) >>> 0;
  return x >>> 0;
}

function u32ToUnitF32(u) {
  return Math.fround((u >>> 8) * (1.0 / 16777216.0));
}

function u32ToSignedF32(u) {
  return Math.fround(u32ToUnitF32(u) * 2.0 - 1.0);
}

const INV_TWO_PI = Math.fround(0.15915494309189535);
const TWO_PI = Math.fround(6.283185307179586);
const PI = Math.fround(3.141592653589793);
const HALF_PI = Math.fround(1.5707963267948966);
const SIN_C3 = Math.fround(-0.1666666716337204);
const SIN_C5 = Math.fround(0.008333333767950535);
const SIN_C7 = Math.fround(-0.00019841270113829523);

function fastSinF32(x) {
  const scaled = x * INV_TWO_PI;
  const k = Math.trunc(scaled >= 0 ? scaled + 0.5 : scaled - 0.5);
  let r = x - k * TWO_PI;
  if (r > HALF_PI) r = PI - r;
  else if (r < -HALF_PI) r = -PI - r;
  const r2 = r * r;
  return r * (1.0 + r2 * (SIN_C3 + r2 * (SIN_C5 + r2 * SIN_C7)));
}

function fastCosF32(x) {
  return fastSinF32(x + HALF_PI);
}

function mat4FromTrsInto(dst, off, tx, ty, tz, qx, qy, qz, qw, sx, sy, sz) {
  const x2 = qx + qx;
  const y2 = qy + qy;
  const z2 = qz + qz;
  const xx = qx * x2;
  const xy = qx * y2;
  const xz = qx * z2;
  const yy = qy * y2;
  const yz = qy * z2;
  const zz = qz * z2;
  const wx = qw * x2;
  const wy = qw * y2;
  const wz = qw * z2;
  dst[off + 0] = (1.0 - (yy + zz)) * sx;
  dst[off + 1] = (xy + wz) * sx;
  dst[off + 2] = (xz - wy) * sx;
  dst[off + 3] = 0.0;
  dst[off + 4] = (xy - wz) * sy;
  dst[off + 5] = (1.0 - (xx + zz)) * sy;
  dst[off + 6] = (yz + wx) * sy;
  dst[off + 7] = 0.0;
  dst[off + 8] = (xz + wy) * sz;
  dst[off + 9] = (yz - wx) * sz;
  dst[off + 10] = (1.0 - (xx + yy)) * sz;
  dst[off + 11] = 0.0;
  dst[off + 12] = tx;
  dst[off + 13] = ty;
  dst[off + 14] = tz;
  dst[off + 15] = 1.0;
}

function mat4MulInto(dst, dOff, a, aOff, b, bOff) {
  const a00 = a[aOff + 0], a10 = a[aOff + 1], a20 = a[aOff + 2], a30 = a[aOff + 3];
  const a01 = a[aOff + 4], a11 = a[aOff + 5], a21 = a[aOff + 6], a31 = a[aOff + 7];
  const a02 = a[aOff + 8], a12 = a[aOff + 9], a22 = a[aOff + 10], a32 = a[aOff + 11];
  const a03 = a[aOff + 12], a13 = a[aOff + 13], a23 = a[aOff + 14], a33 = a[aOff + 15];

  let b0 = b[bOff + 0], b1 = b[bOff + 1], b2 = b[bOff + 2], b3 = b[bOff + 3];
  dst[dOff + 0] = a00 * b0 + a01 * b1 + a02 * b2 + a03 * b3;
  dst[dOff + 1] = a10 * b0 + a11 * b1 + a12 * b2 + a13 * b3;
  dst[dOff + 2] = a20 * b0 + a21 * b1 + a22 * b2 + a23 * b3;
  dst[dOff + 3] = a30 * b0 + a31 * b1 + a32 * b2 + a33 * b3;

  b0 = b[bOff + 4]; b1 = b[bOff + 5]; b2 = b[bOff + 6]; b3 = b[bOff + 7];
  dst[dOff + 4] = a00 * b0 + a01 * b1 + a02 * b2 + a03 * b3;
  dst[dOff + 5] = a10 * b0 + a11 * b1 + a12 * b2 + a13 * b3;
  dst[dOff + 6] = a20 * b0 + a21 * b1 + a22 * b2 + a23 * b3;
  dst[dOff + 7] = a30 * b0 + a31 * b1 + a32 * b2 + a33 * b3;

  b0 = b[bOff + 8]; b1 = b[bOff + 9]; b2 = b[bOff + 10]; b3 = b[bOff + 11];
  dst[dOff + 8] = a00 * b0 + a01 * b1 + a02 * b2 + a03 * b3;
  dst[dOff + 9] = a10 * b0 + a11 * b1 + a12 * b2 + a13 * b3;
  dst[dOff + 10] = a20 * b0 + a21 * b1 + a22 * b2 + a23 * b3;
  dst[dOff + 11] = a30 * b0 + a31 * b1 + a32 * b2 + a33 * b3;

  b0 = b[bOff + 12]; b1 = b[bOff + 13]; b2 = b[bOff + 14]; b3 = b[bOff + 15];
  dst[dOff + 12] = a00 * b0 + a01 * b1 + a02 * b2 + a03 * b3;
  dst[dOff + 13] = a10 * b0 + a11 * b1 + a12 * b2 + a13 * b3;
  dst[dOff + 14] = a20 * b0 + a21 * b1 + a22 * b2 + a23 * b3;
  dst[dOff + 15] = a30 * b0 + a31 * b1 + a32 * b2 + a33 * b3;
}

function mat4InvertAffineInto(dst, dOff, src, sOff) {
  const m00 = src[sOff + 0], m10 = src[sOff + 1], m20 = src[sOff + 2];
  const m01 = src[sOff + 4], m11 = src[sOff + 5], m21 = src[sOff + 6];
  const m02 = src[sOff + 8], m12 = src[sOff + 9], m22 = src[sOff + 10];
  const tx = src[sOff + 12], ty = src[sOff + 13], tz = src[sOff + 14];
  const c00 = m11 * m22 - m12 * m21;
  const c01 = m12 * m20 - m10 * m22;
  const c02 = m10 * m21 - m11 * m20;
  const det = m00 * c00 + m01 * c01 + m02 * c02;
  if (Math.abs(det) < 1e-12) return false;
  const invDet = 1.0 / det;
  const r00 = c00 * invDet;
  const r01 = (m02 * m21 - m01 * m22) * invDet;
  const r02 = (m01 * m12 - m02 * m11) * invDet;
  const r10 = c01 * invDet;
  const r11 = (m00 * m22 - m02 * m20) * invDet;
  const r12 = (m02 * m10 - m00 * m12) * invDet;
  const r20 = c02 * invDet;
  const r21 = (m01 * m20 - m00 * m21) * invDet;
  const r22 = (m00 * m11 - m01 * m10) * invDet;
  dst[dOff + 0] = r00; dst[dOff + 1] = r10; dst[dOff + 2] = r20; dst[dOff + 3] = 0.0;
  dst[dOff + 4] = r01; dst[dOff + 5] = r11; dst[dOff + 6] = r21; dst[dOff + 7] = 0.0;
  dst[dOff + 8] = r02; dst[dOff + 9] = r12; dst[dOff + 10] = r22; dst[dOff + 11] = 0.0;
  dst[dOff + 12] = -(r00 * tx + r01 * ty + r02 * tz);
  dst[dOff + 13] = -(r10 * tx + r11 * ty + r12 * tz);
  dst[dOff + 14] = -(r20 * tx + r21 * ty + r22 * tz);
  dst[dOff + 15] = 1.0;
  return true;
}

function createPlainJsBackend() {
  const slabAb = new ArrayBuffer(4194304);
  const slabU8 = new Uint8Array(slabAb);
  const slabU32 = new Uint32Array(slabAb);
  const slabF32 = new Float32Array(slabAb);

  // W1 state
  const w1Parent = new Int32Array(W1_NODE_COUNT);
  const w1Tx = new Float32Array(W1_NODE_COUNT);
  const w1Ty = new Float32Array(W1_NODE_COUNT);
  const w1Tz = new Float32Array(W1_NODE_COUNT);
  const w1Rx = new Float32Array(W1_NODE_COUNT);
  const w1Ry = new Float32Array(W1_NODE_COUNT);
  const w1Rz = new Float32Array(W1_NODE_COUNT);
  const w1Sx = new Float32Array(W1_NODE_COUNT);
  const w1Sy = new Float32Array(W1_NODE_COUNT);
  const w1Sz = new Float32Array(W1_NODE_COUNT);
  const w1Local = new Float32Array(16);
  const w1World = new Float32Array(W1_OUT_FLOATS);

  function w1Init() {
    let rng = W1_SEED;
    for (let i = 0; i < W1_NODE_COUNT; i++) {
      w1Parent[i] = i < 10 ? -1 : ((i - 1) / 3) | 0;
      rng = xorshift32(rng); w1Tx[i] = u32ToSignedF32(rng) * 2.0;
      rng = xorshift32(rng); w1Ty[i] = u32ToSignedF32(rng) * 2.0;
      rng = xorshift32(rng); w1Tz[i] = u32ToSignedF32(rng) * 2.0;
      rng = xorshift32(rng); w1Rx[i] = u32ToSignedF32(rng) * 0.5;
      rng = xorshift32(rng); w1Ry[i] = u32ToSignedF32(rng) * 0.5;
      rng = xorshift32(rng); w1Rz[i] = u32ToSignedF32(rng) * 0.5;
      rng = xorshift32(rng);
      const sc = 0.95 + u32ToUnitF32(rng) * 0.1;
      w1Sx[i] = sc; w1Sy[i] = sc; w1Sz[i] = sc;
    }
    return W1_NODE_COUNT;
  }

  function w1Compute(frameIdx) {
    const fmod = ((frameIdx % 600) + 600) % 600;
    const t = fmod * (1.0 / 60.0);
    for (let i = 0; i < W1_NODE_COUNT; i++) {
      const phase = t + (i & 255) * 0.025;
      const tx = w1Tx[i] + fastSinF32(phase) * 0.15;
      const ty = w1Ty[i] + fastCosF32(phase) * 0.15;
      const tz = w1Tz[i];
      const ax = w1Rx[i] * t + 0.1;
      const ay = w1Ry[i] * t + 0.2;
      const az = w1Rz[i] * t;
      const angle = Math.sqrt(ax * ax + ay * ay + az * az);
      const halfA = angle * 0.5;
      const sinH = fastSinF32(halfA);
      const cosH = fastCosF32(halfA);
      const invA = angle > 1e-12 ? 1.0 / angle : 0.0;
      let qx = ax * invA * sinH;
      let qy = ay * invA * sinH;
      let qz = az * invA * sinH;
      let qw = cosH;
      const qlen = Math.sqrt(qx * qx + qy * qy + qz * qz + qw * qw);
      const invQ = qlen > 1e-12 ? 1.0 / qlen : 1.0;
      qx *= invQ; qy *= invQ; qz *= invQ; qw *= invQ;
      const p = w1Parent[i];
      const dOff = i * 16;
      if (p < 0) {
        mat4FromTrsInto(w1World, dOff, tx, ty, tz, qx, qy, qz, qw, w1Sx[i], w1Sy[i], w1Sz[i]);
      } else {
        mat4FromTrsInto(w1Local, 0, tx, ty, tz, qx, qy, qz, qw, w1Sx[i], w1Sy[i], w1Sz[i]);
        mat4MulInto(w1World, dOff, w1World, p * 16, w1Local, 0);
      }
    }
    return W1_OUT_FLOATS;
  }

  function w1Pack() {
    slabF32.set(w1World, 0);
    return W1_OUT_BYTES;
  }

  // W2 state
  const w2JointParent = new Int32Array(W2_JOINTS_PER_RIG);
  const w2BindWorld = new Float32Array(W2_JOINTS_PER_RIG * 16);
  const w2InvBind = new Float32Array(W2_JOINTS_PER_RIG * 16);
  const w2Clips = new Float32Array(2 * W2_KEYFRAME_COUNT * W2_JOINTS_PER_RIG * 10);
  const w2RigPhase = new Float32Array(W2_RIG_COUNT);
  const w2RigBlend = new Float32Array(W2_RIG_COUNT);
  const w2ScratchLocal = new Float32Array(16);
  const w2ScratchWorld = new Float32Array(W2_JOINTS_PER_RIG * 16);
  const w2PaletteOut = new Float32Array(W2_OUT_FLOATS);

  function w2Init() {
    const joints = W2_JOINTS_PER_RIG;
    for (let j = 0; j < joints; j++) {
      w2JointParent[j] =
        j === 0 ? -1 : j <= 5 ? j - 1 : j === 6 ? 0 : j < 18 ? j - 1 :
        j === 18 ? 0 : j < 30 ? j - 1 : j === 30 ? 5 : j < 46 ? j - 1 :
        j === 46 ? 5 : j < 62 ? j - 1 : j === 62 ? 5 : 62;
    }
    let rng = W2_SEED;
    for (let j = 0; j < joints; j++) {
      rng = xorshift32(rng); const bx = u32ToSignedF32(rng) * 0.08;
      rng = xorshift32(rng); const by = 0.18 + u32ToUnitF32(rng) * 0.06;
      rng = xorshift32(rng); const bz = u32ToSignedF32(rng) * 0.08;
      rng = xorshift32(rng); const qx = u32ToSignedF32(rng) * 0.15;
      rng = xorshift32(rng); const qy = u32ToSignedF32(rng) * 0.15;
      rng = xorshift32(rng); const qz = u32ToSignedF32(rng) * 0.15;
      const qw = 1.0;
      const ql = Math.sqrt(qx * qx + qy * qy + qz * qz + qw * qw);
      const iq = ql > 1e-12 ? 1.0 / ql : 1.0;
      const p = w2JointParent[j];
      if (p < 0) {
        mat4FromTrsInto(w2BindWorld, j * 16, bx, by, bz, qx * iq, qy * iq, qz * iq, qw * iq, 1, 1, 1);
      } else {
        mat4FromTrsInto(w2ScratchLocal, 0, bx, by, bz, qx * iq, qy * iq, qz * iq, qw * iq, 1, 1, 1);
        mat4MulInto(w2BindWorld, j * 16, w2BindWorld, p * 16, w2ScratchLocal, 0);
      }
      if (!mat4InvertAffineInto(w2InvBind, j * 16, w2BindWorld, j * 16)) return -2;
    }
    for (let c = 0; c < 2; c++) {
      for (let k = 0; k < W2_KEYFRAME_COUNT; k++) {
        const kfPhase = k * 0.7853981633974483;
        for (let j = 0; j < joints; j++) {
          const off = ((c * W2_KEYFRAME_COUNT + k) * joints + j) * 10;
          const jF = (j + 1) * 0.07;
          const cSign = c === 0 ? 1.0 : -1.0;
          const tx = fastSinF32(kfPhase + jF) * 0.05 * cSign;
          const ty = 0.18 + fastCosF32(kfPhase + jF) * 0.03;
          const tz = fastSinF32(kfPhase * 2.0 - jF) * 0.04;
          const rx = fastSinF32(kfPhase + jF * 1.3) * 0.28 * cSign;
          const ry = fastCosF32(kfPhase - jF * 0.9) * 0.22;
          const rz = fastSinF32(kfPhase * 0.5 + jF) * 0.18;
          const rw = 1.0;
          const rl = Math.sqrt(rx * rx + ry * ry + rz * rz + rw * rw);
          const ir = rl > 1e-12 ? 1.0 / rl : 1.0;
          const sc = 1.0 + fastSinF32(kfPhase) * 0.02;
          w2Clips[off + 0] = tx; w2Clips[off + 1] = ty; w2Clips[off + 2] = tz;
          w2Clips[off + 3] = rx * ir; w2Clips[off + 4] = ry * ir; w2Clips[off + 5] = rz * ir; w2Clips[off + 6] = rw * ir;
          w2Clips[off + 7] = sc; w2Clips[off + 8] = sc; w2Clips[off + 9] = sc;
        }
      }
    }
    for (let r = 0; r < W2_RIG_COUNT; r++) {
      rng = xorshift32(rng); w2RigPhase[r] = u32ToUnitF32(rng) * W2_KEYFRAME_COUNT;
      rng = xorshift32(rng); w2RigBlend[r] = u32ToUnitF32(rng);
    }
    return W2_RIG_COUNT * joints;
  }

  function w2Compute(frameIdx) {
    const joints = W2_JOINTS_PER_RIG;
    const kfCnt = W2_KEYFRAME_COUNT;
    const clipStride = kfCnt * joints * 10;
    const fmod = ((frameIdx % 600) + 600) % 600;
    const tBase = fmod * 0.125;
    for (let r = 0; r < W2_RIG_COUNT; r++) {
      const rawT = tBase + w2RigPhase[r];
      const wraps = Math.floor(rawT / kfCnt);
      let sampleT = rawT - wraps * kfCnt;
      if (sampleT < 0) sampleT += kfCnt;
      const k0Raw = Math.floor(sampleT) | 0;
      const k0 = ((k0Raw % kfCnt) + kfCnt) % kfCnt;
      const k1 = (k0 + 1) % kfCnt;
      const alpha = sampleT - k0Raw;
      const invA = 1.0 - alpha;
      let bw = w2RigBlend[r] + fastSinF32(tBase * 0.25 + r * 0.1) * 0.25;
      if (bw < 0.0) bw = 0.0;
      else if (bw > 1.0) bw = 1.0;
      const invBw = 1.0 - bw;
      const a0Base = k0 * joints * 10;
      const a1Base = k1 * joints * 10;
      const b0Base = clipStride + a0Base;
      const b1Base = clipStride + a1Base;
      const rigOutBase = r * joints * 16;

      for (let j = 0; j < joints; j++) {
        const j10 = j * 10;
        const oa0 = a0Base + j10, oa1 = a1Base + j10;
        const ob0 = b0Base + j10, ob1 = b1Base + j10;

        const atx = w2Clips[oa0] * invA + w2Clips[oa1] * alpha;
        const aty = w2Clips[oa0 + 1] * invA + w2Clips[oa1 + 1] * alpha;
        const atz = w2Clips[oa0 + 2] * invA + w2Clips[oa1 + 2] * alpha;
        const dotA = w2Clips[oa0 + 3] * w2Clips[oa1 + 3] + w2Clips[oa0 + 4] * w2Clips[oa1 + 4] +
          w2Clips[oa0 + 5] * w2Clips[oa1 + 5] + w2Clips[oa0 + 6] * w2Clips[oa1 + 6];
        const sa = dotA < 0 ? -alpha : alpha;
        let aqx = w2Clips[oa0 + 3] * invA + w2Clips[oa1 + 3] * sa;
        let aqy = w2Clips[oa0 + 4] * invA + w2Clips[oa1 + 4] * sa;
        let aqz = w2Clips[oa0 + 5] * invA + w2Clips[oa1 + 5] * sa;
        let aqw = w2Clips[oa0 + 6] * invA + w2Clips[oa1 + 6] * sa;
        const al = Math.sqrt(aqx * aqx + aqy * aqy + aqz * aqz + aqw * aqw);
        const ial = al > 1e-12 ? 1.0 / al : 1.0;
        aqx *= ial; aqy *= ial; aqz *= ial; aqw *= ial;
        const asx = w2Clips[oa0 + 7] * invA + w2Clips[oa1 + 7] * alpha;
        const asy = w2Clips[oa0 + 8] * invA + w2Clips[oa1 + 8] * alpha;
        const asz = w2Clips[oa0 + 9] * invA + w2Clips[oa1 + 9] * alpha;

        const btx = w2Clips[ob0] * invA + w2Clips[ob1] * alpha;
        const bty = w2Clips[ob0 + 1] * invA + w2Clips[ob1 + 1] * alpha;
        const btz = w2Clips[ob0 + 2] * invA + w2Clips[ob1 + 2] * alpha;
        const dotB = w2Clips[ob0 + 3] * w2Clips[ob1 + 3] + w2Clips[ob0 + 4] * w2Clips[ob1 + 4] +
          w2Clips[ob0 + 5] * w2Clips[ob1 + 5] + w2Clips[ob0 + 6] * w2Clips[ob1 + 6];
        const sb = dotB < 0 ? -alpha : alpha;
        let bqx = w2Clips[ob0 + 3] * invA + w2Clips[ob1 + 3] * sb;
        let bqy = w2Clips[ob0 + 4] * invA + w2Clips[ob1 + 4] * sb;
        let bqz = w2Clips[ob0 + 5] * invA + w2Clips[ob1 + 5] * sb;
        let bqw = w2Clips[ob0 + 6] * invA + w2Clips[ob1 + 6] * sb;
        const bl = Math.sqrt(bqx * bqx + bqy * bqy + bqz * bqz + bqw * bqw);
        const ibl = bl > 1e-12 ? 1.0 / bl : 1.0;
        bqx *= ibl; bqy *= ibl; bqz *= ibl; bqw *= ibl;
        const bsx = w2Clips[ob0 + 7] * invA + w2Clips[ob1 + 7] * alpha;
        const bsy = w2Clips[ob0 + 8] * invA + w2Clips[ob1 + 8] * alpha;
        const bsz = w2Clips[ob0 + 9] * invA + w2Clips[ob1 + 9] * alpha;

        const tx = atx * invBw + btx * bw;
        const ty = aty * invBw + bty * bw;
        const tz = atz * invBw + btz * bw;
        const dotAB = aqx * bqx + aqy * bqy + aqz * bqz + aqw * bqw;
        const sbw = dotAB < 0 ? -bw : bw;
        let qx = aqx * invBw + bqx * sbw;
        let qy = aqy * invBw + bqy * sbw;
        let qz = aqz * invBw + bqz * sbw;
        let qw = aqw * invBw + bqw * sbw;
        const ql = Math.sqrt(qx * qx + qy * qy + qz * qz + qw * qw);
        const iql = ql > 1e-12 ? 1.0 / ql : 1.0;
        qx *= iql; qy *= iql; qz *= iql; qw *= iql;
        const sx = asx * invBw + bsx * bw;
        const sy = asy * invBw + bsy * bw;
        const sz = asz * invBw + bsz * bw;

        const j16 = j * 16;
        const p = w2JointParent[j];
        if (p < 0) {
          mat4FromTrsInto(w2ScratchWorld, j16, tx, ty, tz, qx, qy, qz, qw, sx, sy, sz);
        } else {
          mat4FromTrsInto(w2ScratchLocal, 0, tx, ty, tz, qx, qy, qz, qw, sx, sy, sz);
          mat4MulInto(w2ScratchWorld, j16, w2ScratchWorld, p * 16, w2ScratchLocal, 0);
        }
        mat4MulInto(w2PaletteOut, rigOutBase + j16, w2ScratchWorld, j16, w2InvBind, j16);
      }
    }
    return W2_OUT_FLOATS;
  }

  function w2Pack() {
    slabF32.set(w2PaletteOut, 0);
    return W2_OUT_BYTES;
  }

  // W3 state
  const w3Voxels = new Uint8Array(W3_VOLUME);
  const w3Verts = new Uint32Array(W3_MAX_QUADS * 8);
  const w3Indices = new Uint32Array(W3_MAX_QUADS * 6);
  let w3LastQuads = 0;

  function voxelHash(x, y, z, seed) {
    let h = (seed ^ Math.imul(x, 374761393)) >>> 0;
    h = (h ^ Math.imul(y, 668265263)) >>> 0;
    h = (h ^ Math.imul(z, 2147483647)) >>> 0;
    h = Math.imul((h ^ (h >>> 13)) >>> 0, 1274126177) >>> 0;
    return (h ^ (h >>> 16)) >>> 0;
  }

  function w3SolidI(x, y, z) {
    if (x < 0 || x >= 64 || y < 0 || y >= 64 || z < 0 || z >= 64) return 0;
    return w3Voxels[(y << 12) | (z << 6) | x] !== 0 ? 1 : 0;
  }

  function w3Init() {
    for (let z = 0; z < W3_DIM; z++) {
      for (let x = 0; x < W3_DIM; x++) {
        const h1 = ((x * 3 + z * 5) & 15) - 7;
        const h2 = ((x * 7 - z * 3) & 7) - 3;
        const ridge = voxelHash(x >> 2, 0, z >> 2, W3_SEED) & 7;
        let height = 24 + (h1 >> 1) + (h2 >> 1) + ridge;
        if (height < 14) height = 14;
        else if (height > 48) height = 48;
        for (let y = 0; y < W3_DIM; y++) {
          const idx = (y << 12) | (z << 6) | x;
          if (y > height) w3Voxels[idx] = 0;
          else if (y >= 6 && y <= 26 && (voxelHash(x >> 1, y >> 1, z >> 1, (W3_SEED ^ 0xa5a5) >>> 0) & 15) === 0) w3Voxels[idx] = 0;
          else if (y === height) w3Voxels[idx] = 3;
          else if (y >= height - 3) w3Voxels[idx] = 2;
          else if ((voxelHash(x, y, z, W3_SEED) & 31) === 0) w3Voxels[idx] = 4;
          else w3Voxels[idx] = 1;
        }
      }
    }
    return W3_VOLUME;
  }

  function w3EmitQuad(q, x, y, z, face, blk, ao0, ao1, ao2, ao3) {
    let c0x, c0y, c0z, c1x, c1y, c1z, c2x, c2y, c2z, c3x, c3y, c3z;
    if (face === 0) { c0x = x + 1; c0y = y; c0z = z; c1x = x + 1; c1y = y + 1; c1z = z; c2x = x + 1; c2y = y + 1; c2z = z + 1; c3x = x + 1; c3y = y; c3z = z + 1; }
    else if (face === 1) { c0x = x; c0y = y; c0z = z + 1; c1x = x; c1y = y + 1; c1z = z + 1; c2x = x; c2y = y + 1; c2z = z; c3x = x; c3y = y; c3z = z; }
    else if (face === 2) { c0x = x; c0y = y + 1; c0z = z; c1x = x; c1y = y + 1; c1z = z + 1; c2x = x + 1; c2y = y + 1; c2z = z + 1; c3x = x + 1; c3y = y + 1; c3z = z; }
    else if (face === 3) { c0x = x; c0y = y; c0z = z + 1; c1x = x; c1y = y; c1z = z; c2x = x + 1; c2y = y; c2z = z; c3x = x + 1; c3y = y; c3z = z + 1; }
    else if (face === 4) { c0x = x; c0y = y; c0z = z + 1; c1x = x + 1; c1y = y; c1z = z + 1; c2x = x + 1; c2y = y + 1; c2z = z + 1; c3x = x; c3y = y + 1; c3z = z + 1; }
    else { c0x = x + 1; c0y = y; c0z = z; c1x = x; c1y = y; c1z = z; c2x = x; c2y = y + 1; c2z = z; c3x = x + 1; c3y = y + 1; c3z = z; }
    const vBase = q * 8;
    const fBits = (face & 7) << 21;
    const bU = (blk & 0xffff) >>> 0;
    w3Verts[vBase + 0] = ((c0x & 0x7f) | ((c0y & 0x7f) << 7) | ((c0z & 0x7f) << 14) | fBits | ((ao0 & 3) << 24)) >>> 0;
    w3Verts[vBase + 1] = bU;
    w3Verts[vBase + 2] = ((c1x & 0x7f) | ((c1y & 0x7f) << 7) | ((c1z & 0x7f) << 14) | fBits | ((ao1 & 3) << 24)) >>> 0;
    w3Verts[vBase + 3] = (bU | (1 << 16)) >>> 0;
    w3Verts[vBase + 4] = ((c2x & 0x7f) | ((c2y & 0x7f) << 7) | ((c2z & 0x7f) << 14) | fBits | ((ao2 & 3) << 24)) >>> 0;
    w3Verts[vBase + 5] = (bU | (2 << 16)) >>> 0;
    w3Verts[vBase + 6] = ((c3x & 0x7f) | ((c3y & 0x7f) << 7) | ((c3z & 0x7f) << 14) | fBits | ((ao3 & 3) << 24)) >>> 0;
    w3Verts[vBase + 7] = (bU | (3 << 16)) >>> 0;
    const iBase = q * 6;
    const v0 = (q * 4) >>> 0;
    if (ao0 + ao2 > ao1 + ao3) {
      w3Indices[iBase + 0] = v0; w3Indices[iBase + 1] = v0 + 1; w3Indices[iBase + 2] = v0 + 2;
      w3Indices[iBase + 3] = v0; w3Indices[iBase + 4] = v0 + 2; w3Indices[iBase + 5] = v0 + 3;
    } else {
      w3Indices[iBase + 0] = v0 + 1; w3Indices[iBase + 1] = v0 + 2; w3Indices[iBase + 2] = v0 + 3;
      w3Indices[iBase + 3] = v0 + 1; w3Indices[iBase + 4] = v0 + 3; w3Indices[iBase + 5] = v0;
    }
  }

  function w3Compute(variant) {
    let savedIdx = -1, savedVal = 0;
    if (variant > 0) {
      const vx = (variant * 13) & 63, vz = (variant * 29) & 63, vy = 20 + (variant & 7);
      savedIdx = (vy << 12) | (vz << 6) | vx;
      savedVal = w3Voxels[savedIdx];
      w3Voxels[savedIdx] = savedVal === 0 ? 5 : 0;
    }
    let q = 0;
    for (let y = 0; y < 64; y++) {
      const yOff = y << 12;
      for (let z = 0; z < 64; z++) {
        const yzOff = yOff | (z << 6);
        for (let x = 0; x < 64; x++) {
          const blk = w3Voxels[yzOff | x];
          if (blk === 0) continue;
          if (q < W3_MAX_QUADS && (x === 63 || w3Voxels[yzOff | (x + 1)] === 0)) {
            w3EmitQuad(q++, x, y, z, 0, blk,
              3 - (w3SolidI(x + 1, y - 1, z) + w3SolidI(x + 1, y, z - 1)),
              3 - (w3SolidI(x + 1, y + 1, z) + w3SolidI(x + 1, y, z - 1)),
              3 - (w3SolidI(x + 1, y + 1, z) + w3SolidI(x + 1, y, z + 1)),
              3 - (w3SolidI(x + 1, y - 1, z) + w3SolidI(x + 1, y, z + 1)));
          }
          if (q < W3_MAX_QUADS && (x === 0 || w3Voxels[yzOff | (x - 1)] === 0)) {
            w3EmitQuad(q++, x, y, z, 1, blk,
              3 - (w3SolidI(x - 1, y - 1, z) + w3SolidI(x - 1, y, z + 1)),
              3 - (w3SolidI(x - 1, y + 1, z) + w3SolidI(x - 1, y, z + 1)),
              3 - (w3SolidI(x - 1, y + 1, z) + w3SolidI(x - 1, y, z - 1)),
              3 - (w3SolidI(x - 1, y - 1, z) + w3SolidI(x - 1, y, z - 1)));
          }
          if (q < W3_MAX_QUADS && (y === 63 || w3Voxels[((y + 1) << 12) | (z << 6) | x] === 0)) {
            w3EmitQuad(q++, x, y, z, 2, blk,
              3 - (w3SolidI(x - 1, y + 1, z) + w3SolidI(x, y + 1, z - 1)),
              3 - (w3SolidI(x - 1, y + 1, z) + w3SolidI(x, y + 1, z + 1)),
              3 - (w3SolidI(x + 1, y + 1, z) + w3SolidI(x, y + 1, z + 1)),
              3 - (w3SolidI(x + 1, y + 1, z) + w3SolidI(x, y + 1, z - 1)));
          }
          if (q < W3_MAX_QUADS && (y === 0 || w3Voxels[((y - 1) << 12) | (z << 6) | x] === 0)) {
            w3EmitQuad(q++, x, y, z, 3, blk,
              3 - (w3SolidI(x - 1, y - 1, z) + w3SolidI(x, y - 1, z + 1)),
              3 - (w3SolidI(x - 1, y - 1, z) + w3SolidI(x, y - 1, z - 1)),
              3 - (w3SolidI(x + 1, y - 1, z) + w3SolidI(x, y - 1, z - 1)),
              3 - (w3SolidI(x + 1, y - 1, z) + w3SolidI(x, y - 1, z + 1)));
          }
          if (q < W3_MAX_QUADS && (z === 63 || w3Voxels[yOff | ((z + 1) << 6) | x] === 0)) {
            w3EmitQuad(q++, x, y, z, 4, blk,
              3 - (w3SolidI(x - 1, y, z + 1) + w3SolidI(x, y - 1, z + 1)),
              3 - (w3SolidI(x + 1, y, z + 1) + w3SolidI(x, y - 1, z + 1)),
              3 - (w3SolidI(x + 1, y, z + 1) + w3SolidI(x, y + 1, z + 1)),
              3 - (w3SolidI(x - 1, y, z + 1) + w3SolidI(x, y + 1, z + 1)));
          }
          if (q < W3_MAX_QUADS && (z === 0 || w3Voxels[yOff | ((z - 1) << 6) | x] === 0)) {
            w3EmitQuad(q++, x, y, z, 5, blk,
              3 - (w3SolidI(x + 1, y, z - 1) + w3SolidI(x, y - 1, z - 1)),
              3 - (w3SolidI(x - 1, y, z - 1) + w3SolidI(x, y - 1, z - 1)),
              3 - (w3SolidI(x - 1, y, z - 1) + w3SolidI(x, y + 1, z - 1)),
              3 - (w3SolidI(x + 1, y, z - 1) + w3SolidI(x, y + 1, z - 1)));
          }
        }
      }
    }
    if (savedIdx >= 0) w3Voxels[savedIdx] = savedVal;
    w3LastQuads = q;
    return q;
  }

  function w3Pack() {
    const vertWords = w3LastQuads * 8;
    const idxWords = w3LastQuads * 6;
    slabU32.set(w3Verts.subarray(0, vertWords), 0);
    slabU32.set(w3Indices.subarray(0, idxWords), vertWords);
    return (vertWords + idxWords) * 4;
  }

  // W4 state
  const w4Px = new Float32Array(W4_PARTICLE_COUNT);
  const w4Py = new Float32Array(W4_PARTICLE_COUNT);
  const w4Pz = new Float32Array(W4_PARTICLE_COUNT);
  const w4Vx = new Float32Array(W4_PARTICLE_COUNT);
  const w4Vy = new Float32Array(W4_PARTICLE_COUNT);
  const w4Vz = new Float32Array(W4_PARTICLE_COUNT);
  const w4Age = new Float32Array(W4_PARTICLE_COUNT);
  const w4MaxLife = new Float32Array(W4_PARTICLE_COUNT);
  const w4Out = new Float32Array(W4_OUT_FLOATS);
  let w4Rng = W4_SEED;

  function w4Init(seed) {
    let rng = (seed >>> 0) === 0 ? W4_SEED : seed >>> 0;
    for (let i = 0; i < W4_PARTICLE_COUNT; i++) {
      rng = xorshift32(rng); w4Px[i] = u32ToSignedF32(rng) * 2.0;
      rng = xorshift32(rng); w4Py[i] = u32ToUnitF32(rng) * 4.0;
      rng = xorshift32(rng); w4Pz[i] = u32ToSignedF32(rng) * 2.0;
      rng = xorshift32(rng); w4Vx[i] = u32ToSignedF32(rng) * 3.0;
      rng = xorshift32(rng); w4Vy[i] = 2.0 + u32ToUnitF32(rng) * 5.0;
      rng = xorshift32(rng); w4Vz[i] = u32ToSignedF32(rng) * 3.0;
      rng = xorshift32(rng); const ml = 1.0 + u32ToUnitF32(rng) * 3.0;
      w4MaxLife[i] = ml;
      rng = xorshift32(rng); w4Age[i] = u32ToUnitF32(rng) * ml;
    }
    w4Rng = rng;
    return W4_PARTICLE_COUNT;
  }

  function w4Compute(steps) {
    const dt = Math.fround(1.0 / 60.0);
    const gravDt = Math.fround(Math.fround(-9.81) * dt);
    const drag = Math.fround(0.995);
    const bounce = Math.fround(-0.6);
    const friction = Math.fround(0.85);
    const nSteps = steps <= 0 ? 1 : steps;
    let rng = w4Rng;
    for (let s = 0; s < nSteps; s++) {
      const writeOut = s === nSteps - 1;
      for (let i = 0; i < W4_PARTICLE_COUNT; i++) {
        const a = Math.fround(w4Age[i] + dt);
        const ml = w4MaxLife[i];
        if (a >= ml) {
          rng = xorshift32(rng); const npx = u32ToSignedF32(rng) * 0.5;
          rng = xorshift32(rng); const npz = u32ToSignedF32(rng) * 0.5;
          rng = xorshift32(rng); const nvx = u32ToSignedF32(rng) * 3.0;
          rng = xorshift32(rng); const nvy = 2.0 + u32ToUnitF32(rng) * 5.0;
          rng = xorshift32(rng); const nvz = u32ToSignedF32(rng) * 3.0;
          rng = xorshift32(rng); const nml = 1.0 + u32ToUnitF32(rng) * 3.0;
          w4Px[i] = npx; w4Py[i] = 0.0; w4Pz[i] = npz;
          w4Vx[i] = nvx; w4Vy[i] = nvy; w4Vz[i] = nvz;
          w4Age[i] = 0.0; w4MaxLife[i] = nml;
          if (writeOut) {
            const o = i * 4;
            w4Out[o] = npx; w4Out[o + 1] = 0.0; w4Out[o + 2] = npz; w4Out[o + 3] = 1.0;
          }
        } else {
          let cvx = w4Vx[i] * drag;
          let cvy = (w4Vy[i] + gravDt) * drag;
          let cvz = w4Vz[i] * drag;
          const cpx = w4Px[i] + cvx * dt;
          let cpy = w4Py[i] + cvy * dt;
          const cpz = w4Pz[i] + cvz * dt;
          if (cpy < 0.0) {
            cpy = 0.0;
            cvy = cvy * bounce;
            cvx = cvx * friction;
            cvz = cvz * friction;
          }
          w4Px[i] = cpx; w4Py[i] = cpy; w4Pz[i] = cpz;
          w4Vx[i] = cvx; w4Vy[i] = cvy; w4Vz[i] = cvz;
          w4Age[i] = a;
          if (writeOut) {
            const o = i * 4;
            w4Out[o] = cpx; w4Out[o + 1] = cpy; w4Out[o + 2] = cpz; w4Out[o + 3] = 1.0 - a / ml;
          }
        }
      }
    }
    w4Rng = rng;
    return W4_OUT_FLOATS;
  }

  function w4Pack() {
    slabF32.set(w4Out, 0);
    return W4_OUT_BYTES;
  }

  return {
    id: "plain_js",
    artifactPath: __filename,
    w1Init, w1Compute, w1Pack, w1Step: (f) => { w1Compute(f); return w1Pack(); },
    w2Init, w2Compute, w2Pack, w2Step: (f) => { w2Compute(f); return w2Pack(); },
    w3Init, w3Compute, w3Pack, w3Step: (v) => { w3Compute(v); return w3Pack(); },
    w3QuadCount: () => w3LastQuads,
    w4Init, w4Compute, w4Pack, w4Step: (s) => { w4Compute(s); return w4Pack(); },
    getSlabSliceU8: (byteLen) => new Uint8Array(slabAb, 0, byteLen),
    getSlabBufferInfo: () => ({ buffer: slabAb, baseOffset: 0 }),
  };
}

// ============================================================================
// MoonBit Target Loaders (JS, WasmGC, Linear Wasm)
// ============================================================================

async function loadMoonBitBackends(buildDir) {
  const jsPath = path.join(buildDir, "js/release/build/v4_bench/v4_bench.js");
  const wasmGcPath = path.join(buildDir, "wasm-gc/release/build/v4_bench/v4_bench.wasm");
  const wasmLinPath = path.join(buildDir, "wasm/release/build/v4_bench/v4_bench.wasm");

  for (const p of [jsPath, wasmGcPath, wasmLinPath]) {
    if (!fs.existsSync(p)) {
      throw new Error(`Missing release build artifact: ${p}. Run moon build --release --target js|wasm-gc|wasm first.`);
    }
  }

  // 1. MoonBit JS
  const jsMod = await import(jsPath);
  const moonbitJs = {
    id: "moonbit_js",
    artifactPath: jsPath,
    exports: jsMod,
    w1Init: () => jsMod.v4_bench_w1_init(),
    w1Compute: (f) => jsMod.v4_bench_w1_compute(f),
    w1Pack: () => jsMod.v4_bench_w1_pack(),
    w1Step: (f) => jsMod.v4_bench_w1_step(f),
    w2Init: () => jsMod.v4_bench_w2_init(),
    w2Compute: (f) => jsMod.v4_bench_w2_compute(f),
    w2Pack: () => jsMod.v4_bench_w2_pack(),
    w2Step: (f) => jsMod.v4_bench_w2_step(f),
    w3Init: () => jsMod.v4_bench_w3_init(),
    w3Compute: (v) => jsMod.v4_bench_w3_compute(v),
    w3Pack: () => jsMod.v4_bench_w3_pack(),
    w3Step: (v) => jsMod.v4_bench_w3_step(v),
    w3QuadCount: () => jsMod.v4_bench_w3_quad_count(),
    w4Init: (seed) => jsMod.v4_bench_w4_init(seed | 0),
    w4Compute: (s) => jsMod.v4_bench_w4_compute(s),
    w4Pack: () => jsMod.v4_bench_w4_pack(),
    w4Step: (s) => jsMod.v4_bench_w4_step(s),
    getSlabSliceU8: (byteLen) => new Uint8Array(globalThis.__jenevelle_v4_bench_slab.ab, 0, byteLen),
    getSlabBufferInfo: () => ({ buffer: globalThis.__jenevelle_v4_bench_slab.ab, baseOffset: 0 }),
  };

  // Helper for WasmGC & linear Wasm (tracks buffer identity for view recreation after growth)
  async function loadWasmBackend(id, wasmPath) {
    const raw = fs.readFileSync(wasmPath);
    const mod = await WebAssembly.compile(raw);
    const inst = await WebAssembly.instantiate(mod, {});
    const exp = inst.exports;
    let cachedBuf = null;
    let cachedU8 = null;
    const getView = () => {
      const buf = exp.memory.buffer;
      if (buf !== cachedBuf) {
        cachedBuf = buf;
        cachedU8 = new Uint8Array(buf);
      }
      return cachedU8;
    };
    return {
      id,
      artifactPath: wasmPath,
      exports: exp,
      w1Init: () => exp.v4_bench_w1_init(),
      w1Compute: (f) => exp.v4_bench_w1_compute(f),
      w1Pack: () => exp.v4_bench_w1_pack(),
      w1Step: (f) => exp.v4_bench_w1_step(f),
      w2Init: () => exp.v4_bench_w2_init(),
      w2Compute: (f) => exp.v4_bench_w2_compute(f),
      w2Pack: () => exp.v4_bench_w2_pack(),
      w2Step: (f) => exp.v4_bench_w2_step(f),
      w3Init: () => exp.v4_bench_w3_init(),
      w3Compute: (v) => exp.v4_bench_w3_compute(v),
      w3Pack: () => exp.v4_bench_w3_pack(),
      w3Step: (v) => exp.v4_bench_w3_step(v),
      w3QuadCount: () => exp.v4_bench_w3_quad_count(),
      w4Init: (seed) => exp.v4_bench_w4_init(seed | 0),
      w4Compute: (s) => exp.v4_bench_w4_compute(s),
      w4Pack: () => exp.v4_bench_w4_pack(),
      w4Step: (s) => exp.v4_bench_w4_step(s),
      getSlabSliceU8: (byteLen) => {
        const base = exp.v4_bench_slab_base();
        return getView().subarray(base, base + byteLen);
      },
      getSlabBufferInfo: () => ({ buffer: exp.memory.buffer, baseOffset: exp.v4_bench_slab_base() }),
    };
  }

  const moonbitWasmGc = await loadWasmBackend("moonbit_wasm_gc", wasmGcPath);
  const moonbitWasm = await loadWasmBackend("moonbit_wasm", wasmLinPath);
  return {
    plain_js: createPlainJsBackend(),
    moonbit_js: moonbitJs,
    moonbit_wasm_gc: moonbitWasmGc,
    moonbit_wasm: moonbitWasm,
  };
}

// ============================================================================
// Canonical Output Comparator (SWB4-061)
// ============================================================================

function compareCanonicalBuffers(refU8, candU8, spec) {
  const refHash = sha256Buf(refU8);
  const candHash = sha256Buf(candU8);
  const exactHashMatch = refHash === candHash;

  if (refU8.byteLength !== candU8.byteLength) {
    return {
      equivalent: false,
      exact_hash_match: false,
      ref_sha256: refHash,
      cand_sha256: candHash,
      ref_bytes: refU8.byteLength,
      cand_bytes: candU8.byteLength,
      tolerance_kind: spec.kind,
      abs_tol: spec.abs_tol,
      non_finite_count: 0,
      mismatch_count: 1,
      max_abs_err: Infinity,
      max_ulp: -1,
      first_mismatch_idx: 0,
      reason: "byte_length_mismatch",
    };
  }

  if (spec.kind === "u32_exact") {
    const n = refU8.byteLength >>> 2;
    const rView = new DataView(refU8.buffer, refU8.byteOffset, refU8.byteLength);
    const cView = new DataView(candU8.buffer, candU8.byteOffset, candU8.byteLength);
    let mismatches = 0;
    let firstIdx = -1;
    for (let i = 0; i < n; i++) {
      if (rView.getUint32(i * 4, true) !== cView.getUint32(i * 4, true)) {
        mismatches++;
        if (firstIdx < 0) firstIdx = i;
      }
    }
    return {
      equivalent: mismatches === 0 && exactHashMatch,
      exact_hash_match: exactHashMatch,
      ref_sha256: refHash,
      cand_sha256: candHash,
      ref_bytes: refU8.byteLength,
      cand_bytes: candU8.byteLength,
      tolerance_kind: spec.kind,
      abs_tol: 0,
      non_finite_count: 0,
      mismatch_count: mismatches,
      max_abs_err: mismatches > 0 ? 1 : 0,
      max_ulp: mismatches > 0 ? 1 : 0,
      first_mismatch_idx: firstIdx,
      reason: mismatches === 0 ? "exact_match" : "u32_mismatch",
    };
  }

  const n = refU8.byteLength >>> 2;
  const rView = new DataView(refU8.buffer, refU8.byteOffset, refU8.byteLength);
  const cView = new DataView(candU8.buffer, candU8.byteOffset, candU8.byteLength);
  let nonFinite = 0;
  let mismatches = 0;
  let maxAbsErr = 0;
  let maxUlp = 0;
  let firstIdx = -1;
  for (let i = 0; i < n; i++) {
    const rv = rView.getFloat32(i * 4, true);
    const cv = cView.getFloat32(i * 4, true);
    if (!Number.isFinite(rv) || !Number.isFinite(cv)) {
      nonFinite++;
      mismatches++;
      if (firstIdx < 0) firstIdx = i;
    } else {
      const diff = Math.abs(rv - cv);
      if (diff > maxAbsErr) maxAbsErr = diff;
      const ri = rView.getInt32(i * 4, true);
      const ci = cView.getInt32(i * 4, true);
      const ro = ri < 0 ? 0x80000000 - ri : ri;
      const co = ci < 0 ? 0x80000000 - ci : ci;
      const ulp = Math.abs(ro - co);
      if (ulp > maxUlp) maxUlp = ulp;
      if (diff > spec.abs_tol) {
        mismatches++;
        if (firstIdx < 0) firstIdx = i;
      }
    }
  }
  const equivalent = nonFinite === 0 && mismatches === 0;
  return {
    equivalent,
    exact_hash_match: exactHashMatch,
    ref_sha256: refHash,
    cand_sha256: candHash,
    ref_bytes: refU8.byteLength,
    cand_bytes: candU8.byteLength,
    tolerance_kind: spec.kind,
    abs_tol: spec.abs_tol,
    non_finite_count: nonFinite,
    mismatch_count: mismatches,
    max_abs_err: Number(maxAbsErr.toExponential(4)),
    max_ulp: maxUlp,
    first_mismatch_idx: firstIdx,
    reason: equivalent ? (exactHashMatch ? "exact_hash_match" : "within_f32_tolerance") : nonFinite > 0 ? "non_finite_value" : "f32_tolerance_exceeded",
  };
}

// ============================================================================
// Instrumented GPU Staging Queue Simulator (SWB4-063)
// ============================================================================

class InstrumentedGpuQueue {
  constructor(capacityBytes = 4194304) {
    this.vram = new Uint8Array(capacityBytes);
    this.resetFrame();
  }
  resetFrame() {
    this.writeBufferCalls = 0;
    this.bytesUploaded = 0;
    this.destinations = new Set();
  }
  writeBuffer(dstName, dstOffset, srcU8, srcOffset, byteLen) {
    this.writeBufferCalls++;
    this.bytesUploaded += byteLen;
    this.destinations.add(dstName);
    this.vram.set(srcU8.subarray(srcOffset, srcOffset + byteLen), dstOffset);
  }
}

function submitUnbatchedVariant(queue, backend, workloadId, fullView, baseOffset, packedBytes) {
  queue.resetFrame();
  if (workloadId === "w1_hierarchy_10k") {
    // Unbatched: 1,000 per-group (10-node) matrix upload calls with temporary Uint8Array slice copy
    const chunkBytes = 640;
    for (let off = 0; off < packedBytes; off += chunkBytes) {
      const len = Math.min(chunkBytes, packedBytes - off);
      const tmp = fullView.slice(baseOffset + off, baseOffset + off + len);
      queue.writeBuffer("world_mat4_buf", off, tmp, 0, len);
    }
  } else if (workloadId === "w2_skinning_100rigs") {
    // Unbatched: 100 per-rig writeBuffer calls with temporary copies
    const rigBytes = 4096;
    for (let off = 0; off < packedBytes; off += rigBytes) {
      const len = Math.min(rigBytes, packedBytes - off);
      const tmp = fullView.slice(baseOffset + off, baseOffset + off + len);
      queue.writeBuffer("skin_palette_buf", off, tmp, 0, len);
    }
  } else if (workloadId === "w3_voxel_mesh_64") {
    // Unbatched: split vertex+index into 64 sub-slab copies + calls
    const quadCount = backend.w3QuadCount();
    const vertBytes = quadCount * 32;
    const idxBytes = quadCount * 24;
    const stride = Math.max(4096, Math.ceil(vertBytes / 32));
    for (let off = 0; off < vertBytes; off += stride) {
      const len = Math.min(stride, vertBytes - off);
      const tmp = fullView.slice(baseOffset + off, baseOffset + off + len);
      queue.writeBuffer("voxel_vertex_buf", off, tmp, 0, len);
    }
    const iStride = Math.max(4096, Math.ceil(idxBytes / 32));
    for (let off = 0; off < idxBytes; off += iStride) {
      const len = Math.min(iStride, idxBytes - off);
      const tmp = fullView.slice(baseOffset + vertBytes + off, baseOffset + vertBytes + off + len);
      queue.writeBuffer("voxel_index_buf", off, tmp, 0, len);
    }
  } else {
    // W4 unbatched: 100 per-1k-particle writeBuffer calls with temporary copies
    const chunkBytes = 16000;
    for (let off = 0; off < packedBytes; off += chunkBytes) {
      const len = Math.min(chunkBytes, packedBytes - off);
      const tmp = fullView.slice(baseOffset + off, baseOffset + off + len);
      queue.writeBuffer("particle_buf", off, tmp, 0, len);
    }
  }
  return {
    calls: queue.writeBufferCalls,
    bytes: queue.bytesUploaded,
    destinations: Array.from(queue.destinations).sort(),
  };
}

function submitBatchedEnvelope(queue, backend, workloadId, fullView, baseOffset, packedBytes) {
  queue.resetFrame();
  if (workloadId === "w3_voxel_mesh_64") {
    const quadCount = backend.w3QuadCount();
    const vertBytes = quadCount * 32;
    const idxBytes = quadCount * 24;
    queue.writeBuffer("voxel_vertex_buf", 0, fullView, baseOffset, vertBytes);
    queue.writeBuffer("voxel_index_buf", vertBytes, fullView, baseOffset + vertBytes, idxBytes);
  } else {
    const dstName =
      workloadId === "w1_hierarchy_10k" ? "world_mat4_buf" :
      workloadId === "w2_skinning_100rigs" ? "skin_palette_buf" : "particle_buf";
    queue.writeBuffer(dstName, 0, fullView, baseOffset, packedBytes);
  }
  return {
    calls: queue.writeBufferCalls,
    bytes: queue.bytesUploaded,
    destinations: Array.from(queue.destinations).sort(),
  };
}

// ============================================================================
// Full Phase 0 Workload Matrix Runner (SWB4-061, SWB4-063, SWB4-066)
// Scope: cpu_staging_and_pack_harness (true paired per-sample wall-clock timings;
// browser live GPU queue & full-frame telemetry is referenced separately from
// N10 target/visual-qa/cdp-trace.json).
// ============================================================================

function runSingleWorkloadTarget(backend, workloadId, warmup, samples) {
  const queue = new InstrumentedGpuQueue(4194304);
  let packedBytes = 0;
  const computeSamples = [];
  const packSamples = [];
  const computePackSamples = [];
  const batchedUploadSamples = [];
  const pairedBatchedTotalSamples = [];

  const runCompute = () => {
    if (workloadId === "w1_hierarchy_10k") backend.w1Compute(W1_CANONICAL_FRAME);
    else if (workloadId === "w2_skinning_100rigs") backend.w2Compute(W2_CANONICAL_FRAME);
    else if (workloadId === "w3_voxel_mesh_64") backend.w3Compute(W3_CANONICAL_VARIANT);
    else backend.w4Compute(1);
  };
  const runPack = () => {
    if (workloadId === "w1_hierarchy_10k") return backend.w1Pack();
    if (workloadId === "w2_skinning_100rigs") return backend.w2Pack();
    if (workloadId === "w3_voxel_mesh_64") return backend.w3Pack();
    return backend.w4Pack();
  };

  if (workloadId === "w1_hierarchy_10k") backend.w1Init();
  else if (workloadId === "w2_skinning_100rigs") backend.w2Init();
  else if (workloadId === "w3_voxel_mesh_64") backend.w3Init();
  else backend.w4Init(W4_SEED);

  // Warmup paired compute + pack + batched mock staging copy
  for (let i = 0; i < warmup; i++) {
    runCompute();
    packedBytes = runPack();
    const { buffer, baseOffset } = backend.getSlabBufferInfo();
    submitBatchedEnvelope(queue, backend, workloadId, new Uint8Array(buffer), baseOffset, packedBytes);
  }

  // Paired per-sample wall-clock measurement (batched envelope variant)
  let batchedMeta = { calls: 0, bytes: 0, destinations: [] };
  const batchedHeapBefore = process.memoryUsage().heapUsed;
  for (let i = 0; i < samples; i++) {
    const t0 = performance.now();
    runCompute();
    const t1 = performance.now();
    packedBytes = runPack();
    const t2 = performance.now();
    const { buffer, baseOffset } = backend.getSlabBufferInfo();
    batchedMeta = submitBatchedEnvelope(queue, backend, workloadId, new Uint8Array(buffer), baseOffset, packedBytes);
    const t3 = performance.now();
    computeSamples.push(t1 - t0);
    packSamples.push(t2 - t1);
    computePackSamples.push(t2 - t0);
    batchedUploadSamples.push(t3 - t2);
    pairedBatchedTotalSamples.push(t3 - t0);
  }
  const batchedHeapDelta = Math.max(0, process.memoryUsage().heapUsed - batchedHeapBefore);

  // Paired per-sample wall-clock measurement (original unbatched variant)
  const unbatchedSamplesCount = Math.min(samples, 15);
  const origUploadSamples = [];
  const origPairedTotalSamples = [];
  let origMeta = { calls: 0, bytes: 0, destinations: [] };
  const origHeapBefore = process.memoryUsage().heapUsed;
  for (let i = 0; i < unbatchedSamplesCount; i++) {
    const t0 = performance.now();
    runCompute();
    packedBytes = runPack();
    const t2 = performance.now();
    const { buffer, baseOffset } = backend.getSlabBufferInfo();
    origMeta = submitUnbatchedVariant(queue, backend, workloadId, new Uint8Array(buffer), baseOffset, packedBytes);
    const t3 = performance.now();
    origUploadSamples.push(t3 - t2);
    origPairedTotalSamples.push(t3 - t0);
  }
  const origHeapDelta = Math.max(0, process.memoryUsage().heapUsed - origHeapBefore);

  // Canonical equivalence snapshot (for W4, reset from pinned seed + W4_CANONICAL_STEPS)
  if (workloadId === "w1_hierarchy_10k") packedBytes = backend.w1Step(W1_CANONICAL_FRAME);
  else if (workloadId === "w2_skinning_100rigs") packedBytes = backend.w2Step(W2_CANONICAL_FRAME);
  else if (workloadId === "w3_voxel_mesh_64") packedBytes = backend.w3Step(W3_CANONICAL_VARIANT);
  else {
    backend.w4Init(W4_SEED);
    packedBytes = backend.w4Step(W4_CANONICAL_STEPS);
  }
  const canonicalCopy = new Uint8Array(backend.getSlabSliceU8(packedBytes));

  // Measure per-frame steady-state JS heap delta across 10 fused steps (warmed)
  const heapBefore = process.memoryUsage().heapUsed;
  for (let i = 0; i < 10; i++) {
    if (workloadId === "w1_hierarchy_10k") backend.w1Step(W1_CANONICAL_FRAME);
    else if (workloadId === "w2_skinning_100rigs") backend.w2Step(W2_CANONICAL_FRAME);
    else if (workloadId === "w3_voxel_mesh_64") backend.w3Step(W3_CANONICAL_VARIANT);
    else backend.w4Step(1);
  }
  const heapDeltaPerFrame = Math.max(0, Math.round((process.memoryUsage().heapUsed - heapBefore) / 10));

  const staging = {
    scope: "cpu_staging_and_pack_harness",
    timing_method: "paired_per_sample_wall_clock",
    live_gpu_queue_measured: false,
    original_unbatched: {
      host_boundary_crossings: origMeta.calls,
      write_buffer_calls: origMeta.calls,
      bytes_transferred: origMeta.bytes,
      upload_ms: computeStats(origUploadSamples),
      paired_cpu_staging_frame_ms: computeStats(origPairedTotalSamples),
      js_heap_alloc_bytes_sample_delta: origHeapDelta,
    },
    batched_envelope: {
      host_boundary_crossings: 1,
      write_buffer_calls: batchedMeta.calls,
      destinations: batchedMeta.destinations,
      bytes_transferred: batchedMeta.bytes,
      upload_ms: computeStats(batchedUploadSamples),
      paired_cpu_staging_frame_ms: computeStats(pairedBatchedTotalSamples),
      js_heap_alloc_bytes_sample_delta: batchedHeapDelta,
    },
  };

  return {
    backend: backend.id,
    workload_id: workloadId,
    measurement_scope: "cpu_staging_and_pack_harness",
    timing_method: "paired_per_sample_wall_clock",
    live_gpu_queue_measured: false,
    supported: true,
    warmup_samples: warmup,
    measured_samples: samples,
    packed_bytes: packedBytes,
    extra: workloadId === "w3_voxel_mesh_64" ? { quad_count: backend.w3QuadCount() } : {},
    output_sha256: sha256Buf(canonicalCopy),
    output_fnv1a: fnv1a32(canonicalCopy),
    compute_ms: computeStats(computeSamples),
    pack_ms: computeStats(packSamples),
    compute_pack_ms: computeStats(computePackSamples),
    upload_ms: { scope: "cpu_staging_mock_queue_only", ...computeStats(batchedUploadSamples) },
    cpu_staging_frame_ms: computeStats(pairedBatchedTotalSamples),
    cpu_staging_unbatched_frame_ms: computeStats(origPairedTotalSamples),
    host_boundary_crossings: staging.batched_envelope.host_boundary_crossings,
    write_buffer_calls: staging.batched_envelope.write_buffer_calls,
    bytes_transferred: staging.batched_envelope.bytes_transferred,
    js_heap_alloc_bytes_per_frame: heapDeltaPerFrame,
    staging_variants: staging,
    canonical_bytes: canonicalCopy,
  };
}

// ============================================================================
// Matrix Eligibility Analyzer & Backend Selector (SWB4-061, SWB4-062)
// ============================================================================

function getCandidatePairedFrameP50(rec) {
  const v = rec?.cpu_staging_frame_ms?.p50 ?? rec?.full_frame_ms?.p50;
  return typeof v === "number" && Number.isFinite(v) && v > 0 ? v : null;
}

export function analyzeWorkloadMatrix(workloadEntry, expectedFixtureDigest) {
  const exclusions = [];
  const missingTargets = REQUIRED_TARGETS.filter(
    (t) => !workloadEntry.targets || !workloadEntry.targets[t]
  );
  if (missingTargets.length > 0) {
    exclusions.push({
      scope: "workload",
      reason: `missing_required_targets:${missingTargets.join(",")}`,
    });
  }
  if (workloadEntry.fixture_digest !== expectedFixtureDigest) {
    exclusions.push({
      scope: "workload",
      reason: `fixture_digest_mismatch:${workloadEntry.fixture_digest}!=${expectedFixtureDigest}`,
    });
  }
  const eligibleCandidates = [];
  for (const t of REQUIRED_TARGETS) {
    const rec = workloadEntry.targets?.[t];
    if (!rec) continue;
    const reasons = [];
    if (!rec.supported) reasons.push("unsupported_target");
    if (!rec.equivalence || rec.equivalence.equivalent !== true) {
      reasons.push(`equivalence_failed:${rec.equivalence?.reason || "missing_comparator"}`);
    }
    if (!rec.compute_ms || typeof rec.compute_ms.p50 !== "number" || !Number.isFinite(rec.compute_ms.p50)) {
      reasons.push("missing_compute_ms");
    }
    if (!rec.pack_ms || typeof rec.pack_ms.p50 !== "number" || !Number.isFinite(rec.pack_ms.p50)) {
      reasons.push("missing_pack_ms");
    }
    if (!rec.upload_ms || typeof rec.upload_ms.p50 !== "number" || !Number.isFinite(rec.upload_ms.p50)) {
      reasons.push("missing_upload_ms");
    }
    if (getCandidatePairedFrameP50(rec) === null) {
      reasons.push("missing_cpu_staging_frame_ms");
    }
    if (typeof rec.bytes_transferred !== "number" || rec.bytes_transferred <= 0) {
      reasons.push("missing_bytes_transferred");
    }
    if (reasons.length > 0) {
      exclusions.push({ scope: "target", target: t, reasons });
    } else if (missingTargets.length === 0 && workloadEntry.fixture_digest === expectedFixtureDigest) {
      eligibleCandidates.push(rec);
    }
  }
  return {
    matrix_complete: missingTargets.length === 0 && workloadEntry.fixture_digest === expectedFixtureDigest,
    eligible_targets: eligibleCandidates.map((c) => c.backend),
    exclusions,
    eligible_records: eligibleCandidates,
  };
}

export function selectHotKernelBackend(workloadId, workloadEntry, expectedFixtureDigest, stagingDecision) {
  const analysis = analyzeWorkloadMatrix(workloadEntry, expectedFixtureDigest);
  const baseline = analysis.eligible_records.find((r) => r.backend === "plain_js") || null;

  if (!analysis.matrix_complete || analysis.eligible_records.length === 0 || !baseline) {
    return {
      workload_id: workloadId,
      measurement_scope: "cpu_staging_and_pack_harness",
      selected_backend: "plain_js",
      fallback_to_baseline: true,
      eligible: false,
      selection_rule: "baseline_fallback_insufficient_eligible_evidence",
      reason: "insufficient_eligible_evidence_fallback_to_baseline",
      exclusions: analysis.exclusions,
      comparable_cpu_p50_ms: null,
      comparable_cpu_staging_frame_p50_ms: null,
      speedup_vs_plain_js: 1.0,
    };
  }

  const sortedAll = [...analysis.eligible_records].sort(
    (a, b) => getCandidatePairedFrameP50(a) - getCandidatePairedFrameP50(b)
  );
  const moonbitEligible = sortedAll.filter((r) => r.backend !== "plain_js");
  const baselineP50 = getCandidatePairedFrameP50(baseline);
  const bestMbt = moonbitEligible[0] || null;
  const bestMbtP50 = bestMbt ? getCandidatePairedFrameP50(bestMbt) : null;
  const bestMbtSpeedup = bestMbtP50 !== null
    ? Number((baselineP50 / Math.max(0.0001, bestMbtP50)).toFixed(3))
    : null;

  // Strict R1-H05 policy: select an eligible MoonBit target ONLY when it is strictly
  // faster than the plain_js baseline (bestMbtP50 < baselineP50, speedup > 1.0).
  // Otherwise strictly fall back to plain_js with fallback_to_baseline = true.
  let chosen;
  let fallbackToBaseline;
  let selectionRule;
  let rejectedMoonbit = null;

  if (bestMbt !== null && bestMbtP50 !== null && bestMbtP50 < baselineP50) {
    chosen = bestMbt;
    fallbackToBaseline = false;
    selectionRule = "fastest_eligible_moonbit_strictly_faster_than_plain_js_baseline";
  } else {
    chosen = baseline;
    fallbackToBaseline = true;
    selectionRule = "baseline_fallback_no_eligible_moonbit_faster_than_plain_js";
    if (bestMbt !== null) {
      rejectedMoonbit = {
        backend: bestMbt.backend,
        cpu_staging_frame_p50_ms: bestMbtP50,
        speedup_vs_plain_js: bestMbtSpeedup,
        reason: "slower_than_or_equal_to_plain_js_baseline",
      };
    }
  }

  const chosenP50 = getCandidatePairedFrameP50(chosen);
  const chosenSpeedup = fallbackToBaseline
    ? 1.0
    : Number((baselineP50 / Math.max(0.0001, chosenP50)).toFixed(3));

  return {
    workload_id: workloadId,
    measurement_scope: "cpu_staging_and_pack_harness",
    selected_backend: chosen.backend,
    fastest_overall_backend: sortedAll[0].backend,
    fastest_moonbit_backend: bestMbt?.backend || null,
    fallback_to_baseline: fallbackToBaseline,
    eligible: true,
    selection_rule: selectionRule,
    byte_producer:
      chosen.backend === "moonbit_wasm_gc" ? stagingDecision.wasm_gc_byte_producer :
      chosen.backend === "moonbit_wasm" ? "linear_wasm_exported_memory_slab" :
      "js_typed_array_preallocated_slab",
    transport_default: stagingDecision.default_transport,
    transport_isolated_opt_in: stagingDecision.isolated_opt_in_transport,
    comparable_cpu_p50_ms: chosen.compute_ms.p50,
    comparable_pack_p50_ms: chosen.pack_ms.p50,
    comparable_upload_p50_ms: chosen.upload_ms.p50,
    comparable_cpu_staging_frame_p50_ms: chosenP50,
    baseline_plain_js_cpu_staging_frame_p50_ms: baselineP50,
    speedup_vs_plain_js: chosenSpeedup,
    best_rejected_moonbit: rejectedMoonbit,
    exclusions: analysis.exclusions,
  };
}

// ============================================================================
// GPU Staging Receipt Validator (SWB4-063)
// ============================================================================

export function validateGpuStagingReceipt(workloadId, rec) {
  const errors = [];
  if (!rec || !rec.staging_variants) {
    return { ok: false, errors: [`${workloadId}: missing staging_variants`] };
  }
  if (rec.measurement_scope !== "cpu_staging_and_pack_harness") {
    errors.push(`${workloadId}: missing cpu_staging_and_pack_harness scope label`);
  }
  if (rec.timing_method !== "paired_per_sample_wall_clock") {
    errors.push(`${workloadId}: timing_method must be paired_per_sample_wall_clock`);
  }
  const orig = rec.staging_variants.original_unbatched;
  const batch = rec.staging_variants.batched_envelope;
  if (!orig || !batch) {
    return { ok: false, errors: [`${workloadId}: missing original_unbatched or batched_envelope`] };
  }
  for (const [label, v] of [["original_unbatched", orig], ["batched_envelope", batch]]) {
    if (typeof v.write_buffer_calls !== "number" || v.write_buffer_calls <= 0) {
      errors.push(`${workloadId}.${label}: missing or zero write_buffer_calls`);
    }
    if (typeof v.bytes_transferred !== "number" || v.bytes_transferred <= 0) {
      errors.push(`${workloadId}.${label}: missing or zero bytes_transferred`);
    }
    if (!v.upload_ms || typeof v.upload_ms.p50 !== "number" || !Number.isFinite(v.upload_ms.p50)) {
      errors.push(`${workloadId}.${label}: missing upload_ms.p50`);
    }
    if (!v.paired_cpu_staging_frame_ms || typeof v.paired_cpu_staging_frame_ms.p50 !== "number") {
      errors.push(`${workloadId}.${label}: missing paired_cpu_staging_frame_ms.p50`);
    }
    if (typeof v.js_heap_alloc_bytes_sample_delta !== "number") {
      errors.push(`${workloadId}.${label}: missing js_heap_alloc_bytes_sample_delta`);
    }
  }
  if (!rec.pack_ms || typeof rec.pack_ms.p50 !== "number") {
    errors.push(`${workloadId}: missing CPU pack_ms`);
  }
  if (!rec.cpu_staging_frame_ms || typeof rec.cpu_staging_frame_ms.p50 !== "number") {
    errors.push(`${workloadId}: missing paired cpu_staging_frame_ms`);
  }
  if (orig.bytes_transferred !== batch.bytes_transferred) {
    errors.push(`${workloadId}: unbatched vs batched bytes_transferred mismatch (${orig.bytes_transferred} vs ${batch.bytes_transferred})`);
  }
  if (batch.host_boundary_crossings !== 1) {
    errors.push(`${workloadId}: batched envelope must use 1 host boundary crossing (got ${batch.host_boundary_crossings})`);
  }
  if (workloadId === "w3_voxel_mesh_64") {
    const dests = batch.destinations || [];
    if (!dests.includes("voxel_vertex_buf") || !dests.includes("voxel_index_buf")) {
      errors.push(`${workloadId}: omitted upload path in batched destinations (${JSON.stringify(dests)})`);
    }
  }
  return { ok: errors.length === 0, errors };
}

// ============================================================================
// SWB4-067 Staging Feasibility Probe (Empirical Live Measurement)
// ============================================================================

function runStagingFeasibilityProbe(backends) {
  const probeWordCount = 64;
  const probeByteLen = probeWordCount * 4;
  // Expected canonical pattern bytes
  const expectedU8 = new Uint8Array(probeByteLen);
  const expectedDv = new DataView(expectedU8.buffer);
  for (let i = 0; i < probeWordCount; i++) {
    const w = (0xa5000000 | (Math.imul(i, 2654435761) & 0x00ffffff)) >>> 0;
    expectedDv.setUint32(i * 4, w, true);
  }
  const expectedFnv = fnv1a32(expectedU8);
  const expectedSha = sha256Buf(expectedU8);

  // Path 1 (Negative Control): WasmGC opaque GC FixedArray[Byte] used as direct typed byte view
  const gcExp = backends.moonbit_wasm_gc.exports;
  const opaqueVal = gcExp.v4_bench_probe_opaque_gc_array();
  let opaqueViewOk = false;
  let opaqueExtractedSha = null;
  let opaqueError = null;
  const opaqueIsView = ArrayBuffer.isView(opaqueVal);
  const opaqueIsArrayBuffer = opaqueVal instanceof ArrayBuffer;
  try {
    if (opaqueIsView) {
      const u8 = new Uint8Array(opaqueVal.buffer, opaqueVal.byteOffset, opaqueVal.byteLength);
      opaqueExtractedSha = sha256Buf(u8);
      opaqueViewOk = opaqueExtractedSha === expectedSha;
    } else if (opaqueIsArrayBuffer) {
      const u8 = new Uint8Array(opaqueVal);
      opaqueExtractedSha = sha256Buf(u8);
      opaqueViewOk = opaqueExtractedSha === expectedSha;
    } else {
      // Attempt direct Uint8Array(opaqueVal) wrapping as an adversarial caller might try
      const attempt = new Uint8Array(opaqueVal);
      opaqueExtractedSha = sha256Buf(attempt);
      opaqueViewOk = attempt.byteLength === probeByteLen && opaqueExtractedSha === expectedSha;
      if (!opaqueViewOk) {
        opaqueError = `Opaque WasmGC array ref yielded byteLength=${attempt.byteLength} (expected ${probeByteLen}), checksum mismatch`;
      }
    }
  } catch (err) {
    opaqueError = String(err && err.message ? err.message : err);
    opaqueViewOk = false;
  }

  const pathOpaqueGcArray = {
    path_id: "wasm_gc_opaque_gc_array_direct_view",
    role: "negative_control",
    typeof_returned: typeof opaqueVal,
    is_typed_array_view: opaqueIsView,
    is_array_buffer: opaqueIsArrayBuffer,
    direct_byte_view_usable: opaqueViewOk,
    extracted_sha256: opaqueExtractedSha,
    expected_sha256: expectedSha,
    excluded: !opaqueViewOk,
    verdict: !opaqueViewOk ? "passed" : "failed",
    reason: opaqueError || "Opaque WasmGC array is not a host-visible linear typed byte view",
  };

  // Path 2: WasmGC exported linear memory staging slab (inline WAT memory.grow + f32/i32.store)
  const gcFnv = gcExp.v4_bench_probe_staging_pattern(probeWordCount) >>> 0;
  const gcBase = gcExp.v4_bench_slab_base();
  const gcHasMemory = gcExp.memory instanceof WebAssembly.Memory;
  const gcBufBefore = gcHasMemory ? gcExp.memory.buffer : null;
  const gcSlice = gcHasMemory ? new Uint8Array(gcBufBefore, gcBase, probeByteLen) : new Uint8Array(0);
  const gcHostFnv = fnv1a32(gcSlice);
  const gcHostSha = sha256Buf(gcSlice);
  // Test view recreation after memory growth (reserve 6 MiB > default 4 MiB)
  const prevByteLen = gcBufBefore ? gcBufBefore.byteLength : 0;
  const growBase = gcExp.v4_bench_slab_reserve(6291456);
  const gcBufAfter = gcHasMemory ? gcExp.memory.buffer : null;
  const grew = gcBufAfter !== null && gcBufAfter.byteLength > prevByteLen;
  const detachedOld = gcBufBefore !== null && gcBufBefore.byteLength === 0;
  const gcSliceAfter = gcHasMemory ? new Uint8Array(gcBufAfter, growBase, probeByteLen) : new Uint8Array(0);
  const gcAfterSha = sha256Buf(gcSliceAfter);
  const gcUsable =
    gcHasMemory &&
    gcFnv === expectedFnv &&
    gcHostFnv === expectedFnv &&
    gcHostSha === expectedSha &&
    gcAfterSha === expectedSha;

  const pathWasmGcLinearSlab = {
    path_id: "wasm_gc_exported_linear_memory_slab",
    role: "primary_candidate",
    has_exported_memory: gcHasMemory,
    slab_base_offset: gcBase,
    in_module_fnv1a: gcFnv,
    host_view_fnv1a: gcHostFnv,
    host_view_sha256: gcHostSha,
    expected_sha256: expectedSha,
    growth_probe: {
      prev_memory_bytes: prevByteLen,
      after_memory_bytes: gcBufAfter ? gcBufAfter.byteLength : 0,
      memory_grew: grew,
      old_buffer_detached_on_grow: detachedOld,
      recreated_view_checksum_intact: gcAfterSha === expectedSha,
    },
    direct_byte_view_usable: gcUsable,
    verdict: gcUsable ? "passed" : "failed",
  };

  // Path 3: Linear Wasm (--target wasm) exported memory staging slab
  const linExp = backends.moonbit_wasm.exports;
  const linFnv = linExp.v4_bench_probe_staging_pattern(probeWordCount) >>> 0;
  const linBase = linExp.v4_bench_slab_base();
  const linHasMemory = linExp.memory instanceof WebAssembly.Memory;
  const linSlice = linHasMemory ? new Uint8Array(linExp.memory.buffer, linBase, probeByteLen) : new Uint8Array(0);
  const linHostFnv = fnv1a32(linSlice);
  const linHostSha = sha256Buf(linSlice);
  const linUsable = linHasMemory && linFnv === expectedFnv && linHostFnv === expectedFnv && linHostSha === expectedSha;

  const pathLinearWasmSlab = {
    path_id: "linear_wasm_exported_memory_slab",
    role: "fallback_candidate",
    has_exported_memory: linHasMemory,
    slab_base_offset: linBase,
    heap_start_address: 8388608,
    in_module_fnv1a: linFnv,
    host_view_fnv1a: linHostFnv,
    host_view_sha256: linHostSha,
    expected_sha256: expectedSha,
    direct_byte_view_usable: linUsable,
    verdict: linUsable ? "passed" : "failed",
  };

  // Path 4: JS ArrayBuffer transfer-backed packet (with structuredClone transfer detachment check)
  const jsExp = backends.moonbit_js.exports;
  const jsFnv = jsExp.v4_bench_probe_staging_pattern(probeWordCount) >>> 0;
  const jsSlice = backends.moonbit_js.getSlabSliceU8(probeByteLen);
  const jsHostSha = sha256Buf(jsSlice);
  const packetBuf = jsSlice.slice().buffer;
  const transferredBuf = structuredClone(packetBuf, { transfer: [packetBuf] });
  const senderDetached = packetBuf.byteLength === 0;
  const transferredSha = sha256Buf(new Uint8Array(transferredBuf));
  const jsTransferUsable = jsFnv === expectedFnv && jsHostSha === expectedSha && senderDetached && transferredSha === expectedSha;

  const pathJsTransfer = {
    path_id: "js_typed_array_transfer_backed",
    role: "universal_transport_fallback",
    in_module_fnv1a: jsFnv,
    host_view_sha256: jsHostSha,
    transfer_sender_detached: senderDetached,
    transferred_packet_sha256: transferredSha,
    expected_sha256: expectedSha,
    usable: jsTransferUsable,
    verdict: jsTransferUsable ? "passed" : "failed",
  };

  // Path 5: SharedArrayBuffer COOP/COEP isolation guard
  function evaluateTransportPolicy(profile) {
    const hasCoop = profile.coop === "same-origin";
    const hasCoep = profile.coep === "require-corp" || profile.coep === "credentialless";
    const isolated = Boolean(profile.crossOriginIsolated) && hasCoop && hasCoep;
    const sabAvailable = typeof SharedArrayBuffer === "function";
    if (isolated && sabAvailable) {
      return { selected_transport: "shared", shared_permitted: true, reason: "cross_origin_isolated_coop_coep_verified" };
    }
    return {
      selected_transport: "transfer-backed",
      shared_permitted: false,
      reason: !isolated ? "missing_cross_origin_isolation_coop_coep" : "sab_unavailable",
    };
  }

  const defaultProfilePolicy = evaluateTransportPolicy({
    crossOriginIsolated: Boolean(globalThis.crossOriginIsolated),
    coop: null,
    coep: null,
  });
  const isolatedProfilePolicy = evaluateTransportPolicy({
    crossOriginIsolated: true,
    coop: "same-origin",
    coep: "require-corp",
  });
  let sabAtomicsVerified = false;
  if (typeof SharedArrayBuffer === "function" && typeof Atomics === "object") {
    const sab = new SharedArrayBuffer(probeByteLen + 4);
    const dataView = new Uint8Array(sab, 4, probeByteLen);
    const fence = new Int32Array(sab, 0, 1);
    dataView.set(expectedU8);
    Atomics.store(fence, 0, 1);
    const published = Atomics.load(fence, 0) === 1;
    sabAtomicsVerified = published && sha256Buf(dataView) === expectedSha;
  }

  const pathSabGuard = {
    path_id: "shared_array_buffer_coop_coep_guard",
    runtime_cross_origin_isolated: Boolean(globalThis.crossOriginIsolated),
    sab_constructor_present: typeof SharedArrayBuffer === "function",
    default_non_isolated_profile: defaultProfilePolicy,
    isolated_coop_coep_profile: isolatedProfilePolicy,
    sab_atomics_roundtrip_verified: sabAtomicsVerified,
    verdict:
      defaultProfilePolicy.selected_transport === "transfer-backed" &&
      defaultProfilePolicy.shared_permitted === false &&
      isolatedProfilePolicy.selected_transport === "shared" &&
      sabAtomicsVerified
        ? "passed"
        : "failed",
  };

  const overallOk =
    pathOpaqueGcArray.verdict === "passed" &&
    pathWasmGcLinearSlab.verdict === "passed" &&
    pathLinearWasmSlab.verdict === "passed" &&
    pathJsTransfer.verdict === "passed" &&
    pathSabGuard.verdict === "passed";

  return {
    verdict: overallOk ? "passed" : "failed",
    expected_pattern_fnv1a: expectedFnv,
    expected_pattern_sha256: expectedSha,
    probes: {
      wasm_gc_opaque_gc_array_direct_view: pathOpaqueGcArray,
      wasm_gc_exported_linear_memory_slab: pathWasmGcLinearSlab,
      linear_wasm_exported_memory_slab: pathLinearWasmSlab,
      js_typed_array_transfer_backed: pathJsTransfer,
      shared_array_buffer_coop_coep_guard: pathSabGuard,
    },
    decision: {
      wasm_gc_byte_producer: pathWasmGcLinearSlab.direct_byte_view_usable
        ? "wasm_gc_exported_linear_memory_slab"
        : pathLinearWasmSlab.direct_byte_view_usable
        ? "linear_wasm_exported_memory_slab"
        : "js_typed_array_transfer_backed",
      opaque_gc_array_excluded: pathOpaqueGcArray.excluded,
      default_transport: "transfer-backed",
      isolated_opt_in_transport: "shared",
      view_invalidation_required_on_memory_grow: true,
    },
  };
}

// ============================================================================
// SWB4-065 Release Loader Brotli q11/w22 Distinct-Module Closure Measurement
// ============================================================================

const GENERATED_GLUE_ALLOWLIST_RE = [
  /^selune_wasm_gc_bridge_v3\.mjs$/,
  /^jenevelle_[a-z0-9_]+\.mjs$/,
  /^selunecraft_loader_v3\.mjs$/,
  /^selunecraft_worker_bootstrap_v3\.mjs$/,
];
const MOONBIT_COMPILER_OUT_RE = [
  /^selunecraft_mbt\.mjs$/,
  /^selunecraft_[a-z0-9_]*_mbt\.mjs$/,
  /^selunecraft_worker_mbt\.mjs$/,
];

function extractHtmlScriptRefs(html) {
  const scripts = [];
  const re = /<script\b([^>]*)>([\s\S]*?)<\/script>/gi;
  let m;
  while ((m = re.exec(html)) !== null) {
    const attrs = m[1] || "";
    const srcMatch = attrs.match(/\bsrc\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>]+))/i);
    const src = srcMatch ? (srcMatch[1] ?? srcMatch[2] ?? srcMatch[3] ?? "") : null;
    if (src) scripts.push(src);
  }
  return scripts;
}

function extractJsModuleDeps(jsSrc) {
  const deps = new Set();
  const importRe = /\b(?:import|export)\s+(?:[\s\S]*?\s+from\s+)?["']([^"']+)["']/g;
  let m;
  while ((m = importRe.exec(jsSrc)) !== null) deps.add(m[1]);
  const dynImportRe = /\bimport\s*\(\s*["']([^"']+)["']\s*\)/g;
  while ((m = dynImportRe.exec(jsSrc)) !== null) deps.add(m[1]);
  const workerRe = /\bnew\s+(?:Shared)?Worker\s*\(\s*(?:new\s+URL\s*\(\s*)?["']([^"']+)["']/g;
  while ((m = workerRe.exec(jsSrc)) !== null) deps.add(m[1]);
  return Array.from(deps);
}

function readV3WorkerException(repoRoot) {
  const designPath = path.join(repoRoot, "openspec/changes/selune-web-v3/design.md");
  if (!fs.existsSync(designPath)) return { present: false, capBytes: null, sha256: null };
  const text = fs.readFileSync(designPath, "utf8");
  const line = text.split(/\r?\n/).find((l) => l.includes(COMPILED_WORKER_FILE) && /SHA-256/i.test(l));
  if (!line) return { present: false, capBytes: null, sha256: null };
  const capMatch = line.match(/capped at\s+([\d,]+)\s+bytes/i);
  const shaMatch = line.match(/SHA-256\s+`?([0-9a-f]{64})`?/i);
  return {
    present: Boolean(capMatch && shaMatch),
    capBytes: capMatch ? Number(capMatch[1].replace(/,/g, "")) : null,
    sha256: shaMatch ? shaMatch[1].toLowerCase() : null,
  };
}

function walkFlavorDistinctClosure(dir, entryHtml, opts = {}) {
  const htmlPath = path.join(dir, entryHtml);
  if (!fs.existsSync(htmlPath)) {
    return { ok: false, entryHtml, distinctModules: [], violations: [`Missing ${entryHtml}`] };
  }
  const html = fs.readFileSync(htmlPath, "utf8");
  const queue = [];
  const violations = [];
  for (const src of extractHtmlScriptRefs(html)) {
    const clean = src.split("?")[0].split("#")[0].trim();
    if (!clean || /^(https?:|data:|blob:)/i.test(clean)) continue;
    const resolved = path.resolve(path.dirname(htmlPath), clean);
    if (!resolved.startsWith(path.resolve(dir))) {
      violations.push(`Escaping script src: ${src}`);
    } else if (!fs.existsSync(resolved)) {
      violations.push(`Missing script target: ${src}`);
    } else {
      queue.push({ file: resolved, via: "html_script" });
    }
  }
  const visited = new Set();
  const distinctModules = [];
  const workerBootstraps = [];
  while (queue.length > 0) {
    const item = queue.shift();
    if (visited.has(item.file)) continue;
    visited.add(item.file);
    const rel = path.relative(dir, item.file).replace(/\\/g, "/");
    if (!/\.(m?js)$/i.test(rel)) continue;
    const raw = fs.readFileSync(item.file);
    const text = raw.toString("utf8");
    const base = path.basename(rel);
    const isCompilerOut = MOONBIT_COMPILER_OUT_RE.some((re) => re.test(base));
    const isAllowedGlue = GENERATED_GLUE_ALLOWLIST_RE.some((re) => re.test(base));
    const rec = {
      file: rel,
      url: `./${rel}`,
      via: item.via,
      kind: isCompilerOut ? "moonbit_compiler_output" : isAllowedGlue ? "generated_glue" : "other_js",
      raw_bytes: raw.byteLength,
      brotli_q11_w22_bytes: isCompilerOut && base !== COMPILED_WORKER_FILE ? null : brotliQ11W22Size(raw),
      sha256: sha256Buf(raw),
    };
    distinctModules.push(rec);
    if (item.via === "worker_bootstrap") workerBootstraps.push(rel);
    for (const dep of extractJsModuleDeps(text)) {
      if (dep.endsWith(".wasm")) continue;
      const clean = dep.split("?")[0].split("#")[0].trim();
      if (!clean || /^(https?:|data:|blob:)/i.test(clean)) continue;
      const resolved = path.resolve(path.dirname(item.file), clean);
      if (resolved.startsWith(path.resolve(dir)) && fs.existsSync(resolved) && /\.(m?js)$/i.test(resolved)) {
        const isWorkerDep = new RegExp(`new\\s+(?:Shared)?Worker\\s*\\([^)]*${clean.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")}`).test(text);
        if (!visited.has(resolved)) {
          queue.push({ file: resolved, via: isWorkerDep ? "worker_bootstrap" : "esm_import" });
        }
      }
    }
  }
  // Filter to accounted loader/glue set (optionally omitting worker bootstraps for negative control check)
  const glueModules = distinctModules.filter((m) => {
    if (m.kind === "moonbit_compiler_output") return false;
    if (opts.omitWorkerBootstrap && m.via === "worker_bootstrap") return false;
    return true;
  });
  const accountedSet = new Set(glueModules.map((m) => m.file));
  // Accounting completeness audit: every discovered non-compiler worker bootstrap MUST be accounted
  for (const wb of workerBootstraps) {
    const mod = distinctModules.find((m) => m.file === wb);
    if (mod && mod.kind !== "moonbit_compiler_output" && !accountedSet.has(wb)) {
      violations.push(`Omitted flavor-specific worker bootstrap from accounting: ${wb}`);
    }
  }
  const sumRawBytes = glueModules.reduce((acc, m) => acc + m.raw_bytes, 0);
  const sumBrotliBytes = glueModules.reduce((acc, m) => acc + (m.brotli_q11_w22_bytes || 0), 0);
  if (sumBrotliBytes > BROTLI_BUDGET_BYTES) {
    violations.push(`Per-flavor Brotli q11/w22 sum ${sumBrotliBytes} B exceeds limit ${BROTLI_BUDGET_BYTES} B`);
  }
  return {
    ok: violations.length === 0,
    entryHtml,
    glue_module_count: glueModules.length,
    sum_raw_bytes: sumRawBytes,
    sum_brotli_q11_w22_bytes: sumBrotliBytes,
    budget_bytes: BROTLI_BUDGET_BYTES,
    glue_modules: glueModules,
    worker_bootstraps_discovered: workerBootstraps,
    violations,
  };
}

function measureV4BrowserLoaderClosure(repoRoot) {
  const assetsDir = path.join(repoRoot, "tools/jenevelle-v4-browser-qa/assets");
  const entryPath = path.join(assetsDir, "shell-runtime.mjs");
  const violations = [];
  if (!fs.existsSync(assetsDir) || !fs.existsSync(entryPath)) {
    return {
      scope: "v4_browser_qa_loader_closure",
      present: false,
      ok: false,
      assets_dir: "tools/jenevelle-v4-browser-qa/assets",
      budget_bytes: BROTLI_BUDGET_BYTES,
      loader_modules: [],
      compiled_moonbit_bundles: [],
      sum_raw_bytes: 0,
      sum_brotli_q11_w22_bytes: 0,
      within_budget: false,
      violations: ["Missing v4 browser QA loader assets at tools/jenevelle-v4-browser-qa/assets/shell-runtime.mjs"],
    };
  }

  const resolveV4Dep = (currentFile, specifier) => {
    const clean = specifier.split("?")[0].split("#")[0].trim();
    if (!clean || /^(https?:|data:|blob:)/i.test(clean)) return null;
    let candidate = null;
    if (clean.startsWith("/assets/")) {
      candidate = path.resolve(assetsDir, clean.slice("/assets/".length));
    } else if (clean.startsWith("/")) {
      candidate = path.resolve(assetsDir, clean.replace(/^\/+/, ""));
    } else {
      candidate = path.resolve(path.dirname(currentFile), clean);
    }
    if (!candidate.startsWith(path.resolve(assetsDir))) return null;
    return candidate;
  };

  // Walk reachable module graph dynamically starting from shell-runtime.mjs,
  // plus include any sibling .mjs/.js worker/loader assets present in assetsDir.
  const queue = [{ file: entryPath, via: "v4_shell_entry" }];
  const visited = new Set();
  const distinctModules = [];
  const workerDepsDiscovered = [];

  while (queue.length > 0) {
    const item = queue.shift();
    if (visited.has(item.file)) continue;
    visited.add(item.file);
    const rel = path.relative(repoRoot, item.file).replace(/\\/g, "/");
    if (!/\.(m?js)$/i.test(rel)) continue;
    const raw = fs.readFileSync(item.file);
    const text = raw.toString("utf8");
    const base = path.basename(rel);
    const isCompilerOut = /_mbt\.mjs$/i.test(base) || /(_M0FP|\$moonbit\$)/.test(text.slice(0, 4096));
    distinctModules.push({
      file: rel,
      basename: base,
      via: item.via,
      kind: isCompilerOut ? "moonbit_compiler_output" : "v4_loader_or_worker_js",
      raw_bytes: raw.byteLength,
      brotli_q11_w22_bytes: brotliQ11W22Size(raw),
      sha256: sha256Buf(raw),
    });
    if (item.via === "worker_bootstrap") workerDepsDiscovered.push(rel);
    for (const dep of extractJsModuleDeps(text)) {
      if (dep.endsWith(".wasm")) continue;
      const resolved = resolveV4Dep(item.file, dep);
      if (resolved && fs.existsSync(resolved) && /\.(m?js)$/i.test(resolved)) {
        const clean = dep.split("?")[0].split("#")[0].trim();
        const isWorkerDep = new RegExp(`new\\s+(?:Shared)?Worker\\s*\\([^)]*${clean.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")}`).test(text);
        if (!visited.has(resolved)) {
          queue.push({ file: resolved, via: isWorkerDep ? "worker_bootstrap" : "esm_import" });
        }
      }
    }
  }

  // Also detect any non-visited .mjs/.js file sitting in assetsDir so nothing is silently omitted
  for (const name of fs.readdirSync(assetsDir).sort()) {
    if (!/\.(m?js)$/i.test(name)) continue;
    const full = path.join(assetsDir, name);
    if (!visited.has(full)) {
      const raw = fs.readFileSync(full);
      const text = raw.toString("utf8");
      const rel = path.relative(repoRoot, full).replace(/\\/g, "/");
      const isCompilerOut = /_mbt\.mjs$/i.test(name) || /(_M0FP|\$moonbit\$)/.test(text.slice(0, 4096));
      distinctModules.push({
        file: rel,
        basename: name,
        via: "assets_dir_module",
        kind: isCompilerOut ? "moonbit_compiler_output" : "v4_loader_or_worker_js",
        raw_bytes: raw.byteLength,
        brotli_q11_w22_bytes: brotliQ11W22Size(raw),
        sha256: sha256Buf(raw),
      });
    }
  }

  distinctModules.sort((a, b) => a.file.localeCompare(b.file));
  const loaderModules = distinctModules.filter((m) => m.kind !== "moonbit_compiler_output");
  const compiledBundles = distinctModules.filter((m) => m.kind === "moonbit_compiler_output");
  const sumRaw = loaderModules.reduce((acc, m) => acc + m.raw_bytes, 0);
  const sumBrotli = loaderModules.reduce((acc, m) => acc + m.brotli_q11_w22_bytes, 0);
  const withinBudget = sumBrotli <= BROTLI_BUDGET_BYTES;
  if (loaderModules.length === 0) {
    violations.push("v4 browser loader closure walked 0 loader/worker JS modules");
  }
  if (!withinBudget) {
    violations.push(`v4 browser loader Brotli q11/w22 sum ${sumBrotli} B exceeds budget ${BROTLI_BUDGET_BYTES} B`);
  }

  return {
    scope: "v4_browser_qa_loader_closure",
    present: true,
    ok: violations.length === 0,
    assets_dir: "tools/jenevelle-v4-browser-qa/assets",
    budget_bytes: BROTLI_BUDGET_BYTES,
    loader_module_count: loaderModules.length,
    sum_raw_bytes: sumRaw,
    sum_brotli_q11_w22_bytes: sumBrotli,
    within_budget: withinBudget,
    worker_bootstraps_discovered: workerDepsDiscovered,
    loader_modules: loaderModules,
    compiled_moonbit_bundles: compiledBundles,
    violations,
  };
}

export function measureReleaseLoaders(repoRoot) {
  const dirs = [
    { label: "site/play", dir: path.join(repoRoot, "site/play") },
    { label: "games/selunecraft/web", dir: path.join(repoRoot, "games/selunecraft/web") },
  ].filter((d) => fs.existsSync(d.dir));

  const workerExc = readV3WorkerException(repoRoot);
  const v3InheritedRoots = {};
  const allViolations = [];

  for (const { label, dir } of dirs) {
    const jsFlavor = walkFlavorDistinctClosure(dir, "index.html");
    const wasmGcFlavor = walkFlavorDistinctClosure(dir, "index_wasm_gc.html");
    if (wasmGcFlavor.glue_module_count === 0) {
      wasmGcFlavor.ok = false;
      wasmGcFlavor.violations.push(`${label}/index_wasm_gc.html walked 0 generated loader/bridge modules`);
    }
    const workerPath = path.join(dir, COMPILED_WORKER_FILE);
    let workerCheck = { present: false, ok: false, violations: [`Missing ${COMPILED_WORKER_FILE}`] };
    if (fs.existsSync(workerPath)) {
      const wRaw = fs.readFileSync(workerPath);
      const wBr = brotliQ11W22Size(wRaw);
      const wSha = sha256Buf(wRaw);
      const wViol = [];
      if (wBr > COMPILED_WORKER_CAP_BYTES) {
        wViol.push(`Compiled worker Brotli ${wBr} B exceeds cap ${COMPILED_WORKER_CAP_BYTES} B`);
      }
      if (!workerExc.present || workerExc.sha256 !== wSha || workerExc.capBytes !== COMPILED_WORKER_CAP_BYTES) {
        wViol.push(`Compiled worker exception digest mismatch (actual=${wSha}, expected=${workerExc.sha256})`);
      }
      workerCheck = {
        present: true,
        file: COMPILED_WORKER_FILE,
        raw_bytes: wRaw.byteLength,
        brotli_q11_w22_bytes: wBr,
        exception_cap_bytes: COMPILED_WORKER_CAP_BYTES,
        sha256: wSha,
        design_exception_matched: wViol.length === 0,
        ok: wViol.length === 0,
        violations: wViol,
      };
    }
    const rootOk = jsFlavor.ok && wasmGcFlavor.ok && workerCheck.ok;
    if (!rootOk) {
      allViolations.push(...jsFlavor.violations, ...wasmGcFlavor.violations, ...workerCheck.violations);
    }
    v3InheritedRoots[label] = {
      scope: "v3_inherited_release_shell",
      ok: rootOk,
      flavors: {
        js: jsFlavor,
        wasm_gc_abi_preview: wasmGcFlavor,
      },
      compiled_worker_exception: workerCheck,
    };
  }

  // Measure live v4 reachable browser loader closure (tools/jenevelle-v4-browser-qa/assets/)
  const v4BrowserLoader = measureV4BrowserLoaderClosure(repoRoot);
  if (!v4BrowserLoader.ok) {
    allViolations.push(...v4BrowserLoader.violations);
  }

  // Negative controls for SWB4-065 (executed in temp dir and cleaned up immediately)
  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "jenevelle-swb4-065-nc-"));
  let ncOversizedRejected = false;
  let ncOmittedWorkerRejected = false;
  let ncDetails = {};
  try {
    // Negative Control 1: Oversized loader > 16,384 Brotli bytes (incompressible deterministic PRNG payload)
    const bigBytes = Buffer.alloc(28000);
    let r = 0x13579bdf >>> 0;
    for (let i = 0; i < bigBytes.length; i++) {
      r = xorshift32(r);
      bigBytes[i] = 65 + (r % 26);
    }
    fs.writeFileSync(
      path.join(tmpDir, "index_oversized.html"),
      `<!doctype html><script type="module" src="./jenevelle_oversized_loader.mjs"></script>`
    );
    fs.writeFileSync(
      path.join(tmpDir, "jenevelle_oversized_loader.mjs"),
      `// AUTO-GENERATED NEGATIVE CONTROL\nexport const payload = "${bigBytes.toString("ascii")}";\n`
    );
    const oversizedRes = walkFlavorDistinctClosure(tmpDir, "index_oversized.html");
    ncOversizedRejected = !oversizedRes.ok && oversizedRes.sum_brotli_q11_w22_bytes > BROTLI_BUDGET_BYTES;

    // Negative Control 2: Flavor-specific worker bootstrap omitted from accounting
    fs.writeFileSync(
      path.join(tmpDir, "index_worker_nc.html"),
      `<!doctype html><script type="module" src="./selunecraft_loader_v3.mjs"></script>`
    );
    fs.writeFileSync(
      path.join(tmpDir, "selunecraft_loader_v3.mjs"),
      `// AUTO-GENERATED\nexport function start() { return new Worker("./selunecraft_worker_bootstrap_v3.mjs", { type: "module" }); }\n`
    );
    fs.writeFileSync(
      path.join(tmpDir, "selunecraft_worker_bootstrap_v3.mjs"),
      `// AUTO-GENERATED WORKER BOOTSTRAP\nself.onmessage = () => {};\n`
    );
    const omittedWorkerRes = walkFlavorDistinctClosure(tmpDir, "index_worker_nc.html", { omitWorkerBootstrap: true });
    ncOmittedWorkerRejected =
      !omittedWorkerRes.ok &&
      omittedWorkerRes.violations.some((v) => v.includes("Omitted flavor-specific worker bootstrap"));

    ncDetails = {
      oversized_loader: {
        measured_brotli_bytes: oversizedRes.sum_brotli_q11_w22_bytes,
        budget_bytes: BROTLI_BUDGET_BYTES,
        rejected: ncOversizedRejected,
        violations: oversizedRes.violations,
      },
      omitted_worker_bootstrap: {
        rejected: ncOmittedWorkerRejected,
        violations: omittedWorkerRes.violations,
      },
    };
  } finally {
    fs.rmSync(tmpDir, { recursive: true, force: true });
  }

  const passed =
    dirs.length > 0 &&
    v4BrowserLoader.ok &&
    allViolations.length === 0 &&
    ncOversizedRejected &&
    ncOmittedWorkerRejected;
  return {
    verdict: passed ? "passed" : "failed",
    brotli_profile: { quality: 11, lgwin: 22, accounting: "distinct-module-per-flavor-v3-and-v4" },
    budget_bytes: BROTLI_BUDGET_BYTES,
    v3_inherited_roots: v3InheritedRoots,
    v4_browser_loader_closure: v4BrowserLoader,
    negative_controls: ncDetails,
    violations: allViolations,
  };
}

// ============================================================================
// Live Browser GPU / Full-Frame Telemetry Reference (N10 CDP Trace)
// ============================================================================

function readBrowserGpuTelemetryRef(repoRoot) {
  const cdpPath = path.join(repoRoot, "target/visual-qa/cdp-trace.json");
  if (!fs.existsSync(cdpPath)) {
    return {
      present: false,
      source_path: "target/visual-qa/cdp-trace.json",
      sha256: null,
      source_sha256: null,
      note: "Live browser GPU/frame CDP trace not yet present; Node Phase 0 harness covers CPU compute + staging pack only.",
    };
  }
  const digest = sha256File(cdpPath);
  const cdp = JSON.parse(fs.readFileSync(cdpPath, "utf8"));
  return {
    present: true,
    source_path: "target/visual-qa/cdp-trace.json",
    sha256: digest,
    source_sha256: digest,
    schema: cdp.schema,
    verdict: cdp.verdict,
    captured_at: cdp.captured_at,
    revision_sha256: cdp.revision_sha256,
    real_glb_sha256: cdp.real_glb_sha256 || null,
    wasm_runtime_sha256: cdp.wasm_runtime_sha256 || null,
    execution_target: cdp.execution_target,
    fixture_scope: cdp.fixture_scope || null,
    browser: cdp.browser,
    gpu_mode: cdp.host?.gpu_mode || "unknown",
    desktop_1280x720_summary: cdp.profiles?.desktop_1280x720?.summary || null,
    mobile_390x844_throttled_4x_summary: cdp.profiles?.mobile_390x844_throttled_4x?.summary || null,
    note: "Production browser full-frame & GPU submission telemetry comes from N10 live CDP trace; Node Phase 0 matrix is scoped strictly to cpu_staging_and_pack_harness.",
  };
}

export function validateBrowserTelemetryRef(doc, repoRoot = REPO_ROOT) {
  const errors = [];
  const ref = doc?.browser_gpu_telemetry_ref;
  if (!ref || typeof ref !== "object") {
    return { ok: false, errors: ["Missing browser_gpu_telemetry_ref object"] };
  }
  const cdpPath = path.join(repoRoot, ref.source_path || "target/visual-qa/cdp-trace.json");
  if (!fs.existsSync(cdpPath)) {
    return { ok: false, errors: [`Referenced CDP trace not found on disk: ${cdpPath}`] };
  }
  const actualSha = sha256File(cdpPath);
  const cdp = JSON.parse(fs.readFileSync(cdpPath, "utf8"));
  const recordedSha = ref.sha256 || ref.source_sha256;
  if (ref.present !== true) {
    errors.push("browser_gpu_telemetry_ref.present is not true");
  }
  if (!recordedSha || recordedSha !== actualSha) {
    errors.push(`Stale browser_gpu_telemetry_ref.sha256: recorded=${recordedSha} != actual=${actualSha}`);
  }
  if (ref.source_sha256 && ref.source_sha256 !== actualSha) {
    errors.push(`Stale browser_gpu_telemetry_ref.source_sha256: recorded=${ref.source_sha256} != actual=${actualSha}`);
  }
  if (cdp.real_glb_sha256 && ref.real_glb_sha256 !== cdp.real_glb_sha256) {
    errors.push(`Stale browser_gpu_telemetry_ref.real_glb_sha256: recorded=${ref.real_glb_sha256} != actual=${cdp.real_glb_sha256}`);
  }
  if (cdp.execution_target && ref.execution_target !== cdp.execution_target) {
    errors.push(`Stale browser_gpu_telemetry_ref.execution_target: recorded=${ref.execution_target} != actual=${cdp.execution_target}`);
  }
  return { ok: errors.length === 0, actual_sha256: actualSha, recorded_sha256: recordedSha, errors };
}

function verifyDiskPhase0TelemetryPins(repoRoot = REPO_ROOT) {
  const resultsPath = path.join(__dirname, "phase0-bench-results.json");
  const decisionPath = path.join(__dirname, "phase0-decision.json");
  if (!fs.existsSync(resultsPath) || !fs.existsSync(decisionPath)) {
    return {
      ok: false,
      errors: ["Missing on-disk phase0-bench-results.json or phase0-decision.json"],
      stale_ref_negative_control_rejected: false,
    };
  }
  const resDoc = JSON.parse(fs.readFileSync(resultsPath, "utf8"));
  const decDoc = JSON.parse(fs.readFileSync(decisionPath, "utf8"));
  const vRes = validateBrowserTelemetryRef(resDoc, repoRoot);
  const vDec = validateBrowserTelemetryRef(decDoc, repoRoot);

  // Negative control: stale/mismatched browser_gpu_telemetry_ref.sha256 MUST be rejected
  const staleDec = structuredClone(decDoc);
  staleDec.browser_gpu_telemetry_ref.sha256 = "0".repeat(64);
  staleDec.browser_gpu_telemetry_ref.source_sha256 = "0".repeat(64);
  const vStale = validateBrowserTelemetryRef(staleDec, repoRoot);
  const staleRejected = !vStale.ok;

  const errors = [...vRes.errors.map((e) => `results: ${e}`), ...vDec.errors.map((e) => `decision: ${e}`)];
  if (!staleRejected) errors.push("Negative control failed: stale browser_gpu_telemetry_ref.sha256 was not rejected");

  return {
    ok: vRes.ok && vDec.ok && staleRejected,
    actual_cdp_trace_sha256: vDec.actual_sha256,
    decision_ref_sha256: vDec.recorded_sha256,
    results_ref_sha256: vRes.recorded_sha256,
    stale_ref_negative_control_rejected: staleRejected,
    errors,
  };
}

// ============================================================================
// Qualified Provenance Receipt Validator (SWB4-066)
// ============================================================================

export function validateQualifiedReceipt(receipt, expectedSourceDigest, expectedFixtureDigests, repoRoot = REPO_ROOT) {
  const errors = [];
  if (!receipt || typeof receipt !== "object") {
    return { ok: false, errors: ["Receipt is null or not an object"] };
  }
  const prov = receipt.provenance;
  if (!prov) {
    errors.push("Missing provenance object");
  } else {
    for (const k of ["git_commit", "git_tree", "source_digest", "toolchain", "machine", "profile"]) {
      if (!prov[k]) errors.push(`Missing provenance.${k}`);
    }
    if (prov.profile?.measurement_scope !== "cpu_staging_and_pack_harness") {
      errors.push("Missing provenance.profile.measurement_scope === cpu_staging_and_pack_harness");
    }
    if (prov.source_digest !== expectedSourceDigest) {
      errors.push(`Stale source_digest: receipt=${prov.source_digest}, expected=${expectedSourceDigest}`);
    }
    if (!prov.artifacts || Object.keys(prov.artifacts).length < 4) {
      errors.push("Incomplete provenance.artifacts map");
    }
  }
  const telCheck = validateBrowserTelemetryRef(receipt, repoRoot);
  if (!telCheck.ok) {
    errors.push(...telCheck.errors);
  }
  if (!receipt.controls?.SWB4_062?.slower_eligible_candidate_fallback_to_baseline?.passed) {
    errors.push("Missing passing slower_eligible_candidate_fallback_to_baseline negative control");
  }
  if (!receipt.workloads) {
    errors.push("Missing workloads map");
  } else {
    for (const [wid, expectedFDigest] of Object.entries(expectedFixtureDigests)) {
      const w = receipt.workloads[wid];
      if (!w) {
        errors.push(`Missing workload ${wid}`);
        continue;
      }
      if (w.fixture_digest !== expectedFDigest) {
        errors.push(`Stale fixture_digest for ${wid}: receipt=${w.fixture_digest}, expected=${expectedFDigest}`);
      }
      for (const t of REQUIRED_TARGETS) {
        const rec = w.targets?.[t];
        if (!rec) {
          errors.push(`Missing target ${t} in ${wid}`);
          continue;
        }
        if (rec.measurement_scope !== "cpu_staging_and_pack_harness") {
          errors.push(`Missing cpu_staging_and_pack_harness scope for ${wid}/${t}`);
        }
        if (rec.timing_method !== "paired_per_sample_wall_clock") {
          errors.push(`Missing paired_per_sample_wall_clock timing_method for ${wid}/${t}`);
        }
        if (typeof rec.warmup_samples !== "number" || rec.warmup_samples < 1) {
          errors.push(`Missing warmup_samples for ${wid}/${t}`);
        }
        if (typeof rec.measured_samples !== "number" || rec.measured_samples < 1) {
          errors.push(`Missing measured_samples for ${wid}/${t}`);
        }
        for (const p of ["p50", "p95", "p99"]) {
          if (typeof rec.cpu_staging_frame_ms?.[p] !== "number") {
            errors.push(`Missing cpu_staging_frame_ms.${p} for ${wid}/${t}`);
          }
        }
      }
    }
  }
  return { ok: errors.length === 0, errors };
}

function runSlowerEligibleCandidateControl(templateWorkload, fixtureDigest, stagingDecision) {
  const probe = structuredClone(templateWorkload);
  const setTiming = (rec, comp, pack, up, total) => {
    rec.supported = true;
    rec.equivalence = { ...(rec.equivalence || {}), equivalent: true, reason: "synthetic_probe_equivalent" };
    rec.compute_ms = { n: 10, min: comp, p50: comp, p95: comp, p99: comp, max: comp, mean: comp };
    rec.pack_ms = { n: 10, min: pack, p50: pack, p95: pack, p99: pack, max: pack, mean: pack };
    rec.upload_ms = { scope: "cpu_staging_mock_queue_only", n: 10, min: up, p50: up, p95: up, p99: up, max: up, mean: up };
    rec.cpu_staging_frame_ms = { n: 10, min: total, p50: total, p95: total, p99: total, max: total, mean: total };
    rec.bytes_transferred = rec.bytes_transferred || W1_OUT_BYTES;
  };
  // Exact R1-H05 audit probe: 1.0ms plain_js vs 2.0ms moonbit_wasm_gc (all eligible)
  setTiming(probe.targets.plain_js, 0.8, 0.1, 0.1, 1.0);
  setTiming(probe.targets.moonbit_wasm_gc, 1.6, 0.2, 0.2, 2.0);
  setTiming(probe.targets.moonbit_wasm, 2.0, 0.25, 0.25, 2.5);
  setTiming(probe.targets.moonbit_js, 2.5, 0.25, 0.25, 3.0);

  const res = selectHotKernelBackend("w1_hierarchy_10k", probe, fixtureDigest, stagingDecision);
  const passed =
    res.selected_backend === "plain_js" &&
    res.fallback_to_baseline === true &&
    res.speedup_vs_plain_js >= 1.0 &&
    res.best_rejected_moonbit?.backend === "moonbit_wasm_gc" &&
    res.best_rejected_moonbit?.speedup_vs_plain_js === 0.5;

  return {
    passed,
    probe_inputs_ms: { plain_js: 1.0, moonbit_wasm_gc: 2.0, moonbit_wasm: 2.5, moonbit_js: 3.0 },
    selected_backend: res.selected_backend,
    fallback_to_baseline: res.fallback_to_baseline,
    speedup_vs_plain_js: res.speedup_vs_plain_js,
    selection_rule: res.selection_rule,
    best_rejected_moonbit: res.best_rejected_moonbit,
  };
}

// ============================================================================
// Main Orchestrator & CLI
// ============================================================================

function parseArgs(argv) {
  const opts = {
    mode: "all",
    check: null,
    buildDir: "/home/charl/.cache/ai-scratch/v4-build-worker-01",
    outDir: __dirname,
    samples: 25,
    warmup: 5,
  };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === "--mode" && argv[i + 1]) opts.mode = argv[++i];
    else if (a === "--check" && argv[i + 1]) { opts.check = argv[++i]; opts.mode = "check"; }
    else if (a === "--build-dir" && argv[i + 1]) opts.buildDir = path.resolve(argv[++i]);
    else if (a === "--out-dir" && argv[i + 1]) opts.outDir = path.resolve(argv[++i]);
    else if (a === "--samples" && argv[i + 1]) opts.samples = Math.max(3, Number(argv[++i]) | 0);
    else if (a === "--warmup" && argv[i + 1]) opts.warmup = Math.max(1, Number(argv[++i]) | 0);
  }
  return opts;
}

async function runFullPhase0(opts) {
  const backends = await loadMoonBitBackends(opts.buildDir);
  const sourceDigest = computeSourceDigest();
  const fixtureDigests = computeFixtureDigests();

  // 1. Run SWB4-067 staging feasibility probe FIRST so it informs backend selection
  const stagingProbe = runStagingFeasibilityProbe(backends);

  // 2. Run 4 workloads × 4 targets
  const workloadIds = [
    "w1_hierarchy_10k",
    "w2_skinning_100rigs",
    "w3_voxel_mesh_64",
    "w4_particles_100k",
  ];
  const workloads = {};
  const comparatorNegControls = {};

  for (const wid of workloadIds) {
    const rawResults = {};
    for (const tid of REQUIRED_TARGETS) {
      rawResults[tid] = runSingleWorkloadTarget(backends[tid], wid, opts.warmup, opts.samples);
    }
    const refBuf = rawResults.plain_js.canonical_bytes;
    const tolSpec = FLOAT_TOLERANCES[wid];
    const targetEntries = {};
    for (const tid of REQUIRED_TARGETS) {
      const r = rawResults[tid];
      const eq = compareCanonicalBuffers(refBuf, r.canonical_bytes, tolSpec);
      // Also record MoonBit cross-target exact hash parity against moonbit_js
      const mbtParity =
        tid === "plain_js"
          ? null
          : compareCanonicalBuffers(rawResults.moonbit_js.canonical_bytes, r.canonical_bytes, {
              kind: "u32_exact",
              abs_tol: 0,
            });
      const { canonical_bytes, ...cleanRec } = r;
      targetEntries[tid] = {
        ...cleanRec,
        equivalence: eq,
        moonbit_bit_exact_vs_js: mbtParity ? mbtParity.exact_hash_match : null,
      };
    }

    // Negative control: mutate a copy of canonical buffer (1 float perturbation or 1 u32 flip)
    const mutatedBuf = new Uint8Array(refBuf);
    const dv = new DataView(mutatedBuf.buffer);
    if (tolSpec.kind === "u32_exact") {
      dv.setUint32(16, (dv.getUint32(16, true) ^ 1) >>> 0, true);
    } else {
      dv.setFloat32(16, dv.getFloat32(16, true) + 0.05, true);
    }
    const ncDivergence = compareCanonicalBuffers(refBuf, mutatedBuf, tolSpec);
    comparatorNegControls[wid] = {
      injected_divergence_detected: ncDivergence.equivalent === false,
      comparator_result: ncDivergence,
    };

    workloads[wid] = {
      workload_id: wid,
      fixture_digest: fixtureDigests[wid],
      comparator_profile: tolSpec,
      targets: targetEntries,
    };
  }

  // 3. SWB4-061 negative controls: scene mismatch + skipped target excluded from selection
  const w1MutatedScene = structuredClone(workloads.w1_hierarchy_10k);
  w1MutatedScene.fixture_digest = "0".repeat(64);
  const nc061SceneExcluded = !analyzeWorkloadMatrix(w1MutatedScene, fixtureDigests.w1_hierarchy_10k).matrix_complete;

  const w1SkippedTarget = structuredClone(workloads.w1_hierarchy_10k);
  delete w1SkippedTarget.targets.moonbit_wasm;
  const nc061SkippedExcluded = !analyzeWorkloadMatrix(w1SkippedTarget, fixtureDigests.w1_hierarchy_10k).matrix_complete;

  // 4. SWB4-062 backend selection per hot kernel + negative controls
  const selections = {};
  for (const wid of workloadIds) {
    selections[wid] = selectHotKernelBackend(wid, workloads[wid], fixtureDigests[wid], stagingProbe.decision);
  }

  // SWB4-062 negative controls:
  // (a) faster kernel that fails correctness is refused
  const nc062BadCorrectness = structuredClone(workloads.w1_hierarchy_10k);
  nc062BadCorrectness.targets.moonbit_wasm_gc.cpu_staging_frame_ms.p50 = 0.001;
  nc062BadCorrectness.targets.moonbit_wasm_gc.equivalence.equivalent = false;
  nc062BadCorrectness.targets.moonbit_wasm_gc.equivalence.reason = "injected_correctness_failure";
  const nc062ResA = selectHotKernelBackend("w1_hierarchy_10k", nc062BadCorrectness, fixtureDigests.w1_hierarchy_10k, stagingProbe.decision);
  const nc062CorrectnessRefused =
    nc062ResA.selected_backend !== "moonbit_wasm_gc" &&
    nc062ResA.exclusions.some((e) => e.target === "moonbit_wasm_gc");

  // (b) faster kernel that omits upload cost is refused
  const nc062OmitUpload = structuredClone(workloads.w2_skinning_100rigs);
  nc062OmitUpload.targets.moonbit_wasm.cpu_staging_frame_ms.p50 = 0.001;
  nc062OmitUpload.targets.moonbit_wasm.upload_ms = null;
  const nc062ResB = selectHotKernelBackend("w2_skinning_100rigs", nc062OmitUpload, fixtureDigests.w2_skinning_100rigs, stagingProbe.decision);
  const nc062OmitUploadRefused =
    nc062ResB.selected_backend !== "moonbit_wasm" &&
    nc062ResB.exclusions.some((e) => e.target === "moonbit_wasm" && e.reasons.includes("missing_upload_ms"));

  // (c) R1-H05 slower eligible MoonBit candidate (1ms plain_js vs 2ms moonbit_wasm_gc)
  // MUST strictly fall back to plain_js with fallback_to_baseline=true and speedup>=1.0
  const nc062SlowerFallback = runSlowerEligibleCandidateControl(
    workloads.w1_hierarchy_10k,
    fixtureDigests.w1_hierarchy_10k,
    stagingProbe.decision
  );

  // 5. SWB4-063 GPU staging validation + negative control (omitted upload path)
  const stagingValidation = {};
  let allStagingValid = true;
  for (const wid of workloadIds) {
    stagingValidation[wid] = {};
    for (const tid of REQUIRED_TARGETS) {
      const res = validateGpuStagingReceipt(wid, workloads[wid].targets[tid]);
      stagingValidation[wid][tid] = res;
      if (!res.ok) allStagingValid = false;
    }
  }
  const nc063OmittedPath = structuredClone(workloads.w3_voxel_mesh_64.targets.moonbit_wasm_gc);
  nc063OmittedPath.staging_variants.batched_envelope.destinations = ["voxel_vertex_buf"]; // omits voxel_index_buf
  const nc063OmittedPathDetected = !validateGpuStagingReceipt("w3_voxel_mesh_64", nc063OmittedPath).ok;

  // 6. SWB4-065 release loader closure measurement (v3 inherited + v4 browser loader)
  const loaderMeasurement = measureReleaseLoaders(REPO_ROOT);

  // 7. Reference live browser GPU/frame CDP telemetry (N10 target/visual-qa/cdp-trace.json)
  const browserGpuTelemetryRef = readBrowserGpuTelemetryRef(REPO_ROOT);

  // 8. Build qualified provenance record
  const artifacts = {};
  for (const tid of REQUIRED_TARGETS) {
    const p = backends[tid].artifactPath;
    const raw = fs.readFileSync(p);
    artifacts[tid] = {
      path: p,
      raw_bytes: raw.byteLength,
      brotli_q11_w22_bytes: brotliQ11W22Size(raw),
      sha256: sha256Buf(raw),
    };
  }

  const provenance = {
    schema: "jenevelle-v4-phase0-results/2",
    generated_utc: new Date().toISOString(),
    git_commit: safeExec("git", ["rev-parse", "HEAD"]),
    git_tree: safeExec("git", ["rev-parse", "HEAD^{tree}"]),
    source_digest: sourceDigest,
    toolchain: {
      moon: safeExec("moon", ["version"]),
      moonc: safeExec("moonc", ["-v"]),
      node: process.version,
      v8: process.versions.v8,
    },
    machine: {
      hostname: os.hostname(),
      platform: os.platform(),
      arch: os.arch(),
      release: os.release(),
      cpu_model: os.cpus()[0]?.model || "unknown",
      cpu_count: os.cpus().length,
      total_mem_gib: Number((os.totalmem() / 1073741824).toFixed(2)),
    },
    profile: {
      runtime: "node-v8-headless-phase0",
      measurement_scope: "cpu_staging_and_pack_harness",
      timing_method: "paired_per_sample_wall_clock",
      live_gpu_queue_measured: false,
      viewport: "n/a-cpu-staging-phase0",
      graphics_backend: "instrumented-mock-staging-queue-cpu-only",
      live_browser_gpu_telemetry_source: "target/visual-qa/cdp-trace.json",
    },
    artifacts,
  };

  const resultsDoc = {
    provenance,
    measurement_scope: "cpu_staging_and_pack_harness",
    browser_gpu_telemetry_ref: browserGpuTelemetryRef,
    workloads,
    staging_feasibility_probe: stagingProbe,
    gpu_staging_validation: {
      all_valid: allStagingValid,
      per_workload: stagingValidation,
    },
    release_loader_measurement: loaderMeasurement,
    controls: {
      SWB4_061: {
        all_targets_equivalent: workloadIds.every((w) =>
          REQUIRED_TARGETS.every((t) => workloads[w].targets[t].equivalence.equivalent === true)
        ),
        comparator_negative_controls: comparatorNegControls,
        scene_change_excluded: nc061SceneExcluded,
        skipped_target_excluded: nc061SkippedExcluded,
      },
      SWB4_062: {
        all_kernels_eligible: workloadIds.every((w) => selections[w].eligible === true && selections[w].speedup_vs_plain_js >= 1.0),
        faster_incorrect_candidate_refused: nc062CorrectnessRefused,
        faster_omitted_upload_candidate_refused: nc062OmitUploadRefused,
        slower_eligible_candidate_fallback_to_baseline: nc062SlowerFallback,
      },
      SWB4_063: {
        all_staging_receipts_valid: allStagingValid,
        omitted_upload_path_detected: nc063OmittedPathDetected,
      },
      SWB4_065: {
        verdict: loaderMeasurement.verdict,
        v4_loader_brotli_bytes: loaderMeasurement.v4_browser_loader_closure.sum_brotli_q11_w22_bytes,
        v4_loader_within_budget: loaderMeasurement.v4_browser_loader_closure.within_budget,
        oversized_loader_rejected: loaderMeasurement.negative_controls.oversized_loader.rejected,
        omitted_worker_bootstrap_rejected: loaderMeasurement.negative_controls.omitted_worker_bootstrap.rejected,
      },
      SWB4_067: {
        verdict: stagingProbe.verdict,
        opaque_gc_array_excluded: stagingProbe.probes.wasm_gc_opaque_gc_array_direct_view.excluded,
      },
    },
  };

  // SWB4-066 self-validation + negative controls (stale scene revision + stale browser telemetry ref)
  const valid066 = validateQualifiedReceipt(resultsDoc, sourceDigest, fixtureDigests, REPO_ROOT);
  const staleCopy = structuredClone(resultsDoc);
  staleCopy.workloads.w1_hierarchy_10k.fixture_digest = "f".repeat(64);
  const staleDetected = !validateQualifiedReceipt(staleCopy, sourceDigest, fixtureDigests, REPO_ROOT).ok;
  const staleTelCopy = structuredClone(resultsDoc);
  staleTelCopy.browser_gpu_telemetry_ref.sha256 = "0".repeat(64);
  staleTelCopy.browser_gpu_telemetry_ref.source_sha256 = "0".repeat(64);
  const staleTelDetected = !validateQualifiedReceipt(staleTelCopy, sourceDigest, fixtureDigests, REPO_ROOT).ok;
  resultsDoc.controls.SWB4_066 = {
    qualified_receipt_valid: valid066.ok,
    errors: valid066.errors,
    stale_scene_revision_detected: staleDetected,
    stale_browser_telemetry_ref_detected: staleTelDetected,
    slower_eligible_candidate_fallback_verified: nc062SlowerFallback.passed,
  };

  // Freeze Phase 0 decision document for N02, N03, N04
  const decisionDoc = {
    schema: "jenevelle-v4-phase0-decision/2",
    frozen: true,
    generated_utc: provenance.generated_utc,
    git_commit: provenance.git_commit,
    git_tree: provenance.git_tree,
    source_digest: sourceDigest,
    evidence_tier: "L0",
    measurement_scope: "cpu_staging_and_pack_harness",
    timing_method: "paired_per_sample_wall_clock",
    live_gpu_queue_measured_in_node_harness: false,
    browser_gpu_telemetry_ref: browserGpuTelemetryRef,
    selection_policy: {
      rule: "Select fastest eligible MoonBit target strictly faster than plain_js baseline (speedup > 1.0) on paired CPU compute + pack + batched staging wall-clock p50; otherwise strictly fall back to plain_js with fallback_to_baseline=true.",
      slower_eligible_candidate_negative_control: nc062SlowerFallback,
    },
    fixture_schema: {
      w1_hierarchy_10k: {
        nodes: W1_NODE_COUNT,
        out_bytes: W1_OUT_BYTES,
        seed: W1_SEED,
        canonical_frame: W1_CANONICAL_FRAME,
        comparator: FLOAT_TOLERANCES.w1_hierarchy_10k,
        fixture_digest: fixtureDigests.w1_hierarchy_10k,
      },
      w2_skinning_100rigs: {
        rigs: W2_RIG_COUNT,
        joints_per_rig: W2_JOINTS_PER_RIG,
        keyframes: W2_KEYFRAME_COUNT,
        out_bytes: W2_OUT_BYTES,
        seed: W2_SEED,
        canonical_frame: W2_CANONICAL_FRAME,
        comparator: FLOAT_TOLERANCES.w2_skinning_100rigs,
        fixture_digest: fixtureDigests.w2_skinning_100rigs,
      },
      w3_voxel_mesh_64: {
        dim: W3_DIM,
        volume: W3_VOLUME,
        max_quads: W3_MAX_QUADS,
        seed: W3_SEED,
        canonical_variant: W3_CANONICAL_VARIANT,
        comparator: FLOAT_TOLERANCES.w3_voxel_mesh_64,
        fixture_digest: fixtureDigests.w3_voxel_mesh_64,
      },
      w4_particles_100k: {
        particles: W4_PARTICLE_COUNT,
        out_bytes: W4_OUT_BYTES,
        seed: W4_SEED,
        canonical_steps: W4_CANONICAL_STEPS,
        comparator: FLOAT_TOLERANCES.w4_particles_100k,
        fixture_digest: fixtureDigests.w4_particles_100k,
      },
    },
    staging_and_transport_decision: {
      byte_producer: stagingProbe.decision.wasm_gc_byte_producer,
      opaque_gc_array_direct_view: "excluded_empirical_checksum_and_type_failure",
      linear_wasm_fallback_verified: stagingProbe.probes.linear_wasm_exported_memory_slab.direct_byte_view_usable,
      transport_default: "transfer-backed",
      transport_isolated_opt_in: "shared",
      shared_precondition: "crossOriginIsolated === true && COOP: same-origin && COEP: require-corp",
      view_recreation_on_memory_grow: "mandatory",
      upload_batching: "single_host_frame_envelope_multi_destination_writeBuffer",
    },
    kernel_decisions: selections,
    research_track: {
      optional_command_buffer_renderer: "deferred_until_candidate_target_and_v3_compat_established",
    },
    handoff_contracts: {
      N02_scene_runtime: {
        recommended_target: selections.w1_hierarchy_10k.selected_backend,
        skinning_target: selections.w2_skinning_100rigs.selected_backend,
        simulation_target: selections.w4_particles_100k.selected_backend,
        float_comparator_abs_tol: 1e-4,
      },
      N03_frame_and_gpu_runtime: {
        byte_producer: stagingProbe.decision.wasm_gc_byte_producer,
        transport_default: "transfer-backed",
        transport_isolated_opt_in: "shared",
        batch_envelope_crossings_per_frame: 1,
        recreate_views_on_memory_grow: true,
        release_loader_brotli_limit_bytes: BROTLI_BUDGET_BYTES,
      },
      N04_formal_chain: {
        staging_slab_invariants: [
          "base_off + rel_off + byte_len <= memory_bytes",
          "4-byte alignment for f32/u32 GPU buffer spans",
          "view_generation_invalidated_on_memory_grow",
          "shared_transport_requires_coop_coep_isolation",
        ],
      },
    },
    source_results_file: "libs/jenevelle/v4_bench/phase0-bench-results.json",
  };

  return { resultsDoc, decisionDoc };
}

async function main() {
  const opts = parseArgs(process.argv.slice(2));

  if (opts.mode === "all") {
    const { resultsDoc, decisionDoc } = await runFullPhase0(opts);
    const resultsPath = path.join(opts.outDir, "phase0-bench-results.json");
    const decisionPath = path.join(opts.outDir, "phase0-decision.json");
    fs.writeFileSync(resultsPath, JSON.stringify(resultsDoc, null, 2) + "\n");
    decisionDoc.source_results_sha256 = sha256File(resultsPath);
    fs.writeFileSync(decisionPath, JSON.stringify(decisionDoc, null, 2) + "\n");

    // Compact summary stdout
    console.log("Phase 0 Benchmark Matrix Complete (scope=cpu_staging_and_pack_harness, paired per-sample timings):");
    for (const [wid, sel] of Object.entries(decisionDoc.kernel_decisions)) {
      const w = resultsDoc.workloads[wid];
      const row = REQUIRED_TARGETS.map((t) => `${t}=${w.targets[t].cpu_staging_frame_ms.p50}ms`).join(" | ");
      console.log(`  ${wid}: ${row} => selected=${sel.selected_backend} (${sel.speedup_vs_plain_js}x vs plain_js, fallback=${sel.fallback_to_baseline})`);
    }
    const ncSlow = resultsDoc.controls.SWB4_062.slower_eligible_candidate_fallback_to_baseline;
    console.log(`  R1-H05 Slower-Candidate Probe (1ms plain_js vs 2ms wasm_gc): selected=${ncSlow.selected_backend}, fallback=${ncSlow.fallback_to_baseline}, speedup=${ncSlow.speedup_vs_plain_js}x, passed=${ncSlow.passed}`);
    console.log(`  SWB4-067 Staging Probe: ${resultsDoc.staging_feasibility_probe.verdict} (byte_producer=${decisionDoc.staging_and_transport_decision.byte_producer}, opaque_gc_excluded=${resultsDoc.controls.SWB4_067.opaque_gc_array_excluded})`);
    console.log(`  SWB4-065 Loader Closure: ${resultsDoc.release_loader_measurement.verdict} (v4_loader=${resultsDoc.release_loader_measurement.v4_browser_loader_closure.sum_brotli_q11_w22_bytes}B / ${BROTLI_BUDGET_BYTES}B)`);
    console.log(`  SWB4-066 Provenance Valid: ${resultsDoc.controls.SWB4_066.qualified_receipt_valid} (stale_nc_detected=${resultsDoc.controls.SWB4_066.stale_scene_revision_detected})`);
    console.log(`  Wrote: ${resultsPath}`);
    console.log(`  Wrote: ${decisionPath}`);

    const allOk =
      resultsDoc.controls.SWB4_061.all_targets_equivalent &&
      resultsDoc.controls.SWB4_061.scene_change_excluded &&
      resultsDoc.controls.SWB4_061.skipped_target_excluded &&
      Object.values(resultsDoc.controls.SWB4_061.comparator_negative_controls).every((x) => x.injected_divergence_detected) &&
      resultsDoc.controls.SWB4_062.all_kernels_eligible &&
      resultsDoc.controls.SWB4_062.faster_incorrect_candidate_refused &&
      resultsDoc.controls.SWB4_062.faster_omitted_upload_candidate_refused &&
      resultsDoc.controls.SWB4_062.slower_eligible_candidate_fallback_to_baseline.passed &&
      resultsDoc.controls.SWB4_063.all_staging_receipts_valid &&
      resultsDoc.controls.SWB4_063.omitted_upload_path_detected &&
      resultsDoc.controls.SWB4_065.verdict === "passed" &&
      resultsDoc.controls.SWB4_066.qualified_receipt_valid &&
      resultsDoc.controls.SWB4_066.stale_scene_revision_detected &&
      resultsDoc.controls.SWB4_066.slower_eligible_candidate_fallback_verified &&
      resultsDoc.controls.SWB4_067.verdict === "passed";

    process.exit(allOk ? 0 : 1);
  }

  if (opts.mode === "check") {
    const req = opts.check;
    if (req === "SWB4-065") {
      const res = measureReleaseLoaders(REPO_ROOT);
      console.log(JSON.stringify({ requirement: req, ...res }, null, 2));
      process.exit(res.verdict === "passed" ? 0 : 1);
    }

    if (req === "SWB4-067") {
      const backends = await loadMoonBitBackends(opts.buildDir);
      const probe = runStagingFeasibilityProbe(backends);
      console.log(JSON.stringify({ requirement: req, ...probe }, null, 2));
      process.exit(probe.verdict === "passed" ? 0 : 1);
    }

    // For SWB4-061, 062, 063, 066: run real live execution (fast sample count for check mode)
    const checkOpts = { ...opts, samples: Math.min(opts.samples, 7), warmup: Math.min(opts.warmup, 2) };
    const { resultsDoc, decisionDoc } = await runFullPhase0(checkOpts);

    if (req === "SWB4-061") {
      const c = resultsDoc.controls.SWB4_061;
      const ok =
        c.all_targets_equivalent &&
        c.scene_change_excluded &&
        c.skipped_target_excluded &&
        Object.values(c.comparator_negative_controls).every((x) => x.injected_divergence_detected);
      console.log(JSON.stringify({ requirement: req, verdict: ok ? "passed" : "failed", controls: c }, null, 2));
      process.exit(ok ? 0 : 1);
    }
    if (req === "SWB4-062") {
      const c = resultsDoc.controls.SWB4_062;
      const pinCheck = verifyDiskPhase0TelemetryPins(REPO_ROOT);
      const ok =
        c.all_kernels_eligible &&
        c.faster_incorrect_candidate_refused &&
        c.faster_omitted_upload_candidate_refused &&
        c.slower_eligible_candidate_fallback_to_baseline.passed &&
        pinCheck.ok;
      console.log(JSON.stringify({ requirement: req, verdict: ok ? "passed" : "failed", controls: c, browser_telemetry_pin_check: pinCheck, selections: decisionDoc.kernel_decisions }, null, 2));
      process.exit(ok ? 0 : 1);
    }
    if (req === "SWB4-063") {
      const c = resultsDoc.controls.SWB4_063;
      const ok = c.all_staging_receipts_valid && c.omitted_upload_path_detected;
      console.log(JSON.stringify({ requirement: req, verdict: ok ? "passed" : "failed", controls: c }, null, 2));
      process.exit(ok ? 0 : 1);
    }
    if (req === "SWB4-066") {
      // Validate live receipt, on-disk phase0-bench-results.json, AND phase0-decision.json telemetry digest pins
      const c = resultsDoc.controls.SWB4_066;
      const diskPath = path.join(__dirname, "phase0-bench-results.json");
      let diskCheck = { present: false, ok: false, errors: ["Missing libs/jenevelle/v4_bench/phase0-bench-results.json"] };
      if (fs.existsSync(diskPath)) {
        const diskDoc = JSON.parse(fs.readFileSync(diskPath, "utf8"));
        const v = validateQualifiedReceipt(diskDoc, computeSourceDigest(), computeFixtureDigests(), REPO_ROOT);
        diskCheck = { present: true, ok: v.ok, errors: v.errors };
      }
      const pinCheck = verifyDiskPhase0TelemetryPins(REPO_ROOT);
      const ok =
        c.qualified_receipt_valid &&
        c.stale_scene_revision_detected &&
        c.stale_browser_telemetry_ref_detected &&
        c.slower_eligible_candidate_fallback_verified &&
        diskCheck.ok &&
        pinCheck.ok;
      console.log(JSON.stringify({ requirement: req, verdict: ok ? "passed" : "failed", live: c, on_disk: diskCheck, browser_telemetry_pin_check: pinCheck }, null, 2));
      process.exit(ok ? 0 : 1);
    }

    console.error(`Unknown check requirement: ${req}`);
    process.exit(64);
  }
}

if (process.argv[1] && path.resolve(process.argv[1]) === __filename) {
  main().catch((err) => {
    console.error(err);
    process.exit(1);
  });
}
