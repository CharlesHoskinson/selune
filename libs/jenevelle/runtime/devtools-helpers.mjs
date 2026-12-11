// Jenevelle v6 Debug Helpers, Transactional Transform Gizmos, Live Scene Inspector,
// Deterministic Replay Diagnostics, Provenance Receipts & Like-for-Like Comparator.
// Strict-CSP & offline file:// compatible (no eval, no fetch, no dynamic import).

import {
  mat4FromTRS,
  mat4Identity,
  mat4Invert,
  mat4Multiply,
  mat4Perspective,
  mat4Scale,
  mat4Translate,
  sha256HexSync,
} from "./math.mjs";

export const HELPER_ISOLATION_CONTRACT = Object.freeze({
  depthWrite: false,
  depthTest: false,
  bloomContribution: false,
  pickable: false,
  passStage: "post-tonemap-overlay",
  blendMode: "alpha",
});

export const REQUIRED_GPU_RESOURCE_KEYS = Object.freeze([
  "buffers",
  "textures",
  "framebuffers",
  "renderbuffers",
  "vertexArrays",
  "pipelines",
  "programs",
]);

const SOFTWARE_ADAPTER_PATTERNS = Object.freeze([
  { id: "swiftshader", re: /swiftshader/i },
  { id: "llvmpipe", re: /llvmpipe/i },
  { id: "softpipe", re: /softpipe/i },
  { id: "lavapipe", re: /lavapipe/i },
  { id: "microsoft-basic-render", re: /microsoft\s+basic\s+render/i },
  { id: "warp", re: /\bwarp\b/i },
  { id: "osmesa", re: /osmesa|mesa\s+offscreen/i },
  { id: "software-rasterizer", re: /software\s*(rasterizer|renderer|adapter|fallback|gl)/i },
  { id: "cpu-adapter", re: /\bcpu\b/i },
]);

// --- Internal math & canonical serialization helpers ---

function quatNormalize(q) {
  const x = q[0] || 0;
  const y = q[1] || 0;
  const z = q[2] || 0;
  const w = q[3] === undefined ? 1 : q[3];
  const len = Math.hypot(x, y, z, w);
  if (len <= 1e-12) return [0, 0, 0, 1];
  const inv = 1 / len;
  return [x * inv, y * inv, z * inv, w * inv];
}

function quatMultiply(a, b) {
  const ax = a[0], ay = a[1], az = a[2], aw = a[3];
  const bx = b[0], by = b[1], bz = b[2], bw = b[3];
  return [
    aw * bx + ax * bw + ay * bz - az * by,
    aw * by - ax * bz + ay * bw + az * bx,
    aw * bz + ax * by - ay * bx + az * bw,
    aw * bw - ax * bx - ay * by - az * bz,
  ];
}

function quatInverse(q) {
  const n = quatNormalize(q);
  return [-n[0], -n[1], -n[2], n[3]];
}

function quatFromAxisAngle(axis, angleRad) {
  const ax = axis[0] || 0;
  const ay = axis[1] || 0;
  const az = axis[2] || 0;
  const len = Math.hypot(ax, ay, az);
  if (len <= 1e-12 || !Number.isFinite(angleRad) || angleRad === 0) {
    return [0, 0, 0, 1];
  }
  const half = angleRad * 0.5;
  const s = Math.sin(half) / len;
  return [ax * s, ay * s, az * s, Math.cos(half)];
}

function quatFromEulerXYZ(euler) {
  const qx = quatFromAxisAngle([1, 0, 0], euler[0] || 0);
  const qy = quatFromAxisAngle([0, 1, 0], euler[1] || 0);
  const qz = quatFromAxisAngle([0, 0, 1], euler[2] || 0);
  return quatNormalize(quatMultiply(qz, quatMultiply(qy, qx)));
}

function quatRotateVec3(q, v) {
  const n = quatNormalize(q);
  const qx = n[0], qy = n[1], qz = n[2], qw = n[3];
  const vx = v[0], vy = v[1], vz = v[2];
  const tx = 2 * (qy * vz - qz * vy);
  const ty = 2 * (qz * vx - qx * vz);
  const tz = 2 * (qx * vy - qy * vx);
  return [
    vx + qw * tx + (qy * tz - qz * ty),
    vy + qw * ty + (qz * tx - qx * tz),
    vz + qw * tz + (qx * ty - qy * tx),
  ];
}

function decomposeMat4TRS(m) {
  const tx = m[12];
  const ty = m[13];
  const tz = m[14];

  let c0x = m[0], c0y = m[1], c0z = m[2];
  let c1x = m[4], c1y = m[5], c1z = m[6];
  let c2x = m[8], c2y = m[9], c2z = m[10];

  let sx = Math.hypot(c0x, c0y, c0z);
  const sy = Math.hypot(c1x, c1y, c1z);
  const sz = Math.hypot(c2x, c2y, c2z);

  const det =
    c0x * (c1y * c2z - c1z * c2y) -
    c1x * (c0y * c2z - c0z * c2y) +
    c2x * (c0y * c1z - c0z * c1y);
  if (det < 0) {
    sx = -sx;
  }

  const r00 = Math.abs(sx) > 1e-12 ? c0x / sx : 1;
  const r10 = Math.abs(sx) > 1e-12 ? c0y / sx : 0;
  const r20 = Math.abs(sx) > 1e-12 ? c0z / sx : 0;

  const r01 = Math.abs(sy) > 1e-12 ? c1x / sy : 0;
  const r11 = Math.abs(sy) > 1e-12 ? c1y / sy : 1;
  const r21 = Math.abs(sy) > 1e-12 ? c1z / sy : 0;

  const r02 = Math.abs(sz) > 1e-12 ? c2x / sz : 0;
  const r12 = Math.abs(sz) > 1e-12 ? c2y / sz : 0;
  const r22 = Math.abs(sz) > 1e-12 ? c2z / sz : 1;

  const trace = r00 + r11 + r22;
  let qx, qy, qz, qw;
  if (trace > 0) {
    const s = 2 * Math.sqrt(trace + 1);
    qw = 0.25 * s;
    qx = (r21 - r12) / s;
    qy = (r02 - r20) / s;
    qz = (r10 - r01) / s;
  } else if (r00 > r11 && r00 > r22) {
    const s = 2 * Math.sqrt(Math.max(0, 1 + r00 - r11 - r22));
    qw = (r21 - r12) / s;
    qx = 0.25 * s;
    qy = (r01 + r10) / s;
    qz = (r02 + r20) / s;
  } else if (r11 > r22) {
    const s = 2 * Math.sqrt(Math.max(0, 1 + r11 - r00 - r22));
    qw = (r02 - r20) / s;
    qx = (r01 + r10) / s;
    qy = 0.25 * s;
    qz = (r12 + r21) / s;
  } else {
    const s = 2 * Math.sqrt(Math.max(0, 1 + r22 - r00 - r11));
    qw = (r10 - r01) / s;
    qx = (r02 + r20) / s;
    qy = (r12 + r21) / s;
    qz = 0.25 * s;
  }

  return {
    translation: [tx, ty, tz],
    rotation: quatNormalize([qx, qy, qz, qw]),
    scale: [sx, sy, sz],
  };
}

function transformPointMat4(m, p) {
  const x = p[0], y = p[1], z = p[2];
  const w = m[3] * x + m[7] * y + m[11] * z + m[15];
  const invW = Math.abs(w) > 1e-12 ? 1 / w : 1;
  return [
    (m[0] * x + m[4] * y + m[8] * z + m[12]) * invW,
    (m[1] * x + m[5] * y + m[9] * z + m[13]) * invW,
    (m[2] * x + m[6] * y + m[10] * z + m[14]) * invW,
  ];
}

function deepClone(val) {
  if (val === null || typeof val !== "object") return val;
  if (val instanceof Uint8Array) return new Uint8Array(val);
  if (val instanceof Float32Array) return new Float32Array(val);
  if (val instanceof Float64Array) return new Float64Array(val);
  if (val instanceof Int32Array) return new Int32Array(val);
  if (val instanceof Uint32Array) return new Uint32Array(val);
  if (val instanceof Uint16Array) return new Uint16Array(val);
  if (Array.isArray(val)) return val.map(deepClone);
  if (val instanceof Map) {
    const out = new Map();
    for (const [k, v] of val.entries()) out.set(k, deepClone(v));
    return out;
  }
  if (val instanceof Set) {
    const out = new Set();
    for (const v of val.values()) out.add(deepClone(v));
    return out;
  }
  const out = {};
  for (const key of Object.keys(val)) {
    out[key] = deepClone(val[key]);
  }
  return out;
}

export function canonicalJson(value) {
  if (value === null || value === undefined) return "null";
  const t = typeof value;
  if (t === "boolean") return value ? "true" : "false";
  if (t === "number") {
    if (!Number.isFinite(value)) return JSON.stringify(String(value));
    if (Object.is(value, -0)) return "0";
    return String(value);
  }
  if (t === "string") return JSON.stringify(value);
  if (t === "bigint") return JSON.stringify(value.toString());
  if (ArrayBuffer.isView(value)) {
    const arr = [];
    for (let i = 0; i < value.length; i += 1) {
      const n = value[i];
      arr.push(typeof n === "number" && Object.is(n, -0) ? "0" : String(n));
    }
    return `{"$typed":${JSON.stringify(value.constructor.name)},"data":[${arr.join(",")}]}`;
  }
  if (Array.isArray(value)) {
    return `[${value.map((v) => canonicalJson(v)).join(",")}]`;
  }
  if (value instanceof Map) {
    const keys = Array.from(value.keys()).map(String).sort();
    return `{"$map":[${keys
      .map((k) => `[${JSON.stringify(k)},${canonicalJson(value.get(k))}]`)
      .join(",")}]}`;
  }
  if (value instanceof Set) {
    const items = Array.from(value.values()).map((v) => canonicalJson(v)).sort();
    return `{"$set":[${items.join(",")}]}`;
  }
  const keys = Object.keys(value)
    .filter((k) => value[k] !== undefined)
    .sort();
  return `{${keys.map((k) => `${JSON.stringify(k)}:${canonicalJson(value[k])}`).join(",")}}`;
}

