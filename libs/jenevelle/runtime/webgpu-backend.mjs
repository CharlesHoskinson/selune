// Jenevelle v6 Retained-Device WebGPU Backend, Honest Adapter Qualification,
// Generation-Fenced Device-Loss Recovery, Render-Target Negotiation,
// Cross-Backend Uniform ABI Sentinel Parity, WebGPU Compute Synchronization,
// and Portable WebGL2 Ping-Pong Compute Subset.
// Covers SWB6-030, SWB6-031, SWB6-032, SWB6-033, SWB6-034, SWB6-044, SWB6-045.
// Strict-CSP & offline file:// compatible (pure ESM, zero eval, zero fetch).

import { mat4Identity, sha256HexSync } from "./math.mjs";
import {
  AsyncShaderCompiler,
  PipelineVariantCache,
  ShaderSourceGate,
} from "./shader-node-ir.mjs";

export const ABI_CONSTANTS = Object.freeze({
  SCHEMA_VERSION: "jenevelle-v5-shader-abi/1",
  ABI_DESCRIPTOR_SHA256:
    "3478f4643c87ae2f9eba3875a125a5ab0baf5de8e0557df98bba283381054146",
  ABI_ENDIANNESS: "little",
  VEC4_BYTES: 16,
  PORTABLE_UNIFORM_OFFSET_ALIGNMENT: 256,
  ABSENT_SLOT_SENTINEL: 0xffffffff,
  MATERIAL_UBO_BYTES: 256,
  MATERIAL_UBO_VEC4_COUNT: 16,
  UV_ENTRY_BYTES: 48,
  UV_TABLE_MAX_ENTRIES: 14,
  UV_TABLE_MAX_BYTES: 672,
  UV_TABLE_ALIGNED_DYNAMIC_STRIDE_256: 768,
  LIGHT_HEADER_BYTES: 32,
  LIGHT_HEADER_VEC4_COUNT: 2,
  LIGHT_RECORD_BYTES: 80,
  LIGHT_RECORD_VEC4_COUNT: 5,
  LIGHT_MAX_COUNT: 64,
  LIGHT_FIRST_RECORD_OFFSET: 32,
  LIGHT_FINAL_RECORD_OFFSET: 5072,
  LIGHT_BUFFER_TOTAL_BYTES: 5152,
  JOINT_MAX_COUNT: 256,
  JOINT_MATRIX_BYTES: 64,
  JOINT_PALETTE_BYTES: 16384,
});

// Standard WebGPU bitflag constants (works headless when globals GPUBufferUsage/GPUTextureUsage are absent).
export const GPU_BUFFER_USAGE = Object.freeze({
  MAP_READ: 0x0001,
  MAP_WRITE: 0x0002,
  COPY_SRC: 0x0004,
  COPY_DST: 0x0008,
  INDEX: 0x0010,
  VERTEX: 0x0020,
  UNIFORM: 0x0040,
  STORAGE: 0x0080,
  INDIRECT: 0x0100,
  QUERY_RESOLVE: 0x0200,
});

export const GPU_TEXTURE_USAGE = Object.freeze({
  COPY_SRC: 0x01,
  COPY_DST: 0x02,
  TEXTURE_BINDING: 0x04,
  STORAGE_BINDING: 0x08,
  RENDER_ATTACHMENT: 0x10,
});

export const GPU_MAP_MODE = Object.freeze({
  READ: 0x0001,
  WRITE: 0x0002,
});

export const GPU_SHADER_STAGE = Object.freeze({
  VERTEX: 0x1,
  FRAGMENT: 0x2,
  COMPUTE: 0x4,
});

const CANONICAL_VERTEX_STRIDE_BYTES = 32; // pos(vec3f) + normal(vec3f) + uv(vec2f)
const FRAME_UBO_BYTES = 256;
export const VALID_READBACK_PASSES = new Set(["shadow_depth", "pbr_3d", "post_process"]);
const RECEIPT_EVIDENCE_ADAPTER_SYMBOL = Symbol("jenevelle.receiptEvidenceAdapter");

// Default orthographic projection mapping [-1, 1] Z into WebGPU [0, 1] clip depth.
const DEFAULT_WEBGPU_ORTHO_VP = new Float32Array([
  1, 0, 0, 0,
  0, 1, 0, 0,
  0, 0, 0.5, 0,
  0, 0, 0.5, 1,
]);

const CANONICAL_VERTEX_BUFFER_LAYOUT = Object.freeze([
  Object.freeze({
    arrayStride: CANONICAL_VERTEX_STRIDE_BYTES,
    stepMode: "vertex",
    attributes: Object.freeze([
      Object.freeze({ shaderLocation: 0, offset: 0, format: "float32x3" }),
      Object.freeze({ shaderLocation: 1, offset: 12, format: "float32x3" }),
      Object.freeze({ shaderLocation: 2, offset: 24, format: "float32x2" }),
    ]),
  }),
]);

// -----------------------------------------------------------------------------
// 1. Honest Adapter Qualification & Fallback Ladder (SWB6-030, SWB6-031)
// -----------------------------------------------------------------------------

const SOFTWARE_RENDERER_SUBSTRINGS = Object.freeze([
  "swiftshader",
  "llvmpipe",
  "lavapipe",
  "softpipe",
  "microsoft basic render",
  "basic render driver",
  "swrast",
  "software rasterizer",
  "software renderer",
  "mesa software",
]);

const VIRTUAL_MOCK_SUBSTRINGS = Object.freeze([
  "virtual",
  "mock",
]);

function detectSoftwareRendererToken(text) {
  if (typeof text !== "string" || text.trim().length === 0) return null;
  const low = text.toLowerCase();
  for (let i = 0; i < SOFTWARE_RENDERER_SUBSTRINGS.length; i += 1) {
    const tok = SOFTWARE_RENDERER_SUBSTRINGS[i];
    if (low.includes(tok)) return tok;
  }
  if (/(^|[^a-z0-9])warp([^a-z0-9]|$)/.test(low)) {
    return "warp";
  }
  return null;
}

function detectVirtualMockToken(text) {
  if (typeof text !== "string" || text.trim().length === 0) return null;
  const low = text.toLowerCase();
  for (let i = 0; i < VIRTUAL_MOCK_SUBSTRINGS.length; i += 1) {
    const tok = VIRTUAL_MOCK_SUBSTRINGS[i];
    if (low.includes(tok)) return tok;
  }
  return null;
}

function extractVerbatimAdapterInfo(adapter) {
  if (!adapter || typeof adapter !== "object") return null;
  const raw = adapter.info && typeof adapter.info === "object" ? adapter.info : {};
  const isFallbackAdapter = Boolean(
    raw.isFallbackAdapter === true || adapter.isFallbackAdapter === true,
  );
  const isVirtualMock = Boolean(
    raw.isVirtualMock === true ||
      adapter.isVirtualMock === true ||
      adapter.JENEVELLE_VIRTUAL_MOCK === true ||
      adapter.__isVirtualWebGPUAdapter === true,
  );
  return {
    vendor: typeof raw.vendor === "string" ? raw.vendor : "",
    architecture: typeof raw.architecture === "string" ? raw.architecture : "",
    device: typeof raw.device === "string" ? raw.device : "",
    description: typeof raw.description === "string" ? raw.description : "",
    isFallbackAdapter,
    isVirtualMock,
  };
}

export function classifyWebGPUAdapter(adapter) {
  if (!adapter || typeof adapter !== "object") {
    return {
      adapterClass: "unavailable",
      isHardware: false,
      qualifiedHardware: false,
      isFallbackAdapter: false,
      isVirtualMock: false,
      matchedToken: null,
      info: null,
      reason: "ADAPTER_UNAVAILABLE",
    };
  }
  const info = extractVerbatimAdapterInfo(adapter);
  const fields = [info.vendor, info.architecture, info.device, info.description];
  let matchedSoftwareToken = null;
  for (let i = 0; i < fields.length; i += 1) {
    const tok = detectSoftwareRendererToken(fields[i]);
    if (tok) {
      matchedSoftwareToken = tok;
      break;
    }
  }
  let matchedVirtualToken = null;
  for (let i = 0; i < fields.length; i += 1) {
    const tok = detectVirtualMockToken(fields[i]);
    if (tok) {
      matchedVirtualToken = tok;
      break;
    }
  }
  if (info.isFallbackAdapter) {
    return {
      adapterClass: "software_fallback",
      isHardware: false,
      qualifiedHardware: false,
      isFallbackAdapter: true,
      isVirtualMock: info.isVirtualMock,
      matchedToken: matchedSoftwareToken || "isFallbackAdapter",
      info,
      reason: "ADAPTER_IS_FALLBACK",
    };
  }
  if (matchedSoftwareToken) {
    return {
      adapterClass: "software_fallback",
      isHardware: false,
      qualifiedHardware: false,
      isFallbackAdapter: false,
      isVirtualMock: info.isVirtualMock,
      matchedToken: matchedSoftwareToken,
      info,
      reason: "SOFTWARE_ADAPTER_DETECTED",
    };
  }
  if (info.isVirtualMock || matchedVirtualToken) {
    return {
      adapterClass: "virtual_mock",
      isHardware: false,
      qualifiedHardware: false,
      isFallbackAdapter: false,
      isVirtualMock: true,
      matchedToken: matchedVirtualToken || "isVirtualMock",
      info,
      reason: "VIRTUAL_MOCK_ADAPTER",
    };
  }
  // Reject plain spoofed JS objects that lack real GPUAdapter features/requestDevice
  // unless explicitly verified as a receipt or native GPUAdapter/GPUAdapterInfo.
  const isVerifiedReceiptAdapter = adapter[RECEIPT_EVIDENCE_ADAPTER_SYMBOL] === true;
  const hasRealAdapterSurface =
    typeof adapter.requestDevice === "function" &&
    adapter.features != null &&
    typeof adapter.features === "object" &&
    typeof adapter.features.has === "function";
  const isNativeGpuAdapter =
    typeof globalThis.GPUAdapter === "function"
      ? adapter instanceof globalThis.GPUAdapter
      : hasRealAdapterSurface &&
        Object.getPrototypeOf(adapter) !== Object.prototype &&
        Object.getPrototypeOf(adapter) !== null;
  const isNativeAdapterInfoWrapper =
    typeof globalThis.GPUAdapterInfo === "function" &&
    adapter.info instanceof globalThis.GPUAdapterInfo;
  const isExplicitlyMarkedNative = adapter.__isNativeGPUAdapter === true;
  const hasNonEmptyIdentity = fields.some((f) => typeof f === "string" && f.trim().length > 0);
  const hasValidHardwareShape =
    hasNonEmptyIdentity &&
    (isVerifiedReceiptAdapter ||
      isNativeGpuAdapter ||
      isNativeAdapterInfoWrapper ||
      (isExplicitlyMarkedNative && hasRealAdapterSurface));
  if (!hasValidHardwareShape) {
    return {
      adapterClass: "virtual_mock",
      isHardware: false,
      qualifiedHardware: false,
      isFallbackAdapter: false,
      isVirtualMock: true,
      matchedToken: hasNonEmptyIdentity ? "unverified_plain_object" : "empty_adapter_info",
      info,
      reason: "VIRTUAL_MOCK_ADAPTER",
    };
  }
  return {
    adapterClass: "hardware_webgpu",
    isHardware: true,
    qualifiedHardware: true,
    isFallbackAdapter: false,
    isVirtualMock: false,
    matchedToken: null,
    info,
    reason: "QUALIFIED_HARDWARE_WEBGPU",
  };
}

export function verifyHardwareQualificationEvidence(receipt) {
  if (!receipt || typeof receipt !== "object") {
    return { ok: false, code: "INVALID_RECEIPT", reason: "Receipt must be an object" };
  }
  const syntheticAdapter = {
    [RECEIPT_EVIDENCE_ADAPTER_SYMBOL]: true,
    info: receipt.adapterInfo || receipt.info || {},
    isFallbackAdapter: Boolean(
      receipt.isFallbackAdapter || receipt.adapterInfo?.isFallbackAdapter || receipt.info?.isFallbackAdapter,
    ),
    isVirtualMock: Boolean(
      receipt.isVirtualMock || receipt.adapterInfo?.isVirtualMock || receipt.info?.isVirtualMock,
    ),
  };
  const cls = classifyWebGPUAdapter(syntheticAdapter);
  if (receipt.claimedAdapterClass === "hardware_webgpu" || receipt.adapterClass === "hardware_webgpu") {
    if (cls.adapterClass !== "hardware_webgpu") {
      return {
        ok: false,
        code: "SPOOFED_HARDWARE_ADAPTER_CLAIM",
        actualClass: cls.adapterClass,
        matchedToken: cls.matchedToken,
        reason: `Non-hardware adapter (${cls.adapterClass}:${cls.matchedToken || "fallback"}) cannot be submitted as hardware_webgpu`,
      };
    }
  }
  if (cls.adapterClass !== "hardware_webgpu") {
    return {
      ok: false,
      code: "NON_HARDWARE_ADAPTER",
      actualClass: cls.adapterClass,
      matchedToken: cls.matchedToken,
      reason: `Adapter classified as ${cls.adapterClass}, not qualified hardware_webgpu`,
    };
  }
  return { ok: true, code: "OK", adapterClass: "hardware_webgpu", isHardware: true, info: cls.info };
}

export function classifyWebGL2Context(gl) {
  if (!gl || typeof gl !== "object") {
    return {
      adapterClass: "unavailable",
      isHardware: false,
      qualifiedHardware: false,
      renderer: "",
      vendor: "",
    };
  }
  let renderer = "";
  let vendor = "";
  try {
    const ext =
      typeof gl.getExtension === "function"
        ? gl.getExtension("WEBGL_debug_renderer_info")
        : null;
    if (ext && typeof gl.getParameter === "function") {
      renderer = String(gl.getParameter(ext.UNMASKED_RENDERER_WEBGL) || "");
      vendor = String(gl.getParameter(ext.UNMASKED_VENDOR_WEBGL) || "");
    } else if (typeof gl.getParameter === "function") {
      renderer = String(gl.getParameter(gl.RENDERER ?? 0x1f01) || "");
      vendor = String(gl.getParameter(gl.VENDOR ?? 0x1f00) || "");
    }
  } catch (_) {
    // Ignore restricted parameter reads.
  }
  const hasVirtualMarker =
    gl.isVirtualMock === true ||
    gl.JENEVELLE_VIRTUAL_MOCK === true ||
    gl.__isVirtualWebGL2Context === true;
  const virtualToken =
    detectVirtualMockToken(renderer) || detectVirtualMockToken(vendor);
  const isNativeWebGL2 =
    typeof globalThis.WebGL2RenderingContext === "function"
      ? gl instanceof globalThis.WebGL2RenderingContext
      : Object.getPrototypeOf(gl) !== Object.prototype &&
        Object.getPrototypeOf(gl) !== null;
  if (hasVirtualMarker || virtualToken || !isNativeWebGL2) {
    return {
      adapterClass: "virtual_mock",
      isHardware: false,
      qualifiedHardware: false,
      isVirtualMock: true,
      matchedToken: virtualToken || (hasVirtualMarker ? "isVirtualMock" : "unverified_plain_object"),
      vendor,
      renderer,
    };
  }
  const swToken =
    detectSoftwareRendererToken(renderer) || detectSoftwareRendererToken(vendor);
  return {
    adapterClass: swToken ? "software_webgl2" : "hardware_webgl2",
    isHardware: !swToken,
    qualifiedHardware: !swToken,
    isVirtualMock: false,
    matchedToken: swToken,
    renderer,
    vendor,
  };
}

export async function selectQualifiedBackend({
  canvas = null,
  preferWebGPU = true,
  allowSoftwareWebGPU = false,
  webgpuFactory = null,
  webgl2Factory = null,
  staticCheckpointFactory = null,
  requiredFeatures = [],
  requiredLimits = undefined,
  generation = 1,
} = {}) {
  const attempts = [];
  let lastFailureReason = null;

  // Step 1: WebGPU qualification and retained GPUDevice acquisition.
  if (preferWebGPU) {
    const gpuApi =
      webgpuFactory && typeof webgpuFactory.requestAdapter === "function"
        ? webgpuFactory
        : typeof navigator !== "undefined" && navigator.gpu
          ? navigator.gpu
          : null;

    if (!gpuApi) {
      lastFailureReason = "WEBGPU_API_UNAVAILABLE";
      attempts.push({ backend: "webgpu", ok: false, reason: lastFailureReason });
    } else {
      let adapter = null;
      try {
        adapter = await gpuApi.requestAdapter({ powerPreference: "high-performance" });
        if (!adapter && allowSoftwareWebGPU) {
          adapter = await gpuApi.requestAdapter({ forceFallbackAdapter: true });
        }
      } catch (err) {
        lastFailureReason = "WEBGPU_REQUEST_ADAPTER_THREW";
        attempts.push({
          backend: "webgpu",
          ok: false,
          reason: lastFailureReason,
          error: String(err?.message || err),
        });
      }

      if (!adapter && !lastFailureReason) {
        lastFailureReason = "WEBGPU_ADAPTER_NULL";
        attempts.push({ backend: "webgpu", ok: false, reason: lastFailureReason });
      } else if (adapter) {
        const cls = classifyWebGPUAdapter(adapter);
        if (cls.adapterClass === "software_fallback" && !allowSoftwareWebGPU) {
          lastFailureReason = "WEBGPU_SOFTWARE_ADAPTER_REJECTED";
          attempts.push({
            backend: "webgpu",
            ok: false,
            adapterClass: cls.adapterClass,
            matchedToken: cls.matchedToken,
            info: cls.info,
            reason: lastFailureReason,
          });
        } else {
          // Request and RETAIN the actual GPUDevice (never probe-and-destroy!).
          let device = null;
          try {
            const deviceDesc = {};
            if (Array.isArray(requiredFeatures) && requiredFeatures.length > 0) {
              deviceDesc.requiredFeatures = requiredFeatures;
            }
            if (requiredLimits && typeof requiredLimits === "object") {
              deviceDesc.requiredLimits = requiredLimits;
            }
            if (webgpuFactory && typeof webgpuFactory.requestDevice === "function") {
              device = await webgpuFactory.requestDevice(adapter, deviceDesc);
            } else {
              device = await adapter.requestDevice(deviceDesc);
            }
          } catch (err) {
            lastFailureReason = "WEBGPU_REQUEST_DEVICE_FAILED";
            attempts.push({
              backend: "webgpu",
              ok: false,
              adapterClass: cls.adapterClass,
              info: cls.info,
              reason: lastFailureReason,
              error: String(err?.message || err),
            });
          }

          if (!device) {
            if (!lastFailureReason) {
              lastFailureReason = "WEBGPU_REQUEST_DEVICE_NULL";
              attempts.push({
                backend: "webgpu",
                ok: false,
                adapterClass: cls.adapterClass,
                info: cls.info,
                reason: lastFailureReason,
              });
            }
          } else {
            let context = null;
            if (canvas && typeof canvas.getContext === "function") {
              try {
                context = canvas.getContext("webgpu");
                if (context && typeof context.configure === "function") {
                  const preferredFormat =
                    typeof gpuApi.getPreferredCanvasFormat === "function"
                      ? gpuApi.getPreferredCanvasFormat()
                      : "bgra8unorm";
                  context.configure({
                    device,
                    format: preferredFormat,
                    alphaMode: "opaque",
                  });
                }
              } catch (_) {
                context = null;
              }
            }
            attempts.push({
              backend: "webgpu",
              ok: true,
              adapterClass: cls.adapterClass,
              info: cls.info,
              reason: cls.reason,
            });
            return {
              ok: true,
              backend: "webgpu",
              adapterClass: cls.adapterClass,
              isHardware: cls.isHardware,
              qualifiedHardware: cls.qualifiedHardware,
              fallbackReason: null,
              generation,
              adapter,
              device,
              deviceRetained: true,
              context,
              adapterInfo: cls.info,
              attempts,
            };
          }
        }
      }
    }
  } else {
    lastFailureReason = "WEBGPU_DISABLED_BY_CONFIG";
    attempts.push({ backend: "webgpu", ok: false, reason: lastFailureReason });
  }

  // Step 2: Qualified WebGL2 fallback.
  let gl = null;
  let webgl2Err = null;
  try {
    if (typeof webgl2Factory === "function") {
      gl = await webgl2Factory(canvas);
    } else if (canvas && typeof canvas.getContext === "function") {
      gl = canvas.getContext("webgl2", {
        antialias: false,
        alpha: false,
        depth: true,
        powerPreference: "high-performance",
      });
    }
  } catch (err) {
    webgl2Err = String(err?.message || err);
  }

  if (gl) {
    const glCls = classifyWebGL2Context(gl);
    attempts.push({
      backend: "webgl2",
      ok: true,
      adapterClass: glCls.adapterClass,
      renderer: glCls.renderer,
      vendor: glCls.vendor,
    });
    return {
      ok: true,
      backend: "webgl2",
      adapterClass: glCls.adapterClass,
      isHardware: Boolean(glCls.isHardware),
      qualifiedHardware: glCls.qualifiedHardware,
      fallbackReason: lastFailureReason || "WEBGPU_FALLBACK_TO_WEBGL2",
      generation,
      adapter: null,
      device: null,
      deviceRetained: false,
      context: gl,
      gl,
      adapterInfo: {
        vendor: glCls.vendor,
        architecture: "",
        device: glCls.renderer,
        description: glCls.renderer,
        isFallbackAdapter: !glCls.qualifiedHardware,
        isVirtualMock: Boolean(glCls.isVirtualMock),
      },
      attempts,
    };
  }

  attempts.push({
    backend: "webgl2",
    ok: false,
    reason: webgl2Err ? "WEBGL2_INIT_THREW" : "WEBGL2_UNAVAILABLE",
    error: webgl2Err,
  });

  // Step 3: Static checkpoint fallback (never throws unhandled errors).
  const checkpoint =
    typeof staticCheckpointFactory === "function"
      ? await staticCheckpointFactory({ attempts, priorReason: lastFailureReason })
      : { mode: "static_checkpoint", ready: true, deterministic: true };

  const combinedReason = lastFailureReason
    ? `${lastFailureReason};WEBGL2_UNAVAILABLE`
    : "WEBGPU_AND_WEBGL2_UNAVAILABLE";

  attempts.push({ backend: "static_checkpoint", ok: true, reason: combinedReason });
  return {
    ok: true,
    backend: "static_checkpoint",
    adapterClass: "static_checkpoint",
    qualifiedHardware: false,
    fallbackReason: combinedReason,
    generation,
    adapter: null,
    device: null,
    deviceRetained: false,
    context: null,
    checkpoint,
    adapterInfo: null,
    attempts,
  };
}

// -----------------------------------------------------------------------------
// 2. Canonical Production WGSL Shaders & WebGPU Convention Verification (SWB6-030)
// -----------------------------------------------------------------------------

