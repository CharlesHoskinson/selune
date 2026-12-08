// Authoritative typed-options ESM facade over the compiled MoonBit `v6_bridge`
// foreign library (`./generated/v6_bridge.mjs`).
//
// Every exported bridge entry point accepts ONE typed options record and
// refuses missing or ill-typed required fields with a structured
// `{ ok: false, code: "INVALID_OPTIONS_RECORD", missing }` result before any
// GPU call can occur.

import {
  v6_emit_production_shader_json,
  v6_emit_postfx_bundle_json,
  v6_verify_shader_digest,
  v6_validate_and_lower_node_ir_json,
  v6_validate_multistage_units_json,
  v6_pack_lights_5152_json,
  v6_canonical_point_falloff,
  v6_plan_shadow_budget_json,
  v6_admit_glb_bytes_json,
  v6_admit_gltf_text_json,
  v6_decode_rgbe_hdr_json,
  v6_validate_post_graph_json,
  v6_admit_frame_envelope_json,
  v6_apply_scene_edit_batch_json,
  v6_cull_and_sort_json,
  v6_classify_adapter_json,
  v6_light_abi_constants_json,
} from "./generated/v6_bridge.mjs";

export const MOONBIT_BRIDGE_VERSION = "jenevelle-v6-moonbit-bridge/1.0.0";

function isPlainObject(v) {
  return v !== null && typeof v === "object" && !Array.isArray(v);
}

function isFiniteNumber(v) {
  return typeof v === "number" && Number.isFinite(v);
}

function isInteger(v) {
  return typeof v === "number" && Number.isInteger(v);
}

function toUint8Array(v) {
  if (v instanceof Uint8Array) {
    return v;
  }
  if (v instanceof ArrayBuffer) {
    return new Uint8Array(v);
  }
  if (ArrayBuffer.isView(v)) {
    return new Uint8Array(v.buffer, v.byteOffset, v.byteLength);
  }
  return null;
}

function invalidOptions(missing, invalid = []) {
  const out = {
    ok: false,
    code: "INVALID_OPTIONS_RECORD",
    missing,
    gpuCallsPermitted: 0,
  };
  if (invalid.length > 0) {
    out.invalid = invalid;
  }
  return out;
}

function validateRecord(opts, requiredSpecs, optionalSpecs = []) {
  if (!isPlainObject(opts)) {
    return invalidOptions(requiredSpecs.map(([k]) => k), [
      "options must be a plain object",
    ]);
  }
  const missing = [];
  const invalid = [];
  for (const [key, check, typeDesc] of requiredSpecs) {
    const val = opts[key];
    if (val === undefined || val === null) {
      missing.push(key);
    } else if (!check(val)) {
      invalid.push(`${key} must be ${typeDesc}`);
    }
  }
  for (const [key, check, typeDesc] of optionalSpecs) {
    const val = opts[key];
    if (val !== undefined && val !== null && !check(val)) {
      invalid.push(`${key} must be ${typeDesc}`);
    }
  }
  if (missing.length > 0 || invalid.length > 0) {
    return invalidOptions(missing, invalid);
  }
  return null;
}

function parseBridgeJson(raw) {
  try {
    return JSON.parse(raw);
  } catch (err) {
    return {
      ok: false,
      code: "BRIDGE_JSON_DECODE_ERROR",
      error: String(err),
      gpuCallsPermitted: 0,
    };
  }
}

const B64_LOOKUP = (() => {
  const table = new Int16Array(128).fill(-1);
  const chars =
    "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
  for (let i = 0; i < chars.length; i += 1) {
    table[chars.charCodeAt(i)] = i;
  }
  return table;
})();