export function computeStateDigest(state) {
  return sha256HexSync(canonicalJson(state));
}

export function classifyAdapter(adapterVerbatim) {
  if (!adapterVerbatim || typeof adapterVerbatim !== "object") {
    return {
      adapterClass: "unknown",
      isHardware: false,
      matchedSignature: "missing-adapter-info",
    };
  }
  if (adapterVerbatim.isFallbackAdapter === true) {
    return {
      adapterClass: "software",
      isHardware: false,
      matchedSignature: "isFallbackAdapter",
    };
  }
  const fields = [
    adapterVerbatim.vendor,
    adapterVerbatim.architecture,
    adapterVerbatim.device,
    adapterVerbatim.description,
    adapterVerbatim.renderer,
    adapterVerbatim.unmaskedRenderer,
    adapterVerbatim.unmaskedVendor,
    adapterVerbatim.name,
    adapterVerbatim.driver,
  ].filter((v) => typeof v === "string" && v.trim().length > 0);

  if (fields.length === 0) {
    return {
      adapterClass: "unknown",
      isHardware: false,
      matchedSignature: "empty-adapter-fields",
    };
  }

  const combined = fields.join(" | ");
  for (const pat of SOFTWARE_ADAPTER_PATTERNS) {
    if (pat.re.test(combined)) {
      return {
        adapterClass: "software",
        isHardware: false,
        matchedSignature: pat.id,
      };
    }
  }

  return {
    adapterClass: "hardware",
    isHardware: true,
    matchedSignature: null,
  };
}

// ============================================================================
// 1. DebugHelperOverlay (SWB6-084)
// ============================================================================

function pushLineSegment(posOut, colOut, a, b, color, transform) {
  const pa = transform ? transformPointMat4(transform, a) : a;
  const pb = transform ? transformPointMat4(transform, b) : b;
  const r = color[0] ?? 1;
  const g = color[1] ?? 1;
  const bl = color[2] ?? 1;
  const al = color[3] ?? 1;
  posOut.push(pa[0], pa[1], pa[2], pb[0], pb[1], pb[2]);
  colOut.push(r, g, bl, al, r, g, bl, al);
}

function normalizeColor(c, fallback) {
  if (!c) return fallback;
  return [c[0] ?? fallback[0], c[1] ?? fallback[1], c[2] ?? fallback[2], c[3] ?? 1];
}

function emitAxesGeometry(spec, posOut, colOut) {
  const size = Number.isFinite(spec.size) ? spec.size : (Number.isFinite(spec.length) ? spec.length : 1);
  const origin = spec.origin || [0, 0, 0];
  const m = spec.transform || spec.worldMatrix || null;
  const ox = origin[0], oy = origin[1], oz = origin[2];
  pushLineSegment(posOut, colOut, [ox, oy, oz], [ox + size, oy, oz], [1, 0.2, 0.2, 1], m);
  pushLineSegment(posOut, colOut, [ox, oy, oz], [ox, oy + size, oz], [0.2, 1, 0.2, 1], m);
  pushLineSegment(posOut, colOut, [ox, oy, oz], [ox, oy, oz + size], [0.2, 0.45, 1, 1], m);
}

function emitGridGeometry(spec, posOut, colOut) {
  const size = Number.isFinite(spec.size) && spec.size > 0 ? spec.size : 10;
  const divisions = Number.isInteger(spec.divisions) && spec.divisions > 0 ? spec.divisions : 10;
  const half = size * 0.5;
  const step = size / divisions;
  const centerColor = normalizeColor(spec.centerColor, [0.65, 0.7, 0.78, 0.9]);
  const lineColor = normalizeColor(spec.color, [0.35, 0.38, 0.44, 0.65]);
  const plane = spec.plane || "xz";
  const m = spec.transform || spec.worldMatrix || null;
  const mid = divisions / 2;

  for (let i = 0; i <= divisions; i += 1) {
    const t = -half + i * step;
    const col = Math.abs(i - mid) < 1e-6 ? centerColor : lineColor;
    if (plane === "xy") {
      pushLineSegment(posOut, colOut, [-half, t, 0], [half, t, 0], col, m);
      pushLineSegment(posOut, colOut, [t, -half, 0], [t, half, 0], col, m);
    } else if (plane === "yz") {
      pushLineSegment(posOut, colOut, [0, -half, t], [0, half, t], col, m);
      pushLineSegment(posOut, colOut, [0, t, -half], [0, t, half], col, m);
    } else {
      pushLineSegment(posOut, colOut, [-half, 0, t], [half, 0, t], col, m);
      pushLineSegment(posOut, colOut, [t, 0, -half], [t, 0, half], col, m);
    }
  }
}

function emitBoundsGeometry(spec, posOut, colOut) {
  const min = spec.min || [-0.5, -0.5, -0.5];
  const max = spec.max || [0.5, 0.5, 0.5];
  const color = normalizeColor(spec.color, [1, 0.85, 0.2, 1]);
  const m = spec.transform || spec.worldMatrix || null;
  const x0 = min[0], y0 = min[1], z0 = min[2];
  const x1 = max[0], y1 = max[1], z1 = max[2];
  const c = [
    [x0, y0, z0], [x1, y0, z0], [x1, y1, z0], [x0, y1, z0],
    [x0, y0, z1], [x1, y0, z1], [x1, y1, z1], [x0, y1, z1],
  ];
  const edges = [
    [0, 1], [1, 2], [2, 3], [3, 0],
    [4, 5], [5, 6], [6, 7], [7, 4],
    [0, 4], [1, 5], [2, 6], [3, 7],
  ];
  for (let i = 0; i < edges.length; i += 1) {
    pushLineSegment(posOut, colOut, c[edges[i][0]], c[edges[i][1]], color, m);
  }
}

function emitCameraFrustumGeometry(spec, posOut, colOut) {
  const color = normalizeColor(spec.color, [1, 0.65, 0.15, 1]);
  const upColor = normalizeColor(spec.upColor, [0.3, 0.9, 1, 1]);
  let invVP = spec.invViewProjection || null;
  if (!invVP && spec.projectionMatrix && spec.viewMatrix) {
    invVP = mat4Invert(mat4Multiply(spec.projectionMatrix, spec.viewMatrix));
  }
  if (!invVP) {
    const fovY = Number.isFinite(spec.fovYRad) ? spec.fovYRad : Math.PI / 3;
    const aspect = Number.isFinite(spec.aspect) && spec.aspect > 0 ? spec.aspect : 16 / 9;
    const near = Number.isFinite(spec.near) && spec.near > 0 ? spec.near : 0.1;
    const far = Number.isFinite(spec.far) && spec.far > near ? spec.far : 20;
    const proj = mat4Perspective(fovY, aspect, near, far);
    const invProj = mat4Invert(proj) || mat4Identity();
    const world = spec.worldMatrix || spec.transform || mat4Identity();
    invVP = mat4Multiply(world, invProj);
  }
  const nearZ = spec.zeroToOneDepth ? 0 : -1;
  const ndcCorners = [
    [-1, -1, nearZ], [1, -1, nearZ], [1, 1, nearZ], [-1, 1, nearZ],
    [-1, -1, 1], [1, -1, 1], [1, 1, 1], [-1, 1, 1],
  ];
  const worldCorners = ndcCorners.map((p) => transformPointMat4(invVP, p));
  const edges = [
    [0, 1], [1, 2], [2, 3], [3, 0],
    [4, 5], [5, 6], [6, 7], [7, 4],
    [0, 4], [1, 5], [2, 6], [3, 7],
  ];
  for (let i = 0; i < edges.length; i += 1) {
    pushLineSegment(posOut, colOut, worldCorners[edges[i][0]], worldCorners[edges[i][1]], color, null);
  }
  // Up indicator chevron above near plane top edge.
  const topMid = transformPointMat4(invVP, [0, 1.35, nearZ]);
  pushLineSegment(posOut, colOut, worldCorners[3], topMid, upColor, null);
  pushLineSegment(posOut, colOut, worldCorners[2], topMid, upColor, null);
}

