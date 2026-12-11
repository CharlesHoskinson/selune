// Jenevelle v6 Runtime Scene Graph, Rational Clock, Projection, Frustum Culling,
// Dynamic BVH, Layer-Filtered Raycaster, Pointer Dispatch, Draw Sorter & WebGL State Cache.
// Covers SWB6-001 through SWB6-009.
// Strict-CSP & offline file:// compatible (no eval, no fetch, no dynamic import, no wall-clock reads).

import {
  mat4FromTRS,
  mat4Identity,
  mat4Invert,
  mat4Multiply,
  mat4Ortho,
  mat4Perspective,
  normalMat3FromMat4,
  sha256HexSync,
  toRationalStr,
} from "./math.mjs";

const INT32_MAX = 2147483647;
const EPSILON = 1e-7;
const _f32BitsBuf = new Float32Array(1);
const _u32BitsView = new Uint32Array(_f32BitsBuf.buffer);

// Standard WebGL2 enum constants (no global WebGL2RenderingContext required for headless/Node usage).
const GL_BLEND = 0x0be2;
const GL_DEPTH_TEST = 0x0b71;
const GL_DEPTH_WRITEMASK = 0x0b72;
const GL_DEPTH_FUNC = 0x0b74;
const GL_CULL_FACE = 0x0b44;
const GL_CULL_FACE_MODE = 0x0b45;
const GL_BACK = 0x0405;
const GL_LESS = 0x0201;
const GL_ONE = 1;
const GL_ZERO = 0;
const GL_BLEND_SRC_RGB = 0x80c9;
const GL_BLEND_DST_RGB = 0x80c8;
const GL_BLEND_SRC_ALPHA = 0x80cb;
const GL_BLEND_DST_ALPHA = 0x80ca;
const GL_CURRENT_PROGRAM = 0x8b8d;
const GL_VERTEX_ARRAY_BINDING = 0x85b5;
const GL_ACTIVE_TEXTURE = 0x84e0;
const GL_TEXTURE0 = 0x84c0;
const GL_TEXTURE_2D = 0x0de1;

function gcdBigInt(a, b) {
  let x = a < 0n ? -a : a;
  let y = b < 0n ? -b : b;
  while (y !== 0n) {
    const t = x % y;
    x = y;
    y = t;
  }
  return x === 0n ? 1n : x;
}

function toBigIntChecked(value) {
  if (typeof value === "bigint") return value;
  if (typeof value === "number" && Number.isSafeInteger(value)) {
    return BigInt(value);
  }
  return null;
}

function float32BitHex(val) {
  _f32BitsBuf[0] = val;
  return _u32BitsView[0].toString(16).padStart(8, "0");
}

function isFiniteVec(v, len) {
  if (!v || v.length < len) return false;
  for (let i = 0; i < len; i += 1) {
    if (typeof v[i] !== "number" || !Number.isFinite(v[i])) return false;
  }
  return true;
}

function cloneVec3(v, fallback = [0, 0, 0]) {
  const src = v || fallback;
  const out = new Float32Array(3);
  out[0] = src[0];
  out[1] = src[1];
  out[2] = src[2];
  return out;
}

function cloneQuat(q, fallback = [0, 0, 0, 1]) {
  const src = q || fallback;
  const out = new Float32Array(4);
  out[0] = src[0];
  out[1] = src[1];
  out[2] = src[2];
  out[3] = src[3] === undefined ? 1 : src[3];
  return out;
}

function cloneBounds(b) {
  if (!b) return null;
  return {
    min: cloneVec3(b.min),
    max: cloneVec3(b.max),
  };
}

function isValidBounds(b) {
  if (b === null || b === undefined) return true;
  if (typeof b !== "object" || !isFiniteVec(b.min, 3) || !isFiniteVec(b.max, 3)) {
    return false;
  }
  return (
    b.min[0] <= b.max[0] &&
    b.min[1] <= b.max[1] &&
    b.min[2] <= b.max[2]
  );
}

export function transformPointMat4(p, m, out) {
  const r = out || new Float32Array(3);
  const x = p[0];
  const y = p[1];
  const z = p[2];
  r[0] = m[0] * x + m[4] * y + m[8] * z + m[12];
  r[1] = m[1] * x + m[5] * y + m[9] * z + m[13];
  r[2] = m[2] * x + m[6] * y + m[10] * z + m[14];
  return r;
}

export function transformAabbMat4(localBounds, m) {
  if (!localBounds) return null;
  const cx = (localBounds.min[0] + localBounds.max[0]) * 0.5;
  const cy = (localBounds.min[1] + localBounds.max[1]) * 0.5;
  const cz = (localBounds.min[2] + localBounds.max[2]) * 0.5;
  const ex = (localBounds.max[0] - localBounds.min[0]) * 0.5;
  const ey = (localBounds.max[1] - localBounds.min[1]) * 0.5;
  const ez = (localBounds.max[2] - localBounds.min[2]) * 0.5;

  const wcx = m[0] * cx + m[4] * cy + m[8] * cz + m[12];
  const wcy = m[1] * cx + m[5] * cy + m[9] * cz + m[13];
  const wcz = m[2] * cx + m[6] * cy + m[10] * cz + m[14];

  const wex = Math.abs(m[0]) * ex + Math.abs(m[4]) * ey + Math.abs(m[8]) * ez;
  const wey = Math.abs(m[1]) * ex + Math.abs(m[5]) * ey + Math.abs(m[9]) * ez;
  const wez = Math.abs(m[2]) * ex + Math.abs(m[6]) * ey + Math.abs(m[10]) * ez;

  return {
    min: new Float32Array([wcx - wex, wcy - wey, wcz - wez]),
    max: new Float32Array([wcx + wex, wcy + wey, wcz + wez]),
  };
}

function unionBounds(a, b) {
  if (!a) return cloneBounds(b);
  if (!b) return cloneBounds(a);
  return {
    min: new Float32Array([
      Math.min(a.min[0], b.min[0]),
      Math.min(a.min[1], b.min[1]),
      Math.min(a.min[2], b.min[2]),
    ]),
    max: new Float32Array([
      Math.max(a.max[0], b.max[0]),
      Math.max(a.max[1], b.max[1]),
      Math.max(a.max[2], b.max[2]),
    ]),
  };
}

function computePositionsBounds(positions) {
  if (!positions || positions.length < 3) return null;
  let minX = Infinity;
  let minY = Infinity;
  let minZ = Infinity;
  let maxX = -Infinity;
  let maxY = -Infinity;
  let maxZ = -Infinity;
  for (let i = 0; i + 2 < positions.length; i += 3) {
    const x = positions[i];
    const y = positions[i + 1];
    const z = positions[i + 2];
    if (x < minX) minX = x;
    if (y < minY) minY = y;
    if (z < minZ) minZ = z;
    if (x > maxX) maxX = x;
    if (y > maxY) maxY = y;
    if (z > maxZ) maxZ = z;
  }
  if (!Number.isFinite(minX)) return null;
  return {
    min: new Float32Array([minX, minY, minZ]),
    max: new Float32Array([maxX, maxY, maxZ]),
  };
}

// ============================================================================
// SWB6-008: Deterministic RationalClock (zero wall-clock reads)
// ============================================================================

export class RationalClock {
  constructor(options = {}) {
    let initNum = 0n;
    let initDen = 60n;
    let useBigInt = false;
    let paused = false;

    if (typeof options === "number" || typeof options === "bigint") {
      useBigInt = typeof options === "bigint";
      const d = toBigIntChecked(options);
      if (d === null || d <= 0n) {
        throw new RangeError("INVALID_RATIONAL_DENOMINATOR: denominator must be a positive integer");
      }
      initDen = d;
    } else if (options && typeof options === "object") {
      useBigInt =
        Boolean(options.useBigInt) ||
        typeof options.num === "bigint" ||
        typeof options.den === "bigint";
      if (options.num !== undefined) {
        const n = toBigIntChecked(options.num);
        if (n === null || n < 0n) {
          throw new RangeError("INVALID_RATIONAL_NUMERATOR: numerator must be a non-negative integer");
        }
        initNum = n;
      }
      if (options.den !== undefined) {
        const d = toBigIntChecked(options.den);
        if (d === null || d <= 0n) {
          throw new RangeError("INVALID_RATIONAL_DENOMINATOR: denominator must be a positive integer");
        }
        initDen = d;
      }
      paused = Boolean(options.paused);
    }

    this._initNum = initNum;
    this._initDen = initDen;
    this._num = initNum;
    this._den = initDen;
    this._useBigInt = useBigInt;
    this._paused = paused;
    this._poseRevision = 0;
    this._stepCount = 0;
  }

  get num() {
    if (this._useBigInt || this._num > BigInt(Number.MAX_SAFE_INTEGER)) {
      return this._num;
    }
    return Number(this._num);
  }

  get den() {
    if (this._useBigInt || this._den > BigInt(Number.MAX_SAFE_INTEGER)) {
      return this._den;
    }
    return Number(this._den);
  }

  get numBigInt() {
    return this._num;
  }

  get denBigInt() {
    return this._den;
  }

  get paused() {
    return this._paused;
  }

  get poseRevision() {
    return this._poseRevision;
  }

  get stepCount() {
    return this._stepCount;
  }

  _formatNumber(bigVal) {
    if (this._useBigInt || bigVal > BigInt(Number.MAX_SAFE_INTEGER)) {
      return bigVal;
    }
    return Number(bigVal);
  }

  sample(posePayload = null) {
    const timeSec = Number(this._num) / Number(this._den);
    const canonicalFloat = toRationalStr(timeSec, 9);
    const f32Bits = float32BitHex(timeSec);
    const rationalKey = `${this._num.toString()}/${this._den.toString()}`;
    const payloadStr = posePayload === null || posePayload === undefined ? "" : `|p=${String(posePayload)}`;
    const poseHash = sha256HexSync(
      `jenevelle:clock:v6|${rationalKey}|rev=${this._poseRevision}|f32=${f32Bits}${payloadStr}`,
    );
    return {
      ok: true,
      num: this._formatNumber(this._num),
      den: this._formatNumber(this._den),
      numBigInt: this._num,
      denBigInt: this._den,
      rationalKey,
      timeSec,
      canonicalFloat,
      f32Bits,
      paused: this._paused,
      poseRevision: this._poseRevision,
      stepCount: this._stepCount,
      poseHash,
    };
  }

  pause() {
    this._paused = true;
    return this.sample();
  }

  resume() {
    this._paused = false;
    return this.sample();
  }

  reset(num = this._initNum, den = this._initDen) {
    const n = toBigIntChecked(num);
    const d = toBigIntChecked(den);
    if (n === null || n < 0n) {
      return { ok: false, code: "INVALID_RATIONAL_NUMERATOR", reason: "numerator must be non-negative integer" };
    }
    if (d === null || d <= 0n) {
      return { ok: false, code: "INVALID_RATIONAL_DENOMINATOR", reason: "denominator must be positive integer" };
    }
    this._num = n;
    this._den = d;
    this._paused = false;
    this._poseRevision = 0;
    this._stepCount = 0;
    return this.sample();
  }

  advance(deltaTicks, poseEvaluator = null) {
    let addNum = null;
    let addDen = this._initDen;

    if (typeof deltaTicks === "number" || typeof deltaTicks === "bigint") {
      addNum = toBigIntChecked(deltaTicks);
      if (addNum === null || addNum < 0n) {
        return {
          ok: false,
          code: "INVALID_TICK_DELTA",
          reason: "deltaTicks must be a non-negative integer",
          num: this.num,
          den: this.den,
          poseRevision: this._poseRevision,
        };
      }
    } else if (deltaTicks && typeof deltaTicks === "object") {
      const rawNum = deltaTicks.num ?? deltaTicks.deltaTicks ?? deltaTicks.ticks ?? deltaTicks.step;
      const rawDen = deltaTicks.den ?? this._initDen;
      addNum = toBigIntChecked(rawNum);
      addDen = toBigIntChecked(rawDen);
      if (addNum === null || addNum < 0n || addDen === null || addDen <= 0n) {
        return {
          ok: false,
          code: "INVALID_TICK_DELTA",
          reason: "rational delta requires non-negative integer num and positive integer den",
          num: this.num,
          den: this.den,
          poseRevision: this._poseRevision,
        };
      }
    } else {
      return {
        ok: false,
        code: "INVALID_TICK_DELTA",
        reason: "unsupported deltaTicks argument",
        num: this.num,
        den: this.den,
        poseRevision: this._poseRevision,
      };
    }

    this._stepCount += 1;

    if (!this._paused && addNum > 0n) {
      if (this._den === addDen) {
        this._num += addNum;
      } else {
        const nextNum = this._num * addDen + addNum * this._den;
        const nextDen = this._den * addDen;
        const g = gcdBigInt(nextNum, nextDen);
        this._num = nextNum / g;
        this._den = nextDen / g;
      }
      this._poseRevision += 1;
    }

    const baseSample = this.sample();
    if (typeof poseEvaluator === "function") {
      const posePayload = poseEvaluator(baseSample);
      return this.sample(posePayload);
    }
    return baseSample;
  }

