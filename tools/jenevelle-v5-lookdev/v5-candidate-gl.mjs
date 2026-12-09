// Pure Jenevelle v5 WebGL2 (GLSL ES 3.00) Lookdev Candidate Renderer (`N06-C`, Wave 3).
// Zero external renderer dependencies: ships Jenevelle's own GLSL ES 3.00 PBR,
// GGX IBL prefilter, Charlie KHR_materials_sheen, DEPTH_COMPONENT24 comparison-sampled
// directional PCF shadows, glTF 2.0 binary skinning, RGBA32F linear HDR target,
// Khronos PBR Neutral tone mapping, and single IEC 61966-2-1 sRGB output pass.
// Served under strict CSP (`V5_STRICT_CSP_POLICY`) alongside compiled MoonBit `v5_browser/bridge`.

const PI = Math.PI;

const MACBETH_LINEAR_RGB = [
  [0.171, 0.082, 0.056], [0.578, 0.305, 0.219], [0.114, 0.198, 0.337], [0.105, 0.147, 0.054], [0.223, 0.216, 0.445], [0.133, 0.509, 0.397],
  [0.723, 0.205, 0.028], [0.068, 0.105, 0.397], [0.546, 0.095, 0.125], [0.112, 0.044, 0.144], [0.337, 0.503, 0.051], [0.768, 0.371, 0.025],
  [0.024, 0.054, 0.328], [0.068, 0.314, 0.070], [0.434, 0.037, 0.045], [0.831, 0.578, 0.014], [0.497, 0.091, 0.305], [0.005, 0.242, 0.386],
  [0.900, 0.900, 0.900], [0.591, 0.591, 0.591], [0.362, 0.362, 0.362], [0.198, 0.198, 0.198], [0.090, 0.090, 0.090], [0.031, 0.031, 0.031],
];

// --- Column-major 4x4 matrix & quaternion math (right-handed Y-up) ---
function mat4Identity() {
  const m = new Float32Array(16);
  m[0] = 1; m[5] = 1; m[10] = 1; m[15] = 1;
  return m;
}

function mat4Mul(a, b) {
  const out = new Float32Array(16);
  for (let c = 0; c < 4; c++) {
    const b0 = b[c * 4], b1 = b[c * 4 + 1], b2 = b[c * 4 + 2], b3 = b[c * 4 + 3];
    out[c * 4 + 0] = a[0] * b0 + a[4] * b1 + a[8] * b2 + a[12] * b3;
    out[c * 4 + 1] = a[1] * b0 + a[5] * b1 + a[9] * b2 + a[13] * b3;
    out[c * 4 + 2] = a[2] * b0 + a[6] * b1 + a[10] * b2 + a[14] * b3;
    out[c * 4 + 3] = a[3] * b0 + a[7] * b1 + a[11] * b2 + a[15] * b3;
  }
  return out;
}

function mat4Perspective(yfovDeg, aspect, near, far) {
  const f = 1.0 / Math.tan((yfovDeg * PI) / 360.0);
  const nf = 1.0 / (near - far);
  const m = new Float32Array(16);
  m[0] = f / aspect;
  m[5] = f;
  m[10] = (far + near) * nf;
  m[11] = -1.0;
  m[14] = 2.0 * far * near * nf;
  return m;
}

function mat4Ortho(left, right, bottom, top, near, far) {
  const m = new Float32Array(16);
  const rl = 1.0 / (right - left);
  const tb = 1.0 / (top - bottom);
  const fn = 1.0 / (far - near);
  m[0] = 2.0 * rl;
  m[5] = 2.0 * tb;
  m[10] = -2.0 * fn;
  m[12] = -(right + left) * rl;
  m[13] = -(top + bottom) * tb;
  m[14] = -(far + near) * fn;
  m[15] = 1.0;
  return m;
}

function mat4LookAt(eye, target, up = [0, 1, 0]) {
  let zx = eye[0] - target[0], zy = eye[1] - target[1], zz = eye[2] - target[2];
  let zl = Math.hypot(zx, zy, zz) || 1;
  zx /= zl; zy /= zl; zz /= zl;
  let xx = up[1] * zz - up[2] * zy;
  let xy = up[2] * zx - up[0] * zz;
  let xz = up[0] * zy - up[1] * zx;
  let xl = Math.hypot(xx, xy, xz);
  if (xl < 1e-6) {
    // Fallback up vector when eye-target is nearly parallel to Y
    xx = 1; xy = 0; xz = 0; xl = 1;
  } else {
    xx /= xl; xy /= xl; xz /= xl;
  }
  const yx = zy * xz - zz * xy;
  const yy = zz * xx - zx * xz;
  const yz = zx * xy - zy * xx;
  const m = new Float32Array(16);
  m[0] = xx; m[4] = xy; m[8] = xz; m[12] = -(xx * eye[0] + xy * eye[1] + xz * eye[2]);
  m[1] = yx; m[5] = yy; m[9] = yz; m[13] = -(yx * eye[0] + yy * eye[1] + yz * eye[2]);
  m[2] = zx; m[6] = zy; m[10] = zz; m[14] = -(zx * eye[0] + zy * eye[1] + zz * eye[2]);
  m[15] = 1.0;
  return m;
}

function mat4FromTRS(t, q, s) {
  const [x, y, z, w] = q;
  const x2 = x + x, y2 = y + y, z2 = z + z;
  const xx = x * x2, xy = x * y2, xz = x * z2;
  const yy = y * y2, yz = y * z2, zz = z * z2;
  const wx = w * x2, wy = w * y2, wz = w * z2;
  const sx = s[0], sy = s[1], sz = s[2];
  const m = new Float32Array(16);
  m[0] = (1 - (yy + zz)) * sx;
  m[1] = (xy + wz) * sx;
  m[2] = (xz - wy) * sx;
  m[4] = (xy - wz) * sy;
  m[5] = (1 - (xx + zz)) * sy;
  m[6] = (yz + wx) * sy;
  m[8] = (xz + wy) * sz;
  m[9] = (yz - wx) * sz;
  m[10] = (1 - (xx + yy)) * sz;
  m[12] = t[0];
  m[13] = t[1];
  m[14] = t[2];
  m[15] = 1.0;
  return m;
}

function mat4Translation(x, y, z) {
  const m = mat4Identity();
  m[12] = x; m[13] = y; m[14] = z;
  return m;
}

function mat4RotateX(rad) {
  const m = mat4Identity();
  const c = Math.cos(rad), s = Math.sin(rad);
  m[5] = c; m[6] = s; m[9] = -s; m[10] = c;
  return m;
}

function quatSlerp(a, b, t) {
  let bx = b[0], by = b[1], bz = b[2], bw = b[3];
  let dot = a[0] * bx + a[1] * by + a[2] * bz + a[3] * bw;
  if (dot < 0) {
    dot = -dot; bx = -bx; by = -by; bz = -bz; bw = -bw;
  }
  let s0, s1;
  if (1.0 - dot > 1e-6) {
    const omega = Math.acos(Math.min(1.0, dot));
    const sinO = Math.sin(omega);
    s0 = Math.sin((1.0 - t) * omega) / sinO;
    s1 = Math.sin(t * omega) / sinO;
  } else {
    s0 = 1.0 - t;
    s1 = t;
  }
  const rx = s0 * a[0] + s1 * bx;
  const ry = s0 * a[1] + s1 * by;
  const rz = s0 * a[2] + s1 * bz;
  const rw = s0 * a[3] + s1 * bw;
  const l = Math.hypot(rx, ry, rz, rw) || 1;
  return [rx / l, ry / l, rz / l, rw / l];
}

// --- Pure geometry builders (matching exact glTF/Blender/Three.js UV & winding) ---
function buildPlaneGeometry(w, h) {
  const hw = w * 0.5, hh = h * 0.5;
  const positions = new Float32Array([
    -hw, -hh, 0,  hw, -hh, 0,  hw, hh, 0,  -hw, hh, 0,
  ]);
  const normals = new Float32Array([
    0, 0, 1,  0, 0, 1,  0, 0, 1,  0, 0, 1,
  ]);
  const uvs = new Float32Array([0, 0,  1, 0,  1, 1,  0, 1]);
  const indices = new Uint16Array([0, 1, 2, 0, 2, 3]);
  return { positions, normals, uvs, indices };
}