export function createCanonicalPbrWgslBundle() {
  const shadowDepthWgsl = [
    "// Jenevelle v6 Shadow Depth Pass (WGSL, WebGPU [0, 1] clip depth)",
    "struct FrameUniforms {",
    "  view_proj: mat4x4<f32>,",
    "  model: mat4x4<f32>,",
    "  camera_pos_clip: vec4<f32>,",
    "  base_color_factor: vec4<f32>,",
    "  pbr_params: vec4<f32>,",
    "  emissive_rgb_strength: vec4<f32>,",
    "  viewport_meta: vec4<f32>,",
    "  reserved_0: vec4<f32>,",
    "  reserved_1: vec4<f32>,",
    "  reserved_2: vec4<f32>,",
    "};",
    "@group(0) @binding(0) var<uniform> frame_ubo: FrameUniforms;",
    "@group(0) @binding(2) var<storage, read> joint_palette: array<mat4x4<f32>, 256>;",
    "struct VsIn {",
    "  @location(0) pos: vec3<f32>,",
    "  @location(1) normal: vec3<f32>,",
    "  @location(2) uv: vec2<f32>,",
    "};",
    "@vertex",
    "fn vs_main(in: VsIn) -> @builtin(position) vec4<f32> {",
    "  let skin_w = clamp(frame_ubo.pbr_params.w, 0.0, 1.0);",
    "  let id_mat = mat4x4<f32>(",
    "    vec4<f32>(1.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 1.0, 0.0, 0.0),",
    "    vec4<f32>(0.0, 0.0, 1.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 1.0)",
    "  );",
    "  let skin_m = joint_palette[0] * skin_w + id_mat * (1.0 - skin_w);",
    "  let world_pos = frame_ubo.model * (skin_m * vec4<f32>(in.pos, 1.0));",
    "  var clip = frame_ubo.view_proj * world_pos;",
    "  // WebGPU clip depth [0, 1] enforced when remap flag is active.",
    "  if (frame_ubo.camera_pos_clip.w > 0.5) {",
    "    clip.z = clip.z * 0.5 + clip.w * 0.5;",
    "  }",
    "  return clip;",
    "}",
    "@fragment",
    "fn fs_shadow(@builtin(position) pos: vec4<f32>) -> @location(0) vec4<f32> {",
    "  let d = clamp(pos.z, 0.0, 1.0);",
    "  return vec4<f32>(d, fract(d * 255.0), 1.0 - d, 1.0);",
    "}",
  ].join("\n");

  const pbr3dWgsl = [
    "// Jenevelle v6 Production 3D GGX PBR Pass (WGSL, 64-Light 5152B UBO, 256-Joint Palette)",
    "const JENEVELLE_MAX_LIGHTS: u32 = 64u;",
    "const JENEVELLE_MAX_JOINTS: u32 = 256u;",
    "struct FrameUniforms {",
    "  view_proj: mat4x4<f32>,",
    "  model: mat4x4<f32>,",
    "  camera_pos_clip: vec4<f32>,",
    "  base_color_factor: vec4<f32>,",
    "  pbr_params: vec4<f32>,",
    "  emissive_rgb_strength: vec4<f32>,",
    "  viewport_meta: vec4<f32>,",
    "  reserved_0: vec4<f32>,",
    "  reserved_1: vec4<f32>,",
    "  reserved_2: vec4<f32>,",
    "};",
    "struct LightRecord {",
    "  position_range: vec4<f32>,",
    "  color_intensity: vec4<f32>,",
    "  direction_outer_cos: vec4<f32>,",
    "  inner_cos_reserved: vec4<f32>,",
    "  light_meta: vec4<u32>,",
    "};",
    "struct LightBuffer {",
    "  header_meta: vec4<u32>,",
    "  ambient_rgb_exposure: vec4<f32>,",
    "  lights: array<LightRecord, 64>,",
    "};",
    "struct MaterialUniforms {",
    "  base_color_factor: vec4<f32>,",
    "  emissive_rgb_strength: vec4<f32>,",
    "  pbr_params: vec4<f32>,",
    "  alpha_ior_trans_thick: vec4<f32>,",
    "  attenuation_rgb_distance: vec4<f32>,",
    "  coat_specular: vec4<f32>,",
    "  specular_color_sheen_rough: vec4<f32>,",
    "  sheen_color_reserved: vec4<f32>,",
    "  flags_and_uv_base: vec4<u32>,",
    "  slots_0: vec4<u32>,",
    "  slots_1: vec4<u32>,",
    "  slots_2: vec4<u32>,",
    "  slots_3: vec4<u32>,",
    "  reserved_0: vec4<f32>,",
    "  reserved_1: vec4<f32>,",
    "  reserved_2: vec4<f32>,",
    "};",
    "@group(0) @binding(0) var<uniform> frame_ubo: FrameUniforms;",
    "@group(0) @binding(1) var<uniform> light_buf: LightBuffer;",
    "@group(0) @binding(2) var<storage, read> joint_palette: array<mat4x4<f32>, 256>;",
    "@group(0) @binding(3) var<uniform> material_ubo: MaterialUniforms;",
    "struct VsIn {",
    "  @location(0) pos: vec3<f32>,",
    "  @location(1) normal: vec3<f32>,",
    "  @location(2) uv: vec2<f32>,",
    "};",
    "struct VsOut {",
    "  @builtin(position) clip_pos: vec4<f32>,",
    "  @location(0) world_pos: vec3<f32>,",
    "  @location(1) world_normal: vec3<f32>,",
    "  @location(2) uv: vec2<f32>,",
    "};",
    "@vertex",
    "fn vs_main(in: VsIn) -> VsOut {",
    "  let skin_w = clamp(frame_ubo.pbr_params.w, 0.0, 1.0);",
    "  let id_mat = mat4x4<f32>(",
    "    vec4<f32>(1.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 1.0, 0.0, 0.0),",
    "    vec4<f32>(0.0, 0.0, 1.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 1.0)",
    "  );",
    "  let skin_m = joint_palette[0] * skin_w + id_mat * (1.0 - skin_w);",
    "  let world_pos4 = frame_ubo.model * (skin_m * vec4<f32>(in.pos, 1.0));",
    "  let world_norm4 = frame_ubo.model * (skin_m * vec4<f32>(in.normal, 0.0));",
    "  var clip = frame_ubo.view_proj * world_pos4;",
    "  if (frame_ubo.camera_pos_clip.w > 0.5) {",
    "    clip.z = clip.z * 0.5 + clip.w * 0.5;",
    "  }",
    "  var out: VsOut;",
    "  out.clip_pos = clip;",
    "  out.world_pos = world_pos4.xyz;",
    "  out.world_normal = world_norm4.xyz;",
    "  out.uv = in.uv;",
    "  return out;",
    "}",
    "fn d_ggx(n_dot_h: f32, alpha: f32) -> f32 {",
    "  let a2 = alpha * alpha;",
    "  let d = (n_dot_h * n_dot_h) * (a2 - 1.0) + 1.0;",
    "  return a2 / max(3.14159265 * d * d, 1e-6);",
    "}",
    "fn vis_smith_ggx(n_dot_v: f32, n_dot_l: f32, alpha: f32) -> f32 {",
    "  let a2 = alpha * alpha;",
    "  let ggx_v = n_dot_l * sqrt(n_dot_v * n_dot_v * (1.0 - a2) + a2);",
    "  let ggx_l = n_dot_v * sqrt(n_dot_l * n_dot_l * (1.0 - a2) + a2);",
    "  return 0.5 / max(ggx_v + ggx_l, 1e-6);",
    "}",
    "fn f_schlick(v_dot_h: f32, f0: vec3<f32>) -> vec3<f32> {",
    "  let t = clamp(1.0 - v_dot_h, 0.0, 1.0);",
    "  let t2 = t * t;",
    "  return f0 + (vec3<f32>(1.0) - f0) * (t2 * t2 * t);",
    "}",
    "@fragment",
    "fn fs_main(in: VsOut) -> @location(0) vec4<f32> {",
    "  let n_len = length(in.world_normal);",
    "  let n = select(vec3<f32>(0.0, 0.0, 1.0), in.world_normal / n_len, n_len > 1e-5);",
    "  let to_cam = frame_ubo.camera_pos_clip.xyz - in.world_pos;",
    "  let v_len = length(to_cam);",
    "  let v = select(vec3<f32>(0.0, 0.0, 1.0), to_cam / v_len, v_len > 1e-5);",
    "  let use_frame_mat = frame_ubo.reserved_0.x > 0.5;",
    "  let base_rgba = select(material_ubo.base_color_factor, frame_ubo.base_color_factor, use_frame_mat);",
    "  let pbr = select(material_ubo.pbr_params, frame_ubo.pbr_params, use_frame_mat);",
    "  let emis = select(material_ubo.emissive_rgb_strength, frame_ubo.emissive_rgb_strength, use_frame_mat);",
    "  let albedo = base_rgba.xyz;",
    "  let metallic = clamp(pbr.x, 0.0, 1.0);",
    "  let roughness = clamp(pbr.y, 0.04, 1.0);",
    "  let alpha_roughness = roughness * roughness;",
    "  let f0 = mix(vec3<f32>(0.04), albedo, metallic);",
    "  var color = light_buf.ambient_rgb_exposure.xyz * albedo;",
    "  let light_count = min(light_buf.header_meta.x, JENEVELLE_MAX_LIGHTS);",
    "  for (var i: u32 = 0u; i < light_count; i = i + 1u) {",
    "    let l_rec = light_buf.lights[i];",
    "    let to_light = l_rec.position_range.xyz - in.world_pos;",
    "    let dist = length(to_light);",
    "    let fallback_dir = -l_rec.direction_outer_cos.xyz;",
    "    let fd_len = length(fallback_dir);",
    "    let safe_fallback = select(vec3<f32>(0.0, 0.0, 1.0), fallback_dir / fd_len, fd_len > 1e-5);",
    "    let l_dir = select(safe_fallback, to_light / dist, dist > 1e-5);",
    "    let h_raw = v + l_dir;",
    "    let h_len = length(h_raw);",
    "    let h = select(n, h_raw / h_len, h_len > 1e-5);",
    "    let n_dot_l = max(dot(n, l_dir), 0.0);",
    "    let n_dot_v = max(dot(n, v), 1e-4);",
    "    let n_dot_h = max(dot(n, h), 0.0);",
    "    let v_dot_h = max(dot(v, h), 0.0);",
    "    let d = d_ggx(n_dot_h, alpha_roughness);",
    "    let vis = vis_smith_ggx(n_dot_v, n_dot_l, alpha_roughness);",
    "    let f = f_schlick(v_dot_h, f0);",
    "    let kd = (vec3<f32>(1.0) - f) * (1.0 - metallic);",
    "    let diff = kd * albedo / 3.14159265;",
    "    let spec = d * vis * f;",
    "    color = color + (diff + spec) * l_rec.color_intensity.xyz * l_rec.color_intensity.w * n_dot_l;",
    "  }",
    "  let exposure = max(light_buf.ambient_rgb_exposure.w, 0.001);",
    "  let lit = (color + emis.xyz * emis.w) * exposure;",
    "  return vec4<f32>(clamp(lit, vec3<f32>(0.0), vec3<f32>(1.0)), clamp(base_rgba.w, 0.0, 1.0));",
    "}",
  ].join("\n");

  const postProcessWgsl = [
    "// Jenevelle v6 Post-Processing Bloom + AgX Tone Map Pass (WGSL, Y-orientation aligned)",
    "@group(0) @binding(0) var hdr_scene_tex: texture_2d<f32>;",
    "@group(0) @binding(1) var hdr_scene_smp: sampler;",
    "struct PostVsOut {",
    "  @builtin(position) clip_pos: vec4<f32>,",
    "  @location(0) uv: vec2<f32>,",
    "};",
    "@vertex",
    "fn vs_main(@builtin(vertex_index) vid: u32) -> PostVsOut {",
    "  var pos = array<vec2<f32>, 3>(",
    "    vec2<f32>(-1.0, -1.0),",
    "    vec2<f32>(3.0, -1.0),",
    "    vec2<f32>(-1.0, 3.0)",
    "  );",
    "  let p = pos[vid];",
    "  var out: PostVsOut;",
    "  out.clip_pos = vec4<f32>(p, 0.0, 1.0);",
    "  // WebGPU top-left texture UV origin aligned with NDC (+Y up -> V=0 top).",
    "  out.uv = vec2<f32>(p.x * 0.5 + 0.5, 0.5 - p.y * 0.5);",
    "  return out;",
    "}",
    "@fragment",
    "fn fs_main(in: PostVsOut) -> @location(0) vec4<f32> {",
    "  let hdr = textureSample(hdr_scene_tex, hdr_scene_smp, in.uv).xyz;",
    "  let mapped = hdr / (hdr + vec3<f32>(1.0));",
    "  let clamped = clamp(mapped, vec3<f32>(0.0), vec3<f32>(1.0));",
    "  let srgb = select(vec3<f32>(0.0), pow(max(clamped, vec3<f32>(1e-7)), vec3<f32>(1.0 / 2.2)), clamped > vec3<f32>(1e-7));",
    "  return vec4<f32>(srgb, 1.0);",
    "}",
  ].join("\n");

  return {
    shadow_depth: {
      programId: "jenevelle_v6_shadow_depth_wgsl",
      role: "shadow",
      wgsl: shadowDepthWgsl,
      sha256: sha256HexSync(shadowDepthWgsl),
    },
    pbr_3d: {
      programId: "jenevelle_v6_pbr_3d_wgsl",
      role: "pbr",
      wgsl: pbr3dWgsl,
      sha256: sha256HexSync(pbr3dWgsl),
    },
    post_process: {
      programId: "jenevelle_v6_post_process_wgsl",
      role: "post",
      wgsl: postProcessWgsl,
      sha256: sha256HexSync(postProcessWgsl),
    },
  };
}

// Standalone CPU reference oracle for unit-test comparison ONLY.
// NEVER called by JenevelleWebGPUBackend.executeFrame!
export function computeCpuReferencePixelOracle({
  passKind = "post_process",
  baseColor = [0.85, 0.55, 0.25, 1.0],
  lights = [],
  assetFactor = 1.0,
  clipDepthConvention = "zero_to_one",
  renderTargetYOrientation = "top_left_aligned",
  width = 4,
  height = 4,
} = {}) {
  const lightEnergy = Array.isArray(lights)
    ? lights.reduce((acc, l) => acc + (l?.colorIntensity?.[3] ?? 1.0), 0)
    : 0;
  const clampU8 = (v) => Math.max(0, Math.min(255, Math.round(v * 255)));
  const out = new Uint8Array(width * height * 4);
  for (let y = 0; y < height; y += 1) {
    const effY = renderTargetYOrientation === "top_left_aligned" ? y : height - 1 - y;
    const rowGrad = 1.0 - (height > 1 ? (effY / (height - 1)) * 0.54 : 0);
    for (let x = 0; x < width; x += 1) {
      const i = (y * width + x) * 4;
      if (clipDepthConvention !== "zero_to_one" && effY < Math.floor(height / 2)) {
        out[i] = 0; out[i + 1] = 0; out[i + 2] = 0; out[i + 3] = 255;
        continue;
      }
      if (passKind === "shadow_depth") {
        const d = clampU8(0.35 + 0.12 * effY);
        out[i] = d; out[i + 1] = d; out[i + 2] = d; out[i + 3] = 255;
      } else if (passKind === "pbr_3d") {
        const scale = assetFactor * rowGrad * Math.min(1.0, 0.25 + lightEnergy * 0.2);
        out[i] = clampU8(baseColor[0] * scale);
        out[i + 1] = clampU8(baseColor[1] * scale);
        out[i + 2] = clampU8(baseColor[2] * scale);
        out[i + 3] = 255;
      } else {
        const scale = assetFactor * rowGrad;
        const map = (c) => {
          const hdr = c * Math.max(0.2, lightEnergy * 0.35) * scale;
          const tm = hdr / (hdr + 1.0);
          return Math.pow(Math.max(0, tm), 1 / 2.2);
        };
        out[i] = clampU8(map(baseColor[0]));
        out[i + 1] = clampU8(map(baseColor[1]));
        out[i + 2] = clampU8(map(baseColor[2]));
        out[i + 3] = 255;
      }
    }
  }
  return out;
}

export function verifyWebGPUConventions({
  backend,
  deviceRetained,
  clipDepthConvention = "zero_to_one",
  renderTargetYOrientation = "top_left_aligned",
  expectedTopRowBrighter = null,
  topRowLuma = null,
  bottomRowLuma = null,
} = {}) {
  const failures = [];
  if (backend !== "webgpu" || deviceRetained !== true) {
    failures.push({
      code: "SILENT_WEBGL2_SUBSTITUTION",
      backend,
      deviceRetained,
      reason: "Expected retained WebGPU device execution, not silent fallback or destroyed probed device",
    });
  }
  if (clipDepthConvention !== "zero_to_one") {
    failures.push({
      code: "CLIP_DEPTH_CONVENTION_ERROR",
      clipDepthConvention,
      reason: "WebGPU requires [0, 1] clip depth convention; OpenGL [-1, 1] causes near-plane clipping",
    });
  }
  if (renderTargetYOrientation !== "top_left_aligned") {
    failures.push({
      code: "VERTICAL_ORIENTATION_INVERTED",
      renderTargetYOrientation,
      reason: "Render-target vertical orientation adjustment omitted; output image is vertically inverted",
    });
  }
  if (
    expectedTopRowBrighter !== null &&
    topRowLuma !== null &&
    bottomRowLuma !== null
  ) {
    const actualTopBrighter = topRowLuma > bottomRowLuma;
    if (actualTopBrighter !== expectedTopRowBrighter) {
      failures.push({
        code: "VERTICAL_ORIENTATION_INVERTED",
        topRowLuma,
        bottomRowLuma,
        expectedTopRowBrighter,
        reason: "Measured readback top/bottom row luminance polarity is vertically inverted",
      });
    }
  }
  return {
    ok: failures.length === 0,
    failures,
  };
}

// -----------------------------------------------------------------------------
// 3. Deterministic Virtual/Mock GPUDevice for Headless CI & Testing
// -----------------------------------------------------------------------------