  replay(tickSequence, poseEvaluator = null) {
    if (!Array.isArray(tickSequence)) {
      return {
        ok: false,
        code: "INVALID_TICK_SEQUENCE",
        reason: "tickSequence must be an array",
        frames: [],
      };
    }

    this.reset(this._initNum, this._initDen);
    const frames = [];

    for (let i = 0; i < tickSequence.length; i += 1) {
      const entry = tickSequence[i];
      let stepResult;
      if (entry === "pause") {
        this._stepCount += 1;
        this._paused = true;
        const base = this.sample();
        stepResult = typeof poseEvaluator === "function" ? this.sample(poseEvaluator(base)) : base;
      } else if (entry === "resume") {
        this._stepCount += 1;
        this._paused = false;
        const base = this.sample();
        stepResult = typeof poseEvaluator === "function" ? this.sample(poseEvaluator(base)) : base;
      } else if (typeof entry === "number" || typeof entry === "bigint") {
        stepResult = this.advance(entry, poseEvaluator);
      } else if (entry && typeof entry === "object") {
        const op = entry.type || entry.action || entry.op || "advance";
        if (op === "pause") {
          this._stepCount += 1;
          this._paused = true;
          const base = this.sample();
          stepResult = typeof poseEvaluator === "function" ? this.sample(poseEvaluator(base)) : base;
        } else if (op === "resume") {
          this._stepCount += 1;
          this._paused = false;
          const base = this.sample();
          stepResult = typeof poseEvaluator === "function" ? this.sample(poseEvaluator(base)) : base;
        } else if (op === "advance" || op === "tick") {
          stepResult = this.advance(entry, poseEvaluator);
        } else {
          return {
            ok: false,
            code: "UNKNOWN_REPLAY_OP",
            reason: `unsupported replay op at index ${i}: ${String(op)}`,
            failedIndex: i,
            frames,
          };
        }
      } else {
        return {
          ok: false,
          code: "INVALID_REPLAY_ENTRY",
          reason: `invalid replay entry at index ${i}`,
          failedIndex: i,
          frames,
        };
      }

      if (!stepResult.ok) {
        return {
          ok: false,
          code: stepResult.code,
          reason: stepResult.reason,
          failedIndex: i,
          frames,
        };
      }
      frames.push(stepResult);
    }

    const digestInput = frames
      .map((f) => `${f.rationalKey}:${f.f32Bits}:${f.poseRevision}:${f.poseHash}:${f.paused ? 1 : 0}`)
      .join(";");
    const sequenceHash = sha256HexSync(`jenevelle:replay:v6|${digestInput}`);

    return {
      ok: true,
      frames,
      finalSample: frames.length > 0 ? frames[frames.length - 1] : this.sample(),
      sequenceHash,
    };
  }
}

// ============================================================================
// SWB6-001, SWB6-002, SWB6-007: JenevelleScene (atomic batches, dirty subtrees, LOD)
// ============================================================================

function normalizeLodTiers(tiers) {
  if (tiers === undefined || tiers === null) return [];
  if (!Array.isArray(tiers)) return null;
  const out = [];
  for (let i = 0; i < tiers.length; i += 1) {
    const t = tiers[i];
    if (!t || typeof t !== "object") return null;
    const hasMax = t.maxDistance !== undefined;
    const hasMin = t.minDistance !== undefined || t.distance !== undefined;
    const maxDistance = hasMax ? Number(t.maxDistance) : Infinity;
    const minDistance =
      t.minDistance !== undefined
        ? Number(t.minDistance)
        : t.distance !== undefined
          ? Number(t.distance)
          : 0;
    if (Number.isNaN(maxDistance) || maxDistance < 0) return null;
    if (!Number.isFinite(minDistance) || minDistance < 0) return null;
    if (hasMax && minDistance > maxDistance) return null;
    const rawMask = t.layers !== undefined ? t.layers : t.mask;
    const layers = rawMask === undefined ? null : (rawMask >>> 0);
    out.push({
      id: t.id ?? t.tierId ?? t.meshId ?? i,
      tierIndex: i,
      maxDistance,
      minDistance,
      hasMaxDistance: hasMax,
      hasMinDistance: hasMin,
      layers,
      meshId: t.meshId ?? t.id ?? null,
      detail: t.detail ?? null,
    });
  }
  return out;
}

function hashCommittedScene(revision, nodesMap) {
  const ids = Array.from(nodesMap.keys()).sort((a, b) => a - b);
  const parts = [`rev=${revision}`, `count=${ids.length}`];
  for (let i = 0; i < ids.length; i += 1) {
    const n = nodesMap.get(ids[i]);
    const localHex = Array.from(new Uint32Array(n.localMatrix.buffer))
      .map((u) => u.toString(16).padStart(8, "0"))
      .join("");
    const worldHex = Array.from(new Uint32Array(n.worldMatrix.buffer))
      .map((u) => u.toString(16).padStart(8, "0"))
      .join("");
    parts.push(
      `${n.id}:${n.parentId === null ? "root" : n.parentId}:${n.layers >>> 0}:${n.visible ? 1 : 0}:${localHex}:${worldHex}`,
    );
  }
  return sha256HexSync(parts.join("|"));
}

export class JenevelleScene {
  constructor() {
    this._nodes = new Map();
    this._revision = 0;
    this._nextNodeId = 1;
    this._lastMatrixMulCount = 0;
    this._recomputedNodeIds = [];
    this._lastPerNodeMulCount = new Map();
  }

  get revision() {
    return this._revision;
  }

  get nodeCount() {
    return this._nodes.size;
  }

  get lastMatrixMulCount() {
    return this._lastMatrixMulCount;
  }

  get recomputedNodeIds() {
    return this._recomputedNodeIds.slice();
  }

  getLastPerNodeMulCount(nodeId) {
    return this._lastPerNodeMulCount.get(nodeId) || 0;
  }

  hasNode(id) {
    return this._nodes.has(id);
  }

  getNode(id) {
    return this._nodes.get(id) || null;
  }

  getNodeIds() {
    return Array.from(this._nodes.keys()).sort((a, b) => a - b);
  }

  createNode(spec = {}) {
    const res = this.commitBatch([{ type: "create", ...spec }]);
    if (!res.ok) {
      const err = new RangeError(`${res.code}: ${res.reason}`);
      err.code = res.code;
      throw err;
    }
    return res.createdIds[0];
  }

  removeNode(id, options = {}) {
    return this.commitBatch([
      { type: "remove", id, recursive: options.recursive !== undefined ? Boolean(options.recursive) : true },
    ]);
  }

  reparentNode(id, parentId) {
    return this.commitBatch([{ type: "reparent", id, parentId }]);
  }

  setTransform(id, trs = {}) {
    return this.commitBatch([{ type: "transform", id, ...trs }]);
  }

  updateNode(id, props = {}) {
    return this.commitBatch([{ type: "update", id, ...props }]);
  }

  _validateBatch(edits) {
    if (!Array.isArray(edits)) {
      return { ok: false, code: "INVALID_BATCH", reason: "edits must be an array", failedEditIndex: -1 };
    }

    const stagedParents = new Map();
    const stagedChildren = new Map();
    for (const [id, node] of this._nodes.entries()) {
      stagedParents.set(id, node.parentId);
      stagedChildren.set(id, new Set(node.children));
    }

    let stagedNextId = this._nextNodeId;
    const resolvedEdits = [];

    const hasCycleFrom = (childId, proposedParentId) => {
      if (proposedParentId === null) return false;
      if (proposedParentId === childId) return true;
      let cursor = proposedParentId;
      let steps = 0;
      const limit = stagedParents.size + 1;
      while (cursor !== null && cursor !== undefined) {
        if (cursor === childId) return true;
        steps += 1;
        if (steps > limit) return true;
        cursor = stagedParents.get(cursor);
      }
      return false;
    };

    const removeRecursiveStaged = (rootId) => {
      const stack = [rootId];
      const removed = [];
      const oldParent = stagedParents.get(rootId);
      if (oldParent !== null && oldParent !== undefined) {
        const siblings = stagedChildren.get(oldParent);
        if (siblings) siblings.delete(rootId);
      }
      while (stack.length > 0) {
        const cur = stack.pop();
        if (!stagedParents.has(cur)) continue;
        removed.push(cur);
        const kids = stagedChildren.get(cur);
        if (kids) {
          for (const k of kids) stack.push(k);
        }
        stagedParents.delete(cur);
        stagedChildren.delete(cur);
      }
      return removed;
    };

    for (let i = 0; i < edits.length; i += 1) {
      const edit = edits[i];
      if (!edit || typeof edit !== "object") {
        return { ok: false, code: "INVALID_EDIT", reason: `edit[${i}] must be an object`, failedEditIndex: i };
      }

      const rawType = edit.type || edit.op;
      if (rawType === "create" || rawType === "add") {
        let id = edit.id;
        if (id === undefined || id === null) {
          while (stagedParents.has(stagedNextId)) stagedNextId += 1;
          id = stagedNextId;
          stagedNextId += 1;
        } else {
          if (!Number.isSafeInteger(id) || id <= 0 || id > INT32_MAX) {
            return {
              ok: false,
              code: "INVALID_NODE_ID",
              reason: `edit[${i}] has invalid node id ${String(id)}`,
              failedEditIndex: i,
            };
          }
          if (stagedParents.has(id)) {
            return {
              ok: false,
              code: "DUPLICATE_NODE_ID",
              reason: `edit[${i}] duplicates existing node id ${id}`,
              failedEditIndex: i,
            };
          }
          if (id >= stagedNextId) stagedNextId = id + 1;
        }

        const parentId = edit.parentId === undefined ? null : edit.parentId;
        if (parentId !== null) {
          if (!Number.isSafeInteger(parentId) || !stagedParents.has(parentId)) {
            return {
              ok: false,
              code: "INVALID_PARENT_REF",
              reason: `edit[${i}] references missing parent ${String(parentId)}`,
              failedEditIndex: i,
            };
          }
        }

        if (edit.position !== undefined && !isFiniteVec(edit.position, 3)) {
          return { ok: false, code: "NON_FINITE_TRANSFORM", reason: `edit[${i}] has non-finite position`, failedEditIndex: i };
        }
        if (edit.rotation !== undefined && !isFiniteVec(edit.rotation, 4)) {
          return { ok: false, code: "NON_FINITE_TRANSFORM", reason: `edit[${i}] has non-finite rotation`, failedEditIndex: i };
        }
        if (edit.scale !== undefined && !isFiniteVec(edit.scale, 3)) {
          return { ok: false, code: "NON_FINITE_TRANSFORM", reason: `edit[${i}] has non-finite scale`, failedEditIndex: i };
        }
        if (edit.localMatrix !== undefined && !isFiniteVec(edit.localMatrix, 16)) {
          return { ok: false, code: "NON_FINITE_TRANSFORM", reason: `edit[${i}] has non-finite localMatrix`, failedEditIndex: i };
        }
        if (!isValidBounds(edit.localBounds)) {
          return { ok: false, code: "INVALID_BOUNDS", reason: `edit[${i}] has invalid localBounds`, failedEditIndex: i };
        }
        const lodTiers = normalizeLodTiers(edit.lodTiers);
        if (lodTiers === null) {
          return { ok: false, code: "INVALID_LOD_TIERS", reason: `edit[${i}] has invalid lodTiers`, failedEditIndex: i };
        }

        stagedParents.set(id, parentId);
        stagedChildren.set(id, new Set());
        if (parentId !== null) {
          stagedChildren.get(parentId).add(id);
        }
        resolvedEdits.push({ kind: "create", id, parentId, edit, lodTiers });
      } else if (rawType === "remove" || rawType === "delete") {
        const id = edit.id;
        if (!Number.isSafeInteger(id) || !stagedParents.has(id)) {
          return {
            ok: false,
            code: "INVALID_NODE_REF",
            reason: `edit[${i}] remove references missing node ${String(id)}`,
            failedEditIndex: i,
          };
        }
        const recursive = edit.recursive !== undefined ? Boolean(edit.recursive) : true;
        const kids = stagedChildren.get(id);
        if (!recursive && kids && kids.size > 0) {
          return {
            ok: false,
            code: "NODE_HAS_CHILDREN",
            reason: `edit[${i}] non-recursive remove on node ${id} with children`,
            failedEditIndex: i,
          };
        }
        const removedIds = removeRecursiveStaged(id);
        resolvedEdits.push({ kind: "remove", id, removedIds });
      } else if (rawType === "reparent" || rawType === "setParent") {
        const id = edit.id;
        const parentId = edit.parentId === undefined ? null : edit.parentId;
        if (!Number.isSafeInteger(id) || !stagedParents.has(id)) {
          return {
            ok: false,
            code: "INVALID_NODE_REF",
            reason: `edit[${i}] reparent references missing node ${String(id)}`,
            failedEditIndex: i,
          };
        }
        if (parentId !== null) {
          if (!Number.isSafeInteger(parentId) || !stagedParents.has(parentId)) {
            return {
              ok: false,
              code: "INVALID_PARENT_REF",
              reason: `edit[${i}] reparent references missing parent ${String(parentId)}`,
              failedEditIndex: i,
            };
          }
          if (parentId === id) {
            return {
              ok: false,
              code: "PARENT_CYCLE",
              reason: `edit[${i}] creates self-parent cycle on node ${id}`,
              failedEditIndex: i,
            };
          }
          if (hasCycleFrom(id, parentId)) {
            return {
              ok: false,
              code: "PARENT_CYCLE",
              reason: `edit[${i}] creates parent cycle between node ${id} and ${parentId}`,
              failedEditIndex: i,
            };
          }
        }
        const oldParent = stagedParents.get(id);
        if (oldParent !== null && oldParent !== undefined) {
          stagedChildren.get(oldParent)?.delete(id);
        }
        stagedParents.set(id, parentId);
        if (parentId !== null) {
          stagedChildren.get(parentId).add(id);
        }
        resolvedEdits.push({ kind: "reparent", id, parentId });
      } else if (rawType === "transform" || rawType === "setTransform" || rawType === "move") {
        const id = edit.id;
        if (!Number.isSafeInteger(id) || !stagedParents.has(id)) {
          return {
            ok: false,
            code: "INVALID_NODE_REF",
            reason: `edit[${i}] transform references missing node ${String(id)}`,
            failedEditIndex: i,
          };
        }
        if (edit.position !== undefined && !isFiniteVec(edit.position, 3)) {
          return { ok: false, code: "NON_FINITE_TRANSFORM", reason: `edit[${i}] has non-finite position`, failedEditIndex: i };
        }
        if (edit.rotation !== undefined && !isFiniteVec(edit.rotation, 4)) {
          return { ok: false, code: "NON_FINITE_TRANSFORM", reason: `edit[${i}] has non-finite rotation`, failedEditIndex: i };
        }
        if (edit.scale !== undefined && !isFiniteVec(edit.scale, 3)) {
          return { ok: false, code: "NON_FINITE_TRANSFORM", reason: `edit[${i}] has non-finite scale`, failedEditIndex: i };
        }
        if (edit.localMatrix !== undefined && !isFiniteVec(edit.localMatrix, 16)) {
          return { ok: false, code: "NON_FINITE_TRANSFORM", reason: `edit[${i}] has non-finite localMatrix`, failedEditIndex: i };
        }
        resolvedEdits.push({ kind: "transform", id, edit });
      } else if (rawType === "update" || rawType === "setProperties") {
        const id = edit.id;
        if (!Number.isSafeInteger(id) || !stagedParents.has(id)) {
          return {
            ok: false,
            code: "INVALID_NODE_REF",
            reason: `edit[${i}] update references missing node ${String(id)}`,
            failedEditIndex: i,
          };
        }
        if (edit.localBounds !== undefined && !isValidBounds(edit.localBounds)) {
          return { ok: false, code: "INVALID_BOUNDS", reason: `edit[${i}] has invalid localBounds`, failedEditIndex: i };
        }
        let lodTiers = undefined;
        if (edit.lodTiers !== undefined) {
          lodTiers = normalizeLodTiers(edit.lodTiers);
          if (lodTiers === null) {
            return { ok: false, code: "INVALID_LOD_TIERS", reason: `edit[${i}] has invalid lodTiers`, failedEditIndex: i };
          }
        }
        resolvedEdits.push({ kind: "update", id, edit, lodTiers });
      } else {
        return {
          ok: false,
          code: "UNKNOWN_EDIT_TYPE",
          reason: `edit[${i}] has unknown type ${String(rawType)}`,
          failedEditIndex: i,
        };
      }
    }

    // Global acyclicity and parent-existence post-check on staged topology.
    const maxHops = stagedParents.size;
    for (const id of stagedParents.keys()) {
      let cur = stagedParents.get(id);
      let hops = 0;
      while (cur !== null) {
        if (!stagedParents.has(cur)) {
          return {
            ok: false,
            code: "INVALID_PARENT_REF",
            reason: `post-check found dangling parent ${String(cur)} for node ${id}`,
            failedEditIndex: edits.length - 1,
          };
        }
        hops += 1;
        if (hops > maxHops) {
          return {
            ok: false,
            code: "PARENT_CYCLE",
            reason: `post-check detected cycle involving node ${id}`,
            failedEditIndex: edits.length - 1,
          };
        }
        cur = stagedParents.get(cur);
      }
    }

    return { ok: true, resolvedEdits, stagedNextId };
  }

