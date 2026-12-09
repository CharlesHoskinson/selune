// GPU-rendered 3D protocol flow primitives for JenevelleRuntime:
// - Smooth curved glowing energy conduits / tubes (quadratic Bezier & Catmull-Rom splines, Bishop frames)
// - HDR-blooming capsule data packets with tapered volumetric speed trails
// - Expanding lattice / consensus pulse rings
// - Drifting atmospheric depth motes
// Rendered directly into the MSAA RGBA16F linear HDR FBO for genuine optical bloom and 3D depth sorting.

import { hexToLinearRgb } from "./math.mjs";

function resolveLinearColor(c, fallback = [0.22, 0.72, 1.0]) {
  if (!c) return fallback;
  if (typeof c === "string" || typeof c === "number") return hexToLinearRgb(c);
  if (Array.isArray(c) || ArrayBuffer.isView(c)) {
    return [c[0] ?? fallback[0], c[1] ?? fallback[1], c[2] ?? fallback[2]];
  }
  return fallback;
}

function sampleSpline(points, t, out) {
  const n = points.length;
  const tc = Math.max(0, Math.min(1, t));
  if (n === 0) {
    out[0] = 0; out[1] = 0; out[2] = 0;
    return out;
  }
  if (n === 1) {
    out[0] = points[0][0]; out[1] = points[0][1]; out[2] = points[0][2];
    return out;
  }
  if (n === 2) {
    const a = points[0], b = points[1];
    out[0] = a[0] + (b[0] - a[0]) * tc;
    out[1] = a[1] + (b[1] - a[1]) * tc;
    out[2] = a[2] + (b[2] - a[2]) * tc;
    return out;
  }
  if (n === 3) {
    // Exact quadratic Bezier curve
    const u = 1 - tc;
    const w0 = u * u;
    const w1 = 2 * u * tc;
    const w2 = tc * tc;
    const p0 = points[0], p1 = points[1], p2 = points[2];
    out[0] = w0 * p0[0] + w1 * p1[0] + w2 * p2[0];
    out[1] = w0 * p0[1] + w1 * p1[1] + w2 * p2[1];
    out[2] = w0 * p0[2] + w1 * p1[2] + w2 * p2[2];
    return out;
  }
  // Smooth Catmull-Rom spline through all control points.
  const segCount = n - 1;
  const scaled = tc * segCount;
  const seg = Math.min(segCount - 1, Math.floor(scaled));
  const u = scaled - seg;
  const u2 = u * u;
  const u3 = u2 * u;

  const p0 = points[Math.max(0, seg - 1)];
  const p1 = points[seg];
  const p2 = points[Math.min(n - 1, seg + 1)];
  const p3 = points[Math.min(n - 1, seg + 2)];

  for (let k = 0; k < 3; k += 1) {
    const v0 = p0[k], v1 = p1[k], v2 = p2[k], v3 = p3[k];
    out[k] =
      0.5 *
      (2 * v1 +
        (-v0 + v2) * u +
        (2 * v0 - 5 * v1 + 4 * v2 - v3) * u2 +
        (-v0 + 3 * v1 - 3 * v2 + v3) * u3);
  }
  return out;
}

