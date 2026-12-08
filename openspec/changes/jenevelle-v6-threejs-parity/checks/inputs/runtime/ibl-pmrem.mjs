// WebGL2 Split-Sum GGX BRDF LUT (64x64 RGBA16F),
// GPU-Prefiltered 256px / 8-Mip Specular PMREM Cubemap (maxMip = 7),
// Equirectangular & Radiance RGBE HDR Environment Baker (via MoonBit v5_ibl),
// Coherent Environment Yaw Rotation (Diffuse SH + Specular PMREM + Blurred Skybox),
// and L2 Spherical Harmonics Diffuse Irradiance.
// Static ESM with zero external dependencies, zero fetch/eval, strict-CSP & file:// safe.

import { float32ToFloat16Array } from "./math.mjs";
import { decodeRgbeHdr } from "./moonbit-bridge.mjs";

const PI = Math.PI;
const TWO_PI = Math.PI * 2.0;
const MAX_LIGHT_CARDS = 8;

const B64_LOOKUP = (() => {
  const table = new Int16Array(128).fill(-1);
  const chars =
    "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
  for (let i = 0; i < chars.length; i += 1) {
    table[chars.charCodeAt(i)] = i;
  }
  return table;
})();

function decodeBase64Bytes(b64) {
  if (typeof b64 !== "string" || b64.length === 0) return new Uint8Array(0);
  const len = b64.length;
  let pad = 0;
  if (b64.charCodeAt(len - 1) === 61) pad += 1;
  if (len >= 2 && b64.charCodeAt(len - 2) === 61) pad += 1;
  const out = new Uint8Array(((len * 3) >> 2) - pad);
  let outIdx = 0;
  for (let i = 0; i < len; i += 4) {
    const c0 = B64_LOOKUP[b64.charCodeAt(i)];
    const c1 = B64_LOOKUP[b64.charCodeAt(i + 1)];
    const c2 = i + 2 < len && b64.charCodeAt(i + 2) !== 61 ? B64_LOOKUP[b64.charCodeAt(i + 2)] : 0;
    const c3 = i + 3 < len && b64.charCodeAt(i + 3) !== 61 ? B64_LOOKUP[b64.charCodeAt(i + 3)] : 0;
    const triple = (c0 << 18) | (c1 << 12) | (c2 << 6) | c3;
    if (outIdx < out.length) out[outIdx++] = (triple >> 16) & 0xff;
    if (outIdx < out.length) out[outIdx++] = (triple >> 8) & 0xff;
    if (outIdx < out.length) out[outIdx++] = triple & 0xff;
  }
  return out;
}

function normalizeBytes(input) {
  if (input instanceof Uint8Array) return input;
  if (input instanceof ArrayBuffer) return new Uint8Array(input);
  if (ArrayBuffer.isView(input)) {
    return new Uint8Array(input.buffer, input.byteOffset, input.byteLength);
  }
  if (input && typeof input === "object") {
    const nested = input.hdrBytes ?? input.bytes ?? null;
    if (nested) return normalizeBytes(nested);
  }
  return null;
}

/**
 * Decode Radiance `.hdr` RGBE bytes directly through MoonBit `v5_ibl::decode_rgbe_environment`
 * via `decodeRgbeHdr`. Rejects corrupt/truncated/invalid RGBE headers and scanlines before any
 * GPU upload or environment publication (`SWB6-077`).
 *
 * @param {Uint8Array | ArrayBuffer | { bytes?: Uint8Array | ArrayBuffer, hdrBytes?: Uint8Array | ArrayBuffer }} bytes
 * @param {{ expectedOrientation?: string }} [opts]
 * @returns {{
 *   ok: boolean,
 *   width: number,
 *   height: number,
 *   float32: Float32Array | null,
 *   float32Rgb: Float32Array | null,
 *   halfFloatRgba: Uint16Array | null,
 *   digest: string,
 *   hdrSha256?: string,
 *   halfFloatSha256?: string,
 *   exposure?: number,
 *   orientation?: string,
 *   clampedCount?: number,
 *   refusal: object | null
 * }}
 */
export function decodeRadianceHdrBytes(bytes, opts = {}) {
  const hdrBytes = normalizeBytes(bytes);
  if (!hdrBytes || hdrBytes.byteLength === 0) {
    return {
      ok: false,
      width: 0,
      height: 0,
      float32: null,
      float32Rgb: null,
      halfFloatRgba: null,
      digest: "",
      refusal: {
        code: "RGBE_DECODE_REFUSED",
        reason: "Input must be non-empty Uint8Array or ArrayBuffer",
      },
    };
  }

  const res = decodeRgbeHdr({ hdrBytes });
  if (!res || !res.ok) {
    return {
      ok: false,
      width: 0,
      height: 0,
      float32: null,
      float32Rgb: null,
      halfFloatRgba: null,
      digest: "",
      refusal: (res && res.refusal) || {
        code: (res && res.code) || "RGBE_DECODE_REFUSED",
        reason: (res && res.error) || "MoonBit RGBE decoder refused payload",
      },
    };
  }

  if (
    opts &&
    typeof opts.expectedOrientation === "string" &&
    opts.expectedOrientation.length > 0 &&
    res.orientation !== opts.expectedOrientation
  ) {
    return {
      ok: false,
      width: 0,
      height: 0,
      float32: null,
      float32Rgb: null,
      halfFloatRgba: null,
      digest: "",
      refusal: {
        code: "RGBE_ORIENTATION_MISMATCH",
        reason: `Expected RGBE orientation "${opts.expectedOrientation}", got "${res.orientation}"`,
        orientation: res.orientation,
      },
    };
  }

  const width = res.width | 0;
  const height = res.height | 0;
  const pixelCount = width * height;
  const rgbRaw = decodeBase64Bytes(res.rgbBase64 || "");
  const rgbView = new DataView(rgbRaw.buffer, rgbRaw.byteOffset, rgbRaw.byteLength);
  const float32Rgb = new Float32Array(pixelCount * 3);
  const float32Rgba = new Float32Array(pixelCount * 4);
  for (let p = 0; p < pixelCount; p += 1) {
    const byteBase = p * 12;
    const r = byteBase + 12 <= rgbRaw.byteLength ? rgbView.getFloat32(byteBase, true) : 0;
    const g = byteBase + 12 <= rgbRaw.byteLength ? rgbView.getFloat32(byteBase + 4, true) : 0;
    const b = byteBase + 12 <= rgbRaw.byteLength ? rgbView.getFloat32(byteBase + 8, true) : 0;
    const rgbIdx = p * 3;
    float32Rgb[rgbIdx] = r;
    float32Rgb[rgbIdx + 1] = g;
    float32Rgb[rgbIdx + 2] = b;
    const rgbaIdx = p * 4;
    float32Rgba[rgbaIdx] = r;
    float32Rgba[rgbaIdx + 1] = g;
    float32Rgba[rgbaIdx + 2] = b;
    float32Rgba[rgbaIdx + 3] = 1.0;
  }

  let halfFloatRgba = null;
  if (typeof res.halfFloatRgbaBase64 === "string" && res.halfFloatRgbaBase64.length > 0) {
    const hfBytes = decodeBase64Bytes(res.halfFloatRgbaBase64);
    const hfView = new DataView(hfBytes.buffer, hfBytes.byteOffset, hfBytes.byteLength);
    halfFloatRgba = new Uint16Array(pixelCount * 4);
    const count = Math.min(halfFloatRgba.length, (hfBytes.byteLength / 2) | 0);
    for (let i = 0; i < count; i += 1) {
      halfFloatRgba[i] = hfView.getUint16(i * 2, true);
    }
  } else {
    halfFloatRgba = float32ToFloat16Array(float32Rgba);
  }

  return {
    ok: true,
    width,
    height,
    float32: float32Rgba,
    float32Rgb,
    halfFloatRgba,
    digest: res.digest || "",
    hdrSha256: res.hdrSha256 || "",
    halfFloatSha256: res.halfFloatSha256 || "",
    exposure: res.exposure ?? 1.0,
    orientation: res.orientation || "-Y +X",
    clampedCount: res.clampedCount ?? 0,
    refusal: null,
  };
}

/**
 * Rotate a world-space lookup direction into unrotated environment space via R_y(-yawRadians).
 * Matches `mat4RotateY(yawRadians)` in `./math.mjs` so positive yaw rotates the environment
 * identically for diffuse SH, specular PMREM, and blurred skybox sampling (`SWB6-054`).
 */
export function rotateDirectionYawInv(dx, dy, dz, yawRadians, out = [0, 0, 0]) {
  const c = Math.cos(yawRadians || 0);
  const s = Math.sin(yawRadians || 0);
  out[0] = c * dx - s * dz;
  out[1] = dy;
  out[2] = s * dx + c * dz;
  return out;
}

/**
 * Column-major 3x3 inverse yaw rotation matrix R_y(-yawRadians) for GPU shader sampling.
 */
export function makeEnvRotationMatrix3(yawRadians = 0) {
  const c = Math.cos(yawRadians || 0);
  const s = Math.sin(yawRadians || 0);
  return new Float32Array([
    c, 0, s,
    0, 1, 0,
    -s, 0, c,
  ]);
}

/**
 * Exact closed-form Y-axis yaw rotation of the 9-coefficient Ramamoorthi-Hanrahan L2 SH
 * irradiance vector (`Float32Array(27)`). Guarantees:
 *   evalIrradianceSHCpu(rotateIrradianceSHYaw(sh, yaw), n) === evalIrradianceSHCpu(sh, R_y(-yaw) * n)
 * to floating-point precision for every unit normal `n` and angle `yaw`.
 */