  _markSubtreeWorldDirty(rootId) {
    const stack = [rootId];
    while (stack.length > 0) {
      const id = stack.pop();
      const node = this._nodes.get(id);
      if (!node) continue;
      node.dirtyWorld = true;
      for (let i = 0; i < node.children.length; i += 1) {
        stack.push(node.children[i]);
      }
    }
  }

  commitBatch(edits) {
    const validation = this._validateBatch(edits);
    if (!validation.ok) {
      return {
        ok: false,
        code: validation.code,
        reason: validation.reason,
        failedEditIndex: validation.failedEditIndex,
        revision: this._revision,
      };
    }

    const createdIds = [];
    const affectedIds = new Set();

    for (let i = 0; i < validation.resolvedEdits.length; i += 1) {
      const op = validation.resolvedEdits[i];

      if (op.kind === "create") {
        const e = op.edit;
        const pos = cloneVec3(e.position, [0, 0, 0]);
        const rot = cloneQuat(e.rotation, [0, 0, 0, 1]);
        const scl = cloneVec3(e.scale, [1, 1, 1]);
        const localMatrix = e.localMatrix
          ? new Float32Array(e.localMatrix.slice(0, 16))
          : mat4FromTRS(pos, rot, scl);
        const derivedBounds =
          e.localBounds !== undefined
            ? cloneBounds(e.localBounds)
            : e.mesh && e.mesh.bounds
              ? cloneBounds(e.mesh.bounds)
              : e.mesh && e.mesh.positions
                ? computePositionsBounds(e.mesh.positions)
                : null;

        const node = {
          id: op.id,
          name: e.name !== undefined ? String(e.name) : `node_${op.id}`,
          parentId: op.parentId,
          children: [],
          position: pos,
          rotation: rot,
          scale: scl,
          hasExplicitMatrix: Boolean(e.localMatrix),
          localMatrix,
          worldMatrix: mat4Identity(),
          localBounds: derivedBounds,
          worldBounds: null,
          layers: e.layers !== undefined ? (e.layers >>> 0) : 1,
          visible: e.visible !== undefined ? Boolean(e.visible) : true,
          castShadow: e.castShadow !== undefined ? Boolean(e.castShadow) : true,
          lodTiers: op.lodTiers,
          pickable: e.pickable !== undefined ? Boolean(e.pickable) : true,
          isHelper: e.isHelper !== undefined ? Boolean(e.isHelper) : false,
          mesh: e.mesh || null,
          instancedMesh: e.instancedMesh || null,
          skin: e.skin || null,
          geometryRevision: e.geometryRevision ?? 0,
          poseRevision: e.poseRevision ?? 0,
          worldRevision: 0,
          userData: e.userData !== undefined ? e.userData : null,
          dirtyLocal: false,
          dirtyWorld: true,
        };

        this._nodes.set(op.id, node);
        if (op.parentId !== null) {
          const parent = this._nodes.get(op.parentId);
          parent.children.push(op.id);
        }
        createdIds.push(op.id);
        affectedIds.add(op.id);
      } else if (op.kind === "remove") {
        const root = this._nodes.get(op.id);
        if (root && root.parentId !== null) {
          const parent = this._nodes.get(root.parentId);
          if (parent) {
            const idx = parent.children.indexOf(op.id);
            if (idx !== -1) parent.children.splice(idx, 1);
          }
        }
        for (let r = 0; r < op.removedIds.length; r += 1) {
          this._nodes.delete(op.removedIds[r]);
          affectedIds.add(op.removedIds[r]);
        }
      } else if (op.kind === "reparent") {
        const node = this._nodes.get(op.id);
        if (node.parentId !== op.parentId) {
          if (node.parentId !== null) {
            const oldParent = this._nodes.get(node.parentId);
            if (oldParent) {
              const idx = oldParent.children.indexOf(op.id);
              if (idx !== -1) oldParent.children.splice(idx, 1);
            }
          }
          node.parentId = op.parentId;
          if (op.parentId !== null) {
            const newParent = this._nodes.get(op.parentId);
            newParent.children.push(op.id);
          }
          this._markSubtreeWorldDirty(op.id);
          affectedIds.add(op.id);
        }
      } else if (op.kind === "transform") {
        const node = this._nodes.get(op.id);
        const e = op.edit;
        if (e.localMatrix !== undefined) {
          node.localMatrix.set(e.localMatrix.slice(0, 16));
          node.hasExplicitMatrix = true;
          node.dirtyLocal = false;
        } else {
          if (e.position !== undefined) {
            node.position[0] = e.position[0];
            node.position[1] = e.position[1];
            node.position[2] = e.position[2];
          }
          if (e.rotation !== undefined) {
            node.rotation[0] = e.rotation[0];
            node.rotation[1] = e.rotation[1];
            node.rotation[2] = e.rotation[2];
            node.rotation[3] = e.rotation[3];
          }
          if (e.scale !== undefined) {
            node.scale[0] = e.scale[0];
            node.scale[1] = e.scale[1];
            node.scale[2] = e.scale[2];
          }
          node.hasExplicitMatrix = false;
          node.dirtyLocal = true;
        }
        this._markSubtreeWorldDirty(op.id);
        affectedIds.add(op.id);
      } else if (op.kind === "update") {
        const node = this._nodes.get(op.id);
        const e = op.edit;
        if (e.name !== undefined) node.name = String(e.name);
        if (e.layers !== undefined) node.layers = e.layers >>> 0;
        if (e.visible !== undefined) node.visible = Boolean(e.visible);
        if (e.castShadow !== undefined) node.castShadow = Boolean(e.castShadow);
        if (e.pickable !== undefined) node.pickable = Boolean(e.pickable);
        if (e.isHelper !== undefined) node.isHelper = Boolean(e.isHelper);
        if (op.lodTiers !== undefined) node.lodTiers = op.lodTiers;
        if (e.localBounds !== undefined) {
          node.localBounds = cloneBounds(e.localBounds);
          if (!node.dirtyWorld) {
            node.worldBounds = transformAabbMat4(node.localBounds, node.worldMatrix);
          }
        }
        if (e.mesh !== undefined) {
          node.mesh = e.mesh;
          node.geometryRevision += 1;
          if (e.localBounds === undefined && e.mesh) {
            node.localBounds = e.mesh.bounds
              ? cloneBounds(e.mesh.bounds)
              : e.mesh.positions
                ? computePositionsBounds(e.mesh.positions)
                : node.localBounds;
            if (!node.dirtyWorld) {
              node.worldBounds = transformAabbMat4(node.localBounds, node.worldMatrix);
            }
          }
        }
        if (e.instancedMesh !== undefined) {
          node.instancedMesh = e.instancedMesh;
          node.geometryRevision += 1;
        }
        if (e.skin !== undefined) {
          node.skin = e.skin;
          node.poseRevision += 1;
        }
        if (e.geometryRevision !== undefined) node.geometryRevision = e.geometryRevision;
        if (e.poseRevision !== undefined) node.poseRevision = e.poseRevision;
        if (e.userData !== undefined) node.userData = e.userData;
        affectedIds.add(op.id);
      }
    }

    this._nextNodeId = validation.stagedNextId;
    this._revision += 1;

    return {
      ok: true,
      revision: this._revision,
      createdIds,
      affectedIds: Array.from(affectedIds).sort((a, b) => a - b),
    };
  }

