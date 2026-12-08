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
const PINNED_SHADER_DIGESTS = deepFreeze({"schema":"jenevelle-v6-shader-digests/1","abiDigest":"3478f4643c87ae2f9eba3875a125a5ab0baf5de8e0557df98bba283381054146","bridgeSha256":"57b2a4015ca02b7fe1ee0ae569f0eb4ca30cbff9f1fe6ef385f438b62b5df171","counts":{"production":60,"productionBase":45,"productionDeformed":15,"postfxHdr":16,"postfxLdr":12},"production":{"v6/color_pbr/unlit/alpha=0":{"variantId":0,"passKind":0,"flags":0,"variantKey":"v6/color_pbr/unlit/alpha=0","glslVertexSha256":"72339cfe884d20f11f747615e3234d43b30f33f69eb268a19c0ed120d78b83f8","glslFragmentSha256":"468bf80309427b78b8823692c19db474754f4ebb81f77180577ff68ea26cc70b","glslCombinedSha256":"ad64657a0b1419cb1d5707c743a668a3d0def5af1bdfcb3cbfbd51230546bc13","wgslVertexSha256":"35fd7318a1ab9645e6b2ea19eb473c593433136464f534036c3ccaec445e303d","wgslFragmentSha256":"2f65c8457f21910a5fe65930dacbf46f45b79fd921a607847db8ad5732f7f018","wgslCombinedSha256":"9d372d78837e2cc6d5be381300d5368b44c59f8c84ad9b8faad2fa80bb4b0787"},"v6/shadow_depth/unlit/alpha=0":{"variantId":0,"passKind":1,"flags":0,"variantKey":"v6/shadow_depth/unlit/alpha=0","glslVertexSha256":"7b74f68387474d9ab3b8771a88b7e1fdfa7bd56617e586e55f2d31a9ffc59cd9","glslFragmentSha256":"1db350c87286c606134855ec4ffd6d04f489390185dbe35b2b3e2d3c56ddcb2d","glslCombinedSha256":"0ef6a865c76221dfe6b656073961b775e8e223d8569babf3fdea6840f53dd0d1","wgslVertexSha256":"f815fe7d6f446b16b0bf9e94b1eceb1e1a2eca4547eab4d72ef940773e8b1c3b","wgslFragmentSha256":"4f019df656d670b0284b7785686635b235b796023530c134212fee5052b8759e","wgslCombinedSha256":"1f295c8d17f135f0f3bfdfd53bdf3f54ec08448a8c33636c6e990cd5ed7243e2"},"v6/depth_normal_prepass/unlit/alpha=0":{"variantId":0,"passKind":2,"flags":0,"variantKey":"v6/depth_normal_prepass/unlit/alpha=0","glslVertexSha256":"72339cfe884d20f11f747615e3234d43b30f33f69eb268a19c0ed120d78b83f8","glslFragmentSha256":"c059bb25d7dcfaf31fa0dfcf5378be8413953cd9fddda2a49b4c491b2bc35332","glslCombinedSha256":"a724a3a1b433d081cb55f751bf2b962ec0d117921172afa27c7bef816d5e7a3d","wgslVertexSha256":"35fd7318a1ab9645e6b2ea19eb473c593433136464f534036c3ccaec445e303d","wgslFragmentSha256":"77003e221f03d0a60d5e127ebf7f8f5d541f7b1af489001a88e2ddd98d1d38d1","wgslCombinedSha256":"a7d1e4c4fbfe3477a0559205213b364ea0f85570eae26613e455f60a3cbefded"},"v6/planar_reflection/unlit/alpha=0+clip":{"variantId":0,"passKind":3,"flags":0,"variantKey":"v6/planar_reflection/unlit/alpha=0+clip","glslVertexSha256":"72339cfe884d20f11f747615e3234d43b30f33f69eb268a19c0ed120d78b83f8","glslFragmentSha256":"468bf80309427b78b8823692c19db474754f4ebb81f77180577ff68ea26cc70b","glslCombinedSha256":"ad64657a0b1419cb1d5707c743a668a3d0def5af1bdfcb3cbfbd51230546bc13","wgslVertexSha256":"35fd7318a1ab9645e6b2ea19eb473c593433136464f534036c3ccaec445e303d","wgslFragmentSha256":"2f65c8457f21910a5fe65930dacbf46f45b79fd921a607847db8ad5732f7f018","wgslCombinedSha256":"9d372d78837e2cc6d5be381300d5368b44c59f8c84ad9b8faad2fa80bb4b0787"},"v6/velocity/unlit/alpha=0":{"variantId":0,"passKind":4,"flags":0,"variantKey":"v6/velocity/unlit/alpha=0","glslVertexSha256":"5766308a4c69637ae8556b5dec87c86d6c9374ebcd220fad5588ee94b67b3e25","glslFragmentSha256":"c61bf55a25603c671657d23020908fd795ff0e409873b66cd6e6d0925c6de263","glslCombinedSha256":"93c45a85e5a5986ee6ef7222776e3b6b9560fb0ac080e7f87c7affbf72cf1e65","wgslVertexSha256":"a2e928ee38f743180d85565e4d31d81f0fe0c300985db957267b40e9098ceb26","wgslFragmentSha256":"143881135cb3bdfb0cf07741deb9138a798973b9be5b5f016e037ac961c8d33b","wgslCombinedSha256":"55121160b038deb77528df799054fa7a4793b312c7d3bbed015ced787d9ffc74"},"v6/color_pbr/core_mr_ibl_shadow/alpha=0":{"variantId":1,"passKind":0,"flags":0,"variantKey":"v6/color_pbr/core_mr_ibl_shadow/alpha=0","glslVertexSha256":"b8a46acc0e26ded5d88e6387fbbb3e80d3b886a8fd6492d064d8d8d485ee7f9c","glslFragmentSha256":"73d6b009b8abf0a21077dd4419782e2512cb25d9ff2d11fc7bf5687fd30fb285","glslCombinedSha256":"f4835738e3171d922ec3c2c7fdc62a4ff748c6956f8995ada037b8251689a130","wgslVertexSha256":"f17bf9b3e5adee6b3468ea2399284b141fa60101eafb491214fc210c149bbbd7","wgslFragmentSha256":"7c4eac4efbaa2e3004cc6dcd0954f51ef1821a5d5e1c4d0d441e8a7d7db1e1c3","wgslCombinedSha256":"e1e30b20652af329f328596084fe24d48962523d5cd5cbbdf12a46c9e98d4259"},"v6/shadow_depth/core_mr_ibl_shadow/alpha=0":{"variantId":1,"passKind":1,"flags":0,"variantKey":"v6/shadow_depth/core_mr_ibl_shadow/alpha=0","glslVertexSha256":"7b74f68387474d9ab3b8771a88b7e1fdfa7bd56617e586e55f2d31a9ffc59cd9","glslFragmentSha256":"1db350c87286c606134855ec4ffd6d04f489390185dbe35b2b3e2d3c56ddcb2d","glslCombinedSha256":"0ef6a865c76221dfe6b656073961b775e8e223d8569babf3fdea6840f53dd0d1","wgslVertexSha256":"f815fe7d6f446b16b0bf9e94b1eceb1e1a2eca4547eab4d72ef940773e8b1c3b","wgslFragmentSha256":"4f019df656d670b0284b7785686635b235b796023530c134212fee5052b8759e","wgslCombinedSha256":"1f295c8d17f135f0f3bfdfd53bdf3f54ec08448a8c33636c6e990cd5ed7243e2"},"v6/depth_normal_prepass/core_mr_ibl_shadow/alpha=0":{"variantId":1,"passKind":2,"flags":0,"variantKey":"v6/depth_normal_prepass/core_mr_ibl_shadow/alpha=0","glslVertexSha256":"72339cfe884d20f11f747615e3234d43b30f33f69eb268a19c0ed120d78b83f8","glslFragmentSha256":"c059bb25d7dcfaf31fa0dfcf5378be8413953cd9fddda2a49b4c491b2bc35332","glslCombinedSha256":"a724a3a1b433d081cb55f751bf2b962ec0d117921172afa27c7bef816d5e7a3d","wgslVertexSha256":"35fd7318a1ab9645e6b2ea19eb473c593433136464f534036c3ccaec445e303d","wgslFragmentSha256":"77003e221f03d0a60d5e127ebf7f8f5d541f7b1af489001a88e2ddd98d1d38d1","wgslCombinedSha256":"a7d1e4c4fbfe3477a0559205213b364ea0f85570eae26613e455f60a3cbefded"},"v6/planar_reflection/core_mr_ibl_shadow/alpha=0+clip":{"variantId":1,"passKind":3,"flags":0,"variantKey":"v6/planar_reflection/core_mr_ibl_shadow/alpha=0+clip","glslVertexSha256":"b8a46acc0e26ded5d88e6387fbbb3e80d3b886a8fd6492d064d8d8d485ee7f9c","glslFragmentSha256":"73d6b009b8abf0a21077dd4419782e2512cb25d9ff2d11fc7bf5687fd30fb285","glslCombinedSha256":"f4835738e3171d922ec3c2c7fdc62a4ff748c6956f8995ada037b8251689a130","wgslVertexSha256":"f17bf9b3e5adee6b3468ea2399284b141fa60101eafb491214fc210c149bbbd7","wgslFragmentSha256":"7c4eac4efbaa2e3004cc6dcd0954f51ef1821a5d5e1c4d0d441e8a7d7db1e1c3","wgslCombinedSha256":"e1e30b20652af329f328596084fe24d48962523d5cd5cbbdf12a46c9e98d4259"},"v6/velocity/core_mr_ibl_shadow/alpha=0":{"variantId":1,"passKind":4,"flags":0,"variantKey":"v6/velocity/core_mr_ibl_shadow/alpha=0","glslVertexSha256":"5766308a4c69637ae8556b5dec87c86d6c9374ebcd220fad5588ee94b67b3e25","glslFragmentSha256":"c61bf55a25603c671657d23020908fd795ff0e409873b66cd6e6d0925c6de263","glslCombinedSha256":"93c45a85e5a5986ee6ef7222776e3b6b9560fb0ac080e7f87c7affbf72cf1e65","wgslVertexSha256":"a2e928ee38f743180d85565e4d31d81f0fe0c300985db957267b40e9098ceb26","wgslFragmentSha256":"143881135cb3bdfb0cf07741deb9138a798973b9be5b5f016e037ac961c8d33b","wgslCombinedSha256":"55121160b038deb77528df799054fa7a4793b312c7d3bbed015ced787d9ffc74"},"v6/color_pbr/core_mr_ibl_shadow_ssao/alpha=0":{"variantId":2,"passKind":0,"flags":0,"variantKey":"v6/color_pbr/core_mr_ibl_shadow_ssao/alpha=0","glslVertexSha256":"b8a46acc0e26ded5d88e6387fbbb3e80d3b886a8fd6492d064d8d8d485ee7f9c","glslFragmentSha256":"780e1c981179df11b87c045e9670553c2fe31c8beb8a5d1f5652fd943bbc2ae2","glslCombinedSha256":"a7c395414ed0bdd96fe9f693f9ece365cb1a8e31e612519db103beafbfdc988a","wgslVertexSha256":"f17bf9b3e5adee6b3468ea2399284b141fa60101eafb491214fc210c149bbbd7","wgslFragmentSha256":"b366766f3ca386e9a87a198e7e313fc04c3d926ed6ceb5951bf910f20f25597c","wgslCombinedSha256":"142817a1a53df2fc131733cc565f02c2191f180be912ab0c985314471164ee1e"},"v6/shadow_depth/core_mr_ibl_shadow_ssao/alpha=0":{"variantId":2,"passKind":1,"flags":0,"variantKey":"v6/shadow_depth/core_mr_ibl_shadow_ssao/alpha=0","glslVertexSha256":"7b74f68387474d9ab3b8771a88b7e1fdfa7bd56617e586e55f2d31a9ffc59cd9","glslFragmentSha256":"1db350c87286c606134855ec4ffd6d04f489390185dbe35b2b3e2d3c56ddcb2d","glslCombinedSha256":"0ef6a865c76221dfe6b656073961b775e8e223d8569babf3fdea6840f53dd0d1","wgslVertexSha256":"f815fe7d6f446b16b0bf9e94b1eceb1e1a2eca4547eab4d72ef940773e8b1c3b","wgslFragmentSha256":"4f019df656d670b0284b7785686635b235b796023530c134212fee5052b8759e","wgslCombinedSha256":"1f295c8d17f135f0f3bfdfd53bdf3f54ec08448a8c33636c6e990cd5ed7243e2"},"v6/depth_normal_prepass/core_mr_ibl_shadow_ssao/alpha=0":{"variantId":2,"passKind":2,"flags":0,"variantKey":"v6/depth_normal_prepass/core_mr_ibl_shadow_ssao/alpha=0","glslVertexSha256":"72339cfe884d20f11f747615e3234d43b30f33f69eb268a19c0ed120d78b83f8","glslFragmentSha256":"c059bb25d7dcfaf31fa0dfcf5378be8413953cd9fddda2a49b4c491b2bc35332","glslCombinedSha256":"a724a3a1b433d081cb55f751bf2b962ec0d117921172afa27c7bef816d5e7a3d","wgslVertexSha256":"35fd7318a1ab9645e6b2ea19eb473c593433136464f534036c3ccaec445e303d","wgslFragmentSha256":"77003e221f03d0a60d5e127ebf7f8f5d541f7b1af489001a88e2ddd98d1d38d1","wgslCombinedSha256":"a7d1e4c4fbfe3477a0559205213b364ea0f85570eae26613e455f60a3cbefded"},"v6/planar_reflection/core_mr_ibl_shadow_ssao/alpha=0+clip":{"variantId":2,"passKind":3,"flags":0,"variantKey":"v6/planar_reflection/core_mr_ibl_shadow_ssao/alpha=0+clip","glslVertexSha256":"b8a46acc0e26ded5d88e6387fbbb3e80d3b886a8fd6492d064d8d8d485ee7f9c","glslFragmentSha256":"780e1c981179df11b87c045e9670553c2fe31c8beb8a5d1f5652fd943bbc2ae2","glslCombinedSha256":"a7c395414ed0bdd96fe9f693f9ece365cb1a8e31e612519db103beafbfdc988a","wgslVertexSha256":"f17bf9b3e5adee6b3468ea2399284b141fa60101eafb491214fc210c149bbbd7","wgslFragmentSha256":"b366766f3ca386e9a87a198e7e313fc04c3d926ed6ceb5951bf910f20f25597c","wgslCombinedSha256":"142817a1a53df2fc131733cc565f02c2191f180be912ab0c985314471164ee1e"},"v6/velocity/core_mr_ibl_shadow_ssao/alpha=0":{"variantId":2,"passKind":4,"flags":0,"variantKey":"v6/velocity/core_mr_ibl_shadow_ssao/alpha=0","glslVertexSha256":"5766308a4c69637ae8556b5dec87c86d6c9374ebcd220fad5588ee94b67b3e25","glslFragmentSha256":"c61bf55a25603c671657d23020908fd795ff0e409873b66cd6e6d0925c6de263","glslCombinedSha256":"93c45a85e5a5986ee6ef7222776e3b6b9560fb0ac080e7f87c7affbf72cf1e65","wgslVertexSha256":"a2e928ee38f743180d85565e4d31d81f0fe0c300985db957267b40e9098ceb26","wgslFragmentSha256":"143881135cb3bdfb0cf07741deb9138a798973b9be5b5f016e037ac961c8d33b","wgslCombinedSha256":"55121160b038deb77528df799054fa7a4793b312c7d3bbed015ced787d9ffc74"},"v6/color_pbr/clearcoat_sheen_ibl_shadow/alpha=0":{"variantId":3,"passKind":0,"flags":0,"variantKey":"v6/color_pbr/clearcoat_sheen_ibl_shadow/alpha=0","glslVertexSha256":"b8a46acc0e26ded5d88e6387fbbb3e80d3b886a8fd6492d064d8d8d485ee7f9c","glslFragmentSha256":"7fca1d82cd33ac376a5529c7a14b7d4d4ed64a825d6cd3212e038a182b6dc91c","glslCombinedSha256":"cbfff43056a56a0b456cfe6ccdf23421c1aa53d80571c458c712fe29b11140eb","wgslVertexSha256":"f17bf9b3e5adee6b3468ea2399284b141fa60101eafb491214fc210c149bbbd7","wgslFragmentSha256":"b1f2e4e1aeecfaa0e667d694b64e1734e24c9a3e9cedca8dc4aebe94ecf337d2","wgslCombinedSha256":"1b28e6ec02fe24d117b37779c1ac334a8b0c0be176b754b8dd38855c6e7cc2f7"},"v6/shadow_depth/clearcoat_sheen_ibl_shadow/alpha=0":{"variantId":3,"passKind":1,"flags":0,"variantKey":"v6/shadow_depth/clearcoat_sheen_ibl_shadow/alpha=0","glslVertexSha256":"7b74f68387474d9ab3b8771a88b7e1fdfa7bd56617e586e55f2d31a9ffc59cd9","glslFragmentSha256":"1db350c87286c606134855ec4ffd6d04f489390185dbe35b2b3e2d3c56ddcb2d","glslCombinedSha256":"0ef6a865c76221dfe6b656073961b775e8e223d8569babf3fdea6840f53dd0d1","wgslVertexSha256":"f815fe7d6f446b16b0bf9e94b1eceb1e1a2eca4547eab4d72ef940773e8b1c3b","wgslFragmentSha256":"4f019df656d670b0284b7785686635b235b796023530c134212fee5052b8759e","wgslCombinedSha256":"1f295c8d17f135f0f3bfdfd53bdf3f54ec08448a8c33636c6e990cd5ed7243e2"},"v6/depth_normal_prepass/clearcoat_sheen_ibl_shadow/alpha=0":{"variantId":3,"passKind":2,"flags":0,"variantKey":"v6/depth_normal_prepass/clearcoat_sheen_ibl_shadow/alpha=0","glslVertexSha256":"72339cfe884d20f11f747615e3234d43b30f33f69eb268a19c0ed120d78b83f8","glslFragmentSha256":"c059bb25d7dcfaf31fa0dfcf5378be8413953cd9fddda2a49b4c491b2bc35332","glslCombinedSha256":"a724a3a1b433d081cb55f751bf2b962ec0d117921172afa27c7bef816d5e7a3d","wgslVertexSha256":"35fd7318a1ab9645e6b2ea19eb473c593433136464f534036c3ccaec445e303d","wgslFragmentSha256":"77003e221f03d0a60d5e127ebf7f8f5d541f7b1af489001a88e2ddd98d1d38d1","wgslCombinedSha256":"a7d1e4c4fbfe3477a0559205213b364ea0f85570eae26613e455f60a3cbefded"},"v6/planar_reflection/clearcoat_sheen_ibl_shadow/alpha=0+clip":{"variantId":3,"passKind":3,"flags":0,"variantKey":"v6/planar_reflection/clearcoat_sheen_ibl_shadow/alpha=0+clip","glslVertexSha256":"b8a46acc0e26ded5d88e6387fbbb3e80d3b886a8fd6492d064d8d8d485ee7f9c","glslFragmentSha256":"7fca1d82cd33ac376a5529c7a14b7d4d4ed64a825d6cd3212e038a182b6dc91c","glslCombinedSha256":"cbfff43056a56a0b456cfe6ccdf23421c1aa53d80571c458c712fe29b11140eb","wgslVertexSha256":"f17bf9b3e5adee6b3468ea2399284b141fa60101eafb491214fc210c149bbbd7","wgslFragmentSha256":"b1f2e4e1aeecfaa0e667d694b64e1734e24c9a3e9cedca8dc4aebe94ecf337d2","wgslCombinedSha256":"1b28e6ec02fe24d117b37779c1ac334a8b0c0be176b754b8dd38855c6e7cc2f7"},"v6/velocity/clearcoat_sheen_ibl_shadow/alpha=0":{"variantId":3,"passKind":4,"flags":0,"variantKey":"v6/velocity/clearcoat_sheen_ibl_shadow/alpha=0","glslVertexSha256":"5766308a4c69637ae8556b5dec87c86d6c9374ebcd220fad5588ee94b67b3e25","glslFragmentSha256":"c61bf55a25603c671657d23020908fd795ff0e409873b66cd6e6d0925c6de263","glslCombinedSha256":"93c45a85e5a5986ee6ef7222776e3b6b9560fb0ac080e7f87c7affbf72cf1e65","wgslVertexSha256":"a2e928ee38f743180d85565e4d31d81f0fe0c300985db957267b40e9098ceb26","wgslFragmentSha256":"143881135cb3bdfb0cf07741deb9138a798973b9be5b5f016e037ac961c8d33b","wgslCombinedSha256":"55121160b038deb77528df799054fa7a4793b312c7d3bbed015ced787d9ffc74"},"v6/color_pbr/clearcoat_sheen_ibl_shadow_ssao/alpha=0":{"variantId":4,"passKind":0,"flags":0,"variantKey":"v6/color_pbr/clearcoat_sheen_ibl_shadow_ssao/alpha=0","glslVertexSha256":"b8a46acc0e26ded5d88e6387fbbb3e80d3b886a8fd6492d064d8d8d485ee7f9c","glslFragmentSha256":"c20b5de591452e5fc90d87c7b853c4f16d13ba6cc39ae03de8aa93e8c1106bdd","glslCombinedSha256":"9585f641bce6d283338906894930ee3e665d02617a2c5dbd5452dc395f69bd34","wgslVertexSha256":"f17bf9b3e5adee6b3468ea2399284b141fa60101eafb491214fc210c149bbbd7","wgslFragmentSha256":"3301a1f51760cb4866adafcfb6f036210f57e05639d78a3836e1fa02c1427d85","wgslCombinedSha256":"b0ca9fccc411932910450a64344aa13fb689538de64b9db01b8ea0b2efb37947"},"v6/shadow_depth/clearcoat_sheen_ibl_shadow_ssao/alpha=0":{"variantId":4,"passKind":1,"flags":0,"variantKey":"v6/shadow_depth/clearcoat_sheen_ibl_shadow_ssao/alpha=0","glslVertexSha256":"7b74f68387474d9ab3b8771a88b7e1fdfa7bd56617e586e55f2d31a9ffc59cd9","glslFragmentSha256":"1db350c87286c606134855ec4ffd6d04f489390185dbe35b2b3e2d3c56ddcb2d","glslCombinedSha256":"0ef6a865c76221dfe6b656073961b775e8e223d8569babf3fdea6840f53dd0d1","wgslVertexSha256":"f815fe7d6f446b16b0bf9e94b1eceb1e1a2eca4547eab4d72ef940773e8b1c3b","wgslFragmentSha256":"4f019df656d670b0284b7785686635b235b796023530c134212fee5052b8759e","wgslCombinedSha256":"1f295c8d17f135f0f3bfdfd53bdf3f54ec08448a8c33636c6e990cd5ed7243e2"},"v6/depth_normal_prepass/clearcoat_sheen_ibl_shadow_ssao/alpha=0":{"variantId":4,"passKind":2,"flags":0,"variantKey":"v6/depth_normal_prepass/clearcoat_sheen_ibl_shadow_ssao/alpha=0","glslVertexSha256":"72339cfe884d20f11f747615e3234d43b30f33f69eb268a19c0ed120d78b83f8","glslFragmentSha256":"c059bb25d7dcfaf31fa0dfcf5378be8413953cd9fddda2a49b4c491b2bc35332","glslCombinedSha256":"a724a3a1b433d081cb55f751bf2b962ec0d117921172afa27c7bef816d5e7a3d","wgslVertexSha256":"35fd7318a1ab9645e6b2ea19eb473c593433136464f534036c3ccaec445e303d","wgslFragmentSha256":"77003e221f03d0a60d5e127ebf7f8f5d541f7b1af489001a88e2ddd98d1d38d1","wgslCombinedSha256":"a7d1e4c4fbfe3477a0559205213b364ea0f85570eae26613e455f60a3cbefded"},"v6/planar_reflection/clearcoat_sheen_ibl_shadow_ssao/alpha=0+clip":{"variantId":4,"passKind":3,"flags":0,"variantKey":"v6/planar_reflection/clearcoat_sheen_ibl_shadow_ssao/alpha=0+clip","glslVertexSha256":"b8a46acc0e26ded5d88e6387fbbb3e80d3b886a8fd6492d064d8d8d485ee7f9c","glslFragmentSha256":"c20b5de591452e5fc90d87c7b853c4f16d13ba6cc39ae03de8aa93e8c1106bdd","glslCombinedSha256":"9585f641bce6d283338906894930ee3e665d02617a2c5dbd5452dc395f69bd34","wgslVertexSha256":"f17bf9b3e5adee6b3468ea2399284b141fa60101eafb491214fc210c149bbbd7","wgslFragmentSha256":"3301a1f51760cb4866adafcfb6f036210f57e05639d78a3836e1fa02c1427d85","wgslCombinedSha256":"b0ca9fccc411932910450a64344aa13fb689538de64b9db01b8ea0b2efb37947"},"v6/velocity/clearcoat_sheen_ibl_shadow_ssao/alpha=0":{"variantId":4,"passKind":4,"flags":0,"variantKey":"v6/velocity/clearcoat_sheen_ibl_shadow_ssao/alpha=0","glslVertexSha256":"5766308a4c69637ae8556b5dec87c86d6c9374ebcd220fad5588ee94b67b3e25","glslFragmentSha256":"c61bf55a25603c671657d23020908fd795ff0e409873b66cd6e6d0925c6de263","glslCombinedSha256":"93c45a85e5a5986ee6ef7222776e3b6b9560fb0ac080e7f87c7affbf72cf1e65","wgslVertexSha256":"a2e928ee38f743180d85565e4d31d81f0fe0c300985db957267b40e9098ceb26","wgslFragmentSha256":"143881135cb3bdfb0cf07741deb9138a798973b9be5b5f016e037ac961c8d33b","wgslCombinedSha256":"55121160b038deb77528df799054fa7a4793b312c7d3bbed015ced787d9ffc74"},"v6/color_pbr/mixed_clearcoat_sheen_transmission_ibl_shadow/alpha=0":{"variantId":5,"passKind":0,"flags":0,"variantKey":"v6/color_pbr/mixed_clearcoat_sheen_transmission_ibl_shadow/alpha=0","glslVertexSha256":"b8a46acc0e26ded5d88e6387fbbb3e80d3b886a8fd6492d064d8d8d485ee7f9c","glslFragmentSha256":"191ec022fe739bb0e5290a01b84240c61dde7a92433be8bb532774b90674d97c","glslCombinedSha256":"1bb9e420562b6ed25fa01cdbea56f6eaaf0da2bd2954568cb34d6182f4ab4571","wgslVertexSha256":"f17bf9b3e5adee6b3468ea2399284b141fa60101eafb491214fc210c149bbbd7","wgslFragmentSha256":"e97f5bfbf663bdc3c804d359e8b4ebd829145de6dc15eb174d8f0fce82e39c05","wgslCombinedSha256":"779d55f94cdc637b5ebce491032d00722f2ec78ae2f02f969055f6d7fa8c2d9a"},"v6/shadow_depth/mixed_clearcoat_sheen_transmission_ibl_shadow/alpha=0":{"variantId":5,"passKind":1,"flags":0,"variantKey":"v6/shadow_depth/mixed_clearcoat_sheen_transmission_ibl_shadow/alpha=0","glslVertexSha256":"7b74f68387474d9ab3b8771a88b7e1fdfa7bd56617e586e55f2d31a9ffc59cd9","glslFragmentSha256":"1db350c87286c606134855ec4ffd6d04f489390185dbe35b2b3e2d3c56ddcb2d","glslCombinedSha256":"0ef6a865c76221dfe6b656073961b775e8e223d8569babf3fdea6840f53dd0d1","wgslVertexSha256":"f815fe7d6f446b16b0bf9e94b1eceb1e1a2eca4547eab4d72ef940773e8b1c3b","wgslFragmentSha256":"4f019df656d670b0284b7785686635b235b796023530c134212fee5052b8759e","wgslCombinedSha256":"1f295c8d17f135f0f3bfdfd53bdf3f54ec08448a8c33636c6e990cd5ed7243e2"},"v6/depth_normal_prepass/mixed_clearcoat_sheen_transmission_ibl_shadow/alpha=0":{"variantId":5,"passKind":2,"flags":0,"variantKey":"v6/depth_normal_prepass/mixed_clearcoat_sheen_transmission_ibl_shadow/alpha=0","glslVertexSha256":"72339cfe884d20f11f747615e3234d43b30f33f69eb268a19c0ed120d78b83f8","glslFragmentSha256":"c059bb25d7dcfaf31fa0dfcf5378be8413953cd9fddda2a49b4c491b2bc35332","glslCombinedSha256":"a724a3a1b433d081cb55f751bf2b962ec0d117921172afa27c7bef816d5e7a3d","wgslVertexSha256":"35fd7318a1ab9645e6b2ea19eb473c593433136464f534036c3ccaec445e303d","wgslFragmentSha256":"77003e221f03d0a60d5e127ebf7f8f5d541f7b1af489001a88e2ddd98d1d38d1","wgslCombinedSha256":"a7d1e4c4fbfe3477a0559205213b364ea0f85570eae26613e455f60a3cbefded"},"v6/planar_reflection/mixed_clearcoat_sheen_transmission_ibl_shadow/alpha=0+clip":{"variantId":5,"passKind":3,"flags":0,"variantKey":"v6/planar_reflection/mixed_clearcoat_sheen_transmission_ibl_shadow/alpha=0+clip","glslVertexSha256":"b8a46acc0e26ded5d88e6387fbbb3e80d3b886a8fd6492d064d8d8d485ee7f9c","glslFragmentSha256":"191ec022fe739bb0e5290a01b84240c61dde7a92433be8bb532774b90674d97c","glslCombinedSha256":"1bb9e420562b6ed25fa01cdbea56f6eaaf0da2bd2954568cb34d6182f4ab4571","wgslVertexSha256":"f17bf9b3e5adee6b3468ea2399284b141fa60101eafb491214fc210c149bbbd7","wgslFragmentSha256":"e97f5bfbf663bdc3c804d359e8b4ebd829145de6dc15eb174d8f0fce82e39c05","wgslCombinedSha256":"779d55f94cdc637b5ebce491032d00722f2ec78ae2f02f969055f6d7fa8c2d9a"},"v6/velocity/mixed_clearcoat_sheen_transmission_ibl_shadow/alpha=0":{"variantId":5,"passKind":4,"flags":0,"variantKey":"v6/velocity/mixed_clearcoat_sheen_transmission_ibl_shadow/alpha=0","glslVertexSha256":"5766308a4c69637ae8556b5dec87c86d6c9374ebcd220fad5588ee94b67b3e25","glslFragmentSha256":"c61bf55a25603c671657d23020908fd795ff0e409873b66cd6e6d0925c6de263","glslCombinedSha256":"93c45a85e5a5986ee6ef7222776e3b6b9560fb0ac080e7f87c7affbf72cf1e65","wgslVertexSha256":"a2e928ee38f743180d85565e4d31d81f0fe0c300985db957267b40e9098ceb26","wgslFragmentSha256":"143881135cb3bdfb0cf07741deb9138a798973b9be5b5f016e037ac961c8d33b","wgslCombinedSha256":"55121160b038deb77528df799054fa7a4793b312c7d3bbed015ced787d9ffc74"},"v6/color_pbr/extended_mixed_specular_transmission_ibl_shadow/alpha=0":{"variantId":6,"passKind":0,"flags":0,"variantKey":"v6/color_pbr/extended_mixed_specular_transmission_ibl_shadow/alpha=0","glslVertexSha256":"b8a46acc0e26ded5d88e6387fbbb3e80d3b886a8fd6492d064d8d8d485ee7f9c","glslFragmentSha256":"eb6e39fc20dda60fc101ba391cd4c6fb546b0c618ad8a9bb9857c5bd30b88a1a","glslCombinedSha256":"b49c47ab8b53c75811418de4e1a6857da60547cee3e52ca0c5645d5661caf4da","wgslVertexSha256":"f17bf9b3e5adee6b3468ea2399284b141fa60101eafb491214fc210c149bbbd7","wgslFragmentSha256":"2702a45ca3f51dcb594d3deedb8b91765ebf410d5a53a65537fae67bb57b0621","wgslCombinedSha256":"e07e04b68a78cb96902de6bdd0b55723507ab85252cd8d454a7f61eb808927c9"},"v6/shadow_depth/extended_mixed_specular_transmission_ibl_shadow/alpha=0":{"variantId":6,"passKind":1,"flags":0,"variantKey":"v6/shadow_depth/extended_mixed_specular_transmission_ibl_shadow/alpha=0","glslVertexSha256":"7b74f68387474d9ab3b8771a88b7e1fdfa7bd56617e586e55f2d31a9ffc59cd9","glslFragmentSha256":"1db350c87286c606134855ec4ffd6d04f489390185dbe35b2b3e2d3c56ddcb2d","glslCombinedSha256":"0ef6a865c76221dfe6b656073961b775e8e223d8569babf3fdea6840f53dd0d1","wgslVertexSha256":"f815fe7d6f446b16b0bf9e94b1eceb1e1a2eca4547eab4d72ef940773e8b1c3b","wgslFragmentSha256":"4f019df656d670b0284b7785686635b235b796023530c134212fee5052b8759e","wgslCombinedSha256":"1f295c8d17f135f0f3bfdfd53bdf3f54ec08448a8c33636c6e990cd5ed7243e2"},"v6/depth_normal_prepass/extended_mixed_specular_transmission_ibl_shadow/alpha=0":{"variantId":6,"passKind":2,"flags":0,"variantKey":"v6/depth_normal_prepass/extended_mixed_specular_transmission_ibl_shadow/alpha=0","glslVertexSha256":"72339cfe884d20f11f747615e3234d43b30f33f69eb268a19c0ed120d78b83f8","glslFragmentSha256":"c059bb25d7dcfaf31fa0dfcf5378be8413953cd9fddda2a49b4c491b2bc35332","glslCombinedSha256":"a724a3a1b433d081cb55f751bf2b962ec0d117921172afa27c7bef816d5e7a3d","wgslVertexSha256":"35fd7318a1ab9645e6b2ea19eb473c593433136464f534036c3ccaec445e303d","wgslFragmentSha256":"77003e221f03d0a60d5e127ebf7f8f5d541f7b1af489001a88e2ddd98d1d38d1","wgslCombinedSha256":"a7d1e4c4fbfe3477a0559205213b364ea0f85570eae26613e455f60a3cbefded"},"v6/planar_reflection/extended_mixed_specular_transmission_ibl_shadow/alpha=0+clip":{"variantId":6,"passKind":3,"flags":0,"variantKey":"v6/planar_reflection/extended_mixed_specular_transmission_ibl_shadow/alpha=0+clip","glslVertexSha256":"b8a46acc0e26ded5d88e6387fbbb3e80d3b886a8fd6492d064d8d8d485ee7f9c","glslFragmentSha256":"eb6e39fc20dda60fc101ba391cd4c6fb546b0c618ad8a9bb9857c5bd30b88a1a","glslCombinedSha256":"b49c47ab8b53c75811418de4e1a6857da60547cee3e52ca0c5645d5661caf4da","wgslVertexSha256":"f17bf9b3e5adee6b3468ea2399284b141fa60101eafb491214fc210c149bbbd7","wgslFragmentSha256":"2702a45ca3f51dcb594d3deedb8b91765ebf410d5a53a65537fae67bb57b0621","wgslCombinedSha256":"e07e04b68a78cb96902de6bdd0b55723507ab85252cd8d454a7f61eb808927c9"},"v6/velocity/extended_mixed_specular_transmission_ibl_shadow/alpha=0":{"variantId":6,"passKind":4,"flags":0,"variantKey":"v6/velocity/extended_mixed_specular_transmission_ibl_shadow/alpha=0","glslVertexSha256":"5766308a4c69637ae8556b5dec87c86d6c9374ebcd220fad5588ee94b67b3e25","glslFragmentSha256":"c61bf55a25603c671657d23020908fd795ff0e409873b66cd6e6d0925c6de263","glslCombinedSha256":"93c45a85e5a5986ee6ef7222776e3b6b9560fb0ac080e7f87c7affbf72cf1e65","wgslVertexSha256":"a2e928ee38f743180d85565e4d31d81f0fe0c300985db957267b40e9098ceb26","wgslFragmentSha256":"143881135cb3bdfb0cf07741deb9138a798973b9be5b5f016e037ac961c8d33b","wgslCombinedSha256":"55121160b038deb77528df799054fa7a4793b312c7d3bbed015ced787d9ffc74"},"v6/color_pbr/extended_opaque_clearcoat_sheen_specular_ibl_shadow_ssao/alpha=0":{"variantId":7,"passKind":0,"flags":0,"variantKey":"v6/color_pbr/extended_opaque_clearcoat_sheen_specular_ibl_shadow_ssao/alpha=0","glslVertexSha256":"b8a46acc0e26ded5d88e6387fbbb3e80d3b886a8fd6492d064d8d8d485ee7f9c","glslFragmentSha256":"b964477dcdfc78dc328e2f437a47e507709e57d33ccf2e1933564a05b019b98e","glslCombinedSha256":"c59cf88a76ab5269af9304b12dd60a2c9326281d9b8614b987ef6c631f4a7c6b","wgslVertexSha256":"f17bf9b3e5adee6b3468ea2399284b141fa60101eafb491214fc210c149bbbd7","wgslFragmentSha256":"b8680b556544e61b297bbff0c40a6d22c901e0fce13f637769d13776e0893c20","wgslCombinedSha256":"6a84b4b70bb73d439969a10a49873145e3a807a9806b59de67d28d8e986dfd81"},"v6/shadow_depth/extended_opaque_clearcoat_sheen_specular_ibl_shadow_ssao/alpha=0":{"variantId":7,"passKind":1,"flags":0,"variantKey":"v6/shadow_depth/extended_opaque_clearcoat_sheen_specular_ibl_shadow_ssao/alpha=0","glslVertexSha256":"7b74f68387474d9ab3b8771a88b7e1fdfa7bd56617e586e55f2d31a9ffc59cd9","glslFragmentSha256":"1db350c87286c606134855ec4ffd6d04f489390185dbe35b2b3e2d3c56ddcb2d","glslCombinedSha256":"0ef6a865c76221dfe6b656073961b775e8e223d8569babf3fdea6840f53dd0d1","wgslVertexSha256":"f815fe7d6f446b16b0bf9e94b1eceb1e1a2eca4547eab4d72ef940773e8b1c3b","wgslFragmentSha256":"4f019df656d670b0284b7785686635b235b796023530c134212fee5052b8759e","wgslCombinedSha256":"1f295c8d17f135f0f3bfdfd53bdf3f54ec08448a8c33636c6e990cd5ed7243e2"},"v6/depth_normal_prepass/extended_opaque_clearcoat_sheen_specular_ibl_shadow_ssao/alpha=0":{"variantId":7,"passKind":2,"flags":0,"variantKey":"v6/depth_normal_prepass/extended_opaque_clearcoat_sheen_specular_ibl_shadow_ssao/alpha=0","glslVertexSha256":"72339cfe884d20f11f747615e3234d43b30f33f69eb268a19c0ed120d78b83f8","glslFragmentSha256":"c059bb25d7dcfaf31fa0dfcf5378be8413953cd9fddda2a49b4c491b2bc35332","glslCombinedSha256":"a724a3a1b433d081cb55f751bf2b962ec0d117921172afa27c7bef816d5e7a3d","wgslVertexSha256":"35fd7318a1ab9645e6b2ea19eb473c593433136464f534036c3ccaec445e303d","wgslFragmentSha256":"77003e221f03d0a60d5e127ebf7f8f5d541f7b1af489001a88e2ddd98d1d38d1","wgslCombinedSha256":"a7d1e4c4fbfe3477a0559205213b364ea0f85570eae26613e455f60a3cbefded"},"v6/planar_reflection/extended_opaque_clearcoat_sheen_specular_ibl_shadow_ssao/alpha=0+clip":{"variantId":7,"passKind":3,"flags":0,"variantKey":"v6/planar_reflection/extended_opaque_clearcoat_sheen_specular_ibl_shadow_ssao/alpha=0+clip","glslVertexSha256":"b8a46acc0e26ded5d88e6387fbbb3e80d3b886a8fd6492d064d8d8d485ee7f9c","glslFragmentSha256":"b964477dcdfc78dc328e2f437a47e507709e57d33ccf2e1933564a05b019b98e","glslCombinedSha256":"c59cf88a76ab5269af9304b12dd60a2c9326281d9b8614b987ef6c631f4a7c6b","wgslVertexSha256":"f17bf9b3e5adee6b3468ea2399284b141fa60101eafb491214fc210c149bbbd7","wgslFragmentSha256":"b8680b556544e61b297bbff0c40a6d22c901e0fce13f637769d13776e0893c20","wgslCombinedSha256":"6a84b4b70bb73d439969a10a49873145e3a807a9806b59de67d28d8e986dfd81"},"v6/velocity/extended_opaque_clearcoat_sheen_specular_ibl_shadow_ssao/alpha=0":{"variantId":7,"passKind":4,"flags":0,"variantKey":"v6/velocity/extended_opaque_clearcoat_sheen_specular_ibl_shadow_ssao/alpha=0","glslVertexSha256":"5766308a4c69637ae8556b5dec87c86d6c9374ebcd220fad5588ee94b67b3e25","glslFragmentSha256":"c61bf55a25603c671657d23020908fd795ff0e409873b66cd6e6d0925c6de263","glslCombinedSha256":"93c45a85e5a5986ee6ef7222776e3b6b9560fb0ac080e7f87c7affbf72cf1e65","wgslVertexSha256":"a2e928ee38f743180d85565e4d31d81f0fe0c300985db957267b40e9098ceb26","wgslFragmentSha256":"143881135cb3bdfb0cf07741deb9138a798973b9be5b5f016e037ac961c8d33b","wgslCombinedSha256":"55121160b038deb77528df799054fa7a4793b312c7d3bbed015ced787d9ffc74"},"v6/color_pbr/ssao_and_post_passes/alpha=0":{"variantId":8,"passKind":0,"flags":0,"variantKey":"v6/color_pbr/ssao_and_post_passes/alpha=0","glslVertexSha256":"33ab83d5986ef1370c6c6134d144a7da99e43f5e895447d506157b0d0a2beea6","glslFragmentSha256":"d629d319e743345f106b5fc21dbd13b5638722f4806b5ab349b174f2a47a73f1","glslCombinedSha256":"ae0eeaa0b59d1e76cbd793932335ea4bd59f4c923df736986031a61fd9b032bd","wgslVertexSha256":"0e5959b5f59b037757eb701cd8f916b83eca12058b8dc0470fc7c81207cd70a4","wgslFragmentSha256":"c6ceb0deb562409ff1e3cee35d4633796140e82dda62c70e7b3a99f59abdbf90","wgslCombinedSha256":"4336901ed06cc3ae55d701564e5bb415b118f9a55e2af312f20b7957613a9a7d"},"v6/shadow_depth/ssao_and_post_passes/alpha=0":{"variantId":8,"passKind":1,"flags":0,"variantKey":"v6/shadow_depth/ssao_and_post_passes/alpha=0","glslVertexSha256":"7b74f68387474d9ab3b8771a88b7e1fdfa7bd56617e586e55f2d31a9ffc59cd9","glslFragmentSha256":"1db350c87286c606134855ec4ffd6d04f489390185dbe35b2b3e2d3c56ddcb2d","glslCombinedSha256":"0ef6a865c76221dfe6b656073961b775e8e223d8569babf3fdea6840f53dd0d1","wgslVertexSha256":"f815fe7d6f446b16b0bf9e94b1eceb1e1a2eca4547eab4d72ef940773e8b1c3b","wgslFragmentSha256":"4f019df656d670b0284b7785686635b235b796023530c134212fee5052b8759e","wgslCombinedSha256":"1f295c8d17f135f0f3bfdfd53bdf3f54ec08448a8c33636c6e990cd5ed7243e2"},"v6/depth_normal_prepass/ssao_and_post_passes/alpha=0":{"variantId":8,"passKind":2,"flags":0,"variantKey":"v6/depth_normal_prepass/ssao_and_post_passes/alpha=0","glslVertexSha256":"72339cfe884d20f11f747615e3234d43b30f33f69eb268a19c0ed120d78b83f8","glslFragmentSha256":"c059bb25d7dcfaf31fa0dfcf5378be8413953cd9fddda2a49b4c491b2bc35332","glslCombinedSha256":"a724a3a1b433d081cb55f751bf2b962ec0d117921172afa27c7bef816d5e7a3d","wgslVertexSha256":"35fd7318a1ab9645e6b2ea19eb473c593433136464f534036c3ccaec445e303d","wgslFragmentSha256":"77003e221f03d0a60d5e127ebf7f8f5d541f7b1af489001a88e2ddd98d1d38d1","wgslCombinedSha256":"a7d1e4c4fbfe3477a0559205213b364ea0f85570eae26613e455f60a3cbefded"},"v6/planar_reflection/ssao_and_post_passes/alpha=0+clip":{"variantId":8,"passKind":3,"flags":0,"variantKey":"v6/planar_reflection/ssao_and_post_passes/alpha=0+clip","glslVertexSha256":"33ab83d5986ef1370c6c6134d144a7da99e43f5e895447d506157b0d0a2beea6","glslFragmentSha256":"d629d319e743345f106b5fc21dbd13b5638722f4806b5ab349b174f2a47a73f1","glslCombinedSha256":"ae0eeaa0b59d1e76cbd793932335ea4bd59f4c923df736986031a61fd9b032bd","wgslVertexSha256":"0e5959b5f59b037757eb701cd8f916b83eca12058b8dc0470fc7c81207cd70a4","wgslFragmentSha256":"c6ceb0deb562409ff1e3cee35d4633796140e82dda62c70e7b3a99f59abdbf90","wgslCombinedSha256":"4336901ed06cc3ae55d701564e5bb415b118f9a55e2af312f20b7957613a9a7d"},"v6/velocity/ssao_and_post_passes/alpha=0":{"variantId":8,"passKind":4,"flags":0,"variantKey":"v6/velocity/ssao_and_post_passes/alpha=0","glslVertexSha256":"5766308a4c69637ae8556b5dec87c86d6c9374ebcd220fad5588ee94b67b3e25","glslFragmentSha256":"c61bf55a25603c671657d23020908fd795ff0e409873b66cd6e6d0925c6de263","glslCombinedSha256":"93c45a85e5a5986ee6ef7222776e3b6b9560fb0ac080e7f87c7affbf72cf1e65","wgslVertexSha256":"a2e928ee38f743180d85565e4d31d81f0fe0c300985db957267b40e9098ceb26","wgslFragmentSha256":"143881135cb3bdfb0cf07741deb9138a798973b9be5b5f016e037ac961c8d33b","wgslCombinedSha256":"55121160b038deb77528df799054fa7a4793b312c7d3bbed015ced787d9ffc74"},"v6/color_pbr/core_mr_ibl_shadow/alpha=0+skin256":{"variantId":1,"passKind":0,"flags":8,"variantKey":"v6/color_pbr/core_mr_ibl_shadow/alpha=0+skin256","glslVertexSha256":"7905c93334ade5f9ed7377f2148550f8ef77389c65df073ce8a804226d69b231","glslFragmentSha256":"73d6b009b8abf0a21077dd4419782e2512cb25d9ff2d11fc7bf5687fd30fb285","glslCombinedSha256":"86199365c86594acb9e05798bdfe7c5cf9d0d441b9ec428f5fcf51fd906ea2d4","wgslVertexSha256":"f5ed6561c116a38f338be0e604cbf843fbdb11841aaf9ae15de8b6554af8e3fa","wgslFragmentSha256":"7c4eac4efbaa2e3004cc6dcd0954f51ef1821a5d5e1c4d0d441e8a7d7db1e1c3","wgslCombinedSha256":"537b7a4f7974696dd01f1991baae142434670547ebac325b1185ef741d262356"},"v6/shadow_depth/core_mr_ibl_shadow/alpha=0+skin256":{"variantId":1,"passKind":1,"flags":8,"variantKey":"v6/shadow_depth/core_mr_ibl_shadow/alpha=0+skin256","glslVertexSha256":"b75f685008f26826cd7790bc9b64968801b953e4466a79ee89f6a0e9542314a0","glslFragmentSha256":"1db350c87286c606134855ec4ffd6d04f489390185dbe35b2b3e2d3c56ddcb2d","glslCombinedSha256":"728f4bea05e77f9785499f6500ab019bb4a1ceb729e0182b0403a0aa8906e78a","wgslVertexSha256":"7c73eaacb3c6da060590d9afb30c06010554337fd36f6cf8cbb80c774ea54f17","wgslFragmentSha256":"4f019df656d670b0284b7785686635b235b796023530c134212fee5052b8759e","wgslCombinedSha256":"48fe82e0cafd4b7113b876299fe237a9b0376e9f3aff88660fb43536f7adf5e7"},"v6/depth_normal_prepass/core_mr_ibl_shadow/alpha=0+skin256":{"variantId":1,"passKind":2,"flags":8,"variantKey":"v6/depth_normal_prepass/core_mr_ibl_shadow/alpha=0+skin256","glslVertexSha256":"c0d67db4fc4d99679b2c00593689ba5623c57793ea58d0239a035c1d5fe3aaa2","glslFragmentSha256":"c059bb25d7dcfaf31fa0dfcf5378be8413953cd9fddda2a49b4c491b2bc35332","glslCombinedSha256":"468a75453a91d5b4eb6081753f0b560294cedbe37b29f5f0d53c672165e571fd","wgslVertexSha256":"53d6aed294229ef783c3e86d96a6d92a0322c5f0e8fb908da276e94024be47d9","wgslFragmentSha256":"77003e221f03d0a60d5e127ebf7f8f5d541f7b1af489001a88e2ddd98d1d38d1","wgslCombinedSha256":"e2c4b65cd5d8eec267753caaf54c19abdd407b1701ef30f3714b4119aff53b37"},"v6/planar_reflection/core_mr_ibl_shadow/alpha=0+skin256+clip":{"variantId":1,"passKind":3,"flags":8,"variantKey":"v6/planar_reflection/core_mr_ibl_shadow/alpha=0+skin256+clip","glslVertexSha256":"7905c93334ade5f9ed7377f2148550f8ef77389c65df073ce8a804226d69b231","glslFragmentSha256":"73d6b009b8abf0a21077dd4419782e2512cb25d9ff2d11fc7bf5687fd30fb285","glslCombinedSha256":"86199365c86594acb9e05798bdfe7c5cf9d0d441b9ec428f5fcf51fd906ea2d4","wgslVertexSha256":"f5ed6561c116a38f338be0e604cbf843fbdb11841aaf9ae15de8b6554af8e3fa","wgslFragmentSha256":"7c4eac4efbaa2e3004cc6dcd0954f51ef1821a5d5e1c4d0d441e8a7d7db1e1c3","wgslCombinedSha256":"537b7a4f7974696dd01f1991baae142434670547ebac325b1185ef741d262356"},"v6/velocity/core_mr_ibl_shadow/alpha=0+skin256":{"variantId":1,"passKind":4,"flags":8,"variantKey":"v6/velocity/core_mr_ibl_shadow/alpha=0+skin256","glslVertexSha256":"7174bc94f3e1065270a205cd89c4c6387e05fdc223169c9b0937fa43283bbc18","glslFragmentSha256":"c61bf55a25603c671657d23020908fd795ff0e409873b66cd6e6d0925c6de263","glslCombinedSha256":"2b73a4d4015a5ede6d33cdd9e5bb11fafa6b3d5ef4d60c2c48798f526a5a1d18","wgslVertexSha256":"db480433109f0e24d14419a4d420d3700c77659f91a86e382667e2d1732c3253","wgslFragmentSha256":"143881135cb3bdfb0cf07741deb9138a798973b9be5b5f016e037ac961c8d33b","wgslCombinedSha256":"de29744974540e54bb9553e150983371ff6f84a558e5aa9a147a8b8c8faa0985"},"v6/color_pbr/core_mr_ibl_shadow/alpha=0+skin256+morph32":{"variantId":1,"passKind":0,"flags":24,"variantKey":"v6/color_pbr/core_mr_ibl_shadow/alpha=0+skin256+morph32","glslVertexSha256":"e997cd150bad4b99cbc20439e0b168c69e641af20e4877187fac05f851d5c448","glslFragmentSha256":"73d6b009b8abf0a21077dd4419782e2512cb25d9ff2d11fc7bf5687fd30fb285","glslCombinedSha256":"9c7a8fa58b6322a1516e3d5a6bdc7abe6fe73274624cfe8a4673971b1420b9d2","wgslVertexSha256":"4682d19d1634e63a4e3bdacc4690d6b1c27472e9ed6392967371df047bfc9ff0","wgslFragmentSha256":"7c4eac4efbaa2e3004cc6dcd0954f51ef1821a5d5e1c4d0d441e8a7d7db1e1c3","wgslCombinedSha256":"d8c7a17931a6adbea9d4db3f665fc7fd9701bf8bef38b281b10d64cb6ef6198f"},"v6/shadow_depth/core_mr_ibl_shadow/alpha=0+skin256+morph32":{"variantId":1,"passKind":1,"flags":24,"variantKey":"v6/shadow_depth/core_mr_ibl_shadow/alpha=0+skin256+morph32","glslVertexSha256":"cb0ad6d957a6271a24ae56b7555b5a8c163f32da6fc67c631e7ece4c5805f25f","glslFragmentSha256":"1db350c87286c606134855ec4ffd6d04f489390185dbe35b2b3e2d3c56ddcb2d","glslCombinedSha256":"0b097f05a606f094f94596e066a7f9a794ee2cdbed0d6967f696716d505a07a2","wgslVertexSha256":"3c03601dd9470613850902033da777273b3d1a1b2361a53f449dcd9f34fb056e","wgslFragmentSha256":"4f019df656d670b0284b7785686635b235b796023530c134212fee5052b8759e","wgslCombinedSha256":"6ebf4b6bd75d2195e64728fe15fd4b95d653294e0234f7cddced033e7a4ab234"},"v6/depth_normal_prepass/core_mr_ibl_shadow/alpha=0+skin256+morph32":{"variantId":1,"passKind":2,"flags":24,"variantKey":"v6/depth_normal_prepass/core_mr_ibl_shadow/alpha=0+skin256+morph32","glslVertexSha256":"c90b571eb560bd01a6139062c10f3f935c6ef6af190951fddb193d1436a3e45a","glslFragmentSha256":"c059bb25d7dcfaf31fa0dfcf5378be8413953cd9fddda2a49b4c491b2bc35332","glslCombinedSha256":"3f5b0606d5e1f3e88b6a2bd409ba678c3c3ce75095461b1590b8380c6fb4bcbc","wgslVertexSha256":"9937ed40b8c06f5431245592f4eb3317135274f74e3789d903cfc20753ae1f39","wgslFragmentSha256":"77003e221f03d0a60d5e127ebf7f8f5d541f7b1af489001a88e2ddd98d1d38d1","wgslCombinedSha256":"ff042fd1bb95f989329e3ac8353e7b43fda757b572739471d19a6fc0162a1dff"},"v6/planar_reflection/core_mr_ibl_shadow/alpha=0+skin256+morph32+clip":{"variantId":1,"passKind":3,"flags":24,"variantKey":"v6/planar_reflection/core_mr_ibl_shadow/alpha=0+skin256+morph32+clip","glslVertexSha256":"e997cd150bad4b99cbc20439e0b168c69e641af20e4877187fac05f851d5c448","glslFragmentSha256":"73d6b009b8abf0a21077dd4419782e2512cb25d9ff2d11fc7bf5687fd30fb285","glslCombinedSha256":"9c7a8fa58b6322a1516e3d5a6bdc7abe6fe73274624cfe8a4673971b1420b9d2","wgslVertexSha256":"4682d19d1634e63a4e3bdacc4690d6b1c27472e9ed6392967371df047bfc9ff0","wgslFragmentSha256":"7c4eac4efbaa2e3004cc6dcd0954f51ef1821a5d5e1c4d0d441e8a7d7db1e1c3","wgslCombinedSha256":"d8c7a17931a6adbea9d4db3f665fc7fd9701bf8bef38b281b10d64cb6ef6198f"},"v6/velocity/core_mr_ibl_shadow/alpha=0+skin256+morph32":{"variantId":1,"passKind":4,"flags":24,"variantKey":"v6/velocity/core_mr_ibl_shadow/alpha=0+skin256+morph32","glslVertexSha256":"1f54cb281095f5f4470daa85d3d80e0d0bf9278c648f7b061da26f0505560e76","glslFragmentSha256":"c61bf55a25603c671657d23020908fd795ff0e409873b66cd6e6d0925c6de263","glslCombinedSha256":"7e6f0fb42284ccc860c1fa0ac887146a5876ec571e1d8b5b205927a1b246ce47","wgslVertexSha256":"13ef249b0d3c198ebbffeddba172819f5e375abbc6c7f45c9e6c6662164d6ca4","wgslFragmentSha256":"143881135cb3bdfb0cf07741deb9138a798973b9be5b5f016e037ac961c8d33b","wgslCombinedSha256":"de3a8ea638f60268bdedc965f134b05a38b6fa2808ae4484c2739317366ba15b"},"v6/color_pbr/core_mr_ibl_shadow/alpha=0+skin256+morph32+inst":{"variantId":1,"passKind":0,"flags":56,"variantKey":"v6/color_pbr/core_mr_ibl_shadow/alpha=0+skin256+morph32+inst","glslVertexSha256":"29f6b36c7f9c1ffc96b714f56968e0a33afaea044f8aa355648b59d8d8f42734","glslFragmentSha256":"73d6b009b8abf0a21077dd4419782e2512cb25d9ff2d11fc7bf5687fd30fb285","glslCombinedSha256":"7f0cb474d7618d697b09b1fe464715276fc2115f20852887918cfea513a1e502","wgslVertexSha256":"d0d84e2b52311c16435f85b25d9d96a7a7ba124104f662eed733ee5e5177b1dc","wgslFragmentSha256":"7c4eac4efbaa2e3004cc6dcd0954f51ef1821a5d5e1c4d0d441e8a7d7db1e1c3","wgslCombinedSha256":"43953816229ec37ff5fdb95a176efdf1114fb837d35ffb0ed1c726a37c99f710"},"v6/shadow_depth/core_mr_ibl_shadow/alpha=0+skin256+morph32+inst":{"variantId":1,"passKind":1,"flags":56,"variantKey":"v6/shadow_depth/core_mr_ibl_shadow/alpha=0+skin256+morph32+inst","glslVertexSha256":"2157e5b76ddc055a2ba4df2698253d16a2dd26b94926919fce06ea85f8f8503d","glslFragmentSha256":"1db350c87286c606134855ec4ffd6d04f489390185dbe35b2b3e2d3c56ddcb2d","glslCombinedSha256":"7965c62ea6a0d0c44ff6de8ec0ff083136360c701d5db5bf3a4d5c591bd76fa4","wgslVertexSha256":"4171bbb9090e8be263e47bf7e09d292cf5864b7c5917337bf46b9e18860d73d7","wgslFragmentSha256":"4f019df656d670b0284b7785686635b235b796023530c134212fee5052b8759e","wgslCombinedSha256":"c9c0b91103637f6ef4ab15204e0d82982b97aa33da202e1a70f8dbb29dc4fba0"},"v6/depth_normal_prepass/core_mr_ibl_shadow/alpha=0+skin256+morph32+inst":{"variantId":1,"passKind":2,"flags":56,"variantKey":"v6/depth_normal_prepass/core_mr_ibl_shadow/alpha=0+skin256+morph32+inst","glslVertexSha256":"c41663f8a850d72ba859c44948df888299824db90700c097286975eca5502763","glslFragmentSha256":"c059bb25d7dcfaf31fa0dfcf5378be8413953cd9fddda2a49b4c491b2bc35332","glslCombinedSha256":"f15e75eeee87c51e51ceacd5afc009bceff688f2bd888a502e8f12f5c6dd03a7","wgslVertexSha256":"2c26056cf868678fe7a05e58d9e2932ef28e22f478b70f6f185dbd8286d8a598","wgslFragmentSha256":"77003e221f03d0a60d5e127ebf7f8f5d541f7b1af489001a88e2ddd98d1d38d1","wgslCombinedSha256":"cf2278b4ac723b894623719f20fbd1fc7ba46fc9d3b482f58145c6a4a54ca2b1"},"v6/planar_reflection/core_mr_ibl_shadow/alpha=0+skin256+morph32+inst+clip":{"variantId":1,"passKind":3,"flags":56,"variantKey":"v6/planar_reflection/core_mr_ibl_shadow/alpha=0+skin256+morph32+inst+clip","glslVertexSha256":"29f6b36c7f9c1ffc96b714f56968e0a33afaea044f8aa355648b59d8d8f42734","glslFragmentSha256":"73d6b009b8abf0a21077dd4419782e2512cb25d9ff2d11fc7bf5687fd30fb285","glslCombinedSha256":"7f0cb474d7618d697b09b1fe464715276fc2115f20852887918cfea513a1e502","wgslVertexSha256":"d0d84e2b52311c16435f85b25d9d96a7a7ba124104f662eed733ee5e5177b1dc","wgslFragmentSha256":"7c4eac4efbaa2e3004cc6dcd0954f51ef1821a5d5e1c4d0d441e8a7d7db1e1c3","wgslCombinedSha256":"43953816229ec37ff5fdb95a176efdf1114fb837d35ffb0ed1c726a37c99f710"},"v6/velocity/core_mr_ibl_shadow/alpha=0+skin256+morph32+inst":{"variantId":1,"passKind":4,"flags":56,"variantKey":"v6/velocity/core_mr_ibl_shadow/alpha=0+skin256+morph32+inst","glslVertexSha256":"a20558144b0833f90807577802f2ae32bc1d02c1a9c90460396cf5f478894507","glslFragmentSha256":"c61bf55a25603c671657d23020908fd795ff0e409873b66cd6e6d0925c6de263","glslCombinedSha256":"f32c0891747988c4b8c61c5349b2db2cb6487bd9de27aeee39395e1a1d0db2a6","wgslVertexSha256":"87731f7a1f3844aa71b810a5e3b6ebf2baed0438822ba74ec61a79e5f166bcfe","wgslFragmentSha256":"143881135cb3bdfb0cf07741deb9138a798973b9be5b5f016e037ac961c8d33b","wgslCombinedSha256":"3fa8d67951e7459a4d01f94653b8ab5714fd4918bdcf62aa9e3dc77f38de4013"}},"postfx":{"hdrManifestSha256":"5848a33c64554f684c41d592ee59fb819b8e9383a4ba3996349c895a86a4d27b","ldrManifestSha256":"e4024ee36e131989688da02ae831e2c15632950ff4e9188666e58060601d34f4","hdr":{"gtao_horizon_occlusion":{"variantId":"gtao_horizon_occlusion","kind":"gtao_horizon_occlusion","enabled":true,"textureBindingCount":2,"glslSha256":"50c47facfdef0dc4687e695c65071b00f34fa9e92e3cc74820c0d36934016fa8","wgslSha256":"43b159f3a064d2baef774b6a7262d6f3d2635cb25bbecab383a73d02ed2013f1","combinedSha256":"f111c9f55beaccc3d6dd5321f2b745e3b249b43493a76c90785cd61a5cf1ea8e"},"bloom_masked_bright":{"variantId":"bloom_masked_bright","kind":"bloom_masked_bright","enabled":true,"textureBindingCount":2,"glslSha256":"391093929adb253fd344f9e2fa0d7abd48ee20c135e73a6fb4e421274f99fe58","wgslSha256":"d8ceb539d04c31f0cad8aa5328429ba45526b115f8d99b87ac02311caa5f1b33","combinedSha256":"db9fe2d6c109d088aeb80c62db8d9f9f237c68583ecdbfff70b1e397245b7a2d"},"bloom_downsample":{"variantId":"bloom_downsample","kind":"bloom_downsample","enabled":true,"textureBindingCount":1,"glslSha256":"1eac245eec9c1b7ba81176d97467e2912e316e503549575a82262590fcf34da4","wgslSha256":"08f793a29abcce9a75c19c564320a4ab3887df45c6cd21cb5ce2d2fad59c6c0a","combinedSha256":"ffe32a44b97b7fec54695e7a938ee56608eac5810e7054e65f6efabc60900870"},"bloom_separable_blur":{"variantId":"bloom_separable_blur","kind":"bloom_separable_blur","enabled":true,"textureBindingCount":1,"glslSha256":"f6b18b1aa3cb629bb50b9d7eaba73a06cd7620db6d222666e19e66d4a9181d56","wgslSha256":"d479a2248c4dc35f765f9379832cdbe983f56852ce6f17a86d6431af778c5810","combinedSha256":"588b0a6b5e859bac6f07e11f353a65e2f9072da295c6baf91a38f781319c5cef"},"bloom_upsample":{"variantId":"bloom_upsample","kind":"bloom_upsample","enabled":true,"textureBindingCount":1,"glslSha256":"b95bb74002c8d68dfecd34b4603a2bb5a4506cb56aae4fb161e1d060c5d83103","wgslSha256":"262914c62bbd5965360782400e7cd31536f8290e3a28bec577fa47c4b635464a","combinedSha256":"34b8431074122c4749074bd8fea44006dc0919a5abac71561cfd780377f7d8ad"},"smaa_edge_detect":{"variantId":"smaa_edge_detect","kind":"smaa_edge_detect","enabled":true,"textureBindingCount":1,"glslSha256":"d6440d60f32dd77135c666c7ac712f62f20892faab9ae8b9b8d6f5d82f17f44c","wgslSha256":"817a1c3b7384907143150d45b1cf3c80ab6afcbc53c2e5b3bcf3e2370d626b19","combinedSha256":"b139b6473a1a2006a152ffc7e150b7475e0718be854615cc4a6524e8944eed30"},"smaa_blend_weights":{"variantId":"smaa_blend_weights","kind":"smaa_blend_weights","enabled":true,"textureBindingCount":3,"glslSha256":"81999988f88944d226ae93e577c51a686b3779fdf602a0882090e2fcf758fb54","wgslSha256":"8af724b67b741202ec223c1d12d2a76bcbedb32ced2120e7838435425525203c","combinedSha256":"a803dc9004d8978867620049c7903aee25650a5bcf7e815997599bb254026435"},"smaa_neighborhood_blend":{"variantId":"smaa_neighborhood_blend","kind":"smaa_neighborhood_blend","enabled":true,"textureBindingCount":2,"glslSha256":"1a207bd7f3395d41db9fdefe7ae4a1df0f31404d546a2df40f150592794a72fc","wgslSha256":"3b34af33727e600e4ad2a07b0a97241937ffdc894c380d409d5eb13b52ce7dd8","combinedSha256":"cedf9625a724b5bf2b2149de87f874e6900463dd61bf22cc0339fffe8c2d1417"},"temporal_reprojection_aa":{"variantId":"temporal_reprojection_aa","kind":"temporal_reprojection_aa","enabled":true,"textureBindingCount":4,"glslSha256":"b0fe9d1f41e8a7c91bb97ed5346b6fcc14c9540f74366c5439c8e36eefed38b8","wgslSha256":"039c07cd325bb4c209e726a840e6d48b33c35750a50b385eee4aa6c9d122277d","combinedSha256":"74f8e82f6fafc8de9e46d6453328187e1c54b5e13ed8c538ebc56ba39f90997d"},"screen_space_reflections":{"variantId":"screen_space_reflections","kind":"screen_space_reflections","enabled":true,"textureBindingCount":4,"glslSha256":"96be9e0c8632fab856b26a38788353904496b34a20cb2c1a16146d2b8e2a1e88","wgslSha256":"12de4614d5a6f2ea2383871b40815ae08ecfc12f6a41e2e43c9382ce0859ef64","combinedSha256":"00e42b07ea810ccef574a707c8cd47ecab1e75f6ff82f4226ecc45bebb321852"},"depth_of_field_coc":{"variantId":"depth_of_field_coc","kind":"depth_of_field_coc","enabled":true,"textureBindingCount":1,"glslSha256":"017920ca90f0a975a7a07a8e36ee4c1843f94c140aeae63e7ebf396d1a83d975","wgslSha256":"babbcc1cc0d707aad88e0af9b1b9c9bce688f273fd58206009b0aa6b5f8a2a3e","combinedSha256":"cbf828fcad4deb0ed08e99c3127b888177d1ea1022268fa5dd2b6d1fd093c9ec"},"depth_of_field_bokeh":{"variantId":"depth_of_field_bokeh","kind":"depth_of_field_bokeh","enabled":true,"textureBindingCount":2,"glslSha256":"527d9a4b91712ff9ef77ff43fe3c8f60acf39066dd65a7d0c44a2a90d8f49dd5","wgslSha256":"099b873e54f43c60b34a87c4d05a4c473c8eb2d5c29a75e01c91b9035a540958","combinedSha256":"41771f14c6a0b23a843ee313873e1374604900dd47bb40b21aed2273a7598a38"},"stable_id_outline":{"variantId":"stable_id_outline","kind":"stable_id_outline","enabled":true,"textureBindingCount":3,"glslSha256":"1261d05d853f8c5262190e29e13118e5b4cacb1c52a0b7b202f4098314acc9a0","wgslSha256":"0d4f1deefddc8f7a8be274abcd21a341c7e9b74a1e32d0de0ac26e4d7ca8231c","combinedSha256":"6ea2ba01757ac6be051b3f98f8498ba0f84ee290ca6261cde658d62deeb79f88"},"color_grading_lut3d":{"variantId":"color_grading_lut3d","kind":"color_grading_lut3d","enabled":true,"textureBindingCount":2,"glslSha256":"44613235757566b61f6e511b5df39f8e71ba39d2c0a68fba4b856c68a61ed0b2","wgslSha256":"0c849416e2be0af013b9d51bd33ad01797519d5c252384833c5b4832fa7e3da3","combinedSha256":"eb75915d2c3e3058f45efabfdf328e2c761d300712df3cb6c8b2441b9f23f8cc"},"output_tonemap":{"variantId":"output_tonemap","kind":"output_tonemap","enabled":true,"textureBindingCount":1,"glslSha256":"02f13482d8e71a4a9d0a7aead701ba8765203693293189cf1b7ffce1f6617fd2","wgslSha256":"95b12f298ee1750eab58fc3f463f17c3b1875731e2866a3d44cdde33121dd302","combinedSha256":"f7ed3a3a9d62ae5d686b34ff441dec774eb385eb0d36fe4210a7772e1118ae6e"},"fxaa_311_quality":{"variantId":"fxaa_311_quality","kind":"fxaa_311_quality","enabled":true,"textureBindingCount":1,"glslSha256":"6d02b6000a78eda9c7e1d870e8528b183362cc438ef6db79c27765486e11da2e","wgslSha256":"e48437731a24853503514feac4dab9495717d7ea7bf6bd14cc96ee7de8178994","combinedSha256":"eba23188b849e3d667cca8a670463397b0d0982ed7dc081446940b1a6e5e7b09"}},"ldr":{"gtao_horizon_occlusion":{"variantId":"gtao_horizon_occlusion","kind":"gtao_horizon_occlusion","enabled":true,"textureBindingCount":2,"glslSha256":"50c47facfdef0dc4687e695c65071b00f34fa9e92e3cc74820c0d36934016fa8","wgslSha256":"43b159f3a064d2baef774b6a7262d6f3d2635cb25bbecab383a73d02ed2013f1","combinedSha256":"f111c9f55beaccc3d6dd5321f2b745e3b249b43493a76c90785cd61a5cf1ea8e"},"smaa_edge_detect":{"variantId":"smaa_edge_detect","kind":"smaa_edge_detect","enabled":true,"textureBindingCount":1,"glslSha256":"d6440d60f32dd77135c666c7ac712f62f20892faab9ae8b9b8d6f5d82f17f44c","wgslSha256":"817a1c3b7384907143150d45b1cf3c80ab6afcbc53c2e5b3bcf3e2370d626b19","combinedSha256":"b139b6473a1a2006a152ffc7e150b7475e0718be854615cc4a6524e8944eed30"},"smaa_blend_weights":{"variantId":"smaa_blend_weights","kind":"smaa_blend_weights","enabled":true,"textureBindingCount":3,"glslSha256":"81999988f88944d226ae93e577c51a686b3779fdf602a0882090e2fcf758fb54","wgslSha256":"8af724b67b741202ec223c1d12d2a76bcbedb32ced2120e7838435425525203c","combinedSha256":"a803dc9004d8978867620049c7903aee25650a5bcf7e815997599bb254026435"},"smaa_neighborhood_blend":{"variantId":"smaa_neighborhood_blend","kind":"smaa_neighborhood_blend","enabled":true,"textureBindingCount":2,"glslSha256":"1a207bd7f3395d41db9fdefe7ae4a1df0f31404d546a2df40f150592794a72fc","wgslSha256":"3b34af33727e600e4ad2a07b0a97241937ffdc894c380d409d5eb13b52ce7dd8","combinedSha256":"cedf9625a724b5bf2b2149de87f874e6900463dd61bf22cc0339fffe8c2d1417"},"temporal_reprojection_aa":{"variantId":"temporal_reprojection_aa","kind":"temporal_reprojection_aa","enabled":true,"textureBindingCount":4,"glslSha256":"b0fe9d1f41e8a7c91bb97ed5346b6fcc14c9540f74366c5439c8e36eefed38b8","wgslSha256":"039c07cd325bb4c209e726a840e6d48b33c35750a50b385eee4aa6c9d122277d","combinedSha256":"74f8e82f6fafc8de9e46d6453328187e1c54b5e13ed8c538ebc56ba39f90997d"},"screen_space_reflections":{"variantId":"screen_space_reflections","kind":"screen_space_reflections","enabled":true,"textureBindingCount":4,"glslSha256":"96be9e0c8632fab856b26a38788353904496b34a20cb2c1a16146d2b8e2a1e88","wgslSha256":"12de4614d5a6f2ea2383871b40815ae08ecfc12f6a41e2e43c9382ce0859ef64","combinedSha256":"00e42b07ea810ccef574a707c8cd47ecab1e75f6ff82f4226ecc45bebb321852"},"depth_of_field_coc":{"variantId":"depth_of_field_coc","kind":"depth_of_field_coc","enabled":true,"textureBindingCount":1,"glslSha256":"017920ca90f0a975a7a07a8e36ee4c1843f94c140aeae63e7ebf396d1a83d975","wgslSha256":"babbcc1cc0d707aad88e0af9b1b9c9bce688f273fd58206009b0aa6b5f8a2a3e","combinedSha256":"cbf828fcad4deb0ed08e99c3127b888177d1ea1022268fa5dd2b6d1fd093c9ec"},"depth_of_field_bokeh":{"variantId":"depth_of_field_bokeh","kind":"depth_of_field_bokeh","enabled":true,"textureBindingCount":2,"glslSha256":"527d9a4b91712ff9ef77ff43fe3c8f60acf39066dd65a7d0c44a2a90d8f49dd5","wgslSha256":"099b873e54f43c60b34a87c4d05a4c473c8eb2d5c29a75e01c91b9035a540958","combinedSha256":"41771f14c6a0b23a843ee313873e1374604900dd47bb40b21aed2273a7598a38"},"stable_id_outline":{"variantId":"stable_id_outline","kind":"stable_id_outline","enabled":true,"textureBindingCount":3,"glslSha256":"1261d05d853f8c5262190e29e13118e5b4cacb1c52a0b7b202f4098314acc9a0","wgslSha256":"0d4f1deefddc8f7a8be274abcd21a341c7e9b74a1e32d0de0ac26e4d7ca8231c","combinedSha256":"6ea2ba01757ac6be051b3f98f8498ba0f84ee290ca6261cde658d62deeb79f88"},"color_grading_lut3d":{"variantId":"color_grading_lut3d","kind":"color_grading_lut3d","enabled":true,"textureBindingCount":2,"glslSha256":"44613235757566b61f6e511b5df39f8e71ba39d2c0a68fba4b856c68a61ed0b2","wgslSha256":"0c849416e2be0af013b9d51bd33ad01797519d5c252384833c5b4832fa7e3da3","combinedSha256":"eb75915d2c3e3058f45efabfdf328e2c761d300712df3cb6c8b2441b9f23f8cc"},"output_tonemap":{"variantId":"output_tonemap","kind":"output_tonemap","enabled":true,"textureBindingCount":1,"glslSha256":"02f13482d8e71a4a9d0a7aead701ba8765203693293189cf1b7ffce1f6617fd2","wgslSha256":"95b12f298ee1750eab58fc3f463f17c3b1875731e2866a3d44cdde33121dd302","combinedSha256":"f7ed3a3a9d62ae5d686b34ff441dec774eb385eb0d36fe4210a7772e1118ae6e"},"fxaa_311_quality":{"variantId":"fxaa_311_quality","kind":"fxaa_311_quality","enabled":true,"textureBindingCount":1,"glslSha256":"6d02b6000a78eda9c7e1d870e8528b183362cc438ef6db79c27765486e11da2e","wgslSha256":"e48437731a24853503514feac4dab9495717d7ea7bf6bd14cc96ee7de8178994","combinedSha256":"eba23188b849e3d667cca8a670463397b0d0982ed7dc081446940b1a6e5e7b09"}}},"postfxToneMapVariants":{"fc0":{"formatCode":0,"toneMapOperator":"AgX","outputEncoding":"hardware_srgb_target","glslSha256":"02f13482d8e71a4a9d0a7aead701ba8765203693293189cf1b7ffce1f6617fd2","wgslSha256":"95b12f298ee1750eab58fc3f463f17c3b1875731e2866a3d44cdde33121dd302","combinedSha256":"f7ed3a3a9d62ae5d686b34ff441dec774eb385eb0d36fe4210a7772e1118ae6e"},"fc1":{"formatCode":1,"toneMapOperator":"AgX","outputEncoding":"hardware_srgb_target","glslSha256":"02f13482d8e71a4a9d0a7aead701ba8765203693293189cf1b7ffce1f6617fd2","wgslSha256":"95b12f298ee1750eab58fc3f463f17c3b1875731e2866a3d44cdde33121dd302","combinedSha256":"f7ed3a3a9d62ae5d686b34ff441dec774eb385eb0d36fe4210a7772e1118ae6e"},"fc2":{"formatCode":2,"toneMapOperator":"AgX","outputEncoding":"explicit_shader_srgb","glslSha256":"3a8b8038b2344afdd85258b4634be8d4d9b229105b937bd2b322df0507119190","wgslSha256":"ea1c02e617cdf3f8f4a887c6ca15d1b6a746a90aaa899557a7d98ca7a490728e","combinedSha256":"e830a51620306bf241b318f29baeae5a11bc13b8f00bb37f4d651e90677123e7"},"fc3":{"formatCode":3,"toneMapOperator":"ACESFilmic","outputEncoding":"hardware_srgb_target","glslSha256":"5ab330ccd8653a8aa7c2800bdabcbd647d22fd032889abc46dfe36ad005b849d","wgslSha256":"684021a8a170cb9cd7cbf48321c9bef1cc10f01088b02ee13f9095a6d150a1d9","combinedSha256":"7e2025fe668d19156b5915b2154e999ada0de52e6ae0347e5fbf3d3d17cb800d"},"fc4":{"formatCode":4,"toneMapOperator":"Neutral","outputEncoding":"hardware_srgb_target","glslSha256":"b1c36140cc8a809083effdd5719539d3dbfd9525a2fef0a4457421dd42379d00","wgslSha256":"21c39dcdde9e99381de726026166d927ffd5bc0c33e6c637a1be8839d27f9fff","combinedSha256":"f2f400169e1d14c30db85c024452442fc05a2187dd17f82a2bb147c022c27153"},"fc5":{"formatCode":5,"toneMapOperator":"ACESFilmic","outputEncoding":"hardware_srgb_target","glslSha256":"5ab330ccd8653a8aa7c2800bdabcbd647d22fd032889abc46dfe36ad005b849d","wgslSha256":"684021a8a170cb9cd7cbf48321c9bef1cc10f01088b02ee13f9095a6d150a1d9","combinedSha256":"7e2025fe668d19156b5915b2154e999ada0de52e6ae0347e5fbf3d3d17cb800d"},"fc6":{"formatCode":6,"toneMapOperator":"Neutral","outputEncoding":"hardware_srgb_target","glslSha256":"b1c36140cc8a809083effdd5719539d3dbfd9525a2fef0a4457421dd42379d00","wgslSha256":"21c39dcdde9e99381de726026166d927ffd5bc0c33e6c637a1be8839d27f9fff","combinedSha256":"f2f400169e1d14c30db85c024452442fc05a2187dd17f82a2bb147c022c27153"},"fc7":{"formatCode":7,"toneMapOperator":"Reinhard","outputEncoding":"hardware_srgb_target","glslSha256":"f089b45a45eba1cbba0613e0a13c315b96be4af60b6aa60a943034d7e9d2d4dd","wgslSha256":"274eaab6ec52ebc0fc0fbd8643802960730a1aad940dc6bfe671d12f4e7ca653","combinedSha256":"7661a38e38860a908c9600d146ac267e4ac6dba03fa04bccd3e75c36b22875ca"},"fc8":{"formatCode":8,"toneMapOperator":"Cineon","outputEncoding":"hardware_srgb_target","glslSha256":"2f4dfac26f90713aa35d9b406f91958b3022066d4cf05c6c54bd4752685dcae9","wgslSha256":"26bcda9bd53a2fa95ebfc1250824813a1c257064cbc8aaf0915f5ba6915cc120","combinedSha256":"fc2115ac04d4392d687d06666d4c1cdd0236fdf3f178db46f048c9bfd660fae7"},"fc9":{"formatCode":9,"toneMapOperator":"Linear","outputEncoding":"hardware_srgb_target","glslSha256":"db16ee0684cb7d7da01634f3238e467e398eb9b609f48b49956ad58af26c8891","wgslSha256":"c163f071dc0d86e8f10e10d02633d043d60717aaee6b614e5060ebff51ebbf94","combinedSha256":"b698ebb8e6a06fb35b44e58b0d5496196306d4ea27cde3f28e53d7b53da617d9"}},"aliases":{"v0:p0":"v6/color_pbr/unlit/alpha=0","v0:p0:f0":"v6/color_pbr/unlit/alpha=0","v0:p1":"v6/shadow_depth/unlit/alpha=0","v0:p1:f0":"v6/shadow_depth/unlit/alpha=0","v0:p2":"v6/depth_normal_prepass/unlit/alpha=0","v0:p2:f0":"v6/depth_normal_prepass/unlit/alpha=0","v0:p3":"v6/planar_reflection/unlit/alpha=0+clip","v0:p3:f0":"v6/planar_reflection/unlit/alpha=0+clip","v0:p4":"v6/velocity/unlit/alpha=0","v0:p4:f0":"v6/velocity/unlit/alpha=0","v1:p0":"v6/color_pbr/core_mr_ibl_shadow/alpha=0","v1:p0:f0":"v6/color_pbr/core_mr_ibl_shadow/alpha=0","v1:p1":"v6/shadow_depth/core_mr_ibl_shadow/alpha=0","v1:p1:f0":"v6/shadow_depth/core_mr_ibl_shadow/alpha=0","v1:p2":"v6/depth_normal_prepass/core_mr_ibl_shadow/alpha=0","v1:p2:f0":"v6/depth_normal_prepass/core_mr_ibl_shadow/alpha=0","v1:p3":"v6/planar_reflection/core_mr_ibl_shadow/alpha=0+clip","v1:p3:f0":"v6/planar_reflection/core_mr_ibl_shadow/alpha=0+clip","v1:p4":"v6/velocity/core_mr_ibl_shadow/alpha=0","v1:p4:f0":"v6/velocity/core_mr_ibl_shadow/alpha=0","v2:p0":"v6/color_pbr/core_mr_ibl_shadow_ssao/alpha=0","v2:p0:f0":"v6/color_pbr/core_mr_ibl_shadow_ssao/alpha=0","v2:p1":"v6/shadow_depth/core_mr_ibl_shadow_ssao/alpha=0","v2:p1:f0":"v6/shadow_depth/core_mr_ibl_shadow_ssao/alpha=0","v2:p2":"v6/depth_normal_prepass/core_mr_ibl_shadow_ssao/alpha=0","v2:p2:f0":"v6/depth_normal_prepass/core_mr_ibl_shadow_ssao/alpha=0","v2:p3":"v6/planar_reflection/core_mr_ibl_shadow_ssao/alpha=0+clip","v2:p3:f0":"v6/planar_reflection/core_mr_ibl_shadow_ssao/alpha=0+clip","v2:p4":"v6/velocity/core_mr_ibl_shadow_ssao/alpha=0","v2:p4:f0":"v6/velocity/core_mr_ibl_shadow_ssao/alpha=0","v3:p0":"v6/color_pbr/clearcoat_sheen_ibl_shadow/alpha=0","v3:p0:f0":"v6/color_pbr/clearcoat_sheen_ibl_shadow/alpha=0","v3:p1":"v6/shadow_depth/clearcoat_sheen_ibl_shadow/alpha=0","v3:p1:f0":"v6/shadow_depth/clearcoat_sheen_ibl_shadow/alpha=0","v3:p2":"v6/depth_normal_prepass/clearcoat_sheen_ibl_shadow/alpha=0","v3:p2:f0":"v6/depth_normal_prepass/clearcoat_sheen_ibl_shadow/alpha=0","v3:p3":"v6/planar_reflection/clearcoat_sheen_ibl_shadow/alpha=0+clip","v3:p3:f0":"v6/planar_reflection/clearcoat_sheen_ibl_shadow/alpha=0+clip","v3:p4":"v6/velocity/clearcoat_sheen_ibl_shadow/alpha=0","v3:p4:f0":"v6/velocity/clearcoat_sheen_ibl_shadow/alpha=0","v4:p0":"v6/color_pbr/clearcoat_sheen_ibl_shadow_ssao/alpha=0","v4:p0:f0":"v6/color_pbr/clearcoat_sheen_ibl_shadow_ssao/alpha=0","v4:p1":"v6/shadow_depth/clearcoat_sheen_ibl_shadow_ssao/alpha=0","v4:p1:f0":"v6/shadow_depth/clearcoat_sheen_ibl_shadow_ssao/alpha=0","v4:p2":"v6/depth_normal_prepass/clearcoat_sheen_ibl_shadow_ssao/alpha=0","v4:p2:f0":"v6/depth_normal_prepass/clearcoat_sheen_ibl_shadow_ssao/alpha=0","v4:p3":"v6/planar_reflection/clearcoat_sheen_ibl_shadow_ssao/alpha=0+clip","v4:p3:f0":"v6/planar_reflection/clearcoat_sheen_ibl_shadow_ssao/alpha=0+clip","v4:p4":"v6/velocity/clearcoat_sheen_ibl_shadow_ssao/alpha=0","v4:p4:f0":"v6/velocity/clearcoat_sheen_ibl_shadow_ssao/alpha=0","v5:p0":"v6/color_pbr/mixed_clearcoat_sheen_transmission_ibl_shadow/alpha=0","v5:p0:f0":"v6/color_pbr/mixed_clearcoat_sheen_transmission_ibl_shadow/alpha=0","v5:p1":"v6/shadow_depth/mixed_clearcoat_sheen_transmission_ibl_shadow/alpha=0","v5:p1:f0":"v6/shadow_depth/mixed_clearcoat_sheen_transmission_ibl_shadow/alpha=0","v5:p2":"v6/depth_normal_prepass/mixed_clearcoat_sheen_transmission_ibl_shadow/alpha=0","v5:p2:f0":"v6/depth_normal_prepass/mixed_clearcoat_sheen_transmission_ibl_shadow/alpha=0","v5:p3":"v6/planar_reflection/mixed_clearcoat_sheen_transmission_ibl_shadow/alpha=0+clip","v5:p3:f0":"v6/planar_reflection/mixed_clearcoat_sheen_transmission_ibl_shadow/alpha=0+clip","v5:p4":"v6/velocity/mixed_clearcoat_sheen_transmission_ibl_shadow/alpha=0","v5:p4:f0":"v6/velocity/mixed_clearcoat_sheen_transmission_ibl_shadow/alpha=0","v6:p0":"v6/color_pbr/extended_mixed_specular_transmission_ibl_shadow/alpha=0","v6:p0:f0":"v6/color_pbr/extended_mixed_specular_transmission_ibl_shadow/alpha=0","v6:p1":"v6/shadow_depth/extended_mixed_specular_transmission_ibl_shadow/alpha=0","v6:p1:f0":"v6/shadow_depth/extended_mixed_specular_transmission_ibl_shadow/alpha=0","v6:p2":"v6/depth_normal_prepass/extended_mixed_specular_transmission_ibl_shadow/alpha=0","v6:p2:f0":"v6/depth_normal_prepass/extended_mixed_specular_transmission_ibl_shadow/alpha=0","v6:p3":"v6/planar_reflection/extended_mixed_specular_transmission_ibl_shadow/alpha=0+clip","v6:p3:f0":"v6/planar_reflection/extended_mixed_specular_transmission_ibl_shadow/alpha=0+clip","v6:p4":"v6/velocity/extended_mixed_specular_transmission_ibl_shadow/alpha=0","v6:p4:f0":"v6/velocity/extended_mixed_specular_transmission_ibl_shadow/alpha=0","v7:p0":"v6/color_pbr/extended_opaque_clearcoat_sheen_specular_ibl_shadow_ssao/alpha=0","v7:p0:f0":"v6/color_pbr/extended_opaque_clearcoat_sheen_specular_ibl_shadow_ssao/alpha=0","v7:p1":"v6/shadow_depth/extended_opaque_clearcoat_sheen_specular_ibl_shadow_ssao/alpha=0","v7:p1:f0":"v6/shadow_depth/extended_opaque_clearcoat_sheen_specular_ibl_shadow_ssao/alpha=0","v7:p2":"v6/depth_normal_prepass/extended_opaque_clearcoat_sheen_specular_ibl_shadow_ssao/alpha=0","v7:p2:f0":"v6/depth_normal_prepass/extended_opaque_clearcoat_sheen_specular_ibl_shadow_ssao/alpha=0","v7:p3":"v6/planar_reflection/extended_opaque_clearcoat_sheen_specular_ibl_shadow_ssao/alpha=0+clip","v7:p3:f0":"v6/planar_reflection/extended_opaque_clearcoat_sheen_specular_ibl_shadow_ssao/alpha=0+clip","v7:p4":"v6/velocity/extended_opaque_clearcoat_sheen_specular_ibl_shadow_ssao/alpha=0","v7:p4:f0":"v6/velocity/extended_opaque_clearcoat_sheen_specular_ibl_shadow_ssao/alpha=0","v8:p0":"v6/color_pbr/ssao_and_post_passes/alpha=0","v8:p0:f0":"v6/color_pbr/ssao_and_post_passes/alpha=0","v8:p1":"v6/shadow_depth/ssao_and_post_passes/alpha=0","v8:p1:f0":"v6/shadow_depth/ssao_and_post_passes/alpha=0","v8:p2":"v6/depth_normal_prepass/ssao_and_post_passes/alpha=0","v8:p2:f0":"v6/depth_normal_prepass/ssao_and_post_passes/alpha=0","v8:p3":"v6/planar_reflection/ssao_and_post_passes/alpha=0+clip","v8:p3:f0":"v6/planar_reflection/ssao_and_post_passes/alpha=0+clip","v8:p4":"v6/velocity/ssao_and_post_passes/alpha=0","v8:p4:f0":"v6/velocity/ssao_and_post_passes/alpha=0","v1:p0:f8":"v6/color_pbr/core_mr_ibl_shadow/alpha=0+skin256","v1:p1:f8":"v6/shadow_depth/core_mr_ibl_shadow/alpha=0+skin256","v1:p2:f8":"v6/depth_normal_prepass/core_mr_ibl_shadow/alpha=0+skin256","v1:p3:f8":"v6/planar_reflection/core_mr_ibl_shadow/alpha=0+skin256+clip","v1:p4:f8":"v6/velocity/core_mr_ibl_shadow/alpha=0+skin256","v1:p0:f24":"v6/color_pbr/core_mr_ibl_shadow/alpha=0+skin256+morph32","v1:p1:f24":"v6/shadow_depth/core_mr_ibl_shadow/alpha=0+skin256+morph32","v1:p2:f24":"v6/depth_normal_prepass/core_mr_ibl_shadow/alpha=0+skin256+morph32","v1:p3:f24":"v6/planar_reflection/core_mr_ibl_shadow/alpha=0+skin256+morph32+clip","v1:p4:f24":"v6/velocity/core_mr_ibl_shadow/alpha=0+skin256+morph32","v1:p0:f56":"v6/color_pbr/core_mr_ibl_shadow/alpha=0+skin256+morph32+inst","v1:p1:f56":"v6/shadow_depth/core_mr_ibl_shadow/alpha=0+skin256+morph32+inst","v1:p2:f56":"v6/depth_normal_prepass/core_mr_ibl_shadow/alpha=0+skin256+morph32+inst","v1:p3:f56":"v6/planar_reflection/core_mr_ibl_shadow/alpha=0+skin256+morph32+inst+clip","v1:p4:f56":"v6/velocity/core_mr_ibl_shadow/alpha=0+skin256+morph32+inst","moonbit:pbr_unlit":"v6/color_pbr/unlit/alpha=0","moonbit:pbr_core":"v6/color_pbr/core_mr_ibl_shadow/alpha=0","moonbit:pbr_ssao":"v6/color_pbr/core_mr_ibl_shadow_ssao/alpha=0","moonbit:pbr_clearcoat":"v6/color_pbr/clearcoat_sheen_ibl_shadow/alpha=0","moonbit:pbr_clearcoat_ssao":"v6/color_pbr/clearcoat_sheen_ibl_shadow_ssao/alpha=0","moonbit:pbr_transmission":"v6/color_pbr/mixed_clearcoat_sheen_transmission_ibl_shadow/alpha=0","moonbit:pbr_extended_transmission":"v6/color_pbr/extended_mixed_specular_transmission_ibl_shadow/alpha=0","moonbit:pbr_extended_ssao":"v6/color_pbr/extended_opaque_clearcoat_sheen_specular_ibl_shadow_ssao/alpha=0","moonbit:shadow_depth":"v6/shadow_depth/core_mr_ibl_shadow/alpha=0","moonbit:depth_normal_prepass":"v6/depth_normal_prepass/core_mr_ibl_shadow/alpha=0","moonbit:planar_reflection":"v6/planar_reflection/core_mr_ibl_shadow/alpha=0+clip","moonbit:velocity":"v6/velocity/core_mr_ibl_shadow/alpha=0"}});
// END GENERATED PINNED_SHADER_DIGESTS

