/**
 * SelûneCraft v2 — Raw WebGL2 9-Pass Voxel Renderer (GLSL ES 3.00)
 *
 * Implements openspec/changes/selunecraft-v2/design.md §5:
 *   Pass 1: Sky dome gradient (`tod`), sun, 8 Selûne lunar phases, Seven Silver Stars,
 *           round gamma-correct starfield scaled by `night_brightness`, drifting clouds
 *   Pass 2: Opaque `solid` chunks (11-float stride, depth write on, back-face culling)
 *   Pass 3: Alpha-tested `cutout` chunks (leaves, torches, doors, flowers, depth write on)
 *   Pass 4: Instanced mob boxes from `mc_entities()` (stride-8 Float32Array, red tint on `invuln_ms > 0`)
 *   Pass 5: Instanced bobbing item entities & falling blocks sampling the 256×256 atlas
 *   Pass 6: Block highlight cage + target-face highlight + 4-stage crack decal (`POLYGON_OFFSET_FILL`) + break particles
 *   Pass 7: Blended `glass` chunks sorted back-to-front with Fresnel sky reflection
 *   Pass 8: Blended `water` chunks sorted back-to-front + held-block 3D viewmodel + `eye_in_water` veil
 *   Pass 9: DOM HUD & screens (layered over canvas by `ui.js` / `main.js`)
 *
 * Vertex Stride:
 *   Native v2: 11 floats [x, y, z, u, v, tile_id, face_shade, ao, emissive, block_light(0..15), sky_light(0..15)]
 *   v1 fallback: transparently upconverts 10-float v1 buffers [..., block_light(0..1)] -> 11-float on upload!
 */

import {
  ATLAS_SIZE,
  TILE_CELL,
  TILE_PAD,
  TILE_SIZE,
  TILES_PER_ROW,
  TILE_CRACK_BASE,
  BLOCK_PARTICLE_COLORS,
  BLOCK_FACE_TILES,
  buildAtlasPixels,
} from "./atlas.js";

export const FLOATS_PER_VERTEX = 11;
const STRIDE_BYTES = FLOATS_PER_VERTEX * 4; // 44 bytes

export const LUNAR_PHASE_NAMES = [
  "New Moon",
  "Waxing Crescent",
  "First Quarter",
  "Waxing Gibbous",
  "Full Selûne",
  "Waning Gibbous",
  "Last Quarter",
  "Waning Crescent",
];

/* -------------------------------------------------------------------------- */
/* Minimal 4×4 Column-Major Matrix Math                                       */
/* -------------------------------------------------------------------------- */

function mat4Perspective(fovyRad, aspect, near, far) {
  const f = 1.0 / Math.tan(fovyRad * 0.5);
  const nf = 1.0 / (near - far);
  const out = new Float32Array(16);
  out[0] = f / aspect;
  out[5] = f;
  out[10] = (far + near) * nf;
  out[11] = -1.0;
  out[14] = 2.0 * far * near * nf;
  return out;
}

function mat4LookAt(eye, center, up) {
  let zx = eye[0] - center[0];
  let zy = eye[1] - center[1];
  let zz = eye[2] - center[2];
  let len = Math.hypot(zx, zy, zz) || 1;
  zx /= len; zy /= len; zz /= len;

  let xx = up[1] * zz - up[2] * zy;
  let xy = up[2] * zx - up[0] * zz;
  let xz = up[0] * zy - up[1] * zx;
  len = Math.hypot(xx, xy, xz) || 1;
  xx /= len; xy /= len; xz /= len;

  const yx = zy * xz - zz * xy;
  const yy = zz * xx - zx * xz;
  const yz = zx * xy - zy * xx;

  const out = new Float32Array(16);
  out[0] = xx; out[1] = yx; out[2] = zx; out[3] = 0;
  out[4] = xy; out[5] = yy; out[6] = zy; out[7] = 0;
  out[8] = xz; out[9] = yz; out[10] = zz; out[11] = 0;
  out[12] = -(xx * eye[0] + xy * eye[1] + xz * eye[2]);
  out[13] = -(yx * eye[0] + yy * eye[1] + yz * eye[2]);
  out[14] = -(zx * eye[0] + zy * eye[1] + zz * eye[2]);
  out[15] = 1;
  return out;
}

function mat4Multiply(a, b) {
  const out = new Float32Array(16);
  for (let col = 0; col < 4; col++) {
    const b0 = b[col * 4];
    const b1 = b[col * 4 + 1];
    const b2 = b[col * 4 + 2];
    const b3 = b[col * 4 + 3];
    out[col * 4] = a[0] * b0 + a[4] * b1 + a[8] * b2 + a[12] * b3;
    out[col * 4 + 1] = a[1] * b0 + a[5] * b1 + a[9] * b2 + a[13] * b3;
    out[col * 4 + 2] = a[2] * b0 + a[6] * b1 + a[10] * b2 + a[14] * b3;
    out[col * 4 + 3] = a[3] * b0 + a[7] * b1 + a[11] * b2 + a[15] * b3;
  }
  return out;
}

function mat4TRS(tx, ty, tz, rx, ry, rz, sx, sy, sz) {
  const cx = Math.cos(rx), sxr = Math.sin(rx);
  const cy = Math.cos(ry), syr = Math.sin(ry);
  const cz = Math.cos(rz), szr = Math.sin(rz);

  const r00 = cy * cz + syr * sxr * szr;
  const r01 = cz * syr * sxr - cy * szr;
  const r02 = cx * syr;
  const r10 = cx * szr;
  const r11 = cx * cz;
  const r12 = -sxr;
  const r20 = cy * sxr * szr - cz * syr;
  const r21 = syr * szr + cy * cz * sxr;
  const r22 = cy * cx;

  return new Float32Array([
    r00 * sx, r10 * sx, r20 * sx, 0,
    r01 * sy, r11 * sy, r21 * sy, 0,
    r02 * sz, r12 * sz, r22 * sz, 0,
    tx, ty, tz, 1,
  ]);
}

function mat4Invert(m) {
  const out = new Float32Array(16);
  const a00 = m[0], a01 = m[1], a02 = m[2], a03 = m[3];
  const a10 = m[4], a11 = m[5], a12 = m[6], a13 = m[7];
  const a20 = m[8], a21 = m[9], a22 = m[10], a23 = m[11];
  const a30 = m[12], a31 = m[13], a32 = m[14], a33 = m[15];

  const b00 = a00 * a11 - a01 * a10;
  const b01 = a00 * a12 - a02 * a10;
  const b02 = a00 * a13 - a03 * a10;
  const b03 = a01 * a12 - a02 * a11;
  const b04 = a01 * a13 - a03 * a11;
  const b05 = a02 * a13 - a03 * a12;
  const b06 = a20 * a31 - a21 * a30;
  const b07 = a20 * a32 - a22 * a30;
  const b08 = a20 * a33 - a23 * a30;
  const b09 = a21 * a32 - a22 * a31;
  const b10 = a21 * a33 - a23 * a31;
  const b11 = a22 * a33 - a23 * a32;

  let det = b00 * b11 - b01 * b10 + b02 * b09 + b03 * b08 - b04 * b07 + b05 * b06;
  if (Math.abs(det) < 1e-12) return out;
  det = 1.0 / det;

  out[0] = (a11 * b11 - a12 * b10 + a13 * b09) * det;
  out[1] = (a02 * b10 - a01 * b11 - a03 * b09) * det;
  out[2] = (a31 * b05 - a32 * b04 + a33 * b03) * det;
  out[3] = (a22 * b04 - a21 * b05 - a23 * b03) * det;
  out[4] = (a12 * b08 - a10 * b11 - a13 * b07) * det;
  out[5] = (a00 * b11 - a02 * b08 + a03 * b07) * det;
  out[6] = (a32 * b02 - a30 * b05 - a33 * b01) * det;
  out[7] = (a20 * b05 - a22 * b02 + a23 * b01) * det;
  out[8] = (a10 * b10 - a11 * b08 + a13 * b06) * det;
  out[9] = (a01 * b08 - a00 * b10 - a03 * b06) * det;
  out[10] = (a30 * b04 - a31 * b02 + a33 * b00) * det;
  out[11] = (a21 * b02 - a20 * b04 - a23 * b00) * det;
  out[12] = (a11 * b07 - a10 * b09 - a12 * b06) * det;
  out[13] = (a00 * b09 - a01 * b07 + a02 * b06) * det;
  out[14] = (a31 * b01 - a30 * b03 - a32 * b00) * det;
  out[15] = (a20 * b03 - a21 * b01 + a22 * b00) * det;
  return out;
}

/* -------------------------------------------------------------------------- */
/* GLSL ES 3.00 Shaders                                                       */
/* -------------------------------------------------------------------------- */

const SKY_VS = `#version 300 es
precision highp float;
const vec2 POS[3] = vec2[3](vec2(-1.0, -1.0), vec2(3.0, -1.0), vec2(-1.0, 3.0));
out vec2 v_ndc;
void main() {
  v_ndc = POS[gl_VertexID];
  gl_Position = vec4(v_ndc, 0.9999, 1.0);
}
`;

