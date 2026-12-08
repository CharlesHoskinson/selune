// WebGL2 Split-Sum GGX BRDF LUT (64x64 RGBA16F),
// GPU-Prefiltered 256px / 8-Mip Specular PMREM Cubemap (maxMip = 7),
// Equirectangular HDR Environment Baker, and L2 Spherical Harmonics Diffuse Irradiance.
// Static ESM with zero external dependencies, zero fetch/eval, strict-CSP & file:// safe.

import { float32ToFloat16Array } from "./math.mjs";

const PI = Math.PI;
const TWO_PI = Math.PI * 2.0;
const MAX_LIGHT_CARDS = 8;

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

void main() {
  vec3 dir = cubeFaceDir(u_face, v_ndc);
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

void main() {
  vec3 dir = cubeFaceDir(u_face, v_ndc);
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

  // Pack procedural studio room uniforms for GPU bake.
  const procProg = compileIblProgram(gl, FULLSCREEN_CUBE_VS, ENV_PROCEDURAL_FS, "env_procedural");
  const locFace = gl.getUniformLocation(procProg, "u_face");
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

  const evalFn = (dx, dy, dz, out) => evaluateStudioEnv(dx, dy, dz, skyColors, cards, out);
  if (!prefilterCubemap) {
    prefilterCubemap = bakePrefilterCpuFallback(gl, Math.min(baseSize, 64), Math.min(mipLevels, 6), evalFn);
  }

  const irradianceSH = computeIrradianceSHFromSampler(evalFn);

  return {
    brdfLutTexture,
    prefilterCubemap,
    irradianceSH,
    maxMipLevel: mipLevels - 1,
    mipLevels,
    brdfLutSize: lutSize,
    cubemapSize: baseSize,
    source: "studio_room",
    dispose() {
      if (ownsBrdfLut) gl.deleteTexture(brdfLutTexture);
      gl.deleteTexture(prefilterCubemap);
    },
  };
}

export function createEquirectIbl(gl, float32Rgba, width, height, options = {}) {
  const w = Math.max(1, width | 0);
  const h = Math.max(1, height | 0);
  if (!float32Rgba || float32Rgba.length < w * h * 3) {
    throw new Error("createEquirectIbl requires Float32Array RGBA (or RGB) buffer matching width*height");
  }

  const channels = float32Rgba.length >= w * h * 4 ? 4 : 3;
  let rgbaF32 = float32Rgba;
  if (channels === 3) {
    rgbaF32 = new Float32Array(w * h * 4);
    for (let i = 0, p = 0; i < w * h; i += 1, p += 3) {
      rgbaF32[i * 4] = float32Rgba[p];
      rgbaF32[i * 4 + 1] = float32Rgba[p + 1];
      rgbaF32[i * 4 + 2] = float32Rgba[p + 2];
      rgbaF32[i * 4 + 3] = 1.0;
    }
  }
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

  const lutSize = options.brdfLutSize || 64;
  const brdfLutTexture = options.existingBrdfLut || uploadBrdfLut(gl, lutSize);
  const ownsBrdfLut = !options.existingBrdfLut;

  const baseSize = options.cubemapSize || 256;
  const mipLevels = Math.min(8, Math.max(2, Math.floor(Math.log2(baseSize))));

  const eqProg = compileIblProgram(gl, FULLSCREEN_CUBE_VS, ENV_EQUIRECT_FS, "env_equirect");
  const locFace = gl.getUniformLocation(eqProg, "u_face");
  const locTex = gl.getUniformLocation(eqProg, "u_equirectTex");

  let prefilterCubemap = null;
  try {
    prefilterCubemap = bakePrefilterGpu(gl, baseSize, mipLevels, (face) => {
      if (face === 0) {
        gl.useProgram(eqProg);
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

  const evalFn = (dx, dy, dz, out) => sampleEquirectCpu(rgbaF32, w, h, 4, dx, dy, dz, out);
  if (!prefilterCubemap) {
    prefilterCubemap = bakePrefilterCpuFallback(gl, Math.min(baseSize, 64), Math.min(mipLevels, 6), evalFn);
  }

  const irradianceSH = computeIrradianceSHFromSampler(evalFn);

  return {
    brdfLutTexture,
    prefilterCubemap,
    irradianceSH,
    maxMipLevel: mipLevels - 1,
    mipLevels,
    brdfLutSize: lutSize,
    cubemapSize: baseSize,
    source: "equirect",
    dispose() {
      if (ownsBrdfLut) gl.deleteTexture(brdfLutTexture);
      gl.deleteTexture(prefilterCubemap);
    },
  };
}
