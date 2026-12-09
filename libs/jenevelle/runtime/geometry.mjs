// Jenevelle v6 Runtime Vertex Layout Validation, InstancedMesh, BatchedMesh,
// Indexed Procedural Primitives, Curves & Parallel-Transport Tubes, Wide Lines, and Edge Extraction.
// Covers SWB6-010 through SWB6-018.
// Strict-CSP & offline file:// compatible (no eval, no fetch, no dynamic import).

import { mat4Identity } from "./math.mjs";

const INT32_MAX = 2147483647;
export const DEFAULT_MAX_PROCEDURAL_VERTICES = 262144;
export const INSTANCED_RENDER_PASSES = Object.freeze([
  "color",
  "shadow",
  "prepass",
  "reflection",
  "velocity",
]);

// WebGL2 component type enum -> byte width & canonical name.
export const VERTEX_COMPONENT_TYPES = Object.freeze({
  BYTE: Object.freeze({ name: "BYTE", glEnum: 0x1400, bytes: 1 }),
  UNSIGNED_BYTE: Object.freeze({ name: "UNSIGNED_BYTE", glEnum: 0x1401, bytes: 1 }),
  SHORT: Object.freeze({ name: "SHORT", glEnum: 0x1402, bytes: 2 }),
  UNSIGNED_SHORT: Object.freeze({ name: "UNSIGNED_SHORT", glEnum: 0x1403, bytes: 2 }),
  INT: Object.freeze({ name: "INT", glEnum: 0x1404, bytes: 4 }),
  UNSIGNED_INT: Object.freeze({ name: "UNSIGNED_INT", glEnum: 0x1405, bytes: 4 }),
  FLOAT: Object.freeze({ name: "FLOAT", glEnum: 0x1406, bytes: 4 }),
  HALF_FLOAT: Object.freeze({ name: "HALF_FLOAT", glEnum: 0x140b, bytes: 2 }),
});

const GL_ENUM_TO_COMPONENT = new Map(
  Object.values(VERTEX_COMPONENT_TYPES).map((info) => [info.glEnum, info]),
);

const GL_TRIANGLES = 0x0004;
const GL_UNSIGNED_INT = 0x1405;

function resolveComponentType(type) {
  if (typeof type === "string") {
    return VERTEX_COMPONENT_TYPES[type.toUpperCase()] || null;
  }
  if (typeof type === "number") {
    return GL_ENUM_TO_COMPONENT.get(type) || null;
  }
  return null;
}

function computeAabbFromPositions(positions) {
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
  if (!Number.isFinite(minX)) {
    return {
      min: new Float32Array([0, 0, 0]),
      max: new Float32Array([0, 0, 0]),
    };
  }
  return {
    min: new Float32Array([minX, minY, minZ]),
    max: new Float32Array([maxX, maxY, maxZ]),
  };
}

function checkedGridVertexCount(segU, segV, maxVertices) {
  if (
    !Number.isInteger(segU) ||
    !Number.isInteger(segV) ||
    segU <= 0 ||
    segV <= 0 ||
    segU > INT32_MAX - 1 ||
    segV > INT32_MAX - 1
  ) {
    return { ok: false, code: "INVALID_SEGMENTS", reason: "segment counts must be positive safe integers" };
  }
  if (!Number.isInteger(maxVertices) || maxVertices <= 0 || maxVertices > INT32_MAX) {
    return { ok: false, code: "INVALID_BUDGET", reason: "maxVertices must be a positive safe integer" };
  }
  const cols = segU + 1;
  const rows = segV + 1;
  if (cols > Math.floor(maxVertices / rows)) {
    return {
      ok: false,
      code: "VERTEX_BUDGET_EXCEEDED",
      reason: `grid (${cols} x ${rows}) exceeds maxVertices budget (${maxVertices})`,
      requestedVertices: cols * rows,
      maxVertices,
    };
  }
  return { ok: true, vertexCount: cols * rows };
}

// ============================================================================
// SWB6-010: Checked Interleaved Vertex Layout Validator
// ============================================================================

export function validateVertexLayout(layout, vertexCount, bufferByteLength, options = {}) {
  if (!layout || typeof layout !== "object") {
    return {
      ok: false,
      code: "INVALID_LAYOUT",
      reason: "layout descriptor must be an object",
      maxEndByte: 0,
      attributes: [],
    };
  }
  if (!Number.isSafeInteger(vertexCount) || vertexCount < 0 || vertexCount > INT32_MAX) {
    return {
      ok: false,
      code: "INVALID_VERTEX_COUNT",
      reason: `vertexCount must be an integer in [0, ${INT32_MAX}]`,
      maxEndByte: 0,
      attributes: [],
    };
  }
  if (!Number.isSafeInteger(bufferByteLength) || bufferByteLength < 0 || bufferByteLength > INT32_MAX) {
    return {
      ok: false,
      code: "INVALID_BUFFER_BYTE_LENGTH",
      reason: `bufferByteLength must be an integer in [0, ${INT32_MAX}]`,
      maxEndByte: 0,
      attributes: [],
    };
  }

  const rawAttrs = Array.isArray(layout) ? layout : layout.attributes;
  if (!Array.isArray(rawAttrs) || rawAttrs.length === 0) {
    return {
      ok: false,
      code: "EMPTY_ATTRIBUTES",
      reason: "layout must declare at least one vertex attribute",
      maxEndByte: 0,
      attributes: [],
    };
  }

  const defaultStride = Array.isArray(layout) ? undefined : layout.stride;
  const seenLocations = new Set();
  const normalizedAttributes = [];
  let maxEndByte = 0;

  for (let i = 0; i < rawAttrs.length; i += 1) {
    const attr = rawAttrs[i];
    if (!attr || typeof attr !== "object") {
      return {
        ok: false,
        code: "INVALID_ATTRIBUTE",
        reason: `attribute[${i}] must be an object`,
        attributeIndex: i,
        maxEndByte: 0,
        attributes: [],
      };
    }

    const name = attr.name !== undefined ? String(attr.name) : `attr_${i}`;
    const location = attr.location !== undefined ? attr.location : i;
    if (!Number.isSafeInteger(location) || location < 0) {
      return {
        ok: false,
        code: "INVALID_ATTRIBUTE_LOCATION",
        reason: `attribute[${i}] (${name}) has invalid location ${String(location)}`,
        attributeIndex: i,
        attributeName: name,
        maxEndByte: 0,
        attributes: [],
      };
    }
    if (seenLocations.has(location)) {
      return {
        ok: false,
        code: "DUPLICATE_ATTRIBUTE_LOCATION",
        reason: `attribute[${i}] (${name}) duplicates location ${location}`,
        attributeIndex: i,
        attributeName: name,
        maxEndByte: 0,
        attributes: [],
      };
    }
    seenLocations.add(location);

    const typeInfo = resolveComponentType(attr.type);
    if (!typeInfo) {
      return {
        ok: false,
        code: "UNSUPPORTED_COMPONENT_TYPE",
        reason: `attribute[${i}] (${name}) has unsupported component type ${String(attr.type)}`,
        attributeIndex: i,
        attributeName: name,
        maxEndByte: 0,
        attributes: [],
      };
    }

    const components = attr.components !== undefined ? attr.components : attr.size;
    if (!Number.isSafeInteger(components) || components < 1 || components > 4) {
      return {
        ok: false,
        code: "INVALID_COMPONENT_COUNT",
        reason: `attribute[${i}] (${name}) component count must be an integer in [1, 4]`,
        attributeIndex: i,
        attributeName: name,
        maxEndByte: 0,
        attributes: [],
      };
    }

    const elemBytes = components * typeInfo.bytes;
    const offset = attr.offset !== undefined ? attr.offset : 0;
    if (!Number.isSafeInteger(offset) || offset < 0 || offset > INT32_MAX) {
      return {
        ok: false,
        code: "INVALID_OFFSET",
        reason: `attribute[${i}] (${name}) offset must be a non-negative safe integer`,
        attributeIndex: i,
        attributeName: name,
        maxEndByte: 0,
        attributes: [],
      };
    }

    const stride = attr.stride !== undefined ? attr.stride : defaultStride;
    if (!Number.isSafeInteger(stride) || stride <= 0 || stride > INT32_MAX) {
      return {
        ok: false,
        code: "INVALID_STRIDE",
        reason: `attribute[${i}] (${name}) stride must be a positive safe integer`,
        attributeIndex: i,
        attributeName: name,
        maxEndByte: 0,
        attributes: [],
      };
    }

    if (elemBytes > stride || offset > stride - elemBytes) {
      return {
        ok: false,
        code: "ATTRIBUTE_EXCEEDS_STRIDE",
        reason: `attribute[${i}] (${name}) offset (${offset}) + elemBytes (${elemBytes}) exceeds stride (${stride})`,
        attributeIndex: i,
        attributeName: name,
        maxEndByte: 0,
        attributes: [],
      };
    }

    const divisor = attr.divisor !== undefined ? attr.divisor : 0;
    if (!Number.isSafeInteger(divisor) || divisor < 0 || divisor > INT32_MAX) {
      return {
        ok: false,
        code: "INVALID_DIVISOR",
        reason: `attribute[${i}] (${name}) divisor must be a non-negative safe integer`,
        attributeIndex: i,
        attributeName: name,
        maxEndByte: 0,
        attributes: [],
      };
    }

    const effectiveCount =
      divisor > 0 && options.instanceCount !== undefined
        ? Math.ceil(options.instanceCount / divisor)
        : vertexCount;

    if (!Number.isSafeInteger(effectiveCount) || effectiveCount < 0 || effectiveCount > INT32_MAX) {
      return {
        ok: false,
        code: "INVALID_EFFECTIVE_COUNT",
        reason: `attribute[${i}] (${name}) effective element count is invalid`,
        attributeIndex: i,
        attributeName: name,
        maxEndByte: 0,
        attributes: [],
      };
    }

    // Overflow-safe exact upper byte bound mirroring v6_kernels.mbt::vertex_layout_bounds_checked:
    // (count - 1) * stride + offset + elemBytes <= bufferByteLength.
    let endByte = 0;
    if (effectiveCount > 0) {
      const firstEnd = offset + elemBytes;
      if (firstEnd > bufferByteLength) {
        return {
          ok: false,
          code: "BUFFER_OVERRUN",
          reason: `attribute[${i}] (${name}) first vertex end byte (${firstEnd}) overruns buffer (${bufferByteLength})`,
          attributeIndex: i,
          attributeName: name,
          requiredBytes: firstEnd,
          bufferByteLength,
          maxEndByte: 0,
          attributes: [],
        };
      }
      const rem = bufferByteLength - firstEnd;
      const lastIndex = effectiveCount - 1;
      if (lastIndex > Math.floor(rem / stride)) {
        const requiredBytes = lastIndex * stride + firstEnd;
        return {
          ok: false,
          code: "BUFFER_OVERRUN",
          reason: `attribute[${i}] (${name}) final element end byte (${requiredBytes}) overruns buffer (${bufferByteLength})`,
          attributeIndex: i,
          attributeName: name,
          requiredBytes,
          bufferByteLength,
          maxEndByte: 0,
          attributes: [],
        };
      }
      endByte = lastIndex * stride + firstEnd;
    }

    if (endByte > maxEndByte) maxEndByte = endByte;

    normalizedAttributes.push({
      name,
      location,
      offset,
      stride,
      components,
      type: typeInfo.name,
      glType: typeInfo.glEnum,
      componentBytes: typeInfo.bytes,
      elemBytes,
      normalized: Boolean(attr.normalized),
      divisor,
      endByte,
    });
  }

  return {
    ok: true,
    code: "OK",
    stride: defaultStride ?? normalizedAttributes[0].stride,
    vertexCount,
    bufferByteLength,
    maxEndByte,
    attributes: normalizedAttributes,
  };
}

// ============================================================================
// SWB6-011, SWB6-012, SWB6-018: InstancedMesh (stable IDs, compaction, 5-pass coherence)
// ============================================================================

let _nextBufferHandleId = 1;