function emitLightIconGeometry(spec, posOut, colOut) {
  const lightType = spec.lightType || spec.type || "point";
  const size = Number.isFinite(spec.size) && spec.size > 0 ? spec.size : 0.5;
  const color = normalizeColor(spec.color, [1, 0.95, 0.45, 1]);
  const pos = spec.position || [0, 0, 0];
  const m = spec.worldMatrix || spec.transform || mat4Translate(pos[0], pos[1], pos[2]);

  if (lightType === "directional") {
    const r = size * 0.5;
    const len = Number.isFinite(spec.rayLength) ? spec.rayLength : size * 2.5;
    const ringPts = [];
    for (let i = 0; i < 8; i += 1) {
      const a = (i / 8) * Math.PI * 2;
      ringPts.push([Math.cos(a) * r, Math.sin(a) * r, 0]);
    }
    for (let i = 0; i < 8; i += 1) {
      pushLineSegment(posOut, colOut, ringPts[i], ringPts[(i + 1) % 8], color, m);
    }
    const rayOffsets = [[0, 0], [r, 0], [-r, 0], [0, r], [0, -r]];
    for (let i = 0; i < rayOffsets.length; i += 1) {
      const ox = rayOffsets[i][0];
      const oy = rayOffsets[i][1];
      pushLineSegment(posOut, colOut, [ox, oy, 0], [ox, oy, -len], color, m);
    }
  } else if (lightType === "spot") {
    const range = Number.isFinite(spec.range) && spec.range > 0 ? spec.range : size * 3;
    const angle = Number.isFinite(spec.outerConeAngle) ? spec.outerConeAngle : Math.PI / 6;
    const radius = Math.tan(Math.min(Math.PI * 0.48, Math.max(0.02, angle))) * range;
    const ringPts = [];
    const segs = 12;
    for (let i = 0; i < segs; i += 1) {
      const a = (i / segs) * Math.PI * 2;
      ringPts.push([Math.cos(a) * radius, Math.sin(a) * radius, -range]);
    }
    for (let i = 0; i < segs; i += 1) {
      pushLineSegment(posOut, colOut, ringPts[i], ringPts[(i + 1) % segs], color, m);
      if (i % 3 === 0) {
        pushLineSegment(posOut, colOut, [0, 0, 0], ringPts[i], color, m);
      }
    }
  } else if (lightType === "area") {
    const hw = (Number.isFinite(spec.width) ? spec.width : size * 2) * 0.5;
    const hh = (Number.isFinite(spec.height) ? spec.height : size) * 0.5;
    const c = [[-hw, -hh, 0], [hw, -hh, 0], [hw, hh, 0], [-hw, hh, 0]];
    for (let i = 0; i < 4; i += 1) {
      pushLineSegment(posOut, colOut, c[i], c[(i + 1) % 4], color, m);
    }
    pushLineSegment(posOut, colOut, [0, 0, 0], [0, 0, -size * 1.5], color, m);
  } else {
    // Point light octahedron + 3 cardinal rays.
    const r = size * 0.5;
    const verts = [
      [r, 0, 0], [-r, 0, 0], [0, r, 0], [0, -r, 0], [0, 0, r], [0, 0, -r],
    ];
    const edges = [
      [0, 2], [2, 1], [1, 3], [3, 0],
      [4, 0], [4, 2], [4, 1], [4, 3],
      [5, 0], [5, 2], [5, 1], [5, 3],
    ];
    for (let i = 0; i < edges.length; i += 1) {
      pushLineSegment(posOut, colOut, verts[edges[i][0]], verts[edges[i][1]], color, m);
    }
  }
}

function emitSkeletonGeometry(spec, posOut, colOut) {
  const color = normalizeColor(spec.color, [0.25, 0.95, 0.75, 1]);
  const jointColor = normalizeColor(spec.jointColor, [1, 0.35, 0.65, 1]);
  const tickSize = Number.isFinite(spec.jointSize) ? spec.jointSize : 0.05;
  const m = spec.transform || null;

  if (Array.isArray(spec.bones)) {
    for (let i = 0; i < spec.bones.length; i += 1) {
      const bone = spec.bones[i];
      if (Array.isArray(bone) && bone.length >= 2) {
        pushLineSegment(posOut, colOut, bone[0], bone[1], color, m);
      } else if (bone && bone.start && bone.end) {
        pushLineSegment(posOut, colOut, bone.start, bone.end, color, m);
      }
    }
  }

  if (Array.isArray(spec.joints)) {
    const positions = spec.joints.map((j) => {
      if (j.position) return j.position;
      if (j.worldMatrix) return [j.worldMatrix[12], j.worldMatrix[13], j.worldMatrix[14]];
      return [0, 0, 0];
    });
    for (let i = 0; i < spec.joints.length; i += 1) {
      const j = spec.joints[i];
      const p = positions[i];
      const parentIdx = Number.isInteger(j.parentIndex) ? j.parentIndex : -1;
      if (parentIdx >= 0 && parentIdx < positions.length) {
        pushLineSegment(posOut, colOut, positions[parentIdx], p, color, m);
      }
      if (tickSize > 0) {
        pushLineSegment(
          posOut, colOut,
          [p[0] - tickSize, p[1], p[2]], [p[0] + tickSize, p[1], p[2]],
          jointColor, m,
        );
        pushLineSegment(
          posOut, colOut,
          [p[0], p[1] - tickSize, p[2]], [p[0], p[1] + tickSize, p[2]],
          jointColor, m,
        );
      }
    }
  }
}

export class DebugHelperOverlay {
  constructor(options = {}) {
    if (options.depthWrite === true) {
      throw Object.assign(
        new Error("DebugHelperOverlay isolation violation: depthWrite must be false"),
        { code: "HELPER_ISOLATION_VIOLATION" },
      );
    }
    if (options.bloomContribution === true) {
      throw Object.assign(
        new Error("DebugHelperOverlay isolation violation: bloomContribution must be false"),
        { code: "HELPER_ISOLATION_VIOLATION" },
      );
    }
    if (options.pickable === true) {
      throw Object.assign(
        new Error("DebugHelperOverlay isolation violation: pickable must be false"),
        { code: "HELPER_ISOLATION_VIOLATION" },
      );
    }
    this.visible = options.visible !== false;
    this.depthWrite = false;
    this.bloomContribution = false;
    this.pickable = false;
    this.passStage = HELPER_ISOLATION_CONTRACT.passStage;
    this._helpers = new Map();
    this._nextId = 1;
  }

  addHelper(kind, spec = {}) {
    const validKinds = ["axes", "grid", "bounds", "cameraFrustum", "lightIcon", "skeleton"];
    if (!validKinds.includes(kind)) {
      throw Object.assign(
        new Error(`Unsupported debug helper kind: ${kind}`),
        { code: "INVALID_HELPER_KIND" },
      );
    }
    const id = spec.id || `${kind}-${this._nextId++}`;
    const entry = {
      id,
      kind,
      enabled: spec.enabled !== false,
      isHelper: true,
      pickable: false,
      depthWrite: false,
      bloomContribution: false,
      spec: deepClone(spec),
    };
    this._helpers.set(id, entry);
    return id;
  }

  addAxes(spec = {}) { return this.addHelper("axes", spec); }
  addGrid(spec = {}) { return this.addHelper("grid", spec); }
  addBounds(spec = {}) { return this.addHelper("bounds", spec); }
  addCameraFrustum(spec = {}) { return this.addHelper("cameraFrustum", spec); }
  addLightIcon(spec = {}) { return this.addHelper("lightIcon", spec); }
  addSkeleton(spec = {}) { return this.addHelper("skeleton", spec); }

  removeHelper(id) {
    return this._helpers.delete(id);
  }

  setHelperEnabled(id, enabled) {
    const h = this._helpers.get(id);
    if (!h) return false;
    h.enabled = Boolean(enabled);
    return true;
  }

  setVisible(visible) {
    this.visible = Boolean(visible);
  }

  clear() {
    this._helpers.clear();
  }

  listHelpers() {
    return Array.from(this._helpers.values()).map((h) => ({
      id: h.id,
      kind: h.kind,
      enabled: h.enabled,
      isHelper: true,
      pickable: false,
      depthWrite: false,
      bloomContribution: false,
    }));
  }

  buildBatch() {
    const posOut = [];
    const colOut = [];
    const ranges = [];
    const helperIds = [];
    const helperKinds = [];

    if (this.visible) {
      for (const helper of this._helpers.values()) {
        if (!helper.enabled) continue;
        const startVertex = posOut.length / 3;
        switch (helper.kind) {
          case "axes": emitAxesGeometry(helper.spec, posOut, colOut); break;
          case "grid": emitGridGeometry(helper.spec, posOut, colOut); break;
          case "bounds": emitBoundsGeometry(helper.spec, posOut, colOut); break;
          case "cameraFrustum": emitCameraFrustumGeometry(helper.spec, posOut, colOut); break;
          case "lightIcon": emitLightIconGeometry(helper.spec, posOut, colOut); break;
          case "skeleton": emitSkeletonGeometry(helper.spec, posOut, colOut); break;
        }
        const endVertex = posOut.length / 3;
        const count = endVertex - startVertex;
        if (count > 0) {
          helperIds.push(helper.id);
          helperKinds.push(helper.kind);
          ranges.push({ id: helper.id, kind: helper.kind, vertexOffset: startVertex, vertexCount: count });
        }
      }
    }

    const positions = new Float32Array(posOut);
    const colors = new Float32Array(colOut);
    const vertexCount = positions.length / 3;
    const segmentCount = vertexCount / 2;
    const drawCallCount = vertexCount > 0 ? 1 : 0;
    const renderState = HELPER_ISOLATION_CONTRACT;

    return {
      positions,
      colors,
      vertexCount,
      segmentCount,
      drawCallCount,
      primitiveTopology: "line-list",
      depthWrite: false,
      bloomContribution: false,
      pickable: false,
      passStage: renderState.passStage,
      isolatedFromSceneDepth: true,
      isolatedFromBloom: true,
      renderState,
      helperIds,
      helperKinds,
      ranges,
      batchDigest: sha256HexSync(
        `${vertexCount}|${sha256HexSync(positions)}|${sha256HexSync(colors)}`,
      ),
    };
  }

  filterPickCandidates(candidates) {
    if (!Array.isArray(candidates)) return [];
    return candidates.filter((item) => {
      if (!item) return false;
      if (item.isHelper === true) return false;
      if (item.pickable === false) return false;
      if (item.id && this._helpers.has(item.id)) return false;
      return true;
    });
  }

