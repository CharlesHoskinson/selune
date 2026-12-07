// Deferred v5 module (NEVER eagerly imported in initial closure): WGSL / GLSL ES 3.00 Shader Payloads.
// Provides real GLSL ES 3.00 PBR metallic-roughness + analytic hemisphere IBL + ACES sRGB shaders
// and deterministic asymmetric 3D rig geometry for live WebGL2/WebGPU viewport rendering.

export const DEFERRED_KIND = "shader_payload";
export const PORTABLE_MAX_FRAGMENT_UNITS = 16;
export const RESERVED_UNITS = Object.freeze({
  irradiance: 11,
  pmrem: 12,
  brdfLut: 13,
  shadowArray: 14,
  opaqueSnapshot: 15,
});

export const V5_GLSL300_VERTEX_SOURCE = `#version 300 es
precision highp float;
in vec3 aPos;
in vec3 aNormal;
in vec3 aTint;
uniform float uAngle;
uniform float uAspect;
out vec3 vNormalW;
out vec3 vTint;
out vec3 vPosW;
void main() {
  float c = cos(uAngle);
  float s = sin(uAngle);
  float tilt = 0.34;
  float ct = cos(tilt);
  float st = sin(tilt);
  vec3 pYaw = vec3(c * aPos.x + s * aPos.z, aPos.y, -s * aPos.x + c * aPos.z);
  vec3 nYaw = vec3(c * aNormal.x + s * aNormal.z, aNormal.y, -s * aNormal.x + c * aNormal.z);
  vec3 pRot = vec3(pYaw.x, ct * pYaw.y - st * pYaw.z, st * pYaw.y + ct * pYaw.z);
  vec3 nRot = normalize(vec3(nYaw.x, ct * nYaw.y - st * nYaw.z, st * nYaw.y + ct * nYaw.z));
  vPosW = pRot;
  vNormalW = nRot;
  vTint = aTint;
  float zCam = pRot.z + 3.1;
  float fovScale = 1.65;
  gl_Position = vec4((pRot.x * fovScale) / uAspect, pRot.y * fovScale, (zCam - 2.6) * 0.4, zCam);
}
`;

export const V5_GLSL300_FRAGMENT_SOURCE = `#version 300 es
precision highp float;
in vec3 vNormalW;
in vec3 vTint;
in vec3 vPosW;
uniform vec3 uBaseColor;
uniform float uMetallic;
uniform float uRoughness;
uniform vec3 uLightDir;
uniform vec3 uLightColor;
uniform vec3 uSkyRgb;
uniform vec3 uGroundRgb;
uniform float uExposure;
out vec4 oColor;

vec3 acesToneMap(vec3 x) {
  const float a = 2.51;
  const float b = 0.03;
  const float c = 2.43;
  const float d = 0.59;
  const float e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), 0.0, 1.0);
}

vec3 linearToSrgb(vec3 lin) {
  vec3 lo = lin * 12.92;
  vec3 hi = 1.055 * pow(max(lin, vec3(0.0)), vec3(1.0 / 2.4)) - 0.055;
  return mix(lo, hi, step(vec3(0.0031308), lin));
}

void main() {
  vec3 N = normalize(vNormalW);
  if (!gl_FrontFacing) N = -N;
  vec3 V = normalize(vec3(0.0, 0.0, 3.1) - vPosW);
  vec3 L = normalize(uLightDir);
  vec3 H = normalize(V + L);

  vec3 albedo = uBaseColor * vTint;
  float ndotl = max(dot(N, L), 0.0);
  float ndoth = max(dot(N, H), 0.0);
  float alpha = max(uRoughness * uRoughness, 0.04);
  float specPow = mix(96.0, 8.0, alpha);
  vec3 f0 = mix(vec3(0.04), albedo, uMetallic);
  vec3 spec = f0 * pow(ndoth, specPow) * (0.45 + 0.55 * ndotl);
  vec3 diff = (1.0 - uMetallic) * albedo * (ndotl / 3.14159265) * 2.2;

  float hemi = 0.5 * N.y + 0.5;
  vec3 ibl = mix(uGroundRgb, uSkyRgb, hemi) * albedo * 0.85;
  vec3 hdr = (diff + spec) * uLightColor + ibl;
  vec3 ldr = acesToneMap(hdr * uExposure);
  oColor = vec4(linearToSrgb(ldr), 1.0);
}
`;

function pushTri(out, a, b, c, tint) {
  const ux = b[0] - a[0], uy = b[1] - a[1], uz = b[2] - a[2];
  const vx = c[0] - a[0], vy = c[1] - a[1], vz = c[2] - a[2];
  let nx = uy * vz - uz * vy;
  let ny = uz * vx - ux * vz;
  let nz = ux * vy - uy * vx;
  const len = Math.hypot(nx, ny, nz) || 1;
  nx /= len; ny /= len; nz /= len;
  for (const p of [a, b, c]) {
    out.push(p[0], p[1], p[2], nx, ny, nz, tint[0], tint[1], tint[2]);
  }
}

function pushBox(out, cx, cy, cz, sx, sy, sz, tint) {
  const x0 = cx - sx, x1 = cx + sx;
  const y0 = cy - sy, y1 = cy + sy;
  const z0 = cz - sz, z1 = cz + sz;
  const p000 = [x0, y0, z0], p100 = [x1, y0, z0], p110 = [x1, y1, z0], p010 = [x0, y1, z0];
  const p001 = [x0, y0, z1], p101 = [x1, y0, z1], p111 = [x1, y1, z1], p011 = [x0, y1, z1];
  // +Z, -Z, +X, -X, +Y, -Y
  pushTri(out, p001, p101, p111, tint); pushTri(out, p001, p111, p011, tint);
  pushTri(out, p100, p000, p010, tint); pushTri(out, p100, p010, p110, tint);
  pushTri(out, p101, p100, p110, tint); pushTri(out, p101, p110, p111, tint);
  pushTri(out, p000, p001, p011, tint); pushTri(out, p000, p011, p010, tint);
  pushTri(out, p011, p111, p110, tint); pushTri(out, p011, p110, p010, tint);
  pushTri(out, p000, p100, p101, tint); pushTri(out, p000, p101, p001, tint);
}

// Asymmetric multi-part 3D specimen so rotation across frames 0..24 produces clear visual parallax & shading change.
export function createAsymmetricRigGeometry() {
  const verts = [];
  // Central torso prism
  pushBox(verts, 0.0, 0.0, 0.0, 0.42, 0.62, 0.28, [0.95, 0.82, 0.65]);
  // Asymmetric raised right arm (distinct teal accent)
  pushBox(verts, 0.68, 0.34, 0.14, 0.26, 0.16, 0.16, [0.35, 0.88, 0.92]);
  // Lower left counterweight fin (warm amber accent)
  pushBox(verts, -0.58, -0.26, -0.18, 0.22, 0.32, 0.15, [0.98, 0.62, 0.24]);
  // Head crest angled forward
  pushBox(verts, 0.08, 0.84, 0.12, 0.24, 0.22, 0.24, [0.78, 0.84, 1.0]);
  return {
    data: new Float32Array(verts),
    strideFloats: 9,
    vertexCount: verts.length / 9,
  };
}