export class InstancedMesh {
  constructor(options = {}) {
    this.geometry = options.geometry || null;
    this.materialId = options.materialId !== undefined ? options.materialId : "default";
    this._records = new Map();
    this._nextInstanceId = 1;
    this._revision = 0;
    this._dirtyCompaction = true;

    this._visibleCount = 0;
    this._visibleTransforms = new Float32Array(0);
    this._visibleColors = new Float32Array(0);
    this._visibleInstanceIds = new Int32Array(0);
    this._idToSlot = new Map();
    this._slotToId = [];

    // Stable handle objects shared identically across all 5 render passes for a committed frame.
    this._transformBufferHandle = {
      handleId: _nextBufferHandleId++,
      kind: "instanced-transform-mat4",
      stride: 64,
      divisor: 1,
      revision: 0,
      data: this._visibleTransforms,
      byteLength: 0,
    };
    this._colorBufferHandle = {
      handleId: _nextBufferHandleId++,
      kind: "instanced-color-rgba32f",
      stride: 16,
      divisor: 1,
      revision: 0,
      data: this._visibleColors,
      byteLength: 0,
    };
    this._idBufferHandle = {
      handleId: _nextBufferHandleId++,
      kind: "instanced-stable-id-i32",
      stride: 4,
      divisor: 1,
      revision: 0,
      data: this._visibleInstanceIds,
      byteLength: 0,
    };

    if (Array.isArray(options.instances)) {
      for (let i = 0; i < options.instances.length; i += 1) {
        this.addInstance(options.instances[i]);
      }
    }
  }

  get revision() {
    return this._revision;
  }

  get totalCount() {
    return this._records.size;
  }

  get visibleCount() {
    if (this._dirtyCompaction) this.compactVisible();
    return this._visibleCount;
  }

  get instanceIds() {
    return Array.from(this._records.keys()).sort((a, b) => a - b);
  }

  get transformBufferHandle() {
    if (this._dirtyCompaction) this.compactVisible();
    return this._transformBufferHandle;
  }

  get colorBufferHandle() {
    if (this._dirtyCompaction) this.compactVisible();
    return this._colorBufferHandle;
  }

  get idBufferHandle() {
    if (this._dirtyCompaction) this.compactVisible();
    return this._idBufferHandle;
  }

  addInstance(spec = {}) {
    let id = spec.id;
    if (id === undefined || id === null) {
      while (this._records.has(this._nextInstanceId)) this._nextInstanceId += 1;
      id = this._nextInstanceId;
      this._nextInstanceId += 1;
    } else {
      if (!Number.isSafeInteger(id) || id <= 0 || id > INT32_MAX) {
        throw new RangeError(`INVALID_INSTANCE_ID: ${String(id)}`);
      }
      if (this._records.has(id)) {
        throw new RangeError(`DUPLICATE_INSTANCE_ID: ${id}`);
      }
      if (id >= this._nextInstanceId) this._nextInstanceId = id + 1;
    }

    const transform = new Float32Array(16);
    if (spec.transform) {
      for (let i = 0; i < 16; i += 1) {
        if (!Number.isFinite(spec.transform[i])) {
          throw new RangeError("NON_FINITE_INSTANCE_TRANSFORM");
        }
        transform[i] = spec.transform[i];
      }
    } else {
      mat4Identity(transform);
    }

    const color = new Float32Array([1, 1, 1, 1]);
    if (spec.color) {
      for (let i = 0; i < 4; i += 1) {
        const val = i < spec.color.length ? spec.color[i] : (i === 3 ? 1 : 0);
        if (!Number.isFinite(val)) throw new RangeError("NON_FINITE_INSTANCE_COLOR");
        color[i] = val;
      }
    }

    const visible = spec.visible !== undefined ? Boolean(spec.visible) : true;
    this._records.set(id, { id, transform, color, visible });
    this._dirtyCompaction = true;
    this._revision += 1;
    return id;
  }

  removeInstance(instanceId) {
    if (!this._records.has(instanceId)) {
      return { ok: false, code: "UNKNOWN_INSTANCE_ID", instanceId };
    }
    this._records.delete(instanceId);
    this._dirtyCompaction = true;
    this._revision += 1;
    return { ok: true, instanceId, revision: this._revision };
  }

  setVisible(instanceId, visible) {
    const rec = this._records.get(instanceId);
    if (!rec) return { ok: false, code: "UNKNOWN_INSTANCE_ID", instanceId };
    const next = Boolean(visible);
    if (rec.visible !== next) {
      rec.visible = next;
      this._dirtyCompaction = true;
      this._revision += 1;
    }
    return { ok: true, instanceId, visible: rec.visible, revision: this._revision };
  }

  isVisible(instanceId) {
    const rec = this._records.get(instanceId);
    return rec ? rec.visible : false;
  }

  setTransform(instanceId, mat4) {
    const rec = this._records.get(instanceId);
    if (!rec) return { ok: false, code: "UNKNOWN_INSTANCE_ID", instanceId };
    if (!mat4 || mat4.length < 16) {
      return { ok: false, code: "INVALID_MATRIX", instanceId };
    }
    for (let i = 0; i < 16; i += 1) {
      if (!Number.isFinite(mat4[i])) {
        return { ok: false, code: "NON_FINITE_INSTANCE_TRANSFORM", instanceId };
      }
    }
    rec.transform.set(mat4.slice(0, 16));
    this._revision += 1;

    // Targeted in-place slot update if already compacted and visible (SWB6-012).
    if (!this._dirtyCompaction && rec.visible) {
      const slot = this._idToSlot.get(instanceId);
      if (slot !== undefined) {
        this._visibleTransforms.set(rec.transform, slot * 16);
        this._transformBufferHandle.revision = this._revision;
      }
    }
    return { ok: true, instanceId, revision: this._revision };
  }

  getTransform(instanceId) {
    const rec = this._records.get(instanceId);
    return rec ? new Float32Array(rec.transform) : null;
  }

  setColor(instanceId, rgba) {
    const rec = this._records.get(instanceId);
    if (!rec) return { ok: false, code: "UNKNOWN_INSTANCE_ID", instanceId };
    if (!rgba || rgba.length < 3) {
      return { ok: false, code: "INVALID_COLOR", instanceId };
    }
    const r = rgba[0];
    const g = rgba[1];
    const b = rgba[2];
    const a = rgba.length >= 4 ? rgba[3] : 1.0;
    if (!Number.isFinite(r) || !Number.isFinite(g) || !Number.isFinite(b) || !Number.isFinite(a)) {
      return { ok: false, code: "NON_FINITE_INSTANCE_COLOR", instanceId };
    }
    rec.color[0] = r;
    rec.color[1] = g;
    rec.color[2] = b;
    rec.color[3] = a;
    this._revision += 1;

    if (!this._dirtyCompaction && rec.visible) {
      const slot = this._idToSlot.get(instanceId);
      if (slot !== undefined) {
        this._visibleColors.set(rec.color, slot * 4);
        this._colorBufferHandle.revision = this._revision;
      }
    }
    return { ok: true, instanceId, revision: this._revision };
  }

  getColor(instanceId) {
    const rec = this._records.get(instanceId);
    return rec ? new Float32Array(rec.color) : null;
  }

  compactVisible() {
    const sortedIds = this.instanceIds;
    const visibleRecs = [];
    for (let i = 0; i < sortedIds.length; i += 1) {
      const rec = this._records.get(sortedIds[i]);
      if (rec && rec.visible) visibleRecs.push(rec);
    }

    const count = visibleRecs.length;
    const transforms = new Float32Array(count * 16);
    const colors = new Float32Array(count * 4);
    const ids = new Int32Array(count);
    const idToSlot = new Map();
    const slotToId = new Array(count);

    for (let slot = 0; slot < count; slot += 1) {
      const rec = visibleRecs[slot];
      transforms.set(rec.transform, slot * 16);
      colors.set(rec.color, slot * 4);
      ids[slot] = rec.id;
      idToSlot.set(rec.id, slot);
      slotToId[slot] = rec.id;
    }

    this._visibleCount = count;
    this._visibleTransforms = transforms;
    this._visibleColors = colors;
    this._visibleInstanceIds = ids;
    this._idToSlot = idToSlot;
    this._slotToId = slotToId;
    this._dirtyCompaction = false;

    // Update shared buffer handles in place so handle references stay identical across passes.
    this._transformBufferHandle.data = transforms;
    this._transformBufferHandle.byteLength = transforms.byteLength;
    this._transformBufferHandle.revision = this._revision;

    this._colorBufferHandle.data = colors;
    this._colorBufferHandle.byteLength = colors.byteLength;
    this._colorBufferHandle.revision = this._revision;

    this._idBufferHandle.data = ids;
    this._idBufferHandle.byteLength = ids.byteLength;
    this._idBufferHandle.revision = this._revision;

    return {
      ok: true,
      visibleCount: count,
      revision: this._revision,
      idToSlot: new Map(this._idToSlot),
      slotToId: this._slotToId.slice(),
      transforms,
      colors,
      instanceIds: ids,
    };
  }

  getSlotForInstanceId(instanceId) {
    if (this._dirtyCompaction) this.compactVisible();
    const slot = this._idToSlot.get(instanceId);
    return slot === undefined ? -1 : slot;
  }

  getInstanceIdForSlot(slot) {
    if (this._dirtyCompaction) this.compactVisible();
    if (!Number.isInteger(slot) || slot < 0 || slot >= this._slotToId.length) return -1;
    return this._slotToId[slot];
  }

  getVisibleInstances() {
    if (this._dirtyCompaction) this.compactVisible();
    const out = new Array(this._visibleCount);
    for (let slot = 0; slot < this._visibleCount; slot += 1) {
      out[slot] = {
        instanceId: this._slotToId[slot],
        slot,
        transform: this._visibleTransforms.subarray(slot * 16, slot * 16 + 16),
        color: this._visibleColors.subarray(slot * 4, slot * 4 + 4),
      };
    }
    return out;
  }

  validateInstanceLayouts() {
    if (this._dirtyCompaction) this.compactVisible();
    const transformLayout = validateVertexLayout(
      {
        stride: 64,
        attributes: [
          { name: "iModelCol0", location: 4, offset: 0, components: 4, type: "FLOAT", divisor: 1 },
          { name: "iModelCol1", location: 5, offset: 16, components: 4, type: "FLOAT", divisor: 1 },
          { name: "iModelCol2", location: 6, offset: 32, components: 4, type: "FLOAT", divisor: 1 },
          { name: "iModelCol3", location: 7, offset: 48, components: 4, type: "FLOAT", divisor: 1 },
        ],
      },
      this._visibleCount,
      this._visibleTransforms.byteLength,
      { instanceCount: this._visibleCount },
    );
    const colorLayout = validateVertexLayout(
      {
        stride: 16,
        attributes: [
          { name: "iColor", location: 8, offset: 0, components: 4, type: "FLOAT", divisor: 1 },
        ],
      },
      this._visibleCount,
      this._visibleColors.byteLength,
      { instanceCount: this._visibleCount },
    );
    return {
      ok: transformLayout.ok && colorLayout.ok,
      transformLayout,
      colorLayout,
    };
  }

  buildPassDrawDescriptor(passName, options = {}) {
    if (!INSTANCED_RENDER_PASSES.includes(passName)) {
      return {
        ok: false,
        code: "UNKNOWN_RENDER_PASS",
        reason: `passName must be one of ${INSTANCED_RENDER_PASSES.join(", ")}`,
      };
    }
    if (this._dirtyCompaction) this.compactVisible();
    const visibleCount = this._visibleCount;
    return {
      ok: true,
      pass: passName,
      materialId: options.materialId ?? this.materialId,
      geometry: this.geometry,
      instanced: true,
      drawCount: visibleCount > 0 ? 1 : 0,
      instanceCount: visibleCount,
      indexCount: this.geometry && this.geometry.indices ? this.geometry.indices.length : 0,
      revision: this._revision,
      transformBufferHandle: this._transformBufferHandle,
      colorBufferHandle: this._colorBufferHandle,
      idBufferHandle: this._idBufferHandle,
      attributeDivisors: Object.freeze({
        iModelCol0: 1,
        iModelCol1: 1,
        iModelCol2: 1,
        iModelCol3: 1,
        iColor: 1,
        iStableId: 1,
      }),
    };
  }