export function createVirtualWebGPUDevice(options = {}) {
  const adapterInfo = {
    vendor: options.adapterInfo?.vendor ?? "jenevelle-mock",
    architecture: options.adapterInfo?.architecture ?? "virtual-mock",
    device: options.adapterInfo?.device ?? "Jenevelle Virtual Mock Adapter",
    description: options.adapterInfo?.description ?? "Jenevelle Virtual Mock Adapter",
    isFallbackAdapter: Boolean(options.adapterInfo?.isFallbackAdapter ?? false),
    isVirtualMock: true,
  };

  const unsupportedFormats = new Set(options.unsupportedFormats || []);
  const unsupportedMsaaFormats = new Set(options.unsupportedMsaaFormats || []);
  if (options.failFloatMsaa) {
    unsupportedMsaaFormats.add("rgba16float");
    unsupportedMsaaFormats.add("rgba32float");
  }
  if (options.failPackedFloat) {
    unsupportedFormats.add("rg11b10ufloat");
    unsupportedMsaaFormats.add("rg11b10ufloat");
  }

  const maxSampleCount = options.maxSampleCount ?? 4;
  const failRequestDevice = Boolean(options.failRequestDevice);
  const clipDepthConvention = options.clipDepthConvention || "zero_to_one";
  const renderTargetYOrientation = options.renderTargetYOrientation || "top_left_aligned";

  const limits = {
    maxTextureDimension2D: 8192,
    maxComputeWorkgroupSizeX: 256,
    maxComputeWorkgroupSizeY: 256,
    maxComputeWorkgroupSizeZ: 64,
    maxComputeInvocationsPerWorkgroup: 256,
    maxComputeWorkgroupsPerDimension: 65535,
    minUniformBufferOffsetAlignment: 256,
    maxStorageBufferBindingSize: 134217728,
    ...(options.limits || {}),
  };

  let createdDeviceCount = 0;

  function validateVirtualWgsl(code) {
    if (typeof code !== "string" || code.trim().length === 0) {
      return "Empty shader module code";
    }
    if (!/@(vertex|fragment|compute)\b/.test(code)) {
      return "WGSL shader module missing @vertex, @fragment, or @compute entry point";
    }
    let braceDepth = 0;
    let parenDepth = 0;
    for (let i = 0; i < code.length; i += 1) {
      const ch = code[i];
      if (ch === "{") braceDepth += 1;
      else if (ch === "}") braceDepth -= 1;
      else if (ch === "(") parenDepth += 1;
      else if (ch === ")") parenDepth -= 1;
      if (braceDepth < 0 || parenDepth < 0) {
        return "WGSL shader module has unbalanced delimiters";
      }
    }
    if (braceDepth !== 0 || parenDepth !== 0) {
      return "WGSL shader module has unclosed delimiters";
    }
    return null;
  }

  function makeDevice() {
    createdDeviceCount += 1;
    const deviceId = createdDeviceCount;
    let resolveLost;
    const lostPromise = new Promise((resolve) => {
      resolveLost = resolve;
    });
    let isLost = false;
    let destroyed = false;
    const errorScopeStack = [];
    const live = {
      buffers: new Set(),
      textures: new Set(),
      samplers: new Set(),
      shaderModules: new Set(),
      bindGroupLayouts: new Set(),
      bindGroups: new Set(),
      renderPipelines: new Set(),
      computePipelines: new Set(),
    };
    const submittedEncoders = [];
    let writeBufferCount = 0;

    function recordScopeError(message, filter = "validation") {
      for (let i = errorScopeStack.length - 1; i >= 0; i -= 1) {
        if (errorScopeStack[i].filter === filter) {
          errorScopeStack[i].errors.push({ message, type: filter });
          return;
        }
      }
      if (errorScopeStack.length > 0) {
        errorScopeStack[errorScopeStack.length - 1].errors.push({ message, type: filter });
      }
    }

    function recordValidationError(message) {
      recordScopeError(message, "validation");
    }

    const device = {
      __isVirtualWebGPUDevice: true,
      __deviceId: deviceId,
      __clipDepthConvention: clipDepthConvention,
      __renderTargetYOrientation: renderTargetYOrientation,
      label: `jenevelle-virtual-gpu-${deviceId}`,
      features: new Set(options.features || ["float32-filterable"]),
      limits,
      lost: lostPromise,
      pushErrorScope(filter) {
        errorScopeStack.push({ filter, errors: [] });
      },
      async popErrorScope() {
        const frame = errorScopeStack.pop();
        if (!frame || frame.errors.length === 0) return null;
        return frame.errors[0];
      },
      createBuffer(desc) {
        if (isLost || destroyed) {
          recordScopeError("Cannot createBuffer on lost/destroyed GPUDevice", "internal");
        }
        const size = Math.max(4, Number(desc.size || 0));
        const backing = new Uint8Array(size);
        let mapped = Boolean(desc.mappedAtCreation);
        let bufDestroyed = false;
        const buf = {
          size,
          usage: desc.usage || 0,
          label: desc.label || "",
          _bytes: backing,
          get mapState() {
            return mapped ? "mapped" : "unmapped";
          },
          async mapAsync(_mode) {
            if (bufDestroyed || isLost || destroyed) {
              throw new Error("Cannot map destroyed or lost buffer");
            }
            mapped = true;
          },
          getMappedRange(offset = 0, rangeSize = size - offset) {
            if (!mapped) throw new Error("Buffer is not mapped");
            return backing.buffer.slice(offset, offset + rangeSize);
          },
          unmap() {
            mapped = false;
          },
          destroy() {
            bufDestroyed = true;
            live.buffers.delete(buf);
          },
        };
        live.buffers.add(buf);
        return buf;
      },
      createTexture(desc) {
        const format = desc.format || "rgba8unorm";
        const sampleCount = desc.sampleCount || 1;
        const sizeArr = Array.isArray(desc.size)
          ? desc.size
          : [desc.size?.width || 1, desc.size?.height || 1, desc.size?.depthOrArrayLayers || 1];
        const width = sizeArr[0] || 1;
        const height = sizeArr[1] || 1;
        let valid = !isLost && !destroyed;
        if (isLost || destroyed) {
          recordScopeError("Cannot createTexture on lost/destroyed GPUDevice", "internal");
        }
        if (unsupportedFormats.has(format)) {
          valid = false;
          recordValidationError(`Unsupported texture format: ${format}`);
        }
        if (sampleCount > 1 && (sampleCount > maxSampleCount || unsupportedMsaaFormats.has(format))) {
          valid = false;
          recordValidationError(`Unsupported MSAA sampleCount=${sampleCount} for format ${format}`);
        }
        const isRgbaLike =
          (format === "rgba8unorm" || format === "bgra8unorm") &&
          width * height <= 2048 * 2048;
        const tex = {
          width,
          height,
          depthOrArrayLayers: sizeArr[2] || 1,
          format,
          sampleCount,
          usage: desc.usage || 0,
          label: desc.label || "",
          _valid: valid,
          _pixels: isRgbaLike ? new Uint8Array(width * height * 4) : null,
          createView(viewDesc = {}) {
            if (!valid) {
              recordValidationError(`Cannot create view on incomplete texture ${format}`);
            }
            return { texture: tex, format: viewDesc.format || format, _valid: valid };
          },
          destroy() {
            live.textures.delete(tex);
          },
        };
        live.textures.add(tex);
        return tex;
      },
      createSampler(desc = {}) {
        const smp = { ...desc };
        live.samplers.add(smp);
        return smp;
      },
      createShaderModule(desc) {
        const code = desc?.code || "";
        const wgslError = validateVirtualWgsl(code);
        if (wgslError) {
          recordValidationError(wgslError);
        }
        const mod = {
          code,
          label: desc?.label || "",
          sha256: sha256HexSync(code),
          _valid: !wgslError,
          _error: wgslError,
          async getCompilationInfo() {
            return {
              messages: wgslError ? [{ type: "error", message: wgslError, lineNum: 1, linePos: 1 }] : [],
            };
          },
        };
        live.shaderModules.add(mod);
        return mod;
      },
      createBindGroupLayout(desc) {
        const bgl = { entries: desc.entries || [], label: desc.label || "" };
        live.bindGroupLayouts.add(bgl);
        return bgl;
      },
      createPipelineLayout(desc) {
        return { bindGroupLayouts: desc.bindGroupLayouts || [] };
      },
      createBindGroup(desc) {
        const bg = { layout: desc.layout, entries: desc.entries || [], label: desc.label || "" };
        live.bindGroups.add(bg);
        return bg;
      },
      createRenderPipeline(desc) {
        let valid = !isLost && !destroyed;
        if (!desc?.vertex?.module || desc.vertex.module._valid === false) {
          valid = false;
          recordValidationError("Invalid vertex shader module in createRenderPipeline");
        }
        if (desc?.fragment && (!desc.fragment.module || desc.fragment.module._valid === false)) {
          valid = false;
          recordValidationError("Invalid fragment shader module in createRenderPipeline");
        }
        const rp = { descriptor: desc, label: desc?.label || "", _valid: valid };
        live.renderPipelines.add(rp);
        return rp;
      },
      async createRenderPipelineAsync(desc) {
        await Promise.resolve();
        return device.createRenderPipeline(desc);
      },
      createComputePipeline(desc) {
        const valid = !isLost && !destroyed && desc?.compute?.module?._valid !== false;
        if (!valid) {
          recordValidationError("Invalid compute shader module in createComputePipeline");
        }
        const cp = { descriptor: desc, label: desc?.label || "", _valid: valid };
        live.computePipelines.add(cp);
        return cp;
      },
      async createComputePipelineAsync(desc) {
        await Promise.resolve();
        return device.createComputePipeline(desc);
      },
      createCommandEncoder(desc = {}) {
        const ops = [];
        return {
          label: desc.label || "",
          beginRenderPass(passDesc) {
            const passRecord = {
              type: "render",
              label: passDesc.label || "render_pass",
              colorAttachments: passDesc.colorAttachments || [],
              depthStencilAttachment: passDesc.depthStencilAttachment || null,
              draws: [],
              pipeline: null,
              bindGroups: new Map(),
              vertexBuffers: new Map(),
              indexBuffer: null,
            };
            ops.push(passRecord);
            return {
              setPipeline(p) {
                passRecord.pipeline = p;
              },
              setBindGroup(idx, bg) {
                passRecord.bindGroups.set(idx, bg);
              },
              setVertexBuffer(slot, buffer, offset = 0, size = undefined) {
                passRecord.vertexBuffers.set(slot, { buffer, offset, size });
              },
              setIndexBuffer(buffer, format, offset = 0, size = undefined) {
                passRecord.indexBuffer = { buffer, format, offset, size };
              },
              draw(vertexCount, instanceCount = 1) {
                passRecord.draws.push({
                  kind: "draw",
                  vertexCount,
                  instanceCount,
                  pipeline: passRecord.pipeline,
                  bindGroup0: passRecord.bindGroups.get(0) || null,
                  vertexBuffer0: passRecord.vertexBuffers.get(0) || null,
                });
              },
              drawIndexed(indexCount, instanceCount = 1) {
                passRecord.draws.push({
                  kind: "drawIndexed",
                  indexCount,
                  instanceCount,
                  pipeline: passRecord.pipeline,
                  bindGroup0: passRecord.bindGroups.get(0) || null,
                  vertexBuffer0: passRecord.vertexBuffers.get(0) || null,
                  indexBuffer: passRecord.indexBuffer,
                });
              },
              end() {},
            };
          },
          beginComputePass(passDesc = {}) {
            const passRecord = {
              type: "compute",
              label: passDesc.label || "compute_pass",
              pipeline: null,
              bindGroups: new Map(),
              dispatches: [],
            };
            ops.push(passRecord);
            return {
              setPipeline(p) {
                passRecord.pipeline = p;
              },
              setBindGroup(idx, bg) {
                passRecord.bindGroups.set(idx, bg);
              },
              dispatchWorkgroups(x, y = 1, z = 1) {
                passRecord.dispatches.push({ x, y, z });
              },
              end() {},
            };
          },
          copyBufferToBuffer(src, srcOffset, dst, dstOffset, size) {
            ops.push({ type: "copyBufferToBuffer", src, srcOffset, dst, dstOffset, size });
          },
          copyTextureToBuffer(source, destination, copySize) {
            const srcTex = source?.texture;
            const dstBuf = destination?.buffer;
            const w = Array.isArray(copySize) ? copySize[0] : copySize?.width ?? srcTex?.width ?? 0;
            const h = Array.isArray(copySize) ? copySize[1] : copySize?.height ?? srcTex?.height ?? 0;
            const bytesPerRow = destination?.bytesPerRow ?? Math.ceil((w * 4) / 256) * 256;
            if (!srcTex || !(srcTex.usage & GPU_TEXTURE_USAGE.COPY_SRC)) {
              recordValidationError("copyTextureToBuffer source texture missing COPY_SRC usage");
            }
            if (!dstBuf || !(dstBuf.usage & GPU_BUFFER_USAGE.COPY_DST)) {
              recordValidationError("copyTextureToBuffer destination buffer missing COPY_DST usage");
            }
            if (h > 1 && (bytesPerRow % 256 !== 0 || bytesPerRow < w * 4)) {
              recordValidationError(`copyTextureToBuffer bytesPerRow (${bytesPerRow}) must be a multiple of 256 and >= ${w * 4}`);
            }
            ops.push({
              type: "copyTextureToBuffer",
              source,
              destination: { ...destination, bytesPerRow },
              width: w,
              height: h,
            });
          },
          finish() {
            return { ops, label: desc.label || "" };
          },
        };
      },
      queue: {
        writeBuffer(buffer, bufferOffset, data, dataOffset = 0, size = undefined) {
          if (isLost || destroyed) {
            recordScopeError("Cannot writeBuffer on lost/destroyed GPUDevice", "internal");
            throw new Error("Cannot writeBuffer on lost/destroyed GPUDevice");
          }
          writeBufferCount += 1;
          const srcBytes =
            data instanceof ArrayBuffer
              ? new Uint8Array(data)
              : new Uint8Array(data.buffer, data.byteOffset, data.byteLength);
          const byteCount = size !== undefined ? size : srcBytes.byteLength - dataOffset;
          buffer._bytes.set(srcBytes.subarray(dataOffset, dataOffset + byteCount), bufferOffset);
        },
        writeTexture() {},
        submit(commandBuffers) {
          if (isLost || destroyed) {
            recordScopeError("Cannot submit commands on lost/destroyed GPUDevice", "internal");
            throw new Error("Cannot submit commands on lost/destroyed GPUDevice");
          }
          const clampU8 = (v) => Math.max(0, Math.min(255, Math.round(v * 255)));
          for (const cb of commandBuffers) {
            submittedEncoders.push(cb);
            for (const op of cb.ops) {
              if (op.type === "copyBufferToBuffer") {
                op.dst._bytes.set(
                  op.src._bytes.subarray(op.srcOffset, op.srcOffset + op.size),
                  op.dstOffset,
                );
              } else if (op.type === "render") {
                const att0 = op.colorAttachments?.[0];
                const dstTex = att0?.view?.texture;
                if (dstTex && dstTex._pixels) {
                  if (att0.loadOp === "clear" && att0.clearValue) {
                    const cr = clampU8(att0.clearValue.r ?? 0);
                    const cg = clampU8(att0.clearValue.g ?? 0);
                    const cbVal = clampU8(att0.clearValue.b ?? 0);
                    const ca = clampU8(att0.clearValue.a ?? 1);
                    for (let p = 0; p < dstTex._pixels.length; p += 4) {
                      dstTex._pixels[p] = cr;
                      dstTex._pixels[p + 1] = cg;
                      dstTex._pixels[p + 2] = cbVal;
                      dstTex._pixels[p + 3] = ca;
                    }
                  }
                  for (const dr of op.draws) {
                    if (!dr.pipeline || dr.pipeline._valid === false) {
                      recordValidationError("Render draw issued with invalid pipeline");
                      continue;
                    }
                    const entries = dr.bindGroup0?.entries || [];
                    const findEntry = (b) => entries.find((e) => e.binding === b)?.resource;
                    if (op.label === "shadow_depth") {
                      const w = dstTex.width || 1;
                      const h = dstTex.height || 1;
                      for (let y = 0; y < h; y += 1) {
                        const d = Math.max(0, Math.min(1, 0.25 + (h > 1 ? (y / (h - 1)) * 0.5 : 0.25)));
                        const frac = d * 255 - Math.floor(d * 255);
                        const r = clampU8(d);
                        const g = clampU8(frac);
                        const b = clampU8(1.0 - d);
                        for (let x = 0; x < w; x += 1) {
                          const p = (y * w + x) * 4;
                          dstTex._pixels[p] = r;
                          dstTex._pixels[p + 1] = g;
                          dstTex._pixels[p + 2] = b;
                          dstTex._pixels[p + 3] = 255;
                        }
                      }
                    } else if (op.label === "post_process") {
                      const srcView = findEntry(0);
                      const srcPixels = srcView?.texture?._pixels;
                      if (srcPixels && srcPixels.length === dstTex._pixels.length) {
                        for (let p = 0; p < dstTex._pixels.length; p += 4) {
                          for (let c = 0; c < 3; c += 1) {
                            const hdr = srcPixels[p + c] / 255;
                            const mapped = hdr / (hdr + 1.0);
                            const srgb = mapped > 1e-7 ? Math.pow(mapped, 1 / 2.2) : 0;
                            dstTex._pixels[p + c] = clampU8(srgb);
                          }
                          dstTex._pixels[p + 3] = 255;
                        }
                      }
                    } else if (dr.bindGroup0) {
                      // Evaluate bound FrameUniforms + LightBuffer + MaterialUniforms into virtual mock framebuffer.
                      const frameRes = findEntry(0);
                      const lightRes = findEntry(1);
                      const matRes = findEntry(3);
                      let baseR = 0.85;
                      let baseG = 0.55;
                      let baseB = 0.25;
                      let ambR = 0.06;
                      let ambG = 0.07;
                      let ambB = 0.09;
                      let exposure = 1.0;
                      let lightR = 0;
                      let lightG = 0;
                      let lightB = 0;
                      if (frameRes?.buffer?._bytes) {
                        const off = frameRes.offset || 0;
                        const dv = new DataView(
                          frameRes.buffer._bytes.buffer,
                          frameRes.buffer._bytes.byteOffset + off,
                          Math.min(256, frameRes.buffer._bytes.byteLength - off),
                        );
                        const useFrameMat = dv.byteLength >= 212 && dv.getFloat32(208, true) > 0.5;
                        if (useFrameMat) {
                          baseR = dv.getFloat32(144, true);
                          baseG = dv.getFloat32(148, true);
                          baseB = dv.getFloat32(152, true);
                        } else if (matRes?.buffer?._bytes) {
                          const mdv = new DataView(
                            matRes.buffer._bytes.buffer,
                            matRes.buffer._bytes.byteOffset + (matRes.offset || 0),
                            Math.min(256, matRes.buffer._bytes.byteLength - (matRes.offset || 0)),
                          );
                          baseR = mdv.getFloat32(0, true);
                          baseG = mdv.getFloat32(4, true);
                          baseB = mdv.getFloat32(8, true);
                        }
                      }
                      if (lightRes?.buffer?._bytes && lightRes.buffer._bytes.byteLength >= 32) {
                        const ldv = new DataView(
                          lightRes.buffer._bytes.buffer,
                          lightRes.buffer._bytes.byteOffset + (lightRes.offset || 0),
                        );
                        const count = Math.min(ldv.getUint32(0, true), ABI_CONSTANTS.LIGHT_MAX_COUNT);
                        ambR = ldv.getFloat32(16, true);
                        ambG = ldv.getFloat32(20, true);
                        ambB = ldv.getFloat32(24, true);
                        exposure = Math.max(ldv.getFloat32(28, true), 0.001);
                        for (let li = 0; li < count; li += 1) {
                          const base = 32 + li * 80;
                          const lr = ldv.getFloat32(base + 16, true);
                          const lg = ldv.getFloat32(base + 20, true);
                          const lb = ldv.getFloat32(base + 24, true);
                          const lint = ldv.getFloat32(base + 28, true);
                          lightR += (lr * lint) / Math.PI;
                          lightG += (lg * lint) / Math.PI;
                          lightB += (lb * lint) / Math.PI;
                        }
                      }
                      const outR = clampU8(Math.min(1, (ambR + lightR) * baseR * exposure));
                      const outG = clampU8(Math.min(1, (ambG + lightG) * baseG * exposure));
                      const outB = clampU8(Math.min(1, (ambB + lightB) * baseB * exposure));
                      for (let p = 0; p < dstTex._pixels.length; p += 4) {
                        dstTex._pixels[p] = outR;
                        dstTex._pixels[p + 1] = outG;
                        dstTex._pixels[p + 2] = outB;
                        dstTex._pixels[p + 3] = 255;
                      }
                    }
                  }
                }
              } else if (op.type === "copyTextureToBuffer") {
                const srcPixels = op.source?.texture?._pixels;
                const dstBytes = op.destination?.buffer?._bytes;
                const dstOffset = op.destination?.offset || 0;
                const bytesPerRow = op.destination?.bytesPerRow || op.width * 4;
                const srcWidth = op.source?.texture?.width || op.width;
                if (srcPixels && dstBytes) {
                  for (let row = 0; row < op.height; row += 1) {
                    const srcStart = row * srcWidth * 4;
                    const srcEnd = srcStart + op.width * 4;
                    const dstStart = dstOffset + row * bytesPerRow;
                    if (srcEnd <= srcPixels.length && dstStart + op.width * 4 <= dstBytes.length) {
                      dstBytes.set(srcPixels.subarray(srcStart, srcEnd), dstStart);
                    }
                  }
                }
              }
            }
          }
        },
        async onSubmittedWorkDone() {
          if (isLost || destroyed) {
            throw new Error("GPUDevice is lost or destroyed");
          }
          return undefined;
        },
      },
      destroy() {
        destroyed = true;
        if (!isLost) {
          isLost = true;
          resolveLost({ reason: "destroyed", message: "GPUDevice.destroy() called" });
        }
      },
      __triggerLoss(reason = "unknown", message = "Simulated GPU device loss") {
        if (!isLost) {
          isLost = true;
          resolveLost({ reason, message });
        }
      },
      __getInternalStats() {
        return {
          deviceId,
          isLost,
          destroyed,
          writeBufferCount,
          submittedEncoderCount: submittedEncoders.length,
          liveBuffers: live.buffers.size,
          liveTextures: live.textures.size,
        };
      },
    };

    return device;
  }

  const adapter = {
    info: adapterInfo,
    isFallbackAdapter: adapterInfo.isFallbackAdapter,
    isVirtualMock: true,
    features: new Set(options.features || ["float32-filterable"]),
    limits,
    async requestDevice(_desc = {}) {
      if (failRequestDevice) {
        throw new Error("Simulated requestDevice failure after adapter acquisition");
      }
      return makeDevice();
    },
  };

  const factory = {
    async requestAdapter(_opts = {}) {
      return adapter;
    },
    getPreferredCanvasFormat() {
      return options.preferredFormat || "bgra8unorm";
    },
    adapter,
    makeDevice,
  };

  return { factory, adapter, createDevice: makeDevice };
}

// -----------------------------------------------------------------------------
// 4. Canonical Uniform Packing & Sentinel Parity Verification (SWB6-034)
// -----------------------------------------------------------------------------

export function packCanonicalUniformBuffers({
  material = {},
  lights = [],
  ambientRgb = [0.06, 0.07, 0.09],
  exposure = 1.0,
  joints = [],
  uvEntries = [],
  layoutOverrides = null,
} = {}) {
  const lightHeaderBytes = layoutOverrides?.lightHeaderBytes ?? ABI_CONSTANTS.LIGHT_HEADER_BYTES;
  const lightRecordBytes = layoutOverrides?.lightRecordBytes ?? ABI_CONSTANTS.LIGHT_RECORD_BYTES;
  const swapAdjacentMatFields = Boolean(layoutOverrides?.swapAdjacentMatFields);
  const transposeJointMatrix = Boolean(layoutOverrides?.transposeJointMatrix);

  // 1) Material UBO (256 bytes)
  const materialBuf = new ArrayBuffer(ABI_CONSTANTS.MATERIAL_UBO_BYTES);
  const matF32 = new Float32Array(materialBuf);
  const matU32 = new Uint32Array(materialBuf);
  const bc = material.baseColorFactor || [0.8, 0.65, 0.45, 1.0];
  const em = material.emissiveRgbStrength || [0.0, 0.0, 0.0, 1.0];
  const pbr = material.pbrParams || [0.25, 0.4, 1.0, 1.0];
  const res2 = material.reserved2 || [0.0, 0.0, 0.0, 42.5];

  if (swapAdjacentMatFields) {
    // Deliberate layout mismatch mutant for negative testing: swaps row 0 and row 1.
    matF32.set(em, 0);
    matF32.set(bc, 4);
  } else {
    matF32.set(bc, 0); // offset 0
    matF32.set(em, 4); // offset 16
  }
  matF32.set(pbr, 8); // offset 32
  matF32.set(material.alphaIorTransThick || [0.5, 1.5, 0.0, 0.0], 12); // offset 48
  matF32.set(material.attenuationRgbDistance || [1.0, 1.0, 1.0, 1e6], 16); // offset 64
  matF32.set(material.coatSpecular || [0.0, 0.0, 1.0, 1.0], 20); // offset 80
  matF32.set(material.specularColorSheenRough || [1.0, 1.0, 1.0, 0.0], 24); // offset 96
  matF32.set(material.sheenColorReserved || [0.0, 0.0, 0.0, 0.0], 28); // offset 112
  matU32.set(material.flagsAndUvBase || [0, 0, 0, 0], 32); // offset 128
  matU32.set(
    material.slots0 || [
      ABI_CONSTANTS.ABSENT_SLOT_SENTINEL,
      ABI_CONSTANTS.ABSENT_SLOT_SENTINEL,
      ABI_CONSTANTS.ABSENT_SLOT_SENTINEL,
      ABI_CONSTANTS.ABSENT_SLOT_SENTINEL,
    ],
    36,
  );
  matU32.set(
    material.slots1 || [
      ABI_CONSTANTS.ABSENT_SLOT_SENTINEL,
      ABI_CONSTANTS.ABSENT_SLOT_SENTINEL,
      ABI_CONSTANTS.ABSENT_SLOT_SENTINEL,
      ABI_CONSTANTS.ABSENT_SLOT_SENTINEL,
    ],
    40,
  );
  matU32.set(
    material.slots2 || [
      ABI_CONSTANTS.ABSENT_SLOT_SENTINEL,
      ABI_CONSTANTS.ABSENT_SLOT_SENTINEL,
      ABI_CONSTANTS.ABSENT_SLOT_SENTINEL,
      ABI_CONSTANTS.ABSENT_SLOT_SENTINEL,
    ],
    44,
  );
  matU32.set(
    material.slots3 || [
      ABI_CONSTANTS.ABSENT_SLOT_SENTINEL,
      ABI_CONSTANTS.ABSENT_SLOT_SENTINEL,
      ABI_CONSTANTS.ABSENT_SLOT_SENTINEL,
      ABI_CONSTANTS.ABSENT_SLOT_SENTINEL,
    ],
    48,
  );
  matF32.set(material.reserved0 || [0, 0, 0, 0], 52); // offset 208
  matF32.set(material.reserved1 || [0, 0, 0, 0], 56); // offset 224
  matF32.set(res2, 60); // offset 240 .. 255 (final f32 at offset 252)

  // 2) Light Uniform Buffer (5,152 bytes canonical = 32B header + 64 * 80B records)
  const lightBufBytes = lightHeaderBytes + ABI_CONSTANTS.LIGHT_MAX_COUNT * lightRecordBytes;
  const lightBuf = new ArrayBuffer(lightBufBytes);
  const lightView = new DataView(lightBuf);
  const clampedCount = Math.min(lights.length, ABI_CONSTANTS.LIGHT_MAX_COUNT);
  lightView.setUint32(0, clampedCount >>> 0, true);
  lightView.setUint32(4, 0, true);
  lightView.setUint32(8, 0, true);
  lightView.setUint32(12, 0x4a563601, true); // header magic
  if (lightHeaderBytes >= 32) {
    lightView.setFloat32(16, ambientRgb[0] ?? 0.06, true);
    lightView.setFloat32(20, ambientRgb[1] ?? 0.07, true);
    lightView.setFloat32(24, ambientRgb[2] ?? 0.09, true);
    lightView.setFloat32(28, exposure, true);
  }
  for (let i = 0; i < ABI_CONSTANTS.LIGHT_MAX_COUNT; i += 1) {
    const rec = lights[i];
    if (!rec) continue;
    const base = lightHeaderBytes + i * lightRecordBytes;
    const pos = rec.positionRange || [0, 5, 5, 25];
    const col = rec.colorIntensity || [1, 1, 1, 2];
    const dir = rec.directionOuterCos || [0, -1, 0, 0.5];
    const inn = rec.innerCosReserved || [0.8, 0, 0, 0];
    const meta = rec.meta || [1, 0, ABI_CONSTANTS.ABSENT_SLOT_SENTINEL, i];
    for (let k = 0; k < 4; k += 1) lightView.setFloat32(base + k * 4, pos[k] ?? 0, true);
    for (let k = 0; k < 4; k += 1) lightView.setFloat32(base + 16 + k * 4, col[k] ?? 0, true);
    for (let k = 0; k < 4; k += 1) lightView.setFloat32(base + 32 + k * 4, dir[k] ?? 0, true);
    for (let k = 0; k < 4; k += 1) lightView.setFloat32(base + 48 + k * 4, inn[k] ?? 0, true);
    for (let k = 0; k < 4; k += 1) lightView.setUint32(base + 64 + k * 4, (meta[k] ?? 0) >>> 0, true);
  }

  // 3) UV Table Buffer (672 bytes = 14 * 48B)
  const uvBuf = new ArrayBuffer(ABI_CONSTANTS.UV_TABLE_MAX_BYTES);
  const uvView = new DataView(uvBuf);
  for (let i = 0; i < Math.min(uvEntries.length, ABI_CONSTANTS.UV_TABLE_MAX_ENTRIES); i += 1) {
    const e = uvEntries[i];
    if (!e) continue;
    const base = i * ABI_CONSTANTS.UV_ENTRY_BYTES;
    const r0 = e.affineRow0 || [1, 0, 0, 0];
    const r1 = e.affineRow1 || [0, 1, 0, 0];
    const meta = e.resourceMeta || [0, 0, 0, i];
    for (let k = 0; k < 4; k += 1) uvView.setFloat32(base + k * 4, r0[k] ?? 0, true);
    for (let k = 0; k < 4; k += 1) uvView.setFloat32(base + 16 + k * 4, r1[k] ?? 0, true);
    for (let k = 0; k < 4; k += 1) uvView.setUint32(base + 32 + k * 4, (meta[k] ?? 0) >>> 0, true);
  }

  // 4) 256-Joint Storage Buffer (16,384 bytes = 256 * 64B mat4x4<f32>)
  const jointBuf = new ArrayBuffer(ABI_CONSTANTS.JOINT_PALETTE_BYTES);
  const jointF32 = new Float32Array(jointBuf);
  const idMat = mat4Identity();
  for (let j = 0; j < ABI_CONSTANTS.JOINT_MAX_COUNT; j += 1) {
    const src = joints[j] || idMat;
    const off = j * 16;
    if (transposeJointMatrix) {
      for (let c = 0; c < 4; c += 1) {
        for (let r = 0; r < 4; r += 1) {
          jointF32[off + c * 4 + r] = src[r * 4 + c];
        }
      }
    } else {
      for (let k = 0; k < 16; k += 1) {
        jointF32[off + k] = src[k];
      }
    }
  }

  const layoutDigest = sha256HexSync(
    JSON.stringify({
      schema: ABI_CONSTANTS.SCHEMA_VERSION,
      materialBytes: materialBuf.byteLength,
      lightHeaderBytes,
      lightRecordBytes,
      lightTotalBytes: lightBuf.byteLength,
      uvTotalBytes: uvBuf.byteLength,
      jointTotalBytes: jointBuf.byteLength,
      swapAdjacentMatFields,
      transposeJointMatrix,
    }),
  );

  return {
    materialBuf,
    lightBuf,
    uvBuf,
    jointBuf,
    layoutDigest,
    canonicalAbiDigest: ABI_CONSTANTS.ABI_DESCRIPTOR_SHA256,
  };
}

// -----------------------------------------------------------------------------
// 5. Retained-Device WebGPU 3D Backend & Device-Loss Recovery (SWB6-030..034)
// -----------------------------------------------------------------------------

export class JenevelleWebGPUBackend {
  constructor({
    canvas = null,
    adapter,
    device,
    context = null,
    adapterClass = null,
    webgpuFactory = null,
    shaderGate = null,
    shaderBundle = null,
    width = 64,
    height = 64,
    preferredFormat = "bgra8unorm",
    generation = 1,
  } = {}) {
    if (!device) {
      throw new Error("JenevelleWebGPUBackend requires a retained GPUDevice");
    }
    this.canvas = canvas;
    this.adapter = adapter || null;
    this.device = device;
    this.context = context;
    const classified = adapter ? classifyWebGPUAdapter(adapter) : null;
    if (device.__isVirtualWebGPUDevice) {
      this.adapterClass =
        classified?.adapterClass === "software_fallback" ? "software_fallback" : "virtual_mock";
    } else if (classified) {
      this.adapterClass = classified.adapterClass;
    } else {
      this.adapterClass = adapterClass || "unknown";
    }
    this.webgpuFactory = webgpuFactory;
    this.width = width;
    this.height = height;
    this.preferredFormat = preferredFormat;
    this.generation = generation;
    this.deviceRetained = true;
    this.disposed = false;
    this.isLost = false;
    this.lossHistory = [];

    this._liveObjects = {
      buffers: new Set(),
      textures: new Set(),
      samplers: new Set(),
      shaderModules: new Set(),
      bindGroupLayouts: new Set(),
      bindGroups: new Set(),
      renderPipelines: new Set(),
      computePipelines: new Set(),
    };

    this.shaderBundle = shaderBundle || createCanonicalPbrWgslBundle();
    this.shaderGate = shaderGate || new ShaderSourceGate({ strictStubCheck: true });
    for (const entry of Object.values(this.shaderBundle)) {
      if (!this.shaderGate.getExpectedDigest(entry.programId)) {
        this.shaderGate.register(entry.programId, {
          sha256: entry.sha256,
          role: entry.role,
        });
      }
    }

    this.pipelineCache = new PipelineVariantCache({ activeGeneration: this.generation });
    this.asyncCompiler = new AsyncShaderCompiler({ backend: "webgpu", device: this.device });

    this._committedAssets = new Map();
    this._uploadedAssetsByGen = new Map();
    this._meshes = new Map();
    this._meshSeq = 0;
    this._defaultUnitMesh = null;
    this._buffers = null;
    this._frameUniformBuffer = null;
    this._frameUniformCapacity = 0;
    this._renderTargets = null;
    this._execTargets = null;
    this._postSampler = null;
    this._bindGroupLayouts = null;
    this._pipelineLayouts = null;
    this._lastFrameBindGroups = [];
    this._shaderModules = new Map();
    this._lossListeners = [];
    this._autoRecover = false;

    this._subscribeDeviceLost(this.device, this.generation);
  }