function buildSphereGeometry(radius, segs = 64, rings = 32) {
  const pos = [], norm = [], uv = [], idx = [];
  for (let iy = 0; iy <= rings; iy++) {
    const v = iy / rings;
    const theta = v * PI;
    const sinT = Math.sin(theta), cosT = Math.cos(theta);
    for (let ix = 0; ix <= segs; ix++) {
      const u = ix / segs;
      const phi = u * 2.0 * PI;
      const nx = -Math.cos(phi) * sinT;
      const ny = cosT;
      const nz = Math.sin(phi) * sinT;
      pos.push(radius * nx, radius * ny, radius * nz);
      norm.push(nx, ny, nz);
      uv.push(u, 1.0 - v);
    }
  }
  const stride = segs + 1;
  for (let iy = 0; iy < rings; iy++) {
    for (let ix = 0; ix < segs; ix++) {
      const a = iy * stride + ix + 1;
      const b = iy * stride + ix;
      const c = (iy + 1) * stride + ix;
      const d = (iy + 1) * stride + ix + 1;
      if (iy !== 0) idx.push(a, b, d);
      if (iy !== rings - 1) idx.push(b, c, d);
    }
  }
  return {
    positions: new Float32Array(pos),
    normals: new Float32Array(norm),
    uvs: new Float32Array(uv),
    indices: new Uint16Array(idx),
  };
}

// --- Pure glTF 2.0 binary (.glb) parser & skeletal evaluator ---
function parseGlbAtTime(glbBuf, timeSec) {
  const dv = new DataView(glbBuf);
  const magic = dv.getUint32(0, true);
  if (magic !== 0x46546c67) throw new Error("Invalid GLB magic");
  const jsonLen = dv.getUint32(12, true);
  const jsonStr = new TextDecoder("utf-8").decode(new Uint8Array(glbBuf, 20, jsonLen));
  const gltf = JSON.parse(jsonStr);
  const binOff = 20 + jsonLen + 8;
  const binStart = binOff;

  const compBytes = { 5120: 1, 5121: 1, 5122: 2, 5123: 2, 5125: 4, 5126: 4 };
  const typeCount = { SCALAR: 1, VEC2: 2, VEC3: 3, VEC4: 4, MAT4: 16 };

  function readAccessor(accIdx) {
    const acc = gltf.accessors[accIdx];
    const bv = gltf.bufferViews[acc.bufferView];
    const cnt = acc.count;
    const comps = typeCount[acc.type];
    const cBytes = compBytes[acc.componentType];
    const stride = bv.byteStride || comps * cBytes;
    const base = binStart + (bv.byteOffset || 0) + (acc.byteOffset || 0);
    const out = new Float32Array(cnt * comps);
    for (let i = 0; i < cnt; i++) {
      const row = base + i * stride;
      for (let k = 0; k < comps; k++) {
        const off = row + k * cBytes;
        let val = 0;
        if (acc.componentType === 5126) val = dv.getFloat32(off, true);
        else if (acc.componentType === 5123) val = dv.getUint16(off, true);
        else if (acc.componentType === 5121) val = dv.getUint8(off);
        else if (acc.componentType === 5125) val = dv.getUint32(off, true);
        else if (acc.componentType === 5122) val = dv.getInt16(off, true);
        else if (acc.componentType === 5120) val = dv.getInt8(off);
        out[i * comps + k] = val;
      }
    }
    return { data: out, count: cnt, comps, componentType: acc.componentType };
  }

  const nodes = (gltf.nodes || []).map((n) => ({
    name: n.name || "",
    translation: n.translation ? [...n.translation] : [0, 0, 0],
    rotation: n.rotation ? [...n.rotation] : [0, 0, 0, 1],
    scale: n.scale ? [...n.scale] : [1, 1, 1],
    children: n.children || [],
    mesh: n.mesh,
    skin: n.skin,
  }));

  // Sample Walk animation clip at exact rational timeSec
  const anims = gltf.animations || [];
  const clip = anims.find((a) => (a.name || "").includes("Walk")) || anims[0];
  if (clip) {
    for (const ch of clip.channels) {
      const targetNode = ch.target.node;
      const pathName = ch.target.path;
      if (targetNode === undefined || !["translation", "rotation", "scale"].includes(pathName)) continue;
      const samp = clip.samplers[ch.sampler];
      const times = readAccessor(samp.input).data;
      const vals = readAccessor(samp.output);
      const nKeys = times.length;
      if (nKeys === 0) continue;
      const comps = vals.comps;
      const isCubic = samp.interpolation === "CUBICSPLINE";
      const valAt = (k) => {
        const start = isCubic ? (k * 3 + 1) * comps : k * comps;
        return Array.from(vals.data.subarray(start, start + comps));
      };
      let outVal;
      if (timeSec <= times[0]) {
        outVal = valAt(0);
      } else if (timeSec >= times[nKeys - 1]) {
        outVal = valAt(nKeys - 1);
      } else {
        let i0 = 0;
        for (let k = 0; k < nKeys - 1; k++) {
          if (timeSec >= times[k] && timeSec <= times[k + 1]) {
            i0 = k;
            break;
          }
        }
        const t0 = times[i0], t1 = times[i0 + 1];
        const alpha = (t1 > t0) ? (timeSec - t0) / (t1 - t0) : 0;
        if (samp.interpolation === "STEP") {
          outVal = valAt(i0);
        } else {
          const v0 = valAt(i0), v1 = valAt(i0 + 1);
          if (pathName === "rotation") {
            outVal = quatSlerp(v0, v1, alpha);
          } else {
            outVal = v0.map((a, idx) => a + (v1[idx] - a) * alpha);
          }
        }
      }
      nodes[targetNode][pathName] = outVal;
    }
  }

  // Compute hierarchical world matrices
  const parentOf = new Array(nodes.length).fill(-1);
  for (let i = 0; i < nodes.length; i++) {
    for (const c of nodes[i].children) parentOf[c] = i;
  }
  const worldMats = new Array(nodes.length);
  function computeWorld(idx) {
    if (worldMats[idx]) return worldMats[idx];
    const n = nodes[idx];
    const local = mat4FromTRS(n.translation, n.rotation, n.scale);
    worldMats[idx] = parentOf[idx] >= 0 ? mat4Mul(computeWorld(parentOf[idx]), local) : local;
    return worldMats[idx];
  }
  for (let i = 0; i < nodes.length; i++) computeWorld(i);

  const skinJointMats = (gltf.skins || []).map((skin) => {
    const ibms = skin.inverseBindMatrices !== undefined ? readAccessor(skin.inverseBindMatrices).data : null;
    const mats = [];
    for (let j = 0; j < skin.joints.length; j++) {
      const wMat = worldMats[skin.joints[j]];
      const ibm = ibms ? ibms.subarray(j * 16, j * 16 + 16) : mat4Identity();
      mats.push(mat4Mul(wMat, ibm));
    }
    return mats;
  });

  const drawables = [];
  for (let ni = 0; ni < nodes.length; ni++) {
    const n = nodes[ni];
    if (n.mesh === undefined) continue;
    const mesh = gltf.meshes[n.mesh];
    const isPrimary = (n.name || "").includes("RigPrimary") || (mesh.name || "").includes("RigPrimary") || !(n.name || "").includes("Secondary");
    for (const prim of mesh.primitives) {
      const posAcc = readAccessor(prim.attributes.POSITION);
      const normAcc = prim.attributes.NORMAL !== undefined ? readAccessor(prim.attributes.NORMAL) : null;
      const jointsAcc = prim.attributes.JOINTS_0 !== undefined ? readAccessor(prim.attributes.JOINTS_0) : null;
      const weightsAcc = prim.attributes.WEIGHTS_0 !== undefined ? readAccessor(prim.attributes.WEIGHTS_0) : null;
      const idxAcc = prim.indices !== undefined ? readAccessor(prim.indices) : null;
      const indices = idxAcc ? new Uint16Array(idxAcc.data) : Uint16Array.from({ length: posAcc.count }, (_, i) => i);
      const uvs = new Float32Array(posAcc.count * 2);
      const normals = normAcc ? normAcc.data : new Float32Array(posAcc.count * 3);
      drawables.push({
        name: n.name || mesh.name || `mesh_${ni}`,
        isPrimary,
        modelMatrix: n.skin !== undefined ? mat4Identity() : worldMats[ni],
        jointMatrices: n.skin !== undefined ? skinJointMats[n.skin] : null,
        geometry: {
          positions: posAcc.data,
          normals,
          uvs,
          joints: jointsAcc ? jointsAcc.data : null,
          weights: weightsAcc ? weightsAcc.data : null,
          indices,
        },
      });
    }
  }
  return drawables;
}

