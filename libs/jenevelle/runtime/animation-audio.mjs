// Jenevelle v6 Animation, 256-Joint GPU Skinning, 32-Target Pre-Skinning Morphs,
// Cross-Pass Pose Coherence, and Scene-Bound Spatial Audio Runtime.
// Requirements: SWB6-064 through SWB6-072.
// Strict-CSP & offline file:// compatible (zero eval, zero fetch, zero dynamic import).

import {
  mat4FromTRS,
  mat4Identity,
  mat4Multiply,
  normalMat3FromMat4,
  sha256HexSync,
} from "./math.mjs";

export const V4_CORE_MAX_JOINTS = 256;
export const V6_MAX_MORPH_TARGETS = 32;
export const JOINT_PALETTE_TEXELS_PER_JOINT = 4;
export const JOINT_PALETTE_BYTE_LENGTH = V4_CORE_MAX_JOINTS * 16 * 4; // 16,384 bytes
export const POSE_COHERENCE_PASSES = Object.freeze([
  "color",
  "shadow",
  "prepass",
  "planarReflection",
  "velocity",
  "raycast",
]);

const TWO_PI = Math.PI * 2.0;
const DEG_TO_RAD = Math.PI / 180.0;
const RAD_TO_DEG = 180.0 / Math.PI;
const SPEED_OF_SOUND_MPS = 343.0;
const WOODWORTH_HEAD_RADIUS_M = 0.0875;

function clamp(v, lo, hi) {
  return v < lo ? lo : v > hi ? hi : v;
}

function canonicalFloat(v) {
  if (!Number.isFinite(v)) return 0;
  return Object.is(v, -0) || v === 0 ? 0 : v;
}

// ---------------------------------------------------------------------------
// Typed Refusals
// ---------------------------------------------------------------------------

export class JenevelleRefusalError extends Error {
  constructor(code, message, options = {}) {
    super(message);
    this.name = "JenevelleRefusalError";
    this.code = code;
    this.requirement = options.requirement || null;
    this.details = options.details || null;
    this.refused = true;
    this.ok = false;
  }

  toResult() {
    return {
      ok: false,
      refused: true,
      code: this.code,
      requirement: this.requirement,
      message: this.message,
      details: this.details,
    };
  }
}

export function createRefusal(code, message, options = {}) {
  return {
    ok: false,
    refused: true,
    code,
    requirement: options.requirement || null,
    message,
    details: options.details || null,
  };
}

// ---------------------------------------------------------------------------
// Exact Rational Tick Arithmetic (SWB6-064, SWB6-065)
// ---------------------------------------------------------------------------

function gcdInt(a, b) {
  let x = Math.abs(a);
  let y = Math.abs(b);
  while (y !== 0) {
    const t = x % y;
    x = y;
    y = t;
  }
  return x || 1;
}

export function normalizeRationalTick(tick) {
  if (typeof tick === "number") {
    if (!Number.isFinite(tick)) {
      throw new JenevelleRefusalError(
        "INVALID_RATIONAL_TICK",
        "Tick seconds value must be finite",
        { requirement: "SWB6-064", details: { tick } },
      );
    }
    const den = 1000000;
    const num = Math.round(tick * den);
    const g = gcdInt(num, den);
    return { num: num / g, den: den / g };
  }
  if (!tick || typeof tick !== "object") {
    throw new JenevelleRefusalError(
      "INVALID_RATIONAL_TICK",
      "Rational tick must be an object { num, den }",
      { requirement: "SWB6-064", details: { tick } },
    );
  }
  const rawNum = tick.num;
  const rawDen = tick.den;
  if (
    !Number.isSafeInteger(rawNum) ||
    !Number.isSafeInteger(rawDen) ||
    rawDen <= 0
  ) {
    throw new JenevelleRefusalError(
      "INVALID_RATIONAL_TICK",
      `Invalid rational tick { num: ${rawNum}, den: ${rawDen} }`,
      { requirement: "SWB6-064", details: { num: rawNum, den: rawDen } },
    );
  }
  const g = gcdInt(rawNum, rawDen);
  return { num: rawNum / g, den: rawDen / g };
}

export function rationalTickToSeconds(tick) {
  const norm = normalizeRationalTick(tick);
  return norm.num / norm.den;
}

export function addRationalTicks(a, b) {
  const ra = normalizeRationalTick(a);
  const rb = normalizeRationalTick(b);
  const g = gcdInt(ra.den, rb.den);
  const num = ra.num * (rb.den / g) + rb.num * (ra.den / g);
  const den = (ra.den / g) * rb.den;
  return normalizeRationalTick({ num, den });
}

export function subRationalTicks(a, b) {
  const rb = normalizeRationalTick(b);
  return addRationalTicks(a, { num: -rb.num, den: rb.den });
}

export function compareRationalTicks(a, b) {
  const ra = normalizeRationalTick(a);
  const rb = normalizeRationalTick(b);
  const lhs = ra.num * rb.den;
  const rhs = rb.num * ra.den;
  return lhs < rhs ? -1 : lhs > rhs ? 1 : 0;
}

export function resolveClipKey(clip, index = 0) {
  if (clip && typeof clip.name === "string" && clip.name.trim().length > 0) {
    return clip.name.trim();
  }
  return `clip_${index}`;
}

// ---------------------------------------------------------------------------
// Quaternion & Cubic Hermite Interpolation Helpers (SWB6-064)
// ---------------------------------------------------------------------------

export function quatNormalize(q, out) {
  const dst = out || [0, 0, 0, 1];
  const x = q[0] || 0;
  const y = q[1] || 0;
  const z = q[2] || 0;
  const w = q[3] === undefined ? 1 : q[3];
  const len = Math.hypot(x, y, z, w);
  if (len > 1e-12) {
    const inv = 1.0 / len;
    dst[0] = canonicalFloat(x * inv);
    dst[1] = canonicalFloat(y * inv);
    dst[2] = canonicalFloat(z * inv);
    dst[3] = canonicalFloat(w * inv);
  } else {
    dst[0] = 0;
    dst[1] = 0;
    dst[2] = 0;
    dst[3] = 1;
  }
  return dst;
}

// Shortest-arc quaternion slerp handling antipodal sign flips (dot < 0 -> negate q1).
export function quatSlerp(q0, q1, t, out) {
  const dst = out || [0, 0, 0, 1];
  const a = quatNormalize(q0);
  const b = quatNormalize(q1);

  let bx = b[0];
  let by = b[1];
  let bz = b[2];
  let bw = b[3];

  let dot = a[0] * bx + a[1] * by + a[2] * bz + a[3] * bw;
  if (dot < 0.0) {
    bx = -bx;
    by = -by;
    bz = -bz;
    bw = -bw;
    dot = -dot;
  }

  dot = clamp(dot, 0.0, 1.0);
  const s = clamp(t, 0.0, 1.0);

  if (dot > 0.999995) {
    dst[0] = a[0] + (bx - a[0]) * s;
    dst[1] = a[1] + (by - a[1]) * s;
    dst[2] = a[2] + (bz - a[2]) * s;
    dst[3] = a[3] + (bw - a[3]) * s;
    return quatNormalize(dst, dst);
  }

  const theta = Math.acos(dot);
  const sinTheta = Math.sin(theta);
  const w0 = Math.sin((1.0 - s) * theta) / sinTheta;
  const w1 = Math.sin(s * theta) / sinTheta;

  dst[0] = a[0] * w0 + bx * w1;
  dst[1] = a[1] * w0 + by * w1;
  dst[2] = a[2] * w0 + bz * w1;
  dst[3] = a[3] * w0 + bw * w1;
  return quatNormalize(dst, dst);
}

// glTF 2.0 Appendix C cubic Hermite interpolation across unequal interval dt.
export function evalCubicSpline(v0, outTangent0, v1, inTangent1, dt, s, out) {
  const len = v0.length;
  const dst = out || new Array(len);
  const s2 = s * s;
  const s3 = s2 * s;
  const h00 = 2.0 * s3 - 3.0 * s2 + 1.0;
  const h10 = s3 - 2.0 * s2 + s;
  const h01 = -2.0 * s3 + 3.0 * s2;
  const h11 = s3 - s2;
  for (let i = 0; i < len; i += 1) {
    dst[i] =
      h00 * v0[i] +
      h10 * dt * outTangent0[i] +
      h01 * v1[i] +
      h11 * dt * inTangent1[i];
  }
  return dst;
}

function findKeyframeSpan(times, t) {
  const n = times.length;
  if (n <= 1 || t <= times[0]) return { k0: 0, k1: 0, s: 0, dt: 0, clamped: true };
  if (t >= times[n - 1]) return { k0: n - 1, k1: n - 1, s: 0, dt: 0, clamped: true };

  let lo = 0;
  let hi = n - 2;
  while (lo <= hi) {
    const mid = (lo + hi) >>> 1;
    if (t < times[mid]) {
      hi = mid - 1;
    } else if (t >= times[mid + 1]) {
      lo = mid + 1;
    } else {
      const dt = times[mid + 1] - times[mid];
      const s = dt > 0 ? (t - times[mid]) / dt : 0;
      return { k0: mid, k1: mid + 1, s, dt, clamped: false };
    }
  }
  const k0 = clamp(lo, 0, n - 2);
  const dt = times[k0 + 1] - times[k0];
  const s = dt > 0 ? clamp((t - times[k0]) / dt, 0, 1) : 0;
  return { k0, k1: k0 + 1, s, dt, clamped: false };
}

function channelComponentCount(channel) {
  if (channel.path === "translation" || channel.path === "scale") return 3;
  if (channel.path === "rotation") return 4;
  if (channel.path === "weights") {
    if (Number.isInteger(channel.weightCount) && channel.weightCount > 0) {
      return channel.weightCount;
    }
    const keyCount = channel.times.length;
    const mul = channel.interpolation === "CUBICSPLINE" ? 3 : 1;
    const denom = keyCount * mul;
    return denom > 0 ? Math.max(1, Math.floor(channel.values.length / denom)) : 1;
  }
  throw new JenevelleRefusalError(
    "UNSUPPORTED_CHANNEL_PATH",
    `Unsupported glTF animation channel path: ${channel.path}`,
    { requirement: "SWB6-064", details: { path: channel.path } },
  );
}

function sliceValues(values, offset, count) {
  const out = new Array(count);
  for (let i = 0; i < count; i += 1) {
    out[i] = values[offset + i];
  }
  return out;
}

function cloneNodeTrs(trs) {
  return {
    translation: trs && trs.translation
      ? [trs.translation[0] || 0, trs.translation[1] || 0, trs.translation[2] || 0]
      : [0, 0, 0],
    rotation: trs && trs.rotation
      ? quatNormalize(trs.rotation)
      : [0, 0, 0, 1],
    scale: trs && trs.scale
      ? [trs.scale[0] ?? 1, trs.scale[1] ?? 1, trs.scale[2] ?? 1]
      : [1, 1, 1],
    weights: trs && Array.isArray(trs.weights)
      ? trs.weights.slice()
      : trs && ArrayBuffer.isView(trs.weights)
        ? Array.from(trs.weights)
        : [],
  };
}

// ---------------------------------------------------------------------------
// SWB6-064: AnimationClipSampler
// ---------------------------------------------------------------------------

export class AnimationClipSampler {
  constructor(clip, options = {}) {
    if (!clip || typeof clip !== "object") {
      throw new JenevelleRefusalError(
        "INVALID_ANIMATION_CLIP",
        "AnimationClipSampler requires a clip definition object",
        { requirement: "SWB6-064" },
      );
    }
    this.index = Number.isInteger(options.index) ? options.index : 0;
    this.key = resolveClipKey(clip, this.index);
    this.name = typeof clip.name === "string" ? clip.name : "";
    this.channels = [];
    this.duration = 0;
    this.maxNodeIndex = -1;

    const rawChannels = Array.isArray(clip.channels) ? clip.channels : [];
    for (let i = 0; i < rawChannels.length; i += 1) {
      const ch = rawChannels[i];
      const node = Number.isInteger(ch.node)
        ? ch.node
        : Number.isInteger(ch.targetNode)
          ? ch.targetNode
          : 0;
      const interpolation = (ch.interpolation || "LINEAR").toUpperCase();
      if (
        interpolation !== "STEP" &&
        interpolation !== "LINEAR" &&
        interpolation !== "CUBICSPLINE"
      ) {
        throw new JenevelleRefusalError(
          "UNSUPPORTED_INTERPOLATION",
          `Unsupported interpolation mode: ${interpolation}`,
          { requirement: "SWB6-064", details: { interpolation, channelIndex: i } },
        );
      }
      const times = ArrayBuffer.isView(ch.times)
        ? Float64Array.from(ch.times)
        : Float64Array.from(ch.times || []);
      if (times.length === 0) {
        throw new JenevelleRefusalError(
          "EMPTY_KEYFRAME_TIMES",
          `Animation channel ${i} has no keyframe timestamps`,
          { requirement: "SWB6-064", details: { channelIndex: i } },
        );
      }
      for (let k = 1; k < times.length; k += 1) {
        if (!(times[k] >= times[k - 1])) {
          throw new JenevelleRefusalError(
            "NON_MONOTONIC_KEYFRAMES",
            `Animation channel ${i} timestamps must be non-decreasing`,
            { requirement: "SWB6-064", details: { channelIndex: i, k } },
          );
        }
      }
      const values = ArrayBuffer.isView(ch.values)
        ? Float64Array.from(ch.values)
        : Float64Array.from(ch.values || []);
      const compCount = channelComponentCount({ ...ch, interpolation, times, values });
      const stride = interpolation === "CUBICSPLINE" ? compCount * 3 : compCount;
      if (values.length < times.length * stride) {
        throw new JenevelleRefusalError(
          "TRUNCATED_CHANNEL_VALUES",
          `Animation channel ${i} value count ${values.length} < expected ${times.length * stride}`,
          { requirement: "SWB6-064", details: { channelIndex: i } },
        );
      }
      if (times[times.length - 1] > this.duration) {
        this.duration = times[times.length - 1];
      }
      if (node > this.maxNodeIndex) {
        this.maxNodeIndex = node;
      }
      this.channels.push({
        node,
        path: ch.path,
        interpolation,
        times,
        values,
        compCount,
      });
    }

    if (typeof clip.duration === "number" && clip.duration > this.duration) {
      this.duration = clip.duration;
    }
    this.nodeCount = Number.isInteger(options.nodeCount)
      ? Math.max(options.nodeCount, this.maxNodeIndex + 1)
      : Math.max(0, this.maxNodeIndex + 1);
    this.bindPose = Array.isArray(options.bindPose) ? options.bindPose : null;
  }