function buildTubeGeometry(samples, radii, uCoords, radialSegments) {
  const count = samples.length;
  const rSeg = Math.max(4, radialSegments | 0);
  const vertsPerRing = rSeg + 1;
  const verts = new Float32Array(count * vertsPerRing * 8); // pos(3), normal(3), uv(2)
  const indices = new Uint16Array((count - 1) * rSeg * 6);

  // Initial tangent & Bishop parallel-transport frame.
  let tx = samples[1][0] - samples[0][0];
  let ty = samples[1][1] - samples[0][1];
  let tz = samples[1][2] - samples[0][2];
  let tLen = Math.hypot(tx, ty, tz) || 1;
  tx /= tLen; ty /= tLen; tz /= tLen;

  let refX = 0, refY = 1, refZ = 0;
  if (Math.abs(ty) > 0.92) {
    refX = 1; refY = 0; refZ = 0;
  }
  let nx = refY * tz - refZ * ty;
  let ny = refZ * tx - refX * tz;
  let nz = refX * ty - refY * tx;
  let nLen = Math.hypot(nx, ny, nz) || 1;
  nx /= nLen; ny /= nLen; nz /= nLen;

  let bx = ty * nz - tz * ny;
  let by = tz * nx - tx * nz;
  let bz = tx * ny - ty * nx;

  let vOff = 0;
  for (let i = 0; i < count; i += 1) {
    const prev = samples[Math.max(0, i - 1)];
    const next = samples[Math.min(count - 1, i + 1)];
    let newTx = next[0] - prev[0];
    let newTy = next[1] - prev[1];
    let newTz = next[2] - prev[2];
    const ntLen = Math.hypot(newTx, newTy, newTz);
    if (ntLen > 1e-6) {
      newTx /= ntLen; newTy /= ntLen; newTz /= ntLen;
      // Parallel-transport N onto plane perpendicular to newT.
      const dotNT = nx * newTx + ny * newTy + nz * newTz;
      nx -= newTx * dotNT;
      ny -= newTy * dotNT;
      nz -= newTz * dotNT;
      const reLen = Math.hypot(nx, ny, nz);
      if (reLen > 1e-6) {
        nx /= reLen; ny /= reLen; nz /= reLen;
      }
      tx = newTx; ty = newTy; tz = newTz;
      bx = ty * nz - tz * ny;
      by = tz * nx - tx * nz;
      bz = tx * ny - ty * nx;
    }

    const p = samples[i];
    const r = radii[i];
    const u = uCoords[i];
    for (let s = 0; s <= rSeg; s += 1) {
      const frac = s / rSeg;
      const ang = frac * Math.PI * 2.0;
      const ca = Math.cos(ang);
      const sa = Math.sin(ang);
      const rnx = nx * ca + bx * sa;
      const rny = ny * ca + by * sa;
      const rnz = nz * ca + bz * sa;

      verts[vOff++] = p[0] + rnx * r;
      verts[vOff++] = p[1] + rny * r;
      verts[vOff++] = p[2] + rnz * r;
      verts[vOff++] = rnx;
      verts[vOff++] = rny;
      verts[vOff++] = rnz;
      verts[vOff++] = u;
      verts[vOff++] = frac;
    }
  }

  let iOff = 0;
  for (let i = 0; i < count - 1; i += 1) {
    const rowA = i * vertsPerRing;
    const rowB = (i + 1) * vertsPerRing;
    for (let s = 0; s < rSeg; s += 1) {
      indices[iOff++] = rowA + s;
      indices[iOff++] = rowB + s;
      indices[iOff++] = rowB + s + 1;
      indices[iOff++] = rowA + s;
      indices[iOff++] = rowB + s + 1;
      indices[iOff++] = rowA + s + 1;
    }
  }

  return { verts, indices, indexCount: iOff };
}

function buildRingGeometry(center, normal, innerR, outerR, segments) {
  const seg = Math.max(12, segments | 0);
  const nLen = Math.hypot(normal[0], normal[1], normal[2]) || 1;
  const nx = normal[0] / nLen, ny = normal[1] / nLen, nz = normal[2] / nLen;
  const refX = Math.abs(ny) < 0.92 ? 0 : 1;
  const refY = Math.abs(ny) < 0.92 ? 1 : 0;
  const refZ = 0;

  let tx = refY * nz - refZ * ny;
  let ty = refZ * nx - refX * tzOr(nz);
  let tz = refX * ny - refY * nx;
  const tLen = Math.hypot(tx, ty, tz) || 1;
  tx /= tLen; ty /= tLen; tz /= tLen;
  const bx = ny * tz - nz * ty;
  const by = nz * tx - nx * tz;
  const bz = nx * ty - ny * tx;

  const verts = new Float32Array((seg + 1) * 2 * 8);
  const indices = new Uint16Array(seg * 6);
  let vOff = 0;
  for (let s = 0; s <= seg; s += 1) {
    const u = s / seg;
    const ang = u * Math.PI * 2.0;
    const ca = Math.cos(ang);
    const sa = Math.sin(ang);
    const rx = tx * ca + bx * sa;
    const ry = ty * ca + by * sa;
    const rz = tz * ca + bz * sa;

    // Inner rim (v = 0)
    verts[vOff++] = center[0] + rx * innerR;
    verts[vOff++] = center[1] + ry * innerR;
    verts[vOff++] = center[2] + rz * innerR;
    verts[vOff++] = nx; verts[vOff++] = ny; verts[vOff++] = nz;
    verts[vOff++] = u; verts[vOff++] = 0.0;

    // Outer rim (v = 1)
    verts[vOff++] = center[0] + rx * outerR;
    verts[vOff++] = center[1] + ry * outerR;
    verts[vOff++] = center[2] + rz * outerR;
    verts[vOff++] = nx; verts[vOff++] = ny; verts[vOff++] = nz;
    verts[vOff++] = u; verts[vOff++] = 1.0;
  }

  let iOff = 0;
  for (let s = 0; s < seg; s += 1) {
    const a = s * 2;
    const b = a + 2;
    indices[iOff++] = a;
    indices[iOff++] = a + 1;
    indices[iOff++] = b + 1;
    indices[iOff++] = a;
    indices[iOff++] = b + 1;
    indices[iOff++] = b;
  }
  return { verts, indices, indexCount: iOff };
}