  buildAllPassDrawDescriptors(options = {}) {
    if (this._dirtyCompaction) this.compactVisible();
    const descriptors = {};
    for (let i = 0; i < INSTANCED_RENDER_PASSES.length; i += 1) {
      const pass = INSTANCED_RENDER_PASSES[i];
      descriptors[pass] = this.buildPassDrawDescriptor(pass, options);
    }
    return descriptors;
  }
}

// ============================================================================
// SWB6-013: BatchedMesh (shared arenas, stable sourceIds, multi-draw + fallback)
// ============================================================================

export class BatchedMesh {
  constructor(options = {}) {
    this.materialId = options.materialId !== undefined ? options.materialId : "default";
    this.maxVertices = options.maxVertices ?? 65536;
    this.maxIndices = options.maxIndices ?? 196608;
    if (!Number.isInteger(this.maxVertices) || this.maxVertices <= 0 || this.maxVertices > INT32_MAX) {
      throw new RangeError("INVALID_MAX_VERTICES");
    }
    if (!Number.isInteger(this.maxIndices) || this.maxIndices <= 0 || this.maxIndices > INT32_MAX) {
      throw new RangeError("INVALID_MAX_INDICES");
    }

    // Interleaved vertex arena: position(3) + normal(3) + uv(2) = 8 floats = 32 bytes per vertex.
    this.vertexStrideFloats = 8;
    this.vertexStrideBytes = 32;
    this._vertexArena = new Float32Array(this.maxVertices * this.vertexStrideFloats);
    this._indexArena = new Uint32Array(this.maxIndices);
    this._usedVertices = 0;
    this._usedIndices = 0;
    this._ranges = new Map();
    this._nextSourceId = 1;
    this._revision = 0;
  }

  get revision() {
    return this._revision;
  }

  get vertexCount() {
    return this._usedVertices;
  }

  get indexCount() {
    return this._usedIndices;
  }

  get vertexArena() {
    return this._vertexArena.subarray(0, this._usedVertices * this.vertexStrideFloats);
  }

  get indexArena() {
    return this._indexArena.subarray(0, this._usedIndices);
  }

  addMesh(mesh, options = {}) {
    if (!mesh || !mesh.positions || !mesh.indices) {
      return { ok: false, code: "INVALID_MESH", reason: "mesh must provide positions and indices" };
    }
    const vertexCount = Math.floor(mesh.positions.length / 3);
    const indexCount = mesh.indices.length;
    if (vertexCount <= 0 || indexCount <= 0 || indexCount % 3 !== 0) {
      return { ok: false, code: "INVALID_MESH_COUNTS", reason: "mesh requires non-empty vertices and triangle indices" };
    }
    if (this._usedVertices + vertexCount > this.maxVertices) {
      return {
        ok: false,
        code: "VERTEX_ARENA_OVERFLOW",
        reason: `adding ${vertexCount} vertices exceeds maxVertices (${this.maxVertices})`,
      };
    }
    if (this._usedIndices + indexCount > this.maxIndices) {
      return {
        ok: false,
        code: "INDEX_ARENA_OVERFLOW",
        reason: `adding ${indexCount} indices exceeds maxIndices (${this.maxIndices})`,
      };
    }

    // Validate finite vertex positions and index bounds before touching arenas.
    for (let i = 0; i < vertexCount * 3; i += 1) {
      if (!Number.isFinite(mesh.positions[i])) {
        return {
          ok: false,
          code: "NON_FINITE_POSITION",
          reason: `mesh position[${i}] is non-finite`,
        };
      }
    }
    for (let i = 0; i < indexCount; i += 1) {
      const idx = mesh.indices[i];
      if (!Number.isInteger(idx) || idx < 0 || idx >= vertexCount) {
        return {
          ok: false,
          code: "INDEX_OUT_OF_RANGE",
          reason: `mesh index[${i}]=${String(idx)} out of range [0, ${vertexCount})`,
        };
      }
    }

    let sourceId = options.sourceId;
    if (sourceId === undefined || sourceId === null) {
      while (this._ranges.has(this._nextSourceId)) this._nextSourceId += 1;
      sourceId = this._nextSourceId;
      this._nextSourceId += 1;
    } else {
      if (!Number.isSafeInteger(sourceId) || sourceId <= 0 || sourceId > INT32_MAX) {
        return { ok: false, code: "INVALID_SOURCE_ID", reason: `invalid sourceId ${String(sourceId)}` };
      }
      if (this._ranges.has(sourceId)) {
        return { ok: false, code: "DUPLICATE_SOURCE_ID", reason: `duplicate sourceId ${sourceId}` };
      }
      if (sourceId >= this._nextSourceId) this._nextSourceId = sourceId + 1;
    }

    const baseVertex = this._usedVertices;
    const indexOffset = this._usedIndices;
    const normals = mesh.normals;
    const uvs = mesh.uvs;

    for (let v = 0; v < vertexCount; v += 1) {
      const dst = (baseVertex + v) * this.vertexStrideFloats;
      this._vertexArena[dst] = mesh.positions[v * 3];
      this._vertexArena[dst + 1] = mesh.positions[v * 3 + 1];
      this._vertexArena[dst + 2] = mesh.positions[v * 3 + 2];
      this._vertexArena[dst + 3] = normals && v * 3 + 2 < normals.length ? normals[v * 3] : 0;
      this._vertexArena[dst + 4] = normals && v * 3 + 2 < normals.length ? normals[v * 3 + 1] : 1;
      this._vertexArena[dst + 5] = normals && v * 3 + 2 < normals.length ? normals[v * 3 + 2] : 0;
      this._vertexArena[dst + 6] = uvs && v * 2 + 1 < uvs.length ? uvs[v * 2] : 0;
      this._vertexArena[dst + 7] = uvs && v * 2 + 1 < uvs.length ? uvs[v * 2 + 1] : 0;
    }

    // Bake baseVertex into shared Uint32 index arena so both WEBGL_multi_draw and drawElements match.
    for (let i = 0; i < indexCount; i += 1) {
      this._indexArena[indexOffset + i] = mesh.indices[i] + baseVertex;
    }

    this._usedVertices += vertexCount;
    this._usedIndices += indexCount;

    const range = {
      sourceId,
      baseVertex,
      vertexCount,
      indexOffset,
      indexCount,
      byteOffset: indexOffset * 4,
      visible: options.visible !== undefined ? Boolean(options.visible) : true,
    };
    this._ranges.set(sourceId, range);
    this._revision += 1;

    return { ok: true, sourceId, range: { ...range }, revision: this._revision };
  }

  removeRange(sourceId) {
    if (!this._ranges.has(sourceId)) {
      return { ok: false, code: "UNKNOWN_SOURCE_ID", sourceId };
    }
    this._ranges.delete(sourceId);
    this._revision += 1;
    return { ok: true, sourceId, revision: this._revision };
  }

  removeMesh(sourceId) {
    return this.removeRange(sourceId);
  }

  setRangeVisible(sourceId, visible) {
    const range = this._ranges.get(sourceId);
    if (!range) return { ok: false, code: "UNKNOWN_SOURCE_ID", sourceId };
    range.visible = Boolean(visible);
    this._revision += 1;
    return { ok: true, sourceId, visible: range.visible, revision: this._revision };
  }

  getRange(sourceId) {
    const r = this._ranges.get(sourceId);
    return r ? { ...r } : null;
  }

  getVisibleRanges() {
    const ids = Array.from(this._ranges.keys()).sort((a, b) => a - b);
    const out = [];
    for (let i = 0; i < ids.length; i += 1) {
      const r = this._ranges.get(ids[i]);
      if (r && r.visible) out.push({ ...r });
    }
    return out;
  }

  buildMultiDrawArrays() {
    const ranges = this.getVisibleRanges();
    const drawCount = ranges.length;
    const counts = new Int32Array(drawCount);
    const offsetsBytes = new Int32Array(drawCount);
    const sourceIds = new Int32Array(drawCount);
    let totalIndices = 0;

    for (let i = 0; i < drawCount; i += 1) {
      counts[i] = ranges[i].indexCount;
      offsetsBytes[i] = ranges[i].byteOffset;
      sourceIds[i] = ranges[i].sourceId;
      totalIndices += ranges[i].indexCount;
    }

    return {
      drawCount,
      counts,
      offsetsBytes,
      sourceIds,
      totalIndices,
      indexType: GL_UNSIGNED_INT,
      ranges,
    };
  }

  execute(gl, options = {}) {
    const mode = options.mode ?? GL_TRIANGLES;
    const plan = this.buildMultiDrawArrays();
    const coveredRanges = [];
    const multiDrawExt = options.forceFallback
      ? null
      : (options.multiDrawExt ?? (gl && typeof gl.getExtension === "function" ? gl.getExtension("WEBGL_multi_draw") : null));

    if (multiDrawExt && typeof multiDrawExt.multiDrawElementsWEBGL === "function") {
      if (plan.drawCount > 0) {
        multiDrawExt.multiDrawElementsWEBGL(
          mode,
          plan.counts,
          0,
          plan.indexType,
          plan.offsetsBytes,
          0,
          plan.drawCount,
        );
      }
      for (let i = 0; i < plan.drawCount; i += 1) {
        coveredRanges.push({
          sourceId: plan.ranges[i].sourceId,
          indexOffset: plan.ranges[i].indexOffset,
          indexCount: plan.ranges[i].indexCount,
          byteOffset: plan.ranges[i].byteOffset,
          baseVertex: plan.ranges[i].baseVertex,
        });
      }
      return {
        ok: true,
        path: "multi_draw",
        drawCalls: plan.drawCount > 0 ? 1 : 0,
        rangeCount: plan.drawCount,
        totalIndices: plan.totalIndices,
        coveredSourceIds: Array.from(plan.sourceIds),
        coveredRanges,
      };
    }

    // Portable range-loop fallback producing identical draw coverage and sourceId preservation.
    for (let i = 0; i < plan.drawCount; i += 1) {
      if (gl && typeof gl.drawElements === "function") {
        gl.drawElements(mode, plan.counts[i], plan.indexType, plan.offsetsBytes[i]);
      }
      coveredRanges.push({
        sourceId: plan.ranges[i].sourceId,
        indexOffset: plan.ranges[i].indexOffset,
        indexCount: plan.ranges[i].indexCount,
        byteOffset: plan.ranges[i].byteOffset,
        baseVertex: plan.ranges[i].baseVertex,
      });
    }

    return {
      ok: true,
      path: "range_loop",
      drawCalls: plan.drawCount,
      rangeCount: plan.drawCount,
      totalIndices: plan.totalIndices,
      coveredSourceIds: Array.from(plan.sourceIds),
      coveredRanges,
    };
  }
}

// ============================================================================
// SWB6-014: Indexed Procedural Primitives (CCW outward winding, unit normals, [0,1] UVs)
// ============================================================================

export function createPlaneGeometry(options = {}) {
  const width = options.width !== undefined ? Number(options.width) : 1;
  const height = options.height !== undefined ? Number(options.height) : 1;
  const widthSegments = options.widthSegments !== undefined ? options.widthSegments : 1;
  const heightSegments = options.heightSegments !== undefined ? options.heightSegments : 1;
  const maxVertices = options.maxVertices ?? DEFAULT_MAX_PROCEDURAL_VERTICES;

  if (!Number.isFinite(width) || !Number.isFinite(height) || width <= 0 || height <= 0) {
    return { ok: false, code: "INVALID_DIMENSIONS", reason: "plane width and height must be finite and > 0" };
  }
  const budget = checkedGridVertexCount(widthSegments, heightSegments, maxVertices);
  if (!budget.ok) return budget;

  const gridX1 = widthSegments + 1;
  const gridY1 = heightSegments + 1;
  const vertexCount = budget.vertexCount;
  const indexCount = widthSegments * heightSegments * 6;

  const positions = new Float32Array(vertexCount * 3);
  const normals = new Float32Array(vertexCount * 3);
  const uvs = new Float32Array(vertexCount * 2);
  const indices = new Uint32Array(indexCount);

  const halfW = width * 0.5;
  const halfH = height * 0.5;
  const segW = width / widthSegments;
  const segH = height / heightSegments;

  let vIdx = 0;
  for (let iy = 0; iy < gridY1; iy += 1) {
    const y = halfH - iy * segH;
    const v = 1.0 - iy / heightSegments;
    for (let ix = 0; ix < gridX1; ix += 1) {
      const x = -halfW + ix * segW;
      const u = ix / widthSegments;
      positions[vIdx * 3] = x;
      positions[vIdx * 3 + 1] = y;
      positions[vIdx * 3 + 2] = 0;
      normals[vIdx * 3] = 0;
      normals[vIdx * 3 + 1] = 0;
      normals[vIdx * 3 + 2] = 1;
      uvs[vIdx * 2] = u;
      uvs[vIdx * 2 + 1] = v;
      vIdx += 1;
    }
  }

  let iIdx = 0;
  for (let iy = 0; iy < heightSegments; iy += 1) {
    for (let ix = 0; ix < widthSegments; ix += 1) {
      const a = iy * gridX1 + ix;
      const b = (iy + 1) * gridX1 + ix;
      const c = (iy + 1) * gridX1 + ix + 1;
      const d = iy * gridX1 + ix + 1;
      indices[iIdx++] = a;
      indices[iIdx++] = b;
      indices[iIdx++] = d;
      indices[iIdx++] = b;
      indices[iIdx++] = c;
      indices[iIdx++] = d;
    }
  }

  return {
    ok: true,
    kind: "plane",
    positions,
    normals,
    uvs,
    indices,
    bounds: computeAabbFromPositions(positions),
    vertexCount,
    indexCount,
  };
}