  sampleChannelAtSeconds(channel, seconds) {
    const { times, values, interpolation, path, compCount } = channel;
    const span = findKeyframeSpan(times, seconds);

    if (interpolation === "CUBICSPLINE") {
      const stride = compCount * 3;
      if (span.clamped) {
        const val = sliceValues(values, span.k0 * stride + compCount, compCount);
        return path === "rotation" ? quatNormalize(val) : val;
      }
      const v0 = sliceValues(values, span.k0 * stride + compCount, compCount);
      const b0 = sliceValues(values, span.k0 * stride + compCount * 2, compCount);
      const a1 = sliceValues(values, span.k1 * stride, compCount);
      const v1 = sliceValues(values, span.k1 * stride + compCount, compCount);

      if (path === "rotation") {
        // Keep antipodal tangent continuity when consecutive spline quaternions flip hemisphere.
        const dot =
          v0[0] * v1[0] + v0[1] * v1[1] + v0[2] * v1[2] + v0[3] * v1[3];
        if (dot < 0.0) {
          for (let i = 0; i < 4; i += 1) {
            v1[i] = -v1[i];
            a1[i] = -a1[i];
          }
        }
        const raw = evalCubicSpline(v0, b0, v1, a1, span.dt, span.s);
        return quatNormalize(raw);
      }
      return evalCubicSpline(v0, b0, v1, a1, span.dt, span.s);
    }

    if (interpolation === "STEP" || span.clamped) {
      const val = sliceValues(values, span.k0 * compCount, compCount);
      return path === "rotation" ? quatNormalize(val) : val;
    }

    // LINEAR
    const v0 = sliceValues(values, span.k0 * compCount, compCount);
    const v1 = sliceValues(values, span.k1 * compCount, compCount);
    if (path === "rotation") {
      return quatSlerp(v0, v1, span.s);
    }
    const out = new Array(compCount);
    const s = span.s;
    for (let i = 0; i < compCount; i += 1) {
      out[i] = v0[i] + (v1[i] - v0[i]) * s;
    }
    return out;
  }

  sampleAtSeconds(seconds, bindPoseOverride = null) {
    const bind = bindPoseOverride || this.bindPose;
    const totalNodes = Math.max(
      this.nodeCount,
      Array.isArray(bind) ? bind.length : 0,
    );
    const nodes = new Array(totalNodes);
    for (let n = 0; n < totalNodes; n += 1) {
      nodes[n] = cloneNodeTrs(bind ? bind[n] : null);
    }

    for (let i = 0; i < this.channels.length; i += 1) {
      const ch = this.channels[i];
      const sampled = this.sampleChannelAtSeconds(ch, seconds);
      const target = nodes[ch.node];
      if (ch.path === "translation") {
        target.translation = sampled;
      } else if (ch.path === "rotation") {
        target.rotation = sampled;
      } else if (ch.path === "scale") {
        target.scale = sampled;
      } else if (ch.path === "weights") {
        target.weights = sampled;
      }
    }

    const matrices = new Array(totalNodes);
    for (let n = 0; n < totalNodes; n += 1) {
      const nd = nodes[n];
      matrices[n] = mat4FromTRS(nd.translation, nd.rotation, nd.scale);
    }

    return {
      clipKey: this.key,
      seconds,
      duration: this.duration,
      nodes,
      matrices,
    };
  }

  sample(rationalTick, bindPoseOverride = null) {
    const tick = normalizeRationalTick(rationalTick);
    const seconds = tick.num / tick.den;
    const pose = this.sampleAtSeconds(seconds, bindPoseOverride);
    return {
      ...pose,
      tick,
    };
  }
}

// ---------------------------------------------------------------------------
// Canonical Deterministic Pose Serialization (SWB6-065)
// ---------------------------------------------------------------------------

export function serializePoseBytes(pose) {
  const nodes = Array.isArray(pose) ? pose : pose && Array.isArray(pose.nodes) ? pose.nodes : [];
  let totalFloats = 0;
  for (let i = 0; i < nodes.length; i += 1) {
    const wLen = nodes[i] && Array.isArray(nodes[i].weights) ? nodes[i].weights.length : 0;
    totalFloats += 10 + wLen; // 3 translation + 4 rotation + 3 scale + weights
  }
  const buffer = new ArrayBuffer(totalFloats * 4);
  const view = new DataView(buffer);
  let byteOffset = 0;

  for (let i = 0; i < nodes.length; i += 1) {
    const nd = nodes[i] || cloneNodeTrs(null);
    const t = nd.translation || [0, 0, 0];
    const r = quatNormalize(nd.rotation || [0, 0, 0, 1]);
    const s = nd.scale || [1, 1, 1];
    const w = nd.weights || [];

    view.setFloat32(byteOffset, canonicalFloat(t[0]), true); byteOffset += 4;
    view.setFloat32(byteOffset, canonicalFloat(t[1]), true); byteOffset += 4;
    view.setFloat32(byteOffset, canonicalFloat(t[2]), true); byteOffset += 4;

    view.setFloat32(byteOffset, canonicalFloat(r[0]), true); byteOffset += 4;
    view.setFloat32(byteOffset, canonicalFloat(r[1]), true); byteOffset += 4;
    view.setFloat32(byteOffset, canonicalFloat(r[2]), true); byteOffset += 4;
    view.setFloat32(byteOffset, canonicalFloat(r[3]), true); byteOffset += 4;

    view.setFloat32(byteOffset, canonicalFloat(s[0]), true); byteOffset += 4;
    view.setFloat32(byteOffset, canonicalFloat(s[1]), true); byteOffset += 4;
    view.setFloat32(byteOffset, canonicalFloat(s[2]), true); byteOffset += 4;

    for (let k = 0; k < w.length; k += 1) {
      view.setFloat32(byteOffset, canonicalFloat(w[k]), true);
      byteOffset += 4;
    }
  }
  return new Uint8Array(buffer);
}

export function poseDigestHex(pose) {
  return sha256HexSync(serializePoseBytes(pose));
}

// ---------------------------------------------------------------------------
// SWB6-065: AnimationMixer (Loop, Pause, Resume, Seek, Crossfade, State Graph)
// ---------------------------------------------------------------------------

function wrapClipTime(localSeconds, duration, loopMode) {
  if (!(duration > 0)) return 0;
  const mode = (loopMode || "repeat").toLowerCase();
  if (mode === "once") {
    return clamp(localSeconds, 0, duration);
  }
  if (mode === "pingpong") {
    const period = duration * 2.0;
    const m = ((localSeconds % period) + period) % period;
    return m <= duration ? m : period - m;
  }
  // repeat
  const m = ((localSeconds % duration) + duration) % duration;
  return m;
}

function normalizeBlendWeights(entries) {
  const clean = [];
  let sum = 0;
  for (let i = 0; i < entries.length; i += 1) {
    const w = Math.max(0, Number.isFinite(entries[i].weight) ? entries[i].weight : 0);
    if (w > 0) {
      clean.push({ ...entries[i], weight: w });
      sum += w;
    }
  }
  if (clean.length === 0 && entries.length > 0) {
    return [{ ...entries[0], weight: 1.0 }];
  }
  if (clean.length === 0) return [];

  let running = 0;
  for (let i = 0; i < clean.length - 1; i += 1) {
    clean[i].weight = clean[i].weight / sum;
    running += clean[i].weight;
  }
  clean[clean.length - 1].weight = Math.max(0, 1.0 - running);
  return clean;
}

function blendPoses(weightedPoses) {
  const count = weightedPoses.length;
  if (count === 0) return { nodes: [], matrices: [] };
  if (count === 1) {
    const p = weightedPoses[0].pose;
    return {
      nodes: p.nodes.map(cloneNodeTrs),
      matrices: p.matrices.map((m) => new Float32Array(m)),
    };
  }

  let nodeCount = 0;
  for (let i = 0; i < count; i += 1) {
    if (weightedPoses[i].pose.nodes.length > nodeCount) {
      nodeCount = weightedPoses[i].pose.nodes.length;
    }
  }

  const nodes = new Array(nodeCount);
  const matrices = new Array(nodeCount);

  for (let n = 0; n < nodeCount; n += 1) {
    let tx = 0, ty = 0, tz = 0;
    let sx = 0, sy = 0, sz = 0;
    let maxWeights = 0;

    for (let i = 0; i < count; i += 1) {
      const nd = weightedPoses[i].pose.nodes[n] || cloneNodeTrs(null);
      const w = weightedPoses[i].weight;
      tx += nd.translation[0] * w;
      ty += nd.translation[1] * w;
      tz += nd.translation[2] * w;
      sx += nd.scale[0] * w;
      sy += nd.scale[1] * w;
      sz += nd.scale[2] * w;
      if (nd.weights && nd.weights.length > maxWeights) {
        maxWeights = nd.weights.length;
      }
    }

    let blendedQuat;
    if (count === 2) {
      const q0 = (weightedPoses[0].pose.nodes[n] || cloneNodeTrs(null)).rotation;
      const q1 = (weightedPoses[1].pose.nodes[n] || cloneNodeTrs(null)).rotation;
      blendedQuat = quatSlerp(q0, q1, weightedPoses[1].weight);
    } else {
      const refQ = quatNormalize((weightedPoses[0].pose.nodes[n] || cloneNodeTrs(null)).rotation);
      let qx = 0, qy = 0, qz = 0, qw = 0;
      for (let i = 0; i < count; i += 1) {
        const qi = quatNormalize((weightedPoses[i].pose.nodes[n] || cloneNodeTrs(null)).rotation);
        const w = weightedPoses[i].weight;
        const dot =
          refQ[0] * qi[0] + refQ[1] * qi[1] + refQ[2] * qi[2] + refQ[3] * qi[3];
        const sign = dot < 0 ? -1 : 1;
        qx += qi[0] * sign * w;
        qy += qi[1] * sign * w;
        qz += qi[2] * sign * w;
        qw += qi[3] * sign * w;
      }
      blendedQuat = quatNormalize([qx, qy, qz, qw]);
    }

    const morphW = new Array(maxWeights).fill(0);
    for (let i = 0; i < count; i += 1) {
      const nd = weightedPoses[i].pose.nodes[n];
      const w = weightedPoses[i].weight;
      if (nd && nd.weights) {
        for (let k = 0; k < nd.weights.length; k += 1) {
          morphW[k] += nd.weights[k] * w;
        }
      }
    }

    const nodePose = {
      translation: [canonicalFloat(tx), canonicalFloat(ty), canonicalFloat(tz)],
      rotation: blendedQuat,
      scale: [canonicalFloat(sx), canonicalFloat(sy), canonicalFloat(sz)],
      weights: morphW.map(canonicalFloat),
    };
    nodes[n] = nodePose;
    matrices[n] = mat4FromTRS(nodePose.translation, nodePose.rotation, nodePose.scale);
  }

  return { nodes, matrices };
}

export class AnimationMixer {
  constructor(options = {}) {
    this.samplers = new Map();
    this.bindPose = Array.isArray(options.bindPose) ? options.bindPose : null;
    this.nodeCount = Number.isInteger(options.nodeCount)
      ? options.nodeCount
      : this.bindPose
        ? this.bindPose.length
        : 0;

    // Optional declared state-transition graph: Map<fromKey, Set<toKey>>
    this._transitionGraph = null;
    if (options.transitions) {
      this._transitionGraph = new Map();
      if (Array.isArray(options.transitions)) {
        for (let i = 0; i < options.transitions.length; i += 1) {
          const edge = options.transitions[i];
          if (!edge || !edge.from || !edge.to) continue;
          if (!this._transitionGraph.has(edge.from)) {
            this._transitionGraph.set(edge.from, new Set());
          }
          this._transitionGraph.get(edge.from).add(edge.to);
        }
      } else if (typeof options.transitions === "object") {
        for (const [from, targets] of Object.entries(options.transitions)) {
          this._transitionGraph.set(from, new Set(Array.isArray(targets) ? targets : []));
        }
      }
    }

    if (Array.isArray(options.clips)) {
      for (let i = 0; i < options.clips.length; i += 1) {
        this.registerClip(options.clips[i], i);
      }
    } else if (options.clips instanceof Map) {
      let idx = 0;
      for (const [key, clip] of options.clips.entries()) {
        this.registerClip({ ...clip, name: clip.name || key }, idx);
        idx += 1;
      }
    } else if (options.clips && typeof options.clips === "object") {
      let idx = 0;
      for (const [key, clip] of Object.entries(options.clips)) {
        this.registerClip({ ...clip, name: clip.name || key }, idx);
        idx += 1;
      }
    }

    this._activeTrack = null;
    this._crossfade = null;
    this._paused = false;
    this._pausedAtTick = null;
    this._pauseOffset = { num: 0, den: 1 };
    this._currentTick = { num: 0, den: 1 };
    this._defaultLoopMode = options.loopMode || "repeat";

    if (options.initialClip) {
      this.play(options.initialClip, { loop: this._defaultLoopMode });
    }
  }

  registerClip(clip, index = this.samplers.size) {
    const sampler =
      clip instanceof AnimationClipSampler
        ? clip
        : new AnimationClipSampler(clip, {
            index,
            nodeCount: this.nodeCount,
            bindPose: this.bindPose,
          });
    if (sampler.nodeCount > this.nodeCount) {
      this.nodeCount = sampler.nodeCount;
    }
    this.samplers.set(sampler.key, sampler);
    return sampler.key;
  }

