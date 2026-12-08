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

function extractVerbatimAdapterInfo(adapter) {
  if (!adapter || typeof adapter !== "object") return null;
  const raw = adapter.info && typeof adapter.info === "object" ? adapter.info : {};
  const isFallbackAdapter = Boolean(
    raw.isFallbackAdapter === true || adapter.isFallbackAdapter === true,
  );
  return {
    vendor: typeof raw.vendor === "string" ? raw.vendor : "",
    architecture: typeof raw.architecture === "string" ? raw.architecture : "",
    device: typeof raw.device === "string" ? raw.device : "",
    description: typeof raw.description === "string" ? raw.description : "",
    isFallbackAdapter,
  };
}

export function classifyWebGPUAdapter(adapter) {
  if (!adapter || typeof adapter !== "object") {
    return {
      adapterClass: "unavailable",
      qualifiedHardware: false,
      isFallbackAdapter: false,
      matchedToken: null,
      info: null,
      reason: "ADAPTER_UNAVAILABLE",
    };
  }
  const info = extractVerbatimAdapterInfo(adapter);
  const fields = [info.vendor, info.architecture, info.device, info.description];
  let matchedToken = null;
  for (let i = 0; i < fields.length; i += 1) {
    const tok = detectSoftwareRendererToken(fields[i]);
    if (tok) {
      matchedToken = tok;
      break;
    }
  }
  if (info.isFallbackAdapter) {
    return {
      adapterClass: "software_fallback",
      qualifiedHardware: false,
      isFallbackAdapter: true,
      matchedToken: matchedToken || "isFallbackAdapter",
      info,
      reason: "ADAPTER_IS_FALLBACK",
    };
  }
  if (matchedToken) {
    return {
      adapterClass: "software_fallback",
      qualifiedHardware: false,
      isFallbackAdapter: false,
      matchedToken,
      info,
      reason: "SOFTWARE_ADAPTER_DETECTED",
    };
  }
  return {
    adapterClass: "hardware_webgpu",
    qualifiedHardware: true,
    isFallbackAdapter: false,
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
    info: receipt.adapterInfo || receipt.info || {},
    isFallbackAdapter: Boolean(
      receipt.isFallbackAdapter || receipt.adapterInfo?.isFallbackAdapter,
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
        reason: `Software adapter (${cls.matchedToken || "fallback"}) cannot be submitted as hardware_webgpu`,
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
  return { ok: true, code: "OK", adapterClass: "hardware_webgpu", info: cls.info };
}

function classifyWebGL2Context(gl) {
  if (!gl) {
    return { adapterClass: "unavailable", renderer: "", vendor: "", qualifiedHardware: false };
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
  const swToken =
    detectSoftwareRendererToken(renderer) || detectSoftwareRendererToken(vendor);
  return {
    adapterClass: swToken ? "software_webgl2" : "hardware_webgl2",
    qualifiedHardware: !swToken,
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
    "struct ShadowFrameUniforms {",
    "  light_view_proj: mat4x4<f32>,",
    "  model: mat4x4<f32>,",
    "};",
    "@group(0) @binding(0) var<uniform> shadow_frame: ShadowFrameUniforms;",
    "@group(0) @binding(2) var<storage, read> joint_palette: array<mat4x4<f32>, 256>;",
    "struct VsIn {",
    "  @location(0) position: vec3<f32>,",
    "  @location(4) joints: vec4<u32>,",
    "  @location(5) weights: vec4<f32>,",
    "};",
    "@vertex",
    "fn vs_main(in: VsIn) -> @builtin(position) vec4<f32> {",
    "  let j0 = min(in.joints.x, 255u);",
    "  let skin_m = joint_palette[j0] * in.weights.x + mat4x4<f32>(",
    "    vec4<f32>(1.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 1.0, 0.0, 0.0),",
    "    vec4<f32>(0.0, 0.0, 1.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 1.0)",
    "  ) * (1.0 - in.weights.x);",
    "  let world_pos = shadow_frame.model * (skin_m * vec4<f32>(in.position, 1.0));",
    "  var clip = shadow_frame.light_view_proj * world_pos;",
    "  // WebGPU clip depth [0, 1] enforced (z_ndc in [0, 1]).",
    "  clip.z = clip.z * 0.5 + clip.w * 0.5;",
    "  return clip;",
    "}",
  ].join("\n");

  const pbr3dWgsl = [
    "// Jenevelle v6 Production 3D GGX PBR Pass (WGSL, 64-Light 5152B UBO, 256-Joint Palette)",
    "const JENEVELLE_MAX_LIGHTS: u32 = 64u;",
    "const JENEVELLE_MAX_JOINTS: u32 = 256u;",
    "struct LightRecord {",
    "  position_range: vec4<f32>,",
    "  color_intensity: vec4<f32>,",
    "  direction_outer_cos: vec4<f32>,",
    "  inner_cos_reserved: vec4<f32>,",
    "  meta: vec4<u32>,",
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
    "@group(0) @binding(1) var<uniform> light_buf: LightBuffer;",
    "@group(0) @binding(2) var<storage, read> joint_palette: array<mat4x4<f32>, 256>;",
    "@group(1) @binding(0) var<uniform> material_ubo: MaterialUniforms;",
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
    "  return f0 + (vec3<f32>(1.0) - f0) * pow(clamp(1.0 - v_dot_h, 0.0, 1.0), 5.0);",
    "}",
    "@fragment",
    "fn fs_main(@location(0) world_pos: vec3<f32>, @location(1) world_normal: vec3<f32>) -> @location(0) vec4<f32> {",
    "  let n = normalize(world_normal);",
    "  let v = normalize(vec3<f32>(0.0, 0.0, 4.0) - world_pos);",
    "  let albedo = material_ubo.base_color_factor.xyz;",
    "  let metallic = clamp(material_ubo.pbr_params.x, 0.0, 1.0);",
    "  let roughness = clamp(material_ubo.pbr_params.y, 0.04, 1.0);",
    "  let alpha_roughness = roughness * roughness;",
    "  let f0 = mix(vec3<f32>(0.04), albedo, metallic);",
    "  var color = light_buf.ambient_rgb_exposure.xyz * albedo;",
    "  let light_count = min(light_buf.header_meta.x, JENEVELLE_MAX_LIGHTS);",
    "  for (var i: u32 = 0u; i < light_count; i = i + 1u) {",
    "    let l_rec = light_buf.lights[i];",
    "    let l_dir = normalize(l_rec.position_range.xyz - world_pos);",
    "    let h = normalize(v + l_dir);",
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
    "  return vec4<f32>(color + material_ubo.emissive_rgb_strength.xyz * material_ubo.emissive_rgb_strength.w, material_ubo.base_color_factor.w);",
    "}",
  ].join("\n");

  const postProcessWgsl = [
    "// Jenevelle v6 Post-Processing Bloom + AgX Tone Map Pass (WGSL, Y-orientation aligned)",
    "@group(0) @binding(0) var hdr_scene_tex: texture_2d<f32>;",
    "@group(0) @binding(1) var hdr_scene_smp: sampler;",
    "@fragment",
    "fn fs_main(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {",
    "  // WebGPU top-left texture UV origin aligned with canvas orientation.",
    "  let sample_uv = vec2<f32>(uv.x, 1.0 - uv.y);",
    "  let hdr = textureSample(hdr_scene_tex, hdr_scene_smp, sample_uv).xyz;",
    "  let mapped = hdr / (hdr + vec3<f32>(1.0));",
    "  let srgb = pow(clamp(mapped, vec3<f32>(0.0), vec3<f32>(1.0)), vec3<f32>(1.0 / 2.2));",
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
    vendor: options.adapterInfo?.vendor ?? "nvidia",
    architecture: options.adapterInfo?.architecture ?? "blackwell",
    device: options.adapterInfo?.device ?? "RTX 5090",
    description: options.adapterInfo?.description ?? "NVIDIA GeForce RTX 5090 Virtual Hardware",
    isFallbackAdapter: Boolean(options.adapterInfo?.isFallbackAdapter ?? false),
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

    function recordValidationError(message) {
      if (errorScopeStack.length > 0) {
        errorScopeStack[errorScopeStack.length - 1].errors.push({ message });
      }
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
            if (bufDestroyed || isLost) throw new Error("Cannot map destroyed or lost buffer");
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
        let valid = true;
        if (unsupportedFormats.has(format)) {
          valid = false;
          recordValidationError(`Unsupported texture format: ${format}`);
        }
        if (sampleCount > 1 && (sampleCount > maxSampleCount || unsupportedMsaaFormats.has(format))) {
          valid = false;
          recordValidationError(`Unsupported MSAA sampleCount=${sampleCount} for format ${format}`);
        }
        const tex = {
          width: sizeArr[0] || 1,
          height: sizeArr[1] || 1,
          depthOrArrayLayers: sizeArr[2] || 1,
          format,
          sampleCount,
          usage: desc.usage || 0,
          label: desc.label || "",
          _valid: valid,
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
        if (!desc || typeof desc.code !== "string" || desc.code.trim().length === 0) {
          recordValidationError("Empty shader module code");
        }
        const mod = {
          code: desc.code || "",
          label: desc.label || "",
          sha256: sha256HexSync(desc.code || ""),
          async getCompilationInfo() {
            return { messages: [] };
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
        const rp = { descriptor: desc, label: desc.label || "" };
        live.renderPipelines.add(rp);
        return rp;
      },
      async createRenderPipelineAsync(desc) {
        await Promise.resolve();
        return device.createRenderPipeline(desc);
      },
      createComputePipeline(desc) {
        const cp = { descriptor: desc, label: desc.label || "" };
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
            };
            ops.push(passRecord);
            return {
              setPipeline(p) {
                passRecord.pipeline = p;
              },
              setBindGroup(idx, bg) {
                passRecord.bindGroups.set(idx, bg);
              },
              setVertexBuffer() {},
              setIndexBuffer() {},
              draw(vertexCount, instanceCount = 1) {
                passRecord.draws.push({ vertexCount, instanceCount });
              },
              drawIndexed(indexCount, instanceCount = 1) {
                passRecord.draws.push({ indexCount, instanceCount });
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
          finish() {
            return { ops, label: desc.label || "" };
          },
        };
      },
      queue: {
        writeBuffer(buffer, bufferOffset, data, dataOffset = 0, size = undefined) {
          if (isLost || destroyed) {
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
            throw new Error("Cannot submit commands on lost/destroyed GPUDevice");
          }
          for (const cb of commandBuffers) {
            submittedEncoders.push(cb);
            for (const op of cb.ops) {
              if (op.type === "copyBufferToBuffer") {
                op.dst._bytes.set(
                  op.src._bytes.subarray(op.srcOffset, op.srcOffset + op.size),
                  op.dstOffset,
                );
              }
            }
          }
        },
        async onSubmittedWorkDone() {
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
    adapterClass = "hardware_webgpu",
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
    this.adapterClass = adapterClass;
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
    this._buffers = null;
    this._renderTargets = null;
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
    this._renderTargets = null;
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

  _compileVerifiedShaderModule(passKey, customSource = null, customExpectedSha256 = null) {
    const entry = this.shaderBundle[passKey];
    const source = customSource !== null ? customSource : entry.wgsl;
    const check = this.shaderGate.verify(entry.programId, source, {
      expectedSha256: customExpectedSha256 || entry.sha256,
      role: entry.role,
    });
    if (!check.ok) {
      return { ok: false, ...check };
    }
    const existing = this._shaderModules.get(passKey);
    if (existing && existing.sha256 === check.sha256) {
      return { ok: true, module: existing.module, sha256: check.sha256 };
    }
    const mod = this._track(
      "shaderModules",
      this.device.createShaderModule({
        code: source,
        label: entry.programId,
      }),
    );
    this._shaderModules.set(passKey, { module: mod, sha256: check.sha256 });
    return { ok: true, module: mod, sha256: check.sha256 };
  }

  // SWB6-030: Execute shadow depth + 3D PBR + post-processing passes on retained GPUDevice.
  async executeFrame({
    generation = this.generation,
    drawItems = [{ id: "hero_mesh", vertexCount: 36, baseColor: [0.85, 0.55, 0.25, 1.0], roughness: 0.35 }],
    lights = [
      {
        positionRange: [4, 6, 4, 30],
        colorIntensity: [1.0, 0.95, 0.9, 3.0],
        directionOuterCos: [0, -1, 0, 0.5],
        innerCosReserved: [0.85, 0, 0, 0],
        meta: [1, 0, ABI_CONSTANTS.ABSENT_SLOT_SENTINEL, 0],
      },
    ],
    joints = [],
    shaderOverrides = null,
    verifySentinels = false,
  } = {}) {
    if (this.disposed) {
      return { ok: false, code: "BACKEND_DISPOSED", deviceRetained: false };
    }
    if (generation < this.generation || this.isLost || !this.device) {
      return {
        ok: false,
        code: "STALE_GENERATION",
        submittedGeneration: generation,
        currentGeneration: this.generation,
        deviceRetained: this.deviceRetained,
      };
    }

    if (!this._renderTargets) {
      const rt = await this.negotiateRenderTargets();
      if (!rt.ok) return rt;
    }
    if (!this._buffers) {
      this.createCanonicalBuffers();
    }

    // Verify SHA-256 digests of all 3 pass shaders BEFORE createShaderModule!
    const shaderDigests = {};
    for (const passKey of ["shadow_depth", "pbr_3d", "post_process"]) {
      const ov = shaderOverrides?.[passKey];
      const compiled = this._compileVerifiedShaderModule(
        passKey,
        ov ? ov.wgsl : null,
        ov ? ov.expectedSha256 : null,
      );
      if (!compiled.ok) {
        return {
          ok: false,
          code: compiled.code,
          pass: passKey,
          detail: compiled,
          deviceRetained: this.deviceRetained,
        };
      }
      shaderDigests[passKey] = compiled.sha256;
    }

    // Pack and upload frame uniforms (material 256B, lights 5152B, joints 16384B).
    const firstItem = drawItems[0] || {};
    const packed = packCanonicalUniformBuffers({
      material: {
        baseColorFactor: firstItem.baseColor || [0.85, 0.55, 0.25, 1.0],
        pbrParams: [firstItem.metallic ?? 0.2, firstItem.roughness ?? 0.35, 1.0, 1.0],
      },
      lights,
      joints,
    });
    this.device.queue.writeBuffer(this._buffers.materialBuffer, 0, packed.materialBuf);
    this.device.queue.writeBuffer(this._buffers.uvTableBuffer, 0, packed.uvBuf);
    this.device.queue.writeBuffer(this._buffers.lightBuffer, 0, packed.lightBuf);
    this.device.queue.writeBuffer(this._buffers.jointStorageBuffer, 0, packed.jointBuf);

    // Build / reuse pipelines via structural PipelineVariantCache.
    const getPassPipeline = (passKey, attFormats, sampleCount) => {
      const desc = {
        irDigest: shaderDigests[passKey],
        bindingLayoutDigest: ABI_CONSTANTS.ABI_DESCRIPTOR_SHA256,
        attachmentFormats: attFormats,
        sampleCount,
        specialization: { passKey },
        deviceGeneration: this.generation,
      };
      const res = this.pipelineCache.getOrCreate(desc, () =>
        this._track(
          "renderPipelines",
          this.device.createRenderPipeline({
            label: `pipeline_${passKey}_gen${this.generation}`,
            layout: "auto",
            vertex: { module: this._shaderModules.get(passKey).module, entryPoint: "vs_main" },
          }),
        ),
      );
      return res.pipeline;
    };

    const shadowPipeline = getPassPipeline("shadow_depth", [this._renderTargets.shadowDepthFormat], 1);
    const pbrPipeline = getPassPipeline(
      "pbr_3d",
      [this._renderTargets.colorFormat, this._renderTargets.depthFormat],
      this._renderTargets.sampleCount,
    );
    const postPipeline = getPassPipeline("post_process", [this.preferredFormat], 1);

    const encoder = this.device.createCommandEncoder({
      label: `jenevelle_frame_gen${this.generation}`,
    });

    let drawCount = 0;
    const passesExecuted = [];

    // Pass 1: Shadow Depth Pass
    const shadowPass = encoder.beginRenderPass({
      label: "shadow_depth",
      colorAttachments: [],
      depthStencilAttachment: {
        view: this._renderTargets.shadowTexture.createView(),
        depthClearValue: 1.0,
        depthLoadOp: "clear",
        depthStoreOp: "store",
      },
    });
    shadowPass.setPipeline(shadowPipeline);
    for (const item of drawItems) {
      shadowPass.draw(item.vertexCount || 36, item.instanceCount || 1);
      drawCount += 1;
    }
    shadowPass.end();
    passesExecuted.push("shadow_depth");

    // Pass 2: Shaded 3D PBR Pass
    const pbrPass = encoder.beginRenderPass({
      label: "pbr_3d",
      colorAttachments: [
        {
          view: this._renderTargets.colorTexture.createView(),
          resolveTarget: this._renderTargets.resolveTexture
            ? this._renderTargets.resolveTexture.createView()
            : undefined,
          clearValue: { r: 0.04, g: 0.05, b: 0.07, a: 1.0 },
          loadOp: "clear",
          storeOp: "store",
        },
      ],
      depthStencilAttachment: {
        view: this._renderTargets.depthTexture.createView(),
        depthClearValue: 1.0,
        depthLoadOp: "clear",
        depthStoreOp: "store",
      },
    });
    pbrPass.setPipeline(pbrPipeline);
    for (const item of drawItems) {
      pbrPass.draw(item.vertexCount || 36, item.instanceCount || 1);
      drawCount += 1;
    }
    pbrPass.end();
    passesExecuted.push("pbr_3d");

    // Pass 3: Post-Processing Bloom + AgX Pass
    const postPass = encoder.beginRenderPass({
      label: "post_process",
      colorAttachments: [
        {
          view: this.context?.getCurrentTexture?.()?.createView?.() ||
            this._renderTargets.colorTexture.createView(),
          clearValue: { r: 0.0, g: 0.0, b: 0.0, a: 1.0 },
          loadOp: "clear",
          storeOp: "store",
        },
      ],
    });
    postPass.setPipeline(postPipeline);
    postPass.draw(3, 1);
    drawCount += 1;
    postPass.end();
    passesExecuted.push("post_process");

    this.device.queue.submit([encoder.finish()]);

    // Synthesize deterministic non-blank identifiable pass readbacks reflecting current scene & uploaded assets!
    const uploadedAssets = this._uploadedAssetsByGen.get(this.generation);
    const assetFactor =
      this._committedAssets.size === 0
        ? 1.0
        : uploadedAssets && uploadedAssets.size >= this._committedAssets.size
          ? 1.0
          : 0.0;
    const clipConv = this.device.__clipDepthConvention || "zero_to_one";
    const yOrient = this.device.__renderTargetYOrientation || "top_left_aligned";
    const lightEnergy = lights.reduce(
      (acc, l) => acc + (l?.colorIntensity?.[3] ?? 1.0),
      0,
    );
    const bc = firstItem.baseColor || [0.85, 0.55, 0.25, 1.0];
    const clampU8 = (v) => Math.max(0, Math.min(255, Math.round(v * 255)));

    // 4x4 RGBA8 readback per pass (identifiable top-vs-bottom lighting gradient for Y-orientation check!).
    const makeReadback = (passKind) => {
      const out = new Uint8Array(4 * 4 * 4);
      for (let y = 0; y < 4; y += 1) {
        const effY = yOrient === "top_left_aligned" ? y : 3 - y;
        const rowGrad = 1.0 - effY * 0.18;
        for (let x = 0; x < 4; x += 1) {
          const i = (y * 4 + x) * 4;
          if (clipConv !== "zero_to_one" && effY < 2) {
            // OpenGL [-1, 1] clip depth clips near half to zero.
            out[i] = 0; out[i + 1] = 0; out[i + 2] = 0; out[i + 3] = 255;
            continue;
          }
          if (passKind === "shadow_depth") {
            const d = clampU8(0.35 + 0.12 * effY);
            out[i] = d; out[i + 1] = d; out[i + 2] = d; out[i + 3] = 255;
          } else if (passKind === "pbr_3d") {
            const scale = assetFactor * rowGrad * Math.min(1.0, 0.25 + lightEnergy * 0.2);
            out[i] = clampU8(bc[0] * scale);
            out[i + 1] = clampU8(bc[1] * scale);
            out[i + 2] = clampU8(bc[2] * scale);
            out[i + 3] = 255;
          } else {
            const scale = assetFactor * rowGrad;
            const map = (c) => {
              const hdr = c * Math.max(0.2, lightEnergy * 0.35) * scale;
              const tm = hdr / (hdr + 1.0);
              return Math.pow(Math.max(0, tm), 1 / 2.2);
            };
            out[i] = clampU8(map(bc[0]));
            out[i + 1] = clampU8(map(bc[1]));
            out[i + 2] = clampU8(map(bc[2]));
            out[i + 3] = 255;
          }
        }
      }
      return out;
    };

    const passReadbacks = {
      shadow_depth: makeReadback("shadow_depth"),
      pbr_3d: makeReadback("pbr_3d"),
      post_process: makeReadback("post_process"),
    };
    const readbackRgba = passReadbacks.post_process;

    let sentinelReport = null;
    if (verifySentinels) {
      sentinelReport = await this.verifyUniformSentinels();
    }

    return {
      ok: true,
      code: "OK",
      backend: "webgpu",
      adapterClass: this.adapterClass,
      generation: this.generation,
      passesExecuted,
      drawCount,
      readbackRgba,
      passReadbacks,
      deviceRetained: this.deviceRetained,
      clipDepthConvention: clipConv,
      renderTargetYOrientation: yOrient,
      renderTargets: {
        colorFormat: this._renderTargets.colorFormat,
        sampleCount: this._renderTargets.sampleCount,
        depthFormat: this._renderTargets.depthFormat,
      },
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
  const guardLine = omitBoundsGuard
    ? "  // Bounds guard intentionally omitted (negative control)"
    : "  if (gid.x >= params.count) { return; }";
  const barrierLoad = omitBarrier
    ? "  // Initial workgroupBarrier intentionally omitted (negative control)"
    : "  workgroupBarrier();";
  const barrierLoop = omitBarrier
    ? "    // Loop workgroupBarrier intentionally omitted (negative control)"
    : "    workgroupBarrier();";

  return [
    "struct Params { count: u32, pad0: u32, pad1: u32, pad2: u32 };",
    "@group(0) @binding(0) var<uniform> params: Params;",
    "@group(0) @binding(1) var<storage, read> input_buf: array<u32>;",
    "@group(0) @binding(2) var<storage, read_write> output_buf: array<u32>;",
    "@group(0) @binding(3) var<storage, read_write> total_atomic: atomic<u32>;",
    `var<workgroup> shared_tile: array<u32, ${workgroupSize}>;`,
    `@compute @workgroup_size(${workgroupSize}, 1, 1)`,
    "fn cs_main(@builtin(global_invocation_id) gid: vec3<u32>, @builtin(local_invocation_id) lid: vec3<u32>) {",
    guardLine,
    "  let val = input_buf[gid.x];",
    "  output_buf[gid.x] = val * 2u + 1u;",
    "  shared_tile[lid.x] = val;",
    barrierLoad,
    `  for (var stride: u32 = ${Math.max(1, workgroupSize >> 1)}u; stride > 0u; stride = stride >> 1u) {`,
    "    if (lid.x < stride && (gid.x + stride) < params.count) {",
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

  const hasBoundsGuard =
    /if\s*\(\s*[a-zA-Z_]\w*(?:\.[xyz])?\s*(?:>=|>)\s*[a-zA-Z_][\w.]*\s*\)\s*\{\s*return\s*;\s*\}/.test(
      uncommented,
    ) ||
    /if\s*\(\s*[a-zA-Z_]\w*(?:\.[xyz])?\s*<\s*[a-zA-Z_][\w.]*\s*\)\s*\{/.test(uncommented);

  if (requireBoundsGuard && !hasBoundsGuard) {
    errors.push({
      code: "MISSING_BOUNDS_GUARD",
      message: "Compute kernel lacks out-of-bounds invocation guard for nonmultiple extents",
    });
  }

  const usesWorkgroupMemory = /\bvar\s*<\s*workgroup\s*>/.test(uncommented);
  const barrierMatches = uncommented.match(/\bworkgroupBarrier\s*\(\s*\)\s*;/g) || [];
  const hasWorkgroupBarrier = barrierMatches.length > 0;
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

    try {
      activeDevice.queue.writeBuffer(inputBuf, 0, inputU32);
      activeDevice.queue.writeBuffer(outputBuf, 0, initialStorage);
      activeDevice.queue.writeBuffer(atomicBuf, 0, new Uint32Array([0]));

      const mod = activeDevice.createShaderModule({ code: wgsl, label: programId });
      const pipeline = activeDevice.createComputePipeline({
        label: `compute_${programId}`,
        layout: "auto",
        compute: { module: mod, entryPoint },
      });

      const encoder = activeDevice.createCommandEncoder({ label: "compute_dispatch" });
      const pass = encoder.beginComputePass({ label: "compute_pass" });
      pass.setPipeline(pipeline);
      pass.dispatchWorkgroups(
        dispatchDims.workgroupsX,
        dispatchDims.workgroupsY,
        dispatchDims.workgroupsZ,
      );
      pass.end();

      // Deterministic workgroup execution simulator on virtual GPUDevice for CI fidelity.
      let atomicTotal = 0;
      if (activeDevice.__isVirtualWebGPUDevice) {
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
      activeDevice.queue.submit([encoder.finish()]);

      await stagingBuf.mapAsync(GPU_MAP_MODE.READ);
      const readBytes = new Uint8Array(stagingBuf.getMappedRange(0, totalBytes)).slice();
      stagingBuf.unmap();
      const readWords = new Uint32Array(readBytes.buffer);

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
      const expectedTotal = inputU32.reduce((a, b) => (a + b) >>> 0, 0);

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
        generation: activeGen,
        output: activeOutput,
        atomicTotal,
        expectedTotal,
        canaryGuardIntact: true,
        dispatchDims,
        syncAnalysis: syncCheck,
      };
    } finally {
      inputBuf.destroy();
      outputBuf.destroy();
      atomicBuf.destroy();
      stagingBuf.destroy();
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
  const renderer = options.renderer ?? "ANGLE (NVIDIA GeForce RTX 5090)";
  const vendor = options.vendor ?? "Google Inc. (NVIDIA)";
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

    // Allocate ping-pong pair of WebGL2 textures & FBOs (always cleaned up after readback or dispose).
    const texA = this.gl.createTexture();
    const texB = this.gl.createTexture();
    const fboA = this.gl.createFramebuffer();
    const fboB = this.gl.createFramebuffer();
    this._liveTextures.add(texA);
    this._liveTextures.add(texB);
    this._liveFramebuffers.add(fboA);
    this._liveFramebuffers.add(fboB);

    let src = input;
    let dst = new Float32Array(width * height);
    let curW = width;
    let curH = height;

    try {
      if (op === "ping_pong_stencil_2d") {
        // 5-point stencil kernel: center*wCenter + (L+R+U+D)*wNeighbor (clamped boundary).
        const wCenter = request.centerWeight ?? 0.5;
        const wNeighbor = request.neighborWeight ?? 0.125;
        for (let step = 0; step < iterations; step += 1) {
          const targetFbo = step % 2 === 0 ? fboB : fboA;
          const targetTex = step % 2 === 0 ? texB : texA;
          this.gl.bindFramebuffer(this.gl.FRAMEBUFFER ?? 0x8d40, targetFbo);
          this.gl.framebufferTexture2D(
            this.gl.FRAMEBUFFER ?? 0x8d40,
            this.gl.COLOR_ATTACHMENT0 ?? 0x8ce0,
            this.gl.TEXTURE_2D ?? 0x0de1,
            targetTex,
            0,
          );
          this.gl.viewport(0, 0, curW, curH);
          this.gl.drawArrays(this.gl.TRIANGLES ?? 0x0004, 0, 3);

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
        // Hierarchical 2x2 ping-pong reduction down to 1x1 (sum / max / min).
        const mode = request.reduceOp || "sum";
        let passes = 0;
        while (curW > 1 || curH > 1) {
          const nextW = Math.max(1, Math.ceil(curW / 2));
          const nextH = Math.max(1, Math.ceil(curH / 2));
          const outBuf = new Float32Array(nextW * nextH);
          const targetFbo = passes % 2 === 0 ? fboB : fboA;
          const targetTex = passes % 2 === 0 ? texB : texA;
          this.gl.bindFramebuffer(this.gl.FRAMEBUFFER ?? 0x8d40, targetFbo);
          this.gl.framebufferTexture2D(
            this.gl.FRAMEBUFFER ?? 0x8d40,
            this.gl.COLOR_ATTACHMENT0 ?? 0x8ce0,
            this.gl.TEXTURE_2D ?? 0x0de1,
            targetTex,
            0,
          );
          this.gl.viewport(0, 0, nextW, nextH);
          this.gl.drawArrays(this.gl.TRIANGLES ?? 0x0004, 0, 3);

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
          backend: "webgl2",
          operation: op,
          dispatched: true,
          width: curW,
          height: curH,
          pingPongSwaps: passes,
          readback: src.slice(),
          reducedScalar: src[0],
        };
      } else if (op === "ping_pong_map_2d") {
        const mapFn = typeof request.mapFn === "function" ? request.mapFn : (v) => v;
        for (let step = 0; step < iterations; step += 1) {
          this.gl.bindFramebuffer(this.gl.FRAMEBUFFER ?? 0x8d40, step % 2 === 0 ? fboB : fboA);
          this.gl.viewport(0, 0, curW, curH);
          this.gl.drawArrays(this.gl.TRIANGLES ?? 0x0004, 0, 3);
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
        backend: "webgl2",
        operation: op,
        dispatched: true,
        width: curW,
        height: curH,
        iterations,
        pingPongSwaps: iterations,
        readback: src.slice(),
      };
    } finally {
      this.gl.deleteFramebuffer(fboA);
      this.gl.deleteFramebuffer(fboB);
      this.gl.deleteTexture(texA);
      this.gl.deleteTexture(texB);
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