  pickRayThroughOverlay(ray, sceneObjects, intersectFn) {
    const eligible = this.filterPickCandidates(sceneObjects);
    let closest = null;
    let closestT = Infinity;
    for (let i = 0; i < eligible.length; i += 1) {
      const obj = eligible[i];
      const hit = intersectFn(ray, obj);
      if (hit && Number.isFinite(hit.distance) && hit.distance >= 0 && hit.distance < closestT) {
        closestT = hit.distance;
        closest = {
          objectId: obj.objectId ?? obj.id,
          distance: hit.distance,
          point: hit.point || null,
          isHelper: false,
        };
      }
    }
    return closest;
  }

  compositeOverlay(frameBuffers, viewProjectionMatrix) {
    const batch = this.buildBatch();
    const width = frameBuffers.width;
    const height = frameBuffers.height;
    const colorOut = new Float32Array(frameBuffers.colorBuffer);
    // Depth and bloom buffers are strictly read-only / never written by helper overlay.
    const depthOut = frameBuffers.depthBuffer ? new Float32Array(frameBuffers.depthBuffer) : null;
    const bloomOut = frameBuffers.bloomBuffer ? new Float32Array(frameBuffers.bloomBuffer) : null;
    const coveredMask = new Uint8Array(width * height);

    const vp = viewProjectionMatrix || mat4Identity();
    const pos = batch.positions;
    const col = batch.colors;

    for (let s = 0; s < batch.segmentCount; s += 1) {
      const v0 = s * 2;
      const v1 = v0 + 1;
      const p0 = [pos[v0 * 3], pos[v0 * 3 + 1], pos[v0 * 3 + 2]];
      const p1 = [pos[v1 * 3], pos[v1 * 3 + 1], pos[v1 * 3 + 2]];
      const c0 = transformClipPoint(vp, p0, width, height);
      const c1 = transformClipPoint(vp, p1, width, height);
      if (c0.w <= 1e-6 || c1.w <= 1e-6) continue;

      const r = col[v0 * 4];
      const g = col[v0 * 4 + 1];
      const b = col[v0 * 4 + 2];
      const a = col[v0 * 4 + 3];

      let x0 = Math.round(c0.sx);
      let y0 = Math.round(c0.sy);
      const x1 = Math.round(c1.sx);
      const y1 = Math.round(c1.sy);
      const dx = Math.abs(x1 - x0);
      const dy = Math.abs(y1 - y0);
      const sxStep = x0 < x1 ? 1 : -1;
      const syStep = y0 < y1 ? 1 : -1;
      let err = dx - dy;
      const maxSteps = Math.max(1, dx + dy + 1);

      for (let step = 0; step < maxSteps; step += 1) {
        if (x0 >= 0 && x0 < width && y0 >= 0 && y0 < height) {
          const px = y0 * width + x0;
          coveredMask[px] = 1;
          const base = px * 4;
          const invA = 1 - a;
          colorOut[base] = colorOut[base] * invA + r * a;
          colorOut[base + 1] = colorOut[base + 1] * invA + g * a;
          colorOut[base + 2] = colorOut[base + 2] * invA + b * a;
          colorOut[base + 3] = Math.min(1, colorOut[base + 3] + a * (1 - colorOut[base + 3]));
        }
        if (x0 === x1 && y0 === y1) break;
        const e2 = 2 * err;
        if (e2 > -dy) { err -= dy; x0 += sxStep; }
        if (e2 < dx) { err += dx; y0 += syStep; }
      }
    }

    return {
      colorBuffer: colorOut,
      depthBuffer: depthOut,
      bloomBuffer: bloomOut,
      coveredMask,
      width,
      height,
      drawCallCount: batch.drawCallCount,
      renderState: batch.renderState,
      batch,
    };
  }

  static verifyIsolation(baselineFrame, overlayFrame, pickResult = null) {
    const violations = [];
    const rs = overlayFrame.renderState || overlayFrame;

    if (rs.depthWrite !== false) {
      violations.push({ code: "DEPTH_WRITE_ENABLED", message: "Helper overlay enabled depthWrite" });
    }
    if (rs.bloomContribution !== false) {
      violations.push({ code: "BLOOM_CONTRIBUTION_ENABLED", message: "Helper overlay enabled bloomContribution" });
    }
    if (rs.pickable !== false) {
      violations.push({ code: "HELPER_PICKABLE", message: "Helper overlay marked pickable" });
    }
    if (rs.passStage !== HELPER_ISOLATION_CONTRACT.passStage) {
      violations.push({ code: "INVALID_PASS_STAGE", message: `Expected post-tonemap-overlay, got ${rs.passStage}` });
    }

    if (baselineFrame.depthBuffer && overlayFrame.depthBuffer) {
      const a = baselineFrame.depthBuffer;
      const b = overlayFrame.depthBuffer;
      if (a.length !== b.length) {
        violations.push({ code: "DEPTH_BUFFER_SIZE_MISMATCH" });
      } else {
        for (let i = 0; i < a.length; i += 1) {
          if (!Object.is(a[i], b[i])) {
            violations.push({ code: "DEPTH_BUFFER_MUTATED", pixelIndex: i, baseline: a[i], actual: b[i] });
            break;
          }
        }
      }
    }

    if (baselineFrame.bloomBuffer && overlayFrame.bloomBuffer) {
      const a = baselineFrame.bloomBuffer;
      const b = overlayFrame.bloomBuffer;
      if (a.length !== b.length) {
        violations.push({ code: "BLOOM_BUFFER_SIZE_MISMATCH" });
      } else {
        for (let i = 0; i < a.length; i += 1) {
          if (!Object.is(a[i], b[i])) {
            violations.push({ code: "BLOOM_BUFFER_MUTATED", elementIndex: i, baseline: a[i], actual: b[i] });
            break;
          }
        }
      }
    }

    if (baselineFrame.colorBuffer && overlayFrame.colorBuffer && overlayFrame.coveredMask) {
      const a = baselineFrame.colorBuffer;
      const b = overlayFrame.colorBuffer;
      const mask = overlayFrame.coveredMask;
      for (let px = 0; px < mask.length; px += 1) {
        if (mask[px] !== 0) continue;
        const base = px * 4;
        if (
          !Object.is(a[base], b[base]) ||
          !Object.is(a[base + 1], b[base + 1]) ||
          !Object.is(a[base + 2], b[base + 2]) ||
          !Object.is(a[base + 3], b[base + 3])
        ) {
          violations.push({ code: "UNCOVERED_PIXEL_MUTATED", pixelIndex: px });
          break;
        }
      }
    }

    if (pickResult && pickResult.isHelper === true) {
      violations.push({ code: "RAY_PICK_HIT_HELPER", objectId: pickResult.objectId });
    }

    return { ok: violations.length === 0, violations };
  }
}

function transformClipPoint(vp, p, width, height) {
  const x = p[0], y = p[1], z = p[2];
  const cx = vp[0] * x + vp[4] * y + vp[8] * z + vp[12];
  const cy = vp[1] * x + vp[5] * y + vp[9] * z + vp[13];
  const cw = vp[3] * x + vp[7] * y + vp[11] * z + vp[15];
  const invW = Math.abs(cw) > 1e-8 ? 1 / cw : 0;
  const ndcX = cx * invW;
  const ndcY = cy * invW;
  return {
    w: cw,
    sx: (ndcX * 0.5 + 0.5) * (width - 1),
    sy: (0.5 - ndcY * 0.5) * (height - 1),
  };
}

// ============================================================================
// 2. TransformGizmoController (SWB6-085)
// ============================================================================

function findSceneNode(scene, objectId) {
  if (!scene || objectId === undefined || objectId === null) return null;
  if (typeof scene.getNode === "function") return scene.getNode(objectId);
  if (typeof scene.findNodeById === "function") return scene.findNodeById(objectId);
  if (scene.nodes instanceof Map) return scene.nodes.get(objectId) || null;
  if (Array.isArray(scene.nodes)) {
    return scene.nodes.find((n) => n && (n.objectId === objectId || n.id === objectId)) || null;
  }
  if (scene.nodes && typeof scene.nodes === "object") return scene.nodes[objectId] || null;
  return null;
}

function readNodeLocalTRS(node) {
  const tSrc = node.translation ?? node.position ?? [0, 0, 0];
  const rSrc = node.rotation ?? node.quaternion ?? [0, 0, 0, 1];
  const sSrc = node.scale ?? [1, 1, 1];
  return {
    translation: [tSrc[0], tSrc[1], tSrc[2]],
    rotation: [rSrc[0], rSrc[1], rSrc[2], rSrc[3]],
    scale: [sSrc[0], sSrc[1], sSrc[2]],
    translationKey: node.translation !== undefined ? "translation" : (node.position !== undefined ? "position" : "translation"),
    rotationKey: node.rotation !== undefined ? "rotation" : (node.quaternion !== undefined ? "quaternion" : "rotation"),
  };
}

function writeNodeLocalTRS(node, trs, keys) {
  const tKey = keys.translationKey || "translation";
  const rKey = keys.rotationKey || "rotation";
  const tVal = [trs.translation[0], trs.translation[1], trs.translation[2]];
  const rVal = [trs.rotation[0], trs.rotation[1], trs.rotation[2], trs.rotation[3]];
  const sVal = [trs.scale[0], trs.scale[1], trs.scale[2]];

  if (ArrayBuffer.isView(node[tKey]) && node[tKey].length >= 3) {
    node[tKey][0] = tVal[0];
    node[tKey][1] = tVal[1];
    node[tKey][2] = tVal[2];
  } else {
    node[tKey] = tVal;
  }
  if (ArrayBuffer.isView(node[rKey]) && node[rKey].length >= 4) {
    node[rKey][0] = rVal[0];
    node[rKey][1] = rVal[1];
    node[rKey][2] = rVal[2];
    node[rKey][3] = rVal[3];
  } else {
    node[rKey] = rVal;
  }
  if (ArrayBuffer.isView(node.scale) && node.scale.length >= 3) {
    node.scale[0] = sVal[0];
    node.scale[1] = sVal[1];
    node.scale[2] = sVal[2];
  } else {
    node.scale = sVal;
  }
}