  updateWorldMatrices() {
    this._lastMatrixMulCount = 0;
    this._recomputedNodeIds = [];
    this._lastPerNodeMulCount = new Map();

    // Topological traversal from roots (ordered deterministically by stable node ID).
    const roots = [];
    for (const node of this._nodes.values()) {
      this._lastPerNodeMulCount.set(node.id, 0);
      if (node.parentId === null) roots.push(node.id);
    }
    roots.sort((a, b) => a - b);

    const visit = (nodeId, parentWorld, ancestorDirty) => {
      const node = this._nodes.get(nodeId);
      if (!node) return;
      const needsUpdate = ancestorDirty || node.dirtyLocal || node.dirtyWorld;

      if (needsUpdate) {
        if (node.dirtyLocal && !node.hasExplicitMatrix) {
          mat4FromTRS(node.position, node.rotation, node.scale, node.localMatrix);
          node.dirtyLocal = false;
        }
        if (parentWorld === null) {
          node.worldMatrix.set(node.localMatrix);
        } else {
          mat4Multiply(parentWorld, node.localMatrix, node.worldMatrix);
        }
        node.dirtyWorld = false;
        node.worldRevision += 1;
        node.worldBounds = this._computeNodeWorldBounds(node);
        this._lastMatrixMulCount += 1;
        this._lastPerNodeMulCount.set(node.id, 1);
        this._recomputedNodeIds.push(node.id);
      }

      if (node.children.length > 0) {
        const sortedKids = node.children.slice().sort((a, b) => a - b);
        for (let i = 0; i < sortedKids.length; i += 1) {
          visit(sortedKids[i], node.worldMatrix, needsUpdate);
        }
      }
    };

    for (let i = 0; i < roots.length; i += 1) {
      visit(roots[i], null, false);
    }

    return {
      revision: this._revision,
      matrixMulCount: this._lastMatrixMulCount,
      recomputedNodeIds: this._recomputedNodeIds.slice(),
    };
  }

  _computeNodeWorldBounds(node) {
    if (node.instancedMesh && typeof node.instancedMesh.getVisibleInstances === "function") {
      const baseBounds =
        node.localBounds ||
        (node.instancedMesh.geometry && node.instancedMesh.geometry.bounds) ||
        (node.mesh && node.mesh.bounds) ||
        null;
      if (baseBounds) {
        const instances = node.instancedMesh.getVisibleInstances();
        let acc = null;
        const combined = new Float32Array(16);
        for (let i = 0; i < instances.length; i += 1) {
          mat4Multiply(node.worldMatrix, instances[i].transform, combined);
          acc = unionBounds(acc, transformAabbMat4(baseBounds, combined));
        }
        if (acc) return acc;
      }
    }
    if (node.localBounds) {
      return transformAabbMat4(node.localBounds, node.worldMatrix);
    }
    return null;
  }

  selectLod(nodeId, cameraPos, viewMask = 0xffffffff) {
    const node = this._nodes.get(nodeId);
    const mask = viewMask >>> 0;
    if (!node || !node.visible) {
      return {
        ok: false,
        code: !node ? "INVALID_NODE_REF" : "NODE_HIDDEN",
        nodeId,
        activeTier: null,
        tierIndex: -1,
        visible: false,
        distance: Infinity,
      };
    }

    const wx = node.worldMatrix[12];
    const wy = node.worldMatrix[13];
    const wz = node.worldMatrix[14];
    const distance = Math.hypot(cameraPos[0] - wx, cameraPos[1] - wy, cameraPos[2] - wz);

    const tiers = node.lodTiers || [];
    if (tiers.length === 0) {
      const nodeVisible = ((node.layers >>> 0) & mask) !== 0;
      return {
        ok: true,
        nodeId,
        activeTier: null,
        tierIndex: -1,
        visible: nodeVisible,
        distance,
      };
    }

    const usesMaxDistance = tiers.some((t) => t.hasMaxDistance);
    const isTierEnabled = (tier) => {
      const tierMask = tier.layers !== null ? tier.layers : (node.layers >>> 0);
      return ((tierMask >>> 0) & mask) !== 0;
    };

    if (usesMaxDistance) {
      // Ordered by ascending maxDistance (finest detail first).
      const ordered = tiers.slice().sort((a, b) => {
        if (a.maxDistance !== b.maxDistance) return a.maxDistance - b.maxDistance;
        return a.tierIndex - b.tierIndex;
      });
      for (let i = 0; i < ordered.length; i += 1) {
        const tier = ordered[i];
        if (distance <= tier.maxDistance && distance >= tier.minDistance) {
          if (isTierEnabled(tier)) {
            return {
              ok: true,
              nodeId,
              activeTier: { ...tier },
              tierIndex: tier.tierIndex,
              visible: true,
              distance,
            };
          }
        }
      }
      return {
        ok: true,
        nodeId,
        activeTier: null,
        tierIndex: -1,
        visible: false,
        distance,
      };
    }

    // Distance-threshold mode: tiers specify minDistance (e.g., 0, 15, 40).
    // Find the finest matching threshold <= distance; if its layer mask is disabled,
    // never activate it and instead step to the next coarser enabled tier if available.
    const ordered = tiers.slice().sort((a, b) => {
      if (a.minDistance !== b.minDistance) return a.minDistance - b.minDistance;
      return a.tierIndex - b.tierIndex;
    });
    let matchedIdx = -1;
    for (let i = 0; i < ordered.length; i += 1) {
      if (distance >= ordered[i].minDistance) {
        matchedIdx = i;
      }
    }
    if (matchedIdx >= 0) {
      for (let i = matchedIdx; i < ordered.length; i += 1) {
        if (isTierEnabled(ordered[i])) {
          return {
            ok: true,
            nodeId,
            activeTier: { ...ordered[i] },
            tierIndex: ordered[i].tierIndex,
            visible: true,
            distance,
          };
        }
      }
    }

    return {
      ok: true,
      nodeId,
      activeTier: null,
      tierIndex: -1,
      visible: false,
      distance,
    };
  }

  getSnapshot() {
    const ids = this.getNodeIds();
    const nodes = [];
    const worldMatrices = new Map();
    const worldBounds = new Map();

    for (let i = 0; i < ids.length; i += 1) {
      const n = this._nodes.get(ids[i]);
      const localMatCopy = new Float32Array(n.localMatrix);
      const worldMatCopy = new Float32Array(n.worldMatrix);
      const localBoundsCopy = cloneBounds(n.localBounds);
      const worldBoundsCopy = cloneBounds(n.worldBounds);

      const frozenNode = Object.freeze({
        id: n.id,
        name: n.name,
        parentId: n.parentId,
        children: Object.freeze(n.children.slice()),
        position: new Float32Array(n.position),
        rotation: new Float32Array(n.rotation),
        scale: new Float32Array(n.scale),
        localMatrix: localMatCopy,
        worldMatrix: worldMatCopy,
        localBounds: localBoundsCopy ? Object.freeze(localBoundsCopy) : null,
        worldBounds: worldBoundsCopy ? Object.freeze(worldBoundsCopy) : null,
        layers: n.layers >>> 0,
        visible: n.visible,
        castShadow: n.castShadow,
        lodTiers: Object.freeze(n.lodTiers.map((t) => Object.freeze({ ...t }))),
        pickable: n.pickable,
        isHelper: n.isHelper,
        worldRevision: n.worldRevision,
        geometryRevision: n.geometryRevision,
        poseRevision: n.poseRevision,
      });

      nodes.push(frozenNode);
      worldMatrices.set(n.id, new Float32Array(worldMatCopy));
      worldBounds.set(n.id, worldBoundsCopy ? Object.freeze(cloneBounds(worldBoundsCopy)) : null);
    }

    return Object.freeze({
      revision: this._revision,
      nodes: Object.freeze(nodes),
      worldMatrices,
      worldBounds,
      snapshotHash: hashCommittedScene(this._revision, this._nodes),
    });
  }
}

// ============================================================================
// SWB6-003: Backend Clip Depth Projection (WebGL2 [-1, 1] vs WebGPU [0, 1])
// ============================================================================

function normalizeBackend(backend) {
  const b = String(backend || "webgl2").toLowerCase();
  if (b === "webgl2" || b === "webgl" || b === "opengl" || b === "gl") return "webgl2";
  if (b === "webgpu" || b === "wgpu") return "webgpu";
  return null;
}

export function createProjectionMatrix(camera, backend = "webgl2", out) {
  const normBackend = normalizeBackend(backend);
  if (!normBackend) {
    const err = new RangeError(`UNSUPPORTED_BACKEND: expected webgl2 or webgpu, got ${String(backend)}`);
    err.code = "UNSUPPORTED_BACKEND";
    throw err;
  }
  if (!camera || typeof camera !== "object") {
    const err = new RangeError("INVALID_CAMERA: camera descriptor required");
    err.code = "INVALID_CAMERA";
    throw err;
  }

  const type = String(camera.type || (camera.left !== undefined ? "orthographic" : "perspective")).toLowerCase();
  const near = Number(camera.near);
  const far = Number(camera.far);
  if (!Number.isFinite(near) || !Number.isFinite(far) || near >= far) {
    const err = new RangeError("INVALID_CLIP_PLANES: require finite near < far");
    err.code = "INVALID_CLIP_PLANES";
    throw err;
  }

  const m = out || new Float32Array(16);

  if (type === "perspective") {
    if (near <= 0) {
      const err = new RangeError("INVALID_NEAR_PLANE: perspective camera requires near > 0");
      err.code = "INVALID_NEAR_PLANE";
      throw err;
    }
    const aspect = Number(camera.aspect ?? 1);
    if (!Number.isFinite(aspect) || aspect <= 0) {
      const err = new RangeError("INVALID_ASPECT: perspective camera requires finite aspect > 0");
      err.code = "INVALID_ASPECT";
      throw err;
    }
    let fovYRad;
    if (camera.fovYRad !== undefined) {
      fovYRad = Number(camera.fovYRad);
    } else if (camera.fovDeg !== undefined) {
      fovYRad = (Number(camera.fovDeg) * Math.PI) / 180;
    } else if (camera.fov !== undefined) {
      const raw = Number(camera.fov);
      if (camera.fovUnit === "rad") fovYRad = raw;
      else if (camera.fovUnit === "deg") fovYRad = (raw * Math.PI) / 180;
      else fovYRad = raw > Math.PI ? (raw * Math.PI) / 180 : raw;
    } else {
      fovYRad = Math.PI / 3;
    }
    if (!Number.isFinite(fovYRad) || fovYRad <= 0 || fovYRad >= Math.PI) {
      const err = new RangeError("INVALID_FOV: perspective fovYRad must lie strictly within (0, pi)");
      err.code = "INVALID_FOV";
      throw err;
    }

    if (normBackend === "webgl2") {
      return mat4Perspective(fovYRad, aspect, near, far, m);
    }

    // WebGPU clip-Z in [0, 1] for right-handed view space (-near -> 0, -far -> +1).
    const f = 1.0 / Math.tan(fovYRad * 0.5);
    const nf = 1.0 / (near - far);
    m.fill(0);
    m[0] = f / aspect;
    m[5] = f;
    m[10] = far * nf;
    m[11] = -1.0;
    m[14] = far * near * nf;
    return m;
  }

  if (type === "orthographic" || type === "ortho") {
    const left = Number(camera.left);
    const right = Number(camera.right);
    const bottom = Number(camera.bottom);
    const top = Number(camera.top);
    if (
      !Number.isFinite(left) ||
      !Number.isFinite(right) ||
      !Number.isFinite(bottom) ||
      !Number.isFinite(top) ||
      left >= right ||
      bottom >= top
    ) {
      const err = new RangeError("INVALID_ORTHO_BOUNDS: require finite left < right and bottom < top");
      err.code = "INVALID_ORTHO_BOUNDS";
      throw err;
    }

    if (normBackend === "webgl2") {
      return mat4Ortho(left, right, bottom, top, near, far, m);
    }

    // WebGPU clip-Z in [0, 1] (-near -> 0, -far -> +1).
    const lr = 1.0 / (left - right);
    const bt = 1.0 / (bottom - top);
    const nf = 1.0 / (near - far);
    m.fill(0);
    m[0] = -2.0 * lr;
    m[5] = -2.0 * bt;
    m[10] = nf;
    m[12] = (left + right) * lr;
    m[13] = (top + bottom) * bt;
    m[14] = near * nf;
    m[15] = 1.0;
    return m;
  }

  const err = new RangeError(`UNKNOWN_CAMERA_TYPE: ${type}`);
  err.code = "UNKNOWN_CAMERA_TYPE";
  throw err;
}

export function projectPointForBackend(p, mvp, backend = "webgl2", width = 1, height = 1) {
  const normBackend = normalizeBackend(backend) || "webgl2";
  const px = p[0];
  const py = p[1];
  const pz = p[2];
  const cx = mvp[0] * px + mvp[4] * py + mvp[8] * pz + mvp[12];
  const cy = mvp[1] * px + mvp[5] * py + mvp[9] * pz + mvp[13];
  const cz = mvp[2] * px + mvp[6] * py + mvp[10] * pz + mvp[14];
  const cw = mvp[3] * px + mvp[7] * py + mvp[11] * pz + mvp[15];
  const invW = Math.abs(cw) > 1e-8 ? 1.0 / cw : 0.0;
  const ndcX = cx * invW;
  const ndcY = cy * invW;
  const ndcZ = cz * invW;
  const minZ = normBackend === "webgpu" ? 0.0 : -1.0;
  const screenX = (ndcX * 0.5 + 0.5) * width;
  const screenY = (0.5 - ndcY * 0.5) * height;
  const visible =
    cw > 0 &&
    ndcX >= -1 - 1e-5 &&
    ndcX <= 1 + 1e-5 &&
    ndcY >= -1 - 1e-5 &&
    ndcY <= 1 + 1e-5 &&
    ndcZ >= minZ - 1e-5 &&
    ndcZ <= 1 + 1e-5;
  return { x: cx, y: cy, z: cz, w: cw, ndcX, ndcY, ndcZ, screenX, screenY, visible, backend: normBackend };
}