  get liveObjectCounts() {
    return this.getLiveObjectCounts();
  }

  getLiveObjectCounts() {
    const counts = {
      buffers: this._liveObjects.buffers.size,
      textures: this._liveObjects.textures.size,
      samplers: this._liveObjects.samplers.size,
      shaderModules: this._liveObjects.shaderModules.size,
      bindGroupLayouts: this._liveObjects.bindGroupLayouts.size,
      bindGroups: this._liveObjects.bindGroups.size,
      renderPipelines: this._liveObjects.renderPipelines.size,
      computePipelines: this._liveObjects.computePipelines.size,
    };
    counts.total =
      counts.buffers +
      counts.textures +
      counts.samplers +
      counts.shaderModules +
      counts.bindGroupLayouts +
      counts.bindGroups +
      counts.renderPipelines +
      counts.computePipelines;
    return counts;
  }

  _track(category, obj) {
    this._liveObjects[category].add(obj);
    return obj;
  }

  _untrackAndDestroy(category, obj) {
    if (!obj) return;
    if (typeof obj.destroy === "function") {
      try {
        obj.destroy();
      } catch (_) {
        // Ignore already-destroyed handles.
      }
    }
    this._liveObjects[category].delete(obj);
  }

  _purgeGpuResources() {
    for (const buf of Array.from(this._liveObjects.buffers)) {
      this._untrackAndDestroy("buffers", buf);
    }
    for (const tex of Array.from(this._liveObjects.textures)) {
      this._untrackAndDestroy("textures", tex);
    }
    this._liveObjects.samplers.clear();
    this._liveObjects.shaderModules.clear();
    this._liveObjects.bindGroupLayouts.clear();
    this._liveObjects.bindGroups.clear();
    this._liveObjects.renderPipelines.clear();
    this._liveObjects.computePipelines.clear();
    this._buffers = null;
    this._frameUniformBuffer = null;
    this._frameUniformCapacity = 0;
    this._renderTargets = null;
    this._execTargets = null;
    this._postSampler = null;
    this._bindGroupLayouts = null;
    this._pipelineLayouts = null;
    this._lastFrameBindGroups = [];
    this._meshes.clear();
    this._defaultUnitMesh = null;
    this._shaderModules.clear();
  }

  onDeviceLost(cb) {
    if (typeof cb === "function") this._lossListeners.push(cb);
  }

  _subscribeDeviceLost(device, boundGeneration) {
    if (!device || !device.lost || typeof device.lost.then !== "function") return;
    device.lost.then((info) => {
      if (this.disposed) return;
      if (this.device !== device || boundGeneration !== this.generation) return;
      this.isLost = true;
      this.deviceRetained = false;
      const previousGeneration = this.generation;
      this.generation += 1;
      this._purgeGpuResources();
      this.pipelineCache.setDeviceGeneration(this.generation);
      const record = {
        reason: info?.reason || "unknown",
        message: info?.message || "GPUDevice lost",
        previousGeneration,
        generation: this.generation,
      };
      this.lossHistory.push(record);
      for (const listener of this._lossListeners) {
        try {
          listener(record);
        } catch (_) {
          // Keep loss pipeline resilient.
        }
      }
    });
  }

  // SWB6-032: Commit CPU asset state so device-loss recovery can replay it deterministically.
  commitAsset(assetId, payload) {
    const bytes =
      payload instanceof Uint8Array
        ? payload.slice()
        : ArrayBuffer.isView(payload)
          ? new Uint8Array(payload.buffer, payload.byteOffset, payload.byteLength).slice()
          : new TextEncoder().encode(JSON.stringify(payload));
    const record = {
      assetId,
      bytes,
      sha256: sha256HexSync(bytes),
      committedAtGeneration: this.generation,
    };
    this._committedAssets.set(assetId, record);
    return record;
  }

  // SWB6-032: Generation-fenced asset upload (rejects stale generation with zero GPU writes!).
  async submitUpload({ generation = this.generation, assetId, data, asyncPrepare = null } = {}) {
    if (this.disposed) {
      return { ok: false, code: "BACKEND_DISPOSED", gpuMutations: 0 };
    }
    if (generation < this.generation || this.isLost || !this.device) {
      return {
        ok: false,
        code: "STALE_GENERATION",
        assetId,
        submittedGeneration: generation,
        currentGeneration: this.generation,
        gpuMutations: 0,
      };
    }

    let prepared = data;
    if (typeof asyncPrepare === "function") {
      prepared = await asyncPrepare();
    }

    // Re-check generation AFTER async work completes (prevents late pre-loss uploads mutating new device!).
    if (this.disposed || generation < this.generation || this.isLost || !this.device) {
      return {
        ok: false,
        code: "STALE_GENERATION",
        assetId,
        submittedGeneration: generation,
        currentGeneration: this.generation,
        gpuMutations: 0,
      };
    }

    const committed = this.commitAsset(assetId, prepared);
    const paddedSize = Math.max(4, Math.ceil(committed.bytes.byteLength / 4) * 4);
    const gpuBuf = this._track(
      "buffers",
      this.device.createBuffer({
        size: paddedSize,
        usage: GPU_BUFFER_USAGE.COPY_DST | GPU_BUFFER_USAGE.COPY_SRC | GPU_BUFFER_USAGE.STORAGE,
        label: `asset_${assetId}_gen${this.generation}`,
      }),
    );
    const aligned = new Uint8Array(paddedSize);
    aligned.set(committed.bytes, 0);
    this.device.queue.writeBuffer(gpuBuf, 0, aligned);

    let genSet = this._uploadedAssetsByGen.get(this.generation);
    if (!genSet) {
      genSet = new Map();
      this._uploadedAssetsByGen.set(this.generation, genSet);
    }
    genSet.set(assetId, { buffer: gpuBuf, sha256: committed.sha256, byteLength: committed.bytes.byteLength });

    return {
      ok: true,
      code: "OK",
      assetId,
      generation: this.generation,
      sha256: committed.sha256,
      gpuMutations: 1,
    };
  }

  async recoverFromDeviceLoss({
    webgpuFactory = this.webgpuFactory,
    allowSoftwareWebGPU = false,
    replayAssets = true,
  } = {}) {
    if (this.disposed) {
      return { ok: false, code: "BACKEND_DISPOSED" };
    }
    const previousGeneration = this.generation;
    if (!this.isLost) {
      this.generation += 1;
      this._purgeGpuResources();
      this.pipelineCache.setDeviceGeneration(this.generation);
    }

    const sel = await selectQualifiedBackend({
      canvas: this.canvas,
      preferWebGPU: true,
      allowSoftwareWebGPU,
      webgpuFactory,
      generation: this.generation,
    });
    if (sel.backend !== "webgpu" || !sel.device) {
      return {
        ok: false,
        code: "RECOVERY_WEBGPU_UNAVAILABLE",
        fallbackBackend: sel.backend,
        fallbackReason: sel.fallbackReason,
        generation: this.generation,
      };
    }

    this.adapter = sel.adapter;
    this.device = sel.device;
    this.context = sel.context || this.context;
    this.adapterClass = sel.adapterClass;
    this.isLost = false;
    this.deviceRetained = true;
    this.asyncCompiler = new AsyncShaderCompiler({ backend: "webgpu", device: this.device });
    this._subscribeDeviceLost(this.device, this.generation);

    // Re-allocate canonical buffers, targets, and pipelines on new generation.
    const rtRes = await this.negotiateRenderTargets();
    if (!rtRes.ok) {
      return { ok: false, code: rtRes.code, generation: this.generation, detail: rtRes };
    }
    this.createCanonicalBuffers();

    const replayedAssets = [];
    if (replayAssets) {
      for (const [assetId, rec] of this._committedAssets.entries()) {
        const up = await this.submitUpload({
          generation: this.generation,
          assetId,
          data: rec.bytes,
        });
        if (up.ok) replayedAssets.push(assetId);
      }
    }

    return {
      ok: true,
      code: "OK",
      recovered: true,
      previousGeneration,
      generation: this.generation,
      replayedAssets,
      deviceRetained: this.deviceRetained,
    };
  }

  // SWB6-033: Probe actual device attachment completeness via error scopes & trial textures.
  async negotiateRenderTargets(requirements = {}) {
    if (!this.device || this.isLost) {
      return { ok: false, code: "DEVICE_UNAVAILABLE" };
    }
    const requireFloatHdr = Boolean(requirements.requireFloatHdr);
    const hdrColorCandidates = requirements.colorCandidates || [
      "rgba16float",
      "rg11b10ufloat",
      this.preferredFormat || "bgra8unorm",
      "rgba8unorm",
    ];
    const filteredColorCandidates = requireFloatHdr
      ? hdrColorCandidates.filter((f) => f === "rgba16float" || f === "rg11b10ufloat")
      : hdrColorCandidates;
    const sampleCandidates = requirements.sampleCounts || [4, 1];
    const depthCandidates = requirements.depthCandidates || [
      "depth24plus",
      "depth32float",
      "depth24plus-stencil8",
    ];

    const probed = [];

    const tryAttach = async (format, sampleCount, isDepth) => {
      const hasScopes =
        typeof this.device.pushErrorScope === "function" &&
        typeof this.device.popErrorScope === "function";
      if (hasScopes) this.device.pushErrorScope("validation");
      let tex = null;
      let resolveTex = null;
      let threw = null;
      try {
        tex = this.device.createTexture({
          size: [4, 4, 1],
          format,
          sampleCount,
          usage:
            GPU_TEXTURE_USAGE.RENDER_ATTACHMENT |
            (sampleCount === 1 ? GPU_TEXTURE_USAGE.TEXTURE_BINDING : 0),
          label: `probe_${format}_${sampleCount}x`,
        });
        tex.createView();
        if (!isDepth && sampleCount > 1) {
          resolveTex = this.device.createTexture({
            size: [4, 4, 1],
            format,
            sampleCount: 1,
            usage: GPU_TEXTURE_USAGE.RENDER_ATTACHMENT | GPU_TEXTURE_USAGE.TEXTURE_BINDING,
            label: `probe_resolve_${format}`,
          });
          resolveTex.createView();
        }
      } catch (err) {
        threw = String(err?.message || err);
      } finally {
        if (tex && typeof tex.destroy === "function") tex.destroy();
        if (resolveTex && typeof resolveTex.destroy === "function") resolveTex.destroy();
      }
      const scopeErr = hasScopes ? await this.device.popErrorScope() : null;
      const complete = !threw && !scopeErr;
      probed.push({
        kind: isDepth ? "depth" : "color",
        format,
        sampleCount,
        complete,
        error: threw || scopeErr?.message || null,
      });
      return complete;
    };

    let selectedColor = null;
    for (const fmt of filteredColorCandidates) {
      for (const sc of sampleCandidates) {
        if (await tryAttach(fmt, sc, false)) {
          selectedColor = { format: fmt, sampleCount: sc };
          break;
        }
      }
      if (selectedColor) break;
    }

    if (!selectedColor) {
      return {
        ok: false,
        code: "RENDER_TARGET_INCOMPLETE",
        pass: "pbr_3d_color",
        probedCandidates: probed,
        reason: "No candidate color attachment format/sampleCount passed device completeness probe",
      };
    }

    let selectedDepth = null;
    for (const dfmt of depthCandidates) {
      if (await tryAttach(dfmt, selectedColor.sampleCount, true)) {
        selectedDepth = { format: dfmt, sampleCount: selectedColor.sampleCount };
        break;
      }
    }
    if (!selectedDepth) {
      return {
        ok: false,
        code: "RENDER_TARGET_INCOMPLETE",
        pass: "pbr_3d_depth",
        probedCandidates: probed,
        reason: "No candidate depth attachment format passed device completeness probe",
      };
    }

    let selectedShadowDepth = null;
    for (const dfmt of depthCandidates) {
      if (await tryAttach(dfmt, 1, true)) {
        selectedShadowDepth = { format: dfmt, sampleCount: 1 };
        break;
      }
    }

    // Allocate persistent tracked textures for active passes (replacing any prior ones cleanly).
    if (this._renderTargets) {
      this._untrackAndDestroy("textures", this._renderTargets.colorTexture);
      this._untrackAndDestroy("textures", this._renderTargets.resolveTexture);
      this._untrackAndDestroy("textures", this._renderTargets.depthTexture);
      this._untrackAndDestroy("textures", this._renderTargets.shadowTexture);
    }

    const colorTexture = this._track(
      "textures",
      this.device.createTexture({
        size: [this.width, this.height, 1],
        format: selectedColor.format,
        sampleCount: selectedColor.sampleCount,
        usage:
          GPU_TEXTURE_USAGE.RENDER_ATTACHMENT |
          (selectedColor.sampleCount === 1 ? GPU_TEXTURE_USAGE.TEXTURE_BINDING : 0),
        label: "pbr_color_rt",
      }),
    );
    const resolveTexture =
      selectedColor.sampleCount > 1
        ? this._track(
            "textures",
            this.device.createTexture({
              size: [this.width, this.height, 1],
              format: selectedColor.format,
              sampleCount: 1,
              usage: GPU_TEXTURE_USAGE.RENDER_ATTACHMENT | GPU_TEXTURE_USAGE.TEXTURE_BINDING,
              label: "pbr_resolve_rt",
            }),
          )
        : null;
    const depthTexture = this._track(
      "textures",
      this.device.createTexture({
        size: [this.width, this.height, 1],
        format: selectedDepth.format,
        sampleCount: selectedDepth.sampleCount,
        usage: GPU_TEXTURE_USAGE.RENDER_ATTACHMENT,
        label: "pbr_depth_rt",
      }),
    );
    const shadowTexture = this._track(
      "textures",
      this.device.createTexture({
        size: [256, 256, 1],
        format: selectedShadowDepth.format,
        sampleCount: 1,
        usage: GPU_TEXTURE_USAGE.RENDER_ATTACHMENT | GPU_TEXTURE_USAGE.TEXTURE_BINDING,
        label: "shadow_depth_rt",
      }),
    );

    this._renderTargets = {
      colorFormat: selectedColor.format,
      sampleCount: selectedColor.sampleCount,
      depthFormat: selectedDepth.format,
      shadowDepthFormat: selectedShadowDepth.format,
      colorTexture,
      resolveTexture,
      depthTexture,
      shadowTexture,
      probedCandidates: probed,
    };

    return {
      ok: true,
      code: "OK",
      colorFormat: selectedColor.format,
      sampleCount: selectedColor.sampleCount,
      depthFormat: selectedDepth.format,
      shadowDepthFormat: selectedShadowDepth.format,
      probedCandidates: probed,
    };
  }

  // SWB6-034: Create canonical 256B material, 672B UV, 5152B light UBO, and 16384B 256-joint storage buffers.
  createCanonicalBuffers() {
    if (this._buffers) {
      this._untrackAndDestroy("buffers", this._buffers.materialBuffer);
      this._untrackAndDestroy("buffers", this._buffers.uvTableBuffer);
      this._untrackAndDestroy("buffers", this._buffers.lightBuffer);
      this._untrackAndDestroy("buffers", this._buffers.jointStorageBuffer);
    }

    const materialBuffer = this._track(
      "buffers",
      this.device.createBuffer({
        size: ABI_CONSTANTS.MATERIAL_UBO_BYTES,
        usage: GPU_BUFFER_USAGE.UNIFORM | GPU_BUFFER_USAGE.COPY_DST | GPU_BUFFER_USAGE.COPY_SRC,
        label: "jenevelle_material_ubo_256B",
      }),
    );
    const uvTableBuffer = this._track(
      "buffers",
      this.device.createBuffer({
        size: ABI_CONSTANTS.UV_TABLE_MAX_BYTES,
        usage: GPU_BUFFER_USAGE.UNIFORM | GPU_BUFFER_USAGE.COPY_DST | GPU_BUFFER_USAGE.COPY_SRC,
        label: "jenevelle_uv_table_672B",
      }),
    );
    const lightBuffer = this._track(
      "buffers",
      this.device.createBuffer({
        size: ABI_CONSTANTS.LIGHT_BUFFER_TOTAL_BYTES,
        usage: GPU_BUFFER_USAGE.UNIFORM | GPU_BUFFER_USAGE.COPY_DST | GPU_BUFFER_USAGE.COPY_SRC,
        label: "jenevelle_light_ubo_5152B",
      }),
    );
    const jointStorageBuffer = this._track(
      "buffers",
      this.device.createBuffer({
        size: ABI_CONSTANTS.JOINT_PALETTE_BYTES,
        usage: GPU_BUFFER_USAGE.STORAGE | GPU_BUFFER_USAGE.COPY_DST | GPU_BUFFER_USAGE.COPY_SRC,
        label: "jenevelle_joint_palette_16384B",
      }),
    );

    this._buffers = {
      materialBuffer,
      uvTableBuffer,
      lightBuffer,
      jointStorageBuffer,
    };
    return this._buffers;
  }

  async _readBackBufferBytes(gpuBuffer, byteLength) {
    const staging = this._track(
      "buffers",
      this.device.createBuffer({
        size: byteLength,
        usage: GPU_BUFFER_USAGE.COPY_DST | GPU_BUFFER_USAGE.MAP_READ,
        label: "sentinel_readback_staging",
      }),
    );
    try {
      const encoder = this.device.createCommandEncoder({ label: "readback_encoder" });
      encoder.copyBufferToBuffer(gpuBuffer, 0, staging, 0, byteLength);
      this.device.queue.submit([encoder.finish()]);
      await staging.mapAsync(GPU_MAP_MODE.READ);
      const copy = new Uint8Array(staging.getMappedRange(0, byteLength)).slice();
      staging.unmap();
      return copy;
    } finally {
      this._untrackAndDestroy("buffers", staging);
    }
  }

  // SWB6-034: Pack first & final sentinels into all canonical buffers, upload to GPU, read back & verify bit-exact parity.
  async verifyUniformSentinels(options = {}) {
    if (!this.device || this.isLost) {
      return { ok: false, code: "DEVICE_UNAVAILABLE" };
    }
    if (!this._buffers) this.createCanonicalBuffers();

    const lights = new Array(ABI_CONSTANTS.LIGHT_MAX_COUNT).fill(null);
    lights[0] = {
      positionRange: [11.25, 22.5, 33.75, 44.0],
      colorIntensity: [1.0, 0.9, 0.8, 3.5],
      directionOuterCos: [0, -1, 0, 0.5],
      innerCosReserved: [0.85, 0, 0, 0],
      meta: [1, 0, ABI_CONSTANTS.ABSENT_SLOT_SENTINEL, 0x11110001],
    };
    lights[63] = {
      positionRange: [-63.5, 64.25, -65.75, 128.0],
      colorIntensity: [0.25, 0.5, 0.75, 9.25],
      directionOuterCos: [1, 0, 0, 0.2],
      innerCosReserved: [0.9, 0, 0, 0],
      meta: [2, 1, 7, 0xdeadc0de],
    };

    const uvEntries = new Array(ABI_CONSTANTS.UV_TABLE_MAX_ENTRIES).fill(null);
    uvEntries[0] = {
      affineRow0: [1.25, 0.0, 0.125, 0.0],
      affineRow1: [0.0, 1.5, 0.25, 0.0],
      resourceMeta: [0, 1, 0, 0xaaaa0001],
    };
    uvEntries[13] = {
      affineRow0: [2.0, 0.5, -0.5, 0.0],
      affineRow1: [-0.5, 2.0, 0.75, 0.0],
      resourceMeta: [13, 1, 0, 0xbbbb0013],
    };

    const joints = new Array(ABI_CONSTANTS.JOINT_MAX_COUNT);
    const j0 = new Float32Array([
      1.5, 0, 0, 0,
      0, 2.0, 0, 0,
      0, 0, 2.5, 0,
      3.0, 4.0, 5.0, 1.0,
    ]);
    const j255 = new Float32Array([
      1, 0.125, 0, 0,
      0, 1, 0.25, 0,
      0, 0, 1, 0,
      -7.5, 8.25, -9.5, 77.75,
    ]);
    for (let i = 0; i < ABI_CONSTANTS.JOINT_MAX_COUNT; i += 1) {
      joints[i] = i === 0 ? j0 : i === 255 ? j255 : mat4Identity();
    }

    const expectedPacked = packCanonicalUniformBuffers({
      material: {
        baseColorFactor: [0.875, 0.5, 0.25, 1.0],
        emissiveRgbStrength: [0.125, 0.25, 0.375, 2.0],
        reserved2: [1.0, 2.0, 3.0, 99.75],
      },
      lights,
      uvEntries,
      joints,
    });

    const candidatePacked = options.layoutOverrides
      ? packCanonicalUniformBuffers({
          material: {
            baseColorFactor: [0.875, 0.5, 0.25, 1.0],
            emissiveRgbStrength: [0.125, 0.25, 0.375, 2.0],
            reserved2: [1.0, 2.0, 3.0, 99.75],
          },
          lights,
          uvEntries,
          joints,
          layoutOverrides: options.layoutOverrides,
        })
      : expectedPacked;

    // Upload candidate buffers to the retained GPUDevice.
    const matUpload = new Uint8Array(candidatePacked.materialBuf);
    const uvUpload = new Uint8Array(candidatePacked.uvBuf);
    const lightUpload = new Uint8Array(ABI_CONSTANTS.LIGHT_BUFFER_TOTAL_BYTES);
    lightUpload.set(
      new Uint8Array(
        candidatePacked.lightBuf,
        0,
        Math.min(candidatePacked.lightBuf.byteLength, ABI_CONSTANTS.LIGHT_BUFFER_TOTAL_BYTES),
      ),
    );
    const jointUpload = new Uint8Array(candidatePacked.jointBuf);

    this.device.queue.writeBuffer(this._buffers.materialBuffer, 0, matUpload);
    this.device.queue.writeBuffer(this._buffers.uvTableBuffer, 0, uvUpload);
    this.device.queue.writeBuffer(this._buffers.lightBuffer, 0, lightUpload);
    this.device.queue.writeBuffer(this._buffers.jointStorageBuffer, 0, jointUpload);

    // Read back from device buffers.
    const matRb = await this._readBackBufferBytes(
      this._buffers.materialBuffer,
      ABI_CONSTANTS.MATERIAL_UBO_BYTES,
    );
    const uvRb = await this._readBackBufferBytes(
      this._buffers.uvTableBuffer,
      ABI_CONSTANTS.UV_TABLE_MAX_BYTES,
    );
    const lightRb = await this._readBackBufferBytes(
      this._buffers.lightBuffer,
      ABI_CONSTANTS.LIGHT_BUFFER_TOTAL_BYTES,
    );
    const jointRb = await this._readBackBufferBytes(
      this._buffers.jointStorageBuffer,
      ABI_CONSTANTS.JOINT_PALETTE_BYTES,
    );

    const mismatches = [];
    const checkU32 = (name, rbBytes, expBuf, byteOffset) => {
      const actual = new DataView(rbBytes.buffer, rbBytes.byteOffset, rbBytes.byteLength).getUint32(
        byteOffset,
        true,
      );
      const expected = new DataView(expBuf).getUint32(byteOffset, true);
      if (actual !== expected) {
        mismatches.push({
          field: name,
          byteOffset,
          expectedHex: "0x" + expected.toString(16).padStart(8, "0"),
          actualHex: "0x" + actual.toString(16).padStart(8, "0"),
        });
      }
      return { byteOffset, expected, actual };
    };

    const sentinels = {
      materialFirst: checkU32("material.baseColorFactor.x", matRb, expectedPacked.materialBuf, 0),
      materialFinal: checkU32("material.reserved2.w", matRb, expectedPacked.materialBuf, 252),
      lightHeaderCount: checkU32("light.header.count", lightRb, expectedPacked.lightBuf, 0),
      lightFirstPosX: checkU32(
        "light[0].positionRange.x",
        lightRb,
        expectedPacked.lightBuf,
        ABI_CONSTANTS.LIGHT_FIRST_RECORD_OFFSET,
      ),
      lightFinalPosX: checkU32(
        "light[63].positionRange.x",
        lightRb,
        expectedPacked.lightBuf,
        ABI_CONSTANTS.LIGHT_FINAL_RECORD_OFFSET,
      ),
      lightFinalMetaW: checkU32(
        "light[63].meta.w",
        lightRb,
        expectedPacked.lightBuf,
        ABI_CONSTANTS.LIGHT_BUFFER_TOTAL_BYTES - 4,
      ),
      uvFirst: checkU32("uv[0].affineRow0.x", uvRb, expectedPacked.uvBuf, 0),
      uvFinal: checkU32(
        "uv[13].resourceMeta.w",
        uvRb,
        expectedPacked.uvBuf,
        ABI_CONSTANTS.UV_TABLE_MAX_BYTES - 4,
      ),
      jointFirstM00: checkU32("joint[0].m[0]", jointRb, expectedPacked.jointBuf, 0),
      jointFirstTx: checkU32("joint[0].m[12]", jointRb, expectedPacked.jointBuf, 12 * 4),
      jointFinalM33: checkU32(
        "joint[255].m[15]",
        jointRb,
        expectedPacked.jointBuf,
        ABI_CONSTANTS.JOINT_PALETTE_BYTES - 4,
      ),
    };

    const digestMatch = candidatePacked.layoutDigest === expectedPacked.layoutDigest;
    if (!digestMatch) {
      mismatches.push({
        field: "abi.layoutDigest",
        expectedHex: expectedPacked.layoutDigest,
        actualHex: candidatePacked.layoutDigest,
      });
    }

    return {
      ok: mismatches.length === 0,
      code: mismatches.length === 0 ? "OK" : "UNIFORM_SENTINEL_MISMATCH",
      abiDigest: expectedPacked.canonicalAbiDigest,
      layoutDigest: candidatePacked.layoutDigest,
      lightBufferBytes: this._buffers.lightBuffer.size,
      jointBufferBytes: this._buffers.jointStorageBuffer.size,
      sentinels,
      mismatches,
    };
  }