function computeParentWorldMatrix(scene, node) {
  if (typeof scene.getParentWorldMatrix === "function") {
    const m = scene.getParentWorldMatrix(node.objectId ?? node.id);
    if (m) return new Float32Array(m);
  }
  const chain = [];
  let cur = node;
  const visited = new Set();
  while (cur) {
    const parentId = cur.parentId ?? cur.parent?.objectId ?? cur.parent?.id ?? null;
    if (parentId === null || parentId === undefined) break;
    if (visited.has(parentId)) break;
    visited.add(parentId);
    const parent = cur.parent && typeof cur.parent === "object"
      ? cur.parent
      : findSceneNode(scene, parentId);
    if (!parent) break;
    chain.push(parent);
    cur = parent;
  }
  let acc = mat4Identity();
  for (let i = chain.length - 1; i >= 0; i -= 1) {
    const p = chain[i];
    const localM = p.localMatrix
      ? p.localMatrix
      : mat4FromTRS(
        p.translation ?? p.position ?? [0, 0, 0],
        p.rotation ?? p.quaternion ?? [0, 0, 0, 1],
        p.scale ?? [1, 1, 1],
      );
    acc = mat4Multiply(acc, localM);
  }
  return acc;
}

export class TransformGizmoController {
  constructor(options = {}) {
    this.mode = options.mode || "translate";
    this.space = options.space || "world";
    this._activeDrag = null;
    this._txSeq = 1;
  }

  setMode(mode) {
    if (mode !== "translate" && mode !== "rotate" && mode !== "scale") {
      throw Object.assign(new Error(`Invalid gizmo mode: ${mode}`), { code: "INVALID_GIZMO_MODE" });
    }
    this.mode = mode;
  }

  setSpace(space) {
    if (space !== "local" && space !== "world") {
      throw Object.assign(new Error(`Invalid gizmo space: ${space}`), { code: "INVALID_GIZMO_SPACE" });
    }
    this.space = space;
  }

  get activeDrag() {
    return this._activeDrag ? {
      objectId: this._activeDrag.objectId,
      mode: this._activeDrag.mode,
      space: this._activeDrag.space,
      transactionId: this._activeDrag.transactionId,
    } : null;
  }

  beginDrag(objectId, scene, options = {}) {
    const node = findSceneNode(scene, objectId);
    if (!node) {
      return { ok: false, code: "OBJECT_NOT_FOUND", objectId };
    }
    const mode = options.mode || this.mode;
    const space = options.space || this.space;
    if (mode !== "translate" && mode !== "rotate" && mode !== "scale") {
      return { ok: false, code: "INVALID_GIZMO_MODE", mode };
    }
    if (space !== "local" && space !== "world") {
      return { ok: false, code: "INVALID_GIZMO_SPACE", space };
    }

    const initial = readNodeLocalTRS(node);
    const parentWorld = computeParentWorldMatrix(scene, node);
    const invParentWorld = mat4Invert(parentWorld);
    if (!invParentWorld) {
      return { ok: false, code: "SINGULAR_PARENT_TRANSFORM", objectId };
    }
    const parentDecomposed = decomposeMat4TRS(parentWorld);
    const initialLocalMatrix = mat4FromTRS(initial.translation, initial.rotation, initial.scale);
    const initialWorldMatrix = mat4Multiply(parentWorld, initialLocalMatrix);

    const transactionId = typeof scene.beginTransaction === "function"
      ? scene.beginTransaction({ source: "TransformGizmoController", objectId, mode, space })
      : `gizmo-tx-${this._txSeq++}`;

    this._activeDrag = {
      objectId,
      mode,
      space,
      transactionId,
      initialRevision: scene.revision ?? scene.sceneRevision ?? 0,
      keys: { translationKey: initial.translationKey, rotationKey: initial.rotationKey },
      // Exact bit-for-bit initial local snapshot (never overwritten during drag).
      initialLocal: {
        translation: [initial.translation[0], initial.translation[1], initial.translation[2]],
        rotation: [initial.rotation[0], initial.rotation[1], initial.rotation[2], initial.rotation[3]],
        scale: [initial.scale[0], initial.scale[1], initial.scale[2]],
      },
      currentLocal: {
        translation: [initial.translation[0], initial.translation[1], initial.translation[2]],
        rotation: [initial.rotation[0], initial.rotation[1], initial.rotation[2], initial.rotation[3]],
        scale: [initial.scale[0], initial.scale[1], initial.scale[2]],
      },
      parentWorld,
      invParentWorld,
      parentWorldQuat: parentDecomposed.rotation,
      invParentWorldQuat: quatInverse(parentDecomposed.rotation),
      initialLocalMatrix,
      initialWorldMatrix,
    };

    return {
      ok: true,
      objectId,
      mode,
      space,
      transactionId,
      initialLocal: deepClone(this._activeDrag.initialLocal),
    };
  }

  updateDrag(dragDelta, scene) {
    if (!this._activeDrag) {
      return { ok: false, code: "NO_ACTIVE_DRAG" };
    }
    const drag = this._activeDrag;
    const node = findSceneNode(scene, drag.objectId);
    if (!node) {
      return { ok: false, code: "OBJECT_NOT_FOUND", objectId: drag.objectId };
    }

    const mode = dragDelta?.mode || drag.mode;
    const space = dragDelta?.space || drag.space;
    const init = drag.initialLocal;
    let nextT = [init.translation[0], init.translation[1], init.translation[2]];
    let nextR = [init.rotation[0], init.rotation[1], init.rotation[2], init.rotation[3]];
    let nextS = [init.scale[0], init.scale[1], init.scale[2]];

    if (mode === "translate") {
      const d = dragDelta?.delta || dragDelta?.translation || [0, 0, 0];
      if (space === "local") {
        // Move along the object's local orientation axes inside parent-local coordinates.
        const localStep = quatRotateVec3(init.rotation, d);
        nextT = [
          init.translation[0] + localStep[0],
          init.translation[1] + localStep[1],
          init.translation[2] + localStep[2],
        ];
      } else {
        // World translation delta converted accurately via inv(parentWorld).
        const worldOrigin = [
          drag.initialWorldMatrix[12],
          drag.initialWorldMatrix[13],
          drag.initialWorldMatrix[14],
        ];
        const targetWorld = [
          worldOrigin[0] + (d[0] || 0),
          worldOrigin[1] + (d[1] || 0),
          worldOrigin[2] + (d[2] || 0),
        ];
        nextT = transformPointMat4(drag.invParentWorld, targetWorld);
      }
    } else if (mode === "rotate") {
      let dq;
      if (dragDelta?.quaternion) {
        dq = quatNormalize(dragDelta.quaternion);
      } else if (dragDelta?.axis && Number.isFinite(dragDelta.angleRad)) {
        dq = quatFromAxisAngle(dragDelta.axis, dragDelta.angleRad);
      } else if (dragDelta?.euler) {
        dq = quatFromEulerXYZ(dragDelta.euler);
      } else {
        dq = [0, 0, 0, 1];
      }

      if (space === "local") {
        // Post-multiply in object local space: R_new = R_init * dQ.
        nextR = quatNormalize(quatMultiply(init.rotation, dq));
      } else {
        // Pre-multiply in world space around object pivot:
        // Q_world_new = dQ * Q_parent * R_init => R_local_new = inv(Q_parent) * dQ * Q_parent * R_init.
        const worldDeltaInParent = quatMultiply(
          drag.invParentWorldQuat,
          quatMultiply(dq, drag.parentWorldQuat),
        );
        nextR = quatNormalize(quatMultiply(worldDeltaInParent, init.rotation));
      }
    } else if (mode === "scale") {
      const f = dragDelta?.factor || dragDelta?.scale || [1, 1, 1];
      const fx = Number.isFinite(f[0]) ? f[0] : 1;
      const fy = Number.isFinite(f[1]) ? f[1] : fx;
      const fz = Number.isFinite(f[2]) ? f[2] : fx;

      if (space === "local") {
        nextS = [init.scale[0] * fx, init.scale[1] * fy, init.scale[2] * fz];
      } else {
        // World-space scale around object's world pivot, mapped back through inv(parentWorld).
        const px = drag.initialWorldMatrix[12];
        const py = drag.initialWorldMatrix[13];
        const pz = drag.initialWorldMatrix[14];
        const toPivot = mat4Translate(px, py, pz);
        const fromPivot = mat4Translate(-px, -py, -pz);
        const worldScaleOp = mat4Multiply(toPivot, mat4Multiply(mat4Scale(fx, fy, fz), fromPivot));
        const nextWorld = mat4Multiply(worldScaleOp, drag.initialWorldMatrix);
        const nextLocalMat = mat4Multiply(drag.invParentWorld, nextWorld);
        const decomp = decomposeMat4TRS(nextLocalMat);
        // Keep exact initial pivot translation (scale around own pivot does not move pivot).
        nextT = [init.translation[0], init.translation[1], init.translation[2]];
        nextR = decomp.rotation;
        nextS = decomp.scale;
      }
    }

    drag.currentLocal = { translation: nextT, rotation: nextR, scale: nextS };
    if (typeof scene.previewTransform === "function") {
      scene.previewTransform(drag.objectId, deepClone(drag.currentLocal));
    } else {
      writeNodeLocalTRS(node, drag.currentLocal, drag.keys);
    }
    if (typeof scene.updateWorldMatrices === "function") {
      scene.updateWorldMatrices();
    }

    return {
      ok: true,
      objectId: drag.objectId,
      mode,
      space,
      localTransform: deepClone(drag.currentLocal),
    };
  }