function decodeBase64ToUint8Array(b64) {
  const cleanLen = b64.length;
  if (cleanLen === 0) {
    return new Uint8Array(0);
  }
  let pad = 0;
  if (b64.charCodeAt(cleanLen - 1) === 61) pad += 1;
  if (cleanLen >= 2 && b64.charCodeAt(cleanLen - 2) === 61) pad += 1;
  const out = new Uint8Array(((cleanLen * 3) >> 2) - pad);
  let outIdx = 0;
  for (let i = 0; i < cleanLen; i += 4) {
    const c0 = B64_LOOKUP[b64.charCodeAt(i)];
    const c1 = B64_LOOKUP[b64.charCodeAt(i + 1)];
    const c2 = i + 2 < cleanLen && b64.charCodeAt(i + 2) !== 61
      ? B64_LOOKUP[b64.charCodeAt(i + 2)]
      : 0;
    const c3 = i + 3 < cleanLen && b64.charCodeAt(i + 3) !== 61
      ? B64_LOOKUP[b64.charCodeAt(i + 3)]
      : 0;
    const triple = (c0 << 18) | (c1 << 12) | (c2 << 6) | c3;
    if (outIdx < out.length) out[outIdx++] = (triple >> 16) & 0xff;
    if (outIdx < out.length) out[outIdx++] = (triple >> 8) & 0xff;
    if (outIdx < out.length) out[outIdx++] = triple & 0xff;
  }
  return out;
}

/**
 * 1. Emit a production shader pair (GLSL ES 3.00 + WGSL) and pinned SHA-256 digests.
 * @param {{
 *   variantId: number,
 *   passKind: number,
 *   flags?: number,
 *   alphaMode?: number,
 *   doubleSided?: boolean,
 *   skinned?: boolean,
 *   morphed?: boolean,
 *   instanced?: boolean,
 *   enableClipPlane?: boolean,
 *   packAoInMrR?: boolean,
 *   packSheenRoughInA?: boolean,
 *   packSpecularFactorInA?: boolean
 * }} opts
 */
export function emitProductionShader(opts) {
  const err = validateRecord(
    opts,
    [
      ["variantId", isInteger, "an integer"],
      ["passKind", isInteger, "an integer"],
    ],
    [
      ["flags", isInteger, "an integer"],
      ["alphaMode", isInteger, "an integer"],
      ["doubleSided", (v) => typeof v === "boolean", "a boolean"],
      ["skinned", (v) => typeof v === "boolean", "a boolean"],
      ["morphed", (v) => typeof v === "boolean", "a boolean"],
      ["instanced", (v) => typeof v === "boolean", "a boolean"],
      ["enableClipPlane", (v) => typeof v === "boolean", "a boolean"],
      ["packAoInMrR", (v) => typeof v === "boolean", "a boolean"],
      ["packSheenRoughInA", (v) => typeof v === "boolean", "a boolean"],
      ["packSpecularFactorInA", (v) => typeof v === "boolean", "a boolean"],
    ],
  );
  if (err) return err;
  let flags = opts.flags ?? 0;
  if (opts.alphaMode !== undefined) {
    flags = (flags & ~3) | (opts.alphaMode & 3);
  }
  if (opts.doubleSided) flags |= 4;
  if (opts.skinned) flags |= 8;
  if (opts.morphed) flags |= 16;
  if (opts.instanced) flags |= 32;
  if (opts.enableClipPlane) flags |= 64;
  if (opts.packAoInMrR) flags |= 128;
  if (opts.packSheenRoughInA) flags |= 256;
  if (opts.packSpecularFactorInA) flags |= 512;
  return parseBridgeJson(
    v6_emit_production_shader_json(opts.variantId, opts.passKind, flags),
  );
}

/**
 * 2. Emit the full PostFX shader bundle (GTAO, selective bloom, SMAA, TRAA,
 * SSR, DOF, outline, 3D LUT, AgX/ACES/Neutral, FXAA 3.11).
 * @param {{ hdrEnabled: boolean, formatCode: number }} opts
 */
export function emitPostfxBundle(opts) {
  const err = validateRecord(opts, [
    ["hdrEnabled", (v) => typeof v === "boolean", "a boolean"],
    ["formatCode", isInteger, "an integer"],
  ]);
  if (err) return err;
  return parseBridgeJson(
    v6_emit_postfx_bundle_json(opts.hdrEnabled, opts.formatCode),
  );
}

