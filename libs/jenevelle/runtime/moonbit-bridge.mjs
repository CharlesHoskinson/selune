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
  v6_decode_glb_payload_json,
  v6_decode_gltf_payload_json,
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
  if (typeof b64 !== "string" || b64.length === 0) {
    return new Uint8Array(0);
  }
  const cleanLen = b64.length;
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

const HOST_IS_LITTLE_ENDIAN =
  new Uint8Array(new Uint32Array([0x01020304]).buffer)[0] === 0x04;

function decodeBase64ToFloat32Array(b64) {
  const bytes = decodeBase64ToUint8Array(b64);
  const count = bytes.byteLength >> 2;
  if (count === 0) return new Float32Array(0);
  if (HOST_IS_LITTLE_ENDIAN && (bytes.byteOffset & 3) === 0) {
    return new Float32Array(bytes.buffer, bytes.byteOffset, count);
  }
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  const out = new Float32Array(count);
  for (let i = 0; i < count; i += 1) {
    out[i] = view.getFloat32(i << 2, true);
  }
  return out;
}

function decodeBase64ToUint32Array(b64) {
  const bytes = decodeBase64ToUint8Array(b64);
  const count = bytes.byteLength >> 2;
  if (count === 0) return new Uint32Array(0);
  if (HOST_IS_LITTLE_ENDIAN && (bytes.byteOffset & 3) === 0) {
    return new Uint32Array(bytes.buffer, bytes.byteOffset, count);
  }
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  const out = new Uint32Array(count);
  for (let i = 0; i < count; i += 1) {
    out[i] = view.getUint32(i << 2, true);
  }
  return out;
}

function decodeBase64ToUint16Array(b64) {
  const bytes = decodeBase64ToUint8Array(b64);
  const count = bytes.byteLength >> 1;
  if (count === 0) return new Uint16Array(0);
  if (HOST_IS_LITTLE_ENDIAN && (bytes.byteOffset & 1) === 0) {
    return new Uint16Array(bytes.buffer, bytes.byteOffset, count);
  }
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  const out = new Uint16Array(count);
  for (let i = 0; i < count; i += 1) {
    out[i] = view.getUint16(i << 1, true);
  }
  return out;
}

const SHA256_K = new Uint32Array([
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1,
  0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
  0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786,
  0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
  0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147,
  0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
  0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b,
  0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
  0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a,
  0x5b9cca4f, 0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
  0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
]);

const UTF8_ENCODER = typeof TextEncoder !== "undefined" ? new TextEncoder() : null;

function encodeUtf8Bytes(str) {
  if (UTF8_ENCODER) return UTF8_ENCODER.encode(str);
  const bytes = [];
  for (let i = 0; i < str.length; i += 1) {
    let cp = str.charCodeAt(i);
    if (cp >= 0xd800 && cp <= 0xdbff && i + 1 < str.length) {
      const lo = str.charCodeAt(i + 1);
      if (lo >= 0xdc00 && lo <= 0xdfff) {
        cp = 0x10000 + ((cp - 0xd800) << 10) + (lo - 0xdc00);
        i += 1;
      }
    }
    if (cp < 0x80) {
      bytes.push(cp);
    } else if (cp < 0x800) {
      bytes.push(0xc0 | (cp >> 6), 0x80 | (cp & 0x3f));
    } else if (cp < 0x10000) {
      bytes.push(
        0xe0 | (cp >> 12),
        0x80 | ((cp >> 6) & 0x3f),
        0x80 | (cp & 0x3f),
      );
    } else {
      bytes.push(
        0xf0 | (cp >> 18),
        0x80 | ((cp >> 12) & 0x3f),
        0x80 | ((cp >> 6) & 0x3f),
        0x80 | (cp & 0x3f),
      );
    }
  }
  return new Uint8Array(bytes);
}

function sha256Utf8HexSync(str) {
  const msg = encodeUtf8Bytes(str);
  const len = msg.length;
  const totalLen = ((len + 9 + 63) & ~63);
  const padded = new Uint8Array(totalLen);
  padded.set(msg, 0);
  padded[len] = 0x80;
  const view = new DataView(padded.buffer);
  const bitLenHi = Math.floor(len / 0x20000000);
  const bitLenLo = (len << 3) >>> 0;
  view.setUint32(totalLen - 8, bitLenHi, false);
  view.setUint32(totalLen - 4, bitLenLo, false);

  let h0 = 0x6a09e667;
  let h1 = 0xbb67ae85;
  let h2 = 0x3c6ef372;
  let h3 = 0xa54ff53a;
  let h4 = 0x510e527f;
  let h5 = 0x9b05688c;
  let h6 = 0x1f83d9ab;
  let h7 = 0x5be0cd19;
  const w = new Uint32Array(64);

  for (let off = 0; off < totalLen; off += 64) {
    for (let i = 0; i < 16; i += 1) {
      w[i] = view.getUint32(off + (i << 2), false);
    }
    for (let i = 16; i < 64; i += 1) {
      const w15 = w[i - 15];
      const s0 =
        ((w15 >>> 7) | (w15 << 25)) ^
        ((w15 >>> 18) | (w15 << 14)) ^
        (w15 >>> 3);
      const w2 = w[i - 2];
      const s1 =
        ((w2 >>> 17) | (w2 << 15)) ^
        ((w2 >>> 19) | (w2 << 13)) ^
        (w2 >>> 10);
      w[i] = (w[i - 16] + s0 + w[i - 7] + s1) >>> 0;
    }
    let a = h0;
    let b = h1;
    let c = h2;
    let d = h3;
    let e = h4;
    let f = h5;
    let g = h6;
    let h = h7;
    for (let i = 0; i < 64; i += 1) {
      const S1 =
        ((e >>> 6) | (e << 26)) ^
        ((e >>> 11) | (e << 21)) ^
        ((e >>> 25) | (e << 7));
      const ch = (e & f) ^ (~e & g);
      const temp1 = (h + S1 + ch + SHA256_K[i] + w[i]) >>> 0;
      const S0 =
        ((a >>> 2) | (a << 30)) ^
        ((a >>> 13) | (a << 19)) ^
        ((a >>> 22) | (a << 10));
      const maj = (a & b) ^ (a & c) ^ (b & c);
      const temp2 = (S0 + maj) >>> 0;
      h = g;
      g = f;
      f = e;
      e = (d + temp1) >>> 0;
      d = c;
      c = b;
      b = a;
      a = (temp1 + temp2) >>> 0;
    }
    h0 = (h0 + a) >>> 0;
    h1 = (h1 + b) >>> 0;
    h2 = (h2 + c) >>> 0;
    h3 = (h3 + d) >>> 0;
    h4 = (h4 + e) >>> 0;
    h5 = (h5 + f) >>> 0;
    h6 = (h6 + g) >>> 0;
    h7 = (h7 + h) >>> 0;
  }

  const words = [h0, h1, h2, h3, h4, h5, h6, h7];
  let hex = "";
  for (let i = 0; i < 8; i += 1) {
    hex += words[i].toString(16).padStart(8, "0");
  }
  return hex;
}

function deepFreeze(obj) {
  if (obj === null || typeof obj !== "object" || Object.isFrozen(obj)) {
    return obj;
  }
  Object.freeze(obj);
  for (const key of Object.keys(obj)) {
    deepFreeze(obj[key]);
  }
  return obj;
}