  canTransition(fromId, toId) {
    if (!this._transitionGraph) return true;
    if (fromId === toId) return true;
    const allowed = this._transitionGraph.get(fromId);
    return Boolean(allowed && allowed.has(toId));
  }

  play(clipId, options = {}) {
    if (!this.samplers.has(clipId)) {
      return createRefusal(
        "UNKNOWN_CLIP",
        `Animation clip "${clipId}" is not registered`,
        { requirement: "SWB6-065", details: { clipId } },
      );
    }
    const currentId = this._activeTrack ? this._activeTrack.clipKey : null;
    if (
      currentId &&
      currentId !== clipId &&
      !options.force &&
      !this.canTransition(currentId, clipId)
    ) {
      return createRefusal(
        "UNDECLARED_TRANSITION",
        `Transition from "${currentId}" to "${clipId}" is not declared in state graph`,
        { requirement: "SWB6-065", details: { from: currentId, to: clipId } },
      );
    }

    const startTick = normalizeRationalTick(
      options.startTick !== undefined ? options.startTick : this._currentTick,
    );
    const loopMode = options.loop || options.loopMode || this._defaultLoopMode;
    this._activeTrack = {
      clipKey: clipId,
      startTick,
      loopMode,
    };
    this._crossfade = null;
    this._paused = false;
    this._pausedAtTick = null;
    this._pauseOffset = { num: 0, den: 1 };
    return {
      ok: true,
      clipKey: clipId,
      loopMode,
      startTick,
    };
  }

  loop(mode) {
    const norm = (mode || "repeat").toLowerCase();
    if (norm !== "repeat" && norm !== "once" && norm !== "pingpong") {
      return createRefusal(
        "INVALID_LOOP_MODE",
        `Unsupported loop mode "${mode}" (expected repeat, once, or pingpong)`,
        { requirement: "SWB6-065", details: { mode } },
      );
    }
    this._defaultLoopMode = norm;
    if (this._activeTrack) {
      this._activeTrack.loopMode = norm;
    }
    if (this._crossfade) {
      this._crossfade.toLoopMode = norm;
    }
    return { ok: true, loopMode: norm };
  }

  crossfade(fromId, toId, durationTicks, options = {}) {
    if (!this.samplers.has(fromId) || !this.samplers.has(toId)) {
      return createRefusal(
        "UNKNOWN_CLIP",
        `Crossfade clip missing: from="${fromId}", to="${toId}"`,
        { requirement: "SWB6-065", details: { from: fromId, to: toId } },
      );
    }
    if (!this.canTransition(fromId, toId)) {
      return createRefusal(
        "UNDECLARED_TRANSITION",
        `Crossfade transition "${fromId}" -> "${toId}" is not declared in state graph`,
        { requirement: "SWB6-065", details: { from: fromId, to: toId } },
      );
    }
    const dur = normalizeRationalTick(durationTicks);
    if (dur.num <= 0) {
      return createRefusal(
        "INVALID_CROSSFADE_DURATION",
        "Crossfade durationTicks must be strictly positive",
        { requirement: "SWB6-065", details: { durationTicks: dur } },
      );
    }

    const fadeStartTick = normalizeRationalTick(
      options.startTick !== undefined
        ? options.startTick
        : this._effectiveTick(this._currentTick),
    );
    const fromStartTick =
      this._activeTrack && this._activeTrack.clipKey === fromId
        ? this._activeTrack.startTick
        : normalizeRationalTick(options.fromStartTick || { num: 0, den: 1 });
    const fromLoopMode =
      options.fromLoopMode ||
      (this._activeTrack && this._activeTrack.clipKey === fromId
        ? this._activeTrack.loopMode
        : this._defaultLoopMode);
    const toLoopMode = options.toLoopMode || options.loop || this._defaultLoopMode;
    const toStartTick = normalizeRationalTick(
      options.toStartTick !== undefined ? options.toStartTick : fadeStartTick,
    );

    this._crossfade = {
      fromClipKey: fromId,
      toClipKey: toId,
      fromStartTick,
      fromLoopMode,
      toStartTick,
      toLoopMode,
      fadeStartTick,
      durationTicks: dur,
    };
    this._activeTrack = {
      clipKey: toId,
      startTick: toStartTick,
      loopMode: toLoopMode,
    };
    return {
      ok: true,
      from: fromId,
      to: toId,
      fadeStartTick,
      durationTicks: dur,
    };
  }

  pause(atTick) {
    const raw = atTick !== undefined ? normalizeRationalTick(atTick) : this._currentTick;
    if (!this._paused) {
      this._pausedAtTick = this._effectiveTick(raw);
      this._paused = true;
    }
    this._currentTick = raw;
    return { ok: true, paused: true, pausedAtTick: this._pausedAtTick };
  }

  resume(atTick) {
    const raw = atTick !== undefined ? normalizeRationalTick(atTick) : this._currentTick;
    if (this._paused) {
      const anchor = this._pausedAtTick || raw;
      this._pauseOffset = subRationalTicks(raw, anchor);
      this._paused = false;
      this._pausedAtTick = null;
    }
    this._currentTick = raw;
    return { ok: true, paused: false, tick: raw };
  }

  seek(rationalTick) {
    const target = normalizeRationalTick(rationalTick);
    this._currentTick = target;
    this._pauseOffset = { num: 0, den: 1 };
    if (this._paused) {
      this._pausedAtTick = target;
    }
    return this.evaluate(target);
  }

  _effectiveTick(rawTick) {
    if (this._paused && this._pausedAtTick) {
      return this._pausedAtTick;
    }
    return subRationalTicks(rawTick, this._pauseOffset);
  }

  evaluate(rationalTick) {
    const rawTick =
      rationalTick !== undefined
        ? normalizeRationalTick(rationalTick)
        : this._currentTick;
    this._currentTick = rawTick;
    const effectiveTick = this._effectiveTick(rawTick);
    const effSec = effectiveTick.num / effectiveTick.den;

    let rawEntries = [];
    if (this._crossfade) {
      const cf = this._crossfade;
      const elapsedTick = subRationalTicks(effectiveTick, cf.fadeStartTick);
      const elapsedSec = elapsedTick.num / elapsedTick.den;
      const durSec = cf.durationTicks.num / cf.durationTicks.den;
      const alpha = clamp(elapsedSec / durSec, 0.0, 1.0);
      const wFrom = 1.0 - alpha;
      const wTo = alpha;

      if (wFrom > 0) {
        rawEntries.push({
          clipKey: cf.fromClipKey,
          startTick: cf.fromStartTick,
          loopMode: cf.fromLoopMode,
          weight: wFrom,
        });
      }
      if (wTo > 0) {
        rawEntries.push({
          clipKey: cf.toClipKey,
          startTick: cf.toStartTick,
          loopMode: cf.toLoopMode,
          weight: wTo,
        });
      }
    } else if (this._activeTrack) {
      rawEntries.push({
        clipKey: this._activeTrack.clipKey,
        startTick: this._activeTrack.startTick,
        loopMode: this._activeTrack.loopMode,
        weight: 1.0,
      });
    }

    const normalized = normalizeBlendWeights(rawEntries);
    let weightSum = 0;
    const weightedPoses = [];
    const activeWeights = [];

    for (let i = 0; i < normalized.length; i += 1) {
      const entry = normalized[i];
      const sampler = this.samplers.get(entry.clipKey);
      const relTick = subRationalTicks(effectiveTick, entry.startTick);
      const relSec = relTick.num / relTick.den;
      const wrappedSec = wrapClipTime(relSec, sampler.duration, entry.loopMode);
      const sampled = sampler.sampleAtSeconds(wrappedSec, this.bindPose);
      weightedPoses.push({ weight: entry.weight, pose: sampled });
      activeWeights.push({
        clipKey: entry.clipKey,
        weight: entry.weight,
        localSeconds: wrappedSec,
      });
      weightSum += entry.weight;
    }

    const blended = blendPoses(weightedPoses);
    const poseBytes = serializePoseBytes(blended.nodes);
    const poseDigest = sha256HexSync(poseBytes);

    return {
      ok: true,
      tick: rawTick,
      effectiveTick,
      effectiveSeconds: effSec,
      paused: this._paused,
      activeWeights,
      weightSum,
      nodes: blended.nodes,
      matrices: blended.matrices,
      poseBytes,
      poseDigest,
    };
  }
}

// ---------------------------------------------------------------------------
// SWB6-066 & SWB6-067: SkinningRig (256-Joint Palette + Inverse-Transpose Normal)
// ---------------------------------------------------------------------------

export class SkinningRig {
  constructor(options = {}) {
    const maxJoints = Number.isInteger(options.maxJoints)
      ? options.maxJoints
      : V4_CORE_MAX_JOINTS;
    if (maxJoints < 1 || maxJoints > V4_CORE_MAX_JOINTS) {
      throw new JenevelleRefusalError(
        "JOINT_LIMIT_EXCEEDED",
        `Configured maxJoints ${maxJoints} exceeds V4_CORE_MAX_JOINTS (${V4_CORE_MAX_JOINTS})`,
        { requirement: "SWB6-066", details: { maxJoints, limit: V4_CORE_MAX_JOINTS } },
      );
    }

    const jointCount = Number.isInteger(options.jointCount)
      ? options.jointCount
      : Array.isArray(options.inverseBindMatrices)
        ? options.inverseBindMatrices.length
        : options.inverseBindMatrices && ArrayBuffer.isView(options.inverseBindMatrices)
          ? Math.floor(options.inverseBindMatrices.length / 16)
          : 0;

    if (!Number.isInteger(jointCount) || jointCount < 0) {
      throw new JenevelleRefusalError(
        "INVALID_JOINT_COUNT",
        `Invalid jointCount: ${jointCount}`,
        { requirement: "SWB6-066", details: { jointCount } },
      );
    }
    if (jointCount > maxJoints) {
      throw new JenevelleRefusalError(
        "JOINT_LIMIT_EXCEEDED",
        `Rig jointCount (${jointCount}) exceeds declared joint limit (${maxJoints})`,
        { requirement: "SWB6-066", details: { jointCount, maxJoints } },
      );
    }

    this.maxJoints = maxJoints;
    this.jointCount = jointCount;
    this.jointNodeIndices = Array.isArray(options.jointNodeIndices)
      ? options.jointNodeIndices.slice()
      : null;

    this.inverseBindMatrices = new Float32Array(jointCount * 16);
    const ibmSrc = options.inverseBindMatrices;
    for (let j = 0; j < jointCount; j += 1) {
      const dstOff = j * 16;
      if (Array.isArray(ibmSrc) && Array.isArray(ibmSrc[j]) || (Array.isArray(ibmSrc) && ArrayBuffer.isView(ibmSrc[j]))) {
        const mat = ibmSrc[j];
        for (let k = 0; k < 16; k += 1) {
          if (!Number.isFinite(mat[k])) {
            throw new JenevelleRefusalError(
              "INVALID_INVERSE_BIND_MATRIX",
              `Non-finite entry in inverseBindMatrix[${j}][${k}]`,
              { requirement: "SWB6-066", details: { joint: j, entry: k } },
            );
          }
          this.inverseBindMatrices[dstOff + k] = mat[k];
        }
      } else if (ibmSrc && ArrayBuffer.isView(ibmSrc) && ibmSrc.length >= (j + 1) * 16) {
        for (let k = 0; k < 16; k += 1) {
          const val = ibmSrc[dstOff + k];
          if (!Number.isFinite(val)) {
            throw new JenevelleRefusalError(
              "INVALID_INVERSE_BIND_MATRIX",
              `Non-finite entry in inverseBindMatrices at joint ${j}`,
              { requirement: "SWB6-066", details: { joint: j, entry: k } },
            );
          }
          this.inverseBindMatrices[dstOff + k] = val;
        }
      } else {
        const id = mat4Identity();
        this.inverseBindMatrices.set(id, dstOff);
      }
    }

    // RGBA32F palette buffer: V4_CORE_MAX_JOINTS * 4 RGBA texels = 4096 floats = 16,384 bytes.
    this.paletteFloat32 = new Float32Array(V4_CORE_MAX_JOINTS * 16);
    this.resetPaletteToIdentity();
  }

  static admit(options = {}) {
    try {
      const rig = new SkinningRig(options);
      if (options.vertexJoints) {
        const check = rig.validateVertexJoints(options.vertexJoints, options.vertexWeights);
        if (!check.ok) return check;
      }
      return { ok: true, refused: false, rig };
    } catch (err) {
      if (err instanceof JenevelleRefusalError) {
        return err.toResult();
      }
      throw err;
    }
  }

  resetPaletteToIdentity() {
    const id = mat4Identity();
    for (let j = 0; j < V4_CORE_MAX_JOINTS; j += 1) {
      this.paletteFloat32.set(id, j * 16);
    }
  }

  validateVertexJoints(joints, weights = null) {
    if (!joints || joints.length === 0) {
      return { ok: true, refused: false, vertexCount: 0, maxJointIndex: -1 };
    }
    if (joints.length % 4 !== 0) {
      return createRefusal(
        "INVALID_VERTEX_JOINTS_LENGTH",
        `Vertex joint attribute length (${joints.length}) must be a multiple of 4`,
        { requirement: "SWB6-066", details: { length: joints.length } },
      );
    }
    const vertexCount = joints.length / 4;
    let maxJointIndex = -1;
    for (let v = 0; v < vertexCount; v += 1) {
      const base = v * 4;
      for (let slot = 0; slot < 4; slot += 1) {
        const jIdx = joints[base + slot];
        if (!Number.isInteger(jIdx) || jIdx < 0 || jIdx >= this.jointCount || jIdx >= this.maxJoints) {
          return createRefusal(
            "JOINT_INDEX_OUT_OF_RANGE",
            `Vertex ${v} influence ${slot} references out-of-range joint index ${jIdx} (jointCount=${this.jointCount}, limit=${this.maxJoints})`,
            {
              requirement: "SWB6-066",
              details: {
                vertexIndex: v,
                influenceSlot: slot,
                jointIndex: jIdx,
                jointCount: this.jointCount,
                maxJoints: this.maxJoints,
              },
            },
          );
        }
        if (jIdx > maxJointIndex) maxJointIndex = jIdx;
        if (weights) {
          const w = weights[base + slot];
          if (!Number.isFinite(w)) {
            return createRefusal(
              "INVALID_SKIN_WEIGHT",
              `Vertex ${v} influence ${slot} has non-finite weight`,
              { requirement: "SWB6-066", details: { vertexIndex: v, influenceSlot: slot } },
            );
          }
        }
      }
    }
    return { ok: true, refused: false, vertexCount, maxJointIndex };
  }