/**
 * 3. Verify a shader source string against its expected SHA-256 hex digest.
 * @param {{ source: string, expectedSha256: string }} opts
 */
export function verifyShaderDigest(opts) {
  const err = validateRecord(opts, [
    ["source", (v) => typeof v === "string", "a string"],
    ["expectedSha256", (v) => typeof v === "string", "a string"],
  ]);
  if (err) return err;
  const valid = Boolean(
    v6_verify_shader_digest(opts.source, opts.expectedSha256),
  );
  return {
    ok: true,
    valid,
    expectedSha256: opts.expectedSha256,
  };
}

/**
 * 4. Validate, lower to GLSL+WGSL, and CPU-evaluate a shader node graph.
 * Accepts `{ graph: { name, nodes, hooks, ... }, cpuInputs?, backend?, options? }`
 * or `{ name?, nodes, hooks?, functions?, cpuInputs?, backend?, options? }`.
 * @param {{
 *   graph?: object,
 *   name?: string,
 *   nodes?: Array<object>,
 *   hooks?: Array<object>,
 *   functions?: Array<object>,
 *   baseFragmentTextureUnits?: number,
 *   fragmentUnitLimit?: number,
 *   cpuInputs?: object,
 *   backend?: string,
 *   options?: object
 * }} opts
 */
export function validateAndLowerNodeIR(opts) {
  if (!isPlainObject(opts)) {
    return invalidOptions(["graph"], ["options must be a plain object"]);
  }
  const hasNestedGraph = opts.graph !== undefined && opts.graph !== null;
  if (!hasNestedGraph && (opts.nodes === undefined || opts.nodes === null)) {
    return invalidOptions(["graph"]);
  }
  if (hasNestedGraph && !isPlainObject(opts.graph)) {
    return invalidOptions([], ["graph must be a plain object"]);
  }
  const payload = hasNestedGraph
    ? {
        ...opts.graph,
        ...(opts.cpuInputs !== undefined ? { cpuInputs: opts.cpuInputs } : {}),
        ...(opts.backend !== undefined ? { backend: opts.backend } : {}),
        ...(opts.options !== undefined ? { options: opts.options } : {}),
        ...(opts.fragmentUnitLimit !== undefined
          ? { fragmentUnitLimit: opts.fragmentUnitLimit }
          : {}),
      }
    : opts;
  if (!Array.isArray(payload.nodes)) {
    return invalidOptions(
      payload.nodes === undefined ? ["nodes"] : [],
      payload.nodes !== undefined ? ["nodes must be an array"] : [],
    );
  }
  return parseBridgeJson(
    v6_validate_and_lower_node_ir_json(JSON.stringify(payload)),
  );
}

/**
 * 5. Validate multi-stage fragment+vertex texture unit budgets and unit-15
 * mutual exclusion between SSAO and opaque transmission snapshot.
 * @param {{
 *   fragUnits: number,
 *   vertUnits: number,
 *   maxFrag: number,
 *   maxVert: number,
 *   maxCombined: number,
 *   hasAo: boolean,
 *   hasTransmissionCopy: boolean
 * }} opts
 */
export function validateMultiStageUnits(opts) {
  const err = validateRecord(opts, [
    ["fragUnits", isInteger, "an integer"],
    ["vertUnits", isInteger, "an integer"],
    ["maxFrag", isInteger, "an integer"],
    ["maxVert", isInteger, "an integer"],
    ["maxCombined", isInteger, "an integer"],
    ["hasAo", (v) => typeof v === "boolean", "a boolean"],
    ["hasTransmissionCopy", (v) => typeof v === "boolean", "a boolean"],
  ]);
  if (err) return err;
  return parseBridgeJson(
    v6_validate_multistage_units_json(
      opts.fragUnits,
      opts.vertUnits,
      opts.maxFrag,
      opts.maxVert,
      opts.maxCombined,
      opts.hasAo,
      opts.hasTransmissionCopy,
    ),
  );
}

