// Jenevelle v6 Shader Source Digest Gate, Typed Shader Node DAG IR,
// Dual WGSL / GLSL ES 3.00 Portable Lowering, CPU Reference Oracle,
// Structural Pipeline Variant Cache, and Non-Blocking Parallel Shader Compiler.
// Covers SWB6-037, SWB6-038, SWB6-039, SWB6-040, SWB6-041, SWB6-042, SWB6-043.
// Strict-CSP & offline file:// compatible (pure ESM, zero eval, zero fetch).

import { mat4Multiply, sha256HexSync } from "./math.mjs";

export const SHADER_TYPES = Object.freeze([
  "float",
  "int",
  "uint",
  "bool",
  "vec2",
  "vec3",
  "vec4",
  "mat4",
  "texture2d",
]);

export const SHADER_STAGES = Object.freeze(["vertex", "fragment", "compute"]);

export const SHADER_SLOT_HOOKS = Object.freeze({
  position: Object.freeze({
    slot: "position",
    stage: "vertex",
    type: "vec3",
    allowSrgbEncode: false,
  }),
  baseColor: Object.freeze({
    slot: "baseColor",
    stage: "fragment",
    type: "vec4",
    allowSrgbEncode: false,
  }),
  roughness: Object.freeze({
    slot: "roughness",
    stage: "fragment",
    type: "float",
    allowSrgbEncode: false,
  }),
  normal: Object.freeze({
    slot: "normal",
    stage: "fragment",
    type: "vec3",
    allowSrgbEncode: false,
  }),
  passOutput: Object.freeze({
    slot: "passOutput",
    stage: "fragment",
    type: "vec4",
    allowSrgbEncode: true,
  }),
});

export const DEFAULT_NODE_GRAPH_LIMITS = Object.freeze({
  maxFragmentTextureUnits: 16,
  maxVertexTextureUnits: 8,
  maxComputeTextureUnits: 16,
  maxLoopIterations: 64,
});

const TYPE_SET = new Set(SHADER_TYPES);
const STAGE_SET = new Set(SHADER_STAGES);

function isNumericScalar(ty) {
  return ty === "float" || ty === "int" || ty === "uint";
}

function isFloatOrVec(ty) {
  return ty === "float" || ty === "vec2" || ty === "vec3" || ty === "vec4";
}

function isVectorType(ty) {
  return ty === "vec2" || ty === "vec3" || ty === "vec4";
}

function vectorWidth(ty) {
  if (ty === "float") return 1;
  if (ty === "vec2") return 2;
  if (ty === "vec3") return 3;
  if (ty === "vec4") return 4;
  return 0;
}

function vectorTypeForWidth(w) {
  if (w === 1) return "float";
  if (w === 2) return "vec2";
  if (w === 3) return "vec3";
  if (w === 4) return "vec4";
  return null;
}

function isValidSha256Hex(hex) {
  return typeof hex === "string" && /^[0-9a-fA-F]{64}$/.test(hex);
}

function canonicalStringify(value) {
  if (value === null || typeof value !== "object") {
    return JSON.stringify(value);
  }
  if (Array.isArray(value)) {
    return "[" + value.map((v) => canonicalStringify(v)).join(",") + "]";
  }
  if (ArrayBuffer.isView(value)) {
    return "[" + Array.from(value).map((v) => canonicalStringify(v)).join(",") + "]";
  }
  const keys = Object.keys(value).sort();
  return (
    "{" +
    keys
      .filter((k) => value[k] !== undefined)
      .map((k) => JSON.stringify(k) + ":" + canonicalStringify(value[k]))
      .join(",") +
    "}"
  );
}

function deepStructEqual(a, b) {
  if (Object.is(a, b)) return true;
  if (a === null || b === null || typeof a !== "object" || typeof b !== "object") {
    return false;
  }
  if (ArrayBuffer.isView(a) && ArrayBuffer.isView(b)) {
    if (a.constructor !== b.constructor || a.length !== b.length) return false;
    for (let i = 0; i < a.length; i += 1) {
      if (!Object.is(a[i], b[i])) return false;
    }
    return true;
  }
  const aIsArr = Array.isArray(a);
  const bIsArr = Array.isArray(b);
  if (aIsArr !== bIsArr) return false;
  if (aIsArr) {
    if (a.length !== b.length) return false;
    for (let i = 0; i < a.length; i += 1) {
      if (!deepStructEqual(a[i], b[i])) return false;
    }
    return true;
  }
  const aKeys = Object.keys(a).filter((k) => a[k] !== undefined);
  const bKeys = Object.keys(b).filter((k) => b[k] !== undefined);
  if (aKeys.length !== bKeys.length) return false;
  for (let i = 0; i < aKeys.length; i += 1) {
    const k = aKeys[i];
    if (!Object.prototype.hasOwnProperty.call(b, k)) return false;
    if (!deepStructEqual(a[k], b[k])) return false;
  }
  return true;
}

// -----------------------------------------------------------------------------
// 1. SHA-256 Digest Gate & Stub Rejection (SWB6-037)
// -----------------------------------------------------------------------------