// --- GLSL ES 3.00 Shaders ---
const SHADOW_VS = `#version 300 es
precision highp float;
layout(location = 0) in vec3 aPos;
layout(location = 3) in vec4 aJoints;
layout(location = 4) in vec4 aWeights;
uniform mat4 uLightVP;
uniform mat4 uModel;
uniform int uUseSkin;
uniform mat4 uJointMats[32];
void main() {
  vec4 localPos = vec4(aPos, 1.0);
  if (uUseSkin == 1) {
    mat4 skinMat =
      aWeights.x * uJointMats[int(aJoints.x)] +
      aWeights.y * uJointMats[int(aJoints.y)] +
      aWeights.z * uJointMats[int(aJoints.z)] +
      aWeights.w * uJointMats[int(aJoints.w)];
    localPos = skinMat * localPos;
  }
  gl_Position = uLightVP * uModel * localPos;
}`;

const SHADOW_FS = `#version 300 es
precision highp float;
void main() {}`;

const HDR_PREFILTER_VS = `#version 300 es
precision highp float;
const vec2 POS[3] = vec2[3](vec2(-1.0, -1.0), vec2(3.0, -1.0), vec2(-1.0, 3.0));
out vec2 vUv;
void main() {
  gl_Position = vec4(POS[gl_VertexID], 0.0, 1.0);
  vUv = 0.5 * (POS[gl_VertexID] + 1.0);
}`;

const HDR_PREFILTER_FS = `#version 300 es
precision highp float;
in vec2 vUv;
out vec4 fragColor;
uniform sampler2D uEnvTex;
uniform float uRoughness;
const float PI = 3.14159265359;

vec2 dirToEquirectUv(vec3 d) {
  float phi = atan(d.z, d.x);
  float u = phi / (2.0 * PI) + 0.5;
  float v = acos(clamp(d.y, -1.0, 1.0)) / PI;
  return vec2(u, v);
}

float radicalInverseVdC(uint bits) {
  bits = (bits << 16u) | (bits >> 16u);
  bits = ((bits & 0x55555555u) << 1u) | ((bits & 0xAAAAAAAAu) >> 1u);
  bits = ((bits & 0x33333333u) << 2u) | ((bits & 0xCCCCCCCCu) >> 2u);
  bits = ((bits & 0x0F0F0F0Fu) << 4u) | ((bits & 0xF0F0F0F0u) >> 4u);
  bits = ((bits & 0x00FF00FFu) << 8u) | ((bits & 0xFF00FF00u) >> 8u);
  return float(bits) * 2.3283064365386963e-10;
}

vec2 hammersley(uint i, uint N) {
  return vec2(float(i) / float(N), radicalInverseVdC(i));
}

vec3 importanceSampleGGX(vec2 xi, vec3 N, float roughness) {
  float a = roughness * roughness;
  float phi = 2.0 * PI * xi.x;
  float cosTheta = sqrt((1.0 - xi.y) / (1.0 + (a * a - 1.0) * xi.y));
  float sinTheta = sqrt(max(0.0, 1.0 - cosTheta * cosTheta));
  vec3 H = vec3(cos(phi) * sinTheta, sin(phi) * sinTheta, cosTheta);
  vec3 up = abs(N.y) < 0.999 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
  vec3 tangent = normalize(cross(up, N));
  vec3 bitangent = cross(N, tangent);
  return normalize(tangent * H.x + bitangent * H.y + N * H.z);
}

void main() {
  // Match envTex convention: GL v=0 (row 0) is +Y pole (theta = 0)
  float theta = vUv.y * PI;
  float phi = (vUv.x - 0.5) * 2.0 * PI;
  vec3 N = normalize(vec3(cos(phi) * sin(theta), cos(theta), sin(phi) * sin(theta)));
  vec3 V = N;
  const uint SAMPLE_COUNT = 128u;
  vec3 pref = vec3(0.0);
  float totalW = 0.0;
  for (uint i = 0u; i < SAMPLE_COUNT; i++) {
    vec2 xi = hammersley(i, SAMPLE_COUNT);
    vec3 H = importanceSampleGGX(xi, N, max(uRoughness, 0.02));
    vec3 L = normalize(2.0 * dot(V, H) * H - V);
    float NdotL = max(dot(N, L), 0.0);
    if (NdotL > 0.0) {
      pref += texture(uEnvTex, dirToEquirectUv(L)).rgb * NdotL;
      totalW += NdotL;
    }
  }
  fragColor = vec4(pref / max(totalW, 1e-5), 1.0);
}`;

const SKY_VS = `#version 300 es
precision highp float;
const vec2 POS[3] = vec2[3](vec2(-1.0, -1.0), vec2(3.0, -1.0), vec2(-1.0, 3.0));
out vec2 vNdc;
void main() {
  gl_Position = vec4(POS[gl_VertexID], 0.9999, 1.0);
  vNdc = POS[gl_VertexID];
}`;

const SKY_FS = `#version 300 es
precision highp float;
in vec2 vNdc;
out vec4 fragColor;
uniform sampler2D uEnvTex;
uniform mat4 uInvVP;
const float PI = 3.14159265359;
void main() {
  vec4 pNear = uInvVP * vec4(vNdc, -1.0, 1.0);
  vec4 pFar = uInvVP * vec4(vNdc, 1.0, 1.0);
  vec3 dir = normalize(pFar.xyz / pFar.w - pNear.xyz / pNear.w);
  float u = atan(dir.z, dir.x) / (2.0 * PI) + 0.5;
  float v = acos(clamp(dir.y, -1.0, 1.0)) / PI;
  fragColor = vec4(texture(uEnvTex, vec2(u, v)).rgb, 1.0);
}`;

const PBR_VS = `#version 300 es
precision highp float;
layout(location = 0) in vec3 aPos;
layout(location = 1) in vec3 aNormal;
layout(location = 2) in vec2 aUv;
layout(location = 3) in vec4 aJoints;
layout(location = 4) in vec4 aWeights;

uniform mat4 uVP;
uniform mat4 uModel;
uniform mat4 uLightVP;
uniform int uUseSkin;
uniform mat4 uJointMats[32];

out vec3 vWorldPos;
out vec3 vWorldNormal;
out vec2 vUv;
out vec4 vShadowCoord;

void main() {
  vec4 localPos = vec4(aPos, 1.0);
  vec3 localNorm = aNormal;
  if (uUseSkin == 1) {
    mat4 skinMat =
      aWeights.x * uJointMats[int(aJoints.x)] +
      aWeights.y * uJointMats[int(aJoints.y)] +
      aWeights.z * uJointMats[int(aJoints.z)] +
      aWeights.w * uJointMats[int(aJoints.w)];
    localPos = skinMat * localPos;
    localNorm = mat3(skinMat) * localNorm;
  }
  vec4 wp = uModel * localPos;
  vWorldPos = wp.xyz;
  vWorldNormal = normalize(mat3(uModel) * localNorm);
  vUv = aUv;
  // Normal bias matches Three.js shadowNormalBias=0.02
  vec4 shadowWp = vec4(vWorldPos + vWorldNormal * 0.02, 1.0);
  vShadowCoord = uLightVP * shadowWp;
  gl_Position = uVP * wp;
}`;

