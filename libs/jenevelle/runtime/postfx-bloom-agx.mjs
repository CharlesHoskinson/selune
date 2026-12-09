// Jenevelle v6 WebGL2 Linear HDR & Composable Post-Processing Pipeline:
// - 4x MSAA RGBA16F HDR FBO + DEPTH24_STENCIL8 (auto-clamped to GPU MAX_SAMPLES, graceful fallback)
// - Strict RGBA8 LDR bloom refusal (SWB6-056): zero bloom draws execute when float color targets are unavailable
// - 4-level Multi-Mip Linear HDR Bloom Pyramid with selective emitter masking & Karis firefly clamp <= 6.0
// - MoonBit-validated composable post graph (SWB6-055, SWB6-063) & SHA-256 verified GLSL/WGSL shader bundle
// - Composable 3-pass SMAA (SWB6-057), TRAA velocity reprojection & cut/resize/disocclusion rejection (SWB6-058),
//   SSR with planar/env fallback (SWB6-059), DOF circle-of-confusion (SWB6-060), stable-ID silhouette outline
//   (SWB6-061), and 3D color LUT grading (SWB6-062)
// - Pinned Jenevelle v5_postfx AgX, ACESFilmic, Neutral, Reinhard, Cineon, Linear tonemappers
// - Single IEC 61966-2-1 sRGB OETF -> Dedicated Post-Tonemap FXAA 3.11 Quality Pass (on by default) + 1-LSB dither.

import {
  emitPostfxBundle,
  loadPinnedShaderDigests,
  validatePostGraph,
  verifyAgainstPinnedManifest,
  verifyShaderDigest,
} from "./moonbit-bridge.mjs";

export const SMAA_AREATEX_WIDTH = 160;
export const SMAA_AREATEX_HEIGHT = 560;
export const SMAA_AREATEX_MAX_DISTANCE = 16;
export const SMAA_AREATEX_MAX_DISTANCE_DIAG = 20;
export const SMAA_SEARCHTEX_WIDTH = 66;
export const SMAA_SEARCHTEX_HEIGHT = 33;

const SMAA_SUBSAMPLE_OFFSETS = Object.freeze([0.0, 0.25, -0.25, 0.125, -0.125, 0.375, -0.375]);

// Exact signed trapezoid integration of segment (x1, y1) -> (x2, y2) over unit pixel interval [-0.5, 0.5].
// Returns [posArea (above y=0), negArea (below y=0)], both >= 0.
function smaaAreaSegment(x1, y1, x2, y2) {
  if (x2 <= -0.5 || x1 >= 0.5 || x2 <= x1 + 1e-9) return [0.0, 0.0];
  const a = Math.max(-0.5, x1);
  const b = Math.min(0.5, x2);
  const span = x2 - x1;
  const ya = y1 + ((y2 - y1) * (a - x1)) / span;
  const yb = y1 + ((y2 - y1) * (b - x1)) / span;

  if ((ya >= 0.0 && yb >= 0.0) || (ya <= 0.0 && yb <= 0.0)) {
    const area = 0.5 * (Math.abs(ya) + Math.abs(yb)) * (b - a);
    return ya + yb >= 0.0 ? [area, 0.0] : [0.0, area];
  }
  const xz = a + ((-ya) * (b - a)) / (yb - ya);
  const a1 = 0.5 * Math.abs(ya) * (xz - a);
  const a2 = 0.5 * Math.abs(yb) * (b - xz);
  return ya > 0.0 ? [a1, a2] : [a2, a1];
}

function smaaSmoothArea(a) {
  return [
    a[0] > 0.0 ? Math.sqrt(Math.min(0.5, a[0]) * 2.0) * 0.5 : 0.0,
    a[1] > 0.0 ? Math.sqrt(Math.min(0.5, a[1]) * 2.0) * 0.5 : 0.0,
  ];
}

function smaaAdd2(a, b) {
  return [a[0] + b[0], a[1] + b[1]];
}

// Exact Jimenez SMAA orthogonal crossing-edge area function for pattern (p1, p2) in {0, 1, 3, 4}^2.
// Channel mapping matches MoonBit `smaa_blend_weights` (+0.25 sample offset):
//   0: none, 1: top/next pixel (+0.5), 3: bottom/current pixel (-0.5), 4: both sides.
function smaaAreaOrthoPattern(dLeft, dRight, p1, p2, offset) {
  const xL = -dLeft - 0.5;
  const xR = dRight + 0.5;
  const xMid = 0.5 * (xL + xR);

  if (p1 === 0 && p2 === 0) return [0.0, 0.0];
  if (p1 === 4 && p2 === 4) return [0.0, 0.0];

  if (p1 === 1 && p2 === 0) return smaaSmoothArea(smaaAreaSegment(xL, 0.5 + offset, xR, offset));
  if (p1 === 3 && p2 === 0) return smaaSmoothArea(smaaAreaSegment(xL, -0.5 + offset, xR, offset));
  if (p1 === 0 && p2 === 1) return smaaSmoothArea(smaaAreaSegment(xL, offset, xR, 0.5 + offset));
  if (p1 === 0 && p2 === 3) return smaaSmoothArea(smaaAreaSegment(xL, offset, xR, -0.5 + offset));

  if (p1 === 1 && p2 === 3) return smaaAreaSegment(xL, 0.5 + offset, xR, -0.5 + offset);
  if (p1 === 3 && p2 === 1) return smaaAreaSegment(xL, -0.5 + offset, xR, 0.5 + offset);

  if (p1 === 1 && p2 === 1) {
    return smaaSmoothArea(
      smaaAdd2(
        smaaAreaSegment(xL, 0.5 + offset, xMid, offset),
        smaaAreaSegment(xMid, offset, xR, 0.5 + offset),
      ),
    );
  }
  if (p1 === 3 && p2 === 3) {
    return smaaSmoothArea(
      smaaAdd2(
        smaaAreaSegment(xL, -0.5 + offset, xMid, offset),
        smaaAreaSegment(xMid, offset, xR, -0.5 + offset),
      ),
    );
  }
  if (p1 === 4 && p2 === 0) {
    return smaaAdd2(
      smaaSmoothArea(smaaAreaSegment(xL, 0.5 + offset, xMid, offset)),
      smaaSmoothArea(smaaAreaSegment(xL, -0.5 + offset, xMid, offset)),
    );
  }
  if (p1 === 0 && p2 === 4) {
    return smaaAdd2(
      smaaSmoothArea(smaaAreaSegment(xMid, offset, xR, 0.5 + offset)),
      smaaSmoothArea(smaaAreaSegment(xMid, offset, xR, -0.5 + offset)),
    );
  }
  if (p1 === 4 && p2 === 1) {
    return smaaAdd2(
      smaaAreaSegment(xL, -0.5 + offset, xR, 0.5 + offset),
      smaaSmoothArea(smaaAreaSegment(xL, 0.5 + offset, xMid, offset)),
    );
  }
  if (p1 === 4 && p2 === 3) {
    return smaaAdd2(
      smaaAreaSegment(xL, 0.5 + offset, xR, -0.5 + offset),
      smaaSmoothArea(smaaAreaSegment(xL, -0.5 + offset, xMid, offset)),
    );
  }
  if (p1 === 1 && p2 === 4) {
    return smaaAdd2(
      smaaAreaSegment(xL, 0.5 + offset, xR, -0.5 + offset),
      smaaSmoothArea(smaaAreaSegment(xMid, offset, xR, 0.5 + offset)),
    );
  }
  if (p1 === 3 && p2 === 4) {
    return smaaAdd2(
      smaaAreaSegment(xL, -0.5 + offset, xR, 0.5 + offset),
      smaaSmoothArea(smaaAreaSegment(xMid, offset, xR, -0.5 + offset)),
    );
  }
  return [0.0, 0.0];
}

function smaaAreaOrtho(dLeft, dRight, e1, e2, offset) {
  if (e1 === 2 && e2 === 2) {
    const a = smaaAreaOrthoPattern(dLeft, dRight, 1, 1, offset);
    const b = smaaAreaOrthoPattern(dLeft, dRight, 1, 3, offset);
    const c = smaaAreaOrthoPattern(dLeft, dRight, 3, 1, offset);
    const d = smaaAreaOrthoPattern(dLeft, dRight, 3, 3, offset);
    return [(a[0] + b[0] + c[0] + d[0]) * 0.25, (a[1] + b[1] + c[1] + d[1]) * 0.25];
  }
  if (e1 === 2) {
    const a = smaaAreaOrthoPattern(dLeft, dRight, 1, e2, offset);
    const b = smaaAreaOrthoPattern(dLeft, dRight, 3, e2, offset);
    return [(a[0] + b[0]) * 0.5, (a[1] + b[1]) * 0.5];
  }
  if (e2 === 2) {
    const a = smaaAreaOrthoPattern(dLeft, dRight, e1, 1, offset);
    const b = smaaAreaOrthoPattern(dLeft, dRight, e1, 3, offset);
    return [(a[0] + b[0]) * 0.5, (a[1] + b[1]) * 0.5];
  }
  return smaaAreaOrthoPattern(dLeft, dRight, e1, e2, offset);
}

// Signed coverage of unit square [px, px+1] x [py, py+1] on the positive side of line p1->p2.
function smaaDiagBoxCoverage(p1x, p1y, p2x, p2y, px, py) {
  const dx = p2x - p1x;
  const dy = p2y - p1y;
  const len = Math.hypot(dx, dy);
  if (len < 1e-8) return 0.0;
  // Normal pointing to +side of diagonal
  const nx = -dy / len;
  const ny = dx / len;
  // Clip unit square polygon against half-space (x - p1x)*nx + (y - p1y)*ny >= 0 (Sutherland-Hodgman)
  let poly = [
    [px, py],
    [px + 1.0, py],
    [px + 1.0, py + 1.0],
    [px, py + 1.0],
  ];
  const clipped = [];
  for (let i = 0; i < poly.length; i += 1) {
    const a = poly[i];
    const b = poly[(i + 1) % poly.length];
    const da = (a[0] - p1x) * nx + (a[1] - p1y) * ny;
    const db = (b[0] - p1x) * nx + (b[1] - p1y) * ny;
    if (da >= 0.0) clipped.push(a);
    if ((da >= 0.0 && db < 0.0) || (da < 0.0 && db >= 0.0)) {
      const t = da / (da - db);
      clipped.push([a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t]);
    }
  }
  if (clipped.length < 3) return 0.0;
  let area2 = 0.0;
  for (let i = 0; i < clipped.length; i += 1) {
    const a = clipped[i];
    const b = clipped[(i + 1) % clipped.length];
    area2 += a[0] * b[1] - b[0] * a[1];
  }
  return Math.max(0.0, Math.min(1.0, Math.abs(area2) * 0.5));
}

// Exact Jimenez SMAA diagonal crossing-edge area function for (e1, e2) in {0, 1, 2, 3}^2.
function smaaAreaDiag(d1, d2, e1, e2, offset) {
  const total = d1 + d2;
  if (total <= 0 && e1 === 0 && e2 === 0) return [0.0, 0.0];
  if (e1 === 0 && e2 === 0) return [0.0, 0.0];
  if (e1 === 3 && e2 === 3) return [0.0, 0.0];

  const end1 =
    e1 === 0 ? [0.0, 0.0] : e1 === 1 ? [0.0, 1.0] : e1 === 2 ? [1.0, 0.0] : [1.0, 1.0];
  const end2 =
    e2 === 0 ? [0.0, 0.0] : e2 === 1 ? [0.0, 1.0] : e2 === 2 ? [1.0, 0.0] : [1.0, 1.0];

  const p1x = -d1 + end1[0] + offset;
  const p1y = -d1 + end1[1] - offset;
  const p2x = d2 + 1.0 + end2[0] + offset;
  const p2y = d2 + 1.0 + end2[1] - offset;

  const covA = smaaDiagBoxCoverage(p1x, p1y, p2x, p2y, 0.0, 0.0);
  const covB = smaaDiagBoxCoverage(p2x, p2y, p1x, p1y, 0.0, 0.0);
  // Diagonal blend weights are symmetric sub-pixel areas in [0, 0.5] per side
  const a1 = Math.max(0.0, Math.min(1.0, 1.0 - covA));
  const a2 = Math.max(0.0, Math.min(1.0, 1.0 - covB));
  return [
    e1 === 1 || e2 === 2 ? Math.min(0.5, a1 * 0.5) : Math.min(0.5, covA * 0.5),
    e1 === 2 || e2 === 1 ? Math.min(0.5, a2 * 0.5) : Math.min(0.5, covB * 0.5),
  ];
}

/**
 * Generate the exact analytic Jimenez SMAA 1x AreaTex (160x560 RG8):
 * - Columns [0..79]: orthogonal crossing-edge area integration (5x5 tiles of 16x16 x 7 subtextures)
 * - Columns [80..159]: diagonal crossing-edge area integration (4x4 tiles of 20x20 x 7 subtextures)
 * Zero external network downloads, 100% deterministic and offline `file://` safe.
 */