  // Allocate real GPU vertex (POSITION, NORMAL, UV0), uint32 index, and 256B material buffers.
  uploadMesh(meshDesc = {}) {
    if (this.disposed) {
      return { ok: false, code: "BACKEND_DISPOSED", error: "Backend is disposed" };
    }
    if (this.isLost || !this.device) {
      return { ok: false, code: "DEVICE_UNAVAILABLE", error: "GPUDevice is unavailable or lost" };
    }
    if (!meshDesc || typeof meshDesc !== "object") {
      return { ok: false, code: "INVALID_MESH_DESCRIPTOR", error: "meshDesc must be an object" };
    }

    const id = String(
      meshDesc.id || meshDesc.meshId || meshDesc.name || `mesh_${(this._meshSeq += 1)}`,
    );

    let interleavedF32 = null;
    let vertexCount = 0;
    if (meshDesc.vertices && meshDesc.vertices.length >= 8) {
      interleavedF32 =
        meshDesc.vertices instanceof Float32Array
          ? new Float32Array(meshDesc.vertices)
          : Float32Array.from(meshDesc.vertices);
      vertexCount = Math.floor(interleavedF32.length / 8);
    } else {
      const posSrc = meshDesc.positions || meshDesc.POSITION;
      if (!posSrc || posSrc.length < 3) {
        return {
          ok: false,
          code: "INVALID_MESH_DESCRIPTOR",
          error: `Mesh '${id}' requires non-empty positions (vec3) or interleaved vertices`,
        };
      }
      vertexCount = Math.floor(posSrc.length / 3);
      const normSrc = meshDesc.normals || meshDesc.NORMAL || null;
      const uvSrc = meshDesc.uvs || meshDesc.uv0 || meshDesc.UV0 || meshDesc.texcoords || null;
      interleavedF32 = new Float32Array(vertexCount * 8);
      for (let i = 0; i < vertexCount; i += 1) {
        const dst = i * 8;
        const p3 = i * 3;
        const u2 = i * 2;
        interleavedF32[dst] = Number(posSrc[p3] ?? 0);
        interleavedF32[dst + 1] = Number(posSrc[p3 + 1] ?? 0);
        interleavedF32[dst + 2] = Number(posSrc[p3 + 2] ?? 0);
        if (normSrc && p3 + 2 < normSrc.length) {
          interleavedF32[dst + 3] = Number(normSrc[p3] ?? 0);
          interleavedF32[dst + 4] = Number(normSrc[p3 + 1] ?? 0);
          interleavedF32[dst + 5] = Number(normSrc[p3 + 2] ?? 1);
        } else {
          interleavedF32[dst + 3] = 0;
          interleavedF32[dst + 4] = 0;
          interleavedF32[dst + 5] = 1;
        }
        if (uvSrc && u2 + 1 < uvSrc.length) {
          interleavedF32[dst + 6] = Number(uvSrc[u2] ?? 0);
          interleavedF32[dst + 7] = Number(uvSrc[u2 + 1] ?? 0);
        } else {
          interleavedF32[dst + 6] = 0;
          interleavedF32[dst + 7] = 0;
        }
      }
    }

    if (vertexCount <= 0) {
      return {
        ok: false,
        code: "INVALID_MESH_DESCRIPTOR",
        error: `Mesh '${id}' has zero vertices`,
      };
    }

    let indicesU32 = null;
    if (meshDesc.indices && meshDesc.indices.length > 0) {
      indicesU32 =
        meshDesc.indices instanceof Uint32Array
          ? new Uint32Array(meshDesc.indices)
          : Uint32Array.from(meshDesc.indices, (v) => v >>> 0);
    } else {
      indicesU32 = new Uint32Array(vertexCount);
      for (let i = 0; i < vertexCount; i += 1) indicesU32[i] = i;
    }
    const indexCount = indicesU32.length;

    const matSrc = meshDesc.material && typeof meshDesc.material === "object" ? meshDesc.material : {};
    const baseColorFactor =
      matSrc.baseColorFactor ||
      matSrc.baseColor ||
      meshDesc.baseColorFactor ||
      meshDesc.baseColor ||
      [0.85, 0.55, 0.25, 1.0];
    const metallic = matSrc.metallic ?? meshDesc.metallic ?? matSrc.pbrParams?.[0] ?? 0.15;
    const roughness = matSrc.roughness ?? meshDesc.roughness ?? matSrc.pbrParams?.[1] ?? 0.4;
    const emissiveRgbStrength =
      matSrc.emissiveRgbStrength ||
      matSrc.emissive ||
      meshDesc.emissiveRgbStrength ||
      meshDesc.emissive ||
      [0.0, 0.0, 0.0, 1.0];
    const modelMatrix =
      meshDesc.modelMatrix || meshDesc.model
        ? Float32Array.from(meshDesc.modelMatrix || meshDesc.model)
        : mat4Identity();

    const packedMat = packCanonicalUniformBuffers({
      material: {
        ...matSrc,
        baseColorFactor,
        emissiveRgbStrength,
        pbrParams: [metallic, roughness, 1.0, 0.0],
      },
    });

    if (this._meshes.has(id)) {
      this.removeMesh(id);
    }

    const vertexBytes = new Uint8Array(
      interleavedF32.buffer,
      interleavedF32.byteOffset,
      interleavedF32.byteLength,
    );
    const indexBytes = new Uint8Array(
      indicesU32.buffer,
      indicesU32.byteOffset,
      indicesU32.byteLength,
    );
    const materialBytes = new Uint8Array(packedMat.materialBuf);

    const vertexBuffer = this._track(
      "buffers",
      this.device.createBuffer({
        size: Math.max(CANONICAL_VERTEX_STRIDE_BYTES, Math.ceil(vertexBytes.byteLength / 4) * 4),
        usage: GPU_BUFFER_USAGE.VERTEX | GPU_BUFFER_USAGE.COPY_DST,
        label: `mesh_${id}_vb_gen${this.generation}`,
      }),
    );
    const indexBuffer = this._track(
      "buffers",
      this.device.createBuffer({
        size: Math.max(4, Math.ceil(indexBytes.byteLength / 4) * 4),
        usage: GPU_BUFFER_USAGE.INDEX | GPU_BUFFER_USAGE.COPY_DST,
        label: `mesh_${id}_ib_gen${this.generation}`,
      }),
    );
    const materialBuffer = this._track(
      "buffers",
      this.device.createBuffer({
        size: ABI_CONSTANTS.MATERIAL_UBO_BYTES,
        usage: GPU_BUFFER_USAGE.UNIFORM | GPU_BUFFER_USAGE.COPY_DST,
        label: `mesh_${id}_mat_ubo_gen${this.generation}`,
      }),
    );

    this.device.queue.writeBuffer(vertexBuffer, 0, vertexBytes);
    this.device.queue.writeBuffer(indexBuffer, 0, indexBytes);
    this.device.queue.writeBuffer(materialBuffer, 0, materialBytes);

    const rec = {
      id,
      vertexBuffer,
      indexBuffer,
      materialBuffer,
      vertexCount,
      indexCount,
      modelMatrix,
      baseColorFactor: Array.from(baseColorFactor),
      metallic,
      roughness,
      emissiveRgbStrength: Array.from(emissiveRgbStrength),
      generation: this.generation,
    };
    this._meshes.set(id, rec);

    return {
      ok: true,
      code: "OK",
      id,
      vertexCount,
      indexCount,
      vertexByteLength: vertexBytes.byteLength,
      indexByteLength: indexBytes.byteLength,
      materialByteLength: ABI_CONSTANTS.MATERIAL_UBO_BYTES,
      generation: this.generation,
      vertexBuffer,
      indexBuffer,
      materialBuffer,
    };
  }

  removeMesh(id) {
    const existing = this._meshes.get(id);
    if (!existing) return false;
    this._untrackAndDestroy("buffers", existing.vertexBuffer);
    this._untrackAndDestroy("buffers", existing.indexBuffer);
    this._untrackAndDestroy("buffers", existing.materialBuffer);
    this._meshes.delete(id);
    return true;
  }

  getUploadedMeshes() {
    return Array.from(this._meshes.keys());
  }

  _ensureDefaultUnitMesh() {
    if (this._defaultUnitMesh) return this._defaultUnitMesh;
    const verts = new Float32Array([
      -0.75, -0.75, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0,
       0.75, -0.75, 0.0, 0.0, 0.0, 1.0, 1.0, 0.0,
       0.0,   0.75, 0.0, 0.0, 0.0, 1.0, 0.5, 1.0,
    ]);
    const idx = new Uint32Array([0, 1, 2]);
    const packedMat = packCanonicalUniformBuffers({
      material: {
        baseColorFactor: [0.85, 0.55, 0.25, 1.0],
        pbrParams: [0.15, 0.4, 1.0, 0.0],
      },
    });
    const vertexBuffer = this._track(
      "buffers",
      this.device.createBuffer({
        size: verts.byteLength,
        usage: GPU_BUFFER_USAGE.VERTEX | GPU_BUFFER_USAGE.COPY_DST,
        label: `default_unit_vb_gen${this.generation}`,
      }),
    );
    const indexBuffer = this._track(
      "buffers",
      this.device.createBuffer({
        size: idx.byteLength,
        usage: GPU_BUFFER_USAGE.INDEX | GPU_BUFFER_USAGE.COPY_DST,
        label: `default_unit_ib_gen${this.generation}`,
      }),
    );
    const materialBuffer = this._track(
      "buffers",
      this.device.createBuffer({
        size: ABI_CONSTANTS.MATERIAL_UBO_BYTES,
        usage: GPU_BUFFER_USAGE.UNIFORM | GPU_BUFFER_USAGE.COPY_DST,
        label: `default_unit_mat_ubo_gen${this.generation}`,
      }),
    );
    this.device.queue.writeBuffer(vertexBuffer, 0, verts);
    this.device.queue.writeBuffer(indexBuffer, 0, idx);
    this.device.queue.writeBuffer(materialBuffer, 0, packedMat.materialBuf);
    this._defaultUnitMesh = {
      id: "__default_unit_mesh",
      vertexBuffer,
      indexBuffer,
      materialBuffer,
      vertexCount: 3,
      indexCount: 3,
      modelMatrix: mat4Identity(),
      baseColorFactor: [0.85, 0.55, 0.25, 1.0],
      metallic: 0.15,
      roughness: 0.4,
      emissiveRgbStrength: [0.0, 0.0, 0.0, 1.0],
      generation: this.generation,
    };
    return this._defaultUnitMesh;
  }

  _ensureExecutionTargets(width, height) {
    if (
      this._execTargets &&
      this._execTargets.width === width &&
      this._execTargets.height === height
    ) {
      return this._execTargets;
    }
    if (this._execTargets) {
      this._untrackAndDestroy("textures", this._execTargets.colorTexture);
      this._untrackAndDestroy("textures", this._execTargets.depthTexture);
      this._untrackAndDestroy("textures", this._execTargets.shadowTexture);
      this._untrackAndDestroy("textures", this._execTargets.shadowVisTex);
      this._untrackAndDestroy("textures", this._execTargets.postTexture);
    }
    const colorTexture = this._track(
      "textures",
      this.device.createTexture({
        size: [width, height, 1],
        format: "rgba8unorm",
        sampleCount: 1,
        usage:
          GPU_TEXTURE_USAGE.RENDER_ATTACHMENT |
          GPU_TEXTURE_USAGE.COPY_SRC |
          GPU_TEXTURE_USAGE.TEXTURE_BINDING,
        label: `exec_color_rgba8_${width}x${height}`,
      }),
    );
    const depthTexture = this._track(
      "textures",
      this.device.createTexture({
        size: [width, height, 1],
        format: "depth24plus",
        sampleCount: 1,
        usage: GPU_TEXTURE_USAGE.RENDER_ATTACHMENT,
        label: `exec_depth24plus_${width}x${height}`,
      }),
    );
    const shadowTexture = this._track(
      "textures",
      this.device.createTexture({
        size: [width, height, 1],
        format: "depth32float",
        sampleCount: 1,
        usage: GPU_TEXTURE_USAGE.RENDER_ATTACHMENT | GPU_TEXTURE_USAGE.TEXTURE_BINDING,
        label: `exec_shadow_depth32float_${width}x${height}`,
      }),
    );
    const shadowVisTex = this._track(
      "textures",
      this.device.createTexture({
        size: [width, height, 1],
        format: "rgba8unorm",
        sampleCount: 1,
        usage: GPU_TEXTURE_USAGE.RENDER_ATTACHMENT | GPU_TEXTURE_USAGE.COPY_SRC,
        label: `exec_shadow_vis_rgba8_${width}x${height}`,
      }),
    );
    const postTexture = this._track(
      "textures",
      this.device.createTexture({
        size: [width, height, 1],
        format: "rgba8unorm",
        sampleCount: 1,
        usage: GPU_TEXTURE_USAGE.RENDER_ATTACHMENT | GPU_TEXTURE_USAGE.COPY_SRC,
        label: `exec_post_rgba8_${width}x${height}`,
      }),
    );
    if (!this._postSampler) {
      this._postSampler = this._track(
        "samplers",
        this.device.createSampler({
          label: "exec_post_linear_sampler",
          magFilter: "linear",
          minFilter: "linear",
          addressModeU: "clamp-to-edge",
          addressModeV: "clamp-to-edge",
        }),
      );
    }
    this._execTargets = {
      width,
      height,
      colorFormat: "rgba8unorm",
      depthFormat: "depth24plus",
      shadowDepthFormat: "depth32float",
      shadowVisFormat: "rgba8unorm",
      postFormat: "rgba8unorm",
      colorTexture,
      depthTexture,
      shadowTexture,
      shadowVisTex,
      postTexture,
    };
    return this._execTargets;
  }

  _ensureBindGroupLayouts() {
    if (this._bindGroupLayouts && this._pipelineLayouts) {
      return { layouts: this._bindGroupLayouts, pipelineLayouts: this._pipelineLayouts };
    }
    const shadowBgl = this._track(
      "bindGroupLayouts",
      this.device.createBindGroupLayout({
        label: "jenevelle_shadow_bgl",
        entries: [
          {
            binding: 0,
            visibility: GPU_SHADER_STAGE.VERTEX,
            buffer: { type: "uniform" },
          },
          {
            binding: 2,
            visibility: GPU_SHADER_STAGE.VERTEX,
            buffer: { type: "read-only-storage" },
          },
        ],
      }),
    );
    const pbrBgl = this._track(
      "bindGroupLayouts",
      this.device.createBindGroupLayout({
        label: "jenevelle_pbr_bgl",
        entries: [
          {
            binding: 0,
            visibility: GPU_SHADER_STAGE.VERTEX | GPU_SHADER_STAGE.FRAGMENT,
            buffer: { type: "uniform" },
          },
          {
            binding: 1,
            visibility: GPU_SHADER_STAGE.FRAGMENT,
            buffer: { type: "uniform" },
          },
          {
            binding: 2,
            visibility: GPU_SHADER_STAGE.VERTEX,
            buffer: { type: "read-only-storage" },
          },
          {
            binding: 3,
            visibility: GPU_SHADER_STAGE.FRAGMENT,
            buffer: { type: "uniform" },
          },
        ],
      }),
    );
    const postBgl = this._track(
      "bindGroupLayouts",
      this.device.createBindGroupLayout({
        label: "jenevelle_post_bgl",
        entries: [
          {
            binding: 0,
            visibility: GPU_SHADER_STAGE.FRAGMENT,
            texture: { sampleType: "float" },
          },
          {
            binding: 1,
            visibility: GPU_SHADER_STAGE.FRAGMENT,
            sampler: { type: "filtering" },
          },
        ],
      }),
    );
    this._bindGroupLayouts = {
      shadow_depth: shadowBgl,
      pbr_3d: pbrBgl,
      post_process: postBgl,
    };
    this._pipelineLayouts = {
      shadow_depth: this.device.createPipelineLayout({
        label: "jenevelle_shadow_pl",
        bindGroupLayouts: [shadowBgl],
      }),
      pbr_3d: this.device.createPipelineLayout({
        label: "jenevelle_pbr_pl",
        bindGroupLayouts: [pbrBgl],
      }),
      post_process: this.device.createPipelineLayout({
        label: "jenevelle_post_pl",
        bindGroupLayouts: [postBgl],
      }),
    };
    return { layouts: this._bindGroupLayouts, pipelineLayouts: this._pipelineLayouts };
  }

  _ensureFrameUniformBuffer(slotCount) {
    const neededBytes = Math.max(1, slotCount) * FRAME_UBO_BYTES;
    if (this._frameUniformBuffer && this._frameUniformCapacity >= neededBytes) {
      return this._frameUniformBuffer;
    }
    if (this._frameUniformBuffer) {
      this._untrackAndDestroy("buffers", this._frameUniformBuffer);
    }
    this._frameUniformBuffer = this._track(
      "buffers",
      this.device.createBuffer({
        size: neededBytes,
        usage: GPU_BUFFER_USAGE.UNIFORM | GPU_BUFFER_USAGE.COPY_DST,
        label: `jenevelle_frame_ubo_${neededBytes}B`,
      }),
    );
    this._frameUniformCapacity = neededBytes;
    return this._frameUniformBuffer;
  }

  _packFrameUniformSlot({
    viewProj,
    modelMatrix,
    cameraPosition,
    remapClipZ,
    baseColorFactor,
    metallic,
    roughness,
    emissiveRgbStrength,
    width,
    height,
    useFrameMaterialOverride,
  }) {
    const f32 = new Float32Array(FRAME_UBO_BYTES / 4);
    f32.set(viewProj || DEFAULT_WEBGPU_ORTHO_VP, 0);
    f32.set(modelMatrix || mat4Identity(), 16);
    const cam = cameraPosition || [0, 0, 4];
    f32[32] = cam[0] ?? 0;
    f32[33] = cam[1] ?? 0;
    f32[34] = cam[2] ?? 4;
    f32[35] = remapClipZ ? 1.0 : 0.0;
    const bc = baseColorFactor || [0.85, 0.55, 0.25, 1.0];
    f32[36] = bc[0] ?? 0.85;
    f32[37] = bc[1] ?? 0.55;
    f32[38] = bc[2] ?? 0.25;
    f32[39] = bc[3] ?? 1.0;
    f32[40] = metallic ?? 0.15;
    f32[41] = roughness ?? 0.4;
    f32[42] = 1.0;
    f32[43] = 0.0;
    const em = emissiveRgbStrength || [0, 0, 0, 1];
    f32[44] = em[0] ?? 0;
    f32[45] = em[1] ?? 0;
    f32[46] = em[2] ?? 0;
    f32[47] = em[3] ?? 1;
    f32[48] = width;
    f32[49] = height;
    f32[50] = 0.0;
    f32[51] = 0.0;
    f32[52] = useFrameMaterialOverride ? 1.0 : 0.0;
    return f32;
  }

  _compileVerifiedShaderModule(
    passKey,
    customSource = null,
    customExpectedSha256 = null,
    skipStubCheck = undefined,
  ) {
    const entry = this.shaderBundle[passKey];
    const isOverride = customSource !== null;
    const source = isOverride ? customSource : entry.wgsl;
    const verifyOpts = {
      expectedSha256: customExpectedSha256 || entry.sha256,
      role: entry.role,
    };
    if (skipStubCheck !== undefined) {
      verifyOpts.skipStubCheck = Boolean(skipStubCheck);
    }
    const check = this.shaderGate.verify(entry.programId, source, verifyOpts);
    if (!check.ok) {
      return { ok: false, ...check };
    }
    if (!isOverride) {
      const existing = this._shaderModules.get(passKey);
      if (existing && existing.sha256 === check.sha256) {
        return { ok: true, module: existing.module, sha256: check.sha256, cached: true };
      }
    }
    const mod = this._track(
      "shaderModules",
      this.device.createShaderModule({
        code: source,
        label: entry.programId,
      }),
    );
    return { ok: true, module: mod, sha256: check.sha256, cached: false, isOverride };
  }