export function rotateIrradianceSHYaw(baseSh, yawRadians = 0) {
  const out = new Float32Array(27);
  if (!baseSh || baseSh.length < 27) return out;
  const yaw = Number.isFinite(yawRadians) ? yawRadians : 0;
  if (Math.abs(yaw) < 1e-12) {
    out.set(baseSh.subarray(0, 27));
    return out;
  }
  const c = Math.cos(yaw);
  const s = Math.sin(yaw);
  const c2 = c * c;
  const s2 = s * s;
  const sc = s * c;

  for (let ch = 0; ch < 3; ch += 1) {
    const s0 = baseSh[0 * 3 + ch];
    const s1 = baseSh[1 * 3 + ch];
    const s2v = baseSh[2 * 3 + ch];
    const s3 = baseSh[3 * 3 + ch];
    const s4 = baseSh[4 * 3 + ch];
    const s5 = baseSh[5 * 3 + ch];
    const s6 = baseSh[6 * 3 + ch];
    const s7 = baseSh[7 * 3 + ch];
    const s8 = baseSh[8 * 3 + ch];

    out[0 * 3 + ch] = s0;
    out[1 * 3 + ch] = s1;
    out[2 * 3 + ch] = c * s2v - s * s3;
    out[3 * 3 + ch] = s * s2v + c * s3;
    out[4 * 3 + ch] = c * s4 + s * s5;
    out[5 * 3 + ch] = -s * s4 + c * s5;
    out[6 * 3 + ch] = (c2 - 0.5 * s2) * s6 - 0.5 * sc * s7 + 0.5 * s2 * s8;
    out[7 * 3 + ch] = 6.0 * sc * s6 + (c2 - s2) * s7 - 2.0 * sc * s8;
    out[8 * 3 + ch] = 1.5 * s2 * s6 + 0.5 * sc * s7 + 0.5 * (1.0 + c2) * s8;
  }
  return out;
}

/**
 * Evaluate the 9-coefficient L2 SH diffuse irradiance vector at unit normal `(nx, ny, nz)`.
 * Matches the PBR fragment shader `evalIrradianceSH` identically.
 */
export function evalIrradianceSHCpu(sh, nx, ny, nz, out = [0, 0, 0]) {
  const b0 = 1.0;
  const b1 = ny;
  const b2 = nz;
  const b3 = nx;
  const b4 = nx * ny;
  const b5 = ny * nz;
  const b6 = 3.0 * nz * nz - 1.0;
  const b7 = nx * nz;
  const b8 = nx * nx - ny * ny;
  const basis = [b0, b1, b2, b3, b4, b5, b6, b7, b8];
  for (let ch = 0; ch < 3; ch += 1) {
    let acc = 0.0;
    for (let k = 0; k < 9; k += 1) {
      acc += sh[k * 3 + ch] * basis[k];
    }
    out[ch] = Math.max(0.0, acc);
  }
  return out;
}

// High-contrast photographic studio room profile tuned for dark architectural showcases.
// Bright crisp softboxes and architectural rim strips separated by deep charcoal walls and
// a near-black floor so metals exhibit dramatic specular bands and dark reflective troughs.
export const STUDIO_ROOM_IBL = Object.freeze({
  skyColors: {
    zenith: [0.026, 0.030, 0.042],
    horizon: [0.048, 0.054, 0.068],
    ground: [0.004, 0.0045, 0.006],
    nadirBounce: [0.006, 0.007, 0.010],
  },
  lightCards: [
    // Crisp bright overhead key softbox panel (luminance ~ 7.5, warm neutral)
    {
      dir: [0.28, 0.88, 0.38],
      color: [7.5, 7.2, 6.75],
      width: 0.44,
      height: 0.28,
      softness: 0.08,
    },
    // Sharp high-contrast left warm studio strip ([1.0, 0.78, 0.52] * 4.5)
    {
      dir: [-0.88, 0.26, 0.40],
      color: [4.5, 3.51, 2.34],
      width: 0.14,
      height: 0.62,
      softness: 0.07,
    },
    // Cool architectural cyan-white rim strip ([0.45, 0.82, 1.0] * 4.8)
    {
      dir: [0.76, 0.34, -0.55],
      color: [2.16, 3.936, 4.8],
      width: 0.16,
      height: 0.68,
      softness: 0.07,
    },
    // Rear-left cool kicker strip for dark titanium/obsidian edge separation
    {
      dir: [-0.62, 0.52, -0.58],
      color: [1.35, 2.35, 3.10],
      width: 0.14,
      height: 0.46,
      softness: 0.08,
    },
    // Narrow front-low warm architectural reflection bar
    {
      dir: [0.15, 0.14, 0.98],
      color: [1.15, 1.05, 0.92],
      width: 0.55,
      height: 0.07,
      softness: 0.06,
    },
  ],
});

// Retained for backwards compatibility with earlier scenes.
export const DEFAULT_NOCTURNAL_STUDIO = STUDIO_ROOM_IBL;

const FULLSCREEN_CUBE_VS = `#version 300 es
precision highp float;
out vec2 v_ndc;
void main() {
  vec2 corners[6] = vec2[6](
    vec2(-1.0, -1.0), vec2( 1.0, -1.0), vec2(-1.0,  1.0),
    vec2(-1.0,  1.0), vec2( 1.0, -1.0), vec2( 1.0,  1.0)
  );
  vec2 p = corners[gl_VertexID];
  v_ndc = p;
  gl_Position = vec4(p, 0.0, 1.0);
}
`;

const ENV_PROCEDURAL_FS = `#version 300 es
precision highp float;
uniform int u_face;
uniform float u_envYaw;
uniform vec3 u_zenith;
uniform vec3 u_horizon;
uniform vec3 u_ground;
uniform vec3 u_nadirBounce;
uniform int u_cardCount;
uniform vec3 u_cardDir[8];
uniform vec3 u_cardRight[8];
uniform vec3 u_cardUp[8];
uniform vec3 u_cardColor[8];
uniform vec4 u_cardShape[8]; // (width, height, softness, 0)

in vec2 v_ndc;
out vec4 fragColor;

vec3 cubeFaceDir(int face, vec2 uv) {
  float u = uv.x;
  float v = uv.y;
  vec3 d;
  if (face == 0)      d = vec3( 1.0, -v, -u);
  else if (face == 1) d = vec3(-1.0, -v,  u);
  else if (face == 2) d = vec3( u,  1.0,  v);
  else if (face == 3) d = vec3( u, -1.0, -v);
  else if (face == 4) d = vec3( u, -v,  1.0);
  else                d = vec3(-u, -v, -1.0);
  return normalize(d);
}

vec3 rotateYawInv(vec3 d, float yaw) {
  float c = cos(yaw);
  float s = sin(yaw);
  return vec3(c * d.x - s * d.z, d.y, s * d.x + c * d.z);
}

void main() {
  vec3 dir = rotateYawInv(cubeFaceDir(u_face, v_ndc), u_envYaw);
  float dy = dir.y;
  vec3 col;

  if (dy >= 0.0) {
    float t = pow(dy, 0.55);
    col = mix(u_horizon, u_zenith, t);
    // Subtle dark architectural wall band near horizon, keeping troughs deep charcoal.
    float wallShade = 0.72 + 0.28 * abs(sin(atan(dir.z, dir.x) * 2.0));
    col *= wallShade;
  } else {
    float t = pow(-dy, 0.42);
    col = mix(u_horizon * 0.55, u_ground, t);
    float bounce = pow(-dy, 2.2) * 0.35;
    col += u_nadirBounce * bounce;
  }

  for (int i = 0; i < 8; i++) {
    if (i >= u_cardCount) break;
    float dDot = dot(dir, u_cardDir[i]);
    if (dDot <= 0.05) continue;
    float px = dot(dir, u_cardRight[i]) / dDot;
    float py = dot(dir, u_cardUp[i]) / dDot;
    vec4 sh = u_cardShape[i];
    float ax = abs(px) / sh.x;
    float ay = abs(py) / sh.y;
    float ax2 = ax * ax;
    float ay2 = ay * ay;
    float dist = pow(ax2 * ax2 + ay2 * ay2, 0.25);
    float mask = 1.0 - smoothstep(1.0 - sh.z, 1.0 + sh.z * 1.25, dist);
    if (mask > 0.0001) {
      float w = mask * pow(max(dDot, 0.0), 0.25);
      col += u_cardColor[i] * w;
    }
  }

  fragColor = vec4(max(col, vec3(0.0)), 1.0);
}
`;

const ENV_EQUIRECT_FS = `#version 300 es
precision highp float;
uniform int u_face;
uniform float u_envYaw;
uniform sampler2D u_equirectTex;
in vec2 v_ndc;
out vec4 fragColor;

vec3 cubeFaceDir(int face, vec2 uv) {
  float u = uv.x;
  float v = uv.y;
  vec3 d;
  if (face == 0)      d = vec3( 1.0, -v, -u);
  else if (face == 1) d = vec3(-1.0, -v,  u);
  else if (face == 2) d = vec3( u,  1.0,  v);
  else if (face == 3) d = vec3( u, -1.0, -v);
  else if (face == 4) d = vec3( u, -v,  1.0);
  else                d = vec3(-u, -v, -1.0);
  return normalize(d);
}

vec3 rotateYawInv(vec3 d, float yaw) {
  float c = cos(yaw);
  float s = sin(yaw);
  return vec3(c * d.x - s * d.z, d.y, s * d.x + c * d.z);
}

void main() {
  vec3 dir = rotateYawInv(cubeFaceDir(u_face, v_ndc), u_envYaw);
  float u = atan(dir.z, dir.x) * 0.15915494309 + 0.5;
  float v = 0.5 - asin(clamp(dir.y, -1.0, 1.0)) * 0.31830988618;
  vec3 col = max(texture(u_equirectTex, vec2(u, v)).rgb, vec3(0.0));
  fragColor = vec4(col, 1.0);
}
`;