/**
 * 6. Admit frame lights, select top-64 by importance, pack the exact 5,152-byte
 * light UBO, and verify record sentinels.
 * @param {{
 *   lights: Array<object>,
 *   backend?: string,
 *   activeGeneration?: number,
 *   ownerGeneration?: number
 * }} opts
 */
export function packLights5152(opts) {
  const err = validateRecord(
    opts,
    [["lights", Array.isArray, "an array"]],
    [
      ["backend", (v) => typeof v === "string", "a string"],
      ["activeGeneration", isInteger, "an integer"],
      ["ownerGeneration", isInteger, "an integer"],
    ],
  );
  if (err) return err;
  const res = parseBridgeJson(v6_pack_lights_5152_json(JSON.stringify(opts)));
  if (res && res.ok && typeof res.bufferBase64 === "string") {
    res.bufferBytes = decodeBase64ToUint8Array(res.bufferBase64);
  }
  return res;
}

/**
 * 7. Compute canonical point-light distance attenuation.
 * @param {{ distance: number, range: number }} opts
 */
export function canonicalPointFalloff(opts) {
  const err = validateRecord(opts, [
    ["distance", (v) => typeof v === "number", "a number"],
    ["range", (v) => typeof v === "number", "a number"],
  ]);
  if (err) return err;
  const attenuation = v6_canonical_point_falloff(opts.distance, opts.range);
  if (!Number.isFinite(attenuation)) {
    return {
      ok: false,
      code: "INVALID_POINT_FALLOFF_INPUT",
      error: "distance and range must be finite and non-negative",
      distance: opts.distance,
      range: opts.range,
    };
  }
  return {
    ok: true,
    attenuation,
    distance: opts.distance,
    range: opts.range,
  };
}

/**
 * 8. Plan the v6 shadow layer budget, verify layer allocations are disjoint,
 * and fit CSM cascades.
 * @param {{
 *   lights: Array<object>,
 *   backend: string,
 *   maxShadowLayers?: number,
 *   maxShadowMapResolution?: number,
 *   maxShadowBytes?: number,
 *   csm?: object,
 *   camera?: object,
 *   casters?: Array<object>,
 *   sceneBounds?: object,
 *   poseSampleNum?: number,
 *   poseSampleDen?: number,
 *   lightDirection?: Array<number> | object,
 *   activeGeneration?: number,
 *   ownerGeneration?: number
 * }} opts
 */
export function planShadowBudget(opts) {
  const err = validateRecord(
    opts,
    [
      ["lights", Array.isArray, "an array"],
      ["backend", (v) => typeof v === "string", "a string"],
    ],
    [
      ["maxShadowLayers", isInteger, "an integer"],
      ["maxShadowMapResolution", isInteger, "an integer"],
      ["maxShadowBytes", isInteger, "an integer"],
      ["csm", isPlainObject, "a plain object"],
      ["camera", isPlainObject, "a plain object"],
      ["casters", Array.isArray, "an array"],
      ["sceneBounds", isPlainObject, "a plain object"],
      ["poseSampleNum", isInteger, "an integer"],
      ["poseSampleDen", isInteger, "an integer"],
      ["activeGeneration", isInteger, "an integer"],
      ["ownerGeneration", isInteger, "an integer"],
    ],
  );
  if (err) return err;
  return parseBridgeJson(v6_plan_shadow_budget_json(JSON.stringify(opts)));
}

/**
 * 9. Admit and normalize a binary `.glb` payload.
 * @param {{ glbBytes: Uint8Array | ArrayBuffer }} opts
 */
export function admitGlbAsset(opts) {
  const err = validateRecord(opts, [
    ["glbBytes", (v) => toUint8Array(v) !== null, "a Uint8Array or ArrayBuffer"],
  ]);
  if (err) return err;
  return parseBridgeJson(v6_admit_glb_bytes_json(toUint8Array(opts.glbBytes)));
}

/**
 * 10. Admit and normalize a text `.gltf` + `.bin` payload with matching
 * `canonicalDigest`.
 * @param {{ gltfJson: string, binBytes?: Uint8Array | ArrayBuffer }} opts
 */