export function generateSmaaAreaTexData() {
  const width = SMAA_AREATEX_WIDTH;
  const height = SMAA_AREATEX_HEIGHT;
  const data = new Uint8Array(width * height * 2);

  for (let sub = 0; sub < SMAA_SUBSAMPLE_OFFSETS.length; sub += 1) {
    const offset = SMAA_SUBSAMPLE_OFFSETS[sub];
    const subBaseY = sub * 80;

    // Left half [0..79]: orthogonal crossing-edge area (5x5 grid of 16x16)
    for (let e2 = 0; e2 < 5; e2 += 1) {
      for (let e1 = 0; e1 < 5; e1 += 1) {
        for (let ly = 0; ly < SMAA_AREATEX_MAX_DISTANCE; ly += 1) {
          const dRight = ly * ly;
          const y = subBaseY + e2 * SMAA_AREATEX_MAX_DISTANCE + ly;
          for (let lx = 0; lx < SMAA_AREATEX_MAX_DISTANCE; lx += 1) {
            const dLeft = lx * lx;
            const x = e1 * SMAA_AREATEX_MAX_DISTANCE + lx;
            const [ar, ag] = smaaAreaOrtho(dLeft, dRight, e1, e2, offset);
            const idx = (y * width + x) * 2;
            data[idx] = Math.round(Math.max(0.0, Math.min(1.0, ar)) * 255);
            data[idx + 1] = Math.round(Math.max(0.0, Math.min(1.0, ag)) * 255);
          }
        }
      }
    }

    // Right half [80..159]: diagonal crossing-edge area (4x4 grid of 20x20)
    for (let e2 = 0; e2 < 4; e2 += 1) {
      for (let e1 = 0; e1 < 4; e1 += 1) {
        for (let d2 = 0; d2 < SMAA_AREATEX_MAX_DISTANCE_DIAG; d2 += 1) {
          const y = subBaseY + e2 * SMAA_AREATEX_MAX_DISTANCE_DIAG + d2;
          for (let d1 = 0; d1 < SMAA_AREATEX_MAX_DISTANCE_DIAG; d1 += 1) {
            const x = 80 + e1 * SMAA_AREATEX_MAX_DISTANCE_DIAG + d1;
            const [ar, ag] = smaaAreaDiag(d1, d2, e1, e2, offset);
            const idx = (y * width + x) * 2;
            data[idx] = Math.round(Math.max(0.0, Math.min(1.0, ar)) * 255);
            data[idx + 1] = Math.round(Math.max(0.0, Math.min(1.0, ag)) * 255);
          }
        }
      }
    }
  }

  return { width, height, format: "RG8", channels: 2, data };
}

/**
 * Generate the exact Jimenez SMAA 1x SearchTex (66x33 R8) 4-bit edge pattern step-offset LUT.
 * Matches `smaa_search_length(e, bias)` in MoonBit `smaa_blend_weights`:
 *   coord = (vec2(0.5, -1.0) * e + vec2(bias, 1.0)) * vec2(64/66, 16/33) + vec2(0.5/66, 0.5/33)
 *   returns 255.0 * tex.r  (exact integer step offsets strictly in {0, 1, 2}).
 */
export function generateSmaaSearchTexData() {
  const width = SMAA_SEARCHTEX_WIDTH;
  const height = SMAA_SEARCHTEX_HEIGHT;
  const data = new Uint8Array(width * height);

  // Enumerate all 16 4-bit crossing-edge bilinear values f(c0,c1,c2,c3) * 32 in [0..32]
  // and all 4 2-bit main-edge bilinear values (1 - g(t0,t1)) * 16 in [0..16].
  const crossPatterns = [];
  for (let mask = 0; mask < 16; mask += 1) {
    const c0 = (mask >> 3) & 1;
    const c1 = (mask >> 2) & 1;
    const c2 = (mask >> 1) & 1;
    const c3 = mask & 1;
    const bx = 0.875 * (0.75 * c0 + 0.25 * c1) + 0.125 * (0.75 * c2 + 0.25 * c3);
    crossPatterns.push({ cx: Math.round(bx * 32), c0, c1, c2, c3 });
  }
  const topPatterns = [
    { ty: 16, t0: 0, t1: 0 }, // e.g = 0.00
    { ty: 12, t0: 0, t1: 1 }, // e.g = 0.25
    { ty: 4, t0: 1, t1: 0 },  // e.g = 0.75
    { ty: 0, t0: 1, t1: 1 },  // e.g = 1.00
  ];

  function deltaLeft(cp, tp) {
    let d = 0;
    if (tp.t1 === 1) d += 1;
    if (d === 1 && tp.t0 === 1 && cp.c1 === 0 && cp.c3 === 0) d += 1;
    return d;
  }

  function deltaRight(cp, tp) {
    let d = 0;
    if (tp.t0 === 1) d += 1;
    if (d === 1 && tp.t1 === 1 && cp.c1 === 0 && cp.c3 === 0) d += 1;
    return d;
  }

  // Fill every cell in rows [0..16] by nearest exact 4-bit x 2-bit Jimenez bilinear pattern.
  for (let y = 0; y <= 16; y += 1) {
    let bestTop = topPatterns[0];
    let bestDy = Infinity;
    for (const tp of topPatterns) {
      const dy = Math.abs(y - tp.ty);
      if (dy < bestDy) {
        bestDy = dy;
        bestTop = tp;
      }
    }

    for (let x = 0; x < width; x += 1) {
      const isRightHalf = x >= 33 || (x === 32 && y >= 3);
      const localX = isRightHalf ? Math.min(32, Math.max(0, x - 32)) : x;
      let bestCross = crossPatterns[0];
      let bestDx = Infinity;
      for (const cp of crossPatterns) {
        const dx = Math.abs(localX - cp.cx);
        if (dx < bestDx) {
          bestDx = dx;
          bestCross = cp;
        }
      }
      data[y * width + x] = isRightHalf
        ? deltaRight(bestCross, bestTop)
        : deltaLeft(bestCross, bestTop);
    }
  }

  // Clamp padding rows [17..32] to row 16 (all zeros: no main edge).
  for (let y = 17; y < height; y += 1) {
    data.copyWithin(y * width, 16 * width, 17 * width);
  }

  return { width, height, format: "R8", channels: 1, data };
}

/**
 * Verify a PostFX shader source strictly against the external build-time pinned manifest
 * (`loadPinnedShaderDigests()`), never self-hashing.
 */
export function verifyPostfxVariantAgainstManifest(
  variantId,
  backend,
  source,
  { hdrEnabled = true, formatCode = 1, manifest = null } = {},
) {
  const activeManifest = manifest || loadPinnedShaderDigests();
  const opts = {
    key: variantId,
    backend,
    source,
    profile: hdrEnabled ? "hdr" : "ldr",
    manifest: activeManifest,
  };
  if (variantId === "output_tonemap" && (hdrEnabled || (formatCode | 0) >= 3)) {
    opts.formatCode = formatCode | 0;
  }
  return verifyAgainstPinnedManifest(opts);
}

const TONEMAP_MODES = Object.freeze({
  AgX: 0,
  agx: 0,
  ACESFilmic: 1,
  acesfilmic: 1,
  ACES: 1,
  Neutral: 2,
  neutral: 2,
  Reinhard: 3,
  reinhard: 3,
  Cineon: 4,
  cineon: 4,
  Linear: 5,
  linear: 5,
});

export function resolveTonemapModeId(name) {
  if (typeof name === "number" && Number.isInteger(name) && name >= 0 && name <= 5) {
    return name;
  }
  const key = String(name || "AgX").trim();
  return TONEMAP_MODES[key] !== undefined ? TONEMAP_MODES[key] : 0;
}

function tonemapIdToMoonbitFormatCode(tonemapId, isHdr) {
  if (!isHdr) return 2;
  switch (tonemapId) {
    case 1:
      return 5; // WebGL2 HDR ACESFilmic
    case 2:
      return 6; // WebGL2 HDR Neutral
    case 3:
      return 7; // Reinhard
    case 4:
      return 8; // Cineon
    case 5:
      return 9; // Linear
    case 0:
    default:
      return 1; // WebGL2 HDR AgX
  }
}

export class PostGraphValidationError extends Error {
  constructor(message, { code = "INVALID_POST_GRAPH", refusal = null } = {}) {
    super(message);
    this.name = "PostGraphValidationError";
    this.code = code;
    this.refusal = refusal;
    this.gpuTargetsAllocated = 0;
    this.gpuCallsIssued = 0;
  }
}

export class PostFxDigestError extends Error {
  constructor(message, { variantId = "", expectedSha256 = "", language = "glsl" } = {}) {
    super(message);
    this.name = "PostFxDigestError";
    this.code = "SHADER_DIGEST_MISMATCH";
    this.variantId = variantId;
    this.expectedSha256 = expectedSha256;
    this.language = language;
    this.gpuCallsIssued = 0;
  }
}

export const SMAA_PASS_SEQUENCE = Object.freeze([
  "smaa_edge_detect",
  "smaa_blend_weights",
  "smaa_neighborhood_blend",
]);

function halton(index, base) {
  let result = 0;
  let f = 1 / base;
  let i = index;
  while (i > 0) {
    result += f * (i % base);
    i = Math.floor(i / base);
    f /= base;
  }
  return result;
}

export const HALTON_2_3_SEQUENCE = Object.freeze(
  Array.from({ length: 16 }, (_, idx) =>
    Object.freeze([halton(idx + 1, 2) - 0.5, halton(idx + 1, 3) - 0.5]),
  ),
);

/**
 * Compute deterministic Halton(2, 3) subpixel jitter offsets in both pixel space and NDC
 * for shared propagation across opaque, transmission, and reflection passes (`SWB6-058`, `SWB6-063`).
 */
export function computeHaltonJitter(frameIndex, width, height) {
  const w = Math.max(1, width | 0);
  const h = Math.max(1, height | 0);
  const idx = ((frameIndex | 0) % HALTON_2_3_SEQUENCE.length + HALTON_2_3_SEQUENCE.length) %
    HALTON_2_3_SEQUENCE.length;
  const [px, py] = HALTON_2_3_SEQUENCE[idx];
  return {
    frameIndex: frameIndex | 0,
    sampleIndex: idx,
    pixelOffset: [px, py],
    ndcOffset: [(px * 2.0) / w, (py * 2.0) / h],
  };
}

/**
 * Pure configuration builders for every composable PostFX pass (`SWB6-056..062`).
 */
export function createSelectiveBloomConfig(opts = {}) {
  return {
    enabled: opts.enabled !== false,
    intensity: opts.intensity ?? 0.24,
    threshold: opts.threshold ?? 1.05,
    knee: opts.knee ?? 0.35,
    maxLuminance: Math.min(6.0, Math.max(0.5, opts.maxLuminance ?? 6.0)),
    selectiveMask: opts.selectiveMask ?? false,
    maskTexture: opts.maskTexture || null,
    maskThreshold: opts.maskThreshold ?? 0.5,
  };
}

export function createSmaaConfig(opts = {}) {
  return {
    enabled: opts.enabled !== false,
    edgeThreshold: opts.edgeThreshold ?? 0.1,
    maxSearchSteps: opts.maxSearchSteps ?? 16,
    maxSearchStepsDiag: opts.maxSearchStepsDiag ?? 8,
    cornerRounding: opts.cornerRounding ?? 25,
    passes: SMAA_PASS_SEQUENCE,
  };
}

export function createTraaConfig(opts = {}) {
  return {
    enabled: opts.enabled !== false,
    blendFactor: Math.max(0.0, Math.min(0.97, opts.blendFactor ?? 0.9)),
    clampGamma: Math.max(0.5, Math.min(3.0, opts.clampGamma ?? 1.25)),
    disocclusionDepthThreshold: Math.max(0.0001, opts.disocclusionDepthThreshold ?? 0.02),
    velocityTexture: opts.velocityTexture || null,
    depthTexture: opts.depthTexture || null,
    cameraCut: Boolean(opts.cameraCut),
  };
}

export function createSsrConfig(opts = {}) {
  return {
    enabled: Boolean(opts.enabled),
    maxSteps: Math.max(4, Math.min(64, (opts.maxSteps ?? 32) | 0)),
    thickness: Math.max(0.001, opts.thickness ?? 0.12),
    maxDistance: Math.max(0.5, opts.maxDistance ?? 24.0),
    edgeFade: Math.max(0.01, Math.min(0.5, opts.edgeFade ?? 0.15)),
    fallbackMode: opts.fallbackMode === "planar" ? "planar" : "environment",
    fallbackTexture: opts.fallbackTexture || opts.planarTexture || null,
    depthTexture: opts.depthTexture || null,
    normalTexture: opts.normalTexture || null,
    projInfo: opts.projInfo || [1.0, 1.0, 0.1, 100.0],
  };
}

export function createDofConfig(opts = {}) {
  return {
    enabled: Boolean(opts.enabled),
    focusDistance: Math.max(0.05, opts.focusDistance ?? 4.0),
    focalLength: Math.max(0.005, opts.focalLength ?? 0.05),
    fStop: Math.max(0.7, opts.fStop ?? 2.8),
    maxBlurRadiusPx: Math.max(1.0, Math.min(32.0, opts.maxBlurRadiusPx ?? 10.0)),
    nearZ: Math.max(0.001, opts.nearZ ?? 0.1),
    farZ: Math.max(1.0, opts.farZ ?? 100.0),
    depthTexture: opts.depthTexture || null,
  };
}

/**
 * Signed Circle-of-Confusion diameter in pixels (`SWB6-060`):
 * negative in foreground (< focusDistance), 0 at focal plane, positive in background.
 */
export function computeCircleOfConfusion(linearDepth, opts = {}) {
  const focus = Math.max(0.05, opts.focusDistance ?? 4.0);
  const focalLength = Math.max(0.005, opts.focalLength ?? 0.05);
  const fStop = Math.max(0.7, opts.fStop ?? 2.8);
  const maxBlur = Math.max(1.0, opts.maxBlurRadiusPx ?? 10.0);
  const d = Math.max(1e-4, linearDepth);
  const aperture = focalLength / fStop;
  const raw = ((d - focus) / d) * (aperture * 200.0);
  return Math.max(-maxBlur, Math.min(maxBlur, raw));
}

export function createOutlineConfig(opts = {}) {
  return {
    enabled: Boolean(opts.enabled),
    selectedId: opts.selectedId ?? 1,
    borderWidthPx: Math.max(1, Math.min(8, (opts.borderWidthPx ?? 2) | 0)),
    color: Array.isArray(opts.color) && opts.color.length >= 4
      ? [opts.color[0], opts.color[1], opts.color[2], opts.color[3]]
      : [1.0, 0.72, 0.18, 1.0],
    idTexture: opts.idTexture || null,
    depthTexture: opts.depthTexture || null,
  };
}

export function createLut3dConfig(opts = {}) {
  return {
    enabled: Boolean(opts.enabled),
    size: Math.max(2, Math.min(64, (opts.size ?? 16) | 0)),
    domain: opts.domain === "scene_linear_hdr" ? "scene_linear_hdr" : "display_linear_srgb",
    intensity: Math.max(0.0, Math.min(1.0, opts.intensity ?? 1.0)),
    texture: opts.texture || null,
    data: opts.data || null,
  };
}