const PMREM_PREFILTER_FS = `#version 300 es
precision highp float;
uniform int u_face;
uniform float u_roughness;
uniform int u_sampleCount;
uniform float u_envSize;
uniform float u_envMaxMip;
uniform samplerCube u_envMap;

in vec2 v_ndc;
out vec4 fragColor;

const float PI = 3.14159265359;
const float TWO_PI = 6.28318530718;

vec3 cubeFaceDir(int face, vec2 uv) {
  float u = uv.x;
  float v = uv.y;
  vec3 d;
  if (face == 0)      d = vec3( 1.0, -v, -u);
  else if (face == 1) d = vec3(-1.0, -v,  u);
  else if (face == 2) d = vec3( u,  1.0,  v);
  else if (face == 3) d = vec3( u, -1.0, -v);
  else if (face == 4) d = vec3( u, -v,  1.0);
  else                d = vec3(-u, -v, -1.0);
  return normalize(d);
}

float radicalInverseVdC(uint bits) {
  bits = (bits << 16u) | (bits >> 16u);
  bits = ((bits & 0x55555555u) << 1u) | ((bits & 0xAAAAAAAAu) >> 1u);
  bits = ((bits & 0x33333333u) << 2u) | ((bits & 0xCCCCCCCCu) >> 2u);
  bits = ((bits & 0x0F0F0F0Fu) << 4u) | ((bits & 0xF0F0F0F0u) >> 4u);
  bits = ((bits & 0x00FF00FFu) << 8u) | ((bits & 0xFF00FF00u) >> 8u);
  return float(bits) * 2.3283064365386963e-10;
}

void main() {
  vec3 N = cubeFaceDir(u_face, v_ndc);
  if (u_roughness <= 0.001 || u_sampleCount <= 1) {
    fragColor = vec4(max(textureLod(u_envMap, N, 0.0).rgb, vec3(0.0)), 1.0);
    return;
  }

  vec3 V = N;
  vec3 up = abs(N.y) < 0.999 ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, 1.0);
  vec3 T = normalize(cross(up, N));
  vec3 B = cross(N, T);

  float a = u_roughness * u_roughness;
  float a2 = a * a;
  float saTexel = 4.0 * PI / (6.0 * u_envSize * u_envSize);
  float invCount = 1.0 / float(u_sampleCount);

  vec3 acc = vec3(0.0);
  float totalW = 0.0;

  for (int i = 0; i < 128; i++) {
    if (i >= u_sampleCount) break;
    float xi1 = float(i) * invCount;
    float xi2 = radicalInverseVdC(uint(i));
    float phi = TWO_PI * xi1;
    float cosTheta = sqrt((1.0 - xi2) / max(1.0 + (a2 - 1.0) * xi2, 1e-6));
    float sinTheta = sqrt(max(0.0, 1.0 - cosTheta * cosTheta));

    vec3 H = normalize(T * (cos(phi) * sinTheta) + B * (sin(phi) * sinTheta) + N * cosTheta);
    float VoH = max(dot(V, H), 0.0);
    vec3 L = normalize(2.0 * VoH * H - V);
    float NoL = max(dot(N, L), 0.0);

    if (NoL > 0.0) {
      float NoH = max(dot(N, H), 0.0);
      float denom = (NoH * NoH) * (a2 - 1.0) + 1.0;
      float D = a2 / max(PI * denom * denom, 1e-6);
      float pdf = max((D * NoH) / max(4.0 * VoH, 1e-5), 1e-5);
      float saSample = invCount / pdf;
      float mipLevel = clamp(0.5 * log2(max(saSample / saTexel, 1e-6)), 0.0, u_envMaxMip);
      acc += textureLod(u_envMap, L, mipLevel).rgb * NoL;
      totalW += NoL;
    }
  }

  fragColor = vec4(acc / max(totalW, 1e-5), 1.0);
}
`;

// Optional blurred 3D skybox background shader sampling the yaw-coherent PMREM cubemap at `u_blurMip`.
const SKYBOX_BACKGROUND_VS = `#version 300 es
precision highp float;
out vec2 v_ndc;
void main() {
  vec2 corners[6] = vec2[6](
    vec2(-1.0, -1.0), vec2( 1.0, -1.0), vec2(-1.0,  1.0),
    vec2(-1.0,  1.0), vec2( 1.0, -1.0), vec2( 1.0,  1.0)
  );
  vec2 p = corners[gl_VertexID];
  v_ndc = p;
  gl_Position = vec4(p, 1.0, 1.0);
}
`;

const SKYBOX_BACKGROUND_FS = `#version 300 es
precision highp float;
uniform samplerCube u_prefilterMap;
uniform mat4 u_invViewProj;
uniform float u_blurMip;
uniform float u_intensity;
in vec2 v_ndc;
out vec4 fragColor;

void main() {
  vec4 nearP = u_invViewProj * vec4(v_ndc, -1.0, 1.0);
  vec4 farP = u_invViewProj * vec4(v_ndc, 1.0, 1.0);
  vec3 dir = normalize((farP.xyz / max(abs(farP.w), 1e-6)) - (nearP.xyz / max(abs(nearP.w), 1e-6)));
  vec3 col = max(textureLod(u_prefilterMap, dir, u_blurMip).rgb, vec3(0.0)) * u_intensity;
  fragColor = vec4(col, 1.0);
}
`;

function compileIblProgram(gl, vsSrc, fsSrc, label) {
  const vs = gl.createShader(gl.VERTEX_SHADER);
  gl.shaderSource(vs, vsSrc);
  gl.compileShader(vs);
  if (!gl.getShaderParameter(vs, gl.COMPILE_STATUS)) {
    const log = gl.getShaderInfoLog(vs) || "compile error";
    gl.deleteShader(vs);
    throw new Error(`IBL VS (${label}): ${log}`);
  }
  const fs = gl.createShader(gl.FRAGMENT_SHADER);
  gl.shaderSource(fs, fsSrc);
  gl.compileShader(fs);
  if (!gl.getShaderParameter(fs, gl.COMPILE_STATUS)) {
    const log = gl.getShaderInfoLog(fs) || "compile error";
    gl.deleteShader(vs);
    gl.deleteShader(fs);
    throw new Error(`IBL FS (${label}): ${log}`);
  }
  const prog = gl.createProgram();
  gl.attachShader(prog, vs);
  gl.attachShader(prog, fs);
  gl.linkProgram(prog);
  gl.deleteShader(vs);
  gl.deleteShader(fs);
  if (!gl.getProgramParameter(prog, gl.LINK_STATUS)) {
    const log = gl.getProgramInfoLog(prog) || "link error";
    gl.deleteProgram(prog);
    throw new Error(`IBL link (${label}): ${log}`);
  }
  return prog;
}

function normalize3(v) {
  const len = Math.hypot(v[0], v[1], v[2]) || 1;
  return [v[0] / len, v[1] / len, v[2] / len];
}

function buildLightCardBasis(rawCard) {
  const dir = normalize3(rawCard.dir || [0, 1, 0]);
  const upRef = Math.abs(dir[1]) < 0.95 ? [0, 1, 0] : [0, 0, 1];
  const rx = upRef[1] * dir[2] - upRef[2] * dir[1];
  const ry = upRef[2] * dir[0] - upRef[0] * dir[2];
  const rz = upRef[0] * dir[1] - upRef[1] * dir[0];
  const right = normalize3([rx, ry, rz]);
  const up = [
    dir[1] * right[2] - dir[2] * right[1],
    dir[2] * right[0] - dir[0] * right[2],
    dir[0] * right[1] - dir[1] * right[0],
  ];
  const radius = rawCard.radius ?? 0.35;
  return {
    dir,
    right,
    up,
    color: rawCard.color || [3.0, 3.0, 3.0],
    width: Math.max(0.04, rawCard.width ?? radius),
    height: Math.max(0.04, rawCard.height ?? radius),
    softness: Math.max(0.02, rawCard.softness ?? 0.08),
  };
}

function smoothstep(edge0, edge1, x) {
  const t = Math.max(0, Math.min(1, (x - edge0) / (edge1 - edge0)));
  return t * t * (3 - 2 * t);
}

function evaluateStudioEnv(dx, dy, dz, skyColors, cards, out) {
  let r = 0;
  let g = 0;
  let b = 0;

  if (dy >= 0) {
    const t = Math.pow(dy, 0.55);
    const wallShade = 0.72 + 0.28 * Math.abs(Math.sin(Math.atan2(dz, dx) * 2.0));
    r = (skyColors.horizon[0] * (1 - t) + skyColors.zenith[0] * t) * wallShade;
    g = (skyColors.horizon[1] * (1 - t) + skyColors.zenith[1] * t) * wallShade;
    b = (skyColors.horizon[2] * (1 - t) + skyColors.zenith[2] * t) * wallShade;
  } else {
    const t = Math.pow(-dy, 0.42);
    r = skyColors.horizon[0] * 0.55 * (1 - t) + skyColors.ground[0] * t;
    g = skyColors.horizon[1] * 0.55 * (1 - t) + skyColors.ground[1] * t;
    b = skyColors.horizon[2] * 0.55 * (1 - t) + skyColors.ground[2] * t;
    const bounce = Math.pow(-dy, 2.2) * 0.35;
    r += skyColors.nadirBounce[0] * bounce;
    g += skyColors.nadirBounce[1] * bounce;
    b += skyColors.nadirBounce[2] * bounce;
  }

  for (let i = 0; i < cards.length; i += 1) {
    const c = cards[i];
    const dDot = dx * c.dir[0] + dy * c.dir[1] + dz * c.dir[2];
    if (dDot <= 0.05) continue;
    const px = (dx * c.right[0] + dy * c.right[1] + dz * c.right[2]) / dDot;
    const py = (dx * c.up[0] + dy * c.up[1] + dz * c.up[2]) / dDot;
    const ax = Math.abs(px) / c.width;
    const ay = Math.abs(py) / c.height;
    const ax2 = ax * ax;
    const ay2 = ay * ay;
    const dist = Math.pow(ax2 * ax2 + ay2 * ay2, 0.25);
    const mask = 1.0 - smoothstep(1.0 - c.softness, 1.0 + c.softness * 1.25, dist);
    if (mask > 0.0001) {
      const w = mask * Math.pow(Math.max(0, dDot), 0.25);
      r += c.color[0] * w;
      g += c.color[1] * w;
      b += c.color[2] * w;
    }
  }

  out[0] = Math.max(0, r);
  out[1] = Math.max(0, g);
  out[2] = Math.max(0, b);
}