  computeJointPalette(worldJointMatrices, meshWorldInverse = null) {
    if (!worldJointMatrices) {
      throw new JenevelleRefusalError(
        "MISSING_JOINT_MATRICES",
        "worldJointMatrices is required to compute skinning palette",
        { requirement: "SWB6-066" },
      );
    }
    const isFlat = ArrayBuffer.isView(worldJointMatrices);
    const providedCount = isFlat
      ? Math.floor(worldJointMatrices.length / 16)
      : worldJointMatrices.length;

    if (providedCount > this.maxJoints) {
      throw new JenevelleRefusalError(
        "JOINT_LIMIT_EXCEEDED",
        `Provided world joint count (${providedCount}) exceeds limit (${this.maxJoints})`,
        { requirement: "SWB6-066", details: { providedCount, maxJoints: this.maxJoints } },
      );
    }
    if (providedCount < this.jointCount) {
      throw new JenevelleRefusalError(
        "MISSING_JOINT_MATRICES",
        `Provided world joint count (${providedCount}) < rig jointCount (${this.jointCount})`,
        { requirement: "SWB6-066", details: { providedCount, jointCount: this.jointCount } },
      );
    }

    const tmpJoint = new Float32Array(16);
    const tmpSkin = new Float32Array(16);
    const ibmSlice = new Float32Array(16);
    const id = mat4Identity();

    for (let j = 0; j < this.jointCount; j += 1) {
      const off = j * 16;
      const worldJ = isFlat
        ? worldJointMatrices.subarray(off, off + 16)
        : worldJointMatrices[j];
      for (let k = 0; k < 16; k += 1) {
        ibmSlice[k] = this.inverseBindMatrices[off + k];
      }
      if (meshWorldInverse) {
        mat4Multiply(meshWorldInverse, worldJ, tmpJoint);
        mat4Multiply(tmpJoint, ibmSlice, tmpSkin);
      } else {
        mat4Multiply(worldJ, ibmSlice, tmpSkin);
      }
      this.paletteFloat32.set(tmpSkin, off);
    }
    for (let j = this.jointCount; j < V4_CORE_MAX_JOINTS; j += 1) {
      this.paletteFloat32.set(id, j * 16);
    }

    return {
      paletteFloat32: this.paletteFloat32,
      paletteBytes: new Uint8Array(
        this.paletteFloat32.buffer,
        this.paletteFloat32.byteOffset,
        this.paletteFloat32.byteLength,
      ),
      width: JOINT_PALETTE_TEXELS_PER_JOINT,
      height: V4_CORE_MAX_JOINTS,
      format: "RGBA32F",
      byteLength: this.paletteFloat32.byteLength,
      jointCount: this.jointCount,
    };
  }

  uploadPaletteToWebGL2(gl, texture, vertexJoints = null) {
    if (vertexJoints) {
      const check = this.validateVertexJoints(vertexJoints);
      if (!check.ok) {
        throw new JenevelleRefusalError(check.code, check.message, {
          requirement: check.requirement,
          details: check.details,
        });
      }
    }
    gl.bindTexture(gl.TEXTURE_2D, texture);
    gl.texImage2D(
      gl.TEXTURE_2D,
      0,
      gl.RGBA32F,
      JOINT_PALETTE_TEXELS_PER_JOINT,
      V4_CORE_MAX_JOINTS,
      0,
      gl.RGBA,
      gl.FLOAT,
      this.paletteFloat32,
    );
    return { ok: true, byteLength: this.paletteFloat32.byteLength };
  }

  uploadPaletteToWebGPU(queue, buffer, vertexJoints = null) {
    if (vertexJoints) {
      const check = this.validateVertexJoints(vertexJoints);
      if (!check.ok) {
        throw new JenevelleRefusalError(check.code, check.message, {
          requirement: check.requirement,
          details: check.details,
        });
      }
    }
    queue.writeBuffer(buffer, 0, this.paletteFloat32);
    return { ok: true, byteLength: this.paletteFloat32.byteLength };
  }

  // CPU Reference Skinning Oracle (SWB6-066 & SWB6-067)
  // Uses exact inverse-transpose upper-3x3 normal/tangent skinning by default.
  skinMesh(mesh, options = {}) {
    const positions = mesh.positions;
    const normals = mesh.normals || null;
    const tangents = mesh.tangents || null;
    const joints = mesh.joints;
    const weights = mesh.weights;
    const rawNormalMutant = Boolean(options.rawNormalMutant);

    const validation = this.validateVertexJoints(joints, weights);
    if (!validation.ok) {
      throw new JenevelleRefusalError(validation.code, validation.message, {
        requirement: validation.requirement,
        details: validation.details,
      });
    }

    const vertexCount = Math.floor(positions.length / 3);
    const outPositions = new Float32Array(vertexCount * 3);
    const outNormals = normals ? new Float32Array(vertexCount * 3) : null;
    const tangentStride = tangents && tangents.length === vertexCount * 4 ? 4 : 3;
    const outTangents = tangents ? new Float32Array(vertexCount * tangentStride) : null;

    const skinM = new Float32Array(16);
    const skinNrm = new Float32Array(9);
    const pal = this.paletteFloat32;

    for (let v = 0; v < vertexCount; v += 1) {
      const jBase = v * 4;
      const j0 = joints[jBase] * 16;
      const j1 = joints[jBase + 1] * 16;
      const j2 = joints[jBase + 2] * 16;
      const j3 = joints[jBase + 3] * 16;
      const w0 = weights[jBase];
      const w1 = weights[jBase + 1];
      const w2 = weights[jBase + 2];
      const w3 = weights[jBase + 3];

      for (let k = 0; k < 16; k += 1) {
        skinM[k] =
          pal[j0 + k] * w0 +
          pal[j1 + k] * w1 +
          pal[j2 + k] * w2 +
          pal[j3 + k] * w3;
      }

      const pBase = v * 3;
      const px = positions[pBase];
      const py = positions[pBase + 1];
      const pz = positions[pBase + 2];

      outPositions[pBase] =
        skinM[0] * px + skinM[4] * py + skinM[8] * pz + skinM[12];
      outPositions[pBase + 1] =
        skinM[1] * px + skinM[5] * py + skinM[9] * pz + skinM[13];
      outPositions[pBase + 2] =
        skinM[2] * px + skinM[6] * py + skinM[10] * pz + skinM[14];

      if (normals || tangents) {
        if (rawNormalMutant) {
          skinNrm[0] = skinM[0]; skinNrm[1] = skinM[1]; skinNrm[2] = skinM[2];
          skinNrm[3] = skinM[4]; skinNrm[4] = skinM[5]; skinNrm[5] = skinM[6];
          skinNrm[6] = skinM[8]; skinNrm[7] = skinM[9]; skinNrm[8] = skinM[10];
        } else {
          normalMat3FromMat4(skinM, skinNrm);
        }

        if (normals) {
          const nx = normals[pBase];
          const ny = normals[pBase + 1];
          const nz = normals[pBase + 2];
          let rx = skinNrm[0] * nx + skinNrm[3] * ny + skinNrm[6] * nz;
          let ry = skinNrm[1] * nx + skinNrm[4] * ny + skinNrm[7] * nz;
          let rz = skinNrm[2] * nx + skinNrm[5] * ny + skinNrm[8] * nz;
          const len = Math.hypot(rx, ry, rz);
          if (len > 1e-8) {
            rx /= len; ry /= len; rz /= len;
          } else {
            rx = 0; ry = 1; rz = 0;
          }
          outNormals[pBase] = rx;
          outNormals[pBase + 1] = ry;
          outNormals[pBase + 2] = rz;
        }

        if (tangents) {
          const tBase = v * tangentStride;
          const tx = tangents[tBase];
          const ty = tangents[tBase + 1];
          const tz = tangents[tBase + 2];
          let rx = skinNrm[0] * tx + skinNrm[3] * ty + skinNrm[6] * tz;
          let ry = skinNrm[1] * tx + skinNrm[4] * ty + skinNrm[7] * tz;
          let rz = skinNrm[2] * tx + skinNrm[5] * ty + skinNrm[8] * tz;
          const len = Math.hypot(rx, ry, rz);
          if (len > 1e-8) {
            rx /= len; ry /= len; rz /= len;
          } else {
            rx = 1; ry = 0; rz = 0;
          }
          outTangents[tBase] = rx;
          outTangents[tBase + 1] = ry;
          outTangents[tBase + 2] = rz;
          if (tangentStride === 4) {
            outTangents[tBase + 3] = tangents[tBase + 3];
          }
        }
      }
    }

    return {
      positions: outPositions,
      normals: outNormals,
      tangents: outTangents,
      vertexCount,
      rawNormalMutant,
    };
  }
}

// ---------------------------------------------------------------------------
// SWB6-068: MorphTargetSet (32-Target Pre-Skinning Morph Atlas + CPU Oracle)
// ---------------------------------------------------------------------------

export class MorphTargetSet {
  constructor(options = {}) {
    const vertexCount = Number.isInteger(options.vertexCount) ? options.vertexCount : 0;
    const targets = Array.isArray(options.targets) ? options.targets : [];
    const maxTargets = Number.isInteger(options.maxTargets)
      ? options.maxTargets
      : V6_MAX_MORPH_TARGETS;

    if (maxTargets < 1 || maxTargets > V6_MAX_MORPH_TARGETS) {
      throw new JenevelleRefusalError(
        "MORPH_TARGET_LIMIT_EXCEEDED",
        `maxTargets (${maxTargets}) exceeds V6_MAX_MORPH_TARGETS (${V6_MAX_MORPH_TARGETS})`,
        { requirement: "SWB6-068", details: { maxTargets, limit: V6_MAX_MORPH_TARGETS } },
      );
    }
    if (targets.length > maxTargets) {
      throw new JenevelleRefusalError(
        "MORPH_TARGET_LIMIT_EXCEEDED",
        `Morph target count (${targets.length}) exceeds declared limit (${maxTargets})`,
        { requirement: "SWB6-068", details: { targetCount: targets.length, maxTargets } },
      );
    }
    if (vertexCount < 0) {
      throw new JenevelleRefusalError(
        "INVALID_VERTEX_COUNT",
        `Invalid vertexCount (${vertexCount})`,
        { requirement: "SWB6-068", details: { vertexCount } },
      );
    }

    this.maxTargets = maxTargets;
    this.vertexCount = vertexCount;
    this.targetCount = targets.length;
    this.weights = new Float32Array(V6_MAX_MORPH_TARGETS);

    this.targets = new Array(this.targetCount);
    for (let t = 0; t < this.targetCount; t += 1) {
      const src = targets[t] || {};
      const pos = new Float32Array(vertexCount * 3);
      const nrm = new Float32Array(vertexCount * 3);
      const tan = new Float32Array(vertexCount * 3);

      if (src.positions) {
        pos.set(src.positions.subarray ? src.positions.subarray(0, vertexCount * 3) : src.positions.slice(0, vertexCount * 3));
      }
      if (src.normals) {
        nrm.set(src.normals.subarray ? src.normals.subarray(0, vertexCount * 3) : src.normals.slice(0, vertexCount * 3));
      }
      if (src.tangents) {
        if (src.tangents.length === vertexCount * 4) {
          for (let v = 0; v < vertexCount; v += 1) {
            tan[v * 3] = src.tangents[v * 4];
            tan[v * 3 + 1] = src.tangents[v * 4 + 1];
            tan[v * 3 + 2] = src.tangents[v * 4 + 2];
          }
        } else {
          tan.set(src.tangents.subarray ? src.tangents.subarray(0, vertexCount * 3) : src.tangents.slice(0, vertexCount * 3));
        }
      }
      this.targets[t] = {
        name: typeof src.name === "string" ? src.name : `target_${t}`,
        positions: pos,
        normals: nrm,
        tangents: tan,
      };
    }

    if (options.weights) {
      this.setWeights(options.weights);
    }
  }

  static admit(options = {}) {
    try {
      const morphSet = new MorphTargetSet(options);
      return { ok: true, refused: false, morphSet };
    } catch (err) {
      if (err instanceof JenevelleRefusalError) {
        return err.toResult();
      }
      throw err;
    }
  }

  setWeight(index, value) {
    if (!Number.isInteger(index) || index < 0 || index >= this.maxTargets) {
      return createRefusal(
        "MORPH_TARGET_INDEX_OUT_OF_RANGE",
        `Morph target index ${index} out of range [0, ${this.maxTargets - 1}]`,
        { requirement: "SWB6-068", details: { index, maxTargets: this.maxTargets } },
      );
    }
    this.weights[index] = Number.isFinite(value) ? value : 0;
    return { ok: true, index, weight: this.weights[index] };
  }

  setWeights(weightsArray) {
    this.weights.fill(0);
    if (!weightsArray) return { ok: true };
    if (weightsArray.length > this.maxTargets) {
      return createRefusal(
        "MORPH_TARGET_LIMIT_EXCEEDED",
        `Morph weight count (${weightsArray.length}) exceeds limit (${this.maxTargets})`,
        { requirement: "SWB6-068", details: { count: weightsArray.length, maxTargets: this.maxTargets } },
      );
    }
    for (let i = 0; i < weightsArray.length; i += 1) {
      this.weights[i] = Number.isFinite(weightsArray[i]) ? weightsArray[i] : 0;
    }
    return { ok: true, count: weightsArray.length };
  }