export function createBoxGeometry(options = {}) {
  const width = options.width !== undefined ? Number(options.width) : 1;
  const height = options.height !== undefined ? Number(options.height) : 1;
  const depth = options.depth !== undefined ? Number(options.depth) : 1;
  const widthSegments = options.widthSegments !== undefined ? options.widthSegments : 1;
  const heightSegments = options.heightSegments !== undefined ? options.heightSegments : 1;
  const depthSegments = options.depthSegments !== undefined ? options.depthSegments : 1;
  const maxVertices = options.maxVertices ?? DEFAULT_MAX_PROCEDURAL_VERTICES;

  if (
    !Number.isFinite(width) ||
    !Number.isFinite(height) ||
    !Number.isFinite(depth) ||
    width <= 0 ||
    height <= 0 ||
    depth <= 0
  ) {
    return { ok: false, code: "INVALID_DIMENSIONS", reason: "box width, height, and depth must be finite and > 0" };
  }

  const pxCheck = checkedGridVertexCount(depthSegments, heightSegments, maxVertices);
  if (!pxCheck.ok) return pxCheck;
  const pyCheck = checkedGridVertexCount(widthSegments, depthSegments, maxVertices);
  if (!pyCheck.ok) return pyCheck;
  const pzCheck = checkedGridVertexCount(widthSegments, heightSegments, maxVertices);
  if (!pzCheck.ok) return pzCheck;

  const totalVerts = 2 * pxCheck.vertexCount + 2 * pyCheck.vertexCount + 2 * pzCheck.vertexCount;
  if (totalVerts > maxVertices) {
    return {
      ok: false,
      code: "VERTEX_BUDGET_EXCEEDED",
      reason: `box vertex count (${totalVerts}) exceeds maxVertices (${maxVertices})`,
      requestedVertices: totalVerts,
      maxVertices,
    };
  }

  const totalIndices =
    2 * (depthSegments * heightSegments + widthSegments * depthSegments + widthSegments * heightSegments) * 6;
  const positions = new Float32Array(totalVerts * 3);
  const normals = new Float32Array(totalVerts * 3);
  const uvs = new Float32Array(totalVerts * 2);
  const indices = new Uint32Array(totalIndices);

  let vCursor = 0;
  let iCursor = 0;

  const buildFace = (uAxis, vAxis, wAxis, uDir, vDir, faceW, faceH, faceDepth, gridX, gridY) => {
    const segW = faceW / gridX;
    const segH = faceH / gridY;
    const halfW = faceW * 0.5;
    const halfH = faceH * 0.5;
    const halfD = faceDepth * 0.5;
    const gridX1 = gridX + 1;
    const gridY1 = gridY + 1;
    const baseVertex = vCursor;
    const vec = [0, 0, 0];
    const nrm = [0, 0, 0];
    nrm[wAxis] = faceDepth > 0 ? 1 : -1;

    for (let iy = 0; iy < gridY1; iy += 1) {
      const y = iy * segH - halfH;
      for (let ix = 0; ix < gridX1; ix += 1) {
        const x = ix * segW - halfW;
        vec[uAxis] = x * uDir;
        vec[vAxis] = y * vDir;
        vec[wAxis] = halfD;

        positions[vCursor * 3] = vec[0];
        positions[vCursor * 3 + 1] = vec[1];
        positions[vCursor * 3 + 2] = vec[2];
        normals[vCursor * 3] = nrm[0];
        normals[vCursor * 3 + 1] = nrm[1];
        normals[vCursor * 3 + 2] = nrm[2];
        uvs[vCursor * 2] = ix / gridX;
        uvs[vCursor * 2 + 1] = 1.0 - iy / gridY;
        vCursor += 1;
      }
    }

    for (let iy = 0; iy < gridY; iy += 1) {
      for (let ix = 0; ix < gridX; ix += 1) {
        const a = baseVertex + iy * gridX1 + ix;
        const b = baseVertex + (iy + 1) * gridX1 + ix;
        const c = baseVertex + (iy + 1) * gridX1 + ix + 1;
        const d = baseVertex + iy * gridX1 + ix + 1;
        indices[iCursor++] = a;
        indices[iCursor++] = b;
        indices[iCursor++] = d;
        indices[iCursor++] = b;
        indices[iCursor++] = c;
        indices[iCursor++] = d;
      }
    }
  };

  buildFace(2, 1, 0, -1, -1, depth, height, width, depthSegments, heightSegments); // +X
  buildFace(2, 1, 0, 1, -1, depth, height, -width, depthSegments, heightSegments); // -X
  buildFace(0, 2, 1, 1, 1, width, depth, height, widthSegments, depthSegments); // +Y
  buildFace(0, 2, 1, 1, -1, width, depth, -height, widthSegments, depthSegments); // -Y
  buildFace(0, 1, 2, 1, -1, width, height, depth, widthSegments, heightSegments); // +Z
  buildFace(0, 1, 2, -1, -1, width, height, -depth, widthSegments, heightSegments); // -Z

  return {
    ok: true,
    kind: "box",
    positions,
    normals,
    uvs,
    indices,
    bounds: computeAabbFromPositions(positions),
    vertexCount: vCursor,
    indexCount: iCursor,
  };
}

export function createSphereGeometry(options = {}) {
  const radius = options.radius !== undefined ? Number(options.radius) : 0.5;
  const widthSegments = options.widthSegments !== undefined ? options.widthSegments : 16;
  const heightSegments = options.heightSegments !== undefined ? options.heightSegments : 12;
  const phiStart = options.phiStart !== undefined ? Number(options.phiStart) : 0;
  const phiLength = options.phiLength !== undefined ? Number(options.phiLength) : Math.PI * 2;
  const thetaStart = options.thetaStart !== undefined ? Number(options.thetaStart) : 0;
  const thetaLength = options.thetaLength !== undefined ? Number(options.thetaLength) : Math.PI;
  const maxVertices = options.maxVertices ?? DEFAULT_MAX_PROCEDURAL_VERTICES;

  if (
    !Number.isFinite(radius) ||
    radius <= 0 ||
    !Number.isFinite(phiStart) ||
    !Number.isFinite(phiLength) ||
    phiLength <= 0 ||
    !Number.isFinite(thetaStart) ||
    !Number.isFinite(thetaLength) ||
    thetaLength <= 0
  ) {
    return { ok: false, code: "INVALID_DIMENSIONS", reason: "sphere radius and angular spans must be finite and > 0" };
  }
  if (!Number.isInteger(widthSegments) || widthSegments < 3 || !Number.isInteger(heightSegments) || heightSegments < 2) {
    return { ok: false, code: "INVALID_SEGMENTS", reason: "sphere requires widthSegments >= 3 and heightSegments >= 2" };
  }
  const budget = checkedGridVertexCount(widthSegments, heightSegments, maxVertices);
  if (!budget.ok) return budget;

  const gridX1 = widthSegments + 1;
  const gridY1 = heightSegments + 1;
  const vertexCount = budget.vertexCount;
  const positions = new Float32Array(vertexCount * 3);
  const normals = new Float32Array(vertexCount * 3);
  const uvs = new Float32Array(vertexCount * 2);

  let vIdx = 0;
  for (let iy = 0; iy < gridY1; iy += 1) {
    const v = iy / heightSegments;
    const theta = thetaStart + v * thetaLength;
    const sinTheta = Math.sin(theta);
    const cosTheta = Math.cos(theta);
    for (let ix = 0; ix < gridX1; ix += 1) {
      const u = ix / widthSegments;
      const phi = phiStart + u * phiLength;
      const nx = -Math.cos(phi) * sinTheta;
      const ny = cosTheta;
      const nz = Math.sin(phi) * sinTheta;
      positions[vIdx * 3] = radius * nx;
      positions[vIdx * 3 + 1] = radius * ny;
      positions[vIdx * 3 + 2] = radius * nz;
      normals[vIdx * 3] = nx;
      normals[vIdx * 3 + 1] = ny;
      normals[vIdx * 3 + 2] = nz;
      uvs[vIdx * 2] = u;
      uvs[vIdx * 2 + 1] = 1.0 - v;
      vIdx += 1;
    }
  }

  const indexList = [];
  const thetaEnd = Math.min(thetaStart + thetaLength, Math.PI);
  for (let iy = 0; iy < heightSegments; iy += 1) {
    for (let ix = 0; ix < widthSegments; ix += 1) {
      const a = iy * gridX1 + ix + 1;
      const b = iy * gridX1 + ix;
      const c = (iy + 1) * gridX1 + ix;
      const d = (iy + 1) * gridX1 + ix + 1;

      if (iy !== 0 || thetaStart > 1e-6) {
        indexList.push(b, d, a);
      }
      if (iy !== heightSegments - 1 || thetaEnd < Math.PI - 1e-6) {
        indexList.push(b, c, d);
      }
    }
  }

  const indices = new Uint32Array(indexList);
  return {
    ok: true,
    kind: "sphere",
    positions,
    normals,
    uvs,
    indices,
    bounds: computeAabbFromPositions(positions),
    vertexCount,
    indexCount: indices.length,
  };
}