export function detectScaffoldStub(source, options = {}) {
  const src = typeof source === "string" ? source : "";
  const role = typeof options.role === "string" ? options.role.toLowerCase() : "auto";
  const stubs = [];

  if (src.trim().length === 0) {
    stubs.push({
      code: "EMPTY_SHADER_SOURCE",
      reason: "Shader source is empty",
      pattern: "empty",
    });
    return { ok: false, isStub: true, stubs };
  }

  // 1) Explicit scaffold / stub markers.
  const diffuseMarkerRe =
    /\b(JENEVELLE_DIFFUSE_SCAFFOLD|SINGLE_LIGHT_DIFFUSE_STUB|DIFFUSE_ONLY_SCAFFOLD|SCAFFOLD_SINGLE_LIGHT)\b|single[-_\s]+light[-_\s]+only[-_\s]+diffuse/i;
  if (diffuseMarkerRe.test(src)) {
    stubs.push({
      code: "SINGLE_LIGHT_DIFFUSE_SCAFFOLD",
      reason: "Shader explicitly carries a single-light diffuse scaffold marker",
      pattern: "diffuse_scaffold_marker",
    });
  }

  const aoMarkerRe =
    /\b(JENEVELLE_CONST_AO_STUB|CONSTANT_OCCLUSION_STUB|GTAO_STUB|AO_CONST_ONE_STUB)\b|constant[-_\s]+1(?:\.0)?[-_\s]+occlusion/i;
  if (aoMarkerRe.test(src)) {
    stubs.push({
      code: "CONSTANT_OCCLUSION_STUB",
      reason: "Shader explicitly carries a constant-1.0 occlusion stub marker",
      pattern: "const_ao_marker",
    });
  }

  // 2) Structural single-light-only diffuse scaffold detection for PBR fragment shaders.
  const looksLikePbr =
    role === "pbr" ||
    role === "pbr_fragment" ||
    (role === "auto" &&
      (/\b(fs_main|void\s+main)\b/.test(src) &&
        /\b(baseColor|albedo|base_color|uBaseColor)\b/i.test(src) &&
        /\bdot\s*\(/.test(src)));

  if (looksLikePbr && !stubs.some((s) => s.code === "SINGLE_LIGHT_DIFFUSE_SCAFFOLD")) {
    const hasGgXOrSpec =
      /\b(d_ggx|distribution_?ggx|ggx|v_smith|vis_?smith|fresnel|f_schlick|cook_?torrance|specular_?brdf|eval_?pbr|eval_?brdf|brdf_?specular)\b/i.test(
        src,
      );
    const hasRoughMetal = /\b(roughness|metallic|metalness|alpha_roughness)\b/i.test(src);
    const hasMultiLight =
      /\b(light_?count|uLightCount|num_?lights|LIGHT_MAX_COUNT|lights\s*\[|uLights\s*\[)\b/i.test(
        src,
      ) && /\bfor\s*\(/.test(src);
    const hasHardcodedSingleLight =
      /\b(normalize\s*\(\s*vec3(?:<f32>)?\s*\([^)]+\)\s*\)|uLightDir|light_dir\s*=\s*normalize)\b/.test(
        src,
      );

    if (!hasGgXOrSpec && (!hasRoughMetal || (!hasMultiLight && hasHardcodedSingleLight))) {
      stubs.push({
        code: "SINGLE_LIGHT_DIFFUSE_SCAFFOLD",
        reason:
          "PBR fragment shader lacks GGX/Cook-Torrance specular BRDF or multi-light evaluation and matches a single-light diffuse scaffold",
        pattern: "structural_single_light_diffuse",
      });
    }
  }

  // 3) Structural constant-1.0 occlusion stub detection.
  const looksLikeAoPass =
    role === "gtao" ||
    role === "ao" ||
    role === "occlusion" ||
    (role === "auto" && /\b(gtao|ambient_?occlusion|compute_?ao|eval_?ao|ao_main)\b/i.test(src));

  const hasConstOneAoAssign =
    /\b(?:const|let|var|float)\s+(?:ao|occlusion|gtao|ambient_occlusion)\s*(?::\s*f32)?\s*=\s*1(?:\.0+)?f?\s*;/.test(
      src,
    );
  const hasTextureOrHorizonWork =
    /\b(textureSample|textureSampleLevel|textureLoad|texture\s*\(|texelFetch|horizon|slice_?dir|gtao_?integrate|integrate_?arc|depth_?sample)\b/i.test(
      src,
    );
  const hasConstWhiteReturn =
    /return\s+vec4(?:<f32>)?\s*\(\s*1(?:\.0+)?f?\s*(?:,\s*1(?:\.0+)?f?\s*,\s*1(?:\.0+)?f?\s*,\s*1(?:\.0+)?f?\s*)?\)\s*;|fragColor\s*=\s*vec4\s*\(\s*1(?:\.0+)?\s*(?:,\s*1(?:\.0+)?\s*,\s*1(?:\.0+)?\s*,\s*1(?:\.0+)?\s*)?\)\s*;/.test(
      src,
    );

  if (
    !stubs.some((s) => s.code === "CONSTANT_OCCLUSION_STUB") &&
    ((hasConstOneAoAssign && !hasTextureOrHorizonWork) ||
      (looksLikeAoPass && !hasTextureOrHorizonWork && (hasConstWhiteReturn || hasConstOneAoAssign)))
  ) {
    stubs.push({
      code: "CONSTANT_OCCLUSION_STUB",
      reason:
        "Occlusion shader returns constant 1.0 without horizon integration or depth/occlusion sampling",
      pattern: "structural_constant_one_occlusion",
    });
  }

  return {
    ok: stubs.length === 0,
    isStub: stubs.length > 0,
    stubs,
  };
}

export function verifyShaderSourceDigest(source, expectedSha256, options = {}) {
  if (typeof source !== "string") {
    return {
      ok: false,
      code: "INVALID_SHADER_SOURCE",
      expectedSha256: expectedSha256 ?? null,
      actualSha256: null,
      reason: "Shader source must be a string",
    };
  }
  if (!isValidSha256Hex(expectedSha256)) {
    return {
      ok: false,
      code: "INVALID_EXPECTED_DIGEST",
      expectedSha256: expectedSha256 ?? null,
      actualSha256: sha256HexSync(source),
      reason: "Expected SHA-256 digest must be a 64-character hex string",
    };
  }
  const actualSha256 = sha256HexSync(source);
  if (actualSha256.toLowerCase() !== expectedSha256.toLowerCase()) {
    return {
      ok: false,
      code: "SHADER_DIGEST_MISMATCH",
      expectedSha256: expectedSha256.toLowerCase(),
      actualSha256,
      reason: "Shader source SHA-256 digest does not match expected generator digest",
    };
  }
  if (options.skipStubCheck !== true) {
    const stubCheck = detectScaffoldStub(source, options);
    if (stubCheck.isStub) {
      return {
        ok: false,
        code: stubCheck.stubs[0].code,
        expectedSha256: expectedSha256.toLowerCase(),
        actualSha256,
        stubs: stubCheck.stubs,
        reason: stubCheck.stubs[0].reason,
      };
    }
  }
  return {
    ok: true,
    code: "OK",
    expectedSha256: expectedSha256.toLowerCase(),
    actualSha256,
  };
}

export function evaluateSpecularAndCreviceMetrics({
  specularPeak = 0,
  referenceSpecularPeak = 0,
  specularTolerance = 0.08,
  openPlaneOcclusion = 1.0,
  creviceOcclusion = 1.0,
  minCreviceContrastRatio = 1.25,
} = {}) {
  const specularError = Math.abs(specularPeak - referenceSpecularPeak);
  const specularOk = specularError <= specularTolerance;
  const creviceContrastRatio =
    creviceOcclusion > 1e-6 ? openPlaneOcclusion / creviceOcclusion : Infinity;
  const creviceOk =
    creviceOcclusion < openPlaneOcclusion && creviceContrastRatio >= minCreviceContrastRatio;
  const failures = [];
  if (!specularOk) {
    failures.push({
      code: "SPECULAR_HIGHLIGHT_MISMATCH",
      specularPeak,
      referenceSpecularPeak,
      specularError,
      specularTolerance,
    });
  }
  if (!creviceOk) {
    failures.push({
      code: "CREVICE_OCCLUSION_CONTRAST_FAILED",
      openPlaneOcclusion,
      creviceOcclusion,
      creviceContrastRatio,
      minCreviceContrastRatio,
    });
  }
  return {
    ok: failures.length === 0,
    specularOk,
    specularError,
    creviceOk,
    creviceContrastRatio,
    failures,
  };
}

export class ShaderSourceGate {
  constructor(options = {}) {
    this.strictStubCheck = options.strictStubCheck !== false;
    this._registry = new Map();
    this._verified = new Map();
    if (options.registry && typeof options.registry === "object") {
      if (options.registry instanceof Map) {
        for (const [id, entry] of options.registry.entries()) {
          this.register(id, entry);
        }
      } else {
        for (const [id, entry] of Object.entries(options.registry)) {
          this.register(id, entry);
        }
      }
    }
  }

  register(programId, expectedDigestOrSpec) {
    if (typeof programId !== "string" || programId.length === 0) {
      throw new Error("programId must be a non-empty string");
    }
    if (typeof expectedDigestOrSpec === "string") {
      if (!isValidSha256Hex(expectedDigestOrSpec)) {
        throw new Error(`Invalid SHA-256 hex digest for program '${programId}'`);
      }
      this._registry.set(programId, {
        programId,
        sha256: expectedDigestOrSpec.toLowerCase(),
        role: "auto",
        stage: null,
      });
      return this;
    }
    if (!expectedDigestOrSpec || typeof expectedDigestOrSpec !== "object") {
      throw new Error(`Invalid registry entry for program '${programId}'`);
    }
    const sha = expectedDigestOrSpec.sha256 || expectedDigestOrSpec.expectedSha256;
    if (!isValidSha256Hex(sha)) {
      throw new Error(`Invalid SHA-256 hex digest for program '${programId}'`);
    }
    this._registry.set(programId, {
      programId,
      sha256: sha.toLowerCase(),
      role: expectedDigestOrSpec.role || "auto",
      stage: expectedDigestOrSpec.stage || null,
    });
    return this;
  }

  registerFromSource(programId, source, meta = {}) {
    if (typeof source !== "string") {
      throw new Error("source must be a string");
    }
    const sha256 = sha256HexSync(source);
    if (this.strictStubCheck && meta.skipStubCheck !== true) {
      const stubCheck = detectScaffoldStub(source, { role: meta.role || "auto" });
      if (stubCheck.isStub) {
        return {
          ok: false,
          code: stubCheck.stubs[0].code,
          programId,
          sha256,
          stubs: stubCheck.stubs,
        };
      }
    }
    this.register(programId, {
      sha256,
      role: meta.role || "auto",
      stage: meta.stage || null,
    });
    return { ok: true, programId, sha256 };
  }

  getExpectedDigest(programId) {
    const entry = this._registry.get(programId);
    return entry ? entry.sha256 : null;
  }

  detectScaffoldStub(source, options = {}) {
    return detectScaffoldStub(source, options);
  }

  verify(programId, source, options = {}) {
    const entry = this._registry.get(programId);
    const expectedSha256 = options.expectedSha256 || (entry ? entry.sha256 : null);
    if (!expectedSha256) {
      return {
        ok: false,
        code: "UNREGISTERED_SHADER_PROGRAM",
        programId,
        expectedSha256: null,
        actualSha256: typeof source === "string" ? sha256HexSync(source) : null,
        reason: `Program '${programId}' has no registered SHA-256 digest`,
      };
    }
    const role = options.role || (entry ? entry.role : "auto");
    const skipStubCheck =
      options.skipStubCheck !== undefined ? options.skipStubCheck : !this.strictStubCheck;
    const res = verifyShaderSourceDigest(source, expectedSha256, { role, skipStubCheck });
    if (!res.ok) {
      return { ...res, programId, role };
    }
    const record = {
      ok: true,
      code: "OK",
      programId,
      sha256: res.actualSha256,
      role,
    };
    this._verified.set(programId, record);
    return record;
  }

  verifySource(programId, source, options = {}) {
    return this.verify(programId, source, options);
  }

  getVerifiedDigests() {
    const out = {};
    for (const [id, rec] of this._verified.entries()) {
      out[id] = rec.sha256;
    }
    return out;
  }
}

// -----------------------------------------------------------------------------
// 2. Typed Shader Node Graph Builder & JSON Schema (SWB6-038 .. SWB6-041)
// -----------------------------------------------------------------------------

function formatFloatLiteral(n) {
  if (!Number.isFinite(n)) return "0.0";
  const s = Object.is(n, -0) ? "0" : String(n);
  return s.includes(".") || s.includes("e") || s.includes("E") ? s : s + ".0";
}

function wgslType(ty) {
  switch (ty) {
    case "float": return "f32";
    case "int": return "i32";
    case "uint": return "u32";
    case "bool": return "bool";
    case "vec2": return "vec2<f32>";
    case "vec3": return "vec3<f32>";
    case "vec4": return "vec4<f32>";
    case "mat4": return "mat4x4<f32>";
    case "texture2d": return "texture_2d<f32>";
    default: throw new Error(`Unsupported WGSL type: ${ty}`);
  }
}

function glslType(ty) {
  switch (ty) {
    case "float": return "float";
    case "int": return "int";
    case "uint": return "uint";
    case "bool": return "bool";
    case "vec2": return "vec2";
    case "vec3": return "vec3";
    case "vec4": return "vec4";
    case "mat4": return "mat4";
    case "texture2d": return "sampler2D";
    default: throw new Error(`Unsupported GLSL type: ${ty}`);
  }
}

function sanitizeIdent(name) {
  return String(name).replace(/[^a-zA-Z0-9_]/g, "_");
}

function normalizeGraphInput(graphOrJson) {
  if (graphOrJson instanceof ShaderNodeGraph) {
    return graphOrJson.toJSON();
  }
  if (!graphOrJson || typeof graphOrJson !== "object") {
    throw new Error("Shader node graph must be an object or ShaderNodeGraph instance");
  }
  return {
    schemaVersion: graphOrJson.schemaVersion || "jenevelle-shader-node-ir/1",
    name: graphOrJson.name || "unnamed_graph",
    baseFragmentTextureUnits: graphOrJson.baseFragmentTextureUnits ?? 0,
    baseVertexTextureUnits: graphOrJson.baseVertexTextureUnits ?? 0,
    functions: Array.isArray(graphOrJson.functions) ? graphOrJson.functions : [],
    nodes: Array.isArray(graphOrJson.nodes) ? graphOrJson.nodes : [],
    hooks: Array.isArray(graphOrJson.hooks) ? graphOrJson.hooks : [],
    outputs: Array.isArray(graphOrJson.outputs) ? graphOrJson.outputs : [],
  };
}

class NodeBuilderBase {
  constructor(defaultStage = "fragment") {
    this._nodes = [];
    this._nextId = 1;
    this._defaultStage = defaultStage;
  }

  _allocId(explicitId) {
    if (explicitId !== undefined && explicitId !== null) {
      if (typeof explicitId === "number" && explicitId >= this._nextId) {
        this._nextId = explicitId + 1;
      }
      return explicitId;
    }
    const id = this._nextId;
    this._nextId += 1;
    return id;
  }

  addNode(node) {
    const id = this._allocId(node.id);
    const full = {
      ...node,
      id,
      stage: node.stage || this._defaultStage,
    };
    this._nodes.push(full);
    return id;
  }

  constFloat(value, opts = {}) {
    return this.addNode({ op: "constFloat", type: "float", value: Number(value), ...opts });
  }

  constInt(value, opts = {}) {
    return this.addNode({ op: "constInt", type: "int", value: value | 0, ...opts });
  }

  constBool(value, opts = {}) {
    return this.addNode({ op: "constBool", type: "bool", value: Boolean(value), ...opts });
  }

  constVec2(x, y, opts = {}) {
    return this.addNode({ op: "constVec2", type: "vec2", value: [Number(x), Number(y)], ...opts });
  }

  constVec3(x, y, z, opts = {}) {
    return this.addNode({
      op: "constVec3",
      type: "vec3",
      value: [Number(x), Number(y), Number(z)],
      ...opts,
    });
  }

  constVec4(x, y, z, w, opts = {}) {
    return this.addNode({
      op: "constVec4",
      type: "vec4",
      value: [Number(x), Number(y), Number(z), Number(w)],
      ...opts,
    });
  }

  constMat4(elements16, opts = {}) {
    const arr = Array.from(elements16, Number);
    return this.addNode({ op: "constMat4", type: "mat4", value: arr, ...opts });
  }

  stageInput(name, type, stage = this._defaultStage, opts = {}) {
    return this.addNode({ op: "stageInput", name, type, stage, ...opts });
  }

  uniformInput(name, type, opts = {}) {
    return this.addNode({ op: "uniformInput", name, type, ...opts });
  }

  paramRef(name, type, opts = {}) {
    return this.addNode({ op: "paramRef", name, type, ...opts });
  }

  texture2d(name, unitIndex, opts = {}) {
    return this.addNode({
      op: "texture2d",
      type: "texture2d",
      name,
      unitIndex,
      ...opts,
    });
  }

  add(lhs, rhs, type, opts = {}) {
    return this.addNode({ op: "add", lhs, rhs, type: type || this._inferBinaryType(lhs, rhs), ...opts });
  }

  sub(lhs, rhs, type, opts = {}) {
    return this.addNode({ op: "sub", lhs, rhs, type: type || this._inferBinaryType(lhs, rhs), ...opts });
  }

  mul(lhs, rhs, type, opts = {}) {
    return this.addNode({ op: "mul", lhs, rhs, type: type || this._inferMulType(lhs, rhs), ...opts });
  }

  matMul(matNode, rhsNode, type, opts = {}) {
    return this.addNode({
      op: "matMul",
      lhs: matNode,
      rhs: rhsNode,
      type: type || this._inferMulType(matNode, rhsNode),
      ...opts,
    });
  }

  div(lhs, rhs, type, opts = {}) {
    return this.addNode({ op: "div", lhs, rhs, type: type || this._inferBinaryType(lhs, rhs), ...opts });
  }

  neg(src, type, opts = {}) {
    return this.addNode({ op: "neg", src, type: type || this._typeOf(src), ...opts });
  }

  abs(src, type, opts = {}) {
    return this.addNode({ op: "abs", src, type: type || this._typeOf(src), ...opts });
  }

  sin(src, type, opts = {}) {
    return this.addNode({ op: "sin", src, type: type || this._typeOf(src), ...opts });
  }

  cos(src, type, opts = {}) {
    return this.addNode({ op: "cos", src, type: type || this._typeOf(src), ...opts });
  }

  sqrt(src, type, opts = {}) {
    return this.addNode({ op: "sqrt", src, type: type || this._typeOf(src), ...opts });
  }

  normalize(src, type, opts = {}) {
    return this.addNode({ op: "normalize", src, type: type || this._typeOf(src), ...opts });
  }

  length(src, opts = {}) {
    return this.addNode({ op: "length", src, type: "float", ...opts });
  }

  dot(lhs, rhs, opts = {}) {
    return this.addNode({ op: "dot", lhs, rhs, type: "float", ...opts });
  }

  cross(lhs, rhs, opts = {}) {
    return this.addNode({ op: "cross", lhs, rhs, type: "vec3", ...opts });
  }

  min(lhs, rhs, type, opts = {}) {
    return this.addNode({ op: "min", lhs, rhs, type: type || this._inferBinaryType(lhs, rhs), ...opts });
  }

  max(lhs, rhs, type, opts = {}) {
    return this.addNode({ op: "max", lhs, rhs, type: type || this._inferBinaryType(lhs, rhs), ...opts });
  }

  pow(base, exp, type, opts = {}) {
    return this.addNode({ op: "pow", lhs: base, rhs: exp, type: type || this._typeOf(base), ...opts });
  }

  clamp(val, lo, hi, type, opts = {}) {
    return this.addNode({ op: "clamp", val, lo, hi, type: type || this._typeOf(val), ...opts });
  }

  mix(a, b, t, type, opts = {}) {
    return this.addNode({ op: "mix", a, b, t, type: type || this._typeOf(a), ...opts });
  }

  _extractVecArgs(rawArgs) {
    const args = Array.from(rawArgs);
    let opts = {};
    if (
      args.length > 0 &&
      args[args.length - 1] !== null &&
      typeof args[args.length - 1] === "object" &&
      !Array.isArray(args[args.length - 1])
    ) {
      opts = args.pop();
    }
    return { args: args.filter((a) => a !== undefined), opts };
  }

  vec2(...rawArgs) {
    const { args, opts } = this._extractVecArgs(rawArgs);
    return this.addNode({ op: "vec2", args, type: "vec2", ...opts });
  }

  vec3(...rawArgs) {
    const { args, opts } = this._extractVecArgs(rawArgs);
    return this.addNode({ op: "vec3", args, type: "vec3", ...opts });
  }

  vec4(...rawArgs) {
    const { args, opts } = this._extractVecArgs(rawArgs);
    return this.addNode({ op: "vec4", args, type: "vec4", ...opts });
  }

  swizzle(src, components, opts = {}) {
    const inferred = vectorTypeForWidth(String(components || "").length) || "float";
    return this.addNode({ op: "swizzle", src, components: String(components), type: inferred, ...opts });
  }

  sample2d(samplerNode, uvNode, opts = {}) {
    return this.addNode({
      op: "sample2d",
      samplerNode,
      uvNode,
      type: "vec4",
      stage: opts.stage || "fragment",
      ...opts,
    });
  }

  sample2dLod(samplerNode, uvNode, lodNode, opts = {}) {
    return this.addNode({
      op: "sample2dLod",
      samplerNode,
      uvNode,
      lodNode,
      type: "vec4",
      ...opts,
    });
  }

  dFdx(src, opts = {}) {
    return this.addNode({
      op: "dFdx",
      src,
      type: opts.type || this._typeOf(src),
      stage: opts.stage || "fragment",
      ...opts,
    });
  }

  dFdy(src, opts = {}) {
    return this.addNode({
      op: "dFdy",
      src,
      type: opts.type || this._typeOf(src),
      stage: opts.stage || "fragment",
      ...opts,
    });
  }

  linearToSrgb(src, opts = {}) {
    return this.addNode({
      op: "linearToSrgb",
      src,
      type: opts.type || this._typeOf(src),
      ...opts,
    });
  }

  srgbToLinear(src, opts = {}) {
    return this.addNode({
      op: "srgbToLinear",
      src,
      type: opts.type || this._typeOf(src),
      ...opts,
    });
  }

  lt(lhs, rhs, opts = {}) {
    return this.addNode({ op: "lt", lhs, rhs, type: "bool", ...opts });
  }

  le(lhs, rhs, opts = {}) {
    return this.addNode({ op: "le", lhs, rhs, type: "bool", ...opts });
  }

  gt(lhs, rhs, opts = {}) {
    return this.addNode({ op: "gt", lhs, rhs, type: "bool", ...opts });
  }

  ge(lhs, rhs, opts = {}) {
    return this.addNode({ op: "ge", lhs, rhs, type: "bool", ...opts });
  }

  eq(lhs, rhs, opts = {}) {
    return this.addNode({ op: "eq", lhs, rhs, type: "bool", ...opts });
  }

  ifElse(cond, thenVal, elseVal, opts = {}) {
    return this.addNode({
      op: "ifElse",
      cond,
      thenVal,
      elseVal,
      type: opts.type || this._typeOf(thenVal),
      ...opts,
    });
  }

  callFunction(fnName, args, returnType, opts = {}) {
    return this.addNode({
      op: "callFunction",
      fnName,
      args: Array.isArray(args) ? args.slice() : [],
      type: returnType || this._lookupFnReturnType(fnName) || "float",
      ...opts,
    });
  }

  forLoop({ init, stepFn, iterations, extraArg, type, ...opts }) {
    return this.addNode({
      op: "forLoop",
      init,
      stepFn,
      iterations,
      extraArg,
      type: type || this._typeOf(init),
      ...opts,
    });
  }

  _typeOf(id) {
    const found = this._nodes.find((n) => n.id === id);
    return found ? found.type : "float";
  }

  _inferBinaryType(lhs, rhs) {
    const lt = this._typeOf(lhs);
    const rt = this._typeOf(rhs);
    if (isVectorType(lt) && rt === "float") return lt;
    if (lt === "float" && isVectorType(rt)) return rt;
    return lt;
  }

  _inferMulType(lhs, rhs) {
    const lt = this._typeOf(lhs);
    const rt = this._typeOf(rhs);
    if (lt === "mat4" && rt === "vec4") return "vec4";
    if (lt === "mat4" && rt === "mat4") return "mat4";
    return this._inferBinaryType(lhs, rhs);
  }

  _lookupFnReturnType(_fnName) {
    return null;
  }
}

export class ShaderNodeGraph extends NodeBuilderBase {
  constructor(name = "jenevelle_graph", options = {}) {
    super(options.defaultStage || "fragment");
    this.schemaVersion = "jenevelle-shader-node-ir/1";
    this.name = name;
    this.baseFragmentTextureUnits = options.baseFragmentTextureUnits ?? 0;
    this.baseVertexTextureUnits = options.baseVertexTextureUnits ?? 0;
    this._functions = [];
    this._hooks = [];
    this._outputs = [];
  }

  _lookupFnReturnType(fnName) {
    const fn = this._functions.find((f) => f.name === fnName);
    return fn ? fn.returnType : null;
  }

  defineFunction(spec, buildCallback) {
    const { name, params = [], returnType } = spec;
    let bodyNodes = Array.isArray(spec.bodyNodes) ? spec.bodyNodes.slice() : [];
    let returnNodeId = spec.returnNodeId;

    if (typeof buildCallback === "function") {
      const fnBuilder = new NodeBuilderBase(this._defaultStage);
      fnBuilder._lookupFnReturnType = (fnName) => this._lookupFnReturnType(fnName);
      const paramIds = {};
      for (const p of params) {
        paramIds[p.name] = fnBuilder.paramRef(p.name, p.type);
      }
      returnNodeId = buildCallback(fnBuilder, paramIds);
      bodyNodes = fnBuilder._nodes.slice();
    }

    this._functions.push({
      name,
      params: params.map((p) => ({ name: p.name, type: p.type })),
      returnType,
      bodyNodes,
      returnNodeId,
    });
    return this;
  }

  bindHook(slot, nodeId) {
    this._hooks.push({ slot, nodeId });
    return this;
  }

  addOutput(name, nodeId, stage = this._defaultStage) {
    this._outputs.push({ name, nodeId, stage });
    return this;
  }

  toJSON() {
    return {
      schemaVersion: this.schemaVersion,
      name: this.name,
      baseFragmentTextureUnits: this.baseFragmentTextureUnits,
      baseVertexTextureUnits: this.baseVertexTextureUnits,
      functions: this._functions.map((fn) => ({
        name: fn.name,
        params: fn.params.map((p) => ({ name: p.name, type: p.type })),
        returnType: fn.returnType,
        bodyNodes: fn.bodyNodes.map((n) => ({ ...n })),
        returnNodeId: fn.returnNodeId,
      })),
      nodes: this._nodes.map((n) => ({ ...n })),
      hooks: this._hooks.map((h) => ({ ...h })),
      outputs: this._outputs.map((o) => ({ ...o })),
    };
  }

  static fromJSON(json) {
    const norm = normalizeGraphInput(json);
    const g = new ShaderNodeGraph(norm.name, {
      baseFragmentTextureUnits: norm.baseFragmentTextureUnits,
      baseVertexTextureUnits: norm.baseVertexTextureUnits,
    });
    g.schemaVersion = norm.schemaVersion;
    g._functions = norm.functions.map((fn) => ({
      name: fn.name,
      params: (fn.params || []).map((p) => ({ name: p.name, type: p.type })),
      returnType: fn.returnType,
      bodyNodes: (fn.bodyNodes || []).map((n) => ({ ...n })),
      returnNodeId: fn.returnNodeId,
    }));
    g._nodes = norm.nodes.map((n) => ({ ...n }));
    let maxId = 0;
    for (const n of g._nodes) {
      if (typeof n.id === "number" && n.id > maxId) maxId = n.id;
    }
    g._nextId = maxId + 1;
    g._hooks = norm.hooks.map((h) => ({ ...h }));
    g._outputs = norm.outputs.map((o) => ({ ...o }));
    return g;
  }
}

export function computeGraphDigest(graphOrJson) {
  const norm = normalizeGraphInput(graphOrJson);
  return sha256HexSync(canonicalStringify(norm));
}

// -----------------------------------------------------------------------------
// 3. Static Node Graph Validator (SWB6-038, SWB6-040, SWB6-041)
// -----------------------------------------------------------------------------

function getNodeDeps(node) {
  switch (node.op) {
    case "constFloat":
    case "constInt":
    case "constBool":
    case "constVec2":
    case "constVec3":
    case "constVec4":
    case "constMat4":
    case "stageInput":
    case "uniformInput":
    case "paramRef":
    case "texture2d":
      return [];
    case "add":
    case "sub":
    case "mul":
    case "matMul":
    case "div":
    case "dot":
    case "cross":
    case "min":
    case "max":
    case "pow":
    case "lt":
    case "le":
    case "gt":
    case "ge":
    case "eq":
      return [node.lhs, node.rhs];
    case "neg":
    case "abs":
    case "sin":
    case "cos":
    case "sqrt":
    case "normalize":
    case "length":
    case "swizzle":
    case "dFdx":
    case "dFdy":
    case "linearToSrgb":
    case "srgbToLinear":
      return [node.src];
    case "clamp":
      return [node.val, node.lo, node.hi];
    case "mix":
      return [node.a, node.b, node.t];
    case "vec2":
    case "vec3":
    case "vec4":
    case "callFunction":
      return Array.isArray(node.args) ? node.args.slice() : [];
    case "sample2d":
      return [node.samplerNode, node.uvNode];
    case "sample2dLod":
      return [node.samplerNode, node.uvNode, node.lodNode];
    case "ifElse":
      return [node.cond, node.thenVal, node.elseVal];
    case "forLoop":
      return node.extraArg !== undefined && node.extraArg !== null
        ? [node.init, node.extraArg]
        : [node.init];
    default:
      return [];
  }
}

function detectCyclesAndTopoSort(nodes, errors, scopeLabel) {
  const byId = new Map();
  for (const n of nodes) {
    if (byId.has(n.id)) {
      errors.push({
        code: "DUPLICATE_NODE_ID",
        nodeId: n.id,
        scope: scopeLabel,
        message: `Duplicate node ID '${n.id}' in ${scopeLabel}`,
      });
    } else {
      byId.set(n.id, n);
    }
  }

  // Check unknown references first.
  for (const n of nodes) {
    for (const depId of getNodeDeps(n)) {
      if (!byId.has(depId)) {
        errors.push({
          code: "UNKNOWN_NODE_REF",
          nodeId: n.id,
          referencedId: depId,
          scope: scopeLabel,
          message: `Node '${n.id}' references unknown node '${depId}'`,
        });
      }
    }
  }

  // DFS 3-color cycle detection returning exact cycle node ID path.
  const color = new Map(); // 0=unvisited, 1=visiting, 2=visited
  const stack = [];
  const topo = [];
  let cycleFound = false;

  function dfs(id) {
    const state = color.get(id) || 0;
    if (state === 2) return;
    if (state === 1) {
      const idx = stack.indexOf(id);
      const cyclePath = stack.slice(idx).concat([id]);
      errors.push({
        code: "CYCLE_DETECTED",
        nodeId: id,
        cyclePath,
        scope: scopeLabel,
        message: `Cycle detected in ${scopeLabel}: ${cyclePath.join(" -> ")}`,
      });
      cycleFound = true;
      return;
    }
    color.set(id, 1);
    stack.push(id);
    const node = byId.get(id);
    if (node) {
      for (const depId of getNodeDeps(node)) {
        if (byId.has(depId)) {
          dfs(depId);
        }
      }
    }
    stack.pop();
    color.set(id, 2);
    topo.push(id);
  }

  for (const n of nodes) {
    if (!color.get(n.id)) {
      dfs(n.id);
    }
  }

  return { byId, topoOrder: cycleFound ? [] : topo };
}

function validateNodeTypeAndOp(node, byId, fnMap, limits, errors, scopeLabel) {
  if (!TYPE_SET.has(node.type)) {
    errors.push({
      code: "TYPE_MISMATCH",
      nodeId: node.id,
      scope: scopeLabel,
      expected: SHADER_TYPES.join("|"),
      actual: String(node.type),
      message: `Node '${node.id}' has unknown declared type '${node.type}'`,
    });
    return;
  }
  if (!STAGE_SET.has(node.stage || "fragment")) {
    errors.push({
      code: "INVALID_STAGE",
      nodeId: node.id,
      scope: scopeLabel,
      actual: String(node.stage),
      message: `Node '${node.id}' has invalid stage '${node.stage}'`,
    });
  }

  const typeOf = (id) => {
    const ref = byId.get(id);
    return ref ? ref.type : null;
  };
  const failType = (expected, actual, detail) => {
    errors.push({
      code: "TYPE_MISMATCH",
      nodeId: node.id,
      scope: scopeLabel,
      expected,
      actual,
      message: detail || `Node '${node.id}' (${node.op}) expected ${expected}, got ${actual}`,
    });
  };

  switch (node.op) {
    case "constFloat":
      if (node.type !== "float") failType("float", node.type);
      break;
    case "constInt":
      if (node.type !== "int") failType("int", node.type);
      break;
    case "constBool":
      if (node.type !== "bool") failType("bool", node.type);
      break;
    case "constVec2":
      if (node.type !== "vec2" || !Array.isArray(node.value) || node.value.length !== 2) {
        failType("vec2[2]", `${node.type}[${node.value?.length}]`);
      }
      break;
    case "constVec3":
      if (node.type !== "vec3" || !Array.isArray(node.value) || node.value.length !== 3) {
        failType("vec3[3]", `${node.type}[${node.value?.length}]`);
      }
      break;
    case "constVec4":
      if (node.type !== "vec4" || !Array.isArray(node.value) || node.value.length !== 4) {
        failType("vec4[4]", `${node.type}[${node.value?.length}]`);
      }
      break;
    case "constMat4":
      if (node.type !== "mat4" || !Array.isArray(node.value) || node.value.length !== 16) {
        failType("mat4[16]", `${node.type}[${node.value?.length}]`);
      }
      break;
    case "stageInput":
    case "uniformInput":
    case "paramRef":
      if (!node.name || typeof node.name !== "string") {
        failType("non-empty name", String(node.name));
      }
      break;
    case "texture2d":
      if (node.type !== "texture2d") failType("texture2d", node.type);
      if (!Number.isInteger(node.unitIndex) || node.unitIndex < 0) {
        errors.push({
          code: "INVALID_TEXTURE_UNIT",
          nodeId: node.id,
          scope: scopeLabel,
          message: `Texture sampler '${node.name}' has invalid unitIndex '${node.unitIndex}'`,
        });
      }
      break;
    case "add":
    case "sub":
    case "div":
    case "min":
    case "max": {
      const lt = typeOf(node.lhs);
      const rt = typeOf(node.rhs);
      if (!lt || !rt) return;
      let expected = null;
      if (lt === rt && (isFloatOrVec(lt) || lt === "int" || lt === "uint")) {
        expected = lt;
      } else if (isVectorType(lt) && rt === "float") {
        expected = lt;
      } else if (lt === "float" && isVectorType(rt)) {
        expected = rt;
      } else {
        failType("compatible numeric/vector operands", `${lt}, ${rt}`);
        return;
      }
      if (node.type !== expected) failType(expected, node.type);
      break;
    }
    case "mul": {
      const lt = typeOf(node.lhs);
      const rt = typeOf(node.rhs);
      if (!lt || !rt) return;
      let expected = null;
      if (lt === "mat4" && rt === "vec4") expected = "vec4";
      else if (lt === "mat4" && rt === "mat4") expected = "mat4";
      else if (lt === rt && (isFloatOrVec(lt) || lt === "int" || lt === "uint")) expected = lt;
      else if (isVectorType(lt) && rt === "float") expected = lt;
      else if (lt === "float" && isVectorType(rt)) expected = rt;
      else {
        failType("compatible numeric/vector/mat4 operands", `${lt}, ${rt}`);
        return;
      }
      if (node.type !== expected) failType(expected, node.type);
      break;
    }
    case "matMul": {
      const lt = typeOf(node.lhs);
      const rt = typeOf(node.rhs);
      if (!lt || !rt) return;
      if (lt !== "mat4" || (rt !== "vec4" && rt !== "mat4")) {
        failType("(mat4, vec4|mat4)", `(${lt}, ${rt})`);
        return;
      }
      const expected = rt === "vec4" ? "vec4" : "mat4";
      if (node.type !== expected) failType(expected, node.type);
      break;
    }
    case "neg":
    case "abs":
    case "sin":
    case "cos":
    case "sqrt": {
      const st = typeOf(node.src);
      if (!st) return;
      if (!isFloatOrVec(st) && !(node.op === "neg" && st === "int") && !(node.op === "abs" && st === "int")) {
        failType("float|vecN", st);
        return;
      }
      if (node.type !== st) failType(st, node.type);
      break;
    }
    case "normalize": {
      const st = typeOf(node.src);
      if (!st) return;
      if (!isVectorType(st)) failType("vec2|vec3|vec4", st);
      else if (node.type !== st) failType(st, node.type);
      break;
    }
    case "length": {
      const st = typeOf(node.src);
      if (!st) return;
      if (!isFloatOrVec(st)) failType("float|vecN", st);
      if (node.type !== "float") failType("float", node.type);
      break;
    }
    case "dot": {
      const lt = typeOf(node.lhs);
      const rt = typeOf(node.rhs);
      if (!lt || !rt) return;
      if (!isVectorType(lt) || lt !== rt) failType("matching vecN operands", `${lt}, ${rt}`);
      if (node.type !== "float") failType("float", node.type);
      break;
    }
    case "cross": {
      const lt = typeOf(node.lhs);
      const rt = typeOf(node.rhs);
      if (!lt || !rt) return;
      if (lt !== "vec3" || rt !== "vec3") failType("(vec3, vec3)", `(${lt}, ${rt})`);
      if (node.type !== "vec3") failType("vec3", node.type);
      break;
    }
    case "pow": {
      const lt = typeOf(node.lhs);
      const rt = typeOf(node.rhs);
      if (!lt || !rt) return;
      if (!isFloatOrVec(lt) || (rt !== lt && rt !== "float")) {
        failType("(float|vecN, same|float)", `(${lt}, ${rt})`);
        return;
      }
      if (node.type !== lt) failType(lt, node.type);
      break;
    }
    case "clamp": {
      const vt = typeOf(node.val);
      const lot = typeOf(node.lo);
      const hit = typeOf(node.hi);
      if (!vt || !lot || !hit) return;
      if (!isFloatOrVec(vt) || (lot !== vt && lot !== "float") || (hit !== vt && hit !== "float")) {
        failType("compatible clamp operands", `(${vt}, ${lot}, ${hit})`);
        return;
      }
      if (node.type !== vt) failType(vt, node.type);
      break;
    }
    case "mix": {
      const at = typeOf(node.a);
      const bt = typeOf(node.b);
      const tt = typeOf(node.t);
      if (!at || !bt || !tt) return;
      if (!isFloatOrVec(at) || at !== bt || (tt !== at && tt !== "float")) {
        failType("compatible mix operands", `(${at}, ${bt}, ${tt})`);
        return;
      }
      if (node.type !== at) failType(at, node.type);
      break;
    }
    case "vec2":
    case "vec3":
    case "vec4": {
      const want = node.op === "vec2" ? 2 : node.op === "vec3" ? 3 : 4;
      const args = Array.isArray(node.args) ? node.args : [];
      let sum = 0;
      for (const a of args) {
        const at = typeOf(a);
        if (!at) return;
        const w = vectorWidth(at);
        if (w === 0) {
          failType("float|vecN", at);
          return;
        }
        sum += w;
      }
      if (sum !== want) failType(`${want} float components`, `${sum} components`);
      if (node.type !== node.op) failType(node.op, node.type);
      break;
    }
    case "swizzle": {
      const st = typeOf(node.src);
      if (!st) return;
      const w = vectorWidth(st);
      if (w < 2) {
        failType("vec2|vec3|vec4", st);
        return;
      }
      const comps = String(node.components || "");
      const validSet = w === 2 ? /^[xyrg]{1,4}$/ : w === 3 ? /^[xyzrgb]{1,4}$/ : /^[xyzwrgba]{1,4}$/;
      if (!validSet.test(comps)) {
        failType(`valid swizzle for ${st}`, comps);
        return;
      }
      const outTy = vectorTypeForWidth(comps.length);
      if (node.type !== outTy) failType(outTy, node.type);
      break;
    }
    case "sample2d": {
      const st = typeOf(node.samplerNode);
      const uvt = typeOf(node.uvNode);
      if (!st || !uvt) return;
      if (st !== "texture2d") failType("texture2d", st);
      if (uvt !== "vec2") failType("vec2", uvt);
      if (node.type !== "vec4") failType("vec4", node.type);
      break;
    }
    case "sample2dLod": {
      const st = typeOf(node.samplerNode);
      const uvt = typeOf(node.uvNode);
      const lodt = typeOf(node.lodNode);
      if (!st || !uvt || !lodt) return;
      if (st !== "texture2d") failType("texture2d", st);
      if (uvt !== "vec2") failType("vec2", uvt);
      if (lodt !== "float") failType("float", lodt);
      if (node.type !== "vec4") failType("vec4", node.type);
      break;
    }
    case "dFdx":
    case "dFdy": {
      const st = typeOf(node.src);
      if (!st) return;
      if (!isFloatOrVec(st)) failType("float|vecN", st);
      if (node.type !== st) failType(st, node.type);
      if ((node.stage || "fragment") !== "fragment") {
        errors.push({
          code: "ILLEGAL_STAGE_DEPENDENCY",
          nodeId: node.id,
          scope: scopeLabel,
          offendingOp: node.op,
          targetStage: node.stage,
          message: `Fragment derivative '${node.op}' is illegal in '${node.stage}' stage`,
        });
      }
      break;
    }
    case "linearToSrgb":
    case "srgbToLinear": {
      const st = typeOf(node.src);
      if (!st) return;
      if (st !== "vec3" && st !== "vec4") failType("vec3|vec4", st);
      if (node.type !== st) failType(st, node.type);
      break;
    }
    case "lt":
    case "le":
    case "gt":
    case "ge":
    case "eq": {
      const lt = typeOf(node.lhs);
      const rt = typeOf(node.rhs);
      if (!lt || !rt) return;
      if (lt !== rt || (!isNumericScalar(lt) && !(node.op === "eq" && lt === "bool"))) {
        failType("matching scalar operands", `(${lt}, ${rt})`);
      }
      if (node.type !== "bool") failType("bool", node.type);
      break;
    }
    case "ifElse": {
      const ct = typeOf(node.cond);
      const tt = typeOf(node.thenVal);
      const et = typeOf(node.elseVal);
      if (!ct || !tt || !et) return;
      if (ct !== "bool") failType("bool", ct, `ifElse condition must be bool, got ${ct}`);
      if (tt !== et) failType(tt, et, `ifElse branch arm types must match (${tt} vs ${et})`);
      if (node.type !== tt) failType(tt, node.type);
      break;
    }
    case "callFunction": {
      const fn = fnMap.get(node.fnName);
      if (!fn) {
        errors.push({
          code: "UNKNOWN_FUNCTION",
          nodeId: node.id,
          scope: scopeLabel,
          fnName: node.fnName,
          message: `Node '${node.id}' calls unknown function '${node.fnName}'`,
        });
        return;
      }
      const args = Array.isArray(node.args) ? node.args : [];
      if (args.length !== fn.params.length) {
        failType(`${fn.params.length} args`, `${args.length} args`);
        return;
      }
      for (let i = 0; i < args.length; i += 1) {
        const at = typeOf(args[i]);
        if (at && at !== fn.params[i].type) {
          failType(
            `arg[${i}]:${fn.params[i].type}`,
            `arg[${i}]:${at}`,
            `Call to '${fn.name}' arg ${i} expected ${fn.params[i].type}, got ${at}`,
          );
        }
      }
      if (node.type !== fn.returnType) failType(fn.returnType, node.type);
      break;
    }
    case "forLoop": {
      const maxIter = limits.maxLoopIterations ?? DEFAULT_NODE_GRAPH_LIMITS.maxLoopIterations;
      if (!Number.isInteger(node.iterations) || node.iterations < 1 || node.iterations > maxIter) {
        errors.push({
          code: "LOOP_BOUND_INVALID",
          nodeId: node.id,
          scope: scopeLabel,
          iterations: node.iterations,
          maxLoopIterations: maxIter,
          message: `Bounded forLoop iterations must be an integer in 1..${maxIter}, got ${node.iterations}`,
        });
      }
      const fn = fnMap.get(node.stepFn);
      if (!fn) {
        errors.push({
          code: "UNKNOWN_FUNCTION",
          nodeId: node.id,
          scope: scopeLabel,
          fnName: node.stepFn,
          message: `forLoop step function '${node.stepFn}' is not defined`,
        });
        return;
      }
      const initT = typeOf(node.init);
      if (!initT) return;
      const hasExtra = node.extraArg !== undefined && node.extraArg !== null;
      const expectedParamCount = hasExtra ? 3 : 2;
      if (fn.params.length !== expectedParamCount) {
        failType(
          `${expectedParamCount} params (acc, iter_f32${hasExtra ? ", extra" : ""})`,
          `${fn.params.length} params`,
        );
        return;
      }
      if (fn.params[0].type !== initT) failType(initT, fn.params[0].type);
      if (fn.params[1].type !== "float" && fn.params[1].type !== "int") {
        failType("float|int", fn.params[1].type);
      }
      if (hasExtra) {
        const extraT = typeOf(node.extraArg);
        if (extraT && fn.params[2].type !== extraT) failType(fn.params[2].type, extraT);
      }
      if (fn.returnType !== initT) failType(initT, fn.returnType);
      if (node.type !== initT) failType(initT, node.type);
      break;
    }
    default:
      errors.push({
        code: "UNKNOWN_NODE_OP",
        nodeId: node.id,
        scope: scopeLabel,
        op: node.op,
        message: `Unknown node op '${node.op}'`,
      });
  }
}

function collectReachable(rootId, byId, fnMap) {
  const visited = new Set();
  const ordered = [];
  const fnVisited = new Set();

  function walkNode(id, currentMap, path) {
    if (visited.has(id)) return;
    const node = currentMap.get(id);
    if (!node) return;
    visited.add(id);
    ordered.push({ node, path: path.concat([id]) });
    for (const depId of getNodeDeps(node)) {
      walkNode(depId, currentMap, path.concat([id]));
    }
    if (node.op === "callFunction" || node.op === "forLoop") {
      const fnName = node.op === "callFunction" ? node.fnName : node.stepFn;
      const fn = fnMap.get(fnName);
      if (fn && !fnVisited.has(fnName)) {
        fnVisited.add(fnName);
        const fnNodesById = new Map(fn.bodyNodes.map((n) => [n.id, n]));
        for (const fnNode of fn.bodyNodes) {
          ordered.push({ node: fnNode, path: path.concat([id, `fn:${fnName}:${fnNode.id}`]) });
        }
        void fnNodesById;
      }
    }
  }

  walkNode(rootId, byId, []);
  return ordered;
}

function isGammaPowExponentNode(node) {
  if (!node) return false;
  if (node.op === "constFloat") {
    return node.value >= 0.44 && node.value <= 0.465;
  }
  if (node.op === "constVec3" || node.op === "constVec4") {
    return (
      node.value[0] >= 0.44 &&
      node.value[0] <= 0.465 &&
      node.value[1] >= 0.44 &&
      node.value[1] <= 0.465 &&
      node.value[2] >= 0.44 &&
      node.value[2] <= 0.465
    );
  }
  return false;
}

export function validateNodeGraph(graphOrJson, limits = {}) {
  const graph = normalizeGraphInput(graphOrJson);
  const effLimits = { ...DEFAULT_NODE_GRAPH_LIMITS, ...limits };
  const errors = [];
  const warnings = [];

  // 1) Validate functions & build function map.
  const fnMap = new Map();
  const fnTopoOrders = new Map();
  for (const fn of graph.functions) {
    if (!fn.name || typeof fn.name !== "string") {
      errors.push({
        code: "INVALID_FUNCTION_NAME",
        nodeId: null,
        message: "User shader function must have a non-empty name",
      });
      continue;
    }
    if (fnMap.has(fn.name)) {
      errors.push({
        code: "DUPLICATE_FUNCTION",
        nodeId: null,
        fnName: fn.name,
        message: `Duplicate shader function '${fn.name}'`,
      });
      continue;
    }
    fnMap.set(fn.name, fn);
  }

  for (const fn of fnMap.values()) {
    const scope = `fn:${fn.name}`;
    const { byId: fnById, topoOrder } = detectCyclesAndTopoSort(fn.bodyNodes || [], errors, scope);
    fnTopoOrders.set(fn.name, topoOrder);
    if (!fnById.has(fn.returnNodeId)) {
      errors.push({
        code: "UNKNOWN_NODE_REF",
        nodeId: fn.returnNodeId,
        scope,
        message: `Function '${fn.name}' returnNodeId '${fn.returnNodeId}' does not exist`,
      });
    } else {
      const retNode = fnById.get(fn.returnNodeId);
      if (retNode.type !== fn.returnType) {
        errors.push({
          code: "TYPE_MISMATCH",
          nodeId: retNode.id,
          scope,
          expected: fn.returnType,
          actual: retNode.type,
          message: `Function '${fn.name}' return type mismatch`,
        });
      }
    }
    for (const n of fn.bodyNodes || []) {
      validateNodeTypeAndOp(n, fnById, fnMap, effLimits, errors, scope);
    }
  }

  // 2) Top-level cycle detection & type checks.
  const { byId, topoOrder } = detectCyclesAndTopoSort(graph.nodes, errors, "main");
  for (const n of graph.nodes) {
    validateNodeTypeAndOp(n, byId, fnMap, effLimits, errors, "main");
  }

  // 3) Validate hooks and stage outputs.
  const stageRoots = [];
  for (const hook of graph.hooks) {
    const spec = SHADER_SLOT_HOOKS[hook.slot];
    if (!spec) {
      errors.push({
        code: "UNKNOWN_SLOT_HOOK",
        nodeId: hook.nodeId,
        slot: hook.slot,
        message: `Unknown shader slot hook '${hook.slot}'`,
      });
      continue;
    }
    const targetNode = byId.get(hook.nodeId);
    if (!targetNode) {
      errors.push({
        code: "UNKNOWN_NODE_REF",
        nodeId: hook.nodeId,
        slot: hook.slot,
        message: `Slot hook '${hook.slot}' references unknown node '${hook.nodeId}'`,
      });
      continue;
    }
    if (targetNode.type !== spec.type) {
      errors.push({
        code: "TYPE_MISMATCH",
        nodeId: targetNode.id,
        slot: hook.slot,
        expected: spec.type,
        actual: targetNode.type,
        message: `Slot hook '${hook.slot}' expects type '${spec.type}', got '${targetNode.type}'`,
      });
    }
    stageRoots.push({
      kind: "hook",
      name: hook.slot,
      slot: hook.slot,
      stage: spec.stage,
      allowSrgbEncode: spec.allowSrgbEncode,
      nodeId: hook.nodeId,
    });
  }

  for (const out of graph.outputs) {
    const targetNode = byId.get(out.nodeId);
    if (!targetNode) {
      errors.push({
        code: "UNKNOWN_NODE_REF",
        nodeId: out.nodeId,
        output: out.name,
        message: `Output '${out.name}' references unknown node '${out.nodeId}'`,
      });
      continue;
    }
    const st = out.stage || targetNode.stage || "fragment";
    stageRoots.push({
      kind: "output",
      name: out.name,
      slot: null,
      stage: st,
      allowSrgbEncode: st === "fragment",
      nodeId: out.nodeId,
    });
  }

  // 4) Stage legality & linear-color discipline across reachable subgraphs.
  const fragmentTextureSamplers = new Set();
  const vertexTextureSamplers = new Set();
  const computeTextureSamplers = new Set();

  for (const root of stageRoots) {
    const reachable = collectReachable(root.nodeId, byId, fnMap);
    for (const { node, path } of reachable) {
      const isFragOnlyOp = node.op === "dFdx" || node.op === "dFdy" || node.op === "sample2d";
      if (root.stage !== "fragment" && isFragOnlyOp) {
        errors.push({
          code: "ILLEGAL_STAGE_DEPENDENCY",
          nodeId: node.id,
          offendingOp: node.op,
          targetStage: root.stage,
          rootName: root.name,
          path,
          message: `Node '${node.id}' (${node.op}) is fragment-only and cannot feed '${root.stage}' ${root.kind} '${root.name}'`,
        });
      }
      if (
        root.stage !== "fragment" &&
        node.op === "stageInput" &&
        node.stage === "fragment"
      ) {
        errors.push({
          code: "ILLEGAL_STAGE_DEPENDENCY",
          nodeId: node.id,
          offendingOp: "stageInput",
          targetStage: root.stage,
          rootName: root.name,
          path,
          message: `Fragment stage input '${node.name}' (node '${node.id}') cannot feed '${root.stage}' ${root.kind} '${root.name}'`,
        });
      }
      if (root.kind === "hook" && !root.allowSrgbEncode) {
        if (node.op === "linearToSrgb") {
          errors.push({
            code: "EARLY_SRGB_ENCODING",
            nodeId: node.id,
            slot: root.slot,
            path,
            message: `Linear-to-sRGB encoding (node '${node.id}') is forbidden inside material PBR hook '${root.slot}' (only allowed in 'passOutput')`,
          });
        } else if (
          node.op === "pow" &&
          (node.type === "vec3" || node.type === "vec4") &&
          isGammaPowExponentNode(byId.get(node.rhs))
        ) {
          errors.push({
            code: "EARLY_SRGB_ENCODING",
            nodeId: node.id,
            slot: root.slot,
            path,
            message: `Gamma pow(~1/2.2) encoding (node '${node.id}') is forbidden inside material PBR hook '${root.slot}'`,
          });
        }
      }
      if (node.op === "texture2d") {
        const key = `${node.unitIndex}:${node.name}`;
        if (root.stage === "fragment") fragmentTextureSamplers.add(key);
        else if (root.stage === "vertex") vertexTextureSamplers.add(key);
        else computeTextureSamplers.add(key);
      }
    }
  }

  // Also count standalone texture2d nodes by declared stage if no roots were declared.
  if (stageRoots.length === 0) {
    for (const node of graph.nodes) {
      if (node.op === "texture2d") {
        const key = `${node.unitIndex}:${node.name}`;
        if (node.stage === "vertex") vertexTextureSamplers.add(key);
        else if (node.stage === "compute") computeTextureSamplers.add(key);
        else fragmentTextureSamplers.add(key);
      }
    }
  }

  // 5) Texture-unit budget checks (SWB6-040).
  const baseFrag = graph.baseFragmentTextureUnits ?? 0;
  const baseVert = graph.baseVertexTextureUnits ?? 0;
  const fragTotal = baseFrag + fragmentTextureSamplers.size;
  const vertTotal = baseVert + vertexTextureSamplers.size;
  const compTotal = computeTextureSamplers.size;

  const findLastTextureNodeId = (stage) => {
    for (let i = graph.nodes.length - 1; i >= 0; i -= 1) {
      if (graph.nodes[i].op === "texture2d" && (graph.nodes[i].stage || "fragment") === stage) {
        return graph.nodes[i].id;
      }
    }
    return graph.nodes.find((n) => n.op === "texture2d")?.id ?? null;
  };

  if (fragTotal > effLimits.maxFragmentTextureUnits) {
    errors.push({
      code: "TEXTURE_UNIT_BUDGET_EXCEEDED",
      nodeId: findLastTextureNodeId("fragment"),
      stage: "fragment",
      usedUnits: fragTotal,
      maxUnits: effLimits.maxFragmentTextureUnits,
      message: `Fragment texture unit budget exceeded: ${fragTotal} > ${effLimits.maxFragmentTextureUnits}`,
    });
  }
  if (vertTotal > effLimits.maxVertexTextureUnits) {
    errors.push({
      code: "TEXTURE_UNIT_BUDGET_EXCEEDED",
      nodeId: findLastTextureNodeId("vertex"),
      stage: "vertex",
      usedUnits: vertTotal,
      maxUnits: effLimits.maxVertexTextureUnits,
      message: `Vertex texture unit budget exceeded: ${vertTotal} > ${effLimits.maxVertexTextureUnits}`,
    });
  }
  if (compTotal > effLimits.maxComputeTextureUnits) {
    errors.push({
      code: "TEXTURE_UNIT_BUDGET_EXCEEDED",
      nodeId: findLastTextureNodeId("compute"),
      stage: "compute",
      usedUnits: compTotal,
      maxUnits: effLimits.maxComputeTextureUnits,
      message: `Compute texture unit budget exceeded: ${compTotal} > ${effLimits.maxComputeTextureUnits}`,
    });
  }

  // Also check explicit unitIndex bounds against stage limit.
  for (const node of graph.nodes) {
    if (node.op === "texture2d" && Number.isInteger(node.unitIndex)) {
      const stageLimit =
        node.stage === "vertex"
          ? effLimits.maxVertexTextureUnits
          : effLimits.maxFragmentTextureUnits;
      if (node.unitIndex >= stageLimit) {
        errors.push({
          code: "TEXTURE_UNIT_BUDGET_EXCEEDED",
          nodeId: node.id,
          stage: node.stage || "fragment",
          unitIndex: node.unitIndex,
          maxUnits: stageLimit,
          message: `Sampler '${node.name}' unitIndex ${node.unitIndex} >= stage limit ${stageLimit}`,
        });
      }
    }
  }

  return {
    ok: errors.length === 0,
    errors,
    warnings,
    topoOrder,
    fnTopoOrders,
    textureUnitUsage: {
      fragment: fragTotal,
      vertex: vertTotal,
      compute: compTotal,
      maxFragmentTextureUnits: effLimits.maxFragmentTextureUnits,
      maxVertexTextureUnits: effLimits.maxVertexTextureUnits,
    },
    graphDigest: computeGraphDigest(graph),
  };
}

// -----------------------------------------------------------------------------
// 4. Dual WGSL & GLSL ES 3.00 Portable Lowering (SWB6-039, SWB6-040, SWB6-041)
// -----------------------------------------------------------------------------

function emitConstExpr(node, target) {
  const isWgsl = target === "wgsl";
  switch (node.op) {
    case "constFloat":
      return formatFloatLiteral(node.value);
    case "constInt":
      return isWgsl ? `${node.value | 0}i` : `${node.value | 0}`;
    case "constBool":
      return node.value ? "true" : "false";
    case "constVec2":
      return `${isWgsl ? "vec2<f32>" : "vec2"}(${node.value.map(formatFloatLiteral).join(", ")})`;
    case "constVec3":
      return `${isWgsl ? "vec3<f32>" : "vec3"}(${node.value.map(formatFloatLiteral).join(", ")})`;
    case "constVec4":
      return `${isWgsl ? "vec4<f32>" : "vec4"}(${node.value.map(formatFloatLiteral).join(", ")})`;
    case "constMat4": {
      // Explicit column-major construction: 4 column vec4s identical in WGSL and GLSL!
      const v = node.value;
      const v4 = isWgsl ? "vec4<f32>" : "vec4";
      const cols = [];
      for (let c = 0; c < 4; c += 1) {
        const b = c * 4;
        cols.push(
          `${v4}(${formatFloatLiteral(v[b])}, ${formatFloatLiteral(v[b + 1])}, ${formatFloatLiteral(v[b + 2])}, ${formatFloatLiteral(v[b + 3])})`,
        );
      }
      return `${isWgsl ? "mat4x4<f32>" : "mat4"}(${cols.join(", ")})`;
    }
    default:
      return "0.0";
  }
}

function emitNodesBlock(nodes, topoOrder, byId, fnMap, target, indent = "  ") {
  const isWgsl = target === "wgsl";
  const lines = [];
  const varName = (id) => `n_${sanitizeIdent(id)}`;

  for (const id of topoOrder) {
    const node = byId.get(id);
    if (!node) continue;
    const v = varName(id);
    const ty = isWgsl ? wgslType(node.type) : glslType(node.type);
    const decl = (expr) =>
      isWgsl ? `${indent}let ${v}: ${ty} = ${expr};` : `${indent}${ty} ${v} = ${expr};`;

    switch (node.op) {
      case "constFloat":
      case "constInt":
      case "constBool":
      case "constVec2":
      case "constVec3":
      case "constVec4":
      case "constMat4":
        lines.push(decl(emitConstExpr(node, target)));
        break;
      case "paramRef":
        lines.push(decl(sanitizeIdent(node.name)));
        break;
      case "stageInput":
        lines.push(decl(`in_${sanitizeIdent(node.name)}`));
        break;
      case "uniformInput":
        lines.push(decl(`u_${sanitizeIdent(node.name)}`));
        break;
      case "texture2d":
        // Bound at module scope; no local value declaration required.
        break;
      case "add":
        lines.push(decl(`(${varName(node.lhs)} + ${varName(node.rhs)})`));
        break;
      case "sub":
        lines.push(decl(`(${varName(node.lhs)} - ${varName(node.rhs)})`));
        break;
      case "mul":
      case "matMul":
        lines.push(decl(`(${varName(node.lhs)} * ${varName(node.rhs)})`));
        break;
      case "div":
        lines.push(decl(`(${varName(node.lhs)} / ${varName(node.rhs)})`));
        break;
      case "neg":
        lines.push(decl(`(-${varName(node.src)})`));
        break;
      case "abs":
      case "sin":
      case "cos":
      case "sqrt":
      case "normalize":
      case "length":
        lines.push(decl(`${node.op}(${varName(node.src)})`));
        break;
      case "dot":
      case "cross":
      case "min":
      case "max":
        lines.push(decl(`${node.op}(${varName(node.lhs)}, ${varName(node.rhs)})`));
        break;
      case "pow": {
        const lt = byId.get(node.lhs).type;
        const rt = byId.get(node.rhs).type;
        const rhsExpr =
          lt !== rt && isVectorType(lt)
            ? `${isWgsl ? wgslType(lt) : glslType(lt)}(${varName(node.rhs)})`
            : varName(node.rhs);
        lines.push(decl(`pow(${varName(node.lhs)}, ${rhsExpr})`));
        break;
      }
      case "clamp": {
        const vt = byId.get(node.val).type;
        const lot = byId.get(node.lo).type;
        const hit = byId.get(node.hi).type;
        const loExpr =
          vt !== lot && isVectorType(vt)
            ? `${isWgsl ? wgslType(vt) : glslType(vt)}(${varName(node.lo)})`
            : varName(node.lo);
        const hiExpr =
          vt !== hit && isVectorType(vt)
            ? `${isWgsl ? wgslType(vt) : glslType(vt)}(${varName(node.hi)})`
            : varName(node.hi);
        lines.push(decl(`clamp(${varName(node.val)}, ${loExpr}, ${hiExpr})`));
        break;
      }
      case "mix":
        lines.push(decl(`mix(${varName(node.a)}, ${varName(node.b)}, ${varName(node.t)})`));
        break;
      case "vec2":
      case "vec3":
      case "vec4": {
        const ctor = isWgsl ? wgslType(node.op) : glslType(node.op);
        lines.push(decl(`${ctor}(${node.args.map(varName).join(", ")})`));
        break;
      }
      case "swizzle":
        lines.push(decl(`${varName(node.src)}.${node.components}`));
        break;
      case "sample2d": {
        const sNode = byId.get(node.samplerNode);
        const sName = sanitizeIdent(sNode.name);
        if (isWgsl) {
          lines.push(
            decl(`textureSample(tex_${sName}, smp_${sName}, ${varName(node.uvNode)})`),
          );
        } else {
          lines.push(decl(`texture(tex_${sName}, ${varName(node.uvNode)})`));
        }
        break;
      }
      case "sample2dLod": {
        const sNode = byId.get(node.samplerNode);
        const sName = sanitizeIdent(sNode.name);
        if (isWgsl) {
          lines.push(
            decl(
              `textureSampleLevel(tex_${sName}, smp_${sName}, ${varName(node.uvNode)}, ${varName(node.lodNode)})`,
            ),
          );
        } else {
          lines.push(
            decl(`textureLod(tex_${sName}, ${varName(node.uvNode)}, ${varName(node.lodNode)})`),
          );
        }
        break;
      }
      case "dFdx":
        lines.push(decl(`${isWgsl ? "dpdx" : "dFdx"}(${varName(node.src)})`));
        break;
      case "dFdy":
        lines.push(decl(`${isWgsl ? "dpdy" : "dFdy"}(${varName(node.src)})`));
        break;
      case "linearToSrgb":
        if (node.type === "vec4") {
          lines.push(
            decl(
              `${isWgsl ? "vec4<f32>" : "vec4"}(jenevelle_linear_to_srgb3(${varName(node.src)}.xyz), ${varName(node.src)}.w)`,
            ),
          );
        } else {
          lines.push(decl(`jenevelle_linear_to_srgb3(${varName(node.src)})`));
        }
        break;
      case "srgbToLinear":
        if (node.type === "vec4") {
          lines.push(
            decl(
              `${isWgsl ? "vec4<f32>" : "vec4"}(jenevelle_srgb_to_linear3(${varName(node.src)}.xyz), ${varName(node.src)}.w)`,
            ),
          );
        } else {
          lines.push(decl(`jenevelle_srgb_to_linear3(${varName(node.src)})`));
        }
        break;
      case "lt":
        lines.push(decl(`(${varName(node.lhs)} < ${varName(node.rhs)})`));
        break;
      case "le":
        lines.push(decl(`(${varName(node.lhs)} <= ${varName(node.rhs)})`));
        break;
      case "gt":
        lines.push(decl(`(${varName(node.lhs)} > ${varName(node.rhs)})`));
        break;
      case "ge":
        lines.push(decl(`(${varName(node.lhs)} >= ${varName(node.rhs)})`));
        break;
      case "eq":
        lines.push(decl(`(${varName(node.lhs)} == ${varName(node.rhs)})`));
        break;
      case "ifElse": {
        if (isWgsl) {
          lines.push(`${indent}var ${v}: ${ty};`);
        } else {
          lines.push(`${indent}${ty} ${v};`);
        }
        lines.push(`${indent}if (${varName(node.cond)}) {`);
        lines.push(`${indent}  ${v} = ${varName(node.thenVal)};`);
        lines.push(`${indent}} else {`);
        lines.push(`${indent}  ${v} = ${varName(node.elseVal)};`);
        lines.push(`${indent}}`);
        break;
      }
      case "callFunction": {
        const fnIdent = `fn_${sanitizeIdent(node.fnName)}`;
        lines.push(decl(`${fnIdent}(${node.args.map(varName).join(", ")})`));
        break;
      }
      case "forLoop": {
        const fn = fnMap.get(node.stepFn);
        const fnIdent = `fn_${sanitizeIdent(node.stepFn)}`;
        const iterVar = `_i_${sanitizeIdent(id)}`;
        const iterParamIsFloat = fn.params[1].type === "float";
        const iterArg = iterParamIsFloat
          ? isWgsl
            ? `f32(${iterVar})`
            : `float(${iterVar})`
          : iterVar;
        const callArgs = [v, iterArg];
        if (node.extraArg !== undefined && node.extraArg !== null) {
          callArgs.push(varName(node.extraArg));
        }
        if (isWgsl) {
          lines.push(`${indent}var ${v}: ${ty} = ${varName(node.init)};`);
          lines.push(
            `${indent}for (var ${iterVar}: i32 = 0i; ${iterVar} < ${node.iterations}i; ${iterVar} = ${iterVar} + 1i) {`,
          );
          lines.push(`${indent}  ${v} = ${fnIdent}(${callArgs.join(", ")});`);
          lines.push(`${indent}}`);
        } else {
          lines.push(`${indent}${ty} ${v} = ${varName(node.init)};`);
          lines.push(
            `${indent}for (int ${iterVar} = 0; ${iterVar} < ${node.iterations}; ${iterVar}++) {`,
          );
          lines.push(`${indent}  ${v} = ${fnIdent}(${callArgs.join(", ")});`);
          lines.push(`${indent}}`);
        }
        break;
      }
    }
  }
  return lines;
}

function buildColorHelperPrelude(target) {
  if (target === "wgsl") {
    return [
      "fn jenevelle_linear_to_srgb_c(c: f32) -> f32 {",
      "  let x = max(c, 0.0);",
      "  if (x <= 0.0031308) { return x * 12.92; }",
      "  return 1.055 * pow(x, 1.0 / 2.4) - 0.055;",
      "}",
      "fn jenevelle_linear_to_srgb3(rgb: vec3<f32>) -> vec3<f32> {",
      "  return vec3<f32>(jenevelle_linear_to_srgb_c(rgb.x), jenevelle_linear_to_srgb_c(rgb.y), jenevelle_linear_to_srgb_c(rgb.z));",
      "}",
      "fn jenevelle_srgb_to_linear_c(c: f32) -> f32 {",
      "  let x = max(c, 0.0);",
      "  if (x <= 0.04045) { return x / 12.92; }",
      "  return pow((x + 0.055) / 1.055, 2.4);",
      "}",
      "fn jenevelle_srgb_to_linear3(rgb: vec3<f32>) -> vec3<f32> {",
      "  return vec3<f32>(jenevelle_srgb_to_linear_c(rgb.x), jenevelle_srgb_to_linear_c(rgb.y), jenevelle_srgb_to_linear_c(rgb.z));",
      "}",
    ];
  }
  return [
    "float jenevelle_linear_to_srgb_c(float c) {",
    "  float x = max(c, 0.0);",
    "  if (x <= 0.0031308) { return x * 12.92; }",
    "  return 1.055 * pow(x, 1.0 / 2.4) - 0.055;",
    "}",
    "vec3 jenevelle_linear_to_srgb3(vec3 rgb) {",
    "  return vec3(jenevelle_linear_to_srgb_c(rgb.x), jenevelle_linear_to_srgb_c(rgb.y), jenevelle_linear_to_srgb_c(rgb.z));",
    "}",
    "float jenevelle_srgb_to_linear_c(float c) {",
    "  float x = max(c, 0.0);",
    "  if (x <= 0.04045) { return x / 12.92; }",
    "  return pow((x + 0.055) / 1.055, 2.4);",
    "}",
    "vec3 jenevelle_srgb_to_linear3(vec3 rgb) {",
    "  return vec3(jenevelle_srgb_to_linear_c(rgb.x), jenevelle_srgb_to_linear_c(rgb.y), jenevelle_srgb_to_linear_c(rgb.z));",
    "}",
  ];
}

function collectSubgraphTopo(rootId, fullTopo, byId, fnMap) {
  const reachable = new Set();
  function mark(id) {
    if (reachable.has(id)) return;
    const node = byId.get(id);
    if (!node) return;
    reachable.add(id);
    for (const dep of getNodeDeps(node)) mark(dep);
  }
  mark(rootId);
  void fnMap;
  return fullTopo.filter((id) => reachable.has(id));
}

function lowerTarget(graph, validation, target) {
  const isWgsl = target === "wgsl";
  const byId = new Map(graph.nodes.map((n) => [n.id, n]));
  const fnMap = new Map(graph.functions.map((f) => [f.name, f]));
  const lines = [];

  if (isWgsl) {
    lines.push(`// Jenevelle Node IR -> WGSL (${graph.name})`);
    lines.push(`// IR-SHA256: ${validation.graphDigest}`);
  } else {
    lines.push("#version 300 es");
    lines.push("precision highp float;");
    lines.push("precision highp int;");
    lines.push(`// Jenevelle Node IR -> GLSL ES 3.00 (${graph.name})`);
    lines.push(`// IR-SHA256: ${validation.graphDigest}`);
  }

  // Uniform & texture bindings.
  const uniforms = [];
  const textures = [];
  const seenUniform = new Set();
  const seenTex = new Set();
  for (const n of graph.nodes) {
    if (n.op === "uniformInput" && !seenUniform.has(n.name)) {
      seenUniform.add(n.name);
      uniforms.push(n);
    } else if (n.op === "texture2d" && !seenTex.has(n.name)) {
      seenTex.add(n.name);
      textures.push(n);
    }
  }

  let wgslBinding = 0;
  for (const u of uniforms) {
    const uIdent = `u_${sanitizeIdent(u.name)}`;
    if (isWgsl) {
      lines.push(`@group(2) @binding(${wgslBinding}) var<uniform> ${uIdent}: ${wgslType(u.type)};`);
      wgslBinding += 1;
    } else {
      lines.push(`uniform ${glslType(u.type)} ${uIdent};`);
    }
  }
  for (const t of textures) {
    const tIdent = sanitizeIdent(t.name);
    if (isWgsl) {
      lines.push(
        `@group(2) @binding(${wgslBinding}) var tex_${tIdent}: texture_2d<f32>;`,
      );
      wgslBinding += 1;
      lines.push(`@group(2) @binding(${wgslBinding}) var smp_${tIdent}: sampler;`);
      wgslBinding += 1;
    } else {
      lines.push(`uniform sampler2D tex_${tIdent}; // unit=${t.unitIndex}`);
    }
  }

  // Color helpers when needed.
  const usesColorConv =
    graph.nodes.some((n) => n.op === "linearToSrgb" || n.op === "srgbToLinear") ||
    graph.functions.some((f) =>
      (f.bodyNodes || []).some((n) => n.op === "linearToSrgb" || n.op === "srgbToLinear"),
    );
  if (usesColorConv) {
    lines.push("");
    lines.push(...buildColorHelperPrelude(target));
  }

  // User-defined helper functions.
  for (const fn of graph.functions) {
    const fnById = new Map((fn.bodyNodes || []).map((n) => [n.id, n]));
    const fnTopo = validation.fnTopoOrders.get(fn.name) || [];
    const fnIdent = `fn_${sanitizeIdent(fn.name)}`;
    lines.push("");
    if (isWgsl) {
      const paramList = fn.params
        .map((p) => `${sanitizeIdent(p.name)}: ${wgslType(p.type)}`)
        .join(", ");
      lines.push(`fn ${fnIdent}(${paramList}) -> ${wgslType(fn.returnType)} {`);
    } else {
      const paramList = fn.params
        .map((p) => `${glslType(p.type)} ${sanitizeIdent(p.name)}`)
        .join(", ");
      lines.push(`${glslType(fn.returnType)} ${fnIdent}(${paramList}) {`);
    }
    lines.push(...emitNodesBlock(fn.bodyNodes || [], fnTopo, fnById, fnMap, target, "  "));
    lines.push(`  return n_${sanitizeIdent(fn.returnNodeId)};`);
    lines.push("}");
  }

  // Emit each bound slot hook as a typed callable entry function.
  const emitEntry = (entryName, rootId, retType) => {
    const subTopo = collectSubgraphTopo(rootId, validation.topoOrder, byId, fnMap);
    const stageInputs = [];
    const seenIn = new Set();
    for (const id of subTopo) {
      const n = byId.get(id);
      if (n && n.op === "stageInput" && !seenIn.has(n.name)) {
        seenIn.add(n.name);
        stageInputs.push(n);
      }
    }
    lines.push("");
    if (isWgsl) {
      const paramList = stageInputs
        .map((s) => `in_${sanitizeIdent(s.name)}: ${wgslType(s.type)}`)
        .join(", ");
      lines.push(`fn ${entryName}(${paramList}) -> ${wgslType(retType)} {`);
    } else {
      const paramList = stageInputs
        .map((s) => `${glslType(s.type)} in_${sanitizeIdent(s.name)}`)
        .join(", ");
      lines.push(`${glslType(retType)} ${entryName}(${paramList}) {`);
    }
    lines.push(...emitNodesBlock(graph.nodes, subTopo, byId, fnMap, target, "  "));
    lines.push(`  return n_${sanitizeIdent(rootId)};`);
    lines.push("}");
  };

  for (const hook of graph.hooks) {
    const spec = SHADER_SLOT_HOOKS[hook.slot];
    emitEntry(`jenevelle_hook_${sanitizeIdent(hook.slot)}`, hook.nodeId, spec.type);
  }
  for (const out of graph.outputs) {
    const node = byId.get(out.nodeId);
    emitEntry(`jenevelle_out_${sanitizeIdent(out.name)}`, out.nodeId, node.type);
  }

  return {
    source: lines.join("\n") + "\n",
    bindings: {
      uniforms: uniforms.map((u) => ({ name: u.name, type: u.type })),
      textures: textures.map((t) => ({ name: t.name, unitIndex: t.unitIndex })),
    },
  };
}

export function lowerNodeGraphDual(graphOrJson, options = {}) {
  const graph = normalizeGraphInput(graphOrJson);
  const validation = validateNodeGraph(graph, options.limits);
  if (!validation.ok) {
    return {
      ok: false,
      code: validation.errors[0]?.code || "NODE_GRAPH_INVALID",
      errors: validation.errors,
      wgsl: null,
      glsl: null,
      irDigest: validation.graphDigest,
    };
  }

  const wgslRes = lowerTarget(graph, validation, "wgsl");
  const glslRes = lowerTarget(graph, validation, "glsl");

  return {
    ok: true,
    code: "OK",
    wgsl: wgslRes.source,
    glsl: glslRes.source,
    wgslSha256: sha256HexSync(wgslRes.source),
    glslSha256: sha256HexSync(glslRes.source),
    irDigest: validation.graphDigest,
    hooks: graph.hooks.map((h) => ({ ...h })),
    outputs: graph.outputs.map((o) => ({ ...o })),
    textureUnitUsage: validation.textureUnitUsage,
    bindings: wgslRes.bindings,
  };
}

// -----------------------------------------------------------------------------
// 5. Deterministic CPU Reference Evaluator (SWB6-039, SWB6-041)
// -----------------------------------------------------------------------------

function linearToSrgbScalar(c) {
  const x = Math.max(c, 0);
  return x <= 0.0031308 ? x * 12.92 : 1.055 * Math.pow(x, 1 / 2.4) - 0.055;
}

function srgbToLinearScalar(c) {
  const x = Math.max(c, 0);
  return x <= 0.04045 ? x / 12.92 : Math.pow((x + 0.055) / 1.055, 2.4);
}

function sampleTextureCpu(tex, uv, lod = 0) {
  const u = uv[0] ?? 0;
  const v = uv[1] ?? 0;
  if (typeof tex === "function") {
    const res = tex(u, v, lod);
    return [res[0] ?? 0, res[1] ?? 0, res[2] ?? 0, res[3] ?? 1];
  }
  if (tex && tex.width > 0 && tex.height > 0 && tex.data) {
    const cu = Math.min(Math.max(u, 0), 1);
    const cv = Math.min(Math.max(v, 0), 1);
    const ix = Math.min(tex.width - 1, Math.floor(cu * tex.width));
    const iy = Math.min(tex.height - 1, Math.floor(cv * tex.height));
    const base = (iy * tex.width + ix) * 4;
    const scale = tex.data instanceof Uint8Array || tex.data instanceof Uint8ClampedArray ? 1 / 255 : 1;
    return [
      (tex.data[base] ?? 0) * scale,
      (tex.data[base + 1] ?? 0) * scale,
      (tex.data[base + 2] ?? 0) * scale,
      (tex.data[base + 3] ?? (scale === 1 ? 1 : 255)) * scale,
    ];
  }
  return [0, 0, 0, 1];
}

function applyElemBinary(a, b, fn) {
  const aArr = Array.isArray(a);
  const bArr = Array.isArray(b);
  if (aArr && bArr) return a.map((v, i) => fn(v, b[i]));
  if (aArr && !bArr) return a.map((v) => fn(v, b));
  if (!aArr && bArr) return b.map((v) => fn(a, v));
  return fn(a, b);
}

function applyElemUnary(a, fn) {
  return Array.isArray(a) ? a.map(fn) : fn(a);
}

function mat4MulVec4ColumnMajor(m, v) {
  const x = v[0], y = v[1], z = v[2], w = v[3];
  return [
    m[0] * x + m[4] * y + m[8] * z + m[12] * w,
    m[1] * x + m[5] * y + m[9] * z + m[13] * w,
    m[2] * x + m[6] * y + m[10] * z + m[14] * w,
    m[3] * x + m[7] * y + m[11] * z + m[15] * w,
  ];
}

function swizzleIndex(ch) {
  if (ch === "x" || ch === "r") return 0;
  if (ch === "y" || ch === "g") return 1;
  if (ch === "z" || ch === "b") return 2;
  return 3;
}

function evalNodeListCpu(nodes, topoOrder, byId, fnMap, fnTopoOrders, env, inputs) {
  const vals = new Map();
  const getVal = (id) => vals.get(id);

  for (const id of topoOrder) {
    const node = byId.get(id);
    if (!node) continue;
    let out;
    switch (node.op) {
      case "constFloat":
        out = Number(node.value);
        break;
      case "constInt":
        out = node.value | 0;
        break;
      case "constBool":
        out = Boolean(node.value);
        break;
      case "constVec2":
      case "constVec3":
      case "constVec4":
      case "constMat4":
        out = node.value.slice();
        break;
      case "paramRef":
        out = env.params[node.name];
        break;
      case "stageInput":
        out = inputs.stageInputs?.[node.name] ?? inputs[node.name];
        break;
      case "uniformInput":
        out = inputs.uniforms?.[node.name] ?? inputs[node.name];
        break;
      case "texture2d":
        out = inputs.textures?.[node.name] ?? null;
        break;
      case "add":
        out = applyElemBinary(getVal(node.lhs), getVal(node.rhs), (a, b) => a + b);
        break;
      case "sub":
        out = applyElemBinary(getVal(node.lhs), getVal(node.rhs), (a, b) => a - b);
        break;
      case "div":
        out = applyElemBinary(getVal(node.lhs), getVal(node.rhs), (a, b) => a / b);
        break;
      case "mul":
      case "matMul": {
        const lt = byId.get(node.lhs).type;
        const rt = byId.get(node.rhs).type;
        const lv = getVal(node.lhs);
        const rv = getVal(node.rhs);
        if (lt === "mat4" && rt === "vec4") {
          out = mat4MulVec4ColumnMajor(lv, rv);
        } else if (lt === "mat4" && rt === "mat4") {
          out = Array.from(mat4Multiply(lv, rv));
        } else {
          out = applyElemBinary(lv, rv, (a, b) => a * b);
        }
        break;
      }
      case "neg":
        out = applyElemUnary(getVal(node.src), (a) => -a);
        break;
      case "abs":
        out = applyElemUnary(getVal(node.src), Math.abs);
        break;
      case "sin":
        out = applyElemUnary(getVal(node.src), Math.sin);
        break;
      case "cos":
        out = applyElemUnary(getVal(node.src), Math.cos);
        break;
      case "sqrt":
        out = applyElemUnary(getVal(node.src), Math.sqrt);
        break;
      case "length": {
        const v = getVal(node.src);
        out = Array.isArray(v) ? Math.hypot(...v) : Math.abs(v);
        break;
      }
      case "normalize": {
        const v = getVal(node.src);
        const len = Math.hypot(...v);
        out = len > 1e-12 ? v.map((c) => c / len) : v.map(() => 0);
        break;
      }
      case "dot": {
        const a = getVal(node.lhs);
        const b = getVal(node.rhs);
        let acc = 0;
        for (let i = 0; i < a.length; i += 1) acc += a[i] * b[i];
        out = acc;
        break;
      }
      case "cross": {
        const a = getVal(node.lhs);
        const b = getVal(node.rhs);
        out = [
          a[1] * b[2] - a[2] * b[1],
          a[2] * b[0] - a[0] * b[2],
          a[0] * b[1] - a[1] * b[0],
        ];
        break;
      }
      case "min":
        out = applyElemBinary(getVal(node.lhs), getVal(node.rhs), Math.min);
        break;
      case "max":
        out = applyElemBinary(getVal(node.lhs), getVal(node.rhs), Math.max);
        break;
      case "pow":
        out = applyElemBinary(getVal(node.lhs), getVal(node.rhs), Math.pow);
        break;
      case "clamp": {
        const v = getVal(node.val);
        const lo = getVal(node.lo);
        const hi = getVal(node.hi);
        const tmp = applyElemBinary(v, lo, Math.max);
        out = applyElemBinary(tmp, hi, Math.min);
        break;
      }
      case "mix": {
        const a = getVal(node.a);
        const b = getVal(node.b);
        const t = getVal(node.t);
        out = applyElemBinary(
          applyElemBinary(a, b, (av, bv) => bv - av),
          t,
          (d, tv) => d * tv,
        );
        out = applyElemBinary(a, out, (av, dv) => av + dv);
        break;
      }
      case "vec2":
      case "vec3":
      case "vec4": {
        const flat = [];
        for (const aid of node.args) {
          const av = getVal(aid);
          if (Array.isArray(av)) flat.push(...av);
          else flat.push(av);
        }
        out = flat;
        break;
      }
      case "swizzle": {
        const sv = getVal(node.src);
        const comps = node.components;
        if (comps.length === 1) {
          out = sv[swizzleIndex(comps[0])];
        } else {
          out = Array.from(comps, (ch) => sv[swizzleIndex(ch)]);
        }
        break;
      }
      case "sample2d":
        out = sampleTextureCpu(getVal(node.samplerNode), getVal(node.uvNode), 0);
        break;
      case "sample2dLod":
        out = sampleTextureCpu(
          getVal(node.samplerNode),
          getVal(node.uvNode),
          getVal(node.lodNode),
        );
        break;
      case "dFdx": {
        const custom = inputs.derivatives?.dFdx?.[node.id];
        if (custom !== undefined) {
          out = custom;
        } else {
          const sv = getVal(node.src);
          out = Array.isArray(sv) ? sv.map(() => 0) : 0;
        }
        break;
      }
      case "dFdy": {
        const custom = inputs.derivatives?.dFdy?.[node.id];
        if (custom !== undefined) {
          out = custom;
        } else {
          const sv = getVal(node.src);
          out = Array.isArray(sv) ? sv.map(() => 0) : 0;
        }
        break;
      }
      case "linearToSrgb": {
        const sv = getVal(node.src);
        out =
          sv.length === 4
            ? [linearToSrgbScalar(sv[0]), linearToSrgbScalar(sv[1]), linearToSrgbScalar(sv[2]), sv[3]]
            : [linearToSrgbScalar(sv[0]), linearToSrgbScalar(sv[1]), linearToSrgbScalar(sv[2])];
        break;
      }
      case "srgbToLinear": {
        const sv = getVal(node.src);
        out =
          sv.length === 4
            ? [srgbToLinearScalar(sv[0]), srgbToLinearScalar(sv[1]), srgbToLinearScalar(sv[2]), sv[3]]
            : [srgbToLinearScalar(sv[0]), srgbToLinearScalar(sv[1]), srgbToLinearScalar(sv[2])];
        break;
      }
      case "lt":
        out = getVal(node.lhs) < getVal(node.rhs);
        break;
      case "le":
        out = getVal(node.lhs) <= getVal(node.rhs);
        break;
      case "gt":
        out = getVal(node.lhs) > getVal(node.rhs);
        break;
      case "ge":
        out = getVal(node.lhs) >= getVal(node.rhs);
        break;
      case "eq":
        out = getVal(node.lhs) === getVal(node.rhs);
        break;
      case "ifElse":
        out = getVal(node.cond) ? getVal(node.thenVal) : getVal(node.elseVal);
        break;
      case "callFunction": {
        const fn = fnMap.get(node.fnName);
        const fnById = new Map(fn.bodyNodes.map((n) => [n.id, n]));
        const fnParams = {};
        for (let i = 0; i < fn.params.length; i += 1) {
          fnParams[fn.params[i].name] = getVal(node.args[i]);
        }
        const fnVals = evalNodeListCpu(
          fn.bodyNodes,
          fnTopoOrders.get(fn.name),
          fnById,
          fnMap,
          fnTopoOrders,
          { params: fnParams },
          inputs,
        );
        out = fnVals.get(fn.returnNodeId);
        break;
      }
      case "forLoop": {
        const fn = fnMap.get(node.stepFn);
        const fnById = new Map(fn.bodyNodes.map((n) => [n.id, n]));
        const fnTopo = fnTopoOrders.get(fn.name);
        let acc = getVal(node.init);
        const hasExtra = node.extraArg !== undefined && node.extraArg !== null;
        const extra = hasExtra ? getVal(node.extraArg) : undefined;
        for (let i = 0; i < node.iterations; i += 1) {
          const fnParams = {
            [fn.params[0].name]: acc,
            [fn.params[1].name]: i,
          };
          if (hasExtra) fnParams[fn.params[2].name] = extra;
          const fnVals = evalNodeListCpu(
            fn.bodyNodes,
            fnTopo,
            fnById,
            fnMap,
            fnTopoOrders,
            { params: fnParams },
            inputs,
          );
          acc = fnVals.get(fn.returnNodeId);
        }
        out = acc;
        break;
      }
    }
    vals.set(id, out);
  }
  return vals;
}

export function evaluateNodeGraphCpu(graphOrJson, inputs = {}, options = {}) {
  const graph = normalizeGraphInput(graphOrJson);
  const validation = validateNodeGraph(graph, options.limits);
  if (!validation.ok) {
    return {
      ok: false,
      code: validation.errors[0]?.code || "NODE_GRAPH_INVALID",
      errors: validation.errors,
      irDigest: validation.graphDigest,
    };
  }
  const byId = new Map(graph.nodes.map((n) => [n.id, n]));
  const fnMap = new Map(graph.functions.map((f) => [f.name, f]));
  const vals = evalNodeListCpu(
    graph.nodes,
    validation.topoOrder,
    byId,
    fnMap,
    validation.fnTopoOrders,
    { params: {} },
    inputs,
  );

  const hooks = {};
  for (const h of graph.hooks) {
    hooks[h.slot] = vals.get(h.nodeId);
  }
  const outputs = {};
  for (const o of graph.outputs) {
    outputs[o.name] = vals.get(o.nodeId);
  }
  const nodeValues = {};
  for (const [k, v] of vals.entries()) {
    nodeValues[k] = v;
  }

  return {
    ok: true,
    code: "OK",
    hooks,
    outputs,
    nodeValues,
    irDigest: validation.graphDigest,
  };
}

export function compareBackendOutputs(reference, candidate, tolerance = 1e-4) {
  let maxAbsError = 0;
  const mismatches = [];

  function walk(path, a, b) {
    if (typeof a === "number" && typeof b === "number") {
      const err = Math.abs(a - b);
      if (err > maxAbsError) maxAbsError = err;
      if (!Number.isFinite(err) || err > tolerance) {
        mismatches.push({ path, expected: a, actual: b, absError: err });
      }
      return;
    }
    if (typeof a === "boolean" && typeof b === "boolean") {
      if (a !== b) mismatches.push({ path, expected: a, actual: b, absError: 1 });
      return;
    }
    if (Array.isArray(a) && Array.isArray(b)) {
      if (a.length !== b.length) {
        mismatches.push({ path, expected: `len:${a.length}`, actual: `len:${b.length}`, absError: Infinity });
        return;
      }
      for (let i = 0; i < a.length; i += 1) {
        walk(`${path}[${i}]`, a[i], b[i]);
      }
      return;
    }
    if (a && b && typeof a === "object" && typeof b === "object") {
      const keys = new Set([...Object.keys(a), ...Object.keys(b)]);
      for (const k of keys) {
        walk(path ? `${path}.${k}` : k, a[k], b[k]);
      }
      return;
    }
    if (!Object.is(a, b)) {
      mismatches.push({ path, expected: a, actual: b, absError: Infinity });
    }
  }

  walk("", reference, candidate);
  return {
    ok: mismatches.length === 0,
    maxAbsError,
    tolerance,
    mismatches,
  };
}

// -----------------------------------------------------------------------------
// 6. Structural Pipeline Variant Cache (SWB6-042)
// -----------------------------------------------------------------------------

function normalizePipelineDescriptor(desc) {
  if (!desc || typeof desc !== "object") {
    throw new Error("Pipeline descriptor must be an object");
  }
  return {
    irDigest: String(desc.irDigest ?? ""),
    bindingLayoutDigest: String(desc.bindingLayoutDigest ?? ""),
    attachmentFormats: Array.isArray(desc.attachmentFormats)
      ? desc.attachmentFormats.map((f) =>
          typeof f === "object" && f !== null ? { ...f } : String(f),
        )
      : [],
    sampleCount: Number(desc.sampleCount ?? 1),
    specialization:
      desc.specialization && typeof desc.specialization === "object"
        ? JSON.parse(canonicalStringify(desc.specialization))
        : {},
    deviceGeneration: Number(desc.deviceGeneration ?? 1),
  };
}

export class PipelineVariantCache {
  constructor(options = {}) {
    this.activeGeneration = options.activeGeneration ?? 1;
    this.maxEntries = options.maxEntries ?? 512;
    this.shortHashLength = options.shortHashLength ?? 8;
    this._shortHashFn =
      typeof options.shortHashFn === "function"
        ? options.shortHashFn
        : (normDesc) => sha256HexSync(canonicalStringify(normDesc)).slice(0, this.shortHashLength);
    this._buckets = new Map();
    this._order = [];
    this._nextEntryId = 1;
    this._stats = {
      hits: 0,
      misses: 0,
      evictions: 0,
      staleGenerationMisses: 0,
      shortHashCollisionRejections: 0,
      entryCount: 0,
    };
  }

  computeShortHash(descriptor) {
    const norm = normalizePipelineDescriptor(descriptor);
    return String(this._shortHashFn(norm));
  }

  get(descriptor) {
    const norm = normalizePipelineDescriptor(descriptor);
    if (norm.deviceGeneration !== this.activeGeneration) {
      this._stats.misses += 1;
      this._stats.staleGenerationMisses += 1;
      return null;
    }
    const shortHash = String(this._shortHashFn(norm));
    const bucket = this._buckets.get(shortHash);
    if (!bucket || bucket.length === 0) {
      this._stats.misses += 1;
      return null;
    }

    let sawCollision = false;
    for (let i = 0; i < bucket.length; i += 1) {
      const entry = bucket[i];
      if (deepStructEqual(entry.descriptor, norm)) {
        this._stats.hits += 1;
        // Refresh LRU order.
        const ordIdx = this._order.indexOf(entry.entryId);
        if (ordIdx >= 0) {
          this._order.splice(ordIdx, 1);
          this._order.push(entry.entryId);
        }
        return entry;
      }
      sawCollision = true;
    }

    if (sawCollision) {
      this._stats.shortHashCollisionRejections += 1;
    }
    this._stats.misses += 1;
    return null;
  }

  set(descriptor, pipeline) {
    const norm = normalizePipelineDescriptor(descriptor);
    if (norm.deviceGeneration !== this.activeGeneration) {
      return {
        ok: false,
        code: "STALE_GENERATION",
        expectedGeneration: this.activeGeneration,
        actualGeneration: norm.deviceGeneration,
      };
    }
    const shortHash = String(this._shortHashFn(norm));
    let bucket = this._buckets.get(shortHash);
    if (!bucket) {
      bucket = [];
      this._buckets.set(shortHash, bucket);
    }

    for (let i = 0; i < bucket.length; i += 1) {
      if (deepStructEqual(bucket[i].descriptor, norm)) {
        bucket[i].pipeline = pipeline;
        return bucket[i];
      }
    }

    // Evict oldest entry if at capacity.
    while (this._stats.entryCount >= this.maxEntries && this._order.length > 0) {
      const oldestId = this._order.shift();
      this._evictById(oldestId);
    }

    const entry = {
      entryId: this._nextEntryId++,
      shortHash,
      descriptor: norm,
      pipeline,
    };
    bucket.push(entry);
    this._order.push(entry.entryId);
    this._stats.entryCount += 1;
    return entry;
  }

  getOrCreate(descriptor, createFn) {
    const norm = normalizePipelineDescriptor(descriptor);
    const existing = this.get(norm);
    if (existing) {
      return { hit: true, entry: existing, pipeline: existing.pipeline };
    }
    const pipeline = createFn(norm);
    const entry = this.set(norm, pipeline);
    return { hit: false, entry, pipeline };
  }

  _evictById(entryId) {
    for (const [hash, bucket] of this._buckets.entries()) {
      const idx = bucket.findIndex((e) => e.entryId === entryId);
      if (idx >= 0) {
        bucket.splice(idx, 1);
        if (bucket.length === 0) this._buckets.delete(hash);
        this._stats.entryCount -= 1;
        this._stats.evictions += 1;
        return true;
      }
    }
    return false;
  }

  setDeviceGeneration(newGeneration) {
    if (!Number.isInteger(newGeneration) || newGeneration < this.activeGeneration) {
      throw new Error(`Device generation must increase monotonically (${newGeneration} < ${this.activeGeneration})`);
    }
    if (newGeneration === this.activeGeneration) return 0;
    this.activeGeneration = newGeneration;
    let evicted = 0;
    for (const [hash, bucket] of this._buckets.entries()) {
      const kept = bucket.filter((e) => e.descriptor.deviceGeneration === newGeneration);
      evicted += bucket.length - kept.length;
      if (kept.length === 0) this._buckets.delete(hash);
      else this._buckets.set(hash, kept);
    }
    this._order = this._order.filter((id) => {
      for (const bucket of this._buckets.values()) {
        if (bucket.some((e) => e.entryId === id)) return true;
      }
      return false;
    });
    this._stats.entryCount -= evicted;
    this._stats.evictions += evicted;
    return evicted;
  }

  clear() {
    this._stats.evictions += this._stats.entryCount;
    this._buckets.clear();
    this._order = [];
    this._stats.entryCount = 0;
  }

  getStats() {
    return {
      activeGeneration: this.activeGeneration,
      ...this._stats,
    };
  }
}

// -----------------------------------------------------------------------------
// 7. Non-Blocking Parallel Shader Compiler (SWB6-043)
// -----------------------------------------------------------------------------

const GL_COMPILE_STATUS = 0x8b81;
const GL_LINK_STATUS = 0x8b82;
const GL_COMPLETION_STATUS_KHR = 0x91b1;

function nowMs() {
  if (typeof performance !== "undefined" && typeof performance.now === "function") {
    return performance.now();
  }
  return Date.now();
}

function defaultScheduleFrame(cb) {
  if (typeof requestAnimationFrame === "function") {
    return requestAnimationFrame(() => cb());
  }
  return setTimeout(() => cb(), 0);
}

export function createInstrumentedWebGL2CompilerProxy(gl) {
  const telemetry = {
    compileShaderCalls: 0,
    linkProgramCalls: 0,
    completionStatusPolls: 0,
    syncCompilePollCount: 0,
    syncLinkPollCount: 0,
    violations: [],
    callLog: [],
  };
  const pendingPrograms = new WeakSet();
  const pendingShaders = new WeakSet();
  const completedPrograms = new WeakSet();
  const completedShaders = new WeakSet();

  const proxy = new Proxy(gl, {
    get(target, prop, receiver) {
      if (prop === "__compilerTelemetry") return telemetry;
      const orig = Reflect.get(target, prop, receiver);
      if (typeof orig !== "function") return orig;
      if (prop === "compileShader") {
        return function (shader) {
          telemetry.compileShaderCalls += 1;
          pendingShaders.add(shader);
          completedShaders.delete(shader);
          telemetry.callLog.push({ op: "compileShader", t: nowMs() });
          return orig.call(target, shader);
        };
      }
      if (prop === "linkProgram") {
        return function (program) {
          telemetry.linkProgramCalls += 1;
          pendingPrograms.add(program);
          completedPrograms.delete(program);
          telemetry.callLog.push({ op: "linkProgram", t: nowMs() });
          return orig.call(target, program);
        };
      }
      if (prop === "getShaderParameter") {
        return function (shader, pname) {
          const val = orig.call(target, shader, pname);
          if (pname === GL_COMPLETION_STATUS_KHR) {
            telemetry.completionStatusPolls += 1;
            if (val === true) completedShaders.add(shader);
            telemetry.callLog.push({ op: "getShaderParameter(COMPLETION_STATUS_KHR)", val, t: nowMs() });
          } else if (pname === GL_COMPILE_STATUS) {
            if (pendingShaders.has(shader) && !completedShaders.has(shader)) {
              telemetry.syncCompilePollCount += 1;
              telemetry.violations.push({
                code: "SYNC_STATUS_POLL_VIOLATION",
                op: "getShaderParameter(COMPILE_STATUS)",
                message: "Synchronous COMPILE_STATUS queried before COMPLETION_STATUS_KHR became true",
              });
            }
            telemetry.callLog.push({ op: "getShaderParameter(COMPILE_STATUS)", val, t: nowMs() });
          }
          return val;
        };
      }
      if (prop === "getProgramParameter") {
        return function (program, pname) {
          const val = orig.call(target, program, pname);
          if (pname === GL_COMPLETION_STATUS_KHR) {
            telemetry.completionStatusPolls += 1;
            if (val === true) completedPrograms.add(program);
            telemetry.callLog.push({ op: "getProgramParameter(COMPLETION_STATUS_KHR)", val, t: nowMs() });
          } else if (pname === GL_LINK_STATUS) {
            if (pendingPrograms.has(program) && !completedPrograms.has(program)) {
              telemetry.syncLinkPollCount += 1;
              telemetry.violations.push({
                code: "SYNC_STATUS_POLL_VIOLATION",
                op: "getProgramParameter(LINK_STATUS)",
                message: "Synchronous LINK_STATUS queried before COMPLETION_STATUS_KHR became true",
              });
            }
            telemetry.callLog.push({ op: "getProgramParameter(LINK_STATUS)", val, t: nowMs() });
          }
          return val;
        };
      }
      return orig.bind(target);
    },
  });

  return { gl: proxy, telemetry };
}

export class AsyncShaderCompiler {
  constructor(options = {}) {
    this.backend = options.backend || (options.device ? "webgpu" : "webgl2");
    this.device = options.device || null;
    this.gl = options.gl || null;
    this.frameBudgetMs = options.frameBudgetMs ?? 12.0;
    this.maxSubmitsPerFrame = options.maxSubmitsPerFrame ?? 8;
    this.maxPollFrames = options.maxPollFrames ?? 600;
    this.scheduleFrame = options.scheduleFrame || defaultScheduleFrame;
    this._khrParallel =
      this.gl && typeof this.gl.getExtension === "function"
        ? this.gl.getExtension("KHR_parallel_shader_compile")
        : null;
    this._metrics = {
      totalSubmitted: 0,
      totalCompiled: 0,
      totalFailed: 0,
      frameTicks: 0,
      maxMainThreadTaskMs: 0,
      syncLinkPollCount: 0,
      syncCompilePollCount: 0,
      completionStatusPolls: 0,
      parallelBatches: 0,
      callLog: [],
    };
  }

  _recordTaskDuration(ms) {
    if (ms > this._metrics.maxMainThreadTaskMs) {
      this._metrics.maxMainThreadTaskMs = ms;
    }
  }

  async warmupVariants(variants = []) {
    if (!Array.isArray(variants) || variants.length === 0) {
      return { ok: true, results: [], metrics: this.getMetrics() };
    }
    this._metrics.parallelBatches += 1;
    if (this.backend === "webgpu") {
      return this._warmupWebGPU(variants);
    }
    return this._warmupWebGL2(variants);
  }

  async _warmupWebGPU(variants) {
    if (!this.device || typeof this.device.createRenderPipelineAsync !== "function") {
      return {
        ok: false,
        code: "ASYNC_PIPELINE_UNAVAILABLE",
        results: [],
        metrics: this.getMetrics(),
      };
    }

    const promises = [];
    let idx = 0;

    // Schedule pipeline creation across animation frames to keep main-thread tasks under budget.
    while (idx < variants.length) {
      await new Promise((resolve) => this.scheduleFrame(resolve));
      this._metrics.frameTicks += 1;
      const sliceStart = nowMs();
      let launched = 0;
      while (idx < variants.length && launched < this.maxSubmitsPerFrame) {
        const v = variants[idx];
        idx += 1;
        launched += 1;
        this._metrics.totalSubmitted += 1;
        this._metrics.callLog.push({
          op: "createRenderPipelineAsync",
          id: v.id || idx,
          t: nowMs(),
        });
        const p = Promise.resolve()
          .then(() =>
            v.compute
              ? this.device.createComputePipelineAsync(v.descriptor)
              : this.device.createRenderPipelineAsync(v.descriptor),
          )
          .then((pipeline) => {
            this._metrics.totalCompiled += 1;
            return { ok: true, id: v.id || idx, pipeline };
          })
          .catch((err) => {
            this._metrics.totalFailed += 1;
            return { ok: false, id: v.id || idx, error: String(err?.message || err) };
          });
        promises.push(p);
        if (nowMs() - sliceStart >= this.frameBudgetMs) break;
      }
      this._recordTaskDuration(nowMs() - sliceStart);
    }

    const results = await Promise.all(promises);
    return {
      ok: results.every((r) => r.ok),
      results,
      metrics: this.getMetrics(),
    };
  }

  async _warmupWebGL2(variants) {
    const gl = this.gl;
    if (!gl) {
      return {
        ok: false,
        code: "WEBGL2_CONTEXT_UNAVAILABLE",
        results: [],
        metrics: this.getMetrics(),
      };
    }

    const completionEnum = this._khrParallel?.COMPLETION_STATUS_KHR ?? GL_COMPLETION_STATUS_KHR;
    const hasParallelExt = Boolean(this._khrParallel);
    const pending = [];
    const results = new Array(variants.length);
    let submitIdx = 0;

    // Phase 1: Submit shaders & programs asynchronously across animation frames (ZERO sync LINK_STATUS reads).
    while (submitIdx < variants.length) {
      await new Promise((resolve) => this.scheduleFrame(resolve));
      this._metrics.frameTicks += 1;
      const sliceStart = nowMs();
      let launched = 0;
      while (submitIdx < variants.length && launched < this.maxSubmitsPerFrame) {
        const i = submitIdx;
        const v = variants[i];
        submitIdx += 1;
        launched += 1;
        this._metrics.totalSubmitted += 1;

        const vs = gl.createShader(gl.VERTEX_SHADER ?? 0x8b31);
        gl.shaderSource(vs, v.vertexSource || "");
        gl.compileShader(vs);

        const fs = gl.createShader(gl.FRAGMENT_SHADER ?? 0x8b30);
        gl.shaderSource(fs, v.fragmentSource || "");
        gl.compileShader(fs);

        const program = gl.createProgram();
        gl.attachShader(program, vs);
        gl.attachShader(program, fs);
        gl.linkProgram(program);

        this._metrics.callLog.push({ op: "linkProgram", id: v.id || i, t: nowMs() });
        pending.push({ index: i, id: v.id || i, vs, fs, program, framesWaited: 0 });
        if (nowMs() - sliceStart >= this.frameBudgetMs) break;
      }
      this._recordTaskDuration(nowMs() - sliceStart);
    }

    // Phase 2: Non-blocking frame-paced polling of COMPLETION_STATUS_KHR before reading LINK_STATUS.
    let guardFrames = 0;
    while (pending.length > 0 && guardFrames < this.maxPollFrames) {
      await new Promise((resolve) => this.scheduleFrame(resolve));
      this._metrics.frameTicks += 1;
      guardFrames += 1;
      const sliceStart = nowMs();

      for (let i = pending.length - 1; i >= 0; i -= 1) {
        const job = pending[i];
        job.framesWaited += 1;
        let ready = false;
        if (hasParallelExt) {
          this._metrics.completionStatusPolls += 1;
          ready = Boolean(gl.getProgramParameter(job.program, completionEnum));
        } else {
          // Without KHR_parallel_shader_compile, still yield at least one frame before final check.
          ready = job.framesWaited >= 2;
        }
        if (ready) {
          const linked = Boolean(gl.getProgramParameter(job.program, gl.LINK_STATUS ?? GL_LINK_STATUS));
          if (typeof gl.deleteShader === "function") {
            gl.deleteShader(job.vs);
            gl.deleteShader(job.fs);
          }
          if (linked) {
            this._metrics.totalCompiled += 1;
            results[job.index] = { ok: true, id: job.id, program: job.program };
          } else {
            this._metrics.totalFailed += 1;
            const infoLog =
              typeof gl.getProgramInfoLog === "function" ? gl.getProgramInfoLog(job.program) : "";
            results[job.index] = { ok: false, id: job.id, error: infoLog || "Program link failed" };
          }
          pending.splice(i, 1);
        }
        if (nowMs() - sliceStart >= this.frameBudgetMs) break;
      }
      this._recordTaskDuration(nowMs() - sliceStart);
    }

    for (const leftover of pending) {
      this._metrics.totalFailed += 1;
      results[leftover.index] = { ok: false, id: leftover.id, error: "Async shader warmup timed out" };
    }

    // Synchronize telemetry if running through an instrumented GL proxy.
    if (gl.__compilerTelemetry) {
      this._metrics.syncLinkPollCount = gl.__compilerTelemetry.syncLinkPollCount;
      this._metrics.syncCompilePollCount = gl.__compilerTelemetry.syncCompilePollCount;
    }

    return {
      ok: results.every((r) => r && r.ok),
      results,
      metrics: this.getMetrics(),
    };
  }

  getMetrics() {
    const extTel = this.gl?.__compilerTelemetry;
    return {
      backend: this.backend,
      frameBudgetMs: this.frameBudgetMs,
      hasParallelExtension: Boolean(this._khrParallel),
      ...this._metrics,
      syncLinkPollCount: extTel ? extTel.syncLinkPollCount : this._metrics.syncLinkPollCount,
      syncCompilePollCount: extTel ? extTel.syncCompilePollCount : this._metrics.syncCompilePollCount,
      violations: extTel ? extTel.violations.slice() : [],
    };
  }

  auditWarmupMetrics(options = {}) {
    const budget = options.frameBudgetMs ?? this.frameBudgetMs;
    const m = this.getMetrics();
    const failures = [];
    if (m.syncLinkPollCount > 0 || m.syncCompilePollCount > 0) {
      failures.push({
        code: "SYNC_STATUS_POLL_VIOLATION",
        syncLinkPollCount: m.syncLinkPollCount,
        syncCompilePollCount: m.syncCompilePollCount,
        violations: m.violations,
      });
    }
    if (m.maxMainThreadTaskMs > budget) {
      failures.push({
        code: "FRAME_BUDGET_EXCEEDED",
        maxMainThreadTaskMs: m.maxMainThreadTaskMs,
        frameBudgetMs: budget,
      });
    }
    return {
      ok: failures.length === 0,
      maxMainThreadTaskMs: m.maxMainThreadTaskMs,
      frameBudgetMs: budget,
      syncLinkPollCount: m.syncLinkPollCount,
      syncCompilePollCount: m.syncCompilePollCount,
      failures,
    };
  }
}