const SKY_FS = `#version 300 es
precision highp float;
in vec2 v_ndc;
uniform mat4 u_invViewProj;
uniform vec3 u_sunDir;
uniform float u_dayFactor;
uniform float u_lunarPhase;      // 0..7 Selûne lunar phase
uniform float u_nightBrightness; // 0.15 (New Moon) .. 0.45 (Full Selûne)
uniform float u_timeSec;
uniform float u_inWater;
out vec4 fragColor;

float hash21(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}

vec3 hash33(vec3 p) {
  p = fract(p * vec3(0.1031, 0.1030, 0.0973));
  p += dot(p, p.yxz + 33.33);
  return fract((p.xxy + p.yxx) * p.zyx);
}

float valueNoise2D(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  vec2 u = f * f * (3.0 - 2.0 * f);
  return mix(
    mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
    mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
    u.y
  );
}

float cloudFbm(vec2 p) {
  float v = 0.0;
  float amp = 0.55;
  for (int i = 0; i < 3; i++) {
    v += amp * valueNoise2D(p);
    p = p * 2.07 + vec2(17.1, 31.7);
    amp *= 0.48;
  }
  return v;
}

// Compute illuminated fraction of a sphere disc for Selûne lunar phase 0..7
float lunarPhaseMask(vec2 uv, float phaseIdx) {
  float r = length(uv);
  float disc = smoothstep(1.0, 0.94, r);
  if (disc <= 0.001) return 0.0;
  float z = sqrt(max(0.0, 1.0 - dot(uv, uv)));
  vec3 n = vec3(uv.x, uv.y, z);
  // phase 0 = New Moon (back-lit), 4 = Full Selûne (front-lit)
  float theta = (phaseIdx / 8.0) * 6.2831853;
  vec3 lightDir = normalize(vec3(sin(theta), 0.12, -cos(theta)));
  float lit = smoothstep(-0.08, 0.22, dot(n, lightDir));
  // Subtle lunar maria craters & earthshine rim on New Moon
  float maria = 0.88 + 0.12 * valueNoise2D(uv * 3.8 + vec2(4.2, 1.7));
  float rim = pow(1.0 - z, 3.0) * 0.22;
  return disc * (lit * maria + (1.0 - lit) * (0.06 + rim));
}

void main() {
  vec4 pNear = u_invViewProj * vec4(v_ndc, -1.0, 1.0);
  vec4 pFar  = u_invViewProj * vec4(v_ndc,  1.0, 1.0);
  vec3 dir = normalize(pFar.xyz / pFar.w - pNear.xyz / pNear.w);

  float h = clamp(dir.y * 0.5 + 0.5, 0.0, 1.0);
  float horizon = pow(1.0 - abs(dir.y), 4.0);

  vec3 dayZenith  = vec3(0.14, 0.36, 0.72);
  vec3 dayMid     = vec3(0.39, 0.66, 0.92);
  vec3 dayHorizon = vec3(0.74, 0.87, 0.98);
  vec3 daySky = mix(dayHorizon, mix(dayMid, dayZenith, smoothstep(0.5, 0.95, h)), smoothstep(0.45, 0.72, h));

  // Night sky luminance subtly lifted by Full Selûne night_brightness
  float moonLift = 0.72 + u_nightBrightness * 0.95;
  vec3 nightZenith  = vec3(0.025, 0.041, 0.082) * moonLift;
  vec3 nightMid     = vec3(0.049, 0.080, 0.154) * moonLift;
  vec3 nightHorizon = vec3(0.076, 0.132, 0.238) * moonLift;
  vec3 nightSky = mix(nightHorizon, mix(nightMid, nightZenith, smoothstep(0.5, 0.95, h)), smoothstep(0.42, 0.75, h));

  float twilight = clamp(1.0 - abs(u_dayFactor - 0.5) * 2.2, 0.0, 1.0);
  vec3 sky = mix(nightSky, daySky, u_dayFactor);
  sky += twilight * horizon * vec3(0.62, 0.29, 0.36) * 0.78;

  // Sun disc + golden halo
  vec3 sunN = normalize(u_sunDir);
  float sunDot = dot(dir, sunN);
  float sunVis = smoothstep(0.18, 0.62, u_dayFactor);
  float sunDisc = smoothstep(0.9965, 0.9985, sunDot);
  float sunGlow = pow(max(sunDot, 0.0), 26.0) * 0.48;
  sky += sunVis * (vec3(1.0, 0.96, 0.84) * sunDisc + vec3(1.0, 0.82, 0.52) * sunGlow);

  // Selûne 8-Phase Moon + Moonglow Halo + Circle of Seven Silver Stars
  vec3 moonDir = normalize(-u_sunDir);
  float nightVis = 1.0 - smoothstep(0.18, 0.70, u_dayFactor);
  if (nightVis > 0.01 && dir.y > -0.15) {
    vec3 refUp = abs(moonDir.y) < 0.95 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
    vec3 mRight = normalize(cross(refUp, moonDir));
    vec3 mUp = normalize(cross(moonDir, mRight));

    float mx = dot(dir, mRight);
    float my = dot(dir, mUp);
    float md = dot(dir, moonDir);

    if (md > 0.0) {
      vec2 moonUv = vec2(mx, my) / 0.068;
      float rMain = length(vec2(mx, my));
      float moonBody = lunarPhaseMask(moonUv, u_lunarPhase);
      float haloStrength = mix(0.16, 0.48, (u_nightBrightness - 0.15) / 0.30);
      float halo = exp(-rMain * 10.0) * haloStrength;
      sky += nightVis * (vec3(0.90, 0.94, 0.99) * moonBody * 1.24 + vec3(0.22, 0.91, 0.776) * halo);

      // Circle of Seven Silver Stars orbiting Selûne
      float orbitR = 0.145;
      for (int i = 0; i < 7; i++) {
        float ang = float(i) * (6.2831853 / 7.0) + u_timeSec * 0.02;
        vec2 sp = vec2(cos(ang), sin(ang)) * orbitR;
        vec2 dv = vec2(mx, my) - sp;
        float core = exp(-length(dv) * 145.0);
        float flareH = exp(-abs(dv.y) * 260.0) * exp(-abs(dv.x) * 34.0);
        float flareV = exp(-abs(dv.x) * 260.0) * exp(-abs(dv.y) * 34.0);
        float star = clamp(core + (flareH + flareV) * 0.52, 0.0, 1.2);
        vec3 starCol = (i % 2 == 0) ? vec3(0.863, 0.906, 0.961) : vec3(0.22, 0.74, 0.97);
        sky += nightVis * star * starCol;
      }
    }

    // Crisp round gamma-correct starfield scaled by night_brightness (dimmer moon = sharper sky stars)
    if (dir.y > 0.01) {
      float horizonFade = smoothstep(0.02, 0.28, dir.y);
      float starScale = mix(1.25, 0.78, clamp((u_nightBrightness - 0.15) / 0.30, 0.0, 1.0));
      vec3 sp = dir * 130.0;
      vec3 cell = floor(sp);
      vec3 frac = fract(sp) - 0.5;
      vec3 rnd3 = hash33(cell);
      if (rnd3.x > 0.88) {
        vec3 starOffset = (rnd3 - 0.5) * 0.58;
        float dist = length(frac - starOffset);
        float mag = pow(clamp((rnd3.x - 0.88) / 0.12, 0.0, 1.0), 1.8);
        float radius = mix(0.075, 0.165, mag);
        float disc = pow(smoothstep(radius, 0.0, dist), 2.2);
        float twinkle = 0.76 + 0.24 * sin(u_timeSec * (1.4 + rnd3.y * 3.2) + rnd3.z * 62.8);
        vec3 tint = mix(vec3(0.88, 0.93, 1.0), vec3(0.68, 0.82, 1.0), rnd3.y);
        sky += nightVis * starScale * horizonFade * disc * twinkle * tint * mix(0.45, 1.15, mag);
      }
    }
  }

  // Drifting 2D clouds
  if (dir.y > 0.03) {
    vec2 cloudUv = (dir.xz / (dir.y + 0.16)) * 1.9 + vec2(u_timeSec * 0.016, u_timeSec * 0.007);
    float c = cloudFbm(cloudUv);
    float cloudMask = smoothstep(0.56, 0.82, c) * smoothstep(0.03, 0.26, dir.y);
    vec3 dayCloud = mix(vec3(0.96, 0.97, 1.0), vec3(1.0, 0.84, 0.72), twilight * 0.75);
    vec3 nightCloud = vec3(0.14, 0.20, 0.34) * moonLift;
    vec3 cloudCol = mix(nightCloud, dayCloud, u_dayFactor);
    sky = mix(sky, cloudCol, cloudMask * mix(0.32, 0.58, u_dayFactor));
  }

  if (u_inWater > 0.5) {
    sky = mix(sky, vec3(0.04, 0.24, 0.36), 0.74);
  }

  fragColor = vec4(sky, 1.0);
}
`;

const CHUNK_VS = `#version 300 es
precision highp float;
layout(location = 0) in vec3 a_pos;
layout(location = 1) in vec2 a_uv;
layout(location = 2) in float a_tile;
layout(location = 3) in float a_shade;
layout(location = 4) in float a_ao;
layout(location = 5) in float a_emissive;
layout(location = 6) in float a_blockLight;
layout(location = 7) in float a_skyLight;

uniform mat4 u_viewProj;
uniform vec3 u_camPos;

out vec2 v_uv;
out float v_tile;
out float v_shade;
out float v_ao;
out float v_emissive;
out float v_blockLight;
out float v_skyLight;
out float v_dist;
out vec3 v_worldPos;

void main() {
  v_uv = a_uv;
  v_tile = a_tile;
  v_shade = a_shade;
  v_ao = a_ao;
  v_emissive = a_emissive;
  v_blockLight = a_blockLight;
  v_skyLight = a_skyLight;
  v_worldPos = a_pos;
  v_dist = length(a_pos - u_camPos);
  gl_Position = u_viewProj * vec4(a_pos, 1.0);
}
`;

const CHUNK_FS = `#version 300 es
precision highp float;
in vec2 v_uv;
in float v_tile;
in float v_shade;
in float v_ao;
in float v_emissive;
in float v_blockLight;
in float v_skyLight;
in float v_dist;
in vec3 v_worldPos;

uniform sampler2D u_atlas;
uniform vec3 u_camPos;
uniform float u_dayFactor;
uniform float u_daylight;       // max(night_brightness, smooth day curve)
uniform vec3 u_sunDir;
uniform vec3 u_fogColor;
uniform vec2 u_fogRange;        // (fogStart, fogEnd) scaled by render distance
uniform float u_inWater;
uniform float u_timeSec;
uniform float u_passMode;       // 0 = solid, 1 = water, 2 = glass, 3 = viewmodel, 4 = cutout, 5 = crack decal
uniform vec4 u_atlasParams;     // (cellSpan, padSpan, tileSpan, tilesPerRow)

out vec4 fragColor;

void main() {
  float tileIdx = floor(v_tile + 0.5);
  float cols = u_atlasParams.w;
  float tx = mod(tileIdx, cols);
  float ty = floor(tileIdx / cols);

  vec2 localUv = clamp(v_uv, 0.002, 0.998);
  vec2 gradDx = dFdx(v_uv) * u_atlasParams.z;
  vec2 gradDy = dFdy(v_uv) * u_atlasParams.z;

  if (u_passMode > 0.5 && u_passMode < 1.5) {
    localUv.x = fract(localUv.x + u_timeSec * 0.055);
    localUv = clamp(localUv, 0.004, 0.996);
  }

  vec2 cellOrigin = vec2(tx, ty) * u_atlasParams.x + vec2(u_atlasParams.y);
  vec2 atlasUv = cellOrigin + localUv * u_atlasParams.z;
  vec4 tex = textureGrad(u_atlas, atlasUv, gradDx, gradDy);

  // Crack decal pass (u_passMode == 5): straight blended dark fracture overlay
  if (u_passMode > 4.5) {
    if (tex.a < 0.05) discard;
    fragColor = vec4(tex.rgb, tex.a * 0.88);
    return;
  }

  // Cutout pass (u_passMode == 4) or legacy v1 leaf tile 8 in solid pass
  if ((u_passMode > 3.5 && u_passMode < 4.5) || (tileIdx > 7.5 && tileIdx < 8.5)) {
    if (tex.a < 0.42) discard;
  }

  vec3 dpx = dFdx(v_worldPos);
  vec3 dpy = dFdy(v_worldPos);
  vec3 nrm = normalize(cross(dpx, dpy) + vec3(0.0, 1e-6, 0.0));
  if (!gl_FrontFacing) {
    nrm = -nrm;
  }

  float twilight = clamp(1.0 - abs(u_dayFactor - 0.5) * 2.2, 0.0, 1.0);
  vec3 sunDirN = normalize(u_sunDir);
  vec3 moonDirN = -sunDirN;
  float sunNdotL = max(dot(nrm, sunDirN), 0.0);
  float moonNdotL = max(dot(nrm, moonDirN), 0.0);

  // Design §5 lighting: max(block_light / 15, (sky_light / 15) * daylight)
  float bLight = clamp(v_blockLight / 15.0, 0.0, 1.0);
  float sLight = clamp(v_skyLight / 15.0, 0.0, 1.0);
  float skyTerm = sLight * u_daylight;
  float lightFloor = max(bLight, skyTerm);
  float shade = v_shade * v_ao;

  vec3 dayTint = mix(vec3(0.96, 0.98, 1.0), vec3(0.96, 0.78, 0.74), twilight * 0.55);
  vec3 nightTint = vec3(0.56, 0.72, 0.96);
  vec3 skyColor = mix(nightTint, dayTint, u_dayFactor);
  vec3 blockColor = vec3(0.74, 0.93, 1.0); // Silverfire / warm torch glow tint

  float blockShare = bLight / max(0.001, bLight + skyTerm);
  vec3 combinedTint = mix(skyColor, blockColor, blockShare * 0.72);

  vec3 dirBoost = (
    vec3(0.28, 0.26, 0.21) * sunNdotL * u_dayFactor +
    vec3(0.12, 0.18, 0.28) * moonNdotL * (1.0 - u_dayFactor)
  ) * sLight;

  // Keep deep unlit caves dark yet legible (minimum 0.055 floor)
  float baseIllum = max(0.055, lightFloor);
  vec3 litColor = tex.rgb * (combinedTint * baseIllum * shade + dirBoost * mix(0.65, 1.0, v_ao));

  if (v_emissive > 0.25) {
    float pulse = 0.94 + 0.08 * sin(u_timeSec * 2.4);
    vec3 glowBoost = tex.rgb * (1.28 * pulse) * mix(0.88, 1.0, v_ao);
    litColor = mix(litColor, glowBoost, clamp(v_emissive, 0.0, 0.92));
  }

  // Translucent glass Fresnel reflection
  if (u_passMode > 1.5 && u_passMode < 2.5) {
    vec3 viewDir = normalize(v_worldPos - u_camPos);
    float fresnel = pow(1.0 - abs(dot(nrm, viewDir)), 2.4);
    vec3 glassTint = mix(vec3(0.38, 0.72, 0.96), vec3(0.86, 0.94, 1.0), u_dayFactor);
    litColor += glassTint * fresnel * 0.28;
  }

  // Skip world fog on held-block viewmodel pass (u_passMode == 3)
  if (u_passMode < 2.5 || (u_passMode > 3.5 && u_passMode < 4.5)) {
    float fogStart = u_inWater > 0.5 ? 6.0 : u_fogRange.x;
    float fogEnd   = u_inWater > 0.5 ? 28.0 : u_fogRange.y;
    float fogAmt   = smoothstep(fogStart, fogEnd, v_dist);

    // 8-block world-edge fog fade (SC2-004)
    float edgeDist = min(
      min(v_worldPos.x - 1.0, 111.0 - v_worldPos.x),
      min(v_worldPos.z - 1.0, 111.0 - v_worldPos.z)
    );
    float edgeFog = (1.0 - smoothstep(0.0, 8.0, edgeDist)) * 0.92;
    fogAmt = clamp(max(fogAmt, edgeFog), 0.0, 1.0);

    vec3 fogCol = u_inWater > 0.5 ? vec3(0.04, 0.24, 0.36) : u_fogColor;
    litColor = mix(litColor, fogCol, fogAmt);
  }

  float alpha = tex.a;
  if (u_passMode > 0.5 && u_passMode < 1.5) {
    alpha = min(tex.a, 0.76);
  } else if (u_passMode > 1.5 && u_passMode < 2.5) {
    alpha = clamp(tex.a, 0.22, 0.94);
  }
  fragColor = vec4(litColor, alpha);
}
`;