  packWeightsUniform() {
    return new Float32Array(this.weights);
  }

  // Matches v6_production_shaders.mbt GLSL layout:
  // RGBA32F texture width = vertexCount, height = targetCount * 3
  // row mt*3 + 0: position delta, +1: normal delta, +2: tangent delta.
  packDeltaAtlasWebGL2() {
    const width = Math.max(1, this.vertexCount);
    const height = Math.max(1, this.targetCount * 3);
    const data = new Float32Array(width * height * 4);

    for (let mt = 0; mt < this.targetCount; mt += 1) {
      const target = this.targets[mt];
      const posRowOff = (mt * 3) * width * 4;
      const nrmRowOff = (mt * 3 + 1) * width * 4;
      const tanRowOff = (mt * 3 + 2) * width * 4;

      for (let v = 0; v < this.vertexCount; v += 1) {
        const s = v * 3;
        const d = v * 4;
        data[posRowOff + d] = target.positions[s];
        data[posRowOff + d + 1] = target.positions[s + 1];
        data[posRowOff + d + 2] = target.positions[s + 2];
        data[posRowOff + d + 3] = 0;

        data[nrmRowOff + d] = target.normals[s];
        data[nrmRowOff + d + 1] = target.normals[s + 1];
        data[nrmRowOff + d + 2] = target.normals[s + 2];
        data[nrmRowOff + d + 3] = 0;

        data[tanRowOff + d] = target.tangents[s];
        data[tanRowOff + d + 1] = target.tangents[s + 1];
        data[tanRowOff + d + 2] = target.tangents[s + 2];
        data[tanRowOff + d + 3] = 0;
      }
    }

    return {
      data,
      bytes: new Uint8Array(data.buffer, data.byteOffset, data.byteLength),
      width,
      height,
      format: "RGBA32F",
      targetCount: this.targetCount,
      vertexCount: this.vertexCount,
      byteLength: data.byteLength,
    };
  }

  // Matches v6_production_shaders.mbt WGSL storage buffer layout:
  // base_idx = (mt * vertexCount + vid) * 3 (vec4 units: pos, nrm, tan).
  packDeltaStorageWebGPU() {
    const vStride = Math.max(1, this.vertexCount);
    const vec4Count = Math.max(1, this.targetCount * vStride * 3);
    const data = new Float32Array(vec4Count * 4);

    for (let mt = 0; mt < this.targetCount; mt += 1) {
      const target = this.targets[mt];
      for (let v = 0; v < this.vertexCount; v += 1) {
        const s = v * 3;
        const baseFloat = (mt * vStride + v) * 3 * 4;
        data[baseFloat] = target.positions[s];
        data[baseFloat + 1] = target.positions[s + 1];
        data[baseFloat + 2] = target.positions[s + 2];
        data[baseFloat + 3] = 0;

        data[baseFloat + 4] = target.normals[s];
        data[baseFloat + 5] = target.normals[s + 1];
        data[baseFloat + 6] = target.normals[s + 2];
        data[baseFloat + 7] = 0;

        data[baseFloat + 8] = target.tangents[s];
        data[baseFloat + 9] = target.tangents[s + 1];
        data[baseFloat + 10] = target.tangents[s + 2];
        data[baseFloat + 11] = 0;
      }
    }

    return {
      data,
      bytes: new Uint8Array(data.buffer, data.byteOffset, data.byteLength),
      vertexStride: vStride,
      targetCount: this.targetCount,
      vertexCount: this.vertexCount,
      byteLength: data.byteLength,
    };
  }

  // CPU Reference Morph Oracle (executes BEFORE skeletal skinning!)
  applyMorphs(baseMesh, weightsOverride = null, options = {}) {
    const ignoreMorphMutant = Boolean(options.ignoreMorphMutant);
    const normalizeOutput = options.normalizeOutput !== false;
    const weights = weightsOverride || this.weights;

    const basePos = baseMesh.positions;
    const baseNrm = baseMesh.normals || null;
    const baseTan = baseMesh.tangents || null;
    const vertexCount = Math.floor(basePos.length / 3);

    const outPositions = new Float32Array(basePos);
    const outNormals = baseNrm ? new Float32Array(baseNrm) : null;
    const tangentStride = baseTan && baseTan.length === vertexCount * 4 ? 4 : 3;
    const outTangents = baseTan ? new Float32Array(baseTan) : null;

    if (!ignoreMorphMutant) {
      const limit = Math.min(this.targetCount, weights.length, this.maxTargets);
      for (let mt = 0; mt < limit; mt += 1) {
        const w = weights[mt];
        if (!(Math.abs(w) > 1e-6)) continue;
        const target = this.targets[mt];
        for (let v = 0; v < vertexCount; v += 1) {
          const p = v * 3;
          outPositions[p] += target.positions[p] * w;
          outPositions[p + 1] += target.positions[p + 1] * w;
          outPositions[p + 2] += target.positions[p + 2] * w;

          if (outNormals) {
            outNormals[p] += target.normals[p] * w;
            outNormals[p + 1] += target.normals[p + 1] * w;
            outNormals[p + 2] += target.normals[p + 2] * w;
          }
          if (outTangents) {
            const tOff = v * tangentStride;
            outTangents[tOff] += target.tangents[p] * w;
            outTangents[tOff + 1] += target.tangents[p + 1] * w;
            outTangents[tOff + 2] += target.tangents[p + 2] * w;
          }
        }
      }
    }

    if (normalizeOutput) {
      if (outNormals) {
        for (let v = 0; v < vertexCount; v += 1) {
          const p = v * 3;
          const len = Math.hypot(outNormals[p], outNormals[p + 1], outNormals[p + 2]);
          if (len > 1e-8) {
            outNormals[p] /= len;
            outNormals[p + 1] /= len;
            outNormals[p + 2] /= len;
          }
        }
      }
      if (outTangents) {
        for (let v = 0; v < vertexCount; v += 1) {
          const tOff = v * tangentStride;
          const len = Math.hypot(
            outTangents[tOff],
            outTangents[tOff + 1],
            outTangents[tOff + 2],
          );
          if (len > 1e-8) {
            outTangents[tOff] /= len;
            outTangents[tOff + 1] /= len;
            outTangents[tOff + 2] /= len;
          }
        }
      }
    }

    return {
      positions: outPositions,
      normals: outNormals,
      tangents: outTangents,
      vertexCount,
      order: "morph",
    };
  }
}

// Combined Pre-Skinning Morph -> Skeletal Skinning CPU Oracle (SWB6-066..068)
export function deformMorphThenSkin({
  baseMesh,
  morphSet = null,
  morphWeights = null,
  skinRig = null,
  modelMatrix = null,
  rawNormalMutant = false,
  ignoreMorphMutant = false,
}) {
  let working = {
    positions: new Float32Array(baseMesh.positions),
    normals: baseMesh.normals ? new Float32Array(baseMesh.normals) : null,
    tangents: baseMesh.tangents ? new Float32Array(baseMesh.tangents) : null,
    joints: baseMesh.joints || null,
    weights: baseMesh.weights || null,
  };

  if (morphSet) {
    // Accumulate morph deltas BEFORE skinning (do not prematurely normalize before skinning,
    // matching v6_production_shaders.mbt; normalize after skinning or if unskinned).
    const morphed = morphSet.applyMorphs(working, morphWeights, {
      ignoreMorphMutant,
      normalizeOutput: !skinRig,
    });
    working.positions = morphed.positions;
    working.normals = morphed.normals;
    working.tangents = morphed.tangents;
  }

  if (skinRig) {
    const skinned = skinRig.skinMesh(working, { rawNormalMutant });
    working.positions = skinned.positions;
    working.normals = skinned.normals;
    working.tangents = skinned.tangents;
  }

  if (modelMatrix) {
    const vertexCount = Math.floor(working.positions.length / 3);
    const nMat = normalMat3FromMat4(modelMatrix);
    const tangentStride =
      working.tangents && working.tangents.length === vertexCount * 4 ? 4 : 3;

    for (let v = 0; v < vertexCount; v += 1) {
      const p = v * 3;
      const x = working.positions[p];
      const y = working.positions[p + 1];
      const z = working.positions[p + 2];
      working.positions[p] =
        modelMatrix[0] * x + modelMatrix[4] * y + modelMatrix[8] * z + modelMatrix[12];
      working.positions[p + 1] =
        modelMatrix[1] * x + modelMatrix[5] * y + modelMatrix[9] * z + modelMatrix[13];
      working.positions[p + 2] =
        modelMatrix[2] * x + modelMatrix[6] * y + modelMatrix[10] * z + modelMatrix[14];

      if (working.normals) {
        const nx = working.normals[p];
        const ny = working.normals[p + 1];
        const nz = working.normals[p + 2];
        let rx = nMat[0] * nx + nMat[3] * ny + nMat[6] * nz;
        let ry = nMat[1] * nx + nMat[4] * ny + nMat[7] * nz;
        let rz = nMat[2] * nx + nMat[5] * ny + nMat[8] * nz;
        const len = Math.hypot(rx, ry, rz);
        if (len > 1e-8) {
          rx /= len; ry /= len; rz /= len;
        }
        working.normals[p] = rx;
        working.normals[p + 1] = ry;
        working.normals[p + 2] = rz;
      }

      if (working.tangents) {
        const tOff = v * tangentStride;
        const tx = working.tangents[tOff];
        const ty = working.tangents[tOff + 1];
        const tz = working.tangents[tOff + 2];
        let rx = nMat[0] * tx + nMat[3] * ty + nMat[6] * tz;
        let ry = nMat[1] * tx + nMat[4] * ty + nMat[7] * tz;
        let rz = nMat[2] * tx + nMat[5] * ty + nMat[8] * tz;
        const len = Math.hypot(rx, ry, rz);
        if (len > 1e-8) {
          rx /= len; ry /= len; rz /= len;
        }
        working.tangents[tOff] = rx;
        working.tangents[tOff + 1] = ry;
        working.tangents[tOff + 2] = rz;
      }
    }
  }

  return {
    positions: working.positions,
    normals: working.normals,
    tangents: working.tangents,
    vertexCount: Math.floor(working.positions.length / 3),
    pipelineOrder: "morph_then_skin",
  };
}

// ---------------------------------------------------------------------------
// SWB6-069: PoseCoherenceState & Conservative Posed Bounds
// ---------------------------------------------------------------------------

export function computeConservativePosedBounds(positions, options = {}) {
  const margin = typeof options.margin === "number" && options.margin >= 0 ? options.margin : 1e-4;
  const modelMatrix = options.modelMatrix || null;
  const vertexCount = positions ? Math.floor(positions.length / 3) : 0;

  if (vertexCount === 0) {
    return {
      min: [0, 0, 0],
      max: [0, 0, 0],
      center: [0, 0, 0],
      halfExtents: [0, 0, 0],
      radius: 0,
      margin,
      empty: true,
    };
  }

  let minX = Infinity, minY = Infinity, minZ = Infinity;
  let maxX = -Infinity, maxY = -Infinity, maxZ = -Infinity;

  for (let v = 0; v < vertexCount; v += 1) {
    const p = v * 3;
    let x = positions[p];
    let y = positions[p + 1];
    let z = positions[p + 2];
    if (modelMatrix) {
      const wx = modelMatrix[0] * x + modelMatrix[4] * y + modelMatrix[8] * z + modelMatrix[12];
      const wy = modelMatrix[1] * x + modelMatrix[5] * y + modelMatrix[9] * z + modelMatrix[13];
      const wz = modelMatrix[2] * x + modelMatrix[6] * y + modelMatrix[10] * z + modelMatrix[14];
      x = wx; y = wy; z = wz;
    }
    if (x < minX) minX = x;
    if (y < minY) minY = y;
    if (z < minZ) minZ = z;
    if (x > maxX) maxX = x;
    if (y > maxY) maxY = y;
    if (z > maxZ) maxZ = z;
  }

  minX -= margin; minY -= margin; minZ -= margin;
  maxX += margin; maxY += margin; maxZ += margin;

  const cx = (minX + maxX) * 0.5;
  const cy = (minY + maxY) * 0.5;
  const cz = (minZ + maxZ) * 0.5;
  const hx = (maxX - minX) * 0.5;
  const hy = (maxY - minY) * 0.5;
  const hz = (maxZ - minZ) * 0.5;

  return {
    min: [minX, minY, minZ],
    max: [maxX, maxY, maxZ],
    center: [cx, cy, cz],
    halfExtents: [hx, hy, hz],
    radius: Math.hypot(hx, hy, hz),
    margin,
    empty: false,
  };
}

export function aabbContainsPoint(bounds, point) {
  if (!bounds || bounds.empty) return false;
  return (
    point[0] >= bounds.min[0] && point[0] <= bounds.max[0] &&
    point[1] >= bounds.min[1] && point[1] <= bounds.max[1] &&
    point[2] >= bounds.min[2] && point[2] <= bounds.max[2]
  );
}

export function rayIntersectsAabb(origin, direction, bounds) {
  if (!bounds || bounds.empty) return { hit: false, tMin: Infinity, tMax: -Infinity };
  let tMin = -Infinity;
  let tMax = Infinity;
  for (let i = 0; i < 3; i += 1) {
    const dir = direction[i];
    if (Math.abs(dir) < 1e-12) {
      if (origin[i] < bounds.min[i] || origin[i] > bounds.max[i]) {
        return { hit: false, tMin: Infinity, tMax: -Infinity };
      }
    } else {
      const invD = 1.0 / dir;
      let t1 = (bounds.min[i] - origin[i]) * invD;
      let t2 = (bounds.max[i] - origin[i]) * invD;
      if (t1 > t2) {
        const tmp = t1;
        t1 = t2;
        t2 = tmp;
      }
      if (t1 > tMin) tMin = t1;
      if (t2 < tMax) tMax = t2;
      if (tMin > tMax) return { hit: false, tMin: Infinity, tMax: -Infinity };
    }
  }
  const hit = tMax >= 0;
  return { hit, tMin: Math.max(0, tMin), tMax };
}