function tzOr(v) {
  return v;
}

const FLOW_MESH_VS = `#version 300 es
precision highp float;
layout(location = 0) in vec3 a_pos;
layout(location = 1) in vec3 a_normal;
layout(location = 2) in vec2 a_uv;

uniform mat4 u_viewProj;
out vec3 v_worldPos;
out vec3 v_normal;
out vec2 v_uv;

void main() {
  v_worldPos = a_pos;
  v_normal = a_normal;
  v_uv = a_uv;
  gl_Position = u_viewProj * vec4(a_pos, 1.0);
}
`;

const FLOW_MESH_FS = `#version 300 es
precision highp float;
uniform vec3 u_cameraPos;
uniform vec3 u_color;
uniform float u_emissive;
uniform float u_opacity;
uniform float u_time;
uniform float u_pulseSpeed;
uniform float u_pulseFreq;
uniform float u_maxRadiance;
uniform float u_clipPlaneY;
uniform float u_clipPlaneEnabled;
uniform int u_kind; // 0 = conduit, 1 = packet+trail, 2 = pulse ring

in vec3 v_worldPos;
in vec3 v_normal;
in vec2 v_uv;
out vec4 fragColor;

vec3 softShoulderClamp(vec3 c, float ceiling) {
  float peak = max(c.r, max(c.g, c.b));
  if (peak <= 1e-5) return vec3(0.0);
  float cap = max(ceiling, 0.25);
  float knee = cap * 0.55;
  if (peak <= knee) return c;
  float excess = peak - knee;
  float headroom = max(cap - knee, 0.05);
  float compressed = knee + headroom * (excess / (excess + headroom));
  return c * (compressed / peak);
}

void main() {
  if (u_clipPlaneEnabled > 0.5 && v_worldPos.y < u_clipPlaneY) {
    discard;
  }

  vec3 V = normalize(u_cameraPos - v_worldPos);
  vec3 N = normalize(v_normal);
  float ndotv = clamp(abs(dot(N, V)), 0.0, 1.0);

  if (u_kind == 0) {
    // Fiber-optic conduit: volumetric core + soft Fresnel edge, hue-preserving HDR shoulder, premultiplied alpha.
    float endFade = smoothstep(0.0, 0.06, v_uv.x) * smoothstep(1.0, 0.94, v_uv.x);
    float wave = 0.62 + 0.38 * sin(v_uv.x * u_pulseFreq - u_time * u_pulseSpeed);
    float core = pow(ndotv, 0.85);
    float rim = pow(1.0 - ndotv, 2.2);
    vec3 rawCol = u_color * u_emissive * (0.42 + 0.68 * core + 0.35 * rim) * wave;
    vec3 col = softShoulderClamp(rawCol, u_maxRadiance);
    float alpha = clamp(u_opacity * endFade * (0.28 + 0.72 * core), 0.0, 0.92);
    fragColor = vec4(col * alpha, alpha);
    return;
  }

  if (u_kind == 1) {
    // Capsule data packet + tapered speed trail with hue-preserving luminance cap.
    float trail = pow(clamp(v_uv.x, 0.0, 1.0), 2.2);
    float headBoost = smoothstep(0.70, 0.98, v_uv.x);
    float core = 0.42 + 0.58 * pow(ndotv, 0.72);
    vec3 hotCore = mix(u_color, vec3(1.0, 0.98, 0.94), headBoost * 0.24);
    vec3 rawCol = hotCore * u_emissive * (0.38 + 1.05 * headBoost) * core;
    vec3 col = softShoulderClamp(rawCol, u_maxRadiance);
    float alpha = clamp(u_opacity * trail * (0.35 + 0.65 * core), 0.0, 0.96);
    fragColor = vec4(col * alpha, alpha);
    return;
  }

  // Consensus / lattice pulse ring with feathered radial ribbon profile.
  float radialProfile = sin(clamp(v_uv.y, 0.0, 1.0) * 3.14159265);
  float shimmer = 0.86 + 0.14 * sin(v_uv.x * 25.13274 + u_time * 3.0);
  vec3 rawCol = u_color * u_emissive * radialProfile * shimmer;
  vec3 col = softShoulderClamp(rawCol, u_maxRadiance);
  float alpha = clamp(u_opacity * radialProfile, 0.0, 0.92);
  fragColor = vec4(col * alpha, alpha);
}
`;