export function admitGltfAsset(opts) {
  const err = validateRecord(
    opts,
    [["gltfJson", (v) => typeof v === "string", "a string"]],
    [["binBytes", (v) => toUint8Array(v) !== null, "a Uint8Array or ArrayBuffer"]],
  );
  if (err) return err;
  const bin = opts.binBytes ? toUint8Array(opts.binBytes) : new Uint8Array(0);
  return parseBridgeJson(v6_admit_gltf_text_json(opts.gltfJson, bin));
}

/**
 * 11. Decode a Radiance `.hdr` RGBE environment map.
 * @param {{ hdrBytes: Uint8Array | ArrayBuffer }} opts
 */
export function decodeRgbeHdr(opts) {
  const err = validateRecord(opts, [
    ["hdrBytes", (v) => toUint8Array(v) !== null, "a Uint8Array or ArrayBuffer"],
  ]);
  if (err) return err;
  return parseBridgeJson(v6_decode_rgbe_hdr_json(toUint8Array(opts.hdrBytes)));
}

/**
 * 12. Validate and schedule a composable PostFX render graph.
 * Accepts `{ preset, ... }` or `{ attachments, passes, ... }` or `{ graph }`.
 * @param {{
 *   graph?: object,
 *   preset?: string,
 *   backend?: string,
 *   width?: number,
 *   height?: number,
 *   sceneColorFormat?: string,
 *   presentationFormat?: string,
 *   temporalJitterEnabled?: boolean,
 *   jitterOffsetX?: number,
 *   jitterOffsetY?: number,
 *   attachments?: Array<object>,
 *   passes?: Array<object>,
 *   extraAttachments?: Array<object>,
 *   customPasses?: Array<object>,
 *   preserveOrder?: boolean,
 *   enforceJitterCoherence?: boolean
 * }} opts
 */
export function validatePostGraph(opts) {
  if (!isPlainObject(opts)) {
    return invalidOptions(["attachments", "passes"], [
      "options must be a plain object",
    ]);
  }
  const payload = isPlainObject(opts.graph) ? opts.graph : opts;
  const hasPreset = typeof payload.preset === "string" && payload.preset.length > 0;
  if (!hasPreset) {
    const missing = [];
    const invalid = [];
    if (payload.attachments === undefined || payload.attachments === null) {
      missing.push("attachments");
    } else if (!Array.isArray(payload.attachments)) {
      invalid.push("attachments must be an array");
    }
    if (payload.passes === undefined || payload.passes === null) {
      missing.push("passes");
    } else if (!Array.isArray(payload.passes)) {
      invalid.push("passes must be an array");
    }
    if (missing.length > 0 || invalid.length > 0) {
      return invalidOptions(missing, invalid);
    }
  }
  return parseBridgeJson(v6_validate_post_graph_json(JSON.stringify(payload)));
}

/**
 * 13. Atomically validate a pre-GPU `FrameEnvelope`. Guarantees
 * `gpuCallsPermitted: 0` on any ABI, generation, or span refusal.
 * @param {{
 *   abiDigest: string,
 *   frameRev: number,
 *   expectedGen: number,
 *   actualGen: number,
 *   arenaBytes: number,
 *   spans: Array<object>,
 *   draws?: Array<object>,
 *   frameIndex?: number,
 *   deviceLive?: boolean
 * }} opts
 */
export function admitFrameEnvelope(opts) {
  const err = validateRecord(
    opts,
    [
      ["abiDigest", (v) => typeof v === "string", "a string"],
      ["frameRev", isInteger, "an integer"],
      ["expectedGen", isInteger, "an integer"],
      ["actualGen", isInteger, "an integer"],
      ["arenaBytes", isInteger, "an integer"],
      ["spans", Array.isArray, "an array"],
    ],
    [
      ["draws", Array.isArray, "an array"],
      ["frameIndex", isInteger, "an integer"],
      ["deviceLive", (v) => typeof v === "boolean", "a boolean"],
    ],
  );
  if (err) return err;
  const spansPayload = {
    spans: opts.spans,
    draws: opts.draws ?? [],
    frameIndex: opts.frameIndex ?? opts.frameRev,
    deviceLive: opts.deviceLive ?? true,
  };
  return parseBridgeJson(
    v6_admit_frame_envelope_json(
      opts.abiDigest,
      opts.frameRev,
      opts.expectedGen,
      opts.actualGen,
      opts.arenaBytes,
      JSON.stringify(spansPayload),
    ),
  );
}