// ============================================================================
// SWB6-004: Per-View Frustum Plane Extraction & Conservative AABB Culling
// ============================================================================

function makeNormalizedPlane(a, b, c, d, name) {
  const len = Math.hypot(a, b, c);
  if (len > 1e-12) {
    const inv = 1.0 / len;
    return { nx: a * inv, ny: b * inv, nz: c * inv, d: d * inv, name };
  }
  return { nx: 0, ny: 0, nz: 0, d, name };
}

export function extractFrustumPlanes(viewProj, backend = "webgl2") {
  const normBackend = normalizeBackend(backend) || "webgl2";
  const m = viewProj;
  // Column-major matrix rows:
  // row0 = (m[0], m[4], m[8],  m[12])
  // row1 = (m[1], m[5], m[9],  m[13])
  // row2 = (m[2], m[6], m[10], m[14])
  // row3 = (m[3], m[7], m[11], m[15])
  const left = makeNormalizedPlane(m[3] + m[0], m[7] + m[4], m[11] + m[8], m[15] + m[12], "left");
  const right = makeNormalizedPlane(m[3] - m[0], m[7] - m[4], m[11] - m[8], m[15] - m[12], "right");
  const bottom = makeNormalizedPlane(m[3] + m[1], m[7] + m[5], m[11] + m[9], m[15] + m[13], "bottom");
  const top = makeNormalizedPlane(m[3] - m[1], m[7] - m[5], m[11] - m[9], m[15] - m[13], "top");
  const near =
    normBackend === "webgpu"
      ? makeNormalizedPlane(m[2], m[6], m[10], m[14], "near")
      : makeNormalizedPlane(m[3] + m[2], m[7] + m[6], m[11] + m[10], m[15] + m[14], "near");
  const far = makeNormalizedPlane(m[3] - m[2], m[7] - m[6], m[11] - m[10], m[15] - m[14], "far");

  return [left, right, bottom, top, near, far];
}

export function aabbIntersectsFrustum(bounds, planes) {
  if (!bounds || !bounds.min || !bounds.max) return false;
  for (let i = 0; i < planes.length; i += 1) {
    const p = planes[i];
    const px = p.nx >= 0 ? bounds.max[0] : bounds.min[0];
    const py = p.ny >= 0 ? bounds.max[1] : bounds.min[1];
    const pz = p.nz >= 0 ? bounds.max[2] : bounds.min[2];
    if (p.nx * px + p.ny * py + p.nz * pz + p.d < -1e-6) {
      return false;
    }
  }
  return true;
}

export function cullSceneForView(scene, viewProj, options = {}) {
  const backend = normalizeBackend(options.backend) || "webgl2";
  const viewType = options.viewType || "camera";
  const viewMask = (options.viewMask !== undefined ? options.viewMask : 0xffffffff) >>> 0;
  const cullEnabled = options.cullEnabled !== undefined ? Boolean(options.cullEnabled) : true;
  const includeHelpers = options.includeHelpers !== undefined ? Boolean(options.includeHelpers) : false;
  const shadowCastersOnly = Boolean(options.shadowCastersOnly);
  const planes = options.planes || extractFrustumPlanes(viewProj, backend);

  const ids = scene.getNodeIds();
  const visibleNodeIds = [];
  const culledNodeIds = [];
  const submittedNodes = [];
  let totalEvaluated = 0;

  for (let i = 0; i < ids.length; i += 1) {
    const node = scene.getNode(ids[i]);
    if (!node || !node.visible) continue;
    if (!includeHelpers && node.isHelper) continue;
    if (shadowCastersOnly && !node.castShadow) continue;
    if (((node.layers >>> 0) & viewMask) === 0) continue;

    // Only cull/submit nodes with worldBounds (or explicit renderable geometry).
    const bounds = node.worldBounds;
    if (!bounds && !node.mesh && !node.instancedMesh) continue;

    totalEvaluated += 1;
    const intersects = !cullEnabled || !bounds || aabbIntersectsFrustum(bounds, planes);
    if (intersects) {
      visibleNodeIds.push(node.id);
      submittedNodes.push({
        id: node.id,
        name: node.name,
        layers: node.layers >>> 0,
        worldMatrix: node.worldMatrix,
        worldBounds: bounds,
        viewType,
      });
    } else {
      culledNodeIds.push(node.id);
    }
  }

  return {
    viewType,
    backend,
    revision: scene.revision,
    planes,
    visibleNodeIds,
    culledNodeIds,
    submittedNodes,
    stats: {
      totalEvaluated,
      visibleCount: visibleNodeIds.length,
      culledCount: culledNodeIds.length,
    },
  };
}

// ============================================================================
// SWB6-005, SWB6-006: Ray-AABB, Möller–Trumbore, Skinned/Instanced Extraction,
// DynamicBVH, JenevelleRaycaster, and PointerEventDispatcher
// ============================================================================

export function intersectRayAabb(origin, dir, bounds, tMin = 0, tMax = Infinity) {
  let t0 = tMin;
  let t1 = tMax;
  for (let axis = 0; axis < 3; axis += 1) {
    const o = origin[axis];
    const d = dir[axis];
    const bMin = bounds.min[axis];
    const bMax = bounds.max[axis];
    if (Math.abs(d) < 1e-12) {
      if (o < bMin - 1e-7 || o > bMax + 1e-7) return Infinity;
    } else {
      const invD = 1.0 / d;
      let nearT = (bMin - o) * invD;
      let farT = (bMax - o) * invD;
      if (nearT > farT) {
        const tmp = nearT;
        nearT = farT;
        farT = tmp;
      }
      if (nearT > t0) t0 = nearT;
      if (farT < t1) t1 = farT;
      if (t0 > t1 + 1e-7) return Infinity;
    }
  }
  return t0;
}

export function intersectRayTriangle(
  origin,
  dir,
  v0,
  v1,
  v2,
  options = {},
) {
  const near = options.near ?? 0;
  const far = options.far ?? Infinity;
  const cullBackface = Boolean(options.cullBackface);

  const e1x = v1[0] - v0[0];
  const e1y = v1[1] - v0[1];
  const e1z = v1[2] - v0[2];

  const e2x = v2[0] - v0[0];
  const e2y = v2[1] - v0[1];
  const e2z = v2[2] - v0[2];

  const px = dir[1] * e2z - dir[2] * e2y;
  const py = dir[2] * e2x - dir[0] * e2z;
  const pz = dir[0] * e2y - dir[1] * e2x;

  const det = e1x * px + e1y * py + e1z * pz;
  if (cullBackface) {
    if (det < 1e-12) return null;
  } else if (Math.abs(det) < 1e-12) {
    return null;
  }

  const invDet = 1.0 / det;
  const tx = origin[0] - v0[0];
  const ty = origin[1] - v0[1];
  const tz = origin[2] - v0[2];

  const u = (tx * px + ty * py + tz * pz) * invDet;
  if (u < -EPSILON || u > 1.0 + EPSILON) return null;

  const qx = ty * e1z - tz * e1y;
  const qy = tz * e1x - tx * e1z;
  const qz = tx * e1y - ty * e1x;

  const v = (dir[0] * qx + dir[1] * qy + dir[2] * qz) * invDet;
  if (v < -EPSILON || u + v > 1.0 + EPSILON) return null;

  const t = (e2x * qx + e2y * qy + e2z * qz) * invDet;
  if (t < near || t > far) return null;

  // Outward geometric unit normal (e1 x e2).
  let nx = e1y * e2z - e1z * e2y;
  let ny = e1z * e2x - e1x * e2z;
  let nz = e1x * e2y - e1y * e2x;
  const nLen = Math.hypot(nx, ny, nz);
  if (nLen > 1e-12) {
    const invN = 1.0 / nLen;
    nx *= invN;
    ny *= invN;
    nz *= invN;
  } else {
    nx = 0;
    ny = 1;
    nz = 0;
  }

  return {
    distance: t,
    point: new Float32Array([origin[0] + dir[0] * t, origin[1] + dir[1] * t, origin[2] + dir[2] * t]),
    normal: new Float32Array([nx, ny, nz]),
    u,
    v,
  };
}

export function evaluateSkinnedPositions(mesh, skin) {
  if (!mesh || !mesh.positions) return null;
  if (skin && typeof skin.getPosedPositions === "function") {
    const custom = skin.getPosedPositions(mesh);
    if (custom && custom.length === mesh.positions.length) return custom;
  }
  if (skin && skin.posedPositions && skin.posedPositions.length === mesh.positions.length) {
    return skin.posedPositions;
  }
  const src = mesh.positions;
  const joints = skin && (skin.jointMatrices || skin.boneMatrices);
  const skinIndices = (skin && skin.skinIndices) || mesh.skinIndices || mesh.joints0;
  const skinWeights = (skin && skin.skinWeights) || mesh.skinWeights || mesh.weights0;
  if (!joints || !skinIndices || !skinWeights) {
    return src;
  }

  const vertexCount = Math.floor(src.length / 3);
  const out = new Float32Array(vertexCount * 3);
  const isFlatPalette = ArrayBuffer.isView(joints) && joints.length >= 16 && typeof joints[0] === "number";

  for (let vi = 0; vi < vertexCount; vi += 1) {
    const px = src[vi * 3];
    const py = src[vi * 3 + 1];
    const pz = src[vi * 3 + 2];

    let sx = 0;
    let sy = 0;
    let sz = 0;
    let totalW = 0;

    for (let k = 0; k < 4; k += 1) {
      const w = skinWeights[vi * 4 + k];
      if (!w) continue;
      const ji = skinIndices[vi * 4 + k];
      totalW += w;
      if (isFlatPalette) {
        const off = ji * 16;
        if (off + 15 < joints.length) {
          sx += w * (joints[off] * px + joints[off + 4] * py + joints[off + 8] * pz + joints[off + 12]);
          sy += w * (joints[off + 1] * px + joints[off + 5] * py + joints[off + 9] * pz + joints[off + 13]);
          sz += w * (joints[off + 2] * px + joints[off + 6] * py + joints[off + 10] * pz + joints[off + 14]);
        }
      } else {
        const m = joints[ji];
        if (m) {
          sx += w * (m[0] * px + m[4] * py + m[8] * pz + m[12]);
          sy += w * (m[1] * px + m[5] * py + m[9] * pz + m[13]);
          sz += w * (m[2] * px + m[6] * py + m[10] * pz + m[14]);
        }
      }
    }

    if (totalW > 1e-8) {
      const invW = Math.abs(totalW - 1.0) > 1e-5 ? 1.0 / totalW : 1.0;
      out[vi * 3] = sx * invW;
      out[vi * 3 + 1] = sy * invW;
      out[vi * 3 + 2] = sz * invW;
    } else {
      out[vi * 3] = px;
      out[vi * 3 + 1] = py;
      out[vi * 3 + 2] = pz;
    }
  }
  return out;
}