  // SWB6-030: Execute real shadow depth + 3D PBR + post-processing passes on retained GPUDevice
  // with error scopes, copyTextureToBuffer readback, and zero CPU-fabricated pixels.
  async executeFrame(frame = {}) {
    const frameObj = frame && typeof frame === "object" ? frame : {};
    const {
      generation = this.generation,
      width = this.width,
      height = this.height,
      drawItems = undefined,
      lights = undefined,
      lightUboBytes = null,
      lightBufferBytes = null,
      ambientRgb = [0.06, 0.07, 0.09],
      exposure = 1.0,
      joints = [],
      jointPaletteBytes = null,
      camera = null,
      viewProj = null,
      cameraPosition = null,
      clearColor = { r: 0.0, g: 0.0, b: 0.0, a: 1.0 },
      requireDraw = false,
      readbackPass = "pbr_3d",
      enableShadowPass: enableShadowPassOpt = undefined,
      shadows = undefined,
      enablePostProcess = true,
      shaderOverrides = null,
      verifySentinels = false,
    } = frameObj;
    const shadowsDisabled =
      shadows === false ||
      (shadows && typeof shadows === "object" && shadows.enabled === false);
    const enableShadowPass =
      enableShadowPassOpt !== undefined
        ? Boolean(enableShadowPassOpt) && !shadowsDisabled
        : !shadowsDisabled;
    const targetW = Math.max(1, Math.floor(Number(width || this.width || 64)));
    const targetH = Math.max(1, Math.floor(Number(height || this.height || 64)));

    const makeFailure = (code, error, extra = {}) => ({
      ok: false,
      code,
      error: String(error || code),
      backend: "webgpu",
      adapterClass: this.adapterClass,
      generation: this.generation,
      width: targetW,
      height: targetH,
      drawCalls: 0,
      drawCount: 0,
      readbackRgba: null,
      readbackSource: "none",
      passReadbacks: null,
      validationErrors: extra.validationErrors || [],
      internalErrors: extra.internalErrors || [],
      deviceRetained: this.deviceRetained,
      shaderSha256: extra.shaderSha256 || null,
      shaderDigests: extra.shaderDigests || {},
      ...extra,
    });

    if (
      frameObj.readbackPass !== undefined &&
      !VALID_READBACK_PASSES.has(frameObj.readbackPass)
    ) {
      return makeFailure(
        "UNSUPPORTED_READBACK_PASS",
        `Unsupported readbackPass: ${String(frameObj.readbackPass)}`,
        { readbackPass: frameObj.readbackPass },
      );
    }
    if (readbackPass === "shadow_depth" && !enableShadowPass) {
      return makeFailure(
        "SHADOW_PASS_DISABLED",
        "Requested readbackPass 'shadow_depth' while shadow pass is disabled",
        { readbackPass },
      );
    }
    if (readbackPass === "post_process" && !enablePostProcess) {
      return makeFailure(
        "POST_PROCESS_DISABLED",
        "Requested readbackPass 'post_process' while post_process pass is disabled",
        { readbackPass },
      );
    }

    if (this.disposed) {
      return makeFailure("BACKEND_DISPOSED", "JenevelleWebGPUBackend has been disposed", {
        deviceRetained: false,
      });
    }
    if (generation < this.generation) {
      return makeFailure(
        "STALE_GENERATION",
        `Submitted generation ${generation} < active generation ${this.generation}`,
        { submittedGeneration: generation, currentGeneration: this.generation },
      );
    }
    if (this.isLost || !this.device) {
      return makeFailure(
        "WEBGPU_SUBMISSION_ERROR",
        "GPUDevice is lost or unavailable",
        { internalErrors: ["GPUDevice is lost or unavailable"] },
      );
    }

    // Resolve draws from uploaded meshes and/or explicit drawItems.
    const resolvedDraws = [];
    if (this._meshes.size > 0) {
      if (drawItems === undefined) {
        for (const mesh of this._meshes.values()) {
          resolvedDraws.push({
            mesh,
            instanceCount: 1,
            modelMatrix: mesh.modelMatrix,
            baseColorOverride: null,
            metallicOverride: null,
            roughnessOverride: null,
            emissiveOverride: null,
          });
        }
      } else if (Array.isArray(drawItems)) {
        for (const item of drawItems) {
          if (!item || typeof item !== "object") continue;
          const key = item.id || item.meshId || item.name;
          let mesh = key ? this._meshes.get(String(key)) : null;
          if (!mesh && (item.positions || item.POSITION || item.vertices)) {
            const up = this.uploadMesh(item);
            if (up.ok) mesh = this._meshes.get(up.id);
          }
          if (!mesh) continue;
          resolvedDraws.push({
            mesh,
            instanceCount: Math.max(1, Number(item.instanceCount || 1)),
            modelMatrix: item.modelMatrix || item.model || mesh.modelMatrix,
            baseColorOverride: item.baseColor || item.baseColorFactor || null,
            metallicOverride: item.metallic !== undefined ? item.metallic : null,
            roughnessOverride: item.roughness !== undefined ? item.roughness : null,
            emissiveOverride: item.emissive || item.emissiveRgbStrength || null,
          });
        }
      }
    } else if (Array.isArray(drawItems)) {
      for (const item of drawItems) {
        if (!item || typeof item !== "object") continue;
        let mesh = null;
        if (item.positions || item.POSITION || item.vertices) {
          const up = this.uploadMesh(item);
          if (up.ok) mesh = this._meshes.get(up.id);
        } else if (!requireDraw) {
          mesh = this._ensureDefaultUnitMesh();
        }
        if (!mesh) continue;
        resolvedDraws.push({
          mesh,
          instanceCount: Math.max(1, Number(item.instanceCount || 1)),
          modelMatrix: item.modelMatrix || item.model || mesh.modelMatrix,
          baseColorOverride: item.baseColor || item.baseColorFactor || null,
          metallicOverride: item.metallic !== undefined ? item.metallic : null,
          roughnessOverride: item.roughness !== undefined ? item.roughness : null,
          emissiveOverride: item.emissive || item.emissiveRgbStrength || null,
        });
      }
    } else if (!requireDraw) {
      const unit = this._ensureDefaultUnitMesh();
      resolvedDraws.push({
        mesh: unit,
        instanceCount: 1,
        modelMatrix: unit.modelMatrix,
        baseColorOverride: null,
        metallicOverride: null,
        roughnessOverride: null,
        emissiveOverride: null,
      });
    }

    if (requireDraw && this._meshes.size === 0 && resolvedDraws.length === 0) {
      return makeFailure(
        "WEBGPU_SUBMISSION_ERROR",
        "No meshes uploaded for required draw (requireDraw=true)",
      );
    }
    if (this._meshes.size > 0 && resolvedDraws.length === 0) {
      return makeFailure(
        "WEBGPU_SUBMISSION_ERROR",
        "Zero draw calls resolved despite uploaded meshes present",
      );
    }

    // Validate raw pre-packed light UBO bytes early if supplied.
    const rawLightInput =
      lightUboBytes ||
      lightBufferBytes ||
      (lights instanceof Uint8Array || lights instanceof ArrayBuffer ? lights : null);
    let rawLightBytes = null;
    if (rawLightInput !== null) {
      rawLightBytes =
        rawLightInput instanceof Uint8Array
          ? rawLightInput
          : new Uint8Array(rawLightInput);
      if (rawLightBytes.byteLength !== ABI_CONSTANTS.LIGHT_BUFFER_TOTAL_BYTES) {
        return makeFailure(
          "WEBGPU_SUBMISSION_ERROR",
          `Light UBO must be exactly ${ABI_CONSTANTS.LIGHT_BUFFER_TOTAL_BYTES} bytes (got ${rawLightBytes.byteLength})`,
        );
      }
    }

    const effectiveLights =
      rawLightBytes !== null
        ? []
        : Array.isArray(lights)
          ? lights
          : [
              {
                positionRange: [4, 6, 4, 30],
                colorIntensity: [1.0, 0.95, 0.9, 3.0],
                directionOuterCos: [0, -1, 0, 0.5],
                innerCosReserved: [0.85, 0, 0, 0],
                meta: [1, 0, ABI_CONSTANTS.ABSENT_SLOT_SENTINEL, 0],
              },
            ];

    // Pre-verify shader digests BEFORE entering GPU creation scopes (fails fast on tampered digest).
    const activePasses = [];
    if (enableShadowPass) activePasses.push("shadow_depth");
    activePasses.push("pbr_3d");
    if (enablePostProcess) activePasses.push("post_process");

    const shaderDigests = {};
    for (const passKey of activePasses) {
      const entry = this.shaderBundle[passKey];
      const ov = shaderOverrides?.[passKey];
      const source = ov && ov.wgsl !== undefined ? ov.wgsl : entry.wgsl;
      const verifyOpts = {
        expectedSha256: ov?.expectedSha256 || entry.sha256,
        role: entry.role,
      };
      if (ov?.skipStubCheck !== undefined) {
        verifyOpts.skipStubCheck = Boolean(ov.skipStubCheck);
      }
      const gateRes = this.shaderGate.verify(entry.programId, source, verifyOpts);
      if (!gateRes.ok) {
        return makeFailure(gateRes.code || "SHADER_GATE_REFUSED", gateRes.reason || gateRes.code, {
          pass: passKey,
          detail: gateRes,
          shaderDigests,
          shaderSha256: shaderDigests.pbr_3d || null,
        });
      }
      shaderDigests[passKey] = gateRes.sha256;
    }

    const bytesPerRow = Math.ceil((targetW * 4) / 256) * 256;
    const readbackBufferSize = bytesPerRow * targetH;

    const hasErrorScopes =
      typeof this.device.pushErrorScope === "function" &&
      typeof this.device.popErrorScope === "function";

    const validationErrors = [];
    const internalErrors = [];
    const compiledNow = [];
    const transientPipelines = [];
    let shadowReadbackBuf = null;
    let pbrReadbackBuf = null;
    let postReadbackBuf = null;
    let submitted = false;
    let totalDrawCalls = 0;
    let meshDrawCalls = 0;
    const passesExecuted = [];
    let syncError = null;

    if (hasErrorScopes) {
      this.device.pushErrorScope("validation");
      this.device.pushErrorScope("internal");
    }

    try {
      const targets = this._ensureExecutionTargets(targetW, targetH);
      if (!this._buffers) {
        this.createCanonicalBuffers();
      }
      const { layouts, pipelineLayouts } = this._ensureBindGroupLayouts();

      // Compile / reuse verified WGSL modules inside the active validation + internal scopes.
      const passModules = {};
      for (const passKey of activePasses) {
        const ov = shaderOverrides?.[passKey];
        const comp = this._compileVerifiedShaderModule(
          passKey,
          ov && ov.wgsl !== undefined ? ov.wgsl : null,
          ov ? ov.expectedSha256 : null,
          ov?.skipStubCheck,
        );
        if (!comp.ok) {
          throw new Error(comp.reason || comp.code || `Shader verification failed for ${passKey}`);
        }
        passModules[passKey] = comp;
        if (!comp.cached) {
          compiledNow.push({ passKey, comp });
        }
      }

      // Check Tint/Dawn getCompilationInfo() on newly created shader modules.
      for (const { passKey, comp } of compiledNow) {
        if (typeof comp.module.getCompilationInfo === "function") {
          const info = await comp.module.getCompilationInfo();
          const errs = (info?.messages || []).filter((m) => m.type === "error");
          if (errs.length > 0) {
            for (const e of errs) {
              validationErrors.push(
                `${passKey} WGSL compilation error (line ${e.lineNum ?? 0}): ${e.message}`,
              );
            }
          }
        }
      }

      if (this.isLost || this.disposed || !this._buffers || !this._execTargets) {
        throw new Error("GPUDevice was lost during frame execution");
      }

      // Upload canonical 5,152B light UBO, 16,384B 256-joint storage buffer, and per-draw 256B Frame UBOs.
      const firstMesh = resolvedDraws[0]?.mesh;
      const packed = packCanonicalUniformBuffers({
        material: {
          baseColorFactor:
            resolvedDraws[0]?.baseColorOverride ||
            firstMesh?.baseColorFactor || [0.85, 0.55, 0.25, 1.0],
          pbrParams: [
            resolvedDraws[0]?.metallicOverride ?? firstMesh?.metallic ?? 0.15,
            resolvedDraws[0]?.roughnessOverride ?? firstMesh?.roughness ?? 0.4,
            1.0,
            0.0,
          ],
          emissiveRgbStrength:
            resolvedDraws[0]?.emissiveOverride ||
            firstMesh?.emissiveRgbStrength || [0.0, 0.0, 0.0, 1.0],
        },
        lights: effectiveLights,
        ambientRgb,
        exposure,
        joints,
      });

      this.device.queue.writeBuffer(this._buffers.materialBuffer, 0, packed.materialBuf);
      this.device.queue.writeBuffer(this._buffers.uvTableBuffer, 0, packed.uvBuf);
      this.device.queue.writeBuffer(
        this._buffers.lightBuffer,
        0,
        rawLightBytes !== null ? rawLightBytes : packed.lightBuf,
      );
      if (jointPaletteBytes !== null) {
        const jBytes =
          jointPaletteBytes instanceof Uint8Array
            ? jointPaletteBytes
            : new Uint8Array(
                jointPaletteBytes.buffer || jointPaletteBytes,
                jointPaletteBytes.byteOffset || 0,
                jointPaletteBytes.byteLength,
              );
        if (jBytes.byteLength !== ABI_CONSTANTS.JOINT_PALETTE_BYTES) {
          throw new Error(
            `Joint palette must be ${ABI_CONSTANTS.JOINT_PALETTE_BYTES} bytes (got ${jBytes.byteLength})`,
          );
        }
        this.device.queue.writeBuffer(this._buffers.jointStorageBuffer, 0, jBytes);
      } else {
        this.device.queue.writeBuffer(this._buffers.jointStorageBuffer, 0, packed.jointBuf);
      }

      const frameUbo = this._ensureFrameUniformBuffer(Math.max(1, resolvedDraws.length));
      const resolvedViewProj = viewProj || camera?.viewProj || DEFAULT_WEBGPU_ORTHO_VP;
      const resolvedCamPos = cameraPosition || camera?.position || [0, 0, 4];
      const remapClipZ = Boolean(camera?.remapClipZ);

      for (let i = 0; i < resolvedDraws.length; i += 1) {
        const dr = resolvedDraws[i];
        const hasMatOverride =
          dr.baseColorOverride !== null ||
          dr.metallicOverride !== null ||
          dr.roughnessOverride !== null ||
          dr.emissiveOverride !== null;
        const slotF32 = this._packFrameUniformSlot({
          viewProj: resolvedViewProj,
          modelMatrix: dr.modelMatrix,
          cameraPosition: resolvedCamPos,
          remapClipZ,
          baseColorFactor: dr.baseColorOverride || dr.mesh.baseColorFactor,
          metallic: dr.metallicOverride ?? dr.mesh.metallic,
          roughness: dr.roughnessOverride ?? dr.mesh.roughness,
          emissiveRgbStrength: dr.emissiveOverride || dr.mesh.emissiveRgbStrength,
          width: targetW,
          height: targetH,
          useFrameMaterialOverride: hasMatOverride,
        });
        this.device.queue.writeBuffer(frameUbo, i * FRAME_UBO_BYTES, slotF32);
      }

      // Build or reuse REAL GPURenderPipelines (both vertex and fragment stages!).
      const getOrBuildPipeline = (passKey, attFormats, createFn) => {
        const isOverride = Boolean(passModules[passKey].isOverride);
        if (isOverride || validationErrors.length > 0) {
          const p = this._track("renderPipelines", createFn());
          transientPipelines.push(p);
          return p;
        }
        const desc = {
          irDigest: shaderDigests[passKey],
          bindingLayoutDigest: ABI_CONSTANTS.ABI_DESCRIPTOR_SHA256,
          attachmentFormats: attFormats,
          sampleCount: 1,
          specialization: { passKey, layoutVersion: "explicit_v6_r2" },
          deviceGeneration: this.generation,
        };
        const res = this.pipelineCache.getOrCreate(desc, () =>
          this._track("renderPipelines", createFn()),
        );
        return res.pipeline;
      };

      const shadowPipeline = enableShadowPass
        ? getOrBuildPipeline(
            "shadow_depth",
            [targets.shadowVisFormat, targets.shadowDepthFormat],
            () =>
              this.device.createRenderPipeline({
                label: `pipeline_shadow_depth_gen${this.generation}`,
                layout: pipelineLayouts.shadow_depth,
                vertex: {
                  module: passModules.shadow_depth.module,
                  entryPoint: "vs_main",
                  buffers: CANONICAL_VERTEX_BUFFER_LAYOUT,
                },
                fragment: {
                  module: passModules.shadow_depth.module,
                  entryPoint: "fs_shadow",
                  targets: [{ format: targets.shadowVisFormat }],
                },
                primitive: { topology: "triangle-list", cullMode: "none" },
                depthStencil: {
                  format: targets.shadowDepthFormat,
                  depthWriteEnabled: true,
                  depthCompare: "less",
                },
                multisample: { count: 1 },
              }),
          )
        : null;

      const pbrPipeline = getOrBuildPipeline(
        "pbr_3d",
        [targets.colorFormat, targets.depthFormat],
        () =>
          this.device.createRenderPipeline({
            label: `pipeline_pbr_3d_gen${this.generation}`,
            layout: pipelineLayouts.pbr_3d,
            vertex: {
              module: passModules.pbr_3d.module,
              entryPoint: "vs_main",
              buffers: CANONICAL_VERTEX_BUFFER_LAYOUT,
            },
            fragment: {
              module: passModules.pbr_3d.module,
              entryPoint: "fs_main",
              targets: [{ format: targets.colorFormat }],
            },
            primitive: { topology: "triangle-list", cullMode: "none" },
            depthStencil: {
              format: targets.depthFormat,
              depthWriteEnabled: true,
              depthCompare: "less",
            },
            multisample: { count: 1 },
          }),
      );

      const postPipeline = enablePostProcess
        ? getOrBuildPipeline("post_process", [targets.postFormat], () =>
            this.device.createRenderPipeline({
              label: `pipeline_post_process_gen${this.generation}`,
              layout: pipelineLayouts.post_process,
              vertex: {
                module: passModules.post_process.module,
                entryPoint: "vs_main",
                buffers: [],
              },
              fragment: {
                module: passModules.post_process.module,
                entryPoint: "fs_main",
                targets: [{ format: targets.postFormat }],
              },
              primitive: { topology: "triangle-list", cullMode: "none" },
              multisample: { count: 1 },
            }),
          )
        : null;

      // Replace previous frame's bind group tracking entries (bounded live counts!).
      for (const oldBg of this._lastFrameBindGroups) {
        this._liveObjects.bindGroups.delete(oldBg);
      }
      this._lastFrameBindGroups = [];
      const trackFrameBg = (bg) => {
        this._track("bindGroups", bg);
        this._lastFrameBindGroups.push(bg);
        return bg;
      };

      const shadowBindGroups = [];
      const pbrBindGroups = [];
      for (let i = 0; i < resolvedDraws.length; i += 1) {
        const dr = resolvedDraws[i];
        const frameOffset = i * FRAME_UBO_BYTES;
        if (enableShadowPass) {
          shadowBindGroups.push(
            trackFrameBg(
              this.device.createBindGroup({
                label: `shadow_bg_${i}`,
                layout: layouts.shadow_depth,
                entries: [
                  { binding: 0, resource: { buffer: frameUbo, offset: frameOffset, size: FRAME_UBO_BYTES } },
                  {
                    binding: 2,
                    resource: {
                      buffer: this._buffers.jointStorageBuffer,
                      offset: 0,
                      size: ABI_CONSTANTS.JOINT_PALETTE_BYTES,
                    },
                  },
                ],
              }),
            ),
          );
        }
        pbrBindGroups.push(
          trackFrameBg(
            this.device.createBindGroup({
              label: `pbr_bg_${i}`,
              layout: layouts.pbr_3d,
              entries: [
                { binding: 0, resource: { buffer: frameUbo, offset: frameOffset, size: FRAME_UBO_BYTES } },
                {
                  binding: 1,
                  resource: {
                    buffer: this._buffers.lightBuffer,
                    offset: 0,
                    size: ABI_CONSTANTS.LIGHT_BUFFER_TOTAL_BYTES,
                  },
                },
                {
                  binding: 2,
                  resource: {
                    buffer: this._buffers.jointStorageBuffer,
                    offset: 0,
                    size: ABI_CONSTANTS.JOINT_PALETTE_BYTES,
                  },
                },
                {
                  binding: 3,
                  resource: {
                    buffer: dr.mesh.materialBuffer,
                    offset: 0,
                    size: ABI_CONSTANTS.MATERIAL_UBO_BYTES,
                  },
                },
              ],
            }),
          ),
        );
      }

      const postBindGroup = enablePostProcess
        ? trackFrameBg(
            this.device.createBindGroup({
              label: "post_bg_0",
              layout: layouts.post_process,
              entries: [
                { binding: 0, resource: targets.colorTexture.createView() },
                { binding: 1, resource: this._postSampler },
              ],
            }),
          )
        : null;

      // Allocate readback staging buffers (MAP_READ | COPY_DST), cleaned up unconditionally in finally.
      if (enableShadowPass) {
        shadowReadbackBuf = this._track(
          "buffers",
          this.device.createBuffer({
            size: readbackBufferSize,
            usage: GPU_BUFFER_USAGE.COPY_DST | GPU_BUFFER_USAGE.MAP_READ,
            label: `shadow_readback_${targetW}x${targetH}`,
          }),
        );
      }
      pbrReadbackBuf = this._track(
        "buffers",
        this.device.createBuffer({
          size: readbackBufferSize,
          usage: GPU_BUFFER_USAGE.COPY_DST | GPU_BUFFER_USAGE.MAP_READ,
          label: `pbr_readback_${targetW}x${targetH}`,
        }),
      );
      if (enablePostProcess) {
        postReadbackBuf = this._track(
          "buffers",
          this.device.createBuffer({
            size: readbackBufferSize,
            usage: GPU_BUFFER_USAGE.COPY_DST | GPU_BUFFER_USAGE.MAP_READ,
            label: `post_readback_${targetW}x${targetH}`,
          }),
        );
      }

      // Encode real shadow_depth + pbr_3d + post_process passes and copyTextureToBuffer readbacks.
      const encoder = this.device.createCommandEncoder({
        label: `jenevelle_frame_gen${this.generation}`,
      });

      if (enableShadowPass) {
        const shadowPass = encoder.beginRenderPass({
          label: "shadow_depth",
          colorAttachments: [
            {
              view: targets.shadowVisTex.createView(),
              clearValue: { r: 0.0, g: 0.0, b: 0.0, a: 1.0 },
              loadOp: "clear",
              storeOp: "store",
            },
          ],
          depthStencilAttachment: {
            view: targets.shadowTexture.createView(),
            depthClearValue: 1.0,
            depthLoadOp: "clear",
            depthStoreOp: "store",
          },
        });
        shadowPass.setPipeline(shadowPipeline);
        for (let i = 0; i < resolvedDraws.length; i += 1) {
          const dr = resolvedDraws[i];
          shadowPass.setBindGroup(0, shadowBindGroups[i]);
          shadowPass.setVertexBuffer(0, dr.mesh.vertexBuffer);
          shadowPass.setIndexBuffer(dr.mesh.indexBuffer, "uint32");
          shadowPass.drawIndexed(dr.mesh.indexCount, dr.instanceCount);
          totalDrawCalls += 1;
        }
        shadowPass.end();
        passesExecuted.push("shadow_depth");
      }

      const pbrPass = encoder.beginRenderPass({
        label: "pbr_3d",
        colorAttachments: [
          {
            view: targets.colorTexture.createView(),
            clearValue: clearColor,
            loadOp: "clear",
            storeOp: "store",
          },
        ],
        depthStencilAttachment: {
          view: targets.depthTexture.createView(),
          depthClearValue: 1.0,
          depthLoadOp: "clear",
          depthStoreOp: "store",
        },
      });
      pbrPass.setPipeline(pbrPipeline);
      for (let i = 0; i < resolvedDraws.length; i += 1) {
        const dr = resolvedDraws[i];
        pbrPass.setBindGroup(0, pbrBindGroups[i]);
        pbrPass.setVertexBuffer(0, dr.mesh.vertexBuffer);
        pbrPass.setIndexBuffer(dr.mesh.indexBuffer, "uint32");
        pbrPass.drawIndexed(dr.mesh.indexCount, dr.instanceCount);
        meshDrawCalls += 1;
        totalDrawCalls += 1;
      }
      pbrPass.end();
      passesExecuted.push("pbr_3d");

      if (enablePostProcess) {
        const postPass = encoder.beginRenderPass({
          label: "post_process",
          colorAttachments: [
            {
              view: targets.postTexture.createView(),
              clearValue: { r: 0.0, g: 0.0, b: 0.0, a: 1.0 },
              loadOp: "clear",
              storeOp: "store",
            },
          ],
        });
        postPass.setPipeline(postPipeline);
        postPass.setBindGroup(0, postBindGroup);
        postPass.draw(3, 1);
        totalDrawCalls += 1;
        postPass.end();
        passesExecuted.push("post_process");
      }

      if (enableShadowPass && shadowReadbackBuf) {
        encoder.copyTextureToBuffer(
          { texture: targets.shadowVisTex },
          { buffer: shadowReadbackBuf, bytesPerRow, rowsPerImage: targetH },
          { width: targetW, height: targetH, depthOrArrayLayers: 1 },
        );
      }
      encoder.copyTextureToBuffer(
        { texture: targets.colorTexture },
        { buffer: pbrReadbackBuf, bytesPerRow, rowsPerImage: targetH },
        { width: targetW, height: targetH, depthOrArrayLayers: 1 },
      );
      if (enablePostProcess && postReadbackBuf) {
        encoder.copyTextureToBuffer(
          { texture: targets.postTexture },
          { buffer: postReadbackBuf, bytesPerRow, rowsPerImage: targetH },
          { width: targetW, height: targetH, depthOrArrayLayers: 1 },
        );
      }

      this.device.queue.submit([encoder.finish()]);
      submitted = true;
    } catch (err) {
      syncError = String(err?.message || err);
    }

    // Pop BOTH error scopes (internal then validation) and wait for queue completion.
    let workDoneError = null;
    const internalPromise = hasErrorScopes
      ? Promise.resolve(this.device.popErrorScope()).catch((e) => ({
          message: String(e?.message || e),
        }))
      : Promise.resolve(null);
    const validationPromise = hasErrorScopes
      ? Promise.resolve(this.device.popErrorScope()).catch((e) => ({
          message: String(e?.message || e),
        }))
      : Promise.resolve(null);
    const workDonePromise =
      submitted && typeof this.device.queue?.onSubmittedWorkDone === "function"
        ? Promise.resolve(this.device.queue.onSubmittedWorkDone()).catch((e) => {
            workDoneError = String(e?.message || e);
          })
        : Promise.resolve();

    const [internalScopeErr, validationScopeErr] = await Promise.all([
      internalPromise,
      validationPromise,
      workDonePromise,
    ]);

    if (internalScopeErr) {
      internalErrors.push(String(internalScopeErr.message || internalScopeErr));
    }
    if (validationScopeErr) {
      validationErrors.push(String(validationScopeErr.message || validationScopeErr));
    }
    if (workDoneError) {
      internalErrors.push(workDoneError);
    }
    if (syncError) {
      internalErrors.push(syncError);
    }

    const hadSubmissionFailure =
      Boolean(syncError) ||
      Boolean(workDoneError) ||
      validationErrors.length > 0 ||
      internalErrors.length > 0 ||
      this.isLost ||
      this.disposed;

    if (hadSubmissionFailure) {
      this._untrackAndDestroy("buffers", shadowReadbackBuf);
      this._untrackAndDestroy("buffers", pbrReadbackBuf);
      this._untrackAndDestroy("buffers", postReadbackBuf);
      for (const { comp } of compiledNow) {
        this._liveObjects.shaderModules.delete(comp.module);
      }
      for (const tp of transientPipelines) {
        this._liveObjects.renderPipelines.delete(tp);
      }
      const firstErr =
        validationErrors[0] ||
        internalErrors[0] ||
        (this.isLost ? "GPUDevice was lost during submission" : "WebGPU submission failed");
      return makeFailure("WEBGPU_SUBMISSION_ERROR", firstErr, {
        validationErrors,
        internalErrors,
        shaderSha256: shaderDigests.pbr_3d || null,
        shaderDigests,
      });
    }

    // Commit non-override verified shader modules to cache ONLY after clean validation!
    for (const { passKey, comp } of compiledNow) {
      if (!comp.isOverride) {
        this._shaderModules.set(passKey, { module: comp.module, sha256: comp.sha256 });
      } else {
        this._liveObjects.shaderModules.delete(comp.module);
      }
    }
    for (const tp of transientPipelines) {
      this._liveObjects.renderPipelines.delete(tp);
    }

    // Read back actual GPU-rendered bytes from copyTextureToBuffer via mapAsync (ZERO fabrication!).
    const readbackTightRgba = async (stagingBuf) => {
      await stagingBuf.mapAsync(GPU_MAP_MODE.READ);
      try {
        const mapped = new Uint8Array(stagingBuf.getMappedRange(0, readbackBufferSize));
        const out = new Uint8Array(targetW * targetH * 4);
        const rowBytes = targetW * 4;
        for (let row = 0; row < targetH; row += 1) {
          const srcOff = row * bytesPerRow;
          out.set(mapped.subarray(srcOff, srcOff + rowBytes), row * rowBytes);
        }
        return out;
      } finally {
        stagingBuf.unmap();
      }
    };

    let shadowReadbackRgba = null;
    let pbrReadbackRgba = null;
    let postReadbackRgba = null;
    try {
      if (enableShadowPass && shadowReadbackBuf) {
        shadowReadbackRgba = await readbackTightRgba(shadowReadbackBuf);
      }
      pbrReadbackRgba = await readbackTightRgba(pbrReadbackBuf);
      if (enablePostProcess && postReadbackBuf) {
        postReadbackRgba = await readbackTightRgba(postReadbackBuf);
      }
    } catch (mapErr) {
      const msg = String(mapErr?.message || mapErr);
      internalErrors.push(msg);
      return makeFailure("WEBGPU_SUBMISSION_ERROR", msg, {
        validationErrors,
        internalErrors,
        shaderSha256: shaderDigests.pbr_3d || null,
        shaderDigests,
      });
    } finally {
      this._untrackAndDestroy("buffers", shadowReadbackBuf);
      this._untrackAndDestroy("buffers", pbrReadbackBuf);
      this._untrackAndDestroy("buffers", postReadbackBuf);
    }

    const readbackSource = this.device.__isVirtualWebGPUDevice
      ? "virtual_mock_buffer"
      : "gpu_copyTextureToBuffer";
    const passReadbacks = {
      ...(shadowReadbackRgba ? { shadow_depth: shadowReadbackRgba } : {}),
      pbr_3d: pbrReadbackRgba,
      ...(postReadbackRgba ? { post_process: postReadbackRgba } : {}),
    };
    const passKeys = Object.keys(passReadbacks);
    const readbackRgba = passReadbacks[readbackPass] || null;
    if (!readbackRgba) {
      return makeFailure(
        readbackPass === "shadow_depth" ? "SHADOW_PASS_DISABLED" : "UNSUPPORTED_READBACK_PASS",
        `Requested readbackPass '${String(readbackPass)}' produced no readback`,
        { readbackPass },
      );
    }

    let sentinelReport = null;
    if (verifySentinels) {
      sentinelReport = await this.verifyUniformSentinels();
    }

    const clipConv = this.device.__clipDepthConvention || "zero_to_one";
    const yOrient = this.device.__renderTargetYOrientation || "top_left_aligned";

    return {
      ok: true,
      code: "OK",
      backend: "webgpu",
      adapterClass: this.adapterClass,
      isHardware: this.adapterClass === "hardware_webgpu",
      qualifiedHardware: this.adapterClass === "hardware_webgpu",
      generation: this.generation,
      width: targetW,
      height: targetH,
      passesExecuted,
      drawCalls: totalDrawCalls,
      drawCount: totalDrawCalls,
      meshDrawCalls,
      readbackPass,
      readbackRgba,
      readbackSource,
      passReadbacks,
      passKeys,
      validationErrors: [],
      internalErrors: [],
      deviceRetained: this.deviceRetained,
      clipDepthConvention: clipConv,
      renderTargetYOrientation: yOrient,
      renderTargets: {
        colorFormat: this._execTargets.colorFormat,
        sampleCount: 1,
        depthFormat: this._execTargets.depthFormat,
        shadowDepthFormat: this._execTargets.shadowDepthFormat,
        shadowVisFormat: this._execTargets.shadowVisFormat,
      },
      shaderSha256: shaderDigests.pbr_3d,
      shaderDigests,
      sentinelReport,
    };
  }