  commitDrag(scene) {
    if (!this._activeDrag) {
      return { ok: false, code: "NO_ACTIVE_DRAG" };
    }
    if (!scene || typeof scene.commitBatch !== "function") {
      return { ok: false, code: "SCENE_COMMIT_BATCH_REQUIRED" };
    }
    const drag = this._activeDrag;
    const op = {
      op: "setTransform",
      objectId: drag.objectId,
      mode: drag.mode,
      space: drag.space,
      translation: [...drag.currentLocal.translation],
      rotation: [...drag.currentLocal.rotation],
      scale: [...drag.currentLocal.scale],
    };
    const batchResult = scene.commitBatch([op], {
      source: "TransformGizmoController",
      transactionId: drag.transactionId,
      objectId: drag.objectId,
      mode: drag.mode,
      space: drag.space,
    });
    const finalTransform = deepClone(drag.currentLocal);
    this._activeDrag = null;
    return {
      ok: true,
      committed: true,
      objectId: drag.objectId,
      mode: drag.mode,
      space: drag.space,
      transactionId: drag.transactionId,
      localTransform: finalTransform,
      revision: scene.revision ?? scene.sceneRevision ?? batchResult?.revision ?? drag.initialRevision + 1,
      batchResult,
    };
  }

  cancelDrag(scene) {
    if (!this._activeDrag) {
      return { ok: false, code: "NO_ACTIVE_DRAG" };
    }
    const drag = this._activeDrag;
    const node = findSceneNode(scene, drag.objectId);
    if (typeof scene?.abortTransaction === "function") {
      scene.abortTransaction(drag.transactionId);
    }
    if (typeof scene?.restoreNodeTransform === "function") {
      scene.restoreNodeTransform(drag.objectId, deepClone(drag.initialLocal));
    } else if (node) {
      writeNodeLocalTRS(node, drag.initialLocal, drag.keys);
    }
    if (typeof scene?.updateWorldMatrices === "function") {
      scene.updateWorldMatrices();
    }
    const restored = deepClone(drag.initialLocal);
    this._activeDrag = null;
    return {
      ok: true,
      cancelled: true,
      aborted: true,
      objectId: drag.objectId,
      transactionId: drag.transactionId,
      restoredTransform: restored,
      revision: scene?.revision ?? scene?.sceneRevision ?? drag.initialRevision,
    };
  }
}

// ============================================================================
// 3. LiveSceneInspector (SWB6-086)
// ============================================================================

function normalizeGpuCounts(raw) {
  const src = raw && typeof raw === "object" ? raw : {};
  const counts = {};
  let total = 0;
  const keys = new Set([...REQUIRED_GPU_RESOURCE_KEYS, ...Object.keys(src)]);
  for (const key of keys) {
    if (key === "total" || key === "handles") continue;
    const val = src[key];
    const num = typeof val === "number" && Number.isFinite(val) ? val : 0;
    counts[key] = num;
    total += num;
  }
  counts.total = total;
  return counts;
}

export class LiveSceneInspector {
  constructor(runtime = null) {
    this.runtime = runtime;
    this._lastSnapshot = null;
    this._heldHandles = new Map();
    this._refusedMutations = [];
  }

  captureSnapshot(runtime = this.runtime) {
    if (!runtime || typeof runtime !== "object") {
      throw Object.assign(new Error("LiveSceneInspector requires a runtime instance"), {
        code: "INVALID_RUNTIME",
      });
    }
    // Single synchronous read pass for atomic frame coherence.
    const state = typeof runtime.getInspectorState === "function"
      ? runtime.getInspectorState()
      : runtime;

    const frameId = Number.isInteger(state.frameId) ? state.frameId : (state.frameCount ?? 0);
    const sceneRevision = Number.isInteger(state.sceneRevision)
      ? state.sceneRevision
      : (state.scene?.revision ?? 0);
    const rendererGeneration = Number.isInteger(runtime.generation)
      ? runtime.generation
      : (Number.isInteger(state.rendererGeneration) ? state.rendererGeneration : (state.generation ?? 0));
    const backend = state.backend ?? state.activeBackend ?? "unknown";
    const adapterVerbatim = deepClone(state.adapterVerbatim ?? state.adapterInfo ?? null);
    const adapterInfo = adapterVerbatim
      ? classifyAdapter(adapterVerbatim)
      : {
        adapterClass: state.adapterClass || (backend === "static-checkpoint" ? "static-checkpoint" : "unknown"),
        isHardware: state.adapterClass === "hardware",
      };

    const rawNodes = Array.isArray(state.hierarchy)
      ? state.hierarchy
      : (Array.isArray(state.scene?.nodes) ? state.scene.nodes : []);
    const hierarchy = rawNodes.map((n) => ({
      objectId: n.objectId ?? n.id,
      name: n.name ?? "",
      parentId: n.parentId ?? null,
      visible: n.visible !== false,
      localTransform: {
        translation: [...(n.translation ?? n.position ?? [0, 0, 0])],
        rotation: [...(n.rotation ?? n.quaternion ?? [0, 0, 0, 1])],
        scale: [...(n.scale ?? [1, 1, 1])],
      },
      frameId,
      handleGeneration: rendererGeneration,
    }));

    const rawMaterials = Array.isArray(state.materials) ? state.materials : [];
    const materials = rawMaterials.map((mat) => ({
      materialId: mat.materialId ?? mat.id,
      name: mat.name ?? "",
      params: deepClone(mat.params ?? mat),
      frameId,
      handleGeneration: rendererGeneration,
    }));

    const rawPasses = Array.isArray(state.passes) ? state.passes : [];
    const passes = rawPasses.map((p, idx) =>
      typeof p === "string"
        ? { name: p, enabled: true, order: idx, frameId }
        : {
          name: p.name,
          enabled: p.enabled !== false,
          order: p.order ?? idx,
          targetFormat: p.targetFormat ?? null,
          sampleCount: p.sampleCount ?? 1,
          frameId,
        },
    );

    const liveGpuResources = normalizeGpuCounts(state.liveGpuResources ?? state.gpuResources);
    const rawHandles = Array.isArray(state.gpuHandles)
      ? state.gpuHandles
      : (Array.isArray(state.liveGpuResources?.handles) ? state.liveGpuResources.handles : []);

    const gpuHandles = rawHandles.map((h) => ({
      handleId: h.handleId ?? h.id,
      kind: h.kind ?? "resource",
      handleGeneration: Number.isInteger(h.handleGeneration)
        ? h.handleGeneration
        : (Number.isInteger(h.generation) ? h.generation : rendererGeneration),
      frameId,
    }));

    for (let i = 0; i < gpuHandles.length; i += 1) {
      this._heldHandles.set(gpuHandles[i].handleId, gpuHandles[i]);
    }
    for (let i = 0; i < materials.length; i += 1) {
      if (materials[i].materialId !== undefined) {
        this._heldHandles.set(materials[i].materialId, {
          handleId: materials[i].materialId,
          kind: "material",
          handleGeneration: rendererGeneration,
          frameId,
        });
      }
    }

    const snapshotBody = {
      frameId,
      sceneRevision,
      rendererGeneration,
      backend,
      adapterVerbatim,
      adapterClass: adapterInfo.adapterClass,
      isHardware: adapterInfo.isHardware,
      hierarchy,
      materials,
      passes,
      liveGpuResources,
      gpuHandles,
      coherent: true,
    };

    const snapshot = Object.freeze({
      ...snapshotBody,
      snapshotDigest: computeStateDigest(snapshotBody),
    });
    this._lastSnapshot = snapshot;
    return snapshot;
  }

  mutateResource(handle, mutation, runtime = this.runtime) {
    if (!runtime || typeof runtime !== "object") {
      return { ok: false, code: "INVALID_RUNTIME", gpuCallsIssued: 0 };
    }
    const activeGen = Number.isInteger(runtime.generation)
      ? runtime.generation
      : runtime.rendererGeneration;

    let handleObj = handle;
    if (typeof handle === "string") {
      handleObj = this._heldHandles.get(handle) || { handleId: handle, handleGeneration: undefined };
    }
    const handleGeneration = handleObj?.handleGeneration ?? handleObj?.generation;

    if (!Number.isInteger(handleGeneration) || handleGeneration !== activeGen) {
      const refusal = {
        ok: false,
        code: "STALE_GENERATION_HANDLE",
        handleId: handleObj?.handleId ?? handleObj?.id ?? null,
        handleGeneration: handleGeneration ?? null,
        currentGeneration: activeGen ?? null,
        gpuCallsIssued: 0,
      };
      this._refusedMutations.push(refusal);
      return refusal;
    }

    let result = null;
    if (typeof runtime.mutateResource === "function") {
      result = runtime.mutateResource(handleObj, mutation);
    } else if (typeof mutation === "function") {
      result = mutation(handleObj, runtime);
    } else {
      result = { applied: true, mutation: deepClone(mutation) };
    }

    return {
      ok: true,
      code: "OK",
      handleId: handleObj?.handleId ?? handleObj?.id ?? null,
      handleGeneration,
      currentGeneration: activeGen,
      frameId: runtime.frameId ?? runtime.frameCount ?? 0,
      result,
    };
  }

  refreshAfterRestore(runtime = this.runtime) {
    const activeGen = Number.isInteger(runtime?.generation)
      ? runtime.generation
      : runtime?.rendererGeneration;
    let purgedCount = 0;
    for (const [id, entry] of this._heldHandles.entries()) {
      if (entry.handleGeneration !== activeGen) {
        this._heldHandles.delete(id);
        purgedCount += 1;
      }
    }
    const snapshot = this.captureSnapshot(runtime);
    return {
      ok: true,
      purgedStaleHandles: purgedCount,
      rendererGeneration: snapshot.rendererGeneration,
      frameId: snapshot.frameId,
      snapshot,
    };
  }