export function raycastDeformedMesh(origin, direction, positions, indices, bounds = null) {
  const aabb = bounds || computeConservativePosedBounds(positions);
  const broad = rayIntersectsAabb(origin, direction, aabb);
  if (!broad.hit) return { hit: false, distance: Infinity, triangleIndex: -1, point: null };

  const dx = direction[0], dy = direction[1], dz = direction[2];
  const dLen = Math.hypot(dx, dy, dz) || 1;
  const dirX = dx / dLen, dirY = dy / dLen, dirZ = dz / dLen;

  const triCount = indices
    ? Math.floor(indices.length / 3)
    : Math.floor(positions.length / 9);

  let bestT = Infinity;
  let bestTri = -1;

  for (let tri = 0; tri < triCount; tri += 1) {
    const i0 = (indices ? indices[tri * 3] : tri * 3) * 3;
    const i1 = (indices ? indices[tri * 3 + 1] : tri * 3 + 1) * 3;
    const i2 = (indices ? indices[tri * 3 + 2] : tri * 3 + 2) * 3;

    const v0x = positions[i0], v0y = positions[i0 + 1], v0z = positions[i0 + 2];
    const e1x = positions[i1] - v0x, e1y = positions[i1 + 1] - v0y, e1z = positions[i1 + 2] - v0z;
    const e2x = positions[i2] - v0x, e2y = positions[i2 + 1] - v0y, e2z = positions[i2 + 2] - v0z;

    const px = dirY * e2z - dirZ * e2y;
    const py = dirZ * e2x - dirX * e2z;
    const pz = dirX * e2y - dirY * e2x;
    const det = e1x * px + e1y * py + e1z * pz;
    if (Math.abs(det) < 1e-10) continue;

    const invDet = 1.0 / det;
    const tx = origin[0] - v0x, ty = origin[1] - v0y, tz = origin[2] - v0z;
    const u = (tx * px + ty * py + tz * pz) * invDet;
    if (u < -1e-6 || u > 1.0 + 1e-6) continue;

    const qx = ty * e1z - tz * e1y;
    const qy = tz * e1x - tx * e1z;
    const qz = tx * e1y - ty * e1x;
    const v = (dirX * qx + dirY * qy + dirZ * qz) * invDet;
    if (v < -1e-6 || u + v > 1.0 + 1e-6) continue;

    const t = (e2x * qx + e2y * qy + e2z * qz) * invDet;
    if (t >= 0 && t < bestT) {
      bestT = t;
      bestTri = tri;
    }
  }

  if (bestTri < 0) return { hit: false, distance: Infinity, triangleIndex: -1, point: null };
  return {
    hit: true,
    distance: bestT,
    triangleIndex: bestTri,
    point: [
      origin[0] + dirX * bestT,
      origin[1] + dirY * bestT,
      origin[2] + dirZ * bestT,
    ],
  };
}

function boundsDigest(bounds) {
  if (!bounds) return "empty";
  const f = new Float32Array([
    bounds.min[0], bounds.min[1], bounds.min[2],
    bounds.max[0], bounds.max[1], bounds.max[2],
  ]);
  return sha256HexSync(new Uint8Array(f.buffer));
}

export class PoseCoherenceState {
  constructor(options = {}) {
    this.poseRevision = 0;
    this.prevPoseRevision = 0;
    this.bindBounds = options.bindPositions
      ? computeConservativePosedBounds(options.bindPositions, {
          modelMatrix: options.modelMatrix,
          margin: options.boundsMargin,
        })
      : options.bindBounds || null;
    this.deformedBounds = this.bindBounds;
    this.deformedPositions = options.bindPositions
      ? new Float32Array(options.bindPositions)
      : null;
    this.deformedNormals = options.bindNormals
      ? new Float32Array(options.bindNormals)
      : null;
    this.jointPalette = new Float32Array(V4_CORE_MAX_JOINTS * 16);
    this.prevJointPalette = new Float32Array(V4_CORE_MAX_JOINTS * 16);
    const id = mat4Identity();
    for (let j = 0; j < V4_CORE_MAX_JOINTS; j += 1) {
      this.jointPalette.set(id, j * 16);
      this.prevJointPalette.set(id, j * 16);
    }
    this.morphWeights = new Float32Array(V6_MAX_MORPH_TARGETS);
    this.prevMorphWeights = new Float32Array(V6_MAX_MORPH_TARGETS);
    this.poseDigest = sha256HexSync(new Uint8Array(this.jointPalette.buffer));
    this.boundsDigest = boundsDigest(this.deformedBounds);
    this._passReads = new Map();
    this._requiredPasses = Array.isArray(options.passes)
      ? options.passes.slice()
      : Array.from(POSE_COHERENCE_PASSES);
  }

  commitPose(commitInput = {}) {
    this.prevPoseRevision = this.poseRevision;
    this.poseRevision += 1;

    this.prevJointPalette.set(this.jointPalette);
    this.prevMorphWeights.set(this.morphWeights);

    if (commitInput.jointPalette) {
      this.jointPalette.set(
        commitInput.jointPalette.subarray
          ? commitInput.jointPalette.subarray(0, this.jointPalette.length)
          : commitInput.jointPalette.slice(0, this.jointPalette.length),
      );
    }
    if (commitInput.morphWeights) {
      this.morphWeights.fill(0);
      const len = Math.min(commitInput.morphWeights.length, V6_MAX_MORPH_TARGETS);
      for (let i = 0; i < len; i += 1) {
        this.morphWeights[i] = commitInput.morphWeights[i];
      }
    }

    if (commitInput.deformedPositions) {
      this.deformedPositions = new Float32Array(commitInput.deformedPositions);
      this.deformedBounds = computeConservativePosedBounds(this.deformedPositions, {
        modelMatrix: commitInput.modelMatrix || null,
        margin: commitInput.boundsMargin,
      });
    } else if (commitInput.deformedBounds) {
      this.deformedBounds = commitInput.deformedBounds;
    }

    if (commitInput.deformedNormals) {
      this.deformedNormals = new Float32Array(commitInput.deformedNormals);
    }

    const combined = new Float32Array(this.jointPalette.length + this.morphWeights.length);
    combined.set(this.jointPalette, 0);
    combined.set(this.morphWeights, this.jointPalette.length);
    this.poseDigest = sha256HexSync(new Uint8Array(combined.buffer));
    this.boundsDigest = boundsDigest(this.deformedBounds);
    this._passReads.clear();

    return {
      ok: true,
      poseRevision: this.poseRevision,
      prevPoseRevision: this.prevPoseRevision,
      deformedBounds: this.deformedBounds,
      poseDigest: this.poseDigest,
      boundsDigest: this.boundsDigest,
    };
  }

  readForPass(passName, expectedRevision = undefined) {
    if (
      expectedRevision !== undefined &&
      expectedRevision !== this.poseRevision
    ) {
      return createRefusal(
        "STALE_POSE_REVISION",
        `Pass "${passName}" requested poseRevision ${expectedRevision}, committed is ${this.poseRevision}`,
        {
          requirement: "SWB6-069",
          details: {
            passName,
            expectedRevision,
            committedRevision: this.poseRevision,
          },
        },
      );
    }

    const receipt = {
      passName,
      poseRevision: this.poseRevision,
      prevPoseRevision: this.prevPoseRevision,
      poseDigest: this.poseDigest,
      boundsDigest: this.boundsDigest,
      deformedBounds: this.deformedBounds,
    };
    this._passReads.set(passName, receipt);

    return {
      ok: true,
      passName,
      poseRevision: this.poseRevision,
      prevPoseRevision: this.prevPoseRevision,
      jointPalette: this.jointPalette,
      prevJointPalette: this.prevJointPalette,
      morphWeights: this.morphWeights,
      prevMorphWeights: this.prevMorphWeights,
      deformedBounds: this.deformedBounds,
      deformedPositions: this.deformedPositions,
      deformedNormals: this.deformedNormals,
      poseDigest: this.poseDigest,
      boundsDigest: this.boundsDigest,
    };
  }

  // Allows verifying externally observed pass snapshots (e.g. negative controls where
  // shadow/reflection stayed in bind pose or static bind bounds).
  recordObservedPass(passName, observedRevision, observedBounds) {
    this._passReads.set(passName, {
      passName,
      poseRevision: observedRevision,
      poseDigest: observedRevision === this.poseRevision ? this.poseDigest : "stale",
      boundsDigest: boundsDigest(observedBounds),
      deformedBounds: observedBounds,
    });
  }

  verifyCoherence(passes = this._requiredPasses) {
    const mismatches = [];
    for (let i = 0; i < passes.length; i += 1) {
      const passName = passes[i];
      const rec = this._passReads.get(passName);
      if (!rec) {
        mismatches.push({ passName, reason: "MISSING_PASS_READ" });
        continue;
      }
      if (rec.poseRevision !== this.poseRevision) {
        mismatches.push({
          passName,
          reason: "POSE_REVISION_MISMATCH",
          observed: rec.poseRevision,
          expected: this.poseRevision,
        });
      }
      if (rec.boundsDigest !== this.boundsDigest) {
        mismatches.push({
          passName,
          reason: "DEFORMED_BOUNDS_MISMATCH",
          observedBounds: rec.deformedBounds,
          expectedBounds: this.deformedBounds,
        });
      }
    }
    if (mismatches.length > 0) {
      return createRefusal(
        "POSE_COHERENCE_MISMATCH",
        `Cross-pass pose coherence failed across ${mismatches.length} pass(es)`,
        { requirement: "SWB6-069", details: { poseRevision: this.poseRevision, mismatches } },
      );
    }
    return {
      ok: true,
      refused: false,
      poseRevision: this.poseRevision,
      boundsDigest: this.boundsDigest,
      passes: passes.slice(),
    };
  }
}

// ---------------------------------------------------------------------------
// SWB6-070: JenevelleAudioManager (User-Activation Lifecycle & Voice Headroom)
// ---------------------------------------------------------------------------

export class JenevelleAudioManager {
  constructor(options = {}) {
    this.maxVoices = Number.isInteger(options.maxVoices) && options.maxVoices > 0
      ? options.maxVoices
      : 16;
    this.headroomDb = typeof options.headroomDb === "number" && Number.isFinite(options.headroomDb)
      ? Math.min(0.0, options.headroomDb)
      : -3.0;
    this.headroomLinear = Math.pow(10.0, this.headroomDb / 20.0);
    this.sampleRate = Number.isFinite(options.sampleRate) && options.sampleRate > 0
      ? options.sampleRate
      : 48000;

    this.audioContext = options.audioContext || null;
    this._createAudioContext = typeof options.createAudioContext === "function"
      ? options.createAudioContext
      : null;

    this.phase = "suspended";
    this.muted = false;
    this.activationGestureCount = 0;
    this._voiceSeq = 0;
    this._pendingQueue = [];
    this._pendingIds = new Set();
    this._activeVoices = new Map();
    this._refusedVoices = [];
    this._masterGainNode = null;
  }

  _ensureMasterGainNode() {
    if (!this.audioContext || this._masterGainNode) return;
    if (typeof this.audioContext.createGain === "function") {
      this._masterGainNode = this.audioContext.createGain();
      if (this._masterGainNode && this.audioContext.destination) {
        this._masterGainNode.connect(this.audioContext.destination);
      }
    }
  }

  _recomputeMasterBusGain() {
    let rawSumGain = 0;
    let maxVoiceGain = 0;
    for (const v of this._activeVoices.values()) {
      const g = Math.max(0, v.gain);
      rawSumGain += g;
      if (g > maxVoiceGain) maxVoiceGain = g;
    }
    const ceiling = this.muted ? 0.0 : this.headroomLinear;
    const appliedMasterGain =
      rawSumGain > 1e-9 ? Math.min(ceiling, ceiling / rawSumGain) : ceiling;
    const effectivePeakLinear = rawSumGain * appliedMasterGain;

    if (this._masterGainNode && this._masterGainNode.gain) {
      this._masterGainNode.gain.value = appliedMasterGain;
    }

    return {
      phase: this.phase,
      muted: this.muted,
      activeVoices: this._activeVoices.size,
      queuedVoices: this._pendingQueue.length,
      maxVoices: this.maxVoices,
      headroomDb: this.headroomDb,
      headroomLinear: this.headroomLinear,
      rawSumGain,
      appliedMasterGain,
      effectivePeakLinear,
      clipped: effectivePeakLinear > this.headroomLinear + 1e-6 || effectivePeakLinear > 1.0 + 1e-6,
    };
  }

  _admitVoice(entry) {
    if (this._activeVoices.has(entry.id)) {
      return {
        ok: true,
        status: "already_active",
        duplicate: false,
        handleId: entry.id,
      };
    }
    if (this._activeVoices.size >= this.maxVoices) {
      const refusal = createRefusal(
        "VOICE_POOL_EXHAUSTED",
        `Voice "${entry.id}" refused: active voice cap (${this.maxVoices}) reached`,
        {
          requirement: "SWB6-070",
          details: {
            handleId: entry.id,
            maxVoices: this.maxVoices,
            activeCount: this._activeVoices.size,
          },
        },
      );
      this._refusedVoices.push(refusal);
      return refusal;
    }

    const handle = {
      id: entry.id,
      gain: entry.gain,
      priority: entry.priority,
      frequency: entry.frequency,
      loop: entry.loop,
      spatialEmitter: entry.spatialEmitter,
      started: true,
      startCount: 1,
      node: null,
    };

    if (typeof entry.onStart === "function") {
      handle.node = entry.onStart(this.audioContext, this._masterGainNode) || null;
    }

    this._activeVoices.set(entry.id, handle);
    const headroom = this._recomputeMasterBusGain();
    return {
      ok: true,
      refused: false,
      status: "active",
      handleId: entry.id,
      handle,
      headroom,
    };
  }

