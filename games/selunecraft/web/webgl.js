/**
 * SelûneCraft Raw WebGL2 Voxel Renderer (GLSL ES 3.00)
 *
 * Upgraded Playtest Polish Pipeline:
 * - Stride-10 vertex layout: [x, y, z, u, v, tile_id, face_shade, ao, emissive, blockLight]
 * - Padded 128×128 mipmapped texture atlas (NEAREST_MIPMAP_LINEAR, zero bleed, speckle-free leaves)
 * - 3-pass chunk rendering: opaque solid -> back-to-front translucent water & Starlight Glass
 * - Emissive silver-cyan BFS block light + directional sun/moon lighting + soft world-edge fog
 * - Eye-based underwater fog & sky tint (`state.eye_in_water`)
 * - Framing Astral Midnight crescent moon (~40° along +z shrine axis), round gamma-correct stars & drifting clouds
 * - High-contrast thick 3D quad-bar selection outline + subtle target-face highlight
 * - 12-cube 3D break particle bursts + bottom-right textured held-block viewmodel cube
 */

import {
  ATLAS_SIZE,
  TILE_CELL,
  TILE_PAD,
  TILE_SIZE,
  TILES_PER_ROW,
  BLOCK_PARTICLE_COLORS,
  BLOCK_FACE_TILES,
  buildAtlasPixels,
} from "./atlas.js";

export const FLOATS_PER_VERTEX = 10;
const STRIDE_BYTES = FLOATS_PER_VERTEX * 4; // 40 bytes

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
  zx /= len;
  zy /= len;
  zz /= len;

  let xx = up[1] * zz - up[2] * zy;
  let xy = up[2] * zx - up[0] * zz;
  let xz = up[0] * zy - up[1] * zx;
  len = Math.hypot(xx, xy, xz) || 1;
  xx /= len;
  xy /= len;
  xz /= len;

  const yx = zy * xz - zz * xy;
  const yy = zz * xx - zx * xz;
  const yz = zx * xy - zy * xx;

  const out = new Float32Array(16);
  out[0] = xx;
  out[1] = yx;
  out[2] = zx;
  out[3] = 0;
  out[4] = xy;
  out[5] = yy;
  out[6] = zy;
  out[7] = 0;
  out[8] = xz;
  out[9] = yz;
  out[10] = zz;
  out[11] = 0;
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

  // R = Ry * Rx * Rz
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
  float a = hash21(i);
  float b = hash21(i + vec2(1.0, 0.0));
  float c = hash21(i + vec2(0.0, 1.0));
  float d = hash21(i + vec2(1.0, 1.0));
  return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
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