/**
 * Generate an identity 3D color LUT (`RGBA8` `Uint8Array`, `size^3 * 4` bytes) (`SWB6-062`).
 */
export function createIdentityLut3dData(size = 16) {
  const n = Math.max(2, size | 0);
  const out = new Uint8Array(n * n * n * 4);
  const inv = 255 / (n - 1);
  let idx = 0;
  for (let b = 0; b < n; b += 1) {
    for (let g = 0; g < n; g += 1) {
      for (let r = 0; r < n; r += 1) {
        out[idx++] = Math.round(r * inv);
        out[idx++] = Math.round(g * inv);
        out[idx++] = Math.round(b * inv);
        out[idx++] = 255;
      }
    }
  }
  return out;
}

/**
 * Upload an `RGBA8` or `RGBA32F` 3D LUT into a WebGL2 `TEXTURE_3D` with linear clamp-to-edge filtering.
 */
export function createColorLut3DTexture(gl, data, size = 16) {
  const n = Math.max(2, size | 0);
  const tex = gl.createTexture();
  gl.bindTexture(gl.TEXTURE_3D, tex);
  gl.pixelStorei(gl.UNPACK_ALIGNMENT, 1);
  const isFloat = data instanceof Float32Array;
  gl.texImage3D(
    gl.TEXTURE_3D,
    0,
    isFloat ? gl.RGBA16F : gl.RGBA8,
    n,
    n,
    n,
    0,
    gl.RGBA,
    isFloat ? gl.FLOAT : gl.UNSIGNED_BYTE,
    data,
  );
  gl.texParameteri(gl.TEXTURE_3D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
  gl.texParameteri(gl.TEXTURE_3D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
  gl.texParameteri(gl.TEXTURE_3D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
  gl.texParameteri(gl.TEXTURE_3D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
  gl.texParameteri(gl.TEXTURE_3D, gl.TEXTURE_WRAP_R, gl.CLAMP_TO_EDGE);
  gl.bindTexture(gl.TEXTURE_3D, null);
  return tex;
}

/**
 * Validate a composable post graph directly through MoonBit `validatePostGraph` (`SWB6-055`, `056`, `063`).
 * Refuses cycles, read-before-write hazards, same-pass attachment aliases, bloom-after-tonemap,
 * bloom-on-RGBA8, and double sRGB encode with zero GPU target allocations.
 */
export function validateComposablePostGraph(graphDesc) {
  const res = validatePostGraph(graphDesc);
  if (!res || !res.ok) {
    return {
      ok: false,
      code: (res && res.code) || "INVALID_POST_GRAPH",
      error: (res && (res.error || res.reason)) || "MoonBit post graph validation refused graph",
      refusal: {
        code: (res && res.code) || "INVALID_POST_GRAPH",
        reason: (res && (res.error || res.reason)) || "Post graph rejected",
      },
      bloomDrawCount: 0,
      gpuTargetsAllocated: 0,
    };
  }
  return res;
}

/**
 * Retrieve paired GLSL ES 3.00 and WGSL PostFX shaders + pinned SHA-256 digests directly from
 * MoonBit `emitPostfxBundle`, verifying every emitted shader strictly against the external
 * build-time pinned digest manifest (`verifyAgainstPinnedManifest`, never self-hashing).
 */
export function getEmittedPostfxShaders({
  hdrEnabled = true,
  formatCode = 1,
  verifyDigests = true,
  manifest = null,
} = {}) {
  const isHdr = Boolean(hdrEnabled);
  const fc = formatCode | 0;
  const bundle = emitPostfxBundle({
    hdrEnabled: isHdr,
    formatCode: fc,
  });
  if (!bundle || !bundle.ok) {
    return {
      ok: false,
      code: (bundle && bundle.code) || "POSTFX_BUNDLE_ERROR",
      error: (bundle && bundle.error) || "MoonBit emitPostfxBundle failed",
      variants: [],
      shaders: {},
      allDigestsVerified: false,
      pinnedVerification: false,
    };
  }

  const activeManifest = manifest || loadPinnedShaderDigests();
  let verifiedCount = 0;
  if (verifyDigests && Array.isArray(bundle.variants)) {
    for (const v of bundle.variants) {
      const glslPinned = verifyPostfxVariantAgainstManifest(v.variantId, "glsl", v.glslSource, {
        hdrEnabled: isHdr,
        formatCode: fc,
        manifest: activeManifest,
      });
      if (!glslPinned || !glslPinned.ok || !glslPinned.valid) {
        throw new PostFxDigestError(
          `External pinned manifest verification failed for PostFX GLSL variant "${v.variantId}" (${(glslPinned && glslPinned.code) || "MISMATCH"})`,
          {
            variantId: v.variantId,
            expectedSha256: (glslPinned && glslPinned.expectedSha256) || v.glslSha256,
            language: "glsl",
          },
        );
      }
      const wgslPinned = verifyPostfxVariantAgainstManifest(v.variantId, "wgsl", v.wgslSource, {
        hdrEnabled: isHdr,
        formatCode: fc,
        manifest: activeManifest,
      });
      if (!wgslPinned || !wgslPinned.ok || !wgslPinned.valid) {
        throw new PostFxDigestError(
          `External pinned manifest verification failed for PostFX WGSL variant "${v.variantId}" (${(wgslPinned && wgslPinned.code) || "MISMATCH"})`,
          {
            variantId: v.variantId,
            expectedSha256: (wgslPinned && wgslPinned.expectedSha256) || v.wgslSha256,
            language: "wgsl",
          },
        );
      }
      // Cross-check emitted digest metadata matches the pinned manifest digest.
      const glslMeta = verifyShaderDigest({
        source: v.glslSource,
        expectedSha256: glslPinned.expectedSha256,
      });
      if (!glslMeta || !glslMeta.ok || !glslMeta.valid) {
        throw new PostFxDigestError(
          `MoonBit PostFX GLSL digest cross-check failed for variant "${v.variantId}"`,
          { variantId: v.variantId, expectedSha256: glslPinned.expectedSha256, language: "glsl" },
        );
      }
      verifiedCount += 1;
    }
  }

  return {
    ...bundle,
    allDigestsVerified: true,
    pinnedVerification: true,
    manifestAbiDigest: activeManifest.abiDigest,
    manifestBridgeSha256: activeManifest.bridgeSha256,
    verifiedCount,
  };
}

const FULLSCREEN_VS = `#version 300 es
precision highp float;
out vec2 v_uv;
void main() {
  vec2 corners[6] = vec2[6](
    vec2(0.0, 0.0), vec2(1.0, 0.0), vec2(0.0, 1.0),
    vec2(0.0, 1.0), vec2(1.0, 0.0), vec2(1.0, 1.0)
  );
  vec2 c = corners[gl_VertexID];
  gl_Position = vec4(c.x * 2.0 - 1.0, 1.0 - c.y * 2.0, 0.0, 1.0);
  v_uv = c;
}
`;

// Jenevelle v5_postfx bright-pass extraction with optional selective emitter mask (SWB6-056)
// and 4-tap Karis firefly suppression (clamp <= 6.0 default).
const BLOOM_BRIGHT_FS = `#version 300 es
precision highp float;
uniform sampler2D u_hdr_color;
uniform sampler2D u_bloom_mask;
uniform vec2 u_src_texel;
uniform vec4 u_bloom_params; // (threshold, knee, maxLum, selectiveMode: 0=off, 1=alpha, 2=maskTex)
in vec2 v_uv;
out vec4 fragColor;

float luma(vec3 c) {
  return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

vec3 karisSample(vec2 uv, float maxLum, float selectiveMode) {
  vec4 raw = texture(u_hdr_color, uv);
  vec3 c = max(raw.rgb, vec3(0.0));
  if (selectiveMode > 1.5) {
    float m = clamp(texture(u_bloom_mask, uv).r, 0.0, 1.0);
    c *= step(0.5, m) * m;
  } else if (selectiveMode > 0.5) {
    c *= step(0.5, raw.a);
  }
  float l = luma(c);
  if (l > maxLum) {
    c *= (maxLum / l);
  }
  return c;
}

void main() {
  vec2 rt_uv = vec2(v_uv.x, 1.0 - v_uv.y);
  vec2 h = u_src_texel * 0.5;
  float maxLum = u_bloom_params.z;
  float selectiveMode = u_bloom_params.w;

  vec3 s0 = karisSample(rt_uv + vec2(-h.x, -h.y), maxLum, selectiveMode);
  vec3 s1 = karisSample(rt_uv + vec2( h.x, -h.y), maxLum, selectiveMode);
  vec3 s2 = karisSample(rt_uv + vec2(-h.x,  h.y), maxLum, selectiveMode);
  vec3 s3 = karisSample(rt_uv + vec2( h.x,  h.y), maxLum, selectiveMode);

  float w0 = 1.0 / (1.0 + luma(s0));
  float w1 = 1.0 / (1.0 + luma(s1));
  float w2 = 1.0 / (1.0 + luma(s2));
  float w3 = 1.0 / (1.0 + luma(s3));
  vec3 c = (s0 * w0 + s1 * w1 + s2 * w2 + s3 * w3) / max(w0 + w1 + w2 + w3, 1e-5);

  float lum = luma(c);
  float threshold = u_bloom_params.x;
  float knee = max(u_bloom_params.y, 0.001);
  float weight = smoothstep(threshold, threshold + knee, lum);
  fragColor = vec4(c * weight, 1.0);
}
`;

// Exact Jenevelle v5_postfx tonemappers + vignette + single IEC 61966-2-1 sRGB OETF.
// Writes perceptual sRGB luma into alpha for the post-tonemap FXAA 3.11 / SMAA pass.
const DISPLAY_TONEMAP_FS = `#version 300 es
precision highp float;
uniform sampler2D u_post_color;
uniform sampler2D u_bloom_color;
uniform float u_exposure;
uniform float u_bloom_intensity;
uniform float u_bloom_enabled;
uniform float u_vignette;
uniform float u_output_dither;
uniform int u_tonemap_mode;
in vec2 v_uv;
out vec4 fragColor;

vec3 rrt_odt_fit(vec3 v) {
  return (v * (v + 0.0245786) - 0.000090537) /
         (v * (0.983729 * v + 0.4329510) + 0.238081);
}

vec3 agx_contrast(vec3 x) {
  vec3 x2 = x * x;
  vec3 x4 = x2 * x2;
  return 15.5 * x4 * x2 - 40.14 * x4 * x + 31.96 * x4 -
         6.868 * x2 * x + 0.4298 * x2 + 0.1191 * x - 0.00232;
}

vec3 apply_tonemap(vec3 c, float exposure, int mode) {
  if (mode == 0) {
    // AgX (pinned Jenevelle v5_postfx)
    const mat3 s2r = mat3(
      vec3(0.6274, 0.0691, 0.0164),
      vec3(0.3293, 0.9195, 0.0880),
      vec3(0.0433, 0.0113, 0.8956)
    );
    const mat3 r2s = mat3(
      vec3(1.6605, -0.1246, -0.0182),
      vec3(-0.5876, 1.1329, -0.1006),
      vec3(-0.0728, -0.0083, 1.1187)
    );
    const mat3 inset = mat3(
      vec3(0.85662715, 0.13731897, 0.11189821),
      vec3(0.09512124, 0.76124199, 0.07679942),
      vec3(0.04825161, 0.10143904, 0.81130237)
    );
    const mat3 outset = mat3(
      vec3(1.12710058, -0.14132976, -0.14132976),
      vec3(-0.11060664, 1.15782370, -0.11060664),
      vec3(-0.01649394, -0.01649394, 1.25193641)
    );
    vec3 v = inset * (s2r * max(c * exposure, vec3(0.0)));
    v = clamp((log2(max(v, vec3(1e-10))) - (-12.47393)) / 16.499999, 0.0, 1.0);
    v = outset * agx_contrast(v);
    return clamp(r2s * pow(max(v, vec3(0.0)), vec3(2.2)), 0.0, 1.0);
  }
  if (mode == 1) {
    // ACESFilmic (pinned Jenevelle v5_postfx)
    const mat3 in_m = mat3(
      vec3(0.59719, 0.07600, 0.02840),
      vec3(0.35458, 0.90834, 0.13383),
      vec3(0.04823, 0.01566, 0.83777)
    );
    const mat3 out_m = mat3(
      vec3(1.60475, -0.10208, -0.00327),
      vec3(-0.53108, 1.10813, -0.07276),
      vec3(-0.07367, -0.00605, 1.07602)
    );
    return clamp(out_m * rrt_odt_fit(in_m * (max(c, vec3(0.0)) * (exposure / 0.6))), 0.0, 1.0);
  }
  if (mode == 2) {
    // Khronos PBR Neutral (pinned Jenevelle v5_postfx)
    vec3 v = max(c * exposure, vec3(0.0));
    float x = min(v.r, min(v.g, v.b));
    float off = x < 0.08 ? x - 6.25 * x * x : 0.04;
    v -= off;
    float peak = max(v.r, max(v.g, v.b));
    if (peak < 0.76) return clamp(v, 0.0, 1.0);
    float d = 0.24;
    float np = 1.0 - (d * d) / (peak + d - 0.76);
    v *= np / peak;
    float g = 1.0 - 1.0 / (0.15 * (peak - np) + 1.0);
    return clamp(mix(v, vec3(np), g), 0.0, 1.0);
  }
  if (mode == 3) {
    vec3 x = max(c * exposure, vec3(0.0));
    return clamp(x / (vec3(1.0) + x), 0.0, 1.0);
  }
  if (mode == 4) {
    vec3 x = max(c * exposure - 0.004, vec3(0.0));
    return pow(max((x * (6.2 * x + 0.5)) / (x * (6.2 * x + 1.7) + 0.06), vec3(0.0)), vec3(2.2));
  }
  return clamp(c * exposure, 0.0, 1.0);
}

vec3 linear_to_srgb(vec3 v) {
  vec3 x = clamp(v, 0.0, 1.0);
  return mix(
    pow(x, vec3(1.0 / 2.4)) * 1.055 - vec3(0.055),
    x * 12.92,
    vec3(lessThanEqual(x, vec3(0.0031308)))
  );
}

float ignDither(vec2 p) {
  return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715))));
}

void main() {
  vec2 rt_uv = vec2(v_uv.x, 1.0 - v_uv.y);
  vec3 hdr = texture(u_post_color, rt_uv).rgb;
  if (u_bloom_enabled > 0.5 && u_bloom_intensity > 0.0) {
    hdr += texture(u_bloom_color, rt_uv).rgb * u_bloom_intensity;
  }
  hdr = max(hdr, vec3(0.0));

  vec3 tm = apply_tonemap(hdr, u_exposure, u_tonemap_mode);
  if (u_vignette > 0.001) {
    vec2 centered = v_uv * 2.0 - 1.0;
    float vig = smoothstep(1.42, 0.36, length(centered));
    tm *= mix(1.0, vig, clamp(u_vignette, 0.0, 0.85));
  }

  vec3 srgb = linear_to_srgb(tm);
  if (u_output_dither > 0.5) {
    float d = (ignDither(gl_FragCoord.xy) + ignDither(gl_FragCoord.xy + vec2(17.0, 31.0)) - 1.0) / 255.0;
    fragColor = vec4(clamp(srgb + vec3(d), 0.0, 1.0), 1.0);
  } else {
    // Store perceptual sRGB luma in alpha for the dedicated post-tonemap FXAA 3.11 pass.
    float luma = dot(srgb, vec3(0.299, 0.587, 0.114));
    fragColor = vec4(srgb, luma);
  }
}
`;

function compileShader(gl, type, src, label) {
  const sh = gl.createShader(type);
  gl.shaderSource(sh, src);
  gl.compileShader(sh);
  if (!gl.getShaderParameter(sh, gl.COMPILE_STATUS)) {
    const log = gl.getShaderInfoLog(sh) || "unknown compile error";
    gl.deleteShader(sh);
    throw new Error(`PostFX shader compile error (${label}): ${log}`);
  }
  return sh;
}

function createProgram(gl, vsSrc, fsSrc, label) {
  const vs = compileShader(gl, gl.VERTEX_SHADER, vsSrc, `${label}:vs`);
  const fs = compileShader(gl, gl.FRAGMENT_SHADER, fsSrc, `${label}:fs`);
  const prog = gl.createProgram();
  gl.attachShader(prog, vs);
  gl.attachShader(prog, fs);
  gl.linkProgram(prog);
  gl.deleteShader(vs);
  gl.deleteShader(fs);
  if (!gl.getProgramParameter(prog, gl.LINK_STATUS)) {
    const log = gl.getProgramInfoLog(prog) || "unknown link error";
    gl.deleteProgram(prog);
    throw new Error(`PostFX program link error (${label}): ${log}`);
  }
  return prog;
}

function createColorTex(gl, width, height, internalFormat, format, type) {
  const tex = gl.createTexture();
  gl.bindTexture(gl.TEXTURE_2D, tex);
  gl.texImage2D(gl.TEXTURE_2D, 0, internalFormat, width, height, 0, format, type, null);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
  gl.bindTexture(gl.TEXTURE_2D, null);
  return tex;
}

function uploadSmaaAreaTex(gl) {
  const lut = generateSmaaAreaTexData();
  const hasRG8 = typeof gl.RG8 === "number" && typeof gl.RG === "number";
  const tex = gl.createTexture();
  gl.bindTexture(gl.TEXTURE_2D, tex);
  gl.pixelStorei(gl.UNPACK_ALIGNMENT, 1);
  if (hasRG8) {
    gl.texImage2D(
      gl.TEXTURE_2D,
      0,
      gl.RG8,
      lut.width,
      lut.height,
      0,
      gl.RG,
      gl.UNSIGNED_BYTE,
      lut.data,
    );
  } else {
    const rgba = new Uint8Array(lut.width * lut.height * 4);
    for (let i = 0, j = 0; i < lut.data.length; i += 2, j += 4) {
      rgba[j] = lut.data[i];
      rgba[j + 1] = lut.data[i + 1];
      rgba[j + 2] = 0;
      rgba[j + 3] = 255;
    }
    gl.texImage2D(
      gl.TEXTURE_2D,
      0,
      gl.RGBA8,
      lut.width,
      lut.height,
      0,
      gl.RGBA,
      gl.UNSIGNED_BYTE,
      rgba,
    );
  }
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
  gl.bindTexture(gl.TEXTURE_2D, null);
  return { tex, width: lut.width, height: lut.height, format: hasRG8 ? "RG8" : "RGBA8" };
}

function uploadSmaaSearchTex(gl) {
  const lut = generateSmaaSearchTexData();
  const hasR8 = typeof gl.R8 === "number" && typeof gl.RED === "number";
  const tex = gl.createTexture();
  gl.bindTexture(gl.TEXTURE_2D, tex);
  gl.pixelStorei(gl.UNPACK_ALIGNMENT, 1);
  if (hasR8) {
    gl.texImage2D(
      gl.TEXTURE_2D,
      0,
      gl.R8,
      lut.width,
      lut.height,
      0,
      gl.RED,
      gl.UNSIGNED_BYTE,
      lut.data,
    );
  } else {
    const rgba = new Uint8Array(lut.width * lut.height * 4);
    for (let i = 0, j = 0; i < lut.data.length; i += 1, j += 4) {
      rgba[j] = lut.data[i];
      rgba[j + 1] = 0;
      rgba[j + 2] = 0;
      rgba[j + 3] = 255;
    }
    gl.texImage2D(
      gl.TEXTURE_2D,
      0,
      gl.RGBA8,
      lut.width,
      lut.height,
      0,
      gl.RGBA,
      gl.UNSIGNED_BYTE,
      rgba,
    );
  }
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
  gl.bindTexture(gl.TEXTURE_2D, null);
  return { tex, width: lut.width, height: lut.height, format: hasR8 ? "R8" : "RGBA8" };
}

export class PostFxPipeline {
  constructor(gl, options = {}) {
    this.gl = gl;
    this.width = Math.max(1, options.width | 0);
    this.height = Math.max(1, options.height | 0);
    this.requestedMsaaSamples = Math.max(1, options.msaaSamples ?? 4);
    this.bloomLevelsCount = 4;

    const forceLdr =
      options.forceLdr === true ||
      options.colorFormat === "RGBA8" ||
      options.fboFormat === "RGBA8";
    const extColorFloat = forceLdr ? null : gl.getExtension("EXT_color_buffer_float");
    const extColorHalfFloat = forceLdr ? null : gl.getExtension("EXT_color_buffer_half_float");
    this.useHdr16f = Boolean(!forceLdr && (extColorFloat || extColorHalfFloat));
    this.isHdr = this.useHdr16f;
    this.hdrInternalFormat = this.useHdr16f ? gl.RGBA16F : gl.RGBA8;
    this.hdrType = this.useHdr16f ? gl.HALF_FLOAT : gl.UNSIGNED_BYTE;
    this.fboFormat = this.useHdr16f ? "RGBA16F" : "RGBA8";
    this.colorFormat = this.fboFormat;

    this.msaaSamples = 1;
    this.msaaFbo = null;
    this.msaaColorRb = null;
    this.msaaDepthRb = null;
    this.resolveFbo = null;
    this.resolveDepthRb = null;
    this.sceneTex = null;
    this.tonemapFbo = null;
    this.tonemapTex = null;
    this.bloomLevels = [];

    // Diagnostics & draw accounting (`SWB6-056`, `SWB6-057`, `SWB6-063`)
    this.lastBloomDrawCount = 0;
    this.lastSmaaDrawCount = 0;
    this.lastTraaDrawCount = 0;
    this.lastPassDrawCounts = {};
    this.lastTotalDrawCount = 0;
    this.lastDrawSummary = null;
    this.aaMode = options.aaMode || "fxaa";
    this.composableGraph = null;
    this.activeSchedule = null;
    this._emittedShaderCache = new Map();
    this._composableProgs = new Map();
    this._composableTargets = {};
    this._smaaLuts = null;
    this._fallback1x1Tex = null;
    this._white1x1Tex = null;
    this._ownedLut3dTex = null;
    this._pinnedManifest = options.manifest || loadPinnedShaderDigests();
    this._verifiedProgramDigests = new Map();

    // Shared temporal jitter & history rejection state (`SWB6-058`, `SWB6-063`)
    this.temporalState = {
      enabled: this.aaMode === "traa" || Boolean(options.temporalJitterEnabled),
      frameIndex: 0,
      sampleIndex: 0,
      pixelOffset: [0, 0],
      ndcOffset: [0, 0],
      prevPixelOffset: [0, 0],
      prevNdcOffset: [0, 0],
      historyValid: false,
      historyWidth: this.width,
      historyHeight: this.height,
      lastRejectionReason: "initial_frame",
      propagatedStages: ["opaque_scene", "transmission_copy", "ssr_reflection"],
    };

    this.emptyVao = gl.createVertexArray();

    // Verify MoonBit PostFX bundle against the external pinned manifest and compile
    // bloom pyramid (HDR only) and FXAA 3.11 directly from verified MoonBit shaders.
    const initialBundle = this.getEmittedPostShaders({
      hdrEnabled: this._isHdrColorActive(),
      tonemap: "AgX",
      verifyDigests: true,
    });
    if (!initialBundle || !initialBundle.ok || !initialBundle.allDigestsVerified) {
      throw new PostFxDigestError("Initial PostFX pinned manifest verification failed", {
        variantId: "bundle",
      });
    }

    if (this._isHdrColorActive()) {
      this.brightProg = this._getOrCompileEmittedPass("bloom_masked_bright").prog;
      this.downProg = this._getOrCompileEmittedPass("bloom_downsample").prog;
      this.blurProg = this._getOrCompileEmittedPass("bloom_separable_blur").prog;
      this.upProg = this._getOrCompileEmittedPass("bloom_upsample").prog;
    } else {
      this.brightProg = null;
      this.downProg = null;
      this.blurProg = null;
      this.upProg = null;
    }
    this.brightAlphaProg = null;
    // Composite display presentation (bloom combine + AgX/ACES/Neutral/Reinhard/Cineon/Linear + vignette + single sRGB OETF)
    this.displayProg = createProgram(gl, FULLSCREEN_VS, DISPLAY_TONEMAP_FS, "display_tonemap");
    this.fxaaProg = this._getOrCompileEmittedPass("fxaa_311_quality").prog;

    this.loc = {
      brightHdr: this.brightProg ? gl.getUniformLocation(this.brightProg, "u_hdr_color") : null,
      brightMask: this.brightProg ? gl.getUniformLocation(this.brightProg, "u_bloom_mask") : null,
      brightTexel: this.brightProg ? gl.getUniformLocation(this.brightProg, "u_src_texel") : null,
      brightParams: this.brightProg ? gl.getUniformLocation(this.brightProg, "u_bloom_params") : null,
      downSrc: this.downProg ? gl.getUniformLocation(this.downProg, "u_src") : null,
      downTexel: this.downProg ? gl.getUniformLocation(this.downProg, "u_src_texel") : null,
      blurSrc: this.blurProg ? gl.getUniformLocation(this.blurProg, "u_src") : null,
      blurStep: this.blurProg ? gl.getUniformLocation(this.blurProg, "u_texel_step") : null,
      upSrc: this.upProg ? gl.getUniformLocation(this.upProg, "u_src") : null,
      upTexel: this.upProg ? gl.getUniformLocation(this.upProg, "u_src_texel") : null,
      upWeight: this.upProg ? gl.getUniformLocation(this.upProg, "u_weight") : null,
      dispColor: gl.getUniformLocation(this.displayProg, "u_post_color"),
      dispBloom: gl.getUniformLocation(this.displayProg, "u_bloom_color"),
      dispExposure: gl.getUniformLocation(this.displayProg, "u_exposure"),
      dispBloomInt: gl.getUniformLocation(this.displayProg, "u_bloom_intensity"),
      dispBloomOn: gl.getUniformLocation(this.displayProg, "u_bloom_enabled"),
      dispVignette: gl.getUniformLocation(this.displayProg, "u_vignette"),
      dispDither: gl.getUniformLocation(this.displayProg, "u_output_dither"),
      dispMode: gl.getUniformLocation(this.displayProg, "u_tonemap_mode"),
      fxaaSrc: gl.getUniformLocation(this.fxaaProg, "u_srgb_luma"),
      fxaaInvRes: gl.getUniformLocation(this.fxaaProg, "u_inv_resolution"),
    };

    this._allocateTargets(this.width, this.height);
  }

  _isHdrColorActive() {
    return Boolean(
      this.isHdr &&
        this.useHdr16f &&
        this.colorFormat !== "RGBA8" &&
        this.fboFormat !== "RGBA8",
    );
  }

  _chooseMsaaSamples() {
    const gl = this.gl;
    const req = this.requestedMsaaSamples;
    if (req <= 1) return 1;
    const maxSamples = gl.getParameter(gl.MAX_SAMPLES) || 0;
    const clamped = Math.min(req, maxSamples);
    if (clamped <= 1) return 1;

    try {
      const supported = gl.getInternalformatParameter(
        gl.RENDERBUFFER,
        this.hdrInternalFormat,
        gl.SAMPLES,
      );
      if (supported && supported.length > 0) {
        let best = 1;
        for (let i = 0; i < supported.length; i += 1) {
          const s = supported[i];
          if (s <= clamped && s > best) best = s;
        }
        return best;
      }
    } catch (_) {
      // Fall back to direct probe below.
    }
    return clamped;
  }

  _freeComposableTargets() {
    const gl = this.gl;
    for (const key of Object.keys(this._composableTargets)) {
      const entry = this._composableTargets[key];
      if (!entry) continue;
      if (entry.fbo) gl.deleteFramebuffer(entry.fbo);
      if (entry.tex) gl.deleteTexture(entry.tex);
    }
    this._composableTargets = {};
  }

  _freeTargets() {
    const gl = this.gl;
    if (this.msaaFbo) gl.deleteFramebuffer(this.msaaFbo);
    if (this.msaaColorRb) gl.deleteRenderbuffer(this.msaaColorRb);
    if (this.msaaDepthRb) gl.deleteRenderbuffer(this.msaaDepthRb);
    if (this.resolveFbo) gl.deleteFramebuffer(this.resolveFbo);
    if (this.resolveDepthRb) gl.deleteRenderbuffer(this.resolveDepthRb);
    if (this.sceneTex) gl.deleteTexture(this.sceneTex);
    if (this.tonemapFbo) gl.deleteFramebuffer(this.tonemapFbo);
    if (this.tonemapTex) gl.deleteTexture(this.tonemapTex);
    this.msaaFbo = null;
    this.msaaColorRb = null;
    this.msaaDepthRb = null;
    this.resolveFbo = null;
    this.resolveDepthRb = null;
    this.sceneTex = null;
    this.tonemapFbo = null;
    this.tonemapTex = null;

    for (const lvl of this.bloomLevels) {
      gl.deleteFramebuffer(lvl.fboA);
      gl.deleteFramebuffer(lvl.fboB);
      gl.deleteTexture(lvl.texA);
      gl.deleteTexture(lvl.texB);
    }
    this.bloomLevels = [];
    this._freeComposableTargets();
  }

  _allocateTargets(width, height) {
    const gl = this.gl;
    this._freeTargets();
    this.width = Math.max(1, width | 0);
    this.height = Math.max(1, height | 0);

    // 1. Resolve (single-sample LINEAR RGBA16F or RGBA8 fallback) scene target.
    this.sceneTex = createColorTex(
      gl,
      this.width,
      this.height,
      this.hdrInternalFormat,
      gl.RGBA,
      this.hdrType,
    );
    this.resolveFbo = gl.createFramebuffer();
    gl.bindFramebuffer(gl.FRAMEBUFFER, this.resolveFbo);
    gl.framebufferTexture2D(
      gl.FRAMEBUFFER,
      gl.COLOR_ATTACHMENT0,
      gl.TEXTURE_2D,
      this.sceneTex,
      0,
    );

    let status = gl.checkFramebufferStatus(gl.FRAMEBUFFER);
    if (status !== gl.FRAMEBUFFER_COMPLETE && this.useHdr16f) {
      gl.deleteTexture(this.sceneTex);
      this.useHdr16f = false;
      this.isHdr = false;
      this.hdrInternalFormat = gl.RGBA8;
      this.hdrType = gl.UNSIGNED_BYTE;
      this.fboFormat = "RGBA8";
      this.colorFormat = "RGBA8";
      this.sceneTex = createColorTex(
        gl,
        this.width,
        this.height,
        this.hdrInternalFormat,
        gl.RGBA,
        this.hdrType,
      );
      gl.framebufferTexture2D(
        gl.FRAMEBUFFER,
        gl.COLOR_ATTACHMENT0,
        gl.TEXTURE_2D,
        this.sceneTex,
        0,
      );
      status = gl.checkFramebufferStatus(gl.FRAMEBUFFER);
    }
    if (status !== gl.FRAMEBUFFER_COMPLETE) {
      throw new Error(`Resolve FBO incomplete: 0x${status.toString(16)}`);
    }

    // Keep synchronized HDR/format flags.
    this.isHdr = this.useHdr16f;
    this.colorFormat = this.fboFormat;

    // 2. Attempt MSAA FBO (4x or clamped MAX_SAMPLES), falling back cleanly to 1x.
    this.msaaSamples = 1;
    const candidateSamples = this._chooseMsaaSamples();
    if (candidateSamples > 1) {
      const fbo = gl.createFramebuffer();
      const colorRb = gl.createRenderbuffer();
      const depthRb = gl.createRenderbuffer();
      gl.bindFramebuffer(gl.FRAMEBUFFER, fbo);
      gl.bindRenderbuffer(gl.RENDERBUFFER, colorRb);
      gl.renderbufferStorageMultisample(
        gl.RENDERBUFFER,
        candidateSamples,
        this.hdrInternalFormat,
        this.width,
        this.height,
      );
      gl.framebufferRenderbuffer(
        gl.FRAMEBUFFER,
        gl.COLOR_ATTACHMENT0,
        gl.RENDERBUFFER,
        colorRb,
      );
      gl.bindRenderbuffer(gl.RENDERBUFFER, depthRb);
      gl.renderbufferStorageMultisample(
        gl.RENDERBUFFER,
        candidateSamples,
        gl.DEPTH24_STENCIL8,
        this.width,
        this.height,
      );
      gl.framebufferRenderbuffer(
        gl.FRAMEBUFFER,
        gl.DEPTH_STENCIL_ATTACHMENT,
        gl.RENDERBUFFER,
        depthRb,
      );
      const msaaStatus = gl.checkFramebufferStatus(gl.FRAMEBUFFER);
      if (msaaStatus === gl.FRAMEBUFFER_COMPLETE) {
        this.msaaFbo = fbo;
        this.msaaColorRb = colorRb;
        this.msaaDepthRb = depthRb;
        this.msaaSamples = candidateSamples;
      } else {
        gl.deleteFramebuffer(fbo);
        gl.deleteRenderbuffer(colorRb);
        gl.deleteRenderbuffer(depthRb);
      }
    }

    if (!this.msaaFbo) {
      gl.bindFramebuffer(gl.FRAMEBUFFER, this.resolveFbo);
      this.resolveDepthRb = gl.createRenderbuffer();
      gl.bindRenderbuffer(gl.RENDERBUFFER, this.resolveDepthRb);
      gl.renderbufferStorage(
        gl.RENDERBUFFER,
        gl.DEPTH24_STENCIL8,
        this.width,
        this.height,
      );
      gl.framebufferRenderbuffer(
        gl.FRAMEBUFFER,
        gl.DEPTH_STENCIL_ATTACHMENT,
        gl.RENDERBUFFER,
        this.resolveDepthRb,
      );
    }

    // 3. Post-tonemap sRGB+luma intermediate target for FXAA 3.11 / SMAA / LUT.
    this.tonemapTex = createColorTex(
      gl,
      this.width,
      this.height,
      gl.RGBA8,
      gl.RGBA,
      gl.UNSIGNED_BYTE,
    );
    this.tonemapFbo = gl.createFramebuffer();
    gl.bindFramebuffer(gl.FRAMEBUFFER, this.tonemapFbo);
    gl.framebufferTexture2D(
      gl.FRAMEBUFFER,
      gl.COLOR_ATTACHMENT0,
      gl.TEXTURE_2D,
      this.tonemapTex,
      0,
    );

    // 4. Allocate 4-level bloom pyramid ping-pong FBOs ONLY when float HDR is available (SWB6-056).
    if (this._isHdrColorActive()) {
      for (let i = 0; i < this.bloomLevelsCount; i += 1) {
        const lw = Math.max(1, this.width >> (i + 1));
        const lh = Math.max(1, this.height >> (i + 1));
        const texA = createColorTex(
          gl,
          lw,
          lh,
          this.hdrInternalFormat,
          gl.RGBA,
          this.hdrType,
        );
        const texB = createColorTex(
          gl,
          lw,
          lh,
          this.hdrInternalFormat,
          gl.RGBA,
          this.hdrType,
        );
        const fboA = gl.createFramebuffer();
        gl.bindFramebuffer(gl.FRAMEBUFFER, fboA);
        gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, texA, 0);
        const fboB = gl.createFramebuffer();
        gl.bindFramebuffer(gl.FRAMEBUFFER, fboB);
        gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, texB, 0);
        this.bloomLevels.push({ width: lw, height: lh, texA, texB, fboA, fboB });
      }
    }

    gl.bindRenderbuffer(gl.RENDERBUFFER, null);
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
  }

  _ensureTarget(name, isHdr = false) {
    const existing = this._composableTargets[name];
    if (existing && existing.width === this.width && existing.height === this.height) {
      return existing;
    }
    const gl = this.gl;
    if (existing) {
      if (existing.fbo) gl.deleteFramebuffer(existing.fbo);
      if (existing.tex) gl.deleteTexture(existing.tex);
    }
    const internalFormat = isHdr && this._isHdrColorActive() ? this.hdrInternalFormat : gl.RGBA8;
    const type = isHdr && this._isHdrColorActive() ? this.hdrType : gl.UNSIGNED_BYTE;
    const tex = createColorTex(gl, this.width, this.height, internalFormat, gl.RGBA, type);
    const fbo = gl.createFramebuffer();
    gl.bindFramebuffer(gl.FRAMEBUFFER, fbo);
    gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, tex, 0);
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
    const entry = { fbo, tex, width: this.width, height: this.height };
    this._composableTargets[name] = entry;
    return entry;
  }

  _ensureFallback1x1() {
    if (this._fallback1x1Tex) return this._fallback1x1Tex;
    const gl = this.gl;
    const tex = gl.createTexture();
    gl.bindTexture(gl.TEXTURE_2D, tex);
    gl.texImage2D(
      gl.TEXTURE_2D,
      0,
      gl.RGBA8,
      1,
      1,
      0,
      gl.RGBA,
      gl.UNSIGNED_BYTE,
      new Uint8Array([0, 0, 0, 255]),
    );
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
    gl.bindTexture(gl.TEXTURE_2D, null);
    this._fallback1x1Tex = tex;
    return tex;
  }

  _ensureWhite1x1() {
    if (this._white1x1Tex) return this._white1x1Tex;
    const gl = this.gl;
    const tex = gl.createTexture();
    gl.bindTexture(gl.TEXTURE_2D, tex);
    gl.texImage2D(
      gl.TEXTURE_2D,
      0,
      gl.RGBA8,
      1,
      1,
      0,
      gl.RGBA,
      gl.UNSIGNED_BYTE,
      new Uint8Array([255, 255, 255, 255]),
    );
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
    gl.bindTexture(gl.TEXTURE_2D, null);
    this._white1x1Tex = tex;
    return tex;
  }

  _ensureSmaaLuts() {
    if (this._smaaLuts) return this._smaaLuts;
    const gl = this.gl;
    const area = uploadSmaaAreaTex(gl);
    const search = uploadSmaaSearchTex(gl);
    this._smaaLuts = {
      areaTex: area.tex,
      searchTex: search.tex,
      areaWidth: area.width,
      areaHeight: area.height,
      areaFormat: area.format,
      searchWidth: search.width,
      searchHeight: search.height,
      searchFormat: search.format,
    };
    return this._smaaLuts;
  }

  /**
   * Retrieve paired GLSL/WGSL post shaders and SHA-256 digests directly from MoonBit `emitPostfxBundle`,
   * verifying every shader strictly against the external pinned digest manifest via `verifyAgainstPinnedManifest`.
   */
  getEmittedPostShaders(opts = {}) {
    const isHdr = opts.hdrEnabled !== undefined ? Boolean(opts.hdrEnabled) : this._isHdrColorActive();
    const tonemapId = resolveTonemapModeId(opts.tonemap ?? "AgX");
    const formatCode =
      opts.formatCode !== undefined
        ? opts.formatCode | 0
        : tonemapIdToMoonbitFormatCode(tonemapId, isHdr);
    const cacheKey = `${isHdr ? 1 : 0}:${formatCode}`;
    if (!opts.bypassCache && this._emittedShaderCache.has(cacheKey)) {
      return this._emittedShaderCache.get(cacheKey);
    }
    const bundle = getEmittedPostfxShaders({
      hdrEnabled: isHdr,
      formatCode,
      verifyDigests: opts.verifyDigests !== false,
      manifest: opts.manifest || this._pinnedManifest,
    });
    if (bundle.ok) {
      this._emittedShaderCache.set(cacheKey, bundle);
    }
    return bundle;
  }

  _getOrCompileEmittedPass(variantId, opts = {}) {
    const isHdr = opts.hdrEnabled !== undefined ? Boolean(opts.hdrEnabled) : this._isHdrColorActive();
    const tonemapId = resolveTonemapModeId(opts.tonemap ?? "AgX");
    const formatCode =
      opts.formatCode !== undefined
        ? opts.formatCode | 0
        : tonemapIdToMoonbitFormatCode(tonemapId, isHdr);
    const progKey =
      variantId === "output_tonemap" ? `${variantId}:${isHdr ? 1 : 0}:${formatCode}` : variantId;
    if (this._composableProgs.has(progKey)) {
      return this._composableProgs.get(progKey);
    }
    const bundle = this.getEmittedPostShaders({ hdrEnabled: isHdr, formatCode });
    const spec = bundle.shaders && bundle.shaders[variantId];
    if (!spec || typeof spec.glslSource !== "string") {
      throw new Error(`MoonBit PostFX bundle missing shader variant "${variantId}"`);
    }
    // Verify strictly against the external pinned manifest BEFORE compiling on GPU.
    const check = verifyPostfxVariantAgainstManifest(variantId, "glsl", spec.glslSource, {
      hdrEnabled: isHdr,
      formatCode,
      manifest: opts.manifest || this._pinnedManifest,
    });
    if (!check || !check.ok || !check.valid) {
      throw new PostFxDigestError(
        `Refusing to compile unverified PostFX shader "${variantId}" (${(check && check.code) || "MISMATCH"})`,
        {
          variantId,
          expectedSha256: (check && check.expectedSha256) || spec.glslSha256,
          language: "glsl",
        },
      );
    }
    const prog = createProgram(this.gl, FULLSCREEN_VS, spec.glslSource, variantId);
    const entry = {
      prog,
      variantId,
      canonicalKey: check.canonicalKey,
      glslSha256: check.actualSha256,
      expectedSha256: check.expectedSha256,
      wgslSha256: spec.wgslSha256,
      verifiedAgainstPinnedManifest: true,
    };
    this._composableProgs.set(progKey, entry);
    this._verifiedProgramDigests.set(progKey, check.actualSha256);
    return entry;
  }

  /**
   * Validate and install a composable post-processing graph via MoonBit `validatePostGraph` (`SWB6-055`).
   * Refuses cycles, read-before-write hazards, same-pass attachment aliases, bloom-after-tonemap,
   * bloom-on-RGBA8, and double sRGB encode BEFORE any GPU target allocation or state mutation.
   */
  setComposablePostGraph(graphDesc = {}) {
    if (!graphDesc || typeof graphDesc !== "object" || Array.isArray(graphDesc)) {
      const refusal = {
        ok: false,
        code: "INVALID_POST_GRAPH",
        error: "graphDesc must be a plain object",
        refusal: { code: "INVALID_POST_GRAPH", reason: "graphDesc must be a plain object" },
        bloomDrawCount: 0,
        gpuTargetsAllocated: 0,
      };
      return refusal;
    }

    const isHdr = this._isHdrColorActive();
    const payload = {
      backend: "webgl2",
      width: this.width,
      height: this.height,
      sceneColorFormat: isHdr ? "rgba16f" : "rgba8unorm",
      ...graphDesc,
    };
    const res = validateComposablePostGraph(payload);
    if (!res.ok) {
      if (graphDesc.throwOnError) {
        throw new PostGraphValidationError(res.error, {
          code: res.code,
          refusal: res.refusal,
        });
      }
      return res;
    }

    this.composableGraph = payload;
    this.activeSchedule = res;
    if (res.jitterReport && res.jitterReport.temporalJitterEnabled) {
      this.temporalState.enabled = true;
    }
    return res;
  }

  /**
   * Notify the temporal pass of a camera discontinuity so stale history is discarded without ghosting (`SWB6-058`).
   */
  notifyCameraCut() {
    this.temporalState.historyValid = false;
    this.temporalState.lastRejectionReason = "camera_cut";
    return this.getActiveJitter();
  }

  /**
   * Advance the shared subpixel jitter state for the next frame (`SWB6-058`, `SWB6-063`).
   */
  advanceFrameJitter({ enabled, cameraCut = false, frameIndex } = {}) {
    const active = enabled !== undefined ? Boolean(enabled) : this.temporalState.enabled;
    this.temporalState.enabled = active;
    if (cameraCut) {
      this.temporalState.historyValid = false;
      this.temporalState.lastRejectionReason = "camera_cut";
    }
    this.temporalState.prevPixelOffset = this.temporalState.pixelOffset.slice();
    this.temporalState.prevNdcOffset = this.temporalState.ndcOffset.slice();
    this.temporalState.frameIndex =
      frameIndex !== undefined ? frameIndex | 0 : (this.temporalState.frameIndex + 1) | 0;

    if (active) {
      const j = computeHaltonJitter(this.temporalState.frameIndex, this.width, this.height);
      this.temporalState.sampleIndex = j.sampleIndex;
      this.temporalState.pixelOffset = j.pixelOffset;
      this.temporalState.ndcOffset = j.ndcOffset;
    } else {
      this.temporalState.sampleIndex = 0;
      this.temporalState.pixelOffset = [0, 0];
      this.temporalState.ndcOffset = [0, 0];
    }
    return this.getActiveJitter();
  }

  /**
   * Return the active frame's shared subpixel jitter state for opaque, transmission, and reflection passes (`SWB6-063`).
   */
  getActiveJitter() {
    return {
      enabled: this.temporalState.enabled,
      frameIndex: this.temporalState.frameIndex,
      sampleIndex: this.temporalState.sampleIndex,
      pixelOffset: this.temporalState.pixelOffset.slice(),
      ndcOffset: this.temporalState.ndcOffset.slice(),
      prevPixelOffset: this.temporalState.prevPixelOffset.slice(),
      prevNdcOffset: this.temporalState.prevNdcOffset.slice(),
      width: this.width,
      height: this.height,
      historyValid: this.temporalState.historyValid,
      lastRejectionReason: this.temporalState.lastRejectionReason,
      propagatedStages: this.temporalState.propagatedStages.slice(),
    };
  }

  /**
   * Return the MoonBit-validated HDR/LDR pass execution manifest and ordering report (`SWB6-063`).
   */
  getPassOrderManifest(opts = {}) {
    const isHdr = this._isHdrColorActive();
    let schedule = this.activeSchedule;
    if (!schedule || opts.refresh) {
      schedule = validateComposablePostGraph(
        isHdr
          ? {
              preset: "default_hdr",
              backend: "webgl2",
              width: this.width,
              height: this.height,
              sceneColorFormat: "rgba16f",
              temporalJitterEnabled: this.temporalState.enabled,
              bloomEnabled: opts.bloomEnabled !== false,
              ssrEnabled: Boolean(opts.ssrEnabled),
              dofEnabled: Boolean(opts.dofEnabled),
              outlineEnabled: Boolean(opts.outlineEnabled),
              lutEnabled: Boolean(opts.lutEnabled),
            }
          : {
              preset: "default_ldr_rgba8",
              backend: "webgl2",
              width: this.width,
              height: this.height,
            },
      );
    }
    return {
      ok: Boolean(schedule && schedule.ok),
      hdrEnabled: isHdr,
      colorFormat: this.colorFormat,
      aaMode: this.aaMode,
      bloomEnabled: isHdr && Boolean(schedule && schedule.bloomDrawCount > 0),
      bloomDrawCount: isHdr ? (schedule && schedule.bloomDrawCount) || 0 : 0,
      lastBloomDrawCount: this.lastBloomDrawCount,
      lastPassDrawCounts: { ...this.lastPassDrawCounts },
      srgbEncodeCount: (schedule && schedule.srgbEncodeCount) || 1,
      scheduleSha256: (schedule && schedule.scheduleSha256) || "",
      jitterReport: (schedule && schedule.jitterReport) || null,
      activeJitter: this.getActiveJitter(),
      orderedPasses: (schedule && schedule.orderedPasses) || [],
    };
  }

  resize(width, height) {
    const w = Math.max(1, width | 0);
    const h = Math.max(1, height | 0);
    if (w === this.width && h === this.height) return;
    // Viewport resize MUST discard stale temporal history without ghosting (SWB6-058).
    this.temporalState.historyValid = false;
    this.temporalState.historyWidth = w;
    this.temporalState.historyHeight = h;
    this.temporalState.lastRejectionReason = "viewport_resize";
    this._allocateTargets(w, h);
  }

  getActiveSceneFbo() {
    return this.msaaFbo || this.resolveFbo;
  }

  beginScene(clearColor = [0.008, 0.012, 0.024, 1.0]) {
    const gl = this.gl;
    gl.bindFramebuffer(gl.FRAMEBUFFER, this.msaaFbo || this.resolveFbo);
    gl.viewport(0, 0, this.width, this.height);
    gl.colorMask(true, true, true, true);
    gl.depthMask(true);
    gl.disable(gl.SCISSOR_TEST);
    gl.clearColor(
      clearColor[0] || 0,
      clearColor[1] || 0,
      clearColor[2] || 0,
      clearColor[3] ?? 1,
    );
    gl.clearDepth(1.0);
    gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
  }

  // Blit the current MSAA (or single-sample) linear HDR scene into an external FBO (e.g. transmission opaque copy).
  resolveColorToFramebuffer(dstFbo, dstWidth = this.width, dstHeight = this.height) {
    const gl = this.gl;
    gl.bindFramebuffer(gl.READ_FRAMEBUFFER, this.msaaFbo || this.resolveFbo);
    gl.bindFramebuffer(gl.DRAW_FRAMEBUFFER, dstFbo);
    gl.blitFramebuffer(
      0,
      0,
      this.width,
      this.height,
      0,
      0,
      dstWidth,
      dstHeight,
      gl.COLOR_BUFFER_BIT,
      gl.NEAREST,
    );
    gl.bindFramebuffer(gl.READ_FRAMEBUFFER, null);
    gl.bindFramebuffer(gl.DRAW_FRAMEBUFFER, null);
  }

  resolveAndPresent(opts = {}) {
    const gl = this.gl;
    const isHdrTarget = this._isHdrColorActive();
    const selectiveBloomInput =
      opts.selectiveBloom === true
        ? { enabled: true, selectiveMask: true }
        : opts.selectiveBloom && typeof opts.selectiveBloom === "object"
          ? { selectiveMask: true, ...opts.selectiveBloom }
          : null;
    const bloomCfg = selectiveBloomInput
      ? { ...(opts.bloom || {}), ...selectiveBloomInput }
      : opts.bloom || {};
    const intensity = bloomCfg.intensity ?? 0.24;
    // CRITICAL FIX (SWB6-056): Strictly disable bloom when float HDR attachments are unavailable (RGBA8 LDR fallback).
    const bloomEnabled = isHdrTarget && bloomCfg.enabled !== false && intensity > 0.0;
    const threshold = bloomCfg.threshold ?? 1.05;
    const knee = bloomCfg.knee ?? 0.35;
    const maxLum = Math.min(6.0, Math.max(0.5, bloomCfg.maxLuminance ?? 6.0));
    const exposure = opts.exposure ?? 1.08;
    const tonemapId = resolveTonemapModeId(opts.tonemap ?? "AgX");
    const vignette = opts.vignette ?? 0.16;
    const aaMode = opts.aaMode || (opts.fxaa === false ? "none" : "fxaa");
    this.aaMode = aaMode;
    const useFxaa = aaMode === "fxaa";
    const useSmaa = aaMode === "smaa";
    const useTraa = aaMode === "traa";

    // Forward top-level frame attachments into composable effect configs when omitted locally.
    const sharedDepthTex = opts.depthTex || opts.depthTexture || null;
    const sharedNormalTex = opts.normalTex || opts.normalTexture || null;
    const sharedVelocityTex = opts.velocityTex || opts.velocityTexture || null;
    const sharedObjectIdTex =
      opts.objectIdTex || opts.stableIdTex || opts.idTexture || null;
    const sharedSelectiveMaskTex =
      opts.selectiveMaskTex || opts.bloomMaskTex || null;

    const ssrRaw =
      opts.ssr === true ? { enabled: true } : opts.ssr && typeof opts.ssr === "object" ? opts.ssr : null;
    const ssrCfg =
      ssrRaw && ssrRaw.enabled
        ? createSsrConfig({
            depthTexture: sharedDepthTex,
            normalTexture: sharedNormalTex,
            ...ssrRaw,
          })
        : null;

    const dofRaw =
      opts.dof === true ? { enabled: true } : opts.dof && typeof opts.dof === "object" ? opts.dof : null;
    const dofCfg =
      dofRaw && dofRaw.enabled
        ? createDofConfig({
            depthTexture: sharedDepthTex,
            ...dofRaw,
          })
        : null;

    const outlineRaw =
      opts.outline === true
        ? { enabled: true }
        : opts.outline && typeof opts.outline === "object"
          ? opts.outline
          : null;
    const outlineCfg =
      outlineRaw && outlineRaw.enabled
        ? createOutlineConfig({
            idTexture: outlineRaw.objectIdTex || sharedObjectIdTex,
            depthTexture: sharedDepthTex,
            ...outlineRaw,
          })
        : null;

    const lutRaw =
      opts.lut3d === true
        ? { enabled: true }
        : opts.lut3d && typeof opts.lut3d === "object"
          ? opts.lut3d
          : null;
    const lutCfg = lutRaw && lutRaw.enabled ? createLut3dConfig(lutRaw) : null;

    this.lastBloomDrawCount = 0;
    this.lastSmaaDrawCount = 0;
    this.lastTraaDrawCount = 0;
    this.lastPassDrawCounts = {};
    this.lastTotalDrawCount = 0;

    if (opts.cameraCut || (opts.traa && opts.traa.cameraCut)) {
      this.notifyCameraCut();
    }

    // 1. Resolve MSAA linear HDR renderbuffer -> single-sample LINEAR sceneTex.
    if (this.msaaFbo) {
      gl.bindFramebuffer(gl.READ_FRAMEBUFFER, this.msaaFbo);
      gl.bindFramebuffer(gl.DRAW_FRAMEBUFFER, this.resolveFbo);
      gl.blitFramebuffer(
        0,
        0,
        this.width,
        this.height,
        0,
        0,
        this.width,
        this.height,
        gl.COLOR_BUFFER_BIT,
        gl.NEAREST,
      );
      gl.bindFramebuffer(gl.READ_FRAMEBUFFER, null);
      gl.bindFramebuffer(gl.DRAW_FRAMEBUFFER, null);
    }

    gl.disable(gl.DEPTH_TEST);
    gl.depthMask(false);
    gl.disable(gl.CULL_FACE);
    gl.disable(gl.BLEND);
    gl.bindVertexArray(this.emptyVao);

    let activeHdrTex = this.sceneTex;

    // 1b. Optional Linear HDR Screen-Space Reflections with scene-color composite & planar/IBL fallback (SWB6-059).
    if (ssrCfg && ssrCfg.depthTexture && ssrCfg.normalTexture) {
      const ssrEntry = this._getOrCompileEmittedPass("screen_space_reflections");
      const ssrDst = this._ensureTarget("ssr_out", true);
      const fallbackTex = ssrCfg.fallbackTexture || this._ensureFallback1x1();
      if (!ssrEntry._ssrUniforms) {
        const p = ssrEntry.prog;
        ssrEntry._ssrUniforms = {
          sceneColor: gl.getUniformLocation(p, "u_scene_color"),
          sceneDepth:
            gl.getUniformLocation(p, "u_scene_depth") ?? gl.getUniformLocation(p, "u_depth"),
          viewNormal:
            gl.getUniformLocation(p, "u_view_normal") ?? gl.getUniformLocation(p, "u_normal"),
          fallbackEnv:
            gl.getUniformLocation(p, "u_fallback_env") ??
            gl.getUniformLocation(p, "u_fallback_refl"),
          projInfo: gl.getUniformLocation(p, "u_proj_info"),
          rayParams: gl.getUniformLocation(p, "u_ray_params"),
        };
      }
      const u = ssrEntry._ssrUniforms;
      gl.bindFramebuffer(gl.FRAMEBUFFER, ssrDst.fbo);
      gl.viewport(0, 0, this.width, this.height);
      gl.useProgram(ssrEntry.prog);
      gl.activeTexture(gl.TEXTURE0);
      gl.bindTexture(gl.TEXTURE_2D, activeHdrTex);
      if (u.sceneColor !== null) gl.uniform1i(u.sceneColor, 0);
      gl.activeTexture(gl.TEXTURE1);
      gl.bindTexture(gl.TEXTURE_2D, ssrCfg.depthTexture);
      if (u.sceneDepth !== null) gl.uniform1i(u.sceneDepth, 1);
      gl.activeTexture(gl.TEXTURE2);
      gl.bindTexture(gl.TEXTURE_2D, ssrCfg.normalTexture);
      if (u.viewNormal !== null) gl.uniform1i(u.viewNormal, 2);
      gl.activeTexture(gl.TEXTURE3);
      gl.bindTexture(gl.TEXTURE_2D, fallbackTex);
      if (u.fallbackEnv !== null) gl.uniform1i(u.fallbackEnv, 3);
      if (u.projInfo !== null) {
        gl.uniform4f(
          u.projInfo,
          ssrCfg.projInfo[0],
          ssrCfg.projInfo[1],
          ssrCfg.projInfo[2],
          ssrCfg.projInfo[3],
        );
      }
      // Matches MoonBit `screen_space_reflections`: (max_dist, thickness, edge_fade_band, max_steps)
      if (u.rayParams !== null) {
        gl.uniform4f(
          u.rayParams,
          ssrCfg.maxDistance,
          ssrCfg.thickness,
          ssrCfg.edgeFade,
          ssrCfg.maxSteps,
        );
      }
      gl.drawArrays(gl.TRIANGLES, 0, 6);
      gl.activeTexture(gl.TEXTURE3);
      gl.bindTexture(gl.TEXTURE_2D, null);
      gl.activeTexture(gl.TEXTURE2);
      gl.bindTexture(gl.TEXTURE_2D, null);
      gl.activeTexture(gl.TEXTURE1);
      gl.bindTexture(gl.TEXTURE_2D, null);
      gl.activeTexture(gl.TEXTURE0);
      activeHdrTex = ssrDst.tex;
      this.lastPassDrawCounts.ssr = 1;
      this.lastTotalDrawCount += 1;
    }

    // 1c. Optional Linear HDR Temporal Reprojection AA (SWB6-058, runs BEFORE tone mapping per SWB6-063).
    if (useTraa) {
      const traaRaw = opts.traa && typeof opts.traa === "object" ? opts.traa : {};
      const traaCfg = createTraaConfig({
        velocityTexture: traaRaw.velocityTex || sharedVelocityTex,
        depthTexture: traaRaw.depthTex || sharedDepthTex,
        ...traaRaw,
      });
      const traaEntry = this._getOrCompileEmittedPass("temporal_reprojection_aa");
      const histRead = this._ensureTarget("traa_hist_a", true);
      const histWrite = this._ensureTarget("traa_hist_b", true);
      const fallbackTex = this._ensureFallback1x1();
      const historyValidFlag = this.temporalState.historyValid && !traaCfg.cameraCut ? 1.0 : 0.0;
      const resetFlag = historyValidFlag > 0.5 ? 0.0 : 1.0;
      const currentAlpha = historyValidFlag > 0.5 ? Math.max(0.05, 1.0 - traaCfg.blendFactor) : 0.0;
      const disocclusionThresh =
        historyValidFlag > 0.5 ? Math.max(0.25, traaRaw.disocclusionClampThreshold ?? 0.35) : 0.0;

      gl.bindFramebuffer(gl.FRAMEBUFFER, histWrite.fbo);
      gl.viewport(0, 0, this.width, this.height);
      gl.useProgram(traaEntry.prog);
      gl.activeTexture(gl.TEXTURE0);
      gl.bindTexture(gl.TEXTURE_2D, activeHdrTex);
      gl.uniform1i(gl.getUniformLocation(traaEntry.prog, "u_current_color"), 0);
      gl.activeTexture(gl.TEXTURE1);
      gl.bindTexture(gl.TEXTURE_2D, historyValidFlag > 0.5 ? histRead.tex : activeHdrTex);
      gl.uniform1i(gl.getUniformLocation(traaEntry.prog, "u_history_color"), 1);
      gl.activeTexture(gl.TEXTURE2);
      gl.bindTexture(gl.TEXTURE_2D, traaCfg.velocityTexture || fallbackTex);
      gl.uniform1i(gl.getUniformLocation(traaEntry.prog, "u_velocity"), 2);
      gl.activeTexture(gl.TEXTURE3);
      gl.bindTexture(gl.TEXTURE_2D, traaCfg.depthTexture || fallbackTex);
      gl.uniform1i(gl.getUniformLocation(traaEntry.prog, "u_depth"), 3);
      // Matches MoonBit `temporal_reprojection_aa`:
      //   u_traa_params0 = (1/w, 1/h, currentAlpha, resetFlag)
      //   u_traa_params1 = (clampGamma, disocclusionClampThreshold_or_0_on_cut, jitterX, jitterY)
      gl.uniform4f(
        gl.getUniformLocation(traaEntry.prog, "u_traa_params0"),
        1.0 / this.width,
        1.0 / this.height,
        currentAlpha,
        resetFlag,
      );
      gl.uniform4f(
        gl.getUniformLocation(traaEntry.prog, "u_traa_params1"),
        traaCfg.clampGamma,
        disocclusionThresh,
        this.temporalState.pixelOffset[0],
        this.temporalState.pixelOffset[1],
      );
      gl.drawArrays(gl.TRIANGLES, 0, 6);

      // Swap ping-pong history targets and mark history valid for subsequent frames.
      this._composableTargets.traa_hist_a = histWrite;
      this._composableTargets.traa_hist_b = histRead;
      this.temporalState.historyValid = true;
      this.temporalState.lastRejectionReason =
        historyValidFlag > 0.5 ? "none" : this.temporalState.lastRejectionReason;
      activeHdrTex = histWrite.tex;
      this.lastTraaDrawCount = 1;
      this.lastPassDrawCounts.traa = 1;
      this.lastTotalDrawCount += 1;
    }

    // 2. 4-Level Linear HDR Bloom Pyramid (firefly clamp <= 6.0, optional selective mask, zero draws on RGBA8).
    if (bloomEnabled && this.bloomLevels.length > 0 && this.brightProg) {
      const l0 = this.bloomLevels[0];
      const selectiveCfg =
        bloomCfg.selectiveMask && typeof bloomCfg.selectiveMask === "object"
          ? bloomCfg.selectiveMask
          : null;
      const maskTexture =
        bloomCfg.maskTexture ||
        bloomCfg.selectiveMaskTex ||
        (selectiveCfg && (selectiveCfg.maskTexture || selectiveCfg.selectiveMaskTex)) ||
        (bloomCfg.selectiveMask && typeof bloomCfg.selectiveMask !== "boolean" && !selectiveCfg
          ? bloomCfg.selectiveMask
          : null) ||
        sharedSelectiveMaskTex;
      const selectiveMode = maskTexture
        ? 2.0
        : bloomCfg.selectiveMask === true || (selectiveCfg && selectiveCfg.enabled)
          ? 1.0
          : 0.0;

      gl.bindFramebuffer(gl.FRAMEBUFFER, l0.fboA);
      gl.viewport(0, 0, l0.width, l0.height);
      if (selectiveMode === 1.0) {
        if (!this.brightAlphaProg) {
          this.brightAlphaProg = createProgram(gl, FULLSCREEN_VS, BLOOM_BRIGHT_FS, "bloom_bright_alpha");
        }
        gl.useProgram(this.brightAlphaProg);
        gl.activeTexture(gl.TEXTURE0);
        gl.bindTexture(gl.TEXTURE_2D, activeHdrTex);
        gl.uniform1i(gl.getUniformLocation(this.brightAlphaProg, "u_hdr_color"), 0);
        gl.activeTexture(gl.TEXTURE1);
        gl.bindTexture(gl.TEXTURE_2D, activeHdrTex);
        gl.uniform1i(gl.getUniformLocation(this.brightAlphaProg, "u_bloom_mask"), 1);
        gl.activeTexture(gl.TEXTURE0);
        gl.uniform2f(
          gl.getUniformLocation(this.brightAlphaProg, "u_src_texel"),
          1.0 / this.width,
          1.0 / this.height,
        );
        gl.uniform4f(
          gl.getUniformLocation(this.brightAlphaProg, "u_bloom_params"),
          threshold,
          knee,
          maxLum,
          1.0,
        );
      } else {
        // Externally manifest-verified MoonBit `bloom_masked_bright` shader:
        // binds white 1x1 mask when selective masking is off so all bright emitters pass cleanly.
        const boundMask = maskTexture || this._ensureWhite1x1();
        gl.useProgram(this.brightProg);
        gl.activeTexture(gl.TEXTURE0);
        gl.bindTexture(gl.TEXTURE_2D, activeHdrTex);
        gl.uniform1i(this.loc.brightHdr, 0);
        if (this.loc.brightMask !== null) {
          gl.activeTexture(gl.TEXTURE1);
          gl.bindTexture(gl.TEXTURE_2D, boundMask);
          gl.uniform1i(this.loc.brightMask, 1);
          gl.activeTexture(gl.TEXTURE0);
        }
        gl.uniform2f(this.loc.brightTexel, 1.0 / this.width, 1.0 / this.height);
        gl.uniform4f(this.loc.brightParams, threshold, knee, maxLum, selectiveMode);
      }
      gl.drawArrays(gl.TRIANGLES, 0, 6);
      this.lastBloomDrawCount += 1;

      gl.useProgram(this.downProg);
      gl.uniform1i(this.loc.downSrc, 0);
      for (let i = 1; i < this.bloomLevels.length; i += 1) {
        const prev = this.bloomLevels[i - 1];
        const curr = this.bloomLevels[i];
        gl.bindFramebuffer(gl.FRAMEBUFFER, curr.fboA);
        gl.viewport(0, 0, curr.width, curr.height);
        gl.activeTexture(gl.TEXTURE0);
        gl.bindTexture(gl.TEXTURE_2D, prev.texA);
        gl.uniform2f(this.loc.downTexel, 1.0 / prev.width, 1.0 / prev.height);
        gl.drawArrays(gl.TRIANGLES, 0, 6);
        this.lastBloomDrawCount += 1;
      }

      gl.useProgram(this.blurProg);
      gl.uniform1i(this.loc.blurSrc, 0);
      for (let i = 0; i < this.bloomLevels.length; i += 1) {
        const lvl = this.bloomLevels[i];
        gl.viewport(0, 0, lvl.width, lvl.height);
        gl.bindFramebuffer(gl.FRAMEBUFFER, lvl.fboB);
        gl.activeTexture(gl.TEXTURE0);
        gl.bindTexture(gl.TEXTURE_2D, lvl.texA);
        gl.uniform2f(this.loc.blurStep, 1.0 / lvl.width, 0.0);
        gl.drawArrays(gl.TRIANGLES, 0, 6);
        this.lastBloomDrawCount += 1;

        gl.bindFramebuffer(gl.FRAMEBUFFER, lvl.fboA);
        gl.activeTexture(gl.TEXTURE0);
        gl.bindTexture(gl.TEXTURE_2D, lvl.texB);
        gl.uniform2f(this.loc.blurStep, 0.0, 1.0 / lvl.height);
        gl.drawArrays(gl.TRIANGLES, 0, 6);
        this.lastBloomDrawCount += 1;
      }

      gl.enable(gl.BLEND);
      gl.blendFunc(gl.ONE, gl.ONE);
      gl.useProgram(this.upProg);
      gl.uniform1i(this.loc.upSrc, 0);
      for (let i = this.bloomLevels.length - 1; i >= 1; i -= 1) {
        const src = this.bloomLevels[i];
        const dst = this.bloomLevels[i - 1];
        gl.bindFramebuffer(gl.FRAMEBUFFER, dst.fboA);
        gl.viewport(0, 0, dst.width, dst.height);
        gl.activeTexture(gl.TEXTURE0);
        gl.bindTexture(gl.TEXTURE_2D, src.texA);
        gl.uniform2f(this.loc.upTexel, 1.0 / src.width, 1.0 / src.height);
        gl.uniform1f(this.loc.upWeight, 0.68);
        gl.drawArrays(gl.TRIANGLES, 0, 6);
        this.lastBloomDrawCount += 1;
      }
      gl.disable(gl.BLEND);
      this.lastPassDrawCounts.bloom = this.lastBloomDrawCount;
      this.lastTotalDrawCount += this.lastBloomDrawCount;
    } else {
      this.lastBloomDrawCount = 0;
      this.lastPassDrawCounts.bloom = 0;
    }

    // 2b. Optional Linear HDR Depth-of-Field (CoC + Bokeh, SWB6-060).
    if (dofCfg && dofCfg.depthTexture) {
      const cocEntry = this._getOrCompileEmittedPass("depth_of_field_coc");
      const bokehEntry = this._getOrCompileEmittedPass("depth_of_field_bokeh");
      const cocDst = this._ensureTarget("dof_coc", true);
      const bokehDst = this._ensureTarget("dof_bokeh", true);
      const aperturePx = (dofCfg.focalLength / dofCfg.fStop) * (this.height / 0.024);

      gl.bindFramebuffer(gl.FRAMEBUFFER, cocDst.fbo);
      gl.viewport(0, 0, this.width, this.height);
      gl.useProgram(cocEntry.prog);
      gl.activeTexture(gl.TEXTURE0);
      gl.bindTexture(gl.TEXTURE_2D, dofCfg.depthTexture);
      gl.uniform1i(gl.getUniformLocation(cocEntry.prog, "u_scene_depth"), 0);
      // Matches MoonBit `depth_of_field_coc`:
      //   u_dof_optics = (nearZ, farZ, focusDistance, focalLength)
      //   u_dof_limits = (aperturePx, maxBlurRadiusPx)
      gl.uniform4f(
        gl.getUniformLocation(cocEntry.prog, "u_dof_optics"),
        dofCfg.nearZ,
        dofCfg.farZ,
        dofCfg.focusDistance,
        dofCfg.focalLength,
      );
      gl.uniform2f(
        gl.getUniformLocation(cocEntry.prog, "u_dof_limits"),
        aperturePx,
        dofCfg.maxBlurRadiusPx,
      );
      gl.drawArrays(gl.TRIANGLES, 0, 6);

      gl.bindFramebuffer(gl.FRAMEBUFFER, bokehDst.fbo);
      gl.viewport(0, 0, this.width, this.height);
      gl.useProgram(bokehEntry.prog);
      gl.activeTexture(gl.TEXTURE0);
      gl.bindTexture(gl.TEXTURE_2D, activeHdrTex);
      gl.uniform1i(gl.getUniformLocation(bokehEntry.prog, "u_scene_color"), 0);
      gl.activeTexture(gl.TEXTURE1);
      gl.bindTexture(gl.TEXTURE_2D, cocDst.tex);
      gl.uniform1i(gl.getUniformLocation(bokehEntry.prog, "u_coc_tex"), 1);
      gl.uniform4f(
        gl.getUniformLocation(bokehEntry.prog, "u_bokeh_params"),
        1.0 / this.width,
        1.0 / this.height,
        dofCfg.maxBlurRadiusPx,
        dofRaw && dofRaw.sharpEps !== undefined ? dofRaw.sharpEps : 0.05,
      );
      gl.drawArrays(gl.TRIANGLES, 0, 6);

      activeHdrTex = bokehDst.tex;
      this.lastPassDrawCounts.dof = 2;
      this.lastTotalDrawCount += 2;
    }

    // 2c. Optional Stable-ID Silhouette Outline Pass (SWB6-061).
    if (outlineCfg && outlineCfg.idTexture) {
      const outEntry = this._getOrCompileEmittedPass("stable_id_outline");
      const outDst = this._ensureTarget("outline_out", true);
      const fallbackTex = this._ensureFallback1x1();
      gl.bindFramebuffer(gl.FRAMEBUFFER, outDst.fbo);
      gl.viewport(0, 0, this.width, this.height);
      gl.useProgram(outEntry.prog);
      gl.activeTexture(gl.TEXTURE0);
      gl.bindTexture(gl.TEXTURE_2D, activeHdrTex);
      gl.uniform1i(gl.getUniformLocation(outEntry.prog, "u_scene_color"), 0);
      gl.activeTexture(gl.TEXTURE1);
      gl.bindTexture(gl.TEXTURE_2D, outlineCfg.idTexture);
      gl.uniform1i(gl.getUniformLocation(outEntry.prog, "u_stable_id"), 1);
      gl.activeTexture(gl.TEXTURE2);
      gl.bindTexture(gl.TEXTURE_2D, outlineCfg.depthTexture || fallbackTex);
      gl.uniform1i(gl.getUniformLocation(outEntry.prog, "u_scene_depth"), 2);
      gl.uniform4f(
        gl.getUniformLocation(outEntry.prog, "u_outline_params"),
        1.0 / this.width,
        1.0 / this.height,
        outlineCfg.selectedId,
        outlineCfg.borderWidthPx,
      );
      gl.uniform4f(
        gl.getUniformLocation(outEntry.prog, "u_outline_color"),
        outlineCfg.color[0],
        outlineCfg.color[1],
        outlineCfg.color[2],
        outlineCfg.color[3],
      );
      gl.drawArrays(gl.TRIANGLES, 0, 6);

      activeHdrTex = outDst.tex;
      this.lastPassDrawCounts.outline = 1;
      this.lastTotalDrawCount += 1;
    }

    // Determine whether display tonemap writes to intermediate tonemapFbo or directly to screen.
    const needsPostTonemapPass =
      useFxaa || useSmaa || Boolean(lutCfg && (lutCfg.texture || lutCfg.data));

    // 3a. Tonemap + Vignette + Single sRGB OETF.
    gl.bindFramebuffer(gl.FRAMEBUFFER, needsPostTonemapPass ? this.tonemapFbo : null);
    gl.viewport(0, 0, this.width, this.height);
    gl.useProgram(this.displayProg);

    gl.activeTexture(gl.TEXTURE0);
    gl.bindTexture(gl.TEXTURE_2D, activeHdrTex);
    gl.uniform1i(this.loc.dispColor, 0);

    gl.activeTexture(gl.TEXTURE1);
    gl.bindTexture(
      gl.TEXTURE_2D,
      bloomEnabled && this.bloomLevels.length > 0 ? this.bloomLevels[0].texA : activeHdrTex,
    );
    gl.uniform1i(this.loc.dispBloom, 1);

    gl.uniform1f(this.loc.dispExposure, exposure);
    gl.uniform1f(this.loc.dispBloomInt, bloomEnabled ? intensity : 0.0);
    gl.uniform1f(this.loc.dispBloomOn, bloomEnabled ? 1.0 : 0.0);
    gl.uniform1f(this.loc.dispVignette, vignette);
    gl.uniform1f(this.loc.dispDither, needsPostTonemapPass ? 0.0 : 1.0);
    gl.uniform1i(this.loc.dispMode, tonemapId);
    gl.drawArrays(gl.TRIANGLES, 0, 6);
    this.lastPassDrawCounts.tonemap = 1;
    this.lastTotalDrawCount += 1;

    let displayTex = this.tonemapTex;

    // 3b. Optional 3D Color Grading LUT Pass (SWB6-062).
    if (lutCfg && (lutCfg.texture || lutCfg.data)) {
      let lutTex = lutCfg.texture;
      if (!lutTex && lutCfg.data) {
        if (this._ownedLut3dTex) gl.deleteTexture(this._ownedLut3dTex);
        this._ownedLut3dTex = createColorLut3DTexture(gl, lutCfg.data, lutCfg.size);
        lutTex = this._ownedLut3dTex;
      }
      const lutEntry = this._getOrCompileEmittedPass("color_grading_lut3d");
      const finalHere = !useFxaa && !useSmaa;
      const lutDst = finalHere ? null : this._ensureTarget("lut_out", false);
      const domainMin = lutRaw && lutRaw.domainMin !== undefined ? lutRaw.domainMin : 0.0;
      const domainMax =
        lutRaw && lutRaw.domainMax !== undefined
          ? lutRaw.domainMax
          : lutCfg.domain === "scene_linear_hdr"
            ? 4.0
            : 1.0;

      gl.bindFramebuffer(gl.FRAMEBUFFER, lutDst ? lutDst.fbo : null);
      gl.viewport(0, 0, this.width, this.height);
      gl.useProgram(lutEntry.prog);
      gl.activeTexture(gl.TEXTURE0);
      gl.bindTexture(gl.TEXTURE_2D, displayTex);
      gl.uniform1i(gl.getUniformLocation(lutEntry.prog, "u_color"), 0);
      gl.activeTexture(gl.TEXTURE1);
      gl.bindTexture(gl.TEXTURE_3D, lutTex);
      gl.uniform1i(gl.getUniformLocation(lutEntry.prog, "u_lut_3d"), 1);
      // Matches MoonBit `color_grading_lut3d`: (lutSize, domainMin, domainMax, intensity)
      gl.uniform4f(
        gl.getUniformLocation(lutEntry.prog, "u_lut_params"),
        lutCfg.size,
        domainMin,
        domainMax,
        lutCfg.intensity,
      );
      gl.drawArrays(gl.TRIANGLES, 0, 6);
      if (lutDst) displayTex = lutDst.tex;
      this.lastPassDrawCounts.lut3d = 1;
      this.lastTotalDrawCount += 1;
    }

    // 3c. Post-Tonemap Anti-Aliasing: 3-Pass SMAA (SWB6-057) OR FXAA 3.11 Quality Pass.
    if (useSmaa) {
      const smaaRaw = opts.smaa && typeof opts.smaa === "object" ? opts.smaa : {};
      const smaaCfg = createSmaaConfig(smaaRaw);
      const edgeEntry = this._getOrCompileEmittedPass("smaa_edge_detect");
      const weightEntry = this._getOrCompileEmittedPass("smaa_blend_weights");
      const blendEntry = this._getOrCompileEmittedPass("smaa_neighborhood_blend");
      const edgeDst = this._ensureTarget("smaa_edges", false);
      const weightDst = this._ensureTarget("smaa_weights", false);
      const luts = this._ensureSmaaLuts();

      // Pass 1: SMAA Edge Detection
      gl.bindFramebuffer(gl.FRAMEBUFFER, edgeDst.fbo);
      gl.viewport(0, 0, this.width, this.height);
      gl.useProgram(edgeEntry.prog);
      gl.activeTexture(gl.TEXTURE0);
      gl.bindTexture(gl.TEXTURE_2D, displayTex);
      gl.uniform1i(gl.getUniformLocation(edgeEntry.prog, "u_color"), 0);
      gl.uniform4f(
        gl.getUniformLocation(edgeEntry.prog, "u_smaa_params"),
        1.0 / this.width,
        1.0 / this.height,
        smaaCfg.edgeThreshold,
        smaaRaw.localContrastAdaptationFactor ?? 2.0,
      );
      gl.drawArrays(gl.TRIANGLES, 0, 6);

      // Pass 2: SMAA Area/Search Blend Weights using exact 160x560 RG8 AreaTex + 66x33 R8 SearchTex
      gl.bindFramebuffer(gl.FRAMEBUFFER, weightDst.fbo);
      gl.viewport(0, 0, this.width, this.height);
      gl.useProgram(weightEntry.prog);
      gl.activeTexture(gl.TEXTURE0);
      gl.bindTexture(gl.TEXTURE_2D, edgeDst.tex);
      gl.uniform1i(gl.getUniformLocation(weightEntry.prog, "u_edges"), 0);
      gl.activeTexture(gl.TEXTURE1);
      gl.bindTexture(gl.TEXTURE_2D, luts.areaTex);
      gl.uniform1i(gl.getUniformLocation(weightEntry.prog, "u_area_tex"), 1);
      gl.activeTexture(gl.TEXTURE2);
      gl.bindTexture(gl.TEXTURE_2D, luts.searchTex);
      gl.uniform1i(gl.getUniformLocation(weightEntry.prog, "u_search_tex"), 2);
      // Matches MoonBit `smaa_blend_weights`: .w is SMAA_AREATEX_MAX_DISTANCE (16.0)
      gl.uniform4f(
        gl.getUniformLocation(weightEntry.prog, "u_smaa_weight_params"),
        1.0 / this.width,
        1.0 / this.height,
        smaaCfg.maxSearchSteps,
        SMAA_AREATEX_MAX_DISTANCE,
      );
      gl.drawArrays(gl.TRIANGLES, 0, 6);

      // Pass 3: SMAA Neighborhood Blending to presentation framebuffer
      gl.bindFramebuffer(gl.FRAMEBUFFER, null);
      gl.viewport(0, 0, this.width, this.height);
      gl.useProgram(blendEntry.prog);
      gl.activeTexture(gl.TEXTURE0);
      gl.bindTexture(gl.TEXTURE_2D, displayTex);
      gl.uniform1i(gl.getUniformLocation(blendEntry.prog, "u_color"), 0);
      gl.activeTexture(gl.TEXTURE1);
      gl.bindTexture(gl.TEXTURE_2D, weightDst.tex);
      gl.uniform1i(gl.getUniformLocation(blendEntry.prog, "u_blend_weights"), 1);
      gl.uniform2f(
        gl.getUniformLocation(blendEntry.prog, "u_inv_resolution"),
        1.0 / this.width,
        1.0 / this.height,
      );
      gl.drawArrays(gl.TRIANGLES, 0, 6);

      this.lastSmaaDrawCount = 3;
      this.lastPassDrawCounts.smaa = 3;
      this.lastTotalDrawCount += 3;
    } else if (useFxaa) {
      gl.bindFramebuffer(gl.FRAMEBUFFER, null);
      gl.viewport(0, 0, this.width, this.height);
      gl.useProgram(this.fxaaProg);
      gl.activeTexture(gl.TEXTURE0);
      gl.bindTexture(gl.TEXTURE_2D, displayTex);
      gl.uniform1i(this.loc.fxaaSrc, 0);
      gl.uniform2f(this.loc.fxaaInvRes, 1.0 / this.width, 1.0 / this.height);
      gl.drawArrays(gl.TRIANGLES, 0, 6);
      this.lastPassDrawCounts.fxaa = 1;
      this.lastTotalDrawCount += 1;
    }

    gl.bindVertexArray(null);

    const summary = {
      ok: true,
      isHdr: isHdrTarget,
      aaMode,
      bloomDraws: this.lastBloomDrawCount,
      smaaDraws: this.lastSmaaDrawCount,
      traaDraws: this.lastTraaDrawCount,
      ssrDraws: this.lastPassDrawCounts.ssr || 0,
      dofDraws: this.lastPassDrawCounts.dof || 0,
      outlineDraws: this.lastPassDrawCounts.outline || 0,
      lut3dDraws: this.lastPassDrawCounts.lut3d || 0,
      tonemapDraws: this.lastPassDrawCounts.tonemap || 0,
      fxaaDraws: this.lastPassDrawCounts.fxaa || 0,
      totalDraws: this.lastTotalDrawCount,
      passDrawCounts: { ...this.lastPassDrawCounts },
    };
    this.lastDrawSummary = summary;
    return summary;
  }

  dispose() {
    const gl = this.gl;
    this._freeTargets();
    if (this._smaaLuts) {
      gl.deleteTexture(this._smaaLuts.areaTex);
      gl.deleteTexture(this._smaaLuts.searchTex);
      this._smaaLuts = null;
    }
    if (this._fallback1x1Tex) {
      gl.deleteTexture(this._fallback1x1Tex);
      this._fallback1x1Tex = null;
    }
    if (this._white1x1Tex) {
      gl.deleteTexture(this._white1x1Tex);
      this._white1x1Tex = null;
    }
    if (this._ownedLut3dTex) {
      gl.deleteTexture(this._ownedLut3dTex);
      this._ownedLut3dTex = null;
    }
    const deletedProgs = new Set();
    const deleteProgOnce = (p) => {
      if (p && !deletedProgs.has(p)) {
        deletedProgs.add(p);
        gl.deleteProgram(p);
      }
    };
    for (const entry of this._composableProgs.values()) {
      if (entry && entry.prog) deleteProgOnce(entry.prog);
    }
    this._composableProgs.clear();
    gl.deleteVertexArray(this.emptyVao);
    deleteProgOnce(this.brightProg);
    deleteProgOnce(this.brightAlphaProg);
    deleteProgOnce(this.downProg);
    deleteProgOnce(this.blurProg);
    deleteProgOnce(this.upProg);
    deleteProgOnce(this.displayProg);
    deleteProgOnce(this.fxaaProg);
  }
}