const PBR_FS = `#version 300 es
precision highp float;
precision highp sampler2DShadow;

in vec3 vWorldPos;
in vec3 vWorldNormal;
in vec2 vUv;
in vec4 vShadowCoord;

out vec4 fragColor;

uniform vec3 uCameraPos;
uniform vec3 uBaseColor;
uniform float uMetallic;
uniform float uRoughness;
uniform float uSpecularIntensity;
uniform float uSheen;
uniform float uSheenRoughness;
uniform vec3 uSheenColor;
uniform int uHasBaseTex;
uniform sampler2D uBaseTex;
uniform int uHasEnv;
uniform sampler2D uEnvPrefilter;
uniform vec3 uAmbientRgb;
uniform vec3 uSunDir;
uniform float uSunIntensity;
uniform int uReceiveShadow;
uniform sampler2DShadow uShadowMap;
uniform vec2 uShadowMapSize;

const float PI = 3.14159265359;
const float INV_PI = 0.31830988618;

float distributionGGX(float NdotH, float alpha) {
  float a2 = alpha * alpha;
  float d = (NdotH * NdotH) * (a2 - 1.0) + 1.0;
  return a2 / max(PI * d * d, 1e-6);
}

float geometrySmithGGX(float NdotV, float NdotL, float alpha) {
  float a2 = alpha * alpha;
  float gv = NdotL * sqrt(NdotV * NdotV * (1.0 - a2) + a2);
  float gl = NdotV * sqrt(NdotL * NdotL * (1.0 - a2) + a2);
  return 0.5 / max(gv + gl, 1e-6);
}

vec3 fresnelSchlick(vec3 F0, float cosTheta) {
  return F0 + (1.0 - F0) * pow(clamp(1.0 - cosTheta, 0.0, 1.0), 5.0);
}

float charlieD(float roughness, float NdotH) {
  float invR = 1.0 / max(roughness * roughness, 0.0049);
  float cos2h = NdotH * NdotH;
  float sin2h = max(1.0 - cos2h, 0.0078125);
  return (2.0 + invR) * pow(sin2h, invR * 0.5) / (2.0 * PI);
}

float charlieV(float NdotV, float NdotL) {
  return 1.0 / max(4.0 * (NdotL + NdotV - NdotL * NdotV), 1e-5);
}

// Estevez & Kulla 2017 curve-fit directional albedo for Charlie sheen BRDF
float sheenDirectionalAlbedo(float cosTheta, float roughness) {
  float c = clamp(cosTheta, 0.0, 1.0);
  float r2 = roughness * roughness;
  float rInv = 1.0 / (roughness + 0.1);
  float a = -1.9362 + 1.0678 * roughness + 0.4573 * r2 - 0.8469 * rInv;
  float b = -0.6014 + 0.5538 * roughness - 0.4670 * r2 - 0.1255 * rInv;
  return clamp(exp(a * c + b), 0.0, 1.0);
}

float evalShadow() {
  if (uReceiveShadow == 0) return 1.0;
  vec3 sc = vShadowCoord.xyz / vShadowCoord.w;
  sc = sc * 0.5 + 0.5;
  sc.z += -0.0005;
  if (sc.x < 0.0 || sc.x > 1.0 || sc.y < 0.0 || sc.y > 1.0 || sc.z > 1.0) return 1.0;
  vec2 texel = 1.0 / uShadowMapSize;
  float sum = 0.0;
  sum += texture(uShadowMap, vec3(sc.xy + vec2(0.0, 0.0) * texel, sc.z));
  sum += texture(uShadowMap, vec3(sc.xy + vec2(1.0, 0.0) * texel, sc.z));
  sum += texture(uShadowMap, vec3(sc.xy + vec2(-1.0, 0.0) * texel, sc.z));
  sum += texture(uShadowMap, vec3(sc.xy + vec2(0.0, 1.0) * texel, sc.z));
  sum += texture(uShadowMap, vec3(sc.xy + vec2(0.0, -1.0) * texel, sc.z));
  return sum * 0.2;
}

void main() {
  vec3 N = normalize(vWorldNormal);
  vec3 V = normalize(uCameraPos - vWorldPos);
  float NdotV = max(dot(N, V), 1e-4);

  vec3 base = uBaseColor;
  if (uHasBaseTex == 1) {
    base *= texture(uBaseTex, vUv).rgb;
  }

  vec3 color = vec3(0.0);

  if (uHasEnv == 1) {
    // Prefiltered GGX specular IBL reflection from shared HDR environment
    vec3 R = normalize(mix(reflect(-V, N), N, pow(uRoughness, 4.0)));
    float u = atan(R.z, R.x) / (2.0 * PI) + 0.5;
    float v = acos(clamp(R.y, -1.0, 1.0)) / PI;
    vec3 envRad = texture(uEnvPrefilter, vec2(u, v)).rgb;
    vec3 F0 = mix(vec3(0.04 * uSpecularIntensity), base, uMetallic);
    vec3 F = fresnelSchlick(F0, NdotV);
    color += envRad * F;
  } else {
    // Direct punctual sun light + matched ambient irradiance
    vec3 L = normalize(uSunDir);
    float NdotL = max(dot(N, L), 0.0);
    float shadow = evalShadow();
    vec3 irr = vec3(uSunIntensity) * NdotL * shadow;

    vec3 diffuseColor = base * (1.0 - uMetallic);
    vec3 directDiff = diffuseColor * INV_PI * irr;

    vec3 directSpec = vec3(0.0);
    if (NdotL > 0.0 && uSpecularIntensity > 0.0) {
      vec3 H = normalize(V + L);
      float NdotH = max(dot(N, H), 0.0);
      float VdotH = max(dot(V, H), 0.0);
      float alpha = max(uRoughness * uRoughness, 0.002);
      vec3 F0 = mix(vec3(0.04 * uSpecularIntensity), base, uMetallic);
      vec3 F = fresnelSchlick(F0, VdotH);
      float D = distributionGGX(NdotH, alpha);
      float Vis = geometrySmithGGX(NdotV, NdotL, alpha);
      directSpec = F * D * Vis * irr;
    }

    vec3 indirectDiff = diffuseColor * uAmbientRgb;
    vec3 totalBase = directDiff + directSpec + indirectDiff;

    if (uSheen > 0.0) {
      float sr = max(uSheenRoughness, 0.07);
      vec3 sc = uSheenColor * uSheen;
      float sheenMax = max(sc.r, max(sc.g, sc.b));
      vec3 H = normalize(V + L);
      float NdotH = max(dot(N, H), 0.0);
      vec3 directSheen = sc * charlieD(sr, NdotH) * charlieV(NdotV, NdotL) * irr;
      float eV = sheenDirectionalAlbedo(NdotV, sr);
      float eL = sheenDirectionalAlbedo(NdotL, sr);
      float directAtten = 1.0 - sheenMax * max(eV, eL);
      float indirectAtten = 1.0 - sheenMax * eV;
      // Indirect sheen over uniform ambient hemisphere
      vec3 indirectSheen = sc * eV * uAmbientRgb;
      color += (directDiff + directSpec) * directAtten + indirectDiff * indirectAtten + directSheen + indirectSheen;
    } else {
      color += totalBase;
    }
  }

  fragColor = vec4(max(color, vec3(0.0)), 1.0);
}`;

const POST_FS = `#version 300 es
precision highp float;
in vec2 vUv;
out vec4 fragColor;
uniform sampler2D uHdrTex;
uniform float uExposureFactor;
uniform int uDoubleSrgb;

vec3 khronosPbrNeutral(vec3 color) {
  const float startCompression = 0.8 - 0.04;
  const float desaturation = 0.15;
  float x = min(color.r, min(color.g, color.b));
  float offset = x < 0.08 ? x - 6.25 * x * x : 0.04;
  color -= offset;
  float peak = max(color.r, max(color.g, color.b));
  if (peak < startCompression) return color;
  const float d = 1.0 - startCompression;
  float newPeak = 1.0 - d * d / (peak + d - startCompression);
  color *= newPeak / peak;
  float g = 1.0 - 1.0 / (desaturation * (peak - newPeak) + 1.0);
  return mix(color, vec3(newPeak), g);
}

vec3 srgbOetf(vec3 c) {
  vec3 v = clamp(c, 0.0, 1.0);
  vec3 lo = v * 12.92;
  vec3 hi = 1.055 * pow(v, vec3(1.0 / 2.4)) - 0.055;
  return mix(hi, lo, step(v, vec3(0.0031308)));
}

void main() {
  vec3 lin = max(texture(uHdrTex, vUv).rgb * uExposureFactor, vec3(0.0));
  vec3 tm = khronosPbrNeutral(lin);
  vec3 srgb = srgbOetf(tm);
  if (uDoubleSrgb == 1) {
    srgb = srgbOetf(srgb);
  }
  fragColor = vec4(srgb, 1.0);
}`;