function extractNodePrimitives(scene, options = {}) {
  const primitives = [];
  const ids = scene.getNodeIds();
  const combinedMat = new Float32Array(16);

  const pushMeshTriangles = (node, mesh, worldMat, primitiveId, instanceId) => {
    if (!mesh || !mesh.positions || mesh.positions.length < 9) return;
    const localPositions = node.skin ? evaluateSkinnedPositions(mesh, node.skin) : mesh.positions;
    const indices = mesh.indices;
    const triCount = indices ? Math.floor(indices.length / 3) : Math.floor(localPositions.length / 9);
    if (triCount <= 0) return;

    // Transform vertices once for this mesh/instance.
    const vCount = Math.floor(localPositions.length / 3);
    const worldVerts = new Float32Array(vCount * 3);
    const m = worldMat;
    for (let vi = 0; vi < vCount; vi += 1) {
      const x = localPositions[vi * 3];
      const y = localPositions[vi * 3 + 1];
      const z = localPositions[vi * 3 + 2];
      worldVerts[vi * 3] = m[0] * x + m[4] * y + m[8] * z + m[12];
      worldVerts[vi * 3 + 1] = m[1] * x + m[5] * y + m[9] * z + m[13];
      worldVerts[vi * 3 + 2] = m[2] * x + m[6] * y + m[10] * z + m[14];
    }

    for (let t = 0; t < triCount; t += 1) {
      const i0 = indices ? indices[t * 3] : t * 3;
      const i1 = indices ? indices[t * 3 + 1] : t * 3 + 1;
      const i2 = indices ? indices[t * 3 + 2] : t * 3 + 2;
      if (i0 * 3 + 2 >= worldVerts.length || i1 * 3 + 2 >= worldVerts.length || i2 * 3 + 2 >= worldVerts.length) {
        continue;
      }
      const v0 = new Float32Array([worldVerts[i0 * 3], worldVerts[i0 * 3 + 1], worldVerts[i0 * 3 + 2]]);
      const v1 = new Float32Array([worldVerts[i1 * 3], worldVerts[i1 * 3 + 1], worldVerts[i1 * 3 + 2]]);
      const v2 = new Float32Array([worldVerts[i2 * 3], worldVerts[i2 * 3 + 1], worldVerts[i2 * 3 + 2]]);

      const minX = Math.min(v0[0], v1[0], v2[0]);
      const minY = Math.min(v0[1], v1[1], v2[1]);
      const minZ = Math.min(v0[2], v1[2], v2[2]);
      const maxX = Math.max(v0[0], v1[0], v2[0]);
      const maxY = Math.max(v0[1], v1[1], v2[1]);
      const maxZ = Math.max(v0[2], v1[2], v2[2]);

      primitives.push({
        objectId: node.id,
        primitiveId,
        instanceId,
        triangleIndex: t,
        layers: node.layers >>> 0,
        visible: node.visible,
        pickable: node.pickable,
        isHelper: node.isHelper,
        v0,
        v1,
        v2,
        bounds: {
          min: new Float32Array([minX, minY, minZ]),
          max: new Float32Array([maxX, maxY, maxZ]),
        },
        centroid: new Float32Array([
          (v0[0] + v1[0] + v2[0]) / 3.0,
          (v0[1] + v1[1] + v2[1]) / 3.0,
          (v0[2] + v1[2] + v2[2]) / 3.0,
        ]),
      });
    }
  };

  for (let i = 0; i < ids.length; i += 1) {
    const node = scene.getNode(ids[i]);
    if (!node || !node.visible) continue;
    if (!options.includeHelpers && node.isHelper) continue;
    if (!options.includeUnpickable && !node.pickable) continue;

    if (node.instancedMesh && typeof node.instancedMesh.getVisibleInstances === "function") {
      const baseMesh = node.instancedMesh.geometry || node.mesh;
      const instances = node.instancedMesh.getVisibleInstances();
      for (let k = 0; k < instances.length; k += 1) {
        const inst = instances[k];
        mat4Multiply(node.worldMatrix, inst.transform, combinedMat);
        pushMeshTriangles(node, baseMesh, combinedMat, baseMesh?.primitiveId ?? 0, inst.instanceId);
      }
    } else if (node.mesh) {
      if (Array.isArray(node.mesh.primitives)) {
        for (let p = 0; p < node.mesh.primitives.length; p += 1) {
          pushMeshTriangles(node, node.mesh.primitives[p], node.worldMatrix, p, -1);
        }
      } else {
        pushMeshTriangles(node, node.mesh, node.worldMatrix, node.mesh.primitiveId ?? 0, -1);
      }
    }
  }

  return primitives;
}

function compareHits(a, b) {
  if (Math.abs(a.distance - b.distance) > 1e-9) return a.distance - b.distance;
  if (a.objectId !== b.objectId) return a.objectId - b.objectId;
  if (a.instanceId !== b.instanceId) return a.instanceId - b.instanceId;
  if (a.primitiveId !== b.primitiveId) return a.primitiveId - b.primitiveId;
  return a.triangleIndex - b.triangleIndex;
}

function boundsSurfaceArea(b) {
  const dx = Math.max(0, b.max[0] - b.min[0]);
  const dy = Math.max(0, b.max[1] - b.min[1]);
  const dz = Math.max(0, b.max[2] - b.min[2]);
  return 2.0 * (dx * dy + dy * dz + dz * dx);
}

function computeRangeBounds(primitives, indices, start, end) {
  let minX = Infinity;
  let minY = Infinity;
  let minZ = Infinity;
  let maxX = -Infinity;
  let maxY = -Infinity;
  let maxZ = -Infinity;
  for (let i = start; i < end; i += 1) {
    const b = primitives[indices[i]].bounds;
    if (b.min[0] < minX) minX = b.min[0];
    if (b.min[1] < minY) minY = b.min[1];
    if (b.min[2] < minZ) minZ = b.min[2];
    if (b.max[0] > maxX) maxX = b.max[0];
    if (b.max[1] > maxY) maxY = b.max[1];
    if (b.max[2] > maxZ) maxZ = b.max[2];
  }
  return {
    min: new Float32Array([minX, minY, minZ]),
    max: new Float32Array([maxX, maxY, maxZ]),
  };
}

export class DynamicBVH {
  constructor(options = {}) {
    this._maxLeafSize = Math.max(1, options.maxLeafSize ?? 4);
    this._sahBuckets = Math.max(2, options.sahBuckets ?? 8);
    this._primitives = [];
    this._primOrder = null;
    this._root = null;
    this._buildRevision = -1;
    this._nodeSignatures = new Map();
    this._buildCount = 0;
    this._refitCount = 0;
  }

  get primitiveCount() {
    return this._primitives.length;
  }

  get buildRevision() {
    return this._buildRevision;
  }

  get buildCount() {
    return this._buildCount;
  }

  get refitCount() {
    return this._refitCount;
  }

  _captureSignatures(scene) {
    const map = new Map();
    const ids = scene.getNodeIds();
    for (let i = 0; i < ids.length; i += 1) {
      const n = scene.getNode(ids[i]);
      const instRev = n.instancedMesh ? (n.instancedMesh.revision ?? 0) : 0;
      map.set(n.id, `${n.worldRevision}:${n.geometryRevision}:${n.poseRevision}:${instRev}:${n.layers >>> 0}:${n.visible ? 1 : 0}:${n.pickable ? 1 : 0}:${n.isHelper ? 1 : 0}`);
    }
    return map;
  }

  isStale(scene) {
    if (this._buildRevision !== scene.revision) return true;
    const next = this._captureSignatures(scene);
    if (next.size !== this._nodeSignatures.size) return true;
    for (const [id, sig] of next.entries()) {
      if (this._nodeSignatures.get(id) !== sig) return true;
    }
    return false;
  }

  rebuild(scene) {
    const primitives = extractNodePrimitives(scene);
    this._primitives = primitives;
    this._primOrder = new Int32Array(primitives.length);
    for (let i = 0; i < primitives.length; i += 1) {
      this._primOrder[i] = i;
    }
    this._root = primitives.length > 0 ? this._buildNode(0, primitives.length) : null;
    this._buildRevision = scene.revision;
    this._nodeSignatures = this._captureSignatures(scene);
    this._buildCount += 1;
    return {
      ok: true,
      mode: "rebuild",
      primitiveCount: primitives.length,
      revision: this._buildRevision,
    };
  }

  refit(scene) {
    if (!this._root) {
      return this.rebuild(scene);
    }
    const freshPrimitives = extractNodePrimitives(scene);
    if (freshPrimitives.length !== this._primitives.length) {
      return this.rebuild(scene);
    }

    // Verify 1:1 primitive key correspondence; if topology changed, rebuild.
    for (let i = 0; i < freshPrimitives.length; i += 1) {
      const a = this._primitives[i];
      const b = freshPrimitives[i];
      if (
        a.objectId !== b.objectId ||
        a.primitiveId !== b.primitiveId ||
        a.instanceId !== b.instanceId ||
        a.triangleIndex !== b.triangleIndex
      ) {
        return this.rebuild(scene);
      }
    }

    this._primitives = freshPrimitives;
    const refitRecursive = (node) => {
      if (node.isLeaf) {
        node.bounds = computeRangeBounds(this._primitives, this._primOrder, node.start, node.end);
        return node.bounds;
      }
      const leftB = refitRecursive(node.left);
      const rightB = refitRecursive(node.right);
      node.bounds = unionBounds(leftB, rightB);
      return node.bounds;
    };
    refitRecursive(this._root);
    this._buildRevision = scene.revision;
    this._nodeSignatures = this._captureSignatures(scene);
    this._refitCount += 1;
    return {
      ok: true,
      mode: "refit",
      primitiveCount: freshPrimitives.length,
      revision: this._buildRevision,
    };
  }

  syncWithScene(scene, options = {}) {
    if (!this.isStale(scene)) {
      return { ok: true, mode: "cached", primitiveCount: this._primitives.length, revision: this._buildRevision };
    }
    if (options.preferRebuild || !this._root) {
      return this.rebuild(scene);
    }
    return this.refit(scene);
  }

  _buildNode(start, end) {
    const count = end - start;
    const bounds = computeRangeBounds(this._primitives, this._primOrder, start, end);
    if (count <= this._maxLeafSize) {
      return { isLeaf: true, start, end, bounds, left: null, right: null };
    }

    // Centroid bounds along each axis.
    let cMinX = Infinity;
    let cMinY = Infinity;
    let cMinZ = Infinity;
    let cMaxX = -Infinity;
    let cMaxY = -Infinity;
    let cMaxZ = -Infinity;
    for (let i = start; i < end; i += 1) {
      const c = this._primitives[this._primOrder[i]].centroid;
      if (c[0] < cMinX) cMinX = c[0];
      if (c[1] < cMinY) cMinY = c[1];
      if (c[2] < cMinZ) cMinZ = c[2];
      if (c[0] > cMaxX) cMaxX = c[0];
      if (c[1] > cMaxY) cMaxY = c[1];
      if (c[2] > cMaxZ) cMaxZ = c[2];
    }

    const extents = [cMaxX - cMinX, cMaxY - cMinY, cMaxZ - cMinZ];
    let bestAxis = 0;
    if (extents[1] > extents[bestAxis]) bestAxis = 1;
    if (extents[2] > extents[bestAxis]) bestAxis = 2;

    if (extents[bestAxis] < 1e-7) {
      const mid = (start + end) >> 1;
      return {
        isLeaf: false,
        start,
        end,
        bounds,
        left: this._buildNode(start, mid),
        right: this._buildNode(mid, end),
      };
    }

    // Binned SAH split on bestAxis, fallback to midpoint.
    const cMin = bestAxis === 0 ? cMinX : bestAxis === 1 ? cMinY : cMinZ;
    const invExtent = 1.0 / extents[bestAxis];
    const numBuckets = this._sahBuckets;
    const bucketCounts = new Int32Array(numBuckets);
    const bucketBounds = new Array(numBuckets).fill(null);

    for (let i = start; i < end; i += 1) {
      const prim = this._primitives[this._primOrder[i]];
      let b = Math.floor(((prim.centroid[bestAxis] - cMin) * invExtent) * numBuckets);
      if (b < 0) b = 0;
      if (b >= numBuckets) b = numBuckets - 1;
      bucketCounts[b] += 1;
      bucketBounds[b] = unionBounds(bucketBounds[b], prim.bounds);
    }

    let bestCost = Infinity;
    let bestSplitBucket = -1;
    for (let s = 1; s < numBuckets; s += 1) {
      let leftCount = 0;
      let leftB = null;
      for (let j = 0; j < s; j += 1) {
        leftCount += bucketCounts[j];
        if (bucketBounds[j]) leftB = unionBounds(leftB, bucketBounds[j]);
      }
      let rightCount = 0;
      let rightB = null;
      for (let j = s; j < numBuckets; j += 1) {
        rightCount += bucketCounts[j];
        if (bucketBounds[j]) rightB = unionBounds(rightB, bucketBounds[j]);
      }
      if (leftCount === 0 || rightCount === 0) continue;
      const cost = leftCount * boundsSurfaceArea(leftB) + rightCount * boundsSurfaceArea(rightB);
      if (cost < bestCost) {
        bestCost = cost;
        bestSplitBucket = s;
      }
    }

    let mid = start;
    if (bestSplitBucket > 0) {
      let leftPtr = start;
      let rightPtr = end - 1;
      while (leftPtr <= rightPtr) {
        const prim = this._primitives[this._primOrder[leftPtr]];
        let b = Math.floor(((prim.centroid[bestAxis] - cMin) * invExtent) * numBuckets);
        if (b < 0) b = 0;
        if (b >= numBuckets) b = numBuckets - 1;
        if (b < bestSplitBucket) {
          leftPtr += 1;
        } else {
          const tmp = this._primOrder[leftPtr];
          this._primOrder[leftPtr] = this._primOrder[rightPtr];
          this._primOrder[rightPtr] = tmp;
          rightPtr -= 1;
        }
      }
      mid = leftPtr;
    }

    if (mid <= start || mid >= end) {
      // Midpoint partition fallback.
      const slice = Array.from(this._primOrder.subarray(start, end));
      slice.sort(
        (ia, ib) => this._primitives[ia].centroid[bestAxis] - this._primitives[ib].centroid[bestAxis],
      );
      for (let i = 0; i < slice.length; i += 1) {
        this._primOrder[start + i] = slice[i];
      }
      mid = (start + end) >> 1;
    }

    return {
      isLeaf: false,
      start,
      end,
      bounds,
      left: this._buildNode(start, mid),
      right: this._buildNode(mid, end),
    };
  }