const MOTES_VS = `#version 300 es
precision highp float;
layout(location = 0) in vec3 a_basePos;
layout(location = 1) in vec3 a_seed; // (phase, speed, sizeScale)

uniform mat4 u_viewProj;
uniform float u_time;
uniform float u_speed;
uniform float u_baseSize;
uniform float u_viewportH;
out float v_twinkle;
out vec3 v_worldPos;

void main() {
  float t = u_time * u_speed * a_seed.y + a_seed.x;
  vec3 offset = vec3(
    sin(t * 0.71 + a_seed.x) * 0.42,
    cos(t * 0.53 + a_seed.x * 1.7) * 0.28 + sin(t * 0.29) * 0.18,
    cos(t * 0.67 - a_seed.x * 0.8) * 0.42
  );
  vec3 wp = a_basePos + offset;
  v_worldPos = wp;
  vec4 clip = u_viewProj * vec4(wp, 1.0);
  gl_Position = clip;
  float dist = max(clip.w, 0.5);
  gl_PointSize = clamp((u_baseSize * a_seed.z * u_viewportH) / (dist * 45.0), 1.5, 24.0);
  v_twinkle = 0.55 + 0.45 * sin(t * 1.9 + a_seed.x * 3.1);
}
`;

const MOTES_FS = `#version 300 es
precision highp float;
uniform vec3 u_color;
uniform float u_emissive;
uniform float u_opacity;
uniform float u_maxRadiance;
uniform float u_clipPlaneY;
uniform float u_clipPlaneEnabled;
in float v_twinkle;
in vec3 v_worldPos;
out vec4 fragColor;

vec3 softShoulderClamp(vec3 c, float ceiling) {
  float peak = max(c.r, max(c.g, c.b));
  if (peak <= 1e-5) return vec3(0.0);
  float cap = max(ceiling, 0.25);
  float knee = cap * 0.55;
  if (peak <= knee) return c;
  float excess = peak - knee;
  float headroom = max(cap - knee, 0.05);
  float compressed = knee + headroom * (excess / (excess + headroom));
  return c * (compressed / peak);
}

void main() {
  if (u_clipPlaneEnabled > 0.5 && v_worldPos.y < u_clipPlaneY) {
    discard;
  }
  vec2 d = gl_PointCoord * 2.0 - 1.0;
  float r2 = dot(d, d);
  if (r2 > 1.0) discard;
  float falloff = exp(-r2 * 5.2) * (1.0 - r2);
  vec3 col = softShoulderClamp(u_color * u_emissive * v_twinkle, u_maxRadiance);
  float alpha = clamp(falloff * u_opacity * v_twinkle, 0.0, 0.90);
  fragColor = vec4(col * alpha, alpha);
}
`;