void main() {
  vec4 pNear = u_invViewProj * vec4(v_ndc, -1.0, 1.0);
  vec4 pFar  = u_invViewProj * vec4(v_ndc,  1.0, 1.0);
  vec3 dir = normalize(pFar.xyz / pFar.w - pNear.xyz / pNear.w);

  float h = clamp(dir.y * 0.5 + 0.5, 0.0, 1.0);
  float horizon = pow(1.0 - abs(dir.y), 4.0);

  // Day palette
  vec3 dayZenith  = vec3(0.14, 0.36, 0.72);
  vec3 dayMid     = vec3(0.39, 0.66, 0.92);
  vec3 dayHorizon = vec3(0.74, 0.87, 0.98);
  vec3 daySky = mix(dayHorizon, mix(dayMid, dayZenith, smoothstep(0.5, 0.95, h)), smoothstep(0.45, 0.72, h));

  // Astral Midnight palette (#070B16 -> #0D1528 -> #14223D)
  vec3 nightZenith  = vec3(0.027, 0.043, 0.086);
  vec3 nightMid     = vec3(0.051, 0.082, 0.157);
  vec3 nightHorizon = vec3(0.078, 0.133, 0.239);
  vec3 nightSky = mix(nightHorizon, mix(nightMid, nightZenith, smoothstep(0.5, 0.95, h)), smoothstep(0.42, 0.75, h));

  // Twilight band around dawn/sunset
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

  // Selûne Crescent Moon + Moonglow Halo + Circle of Seven Silver Stars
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
      float rMain = length(vec2(mx, my));
      float rCut  = length(vec2(mx - 0.025, my - 0.011));
      float crescent = smoothstep(0.068, 0.063, rMain) * smoothstep(0.052, 0.058, rCut);
      float halo = exp(-rMain * 10.5) * 0.34;
      sky += nightVis * (vec3(0.88, 0.92, 0.97) * crescent * 1.18 + vec3(0.22, 0.91, 0.776) * halo);

      // Seven Silver Stars orbiting Selûne at 51.43° spacing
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

    // Crisp round gamma-correct radial starfield with magnitude falloff & horizon fade (P1-7)
    if (dir.y > 0.01) {
      float horizonFade = smoothstep(0.02, 0.28, dir.y);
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
        sky += nightVis * horizonFade * disc * twinkle * tint * mix(0.45, 1.15, mag);
      }
    }
  }

  // Soft drifting 2D cloud layer (P1-7)
  if (dir.y > 0.03) {
    vec2 cloudUv = (dir.xz / (dir.y + 0.16)) * 1.9 + vec2(u_timeSec * 0.016, u_timeSec * 0.007);
    float c = cloudFbm(cloudUv);
    float cloudMask = smoothstep(0.56, 0.82, c) * smoothstep(0.03, 0.26, dir.y);
    vec3 dayCloud = mix(vec3(0.96, 0.97, 1.0), vec3(1.0, 0.84, 0.72), twilight * 0.75);
    vec3 nightCloud = vec3(0.14, 0.20, 0.34);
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

uniform mat4 u_viewProj;
uniform vec3 u_camPos;

out vec2 v_uv;
out float v_tile;
out float v_shade;
out float v_ao;
out float v_emissive;
out float v_blockLight;
out float v_dist;
out vec3 v_worldPos;

void main() {
  v_uv = a_uv;
  v_tile = a_tile;
  v_shade = a_shade;
  v_ao = a_ao;
  v_emissive = a_emissive;
  v_blockLight = a_blockLight;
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
in float v_dist;
in vec3 v_worldPos;

uniform sampler2D u_atlas;
uniform vec3 u_camPos;
uniform float u_dayFactor;
uniform vec3 u_sunDir;
uniform vec3 u_fogColor;
uniform float u_inWater;
uniform float u_timeSec;
uniform float u_passMode; // 0 = solid, 1 = water, 2 = glass, 3 = viewmodel
uniform vec4 u_atlasParams; // (cellSpan, padSpan, tileSpan, tilesPerRow)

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
    // Gentle animated water surface shimmer without UV wrap gradient spikes
    localUv.x = fract(localUv.x + u_timeSec * 0.055);
    localUv = clamp(localUv, 0.004, 0.996);
  }

  vec2 cellOrigin = vec2(tx, ty) * u_atlasParams.x + vec2(u_atlasParams.y);
  vec2 atlasUv = cellOrigin + localUv * u_atlasParams.z;
  vec4 tex = textureGrad(u_atlas, atlasUv, gradDx, gradDy);

  // Alpha-test cutout for leaves (tile 8) with mipmap-friendly threshold
  if (tileIdx > 7.5 && tileIdx < 8.5 && tex.a < 0.42) {
    discard;
  }

  // World-space face normal via screen-space derivatives (zero extra vertex bytes)
  vec3 dpx = dFdx(v_worldPos);
  vec3 dpy = dFdy(v_worldPos);
  vec3 nrm = normalize(cross(dpx, dpy) + vec3(0.0, 1e-6, 0.0));
  if (!gl_FrontFacing) {
    nrm = -nrm;
  }

  // Distinct Day / Sunset / Astral Midnight lighting with directional sun & moon term (P0-3)
  float twilight = clamp(1.0 - abs(u_dayFactor - 0.5) * 2.2, 0.0, 1.0);
  vec3 sunDirN = normalize(u_sunDir);
  vec3 moonDirN = -sunDirN;
  float sunNdotL = max(dot(nrm, sunDirN), 0.0);
  float moonNdotL = max(dot(nrm, moonDirN), 0.0);

  vec3 dayAmb = mix(vec3(0.82, 0.84, 0.88), vec3(0.76, 0.62, 0.64), twilight * 0.55);
  vec3 nightAmb = vec3(0.24, 0.32, 0.48);
  vec3 ambientCol = mix(nightAmb, dayAmb, u_dayFactor);

  vec3 sunCol = mix(vec3(0.36, 0.34, 0.28), vec3(0.46, 0.28, 0.16), twilight);
  vec3 moonCol = vec3(0.16, 0.24, 0.38);
  vec3 dirLight = sunCol * sunNdotL * u_dayFactor + moonCol * moonNdotL * (1.0 - u_dayFactor);

  float shade = v_shade * v_ao;

  // Silver-cyan emissive BFS block light (P0-3): illuminates nearby grass/marble at Astral Midnight
  float bLight = clamp(v_blockLight, 0.0, 1.0);
  vec3 blockLightCol = vec3(0.55, 0.88, 1.0) * bLight * 0.95;

  vec3 litColor = tex.rgb * (ambientCol * shade + dirLight * mix(0.65, 1.0, v_ao) + blockLightCol * mix(0.78, 1.0, v_ao));

  // Self-emissive Selûne blocks (Silverfire Lantern & Tears of Selûne Crystal)
  if (v_emissive > 0.5) {
    float pulse = 0.94 + 0.08 * sin(u_timeSec * 2.4);
    vec3 glowBoost = tex.rgb * (1.30 * pulse) * mix(0.88, 1.0, v_ao);
    litColor = mix(litColor, glowBoost, 0.92);
  }

  // Translucent glass sky reflection shimmer (P0-1)
  if (u_passMode > 1.5 && u_passMode < 2.5) {
    vec3 viewDir = normalize(v_worldPos - u_camPos);
    float fresnel = pow(1.0 - abs(dot(nrm, viewDir)), 2.4);
    vec3 skyTint = mix(vec3(0.38, 0.72, 0.96), vec3(0.86, 0.94, 1.0), u_dayFactor);
    litColor += skyTint * fresnel * 0.28;
  }

  // Skip world fog on held-block viewmodel pass (u_passMode == 3)
  if (u_passMode < 2.5) {
    float fogStart = u_inWater > 0.5 ? 6.0 : 52.0;
    float fogEnd   = u_inWater > 0.5 ? 28.0 : 104.0;
    float fogAmt   = smoothstep(fogStart, fogEnd, v_dist);

    // Soft edge fog within 8 blocks of world boundary [1..111] (P0-3)
    float edgeDist = min(
      min(v_worldPos.x - 1.0, 111.0 - v_worldPos.x),
      min(v_worldPos.z - 1.0, 111.0 - v_worldPos.z)
    );
    float edgeFog = (1.0 - smoothstep(0.0, 8.0, edgeDist)) * 0.90;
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
  // Compact Euler rotation for tumbling break cubes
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
/* Procedural Geometry Builders (Thick Selection Bars, Face Quad, Cubes)      */
/* -------------------------------------------------------------------------- */

function pushBoxTriangles(out, x0, y0, z0, x1, y1, z1) {
  const faces = [
    // +Y
    [[x0, y1, z0], [x1, y1, z0], [x1, y1, z1], [x0, y1, z1]],
    // -Y
    [[x0, y0, z1], [x1, y0, z1], [x1, y0, z0], [x0, y0, z0]],
    // +X
    [[x1, y0, z0], [x1, y1, z0], [x1, y1, z1], [x1, y0, z1]],
    // -X
    [[x0, y0, z1], [x0, y1, z1], [x0, y1, z0], [x0, y0, z0]],
    // +Z
    [[x0, y0, z1], [x1, y0, z1], [x1, y1, z1], [x0, y1, z1]],
    // -Z
    [[x1, y0, z0], [x0, y0, z0], [x0, y1, z0], [x1, y1, z0]],
  ];
  for (const [a, b, c, d] of faces) {
    out.push(...a, ...b, ...c, ...a, ...c, ...d);
  }
}

/**
 * Builds a thick 3D quad-bar wireframe cage (12 solid edge bars, never 1px gl.LINES)
 * so the target block outline stays crisp on bright Tears Crystals & Marble (P1-6).
 */
function buildSelectionBarsMesh(thickness, expand = 0.005) {
  const out = [];
  const lo = -expand;
  const hi = 1.0 + expand;
  const t = thickness * 0.5;
  // 4 edges along X
  for (const y of [lo, hi]) {
    for (const z of [lo, hi]) {
      pushBoxTriangles(out, lo - t, y - t, z - t, hi + t, y + t, z + t);
    }
  }
  // 4 edges along Y
  for (const x of [lo, hi]) {
    for (const z of [lo, hi]) {
      pushBoxTriangles(out, x - t, lo - t, z - t, x + t, hi + t, z + t);
    }
  }
  // 4 edges along Z
  for (const x of [lo, hi]) {
    for (const y of [lo, hi]) {
      pushBoxTriangles(out, x - t, y - t, lo - t, x + t, y + t, hi + t);
    }
  }
  return new Float32Array(out);
}

/**
 * Builds 6 unit face quads (index 0..5 for +X,-X,+Y,-Y,+Z,-Z) slightly outset for target-face highlight.
 */
function buildHighlightFacesMesh() {
  const e = 0.004;
  const lo = -e;
  const hi = 1.0 + e;
  const quads = [
    // 0: +X
    [[hi, 0, 0], [hi, 1, 0], [hi, 1, 1], [hi, 0, 1]],
    // 1: -X
    [[lo, 0, 1], [lo, 1, 1], [lo, 1, 0], [lo, 0, 0]],
    // 2: +Y
    [[0, hi, 0], [1, hi, 0], [1, hi, 1], [0, hi, 1]],
    // 3: -Y
    [[0, lo, 1], [1, lo, 1], [1, lo, 0], [0, lo, 0]],
    // 4: +Z
    [[0, 0, hi], [1, 0, hi], [1, 1, hi], [0, 1, hi]],
    // 5: -Z
    [[1, 0, lo], [0, 0, lo], [0, 1, lo], [1, 1, lo]],
  ];
  const out = [];
  for (const [a, b, c, d] of quads) {
    out.push(...a, ...b, ...c, ...a, ...c, ...d);
  }
  return new Float32Array(out);
}

function buildParticleCubeMesh() {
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
    for (const pt of [a, b, c, a, c, d]) {
      out.push(pt[0], pt[1], pt[2], n[0], n[1], n[2]);
    }
  }
  return new Float32Array(out);
}

/**
 * Builds a stride-10 textured unit cube centered at origin for the held-block viewmodel (P1-5).
 */
function buildViewmodelCube(blockId) {
  const spec = BLOCK_FACE_TILES[blockId] || BLOCK_FACE_TILES[1];
  const s = 0.5;
  const out = [];
  const faces = [
    // +Y top
    { tile: spec.top, shade: 1.0, v: [[-s, s, -s, 0, 0], [s, s, -s, 1, 0], [s, s, s, 1, 1], [-s, s, s, 0, 1]] },
    // -Y bottom
    { tile: spec.bottom, shade: 0.62, v: [[-s, -s, s, 0, 0], [s, -s, s, 1, 0], [s, -s, -s, 1, 1], [-s, -s, -s, 0, 1]] },
    // +X side
    { tile: spec.side, shade: 0.86, v: [[s, s, -s, 0, 0], [s, s, s, 1, 0], [s, -s, s, 1, 1], [s, -s, -s, 0, 1]] },
    // -X side
    { tile: spec.side, shade: 0.78, v: [[-s, s, s, 0, 0], [-s, s, -s, 1, 0], [-s, -s, -s, 1, 1], [-s, -s, s, 0, 1]] },
    // +Z front
    { tile: spec.side, shade: 0.92, v: [[-s, s, s, 0, 0], [s, s, s, 1, 0], [s, -s, s, 1, 1], [-s, -s, s, 0, 1]] },
    // -Z back
    { tile: spec.side, shade: 0.74, v: [[s, s, -s, 0, 0], [-s, s, -s, 1, 0], [-s, -s, -s, 1, 1], [s, -s, -s, 0, 1]] },
  ];
  for (const f of faces) {
    const [a, b, c, d] = f.v;
    for (const pt of [a, b, c, a, c, d]) {
      out.push(pt[0], pt[1], pt[2], pt[3], pt[4], f.tile, f.shade, 1.0, spec.emissive, 0.25);
    }
  }
  return new Float32Array(out);
}

/* -------------------------------------------------------------------------- */
/* VoxelRenderer                                                              */
/* -------------------------------------------------------------------------- */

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
    this.totalSolidBlocks = 0;
    this.particles = [];
    this.viewmodelBlockId = -1;
    this.viewmodelBuf = null;

    // Build and upload padded 128×128 mipmapped procedural pixel-art atlas (P1-6)
    this.atlasPixels = buildAtlasPixels();
    this.atlasTex = gl.createTexture();
    gl.bindTexture(gl.TEXTURE_2D, this.atlasTex);
    gl.texImage2D(
      gl.TEXTURE_2D,
      0,
      gl.RGBA,
      ATLAS_SIZE,
      ATLAS_SIZE,
      0,
      gl.RGBA,
      gl.UNSIGNED_BYTE,
      this.atlasPixels
    );
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAX_LEVEL, 3);
    gl.generateMipmap(gl.TEXTURE_2D);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST_MIPMAP_LINEAR);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);

    // Sky shader program
    this.skyProg = linkProgram(gl, SKY_VS, SKY_FS);
    this.skyVao = gl.createVertexArray();
    this.skyLoc = {
      invViewProj: gl.getUniformLocation(this.skyProg, "u_invViewProj"),
      sunDir: gl.getUniformLocation(this.skyProg, "u_sunDir"),
      dayFactor: gl.getUniformLocation(this.skyProg, "u_dayFactor"),
      timeSec: gl.getUniformLocation(this.skyProg, "u_timeSec"),
      inWater: gl.getUniformLocation(this.skyProg, "u_inWater"),
    };

    // Voxel chunk shader program (stride-10 with a_blockLight)
    this.chunkProg = linkProgram(gl, CHUNK_VS, CHUNK_FS);
    this.chunkLoc = {
      viewProj: gl.getUniformLocation(this.chunkProg, "u_viewProj"),
      camPos: gl.getUniformLocation(this.chunkProg, "u_camPos"),
      atlas: gl.getUniformLocation(this.chunkProg, "u_atlas"),
      dayFactor: gl.getUniformLocation(this.chunkProg, "u_dayFactor"),
      sunDir: gl.getUniformLocation(this.chunkProg, "u_sunDir"),
      fogColor: gl.getUniformLocation(this.chunkProg, "u_fogColor"),
      inWater: gl.getUniformLocation(this.chunkProg, "u_inWater"),
      timeSec: gl.getUniformLocation(this.chunkProg, "u_timeSec"),
      passMode: gl.getUniformLocation(this.chunkProg, "u_passMode"),
      atlasParams: gl.getUniformLocation(this.chunkProg, "u_atlasParams"),
    };

    // High-contrast 3D selection bar + target face highlight program (P1-6)
    this.selProg = linkProgram(gl, SOLID_COLOR_VS, SOLID_COLOR_FS);
    this.selLoc = {
      mvp: gl.getUniformLocation(this.selProg, "u_mvp"),
      color: gl.getUniformLocation(this.selProg, "u_color"),
    };
    this.selOuter = this._createPosOnlyBuffer(buildSelectionBarsMesh(0.024, 0.005));
    this.selInner = this._createPosOnlyBuffer(buildSelectionBarsMesh(0.012, 0.0065));
    this.selFace = this._createPosOnlyBuffer(buildHighlightFacesMesh());

    // 3D break particle cube program (P1-5)
    this.partProg = linkProgram(gl, PARTICLE_VS, PARTICLE_FS);
    this.partLoc = {
      viewProj: gl.getUniformLocation(this.partProg, "u_viewProj"),
      offset: gl.getUniformLocation(this.partProg, "u_offset"),
      scale: gl.getUniformLocation(this.partProg, "u_scale"),
      rot: gl.getUniformLocation(this.partProg, "u_rot"),
      color: gl.getUniformLocation(this.partProg, "u_color"),
    };
    const partData = buildParticleCubeMesh();
    this.partVao = gl.createVertexArray();
    this.partVbo = gl.createBuffer();
    gl.bindVertexArray(this.partVao);
    gl.bindBuffer(gl.ARRAY_BUFFER, this.partVbo);
    gl.bufferData(gl.ARRAY_BUFFER, partData, gl.STATIC_DRAW);
    gl.enableVertexAttribArray(0);
    gl.vertexAttribPointer(0, 3, gl.FLOAT, false, 24, 0);
    gl.enableVertexAttribArray(1);
    gl.vertexAttribPointer(1, 3, gl.FLOAT, false, 24, 12);
    gl.bindVertexArray(null);
    this.partVertCount = partData.length / 6;

    this._ensureViewmodelMesh(1);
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
    this.viewmodelBuf = this._createMeshBuffer(buildViewmodelCube(id));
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

  _createMeshBuffer(floatArray) {
    const gl = this.gl;
    if (!floatArray || floatArray.length === 0) {
      return { vao: null, vbo: null, vertCount: 0 };
    }
    const f32 = floatArray instanceof Float32Array ? floatArray : new Float32Array(floatArray);
    const vao = gl.createVertexArray();
    const vbo = gl.createBuffer();
    gl.bindVertexArray(vao);
    gl.bindBuffer(gl.ARRAY_BUFFER, vbo);
    gl.bufferData(gl.ARRAY_BUFFER, f32, gl.STATIC_DRAW);

    // Stride-10: [x, y, z, u, v, tile, shade, ao, emissive, blockLight]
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

    gl.bindVertexArray(null);
    return { vao, vbo, vertCount: Math.floor(f32.length / FLOATS_PER_VERTEX) };
  }

  _freeEntry(entry) {
    const gl = this.gl;
    for (const buf of [entry.solid, entry.water, entry.glass]) {
      if (buf && buf.vao) gl.deleteVertexArray(buf.vao);
      if (buf && buf.vbo) gl.deleteBuffer(buf.vbo);
    }
  }

  uploadChunkMesh(mesh) {
    const prev = this.chunks.get(mesh.idx);
    if (prev) {
      this.totalQuads -= prev.quads;
      this.totalGlassQuads -= prev.glassQuads;
      this.totalSolidBlocks -= prev.solidBlocks;
      this._freeEntry(prev);
    }
    const solid = this._createMeshBuffer(mesh.solid);
    const water = this._createMeshBuffer(mesh.water);
    const glass = this._createMeshBuffer(mesh.glass);
    const glassQuads =
      typeof mesh.glass_quads === "number"
        ? mesh.glass_quads
        : typeof mesh.glassQuads === "number"
        ? mesh.glassQuads
        : Math.floor(glass.vertCount / 6);
    const quads =
      typeof mesh.quads === "number"
        ? mesh.quads
        : Math.floor((solid.vertCount + water.vertCount + glass.vertCount) / 6);
    const solidBlocks = typeof mesh.solidBlocks === "number" ? mesh.solidBlocks : 0;
    const entry = {
      idx: mesh.idx,
      cx: mesh.cx,
      cz: mesh.cz,
      solid,
      water,
      glass,
      quads,
      glassQuads,
      solidBlocks,
    };
    this.chunks.set(mesh.idx, entry);
    this.totalQuads += quads;
    this.totalGlassQuads += glassQuads;
    this.totalSolidBlocks += solidBlocks;
  }

  clearChunks() {
    for (const entry of this.chunks.values()) {
      this._freeEntry(entry);
    }
    this.chunks.clear();
    this.particles.length = 0;
    this.totalQuads = 0;
    this.totalGlassQuads = 0;
    this.totalSolidBlocks = 0;
  }

  /**
   * Spawn a 12-cube 3D particle burst in the broken block's palette color (P1-5).
   */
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

  render(state, timeSec, opts = {}) {
    const gl = this.gl;
    const aspect = this.resize();

    const cp = Math.cos(state.pitch);
    const fx = Math.sin(state.yaw) * cp;
    const fy = Math.sin(state.pitch);
    const fz = Math.cos(state.yaw) * cp;

    // Right vector for subtle grounded view bobbing sway
    const rx = -Math.cos(state.yaw);
    const rz = Math.sin(state.yaw);
    const bobX = opts.bobX || 0;
    const bobY = (opts.bobY || 0) + (opts.landingDip || 0);
    const fovDeg = opts.fovDeg || 72;

    const eye = [state.x + rx * bobX, state.eyeY + bobY, state.z + rz * bobX];
    const center = [eye[0] + fx, eye[1] + fy, eye[2] + fz];
    const proj = mat4Perspective((fovDeg * Math.PI) / 180, aspect, 0.08, 220.0);
    const view = mat4LookAt(eye, center, [0, 1, 0]);
    const viewProj = mat4Multiply(proj, view);
    const invViewProj = mat4Invert(viewProj);

    // Sky composition (P1-7):
    // At tod=0.75 (Astral Midnight), moonDir = -sunDir sits at ~39.8° elevation along +z,
    // framing the Moonstone Shrine directly from spawn.
    const tod = typeof state.tod === "number" ? state.tod : 0.25;
    const sunAngle = tod * Math.PI * 2.0;
    const sunY = Math.sin(sunAngle) * 0.64;
    const sunX = Math.cos(sunAngle) * 0.82;
    const sunZ = -0.76;
    const sunLen = Math.hypot(sunX, sunY, sunZ) || 1;
    const sunDir = [sunX / sunLen, sunY / sunLen, sunZ / sunLen];
    const dayFactor = Math.max(0, Math.min(1, (Math.sin(sunAngle) + 0.28) / 0.65));

    // Fog color matches horizon smoothly
    const fogR = 0.078 * (1 - dayFactor) + 0.74 * dayFactor;
    const fogG = 0.133 * (1 - dayFactor) + 0.87 * dayFactor;
    const fogB = 0.239 * (1 - dayFactor) + 0.98 * dayFactor;

    // P0-2: Drive underwater fog & sky tint strictly from eye_in_water (never feet inWater)
    const eyeInWater = Boolean(
      state.eye_in_water !== undefined ? state.eye_in_water : state.eyeInWater
    );
    const inWater = eyeInWater ? 1.0 : 0.0;

    gl.clearColor(fogR, fogG, fogB, 1.0);
    gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
    gl.disable(gl.CULL_FACE);

    let drawCalls = 0;

    // 1. Sky Dome Pass (Moon, Seven Silver Stars, Round Stars, Drifting Clouds)
    gl.disable(gl.DEPTH_TEST);
    gl.depthMask(false);
    gl.useProgram(this.skyProg);
    gl.uniformMatrix4fv(this.skyLoc.invViewProj, false, invViewProj);
    gl.uniform3fv(this.skyLoc.sunDir, sunDir);
    gl.uniform1f(this.skyLoc.dayFactor, dayFactor);
    gl.uniform1f(this.skyLoc.timeSec, timeSec);
    gl.uniform1f(this.skyLoc.inWater, inWater);
    gl.bindVertexArray(this.skyVao);
    gl.drawArrays(gl.TRIANGLES, 0, 3);
    drawCalls++;

    // 2. Solid Opaque Chunk Pass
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
    gl.uniform3fv(this.chunkLoc.sunDir, sunDir);
    gl.uniform3f(this.chunkLoc.fogColor, fogR, fogG, fogB);
    gl.uniform1f(this.chunkLoc.inWater, inWater);
    gl.uniform1f(this.chunkLoc.timeSec, timeSec);
    gl.uniform4f(
      this.chunkLoc.atlasParams,
      TILE_CELL / ATLAS_SIZE,
      TILE_PAD / ATLAS_SIZE,
      TILE_SIZE / ATLAS_SIZE,
      TILES_PER_ROW
    );
    gl.uniform1f(this.chunkLoc.passMode, 0.0);

    let renderedVerts = 0;
    const translucentChunks = [];
    for (const chunk of this.chunks.values()) {
      if (chunk.solid.vertCount > 0) {
        gl.bindVertexArray(chunk.solid.vao);
        gl.drawArrays(gl.TRIANGLES, 0, chunk.solid.vertCount);
        renderedVerts += chunk.solid.vertCount;
        drawCalls++;
      }
      if (chunk.water.vertCount > 0 || chunk.glass.vertCount > 0) {
        const dx = chunk.cx * 16 + 8 - eye[0];
        const dz = chunk.cz * 16 + 8 - eye[2];
        translucentChunks.push({ chunk, distSq: dx * dx + dz * dz });
      }
    }

    // 3. Back-to-Front Translucent Pass (Water + Starlight Glass, P0-1)
    if (translucentChunks.length > 0) {
      translucentChunks.sort((a, b) => b.distSq - a.distSq);
      gl.enable(gl.BLEND);
      gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
      gl.depthMask(false);
      gl.useProgram(this.chunkProg);
      for (const { chunk } of translucentChunks) {
        if (chunk.water.vertCount > 0) {
          gl.uniform1f(this.chunkLoc.passMode, 1.0);
          gl.bindVertexArray(chunk.water.vao);
          gl.drawArrays(gl.TRIANGLES, 0, chunk.water.vertCount);
          renderedVerts += chunk.water.vertCount;
          drawCalls++;
        }
        if (chunk.glass.vertCount > 0) {
          gl.uniform1f(this.chunkLoc.passMode, 2.0);
          gl.bindVertexArray(chunk.glass.vao);
          gl.drawArrays(gl.TRIANGLES, 0, chunk.glass.vertCount);
          renderedVerts += chunk.glass.vertCount;
          drawCalls++;
        }
      }
      gl.depthMask(true);
      gl.disable(gl.BLEND);
    }

    // 4. High-Contrast Thick 3D Selection Bars + Translucent Target-Face Highlight (P1-6)
    if (state.hit) {
      const model = mat4TRS(state.bx, state.by, state.bz, 0, 0, 0, 1, 1, 1);
      const selMvp = mat4Multiply(viewProj, model);
      gl.useProgram(this.selProg);
      gl.uniformMatrix4fv(this.selLoc.mvp, false, selMvp);

      // Dark obsidian-indigo outer casing so outline pops vividly on bright cyan Tears Crystals
      gl.uniform4f(this.selLoc.color, 0.04, 0.07, 0.14, 0.94);
      gl.enable(gl.BLEND);
      gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
      gl.bindVertexArray(this.selOuter.vao);
      gl.drawArrays(gl.TRIANGLES, 0, this.selOuter.vertCount);
      drawCalls++;

      // Crisp luminous inner edge core
      gl.uniform4f(this.selLoc.color, 0.96, 0.98, 1.0, 0.95);
      gl.bindVertexArray(this.selInner.vao);
      gl.drawArrays(gl.TRIANGLES, 0, this.selInner.vertCount);
      drawCalls++;

      // Subtle translucent face highlight on targeted face (nx, ny, nz)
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

    // 5. 3D Break Particle Burst Pass (P1-5)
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

    // 6. Held-Block 3D Viewmodel Cube (bottom-right viewport overlay, P1-5)
    const heldBlockId = opts.heldBlockId || 1;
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
      gl.uniform3f(this.chunkLoc.sunDir, 0.4, 0.8, 0.5);
      gl.uniform1f(this.chunkLoc.inWater, 0.0);
      gl.uniform1f(this.chunkLoc.passMode, 3.0);
      gl.bindVertexArray(this.viewmodelBuf.vao);
      gl.drawArrays(gl.TRIANGLES, 0, this.viewmodelBuf.vertCount);
      drawCalls++;
      gl.disable(gl.BLEND);
    }

    gl.depthMask(true);
    gl.bindVertexArray(null);

    return {
      drawCalls,
      loadedChunks: this.chunks.size,
      renderedQuads: Math.floor(renderedVerts / 6),
      renderedTris: Math.floor(renderedVerts / 3),
      glassQuads: this.totalGlassQuads,
      solidBlocks: this.totalSolidBlocks,
      activeParticles: this.particles.length,
    };
  }
}