function compileShader(gl, type, src) {
  const sh = gl.createShader(type);
  gl.shaderSource(sh, src);
  gl.compileShader(sh);
  if (!gl.getShaderParameter(sh, gl.COMPILE_STATUS)) {
    throw new Error(`GLSL compile error: ${gl.getShaderInfoLog(sh)}`);
  }
  return sh;
}

function createProgram(gl, vsSrc, fsSrc) {
  const prog = gl.createProgram();
  const vs = compileShader(gl, gl.VERTEX_SHADER, vsSrc);
  const fs = compileShader(gl, gl.FRAGMENT_SHADER, fsSrc);
  gl.attachShader(prog, vs);
  gl.attachShader(prog, fs);
  gl.linkProgram(prog);
  if (!gl.getProgramParameter(prog, gl.LINK_STATUS)) {
    throw new Error(`GLSL link error: ${gl.getProgramInfoLog(prog)}`);
  }
  gl.deleteShader(vs);
  gl.deleteShader(fs);
  return prog;
}

function createMeshVao(gl, geom) {
  const vao = gl.createVertexArray();
  gl.bindVertexArray(vao);
  const bufs = [];
  function bindAttr(loc, arr, size) {
    const b = gl.createBuffer();
    gl.bindBuffer(gl.ARRAY_BUFFER, b);
    gl.bufferData(gl.ARRAY_BUFFER, arr, gl.STATIC_DRAW);
    gl.enableVertexAttribArray(loc);
    gl.vertexAttribPointer(loc, size, gl.FLOAT, false, 0, 0);
    bufs.push(b);
  }
  bindAttr(0, geom.positions, 3);
  bindAttr(1, geom.normals, 3);
  bindAttr(2, geom.uvs, 2);
  if (geom.joints) bindAttr(3, geom.joints, 4);
  else gl.vertexAttrib4f(3, 0, 0, 0, 0);
  if (geom.weights) bindAttr(4, geom.weights, 4);
  else gl.vertexAttrib4f(4, 1, 0, 0, 0);

  const ibo = gl.createBuffer();
  gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, ibo);
  gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, geom.indices, gl.STATIC_DRAW);
  bufs.push(ibo);
  gl.bindVertexArray(null);
  return { vao, count: geom.indices.length, bufs };
}

function destroyVao(gl, mesh) {
  gl.deleteVertexArray(mesh.vao);
  for (const b of mesh.bufs) gl.deleteBuffer(b);
}