// Pass 4: Instanced Mob Boxes Shader
const MOB_INST_VS = `#version 300 es
precision highp float;
layout(location = 0) in vec3 a_pos;
layout(location = 1) in vec3 a_normal;
// Per-instance attributes (divisor = 1)
layout(location = 2) in vec3 i_pos;
layout(location = 3) in vec3 i_scale;
layout(location = 4) in float i_yaw;
layout(location = 5) in vec4 i_color; // rgb + hurt/burn flag

uniform mat4 u_viewProj;
uniform vec3 u_camPos;

out vec3 v_color;
out float v_shade;
out float v_dist;
out vec3 v_worldPos;

void main() {
  float cy = cos(i_yaw);
  float sy = sin(i_yaw);
  vec3 scaled = a_pos * i_scale;
  vec3 rotated = vec3(
    scaled.x * cy + scaled.z * sy,
    scaled.y,
    -scaled.x * sy + scaled.z * cy
  );
  vec3 rn = vec3(
    a_normal.x * cy + a_normal.z * sy,
    a_normal.y,
    -a_normal.x * sy + a_normal.z * cy
  );
  vec3 wp = rotated + i_pos;
  v_worldPos = wp;
  v_dist = length(wp - u_camPos);
  v_shade = 0.62 + 0.32 * max(rn.y, 0.0) + 0.14 * abs(rn.x);
  v_color = i_color.rgb;
  gl_Position = u_viewProj * vec4(wp, 1.0);
}
`;

const MOB_INST_FS = `#version 300 es
precision highp float;
in vec3 v_color;
in float v_shade;
in float v_dist;
in vec3 v_worldPos;

uniform float u_daylight;
uniform vec3 u_fogColor;
uniform vec2 u_fogRange;
uniform float u_inWater;

out vec4 fragColor;

void main() {
  vec3 col = v_color * v_shade * max(0.32, u_daylight);
  float fogStart = u_inWater > 0.5 ? 6.0 : u_fogRange.x;
  float fogEnd   = u_inWater > 0.5 ? 28.0 : u_fogRange.y;
  float fogAmt = smoothstep(fogStart, fogEnd, v_dist);
  float edgeDist = min(
    min(v_worldPos.x - 1.0, 111.0 - v_worldPos.x),
    min(v_worldPos.z - 1.0, 111.0 - v_worldPos.z)
  );
  fogAmt = clamp(max(fogAmt, (1.0 - smoothstep(0.0, 8.0, edgeDist)) * 0.92), 0.0, 1.0);
  vec3 fogCol = u_inWater > 0.5 ? vec3(0.04, 0.24, 0.36) : u_fogColor;
  fragColor = vec4(mix(col, fogCol, fogAmt), 1.0);
}
`;

// Pass 5: Instanced Textured Item Drops & Falling Blocks Shader
const ITEM_INST_VS = `#version 300 es
precision highp float;
layout(location = 0) in vec3 a_pos;
layout(location = 1) in vec2 a_uv;
layout(location = 2) in float a_shade;
// Per-instance attributes (divisor = 1)
layout(location = 3) in vec3 i_pos;
layout(location = 4) in float i_scale;
layout(location = 5) in float i_yaw;
layout(location = 6) in float i_tile;

uniform mat4 u_viewProj;
uniform vec3 u_camPos;

out vec2 v_uv;
out float v_tile;
out float v_shade;
out float v_dist;

void main() {
  float cy = cos(i_yaw);
  float sy = sin(i_yaw);
  vec3 p = a_pos * i_scale;
  vec3 rp = vec3(p.x * cy + p.z * sy, p.y, -p.x * sy + p.z * cy) + i_pos;
  v_uv = a_uv;
  v_tile = i_tile;
  v_shade = a_shade;
  v_dist = length(rp - u_camPos);
  gl_Position = u_viewProj * vec4(rp, 1.0);
}
`;

const ITEM_INST_FS = `#version 300 es
precision highp float;
in vec2 v_uv;
in float v_tile;
in float v_shade;
in float v_dist;

uniform sampler2D u_atlas;
uniform vec4 u_atlasParams;
uniform float u_daylight;
uniform vec3 u_fogColor;
uniform vec2 u_fogRange;
uniform float u_inWater;

out vec4 fragColor;

void main() {
  float tileIdx = floor(v_tile + 0.5);
  float cols = u_atlasParams.w;
  float tx = mod(tileIdx, cols);
  float ty = floor(tileIdx / cols);
  vec2 cellOrigin = vec2(tx, ty) * u_atlasParams.x + vec2(u_atlasParams.y);
  vec2 atlasUv = cellOrigin + clamp(v_uv, 0.01, 0.99) * u_atlasParams.z;
  vec4 tex = texture(u_atlas, atlasUv);
  if (tex.a < 0.25) discard;

  vec3 col = tex.rgb * v_shade * max(0.38, u_daylight);
  float fogStart = u_inWater > 0.5 ? 6.0 : u_fogRange.x;
  float fogEnd   = u_inWater > 0.5 ? 28.0 : u_fogRange.y;
  float fogAmt = smoothstep(fogStart, fogEnd, v_dist);
  vec3 fogCol = u_inWater > 0.5 ? vec3(0.04, 0.24, 0.36) : u_fogColor;
  fragColor = vec4(mix(col, fogCol, fogAmt), 1.0);
}
`;

const SOLID_COLOR_VS = `#version 300 es
precision highp float;
layout(location = 0) in vec3 a_pos;
uniform mat4 u_mvp;
void main() {
  gl_Position = u_mvp * vec4(a_pos, 1.0);
}
`;

const SOLID_COLOR_FS = `#version 300 es
precision highp float;
uniform vec4 u_color;
out vec4 fragColor;
void main() {
  fragColor = u_color;
}
`;

const PARTICLE_VS = `#version 300 es
precision highp float;
layout(location = 0) in vec3 a_pos;
layout(location = 1) in vec3 a_normal;
uniform mat4 u_viewProj;
uniform vec3 u_offset;
uniform float u_scale;
uniform vec3 u_rot;
out float v_shade;
void main() {
  float cx = cos(u_rot.x), sx = sin(u_rot.x);
  float cy = cos(u_rot.y), sy = sin(u_rot.y);
  vec3 p = a_pos * u_scale;
  vec3 p1 = vec3(p.x, p.y * cx - p.z * sx, p.y * sx + p.z * cx);
  vec3 p2 = vec3(p1.x * cy + p1.z * sy, p1.y, -p1.x * sy + p1.z * cy);
  v_shade = 0.65 + 0.35 * max(a_normal.y, 0.0) + 0.15 * abs(a_normal.x);
  gl_Position = u_viewProj * vec4(p2 + u_offset, 1.0);
}
`;

const PARTICLE_FS = `#version 300 es
precision highp float;
in float v_shade;
uniform vec4 u_color;
out vec4 fragColor;
void main() {
  fragColor = vec4(u_color.rgb * v_shade, u_color.a);
}
`;

function compileShader(gl, type, source) {
  const sh = gl.createShader(type);
  gl.shaderSource(sh, source);
  gl.compileShader(sh);
  if (!gl.getShaderParameter(sh, gl.COMPILE_STATUS)) {
    const info = gl.getShaderInfoLog(sh);
    gl.deleteShader(sh);
    throw new Error(`WebGL2 shader compile error: ${info}`);
  }
  return sh;
}

function linkProgram(gl, vsSrc, fsSrc) {
  const vs = compileShader(gl, gl.VERTEX_SHADER, vsSrc);
  const fs = compileShader(gl, gl.FRAGMENT_SHADER, fsSrc);
  const prog = gl.createProgram();
  gl.attachShader(prog, vs);
  gl.attachShader(prog, fs);
  gl.linkProgram(prog);
  gl.deleteShader(vs);
  gl.deleteShader(fs);
  if (!gl.getProgramParameter(prog, gl.LINK_STATUS)) {
    const info = gl.getProgramInfoLog(prog);
    gl.deleteProgram(prog);
    throw new Error(`WebGL2 program link error: ${info}`);
  }
  return prog;
}