  get lastSnapshot() {
    return this._lastSnapshot;
  }

  get refusedMutations() {
    return this._refusedMutations.slice();
  }
}

// ============================================================================
// 4. ReplayDiagnosticsEngine (SWB6-087)
// ============================================================================

export class ReplayDiagnosticsEngine {
  constructor(options = {}) {
    this._initialCheckpoint = options.initialCheckpoint ? deepClone(options.initialCheckpoint) : null;
    this._entries = [];
  }

  reset(initialCheckpoint = null) {
    this._initialCheckpoint = initialCheckpoint !== null ? deepClone(initialCheckpoint) : null;
    this._entries = [];
  }

  record(entry) {
    const index = this._entries.length;
    const prevTick = index > 0 ? this._entries[index - 1].tick : -1;
    const tick = Number.isInteger(entry.tick) ? entry.tick : prevTick + 1;
    if (tick < prevTick) {
      throw Object.assign(
        new Error(`Replay tick must be non-decreasing (${tick} < ${prevTick})`),
        { code: "NON_MONOTONIC_REPLAY_TICK" },
      );
    }
    const stateDigest = typeof entry.stateDigest === "string"
      ? entry.stateDigest
      : computeStateDigest(entry.state);
    const revision = Number.isInteger(entry.revision) ? entry.revision : index + 1;
    const item = {
      tick,
      kind: String(entry.kind || "edit"),
      payload: deepClone(entry.payload ?? null),
      revision,
      stateDigest,
    };
    if (entry.frameObservation !== undefined) {
      item.frameObservation = deepClone(entry.frameObservation);
    }
    this._entries.push(item);
    return deepClone(item);
  }

  getLog() {
    return deepClone(this._entries);
  }

  exportBundle() {
    const entries = this.getLog();
    return {
      initialCheckpoint: deepClone(this._initialCheckpoint),
      entries,
      logDigest: computeStateDigest(entries),
    };
  }

  replay(log, applyFn, options = {}) {
    if (typeof applyFn !== "function") {
      throw Object.assign(new Error("ReplayDiagnosticsEngine.replay requires an applyFn"), {
        code: "INVALID_APPLY_FN",
      });
    }
    const entries = Array.isArray(log) ? log : (Array.isArray(log?.entries) ? log.entries : []);
    let state = deepClone(
      options.initialState !== undefined
        ? options.initialState
        : (Array.isArray(log) ? this._initialCheckpoint : log?.initialCheckpoint) ?? {},
    );
    const replayed = [];

    for (let i = 0; i < entries.length; i += 1) {
      const step = entries[i];
      const out = applyFn(state, deepClone(step), i);
      let nextState = state;
      let revision;
      let stateDigest;
      let frameObservation;

      if (out && typeof out === "object" && Object.prototype.hasOwnProperty.call(out, "state")) {
        nextState = out.state;
        revision = Number.isInteger(out.revision) ? out.revision : (nextState?.revision ?? step.revision ?? i + 1);
        stateDigest = typeof out.stateDigest === "string" ? out.stateDigest : computeStateDigest(nextState);
        frameObservation = out.frameObservation;
      } else {
        nextState = out !== undefined ? out : state;
        revision = Number.isInteger(nextState?.revision) ? nextState.revision : (step.revision ?? i + 1);
        stateDigest = computeStateDigest(nextState);
      }
      state = nextState;

      const rec = {
        tick: step.tick,
        kind: step.kind,
        payload: deepClone(step.payload),
        revision,
        stateDigest,
      };
      if (frameObservation !== undefined) {
        rec.frameObservation = deepClone(frameObservation);
      }
      replayed.push(rec);
    }

    const diff = this.diffReplay(entries, replayed);
    return {
      ok: diff.ok,
      replayedLog: replayed,
      finalState: state,
      diff,
    };
  }

  diffReplay(recordedLog, candidateLog) {
    return ReplayDiagnosticsEngine.diffReplay(recordedLog, candidateLog);
  }

  static diffReplay(recordedLog, candidateLog) {
    const rec = Array.isArray(recordedLog) ? recordedLog : (recordedLog?.entries || []);
    const cand = Array.isArray(candidateLog) ? candidateLog : (candidateLog?.entries || []);
    const maxLen = Math.max(rec.length, cand.length);
    const divergences = [];

    for (let i = 0; i < maxLen; i += 1) {
      const a = rec[i];
      const b = cand[i];
      if (!a || !b) {
        divergences.push({
          index: i,
          revision: a?.revision ?? b?.revision ?? null,
          reason: "LENGTH_MISMATCH",
          expected: a ?? null,
          actual: b ?? null,
        });
        continue;
      }
      if (a.revision !== b.revision) {
        divergences.push({
          index: i,
          revision: a.revision,
          reason: "REVISION_MISMATCH",
          expected: { revision: a.revision, stateDigest: a.stateDigest },
          actual: { revision: b.revision, stateDigest: b.stateDigest },
        });
        continue;
      }
      if (a.stateDigest !== b.stateDigest) {
        divergences.push({
          index: i,
          revision: a.revision,
          reason: "STATE_DIGEST_MISMATCH",
          expected: { revision: a.revision, stateDigest: a.stateDigest },
          actual: { revision: b.revision, stateDigest: b.stateDigest },
        });
        continue;
      }
      if (a.frameObservation !== undefined || b.frameObservation !== undefined) {
        const obsA = computeStateDigest(a.frameObservation ?? null);
        const obsB = computeStateDigest(b.frameObservation ?? null);
        if (obsA !== obsB) {
          divergences.push({
            index: i,
            revision: a.revision,
            reason: "FRAME_OBSERVATION_MISMATCH",
            expected: { revision: a.revision, frameObservationDigest: obsA },
            actual: { revision: b.revision, frameObservationDigest: obsB },
          });
        }
      }
    }

    const first = divergences[0] || null;
    return {
      ok: first === null,
      identical: first === null,
      firstDivergenceIndex: first ? first.index : -1,
      firstDivergenceRevision: first ? first.revision : null,
      reason: first ? first.reason : null,
      expected: first ? first.expected : null,
      actual: first ? first.actual : null,
      checkedCount: maxLen,
      divergences,
    };
  }
}

// ============================================================================
// 5. ProvenanceReceiptBuilder & LikeForLikeComparator (SWB6-035, SWB6-036)
// ============================================================================

function toModuleSourceMap(sources) {
  const out = {};
  if (!sources) return out;
  if (sources instanceof Map) {
    for (const [k, v] of sources.entries()) out[String(k)] = v;
    return out;
  }
  for (const key of Object.keys(sources)) {
    out[key] = sources[key];
  }
  return out;
}

function normalizePassList(passes) {
  if (!Array.isArray(passes)) return null;
  const set = new Set();
  for (let i = 0; i < passes.length; i += 1) {
    const p = passes[i];
    if (typeof p === "string") {
      const name = p.trim();
      if (name) set.add(name);
    } else if (p && typeof p === "object" && p.enabled !== false && typeof p.name === "string") {
      const name = p.name.trim();
      if (name) set.add(name);
    }
  }
  return Array.from(set).sort();
}

export class ProvenanceReceiptBuilder {
  static computeModuleDigests(moduleSources) {
    const map = toModuleSourceMap(moduleSources);
    const digests = {};
    const names = Object.keys(map).sort();
    for (let i = 0; i < names.length; i += 1) {
      digests[names[i]] = sha256HexSync(map[names[i]]);
    }
    return digests;
  }

  static computeMedian(values) {
    if (!Array.isArray(values) || values.length === 0) return NaN;
    const nums = values.filter((v) => typeof v === "number" && Number.isFinite(v)).sort((a, b) => a - b);
    if (nums.length === 0) return NaN;
    const mid = nums.length >> 1;
    return nums.length % 2 === 1 ? nums[mid] : (nums[mid - 1] + nums[mid]) * 0.5;
  }

  static build(input = {}) {
    const moduleDigests = input.moduleSources
      ? ProvenanceReceiptBuilder.computeModuleDigests(input.moduleSources)
      : deepClone(input.moduleDigests || {});

    const adapterVerbatim = deepClone(input.adapterVerbatim ?? null);
    const classified = classifyAdapter(adapterVerbatim);
    const adapterClass = input.adapterClass !== undefined ? input.adapterClass : classified.adapterClass;
    const isHardware = input.isHardware !== undefined ? Boolean(input.isHardware) : classified.isHardware;
    const medianFrameTimeMs = Number.isFinite(input.medianFrameTimeMs)
      ? input.medianFrameTimeMs
      : ProvenanceReceiptBuilder.computeMedian(input.frameTimesMs);
    const enabledPasses = Array.isArray(input.enabledPasses)
      ? normalizePassList(input.enabledPasses)
      : [];
    const liveGpuObjectsAfterDispose = normalizeGpuCounts(input.liveGpuObjectsAfterDispose);

    const body = {
      gitTree: typeof input.gitTree === "string" ? input.gitTree.trim() : "",
      moduleDigests,
      adapterVerbatim,
      adapterClass,
      isHardware,
      medianFrameTimeMs,
      enabledPasses,
      liveGpuObjectsAfterDispose,
    };
    if (input.engine !== undefined) body.engine = String(input.engine);
    if (input.sceneId !== undefined) body.sceneId = String(input.sceneId);
    if (input.backend !== undefined) body.backend = String(input.backend);

    return {
      ...body,
      receiptDigest: computeStateDigest(body),
    };
  }

  build(input) {
    return ProvenanceReceiptBuilder.build(input);
  }