  queryRay(ray, options = {}) {
    if (!this._root) return [];
    const rayMask = (options.rayMask !== undefined ? options.rayMask : 0xffffffff) >>> 0;
    const near = options.near ?? 0;
    const far = options.far ?? Infinity;
    const cullBackface = Boolean(options.cullBackface);
    const origin = ray.origin;
    const dir = ray.direction;

    const hits = [];
    const stack = [this._root];

    while (stack.length > 0) {
      const node = stack.pop();
      const boxT = intersectRayAabb(origin, dir, node.bounds, near, far);
      if (!Number.isFinite(boxT)) continue;

      if (node.isLeaf) {
        for (let i = node.start; i < node.end; i += 1) {
          const prim = this._primitives[this._primOrder[i]];
          if (!prim.visible || !prim.pickable || prim.isHelper) continue;
          if (((prim.layers >>> 0) & rayMask) === 0) continue;
          const triT = intersectRayAabb(origin, dir, prim.bounds, near, far);
          if (!Number.isFinite(triT)) continue;
          const hit = intersectRayTriangle(origin, dir, prim.v0, prim.v1, prim.v2, {
            near,
            far,
            cullBackface,
          });
          if (hit) {
            hits.push({
              distance: hit.distance,
              point: hit.point,
              normal: hit.normal,
              objectId: prim.objectId,
              primitiveId: prim.primitiveId,
              instanceId: prim.instanceId,
              triangleIndex: prim.triangleIndex,
            });
          }
        }
      } else {
        const leftT = intersectRayAabb(origin, dir, node.left.bounds, near, far);
        const rightT = intersectRayAabb(origin, dir, node.right.bounds, near, far);
        if (Number.isFinite(leftT) && Number.isFinite(rightT)) {
          if (leftT <= rightT) {
            stack.push(node.right, node.left);
          } else {
            stack.push(node.left, node.right);
          }
        } else if (Number.isFinite(leftT)) {
          stack.push(node.left);
        } else if (Number.isFinite(rightT)) {
          stack.push(node.right);
        }
      }
    }

    hits.sort(compareHits);
    return hits;
  }
}

export class JenevelleRaycaster {
  constructor(options = {}) {
    this.rayMask = (options.rayMask !== undefined ? options.rayMask : 0xffffffff) >>> 0;
    this.near = options.near ?? 0;
    this.far = options.far ?? Infinity;
    this.cullBackface = Boolean(options.cullBackface);
  }

  static createRay(origin, direction) {
    const dx = direction[0];
    const dy = direction[1];
    const dz = direction[2];
    const len = Math.hypot(dx, dy, dz);
    if (len < 1e-12) {
      throw new RangeError("INVALID_RAY_DIRECTION: ray direction must be non-zero");
    }
    return {
      origin: new Float32Array([origin[0], origin[1], origin[2]]),
      direction: new Float32Array([dx / len, dy / len, dz / len]),
    };
  }

  static rayFromScreen(clientX, clientY, viewport, viewMatrix, projMatrix, backend = "webgl2") {
    const normBackend = normalizeBackend(backend) || "webgl2";
    const vx = viewport.x ?? 0;
    const vy = viewport.y ?? 0;
    const vw = viewport.width;
    const vh = viewport.height;
    if (!Number.isFinite(vw) || vw <= 0 || !Number.isFinite(vh) || vh <= 0) {
      throw new RangeError("INVALID_VIEWPORT: viewport width and height must be positive");
    }

    const ndcX = ((clientX - vx) / vw) * 2.0 - 1.0;
    const ndcY = 1.0 - ((clientY - vy) / vh) * 2.0;
    const nearZ = normBackend === "webgpu" ? 0.0 : -1.0;

    const viewProj = mat4Multiply(projMatrix, viewMatrix);
    const invViewProj = mat4Invert(viewProj);
    if (!invViewProj) {
      throw new RangeError("SINGULAR_VIEW_PROJ: view-projection matrix is not invertible");
    }

    const unproject = (nx, ny, nz) => {
      const x = invViewProj[0] * nx + invViewProj[4] * ny + invViewProj[8] * nz + invViewProj[12];
      const y = invViewProj[1] * nx + invViewProj[5] * ny + invViewProj[9] * nz + invViewProj[13];
      const z = invViewProj[2] * nx + invViewProj[6] * ny + invViewProj[10] * nz + invViewProj[14];
      const w = invViewProj[3] * nx + invViewProj[7] * ny + invViewProj[11] * nz + invViewProj[15];
      const invW = Math.abs(w) > 1e-12 ? 1.0 / w : 1.0;
      return new Float32Array([x * invW, y * invW, z * invW]);
    };

    const nearPt = unproject(ndcX, ndcY, nearZ);
    const farPt = unproject(ndcX, ndcY, 1.0);
    return JenevelleRaycaster.createRay(nearPt, [
      farPt[0] - nearPt[0],
      farPt[1] - nearPt[1],
      farPt[2] - nearPt[2],
    ]);
  }

  intersectSceneExhaustive(scene, ray, options = {}) {
    const rayMask = (options.rayMask !== undefined ? options.rayMask : this.rayMask) >>> 0;
    const near = options.near ?? this.near;
    const far = options.far ?? this.far;
    const cullBackface = options.cullBackface ?? this.cullBackface;
    const primitives = extractNodePrimitives(scene);
    const hits = [];

    for (let i = 0; i < primitives.length; i += 1) {
      const prim = primitives[i];
      if (!prim.visible || !prim.pickable || prim.isHelper) continue;
      if (((prim.layers >>> 0) & rayMask) === 0) continue;
      if (!Number.isFinite(intersectRayAabb(ray.origin, ray.direction, prim.bounds, near, far))) {
        continue;
      }
      const hit = intersectRayTriangle(ray.origin, ray.direction, prim.v0, prim.v1, prim.v2, {
        near,
        far,
        cullBackface,
      });
      if (hit) {
        hits.push({
          distance: hit.distance,
          point: hit.point,
          normal: hit.normal,
          objectId: prim.objectId,
          primitiveId: prim.primitiveId,
          instanceId: prim.instanceId,
          triangleIndex: prim.triangleIndex,
        });
      }
    }

    hits.sort(compareHits);
    return hits;
  }

  intersectScene(scene, ray, options = {}) {
    const rayMask = (options.rayMask !== undefined ? options.rayMask : this.rayMask) >>> 0;
    const near = options.near ?? this.near;
    const far = options.far ?? this.far;
    const cullBackface = options.cullBackface ?? this.cullBackface;

    if (options.bvh && !options.exhaustive) {
      if (!options.allowStaleBvh) {
        options.bvh.syncWithScene(scene);
      }
      return options.bvh.queryRay(ray, { rayMask, near, far, cullBackface });
    }
    return this.intersectSceneExhaustive(scene, ray, { rayMask, near, far, cullBackface });
  }
}

export class PointerEventDispatcher {
  constructor({ scene, raycaster = new JenevelleRaycaster(), bvh = null, rayMask = 0xffffffff, backend = "webgl2" } = {}) {
    this._scene = scene;
    this._raycaster = raycaster;
    this._bvh = bvh;
    this._rayMask = rayMask >>> 0;
    this._backend = normalizeBackend(backend) || "webgl2";
    this._listeners = new Map();
    this._hovered = null;
    this._pressed = null;
  }

  on(eventType, handler) {
    if (!this._listeners.has(eventType)) this._listeners.set(eventType, new Set());
    this._listeners.get(eventType).add(handler);
    return () => this.off(eventType, handler);
  }

  off(eventType, handler) {
    this._listeners.get(eventType)?.delete(handler);
  }

  _emit(type, payload, log) {
    const evt = { type, ...payload };
    log.push(evt);
    const set = this._listeners.get(type);
    if (set) {
      for (const fn of set) fn(evt);
    }
  }

  _sameTarget(a, b) {
    if (!a && !b) return true;
    if (!a || !b) return false;
    return a.objectId === b.objectId && a.instanceId === b.instanceId;
  }

  dispatch({ type, clientX, clientY, viewport, viewMatrix, projMatrix, rayMask, backend }) {
    const activeMask = (rayMask !== undefined ? rayMask : this._rayMask) >>> 0;
    const activeBackend = backend ? normalizeBackend(backend) || this._backend : this._backend;
    const ray = JenevelleRaycaster.rayFromScreen(
      clientX,
      clientY,
      viewport,
      viewMatrix,
      projMatrix,
      activeBackend,
    );
    const hits = this._raycaster.intersectScene(this._scene, ray, {
      rayMask: activeMask,
      bvh: this._bvh,
    });
    const topHit = hits.length > 0 ? hits[0] : null;
    const events = [];

    // Update hover transitions (enter / leave).
    if (!this._sameTarget(this._hovered, topHit)) {
      if (this._hovered) {
        this._emit("pointerleave", { ...this._hovered, clientX, clientY }, events);
      }
      this._hovered = topHit ? { ...topHit } : null;
      if (this._hovered) {
        this._emit("pointerenter", { ...this._hovered, clientX, clientY }, events);
      }
    }

    if (type === "pointermove" && topHit) {
      this._emit("pointermove", { ...topHit, clientX, clientY }, events);
    } else if (type === "pointerdown") {
      this._pressed = topHit ? { ...topHit } : null;
      if (topHit) {
        this._emit("pointerdown", { ...topHit, clientX, clientY }, events);
      }
    } else if (type === "pointerup") {
      if (topHit) {
        this._emit("pointerup", { ...topHit, clientX, clientY }, events);
        if (this._sameTarget(this._pressed, topHit)) {
          this._emit("click", { ...topHit, clientX, clientY }, events);
        }
      }
      this._pressed = null;
    } else if (type === "click" && topHit) {
      this._emit("click", { ...topHit, clientX, clientY }, events);
    }

    return {
      ray,
      hit: topHit,
      hits,
      events,
    };
  }
}

// ============================================================================
// SWB6-009: Deterministic Draw Sorting & WebGLStateCache
// ============================================================================

function computeDrawDepth(draw, cameraPos, cameraForward = null) {
  if (typeof draw.depth === "number" && Number.isFinite(draw.depth)) {
    return draw.depth;
  }
  let wx = 0;
  let wy = 0;
  let wz = 0;
  if (draw.worldPosition) {
    wx = draw.worldPosition[0];
    wy = draw.worldPosition[1];
    wz = draw.worldPosition[2];
  } else if (draw.worldMatrix && draw.worldMatrix.length >= 15) {
    wx = draw.worldMatrix[12];
    wy = draw.worldMatrix[13];
    wz = draw.worldMatrix[14];
  } else if (draw.worldBounds) {
    wx = (draw.worldBounds.min[0] + draw.worldBounds.max[0]) * 0.5;
    wy = (draw.worldBounds.min[1] + draw.worldBounds.max[1]) * 0.5;
    wz = (draw.worldBounds.min[2] + draw.worldBounds.max[2]) * 0.5;
  }
  const dx = wx - (cameraPos ? cameraPos[0] : 0);
  const dy = wy - (cameraPos ? cameraPos[1] : 0);
  const dz = wz - (cameraPos ? cameraPos[2] : 0);
  if (cameraForward) {
    return dx * cameraForward[0] + dy * cameraForward[1] + dz * cameraForward[2];
  }
  return Math.hypot(dx, dy, dz);
}

function stableDrawIdentifier(draw, fallbackIndex) {
  if (Number.isSafeInteger(draw.drawId)) return draw.drawId;
  if (Number.isSafeInteger(draw.objectId)) return draw.objectId;
  if (Number.isSafeInteger(draw.id)) return draw.id;
  return fallbackIndex;
}

export function sortDrawList(draws, cameraPos = [0, 0, 0], options = {}) {
  const cameraForward = options.cameraForward || null;
  const opaque = [];
  const blended = [];

  for (let i = 0; i < draws.length; i += 1) {
    const draw = draws[i];
    const entry = {
      draw,
      depth: computeDrawDepth(draw, cameraPos, cameraForward),
      stableId: stableDrawIdentifier(draw, i),
      index: i,
    };
    if (draw.blended || draw.transparent) {
      blended.push(entry);
    } else {
      opaque.push(entry);
    }
  }

  // Opaque: front-to-back (ascending depth), deterministic tie-break by stable ID.
  opaque.sort((a, b) => {
    if (a.depth !== b.depth) return a.depth - b.depth;
    if (a.stableId !== b.stableId) return a.stableId - b.stableId;
    return a.index - b.index;
  });

  // Blended: back-to-front (descending depth), deterministic tie-break by stable ID.
  blended.sort((a, b) => {
    if (a.depth !== b.depth) return b.depth - a.depth;
    if (a.stableId !== b.stableId) return a.stableId - b.stableId;
    return a.index - b.index;
  });

  const out = new Array(draws.length);
  let k = 0;
  for (let i = 0; i < opaque.length; i += 1) out[k++] = opaque[i].draw;
  for (let i = 0; i < blended.length; i += 1) out[k++] = blended[i].draw;
  return out;
}