function sampleEquirectCpu(data, width, height, channels, dx, dy, dz, out) {
  let u = Math.atan2(dz, dx) / TWO_PI + 0.5;
  u = ((u % 1.0) + 1.0) % 1.0;
  const v = Math.max(0, Math.min(1, 0.5 - Math.asin(Math.max(-1, Math.min(1, dy))) / PI));
  const fx = u * width - 0.5;
  const fy = v * height - 0.5;
  const x0 = ((Math.floor(fx) % width) + width) % width;
  const x1 = (x0 + 1) % width;
  const y0 = Math.max(0, Math.min(height - 1, Math.floor(fy)));
  const y1 = Math.max(0, Math.min(height - 1, y0 + 1));
  const tx = fx - Math.floor(fx);
  const ty = Math.max(0, Math.min(1, fy - y0));

  const i00 = (y0 * width + x0) * channels;
  const i10 = (y0 * width + x1) * channels;
  const i01 = (y1 * width + x0) * channels;
  const i11 = (y1 * width + x1) * channels;
  const w00 = (1 - tx) * (1 - ty);
  const w10 = tx * (1 - ty);
  const w01 = (1 - tx) * ty;
  const w11 = tx * ty;

  out[0] = Math.max(0, data[i00] * w00 + data[i10] * w10 + data[i01] * w01 + data[i11] * w11);
  out[1] = Math.max(
    0,
    data[i00 + 1] * w00 + data[i10 + 1] * w10 + data[i01 + 1] * w01 + data[i11 + 1] * w11,
  );
  out[2] = Math.max(
    0,
    data[i00 + 2] * w00 + data[i10 + 2] * w10 + data[i01 + 2] * w01 + data[i11 + 2] * w11,
  );
}

function radicalInverseVdC(bits) {
  let b = bits >>> 0;
  b = ((b << 16) | (b >>> 16)) >>> 0;
  b = (((b & 0x55555555) << 1) | ((b & 0xaaaaaaaa) >>> 1)) >>> 0;
  b = (((b & 0x33333333) << 2) | ((b & 0xcccccccc) >>> 2)) >>> 0;
  b = (((b & 0x0f0f0f0f) << 4) | ((b & 0xf0f0f0f0) >>> 4)) >>> 0;
  b = (((b & 0x00ff00ff) << 8) | ((b & 0xff00ff00) >>> 8)) >>> 0;
  return b * 2.3283064365386963e-10;
}

function buildBrdfLutFloat32(size = 64, samples = 64) {
  const data = new Float32Array(size * size * 4);
  for (let y = 0; y < size; y += 1) {
    const roughness = Math.max(0.001, (y + 0.5) / size);
    const a = roughness * roughness;
    const a2 = a * a;
    const k = roughness * roughness * 0.5;
    const oneMinusK = 1.0 - k;

    for (let x = 0; x < size; x += 1) {
      const noV = Math.max(0.001, (x + 0.5) / size);
      const vx = Math.sqrt(Math.max(0.0, 1.0 - noV * noV));
      const vz = noV;
      const g1v = noV / (noV * oneMinusK + k);

      let accA = 0.0;
      let accB = 0.0;
      for (let i = 0; i < samples; i += 1) {
        const xi1 = i / samples;
        const xi2 = radicalInverseVdC(i);
        const phi = TWO_PI * xi1;
        const cosTheta = Math.sqrt((1.0 - xi2) / (1.0 + (a2 - 1.0) * xi2));
        const sinTheta = Math.sqrt(Math.max(0.0, 1.0 - cosTheta * cosTheta));

        const hx = Math.cos(phi) * sinTheta;
        const hz = cosTheta;

        const vDotH = Math.max(0.0, vx * hx + vz * hz);
        const lz = 2.0 * vDotH * hz - vz;
        if (lz > 0.0) {
          const noL = lz;
          const noH = Math.max(hz, 1e-5);
          const g1l = noL / (noL * oneMinusK + k);
          const gVis = (g1v * g1l * vDotH) / Math.max(noH * noV, 1e-6);
          const oneMinusVoH = 1.0 - vDotH;
          const fc = oneMinusVoH * oneMinusVoH * oneMinusVoH * oneMinusVoH * oneMinusVoH;
          accA += (1.0 - fc) * gVis;
          accB += fc * gVis;
        }
      }

      const idx = (y * size + x) * 4;
      data[idx] = accA / samples;
      data[idx + 1] = accB / samples;
      data[idx + 2] = 0.0;
      data[idx + 3] = 1.0;
    }
  }
  return data;
}

function uploadBrdfLut(gl, lutSize = 64) {
  const brdfF32 = buildBrdfLutFloat32(lutSize, 64);
  const brdfF16 = float32ToFloat16Array(brdfF32);
  const brdfLutTexture = gl.createTexture();
  gl.bindTexture(gl.TEXTURE_2D, brdfLutTexture);
  gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, 0);
  gl.pixelStorei(gl.UNPACK_ALIGNMENT, 1);
  gl.texImage2D(
    gl.TEXTURE_2D,
    0,
    gl.RGBA16F,
    lutSize,
    lutSize,
    0,
    gl.RGBA,
    gl.HALF_FLOAT,
    brdfF16,
  );
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
  gl.bindTexture(gl.TEXTURE_2D, null);
  return brdfLutTexture;
}

function cubeFaceDirection(face, u, v, out) {
  let x = 0,
    y = 0,
    z = 0;
  switch (face) {
    case 0:
      x = 1;
      y = -v;
      z = -u;
      break;
    case 1:
      x = -1;
      y = -v;
      z = u;
      break;
    case 2:
      x = u;
      y = 1;
      z = v;
      break;
    case 3:
      x = u;
      y = -1;
      z = -v;
      break;
    case 4:
      x = u;
      y = -v;
      z = 1;
      break;
    case 5:
      x = -u;
      y = -v;
      z = -1;
      break;
    default:
      x = 0;
      y = 1;
      z = 0;
      break;
  }
  const invLen = 1.0 / Math.hypot(x, y, z);
  out[0] = x * invLen;
  out[1] = y * invLen;
  out[2] = z * invLen;
}

// Compute Ramamoorthi-Hanrahan L2 Spherical Harmonics diffuse irradiance (divided by PI).
function computeIrradianceSHFromSampler(evalFn) {
  const sh = new Float32Array(27);
  const size = 16;
  const dir = new Float32Array(3);
  const col = new Float32Array(3);

  const c0 = 0.28209479177387814;
  const c1 = 0.4886025119029199;
  const c2 = 1.0925484305920792;
  const c3 = 0.31539156525252005;
  const c4 = 0.5462742152960396;
  const basis = new Float32Array(9);

  for (let face = 0; face < 6; face += 1) {
    for (let y = 0; y < size; y += 1) {
      const v = ((y + 0.5) / size) * 2.0 - 1.0;
      for (let x = 0; x < size; x += 1) {
        const u = ((x + 0.5) / size) * 2.0 - 1.0;
        cubeFaceDirection(face, u, v, dir);
        const dx = dir[0],
          dy = dir[1],
          dz = dir[2];
        const tmp = 1.0 + u * u + v * v;
        const dOmega = 4.0 / (size * size * tmp * Math.sqrt(tmp));

        evalFn(dx, dy, dz, col);

        basis[0] = c0;
        basis[1] = c1 * dy;
        basis[2] = c1 * dz;
        basis[3] = c1 * dx;
        basis[4] = c2 * dx * dy;
        basis[5] = c2 * dy * dz;
        basis[6] = c3 * (3.0 * dz * dz - 1.0);
        basis[7] = c2 * dx * dz;
        basis[8] = c4 * (dx * dx - dy * dy);

        for (let b = 0; b < 9; b += 1) {
          const w = basis[b] * dOmega;
          sh[b * 3] += col[0] * w;
          sh[b * 3 + 1] += col[1] * w;
          sh[b * 3 + 2] += col[2] * w;
        }
      }
    }
  }

  const bandScale = [
    1.0 * c0,
    (2.0 / 3.0) * c1,
    (2.0 / 3.0) * c1,
    (2.0 / 3.0) * c1,
    0.25 * c2,
    0.25 * c2,
    0.25 * c3,
    0.25 * c2,
    0.25 * c4,
  ];
  for (let b = 0; b < 9; b += 1) {
    sh[b * 3] *= bandScale[b];
    sh[b * 3 + 1] *= bandScale[b];
    sh[b * 3 + 2] *= bandScale[b];
  }
  return sh;
}