export function createCylinderGeometry(options = {}) {
  const radiusTop = options.radiusTop !== undefined ? Number(options.radiusTop) : 0.5;
  const radiusBottom = options.radiusBottom !== undefined ? Number(options.radiusBottom) : 0.5;
  const height = options.height !== undefined ? Number(options.height) : 1;
  const radialSegments = options.radialSegments !== undefined ? options.radialSegments : 16;
  const heightSegments = options.heightSegments !== undefined ? options.heightSegments : 1;
  const openEnded = Boolean(options.openEnded);
  const thetaStart = options.thetaStart !== undefined ? Number(options.thetaStart) : 0;
  const thetaLength = options.thetaLength !== undefined ? Number(options.thetaLength) : Math.PI * 2;
  const maxVertices = options.maxVertices ?? DEFAULT_MAX_PROCEDURAL_VERTICES;

  if (
    !Number.isFinite(radiusTop) ||
    !Number.isFinite(radiusBottom) ||
    !Number.isFinite(height) ||
    radiusTop < 0 ||
    radiusBottom < 0 ||
    (radiusTop === 0 && radiusBottom === 0) ||
    height <= 0 ||
    !Number.isFinite(thetaStart) ||
    !Number.isFinite(thetaLength) ||
    thetaLength <= 0
  ) {
    return {
      ok: false,
      code: "INVALID_DIMENSIONS",
      reason: "cylinder requires finite height > 0, non-negative radii (not both zero), and thetaLength > 0",
    };
  }
  if (!Number.isInteger(radialSegments) || radialSegments < 3 || !Number.isInteger(heightSegments) || heightSegments < 1) {
    return {
      ok: false,
      code: "INVALID_SEGMENTS",
      reason: "cylinder requires radialSegments >= 3 and heightSegments >= 1",
    };
  }

  const sideBudget = checkedGridVertexCount(radialSegments, heightSegments, maxVertices);
  if (!sideBudget.ok) return sideBudget;

  let capVertices = 0;
  if (!openEnded) {
    if (radiusTop > 0) capVertices += 1 + (radialSegments + 1);
    if (radiusBottom > 0) capVertices += 1 + (radialSegments + 1);
  }
  const totalVertices = sideBudget.vertexCount + capVertices;
  if (totalVertices > maxVertices) {
    return {
      ok: false,
      code: "VERTEX_BUDGET_EXCEEDED",
      reason: `cylinder vertex count (${totalVertices}) exceeds maxVertices (${maxVertices})`,
      requestedVertices: totalVertices,
      maxVertices,
    };
  }

  const positions = new Float32Array(totalVertices * 3);
  const normals = new Float32Array(totalVertices * 3);
  const uvs = new Float32Array(totalVertices * 2);
  const indexList = [];

  const halfHeight = height * 0.5;
  const slope = (radiusBottom - radiusTop) / height;
  const invSlopeLen = 1.0 / Math.hypot(1.0, slope);
  const gridX1 = radialSegments + 1;
  let vCursor = 0;

  // Torso vertices.
  for (let iy = 0; iy <= heightSegments; iy += 1) {
    const v = iy / heightSegments;
    const radius = v * (radiusBottom - radiusTop) + radiusTop;
    const y = halfHeight - v * height;
    for (let ix = 0; ix <= radialSegments; ix += 1) {
      const u = ix / radialSegments;
      const theta = thetaStart + u * thetaLength;
      const sinT = Math.sin(theta);
      const cosT = Math.cos(theta);
      positions[vCursor * 3] = radius * sinT;
      positions[vCursor * 3 + 1] = y;
      positions[vCursor * 3 + 2] = radius * cosT;
      normals[vCursor * 3] = sinT * invSlopeLen;
      normals[vCursor * 3 + 1] = slope * invSlopeLen;
      normals[vCursor * 3 + 2] = cosT * invSlopeLen;
      uvs[vCursor * 2] = u;
      uvs[vCursor * 2 + 1] = 1.0 - v;
      vCursor += 1;
    }
  }

  // Torso indices (outward CCW, skipping zero-radius apex degenerate triangles).
  for (let iy = 0; iy < heightSegments; iy += 1) {
    for (let ix = 0; ix < radialSegments; ix += 1) {
      const a = iy * gridX1 + ix;
      const b = (iy + 1) * gridX1 + ix;
      const c = (iy + 1) * gridX1 + ix + 1;
      const d = iy * gridX1 + ix + 1;
      if (iy > 0 || radiusTop > 0) {
        indexList.push(a, b, d);
      }
      if (iy < heightSegments - 1 || radiusBottom > 0) {
        indexList.push(b, c, d);
      }
    }
  }

  const buildCap = (top) => {
    const radius = top ? radiusTop : radiusBottom;
    const sign = top ? 1 : -1;
    const y = halfHeight * sign;
    const centerIdx = vCursor;

    positions[vCursor * 3] = 0;
    positions[vCursor * 3 + 1] = y;
    positions[vCursor * 3 + 2] = 0;
    normals[vCursor * 3] = 0;
    normals[vCursor * 3 + 1] = sign;
    normals[vCursor * 3 + 2] = 0;
    uvs[vCursor * 2] = 0.5;
    uvs[vCursor * 2 + 1] = 0.5;
    vCursor += 1;

    const ringStart = vCursor;
    for (let ix = 0; ix <= radialSegments; ix += 1) {
      const u = ix / radialSegments;
      const theta = thetaStart + u * thetaLength;
      const sinT = Math.sin(theta);
      const cosT = Math.cos(theta);
      positions[vCursor * 3] = radius * sinT;
      positions[vCursor * 3 + 1] = y;
      positions[vCursor * 3 + 2] = radius * cosT;
      normals[vCursor * 3] = 0;
      normals[vCursor * 3 + 1] = sign;
      normals[vCursor * 3 + 2] = 0;
      uvs[vCursor * 2] = cosT * 0.5 + 0.5;
      uvs[vCursor * 2 + 1] = sinT * 0.5 * sign + 0.5;
      vCursor += 1;
    }

    for (let ix = 0; ix < radialSegments; ix += 1) {
      const r0 = ringStart + ix;
      const r1 = ringStart + ix + 1;
      if (top) {
        indexList.push(centerIdx, r0, r1);
      } else {
        indexList.push(centerIdx, r1, r0);
      }
    }
  };

  if (!openEnded) {
    if (radiusTop > 0) buildCap(true);
    if (radiusBottom > 0) buildCap(false);
  }

  const indices = new Uint32Array(indexList);
  return {
    ok: true,
    kind: options._kind || "cylinder",
    positions,
    normals,
    uvs,
    indices,
    bounds: computeAabbFromPositions(positions),
    vertexCount: vCursor,
    indexCount: indices.length,
  };
}

export function createConeGeometry(options = {}) {
  const radius = options.radius !== undefined ? Number(options.radius) : 0.5;
  if (!Number.isFinite(radius) || radius <= 0) {
    return { ok: false, code: "INVALID_DIMENSIONS", reason: "cone radius must be finite and > 0" };
  }
  return createCylinderGeometry({
    ...options,
    radiusTop: 0,
    radiusBottom: radius,
    _kind: "cone",
  });
}

export function createTorusGeometry(options = {}) {
  const radius = options.radius !== undefined ? Number(options.radius) : 0.5;
  const tube = options.tube !== undefined ? Number(options.tube) : 0.2;
  const radialSegments = options.radialSegments !== undefined ? options.radialSegments : 12;
  const tubularSegments = options.tubularSegments !== undefined ? options.tubularSegments : 24;
  const arc = options.arc !== undefined ? Number(options.arc) : Math.PI * 2;
  const maxVertices = options.maxVertices ?? DEFAULT_MAX_PROCEDURAL_VERTICES;

  if (
    !Number.isFinite(radius) ||
    !Number.isFinite(tube) ||
    !Number.isFinite(arc) ||
    radius <= 0 ||
    tube <= 0 ||
    arc <= 0
  ) {
    return { ok: false, code: "INVALID_DIMENSIONS", reason: "torus radius, tube, and arc must be finite and > 0" };
  }
  if (!Number.isInteger(radialSegments) || radialSegments < 3 || !Number.isInteger(tubularSegments) || tubularSegments < 3) {
    return { ok: false, code: "INVALID_SEGMENTS", reason: "torus requires radialSegments >= 3 and tubularSegments >= 3" };
  }

  const budget = checkedGridVertexCount(tubularSegments, radialSegments, maxVertices);
  if (!budget.ok) return budget;

  const gridU1 = tubularSegments + 1;
  const gridV1 = radialSegments + 1;
  const vertexCount = budget.vertexCount;
  const indexCount = radialSegments * tubularSegments * 6;

  const positions = new Float32Array(vertexCount * 3);
  const normals = new Float32Array(vertexCount * 3);
  const uvs = new Float32Array(vertexCount * 2);
  const indices = new Uint32Array(indexCount);

  let vCursor = 0;
  for (let j = 0; j < gridV1; j += 1) {
    const vFrac = j / radialSegments;
    const vAngle = vFrac * Math.PI * 2;
    const cosV = Math.cos(vAngle);
    const sinV = Math.sin(vAngle);
    for (let i = 0; i < gridU1; i += 1) {
      const uFrac = i / tubularSegments;
      const uAngle = uFrac * arc;
      const cosU = Math.cos(uAngle);
      const sinU = Math.sin(uAngle);

      const radialDist = radius + tube * cosV;
      positions[vCursor * 3] = radialDist * cosU;
      positions[vCursor * 3 + 1] = radialDist * sinU;
      positions[vCursor * 3 + 2] = tube * sinV;

      normals[vCursor * 3] = cosV * cosU;
      normals[vCursor * 3 + 1] = cosV * sinU;
      normals[vCursor * 3 + 2] = sinV;

      uvs[vCursor * 2] = uFrac;
      uvs[vCursor * 2 + 1] = vFrac;
      vCursor += 1;
    }
  }

  let iCursor = 0;
  for (let j = 0; j < radialSegments; j += 1) {
    for (let i = 0; i < tubularSegments; i += 1) {
      const a = j * gridU1 + i;
      const b = j * gridU1 + i + 1;
      const c = (j + 1) * gridU1 + i + 1;
      const d = (j + 1) * gridU1 + i;
      indices[iCursor++] = a;
      indices[iCursor++] = b;
      indices[iCursor++] = d;
      indices[iCursor++] = b;
      indices[iCursor++] = c;
      indices[iCursor++] = d;
    }
  }

  return {
    ok: true,
    kind: "torus",
    positions,
    normals,
    uvs,
    indices,
    bounds: computeAabbFromPositions(positions),
    vertexCount,
    indexCount,
  };
}

// ============================================================================
// SWB6-015: 3D Curves & Parallel-Transport (Bishop) Tube Frames
// ============================================================================

function validatePoint3(p, label) {
  if (!p || p.length < 3 || !Number.isFinite(p[0]) || !Number.isFinite(p[1]) || !Number.isFinite(p[2])) {
    throw new RangeError(`INVALID_CURVE_POINT: ${label} must have 3 finite coordinates`);
  }
  return new Float32Array([p[0], p[1], p[2]]);
}

function normalize3Safe(x, y, z, fallback = [1, 0, 0]) {
  const len = Math.hypot(x, y, z);
  if (len > 1e-10 && Number.isFinite(len)) {
    return new Float32Array([x / len, y / len, z / len]);
  }
  return new Float32Array(fallback);
}

function clamp01(t) {
  if (!Number.isFinite(t)) return 0;
  if (t < 0) return 0;
  if (t > 1) return 1;
  return t;
}

export class LineCurve3 {
  constructor(v1, v2) {
    this.v1 = validatePoint3(v1, "v1");
    this.v2 = validatePoint3(v2, "v2");
  }

  getPoint(t) {
    const u = clamp01(t);
    return new Float32Array([
      this.v1[0] + (this.v2[0] - this.v1[0]) * u,
      this.v1[1] + (this.v2[1] - this.v1[1]) * u,
      this.v1[2] + (this.v2[2] - this.v1[2]) * u,
    ]);
  }

  getTangent(_t) {
    return normalize3Safe(
      this.v2[0] - this.v1[0],
      this.v2[1] - this.v1[1],
      this.v2[2] - this.v1[2],
      [0, 0, 1],
    );
  }

  getPoints(divisions = 16) {
    const n = Math.max(1, Math.floor(divisions));
    const pts = new Array(n + 1);
    for (let i = 0; i <= n; i += 1) pts[i] = this.getPoint(i / n);
    return pts;
  }
}

export class CubicBezierCurve3 {
  constructor(v0, v1, v2, v3) {
    this.v0 = validatePoint3(v0, "v0");
    this.v1 = validatePoint3(v1, "v1");
    this.v2 = validatePoint3(v2, "v2");
    this.v3 = validatePoint3(v3, "v3");
  }

  getPoint(t) {
    const u = clamp01(t);
    const inv = 1.0 - u;
    const b0 = inv * inv * inv;
    const b1 = 3.0 * inv * inv * u;
    const b2 = 3.0 * inv * u * u;
    const b3 = u * u * u;
    return new Float32Array([
      b0 * this.v0[0] + b1 * this.v1[0] + b2 * this.v2[0] + b3 * this.v3[0],
      b0 * this.v0[1] + b1 * this.v1[1] + b2 * this.v2[1] + b3 * this.v3[1],
      b0 * this.v0[2] + b1 * this.v1[2] + b2 * this.v2[2] + b3 * this.v3[2],
    ]);
  }