/* -------------------------------------------------------------------------- */
/* Procedural Geometry Builders                                               */
/* -------------------------------------------------------------------------- */

function pushBoxTriangles(out, x0, y0, z0, x1, y1, z1) {
  const faces = [
    [[x0, y1, z0], [x1, y1, z0], [x1, y1, z1], [x0, y1, z1]],
    [[x0, y0, z1], [x1, y0, z1], [x1, y0, z0], [x0, y0, z0]],
    [[x1, y0, z0], [x1, y1, z0], [x1, y1, z1], [x1, y0, z1]],
    [[x0, y0, z1], [x0, y1, z1], [x0, y1, z0], [x0, y0, z0]],
    [[x0, y0, z1], [x1, y0, z1], [x1, y1, z1], [x0, y1, z1]],
    [[x1, y0, z0], [x0, y0, z0], [x0, y1, z0], [x1, y1, z0]],
  ];
  for (const [a, b, c, d] of faces) {
    out.push(...a, ...b, ...c, ...a, ...c, ...d);
  }
}

function buildSelectionBarsMesh(thickness, expand = 0.005) {
  const out = [];
  const lo = -expand;
  const hi = 1.0 + expand;
  const t = thickness * 0.5;
  for (const y of [lo, hi]) for (const z of [lo, hi]) pushBoxTriangles(out, lo - t, y - t, z - t, hi + t, y + t, z + t);
  for (const x of [lo, hi]) for (const z of [lo, hi]) pushBoxTriangles(out, x - t, lo - t, z - t, x + t, hi + t, z + t);
  for (const x of [lo, hi]) for (const y of [lo, hi]) pushBoxTriangles(out, x - t, y - t, lo - t, x + t, y + t, hi + t);
  return new Float32Array(out);
}

function buildHighlightFacesMesh() {
  const e = 0.004;
  const lo = -e;
  const hi = 1.0 + e;
  const quads = [
    [[hi, 0, 0], [hi, 1, 0], [hi, 1, 1], [hi, 0, 1]],
    [[lo, 0, 1], [lo, 1, 1], [lo, 1, 0], [lo, 0, 0]],
    [[0, hi, 0], [1, hi, 0], [1, hi, 1], [0, hi, 1]],
    [[0, lo, 1], [1, lo, 1], [1, lo, 0], [0, lo, 0]],
    [[0, 0, hi], [1, 0, hi], [1, 1, hi], [0, 1, hi]],
    [[1, 0, lo], [0, 0, lo], [0, 1, lo], [1, 1, lo]],
  ];
  const out = [];
  for (const [a, b, c, d] of quads) out.push(...a, ...b, ...c, ...a, ...c, ...d);
  return new Float32Array(out);
}

function buildUnitCubeNormalMesh() {
  const s = 0.5;
  const out = [];
  const faces = [
    { n: [0, 1, 0], v: [[-s, s, -s], [s, s, -s], [s, s, s], [-s, s, s]] },
    { n: [0, -1, 0], v: [[-s, -s, s], [s, -s, s], [s, -s, -s], [-s, -s, -s]] },
    { n: [1, 0, 0], v: [[s, -s, -s], [s, s, -s], [s, s, s], [s, -s, s]] },
    { n: [-1, 0, 0], v: [[-s, -s, s], [-s, s, s], [-s, s, -s], [-s, -s, -s]] },
    { n: [0, 0, 1], v: [[-s, -s, s], [s, -s, s], [s, s, s], [-s, s, s]] },
    { n: [0, 0, -1], v: [[s, -s, -s], [-s, -s, -s], [-s, s, -s], [s, s, -s]] },
  ];
  for (const { n, v } of faces) {
    const [a, b, c, d] = v;
    for (const pt of [a, b, c, a, c, d]) out.push(pt[0], pt[1], pt[2], n[0], n[1], n[2]);
  }
  return new Float32Array(out);
}

function buildTexturedItemCubeMesh() {
  const s = 0.5;
  const out = [];
  const faces = [
    { sh: 1.0, v: [[-s, s, -s, 0, 0], [s, s, -s, 1, 0], [s, s, s, 1, 1], [-s, s, s, 0, 1]] },
    { sh: 0.62, v: [[-s, -s, s, 0, 0], [s, -s, s, 1, 0], [s, -s, -s, 1, 1], [-s, -s, -s, 0, 1]] },
    { sh: 0.86, v: [[s, s, -s, 0, 0], [s, s, s, 1, 0], [s, -s, s, 1, 1], [s, -s, -s, 0, 1]] },
    { sh: 0.78, v: [[-s, s, s, 0, 0], [-s, s, -s, 1, 0], [-s, -s, -s, 1, 1], [-s, -s, s, 0, 1]] },
    { sh: 0.92, v: [[-s, s, s, 0, 0], [s, s, s, 1, 0], [s, -s, s, 1, 1], [-s, -s, s, 0, 1]] },
    { sh: 0.74, v: [[s, s, -s, 0, 0], [-s, s, -s, 1, 0], [-s, -s, -s, 1, 1], [s, -s, -s, 0, 1]] },
  ];
  for (const f of faces) {
    const [a, b, c, d] = f.v;
    for (const pt of [a, b, c, a, c, d]) out.push(pt[0], pt[1], pt[2], pt[3], pt[4], f.sh);
  }
  return new Float32Array(out);
}

/**
 * Builds a stride-11 textured unit cube [0..1] for the 4-stage break crack decal overlay.
 */
function buildCrackDecalCube(tileId) {
  const e = 0.0025;
  const lo = -e;
  const hi = 1.0 + e;
  const out = [];
  const faces = [
    [[lo, hi, hi, 0, 1], [hi, hi, hi, 1, 1], [hi, hi, lo, 1, 0], [lo, hi, lo, 0, 0]],
    [[lo, lo, lo, 0, 0], [hi, lo, lo, 1, 0], [hi, lo, hi, 1, 1], [lo, lo, hi, 0, 1]],
    [[hi, lo, hi, 0, 1], [hi, lo, lo, 1, 1], [hi, hi, lo, 1, 0], [hi, hi, hi, 0, 0]],
    [[lo, lo, lo, 0, 1], [lo, lo, hi, 1, 1], [lo, hi, hi, 1, 0], [lo, hi, lo, 0, 0]],
    [[lo, lo, hi, 0, 1], [hi, lo, hi, 1, 1], [hi, hi, hi, 1, 0], [lo, hi, hi, 0, 0]],
    [[hi, lo, lo, 0, 1], [lo, lo, lo, 1, 1], [lo, hi, lo, 1, 0], [hi, hi, lo, 0, 0]],
  ];
  for (const [a, b, c, d] of faces) {
    for (const pt of [a, b, c, a, c, d]) {
      out.push(pt[0], pt[1], pt[2], pt[3], pt[4], tileId, 1.0, 1.0, 0.0, 15.0, 15.0);
    }
  }
  return new Float32Array(out);
}

/**
 * Builds a stride-11 textured unit cube centered at origin for the held-block viewmodel.
 */
function buildViewmodelCube(blockId) {
  const spec = BLOCK_FACE_TILES[blockId] || BLOCK_FACE_TILES[1];
  const s = 0.5;
  const out = [];
  const faces = [
    { tile: spec.top, shade: 1.0, v: [[-s, s, -s, 0, 0], [s, s, -s, 1, 0], [s, s, s, 1, 1], [-s, s, s, 0, 1]] },
    { tile: spec.bottom, shade: 0.62, v: [[-s, -s, s, 0, 0], [s, -s, s, 1, 0], [s, -s, -s, 1, 1], [-s, -s, -s, 0, 1]] },
    { tile: spec.side, shade: 0.86, v: [[s, s, -s, 0, 0], [s, s, s, 1, 0], [s, -s, s, 1, 1], [s, -s, -s, 0, 1]] },
    { tile: spec.side, shade: 0.78, v: [[-s, s, s, 0, 0], [-s, s, -s, 1, 0], [-s, -s, -s, 1, 1], [-s, -s, s, 0, 1]] },
    { tile: spec.side, shade: 0.92, v: [[-s, s, s, 0, 0], [s, s, s, 1, 0], [s, -s, s, 1, 1], [-s, -s, s, 0, 1]] },
    { tile: spec.side, shade: 0.74, v: [[s, s, -s, 0, 0], [-s, s, -s, 1, 0], [-s, -s, -s, 1, 1], [s, -s, -s, 0, 1]] },
  ];
  for (const f of faces) {
    const [a, b, c, d] = f.v;
    for (const pt of [a, b, c, a, c, d]) {
      out.push(pt[0], pt[1], pt[2], pt[3], pt[4], f.tile, f.shade, 1.0, spec.emissive, 4.0, 15.0);
    }
  }
  return new Float32Array(out);
}

/**
 * Normalizes either stride-11 (v2) or stride-10 (v1 fallback) vertex data into a
 * packed stride-11 Float32Array `[x,y,z,u,v,tile,shade,ao,emissive,block_light(0..15),sky_light(0..15)]`.
 */
export function normalizeVertexStride11(rawArray, strideHint = 0) {
  if (!rawArray || rawArray.length === 0) return new Float32Array(0);
  const len = rawArray.length;
  let stride = strideHint;
  if (stride !== 10 && stride !== 11) {
    if (len % 11 === 0 && len % 10 !== 0) stride = 11;
    else if (len % 10 === 0 && len % 11 !== 0) stride = 10;
    else stride = 11;
  }
  if (stride === 11) {
    return rawArray instanceof Float32Array ? rawArray : new Float32Array(rawArray);
  }
  // Upconvert v1 stride-10 buffer (block_light 0..1 -> 0..15, sky_light = 15)
  const verts = Math.floor(len / 10);
  const out = new Float32Array(verts * 11);
  for (let i = 0; i < verts; i++) {
    const s = i * 10;
    const d = i * 11;
    out[d] = rawArray[s];
    out[d + 1] = rawArray[s + 1];
    out[d + 2] = rawArray[s + 2];
    out[d + 3] = rawArray[s + 3];
    out[d + 4] = rawArray[s + 4];
    out[d + 5] = rawArray[s + 5];
    out[d + 6] = rawArray[s + 6];
    out[d + 7] = rawArray[s + 7];
    out[d + 8] = rawArray[s + 8];
    const bl = rawArray[s + 9];
    out[d + 9] = bl <= 1.01 ? bl * 15.0 : bl;
    out[d + 10] = 15.0;
  }
  return out;
}

/* -------------------------------------------------------------------------- */
/* VoxelRenderer (9-Pass WebGL2 Pipeline)                                     */
/* -------------------------------------------------------------------------- */

const MAX_MOB_BOXES = 256;
const MOB_INST_FLOATS = 11; // pos3, scale3, yaw1, color4
const MAX_ITEM_INSTS = 384;
const ITEM_INST_FLOATS = 6; // pos3, scale1, yaw1, tile1