  queueVoice(descriptor = {}) {
    if (this.phase === "closed") {
      return createRefusal(
        "AUDIO_CONTEXT_CLOSED",
        "Cannot queue voice after AudioManager has been closed",
        { requirement: "SWB6-070" },
      );
    }
    const gain = descriptor.gain === undefined ? 1.0 : descriptor.gain;
    if (!Number.isFinite(gain) || gain < 0) {
      return createRefusal(
        "INVALID_VOICE_GAIN",
        `Invalid voice gain: ${gain}`,
        { requirement: "SWB6-070", details: { gain } },
      );
    }

    const id =
      typeof descriptor.id === "string" && descriptor.id.length > 0
        ? descriptor.id
        : `voice_${++this._voiceSeq}`;

    // Never duplicate an already queued or active voice handle.
    if (this._activeVoices.has(id) || this._pendingIds.has(id)) {
      return {
        ok: true,
        refused: false,
        status: this._activeVoices.has(id) ? "already_active" : "already_queued",
        handleId: id,
        duplicate: false,
      };
    }

    const entry = {
      id,
      gain,
      priority: Number.isFinite(descriptor.priority) ? descriptor.priority : 0,
      frequency: descriptor.frequency ?? null,
      loop: Boolean(descriptor.loop),
      spatialEmitter: descriptor.spatialEmitter || null,
      onStart: descriptor.onStart || null,
      seq: this._voiceSeq,
    };

    if (this.phase === "suspended") {
      this._pendingQueue.push(entry);
      this._pendingIds.add(id);
      return {
        ok: true,
        refused: false,
        status: "queued",
        handleId: id,
        phase: this.phase,
        queuedCount: this._pendingQueue.length,
      };
    }

    return this._admitVoice(entry);
  }

  triggerVoice(descriptor = {}) {
    return this.queueVoice(descriptor);
  }

  handleUserActivation() {
    if (this.phase === "closed") {
      return createRefusal(
        "AUDIO_CONTEXT_CLOSED",
        "Cannot activate a closed AudioManager",
        { requirement: "SWB6-070" },
      );
    }
    this.activationGestureCount += 1;

    const wasSuspended = this.phase === "suspended";
    if (wasSuspended) {
      if (!this.audioContext && this._createAudioContext) {
        this.audioContext = this._createAudioContext();
      }
      this._ensureMasterGainNode();
      if (this.audioContext && typeof this.audioContext.resume === "function") {
        try {
          const maybePromise = this.audioContext.resume();
          if (maybePromise && typeof maybePromise.catch === "function") {
            maybePromise.catch(() => {});
          }
        } catch (_) {
          // Keep pure-JS lifecycle mirror running if browser blocks synchronously.
        }
      }
      this.phase = "running";
    }

    // Drain queued voices atomically (repeated gestures see empty queue -> 0 duplicates).
    const toDrain = this._pendingQueue.splice(0, this._pendingQueue.length);
    this._pendingIds.clear();

    // Higher priority first, deterministic FIFO tie-break.
    toDrain.sort((a, b) => (b.priority - a.priority) || (a.seq - b.seq));

    const startedHandles = [];
    const refusedHandles = [];
    for (let i = 0; i < toDrain.length; i += 1) {
      const res = this._admitVoice(toDrain[i]);
      if (res.ok && res.status === "active") {
        startedHandles.push(res.handleId);
      } else if (res.refused) {
        refusedHandles.push(res);
      }
    }

    const headroom = this._recomputeMasterBusGain();
    return {
      ok: true,
      phase: this.phase,
      wasSuspended,
      activationGestureCount: this.activationGestureCount,
      startedHandles,
      refusedHandles,
      activeCount: this._activeVoices.size,
      headroom,
    };
  }

  activate() {
    return this.handleUserActivation();
  }

  stopVoice(handleId) {
    const handle = this._activeVoices.get(handleId);
    if (!handle) return false;
    if (handle.node && typeof handle.node.stop === "function") {
      try {
        handle.node.stop();
      } catch (_) {
        // Ignore already-stopped AudioScheduledSourceNode.
      }
    }
    this._activeVoices.delete(handleId);
    this._recomputeMasterBusGain();
    return true;
  }

  setMuted(muted) {
    this.muted = Boolean(muted);
    return this._recomputeMasterBusGain();
  }

  getActiveVoices() {
    return Array.from(this._activeVoices.values()).map((v) => ({
      id: v.id,
      gain: v.gain,
      priority: v.priority,
      startCount: v.startCount,
    }));
  }

  getHeadroomTelemetry() {
    return this._recomputeMasterBusGain();
  }

  getRefusedVoices() {
    return this._refusedVoices.slice();
  }

  dispose() {
    for (const id of Array.from(this._activeVoices.keys())) {
      this.stopVoice(id);
    }
    this._pendingQueue.length = 0;
    this._pendingIds.clear();
    if (this.audioContext && typeof this.audioContext.close === "function") {
      try {
        const p = this.audioContext.close();
        if (p && typeof p.catch === "function") p.catch(() => {});
      } catch (_) {
        // Ignore close error.
      }
    }
    this.phase = "closed";
  }
}

// ---------------------------------------------------------------------------
// SWB6-071: SpatialAudioEmitter (Scene-Bound HRTF + Cone + Rolloff + Rebasing)
// ---------------------------------------------------------------------------

function normalizeVec3(x, y, z, fallback) {
  const len = Math.hypot(x, y, z);
  if (len > 1e-12) return [x / len, y / len, z / len];
  return fallback.slice();
}

function extractTransform(input, defaultOrigin = [0, 0, 0]) {
  // Supports either:
  // - 16-element column-major matrix (Float32Array / Float64Array / Array)
  // - { matrix, worldOrigin? }
  // - { position, forward?, up?, worldOrigin? }
  if (Array.isArray(input) || ArrayBuffer.isView(input)) {
    const m = input;
    return {
      position: [m[12] || 0, m[13] || 0, m[14] || 0],
      // Right-handed local forward = -Z column (-m[8], -m[9], -m[10]), up = +Y column (m[4..6]).
      forward: normalizeVec3(-m[8], -m[9], -m[10], [0, 0, -1]),
      up: normalizeVec3(m[4], m[5], m[6], [0, 1, 0]),
      worldOrigin: defaultOrigin,
    };
  }
  const obj = input || {};
  const origin = obj.worldOrigin || defaultOrigin;
  if (obj.matrix && obj.matrix.length >= 16) {
    const m = obj.matrix;
    return {
      position: [m[12] || 0, m[13] || 0, m[14] || 0],
      forward: obj.forward
        ? normalizeVec3(obj.forward[0], obj.forward[1], obj.forward[2], [0, 0, -1])
        : normalizeVec3(-m[8], -m[9], -m[10], [0, 0, -1]),
      up: obj.up
        ? normalizeVec3(obj.up[0], obj.up[1], obj.up[2], [0, 1, 0])
        : normalizeVec3(m[4], m[5], m[6], [0, 1, 0]),
      worldOrigin: origin,
    };
  }
  const p = obj.position || [0, 0, 0];
  return {
    position: [p[0] || 0, p[1] || 0, p[2] || 0],
    forward: obj.forward
      ? normalizeVec3(obj.forward[0], obj.forward[1], obj.forward[2], [0, 0, -1])
      : [0, 0, -1],
    up: obj.up
      ? normalizeVec3(obj.up[0], obj.up[1], obj.up[2], [0, 1, 0])
      : [0, 1, 0],
    worldOrigin: origin,
  };
}

function setAudioParamOrProp(node, paramName, propName, value) {
  if (!node) return;
  if (node[paramName] && typeof node[paramName].value === "number") {
    node[paramName].value = value;
  } else if (propName && typeof node[propName] === "function") {
    // Legacy setPosition/setOrientation fallback handled separately.
  }
}

export class SpatialAudioEmitter {
  constructor(options = {}) {
    this.id = options.id || "spatial_emitter";
    this.panningModel = options.panningModel || "HRTF";
    this.distanceModel = options.distanceModel || "inverse";
    this.refDistance = options.refDistance ?? 1.0;
    this.maxDistance = options.maxDistance ?? 10000.0;
    this.rolloffFactor = options.rolloffFactor ?? 1.0;
    this.coneInnerAngle = options.coneInnerAngle ?? 360.0;
    this.coneOuterAngle = options.coneOuterAngle ?? 360.0;
    this.coneOuterGain = clamp(options.coneOuterGain ?? 0.0, 0.0, 1.0);

    this.pannerNode = null;
    this.audioContext = options.audioContext || null;
    if (this.audioContext && typeof this.audioContext.createPanner === "function") {
      this.pannerNode = this.audioContext.createPanner();
      this.pannerNode.panningModel = this.panningModel;
      this.pannerNode.distanceModel = this.distanceModel;
      this.pannerNode.refDistance = this.refDistance;
      this.pannerNode.maxDistance = this.maxDistance;
      this.pannerNode.rolloffFactor = this.rolloffFactor;
      this.pannerNode.coneInnerAngle = this.coneInnerAngle;
      this.pannerNode.coneOuterAngle = this.coneOuterAngle;
      this.pannerNode.coneOuterGain = this.coneOuterGain;
    }

    this.lastState = null;
  }

  _computeDistanceGain(distance) {
    const refD = Math.max(1e-6, this.refDistance);
    const maxD = Math.max(refD + 1e-6, this.maxDistance);
    const rolloff = Math.max(0.0, this.rolloffFactor);
    if (this.distanceModel === "linear") {
      const d = clamp(distance, refD, maxD);
      return clamp(1.0 - rolloff * ((d - refD) / (maxD - refD)), 0.0, 1.0);
    }
    if (this.distanceModel === "exponential") {
      const d = Math.max(distance, refD);
      return Math.pow(d / refD, -rolloff);
    }
    // Web Audio API "inverse" distance model
    const d = Math.max(distance, refD);
    return refD / (refD + rolloff * (d - refD));
  }

  _computeConeGain(emitterForward, emitterToListenerDir, distance) {
    if (distance < 1e-9 || this.coneInnerAngle >= 360.0) return 1.0;
    const dot = clamp(
      emitterForward[0] * emitterToListenerDir[0] +
        emitterForward[1] * emitterToListenerDir[1] +
        emitterForward[2] * emitterToListenerDir[2],
      -1.0,
      1.0,
    );
    const angleDeg = Math.acos(dot) * RAD_TO_DEG;
    const halfInner = clamp(this.coneInnerAngle, 0.0, 360.0) * 0.5;
    const halfOuter = Math.max(halfInner, clamp(this.coneOuterAngle, 0.0, 360.0) * 0.5);

    if (angleDeg <= halfInner) return 1.0;
    if (angleDeg >= halfOuter) return this.coneOuterGain;
    const span = Math.max(1e-9, halfOuter - halfInner);
    const t = (angleDeg - halfInner) / span;
    return 1.0 + (this.coneOuterGain - 1.0) * t;
  }

  // Updates listener & emitter from committed scene world transforms with float64
  // floating-origin rebasing so 2e9-meter world offsets stay jitter-free.
  updateFromSceneMatrices(emitterTransform, listenerTransform, options = {}) {
    const sharedOrigin = options.worldOrigin || [0, 0, 0];
    const em = extractTransform(emitterTransform, sharedOrigin);
    const li = extractTransform(listenerTransform, sharedOrigin);

    // Subtract origins and positions in IEEE-754 float64 before any float32 WebAudio write.
    const relX = (em.position[0] - li.position[0]) + (em.worldOrigin[0] - li.worldOrigin[0]);
    const relY = (em.position[1] - li.position[1]) + (em.worldOrigin[1] - li.worldOrigin[1]);
    const relZ = (em.position[2] - li.position[2]) + (em.worldOrigin[2] - li.worldOrigin[2]);
    const distance = Math.hypot(relX, relY, relZ);

    // Build orthonormal listener head basis (right, up, forward)
    const lf = li.forward;
    const lr = normalizeVec3(
      lf[1] * li.up[2] - lf[2] * li.up[1],
      lf[2] * li.up[0] - lf[0] * li.up[2],
      lf[0] * li.up[1] - lf[1] * li.up[0],
      [1, 0, 0],
    );
    const lu = normalizeVec3(
      lr[1] * lf[2] - lr[2] * lf[1],
      lr[2] * lf[0] - lr[0] * lf[2],
      lr[0] * lf[1] - lr[1] * lf[0],
      [0, 1, 0],
    );

    const headX = relX * lr[0] + relY * lr[1] + relZ * lr[2];
    const headY = relX * lu[0] + relY * lu[1] + relZ * lu[2];
    const headZ = relX * lf[0] + relY * lf[1] + relZ * lf[2];

    const azimuthRad = Math.atan2(headX, headZ);
    const horiz = Math.hypot(headX, headZ);
    const elevationRad = Math.atan2(headY, horiz);
    const azimuthDeg = azimuthRad * RAD_TO_DEG;
    const elevationDeg = elevationRad * RAD_TO_DEG;

    const e2l = distance > 1e-12
      ? [-relX / distance, -relY / distance, -relZ / distance]
      : [0, 0, 1];
    const distanceGain = this._computeDistanceGain(distance);
    const coneGain = this._computeConeGain(em.forward, e2l, distance);
    const totalGain = distanceGain * coneGain;

    let itdSeconds = 0.0;
    let leftGain = 0.0;
    let rightGain = 0.0;

    if (this.panningModel === "HRTF") {
      // Spherical-head Woodworth ITD + elevation/front-back pinna shading.
      const interauralSin = clamp(Math.sin(azimuthRad) * Math.cos(elevationRad), -1.0, 1.0);
      const interauralAngle = Math.asin(interauralSin);
      itdSeconds =
        (WOODWORTH_HEAD_RADIUS_M / SPEED_OF_SOUND_MPS) *
        (interauralAngle + Math.sin(interauralAngle));
      const pan = clamp(interauralSin, -1.0, 1.0);
      const theta = (pan + 1.0) * (Math.PI * 0.25);
      const pinnaFrontBack = 0.88 + 0.12 * Math.cos(azimuthRad) * Math.cos(elevationRad);
      leftGain = Math.cos(theta) * pinnaFrontBack * totalGain;
      rightGain = Math.sin(theta) * pinnaFrontBack * totalGain;
    } else {
      const pan = clamp(Math.sin(azimuthRad), -1.0, 1.0);
      const theta = (pan + 1.0) * (Math.PI * 0.25);
      leftGain = Math.cos(theta) * totalGain;
      rightGain = Math.sin(theta) * totalGain;
    }

    // Push listener-relative coordinates to real WebAudio PannerNode/AudioListener
    // so float32 AudioParams never quantize at 2e9m world coordinates.
    if (this.pannerNode) {
      if (this.pannerNode.positionX) {
        setAudioParamOrProp(this.pannerNode, "positionX", null, relX);
        setAudioParamOrProp(this.pannerNode, "positionY", null, relY);
        setAudioParamOrProp(this.pannerNode, "positionZ", null, relZ);
        setAudioParamOrProp(this.pannerNode, "orientationX", null, em.forward[0]);
        setAudioParamOrProp(this.pannerNode, "orientationY", null, em.forward[1]);
        setAudioParamOrProp(this.pannerNode, "orientationZ", null, em.forward[2]);
      } else if (typeof this.pannerNode.setPosition === "function") {
        this.pannerNode.setPosition(relX, relY, relZ);
        if (typeof this.pannerNode.setOrientation === "function") {
          this.pannerNode.setOrientation(em.forward[0], em.forward[1], em.forward[2]);
        }
      }
    }
    if (this.audioContext && this.audioContext.listener) {
      const lNode = this.audioContext.listener;
      if (lNode.positionX) {
        setAudioParamOrProp(lNode, "positionX", null, 0);
        setAudioParamOrProp(lNode, "positionY", null, 0);
        setAudioParamOrProp(lNode, "positionZ", null, 0);
        setAudioParamOrProp(lNode, "forwardX", null, lf[0]);
        setAudioParamOrProp(lNode, "forwardY", null, lf[1]);
        setAudioParamOrProp(lNode, "forwardZ", null, lf[2]);
        setAudioParamOrProp(lNode, "upX", null, lu[0]);
        setAudioParamOrProp(lNode, "upY", null, lu[1]);
        setAudioParamOrProp(lNode, "upZ", null, lu[2]);
      } else if (typeof lNode.setPosition === "function") {
        lNode.setPosition(0, 0, 0);
        if (typeof lNode.setOrientation === "function") {
          lNode.setOrientation(lf[0], lf[1], lf[2], lu[0], lu[1], lu[2]);
        }
      }
    }

    this.lastState = {
      id: this.id,
      panningModel: this.panningModel,
      distanceModel: this.distanceModel,
      relativePosition: [relX, relY, relZ],
      emitterForward: em.forward,
      listenerForward: lf,
      listenerUp: lu,
      distance,
      azimuthDeg,
      elevationDeg,
      itdSeconds,
      distanceGain,
      coneGain,
      totalGain,
      leftGain,
      rightGain,
      worldOrigin: [sharedOrigin[0], sharedOrigin[1], sharedOrigin[2]],
    };
    return this.lastState;
  }
}