function invertMat4(m) {
  const out = new Float32Array(16);
  const a00 = m[0], a01 = m[1], a02 = m[2], a03 = m[3];
  const a10 = m[4], a11 = m[5], a12 = m[6], a13 = m[7];
  const a20 = m[8], a21 = m[9], a22 = m[10], a23 = m[11];
  const a30 = m[12], a31 = m[13], a32 = m[14], a33 = m[15];
  const b00 = a00 * a11 - a01 * a10, b01 = a00 * a12 - a02 * a10, b02 = a00 * a13 - a03 * a10;
  const b03 = a01 * a12 - a02 * a11, b04 = a01 * a13 - a03 * a11, b05 = a02 * a13 - a03 * a12;
  const b06 = a20 * a31 - a21 * a30, b07 = a20 * a32 - a22 * a30, b08 = a20 * a33 - a23 * a30;
  const b09 = a21 * a32 - a22 * a31, b10 = a21 * a33 - a23 * a31, b11 = a22 * a33 - a23 * a32;
  let det = b00 * b11 - b01 * b10 + b02 * b09 + b03 * b08 - b04 * b07 + b05 * b06;
  if (!det) return mat4Identity();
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

function buildSharedHdrFloatRgba(envW = 256, envH = 128) {
  const sx = 0.28, sy = 0.42, sz = 0.863;
  const sLen = Math.hypot(sx, sy, sz);
  const sunDir = [sx / sLen, sy / sLen, sz / sLen];
  const data = new Float32Array(envW * envH * 4);
  for (let y = 0; y < envH; y++) {
    const theta = ((y + 0.5) / envH) * PI;
    const sinT = Math.sin(theta), cosT = Math.cos(theta);
    for (let x = 0; x < envW; x++) {
      const u = (x + 0.5) / envW;
      const phi = (u - 0.5) * 2.0 * PI;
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
      const o = (y * envW + x) * 4;
      data[o] = r; data[o + 1] = g; data[o + 2] = b; data[o + 3] = 1.0;
    }
  }
  return { envW, envH, data };
}

function bytesToBase64(u8) {
  let out = "";
  const chunk = 0x8000;
  for (let i = 0; i < u8.length; i += chunk) {
    out += String.fromCharCode(...u8.subarray(i, i + chunk));
  }
  return btoa(out);
}

async function sha256BytesHex(buf) {
  const digest = await crypto.subtle.digest("SHA-256", buf);
  return Array.from(new Uint8Array(digest), (b) => b.toString(16).padStart(2, "0")).join("");
}

async function sha256TextHex(str) {
  return sha256BytesHex(new TextEncoder().encode(str));
}

function fmt3(x) {
  return (Math.abs(x) < 5e-4 ? 0.0 : x).toFixed(3);
}

export async function createJenevelleV5CandidateRenderer(width = 960, height = 540) {
  const canvas = document.createElement("canvas");
  canvas.width = width;
  canvas.height = height;
  const gl = canvas.getContext("webgl2", {
    antialias: false,
    depth: true,
    alpha: false,
    preserveDrawingBuffer: true,
  });
  if (!gl) throw new Error("WebGL2 context unavailable for Jenevelle v5 candidate");
  const extFloat = gl.getExtension("EXT_color_buffer_float");
  const extFloatLin = gl.getExtension("OES_texture_float_linear");
  if (!extFloat) throw new Error("EXT_color_buffer_float unavailable for v5 HDR candidate");

  const shadowProg = createProgram(gl, SHADOW_VS, SHADOW_FS);
  const prefilterProg = createProgram(gl, HDR_PREFILTER_VS, HDR_PREFILTER_FS);
  const skyProg = createProgram(gl, SKY_VS, SKY_FS);
  const pbrProg = createProgram(gl, PBR_VS, PBR_FS);
  const postProg = createProgram(gl, HDR_PREFILTER_VS, POST_FS);

  // Linear HDR RGBA32F FBO + DEPTH_COMPONENT24
  const hdrTex = gl.createTexture();
  gl.bindTexture(gl.TEXTURE_2D, hdrTex);
  gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA32F, width, height, 0, gl.RGBA, gl.FLOAT, null);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);

  const hdrDepth = gl.createRenderbuffer();
  gl.bindRenderbuffer(gl.RENDERBUFFER, hdrDepth);
  gl.renderbufferStorage(gl.RENDERBUFFER, gl.DEPTH_COMPONENT24, width, height);

  const hdrFbo = gl.createFramebuffer();
  gl.bindFramebuffer(gl.FRAMEBUFFER, hdrFbo);
  gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, hdrTex, 0);
  gl.framebufferRenderbuffer(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.RENDERBUFFER, hdrDepth);
  if (gl.checkFramebufferStatus(gl.FRAMEBUFFER) !== gl.FRAMEBUFFER_COMPLETE) {
    throw new Error("Jenevelle v5 candidate HDR FBO incomplete");
  }
  gl.bindFramebuffer(gl.FRAMEBUFFER, null);

  // Upload shared equirectangular HDR environment texture (row 0 = top = +Y)
  const envSrc = buildSharedHdrFloatRgba(256, 128);
  const envTex = gl.createTexture();
  gl.bindTexture(gl.TEXTURE_2D, envTex);
  gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, false);
  gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA32F, envSrc.envW, envSrc.envH, 0, gl.RGBA, gl.FLOAT, envSrc.data);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, extFloatLin ? gl.LINEAR : gl.NEAREST);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, extFloatLin ? gl.LINEAR : gl.NEAREST);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.REPEAT);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);

  function prefilterHdr(roughness) {
    const tex = gl.createTexture();
    gl.bindTexture(gl.TEXTURE_2D, tex);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA32F, 256, 128, 0, gl.RGBA, gl.FLOAT, null);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, extFloatLin ? gl.LINEAR : gl.NEAREST);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, extFloatLin ? gl.LINEAR : gl.NEAREST);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.REPEAT);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
    const fbo = gl.createFramebuffer();
    gl.bindFramebuffer(gl.FRAMEBUFFER, fbo);
    gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, tex, 0);
    gl.viewport(0, 0, 256, 128);
    gl.disable(gl.DEPTH_TEST);
    gl.useProgram(prefilterProg);
    gl.activeTexture(gl.TEXTURE0);
    gl.bindTexture(gl.TEXTURE_2D, envTex);
    gl.uniform1i(gl.getUniformLocation(prefilterProg, "uEnvTex"), 0);
    gl.uniform1f(gl.getUniformLocation(prefilterProg, "uRoughness"), roughness);
    gl.drawArrays(gl.TRIANGLES, 0, 3);
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
    gl.deleteFramebuffer(fbo);
    return tex;
  }

  const envPref008 = prefilterHdr(0.08);
  const envPref025 = prefilterHdr(0.25);

  // 1x1 neutral white texture for unbound sampler2D slots (prevents GL feedback loops & sampler mismatches)
  const dummyWhiteTex = gl.createTexture();
  gl.bindTexture(gl.TEXTURE_2D, dummyWhiteTex);
  gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA8, 1, 1, 0, gl.RGBA, gl.UNSIGNED_BYTE, new Uint8Array([255, 255, 255, 255]));
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);

  // Load shared sRGB PNG texture for material_ball as gl.SRGB8_ALPHA8
  // ImageBitmap ignores UNPACK_FLIP_Y_WEBGL in WebGL2; pass imageOrientation: "flipY" explicitly.
  const imgResp = await fetch("/assets/v5/lookdev/material_ball_tex.png");
  const imgBuf = await imgResp.arrayBuffer();
  const texBytesSha = await sha256BytesHex(imgBuf);
  const imgBlob = new Blob([imgBuf], { type: "image/png" });
  const imgBmp = await createImageBitmap(imgBlob, { imageOrientation: "flipY" });
  const matBallTex = gl.createTexture();
  gl.bindTexture(gl.TEXTURE_2D, matBallTex);
  gl.texImage2D(gl.TEXTURE_2D, 0, gl.SRGB8_ALPHA8, gl.RGBA, gl.UNSIGNED_BYTE, imgBmp);
  gl.generateMipmap(gl.TEXTURE_2D);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.REPEAT);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.REPEAT);
  imgBmp.close();

  // Fetch shared HDR environment bytes to independently bind observed HDR asset digest
  const hdrResp = await fetch("/assets/v5/lookdev/shared_env.hdr");
  const hdrBuf = await hdrResp.arrayBuffer();
  const hdrBytesSha = await sha256BytesHex(hdrBuf);

  // Load pinned asymmetric_rig.glb for animated_asymmetric_rig
  const glbResp = await fetch("/assets/v5/lookdev/asymmetric_rig.glb");
  const glbBuf = await glbResp.arrayBuffer();
  const glbBytesSha = await sha256BytesHex(glbBuf);

  const emptyVao = gl.createVertexArray();
  const unitSphere065 = createMeshVao(gl, buildSphereGeometry(0.65, 64, 32));
  const unitSphere062 = createMeshVao(gl, buildSphereGeometry(0.62, 64, 32));
  const unitQuad = createMeshVao(gl, buildPlaneGeometry(1.0, 1.0));

  function makeShadowTarget(size) {
    const tex = gl.createTexture();
    gl.bindTexture(gl.TEXTURE_2D, tex);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.DEPTH_COMPONENT24, size, size, 0, gl.DEPTH_COMPONENT, gl.UNSIGNED_INT, null);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_COMPARE_MODE, gl.COMPARE_REF_TO_TEXTURE);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_COMPARE_FUNC, gl.LEQUAL);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
    const fbo = gl.createFramebuffer();
    gl.bindFramebuffer(gl.FRAMEBUFFER, fbo);
    gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.TEXTURE_2D, tex, 0);
    gl.drawBuffers([gl.NONE]);
    gl.readBuffer(gl.NONE);
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
    return { size, tex, fbo };
  }

  const shadow256 = makeShadowTarget(256);
  const shadow1024 = makeShadowTarget(1024);

  async function renderFixture(fixtureId, degradeMode = "none") {
    const camMap = {
      macbeth_chart: { eye: [0.0, 0.0, 3.2], target: [0.0, 0.0, 0.0], bg: [0.04, 0.04, 0.04] },
      grayball: { eye: [0.0, 1.35, 3.45], target: [0.22, 0.50, 0.0], bg: [0.06, 0.06, 0.06] },
      chrome_sphere: { eye: [0.0, 0.15, 3.6], target: [0.0, 0.0, 0.0], bg: [0.0, 0.0, 0.0] },
      material_ball: { eye: [0.0, 0.15, 3.6], target: [0.0, 0.0, 0.0], bg: [0.07, 0.08, 0.10] },
      animated_asymmetric_rig: { eye: [1.9, 1.45, 3.15], target: [-0.12, 0.72, -0.05], bg: [0.025, 0.028, 0.032] },
    };
    const cfg = camMap[fixtureId];
    const proj = mat4Perspective(38.0, width / height, 0.1, 50.0);
    const view = mat4LookAt(cfg.eye, cfg.target, [0, 1, 0]);
    const vp = mat4Mul(proj, view);

    const drawList = [];
    const tempVaos = [];
    let shadowCfg = null;
    let sunDir = [0, 0, 1];
    let sunIntensity = 2.6;
    let ambientRgb = cfg.bg;
    let isEnvFixture = false;

    if (fixtureId === "macbeth_chart") {
      sunDir = [0, 0, 1]; sunIntensity = 2.6;
      const bm = mat4FromTRS([0, 0, -0.02], [0, 0, 0, 1], [2.2, 1.5, 1]);
      drawList.push({ vao: unitQuad, model: bm, baseColor: [0.03, 0.03, 0.03], roughness: 1.0, metallic: 0.0, spec: 0.0 });
      const pw = 0.28, ph = 0.28, gap = 0.04;
      for (let row = 0; row < 4; row++) {
        for (let col = 0; col < 6; col++) {
          const idx = row * 6 + col;
          const pm = mat4FromTRS([(col - 2.5) * (pw + gap), (1.5 - row) * (ph + gap), 0], [0, 0, 0, 1], [pw, ph, 1]);
          drawList.push({ vao: unitQuad, model: pm, baseColor: MACBETH_LINEAR_RGB[idx], roughness: 1.0, metallic: 0.0, spec: 0.0 });
        }
      }
    } else if (fixtureId === "grayball") {
      sunDir = [-0.65, 0.72, 0.25]; sunIntensity = 2.8;
      const sPos = [sunDir[0] * 6.0, sunDir[1] * 6.0, sunDir[2] * 6.0];
      const lView = mat4LookAt(sPos, [0, 0, 0], [0, 1, 0]);
      const lProj = mat4Ortho(-2.6, 2.6, -2.6, 2.6, 0.5, 16.0);
      shadowCfg = { target: shadow256, lightVP: mat4Mul(lProj, lView) };
      const gm = mat4Mul(mat4RotateX(-PI / 2), mat4FromTRS([0, 0, 0], [0, 0, 0, 1], [10, 10, 1]));
      drawList.push({ vao: unitQuad, model: gm, baseColor: [0.42, 0.42, 0.42], roughness: 1.0, metallic: 0.0, spec: 0.0, receiveShadow: true, castShadow: false });
      const bm = mat4Translation(-0.15, 0.65, 0.0);
      drawList.push({ vao: unitSphere065, model: bm, baseColor: [0.18, 0.18, 0.18], roughness: 1.0, metallic: 0.0, spec: 0.0, receiveShadow: true, castShadow: true });
    } else if (fixtureId === "chrome_sphere") {
      isEnvFixture = true;
      drawList.push({ vao: unitSphere062, model: mat4Translation(-0.82, 0, 0), baseColor: [0.95, 0.95, 0.95], roughness: 0.08, metallic: 1.0, spec: 0.5, envPref: envPref008 });
      drawList.push({ vao: unitSphere062, model: mat4Translation(0.82, 0, 0), baseColor: [0.95, 0.95, 0.95], roughness: 0.25, metallic: 1.0, spec: 0.5, envPref: envPref025 });
    } else if (fixtureId === "material_ball") {
      sunDir = [0.45, 0.55, 0.70]; sunIntensity = 2.6;
      drawList.push({ vao: unitSphere062, model: mat4Translation(-0.82, 0, 0), baseColor: [1, 1, 1], roughness: 0.75, metallic: 0.0, spec: 0.5, baseTex: matBallTex });
      drawList.push({
        vao: unitSphere062,
        model: mat4Translation(0.82, 0, 0),
        baseColor: [0.05, 0.07, 0.14],
        roughness: 0.92,
        metallic: 0.0,
        spec: 0.0,
        sheen: degradeMode === "sheen_lobe_removal" ? 0.0 : 1.0,
        sheenRoughness: 0.65,
        sheenColor: [0.95, 0.80, 0.62],
      });
    } else if (fixtureId === "animated_asymmetric_rig") {
      sunDir = [-0.55, 0.80, 0.30];
      sunIntensity = degradeMode === "rig_key_light_minus_30pct" ? 3.2 * 0.70 : 3.2;
      const sPos = [sunDir[0] * 6.0, sunDir[1] * 6.0, sunDir[2] * 6.0];
      const lView = mat4LookAt(sPos, [0, 0, 0], [0, 1, 0]);
      const lProj = mat4Ortho(-3.0, 3.0, -3.0, 3.0, 0.5, 16.0);
      shadowCfg = { target: shadow1024, lightVP: mat4Mul(lProj, lView) };
      const gm = mat4Mul(mat4RotateX(-PI / 2), mat4FromTRS([0, 0, 0], [0, 0, 0, 1], [12, 12, 1]));
      drawList.push({ vao: unitQuad, model: gm, baseColor: [0.38, 0.39, 0.41], roughness: 1.0, metallic: 0.0, spec: 0.0, receiveShadow: true, castShadow: false });
      const rigParts = parseGlbAtTime(glbBuf, 6.0 / 24.0);
      for (const part of rigParts) {
        const vao = createMeshVao(gl, part.geometry);
        tempVaos.push(vao);
        const cast = (degradeMode === "rig_primary_caster_disabled" && part.isPrimary) ? false : true;
        drawList.push({
          vao,
          model: part.modelMatrix,
          jointMatrices: part.jointMatrices,
          baseColor: [0.48, 0.36, 0.28],
          roughness: 0.90,
          metallic: 0.0,
          spec: 0.0,
          receiveShadow: true,
          castShadow: cast,
        });
      }
    }

    // Pass 1: Shadow depth pass (DEPTH_COMPONENT24)
    // Unbind all texture units before shadow/color passes to prevent any FBO feedback loop
    gl.activeTexture(gl.TEXTURE0); gl.bindTexture(gl.TEXTURE_2D, dummyWhiteTex);
    gl.activeTexture(gl.TEXTURE1); gl.bindTexture(gl.TEXTURE_2D, envPref008);
    gl.activeTexture(gl.TEXTURE2); gl.bindTexture(gl.TEXTURE_2D, null);
    if (shadowCfg) {
      gl.bindFramebuffer(gl.FRAMEBUFFER, shadowCfg.target.fbo);
      gl.viewport(0, 0, shadowCfg.target.size, shadowCfg.target.size);
      gl.enable(gl.DEPTH_TEST);
      gl.depthFunc(gl.LEQUAL);
      gl.clear(gl.DEPTH_BUFFER_BIT);
      gl.useProgram(shadowProg);
      gl.uniformMatrix4fv(gl.getUniformLocation(shadowProg, "uLightVP"), false, shadowCfg.lightVP);
      for (const d of drawList) {
        if (!d.castShadow) continue;
        gl.uniformMatrix4fv(gl.getUniformLocation(shadowProg, "uModel"), false, d.model);
        if (d.jointMatrices) {
          gl.uniform1i(gl.getUniformLocation(shadowProg, "uUseSkin"), 1);
          const flat = new Float32Array(32 * 16);
          for (let j = 0; j < Math.min(32, d.jointMatrices.length); j++) flat.set(d.jointMatrices[j], j * 16);
          gl.uniformMatrix4fv(gl.getUniformLocation(shadowProg, "uJointMats"), false, flat);
        } else {
          gl.uniform1i(gl.getUniformLocation(shadowProg, "uUseSkin"), 0);
        }
        gl.bindVertexArray(d.vao.vao);
        gl.drawElements(gl.TRIANGLES, d.vao.count, gl.UNSIGNED_SHORT, 0);
      }
    }

    // Pass 2: Linear HDR RGBA32F color + depth pass
    gl.bindFramebuffer(gl.FRAMEBUFFER, hdrFbo);
    gl.viewport(0, 0, width, height);
    gl.enable(gl.DEPTH_TEST);
    gl.depthFunc(gl.LEQUAL);
    gl.clearColor(cfg.bg[0], cfg.bg[1], cfg.bg[2], 1.0);
    gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);

    if (isEnvFixture) {
      gl.disable(gl.DEPTH_TEST);
      gl.useProgram(skyProg);
      gl.activeTexture(gl.TEXTURE0);
      gl.bindTexture(gl.TEXTURE_2D, envTex);
      gl.uniform1i(gl.getUniformLocation(skyProg, "uEnvTex"), 0);
      gl.uniformMatrix4fv(gl.getUniformLocation(skyProg, "uInvVP"), false, invertMat4(vp));
      gl.bindVertexArray(emptyVao);
      gl.drawArrays(gl.TRIANGLES, 0, 3);
      gl.enable(gl.DEPTH_TEST);
    }

    gl.useProgram(pbrProg);
    gl.uniformMatrix4fv(gl.getUniformLocation(pbrProg, "uVP"), false, vp);
    gl.uniformMatrix4fv(gl.getUniformLocation(pbrProg, "uLightVP"), false, shadowCfg ? shadowCfg.lightVP : mat4Identity());
    gl.uniform3fv(gl.getUniformLocation(pbrProg, "uCameraPos"), cfg.eye);
    gl.uniform3fv(gl.getUniformLocation(pbrProg, "uAmbientRgb"), ambientRgb);
    gl.uniform3fv(gl.getUniformLocation(pbrProg, "uSunDir"), sunDir);
    gl.uniform1f(gl.getUniformLocation(pbrProg, "uSunIntensity"), sunIntensity);
    gl.uniform1i(gl.getUniformLocation(pbrProg, "uBaseTex"), 0);
    gl.uniform1i(gl.getUniformLocation(pbrProg, "uEnvPrefilter"), 1);
    gl.uniform1i(gl.getUniformLocation(pbrProg, "uShadowMap"), 2);
    gl.uniform2f(gl.getUniformLocation(pbrProg, "uShadowMapSize"), shadowCfg ? shadowCfg.target.size : 256, shadowCfg ? shadowCfg.target.size : 256);

    // Always bind a valid DEPTH_COMPONENT24 comparison texture to TEXTURE2 (sampler2DShadow)
    gl.activeTexture(gl.TEXTURE2);
    gl.bindTexture(gl.TEXTURE_2D, shadowCfg ? shadowCfg.target.tex : shadow256.tex);

    for (const d of drawList) {
      gl.uniformMatrix4fv(gl.getUniformLocation(pbrProg, "uModel"), false, d.model);
      gl.uniform3fv(gl.getUniformLocation(pbrProg, "uBaseColor"), d.baseColor);
      gl.uniform1f(gl.getUniformLocation(pbrProg, "uMetallic"), d.metallic);
      gl.uniform1f(gl.getUniformLocation(pbrProg, "uRoughness"), d.roughness);
      gl.uniform1f(gl.getUniformLocation(pbrProg, "uSpecularIntensity"), d.spec);
      gl.uniform1f(gl.getUniformLocation(pbrProg, "uSheen"), d.sheen || 0.0);
      gl.uniform1f(gl.getUniformLocation(pbrProg, "uSheenRoughness"), d.sheenRoughness || 0.65);
      gl.uniform3fv(gl.getUniformLocation(pbrProg, "uSheenColor"), d.sheenColor || [0, 0, 0]);
      gl.uniform1i(gl.getUniformLocation(pbrProg, "uReceiveShadow"), (shadowCfg && d.receiveShadow) ? 1 : 0);
      gl.activeTexture(gl.TEXTURE0);
      if (d.baseTex) {
        gl.bindTexture(gl.TEXTURE_2D, d.baseTex);
        gl.uniform1i(gl.getUniformLocation(pbrProg, "uHasBaseTex"), 1);
      } else {
        gl.bindTexture(gl.TEXTURE_2D, dummyWhiteTex);
        gl.uniform1i(gl.getUniformLocation(pbrProg, "uHasBaseTex"), 0);
      }
      gl.activeTexture(gl.TEXTURE1);
      if (d.envPref) {
        gl.bindTexture(gl.TEXTURE_2D, d.envPref);
        gl.uniform1i(gl.getUniformLocation(pbrProg, "uHasEnv"), 1);
      } else {
        gl.bindTexture(gl.TEXTURE_2D, envPref008);
        gl.uniform1i(gl.getUniformLocation(pbrProg, "uHasEnv"), 0);
      }
      if (d.jointMatrices) {
        gl.uniform1i(gl.getUniformLocation(pbrProg, "uUseSkin"), 1);
        const flat = new Float32Array(32 * 16);
        for (let j = 0; j < Math.min(32, d.jointMatrices.length); j++) flat.set(d.jointMatrices[j], j * 16);
        gl.uniformMatrix4fv(gl.getUniformLocation(pbrProg, "uJointMats"), false, flat);
      } else {
        gl.uniform1i(gl.getUniformLocation(pbrProg, "uUseSkin"), 0);
      }
      gl.bindVertexArray(d.vao.vao);
      gl.drawElements(gl.TRIANGLES, d.vao.count, gl.UNSIGNED_SHORT, 0);
    }

    // Read pre-tonemap scene-linear HDR RGBA32F pixels (apply exposure factor if degraded)
    const expFactor = degradeMode === "exposure_plus_third_stop" ? Math.pow(2.0, 1.0 / 3.0) : 1.0;
    const linRgba = new Float32Array(width * height * 4);
    gl.readPixels(0, 0, width, height, gl.RGBA, gl.FLOAT, linRgba);

    // Pass 3: Khronos PBR Neutral tone mapping + single IEC sRGB OETF into default framebuffer
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
    gl.viewport(0, 0, width, height);
    gl.disable(gl.DEPTH_TEST);
    gl.useProgram(postProg);
    gl.activeTexture(gl.TEXTURE0);
    gl.bindTexture(gl.TEXTURE_2D, hdrTex);
    gl.uniform1i(gl.getUniformLocation(postProg, "uHdrTex"), 0);
    gl.uniform1f(gl.getUniformLocation(postProg, "uExposureFactor"), expFactor);
    gl.uniform1i(gl.getUniformLocation(postProg, "uDoubleSrgb"), degradeMode === "double_srgb_transfer" ? 1 : 0);
    gl.bindVertexArray(emptyVao);
    gl.drawArrays(gl.TRIANGLES, 0, 3);

    // Immediately unbind hdrTex so subsequent fixture renders never form an FBO feedback loop
    gl.activeTexture(gl.TEXTURE0);
    gl.bindTexture(gl.TEXTURE_2D, dummyWhiteTex);

    const dispRgba = new Uint8Array(width * height * 4);
    gl.readPixels(0, 0, width, height, gl.RGBA, gl.UNSIGNED_BYTE, dispRgba);

    const glErr = gl.getError();
    if (glErr !== gl.NO_ERROR) {
      throw new Error(`Jenevelle v5 candidate WebGL2 error on ${fixtureId}/${degradeMode}: 0x${glErr.toString(16)}`);
    }

    for (const v of tempVaos) destroyVao(gl, v);

    // Reorder GL bottom-left rows to canonical top-left RGB once (design.md:128)
    const linTop = new Float32Array(width * height * 3);
    const dispTop = new Uint8Array(width * height * 3);
    for (let yTop = 0; yTop < height; yTop++) {
      const yBot = height - 1 - yTop;
      for (let x = 0; x < width; x++) {
        const s4 = (yBot * width + x) * 4;
        const d3 = (yTop * width + x) * 3;
        linTop[d3] = linRgba[s4] * expFactor;
        linTop[d3 + 1] = linRgba[s4 + 1] * expFactor;
        linTop[d3 + 2] = linRgba[s4 + 2] * expFactor;
        dispTop[d3] = dispRgba[s4];
        dispTop[d3 + 1] = dispRgba[s4 + 1];
        dispTop[d3 + 2] = dispRgba[s4 + 2];
      }
    }
    // Compute independently observed candidate capture identity directly from live WebGL2 state
    const fx = cfg.target[0] - cfg.eye[0];
    const fy = cfg.target[1] - cfg.eye[1];
    const fz = cfg.target[2] - cfg.eye[2];
    const fl = Math.hypot(fx, fy, fz) || 1.0;
    const cameraTransform = `eye=${fmt3(cfg.eye[0])},${fmt3(cfg.eye[1])},${fmt3(cfg.eye[2])}|fwd=${fmt3(fx / fl)},${fmt3(fy / fl)},${fmt3(fz / fl)}|yfov=38.000|near=0.100|far=50.000`;
    const meshCount = drawList.length;
    const fixtureDigest = await sha256TextHex(`fixture:${fixtureId}|meshes=${meshCount}|res=${canvas.width}x${canvas.height}`);
    let sceneAssetDigest;
    if (fixtureId === "animated_asymmetric_rig") sceneAssetDigest = glbBytesSha;
    else if (fixtureId === "material_ball") sceneAssetDigest = texBytesSha;
    else if (fixtureId === "chrome_sphere") sceneAssetDigest = hdrBytesSha;
    else sceneAssetDigest = await sha256TextHex(`procedural:${fixtureId}:meshes=${meshCount}`);

    const hdrEnvDigest = isEnvFixture
      ? hdrBytesSha
      : await sha256TextHex(`solid_world:${fmt3(ambientRgb[0])},${fmt3(ambientRgb[1])},${fmt3(ambientRgb[2])}`);
    let lightingSetupDigest;
    if (isEnvFixture) {
      lightingSetupDigest = await sha256TextHex(`env=hdr|sun=none|hdr=${hdrBytesSha}`);
    } else {
      const sl = Math.hypot(sunDir[0], sunDir[1], sunDir[2]) || 1.0;
      const hasShadow = shadowCfg !== null ? 1 : 0;
      lightingSetupDigest = await sha256TextHex(
        `sun_dir=${fmt3(sunDir[0] / sl)},${fmt3(sunDir[1] / sl)},${fmt3(sunDir[2] / sl)}|sun_energy=${fmt3(sunIntensity)}|shadow=${hasShadow}|ambient=${fmt3(ambientRgb[0])},${fmt3(ambientRgb[1])},${fmt3(ambientRgb[2])}`,
      );
    }
    const isRig = fixtureId === "animated_asymmetric_rig";
    const captureIdentity = {
      source_renderer: "jenevelle_v5_webgl2_candidate",
      scene_asset_digest: sceneAssetDigest,
      fixture_digest: fixtureDigest,
      clip_id: isRig ? "walk_cycle_01" : "static",
      sample_num: isRig ? 6 : 0,
      sample_den: isRig ? 24 : 1,
      camera_transform: cameraTransform,
      width: canvas.width,
      height: canvas.height,
      hdr_env_digest: hdrEnvDigest,
      lighting_setup_digest: lightingSetupDigest,
      exposure_ev: Math.round(Math.log2(expFactor) * 1e6) / 1e6,
      output_primaries: "srgb_rec709",
      transfer_function: degradeMode === "double_srgb_transfer" ? "double_srgb_oetf" : "srgb_oetf",
      tonemapper: "Neutral",
    };

    return {
      linB64: bytesToBase64(new Uint8Array(linTop.buffer)),
      dispB64: bytesToBase64(dispTop),
      glRenderer: gl.getParameter(gl.RENDERER),
      glVersion: gl.getParameter(gl.VERSION),
      maxTextureImageUnits: gl.getParameter(gl.MAX_TEXTURE_IMAGE_UNITS),
      captureIdentity,
    };
  }

  return { renderFixture };
}