  getTangent(t) {
    const u = clamp01(t);
    const inv = 1.0 - u;
    const d0 = 3.0 * inv * inv;
    const d1 = 6.0 * inv * u;
    const d2 = 3.0 * u * u;
    let dx =
      d0 * (this.v1[0] - this.v0[0]) +
      d1 * (this.v2[0] - this.v1[0]) +
      d2 * (this.v3[0] - this.v2[0]);
    let dy =
      d0 * (this.v1[1] - this.v0[1]) +
      d1 * (this.v2[1] - this.v1[1]) +
      d2 * (this.v3[1] - this.v2[1]);
    let dz =
      d0 * (this.v1[2] - this.v0[2]) +
      d1 * (this.v2[2] - this.v1[2]) +
      d2 * (this.v3[2] - this.v2[2]);

    if (Math.hypot(dx, dy, dz) < 1e-9) {
      // Handle coincident control points via finite-difference probe along the curve.
      const eps = 1e-3;
      const tA = Math.max(0, u - eps);
      const tB = Math.min(1, u + eps);
      const pA = this.getPoint(tA);
      const pB = this.getPoint(tB);
      dx = pB[0] - pA[0];
      dy = pB[1] - pA[1];
      dz = pB[2] - pA[2];
      if (Math.hypot(dx, dy, dz) < 1e-9) {
        dx = this.v3[0] - this.v0[0];
        dy = this.v3[1] - this.v0[1];
        dz = this.v3[2] - this.v0[2];
      }
    }
    return normalize3Safe(dx, dy, dz, [0, 0, 1]);
  }

  getPoints(divisions = 32) {
    const n = Math.max(1, Math.floor(divisions));
    const pts = new Array(n + 1);
    for (let i = 0; i <= n; i += 1) pts[i] = this.getPoint(i / n);
    return pts;
  }
}

export class CatmullRomCurve3 {
  constructor(points, options = {}) {
    if (!Array.isArray(points) || points.length < 2) {
      throw new RangeError("INVALID_CATMULL_ROM: require at least 2 control points");
    }
    this.points = points.map((p, idx) => validatePoint3(p, `points[${idx}]`));
    this.closed = Boolean(options.closed);
    this.curveType = options.curveType || "centripetal";
    this.tension = options.tension !== undefined ? Number(options.tension) : 0.5;
  }

  _evalCatmullComponent(p0, p1, p2, p3, u, alpha) {
    // Non-uniform Catmull-Rom polynomial with guarded chord lengths (zero-safe for coincident points).
    if (this.curveType === "catmullrom") {
      const t = this.tension;
      const c0 = p1;
      const c1 = t * (p2 - p0);
      const c2 = 3 * (p2 - p1) - t * (p3 - p1) - 2 * t * (p2 - p0);
      const c3 = -2 * (p2 - p1) + t * (p3 - p1) + t * (p2 - p0);
      return c0 + u * (c1 + u * (c2 + u * c3));
    }
    const d01 = Math.max(1e-6, Math.hypot(p1[0] - p0[0], p1[1] - p0[1], p1[2] - p0[2]));
    const d12 = Math.max(1e-6, Math.hypot(p2[0] - p1[0], p2[1] - p1[1], p2[2] - p1[2]));
    const d23 = Math.max(1e-6, Math.hypot(p3[0] - p2[0], p3[1] - p2[1], p3[2] - p2[2]));
    const dt0 = Math.pow(d01, alpha);
    const dt1 = Math.pow(d12, alpha);
    const dt2 = Math.pow(d23, alpha);

    const out = new Float32Array(3);
    for (let axis = 0; axis < 3; axis += 1) {
      const x0 = p0[axis];
      const x1 = p1[axis];
      const x2 = p2[axis];
      const x3 = p3[axis];
      let t1 = (x1 - x0) / dt0 - (x2 - x0) / (dt0 + dt1) + (x2 - x1) / dt1;
      let t2 = (x2 - x1) / dt1 - (x3 - x1) / (dt1 + dt2) + (x3 - x2) / dt2;
      t1 *= dt1;
      t2 *= dt1;
      const c0 = x1;
      const c1 = t1;
      const c2 = -3 * x1 + 3 * x2 - 2 * t1 - t2;
      const c3 = 2 * x1 - 2 * x2 + t1 + t2;
      out[axis] = c0 + u * (c1 + u * (c2 + u * c3));
    }
    return out;
  }

  getPoint(t) {
    const uGlobal = clamp01(t);
    const pts = this.points;
    const l = pts.length;
    const segCount = this.closed ? l : l - 1;
    const scaled = segCount * uGlobal;
    let segIdx = Math.floor(scaled);
    let weight = scaled - segIdx;

    if (this.closed) {
      segIdx = ((segIdx % l) + l) % l;
    } else if (segIdx >= l - 1) {
      segIdx = l - 2;
      weight = 1.0;
    }

    let p0;
    let p1;
    let p2;
    let p3;
    if (this.closed) {
      p0 = pts[(segIdx - 1 + l) % l];
      p1 = pts[segIdx];
      p2 = pts[(segIdx + 1) % l];
      p3 = pts[(segIdx + 2) % l];
    } else {
      p1 = pts[segIdx];
      p2 = pts[segIdx + 1];
      p0 = segIdx > 0 ? pts[segIdx - 1] : new Float32Array([2 * p1[0] - p2[0], 2 * p1[1] - p2[1], 2 * p1[2] - p2[2]]);
      p3 = segIdx + 2 < l ? pts[segIdx + 2] : new Float32Array([2 * p2[0] - p1[0], 2 * p2[1] - p1[1], 2 * p2[2] - p1[2]]);
    }

    if (this.curveType === "catmullrom") {
      return new Float32Array([
        this._evalCatmullComponent(p0[0], p1[0], p2[0], p3[0], weight, 0.5),
        this._evalCatmullComponent(p0[1], p1[1], p2[1], p3[1], weight, 0.5),
        this._evalCatmullComponent(p0[2], p1[2], p2[2], p3[2], weight, 0.5),
      ]);
    }
    const alpha = this.curveType === "chordal" ? 1.0 : 0.5;
    return this._evalCatmullComponent(p0, p1, p2, p3, weight, alpha);
  }

  getTangent(t) {
    const u = clamp01(t);
    const delta = 1e-4;
    const t0 = Math.max(0, u - delta);
    const t1 = Math.min(1, u + delta);
    const p0 = this.getPoint(t0);
    const p1 = this.getPoint(t1);
    let dx = p1[0] - p0[0];
    let dy = p1[1] - p0[1];
    let dz = p1[2] - p0[2];
    if (Math.hypot(dx, dy, dz) < 1e-9) {
      // Fallback across larger neighborhood if control points are locally coincident.
      const tA = Math.max(0, u - 0.05);
      const tB = Math.min(1, u + 0.05);
      const qA = this.getPoint(tA);
      const qB = this.getPoint(tB);
      dx = qB[0] - qA[0];
      dy = qB[1] - qA[1];
      dz = qB[2] - qA[2];
    }
    return normalize3Safe(dx, dy, dz, [0, 0, 1]);
  }

  getPoints(divisions = 32) {
    const n = Math.max(1, Math.floor(divisions));
    const pts = new Array(n + 1);
    for (let i = 0; i <= n; i += 1) pts[i] = this.getPoint(i / n);
    return pts;
  }
}

function cross3(a, b) {
  return new Float32Array([
    a[1] * b[2] - a[2] * b[1],
    a[2] * b[0] - a[0] * b[2],
    a[0] * b[1] - a[1] * b[0],
  ]);
}

function dot3(a, b) {
  return a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
}

function rotateAroundUnitAxis(v, axis, cosA, sinA) {
  // Rodrigues' rotation formula: v*cosA + (axis x v)*sinA + axis*(axis.v)*(1 - cosA).
  const kDotV = dot3(axis, v);
  const cx = axis[1] * v[2] - axis[2] * v[1];
  const cy = axis[2] * v[0] - axis[0] * v[2];
  const cz = axis[0] * v[1] - axis[1] * v[0];
  const oneMinusCos = 1.0 - cosA;
  return new Float32Array([
    v[0] * cosA + cx * sinA + axis[0] * kDotV * oneMinusCos,
    v[1] * cosA + cy * sinA + axis[1] * kDotV * oneMinusCos,
    v[2] * cosA + cz * sinA + axis[2] * kDotV * oneMinusCos,
  ]);
}

export function computeParallelTransportFrames(curve, segments = 32, closed = false) {
  const n = Math.max(1, Math.floor(segments));
  const points = new Array(n + 1);
  const rawTangents = new Array(n + 1);
  const tangents = new Array(n + 1);
  const normals = new Array(n + 1);
  const binormals = new Array(n + 1);

  for (let i = 0; i <= n; i += 1) {
    const u = i / n;
    points[i] = curve.getPoint(u);
    rawTangents[i] = curve.getTangent(u);
  }

  // Stabilize tangents using segment chords where curve tangent collapses on coincident points.
  let firstValidT = null;
  for (let i = 0; i <= n; i += 1) {
    let tx = rawTangents[i][0];
    let ty = rawTangents[i][1];
    let tz = rawTangents[i][2];
    if (Math.hypot(tx, ty, tz) < 1e-8) {
      const prev = points[Math.max(0, i - 1)];
      const next = points[Math.min(n, i + 1)];
      tx = next[0] - prev[0];
      ty = next[1] - prev[1];
      tz = next[2] - prev[2];
    }
    const len = Math.hypot(tx, ty, tz);
    if (len > 1e-8) {
      tangents[i] = new Float32Array([tx / len, ty / len, tz / len]);
      if (!firstValidT) firstValidT = tangents[i];
    } else {
      tangents[i] = null;
    }
  }
  const defaultT = firstValidT || new Float32Array([0, 0, 1]);
  for (let i = 0; i <= n; i += 1) {
    if (!tangents[i]) {
      tangents[i] = i > 0 ? new Float32Array(tangents[i - 1]) : new Float32Array(defaultT);
    }
  }

  // Initial normal orthogonal to T[0] chosen from least-aligned coordinate axis (Bishop frame).
  const t0 = tangents[0];
  const ax = Math.abs(t0[0]);
  const ay = Math.abs(t0[1]);
  const az = Math.abs(t0[2]);
  let refAxis;
  if (ax <= ay && ax <= az) refAxis = [1, 0, 0];
  else if (ay <= az) refAxis = [0, 1, 0];
  else refAxis = [0, 0, 1];

  const b0Raw = cross3(t0, refAxis);
  binormals[0] = normalize3Safe(b0Raw[0], b0Raw[1], b0Raw[2], [0, 1, 0]);
  const n0Raw = cross3(binormals[0], t0);
  normals[0] = normalize3Safe(n0Raw[0], n0Raw[1], n0Raw[2], [1, 0, 0]);
  // Ensure right-handed basis (T x N = B).
  const checkB0 = cross3(t0, normals[0]);
  binormals[0] = normalize3Safe(checkB0[0], checkB0[1], checkB0[2], [0, 1, 0]);

  // Parallel transport along curve (handles inflections and 180-deg hairpin reversals safely).
  for (let i = 1; i <= n; i += 1) {
    const tPrev = tangents[i - 1];
    const tCur = tangents[i];
    const nPrev = normals[i - 1];
    const axisRaw = cross3(tPrev, tCur);
    const sinA = Math.hypot(axisRaw[0], axisRaw[1], axisRaw[2]);
    const cosA = Math.max(-1, Math.min(1, dot3(tPrev, tCur)));

    let nNext;
    if (sinA > 1e-6) {
      const unitAxis = new Float32Array([axisRaw[0] / sinA, axisRaw[1] / sinA, axisRaw[2] / sinA]);
      nNext = rotateAroundUnitAxis(nPrev, unitAxis, cosA, sinA);
    } else if (cosA < 0) {
      // Near-180-degree hairpin reversal: rotate 180 degrees around nPrev (preserves nPrev, flips T -> -T)
      // then Gram-Schmidt project onto plane perpendicular to tCur.
      const proj = dot3(nPrev, tCur);
      nNext = new Float32Array([
        nPrev[0] - proj * tCur[0],
        nPrev[1] - proj * tCur[1],
        nPrev[2] - proj * tCur[2],
      ]);
      if (Math.hypot(nNext[0], nNext[1], nNext[2]) < 1e-6) {
        const bPrev = binormals[i - 1];
        const bProj = dot3(bPrev, tCur);
        nNext = new Float32Array([
          bPrev[0] - bProj * tCur[0],
          bPrev[1] - bProj * tCur[1],
          bPrev[2] - bProj * tCur[2],
        ]);
      }
    } else {
      nNext = new Float32Array(nPrev);
    }

    // Re-orthonormalize (Gram-Schmidt polish) to eliminate drift.
    const proj = dot3(nNext, tCur);
    const nx = nNext[0] - proj * tCur[0];
    const ny = nNext[1] - proj * tCur[1];
    const nz = nNext[2] - proj * tCur[2];
    normals[i] = normalize3Safe(nx, ny, nz, normals[i - 1]);
    const bRaw = cross3(tCur, normals[i]);
    binormals[i] = normalize3Safe(bRaw[0], bRaw[1], bRaw[2], binormals[i - 1]);
  }

  // Optional closed-loop twist reconciliation.
  if (closed && n >= 2) {
    const cosTheta = Math.max(-1, Math.min(1, dot3(normals[0], normals[n])));
    let theta = Math.acos(cosTheta);
    const twistAxis = cross3(normals[0], normals[n]);
    if (dot3(tangents[0], twistAxis) > 0) theta = -theta;
    const stepAngle = theta / n;
    for (let i = 1; i <= n; i += 1) {
      const ang = stepAngle * i;
      const rotN = rotateAroundUnitAxis(normals[i], tangents[i], Math.cos(ang), Math.sin(ang));
      const proj = dot3(rotN, tangents[i]);
      normals[i] = normalize3Safe(
        rotN[0] - proj * tangents[i][0],
        rotN[1] - proj * tangents[i][1],
        rotN[2] - proj * tangents[i][2],
        normals[i],
      );
      const bRaw = cross3(tangents[i], normals[i]);
      binormals[i] = normalize3Safe(bRaw[0], bRaw[1], bRaw[2], binormals[i]);
    }
  }

  return { points, tangents, normals, binormals };
}