function hydrateDecodedGltfPayload(res) {
  if (!res || !res.ok) {
    return res;
  }
  if (Array.isArray(res.bufferViews)) {
    for (let i = 0; i < res.bufferViews.length; i += 1) {
      const bv = res.bufferViews[i];
      bv.data = decodeBase64ToUint8Array(bv.dataB64);
    }
  }
  if (Array.isArray(res.meshes)) {
    for (let i = 0; i < res.meshes.length; i += 1) {
      const mesh = res.meshes[i];
      mesh.defaultMorphWeightsF32 = decodeBase64ToFloat32Array(
        mesh.defaultMorphWeightsF32B64,
      );
      if (Array.isArray(mesh.primitives)) {
        for (let p = 0; p < mesh.primitives.length; p += 1) {
          const prim = mesh.primitives[p];
          prim.positions = decodeBase64ToFloat32Array(prim.positionsF32B64);
          prim.normals = decodeBase64ToFloat32Array(prim.normalsF32B64);
          prim.tangents = decodeBase64ToFloat32Array(prim.tangentsF32B64);
          prim.uv0 = decodeBase64ToFloat32Array(prim.uv0F32B64);
          prim.uv1 = decodeBase64ToFloat32Array(prim.uv1F32B64);
          prim.color0 = decodeBase64ToFloat32Array(prim.color0F32B64);
          prim.joints0 = decodeBase64ToUint16Array(prim.joints0U16B64);
          prim.weights0 = decodeBase64ToFloat32Array(prim.weights0F32B64);
          prim.indices = decodeBase64ToUint32Array(prim.indicesU32B64);
          if (Array.isArray(prim.morphTargets)) {
            for (let m = 0; m < prim.morphTargets.length; m += 1) {
              const mt = prim.morphTargets[m];
              mt.positionDeltas = decodeBase64ToFloat32Array(
                mt.positionDeltasF32B64,
              );
              mt.normalDeltas = decodeBase64ToFloat32Array(
                mt.normalDeltasF32B64,
              );
              mt.tangentDeltas = decodeBase64ToFloat32Array(
                mt.tangentDeltasF32B64,
              );
            }
          }
        }
      }
    }
  }
  if (Array.isArray(res.nodes)) {
    for (let i = 0; i < res.nodes.length; i += 1) {
      const node = res.nodes[i];
      node.matrix = decodeBase64ToFloat32Array(node.matrixF32B64);
      node.instanceMatrices = decodeBase64ToFloat32Array(
        node.instanceMatricesF32B64,
      );
    }
  }
  if (Array.isArray(res.skins)) {
    for (let i = 0; i < res.skins.length; i += 1) {
      const skin = res.skins[i];
      skin.inverseBindMatrices = decodeBase64ToFloat32Array(
        skin.inverseBindMatricesF32B64,
      );
    }
  }
  if (Array.isArray(res.animations)) {
    for (let i = 0; i < res.animations.length; i += 1) {
      const anim = res.animations[i];
      if (Array.isArray(anim.samplers)) {
        for (let s = 0; s < anim.samplers.length; s += 1) {
          const smp = anim.samplers[s];
          smp.inputTimes = decodeBase64ToFloat32Array(smp.inputTimesF32B64);
          smp.outputValues = decodeBase64ToFloat32Array(smp.outputValuesF32B64);
        }
      }
    }
  }
  if (Array.isArray(res.images)) {
    for (let i = 0; i < res.images.length; i += 1) {
      const img = res.images[i];
      img.data = decodeBase64ToUint8Array(img.dataB64);
    }
  }
  return res;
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

/**
 * 18. Decode a binary `.glb` payload through MoonBit `v4_gltf::decode_glb_v6`
 * + `extract_v6_decoded_payload` and hydrate every decoded Meshopt/sparse/skin/
 * morph/instancing/animation/image buffer directly into TypedArray views
 * (`Float32Array`, `Uint32Array`, `Uint16Array`, `Uint8Array`).
 * @param {{ bytes?: Uint8Array | ArrayBuffer, glbBytes?: Uint8Array | ArrayBuffer }} opts
 */
export function decodeGlbPayload(opts) {
  if (!isPlainObject(opts)) {
    return invalidOptions(["bytes"], ["options must be a plain object"]);
  }
  const raw = opts.bytes !== undefined && opts.bytes !== null
    ? opts.bytes
    : opts.glbBytes;
  if (raw === undefined || raw === null) {
    return invalidOptions(["bytes"]);
  }
  const bytes = toUint8Array(raw);
  if (bytes === null) {
    return invalidOptions([], ["bytes must be a Uint8Array or ArrayBuffer"]);
  }
  return hydrateDecodedGltfPayload(
    parseBridgeJson(v6_decode_glb_payload_json(bytes)),
  );
}

/**
 * 19. Decode a text `.gltf` + optional `.bin` payload through MoonBit
 * `v4_gltf::decode_gltf_v6` + `extract_v6_decoded_payload` and hydrate every
 * decoded buffer directly into TypedArray views with matching `canonicalDigest`.
 * @param {{ gltfJson: string, binBytes?: Uint8Array | ArrayBuffer }} opts
 */
export function decodeGltfPayload(opts) {
  const err = validateRecord(
    opts,
    [["gltfJson", (v) => typeof v === "string", "a string"]],
    [["binBytes", (v) => toUint8Array(v) !== null, "a Uint8Array or ArrayBuffer"]],
  );
  if (err) return err;
  const bin = opts.binBytes ? toUint8Array(opts.binBytes) : new Uint8Array(0);
  return hydrateDecodedGltfPayload(
    parseBridgeJson(v6_decode_gltf_payload_json(opts.gltfJson, bin)),
  );
}

// BEGIN GENERATED PINNED_SHADER_DIGESTS (synced with ./generated/shader-digests.json)
const PINNED_SHADER_DIGESTS = (() => {
  const packed = {"schema":"jenevelle-v6-shader-digests/1","abiDigest":"3478f4643c87ae2f9eba3875a125a5ab0baf5de8e0557df98bba283381054146","bridgeSha256":"70a002a998589feb67f0c35f7e16c83ac5d0f30ce33779183317404b39698565","counts":{"production":2160,"productionBase":45,"productionDeformed":1890,"postfxHdr":16,"postfxLdr":12},"passTags":["color_pbr","shadow_depth","depth_normal_prepass","planar_reflection","velocity"],"variantNames":["unlit","core_mr_ibl_shadow","core_mr_ibl_shadow_ssao","clearcoat_sheen_ibl_shadow","clearcoat_sheen_ibl_shadow_ssao","mixed_clearcoat_sheen_transmission_ibl_shadow","extended_mixed_specular_transmission_ibl_shadow","extended_opaque_clearcoat_sheen_specular_ibl_shadow_ssao","ssao_and_post_passes"],"hashPool":["72339cfe884d20f11f747615e3234d43b30f33f69eb268a19c0ed120d78b83f8","468bf80309427b78b8823692c19db474754f4ebb81f77180577ff68ea26cc70b","ad64657a0b1419cb1d5707c743a668a3d0def5af1bdfcb3cbfbd51230546bc13","35fd7318a1ab9645e6b2ea19eb473c593433136464f534036c3ccaec445e303d","2f65c8457f21910a5fe65930dacbf46f45b79fd921a607847db8ad5732f7f018","9d372d78837e2cc6d5be381300d5368b44c59f8c84ad9b8faad2fa80bb4b0787","7b74f68387474d9ab3b8771a88b7e1fdfa7bd56617e586e55f2d31a9ffc59cd9","1db350c87286c606134855ec4ffd6d04f489390185dbe35b2b3e2d3c56ddcb2d","0ef6a865c76221dfe6b656073961b775e8e223d8569babf3fdea6840f53dd0d1","f815fe7d6f446b16b0bf9e94b1eceb1e1a2eca4547eab4d72ef940773e8b1c3b","4f019df656d670b0284b7785686635b235b796023530c134212fee5052b8759e","1f295c8d17f135f0f3bfdfd53bdf3f54ec08448a8c33636c6e990cd5ed7243e2","c059bb25d7dcfaf31fa0dfcf5378be8413953cd9fddda2a49b4c491b2bc35332","a724a3a1b433d081cb55f751bf2b962ec0d117921172afa27c7bef816d5e7a3d","77003e221f03d0a60d5e127ebf7f8f5d541f7b1af489001a88e2ddd98d1d38d1","a7d1e4c4fbfe3477a0559205213b364ea0f85570eae26613e455f60a3cbefded","5766308a4c69637ae8556b5dec87c86d6c9374ebcd220fad5588ee94b67b3e25","c61bf55a25603c671657d23020908fd795ff0e409873b66cd6e6d0925c6de263","93c45a85e5a5986ee6ef7222776e3b6b9560fb0ac080e7f87c7affbf72cf1e65","a2e928ee38f743180d85565e4d31d81f0fe0c300985db957267b40e9098ceb26","143881135cb3bdfb0cf07741deb9138a798973b9be5b5f016e037ac961c8d33b","55121160b038deb77528df799054fa7a4793b312c7d3bbed015ced787d9ffc74","b8a46acc0e26ded5d88e6387fbbb3e80d3b886a8fd6492d064d8d8d485ee7f9c","b7350b525491a742e9ff9fe860581928150f423e7fd3c75fc5afdc14d036c0c6","ed19c04f41584a57c3c36901bf2cb16661240d5b693a59f935202615a5e710bd","f17bf9b3e5adee6b3468ea2399284b141fa60101eafb491214fc210c149bbbd7","848af225c98f8e4ac71c236da507b5398daf96bb8091f15c62488e487a7b1ce8","8c1370417310b7b8fd567562e73e5a251e637e095d56bed6abb5bf7ee4d4117b","82549237cf2911dc2488dedb0cdeffebc53332a92f1c77b18b68c55958aced02","9d1e9cccd54b8cf70de98e0c2b96686581babc745266aedc8d671f4335011ab2","39eaa2bf0f54dcbb170edfbe386e92a147b9781853f3a7420b33248c8113bfe4","c8c7e47e88bc226e45c8d40728fb3def323a540ebde20d0ed6f751efc558c7f5","93054094fc954f1fd7a2f73bc8ebdf7235474fbee970590f887c9c7dc354a9e6","cb11f3ffa36b4e876cac50b3305c467c6bb5cc0c7b71b0e3a3f477da873a2814","4c52a59651d54fc0346e813814f1d8c3860cf15e96115d0e592c36eb84ad763d","73c8eff4ef182d7536181217e17c7502eb9ac91d384c3a555edc7cba34c27361","11338a3c4173cdced2da65e944d0852f3b5769aee123ef614ce0df8c4c98be5a","2265daa641a72c20752571556699a771d68f2fc27ffff454da044a83cea0b631","8bd87f6ec6b6072212a46801834c4ebed140f964e43d13234acea541dbf8e547","ddea96aa9d2ed77b2a997bfac4585201de4e989f19a808dfad93d1abbcacab56","311fb3cc902416383a3cc248eaf78f7fa6fab3b53b82cef674cf38a3478d23f5","8f076ed3a3436c20d1f5eae49e735a984e5b2c394de75cb50a966d779fd2f0ad","6796c76048a2af5a58f9d13134268824cf3a4b2fdc651e947e37df51e2a21fb1","fff3e2230baed81d21cd9d72e37f9bc736d58c607df5d08bc53e16bcad09317a","cd77595735544513e1e75bf73624544350f4cdd4ac82da2d3ed22de6ff9281c0","a8d346ff61682606eb82e00eef69e9d2f82ebd2b971fc227c1640421bf137d2b","1aa0c02706247250059054cb88207bd6d20306766470104aa445ba76f9b40ffe","eeb08f37bcc46b4f8d19674d7622a29e10b0b66f191f98efab009ef571a46919","0fb04a32f076124f62c84ed5e85b476ddd6c68254065f620c33ef9f5050b837f","7ee24cce1ba9aa84fa4020f0679b3172a58e350e7688201839f997103b2206ad","8cea33bbe92b9ec8302ab4792699d9b687ad2db472030877601024ae4eccb32c","03bc0ff8a42de6bac4da4339a17881863e09b8697df21fb73bdb10709b39b37c","33ab83d5986ef1370c6c6134d144a7da99e43f5e895447d506157b0d0a2beea6","d629d319e743345f106b5fc21dbd13b5638722f4806b5ab349b174f2a47a73f1","ae0eeaa0b59d1e76cbd793932335ea4bd59f4c923df736986031a61fd9b032bd","0e5959b5f59b037757eb701cd8f916b83eca12058b8dc0470fc7c81207cd70a4","c6ceb0deb562409ff1e3cee35d4633796140e82dda62c70e7b3a99f59abdbf90","4336901ed06cc3ae55d701564e5bb415b118f9a55e2af312f20b7957613a9a7d","aeaf5af8d8f244a3d411a1676b67e2b495a2a965d35d7fc87caad6214420111b","a34206cbdbf3a19bb565466e84a65cead79512c1ce450d5b2e7819bc1a9c3f26","854fd1bffbbee528c6d98513357a1c2309efc665105be6fd443eedd2f8c26bdd","8379080b0a3a6a9d5698494447b7ecdb38be827ccbe5bea9efebedd3c4e57941","5a15c8d8d12daa1a1768c8b711552da74a8f37a0a0ce40c886c6c53014a4fd04","8945d3a2110c307a43a63ae4002641895bd2494d782590bea09b3b16cb2d2943","c03deead8a9d51df50edfb1c85f1cb6f0db41f61700dac0158caf388a18a5dbf","2f89a4a5edbeb82dc22f06e7116a60dc30765f74f190cb0c5ec10135941682d0","d3b3b46029a5631a03d60bf8deb68b61f154652934dc5e56fdcd51e3ca9b8ca3","6ba6ec84020d61bfa0daf1e5fd1e0f201582506a1a15e105508dc3a12d3818b7","ffbe9ade6a31d67b63a66c6b594176a73b9d006f654bd2821733778f6ee7f615","b32762be9be944403c4ccf14351934dd2c17adb1e5aa5de12e4a7f3c6f9f0e0d","bf668b2285e92d70156700344bce906b9df33d87df734fb65f1ab4dad5e9de4a","0eb966656bc9e6d7d2bce51b0e51d1c825311501d656319a7e8d4167dd50b1ea","7ef707c979e8f05ddef55b1ecfa61a13a679c7e62a6c0ea86f0af83e0a01666f","08267424ed7f618df998b2bf18e689718ee5785f924736a603ffe6c4d1ff24db","2edb9e90c9adb9c783cea2c417a0bc7b4328d68b963277758a48e90753e8ee68","7962407c18451d57fa424a590b2a2411bc092def1c968666db0e1480a9fcfc72","f0eeb8c30474b5f14db452ac9f1aa3a3fc720c65cd353f925a2e1df8f61749ee","528c4a01bd61bbadab3be5334e6d2208f27bd49dc70038d690b57accd48737e1","a9192b213eb86b06d0bcf5ce5fb98d16d1d770de7e7b6649b83729ec11a21036","ab04c0ae9026f093d53370db31053ec2caa876046509da64f2c1be52a78940e3","5fe88b976ecc177d1df9c97ca45aa00f1f5e1f12f7a181ba5b3206554dcc2531","0ca97b265dc103db8bbf2cbde60a464c9089f66d170c8bff80a37e22997408f8","3a5ea21044bc9fb658838772f671610eef5003d85854bbe15b6fedda3ab14860","1667162ba5f73e7697560914a34f5b60aaa5f533ec8ee657286f8bd551a34a93","698b0b24f4d5a48279a6f96677fe4f8dca4bfac7b618c83321f34baf4da251de","c27e670d899f7dbdd7ec52976c336967c27df8595081979907612631eb7322d3","37ae07d702083d3f8e2d26bec56926dfec181d439c346711fe3f88f7c157402a","56147cbed0251426b5a6d3c0751d39214ea010d20889c17da0c98b7ba024baa5","4769bfe0056213f1296b524cf4b4da5a4423835a42b5993dc662ae7a9596e861","1583291cc754715e16f388ef656d890e5c902234aac17f8fb33eb353ab3f22f9","73116b7e7aebf1c2d43db37fd9674779ec46e3697cb64cd3c1026e4e963519fa","4d1c8fd71e1c33ce9ba875ae1b6261fc3c3db942cb69a51f82e3e999f72c04ed","93bc2d4bdafac7b433280e0bf26d50eca785843db0bac9d7f2b9dd26c129341d","cb474b170343877fd021f33528e7fda0792de34aa563cca998fda13f98cd63a8","ade564d5c8afb80c3f628407e911d7bff7afba2441fe0b7ea5d362365b6184bb","83d3847a85b830f27f44b66273c797fb6b82f48b95bef14b01e95457ac8570ae","ef9a5e42d918d4c5488a1b3a6e08a44cc01b91ad5e4e4b6430cb84a30cdade5f","c68e28e0553f0aa5fff8dad21664386b925732ec320ec4842de358da2ca6aeb1","de61311e1b4118891ba21a54a19ee568c25db225ced52d367d046015544cbda2","8d5184e87e3a59cafce5023dc1f1fd88f9df8720ac624b5aec1635768d307351","0ceae9219c1d5c80cf50df287d764957783390a584c07be273a470f0ab2427ae","f9878550b2c2b51c1bce1fc393223a559568467c84d40dfc0b75374d854cca3a","94e9da2e7a124b188f22a14848a3e43d1d870ec2c04a0af29a8dde0be2f6657b","536b5d0e58afa9df35eec6041f25d8caf37c8f9bce8203b2bb1e0917d01234c3","98e03dc88befd388f39d65d583ca0d006df7ad05c9398ecf61ea458eb092003e","f63457c394e0f8df3b76c4df0688c4776b3e590b969f048aea80949275f95a24","cef4f9dc9579f8df8a29a0c89ada7be29b31a557468ce9ad64518c28e5b6f614","ef9b731db81b04fb1cc1cfd9ed2eee5d206585d3c5c68438aab94f19617e5590","95288169b382cb9f7f87babd76cccef17beaab37922e786ba4e905d04400ae4d","05989fb9fc9235bc5cd596402e6186caa6d79b40e0f2b25d1b9c3cb9604bae7e","72d4ae5ef343e8c977be895c3ffc65db582d2278eab3a97994617c6787f9a600","69bc05341d2e076ac7862943a08b07a2512c38207bee8377e5375d5604335f69","86c5a75d416e8d40cf28e34de0cf20869de6d68bbbf185c5473ea6bc6cd985b2","632d7d8fc20e8e62fef73b14ba36919fc304c0007cda2dce09b40b0308a2a214","23aefe68c2cf1b4336c48a2c3e8d095a94ca8a2697c9c896d9a3e609bcaa7967","bdb7e02da751cdcea81a079440c7f85f965cefa2452f9813262826cb30c5a5f2","447e3dce4a9d7f469abe15ec068ddc236ee70ce5969a3210c96188e01b799dad","8d50f8d0f3d11222f2e186fc8a10e8af3ebf16b5625f6b6163a54348c6089f47","569b765f70f29b7006a9c3f93bd201fc2d67b466591828e6636934261a7e541c","a326d51b585941b1b194fb47d5965a8091dcc47202bbc71add8fc05085d5dc32","264d03c531ab68ba92d65106a361f65ef8a57538986dc0777c67f56573ef25fc","5b90bef99140ca99cf3c07a7436f888a532b26eccfca03afc131c3b0a769329b","feee62d934cb383f33e664cfa70d317781f93abbad369b4a086eba3a66cc65a0","cd9f973ae438f6f5e0266f85ff57853d18f42fa8c6d084efbfd61c9546856627","85cc1da78644fa5741672faac2495ca07a90080ad1bb3e51bb6b9113668ff2e1","c1b192737c1bddde78f1cf414c81793d3143ff5941d4afad093a8185cc202137","f1f5abffac83257a44e4db382e33f9146a55d592f699210c0c2f48152e7a04fa","de082e1daea788abc255021acb14fe2c36220b8cb47265f7198d16b85890d6ed","126d3ef53ee320eca3dc088d474e0c0d594ade33ffd3e41df37a2e8f35ce6da5","d65203f62cb55452f38e137f8731ebe1cf9aedae27c901e3fd5909af2a0967ee","d851b3363e7836d381e94e764dbdb9273c94f9635ec26de7cf5f5dc5b2d70b0c","ab574c76edf05bf55a2ede5a11b8ae8f7e42a9fbbfa77bd25de0da432d0e48d7","fc091a9052eed66aa45676b5a5ec1a82e835c5d5622a8ea94f344a19c4eea642","d33f2cacec32e3b50c05b4381fd4deb8e58bc93a90788733d14f875e7f85127c","9b4bcee08c08bd31ebbb11bcff7678b9459309cb3f57dff6aa5a32e42f2c4d7e","98b1c1031a2e53332808347bca51178f017768ae82efd8e2f0c850fcedd2c71d","77dfcad77897c933e7836e87549c363d2b0ec4d2b84afc0465af42d4dfecfbd2","718725d0fb99e7fa2648f69424c9b8b0a90d04085eacda0b26a09d08d92cfaea","af6d5863699aac41afddfc8666f3bd10ecddae7a1139771ee1e21ef7e9ed21e2","85dd89e613da4973a996daafbe10080b788b7bb348c1891ca963308cc4ae43ea","5b48ae5676dd032fb0caee669f2b5607f1498ac30893d48515aa8ded0e1a0acc","a25bc04fc9690bb724381f977e8cc0ea051f93d118d7b5ca6078c7802e3477c0","0200db89980a2096f023abcf1274e85fc117374c81901e8d983481450dffc8cb","62f17561db50e0c6a99d13fba883a0fe22d1788868f51ada43e88b08f3a9cd96","f9f74cb7222ffda5c69ea569ee15c15668b12d68c9c3658346f995ea4df86585","0a06424f00b86296b1b91ae8c1adeb9753ed4414273085501c8e662c8d1ce440","4b669d4e1948b5a5ee24cd87241fc9206995fe4598d261dfe3293b5c42080ae9","5bf5048eea1d3d388f1e83bf91eab3d1d90c77b7334594ff4c30079ede8d1262","0dd29928b5dbea97d19d0eedf6504d935535311138e9aadfd765cd0c1f8a3470","e28948332bc8255951192772770a80db64c5dccb62548beddba2ff5f4a183eff","30491b52bc5e8069a0865e2ccfb1658a7137d22797b9c62e163a539bff5bbe94","c9a086d29e87cbb682164452a263dec79c9fc54aec9b86359b7be552a791b088","12277e2b588b835cd063d82f51bf53111c6e6ad9dd952187de7b898065a75e3d","b85c084850937f7c3b26bb6d1d2e2d65da029327602c22cba9843c07c1970f56","bf573157f12e057757bbcdffbfdae6c3613e0828884f8dddff3417971d1461db","bd4d616f9c9f50559396e5fcc5fa94b1082146e6a24e334e8024789ee94d68ea","cc73265fe9af98da9b09fe47946fa741ae5cb6098da2fca207df3ac25602d781","911be88f15079f44309491676ef37d6c9c904cf28c1307665e3f858324e27a38","f48293b4f734445a155d21fd8d035246f766f0bd6be27e317352522f6ad5d030","ab69ca22f662cf4efa088c49b4d9ae348938c45dbb584937adb908da12ad1b9e","868ded617cd65a57d6d00a78905f5fbde17b6c40c6a749a9e3e2dcec3b94665f","19f6d3fd590e35cda568542565c79767016b810e00a7fa7eeb35779a9bcff1e5","25ad27a54e0c17efa5b90c76f821f34e426b02fd898bbe2f26500d5f3e125d54","55f6f1649e5f13a47aa08c3e33142d077678043dff2aeee6b7de4d92f7e579d1","bb760f33b5f7648e84acfee7754ac922b47f43eb6faa28b23166925a53a49e1c","febe92cb5fb31c0c4ac732ac71e80954b072fb092664033bae9b8d60d98332c7","5bc8a90240bf3b1332a4f748bbfa57b4863dd766bdb014b32f5886452c023cec","10e449a9151720f373c9fd03c232ad55aebc9e86fb033b48b6656f6f31dbc37f","96c2cf76c71a01dbeb2130257d56f7df1e59d876832b4a94827ad1cd62141f5d","59c052a381133078932677621ac3a18736f32d12648576b1fab0ddee5b59df9e","98d1a02c8b7f8d8ab40b42e16ea4ea6a90f83129e5b1153ab8e65b877946138a","600db37bfb23edeb76aaef49c9aeda18a62ebe24668d1b3547a1ce1f6d189769","002bcb10602a746aac46d5afd10d2a7125e743e7bf4756364eff0733e4f4149e","591b872bf07fabd0fa62fbf357a00fd618d5bc0415199bc4975dcff508243402","ecdb32967c2a735de26ebcd3385ead189102b11be5ff0d3cb0ff8e4a5baf0121","3f39828a37a0c97f6ab1a48a7dd51734ee015b7694b97c8da94766d8deedf8c6","69d0849c64ad9182ad7225b1b6b76c7b116e584f24f845a4ef41e0c7ec6af51c","a77de402558e1e9bafc3e6cb94b1a88c612075e7a6bdad6141ed004e31da0318","6cd54026915e1b007898c7a716526d55984bf6cecc6efb49fe16b7fcd867bbe9","70b1d238a440fc2fa6486b227f5c1c185d781ce0f3b4da393fb74a373f02f50d","8d4dfeedeb4ebbfb0800f1822fbf2544c64b2b00a530c4a7023aa94ac1410c8c","c732c02505360cd2a1a49f627e7527e9d1b643a04e497f0343c1bf3a03952710","6d042c01652ea4bde1f86f495c7b9384d331d762690c2abe181778a5505be983","854989279740eeb51a7295ad9e7142c96a6f50262a740e58643023d1b579b2a1","261ad09314ae477aeb06912130a567aeb3a64740ac78452c05b25c136ab689c3","b964f1e202c0be0ea87d7a9dcb2b015368444dd31c47c559be6d53b1b07d52a4","a1c7cb59d25f79418e4b2c22747843b345fd71ca42d167c85c0f79a38d8c733b","c73cc9374102eeb97402d987169750d74d0050000118dd715e6c7762c731c0e4","79733b1a3b651aeac40df4b36bcb78ac859c074cdbf57b16ea9c333c3502cf8d","f318f4f6060fb3fad8d9caa7a007bec75638e4bdb229c5d9a4cfb7b88f7e4ede","1660cbca270ac3513a6d8e76714a4a8d9d44320f085969673cb94ab7812d2145","0efcd9c19ce64f56c8dfb0bcd5bb8c87ff2fd5cd983983cd57ffece16c5b603e","82998eab55b015a81d95d2fd403e1e53b9d214a44f93afa4cadcd253862af207","6b978b2f09e1dcc0a139a40b8cb1d811f69c0cc8a1fcf99ed7fcbb7282fa5b7d","e245edef88389896b1ad2ef612b91141b5d66f65f3294299eb52ae0d1aa3d729","00722f5021c4169d1b699401f0d6d8678ec6e9a315cb04f05bedf3c27237da4e","c110412eaef7a6cff240ffd951a3d78914884e5f636e6265876f90bf9bea210f","b45b47870e4f8ace2b87b7ff75e1d519306e019d657105d4e0e24c8fbc02236c","1dae70a5aa84f0dd9e097944c0fed671dcd4406ea4fd02ab391b8a74542521a8","52a9828ae082f9fd9d0c8087b01b9379b7b98b4a009d3c6dc5a78e0f517d5d20","a03413c48970dcec1db6471b9b815080ccf322db4be7e3bacd5f1cb0f53c427e","8ba511a59941c3d6b153105cd2ae5756abcefaa2cc4d69ce340aeccebe7e2dd4","ae05dbc9289b6e94dcadf849e2d8e250f5802c609eff3656599a7d4d6d18f598","2d3352beb0c81f25078e92188bfad5c7b41e481daadecf9ac904295918f37195","f03949984e3d6f82f3fe82a9bf7df8cf4e28bc4fc84097c44b9e05341c6b3229","6daecc986c2c9033e2318e2aaf5e34105c837bccf04ec08cb8dc9cdbe33d3f83","091e2b9aeeca01ad79e9d741ded5d3dece9e8a4665add6a134b058afe6f05793","7c0d2150b47c700a6949c28abe9058f48fdb86f6fb6b9a2aec159a73fa73fc86","d3c38908b2efc9a738992972d9b82978ceea43c85ef7d3d14b67f8d9ab1a1131","9ed4f6c8381adc0e65f43c2a899c68ea55c1662c0b343d0de9cf5e62b6b91ada","99d08fb591806a9ed9ddbe7a4a71527a9f6c14ea1856455a524dc7c1970f13e0","21d7eafbeee36b0db3d2da68fff37c997e51f11b6a3eaedf7e3c5fa5a97f225a","e0a189a6583a512147bab2bd5cf9a68f0f83d2739233f69c9e198a7cdb391cf0","2fbf2d3b0add72743fdf90fca331980c2dac116b80a6cad4c4dfa414f87f9742","89caaffcdb05d87895819cfe02c8e86b7814c6f7922bca9a705217434c4831b6","6e7ffd649f26059e800bb81459c93822477dc4f4fd93492ef5232e3309330f30","17027d77983f86b82d381221a74b92bf82cdd0460ac4565b1a104993287141b7","ba86ad8769e0e6b3a7e1dde54275d0f80c9b32f45f61cecd5f1ede89c628ecb7","602cbd8a6afa904e08f4058e98ce9166cfebeb0dd61d93b6854849a1d7cf9e34","8e287abc67fe239b23aa0ba32af34a88ea88c960eec86cf72ff7cfbff22006be","45cc2b4f9635c5a772e6ecab51e560aef675597d58be38345d6d232281eda138","d58b47a61b1e261a31ef337d68136f7076c0e05d6b9db887371613446001b82a","a9f6557571bc76580600ba1371decdcb1e152519c938bcc06de5b735ba93916c","51187ce7ec2ef4a3c16d9999a92f87d1b99748e628a9f7f53b6d5282f4e34342","c084641a8f17ee321ee63d12b8a4b7f81bf4cb505c670b12ee6b1a1d4d4bba79","9d232190adb09449aeeb74f6500b53d53a4279ecd3adadebce6c619c9a75b726","c0d67db4fc4d99679b2c00593689ba5623c57793ea58d0239a035c1d5fe3aaa2","8a555fb1873a0fa07603055c4ef2abc106b210da2c9f23b1f9b7dd3cacc4f6e5","53d6aed294229ef783c3e86d96a6d92a0322c5f0e8fb908da276e94024be47d9","1c9bc1c29c2434ea1939b3a92633224486d144c8be46f2aebc11391a8716fe86","b75f685008f26826cd7790bc9b64968801b953e4466a79ee89f6a0e9542314a0","728f4bea05e77f9785499f6500ab019bb4a1ceb729e0182b0403a0aa8906e78a","7c73eaacb3c6da060590d9afb30c06010554337fd36f6cf8cbb80c774ea54f17","48fe82e0cafd4b7113b876299fe237a9b0376e9f3aff88660fb43536f7adf5e7","468a75453a91d5b4eb6081753f0b560294cedbe37b29f5f0d53c672165e571fd","e2c4b65cd5d8eec267753caaf54c19abdd407b1701ef30f3714b4119aff53b37","7174bc94f3e1065270a205cd89c4c6387e05fdc223169c9b0937fa43283bbc18","2b73a4d4015a5ede6d33cdd9e5bb11fafa6b3d5ef4d60c2c48798f526a5a1d18","db480433109f0e24d14419a4d420d3700c77659f91a86e382667e2d1732c3253","de29744974540e54bb9553e150983371ff6f84a558e5aa9a147a8b8c8faa0985","7905c93334ade5f9ed7377f2148550f8ef77389c65df073ce8a804226d69b231","a576c1c27ba800b6776fd8a586152915ff61405659a1bea77174b0da657b9519","f5ed6561c116a38f338be0e604cbf843fbdb11841aaf9ae15de8b6554af8e3fa","840a1e82150f1114070eb86b1eace65157db4ef437439a77d66b3abf32ade0d3","86a5c4d8ac44a8761ae8d9f837dc69a5f989935862ef9cb77ddfad87d7ce2108","e08e0cdd64a8c292aec1955d04d2d2861897f083fd90a0b62ee3d4cd44d2e496","dc2d59e2e1ebe7e0a9b23db81469949d65d49d28c13c19d1423f900b5cc80d39","4027fefe365e2fa054dc4330515dcb9e79453ec33c3f90067a50b7d087c40837","4fdf38a9d734eac2fe7ce71bff68399182539ab173d3a1145aec837e693d0c0f","1d8cfb0ce781fb34835588f024702722b58fd2b826e10ee71c24e525e7eeac84","ba162909eddefca9b2a0216a4f87ce8a1418fd3886f81449332886226f838f66","6aef5c641d8c2abbaa0ba6b9ad4868c3bdbcbea864010b4d82f45021f5577475","e23f1836952e6eadf21db28e3f159ea38b11e1c47d56e8682fb5753a29839b52","cbbfcd262c0dc720a0d76b9a0fa7e3f12c0e1c860f16d2dd28f925568d176067","66f708a87a21f41916012cc2ecb35a4c5a23ea14c20c66201adde9dbb522d7c3","71d5c14a6cc4d860a091b8a91868ea327c785d85dbc094a5fe5d719a654c48f8","17a3e4568855b54fa02f2944a86b11071a69dbef233c9415d5283d48a843c31b","0d28b1b2ca775804d937b1f510d8e06f3a619b1b6316329da2282ce922c3ed16","e229b6523b87c6c1a8cf3517f9b5395358586425fc7f2032458d5017d24b6dc8","c16aaf4aa38f0f94c5311c3a082fe996721e7309202b6e34a2deaf510027a1d4","45069826f9a375421c86bd6806b4b25600bdb179f897026e8b1ddfb3558d1122","71946ed6803efb9c8964f7fa38767cb1127ff1c2712bb12b255afcfa36743bad","44ee51ab628ce8296dacd7640ee2cac5a1418dc16b9973347146b2373378df84","2cc48e4fde00112a1c2a2ea035fdfd909af2ee25d77308d6c3368fd3a2f95577","87b0921ac528c9fa3be8471c295d3913712e20c73307342cbb52ee00306b0986","fddf5d457d9f2ca3da4538624c706433f489666b00b6792ffd1583c5ba33aff3","87d1b624a876c86cac90e5192c67ffbf255b2648f7780650b2e3c9cc1ab8a71e","88a4c7341fdaf9016be872f79ee9a4b37ae4bbc96768796ae6572997827baddf","778660bb711413cca11bba54f96260980fd3baa6591187c94eec24f6db22118a","bf67e69802ea870d0966e5ca57e152c687489983b3ef51b6e920d6c64ac3b643","9a8debc9c76c6a5aeed2bb1f25057a4545f46fa5704caed1b5709156682f7b5e","c62d6ab8b51ade0a9af263ba05f1c509746d994a6ecaa1dc21450eb624a630db","9e2597472c729df17160b8ae1bed53508e249cda1fed6b168227ad289edf094a","909d12affa4fb636c47316eb32560de14a32e61fe887386a8e94f78f103315e6","6276190b30cee65a3d5ccae48cd7ed83911bf131465385e99fa54f9f03e9d4e8","f81afaedece041ac1491a49af39a79308beb80a46c23e76d49c7cdc4ca0021f0","e5e59b49d6f6a54c7db6821fb71ad8694779f7747e7bbf13c6001f369e91a475","0e0db3aee709a29df6ad788012bbbd2975968e80f0685002b7ff1e9063561850","4caa6c9c80497a56771fd73bda2a21d688d8f393c0103db6a05c7d65a178c064","2a769a1750d05953946cfa4f72367586356bd38368cfd15b098ab0bd28a6f3cb","1c085ccc1f40283fbf8058233c38a04cb5c407eb7062a48124d4af9f0f97111f","98faa19d81a05f3f607eb79bc50d995438cb1129531138ee228847497ef37462","329377d5ccb8e01fe30f7a2494ec516b9d80a174239a2110845aee8a992babd6","ff02fbc2e93af56f64e13063886d8e1c9c7f0a190bb48a9bbecb12107fbd89e0","3b0dadceff8fc07ad970dfbefb4d6279544030530b865cbec4a211432cb65e21","2ca5a54efc97011b0c772e6648e99ed4917918e8b2dd8d7401dc6b24c0c453f3","a3dec4bdbfe6ef046599bdedff18a481e2812f3e25b7a7c35fbd5a15039416f7","450a51f5f498a4ed75554f81d117d23f485be411c8dbbca97193800ff88b0f20","c8dc58f7ea156f0972ece24be2f3394f3345929e2336ec7c515a963caa37cb9e","c41a7b764c02203156d4de7ac2f701d7a3f1ba5b7624c4dffb3b128f7003fedd","a1111e584ef2559726a626fac701a43ded5c7a6eaa4ddf60304a616fe6f78a5e","ad0046e42e7880c4834d715bb19943bdd8b10ddf77907fa2e406abab946488f4","1d801bacf12b9195fc88441793098269567474cc3aa1222c4c69db8103e034dd","d1af414dafdfd077ba7db628dc583ed42c2ce3c0dc6ef8190d6812f4daf61ebf","ae2ca36ecd28ee1bb5d99ad5264607adda9db74929dccbf0eb3f2c773445eced","fbdf8fdf1a1b043c93a979222c459a21b6f654541633d1afdc3f2254489428b8","b379d06aa010c4a3998821655daf0ebf5879f2a2c4c28e779b8b4f8d02b085c8","3a3327df7ce7c7579dc39bda68be77dec2e52c50e4394e92e9672a90c04f1b8a","66203bcefddd01dfb83d53c686e0e0011733d18d09a475fa042bf08dc3428bf9","b31785788dd57abefe1d2d91e1c2fe206f1997b8288e426fc93149ed0f36c8c9","c49bd45629d1d2623d5c4e7a2fed99afcd985fc23922bae887136ab5b47f8a8c","f21b93fc07710e221d375d47644ffd0699db81e93297685473080d17b2682135","d072eeb7990256beff216d4dbf0340669665046db192b01fc61e948e7daca9be","81175d738ba2d2e320fa1e4cc048104b46bf8d39a470108abcb8f64b4fd4291a","ef53102c41f10ff74116e74b831beb26e7023c45178aeffea9f590f3c1d3f80e","da210c3f17665516d7cadb511564ba4a293de97eb23129ff32cb76f11d08d952","e80829dab0844c461e6b9e3f35c9d98f44a3d8f2ab937518ec2c3f98cd2cfc2e","13e7d118447bd2d7de88e486944190fcf927eb8b107cc497496f6249f4acc6c8","12bb3e6b520cbef1ace92f8deeb8422a0c47abaf94d14ab8a8f837c4d9a2bcbb","8f4ecdbaaf705049d881b16b1118cfcc83c9ff07452bf933abec1ddc8274c6c8","49294e74a3509e17d6e501bc335b1170a1d311dc37494bab60f3c46f41ea20b6","33df5611e1dccdb8f25449757bb5bf357959f27ba816bea874fbfc3ab1aaabd2","1288b9e7e072b9aea3633432045de627845d9a88207fc16940f2ab40c5a44fc0","a44d736139671cccec57a5a495703e6a4e8142515a781365a9f571a575feff75","c950a914f30b8c5155b65fdd779d208098e08cb8990edeb963e8261e60a5ba6c","62e85301b7315d0f02ad56dc11a38170a5057211f312184c1aa6a99b5637d4d8","1c9c8fb735fdd1ab10519364bf5a8fc880deb5bbb04f40ec93c1331ac8769502","c91a39de897d9cb86be8c3d6fd036541f245085fe7bf024be4af911f672c08c6","e1ff95feb288d5b10d5a3a8f07251e5ae1bf80997e0a35d1e7a899fb608516b4","d231d68f43f8a31fd163d0d909437fe19f74d88bf94e699ecebb0a4749e2d2e0","1180720eeed8ff0b634174695f870b79aab3cf67a03166200c18d1885c2ea8f7","dc000b04a0d54c6d9b18750d9c923cc2a2b31dcfcff807101d50695991085503","98f1acf205ff8b464aa166e0ed01c5c09d681fbb713d6a2f01ea3ec5a1cbf8d4","2045b329298a8410d9d2d27bdc411c2e890b49f388231a0dfb64f9cdb71282eb","6a0c1578606a5d5451a8ff65cfa5559505c75ea04086612fc0f2a95aaeaf4367","f6972ca10e501201db89a7178ee657ae9652835056f9abb0748985e60d77bfe3","8502d6e40293737459a5791e1757739c6ac6cc101b3c230cdc52a7d9aec2b52d","9ce047eb344a63161dd6acc7e231a11149746cf96aff6917835a4bcedb184b2f","fc16fca9212c7d8d491f964d68f33ac6a41e0adfeaed60ccc393cd911e4b2e87","62eab0c8d6ebd8a0565a4ec0239233d80825cc987029045a0737c43a3ebb5196","48e0656ced82af06d1f59d245178b6a5c2d5d5718837187840dda7f9206c5241","4da431b9233699e5a6f97343a7556eb32ab3b758a23005a0b72fef94c611fb1e","9e06e21b1404d14eebc10700fefd87a34ad2fad6e76d0aee8459b67e4a6f0b5c","ac48d8b79fbb520a7e3e08ee3b81944bd6920e18d1aa636ee335fad208209103","3b856f53b7bf6eb0e267f4f069f3d2980e7ca2c627e2a829082810ed542ac969","e77938dfeb24ea4d009ee50df4546f22652ed47a45c4c30a72a37859eaba13d2","6b78e6709a2573ca7b4e963d1bb363eaafeb8cb1113d3e76484469f7ba86f4a5","09ef32748f8432c0c9a92ed559cc08b7a0810a0c4f0964dc16133c4e6d0f005a","6e42ba3a212bcef923f66b7708bed5c3810e55c9b4089359bc7101271b7e87e4","07ddfe0d52eb532a51b4aa3ca3c2b2ede68d55d558c1409619d35f3358efa3f3","ce958a3ed17d8c5a5b84ab90f1000ed7ad8cc4a63d49d6e771595e2b12b681f6","cd3baa728ff5b1f0c56b8a0f5bf0a0b18d344d7493293f6a4cd68ecd80f54dc3","227ecf22c41444923d180b068a6fe38d2835f9c59048de0834d03fe9c9217ac6","544bcb36f200d8d2f8e11a63e0b2c89860c8a94022a14423a6658be99414d44f","b9037931f1f0f1c775bf40abe2bf5d8691c7367e07d1195de40b0390fb00b56e","ca85f58d06ec3bc066982dfa956ef15d489b427127bbb8092e286fd24b1b8f59","66b500ea55f5947663cc5772ec9bae87c88b9e09bd9f9476e633a7346f82b887","429dbdc52df61d8543b32aff378b1d1035ce8c58bb21c547c9ba17fb01e7c1d4","de870748aedef190f6f8e8930ea64c2ed3a5573064475a16e14889105acfd86e","1b2fce127deda9036637a8a08e222d7894cb89c28e05314253ac883ca162757b","8d6ece89c91d912f4629ec58c0d089561b247e544f040d7a2b7c85f7115c0ba2","8fcbf807d45a9511efaaaec97a36eed8030918648254f9e0d16c4cebf921b245","350a6b2da2c2f0565b84448c10efe31d11b0499f3273674c153cb69092dca494","928dff3c39954e55f9ee0beb4b885389a518dd59f43c82a7fd30e71a996026f0","5eb7b34169dc5ad57f1fc525f2dd9b6eedccd2e25b01d8a591ecc3caba9f8564","3feae831595535392be271a9955f926cfb4583599c108e0d89c16b3aae32b723","e5036d2c940f0d20fb676748773a119c93f036c6aba033a514c5092605c6d134","f7c0167c5bd7e00ec33c1ed729a444c96127f6895971fe3a7c31ee43f372e8e0","2c8501a1f2077661efdcb8358a23253dd6d6bbb4d19367458b0aecd8b635e949","73edf911557751ca5dde767d718173079f10f849abbf2f116ae0c9c401f3c17a","09cafc113c0671a0dedab9be7f4e5bc40c2747942039abc5750b0769e62bf643","2b7c16bff35e9f1abcd4f99da2205a0d30c0d74354317fe49d40c34bc3045c1c","9a686f12fb6a12e0b4368c078054ee4d30f20d72d61b1499944cd31ce212c826","e3f213af76040916909707e955b85d41fbebf4da6bf2cf67a484bfcf9a5516ef","46c5789325a0a4d8ed179fd259f21b95e1b3547fd10586a11adee8bcf42a38b2","384b728ce679799e91140b652c30dc2bd04a47a047665918cc313a607050be4e","622a7b6f2472accb46faff708ff3a62dd271f7d694b7f3f2f3b653629bded505","5b908faaa3a1e45d15c053357c5b1e667afd73b25b6fbc02a69ec8ac952c2195","194411253f80b6c6a3b3c1d2b0e4ca59b36d7a02baed9bc6801b955cffd4993c","6b7638d4411064011a2d2663893dcab46337510653c14cd2eeef46d18a78890d","7ba8e2af2fa4ee65072e3d23d5570a115f69b7c3d60558c32dcf94c5b90cc2e3","554a3385a1d53230e5d7f5e4e1c9136ed14a037b71a78c65372ac497b8ca715b","187b8357d36f953f825d7e47248b909bbd5fed606e6ef27defe7771ff479b1ab","a1a7e04d86b662b001af862b5b86b80438756f9d79bda4c452ccd6283dd34a58","d2860140f25a3c5db46a24c86637f1cac259f2001c11a1bf1629ca2f6ea89417","7f5f943d3fe168ad5444fcd02276166ee2e8f28f0339eeb66b83f8df0c963886","43bf64d905dfe64abab9e8c9a1a6cc186ecd431aeb78cca95a0be3e41122e1df","c5ed977337d0d900245227df63536149d2c03d631b3ad6f1ad4022be055bc8d1","97d11747e266acddca6ad52e9eebd26028741072ef4aa6a2c18775360ef14a19","667b375c3df972dfbb929cd4a68f2e0a432188da4e84ed6e439b7d5a86965ba2","a8845abe133b7d0cbe472f2bac6b8eacc3fd3f973d60e0a85509a1d1da27482a","cc471b06113168f5e03b56b39db1189e892dd5f0cd5179601b0154d01efce18c","bebac274c7788c396e105a7d3a2478edd54d498574635cce6373d99f785077fb","67df2a00ca88bc323fe45481f662f1c341000732d43dfb971e1ccd90c96b56fb","8417492f1498bf8ee48435432059e129c1c5e79dffef132fe67404a0cf7dbb70","a2ea6df37b2d96629a01aea49be4a72533c368f6ada23daab040c47c45ace97f","457d3c12d7bfad70d230fc4066e9549e5af9a409a0abfa5035d774f8e743d45e","a23fce556111b9af53859bf96fa4d7c6a586d1fdef4fb4eb938116eec89d4d61","6aafab4a3282c29e3649c4e0ef7d3acd402d280f615017210180188303844656","48a1d8372ea9f96223d5786d99a80b0ab36142bde6f56a4c622effe6972bb40e","ccfa8474f8ce6ac570bbbcc4dc965f820f4a4305bcb26710f4de914839fecf38","dfc1bb59f61907aca9666add7a9967bb08ce81a7231836f5a8bb1b1a97c121b8","c7e2e360ad2132612e3b1264ad1273abc40a800379f4cd28ce0f7c3cc3b523ef","ba29563819775e1ee3a100480425c8ef15ea4a0c0345439f3c4866480a9add53","f0ec051b2ee2f64a730fe5b4d54abd784565e0f28f9211aec0f17ccafe793d47","1de3f31a45ffa5d5f4e78f9b36267e3bac6d782a16585160fb6745d71ea7c832","85aae6a480de254e795979af20704db518174c9e93836155c4e4aad3283dddc3","3f0145c53f3ef6a6968d405c63c0bc06f4fda394fee34d1522031f3db1a730b7","e3ffa53f15adb254418eb5f2fc7f5432884d3582204f55fec354af7f2babc582","1023d75cfd1feeee2b98b923b2d65af1854d3ce288d1d90ef5cea990064edb78","cc1cb4848480ae7af922768fabaf49b0d122303719ee665940335512d2141653","33535de056ca81ab940a9fe4ecb4c3023b396ca36972974a158ce908330f224e","d9231eb48782cd7cc18d6c8881dd913d4fbbf34ed63294c7ea8fff216a2d7f1d","f99836d9df440d8ccd2ce6760bfa7a0b62e3b9a2549ad739919d8e5f264dea78","f2f74e61821590751ddaa60ab731a845b4f96a852a0fb8d3b3e1acabfdfa2d7b","bc96cb8f845fd9b5580bac191b85802bb0e5f76061332a4ffdb2463d9c1d04f9","9a51b2a194a175335c27b97f19fe72e638bec67f7e2911b72ae10cea675e18b8","f3ca9e2c684a7fd89ecad8c9ce683c5b97e6b88e50eedc603afcc0a18df22875","243e74d00a35b386302fef7abaeb4f3ef61d799eecd717e6f31fd4155e90bbf9","71ceebe5ae396b27ece2f8f8530542e1ce0ce06814493bbabdd6c078b0ecaf9e","4b1f90028695217aafd2355403f983a0665c85625a54dd7ac0e32042069a763b","bdeec248bad6be1b59f4fbfca938380032d280cc2128f3ab1311421be74c1523","e1ded8dc6138366e9d6cb0793e3c6c1beec0b255bf34e497df9982edcd12d662","0cdc731ae16dbd794f5aaf5fbd8b01c8d0cebc219270579f75a27cb43ba3db45","82ef62025beb543e023e067be6bb3e0e9b65cb8dea20777194dcfaa4acb13148","06af8398033d58448c2d5152447ab6fe8d468811a3d7cd07fc3261a3fb1e98f0","f3e091aebab74a91b938fc72680dd9ad77903268a91c34a79fd5d85093a6c7d6","c9ad199e5b9018ca49b199e94e5b385baa801996e77e157e32a4f3ef79b2629b","bc5cba759e88b649f9849869c75f46c54fef5746cfab6ec4e650d80858b0ced6","19c301830a41ffdec1303cb82bf8c5f70a1a595dfef370aaa2761cd905663927","b143ff41faefb741457414a8f3a928bc0ac9e7df82201ea4b18ff700888b9996","071fa1af571ee9fbe4aa39f2e388c497e5cea07e173221f366383edbe07a4bc4","ebc588e3f27863471bf1427940db7a829eab5216675ff3bd3ed264b88f14b98f","9bd4f4a1814763d814ecd5093b75556cddf54fd126b837fe6c0747dac98dbf34","524684dbeb5843c3b6cfbd561c95718ee9e4f2c406bac21407c54ef95aeb3524","7517efe23f51c9845b760f3e83f8ceabc2a0cb396d5b286c3fe718e55eff4175","36c5c45756d3e83d44d604312a790ce7ed4d9fa62a0f4bbe69748376b7613067","2ea5e1c7b89550494e1310263abfb553476a63f43563ae59003db588929077d0","33d77f5fb74b37838436e952e617d71c3c94be40971d6f79ce06202f3b9769f6","4c0a368eb754a7660f7c65a3f66139b2be7ab7d8e63cb07f06a8fbea40156d2e","8dd896c12ee0b0556f7ebb792a276289cba8b2904c0b87bd466ad26008a54927","e2be0b9b3a32e376d0e4853ff40192f3d403d22bdcbfbba3777a6d42d84558a9","02ec6048f2c6944c17dacd8d0f4b212c2b044687b0863744cafbdb11982d74ef","387886e49a7ecbf7b12a027140b7765425cb25c3d88e5ad67825ca3e79d51b80","a3660f14f98ccd939e677c170ec3598bc97f53b2ba4bb234f00a549afb8e457e","721dc6c90ef4a495511146760089bb2c63c83865f2d8baab7f2ca7e317e19c36","1014088630538e8ef7e7f11cce896f6e379fe9941911d43405d6e5975b5a30dd","977b205f4d12e19fb06d647786a0aba1384d7c117b6bb7d2cf3b7e69b2b2dde0","9122adb088f34833a5f5770b039ad35ade44c7ef36ffa53bfbe2a7788621f9f6","6c51258f5a2b21732cc69e4f74cea74b2d9cd68632b05f1a726025bd9c9e1cce","60e7ba326ee4a8bdd97acc146e30f6958b063af5e0041632ca6552605087b1bd","70b5f2f573dbf7eabcf023eef505cc61cf13924e8cf09cdee4708b900de5330e","706cbcc16fd97e19cdbb6cccc83eb7f8f288ef629ee62278ab1991dce5d0999e","8071f28f711747669000d9f8d6bbea45b250910342df62c4a1f8b487134e8f4d","3cb58216af03d93bd30aa30e97f0753929089aac0ca5f7af4a325b42a06180ab","1e79aa01ebc19862004ab126c2753cc3e18789d15017973bbfccada141264e0c","934558da4284aeaf07eb72c2c4d1adc42198993475777a8f6db673f214158100","8ced50bbfdf8d3dcd73a0f33d66dee70086c2431fe82d4e21661cda2e7327770","b0ede7025664fc995270023405df37c93ab5bdccd19c0f1dc1e88097903462f8","2bbf8e83a3b540e38439c20d0e9636547d96ee4a8d480357e2ed219921b03013","c3734a48bd7f30ed03df2832c1a1a4cfb0f8b26fc23f823261e81915c23a5497","dad52d00cddf894371ac625803d9ee0ac3ac9b7c62d93f88cc0676fc9b015994","bd4bf8056cdd85b161e7e24f25a485a29b44ff657585c9526a71a35e167c1a9f","0314b1541e46157e7341763dada113d169a97c00b12d675b5a7c62bce9b62802","c90b571eb560bd01a6139062c10f3f935c6ef6af190951fddb193d1436a3e45a","5f0ceec9a6dec5d5ed4aa1688be6204fc932ce18b23a8c456f8cca5feafbaaf4","9937ed40b8c06f5431245592f4eb3317135274f74e3789d903cfc20753ae1f39","d72274ee765210774425c7949c4dcc1802e44f3173b21908da9fceb9c4c0c7e5","cb0ad6d957a6271a24ae56b7555b5a8c163f32da6fc67c631e7ece4c5805f25f","0b097f05a606f094f94596e066a7f9a794ee2cdbed0d6967f696716d505a07a2","3c03601dd9470613850902033da777273b3d1a1b2361a53f449dcd9f34fb056e","6ebf4b6bd75d2195e64728fe15fd4b95d653294e0234f7cddced033e7a4ab234","3f5b0606d5e1f3e88b6a2bd409ba678c3c3ce75095461b1590b8380c6fb4bcbc","ff042fd1bb95f989329e3ac8353e7b43fda757b572739471d19a6fc0162a1dff","1f54cb281095f5f4470daa85d3d80e0d0bf9278c648f7b061da26f0505560e76","7e6f0fb42284ccc860c1fa0ac887146a5876ec571e1d8b5b205927a1b246ce47","13ef249b0d3c198ebbffeddba172819f5e375abbc6c7f45c9e6c6662164d6ca4","de3a8ea638f60268bdedc965f134b05a38b6fa2808ae4484c2739317366ba15b","e997cd150bad4b99cbc20439e0b168c69e641af20e4877187fac05f851d5c448","bf16f097930b319a70df9575d680387063d19d93d17d2c201eeecbe39cc5050c","4682d19d1634e63a4e3bdacc4690d6b1c27472e9ed6392967371df047bfc9ff0","d3677d158e5207717477791e6211971fc9eaa599d2c533d944d6b4b0f5f78a10","a4248a70e53ffaed53bdc2d9a94e7b26859ad0d1108bc6914ef79f1237ca0d8f","c7e172f6be1acfb5e820000fa9345c4b742ee1f88a0758adcede8da794a875a4","0509b21c943b30ac02745dfe7a214144993f584a196c76eff5382e7e7d0ff11f","ff4c8f0219c68f7b1c14602a9ebaa39efdf6c27d5525c4daeaba520a02ff0bc1","e9ccd8b95d2369ec17f63843847b1a05b915ab93166299ed59967cabe3d51297","baf1d7c901d272ce0d960216284cc9ada72735b82b94eba327068992054ba78e","6aaf1d4276fea47f5b8cc3377e8dbec6566a0fae137887594f7dc717bf2dab94","d3dcfb7c714aeb3b6ec49a9458944c110e384ea2459e16321505151986d102e6","e88b3ae79cc923e44a164bd5168171ac324e33485fbbbe60b0f81b6310f9b86d","2bf81dd5f3f3eaec48f20f517fc0215ada96742b886148cf11745e2612c63255","71b009847070a2d40689ae2b24f96fff9a7d3a3b697e3f0a79d32498cb13e208","215c2a6cb162e24fb3ab0eedf9efcef2f3d485cbbdd25db3ff7504f9a867ad0f","4ae5fd5381ad67d0728a54c500eeb13e2c099584a3b8e32df6fd297f71730fe4","e609bfee3c47ac7092307e67e5484606d5a0aa59bda8e528fc87646920d1cf0a","995090ca639d23b6a27da019276a21ad2c41284a4b5b6117a06cdd608720637b","a1d4cbc21fae18456823a96df0314b6116397cf7d97d8cfdd91a20af6bf9124d","38df8210d1dbed2c780f5a88b13089677cdc822d2885fadecc0069b42b63a0c9","60066a82b984f2963eb793a958133f3ece39016a259fc5f3729bcabb21267e58","092f1873e85f6e52e3baa052993f973332e8dfb2f4ebd1ab8dc816dd44688f53","6ed3c05178f9c0e04984d66c149a68c9ab263d48fc386a26ee5b5d92a1904feb","f53975eb6b56ab7dd2ee08979b4382c47ab3236a50b2b0daa09dcd9fcc5b7eed","82dbc4d078518a24eac25c5a159a575209daa355ef95e45318b27f963ab2bd45","231a88a6d0fda022591b77011387c6caad9a629e704a2a68ddabbcdb0ee0d61a","f79636cca74c608e380af44b43a328a26de2003bc67046718d77555ff6b4ef49","bd0adb418f8860441ad77cda0ec1e78b84620d949d20d234390d8e01f07985ec","03351283ea847e19b9fbfe4ca9095836d01bb2a4109495747920a63e0b1dc491","3bcaf099961af06e28653e6e18d72e14f610e5f27d7e05bf5120623bf5c46e63","35555c138620651ebd6bdda121c24d2641dbf409b146f421b5891e6411e03bc4","26ae50f5f696f813d6f1abe0d21dc18dac5dbcd9304bb33522f283a3293a6ed2","f4a04a6d3533b6b8e6520f8bc5ab9bcd418aeb51a664bba83031a7f6d58abd22","b7c2a1941044471e255edcb43bc5d8b2fc77f463c402919c8e729f3d6389a442","3dc82d19adccb68d2710b273121e7eed34e6bffe4cf66be98e1d0193d769cd2e","7ade6a7d0f11ec9c4ae11ec5038815139927ac010e8ec816914db493cdfcd8f1","62ff0f0a277033321d85b40f5aa9ad4816e817a97effbda24de192fd36eee0d2","c57ca0683225570c0df14ec368d6b395a9b1dd0db1b3822ae65c680c141cfb63","fb448a22e3588f419ee6b532025cf05ea754c86b5f904f59b8ea45f552d1c68e","12ffc3bbec69db96f99c095f2833551e1780dd5504cb5d3bb6eecb9bff262495","6c1add84fd02baf2ef652e54da4dd96d677baf4155a0fd60769006d95c613afe","e6b992e82e2678d50a336fbc49e399be9b03e60204f332ff60132f339be97656","2f503c2876710e57ba7e854e87f96c65dd9e6f439667829c42e06dff44fc0811","c5a01ccc880af048df9be88d61df4fb8a6c426863a27c1c93d3e8855f81299d1","2c7b51448f6d9eebcd8edfcccf68f1af2858228f59d1126bb427ff9c278f1d9a","7e737d88300901c09daffa32767bb1bc9a7e3486ff6f52139d4f61411f7e82cb","66c5ab5faaed80b7e94be10910395dd09b41dfed79ed6d397da7e0ab18033ac1","d3e2930ef7a790445244d7696a85e54908eff6823321fc285be5c7b7928a6d65","0ce74e5db156f561e9090b82211d4601a0f85319a94164bf39158482daed8e38","33f6e5dda79fecf0ebe5dc1e50123afe19a3f364a07c65dbf1bdd104d47650be","b59841a8d34c90a177c11536e8a3575f4fac3d755bca05f7aaaf4f177b0aad17","4e703a897a1161c6dd322bc5c0229b49300fd7d6967764f442f729fab46987f5","b5d328d159caf8c2d11ff860a355d05ecdf6df89dc5a02c302031d1e55ccfc7a","c0ded5b89a431ad2ddb2144f80bd3df716bb7949ddf247e40c990620bd7fe68d","f828188644f946330babcb3970146e742c5f1a0c9f56b09e350869abcde0624a","b746b4afb67ed8446fadc337323fee1c6ec4265ce26a55b56f4f74a17e660f3b","656a7090b788031a7673a305c67342bae8e0a4b010554e1327250e2f250c0646","558286eef53f6a59376b488cef6bb9ffff8d2dcb233fbc20fe0f2491f2abe421","d3b594bfca27ccf6a80ae254f81d89575c2a5dcafb64e7cbbaf08e29ba9c5bb0","1405ee351b42d715615a99043171862628b464e0f630e2291d44af59571b4a83","0cf2a4c654627b1ef726d56c131256d03b885dcc3944ecd8642f3b1fadd96019","d37b95e6eed4632071ac134bcba93c030304e66f8dd17da70722d857c92b4d32","e29314bddae673beeeec180f4bfa35b36ff0a3d8a9b7a92e46bed3f693f0641e","2bfc4f5e2b421fa165d75a17c9bec1c8957f3e6e901f59959b9e2752075e21ca","37a14ec06426843c015949e8ab430d3b16b79200a2aa2c7542b1197d99e7ca2e","13f363259bba9354803e9e7e50249e3ffeb099bbaa98813e476394c007e722f3","2a039007940f51b15424b6598135b072ecdc437a4753925d65e473ff9f759faa","b19c1178ea6260f89a41d95bc01587c34ac4f1829e0569dbc06a6124ee3d6f23","275e826ed545776cca0642b21cd1d275a45663577205765620db26f3c5f9f2b4","e66a3137c139de916d74e8974538aa95bc6c7ef224530b08211740322174c3f0","3a2e3d04330defce0d8523f571b12ed2cb4e3c1a922621ab03c94209e6059cd6","15390b3d389e1368229c8326725930f4ac6db62cdf7eed742b6a65f22f34c87d","668657e94f6ec3aed6e0791d0b20e1ccb174db16869cee0dafa8215d2f35ae34","145d61b299d41a83650422a70dcb97f40d0318cea5ed77cd7a51c73fb6cc4497","03ea4add35ff3a32f64c50d1c848f01ea2eb289a6647d980fa51968ed7d01f97","7c444b83fac42b5889f03275d61e9a2f77463126f0bc3c7179583b62bbab1e1d","361cb5719b0006ee0423aaf3d0ddcabfc13b6d32f2d293d003e95d0f807e9dc9","f8b80aadadb4825643bfe1b1c8a7521a17681e6c9ac76e7c105f45e07d804cfd","d3d99a1e733944eaaa3f8852f0bd3db610ec9f8267d4ea2d41342fda8d1d7dc8","afd8ae961f4fa1f3eccccaa020b508a3ee80755acbd0b182da421b07eedc20da","233759b612f2b3840ed92c3e6ff79f91bf86c3a4c7f2f7b4bc5a54c8fcdb98ba","7e17647277b795261f2c656540cea09b7650e875e6c07f42f2356bdab0c49482","d83f0ddc8866555747135ab57faa30c2d6078e63d5cec210f9ec9906325b6d8f","2663fdb52f95171d8c0385d055c19ffae01ddfa070f92f5d9805209eb9863240","567b410ff6dd17df981bed809ecb3de69a85965db1aa36f38bac5b7cab53956c","ba420ce7a897cfa1aa22eb53265f8c51d45b4abacf2ebdaf4dafb452b484bdd6","587c2409213a3937ee2396839f5af2e24f5e83b74db51362d57a894d2f131771","596661bb45c8a692e1f4b8dbf56b21f6f3d44bc747aefcfa6ebcfcf0f3ef383f","98a3973d72d7c57e87dac542fe606035a79d9c230da6c8817d44f6ceeb22a2a5","ce007ecfe7ed6ac9868bd658d9d8a73b3e6db420c8fd4e123e51d619222bd28c","97ee6fe52581979aa229b60391a38f73748f595ac918b97848ace9ebf6a7c8cb","3b15c7aecd2b2fe5554212f91b5bcf7f372708b7bca7ba9ec34501e901232fc1","c46976c58690c948d74cc0c0005a53bda5fdf75a1f243cba578465fea2e80880","856eddf42f955c08e631be20ebaf2f723f584aeffd35e47936bed647ab6230ce","73c8866109787940eb834bbd77567f1196c6fffadf6dd8e4331b436161d8ce27","57601f010e0a451152dc016affea61dcb98d48276d3a4376ca363b3ce856fecb","357cd18d40a81df0260dff2327d38d24d682ec0334289717118d6efaa023bfe3","45b9300806b116819dad0d45c458b1f36806ef8473d23d8a70469c9d53ee6bf5","0a76d10a670a6ef31982cb9cfed7958dd18776b34e9802ede8cfb64930342ad1","8d6546ba0356cf2343defe953157e2a6a0316ced9075fcfa944dc6b9d828f316","4d70ab826dfb5a92dbe012c4400a6052901e4ca465fafe08f282a0ec55144e36","8b562963e3bc38daaf7062b746b735c26149a6729c7980dc4fb98de1d28da62d","ac687ffd92ff914767d01611f15cc81310af49c7138951612141125709491a36","ac222e84fb47611bbd8bfd34bfd4f3c8bc49675b8f541599981d7dc5c6f3eb3a","3de18c45689797aff3e2b6494814ab5a155a266cd7b8652aa46aa5be3dd33d25","186b2873866dedd0fd2b2f135904f3d0e698556307cc549102296f9f03064056","f2282b1f782f159bfd036c6472c88c9befc801c6bec1f156f612c60fcb2c4c13","eee7c3423c30ca4270d138970bf8a2792aa125438a26f0b142f3674bd0e3db18","0c2bd5c247ed2b6c6602097945a1ccabf2b15bc0a6150621255405e4a5bd3bde","56b81d556fcb93af2ffa9fafe7367c382793806b2a27543a01130d6586293385","fb135a17ca1d674c41f3fd9d167798aea73c34dfeb5b2a8f4da91a926bd7734f","cc6e0b7bdb742aef818a6a5cb79ccf7136dd10c4271f4eefeb6c51eda01c9fb8","f44f5876dde16368c52fc22da03c5b03988046ee6d3bf0873dbc046b2016333c","386a156c9c1d150436580fecd4295cf14d7152188271bbf06fcc8496eb57fcb1","1ead5700c70257730d9b7fca8ce1f3ef348ceb27bb707043017c40cd604202ed","8cd342a1fa9391082f2646b93d011d6c73102815bdd39be8b4ec68ce8f88c65a","861d815789de6cd36e37a74ca155430e976c9e933c74859be326c2fa94ec059e","0cf5f92f5b1969db6ad8bc1572063b747a53d27f2202d74faa0fc56ff18fa75d","11838106bb30fd26f58f01f70cd8ffa356fedd8222ca89c0b34a4cdc39396715","89c34f5147f2e7666ac8ca0fdb8cbf1b4f9c8cad4a2786db5fb57431fa278960","c9e1ed3822ea64263669b5f6a06315d82713943167689fc084c593dab3fb4244","261f1aad20ce390170012ba53595cd6c86bd7a207fb1fb2b76cb5457bc1a264e","9f0be302a14515dd32b2924cbbe363fd2474f611c0e4531992f0016320c88517","1a7ecec7533fd9ef8e1bcafa265a062e0e4d54766a9bf97065291fc1dacc5926","193fe1a78000a3e0d7dac7b3b30b670138e020cc92ed256036457a72698b89ce","bb35cb2096bf977dc74c4884e765e1723936232e301bdd0730d0661b1ea35cd8","ed4dfa3da1148b96d868c31f94a984ee883a8c4e7756c442d7c22934035a2a27","28963518daabdf19abbfbfe55bbe3330cf6f6929565d8fd9e31cd689a497b269","6e7d71726e0b1e6b7599ac42630b3817af2d9ce8c1f84406cd042ea33902eaaa","7929f8d7cfba3429899abd008c6931f5942b583996fb9ed3f463fb525b132959","9e5dd59482dd2a602a129722c597467833079f63426804409c2eed2ff0f18b0e","62f3c347916edb15620ff49ea470aadb66b297d7aa927eddf6f185f38e8f69a8","6d7d181c60c9868d88f3879e24198c165e6ac5b2e5c318c247bebd05efd41d64","3177f2e4d3eae369e69f4f1a5f6c55b2d4a44960352baf7e0af142ca066aac13","a7aca314e6faf0fad364952743bcc11102259292baabb5b7d42627126c6b7ea0","052907c2d23a187bccbfbe8c3c16d04d5841e0a065a85f0da806d36e77d2fbc6","9d1f277cf4219e1b9994a8b3dffa4be6acca5dedd7158c429f60ef181a6c56e0","ead9caf5d53fb89355e9c89a992ae0a5c748b8e48a4fbebbe60d0c17717d6456","8ff71d9d368977205a7a33b7a0bfc121ab81cdbf6b0264c28ad0ad566fefe07c","11d892dcc80c7c3dafa9e4443d3255b05e95ae564fe7400bf60ee9603f72a086","dcb5a5300313c080edbc8f8ecfca26eaf5a6b88ef7d57d31f3d43814a54fca45","b59dfd88b662e7bd2eddf3aca7455802ff63f9e85231e811e5bfdc0ccff9f6e4","9b0c98c986c10596e13b48ec526465938ce1bb3e28eba9b03755e9fb591866f2","2be197db9d1b39c9a2554460c0094d628ccb493244bcf77e249b03ec52f26ea8","ee1b0e8078857263a3dbfca0cd1693f5ebc4ff3b1f4e2d46fd73259428ba0b10","51edd9f80f8704964e3a69b1df366e72b8c57b05354e67b2b3c0138f6dd5ddef","4bd1bf9b4c77313c158a5952f5646b156e40b65207dde2386f87f65063d76625","be7b942edccdaf43d5bf3beac24a8bbf69ae7674a2488755c0a98e95f5e66d26","dd301c6b3baef501b93f6c42ef0f4208861124ef39dd543a86282de6947eb367","2014fa744a2e4fac921b4c6ed1565ecfd6ef3ab233397545797d39b28e19e6df","1d0323b5f10640dd23eec0dc474880f906d55129100b478af2cbb52cf10d3483","813a36498c51f3659af7e589cf67b88296cc4b5b5daf0912db950c6a51b3258b","0254c742c6447f67b421ef6fb85143eed6120718bf733b24f0897942910a692d","58ace5ee969d5d01719dcc9d8dd9b3b70959e3f4979afc7d49e1eca6d672cf15","9ce7f93638577d467f2db0dd873d4f021e35651f48f56d803e49a543e2cce1d1","b0eab80674a16d8f07b44b19bf95cffee5cc98187bea3bb7bca134af2b7f267a","3a5907f5bd6815ca808cc811f87102c6233e718db29c6ad1e02df424ba90fca5","b635a3b6bde65e03071c796311e03490ad77cadc149f7c8d6132866fff256fd9","a10d85e11b099e044b946568698d89933f192213441997d2959116f194b3e928","da5227a4ae250f18d27652de0c6eb291237dd0210098ca7eecb64017a1f7fcfa","46d59b6b7b4dfdbf69554221bb8b246c15911ac2b4360a374cc971edd67d6d11","325d97e716683a4e169e86ddb0a13a2d8d5887943c861cba20a4b6cefa51bad9","0e171cdc021517381a96f2beb14f062367e59b03c2db1704622ff335b823a224","ea4c44fa2f5a8afd67fb8f29a07dccc10734ecf2db24f93ab778dbbba14ad990","86389e2a47b6d3fd8756b9691abdd71a34a421f77443db09493073b1d396ede3","94cfe4c337518e0f290854a03d3e45c4c9d6676e0db74b7da1cc2b2f418c2a36","48469ec0659238d67ad2e1f1ab47d1090e569443e2f1e21848e58c3ddcb39be8","535eae41076f36df8474ec6a5b4da8ad735795aeb21d05da0575742daefb6ccf","6ca46af1cb26bbddce7e94de3bc41f8f2c16a948627d53ae857573817523a6ee","079663018e05e3da7903e39537f3b4c244689dcde5a4cd9d64d4b278cc903ef7","724965ccbd821597f2e5e64985a2a4d50cccbfb66fddbc4ed7015deebba55258","52f90cee72401b39108c15ccf64967499db06ad4a6cf1188651755a00689fda8","a43acfbe19a4a425fb334bdbe9e3399f53d62d78eea8d13d2e22c78788370471","35debec4dea8e396a03bd55e9c0bee699ae8a521163a3ab6057c4b48b605b14d","8af05e2e023fd003bd83de9d36b2b198470002e03509b74d5ee2378bb4c3b986","291db49f3dabc412b42d589a20bb166ce875845fd04c26222d34fc054726cb09","75cfc41e417c6b25099ca2a149682869799d529cf0a6c29f152bd4247dce835e","ab1ae4f5723c93cf8095d7e4340c1aa800fa519f21013ec5de52f0573cf6b76e","817232f9babbf10240e7c62904d971f04807d78c067cbc584d6ecf4c1e9131e5","f5f9e97743c35eb7e6f24c29da9878fb3cf9a991531a1998fe7bb7d46ce5a14d","20864556baa9c5abaab32ea552266ad84a44d0427256df8e5136e21e73954cdd","dd7a01e057949f38fe1f76d6aaebf8b1faa9c28b39894a74491f3ca501fccac2","bd18c30916f31831e36350e9508e396669c83e56c0305cd229b7315da72a6c88","288915e966a63ed244cd6fd0d6ce447ae559642136364a3cf3f5d0544aa06294","37b6808e3dfb023c69ac1010bac314c48db5031a839e03ed5685e63cdbe29ffc","c6e611599a0f8eadec3dad5190bc45fbcd75c7b145ab5b9982e28d4c3dc26ce8","bcb94cceb8d0af72c969d4b3b261be841ac1f7782b7b23c85b7b246a71e4bbef","262c9c4df57df508cdefbf0d6abf5f870ce13519181d5c63d368783c6bc7fa60","b62454297f81b842f48e17f892bb3d5fd71c7c5304a2cc2005d9618bf15b2962","f3b975cf9a0aca377c676128b05fc82ae69b0c89b41e478551a18f2e88bd8fd3","110e15b8d83c353bf8370cafa30142057b4efcf1b4b1297941ed9165697123a5","339f580cdd9659dbe436185f3ee0f38de09a6fcc80e8898c1b07bdb621123b39","78e53200bc80c36eb964ab379ed076d807a30a305aaffec8d523f8c18fd975aa","4baa2fa62d519a25784bf0f5451d6a893477e4401990d3dd73324cbf2da8ea13","6600d80bdffef7cf7bc42b3d5fff6835e9edd4e00ceef34fd7e96407f5ead553","2762d9f778bac474434b63b7ef9efe6aabb385b300c72d2b891f8458274028e4","4e449ee3645b61601910e0572e55f543068ae037481e7debbfcd1a4bacd6d6f0","bdbf16d30196802ed6bb1c6cccc03af96adbe170a3a0543f6f3843256f6a8740","f394e2119a6afd3f1e5738d2d5f38d37acfffab55ba4578829107c71c3f7e254","bfe1f74b29cc147fb51cf4e12be28bf047a116267522dc19b95a66d7ff3d0f46","4e9eb1ca8dcde48ebf0d438f0d79668cb1d0dd493681b61660d5880bdb7c649f","44a3ecccbf2d32610bdd94e03ed9e9159605c4afc6b9f64c1671f00d4d5d8b98","3ab83e2d2c8d63f8654cd5d9f54e2731e455ed8e50eed773f4d30ac153c79e1f","ef399513d4d7f4df95e692db9752c87417242c9b713d84ea6d5e37c021374e61","f96cb24059a2a4a8a9d4ea8a24cbf224f47dbd8395e3099354ae63192e804534","aeffb3b3e72e44924f7563ca5b42c1535d48014a67fc22c30454c7c758e455ad","e6bd70108d7218db2cb1cc84c2842db957713edf01d44e856de272442b20a6d5","d7f2e4b5dfe774bc69708e6dac4b7a7409d262f125f7eb2b4c339c9f7e09f665","6cf52462cc66d7c8950b6a667a9a1a375b9da1dcb96de98135b554759509a15c","68c8f1f26e9b350af0c58c5a154249528d19020a615634dfba152dc619117a15","347cb1592209220d047dd0167eb186bbd87af339d48a8f43feab4c1f4733d3b7","03e45d24d7d10d8879adf6f419781dc7cee061aa9fc56fc5d8cea99f69f944b2","590d19bdf3dbe9d7027f83d7e0fc4d22b545ec853cdbb44230fc9c3a292daf39","d8ab25e2cb840831f89df0f6cc8e8487445bf73b1b79f03a251fe33931ba6fea","5719c288fffe36847bbe0473e8ce01b3b94c433481d5200d88b182ab5ec986f0","1ca517f4c3eaa1d410f659d8e04a18d9fe3339d892eaf3aff61109021ce7b915","d31d4bd67a41038d85e237b2e9e56ecdfe311f1d52e9faa7bb9cc2be6f95ed0a","b18673a3e0fe929e26bc6d2fb155a425b084ad0aa6f0059253065ce0e963d9ec","9062911d63c993ac801a73ec66530c80375eebcb1d51bfcda58d71796ce91876","fcdfd65fc0f8afa094125129d05616ec1140cb49b16dc9b9cc7b12969cf11bf0","827b4ef2b46288fdd7277f3b65589fe695512764b3db9e96ba1864c3c4a6c110","64c1b74782fc519501f437bcee5c8909ab607eabb35f5823f56df1a3a70fd16e","4239e7b36e0f2a6dcdba5617316464dbb83e2f39bdaf2dec2fdfcfbcf84d4b28","b297280b2168457563358d7f8e7b2e9288ab319a419fe256a447c533a5b0b5b9","98fc06aa93d0df9299ca466ac6fb46d3926d55b1f8b732dcfbace9a5fc427172","5f43eb04aac142480926fb8b9356944a8016e78cd1c023542fddaf03d2ca7e4c","b1d4c48caa22fc68c9ff911dcb976e8d540ba34b5d8ec20f54f5fa81991fc35c","ef83b638d9a815b080e69587e415b2e8c52bb193ef3c94628a9c6c90649c4f92","6a5cfe87ae99a2788cdb9daac83d3868b14ca74f4f0003a19be0e8713722df0d","5b68a93f1fad9cde09fc52af237a2e876c517780deede970a8d9f866c0815ef7","b0c720edab23aac92e04bde0c882a1864e6ec2d4be14f2e17b0477bec9fb03a2","a5e5ebb2c9aae5f7bcc64cbff3dfa3888c7614dfda3342430d76b618a2bbdb88","a965e4c66c6bfaa03fd40e2ca88d44bddd53229a4946450b4bdad66b82cdca47","3a4f787a1d16af690a8f6ef406e4cfe353d4b4a800e0e0ea6d54873f80bd92ce","f36ea3b30c5e4a17491352e7d3dad2cf3eacce97abb768f003e0d28b009d4d77","4a582f276d295c41c84e9b1667cea7457a4d5ba51940859b7d9059830dd7ebf0","0ba76b7044987da20bb78cc548abc7e086b8e7bac8c3633a01288c32b6928498","8d80bdd8dd06512fd6665b622a1502028d1478e8051ab3d4d735df59833b48f7","ae87f04823e1c42239d41bdf2118aec9b07bdf7a22b7a2c7c2b8904dd7220b32","bb3c4367cc1e488039847b02a937d2c35e7047f8f933988a68d27044b9df1208","354e87be5493d099535e36c7c0ff2ec4952480074739b856c9950ce153d8c068","b9311fa57feaa31b835afccacf74481bf8637d06c3308c1ec0fddfff091caab0","84b5add42597d46b76aacdaab45ab370a144ef0d1afe35af516875594e98d8da","56c99e4150858de7d1f936cecf076464146d6987e8539462afcd5711d7923180","ab105b4c7da38580f41f80a000ea9db655be91f82ee2aae6b7cac2418b979bb2","fd6584cc66d15ef4201b4ba57a177b4dc44957c675d29d8d9ff4bffd80a57705","1b7b0d4218e52c22e6329d1d2190f082b1c0799780b0badfb477e9765d62c3d2","35d708594c5c398547977706e7cbf3084763e88d39ce9a021c4e9509d618e024","f6f1abdf60aa688fba21b0bb995ee612f2e0af2fa91dc806d952b377a980001e","3e73c79ebcebfa602a64e101c696b357e472de5468897f4e4458a8ffe2388f30","fbc5a14a83196442dc8ee9858b8531e6c6ae6e6773564984c0223fd8ce89a975","acaecf18e1c838103197a625a8d3370261870eafc727c049808c696bdde18603","e2a656d4254199261d0a87f6da7ead6de9565390aa457bb0e2100712687fce86","021305a50fd57325033d0a80011585bb6d9b5af5321678e99998a9e4b440b6df","90a88baa8e99b092eea6cc4cb207816f0328790ab4910a23ec3717a5a8411bf1","11f4807a9ae4d5df8ee1cc3907adbee10a758115ed2e74f10d13c639497c2ab3","5db61f66e6f27f2e6352c8dc41d9b7ac07533e0b9e5591058363c9a42ad11cba","883f5a2afdc09a0d0e31f85b87333e8dc4671f7037745dce9888d2e02562b7cd","7bf867c9049aaa344a5fc8eb0e15242112ef6f5afe66172d2731039d658c96af","4d4f0f50887db2c5ff45d7c7f815b4df76c58747d2063198c98227f9d2afa579","d6084030596a75c0585d7a59e3b9456923264d0f59c124222bf51b7da0050bc2","fa13f70ae6ecfb7ef906e3fa96e2f9834ed2d5c5d4d4abbf56840332ec862290","7e98523ff61b69b8faaf61f96e9d56d418a189b6e1ecd4453b91b624f76e7c1e","5700f754bdff86417ba1c468ff2ee844620014c4d74289cf2a4d71636452abf8","2ba43da3a41c3fdac800e24120e3adb596a972b742cc5a670f8ec0bfa2fbeb7e","fc3aaf30d9ba17b42e9d4189fe2cfa9250ec5dcecb57322cd9f661b418aee7b3","5062cb0da8c5a9ad5619700f223432606bfadb500ab79485ea38938b3fc3fbef","e820241e747730a766213c9521a14e85f093e8fc1fa80b1844e78116eda95697","2ee7d7a80d797d3c86de67168b283e82f60627eb3c591e16e38e75cb0d7565e7","e714149a30f15622365989ae4bcb076c585a5cd557c829eb2f6e3e39ef83c8ae","dbafaf61c147c5054def5c06857d5670ad7b75298591c2d995fa7af0bb6513a2","90d42edb3144ecb8e55e3685dbdbffe90da6adbb779e8cd68471701eceb4ffbd","4e4121f88e0e31ec2d89c211ceee20ef363a71a67a5fb8e6df29e5aa1c9bbfd7","eb3bf0bf35c8a783928ff1df83d84f0178db74c0f073201748ac79b469400c7a","6a72fe1501b79fe23b5390255e7e07144e6721dc59cfac4e52f91c20fd9c066b","8e63894d8923ee297bbf10425858fae2ff837457ae436fa43354dfa7f8c01fa9","09d2abbad2d1fd85e9b0b46fa1d36a6f1c9b715142c297b9aed792c773f9f238","72ed25a50b9e646a03975d26954fc768d5e0db5f4acb5515581b02a136f7cf10","9183034e0f1a7aab5cb576e35bb1992f3a47f658682eb4ba856293ad377c3c01","d328c3ff9bb77ff7ce76ce00e6b55fc85f90305414b5ab7834e266af557e7916","7595504d92d1735f93ab1b85ff618ad2960307b1c481059ee46cbeb7929aa0ef","848211efac4f63559f408314ff203db45f3591cbe8df13636598bead040a2f2e","e0110784dab43a80f2a8404f9b1ac0f3db03260bf19b9b1bee4ff3e3d2bc8a0c","9d0467b12d8875b860b943c981db6c51669052ff1289eddc20d5521a8ed96831","a29ef6960d7b0d5375dc1eb4ee82b84c6b1bc8192e996b8216cc06b091beadb1","6f47ba26a80f817984fb64a7392e1786f33acd22225300209acc578805675abb","ea9b91fca513a3ba03b97613997f747c498ac8455d7e50318c22fa1466db31a0","88eff7152c0cf0202de9ac0ffae7e7a1f477584ff55c11cdab4240a4971f5839","af3d03ee825f655e4e196aefa0d9a8b31efa589c4bd483a52ee63f63d0856da5","8fcedb542865fe256486916692a34b78bd56674d2f6d59e0953fbc0aa1732816","cff4841ff4326c8db95807840f0b85ab9bab1c80a200923ef7fc3873447845d8","752ee9c668eb5fca0cd09db197da3d7c55b40f6d3e7bbd278905f94723404665","c513a02200b7dcb6f1e953d010bc4830c917d06c082b78867933824fed16d72a","a64e3c9c2be65d07e3df374c68ac43e9b2e9dd98ec5e6a86ccc9f1396064e508","b058248eba7965cd245de088362da66704e0739a61f38b95b76eb4d4e80af0fe","b13e4cacad6970795f7ea981fc122b899c723800c3befac68f947d25ca53ddbb","0173415df175bb87d1df61c5bd608ffbda9d2549de276d288b7638703f85b235","efd97368c430b773d706a88f6e0055ce146d0b2f4623b4626baba4e7c692f052","e1ea2adfe174943252faf314d325fce5f09ec84589e4586f5a2b89a031487aad","79621a93bbb656b6f13c108a922bee72a2bc3db62d56c6e6713e1c70bae2c04a","2fc3ba6f581bd0277b72a9f5eac653070eb8e3b891a40bc80353dc62e9b6994f","f6e7772d7e641fd742d76c7c2e4b6ab934ed64f4e14c9fba94381c5424217fec","27fdb69dd306abb63ce0c698cac5190be2818230b548e2e9ffa06b2415d8e76f","aaadf9bd7e314086079e7d81193821a177bf3f7a4a220ab192e993c39d3725dc","1ae7988092a8e393087e1aef0833d844829d92ff0ab34c9a6a17742d76b86f5b","4811999e37a9e6ffb63f4974a0085984a3512ed53372e7968ab8b7ceb13afe22","b53266ffb4cfac56e0dfbb7a5742b3516e0132ddea32d934b25f57d3e0afffbe","7c1a34f17e4080103a2d15fc19c7823485fabfc2418bb674db55a3eb9c0b291e","74a27474b0c74999606681e1f266281264bb039b8fde4c7ff6cf4c8254ae6e22","adb641236c1a8b0bfd9c2881ae73db4534528090ad03f45af2955ac56f62084d","e940b96eda43aba9241370fc47e807f9f47b004c02ea8808bfd25d901634808b","9ac77aa45569b6517f2425d380b16b4b4da5128d70768594b07b70b3b605824a","2cf0ce8f3f852c25c6f5a275bae33135eac2a93ce3ebd4ef88d3fa10345a6cb4","4d8f50c19a738e7d1b92b1765359988d8175bcca08f83fe5af2153f956c6613e","707a96f53493ad2b85bebd74cc98fc386ce69e36400dc79ab3f39e32abfeb035","c0a43d4cd112b2e178cbccb78212b25d0c79a18ee355331d0786cce69933153c","62d25a2195e2a57bea90457c389960d7aa8b629931a07d8bf8622539dd557464","16e59ae32efd7e9558d65509f7e1d97194ba10b470c7778375d2577ca7c3ba93","24d74d015145660eb7c932f0a2db1ccf402d04c6b83c369b44791954be6b8296","1e83c23f0c406fe120762b6b759d7b234e4bc0f174aa927e92c5abaa382e9ddf","ea671ce5902bf27024ee755c9a01229e01af5e21a16e5c2c3075170d6447e3e4","069edd80fa0cbd44ee424f0f77a9681de27e85728219a10ba5c32b0182b03ee4","dc19157bd1af0b0df40becfbb079136c3d95113793e8836343eddd52f26c433c","70dd1f8924642e766a29af0b07fe41c96fbd75ca0ce3751400d56b9df1e9404b","65ba4d1d20328442047cd7e5b73d5ee7d26638fb4437bef9323a41f8742385f8","0fff634eac27687dee929c3ef42137b815ca359b3756a4c809f5976b44282f92","3e7ca73c4c120d45e293775d4517ffdfb4221eb412ea076daff0e8ac56ef1208","f72c4ee6e4b3f1d947be76c4f04b0b1cd37f252ae1c04308f60f333221085941","de3608c40d148ea7da2f4c84124fe3c7b9bc19d564fe4db02d091092c150c260","6b798ca3bc9bca42db939bd4a3eeb00208fd6e625ee677c81101d6dd817e06d7","decb7ea1274bd7a3f072bd38451fb53bff25da52ba6e7467aa720b49ae6e55cc","b70487a0c4706b47bf1604d5279b2be570c26ab77a07023128f6a35214990ae7","904f733a34eae8b9a20196d87863a909ae2a7ee0ca7c0d4399453e114f4c58d9","4de5fe056608130e35122903ac2c21f9d5fe8b6042fe2ce233841f96b8ee9db9","de0be815b3fd7fbaf7e3136d358a17768321acf21502307023f5b985d06276dc","ec8d29d0fb6e004e6ff0886424d42a4057c5761454f2d708b226a0fd1df72ec3","eeb26d2f9f859f406bb2b5016ae91cf952c9966421f4d3086cf42d835aa98141","4ed2d7812ac91000342f501f490eb7dda4febe1a002529e0b88ed8ca31354543","25b83925ab90ceffaeafb256d999fa53a8395222375136c77f043cfb0e8fdf06","152874304df58bb03fecdc761ca01aa2d7ca39d069efc5bcc84faa426eb7414f","72ff707ad81c96427ee75e6207c9e48949d14a75f38736c417e5f248c30e73f9","36d94606fda7c4ebe8037ce53673a2da70d25958a84d9039b4d1496298742320","39ee6d28341ada3d0c61fec0a6934fd1dfca1b92c9aacfecfb580ef73c19ea55","cace3f58b3e55f52da92087531f808f557ddd0cd5ed602476b44df832eb4ee00","b4bef044d9a564d20faad8ea18ea1c7cd1959b07e74032194367481d846885a8","09f93981ba6ccdd550bfb7212776390e743144cc526a796eba5935bdb65cae48","5f20e400f60b564dcf8aca65d747c6fbad4d55ec263ed279e1d4d0915a7c0731","4fd8715f7d5d6657927bd55a2a439822248b8bc646482f1c5dd113348495f34b","0486d61214bfd8aab36de3df518e461c0d0fcbd95ea2c879197673a3605dfd7d","d1a26c2dc16dd15eeded6b92f5bd966a59521bace84bd2c1934f8556b36dbd18","22c09704f919ba87ea860f73e22cc3b47ca6b32526b5b4a4a7f7de5a2df85d6c","24e4b723a926e2979b5811c11d9cab8a71e45ebf4204618456ea283a50cebecf","541eef9962766ebbaab6088a9231b3aec06b530b684b0fe475b82c4ee22848ef","fda9f21f39b78d15bde8da83c1c695bc465b4e7e1ad03fd1159bdf310c4a54af","63f33be7a942d9cc4025b8f1da2f713def3e9a72ab87338c48c1ea23b31b8c5a","edf09151baf807f058b3bd75e5eca42c3399ba4dfe37e80dbe925a4910e5fd37","b132a11d19f4c7d3b635dbebd84dd6a46cceeada9ee40243448eb5fb47f4762b","3e62b86c469423dfadb85c399f398dec3baf6f4fcbf738a533f9fe09b6f2e554","d072aae5591bebc25b4dc528f5d37998941ccb6aae6a55f6c96cdb23fe6c4d8a","389e4d7d32d0609930ae8e9965cb3ce275b0b134aab570d8aa30a99432d5fae1","99a1dac6732d51c07e9b1dbe1f16a1b0e1f657b3901cb3b6c9ffa845f5ac1d7c","d971bf18530523d7ee2cd61cfafc82b04fc299f215981444ec269e5b400dd629","9a1f31c6dbed7814e80b0712376bbbd5040fadd80303aba63295c4a18d6da26a","1ff4239ff3cba3b412b8ad92299638588b21414550a45faf559181999f3cf9d7","d78c1d69d650b88af703595b74636168507fcd90a74c3540d9984a7293dc18c8","f193475e373999a5d584ca3bc039a5a6ba667c9d5b95e983dde4889346036361","e14753a6b5f132a10b0f46213e2c2b2fd7af8f4070609386ca9ecd8f32fb448f","4dcd08f283bc45830be063f2287375a2f1e150108afcfb87ae080618fe87f732","41a8fb05da64a24e9e7e3511bc59ca06b6881bd8016805137b28687570611d9f","218e9f61d5767d8a0e3e1fca760c2cc296ec78a5f9d02c6d2387b189f318dd3e","1c482aa380471d2eaa6fe7e783bddbc930503cd3a51f5a0da62566833e86341e","ecbd8505a39ad1915740b1e9d90afc199cd1f726aaa46eea510339a69d324c47","18289326cd42931180a72baf6d02271b4e0f16db5bd22e5e1e8b1227f37fa203","71296a6f8d735672dd245371b922f22b40f21f0622dee1f6f05355e871f9c046","56ed64aed0df2669f8a36a07672ba6a7aeb984b972bfc4683778c89c9a1f764b","f929a55c352013f2cba5fe40a7fd26724f92a823c22508134c9aae6d1fb1042d","56f7ba704dccdebc03590cc3c2aa4b70ebd76ca37bc3ade1bce85560ec25c29c","ae67d57dfb4d81ee78a5b4b8a8782b49c7f2dc0818135c34b7c4de3207aab058","af5032d9e9c0002be740600236facbed5e34990b3344f118f0d1fb17ca71bfbd","98b29cee0ba1aae430b932c054cde01f2e3e47d5d4055c727c40c53862ae47b7","d9129d681d570bbec26efbc471cad127ea8dce2c0881a0110437e05e476515a4","3636d42108e6ffc1fbfa4e77a05b6923f9c3b1d463bec6bf913ae291744cc5ab","0867db50d649ae0aadf19aa043310a12faea75846a08e2333ba064569c4dfa45","941c00bb554296febd2680f913c213684fcea5fb74421696b1b582af196701a6","21373752e5168ef3abc6075e946382124a7effaac9c2d5fe2aca90f3c76a7de0","976ee6c69442bb5b8028cbe9f0ed09dd5463fec2c3196caccb0c902d747bd66d","0bf1230cb67ee1a99c23d295265e7efd97f84a32342e1c646205150a67f1bd89","949f3d27dd39635a32120e8ba19d3c3b8284243596b5d0e1d9b3ca6659913758","bbd98251739637c3c8024d4bff2c756e59f5763a976e7dce857eb721f100570a","d97af3ed462c9fea2bb53430070ebe8976362742a32265fb0452eac7710ffb54","f831e5ca27a1173af56d42c923eaee1a43e6f8a82fc3296c78ec10d8884c9447","ec9f265f4ab506e272492908b120c2373a4458e6f25311c761aa42933386453c","bcf25c60902d86e6f7542f0757ad3e79353a2878dac672673f335c0aa77126b7","133073368a124dc94e36ebfe4c467d28675d97d4494cc219eff57935715d2cf2","e215a5f57680a10eb90e6b036bb14d7b8717c4646672490f9254da22974a78a5","63d667b2ebf6317913de1dade61b188455bb7672d59575d38f28ddcd2e4d519d","392d8d7291e262b9017b4441466f44b05057ba586ed3d82218e441589bd4bfc7","dae8a30cc46be8dfaf2a77bd7f3698006b64d461b56f43d141869fa9dc3e3f03","c900e11e339efb754f3f8bf6b32b0bd049bfb73f8410bd433fbd8cd592bc1d68","9057828d5ee59d15bc529038a887ab0f67c219bdc0c9b8ce596a3ab4a2e38d1c","397ff37bf11c6ef80d6e6fe96f861fafe32165553327d873b7f261ea9d88c87f","4fd3c267797276e771c4d26a73d3a20b20521f69e3e7232b1cfd6b56cd616690","f5cb3aa5f0d066b0352b7e26748a4ad9007d68a6ac43b1aeccae131462b57237","aba924896562af70e16789da0abcdebfa0f64cdb66d85c1abd495f4a9fddcec5","8fcff0a87390e8f95754c1b678fdfb2d0eabcc43553def42e9f68493b5dd9e01","19de58814e791f5164eb0266ece9900a5473706b1a781068029905567aed2ac7","5217ce106b9ce1e9bc6effa2312802739f5cd12a6d3f52b2f32a61a389454642","469fa959c1a332890f8e94542be77ba7592ab14c857e01244124ec09b34e61bf","e5c3ff2a98431c2d7b4471c1fb761e40aa1951c741191c85f1b7fc61c8aa4609","6e0ae8e31fc20e35556acb407e7c990e3986f24fcdcd1beafc43f717c2dc43c6","9d6e54ee3da98f75c98fd6df5829168b238b08a29b5b6ee052e015e94b64c708","760c93bdb675b27c43a79b02c9ec6af4706cc72305872d05f0d5b953c573ce0c","9f7cc0fffb2997d254348df8eda08f20be1ff1c9fb93017b1f09ca1d53a761a7","a33828b64edeb8c2a7da85c38634f38eafbc520acd4e6272e6f5ded4fee9513c","ddbf259722ce526bbdde05b64ff88605ad29f494d81cbd369057bf220fa6eaaf","340bd0e5fae1d66a80a6212bc90b482f338141535dd204d22cae473f7a88bc07","22c96f5ad4ba1054513c16b641cb4371158c8be46fa0efa763a1f96123d6e70c","64870cee3bdbd1a60cad83639c7848db46ddb68dab5b0d6c2fb6c8ecf5bf63ec","7d3feb9c789c0444d8bfeafdd41b2633ffcdaf56533a402509798a2e204dd44e","d4adecefe18bb7540b13a5f90c4d6c4892bf2ed886b994f25df7e4e26d65877b","bd599be975a3c079b484d861b4671c9f651d02639570f531ba1e20a18f5c8d95","27e0ac40f63412e88a49fa2a1267c3fd5cd0d433d691b9f8f1c160e62e8592a9","d7dc51b3016f58cf3db40fb5b102bc458d5608a3bcdf14878a5df8f231965abb","480647b401ef574bc98746f5a309aba0df32179cc1d6aa3f6f3424b91f5cc10e","642de084faae64e0516c9c16a4271d08f51731bba2cdc030187148d03f5039d5","f6cd3f084292aa397dc2d9475b52b6fe606558a9bf39d35ae44176b812d35260","1537bdf55e049fa086b26770422e5eae5b73449b0242f9948c627484a67ae6fe","803bceb7d12cffa1b7341937e0704a6742485fbbb090b216d5855e2496967f0c","112ff8cebc140c2fc49ee2f5058fa2454e6e537ce77ad0bd68a7cc975a1539d9","73bcaac74b197200807ff0648ea82ab7b735d33d75b4cb3d912ff03e1c61db98","a520b8d827f54456cbc4660915290090e4ab014bd1211e7c5e052e52b4f5df13","93f86e2a875197616751a14bcce1b8f5887a892fecff7c998252f16a4add01ad","9b6a5e822ebfa847e69fba2324168c35958be322bfaec2bab547152808a5068f","5e5ee407cf3fb764e3228b19b8f1397ff697a4aac0f828bffdc1c4e190e5829b","06b8dc7350c099bc3d2f05e9a705787fb1e3a77d8ceff151189063bf6bfca619","2c313230472cf355a7e75a41f4555d28c0434e9282ec7c21c4ef665a24e05798","10be7fc9fb3ad716cb8907483c4d0bfe42d641bd92eba75afe226eeaaa030068","172f964da5347043558f8925572362e6c0c248f2e00c01782a0630a9ceb1b9a6","2e0d050e1ce30d22c4611c432d99188ef1a8cc62d92738503661c7412badba31","03231d826d1861cc6a24165a524a714704442ff88e6db3e8fbb1910c021231ca","7efb8144b9f7e994d0b3b14ca8e2bf54513c2fae4800f10c2d32ee7eac00164e","c41663f8a850d72ba859c44948df888299824db90700c097286975eca5502763","54d06dbe7f015193971f182ab6d2808eda2e1b821b2a821d0799530deea16f18","2c26056cf868678fe7a05e58d9e2932ef28e22f478b70f6f185dbd8286d8a598","4175a5d07e8d7eac5cebd102d81ca32247d4e7949d25a155b35e14efde95239d","2157e5b76ddc055a2ba4df2698253d16a2dd26b94926919fce06ea85f8f8503d","7965c62ea6a0d0c44ff6de8ec0ff083136360c701d5db5bf3a4d5c591bd76fa4","4171bbb9090e8be263e47bf7e09d292cf5864b7c5917337bf46b9e18860d73d7","c9c0b91103637f6ef4ab15204e0d82982b97aa33da202e1a70f8dbb29dc4fba0","f15e75eeee87c51e51ceacd5afc009bceff688f2bd888a502e8f12f5c6dd03a7","cf2278b4ac723b894623719f20fbd1fc7ba46fc9d3b482f58145c6a4a54ca2b1","a20558144b0833f90807577802f2ae32bc1d02c1a9c90460396cf5f478894507","f32c0891747988c4b8c61c5349b2db2cb6487bd9de27aeee39395e1a1d0db2a6","87731f7a1f3844aa71b810a5e3b6ebf2baed0438822ba74ec61a79e5f166bcfe","3fa8d67951e7459a4d01f94653b8ab5714fd4918bdcf62aa9e3dc77f38de4013","29f6b36c7f9c1ffc96b714f56968e0a33afaea044f8aa355648b59d8d8f42734","b39b2b0b92c7cc611894f3b669e97c8bf84c0ec0cf614df52a78eda27aa4950c","d0d84e2b52311c16435f85b25d9d96a7a7ba124104f662eed733ee5e5177b1dc","9d0bc949cedb815590ec3972bc63e83a0674310271cc7af6d9df4a2d92446775","00d8e29bb06b67b154fd6b8518c28f75b8d0820a6a29791d7c90b48c1c322200","6692fb00a240aa0d9e85ccd26e947918079726dba8b843ef378d1296668896d3","6c5889c05d6cfac93b2569455929ee199cba7ee4fefeae1c88588c3b00794787","037ccf0990254142bbedb1abbdc9385a5c220ade80fe624a59eb4dd93a1fcf88","7001a9662b878110faf20befedc10a48a30c0ac2fe6646f712cf2b1ff9761521","244ddf79c11653259681aae9636c1b7794950218cd9c725e3e4650d81ab7ac6d","4f01b76e4527b007b532a147310763437b25a17f37cba4651936af18902f0c98","e30f37d6b1485f673829499724a52c8bedeb93c06f7848f3ecad9b4b306b18d0","2fd786a412fc0e544de6e382ef2d0fcd541b2aa5a36493cbd203560f7832cb13","6d9696115a5390ef139c760028e7416fec2f1fae102e906a4aeeda5da95efe29","0e40ede1920f99010db254a910dd08a24044dca4c67f96a791857b446cb4d0f5","9cd7a3ffb9b7cbd613ec3bf91d2fa4257a68eb29ab4436b01f3184916ef79b4e","28b1cce60548a413f4e76ed54b8e406f8fae8ef2fdfe0cbc8541378c4f637d49","6979e1aeb8d161f09e7e2f23cbbd1ad1aa2f113e77ed59fc22d62cbc7e233971","c3bb36f616d88feacf65deda4b9aee8ea35dd14aafd9f4a2950f8edecc4255c4","61bbeb885828441d8d1d1d2c180c77e43eade05cf08d0add20ee4c59d89678ac","eaae83e283a9e0c313cd40515f65f499e5aa6b126b0569785fb6de8a1f544c98","b8d9016e5c351870116a12f8988bb8e691a44744f3ad9d91e46992ae4da73cf1","47883c2808dc6bac33b9a20e1ef19b29da7e8985c9132ba77555a0bca4f79871","1f3fb223f1982329a4791ba7e8b13ff983843305dd8b54d0d2b840ab526a43f0","c29989757b6095b37bfcd5307b38775916f01ffeb0b27369ed51b103373c80eb","01200f086247aa6235ce98a97787f2f4edc9ee60bad1e05a8a035f30adbbbc41","852897aa7363cb067eadf26ec2f8a3a24c6702e1f5502d920ea9711f8d992f58","a35fb13d50b4a274bb72458522092c74bfb59eb59fc5438f6f87b0f3c26ca398","dcf604d631aa35455ba62f248bbdd9ac7ae6d22948e2de66860ba79f60551ea2","3df97b5b2d1f48b6f2527ef2ebbcd77bdbbf61479b51451e5795251402d67001","98f4fb01da6264e11745b5967b74a42c59e6717dfca5717c0c6a395f5933199b","d7d992865caaff957be7ce39ee55e27ca6e90ea850bdec6761880a7a1ba16c27","b390e6fb0173a6782967da25fab1f7b0fb790465440a5b03b8baea8229bf8103","9bcbdfffaa20931c6420b76bb370e4c54e53cad7489db6b8f5a841c4d6713453","96acaa1bd3de289e0193f3012896a36064bb5e18b1ee5486a6d2411176b7162d","c72c63cdcc52eaf4c4da2ea7aaafc20a78b3261656195d08e9ccef1b91d20606","c7b96315de17356907f85672da392762d281f99087fc221c2d5aacfb060b0f38","6d7fdb6ddf6e0b95cc0d95fa723199c9fbc286dc70787b1f37e19eddf0d999b8","feb090c5c5212bd9f210f2a2819a3de92722fce43bc5a2dd08e6d61581837e6c","7bb4a2c68673edf6a46347135acb45560be0d9eecf2e43e6a06f7fbe3c3c3b95","cbc5295fec8799864b85cfa8c604e3815a6b22ba11fe0759a3c80d416a484efb","c3366337a5a35bf43c491a3644c4af88aa8d2f6c3d25b6ad03f1b3ad879f3c0a","e06a1d443d65e623a53b75242391a381f4c2ad565a7fee39f0c9ba3052764683","f92a344f68288c91ee7b4912d2fa5ec7598d6e07a21066a97f3bb3a82819aea1","9e6d36430c866c20e38bf69cf7426e94d4a0710452958dcc50b8408f534cedd9","b5acc4261f5f2e3f7ea6db1468b7a93bf0c09da71c835f479eea2899e8ce9af4","ff2925d3335cbee77cc5abdf655bce795a900201b9306c0b2648ded83d2d39f9","b287b5613c86584d03ad8a075e801048632de2428afae66d63d83a35880ec016","ae366c87e58aa38a63f2c52ec9862d75f7d2d7e26f8dc85b306d934811af0d4f","339308ae79b129096dbf97085c7e65ec6e667d03b79c862b250095617a427d70","683d4137cd12a84e7bdedee75768092fbaecb4dcf9439e03129b71c93d7dc186","03fd899dcddda5d513d2826c494ff2bfaa4701df6a3ce3f823dd6e831e391269","c3e00ee2e321398d2c7a739e043156b60b0a6ef055645be0c5f8c8064a7de0e8","ba9959e2cc0364ce2fb3a520dad6705d432694429c6b1515e73173d3a3467153","bdb6ca734f482509ea2108f8b2711336dbc7b31d4788802e2ee4384f1de4ced7","4d2c151e71a9096067a2c0d9b8ced2b8431dd295c9e488e4768c6834a076486d","09dba8bfb776791a33e11d108152883d080d44bf52445284b411a725425630be","0228c634f5c411c4c96eb76f043480caa4d9b05ef36a2141efb83b6fc64eb03a","e1ef2d7ea2b838eafb454ac80920f52c6876aee557d1012dd3edc0df335ac3ce","9153d02707928e2d8c621611ae8e776b7f19fea563c807bca4b4e5f0e9357090","e42084cef1dc938174e1fd24c5f6180dcbe7376b7205fb2434dfdc83124808cd","6ac7e862d41f9de2abee0c6cdc18ef5339bf90e6f736e547647740a02bc9ec7d","303f9d4cc5825c6b96e0e9cb1680329e165f9337d56c4012e86d2a17262d1f90","5a8378c0c8a49fe222681ac948cd3908c2540e0a454df0810d7eb7ada775a579","a0818b8d9d9bfb1b1812c2a6df468239806a4d4f78d9592e0483dadca2f12c0a","04eb9a217cca8c536f927f7c8617873b3f2af981f904e06c72865b1ef1aed348","0457462a6550388de52916761cd57962d2effc265b448b8066f8f13f243edc3b","09481f41654fc7425f3a4a6a956b064e7bb86067095634364effa4f75fc75186","4d9faf17bc908864547e6a180be5f52fcb83dafd4abd5a40b2ae08d973c0b424","555687c32f74d79c8e763a1520f1e87be37c0b7093d15e63af1b0c24fa1f793c","2f16d03c38a5c3b221a660565754894e7afdceb2c33e0f4e552a99ff925a1433","22fca908be097d44fd9da9173669912d9f8c9567b701bdaff32aa869dd7d9272","7c344bc5f2007560123a1c718dc33f1c2e8bf671e217b64bac3d2f0b5ced145e","e34fcc1e8bf41e963bf68663add91dfff675f7894e1a6286a034d2ff3dc15cf9","3c0820e5223c737e9e51dbd6441e7ed2bc95f455312bc082ed59c80243534518","71d8cecbd359cd6265194892ab305cad1c522e56a5482479da5e375db7141995","741910384554e089583e890548c83feea11e5337691beeb441f459b9029e04e2","9064957eb1b6677aa2895f283c8146a8e1daf1ae490073623932526207c92fc3","ab88bde1be1c45fde39b07d702371f094dbe9768a96a48c1b9dd4369062450d1","759054ac67e35a04b3ef32e48c786b385f3aa7e6dc3f8bb10848569b9dbc9df6","b8faeb6c51eb9e07f03ac8108b1ff387e6d36ff5ab99ad85819e299d1a39b43b","34b329a0ba28915d76e8d400179b9cb1b78b3bdf6885c61ef435405ad9f07a57","ec0d2185fc2e88ac47bf9e246da3d4db175367beab6e094f4dbf944799aacd59","c33788696759ab73699432d59c479f983988cc107db6532244b87aa388455eda","65090a56780573faf01be2723dddaab2663e4cd6de96c1871c92288125eadc2a","2a1a3e506c9873df334b289894d619e3a435103bbc16f10a6984ac1df4b3c66c","bc1ea31195679616438d3dba65e2b898b6fbbaaf1f510095e00459e5928f1f22","f3aa2b85420f15f84ac075e9e0209635569de0eb468c8745bcb5cfb790bc90c4","0be387b20728d29658ccda8454ee7efe02ff97c77d605bfde6a1314cd44f1b53","4c19be16153c44947eb081518584b1374f920de0f29963c588e576ba2a93714d","3e678d922c0fba8c9b791356920656fc02a201c764fd8407316a01224ef3daf0","8ad2a1b92185cce4525e08ad05fc69acf1a584ca82909aebd39cc36992eb3728","c6073110946ee1f356292e9addf375f56bbb819fb4da77024c687646c7b4f58e","a87213182f5fced7e0f1e9c73e281b200b4f3bdc21f9d8ae0f875d3adc9e94f2","4baed188c2c7ed3d6f2d7653dc4386ccc75b686cf621d9e858227bb67e37c4eb","a0157c9a62f4fb114464c1091a9669ef2751d1ed9b8ee1da9363d8bb3811c2b0","61d8ec6804b2c8b9f3474b64584899a9c7a8c79314a2e67a8f68d6f334becdb7","35ed236df4e9505ecb4dbcde3abc89921a902cda30d12a9a0bf9317de6c8f702","e677d6bfd8021ef365d59050831762eabbe6ca05bfbdd41e30269b004bab953e","f06820f8d5bb8cad138c90529c165f96d770c0a70bcc2570929d6f17018efbea"],"productionRows":[[0,0,0,0,1,2,3,4,5],[0,1,0,6,7,8,9,10,11],[0,2,0,0,12,13,3,14,15],[0,3,0,0,1,2,3,4,5],[0,4,0,16,17,18,19,20,21],[1,0,0,22,23,24,25,26,27],[1,1,0,6,7,8,9,10,11],[1,2,0,0,12,13,3,14,15],[1,3,0,22,23,24,25,26,27],[1,4,0,16,17,18,19,20,21],[2,0,0,22,28,29,25,30,31],[2,1,0,6,7,8,9,10,11],[2,2,0,0,12,13,3,14,15],[2,3,0,22,28,29,25,30,31],[2,4,0,16,17,18,19,20,21],[3,0,0,22,32,33,25,34,35],[3,1,0,6,7,8,9,10,11],[3,2,0,0,12,13,3,14,15],[3,3,0,22,32,33,25,34,35],[3,4,0,16,17,18,19,20,21],[4,0,0,22,36,37,25,38,39],[4,1,0,6,7,8,9,10,11],[4,2,0,0,12,13,3,14,15],[4,3,0,22,36,37,25,38,39],[4,4,0,16,17,18,19,20,21],[5,0,0,22,40,41,25,42,43],[5,1,0,6,7,8,9,10,11],[5,2,0,0,12,13,3,14,15],[5,3,0,22,40,41,25,42,43],[5,4,0,16,17,18,19,20,21],[6,0,0,22,44,45,25,46,47],[6,1,0,6,7,8,9,10,11],[6,2,0,0,12,13,3,14,15],[6,3,0,22,44,45,25,46,47],[6,4,0,16,17,18,19,20,21],[7,0,0,22,48,49,25,50,51],[7,1,0,6,7,8,9,10,11],[7,2,0,0,12,13,3,14,15],[7,3,0,22,48,49,25,50,51],[7,4,0,16,17,18,19,20,21],[8,0,0,52,53,54,55,56,57],[8,1,0,6,7,8,9,10,11],[8,2,0,0,12,13,3,14,15],[8,3,0,52,53,54,55,56,57],[8,4,0,16,17,18,19,20,21],[0,0,1,0,58,59,3,60,61],[0,1,1,6,62,63,9,64,65],[0,2,1,0,66,67,3,68,69],[0,3,1,0,58,59,3,60,61],[0,4,1,16,70,71,19,72,73],[1,0,1,22,74,75,25,76,77],[1,1,1,6,62,63,9,64,65],[1,2,1,0,66,67,3,68,69],[1,3,1,22,74,75,25,76,77],[1,4,1,16,70,71,19,72,73],[2,0,1,22,78,79,25,80,81],[2,1,1,6,62,63,9,64,65],[2,2,1,0,66,67,3,68,69],[2,3,1,22,78,79,25,80,81],[2,4,1,16,70,71,19,72,73],[3,0,1,22,82,83,25,84,85],[3,1,1,6,62,63,9,64,65],[3,2,1,0,66,67,3,68,69],[3,3,1,22,82,83,25,84,85],[3,4,1,16,70,71,19,72,73],[4,0,1,22,86,87,25,88,89],[4,1,1,6,62,63,9,64,65],[4,2,1,0,66,67,3,68,69],[4,3,1,22,86,87,25,88,89],[4,4,1,16,70,71,19,72,73],[5,0,1,22,90,91,25,92,93],[5,1,1,6,62,63,9,64,65],[5,2,1,0,66,67,3,68,69],[5,3,1,22,90,91,25,92,93],[5,4,1,16,70,71,19,72,73],[6,0,1,22,94,95,25,96,97],[6,1,1,6,62,63,9,64,65],[6,2,1,0,66,67,3,68,69],[6,3,1,22,94,95,25,96,97],[6,4,1,16,70,71,19,72,73],[7,0,1,22,98,99,25,100,101],[7,1,1,6,62,63,9,64,65],[7,2,1,0,66,67,3,68,69],[7,3,1,22,98,99,25,100,101],[7,4,1,16,70,71,19,72,73],[8,0,1,52,53,54,55,56,57],[8,1,1,6,62,63,9,64,65],[8,2,1,0,66,67,3,68,69],[8,3,1,52,53,54,55,56,57],[8,4,1,16,70,71,19,72,73],[0,0,2,0,102,103,3,104,105],[0,1,2,6,7,8,9,10,11],[0,2,2,0,12,13,3,14,15],[0,3,2,0,102,103,3,104,105],[0,4,2,16,17,18,19,20,21],[1,0,2,22,106,107,25,108,109],[1,1,2,6,7,8,9,10,11],[1,2,2,0,12,13,3,14,15],[1,3,2,22,106,107,25,108,109],[1,4,2,16,17,18,19,20,21],[2,0,2,22,110,111,25,112,113],[2,1,2,6,7,8,9,10,11],[2,2,2,0,12,13,3,14,15],[2,3,2,22,110,111,25,112,113],[2,4,2,16,17,18,19,20,21],[3,0,2,22,114,115,25,116,117],[3,1,2,6,7,8,9,10,11],[3,2,2,0,12,13,3,14,15],[3,3,2,22,114,115,25,116,117],[3,4,2,16,17,18,19,20,21],[4,0,2,22,118,119,25,120,121],[4,1,2,6,7,8,9,10,11],[4,2,2,0,12,13,3,14,15],[4,3,2,22,118,119,25,120,121],[4,4,2,16,17,18,19,20,21],[5,0,2,22,122,123,25,124,125],[5,1,2,6,7,8,9,10,11],[5,2,2,0,12,13,3,14,15],[5,3,2,22,122,123,25,124,125],[5,4,2,16,17,18,19,20,21],[6,0,2,22,126,127,25,128,129],[6,1,2,6,7,8,9,10,11],[6,2,2,0,12,13,3,14,15],[6,3,2,22,126,127,25,128,129],[6,4,2,16,17,18,19,20,21],[7,0,2,22,130,131,25,132,133],[7,1,2,6,7,8,9,10,11],[7,2,2,0,12,13,3,14,15],[7,3,2,22,130,131,25,132,133],[7,4,2,16,17,18,19,20,21],[8,0,2,52,53,54,55,56,57],[8,1,2,6,7,8,9,10,11],[8,2,2,0,12,13,3,14,15],[8,3,2,52,53,54,55,56,57],[8,4,2,16,17,18,19,20,21],[0,0,4,0,1,2,3,4,5],[0,1,4,6,7,8,9,10,11],[0,2,4,0,134,135,3,136,137],[0,3,4,0,1,2,3,4,5],[0,4,4,16,17,18,19,20,21],[1,0,4,22,138,139,25,140,141],[1,1,4,6,7,8,9,10,11],[1,2,4,0,134,135,3,136,137],[1,3,4,22,138,139,25,140,141],[1,4,4,16,17,18,19,20,21],[2,0,4,22,142,143,25,144,145],[2,1,4,6,7,8,9,10,11],[2,2,4,0,134,135,3,136,137],[2,3,4,22,142,143,25,144,145],[2,4,4,16,17,18,19,20,21],[3,0,4,22,146,147,25,148,149],[3,1,4,6,7,8,9,10,11],[3,2,4,0,134,135,3,136,137],[3,3,4,22,146,147,25,148,149],[3,4,4,16,17,18,19,20,21],[4,0,4,22,150,151,25,152,153],[4,1,4,6,7,8,9,10,11],[4,2,4,0,134,135,3,136,137],[4,3,4,22,150,151,25,152,153],[4,4,4,16,17,18,19,20,21],[5,0,4,22,154,155,25,156,157],[5,1,4,6,7,8,9,10,11],[5,2,4,0,134,135,3,136,137],[5,3,4,22,154,155,25,156,157],[5,4,4,16,17,18,19,20,21],[6,0,4,22,158,159,25,160,161],[6,1,4,6,7,8,9,10,11],[6,2,4,0,134,135,3,136,137],[6,3,4,22,158,159,25,160,161],[6,4,4,16,17,18,19,20,21],[7,0,4,22,162,163,25,164,165],[7,1,4,6,7,8,9,10,11],[7,2,4,0,134,135,3,136,137],[7,3,4,22,162,163,25,164,165],[7,4,4,16,17,18,19,20,21],[8,0,4,52,53,54,55,56,57],[8,1,4,6,7,8,9,10,11],[8,2,4,0,134,135,3,136,137],[8,3,4,52,53,54,55,56,57],[8,4,4,16,17,18,19,20,21],[0,0,5,0,58,59,3,60,61],[0,1,5,6,62,63,9,64,65],[0,2,5,0,166,167,3,168,169],[0,3,5,0,58,59,3,60,61],[0,4,5,16,70,71,19,72,73],[1,0,5,22,170,171,25,172,173],[1,1,5,6,62,63,9,64,65],[1,2,5,0,166,167,3,168,169],[1,3,5,22,170,171,25,172,173],[1,4,5,16,70,71,19,72,73],[2,0,5,22,174,175,25,176,177],[2,1,5,6,62,63,9,64,65],[2,2,5,0,166,167,3,168,169],[2,3,5,22,174,175,25,176,177],[2,4,5,16,70,71,19,72,73],[3,0,5,22,178,179,25,180,181],[3,1,5,6,62,63,9,64,65],[3,2,5,0,166,167,3,168,169],[3,3,5,22,178,179,25,180,181],[3,4,5,16,70,71,19,72,73],[4,0,5,22,182,183,25,184,185],[4,1,5,6,62,63,9,64,65],[4,2,5,0,166,167,3,168,169],[4,3,5,22,182,183,25,184,185],[4,4,5,16,70,71,19,72,73],[5,0,5,22,186,187,25,188,189],[5,1,5,6,62,63,9,64,65],[5,2,5,0,166,167,3,168,169],[5,3,5,22,186,187,25,188,189],[5,4,5,16,70,71,19,72,73],[6,0,5,22,190,191,25,192,193],[6,1,5,6,62,63,9,64,65],[6,2,5,0,166,167,3,168,169],[6,3,5,22,190,191,25,192,193],[6,4,5,16,70,71,19,72,73],[7,0,5,22,194,195,25,196,197],[7,1,5,6,62,63,9,64,65],[7,2,5,0,166,167,3,168,169],[7,3,5,22,194,195,25,196,197],[7,4,5,16,70,71,19,72,73],[8,0,5,52,53,54,55,56,57],[8,1,5,6,62,63,9,64,65],[8,2,5,0,166,167,3,168,169],[8,3,5,52,53,54,55,56,57],[8,4,5,16,70,71,19,72,73],[0,0,6,0,102,103,3,104,105],[0,1,6,6,7,8,9,10,11],[0,2,6,0,134,135,3,136,137],[0,3,6,0,102,103,3,104,105],[0,4,6,16,17,18,19,20,21],[1,0,6,22,198,199,25,200,201],[1,1,6,6,7,8,9,10,11],[1,2,6,0,134,135,3,136,137],[1,3,6,22,198,199,25,200,201],[1,4,6,16,17,18,19,20,21],[2,0,6,22,202,203,25,204,205],[2,1,6,6,7,8,9,10,11],[2,2,6,0,134,135,3,136,137],[2,3,6,22,202,203,25,204,205],[2,4,6,16,17,18,19,20,21],[3,0,6,22,206,207,25,208,209],[3,1,6,6,7,8,9,10,11],[3,2,6,0,134,135,3,136,137],[3,3,6,22,206,207,25,208,209],[3,4,6,16,17,18,19,20,21],[4,0,6,22,210,211,25,212,213],[4,1,6,6,7,8,9,10,11],[4,2,6,0,134,135,3,136,137],[4,3,6,22,210,211,25,212,213],[4,4,6,16,17,18,19,20,21],[5,0,6,22,214,215,25,216,217],[5,1,6,6,7,8,9,10,11],[5,2,6,0,134,135,3,136,137],[5,3,6,22,214,215,25,216,217],[5,4,6,16,17,18,19,20,21],[6,0,6,22,218,219,25,220,221],[6,1,6,6,7,8,9,10,11],[6,2,6,0,134,135,3,136,137],[6,3,6,22,218,219,25,220,221],[6,4,6,16,17,18,19,20,21],[7,0,6,22,222,223,25,224,225],[7,1,6,6,7,8,9,10,11],[7,2,6,0,134,135,3,136,137],[7,3,6,22,222,223,25,224,225],[7,4,6,16,17,18,19,20,21],[8,0,6,52,53,54,55,56,57],[8,1,6,6,7,8,9,10,11],[8,2,6,0,134,135,3,136,137],[8,3,6,52,53,54,55,56,57],[8,4,6,16,17,18,19,20,21],[0,0,8,226,1,227,228,4,229],[0,1,8,230,7,231,232,10,233],[0,2,8,226,12,234,228,14,235],[0,3,8,226,1,227,228,4,229],[0,4,8,236,17,237,238,20,239],[1,0,8,240,23,241,242,26,243],[1,1,8,230,7,231,232,10,233],[1,2,8,226,12,234,228,14,235],[1,3,8,240,23,241,242,26,243],[1,4,8,236,17,237,238,20,239],[2,0,8,240,28,244,242,30,245],[2,1,8,230,7,231,232,10,233],[2,2,8,226,12,234,228,14,235],[2,3,8,240,28,244,242,30,245],[2,4,8,236,17,237,238,20,239],[3,0,8,240,32,246,242,34,247],[3,1,8,230,7,231,232,10,233],[3,2,8,226,12,234,228,14,235],[3,3,8,240,32,246,242,34,247],[3,4,8,236,17,237,238,20,239],[4,0,8,240,36,248,242,38,249],[4,1,8,230,7,231,232,10,233],[4,2,8,226,12,234,228,14,235],[4,3,8,240,36,248,242,38,249],[4,4,8,236,17,237,238,20,239],[5,0,8,240,40,250,242,42,251],[5,1,8,230,7,231,232,10,233],[5,2,8,226,12,234,228,14,235],[5,3,8,240,40,250,242,42,251],[5,4,8,236,17,237,238,20,239],[6,0,8,240,44,252,242,46,253],[6,1,8,230,7,231,232,10,233],[6,2,8,226,12,234,228,14,235],[6,3,8,240,44,252,242,46,253],[6,4,8,236,17,237,238,20,239],[7,0,8,240,48,254,242,50,255],[7,1,8,230,7,231,232,10,233],[7,2,8,226,12,234,228,14,235],[7,3,8,240,48,254,242,50,255],[7,4,8,236,17,237,238,20,239],[8,0,8,52,53,54,55,56,57],[8,1,8,230,7,231,232,10,233],[8,2,8,226,12,234,228,14,235],[8,3,8,52,53,54,55,56,57],[8,4,8,236,17,237,238,20,239],[0,0,9,226,58,256,228,60,257],[0,1,9,230,62,258,232,64,259],[0,2,9,226,66,260,228,68,261],[0,3,9,226,58,256,228,60,257],[0,4,9,236,70,262,238,72,263],[1,0,9,240,74,264,242,76,265],[1,1,9,230,62,258,232,64,259],[1,2,9,226,66,260,228,68,261],[1,3,9,240,74,264,242,76,265],[1,4,9,236,70,262,238,72,263],[2,0,9,240,78,266,242,80,267],[2,1,9,230,62,258,232,64,259],[2,2,9,226,66,260,228,68,261],[2,3,9,240,78,266,242,80,267],[2,4,9,236,70,262,238,72,263],[3,0,9,240,82,268,242,84,269],[3,1,9,230,62,258,232,64,259],[3,2,9,226,66,260,228,68,261],[3,3,9,240,82,268,242,84,269],[3,4,9,236,70,262,238,72,263],[4,0,9,240,86,270,242,88,271],[4,1,9,230,62,258,232,64,259],[4,2,9,226,66,260,228,68,261],[4,3,9,240,86,270,242,88,271],[4,4,9,236,70,262,238,72,263],[5,0,9,240,90,272,242,92,273],[5,1,9,230,62,258,232,64,259],[5,2,9,226,66,260,228,68,261],[5,3,9,240,90,272,242,92,273],[5,4,9,236,70,262,238,72,263],[6,0,9,240,94,274,242,96,275],[6,1,9,230,62,258,232,64,259],[6,2,9,226,66,260,228,68,261],[6,3,9,240,94,274,242,96,275],[6,4,9,236,70,262,238,72,263],[7,0,9,240,98,276,242,100,277],[7,1,9,230,62,258,232,64,259],[7,2,9,226,66,260,228,68,261],[7,3,9,240,98,276,242,100,277],[7,4,9,236,70,262,238,72,263],[8,0,9,52,53,54,55,56,57],[8,1,9,230,62,258,232,64,259],[8,2,9,226,66,260,228,68,261],[8,3,9,52,53,54,55,56,57],[8,4,9,236,70,262,238,72,263],[0,0,10,226,102,278,228,104,279],[0,1,10,230,7,231,232,10,233],[0,2,10,226,12,234,228,14,235],[0,3,10,226,102,278,228,104,279],[0,4,10,236,17,237,238,20,239],[1,0,10,240,106,280,242,108,281],[1,1,10,230,7,231,232,10,233],[1,2,10,226,12,234,228,14,235],[1,3,10,240,106,280,242,108,281],[1,4,10,236,17,237,238,20,239],[2,0,10,240,110,282,242,112,283],[2,1,10,230,7,231,232,10,233],[2,2,10,226,12,234,228,14,235],[2,3,10,240,110,282,242,112,283],[2,4,10,236,17,237,238,20,239],[3,0,10,240,114,284,242,116,285],[3,1,10,230,7,231,232,10,233],[3,2,10,226,12,234,228,14,235],[3,3,10,240,114,284,242,116,285],[3,4,10,236,17,237,238,20,239],[4,0,10,240,118,286,242,120,287],[4,1,10,230,7,231,232,10,233],[4,2,10,226,12,234,228,14,235],[4,3,10,240,118,286,242,120,287],[4,4,10,236,17,237,238,20,239],[5,0,10,240,122,288,242,124,289],[5,1,10,230,7,231,232,10,233],[5,2,10,226,12,234,228,14,235],[5,3,10,240,122,288,242,124,289],[5,4,10,236,17,237,238,20,239],[6,0,10,240,126,290,242,128,291],[6,1,10,230,7,231,232,10,233],[6,2,10,226,12,234,228,14,235],[6,3,10,240,126,290,242,128,291],[6,4,10,236,17,237,238,20,239],[7,0,10,240,130,292,242,132,293],[7,1,10,230,7,231,232,10,233],[7,2,10,226,12,234,228,14,235],[7,3,10,240,130,292,242,132,293],[7,4,10,236,17,237,238,20,239],[8,0,10,52,53,54,55,56,57],[8,1,10,230,7,231,232,10,233],[8,2,10,226,12,234,228,14,235],[8,3,10,52,53,54,55,56,57],[8,4,10,236,17,237,238,20,239],[0,0,12,226,1,227,228,4,229],[0,1,12,230,7,231,232,10,233],[0,2,12,226,134,294,228,136,295],[0,3,12,226,1,227,228,4,229],[0,4,12,236,17,237,238,20,239],[1,0,12,240,138,296,242,140,297],[1,1,12,230,7,231,232,10,233],[1,2,12,226,134,294,228,136,295],[1,3,12,240,138,296,242,140,297],[1,4,12,236,17,237,238,20,239],[2,0,12,240,142,298,242,144,299],[2,1,12,230,7,231,232,10,233],[2,2,12,226,134,294,228,136,295],[2,3,12,240,142,298,242,144,299],[2,4,12,236,17,237,238,20,239],[3,0,12,240,146,300,242,148,301],[3,1,12,230,7,231,232,10,233],[3,2,12,226,134,294,228,136,295],[3,3,12,240,146,300,242,148,301],[3,4,12,236,17,237,238,20,239],[4,0,12,240,150,302,242,152,303],[4,1,12,230,7,231,232,10,233],[4,2,12,226,134,294,228,136,295],[4,3,12,240,150,302,242,152,303],[4,4,12,236,17,237,238,20,239],[5,0,12,240,154,304,242,156,305],[5,1,12,230,7,231,232,10,233],[5,2,12,226,134,294,228,136,295],[5,3,12,240,154,304,242,156,305],[5,4,12,236,17,237,238,20,239],[6,0,12,240,158,306,242,160,307],[6,1,12,230,7,231,232,10,233],[6,2,12,226,134,294,228,136,295],[6,3,12,240,158,306,242,160,307],[6,4,12,236,17,237,238,20,239],[7,0,12,240,162,308,242,164,309],[7,1,12,230,7,231,232,10,233],[7,2,12,226,134,294,228,136,295],[7,3,12,240,162,308,242,164,309],[7,4,12,236,17,237,238,20,239],[8,0,12,52,53,54,55,56,57],[8,1,12,230,7,231,232,10,233],[8,2,12,226,134,294,228,136,295],[8,3,12,52,53,54,55,56,57],[8,4,12,236,17,237,238,20,239],[0,0,13,226,58,256,228,60,257],[0,1,13,230,62,258,232,64,259],[0,2,13,226,166,310,228,168,311],[0,3,13,226,58,256,228,60,257],[0,4,13,236,70,262,238,72,263],[1,0,13,240,170,312,242,172,313],[1,1,13,230,62,258,232,64,259],[1,2,13,226,166,310,228,168,311],[1,3,13,240,170,312,242,172,313],[1,4,13,236,70,262,238,72,263],[2,0,13,240,174,314,242,176,315],[2,1,13,230,62,258,232,64,259],[2,2,13,226,166,310,228,168,311],[2,3,13,240,174,314,242,176,315],[2,4,13,236,70,262,238,72,263],[3,0,13,240,178,316,242,180,317],[3,1,13,230,62,258,232,64,259],[3,2,13,226,166,310,228,168,311],[3,3,13,240,178,316,242,180,317],[3,4,13,236,70,262,238,72,263],[4,0,13,240,182,318,242,184,319],[4,1,13,230,62,258,232,64,259],[4,2,13,226,166,310,228,168,311],[4,3,13,240,182,318,242,184,319],[4,4,13,236,70,262,238,72,263],[5,0,13,240,186,320,242,188,321],[5,1,13,230,62,258,232,64,259],[5,2,13,226,166,310,228,168,311],[5,3,13,240,186,320,242,188,321],[5,4,13,236,70,262,238,72,263],[6,0,13,240,190,322,242,192,323],[6,1,13,230,62,258,232,64,259],[6,2,13,226,166,310,228,168,311],[6,3,13,240,190,322,242,192,323],[6,4,13,236,70,262,238,72,263],[7,0,13,240,194,324,242,196,325],[7,1,13,230,62,258,232,64,259],[7,2,13,226,166,310,228,168,311],[7,3,13,240,194,324,242,196,325],[7,4,13,236,70,262,238,72,263],[8,0,13,52,53,54,55,56,57],[8,1,13,230,62,258,232,64,259],[8,2,13,226,166,310,228,168,311],[8,3,13,52,53,54,55,56,57],[8,4,13,236,70,262,238,72,263],[0,0,14,226,102,278,228,104,279],[0,1,14,230,7,231,232,10,233],[0,2,14,226,134,294,228,136,295],[0,3,14,226,102,278,228,104,279],[0,4,14,236,17,237,238,20,239],[1,0,14,240,198,326,242,200,327],[1,1,14,230,7,231,232,10,233],[1,2,14,226,134,294,228,136,295],[1,3,14,240,198,326,242,200,327],[1,4,14,236,17,237,238,20,239],[2,0,14,240,202,328,242,204,329],[2,1,14,230,7,231,232,10,233],[2,2,14,226,134,294,228,136,295],[2,3,14,240,202,328,242,204,329],[2,4,14,236,17,237,238,20,239],[3,0,14,240,206,330,242,208,331],[3,1,14,230,7,231,232,10,233],[3,2,14,226,134,294,228,136,295],[3,3,14,240,206,330,242,208,331],[3,4,14,236,17,237,238,20,239],[4,0,14,240,210,332,242,212,333],[4,1,14,230,7,231,232,10,233],[4,2,14,226,134,294,228,136,295],[4,3,14,240,210,332,242,212,333],[4,4,14,236,17,237,238,20,239],[5,0,14,240,214,334,242,216,335],[5,1,14,230,7,231,232,10,233],[5,2,14,226,134,294,228,136,295],[5,3,14,240,214,334,242,216,335],[5,4,14,236,17,237,238,20,239],[6,0,14,240,218,336,242,220,337],[6,1,14,230,7,231,232,10,233],[6,2,14,226,134,294,228,136,295],[6,3,14,240,218,336,242,220,337],[6,4,14,236,17,237,238,20,239],[7,0,14,240,222,338,242,224,339],[7,1,14,230,7,231,232,10,233],[7,2,14,226,134,294,228,136,295],[7,3,14,240,222,338,242,224,339],[7,4,14,236,17,237,238,20,239],[8,0,14,52,53,54,55,56,57],[8,1,14,230,7,231,232,10,233],[8,2,14,226,134,294,228,136,295],[8,3,14,52,53,54,55,56,57],[8,4,14,236,17,237,238,20,239],[0,0,16,340,1,341,342,4,343],[0,1,16,344,7,345,346,10,347],[0,2,16,340,12,348,342,14,349],[0,3,16,340,1,341,342,4,343],[0,4,16,350,17,351,352,20,353],[1,0,16,354,23,355,356,26,357],[1,1,16,344,7,345,346,10,347],[1,2,16,340,12,348,342,14,349],[1,3,16,354,23,355,356,26,357],[1,4,16,350,17,351,352,20,353],[2,0,16,354,28,358,356,30,359],[2,1,16,344,7,345,346,10,347],[2,2,16,340,12,348,342,14,349],[2,3,16,354,28,358,356,30,359],[2,4,16,350,17,351,352,20,353],[3,0,16,354,32,360,356,34,361],[3,1,16,344,7,345,346,10,347],[3,2,16,340,12,348,342,14,349],[3,3,16,354,32,360,356,34,361],[3,4,16,350,17,351,352,20,353],[4,0,16,354,36,362,356,38,363],[4,1,16,344,7,345,346,10,347],[4,2,16,340,12,348,342,14,349],[4,3,16,354,36,362,356,38,363],[4,4,16,350,17,351,352,20,353],[5,0,16,354,40,364,356,42,365],[5,1,16,344,7,345,346,10,347],[5,2,16,340,12,348,342,14,349],[5,3,16,354,40,364,356,42,365],[5,4,16,350,17,351,352,20,353],[6,0,16,354,44,366,356,46,367],[6,1,16,344,7,345,346,10,347],[6,2,16,340,12,348,342,14,349],[6,3,16,354,44,366,356,46,367],[6,4,16,350,17,351,352,20,353],[7,0,16,354,48,368,356,50,369],[7,1,16,344,7,345,346,10,347],[7,2,16,340,12,348,342,14,349],[7,3,16,354,48,368,356,50,369],[7,4,16,350,17,351,352,20,353],[8,0,16,52,53,54,55,56,57],[8,1,16,344,7,345,346,10,347],[8,2,16,340,12,348,342,14,349],[8,3,16,52,53,54,55,56,57],[8,4,16,350,17,351,352,20,353],[0,0,17,340,58,370,342,60,371],[0,1,17,344,62,372,346,64,373],[0,2,17,340,66,374,342,68,375],[0,3,17,340,58,370,342,60,371],[0,4,17,350,70,376,352,72,377],[1,0,17,354,74,378,356,76,379],[1,1,17,344,62,372,346,64,373],[1,2,17,340,66,374,342,68,375],[1,3,17,354,74,378,356,76,379],[1,4,17,350,70,376,352,72,377],[2,0,17,354,78,380,356,80,381],[2,1,17,344,62,372,346,64,373],[2,2,17,340,66,374,342,68,375],[2,3,17,354,78,380,356,80,381],[2,4,17,350,70,376,352,72,377],[3,0,17,354,82,382,356,84,383],[3,1,17,344,62,372,346,64,373],[3,2,17,340,66,374,342,68,375],[3,3,17,354,82,382,356,84,383],[3,4,17,350,70,376,352,72,377],[4,0,17,354,86,384,356,88,385],[4,1,17,344,62,372,346,64,373],[4,2,17,340,66,374,342,68,375],[4,3,17,354,86,384,356,88,385],[4,4,17,350,70,376,352,72,377],[5,0,17,354,90,386,356,92,387],[5,1,17,344,62,372,346,64,373],[5,2,17,340,66,374,342,68,375],[5,3,17,354,90,386,356,92,387],[5,4,17,350,70,376,352,72,377],[6,0,17,354,94,388,356,96,389],[6,1,17,344,62,372,346,64,373],[6,2,17,340,66,374,342,68,375],[6,3,17,354,94,388,356,96,389],[6,4,17,350,70,376,352,72,377],[7,0,17,354,98,390,356,100,391],[7,1,17,344,62,372,346,64,373],[7,2,17,340,66,374,342,68,375],[7,3,17,354,98,390,356,100,391],[7,4,17,350,70,376,352,72,377],[8,0,17,52,53,54,55,56,57],[8,1,17,344,62,372,346,64,373],[8,2,17,340,66,374,342,68,375],[8,3,17,52,53,54,55,56,57],[8,4,17,350,70,376,352,72,377],[0,0,18,340,102,392,342,104,393],[0,1,18,344,7,345,346,10,347],[0,2,18,340,12,348,342,14,349],[0,3,18,340,102,392,342,104,393],[0,4,18,350,17,351,352,20,353],[1,0,18,354,106,394,356,108,395],[1,1,18,344,7,345,346,10,347],[1,2,18,340,12,348,342,14,349],[1,3,18,354,106,394,356,108,395],[1,4,18,350,17,351,352,20,353],[2,0,18,354,110,396,356,112,397],[2,1,18,344,7,345,346,10,347],[2,2,18,340,12,348,342,14,349],[2,3,18,354,110,396,356,112,397],[2,4,18,350,17,351,352,20,353],[3,0,18,354,114,398,356,116,399],[3,1,18,344,7,345,346,10,347],[3,2,18,340,12,348,342,14,349],[3,3,18,354,114,398,356,116,399],[3,4,18,350,17,351,352,20,353],[4,0,18,354,118,400,356,120,401],[4,1,18,344,7,345,346,10,347],[4,2,18,340,12,348,342,14,349],[4,3,18,354,118,400,356,120,401],[4,4,18,350,17,351,352,20,353],[5,0,18,354,122,402,356,124,403],[5,1,18,344,7,345,346,10,347],[5,2,18,340,12,348,342,14,349],[5,3,18,354,122,402,356,124,403],[5,4,18,350,17,351,352,20,353],[6,0,18,354,126,404,356,128,405],[6,1,18,344,7,345,346,10,347],[6,2,18,340,12,348,342,14,349],[6,3,18,354,126,404,356,128,405],[6,4,18,350,17,351,352,20,353],[7,0,18,354,130,406,356,132,407],[7,1,18,344,7,345,346,10,347],[7,2,18,340,12,348,342,14,349],[7,3,18,354,130,406,356,132,407],[7,4,18,350,17,351,352,20,353],[8,0,18,52,53,54,55,56,57],[8,1,18,344,7,345,346,10,347],[8,2,18,340,12,348,342,14,349],[8,3,18,52,53,54,55,56,57],[8,4,18,350,17,351,352,20,353],[0,0,20,340,1,341,342,4,343],[0,1,20,344,7,345,346,10,347],[0,2,20,340,134,408,342,136,409],[0,3,20,340,1,341,342,4,343],[0,4,20,350,17,351,352,20,353],[1,0,20,354,138,410,356,140,411],[1,1,20,344,7,345,346,10,347],[1,2,20,340,134,408,342,136,409],[1,3,20,354,138,410,356,140,411],[1,4,20,350,17,351,352,20,353],[2,0,20,354,142,412,356,144,413],[2,1,20,344,7,345,346,10,347],[2,2,20,340,134,408,342,136,409],[2,3,20,354,142,412,356,144,413],[2,4,20,350,17,351,352,20,353],[3,0,20,354,146,414,356,148,415],[3,1,20,344,7,345,346,10,347],[3,2,20,340,134,408,342,136,409],[3,3,20,354,146,414,356,148,415],[3,4,20,350,17,351,352,20,353],[4,0,20,354,150,416,356,152,417],[4,1,20,344,7,345,346,10,347],[4,2,20,340,134,408,342,136,409],[4,3,20,354,150,416,356,152,417],[4,4,20,350,17,351,352,20,353],[5,0,20,354,154,418,356,156,419],[5,1,20,344,7,345,346,10,347],[5,2,20,340,134,408,342,136,409],[5,3,20,354,154,418,356,156,419],[5,4,20,350,17,351,352,20,353],[6,0,20,354,158,420,356,160,421],[6,1,20,344,7,345,346,10,347],[6,2,20,340,134,408,342,136,409],[6,3,20,354,158,420,356,160,421],[6,4,20,350,17,351,352,20,353],[7,0,20,354,162,422,356,164,423],[7,1,20,344,7,345,346,10,347],[7,2,20,340,134,408,342,136,409],[7,3,20,354,162,422,356,164,423],[7,4,20,350,17,351,352,20,353],[8,0,20,52,53,54,55,56,57],[8,1,20,344,7,345,346,10,347],[8,2,20,340,134,408,342,136,409],[8,3,20,52,53,54,55,56,57],[8,4,20,350,17,351,352,20,353],[0,0,21,340,58,370,342,60,371],[0,1,21,344,62,372,346,64,373],[0,2,21,340,166,424,342,168,425],[0,3,21,340,58,370,342,60,371],[0,4,21,350,70,376,352,72,377],[1,0,21,354,170,426,356,172,427],[1,1,21,344,62,372,346,64,373],[1,2,21,340,166,424,342,168,425],[1,3,21,354,170,426,356,172,427],[1,4,21,350,70,376,352,72,377],[2,0,21,354,174,428,356,176,429],[2,1,21,344,62,372,346,64,373],[2,2,21,340,166,424,342,168,425],[2,3,21,354,174,428,356,176,429],[2,4,21,350,70,376,352,72,377],[3,0,21,354,178,430,356,180,431],[3,1,21,344,62,372,346,64,373],[3,2,21,340,166,424,342,168,425],[3,3,21,354,178,430,356,180,431],[3,4,21,350,70,376,352,72,377],[4,0,21,354,182,432,356,184,433],[4,1,21,344,62,372,346,64,373],[4,2,21,340,166,424,342,168,425],[4,3,21,354,182,432,356,184,433],[4,4,21,350,70,376,352,72,377],[5,0,21,354,186,434,356,188,435],[5,1,21,344,62,372,346,64,373],[5,2,21,340,166,424,342,168,425],[5,3,21,354,186,434,356,188,435],[5,4,21,350,70,376,352,72,377],[6,0,21,354,190,436,356,192,437],[6,1,21,344,62,372,346,64,373],[6,2,21,340,166,424,342,168,425],[6,3,21,354,190,436,356,192,437],[6,4,21,350,70,376,352,72,377],[7,0,21,354,194,438,356,196,439],[7,1,21,344,62,372,346,64,373],[7,2,21,340,166,424,342,168,425],[7,3,21,354,194,438,356,196,439],[7,4,21,350,70,376,352,72,377],[8,0,21,52,53,54,55,56,57],[8,1,21,344,62,372,346,64,373],[8,2,21,340,166,424,342,168,425],[8,3,21,52,53,54,55,56,57],[8,4,21,350,70,376,352,72,377],[0,0,22,340,102,392,342,104,393],[0,1,22,344,7,345,346,10,347],[0,2,22,340,134,408,342,136,409],[0,3,22,340,102,392,342,104,393],[0,4,22,350,17,351,352,20,353],[1,0,22,354,198,440,356,200,441],[1,1,22,344,7,345,346,10,347],[1,2,22,340,134,408,342,136,409],[1,3,22,354,198,440,356,200,441],[1,4,22,350,17,351,352,20,353],[2,0,22,354,202,442,356,204,443],[2,1,22,344,7,345,346,10,347],[2,2,22,340,134,408,342,136,409],[2,3,22,354,202,442,356,204,443],[2,4,22,350,17,351,352,20,353],[3,0,22,354,206,444,356,208,445],[3,1,22,344,7,345,346,10,347],[3,2,22,340,134,408,342,136,409],[3,3,22,354,206,444,356,208,445],[3,4,22,350,17,351,352,20,353],[4,0,22,354,210,446,356,212,447],[4,1,22,344,7,345,346,10,347],[4,2,22,340,134,408,342,136,409],[4,3,22,354,210,446,356,212,447],[4,4,22,350,17,351,352,20,353],[5,0,22,354,214,448,356,216,449],[5,1,22,344,7,345,346,10,347],[5,2,22,340,134,408,342,136,409],[5,3,22,354,214,448,356,216,449],[5,4,22,350,17,351,352,20,353],[6,0,22,354,218,450,356,220,451],[6,1,22,344,7,345,346,10,347],[6,2,22,340,134,408,342,136,409],[6,3,22,354,218,450,356,220,451],[6,4,22,350,17,351,352,20,353],[7,0,22,354,222,452,356,224,453],[7,1,22,344,7,345,346,10,347],[7,2,22,340,134,408,342,136,409],[7,3,22,354,222,452,356,224,453],[7,4,22,350,17,351,352,20,353],[8,0,22,52,53,54,55,56,57],[8,1,22,344,7,345,346,10,347],[8,2,22,340,134,408,342,136,409],[8,3,22,52,53,54,55,56,57],[8,4,22,350,17,351,352,20,353],[0,0,24,454,1,455,456,4,457],[0,1,24,458,7,459,460,10,461],[0,2,24,454,12,462,456,14,463],[0,3,24,454,1,455,456,4,457],[0,4,24,464,17,465,466,20,467],[1,0,24,468,23,469,470,26,471],[1,1,24,458,7,459,460,10,461],[1,2,24,454,12,462,456,14,463],[1,3,24,468,23,469,470,26,471],[1,4,24,464,17,465,466,20,467],[2,0,24,468,28,472,470,30,473],[2,1,24,458,7,459,460,10,461],[2,2,24,454,12,462,456,14,463],[2,3,24,468,28,472,470,30,473],[2,4,24,464,17,465,466,20,467],[3,0,24,468,32,474,470,34,475],[3,1,24,458,7,459,460,10,461],[3,2,24,454,12,462,456,14,463],[3,3,24,468,32,474,470,34,475],[3,4,24,464,17,465,466,20,467],[4,0,24,468,36,476,470,38,477],[4,1,24,458,7,459,460,10,461],[4,2,24,454,12,462,456,14,463],[4,3,24,468,36,476,470,38,477],[4,4,24,464,17,465,466,20,467],[5,0,24,468,40,478,470,42,479],[5,1,24,458,7,459,460,10,461],[5,2,24,454,12,462,456,14,463],[5,3,24,468,40,478,470,42,479],[5,4,24,464,17,465,466,20,467],[6,0,24,468,44,480,470,46,481],[6,1,24,458,7,459,460,10,461],[6,2,24,454,12,462,456,14,463],[6,3,24,468,44,480,470,46,481],[6,4,24,464,17,465,466,20,467],[7,0,24,468,48,482,470,50,483],[7,1,24,458,7,459,460,10,461],[7,2,24,454,12,462,456,14,463],[7,3,24,468,48,482,470,50,483],[7,4,24,464,17,465,466,20,467],[8,0,24,52,53,54,55,56,57],[8,1,24,458,7,459,460,10,461],[8,2,24,454,12,462,456,14,463],[8,3,24,52,53,54,55,56,57],[8,4,24,464,17,465,466,20,467],[0,0,25,454,58,484,456,60,485],[0,1,25,458,62,486,460,64,487],[0,2,25,454,66,488,456,68,489],[0,3,25,454,58,484,456,60,485],[0,4,25,464,70,490,466,72,491],[1,0,25,468,74,492,470,76,493],[1,1,25,458,62,486,460,64,487],[1,2,25,454,66,488,456,68,489],[1,3,25,468,74,492,470,76,493],[1,4,25,464,70,490,466,72,491],[2,0,25,468,78,494,470,80,495],[2,1,25,458,62,486,460,64,487],[2,2,25,454,66,488,456,68,489],[2,3,25,468,78,494,470,80,495],[2,4,25,464,70,490,466,72,491],[3,0,25,468,82,496,470,84,497],[3,1,25,458,62,486,460,64,487],[3,2,25,454,66,488,456,68,489],[3,3,25,468,82,496,470,84,497],[3,4,25,464,70,490,466,72,491],[4,0,25,468,86,498,470,88,499],[4,1,25,458,62,486,460,64,487],[4,2,25,454,66,488,456,68,489],[4,3,25,468,86,498,470,88,499],[4,4,25,464,70,490,466,72,491],[5,0,25,468,90,500,470,92,501],[5,1,25,458,62,486,460,64,487],[5,2,25,454,66,488,456,68,489],[5,3,25,468,90,500,470,92,501],[5,4,25,464,70,490,466,72,491],[6,0,25,468,94,502,470,96,503],[6,1,25,458,62,486,460,64,487],[6,2,25,454,66,488,456,68,489],[6,3,25,468,94,502,470,96,503],[6,4,25,464,70,490,466,72,491],[7,0,25,468,98,504,470,100,505],[7,1,25,458,62,486,460,64,487],[7,2,25,454,66,488,456,68,489],[7,3,25,468,98,504,470,100,505],[7,4,25,464,70,490,466,72,491],[8,0,25,52,53,54,55,56,57],[8,1,25,458,62,486,460,64,487],[8,2,25,454,66,488,456,68,489],[8,3,25,52,53,54,55,56,57],[8,4,25,464,70,490,466,72,491],[0,0,26,454,102,506,456,104,507],[0,1,26,458,7,459,460,10,461],[0,2,26,454,12,462,456,14,463],[0,3,26,454,102,506,456,104,507],[0,4,26,464,17,465,466,20,467],[1,0,26,468,106,508,470,108,509],[1,1,26,458,7,459,460,10,461],[1,2,26,454,12,462,456,14,463],[1,3,26,468,106,508,470,108,509],[1,4,26,464,17,465,466,20,467],[2,0,26,468,110,510,470,112,511],[2,1,26,458,7,459,460,10,461],[2,2,26,454,12,462,456,14,463],[2,3,26,468,110,510,470,112,511],[2,4,26,464,17,465,466,20,467],[3,0,26,468,114,512,470,116,513],[3,1,26,458,7,459,460,10,461],[3,2,26,454,12,462,456,14,463],[3,3,26,468,114,512,470,116,513],[3,4,26,464,17,465,466,20,467],[4,0,26,468,118,514,470,120,515],[4,1,26,458,7,459,460,10,461],[4,2,26,454,12,462,456,14,463],[4,3,26,468,118,514,470,120,515],[4,4,26,464,17,465,466,20,467],[5,0,26,468,122,516,470,124,517],[5,1,26,458,7,459,460,10,461],[5,2,26,454,12,462,456,14,463],[5,3,26,468,122,516,470,124,517],[5,4,26,464,17,465,466,20,467],[6,0,26,468,126,518,470,128,519],[6,1,26,458,7,459,460,10,461],[6,2,26,454,12,462,456,14,463],[6,3,26,468,126,518,470,128,519],[6,4,26,464,17,465,466,20,467],[7,0,26,468,130,520,470,132,521],[7,1,26,458,7,459,460,10,461],[7,2,26,454,12,462,456,14,463],[7,3,26,468,130,520,470,132,521],[7,4,26,464,17,465,466,20,467],[8,0,26,52,53,54,55,56,57],[8,1,26,458,7,459,460,10,461],[8,2,26,454,12,462,456,14,463],[8,3,26,52,53,54,55,56,57],[8,4,26,464,17,465,466,20,467],[0,0,28,454,1,455,456,4,457],[0,1,28,458,7,459,460,10,461],[0,2,28,454,134,522,456,136,523],[0,3,28,454,1,455,456,4,457],[0,4,28,464,17,465,466,20,467],[1,0,28,468,138,524,470,140,525],[1,1,28,458,7,459,460,10,461],[1,2,28,454,134,522,456,136,523],[1,3,28,468,138,524,470,140,525],[1,4,28,464,17,465,466,20,467],[2,0,28,468,142,526,470,144,527],[2,1,28,458,7,459,460,10,461],[2,2,28,454,134,522,456,136,523],[2,3,28,468,142,526,470,144,527],[2,4,28,464,17,465,466,20,467],[3,0,28,468,146,528,470,148,529],[3,1,28,458,7,459,460,10,461],[3,2,28,454,134,522,456,136,523],[3,3,28,468,146,528,470,148,529],[3,4,28,464,17,465,466,20,467],[4,0,28,468,150,530,470,152,531],[4,1,28,458,7,459,460,10,461],[4,2,28,454,134,522,456,136,523],[4,3,28,468,150,530,470,152,531],[4,4,28,464,17,465,466,20,467],[5,0,28,468,154,532,470,156,533],[5,1,28,458,7,459,460,10,461],[5,2,28,454,134,522,456,136,523],[5,3,28,468,154,532,470,156,533],[5,4,28,464,17,465,466,20,467],[6,0,28,468,158,534,470,160,535],[6,1,28,458,7,459,460,10,461],[6,2,28,454,134,522,456,136,523],[6,3,28,468,158,534,470,160,535],[6,4,28,464,17,465,466,20,467],[7,0,28,468,162,536,470,164,537],[7,1,28,458,7,459,460,10,461],[7,2,28,454,134,522,456,136,523],[7,3,28,468,162,536,470,164,537],[7,4,28,464,17,465,466,20,467],[8,0,28,52,53,54,55,56,57],[8,1,28,458,7,459,460,10,461],[8,2,28,454,134,522,456,136,523],[8,3,28,52,53,54,55,56,57],[8,4,28,464,17,465,466,20,467],[0,0,29,454,58,484,456,60,485],[0,1,29,458,62,486,460,64,487],[0,2,29,454,166,538,456,168,539],[0,3,29,454,58,484,456,60,485],[0,4,29,464,70,490,466,72,491],[1,0,29,468,170,540,470,172,541],[1,1,29,458,62,486,460,64,487],[1,2,29,454,166,538,456,168,539],[1,3,29,468,170,540,470,172,541],[1,4,29,464,70,490,466,72,491],[2,0,29,468,174,542,470,176,543],[2,1,29,458,62,486,460,64,487],[2,2,29,454,166,538,456,168,539],[2,3,29,468,174,542,470,176,543],[2,4,29,464,70,490,466,72,491],[3,0,29,468,178,544,470,180,545],[3,1,29,458,62,486,460,64,487],[3,2,29,454,166,538,456,168,539],[3,3,29,468,178,544,470,180,545],[3,4,29,464,70,490,466,72,491],[4,0,29,468,182,546,470,184,547],[4,1,29,458,62,486,460,64,487],[4,2,29,454,166,538,456,168,539],[4,3,29,468,182,546,470,184,547],[4,4,29,464,70,490,466,72,491],[5,0,29,468,186,548,470,188,549],[5,1,29,458,62,486,460,64,487],[5,2,29,454,166,538,456,168,539],[5,3,29,468,186,548,470,188,549],[5,4,29,464,70,490,466,72,491],[6,0,29,468,190,550,470,192,551],[6,1,29,458,62,486,460,64,487],[6,2,29,454,166,538,456,168,539],[6,3,29,468,190,550,470,192,551],[6,4,29,464,70,490,466,72,491],[7,0,29,468,194,552,470,196,553],[7,1,29,458,62,486,460,64,487],[7,2,29,454,166,538,456,168,539],[7,3,29,468,194,552,470,196,553],[7,4,29,464,70,490,466,72,491],[8,0,29,52,53,54,55,56,57],[8,1,29,458,62,486,460,64,487],[8,2,29,454,166,538,456,168,539],[8,3,29,52,53,54,55,56,57],[8,4,29,464,70,490,466,72,491],[0,0,30,454,102,506,456,104,507],[0,1,30,458,7,459,460,10,461],[0,2,30,454,134,522,456,136,523],[0,3,30,454,102,506,456,104,507],[0,4,30,464,17,465,466,20,467],[1,0,30,468,198,554,470,200,555],[1,1,30,458,7,459,460,10,461],[1,2,30,454,134,522,456,136,523],[1,3,30,468,198,554,470,200,555],[1,4,30,464,17,465,466,20,467],[2,0,30,468,202,556,470,204,557],[2,1,30,458,7,459,460,10,461],[2,2,30,454,134,522,456,136,523],[2,3,30,468,202,556,470,204,557],[2,4,30,464,17,465,466,20,467],[3,0,30,468,206,558,470,208,559],[3,1,30,458,7,459,460,10,461],[3,2,30,454,134,522,456,136,523],[3,3,30,468,206,558,470,208,559],[3,4,30,464,17,465,466,20,467],[4,0,30,468,210,560,470,212,561],[4,1,30,458,7,459,460,10,461],[4,2,30,454,134,522,456,136,523],[4,3,30,468,210,560,470,212,561],[4,4,30,464,17,465,466,20,467],[5,0,30,468,214,562,470,216,563],[5,1,30,458,7,459,460,10,461],[5,2,30,454,134,522,456,136,523],[5,3,30,468,214,562,470,216,563],[5,4,30,464,17,465,466,20,467],[6,0,30,468,218,564,470,220,565],[6,1,30,458,7,459,460,10,461],[6,2,30,454,134,522,456,136,523],[6,3,30,468,218,564,470,220,565],[6,4,30,464,17,465,466,20,467],[7,0,30,468,222,566,470,224,567],[7,1,30,458,7,459,460,10,461],[7,2,30,454,134,522,456,136,523],[7,3,30,468,222,566,470,224,567],[7,4,30,464,17,465,466,20,467],[8,0,30,52,53,54,55,56,57],[8,1,30,458,7,459,460,10,461],[8,2,30,454,134,522,456,136,523],[8,3,30,52,53,54,55,56,57],[8,4,30,464,17,465,466,20,467],[0,0,32,568,1,569,570,4,571],[0,1,32,572,7,573,574,10,575],[0,2,32,568,12,576,570,14,577],[0,3,32,568,1,569,570,4,571],[0,4,32,578,17,579,580,20,581],[1,0,32,582,23,583,584,26,585],[1,1,32,572,7,573,574,10,575],[1,2,32,568,12,576,570,14,577],[1,3,32,582,23,583,584,26,585],[1,4,32,578,17,579,580,20,581],[2,0,32,582,28,586,584,30,587],[2,1,32,572,7,573,574,10,575],[2,2,32,568,12,576,570,14,577],[2,3,32,582,28,586,584,30,587],[2,4,32,578,17,579,580,20,581],[3,0,32,582,32,588,584,34,589],[3,1,32,572,7,573,574,10,575],[3,2,32,568,12,576,570,14,577],[3,3,32,582,32,588,584,34,589],[3,4,32,578,17,579,580,20,581],[4,0,32,582,36,590,584,38,591],[4,1,32,572,7,573,574,10,575],[4,2,32,568,12,576,570,14,577],[4,3,32,582,36,590,584,38,591],[4,4,32,578,17,579,580,20,581],[5,0,32,582,40,592,584,42,593],[5,1,32,572,7,573,574,10,575],[5,2,32,568,12,576,570,14,577],[5,3,32,582,40,592,584,42,593],[5,4,32,578,17,579,580,20,581],[6,0,32,582,44,594,584,46,595],[6,1,32,572,7,573,574,10,575],[6,2,32,568,12,576,570,14,577],[6,3,32,582,44,594,584,46,595],[6,4,32,578,17,579,580,20,581],[7,0,32,582,48,596,584,50,597],[7,1,32,572,7,573,574,10,575],[7,2,32,568,12,576,570,14,577],[7,3,32,582,48,596,584,50,597],[7,4,32,578,17,579,580,20,581],[8,0,32,52,53,54,55,56,57],[8,1,32,572,7,573,574,10,575],[8,2,32,568,12,576,570,14,577],[8,3,32,52,53,54,55,56,57],[8,4,32,578,17,579,580,20,581],[0,0,33,568,58,598,570,60,599],[0,1,33,572,62,600,574,64,601],[0,2,33,568,66,602,570,68,603],[0,3,33,568,58,598,570,60,599],[0,4,33,578,70,604,580,72,605],[1,0,33,582,74,606,584,76,607],[1,1,33,572,62,600,574,64,601],[1,2,33,568,66,602,570,68,603],[1,3,33,582,74,606,584,76,607],[1,4,33,578,70,604,580,72,605],[2,0,33,582,78,608,584,80,609],[2,1,33,572,62,600,574,64,601],[2,2,33,568,66,602,570,68,603],[2,3,33,582,78,608,584,80,609],[2,4,33,578,70,604,580,72,605],[3,0,33,582,82,610,584,84,611],[3,1,33,572,62,600,574,64,601],[3,2,33,568,66,602,570,68,603],[3,3,33,582,82,610,584,84,611],[3,4,33,578,70,604,580,72,605],[4,0,33,582,86,612,584,88,613],[4,1,33,572,62,600,574,64,601],[4,2,33,568,66,602,570,68,603],[4,3,33,582,86,612,584,88,613],[4,4,33,578,70,604,580,72,605],[5,0,33,582,90,614,584,92,615],[5,1,33,572,62,600,574,64,601],[5,2,33,568,66,602,570,68,603],[5,3,33,582,90,614,584,92,615],[5,4,33,578,70,604,580,72,605],[6,0,33,582,94,616,584,96,617],[6,1,33,572,62,600,574,64,601],[6,2,33,568,66,602,570,68,603],[6,3,33,582,94,616,584,96,617],[6,4,33,578,70,604,580,72,605],[7,0,33,582,98,618,584,100,619],[7,1,33,572,62,600,574,64,601],[7,2,33,568,66,602,570,68,603],[7,3,33,582,98,618,584,100,619],[7,4,33,578,70,604,580,72,605],[8,0,33,52,53,54,55,56,57],[8,1,33,572,62,600,574,64,601],[8,2,33,568,66,602,570,68,603],[8,3,33,52,53,54,55,56,57],[8,4,33,578,70,604,580,72,605],[0,0,34,568,102,620,570,104,621],[0,1,34,572,7,573,574,10,575],[0,2,34,568,12,576,570,14,577],[0,3,34,568,102,620,570,104,621],[0,4,34,578,17,579,580,20,581],[1,0,34,582,106,622,584,108,623],[1,1,34,572,7,573,574,10,575],[1,2,34,568,12,576,570,14,577],[1,3,34,582,106,622,584,108,623],[1,4,34,578,17,579,580,20,581],[2,0,34,582,110,624,584,112,625],[2,1,34,572,7,573,574,10,575],[2,2,34,568,12,576,570,14,577],[2,3,34,582,110,624,584,112,625],[2,4,34,578,17,579,580,20,581],[3,0,34,582,114,626,584,116,627],[3,1,34,572,7,573,574,10,575],[3,2,34,568,12,576,570,14,577],[3,3,34,582,114,626,584,116,627],[3,4,34,578,17,579,580,20,581],[4,0,34,582,118,628,584,120,629],[4,1,34,572,7,573,574,10,575],[4,2,34,568,12,576,570,14,577],[4,3,34,582,118,628,584,120,629],[4,4,34,578,17,579,580,20,581],[5,0,34,582,122,630,584,124,631],[5,1,34,572,7,573,574,10,575],[5,2,34,568,12,576,570,14,577],[5,3,34,582,122,630,584,124,631],[5,4,34,578,17,579,580,20,581],[6,0,34,582,126,632,584,128,633],[6,1,34,572,7,573,574,10,575],[6,2,34,568,12,576,570,14,577],[6,3,34,582,126,632,584,128,633],[6,4,34,578,17,579,580,20,581],[7,0,34,582,130,634,584,132,635],[7,1,34,572,7,573,574,10,575],[7,2,34,568,12,576,570,14,577],[7,3,34,582,130,634,584,132,635],[7,4,34,578,17,579,580,20,581],[8,0,34,52,53,54,55,56,57],[8,1,34,572,7,573,574,10,575],[8,2,34,568,12,576,570,14,577],[8,3,34,52,53,54,55,56,57],[8,4,34,578,17,579,580,20,581],[0,0,36,568,1,569,570,4,571],[0,1,36,572,7,573,574,10,575],[0,2,36,568,134,636,570,136,637],[0,3,36,568,1,569,570,4,571],[0,4,36,578,17,579,580,20,581],[1,0,36,582,138,638,584,140,639],[1,1,36,572,7,573,574,10,575],[1,2,36,568,134,636,570,136,637],[1,3,36,582,138,638,584,140,639],[1,4,36,578,17,579,580,20,581],[2,0,36,582,142,640,584,144,641],[2,1,36,572,7,573,574,10,575],[2,2,36,568,134,636,570,136,637],[2,3,36,582,142,640,584,144,641],[2,4,36,578,17,579,580,20,581],[3,0,36,582,146,642,584,148,643],[3,1,36,572,7,573,574,10,575],[3,2,36,568,134,636,570,136,637],[3,3,36,582,146,642,584,148,643],[3,4,36,578,17,579,580,20,581],[4,0,36,582,150,644,584,152,645],[4,1,36,572,7,573,574,10,575],[4,2,36,568,134,636,570,136,637],[4,3,36,582,150,644,584,152,645],[4,4,36,578,17,579,580,20,581],[5,0,36,582,154,646,584,156,647],[5,1,36,572,7,573,574,10,575],[5,2,36,568,134,636,570,136,637],[5,3,36,582,154,646,584,156,647],[5,4,36,578,17,579,580,20,581],[6,0,36,582,158,648,584,160,649],[6,1,36,572,7,573,574,10,575],[6,2,36,568,134,636,570,136,637],[6,3,36,582,158,648,584,160,649],[6,4,36,578,17,579,580,20,581],[7,0,36,582,162,650,584,164,651],[7,1,36,572,7,573,574,10,575],[7,2,36,568,134,636,570,136,637],[7,3,36,582,162,650,584,164,651],[7,4,36,578,17,579,580,20,581],[8,0,36,52,53,54,55,56,57],[8,1,36,572,7,573,574,10,575],[8,2,36,568,134,636,570,136,637],[8,3,36,52,53,54,55,56,57],[8,4,36,578,17,579,580,20,581],[0,0,37,568,58,598,570,60,599],[0,1,37,572,62,600,574,64,601],[0,2,37,568,166,652,570,168,653],[0,3,37,568,58,598,570,60,599],[0,4,37,578,70,604,580,72,605],[1,0,37,582,170,654,584,172,655],[1,1,37,572,62,600,574,64,601],[1,2,37,568,166,652,570,168,653],[1,3,37,582,170,654,584,172,655],[1,4,37,578,70,604,580,72,605],[2,0,37,582,174,656,584,176,657],[2,1,37,572,62,600,574,64,601],[2,2,37,568,166,652,570,168,653],[2,3,37,582,174,656,584,176,657],[2,4,37,578,70,604,580,72,605],[3,0,37,582,178,658,584,180,659],[3,1,37,572,62,600,574,64,601],[3,2,37,568,166,652,570,168,653],[3,3,37,582,178,658,584,180,659],[3,4,37,578,70,604,580,72,605],[4,0,37,582,182,660,584,184,661],[4,1,37,572,62,600,574,64,601],[4,2,37,568,166,652,570,168,653],[4,3,37,582,182,660,584,184,661],[4,4,37,578,70,604,580,72,605],[5,0,37,582,186,662,584,188,663],[5,1,37,572,62,600,574,64,601],[5,2,37,568,166,652,570,168,653],[5,3,37,582,186,662,584,188,663],[5,4,37,578,70,604,580,72,605],[6,0,37,582,190,664,584,192,665],[6,1,37,572,62,600,574,64,601],[6,2,37,568,166,652,570,168,653],[6,3,37,582,190,664,584,192,665],[6,4,37,578,70,604,580,72,605],[7,0,37,582,194,666,584,196,667],[7,1,37,572,62,600,574,64,601],[7,2,37,568,166,652,570,168,653],[7,3,37,582,194,666,584,196,667],[7,4,37,578,70,604,580,72,605],[8,0,37,52,53,54,55,56,57],[8,1,37,572,62,600,574,64,601],[8,2,37,568,166,652,570,168,653],[8,3,37,52,53,54,55,56,57],[8,4,37,578,70,604,580,72,605],[0,0,38,568,102,620,570,104,621],[0,1,38,572,7,573,574,10,575],[0,2,38,568,134,636,570,136,637],[0,3,38,568,102,620,570,104,621],[0,4,38,578,17,579,580,20,581],[1,0,38,582,198,668,584,200,669],[1,1,38,572,7,573,574,10,575],[1,2,38,568,134,636,570,136,637],[1,3,38,582,198,668,584,200,669],[1,4,38,578,17,579,580,20,581],[2,0,38,582,202,670,584,204,671],[2,1,38,572,7,573,574,10,575],[2,2,38,568,134,636,570,136,637],[2,3,38,582,202,670,584,204,671],[2,4,38,578,17,579,580,20,581],[3,0,38,582,206,672,584,208,673],[3,1,38,572,7,573,574,10,575],[3,2,38,568,134,636,570,136,637],[3,3,38,582,206,672,584,208,673],[3,4,38,578,17,579,580,20,581],[4,0,38,582,210,674,584,212,675],[4,1,38,572,7,573,574,10,575],[4,2,38,568,134,636,570,136,637],[4,3,38,582,210,674,584,212,675],[4,4,38,578,17,579,580,20,581],[5,0,38,582,214,676,584,216,677],[5,1,38,572,7,573,574,10,575],[5,2,38,568,134,636,570,136,637],[5,3,38,582,214,676,584,216,677],[5,4,38,578,17,579,580,20,581],[6,0,38,582,218,678,584,220,679],[6,1,38,572,7,573,574,10,575],[6,2,38,568,134,636,570,136,637],[6,3,38,582,218,678,584,220,679],[6,4,38,578,17,579,580,20,581],[7,0,38,582,222,680,584,224,681],[7,1,38,572,7,573,574,10,575],[7,2,38,568,134,636,570,136,637],[7,3,38,582,222,680,584,224,681],[7,4,38,578,17,579,580,20,581],[8,0,38,52,53,54,55,56,57],[8,1,38,572,7,573,574,10,575],[8,2,38,568,134,636,570,136,637],[8,3,38,52,53,54,55,56,57],[8,4,38,578,17,579,580,20,581],[0,0,40,682,1,683,684,4,685],[0,1,40,686,7,687,688,10,689],[0,2,40,682,12,690,684,14,691],[0,3,40,682,1,683,684,4,685],[0,4,40,692,17,693,694,20,695],[1,0,40,696,23,697,698,26,699],[1,1,40,686,7,687,688,10,689],[1,2,40,682,12,690,684,14,691],[1,3,40,696,23,697,698,26,699],[1,4,40,692,17,693,694,20,695],[2,0,40,696,28,700,698,30,701],[2,1,40,686,7,687,688,10,689],[2,2,40,682,12,690,684,14,691],[2,3,40,696,28,700,698,30,701],[2,4,40,692,17,693,694,20,695],[3,0,40,696,32,702,698,34,703],[3,1,40,686,7,687,688,10,689],[3,2,40,682,12,690,684,14,691],[3,3,40,696,32,702,698,34,703],[3,4,40,692,17,693,694,20,695],[4,0,40,696,36,704,698,38,705],[4,1,40,686,7,687,688,10,689],[4,2,40,682,12,690,684,14,691],[4,3,40,696,36,704,698,38,705],[4,4,40,692,17,693,694,20,695],[5,0,40,696,40,706,698,42,707],[5,1,40,686,7,687,688,10,689],[5,2,40,682,12,690,684,14,691],[5,3,40,696,40,706,698,42,707],[5,4,40,692,17,693,694,20,695],[6,0,40,696,44,708,698,46,709],[6,1,40,686,7,687,688,10,689],[6,2,40,682,12,690,684,14,691],[6,3,40,696,44,708,698,46,709],[6,4,40,692,17,693,694,20,695],[7,0,40,696,48,710,698,50,711],[7,1,40,686,7,687,688,10,689],[7,2,40,682,12,690,684,14,691],[7,3,40,696,48,710,698,50,711],[7,4,40,692,17,693,694,20,695],[8,0,40,52,53,54,55,56,57],[8,1,40,686,7,687,688,10,689],[8,2,40,682,12,690,684,14,691],[8,3,40,52,53,54,55,56,57],[8,4,40,692,17,693,694,20,695],[0,0,41,682,58,712,684,60,713],[0,1,41,686,62,714,688,64,715],[0,2,41,682,66,716,684,68,717],[0,3,41,682,58,712,684,60,713],[0,4,41,692,70,718,694,72,719],[1,0,41,696,74,720,698,76,721],[1,1,41,686,62,714,688,64,715],[1,2,41,682,66,716,684,68,717],[1,3,41,696,74,720,698,76,721],[1,4,41,692,70,718,694,72,719],[2,0,41,696,78,722,698,80,723],[2,1,41,686,62,714,688,64,715],[2,2,41,682,66,716,684,68,717],[2,3,41,696,78,722,698,80,723],[2,4,41,692,70,718,694,72,719],[3,0,41,696,82,724,698,84,725],[3,1,41,686,62,714,688,64,715],[3,2,41,682,66,716,684,68,717],[3,3,41,696,82,724,698,84,725],[3,4,41,692,70,718,694,72,719],[4,0,41,696,86,726,698,88,727],[4,1,41,686,62,714,688,64,715],[4,2,41,682,66,716,684,68,717],[4,3,41,696,86,726,698,88,727],[4,4,41,692,70,718,694,72,719],[5,0,41,696,90,728,698,92,729],[5,1,41,686,62,714,688,64,715],[5,2,41,682,66,716,684,68,717],[5,3,41,696,90,728,698,92,729],[5,4,41,692,70,718,694,72,719],[6,0,41,696,94,730,698,96,731],[6,1,41,686,62,714,688,64,715],[6,2,41,682,66,716,684,68,717],[6,3,41,696,94,730,698,96,731],[6,4,41,692,70,718,694,72,719],[7,0,41,696,98,732,698,100,733],[7,1,41,686,62,714,688,64,715],[7,2,41,682,66,716,684,68,717],[7,3,41,696,98,732,698,100,733],[7,4,41,692,70,718,694,72,719],[8,0,41,52,53,54,55,56,57],[8,1,41,686,62,714,688,64,715],[8,2,41,682,66,716,684,68,717],[8,3,41,52,53,54,55,56,57],[8,4,41,692,70,718,694,72,719],[0,0,42,682,102,734,684,104,735],[0,1,42,686,7,687,688,10,689],[0,2,42,682,12,690,684,14,691],[0,3,42,682,102,734,684,104,735],[0,4,42,692,17,693,694,20,695],[1,0,42,696,106,736,698,108,737],[1,1,42,686,7,687,688,10,689],[1,2,42,682,12,690,684,14,691],[1,3,42,696,106,736,698,108,737],[1,4,42,692,17,693,694,20,695],[2,0,42,696,110,738,698,112,739],[2,1,42,686,7,687,688,10,689],[2,2,42,682,12,690,684,14,691],[2,3,42,696,110,738,698,112,739],[2,4,42,692,17,693,694,20,695],[3,0,42,696,114,740,698,116,741],[3,1,42,686,7,687,688,10,689],[3,2,42,682,12,690,684,14,691],[3,3,42,696,114,740,698,116,741],[3,4,42,692,17,693,694,20,695],[4,0,42,696,118,742,698,120,743],[4,1,42,686,7,687,688,10,689],[4,2,42,682,12,690,684,14,691],[4,3,42,696,118,742,698,120,743],[4,4,42,692,17,693,694,20,695],[5,0,42,696,122,744,698,124,745],[5,1,42,686,7,687,688,10,689],[5,2,42,682,12,690,684,14,691],[5,3,42,696,122,744,698,124,745],[5,4,42,692,17,693,694,20,695],[6,0,42,696,126,746,698,128,747],[6,1,42,686,7,687,688,10,689],[6,2,42,682,12,690,684,14,691],[6,3,42,696,126,746,698,128,747],[6,4,42,692,17,693,694,20,695],[7,0,42,696,130,748,698,132,749],[7,1,42,686,7,687,688,10,689],[7,2,42,682,12,690,684,14,691],[7,3,42,696,130,748,698,132,749],[7,4,42,692,17,693,694,20,695],[8,0,42,52,53,54,55,56,57],[8,1,42,686,7,687,688,10,689],[8,2,42,682,12,690,684,14,691],[8,3,42,52,53,54,55,56,57],[8,4,42,692,17,693,694,20,695],[0,0,44,682,1,683,684,4,685],[0,1,44,686,7,687,688,10,689],[0,2,44,682,134,750,684,136,751],[0,3,44,682,1,683,684,4,685],[0,4,44,692,17,693,694,20,695],[1,0,44,696,138,752,698,140,753],[1,1,44,686,7,687,688,10,689],[1,2,44,682,134,750,684,136,751],[1,3,44,696,138,752,698,140,753],[1,4,44,692,17,693,694,20,695],[2,0,44,696,142,754,698,144,755],[2,1,44,686,7,687,688,10,689],[2,2,44,682,134,750,684,136,751],[2,3,44,696,142,754,698,144,755],[2,4,44,692,17,693,694,20,695],[3,0,44,696,146,756,698,148,757],[3,1,44,686,7,687,688,10,689],[3,2,44,682,134,750,684,136,751],[3,3,44,696,146,756,698,148,757],[3,4,44,692,17,693,694,20,695],[4,0,44,696,150,758,698,152,759],[4,1,44,686,7,687,688,10,689],[4,2,44,682,134,750,684,136,751],[4,3,44,696,150,758,698,152,759],[4,4,44,692,17,693,694,20,695],[5,0,44,696,154,760,698,156,761],[5,1,44,686,7,687,688,10,689],[5,2,44,682,134,750,684,136,751],[5,3,44,696,154,760,698,156,761],[5,4,44,692,17,693,694,20,695],[6,0,44,696,158,762,698,160,763],[6,1,44,686,7,687,688,10,689],[6,2,44,682,134,750,684,136,751],[6,3,44,696,158,762,698,160,763],[6,4,44,692,17,693,694,20,695],[7,0,44,696,162,764,698,164,765],[7,1,44,686,7,687,688,10,689],[7,2,44,682,134,750,684,136,751],[7,3,44,696,162,764,698,164,765],[7,4,44,692,17,693,694,20,695],[8,0,44,52,53,54,55,56,57],[8,1,44,686,7,687,688,10,689],[8,2,44,682,134,750,684,136,751],[8,3,44,52,53,54,55,56,57],[8,4,44,692,17,693,694,20,695],[0,0,45,682,58,712,684,60,713],[0,1,45,686,62,714,688,64,715],[0,2,45,682,166,766,684,168,767],[0,3,45,682,58,712,684,60,713],[0,4,45,692,70,718,694,72,719],[1,0,45,696,170,768,698,172,769],[1,1,45,686,62,714,688,64,715],[1,2,45,682,166,766,684,168,767],[1,3,45,696,170,768,698,172,769],[1,4,45,692,70,718,694,72,719],[2,0,45,696,174,770,698,176,771],[2,1,45,686,62,714,688,64,715],[2,2,45,682,166,766,684,168,767],[2,3,45,696,174,770,698,176,771],[2,4,45,692,70,718,694,72,719],[3,0,45,696,178,772,698,180,773],[3,1,45,686,62,714,688,64,715],[3,2,45,682,166,766,684,168,767],[3,3,45,696,178,772,698,180,773],[3,4,45,692,70,718,694,72,719],[4,0,45,696,182,774,698,184,775],[4,1,45,686,62,714,688,64,715],[4,2,45,682,166,766,684,168,767],[4,3,45,696,182,774,698,184,775],[4,4,45,692,70,718,694,72,719],[5,0,45,696,186,776,698,188,777],[5,1,45,686,62,714,688,64,715],[5,2,45,682,166,766,684,168,767],[5,3,45,696,186,776,698,188,777],[5,4,45,692,70,718,694,72,719],[6,0,45,696,190,778,698,192,779],[6,1,45,686,62,714,688,64,715],[6,2,45,682,166,766,684,168,767],[6,3,45,696,190,778,698,192,779],[6,4,45,692,70,718,694,72,719],[7,0,45,696,194,780,698,196,781],[7,1,45,686,62,714,688,64,715],[7,2,45,682,166,766,684,168,767],[7,3,45,696,194,780,698,196,781],[7,4,45,692,70,718,694,72,719],[8,0,45,52,53,54,55,56,57],[8,1,45,686,62,714,688,64,715],[8,2,45,682,166,766,684,168,767],[8,3,45,52,53,54,55,56,57],[8,4,45,692,70,718,694,72,719],[0,0,46,682,102,734,684,104,735],[0,1,46,686,7,687,688,10,689],[0,2,46,682,134,750,684,136,751],[0,3,46,682,102,734,684,104,735],[0,4,46,692,17,693,694,20,695],[1,0,46,696,198,782,698,200,783],[1,1,46,686,7,687,688,10,689],[1,2,46,682,134,750,684,136,751],[1,3,46,696,198,782,698,200,783],[1,4,46,692,17,693,694,20,695],[2,0,46,696,202,784,698,204,785],[2,1,46,686,7,687,688,10,689],[2,2,46,682,134,750,684,136,751],[2,3,46,696,202,784,698,204,785],[2,4,46,692,17,693,694,20,695],[3,0,46,696,206,786,698,208,787],[3,1,46,686,7,687,688,10,689],[3,2,46,682,134,750,684,136,751],[3,3,46,696,206,786,698,208,787],[3,4,46,692,17,693,694,20,695],[4,0,46,696,210,788,698,212,789],[4,1,46,686,7,687,688,10,689],[4,2,46,682,134,750,684,136,751],[4,3,46,696,210,788,698,212,789],[4,4,46,692,17,693,694,20,695],[5,0,46,696,214,790,698,216,791],[5,1,46,686,7,687,688,10,689],[5,2,46,682,134,750,684,136,751],[5,3,46,696,214,790,698,216,791],[5,4,46,692,17,693,694,20,695],[6,0,46,696,218,792,698,220,793],[6,1,46,686,7,687,688,10,689],[6,2,46,682,134,750,684,136,751],[6,3,46,696,218,792,698,220,793],[6,4,46,692,17,693,694,20,695],[7,0,46,696,222,794,698,224,795],[7,1,46,686,7,687,688,10,689],[7,2,46,682,134,750,684,136,751],[7,3,46,696,222,794,698,224,795],[7,4,46,692,17,693,694,20,695],[8,0,46,52,53,54,55,56,57],[8,1,46,686,7,687,688,10,689],[8,2,46,682,134,750,684,136,751],[8,3,46,52,53,54,55,56,57],[8,4,46,692,17,693,694,20,695],[0,0,48,796,1,797,798,4,799],[0,1,48,800,7,801,802,10,803],[0,2,48,796,12,804,798,14,805],[0,3,48,796,1,797,798,4,799],[0,4,48,806,17,807,808,20,809],[1,0,48,810,23,811,812,26,813],[1,1,48,800,7,801,802,10,803],[1,2,48,796,12,804,798,14,805],[1,3,48,810,23,811,812,26,813],[1,4,48,806,17,807,808,20,809],[2,0,48,810,28,814,812,30,815],[2,1,48,800,7,801,802,10,803],[2,2,48,796,12,804,798,14,805],[2,3,48,810,28,814,812,30,815],[2,4,48,806,17,807,808,20,809],[3,0,48,810,32,816,812,34,817],[3,1,48,800,7,801,802,10,803],[3,2,48,796,12,804,798,14,805],[3,3,48,810,32,816,812,34,817],[3,4,48,806,17,807,808,20,809],[4,0,48,810,36,818,812,38,819],[4,1,48,800,7,801,802,10,803],[4,2,48,796,12,804,798,14,805],[4,3,48,810,36,818,812,38,819],[4,4,48,806,17,807,808,20,809],[5,0,48,810,40,820,812,42,821],[5,1,48,800,7,801,802,10,803],[5,2,48,796,12,804,798,14,805],[5,3,48,810,40,820,812,42,821],[5,4,48,806,17,807,808,20,809],[6,0,48,810,44,822,812,46,823],[6,1,48,800,7,801,802,10,803],[6,2,48,796,12,804,798,14,805],[6,3,48,810,44,822,812,46,823],[6,4,48,806,17,807,808,20,809],[7,0,48,810,48,824,812,50,825],[7,1,48,800,7,801,802,10,803],[7,2,48,796,12,804,798,14,805],[7,3,48,810,48,824,812,50,825],[7,4,48,806,17,807,808,20,809],[8,0,48,52,53,54,55,56,57],[8,1,48,800,7,801,802,10,803],[8,2,48,796,12,804,798,14,805],[8,3,48,52,53,54,55,56,57],[8,4,48,806,17,807,808,20,809],[0,0,49,796,58,826,798,60,827],[0,1,49,800,62,828,802,64,829],[0,2,49,796,66,830,798,68,831],[0,3,49,796,58,826,798,60,827],[0,4,49,806,70,832,808,72,833],[1,0,49,810,74,834,812,76,835],[1,1,49,800,62,828,802,64,829],[1,2,49,796,66,830,798,68,831],[1,3,49,810,74,834,812,76,835],[1,4,49,806,70,832,808,72,833],[2,0,49,810,78,836,812,80,837],[2,1,49,800,62,828,802,64,829],[2,2,49,796,66,830,798,68,831],[2,3,49,810,78,836,812,80,837],[2,4,49,806,70,832,808,72,833],[3,0,49,810,82,838,812,84,839],[3,1,49,800,62,828,802,64,829],[3,2,49,796,66,830,798,68,831],[3,3,49,810,82,838,812,84,839],[3,4,49,806,70,832,808,72,833],[4,0,49,810,86,840,812,88,841],[4,1,49,800,62,828,802,64,829],[4,2,49,796,66,830,798,68,831],[4,3,49,810,86,840,812,88,841],[4,4,49,806,70,832,808,72,833],[5,0,49,810,90,842,812,92,843],[5,1,49,800,62,828,802,64,829],[5,2,49,796,66,830,798,68,831],[5,3,49,810,90,842,812,92,843],[5,4,49,806,70,832,808,72,833],[6,0,49,810,94,844,812,96,845],[6,1,49,800,62,828,802,64,829],[6,2,49,796,66,830,798,68,831],[6,3,49,810,94,844,812,96,845],[6,4,49,806,70,832,808,72,833],[7,0,49,810,98,846,812,100,847],[7,1,49,800,62,828,802,64,829],[7,2,49,796,66,830,798,68,831],[7,3,49,810,98,846,812,100,847],[7,4,49,806,70,832,808,72,833],[8,0,49,52,53,54,55,56,57],[8,1,49,800,62,828,802,64,829],[8,2,49,796,66,830,798,68,831],[8,3,49,52,53,54,55,56,57],[8,4,49,806,70,832,808,72,833],[0,0,50,796,102,848,798,104,849],[0,1,50,800,7,801,802,10,803],[0,2,50,796,12,804,798,14,805],[0,3,50,796,102,848,798,104,849],[0,4,50,806,17,807,808,20,809],[1,0,50,810,106,850,812,108,851],[1,1,50,800,7,801,802,10,803],[1,2,50,796,12,804,798,14,805],[1,3,50,810,106,850,812,108,851],[1,4,50,806,17,807,808,20,809],[2,0,50,810,110,852,812,112,853],[2,1,50,800,7,801,802,10,803],[2,2,50,796,12,804,798,14,805],[2,3,50,810,110,852,812,112,853],[2,4,50,806,17,807,808,20,809],[3,0,50,810,114,854,812,116,855],[3,1,50,800,7,801,802,10,803],[3,2,50,796,12,804,798,14,805],[3,3,50,810,114,854,812,116,855],[3,4,50,806,17,807,808,20,809],[4,0,50,810,118,856,812,120,857],[4,1,50,800,7,801,802,10,803],[4,2,50,796,12,804,798,14,805],[4,3,50,810,118,856,812,120,857],[4,4,50,806,17,807,808,20,809],[5,0,50,810,122,858,812,124,859],[5,1,50,800,7,801,802,10,803],[5,2,50,796,12,804,798,14,805],[5,3,50,810,122,858,812,124,859],[5,4,50,806,17,807,808,20,809],[6,0,50,810,126,860,812,128,861],[6,1,50,800,7,801,802,10,803],[6,2,50,796,12,804,798,14,805],[6,3,50,810,126,860,812,128,861],[6,4,50,806,17,807,808,20,809],[7,0,50,810,130,862,812,132,863],[7,1,50,800,7,801,802,10,803],[7,2,50,796,12,804,798,14,805],[7,3,50,810,130,862,812,132,863],[7,4,50,806,17,807,808,20,809],[8,0,50,52,53,54,55,56,57],[8,1,50,800,7,801,802,10,803],[8,2,50,796,12,804,798,14,805],[8,3,50,52,53,54,55,56,57],[8,4,50,806,17,807,808,20,809],[0,0,52,796,1,797,798,4,799],[0,1,52,800,7,801,802,10,803],[0,2,52,796,134,864,798,136,865],[0,3,52,796,1,797,798,4,799],[0,4,52,806,17,807,808,20,809],[1,0,52,810,138,866,812,140,867],[1,1,52,800,7,801,802,10,803],[1,2,52,796,134,864,798,136,865],[1,3,52,810,138,866,812,140,867],[1,4,52,806,17,807,808,20,809],[2,0,52,810,142,868,812,144,869],[2,1,52,800,7,801,802,10,803],[2,2,52,796,134,864,798,136,865],[2,3,52,810,142,868,812,144,869],[2,4,52,806,17,807,808,20,809],[3,0,52,810,146,870,812,148,871],[3,1,52,800,7,801,802,10,803],[3,2,52,796,134,864,798,136,865],[3,3,52,810,146,870,812,148,871],[3,4,52,806,17,807,808,20,809],[4,0,52,810,150,872,812,152,873],[4,1,52,800,7,801,802,10,803],[4,2,52,796,134,864,798,136,865],[4,3,52,810,150,872,812,152,873],[4,4,52,806,17,807,808,20,809],[5,0,52,810,154,874,812,156,875],[5,1,52,800,7,801,802,10,803],[5,2,52,796,134,864,798,136,865],[5,3,52,810,154,874,812,156,875],[5,4,52,806,17,807,808,20,809],[6,0,52,810,158,876,812,160,877],[6,1,52,800,7,801,802,10,803],[6,2,52,796,134,864,798,136,865],[6,3,52,810,158,876,812,160,877],[6,4,52,806,17,807,808,20,809],[7,0,52,810,162,878,812,164,879],[7,1,52,800,7,801,802,10,803],[7,2,52,796,134,864,798,136,865],[7,3,52,810,162,878,812,164,879],[7,4,52,806,17,807,808,20,809],[8,0,52,52,53,54,55,56,57],[8,1,52,800,7,801,802,10,803],[8,2,52,796,134,864,798,136,865],[8,3,52,52,53,54,55,56,57],[8,4,52,806,17,807,808,20,809],[0,0,53,796,58,826,798,60,827],[0,1,53,800,62,828,802,64,829],[0,2,53,796,166,880,798,168,881],[0,3,53,796,58,826,798,60,827],[0,4,53,806,70,832,808,72,833],[1,0,53,810,170,882,812,172,883],[1,1,53,800,62,828,802,64,829],[1,2,53,796,166,880,798,168,881],[1,3,53,810,170,882,812,172,883],[1,4,53,806,70,832,808,72,833],[2,0,53,810,174,884,812,176,885],[2,1,53,800,62,828,802,64,829],[2,2,53,796,166,880,798,168,881],[2,3,53,810,174,884,812,176,885],[2,4,53,806,70,832,808,72,833],[3,0,53,810,178,886,812,180,887],[3,1,53,800,62,828,802,64,829],[3,2,53,796,166,880,798,168,881],[3,3,53,810,178,886,812,180,887],[3,4,53,806,70,832,808,72,833],[4,0,53,810,182,888,812,184,889],[4,1,53,800,62,828,802,64,829],[4,2,53,796,166,880,798,168,881],[4,3,53,810,182,888,812,184,889],[4,4,53,806,70,832,808,72,833],[5,0,53,810,186,890,812,188,891],[5,1,53,800,62,828,802,64,829],[5,2,53,796,166,880,798,168,881],[5,3,53,810,186,890,812,188,891],[5,4,53,806,70,832,808,72,833],[6,0,53,810,190,892,812,192,893],[6,1,53,800,62,828,802,64,829],[6,2,53,796,166,880,798,168,881],[6,3,53,810,190,892,812,192,893],[6,4,53,806,70,832,808,72,833],[7,0,53,810,194,894,812,196,895],[7,1,53,800,62,828,802,64,829],[7,2,53,796,166,880,798,168,881],[7,3,53,810,194,894,812,196,895],[7,4,53,806,70,832,808,72,833],[8,0,53,52,53,54,55,56,57],[8,1,53,800,62,828,802,64,829],[8,2,53,796,166,880,798,168,881],[8,3,53,52,53,54,55,56,57],[8,4,53,806,70,832,808,72,833],[0,0,54,796,102,848,798,104,849],[0,1,54,800,7,801,802,10,803],[0,2,54,796,134,864,798,136,865],[0,3,54,796,102,848,798,104,849],[0,4,54,806,17,807,808,20,809],[1,0,54,810,198,896,812,200,897],[1,1,54,800,7,801,802,10,803],[1,2,54,796,134,864,798,136,865],[1,3,54,810,198,896,812,200,897],[1,4,54,806,17,807,808,20,809],[2,0,54,810,202,898,812,204,899],[2,1,54,800,7,801,802,10,803],[2,2,54,796,134,864,798,136,865],[2,3,54,810,202,898,812,204,899],[2,4,54,806,17,807,808,20,809],[3,0,54,810,206,900,812,208,901],[3,1,54,800,7,801,802,10,803],[3,2,54,796,134,864,798,136,865],[3,3,54,810,206,900,812,208,901],[3,4,54,806,17,807,808,20,809],[4,0,54,810,210,902,812,212,903],[4,1,54,800,7,801,802,10,803],[4,2,54,796,134,864,798,136,865],[4,3,54,810,210,902,812,212,903],[4,4,54,806,17,807,808,20,809],[5,0,54,810,214,904,812,216,905],[5,1,54,800,7,801,802,10,803],[5,2,54,796,134,864,798,136,865],[5,3,54,810,214,904,812,216,905],[5,4,54,806,17,807,808,20,809],[6,0,54,810,218,906,812,220,907],[6,1,54,800,7,801,802,10,803],[6,2,54,796,134,864,798,136,865],[6,3,54,810,218,906,812,220,907],[6,4,54,806,17,807,808,20,809],[7,0,54,810,222,908,812,224,909],[7,1,54,800,7,801,802,10,803],[7,2,54,796,134,864,798,136,865],[7,3,54,810,222,908,812,224,909],[7,4,54,806,17,807,808,20,809],[8,0,54,52,53,54,55,56,57],[8,1,54,800,7,801,802,10,803],[8,2,54,796,134,864,798,136,865],[8,3,54,52,53,54,55,56,57],[8,4,54,806,17,807,808,20,809],[0,0,56,910,1,911,912,4,913],[0,1,56,914,7,915,916,10,917],[0,2,56,910,12,918,912,14,919],[0,3,56,910,1,911,912,4,913],[0,4,56,920,17,921,922,20,923],[1,0,56,924,23,925,926,26,927],[1,1,56,914,7,915,916,10,917],[1,2,56,910,12,918,912,14,919],[1,3,56,924,23,925,926,26,927],[1,4,56,920,17,921,922,20,923],[2,0,56,924,28,928,926,30,929],[2,1,56,914,7,915,916,10,917],[2,2,56,910,12,918,912,14,919],[2,3,56,924,28,928,926,30,929],[2,4,56,920,17,921,922,20,923],[3,0,56,924,32,930,926,34,931],[3,1,56,914,7,915,916,10,917],[3,2,56,910,12,918,912,14,919],[3,3,56,924,32,930,926,34,931],[3,4,56,920,17,921,922,20,923],[4,0,56,924,36,932,926,38,933],[4,1,56,914,7,915,916,10,917],[4,2,56,910,12,918,912,14,919],[4,3,56,924,36,932,926,38,933],[4,4,56,920,17,921,922,20,923],[5,0,56,924,40,934,926,42,935],[5,1,56,914,7,915,916,10,917],[5,2,56,910,12,918,912,14,919],[5,3,56,924,40,934,926,42,935],[5,4,56,920,17,921,922,20,923],[6,0,56,924,44,936,926,46,937],[6,1,56,914,7,915,916,10,917],[6,2,56,910,12,918,912,14,919],[6,3,56,924,44,936,926,46,937],[6,4,56,920,17,921,922,20,923],[7,0,56,924,48,938,926,50,939],[7,1,56,914,7,915,916,10,917],[7,2,56,910,12,918,912,14,919],[7,3,56,924,48,938,926,50,939],[7,4,56,920,17,921,922,20,923],[8,0,56,52,53,54,55,56,57],[8,1,56,914,7,915,916,10,917],[8,2,56,910,12,918,912,14,919],[8,3,56,52,53,54,55,56,57],[8,4,56,920,17,921,922,20,923],[0,0,57,910,58,940,912,60,941],[0,1,57,914,62,942,916,64,943],[0,2,57,910,66,944,912,68,945],[0,3,57,910,58,940,912,60,941],[0,4,57,920,70,946,922,72,947],[1,0,57,924,74,948,926,76,949],[1,1,57,914,62,942,916,64,943],[1,2,57,910,66,944,912,68,945],[1,3,57,924,74,948,926,76,949],[1,4,57,920,70,946,922,72,947],[2,0,57,924,78,950,926,80,951],[2,1,57,914,62,942,916,64,943],[2,2,57,910,66,944,912,68,945],[2,3,57,924,78,950,926,80,951],[2,4,57,920,70,946,922,72,947],[3,0,57,924,82,952,926,84,953],[3,1,57,914,62,942,916,64,943],[3,2,57,910,66,944,912,68,945],[3,3,57,924,82,952,926,84,953],[3,4,57,920,70,946,922,72,947],[4,0,57,924,86,954,926,88,955],[4,1,57,914,62,942,916,64,943],[4,2,57,910,66,944,912,68,945],[4,3,57,924,86,954,926,88,955],[4,4,57,920,70,946,922,72,947],[5,0,57,924,90,956,926,92,957],[5,1,57,914,62,942,916,64,943],[5,2,57,910,66,944,912,68,945],[5,3,57,924,90,956,926,92,957],[5,4,57,920,70,946,922,72,947],[6,0,57,924,94,958,926,96,959],[6,1,57,914,62,942,916,64,943],[6,2,57,910,66,944,912,68,945],[6,3,57,924,94,958,926,96,959],[6,4,57,920,70,946,922,72,947],[7,0,57,924,98,960,926,100,961],[7,1,57,914,62,942,916,64,943],[7,2,57,910,66,944,912,68,945],[7,3,57,924,98,960,926,100,961],[7,4,57,920,70,946,922,72,947],[8,0,57,52,53,54,55,56,57],[8,1,57,914,62,942,916,64,943],[8,2,57,910,66,944,912,68,945],[8,3,57,52,53,54,55,56,57],[8,4,57,920,70,946,922,72,947],[0,0,58,910,102,962,912,104,963],[0,1,58,914,7,915,916,10,917],[0,2,58,910,12,918,912,14,919],[0,3,58,910,102,962,912,104,963],[0,4,58,920,17,921,922,20,923],[1,0,58,924,106,964,926,108,965],[1,1,58,914,7,915,916,10,917],[1,2,58,910,12,918,912,14,919],[1,3,58,924,106,964,926,108,965],[1,4,58,920,17,921,922,20,923],[2,0,58,924,110,966,926,112,967],[2,1,58,914,7,915,916,10,917],[2,2,58,910,12,918,912,14,919],[2,3,58,924,110,966,926,112,967],[2,4,58,920,17,921,922,20,923],[3,0,58,924,114,968,926,116,969],[3,1,58,914,7,915,916,10,917],[3,2,58,910,12,918,912,14,919],[3,3,58,924,114,968,926,116,969],[3,4,58,920,17,921,922,20,923],[4,0,58,924,118,970,926,120,971],[4,1,58,914,7,915,916,10,917],[4,2,58,910,12,918,912,14,919],[4,3,58,924,118,970,926,120,971],[4,4,58,920,17,921,922,20,923],[5,0,58,924,122,972,926,124,973],[5,1,58,914,7,915,916,10,917],[5,2,58,910,12,918,912,14,919],[5,3,58,924,122,972,926,124,973],[5,4,58,920,17,921,922,20,923],[6,0,58,924,126,974,926,128,975],[6,1,58,914,7,915,916,10,917],[6,2,58,910,12,918,912,14,919],[6,3,58,924,126,974,926,128,975],[6,4,58,920,17,921,922,20,923],[7,0,58,924,130,976,926,132,977],[7,1,58,914,7,915,916,10,917],[7,2,58,910,12,918,912,14,919],[7,3,58,924,130,976,926,132,977],[7,4,58,920,17,921,922,20,923],[8,0,58,52,53,54,55,56,57],[8,1,58,914,7,915,916,10,917],[8,2,58,910,12,918,912,14,919],[8,3,58,52,53,54,55,56,57],[8,4,58,920,17,921,922,20,923],[0,0,60,910,1,911,912,4,913],[0,1,60,914,7,915,916,10,917],[0,2,60,910,134,978,912,136,979],[0,3,60,910,1,911,912,4,913],[0,4,60,920,17,921,922,20,923],[1,0,60,924,138,980,926,140,981],[1,1,60,914,7,915,916,10,917],[1,2,60,910,134,978,912,136,979],[1,3,60,924,138,980,926,140,981],[1,4,60,920,17,921,922,20,923],[2,0,60,924,142,982,926,144,983],[2,1,60,914,7,915,916,10,917],[2,2,60,910,134,978,912,136,979],[2,3,60,924,142,982,926,144,983],[2,4,60,920,17,921,922,20,923],[3,0,60,924,146,984,926,148,985],[3,1,60,914,7,915,916,10,917],[3,2,60,910,134,978,912,136,979],[3,3,60,924,146,984,926,148,985],[3,4,60,920,17,921,922,20,923],[4,0,60,924,150,986,926,152,987],[4,1,60,914,7,915,916,10,917],[4,2,60,910,134,978,912,136,979],[4,3,60,924,150,986,926,152,987],[4,4,60,920,17,921,922,20,923],[5,0,60,924,154,988,926,156,989],[5,1,60,914,7,915,916,10,917],[5,2,60,910,134,978,912,136,979],[5,3,60,924,154,988,926,156,989],[5,4,60,920,17,921,922,20,923],[6,0,60,924,158,990,926,160,991],[6,1,60,914,7,915,916,10,917],[6,2,60,910,134,978,912,136,979],[6,3,60,924,158,990,926,160,991],[6,4,60,920,17,921,922,20,923],[7,0,60,924,162,992,926,164,993],[7,1,60,914,7,915,916,10,917],[7,2,60,910,134,978,912,136,979],[7,3,60,924,162,992,926,164,993],[7,4,60,920,17,921,922,20,923],[8,0,60,52,53,54,55,56,57],[8,1,60,914,7,915,916,10,917],[8,2,60,910,134,978,912,136,979],[8,3,60,52,53,54,55,56,57],[8,4,60,920,17,921,922,20,923],[0,0,61,910,58,940,912,60,941],[0,1,61,914,62,942,916,64,943],[0,2,61,910,166,994,912,168,995],[0,3,61,910,58,940,912,60,941],[0,4,61,920,70,946,922,72,947],[1,0,61,924,170,996,926,172,997],[1,1,61,914,62,942,916,64,943],[1,2,61,910,166,994,912,168,995],[1,3,61,924,170,996,926,172,997],[1,4,61,920,70,946,922,72,947],[2,0,61,924,174,998,926,176,999],[2,1,61,914,62,942,916,64,943],[2,2,61,910,166,994,912,168,995],[2,3,61,924,174,998,926,176,999],[2,4,61,920,70,946,922,72,947],[3,0,61,924,178,1000,926,180,1001],[3,1,61,914,62,942,916,64,943],[3,2,61,910,166,994,912,168,995],[3,3,61,924,178,1000,926,180,1001],[3,4,61,920,70,946,922,72,947],[4,0,61,924,182,1002,926,184,1003],[4,1,61,914,62,942,916,64,943],[4,2,61,910,166,994,912,168,995],[4,3,61,924,182,1002,926,184,1003],[4,4,61,920,70,946,922,72,947],[5,0,61,924,186,1004,926,188,1005],[5,1,61,914,62,942,916,64,943],[5,2,61,910,166,994,912,168,995],[5,3,61,924,186,1004,926,188,1005],[5,4,61,920,70,946,922,72,947],[6,0,61,924,190,1006,926,192,1007],[6,1,61,914,62,942,916,64,943],[6,2,61,910,166,994,912,168,995],[6,3,61,924,190,1006,926,192,1007],[6,4,61,920,70,946,922,72,947],[7,0,61,924,194,1008,926,196,1009],[7,1,61,914,62,942,916,64,943],[7,2,61,910,166,994,912,168,995],[7,3,61,924,194,1008,926,196,1009],[7,4,61,920,70,946,922,72,947],[8,0,61,52,53,54,55,56,57],[8,1,61,914,62,942,916,64,943],[8,2,61,910,166,994,912,168,995],[8,3,61,52,53,54,55,56,57],[8,4,61,920,70,946,922,72,947],[0,0,62,910,102,962,912,104,963],[0,1,62,914,7,915,916,10,917],[0,2,62,910,134,978,912,136,979],[0,3,62,910,102,962,912,104,963],[0,4,62,920,17,921,922,20,923],[1,0,62,924,198,1010,926,200,1011],[1,1,62,914,7,915,916,10,917],[1,2,62,910,134,978,912,136,979],[1,3,62,924,198,1010,926,200,1011],[1,4,62,920,17,921,922,20,923],[2,0,62,924,202,1012,926,204,1013],[2,1,62,914,7,915,916,10,917],[2,2,62,910,134,978,912,136,979],[2,3,62,924,202,1012,926,204,1013],[2,4,62,920,17,921,922,20,923],[3,0,62,924,206,1014,926,208,1015],[3,1,62,914,7,915,916,10,917],[3,2,62,910,134,978,912,136,979],[3,3,62,924,206,1014,926,208,1015],[3,4,62,920,17,921,922,20,923],[4,0,62,924,210,1016,926,212,1017],[4,1,62,914,7,915,916,10,917],[4,2,62,910,134,978,912,136,979],[4,3,62,924,210,1016,926,212,1017],[4,4,62,920,17,921,922,20,923],[5,0,62,924,214,1018,926,216,1019],[5,1,62,914,7,915,916,10,917],[5,2,62,910,134,978,912,136,979],[5,3,62,924,214,1018,926,216,1019],[5,4,62,920,17,921,922,20,923],[6,0,62,924,218,1020,926,220,1021],[6,1,62,914,7,915,916,10,917],[6,2,62,910,134,978,912,136,979],[6,3,62,924,218,1020,926,220,1021],[6,4,62,920,17,921,922,20,923],[7,0,62,924,222,1022,926,224,1023],[7,1,62,914,7,915,916,10,917],[7,2,62,910,134,978,912,136,979],[7,3,62,924,222,1022,926,224,1023],[7,4,62,920,17,921,922,20,923],[8,0,62,52,53,54,55,56,57],[8,1,62,914,7,915,916,10,917],[8,2,62,910,134,978,912,136,979],[8,3,62,52,53,54,55,56,57],[8,4,62,920,17,921,922,20,923]],"postfx":{"hdrManifestSha256":"c16aa138e216e842bac0b5c46a146430af0d82c09b6208479561fcf7cc41c603","ldrManifestSha256":"27b3841f0b16d751ce9fe6dda36b3f71d7858721c2e40cb1736f541a306c4416","hdr":{"gtao_horizon_occlusion":{"variantId":"gtao_horizon_occlusion","kind":"gtao_horizon_occlusion","enabled":true,"textureBindingCount":2,"glslSha256":"50c47facfdef0dc4687e695c65071b00f34fa9e92e3cc74820c0d36934016fa8","wgslSha256":"43b159f3a064d2baef774b6a7262d6f3d2635cb25bbecab383a73d02ed2013f1","combinedSha256":"f111c9f55beaccc3d6dd5321f2b745e3b249b43493a76c90785cd61a5cf1ea8e"},"bloom_masked_bright":{"variantId":"bloom_masked_bright","kind":"bloom_masked_bright","enabled":true,"textureBindingCount":2,"glslSha256":"391093929adb253fd344f9e2fa0d7abd48ee20c135e73a6fb4e421274f99fe58","wgslSha256":"d8ceb539d04c31f0cad8aa5328429ba45526b115f8d99b87ac02311caa5f1b33","combinedSha256":"db9fe2d6c109d088aeb80c62db8d9f9f237c68583ecdbfff70b1e397245b7a2d"},"bloom_downsample":{"variantId":"bloom_downsample","kind":"bloom_downsample","enabled":true,"textureBindingCount":1,"glslSha256":"1eac245eec9c1b7ba81176d97467e2912e316e503549575a82262590fcf34da4","wgslSha256":"08f793a29abcce9a75c19c564320a4ab3887df45c6cd21cb5ce2d2fad59c6c0a","combinedSha256":"ffe32a44b97b7fec54695e7a938ee56608eac5810e7054e65f6efabc60900870"},"bloom_separable_blur":{"variantId":"bloom_separable_blur","kind":"bloom_separable_blur","enabled":true,"textureBindingCount":1,"glslSha256":"f6b18b1aa3cb629bb50b9d7eaba73a06cd7620db6d222666e19e66d4a9181d56","wgslSha256":"d479a2248c4dc35f765f9379832cdbe983f56852ce6f17a86d6431af778c5810","combinedSha256":"588b0a6b5e859bac6f07e11f353a65e2f9072da295c6baf91a38f781319c5cef"},"bloom_upsample":{"variantId":"bloom_upsample","kind":"bloom_upsample","enabled":true,"textureBindingCount":1,"glslSha256":"b95bb74002c8d68dfecd34b4603a2bb5a4506cb56aae4fb161e1d060c5d83103","wgslSha256":"262914c62bbd5965360782400e7cd31536f8290e3a28bec577fa47c4b635464a","combinedSha256":"34b8431074122c4749074bd8fea44006dc0919a5abac71561cfd780377f7d8ad"},"smaa_edge_detect":{"variantId":"smaa_edge_detect","kind":"smaa_edge_detect","enabled":true,"textureBindingCount":1,"glslSha256":"d6440d60f32dd77135c666c7ac712f62f20892faab9ae8b9b8d6f5d82f17f44c","wgslSha256":"817a1c3b7384907143150d45b1cf3c80ab6afcbc53c2e5b3bcf3e2370d626b19","combinedSha256":"b139b6473a1a2006a152ffc7e150b7475e0718be854615cc4a6524e8944eed30"},"smaa_blend_weights":{"variantId":"smaa_blend_weights","kind":"smaa_blend_weights","enabled":true,"textureBindingCount":3,"glslSha256":"81999988f88944d226ae93e577c51a686b3779fdf602a0882090e2fcf758fb54","wgslSha256":"8af724b67b741202ec223c1d12d2a76bcbedb32ced2120e7838435425525203c","combinedSha256":"a803dc9004d8978867620049c7903aee25650a5bcf7e815997599bb254026435"},"smaa_neighborhood_blend":{"variantId":"smaa_neighborhood_blend","kind":"smaa_neighborhood_blend","enabled":true,"textureBindingCount":2,"glslSha256":"1a207bd7f3395d41db9fdefe7ae4a1df0f31404d546a2df40f150592794a72fc","wgslSha256":"3b34af33727e600e4ad2a07b0a97241937ffdc894c380d409d5eb13b52ce7dd8","combinedSha256":"cedf9625a724b5bf2b2149de87f874e6900463dd61bf22cc0339fffe8c2d1417"},"temporal_reprojection_aa":{"variantId":"temporal_reprojection_aa","kind":"temporal_reprojection_aa","enabled":true,"textureBindingCount":4,"glslSha256":"b0fe9d1f41e8a7c91bb97ed5346b6fcc14c9540f74366c5439c8e36eefed38b8","wgslSha256":"039c07cd325bb4c209e726a840e6d48b33c35750a50b385eee4aa6c9d122277d","combinedSha256":"74f8e82f6fafc8de9e46d6453328187e1c54b5e13ed8c538ebc56ba39f90997d"},"screen_space_reflections":{"variantId":"screen_space_reflections","kind":"screen_space_reflections","enabled":true,"textureBindingCount":4,"glslSha256":"8de91a641912b2587b4f7b045fa488a455ecd02e7b3e7d0fd9fe8b3a94f1d183","wgslSha256":"ce0c45f07f8a764ffd983a70fe4caf17dc5e3cc8afcbf018e4a7c22fbd159e57","combinedSha256":"411f0ce4613616b923623188c15ec090410abafb30f18ebac87e7ec4cda0fda5"},"depth_of_field_coc":{"variantId":"depth_of_field_coc","kind":"depth_of_field_coc","enabled":true,"textureBindingCount":1,"glslSha256":"017920ca90f0a975a7a07a8e36ee4c1843f94c140aeae63e7ebf396d1a83d975","wgslSha256":"babbcc1cc0d707aad88e0af9b1b9c9bce688f273fd58206009b0aa6b5f8a2a3e","combinedSha256":"cbf828fcad4deb0ed08e99c3127b888177d1ea1022268fa5dd2b6d1fd093c9ec"},"depth_of_field_bokeh":{"variantId":"depth_of_field_bokeh","kind":"depth_of_field_bokeh","enabled":true,"textureBindingCount":2,"glslSha256":"527d9a4b91712ff9ef77ff43fe3c8f60acf39066dd65a7d0c44a2a90d8f49dd5","wgslSha256":"099b873e54f43c60b34a87c4d05a4c473c8eb2d5c29a75e01c91b9035a540958","combinedSha256":"41771f14c6a0b23a843ee313873e1374604900dd47bb40b21aed2273a7598a38"},"stable_id_outline":{"variantId":"stable_id_outline","kind":"stable_id_outline","enabled":true,"textureBindingCount":3,"glslSha256":"1261d05d853f8c5262190e29e13118e5b4cacb1c52a0b7b202f4098314acc9a0","wgslSha256":"0d4f1deefddc8f7a8be274abcd21a341c7e9b74a1e32d0de0ac26e4d7ca8231c","combinedSha256":"6ea2ba01757ac6be051b3f98f8498ba0f84ee290ca6261cde658d62deeb79f88"},"color_grading_lut3d":{"variantId":"color_grading_lut3d","kind":"color_grading_lut3d","enabled":true,"textureBindingCount":2,"glslSha256":"44613235757566b61f6e511b5df39f8e71ba39d2c0a68fba4b856c68a61ed0b2","wgslSha256":"0c849416e2be0af013b9d51bd33ad01797519d5c252384833c5b4832fa7e3da3","combinedSha256":"eb75915d2c3e3058f45efabfdf328e2c761d300712df3cb6c8b2441b9f23f8cc"},"output_tonemap":{"variantId":"output_tonemap","kind":"output_tonemap","enabled":true,"textureBindingCount":1,"glslSha256":"02f13482d8e71a4a9d0a7aead701ba8765203693293189cf1b7ffce1f6617fd2","wgslSha256":"95b12f298ee1750eab58fc3f463f17c3b1875731e2866a3d44cdde33121dd302","combinedSha256":"f7ed3a3a9d62ae5d686b34ff441dec774eb385eb0d36fe4210a7772e1118ae6e"},"fxaa_311_quality":{"variantId":"fxaa_311_quality","kind":"fxaa_311_quality","enabled":true,"textureBindingCount":1,"glslSha256":"6d02b6000a78eda9c7e1d870e8528b183362cc438ef6db79c27765486e11da2e","wgslSha256":"e48437731a24853503514feac4dab9495717d7ea7bf6bd14cc96ee7de8178994","combinedSha256":"eba23188b849e3d667cca8a670463397b0d0982ed7dc081446940b1a6e5e7b09"}},"ldr":{"gtao_horizon_occlusion":{"variantId":"gtao_horizon_occlusion","kind":"gtao_horizon_occlusion","enabled":true,"textureBindingCount":2,"glslSha256":"50c47facfdef0dc4687e695c65071b00f34fa9e92e3cc74820c0d36934016fa8","wgslSha256":"43b159f3a064d2baef774b6a7262d6f3d2635cb25bbecab383a73d02ed2013f1","combinedSha256":"f111c9f55beaccc3d6dd5321f2b745e3b249b43493a76c90785cd61a5cf1ea8e"},"smaa_edge_detect":{"variantId":"smaa_edge_detect","kind":"smaa_edge_detect","enabled":true,"textureBindingCount":1,"glslSha256":"d6440d60f32dd77135c666c7ac712f62f20892faab9ae8b9b8d6f5d82f17f44c","wgslSha256":"817a1c3b7384907143150d45b1cf3c80ab6afcbc53c2e5b3bcf3e2370d626b19","combinedSha256":"b139b6473a1a2006a152ffc7e150b7475e0718be854615cc4a6524e8944eed30"},"smaa_blend_weights":{"variantId":"smaa_blend_weights","kind":"smaa_blend_weights","enabled":true,"textureBindingCount":3,"glslSha256":"81999988f88944d226ae93e577c51a686b3779fdf602a0882090e2fcf758fb54","wgslSha256":"8af724b67b741202ec223c1d12d2a76bcbedb32ced2120e7838435425525203c","combinedSha256":"a803dc9004d8978867620049c7903aee25650a5bcf7e815997599bb254026435"},"smaa_neighborhood_blend":{"variantId":"smaa_neighborhood_blend","kind":"smaa_neighborhood_blend","enabled":true,"textureBindingCount":2,"glslSha256":"1a207bd7f3395d41db9fdefe7ae4a1df0f31404d546a2df40f150592794a72fc","wgslSha256":"3b34af33727e600e4ad2a07b0a97241937ffdc894c380d409d5eb13b52ce7dd8","combinedSha256":"cedf9625a724b5bf2b2149de87f874e6900463dd61bf22cc0339fffe8c2d1417"},"temporal_reprojection_aa":{"variantId":"temporal_reprojection_aa","kind":"temporal_reprojection_aa","enabled":true,"textureBindingCount":4,"glslSha256":"b0fe9d1f41e8a7c91bb97ed5346b6fcc14c9540f74366c5439c8e36eefed38b8","wgslSha256":"039c07cd325bb4c209e726a840e6d48b33c35750a50b385eee4aa6c9d122277d","combinedSha256":"74f8e82f6fafc8de9e46d6453328187e1c54b5e13ed8c538ebc56ba39f90997d"},"screen_space_reflections":{"variantId":"screen_space_reflections","kind":"screen_space_reflections","enabled":true,"textureBindingCount":4,"glslSha256":"8de91a641912b2587b4f7b045fa488a455ecd02e7b3e7d0fd9fe8b3a94f1d183","wgslSha256":"ce0c45f07f8a764ffd983a70fe4caf17dc5e3cc8afcbf018e4a7c22fbd159e57","combinedSha256":"411f0ce4613616b923623188c15ec090410abafb30f18ebac87e7ec4cda0fda5"},"depth_of_field_coc":{"variantId":"depth_of_field_coc","kind":"depth_of_field_coc","enabled":true,"textureBindingCount":1,"glslSha256":"017920ca90f0a975a7a07a8e36ee4c1843f94c140aeae63e7ebf396d1a83d975","wgslSha256":"babbcc1cc0d707aad88e0af9b1b9c9bce688f273fd58206009b0aa6b5f8a2a3e","combinedSha256":"cbf828fcad4deb0ed08e99c3127b888177d1ea1022268fa5dd2b6d1fd093c9ec"},"depth_of_field_bokeh":{"variantId":"depth_of_field_bokeh","kind":"depth_of_field_bokeh","enabled":true,"textureBindingCount":2,"glslSha256":"527d9a4b91712ff9ef77ff43fe3c8f60acf39066dd65a7d0c44a2a90d8f49dd5","wgslSha256":"099b873e54f43c60b34a87c4d05a4c473c8eb2d5c29a75e01c91b9035a540958","combinedSha256":"41771f14c6a0b23a843ee313873e1374604900dd47bb40b21aed2273a7598a38"},"stable_id_outline":{"variantId":"stable_id_outline","kind":"stable_id_outline","enabled":true,"textureBindingCount":3,"glslSha256":"1261d05d853f8c5262190e29e13118e5b4cacb1c52a0b7b202f4098314acc9a0","wgslSha256":"0d4f1deefddc8f7a8be274abcd21a341c7e9b74a1e32d0de0ac26e4d7ca8231c","combinedSha256":"6ea2ba01757ac6be051b3f98f8498ba0f84ee290ca6261cde658d62deeb79f88"},"color_grading_lut3d":{"variantId":"color_grading_lut3d","kind":"color_grading_lut3d","enabled":true,"textureBindingCount":2,"glslSha256":"44613235757566b61f6e511b5df39f8e71ba39d2c0a68fba4b856c68a61ed0b2","wgslSha256":"0c849416e2be0af013b9d51bd33ad01797519d5c252384833c5b4832fa7e3da3","combinedSha256":"eb75915d2c3e3058f45efabfdf328e2c761d300712df3cb6c8b2441b9f23f8cc"},"output_tonemap":{"variantId":"output_tonemap","kind":"output_tonemap","enabled":true,"textureBindingCount":1,"glslSha256":"02f13482d8e71a4a9d0a7aead701ba8765203693293189cf1b7ffce1f6617fd2","wgslSha256":"95b12f298ee1750eab58fc3f463f17c3b1875731e2866a3d44cdde33121dd302","combinedSha256":"f7ed3a3a9d62ae5d686b34ff441dec774eb385eb0d36fe4210a7772e1118ae6e"},"fxaa_311_quality":{"variantId":"fxaa_311_quality","kind":"fxaa_311_quality","enabled":true,"textureBindingCount":1,"glslSha256":"6d02b6000a78eda9c7e1d870e8528b183362cc438ef6db79c27765486e11da2e","wgslSha256":"e48437731a24853503514feac4dab9495717d7ea7bf6bd14cc96ee7de8178994","combinedSha256":"eba23188b849e3d667cca8a670463397b0d0982ed7dc081446940b1a6e5e7b09"}}},"postfxToneMapVariants":{"fc0":{"formatCode":0,"toneMapOperator":"AgX","outputEncoding":"hardware_srgb_target","glslSha256":"02f13482d8e71a4a9d0a7aead701ba8765203693293189cf1b7ffce1f6617fd2","wgslSha256":"95b12f298ee1750eab58fc3f463f17c3b1875731e2866a3d44cdde33121dd302","combinedSha256":"f7ed3a3a9d62ae5d686b34ff441dec774eb385eb0d36fe4210a7772e1118ae6e"},"fc1":{"formatCode":1,"toneMapOperator":"AgX","outputEncoding":"hardware_srgb_target","glslSha256":"02f13482d8e71a4a9d0a7aead701ba8765203693293189cf1b7ffce1f6617fd2","wgslSha256":"95b12f298ee1750eab58fc3f463f17c3b1875731e2866a3d44cdde33121dd302","combinedSha256":"f7ed3a3a9d62ae5d686b34ff441dec774eb385eb0d36fe4210a7772e1118ae6e"},"fc2":{"formatCode":2,"toneMapOperator":"AgX","outputEncoding":"explicit_shader_srgb","glslSha256":"3a8b8038b2344afdd85258b4634be8d4d9b229105b937bd2b322df0507119190","wgslSha256":"ea1c02e617cdf3f8f4a887c6ca15d1b6a746a90aaa899557a7d98ca7a490728e","combinedSha256":"e830a51620306bf241b318f29baeae5a11bc13b8f00bb37f4d651e90677123e7"},"fc3":{"formatCode":3,"toneMapOperator":"ACESFilmic","outputEncoding":"hardware_srgb_target","glslSha256":"5ab330ccd8653a8aa7c2800bdabcbd647d22fd032889abc46dfe36ad005b849d","wgslSha256":"684021a8a170cb9cd7cbf48321c9bef1cc10f01088b02ee13f9095a6d150a1d9","combinedSha256":"7e2025fe668d19156b5915b2154e999ada0de52e6ae0347e5fbf3d3d17cb800d"},"fc4":{"formatCode":4,"toneMapOperator":"Neutral","outputEncoding":"hardware_srgb_target","glslSha256":"b1c36140cc8a809083effdd5719539d3dbfd9525a2fef0a4457421dd42379d00","wgslSha256":"21c39dcdde9e99381de726026166d927ffd5bc0c33e6c637a1be8839d27f9fff","combinedSha256":"f2f400169e1d14c30db85c024452442fc05a2187dd17f82a2bb147c022c27153"},"fc5":{"formatCode":5,"toneMapOperator":"ACESFilmic","outputEncoding":"hardware_srgb_target","glslSha256":"5ab330ccd8653a8aa7c2800bdabcbd647d22fd032889abc46dfe36ad005b849d","wgslSha256":"684021a8a170cb9cd7cbf48321c9bef1cc10f01088b02ee13f9095a6d150a1d9","combinedSha256":"7e2025fe668d19156b5915b2154e999ada0de52e6ae0347e5fbf3d3d17cb800d"},"fc6":{"formatCode":6,"toneMapOperator":"Neutral","outputEncoding":"hardware_srgb_target","glslSha256":"b1c36140cc8a809083effdd5719539d3dbfd9525a2fef0a4457421dd42379d00","wgslSha256":"21c39dcdde9e99381de726026166d927ffd5bc0c33e6c637a1be8839d27f9fff","combinedSha256":"f2f400169e1d14c30db85c024452442fc05a2187dd17f82a2bb147c022c27153"},"fc7":{"formatCode":7,"toneMapOperator":"Reinhard","outputEncoding":"hardware_srgb_target","glslSha256":"f089b45a45eba1cbba0613e0a13c315b96be4af60b6aa60a943034d7e9d2d4dd","wgslSha256":"274eaab6ec52ebc0fc0fbd8643802960730a1aad940dc6bfe671d12f4e7ca653","combinedSha256":"7661a38e38860a908c9600d146ac267e4ac6dba03fa04bccd3e75c36b22875ca"},"fc8":{"formatCode":8,"toneMapOperator":"Cineon","outputEncoding":"hardware_srgb_target","glslSha256":"2f4dfac26f90713aa35d9b406f91958b3022066d4cf05c6c54bd4752685dcae9","wgslSha256":"26bcda9bd53a2fa95ebfc1250824813a1c257064cbc8aaf0915f5ba6915cc120","combinedSha256":"fc2115ac04d4392d687d06666d4c1cdd0236fdf3f178db46f048c9bfd660fae7"},"fc9":{"formatCode":9,"toneMapOperator":"Linear","outputEncoding":"hardware_srgb_target","glslSha256":"db16ee0684cb7d7da01634f3238e467e398eb9b609f48b49956ad58af26c8891","wgslSha256":"c163f071dc0d86e8f10e10d02633d043d60717aaee6b614e5060ebff51ebbf94","combinedSha256":"b698ebb8e6a06fb35b44e58b0d5496196306d4ea27cde3f28e53d7b53da617d9"}},"canonicalAliases":{"moonbit:pbr_unlit":"v6/color_pbr/unlit/alpha=0","moonbit:pbr_core":"v6/color_pbr/core_mr_ibl_shadow/alpha=0","moonbit:pbr_ssao":"v6/color_pbr/core_mr_ibl_shadow_ssao/alpha=0","moonbit:pbr_clearcoat":"v6/color_pbr/clearcoat_sheen_ibl_shadow/alpha=0","moonbit:pbr_clearcoat_ssao":"v6/color_pbr/clearcoat_sheen_ibl_shadow_ssao/alpha=0","moonbit:pbr_transmission":"v6/color_pbr/mixed_clearcoat_sheen_transmission_ibl_shadow/alpha=0","moonbit:pbr_extended_transmission":"v6/color_pbr/extended_mixed_specular_transmission_ibl_shadow/alpha=0","moonbit:pbr_extended_ssao":"v6/color_pbr/extended_opaque_clearcoat_sheen_specular_ibl_shadow_ssao/alpha=0","moonbit:shadow_depth":"v6/shadow_depth/core_mr_ibl_shadow/alpha=0","moonbit:depth_normal_prepass":"v6/depth_normal_prepass/core_mr_ibl_shadow/alpha=0","moonbit:planar_reflection":"v6/planar_reflection/core_mr_ibl_shadow/alpha=0+clip","moonbit:velocity":"v6/velocity/core_mr_ibl_shadow/alpha=0"}};
  const pool = packed.hashPool;
  const passTags = packed.passTags;
  const variantNames = packed.variantNames;
  const production = {};
  const aliases = {};
  const rows = packed.productionRows;
  for (let i = 0; i < rows.length; i += 1) {
    const r = rows[i];
    const v = r[0];
    const p = r[1];
    const f = r[2];
    let variantKey = "v6/" + passTags[p] + "/" + variantNames[v] + "/alpha=" + (f & 3);
    if ((f & 4) !== 0) variantKey += "+2sided";
    if ((f & 8) !== 0) variantKey += "+skin256";
    if ((f & 16) !== 0) variantKey += "+morph32";
    if ((f & 32) !== 0) variantKey += "+inst";
    if (p === 3 || (f & 64) !== 0) variantKey += "+clip";
    production[variantKey] = {
      variantId: v,
      passKind: p,
      flags: f,
      variantKey,
      glslVertexSha256: pool[r[3]],
      glslFragmentSha256: pool[r[4]],
      glslCombinedSha256: pool[r[5]],
      wgslVertexSha256: pool[r[6]],
      wgslFragmentSha256: pool[r[7]],
      wgslCombinedSha256: pool[r[8]],
    };
    if (f === 0) aliases["v" + v + ":p" + p] = variantKey;
    aliases["v" + v + ":p" + p + ":f" + f] = variantKey;
  }
  for (const [alias, target] of Object.entries(packed.canonicalAliases)) {
    aliases[alias] = target;
  }
  return deepFreeze({
    schema: packed.schema,
    abiDigest: packed.abiDigest,
    bridgeSha256: packed.bridgeSha256,
    counts: packed.counts,
    production,
    postfx: packed.postfx,
    postfxToneMapVariants: packed.postfxToneMapVariants,
    aliases,
  });
})();
// END GENERATED PINNED_SHADER_DIGESTS

/**
 * 20. Return the build-time pinned shader digest manifest (2,160 production
 * entries covering all 9 variants x 5 passes x 48 runtime flag combinations +
 * 16 HDR PostFX + 12 LDR PostFX + ABI/bridge SHA-256). Offline and `file://`
 * safe with zero runtime network or filesystem fetches.
 */
export function loadPinnedShaderDigests() {
  return PINNED_SHADER_DIGESTS;
}

function parseBackendAndStage(backend, stageOpt) {
  const raw = backend.trim().toLowerCase();
  let lang = null;
  let stage = typeof stageOpt === "string" ? stageOpt.trim().toLowerCase() : null;
  if (raw === "combined") {
    return { lang: "combined", stage: "combined" };
  }
  if (raw === "glsl" || raw === "webgl2" || raw === "glsl_combined" || raw === "glslcombined") {
    lang = "glsl";
    if (!stage) stage = "combined";
  } else if (raw === "glsl_vertex" || raw === "glslvertex" || raw === "glsl:vs" || raw === "webgl2:vs") {
    lang = "glsl";
    stage = "vertex";
  } else if (raw === "glsl_fragment" || raw === "glslfragment" || raw === "glsl:fs" || raw === "webgl2:fs") {
    lang = "glsl";
    stage = "fragment";
  } else if (raw === "wgsl" || raw === "webgpu" || raw === "wgsl_combined" || raw === "wgslcombined") {
    lang = "wgsl";
    if (!stage) stage = "combined";
  } else if (raw === "wgsl_vertex" || raw === "wgslvertex" || raw === "wgsl:vs" || raw === "webgpu:vs") {
    lang = "wgsl";
    stage = "vertex";
  } else if (raw === "wgsl_fragment" || raw === "wgslfragment" || raw === "wgsl:fs" || raw === "webgpu:fs") {
    lang = "wgsl";
    stage = "fragment";
  }
  if (!lang) return null;
  if (stage === "vs") stage = "vertex";
  if (stage === "fs") stage = "fragment";
  if (stage !== "vertex" && stage !== "fragment" && stage !== "combined") {
    return null;
  }
  return { lang, stage };
}

function resolvePinnedEntry(manifest, rawKey, profileOpt, formatCodeOpt) {
  let key = rawKey;
  let inferredStage = null;
  let inferredLang = null;

  if (key.endsWith(":vs")) {
    key = key.slice(0, -3);
    inferredStage = "vertex";
  } else if (key.endsWith(":fs")) {
    key = key.slice(0, -3);
    inferredStage = "fragment";
  } else if (key.endsWith(":wgsl")) {
    key = key.slice(0, -5);
    inferredLang = "wgsl";
  } else if (key.endsWith(":glsl")) {
    key = key.slice(0, -5);
    inferredLang = "glsl";
  }

  const prodMap = manifest && manifest.production ? manifest.production : null;
  const aliasMap = manifest && manifest.aliases ? manifest.aliases : null;
  if (prodMap && Object.prototype.hasOwnProperty.call(prodMap, key)) {
    return {
      kind: "production",
      canonicalKey: key,
      entry: prodMap[key],
      inferredLang,
      inferredStage,
    };
  }
  if (
    aliasMap &&
    Object.prototype.hasOwnProperty.call(aliasMap, key) &&
    prodMap &&
    Object.prototype.hasOwnProperty.call(prodMap, aliasMap[key])
  ) {
    const canonicalKey = aliasMap[key];
    return {
      kind: "production",
      canonicalKey,
      entry: prodMap[canonicalKey],
      inferredLang,
      inferredStage,
    };
  }

  const postfx = manifest && manifest.postfx ? manifest.postfx : null;
  const tmVariants =
    manifest && manifest.postfxToneMapVariants
      ? manifest.postfxToneMapVariants
      : null;

  if (key.startsWith("postfx:tonemap:")) {
    const fcKey = key.slice("postfx:tonemap:".length);
    if (tmVariants && Object.prototype.hasOwnProperty.call(tmVariants, fcKey)) {
      return {
        kind: "postfx",
        canonicalKey: key,
        entry: tmVariants[fcKey],
        inferredLang,
        inferredStage,
      };
    }
    return null;
  }

  let profile = profileOpt === "ldr" ? "ldr" : profileOpt === "hdr" ? "hdr" : null;
  let postKey = key;
  if (postKey.startsWith("postfx:hdr:")) {
    profile = "hdr";
    postKey = postKey.slice("postfx:hdr:".length);
  } else if (postKey.startsWith("postfx:ldr:")) {
    profile = "ldr";
    postKey = postKey.slice("postfx:ldr:".length);
  } else if (postKey.startsWith("postfx:")) {
    postKey = postKey.slice("postfx:".length);
  } else if (postKey.startsWith("hdr:")) {
    profile = "hdr";
    postKey = postKey.slice(4);
  } else if (postKey.startsWith("ldr:")) {
    profile = "ldr";
    postKey = postKey.slice(4);
  }

  if (
    postKey === "output_tonemap" &&
    typeof formatCodeOpt === "number" &&
    Number.isInteger(formatCodeOpt) &&
    tmVariants &&
    Object.prototype.hasOwnProperty.call(tmVariants, `fc${formatCodeOpt}`)
  ) {
    return {
      kind: "postfx",
      canonicalKey: `postfx:tonemap:fc${formatCodeOpt}`,
      entry: tmVariants[`fc${formatCodeOpt}`],
      inferredLang,
      inferredStage,
    };
  }

  if (postfx) {
    const primary = profile === "ldr" ? postfx.ldr : postfx.hdr;
    const primaryName = profile === "ldr" ? "ldr" : "hdr";
    if (primary && Object.prototype.hasOwnProperty.call(primary, postKey)) {
      return {
        kind: "postfx",
        canonicalKey: `postfx:${primaryName}:${postKey}`,
        entry: primary[postKey],
        inferredLang,
        inferredStage,
      };
    }
    if (
      !profile &&
      postfx.ldr &&
      Object.prototype.hasOwnProperty.call(postfx.ldr, postKey)
    ) {
      return {
        kind: "postfx",
        canonicalKey: `postfx:ldr:${postKey}`,
        entry: postfx.ldr[postKey],
        inferredLang,
        inferredStage,
      };
    }
  }
  return null;
}

/**
 * 21. Verify a shader source string strictly against the external build-time
 * pinned shader digest manifest (`./generated/shader-digests.json`).
 * Accepts either an exact `key` (`variantKey`, `v{id}:p{pass}:f{flags}`,
 * `moonbit:*`, or `postfx:*`) or a `(variantId, passKind, flags?)` tuple.
 * Refuses unknown keys, unlisted flag combos, unsupported backends, and any
 * 1-byte source mutation with `{ ok: false, valid: false, gpuCallsPermitted: 0 }`.
 * @param {{
 *   key?: string,
 *   variantId?: number,
 *   passKind?: number,
 *   flags?: number,
 *   alphaMode?: number,
 *   doubleSided?: boolean,
 *   skinned?: boolean,
 *   morphed?: boolean,
 *   instanced?: boolean,
 *   enableClipPlane?: boolean,
 *   backend: string,
 *   source: string,
 *   stage?: "vertex" | "fragment" | "combined",
 *   profile?: "hdr" | "ldr",
 *   formatCode?: number,
 *   manifest?: object
 * }} opts
 */
export function verifyAgainstPinnedManifest(opts) {
  if (!isPlainObject(opts)) {
    return {
      ...invalidOptions(["key", "backend", "source"], [
        "options must be a plain object",
      ]),
      valid: false,
    };
  }
  const hasTupleLookup =
    opts.key === undefined &&
    opts.variantId !== undefined &&
    opts.passKind !== undefined;
  let lookupKey = opts.key;
  if (hasTupleLookup) {
    const tupleErr = validateRecord(
      opts,
      [
        ["variantId", isInteger, "an integer"],
        ["passKind", isInteger, "an integer"],
        ["backend", (v) => typeof v === "string" && v.length > 0, "a non-empty string"],
        ["source", (v) => typeof v === "string", "a string"],
      ],
      [
        ["flags", isInteger, "an integer"],
        ["alphaMode", isInteger, "an integer"],
        ["doubleSided", (v) => typeof v === "boolean", "a boolean"],
        ["skinned", (v) => typeof v === "boolean", "a boolean"],
        ["morphed", (v) => typeof v === "boolean", "a boolean"],
        ["instanced", (v) => typeof v === "boolean", "a boolean"],
        ["enableClipPlane", (v) => typeof v === "boolean", "a boolean"],
        ["stage", (v) => typeof v === "string", "a string"],
        ["profile", (v) => v === "hdr" || v === "ldr", '"hdr" or "ldr"'],
        ["formatCode", isInteger, "an integer"],
        ["manifest", isPlainObject, "a plain object"],
      ],
    );
    if (tupleErr) {
      return { ...tupleErr, valid: false };
    }
    if (opts.alphaMode !== undefined && (opts.alphaMode < 0 || opts.alphaMode > 3)) {
      lookupKey = `v${opts.variantId}:p${opts.passKind}:alpha=${opts.alphaMode}`;
    } else {
      let flags = opts.flags ?? 0;
      if (opts.alphaMode !== undefined) {
        flags = (flags & ~3) | (opts.alphaMode & 3);
      }
      if (opts.doubleSided) flags |= 4;
      if (opts.skinned) flags |= 8;
      if (opts.morphed) flags |= 16;
      if (opts.instanced) flags |= 32;
      if (opts.enableClipPlane) flags |= 64;
      if (opts.passKind === 3) flags &= ~64;
      lookupKey = `v${opts.variantId}:p${opts.passKind}:f${flags}`;
    }
  } else {
    const err = validateRecord(
      opts,
      [
        ["key", (v) => typeof v === "string" && v.length > 0, "a non-empty string"],
        ["backend", (v) => typeof v === "string" && v.length > 0, "a non-empty string"],
        ["source", (v) => typeof v === "string", "a string"],
      ],
      [
        ["stage", (v) => typeof v === "string", "a string"],
        ["profile", (v) => v === "hdr" || v === "ldr", '"hdr" or "ldr"'],
        ["formatCode", isInteger, "an integer"],
        ["manifest", isPlainObject, "a plain object"],
      ],
    );
    if (err) {
      return { ...err, valid: false };
    }
  }
  const manifest = opts.manifest ?? PINNED_SHADER_DIGESTS;
  const resolved = resolvePinnedEntry(
    manifest,
    lookupKey,
    opts.profile,
    opts.formatCode,
  );
  if (!resolved) {
    return {
      ok: false,
      valid: false,
      code: "PINNED_SHADER_KEY_UNKNOWN",
      key: lookupKey,
      backend: opts.backend,
      gpuCallsPermitted: 0,
    };
  }
  const parsedBackend = parseBackendAndStage(
    opts.backend,
    opts.stage ?? resolved.inferredStage,
  );
  if (!parsedBackend) {
    return {
      ok: false,
      valid: false,
      code: "PINNED_SHADER_BACKEND_UNSUPPORTED",
      key: lookupKey,
      canonicalKey: resolved.canonicalKey,
      backend: opts.backend,
      gpuCallsPermitted: 0,
    };
  }
  let expectedSha256 = null;
  if (resolved.kind === "production") {
    if (parsedBackend.lang === "glsl") {
      if (parsedBackend.stage === "vertex") {
        expectedSha256 = resolved.entry.glslVertexSha256;
      } else if (parsedBackend.stage === "fragment") {
        expectedSha256 = resolved.entry.glslFragmentSha256;
      } else {
        expectedSha256 = resolved.entry.glslCombinedSha256;
      }
    } else if (parsedBackend.lang === "wgsl") {
      if (parsedBackend.stage === "vertex") {
        expectedSha256 = resolved.entry.wgslVertexSha256;
      } else if (parsedBackend.stage === "fragment") {
        expectedSha256 = resolved.entry.wgslFragmentSha256;
      } else {
        expectedSha256 = resolved.entry.wgslCombinedSha256;
      }
    }
  } else {
    if (parsedBackend.lang === "glsl" && parsedBackend.stage !== "vertex") {
      expectedSha256 = resolved.entry.glslSha256;
    } else if (parsedBackend.lang === "wgsl" && parsedBackend.stage !== "vertex") {
      expectedSha256 = resolved.entry.wgslSha256;
    } else if (parsedBackend.lang === "combined") {
      expectedSha256 = resolved.entry.combinedSha256;
    }
  }
  if (typeof expectedSha256 !== "string" || expectedSha256.length !== 64) {
    return {
      ok: false,
      valid: false,
      code: "PINNED_SHADER_BACKEND_UNSUPPORTED",
      key: lookupKey,
      canonicalKey: resolved.canonicalKey,
      backend: opts.backend,
      gpuCallsPermitted: 0,
    };
  }
  const actualSha256 = sha256Utf8HexSync(opts.source);
  const bridgeValid = Boolean(v6_verify_shader_digest(opts.source, expectedSha256));
  if (actualSha256 !== expectedSha256 || !bridgeValid) {
    return {
      ok: false,
      valid: false,
      code: "PINNED_SHADER_DIGEST_MISMATCH",
      key: lookupKey,
      canonicalKey: resolved.canonicalKey,
      backend: opts.backend,
      expectedSha256,
      actualSha256,
      gpuCallsPermitted: 0,
    };
  }
  return {
    ok: true,
    valid: true,
    key: lookupKey,
    canonicalKey: resolved.canonicalKey,
    backend: opts.backend,
    expectedSha256,
    actualSha256,
    abiDigest: manifest.abiDigest,
    bridgeSha256: manifest.bridgeSha256,
  };
}