export class WebGLStateCache {
  constructor(gl = null, options = {}) {
    this._gl = gl;
    this._recordLog = Boolean(options.recordLog);
    this._state = {
      blend: null,
      blendSrcRgb: null,
      blendDstRgb: null,
      blendSrcAlpha: null,
      blendDstAlpha: null,
      depthTest: null,
      depthWrite: null,
      depthFunc: null,
      cullFace: null,
      cullFaceMode: null,
      program: undefined,
      vao: undefined,
      activeTexture: null,
      boundTextures: new Map(),
    };
    this.callsIssued = 0;
    this.redundantCallsElided = 0;
    this.resyncCount = 0;
    this.callLog = [];
  }

  resetStats() {
    this.callsIssued = 0;
    this.redundantCallsElided = 0;
    this.callLog.length = 0;
  }

  getState() {
    return {
      ...this._state,
      boundTextures: new Map(this._state.boundTextures),
    };
  }

  _logCall(name, args) {
    this.callsIssued += 1;
    if (this._recordLog) {
      this.callLog.push({ name, args });
    }
  }

  setBlend(enabled) {
    const b = Boolean(enabled);
    if (this._state.blend === b) {
      this.redundantCallsElided += 1;
      return false;
    }
    this._state.blend = b;
    if (this._gl) {
      const cap = this._gl.BLEND ?? GL_BLEND;
      if (b) this._gl.enable(cap);
      else this._gl.disable(cap);
    }
    this._logCall(b ? "enable" : "disable", ["BLEND"]);
    return true;
  }

  setBlendFuncSeparate(srcRgb, dstRgb, srcAlpha = srcRgb, dstAlpha = dstRgb) {
    if (
      this._state.blendSrcRgb === srcRgb &&
      this._state.blendDstRgb === dstRgb &&
      this._state.blendSrcAlpha === srcAlpha &&
      this._state.blendDstAlpha === dstAlpha
    ) {
      this.redundantCallsElided += 1;
      return false;
    }
    this._state.blendSrcRgb = srcRgb;
    this._state.blendDstRgb = dstRgb;
    this._state.blendSrcAlpha = srcAlpha;
    this._state.blendDstAlpha = dstAlpha;
    if (this._gl && typeof this._gl.blendFuncSeparate === "function") {
      this._gl.blendFuncSeparate(srcRgb, dstRgb, srcAlpha, dstAlpha);
    }
    this._logCall("blendFuncSeparate", [srcRgb, dstRgb, srcAlpha, dstAlpha]);
    return true;
  }

  setDepthTest(enabled) {
    const b = Boolean(enabled);
    if (this._state.depthTest === b) {
      this.redundantCallsElided += 1;
      return false;
    }
    this._state.depthTest = b;
    if (this._gl) {
      const cap = this._gl.DEPTH_TEST ?? GL_DEPTH_TEST;
      if (b) this._gl.enable(cap);
      else this._gl.disable(cap);
    }
    this._logCall(b ? "enable" : "disable", ["DEPTH_TEST"]);
    return true;
  }

  setDepthWrite(enabled) {
    const b = Boolean(enabled);
    if (this._state.depthWrite === b) {
      this.redundantCallsElided += 1;
      return false;
    }
    this._state.depthWrite = b;
    if (this._gl && typeof this._gl.depthMask === "function") {
      this._gl.depthMask(b);
    }
    this._logCall("depthMask", [b]);
    return true;
  }

  setDepthFunc(func) {
    if (this._state.depthFunc === func) {
      this.redundantCallsElided += 1;
      return false;
    }
    this._state.depthFunc = func;
    if (this._gl && typeof this._gl.depthFunc === "function") {
      this._gl.depthFunc(func);
    }
    this._logCall("depthFunc", [func]);
    return true;
  }

  setCullFace(enabled, mode = null) {
    const b = Boolean(enabled);
    let changed = false;
    if (this._state.cullFace === b) {
      this.redundantCallsElided += 1;
    } else {
      this._state.cullFace = b;
      if (this._gl) {
        const cap = this._gl.CULL_FACE ?? GL_CULL_FACE;
        if (b) this._gl.enable(cap);
        else this._gl.disable(cap);
      }
      this._logCall(b ? "enable" : "disable", ["CULL_FACE"]);
      changed = true;
    }
    if (mode !== null && mode !== undefined) {
      if (this._state.cullFaceMode === mode) {
        this.redundantCallsElided += 1;
      } else {
        this._state.cullFaceMode = mode;
        if (this._gl && typeof this._gl.cullFace === "function") {
          this._gl.cullFace(mode);
        }
        this._logCall("cullFace", [mode]);
        changed = true;
      }
    }
    return changed;
  }

  useProgram(program) {
    if (this._state.program === program) {
      this.redundantCallsElided += 1;
      return false;
    }
    this._state.program = program;
    if (this._gl && typeof this._gl.useProgram === "function") {
      this._gl.useProgram(program);
    }
    this._logCall("useProgram", [program]);
    return true;
  }

  bindVertexArray(vao) {
    if (this._state.vao === vao) {
      this.redundantCallsElided += 1;
      return false;
    }
    this._state.vao = vao;
    if (this._gl && typeof this._gl.bindVertexArray === "function") {
      this._gl.bindVertexArray(vao);
    }
    this._logCall("bindVertexArray", [vao]);
    return true;
  }

  activeTexture(unit) {
    const tex0 = this._gl?.TEXTURE0 ?? GL_TEXTURE0;
    const normalizedUnit = unit >= tex0 ? unit - tex0 : unit;
    if (this._state.activeTexture === normalizedUnit) {
      this.redundantCallsElided += 1;
      return false;
    }
    this._state.activeTexture = normalizedUnit;
    if (this._gl && typeof this._gl.activeTexture === "function") {
      this._gl.activeTexture(tex0 + normalizedUnit);
    }
    this._logCall("activeTexture", [normalizedUnit]);
    return true;
  }

  bindTexture(target, texture, unit = null) {
    if (unit !== null && unit !== undefined) {
      this.activeTexture(unit);
    }
    const activeUnit = this._state.activeTexture ?? 0;
    const key = `${activeUnit}:${target}`;
    if (this._state.boundTextures.get(key) === texture) {
      this.redundantCallsElided += 1;
      return false;
    }
    this._state.boundTextures.set(key, texture);
    if (this._gl && typeof this._gl.bindTexture === "function") {
      this._gl.bindTexture(target, texture);
    }
    this._logCall("bindTexture", [activeUnit, target, texture]);
    return true;
  }

  applyDrawState(desc) {
    if (!desc) return;
    if (desc.program !== undefined) this.useProgram(desc.program);
    if (desc.vao !== undefined) this.bindVertexArray(desc.vao);
    if (desc.blend !== undefined) this.setBlend(desc.blend);
    if (desc.blendFunc) {
      this.setBlendFuncSeparate(
        desc.blendFunc[0],
        desc.blendFunc[1],
        desc.blendFunc[2] ?? desc.blendFunc[0],
        desc.blendFunc[3] ?? desc.blendFunc[1],
      );
    }
    if (desc.depthTest !== undefined) this.setDepthTest(desc.depthTest);
    if (desc.depthWrite !== undefined) this.setDepthWrite(desc.depthWrite);
    if (desc.depthFunc !== undefined) this.setDepthFunc(desc.depthFunc);
    if (desc.cullFace !== undefined) this.setCullFace(desc.cullFace, desc.cullFaceMode);
    if (desc.activeTexture !== undefined) this.activeTexture(desc.activeTexture);
    if (desc.texture !== undefined) {
      this.bindTexture(desc.textureTarget ?? (this._gl?.TEXTURE_2D ?? GL_TEXTURE_2D), desc.texture, desc.activeTexture);
    }
  }

  _readDeviceState(gl) {
    const tex0 = gl.TEXTURE0 ?? GL_TEXTURE0;
    const rawActiveTex = gl.getParameter(gl.ACTIVE_TEXTURE ?? GL_ACTIVE_TEXTURE);
    const activeUnit = typeof rawActiveTex === "number" && rawActiveTex >= tex0 ? rawActiveTex - tex0 : rawActiveTex;
    return {
      blend: Boolean(gl.isEnabled(gl.BLEND ?? GL_BLEND)),
      blendSrcRgb: gl.getParameter(gl.BLEND_SRC_RGB ?? GL_BLEND_SRC_RGB) ?? GL_ONE,
      blendDstRgb: gl.getParameter(gl.BLEND_DST_RGB ?? GL_BLEND_DST_RGB) ?? GL_ZERO,
      blendSrcAlpha: gl.getParameter(gl.BLEND_SRC_ALPHA ?? GL_BLEND_SRC_ALPHA) ?? GL_ONE,
      blendDstAlpha: gl.getParameter(gl.BLEND_DST_ALPHA ?? GL_BLEND_DST_ALPHA) ?? GL_ZERO,
      depthTest: Boolean(gl.isEnabled(gl.DEPTH_TEST ?? GL_DEPTH_TEST)),
      depthWrite: Boolean(gl.getParameter(gl.DEPTH_WRITEMASK ?? GL_DEPTH_WRITEMASK)),
      depthFunc: gl.getParameter(gl.DEPTH_FUNC ?? GL_DEPTH_FUNC) ?? GL_LESS,
      cullFace: Boolean(gl.isEnabled(gl.CULL_FACE ?? GL_CULL_FACE)),
      cullFaceMode: gl.getParameter(gl.CULL_FACE_MODE ?? GL_CULL_FACE_MODE) ?? GL_BACK,
      program: gl.getParameter(gl.CURRENT_PROGRAM ?? GL_CURRENT_PROGRAM),
      vao: gl.getParameter(gl.VERTEX_ARRAY_BINDING ?? GL_VERTEX_ARRAY_BINDING),
      activeTexture: activeUnit,
    };
  }

  resyncFromDevice(gl = this._gl) {
    if (!gl) {
      return { ok: false, code: "NO_GL_CONTEXT" };
    }
    this._gl = gl;
    const live = this._readDeviceState(gl);
    this._state.blend = live.blend;
    this._state.blendSrcRgb = live.blendSrcRgb;
    this._state.blendDstRgb = live.blendDstRgb;
    this._state.blendSrcAlpha = live.blendSrcAlpha;
    this._state.blendDstAlpha = live.blendDstAlpha;
    this._state.depthTest = live.depthTest;
    this._state.depthWrite = live.depthWrite;
    this._state.depthFunc = live.depthFunc;
    this._state.cullFace = live.cullFace;
    this._state.cullFaceMode = live.cullFaceMode;
    this._state.program = live.program;
    this._state.vao = live.vao;
    this._state.activeTexture = live.activeTexture;
    this._state.boundTextures.clear();
    this.resyncCount += 1;
    return { ok: true, state: this.getState(), resyncCount: this.resyncCount };
  }

  detectExternalMutation(gl = this._gl) {
    if (!gl) {
      return { ok: false, synchronized: false, code: "NO_GL_CONTEXT", mismatches: [] };
    }
    const live = this._readDeviceState(gl);
    const fields = [
      "blend",
      "depthTest",
      "depthWrite",
      "cullFace",
      "program",
      "vao",
      "activeTexture",
    ];
    const mismatches = [];
    for (let i = 0; i < fields.length; i += 1) {
      const f = fields[i];
      const cached = this._state[f];
      if (cached !== null && cached !== undefined && cached !== live[f]) {
        mismatches.push({ field: f, cached, actual: live[f] });
      }
    }
    if (this._state.blendSrcRgb !== null && this._state.blendSrcRgb !== live.blendSrcRgb) {
      mismatches.push({ field: "blendSrcRgb", cached: this._state.blendSrcRgb, actual: live.blendSrcRgb });
    }
    if (this._state.blendDstRgb !== null && this._state.blendDstRgb !== live.blendDstRgb) {
      mismatches.push({ field: "blendDstRgb", cached: this._state.blendDstRgb, actual: live.blendDstRgb });
    }
    if (this._state.cullFaceMode !== null && this._state.cullFaceMode !== live.cullFaceMode) {
      mismatches.push({ field: "cullFaceMode", cached: this._state.cullFaceMode, actual: live.cullFaceMode });
    }
    return {
      ok: true,
      synchronized: mismatches.length === 0,
      mismatches,
    };
  }

  auditAgainstDevice(gl = this._gl) {
    return this.detectExternalMutation(gl);
  }
}

export { normalMat3FromMat4 };