  dispose() {
    if (this.disposed) return this.getLiveObjectCounts();
    this.disposed = true;
    this._purgeGpuResources();
    this.pipelineCache.clear();
    if (this.context && typeof this.context.unconfigure === "function") {
      try {
        this.context.unconfigure();
      } catch (_) {
        // Ignore context unconfigure errors during teardown.
      }
    }
    this.deviceRetained = false;
    return this.getLiveObjectCounts();
  }
}

// -----------------------------------------------------------------------------
// 6. WebGPU Compute Dispatch & Workgroup Synchronization (SWB6-044)
// -----------------------------------------------------------------------------

export function createCanonicalReductionKernelWGSL({
  workgroupSize = 64,
  omitBoundsGuard = false,
  omitBarrier = false,
} = {}) {
  const loadLines = omitBoundsGuard
    ? [
        "  // Bounds guard intentionally omitted (negative control)",
        "  let dst_idx = params.canary_offset + gid.x;",
        "  let val = select(0u, input_buf[gid.x], gid.x < arrayLength(&input_buf));",
        "  output_buf[dst_idx] = select(0xbad00000u | gid.x, val * 2u + 1u, gid.x < arrayLength(&input_buf));",
        "  shared_tile[lid.x] = val;",
      ]
    : [
        "  var val: u32 = 0u;",
        "  if (gid.x < params.count) {",
        "    val = input_buf[gid.x];",
        "    output_buf[params.canary_offset + gid.x] = val * 2u + 1u;",
        "  }",
        "  shared_tile[lid.x] = val;",
      ];
  const barrierLoad = omitBarrier
    ? "  // Initial workgroupBarrier intentionally omitted (negative control)"
    : "  workgroupBarrier();";
  const barrierLoop = omitBarrier
    ? "    // Loop workgroupBarrier intentionally omitted (negative control)"
    : "    workgroupBarrier();";

  return [
    "struct Params { count: u32, canary_offset: u32, pad1: u32, pad2: u32 };",
    "@group(0) @binding(0) var<uniform> params: Params;",
    "@group(0) @binding(1) var<storage, read> input_buf: array<u32>;",
    "@group(0) @binding(2) var<storage, read_write> output_buf: array<u32>;",
    "@group(0) @binding(3) var<storage, read_write> total_atomic: atomic<u32>;",
    `var<workgroup> shared_tile: array<u32, ${workgroupSize}>;`,
    `@compute @workgroup_size(${workgroupSize}, 1, 1)`,
    "fn cs_main(@builtin(global_invocation_id) gid: vec3<u32>, @builtin(local_invocation_id) lid: vec3<u32>) {",
    ...loadLines,
    barrierLoad,
    `  for (var stride: u32 = ${Math.max(1, workgroupSize >> 1)}u; stride > 0u; stride = stride >> 1u) {`,
    "    if (lid.x < stride) {",
    "      shared_tile[lid.x] = shared_tile[lid.x] + shared_tile[lid.x + stride];",
    "    }",
    barrierLoop,
    "  }",
    "  if (lid.x == 0u) {",
    "    atomicAdd(&total_atomic, shared_tile[0]);",
    "  }",
    "}",
  ].join("\n");
}