export function createTubeGeometry(curve, opts = {}) {
  if (!curve || typeof curve.getPoint !== "function" || typeof curve.getTangent !== "function") {
    return { ok: false, code: "INVALID_CURVE", reason: "curve must expose getPoint(t) and getTangent(t)" };
  }
  const tubularSegments = opts.tubularSegments !== undefined ? opts.tubularSegments : 32;
  const radius = opts.radius !== undefined ? Number(opts.radius) : 0.1;
  const radialSegments = opts.radialSegments !== undefined ? opts.radialSegments : 8;
  const closed = Boolean(opts.closed ?? curve.closed);
  const maxVertices = opts.maxVertices ?? DEFAULT_MAX_PROCEDURAL_VERTICES;

  if (!Number.isFinite(radius) || radius <= 0) {
    return { ok: false, code: "INVALID_DIMENSIONS", reason: "tube radius must be finite and > 0" };
  }
  if (!Number.isInteger(tubularSegments) || tubularSegments < 1 || !Number.isInteger(radialSegments) || radialSegments < 3) {
    return { ok: false, code: "INVALID_SEGMENTS", reason: "tube requires tubularSegments >= 1 and radialSegments >= 3" };
  }
  const budget = checkedGridVertexCount(tubularSegments, radialSegments, maxVertices);
  if (!budget.ok) return budget;

  const frames = computeParallelTransportFrames(curve, tubularSegments, closed);
  const ringVerts = radialSegments + 1;
  const vertexCount = budget.vertexCount;
  const indexCount = tubularSegments * radialSegments * 6;

  const positions = new Float32Array(vertexCount * 3);
  const normals = new Float32Array(vertexCount * 3);
  const uvs = new Float32Array(vertexCount * 2);
  const indices = new Uint32Array(indexCount);

  let vCursor = 0;
  for (let i = 0; i <= tubularSegments; i += 1) {
    const P = frames.points[i];
    const N = frames.normals[i];
    const B = frames.binormals[i];
    const u = i / tubularSegments;

    for (let j = 0; j <= radialSegments; j += 1) {
      const vFrac = j / radialSegments;
      const angle = vFrac * Math.PI * 2;
      const cosA = Math.cos(angle);
      const sinA = Math.sin(angle);

      const nx = cosA * N[0] + sinA * B[0];
      const ny = cosA * N[1] + sinA * B[1];
      const nz = cosA * N[2] + sinA * B[2];
      const nUnit = normalize3Safe(nx, ny, nz, N);

      positions[vCursor * 3] = P[0] + radius * nUnit[0];
      positions[vCursor * 3 + 1] = P[1] + radius * nUnit[1];
      positions[vCursor * 3 + 2] = P[2] + radius * nUnit[2];
      normals[vCursor * 3] = nUnit[0];
      normals[vCursor * 3 + 1] = nUnit[1];
      normals[vCursor * 3 + 2] = nUnit[2];
      uvs[vCursor * 2] = u;
      uvs[vCursor * 2 + 1] = vFrac;
      vCursor += 1;
    }
  }

  // Outward CCW winding: since (dP/di) x (dP/dj) = T x (-sin*N + cos*B) = -normal,
  // wind triangles with (dP/dj) x (dP/di) = +normal: (a, c, b) and (b, c, d).
  let iCursor = 0;
  for (let i = 0; i < tubularSegments; i += 1) {
    for (let j = 0; j < radialSegments; j += 1) {
      const a = i * ringVerts + j;
      const b = (i + 1) * ringVerts + j;
      const c = i * ringVerts + j + 1;
      const d = (i + 1) * ringVerts + j + 1;
      indices[iCursor++] = a;
      indices[iCursor++] = c;
      indices[iCursor++] = b;
      indices[iCursor++] = b;
      indices[iCursor++] = c;
      indices[iCursor++] = d;
    }
  }

  return {
    ok: true,
    kind: "tube",
    positions,
    normals,
    uvs,
    indices,
    bounds: computeAabbFromPositions(positions),
    vertexCount,
    indexCount,
    frames,
  };
}

// ============================================================================
// SWB6-016: Device-Pixel-Aware Wide Lines with Near-Plane Clipping
// ============================================================================

function normalizeSegmentsInput(segments, isPolyline = false) {
  const out = [];
  if (!segments) return out;
  if (ArrayBuffer.isView(segments)) {
    if (isPolyline) {
      for (let i = 0; i + 5 < segments.length; i += 3) {
        out.push([
          [segments[i], segments[i + 1], segments[i + 2]],
          [segments[i + 3], segments[i + 4], segments[i + 5]],
        ]);
      }
    } else {
      for (let i = 0; i + 5 < segments.length; i += 6) {
        out.push([
          [segments[i], segments[i + 1], segments[i + 2]],
          [segments[i + 3], segments[i + 4], segments[i + 5]],
        ]);
      }
    }
    return out;
  }
  if (Array.isArray(segments) && segments.length > 0) {
    const first = segments[0];
    const isPointLike = (v) => (Array.isArray(v) || ArrayBuffer.isView(v)) && v.length >= 3 && typeof v[0] === "number";
    if (isPolyline || isPointLike(first)) {
      for (let i = 0; i + 1 < segments.length; i += 1) {
        out.push([segments[i], segments[i + 1]]);
      }
      return out;
    }
    for (let i = 0; i < segments.length; i += 1) {
      const seg = segments[i];
      if (Array.isArray(seg) && seg.length === 2 && isPointLike(seg[0]) && isPointLike(seg[1])) {
        out.push([seg[0], seg[1]]);
      } else if (seg && seg.start && seg.end) {
        out.push([seg.start, seg.end]);
      }
    }
  }
  return out;
}

function mulMat4Vec4(m, x, y, z, w) {
  return [
    m[0] * x + m[4] * y + m[8] * z + m[12] * w,
    m[1] * x + m[5] * y + m[9] * z + m[13] * w,
    m[2] * x + m[6] * y + m[10] * z + m[14] * w,
    m[3] * x + m[7] * y + m[11] * z + m[15] * w,
  ];
}

export function buildWideLineQuadData(segments, opts = {}) {
  const lineWidth = opts.lineWidth !== undefined ? Number(opts.lineWidth) : 2.0;
  const viewportWidth = opts.viewportWidth !== undefined ? Number(opts.viewportWidth) : 1280;
  const viewportHeight = opts.viewportHeight !== undefined ? Number(opts.viewportHeight) : 720;
  const devicePixelRatio = opts.devicePixelRatio !== undefined ? Number(opts.devicePixelRatio) : 1.0;
  const near = opts.near !== undefined ? Number(opts.near) : 0.1;
  const backend = String(opts.backend || "webgl2").toLowerCase() === "webgpu" ? "webgpu" : "webgl2";
  const clipNearPlane = opts.clipNearPlane !== undefined ? Boolean(opts.clipNearPlane) : true;

  if (!Number.isFinite(lineWidth) || lineWidth <= 0) {
    return { ok: false, code: "INVALID_LINE_WIDTH", reason: "lineWidth must be finite and > 0" };
  }
  if (!Number.isFinite(viewportWidth) || viewportWidth <= 0 || !Number.isFinite(viewportHeight) || viewportHeight <= 0) {
    return { ok: false, code: "INVALID_VIEWPORT", reason: "viewportWidth and viewportHeight must be > 0" };
  }
  if (!Number.isFinite(devicePixelRatio) || devicePixelRatio <= 0) {
    return { ok: false, code: "INVALID_DPR", reason: "devicePixelRatio must be finite and > 0" };
  }
  if (!Number.isFinite(near) || near <= 0) {
    return { ok: false, code: "INVALID_NEAR_PLANE", reason: "near plane distance must be finite and > 0" };
  }

  const viewMatrix = opts.viewMatrix || mat4Identity();
  const projMatrix = opts.projMatrix || mat4Identity();
  const segList = normalizeSegmentsInput(segments, Boolean(opts.isPolyline));

  const backingWidth = viewportWidth * devicePixelRatio;
  const backingHeight = viewportHeight * devicePixelRatio;
  const targetDeviceWidthPx = lineWidth * devicePixelRatio;
  const halfWidthPx = targetDeviceWidthPx * 0.5;

  const isPerspective = Math.abs(projMatrix[11] + 1.0) < 1e-4;
  const screenQuads = [];
  const clipVerts = [];
  const ndcVerts = [];
  const indices = [];
  let clippedCount = 0;
  let culledCount = 0;

  for (let i = 0; i < segList.length; i += 1) {
    const aW = segList[i][0];
    const bW = segList[i][1];
    if (
      !Number.isFinite(aW[0]) || !Number.isFinite(aW[1]) || !Number.isFinite(aW[2]) ||
      !Number.isFinite(bW[0]) || !Number.isFinite(bW[1]) || !Number.isFinite(bW[2])
    ) {
      continue;
    }

    let aV = mulMat4Vec4(viewMatrix, aW[0], aW[1], aW[2], 1.0);
    let bV = mulMat4Vec4(viewMatrix, bW[0], bW[1], bW[2], 1.0);
    let wasClipped = false;

    // Exact view-space near-plane clipping (right-handed view space: visible points satisfy z <= -near).
    if (clipNearPlane && isPerspective) {
      const nearZ = -near;
      const aBehind = aV[2] > nearZ;
      const bBehind = bV[2] > nearZ;
      if (aBehind && bBehind) {
        culledCount += 1;
        continue;
      }
      if (aBehind && !bBehind) {
        const t = (nearZ - aV[2]) / (bV[2] - aV[2]);
        aV = [
          aV[0] + (bV[0] - aV[0]) * t,
          aV[1] + (bV[1] - aV[1]) * t,
          nearZ,
          1.0,
        ];
        wasClipped = true;
      } else if (!aBehind && bBehind) {
        const t = (nearZ - aV[2]) / (bV[2] - aV[2]);
        bV = [
          aV[0] + (bV[0] - aV[0]) * t,
          aV[1] + (bV[1] - aV[1]) * t,
          nearZ,
          1.0,
        ];
        wasClipped = true;
      }
    }

    let c0 = mulMat4Vec4(projMatrix, aV[0], aV[1], aV[2], 1.0);
    let c1 = mulMat4Vec4(projMatrix, bV[0], bV[1], bV[2], 1.0);

    // Homogeneous clip-space near-plane guard (z >= -w for WebGL2, z >= 0 for WebGPU).
    if (clipNearPlane) {
      const d0 = backend === "webgpu" ? c0[2] : c0[2] + c0[3];
      const d1 = backend === "webgpu" ? c1[2] : c1[2] + c1[3];
      if (d0 < -1e-6 && d1 < -1e-6) {
        culledCount += 1;
        continue;
      }
      if (d0 < -1e-6 && d1 >= -1e-6) {
        const t = d0 / (d0 - d1);
        c0 = [
          c0[0] + (c1[0] - c0[0]) * t,
          c0[1] + (c1[1] - c0[1]) * t,
          c0[2] + (c1[2] - c0[2]) * t,
          c0[3] + (c1[3] - c0[3]) * t,
        ];
        wasClipped = true;
      } else if (d1 < -1e-6 && d0 >= -1e-6) {
        const t = d0 / (d0 - d1);
        c1 = [
          c0[0] + (c1[0] - c0[0]) * t,
          c0[1] + (c1[1] - c0[1]) * t,
          c0[2] + (c1[2] - c0[2]) * t,
          c0[3] + (c1[3] - c0[3]) * t,
        ];
        wasClipped = true;
      }
    }

    if (wasClipped) clippedCount += 1;

    const invW0 = Math.abs(c0[3]) > 1e-8 ? 1.0 / c0[3] : 1.0;
    const invW1 = Math.abs(c1[3]) > 1e-8 ? 1.0 / c1[3] : 1.0;
    const n0x = c0[0] * invW0;
    const n0y = c0[1] * invW0;
    const n0z = c0[2] * invW0;
    const n1x = c1[0] * invW1;
    const n1y = c1[1] * invW1;
    const n1z = c1[2] * invW1;

    const s0x = (n0x * 0.5 + 0.5) * backingWidth;
    const s0y = (0.5 - n0y * 0.5) * backingHeight;
    const s1x = (n1x * 0.5 + 0.5) * backingWidth;
    const s1y = (0.5 - n1y * 0.5) * backingHeight;

    const dx = s1x - s0x;
    const dy = s1y - s0y;
    const segLenPx = Math.hypot(dx, dy);
    const nx = segLenPx > 1e-6 ? -dy / segLenPx : 0;
    const ny = segLenPx > 1e-6 ? dx / segLenPx : 1;

    const ox = nx * halfWidthPx;
    const oy = ny * halfWidthPx;

    const q0 = [s0x - ox, s0y - oy];
    const q1 = [s0x + ox, s0y + oy];
    const q2 = [s1x + ox, s1y + oy];
    const q3 = [s1x - ox, s1y - oy];

    const ndcOffX = (2.0 * ox) / backingWidth;
    const ndcOffY = (-2.0 * oy) / backingHeight;

    const vBase = screenQuads.length * 4;
    // Emit 4 clip-space vertices preserving perspective w so screen width stays exact after division.
    clipVerts.push(
      c0[0] - ndcOffX * c0[3], c0[1] - ndcOffY * c0[3], c0[2], c0[3],
      c0[0] + ndcOffX * c0[3], c0[1] + ndcOffY * c0[3], c0[2], c0[3],
      c1[0] + ndcOffX * c1[3], c1[1] + ndcOffY * c1[3], c1[2], c1[3],
      c1[0] - ndcOffX * c1[3], c1[1] - ndcOffY * c1[3], c1[2], c1[3],
    );
    ndcVerts.push(
      n0x - ndcOffX, n0y - ndcOffY, n0z,
      n0x + ndcOffX, n0y + ndcOffY, n0z,
      n1x + ndcOffX, n1y + ndcOffY, n1z,
      n1x - ndcOffX, n1y - ndcOffY, n1z,
    );
    indices.push(vBase, vBase + 1, vBase + 2, vBase, vBase + 2, vBase + 3);

    const measuredDeviceWidthPx = Math.hypot(q1[0] - q0[0], q1[1] - q0[1]);
    screenQuads.push({
      segmentIndex: i,
      p0: q0,
      p1: q1,
      p2: q2,
      p3: q3,
      clipped: wasClipped,
      w0: c0[3],
      w1: c1[3],
      viewZ0: aV[2],
      viewZ1: bV[2],
      measuredDeviceWidthPx,
      measuredCssWidthPx: measuredDeviceWidthPx / devicePixelRatio,
    });
  }

  return {
    ok: true,
    backend,
    lineWidth,
    devicePixelRatio,
    backingWidth,
    backingHeight,
    targetDeviceWidthPx,
    segmentCount: screenQuads.length,
    clippedCount,
    culledCount,
    clipPositions: new Float32Array(clipVerts),
    ndcPositions: new Float32Array(ndcVerts),
    indices: new Uint32Array(indices),
    screenQuads,
  };
}