function compileFlowProgram(gl, vsSrc, fsSrc, label) {
  const vs = gl.createShader(gl.VERTEX_SHADER);
  gl.shaderSource(vs, vsSrc);
  gl.compileShader(vs);
  if (!gl.getShaderParameter(vs, gl.COMPILE_STATUS)) {
    throw new Error(`Flow VS (${label}): ${gl.getShaderInfoLog(vs)}`);
  }
  const fs = gl.createShader(gl.FRAGMENT_SHADER);
  gl.shaderSource(fs, fsSrc);
  gl.compileShader(fs);
  if (!gl.getShaderParameter(fs, gl.COMPILE_STATUS)) {
    throw new Error(`Flow FS (${label}): ${gl.getShaderInfoLog(fs)}`);
  }
  const prog = gl.createProgram();
  gl.attachShader(prog, vs);
  gl.attachShader(prog, fs);
  gl.linkProgram(prog);
  gl.deleteShader(vs);
  gl.deleteShader(fs);
  if (!gl.getProgramParameter(prog, gl.LINK_STATUS)) {
    throw new Error(`Flow link (${label}): ${gl.getProgramInfoLog(prog)}`);
  }
  return prog;
}

function mulberry32(seed) {
  let a = seed >>> 0;
  return function nextRand() {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

export class JenevelleFlowSystem {
  constructor(gl) {
    this.gl = gl;
    this.meshProg = compileFlowProgram(gl, FLOW_MESH_VS, FLOW_MESH_FS, "flow_mesh");
    this.motesProg = compileFlowProgram(gl, MOTES_VS, MOTES_FS, "flow_motes");

    this.meshLoc = {
      viewProj: gl.getUniformLocation(this.meshProg, "u_viewProj"),
      cameraPos: gl.getUniformLocation(this.meshProg, "u_cameraPos"),
      color: gl.getUniformLocation(this.meshProg, "u_color"),
      emissive: gl.getUniformLocation(this.meshProg, "u_emissive"),
      opacity: gl.getUniformLocation(this.meshProg, "u_opacity"),
      time: gl.getUniformLocation(this.meshProg, "u_time"),
      pulseSpeed: gl.getUniformLocation(this.meshProg, "u_pulseSpeed"),
      pulseFreq: gl.getUniformLocation(this.meshProg, "u_pulseFreq"),
      maxRadiance: gl.getUniformLocation(this.meshProg, "u_maxRadiance"),
      clipPlaneY: gl.getUniformLocation(this.meshProg, "u_clipPlaneY"),
      clipPlaneEnabled: gl.getUniformLocation(this.meshProg, "u_clipPlaneEnabled"),
      kind: gl.getUniformLocation(this.meshProg, "u_kind"),
    };
    this.motesLoc = {
      viewProj: gl.getUniformLocation(this.motesProg, "u_viewProj"),
      time: gl.getUniformLocation(this.motesProg, "u_time"),
      speed: gl.getUniformLocation(this.motesProg, "u_speed"),
      baseSize: gl.getUniformLocation(this.motesProg, "u_baseSize"),
      viewportH: gl.getUniformLocation(this.motesProg, "u_viewportH"),
      color: gl.getUniformLocation(this.motesProg, "u_color"),
      emissive: gl.getUniformLocation(this.motesProg, "u_emissive"),
      opacity: gl.getUniformLocation(this.motesProg, "u_opacity"),
      maxRadiance: gl.getUniformLocation(this.motesProg, "u_maxRadiance"),
      clipPlaneY: gl.getUniformLocation(this.motesProg, "u_clipPlaneY"),
      clipPlaneEnabled: gl.getUniformLocation(this.motesProg, "u_clipPlaneEnabled"),
    };

    // Reusable dynamic geometry VAO/VBO/EBO for conduits, packets, and rings.
    this.meshVao = gl.createVertexArray();
    this.meshVbo = gl.createBuffer();
    this.meshEbo = gl.createBuffer();
    gl.bindVertexArray(this.meshVao);
    gl.bindBuffer(gl.ARRAY_BUFFER, this.meshVbo);
    gl.enableVertexAttribArray(0);
    gl.vertexAttribPointer(0, 3, gl.FLOAT, false, 32, 0);
    gl.enableVertexAttribArray(1);
    gl.vertexAttribPointer(1, 3, gl.FLOAT, false, 32, 12);
    gl.enableVertexAttribArray(2);
    gl.vertexAttribPointer(2, 2, gl.FLOAT, false, 32, 24);
    gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, this.meshEbo);
    gl.bindVertexArray(null);

    // Cached atmospheric motes VAO/VBO.
    this.motesVao = gl.createVertexArray();
    this.motesVbo = gl.createBuffer();
    this._motesKey = "";
    this._motesCount = 0;
  }

  _ensureMotesBuffer(motesCfg) {
    const gl = this.gl;
    const count = Math.max(0, Math.min(2048, (motesCfg.count ?? 96) | 0));
    const bounds = motesCfg.bounds || { min: [-7, 0.25, -7], max: [7, 5.2, 7] };
    const min = bounds.min || [-7, 0.25, -7];
    const max = bounds.max || [7, 5.2, 7];
    const seed = motesCfg.seed ?? 1337;
    const key = `${count}:${seed}:${min.join(",")}:${max.join(",")}`;
    if (key === this._motesKey) return;
    this._motesKey = key;
    this._motesCount = count;
    if (count === 0) return;

    const rand = mulberry32(seed);
    const data = new Float32Array(count * 6);
    for (let i = 0; i < count; i += 1) {
      const o = i * 6;
      data[o] = min[0] + rand() * (max[0] - min[0]);
      data[o + 1] = min[1] + rand() * (max[1] - min[1]);
      data[o + 2] = min[2] + rand() * (max[2] - min[2]);
      data[o + 3] = rand() * Math.PI * 2.0; // phase
      data[o + 4] = 0.55 + rand() * 0.9;    // speed scale
      data[o + 5] = 0.6 + rand() * 1.1;     // size scale
    }

    gl.bindVertexArray(this.motesVao);
    gl.bindBuffer(gl.ARRAY_BUFFER, this.motesVbo);
    gl.bufferData(gl.ARRAY_BUFFER, data, gl.STATIC_DRAW);
    gl.enableVertexAttribArray(0);
    gl.vertexAttribPointer(0, 3, gl.FLOAT, false, 24, 0);
    gl.enableVertexAttribArray(1);
    gl.vertexAttribPointer(1, 3, gl.FLOAT, false, 24, 12);
    gl.bindVertexArray(null);
  }

  _drawDynamicMesh(
    geom,
    kind,
    color,
    emissive,
    opacity,
    time,
    pulseSpeed,
    pulseFreq,
    maxRadiance,
  ) {
    const gl = this.gl;
    gl.bindBuffer(gl.ARRAY_BUFFER, this.meshVbo);
    gl.bufferData(gl.ARRAY_BUFFER, geom.verts, gl.STREAM_DRAW);
    gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, this.meshEbo);
    gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, geom.indices, gl.STREAM_DRAW);
    gl.uniform3f(this.meshLoc.color, color[0], color[1], color[2]);
    gl.uniform1f(this.meshLoc.emissive, emissive);
    gl.uniform1f(this.meshLoc.opacity, opacity);
    gl.uniform1f(this.meshLoc.time, time);
    gl.uniform1f(this.meshLoc.pulseSpeed, pulseSpeed);
    gl.uniform1f(this.meshLoc.pulseFreq, pulseFreq);
    gl.uniform1f(this.meshLoc.maxRadiance, maxRadiance);
    gl.uniform1i(this.meshLoc.kind, kind);
    gl.drawElements(gl.TRIANGLES, geom.indexCount, gl.UNSIGNED_SHORT, 0);
  }

  render(flows, viewProj, cameraPos, viewportH, time = 0, renderOpts = null) {
    if (!flows) return { drawCalls: 0, triangles: 0 };
    const gl = this.gl;
    let drawCalls = 0;
    let triangles = 0;

    const conduits = Array.isArray(flows.conduits) ? flows.conduits : [];
    const packets = Array.isArray(flows.packets) ? flows.packets : [];
    const rings = Array.isArray(flows.rings) ? flows.rings : [];
    const motes = flows.motes || null;

    if (conduits.length === 0 && packets.length === 0 && rings.length === 0 && !motes) {
      return { drawCalls: 0, triangles: 0 };
    }

    const opts = renderOpts || {};
    const clipPlaneEnabled = opts.clipPlaneEnabled ? 1.0 : 0.0;
    const clipPlaneY = opts.clipPlaneY ?? -1e6;
    const defaultMaxRad = Math.min(2.2, Math.max(0.25, opts.maxRadiance ?? flows.maxRadiance ?? 2.2));

    const conduitMap = new Map();
    for (const c of conduits) {
      if (c && c.id !== undefined) conduitMap.set(c.id, c);
    }

    gl.enable(gl.DEPTH_TEST);
    gl.depthFunc(gl.LEQUAL);
    gl.depthMask(false);
    gl.disable(gl.CULL_FACE);
    gl.enable(gl.BLEND);
    // Premultiplied alpha prevents overlapping additive ribbons from blowing out to white.
    gl.blendFuncSeparate(gl.ONE, gl.ONE_MINUS_SRC_ALPHA, gl.ONE, gl.ONE_MINUS_SRC_ALPHA);

    if (conduits.length > 0 || packets.length > 0 || rings.length > 0) {
      gl.useProgram(this.meshProg);
      gl.uniformMatrix4fv(this.meshLoc.viewProj, false, viewProj);
      gl.uniform3f(this.meshLoc.cameraPos, cameraPos[0], cameraPos[1], cameraPos[2]);
      gl.uniform1f(this.meshLoc.clipPlaneY, clipPlaneY);
      gl.uniform1f(this.meshLoc.clipPlaneEnabled, clipPlaneEnabled);
      gl.bindVertexArray(this.meshVao);

      // 1. Curved glowing conduits
      for (let ci = 0; ci < conduits.length; ci += 1) {
        const c = conduits[ci];
        if (!c || !Array.isArray(c.points) || c.points.length < 2) continue;
        const segs = Math.max(8, Math.min(96, (c.segments ?? 36) | 0));
        const rSegs = Math.max(4, Math.min(16, (c.radialSegments ?? 8) | 0));
        const radius = c.radius ?? 0.026;
        const samples = new Array(segs + 1);
        const radii = new Float32Array(segs + 1);
        const uCoords = new Float32Array(segs + 1);
        for (let i = 0; i <= segs; i += 1) {
          const u = i / segs;
          samples[i] = sampleSpline(c.points, u, [0, 0, 0]);
          radii[i] = radius;
          uCoords[i] = u;
        }
        const geom = buildTubeGeometry(samples, radii, uCoords, rSegs);
        const col = resolveLinearColor(c.color, [0.18, 0.72, 1.0]);
        const itemCap = Math.min(2.2, Math.max(0.25, c.maxRadiance ?? defaultMaxRad));
        this._drawDynamicMesh(
          geom,
          0,
          col,
          c.emissiveIntensity ?? 1.35,
          c.opacity ?? 0.72,
          time,
          c.pulseSpeed ?? 4.2,
          c.pulseFreq ?? 18.0,
          itemCap,
        );
        drawCalls += 1;
        triangles += (geom.indexCount / 3) | 0;
      }

      // 2. Capsule data packets with tapered speed trails
      for (let pi = 0; pi < packets.length; pi += 1) {
        const p = packets[pi];
        if (!p) continue;
        const refConduit = p.conduitId !== undefined ? conduitMap.get(p.conduitId) : null;
        const pts = p.points || (refConduit && refConduit.points);
        if (!Array.isArray(pts) || pts.length < 2) continue;

        let tHead = p.progress;
        if (typeof tHead !== "number" || !Number.isFinite(tHead)) {
          const speed = p.speed ?? 0.35;
          const phase = p.phase ?? 0.0;
          tHead = ((time * speed + phase) % 1.0 + 1.0) % 1.0;
        }
        const trailLen = Math.max(0.03, Math.min(0.45, p.trailLength ?? 0.16));
        const headRadius = p.radius ?? 0.062;
        const segs = 14;
        const samples = new Array(segs + 1);
        const radii = new Float32Array(segs + 1);
        const uCoords = new Float32Array(segs + 1);

        for (let i = 0; i <= segs; i += 1) {
          const frac = i / segs; // 0 = tail tip, 1 = capsule nose
          const tSample = Math.max(0, Math.min(1, tHead - trailLen * (1.0 - frac)));
          samples[i] = sampleSpline(pts, tSample, [0, 0, 0]);
          const profile =
            frac < 0.82
              ? Math.pow(frac / 0.82, 0.85)
              : Math.sqrt(Math.max(0.02, 1.0 - Math.pow((frac - 0.82) / 0.18, 2.0)));
          radii[i] = headRadius * Math.max(0.08, profile);
          uCoords[i] = frac;
        }
        const geom = buildTubeGeometry(samples, radii, uCoords, 8);
        const col = resolveLinearColor(p.color, [0.42, 0.92, 1.0]);
        const itemCap = Math.min(2.2, Math.max(0.25, p.maxRadiance ?? defaultMaxRad));
        this._drawDynamicMesh(
          geom,
          1,
          col,
          p.emissiveIntensity ?? 2.1,
          p.opacity ?? 0.92,
          time,
          0.0,
          0.0,
          itemCap,
        );
        drawCalls += 1;
        triangles += (geom.indexCount / 3) | 0;
      }

      // 3. Expanding consensus / lattice pulse rings
      for (let ri = 0; ri < rings.length; ri += 1) {
        const r = rings[ri];
        if (!r) continue;
        const center = r.center || [0, 0.04, 0];
        const normal = r.normal || [0, 1, 0];
        let rad = r.radius ?? 1.5;
        let alphaScale = 1.0;
        if (r.period && r.period > 0) {
          const phase = r.phase ?? 0;
          const frac = (((time / r.period) + phase) % 1.0 + 1.0) % 1.0;
          const minR = r.minRadius ?? 0.35;
          const maxR = r.maxRadius ?? 4.2;
          rad = minR + frac * (maxR - minR);
          alphaScale = Math.sin(Math.min(1, frac * 4.0) * Math.PI * 0.5) * Math.pow(1.0 - frac, 1.35);
        }
        const thickness = Math.max(0.015, r.thickness ?? 0.09);
        const innerR = Math.max(0.01, rad - thickness * 0.5);
        const outerR = rad + thickness * 0.5;
        const geom = buildRingGeometry(center, normal, innerR, outerR, r.segments ?? 48);
        const col = resolveLinearColor(r.color, [0.32, 0.78, 1.0]);
        const itemCap = Math.min(2.2, Math.max(0.25, r.maxRadiance ?? defaultMaxRad));
        this._drawDynamicMesh(
          geom,
          2,
          col,
          r.emissiveIntensity ?? 1.65,
          (r.opacity ?? 0.80) * alphaScale,
          time,
          0.0,
          0.0,
          itemCap,
        );
        drawCalls += 1;
        triangles += (geom.indexCount / 3) | 0;
      }

      gl.bindVertexArray(null);
    }

    // 4. Drifting atmospheric depth motes
    if (motes && motes.enabled !== false) {
      this._ensureMotesBuffer(motes);
      if (this._motesCount > 0) {
        const col = resolveLinearColor(motes.color, [0.46, 0.74, 1.0]);
        const moteCap = Math.min(2.2, Math.max(0.25, motes.maxRadiance ?? defaultMaxRad));
        gl.useProgram(this.motesProg);
        gl.bindVertexArray(this.motesVao);
        gl.uniformMatrix4fv(this.motesLoc.viewProj, false, viewProj);
        gl.uniform1f(this.motesLoc.time, time);
        gl.uniform1f(this.motesLoc.speed, motes.speed ?? 0.55);
        gl.uniform1f(this.motesLoc.baseSize, motes.size ?? 1.25);
        gl.uniform1f(this.motesLoc.viewportH, viewportH);
        gl.uniform3f(this.motesLoc.color, col[0], col[1], col[2]);
        gl.uniform1f(this.motesLoc.emissive, motes.emissiveIntensity ?? 1.45);
        gl.uniform1f(this.motesLoc.opacity, motes.opacity ?? 0.52);
        gl.uniform1f(this.motesLoc.maxRadiance, moteCap);
        gl.uniform1f(this.motesLoc.clipPlaneY, clipPlaneY);
        gl.uniform1f(this.motesLoc.clipPlaneEnabled, clipPlaneEnabled);
        gl.drawArrays(gl.POINTS, 0, this._motesCount);
        gl.bindVertexArray(null);
        drawCalls += 1;
      }
    }

    gl.disable(gl.BLEND);
    gl.depthMask(true);
    return { drawCalls, triangles };
  }

  dispose() {
    const gl = this.gl;
    gl.deleteProgram(this.meshProg);
    gl.deleteProgram(this.motesProg);
    gl.deleteVertexArray(this.meshVao);
    gl.deleteBuffer(this.meshVbo);
    gl.deleteBuffer(this.meshEbo);
    gl.deleteVertexArray(this.motesVao);
    gl.deleteBuffer(this.motesVbo);
  }
}