export class VoxelRenderer {
  constructor(canvas) {
    this.canvas = canvas;
    const gl = canvas.getContext("webgl2", {
      antialias: false,
      alpha: false,
      depth: true,
      powerPreference: "high-performance",
    });
    if (!gl) {
      throw new Error("WebGL2 context unavailable on this browser/GPU.");
    }
    this.gl = gl;
    this.chunks = new Map();
    this.totalQuads = 0;
    this.totalGlassQuads = 0;
    this.totalCutoutQuads = 0;
    this.totalSolidBlocks = 0;
    this.particles = [];
    this.viewmodelBlockId = -1;
    this.viewmodelBuf = null;
    this.renderDistance = 96;

    // Upload padded 256×256 8×8 mipmapped atlas
    this.atlasPixels = buildAtlasPixels();
    this.atlasTex = gl.createTexture();
    gl.bindTexture(gl.TEXTURE_2D, this.atlasTex);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, ATLAS_SIZE, ATLAS_SIZE, 0, gl.RGBA, gl.UNSIGNED_BYTE, this.atlasPixels);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAX_LEVEL, 3);
    gl.generateMipmap(gl.TEXTURE_2D);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST_MIPMAP_LINEAR);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);

    // Pass 1: Sky program (8 Selûne lunar phases + night_brightness star scaling)
    this.skyProg = linkProgram(gl, SKY_VS, SKY_FS);
    this.skyVao = gl.createVertexArray();
    this.skyLoc = {
      invViewProj: gl.getUniformLocation(this.skyProg, "u_invViewProj"),
      sunDir: gl.getUniformLocation(this.skyProg, "u_sunDir"),
      dayFactor: gl.getUniformLocation(this.skyProg, "u_dayFactor"),
      lunarPhase: gl.getUniformLocation(this.skyProg, "u_lunarPhase"),
      nightBrightness: gl.getUniformLocation(this.skyProg, "u_nightBrightness"),
      timeSec: gl.getUniformLocation(this.skyProg, "u_timeSec"),
      inWater: gl.getUniformLocation(this.skyProg, "u_inWater"),
    };

    // Passes 2, 3, 6 (crack), 7, 8: Chunk program (stride-11)
    this.chunkProg = linkProgram(gl, CHUNK_VS, CHUNK_FS);
    this.chunkLoc = {
      viewProj: gl.getUniformLocation(this.chunkProg, "u_viewProj"),
      camPos: gl.getUniformLocation(this.chunkProg, "u_camPos"),
      atlas: gl.getUniformLocation(this.chunkProg, "u_atlas"),
      dayFactor: gl.getUniformLocation(this.chunkProg, "u_dayFactor"),
      daylight: gl.getUniformLocation(this.chunkProg, "u_daylight"),
      sunDir: gl.getUniformLocation(this.chunkProg, "u_sunDir"),
      fogColor: gl.getUniformLocation(this.chunkProg, "u_fogColor"),
      fogRange: gl.getUniformLocation(this.chunkProg, "u_fogRange"),
      inWater: gl.getUniformLocation(this.chunkProg, "u_inWater"),
      timeSec: gl.getUniformLocation(this.chunkProg, "u_timeSec"),
      passMode: gl.getUniformLocation(this.chunkProg, "u_passMode"),
      atlasParams: gl.getUniformLocation(this.chunkProg, "u_atlasParams"),
    };

    // Pass 4: Instanced Mob Boxes
    this.mobProg = linkProgram(gl, MOB_INST_VS, MOB_INST_FS);
    this.mobLoc = {
      viewProj: gl.getUniformLocation(this.mobProg, "u_viewProj"),
      camPos: gl.getUniformLocation(this.mobProg, "u_camPos"),
      daylight: gl.getUniformLocation(this.mobProg, "u_daylight"),
      fogColor: gl.getUniformLocation(this.mobProg, "u_fogColor"),
      fogRange: gl.getUniformLocation(this.mobProg, "u_fogRange"),
      inWater: gl.getUniformLocation(this.mobProg, "u_inWater"),
    };
    const unitCubeNorm = buildUnitCubeNormalMesh();
    this.mobVertCount = unitCubeNorm.length / 6;
    this.mobInstData = new Float32Array(MAX_MOB_BOXES * MOB_INST_FLOATS);
    this.mobVao = gl.createVertexArray();
    this.mobGeoVbo = gl.createBuffer();
    this.mobInstVbo = gl.createBuffer();
    gl.bindVertexArray(this.mobVao);
    gl.bindBuffer(gl.ARRAY_BUFFER, this.mobGeoVbo);
    gl.bufferData(gl.ARRAY_BUFFER, unitCubeNorm, gl.STATIC_DRAW);
    gl.enableVertexAttribArray(0);
    gl.vertexAttribPointer(0, 3, gl.FLOAT, false, 24, 0);
    gl.enableVertexAttribArray(1);
    gl.vertexAttribPointer(1, 3, gl.FLOAT, false, 24, 12);
    gl.bindBuffer(gl.ARRAY_BUFFER, this.mobInstVbo);
    gl.bufferData(gl.ARRAY_BUFFER, this.mobInstData.byteLength, gl.DYNAMIC_DRAW);
    const mobStride = MOB_INST_FLOATS * 4;
    gl.enableVertexAttribArray(2);
    gl.vertexAttribPointer(2, 3, gl.FLOAT, false, mobStride, 0);
    gl.vertexAttribDivisor(2, 1);
    gl.enableVertexAttribArray(3);
    gl.vertexAttribPointer(3, 3, gl.FLOAT, false, mobStride, 12);
    gl.vertexAttribDivisor(3, 1);
    gl.enableVertexAttribArray(4);
    gl.vertexAttribPointer(4, 1, gl.FLOAT, false, mobStride, 24);
    gl.vertexAttribDivisor(4, 1);
    gl.enableVertexAttribArray(5);
    gl.vertexAttribPointer(5, 4, gl.FLOAT, false, mobStride, 28);
    gl.vertexAttribDivisor(5, 1);
    gl.bindVertexArray(null);

    // Pass 5: Instanced Item Drops & Falling Blocks
    this.itemProg = linkProgram(gl, ITEM_INST_VS, ITEM_INST_FS);
    this.itemLoc = {
      viewProj: gl.getUniformLocation(this.itemProg, "u_viewProj"),
      camPos: gl.getUniformLocation(this.itemProg, "u_camPos"),
      atlas: gl.getUniformLocation(this.itemProg, "u_atlas"),
      atlasParams: gl.getUniformLocation(this.itemProg, "u_atlasParams"),
      daylight: gl.getUniformLocation(this.itemProg, "u_daylight"),
      fogColor: gl.getUniformLocation(this.itemProg, "u_fogColor"),
      fogRange: gl.getUniformLocation(this.itemProg, "u_fogRange"),
      inWater: gl.getUniformLocation(this.itemProg, "u_inWater"),
    };
    const itemCube = buildTexturedItemCubeMesh();
    this.itemVertCount = itemCube.length / 6;
    this.itemInstData = new Float32Array(MAX_ITEM_INSTS * ITEM_INST_FLOATS);
    this.itemVao = gl.createVertexArray();
    this.itemGeoVbo = gl.createBuffer();
    this.itemInstVbo = gl.createBuffer();
    gl.bindVertexArray(this.itemVao);
    gl.bindBuffer(gl.ARRAY_BUFFER, this.itemGeoVbo);
    gl.bufferData(gl.ARRAY_BUFFER, itemCube, gl.STATIC_DRAW);
    gl.enableVertexAttribArray(0);
    gl.vertexAttribPointer(0, 3, gl.FLOAT, false, 24, 0);
    gl.enableVertexAttribArray(1);
    gl.vertexAttribPointer(1, 2, gl.FLOAT, false, 24, 12);
    gl.enableVertexAttribArray(2);
    gl.vertexAttribPointer(2, 1, gl.FLOAT, false, 24, 20);
    gl.bindBuffer(gl.ARRAY_BUFFER, this.itemInstVbo);
    gl.bufferData(gl.ARRAY_BUFFER, this.itemInstData.byteLength, gl.DYNAMIC_DRAW);
    const itemStride = ITEM_INST_FLOATS * 4;
    gl.enableVertexAttribArray(3);
    gl.vertexAttribPointer(3, 3, gl.FLOAT, false, itemStride, 0);
    gl.vertexAttribDivisor(3, 1);
    gl.enableVertexAttribArray(4);
    gl.vertexAttribPointer(4, 1, gl.FLOAT, false, itemStride, 12);
    gl.vertexAttribDivisor(4, 1);
    gl.enableVertexAttribArray(5);
    gl.vertexAttribPointer(5, 1, gl.FLOAT, false, itemStride, 16);
    gl.vertexAttribDivisor(5, 1);
    gl.enableVertexAttribArray(6);
    gl.vertexAttribPointer(6, 1, gl.FLOAT, false, itemStride, 20);
    gl.vertexAttribDivisor(6, 1);
    gl.bindVertexArray(null);

    // Pass 6: Selection cage, face highlight, 4 crack-stage decal VAOs & break particles
    this.selProg = linkProgram(gl, SOLID_COLOR_VS, SOLID_COLOR_FS);
    this.selLoc = {
      mvp: gl.getUniformLocation(this.selProg, "u_mvp"),
      color: gl.getUniformLocation(this.selProg, "u_color"),
    };
    this.selOuter = this._createPosOnlyBuffer(buildSelectionBarsMesh(0.024, 0.005));
    this.selInner = this._createPosOnlyBuffer(buildSelectionBarsMesh(0.012, 0.0065));
    this.selFace = this._createPosOnlyBuffer(buildHighlightFacesMesh());
    this.crackStageBufs = [0, 1, 2, 3].map((s) => this._createMeshBuffer(buildCrackDecalCube(TILE_CRACK_BASE + s), 11));

    this.partProg = linkProgram(gl, PARTICLE_VS, PARTICLE_FS);
    this.partLoc = {
      viewProj: gl.getUniformLocation(this.partProg, "u_viewProj"),
      offset: gl.getUniformLocation(this.partProg, "u_offset"),
      scale: gl.getUniformLocation(this.partProg, "u_scale"),
      rot: gl.getUniformLocation(this.partProg, "u_rot"),
      color: gl.getUniformLocation(this.partProg, "u_color"),
    };
    this.partVao = gl.createVertexArray();
    this.partVbo = gl.createBuffer();
    gl.bindVertexArray(this.partVao);
    gl.bindBuffer(gl.ARRAY_BUFFER, this.partVbo);
    gl.bufferData(gl.ARRAY_BUFFER, unitCubeNorm, gl.STATIC_DRAW);
    gl.enableVertexAttribArray(0);
    gl.vertexAttribPointer(0, 3, gl.FLOAT, false, 24, 0);
    gl.enableVertexAttribArray(1);
    gl.vertexAttribPointer(1, 3, gl.FLOAT, false, 24, 12);
    gl.bindVertexArray(null);
    this.partVertCount = unitCubeNorm.length / 6;

    this._ensureViewmodelMesh(1);
  }

  setRenderDistance(blocks) {
    this.renderDistance = Math.max(36, Math.min(128, Number(blocks) || 96));
  }

  _createPosOnlyBuffer(f32) {
    const gl = this.gl;
    const vao = gl.createVertexArray();
    const vbo = gl.createBuffer();
    gl.bindVertexArray(vao);
    gl.bindBuffer(gl.ARRAY_BUFFER, vbo);
    gl.bufferData(gl.ARRAY_BUFFER, f32, gl.STATIC_DRAW);
    gl.enableVertexAttribArray(0);
    gl.vertexAttribPointer(0, 3, gl.FLOAT, false, 12, 0);
    gl.bindVertexArray(null);
    return { vao, vbo, vertCount: Math.floor(f32.length / 3) };
  }

  _ensureViewmodelMesh(blockId) {
    const id = blockId > 0 ? blockId : 1;
    if (this.viewmodelBlockId === id && this.viewmodelBuf) return;
    const gl = this.gl;
    if (this.viewmodelBuf) {
      if (this.viewmodelBuf.vao) gl.deleteVertexArray(this.viewmodelBuf.vao);
      if (this.viewmodelBuf.vbo) gl.deleteBuffer(this.viewmodelBuf.vbo);
    }
    this.viewmodelBuf = this._createMeshBuffer(buildViewmodelCube(id), 11);
    this.viewmodelBlockId = id;
  }

  resize() {
    const dpr = Math.min(window.devicePixelRatio || 1, 2);
    const w = Math.max(1, Math.floor(this.canvas.clientWidth * dpr));
    const h = Math.max(1, Math.floor(this.canvas.clientHeight * dpr));
    if (this.canvas.width !== w || this.canvas.height !== h) {
      this.canvas.width = w;
      this.canvas.height = h;
    }
    this.gl.viewport(0, 0, w, h);
    return w / h;
  }

  _createMeshBuffer(floatArray, strideHint = 0) {
    const gl = this.gl;
    if (!floatArray || floatArray.length === 0) {
      return { vao: null, vbo: null, vertCount: 0 };
    }
    const f32 = normalizeVertexStride11(floatArray, strideHint);
    if (f32.length === 0) return { vao: null, vbo: null, vertCount: 0 };

    const vao = gl.createVertexArray();
    const vbo = gl.createBuffer();
    gl.bindVertexArray(vao);
    gl.bindBuffer(gl.ARRAY_BUFFER, vbo);
    gl.bufferData(gl.ARRAY_BUFFER, f32, gl.STATIC_DRAW);

    // Stride-11: [x, y, z, u, v, tile, shade, ao, emissive, blockLight, skyLight]
    gl.enableVertexAttribArray(0);
    gl.vertexAttribPointer(0, 3, gl.FLOAT, false, STRIDE_BYTES, 0);
    gl.enableVertexAttribArray(1);
    gl.vertexAttribPointer(1, 2, gl.FLOAT, false, STRIDE_BYTES, 12);
    gl.enableVertexAttribArray(2);
    gl.vertexAttribPointer(2, 1, gl.FLOAT, false, STRIDE_BYTES, 20);
    gl.enableVertexAttribArray(3);
    gl.vertexAttribPointer(3, 1, gl.FLOAT, false, STRIDE_BYTES, 24);
    gl.enableVertexAttribArray(4);
    gl.vertexAttribPointer(4, 1, gl.FLOAT, false, STRIDE_BYTES, 28);
    gl.enableVertexAttribArray(5);
    gl.vertexAttribPointer(5, 1, gl.FLOAT, false, STRIDE_BYTES, 32);
    gl.enableVertexAttribArray(6);
    gl.vertexAttribPointer(6, 1, gl.FLOAT, false, STRIDE_BYTES, 36);
    gl.enableVertexAttribArray(7);
    gl.vertexAttribPointer(7, 1, gl.FLOAT, false, STRIDE_BYTES, 40);

    gl.bindVertexArray(null);
    return { vao, vbo, vertCount: Math.floor(f32.length / FLOATS_PER_VERTEX) };
  }

  _freeEntry(entry) {
    const gl = this.gl;
    for (const buf of [entry.solid, entry.cutout, entry.water, entry.glass]) {
      if (buf && buf.vao) gl.deleteVertexArray(buf.vao);
      if (buf && buf.vbo) gl.deleteBuffer(buf.vbo);
    }
  }

  uploadChunkMesh(mesh) {
    const prev = this.chunks.get(mesh.idx);
    if (prev) {
      this.totalQuads -= prev.quads;
      this.totalGlassQuads -= prev.glassQuads;
      this.totalCutoutQuads -= prev.cutoutQuads;
      this.totalSolidBlocks -= prev.solidBlocks;
      this._freeEntry(prev);
    }
    const strideHint = typeof mesh.stride === "number" ? mesh.stride : 0;
    const solid = this._createMeshBuffer(mesh.solid, strideHint);
    const cutout = this._createMeshBuffer(mesh.cutout, strideHint);
    const water = this._createMeshBuffer(mesh.water, strideHint);
    const glass = this._createMeshBuffer(mesh.glass, strideHint);
    const glassQuads =
      typeof mesh.glass_quads === "number"
        ? mesh.glass_quads
        : typeof mesh.glassQuads === "number"
        ? mesh.glassQuads
        : Math.floor(glass.vertCount / 6);
    const cutoutQuads = Math.floor(cutout.vertCount / 6);
    const quads =
      typeof mesh.quads === "number"
        ? mesh.quads
        : Math.floor((solid.vertCount + cutout.vertCount + water.vertCount + glass.vertCount) / 6);
    const solidBlocks = typeof mesh.solidBlocks === "number" ? mesh.solidBlocks : 0;

    const entry = {
      idx: mesh.idx,
      cx: mesh.cx,
      cz: mesh.cz,
      solid,
      cutout,
      water,
      glass,
      quads,
      glassQuads,
      cutoutQuads,
      solidBlocks,
    };
    this.chunks.set(mesh.idx, entry);
    this.totalQuads += quads;
    this.totalGlassQuads += glassQuads;
    this.totalCutoutQuads += cutoutQuads;
    this.totalSolidBlocks += solidBlocks;
  }

  clearChunks() {
    for (const entry of this.chunks.values()) this._freeEntry(entry);
    this.chunks.clear();
    this.particles.length = 0;
    this.totalQuads = 0;
    this.totalGlassQuads = 0;
    this.totalCutoutQuads = 0;
    this.totalSolidBlocks = 0;
  }

  spawnBreakParticles(bx, by, bz, blockId) {
    const col = BLOCK_PARTICLE_COLORS[blockId] || [0.72, 0.78, 0.86];
    for (let i = 0; i < 12; i++) {
      const ang = (i / 12) * Math.PI * 2 + (Math.random() - 0.5) * 0.45;
      const spd = 1.6 + Math.random() * 2.4;
      const shadeJitter = 0.86 + Math.random() * 0.28;
      this.particles.push({
        x: bx + 0.2 + Math.random() * 0.6,
        y: by + 0.2 + Math.random() * 0.6,
        z: bz + 0.2 + Math.random() * 0.6,
        vx: Math.cos(ang) * spd,
        vy: 2.2 + Math.random() * 3.0,
        vz: Math.sin(ang) * spd,
        rx: Math.random() * Math.PI,
        ry: Math.random() * Math.PI,
        vrx: (Math.random() - 0.5) * 9.0,
        vry: (Math.random() - 0.5) * 9.0,
        scale: 0.095 + Math.random() * 0.065,
        r: Math.min(1, col[0] * shadeJitter),
        g: Math.min(1, col[1] * shadeJitter),
        b: Math.min(1, col[2] * shadeJitter),
        age: 0,
        life: 0.42 + Math.random() * 0.24,
      });
    }
    if (this.particles.length > 96) {
      this.particles.splice(0, this.particles.length - 96);
    }
  }

  stepParticles(dtSec) {
    for (let i = this.particles.length - 1; i >= 0; i--) {
      const p = this.particles[i];
      p.age += dtSec;
      if (p.age >= p.life) {
        this.particles.splice(i, 1);
        continue;
      }
      p.vy -= 14.5 * dtSec;
      p.x += p.vx * dtSec;
      p.y += p.vy * dtSec;
      p.z += p.vz * dtSec;
      p.rx += p.vrx * dtSec;
      p.ry += p.vry * dtSec;
    }
  }

  /**
   * Unpacks stride-8 entity Float32Array `[kind, x, y, z, yaw, anim, health, flags]`
   * into instanced mob box buffers (Pass 4) and textured item/falling-block buffers (Pass 5).
   */
  _packEntities(entitiesBuf, timeSec) {
    let mobBoxes = 0;
    let itemCount = 0;
    if (!entitiesBuf || entitiesBuf.length < 8) return { mobBoxes, itemCount };

    const pushMobBox = (px, py, pz, sx, sy, sz, yaw, r, g, b) => {
      if (mobBoxes >= MAX_MOB_BOXES) return;
      const o = mobBoxes * MOB_INST_FLOATS;
      this.mobInstData[o] = px;
      this.mobInstData[o + 1] = py;
      this.mobInstData[o + 2] = pz;
      this.mobInstData[o + 3] = sx;
      this.mobInstData[o + 4] = sy;
      this.mobInstData[o + 5] = sz;
      this.mobInstData[o + 6] = yaw;
      this.mobInstData[o + 7] = r;
      this.mobInstData[o + 8] = g;
      this.mobInstData[o + 9] = b;
      this.mobInstData[o + 10] = 1.0;
      mobBoxes++;
    };

    const pushItem = (px, py, pz, scale, yaw, tileId) => {
      if (itemCount >= MAX_ITEM_INSTS) return;
      const o = itemCount * ITEM_INST_FLOATS;
      this.itemInstData[o] = px;
      this.itemInstData[o + 1] = py;
      this.itemInstData[o + 2] = pz;
      this.itemInstData[o + 3] = scale;
      this.itemInstData[o + 4] = yaw;
      this.itemInstData[o + 5] = tileId;
      itemCount++;
    };

    const count = Math.floor(entitiesBuf.length / 8);
    for (let i = 0; i < count; i++) {
      const o = i * 8;
      const kind = Math.round(entitiesBuf[o]);
      const x = entitiesBuf[o + 1];
      const y = entitiesBuf[o + 2];
      const z = entitiesBuf[o + 3];
      const yaw = entitiesBuf[o + 4];
      const anim = entitiesBuf[o + 5];
      const flags = Math.round(entitiesBuf[o + 7]);

      if (kind === 4) {
        // Item drop: bobbing rotating mini cube
        const bob = Math.sin(timeSec * 3.4 + anim * 2.1 + x + z) * 0.08;
        const spin = timeSec * 1.9 + anim;
        const tile = Math.max(0, Math.min(59, flags));
        pushItem(x, y + 0.22 + bob, z, 0.28, spin, tile);
        continue;
      }
      if (kind === 5) {
        // Falling gravity sand / block entity
        const tile = Math.max(0, Math.min(59, flags || 4));
        pushItem(x + 0.5, y + 0.5, z + 0.5, 1.0, 0.0, tile);
        continue;
      }

      const invuln = (flags & 1) !== 0; // Red hurt tint!
      const burning = (flags & 2) !== 0;
      const smallSlime = (flags & 4) !== 0;

      const tint = (r, g, b) => {
        if (invuln) return [Math.min(1, r * 0.45 + 0.72), g * 0.25, b * 0.25];
        if (burning) return [Math.min(1, r * 0.6 + 0.55), Math.min(1, g * 0.5 + 0.28), b * 0.2];
        return [r, g, b];
      };

      if (kind === 0) {
        // Moon-Wisp (floating cyan-silver spirit)
        const hover = Math.sin(timeSec * 4.0 + anim) * 0.14;
        const [r, g, b] = tint(0.32, 0.94, 0.86);
        pushMobBox(x, y + 0.65 + hover, z, 0.42, 0.42, 0.42, yaw, r, g, b);
        const [wr, wg, wb] = tint(0.84, 0.96, 1.0);
        pushMobBox(x, y + 0.72 + hover, z, 0.78, 0.14, 0.16, yaw, wr, wg, wb);
      } else if (kind === 1) {
        // Glow-Sheep (body + head)
        const [r, g, b] = tint(0.82, 0.95, 0.92);
        pushMobBox(x, y + 0.58, z, 0.72, 0.62, 1.05, yaw, r, g, b);
        const [hr, hg, hb] = tint(0.66, 0.76, 0.84);
        const fx = Math.sin(yaw) * 0.56;
        const fz = Math.cos(yaw) * 0.56;
        pushMobBox(x + fx, y + 0.82, z + fz, 0.42, 0.42, 0.44, yaw, hr, hg, hb);
      } else if (kind === 2) {
        // Umbra-Slime (hopping amethyst-obsidian gelatinous cube)
        const s = smallSlime ? 0.46 : 0.82;
        const squish = 1.0 + Math.sin(timeSec * 6.0 + anim) * 0.08;
        const [r, g, b] = tint(0.46, 0.24, 0.76);
        pushMobBox(x, y + (s * squish) * 0.5, z, s / squish, s * squish, s / squish, yaw, r, g, b);
      } else if (kind === 3) {
        // Shadow-Stalker (tall dark-violet stalker + glowing eyes)
        const [r, g, b] = tint(0.14, 0.12, 0.24);
        pushMobBox(x, y + 0.92, z, 0.58, 1.38, 0.42, yaw, r, g, b);
        const [hr, hg, hb] = tint(0.20, 0.16, 0.34);
        pushMobBox(x, y + 1.82, z, 0.48, 0.46, 0.48, yaw, hr, hg, hb);
        const [er, eg, eb] = tint(0.98, 0.36, 0.54);
        const fx = Math.sin(yaw) * 0.22;
        const fz = Math.cos(yaw) * 0.22;
        pushMobBox(x + fx, y + 1.84, z + fz, 0.34, 0.10, 0.08, yaw, er, eg, eb);
      }
    }

    return { mobBoxes, itemCount };
  }

  render(state, timeSec, opts = {}) {
    const gl = this.gl;
    const aspect = this.resize();

    // Use unquantized 64-bit IEEE float camera angles when provided by main.js
    // to avoid 3-decimal JSON stair-stepping during slow mouse pans.
    const camYaw = typeof opts.yaw === "number" && Number.isFinite(opts.yaw) ? opts.yaw : state.yaw;
    const camPitch = typeof opts.pitch === "number" && Number.isFinite(opts.pitch) ? opts.pitch : state.pitch;

    const cp = Math.cos(camPitch);
    const fx = Math.sin(camYaw) * cp;
    const fy = Math.sin(camPitch);
    const fz = Math.cos(camYaw) * cp;

    const rx = -Math.cos(camYaw);
    const rz = Math.sin(camYaw);
    const bobX = opts.bobX || 0;
    const bobY = (opts.bobY || 0) + (opts.landingDip || 0);
    const fovDeg = opts.fovDeg || 72;

    const eye = [state.x + rx * bobX, state.eyeY + bobY, state.z + rz * bobX];
    const center = [eye[0] + fx, eye[1] + fy, eye[2] + fz];
    const proj = mat4Perspective((fovDeg * Math.PI) / 180, aspect, 0.08, 220.0);
    const view = mat4LookAt(eye, center, [0, 1, 0]);
    const viewProj = mat4Multiply(proj, view);
    const invViewProj = mat4Invert(viewProj);

    const skyInfo = opts.sky || {};
    const tod = typeof skyInfo.tod === "number" ? skyInfo.tod : typeof state.tod === "number" ? state.tod : 0.25;
    const lunarPhase =
      typeof skyInfo.lunar_phase === "number"
        ? skyInfo.lunar_phase
        : typeof state.lunarPhase === "number"
        ? state.lunarPhase
        : 1;
    const nightBrightness =
      typeof skyInfo.night_brightness === "number"
        ? skyInfo.night_brightness
        : 0.15 + 0.30 * (1 - Math.abs(((lunarPhase % 8) - 4) / 4));

    const sunAngle = tod * Math.PI * 2.0;
    const sunY = Math.sin(sunAngle) * 0.64;
    const sunX = Math.cos(sunAngle) * 0.82;
    const sunZ = -0.76;
    const sunLen = Math.hypot(sunX, sunY, sunZ) || 1;
    const sunDir = [sunX / sunLen, sunY / sunLen, sunZ / sunLen];
    const dayFactor = Math.max(0, Math.min(1, (Math.sin(sunAngle) + 0.28) / 0.65));
    const daylight =
      typeof skyInfo.daylight === "number"
        ? skyInfo.daylight
        : nightBrightness + (1.0 - nightBrightness) * dayFactor;

    const fogR = 0.078 * (1 - dayFactor) + 0.74 * dayFactor;
    const fogG = 0.133 * (1 - dayFactor) + 0.87 * dayFactor;
    const fogB = 0.239 * (1 - dayFactor) + 0.98 * dayFactor;
    const fogEnd = Math.max(40, this.renderDistance);
    const fogStart = fogEnd * 0.52;

    const eyeInWater = Boolean(state.eye_in_water !== undefined ? state.eye_in_water : state.eyeInWater);
    const inWater = eyeInWater ? 1.0 : 0.0;

    gl.clearColor(fogR, fogG, fogB, 1.0);
    gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
    gl.frontFace(gl.CCW);

    let drawCalls = 0;
    let renderedVerts = 0;

    // ------------------------------------------------------------------------
    // Pass 1: Sky Dome + Sun + 8-Phase Selûne Moon + Stars + Clouds
    // ------------------------------------------------------------------------
    gl.disable(gl.DEPTH_TEST);
    gl.disable(gl.CULL_FACE);
    gl.depthMask(false);
    gl.useProgram(this.skyProg);
    gl.uniformMatrix4fv(this.skyLoc.invViewProj, false, invViewProj);
    gl.uniform3fv(this.skyLoc.sunDir, sunDir);
    gl.uniform1f(this.skyLoc.dayFactor, dayFactor);
    gl.uniform1f(this.skyLoc.lunarPhase, lunarPhase);
    gl.uniform1f(this.skyLoc.nightBrightness, nightBrightness);
    gl.uniform1f(this.skyLoc.timeSec, timeSec);
    gl.uniform1f(this.skyLoc.inWater, inWater);
    gl.bindVertexArray(this.skyVao);
    gl.drawArrays(gl.TRIANGLES, 0, 3);
    drawCalls++;

    // Shared chunk uniforms for Passes 2, 3, 6 (crack), 7, 8
    gl.enable(gl.DEPTH_TEST);
    gl.depthFunc(gl.LEQUAL);
    gl.depthMask(true);
    gl.disable(gl.BLEND);
    gl.useProgram(this.chunkProg);
    gl.activeTexture(gl.TEXTURE0);
    gl.bindTexture(gl.TEXTURE_2D, this.atlasTex);
    gl.uniform1i(this.chunkLoc.atlas, 0);
    gl.uniformMatrix4fv(this.chunkLoc.viewProj, false, viewProj);
    gl.uniform3fv(this.chunkLoc.camPos, eye);
    gl.uniform1f(this.chunkLoc.dayFactor, dayFactor);
    gl.uniform1f(this.chunkLoc.daylight, daylight);
    gl.uniform3fv(this.chunkLoc.sunDir, sunDir);
    gl.uniform3f(this.chunkLoc.fogColor, fogR, fogG, fogB);
    gl.uniform2f(this.chunkLoc.fogRange, fogStart, fogEnd);
    gl.uniform1f(this.chunkLoc.inWater, inWater);
    gl.uniform1f(this.chunkLoc.timeSec, timeSec);
    gl.uniform4f(
      this.chunkLoc.atlasParams,
      TILE_CELL / ATLAS_SIZE,
      TILE_PAD / ATLAS_SIZE,
      TILE_SIZE / ATLAS_SIZE,
      TILES_PER_ROW
    );

    const maxDistSq = (fogEnd + 24) * (fogEnd + 24);
    const cutoutChunks = [];
    const glassChunks = [];
    const waterChunks = [];

    // ------------------------------------------------------------------------
    // Pass 2: Opaque Solid Chunks (depth write on, back-face culling)
    // ------------------------------------------------------------------------
    gl.enable(gl.CULL_FACE);
    gl.cullFace(gl.BACK);
    gl.uniform1f(this.chunkLoc.passMode, 0.0);

    for (const chunk of this.chunks.values()) {
      const dx = chunk.cx * 16 + 8 - eye[0];
      const dz = chunk.cz * 16 + 8 - eye[2];
      const distSq = dx * dx + dz * dz;
      if (distSq > maxDistSq) continue;

      if (chunk.solid.vertCount > 0) {
        gl.bindVertexArray(chunk.solid.vao);
        gl.drawArrays(gl.TRIANGLES, 0, chunk.solid.vertCount);
        renderedVerts += chunk.solid.vertCount;
        drawCalls++;
      }
      if (chunk.cutout.vertCount > 0) cutoutChunks.push(chunk);
      if (chunk.glass.vertCount > 0) glassChunks.push({ chunk, distSq });
      if (chunk.water.vertCount > 0) waterChunks.push({ chunk, distSq });
    }

    // ------------------------------------------------------------------------
    // Pass 3: Alpha-Tested Cutout Chunks (leaves, torches, doors, flowers)
    // ------------------------------------------------------------------------
    gl.disable(gl.CULL_FACE);
    if (cutoutChunks.length > 0) {
      gl.uniform1f(this.chunkLoc.passMode, 4.0);
      for (const chunk of cutoutChunks) {
        gl.bindVertexArray(chunk.cutout.vao);
        gl.drawArrays(gl.TRIANGLES, 0, chunk.cutout.vertCount);
        renderedVerts += chunk.cutout.vertCount;
        drawCalls++;
      }
    }

    // Pack entity instances once for Passes 4 & 5
    const { mobBoxes, itemCount } = this._packEntities(opts.entities, timeSec);

    // ------------------------------------------------------------------------
    // Pass 4: Instanced Mobs (with red hurt tint when invuln_ms > 0)
    // ------------------------------------------------------------------------
    if (mobBoxes > 0) {
      gl.useProgram(this.mobProg);
      gl.uniformMatrix4fv(this.mobLoc.viewProj, false, viewProj);
      gl.uniform3fv(this.mobLoc.camPos, eye);
      gl.uniform1f(this.mobLoc.daylight, daylight);
      gl.uniform3f(this.mobLoc.fogColor, fogR, fogG, fogB);
      gl.uniform2f(this.mobLoc.fogRange, fogStart, fogEnd);
      gl.uniform1f(this.mobLoc.inWater, inWater);
      gl.bindVertexArray(this.mobVao);
      gl.bindBuffer(gl.ARRAY_BUFFER, this.mobInstVbo);
      gl.bufferSubData(gl.ARRAY_BUFFER, 0, this.mobInstData.subarray(0, mobBoxes * MOB_INST_FLOATS));
      gl.drawArraysInstanced(gl.TRIANGLES, 0, this.mobVertCount, mobBoxes);
      drawCalls++;
    }

    // ------------------------------------------------------------------------
    // Pass 5: Instanced Bobbing Item Entities & Falling Blocks
    // ------------------------------------------------------------------------
    if (itemCount > 0) {
      gl.useProgram(this.itemProg);
      gl.activeTexture(gl.TEXTURE0);
      gl.bindTexture(gl.TEXTURE_2D, this.atlasTex);
      gl.uniform1i(this.itemLoc.atlas, 0);
      gl.uniformMatrix4fv(this.itemLoc.viewProj, false, viewProj);
      gl.uniform3fv(this.itemLoc.camPos, eye);
      gl.uniform4f(
        this.itemLoc.atlasParams,
        TILE_CELL / ATLAS_SIZE,
        TILE_PAD / ATLAS_SIZE,
        TILE_SIZE / ATLAS_SIZE,
        TILES_PER_ROW
      );
      gl.uniform1f(this.itemLoc.daylight, daylight);
      gl.uniform3f(this.itemLoc.fogColor, fogR, fogG, fogB);
      gl.uniform2f(this.itemLoc.fogRange, fogStart, fogEnd);
      gl.uniform1f(this.itemLoc.inWater, inWater);
      gl.bindVertexArray(this.itemVao);
      gl.bindBuffer(gl.ARRAY_BUFFER, this.itemInstVbo);
      gl.bufferSubData(gl.ARRAY_BUFFER, 0, this.itemInstData.subarray(0, itemCount * ITEM_INST_FLOATS));
      gl.drawArraysInstanced(gl.TRIANGLES, 0, this.itemVertCount, itemCount);
      drawCalls++;
    }

    // ------------------------------------------------------------------------
    // Pass 6: Overlay — Block Highlight + 4-Stage Crack Decal + Break Particles
    // ------------------------------------------------------------------------
    if (state.hit) {
      const model = mat4TRS(state.bx, state.by, state.bz, 0, 0, 0, 1, 1, 1);
      const selMvp = mat4Multiply(viewProj, model);

      // 4-Stage Crack Decal with Polygon Offset (SC2-009)
      const mining = opts.mining || null;
      const crackStage = Math.max(
        0,
        Math.min(
          4,
          mining && mining.active && typeof mining.stage === "number"
            ? mining.stage
            : typeof state.breakStage === "number"
            ? state.breakStage
            : 0
        )
      );
      if (crackStage >= 1 && crackStage <= 4) {
        const cx = mining && Array.isArray(mining.pos) ? mining.pos[0] : state.bx;
        const cy = mining && Array.isArray(mining.pos) ? mining.pos[1] : state.by;
        const cz = mining && Array.isArray(mining.pos) ? mining.pos[2] : state.bz;
        const crackMvp = mat4Multiply(viewProj, mat4TRS(cx, cy, cz, 0, 0, 0, 1, 1, 1));
        gl.enable(gl.POLYGON_OFFSET_FILL);
        gl.polygonOffset(-2.0, -2.0);
        gl.enable(gl.BLEND);
        gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
        gl.depthMask(false);
        gl.useProgram(this.chunkProg);
        gl.activeTexture(gl.TEXTURE0);
        gl.bindTexture(gl.TEXTURE_2D, this.atlasTex);
        gl.uniformMatrix4fv(this.chunkLoc.viewProj, false, crackMvp);
        gl.uniform1f(this.chunkLoc.passMode, 5.0);
        const cbuf = this.crackStageBufs[crackStage - 1];
        gl.bindVertexArray(cbuf.vao);
        gl.drawArrays(gl.TRIANGLES, 0, cbuf.vertCount);
        drawCalls++;
        gl.depthMask(true);
        gl.disable(gl.POLYGON_OFFSET_FILL);
        gl.uniformMatrix4fv(this.chunkLoc.viewProj, false, viewProj);
      }

      gl.useProgram(this.selProg);
      gl.uniformMatrix4fv(this.selLoc.mvp, false, selMvp);
      gl.enable(gl.BLEND);
      gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
      gl.uniform4f(this.selLoc.color, 0.04, 0.07, 0.14, 0.94);
      gl.bindVertexArray(this.selOuter.vao);
      gl.drawArrays(gl.TRIANGLES, 0, this.selOuter.vertCount);
      drawCalls++;

      gl.uniform4f(this.selLoc.color, 0.96, 0.98, 1.0, 0.95);
      gl.bindVertexArray(this.selInner.vao);
      gl.drawArrays(gl.TRIANGLES, 0, this.selInner.vertCount);
      drawCalls++;

      let faceIdx = -1;
      if (state.nx === 1) faceIdx = 0;
      else if (state.nx === -1) faceIdx = 1;
      else if (state.ny === 1) faceIdx = 2;
      else if (state.ny === -1) faceIdx = 3;
      else if (state.nz === 1) faceIdx = 4;
      else if (state.nz === -1) faceIdx = 5;
      if (faceIdx >= 0) {
        gl.depthMask(false);
        const pulse = 0.14 + 0.04 * Math.sin(timeSec * 4.0);
        gl.uniform4f(this.selLoc.color, 0.22, 0.91, 0.776, pulse);
        gl.bindVertexArray(this.selFace.vao);
        gl.drawArrays(gl.TRIANGLES, faceIdx * 6, 6);
        drawCalls++;
        gl.depthMask(true);
      }
      gl.disable(gl.BLEND);
    }

    if (this.particles.length > 0) {
      gl.enable(gl.BLEND);
      gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
      gl.useProgram(this.partProg);
      gl.uniformMatrix4fv(this.partLoc.viewProj, false, viewProj);
      gl.bindVertexArray(this.partVao);
      for (const p of this.particles) {
        const fade = Math.max(0, 1 - p.age / p.life);
        gl.uniform3f(this.partLoc.offset, p.x, p.y, p.z);
        gl.uniform1f(this.partLoc.scale, p.scale * (0.55 + 0.45 * fade));
        gl.uniform3f(this.partLoc.rot, p.rx, p.ry, 0.0);
        gl.uniform4f(this.partLoc.color, p.r, p.g, p.b, fade);
        gl.drawArrays(gl.TRIANGLES, 0, this.partVertCount);
        drawCalls++;
      }
      gl.disable(gl.BLEND);
    }

    // ------------------------------------------------------------------------
    // Pass 7: Blended Glass Chunks (sorted back-to-front)
    // ------------------------------------------------------------------------
    if (glassChunks.length > 0) {
      glassChunks.sort((a, b) => b.distSq - a.distSq);
      gl.enable(gl.BLEND);
      gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
      gl.depthMask(false);
      gl.useProgram(this.chunkProg);
      gl.activeTexture(gl.TEXTURE0);
      gl.bindTexture(gl.TEXTURE_2D, this.atlasTex);
      gl.uniformMatrix4fv(this.chunkLoc.viewProj, false, viewProj);
      gl.uniform1f(this.chunkLoc.passMode, 2.0);
      for (const { chunk } of glassChunks) {
        gl.bindVertexArray(chunk.glass.vao);
        gl.drawArrays(gl.TRIANGLES, 0, chunk.glass.vertCount);
        renderedVerts += chunk.glass.vertCount;
        drawCalls++;
      }
      gl.depthMask(true);
      gl.disable(gl.BLEND);
    }

    // ------------------------------------------------------------------------
    // Pass 8: Blended Water Chunks (sorted back-to-front) + Held-Block Viewmodel
    // ------------------------------------------------------------------------
    if (waterChunks.length > 0) {
      waterChunks.sort((a, b) => b.distSq - a.distSq);
      gl.enable(gl.BLEND);
      gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
      gl.depthMask(false);
      gl.useProgram(this.chunkProg);
      gl.activeTexture(gl.TEXTURE0);
      gl.bindTexture(gl.TEXTURE_2D, this.atlasTex);
      gl.uniformMatrix4fv(this.chunkLoc.viewProj, false, viewProj);
      gl.uniform1f(this.chunkLoc.passMode, 1.0);
      for (const { chunk } of waterChunks) {
        gl.bindVertexArray(chunk.water.vao);
        gl.drawArrays(gl.TRIANGLES, 0, chunk.water.vertCount);
        renderedVerts += chunk.water.vertCount;
        drawCalls++;
      }
      gl.depthMask(true);
      gl.disable(gl.BLEND);
    }

    const heldBlockId = opts.heldBlockId || 0;
    if (heldBlockId > 0) {
      this._ensureViewmodelMesh(heldBlockId);
      if (this.viewmodelBuf && this.viewmodelBuf.vertCount > 0) {
        const vmSpec = BLOCK_FACE_TILES[heldBlockId] || BLOCK_FACE_TILES[1];
        gl.clear(gl.DEPTH_BUFFER_BIT);
        gl.enable(gl.DEPTH_TEST);
        gl.depthFunc(gl.LEQUAL);
        if (vmSpec.translucent) {
          gl.enable(gl.BLEND);
          gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
        } else {
          gl.disable(gl.BLEND);
        }
        const swing = opts.swingProgress || 0;
        const swingArc = Math.sin(swing * Math.PI);
        const pop = opts.slotPop || 0;
        const vmProj = mat4Perspective((48 * Math.PI) / 180, aspect, 0.05, 10.0);
        const vmModel = mat4TRS(
          0.64 + (opts.bobX || 0) * 1.4 - swingArc * 0.14,
          -0.52 + (opts.bobY || 0) * 1.3 - pop * 0.12 - swingArc * 0.08,
          -1.36 - swingArc * 0.12,
          0.24 + swingArc * 0.52,
          -0.62 - swingArc * 0.35,
          0.08,
          0.38,
          0.38,
          0.38
        );
        const vmMvp = mat4Multiply(vmProj, vmModel);
        gl.useProgram(this.chunkProg);
        gl.activeTexture(gl.TEXTURE0);
        gl.bindTexture(gl.TEXTURE_2D, this.atlasTex);
        gl.uniform1i(this.chunkLoc.atlas, 0);
        gl.uniformMatrix4fv(this.chunkLoc.viewProj, false, vmMvp);
        gl.uniform3f(this.chunkLoc.camPos, 0, 0, 0);
        gl.uniform1f(this.chunkLoc.dayFactor, Math.max(0.35, dayFactor));
        gl.uniform1f(this.chunkLoc.daylight, Math.max(0.55, daylight));
        gl.uniform3f(this.chunkLoc.sunDir, 0.4, 0.8, 0.5);
        gl.uniform1f(this.chunkLoc.inWater, 0.0);
        gl.uniform1f(this.chunkLoc.passMode, 3.0);
        gl.bindVertexArray(this.viewmodelBuf.vao);
        gl.drawArrays(gl.TRIANGLES, 0, this.viewmodelBuf.vertCount);
        drawCalls++;
        gl.disable(gl.BLEND);
      }
    }

    gl.depthMask(true);
    gl.bindVertexArray(null);

    return {
      drawCalls,
      loadedChunks: this.chunks.size,
      renderedQuads: Math.floor(renderedVerts / 6),
      renderedTris: Math.floor(renderedVerts / 3),
      glassQuads: this.totalGlassQuads,
      cutoutQuads: this.totalCutoutQuads,
      solidBlocks: this.totalSolidBlocks,
      activeParticles: this.particles.length,
      renderedMobs: mobBoxes,
      renderedItems: itemCount,
      lunarPhase,
      passCount: 9,
    };
  }
}