export class Line2Geometry {
  constructor(options = {}) {
    this._segments = [];
    this._isPolyline = Boolean(options.isPolyline);
    this._colors = null;
    if (options.points) {
      this.setPolyline(options.points);
    } else if (options.segments) {
      this.setSegments(options.segments);
    }
    if (options.colors) {
      this.setColors(options.colors);
    }
  }

  setPolyline(points) {
    this._isPolyline = true;
    this._segments = normalizeSegmentsInput(points, true);
    return this;
  }

  setSegments(segments) {
    this._isPolyline = false;
    this._segments = normalizeSegmentsInput(segments, false);
    return this;
  }

  setColors(colors) {
    this._colors = colors instanceof Float32Array ? new Float32Array(colors) : new Float32Array(colors);
    return this;
  }

  get segmentCount() {
    return this._segments.length;
  }

  getInstanceBuffers() {
    const count = this._segments.length;
    const instanceStart = new Float32Array(count * 3);
    const instanceEnd = new Float32Array(count * 3);
    for (let i = 0; i < count; i += 1) {
      const [a, b] = this._segments[i];
      instanceStart[i * 3] = a[0];
      instanceStart[i * 3 + 1] = a[1];
      instanceStart[i * 3 + 2] = a[2];
      instanceEnd[i * 3] = b[0];
      instanceEnd[i * 3 + 1] = b[1];
      instanceEnd[i * 3 + 2] = b[2];
    }
    const combined = new Float32Array(count * 6);
    combined.set(instanceStart, 0);
    combined.set(instanceEnd, count * 3);
    return {
      segmentCount: count,
      instanceStart,
      instanceEnd,
      colors: this._colors,
      bounds: computeAabbFromPositions(combined),
    };
  }

  buildQuadData(opts = {}) {
    return buildWideLineQuadData(this._segments, { ...opts, isPolyline: false });
  }
}

// ============================================================================
// SWB6-017: Crease-Angle Edge Geometry Extraction
// ============================================================================

function quantizeVertexKey(x, y, z, scale = 1e4) {
  const qx = Math.round(x * scale) | 0;
  const qy = Math.round(y * scale) | 0;
  const qz = Math.round(z * scale) | 0;
  return `${qx},${qy},${qz}`;
}

export function createEdgesGeometry(mesh, creaseAngleDeg = 1) {
  if (!mesh || !mesh.positions || !mesh.indices) {
    return { ok: false, code: "INVALID_MESH", reason: "mesh must provide positions and indices" };
  }
  const thresholdDeg = Number(creaseAngleDeg);
  if (!Number.isFinite(thresholdDeg) || thresholdDeg < 0 || thresholdDeg > 180) {
    return { ok: false, code: "INVALID_CREASE_ANGLE", reason: "creaseAngleDeg must be finite in [0, 180]" };
  }

  const positions = mesh.positions;
  const indices = mesh.indices;
  const vertexCount = Math.floor(positions.length / 3);
  if (vertexCount < 3 || indices.length < 3 || indices.length % 3 !== 0) {
    return { ok: false, code: "INVALID_MESH_TOPOLOGY", reason: "mesh must contain at least one triangle" };
  }

  const thresholdDot = Math.cos((thresholdDeg * Math.PI) / 180.0);
  const edgeMap = new Map();

  for (let t = 0; t < indices.length; t += 3) {
    const i0 = indices[t];
    const i1 = indices[t + 1];
    const i2 = indices[t + 2];
    if (
      !Number.isInteger(i0) || i0 < 0 || i0 >= vertexCount ||
      !Number.isInteger(i1) || i1 < 0 || i1 >= vertexCount ||
      !Number.isInteger(i2) || i2 < 0 || i2 >= vertexCount
    ) {
      return { ok: false, code: "INDEX_OUT_OF_RANGE", reason: `triangle index out of range at ${t}` };
    }

    const v0 = [positions[i0 * 3], positions[i0 * 3 + 1], positions[i0 * 3 + 2]];
    const v1 = [positions[i1 * 3], positions[i1 * 3 + 1], positions[i1 * 3 + 2]];
    const v2 = [positions[i2 * 3], positions[i2 * 3 + 1], positions[i2 * 3 + 2]];

    const e1x = v1[0] - v0[0];
    const e1y = v1[1] - v0[1];
    const e1z = v1[2] - v0[2];
    const e2x = v2[0] - v0[0];
    const e2y = v2[1] - v0[1];
    const e2z = v2[2] - v0[2];

    let nx = e1y * e2z - e1z * e2y;
    let ny = e1z * e2x - e1x * e2z;
    let nz = e1x * e2y - e1y * e2x;
    const areaLen = Math.hypot(nx, ny, nz);
    if (areaLen < 1e-12) continue;
    nx /= areaLen;
    ny /= areaLen;
    nz /= areaLen;
    const faceNormal = [nx, ny, nz];

    const triVerts = [v0, v1, v2];
    const triKeys = [
      quantizeVertexKey(v0[0], v0[1], v0[2]),
      quantizeVertexKey(v1[0], v1[1], v1[2]),
      quantizeVertexKey(v2[0], v2[1], v2[2]),
    ];

    for (let e = 0; e < 3; e += 1) {
      const a = e;
      const b = (e + 1) % 3;
      const kA = triKeys[a];
      const kB = triKeys[b];
      if (kA === kB) continue;
      const key = kA < kB ? `${kA}|${kB}` : `${kB}|${kA}`;
      let record = edgeMap.get(key);
      if (!record) {
        record = {
          a: kA < kB ? triVerts[a] : triVerts[b],
          b: kA < kB ? triVerts[b] : triVerts[a],
          normals: [faceNormal],
        };
        edgeMap.set(key, record);
      } else {
        record.normals.push(faceNormal);
      }
    }
  }

  const outPositions = [];
  const segments = [];
  let boundaryEdgeCount = 0;
  let creaseEdgeCount = 0;
  let omittedSmoothEdgeCount = 0;

  for (const edge of edgeMap.values()) {
    const count = edge.normals.length;
    let emit = false;
    let kind = "smooth";

    if (count === 1) {
      emit = true;
      kind = "boundary";
      boundaryEdgeCount += 1;
    } else if (count === 2) {
      const nA = edge.normals[0];
      const nB = edge.normals[1];
      const dot = Math.max(-1, Math.min(1, nA[0] * nB[0] + nA[1] * nB[1] + nA[2] * nB[2]));
      if (dot < thresholdDot - 1e-6) {
        emit = true;
        kind = "crease";
        creaseEdgeCount += 1;
      } else {
        omittedSmoothEdgeCount += 1;
      }
    } else {
      // Non-manifold edge (3+ incident faces): emit if any adjacent pair exceeds threshold.
      let sharp = false;
      for (let i = 0; i < count && !sharp; i += 1) {
        for (let j = i + 1; j < count; j += 1) {
          const nA = edge.normals[i];
          const nB = edge.normals[j];
          const dot = Math.max(-1, Math.min(1, nA[0] * nB[0] + nA[1] * nB[1] + nA[2] * nB[2]));
          if (dot < thresholdDot - 1e-6) {
            sharp = true;
            break;
          }
        }
      }
      if (sharp) {
        emit = true;
        kind = "crease";
        creaseEdgeCount += 1;
      } else {
        omittedSmoothEdgeCount += 1;
      }
    }

    if (emit) {
      outPositions.push(
        edge.a[0], edge.a[1], edge.a[2],
        edge.b[0], edge.b[1], edge.b[2],
      );
      segments.push({
        start: new Float32Array(edge.a),
        end: new Float32Array(edge.b),
        kind,
      });
    }
  }

  const posArray = new Float32Array(outPositions);
  return {
    ok: true,
    positions: posArray,
    segments,
    edgeCount: segments.length,
    boundaryEdgeCount,
    creaseEdgeCount,
    omittedSmoothEdgeCount,
    creaseAngleDeg: thresholdDeg,
    bounds: computeAabbFromPositions(posArray),
  };
}