// ---------------------------------------------------------------------------
// SWB6-072: JenevelleAudioAnalyser (Real AnalyserNode + Pure-JS Radix-2 FFT)
// ---------------------------------------------------------------------------

function isPowerOfTwo(n) {
  return Number.isInteger(n) && n >= 32 && n <= 32768 && (n & (n - 1)) === 0;
}

// In-place iterative Cooley-Tukey radix-2 FFT.
function radix2FftInPlace(re, im) {
  const n = re.length;
  for (let i = 1, j = 0; i < n; i += 1) {
    let bit = n >>> 1;
    while (j & bit) {
      j ^= bit;
      bit >>>= 1;
    }
    j ^= bit;
    if (i < j) {
      const tr = re[i]; re[i] = re[j]; re[j] = tr;
      const ti = im[i]; im[i] = im[j]; im[j] = ti;
    }
  }
  for (let len = 2; len <= n; len <<= 1) {
    const half = len >>> 1;
    const ang = -TWO_PI / len;
    const wStepRe = Math.cos(ang);
    const wStepIm = Math.sin(ang);
    for (let i = 0; i < n; i += len) {
      let wRe = 1.0;
      let wIm = 0.0;
      for (let j = 0; j < half; j += 1) {
        const uRe = re[i + j];
        const uIm = im[i + j];
        const vRe = re[i + j + half] * wRe - im[i + j + half] * wIm;
        const vIm = re[i + j + half] * wIm + im[i + j + half] * wRe;
        re[i + j] = uRe + vRe;
        im[i + j] = uIm + vIm;
        re[i + j + half] = uRe - vRe;
        im[i + j + half] = uIm - vIm;
        const nextWRe = wRe * wStepRe - wIm * wStepIm;
        wIm = wRe * wStepIm + wIm * wStepRe;
        wRe = nextWRe;
      }
    }
  }
}

export class JenevelleAudioAnalyser {
  constructor(options = {}) {
    const fftSize = options.fftSize ?? 2048;
    if (!isPowerOfTwo(fftSize)) {
      throw new JenevelleRefusalError(
        "INVALID_FFT_SIZE",
        `fftSize (${fftSize}) must be a power of 2 in [32, 32768]`,
        { requirement: "SWB6-072", details: { fftSize } },
      );
    }

    this.fftSize = fftSize;
    this.frequencyBinCount = fftSize >>> 1;
    this.sampleRate = options.sampleRate ?? 48000;
    this.minDecibels = options.minDecibels ?? -100;
    this.maxDecibels = options.maxDecibels ?? -30;
    this.smoothingTimeConstant = clamp(options.smoothingTimeConstant ?? 0.0, 0.0, 0.999);
    this.silenceFloorDb = options.silenceFloorDb ?? -96.0;
    this.windowType = options.windowType || "blackman";

    this.analyserNode = null;
    this._timeBuffer = new Float32Array(this.fftSize);
    this._freqLinear = new Float32Array(this.frequencyBinCount);
    this._freqDb = new Float32Array(this.frequencyBinCount);
    this._freqByte = new Uint8Array(this.frequencyBinCount);
    this._prevLinear = new Float32Array(this.frequencyBinCount);
    this._fftRe = new Float64Array(this.fftSize);
    this._fftIm = new Float64Array(this.fftSize);
    this._window = new Float64Array(this.fftSize);
    this._windowCoherentGain = 0;

    this._buildWindow();
    this._freqDb.fill(this.minDecibels);

    if (options.analyserNode) {
      this.bindAnalyserNode(options.analyserNode);
    }
  }

  _buildWindow() {
    const n = this.fftSize;
    let sum = 0;
    for (let i = 0; i < n; i += 1) {
      let w = 1.0;
      if (this.windowType === "blackman") {
        // Exact Web Audio API Blackman window (alpha = 0.16)
        const a0 = 0.42;
        const a1 = 0.5;
        const a2 = 0.08;
        const frac = i / n;
        w = a0 - a1 * Math.cos(TWO_PI * frac) + a2 * Math.cos(2.0 * TWO_PI * frac);
      } else if (this.windowType === "hann") {
        w = 0.5 * (1.0 - Math.cos((TWO_PI * i) / n));
      }
      this._window[i] = w;
      sum += w;
    }
    this._windowCoherentGain = sum > 0 ? sum : n;
  }

  bindAnalyserNode(analyserNode) {
    this.analyserNode = analyserNode || null;
    if (this.analyserNode) {
      this.analyserNode.fftSize = this.fftSize;
      this.analyserNode.minDecibels = this.minDecibels;
      this.analyserNode.maxDecibels = this.maxDecibels;
      this.analyserNode.smoothingTimeConstant = this.smoothingTimeConstant;
      if (this.analyserNode.context && this.analyserNode.context.sampleRate) {
        this.sampleRate = this.analyserNode.context.sampleRate;
      }
    }
  }

  expectedBinForFrequency(frequencyHz) {
    return Math.round((frequencyHz * this.fftSize) / this.sampleRate);
  }

  feedSamples(samples) {
    this._timeBuffer.fill(0);
    if (!samples || samples.length === 0) return;
    const len = Math.min(samples.length, this.fftSize);
    for (let i = 0; i < len; i += 1) {
      const v = samples[i];
      this._timeBuffer[i] = Number.isFinite(v) ? v : 0;
    }
  }

  // Synthesizes a calibration sine tone (or strict silence when muted) directly
  // into the analyser's deterministic DSP buffer.
  renderCalibrationTone({
    frequencyHz = 1000,
    gain = 1.0,
    phaseRad = 0.0,
    muted = false,
    sampleRate = this.sampleRate,
  } = {}) {
    this.sampleRate = sampleRate;
    if (muted || !(Math.abs(gain) > 0)) {
      this._timeBuffer.fill(0);
      return this.inspect();
    }
    const omega = (TWO_PI * frequencyHz) / sampleRate;
    for (let i = 0; i < this.fftSize; i += 1) {
      this._timeBuffer[i] = gain * Math.sin(omega * i + phaseRad);
    }
    return this.inspect();
  }

  inspect() {
    const n = this.fftSize;
    const bins = this.frequencyBinCount;

    if (
      this.analyserNode &&
      typeof this.analyserNode.getFloatTimeDomainData === "function" &&
      typeof this.analyserNode.getFloatFrequencyData === "function"
    ) {
      this.analyserNode.getFloatTimeDomainData(this._timeBuffer);
      this.analyserNode.getFloatFrequencyData(this._freqDb);
      if (typeof this.analyserNode.getByteFrequencyData === "function") {
        this.analyserNode.getByteFrequencyData(this._freqByte);
      }

      let peakAmp = 0;
      let sumSq = 0;
      for (let i = 0; i < n; i += 1) {
        const s = this._timeBuffer[i];
        const a = Math.abs(s);
        if (a > peakAmp) peakAmp = a;
        sumSq += s * s;
      }
      const rmsAmp = Math.sqrt(sumSq / n);

      let peakBin = 0;
      let peakDb = -Infinity;
      for (let k = 0; k < bins; k += 1) {
        const db = this._freqDb[k];
        const lin = Number.isFinite(db) && db > -200 ? Math.pow(10, db / 20) : 0;
        this._freqLinear[k] = lin;
        if (db > peakDb) {
          peakDb = db;
          peakBin = k;
        }
      }
      const isSilent = peakAmp <= 1e-7 && peakDb <= this.silenceFloorDb;
      return {
        fftSize: n,
        frequencyBinCount: bins,
        sampleRate: this.sampleRate,
        binResolutionHz: this.sampleRate / n,
        peakBin: isSilent ? 0 : peakBin,
        peakFrequencyHz: isSilent ? 0 : (peakBin * this.sampleRate) / n,
        peakMagnitude: isSilent ? 0 : this._freqLinear[peakBin],
        peakDb: isSilent ? this.minDecibels : peakDb,
        peakAmplitude: isSilent ? 0 : peakAmp,
        rmsAmplitude: isSilent ? 0 : rmsAmp,
        isSilent,
        timeDomainData: new Float32Array(this._timeBuffer),
        frequencyDataDb: new Float32Array(this._freqDb),
        frequencyDataLinear: new Float32Array(this._freqLinear),
        frequencyByteData: new Uint8Array(this._freqByte),
      };
    }

    // Pure-JS DSP evaluation path
    let peakAmp = 0;
    let sumSq = 0;
    for (let i = 0; i < n; i += 1) {
      const s = this._timeBuffer[i];
      const a = Math.abs(s);
      if (a > peakAmp) peakAmp = a;
      sumSq += s * s;
      this._fftRe[i] = s * this._window[i];
      this._fftIm[i] = 0.0;
    }
    const rmsAmp = Math.sqrt(sumSq / n);

    radix2FftInPlace(this._fftRe, this._fftIm);

    const alpha = this.smoothingTimeConstant;
    const normScale = 2.0 / this._windowCoherentGain;
    const dbRange = Math.max(1e-6, this.maxDecibels - this.minDecibels);

    let peakBin = 0;
    let peakMag = 0;

    for (let k = 0; k < bins; k += 1) {
      const re = this._fftRe[k];
      const im = this._fftIm[k];
      const scale = k === 0 ? 1.0 / this._windowCoherentGain : normScale;
      const rawMag = Math.hypot(re, im) * scale;
      let smoothed = alpha * this._prevLinear[k] + (1.0 - alpha) * rawMag;
      if (smoothed < 1e-12) smoothed = 0.0;
      this._prevLinear[k] = smoothed;
      this._freqLinear[k] = smoothed;

      const db = smoothed > 0 ? 20.0 * Math.log10(smoothed) : this.minDecibels;
      this._freqDb[k] = db < this.minDecibels ? this.minDecibels : db;
      const byteVal = clamp(
        Math.floor(((this._freqDb[k] - this.minDecibels) / dbRange) * 255.0),
        0,
        255,
      );
      this._freqByte[k] = smoothed === 0 ? 0 : byteVal;

      if (smoothed > peakMag) {
        peakMag = smoothed;
        peakBin = k;
      }
    }

    const isSilent = peakAmp <= 1e-7 && peakMag <= 1e-7;
    if (isSilent) {
      peakBin = 0;
      peakMag = 0;
      peakAmp = 0;
    }

    return {
      fftSize: n,
      frequencyBinCount: bins,
      sampleRate: this.sampleRate,
      binResolutionHz: this.sampleRate / n,
      peakBin,
      peakFrequencyHz: isSilent ? 0 : (peakBin * this.sampleRate) / n,
      peakMagnitude: peakMag,
      peakDb: isSilent ? this.minDecibels : this._freqDb[peakBin],
      peakAmplitude: peakAmp,
      rmsAmplitude: isSilent ? 0 : rmsAmp,
      isSilent,
      timeDomainData: new Float32Array(this._timeBuffer),
      frequencyDataDb: new Float32Array(this._freqDb),
      frequencyDataLinear: new Float32Array(this._freqLinear),
      frequencyByteData: new Uint8Array(this._freqByte),
    };
  }
}