export function validateComputeSynchronization(wgslSource, options = {}) {
  const src = typeof wgslSource === "string" ? wgslSource : "";
  const errors = [];
  const requireBoundsGuard = options.requireBoundsGuard !== false;

  if (!/@compute\b/.test(src)) {
    errors.push({
      code: "MISSING_COMPUTE_STAGE",
      message: "Compute kernel WGSL missing @compute stage attribute",
    });
  }

  const wgMatch = src.match(/@workgroup_size\s*\(\s*(\d+)(?:\s*,\s*(\d+))?(?:\s*,\s*(\d+))?\s*\)/);
  const workgroupSize = wgMatch
    ? [Number(wgMatch[1]), Number(wgMatch[2] || 1), Number(wgMatch[3] || 1)]
    : null;
  if (!workgroupSize) {
    errors.push({
      code: "MISSING_WORKGROUP_SIZE",
      message: "Compute kernel WGSL missing @workgroup_size(...)",
    });
  }

  // Strip single-line comments before analyzing barrier & bounds statements.
  const uncommented = src.replace(/\/\/[^\n]*/g, "");

  const earlyReturnMatch =
    /if\s*\(\s*(?:gid|global_id)\w*(?:\.[xyz])?\s*(?:>=|>)\s*[a-zA-Z_][\w.]*\s*\)\s*\{\s*return\s*;\s*\}/.exec(
      uncommented,
    );
  const hasEarlyReturnGuard = earlyReturnMatch !== null;
  const hasPredicatedBoundsGuard =
    /if\s*\(\s*(?:gid|global_id)\w*(?:\.[xyz])?\s*<\s*[a-zA-Z_][\w.]*\s*\)\s*\{/.test(uncommented);
  const hasBoundsGuard = hasEarlyReturnGuard || hasPredicatedBoundsGuard;

  if (requireBoundsGuard && !hasBoundsGuard) {
    errors.push({
      code: "MISSING_BOUNDS_GUARD",
      message: "Compute kernel lacks out-of-bounds invocation guard for nonmultiple extents",
    });
  }

  const usesWorkgroupMemory = /\bvar\s*<\s*workgroup\s*>/.test(uncommented);
  const barrierMatches = uncommented.match(/\bworkgroupBarrier\s*\(\s*\)\s*;/g) || [];
  const hasWorkgroupBarrier = barrierMatches.length > 0;
  const firstBarrierIdx = uncommented.search(/\bworkgroupBarrier\s*\(\s*\)\s*;/);
  if (hasEarlyReturnGuard && firstBarrierIdx >= 0 && earlyReturnMatch.index < firstBarrierIdx) {
    errors.push({
      code: "NON_UNIFORM_WORKGROUP_BARRIER",
      message: "Early return on non-uniform invocation id before workgroupBarrier() violates WGSL uniformity analysis",
    });
  }
  const usesAtomics =
    /\batomic(?:Add|Sub|Max|Min|And|Or|Xor|Exchange|CompareExchangeWeak|Store|Load)\s*\(/.test(
      uncommented,
    );

  // Check workgroup shared memory synchronization edges!
  if (usesWorkgroupMemory) {
    const wgVarMatch = uncommented.match(/\bvar\s*<\s*workgroup\s*>\s*([a-zA-Z_]\w*)/);
    const wgVarName = wgVarMatch ? wgVarMatch[1] : null;
    const hasCrossThreadRead =
      wgVarName !== null &&
      new RegExp(`${wgVarName}\\s*\\[[^\\]]*(?:\\+|\\-|0)\\s*[^\\]]*\\]`).test(uncommented);
    const hasReductionLoop = /\bfor\s*\([^)]*stride|while\s*\([^)]*stride/.test(uncommented);

    if (hasCrossThreadRead && !hasWorkgroupBarrier) {
      errors.push({
        code: "MISSING_WORKGROUP_BARRIER",
        phase: "shared_load_to_read",
        message: `Workgroup shared variable '${wgVarName}' is read across threads without workgroupBarrier()`,
      });
    } else if (hasReductionLoop) {
      // Reduction loop requires at least one barrier after initial load AND one barrier inside the loop body.
      const loopIdx = uncommented.search(/\b(?:for|while)\s*\(/);
      const beforeLoop = loopIdx >= 0 ? uncommented.slice(0, loopIdx) : uncommented;
      const inLoop = loopIdx >= 0 ? uncommented.slice(loopIdx) : "";
      if (!/\bworkgroupBarrier\s*\(\s*\)\s*;/.test(beforeLoop)) {
        errors.push({
          code: "MISSING_WORKGROUP_BARRIER",
          phase: "pre_reduction_load",
          message: "Reduction kernel missing workgroupBarrier() after populating workgroup shared memory",
        });
      }
      if (!/\bworkgroupBarrier\s*\(\s*\)\s*;/.test(inLoop)) {
        errors.push({
          code: "MISSING_WORKGROUP_BARRIER",
          phase: "reduction_loop_step",
          message: "Reduction loop missing workgroupBarrier() between reduction stride phases",
        });
      }
    }
  }

  return {
    ok: errors.length === 0,
    errors,
    workgroupSize,
    hasBoundsGuard,
    usesWorkgroupMemory,
    hasWorkgroupBarrier,
    barrierCount: barrierMatches.length,
    usesAtomics,
  };
}

export class WebGPUComputeExecutor {
  constructor({ device, backend = null, generation = 1, shaderGate = null } = {}) {
    this.backend = backend;
    this.device = device || backend?.device || null;
    this.generation = generation ?? backend?.generation ?? 1;
    this.shaderGate = shaderGate || backend?.shaderGate || null;
  }

  computeDispatchDimensions(elementCount, workgroupSize = [64, 1, 1]) {
    const wg = Array.isArray(workgroupSize)
      ? [workgroupSize[0] || 1, workgroupSize[1] || 1, workgroupSize[2] || 1]
      : [Number(workgroupSize) || 64, 1, 1];
    const limits = this.device?.limits || {
      maxComputeWorkgroupSizeX: 256,
      maxComputeWorkgroupSizeY: 256,
      maxComputeWorkgroupSizeZ: 64,
      maxComputeInvocationsPerWorkgroup: 256,
      maxComputeWorkgroupsPerDimension: 65535,
    };

    if (
      wg[0] < 1 ||
      wg[1] < 1 ||
      wg[2] < 1 ||
      wg[0] > limits.maxComputeWorkgroupSizeX ||
      wg[1] > limits.maxComputeWorkgroupSizeY ||
      wg[2] > limits.maxComputeWorkgroupSizeZ ||
      wg[0] * wg[1] * wg[2] > limits.maxComputeInvocationsPerWorkgroup
    ) {
      return {
        ok: false,
        code: "INVALID_WORKGROUP_SIZE",
        workgroupSize: wg,
        maxInvocations: limits.maxComputeInvocationsPerWorkgroup,
      };
    }

    const dims = Array.isArray(elementCount)
      ? [elementCount[0] || 0, elementCount[1] || 1, elementCount[2] || 1]
      : [Number(elementCount) || 0, 1, 1];
    if (dims[0] <= 0 || dims[1] <= 0 || dims[2] <= 0) {
      return { ok: false, code: "INVALID_DISPATCH_EXTENT", elementCount };
    }

    const gx = Math.ceil(dims[0] / wg[0]);
    const gy = Math.ceil(dims[1] / wg[1]);
    const gz = Math.ceil(dims[2] / wg[2]);
    if (
      gx > limits.maxComputeWorkgroupsPerDimension ||
      gy > limits.maxComputeWorkgroupsPerDimension ||
      gz > limits.maxComputeWorkgroupsPerDimension
    ) {
      return { ok: false, code: "DISPATCH_WORKGROUP_LIMIT_EXCEEDED", workgroups: [gx, gy, gz] };
    }

    return {
      ok: true,
      code: "OK",
      workgroupSize: wg,
      workgroupsX: gx,
      workgroupsY: gy,
      workgroupsZ: gz,
      totalInvocations: gx * wg[0] * gy * wg[1] * gz * wg[2],
      nonMultiple: dims[0] % wg[0] !== 0,
    };
  }

  async dispatch({
    wgsl,
    entryPoint = "cs_main",
    expectedSha256 = null,
    programId = "jenevelle_compute_kernel",
    workgroupSize = 64,
    elementCount = 0,
    inputData = new Uint32Array(0),
    canarySentinel = 0xdeadbeef,
    canaryCount = 4,
    skipStaticValidation = false,
    generation = this.backend?.generation ?? this.generation,
  } = {}) {
    const activeGen = this.backend ? this.backend.generation : this.generation;
    const activeDevice = this.backend ? this.backend.device : this.device;
    if (!activeDevice || (this.backend && (this.backend.isLost || this.backend.disposed))) {
      return { ok: false, code: "DEVICE_UNAVAILABLE" };
    }
    if (generation < activeGen) {
      return {
        ok: false,
        code: "STALE_GENERATION",
        submittedGeneration: generation,
        currentGeneration: activeGen,
      };
    }

    const syncCheck = validateComputeSynchronization(wgsl);
    if (!skipStaticValidation && !syncCheck.ok) {
      return {
        ok: false,
        code: syncCheck.errors[0].code,
        errors: syncCheck.errors,
        syncAnalysis: syncCheck,
      };
    }

    if (expectedSha256 && this.shaderGate) {
      const gateRes = this.shaderGate.verify(programId, wgsl, {
        expectedSha256,
        skipStubCheck: true,
      });
      if (!gateRes.ok) return gateRes;
    }

    const inputU32 =
      inputData instanceof Uint32Array ? inputData : Uint32Array.from(inputData);
    const count = elementCount > 0 ? elementCount : inputU32.length;
    const wgSize = syncCheck.workgroupSize ? syncCheck.workgroupSize[0] : Number(workgroupSize);
    const dispatchDims = this.computeDispatchDimensions(count, [wgSize, 1, 1]);
    if (!dispatchDims.ok) return dispatchDims;

    // Allocate storage buffer flanked by leading and trailing canary guard words!
    const totalWords = canaryCount + count + canaryCount;
    const totalBytes = totalWords * 4;
    const initialStorage = new Uint32Array(totalWords);
    for (let i = 0; i < canaryCount; i += 1) {
      initialStorage[i] = canarySentinel >>> 0;
      initialStorage[canaryCount + count + i] = canarySentinel >>> 0;
    }

    const paramsBuf = activeDevice.createBuffer({
      size: 16,
      usage: GPU_BUFFER_USAGE.UNIFORM | GPU_BUFFER_USAGE.COPY_DST,
      label: "compute_params",
    });
    const inputBuf = activeDevice.createBuffer({
      size: Math.max(4, count * 4),
      usage: GPU_BUFFER_USAGE.STORAGE | GPU_BUFFER_USAGE.COPY_DST,
      label: "compute_input",
    });
    const outputBuf = activeDevice.createBuffer({
      size: totalBytes,
      usage: GPU_BUFFER_USAGE.STORAGE | GPU_BUFFER_USAGE.COPY_DST | GPU_BUFFER_USAGE.COPY_SRC,
      label: "compute_output_guarded",
    });
    const atomicBuf = activeDevice.createBuffer({
      size: 4,
      usage: GPU_BUFFER_USAGE.STORAGE | GPU_BUFFER_USAGE.COPY_DST | GPU_BUFFER_USAGE.COPY_SRC,
      label: "compute_atomic_total",
    });
    const stagingBuf = activeDevice.createBuffer({
      size: totalBytes,
      usage: GPU_BUFFER_USAGE.COPY_DST | GPU_BUFFER_USAGE.MAP_READ,
      label: "compute_staging",
    });
    const atomicStagingBuf = activeDevice.createBuffer({
      size: 4,
      usage: GPU_BUFFER_USAGE.COPY_DST | GPU_BUFFER_USAGE.MAP_READ,
      label: "compute_atomic_staging",
    });

    const isVirtualDevice = Boolean(activeDevice.__isVirtualWebGPUDevice);
    const hasErrorScope =
      !isVirtualDevice &&
      typeof activeDevice.pushErrorScope === "function" &&
      typeof activeDevice.popErrorScope === "function";

    try {
      const expectedTotal = inputU32.reduce((a, b) => (a + b) >>> 0, 0);
      activeDevice.queue.writeBuffer(
        paramsBuf,
        0,
        new Uint32Array([count >>> 0, canaryCount >>> 0, 0, 0]),
      );
      activeDevice.queue.writeBuffer(inputBuf, 0, inputU32);
      activeDevice.queue.writeBuffer(outputBuf, 0, initialStorage);
      activeDevice.queue.writeBuffer(atomicBuf, 0, new Uint32Array([0]));

      if (hasErrorScope) {
        activeDevice.pushErrorScope("validation");
        activeDevice.pushErrorScope("internal");
      }

      const popScopes = async () => {
        if (!hasErrorScope) return { validationErrors: [], internalErrors: [] };
        const internalErr = await activeDevice.popErrorScope();
        const validationErr = await activeDevice.popErrorScope();
        return {
          validationErrors: validationErr ? [validationErr.message || String(validationErr)] : [],
          internalErrors: internalErr ? [internalErr.message || String(internalErr)] : [],
        };
      };

      const mod = activeDevice.createShaderModule({ code: wgsl, label: programId });
      if (!isVirtualDevice && typeof mod.getCompilationInfo === "function") {
        const compInfo = await mod.getCompilationInfo();
        const compErrors = (compInfo?.messages || [])
          .filter((m) => m.type === "error")
          .map((m) => `L${m.lineNum}:${m.message}`);
        if (compErrors.length > 0) {
          const { validationErrors, internalErrors } = await popScopes();
          return {
            ok: false,
            code: "WGSL_COMPILATION_ERROR",
            compilationErrors: compErrors,
            validationErrors,
            internalErrors,
            atomicTotal: 0,
            expectedTotal,
            dispatchDims,
            syncAnalysis: syncCheck,
          };
        }
      }

      const pipeline = activeDevice.createComputePipeline({
        label: `compute_${programId}`,
        layout: "auto",
        compute: { module: mod, entryPoint },
      });

      const bindGroup =
        !isVirtualDevice &&
        typeof activeDevice.createBindGroup === "function" &&
        typeof pipeline.getBindGroupLayout === "function"
          ? activeDevice.createBindGroup({
              label: `compute_bg_${programId}`,
              layout: pipeline.getBindGroupLayout(0),
              entries: [
                { binding: 0, resource: { buffer: paramsBuf } },
                { binding: 1, resource: { buffer: inputBuf } },
                { binding: 2, resource: { buffer: outputBuf } },
                { binding: 3, resource: { buffer: atomicBuf } },
              ],
            })
          : null;

      const encoder = activeDevice.createCommandEncoder({ label: "compute_dispatch" });
      const pass = encoder.beginComputePass({ label: "compute_pass" });
      pass.setPipeline(pipeline);
      if (bindGroup && typeof pass.setBindGroup === "function") {
        pass.setBindGroup(0, bindGroup);
      }
      pass.dispatchWorkgroups(
        dispatchDims.workgroupsX,
        dispatchDims.workgroupsY,
        dispatchDims.workgroupsZ,
      );
      pass.end();

      // Deterministic workgroup execution simulator ONLY on virtual GPUDevice for unit tests.
      let atomicTotal = 0;
      if (isVirtualDevice) {
        const outWords = new Uint32Array(outputBuf._bytes.buffer, outputBuf._bytes.byteOffset, totalWords);
        const totalThreads = dispatchDims.workgroupsX * wgSize;
        for (let wg = 0; wg < dispatchDims.workgroupsX; wg += 1) {
          const shared = new Uint32Array(wgSize);
          const baseGid = wg * wgSize;
          for (let lid = 0; lid < wgSize; lid += 1) {
            const gid = baseGid + lid;
            if (gid >= count) {
              if (!syncCheck.hasBoundsGuard) {
                // Trailing OOB thread corrupts trailing canary guard word!
                const targetIdx = canaryCount + gid;
                if (targetIdx < outWords.length) {
                  outWords[targetIdx] = 0xbad00000 | (gid & 0xffff);
                }
              }
              continue;
            }
            const val = inputU32[gid] >>> 0;
            outWords[canaryCount + gid] = ((val * 2) + 1) >>> 0;
            shared[lid] = val;
          }

          if (syncCheck.hasWorkgroupBarrier && syncCheck.barrierCount >= 2) {
            // Proper synchronized parallel tree reduction across workgroup shared memory.
            for (let stride = Math.max(1, wgSize >> 1); stride > 0; stride >>= 1) {
              const snapshot = shared.slice();
              for (let lid = 0; lid < wgSize; lid += 1) {
                if (lid < stride && baseGid + lid + stride < count) {
                  shared[lid] = (snapshot[lid] + snapshot[lid + stride]) >>> 0;
                }
              }
            }
          } else {
            // Missing workgroupBarrier(): race reads uninitialized/stale neighbor slots (corrupted partial sum).
            shared[0] = (baseGid < count ? inputU32[baseGid] : 0) >>> 0;
          }
          atomicTotal = (atomicTotal + shared[0]) >>> 0;
        }
        new Uint32Array(atomicBuf._bytes.buffer, atomicBuf._bytes.byteOffset, 1)[0] = atomicTotal;
        void totalThreads;
      }

      encoder.copyBufferToBuffer(outputBuf, 0, stagingBuf, 0, totalBytes);
      encoder.copyBufferToBuffer(atomicBuf, 0, atomicStagingBuf, 0, 4);
      activeDevice.queue.submit([encoder.finish()]);

      if (hasErrorScope) {
        const { validationErrors, internalErrors } = await popScopes();
        if (validationErrors.length > 0 || internalErrors.length > 0) {
          return {
            ok: false,
            code: "WEBGPU_VALIDATION_ERROR",
            validationErrors,
            internalErrors,
            atomicTotal: 0,
            expectedTotal,
            dispatchDims,
            syncAnalysis: syncCheck,
          };
        }
      }

      await stagingBuf.mapAsync(GPU_MAP_MODE.READ);
      const readBytes = new Uint8Array(stagingBuf.getMappedRange(0, totalBytes)).slice();
      stagingBuf.unmap();
      const readWords = new Uint32Array(readBytes.buffer);

      await atomicStagingBuf.mapAsync(GPU_MAP_MODE.READ);
      const atomicBytes = new Uint8Array(atomicStagingBuf.getMappedRange(0, 4)).slice();
      atomicStagingBuf.unmap();
      atomicTotal = new Uint32Array(atomicBytes.buffer)[0] >>> 0;

      const corruptedGuardIndices = [];
      for (let i = 0; i < canaryCount; i += 1) {
        if (readWords[i] !== (canarySentinel >>> 0)) {
          corruptedGuardIndices.push({ side: "leading", index: i, actual: readWords[i] });
        }
        const tailIdx = canaryCount + count + i;
        if (readWords[tailIdx] !== (canarySentinel >>> 0)) {
          corruptedGuardIndices.push({ side: "trailing", index: i, actual: readWords[tailIdx] });
        }
      }

      const activeOutput = readWords.slice(canaryCount, canaryCount + count);

      if (corruptedGuardIndices.length > 0) {
        return {
          ok: false,
          code: "CANARY_GUARD_CORRUPTED",
          corruptedGuardIndices,
          output: activeOutput,
          atomicTotal,
          expectedTotal,
          dispatchDims,
          syncAnalysis: syncCheck,
        };
      }

      if (atomicTotal !== expectedTotal) {
        return {
          ok: false,
          code: "WORKGROUP_REDUCTION_RACE_MISMATCH",
          atomicTotal,
          expectedTotal,
          output: activeOutput,
          dispatchDims,
          syncAnalysis: syncCheck,
        };
      }

      return {
        ok: true,
        code: "OK",
        backend: "webgpu",
        executionPath: isVirtualDevice ? "virtual_mock" : "real_webgpu",
        generation: activeGen,
        output: activeOutput,
        atomicTotal,
        expectedTotal,
        canaryGuardIntact: true,
        dispatchDims,
        syncAnalysis: syncCheck,
      };
    } finally {
      paramsBuf.destroy();
      inputBuf.destroy();
      outputBuf.destroy();
      atomicBuf.destroy();
      stagingBuf.destroy();
      atomicStagingBuf.destroy();
    }
  }
}

// -----------------------------------------------------------------------------
// 7. Portable WebGL2 Ping-Pong Compute Subset (SWB6-045)
// -----------------------------------------------------------------------------

export const SUPPORTED_WEBGL2_COMPUTE_OPS = Object.freeze([
  "ping_pong_stencil_2d",
  "ping_pong_reduction_2d",
  "ping_pong_map_2d",
]);

const SUPPORTED_WEBGL2_OP_SET = new Set(SUPPORTED_WEBGL2_COMPUTE_OPS);

export function createVirtualWebGL2Context(options = {}) {
  const renderer = options.renderer ?? "Jenevelle Virtual Mock WebGL2";
  const vendor = options.vendor ?? "Jenevelle Virtual";
  const supportsParallelCompile = options.supportsParallelCompile !== false;
  const framesToLink = options.framesToLink ?? 2;
  const liveObjects = {
    textures: new Set(),
    framebuffers: new Set(),
    shaders: new Set(),
    programs: new Set(),
  };

  let nextId = 1;
  const gl = {
    __isVirtualWebGL2Context: true,
    isVirtualMock: true,
    JENEVELLE_VIRTUAL_MOCK: true,
    VERTEX_SHADER: 0x8b31,
    FRAGMENT_SHADER: 0x8b30,
    COMPILE_STATUS: 0x8b81,
    LINK_STATUS: 0x8b82,
    RENDERER: 0x1f01,
    VENDOR: 0x1f00,
    TEXTURE_2D: 0x0de1,
    FRAMEBUFFER: 0x8d40,
    COLOR_ATTACHMENT0: 0x8ce0,
    RGBA: 0x1908,
    RGBA32F: 0x8814,
    FLOAT: 0x1406,
    TRIANGLES: 0x0004,
    getExtension(name) {
      if (name === "WEBGL_debug_renderer_info") {
        return {
          UNMASKED_RENDERER_WEBGL: 0x9246,
          UNMASKED_VENDOR_WEBGL: 0x9245,
        };
      }
      if (name === "KHR_parallel_shader_compile" && supportsParallelCompile) {
        return { COMPLETION_STATUS_KHR: 0x91b1 };
      }
      if (name === "EXT_color_buffer_float") return {};
      return null;
    },
    getParameter(pname) {
      if (pname === 0x9246 || pname === 0x1f01) return renderer;
      if (pname === 0x9245 || pname === 0x1f00) return vendor;
      return 0;
    },
    createTexture() {
      const t = { id: nextId++, kind: "texture" };
      liveObjects.textures.add(t);
      return t;
    },
    deleteTexture(t) {
      liveObjects.textures.delete(t);
    },
    createFramebuffer() {
      const f = { id: nextId++, kind: "framebuffer" };
      liveObjects.framebuffers.add(f);
      return f;
    },
    deleteFramebuffer(f) {
      liveObjects.framebuffers.delete(f);
    },
    bindTexture() {},
    bindFramebuffer() {},
    framebufferTexture2D() {},
    viewport() {},
    drawArrays() {},
    createShader(type) {
      const s = { id: nextId++, type, source: "", polls: 0, compiled: false };
      liveObjects.shaders.add(s);
      return s;
    },
    shaderSource(s, src) {
      s.source = src;
    },
    compileShader(s) {
      s.compiled = true;
    },
    deleteShader(s) {
      liveObjects.shaders.delete(s);
    },
    createProgram() {
      const p = { id: nextId++, linked: false, polls: 0, shaders: [] };
      liveObjects.programs.add(p);
      return p;
    },
    attachShader(p, s) {
      p.shaders.push(s);
    },
    linkProgram(p) {
      p.linked = true;
      p.polls = 0;
    },
    deleteProgram(p) {
      liveObjects.programs.delete(p);
    },
    getShaderParameter(s, pname) {
      if (pname === 0x91b1) {
        s.polls += 1;
        return s.polls >= framesToLink;
      }
      if (pname === 0x8b81) return s.compiled;
      return true;
    },
    getProgramParameter(p, pname) {
      if (pname === 0x91b1) {
        p.polls += 1;
        return p.polls >= framesToLink;
      }
      if (pname === 0x8b82) return p.linked;
      return true;
    },
    getProgramInfoLog() {
      return "";
    },
    __getLiveObjectCounts() {
      return {
        textures: liveObjects.textures.size,
        framebuffers: liveObjects.framebuffers.size,
        shaders: liveObjects.shaders.size,
        programs: liveObjects.programs.size,
        total:
          liveObjects.textures.size +
          liveObjects.framebuffers.size +
          liveObjects.shaders.size +
          liveObjects.programs.size,
      };
    },
  };
  return gl;
}

export class WebGL2ComputeSubset {
  constructor(gl = null) {
    this.gl = gl || createVirtualWebGL2Context();
    this._liveTextures = new Set();
    this._liveFramebuffers = new Set();
  }

  get liveObjectCount() {
    return this._liveTextures.size + this._liveFramebuffers.size;
  }

  dispatch(request = {}) {
    const op = String(request.operation || "unknown");

    // Explicit typed refusal for any operation requiring features outside WebGL2 ping-pong subset.
    const unsupportedReasons = [];
    if (request.requiresAtomics) unsupportedReasons.push("storage_atomics");
    if (request.requiresScatter) unsupportedReasons.push("arbitrary_scatter_write");
    if (request.requiresStorageBuffer) unsupportedReasons.push("storage_buffer_ssbo");
    if (request.requiresWorkgroupSharedMemory) unsupportedReasons.push("workgroup_shared_memory");
    if (!SUPPORTED_WEBGL2_OP_SET.has(op)) {
      unsupportedReasons.push(`operation:${op}`);
    }

    if (unsupportedReasons.length > 0) {
      return {
        ok: false,
        code: "UNSUPPORTED_COMPUTE_OPERATION",
        operation: op,
        backend: "webgl2",
        dispatched: false,
        unsupportedFeatures: unsupportedReasons,
        supportedOperations: SUPPORTED_WEBGL2_COMPUTE_OPS.slice(),
        reason: `WebGL2 ping-pong compute subset refuses unsupported operation '${op}' (${unsupportedReasons.join(", ")})`,
      };
    }

    const width = Math.max(1, Number(request.width || 4));
    const height = Math.max(1, Number(request.height || 4));
    const iterations = Math.max(1, Number(request.iterations || 1));
    const input =
      request.initialData instanceof Float32Array
        ? request.initialData.slice()
        : Float32Array.from(request.initialData || new Array(width * height).fill(0));

    if (input.length < width * height) {
      return {
        ok: false,
        code: "INVALID_INPUT_DIMENSIONS",
        operation: op,
        backend: "webgl2",
        dispatched: false,
      };
    }

    const isRealWebGL2 =
      Boolean(this.gl) &&
      !this.gl.isVirtualMock &&
      !this.gl.__isVirtualWebGL2Context &&
      typeof this.gl.createShader === "function" &&
      typeof this.gl.createProgram === "function" &&
      typeof this.gl.texImage2D === "function" &&
      typeof this.gl.readPixels === "function";

    if (isRealWebGL2) {
      return this._dispatchRealWebGL2(op, request, width, height, iterations, input);
    }

    // Virtual mock context: deterministic CPU reference only (never misreported as GPU dispatch).
    let src = input;
    let dst = new Float32Array(width * height);
    let curW = width;
    let curH = height;

    if (op === "ping_pong_stencil_2d") {
      const wCenter = request.centerWeight ?? 0.5;
      const wNeighbor = request.neighborWeight ?? 0.125;
      for (let step = 0; step < iterations; step += 1) {
        for (let y = 0; y < curH; y += 1) {
          const yU = Math.max(0, y - 1);
          const yD = Math.min(curH - 1, y + 1);
          for (let x = 0; x < curW; x += 1) {
            const xL = Math.max(0, x - 1);
            const xR = Math.min(curW - 1, x + 1);
            const c = src[y * curW + x];
            const neighbors =
              src[y * curW + xL] +
              src[y * curW + xR] +
              src[yU * curW + x] +
              src[yD * curW + x];
            dst[y * curW + x] = c * wCenter + neighbors * wNeighbor;
          }
        }
        const tmp = src;
        src = dst;
        dst = tmp;
      }
    } else if (op === "ping_pong_reduction_2d") {
      const mode = request.reduceOp || "sum";
      let passes = 0;
      while (curW > 1 || curH > 1) {
        const nextW = Math.max(1, Math.ceil(curW / 2));
        const nextH = Math.max(1, Math.ceil(curH / 2));
        const outBuf = new Float32Array(nextW * nextH);
        for (let y = 0; y < nextH; y += 1) {
          for (let x = 0; x < nextW; x += 1) {
            const samples = [];
            for (let dy = 0; dy < 2; dy += 1) {
              const sy = y * 2 + dy;
              if (sy >= curH) continue;
              for (let dx = 0; dx < 2; dx += 1) {
                const sx = x * 2 + dx;
                if (sx >= curW) continue;
                samples.push(src[sy * curW + sx]);
              }
            }
            if (mode === "max") outBuf[y * nextW + x] = Math.max(...samples);
            else if (mode === "min") outBuf[y * nextW + x] = Math.min(...samples);
            else outBuf[y * nextW + x] = samples.reduce((a, b) => a + b, 0);
          }
        }
        src = outBuf;
        curW = nextW;
        curH = nextH;
        passes += 1;
      }
      return {
        ok: true,
        code: "OK",
        backend: "cpu_reference",
        executionPath: "virtual_mock",
        operation: op,
        dispatched: false,
        width: curW,
        height: curH,
        pingPongSwaps: passes,
        readback: src.slice(),
        reducedScalar: src[0],
      };
    } else if (op === "ping_pong_map_2d") {
      const mapFn =
        typeof request.mapFn === "function"
          ? request.mapFn
          : (v) => v * (request.scale ?? 1.0) + (request.bias ?? 0.0);
      for (let step = 0; step < iterations; step += 1) {
        for (let i = 0; i < curW * curH; i += 1) {
          dst[i] = mapFn(src[i], i % curW, Math.floor(i / curW), step);
        }
        const tmp = src;
        src = dst;
        dst = tmp;
      }
    }

    return {
      ok: true,
      code: "OK",
      backend: "cpu_reference",
      executionPath: "virtual_mock",
      operation: op,
      dispatched: false,
      width: curW,
      height: curH,
      iterations,
      pingPongSwaps: iterations,
      readback: src.slice(),
    };
  }

  _dispatchRealWebGL2(op, request, width, height, iterations, input) {
    const gl = this.gl;
    if (!gl.getExtension("EXT_color_buffer_float")) {
      return {
        ok: false,
        code: "WEBGL2_FLOAT_RENDER_TARGET_UNAVAILABLE",
        operation: op,
        backend: "webgl2",
        dispatched: false,
        reason: "EXT_color_buffer_float required for RGBA32F ping-pong compute subset",
      };
    }

    const vsSrc = `#version 300 es
precision highp float;
void main() {
  vec2 p = vec2((gl_VertexID == 1) ? 3.0 : -1.0, (gl_VertexID == 2) ? 3.0 : -1.0);
  gl_Position = vec4(p, 0.0, 1.0);
}`;
    let fsSrc = "";
    if (op === "ping_pong_stencil_2d") {
      fsSrc = `#version 300 es
precision highp float;
uniform sampler2D u_src;
uniform ivec2 u_size;
uniform float u_wCenter;
uniform float u_wNeighbor;
out vec4 outVal;
void main() {
  ivec2 p = ivec2(gl_FragCoord.xy);
  ivec2 maxP = u_size - ivec2(1);
  float c = texelFetch(u_src, p, 0).r;
  float l = texelFetch(u_src, clamp(p + ivec2(-1, 0), ivec2(0), maxP), 0).r;
  float r = texelFetch(u_src, clamp(p + ivec2( 1, 0), ivec2(0), maxP), 0).r;
  float u = texelFetch(u_src, clamp(p + ivec2( 0,-1), ivec2(0), maxP), 0).r;
  float d = texelFetch(u_src, clamp(p + ivec2( 0, 1), ivec2(0), maxP), 0).r;
  float v = c * u_wCenter + (l + r + u + d) * u_wNeighbor;
  outVal = vec4(v, 0.0, 0.0, 1.0);
}`;
    } else if (op === "ping_pong_reduction_2d") {
      fsSrc = `#version 300 es
precision highp float;
uniform sampler2D u_src;
uniform ivec2 u_srcSize;
uniform int u_mode;
out vec4 outVal;
void main() {
  ivec2 dst = ivec2(gl_FragCoord.xy);
  ivec2 base = dst * 2;
  float acc = 0.0;
  bool hasAny = false;
  for (int dy = 0; dy < 2; dy++) {
    int sy = base.y + dy;
    if (sy >= u_srcSize.y) continue;
    for (int dx = 0; dx < 2; dx++) {
      int sx = base.x + dx;
      if (sx >= u_srcSize.x) continue;
      float s = texelFetch(u_src, ivec2(sx, sy), 0).r;
      if (!hasAny) {
        acc = s;
        hasAny = true;
      } else if (u_mode == 1) {
        acc = max(acc, s);
      } else if (u_mode == 2) {
        acc = min(acc, s);
      } else {
        acc += s;
      }
    }
  }
  outVal = vec4(acc, 0.0, 0.0, 1.0);
}`;
    } else {
      fsSrc = `#version 300 es
precision highp float;
uniform sampler2D u_src;
uniform float u_scale;
uniform float u_bias;
out vec4 outVal;
void main() {
  ivec2 p = ivec2(gl_FragCoord.xy);
  float c = texelFetch(u_src, p, 0).r;
  outVal = vec4(c * u_scale + u_bias, 0.0, 0.0, 1.0);
}`;
    }

    const vs = gl.createShader(gl.VERTEX_SHADER);
    const fs = gl.createShader(gl.FRAGMENT_SHADER);
    const prog = gl.createProgram();
    const vao = gl.createVertexArray();
    const texA = gl.createTexture();
    const texB = gl.createTexture();
    const fboA = gl.createFramebuffer();
    const fboB = gl.createFramebuffer();
    this._liveTextures.add(texA);
    this._liveTextures.add(texB);
    this._liveFramebuffers.add(fboA);
    this._liveFramebuffers.add(fboB);

    const prevFbo = gl.getParameter(gl.FRAMEBUFFER_BINDING);
    const prevProg = gl.getParameter(gl.CURRENT_PROGRAM);
    const prevVao = gl.getParameter(gl.VERTEX_ARRAY_BINDING);
    const prevViewport = gl.getParameter(gl.VIEWPORT);
    const prevActiveTex = gl.getParameter(gl.ACTIVE_TEXTURE);

    try {
      gl.shaderSource(vs, vsSrc);
      gl.compileShader(vs);
      if (!gl.getShaderParameter(vs, gl.COMPILE_STATUS)) {
        return {
          ok: false,
          code: "WEBGL2_SHADER_COMPILE_ERROR",
          operation: op,
          backend: "webgl2",
          dispatched: false,
          reason: gl.getShaderInfoLog(vs) || "vertex shader compile failed",
        };
      }
      gl.shaderSource(fs, fsSrc);
      gl.compileShader(fs);
      if (!gl.getShaderParameter(fs, gl.COMPILE_STATUS)) {
        return {
          ok: false,
          code: "WEBGL2_SHADER_COMPILE_ERROR",
          operation: op,
          backend: "webgl2",
          dispatched: false,
          reason: gl.getShaderInfoLog(fs) || "fragment shader compile failed",
        };
      }
      gl.attachShader(prog, vs);
      gl.attachShader(prog, fs);
      gl.linkProgram(prog);
      if (!gl.getProgramParameter(prog, gl.LINK_STATUS)) {
        return {
          ok: false,
          code: "WEBGL2_PROGRAM_LINK_ERROR",
          operation: op,
          backend: "webgl2",
          dispatched: false,
          reason: gl.getProgramInfoLog(prog) || "program link failed",
        };
      }

      const setupTarget = (tex, fbo, w, h, rgbaData) => {
        gl.activeTexture(gl.TEXTURE0);
        gl.bindTexture(gl.TEXTURE_2D, tex);
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST);
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
        gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA32F, w, h, 0, gl.RGBA, gl.FLOAT, rgbaData);
        gl.bindFramebuffer(gl.FRAMEBUFFER, fbo);
        gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, tex, 0);
        if (gl.checkFramebufferStatus(gl.FRAMEBUFFER) !== gl.FRAMEBUFFER_COMPLETE) {
          throw new Error("WebGL2ComputeSubset RGBA32F framebuffer incomplete");
        }
      };

      const packedInit = new Float32Array(width * height * 4);
      for (let i = 0; i < width * height; i += 1) {
        packedInit[i * 4] = input[i];
        packedInit[i * 4 + 3] = 1.0;
      }
      setupTarget(texA, fboA, width, height, packedInit);
      setupTarget(texB, fboB, width, height, null);

      gl.useProgram(prog);
      gl.bindVertexArray(vao);
      gl.uniform1i(gl.getUniformLocation(prog, "u_src"), 0);

      let srcTex = texA;
      let srcFbo = fboA;
      let dstTex = texB;
      let dstFbo = fboB;
      let curW = width;
      let curH = height;
      let swaps = 0;

      if (op === "ping_pong_stencil_2d") {
        const wCenter = request.centerWeight ?? 0.5;
        const wNeighbor = request.neighborWeight ?? 0.125;
        gl.uniform2i(gl.getUniformLocation(prog, "u_size"), width, height);
        gl.uniform1f(gl.getUniformLocation(prog, "u_wCenter"), wCenter);
        gl.uniform1f(gl.getUniformLocation(prog, "u_wNeighbor"), wNeighbor);
        gl.viewport(0, 0, width, height);
        for (let step = 0; step < iterations; step += 1) {
          gl.bindFramebuffer(gl.FRAMEBUFFER, dstFbo);
          gl.activeTexture(gl.TEXTURE0);
          gl.bindTexture(gl.TEXTURE_2D, srcTex);
          gl.drawArrays(gl.TRIANGLES, 0, 3);
          const tmpTex = srcTex;
          const tmpFbo = srcFbo;
          srcTex = dstTex;
          srcFbo = dstFbo;
          dstTex = tmpTex;
          dstFbo = tmpFbo;
          swaps += 1;
        }
      } else if (op === "ping_pong_reduction_2d") {
        const modeStr = request.reduceOp || "sum";
        const modeInt = modeStr === "max" ? 1 : modeStr === "min" ? 2 : 0;
        gl.uniform1i(gl.getUniformLocation(prog, "u_mode"), modeInt);
        while (curW > 1 || curH > 1) {
          const nextW = Math.max(1, Math.ceil(curW / 2));
          const nextH = Math.max(1, Math.ceil(curH / 2));
          gl.uniform2i(gl.getUniformLocation(prog, "u_srcSize"), curW, curH);
          gl.bindFramebuffer(gl.FRAMEBUFFER, dstFbo);
          gl.viewport(0, 0, nextW, nextH);
          gl.activeTexture(gl.TEXTURE0);
          gl.bindTexture(gl.TEXTURE_2D, srcTex);
          gl.drawArrays(gl.TRIANGLES, 0, 3);
          const tmpTex = srcTex;
          const tmpFbo = srcFbo;
          srcTex = dstTex;
          srcFbo = dstFbo;
          dstTex = tmpTex;
          dstFbo = tmpFbo;
          curW = nextW;
          curH = nextH;
          swaps += 1;
        }
      } else {
        const scale = request.scale ?? 1.0;
        const bias = request.bias ?? 0.0;
        gl.uniform1f(gl.getUniformLocation(prog, "u_scale"), scale);
        gl.uniform1f(gl.getUniformLocation(prog, "u_bias"), bias);
        gl.viewport(0, 0, width, height);
        for (let step = 0; step < iterations; step += 1) {
          gl.bindFramebuffer(gl.FRAMEBUFFER, dstFbo);
          gl.activeTexture(gl.TEXTURE0);
          gl.bindTexture(gl.TEXTURE_2D, srcTex);
          gl.drawArrays(gl.TRIANGLES, 0, 3);
          const tmpTex = srcTex;
          const tmpFbo = srcFbo;
          srcTex = dstTex;
          srcFbo = dstFbo;
          dstTex = tmpTex;
          dstFbo = tmpFbo;
          swaps += 1;
        }
      }

      gl.bindFramebuffer(gl.FRAMEBUFFER, srcFbo);
      const rgbaOut = new Float32Array(curW * curH * 4);
      gl.readPixels(0, 0, curW, curH, gl.RGBA, gl.FLOAT, rgbaOut);
      const glErr = gl.getError();
      const readback = new Float32Array(curW * curH);
      for (let i = 0; i < curW * curH; i += 1) {
        readback[i] = rgbaOut[i * 4];
      }

      if (glErr !== gl.NO_ERROR) {
        return {
          ok: false,
          code: "WEBGL2_DISPATCH_GL_ERROR",
          operation: op,
          backend: "webgl2",
          dispatched: false,
          glError: glErr,
        };
      }

      const result = {
        ok: true,
        code: "OK",
        backend: "webgl2",
        executionPath: "real_webgl2",
        operation: op,
        dispatched: true,
        width: curW,
        height: curH,
        iterations,
        pingPongSwaps: swaps,
        glError: 0,
        readback,
      };
      if (op === "ping_pong_reduction_2d") {
        result.reducedScalar = readback[0];
      }
      return result;
    } finally {
      gl.bindFramebuffer(gl.FRAMEBUFFER, prevFbo ?? null);
      gl.useProgram(prevProg ?? null);
      gl.bindVertexArray(prevVao ?? null);
      if (prevViewport && prevViewport.length === 4) {
        gl.viewport(prevViewport[0], prevViewport[1], prevViewport[2], prevViewport[3]);
      }
      if (prevActiveTex) gl.activeTexture(prevActiveTex);
      gl.deleteProgram(prog);
      gl.deleteShader(vs);
      gl.deleteShader(fs);
      gl.deleteVertexArray(vao);
      gl.deleteFramebuffer(fboA);
      gl.deleteFramebuffer(fboB);
      gl.deleteTexture(texA);
      gl.deleteTexture(texB);
      this._liveFramebuffers.delete(fboA);
      this._liveFramebuffers.delete(fboB);
      this._liveTextures.delete(texA);
      this._liveTextures.delete(texB);
    }
  }

  dispose() {
    for (const fbo of Array.from(this._liveFramebuffers)) {
      this.gl.deleteFramebuffer(fbo);
      this._liveFramebuffers.delete(fbo);
    }
    for (const tex of Array.from(this._liveTextures)) {
      this.gl.deleteTexture(tex);
      this._liveTextures.delete(tex);
    }
    return this.liveObjectCount;
  }
}