  static verifyModuleDigests(receipt, currentSources) {
    const recorded = receipt?.moduleDigests;
    if (!recorded || typeof recorded !== "object") {
      return {
        ok: false,
        code: "MISSING_MODULE_DIGESTS",
        checkedCount: 0,
        mismatches: [{ module: null, reason: "MISSING_MODULE_DIGESTS" }],
      };
    }
    const currentMap = toModuleSourceMap(currentSources);
    const allNames = Array.from(new Set([...Object.keys(recorded), ...Object.keys(currentMap)])).sort();
    const mismatches = [];

    for (let i = 0; i < allNames.length; i += 1) {
      const name = allNames[i];
      const expected = recorded[name];
      const hasCurrent = Object.prototype.hasOwnProperty.call(currentMap, name);
      if (expected === undefined) {
        mismatches.push({ module: name, reason: "UNTRACKED_MODULE", expected: null, actual: sha256HexSync(currentMap[name]) });
        continue;
      }
      if (!hasCurrent) {
        mismatches.push({ module: name, reason: "MISSING_MODULE", expected, actual: null });
        continue;
      }
      const actual = sha256HexSync(currentMap[name]);
      if (actual !== expected) {
        mismatches.push({ module: name, reason: "MODULE_DIGEST_MISMATCH", expected, actual });
      }
    }

    return {
      ok: mismatches.length === 0,
      code: mismatches.length === 0 ? "OK" : "MODULE_DIGEST_MISMATCH",
      checkedCount: allNames.length,
      mismatches,
    };
  }

  verifyModuleDigests(receipt, currentSources) {
    return ProvenanceReceiptBuilder.verifyModuleDigests(receipt, currentSources);
  }

  static validateDisposeHygiene(receiptOrCounts) {
    const raw = receiptOrCounts?.liveGpuObjectsAfterDispose ?? receiptOrCounts;
    if (!raw || typeof raw !== "object") {
      return { ok: false, code: "MISSING_GPU_DISPOSE_COUNTS", totalLeaked: -1, leaked: {} };
    }
    const leaked = {};
    let totalLeaked = 0;
    const keys = new Set([...REQUIRED_GPU_RESOURCE_KEYS, ...Object.keys(raw)]);
    for (const key of keys) {
      if (key === "total" || key === "handles") continue;
      const val = raw[key];
      if (typeof val !== "number" || !Number.isFinite(val) || val < 0) {
        leaked[key] = val;
        totalLeaked += 1;
      } else if (val > 0) {
        leaked[key] = val;
        totalLeaked += val;
      }
    }
    return {
      ok: totalLeaked === 0,
      code: totalLeaked === 0 ? "OK" : "GPU_OBJECT_LEAK",
      totalLeaked,
      leaked,
    };
  }

  validateDisposeHygiene(receiptOrCounts) {
    return ProvenanceReceiptBuilder.validateDisposeHygiene(receiptOrCounts);
  }

  static validateHardwareReceipt(receipt, options = {}) {
    const reasons = [];
    if (!receipt || typeof receipt !== "object") {
      return { ok: false, code: "INVALID_RECEIPT", reasons: ["Receipt must be an object"] };
    }

    if (typeof receipt.gitTree !== "string" || !/^[0-9a-f]{40}([0-9a-f]{24})?$/i.test(receipt.gitTree)) {
      reasons.push("INVALID_GIT_TREE");
    } else if (options.expectedGitTree && receipt.gitTree.toLowerCase() !== options.expectedGitTree.toLowerCase()) {
      reasons.push("GIT_TREE_MISMATCH");
    }

    const classified = classifyAdapter(receipt.adapterVerbatim);
    if (!classified.isHardware) {
      const spoofed = receipt.adapterClass === "hardware" || receipt.isHardware === true;
      return {
        ok: false,
        code: "SOFTWARE_ADAPTER_REJECTED",
        spoofedHardwareClaim: spoofed,
        adapterClass: classified.adapterClass,
        matchedSignature: classified.matchedSignature,
        reasons: [
          ...reasons,
          spoofed ? "SPOOFED_HARDWARE_CLAIM" : "NON_HARDWARE_ADAPTER",
          `matched:${classified.matchedSignature}`,
        ],
      };
    }

    if (receipt.adapterClass !== "hardware" || receipt.isHardware !== true) {
      return {
        ok: false,
        code: "HARDWARE_CLASS_REQUIRED",
        adapterClass: receipt.adapterClass,
        reasons: [...reasons, "RECEIPT_NOT_MARKED_HARDWARE"],
      };
    }

    if (!Number.isFinite(receipt.medianFrameTimeMs) || receipt.medianFrameTimeMs <= 0) {
      reasons.push("INVALID_MEDIAN_FRAME_TIME");
    } else if (Number.isFinite(options.maxMedianFrameTimeMs) && receipt.medianFrameTimeMs > options.maxMedianFrameTimeMs) {
      reasons.push("FRAME_TIME_BUDGET_EXCEEDED");
    }

    const digests = receipt.moduleDigests;
    if (!digests || typeof digests !== "object" || Object.keys(digests).length === 0) {
      reasons.push("EMPTY_MODULE_DIGESTS");
    } else {
      for (const [mod, hex] of Object.entries(digests)) {
        if (typeof hex !== "string" || !/^[0-9a-f]{64}$/i.test(hex)) {
          reasons.push(`INVALID_MODULE_DIGEST:${mod}`);
        }
      }
    }

    if (options.currentSources) {
      const modCheck = ProvenanceReceiptBuilder.verifyModuleDigests(receipt, options.currentSources);
      if (!modCheck.ok) {
        return {
          ok: false,
          code: "MODULE_DIGEST_MISMATCH",
          mismatches: modCheck.mismatches,
          reasons: [...reasons, "MODULE_DIGEST_MISMATCH"],
        };
      }
    }

    if (options.requireZeroLeaks !== false && receipt.liveGpuObjectsAfterDispose !== undefined) {
      const disposeCheck = ProvenanceReceiptBuilder.validateDisposeHygiene(receipt);
      if (!disposeCheck.ok) {
        return {
          ok: false,
          code: "GPU_OBJECT_LEAK",
          disposeHygiene: disposeCheck,
          reasons: [...reasons, "GPU_OBJECT_LEAK"],
        };
      }
    }

    return {
      ok: reasons.length === 0,
      code: reasons.length === 0 ? "OK" : reasons[0],
      adapterClass: classified.adapterClass,
      isHardware: true,
      reasons,
    };
  }

  validateHardwareReceipt(receipt, options) {
    return ProvenanceReceiptBuilder.validateHardwareReceipt(receipt, options);
  }
}

export class LikeForLikeComparator {
  static compareReferenceEngines(leftReceipt, rightReceipt, options = {}) {
    const leftPasses = normalizePassList(leftReceipt?.enabledPasses);
    const rightPasses = normalizePassList(rightReceipt?.enabledPasses);
    if (!leftPasses || !rightPasses) {
      return {
        ok: false,
        code: "MISSING_PASS_MANIFEST",
        onlyInLeft: [],
        onlyInRight: [],
      };
    }

    const leftSet = new Set(leftPasses);
    const rightSet = new Set(rightPasses);
    const onlyInLeft = leftPasses.filter((p) => !rightSet.has(p));
    const onlyInRight = rightPasses.filter((p) => !leftSet.has(p));

    if (onlyInLeft.length > 0 || onlyInRight.length > 0) {
      return {
        ok: false,
        code: "PASS_SET_MISMATCH",
        leftPasses,
        rightPasses,
        onlyInLeft,
        onlyInRight,
      };
    }

    const leftDispose = leftReceipt.liveGpuObjectsAfterDispose !== undefined
      ? ProvenanceReceiptBuilder.validateDisposeHygiene(leftReceipt)
      : { ok: true, code: "OK", totalLeaked: 0, leaked: {} };
    const rightDispose = rightReceipt.liveGpuObjectsAfterDispose !== undefined
      ? ProvenanceReceiptBuilder.validateDisposeHygiene(rightReceipt)
      : { ok: true, code: "OK", totalLeaked: 0, leaked: {} };

    if (options.checkDisposeHygiene !== false && (!leftDispose.ok || !rightDispose.ok)) {
      return {
        ok: false,
        code: "GPU_OBJECT_LEAK",
        leftDispose,
        rightDispose,
      };
    }

    if (options.requireHardware === true) {
      const leftHw = ProvenanceReceiptBuilder.validateHardwareReceipt(leftReceipt);
      if (!leftHw.ok) return { ok: false, code: leftHw.code, side: "left", detail: leftHw };
      const rightHw = ProvenanceReceiptBuilder.validateHardwareReceipt(rightReceipt);
      if (!rightHw.ok) return { ok: false, code: rightHw.code, side: "right", detail: rightHw };
    }

    const leftMedianMs = leftReceipt.medianFrameTimeMs;
    const rightMedianMs = rightReceipt.medianFrameTimeMs;
    const speedupRatio =
      Number.isFinite(leftMedianMs) && leftMedianMs > 0 && Number.isFinite(rightMedianMs)
        ? rightMedianMs / leftMedianMs
        : null;
    const deltaMs =
      Number.isFinite(leftMedianMs) && Number.isFinite(rightMedianMs)
        ? leftMedianMs - rightMedianMs
        : null;

    return {
      ok: true,
      code: "OK",
      matchedPasses: leftPasses,
      leftMedianMs,
      rightMedianMs,
      deltaMs,
      speedupRatio,
      leftDispose,
      rightDispose,
    };
  }

  compareReferenceEngines(leftReceipt, rightReceipt, options) {
    return LikeForLikeComparator.compareReferenceEngines(leftReceipt, rightReceipt, options);
  }
}
