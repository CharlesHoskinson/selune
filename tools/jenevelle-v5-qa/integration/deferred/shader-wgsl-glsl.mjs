// Deferred v5 module (NEVER eagerly imported in initial closure): WGSL / GLSL ES 3.00 Shader Payloads
// & Real glTF 2.0 / GLB Binary Decoder + Hierarchical Joint Skinning + Animation Clip Evaluator (`V5-R2-H01`).
// ZERO procedural surrogate boxes: parses real fetched `asymmetric_rig.glb` bytes (60 triangles,
// 120 vertices, 2 skins / 5 joints, `Act_WalkCycle01` clip, PBR materials, `MainShotCam`).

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
in vec3 aColor;
in vec2 aMatParams;
uniform mat4 uViewProj;
out vec3 vNormalW;
out vec3 vColor;
out vec3 vPosW;
out vec2 vMatParams;
void main() {
  vPosW = aPos;
  vNormalW = normalize(aNormal);
  vColor = aColor;
  vMatParams = aMatParams;
  gl_Position = uViewProj * vec4(aPos, 1.0);
}
`;

export const V5_GLSL300_FRAGMENT_SOURCE = `#version 300 es
precision highp float;
in vec3 vNormalW;
in vec3 vColor;
in vec3 vPosW;
in vec2 vMatParams;
uniform vec3 uCamPos;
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
  vec3 V = normalize(uCamPos - vPosW);
  vec3 L = normalize(uLightDir);
  vec3 H = normalize(V + L);

  vec3 albedo = vColor;
  float metallic = clamp(vMatParams.x, 0.0, 1.0);
  float roughness = clamp(vMatParams.y, 0.04, 1.0);
  float ndotl = max(dot(N, L), 0.0);
  float ndoth = max(dot(N, H), 0.0);
  float alpha = max(roughness * roughness, 0.04);
  float specPow = mix(96.0, 8.0, alpha);
  vec3 f0 = mix(vec3(0.04), albedo, metallic);
  vec3 spec = f0 * pow(ndoth, specPow) * (0.45 + 0.55 * ndotl);
  vec3 diff = (1.0 - metallic) * albedo * (ndotl / 3.14159265) * 2.2;

  float hemi = 0.5 * N.y + 0.5;
  vec3 ibl = mix(uGroundRgb, uSkyRgb, hemi) * albedo * 0.85;
  vec3 hdr = (diff + spec) * uLightColor + ibl;
  vec3 ldr = acesToneMap(hdr * uExposure);
  oColor = vec4(linearToSrgb(ldr), 1.0);
}
`;

// Column-major 4x4 matrix math (glTF 2.0 / WebGL2 convention)
function mat4Identity() {
  const m = new Float32Array(16);
  m[0] = 1; m[5] = 1; m[10] = 1; m[15] = 1;
  return m;
}

function mat4Mul(a, b) {
  const out = new Float32Array(16);
  for (let col = 0; col < 4; col += 1) {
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

function mat4FromTRS(t, q, s) {
  const x = q[0], y = q[1], z = q[2], w = q[3];
  const x2 = x + x, y2 = y + y, z2 = z + z;
  const xx = x * x2, xy = x * y2, xz = x * z2;
  const yy = y * y2, yz = y * z2, zz = z * z2;
  const wx = w * x2, wy = w * y2, wz = w * z2;
  const sx = s[0], sy = s[1], sz = s[2];
  const out = new Float32Array(16);
  out[0] = (1 - (yy + zz)) * sx;
  out[1] = (xy + wz) * sx;
  out[2] = (xz - wy) * sx;
  out[3] = 0;
  out[4] = (xy - wz) * sy;
  out[5] = (1 - (xx + zz)) * sy;
  out[6] = (yz + wx) * sy;
  out[7] = 0;
  out[8] = (xz + wy) * sz;
  out[9] = (yz - wx) * sz;
  out[10] = (1 - (xx + yy)) * sz;
  out[11] = 0;
  out[12] = t[0];
  out[13] = t[1];
  out[14] = t[2];
  out[15] = 1;
  return out;
}

function mat4Invert(m) {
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

  const det = b00 * b11 - b01 * b10 + b02 * b09 + b03 * b08 - b04 * b07 + b05 * b06;
  if (Math.abs(det) < 1e-12) return mat4Identity();
  const invDet = 1.0 / det;
  const out = new Float32Array(16);
  out[0] = (a11 * b11 - a12 * b10 + a13 * b09) * invDet;
  out[1] = (a02 * b10 - a01 * b11 - a03 * b09) * invDet;
  out[2] = (a31 * b05 - a32 * b04 + a33 * b03) * invDet;
  out[3] = (a22 * b04 - a21 * b05 - a23 * b03) * invDet;
  out[4] = (a12 * b08 - a10 * b11 - a13 * b07) * invDet;
  out[5] = (a00 * b11 - a02 * b08 + a03 * b07) * invDet;
  out[6] = (a32 * b02 - a30 * b05 - a33 * b01) * invDet;
  out[7] = (a20 * b05 - a22 * b02 + a23 * b01) * invDet;
  out[8] = (a10 * b10 - a11 * b08 + a13 * b06) * invDet;
  out[9] = (a01 * b08 - a00 * b10 - a03 * b06) * invDet;
  out[10] = (a30 * b04 - a31 * b02 + a33 * b00) * invDet;
  out[11] = (a21 * b02 - a20 * b04 - a23 * b00) * invDet;
  out[12] = (a11 * b07 - a10 * b09 - a12 * b06) * invDet;
  out[13] = (a00 * b09 - a01 * b07 + a02 * b06) * invDet;
  out[14] = (a31 * b01 - a30 * b03 - a32 * b00) * invDet;
  out[15] = (a20 * b03 - a21 * b01 + a22 * b00) * invDet;
  return out;
}

function mat4Perspective(yfov, aspect, znear, zfar) {
  const f = 1.0 / Math.tan(yfov * 0.5);
  const nf = 1.0 / (znear - zfar);
  const out = new Float32Array(16);
  out[0] = f / aspect;
  out[5] = f;
  out[10] = (zfar + znear) * nf;
  out[11] = -1;
  out[14] = 2 * zfar * znear * nf;
  return out;
}

function quatSlerp(a, b, t) {
  let ax = a[0], ay = a[1], az = a[2], aw = a[3];
  let bx = b[0], by = b[1], bz = b[2], bw = b[3];
  let dot = ax * bx + ay * by + az * bz + aw * bw;
  if (dot < 0) {
    dot = -dot;
    bx = -bx; by = -by; bz = -bz; bw = -bw;
  }
  let s0, s1;
  if (1.0 - dot > 1e-5) {
    const omega = Math.acos(Math.min(1.0, Math.max(-1.0, dot)));
    const sinOmega = Math.sin(omega);
    s0 = Math.sin((1.0 - t) * omega) / sinOmega;
    s1 = Math.sin(t * omega) / sinOmega;
  } else {
    s0 = 1.0 - t;
    s1 = t;
  }
  const rx = s0 * ax + s1 * bx;
  const ry = s0 * ay + s1 * by;
  const rz = s0 * az + s1 * bz;
  const rw = s0 * aw + s1 * bw;
  const len = Math.hypot(rx, ry, rz, rw) || 1.0;
  return [rx / len, ry / len, rz / len, rw / len];
}

function numComponentsForType(typeStr) {
  if (typeStr === "SCALAR") return 1;
  if (typeStr === "VEC2") return 2;
  if (typeStr === "VEC3") return 3;
  if (typeStr === "VEC4") return 4;
  if (typeStr === "MAT4") return 16;
  throw new Error(`unsupported_accessor_type:${typeStr}`);
}

function bytesPerComponent(compType) {
  if (compType === 5120 || compType === 5121) return 1;
  if (compType === 5122 || compType === 5123) return 2;
  if (compType === 5125 || compType === 5126) return 4;
  throw new Error(`unsupported_component_type:${compType}`);
}

function readAccessorTyped(dv, binOffset, gltf, accIdx) {
  const acc = gltf.accessors[accIdx];
  const bv = gltf.bufferViews[acc.bufferView];
  const numComp = numComponentsForType(acc.type);
  const bpc = bytesPerComponent(acc.componentType);
  const elemSize = numComp * bpc;
  const stride = bv.byteStride || elemSize;
  const base = binOffset + (bv.byteOffset || 0) + (acc.byteOffset || 0);
  const total = acc.count * numComp;

  if (acc.componentType === 5126) {
    const out = new Float32Array(total);
    for (let i = 0; i < acc.count; i += 1) {
      const p = base + i * stride;
      for (let c = 0; c < numComp; c += 1) {
        out[i * numComp + c] = dv.getFloat32(p + c * 4, true);
      }
    }
    return out;
  }
  if (acc.componentType === 5121) {
    const out = new Uint16Array(total);
    for (let i = 0; i < acc.count; i += 1) {
      const p = base + i * stride;
      for (let c = 0; c < numComp; c += 1) {
        out[i * numComp + c] = dv.getUint8(p + c);
      }
    }
    return out;
  }
  if (acc.componentType === 5123) {
    const out = new Uint16Array(total);
    for (let i = 0; i < acc.count; i += 1) {
      const p = base + i * stride;
      for (let c = 0; c < numComp; c += 1) {
        out[i * numComp + c] = dv.getUint16(p + c * 2, true);
      }
    }
    return out;
  }
  if (acc.componentType === 5125) {
    const out = new Uint32Array(total);
    for (let i = 0; i < acc.count; i += 1) {
      const p = base + i * stride;
      for (let c = 0; c < numComp; c += 1) {
        out[i * numComp + c] = dv.getUint32(p + c * 4, true);
      }
    }
    return out;
  }
  throw new Error(`unsupported_accessor_component:${acc.componentType}`);
}

export function parseAndPrepareSkinnedGlb(arrayBuf) {
  const dv = new DataView(arrayBuf);
  if (arrayBuf.byteLength < 20 || dv.getUint32(0, true) !== 0x46546c67) {
    throw new Error("invalid_glb_magic");
  }
  let offset = 12;
  let jsonText = null;
  let binOffset = -1;
  while (offset + 8 <= arrayBuf.byteLength) {
    const chunkLen = dv.getUint32(offset, true);
    const chunkType = dv.getUint32(offset + 4, true);
    offset += 8;
    if (chunkType === 0x4e4f534a) {
      jsonText = new TextDecoder().decode(new Uint8Array(arrayBuf, offset, chunkLen));
    } else if (chunkType === 0x004e4942) {
      binOffset = offset;
    }
    offset += chunkLen;
  }
  if (!jsonText || binOffset < 0) {
    throw new Error("glb_missing_json_or_bin_chunk");
  }
  const gltf = JSON.parse(jsonText);
  const rawNodes = gltf.nodes || [];
  const parentOf = new Int32Array(rawNodes.length).fill(-1);
  for (let i = 0; i < rawNodes.length; i += 1) {
    const children = rawNodes[i].children || [];
    for (const ch of children) parentOf[ch] = i;
  }

  const nodes = rawNodes.map((n, idx) => ({
    index: idx,
    name: n.name || `node_${idx}`,
    translation: n.translation ? [n.translation[0], n.translation[1], n.translation[2]] : [0, 0, 0],
    rotation: n.rotation ? [n.rotation[0], n.rotation[1], n.rotation[2], n.rotation[3]] : [0, 0, 0, 1],
    scale: n.scale ? [n.scale[0], n.scale[1], n.scale[2]] : [1, 1, 1],
    children: n.children || [],
    mesh: n.mesh !== undefined ? n.mesh : -1,
    skin: n.skin !== undefined ? n.skin : -1,
    camera: n.camera !== undefined ? n.camera : -1,
  }));

  const materials = (gltf.materials || []).map((m) => {
    const pbr = m.pbrMetallicRoughness || {};
    const bcf = pbr.baseColorFactor || [0.8, 0.8, 0.8, 1.0];
    return {
      name: m.name || "default",
      baseColor: [bcf[0], bcf[1], bcf[2]],
      metallic: typeof pbr.metallicFactor === "number" ? pbr.metallicFactor : 0.0,
      roughness: typeof pbr.roughnessFactor === "number" ? pbr.roughnessFactor : 0.5,
    };
  });

  const skins = (gltf.skins || []).map((sk) => {
    const rawIbms = sk.inverseBindMatrices !== undefined
      ? readAccessorTyped(dv, binOffset, gltf, sk.inverseBindMatrices)
      : null;
    const ibms = sk.joints.map((_, jIdx) => {
      if (!rawIbms) return mat4Identity();
      return rawIbms.slice(jIdx * 16, jIdx * 16 + 16);
    });
    return {
      name: sk.name || "skin",
      joints: sk.joints.slice(),
      ibms,
    };
  });

  const meshNodes = [];
  let totalVertices = 0;
  let totalTriangles = 0;

  for (const node of nodes) {
    if (node.mesh < 0) continue;
    const mesh = gltf.meshes[node.mesh];
    for (const prim of mesh.primitives || []) {
      if (!prim.attributes || prim.attributes.POSITION === undefined) continue;
      const positions = readAccessorTyped(dv, binOffset, gltf, prim.attributes.POSITION);
      const normals = prim.attributes.NORMAL !== undefined
        ? readAccessorTyped(dv, binOffset, gltf, prim.attributes.NORMAL)
        : null;
      const joints = prim.attributes.JOINTS_0 !== undefined
        ? readAccessorTyped(dv, binOffset, gltf, prim.attributes.JOINTS_0)
        : null;
      const weights = prim.attributes.WEIGHTS_0 !== undefined
        ? readAccessorTyped(dv, binOffset, gltf, prim.attributes.WEIGHTS_0)
        : null;
      const indices = prim.indices !== undefined
        ? readAccessorTyped(dv, binOffset, gltf, prim.indices)
        : null;
      const vertCount = positions.length / 3;
      const idxCount = indices ? indices.length : vertCount;
      const triCount = Math.floor(idxCount / 3);
      totalVertices += vertCount;
      totalTriangles += triCount;
      const mat = prim.material !== undefined && materials[prim.material]
        ? materials[prim.material]
        : { name: "fallback", baseColor: [0.8, 0.8, 0.8], metallic: 0.0, roughness: 0.5 };
      meshNodes.push({
        nodeIndex: node.index,
        skinIndex: node.skin,
        positions,
        normals,
        joints,
        weights,
        indices,
        vertexCount: vertCount,
        indexCount: idxCount,
        triangleCount: triCount,
        material: mat,
      });
    }
  }

  const rawAnims = gltf.animations || [];
  let activeClip = null;
  let durationS = 1.0;
  if (rawAnims.length > 0) {
    const a0 = rawAnims[0];
    let maxT = 0;
    const samplers = (a0.samplers || []).map((sp) => {
      const input = readAccessorTyped(dv, binOffset, gltf, sp.input);
      const output = readAccessorTyped(dv, binOffset, gltf, sp.output);
      if (input.length > 0 && input[input.length - 1] > maxT) {
        maxT = input[input.length - 1];
      }
      return {
        interpolation: sp.interpolation || "LINEAR",
        input,
        output,
      };
    });
    const channels = (a0.channels || [])
      .filter((ch) => ch.target && ch.target.node !== undefined)
      .map((ch) => ({
        sampler: ch.sampler,
        nodeIndex: ch.target.node,
        path: ch.target.path,
      }));
    durationS = maxT > 0 ? maxT : 1.0;
    activeClip = {
      name: a0.name || "Clip0",
      channels,
      samplers,
    };
  }

  const cameraNode = nodes.find((n) => n.camera === 0) || nodes.find((n) => n.camera >= 0) || null;
  const cameraSpec = cameraNode && gltf.cameras && gltf.cameras[cameraNode.camera]
    ? gltf.cameras[cameraNode.camera]
    : null;
  const totalJoints = skins.reduce((acc, s) => acc + s.joints.length, 0);

  return {
    nodes,
    parentOf,
    skins,
    meshNodes,
    materials,
    activeClip,
    activeClipName: activeClip ? activeClip.name : "static_bind_pose",
    durationS,
    cameraNodeIndex: cameraNode ? cameraNode.index : -1,
    cameraSpec,
    vertexCount: totalVertices,
    triangleCount: totalTriangles,
    jointCount: totalJoints,
  };
}

function sampleChannel(sampler, pathName, timeS) {
  const input = sampler.input;
  const output = sampler.output;
  const stride = pathName === "rotation" ? 4 : 3;
  const count = input.length;
  if (count === 0) return null;
  if (count === 1 || timeS <= input[0]) {
    return Array.from(output.slice(0, stride));
  }
  if (timeS >= input[count - 1]) {
    const start = (count - 1) * stride;
    return Array.from(output.slice(start, start + stride));
  }
  let lo = 0;
  let hi = count - 1;
  while (lo + 1 < hi) {
    const mid = (lo + hi) >> 1;
    if (input[mid] <= timeS) lo = mid;
    else hi = mid;
  }
  const t0 = input[lo];
  const t1 = input[hi];
  const alpha = t1 > t0 ? (timeS - t0) / (t1 - t0) : 0;
  const aStart = lo * stride;
  const bStart = hi * stride;
  if (sampler.interpolation === "STEP") {
    return Array.from(output.slice(aStart, aStart + stride));
  }
  if (pathName === "rotation") {
    return quatSlerp(
      output.slice(aStart, aStart + 4),
      output.slice(bStart, bStart + 4),
      alpha,
    );
  }
  return [
    output[aStart] + (output[bStart] - output[aStart]) * alpha,
    output[aStart + 1] + (output[bStart + 1] - output[aStart + 1]) * alpha,
    output[aStart + 2] + (output[bStart + 2] - output[aStart + 2]) * alpha,
  ];
}

export function evaluateSkinnedGlbAtStep(glbAsset, stepIndex, totalSteps = 24, aspect = 320 / 180) {
  const clampedStep = ((Number(stepIndex) || 0) % (totalSteps + 1) + (totalSteps + 1)) % (totalSteps + 1);
  const sampledTimeS = Number(((clampedStep / totalSteps) * glbAsset.durationS).toFixed(6));

  // Clone rest TRS for all nodes and apply real animation clip channels at sampledTimeS
  const trans = glbAsset.nodes.map((n) => n.translation.slice());
  const rots = glbAsset.nodes.map((n) => n.rotation.slice());
  const scales = glbAsset.nodes.map((n) => n.scale.slice());

  if (glbAsset.activeClip) {
    for (const ch of glbAsset.activeClip.channels) {
      const sp = glbAsset.activeClip.samplers[ch.sampler];
      if (!sp) continue;
      const val = sampleChannel(sp, ch.path, sampledTimeS);
      if (!val) continue;
      if (ch.path === "translation") trans[ch.nodeIndex] = val;
      else if (ch.path === "rotation") rots[ch.nodeIndex] = val;
      else if (ch.path === "scale") scales[ch.nodeIndex] = val;
    }
  }

  // Compute full hierarchical world matrices
  const localMats = glbAsset.nodes.map((_, i) => mat4FromTRS(trans[i], rots[i], scales[i]));
  const worldMats = new Array(glbAsset.nodes.length).fill(null);
  const getWorld = (idx) => {
    if (worldMats[idx]) return worldMats[idx];
    const p = glbAsset.parentOf[idx];
    worldMats[idx] = p >= 0 ? mat4Mul(getWorld(p), localMats[idx]) : localMats[idx];
    return worldMats[idx];
  };
  for (let i = 0; i < glbAsset.nodes.length; i += 1) getWorld(i);

  // Compute world-space joint skinning matrices: world[joint] * inverseBindMatrix
  const skinWorldPalettes = glbAsset.skins.map((sk) =>
    sk.joints.map((jointNodeIdx, jIdx) => mat4Mul(worldMats[jointNodeIdx], sk.ibms[jIdx])),
  );

  // Quantized deterministic buffer of all evaluated joint matrices for SHA-256 `joint_pose_digest`
  const jointPoseFloats = new Float32Array(glbAsset.jointCount * 16);
  let poseCursor = 0;
  for (const palette of skinWorldPalettes) {
    for (const jm of palette) {
      for (let k = 0; k < 16; k += 1) {
        jointPoseFloats[poseCursor++] = Math.round(jm[k] * 1e5) / 1e5;
      }
    }
  }

  // Skin every vertex of every GLB mesh primitive and build interleaved draw array:
  // [px, py, pz, nx, ny, nz, cr, cg, cb, metallic, roughness] (11 floats/vertex)
  const strideFloats = 11;
  const drawVertexCount = glbAsset.triangleCount * 3;
  const interleaved = new Float32Array(drawVertexCount * strideFloats);
  let writeOff = 0;

  for (const mn of glbAsset.meshNodes) {
    const palette = mn.skinIndex >= 0 ? skinWorldPalettes[mn.skinIndex] : null;
    const fallbackWorld = worldMats[mn.nodeIndex];
    const vCount = mn.vertexCount;
    const skinnedPos = new Float32Array(vCount * 3);
    const skinnedNorm = new Float32Array(vCount * 3);

    for (let v = 0; v < vCount; v += 1) {
      const px = mn.positions[v * 3];
      const py = mn.positions[v * 3 + 1];
      const pz = mn.positions[v * 3 + 2];
      const nx = mn.normals ? mn.normals[v * 3] : 0;
      const ny = mn.normals ? mn.normals[v * 3 + 1] : 1;
      const nz = mn.normals ? mn.normals[v * 3 + 2] : 0;

      if (palette && mn.joints && mn.weights) {
        let sx = 0, sy = 0, sz = 0;
        let snx = 0, sny = 0, snz = 0;
        for (let k = 0; k < 4; k += 1) {
          const w = mn.weights[v * 4 + k];
          if (w === 0) continue;
          const jIdx = mn.joints[v * 4 + k];
          const jm = palette[jIdx] || fallbackWorld;
          sx += w * (jm[0] * px + jm[4] * py + jm[8] * pz + jm[12]);
          sy += w * (jm[1] * px + jm[5] * py + jm[9] * pz + jm[13]);
          sz += w * (jm[2] * px + jm[6] * py + jm[10] * pz + jm[14]);
          snx += w * (jm[0] * nx + jm[4] * ny + jm[8] * nz);
          sny += w * (jm[1] * nx + jm[5] * ny + jm[9] * nz);
          snz += w * (jm[2] * nx + jm[6] * ny + jm[10] * nz);
        }
        const nLen = Math.hypot(snx, sny, snz) || 1.0;
        skinnedPos[v * 3] = sx;
        skinnedPos[v * 3 + 1] = sy;
        skinnedPos[v * 3 + 2] = sz;
        skinnedNorm[v * 3] = snx / nLen;
        skinnedNorm[v * 3 + 1] = sny / nLen;
        skinnedNorm[v * 3 + 2] = snz / nLen;
      } else {
        const m = fallbackWorld;
        skinnedPos[v * 3] = m[0] * px + m[4] * py + m[8] * pz + m[12];
        skinnedPos[v * 3 + 1] = m[1] * px + m[5] * py + m[9] * pz + m[13];
        skinnedPos[v * 3 + 2] = m[2] * px + m[6] * py + m[10] * pz + m[14];
        const rx = m[0] * nx + m[4] * ny + m[8] * nz;
        const ry = m[1] * nx + m[5] * ny + m[9] * nz;
        const rz = m[2] * nx + m[6] * ny + m[10] * nz;
        const nLen = Math.hypot(rx, ry, rz) || 1.0;
        skinnedNorm[v * 3] = rx / nLen;
        skinnedNorm[v * 3 + 1] = ry / nLen;
        skinnedNorm[v * 3 + 2] = rz / nLen;
      }
    }

    const color = mn.material.baseColor;
    const metallic = mn.material.metallic;
    const roughness = mn.material.roughness;

    for (let t = 0; t + 2 < mn.indexCount; t += 3) {
      const i0 = mn.indices ? mn.indices[t] : t;
      const i1 = mn.indices ? mn.indices[t + 1] : t + 1;
      const i2 = mn.indices ? mn.indices[t + 2] : t + 2;
      for (const idx of [i0, i1, i2]) {
        interleaved[writeOff++] = skinnedPos[idx * 3];
        interleaved[writeOff++] = skinnedPos[idx * 3 + 1];
        interleaved[writeOff++] = skinnedPos[idx * 3 + 2];
        interleaved[writeOff++] = skinnedNorm[idx * 3];
        interleaved[writeOff++] = skinnedNorm[idx * 3 + 1];
        interleaved[writeOff++] = skinnedNorm[idx * 3 + 2];
        interleaved[writeOff++] = color[0];
        interleaved[writeOff++] = color[1];
        interleaved[writeOff++] = color[2];
        interleaved[writeOff++] = metallic;
        interleaved[writeOff++] = roughness;
      }
    }
  }

  // Camera view-projection from real GLB MainShotCam
  let viewProj;
  let camPos = [2.2, 1.85, 3.6];
  if (glbAsset.cameraNodeIndex >= 0 && glbAsset.cameraSpec?.perspective) {
    const camWorld = worldMats[glbAsset.cameraNodeIndex];
    camPos = [camWorld[12], camWorld[13], camWorld[14]];
    const view = mat4Invert(camWorld);
    const p = glbAsset.cameraSpec.perspective;
    const proj = mat4Perspective(p.yfov || 0.4, aspect, p.znear || 0.1, p.zfar || 100);
    viewProj = mat4Mul(proj, view);
  } else {
    const proj = mat4Perspective(0.5, aspect, 0.1, 100);
    const view = mat4FromTRS([0, -0.7, -3.5], [0, 0, 0, 1], [1, 1, 1]);
    viewProj = mat4Mul(proj, view);
  }

  return {
    interleaved,
    strideFloats,
    drawVertexCount,
    triangleCount: glbAsset.triangleCount,
    sampledTimeS,
    jointPoseFloats,
    viewProj,
    camPos,
  };
}