// CPU fallback prefilter if driver lacks EXT_color_buffer_float/half_float.
function bakePrefilterCpuFallback(gl, baseSize, mipLevels, evalFn) {
  const prefilterCubemap = gl.createTexture();
  gl.bindTexture(gl.TEXTURE_CUBE_MAP, prefilterCubemap);
  gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, 0);
  gl.pixelStorei(gl.UNPACK_ALIGNMENT, 1);

  const dir = new Float32Array(3);
  const sampleCol = new Float32Array(3);
  const samplesPerMip = [1, 16, 24, 32, 32, 32, 32, 32];

  for (let mip = 0; mip < mipLevels; mip += 1) {
    const mipSize = Math.max(2, baseSize >> mip);
    const roughness = mip / Math.max(1, mipLevels - 1);
    const a = roughness * roughness;
    const a2 = a * a;
    const nSamples = samplesPerMip[mip] || 24;

    for (let face = 0; face < 6; face += 1) {
      const out = new Float32Array(mipSize * mipSize * 4);
      for (let y = 0; y < mipSize; y += 1) {
        const v = ((y + 0.5) / mipSize) * 2.0 - 1.0;
        for (let x = 0; x < mipSize; x += 1) {
          const u = ((x + 0.5) / mipSize) * 2.0 - 1.0;
          cubeFaceDirection(face, u, v, dir);
          const nx = dir[0],
            ny = dir[1],
            nz = dir[2];
          const idx = (y * mipSize + x) * 4;

          if (roughness <= 0.001 || nSamples <= 1) {
            evalFn(nx, ny, nz, sampleCol);
            out[idx] = sampleCol[0];
            out[idx + 1] = sampleCol[1];
            out[idx + 2] = sampleCol[2];
            out[idx + 3] = 1.0;
            continue;
          }

          const upY = Math.abs(ny) < 0.999 ? 1 : 0;
          const upZ = Math.abs(ny) < 0.999 ? 0 : 1;
          let tx = upY * nz - upZ * ny;
          let ty = upZ * nx;
          let tz = -upY * nx;
          const tInv = 1.0 / (Math.hypot(tx, ty, tz) || 1);
          tx *= tInv;
          ty *= tInv;
          tz *= tInv;
          const bx = ny * tz - nz * ty;
          const by = nz * tx - nx * tz;
          const bz = nx * ty - ny * tx;

          let accR = 0,
            accG = 0,
            accB = 0,
            totalW = 0;
          for (let i = 0; i < nSamples; i += 1) {
            const phi = TWO_PI * (i / nSamples);
            const xi2 = radicalInverseVdC(i);
            const cosTheta = Math.sqrt((1.0 - xi2) / (1.0 + (a2 - 1.0) * xi2));
            const sinTheta = Math.sqrt(Math.max(0.0, 1.0 - cosTheta * cosTheta));
            const lx = Math.cos(phi) * sinTheta;
            const ly = Math.sin(phi) * sinTheta;
            const lz = cosTheta;
            const hx = tx * lx + bx * ly + nx * lz;
            const hy = ty * lx + by * ly + ny * lz;
            const hz = tz * lx + bz * ly + nz * lz;
            const vDotH = nx * hx + ny * hy + nz * hz;
            const sx = 2.0 * vDotH * hx - nx;
            const sy = 2.0 * vDotH * hy - ny;
            const sz = 2.0 * vDotH * hz - nz;
            const noL = nx * sx + ny * sy + nz * sz;
            if (noL > 0.0) {
              evalFn(sx, sy, sz, sampleCol);
              accR += sampleCol[0] * noL;
              accG += sampleCol[1] * noL;
              accB += sampleCol[2] * noL;
              totalW += noL;
            }
          }
          const invW = totalW > 1e-6 ? 1.0 / totalW : 1.0;
          out[idx] = accR * invW;
          out[idx + 1] = accG * invW;
          out[idx + 2] = accB * invW;
          out[idx + 3] = 1.0;
        }
      }
      const faceF16 = float32ToFloat16Array(out);
      gl.texImage2D(
        gl.TEXTURE_CUBE_MAP_POSITIVE_X + face,
        mip,
        gl.RGBA16F,
        mipSize,
        mipSize,
        0,
        gl.RGBA,
        gl.HALF_FLOAT,
        faceF16,
      );
    }
  }

  gl.texParameteri(gl.TEXTURE_CUBE_MAP, gl.TEXTURE_BASE_LEVEL, 0);
  gl.texParameteri(gl.TEXTURE_CUBE_MAP, gl.TEXTURE_MAX_LEVEL, mipLevels - 1);
  gl.texParameteri(gl.TEXTURE_CUBE_MAP, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR);
  gl.texParameteri(gl.TEXTURE_CUBE_MAP, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
  gl.texParameteri(gl.TEXTURE_CUBE_MAP, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
  gl.texParameteri(gl.TEXTURE_CUBE_MAP, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
  gl.texParameteri(gl.TEXTURE_CUBE_MAP, gl.TEXTURE_WRAP_R, gl.CLAMP_TO_EDGE);
  gl.bindTexture(gl.TEXTURE_CUBE_MAP, null);
  return prefilterCubemap;
}

// Fast GPU WebGL2 PMREM GGX baker: renders 6 faces x 8 mips (256..2) into RGBA16F cubemap.
function bakePrefilterGpu(gl, baseSize, mipLevels, renderSourceFace) {
  const canRenderFloat = Boolean(
    gl.getExtension("EXT_color_buffer_float") || gl.getExtension("EXT_color_buffer_half_float"),
  );
  if (!canRenderFloat) return null;

  const fbo = gl.createFramebuffer();
  const emptyVao = gl.createVertexArray();
  const envCube = gl.createTexture();
  const prefilterCubemap = gl.createTexture();
  let prefilterProg = null;

  const cleanupTemp = () => {
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
    gl.bindVertexArray(null);
    gl.bindTexture(gl.TEXTURE_CUBE_MAP, null);
    gl.deleteFramebuffer(fbo);
    gl.deleteVertexArray(emptyVao);
    gl.deleteTexture(envCube);
    if (prefilterProg) gl.deleteProgram(prefilterProg);
  };

  try {
    // 1. Allocate source envCube (baseSize x baseSize RGBA16F + mipmap chain for filtered IS).
    gl.bindTexture(gl.TEXTURE_CUBE_MAP, envCube);
    for (let face = 0; face < 6; face += 1) {
      gl.texImage2D(
        gl.TEXTURE_CUBE_MAP_POSITIVE_X + face,
        0,
        gl.RGBA16F,
        baseSize,
        baseSize,
        0,
        gl.RGBA,
        gl.HALF_FLOAT,
        null,
      );
    }
    gl.texParameteri(gl.TEXTURE_CUBE_MAP, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR);
    gl.texParameteri(gl.TEXTURE_CUBE_MAP, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
    gl.texParameteri(gl.TEXTURE_CUBE_MAP, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_CUBE_MAP, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_CUBE_MAP, gl.TEXTURE_WRAP_R, gl.CLAMP_TO_EDGE);

    gl.bindFramebuffer(gl.FRAMEBUFFER, fbo);
    gl.framebufferTexture2D(
      gl.FRAMEBUFFER,
      gl.COLOR_ATTACHMENT0,
      gl.TEXTURE_CUBE_MAP_POSITIVE_X,
      envCube,
      0,
    );
    if (gl.checkFramebufferStatus(gl.FRAMEBUFFER) !== gl.FRAMEBUFFER_COMPLETE) {
      gl.deleteTexture(prefilterCubemap);
      cleanupTemp();
      return null;
    }

    gl.disable(gl.DEPTH_TEST);
    gl.depthMask(false);
    gl.disable(gl.CULL_FACE);
    gl.disable(gl.BLEND);
    gl.disable(gl.SCISSOR_TEST);
    gl.colorMask(true, true, true, true);
    gl.bindVertexArray(emptyVao);

    gl.viewport(0, 0, baseSize, baseSize);
    for (let face = 0; face < 6; face += 1) {
      gl.framebufferTexture2D(
        gl.FRAMEBUFFER,
        gl.COLOR_ATTACHMENT0,
        gl.TEXTURE_CUBE_MAP_POSITIVE_X + face,
        envCube,
        0,
      );
      renderSourceFace(face);
    }

    // Generate mip chain on source envCube for noise-free filtered importance sampling.
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
    gl.bindTexture(gl.TEXTURE_CUBE_MAP, envCube);
    gl.generateMipmap(gl.TEXTURE_CUBE_MAP);

    // 2. Allocate destination prefilterCubemap (mip 0..mipLevels-1: 256..2).
    gl.bindTexture(gl.TEXTURE_CUBE_MAP, prefilterCubemap);
    for (let mip = 0; mip < mipLevels; mip += 1) {
      const mipSize = Math.max(2, baseSize >> mip);
      for (let face = 0; face < 6; face += 1) {
        gl.texImage2D(
          gl.TEXTURE_CUBE_MAP_POSITIVE_X + face,
          mip,
          gl.RGBA16F,
          mipSize,
          mipSize,
          0,
          gl.RGBA,
          gl.HALF_FLOAT,
          null,
        );
      }
    }
    gl.texParameteri(gl.TEXTURE_CUBE_MAP, gl.TEXTURE_BASE_LEVEL, 0);
    gl.texParameteri(gl.TEXTURE_CUBE_MAP, gl.TEXTURE_MAX_LEVEL, mipLevels - 1);
    gl.texParameteri(gl.TEXTURE_CUBE_MAP, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR);
    gl.texParameteri(gl.TEXTURE_CUBE_MAP, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
    gl.texParameteri(gl.TEXTURE_CUBE_MAP, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_CUBE_MAP, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_CUBE_MAP, gl.TEXTURE_WRAP_R, gl.CLAMP_TO_EDGE);

    // 3. Prefilter all 6 faces x mipLevels with GGX filtered importance sampling on GPU.
    prefilterProg = compileIblProgram(gl, FULLSCREEN_CUBE_VS, PMREM_PREFILTER_FS, "pmrem_prefilter");
    const locFace = gl.getUniformLocation(prefilterProg, "u_face");
    const locRough = gl.getUniformLocation(prefilterProg, "u_roughness");
    const locSamples = gl.getUniformLocation(prefilterProg, "u_sampleCount");
    const locEnvSize = gl.getUniformLocation(prefilterProg, "u_envSize");
    const locEnvMaxMip = gl.getUniformLocation(prefilterProg, "u_envMaxMip");
    const locEnvMap = gl.getUniformLocation(prefilterProg, "u_envMap");

    const envMaxMip = Math.floor(Math.log2(baseSize));
    const samplesPerMip = [1, 32, 48, 64, 64, 64, 64, 64];

    gl.useProgram(prefilterProg);
    gl.activeTexture(gl.TEXTURE0);
    gl.bindTexture(gl.TEXTURE_CUBE_MAP, envCube);
    gl.uniform1i(locEnvMap, 0);
    gl.uniform1f(locEnvSize, baseSize);
    gl.uniform1f(locEnvMaxMip, envMaxMip);
    gl.bindFramebuffer(gl.FRAMEBUFFER, fbo);
    gl.bindVertexArray(emptyVao);

    for (let mip = 0; mip < mipLevels; mip += 1) {
      const mipSize = Math.max(2, baseSize >> mip);
      const roughness = mip / Math.max(1, mipLevels - 1);
      const nSamples = samplesPerMip[mip] || 64;
      gl.viewport(0, 0, mipSize, mipSize);
      gl.uniform1f(locRough, roughness);
      gl.uniform1i(locSamples, nSamples);
      for (let face = 0; face < 6; face += 1) {
        gl.framebufferTexture2D(
          gl.FRAMEBUFFER,
          gl.COLOR_ATTACHMENT0,
          gl.TEXTURE_CUBE_MAP_POSITIVE_X + face,
          prefilterCubemap,
          mip,
        );
        gl.uniform1i(locFace, face);
        gl.drawArrays(gl.TRIANGLES, 0, 6);
      }
    }

    cleanupTemp();
    return prefilterCubemap;
  } catch (err) {
    gl.deleteTexture(prefilterCubemap);
    cleanupTemp();
    throw err;
  }
}

function bakeStudioPrefilterCubemap(gl, baseSize, mipLevels, skyColors, cards, yawRadians) {
  const procProg = compileIblProgram(gl, FULLSCREEN_CUBE_VS, ENV_PROCEDURAL_FS, "env_procedural");
  const locFace = gl.getUniformLocation(procProg, "u_face");
  const locYaw = gl.getUniformLocation(procProg, "u_envYaw");
  const cardDir = new Float32Array(MAX_LIGHT_CARDS * 3);
  const cardRight = new Float32Array(MAX_LIGHT_CARDS * 3);
  const cardUp = new Float32Array(MAX_LIGHT_CARDS * 3);
  const cardColor = new Float32Array(MAX_LIGHT_CARDS * 3);
  const cardShape = new Float32Array(MAX_LIGHT_CARDS * 4);
  for (let i = 0; i < cards.length; i += 1) {
    const c = cards[i];
    cardDir.set(c.dir, i * 3);
    cardRight.set(c.right, i * 3);
    cardUp.set(c.up, i * 3);
    cardColor.set(c.color, i * 3);
    cardShape[i * 4] = c.width;
    cardShape[i * 4 + 1] = c.height;
    cardShape[i * 4 + 2] = c.softness;
    cardShape[i * 4 + 3] = 0.0;
  }

  let prefilterCubemap = null;
  try {
    prefilterCubemap = bakePrefilterGpu(gl, baseSize, mipLevels, (face) => {
      if (face === 0) {
        gl.useProgram(procProg);
        gl.uniform1f(locYaw, yawRadians);
        gl.uniform3fv(gl.getUniformLocation(procProg, "u_zenith"), skyColors.zenith);
        gl.uniform3fv(gl.getUniformLocation(procProg, "u_horizon"), skyColors.horizon);
        gl.uniform3fv(gl.getUniformLocation(procProg, "u_ground"), skyColors.ground);
        gl.uniform3fv(gl.getUniformLocation(procProg, "u_nadirBounce"), skyColors.nadirBounce);
        gl.uniform1i(gl.getUniformLocation(procProg, "u_cardCount"), cards.length);
        gl.uniform3fv(gl.getUniformLocation(procProg, "u_cardDir[0]"), cardDir);
        gl.uniform3fv(gl.getUniformLocation(procProg, "u_cardRight[0]"), cardRight);
        gl.uniform3fv(gl.getUniformLocation(procProg, "u_cardUp[0]"), cardUp);
        gl.uniform3fv(gl.getUniformLocation(procProg, "u_cardColor[0]"), cardColor);
        gl.uniform4fv(gl.getUniformLocation(procProg, "u_cardShape[0]"), cardShape);
      }
      gl.uniform1i(locFace, face);
      gl.drawArrays(gl.TRIANGLES, 0, 6);
    });
  } finally {
    gl.deleteProgram(procProg);
  }

  if (!prefilterCubemap) {
    const tmp = [0, 0, 0];
    const evalRot = (dx, dy, dz, out) => {
      rotateDirectionYawInv(dx, dy, dz, yawRadians, tmp);
      evaluateStudioEnv(tmp[0], tmp[1], tmp[2], skyColors, cards, out);
    };
    prefilterCubemap = bakePrefilterCpuFallback(
      gl,
      Math.min(baseSize, 64),
      Math.min(mipLevels, 6),
      evalRot,
    );
  }
  return prefilterCubemap;
}

function bakeEquirectPrefilterCubemap(gl, rgbaF32, w, h, baseSize, mipLevels, yawRadians) {
  const rgbaF16 = float32ToFloat16Array(rgbaF32);
  const equirectTex = gl.createTexture();
  gl.bindTexture(gl.TEXTURE_2D, equirectTex);
  gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, 0);
  gl.pixelStorei(gl.UNPACK_ALIGNMENT, 1);
  gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA16F, w, h, 0, gl.RGBA, gl.HALF_FLOAT, rgbaF16);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.REPEAT);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
  gl.bindTexture(gl.TEXTURE_2D, null);

  const eqProg = compileIblProgram(gl, FULLSCREEN_CUBE_VS, ENV_EQUIRECT_FS, "env_equirect");
  const locFace = gl.getUniformLocation(eqProg, "u_face");
  const locYaw = gl.getUniformLocation(eqProg, "u_envYaw");
  const locTex = gl.getUniformLocation(eqProg, "u_equirectTex");

  let prefilterCubemap = null;
  try {
    prefilterCubemap = bakePrefilterGpu(gl, baseSize, mipLevels, (face) => {
      if (face === 0) {
        gl.useProgram(eqProg);
        gl.uniform1f(locYaw, yawRadians);
        gl.activeTexture(gl.TEXTURE0);
        gl.bindTexture(gl.TEXTURE_2D, equirectTex);
        gl.uniform1i(locTex, 0);
      }
      gl.uniform1i(locFace, face);
      gl.drawArrays(gl.TRIANGLES, 0, 6);
    });
  } finally {
    gl.deleteProgram(eqProg);
    gl.deleteTexture(equirectTex);
  }

  if (!prefilterCubemap) {
    const tmp = [0, 0, 0];
    const evalRot = (dx, dy, dz, out) => {
      rotateDirectionYawInv(dx, dy, dz, yawRadians, tmp);
      sampleEquirectCpu(rgbaF32, w, h, 4, tmp[0], tmp[1], tmp[2], out);
    };
    prefilterCubemap = bakePrefilterCpuFallback(
      gl,
      Math.min(baseSize, 64),
      Math.min(mipLevels, 6),
      evalRot,
    );
  }
  return prefilterCubemap;
}

function normalizeEquirectToRgba(float32Rgba, w, h) {
  const channels = float32Rgba.length >= w * h * 4 ? 4 : 3;
  if (channels === 4) return float32Rgba;
  const rgbaF32 = new Float32Array(w * h * 4);
  for (let i = 0, p = 0; i < w * h; i += 1, p += 3) {
    rgbaF32[i * 4] = float32Rgba[p];
    rgbaF32[i * 4 + 1] = float32Rgba[p + 1];
    rgbaF32[i * 4 + 2] = float32Rgba[p + 2];
    rgbaF32[i * 4 + 3] = 1.0;
  }
  return rgbaF32;
}

function renderSkyboxPass(gl, state, invViewProjMat4, opts = {}) {
  const bg = state.skyboxBackground;
  if (!bg || !bg.enabled) {
    state.lastSkyboxDrawCount = 0;
    return { drawn: false, drawCount: 0, blurMip: bg ? bg.blurMip : 0 };
  }
  if (!gl || !state.prefilterCubemap) {
    state.lastSkyboxDrawCount = 0;
    return { drawn: false, drawCount: 0, blurMip: bg.blurMip };
  }
  if (!state._skyboxProg) {
    state._skyboxProg = compileIblProgram(
      gl,
      SKYBOX_BACKGROUND_VS,
      SKYBOX_BACKGROUND_FS,
      "skybox_background",
    );
    state._skyboxVao = gl.createVertexArray();
    state._skyboxLoc = {
      prefilterMap: gl.getUniformLocation(state._skyboxProg, "u_prefilterMap"),
      invViewProj: gl.getUniformLocation(state._skyboxProg, "u_invViewProj"),
      blurMip: gl.getUniformLocation(state._skyboxProg, "u_blurMip"),
      intensity: gl.getUniformLocation(state._skyboxProg, "u_intensity"),
    };
  }

  const clampedMip = Math.max(0, Math.min(state.maxMipLevel, bg.blurMip ?? 0));
  const intensity = opts.intensity ?? bg.intensity ?? 1.0;

  gl.enable(gl.DEPTH_TEST);
  gl.depthFunc(gl.LEQUAL);
  gl.depthMask(false);
  gl.disable(gl.CULL_FACE);
  gl.disable(gl.BLEND);

  gl.useProgram(state._skyboxProg);
  gl.bindVertexArray(state._skyboxVao);
  gl.activeTexture(gl.TEXTURE0);
  gl.bindTexture(gl.TEXTURE_CUBE_MAP, state.prefilterCubemap);
  gl.uniform1i(state._skyboxLoc.prefilterMap, 0);
  gl.uniformMatrix4fv(state._skyboxLoc.invViewProj, false, invViewProjMat4);
  gl.uniform1f(state._skyboxLoc.blurMip, clampedMip);
  gl.uniform1f(state._skyboxLoc.intensity, intensity);
  gl.drawArrays(gl.TRIANGLES, 0, 6);

  gl.bindVertexArray(null);
  gl.depthFunc(gl.LESS);
  gl.depthMask(true);

  state.lastSkyboxDrawCount = 1;
  return {
    drawn: true,
    drawCount: 1,
    blurMip: clampedMip,
    yawRadians: state.environmentRotation,
  };
}

/**
 * Stateful Studio Room & Equirectangular HDR PMREM environment manager.
 * Maintains 256px / 8-mip (maxMip=7) specular PMREM, 64x64 RGBA16F GGX BRDF LUT,
 * L2 SH diffuse irradiance, coherent environment yaw rotation (`setEnvironmentRotation`),
 * and optional blurred skybox background (`setSkyboxBackground`) (`SWB6-054`, `SWB6-077`).
 */
export class StudioIblPmrem {
  constructor(gl = null, options = {}) {
    this.gl = gl || null;
    this.brdfLutSize = options.brdfLutSize || 64;
    this.cubemapSize = options.cubemapSize || 256;
    this.mipLevels = Math.min(8, Math.max(2, Math.floor(Math.log2(this.cubemapSize))));
    this.maxMipLevel = this.mipLevels - 1;
    this.ownsBrdfLut = !options.existingBrdfLut && Boolean(this.gl);
    this.brdfLutTexture = this.gl
      ? options.existingBrdfLut || uploadBrdfLut(this.gl, this.brdfLutSize)
      : null;

    this.prefilterCubemap = null;
    this.baseIrradianceSH = new Float32Array(27);
    this.irradianceSH = new Float32Array(27);
    this.environmentRotation = Number.isFinite(options.environmentRotation)
      ? options.environmentRotation
      : 0.0;
    this.rotationMatrix3 = makeEnvRotationMatrix3(this.environmentRotation);
    this.skyboxBackground = {
      enabled: Boolean(options.skyboxBackground && options.skyboxBackground.enabled),
      blurMip: Math.max(
        0,
        Math.min(
          this.maxMipLevel,
          (options.skyboxBackground && options.skyboxBackground.blurMip) || 0,
        ),
      ),
      intensity:
        options.skyboxBackground && Number.isFinite(options.skyboxBackground.intensity)
          ? options.skyboxBackground.intensity
          : 1.0,
    };
    this.lastSkyboxDrawCount = 0;
    this.source = "studio_room";
    this.hdrDigest = "";
    this._sourceDesc = null;
    this._baseEvalFn = null;
    this._skyboxProg = null;
    this._skyboxVao = null;
    this._skyboxLoc = null;

    this.setEnvironmentStudio(options);
  }

  _replacePrefilter(nextTex) {
    if (this.gl && this.prefilterCubemap) {
      this.gl.deleteTexture(this.prefilterCubemap);
    }
    this.prefilterCubemap = nextTex;
  }

  _rebakeActivePrefilter() {
    if (!this.gl || !this._sourceDesc) return;
    if (this._sourceDesc.kind === "studio_room") {
      const next = bakeStudioPrefilterCubemap(
        this.gl,
        this.cubemapSize,
        this.mipLevels,
        this._sourceDesc.skyColors,
        this._sourceDesc.cards,
        this.environmentRotation,
      );
      this._replacePrefilter(next);
    } else if (this._sourceDesc.kind === "equirect") {
      const next = bakeEquirectPrefilterCubemap(
        this.gl,
        this._sourceDesc.rgbaF32,
        this._sourceDesc.width,
        this._sourceDesc.height,
        this.cubemapSize,
        this.mipLevels,
        this.environmentRotation,
      );
      this._replacePrefilter(next);
    }
  }

  setEnvironmentStudio(options = {}) {
    const skyColors = {
      zenith: (options.skyColors && options.skyColors.zenith) || STUDIO_ROOM_IBL.skyColors.zenith,
      horizon:
        (options.skyColors && options.skyColors.horizon) || STUDIO_ROOM_IBL.skyColors.horizon,
      ground: (options.skyColors && options.skyColors.ground) || STUDIO_ROOM_IBL.skyColors.ground,
      nadirBounce:
        (options.skyColors && options.skyColors.nadirBounce) ||
        STUDIO_ROOM_IBL.skyColors.nadirBounce,
    };
    const rawCards =
      Array.isArray(options.lightCards) && options.lightCards.length > 0
        ? options.lightCards
        : STUDIO_ROOM_IBL.lightCards;
    const cards = rawCards.slice(0, MAX_LIGHT_CARDS).map(buildLightCardBasis);

    this.source = "studio_room";
    this.hdrDigest = "";
    this._sourceDesc = { kind: "studio_room", skyColors, cards };
    this._baseEvalFn = (dx, dy, dz, out) => evaluateStudioEnv(dx, dy, dz, skyColors, cards, out);
    this.baseIrradianceSH = computeIrradianceSHFromSampler(this._baseEvalFn);
    this.irradianceSH = rotateIrradianceSHYaw(this.baseIrradianceSH, this.environmentRotation);
    this.rotationMatrix3 = makeEnvRotationMatrix3(this.environmentRotation);
    this._rebakeActivePrefilter();
    return this;
  }

  setEnvironmentEquirect(float32Rgba, width, height, options = {}) {
    const w = Math.max(1, width | 0);
    const h = Math.max(1, height | 0);
    if (!float32Rgba || float32Rgba.length < w * h * 3) {
      throw new Error(
        "setEnvironmentEquirect requires Float32Array RGBA (or RGB) buffer matching width*height",
      );
    }
    const rgbaF32 = normalizeEquirectToRgba(float32Rgba, w, h);
    this.source = options.source || "equirect";
    this.hdrDigest = options.digest || "";
    this._sourceDesc = { kind: "equirect", rgbaF32, width: w, height: h };
    this._baseEvalFn = (dx, dy, dz, out) => sampleEquirectCpu(rgbaF32, w, h, 4, dx, dy, dz, out);
    this.baseIrradianceSH = computeIrradianceSHFromSampler(this._baseEvalFn);
    this.irradianceSH = rotateIrradianceSHYaw(this.baseIrradianceSH, this.environmentRotation);
    this.rotationMatrix3 = makeEnvRotationMatrix3(this.environmentRotation);
    this._rebakeActivePrefilter();
    return this;
  }

  /**
   * Decode Radiance `.hdr` bytes via MoonBit `decodeRadianceHdrBytes` and install as active
   * equirectangular environment. Refuses corrupt/truncated payloads without mutating active state.
   */
  setEnvironmentHdrBytes(bytes, options = {}) {
    const decoded = decodeRadianceHdrBytes(bytes, options);
    if (!decoded.ok) {
      return decoded;
    }
    this.setEnvironmentEquirect(decoded.float32, decoded.width, decoded.height, {
      ...options,
      source: "radiance_hdr",
      digest: decoded.digest,
    });
    return decoded;
  }

  /**
   * Apply commanded yaw rotation consistently to diffuse L2 SH irradiance,
   * all 8 roughness-mipped specular PMREM faces, and optional blurred skybox background (`SWB6-054`).
   */
  setEnvironmentRotation(yawRadians) {
    if (typeof yawRadians !== "number" || !Number.isFinite(yawRadians)) {
      throw new RangeError(`setEnvironmentRotation requires a finite radian angle, got ${yawRadians}`);
    }
    this.environmentRotation = yawRadians;
    this.prefilterBakedYaw = yawRadians;
    this.rotationMatrix3 = makeEnvRotationMatrix3(yawRadians);
    this.irradianceSH = rotateIrradianceSHYaw(this.baseIrradianceSH, yawRadians);
    this._rebakeActivePrefilter();
    return {
      yawRadians: this.environmentRotation,
      rotationMatrix3: this.rotationMatrix3,
      irradianceSH: this.irradianceSH,
      skyboxBackground: { ...this.skyboxBackground },
    };
  }

  /**
   * Configure optional blurred 3D skybox background (`SWB6-054`).
   * Disabling (`enabled: false`) suppresses all skybox draws so the configured clear color is preserved.
   */
  setSkyboxBackground({ enabled = false, blurMip = 0, intensity = 1.0 } = {}) {
    const clampedMip = Math.max(
      0,
      Math.min(this.maxMipLevel, Number.isFinite(blurMip) ? blurMip : 0),
    );
    const safeIntensity = Number.isFinite(intensity) ? Math.max(0.0, intensity) : 1.0;
    this.skyboxBackground = {
      enabled: Boolean(enabled),
      blurMip: clampedMip,
      intensity: safeIntensity,
    };
    return { ...this.skyboxBackground };
  }

  renderSkyboxBackground(invViewProjMat4, opts = {}) {
    return renderSkyboxPass(this.gl, this, invViewProjMat4, opts);
  }

  /**
   * Sample the active environment along world direction `(dx, dy, dz)` with current yaw applied.
   */
  sampleEnvironmentDirection(dx, dy, dz, out = [0, 0, 0]) {
    if (!this._baseEvalFn) {
      out[0] = 0;
      out[1] = 0;
      out[2] = 0;
      return out;
    }
    const len = Math.hypot(dx, dy, dz) || 1.0;
    const rot = rotateDirectionYawInv(dx / len, dy / len, dz / len, this.environmentRotation);
    this._baseEvalFn(rot[0], rot[1], rot[2], out);
    return out;
  }

  getState() {
    return {
      source: this.source,
      hdrDigest: this.hdrDigest,
      cubemapSize: this.cubemapSize,
      mipLevels: this.mipLevels,
      maxMipLevel: this.maxMipLevel,
      brdfLutSize: this.brdfLutSize,
      environmentRotation: this.environmentRotation,
      rotationMatrix3: this.rotationMatrix3,
      skyboxBackground: { ...this.skyboxBackground },
      lastSkyboxDrawCount: this.lastSkyboxDrawCount,
    };
  }

  dispose() {
    if (this.gl) {
      if (this.ownsBrdfLut && this.brdfLutTexture) this.gl.deleteTexture(this.brdfLutTexture);
      if (this.prefilterCubemap) this.gl.deleteTexture(this.prefilterCubemap);
      if (this._skyboxProg) this.gl.deleteProgram(this._skyboxProg);
      if (this._skyboxVao) this.gl.deleteVertexArray(this._skyboxVao);
    }
    this.brdfLutTexture = null;
    this.prefilterCubemap = null;
    this._skyboxProg = null;
    this._skyboxVao = null;
  }
}

export function createStudioIbl(gl, options = {}) {
  const skyColors = {
    zenith: (options.skyColors && options.skyColors.zenith) || STUDIO_ROOM_IBL.skyColors.zenith,
    horizon: (options.skyColors && options.skyColors.horizon) || STUDIO_ROOM_IBL.skyColors.horizon,
    ground: (options.skyColors && options.skyColors.ground) || STUDIO_ROOM_IBL.skyColors.ground,
    nadirBounce:
      (options.skyColors && options.skyColors.nadirBounce) || STUDIO_ROOM_IBL.skyColors.nadirBounce,
  };
  const rawCards =
    Array.isArray(options.lightCards) && options.lightCards.length > 0
      ? options.lightCards
      : STUDIO_ROOM_IBL.lightCards;
  const cards = rawCards.slice(0, MAX_LIGHT_CARDS).map(buildLightCardBasis);

  const lutSize = options.brdfLutSize || 64;
  const brdfLutTexture = options.existingBrdfLut || uploadBrdfLut(gl, lutSize);
  const ownsBrdfLut = !options.existingBrdfLut;

  const baseSize = options.cubemapSize || 256;
  const mipLevels = Math.min(8, Math.max(2, Math.floor(Math.log2(baseSize))));
  const maxMipLevel = mipLevels - 1;
  const initialYaw = Number.isFinite(options.environmentRotation) ? options.environmentRotation : 0.0;

  const baseEvalFn = (dx, dy, dz, out) => evaluateStudioEnv(dx, dy, dz, skyColors, cards, out);
  const baseIrradianceSH = computeIrradianceSHFromSampler(baseEvalFn);
  const prefilterCubemap = bakeStudioPrefilterCubemap(
    gl,
    baseSize,
    mipLevels,
    skyColors,
    cards,
    initialYaw,
  );

  const handle = {
    brdfLutTexture,
    prefilterCubemap,
    irradianceSH: rotateIrradianceSHYaw(baseIrradianceSH, initialYaw),
    maxMipLevel,
    mipLevels,
    brdfLutSize: lutSize,
    cubemapSize: baseSize,
    source: "studio_room",
    environmentRotation: initialYaw,
    prefilterBakedYaw: initialYaw,
    rotationMatrix3: makeEnvRotationMatrix3(initialYaw),
    skyboxBackground: {
      enabled: Boolean(options.skyboxBackground && options.skyboxBackground.enabled),
      blurMip: Math.max(
        0,
        Math.min(maxMipLevel, (options.skyboxBackground && options.skyboxBackground.blurMip) || 0),
      ),
      intensity:
        options.skyboxBackground && Number.isFinite(options.skyboxBackground.intensity)
          ? options.skyboxBackground.intensity
          : 1.0,
    },
    lastSkyboxDrawCount: 0,
    _skyboxProg: null,
    _skyboxVao: null,
    _skyboxLoc: null,
    setEnvironmentRotation(yawRadians) {
      if (typeof yawRadians !== "number" || !Number.isFinite(yawRadians)) {
        throw new RangeError(`setEnvironmentRotation requires a finite radian angle, got ${yawRadians}`);
      }
      handle.environmentRotation = yawRadians;
      handle.prefilterBakedYaw = yawRadians;
      handle.rotationMatrix3 = makeEnvRotationMatrix3(yawRadians);
      handle.irradianceSH = rotateIrradianceSHYaw(baseIrradianceSH, yawRadians);
      const next = bakeStudioPrefilterCubemap(
        gl,
        baseSize,
        mipLevels,
        skyColors,
        cards,
        yawRadians,
      );
      if (handle.prefilterCubemap) gl.deleteTexture(handle.prefilterCubemap);
      handle.prefilterCubemap = next;
      return {
        yawRadians,
        rotationMatrix3: handle.rotationMatrix3,
        irradianceSH: handle.irradianceSH,
        skyboxBackground: { ...handle.skyboxBackground },
      };
    },
    setSkyboxBackground({ enabled = false, blurMip = 0, intensity = 1.0 } = {}) {
      handle.skyboxBackground = {
        enabled: Boolean(enabled),
        blurMip: Math.max(0, Math.min(maxMipLevel, Number.isFinite(blurMip) ? blurMip : 0)),
        intensity: Number.isFinite(intensity) ? Math.max(0.0, intensity) : 1.0,
      };
      return { ...handle.skyboxBackground };
    },
    renderSkyboxBackground(invViewProjMat4, opts = {}) {
      return renderSkyboxPass(gl, handle, invViewProjMat4, opts);
    },
    dispose() {
      if (ownsBrdfLut && handle.brdfLutTexture) gl.deleteTexture(handle.brdfLutTexture);
      if (handle.prefilterCubemap) gl.deleteTexture(handle.prefilterCubemap);
      if (handle._skyboxProg) gl.deleteProgram(handle._skyboxProg);
      if (handle._skyboxVao) gl.deleteVertexArray(handle._skyboxVao);
      handle.brdfLutTexture = null;
      handle.prefilterCubemap = null;
      handle._skyboxProg = null;
      handle._skyboxVao = null;
    },
  };
  return handle;
}

export function createEquirectIbl(gl, float32Rgba, width, height, options = {}) {
  const w = Math.max(1, width | 0);
  const h = Math.max(1, height | 0);
  if (!float32Rgba || float32Rgba.length < w * h * 3) {
    throw new Error("createEquirectIbl requires Float32Array RGBA (or RGB) buffer matching width*height");
  }

  const rgbaF32 = normalizeEquirectToRgba(float32Rgba, w, h);
  const lutSize = options.brdfLutSize || 64;
  const brdfLutTexture = options.existingBrdfLut || uploadBrdfLut(gl, lutSize);
  const ownsBrdfLut = !options.existingBrdfLut;

  const baseSize = options.cubemapSize || 256;
  const mipLevels = Math.min(8, Math.max(2, Math.floor(Math.log2(baseSize))));
  const maxMipLevel = mipLevels - 1;
  const initialYaw = Number.isFinite(options.environmentRotation) ? options.environmentRotation : 0.0;

  const baseEvalFn = (dx, dy, dz, out) => sampleEquirectCpu(rgbaF32, w, h, 4, dx, dy, dz, out);
  const baseIrradianceSH = computeIrradianceSHFromSampler(baseEvalFn);
  const prefilterCubemap = bakeEquirectPrefilterCubemap(
    gl,
    rgbaF32,
    w,
    h,
    baseSize,
    mipLevels,
    initialYaw,
  );

  const handle = {
    brdfLutTexture,
    prefilterCubemap,
    irradianceSH: rotateIrradianceSHYaw(baseIrradianceSH, initialYaw),
    maxMipLevel,
    mipLevels,
    brdfLutSize: lutSize,
    cubemapSize: baseSize,
    source: options.source || "equirect",
    environmentRotation: initialYaw,
    prefilterBakedYaw: initialYaw,
    rotationMatrix3: makeEnvRotationMatrix3(initialYaw),
    skyboxBackground: {
      enabled: Boolean(options.skyboxBackground && options.skyboxBackground.enabled),
      blurMip: Math.max(
        0,
        Math.min(maxMipLevel, (options.skyboxBackground && options.skyboxBackground.blurMip) || 0),
      ),
      intensity:
        options.skyboxBackground && Number.isFinite(options.skyboxBackground.intensity)
          ? options.skyboxBackground.intensity
          : 1.0,
    },
    lastSkyboxDrawCount: 0,
    _skyboxProg: null,
    _skyboxVao: null,
    _skyboxLoc: null,
    setEnvironmentRotation(yawRadians) {
      if (typeof yawRadians !== "number" || !Number.isFinite(yawRadians)) {
        throw new RangeError(`setEnvironmentRotation requires a finite radian angle, got ${yawRadians}`);
      }
      handle.environmentRotation = yawRadians;
      handle.prefilterBakedYaw = yawRadians;
      handle.rotationMatrix3 = makeEnvRotationMatrix3(yawRadians);
      handle.irradianceSH = rotateIrradianceSHYaw(baseIrradianceSH, yawRadians);
      const next = bakeEquirectPrefilterCubemap(
        gl,
        rgbaF32,
        w,
        h,
        baseSize,
        mipLevels,
        yawRadians,
      );
      if (handle.prefilterCubemap) gl.deleteTexture(handle.prefilterCubemap);
      handle.prefilterCubemap = next;
      return {
        yawRadians,
        rotationMatrix3: handle.rotationMatrix3,
        irradianceSH: handle.irradianceSH,
        skyboxBackground: { ...handle.skyboxBackground },
      };
    },
    setSkyboxBackground({ enabled = false, blurMip = 0, intensity = 1.0 } = {}) {
      handle.skyboxBackground = {
        enabled: Boolean(enabled),
        blurMip: Math.max(0, Math.min(maxMipLevel, Number.isFinite(blurMip) ? blurMip : 0)),
        intensity: Number.isFinite(intensity) ? Math.max(0.0, intensity) : 1.0,
      };
      return { ...handle.skyboxBackground };
    },
    renderSkyboxBackground(invViewProjMat4, opts = {}) {
      return renderSkyboxPass(gl, handle, invViewProjMat4, opts);
    },
    dispose() {
      if (ownsBrdfLut && handle.brdfLutTexture) gl.deleteTexture(handle.brdfLutTexture);
      if (handle.prefilterCubemap) gl.deleteTexture(handle.prefilterCubemap);
      if (handle._skyboxProg) gl.deleteProgram(handle._skyboxProg);
      if (handle._skyboxVao) gl.deleteVertexArray(handle._skyboxVao);
      handle.brdfLutTexture = null;
      handle.prefilterCubemap = null;
      handle._skyboxProg = null;
      handle._skyboxVao = null;
    },
  };
  return handle;
}