/**
 * 14. Atomically apply a scene edit batch and evaluate dirty world transforms.
 * Rolls back the entire batch on cycle or invalid node ID.
 * @param {{ state: object, edits: Array<object> }} opts
 */
export function applySceneEditBatch(opts) {
  const err = validateRecord(opts, [
    ["state", isPlainObject, "a plain object"],
    ["edits", Array.isArray, "an array"],
  ]);
  if (err) return err;
  return parseBridgeJson(
    v6_apply_scene_edit_batch_json(
      JSON.stringify(opts.state),
      JSON.stringify(opts.edits),
    ),
  );
}

/**
 * 15. Extract frustum planes, cull AABB candidates, and deterministically sort
 * visible draws.
 * @param {{
 *   viewProj: Array<number> | { matrix: Array<number>, backend?: string, activeLayerMask?: number },
 *   candidates: Array<object>,
 *   backend?: string,
 *   activeLayerMask?: number
 * }} opts
 */
export function cullAndSortDraws(opts) {
  const err = validateRecord(
    opts,
    [
      [
        "viewProj",
        (v) =>
          (Array.isArray(v) && v.length === 16 && v.every(isFiniteNumber)) ||
          (isPlainObject(v) &&
            Array.isArray(v.matrix) &&
            v.matrix.length === 16 &&
            v.matrix.every(isFiniteNumber)),
        "a 16-number array or { matrix: number[16] } object",
      ],
      ["candidates", Array.isArray, "an array"],
    ],
    [
      ["backend", (v) => typeof v === "string", "a string"],
      ["activeLayerMask", isInteger, "an integer"],
    ],
  );
  if (err) return err;
  const vpPayload = Array.isArray(opts.viewProj)
    ? {
        matrix: opts.viewProj,
        ...(opts.backend !== undefined ? { backend: opts.backend } : {}),
        ...(opts.activeLayerMask !== undefined
          ? { activeLayerMask: opts.activeLayerMask }
          : {}),
      }
    : {
        ...opts.viewProj,
        ...(opts.backend !== undefined && opts.viewProj.backend === undefined
          ? { backend: opts.backend }
          : {}),
        ...(opts.activeLayerMask !== undefined &&
        opts.viewProj.activeLayerMask === undefined
          ? { activeLayerMask: opts.activeLayerMask }
          : {}),
      };
  return parseBridgeJson(
    v6_cull_and_sort_json(
      JSON.stringify(vpPayload),
      JSON.stringify(opts.candidates),
    ),
  );
}

/**
 * 16. Classify a GPU adapter observation against strict hardware qualification
 * rules.
 * @param {{
 *   vendor: string,
 *   arch: string,
 *   desc: string,
 *   isFallback: boolean,
 *   shadedOk: boolean
 * }} opts
 */
export function classifyAdapter(opts) {
  const err = validateRecord(opts, [
    ["vendor", (v) => typeof v === "string", "a string"],
    ["arch", (v) => typeof v === "string", "a string"],
    ["desc", (v) => typeof v === "string", "a string"],
    ["isFallback", (v) => typeof v === "boolean", "a boolean"],
    ["shadedOk", (v) => typeof v === "boolean", "a boolean"],
  ]);
  if (err) return err;
  return parseBridgeJson(
    v6_classify_adapter_json(
      opts.vendor,
      opts.arch,
      opts.desc,
      opts.isFallback,
      opts.shadedOk,
    ),
  );
}

/**
 * 17. Return exact pinned ABI constants directly from MoonBit `v5_shader` and
 * `v4_render`.
 */
export function getLightAbiConstants() {
  return parseBridgeJson(v6_light_abi_constants_json());
}