/**
 * 20. Return the build-time pinned shader digest manifest (60 production
 * entries + 16 HDR PostFX + 12 LDR PostFX + ABI/bridge SHA-256). Offline and
 * `file://` safe with zero runtime network or filesystem fetches.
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
 * Refuses unknown keys, unsupported backends, and any 1-byte source mutation
 * with `{ ok: false, valid: false, gpuCallsPermitted: 0 }`.
 * @param {{
 *   key: string,
 *   backend: string,
 *   source: string,
 *   stage?: "vertex" | "fragment" | "combined",
 *   profile?: "hdr" | "ldr",
 *   formatCode?: number,
 *   manifest?: object
 * }} opts
 */
export function verifyAgainstPinnedManifest(opts) {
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
  const manifest = opts.manifest ?? PINNED_SHADER_DIGESTS;
  const resolved = resolvePinnedEntry(
    manifest,
    opts.key,
    opts.profile,
    opts.formatCode,
  );
  if (!resolved) {
    return {
      ok: false,
      valid: false,
      code: "PINNED_SHADER_KEY_UNKNOWN",
      key: opts.key,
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
      key: opts.key,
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
      key: opts.key,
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
      key: opts.key,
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
    key: opts.key,
    canonicalKey: resolved.canonicalKey,
    backend: opts.backend,
    expectedSha256,
    actualSha256,
    abiDigest: manifest.abiDigest,
    bridgeSha256: manifest.bridgeSha256,
  };
}
